-- ============================================================================
-- 016_supporters.sql — Supporter (financial support) status (trackerapp schema)
--
-- One row per DID that supports the app financially through Stripe. Written by
-- the BFF backend's Stripe webhook (backend/api/stripe/webhooks.js) with the
-- service-role key; read by the backend's supporter-status endpoint
-- (backend/api/stripe/status.js) and — since support is a PUBLIC badge, not a
-- secret — readable by anon so a future profile badge can surface it directly.
--
-- This is the source of truth for "is this account a supporter": the Stripe
-- subscription lifecycle (created/updated/deleted) upserts `status` + `tier`
-- here, keyed by the user's DID (carried through Stripe metadata at checkout).
--
-- NOTE (not SQL): `trackerapp` must be in the project's API → "Exposed schemas"
-- for PostgREST to serve this (the same dashboard step the other tables need).
--
-- Idempotent: safe to re-run, until 025_supporters_apple.sql is applied. 025
-- moves this table aside (trackerapp_supporters_016) and puts a view in its
-- place, and this file then stops at its first CREATE INDEX. To come back to
-- this table: docs/SUPPORTERS.md, "Rolling back".
-- ============================================================================

CREATE SCHEMA IF NOT EXISTS trackerapp;

-- ── trackerapp_supporters ────────────────────────────────────────────────────
-- did              the supporter's AT Protocol DID (primary key — one row/user)
-- handle           denormalized handle at time of checkout (display convenience)
-- status           'active' while the subscription is paying; 'inactive' once it
--                  lapses/cancels (we keep the row for history rather than delete)
-- tier             plan identifier from the price (e.g. 'monthly' | 'yearly')
-- source           where the support came from ('stripe'); Patreon is a plain
--                  outbound link and is not tracked here
-- stripe_customer  Stripe customer id (cus_…) — used to open the billing portal
-- stripe_subscription  Stripe subscription id (sub_…)
CREATE TABLE IF NOT EXISTS trackerapp.trackerapp_supporters (
  did                 TEXT PRIMARY KEY,
  handle              TEXT,
  status              TEXT NOT NULL DEFAULT 'inactive',
  tier                TEXT,
  source              TEXT NOT NULL DEFAULT 'stripe',
  stripe_customer     TEXT,
  stripe_subscription TEXT,
  created_at          TIMESTAMPTZ NOT NULL DEFAULT NOW(),
  updated_at          TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_trackerapp_supporters_status
  ON trackerapp.trackerapp_supporters(status);
CREATE INDEX IF NOT EXISTS idx_trackerapp_supporters_stripe_customer
  ON trackerapp.trackerapp_supporters(stripe_customer);

-- Public read: supporter status is a public badge, not sensitive data. Writes
-- go through the service-role key (webhook), which bypasses RLS.
ALTER TABLE trackerapp.trackerapp_supporters ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "Public read access" ON trackerapp.trackerapp_supporters;
CREATE POLICY "Public read access" ON trackerapp.trackerapp_supporters
  FOR SELECT TO anon, authenticated USING (true);
