// accounts.js
// Accounts that leave their host: paused, taken down, deleted. What the network
// says is one server's word, and after a move it may be the old one's, so the
// account's present host is asked, and what it says is acted on:
//
//   active   the records are read again if the account was away
//   paused   the index's copy goes; after 90 days everything we hold of it
//   gone     the same, everything at once when the network's notice said
//            `deleted`, else when it is still so 7 days on
//   nothing  asked again after 1, 5, 30 and 120 minutes, then `paused`
//
// While the network still brings what an account does, a host that doesn't
// answer us says nothing of it: its days begin again.
//
// One wrong word costs a copy that is read again, never what only we hold.
// docs/design/account-deletion.md §11.2 to §11.4; the SQL is sql/028.

import fs from 'fs';
import path from 'path';
import { config } from './config.js';
import { saveFile } from './cursor.js';
import { logger } from './logger.js';
import { BY_NSID } from './collections.js';
import { inOrder, isBusy } from './order.js';
import { drop, droppedSince, flush, forgetAway, isDropped, nextDids, readAway, run, sawActive, undrop, whichWeHold } from './db.js';
import { askHost, listCollections } from './hosts.js';
import { hasNone, lacksOldest, readRepo } from './ingest.js';
import { isTracked, renewHandle } from './resolver.js';

const DAY = 86_400_000;
const PURGE_GONE_MS = 7 * DAY;
const PURGE_AWAY_MS = 90 * DAY;
const SILENT_MS = 30 * DAY;
const WEEK = 7 * DAY;

/** So many at a time, the rest in turn. */
export function limiter(most) {
  const waiting = [];
  let running = 0;
  const next = () => {
    if (running >= most || !waiting.length) return;
    running += 1;
    const { task, resolve, reject } = waiting.shift();
    task()
      .then(resolve, reject)
      .finally(() => {
        running -= 1;
        next();
      });
  };
  return (task) =>
    new Promise((resolve, reject) => {
      waiting.push({ task, resolve, reject });
      next();
    });
}

/** One question at a time; those that come meanwhile go together in the next. */
export function together(ask, most) {
  let waiting = [];
  let asking = false;
  async function next() {
    if (asking || !waiting.length) return;
    asking = true;
    const these = waiting.slice(0, most);
    waiting = waiting.slice(most);
    try {
      const yes = new Set(await ask(these.map(({ did }) => did)));
      for (const { did, resolve } of these) resolve(yes.has(did));
    } catch (err) {
      for (const { reject } of these) reject(err);
    }
    asking = false;
    next();
  }
  return (did) =>
    new Promise((resolve, reject) => {
      waiting.push({ did, resolve, reject });
      next();
    });
}

function later(ms, task) {
  const timer = setTimeout(task, ms);
  timer.unref?.();
  return () => clearTimeout(timer);
}

export function createAccounts({ now = Date.now, after = later, looksPath = path.resolve(process.cwd(), config.looksFile) } = {}) {
  const cfg = config.accounts;
  const away = new Map(); // did -> { said, since }, as the table has it
  const notices = new Map(); // did -> the newest notice nobody has looked into yet
  const heard = new Map(); // did -> its last notice, which the other host sends too
  const retries = new Map(); // did -> { step, cancel }
  const reading = new Map(); // did -> { stopped, touched }
  const readAt = new Map(); // did -> when its records were last read again
  const alive = new Set(); // accounts away that the network has brought something of since
  const isOurs = together(whichWeHold, cfg.askTogether);
  const looks = limiter(cfg.looksAtOnce);
  const reads = limiter(cfg.readsAtOnce);
  let closed = false;

  // Whether the index's copy of an away account is gone: at once, but for one
  // that only doesn't answer.
  const isHidden = ({ said, since }) => said !== 'silent' || now() - since > SILENT_MS;

  // --- the standings: worked out again after someone on them went -------------
  let boardAt = -Infinity;
  let boardDue = null;
  async function refreshBoard() {
    boardDue?.();
    boardDue = null;
    boardAt = now();
    try {
      await run('trackerapp_refresh_leaderboard');
    } catch (err) {
      logger.warn('Standings not worked out again', { err });
    }
  }
  function boardSoon() {
    boardDue ??= after(Math.max(boardAt + cfg.boardMs - now(), 0), refreshBoard);
  }

  /** The network carries them: a record made, or word that they are back, well after they were called away. */
  function sign(did, timeUs) {
    const held = away.get(did);
    if (held && timeUs / 1000 > held.since + cfg.signMs) alive.add(did);
  }

  // --- what follows from an answer --------------------------------------------
  /** Not at their host. `atOnce`: the network said deleted too, and there is no need to wait. */
  async function leave(did, said, atOnce = false) {
    const read = reading.get(did);
    if (read) read.stopped = true;
    // From here no commit of theirs is queued, and none is left in the writer:
    // a row it held would come back.
    const held = away.get(did);
    // Only we can't reach their host. (A copy that went is still to be read.)
    if (alive.delete(did) && said === 'silent' && held && (held.said !== 'silent' || !isDropped(did))) {
      await sawActive(did, now());
      held.since = now();
    }
    if (said !== 'silent' || (held && isHidden(held))) drop(did, now());
    await flush();
    const out = (await run('trackerapp_set_away', { p_did: did, p_said: said })) ?? { said, since: held?.since ?? now() };
    const row = { said: out.said, since: new Date(out.since).getTime() };
    if (!away.has(did)) logger.info('An account is away', { said: row.said });
    away.set(did, row);
    if (isHidden(row)) drop(did, now());
    if (out.board) boardSoon();

    const long = now() - row.since;
    const over = said === 'gone' && (atOnce || long >= PURGE_GONE_MS);
    if (!over && (row.said === 'silent' || long < PURGE_AWAY_MS)) return;
    const gone = await run('trackerapp_delete_account', { p_did: did });
    away.delete(did);
    logger.info('An account that is gone was deleted', { rows: gone?.rows });
    if (gone?.board) boardSoon();
  }

  /** At their host. Their records are read again beside everything else. */
  async function back(did, pds) {
    const held = away.get(did);
    if (reading.has(did) || (!held && !isDropped(did))) return;
    if (held && !isHidden(held)) {
      await forgetAway(did);
      away.delete(did);
      return;
    }
    // Its row stays until it is read whole, but the days that end in a deletion
    // are only ever days in a row. (Silent ones never end in one.)
    if (held && held.said !== 'silent') await sawActive(did, now());
    readWhole(did, pds);
  }

  /** All their records are read, beside everything else and once a day at most. */
  function readWhole(did, pds) {
    if (reading.has(did) || now() - (readAt.get(did) ?? -Infinity) < cfg.readAgainMs) return;
    readAt.set(did, now());
    const read = { stopped: false, touched: new Set() };
    reading.set(did, read);
    reads(() => readAgain(did, pds, read))
      .catch((err) => logger.warn('An account that is back was not read whole; the next look tries again', { err }))
      .finally(() => reading.delete(did));
  }

  async function readAgain(did, pds, read) {
    if (read.stopped || closed) return;
    // Before the first page: what the network says of them from now on counts,
    // and is newer than what is read (`touched`). What it said while this waited
    // its turn was dropped, and is still to be read.
    read.touched.clear();
    undrop(did);
    const live = () => !read.stopped && !closed;
    const records = await readRepo(did, pds, { live, skip: (uri) => read.touched.has(uri), max: cfg.readMaxRecords, ms: cfg.readMaxMs });
    await inOrder(did, async () => {
      if (!live()) return;
      await forgetAway(did);
      away.delete(did);
      logger.info('An account is back', { records });
      boardSoon();
    });
  }

  // --- looking -----------------------------------------------------------------
  function forgetRetry(did) {
    retries.get(did)?.cancel();
    retries.delete(did);
  }

  /** Act on the host's answer; false when there was none. */
  async function act(did, answer, deleted) {
    if (!answer) return false;
    if (answer.said === 'active') await back(did, answer.pds);
    else await leave(did, answer.said, deleted);
    return true;
  }

  /** What a notice led to, asked again later when nothing answered. */
  async function look(did, notice, step = 0) {
    let done = false;
    try {
      if (!notice.active && !away.has(did) && !isDropped(did) && !isTracked(did) && !(await isOurs(did))) return forgetRetry(did);
      done = await looks(async () => act(did, await askHost(did), notice.deleted));
      if (!done && step >= cfg.retryMs.length) {
        if (!notice.active) await leave(did, 'paused');
        done = true;
      }
    } catch (err) {
      done = step >= cfg.retryMs.length; // the weekly look has it
      logger[done ? 'warn' : 'debug']('A look at an account failed', { err });
    }
    forgetRetry(did);
    if (done || closed) return undefined;
    const cancel = after(cfg.retryMs[step], () => inOrder(did, () => look(did, notice, step + 1)));
    retries.set(did, { cancel });
    return undefined;
  }

  /** The network's notice about an account. Nearly every one ends in the first two lines. */
  function onAccount({ did, time_us: timeUs, account }) {
    if (typeof account?.active !== 'boolean' || !did) return undefined;
    if (account.active && away.size) sign(did, timeUs);
    const matters = () => away.has(did) || isDropped(did) || retries.has(did);
    if (account.active && !isBusy(did) && !matters()) return undefined;
    const same = `${account.time} ${account.active} ${account.status}`;
    if (heard.get(did) === same) return undefined;
    if (heard.size >= 10_000) heard.clear();
    heard.set(did, same);
    const waiting = notices.has(did);
    notices.set(did, { active: account.active, deleted: account.status === 'deleted' });
    if (waiting) return undefined; // the look that is due takes the newest
    return inOrder(did, () => {
      const notice = notices.get(did);
      notices.delete(did);
      return notice.active && !matters() ? undefined : look(did, notice);
    });
  }

  // --- once a day ----------------------------------------------------------------
  /** The table, and the accounts whose commits aren't to be written, as it has them. */
  async function loadAway() {
    const before = new Map(away);
    const rows = await readAway();
    for (const { did, said, since } of rows) {
      const row = { said, since: new Date(since).getTime() };
      const changed = away.get(did) !== before.get(did) || isBusy(did);
      before.delete(did);
      if (changed) continue; // looked into meanwhile: what it said is newer
      away.set(did, row);
      if (isHidden(row) && !reading.has(did)) drop(did, now());
    }
    for (const [did, row] of before) {
      if (away.get(did) !== row || isBusy(did)) continue;
      away.delete(did); // its owner came back and deleted it
      undrop(did);
    }
    for (const did of alive) if (!away.has(did)) alive.delete(did);
    for (const [did, since] of droppedSince()) if (!away.has(did) && now() - since > DAY) undrop(did);
    for (const [did, at] of readAt) if (now() - at > cfg.readAgainMs) readAt.delete(did);
  }

  /** An account that didn't answer keeps what was said of it; the days since go on. */
  const lookAgain = (did) =>
    inOrder(did, () =>
      looks(async () => {
        if (closed) return;
        try {
          if (!(await act(did, await askHost(did)))) await leave(did, 'silent');
          else forgetRetry(did);
        } catch (err) {
          logger.warn('A look at an account failed', { err });
        }
      }),
    );

  let atWork = false;
  async function daily() {
    if (atWork || closed) return;
    atWork = true;
    try {
      await run('trackerapp_sweep_sessions').catch((err) => logger.warn('Old sessions not swept', { err }));
      await loadAway();
      for (const did of [...away.keys()]) if (!closed) await lookAgain(did);
      if (!closed) await refreshBoard();
    } catch (err) {
      logger.warn("The day's look at accounts failed", { err });
    } finally {
      atWork = false;
    }
    weekly().catch((err) => logger.warn("The week's look at accounts failed; it goes on tomorrow", { err }));
  }

  // --- once a week: what was missed while the consumer was down -------------------
  function loadPlace() {
    try {
      const place = JSON.parse(fs.readFileSync(looksPath, 'utf8'));
      if (Number.isFinite(place.began)) return { began: place.began, at: typeof place.at === 'string' ? place.at : null };
    } catch {
      /* none yet */
    }
    return { began: -Infinity, at: null };
  }
  function savePlace(place) {
    if (config.dryRun) return;
    try {
      saveFile(looksPath, JSON.stringify(place));
    } catch (err) {
      logger.warn("Could not save where the week's look is", { err });
    }
  }

  async function lookOnce(did) {
    const answer = await askHost(did);
    if (!(await act(did, answer))) return leave(did, 'silent');
    if (answer.said !== 'active') return undefined;
    const has = await listCollections(answer.pds, did);
    if (!has) return undefined;
    const ours = [...new Set(has)].flatMap((nsid) => BY_NSID.get(nsid) ?? []);
    if (ours.length) {
      await flush();
      if (await lacksOldest(answer.pds, did, ours)) readWhole(did, answer.pds);
      await renewHandle(did, new Set(ours.map(({ table }) => table)));
      return undefined;
    }
    // Nothing of ours is there: the last guard for a delete that was missed. Asked
    // for each kind too, since what goes here isn't read again and a host may
    // list no collections of anyone's. What others sent them (an invitation,
    // before their first record) stays.
    if (!(await hasNone(answer.pds, did))) return undefined;
    await flush();
    const out = await run('trackerapp_forget_index', { p_did: did, p_received: false });
    if (out?.board) boardSoon();
    return undefined;
  }

  let walking = false;
  async function weekly() {
    let { began, at } = loadPlace();
    if (walking || closed || (at === null && now() - began < WEEK)) return;
    walking = true;
    if (at === null) {
      began = now();
      at = '';
    }
    try {
      for (;;) {
        const page = await nextDids(at);
        if (!page.length) break;
        for (const did of page) {
          await new Promise((resolve) => after(cfg.walkMs, resolve));
          if (closed) return;
          at = did;
          savePlace({ began, at }); // before the look: one that ends this process isn't met again
          // The day's look has the ones that are away already.
          if (!away.has(did) && /^did:[a-z0-9]+:.+$/.test(did)) {
            await inOrder(did, () => looks(() => lookOnce(did))).catch((err) => logger.warn('A look at an account failed', { err }));
          }
        }
      }
      savePlace({ began, at: null });
    } finally {
      walking = false;
    }
  }

  return {
    onAccount,
    /** The network said something of a record: newer than what is being read. */
    touch(did, uri, timeUs) {
      if (reading.size) reading.get(did)?.touched.add(uri);
      if (away.size) sign(did, timeUs);
    },
    load: loadAway,
    daily,
    weekly,
    start() {
      after(cfg.firstLookMs, function again() {
        after(cfg.dayMs, again);
        daily();
      });
    },
    close() {
      closed = true;
      for (const did of [...retries.keys()]) forgetRetry(did);
      boardDue?.();
    },
    away,
  };
}

