# Web faults

Faults in the web app, its backend, its tools and its preview harness that
turned up while the iOS app was built, from 18 December 2026 on. Most were
mended on both sides in three rounds, on 25 and 26 December, and each mend was
read and tried again by someone else; two in the backend followed with the
groups, on 28 December, three on the 31st (one in a connection's paths, one
in a challenge's rule, and one that went with the helper it was in) and one
on 1 January 2027, in a moderator's lists. First what
is still a fault, with why it
is left; then what was mended. A letter or a number keeps its meaning, so a
reference to one still finds it.

**The web's fixes are live**: #183 took them to `main` on 27 December 2026, and
the web app and the backend deployed from it. The consumer's, the index's
handles, is live since the 29th (§2, "With Delete account"; README, "Yours to
do, in order", 4). The backend has one package fewer: run `npm ci` in `backend/`. The MCP server changed too: start it again
where you run it.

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

### Mended in the web, not yet in the iOS app

- **AY. A private part made on another device while this one reads is
  deleted.** A load reads the parts after the trackers and folders they name.
  A form with a private column and its first row, or an area with a private
  tracker, made elsewhere in between has its part read and not its tracker or
  folder, and the load's sweep deletes the part as one whose tracker is gone:
  the private value, or the area's private trackers and order, is lost. Run,
  web; read, iOS: `TrackerStore+Load.swift`, `goneParts` and
  `goneFolderParts`. In the web a part is now deleted only when a load begun
  after the one that found it so finds it so again
  (`src/state/trackerStore.js#stillGone`, `check-sync`).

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

- **W. A new order of a group's rules cuts their text.** Every rule whose place
  changes is written again, with at most 2,000 characters of its text
  (`atgroups.js#ruleRecord`), though up to 3,000 are read and shown. Run. iOS:
  the same. *Left:* a rule that long was written elsewhere, and only its end
  goes.
- **Y. A private group read only in part is said to be whole.** When a read of
  the list a group publishes fails, those in it are told "Only the group’s owner
  can see who’s in it." and a list already there goes
  (`spaceStore.js#loadMembers`); and a group whose maker's host didn't answer
  takes a challenge's name, or none, until the app is opened again
  (`spaceService.js#loadSpaceLabel` doesn't read `partial`). Run. iOS was right.
  *Left:* the next read, or the next launch, puts it right.
- **Z. The preview harness's host takes what a real one refuses**: a space
  nobody made, someone else's repo, a collection the space's type doesn't
  declare, a key it doesn't take; and a deleted space's records stay.
  `scripts/preview/shoot.mjs`. Read. iOS was right (`PreviewTransport.swift`).
  *Left:* it is a tool, and it hides a slip rather than making one.
- **AA. An invite whose end is no date never runs out**
  (`atgroups.js#invitesFrom`). Run. iOS was right: it counts as over. *Left:*
  the spec allows nothing but a date there, and the group's host refuses an
  invite that is over.
- **AB. A group whose own host went quiet reads as an empty one.** Its profile
  and its roster are taken from an answer marked `partial`, so the page shows no
  name and no members, says it was read, and that is kept for the next launch;
  and Set up tracking, asked then, makes the group a second space
  (`groupStore.js#loadProfile`, `#loadRoster`, `#setUpTracking`). Read. iOS was
  right. *Left:* the host has to answer for the group's credential and then not
  for its records, and the next read puts all but the second space right.
- **AC. An invite dated years ahead hides every notification until then**, once
  they are marked read: the group that sends it writes its date, and what is
  read is everything up to the newest row (`notificationStore.js#markAllRead`).
  Run as far as the row, read from there. iOS was right (00 C-292). *Left:* it
  takes a group that means harm, and clearing the site's data ends it.
- **AD. Friends' strip calls an Atmosphere Group "A private group"**, with no
  picture: it lists the space the group keeps its trackers in and asks that space
  for a name, which it doesn't have (`useFriendsGroups.js`). New tracker's Which
  space says "A group" for the same reason (`useCreateTracker.js`). Read. iOS was
  right (00 C-294). *Left:* the group's own page and its list name it, and what
  is made there goes to the right place.
- **AE. New group opens on the private form when its host is slow or quiet.**
  Asked for a group of its own (`?kind=own`), it shows the private group's form
  until the host has said where groups can be made, then swaps it under whoever
  was typing; and a host that didn't answer once is taken for none until the page
  is loaded again (`NewGroup.jsx`, `groupStore.js#loadHost`). Read. iOS was right
  (00 C-294). *Left:* what was typed is kept, and a reload asks again.
- **AF. Of two people running a group, the last to save puts back what the other
  changed.** What the page last read is written whole: a member's roles, taken
  off them elsewhere, come back with another box ticked, and someone who left is
  put back in; a role gets back the permissions it lost; the details, a rule, and
  every rule a new order touches, go back to the words this page had; a role made
  with a name taken since goes over that one; and letting in someone already in
  takes the roles they were given (`groupStore.js#setRoles`, `#saveRole`,
  `#saveGroupProfile`, `#saveRule`, `#setRuleOrder`, `#admit`). Who takes part is
  read again first, but every role is written: one that another app lets only
  read loses that, or gets to write (`atgroups.js#withRolesTakingPart`, which
  `check-atgroups` holds to it). The last one run, the rest read. iOS was the
  same, and is mended (00 C-297). *Left:* it takes two admins with the same page
  open, and `check-atgroups` holds `withRolesTakingPart` to what it does, so the
  two change together.
- **AG. A group can get two spaces for its trackers.** Set up tracking goes by
  the roster the page holds, so two admins who press it make one each, as does
  one who presses it again while the one that follows signing in as the group is
  still being made (`groupStore.js#setUpTracking`). Read. iOS had the second of
  the two, and is mended. *Left:* the app reads the oldest, so nothing kept there
  is lost, only what was begun in the other.
- **AH. A request to join is forgotten when the group's list couldn't be read.**
  Let in meanwhile, the host has no request any more, and the page takes that for
  turned down; nobody is told they are in, or puts them in, until they open the
  group and confirm (`groupStore.js#loadGroup`). Read. iOS was the same, and is
  mended. *Left:* the group's page still offers to confirm it.
- **AI. An invite goes when the list it is on doesn't answer.** One sent before
  there was an inbox is only on the group host's own list, the others only in the
  inbox; where one of the two fails, the other's answer stands for both
  (`groupStore.js#refreshGroups`). Read. iOS had the first half, and is mended.
  *Left:* the next read brings it back.
- **AJ. A group's website that is no web address is lost** at the next save of its
  details, whatever was changed: it is shown as none, and what is shown is
  written (`atgroups.js#profileOf`, `#aboutRecord`). Run ("crew.example"). iOS was
  the same, and is mended. *Left:* another app has to have written it.
- **AL. A long invite fills the list of groups.** An invite's row says its whole
  message, and an app can write one of 2,000 characters
  (`AtGroupsSection.jsx#InviteRow`). Run on iOS, which was the same and now says
  how it begins, as a group to find does its about; read on the web. *Left:* the
  invites people write are short.
- **AM. Private spaces counts groups it doesn't list.** Its row in You and
  Settings says "2 groups" for one private group and an Atmosphere Group's space,
  and its page lists the one (`spacesView.js#spacesRowValue`). Run on iOS, which
  was the same and now counts what is listed; read on the web. *Left:* a number.
- **AN. A group's records lose what another app keeps in them.** A field of the
  details, a role, a rule, a membership or the join settings that this app has no
  word for is gone at the next save of it, a new order of the rules included: each
  record is built anew from the fields it knows (`atgroups.js#aboutRecord`, `#roleRecord`,
  `#ruleRecord`, and what `groupService.js` writes with them; a space's policy keeps
  the rest). Read. iOS was the same, and is mended (00 C-299). *Left:* the group
  spec has no such field yet, and `check-atgroups` holds the records to what they
  are, so the two change together.
- **AO. Invite, on a challenge in an Atmosphere Group, leads nowhere.** Whoever made
  the challenge is offered it (`Challenge.jsx`, `canInvite`), and the host refuses
  the person picked: that list is the group's, not theirs. In somebody else's
  private group it is the same. Read. iOS was the same, and is mended: it is offered
  for a group on your own account (13 §7.7). *Left:* people join a group on its own
  page, which has Invite people.
- **AP. What a group's page read earlier decides later.** A role someone was given
  meanwhile can be removed from under them; someone whose request was withdrawn is let
  in all the same; unticking a role in Who takes part can leave none that does; and
  someone put out of a group goes on seeing its members, from this device's copy
  (`groupStore.js#removeRole`, `#admit`, `#setTrackingRoles`, `#loadRoster`). Read.
  iOS was the same, and is mended (00 C-299). *Left:* as AF, it takes two people at
  it at once, or a list kept from before.
- **AQ. A group you left is listed again.** Your groups are the members spaces your
  host lists (`groupService.js#myGroupDids`), and it may go on listing one once your
  confirmation in it is deleted: a repo may be there with nothing in it. Run in
  the harness, whose fake does that: leave Saturday Long Run and it is back under
  Groups as "Admin · 3 members". A group that put you out stays there too. Read.
  Nobody has looked at what a real host does. iOS was the same, and is mended: a
  group whose own list was read and hasn't you is left out (13 §6.10).
- **AT. Find a group can offer a group you block on Bluesky.** Its rows are worked
  out again when the groups change and not when your blocks do
  (`useAtGroups.js#useFindGroups`), so a list of Bluesky's blocks that comes back
  after the groups leaves its group there. Read. iOS was right (27 §4.5). *Left:*
  only until the page is opened again, and the list is on the device from then on.
- **AS. Blocked accounts can leave out Bluesky's without a word.** With blocks of
  this app's own to list, a read of Bluesky's that failed, or was never made for
  want of a network, says nothing: the list, and Settings' count of it, are this
  app's alone (`Blocked.jsx`, which looks at how far the list is read only when it
  is empty). Run on iOS, read on the web. iOS: the same. *Left:* it takes a device
  that has never read them, and Bluesky follows and blocks says so.
- **AV. Show older pressed while the feed is read again leaves a gap.** The page is
  asked for from the last row of the list as it was, and lands after the list has
  gone back to its first page: with 80 check-ins up, the 41st to the 80th are out,
  and Show older goes on from after them (`useFeed.js#loadMore`, whose `id` is the
  refresh's own by then). Read. iOS was the same, and is mended (`FeedModel.read`).
  *Left:* it takes a press within the second a refresh lasts, and the next one puts
  it right.

Not a fault, but a difference:

- **AK. An Atmosphere Group can't be reported on the web.** iOS has More on a
  group's page, with "Report the group" for whoever doesn't run it: App Review
  asks for a way to report what strangers write (1.2), and that page shows their
  names, pictures and messages (00 C-298). It opens the report sheet that is
  there, about the group's account, and sends nothing new, so the web can take
  the item over as it is (`AtGroupPage.jsx`, `moderation/items.jsx`).
- **AR. A challenge in an Atmosphere Group says "Private group · 3 people"**, over
  a lock, on the web; iOS says "Group · 3 people" with no lock (00 C-301). The web
  has one word for a challenge in any space (`groups.js#eyebrowFor`).
- **AU. Delete account says less of Atmosphere Groups on the web.** Someone in one
  reads "You stay on the member list of groups you’re in until their owners remove
  you.", though they can leave it on its page, and nothing says that the group they
  started stays (`utils/accountDeletion.js#goesLines`, `staysLines`). iOS says both
  under "This stays" (00 C-302). What is deleted is the same.

Small, in the words:

- **S. Two full stops** where a sentence ends in a date whose month is
  shortened: "due 27. Okt.." and "on pace for 27. Dez.." in German. Run. iOS:
  the same. *Left:* the meaning is there, and mending it touches every sentence
  that ends in a date.
- **T. An American comma in every region**: "about 5,000 records an hour" while
  an account is being deleted (both apps); on iOS alone, Siri's "3,000
  characters" and Books' and Films' "Only your latest 4,000 show here." Read.
  *Left:* three sentences few people meet.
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

## 2. Mended

On 25 and 26 December 2026, but for the first seven sections (three of 1
January 2027, three of 31 December, one of 28 December). *Both*: mended in both apps.
*Web*: iOS never had it. A C- number is the ruling in `port/00-conventions.md`
§7 that says what holds now.

### A moderator's page that went by the older of two answers, 1 January 2027

*Both.* AZ. For a moderator whose queue was loaded,
`src/hooks/useModerated.js#said`, as first written for D-49, took what stood
in their queue, else the index's answer only when it was read BEFORE the
queue (`a.at < mod.loadedAt`), else "not taken down". So a page asked about
before the queue loaded kept saying "isn’t available" for up to ten minutes
after that moderator undid it, and what another moderator took down after
this one's queue loaded opened for them as if nothing stood. Found while the
page gate was ported; the port went the other way (an index answer counted
only when read at or after the queue, and a moderator's own action was
written over the held answers), so the two apps disagreed. The web's hook was
rewritten the same day and the app changed to it: what stands in the
moderator's own list is down without asking; an answer asked before they
last acted on that account (`moderationStore.js`' `touched`) is asked for
again; otherwise an answer is good for ten minutes, stamped with when it
was asked (C-311). iOS: `ModeratedReads` over `ModeratorStore.touched`,
held by `ModeratorStoreTests`.

### A short address that skipped the probe, 1 January 2027

*Web.* `/challenge/<handle>/<rkey>` and `/activity/<handle>/<rkey>` asked
the index with `at://<handle>/…`, which never matches, so a hidden
challenge or check-in opened at those addresses. The route now resolves the
handle to a DID before the screen reads (`src/app/RecordRoute.jsx#ShortRecordRoute`),
and `moderator.js#probeKeys` holds a page given a handle. iOS never had it:
a record page's address is nil until its handle has resolved
(`RecordUriRule.facts`), and the page models are built only then (28 §5).

### A list's filter that compared a record with a word, 1 January 2027

*Web.* `src/utils/moderator.js#itemsShown` and `trackersShown`, as first
written for D-49, compared the account's standing action, a whole record,
with the word `'stop'`, so a stopped account's rows were never dropped from
a moderator's lists before the index was read again. Read, while the model
was ported; mended the same day on the web (the comparison is on the
action's `action`), before anything was released. `Fixtures/moderator.json`
holds both functions now, so the port follows the mended one.

### A challenge's window inside one month, 31 December

*Both*, in `src/utils/groups.js` and `Groups.swift`:

- AX. A challenge that starts and ends in one month said its rule wrongly where
  the reader's locale writes the month first: "Reach 100 km between 1 and
  November 20" in en-US. `ruleLine` joined the start's bare day number to the
  end's whole date, which reads only where the day comes first ("between 1 and
  20 November"). Run, Node 22 started in en-US. Now the month is said once on
  the side the locale writes it, "between November 1 and 20", and the short
  day is cut from the whole date's own parts (`dayRange`), so it is in the
  same digits and the same calendar: in fa-IR the start was the Gregorian day
  beside a Persian date. Where the locale's calendar puts the two days in
  different months, both are whole. en-GB reads as it did. It showed on the
  join sheet, a challenge's row (Groups and challenges, a group's page, an
  area's page) and New challenge's summary; in the iOS app also where a
  shortcut or a widget names a challenge. Checks: `check-groups.mjs` runs the
  group again in en-US, ja-JP and fa-IR; `GroupsTests`, `JSFormatTests`.

### A path through a list, 31 December

*Both*, in `src/utils/connection.js#getByPath` and `Connections.getByPath`
(05 §2.21.2); found while teal.fm's second collection was added, and mended
the same day. Not on `main` yet.

- AW. A new artist was never counted on teal.fm's plays. A play keeps its
  artists as a list of objects (`artists: [{ artistName, artistMbId? }]`), in
  the collection teal.fm writes now and in the older one, and a dot path did
  not read through a list. So "new ones" over `artistName`, which the Music
  lover idea "Discover 100 new artists" stored and the field's placeholder
  showed, counted nothing; `artists.artistName`, which Suggest fields offered
  from a sample, counted nothing either; and `artists` counted one artist
  twice when a scrobbler named them once with an id and once without. The
  check scripts and the preview fixture passed because their plays carried a
  top-level `artistName` that no real play has. Now a part of a path that is
  not a list's own (an index, `length`) is read from each thing the list
  holds, so `artists.artistName` is every artist of a play, and every path
  Suggest fields offers can be read. The idea and the placeholder name
  `artists.artistName`, and the checks' and the fixture's plays are shaped as
  real ones. Run in Node on plays shaped as the published `fm.teal.feed.play`
  lexicon and as read from both collections that day; the Swift by its tests
  on Linux.
  A tracker already stored with `artistName` as its field counts too, the
  owner's answer the same day: on either of teal.fm's collections that field
  is read as `artists.artistName` (`connection.js#fieldPath`,
  `Connections.fieldPath`), its settings open on and say that path, and its
  record takes it the next time its connection is saved. Nothing rewrites a
  record by itself. Run through the store against a fake host
  (`scripts/check-sync.mjs`, `ConnectedSyncTests`).
  *Still so:* a total through a list of several numbers is no number, as it
  is for a list stored at the path itself. A condition typed on `artistName`
  is left as typed. And teal.fm's lexicon still allows the deprecated
  `artistNames`, a list of texts, in place of `artists`: a play that has only
  that names no artist here. None of 80 recent plays sampled that day did.

### A helper nothing called, 31 December

*Both*, in `src/utils/feedItem.js` and `FeedItem.swift`.

- `feedDetailText` printed a form's number column that has a `scale` and no
  `dimension` as the integer it is stored as: "Bench · 5 · 5 · 550" for 55 kg,
  over the preview harness's Strength tracker. Run in Node; iOS: the same, read.
  A column with a `dimension` was right, and so are the Friends card's words,
  which read a row through `friendsFeed.js#rowWords`: "Bench · 5 × 5 · 55 kg".
  Nothing in either app called the helper, only the checks, so nobody met it.
  It is gone from both, with `FeedWords.detailText` and what asserted them.

### With the groups, 28 December

Not deployed yet. *Web*, the backend: `lib/group-oauth.js`,
`api/groups/[action].js`.

- The same return from a group's host, asked for twice (a reload, a navigation
  the phone sends again), ended the second time on the website with "This
  sign-in has expired." though the first had signed them in. How a return ended
  is kept for five minutes, with no session in it, and the second is told the
  same.
- A group host that doesn't say who approved a sign-in was believed: whoever
  began it held the session, whoever's roles it had. It is given back and
  refused.

*Both*, in `src/utils/foreign.js` and `JSONValue+Foreign.swift`:

- V. Saving a group's role could widen what it allows. What a group's host sends
  was cut to 200 characters a line, a role's permissions too, and the editor
  writes those it doesn't name back as it read them. One longer than that lost
  its end, where the actions that narrow it are. A permission has 3,000 now, and
  the spec allows it 2,000.
- X. An address in a private space was cut at 200 characters in someone else's
  record, where any other address has 3,000, so the record pointed at nothing.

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
- With Delete account: "Go on without them"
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
