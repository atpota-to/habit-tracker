# Web faults

Faults in the web app, its backend, its tools and its preview harness that
turned up while the iOS app was built, from 18 to 26 December 2026. The list
of 25 December was mended on both sides on the 25th and 26th, and each mend
was read again by someone else. What is still a fault comes first, then what
was mended and where.

**The web's fixes are not deployed.** They are on two local branches: the one
the iOS app is on, and `claude/web-faults`, which has them alone, 29 commits
over `main` at `a39f2b7d`. Nothing has been pushed. The backend changed too
(1.11, 1.12 and 2.2 below), so deploy it with the web app.

A change that alters what a spec in `docs/ios/port/` quotes should be carried
into that spec. How an entry was checked: **run** (in Node, with the input
given) or **read** (followed through the code). "iOS: the same" means both
apps have the fault, so mend both.

## 1. Still a fault

Two things were left from the first list, on purpose:

1. **A connection set up by hand that counts Bookhive's finished books or
   Popfeed's films** opens in its settings as a Books or Films tracker, with
   no Disconnect. Its record can't say how it was made, so telling the two
   apart needs a new field in the lexicon. New tracker keeps From another
   app's form now. `src/utils/library.js#libraryOf`. Read. iOS: the same (14
   §11 item 3).
2. **A unit someone typed isn't made singular**: "1 books". The app knows the
   singular of the units it writes itself and of no other.
   `src/utils/connection.js#unitFor`. Run. iOS: the same.

The rest were found while that list was mended. They were outside it, and
nobody has decided on them.

Can lose or change something:

3. **The backend asks any address a group's member names.**
   `backend/lib/spaces.js` takes a host from a person's DID document and
   sends it a request, without asking that it is https or a public address,
   and `getSpaceCredential` waits for it with no limit of its own. Input: a
   group with a member whose document names an address inside the server's
   network. What comes back is read only as records. The consumer refuses
   such hosts already (`jetstream-consumer/src/hosts.js`). Read. Only once
   spaces are turned on. iOS uses the same backend.
4. **A write answered by a bare 404 is given up.** `trackerStore.js#retryable`
   takes every 4xx but 408 and 429 as the host's last word, so a server in
   front of it that says 404 while the host is away loses the write. The app
   says a change wasn't saved. Reading was mended (1.11); for a write, a 404
   can also mean that the host doesn't know the method. Read. iOS: the same
   (`Retryable.swift`).
5. **An agent's log drops the day's note.** The MCP server's `log`
   (`mcp/src/atproto.js`) writes the day's record new, with no note unless one
   is given, and the instructions in Settings' Agent access don't say to keep
   it. Read. iOS: the same instructions.
6. **A clock's category or note, changed after another device stopped it,
   starts it again** on the host: the write finds no clock there and puts its
   own. `trackerStore.js#setClockCategory`, `#setClockNote`. Input: a clock
   running, stopped on the phone, its category changed on a computer that
   hasn't loaded since. Read. iOS: the same.
7. **A host that says a missing record in other words** ("Not found", with
   `NotFound`) is never believed, so nobody there can make their first
   preferences, profile or check-ins. This is the price of 1.11.
   No host is known to answer so. `src/utils/recordNotFound.js`. Run. iOS:
   the same.
8. **What a connected tracker can't know past 4,000 records.** A count of
   first times (`distinct`) can count a value as new when it was first seen
   before those. Days that passed while a tracker was archived stay uncounted
   when they lie further back than one read reaches. Bring in past history
   has the same limit. Read. iOS: the same.
9. **"Count it another way" is remembered in memory only.** Reloaded before
   the count has run, days with nothing left to count stay, where the
   collection is past the 4,000. `trackerStore.js#_recount`. Read. iOS: the
   same (`recounts`).
10. **A long import works from the days it held at its start.** Disconnect and
    log by hand while it is still being queued, and that one day can be
    written over. Milliseconds wide. `trackerStore.js#syncConnectedTracker`.
    Read. iOS does it in one step.
11. **A change the browser wouldn't store goes with the page.** It is sent
    from memory (1.4), but switching accounts loads the page again, though it
    says that changes stay on the device. Read. iOS wasn't looked at.

Says or shows something wrong:

12. **One answer can turn spaces off for a day.** `spaceService.js#looksUnsupported`
    takes any 404 as a host without spaces. Read. iOS: the same.
13. **A handle can read as "no such account"** at sign-in when something in
    front of Bluesky's AppView answers 403 or 404.
    `src/services/identityService.js`. Read. iOS: the same.
14. **A Bluesky profile that couldn't be read reads as none** in Edit profile:
    no Import from Bluesky. `trackerService.js#loadBskyProfileRecord`. Read.
    iOS: the same. First run asks properly on both.
15. **Deleting a challenge leaves Groups twice in the history**, as a group
    did (3.6). `src/screens/challenge/Challenge.jsx`. Read.
16. **Leaving New group while Create is running** still opens the group when
    it is made. `src/screens/groups/NewGroup.jsx`. Read.
17. **"1,500" typed in a number reads as 1.5.** One comma is a decimal comma
    now, as it is on a phone set to German; "1,500" and "7,5" can't be told
    apart by looking. `src/utils/scale.js#typedNumber`. Run. iOS: the same.
18. **A goal's stepper keeps the plural beside 1** ("1 posts").
    `src/screens/tracker/settings/GoalFields.jsx`. Read. iOS: the same.
19. **A challenge's page is a point too wide** in a window 320 wide. Seen.
20. **A custom AppView that is down never falls back to Bluesky's.**
    `backend/api/oauth/proxy.js` takes the SDK's own code for "no answer" (1)
    as a status, so the fallback isn't tried and the reply is a 500. Read; the
    SDK isn't installed here, so it wasn't run.

21. **Friends' strip and Groups disagree at a challenge's edge.** On its last
    day after noon UTC the strip says "Ended" and Groups "Ends today"; the day
    before it starts, "Starts in 2 days" and "Starts tomorrow".
    `src/utils/friendsGroups.js#challengeEntries` counts from the moment,
    Groups by the day. Run (Los Angeles, London). iOS: the same, on purpose
    (I-38).
22. **"Add it to the your check-in"**, when joining a challenge with a check-in
    that has no name. `src/utils/groups.js#joinModel`. Run. iOS says "Add it to
    a check-in".

Only with a record the app never makes: a quick pick that adds to a
temperature in °F is stored as a temperature, so "+1" takes 17.22 °C off
(`trackerDraft.js#serializePresets`; run; iOS the same).

Tools and leftovers:

- `mcp/src/atproto.js` follows a cursor that comes round for ever.
- `check-home` fails one case in time zones far east of UTC, and
  `check-friends` one in Auckland (run, `TZ=Pacific/Auckland`): the fixture's
  day, not the app. `check-spaces`' "K2 flip" fails now and then on a busy
  machine.
- Nothing calls `src/hooks/useNumberEntry.js`, `clockOf` and `stampOf` in
  `src/utils/feedItem.js`, `paceWords` in `goalText.js`, or the `flair` that
  `useLeaderboard.js` works out.

## 2. Mended on 25 and 26 December 2026

By the numbers of the first list, so a reference to one still finds it. "iOS
was right" means it never had the fault, and nothing changed there.

**Could lose, change or show something it shouldn't**

- **1.1** A busy connected collection lost counted days. A read that stops at
  its limit takes nothing away and leaves the day it stopped in alone. Web
  `connection.js#reachedDay`, `trackerStore.js#syncConnectedTracker`; iOS
  `AutoEntryDiff.Cut`, `TrackerStore+Connections.swift`.
- **1.2** Disconnect during a history import connected the tracker again. The
  import stamps only the connection it was for. Web
  `#backfillConnectedTracker`; iOS the same function.
- **1.3** An auto-share with no connection was lost. The post waits in the
  share ledger and goes by itself that same day; a milestone is marked once
  its post is up, or the host has turned it down. Web `state/shareStore.js`,
  `trackerStore.js#sendWaitingShares`; iOS `ShareLedger`,
  `TrackerStore+AutoShare.swift`.
- **1.4** A change was lost when the browser couldn't store it. It is held in
  memory and sent. Web `state/outbox.js`; iOS was right.
- **1.5** A counter in a private space could start again from 0. A space's
  entries stay while their tracker does. Web `#mergeSpaceData`; iOS was right.
- **1.6** A running clock was thrown away, or ended by a device that had been
  offline. The host's clock is read before it is written, and its tracker's
  record too where this device never loaded it. Web `#yieldsToAnotherClock`,
  `#clockTracker`; iOS had the first half, `clockTracker` is new
  (`TrackerStore+ClockWrites.swift`).
- **1.7** Two devices answering one check-in at the same moment. The record is
  written over the version it was merged from, or read and merged again (I-122).
  Web `#putMergedOccurrence`; iOS `TrackerStore+Occurrences.swift`.
- **1.8** A check-in's record keeps 128 entries. Web `checkinFlowMerge.js`; iOS
  was right.
- **1.9** Signing out takes the challenge notes and the challenges read. Web
  `state/challengeDevice.js`; iOS was right.
- **1.10** Every picture is drawn again, so none carries where it was taken.
  Web `utils/images.js`; iOS was right.
- **1.11** Only a host that says a record isn't there is believed, never a bare
  404. Web `utils/recordNotFound.js`, `backend/lib/record-not-found.js`; iOS
  `XRPCError.isRecordNotFound`.
- **1.12** A host's page in place of an answer fails the read of a space, and a
  host that never finishes a list is given up after 8 s. `backend/lib/spaces.js`;
  iOS was right.
- **1.13** A stamp is later than every stamp found waiting. Web
  `trackerStore.js#addStamped`; iOS was right.
- **1.14** A write sent while a load is out stays on screen. Web
  `#_drainOutbox`; iOS was right.
- **1.15** Logging a day again keeps its note. Web `#logNumber`, `#stepCounter`;
  iOS `TrackerStore+Number.swift`.
- **1.16** A file chosen while the files are read joins the next read. Web
  `workoutImport.js#beginRead`; iOS was right.
- **1.17** Settings' Save writes only what was changed of each step. Web
  `trackerForm.js#mergeMilestones`; iOS the same function.
- **1.18** Save writes picks, the goal and targets at the precision the record
  is left with. Web `trackerForm.js#settleDraft`, `#lockedDraft`; iOS
  `TrackerForm+Save.swift`.
- **1.19** The log sheet keeps what is typed over midnight, on its day. Web
  `trackerPageLog.js#keptDay`; iOS was right.
- **1.20** An area's Undo works before the private parts are read. Web
  `trackerStore.js#_areaPartsTaken`; iOS `areaPartsTaken`.
- **1.21** A group that stops part way is gone on with, never made twice. Web
  `utils/groupMaking.js`; iOS was right.
- **1.22** A number too large to hold is named, not dropped. Web
  `dataset.js#unheldFigures`; iOS `DatasetSchema.unheldFigures`.

**Hung, or took very long**

- **2.1** A streak over Samoa's missing day ends. Web `dates.js#dayBefore`; iOS
  ended before, a day too long: `JSCalendar.dayBefore`.
- **2.2** A cursor that comes round, or isn't text, fails the read. Web
  `utils/eachCursor.js`, `backend/lib/spaces.js`; iOS was right.
- **2.3** An import gives up on a line that would take minutes. Web `route.js`;
  iOS was right.
- **2.4** A feed goes through your likes once. Web `engagement.js`; iOS was
  right.

**Said or showed something wrong**

- **3.1** A grouped "1.000" keeps its zeros. Web `readings.js` and four more;
  iOS was right.
- **3.2** A connected figure prints no 12:00 UTC; a friend's card says its day.
  Web `dates.js#isDayStamp`, `#isDayOnly`; iOS now for a friend's too.
- **3.3** A figure that couldn't be read is blank, with no bar, and in nobody
  else's bar. Web `groups.js#boardRows`; iOS `Groups.boardRows`.
- **3.4** "No trackers match" when every tracker is archived. Web
  `Trackers.jsx`; iOS was right.
- **3.5** The toast names who went in. Web `spacesView.js#addedWords`; iOS was
  right.
- **3.6** Deleting a group goes back once. Web `GroupPage.jsx`; iOS was right.
- **3.7** A match's sheet follows the stored result until you change it. Web
  `gameScorecard.js#followStored`; iOS was right.
- **3.8** A new step comes last. Web `project.js#nextStepOrder`; iOS
  `MilestoneOps.nextOrder`.
- **3.9** A removed step's Undo puts it where it was drawn. Web
  `useProjectSteps.js`; iOS was right.
- **3.10** "1 film", "1 post a week", for the units the app writes. Web
  `connection.js#unitFor`; iOS `Connections.unitFor`.
- **3.11** A count that failed is unknown, never "doesn't follow". Web
  `feedService.js`; iOS was right.
- **3.12** Someone you blocked leaves Home at once. Web `useHomeFriends.js`; iOS
  was right.
- **3.13** Someone you blocked reads "You blocked …", with Unblock, before your
  own records are read. Web `RemoteTracker.jsx`; iOS `RemoteTrackerModel`.
- **3.14** An unblock takes at once. Web `useChallengeBlocks.js#unblockAccount`;
  iOS was right.
- **3.15** A lookup that failed says so, with Try again; a 408 or 429 at sign-in
  is no "no such account". Web `useResolvedDid.js`, `identityService.js`; iOS
  `IdentityService.swift`.
- **3.16** Access given elsewhere is seen. Web `oauth-client-backend.js`; iOS was
  right.
- **3.17** An archived tracker isn't counted. Web `trackerStore.js`; iOS
  `TrackerStore+Connections.swift`.
- **3.18** An Undo keeps the list in order. Web `#restoreEntry`; iOS
  `inEntryOrder()`.
- **3.19** A group named later shows its name. Web `spaceStore.js`; iOS was right.
- **3.20** What a host serves is kept for each account. Web `spaceService.js`;
  iOS was right.
- **3.21** "Pace per 100 m". Web `metricForm.js#paceLegend`; iOS was right.
- **3.22** A rating column's From and To are fixed with its type. Web
  `FieldsEditor.jsx`; iOS the column editor and Save.
- **3.23** A badge looks the same on a profile and on You. Web
  `youSettings.js#wornBadge`; iOS was right.
- **3.24** `/s?to=//` lands on Home. `api/share.js`; iOS makes no such link.
- **3.25** A target that would be stored as 0, or a part of a thing counted
  whole, is refused. Web `groups.js#targetProblem`, `challengeEdit.js`; iOS
  `GroupsDraft`, `ChallengeEdit`.
- **3.26** A formula in a note is text in the CSV. Web `exportData.js`; iOS
  `ExportData.swift`.
- **3.27** "A book" or "A film" titles a sheet whose record is gone. Web and iOS,
  the libraries' words.
- **3.28**, **3.29** A group's challenge has one copy, and a read that missed a
  member keeps what it had. Web `useChallengeRecord.js`,
  `useGroupsChallenges.js`; iOS was right (C-247).
- **Layout**: the ten small ones, on the web; iOS had only the old shape of an
  area's loading page (`BootShape.area`).

**Section 4**, records the app never makes: all of it. iOS changed for a day
that names no date, a match scored by its rounds, a goal that counts entries
(the precision), `goalLineFor`, `reviewFor`, `onShelfWords` and the rating's
toast. The web has iOS's limits on what a stranger wrote now
(`src/utils/foreign.js`, C-240), and never posts about a private column's goal
(C-243).

**Section 5**, the clock in the benches: every script passes with the clock in
2027 and in 2028. **Section 6**, goals, books and films: all but the half in 1
above; iOS changed for a connected amount's picks, the libraries' offline words
and buttons, a film from Want to watch, the refusals' words, the dropped quick
picks and the toast. **Section 7**, comments and descriptions: all; iOS gave up
its copy of the old tagline. **Section 8**, the harness: both.

Found on the way and mended on both: **a decimal comma** ("7,5") was left out of
a form's row, a past match and a challenge's target without a word
(`scale.js#typedNumber`; `typedNumber` in `JSCoercion.swift`). A row already
logged without its figure looks like one logged with none, so nothing stored was
changed. On iOS alone: a number still being typed was lost by Save and Create
(`FirstResponder.endTyping`).

Not faults, but worth knowing: the share ledger stays on the device after a
sign-out, since without it a milestone would be posted twice, so a post still
due goes when the same account signs in again that day; and an animated picture
keeps its first frame.

## Looked at and left out

Wrong in the code, but nothing in the app calls it (the benches may), so it
was left:

- `src/utils/spec.js` (`parseSpec`, `serializeSpec`) with `goalText.js`
  (`goalLine`) and `trackerDraft.js` (`specReadBack`): a goal written as spec
  text and read back loses `current`, `countFrom`, `startDate` and its
  checkpoints, so a total over a period becomes one counting every entry; the
  grammar lists only `[overall]`, and the header names neither as lossy. A
  `by` date is written as local midnight. Owner question I-109 (05 §2.8.4).
- `goalText.js` (`specLine`, `goalWords`): a count goal on a measured number
  tracker reads "Reach 20 km", from `trackerSettings.js#goalMeasure` (04
  §2.10.5).
- `dataset.js` (`weeklyVolume`): the week after the clocks go forward counts
  eight days. A metric's week is `trackerMetrics.js#metricWindow`'s, which
  doesn't.
- `trackerStore.js` (`reorderCheckinTrackers`) throws on a check-in whose
  `trackers` isn't a list.
- `trackerService.js`'s own `updateTracker` and `mutateProject` write over an
  answer with no value: the store writes through its outbox.

Not a fault, on a second look:

- `trackerStore.js#importBskyProfile` has no guard on the account after its
  read, but every way to change account loads a new page, which ends it.
- `LogSheet.jsx` never reads `editTimeEntry`'s answer, but the sheet can't send
  what it refuses.
- `useFeed.js` keeps its cards when a read fails, but Friends draws a feed of
  its own for each tab, so All's never stay under Following.
- `feedService.js` can't filter an off-your-profile column when the tracker's
  read fails, but a card with no tracker prints none of its columns.
- `boardTiles.js` says "next undefined" for a step with no title, but only a
  tracker settings' preview reads it, and the draft there has named the step
  "Milestone". Its linked limit goals read the `now` it is given.
- `feedService.js#excludeAuthors` doesn't quote DIDs, and a DID can't hold a
  comma.
- A match scored by its rounds has no result worked out: the count is the same
  for both sides, so it would only ever be a draw.
