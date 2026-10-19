/**
 * One device's check-in reminders (plan P6.3, docs/design/reminders.md).
 *
 * POST with the frontend session token (Bearer), one of:
 *
 *   { action: 'put', subscription, schedule }
 *       Turn a check-in's reminder on for this browser, or update it.
 *       `subscription` is the browser's PushSubscription JSON
 *       ({ endpoint, keys: { p256dh, auth } }; the endpoint must be a known
 *       push service). `schedule` is
 *       { checkinId, name, kind: 'times' | 'random', count, days, times?,
 *         window?: { from, to }, timezone, paused?, pausedUntil? }
 *       (lib/push-schedule.js#normalizeScheduleInput).
 *       → { success, nextDueAt }
 *
 *   { action: 'delete', endpoint, checkinId? }
 *       Turn one check-in's reminder off for this browser (the subscription
 *       goes with its last one), or, without checkinId, every reminder here.
 *       → { success, remaining }
 *       This one needs only Supabase, not the VAPID keys or the cron secret:
 *       a device can always take its times back off this server, even after
 *       reminders were switched off here.
 *
 *   { action: 'status', endpoint }
 *       What this browser has reminders for.
 *       → { success, subscribed, checkins: [{ checkinId, nextDueAt }] }
 *
 * The schedule holds this device's clock times or random window and time zone:
 * the one place decision D-1 lets them leave the device (its note), which the
 * app's switch says in one sentence. They go into a private, service-role-only
 * table (sql/024_push_reminders.sql), never a PDS record. A browser only ever
 * touches its own account's rows.
 */

const { frontendSessionStore } = require('../../lib/oauth-storage');
const { pushConfig, readSubscription, isAllowedEndpoint } = require('../../lib/push');
const { normalizeScheduleInput, CHECKIN_ID_RE } = require('../../lib/push-schedule');
const store = require('../../lib/push-store');

module.exports = async (req, res) => {
  res.setHeader('Access-Control-Allow-Origin', '*');
  if (req.method === 'OPTIONS') {
    res.setHeader('Access-Control-Allow-Methods', 'POST, OPTIONS');
    res.setHeader('Access-Control-Allow-Headers', 'Content-Type, Authorization');
    res.status(200).end();
    return;
  }
  if (req.method !== 'POST') {
    return res.status(405).json({ success: false, error: 'Method not allowed' });
  }

  try {
    const authHeader = req.headers.authorization;
    if (!authHeader || !authHeader.startsWith('Bearer ')) {
      return res.status(401).json({ success: false, authenticated: false, error: 'Missing authorization' });
    }
    const validation = await frontendSessionStore.validateWithDetails(authHeader.substring(7));
    if (!validation.userDid) {
      // error set = transient Supabase failure (retry); null = invalid token.
      return res.status(validation.error ? 503 : 401).json({ success: false, authenticated: false });
    }
    const did = validation.userDid;

    const body = req.body && typeof req.body === 'object' ? req.body : {};
    const action = String(body.action || '');

    // Turning a reminder on needs everything a send needs; turning one off
    // only the tables (lib/push-store.js answers 503 without Supabase).
    if (action !== 'delete' && !pushConfig().configured) {
      return res.status(503).json({ success: false, configured: false, error: 'Reminders are not set up on this server' });
    }

    if (action === 'put') {
      const sub = readSubscription(body.subscription);
      if (!sub) return res.status(400).json({ success: false, error: 'Invalid push subscription' });
      const read = normalizeScheduleInput(body.schedule);
      if (!read.ok) return res.status(400).json({ success: false, error: read.error });
      const saved = await store.upsertSubscription(did, sub);
      // A moment due and not yet sent is kept (push-store.js#upsertSchedule).
      const { next } = await store.upsertSchedule(saved.id, did, read.schedule, Date.now());
      return res.json({ success: true, nextDueAt: next ? new Date(next.at).toISOString() : null });
    }

    if (action === 'delete') {
      const endpoint = body.endpoint;
      if (!isAllowedEndpoint(endpoint)) return res.status(400).json({ success: false, error: 'Invalid endpoint' });
      if (body.checkinId == null) {
        await store.deleteSubscription(did, endpoint);
        return res.json({ success: true, remaining: 0 });
      }
      if (!CHECKIN_ID_RE.test(String(body.checkinId))) {
        return res.status(400).json({ success: false, error: 'Invalid check-in id' });
      }
      const out = await store.deleteSchedule(did, endpoint, String(body.checkinId));
      return res.json({ success: true, remaining: out.remaining });
    }

    if (action === 'status') {
      const endpoint = body.endpoint;
      if (!isAllowedEndpoint(endpoint)) return res.status(400).json({ success: false, error: 'Invalid endpoint' });
      const out = await store.schedulesFor(did, endpoint);
      return res.json({ success: true, subscribed: out.subscribed, checkins: out.checkins });
    }

    return res.status(400).json({ success: false, error: 'Unknown action' });
  } catch (error) {
    const status = Number.isInteger(error?.status) ? error.status : 500;
    if (status === 500) console.error('❌ [Push] subscription error:', error?.message || error);
    res.status(status).json({ success: false, error: status === 500 ? 'Could not update reminders' : error.message });
  }
};
