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
4. **Send when due.** A Vercel cron calls `/api/push/send` every 5 minutes
   (`CRON_SECRET`). Each schedule row carries its next moment
   (`next_due_at`), so a run reads only the rows that are due, claims each one
   (a version check, so overlapping runs never send twice), works out the next
   moment, and sends with `web-push` and the VAPID keys. Before sending it reads
   two public records from the user's PDS, best effort: the check-ins record
   (deleted, paused, renamed or re-scheduled elsewhere wins over the stored copy)
   and the occurrence record `<id>-<date>-<n>` (already finished: no reminder).
   A moment more than 30 minutes late is skipped, not sent.
5. **Random moments match the app.** `backend/lib/push-schedule.js` carries a
   copy of `src/utils/checkin.js`'s seed rule (FNV-1a of `id|date`), its LCG,
   the stratified draw and the default window, and converts the local wall
   times to instants in the device's time zone the way `new Date(y, m, d, 0,
   min)` does (a time in a DST gap moves past it, an ambiguous one takes the
   earlier instant). `backend/scripts/check-push.mjs` asserts the two agree.
6. **The notification.** `public/sw-push.js` (imported into the Workbox
   worker) shows "Time for your evening check-in"; the server can't know how
   many cards are left, so it never says. A press opens `/check-in/<id>`,
   focusing an open window when there is one.
7. **Off and sign-out.** Turning the switch off deletes that schedule; when it
   was the device's last one, the subscription goes too. Signing out drops the
   browser's subscription, and the backend's logout deletes every subscription
   of the account (logout ends every session of the account already). A push
   service that answers 404 or 410 deletes its subscription.

## The row's states

| State | Switch | What it says |
|---|---|---|
| Not a timed check-in (`anytime`, `count`) | disabled | Only check-ins at set times or random moments can remind you. |
| `times` with no time on this device | disabled | Add a time on this device first. |
| No Push API | disabled | This browser can't show reminders. |
| iPhone or iPad, in a browser tab | disabled | On iPhone, add the app to your home screen first, then turn this on there. |
| Backend has no VAPID keys or cron secret | disabled | Reminders aren't set up on this app's server yet. |
| Server unreachable or offline | disabled | You're offline / couldn't reach the server. |
| Permission blocked | disabled | Notifications are blocked for this site. Allow them in your browser's settings, then turn this on. |
| Off, permission not asked yet | on | Your browser will ask to allow notifications. |
| Off, or on | on | The privacy sentence (below). |
| Changed but not saved | on | Turns on when you save. |

The privacy sentence sits under the switch: "Turning this on sends this
check-in's times and time zone to this app's server, not to your public
records." While reminders are on, the When section's line drops "the times stay
on this device", which would no longer be true.

## Staying in step

- Saving the check-in on this device re-sends the schedule (only when it
  changed: the device remembers a fingerprint of what it last sent).
- Opening the check-ins list or a setup page re-sends what changed (a new time
  zone, a rename on another device) and, when the server lost the schedule
  (a logout elsewhere deleted it), puts it back.
- A check-in deleted or paused on another device is caught by the server's
  read of the public check-ins record at send time.

## Verifying it

- `node backend/scripts/check-push.mjs`: the seed rule and draws agree with the
  app; moments, time zones, DST, the next moment, staleness, and input checks.
- `node scripts/check-reminders.mjs`: the row's states and the schedule the
  device sends.
- The row's states in the preview harness: a dev build reads `?push=<state>`
  (`unsupported`, `ios`, `default`, `granted`, `denied`) to stand in for the
  browser and a configured server; without it the harness shows the real
  "not set up yet" state (its fake BFF has no VAPID key). A production build
  never takes this path (`import.meta.env.DEV` is false there).
  `node scripts/preview/shoot.mjs "/check-ins/evening?push=granted" --tag push-on`.

Setup (keys, env, cron, migration): `docs/SETUP.md` §8.
