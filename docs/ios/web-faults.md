# Web faults

Faults in the web app, its backend and its harness that turned up while the
iOS app was specified and built (18 to 25 December 2026). Nothing here was
changed on the web: each is the owner's to fix, or to leave. A fix that
changes what a spec in `docs/ios/port/` quotes should be carried into that
spec.

Line numbers hold at `d56a583`, the last change to `src/` on the branch the
iOS app was built from. Every entry was checked against the code on 25
December 2026, then read again on 25 December 2026 by someone trying to
refute each. That took nine out (the last section names them) and corrected
about thirty, most often the input that reaches the fault. Each says how it
was checked:

- **run**: run in Node 22 with the input given, against a stand-in for the
  host where one is needed. "Run (…)" names the part that was run; the rest
  was read.
- **read**: followed through the code; the input is the one that reaches it.
- **seen**: seen in the harness's pictures while building, not run again.

"iOS" says what the iOS app does, read in its code. "The same" means it was
ported as it is, because two apps that disagree about one repo would write
over each other, or because the spec says so. Fix those in both.

## 1. Can lose, change or show something it shouldn't

1. **A busy connected collection loses counted days.**
   `src/state/trackerStore.js` L1091 (`if (!history || !capped)`), over
   `src/services/connectionService.js` L15. A plain sync reads at most 40
   pages, 4,000 records, and deletes each counted day it didn't see; its
   comment says a forward read is never cut short. Input: a tracker connected
   on 1 September to a collection that gains 100 records a day, synced on 18
   October. The days from 1 to 8 September are deleted from the repo. Run.
   iOS: the same. Fix both: let a capped forward read only add, or prune from
   the day after the oldest it read. That oldest day is only partly read and
   is written back smaller, so leave it alone either way.
2. **Disconnecting during a history import connects the tracker again.**
   `trackerStore.js` L1154: `backfillConnectedTracker` writes
   `connection: { ...(current connection || the one it was given) }` when the
   import lands. Input: press Bring in past history, then Disconnect before it
   finishes (`ConnectionSection.jsx` L222 leaves it pressable). Run. iOS: the
   same.
3. **An auto-share made with no connection is lost and nothing says so.**
   `trackerStore.js` L2452 to L2488: the milestone is marked, the post fails,
   the `catch` is silent. Input: reach a goal offline on a tracker that shares
   on its goal and has posted once already (its first post opens the composer,
   which says it can't post offline). A post due every few logs goes the same
   way. Run. iOS: the same.
4. **A change made online is lost when the browser can't store it.**
   `trackerStore.js` L1915 to L1922, L2113 to L2120, L2129 to L2136: a failed
   IndexedDB write toasts "Couldn’t queue an offline change." and returns, so
   the change is on screen, never sent, and gone at the next load. Input: log
   something with the browser's storage full. Run. iOS: goes on in memory and
   sends it (02 §3.5).
5. **A counter in a private space can start again from 0.**
   `trackerStore.js` L833 and L924: after three loads in a row that couldn't
   read a space's entries, the space is taken as it read, with none. Input: a
   counter at 5 in the private space, three loads whose entry read fails, one
   tap: 1 is written over 5. Run. iOS: keeps the entries while their tracker
   is there (02 §2.10).
6. **A running clock is thrown away when its tracker wasn't read.**
   `trackerStore.js` L3026: `doStopClock` deletes the public timer when the
   store is ready and the tracker isn't in it. A failed read keeps the
   trackers this device already holds (L622 to L627), so it takes one it never
   held. Input: a clock runs, you sign in on a new device, the read of
   `…time` fails and the rest land, and you press Stop: the timer is deleted,
   no session is saved and nothing says so. The drain also sends a waiting put
   or delete of the timer whatever the host has now, so a tab that was offline
   ends or replaces a clock another device started. Run. iOS: lets go of it
   only when the last load read the tracker's collection, and reads the timer
   before it writes it (02 §2.8).
7. **Two devices answering one check-in at the same moment lose one answer**
   from its occurrence record (the entries are safe). `trackerStore.js` L5734
   (`mergedOccurrence`) reads the record and merges, and the put at L1710
   carries no `swapRecord`, so an answer that lands between the two is written
   over. Run. iOS: the same (question I-122).
8. **A check-in's record keeps at most 64 of its entries**, where the lexicon
   takes 128 (64 is its most for `answered` and `skipped`).
   `src/utils/checkinFlowMerge.js` L13 and L36. Input: 40 entries logged here
   and 40 others on another device: 64 are kept and the last 16 go. Run. iOS:
   128 (I-41).
9. **Signing out leaves challenge notes and the challenges read** in local
   storage: `src/hooks/useChallengeNotes.js` L44 (`tracker-challenge-notes-`)
   and `useChallengeRecord.js` L29 (`tracker-challenges-read-`) are removed by
   nothing. `src/state/shareStore.js` L11 (`tracker-share-`, how often each
   tracker has posted) stays too. Run (the store's reset). iOS: the first two
   go with the account; the third stays, as on the web.
10. **A small photo goes up with where it was taken.**
    `src/utils/images.js` L17: a file of 950,000 bytes or less that isn't
    HEIC is uploaded as it is, location and all, to a public blob: an entry's
    photo, an avatar or a banner. Input: a 900 KB JPEG that carries a
    location. Run. iOS: draws every picture again (C-56).
11. **A 404 from in front of the host reads as "no such record".**
    `src/services/trackerService.js` L203 counts any 404, and
    `backend/api/oauth/proxy.js` L305 passes the host's status on, so a
    singleton reads as absent and the next save writes a new one over
    everything in it. Input: a self-hosted PDS whose front server answers one
    read of the preferences with a 404, then a change of theme: the units and
    `onboardedAt` are gone from the host. Run. The client would take an HTML
    page as an answer too (`oauth-client-backend.js` L470, L658 and L853,
    `trackerService.js` L214, `src/services/reportService.js` L88), but no
    browser hands it one: a page in place of the backend carries no CORS
    header, so it is a failed fetch, read as offline. iOS: a page is a
    failure; a 404 the backend passes on reads as it does here.
12. **A host's 200 that isn't JSON empties a space.**
    `backend/lib/spaces.js` L118: `readXrpcResponse` returns `{}`, so your own
    records in a space read as none, and a group's member whose host answers
    so (L383) as someone with nothing, not as a failure. Run. iOS: fails the
    read of your own; a group's board comes from the backend, so it is the
    same.
13. **A private value can be left behind when the clock is set back.**
    `trackerStore.js` L1855: `_lastSince` starts at 0 on every page load, so a
    form row edited after a reload with the device's clock set back is stamped
    before the write already waiting, and a refusal of the newer one drops the
    older's private part with it. Input: a private heart rate edited from 150
    to 151, whose write reaches the host with the answer lost; a reload with
    the clock an hour back; another edit, refused. The entry's 151 landed, and
    its part is back at 150. Run. iOS: a stamp is later than every stamp it
    finds waiting.
14. **A write sent while a load is out can be undone on screen.**
    `trackerStore.js` L214: `initTrackers` never journals the queue an earlier
    page left. Input: a reload with an entry waiting, a first pass that gets a
    503, a load that begins, and something else logged before it lands, whose
    pass sends the waiting entry too: the entry is gone from the screen and
    the snapshot (a day already logged goes back to its old value), and the
    next +1 counts from the old value. Run. iOS: guarded (02 §2.6).
15. **Logging a number again drops the day's note.** `trackerStore.js` L2626
    (`logNumber`) and L2745 (`_writeCounter`) write a new record without the
    stored one's note. Input: log 3 with a note, then tap +1 or a quick pick
    (the log sheet's own Add keeps it). Run. iOS: the same.
16. **A file chosen while the files are read again is lost from the list.**
    `src/hooks/useWorkoutImport.js` (`read`): the routes setting changes while
    files are out, more files are chosen, and the later, larger read replaces
    the list and sets the count to 0. Another change of the setting brings the
    file back. Read. iOS: keeps it.
17. **Settings' Save unlinks a step linked meanwhile.**
    `src/utils/trackerForm.js` L1958 with L2228: every step carries a
    `trackerUri` key from when the page opened, and all of them are saved when
    any one changed (`src/hooks/useTrackerSettings.js` L251, L289). Input:
    open a project's settings, rename its second step, link its first on
    another device, Save: the first step is unlinked and not done. A new
    project name alone does no harm. Run. iOS: the same.
18. **A quick pick can be saved ten times too large.** `trackerForm.js` L2073
    (`settingsPatch`): with Decimal places changed but not saved, a first
    entry arriving from another device locks the precision; Save keeps the
    stored scale but writes the quick picks at the unsaved one. Input: whole
    km, set to one place, a pick of 5: 50 is stored, read as 50 km. The goal's
    target and a metric's go the same way (20 becomes 200). Run. iOS: the
    same.
19. **Midnight wipes a half-filled log sheet.**
    `src/screens/log/LogSheet.jsx` L327 to L359: the sheet starts again when
    its day changes, and the day of Today and of Yesterday changes at
    midnight. An amount, a rating, a yes or no, a form's row and a session go
    back to their start, with their note; a new journal entry's words and a
    match's result stay, on the new day. Input: open + Log at 23:59, pick a
    number tracker, type an amount and a note, wait. Read. iOS: keeps what is
    typed, on its day (11 §8).
20. **An area's Undo can be refused.** `trackerStore.js` L4602 (`writeArea`)
    with `src/hooks/useArea.js` L158: before the personal space's parts have
    been read this session, taking out an area's only private tracker deletes
    the part this device holds, so Undo says "Resting pulse wasn’t saved in
    the area: it’s kept in your private space, which hasn’t loaded yet.". Run.
    iOS: the same.
21. **Making a group can leave one behind, and make a second.**
    `src/state/spaceStore.js` L225 (`createGroup`), which Start something
    together calls for a new group (`src/screens/groups/NewChallenge.jsx`
    L482). `spaceService.js` L184 makes the space, then adds the people one by
    one, then writes the name; when any of those fails, the toast is
    "Couldn’t create the group space.", the challenge isn't made, and the
    group exists all the same, listed only at the next read of the spaces.
    Input: a person the host won't add, and Create pressed twice: two groups
    on the host, none in the app. Run. New group uses `createGroupSteps`,
    which keeps what was made. L234 also puts the new group first without
    looking, so one listed again while it is being made shows twice. Run.
    Someone picked while Create is still running, here or on New group
    (`NewGroup.jsx` L152 to L172, whose fields stay open too), is left out of
    the group and nothing says so. Read. iOS: keeps the group, says who isn't
    in it yet, and the next press goes on with that one; none is listed twice.
    Someone picked meanwhile is added too, or from New group waits in the
    group's Add people.
22. **A number too large to hold is written as nothing.**
    `src/utils/dataset.js` L409 (`draftToFields`): `1e400` or `Infinity` typed
    in a form's number column is stored as `value: null`, with the row
    otherwise as typed. Run. iOS: the same.

## 2. Hangs, or takes very long

1. **A streak over Samoa's missing day never ends.**
   `src/utils/metrics.js` L78 with L131, and `src/utils/kept.js` L208
   (`dailyRun`, the "This week" of a tracker whose goal is a daily streak):
   stepping back a day from 31 December 2011 in Pacific/Apia lands on the 31st
   again, and the loop goes on while the day is kept. Input: that time zone
   and a daily run unbroken from today back to 31 December 2011, or a device
   whose clock is set there; any gap since ends the walk first, so hardly
   anyone can meet it. Run: both still going after 12 s with the clock at 5
   January 2012 and every day kept; Europe/London answers at once. iOS:
   both stop after as many days as are logged.
2. **A cursor that repeats is followed for ever.**
   `src/services/trackerService.js` L112, L141, L156 and L428 (L399 too, which
   nothing calls), `spaceService.js` L115, L249 and L307 (`while (cursor)`),
   and `friendsService.js` L32 when a page names nobody with a DID. Input: a
   host answering the same `cursor` twice. Run. iOS: fails the read; Bluesky
   follows stop with what came.
3. **An import can take a minute.** `src/utils/route.js` L246 (`simplify`) is
   quadratic on a line that zigzags: 5,000 points 0.3 s, 10,000 1.1 s, 20,000
   5.1 s, so a minute takes some 70,000. L464 (`clearOfEnds`) is on points
   that all carry one time: 4,000 points 0.04 s, 8,000 0.3 s, 16,000 2.5 s. It
   runs in a worker, so the page still answers. Run. iOS: the same work up to
   a cap, past which a line keeps evenly spaced points and a public route is
   cut whole, so none is saved.
4. **`src/utils/engagement.js` L140** (`likeCountWithLocal`) looks through all
   your likes for each entry in the feed, so a long feed costs entries times
   likes. Read. iOS: goes through them once a card.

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
   13:00". Run. A figure counted that way and changed by hand once
   disconnected keeps the stamp (`trackerStore.js` L2692), so it reads the
   same; a friend's connected tracker prints it too, on Home (`homeModel.js`
   L1069) and on its card in the feed. Read. iOS: on your own trackers, no
   time where the stamp is only the day's noon, and what came with a time of
   its own (a workout, a reading) keeps it. A friend's is the same.
3. **A member whose figure couldn't be read reads "0"** on a challenge's page.
   `src/screens/challenge/Challenge.jsx` L181 (`boardRows`). Input: a private
   group's challenge and a member whose tracker didn't come back. On a
   lowest-wins board, which only another client makes, that member's bar is
   then full and everyone else's empty. The group's page leaves the figure
   blank but empties every bar there (`src/utils/spacesView.js` L346). Run
   (the model's half). iOS: the same on each.
4. **"No trackers yet"** when every tracker is archived and a search matches
   none. `src/screens/trackers/Trackers.jsx` L250 gives the empty list the
   archived ones left after the search. Read. iOS: "No trackers match".
5. **The toast after adding people names the first one picked**, even when
   that one was refused. `src/screens/groups/GroupPage.jsx` L330. Input: pick
   two, the first refused: "Mira is in Crew km now.". Read. iOS: names one who
   was added.
6. **Deleting a group leaves Groups twice in the history**, so Back goes to
   the same page. `GroupPage.jsx` L529 replaces the page with the one it was
   opened from. Input: open the group from Groups, delete it, press Back.
   Read. iOS: goes back once.
7. **A stale result in a match's sheet.**
   `src/screens/tracker/game/MatchSheet.jsx` L45 to L51 seeds the result once
   per match. Input: open a match, correct a round so the winner changes: the
   old result stays picked and Save changes would write it. Read. iOS: follows
   the stored result until you change it.
8. **A new step can be drawn before the last one.** `trackerStore.js` L3994
   (`addMilestone`) numbers a step by how many there are, L4025
   (`removeMilestone`) doesn't number the rest again, and
   `src/utils/project.js` L96 (`stepsInOrder`) sorts by the number. Input:
   steps a, b, c and d; remove a and b, add e: drawn c, e, d. Run (the pure
   half). iOS: the same.
9. **A removed step's Undo can put it somewhere else.**
   `src/hooks/useProjectSteps.js` L60 to L80 puts it back at its index in the
   stored array, not where it was drawn. Input: a project whose steps' `order`
   differs from their place in the array, as the entry above leaves one. Run
   (the pure half). iOS: where it was drawn.
10. **Films is never singular: "1 films".** `src/utils/connection.js` L60 to
    L66: Popfeed's `many` is `entries`. A free unit isn't singular in the pace
    or the totals either ("1 books to go", "Total 1 books"). Run. iOS: the
    same.
11. **One failed read shuts likes and replies until a reload**, on the feed's
    cards. `src/services/feedService.js` L80 to L90 takes a count that failed
    as 0, "doesn't follow", and `src/hooks/useFriendsFeed.js` L73 to L77 keeps
    it. Input: a tracker open to people its owner follows, and an AppView that
    answers that one count with an error. Run (the service; the hook read).
    iOS: never kept.
12. **Someone you blocked can stay on Home.** `src/hooks/useHomeFriends.js`
    L40 shows the last feed read as it was, where Friends filters it by your
    own blocks. Input: Home open, a block made on another device arrives with
    a load, and the feed's read then fails (`src/hooks/useFeed.js` L105 keeps
    the cards). Blocking from their profile doesn't reach it: Home starts
    again with nothing. Read. iOS: filtered.
13. **Someone you blocked reads "This tracker isn’t available"**, with no
    Unblock, until your own blocks are read:
    `src/screens/tracker/RemoteTracker.jsx` L156 and L157. Read. iOS: the
    same.
14. **An unblock can seem not to take.** `src/screens/settings/Blocked.jsx`
    L67 and `RemoteTracker.jsx` L195 unblock through the store alone, not
    `useChallengeBlocks.js#unblockAccount`, so the AppView's row of the block
    still counts until your own records are read whole. Input: blocks drawn
    from the snapshot after a load that failed, Unblock: their profile still
    reads as blocked. Read. iOS: forgets the row.
15. **A handle whose lookup failed reads as an account that is gone.**
    `src/hooks/usePeopleActor.js` L38 takes any failed lookup as missing and
    never asks again. Input: open a profile by its handle with the lookup
    answering 503, or open it offline and come back online: "The handle may
    have changed, or the account may be gone.", with no Try again (while
    offline, `src/screens/profile/Profile.jsx` L180 does say it needs a
    connection). Read. At sign-in, `src/services/identityService.js` L121
    takes a 408 or a 429 as "no such account". Run. iOS: the first is a
    failure, with Try again; the second is the same (03 §5.13a).
16. **"Let … save to Bookhive" keeps showing** when access was already given.
    `src/hooks/useWriteAccess.js` L45 doesn't read the session again. Input:
    access given in another tab or on another device since this page read its
    session. Read. iOS: reads it, and Save comes back.
17. **An archived tracker that counts another app's records goes on being
    counted** after every load. `trackerStore.js` L1140
    (`syncAllConnections`). Read. iOS: the same.
18. **An Undo can leave a list out of order** until the next write or load.
    `trackerStore.js` L3842 and L3875 sort by when each entry was made, not
    its day. Input: a journal with back-dated entries, delete one, Undo. The
    journal and History sort for themselves; an export's rows come out of
    order, and a desktop check-in's "Your last note" is the wrong one. Run
    (the sort and what reads the list). iOS: the same.
19. **A group named later never shows its name** on a device that saw it
    without one, or whose read of the name once failed.
    `src/state/spaceStore.js` L312 to L320 stores `null` before it reads, the
    `catch` leaves it, the cache keeps it, and anything but `undefined` counts
    as known. Run. iOS: asks again at the next launch.
20. **One account's answer about spaces is used for the next.**
    `src/services/spaceService.js` L18 keeps "supported" under one key for the
    whole device, a yes for good and a no for a day. Signing out clears it,
    but switching accounts (`src/hooks/useAuth.js#switchAccount`) doesn't, and
    a check that answers between the sign-out and its reload writes it again.
    Input: an account on a host with spaces, then switch to one on a host
    without: spaces read as supported there. Run (the store's flag; what the
    screens then offer wasn't followed). iOS: kept per account.
21. **A swim's pace target reads "Pace per m"** where its figures are per
    100 m, and a row's where they are per 500 m.
    `src/screens/tracker/settings/MetricsEditor.jsx` L114 prints `per` ("m")
    and leaves out `count` (100). Run (the model's half). iOS: "Pace per 100
    m".
22. **A rating column's From and To stay open** when its type is locked, and
    Save writes them over a column with rows.
    `src/screens/tracker/settings/FieldsEditor.jsx` L286 and L290. Run (the
    Save). iOS: the same.
23. **The badge on someone's profile** is drawn from `leveling.js`'s emoji and
    "First Steps", where You draws `youSettings.js#badgeLook`'s line glyph and
    "First steps". `src/screens/profile/Profile.jsx` L716. Run. iOS: one look.
24. **`/s?to=//` answers 500.** `api/share.js` L91: `new URL('//', origin)`
    throws. Also `///` and `//a b/x`. Run. iOS makes no such link.
25. **A target of `0.5` for a count is stored as 0**, a target of nothing.
    `src/utils/groups.js` L991 (New challenge) and `challengeEdit.js` L114
    (an edit) cut it to a whole number after asking that it be above 0. Run.
    iOS: the same.
26. **A formula typed in a note is a formula in the CSV**, and a lone carriage
    return isn't quoted. `src/utils/exportData.js` L32. Input: a note of
    `=1+1`, exported. Run (what a spreadsheet makes of it wasn't tried). iOS:
    the same.
27. **An edit whose record is gone, or not read yet,** is titled "Add a book"
    or "Log a film". `src/screens/library/BookSheet.jsx` L143 and
    `FilmSheet.jsx` L143. Read. iOS: the same.
28. **A group's challenge stays as its page first read it.**
    `src/hooks/useChallengeRecord.js` L66 answers from `session`, a copy of
    the challenge that nothing tells when `useGroupsChallenges.js`'s
    `groupCache` is read again. Input: open a member's challenge in a group,
    its owner renames or deletes it, open Groups again (or the group's page)
    and then the challenge: the list has the new name and the page the old
    one, until a reload. Read. iOS: one copy (00 C-247).
29. **A group read again without one member drops their challenge** from the
    group's list: `useGroupsChallenges.js` L40 keeps a partial answer in the
    place of what it had. Input: open Groups, then a group's page while the
    host of the member who made its challenge doesn't answer. It is back at
    the next whole read. With one copy (28) its page would lose it too. Read.
    iOS: keeps what it couldn't read again (00 C-247).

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

Another app writes them, or a hand.

- **A post can tell that a private column's goal was met.** `trackerStore.js`
  L2442 to L2458: `maybeAutoShare` on `trigger: 'goal'` never asks
  `fieldPrivacy.js#goalOnBroadcast`. Input: a form whose goal counts from its
  start on a private column, with `share.trigger: 'goal'` (the Sharing section
  offers a form a cadence only). A tracker that has posted before posts "Hit
  my goal on Ride.", with no figure; one that hasn't opens the composer with
  those words. Run. iOS: posts nothing (02 §2.12).
- **A challenge with nothing to read for you says "You 0"** on Home's rail.
  `src/screens/home/HomeChallenge.jsx` L94: `Number(null)` is 0. Input: a
  challenge whose goal is a range, with nothing logged in its days, or reads a
  column your form no longer has. New challenge makes neither
  (`groups.js#goalForWin`). Run (the model's half). iOS: no "You" line.
- **"Undefined session".** `src/utils/trackerMetrics.js` L1112. Input: a time
  tracker's metric `{ basis: 'field', aggregation: 'max' }` (or `min`) with no
  label, which the lexicon requires; only the tracker's settings print it.
  Run. iOS: "Session".
- **"Starts in NaN days".** `groups.js` L140. Input: a challenge whose
  `startDate` is `2026-13-45T12:00:00Z`. The same record reads "Most km
  between Invalid Date and February 1" (L361, `ruleLine`) and "Starts Invalid
  Date." (L383, `ruleSentence`, and `src/screens/groups/Groups.jsx` L209).
  Run (the words). iOS: "Starts soon" for the first, the same for the others.
- **"Behind the pace for ."** `src/utils/projectSteps.js` L147. Input: a
  project with a start and a `targetDate` of `soon`. Run. iOS: nothing.
- `src/utils/analytics.js` L25 (`dailyItemCounts`) and L297
  (`dailyDurationTotals`) throw on a `date` that isn't text. The first takes
  with it a journal's, a form's or a game's goal and any step linked to it,
  and, for a time tracker with a streak, the whole level (`leveling.js` L189);
  the second a time tracker's total. Input:
  `[{ date: '2026-01-02' }, { date: 20260101 }]`. Run. iOS: leaves the entry
  out.
- `src/utils/dataset.js` L643 (`fieldScalesOf`) throws on a `null` column, and
  takes a form's metrics and its totals' privacy with it (`trackerMetrics.js`
  L247 and L431, `fieldPrivacy.js` L716) when the form has a total. Input:
  `fields: [null, { key: 'a', label: 'A', type: 'number' }]`,
  `rollups: [{ key: 'r', label: 'R', expr: 'a * 2' }]`. Run.
- `src/utils/game.js` L50 and L70: a game scored by `count` with no key reads
  "Unfinished" and has no best, while its scorecard totals it. Run. iOS: the
  same.
- `trackerForm.js` L507 (`setPrecision`) rescales a number tracker's goal that
  counts entries: 20 becomes 200. Run. iOS: the same.
- A rating stored outside the tracker's range toasts "Logged Log for Mood"
  ("Saved Save for Mood" from Edit) (`LogSheet.jsx` L484 over `logLabel`).
  Read.
- `src/state/shareStore.js` L16: a `null` in this browser's storage makes the
  auto-share path throw where its caller catches it, so that account's
  trackers never post from that device, and nothing says so. Read.
- `src/utils/permalinks.js` L47: a public permalink with `%2F` in a part makes
  an address with a slash in it, which L34 (`splitAtUri`) then can't read.
  Run; what the page draws wasn't followed. iOS: not found.
- `src/utils/checkin.js` L259 reads a random window's `start` before `from`,
  `checkinSetup.js` L121 and `src/state/checkinDevice.js` L188 the other way
  round. Nothing writes both. Read.
- `src/utils/trackerForm.js` L1457 (`goalLineFor`) and
  `src/utils/trackerPage.js` L173 (`goalRowWords`) disagree for a goal counting
  from its start with no `startDate`, which the form always stamps: "24 books
  in all by Dec 31" against "24 books from Jun 1, 2025 to Dec 31". Run. iOS:
  both, as they are (05).
- What one record of a stranger's holds isn't capped in length, depth or
  number (how many records are read is, by pages: `useRemoteEntries.js` L35,
  `usePeopleWeek.js` L27, `usePeopleStreak.js` L17), nor are an `allowlist`'s
  profiles (`Challenge.jsx` L418): 10,000 names ask Bluesky 400 times. Read.
  iOS: capped (C-240).
- `src/utils/goals.js` L161 (`PERIOD_LABEL`), `goalText.js` L173 to L195
  (`goalClause`'s word tables, on the tracker page's Goal row) and
  `goalForm.js` L618 (`goalFormPace`'s `PER_DAY`) look a record's key up in a
  plain object: a five-day streak whose `cadence.frequency` is `toString`
  reads "5 function toString() { [native code] } streak", and a sum over a
  `period` of `toString` gives `goalFormPace` '' where any other unknown
  period gives "That is 20 a day.". #175 fixed the same fault in
  `routeParse.js` and `workoutImport.js`. Run. iOS: reads own keys (C-179).
- `src/utils/goalPace.js` L759: `paceRows` upper-cases `whenText` with no
  guard, so a met plan whose `reachedOn` is `'junk'` throws on the page's Pace
  section. L47 and L52: `daysFrom` and `addDays` on an unreadable day print,
  on a challenge whose `endDate` is `2026-13-45T12:00:00Z`, "Behind the pace,
  250 km in NaN months gets you there.". Run. iOS: says nothing (C-237).
  `src/utils/shareLog.js` L106 prints "since " for an impossible `startDate`;
  iOS keeps it.
- `library.js` L633 to L638: `reviewFor` runs one find with an OR, not "by the
  log's `reviewUri`, else a review that names the log" as its comment says. So
  with two reviews naming one log, the other one first in the list, a save
  points the log at that one and orphans its own. Run. iOS: the same (14 §0
  item 12).
- `BookSheet.jsx` L47 to L50: `onShelfWords` throws on a status that isn't a
  string, and a bare `reading` (no `#`) reads "On your shelf". Read.

## 5. The clock in the benches

- `src/utils/goalText.js` L54: `goalSpan` takes a `now`, but its callers pass
  none (`goalText.js` L190, `trackerForm.js` L1502), so the goal's words read
  the real clock; `goalWords` (L252), which only the benches call, takes none
  at all. **Benches fail from 1 January 2027**: check-goal-pace L383, L385 and
  L386 (`goalSpan`) and check-tracker-models L866 (`goalWords`). Run with the
  clock at 2 January 2027: 3 of 405 fail, and 1 of 1631. iOS: passes the clock
  (04, 05).
- `src/screens/tracker/TrackerBody.jsx` L183: Start again calls
  `startAgainGoal(tracker, new Date())` and its toast's `goalRowWords` reads
  the default clock, not the page's `now`; `trackerStore.js` L4240 restarts a
  copy at `new Date()` too. Read. iOS: the page's or the store's clock (12
  §7.14).

## 6. Goals, books and films: words and seams

- `src/screens/tracker/TrackerSettings.jsx` L106 to L108: `?add=checkpoint`'s
  once-only guard is component state, so going back to that address can add a
  second checkpoint. Read. iOS: consumes the seed.
- `src/hooks/useConnectionEditor.js` L232 to L248: connecting a free amount at
  another scale moves its goal and value metrics' targets but not its quick
  picks or entry bounds, and writes a target that isn't a number as 0; its
  comment at L66 to L70 says otherwise (07 fact 23 states the code). Read.
- `trackerForm.js` L187 to L191 (`kindOf`) over `library.js` L126 to L146
  (`libraryOfConnection`, `libraryOf`): a From another app connection built by
  hand that counts `buzz.bookhive.book` with the finished condition, or
  `social.popfeed.feed.log` with `creativeWorkType` `movie`, becomes a Books or
  Films tracker with no flag: New tracker's details step turns into the
  library's (`Steps.jsx` L152), a draft in a private space is refused
  (`trackerForm.js` L798), and settings draw `LibrarySection`, which offers no
  Disconnect (`TrackerSettings.jsx` L239 to L241). check-library L62 asserts
  the rule; no bench covers the flip. Run. iOS: the same (14 §11 item 3, 12
  §12.4).
- `src/state/libraryStore.js` L68 to L69: a forced load joins a read already
  in flight, so `saveLibrary`'s reread (L107) can be one begun before the
  write. L121 to L125 with L92: `resetLibraries` leaves a running read that
  writes its account's records back when it lands, and its `finally` deletes a
  newer read for the same key (moot on the web, which reloads on sign-out).
  Read. iOS: guards both (14 §2.10).
- `src/screens/library/LibraryParts.jsx` L57 and L66: offline the shelf says
  "Your Bookhive shelf didn’t load" and "It loads once you’re back online."
  where spec §6 says "Your shelf loads once you’re back online.", and nothing
  reads it again on reconnect; L60's "Loading again" is never seen. Read.
- `BookSheet.jsx` L212 and `FilmSheet.jsx` L223: spec §6 has the sheet's foot
  disabled offline, but its primary button (`Add to your shelf`, `Log it`,
  `Add to your watchlist`, `Save`) stays pressable and only refuses; `Take it
  off your watchlist` (`FilmSheet.jsx` L219) and the access button are
  disabled. Read. iOS: the same (14 §9.5).
- `library.js` L685: `filmForm` takes `onWatchlist` (check-library L229 asserts
  it), but `FilmSheet.jsx` L82, L89 and L166 never pass it and always start at
  "watched". Read.
- `src/screens/challenge/Challenge.jsx` L209 to L217: the foot has no library
  case, so a Books or Films tracker counting a challenge opens the log sheet,
  which refuses. Read. iOS: opens the library sheet (13 §7.7, §19.1 item 28).
- `src/utils/trackerPageLog.js` L92 and L97 (`refusalFor`) and the `+ Log`
  picker's words call Books and Films self-logging, though each is added by
  hand in its sheet. Read.
- `trackerForm.js` L271 to L286: `pickLibrary` keeps the amount's quick picks,
  which `buildFields` writes into a record nothing logs by hand. Run.
- `src/screens/create/NewTracker.jsx` L122: the deferred-import toast has a
  straight apostrophe ("you're") and other words than the button "Count the
  books you’ve already finished". Read.

## 7. Comments, copies and descriptions

- `lexicons/to.atpota.tracker.number.json` L281 and L293 (and `list` L225 and
  L237, `dataset` L394 and L406, `time` L245 and L257, `game` L424 and L436):
  `#checkpoint` says its date is "local midnight of the day" and "only with
  the goal's deadline"; the form writes noon UTC (`dayStamp`) and keeps a dated
  checkpoint with no deadline. `number.json` L225: `#goal.startDate` says a
  deadline or a checkpoint stamps it, not that `countFrom: 'start'` does too,
  with neither (`goalForm.js` L566). L242: `#goal.checkpoints` says a dated one
  bends the line "between startDate and the deadline"; with no deadline the
  last dated checkpoint ends it (check-goal-pace L730).
- `src/utils/dates.js` L114 and L115 say `dateToIso`'s local midnight is how a
  goal's deadline and a challenge's dates are written. Both are noon UTC
  (`dayStamp`; `groups.js#dayIso`), and only the spec text calls it. Goals
  written before still hold local midnights, which check-goal-pace's `iso()`
  fixtures (L58) all are, so they test that reading and not today's. L113 says
  a day that isn't real gives nothing: `2026-02-31` gives 3 March's midnight
  (run).
- `src/utils/challengeView.js` L109 to L124: `paceLine`'s comment says "On
  pace." early in a challenge (the code, spec.md and the bench give ''), leaves
  `now` and `withTarget` out of its `@param`s and closes an unopened
  parenthesis.
- `src/utils/firstRun.js` L159 to L160: the comment on `checkinWrites` (L216)
  says a write with nothing new is dropped; the code keeps it with `added: 0`,
  and `FirstRun.jsx` L343 skips it.
- `src/ui/gallery/sections/20-Data.jsx` L414: the caption "A mark past the
  fill, on a panel" sits over a mark (0.7) inside the fill (19/24).
- `src/state/libraryStore.js` L7 names an `online` field `useLibrary` never
  returns (it returns `loadedAt` and `refreshing`).
- `src/utils/library.js` L91 and L102: `LIBRARY_WORDS.*.empty` are never read;
  `LibraryParts.jsx` L106 and L165 write their own, with no full stop.
- `src/ui/StarRating.jsx` L5 (`starText`) and `library.js` L161 (`starWords`)
  are two copies of the stars' words, the same but for none ("No stars"
  against ''); `src/utils/shareBoard.js` L31 keeps its own tagline.
- `TrackerSettings.jsx` L221: the comment says From another app explains the
  missing Check-ins section, but `LibrarySection` says nothing.
- `src/ui/icons.jsx` L13 to L15: the header's glyph list leaves out `film` and
  `trophy`.

## 8. The preview harness

- `scripts/preview/shoot.mjs` L868 (`handleXrpc`) ignores `repo` on
  `listRecords`, `getRecord` and `describeRepo`, so any account read through
  the BFF has Alex's records. Read.
- `scripts/preview/flags.mjs` L261 (`signedOutScreen`) takes `publicPageOf`'s
  kind for the screen's name, so with `--logged-out` `/privacy`, `/terms` and
  `/contact` always fail: landed on "terms", wanted "legal". Run, and seen.

## Looked at and left out

Wrong in the code, but nothing in the app calls it (the benches may):

- `src/utils/spec.js` (`parseSpec`, `serializeSpec`) with `goalText.js` L91
  (`goalLine`) and `trackerDraft.js` L640 (`specReadBack`): a goal written as
  spec text and read back loses `current`, `countFrom`, `startDate` and its
  checkpoints, so a total over a period becomes one counting every entry; the
  grammar (L40) lists only `[overall]`, and the header (L24) names neither as
  lossy. L406 writes a `by` date as local midnight. Owner question I-109 (05
  §2.8.4).
- `goalText.js` L206 (`specLine`) and L252 (`goalWords`): a count goal on a
  measured number tracker reads "Reach 20 km", from `trackerSettings.js` L98
  (`goalMeasure`) (04 §2.10.5), and both look a frequency up in a plain object
  (section 4).
- `dataset.js` L684 (`weeklyVolume`): the week after the clocks go forward
  counts eight days. A metric's week is `trackerMetrics.js#metricWindow`'s,
  which doesn't.
- `readings.js` L232 (`entryText`) throws on a `null` field, and
  `trackerStore.js` L5602 (`reorderCheckinTrackers`) on a check-in whose
  `trackers` isn't a list.
- `trackerService.js`'s own `updateTracker` and `mutateProject` write over an
  answer with no value: the store writes through its outbox.

Not a fault, on a second look:

- `trackerStore.js#importBskyProfile` has no guard on the account after its
  read, but every way to change account loads a new page, which ends it.
- `LogSheet.jsx` L518 never reads `editTimeEntry`'s answer, but the sheet
  can't send what it refuses.
- `useFeed.js` keeps its cards when a read fails, but Friends draws a feed of
  its own for each tab, so All's never stay under Following.
- `feedService.js` L316 can't filter an off-your-profile column when the
  tracker's read fails, but a card with no tracker prints none of its columns.
- `boardTiles.js` L165 says "next undefined" for a step with no title, but only
  a tracker settings' preview reads it, and the draft there has named the step
  "Milestone". Its linked limit goals read the `now` it is given.
- `trackerMetrics.js#metricOptions` answers on a `null` column in a form with
  no total (with one it throws, through section 4's `fieldScalesOf`).
- `feedService.js#excludeAuthors` doesn't quote DIDs, and a DID can't hold a
  comma.
