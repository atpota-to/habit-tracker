-- ============================================================================
-- 027_supporters_apple.sql — Supporters through the App Store (trackerapp schema)
--
-- The iOS app sells the supporter subscription through Apple; the web keeps
-- Stripe (docs/ios/port/24-supporters-storekit.md §5, docs/SUPPORTERS.md). A
-- DID can support through either, or both, so support becomes a set of
-- ENTITLEMENTS and the public badge is their union:
--
--   1. trackerapp_supporter_entitlements (PRIVATE) — one row per
--      (provider, external_id): a Stripe subscription (sub_…), an App Store
--      subscription (its originalTransactionId) or a hand-entered Patreon
--      row. did is NULL for an App Store purchase nobody has claimed yet.
--   2. trackerapp_supporters (PUBLIC VIEW, replaces the 016 table of that
--      name) — did, status: one row per DID that supports the app NOW,
--      status always 'active'. The web reads it as before
--      (select=did&status=eq.active&did=in.(…)); it shows nothing else: no
--      provider, tier, customer or transaction id, and no DID whose support
--      has ended, was refunded, or was only ever a Sandbox (TestFlight, App
--      Review) purchase: those are absent, not 'inactive'. The 016 table let
--      anon read stripe_customer and stripe_subscription, and every lapsed
--      supporter; this closes both.
--   3. trackerapp_appstore_accounts (PRIVATE) — the app account token the
--      backend issued to each DID (Apple returns it in every transaction).
--   4. trackerapp_appstore_notifications (PRIVATE) — App Store Server
--      Notifications already handled, by notificationUUID (idempotency).
--   5. trackerapp_apply_entitlement(...) — the ordered write path (the
--      claim, 6, is the only other write): an upsert that applies an event
--      only when it is at least as new as the stored one (signed_at, never
--      more than 5 minutes ahead of the database's clock), so retried,
--      out-of-order and future-dated events can't move a row backwards or
--      hold it. Service role only.
--   6. trackerapp_claim_entitlement(...) — fills the did of an App Store
--      purchase stored unclaimed, and nothing else: a verify applies such a
--      purchase's event without a did, then claims it here, so the first
--      account to verify it keeps it, and an event older than the stored
--      one (which apply skips whole) still claims it. Service role only.
--
-- PARITY: a DID is in the view exactly when one of its rows passes
-- backend/lib/supporters.js#isActiveNow (absent = not a supporter now), the
-- apply function's ON CONFLICT rule is backend/lib/supporters.js#
-- mergeEntitlement, and the claim is claimEntitlement. Change them
-- together: backend/scripts/check-appstore.mjs runs the vectors through
-- the JS twins and compares this file's view, apply and claim, as whole
-- statements, and its grants with the text they stand for; it runs no SQL.
--
-- DEPLOY ORDER: the backend that writes entitlements FIRST, then this
-- migration right after it is live (minutes, not hours). Until it lands,
-- the new backend's writes fail with 500 (Stripe and Apple retry them) and
-- its status reads answer 503 for everyone: a web page already open keeps
-- what it knew, but one loaded in the gap can't tell a supporter and still
-- offers checkout. Not the other way round: the old Stripe webhook only
-- logs a failed upsert into the view and still answers 200, so Stripe
-- never retries those events. For the same reason, once this has run with
-- Stripe on, never run the pre-027 backend again (no rollback or revert
-- past it: fix forward). If it ran anyway, resend that window's
-- customer.subscription.* events once the new backend is back (the Stripe
-- Dashboard: the webhook's events, Resend; or `stripe events resend <id>`).
--
-- BEFORE APPLYING to a project that has more than this repo's files: nothing
-- else may read or write trackerapp_supporters as a table. A view built on it
-- would follow the rename to trackerapp_supporters_016, and a function that
-- writes it by name would hit the view. This lists both (expect no rows):
--   SELECT 'view ' || v.oid::regclass FROM pg_depend d
--     JOIN pg_rewrite r ON r.oid = d.objid JOIN pg_class v ON v.oid = r.ev_class
--    WHERE d.refobjid = 'trackerapp.trackerapp_supporters'::regclass AND v.oid <> d.refobjid
--   UNION ALL
--   SELECT 'function ' || p.oid::regprocedure FROM pg_proc p
--    WHERE p.prosrc ILIKE '%trackerapp_supporters%';
--
-- Idempotent: safe to re-run. Run after 016. Once it has run, 016 can't be
-- run again (trackerapp_supporters is a view, not a table).
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;

-- ── 1. trackerapp_supporter_entitlements (PRIVATE) ─────────────────────────
-- provider          'stripe' | 'apple' | 'patreon'
-- external_id       sub_… (Stripe), originalTransactionId (App Store), any id (Patreon)
-- did               the supporter; NULL = an App Store purchase not yet claimed
-- state             active | grace | billing_retry | expired | refunded | revoked | inactive
-- tier              'monthly' | 'yearly' (the web's plan names)
-- product_id        the App Store product id (NULL for Stripe)
-- environment       'Production' | 'Sandbox' (App Store), NULL for Stripe
-- counts            whether the row may light the public badge (false for Sandbox
--                   unless the backend runs with APPSTORE_SANDBOX_BADGES=true,
--                   which only a backend with its own Supabase project may: the
--                   view reads counts alone, whichever backend wrote the row)
-- expires_at        end of the paid period (App Store); NULL for Stripe
-- grace_expires_at  end of the billing grace period while state = 'grace'
-- will_renew        auto-renew on (App Store renewal info)
-- customer_ref      the Stripe customer id (cus_…), for the billing portal
-- signed_at         when the provider signed the event last applied (ordering)
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_supporter_entitlements (
  provider          TEXT NOT NULL CHECK (provider IN ('stripe', 'apple', 'patreon')),
  external_id       TEXT NOT NULL,
  did               TEXT,
  state             TEXT NOT NULL CHECK (state IN ('active', 'grace', 'billing_retry', 'expired', 'refunded', 'revoked', 'inactive')),
  tier              TEXT,
  product_id        TEXT,
  environment       TEXT,
  counts            BOOLEAN NOT NULL DEFAULT TRUE,
  expires_at        TIMESTAMPTZ,
  grace_expires_at  TIMESTAMPTZ,
  will_renew        BOOLEAN,
  customer_ref      TEXT,
  signed_at         TIMESTAMPTZ,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at        TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  PRIMARY KEY (provider, external_id)
);
CREATE INDEX IF NOT EXISTS idx_trackerapp_supporter_entitlements_did
  ON trackerapp.trackerapp_supporter_entitlements(did) WHERE did IS NOT NULL;

-- ── 2. Move the 016 table aside and carry its rows over ────────────────────
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'trackerapp' AND c.relname = 'trackerapp_supporters' AND c.relkind = 'r'
  ) THEN
    ALTER TABLE trackerapp.trackerapp_supporters RENAME TO trackerapp_supporters_016;
  END IF;
END $$;

DO $$
BEGIN
  IF to_regclass('trackerapp.trackerapp_supporters_016') IS NOT NULL THEN
    -- One entitlement per 016 row: its Stripe subscription, or 'legacy:<did>'
    -- when it named none. signed_at is the row's last write, so a Stripe event
    -- created before it (already applied by the old webhook) can't move it back.
    INSERT INTO trackerapp.trackerapp_supporter_entitlements
      (provider, external_id, did, state, tier, customer_ref, signed_at, created_at, updated_at)
    SELECT
      CASE WHEN s.source IN ('stripe', 'patreon') THEN s.source ELSE 'stripe' END,
      COALESCE(s.stripe_subscription, 'legacy:' || s.did),
      s.did,
      CASE WHEN s.status = 'active' THEN 'active' ELSE 'inactive' END,
      s.tier, s.stripe_customer, s.updated_at, s.created_at, s.updated_at
    FROM trackerapp.trackerapp_supporters_016 s
    ON CONFLICT (provider, external_id) DO NOTHING;

    -- The old table is kept, readable by nobody, as a record of 016's rows
    -- until a later migration drops it. It is not a rollback path: the
    -- pre-027 backend's webhook writes into what is now a view, fails, and
    -- still answers Stripe 200 (DEPLOY ORDER above). A
    -- table-level REVOKE also takes back any column-level grant.
    EXECUTE 'DROP POLICY IF EXISTS "Public read access" ON trackerapp.trackerapp_supporters_016';
    EXECUTE 'REVOKE ALL ON trackerapp.trackerapp_supporters_016 FROM anon, authenticated';
  END IF;
END $$;

-- ── 3. The public badge: a view over the entitlements ──────────────────────
-- Not security_invoker: the client roles have no privilege on the
-- entitlements, so the view reads them as its owner and shows two columns.
-- (Supabase's linter calls this a "security definer view"; that is the point.)
-- Only the DIDs that support the app now: anyone else is absent, so the view
-- never says who stopped, was refunded or only bought in Sandbox. `status`
-- stays (always 'active') so the web's status=eq.active query is unchanged.
CREATE OR REPLACE VIEW trackerapp.trackerapp_supporters AS
SELECT
  e.did,
  'active'::text AS status
FROM trackerapp.trackerapp_supporter_entitlements e
WHERE e.did IS NOT NULL
GROUP BY e.did
HAVING bool_or(
  e.counts AND (
    (e.state = 'active' AND (e.expires_at IS NULL OR e.expires_at + INTERVAL '1 day' > NOW()))
    OR (e.state = 'grace' AND COALESCE(e.grace_expires_at, e.expires_at + INTERVAL '1 day') > NOW())
  )
);

-- Read only, whatever the schema's default privileges granted.
REVOKE ALL ON trackerapp.trackerapp_supporters FROM anon, authenticated;
GRANT SELECT ON trackerapp.trackerapp_supporters TO anon, authenticated;

-- ── 4. trackerapp_appstore_accounts (PRIVATE) ──────────────────────────────
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_appstore_accounts (
  did               TEXT PRIMARY KEY,
  app_account_token UUID NOT NULL UNIQUE,
  created_at        TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- ── 5. trackerapp_appstore_notifications (PRIVATE) ─────────────────────────
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_appstore_notifications (
  notification_uuid       UUID PRIMARY KEY,
  notification_type       TEXT NOT NULL,
  subtype                 TEXT,
  environment             TEXT,
  original_transaction_id TEXT,
  signed_at               TIMESTAMPTZ,
  received_at             TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  processed_at            TIMESTAMPTZ
);

-- ── 6. The write path ──────────────────────────────────────────────────────
-- Returns the stored row, or no row when the event is older than the stored
-- one. did, tier, product_id, environment and customer_ref fill in or
-- change, never clear. An event's signed_at counts as at most NOW() + 5
-- minutes (Apple's clock may run a little ahead; nothing real is dated
-- later), so one dated in the future can't refuse every real event after
-- it. (LEAST alone would turn a NULL into that bound: Postgres's LEAST skips
-- NULLs.) JS twin: backend/lib/supporters.js#mergeEntitlement.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_apply_entitlement(
  p_provider TEXT, p_external_id TEXT, p_did TEXT, p_state TEXT, p_tier TEXT,
  p_product_id TEXT, p_environment TEXT, p_counts BOOLEAN, p_expires_at TIMESTAMPTZ,
  p_grace_expires_at TIMESTAMPTZ, p_will_renew BOOLEAN, p_customer_ref TEXT, p_signed_at TIMESTAMPTZ
) RETURNS SETOF trackerapp.trackerapp_supporter_entitlements
LANGUAGE sql
SET search_path = trackerapp, pg_temp
AS $$
  INSERT INTO trackerapp.trackerapp_supporter_entitlements AS e
    (provider, external_id, did, state, tier, product_id, environment, counts,
     expires_at, grace_expires_at, will_renew, customer_ref, signed_at)
  VALUES
    (p_provider, p_external_id, p_did, p_state, p_tier, p_product_id, p_environment, COALESCE(p_counts, TRUE),
     p_expires_at, p_grace_expires_at, p_will_renew, p_customer_ref,
     CASE WHEN p_signed_at IS NULL THEN NULL ELSE LEAST(p_signed_at, NOW() + INTERVAL '5 minutes') END)
  ON CONFLICT (provider, external_id) DO UPDATE SET
    did              = COALESCE(EXCLUDED.did, e.did),
    state            = EXCLUDED.state,
    tier             = COALESCE(EXCLUDED.tier, e.tier),
    product_id       = COALESCE(EXCLUDED.product_id, e.product_id),
    environment      = COALESCE(EXCLUDED.environment, e.environment),
    counts           = EXCLUDED.counts,
    expires_at       = EXCLUDED.expires_at,
    grace_expires_at = EXCLUDED.grace_expires_at,
    will_renew       = EXCLUDED.will_renew,
    customer_ref     = COALESCE(EXCLUDED.customer_ref, e.customer_ref),
    signed_at        = COALESCE(EXCLUDED.signed_at, e.signed_at),
    updated_at       = NOW()
  WHERE e.signed_at IS NULL OR EXCLUDED.signed_at IS NULL OR EXCLUDED.signed_at >= e.signed_at
  RETURNING e.*;
$$;

-- The claim: a verify (backend/api/appstore/verify.js) applies the event of
-- a purchase nobody holds without a did, then claims it here. Only a NULL
-- did is filled, in one statement, so of two accounts verifying the same
-- purchase at once the second gets no row (verify answers it 409), never a
-- move; and it claims even when the device's JWS was signed before the
-- notification that stored the row, which apply's guard skips whole.
-- Nothing else changes, and signed_at stays the stored event's. Returns the
-- row, or no row when it was already claimed.
-- JS twin: backend/lib/supporters.js#claimEntitlement.
CREATE OR REPLACE FUNCTION trackerapp.trackerapp_claim_entitlement(
  p_provider TEXT, p_external_id TEXT, p_did TEXT
) RETURNS SETOF trackerapp.trackerapp_supporter_entitlements
LANGUAGE sql
SET search_path = trackerapp, pg_temp
AS $$
  UPDATE trackerapp.trackerapp_supporter_entitlements AS e
  SET did = p_did, updated_at = NOW()
  WHERE e.provider = p_provider AND e.external_id = p_external_id
    AND e.did IS NULL AND p_did IS NOT NULL
  RETURNING e.*;
$$;

-- ── 7. Lock the private objects down ───────────────────────────────────────
-- RLS on with NO permissive policy and client privileges revoked (as 021, 024
-- and 025_oauth_scopes): PostgREST never serves these rows to a client. The
-- service-role key the backend uses (BYPASSRLS) is granted what it needs. A
-- function in an exposed schema is callable through PostgREST by anyone with
-- EXECUTE (PUBLIC has it by default), so both write functions (apply and
-- claim) are revoked from the client roles too.
ALTER TABLE trackerapp.trackerapp_supporter_entitlements ENABLE ROW LEVEL SECURITY;
ALTER TABLE trackerapp.trackerapp_appstore_accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE trackerapp.trackerapp_appstore_notifications ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON trackerapp.trackerapp_supporter_entitlements FROM anon, authenticated;
REVOKE ALL ON trackerapp.trackerapp_appstore_accounts FROM anon, authenticated;
REVOKE ALL ON trackerapp.trackerapp_appstore_notifications FROM anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.trackerapp_supporter_entitlements TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.trackerapp_appstore_accounts TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.trackerapp_appstore_notifications TO service_role;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_apply_entitlement(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, BOOLEAN, TIMESTAMPTZ, TIMESTAMPTZ, BOOLEAN, TEXT, TIMESTAMPTZ) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_apply_entitlement(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, BOOLEAN, TIMESTAMPTZ, TIMESTAMPTZ, BOOLEAN, TEXT, TIMESTAMPTZ) TO service_role;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_claim_entitlement(TEXT, TEXT, TEXT) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_claim_entitlement(TEXT, TEXT, TEXT) TO service_role;

-- PostgREST: pick up the view and the functions.
NOTIFY pgrst, 'reload schema';
