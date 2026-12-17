/**
 * Supporter entitlements, provider-neutral (sql/027_supporters_apple.sql).
 *
 * One PRIVATE row per (provider, external_id) in
 * trackerapp_supporter_entitlements: a Stripe subscription (sub_…), an App
 * Store subscription (its originalTransactionId) or a hand-entered Patreon
 * row. The PUBLIC badge (trackerapp_supporters) is a view over these rows:
 * a DID supports the app while ANY of its rows is active now (the union
 * rule), and the view lists only those DIDs (anyone else is absent, never
 * 'inactive'). `isActiveNow` is the JS twin of the view's rule; keep them
 * equal (scripts/check-appstore.mjs runs the vectors through the JS and
 * checks sql/027's rule text against these constants; it runs no SQL).
 *
 * Writes go through the SQL function trackerapp_apply_entitlement, which
 * applies an event only when it is at least as new as the stored one
 * (`signed_at`), so retried and out-of-order Stripe events and App Store
 * notifications can't move a row backwards. `mergeEntitlement` is its JS
 * twin, used by the check script's fake database. The one other write is
 * trackerapp_claim_entitlement (JS twin `claimEntitlement`), which fills an
 * empty did and nothing else: a verify applies an unclaimed purchase's event
 * without a did, then claims it there, so the first account keeps it and a
 * stale event still claims it.
 *
 * Nothing here requires a dependency at load time, so the check scripts load
 * it without Supabase; `liveStore` takes the client getter (lib/stripe.js
 * passes its own) and otherwise requires ./supabase when first used.
 */

const ENTITLEMENTS_TABLE = 'trackerapp_supporter_entitlements';
// Mirrors the view's `interval '1 day'`: an App Store renewal lands a little
// after the old period ends, and a late notification shouldn't blink the badge.
const EXPIRY_SLACK_MS = 24 * 60 * 60 * 1000;
// Mirrors the write path's `NOW() + interval '5 minutes'`: the latest an
// event's signed_at may count as, so a future-dated one can't hold a row.
const SIGNED_AT_SLACK_MS = 5 * 60 * 1000;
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

const newestFirst = (a, b) => (ms(b.updated_at) || 0) - (ms(a.updated_at) || 0);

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
  const active = list.filter((r) => isActiveNow(r, nowMs)).sort(newestFirst);
  if (!active.length) {
    const last = [...list].sort(newestFirst)[0];
    return { active: false, tier: last.tier || null, source: last.provider, sources: [] };
  }
  const sources = PROVIDERS.filter((p) => active.some((r) => r.provider === p));
  return { active: true, tier: active[0].tier || null, source: active[0].provider, sources };
}

/**
 * The Stripe customer to open the billing portal for: the newest Stripe row
 * that counts now and names one, else the newest Stripe row that names one
 * (a lapsed supporter still reaches the portal). Preferring the active one
 * means a newer row that isn't this account's own paying subscription can
 * never take over Manage.
 */
function stripeCustomerOf(rows, nowMs = Date.now()) {
  const named = (rows || []).filter((r) => r && r.provider === 'stripe' && r.customer_ref).sort(newestFirst);
  const row = named.find((r) => isActiveNow(r, nowMs)) || named[0];
  return row ? row.customer_ref : null;
}

/**
 * The JS twin of trackerapp_apply_entitlement's ON CONFLICT rule: the stored
 * row after `incoming` (or `existing` unchanged, `applied:false`, when the
 * incoming event is older than the stored one). `did`, `tier`, `product_id`,
 * `environment` and `customer_ref` only ever fill in or change, never clear.
 * An incoming signed_at counts as at most `nowMs` + 5 minutes.
 */
function mergeEntitlement(existing, incomingRaw, nowMs = Date.now()) {
  const incoming = incomingRaw.signed_at == null
    ? incomingRaw
    : { ...incomingRaw, signed_at: iso(Math.min(ms(incomingRaw.signed_at), nowMs + SIGNED_AT_SLACK_MS)) };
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
 * The JS twin of trackerapp_claim_entitlement: the stored row with `did`
 * filled when it had none (`applied:true`), else unchanged (`applied:false`:
 * no row, already claimed, or no DID to give). Nothing else changes, so a
 * claim never revives a state or moves signed_at.
 */
function claimEntitlement(existing, did, nowMs = Date.now()) {
  if (!existing || existing.did != null || did == null) return { row: existing || null, applied: false };
  return { row: { ...existing, did, updated_at: iso(nowMs) }, applied: true };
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

/**
 * Live database access (service role). `getClient` is the Supabase client
 * getter (lib/supabase#getSupabaseClient when omitted). The check script swaps
 * in a fake store instead.
 */
function liveStore(getClient = null) {
  const db = () => {
    const get = getClient || require('./supabase').getSupabaseClient;
    const supabase = get();
    if (!supabase) throw coded(SUPPORTER_READ_FAILED, 'Supabase unavailable');
    return supabase;
  };
  // A thrown request (a network failure) reads as the coded error too.
  const run = async (code, fn) => {
    let out;
    try {
      out = await fn(db());
    } catch (e) {
      if (e && e.code === SUPPORTER_READ_FAILED) throw code === SUPPORTER_READ_FAILED ? e : coded(code, e.message);
      throw coded(code, (e && e.message) || 'request threw');
    }
    if (out.error) throw coded(code, out.error.message);
    return out.data;
  };
  return {
    async apply(e) {
      const r = toRow(e);
      const data = await run(SUPPORTER_WRITE_FAILED, (supabase) => supabase.rpc('trackerapp_apply_entitlement', {
        p_provider: r.provider, p_external_id: r.external_id, p_did: r.did, p_state: r.state,
        p_tier: r.tier, p_product_id: r.product_id, p_environment: r.environment, p_counts: r.counts,
        p_expires_at: r.expires_at, p_grace_expires_at: r.grace_expires_at, p_will_renew: r.will_renew,
        p_customer_ref: r.customer_ref, p_signed_at: r.signed_at,
      }));
      return Array.isArray(data) && data.length ? data[0] : null; // null: older than the stored event
    },
    /** Fill an unclaimed row's did; the row, or null when it already had one. */
    async claim(provider, externalId, did) {
      const data = await run(SUPPORTER_WRITE_FAILED, (supabase) => supabase.rpc('trackerapp_claim_entitlement', {
        p_provider: provider, p_external_id: String(externalId), p_did: did,
      }));
      return Array.isArray(data) && data.length ? data[0] : null;
    },
    async byExternalId(provider, externalId) {
      const data = await run(SUPPORTER_READ_FAILED, (supabase) => supabase.from(ENTITLEMENTS_TABLE).select('*')
        .eq('provider', provider).eq('external_id', String(externalId)).maybeSingle());
      return data || null;
    },
    async forDid(did) {
      const data = await run(SUPPORTER_READ_FAILED, (supabase) => supabase.from(ENTITLEMENTS_TABLE).select('*').eq('did', did));
      return Array.isArray(data) ? data : [];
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
  SIGNED_AT_SLACK_MS,
  PROVIDERS,
  STATES,
  SUPPORTER_READ_FAILED,
  SUPPORTER_WRITE_FAILED,
  isActiveNow,
  supporterUnion,
  stripeCustomerOf,
  mergeEntitlement,
  claimEntitlement,
  toRow,
  liveStore,
  readSupport,
};
