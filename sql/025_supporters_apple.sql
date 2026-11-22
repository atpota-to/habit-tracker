-- ============================================================================
-- 025_supporters_apple.sql — Supporters through the App Store (trackerapp schema)
--
-- docs/ios/port/24-supporters-storekit.md §5. The iOS app sells the supporter
-- subscription through Apple; the web keeps Stripe. A DID can support through
-- either, or both, so support becomes a set of ENTITLEMENTS and the public
-- badge is their union:
--
--   1. trackerapp_supporter_entitlements (PRIVATE) — one row per
--      (provider, external_id): a Stripe subscription (sub_…), an App Store
--      subscription (its originalTransactionId) or a hand-entered Patreon
--      row. did is NULL for an App Store purchase nobody has claimed yet.
--   2. trackerapp_supporters (PUBLIC VIEW, replaces the 016 table of that
--      name) — did, status: one row per DID that supports the app NOW, its
--      status always 'active'. The web and the app read it as before
--      (select=did&status=eq.active&did=in.(…)); it shows nothing else: no
--      provider, tier, customer or transaction id, and nobody who lapsed,
--      was refunded or bought in the Sandbox. The 016 table also exposed
--      stripe_customer to anon; this closes that.
--   3. trackerapp_appstore_accounts (PRIVATE) — the app account token the
--      backend issued to each DID (Apple returns it in every transaction).
--   4. trackerapp_appstore_notifications (PRIVATE) — App Store Server
--      Notifications already handled, by notificationUUID (idempotency).
--   5. trackerapp_apply_entitlement(...) — the one write path for events: an
--      upsert that applies an event only when it is at least as new as the
--      stored one (signed_at), so retried and out-of-order events can't move
--      a row backwards. Service role only. (The one other write is a claim:
--      the backend gives a row nobody holds, did NULL, to the DID whose
--      session verified the purchase, and changes no other column:
--      backend/lib/supporters.js, liveStore().claim.)
--
-- PARITY: the view's active rule is backend/lib/supporters.js#isActiveNow
-- (scripts/check-appstore.mjs holds the vectors). Change both together.
--
-- DEPLOY ORDER: the backend that writes entitlements FIRST, then this
-- migration the same day. Until it lands, the new backend's writes fail with
-- 500 (Stripe and Apple retry them) and its status reads answer 503
-- (unknown). Not the other way round: the old Stripe webhook only logs a
-- failed upsert into the view and still answers 200, so Stripe never
-- retries those events.
--
-- Idempotent: safe to re-run. Run after 016. (016 itself can't be run again
-- after this one: it stops at its first CREATE INDEX, on what is now a view,
-- and changes nothing.) The 016 rows are carried over once, in the run that
-- moves the table aside; a later run leaves the entitlements alone. Before
-- the first run, and to roll back: docs/SUPPORTERS.md, "Deploying sql/025".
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
--                   unless the backend runs with APPSTORE_SANDBOX_BADGES=true)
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
-- Once: in the run that finds 016's table under its own name (the first run,
-- or the first after a rollback renamed it back). A later run never reads
-- the old table again, so a row removed by hand stays removed. 016 was keyed
-- by DID and the entitlements by subscription: where two 016 rows name one
-- subscription, the row written last holds it. A row with no subscription id
-- (Patreon, hand-entered) becomes 'legacy:<did>'. On a second attempt after a
-- rollback the rows of the first are still here: an old row replaces one only
-- when it was written later (the write path's ordering rule, section 6).
DO $$
BEGIN
  IF EXISTS (
    SELECT 1 FROM pg_class c JOIN pg_namespace n ON n.oid = c.relnamespace
    WHERE n.nspname = 'trackerapp' AND c.relname = 'trackerapp_supporters' AND c.relkind = 'r'
  ) THEN
    ALTER TABLE trackerapp.trackerapp_supporters RENAME TO trackerapp_supporters_016;

    INSERT INTO trackerapp.trackerapp_supporter_entitlements AS e
      (provider, external_id, did, state, tier, customer_ref, signed_at, created_at, updated_at)
    SELECT DISTINCT ON (1, 2)
      CASE WHEN s.source IN ('stripe', 'patreon') THEN s.source ELSE 'stripe' END,
      COALESCE(NULLIF(s.stripe_subscription, ''), 'legacy:' || s.did),
      s.did,
      CASE WHEN s.status = 'active' THEN 'active' ELSE 'inactive' END,
      s.tier, s.stripe_customer, s.updated_at, s.created_at, s.updated_at
    FROM trackerapp.trackerapp_supporters_016 s
    ORDER BY 1, 2, s.updated_at DESC
    ON CONFLICT (provider, external_id) DO UPDATE SET
      did          = EXCLUDED.did,
      state        = EXCLUDED.state,
      tier         = COALESCE(EXCLUDED.tier, e.tier),
      customer_ref = COALESCE(EXCLUDED.customer_ref, e.customer_ref),
      signed_at    = EXCLUDED.signed_at,
      updated_at   = EXCLUDED.updated_at
    WHERE EXCLUDED.signed_at > e.signed_at;
  END IF;
END $$;

-- The old table stays one release for rollback, readable by nobody.
DO $$
BEGIN
  IF to_regclass('trackerapp.trackerapp_supporters_016') IS NOT NULL THEN
    EXECUTE 'DROP POLICY IF EXISTS "Public read access" ON trackerapp.trackerapp_supporters_016';
    EXECUTE 'REVOKE ALL ON trackerapp.trackerapp_supporters_016 FROM anon, authenticated';
  END IF;
END $$;

-- ── 3. The public badge: a view over the entitlements ──────────────────────
-- One row per DID that supports the app now, and nobody else: not someone
-- who lapsed or was refunded, nor a Sandbox purchaser. status is always
-- 'active'; the column stays so the readers' status=eq.active filter holds.
--
-- The view runs with its OWNER's rights on purpose: it shows two safe columns
-- of a table the client roles cannot read. Never set security_invoker on it
-- (anon would be refused and every badge would go dark). Supabase's advisor
-- reports it as a "security definer view"; that finding is expected. The
-- GROUP BY gives one row per DID and keeps the view read-only (a view
-- without it could be written through), and the client roles hold SELECT
-- on it and nothing else.
CREATE OR REPLACE VIEW trackerapp.trackerapp_supporters AS
SELECT e.did, 'active'::text AS status
FROM trackerapp.trackerapp_supporter_entitlements e
WHERE e.did IS NOT NULL
  AND e.counts
  AND (
    (e.state = 'active' AND (e.expires_at IS NULL OR e.expires_at + INTERVAL '1 day' > NOW()))
    OR (e.state = 'grace' AND COALESCE(e.grace_expires_at, e.expires_at + INTERVAL '1 day') > NOW())
  )
GROUP BY e.did;

REVOKE ALL ON trackerapp.trackerapp_supporters FROM anon, authenticated;
GRANT SELECT ON trackerapp.trackerapp_supporters TO anon, authenticated, service_role;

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
-- one. did, tier, product_id and customer_ref fill in or change, never clear.
-- JS twin: backend/lib/supporters.js#mergeEntitlement.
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
     p_expires_at, p_grace_expires_at, p_will_renew, p_customer_ref, p_signed_at)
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

-- ── 7. Lock the private objects down ───────────────────────────────────────
-- RLS on with NO permissive policy and client privileges revoked (as 021 and
-- 024): PostgREST never serves these rows. A function in an exposed schema is
-- callable through PostgREST by anyone with EXECUTE, so the write path is
-- revoked from the client roles too. The backend's role (service_role) is
-- granted the three tables by name: the function runs with its caller's
-- rights and the backend also reads and writes the tables directly, and a
-- schema whose grants were made once (GRANT … ON ALL TABLES) rather than as
-- default privileges gives a new table to nobody.
ALTER TABLE trackerapp.trackerapp_supporter_entitlements ENABLE ROW LEVEL SECURITY;
ALTER TABLE trackerapp.trackerapp_appstore_accounts ENABLE ROW LEVEL SECURITY;
ALTER TABLE trackerapp.trackerapp_appstore_notifications ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON trackerapp.trackerapp_supporter_entitlements FROM anon, authenticated;
REVOKE ALL ON trackerapp.trackerapp_appstore_accounts FROM anon, authenticated;
REVOKE ALL ON trackerapp.trackerapp_appstore_notifications FROM anon, authenticated;
REVOKE ALL ON FUNCTION trackerapp.trackerapp_apply_entitlement(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, BOOLEAN, TIMESTAMPTZ, TIMESTAMPTZ, BOOLEAN, TEXT, TIMESTAMPTZ) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION trackerapp.trackerapp_apply_entitlement(TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, TEXT, BOOLEAN, TIMESTAMPTZ, TIMESTAMPTZ, BOOLEAN, TEXT, TIMESTAMPTZ) TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.trackerapp_supporter_entitlements TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.trackerapp_appstore_accounts TO service_role;
GRANT SELECT, INSERT, UPDATE, DELETE ON trackerapp.trackerapp_appstore_notifications TO service_role;

-- PostgREST: pick up the view and the function.
NOTIFY pgrst, 'reload schema';
