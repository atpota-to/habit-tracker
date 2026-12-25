# Web faults

Faults in the web app, its backend and its harness that turned up while the
iOS app was specified and built (18 to 25 December 2026). Nothing here was
changed on the web: each is the owner's to fix, or to leave. A fix that
changes what a spec in `docs/ios/port/` quotes should be carried into that
spec.

Line numbers hold at `d56a583`, the last change to `src/` on the branch the
iOS app was built from. Every entry was checked against the code on 25
December 2026, and says how:

- **run**: run in Node 22 with the input given.
- **read**: followed through the code; the input is the one that reaches it.
- **seen**: seen in the harness's pictures while building, not run again.

"iOS" says what the iOS app does. "The same" means it was ported as it is,
because two apps that disagree about one repo would write over each other,
or because the spec says so. Fix those in both.

## 1. Can lose, change or show something it shouldn't

1. **A busy connected collection loses counted days.**
   `src/state/trackerStore.js` L1091 (`if (!history || !capped)`), over
   `src/services/connectionService.js` L15. A plain sync reads at most 40
   pages, 4,000 records, and deletes each counted day it didn't see; its
   comment says a forward read is never cut short. Input: a tracker connected
   on 1 September to a collection that gains 100 records a day, synced on 18
   October. The days from 1 to 8 September are deleted from the repo. Read
   (run against the store when the port was built). iOS: the same. Fix both:
   let a capped forward read only add, or prune from the oldest day it read.
2. **Disconnecting during a history import connects the tracker again.**
   `trackerStore.js` L1154: `backfillConnectedTracker` writes
   `connection: { ...(current connection || the one it was given) }` when the
   import lands. Input: press Bring in past history, then Disconnect before it
   finishes. Read. iOS: the same.
3. **A post can tell that a private column's goal was met.**
   `trackerStore.js` L2442 to L2458: `maybeAutoShare` on `trigger: 'goal'`
   never asks `fieldPrivacy.js#goalOnBroadcast`. Input: a form whose goal
   counts from its start on a private column, sharing on its goal (a pasted
   spec's `share: on goal`, or another app's record; the Sharing section
   offers a form cadence only). It posts "Hit my goal on Ride.", with no
   figure. Read. iOS: posts nothing (02 §2.12).
4. **An auto-share made with no connection is lost and nothing says so.**
   `trackerStore.js` L2452 to L2488: the milestone is marked, the post fails,
   the `catch` is silent. Input: reach a goal offline with sharing on. Read.
   iOS: the same.
5. **A change made online is lost when the browser can't store it.**
   `trackerStore.js` L1915 to L1922, L2113 to L2120, L2129 to L2136: a failed
   IndexedDB write toasts "Couldn’t queue an offline change." and returns, so
   the change is on screen, never sent, and gone at the next load. Input: log
   something with the browser's storage full. Read. iOS: goes on in memory and
   sends it (02 §3.5).
6. **A counter in a private space can start again from 0.**
   `trackerStore.js` L833 and L924: after three loads in a row that couldn't
   read a space's entries, the space is taken as it read, with none. Input: a
   counter at 5 in the private space, three loads whose entry read fails, one
   tap: 1 is written over 5. Read. iOS: keeps the entries while their tracker
   is there (02 §2.8).
7. **A running clock is thrown away when its tracker wasn't read.**
   `trackerStore.js` L3026: `doStopClock` deletes the public timer when the
   store is ready and the tracker isn't in it, and a tracker is missing too
   when its collection's read failed. The drain also sends a waiting put or
   delete of the timer whatever the host has now, so a tab that was offline
   ends or replaces a clock another device started. Read. iOS: lets go of it
   only when the last load read the tracker's collection, and reads the timer
   before it writes it (02 §2.8, §4.4).
8. **Two devices answering one check-in at the same moment lose one answer**
   from its occurrence record (the entries are safe).
   `src/utils/checkinFlowMerge.js` merges against the record it read, and the
   put carries no `swapRecord`. Read. iOS: the same (question I-122).
9. **A check-in's record keeps at most 64 of its entries**, where the lexicon
   takes 128 (64 is its most for `answered` and `skipped`).
   `checkinFlowMerge.js` L13 and L36. Input: 40 entries logged here and 40
   others on another device: 64 are kept and the last 16 go. Run. iOS: 128
   (I-41).
10. **Signing out leaves challenge notes and the challenges read** in local
    storage: `src/hooks/useChallengeNotes.js` L44 (`tracker-challenge-notes-`)
    and `useChallengeRecord.js` L29 (`tracker-challenges-read-`) are removed
    by nothing. Read. iOS: both go with the account.
11. **A small photo goes up with where it was taken.**
    `src/utils/images.js` L16: a file of 950,000 bytes or less that isn't
    HEIC is uploaded as it is, location and all, to a public blob. Input: a
    900 KB JPEG from a phone. Read. iOS: draws every picture again (C-56).
12. **A page in place of an answer reads as an answer.**
    `oauth-client-backend.js`. L470 and L658: a 200, 403 or 404 page of HTML
    where `/oauth/session` should be signs the person out and drops the token.
    L853: a 200 page where a proxied call should be gives `undefined`, so a
    list reads as empty and `src/services/trackerService.js` L214 reads a
    singleton as `{}`, which the next save writes back over everything in it.
    `trackerService.js` L203 takes any 404, a page's too, as "no such record".
    `src/services/reportService.js` L88 tells someone a report was sent.
    Input: a hotel's or an office's sign-in page answering for the backend.
    Read. iOS: all of these are failures.
13. **A host's 200 that isn't JSON empties a space.**
    `backend/lib/spaces.js` L118: `readXrpcResponse` returns `{}`. Read. iOS:
    fails the read.
14. **A private value can be left behind when the clock is set back.**
    `trackerStore.js` L1855: `_lastSince` starts at 0 on every page load, so a
    form row edited after a reload with the device's clock set back is stamped
    before the write already waiting, and a refusal of the newer one drops the
    older's private part with it. Read. iOS: a stamp is later than every stamp
    it finds waiting.
15. **A write sent while a load is out can be undone on screen.**
    `trackerStore.js` L214 (`initTrackers` never journals the queue an earlier
    page left) and L296 (`resetTrackers` clears the pass that is out, so
    signing in again as the same account starts a second beside it). Input: a
    reload with an entry waiting, a first pass that gets a 503, and a load
    that begins before the next pass sends it: the entry is gone from the
    screen and the snapshot, and the next +1 counts from the old value. Read.
    iOS: both guarded (02 §2.6, §3.7).
16. **Importing a Bluesky profile can write it to another account.**
    `trackerStore.js` L5912: `importBskyProfile` has no guard on the account
    after its read. Input: press Import, sign out and in as someone else
    before Bluesky answers. Read. iOS: writes nothing.
17. **Logging a number again drops the day's note.** `trackerStore.js` L2626
    (`logNumber`) and L2764 (`stepCounter`) write a new record without the
    stored one's note. Input: log 3 with a note, then tap +1. Read. iOS: the
    same.
18. **A file chosen while the files are read again is lost from the list.**
    `src/hooks/useWorkoutImport.js` (`read`): the routes setting changes while
    files are out, more files are chosen, and the later, larger read replaces
    the list and sets the count to 0. Another change of the setting brings the
    file back. Read. iOS: keeps it.
19. **Settings' Save unlinks a step linked meanwhile.**
    `src/utils/trackerForm.js` L1958 with L2228: every step carries a
    `trackerUri` key from when the page opened. Input: open a project's
    settings, link its first step on another device, Save a new name: the step
    is unlinked and not done. Run. iOS: the same.
20. **A quick pick can be saved ten times too large.** `trackerForm.js` L2073
    (`settingsPatch`): with Decimal places changed but not saved, a first
    entry arriving from another device locks the precision; Save keeps the
    stored scale but writes the quick picks at the unsaved one. Input: whole
    km, set to one place, a pick of 5: 50 is stored, read as 50 km. Run. iOS:
    the same.
21. **Midnight wipes a half-filled log sheet.**
    `src/screens/log/LogSheet.jsx` L327 to L359: the sheet starts again when
    its day changes, and Today's day changes at midnight. Input: open + Log at
    23:59, type, wait. Read. iOS: keeps what is typed, on its day (11 §8.2).
22. **An area's Undo can be refused.** `trackerStore.js` (`writeArea`) with
    `src/hooks/useArea.js`: before the personal space's parts have been read
    this session, taking out an area's only private tracker deletes the part
    this device holds, so Undo says "Resting pulse wasn’t saved in the area:
    it’s kept in your private space, which hasn’t loaded yet.". Read. iOS: the
    same.

## 2. Hangs, or takes very long

1. **A streak over Samoa's missing day never ends.**
   `src/utils/metrics.js` L78 with L131: stepping back a day from 31 December
   2011 in Pacific/Apia lands on the 31st again, and the loop goes on while
   the day is kept. Input: that time zone and a yes or no tracker done on 28,
   29 and 31 December 2011. Run: still going after 8 s; Europe/London answers
   at once. iOS: steps over it.
2. **A cursor that repeats is followed for ever.**
   `src/services/trackerService.js` L112, L141, L156, L399 and L428,
   `spaceService.js` L115, L249 and L307 (`while (cursor)`), and
   `friendsService.js` L32 when a page names nobody with a DID. Input: a host
   answering the same `cursor` twice. Read (`loadBskyFollows` hung a
   comparison run). iOS: fails the read.
3. **An import can take a minute.** `src/utils/route.js` L246 (`simplify`) is
   quadratic on a line that zigzags: 5,000 points 0.3 s, 10,000 1.1 s, 20,000
   5.1 s. L464 (`clearOfEnds`) is on points that all carry one time: 4,000
   points 0.04 s, 8,000 0.3 s, 16,000 2.5 s. Run. iOS: linear.
4. **`src/utils/engagement.js` L140** (`likeCountWithLocal`) looks through all
   your likes for each card, so a long feed costs cards times likes. Read.

## 3. Says or shows something wrong

1. **A thousand reads as one where "." groups.** `src/utils/readings.js` L42,
   `goalText.js` L75, `kept.js` L149, `homeModel.js` L847 and
   `friendsProfile.js` L350 and L355 strip what follows a "." from text that
   `toLocaleString` grouped. Input: `de_DE` and 1,000 at whole numbers: "1",
   and "goal 1 in all". Run. iOS: strips decimals only (I-28).
2. **A connected tracker says it was logged at 12:00 UTC.**
   `src/utils/homeModel.js` L668 (`soFarToday`) prints the clock of an
   automatic entry's `createdAt`, which `trackerStore.js` L1122 writes as noon
   UTC. Input: 3 plays counted, read at 09:00 in London in June: "3 songs ·
   13:00". Run. iOS: no time for an automatic figure.
3. **A challenge you can't be scored on yet reads "You 0"** on Home's rail.
   `src/screens/home/HomeChallenge.jsx` L95: `Number(null)` is 0. Input: a
   goal on a private column whose parts haven't been read. Read. iOS: no "You"
   line.
4. **A member nobody has read yet reads "0"** on a challenge's page, and on a
   lowest-wins board empties everyone's bar. `src/screens/challenge/Challenge.jsx`
   L181 (`boardRows`). The group's page leaves the figure blank but has the
   same empty bars (`src/utils/spacesView.js` L346). Read. iOS: the same on
   each.
5. **"Undefined session".** `src/utils/trackerMetrics.js` L1112. Input: a time
   tracker's metric `{ basis: 'field', aggregation: 'max' }`, which only
   another client writes. Run. iOS: "Session".
6. **A metric's week reads eight days** after the clocks go forward.
   `src/utils/dataset.js` L688 takes 7 × 24 hours off a Monday's midnight.
   Input: Europe/London, one row a day, the week of 30 March 2026: the week
   before counts 8. Run. iOS: the same.
7. **"next undefined".** `src/utils/boardTiles.js` L165. Input: a project whose
   next step has no title: a screen reader hears "Shed, 1 of 2 steps done, next
   undefined". Run. iOS: "next a step".
8. **"Starts in NaN days".** `src/utils/groups.js` L137. Input: a challenge
   whose `startDate` is `2026-13-45`. Run. iOS: "Starts soon".
9. **"Behind the pace for ."** `src/utils/projectSteps.js` L138. Input: a
   project whose finish date can't be read. Run. iOS: nothing.
10. **"No trackers yet"** when every tracker is archived and a search matches
    none. `src/screens/trackers/Trackers.jsx` L250 gives the empty list the
    archived ones left after the search. Read. iOS: "No trackers match".
11. **The toast after adding people names the first one picked**, even when
    that one was refused. `src/screens/groups/GroupPage.jsx` L330. Input: pick
    two, the first refused: "Mira is in the group now.". Read. iOS: names one
    who was added.
12. **Deleting a group leaves Groups twice in the history**, so Back goes to
    the same page. `GroupPage.jsx` L529 replaces the page with the one it was
    opened from. Read. iOS: goes back once.
13. **"Saved the session" when it wasn't.** `LogSheet.jsx` L518 to L520 never
    reads `editTimeEntry`'s answer. Read. iOS: says it only when it was.
14. **A stale result in a match's sheet.**
    `src/screens/tracker/game/MatchSheet.jsx` L45 to L51 seeds the result once
    per match. Input: open a match, correct a round so the winner changes:
    the old result stays picked and Save changes would write it. Read. iOS:
    follows the stored result until you change it.
15. **A removed step's Undo can put it somewhere else.**
    `src/hooks/useProjectSteps.js` L60 to L80 puts it back at its index in the
    stored array, not where it was drawn. Input: a project whose steps' `order`
    differs from their place in the array. Read. iOS: where it was drawn.
16. **Films is never singular: "1 films".** `src/utils/connection.js` L60 to
    L66: Popfeed's `many` is `entries`. A free unit isn't singular in the pace
    or the totals either ("1 books to go", "Total 1 books"). Run. iOS: the
    same.
17. **All's cards can stay under Following.** `src/hooks/useFeed.js` L103 to
    L105 keeps the cards shown when a read fails, whichever tab they came
    from. Input: switch from All to Following with the read failing. Read.
    iOS: shows neither.
18. **One failed read shuts likes and replies until a reload.**
    `src/services/feedService.js` L80 to L90 takes a count that failed as 0,
    "doesn't follow", and `src/hooks/useFriendsFeed.js` L73 to L77 keeps it.
    Input: a tracker open to people its owner follows, and an AppView that
    answers that one count with an error. Read. iOS: never kept.
19. **Someone you blocked can stay on Home.** `src/hooks/useHomeFriends.js`
    shows the last feed read as it was, where Friends filters it by your own
    blocks. Input: block someone offline. Read. iOS: filtered.
20. **Someone you blocked reads "This tracker isn’t available"**, with no
    Unblock, until your own blocks are read:
    `src/screens/tracker/RemoteTracker.jsx` L156 and L157. Read. iOS: the
    same.
21. **`src/screens/settings/Blocked.jsx` L67** unblocks through the store
    alone, not `useChallengeBlocks.js#unblockAccount`, so the AppView's row of
    the block still counts for the session. Read. iOS: forgets it.
22. **Offline, a handle reads as one that doesn't exist.**
    `src/hooks/usePeopleActor.js` takes any failed lookup as missing;
    `src/services/identityService.js` L121 takes a 408 or a 429 as "no such
    account". Read. iOS: the first is a failure; the second is the same (03
    §5.13).
23. **An off-your-profile column can show in the feeds** when the AppView's
    tracker read fails: `feedService.js` L316 then has no schema to filter by
    (a private value is never there to show). Read. iOS: leaves the values
    out.
24. **"Let … save to Bookhive" keeps showing** when access was already given.
    `src/hooks/useWriteAccess.js` L45 doesn't read the session again. Read.
    iOS: reads it, and Save comes back.
25. **An archived tracker that counts another app's records goes on being
    counted** after every load. `trackerStore.js` L1140
    (`syncAllConnections`). Read. iOS: the same.
26. **An Undo can leave a list out of order** until the next write or load.
    `trackerStore.js` L3842 sorts by when each entry was made, not its day.
    Input: a journal with back-dated entries, delete one, Undo. Read. iOS: the
    same.
27. **A group named later never shows its name** on a device that saw it
    without one. `src/state/spaceStore.js` L312 to L320 stores `null`, and
    anything but `undefined` counts as known. Read. iOS: asks again.
28. **A check of the host's spaces that answers after signing out** still
    writes "supported" for the next person on the device:
    `src/services/spaceService.js` (`probeSupport`, `cacheSupport`). Read. iOS:
    dropped.
29. **A swim's pace target reads "Pace per m"** where its figures are per
    100 m. `src/screens/tracker/settings/MetricsEditor.jsx` L114 prints
    `per` ("m") and leaves out `count` (100). Run (the model's half). iOS:
    "Pace per 100 m".
30. **A rating column's From and To stay open** when its type is locked.
    `src/screens/tracker/settings/FieldsEditor.jsx` L286 and L290. Read. iOS:
    the same.
31. **The badge on someone's profile** is drawn from `leveling.js`'s emoji and
    "First Steps", where You draws `youSettings.js#badgeLook`'s line glyph and
    "First steps". `src/screens/profile/Profile.jsx` L716. Run. iOS: one look.
32. **`/s?to=//` answers 500.** `api/share.js` L91: `new URL('//', origin)`
    throws. Also `///` and `//a b/x`. Run. iOS makes no such link.
33. **A challenge's `0.5` for a count is stored as 0**, a target of nothing.
    `src/utils/challengeEdit.js` L108. Run. iOS: the same (I-64).
34. **A formula typed in a note is a formula in the CSV**, and a lone carriage
    return isn't quoted. `src/utils/exportData.js` L32. Input: a note of
    `=1+1`, opened in a spreadsheet. Run. iOS: the same.
35. **An edit whose record is gone, or not read yet,** is titled "Add a book"
    or "Log a film". `src/screens/library/BookSheet.jsx` L143 and
    `FilmSheet.jsx` L143. Read. iOS: the same.

Layout, each small:

- `src/screens/home/Home.module.css` L133: `.todayCard`'s `padding-top: 10px`
  loses to `.card[data-pad='list']`. Read.
- `src/screens/tracker/Tracker.module.css` L345: `.compact .sectionTitle`
  never matches, since `ui/Section` has class names of its own, so the
  inspector's section titles are the page's. Read.
- `src/ui/charts/HBar.jsx` L52: parts grow by their value, so values that add
  up to less than 1 fill only that share of the bar. Reasoned from the
  flexbox rule, not seen.
- `src/ui/base.css` L54 to L61 gives every heading the display face, so "How
  it will look" and the rail's challenge name drift from DD4 and DD1, which
  draw them in the text face. Read.
- The chart sheet breaks "Calendar" in two on a 402-point phone
  (`Segmented.module.css` L87 halves its padding only under 360). Seen.
- The check-in's note sheet draws its privacy line flush against the button;
  a long name runs out of its box in the answered strip and Home's hero
  chips, and an unbreakable word over an "Ask about" row; a feed card's chips
  clip the tail of a "g" on a phone; an area's loading shape on a desktop is
  680 wide in the middle where its page is 760 from the left. Seen.

## 4. Only with a record the app never makes

- `src/utils/analytics.js` L25 (`dailyItemCounts`) throws on a `date` that
  isn't text, and takes the level, a journal's goal and any step linked to it
  with it. Input: `[{ date: '2026-01-02' }, { date: 20260101 }]`. Run. iOS:
  leaves the entry out.
- `src/utils/dataset.js` L643 (`fieldScalesOf`) throws on a `null` column, and
  `readings.js` L232 (`entryText`) on a `null` field. Run.
- `src/utils/game.js` L50 and L70: a game scored by `count` with no key reads
  "Unfinished" and has no best, while its scorecard totals it. Run. iOS: the
  same.
- `trackerForm.js` L507 (`setPrecision`) rescales a goal that counts entries:
  20 becomes 200. Run. iOS: the same.
- `dataset.js` L409 (`draftToFields`): `Infinity` or `1e400` typed in a number
  column is written as `value: null`. Run. iOS: the same.
- A rating stored outside the tracker's range toasts "Logged Log for Mood"
  (`LogSheet.jsx` L485 over `logLabel`). Read.
- `src/state/shareStore.js` L16: a stored `null` makes the auto-share path
  throw. Read.
- `trackerStore.js` L5602: `reorderCheckinTrackers` throws when a stored
  check-in's `trackers` isn't a list. Read.
- `src/utils/permalinks.js` L47: a public permalink with `%2F` in a part makes
  an address with a slash in it. Read; what the page then draws wasn't
  followed. iOS: not found.
- `src/utils/checkin.js` L259 reads a random window's `start` before `from`,
  `checkinSetup.js` L121 and `src/state/checkinDevice.js` L188 the other way
  round. Nothing writes both. Read.
- Nothing read from a stranger's repo is capped in length, depth or number,
  nor an `allowlist`'s profiles: 10,000 names ask Bluesky 400 times. Read.
  iOS: capped (C-240).
- `src/utils/goalText.js` L258 and L265 (`goalWords`) over
  `src/utils/trackerSettings.js` L130 (`goalMeasure`): a reach goal with
  `basis: 'count'` on a measured number tracker prints its count in the
  reader's distance unit, "Reach 20 km" ("Reach 20 mi" in imperial). The goal
  form never writes a basis on a number tracker (`goalForm.js` L221). iOS: the
  same (04 §2.10.5, `GoalTextTests`).
- `src/utils/goals.js` L161 (`PERIOD_LABEL`), `goalText.js` L173 to L195, L212
  and L271 to L279 (the word tables of `goalClause`, `specLine` and
  `goalWords`) and `goalForm.js` L618 (`goalFormPace`'s `PER_DAY`) look a
  record's key up in a plain object: a streak whose `cadence.frequency` is
  `toString` reads "5 function toString() { [native code] } streak", and a sum
  over a `period` of `toString` gives `goalFormPace` '' where any other
  unknown period gives "That is 20 a day.". #175 fixed the same fault in
  `routeParse.js` and `workoutImport.js`. iOS: reads own keys (C-179).
- `src/utils/goalPace.js` L759: `paceRows` upper-cases `whenText` with no
  guard, so a met plan whose `reachedOn` is `'junk'` throws on the page's Pace
  section. L47 and L52: `daysFrom` and `addDays` on an unreadable day print
  "Behind the pace, 250 km in NaN months gets you there.". iOS: says nothing
  (C-237). `src/utils/shareLog.js` L106 prints "since " for an impossible
  `startDate`; iOS keeps it.
- `trackerForm.js` L187 to L191 (`kindOf`) over `library.js` L126 to L146
  (`libraryOfConnection`, `libraryOf`): a From another app connection built by
  hand that counts `buzz.bookhive.book` with the finished condition, or
  `social.popfeed.feed.log` with `creativeWorkType` `movie`, becomes a Books or
  Films tracker with no flag: New tracker's details step turns into the
  library's (`Steps.jsx` L152), a draft in a private space is refused (L798),
  and settings draw `LibrarySection`, which offers no Disconnect
  (`TrackerSettings.jsx` L239 to L241). check-library L62 asserts the rule; no
  bench covers the flip. iOS: the same (14 §11 item 3, 12 §12.4).
- `library.js` L633 to L638: `reviewFor` runs one find with an OR, not "by the
  log's `reviewUri`, else a review that names the log" as its comment says, so
  with two reviews naming one log a save repoints the log and orphans the
  other.
- `BookSheet.jsx` L47 to L50: `onShelfWords` throws on a status that isn't a
  string, and a bare `reading` (no `#`) reads "On your shelf".

## 5. The clock in the benches

- `src/utils/goalText.js` L54 and L281 to L282: `goalSpan` takes a `now`, but
  its callers pass none (`goalText.js` L190, `trackerForm.js` L1502), and
  `goalWords` takes none and calls `dayText` without one, so the goal's words
  read the real clock. **Benches fail from 1 January 2027**: check-goal-pace
  L383, L385, L386 (`goalSpan`) and check-tracker-models L866 (`goalWords`).
  Run with the clock at 2 January 2027: 3 of 405 fail, and 1 of 1631.
  iOS: passes the clock (04, 05).
- `src/screens/tracker/TrackerBody.jsx` L183: Start again calls
  `startAgainGoal(tracker, new Date())` and its toast's `goalRowWords` reads
  the default clock, not the page's `now`; `trackerStore.js` L4240 restarts a
  copy at `new Date()` too. iOS: the page's or the store's clock (12 §7.14).
- `boardTiles.js`: a tile's linked limit goal reads the real clock, not the
  `now` it is given. Read.

## 6. Goals, books and films: words and seams

- `src/utils/spec.js` L406: `parseSpec` writes a `by` date with `dateToIso`
  (local midnight), not `dayStamp`; `dates.js` L114 to L115 still call that the
  goal's form; check-goal-pace's `iso()` fixtures are local midnights too, so
  they test the fallback.
- `src/utils/goalText.js` L110 (`goalLine`) writes `overall` but never
  `current`, `countFrom`, `startDate` or `checkpoints`, so a spec text round
  trip turns a total over a period (`scope: 'current'`, what the goal form
  writes) into one counting every entry, and a goal counting from its start
  into one counting everything; `spec.js` L40's grammar lists only `[overall]`
  (its parser reads `current`, L435 to L437), and its header (L24) names
  neither as lossy. No web screen parses spec text. Owner question I-109 (05
  §2.8.4).
- `src/utils/trackerForm.js` L1457 (`goalLineFor`) and
  `src/utils/trackerPage.js` L173 (`goalRowWords`) disagree for a goal counting
  from its start with no `startDate`: "24 books in all by Dec 31" against "24
  books from Jun 1, 2025 to Dec 31". iOS: both, as they are (05).
- `src/screens/tracker/TrackerSettings.jsx` L106 to L108: `?add=checkpoint`'s
  once-only guard is component state, so going back to that address can add a
  second checkpoint. iOS: consumes the seed.
- `src/hooks/useConnectionEditor.js` L232 to L248: connecting a free amount at
  another scale moves its goal and value metrics' targets but not its quick
  picks or entry bounds, and writes a target that isn't a number as 0; its
  comment at L66 to L70 says otherwise (07 fact 23 states the code).
- `src/state/libraryStore.js` L68 to L69: a forced load joins a read already
  in flight, so `saveLibrary`'s reread (L107) can be one begun before the
  write. L121 to L125 with L92: `resetLibraries` leaves a running read that
  writes its account's records back when it lands, and its `finally` deletes a
  newer read for the same key (moot on the web, which reloads on sign-out).
  iOS: guards both (14 §2.10).
- `src/screens/library/LibraryParts.jsx` L57 and L66: offline the shelf says
  "Your Bookhive shelf didn’t load" and "It loads once you’re back online."
  where spec §6 says "Your shelf loads once you’re back online.", and nothing
  reads it again on reconnect; L60's "Loading again" is never seen.
- `BookSheet.jsx` L212 and `FilmSheet.jsx` L223: spec §6 has the sheet's foot
  disabled offline, but its primary button (`Add to your shelf`, `Log it`,
  `Add to your watchlist`, `Save`) stays pressable and only refuses; `Take it
  off your watchlist` (`FilmSheet.jsx` L219) and the access button are
  disabled. iOS: the same (14 §9.5).
- `library.js` L685: `filmForm` takes `onWatchlist` (check-library L229 asserts
  it), but `FilmSheet.jsx` L82, L89 and L166 never pass it and always start at
  "watched".
- `src/screens/challenge/Challenge.jsx` L209 to L217: the foot has no library
  case, so a Books or Films tracker counting a challenge opens the log sheet,
  which refuses. iOS: opens the library sheet (13 §7.7, §19.1 item 28).
- `src/utils/trackerPageLog.js` L92 and L97 (`refusalFor`) and the `+ Log`
  picker's words call Books and Films self-logging, though each is added by
  hand in its sheet.
- `trackerForm.js` L271 to L286: `pickLibrary` keeps the amount's quick picks,
  which `buildFields` writes into a record nothing logs by hand.
- `src/screens/create/NewTracker.jsx` L122: the deferred-import toast has a
  straight apostrophe ("you're") and other words than the button "Count the
  books you’ve already finished".

## 7. Comments, copies and descriptions

- `lexicons/to.atpota.tracker.number.json` L281 and L293 (and `list` L225 and
  L237, `dataset` L394 and L406, `time` L245 and L257, `game` L424 and L436):
  `#checkpoint` says its date is "local midnight of the day" and "only with
  the goal's deadline"; the form writes noon UTC (`dayStamp`) and keeps a dated
  checkpoint with no deadline. `number.json` L225: `#goal.startDate` leaves out
  `countFrom: 'start'`, which stamps one too. L242: `#goal.checkpoints` says a
  dated one bends the line "between startDate and the deadline"; with no
  deadline the last dated checkpoint ends it (check-goal-pace L730).
- `src/utils/challengeView.js` L109 to L124: `paceLine`'s comment says "On
  pace." early in a challenge (the code, spec.md and the bench give ''), leaves
  `now` and `withTarget` out of its `@param`s and closes an unopened
  parenthesis.
- `src/utils/firstRun.js` L216: the comment on `checkinWrites` says a write
  with nothing new is dropped; the code keeps it with `added: 0`.
- `src/ui/gallery/sections/20-Data.jsx` L414: the caption "A mark past the
  fill, on a panel" sits over a mark (0.7) inside the fill (19/24).
- `src/state/libraryStore.js` L7 names an `online` field `useLibrary` never
  returns (it returns `loadedAt` and `refreshing`).
- `src/utils/library.js` L91 and L102: `LIBRARY_WORDS.*.empty` are never read;
  `LibraryParts.jsx` L106 and L165 write their own, with no full stop.
- `src/ui/StarRating.jsx` L5 (`starText`) and `library.js` L161 (`starWords`)
  are two copies of the stars' words ("No stars" against '', different
  clamps); `src/utils/shareBoard.js` L31 keeps its own tagline.
- `TrackerSettings.jsx` L221: the comment says From another app explains the
  missing Check-ins section, but `LibrarySection` says nothing.
- `src/ui/icons.jsx` L13 to L15: the header's glyph list leaves out `film` and
  `trophy`.

## 8. The preview harness

- `scripts/preview/shoot.mjs` L868 (`handleXrpc`) ignores `repo` on
  `listRecords` and `getRecord`, so any account read through the BFF has
  Alex's records. Read.
- The legal routes always report a screen mismatch ("terms" for "legal").
  Seen.

## Looked at and left out

Reported while building, and not a fault on a second look:
`trackerMetrics.js#metricOptions` on a `null` column (it answers);
`spaceStore.js#createGroup` listing a group twice (nothing calls it: New group
uses `createGroupSteps`, which looks first); `feedService.js#excludeAuthors`
not quoting DIDs (a DID can't hold a comma); `trackerService.js`'s own
`updateTracker` and `mutateProject` writing over an answer with no value
(nothing calls them: the store writes through its outbox).
