# Speed: what was measured, what was done, what is left

Written 2027-01-01, from a study of the web app, the backend, the index and the
iOS app. Read it before starting speed work: most of the list in "What is left"
has been measured already, and several ideas that look good were tried and
shown not to be.

Nothing here may cost a feature, a value somebody logged, offline use or a
private value's privacy. Where a faster way would have, it is listed under
"Looked at and left alone" with the reason.

## How it was measured

Production builds in headless Chromium against a fake backend and a fake host
that answer as the real ones do (cursors, pages of 100, one proxied call at a
time for an account, which is how production behaved), with made-up accounts of
0, 1, 3 and 5 years. A "phone" is the processor slowed four times. The delays
are production's own: a proxied call took 0.9 s at the median, a direct read of
a host 40 to 150 ms. So the figures below compare one build with another; they
are not what a stopwatch would say on your phone. **Nothing was tried in Safari,
on a real phone or with a real account.**

## What was done

| | Before | After |
|---|---|---|
| First launch after signing in, new account | 5.3 s | 0.9 s |
| First launch after signing in, 1 year of logs | 8.6 s | 1.3 s |
| First launch after signing in, 3 years | 15.1 s | 2.0 s |
| The same with a private space, 1 year / 3 years | 18.3 s / 31.4 s | 1.8 s / 2.3 s |
| Opening the app again, 1 year, phone | 1.19 s | 0.92 s |
| Opening the app again, 3 years, phone | 1.46 s | 1.23 s |
| A tap answered, 1 year, phone | 248 ms | 48 ms |
| A tap answered, 3 years, phone | 256 ms | 64 ms |
| Files fetched after a deploy that changed one screen | 130 | 3 |
| Launch after such a deploy, 100 ms and 9 Mbps | 10.7 s, and the old build | 3.5 s, the new one |
| Landing page on slow 4G, drawn | 4.2 s, 187 files | 3.6 s, 34 files |
| The app's first file, compressed | 381 KB | 354 KB |
| `/oauth/session` on a cold server | 410 ms | 156 ms |

How, in the order they matter:

1. **Your own public records are read straight from your host**, not through
   our server, side by side where the host's cursors allow it
   (`services/ownRepo.js`). The server is asked when a host gives anything but a
   plain answer.
2. **An account with a private space or a group is read once at a launch**, not
   twice, and a space in one listing rather than a dozen.
3. **The server no longer makes one person's requests queue** for a lock they
   needed only when a sign-in is being renewed (`backend/lib/refresh-lock.js`).
4. **The device's copy of the account is rows in IndexedDB**, only the changed
   ones written, in place of one value of up to 5 MB rewritten at every tap
   (`state/deviceCopy.js`). This one was also a fault: past about 5 MB the old
   copy silently stopped being saved, and a tap on the out-of-date screen it
   then painted could overwrite a day's figure.
5. **A deploy renames only the files it changed**, and a push that changes
   nothing in the web app or the backend is not built at all.
6. **A change that couldn't be sent is tried again by itself**, where it used to
   wait for the next log or the next launch.
7. **Figures and dates are put into words once**, history rows only when they
   are drawn, streaks and periods only when their records change, and the
   running clock redraws its own figure and not the page.

Found on the way and mended: Undo did nothing in the built app from 2026-10-20
to this work (plan, session log).

## What is left, in order

"Gain" is what the second reader of each finding could reproduce with the work
above in place, not the first estimate. Effort: S a few hours, M a day or two,
L longer.

### Worth doing next

| What | Gain | Effort |
|---|---|---|
| **The app opens before the session check answers.** Signed-in people look at the loading shape until `/oauth/session` replies, though their data is on the device. Draw at once, check beside it. Care: the terms step, changed grants, and what an ended session shows over a drawn page. | 0.65 s off every launch, up to 4 s on a connection that hangs | M |
| **The iOS app's launch: the same, and direct reads.** It waits up to 8 s for the same check, reads everything through the server, and reads twice with a space. Its drain doesn't try again by itself either. | 0.3 to 0.6 s usually, 8 s at worst; entries 2 to 15 s sooner | M each |
| **Saving a book or film waits for the whole library to be read again**, and the saved book vanishes from the shelf if that read fails. Show what was written, then read. | a fault first; a few hundred ms now that the library is read straight from the host | S |
| **A book's cover is fetched, and sent, at full size after Add is pressed.** Ask for a sized one. | 9.3 s to 1.3 s on slow 4G for a large cover, 1 to 1.5 s for a usual one | S |
| **Shelf covers and journal photos are downloaded whole at each launch.** Small covers from Bluesky's picture host, the rest kept by the service worker. | up to 3 MB each time Books opens, up to 950 KB a photo | S, then M |
| **A connected tracker reads its whole source again on every launch.** One read for every tracker on a collection, and none when nothing in the repo has changed. | up to 40 background calls a launch for each | M |
| **The service worker fetches an update's files one at a time.** Six at a time, for updates only, failing whole on any bad answer. | 1.7 s off at 50 ms, 2.5 s at 100 ms, after an ordinary merge | M |
| **Groups: a launch reads every member of every group.** Read only the group's own records until its page opens; then up to 32 readers at a time rather than 8. | about 2,600 requests to 150 for someone in five groups; a 440-person group's page 10 s to 3 or 4 s | M |
| **A stranger opening a shared link loads the whole app first.** Start the page's reads from the address at once, then give visitors an entry of their own. | on slow 4G a tracker in 2.3 s rather than 5.4 s, 1 s of it from the first step | M, then L |

### Smaller, and cheap

| What | Gain | Effort |
|---|---|---|
| A feed page: block list once rather than each time and beside the rows, and no levels, which nothing draws | 150 to 300 ms a page, two requests fewer | S |
| Home reads a whole feed page each time it opens, for a strip of names: keep the last one | 8 requests a visit, and the strip stops blinking | S |
| Someone else's tracker with metrics reads their whole history in series: take it from the index | 4 to 6 s of waiting tiles to one read | M |
| A profile's tiles wait for its slowest read | 700 to 350 ms | M |
| Remember a person's host and profile for a few minutes | 100 to 150 ms a page about someone | S |
| Challenge and check-in pages read in series what the address allows at once | 0.8 s on a shared link on slow 4G | S |
| Ticking a box in the import sheet redraws every workout in it | 1 s to 0.25 s a tap with 500 files, little at 50 | S |
| A custom board works each chart out five times on a phone | 0.6 s to 0.27 s to open one of 12 charts | S |
| The emoji sheet redraws 400 cells for each letter | a letter in 40 ms rather than 96 | S |
| A check-in's record is read back before each of its writes | a third of a check-in's requests, nothing to see | S |
| Profile pictures are sent at up to 2,048 px | 700 KB or more to about 100 KB each time one is drawn | S |
| Code in the first file that it doesn't need: legal words, unused primitives, the deletion service, the composer | 68 KB less, about 0.3 s on slow 4G | M |
| Deleting a tracker with years of logs sends one request an entry: 200 at a time | 1,000 entries in seconds, not 3.4 minutes, in the background | M |
| Bluesky faces asked for at 1,000 px to draw 32 | 8 KB a face | S |
| iOS: the copy's writer spends most of its time on quoting | 228 to 54 ms of work a log at 5 years | S |
| iOS: a HealthKit wake reads the whole account first and can run out of time | copying finishes in the background | M |
| Photos are sent as text, a third bigger than they are | 0.5 s a photo on a slow line | S |

### Faults found on the way, not speed

- A challenge with more than 200 people shows 200 of them in no order, so a
  leader can be missing (`challengeService.js`, the same on iOS). Order by score.
- The daily email digest starts from the same account every day, so past a few
  hundred the last ones would never be reached
  (`backend/lib/email-runs.js`). Start with whoever has waited longest. Nobody
  is mailed yet.

### The database

None of this can be felt at today's size. Each needs SQL or a setting in
Supabase, so it is the owner's to approve.

- **The leaderboard** works out everyone's XP each time it is opened and would
  reach its 3 s limit near 10,000 people. A table filled by a job, with a row a
  deleted account can be taken out of (so not a materialized view).
- **The Following feed** reads the whole index when everyone you follow has been
  quiet: half a second near two million entries.
- **The All feed's** filter for imported days misses the index made for it. A
  change to the query, no SQL: `backfill` equal to false, and a second order by
  `uri`.
- **Indexes**: `entry_date`, `visibility`, `did` and a spare one on the progress
  table are never used; production has two that `sql/` doesn't (`did_page`,
  `feed_page`).
- **The challenge board's job** runs every five minutes with no challenge to
  rank, and the log of such jobs is never pruned. About 9 s of database time a
  day.
- **The reminder job** calls the server every five minutes with nobody
  subscribed. Under a cent a week. Leave it, or ask once an hour.

### Gaps this work leaves

- **Two tabs, one record, a slow request**: a write already on its way in one tab
  could land after a newer one the other tab queued and sent. It was so before, and
  was mended after this work, on 2027-01-01: the drain holds a record's turn across
  tabs while it sends (`src/utils/tabTurn.js`, the Web Locks API; a frozen tab's
  turn is taken from it after 35 s). Of
  1,600 made-up stories run through the store, 1,200 of them with two tabs, slow
  and lost requests, and pages closed part way, 40 ended wrong before this work
  and 3 after it, all three this way; none of the 400 with one tab.
- **A host that takes over 6 s to renew a sign-in** can be sent one renewal twice
  and end it. It was so before, and far likelier: a wait of 20 s, or an answer of
  503, would close it.
- **Where the browser's IndexedDB never answers**, the app says it is loading, or
  offline, rather than painting: the device's copy is kept there now.
- **If the app is taken back to a build from before this work**, that build opened
  offline has nothing to paint until it has been online once (what is queued is
  kept and sent), and the build that follows it must take another `DB_NAME` in
  `src/state/deviceCopy.js` and delete `tracker-snapshot-v1`, whose rows the older
  build neither keeps up nor clears at a sign-out.
- **A delete the host refuses** leaves the entry off the page, with no word, until
  the next load. It was so before, and nothing is lost.

## Looked at and left alone

- **Skipping the read when the account hasn't changed.** The mark a host gives
  for that moves with every Bluesky like and post, so it rarely helps, and it
  lets the device and the host disagree quietly. An unchanged read now redraws
  and saves nothing, which was most of the cost.
- **The check-in's own small read at launch.** It would have toasted goals
  reached days ago. With the faster load it is no longer worth its risk.
- **Dropping the protocol library from the server's proxy.** 70 to 110 ms off a
  cold start here, and as first written it lost a log when a host answered with
  nothing.
- **Keeping files under `/assets/` for a year.** Vercel sends the same header
  with a 404, and a device that kept one couldn't install a build that has the
  file. Ten minutes gives most of the gain.
- **Fewer, bigger files.** With unchanged files no longer renamed, it makes
  updates larger.
- **Two variable fonts in place of seven files.** 53 KB, and no time anyone
  would notice.

## After a deploy of this work, look at

- A push that changes only docs: Canceled in both Vercel projects.
- A changed environment variable now needs a Redeploy: a push may not build.
- `https://ethogram.app/assets/x-12345678.js`, a file that doesn't exist: 404.
- An `OPTIONS` to the backend: `Access-Control-Max-Age: 7200`.
- Signed in, the network panel: `listRecords` going to your own host.
- An iPhone with the app installed: launch, log offline, come back online.

The first deploy still renames nearly every file, once. Take a bad deploy back
with a revert, not a force push.
