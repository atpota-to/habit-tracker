-- ============================================================================
-- 028_email_sending.sql — Email notification digests through Resend (trackerapp)
--
-- One column on 027's private table. Email notifications go out as one digest
-- per account per run (backend/api/email/notify.js, backend/lib/email-send.js);
-- notify_sent_until marks how far each account's in-app notifications have
-- already been emailed, so a run never sends one twice and a missed run
-- doesn't lose any.
--
-- NULL means nothing has been emailed yet: the digest then starts from when
-- the person turned email notifications on (notify_opt_in_at), never earlier.
--
-- Still PRIVATE: nothing about 027's RLS or REVOKEs changes, so only the
-- backend's service-role key reads or writes it.
--
-- Without this migration the backend still works: the digest run answers that
-- the column is missing and sends nothing.
--
-- Idempotent: safe to re-run.
-- ============================================================================

ALTER TABLE trackerapp.trackerapp_account_emails
  ADD COLUMN IF NOT EXISTS notify_sent_until TIMESTAMPTZ;

COMMENT ON COLUMN trackerapp.trackerapp_account_emails.notify_sent_until IS
  'In-app notifications indexed at or before this time have been emailed (or skipped). NULL: none yet; start from notify_opt_in_at.';
