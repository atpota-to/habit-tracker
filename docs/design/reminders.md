# Reminders by web push (plan P6.3)

A `times` or `random` check-in can remind this device when it's due, even with
the app closed. Spec §10.10 asked for it; decision D-1 says times stay on the
device, so turning a reminder on is the one place they leave it, and the row
says so.

## The flow

1. **Opt in per check-in, per device.** The Reminders row on a check-in's
   setup (`/check-ins/:id`) is a switch, "Remind me on this device". Each
   device decides for itself (`state/checkinDevice.js` keeps `remind`); a
   second device starts off.
2. **Subscribe.** The browser asks for notification permission (in the
   switch's own press, as Safari requires), then subscribes with the Push API
   using the backend's VAPID public key (`GET /push/config`).
3. **Send the schedule.** The device posts its subscription and that check-in's
   schedule to the backend (`POST /push/subscription`, `action: 'put'`, signed
   in with the BFF session token): id, name, kind (`times` or `random`), count,
   days, this device's times or random window, its IANA time zone, and whether
   it is paused. The backend keeps them in two **private** tables
   (`trackerapp_push_subscriptions`, `trackerapp_push_schedules`;
   `sql/024_push_reminders.sql`: RLS on, no policy, revoked from the client
   roles, service role only, like `trackerapp_reports`). Nothing is written to
   the PDS.
4. **Send when due.** A scheduler calls `/api/push/send` every 5 minutes
   (`CRON_SECRET`): an outside one by default, or a Vercel cron on a paid plan
   (`backend/vercel.json` has no `crons` block, since a frequent one fails
   every deploy on Hobby; `docs/SETUP.md` §8). Each schedule row carries its next moment
   (`next_due_at`), so a run reads only the rows that are due (up to 200, six
   at a time), decides each moment, claims the row (a version check, so
   overlapping runs never send twice) and moves it on to its next moment, and
   sends with `web-push` and the VAPID keys. To decide, it first asks the
   user's PDS, best effort, whether the account is active
   (`com.atproto.sync.getRepoStatus`) and, at the same time, for the public
   check-ins record (deleted, paused, renamed or re-scheduled elsewhere wins
   over the stored copy), then reads the occurrence record `<id>-<date>-<n>`
   (already finished: no reminder). All three come before the claim, so once a
   row is claimed only the send is left. A deactivated, taken-down or
   suspended account (or one its PDS no longer has) gets no reminder (skip
   reason `inactive`); its schedule stays and moves on, for when the account
   comes back. When the PDS cached for an account says it isn't active and the
   DID document now names another PDS (an account that moved), only the new
   PDS's answer counts, and the check-ins record is read there. A read that
   gets no answer never stops a reminder. A check-in the record doesn't list is
   never reminded about (its row goes after a day). A moment more than 30
   minutes late is skipped, not sent. A re-send (a save, a sync) keeps a moment
   that is due but not yet sent, and bumps the row's claim, so a run that read
   the row before it can't send the old schedule's moment over the new one.

   **The host rules.** Every read the run makes for an account (its DID
   document from `PLC_URL` or the `did:web` host, then `getRepoStatus` and the
   two record reads at its PDS) keeps to the backend's outbound host rules,
   the ones spaces use (`lib/config.js#outboundUrl`, `lib/spaces.js#safeFetch`):
   `https` on the default port, to a DNS name whose addresses are all public,
   no redirects, 4 s and 1 MB per request. A DID document that names any other
   PDS (http, a port, an IP literal, a local name, a private address) gets no
   request, and its reminders still go out, as when a read couldn't be made;
   a paused or deleted check-in on such an account isn't seen.
   `SPACES_ALLOW_INSECURE_HOSTS=true` lifts the rules for a local PDS or PLC,
   outside production only.

   **The run's clock** (`lib/push.js#RUN_TIMING`), inside the function's 30 s:
   every read gives up 15 s after the run started, and no row starts after
   that. A reminder is claimed only before 15 s, so the claim, the send (8 s at
   most) and `markSent` end by 27 s; a moment found not due (late, paused,
   done) needs only its claim, so it is still moved on until 25 s. A row left
   unclaimed stays due and is counted `skipped.budget`; the next run, 5
   minutes on, takes it. The run answers counts only: `{ success, due, sent,
   gone, failed, skipped: { reason: n } }`.
5. **Random moments match the app.** `backend/lib/push-schedule.js` carries a
   copy of `src/utils/checkin.js`'s seed rule (FNV-1a of `id|date`), its LCG,
   the stratified draw and the default window, and converts the local wall
   times to instants in the device's time zone the way `new Date(y, m, d, 0,
   min)` does (a time in a DST gap moves past it, an ambiguous one takes the
   earlier instant). `backend/scripts/check-push.mjs` asserts the two agree.
6. **The notification.** `public/sw-push.js` (imported into the Workbox
   worker) shows "Time for your evening check-in" (the name as typed, a
   capitalised first word lowered, the app's rule); the server can't know how
   many cards are left, so it never says. One per check-in (`tag`), and a new
   one replacing an old one still alerts (`renotify`). The badge is a white
   mark on transparent (`public/pwa-badge-96.png`). A press opens
   `/check-in/<id>`: with the app open, the page routes there itself (so an
   unsaved form still asks before it goes), else the worker opens a window.
7. **Off and sign-out.** Turning the switch off deletes that schedule; when it
   was the device's last one, the subscription goes too. Blocking
   notifications, or the server saying reminders are off, turns them off the
   same way (the endpoint the device last sent with is remembered, and a
   delete needs only Supabase). Signing out drops the browser's subscription
   (the reload waits for it), and the backend's logout deletes every
   subscription of the account (logout ends every session of the account
   already). A push service that answers 404 or 410 deletes its subscription.
   A deleted account's subscriptions and schedules go when the consumer purges
   the account (`sql/025`'s `trackerapp_purge_accounts`, which deletes them
   once `sql/024` is applied); until the consumer is deployed they stay, and
   the run skips them as `inactive` whenever the PDS answers that it no longer
   has the account.

## The row's states

| State | Switch | What it says |
|---|---|---|
| Not a timed check-in (`anytime`, `count`) | disabled | Only check-ins at set times or random moments can remind you. |
| `times` with no time on this device | disabled | Add a time on this device first. |
| Either of those as an unsaved edit of a check-in that reminds now | disabled | The same, then "Saving turns this check-in's reminder off." |
| No Push API | disabled | This browser can't show reminders. |
| iPhone or iPad, in a browser tab | disabled | Add the app to your home screen first, then turn this on there. |
| Backend has no VAPID keys or cron secret | disabled | Reminders aren't set up on this app's server yet. |
| Server unreachable or offline | disabled | You're offline / couldn't reach the server. |
| Permission blocked | disabled | Notifications are blocked for this site. Allow them in your browser's settings, then turn this on. |
| Off, permission not asked yet | on | Your browser will ask to allow notifications. |
| Off, or on | on | The privacy sentence (below). |
| Changed but not saved | on | Turns on when you save. |

The privacy sentence sits under the switch, worded to be true on or off:
"Reminders send this check-in's times and time zone to this app's server, not
to your public records." Whenever this device has the reminder on (whatever
the row shows while it checks, is offline or waits), or will on Save, the When
section's line drops "the times stay on this device", which would no longer be
true; so does the check-ins list's line while any check-in reminds this device
(`utils/reminders.js#deviceReminds`).

## Staying in step

- Saving the check-in on this device re-sends the schedule (only when it
  changed: the device remembers a fingerprint of what it last sent).
- Wherever the app is open (`hooks/useReminders.js#useAppReminders`, mounted in
  `app/AppRoot.jsx`): on sign-in, on coming online, on coming back to the app
  after 15 minutes, on a new time zone and on a permission change, it re-sends
  what changed (a new zone, a rename on another device) and, when the server
  lost the schedule (a logout elsewhere deleted it), puts it back.
- When the push service replaces the browser's subscription, the worker
  subscribes again (`pushsubscriptionchange`) and tells an open page, which
  sends the new one (and deletes the old one's rows); with no page open, the
  next open does it.
- A check-in deleted or paused on another device is caught by the server's
  read of the public check-ins record at send time.

## Verifying it

- `node backend/scripts/check-push.mjs`: the seed rule and draws agree with the
  app; moments, time zones, DST, the next moment, staleness, and input checks;
  the send run's skips (inactive and moved accounts among them), its reads
  under the host rules, and its clock against `vercel.json`'s 30 s.
- `node scripts/check-reminders.mjs`: the row's states and the schedule the
  device sends.
- The row's states in the preview harness: a dev build reads `?push=<state>`
  (`unsupported`, `ios`, `default`, `granted`, `denied`) to stand in for the
  browser and a configured server; without it the harness shows the real
  "not set up yet" state (its fake BFF has no VAPID key). A production build
  never takes this path (`import.meta.env.DEV` is false there).
  `node scripts/preview/shoot.mjs "/check-ins/evening?push=granted" --tag push-on`.

Setup (keys, env, cron, migration): `docs/SETUP.md` §8.
