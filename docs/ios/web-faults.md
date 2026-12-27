# Web faults

Faults in the web app, its backend, its tools and its preview harness that
turned up while the iOS app was built, from 18 to 26 December 2026. They were
mended on both sides in three rounds, on 25 and 26 December, and each mend was
read and tried again by someone else. First what is still a fault, with why it
is left; then what was mended. A letter or a number keeps its meaning, so a
reference to one still finds it.

**The web's fixes are not deployed.** They are on two branches: the one
the iOS app is on, and `claude/web-faults`, which has them without Delete
account, 79 commits over `main` at `a39f2b7d`. Both are on GitHub, and neither is
merged; `claude/web-faults` can go out by itself, with no SQL. The
backend changed with them, and has one package fewer: run `npm ci` in
`backend/`, and deploy it with the web app. So did the MCP server: start it
again where you run it.

A change that alters what a spec in `docs/ios/port/` quotes should be carried
into that spec. **Run**: seen in Node, a browser or the simulator, with the
input given. **Read**: followed through the code. "iOS: the same" means both
apps have the fault, so mend both.

## 1. Still a fault

### Waiting for a decision

- **A. A connection set up by hand that counts Bookhive's finished books or
  Popfeed's films** opens in its settings as a Books or Films tracker, with no
  Disconnect. `src/utils/library.js#libraryOf`. Run. iOS: the same (14 §11 item
  3). *Left:* its record can't say how it was made, so telling the two apart
  needs a new field in the lexicon.
- **D. A group's member whose host is at a port other than 443** reads as one
  whose host didn't answer, and the group's page says someone may be missing.
  `backend/lib/hosts.js`. Run. iOS uses the same backend. *Left:* with any port
  allowed, an account could have the server knock at any port of any address.
  Your own host may be at any port.
- **P. Two sets of digits, where a region has its own** (Egypt, Iran,
  Bangladesh and others). Figures print in the region's digits; counts,
  durations and times inside a sentence ("6 to go", "1h 06m", "07:12") stay in
  0 to 9. And two of the region's numbers with no word between them are drawn
  from the right, so 3×8 stands as 8×3, as do two columns of a form with no
  units. Run. iOS: the same. *Left:* one choice ends both, every figure in 0 to
  9 with the region's comma and point (`numberingSystem: 'latn'`), and it
  changes what those readers have always seen for whole numbers (I-28).

### Left for good reasons

- **B. A unit someone typed isn't made singular**: "1 books".
  `src/utils/connection.js#unitFor`. Run. iOS: the same. *Left:* the app knows
  the singular of the units it writes itself and of no other.
- **C. What a connected tracker can't know past 4,000 records**, where a read
  stops. A count of first times (`distinct`) can count a value as new when it
  was first seen before those; days that passed while a tracker was archived
  stay uncounted when they lie further back than one read reaches; Bring in past
  history has the same limit. Read. iOS: the same. *Left:* a read has to stop
  somewhere, and the record has nowhere to say where it stopped.
- **E. A moving time typed "52,10" isn't read**, where every other number takes
  a decimal comma. The field says what it takes and the row waits.
  `src/utils/workout.js#parseMoving`. Run. iOS: the same. *Left:* it could be
  52:10, or 52 minutes and a tenth.
- **F. Closing the tab in Safari on an iPhone or iPad** loses a change the
  browser couldn't store, unsaid. Everywhere else the browser asks, once the
  page has been touched. Believed, not tried on a device. *Left:* that browser
  has no such question (`beforeunload`). iOS can end the app at any time.
- **H. A clock cancelled on another device can start again** here, when the
  answer to its start was lost. `trackerStore.js#resolveClock`. Read. iOS: the
  same. *Left:* a clock that was stopped has its session to go by (C-273); one
  that was cancelled leaves nothing.
- **K. A host with words of its own for a missing record** is asked for the list
  it is missing from (7). If its one page comes with a cursor, the read still
  counts as failed, so nobody there can make their first preferences.
  `src/utils/recordNotFound.js#isRecordMissing`. Run. iOS: the same. *Left:* no
  host is known to answer so.
- **L. Two readers still take an answer with no record in it for none**: someone
  else's page (`didResolver.js#getRecordFromPds`) and a check-in's merge
  (`trackerStore.js#mergedOccurrence`). Read. iOS was right. *Left:* no host is
  known to answer so, nothing is written from the first, and the second doesn't
  write over a record it wasn't shown.
- **O. After a reload, a deleted record's page can still be behind Back.** It
  says the record isn't there. `app/nav.js#useLeaveRecord`. Read. iOS was right.
  *Left:* the page would have to remember its history across a reload.
- **Q. "Couldn’t queue an offline change."**, up since the change was made, can
  still be there when someone signs out in the next few seconds. Read. iOS: the
  same. *Left:* it is true, and it goes by itself.
- **R. The levels view takes a progress row's `unknown`** before a real handle
  (`sql/023_game_substrate.sql`). Both apps read it as none now, so the name
  falls to the profile's handle or the DID. Read. *Left:* it takes a migration
  on the live database.

Small, in the words:

- **S. Two full stops** where a sentence ends in a date whose month is
  shortened: "due 27. Okt.." and "on pace for 27. Dez.." in German. Run. iOS:
  the same. *Left:* the meaning is there, and mending it touches every sentence
  that ends in a date.
- **T. An American comma in every region**: "about 5,000 records an hour" while
  an account is being deleted (both apps); on iOS alone, Siri's "3,000
  characters" and Books' and Films' "Only your latest 4,000 show here." Read.
  *Left:* three sentences few people meet, and the first one's web half isn't on
  `claude/web-faults`.
- **U. A second press can be taken for an answer** if the page or the app stands
  still for about half a second just as words like "Sign out again to discard
  it." come up, since the press is timed when it is heard. "Sign out?" can also
  change what it says while it is up, when a change stops being storable in that
  moment, and isn't timed again. Read. iOS: the same for the words. *Left:* rare, and to time
  every change of words would hold the button back each time a change syncs.

### Looked at and left out

Wrong in the code, but nothing in the app calls it (the checks may), so nobody
meets it:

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

## 2. Mended on 25 and 26 December 2026

*Both*: mended in both apps. *Web*: iOS never had it. A C- number is the ruling
in `port/00-conventions.md` §7 that says what holds now.

### The last round

By the letters the faults had in this file until then.

- **F** A change the browser couldn't store went, unsaid, with a trip to another
  site or the tab. The trip sends it first or asks; closing the tab gets the
  browser's own question. Web: `useAuth.js#mayLeave`, `outbox.js#losesUntold`.
- **G** Two tabs forgot what only the device knows, and so did a full storage.
  It has a key of its own, `tracker-only-here-<did>`; the rest of the snapshot
  is a copy of the host. Web.
- **H** A clock stopped elsewhere started again. Both, C-273.
- **I** A past match kept no score when only theirs was typed. It asks for
  yours. Both, C-271.
- **J**, **M** An agent's log wrote over a change of the same moment, and a kind
  that didn't load read as empty. It writes over the version it read
  (`swapRecord`) or says why not. The MCP server; Agent access says so too.
- **L** An answer with no record in it read as no Bluesky profile, and lost a
  clock its time. Web.
- **N** "Fill in Weight" of a weight that was there. "Weight needs a number,
  like 12 or 7.5." Both, C-271.
- **O** A deleted tracker's or area's page stayed behind Back. Web, C-270.
- **P** Two ways to write a number on one screen. A figure is in its reader's
  signs, a post in American English, a clock in 0 to 9. Both, C-274.
- **Q** A toast repeated what the leaving question had just said. Both, C-241.
- **R** "@unknown" for an account whose handle the index can't confirm. Both,
  C-240.
- `@atproto/identity`, and what only the checks called in `readings.js` and
  `challengeView.js`, are gone.

And some with no letter, met on the same day:

- A double click answered the question it had opened: a change was discarded
  unread, and in Accounts one on Sign out went on to the next account. On iOS
  one on Next agreed to copy from Apple Health. Both, C-275.
- On a phone a toast lay over the landing's legal links; a sheet's last row had
  its focus ring cut off. Web.
- iOS alone: at a switch of accounts, reads went out as the next one (C-128); a
  digit typed quickly in Arabic was lost (C-272).
- On the app's branch only, since it needs Delete account: "Go on without them"
  forgotten by Try again (iOS), and the index stored a handle nobody had
  confirmed (`docs/design/account-deletion.md` §11.4).

### The second round

By the numbers of its list, 3 to 22 (1 and 2 are A and B, 8 is C).

- **3** The backend asked any address an account names. `backend/lib/hosts.js`
  is the one way to a host now. Server.
- **4** A write was given up when a server in front of the host answered. Both,
  C-259.
- **5** An agent's log dropped the day's note. The MCP server; Agent access.
- **6** A clock's category or note started a stopped clock again. Both, C-260.
- **7** A host with its own words for a missing record was never believed. Both,
  C-263.
- **9** "Count it another way" was forgotten by a reload. Both, C-261.
- **10** A long import wrote over a day logged meanwhile. Web.
- **11** Signing out and switching said nothing of a change the browser wouldn't
  store. Both, C-262.
- **12** One bare 404 turned spaces off for a day. Both, C-264.
- **13** A handle read as "no such account" when the AppView was out of reach.
  Both, C-265.
- **14** A Bluesky profile that couldn't be read read as none. Both.
- **15** Deleting a challenge left Groups twice in the history. Both, C-270.
- **16** A group opened though you had left the page that made it. Both, C-269.
- **17** "1,500" read as 1.5. Both, C-266, C-271.
- **18** "1 posts" beside a goal's stepper. Both.
- **19** A challenge's page was a point too wide at 320. Web.
- **20** A custom AppView that was down never fell back to Bluesky's. Server.
- **21** Friends' strip and Home's card disagreed with Groups at a challenge's
  edge. Both, C-267.
- **22** "Add it to the your check-in". Web.
- A quick pick that adds to a temperature in °F was stored as a temperature.
  Both, C-268.

### The first round

By the numbers of its list.

**Lost, changed or showed something it shouldn't**

- **1.1** A busy connected collection lost counted days. Both, C-249.
- **1.2** Disconnect during a history import connected the tracker again. Both.
- **1.3** An auto-share with no connection was lost. It goes later that day, a
  sign-out and back in between too. Both.
- **1.4** A change was lost when the browser couldn't store it. Web.
- **1.5** A counter in a private space could start again from 0. Web.
- **1.6** A running clock was thrown away when its tracker hadn't been read.
  Both.
- **1.7** Two devices answering one check-in at the same moment lost an answer.
  Both (I-122).
- **1.8** A check-in's record kept 64 of its entries, where it may hold 128.
  Web.
- **1.9** Signing out left challenge notes, and the challenges read, on the
  device. Web.
- **1.10** A small photo carried where it was taken. Each is drawn again, so an
  animated one keeps its first frame. Web.
- **1.11** A bare 404 read as "no such record". Both.
- **1.12** A host's page in place of an answer emptied a space. Server.
- **1.13** A private value could stay behind when the clock was set back. Web.
- **1.14** A write sent while a load was out was undone on screen. Web.
- **1.15** Logging a day again dropped its note. Both.
- **1.16** A file chosen while others were read was left off the list. Web.
- **1.17** Settings' Save unlinked a step linked meanwhile. Both.
- **1.18** A quick pick could be saved ten times too large. Both.
- **1.19** Midnight wiped a log sheet half filled in. Web.
- **1.20** An area's Undo was refused before its private part was read. Both.
- **1.21** A group that stopped part way was left behind, and a second made.
  Web.
- **1.22** A number too large to hold was written as nothing. Both.

**Hung, or took very long**

- **2.1** A streak over Samoa's missing day never ended; on iOS it was a day too
  long. Both.
- **2.2** A cursor that comes round was followed for ever. Web and server.
- **2.3** An import of a line that zigzags took a minute. Web.
- **2.4** A feed went through all your likes for each entry. Web.

**Said or showed something wrong**

- **3.1** A thousand read as one where "." groups. Web.
- **3.2** A connected tracker said it was logged at 12:00 UTC. Both.
- **3.3** A member whose figure couldn't be read read "0". Both, C-252.
- **3.4** "No trackers yet" when every tracker is archived and none matches. Web.
- **3.5** The toast after adding people named one who had been refused. Web.
- **3.6** Deleting a group left Groups twice in the history. Web.
- **3.7** A match's sheet kept an old result. Web.
- **3.8** A new step could be drawn before the last one. Both.
- **3.9** A removed step's Undo could put it somewhere else. Web.
- **3.10** "1 films", for the units the app writes. Both.
- **3.11** One failed read shut likes and replies until a reload. Web.
- **3.12** Someone you blocked could stay on Home. Web.
- **3.13** Someone you blocked read "This tracker isn’t available", with no
  Unblock. Both.
- **3.14** An unblock could seem not to take. Web.
- **3.15** A handle whose lookup failed read as an account that is gone. Both.
- **3.16** "Let … save to Bookhive" stayed after access was given. Web.
- **3.17** An archived tracker went on being counted. Both.
- **3.18** An Undo could leave a list out of order. Both.
- **3.19** A group named later never showed its name. Web.
- **3.20** One account's answer about spaces was used for the next. Web.
- **3.21** "Pace per m" where a swim's figures are per 100 m. Web.
- **3.22** A rating column's From and To could change under stored rows. Both.
- **3.23** A badge looked different on a profile and on You. Web.
- **3.24** `/s?to=//` answered 500. `api/share.js`.
- **3.25** A target that would be stored as 0 was taken. Both.
- **3.26** A formula in a note ran in the CSV. Both.
- **3.27** A sheet whose record is gone was titled "Add a book". Both.
- **3.28**, **3.29** A group's challenge stayed as first read, and was dropped
  when its member couldn't be read. Web, C-247.
- **Layout**: ten small ones. Web.

**The rest**: records the app never makes (section 4: a day that names no date,
what a stranger wrote too long, C-240, C-253), the clock in the checks (5),
goals, books and films (6, all but A), comments (7) and the harness (8). Met on
the way, both: a decimal comma was left out of a form's row without a word
(17). A row logged without its figure before then looks like one logged with
none, so nothing stored was changed. iOS alone: Save lost a number still being
typed (C-254).
