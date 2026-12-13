/**
 * Scope registry: the outside collections the client metadata declares, and
 * which of them each account chose to connect.
 *
 * Two tables (sql/025_oauth_scopes.sql, both private to the backend):
 *   - trackerapp_oauth_collections: every outside collection anyone asked to
 *     connect. Each one becomes a `repo:<nsid>` word in the client metadata
 *     (lib/scopes.js#declaredScope), which is what lets a sign-in ask for it.
 *   - trackerapp_oauth_wanted: per account, the outside collections it has
 *     connected, so an ordinary sign-in (a new device, a session that ran
 *     out) asks for them again instead of quietly dropping them.
 *
 * Fails soft: with the tables missing (the migration not applied yet) or
 * Supabase down, the registry reads as empty and the app works on the base
 * scope plus the built-in integrations; only connecting a brand-new outside
 * collection is refused, with a code that says why.
 *
 * Authorization servers cache client metadata (the reference PDS for 10
 * minutes), so a collection registered now may not be askable until that
 * cache turns over. `pendingFor` says how long to wait.
 */

const { getSupabaseClient } = require('./supabase');
const { TtlCache } = require('./ttl-cache');
const { connectRefusal, isIntegrationCollection } = require('./scopes');

const COLLECTIONS_TABLE = 'trackerapp_oauth_collections';
const WANTED_TABLE = 'trackerapp_oauth_wanted';

// How long an authorization server may hold an older copy of the client
// metadata. The reference PDS caches it for 600s.
const METADATA_CACHE_MS = parseInt(process.env.OAUTH_METADATA_CACHE_MS, 10) || 10 * 60 * 1000;
// Caps that keep the metadata document a sane size and one account from
// filling it: new collections per account per day, and in all.
const MAX_NEW_PER_ACCOUNT_PER_DAY = parseInt(process.env.OAUTH_MAX_NEW_COLLECTIONS_PER_DAY, 10) || 10;
const MAX_REGISTERED = parseInt(process.env.OAUTH_MAX_REGISTERED_COLLECTIONS, 10) || 400;
// The most outside collections one sign-in may ask for.
const MAX_PER_REQUEST = 10;

// The registered list, per instance, briefly: the metadata endpoint and every
// sign-in read it. Registering clears it.
const listCache = new TtlCache({ ttlMs: 30000, max: 1 });

class RegistryError extends Error {
  constructor(code, message, extra = {}) {
    super(message);
    this.code = code;
    Object.assign(this, extra);
  }
}

function db() {
  return getSupabaseClient();
}

/**
 * Every registered outside collection: [{ nsid, created_at }]. [] when the
 * table isn't there or can't be read (never throws).
 */
async function listRegistered() {
  const hit = listCache.get('all');
  if (hit) return hit;
  const supabase = db();
  if (!supabase) return [];
  try {
    const { data, error } = await supabase
      .from(COLLECTIONS_TABLE)
      .select('nsid, created_at')
      .order('nsid', { ascending: true })
      .limit(MAX_REGISTERED);
    if (error) throw error;
    const rows = (data || []).filter((r) => !connectRefusal(r.nsid));
    listCache.set('all', rows);
    return rows;
  } catch (err) {
    console.warn(`⚠️ [ScopeRegistry] Can't read ${COLLECTIONS_TABLE} (is sql/025 applied?):`, err.message || err);
    return [];
  }
}

async function registeredNsids() {
  return (await listRegistered()).map((r) => r.nsid);
}

/**
 * Make sure each of `nsids` is declared, registering the new ones for `did`.
 * Built-in integrations are always declared and never registered. Throws a
 * RegistryError ('REGISTRY_UNAVAILABLE', 'TOO_MANY_NEW', 'REGISTRY_FULL').
 * Resolves [{ nsid, created_at, isNew }].
 */
async function ensureRegistered(nsids, did) {
  const outside = nsids.filter((n) => !isIntegrationCollection(n));
  if (!outside.length) return [];
  const known = new Map((await listRegistered()).map((r) => [r.nsid, r]));
  const fresh = outside.filter((n) => !known.has(n));
  const out = outside.filter((n) => known.has(n)).map((n) => ({ ...known.get(n), isNew: false }));
  if (!fresh.length) return out;

  const supabase = db();
  if (!supabase) throw new RegistryError('REGISTRY_UNAVAILABLE', 'The app can’t record new connections right now.');
  try {
    if (known.size + fresh.length > MAX_REGISTERED) {
      throw new RegistryError('REGISTRY_FULL', 'The app can’t connect any more kinds of records right now.');
    }
    const since = new Date(Date.now() - 24 * 3600 * 1000).toISOString();
    const { count, error: countError } = await supabase
      .from(COLLECTIONS_TABLE)
      .select('nsid', { count: 'exact', head: true })
      .eq('requested_by', did)
      .gte('created_at', since);
    if (countError) throw countError;
    if ((count || 0) + fresh.length > MAX_NEW_PER_ACCOUNT_PER_DAY) {
      throw new RegistryError('TOO_MANY_NEW', 'You’ve connected a lot of new kinds of records today. Try again tomorrow.');
    }
    const now = new Date().toISOString();
    const { error } = await supabase
      .from(COLLECTIONS_TABLE)
      .upsert(fresh.map((nsid) => ({ nsid, requested_by: did, created_at: now })), { onConflict: 'nsid', ignoreDuplicates: true });
    if (error) throw error;
    listCache.delete('all');
    const after = new Map((await listRegistered()).map((r) => [r.nsid, r]));
    for (const nsid of fresh) out.push({ nsid, created_at: after.get(nsid)?.created_at || now, isNew: true });
    return out;
  } catch (err) {
    if (err instanceof RegistryError) throw err;
    console.warn('⚠️ [ScopeRegistry] Register failed:', err.message || err);
    throw new RegistryError('REGISTRY_UNAVAILABLE', 'The app can’t record new connections right now.');
  }
}

/**
 * Seconds until an authorization server's cached metadata surely names a
 * collection registered at `createdAt`, or 0. Unknown dates wait the whole window.
 */
function pendingFor(createdAt, now = Date.now()) {
  const at = createdAt ? Date.parse(createdAt) : NaN;
  const until = (Number.isFinite(at) ? at : now) + METADATA_CACHE_MS;
  return Math.max(0, Math.ceil((until - now) / 1000));
}

/** The outside collections `did` has connected ([] when unknown; never throws). */
async function wantedBy(did) {
  const supabase = db();
  if (!supabase || !did) return [];
  try {
    const { data, error } = await supabase.from(WANTED_TABLE).select('collections').eq('did', did).maybeSingle();
    if (error) throw error;
    return (data?.collections || []).filter((n) => !connectRefusal(n));
  } catch (err) {
    console.warn(`⚠️ [ScopeRegistry] Can't read ${WANTED_TABLE}:`, err.message || err);
    return [];
  }
}

/**
 * Add `collections` to what `did` has connected (best effort; never throws).
 * Only ever adds: a sign-in that came back narrower (an older server, a
 * fallback to the base scope) must not forget what a tracker relies on.
 */
async function rememberWanted(did, collections) {
  const supabase = db();
  if (!supabase || !did || !collections?.length) return;
  try {
    const before = await wantedBy(did);
    const list = [...new Set([...before, ...collections].filter((n) => !connectRefusal(n)))].sort();
    if (list.length === before.length) return;
    const { error } = await supabase
      .from(WANTED_TABLE)
      .upsert({ did, collections: list, updated_at: new Date().toISOString() }, { onConflict: 'did' });
    if (error) throw error;
  } catch (err) {
    console.warn(`⚠️ [ScopeRegistry] Can't write ${WANTED_TABLE}:`, err.message || err);
  }
}

module.exports = {
  MAX_PER_REQUEST,
  METADATA_CACHE_MS,
  RegistryError,
  listRegistered,
  registeredNsids,
  ensureRegistered,
  pendingFor,
  wantedBy,
  rememberWanted,
};
