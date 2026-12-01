/**
 * Check-in reminders: the two private tables (sql/024_push_reminders.sql).
 *
 * Service-role only, like trackerapp_reports: the client roles can't read or
 * write either table, so every row passes through here. A subscription is one
 * browser's Web Push endpoint and keys; a schedule is one check-in that browser
 * asked to be reminded about, with that device's times or window and time
 * zone (decision D-1's note) and its next moment.
 *
 * Every function returns plain data or throws an Error with `status` set when
 * the caller should answer something other than 500 (503: no Supabase).
 */

const { getSupabaseClient } = require('./supabase');
const { keepDueMoment, nextMoment } = require('./push-schedule');

const SUBS = 'trackerapp_push_subscriptions';
const SCHEDULES = 'trackerapp_push_schedules';

/** A browser may hold reminders for at most this many check-ins (the check-ins record holds 32). */
const MAX_SCHEDULES_PER_SUBSCRIPTION = 32;
/** And one account at most this many browsers. */
const MAX_SUBSCRIPTIONS_PER_DID = 20;

function db() {
  const supabase = getSupabaseClient();
  if (!supabase) {
    const err = new Error('Reminders are not available right now');
    err.status = 503;
    throw err;
  }
  return supabase;
}

function fail(label, error) {
  const err = new Error(`${label}: ${error?.message || error}`);
  err.cause = error;
  throw err;
}

const nowIso = () => new Date().toISOString();

/** The row for an endpoint, whoever owns it: { id, did } or null. */
async function findSubscription(endpoint) {
  const { data, error } = await db().from(SUBS).select('id, did').eq('endpoint', endpoint).maybeSingle();
  if (error) fail('find subscription', error);
  return data || null;
}

/** This account's row for an endpoint: { id, did } or null. */
async function ownSubscription(did, endpoint) {
  const { data, error } = await db().from(SUBS).select('id, did').eq('endpoint', endpoint).eq('did', did).maybeSingle();
  if (error) fail('find subscription', error);
  return data || null;
}

/**
 * Store a browser's subscription for `did`: { id }. A browser that was signed
 * in as someone else last (its endpoint is already here under another DID)
 * loses that account's schedules first, so nobody is ever reminded about
 * another account's check-ins.
 */
async function upsertSubscription(did, { endpoint, p256dh, auth }) {
  const existing = await findSubscription(endpoint);
  if (existing && existing.did !== did) {
    const { error } = await db().from(SCHEDULES).delete().eq('subscription_id', existing.id);
    if (error) fail('clear schedules', error);
  }
  if (!existing || existing.did !== did) {
    const { count, error } = await db().from(SUBS).select('id', { count: 'exact', head: true }).eq('did', did);
    if (error) fail('count subscriptions', error);
    if ((count || 0) >= MAX_SUBSCRIPTIONS_PER_DID) {
      const err = new Error('Too many devices have reminders on. Turn them off on one you no longer use.');
      err.status = 409;
      throw err;
    }
  }
  const { data, error } = await db()
    .from(SUBS)
    .upsert({ did, endpoint, p256dh, auth, failures: 0, updated_at: nowIso() }, { onConflict: 'endpoint' })
    .select('id')
    .single();
  if (error) fail('save subscription', error);
  return { id: data.id };
}

/**
 * Store one check-in's schedule on a subscription, with its next moment, and
 * return { id, next } (`next`: { at, date, n } | null).
 *
 * The next moment is worked out from `nowMs`, except that a moment already
 * due and not yet sent (the cron runs every few minutes, an outside scheduler
 * can be later) is kept when the new schedule still has it, so a save at
 * 20:32 doesn't lose 20:30's reminder (push-schedule.js#keepDueMoment). The
 * write bumps `claim` and only lands while `claim` is what was read, so a send
 * run that read the row before this write can't claim it afterwards (and
 * overwrite the new schedule's next moment with the old one's); if a run
 * claimed it in between, this reads the row again and retries.
 */
async function upsertSchedule(subscriptionId, did, schedule, nowMs = Date.now()) {
  for (let attempt = 0; attempt < 3; attempt++) {
    const { data: have, error: e1 } = await db()
      .from(SCHEDULES)
      .select('id, checkin_id, claim, next_due_at, next_due_date, next_due_n')
      .eq('subscription_id', subscriptionId);
    if (e1) fail('list schedules', e1);
    const rows = have || [];
    const existing = rows.find((r) => r.checkin_id === schedule.checkinId) || null;
    if (!existing && rows.length >= MAX_SCHEDULES_PER_SUBSCRIPTION) {
      const err = new Error('This device has reminders for as many check-ins as it can.');
      err.status = 409;
      throw err;
    }
    const next = keepDueMoment(existing, schedule, nowMs) || nextMoment(schedule, nowMs);
    const row = {
      name: schedule.name,
      kind: schedule.kind,
      count: schedule.count,
      days: schedule.days,
      times: schedule.times,
      window_from: schedule.window?.from ?? null,
      window_to: schedule.window?.to ?? null,
      timezone: schedule.timezone,
      paused: schedule.paused === true,
      paused_until: schedule.pausedUntil || null,
      ...nextColumns(next),
      updated_at: nowIso(),
    };
    if (existing) {
      const claim = existing.claim || 0;
      const { data, error } = await db()
        .from(SCHEDULES)
        .update({ ...row, claim: claim + 1 })
        .eq('id', existing.id)
        .eq('claim', claim)
        .select('id');
      if (error) fail('save schedule', error);
      if (Array.isArray(data) && data.length) return { id: data[0].id, next };
      continue; // a send run claimed it meanwhile: read it again
    }
    const { data, error } = await db()
      .from(SCHEDULES)
      .insert({ subscription_id: subscriptionId, did, checkin_id: schedule.checkinId, ...row })
      .select('id')
      .single();
    if (!error) return { id: data.id, next };
    if (error.code !== '23505') fail('save schedule', error); // not a racing insert of the same row
  }
  const err = new Error('Reminders are busy just now. Try again.');
  err.status = 503;
  throw err;
}

function nextColumns(next) {
  return next
    ? { next_due_at: new Date(next.at).toISOString(), next_due_date: next.date, next_due_n: next.n }
    : { next_due_at: null, next_due_date: null, next_due_n: null };
}

/**
 * Turn one check-in's reminder off on this browser; when it was the last one,
 * the subscription goes too. Returns { remaining } (0 when nothing is left or
 * there was nothing here).
 */
async function deleteSchedule(did, endpoint, checkinId) {
  const sub = await ownSubscription(did, endpoint);
  if (!sub) return { remaining: 0 };
  const { error } = await db().from(SCHEDULES).delete().eq('subscription_id', sub.id).eq('checkin_id', checkinId);
  if (error) fail('delete schedule', error);
  const { count, error: e2 } = await db()
    .from(SCHEDULES)
    .select('id', { count: 'exact', head: true })
    .eq('subscription_id', sub.id);
  if (e2) fail('count schedules', e2);
  if (!count) await deleteSubscriptionById(sub.id);
  return { remaining: count || 0 };
}

/** Forget a browser for this account (its schedules go with it). */
async function deleteSubscription(did, endpoint) {
  const { error } = await db().from(SUBS).delete().eq('endpoint', endpoint).eq('did', did);
  if (error) fail('delete subscription', error);
}

async function deleteSubscriptionById(id) {
  const { error } = await db().from(SUBS).delete().eq('id', id);
  if (error) fail('delete subscription', error);
}

/** Sign-out: every browser of the account (logout already ends every session of it). */
/** Every browser subscription of an account: [{ id, endpoint, p256dh, auth, failures }]. */
async function subscriptionsForDid(did) {
  const { data, error } = await db().from(SUBS).select('id, endpoint, p256dh, auth, failures').eq('did', did).limit(MAX_SUBSCRIPTIONS_PER_DID);
  if (error) fail('list subscriptions', error);
  return data || [];
}

async function deleteSubscriptionsForDid(did) {
  const { error } = await db().from(SUBS).delete().eq('did', did);
  if (error) fail('delete subscriptions', error);
}

async function deleteScheduleById(id) {
  const { error } = await db().from(SCHEDULES).delete().eq('id', id);
  if (error) fail('delete schedule', error);
}

/** The check-ins this browser has reminders for: [{ checkinId, nextDueAt }]. */
async function schedulesFor(did, endpoint) {
  const sub = await ownSubscription(did, endpoint);
  if (!sub) return { subscribed: false, checkins: [] };
  const { data, error } = await db()
    .from(SCHEDULES)
    .select('checkin_id, next_due_at')
    .eq('subscription_id', sub.id);
  if (error) fail('list schedules', error);
  return {
    subscribed: true,
    checkins: (data || []).map((r) => ({ checkinId: r.checkin_id, nextDueAt: r.next_due_at || null })),
  };
}

/** The schedules due at `now`, oldest first, each with its subscription. */
async function dueSchedules(now, limit) {
  const { data, error } = await db()
    .from(SCHEDULES)
    .select(`*, subscription:${SUBS}(id, did, endpoint, p256dh, auth, failures)`)
    .not('next_due_at', 'is', null)
    .lte('next_due_at', new Date(now).toISOString())
    .order('next_due_at', { ascending: true })
    .limit(limit);
  if (error) fail('list due schedules', error);
  return data || [];
}

/**
 * Claim a due row for this run and move it on to `next` in one write: only
 * the run whose `claim` still matches wins, so two overlapping runs never send
 * the same moment twice. `patch` carries any fresher shape read from the PDS.
 * Returns true when this run won.
 */
async function claimSchedule(row, next, patch = {}) {
  const { data, error } = await db()
    .from(SCHEDULES)
    .update({ ...patch, ...nextColumns(next), claim: (row.claim || 0) + 1, updated_at: nowIso() })
    .eq('id', row.id)
    .eq('claim', row.claim || 0)
    .select('id');
  if (error) fail('claim schedule', error);
  return Array.isArray(data) && data.length > 0;
}

async function markSent(scheduleId, subscriptionId, at) {
  const iso = new Date(at).toISOString();
  const { error } = await db().from(SCHEDULES).update({ last_sent_at: iso }).eq('id', scheduleId);
  if (error) fail('mark sent', error);
  const { error: e2 } = await db().from(SUBS).update({ last_sent_at: iso, failures: 0 }).eq('id', subscriptionId);
  if (e2) fail('mark sent', e2);
}

async function markFailure(subscriptionId, failures) {
  const { error } = await db()
    .from(SUBS)
    .update({ failures, updated_at: nowIso() })
    .eq('id', subscriptionId);
  if (error) fail('mark failure', error);
}

module.exports = {
  subscriptionsForDid,
  MAX_SCHEDULES_PER_SUBSCRIPTION,
  MAX_SUBSCRIPTIONS_PER_DID,
  upsertSubscription,
  upsertSchedule,
  deleteSchedule,
  deleteSubscription,
  deleteSubscriptionById,
  deleteSubscriptionsForDid,
  deleteScheduleById,
  schedulesFor,
  dueSchedules,
  claimSchedule,
  markSent,
  markFailure,
};
