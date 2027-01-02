# Setup & deployment

This app has three runtimes — the **frontend** (this repo root), the **BFF
backend** (`backend/`), and the **Jetstream consumer** (`jetstream-consumer/`,
on a server of its own) — plus **Supabase**.

## Status — what's done, what's left

- ✅ **Code is on `main`** — frontend (repo root), BFF backend (`backend/`), and the
  Jetstream consumer (`jetstream-consumer/`) all live in this repo; deploy from `main`.
- ✅ **Supabase schema is applied** to the shared **atpota.to** project
  (ref `zdzjtziydmwkxbzlkwxv`). All objects live in a dedicated **`trackerapp`
  Postgres schema** (e.g. `trackerapp.trackerapp_oauth_sessions`), coexisting with
  Anisota (`public`) and the aturi app (`aturi`). Nothing more to run there. (Details in §1.)
- ✅ **Expose the `trackerapp` schema** in the dashboard (API → Exposed schemas).
  This is **required before login works** — the backend reaches its tables through
  PostgREST, which ignores un-exposed schemas. Can't be done in SQL (§1). It is
  done: the consumer writes through it.
- ✅ **Generate the backend OAuth signing key** (§2): `OAUTH_PRIVATE_KEY_1` is
  set on the production backend (checked 2026-12-18).
- ✅ **Grab the Supabase `service_role` key** from the dashboard for the backend
  (§1): `SUPABASE_SERVICE_KEY` is set.
- ✅ **Deploy two Vercel projects** — backend first, then frontend — with env vars (§3).
- ✅ **Backfill** the backend's `FRONTEND_URL` once the frontend domain exists, redeploy (§3).
- ✅ **`ethogram.app` and `api.ethogram.app`** (2026-12-27; §3, "The domain").
- ✅ **Web Analytics is on** for the `habit-tracker` project (2027-01-01, D-52;
  not the backend's). The app asks for Vercel's script only at
  `https://ethogram.app` and sends the kind of page, never its address
  (`src/app/visits.js`). Turning it off is the project's Analytics settings;
  the app then finds no script and sends nothing. Not yet seen counting on
  the deployed site (plan P27.2).
- ▢ **Verify** login + a write reaching your PDS (§5).
- ✔ **The feedback board** (D-61, `docs/FEEDBACK.md`): the backend with
  `INTEGRATIONS.userinput` is deployed, and the owner made the board and
  named a moderator at userinput.app (2027-01-01; its key is
  `FEEDBACK_SPACE_RKEY` in `src/constants/feedback.js`). More moderators are
  added there, or as `ethogram.app` from the app's board, More → Moderators.
  The web app takes one optional build setting, `VITE_FEEDBACK_OWNER_DID`,
  only where another account should own the board.
- ▢ **Updates, the news about the app** (D-68, `docs/UPDATES.md`): deploy the
  backend (`INTEGRATIONS.standard`) and the web app, then sign in as
  `@ethogram.app`, open Settings → Updates and press **Set up updates**. The
  web app takes one optional build setting, `VITE_NEWS_OWNER_DID`, only where
  another account should publish them.
- ▢ **Reminders** (optional): the VAPID keys and `CRON_SECRET` are set on the
  production backend (checked 2026-12-18). What calls `/push/send` every
  5 minutes can't be seen from the repo (§8; `backend/vercel.json` has no
  cron): a Supabase cron job, `trackerapp-push-send`, since 2026-12-14.
  `select jobname, schedule from cron.job;` shows it. `sql/024` is applied.
- ✅ **`sql/025_oauth_scopes.sql` is applied**, so people can connect other apps'
  lexicons for writing (§9).
- ✅ **`sql/027_supporters_apple.sql` is applied** (2026-12-17; supporters
  through Stripe and the App Store), minutes after the backend from PR #174
  went live, as its order asks. Never run a backend from before 027 again
  (§1, `docs/SUPPORTERS.md`). Stripe, the App Store (`APPSTORE_*`) and
  Patreon are each optional, and none was set up when 027 went in, so
  Support the app stays hidden until one is (§3).
- ✅ **`sql/027_account_email.sql` is applied** (Dec 14, on
  `zdzjtziydmwkxbzlkwxv`; a separate file from `027_supporters_apple.sql`,
  the two are unrelated, like the two 025s; likewise `028_email_sending.sql` and `028_account_deletion.sql`), so sign-in keeps the account's email address and
  its two opt-ins (§9).
- ✅ **`sql/028_email_sending.sql` is applied** (Dec 14, on `zdzjtziydmwkxbzlkwxv`).
- ✅ **Account deletion and the email table:** `sql/034_terms_and_email.sql`
  (below) makes `trackerapp_account_dids` and `trackerapp_forget_private`
  again with the email table and the terms table in them, so the copies of
  028, 031 and 032 applied earlier need no re-run. The repository's 028, 031
  and 032 name the email table too, for a fresh project and for any re-run
  (after one, run 034 again).
- ▢ **Email through Resend** (held Dec 14 for the name and domain, which came
  Dec 27): email sends from `updates.ethogram.app` (§9a).
  `EMAIL_UNSUBSCRIBE_SECRET`, `EMAIL_ADMIN_SECRET` and `CRON_SECRET` are set
  on the backend; left: verify the subdomain in Resend, then `RESEND_API_KEY`
  and `EMAIL_FROM`. Until they're set, nothing is sent.
- ✅ **Private spaces and Atmosphere Groups are on** in production since
  2026-12-27 (#185): `ENABLE_SPACES` and `ENABLE_GROUPS` on the backend, after
  the space declarations were published (`scripts/publish-lexicons.mjs`;
  `docs/SPACES.md` "Turning it on", `docs/GROUPS.md`). pds.atpota.to and
  bsky.social both take the sign-in and show it; no sign-in with the new grants
  has been finished yet, so no space or group has been used on the live site.
  Leave `ENABLE_SPACES` on (SPACES.md says why). `GROUP_HOST_URL` is
  `https://groups.ethogram.app` since 2026-12-31 (`https://canopy.site` before
  it), the host of our own below, so New group starts an Atmosphere Group
  there (none has been started from the app yet).
- ✅ **A group host of our own**: Bluesky's group-host 0.16.0 runs at
  `groups.ethogram.app` since 2026-12-31, on a droplet of its own
  (`ethogram-groups`, 162.243.106.183), with a group's address
  `<name>.ethogram.app`; `group-host/` is its source and its `README.md` the
  runbook. The `groups` and `*` records of `ethogram.app` point at it, DNS
  only. Its first group, `community.ethogram.app`, was started in its console
  and resolves, and `GROUP_HOST_URL` points the app at it. Not yet tried: New
  group from the app with a real account.
- ✅ **The gate on that host** (D-48, D-73), on the droplet since 2027-01-02:
  what refuses an offensive or an official-looking group name from any app, and
  asks our server who may start one. Asked from outside that day: it calls
  `ethogram-help` not available and `a-free-one` available, as it should, the
  host alone called both available an hour before, and starting a group with
  nobody signed in is refused.
- ✅ **Who may start a group there** (D-73, 2027-01-02; `docs/GROUPS.md`): one
  after logging on seven days, five for supporters. Nobody has started one
  under it yet, nor been refused one (plan P47.6). How it was turned on:
  1. ✅ **`sql/041_group_starts.sql` is applied** (2027-01-02, on
     `zdzjtziydmwkxbzlkwxv`, as `trackerapp_041_group_starts`, its header
     shortened), before the backend that reads it. Checked there: both functions
     are the file's, by hash; every log has the day it first came; the app's key
     can read neither the list nor the function. Everything there had been
     indexed again on 1 January, so days are counted from then and nobody reaches
     seven before 7 January (UTC).
  2. ✅ **`GROUP_GATE_SECRET`** is on the backend since that day, set so that it can
     be revealed in Vercel: the droplet needs the same value.
  3. ✅ The backend and the web app go by the rule from the merge of #284.
  4. ✅ **The gate**, with the same secret in the droplet's `.env`. Our server
     answers it (`{"asks":true}` there). The first try stopped at `setup.sh`'s
     own question to our server, and went through once the secret was pasted
     again.
- ✅ **The count of groups on that host** (D-70, 2027-01-02), for Admin's
  Groups we host: how many people are in each, never who. `setup.sh` counted
  once and started the timer, and the gate gives the count to nobody without
  the key (asked from outside). ⬜ **Left: open Groups we host signed in**: the
  droplet and the backend must hold the same `GROUP_HOST_CENSUS_KEY`, and the
  figures showing is what proves it (`group-host/README.md`, "Counting the
  groups").
- ✅ **The groups' SQL is applied** (`sql/029`, `030` and `031`, 2026-12-27).
  The consumer indexes `org.atgrp.declaration` since 2026-12-29 (§6); Find a
  group stays hidden until there is one.
- ✅ **Full access without paying** (D-55, `docs/SUPPORTERS.md`):
  `sql/037_full_access.sql` was applied on `zdzjtziydmwkxbzlkwxv` on 2027-01-01
  (as `trackerapp_037_full_access`; the copy differs from the file only in its
  comments), a little after the backend and web that read it went live, and the
  first admin made the same day. Read back there: both functions are the file's
  byte for byte, only the service role can read the members' view or call
  `trackerapp_set_access`, and Anisota's four member tiers count as its own
  server has them. An admin adds everyone else in the app, at Settings → People
  with full access. Not seen yet: that page signed in, and an Anisota member's
  app with no limits.
- ✅ **Bluesky follows and blocks** (D-36): `sql/032_bluesky_graph.sql` was
  applied on 2026-12-28, and the consumer that fills it is live since
  2026-12-29 (§6). Nobody has turned it on yet.
- ✅ **`sql/040_usage.sql` is applied** (D-71, 2027-01-02, on
  `zdzjtziydmwkxbzlkwxv`, as `trackerapp_040_usage`), just before the backend and
  the web app that use it were merged, for Admin's Usage: how many people open the
  app, and every other figure there (§9c). Checked there: its three functions are
  the file's, by hash (its comments were shortened as it was sent); the app's key
  can read neither table nor call any of them; the figures come back; and, in a
  transaction rolled back, an open counted once and not twice. Opens are counted
  from 1 January 2027, Eastern time. Not seen yet: the page signed in.
- ✅ **`sql/043_challenge_together.sql` is applied** (D-81 §14, 2027-01-02, with the
  owner's OK, as `trackerapp_043_challenge_together`), just before the web app that
  reads it was merged. Checked there: its one function is the file's, by hash; it
  runs as whoever calls it; and the app's key may call it. Not seen yet: a total,
  since no public challenge was indexed that day. It adds up the board, which a
  scheduled job in the database (`trackerapp-leaderboard-refresh`) works out again
  every five minutes.
- ✅ **`sql/042_invite_rewards.sql` is applied** (D-78, 2027-01-02, with the
  owner's OK), over 041's live versions of the two functions it makes again.
  Checked there: both of its functions are the file's, by hash; the view has
  every table of 041's and its own; the app's keys can read neither the table
  nor the view, nor call either function; and it answers for an account with no
  friends. Not seen yet: Invite friends signed in, which should say "Bring 3
  friends…", and anyone counted (there was no referral record that day).
- ✅ **`sql/039_challenge_streaks.sql` is applied** (D-67, 2027-01-02, on
  `zdzjtziydmwkxbzlkwxv`, as `trackerapp_039_challenge_streaks`), after `038` and
  just before the web app that reads it was merged: the public board for a
  challenge won by the longest streak or by the weeks or months that count. It
  replaces the challenge leaderboard view alone, writes nothing, can be run
  again, and needed no change to the consumer. Checked there: what was applied is
  the file's text, by hash; `038`'s view over the board came back word for word,
  and the board is still closed to the app's key; and the view's own query, run
  over made-up rows and not the tables, gave the longest run, the weeks that
  count and a total as it should. No public challenge was indexed yet, so no real
  standings have been seen.
- ✅ **`sql/036_challenge_kinds.sql` is applied** (D-57, 2027-01-01, on
  `zdzjtziydmwkxbzlkwxv`, as `trackerapp_036_challenge_kinds`), just after the
  web app that reads it was merged. It replaces the challenge leaderboard view
  alone, writes nothing, can be run again, and needed no change to the consumer.
  No public challenge was indexed yet, so no real standings have been seen.
- ✅ **`sql/035_level_scoring.sql` is applied** (D-46, 2026-12-31, on
  `zdzjtziydmwkxbzlkwxv`, as `trackerapp_035_level_scoring`), as the web app
  with the same scoring was merged. It replaces the levels view alone and can be
  run again. The copy applied differs from the file only in its comments, which
  call the decision D-44, its number before `main`'s came in. The view there
  before it was not 023's but one `trackerapp_025_review_fixes` made (§1), and
  035 keeps what that one added: a follow or a like counts once however many
  records name it, naming yourself as your referrer earns nothing, and one
  account is read by the tables' `did` indexes. To go back, drop the view
  (no other view reads it), make it from that migration's text (in
  `supabase_migrations.schema_migrations`), and set `security_invoker = true` on
  it, which that text leaves out.
- ✅ **Moderators' controls are on** (D-66, `docs/MODERATION.md` §4) since
  2027-01-02: #227 deployed, `sql/038_moderation_actions.sql` applied
  (migration `trackerapp_038_moderation_actions`), then `MODERATOR_DIDS` set
  to two accounts, `ethogram.app` and the owner's, and the backend
  redeployed (§9b has what was checked). `trackerapp_private` must stay **out**
  of the API's Exposed schemas. Nothing has been hidden yet, and nobody has
  used the controls signed in (plan P40.6).
- ✅ **The lexicons publish themselves from `main`** (§7, "Publishing the
  lexicons") since 2027-01-01, with the secret `ETHO_GRAM_PASSWORD`. The first run
  wrote 13 changed schemas and `app.ethogram.privateSettings`, new: the trackers'
  `reached` (D-46) and the private space's new collections (D-50). All 29 live
  schemas match `lexicons/`. A host may hold the old declaration for up to a day,
  so an account gains private check-ins, boards and settings at a token refresh
  after that.
- ✅ **The feeds' view** (D-38): the shared project has had
  `trackerapp_feed_entries` as `sql/033_feed_view.sql` makes it since
  `trackerapp_025_review_fixes`, so there is nothing to apply there. A fresh
  project needs 033 before the app.
- ✅ **`sql/034_terms_and_email.sql` is applied** (2026-12-31, on
  `zdzjtziydmwkxbzlkwxv`, as `trackerapp_034_terms_and_email`), before the
  backend and web that use it (#204). The copy applied differs from the file
  only in its comments, which name the decisions D-39 and D-40, their numbers
  before the same day's #205 took D-39. Checked on the live project the same
  day, as `service_role`, with a made-up account in a transaction rolled
  back: a row marked `withheld` loses its address and both choices and keeps
  losing them when a sign-in writes it again, the account is found in
  `trackerapp_account_dids` through both tables, and
  `trackerapp_forget_private` leaves neither row. Both tables were empty
  after it. Neither is readable with the public key (RLS on, no policy, no
  grant to `anon` or `authenticated`).
- ✅ **The terms step is live** (2026-12-31, #204 merged as `20e07f7`; D-40,
  `docs/EMAIL.md`): every account is asked once to accept the terms, at its
  next launch. Checked on production the same day without an account:
  `/account/terms` answers 401 to a request with no session and 405 to a GET,
  `/account/email` 401, `/email/notify` and `/email/newsletter` 401 without
  their secrets, and `ethogram.app/privacy` and `/terms` carry the lines of
  December 31. Not checked: nobody had accepted yet (the table was empty), so
  the step itself has been seen only in the preview harness.
- ✅ **`ENABLE_EMAIL` is on** in production since 2026-12-31 (D-41): set on
  the backend and redeployed. The client metadata gained `account:email` and
  nothing else (46 scope words, 45 before). A sign-in started at
  `bsky.social` and at `pds.atpota.to` right after was accepted by each with
  the email word in the first request, so neither needed the request without
  it. Not checked: no sign-in was finished, so what the host's page says, and
  an address arriving in the table, are still to be seen (the table was empty
  after the switch). Someone already signed in shares their address only at
  their next sign-in. Nothing sends mail until Resend is connected (above,
  and §9a). To stop asking, set it to `false` and redeploy; addresses already
  kept stay until deleted.
- ✅ **Every AppView migration through `sql/026_routes.sql` is applied** (§1),
  and the consumer runs on them (§6).
- ✅ **Delete account is on** (`docs/design/account-deletion.md`): the backend
  and the web since 2026-12-27 (#183), `sql/028_account_deletion.sql` the same
  day, the daily sweep (§1), and the consumer since 2026-12-29 (below). Nobody has
  deleted a real account with it yet: `docs/ios/README.md`, "Yours to do, in
  order", 6.

- ✅ **The consumer is up to date** (§6). It has run on a server of the owner's
  since 30 June 2026, as `tracker-jetstream`, and indexes `app.ethogram.*` since
  2026-12-29, when it got the code of `7b6dd21` and its backfill was run. The
  seven rows it held under the old names, a test account's, are gone.
- **From then on it deploys itself**: a push to `main` that touches
  `jetstream-consumer/` checks it, then puts it live on the server, once the
  repository has the `DROPLET_DEPLOY_KEY` secret (`jetstream-consumer/README.md`,
  "Deploy"). New SQL goes in before the merge: without its columns the deploy
  stops and says which are missing.

## 1. Supabase — ✅ schema applied (shared `atpota.to` project)

Already applied by migration to project `zdzjtziydmwkxbzlkwxv`. All objects live in
a dedicated **`trackerapp` schema** (object names keep the `trackerapp_` prefix,
matching the `aturi.aturi_*` convention); RLS verified on every table.

| Migration | Objects (in schema `trackerapp`) | RLS |
|-----------|----------------------------------|-----|
| `sql/001_oauth_tables.sql` | `trackerapp_oauth_sessions`, `…_oauth_state`, `…_frontend_sessions` (+ `…_update_updated_at_column` trigger fn) | on, **no policies** → service-role only (these hold OAuth tokens) |
| `sql/002_oauth_locks.sql` | `trackerapp_oauth_locks` (+ `…_acquire_oauth_lock` / `…_release_oauth_lock` fns) | on, no policies → service-role only |
| `sql/010_appview_tables.sql` | `trackerapp_tracker_records`, `…_entry_records`, `…_challenge_records`, `…_challenge_participant_records`, `…_challenge_leaderboard` (matview) | on + **public SELECT** (AppView is world-readable) |
| `sql/011_folder_tables.sql` | `trackerapp_folder_records` (folders/groups) | on + public SELECT |
| `sql/012_challenge_allowlist.sql` | adds `allowlist`/`visibility` cols to `…_challenge_records`; rebuilds `…_challenge_leaderboard` to enforce the allowlist | (alters existing) |
| `sql/013_notification_tables.sql` | `trackerapp_comment_records`, `trackerapp_notifications` (consumer-derived) | on + public SELECT |
| `sql/014_social_graph_engagement.sql` | `trackerapp_follow_records`, `trackerapp_like_records` (+ feed indexes on `…_entry_records`): the follow graph and likes behind Friends | on + public SELECT |
| `sql/014_tracker_discovery.sql` | adds `source_uri`/`source_did` to `…_tracker_records`; the `trackerapp_tracker_discovery` view (Discover, save counts) | (alters existing); public SELECT on the view |
| `sql/015_entry_auto_backfill.sql` | adds `auto`/`backfill` to `…_entry_records` (+ the feed's partial index): connected trackers' entries and imported history | (alters existing) |
| `sql/016_supporters.sql` | `trackerapp_supporters` (Stripe supporters; a public badge, `docs/SUPPORTERS.md`). `027` renames the table `trackerapp_supporters_016`, private | on + public SELECT (until `027`) |
| `sql/017_leveling.sql` | `trackerapp_progress_records`; the `trackerapp_levels` view (XP, a parity contract with `src/utils/leveling.js`) | on + public SELECT |
| `sql/017_logbook.sql` | adds `title` to `…_entry_records` | (alters existing) |
| `sql/018_referrals.sql` | `trackerapp_referral_records`, the `trackerapp_referrals` view; re-creates `…_levels` | on + public SELECT |
| `sql/019_substrate_recut.sql` | the substrates' promoted columns on `…_tracker_records` and `…_entry_records`; re-creates `…_levels`; **truncates** both tables so the consumer re-indexes them | (alters existing) |
| `sql/020_challenge_goal_rework.sql` | adds `substrate`/`goal`/`template` to `…_challenge_records`; rebuilds `…_challenge_leaderboard` (goal-driven) | (alters existing) |
| `sql/021_moderation.sql` | `trackerapp_block_records`; `trackerapp_reports` (private reports, `docs/MODERATION.md`); adds `engagement` to `…_tracker_records` | blocks on + public SELECT; reports on, **no policies**, revoked from anon/authenticated |
| `sql/022_time_substrate.sql` | adds `categories` to `…_tracker_records` and `started_at`/`ended_at` to `…_entry_records`; re-creates `…_levels`; rebuilds `…_challenge_leaderboard` (time joins it) | (alters existing) |
| `sql/023_game_substrate.sql` | adds `format`/`round_fields`/`scoring` to `…_tracker_records` and `rounds`/`opponent`/`result` to `…_entry_records`; re-creates `…_levels` | (alters existing) |
| `sql/024_push_reminders.sql` | `trackerapp_push_subscriptions`, `trackerapp_push_schedules` (check-in reminders, §8) | on, **no policies**, revoked from anon/authenticated → service-role only (they hold device times) |
| `sql/025_oauth_scopes.sql` | `trackerapp_oauth_collections`, `trackerapp_oauth_wanted` (granular OAuth scopes, §9) | on, **no policies**, revoked from anon/authenticated → service-role only |
| `sql/025_units.sql` | adds `dimension`/`unit_override` to `…_tracker_records` and `dimension` to `…_challenge_records`; rebuilds `…_challenge_leaderboard` so a participant whose tracker measures something else, or free text against a measured challenge, isn't scored (units, D-24 and D-25) | (alters existing) |
| `sql/026_routes.sql` | adds `route` to `…_entry_records`: a workout entry's public route, its encoded polyline only, the ends already cut off (routes, D-28). A private route is never in an entry, so never here; also re-creates `trackerapp_feed_entries` so it carries `route` | (alters existing) |
| `sql/027_supporters_apple.sql` | `trackerapp_supporter_entitlements` (one row per subscription: Stripe, the App Store, Patreon; 016's rows copied in), `trackerapp_appstore_accounts` (each DID's app account token), `trackerapp_appstore_notifications` (Apple's notification log), the `trackerapp_apply_entitlement` function (the ordered write path) and `trackerapp_claim_entitlement` (the only other write: fills an unclaimed purchase's DID, nothing else); 016's table becomes the private `trackerapp_supporters_016` and `trackerapp_supporters` a **view** of `did` and `status` of current supporters only (the badge; nobody who stopped, was refunded or only bought in Sandbox) | the three tables on, **no policies**, revoked from anon/authenticated → service-role only; the view SELECT for anon/authenticated; both functions EXECUTE for service_role only |
| `sql/028_account_deletion.sql` | Delete account: `trackerapp_away_accounts` (who is paused, gone or silent at their host), the view `trackerapp_account_dids` (every DID we hold something of), `data_deleted` on `…_frontend_sessions` (a session that ended because its data was deleted); the functions `trackerapp_delete_account`, `…_forget_index`, `…_forget_private`, `…_set_away`, `…_next_dids`, `…_sweep_sessions`, `…_refresh_leaderboard`; `trackerapp_apply_entitlement` again, which no longer gives a deleted account's payment its DID back | the table on, **no policies**; the table, the view and every function for service_role only |
| `sql/027_account_email.sql` | `trackerapp_account_emails` (the signing-in account's email address, `account:email`, §9) | on, **no policies**, revoked from anon/authenticated → service-role only |
| `sql/028_email_sending.sql` | adds `notify_sent_until` to `trackerapp_account_emails` (how far the email-notification digest has got, §9a) | unchanged (service-role only) |
| `sql/029_group_notify.sql` | `trackerapp_space_notify` (a person's inbox registration for group invites by push, `docs/GROUPS.md`) | on, **no policies**, revoked from anon/authenticated → service-role only (each row's token lets its holder trigger a push) |
| `sql/030_group_declarations.sql` | `trackerapp_group_declarations` (the `org.atgrp.declaration` records the consumer indexes, for Find a group); apply before the consumer that indexes them | on + public SELECT |
| `sql/031_groups_account_deletion.sql` | `trackerapp_account_dids`, `trackerapp_forget_index`, `trackerapp_forget_private` and `trackerapp_sweep_sessions` again, now knowing 029's and 030's tables and the app's sessions as a group; after 028 to 030, and again after any re-run of 028 | (functions and a view) |
| `sql/032_bluesky_graph.sql` | `trackerapp_graph_settings`, `trackerapp_bsky_follow_records`, `trackerapp_bsky_block_records` (the Bluesky follows and blocks of accounts that count them here, D-36), the views over both sources, `trackerapp_accounts_here`, `trackerapp_settle_graph`, and 031's `trackerapp_account_dids` and `trackerapp_forget_index` again; after 031, before the consumer that writes it, and again after any re-run of 028 or 031 | on + public SELECT (public records, all of them); the settling is service-role only |
| `sql/034_terms_and_email.sql` | `trackerapp_terms_acceptances` (who accepted which version of the terms, D-40); on `trackerapp_account_emails`, `withheld` (set by hand for someone who asked us not to keep their address; a trigger then clears the address and both choices at every write) and an address that may be empty only on such a row (D-41); 032's `trackerapp_account_dids` and 031's `trackerapp_forget_private` again, with both tables; after `027_account_email`, `028_email_sending` and 032, before the backend that reads them, and again after any re-run of 028, 031 or 032 | on, **no policies**, revoked from anon/authenticated → service-role only |
| `sql/035_level_scoring.sql` | the `trackerapp_levels` view under D-46's scoring (`src/utils/leveling.js`); after 023, with the web app that has the same rules | (a view, `security_invoker`) |
| `sql/036_challenge_kinds.sql` | `trackerapp_challenge_leaderboard` again (D-57): besides 025's totals and days it scores an average, a form's or a workout's rows or one of its columns, and a project's steps, and says which in a new column, `measure`; after 025, before or after the web app that reads it | (a materialized view, public SELECT) |
| `sql/039_challenge_streaks.sql` | `trackerapp_challenge_leaderboard` again (D-67): 036's, with a challenge won on days scored by its longest run or by how many days, weeks or months count (`measure` `run` or `periods`), a No never a day; after 036, before or after 038 (whose view over the board it puts back), before or after the web app that reads it, and again after any re-run of 036. **Applied 2027-01-02** | (a materialized view; public SELECT until 038, which closes it) |
| `sql/040_usage.sql` | how much the app is used (D-71, §9c): `trackerapp_account_seen` (the first and the last day each account opened the app) and `trackerapp_usage_opened` (a number for each day, week and month), `trackerapp_seen`, which counts an open, `trackerapp_usage`, which answers the admins' page, and 038's `trackerapp_account_dids` and `trackerapp_forget_private` again. After 038; before or after the backend that reads it (without it opens aren't counted and the page says so), and again after any re-run of 028, 031, 032, 034 or 038. **Applied 2027-01-02** | both on, **no policies**, service-role only |
| `sql/037_full_access.sql` | full access without paying (D-55): the `grant` provider on `…_supporter_entitlements`, `trackerapp_set_access` (the only thing that writes one), the private view `trackerapp_anisota_members` over Anisota's `public.membership_tiers`, and 027's `trackerapp_supporters` and 028's `trackerapp_delete_account` again; after 034, before the backend that reads it, and again after any re-run of 027_supporters_apple or 028_account_deletion | (views and functions; the members' view is service-role only) |
| `sql/038_moderation_actions.sql` | `trackerapp_moderation_actions` (what moderators hid, who is kept off feeds and who isn't shown, D-66; `docs/MODERATION.md` §4) and `action_id` on `trackerapp_reports`; the schema `trackerapp_private` with the three functions the read rules ask (never expose it); the "Public read access" policy of sixteen index tables made again to leave out hidden records, stopped accounts and what points at either; the challenge leaderboard closed to the app's key, read through `…_challenge_standings` from then on; `trackerapp_feed_entries` and `trackerapp_tracker_discovery` again, less the accounts kept off feeds, and five new views (`…_profile_entries`, `…_profile_trackers`, `…_xp_leaderboard`, `…_challenge_discovery`, `…_challenge_standings`); `trackerapp_moderated`, `trackerapp_moderate`, `trackerapp_moderation_lift`; `trackerapp_forget_private` and `trackerapp_account_dids` again. After 035, and **after** the backend and the web app that know it are deployed (a build from before it can't read a challenge's board once it is in). **Applied 2027-01-02** | the table on, **no policies**, service-role only; the views `security_invoker` |
| `sql/041_group_starts.sql` | who may start a group on our own host (D-73): `trackerapp_group_starts` (who started which, and when), `first_seen_at` on `…_entry_records` (the day a log first reached us, by our clock; the consumer never writes it, and the column's default fills it), `trackerapp_group_room`, which answers for one account, and 040's `trackerapp_account_dids` and `trackerapp_forget_private` again. After 040, **before** the backend that asks it, and again after any re-run of 028, 031, 032, 034, 038 or 040. **Applied 2027-01-02** | on, **no policies**, revoked from anon/authenticated → service-role only |
| `sql/042_invite_rewards.sql` | supporter status earned by inviting friends (D-78; `docs/SUPPORTERS.md`, "Earned by inviting friends"): `trackerapp_invited_friends` (who has counted for whom), the `invites` provider on `…_supporter_entitlements`, `trackerapp_invites` (counts, and gives what is earned), and `trackerapp_account_dids` and `trackerapp_forget_private` again with the table in them; after 037 and 041, before or after the backend that reads it, and again after any re-run of 028, 031, 032, 034, 038, 040 or 041. **Applied 2027-01-02** | on, **no policies**, revoked from anon/authenticated → service-role only |
| `sql/043_challenge_together.sql` | one target everyone in a challenge reaches together (D-81 §14): `trackerapp_challenge_together`, which adds up the board of each challenge asked about, read through 038's `…_challenge_standings`, so a hidden challenge and a stopped account are out of it. After 038; before or after the web app that reads it (without it a total is said to be not online yet), and never again after a re-run of an older file: it names the view and holds nothing. **Applied 2027-01-02** | (a function, runs as its caller; the app's key may call it) |
| `sql/033_feed_view.sql` | `trackerapp_feed_entries`, what the Following and All feeds and a profile's check-ins read (D-38): public entries of trackers that are public now. After 026, before the app that reads it, and again after any migration that adds a column to `…_entry_records` | (a view, `security_invoker`) |

> **`011`–`014` are ✅ applied** to the shared `atpota.to` project (idempotent, so
> safe to re-run; run in order if applying to a fresh project — `010` first). `014`
> adds the follow graph and like tables behind Friends, and the entry feed
> indexes. The frontend features these back (folders, challenge allowlist,
> notifications, comments, Friends' Following and All feeds, follows, likes)
> still degrade gracefully until the **consumer is deployed** (to populate the
> tables) and the **`trackerapp` schema is exposed** in the API for the
> frontend to read them. The
> `…_challenge_leaderboard` matview needs a `REFRESH` (or pg_cron) once participant
> data exists.

> **`014_tracker_discovery` to `026` are ✅ applied** to the shared project,
> some under other names (`referrals`, `moderation_021`,
> `challenge_goal_rework_020`, `trackerapp_017_logbook`…); `025_units.sql`
> as two migrations, `trackerapp_025_units_columns` and
> `trackerapp_025_units_leaderboard` (section 3, the matview's rebuild). The live
> project also has `trackerapp_025_review_fixes`, from a branch never merged:
> the leaderboard's newest-participant dedupe and its `score` column, the
> `trackerapp_feed_entries` view, `trackerapp_inactive_accounts` and a purge
> function, supporters' column grants, and a levels view read one account at a
> time (`035_level_scoring.sql` replaced it and keeps its rules). `025_units.sql` and
> `026_routes.sql` are written over it, so they keep what it added.
>
> **`027_supporters_apple.sql` is ✅ applied** (2026-12-17, as
> `trackerapp_027_supporters_apple`), minutes after the backend from PR
> #174 went live. Its BEFORE APPLYING query listed nothing, and 016's table
> was empty, so no entitlement was copied. On the live project 016's read
> policy is `Active supporters are public` (`trackerapp_025_review_fixes`,
> above, replaced 016's `Public read access` with it), which 027's `DROP
> POLICY IF EXISTS` doesn't name, so it stayed on
> `trackerapp_supporters_016`. It grants nothing: 027 revoked the table
> from anon and authenticated, and a policy only filters what a privilege
> allows (PostgREST answers anon 401); it goes when the table is dropped.
> On any other project the order below still holds whole.
>
> Deploy the backend
> first (its Stripe and App Store writes go through 027's function, so they
> fail with 500 and are retried until it lands, and `/api/stripe/status`
> answers 503 for everyone), then apply 027 right after it is live, minutes
> not hours: a web page loaded in the gap can't tell a supporter, so it
> offers checkout even to someone already paying (a page already open keeps
> what it knew). Never the other way round, since the old webhook answers
> Stripe 200 on a failed write, so those events would never be retried; and
> for the same reason, once 027 is in with Stripe on, never run the backend
> from before it again (no rollback or revert past this release: fix
> forward; if it ran, resend that window's `customer.subscription.*` events
> from the Stripe Dashboard once the new backend is back). 016's table is
> kept as `trackerapp_supporters_016`, a record of its rows, not a rollback
> path. First run the query in its header
> ("BEFORE APPLYING"): it lists any view or function built on
> `trackerapp_supporters`, which the rename would carry along to the
> private table (none in the repo). 027 takes back the column grants
> `trackerapp_025_review_fixes` gave on the old table (a table-level
> `REVOKE` removes them too) and reloads PostgREST's schema cache itself.
> Proven in PGlite over `001` to `026` with Supabase's roles: anon and
> authenticated read only the view's `did` and `status`.
>
> **On a fresh project**, apply them in filename order. Each can be run
> again except `017_leveling.sql`: once `018` or a later one has re-created
> `trackerapp_levels`, re-running `017` stops with `cannot drop columns from
> view` and nothing after it runs. Skip it when this returns a row:
> `select 1 from information_schema.columns where table_schema = 'trackerapp' and table_name = 'trackerapp_levels' and column_name = 'referrals';`
> Likewise `016_supporters.sql` once `027` is in: it stops at its index on
> what is now a view (skip it when `trackerapp_supporters_016` exists).
> `027` itself can be run again, and then **`028` must be run after it, always**:
> `027`'s `trackerapp_apply_entitlement` would give a deleted account's payments
> back to it. `028` can be run again at any time, and then `031` after it, and
> `032` after that once it is in: each makes some of the one before it again.
>
> **`028_account_deletion.sql` is ✅ applied** (2026-12-27, as
> `trackerapp_028_account_deletion`), just after the backend that uses it. The
> questions asked first: every table can be cleared by the server; no
> supporter from before `027`; `trackerapp_inactive_accounts` is there, empty
> and never written, and nothing calls `trackerapp_purge_accounts`. Both stay,
> as the unmerged `claude/gracious-clarke-i18xpk` uses them. If that branch is
> ever merged, its table has to go into `trackerapp_delete_account` first; so
> has `trackerapp_account_emails` (empty too) before #170 is.
>
> ✅ **Old sessions and sign-in steps** are cleared by
> `trackerapp_sweep_sessions`, which the consumer calls once a day, and so does
> Supabase, at 03:41 UTC since 2026-12-27 (the cron job
> `trackerapp-sweep-sessions`), set with:
> `select cron.schedule('trackerapp-sweep-sessions', '41 3 * * *', 'select trackerapp.trackerapp_sweep_sessions()');`
> It does no harm beside the consumer's.
>
> A backend from before `028` takes a session that was ended by a deletion as
> signed out, so rolling back is safe.
> `019` truncates the tracker and entry tables, so run it before the
> consumer has indexed anything. `025` and `026` must be in place before
> the consumer that promotes their columns.

### Expose the schema (done; for a new project, before anything else)

A new Postgres schema is invisible to the REST/JS API until you add it to
**Dashboard → Project Settings → API → Exposed schemas** (add `trackerapp`). That
step also grants the `anon` / `authenticated` / `service_role` roles `USAGE` on the
schema. **This isn't only a social-features thing** — the backend writes the OAuth
session tables through PostgREST too, so login fails with `PGRST106` until the
schema is exposed. It can't be done in SQL. (Fine to leave until launch while the
app is dormant.) The client code already targets the schema (see §3 / the
`db: { schema: 'trackerapp' }` option in each `createClient`).

### Connection values (from Project Settings → API)

- `SUPABASE_URL` = `https://zdzjtziydmwkxbzlkwxv.supabase.co`
- **anon key** (public) → frontend `VITE_SUPABASE_ANON_KEY`. Safe to expose; it's
  embedded in the frontend bundle. Only needed once the AppView/consumer is live
  (social phase) — the frontend reads personal data from the account's own host
  (its private spaces through the BFF), not Supabase.
- **`service_role` key** (secret) → backend `SUPABASE_SERVICE_KEY`. Copy it from
  the dashboard; the backend uses it to read/write the session + lock tables
  (it bypasses RLS). **Never commit it or expose it client-side.**

> **Starting a fresh, dedicated project instead?** Run `sql/001` + `sql/002`
> (required for auth) and `sql/010` (AppView; optional until the consumer runs) in
> the SQL editor, in order. Each file does `CREATE SCHEMA IF NOT EXISTS trackerapp`
> and creates its objects there, then you expose `trackerapp` as above. If you'd
> rather use the `public` schema in a project of your own, drop the `trackerapp.`
> qualifiers and set each client's `db.schema` back to `public`.

## 2. OAuth signing key (backend)

The confidential client signs with a private JWK. Generate one:

```bash
cd backend
npm install
npm run keys      # prints OAUTH_PRIVATE_KEY_1=... — copy it into the backend env
```

## 3. Deploy — two Vercel projects from this one repo

Both projects build from this repo's **`main`** branch — set each Vercel project's
*Production Branch* to `main`. They differ only in **Root Directory** (below), so
import the same repo twice.

**Backend** (Vercel project, **Root Directory = `backend/`**). Env:

| Var | Value |
|-----|-------|
| `SUPABASE_URL` | `https://zdzjtziydmwkxbzlkwxv.supabase.co` |
| `SUPABASE_SERVICE_KEY` | `service_role` key (from §1) |
| `OAUTH_PRIVATE_KEY_1` | from `npm run keys` |
| `BASE_URL` | `https://<backend-domain>` — your **stable** backend domain |
| `OAUTH_CLIENT_ID` | `https://<backend-domain>/oauth-client-metadata.json` |
| `OAUTH_REDIRECT_URI` | `https://<backend-domain>/oauth/callback` |
| `FRONTEND_URL` | `https://<frontend-domain>` (allowed redirect target) |
| `ENABLE_SPACES` | optional, `true` for private spaces (atproto Spaces, `docs/SPACES.md`) |
| `ENABLE_GROUPS` | optional, `true` for Atmosphere Groups (needs `ENABLE_SPACES`; `docs/GROUPS.md`) |
| `ENABLE_EMAIL` | optional, `true` to ask each account's host for its email address at sign-in (`account:email`) and keep it (D-41, `docs/EMAIL.md`; needs `sql/027_account_email`, `028_email_sending` and `034`). Off, nothing is asked for or kept |
| `MODERATOR_DIDS` | optional, the accounts that moderate (D-66, §9b): DIDs separated by commas or spaces. Unset, nobody does: `/moderation/review` answers 403 to everyone |
| `GROUP_HOST_URL` | optional, the group host New group starts groups on; unset, groups can be joined but not started |
| `GROUP_GATE_SECRET` | optional, what the gate in front of our own group host asks `/groups/gate` with (D-73; `group-host/README.md`): any long random words, the same there. Unset, that answers 503, and the gate starts no group |
| `GROUP_DAYS`, `FREE_GROUPS`, `SUPPORTER_GROUPS` | optional, who may start a group on that host (D-73, `docs/GROUPS.md`): 7 days, 1 group and 5 unless set. Needs `sql/041` |
| `GROUP_HOST_CENSUS_KEY` | optional, only with a group host of our own: the key its count of groups is read with, the same as in the droplet's `.env` (D-70, `group-host/README.md` "Counting the groups"). Unset, Groups we host shows no figures |
| `OAUTH_GROUP_REDIRECT_URI` | optional, defaults to `/groups/callback` beside `OAUTH_REDIRECT_URI` |
| `NATIVE_HTTPS_REDIRECTS` | optional, the iOS app's sign-in, and signing in as a group: a claimed https callback such as `https://<frontend>/oauth/native` (exact; an associated domain of the app; leave unset until the app ships; `backend/README.md` "Native app sign-in") |
| `NATIVE_REDIRECT_URIS` | optional fallback for the iOS app's sign-in, and signing in as a group: `app.ethogram://oauth/callback` (exact). Any app can claim a scheme, so a scheme sign-in (not a group's, which brings no session back) forces the account's consent page and is refused where the server can't show one; don't set it in production where the https kind works |
| `STRIPE_SECRET_KEY`, `STRIPE_WEBHOOK_SECRET`, `STRIPE_PRICE_MONTHLY`, `STRIPE_PRICE_YEARLY` | optional, Stripe supporters (`docs/SUPPORTERS.md`; needs `sql/016` and `sql/027`). The webhook secret is required with Stripe on: without it the webhook applies nothing |
| `STRIPE_PORTAL_CONFIGURATION` | optional, the billing portal configuration for this app; the Stripe account is shared with Anisota, whose own is the default (`docs/SUPPORTERS.md`) |
| `USAGE_TIME_ZONE` | optional, whose midnight a day starts at on the admins' Usage page (D-71, §9c): a name such as `Europe/London`. Unset or not a zone, Eastern time (`America/New_York`) |
| `FREE_TRACKERS`, `FREE_BOARDS` | optional, the free limits (D-43): active trackers and custom boards without supporting the app. Unset, no limit; neither applies until Stripe can take a payment |
| `APPSTORE_BUNDLE_ID`, `APPSTORE_APP_APPLE_ID` | optional, App Store supporters from the iOS app: `app.ethogram` and the app's Apple ID (App Store Connect → App Information); both, or the `/api/appstore/*` endpoints answer `503 not_configured` |
| `APPSTORE_SANDBOX_BADGES` | `false` in production (`true` lets TestFlight and sandbox purchases light the badge, only on a backend with its own Supabase project, never one sharing production's `SUPABASE_URL`: the public view reads each row's `counts` alone, so its Sandbox rows would light production's badge, and production's session tokens work there too) |
| `APPSTORE_ONLINE_CHECKS` | optional, `false` turns off OCSP checks on Apple's certificates (default on) |
| `APPSTORE_ISSUER_ID`, `APPSTORE_KEY_ID`, `APPSTORE_PRIVATE_KEY` | optional, the In-App Purchase key (secret; the `.p8` on one line, `\n` for newlines) |

> **Set `BASE_URL`, `OAUTH_CLIENT_ID`, and `OAUTH_REDIRECT_URI` explicitly** to your
> stable backend domain. If you don't, they fall back to Vercel's per-deployment
> `VERCEL_URL` (e.g. `tracker-backend-abc123.vercel.app`), which changes on every
> deploy — that would make `client_uri` and `jwks_uri` (derived from `BASE_URL`)
> point at a dead URL and break OAuth. `NODE_ENV=production` is set by Vercel
> automatically (it's also what enforces "a private key is required").
>
> `ENABLE_EMAIL` adds one scope too (`account:email`, its own line on the
> host's page). People signed in before keep working without it, and bring
> their address with their next sign-in. A host that refuses the word is asked
> again without it.
>
> Turning on `ENABLE_SPACES` or `ENABLE_GROUPS` adds scopes to sign-in, so people
> signed in before need to sign out and in again; an authorization server that
> can't parse a `space:` scope may refuse sign-in altogether, which is why both
> are off by default.

> **A push that changes nothing here is skipped.** `backend/vercel.json`'s
> `ignoreCommand` runs `backend/scripts/skip-build.sh` before each build, in the
> Root Directory; exit 0 cancels the build, 1 goes on ([Vercel's
> docs](https://vercel.com/docs/project-configuration/project-settings#ignored-build-step)).
> It cancels only when nothing under `backend/` but its `.md` files and
> `scripts/` has changed since the commit last deployed, not even to be put back
> (the change may still be building), and builds whenever it can't tell: a
> branch's first deployment, a commit older than the ten Vercel clones, any
> error of git's. A skipped push is *Canceled* in the project's list, and the
> deployment before it stays. Two things follow. **A changed environment
> variable no longer goes live with the next push to `main`**: press
> Redeploy on the deployment that is *Current* (the same commit again always
> builds), not on a canceled one. And the project has to let builds see the
> system environment variables (Settings, Environment Variables), for
> `VERCEL_GIT_PREVIOUS_SHA`; without them every push is built, as before.

**Frontend** (Vercel project, Root Directory = repo root). Env:

| Var | Value |
|-----|-------|
| `VITE_USE_BACKEND_OAUTH` | `true` |
| `VITE_BACKEND_URL` | `https://<backend-domain>` |
| `VITE_SUPABASE_URL` | `https://zdzjtziydmwkxbzlkwxv.supabase.co` (optional until social) |
| `VITE_SUPABASE_ANON_KEY` | anon key (optional until social) |

> A merge that touches nothing the web app is built from (docs, `ios/`, the
> servers) makes no frontend deployment: Vercel shows it as Canceled, by the
> *Ignored Build Step* (`vercel.json`'s `ignoreCommand`,
> `scripts/skip-build.sh`; its line in the build log says why it built or
> skipped). These variables are compiled into the build, so after changing one,
> redeploy from the dashboard with **Use project's Ignore Build Step**
> unticked: a change of variable is not a change of file.

**Order (resolves the chicken-and-egg):**

1. Deploy the **backend** first so `OAUTH_CLIENT_ID` resolves to a live metadata URL.
2. Deploy the **frontend**, pointing `VITE_BACKEND_URL` at the backend.
3. Set the backend's `FRONTEND_URL` to the real frontend domain and **redeploy the
   backend** (the callback only redirects back to an allowed origin).

### The domain: `ethogram.app`

Registered at Cloudflare on 2026-12-27; its DNS is there too, every record
**DNS only** (grey cloud), since Vercel issues the certificates.

| Record | Value | For |
|--------|-------|-----|
| `A ethogram.app` | `216.150.1.1` and `216.150.16.1` | the frontend (✅ added) |
| `CNAME www` | `1ab48d49a8ad1a47.vercel-dns-016.com` | redirects to `ethogram.app` (✅ added) |
| `CNAME api` | `ab3bd0efee2f1cc3.vercel-dns-016.com` | the backend (✅ added) |

What points where, on the production projects:

| Project | Var | Value |
|---------|-----|-------|
| backend | `FRONTEND_URL` | `https://ethogram.app` |
| backend | `BASE_URL` | `https://api.ethogram.app` |
| backend | `OAUTH_CLIENT_ID` | `https://api.ethogram.app/oauth-client-metadata.json` |
| backend | `OAUTH_REDIRECT_URI` | `https://api.ethogram.app/oauth/callback` |
| frontend | `VITE_BACKEND_URL` | `https://api.ethogram.app` |

`isAllowedFrontend` takes `FRONTEND_URL`'s one origin, so nobody can sign in at
the frontend's old `*.vercel.app` address. The client id is an address too:
changing the backend's domain signs everyone out, which is why it moved before
launch. The backend's old address still answers, but nothing should be pointed
at it.

## 4. Local development

```bash
npm install
npm run dev      # frontend on http://localhost:3000
```

OAuth needs the client metadata served over HTTPS at a URL the PDS can fetch, so
`client_id` can't be `localhost`. Two options:

- **Easiest:** deploy the backend once and point the local frontend at it
  (`VITE_BACKEND_URL=https://<backend-domain>`, `VITE_USE_BACKEND_OAUTH=true`).
  Add your local `http://localhost:3000` to the backend's `FRONTEND_URL` so the
  callback can return to it.
- Or run the backend locally behind an HTTPS tunnel (e.g. `cloudflared`/`ngrok`)
  and set `BASE_URL`/`OAUTH_CLIENT_ID`/`OAUTH_REDIRECT_URI` to the tunnel URL.

## 5. Verify the pipeline — ▢ remaining

1. Sign in with a real Bluesky handle. Confirm your handle shows in the sidebar
   (desktop) or at the top of You (phone).
2. Make a **Yes or no** tracker (New tracker in the sidebar on desktop, New on
   Trackers on a phone) and tick it on the Trackers list. Then confirm the
   records are really on your PDS (not just local state):
   - Resolve your PDS: open `https://plc.directory/<your-did>` → the `#atproto_pds`
     service endpoint.
   - `https://<your-pds>/xrpc/com.atproto.repo.listRecords?repo=<your-did>&collection=app.ethogram.number`
     → the tracker.
   - `…collection=app.ethogram.entry` → an entry with today's `date` and `value:1`.
3. The same day, open the tracker, choose **Log** *name* and answer **Not done**
   (or answer **No, not today** in a check-in) → re-list: the **same entry
   rkey** now has `value:0` (deterministic-rkey upsert, no duplicate). Ticking
   a ticked one on the list clears the day instead: the entry is deleted.
4. **An amount** tracker: log a number → entry `value == round(input * 10^scale)`.
5. **A project** tracker: tick a step → re-list `…collection=app.ethogram.project`
   → that record's `milestones[i].done` is `true` with a `doneAt` (read-merge-write;
   the record still calls steps milestones).
6. Delete a tracker (its settings, More) → it and its entries disappear from
   `listRecords`.

After login works, sanity-check the backend wrote a session row (service-role only):
`select sub, updated_at from trackerapp.trackerapp_oauth_sessions order by updated_at desc limit 5;`
(run it in the Supabase SQL editor — the anon key can't read this table).

## 6. AppView / consumer

The `jetstream-consumer/` runs on a server of the owner's (its registry points at
the `trackerapp_` tables). To set it up anew:

1. Apply the SQL first: every AppView migration through `sql/026_routes.sql`,
   and `028` for accounts that leave, in filename order (§1). The consumer writes the columns they add, and
   `db.js` treats a missing column as a real upsert error: deployed before
   `025`, every number tracker and challenge it indexes fails (the columns
   `dimension` and `unit_override`). Deployed before `026`, every entry it
   indexes fails, workout or not (the column `route`, a public route's
   polyline). `021` has the same rule for blocks and `engagement`
   (`docs/MODERATION.md`). `032` goes in before the consumer that reads
   Bluesky's follows and blocks: without it that part does nothing, and the
   app doesn't offer it.
2. On a long-running host (VPS/Fly/Railway — **not** Vercel serverless; it holds a
   WebSocket), copy `jetstream-consumer/.env.example` to `.env`, set
   `SUPABASE_URL` + `SUPABASE_KEY` (service role) in it and run it with
   `DRY_RUN=true` first to validate column mappings, then for real.
3. Sanity check native JSONB:
   `select record->>'name' from trackerapp.trackerapp_tracker_records` returns the
   bare name (not a quoted string).
4. Backfill pre-existing public records with `node src/backfill.js` (one-shot,
   through the same row mapper): every account the database holds anything of,
   or the handles or DIDs named after it. Then leave the consumer running on
   the firehose.

**Bluesky follows and blocks** (`sql/032`, D-36). For the accounts whose
preferences say so, the consumer reads their two lists at their host and then
listens for those accounts alone. It learns who they are from the preferences
records it sees, so once, after deploying it, run `node src/backfill.js`: it
reads the preferences of everyone already here, and "here so far" counts them
from the start. `select count(*), count(*) filter (where follows) from
trackerapp.trackerapp_graph_settings;` says how many it knows.

**Accounts that leave.** With `sql/028` the consumer acts on the network's
`account` notices: an account whose host says it was deleted goes from the
index and from the server's tables; a paused, suspended or taken-down one goes
from the index now and from the rest after 90 days; one that comes back is read
again from its host. What it missed it finds by looking: **a day's look** (a
minute after it starts, then every 24 hours) at the accounts that are away and
at old sign-ins, and **a week's look** at every account, one a second, which
also looks its handle up again and reads anew one whose oldest records the index
lacks. It keeps
when it last looked in `tracker-looks.json` beside its cursor. After a new
Supabase key it must be restarted; until then it waits and loses nothing.
`docs/design/account-deletion.md` §11.

**Updating it** is a push to `main`: `jetstream-consumer/README.md`, "Deploy",
which has the systemd unit and the rest.

## 7. Troubleshooting

- **Login hangs on the backend domain ("waiting for…", never redirects), or
  `/jwks.json` returns 500.** The OAuth client failed to initialize — almost
  always bad client-metadata env. Open `https://<backend>/oauth-client-metadata.json`:
  `client_id`, `client_uri`, and `jwks_uri` must all be absolute **https** URLs on
  your backend's host. Set `OAUTH_CLIENT_ID`, `OAUTH_REDIRECT_URI`, and `BASE_URL`
  **with the `https://` scheme** (the backend now defaults a missing scheme to
  https, but set it explicitly). `client_id` must equal
  `<BASE_URL>/oauth-client-metadata.json`, and `redirect_uris[0]` must be
  `<BASE_URL>/oauth/callback` — same host as `client_id`.
- **Login returns `Invalid redirect_uri. Must be an allowed frontend URL.`** The
  backend's `FRONTEND_URL` must equal the exact origin you load the app from
  (e.g. `https://<frontend>.vercel.app`). The frontend sends the page's own
  address as the redirect target (its path and a one-time `?signin=` nonce
  on its origin); the backend only allows `FRONTEND_URL`'s origin. Update it
  and redeploy the backend. From the iOS app, the same answer means
  neither `NATIVE_HTTPS_REDIRECTS` nor `NATIVE_REDIRECT_URIS` lists the app's
  callback character for character (the backend's logs name any entry it
  ignored, and why). `400 NATIVE_CONSENT_UNSUPPORTED` means the app signed in
  through the custom-scheme fallback to an account whose server can't show a
  consent page: use the https callback.
- **Sign-in comes back, but the app is still signed out** (the address loses
  its `?session=&did=` and nothing else happens). The app takes a session only
  from a sign-in this browser started in the last 15 minutes: `signIn()` keeps
  a nonce in local storage and the return must carry it back as `?signin=`
  (`oauth-client-backend.js`). A return opened in another browser or
  profile, after the site's storage was cleared, or more than 15 minutes
  later is refused on purpose; sign in again from the same browser. A
  backend that drops the redirect target's own query would lose the nonce
  too: it must add `session` and `did` to that address, not replace its
  query (`backend/api/oauth/callback.js` does).
- **Login errors with a PostgREST / `PGRST106` "schema must be one of…" message.**
  The `trackerapp` schema isn't exposed — add it under Project Settings → API →
  Exposed schemas (see §1).
- **The backend root `/` shows a Vercel `404: NOT_FOUND`.** Expected — there is no
  `/` route. Health-check `/oauth-client-metadata.json` or `/jwks.json` instead.
- **The Reminders switch says the server isn't set up.** `/push/config` answers
  `configured: false`: one of the §8 env vars, Supabase or the `web-push`
  package is missing (the backend log lists which). A deploy with
  `"*/5 * * * *"` refused on the Hobby plan: see §8 step 4.
- **Reminders stopped on one device.** Notification permission was revoked or
  the push service expired the subscription (the next send deletes it). Opening
  that check-in's setup on the device shows the switch's real state; turn it
  on again.

## 8. Check-in reminders (web push) — ▢ optional

A device can turn on reminders for a check-in at set times or random moments
(the Reminders switch on `/check-ins/:id`), so it is reminded when the app is
closed. Design: `docs/design/reminders.md`. It is **env-gated**: until every
step below is done, `/push/config` answers `configured: false` and the switch
says "Reminders aren't set up on this app's server yet", and nothing else
changes.

**What turning it on shares.** The device sends that check-in's times (or its
random window), days and its time zone to the backend, which keeps them in two
private tables (service role only, like the moderation reports). That is the
one time this server keeps them (D-1's note), and the switch says so. Nothing
public goes to the user's PDS.

1. **Apply the migration** (done on `zdzjtziydmwkxbzlkwxv`). Run
   `sql/024_push_reminders.sql` in the Supabase SQL editor (idempotent). It creates `trackerapp_push_subscriptions` and
   `trackerapp_push_schedules` in the `trackerapp` schema with RLS on, no
   policy, and privileges revoked from `anon` and `authenticated`.
2. **Generate the VAPID keys and a cron secret.**
   ```bash
   cd backend
   npm run vapid      # prints VAPID_PUBLIC_KEY, VAPID_PRIVATE_KEY, VAPID_SUBJECT, CRON_SECRET
   ```
   (Same format as `npx web-push generate-vapid-keys`.) Keep the private key
   and the secret secret. Changing the key pair later strands existing
   subscriptions; devices re-subscribe when someone next opens a check-in's
   setup.
3. **Set the backend env** (Vercel project for `backend/`):

   | Var | Value |
   |-----|-------|
   | `VAPID_PUBLIC_KEY` | from `npm run vapid` (public; the app subscribes with it) |
   | `VAPID_PRIVATE_KEY` | from `npm run vapid` (secret) |
   | `VAPID_SUBJECT` | `mailto:you@yourdomain` or an `https://` URL: a contact for the push services |
   | `CRON_SECRET` | from `npm run vapid` (secret); Vercel sends it to the cron as a Bearer token |
   | `PUSH_ENDPOINT_HOSTS` | optional: extra push-service host suffixes, comma-separated (FCM, Mozilla, Apple and Windows are built in; anything else is refused) |
   | `PLC_URL` | optional: the PLC directory for finding a user's PDS (default `https://plc.directory`) |

   The frontend needs nothing new: it already reaches the backend through
   `VITE_BACKEND_URL`.
4. **The scheduler.** Something has to call `/push/send` every 5 minutes.
   `backend/vercel.json` has no 5-minute cron on purpose: on the Hobby plan a
   cron may run at most once a day and a more frequent one fails the deploy,
   and this backend is the BFF every sign-in goes through. (Its one cron, the
   daily email digest, is allowed on Hobby.) The
   default is an outside scheduler (a GitHub Actions `schedule`, cron-job.org,
   a VPS crontab):
   ```bash
   curl -fsS -H "Authorization: Bearer $CRON_SECRET" https://<backend-domain>/push/send
   ```
   On a paid plan (Pro or above) you can use a Vercel cron instead: add this
   entry to the `crons` list in `backend/vercel.json`, which already holds the
   daily email digest (§9a) (Vercel runs crons on production deployments only,
   and sends `CRON_SECRET` as the Bearer token itself):
   ```json
   { "path": "/api/push/send", "schedule": "*/5 * * * *" }
   ```
   Each run sends the reminders that are due (a reminder more than 30 minutes
   late is skipped, not sent) and answers counts only:
   `{ success, due, sent, gone, failed, skipped }`. The same call cancels, at
   Stripe, what a deleted account left behind and couldn't be cancelled at once
   (`docs/SUPPORTERS.md`), so it must go on being made even with no reminders
   set up. Until a scheduler calls it,
   nothing is sent, though the switch can already be turned on.
5. **Redeploy the backend** (it installs `web-push`), then check:
   `https://<backend-domain>/push/config` → `{"configured": true, "publicKey": "B…"}`.
   If it says `false`, the backend log names what is missing (never the values).
6. **Try it.** Install the app (on iPhone and iPad web push works only from a
   home screen app, iOS 16.4 or later), open a check-in at set times, turn on
   **Remind me on this device**, and allow notifications. At its next time a
   notification reads "Time for your evening check-in" and opens the check-in.
   `select checkin_id, next_due_at from trackerapp.trackerapp_push_schedules;`
   in the SQL editor shows what is scheduled.

**Rows go away** when the device turns the reminder off (also when its
notifications are blocked, or when this server says reminders are off: turning
one off needs only Supabase), when the account's data is deleted or its host
says it is gone or paused (`sql/028`), when the account signs out (`/oauth/logout`
deletes every subscription of the account, as it ends every session), when a
push service says the subscription is gone (404/410), and when the public
check-ins record stops listing the check-in (it is never reminded about from
then on; the row goes after a day, so a schedule ahead of the device's outbox
isn't lost).

**Checks.** `node backend/scripts/check-push.mjs` (or `npm run check` in
`backend/`) asserts the schedule maths and that the random moments match the
app's; with `web-push` installed it also signs and encrypts a test push with a
generated key pair.

## 9. Sign-in scopes and connecting other apps — ✅ `sql/025_oauth_scopes.sql` applied

Sign-in asks only for what the app writes (`backend/lib/scopes.js`, D-33): its
own `app.ethogram.*` records, image uploads, Bluesky posts, and Bookhive's and
Popfeed's records for Books and Films, plus reading the account's email address
(`account:email`, read only). A Coffee tracker asks for Arabica's six at its first
save (D-82), and a tracker that needs to write any other
app's records asks for that one collection later, and the person signs in once
more to allow it (`POST /oauth/step-up`).

Our own records are one word, `include:app.ethogram.authFull`, a permission set
published with the other lexicons (`node scripts/publish-lexicons.mjs
--publish`). **Publish it before the backend that names a changed one**, and a
day before the app writes a new record type: hosts keep a set for up to a day.
A host that can't look it up is asked again with the collections one by one.

**Publishing the lexicons.** `.github/workflows/lexicons.yml` does it on every push
to `main` that changes `lexicons/`: it writes what differs to the `ethogram.app`
account, reads it back, and fails if anything isn't as the files say. It needs one
repository secret (GitHub → Settings → Secrets and variables → Actions),
`ETHO_GRAM_PASSWORD`: an app password of that account, made for this alone so it
can be revoked alone. Without it, a run with something to write fails and says
so. After setting it, Actions → Lexicons → Run workflow. By hand it is the
command above, and with no flag that only lists what would change. Merging
publishes and deploys at the same moment, so a changed permission set still
goes to `main` in a pull request of its own, a day ahead.

1. **Apply the migration** (done on `zdzjtziydmwkxbzlkwxv`). Run
   `sql/025_oauth_scopes.sql` in the Supabase SQL editor (idempotent).
   Without it the backend still signs people in; only connecting a
   brand-new outside collection answers `REGISTRY_UNAVAILABLE`.
2. **Redeploy the backend.** The client metadata at
   `/oauth-client-metadata.json` is now built per request from the registry.
3. **Existing sessions** keep their old `transition:generic` grant until they
   next sign in; nothing breaks for them.
4. **The account's email** (`docs/EMAIL.md`). With `ENABLE_EMAIL=true` the
   sign-in asks for `account:email`, and the callback reads the address and
   whether it's confirmed from `com.atproto.server.getSession` when the grant
   covers it, keeping one row per account in `trackerapp_account_emails`
   (`backend/lib/account-email.js`). Apply `sql/027_account_email.sql`,
   `028_email_sending.sql` and `034_terms_and_email.sql` (each idempotent);
   without them sign-in still works and the address isn't kept. A session
   from before the switch has no address until its next sign-in. The same row
   holds two opt-in choices, the newsletter and email notifications, both off
   until the person turns them on, in Settings (`GET`/`POST /account/email`,
   `backend/api/account/email.js`, `hooks/useEmailChoices.js`) or, for the
   newsletter, by a tick on the terms step (`POST /account/terms`), with when
   each was last set. Email goes out through Resend (§9a). The privacy policy
   (`src/constants/legal.js`) says what the address and choices are used
   for; change both together.

Optional backend env:

| Variable | Default | What it does |
|---|---|---|
| `OAUTH_METADATA_CACHE_MS` | `600000` | How long an account's server may cache the client metadata; `SCOPE_PENDING` tells the app to wait this long after a new collection |
| `OAUTH_MAX_NEW_COLLECTIONS_PER_DAY` | `10` | New outside collections one account may register per day |
| `OAUTH_MAX_REGISTERED_COLLECTIONS` | `400` | Outside collections the metadata may declare in all |
| `PUBLIC_APPVIEW_URL` | `https://public.api.bsky.app` | Where `/oauth/session` reads the profile (it no longer needs an authenticated call) |

## 9a. Sending email through Resend — ▢ ready to connect

> **Was on hold (Dec 14, 2026)** until the app had its name and domain; it now
> has both (Ethogram, `ethogram.app`, Dec 27). Email sends from a **separate
> subdomain**, `updates.ethogram.app` (any subdomain works), not the domain
> the PDS sends from, so a spam complaint about a newsletter can't hurt the
> PDS's sign-in emails. Already set on `habit-tracker-backend` (production):
> `EMAIL_UNSUBSCRIBE_SECRET`, `EMAIL_ADMIN_SECRET` (revealable in Vercel when
> sending a newsletter) and `CRON_SECRET`. Left: add `updates.ethogram.app`
> in Resend (Domains) and its DNS records at the registrar, create an API key
> with sending access for that domain only, and add `RESEND_API_KEY`
> (Sensitive) and `EMAIL_FROM` (e.g. `Ethogram <hello@updates.ethogram.app>`)
> on Vercel, plus `EMAIL_REPLY_TO` if replies should reach a real inbox.
> Until then the code is safe to have live: without `RESEND_API_KEY` and
> `EMAIL_FROM` nothing sends, and the daily digest cron answers 503.

The backend sends three kinds of email through Resend's HTTP API
(`backend/lib/email-send.js`, no package): the **newsletter** and **email
notifications**, each only to accounts that turned it on in Settings and whose
account host says the address is confirmed, and **account notices** (nothing
sends one yet). Every newsletter and notification email carries an
unsubscribe link (`/email/unsubscribe`, signed per account and kind, with
RFC 8058 one-click headers) and atpotato's postal address.

1. **Resend.** Add `updates.ethogram.app` in Resend (Domains), put the DNS
   records it lists on `ethogram.app` at the registrar, wait for it to show
   Verified, and create an API key with "Sending access" for that domain only.
2. **`sql/028_email_sending.sql`** (idempotent) is applied on
   `zdzjtziydmwkxbzlkwxv`. Without it the digest answers 503 and sends
   nothing; the newsletter doesn't need it.
3. **Backend env vars:**

   | Variable | What it is |
   |---|---|
   | `RESEND_API_KEY` | the Resend API key (secret) |
   | `EMAIL_FROM` | the From line, e.g. `Ethogram <hello@updates.ethogram.app>`, on the verified domain |
   | `EMAIL_UNSUBSCRIBE_SECRET` | any long random string (secret), e.g. `openssl rand -base64 32`; signs unsubscribe links, so changing it breaks the links in emails already sent |
   | `EMAIL_ADMIN_SECRET` | another long random string (secret); the Bearer token for sending a newsletter |
   | `CRON_SECRET` | the same one reminders use (§8); Vercel sends it to the digest cron |
   | `EMAIL_REPLY_TO` | optional: where replies go |
   | `EMAIL_POSTAL_ADDRESS` | optional: the footer's postal address (default: atpotato's, as in the privacy policy) |
   | `APP_NAME` | optional: the app's name in emails (default `Ethogram`) |
   | `EMAIL_APP_URL` | optional: the app's address for links (default `FRONTEND_URL`) |

4. **Email notifications** go out once a day: `backend/vercel.json` has a
   daily `crons` entry for `/api/email/notify` at 14:00 UTC (a daily cron is
   allowed on the Hobby plan). Each opted-in account gets one email listing
   the in-app notifications it hasn't been emailed yet (from people neither
   side blocked), or nothing when there are none. To run it by hand:
   ```bash
   curl -fsS -H "Authorization: Bearer $CRON_SECRET" https://<backend-domain>/email/notify
   ```
5. **A newsletter** is sent by hand. It is a dry run unless `dryRun` is
   `false`, so try it first:
   ```bash
   curl -fsS -X POST https://<backend-domain>/email/newsletter \
     -H "Authorization: Bearer $EMAIL_ADMIN_SECRET" -H "Content-Type: application/json" \
     -d '{"issue":"2027-01","subject":"News from Ethogram","body":"Hello!\n\nHere is what changed.","dryRun":true}'
   ```
   The answer says how many accounts would get it. Send it with
   `"dryRun": false`; the same `issue` sent again within a day doesn't send
   twice. If the answer has `next`, repeat with `"after": "<next>"`.

## 9b. Moderators (D-66) — ✅ on since 2027-01-02

`docs/MODERATION.md` §4 says what a moderator can do and where it is enforced.
How it was turned on, in this order, which is the order for another project
too:

1. **Deploy first**: merge the work, so the backend and the web app that
   know `sql/038` are live. Until the SQL is in, the endpoint answers `503
   not_configured`, the apps read the older views, and nothing is hidden: it
   changes nothing for anyone.
2. **Apply `sql/038_moderation_actions.sql`** (after 036; before or after
   037, which it neither needs nor touches). It changes who the
   index serves which rows to, so read its header first; it is idempotent.
   It also closes the challenge leaderboard to the app's key: a build from
   before step 1 (a tab left open since) says a challenge's board didn't load
   until it reloads, which the app does at its next launch. An app open on
   the new build picks the new views up within five minutes, with no reload.
   Supabase's advisor will then flag `trackerapp_challenge_standings` as a
   view that runs as its owner: it is the one that is meant to
   (`docs/MODERATION.md` §4).
3. **Leave `trackerapp_private` out of Exposed schemas** (Project Settings →
   API). The file makes that schema for the three functions the read rules
   ask. Exposed, anyone could ask for the whole list of who is hidden.
4. **Set `MODERATOR_DIDS`** on the backend (Production): the brand account's
   DID and each moderator's, separated by commas. A DID, not a handle: a
   handle can change hands. Then **Redeploy**: a changed environment variable
   goes live only with one (§3).
5. Sign in as one of them: Settings has an Admin row with Moderation in it, and every More menu
   that carries Report has the moderator's items. Someone signed in before
   the Redeploy sees them at their next launch.

**What was checked on 2027-01-02**: the functions, the sixteen read rules
and the new views in the project are the repo's file, compared by hash with
it run on a test Postgres; the app's key reads every row it read before, and
can't read the moderators' list or the leaderboard under the standings, nor
act. Then, in one transaction rolled back at the end, so nobody ever saw it:
a tracker hidden took its check-ins with it, an account kept off feeds was
gone from the feed, Discover and the leaderboard and still on its profile, an
account stopped was gone whole, and undoing each put every row back. The
endpoint answers 401 to someone not signed in.

Who moderates and who has full access without paying (`/settings/access`,
D-55) are two lists on purpose (the owner's word): being on one says nothing
about the other.

To take someone off the list, remove their DID and Redeploy; what they did
stands until another moderator undoes it. After any re-run of a migration
`038`'s header names (010, 011, 013, 014, 017, 018, 021, 030, 032, 033 and
the others there), run `038` again: each of those makes a read rule or a feed
view again without it. 020, 022, 025 and 036 make the leaderboard again,
readable around the rules: once `038` is in, their `DROP` is refused while
`trackerapp_challenge_standings` stands on it, so drop that view, run the
older file, then run `038` again. After `038`, run `041` again, which knows
two tables more.

Going back: `DROP POLICY` and re-create "Public read access" `USING (true)` on
the sixteen tables (`038` §4 lists them), `GRANT SELECT ON
trackerapp.trackerapp_challenge_leaderboard TO anon, authenticated`, and run
`033` and `014_tracker_discovery` again for the two feed views. The five new
views can stay; nothing older reads them.

## 9c. How much the app is used (D-71)

Settings → Admin → Usage, for an admin (`docs/SUPPORTERS.md`, "Full access
without paying"). It needs one migration and nothing else.

1. **Apply `sql/040_usage.sql`** in the SQL editor, after `038` (done on
   2027-01-02). It can be run
   again. It starts the count of who opens the app with everyone already here:
   their first day is when they accepted the terms or first signed in, and
   today's, this week's and this month's numbers start from the sessions used in
   them. Opens from before it can't be known.
2. **Deploy the backend** that has `api/admin/usage.js` (a push to `main` does).
   Either order is safe.
3. Days start at midnight Eastern time (`America/New_York`, the owner's). To move
   that, set **`USAGE_TIME_ZONE`** (§3) and Redeploy: a day already counted isn't
   counted again.

Check it: `select * from trackerapp.trackerapp_usage_opened order by start desc;`
goes up by one the first time each account opens the app in a day.

## 10. Private spaces, private fields, routes and areas (optional)

atproto Spaces are off until you turn them on; `docs/SPACES.md` has the whole
story. Set `ENABLE_SPACES=true` on the backend to request the `space:` grants
(a host that refuses them is asked again without them, so nobody is kept
out). Once it has been on,
leave it on: with it off nobody's private spaces can be found any more, so
Delete account can't delete them and says it didn't look. Existing sessions
keep the scope they were granted: sign out and back in after turning it on.

**Check-ins, boards, the clock and settings** (D-50, `docs/SPACES.md`) are kept in
the personal space once the lexicons say they may be:

- The lexicons are published (above, 2027-01-01):
  `app.ethogram.personal` with its six new `collections`, the new
  `app.ethogram.privateSettings`, and the changed `app.ethogram.preferences` and
  `app.ethogram.checkins`. Until a host has read them, everything stays where
  it was.
- Nobody has to sign in again. A host writes the declared collections into the
  grant at the next token refresh, once its own copy of the declaration is
  renewed (within about a day). To see it sooner, sign out and in.
- The backend needs its deploy (`/spaces/blob`, for photos on private entries, and
  the reminders' reads) and no new setting. Nothing in Supabase, nothing for the
  consumer.

**Private fields** (P8.3, D-26) keep a form column's values in a
`app.ethogram.entryPart` record in the owner's personal space:

- Publish the `app.ethogram.personal` declaration with
  `app.ethogram.entryPart` in its `collections` before any part is
  written.
- A session whose authorization snapshotted the old collection list may need
  a fresh sign-in.
- `backend/lib/config.js` needs no change (its `space:` grants name the
  space types, not collections), and nothing is applied in Supabase: a part
  is never on the firehose, so the consumer and the AppView never see it.

**Routes** (P8.6, D-28): a workout whose routes are set to A private space
keeps each imported route in that row's `app.ethogram.entryPart`
(`docs/SPACES.md` "A workout's private route"):

- The same declaration covers it: publish it with `entryPart` before a
  private route is imported, even with no private column. Until then the
  part write is refused: the store says a change wasn't saved, and the
  workout is kept with no route anywhere.
- `sql/026_routes.sql` is for public routes only (the entry's trimmed
  line); a private route is never in an entry, so never in the AppView.

**Areas** (P8.4, D-27) keep an area's trackers from the personal space in a
`app.ethogram.folderPart` record there, with the area's folder's rkey
(`docs/SPACES.md` "Areas"):

- Republish the `app.ethogram.personal` declaration with
  `app.ethogram.folderPart` in its `collections` (after `entryPart`)
  before an area can hold a private tracker. Until then a part write is
  refused: the store drops it, says a change wasn't saved and reloads, and
  the area keeps only its public members. A part read fails too: the parts
  the store held stay, never read as none, and while none has been read an
  edit writes only the folder.
- A session whose authorization snapshotted the old collection list may need
  a fresh sign-in.
- `backend/lib/config.js` is unchanged, and nothing is applied in Supabase:
  the folder lexicon is unchanged and the part is never on the firehose.
