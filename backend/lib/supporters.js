/**
 * Supporter entitlements, provider-neutral (sql/025_supporters_apple.sql).
 *
 * One PRIVATE row per (provider, external_id) in
 * trackerapp_supporter_entitlements: a Stripe subscription (sub_…), an App
 * Store subscription (its originalTransactionId) or a hand-entered Patreon
 * row. The PUBLIC badge (trackerapp_supporters) is a view over these rows:
 * a DID supports the app while ANY of its rows is active now (the union
 * rule). `isActiveNow` is the JS twin of the view's rule; keep them equal
 * (scripts/check-appstore.mjs asserts the vectors both must satisfy).
 *
 * Writes go through the SQL function trackerapp_apply_entitlement, which
 * applies an event only when it is at least as new as the stored one
 * (`signed_at`), so retried and out-of-order Stripe events and App Store
 * notifications can't move a row backwards. `mergeEntitlement` is its JS
 * twin, used by the check script's fake database.
 *
 * The one other write is `claim`: who holds an App Store purchase is not an
 * event, so it is not ordered. It gives a row nobody holds (did NULL) to a
 * DID and touches no other column (`claimEntitlement` is its JS twin).
 */

const ENTITLEMENTS_TABLE = 'trackerapp_supporter_entitlements';
// Mirrors the view's `interval '1 day'`: an App Store renewal lands a little
// after the old period ends, and a late notification shouldn't blink the badge.
const EXPIRY_SLACK_MS = 24 * 60 * 60 * 1000;
const PROVIDERS = ['apple', 'patreon', 'stripe'];
const STATES = ['active', 'grace', 'billing_retry', 'expired', 'refunded', 'revoked', 'inactive'];
const SUPPORTER_READ_FAILED = 'SUPPORTER_READ_FAILED';
const SUPPORTER_WRITE_FAILED = 'SUPPORTER_WRITE_FAILED';

const ms = (v) => (v == null ? null : typeof v === 'number' ? v : Date.parse(v));
const iso = (v) => (v == null ? null : new Date(ms(v)).toISOString());

function coded(code, message) {
  const err = new Error(message);
  err.code = code;
  return err;
}

/** Does this row make its DID a supporter at `nowMs`? (The view's rule.) */
function isActiveNow(row, nowMs) {
  if (!row || row.did == null || row.counts === false) return false;
  const exp = ms(row.expires_at);
  if (row.state === 'active') return exp == null || exp + EXPIRY_SLACK_MS > nowMs;
  if (row.state === 'grace') {
    const until = row.grace_expires_at != null ? ms(row.grace_expires_at) : exp == null ? null : exp + EXPIRY_SLACK_MS;
    return until != null && until > nowMs;
  }
  return false;
}

/**
 * The status endpoint's `supporter` for one DID's rows:
 *   null                                        no row at all
 *   { active:false, tier, source, sources:[] }  rows, none active (latest row's tier and provider)
 *   { active:true, tier, source, sources }      the most recently updated active row's tier
 *                                               and provider; `sources` every active provider
 */
function supporterUnion(rows, nowMs) {
  const list = (rows || []).filter((r) => r && r.did != null);
  if (!list.length) return null;
  const newest = (a, b) => (ms(b.updated_at) || 0) - (ms(a.updated_at) || 0);
  const active = list.filter((r) => isActiveNow(r, nowMs)).sort(newest);
  if (!active.length) {
    const last = [...list].sort(newest)[0];
    return { active: false, tier: last.tier || null, source: last.provider, sources: [] };
  }
  const sources = PROVIDERS.filter((p) => active.some((r) => r.provider === p));
  return { active: true, tier: active[0].tier || null, source: active[0].provider, sources };
}

/**
 * The JS twin of trackerapp_apply_entitlement's ON CONFLICT rule: the stored
 * row after `incoming` (or `existing` unchanged, `applied:false`, when the
 * incoming event is older than the stored one). `did`, `tier`, `product_id`
 * and `customer_ref` only ever fill in or change, never clear.
 */
function mergeEntitlement(existing, incoming, nowMs = Date.now()) {
  if (!existing) return { row: { ...incoming, created_at: iso(nowMs), updated_at: iso(nowMs) }, applied: true };
  const older = existing.signed_at != null && incoming.signed_at != null && ms(incoming.signed_at) < ms(existing.signed_at);
  if (older) return { row: existing, applied: false };
  return {
    applied: true,
    row: {
      ...existing,
      ...incoming,
      did: incoming.did ?? existing.did ?? null,
      tier: incoming.tier ?? existing.tier ?? null,
      product_id: incoming.product_id ?? existing.product_id ?? null,
      environment: incoming.environment ?? existing.environment ?? null,
      customer_ref: incoming.customer_ref ?? existing.customer_ref ?? null,
      signed_at: incoming.signed_at ?? existing.signed_at ?? null,
      created_at: existing.created_at,
      updated_at: iso(nowMs),
    },
  };
}

/**
 * The JS twin of the store's `claim`: a row nobody holds goes to `did`, and
 * nothing else about it changes. A row that is missing or already held is
 * left as it is (`claimed:false`), whoever holds it.
 */
function claimEntitlement(existing, did, nowMs = Date.now()) {
  if (!existing || existing.did != null || !did) return { row: existing || null, claimed: false };
  return { row: { ...existing, did, updated_at: iso(nowMs) }, claimed: true };
}

/** Row fields from an entitlement event (camelCase in, the table's columns out). */
function toRow(e) {
  if (!PROVIDERS.includes(e.provider)) throw new Error(`Unknown provider ${e.provider}`);
  if (!STATES.includes(e.state)) throw new Error(`Unknown state ${e.state}`);
  return {
    provider: e.provider,
    external_id: String(e.externalId),
    did: e.did ?? null,
    state: e.state,
    tier: e.tier ?? null,
    product_id: e.productId ?? null,
    environment: e.environment ?? null,
    counts: e.counts !== false,
    expires_at: iso(e.expiresAt),
    grace_expires_at: iso(e.graceExpiresAt),
    will_renew: e.willRenew ?? null,
    customer_ref: e.customerRef ?? null,
    signed_at: iso(e.signedAt),
  };
}

/** Live database access (service role). The check script swaps in a fake. */
function liveStore() {
  const { getSupabaseClient } = require('./supabase');
  // Every failure leaves here coded, whether Supabase is missing, answered an
  // error or the request threw: "couldn't ask" is never "not a supporter".
  const ask = async (code, query) => {
    const supabase = getSupabaseClient();
    if (!supabase) throw coded(code, 'Supabase unavailable');
    let data;
    let error;
    try {
      ({ data, error } = await query(supabase));
    } catch (e) {
      error = e || { message: 'the request threw' };
    }
    if (error) throw coded(code, error.message || 'the request failed');
    return data;
  };
  return {
    async apply(e) {
      const r = toRow(e);
      const data = await ask(SUPPORTER_WRITE_FAILED, (db) => db.rpc('trackerapp_apply_entitlement', {
        p_provider: r.provider, p_external_id: r.external_id, p_did: r.did, p_state: r.state,
        p_tier: r.tier, p_product_id: r.product_id, p_environment: r.environment, p_counts: r.counts,
        p_expires_at: r.expires_at, p_grace_expires_at: r.grace_expires_at, p_will_renew: r.will_renew,
        p_customer_ref: r.customer_ref, p_signed_at: r.signed_at,
      }));
      return Array.isArray(data) && data.length ? data[0] : null; // null: older than the stored event
    },
    /** Gives a row nobody holds to `did`; the row, or null when it is held or missing. */
    async claim(provider, externalId, did) {
      const data = await ask(SUPPORTER_WRITE_FAILED, (db) => db.from(ENTITLEMENTS_TABLE)
        .update({ did, updated_at: new Date().toISOString() })
        .eq('provider', provider).eq('external_id', String(externalId)).is('did', null)
        .select('*'));
      return Array.isArray(data) && data.length ? data[0] : null;
    },
    async byExternalId(provider, externalId) {
      const data = await ask(SUPPORTER_READ_FAILED, (db) => db.from(ENTITLEMENTS_TABLE).select('*')
        .eq('provider', provider).eq('external_id', String(externalId)).maybeSingle());
      return data || null;
    },
    async forDid(did) {
      const data = await ask(SUPPORTER_READ_FAILED, (db) => db.from(ENTITLEMENTS_TABLE).select('*').eq('did', did));
      return data || [];
    },
  };
}

/** `{ rows, supporter }` for a DID; throws SUPPORTER_READ_FAILED when it couldn't ask. */
async function readSupport(did, { store = liveStore(), nowMs = Date.now() } = {}) {
  if (!did) return { rows: [], supporter: null };
  const rows = await store.forDid(did);
  return { rows, supporter: supporterUnion(rows, nowMs) };
}

module.exports = {
  ENTITLEMENTS_TABLE,
  EXPIRY_SLACK_MS,
  PROVIDERS,
  STATES,
  SUPPORTER_READ_FAILED,
  SUPPORTER_WRITE_FAILED,
  isActiveNow,
  supporterUnion,
  mergeEntitlement,
  claimEntitlement,
  toRow,
  liveStore,
  readSupport,
};
