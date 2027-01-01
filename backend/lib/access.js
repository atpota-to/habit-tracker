/**
 * Who has full access without paying, and who may change that (sql/037, D-55).
 *
 * Two kinds: people an admin added ('grant' rows of
 * trackerapp_supporter_entitlements, the role in `tier`), and everyone with an
 * active paid membership of Anisota, which nobody adds and nobody here can
 * take away: only how many they are is ever said. lib/supporters.js counts
 * both as support.
 *
 * The one write is the SQL function trackerapp_set_access, which checks that
 * whoever asks is an admin and keeps the last one on the list, in the same
 * transaction. So a role taken away counts from the next call, whatever the
 * browser still shows.
 */

const { ENTITLEMENTS_TABLE, ANISOTA_VIEW, NO_SUCH_TABLE } = require('./supporters');

const ROLES = ['admin', 'member'];
const MAX_DID = 256;
// The SQL's own rule (trackerapp_set_access).
const DID_RE = /^did:[a-z0-9]+:[a-zA-Z0-9._:%-]+$/;
// As many rows as PostgREST gives at once, and more than anyone adds by hand.
const MAX_PEOPLE = 1000;

const isDid = (v) => typeof v === 'string' && v.length <= MAX_DID && DID_RE.test(v);

function client(getClient) {
  const supabase = (getClient || require('./supabase').getSupabaseClient)();
  if (!supabase) throw new Error('Supabase unavailable');
  return supabase;
}

/** May this account change the list? Asked of its own row, not of the list. */
async function isAdminNow(did, { getClient = null } = {}) {
  const { data, error } = await client(getClient)
    .from(ENTITLEMENTS_TABLE)
    .select('did')
    .eq('provider', 'grant')
    .eq('did', did)
    .eq('state', 'active')
    .eq('tier', 'admin')
    .limit(1);
  if (error) throw new Error(error.message);
  return Array.isArray(data) && data.length > 0;
}

/** Everyone added, as the screen lists them: `[{ did, role }]`, the admins first, each in the order they were added. */
async function listPeople({ getClient = null } = {}) {
  const { data, error } = await client(getClient)
    .from(ENTITLEMENTS_TABLE)
    .select('did, tier, created_at')
    .eq('provider', 'grant')
    .eq('state', 'active')
    .order('created_at', { ascending: true })
    .limit(MAX_PEOPLE);
  if (error) throw new Error(error.message);
  const people = (data || []).filter((r) => r.did).map((r) => ({ did: r.did, role: r.tier === 'admin' ? 'admin' : 'member' }));
  return [...people.filter((p) => p.role === 'admin'), ...people.filter((p) => p.role !== 'admin')];
}

/** How many have it through Anisota: a count, or null when it can't be said (no sql/037, or no answer). */
async function countAnisota({ getClient = null } = {}) {
  const { count, error } = await client(getClient).from(ANISOTA_VIEW).select('did', { count: 'exact', head: true }).eq('active', true);
  // A HEAD request's error has no body, so it may carry no code.
  if (error && !NO_SUCH_TABLE.includes(error.code)) console.warn('⚠️ [Access] couldn\'t count Anisota\'s members:', error.message || error.code || 'no answer');
  return error || !Number.isInteger(count) ? null : count;
}

/**
 * Give `did` a role, or take it away (`role` null), as `by`. Answers 'ok',
 * 'not_admin' or 'last_admin'; throws when the database didn't.
 */
async function setAccess({ did, role, by }, { getClient = null } = {}) {
  const { data, error } = await client(getClient).rpc('trackerapp_set_access', { p_did: did, p_role: role, p_by: by });
  if (error) throw new Error(error.message);
  if (!['ok', 'not_admin', 'last_admin'].includes(data)) throw new Error(`trackerapp_set_access answered ${JSON.stringify(data)}`);
  return data;
}

module.exports = { ROLES, isDid, isAdminNow, listPeople, countAnisota, setAccess };
