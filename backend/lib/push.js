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
 * and the occurrence record, so one already finished isn't either. One the
 * public record doesn't list may be a private check-in (D-47): the same two
 * records are then read in the person's own private space, through their
 * stored sign-in, and nowhere else. A space that can't be read sends nothing
 * (the check-in may be deleted) and drops nothing. The pure maths is lib/push-schedule.js; the tables are lib/push-store.js.
 */

const { TtlCache } = require('./ttl-cache');
const { didDocument, ownHostFetch, pdsIn } = require('./hosts');
const { saysNoRecord } = require('./record-not-found');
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
const CHECKINS_COLLECTION = 'app.ethogram.checkins';
const CHECKIN_COLLECTION = 'app.ethogram.checkin';
const PERSONAL_SPACE_TYPE = 'app.ethogram.personal';

const RUN_LIMIT = 200; // due rows one run takes on
const CONCURRENCY = 6;
const RUN_BUDGET_MS = 22 * 1000; // inside the function's 30s
const READ_TIMEOUT_MS = 4000;
const SEND_TIMEOUT_MS = 8000;
const PUSH_TTL_SECONDS = 30 * 60; // a reminder older than its staleness is no use
const MAX_FAILURES = 20; // consecutive non-404/410 failures before a subscription is dropped
// A schedule whose check-in no record lists is never sent;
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
 * The account's host, from its DID document. `fresh` reads the document now
 * instead of an answer up to 10 minutes old: before an account is deleted the
 * one that matters is where it is, and it may have just moved.
 */
async function pdsFor(did, { fresh = false } = {}) {
  const hit = fresh ? null : pdsCache.get(did);
  if (hit) return hit;
  const pds = pdsIn(await didDocument(did, { signal: AbortSignal.timeout(READ_TIMEOUT_MS) }));
  if (pds) pdsCache.set(did, pds);
  return pds;
}

/**
 * One public record: { found: true, value } | { found: false } | null when it
 * couldn't be read (the caller then carries on as if it hadn't asked).
 */
async function readPublicRecord(did, collection, rkey) {
  try {
    const pds = await pdsFor(did);
    if (!pds) return null;
    const u = new URL(`${pds}/xrpc/com.atproto.repo.getRecord`);
    u.searchParams.set('repo', did);
    u.searchParams.set('collection', collection);
    u.searchParams.set('rkey', rkey);
    const res = await ownHostFetch(u, { headers: { accept: 'application/json' }, signal: AbortSignal.timeout(READ_TIMEOUT_MS) });
    const body = await res.json().catch(() => null);
    if (res.ok) return body?.value && typeof body.value === 'object' ? { found: true, value: body.value } : null;
    if (res.status === 400 && saysNoRecord(body)) return { found: false };
    return null;
  } catch {
    return null;
  }
}

/* ==========================================================================
   The send run
   ========================================================================== */

/**
 * One record of the person's own private space, read as them: as
 * readPublicRecord answers. Spaces off here, a host without them and a
 * sign-in that can't read it are none there; anything else that isn't the
 * record, or no sign-in kept, is null.
 */
async function readPrivateRecord(did, collection, rkey, deps = {}) {
  // Loaded here, not above: /push/send must run where sign-in isn't set up.
  const on = deps.spacesEnabled ?? require('./config').spacesEnabled === true;
  if (!on) return { found: false };
  const { rawXrpc } = require('./spaces');
  const restore = deps.restoreSession || ((d) => require('./oauth-client').restoreSession(d));
  try {
    const session = await restore(did);
    if (!session) return null;
    const { data } = await rawXrpc(session, 'com.atproto.space.getRecord', {
      params: { space: `at:space/${did}/${PERSONAL_SPACE_TYPE}/self`, repo: did, collection, rkey },
      signal: AbortSignal.timeout(READ_TIMEOUT_MS),
    });
    return data?.value && typeof data.value === 'object' ? { found: true, value: data.value } : null;
  } catch (e) {
    const none = e?.status === 403 || e?.status === 404 || e?.status === 501 || (e?.status === 400 && saysNoRecord({ error: e.error, message: e.message }));
    return none ? { found: false } : null;
  }
}

const reads = { public: readPublicRecord, private: readPrivateRecord };

// The check-in as its record has it now, for this moment only:
//   { gone: true }                        no record lists it any more
//   { unread: true }                      the public one doesn't, and the
//                                         private space couldn't be read
//   { checkin, pausedUntil, place }       found, `place` 'public' | 'private'
//   null                                  couldn't read the public one
async function freshCheckin(row, cache, readers = reads) {
  for (const place of ['public', 'private']) {
    const key = `${place} ${row.did}`;
    if (!cache.has(key)) cache.set(key, readers[place](row.did, CHECKINS_COLLECTION, 'self'));
    const rec = await cache.get(key);
    if (!rec) return place === 'public' ? null : { unread: true };
    const list = rec.found && Array.isArray(rec.value?.checkins) ? rec.value.checkins : [];
    const checkin = list.find((c) => c && c.id === row.checkin_id);
    if (checkin) return { checkin, pausedUntil: typeof rec.value?.pausedUntil === 'string' ? rec.value.pausedUntil : null, place };
  }
  return { gone: true };
}

async function isFinished(did, rkey, place = 'public', readers = reads) {
  if (!rkey) return false;
  const rec = await readers[place](did, CHECKIN_COLLECTION, rkey);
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
 * occurrence is finished), missing (no check-ins record lists it: deleted on
 * some device, or not written yet), deleted (missing for over a day: the row
 * goes), unread (the public record doesn't list it and the private space
 * couldn't be read: the row stays), orphan.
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
      // The records were read and don't list it: deleted on some device (or a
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
    if (fresh?.gone) {
      if (!(await store.claimSchedule(row, next))) return skip('claimed');
      return skip('missing');
    }
    if (fresh?.unread) {
      if (!(await store.claimSchedule(row, next))) return skip('claimed');
      return skip('unread');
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
    if (await isFinished(row.did, occurrenceRkey(schedule.checkinId, moment.date, moment.n), fresh?.place)) return skip('done');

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

/**
 * Send one payload to every browser `did` has a push subscription on (a
 * group invite, lib/space-notify.js). The subscriptions are the reminder
 * ones (sql/024): a browser that turned no reminder on has none. Returns
 * { sent, gone, failed }; a 404/410 drops that subscription, as runDue does.
 */
async function sendToDid(did, payload) {
  const config = pushConfig();
  const stats = { sent: 0, gone: 0, failed: 0 };
  if (!config.configured || !did) return stats;
  const subs = await store.subscriptionsForDid(did);
  for (const sub of subs) {
    try {
      await send(config, sub, payload);
      stats.sent++;
    } catch (e) {
      const code = e?.statusCode;
      if (code === 404 || code === 410) {
        stats.gone++;
        await store.deleteSubscriptionById(sub.id).catch(() => {});
      } else {
        stats.failed++;
        console.warn(`⚠️ [Push] send failed (${code || e?.message || 'error'})`);
      }
    }
  }
  return stats;
}

module.exports = {
  pdsFor,
  pushConfig,
  isAllowedEndpoint,
  readSubscription,
  runDue,
  sendToDid,
  // For backend/scripts/check-push.mjs.
  readPrivateRecord,
  freshCheckin,
  isFinished,
};
