-- purge-accounts.sql: checks sql/025's trackerapp_purge_accounts against a
-- real Postgres (`npm run test:sql`, DATABASE_URL a scratch database with
-- sql/001 to 025 applied). Everything runs in one transaction that is rolled
-- back, and a failed check raises, so psql -v ON_ERROR_STOP=1 exits non-zero.
--
--   * a deleted account loses its rows, the notifications it caused and
--     received, its push subscriptions and schedules (024), and is never
--     remembered;
--   * a deactivated account with rows is remembered;
--   * a deactivated account with no rows is remembered only when the
--     consumer says so (p_remember), and p_remember may be NULL or shorter;
--   * a second purge keeps one row per account and moves purged_at, so the
--     consumer's delete of the row as it read it (did and purged_at) leaves
--     the new one;
--   * the two-argument draft is gone, so PostgREST has one function to call.

BEGIN;
SET LOCAL search_path = trackerapp, public;

INSERT INTO trackerapp_tracker_records (did, handle, collection, uri, kind, visibility)
VALUES ('did:plc:del', 'del.test', 'to.atpota.tracker.number', 'at://did:plc:del/to.atpota.tracker.number/t1', 'number', 'public'),
       ('did:plc:deact', 'deact.test', 'to.atpota.tracker.number', 'at://did:plc:deact/to.atpota.tracker.number/t1', 'number', 'public'),
       ('did:plc:stays', 'stays.test', 'to.atpota.tracker.number', 'at://did:plc:stays/to.atpota.tracker.number/t1', 'number', 'public');
INSERT INTO trackerapp_notifications (key, recipient_did, type, actor_did, reason_uri)
VALUES ('n-from-del', 'did:plc:stays', 'like', 'did:plc:del', 'at://did:plc:del/to.atpota.tracker.like/L1'),
       ('n-to-del', 'did:plc:del', 'like', 'did:plc:stays', 'at://did:plc:stays/to.atpota.tracker.like/L1');
INSERT INTO trackerapp_push_subscriptions (did, endpoint, p256dh, auth)
VALUES ('did:plc:del', 'https://push.test/del', 'k', 'a'),
       ('did:plc:stays', 'https://push.test/stays', 'k', 'a');
INSERT INTO trackerapp_push_schedules (subscription_id, did, checkin_id, name, kind, timezone)
SELECT id, did, 'evening', 'Evening', 'times', 'Europe/London' FROM trackerapp_push_subscriptions;

DO $$
DECLARE n INTEGER;
BEGIN
  ASSERT (SELECT COUNT(*) FROM pg_proc p JOIN pg_namespace s ON s.oid = p.pronamespace
          WHERE s.nspname = 'trackerapp' AND p.proname = 'trackerapp_purge_accounts') = 1,
         'one trackerapp_purge_accounts (the two-argument draft is dropped)';

  n := trackerapp_purge_accounts(ARRAY['did:plc:del', 'did:plc:deact', 'did:plc:fresh', 'did:plc:nobody'],
                                 ARRAY['deleted', 'deactivated', 'deactivated', 'deactivated'],
                                 ARRAY[FALSE, FALSE, TRUE]);  -- shorter: did:plc:nobody reads as false
  ASSERT n = 2, format('two accounts had rows, got %s', n);
  ASSERT NOT EXISTS (SELECT 1 FROM trackerapp_tracker_records WHERE did IN ('did:plc:del', 'did:plc:deact')), 'their trackers are purged';
  ASSERT EXISTS (SELECT 1 FROM trackerapp_tracker_records WHERE did = 'did:plc:stays'), 'nobody else''s';
  ASSERT NOT EXISTS (SELECT 1 FROM trackerapp_notifications WHERE key IN ('n-from-del', 'n-to-del')), 'a deleted account''s notifications, caused and received';
  ASSERT NOT EXISTS (SELECT 1 FROM trackerapp_push_subscriptions WHERE did = 'did:plc:del'), 'a deleted account''s push subscriptions';
  ASSERT NOT EXISTS (SELECT 1 FROM trackerapp_push_schedules WHERE did = 'did:plc:del'), 'and its reminder schedules';
  ASSERT (SELECT COUNT(*) FROM trackerapp_push_schedules WHERE did = 'did:plc:stays') = 1, 'nobody else''s reminders';
  ASSERT (SELECT array_agg(did ORDER BY did) FROM trackerapp_inactive_accounts) = ARRAY['did:plc:deact', 'did:plc:fresh'],
         format('remembered: the one with rows and the one the consumer named, got %s', (SELECT array_agg(did ORDER BY did) FROM trackerapp_inactive_accounts));

  -- p_remember NULL (the default) behaves as all false.
  n := trackerapp_purge_accounts(ARRAY['did:plc:quiet'], ARRAY['suspended']);
  ASSERT n = 0 AND NOT EXISTS (SELECT 1 FROM trackerapp_inactive_accounts WHERE did = 'did:plc:quiet'), 'no rows, not named: not remembered';
END
$$;

-- A purge again moves purged_at; the consumer's delete of the row as it read
-- it then matches nothing. NOW() is fixed for the transaction, so the row is
-- first dated a minute back, as if the first purge came earlier.
UPDATE trackerapp.trackerapp_inactive_accounts SET purged_at = purged_at - INTERVAL '1 minute' WHERE did = 'did:plc:fresh';
CREATE TEMP TABLE seen ON COMMIT DROP AS SELECT did, purged_at FROM trackerapp.trackerapp_inactive_accounts WHERE did = 'did:plc:fresh';
DO $$
BEGIN
  PERFORM trackerapp.trackerapp_purge_accounts(ARRAY['did:plc:fresh', 'did:plc:fresh'], ARRAY['deactivated', 'takendown'], ARRAY[TRUE, FALSE]);
  ASSERT (SELECT status FROM trackerapp.trackerapp_inactive_accounts WHERE did = 'did:plc:fresh') = 'takendown', 'the last status given wins';
  ASSERT (SELECT COUNT(*) FROM trackerapp.trackerapp_inactive_accounts WHERE did = 'did:plc:fresh') = 1, 'one row per account';
  DELETE FROM trackerapp.trackerapp_inactive_accounts i USING seen s WHERE i.did = s.did AND i.purged_at = s.purged_at;
  ASSERT EXISTS (SELECT 1 FROM trackerapp.trackerapp_inactive_accounts WHERE did = 'did:plc:fresh'), 'the newer purge keeps its row';
END
$$;

\echo 'purge-accounts.sql: all checks passed'
ROLLBACK;
