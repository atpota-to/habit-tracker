/**
 * Check-in reminders by web push (plan P6.3, docs/design/reminders.md).
 *
 *   pushConfig()          what this deployment has: VAPID keys, the cron
 *                         secret, Supabase, the web-push library
 *   isAllowedEndpoint()   only real push services get a POST from us
 *   runDue({ now })       the cron's work: send every reminder that is due
 *
 * Env-gated: with any of VAPID_PUBLIC_KEY, VAPID_PRIVATE_KEY, VAPID_SUBJECT,
 * CRON_SECRET or Supabase missing, /push/config says `configured: false`, the
 * app's switch says the server isn't set up, and nothing here runs.
 *
 * At send time the backend reads two PUBLIC records from the user's PDS, best
 * effort (a failed read never stops a reminder): the check-ins record, so a
 * check-in deleted, paused or changed on another device isn't reminded about,
 * and the occurrence record, so one already finished isn't either. It also
 * asks that PDS whether the account is active (com.atproto.sync.getRepoStatus):
 * a deactivated, taken-down or suspended account (or one the PDS no longer
 * has) gets no reminder, and its schedules stay, moving on moment by moment,
 * for when it comes back (a deleted account's go with the consumer's purge,
 * sql/025). Couldn't ask never stops a reminder. The pure maths is
 * lib/push-schedule.js; the tables are lib/push-store.js.
 *
 * Every request the run makes for an account (its DID document, then its
 * PDS) goes out under the backend's outbound host rules, the ones spaces use
 * (lib/config.js#outboundUrl, lib/spaces.js#safeFetch): https on the default
 * port to a public DNS name that resolves only to public addresses, no
 * redirects, a timeout and a byte cap. A DID document that names any other
 * PDS (http, a port, an IP literal, a local name or a private address) gets
 * no request from here; its records read as couldn't-ask. The DID document
 * itself comes from the PLC directory (PLC_URL) or, for did:web, the name's
 * own host, under the same rules. SPACES_ALLOW_INSECURE_HOSTS=true lifts them
 * for local development (ignored in production).
 *
 * The run's clock (RUN_TIMING): the cron's function has 30 s (vercel.json).
 * Every read gives up 15 s after the run started, and no row starts after
 * that; a reminder is claimed only while its send and the two store calls
 * around it still end by 27 s. A row left unclaimed stays due for the next
 * run, 5 minutes on.
 */

const backendConfig = require('./config');
const spaces = require('./spaces');
const { TtlCache } = require('./ttl-cache');
const { isSupabaseAvailable } = require('./supabase');
const store = require('./push-store');
const {
  STALE_MS,
  freshVeto,
  isMoment,
  isPausedAt,
  isPushEndpoint,
  isStale,
  nextMoment,
  occurrenceRkey,
  readSubscriptionInput,
  reminderPayload,
  scheduleFromRow,
} = require('./push-schedule');

// The collections read at send time. The namespace lives here too (CLAUDE.md
// "Lexicon namespace"): a rename touches this pair.
const CHECKINS_COLLECTION = 'to.atpota.tracker.checkins';
const CHECKIN_COLLECTION = 'to.atpota.tracker.checkin';

const RUN_LIMIT = 200; // due rows one run takes on
const CONCURRENCY = 6;
const READ_TIMEOUT_MS = 4000; // one request: the DNS lookup, the answer and its body
const READ_MAX_BYTES = 1024 * 1024; // a DID document or one record
const SEND_TIMEOUT_MS = 8000;

/**
 * The run's clock, in ms from its start (before the due rows are read).
 * api/push/send.js has 30 s (vercel.json gives every function but the
 * proxy 30), and these leave 3 s of it for the answer:
 *   runEndMs   27 s: every row's work is over by then
 *   storeMs     2 s: what one Supabase call is allowed (it has no timeout of
 *                    its own, and normally takes well under half a second)
 *   sendMs      8 s: one push service's answer (SEND_TIMEOUT_MS)
 * A row is claimed to be sent only before runEndMs - sendMs - 2 * storeMs
 * (15 s): the claim, the send and markSent after it then end by 27 s. A
 * reminder found not due (late, paused, done, ...) needs only its claim, so
 * it is moved on until runEndMs - storeMs (25 s). Every read gives up at
 * 15 s too (a read gets READ_TIMEOUT_MS, or what is left before then, if
 * less), and no row starts after it. The slowest row's reads, an account
 * that moved since its PDS was cached (the status and the record at the old
 * PDS together, a fresh DID lookup, the status and the record at the new
 * one, then the occurrence), are 5 × 4 s = 20 s; such a row is cut at 15 s
 * and stays due. Its fresh lookup cached the new PDS, so the next run reads
 * it there (a status and a record together, then the occurrence: 8 s), or,
 * on an instance that hasn't cached it, looks it up first (12 s).
 */
const RUN_TIMING = Object.freeze({ runEndMs: 27_000, storeMs: 2_000, sendMs: SEND_TIMEOUT_MS });
const PUSH_TTL_SECONDS = 30 * 60; // a reminder older than its staleness is no use
const MAX_FAILURES = 20; // consecutive non-404/410 failures before a subscription is dropped
// A schedule whose check-in the public record doesn't list is never sent;
// it is kept this long before it goes (the record may lag a brand-new
// check-in: the device's outbox), then deleted.
const MISSING_GRACE_MS = 24 * 60 * 60 * 1000;

/* ==========================================================================
   Configuration
   ========================================================================== */

let _webpush; // undefined = not tried, null = not installed
function loadWebPush() {
  if (_webpush !== undefined) return _webpush;
  try {
    _webpush = require('web-push');
  } catch {
    _webpush = null;
  }
  return _webpush;
}

/**
 * { configured, publicKey, privateKey, subject, cronSecret, missing[] }.
 * `missing` names what to set (never a value); `configured` is true only when
 * a reminder could actually be sent.
 */
function pushConfig() {
  const publicKey = String(process.env.VAPID_PUBLIC_KEY || '').trim();
  const privateKey = String(process.env.VAPID_PRIVATE_KEY || '').trim();
  const subject = String(process.env.VAPID_SUBJECT || '').trim();
  const cronSecret = String(process.env.CRON_SECRET || '').trim();
  const missing = [];
  if (!publicKey) missing.push('VAPID_PUBLIC_KEY');
  if (!privateKey) missing.push('VAPID_PRIVATE_KEY');
  if (!subject) missing.push('VAPID_SUBJECT');
  else if (!/^(mailto:|https:\/\/)/i.test(subject)) missing.push('VAPID_SUBJECT (a mailto: or https: URL)');
  if (!cronSecret) missing.push('CRON_SECRET');
  if (!isSupabaseAvailable()) missing.push('SUPABASE_URL / SUPABASE_SERVICE_KEY');
  if (!loadWebPush()) missing.push('the web-push package (npm install in backend/)');
  return { configured: missing.length === 0, publicKey, privateKey, subject, cronSecret, missing };
}

function extraHosts() {
  return String(process.env.PUSH_ENDPOINT_HOSTS || '')
    .split(',')
    .map((x) => x.trim())
    .filter(Boolean);
}

/** True for an https URL on a known push service (or one PUSH_ENDPOINT_HOSTS adds). */
function isAllowedEndpoint(url) {
  return isPushEndpoint(url, extraHosts());
}

/** A browser's PushSubscription JSON, checked: { endpoint, p256dh, auth } or null. */
function readSubscription(input) {
  return readSubscriptionInput(input, extraHosts());
}

/* ==========================================================================
   Public reads from the user's PDS (best effort)
   ========================================================================== */

const pdsCache = new TtlCache({ ttlMs: 10 * 60 * 1000, max: 5000 });

/**
 * How every read here goes out: lib/spaces.js#safeFetch under the outbound
 * host rules (see the header), READ_TIMEOUT_MS each, READ_MAX_BYTES at most,
 * and never past `signal` (the run's read deadline). Read when called, so
 * the check script's fetch stands in.
 */
const outbound = (signal) => ({
  fetch: (...args) => globalThis.fetch(...args),
  lookup: spaces.defaultLookup,
  allowInsecure: !!backendConfig.spacesAllowInsecureHosts,
  timeoutMs: READ_TIMEOUT_MS,
  maxBytes: READ_MAX_BYTES,
  signal,
});

/**
 * The PDS a DID's document names, as an origin the host rules let through,
 * or null: a DID this backend won't resolve (lib/spaces.js#didDocumentUrl: a
 * did:plc, or a did:web on a plain https name), no document, no
 * #atproto_pds, or one the rules refuse. Throws when the document couldn't
 * be fetched.
 */
async function resolvePds(did, signal) {
  const allowInsecure = !!backendConfig.spacesAllowInsecureHosts;
  const url = spaces.didDocumentUrl(did, { plcUrl: backendConfig.plcUrl, allowInsecure });
  if (!url) return null;
  const res = await spaces.safeFetch(url, { headers: { accept: 'application/did+json, application/json' } }, outbound(signal));
  if (!res.ok) return null;
  const pds = spaces.pdsFromDocument(res.json, did, { allowInsecure });
  if (!pds && res.json && res.json.id === did) {
    // Counts only, as the run's answer: the account isn't named.
    console.warn("⚠️ [Push] a DID document names no PDS the backend will call (none, or one the outbound host rules refuse); that account's records aren't read");
  }
  return pds;
}

async function pdsFor(did, { fresh = false, signal = null } = {}) {
  const hit = fresh ? undefined : pdsCache.get(did);
  if (hit) return hit;
  const pds = await resolvePds(did, signal);
  if (pds) pdsCache.set(did, pds);
  else pdsCache.delete(did);
  return pds;
}

// The error names a host may give a repo read for an account it holds but
// doesn't serve (com.atproto.sync.* declare them; the reference PDS answers
// com.atproto.repo.getRecord for such an account with a plain InvalidRequest
// "Could not locate record", or hands the read to its AppView).
const INACTIVE_ERRORS = { RepoDeactivated: 'deactivated', RepoTakendown: 'takendown', RepoSuspended: 'suspended' };

/**
 * One public record: { found: true, value } | { found: false } |
 * { inactive: status } (the host named the account deactivated, taken down
 * or suspended) | null when it couldn't be read (the caller then carries on
 * as if it hadn't asked).
 */
async function readPublicRecord(did, collection, rkey, signal = null) {
  try {
    const pds = await pdsFor(did, { signal });
    if (!pds) return null;
    const u = new URL(`${pds}/xrpc/com.atproto.repo.getRecord`);
    u.searchParams.set('repo', did);
    u.searchParams.set('collection', collection);
    u.searchParams.set('rkey', rkey);
    const res = await spaces.safeFetch(u, { headers: { accept: 'application/json' } }, outbound(signal));
    const body = res.json;
    if (res.ok) return body && typeof body === 'object' ? { found: true, value: body.value || {} } : null;
    if (Object.prototype.hasOwnProperty.call(INACTIVE_ERRORS, body?.error)) return { inactive: INACTIVE_ERRORS[body.error] };
    if (res.status === 400 && (body?.error === 'RecordNotFound' || /not found/i.test(String(body?.message || '')))) return { found: false };
    return null;
  } catch {
    return null;
  }
}

/**
 * Whether `pds` hosts `did` as an active account, by com.atproto.sync.getRepoStatus
 * (public): { active: true } | { active: false, status } | null when it
 * couldn't be asked (a host without the method, a timeout, an error). The
 * lexicon's statuses are takendown, suspended, deleted, deactivated,
 * desynchronized and throttled; the reference PDS answers takendown (a
 * suspension is a takedown with an end there) or deactivated, and
 * RepoNotFound for an account it doesn't have (deleted, or never there).
 */
async function repoStatusAt(pds, did, signal = null) {
  try {
    const u = new URL(`${pds}/xrpc/com.atproto.sync.getRepoStatus`);
    u.searchParams.set('did', did);
    const res = await spaces.safeFetch(u, { headers: { accept: 'application/json' } }, outbound(signal));
    const body = res.json;
    if (res.ok && body && typeof body.active === 'boolean') {
      if (body.active) return { active: true };
      return { active: false, status: typeof body.status === 'string' && body.status ? body.status.slice(0, 32) : 'inactive' };
    }
    if (res.status === 400 && body?.error === 'RepoNotFound') return { active: false, status: 'deleted' };
    return null;
  } catch {
    return null;
  }
}

/**
 * The account's status on its PDS: repoStatusAt's answer, or, when the PDS
 * it was cached at says not active and the DID document now names another
 * (an account that moves leaves its old PDS holding it deactivated), what
 * that one says with `moved: true`, and `active: null` when it can't say:
 * the old PDS's answer no longer counts either way, and the record is read
 * where the account is now. Only a definite "not active" (active: false)
 * stops a reminder; couldn't ask (null) never does.
 */
async function accountStatus(did, { cached = !!pdsCache.get(did), signal = null } = {}) {
  try {
    const pds = await pdsFor(did, { signal });
    if (!pds) return null;
    const status = await repoStatusAt(pds, did, signal);
    if (!status || status.active || !cached) return status;
    const now = await pdsFor(did, { fresh: true, signal }).catch(() => null);
    if (!now || now === pds) return status;
    const there = await repoStatusAt(now, did, signal);
    return { ...(there || { active: null }), moved: true };
  } catch {
    return null;
  }
}

/* ==========================================================================
   The send run
   ========================================================================== */

// The account and its check-ins record as its PDS has them now, read once
// per run per account (both asked at once): { inactive: status } when the PDS
// says the account isn't active, else { record } (readPublicRecord's answer).
async function readAccount(did, signal = null) {
  const cached = !!pdsCache.get(did);
  await pdsFor(did, { signal }).catch(() => null); // one DID lookup, which both reads share
  const [status, first] = await Promise.all([
    accountStatus(did, { cached, signal }),
    readPublicRecord(did, CHECKINS_COLLECTION, 'self', signal),
  ]);
  if (status && status.active === false) return { inactive: status.status };
  // Moved: the first read went to the PDS it left (which may have handed it
  // to an AppView that says RecordNotFound), so it is read again where the
  // account is now.
  const record = status && status.moved ? await readPublicRecord(did, CHECKINS_COLLECTION, 'self', signal) : first;
  if (record && record.inactive) return { inactive: record.inactive };
  return { record };
}

// The check-in as the public record has it now, for this moment only:
//   { inactive: status }                  the account isn't active on its PDS
//   { gone: true }                        the record lists it no more
//   { checkin, pausedUntil }              found
//   null                                  couldn't read it
async function freshCheckin(row, cache, signal = null) {
  if (!cache.has(row.did)) cache.set(row.did, readAccount(row.did, signal));
  const account = await cache.get(row.did);
  if (account.inactive) return { inactive: account.inactive };
  const rec = account.record;
  if (!rec || rec.inactive) return null;
  const list = rec.found && Array.isArray(rec.value?.checkins) ? rec.value.checkins : [];
  const checkin = list.find((c) => c && c.id === row.checkin_id);
  if (!checkin) return { gone: true };
  return { checkin, pausedUntil: typeof rec.value?.pausedUntil === 'string' ? rec.value.pausedUntil : null };
}

async function isFinished(did, rkey, signal = null) {
  if (!rkey) return false;
  const rec = await readPublicRecord(did, CHECKIN_COLLECTION, rkey, signal);
  return !!(rec?.found && rec.value?.finishedAt);
}

// Why this moment isn't sent, from the schedule and the fresh record alone
// (no read), or '' when it is: late, changed or paused.
function momentVeto(schedule, moment, fresh, now) {
  if (!Number.isFinite(moment.at) || isStale(moment.at, now)) return 'late';
  if (!isMoment(schedule, moment.date, moment.n, moment.at)) return 'changed';
  if (fresh?.checkin) return freshVeto(fresh, schedule, moment) || '';
  return isPausedAt(schedule, moment.at) ? 'paused' : '';
}

// One push, given up on after `ms` whatever the push service does (web-push's
// own timeout is the socket's: `ms` without a byte, not the whole exchange).
async function send(config, sub, payload, ms = SEND_TIMEOUT_MS) {
  const webpush = loadWebPush();
  const sending = webpush.sendNotification({ endpoint: sub.endpoint, keys: { p256dh: sub.p256dh, auth: sub.auth } }, JSON.stringify(payload), {
    TTL: PUSH_TTL_SECONDS,
    urgency: 'high',
    timeout: ms,
    vapidDetails: { subject: config.subject, publicKey: config.publicKey, privateKey: config.privateKey },
  });
  await spaces.untilAborted(sending, AbortSignal.timeout(ms));
}

/**
 * Send every reminder due at `now`. Returns counts:
 *   { due, sent, gone, failed, skipped: { reason: n } }
 * reasons: claimed (another run has it), late (more than 30 minutes late),
 * changed (the schedule no longer has this moment), paused, done (the
 * occurrence is finished), missing (the check-ins record doesn't list it:
 * deleted on some device, or not written yet), deleted (missing for over a
 * day: the row goes), inactive (the account's PDS says it is deactivated,
 * taken down, suspended or gone: the row stays and moves on), orphan, budget
 * (the run had no time left to send it, or to start it: the row is left as
 * it was, due, and the next run takes it).
 *
 * `clock` (elapsed time) and `timing` (over RUN_TIMING) are for
 * backend/scripts/check-push.mjs; the cron passes neither.
 */
async function runDue({ now = Date.now(), limit = RUN_LIMIT, clock = Date.now, timing = {} } = {}) {
  const config = pushConfig();
  const stats = { due: 0, sent: 0, gone: 0, failed: 0, skipped: {} };
  if (!config.configured) return { ...stats, configured: false };
  const skip = (why, n = 1) => {
    stats.skipped[why] = (stats.skipped[why] || 0) + n;
  };
  const t = { ...RUN_TIMING, ...timing };
  const claimByMs = t.runEndMs - t.sendMs - 2 * t.storeMs;
  const started = clock();
  const elapsed = () => clock() - started;
  // Is there room, now, for `ms` more before the run's end? (Strictly: a row
  // whose reads were cut at claimByMs is never claimed to be sent.)
  const room = (ms) => elapsed() + ms < t.runEndMs;
  const rows = await store.dueSchedules(now, limit);
  stats.due = rows.length;
  // Every read of the run gives up at claimByMs: after it, nothing read could
  // still be sent.
  const reads = spaces.deadlineClock(started + claimByMs, { now: clock });
  const signal = reads.signal;
  const shapes = new Map();

  async function handle(row) {
    const sub = Array.isArray(row.subscription) ? row.subscription[0] : row.subscription;
    if (!sub) {
      await store.deleteScheduleById(row.id);
      return skip('orphan');
    }
    const schedule = scheduleFromRow(row);
    const moment = { at: Date.parse(row.next_due_at), date: row.next_due_date, n: row.next_due_n };
    const fresh = await freshCheckin(row, shapes, signal);
    if (fresh?.gone) {
      // The record was read and doesn't list it: deleted on some device (or a
      // brand-new one the device's outbox hasn't written yet). Never remind
      // about it; an old row goes, a young one only moves on to its next moment.
      const created = Date.parse(row.created_at);
      if (!Number.isFinite(created) || now - created > MISSING_GRACE_MS) {
        await store.deleteScheduleById(row.id);
        return skip('deleted');
      }
    }

    // Move the row on to its next moment: whoever claims it sends it.
    const next = nextMoment(schedule, Math.max(Number.isFinite(moment.at) ? moment.at : now, now - STALE_MS));
    if (fresh?.gone || fresh?.inactive) {
      // An account its PDS doesn't serve now gets no reminder, but it can come
      // back (reactivated, the takedown lifted), so its schedule stays.
      if (!room(t.storeMs)) return skip('budget');
      if (!(await store.claimSchedule(row, next))) return skip('claimed');
      return skip(fresh.gone ? 'missing' : 'inactive');
    }
    const freshName = fresh?.checkin && typeof fresh.checkin.name === 'string' ? fresh.checkin.name.trim().slice(0, 64) : '';
    const patch = freshName && freshName !== schedule.name ? { name: freshName } : {};

    // Everything that decides this moment comes before the claim, the one
    // read too, so that once the row is claimed only the send is left.
    let veto = momentVeto(schedule, moment, fresh, now);
    if (!veto && (await isFinished(row.did, occurrenceRkey(schedule.checkinId, moment.date, moment.n), signal))) veto = 'done';
    // Claimed only while what follows still ends by runEndMs: the claim, and
    // for a reminder the send and markSent after it. Cut off after its claim,
    // a reminder would be lost (the row has moved on); left unclaimed, it is
    // still due for the next run.
    if (!room(veto ? t.storeMs : t.storeMs + t.sendMs + t.storeMs)) return skip('budget');
    if (!(await store.claimSchedule(row, next, patch))) return skip('claimed');
    if (patch.name) schedule.name = patch.name;
    if (veto) return skip(veto);

    try {
      await send(config, sub, reminderPayload(schedule, moment), t.sendMs);
      stats.sent++;
      await store.markSent(row.id, sub.id, now);
    } catch (e) {
      const code = e?.statusCode;
      if (code === 404 || code === 410) {
        // The browser unsubscribed or the push service expired it.
        stats.gone++;
        await store.deleteSubscriptionById(sub.id);
        return;
      }
      stats.failed++;
      const failures = (sub.failures || 0) + 1;
      sub.failures = failures;
      if (failures >= MAX_FAILURES) await store.deleteSubscriptionById(sub.id);
      else await store.markFailure(sub.id, failures);
      console.warn(`⚠️ [Push] send failed (${code || e?.message || 'error'}), ${failures} in a row`);
    }
  }

  // No row starts once nothing it read could still be sent.
  let i = 0;
  async function worker() {
    while (i < rows.length && elapsed() < claimByMs) {
      const row = rows[i++];
      try {
        await handle(row);
      } catch (e) {
        stats.failed++;
        console.error('❌ [Push] reminder error:', e?.message || e);
      }
    }
  }
  try {
    await Promise.all(Array.from({ length: Math.min(CONCURRENCY, rows.length || 1) }, worker));
  } finally {
    reads.dispose();
  }
  if (i < rows.length) skip('budget', rows.length - i);
  return stats;
}

module.exports = {
  pushConfig,
  isAllowedEndpoint,
  readSubscription,
  runDue,
  RUN_TIMING,
};
