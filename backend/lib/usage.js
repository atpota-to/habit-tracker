/**
 * How much the app is used, for its admins (D-71; sql/040).
 *
 * Two things:
 *
 *   noteSeen(did)   an account opened the app. /oauth/session calls it, which
 *                   every launch asks. The database keeps the first and the
 *                   last day of each account and one number per day, week and
 *                   month; it counts an account once in each. Never throws and
 *                   never holds a launch up: a count is worth less than that.
 *   readUsage()     everything the Usage page draws, from one SQL function.
 *
 * Days run in one time zone for everyone, or an account would be counted on
 * two days at once: the owner's, Eastern time (ZONE), or USAGE_TIME_ZONE's (an
 * IANA name, as Europe/London). The page names it. sql/040 starts its counts
 * in ZONE too.
 */

const { TtlCache } = require('./ttl-cache');

const ZONE = 'America/New_York';
const SEEN_FN = 'trackerapp_seen';
const USAGE_FN = 'trackerapp_usage';
// The app's records took their names on this day: one dated before it was made
// by nobody using this app.
const FIRST_DAY = '2026-12-27';
const TOP = 20;
const SEEN_MS = 1500;
const USAGE_MS = 20_000;
const KEEP_MS = 60_000;
/** The function isn't there: sql/040 was never applied. */
const NO_SUCH_FUNCTION = ['PGRST202', '42883'];

class UsageError extends Error {
  /** @param {'NOT_SET_UP'|'UNAVAILABLE'} code */
  constructor(code, message = code) {
    super(message);
    this.name = 'UsageError';
    this.code = code;
  }
}

function client(getClient) {
  return (getClient || require('./supabase').getSupabaseClient)();
}

/** The zone the days run in. A name that isn't one is ZONE, and the log says so. */
function usageTimeZone(env = process.env) {
  const named = String(env.USAGE_TIME_ZONE || '').trim();
  if (!named) return ZONE;
  // An offset ("+05:00") is refused: Postgres reads its sign the other way.
  if (/^[A-Za-z]/.test(named)) {
    try {
      new Intl.DateTimeFormat('en-US', { timeZone: named });
      return named;
    } catch { /* said below */ }
  }
  console.warn(`⚠️ [Usage] USAGE_TIME_ZONE "${named}" isn't a time zone's name; days run in ${ZONE}`);
  return ZONE;
}

/** 'YYYY-MM-DD' in a zone. */
function dayIn(timeZone, at = new Date()) {
  const p = Object.fromEntries(new Intl.DateTimeFormat('en-US', { timeZone, year: 'numeric', month: '2-digit', day: '2-digit' }).formatToParts(at).map((x) => [x.type, x.value]));
  return `${p.year}-${p.month}-${p.day}`;
}

// The day each account was last counted on by this copy of the server, so a
// second launch of a day asks the database nothing. Another copy may ask
// again, and the database then changes nothing.
const counted = new TtlCache({ ttlMs: 26 * 3600_000, max: 20_000 });

/** An account opened the app. Resolves to nothing, always, within SEEN_MS or so. */
async function noteSeen(did, { getClient = null, now = new Date(), cache = counted, env = process.env } = {}) {
  try {
    const db = client(getClient);
    if (!db) return;
    const zone = usageTimeZone(env);
    const today = dayIn(zone, now);
    if (cache.get(did) === today) return;
    const { error } = await db.rpc(SEEN_FN, { p_did: did, p_tz: zone }).abortSignal(AbortSignal.timeout(SEEN_MS));
    // Before sql/040 there is nothing to count into: not asked again today.
    if (!error || NO_SUCH_FUNCTION.includes(error.code)) cache.set(did, today);
    else console.warn('⚠️ [Usage] an open wasn\'t counted:', error.message || error.code || 'no answer');
  } catch (e) {
    console.warn('⚠️ [Usage] an open wasn\'t counted:', (e && e.message) || e);
  }
}

const lastRead = new TtlCache({ ttlMs: KEEP_MS, max: 4 });

/**
 * sql/040's trackerapp_usage with the zone its days run in: `{ timeZone, today,
 * first, counted, totals, day, week, month, top }`. Kept for a minute, since it
 * reads the whole index. Throws UsageError.
 */
async function readUsage({ getClient = null, cache = lastRead, env = process.env } = {}) {
  const timeZone = usageTimeZone(env);
  const kept = cache.get(timeZone);
  if (kept) return kept;
  const db = client(getClient);
  if (!db) throw new UsageError('UNAVAILABLE', 'Supabase unavailable');
  const { data, error } = await db.rpc(USAGE_FN, { p_tz: timeZone, p_from: FIRST_DAY, p_top: TOP }).abortSignal(AbortSignal.timeout(USAGE_MS));
  if (error) throw new UsageError(NO_SUCH_FUNCTION.includes(error.code) ? 'NOT_SET_UP' : 'UNAVAILABLE', error.message || error.code);
  if (!data || typeof data !== 'object' || !Array.isArray(data.day)) throw new UsageError('UNAVAILABLE', `${USAGE_FN} answered ${typeof data}`);
  const usage = { timeZone, ...data };
  cache.set(timeZone, usage);
  return usage;
}

module.exports = { ZONE, FIRST_DAY, TOP, UsageError, usageTimeZone, dayIn, noteSeen, readUsage };
