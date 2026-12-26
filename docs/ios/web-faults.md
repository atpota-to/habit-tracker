# Web faults

Faults in the web app, its backend, its tools and its preview harness that
turned up while the iOS app was built, from 18 to 26 December 2026. They were
mended on both sides in two rounds: the list of 25 December on the 25th and
26th, and what that turned up on the 26th. Each mend was read and tried again
by someone else. What is still a fault comes first and has letters, so that no
number means two things; then what was mended, by the numbers of the two lists.

**The web's fixes are not deployed.** They are on two local branches: the one
the iOS app is on, and `claude/web-faults`, which has them without Delete
account, 57 commits over `main` at `a39f2b7d`. Nothing has been pushed. The
backend changed too (1.11, 1.12, 2.2, 3, 4 and 20 below), so deploy it with the
web app. So did the MCP server (5).

A change that alters what a spec in `docs/ios/port/` quotes should be carried
into that spec. How an entry was checked: **run** (in Node, with the input
given) or **read** (followed through the code). "iOS: the same" means both
apps have the fault, so mend both.

## 1. Still a fault

Left on purpose:

- **A. A connection set up by hand that counts Bookhive's finished books or
  Popfeed's films** opens in its settings as a Books or Films tracker, with no
  Disconnect. Its record can't say how it was made, so telling the two apart
  needs a new field in the lexicon. New tracker keeps From another app's form
  (C-256). `src/utils/library.js#libraryOf`. Run. iOS: the same (14 §11 item
  3).
- **B. A unit someone typed isn't made singular**: "1 books". The app knows the
  singular of the units it writes itself and of no other.
  `src/utils/connection.js#unitFor`. Run. iOS: the same.
- **C. What a connected tracker can't know past 4,000 records**, where a read
  stops. A count of first times (`distinct`) can count a value as new when it
  was first seen before those. Days that passed while a tracker was archived
  stay uncounted when they lie further back than one read reaches. Bring in
  past history has the same limit. Read. iOS: the same.
- **D. A group's member whose host is at a port other than 443** reads as one
  whose host didn't answer, and the group's page says someone may be missing.
  With any port allowed, an account could have the server knock at any port of
  any address. Your own host may be at any port. `backend/lib/hosts.js`. Run.
  iOS uses the same backend.
- **E. A moving time typed "52,10" isn't read**, where every other number takes
  a decimal comma: it could be 52:10, or 52 minutes and a tenth. The field says
  what it takes and the row waits. `src/utils/workout.js#parseMoving`. Run. iOS:
  the same.

The rest were found while the two lists were mended. Nobody has decided on
them.

Can lose or change something:

- **F. A change this browser couldn't store goes with the page, unsaid**, when
  what leaves it is the trip to a host for write access, a trip to Stripe,
  signing in again after the session ran out, or closing the tab. Signing out,
  switching accounts and the app's own update ask or wait now (11).
  `oauth-client-backend.js#requestAccess`. Read. iOS has no such trip, but iOS
  can end the app at any time.
- **G. Two tabs save over each other's snapshot**, each writing the whole of
  it, so what one had still to count another way (9) can be forgotten until
  someone asks again. `trackerStore.js#persist`. Read. iOS has one.
- **H. A stopped clock can start again.** A clock's start reaches the host but
  its answer is lost; another device stops that clock; the start is sent again
  and puts it back. No time is lost: the stop's session is there, and stopping
  once more brings up the double stop. `trackerStore.js#yieldsToAnotherClock`.
  Run. iOS: the same.
- **I. A past match with only "Their score" typed**, and a result chosen, is
  saved without that score. `gameScorecard.js#pastRounds`. Run. iOS: the same.
- **J. An agent's log can write over a change made in the same moment.** The
  MCP server reads the day, then writes it, and names no version.
  `mcp/src/atproto.js#log`. Read.

Says or shows something wrong:

- **K. A host with words of its own for a missing record** is asked for the
  list it is missing from (7). If its one page comes with a cursor, the read
  still counts as failed, so nobody there can make their first preferences. No
  host is known to answer so. `src/utils/recordNotFound.js#isRecordMissing`.
  Run. iOS: the same.
- **L. First run takes an answer with no record in it for "no Bluesky
  profile".** `firstRunProfile.js#probeBskyProfile`. Read. iOS says it failed.
- **M. The MCP server reads a collection that didn't load as empty**, in
  `list_trackers` and in `log`'s search for a tracker by its name.
  `mcp/src/atproto.js#listTrackers`. Read.
- **N. "Fill in Weight to log this row."** is also what is said of a weight that
  is there and can't be read. `src/screens/log/LogBodies.jsx`. Read. iOS: the
  same.
- **O. A deleted area leaves Trackers twice in the history** when it was opened
  from there, and a deleted tracker leaves its page behind Back.
  `src/screens/area/Area.jsx`,
  `src/screens/tracker/settings/MoreSection.jsx`. Read. iOS was right.
- **P. Two ways to write a number on one screen.** In a German browser an
  amount reads "2,9 km" and a measured one "5.9 km"; in Arabic two sets of
  digits meet. `format.js#formatNum`, `units.js#formatNumberIn`. Run. iOS: the
  same (C-31, C-159).
- **Q. "Couldn’t queue an offline change."** can come up beside the sign-out
  question that says the same. Read.
- **R. "@unknown".** The index writes `unknown` for an account whose handle it
  can't confirm, and both apps print it as a handle; the levels view takes a
  progress row's `unknown` before a real one (`sql/023_game_substrate.sql`).
  Read. iOS: the same.

Tools and leftovers:

- Nothing asks for `@atproto/identity` in `backend/package.json` any more;
  taking it out needs the lock file made again.
- Only the checks call `pickerBounds`, `nextCeiling` and `numberWrite` in
  `src/utils/readings.js`, and `fmtDate`, `windowText`, `whenText` and
  `challengeWindow` in `src/utils/challengeView.js`; their Swift copies too.

## 2. Mended on 25 and 26 December 2026

"iOS was right" means it never had the fault, and nothing changed there.

### The second round

By the numbers of the list it was made from, 3 to 22 (1 and 2 are A and B
above, 8 is C).

**Could lose or change something**

- **3** The backend asked any address an account names. `backend/lib/hosts.js`
  is the one way to such a host now: https, a public address looked at as the
  connection is made, no redirect, 10 MB and a time limit. A group's whole read
  has 25 s. Server only.
- **4** A write was given up when a server in front of the host answered. Only
  the host's own word drops one: a 4xx with no name (a bare 404, 401, 402, 403)
  waits with the parts that follow it, the rest goes on, and three in a row end
  the pass. Web `trackerStore.js#isUnclear`, `utils/unclearAnswer.js`,
  `backend/lib/unclear-answer.js`; iOS `Retryable.swift`, C-259.
- **5** An agent's log dropped the day's note. The MCP server reads the day
  first and keeps it, and Agent access says to. `mcp/src/atproto.js`,
  `agentInstructions.js`; iOS `AgentInstructions.swift`.
- **6** A clock's category or note started a stopped clock again. It is written
  over the clock it was chosen for, or not at all. Web `#putClockChange`; iOS
  `TrackerStore+ClockWrites.swift`, C-260.
- **7** A host with its own words for a missing record was never believed. After
  a 404 that doesn't say, one page of the list settles it (K is what is left).
  Web `recordNotFound.js#isRecordMissing`; iOS `XRPCError.swift`, C-263.
- **9** "Count it another way" was forgotten by a reload. It is in the snapshot.
  Web `#_recount`; iOS `StoreSnapshot.recount`, C-261.
- **10** A long import could write over a day logged by hand meanwhile. Its days
  are worked out again after each wait. Web `#syncConnectedTracker`; iOS was
  right.
- **11** A change the browser wouldn't store went with the page. Signing out,
  switching accounts and the error page's Reload say so first (F is what is
  left). Web `useAuth.js#changesLeft`, `outbox.js#countUnstored`; iOS asks the
  same, C-262.

**Said or showed something wrong**

- **12** One bare 404 turned spaces off for a day. Only a host that says so in
  name or words does. Web `spaceService.js#doesntKnowSpaces`; iOS the same
  function, C-264.
- **13** A handle read as "no such account" when something in front of the
  AppView refused. Web `signInIdentity.js#saysNoAccount`; iOS the same function,
  C-265.
- **14** A Bluesky profile that couldn't be read read as none. Edit profile says
  so, with Try again. Web `useProfileDraft.js`; iOS `ProfileDraftModel.swift`.
- **15** Deleting a challenge left Groups twice in the history. Both apps go back
  to where it was opened from now. Web `nav.js#useGoBack`; iOS
  `AppRouter.goBack(fallback:)`, C-270.
- **16** A group opened though you had left the page that made it. Web
  `nav.js#pageHere`; iOS `AppRouter.pageHere()`, C-269.
- **17** "1,500" read as 1.5. What is typed is read as its reader writes it, the
  viewer's own digits too, and what can't be read holds the save instead of
  being left out of it. Web `scale.js#typedNumber`; iOS `TypedNumber.swift`,
  C-266, C-271.
- **18** "1 posts" beside a goal's stepper. Web `goalForm.js#goalUnit`; iOS
  `GoalFormModel.goalUnit`.
- **19** A challenge's page was a point too wide at 320. Web
  `BackLink.module.css`.
- **20** A custom AppView that was down never fell back to Bluesky's.
  `backend/lib/xrpc-status.js`. Server only.
- **21** Friends' strip and Home's card disagreed with Groups at a challenge's
  edge. Both say Groups' words. Web `groups.js#phaseOf`; iOS `Groups.phaseOf`,
  C-267 (I-38).
- **22** "Add it to the your check-in". Web `groups.js#joinModel`; iOS was right.
- A quick pick that adds to a temperature in °F was stored as a temperature. Web
  `figureHelpers.js#pickReading`; iOS `FigureHelpers.pickReading`, C-268.

Tools: the MCP server ends on a cursor that comes round; `check-home` and
`check-friends` pass in every time zone tried, and `check-spaces`' "K2 flip"
beside twelve busy programs; the code nothing called is gone.

Found on the way and mended. On the web: a double click could answer the
question it had just opened, so an answer that can't be undone counts once it
has been up for 0.6 s (`ui/Sheet.jsx`, `utils/readFirst.js`); on a phone a toast
lay over the landing's legal links; the last row of a sheet had its focus ring
cut off. On iOS: a digit typed quickly in Arabic was lost
(`TypedNumber.cleaned`).

### The first round

By the numbers of the first list, so that a reference to one still finds it.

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
2027 and in 2028. **Section 6**, goals, books and films: all but A above; iOS
changed for a connected amount's picks, the libraries' offline words and
buttons, a film from Want to watch, the refusals' words, the dropped quick picks
and the toast. **Section 7**, comments and descriptions: all; iOS gave up
its copy of the old tagline. **Section 8**, the harness: both.

Found on the way and mended on both: **a decimal comma** ("7,5") was left out of
a form's row, a past match and a challenge's target without a word
(`typedNumber`; the second round's 17 reads every number so). A row already
logged without its figure looks like one logged with none, so nothing stored was
changed. On iOS alone: a number still being typed was lost by Save and Create
(`FirstResponder.endTyping`).

### Not faults, but worth knowing

- "1.255" typed in German in a field of two places is 1255, as German groups
  its thousands. The app fills such a field with two places at most, so only
  someone who typed three gets it (04 §2.12.1).
- The share ledger stays on the device after a sign-out, since without it a
  milestone would be posted twice, so a post still due goes when the same
  account signs in again that day.
- An animated picture keeps its first frame.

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
