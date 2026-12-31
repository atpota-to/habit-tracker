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
   (`next_due_at`), so a run reads only the rows that are due, claims each one
   (a version check, so overlapping runs never send twice), works out the next
   moment, and sends with `web-push` and the VAPID keys. Before sending it reads
   two public records from the user's PDS, best effort: the check-ins record
   (deleted, paused, renamed or re-scheduled elsewhere wins over the stored copy)
   and the occurrence record `<id>-<date>-<n>` (already finished: no reminder).
   A check-in the record doesn't list is never reminded about (its row goes
   after a day). A moment more than 30 minutes late is skipped, not sent. A
   re-send (a save, a sync) keeps a moment that is due but not yet sent, and
   bumps the row's claim, so a run that read the row before it can't send the
   old schedule's moment over the new one.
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
   one replacing an old one still alerts (`renotify`). The badge is the
   mark's sheet in white on transparent, the E cut out of it
   (`public/pwa-badge-96.png`, from `scripts/icons/render-icons.mjs`). A press opens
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
