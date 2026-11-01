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
 */

const { IdResolver } = require('@atproto/identity');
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
const RUN_BUDGET_MS = 22 * 1000; // inside the function's 30s
const READ_TIMEOUT_MS = 4000;
const SEND_TIMEOUT_MS = 8000;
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

const idResolver = new IdResolver({ timeout: READ_TIMEOUT_MS, plcUrl: process.env.PLC_URL || undefined });
const pdsCache = new TtlCache({ ttlMs: 10 * 60 * 1000, max: 5000 });

async function pdsFor(did, { fresh = false } = {}) {
  const hit = fresh ? undefined : pdsCache.get(did);
  if (hit) return hit;
  const data = await idResolver.did.resolveAtprotoData(did, fresh);
  const pds = data?.pds ? String(data.pds).replace(/\/+$/, '') : null;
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
async function readPublicRecord(did, collection, rkey) {
  try {
    const pds = await pdsFor(did);
    if (!pds) return null;
    const u = new URL(`${pds}/xrpc/com.atproto.repo.getRecord`);
    u.searchParams.set('repo', did);
    u.searchParams.set('collection', collection);
    u.searchParams.set('rkey', rkey);
    const res = await fetch(u, { headers: { accept: 'application/json' }, signal: AbortSignal.timeout(READ_TIMEOUT_MS) });
    const body = await res.json().catch(() => null);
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
async function repoStatusAt(pds, did) {
  try {
    const u = new URL(`${pds}/xrpc/com.atproto.sync.getRepoStatus`);
    u.searchParams.set('did', did);
    const res = await fetch(u, { headers: { accept: 'application/json' }, signal: AbortSignal.timeout(READ_TIMEOUT_MS) });
    const body = await res.json().catch(() => null);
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
async function accountStatus(did, { cached = !!pdsCache.get(did) } = {}) {
  try {
    const pds = await pdsFor(did);
    if (!pds) return null;
    const status = await repoStatusAt(pds, did);
    if (!status || status.active || !cached) return status;
    const now = await pdsFor(did, { fresh: true }).catch(() => null);
    if (!now || now === pds) return status;
    const there = await repoStatusAt(now, did);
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
async function readAccount(did) {
  const cached = !!pdsCache.get(did);
  await pdsFor(did).catch(() => null); // one DID lookup, which both reads share
  const [status, first] = await Promise.all([accountStatus(did, { cached }), readPublicRecord(did, CHECKINS_COLLECTION, 'self')]);
  if (status && status.active === false) return { inactive: status.status };
  // Moved: the first read went to the PDS it left (which may have handed it
  // to an AppView that says RecordNotFound), so it is read again where the
  // account is now.
  const record = status && status.moved ? await readPublicRecord(did, CHECKINS_COLLECTION, 'self') : first;
  if (record && record.inactive) return { inactive: record.inactive };
  return { record };
}

// The check-in as the public record has it now, for this moment only:
//   { inactive: status }                  the account isn't active on its PDS
//   { gone: true }                        the record lists it no more
//   { checkin, pausedUntil }              found
//   null                                  couldn't read it
async function freshCheckin(row, cache) {
  if (!cache.has(row.did)) cache.set(row.did, readAccount(row.did));
  const account = await cache.get(row.did);
  if (account.inactive) return { inactive: account.inactive };
  const rec = account.record;
  if (!rec || rec.inactive) return null;
  const list = rec.found && Array.isArray(rec.value?.checkins) ? rec.value.checkins : [];
  const checkin = list.find((c) => c && c.id === row.checkin_id);
  if (!checkin) return { gone: true };
  return { checkin, pausedUntil: typeof rec.value?.pausedUntil === 'string' ? rec.value.pausedUntil : null };
}

async function isFinished(did, rkey) {
  if (!rkey) return false;
  const rec = await readPublicRecord(did, CHECKIN_COLLECTION, rkey);
  return !!(rec?.found && rec.value?.finishedAt);
}

async function send(config, sub, payload) {
  const webpush = loadWebPush();
  await webpush.sendNotification({ endpoint: sub.endpoint, keys: { p256dh: sub.p256dh, auth: sub.auth } }, JSON.stringify(payload), {
    TTL: PUSH_TTL_SECONDS,
    urgency: 'high',
    timeout: SEND_TIMEOUT_MS,
    vapidDetails: { subject: config.subject, publicKey: config.publicKey, privateKey: config.privateKey },
  });
}

/**
 * Send every reminder due at `now`. Returns counts:
 *   { due, sent, gone, failed, skipped: { reason: n } }
 * reasons: claimed (another run has it), late (more than 30 minutes late),
 * changed (the schedule no longer has this moment), paused, done (the
 * occurrence is finished), missing (the check-ins record doesn't list it:
 * deleted on some device, or not written yet), deleted (missing for over a
 * day: the row goes), inactive (the account's PDS says it is deactivated,
 * taken down, suspended or gone: the row stays and moves on), orphan.
 */
async function runDue({ now = Date.now(), limit = RUN_LIMIT } = {}) {
  const config = pushConfig();
  const stats = { due: 0, sent: 0, gone: 0, failed: 0, skipped: {} };
  if (!config.configured) return { ...stats, configured: false };
  const skip = (why) => {
    stats.skipped[why] = (stats.skipped[why] || 0) + 1;
  };
  const started = Date.now();
  const rows = await store.dueSchedules(now, limit);
  stats.due = rows.length;
  const shapes = new Map();

  async function handle(row) {
    const sub = Array.isArray(row.subscription) ? row.subscription[0] : row.subscription;
    if (!sub) {
      await store.deleteScheduleById(row.id);
      return skip('orphan');
    }
    const schedule = scheduleFromRow(row);
    const moment = { at: Date.parse(row.next_due_at), date: row.next_due_date, n: row.next_due_n };
    const fresh = await freshCheckin(row, shapes);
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

    // Move the row on to its next moment first: whoever claims it sends it.
    const next = nextMoment(schedule, Math.max(Number.isFinite(moment.at) ? moment.at : now, now - STALE_MS));
    if (fresh?.gone || fresh?.inactive) {
      // An account its PDS doesn't serve now gets no reminder, but it can come
      // back (reactivated, the takedown lifted), so its schedule stays.
      if (!(await store.claimSchedule(row, next))) return skip('claimed');
      return skip(fresh.gone ? 'missing' : 'inactive');
    }
    const freshName = fresh?.checkin && typeof fresh.checkin.name === 'string' ? fresh.checkin.name.trim().slice(0, 64) : '';
    const patch = freshName && freshName !== schedule.name ? { name: freshName } : {};
    if (!(await store.claimSchedule(row, next, patch))) return skip('claimed');
    if (patch.name) schedule.name = patch.name;

    if (!Number.isFinite(moment.at) || isStale(moment.at, now)) return skip('late');
    if (!isMoment(schedule, moment.date, moment.n, moment.at)) return skip('changed');
    if (fresh?.checkin) {
      const veto = freshVeto(fresh, schedule, moment);
      if (veto) return skip(veto);
    } else if (isPausedAt(schedule, moment.at)) return skip('paused');
    if (await isFinished(row.did, occurrenceRkey(schedule.checkinId, moment.date, moment.n))) return skip('done');

    try {
      await send(config, sub, reminderPayload(schedule, moment));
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

  let i = 0;
  async function worker() {
    while (i < rows.length && Date.now() - started < RUN_BUDGET_MS) {
      const row = rows[i++];
      try {
        await handle(row);
      } catch (e) {
        stats.failed++;
        console.error('❌ [Push] reminder error:', e?.message || e);
      }
    }
  }
  await Promise.all(Array.from({ length: Math.min(CONCURRENCY, rows.length || 1) }, worker));
  return stats;
}

module.exports = {
  pushConfig,
  isAllowedEndpoint,
  readSubscription,
  runDue,
};
