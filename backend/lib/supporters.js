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
 * Three kinds of row pay nothing and count all the same (D-55, D-78): 'grant',
 * full access given by hand (lib/access.js), and 'anisota', an active paid
 * membership of Anisota, which is no row of ours but one made here from the
 * view trackerapp_anisota_members as it is read. And one is earned:
 * 'invites' (sql/042, D-78, lib/invites.js), months for the friends someone
 * brought, which end on their date.
 *
 * Payments are written through the SQL function trackerapp_apply_entitlement, which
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
const ANISOTA_VIEW = 'trackerapp_anisota_members';
// Mirrors the view's `interval '1 day'`: an App Store renewal lands a little
// after the old period ends, and a late notification shouldn't blink the badge.
const EXPIRY_SLACK_MS = 24 * 60 * 60 * 1000;
// Mirrors the write path's `NOW() + interval '5 minutes'`: the latest an
// event's signed_at may count as, so a future-dated one can't hold a row.
const SIGNED_AT_SLACK_MS = 5 * 60 * 1000;
// Mirrors sql/028's `INTERVAL '60 days'`: a row this long past its date is over,
// whatever its last event said (Apple retries a payment for 60 days).
const OVERDUE_MS = 60 * 24 * 60 * 60 * 1000;
const PROVIDERS = ['apple', 'patreon', 'stripe'];
// What counts and costs nothing here. Never written by a payment's event.
const GIVEN = ['anisota', 'grant', 'invites'];
const STATES = ['active', 'grace', 'billing_retry', 'expired', 'refunded', 'revoked', 'inactive'];
const SUPPORTER_READ_FAILED = 'SUPPORTER_READ_FAILED';
const SUPPORTER_WRITE_FAILED = 'SUPPORTER_WRITE_FAILED';
// PostgREST's for a table it doesn't know, and Postgres's own.
const NO_SUCH_TABLE = ['PGRST205', '42P01'];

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

// Not over: what 028 answers as `support` when an account is deleted.
const LIVE_STATES = ['active', 'grace', 'billing_retry'];

/** Access nobody pays this app for: nothing to manage, cancel or bill. */
const isGiven = (row) => GIVEN.includes(row?.provider);

/**
 * What still bills this DID, or may: every row not over, in any environment
 * (a reviewer's Sandbox purchase too), whether or not it lights the badge.
 *   [{ provider, renews: true | false | null, until: ISO | null }]
 * The page that deletes an account says these before and after
 * (docs/design/account-deletion.md §9.2). The same rule as sql/028's `support`.
 */
function billingOf(rows, nowMs) {
  return (rows || [])
    .filter((r) => r && r.did != null && !isGiven(r) && LIVE_STATES.includes(r.state) && (r.expires_at == null || ms(r.expires_at) > nowMs - OVERDUE_MS))
    .map((r) => ({ provider: r.provider, renews: r.will_renew ?? null, until: iso(r.expires_at) }));
}

/** When a row that doesn't count now stopped counting (ms), or null when it can't be told. */
function endOf(row) {
  const heard = ms(row.signed_at) ?? ms(row.updated_at);
  // Months that were earned stop on their date, with nothing heard then.
  if (row.provider === 'invites') return ms(row.expires_at) ?? heard;
  // Taken back (a refund, a family's revoke): when that was, whatever it had paid to.
  if (row.provider !== 'apple' || row.state === 'refunded' || row.state === 'revoked') return heard;
  return ms(row.grace_expires_at) ?? ms(row.expires_at) ?? heard;
}

/**
 * When this DID's support ended (ISO), the latest of its rows': null while any
 * counts, and for a DID that never supported. The free limits wait 30 days
 * from it (the apps' limits rule, D-43). A row that never counted (a Sandbox
 * purchase) or was never one of our plans is no support that ended.
 */
function supportEndedAt(rows, nowMs) {
  const mine = (rows || []).filter((r) => r && r.did != null && r.counts !== false);
  if (mine.some((r) => isActiveNow(r, nowMs))) return null;
  const ends = mine
    .filter((r) => r.provider !== 'stripe' || r.tier)
    .map(endOf)
    .filter((t) => Number.isFinite(t));
  return ends.length ? iso(Math.min(Math.max(...ends), nowMs)) : null;
}

const newestFirst = (a, b) => (ms(b.updated_at) || 0) - (ms(a.updated_at) || 0);
// What is paid for here before what is given, each newest first: support
// someone pays for is the one they may need to change.
const paidFirst = (a, b) => (isGiven(a) ? 1 : 0) - (isGiven(b) ? 1 : 0) || newestFirst(a, b);

/**
 * The status endpoint's `supporter` for one DID's rows:
 *   null                                        no row at all
 *   { active:false, tier, source, sources:[] }  rows, none active (latest row's tier and provider)
 *   { active:true, tier, source, sources }      the most recently updated active row's tier
 *                                               and provider, one that is paid for before one
 *                                               that is given; `sources` every active provider
 * Each with `endedAt` (supportEndedAt), null while active.
 */
function supporterUnion(rows, nowMs) {
  const list = (rows || []).filter((r) => r && r.did != null);
  if (!list.length) return null;
  const active = list.filter((r) => isActiveNow(r, nowMs)).sort(paidFirst);
  if (!active.length) {
    const last = [...list].sort(newestFirst)[0];
    return { active: false, tier: last.tier || null, source: last.provider, sources: [], endedAt: supportEndedAt(list, nowMs) };
  }
  const sources = [...PROVIDERS, ...GIVEN].filter((p) => active.some((r) => r.provider === p));
  return { active: true, tier: active[0].tier || null, source: active[0].provider, sources, endedAt: null };
}

/** May this DID change who has full access? Its own grant says so, while it counts. */
const isAdmin = (rows) => (rows || []).some((r) => r && r.provider === 'grant' && r.did != null && r.state === 'active' && r.tier === 'admin');

/** A row of trackerapp_anisota_members as an entitlement: one that ended counts from then (supportEndedAt). */
function anisotaRow(member) {
  if (!member || !member.did) return null;
  return {
    provider: 'anisota',
    external_id: member.did,
    did: member.did,
    state: member.active === true ? 'active' : 'inactive',
    tier: member.tier || null,
    counts: true,
    signed_at: member.changed_at || null,
    updated_at: member.changed_at || null,
  };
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
 * A Stripe row whose account is gone (deleted, sql/028) never gets one again,
 * nor a customer: a webhook that read it a moment before can't undo that.
 * An incoming signed_at counts as at most `nowMs` + 5 minutes.
 */
function mergeEntitlement(existing, incomingRaw, nowMs = Date.now()) {
  const incoming = incomingRaw.signed_at == null
    ? incomingRaw
    : { ...incomingRaw, signed_at: iso(Math.min(ms(incomingRaw.signed_at), nowMs + SIGNED_AT_SLACK_MS)) };
  if (!existing) return { row: { ...incoming, created_at: iso(nowMs), updated_at: iso(nowMs) }, applied: true };
  const older = existing.signed_at != null && incoming.signed_at != null && ms(incoming.signed_at) < ms(existing.signed_at);
  if (older) return { row: existing, applied: false };
  const unowned = existing.provider === 'stripe' && existing.did == null;
  return {
    applied: true,
    row: {
      ...existing,
      ...incoming,
      did: unowned ? null : incoming.did ?? existing.did ?? null,
      tier: incoming.tier ?? existing.tier ?? null,
      product_id: incoming.product_id ?? existing.product_id ?? null,
      environment: incoming.environment ?? existing.environment ?? null,
      customer_ref: unowned ? null : incoming.customer_ref ?? existing.customer_ref ?? null,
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
    if (out.error) throw Object.assign(coded(code, out.error.message), { db: out.error.code });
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
    /**
     * This DID's Anisota membership as an entitlement, or null: no membership,
     * or a database without sql/037, where nobody has access through it.
     */
    async anisotaFor(did) {
      let data;
      try {
        data = await run(SUPPORTER_READ_FAILED, (supabase) => supabase.from(ANISOTA_VIEW).select('did, tier, active, changed_at').eq('did', did).limit(1));
      } catch (e) {
        if (NO_SUCH_TABLE.includes(e.db)) return null;
        throw e;
      }
      return anisotaRow(Array.isArray(data) ? data[0] : null);
    },
    /**
     * The live Stripe rows with no account: subscriptions of deleted accounts
     * still to cancel (lib/stripe.js#cancelUnowned), the longest waiting first.
     * Never 016's 'legacy:<did>' rows, which name no subscription.
     */
    async unownedStripe({ ids = null, limit = 20 } = {}) {
      const data = await run(SUPPORTER_READ_FAILED, (supabase) => {
        let q = supabase.from(ENTITLEMENTS_TABLE).select('external_id, tier')
          .eq('provider', 'stripe').is('did', null).in('state', LIVE_STATES).not('external_id', 'like', 'legacy:%');
        if (ids) q = q.in('external_id', ids);
        return q.order('updated_at', { ascending: true }).limit(limit);
      });
      return Array.isArray(data) ? data : [];
    },
    /** One of them is over (`done`), or goes to the end of the line. */
    async settleUnowned(externalId, done) {
      await run(SUPPORTER_WRITE_FAILED, (supabase) => supabase.from(ENTITLEMENTS_TABLE)
        .update({ ...(done ? { state: 'inactive' } : {}), updated_at: new Date().toISOString() })
        .eq('provider', 'stripe').eq('external_id', String(externalId)).is('did', null));
    },
    /** Is anything of this account ours still? (sql/028's trackerapp_account_dids) */
    async knowsAccount(did) {
      const data = await run(SUPPORTER_READ_FAILED, (supabase) => supabase.from('trackerapp_account_dids').select('did').eq('did', did).limit(1));
      return Array.isArray(data) && data.length > 0;
    },
  };
}

/**
 * `{ rows, supporter }` for a DID, its Anisota membership among the rows;
 * throws SUPPORTER_READ_FAILED when it couldn't ask. A membership that couldn't
 * be read matters only where nothing else already counts.
 */
async function readSupport(did, { store = liveStore(), nowMs = Date.now() } = {}) {
  if (!did) return { rows: [], supporter: null };
  const [own, member] = await Promise.all([
    store.forDid(did),
    store.anisotaFor ? store.anisotaFor(did).then((row) => ({ row }), (error) => ({ error })) : { row: null },
  ]);
  if (member.error && !own.some((r) => isActiveNow(r, nowMs))) throw member.error;
  const rows = member.row ? [...own, member.row] : own;
  return { rows, supporter: supporterUnion(rows, nowMs) };
}

module.exports = {
  ENTITLEMENTS_TABLE,
  ANISOTA_VIEW,
  EXPIRY_SLACK_MS,
  OVERDUE_MS,
  SIGNED_AT_SLACK_MS,
  PROVIDERS,
  GIVEN,
  NO_SUCH_TABLE,
  STATES,
  SUPPORTER_READ_FAILED,
  SUPPORTER_WRITE_FAILED,
  isActiveNow,
  isAdmin,
  anisotaRow,
  billingOf,
  supportEndedAt,
  supporterUnion,
  stripeCustomerOf,
  mergeEntitlement,
  claimEntitlement,
  toRow,
  liveStore,
  readSupport,
};
