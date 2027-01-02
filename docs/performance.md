# Speed: what was measured, what was done, what is left

Written 2027-01-01, from a study of the web app, the backend, the index and the
iOS app, and brought up to each round of work since. Read it before starting speed
work: most of the list in "What is left" has been measured already, and several
ideas that look good were tried and shown not to be.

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

### The first round (P22.1 to P22.5)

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

### The second round (P22.8 to P22.12)

Each row compares the build before it with all of it together. The rows that
share a name with one above were measured with other delays, so read them
within a row.

| | Before | After |
|---|---|---|
| Opening the app again, 1 year, the session check answering in 0.65 s | 0.86 s | 0.34 s |
| The same on a phone | 1.48 s | 1.10 s |
| The same where the server never answers | 8.7 s | 0.8 s |
| Launch after a deploy that changed 41 files, 100 ms and 9 Mbps | 7.5 s | 4.0 s |
| The same at 150 ms and 1.6 Mbps | 11.4 s, and the old build | 8.2 s, the new one |
| A shared tracker opened by a stranger, slow 4G, phone | 5.2 s | 3.8 s |
| A shared challenge, its name, then complete, the same | 5.0 s, 6.2 s | 3.9 s, 5.2 s |
| Saving a book with 500 on the shelf | 0.97 s | 0.42 s |
| Adding a book with a large cover, slow 4G | 9.3 s | 1.3 s |
| Opening Books, 15 covers from Bluesky's hosts | 2.5 MB | 0.6 MB |
| Nine journal photos looked at again | 3.2 s, 1.4 MB | 1.6 s, nothing fetched |
| Requests at a launch with two trackers on one long source | 104 | 60 |
| A 440-person group's challenge board, on the server | 17 s | 6 s |

How:

1. **The app opens on the saved session** and asks the server about it beside
   the page (`hooks/useAuth.js#opensAhead`); nothing carrying the token is sent
   until it has answered (`oauthClient.settled()`). The check for a new build
   starts in `index.html`'s head.
2. **An update's files are asked for six at a time**, and the worker is one file,
   so the browser's look for a new one is one round trip where it was three
   (`public/sw-install.js`).
3. **Public pictures are kept on the device for 30 days** once shown, each
   checked against the hash its address names, so photos and covers open at once
   and offline (`public/sw-pictures.js`). Small faces and covers are Bluesky's
   small copies where it hosts the account (`utils/bskyPictures.js`), and new
   covers and profile pictures are kept at the size they are drawn.
4. **A book or film is on the shelf when the host has taken it**, and the library
   is read again behind it. A save counts only the days it changed.
5. **A connected tracker's source is read once for every tracker on it, and not at
   all when nothing in it changed** (`state/countedSources.js`), from the third
   launch on: the first two read it whole, to be sure of the mark.
6. **A launch reads only what each group wrote, and your own confirmation.** Its
   members are read by the screens that show them. A space is read from 28 places
   at once and at most 6 at any one host, so a host that hangs costs its own
   members alone.
7. **A public page's first reads begin from its address**, in a 1 KB script before
   the app's code is here (`app/earlyReads.js`), what the address allows at once
   is asked at once, and a person's host and profile are remembered for five
   minutes. `/s` is kept at the edge for a day.

Three faults of the library as it was before went with it: a save whose read
behind it failed took the book off the shelf, an edit could write over what the
other app had changed meanwhile, and a film's records could be half saved.

### The third round (P22.13 on)

Merged a part at a time. Production builds, phone size, a fake index and hosts
answering in 150 ms.

| | Before | After |
|---|---|---|
| Someone's profile, until its tiles are in | 0.61 s | 0.25 s |
| Home's friends, coming back to Home within two minutes | 0.55 s, 7 reads | with the page, 2 reads |
| Friends first opened | 0.69 s, 19 reads | 0.49 s, 11 reads |
| Someone else's tracker, 3,650 entries in their account | 6.0 s, and again for their next one | 1.6 s, then at once |
| Requests where the app opens on Groups | 54 | 44 |
| Deleting a tracker of 1,045 entries, a host answering in 0.2 s | 3 min 58 s, 1,046 requests | 2.7 s, 7 |
| A picture of 950 KB on its way up, phone | 1.27 MB, the page held 118 ms | 0.95 MB, not held |
| A box pressed in the import sheet, 300 files, phone | 240 ms | 120 ms |
| Opening a custom board of 12 charts, phone, the page's work | 0.52 s | 0.30 s |
| The first letter in the emoji sheet, phone | 120 to 184 ms | 40 to 112 ms |
| Show all on a shelf of 1,000 books, phone | 0.8 to 1.4 s | 0.1 to 0.2 s |
| Back to a book search's results | 1.5 s and a new search | 0.2 s, none |

1. **What a page shows of other people is read side by side, once.** Who blocked
   you is asked beside the rows and kept for two minutes (`utils/blockMemory.js`),
   and nobody the index names is drawn before it has answered. A profile shows each
   part as it lands. Someone else's entries are read in ranges, as your own are
   (`services/theirEntries.js`).
2. **What nothing else waits for goes together.** A deleted tracker's entries and an
   import's new days leave 200 to a request (`state/outboxBatch.js`), each record's
   turn between tabs taken first. Anything but a plain yes goes back to one at a time.
3. **A picture is sent as it is**, not as text a third longer.
4. **A list draws what is in reach, and a press redraws its own row**
   (`hooks/useSteps.js`; a board's charts worked out once, `hooks/useChartModels.js`).
   Back from a book's or a film's form has its search's results.

5. **A page open across a deployment keeps its screens.** A deployment carries the
   files of up to two days' builds (`scripts/keep-files.mjs`): they were 404s, 40 to
   45 on 2027-01-01, each "This page didn't load" or a sudden reload. And one file
   could go out under the name it had with other bytes in it, so a device kept the
   old one and asked for a stylesheet that was gone at every launch
   (`vite.config.js#namesHold`).
6. **The app's first file leaves out what no launch needs** (P22.18): Home's, a
   profile's and a tracker page's models, of which the shell used a few small
   functions (`utils/homeWords.js`, `profileTabs.js`, `whyMissing.js`); every word
   of the legal pages (`constants/legalFacts.js`); the run of a deletion, which now
   comes with the pages that draw it. 493 KB compressed became 447, its stylesheet
   the same bytes. It had been 354 after the second round: what is built since is in
   it, so look at it again now and then.

Found on the way and mended: a public challenge's board, the leaderboard, Discover,
Starting soon and the people you follow on Bluesky named people before it was known
who had blocked you, and went on naming them when that read failed.

### The iPhone app (P22.16)

Counted over the package's pretend server on Linux, not on a phone; the app itself
has still to be built with it.

| | Before | After |
|---|---|---|
| A launch's reads, 1, 3 and 5 years of entries, 60 ms an answer | 1.3, 3.7 and 6.1 s | 0.4, 0.8 and 1.7 s |
| The same with a private space | 1.5, 3.9 and 6.2 s; 130, 236 and 342 requests | 0.4, 0.8 and 1.7 s; 77, 128 and 178 |
| The session check slow to answer | the loading screen, 8 s at most | the app, on this phone's copy |
| Three trackers counting one source, pages of it | 63 | 21 |
| A change in Apple Health that starts the app, requests | 46, 90 and 134 (58, 102 and 146 with a private space) | 3 |
| Writing the phone's copy, 2.5 MB | 87 ms | 12 ms |

The app opens on the saved session while `/oauth/session` is asked beside it, and
nothing of the account leaves before the answer. Your own public records come straight
from your host, the long lists in ranges, once a launch. A group's members are read
only where they are shown.

## What is left, in order

"Gain" is what the second reader of each finding could reproduce with the work
above in place, not the first estimate. Effort: S a few hours, M a day or two,
L longer.

### Worth doing next

| What | Gain | Effort |
|---|---|---|
| **A stranger opening a shared link loads the whole app first.** A small app of their own was built and tried on 2027-01-02 and is not in: a second entry, the public screens over stand-ins for the store, the sign-in, spaces and groups, 138 KB. It gave what it should, but every change to a public screen then has a second place to keep, and a name missing there stopped the whole build, twice on the day it was written. To take it up again, let a build go out without it when it can't be made. | a first visit alone: on slow 4G a page's words in 2.5 s rather than 3.6, on fast 4G 1.0 rather than 1.3; 100 to 196 KB more fetched in all | M |

### Smaller, and cheap

| What | Gain | Effort |
|---|---|---|
| A check-in's record is read back before each of its writes | a third of a check-in's requests, nothing to see | S |
| Code in the first file that it doesn't need: unused primitives (10 KB) and the composer (5.5 KB). Both move styles out of the first stylesheet, and what comes first decides how a screen looks ("Looked at and left alone") | 15 KB less | M |
| iOS: a HealthKit wake for a tracker that is copied to the account still reads the whole account first | copying finishes in the background | M, and only with a proof that a run logged by hand is never copied twice |
| iOS: a deleted tracker and its entries are queued in two writes; one `enqueueBatch`, then requests of many (`outboxBatch.js`) | nothing left behind by an app closed between them | S, M |

### The database

None of this can be felt at today's size. Each needs SQL or a setting in
Supabase, so it is the owner's to approve.

- **The leaderboard** works out everyone's XP each time it is opened and would
  reach its 3 s limit near 10,000 people. A table filled by a job, with a row a
  deleted account can be taken out of (so not a materialized view).
- **The Following feed** reads the whole index when everyone you follow has been
  quiet: half a second near two million entries.
- **Indexes**: `entry_date`, `visibility`, `did` and a spare one on the progress
  table are never used; production has two that `sql/` doesn't (`did_page`,
  `feed_page`).
- **The challenge board's job** runs every five minutes with no challenge to
  rank, and the log of such jobs is never pruned. About 9 s of database time a
  day.
- **The reminder job** calls the server every five minutes with nobody
  subscribed. Under a cent a week. Leave it, or ask once an hour.

### Gaps this work leaves

- **A visitor's loading shape comes about a quarter of a second later on slow 4G**
  (3.5 to 3.7 s), since the page's own files and reads share the line with the
  app's first file; the page itself is there 1.2 s sooner. An entry of their own
  for visitors would mend it.
- **A browser opened cold asks for `sw.js` late**: full Chromium two and a half to
  three and a half seconds after it is told to, so a cold start can wait the
  check's four seconds out, and with slow files the old build is drawn first. It
  was so before, and worse.
- **A launch still waits for the look for a new build**, a round trip and a tenth
  of a second. Giving it up would mean drawing the old build first: a decision,
  not work.
- **A tap before the first read has landed** counts on from the figure this device
  holds, so it can write over what another device logged since. It was so before;
  the page is up sooner now, so there is a little longer to do it in.
- **A group's answer over 4.5 MB**, about 7,100 rows in one call, is more than
  Vercel sends. It was so before.
- **Two tabs, one record, a slow request**: a write already on its way in one tab
  could land after a newer one the other tab queued and sent. It was so before, and
  was mended after this work, on 2027-01-01: the drain holds a record's turn across
  tabs while it sends (`src/utils/tabTurn.js`, the Web Locks API; a frozen tab's
  turn is taken from it after 35 s; a request of many writes holds the turn of
  each). Of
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

- **Taking someone else's figures from the index before their host has answered.**
  It can have gaps, and a part of a history would be printed as the whole.
- **Sending together anything a private part follows, a form row's edit or an ordinary
  log.** Their order and their refusals decide where a private value ends up, so they
  go one at a time.
- **Leaving the import sheet's rows unstyled while out of sight**
  (`content-visibility`). Once a row is drawn only when it changes, a press costs the
  same, and going down 500 of them took twice the work.
- **The repo's revision as the sign that a connected source hasn't changed.**
  Every log moves it, so it would hardly ever have saved a read: the proofs for
  the source's own first and last key are asked for instead.
- **Keeping a picture without holding up a new build.** Chromium keeps the old
  worker until the answer it passes on has ended, so only cutting that answer
  short (after 2 s, with a build waiting) lets the new one in.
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
- **Marking `src/ui` as free of side effects.** 10 KB less, but 18 primitives' styles
  then load with the screens, and where a primitive's come after a screen's the screen's
  own look loses: You's row of badges went grey.
- **Two variable fonts in place of seven files.** 53 KB, and no time anyone
  would notice.

## After a deploy of this work, look at

- A push that changes only docs: Canceled in both Vercel projects.
- A changed environment variable now needs a Redeploy: a push may not build.
- `https://ethogram.app/assets/x-12345678.js`, a file that doesn't exist: 404.
- The build's log: "Files of earlier builds: n carried", 0 in the first build that
  has it and more after, and a file only the build before had still a 200.
- An `OPTIONS` to the backend: `Access-Control-Max-Age: 7200`.
- Signed in, the network panel: `listRecords` going to your own host.
- An iPhone with the app installed: launch, log offline, come back online.
- The iPhone app, signed in, on a slow network, launched twice (the first launch after
  the update still waits): the trackers are up before `/oauth/session` has answered,
  and nothing says offline.
- Signed in, with the network slowed: the page is up before `/oauth/session` has
  answered, and nothing else goes to the backend with the token until it has.
- `/sw.js`: one file of about 35 KB that imports nothing.
- `/s?title=x` asked twice: the second answer a `HIT`, and still one after five
  minutes.
- A tracker's address in a private window: the directory and `getRecord` asked
  before `/app.js` has come, and neither asked twice.
- An `EXPLAIN` of the All feed's query on the index: it should go by `feed_page`.
- The first real film saved (one `applyWrites` for its records), and a large
  group's page, for 429s and `partial`.

The first deploy still renames nearly every file, once. Take a bad deploy back
with a revert, not a force push.
