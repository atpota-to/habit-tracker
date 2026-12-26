# 26 · Apple Health: how far back, and which workouts

The owner asked for importing past Apple Health data "for specific selected
data points" and said yes to a *How far back?* step when a tracker is linked
(from today, the last 12 months, or everything) and a list of past workouts to
tick. This settles I-105 as its option (b). iPhone and iPad only: no lexicon,
backend or web change, and a copy made here is written as today's are, so the
web reads it as it does now.

Written, built and checked on 26 December 2026 (README N6.6a and N6.6b), and read
against the code once more after that. It amends 20 and 25 and is binding over them
where they differ; 00 to 25 say it too (§7). Its rulings are 00 C-276 to C-279, the
owner's questions I-130 to I-134 (§8). Code names are
those of `ios/`; words in `code` are exact, `{…}` is filled in, and dates are
printed as a reader in Britain sees them. "Today's", "as today" and "as now" are the
app before this. In §6, **K** is what TrackerKit does and **S** what the app's
screens and HealthKit do.

## 0. The short version

1. The link sheet gets **one step, How far back?**, after Apple's sheet and
   before anything is written. Daily figures start on `The last 12 months` and a
   workout tracker on `From today`, as now. The step is left out when Apple
   Health shares nothing from before the start.
2. A workout tracker's step lists the past workouts with ticks. Only ticked ones
   come in. One already in the tracker says so and can't be ticked.
3. The same step opens from the tracker's Apple Health settings, by
   `Change how far back` or `Choose earlier runs`.
4. What is chosen is kept in `health-device.json`, per tracker and per device:
   one value for daily figures (`history`), or the ticked workouts (`picked`).
5. Copying earlier days or workouts keeps its own box, off. The receipt holds
   what was agreed: a first day, or the workouts by key. `HealthGate` stays the
   one way out. A copy once made and deleted is never made again by it.
6. The past is read a year at a time, newest first, while the app is in front.
   It is copied 50 at a time, each lot read again first, and sent one request at
   a time between everything else, leaving a tenth of what the host allows.

## 1. What the person sees

### 1.1 Where the step comes

```
Choose ▸ (Stop) ▸ (Copy) ▸ (Explainer ▸ Apple's sheet) ▸ How far back? ▸ apply ▸ Outcome
```

The step is shown when all of these hold; otherwise the flow goes on as today
and the defaults apply:

- reading is newly on, or on for another type (`original` nil, `read` off
  before, or another preset);
- the origin is `newTracker`, `settings` or `takeOver`, and the sheet wasn't
  opened by *Use Apple Health again*, *Copy from this iPhone too*, a workout
  tracker's Save (`scope`) or first run;
- Apple Health was asked and gave, within three seconds, a first day earlier than
  the start (below).

It comes after Apple's sheet because Apple Health tells nothing before. The
question "what is the first day?" is asked while the button that was pressed is
still busy (`Continue`, or `Next` when Apple has nothing to ask), so the step
never opens empty.

**The start** is what a tracker has with nothing earlier chosen. Daily figures
and sessions: today. A workout tracker: the first day of its window (20 §7.6),
which is today on a first link and the record's `linkedAt` day on a take-over.

Nothing is written until the step is answered. `Cancel`, the `×`, a swipe down
and Escape close the sheet with everything as it was, as on every other step; New
tracker doesn't make the tracker, as when its sheet is put away today.

### 1.2 The step

Title `How far back?`. No description. It keeps the day it opened on
(`HealthPastStep.today`, `cal`), so what it says past midnight is what is saved. The
parts, top to bottom:

1. **The cards**: `ChoiceGroup`, legend `{Steps} from Apple Health` (the
   preset's title: `Steps`, `Sleep`, `Runs`), in this order:

   | Card | Title | Description | Starts on |
   |---|---|---|---|
   | now | `From {27 Dec 2025}` | none | what is so now |
   | start | `From today`; a workout tracker linked before today: `From {5 Dec}` | none | the start |
   | year | `The last 12 months` | `From {28 Dec 2025}` | the later of today less 364 days and the first shared day |
   | all | `Everything Apple Health shares` | `From {3 Feb 2019}` | the first shared day |
   | day | `From a day you pick` | none | the date row's day |

   `now` is there only on a later change of days or sessions, when no other card
   starts on the day in force (the day after linking, the default's year is one
   day longer than a new one). From `start` down, a card that starts no earlier
   than the one above it is left out. `day` is left out when there is only one
   earlier day. On a first link the default has the badge `Default` and is
   selected: `year` for daily figures and sessions, `start` for a workout
   tracker. On a later change there is no badge and what is so now is selected.
2. **The date row**, inside the card `From a day you pick` while it is selected:
   `FieldLabel` `First day` and the
   system's compact `DatePicker`, as `DayPicker` draws it, from the first shared
   day to the day before the start. It opens on the year card's day, or the
   first shared day when that is later. It grows no further than the third
   accessibility size, where it is as wide as a card.
3. **A limited window**, when Apple Health shares only part (`limitedFrom`):
   today's `HealthWords.limited` as a `FormNote`: `Apple Health shares your
   {steps} from {21 Sep}, so earlier days stay blank. To share more, change it in
   Settings › Privacy & Security › Health.`
4. **What goes and what stays** (`FormNote`, later change only), each when its
   number isn't 0:
   - `{240 earlier days} leave {Steps} on {this iPhone}. Apple Health keeps
     them.` (`{12 earlier runs}`, `{8 earlier sessions}`; one: `{1 earlier day}
     leaves {Steps} on {this iPhone}. Apple Health keeps it.`): what shows only
     here and won't any more.
   - `The {120 days} already copied into {Steps} stay there.` (`{12 runs}`,
     `{8 sessions}`; one: `The {1 day} already copied into {Steps} stays there.`):
     copies from before what is now chosen.
5. **The copy box**, off, only while this device copies this tracker and the
   choice holds something earlier that no consent covers (§4). `Toggle`,
   `CheckboxLabel`:
   - title: `Also copy the earlier days` · `Also copy the earlier sessions` ·
     `Also copy the {214 runs}`;
   - description: `From {3 Feb 2019}. Left off, they stay on {this iPhone}.
     They’re copied while the app is open.` (`{1 run}`: `…, it stays on {this
     iPhone}. It’s copied while the app is open.`)

   Choosing an earlier first day turns it off again: it was ticked for less. So
   does a choice with no box: it never comes back ticked.
   Under it one privacy note, the copy step's own. Public repo:
   `PrivacyNote(kind: .offProfile)` `Copied figures are public data, like an
   unlisted link.`, then `TrackerForm.routePublicWords(system:)` where the scope
   puts routes in the entry. A space: `HealthWords.privacyNote` and
   `SpaceCopy.notEncrypted`; a private part of a public one: both notes.
6. The blocker line, as on the other steps, and the page goes to it when the
   button says it: under the list it would be thousands of rows away.
7. **The workouts** (a workout tracker, with any card but `start`): §1.3.

Foot: `Cancel` (secondary) and the primary, full: `Next` on a first link, `Save`
on a later change. A workout tracker's says what it does: `Bring in {214 runs}`
when some are newly ticked, `Bring in and copy {214 runs}` with the box on too
(the box's number), `Copy {214 runs}` with the box on and none newly ticked. The
box is above the list so that 4,000 rows don't hide it. Neither button does anything
in the step's first 0.6 s (00 C-275): it can come up under a double tap.

### 1.3 The list of workouts

- It is read once, whole, the first time a card other than `start` is chosen, or
  as the sheet opens on one. Meanwhile `LoadingRegion(label: "Reading Apple
  Health")` with skeleton lines, and the primary is busy.
- Then `CheckboxList`, legend `{214 runs} found`: the workouts from the card's
  first day to the day before the start, newest first. Each row is the import
  sheet's: the day (`Tue 29 Sep`, `Sat 9 Feb 2013` in another year; with its time,
  `Tue 29 Sep, 07:12`, when that day has another) and its line
  (`10.2 km · 52:10 · 5:07 /km`). No route is drawn or read here.
- Beside the legend, with two or more that can be ticked: `Tick all`, or
  `Untick all` once they all are. It acts on the rows listed.
- **On a first link** choosing a card ticks all it lists, and what is ticked in
  the list comes in. **On a later change** the card only says which rows are
  listed: a run brought in before stays ticked, no other is ticked for you, and
  what isn't listed stays as it is. Only unticking a run, or the first card
  (`From {5 Dec}`), takes one out.
- Notes and states:

  | The workout | Row |
  |---|---|
  | new to the tracker, or brought in and shown only here | can be ticked |
  | copied, from a file, on another device, or logged by hand that day | `Already here.`, unticked, disabled |
  | another tracker of yours holds it | `Already in {Cycling}.` (one with no name: `Already in another tracker.`), unticked, disabled |
  | copied from here and then deleted in the app | `You deleted it here.`, unticked, disabled |
  | this app saved it, another sport, no start, nothing the tracker has a column for, or a second record of a run listed above | not listed |

- Nothing in the card's days: `Apple Health shares no {runs} from those days.`
- Couldn't be read: `Couldn’t read your {runs} from Apple Health.` and
  `Try again` (secondary); the primary is disabled until it is read or `start` is
  chosen. Another card or day asks again too.

VoiceOver: a row is one checkbox, "Sat 9 Feb 2013, 9.9 km, 36:20, 3:40 per
kilometre" and its note. `{214 runs} found` is announced when the list is in and
each time another card or day changes what it lists (none: the line above).
`Tick all` announces `{214 runs} ticked` or `None ticked`.

### 1.4 A later change

The section (25 §5.2, *Active here*, while it reads) has a `History` row always,
not only under a limited window, and one more action between `Change it` and
`Stop using Apple Health` (`Copy from this iPhone too` and `Review what’s copied`,
where they are, stay first):

| Tracker | Row `History` | Action |
|---|---|---|
| days, sessions | `From {27 Dec 2025}`; everything: `Everything it shares` | `Change how far back` |
| the same, when the range begins before a limited window | `From {21 Sep}`, with today's note `Earlier days stay blank. To share more, go to Settings › Privacy & Security › Health.` | the same |
| workouts | `From {5 Dec}`; with earlier ones: `From {5 Dec}, and {214} earlier {runs}`; under a limited window with the note of §1.2 part 3 | `Choose earlier {runs}` |

A range of days that begins inside a limited window has no note: nothing chosen is
missing. The outcome says the limit only when there was no step to say it.

Where figures are copied in, the row above it says the older copies too, which are
as public as the rest and stay when the range is narrowed or the copying stopped:
`Its figures` · `Copied in from {3 Feb 2019}`, the first day the tracker holds one
for; `Its {runs}` · `Copied in since {5 Dec}, and {47} earlier {runs}`. One still
waiting to be sent isn't said. With none from before that day it is 25 §5.2's
`Copied in since {5 Dec}`. How many earlier workouts were copied is known where they
were copied: another device says only that.

The action is busy while Apple Health is asked for the first day, then opens the
sheet on this step. `Save` writes it, toasts `Saved.` and closes; there is no
outcome. With nothing changed the blocker is `Nothing has changed`. With nothing
shared from before the start, the step is one line, `Apple Health shares no
{runs} from before {5 Dec} with this app.` (days: `…no {steps} from before today
with this app.`), and `Done`. If Apple Health can't be asked, or doesn't answer in
three seconds, no sheet opens and an error toast says `Apple Health didn’t answer.
Try again.`

While some of the past is still to come, the section has one more note, the first
that applies:

| State | Note |
|---|---|
| days or sessions older than the newest year still being read | `Earlier {days} are still being read. They’re read while the app is open.` (no number: it isn't known yet) |
| ticked workouts not all shown yet | `{164 earlier runs} left to bring in. They’re read while the app is open.` |
| copying, held back by the host | `{1,250 earlier days} left to copy in. Your host limits how much can be saved at a time. It goes on at about {15:40} if [App name] is still open.` (tomorrow, or another day: as `AccountDeletionWords.limit` puts it) |
| copying | `{1,250 earlier days} left to copy in. They’re copied while the app is open.` |

With one left, `It’s read` and `It’s copied`.

While past copies are agreed and not all made, there is one more action, after
`Change how far back`: `Stop copying earlier {days}`. It does so at once, toasts
`Earlier {days} are no longer copied in. Those already copied stay.` and leaves the
range as it is. The step's box offers them again.

Nothing else in the app speaks of it: the sync words count only what the person
logged (§5.4).

### 1.5 The outcome

As 25 §4.7, with one row changed when the box was ticked: `Its figures` ·
`Copied in from {3 Feb 2019}`; workouts: `Its {runs}` · `Copied in from today,
and {214} earlier {runs}`. The seven bars leave out days before the range (no bar
and no word), so a tracker that starts today never says six days had "none". After
the step the *Nothing from Apple Health yet* note isn't shown: a first day proves
that it shares.

### 1.6 iPhone and iPad

The same sheet, `.large` on iPhone and `.form` on iPad. The cards and the list
scroll together and the foot stays. In a wide window the list keeps one column.
Keyboard: arrows in the cards, Space on a row, Return for the primary, Escape to
cancel, as on the sheet's other steps. At the largest text sizes a row's line
goes under its day, as in the import sheet.

### 1.7 Every odd case

| Case | What happens |
|---|---|
| Nothing past (a new phone; a type never recorded; reading refused, which can't be told apart) | No step. The defaults are kept: 12 months, or from today. Later, the action's one line (§1.4) |
| Reading refused, saving allowed | The same: figures this app saved itself don't count as a first day |
| Apple Health slow to say its first day | After three seconds the link goes on with the defaults |
| One past workout | `1 run found`, no `Tick all`, `Bring in 1 run` |
| 4,000 workouts | One list, drawn lazily; on a first link all ticked when the card is chosen. `Untick all` then the few wanted, or the other way round. Bringing them in: §5.3 |
| A limited window | The first shared day is the window's, so no card and no date reaches before it. `year` is still kept as 12 months, so a day shared later comes in by itself |
| Permission given later, in Settings | Nothing said of days not read. The next time the app is in front the tracker's range is read, because nothing counts as read until Apple Health has given a first day (§3.5). Workouts from before the start wait in the list |
| The Watch or iCloud still syncing | A day that arrives later shows if it is in the range, however old. A past workout that arrives later waits in the list, unticked. A past day that arrives after its part of the copying is done is shown and not copied, as today |
| A figure deleted in Apple Health | A session or a workout shown only here goes. A past day's figure goes when that day is next read, before it is copied at the latest (§5.3), and takes a copy that still waits to be sent with it (§5.4). What is copied stays, as today |
| An app saves its sessions in Apple Health anew (installed again, say), under ids of their own | One that starts at the same moment as a copy is that session: it isn't shown beside it, nor copied again |
| A day of the past logged by hand on the web, by an agent or on another device, while its copy waits | The person's entry stays: a past copy never goes over one that is there (§5.4) |
| A copied session or day someone changes, writes a note on, or puts back with Undo | It is theirs from then on: no stop, archive or other device takes it out of the queue, and a session is shown and kept as they left it (25 §9.5) |
| The same run also from a file or logged by hand, before or after | One row: the tracker's own. It is `Already here.` in the list |
| Linked before this version | Nothing changes on screen but the `History` row. The entry has no `history`, which reads as the 12 months up to the day it was linked (§2.2), what it shows now. The first time in front, that range is read once more, and nothing goes meanwhile |
| Linked on two devices | Range and ticks belong to each device. Copies have the same keys, so two devices never make two; a workout copied by one is `Already here.` on the other. A heart rate shows only where it was read |
| The tracker's unit, columns or sport changed here, on the web or elsewhere | What was read for it as it was isn't shown or copied any more; it is read again (§3.5, §3.6), and a copy that waits is written as the tracker is now (§5.4). Another sport ends the ticks |
| A tracker in a space | The same, copies going to the space. The box's note is the space's. No routes |
| A type that never leaves the device | The same step without the box, whatever the range |
| Another tracker reads this sport here | As today: it can't be linked, so no step |
| The sheet open while earlier days are being copied | Copying them waits until it closes, so the numbers on it hold |
| The tracker is deleted, or unlinked, while it runs | The job stops at its next step; what was queued is taken out (`purgeHealthPuts`), and the range and ticks go with the device entry. A copy already sent stays, as 25 §9.5 step 5 says, and *Delete them* takes it |
| Archived meanwhile | It stops (`HealthGate.read` holds) and goes on after Unarchive, without a copy that was deleted meanwhile (§4.5) |
| Signing out | Device entry, figures and ledger go, as today; copies that hadn't been made aren't, and one that was queued goes from the outbox (§5.4). They aren't counted as unsaved changes |
| Another account chosen | The job stops and goes on when this account is back |
| Deleting the account | Nothing new to clear: everything is in files that go already. The job doesn't run while the account is flagged (`mayWrite`) |
| The app is closed halfway | What is in the tracker stays, the rest is still shown here, and it goes on the next time the app is in front |
| Another type chosen for the tracker | Range and ticks start again, and the step is shown |
| A challenge joined with *Count what Apple Health fills in too* (25 §3.5) | As today: no step. Days since the challenge began are read and copied even if the range starts later |

### 1.8 First run

No step: first run asks for several trackers at once, and each takes the default.
It can be changed in the tracker's settings.

## 2. What is kept, and where

### 2.1 The files

| What | Where | Form |
|---|---|---|
| How far back, for days and sessions | `health-device.json`, the tracker's entry | `"history": "all"` or `"history": "2025-12-27"` |
| The past workouts brought in | the same | `"picked": ["3kabc…", …]`, rkeys, sorted; only when there are any |
| What may be copied of the past | the entry's `receipt.copy` | `copyPast` and `pastFrom` as today; for ticked workouts `"picked": [...]`, rkeys, sorted, only when there are any |
| Down to which day it has been copied | the same | `"pastDone": "2024-03-01"`: days from it on are done with, days and sessions only |
| Which of them were deleted by hand while others were still to be made | the same | `"pastDeleted": [...]`, rkeys, sorted, only when there are any |
| How far the past has been read | `health-overlay.json` | `"readFrom": { uri: "2024-12-27" }`: every day from it on has been read |
| What its rows were read for | the same | `"readFor": { uri: { metric, sport, unit, scale, dimension, columns, routes } }`, beside today's `routes`, which are where the shown lines came from |
| The figures themselves, copied and deleted keys, figures held | as today (`health-overlay.json`, `health-workouts.json`) | |
| Where the job stands, the host's pause, the found workouts | memory | |

Nothing goes to the record: the link's keys are 25 §9.3's, `backfilledAt` still
stamped when the past is done. A range or a tick is this device's business.

`history` is the first day, not "12 months": a tracker linked on 26 December 2026
shows from 27 December 2025 a year later too, as today's does, since a day once
shown isn't taken away.

A `picked` key is a workout's rkey (`HealthWorkouts.rkey`), which doesn't depend
on the tracker, so New tracker can have ticks before the tracker exists. 5,000
of them are 80 KB, twice with the consent's.

### 2.2 Entries of today's version

- No `history`: 364 days before the day this device asked Apple Health
  (`receipt.requestedAt`), else before the link's `linkedAt`, else before today.
  That is what its first read took. It is worked out when asked, and written the
  next time `keepHealth` writes the entry, from the receipt as it was before: *Use
  Apple Health again* replaces `requestedAt` and must not move the range. No
  `picked`: none.
- No `readFrom`: the range is read again, once, only to be shown (§3.5). No
  `readFor`: the rows count as read for the tracker as it is.
- A receipt without `picked` allows what it allowed: `from`, and `pastFrom` with
  `copyPast`. It is neither asked again nor widened. Without `pastDone`: its
  `pastFrom` when it has `pastCopiedAt`, else none.
- `currentVersion` stays 1 in both files. A `history` that is neither `all` nor a
  local day reads as none; a consent whose `pastDone` can't be read is no consent, as
  with its other parts, or what was deleted since would be copied again. An older build that opens the newer file sets it aside
  (it doesn't know the keys) and the person links again there; only a downgrade
  meets that.

### 2.3 What clears it

Unlinking, *Stop filling in* and another type clear `history`, `picked`,
`readFrom`, `readFor` and the consent; another sport clears `picked` and the
consent's `picked`; both wherever the change was made. *Stop copying* clears the
consent and leaves the range: where the copying began before it (a challenge's
start, days agreed to before a workout tracker was linked), `history` moves down to
there, and the workouts shown from before the link are `picked` from then on. Sign-out (`removeAll(did:)`), *Stop everything* and
account deletion (`eraseHealth`) clear the files' rows for the account, these keys
with them: nothing is added to `docs/design/account-deletion.md`'s table. A
reinstall starts with none, and the take-over's step asks again.

## 3. The rules

Pure, in `Util/Health/HealthPast.swift`, on Linux too. Days are local day keys.

### 3.1 The types

```swift
/// How far back a tracker of days or sessions fills in, on this device.
public enum HealthHistory: Sendable, Hashable, Codable {
    case all
    case from(String)

    /// No day of Apple Health's is before it.
    public static let dawn = "1970-01-01"
    /// Today and the 364 days before it.
    public static func standard(today: String, cal: JSCalendar) -> HealthHistory
    /// `.all`: `dawn`.
    public var firstDay: String { get }
}

/// What the step settled.
public enum HealthPastChoice: Sendable, Hashable {
    case days(HealthHistory)
    /// Every earlier workout brought in here, by rkey; empty: none.
    case workouts(Set<String>)
}

public enum HealthPastRange: String, Sendable, Hashable, CaseIterable { case now, start, year, all, day }

public struct HealthPastCard: Sendable, Hashable {
    public var range: HealthPastRange
    public var firstDay: String
    public var isDefault: Bool
}

/// A workout from before the start, as the list has it.
public struct HealthPastWorkout: Sendable, Hashable, Identifiable {
    public enum Standing: Sendable, Hashable { case offered, deletedHere, here, elsewhere(String) }
    public var rkey: String
    public var date: String
    /// "Sat 9 Feb 2013"
    public var label: String
    /// "9.9 km · 36:20 · 3:40 /km"
    public var figure: String
    public var standing: Standing
    public var id: String { rkey }
    public var canTick: Bool { get }          // offered alone
}

/// The step as it stands. `HealthLinkFlow.past`.
public struct HealthPastStep: Sendable, Hashable {
    /// What was so when it opened, on a later change. A copy still waiting to
    /// be sent counts as not made: it shows only here.
    public struct Was: Sendable, Hashable {
        public var firstDay: String           // days: the range's. workouts: the earliest picked one's day, or the start
        public var picked: Set<String>        // workouts
        public var stored: Set<String>        // those of `picked` the tracker holds
        public var copiedDays: [String]       // days, sessions: the day of each copy from before the start
        public var shownDays: [String]        // the same of each figure that shows only here, but one typed through Apple Health (§3.2)
    }
    public var start: String
    /// The first day shared, when it is before the start.
    public var first: String?
    /// Set when Apple Health shares only from there.
    public var limitedFrom: String?
    public var sport: String?
    public var was: Was?

    public var range: HealthPastRange
    public var day: String
    public var ticks: [String: Bool] = [:]
    public var found: [HealthPastWorkout]?
    /// The list is wanted and isn't in: S reads it.
    public var isReading: Bool
    public var hasFailed = false
    public var copyPast = false

    /// The day it opened on and its calendar: every `today:` below is given these.
    let today: String, cal: JSCalendar

    /// With the card selected that is so now, or the default; `isReading` where
    /// that card has a list.
    public init(start: String, first: String?, limitedFrom: String?, sport: String?, was: Was?, today: String, cal: JSCalendar)

    public func cards(today: String, cal: JSCalendar) -> [HealthPastCard]
    /// The first day of what is chosen.
    public func firstDay(today: String, cal: JSCalendar) -> String
    /// Those of the chosen days, newest first; `start`: none.
    public func listed(today: String, cal: JSCalendar) -> [HealthPastWorkout]
    public func isTicked(_ w: HealthPastWorkout) -> Bool
    /// Listed, ticked and not brought in before.
    public func added(today: String, cal: JSCalendar) -> [HealthPastWorkout]
    /// How many show only here and won't any more; 0 on a first link.
    public func leaving(today: String, cal: JSCalendar) -> Int
    /// How many copies are from before what is chosen, when that is narrower than it was; else 0.
    public func staying(today: String, cal: JSCalendar) -> Int
    /// nil: neither the range nor a tick is different.
    public func choice(today: String, cal: JSCalendar) -> HealthPastChoice?
    /// What the box is about: earlier days, or the workouts now chosen, that `consent` doesn't cover.
    public func uncovered(by consent: CopyConsent, today: String, cal: JSCalendar) -> (from: String, picked: Set<String>)?
}
```

`HealthDeviceEntry` gains `history: HealthHistory?` and `picked: Set<String>?`;
`CopyConsent` gains `picked: Set<String>?`, `pastDone: String?` and `pastDeleted: Set<String>?`; `HealthApply`
gains `past: HealthPastChoice? = nil` (nil says nothing). Both files write a key
only when it is set.

### 3.2 The window

```swift
public enum HealthPast {
    /// What an entry's range is: its own, or today's version's (§2.2).
    public static func history(of entry: HealthDeviceEntry, linkedAt: String?, today: String, cal: JSCalendar) -> HealthHistory
    /// The first day a tracker of days or sessions shows.
    public static func windowFirst(_ history: HealthHistory, consent: CopyConsent?, limitedFrom: String?) -> String
    // Reading (§3.5)
    public static func slice(first: String, readFrom: String?, today: String, cal: JSCalendar) -> [String]?
    public static func reached(_ days: Set<String>, readFrom: String?, today: String, cal: JSCalendar) -> String?
    /// Days a change named: those to read now, and `readFrom` as the older ones leave it.
    public static func named(_ days: Set<String>, readFrom: String?, today: String, cal: JSCalendar) -> (now: Set<String>, readFrom: String?)
    // The consent (§4)
    public static func cut(_ consent: CopyConsent, to choice: HealthPastChoice) -> CopyConsent
    public static func renewed(_ consent: CopyConsent, from: String, picked: Set<String>, confirmedAt: String) -> CopyConsent
    /// Its past stopped: what is copied stays agreed.
    public static func stopped(_ consent: CopyConsent, stored: Set<String>) -> CopyConsent
    /// Queued copies of these days were taken out unsent: `pastDone` as they leave it (§4.5).
    public static func unsent(_ consent: CopyConsent, _ days: some Sequence<String>, cal: JSCalendar) -> CopyConsent
    /// The newest rows still to copy: `limit` of them and what is left of the last one's day.
    public static func toCopy(_ shown: [EntryRef], held: Set<String>, before day: String, limit: Int,
                              agrees: (_ day: String, _ rkey: String) -> Bool) -> [EntryRef]
    // Workouts (§3.4, §3.6)
    public static func workouts(_ found: [HealthWorkout], tracker: TrackerRef, start: String, rows: [EntryRef], held: [String: String],
                                ledger: HealthWorkoutLedger.Entry, picked: Set<String>, trackerNames: [String: String], now: Date,
                                dates: Dates, viewer: UnitsViewer) -> [HealthPastWorkout]
    /// Rows shown here that are a stored row's workout: rkey → that row's rkey. `known`: `ledger.sameAs`, so a
    /// row that is one workout already isn't another of the same length that day.
    public static func pairs(_ shown: [EntryRef], rows: [EntryRef], known: [String: String], cal: JSCalendar) -> [String: String]
    /// Rows a deleted uuid may have made; only Apple Health can say which.
    public static func maybeGone(_ shown: [EntryRef], deleted uuids: Set<String>, cal: JSCalendar) -> Set<String>
}
```

`windowFirst`: the earlier of the history's first day and, with `copyPast` and no
`pastCopiedAt`, the consent's `pastFrom`; never before `limitedFrom`. Today
2026-12-26:

| # | Entry | consent | limit | first day |
|---|---|---|---|---|
| R1 | no `history`, asked 2026-03-01 | none | none | 2025-03-02 |
| R2 | no `history`, not asked, `linkedAt` 2026-12-20 | none | none | 2025-12-21 |
| R3 | `.from("2026-12-26")`, asked 2026-03-01 | none | none | 2026-12-26 |
| R4 | `.all` | none | none | 1970-01-01 |
| R5 | `.all` | none | 2026-09-21 | 2026-09-21 |
| R6 | `.from("2026-12-26")` | past from 2026-12-01 | none | 2026-12-01 |
| R7 | R6 with `pastCopiedAt` | | none | 2026-12-26 |

A workout tracker's window start stays 20 §7.6's (the link day, or the consent's
`pastFrom`, or the limit). What is earlier comes in only by `picked`.

**Which passes the window bounds.** `reconcileRecentDays` and `healthChanged`
drop the days before it. A day typed through Apple Health (25 §9.5 step 8) is read
whatever the range: it is the person's own log. So where rows are dropped on a
tracker that also saves (a narrower range, another unit), the days
`HealthSource.saved(for:link:)` names are due in the next pass.

### 3.3 The cards

`cards` follows §1.2. The selected card when the step opens:

- first link: the default;
- later, days and sessions: `e` = the later of `was.firstDay` and `first`; the
  card of `start`, `year`, `all` that starts on `e`, else `now` with `e`;
- later, workouts: the first card that starts on or before `was.firstDay`, so
  every run brought in is listed.

Today 2026-12-26, daily unless said:

| # | start | first | was | Cards (first days) | Selected |
|---|---|---|---|---|---|
| C1 | today | 2019-02-03 | nil | start, year 2025-12-27, all 2019-02-03, day | year |
| C2 | today | 2026-10-01 | nil | start, year 2026-10-01, day | year |
| C3 | today | 2026-12-25 | nil | start, year 2026-12-25 | year |
| C4 | today | nil | nil | start | no step |
| C5 | today | 2019-02-03 | 2025-12-26 (linked yesterday) | now 2025-12-26, start, year, all, day | now |
| C6 | today | 2019-02-03 | 1970-01-01 | start, year, all, day | all |
| C7 | today | 2026-09-21 (limited) | 1970-01-01 | start, year 2026-09-21, day | year; saved as it stands: unchanged, `.all` is kept |
| C8 | 2026-12-05, run | 2019-02-03 | nil (take-over) | start, year, all, day | start |
| C9 | 2025-06-01, run | 2019-02-03 | 2019-05-01 | start, all, day | all |
| C10 | 2026-12-05, run | 2019-02-03 | 2026-12-05 (none picked) | start, year, all, day | start |

`choice`, on a later change nil when the first day (never before `first`) or the
set is as it was:

- days: `.from(today)` for `start`, `.from(today − 364)` for `year` (not the first
  shared day), `.all`, `.from(day)`; `now` is never a change;
- workouts, first link: the listed ones that are ticked; `start`: none;
- workouts, later: what was picked, less the listed ones that can be ticked and
  aren't, and the listed ones newly ticked; `start`: only `was.stored`.

`leaving`: days, `was.shownDays` before the new first day; workouts, `was.picked`
less the new set. `staying`: `was.copiedDays` before the new first day; workouts,
`was.stored` when `start` is chosen.

### 3.4 Which workouts are offered, and ticked

`workouts` puts each found workout from before `start` through 20 §7.6's order of
checks (`HealthWorkouts.sorted`, made reachable for it) and says what follows.
`rows` are the tracker's stored entries only: a workout brought in and shown here
alone is `offered`. Of two records of one workout the one in `picked` is kept,
else the plan's choice.

| `sorted` / `kept` says | Standing |
|---|---|
| new, with a column to fill | `offered` |
| held by this tracker, `sameAs`, `matched` | `here`, once for each stored row |
| `elsewhere` | `elsewhere(name)` |
| `deletedHere`, or `sameAs` with its row gone | `deletedHere` |
| `ownWrite`, `otherSport`, `noStart`, `noKey`, `noFigures`, `duplicate`, or another record of one said `here`, `elsewhere` or `deletedHere` | left out, so a second record never brings back what was deleted |

`isTicked`: false when it can't be ticked; else `ticks[rkey]` when there is one;
else, on a first link, true; else whether it is in `was.picked`.

| # | Case | Ticked |
|---|---|---|
| T1 | first link, `all` chosen, new workout | yes |
| T2 | as T1, unticked by hand, then `year` and `all` again | no |
| T3 | later change, 3 of 214 picked | those 3 |
| T4 | as T3, `all` chosen: one from 2019, or one that arrived since | no; `Tick all` ticks it |
| T5 | `here`, `elsewhere`, `deletedHere` | no, and can't be |
| T6 | as T3, `tickAll(true)` on `year`, then `all` | the year's and those 3 |
| T7 | as T3, `year` chosen, 2 of the 3 older than it | `choice` nil: all 3 stay |
| T8 | as T3, one of the 3 copied, `start` chosen | `choice` that one; `leaving` 2, `staying` 1 |
| T9 | as T8, `all` chosen, one of the other 2 unticked | `choice` the copied one and the one still ticked; `leaving` 1, `staying` 0 |

### 3.5 Reading days and sessions

A **slice** is at most 365 days, ending the day before `readFrom` (today when
there is none) and starting no earlier than the window's first day; nil when
`readFrom` is on or before that day.

A pass that read every day from `d` up to there moves `readFrom` to `d`
(`reached`), but only once `HealthSource.firstDay` has given a day for the type:
without one it may have been refused, so it is asked again the next time the app
is in front, and its past comes in if it is allowed later. A slice that ends
before the first shared day isn't asked: `readFrom` goes straight to the window's
first day.

**The past is only shown.** `HealthDue` gains `past: Set<String>`, days to read and
show. A pass puts and deletes copies only for its `days`: the last seven and those
a change named within the last 365. So neither a slice, nor the one reading after
the update, nor the first after a new range or unit brings back a copy that was
deleted or takes out one that Apple Health doesn't give now. An empty answer about
the past is believed only when `firstDay`, asked again then, still gives a day:
else the type may have been refused since, and nothing changes.

**A change that names older days** (`named`) moves `readFrom` up to the day after
the newest of them, and the job reads down from there again. When it names a day
from before the last seven, or something was deleted, that is on disk at once, so a
wake in the background loses nothing.

**Rows are for the tracker they were read for.** After every load and every edit
of a tracker, and before a copy, `readFor` is compared with the tracker as it is. Where they differ, a tracker of days or sessions loses its rows
here and its `readFrom`, and all of the range is read again; a workout tracker:
§3.6. This is `healthFollows`, called for a load as for an edit. And where
`readFrom` is before the range, whatever the limit, the rows from before it go: it
was copied from further back and that is done, or the app was gone before the overlay
was written.

| # | first | readFrom | slice |
|---|---|---|---|
| S1 | 2025-12-27 | nil | 2025-12-27 … 2026-12-26 |
| S2 | 1970-01-01 | 2025-12-27 | 2024-12-27 … 2025-12-26 |
| S3 | 2025-12-01 | 2025-12-27 | 2025-12-01 … 2025-12-26 |
| S4 | 2026-09-21 | 2025-12-27 | nil |
| S5 | 2026-12-26 | nil | 2026-12-26 |
| S6 | 2025-12-27, the limit moved from 2026-09-21 to none | 2026-09-21 | 2025-12-27 … 2026-09-20 |
| S7 | 1970-01-01, a change names 2021-05-05 and 2026-12-20 | 1970-01-01 → 2021-05-06 | 2020-05-06 … 2021-05-05; 2026-12-20 is read now |

### 3.6 Bringing in ticked workouts

`HealthWorkouts.plan` and `needsRoute` gain `picked: Set<String> = []`: a workout
before `windowStart` is skipped `.beforeWindow` unless its rkey is in it. No new
skip reason. What `showWorkouts` puts in place of the window's rows keeps the rows
from before the window whose rkey is picked, and their heart-rate cells.

**One workout, one row.** Whenever the tracker's stored rows change (a load, an
import, a hand log) and before each lot of copies, `pairs` compares the rows shown
here with the stored ones, by day, with the match of 20 §7.6 step 8
(`WorkoutImport.rowIsWorkout`), and puts what it finds in `ledger.sameAs`, which
the view hides already.

**A deleted uuid doesn't name its row for certain.** An rkey holds the start and
ten bits of the uuid, so among 5,000 rows one deleted uuid fits about five.
`maybeGone` gives those; Apple Health is asked for the workouts of each one's day,
and only a row whose rkey it doesn't give goes, out of `picked` in the entry and
the consent too.

| Then | On this device | A copy |
|---|---|---|
| not ticked | not shown, not copied, listed next time | none |
| ticked later | comes in | with the box |
| unticked later, shown only here | goes | none |
| unticked later, copied | can't be: `Already here.` | stays |
| deleted in Apple Health | goes | stays (I-85); one that still waits to be sent goes too |
| edited in Apple Health (its old record deleted, a new one added) | the old goes; the new is listed, unticked | the old copy stands and the new is `Already here.` (`sameWorkout`) |
| copied and deleted in the app | stays away (`ledger.copied`), listed as `You deleted it here.` | not made again |
| a column or the routes setting changes | its rows from before the window go and are read again | a copied row keeps what it has |
| the sport changes | every row and tick goes | stays |

### 3.7 How a past copy is stamped

As today, field for field; the web and the server see nothing new.

| | Days, sessions | Workouts |
|---|---|---|
| rkey | `deterministicEntryRkey` (day), `eventRkey` (session) | `importRkey("healthkit:" + uuid, startedAt)` |
| `date` | the figure's day | the start's local day |
| `createdAt` | `{date}T12:00:00.000Z`, or `startedAt` | `startedAt` |
| `auto`, `backfill`, `visibility` | `true`, `true`, `unlisted` | the same |
| the rest | `HealthDerivation.record` | `importWorkouts`' row, without `hr` and `hrMax`; its private columns and route in the part |

So, all as for today's past copies: no XP, not in a feed or on a profile, never
posted to Bluesky, never the answer to a check-in, never a reminder's business. A
challenge that counts the tracker counts its own days. On this device more days
may finish a goal or lengthen a streak, which `GoalWatcher` can celebrate once, as
after today's first read; the three sessions presets that are ticked rather than
measured (`meditated`, `workedOut`, `brushedTeeth`) read the same way.

## 4. Consent

1. **The gate.** `HealthGate.publish` gains `rkey: String? = nil`. Its last lines:

   ```swift
   if isOnOrAfter(day, copy.from) { return .publish(backfill: false) }
   if mode == .copyPast {
       if copy.copyPast, let first = copy.pastFrom, isOnOrAfter(day, first) { return .publish(backfill: true) }
       if let rkey, copy.picked?.contains(rkey) == true { return .publish(backfill: true) }
   }
   return .hold(.beforeFrom)
   ```

   Everything before them (sensitive, flags, link, `syncHere`, words version,
   `staleConsent`, repo, scope) holds a past copy as it holds today's. The drain's
   `healthHold` passes the op's rkey, so a copy queued under a wider agreement is
   dropped.
2. **What the box writes** (`renewed`). The consent of the copy step just answered,
   or the one held, with only this changed: `confirmedAt` now; days and sessions
   `copyPast: true` and `pastFrom` = the first day the box named (for `all` the
   first shared day, not `dawn`); workouts `picked` = what was there and the chosen
   ones it didn't cover; `pastCopiedAt` nil. `from`, `scope`, `repo` and `origin`
   stay: from which day new figures are copied isn't asked again.
3. **When it is offered.** Copying runs on this device (`copyHold` nil, or agreed a
   moment ago in this sheet) and `uncovered` isn't nil. Days: the chosen first day
   is before `pastFrom` (with `copyPast`), or before `from`. Workouts: any chosen
   one that is neither stored, nor in `picked`, nor in the `pastFrom` range. When
   copying waits for something (`widened`, `staleConsent`, `repoChanged`) the box
   isn't there and the section's own button comes first.
4. **Not ticked**: the consent stays word for word. A wider range alone never
   copies more.
5. **Done is done.** `pastDone` moves to the oldest day of each lot as it is queued,
   and only days before it are ever queued again. It outlives a cut, a stop and a
   wider agreement; the first of them writes it for a receipt of today's (§2.2).
   When queued copies are taken out unsent, by a change here or by the drain's gate,
   it moves up to the day after the newest of them. A copy someone deleted by hand
   while others were still to be made or sent would then be made again, so
   `pastDeleted` keeps its rkey (`keepDeleted`), through a stop, an archive and every
   later agreement, for as long as the consent is there. One the host may have, its
   answer lost, counts as done once a load finds it there (`countCopied`). A
   workout's `ledger.copied` says the same by key.
6. **Narrowing cuts it** (`cut`): `pastFrom` moves up to the new first day, and
   `copyPast` goes once that is on or after `from`; `picked` keeps only what is
   still chosen. Copies stay. **`Stop copying earlier {days}`** (`stopped`):
   `copyPast` and `pastFrom` go, and `picked` keeps only what is stored. What was
   shown stays shown (§2.3). In both, queued copies it no longer covers leave the
   outbox at once.
7. **The copy step's own box** (`Also copy the {214 days} already here`) stays for
   someone who turns copying on later, now always ending `They’re copied while the
   app is open.` (one: `It’s copied`). A workout tracker's agrees to `pastFrom` = the first day shown in
   its window and `picked` = the ticked ones shown from before it, not to every run
   since the oldest of them. The flow is given both (`firstDayHere`, `pickedHere`).
8. **Asked again** as today: another type, sport, repo, a wider scope, or a newer
   `minimumWordsVersion`. A wider scope's agreement (`renewing`) carries `picked`,
   `pastDone`, `pastDeleted` and `pastCopiedAt` with the days it carries today. `consentVersion`
   stays 1: the box says what the copy step's box says, and no line of the
   confirmation means something else.
9. **The kinds that never leave** have `destination` `.device` throughout, so no
   box, and the gate holds them first.

| # | Consent (`from` 2026-12-26) | Asked | Decision |
|---|---|---|---|
| G1 | `copyPast` from 2019-02-03 | 2020-05-01, `.copyPast` | publish, backfill |
| G2 | no past, `picked: [a]` | a, 2020-05-01, `.copyPast` | publish, backfill |
| G3 | as G2 | b, 2020-05-01, `.copyPast` | hold `.beforeFrom` |
| G4 | as G2 | a, `.forward` | hold `.beforeFrom` |
| G5 | as G2, `rkey` nil | 2020-05-01, `.copyPast` | hold `.beforeFrom` |
| G6 | as G1, cut to `.from("2024-01-01")` | 2023-12-31 | hold `.beforeFrom` |
| G7 | as G1, cut to `.from("2026-12-26")` | 2026-12-25 | hold; `copyPast` false, `pastFrom` nil |
| G8 | today's receipt, `pastFrom` 2025-12-27; range now `.all` | 2020-05-01 | hold `.beforeFrom` |
| G9 | G2 on a heart-rate link | a | hold `.sensitive` |
| G10 | G2 with the tracker's scope widened | a | hold `.widened` |

| # | Before | Then | After |
|---|---|---|---|
| N1 | today's receipt, `pastFrom` 2025-12-27, `pastCopiedAt` | the box, from 2019-02-03 | `pastFrom` 2019-02-03, `pastDone` 2025-12-27, no `pastCopiedAt`: a day deleted since stays deleted |
| N2 | `pastFrom` 2019-02-03, `pastDone` 2023-05-01 | cut to `.from("2025-12-27")` | `pastFrom` 2025-12-27, `pastDone` 2023-05-01: nothing left |
| N3 | as N2 before the cut, 2023-05-01 to 2023-06-19 queued | cut to `.from("2025-12-27")` | those leave the outbox, `pastDone` 2023-06-20 |
| N4 | `picked: [a, b]`, a stored | stopped | `picked: [a]` |
| N5 | `picked`, `pastDone`, `pastDeleted`, `pastCopiedAt` | a wider scope agreed | all four kept |

## 5. Cost

### 5.1 Measured

TrackerKit's own code as built, on this Mac (M3 Pro), 26 December 2026, a release
build, processor time, other builds running. An iPhone is slower and wasn't timed.
HealthKit isn't in these figures: nothing of it runs on macOS, and only a phone has
years of real data (§6.5). The two rows with a fake Apple Health or host count its
work too.

| ms | 365 days | 3,650 days | 8 trackers of 3,650 |
|---|---|---|---|
| overlay file: size | 0.12 MB | 1.2 MB | 9.4 MB |
| encode and write it (off the main actor) | 4 | 29 | 230 |
| read it at launch (on the main actor) | 2 | 16 | 138 |
| every tracker's view the first time, as at launch | 0.3 | 3 | 27 |
| one figure changed, then every tracker's view | 0.5 | 4 | 5 |
| tracker page: head, tiles, month, week, 50 of History | 2 | 17 | 19 |
| all of History as lines | 2 | 15 | 18 |
| goal watcher's look at every tracker | 1 | 9 | 76 |
| the job reads all of it, from a fake Apple Health | 4 | 73, in 10 slices | 549, in 80 |
| what the section says is left to copy | 0.4 | 3 | 3 |
| a lot of 50 chosen, read again and queued | 5 | 23 | 21 |
| all of it copied, to a fake host | 190 | 4,750 | not timed |
| memory, rows and view | 1 MB | 7 MB | 30 MB |
| memory after such a launch, with what reading the file leaves | 2 MB | 13 MB | 62 MB |

| 5,000 workouts | ms |
|---|---|
| `plan` of all; of 50 | 51; 0.5 |
| the list, read and put into words (off the main actor) | 114 |
| all brought in without routes; with them, in 100 portions | 123; 981 |
| what the section says is left to copy | 9 |
| a lot of 50 chosen, read again and queued | 22 |
| overlay file with routes: 8.7 MB, write; read at launch | 167; 47 |
| page's bests; its latest route | 48; 18 |
| `importWorkouts`, 50 into 5,000 | 9 |
| a drain pass's start with a lot queued | 0.2 |
| memory, rows with routes | 32 MB |

What follows from it:

- **Screens and the file stand ten years as they are.** So does the launch with one
  or two such trackers; eight add 165 ms here, the file and then the first view,
  and more on a phone, which §6.5 times. `HealthDerivation.view` keeps the rows in
  the order they are in: taken from a dictionary they were sorted anew, which made
  that first view 155 ms. The overlay is still read in `init`, before anything is drawn: one that came
  later would let `GoalWatcher` take its first look without it and celebrate old
  goals, and draw trackers empty.
- **The view is made per tracker.** Before, one tracker's new figure worked out every
  tracker's rows again (162 ms with eight), and eight trackers bring ten years in as
  80 slices. `HealthView` keeps each tracker's rows with all they came from (its record, its
  stored list, its overlay list and heart-rate cells, its link and entry, its ledger
  entry, and whether `readsHealth` lets it) and makes only those that differ.
  Comparing an array that wasn't touched costs nothing in Swift.
- **Past copies are queued 50 at a time**, so that a stop or a closed app has 50 to
  take back or send, not thousands, and each lot is read again just before.

### 5.2 What HealthKit is asked

| Question | Query | When |
|---|---|---|
| the first shared day | `HKSampleQueryDescriptor`, limit 1, by start ascending, one per sample type, leaving out this app's own source and what the read itself leaves out (of sleep, all but asleep); a workout's by its activity | before the step; by the job once a launch, and after an empty answer |
| a year of days | today's: the last 14 days one by one, older ones in one `HKStatisticsCollectionQuery`; the types read as samples (sleep, mindful minutes, stand hours, mood, brushing, workout sessions) one sample query for the slice | the job |
| a year of sessions | today's `events`, with an end | the job |
| the past workouts | `workouts(sport:since:until:)`, one query, figures from the workouts themselves | the list; again to bring ticked ones in |
| the days or workouts of a lot | the same three | just before it is queued |
| a route | `route(of:visibility:)`, one workout at a time | after the ticks, and again before its lot; never for the list |

A year at a time bounds what the sample types hold in memory (about 11,000 sleep
samples a year from a Watch) and `nights`, which compares every night with every
sample. In N6.3c's check 22 runs with their routes took 0.7 s on a simulator, some
30 ms each, so 5,000 routes are minutes. All of it is off the main actor, the
list's rows and the plan too. Closing the sheet cancels its task; an answer that
comes after that is dropped.

### 5.3 The job

`Store/TrackerStore+HealthPast.swift`. One job per account, one task, idle unless
there is work.

`continueHealthPast()` starts it unless it runs. It is called at the end of
`reconcileRecentDays`, after `applyHealth`'s own pass, after a change that named
older days or saved routes, once a tracker that was edited or unarchived has been
read again, after a stop, when a hold is let go and when a pause ends. The job runs while the account is the same (`generation`),
`mayWrite(did)`, the app is in front (`health.isInFront`, there already), and any
tracker has a step to do. It gives each tracker that reads here one step in turn,
the first that applies:

1. **Send** one past copy of it that waits in the outbox, and its part after it.
   Not while a load is under way, during a pause, or while the tracker is held
   (below), and not before Apple Health was asked for what waits since the app was
   opened and since anything changed there (`readWaiting`). §5.4 says how.
2. **Read.** Days and sessions: the next slice, as an ordinary
   `syncHealth(uri, HealthDue(past:))`, so it shares the tracker's pass, its locks
   and its checks, and what comes in meanwhile is served between slices. Workouts:
   the picked that are neither shown, stored, in `ledger.copied` nor in
   `ledger.sameAs`; the first time, one `workouts` query from the earliest one's
   day (its rkey's time) to the window's start, kept for the job; then
   `plan(picked:)`, shown: all of them at once with the tracker's routes off, else
   the newest 50, their routes read first. A tracker whose step failed or got
   nowhere waits for the next `continueHealthPast`; a pick that Apple Health
   doesn't give is asked for once per launch and not counted as left.
3. **Copy**, with every entry read (`hasReadEntries`), all of the range read, no
   past copy of it in the outbox and the tracker not held. `toCopy` takes the
   newest 50 rows shown here from before `pastDone`, else `copy.from` (workouts:
   `copy.from`), that no stored row, `ledger.copied` or `ledger.sameAs` holds and
   the gate allows. **They are read again first**: days and sessions as `past` days
   of a pass, workouts by one query over their span, and the route of each that is
   shown with one. What comes back is shown and copied; what doesn't, goes from here.
   A day that Apple Health shares no longer (its limit moved) can't be read again, so
   it isn't copied, and holds nothing up. An empty answer that isn't believed (§3.5)
   changes nothing, and the tracker waits. Days and sessions go through `enqueueBatch` with
   `HealthDerivation.record(…, backfill: true)`; workouts through one
   `importWorkouts`, as `copyWorkouts` prepares them (no `hr` or `hrMax`, private
   cells only where there is a place for them, `ledger.copied`), their heart-rate
   cells moved beside the stored row.

A tracker's past is copied (`healthPastCopied`, as today) when there is no slice
left before `pastFrom`, or no agreed pick that Apple Health gives is missing, and
`toCopy` is empty: so once the host has the last lot. A workout window with nothing
in it is believed while `firstDay` gives a day. Rows shown from before the
range, which were there to be copied, then go from the overlay (§3.5).

This takes the place of `copyHealthPast` and of the past half of `copyWorkouts`: a
pass itself copies only what is on or after `from`.

**Held.** While a sheet about a linked tracker is open, S holds its past copying:
none is queued or sent. `healthPast` waits for one already on its way. Holds are
counted, since two windows may each have a sheet, and kept in memory.

### 5.4 The queue and the host

The reference host allows 5,000 points an hour and 35,000 a day for an account; a
create is 3, an update 2, a delete 1
([rate limits](https://bsky.network/docs/rate-limits)). `applyWrites` costs the
same per record, so it wouldn't help. A tenth is left for the person: 1,500 copies
an hour, 10,500 a day. (A relay's default for a small host of one's own is 2,600
events an hour and 21,000 a day, so that is under it too.) The person is told how
many are left, not how long: it depends on the host and on the app being open.

- **`flush()` never sends a past copy.** An op is one when its origin is `health`,
  it is a put and its record has `backfill`; its part goes with it. (A workout
  that reached this phone more than 48 h late is `backfill` too, and goes the same
  way; the gate still asks only for its day.)
  `DrainOrder.split(_:) -> (now: [OutboxOp], past: [OutboxOp])` keeps the order
  inside each. A pass sends `now` and leaves `past` in the outbox. The job sends
  those one entry at a time with a pass's own checks (the leak rule, `healthHold`,
  what a refusal decides). It waits for a pass under way, and a `flush()` that comes
  meanwhile waits for that one entry and then makes its own pass. So a log, a pull
  to refresh, a load or a sign-out waits for one entry at most, and nothing of it
  goes in the background.
- **What waits is still Apple Health's.** A lot is read again just before it is
  queued, but it may wait through a pause, a relaunch or days without a connection.
  So its days, or its workouts, are asked for again before the first of it goes, and
  after every change there or of the tracker. A copy whose figure is another now is
  queued again as it is shown (`followWaiting`); one that is gone, or from a day that
  isn't shared any more, is taken out and is done with. An answer that isn't believed
  (§3.5) sends nothing.
- **Never over an entry.** A past copy, and any copy of a workout, is only ever a new
  entry, so it is put with `swapRecord: null` (03 §3.5 `SwapRecord.absent`): a day
  logged by hand elsewhere since this device last looked stays, and so does a copy
  whose answer was lost and that someone wrote on since. The host's `InvalidSwap` is no
  refusal: the copy leaves the queue without a word and the account is read again.
  Every load takes out the copies that wait under the key of an entry it read, so a
  second device with the same Apple Health doesn't ask the host about each of them.
  Its private part is dropped with it, unless the entry there may be this very copy.
  A space's `putRecord` has no such swap: there the host is asked for the entry just
  before (25 §9.5 step 4).
- **Deletes are never past copies.** What *Delete them* takes back goes with every
  other write, in the background too: public data that someone wants gone doesn't
  wait. 3,650 of them are 3,650 requests, as deleting a tracker with as many
  entries is today.
- **The pause.** `putRecord` and `spacePutRecord` of `StoreServices` give back the
  `RateLimit?` the backend's proxy already sends (`limit`, `remaining`, `resetIn`;
  `docs/design/account-deletion.md` §9.2). After any write with under a tenth left
  (`AccountDeletion.roomWait`) no past copy goes until `resetIn` has passed. A 429
  to a past copy pauses them for `AccountDeletion.limitWait` (what it asks,
  doubling to 15 minutes) and doesn't delay other ops. It is kept in memory: after
  a relaunch the first answer says it again. A host or a space that says nothing
  leaves the 429.
- **One refused for good** is dropped with today's toast, once, and that tracker's
  past waits until the app is next started: the host would refuse the rest too.
- **They aren't "unsaved changes".** `SyncStatus.pending`, `changesLeft` and the
  questions before a sign-out or a switch count and wait only for what isn't a past
  copy. Those queued stay for their account at a switch. At a sign-out they go from
  the outbox (`forgetHealth(did:)`), where the person's own changes stay: they are
  figures of Apple Health's, and nobody is told that they wait. An account found
  emptied at its next sign-in (`account-deletion.md` §4.6) takes them with the rest
  of its queue, and the toast counts only the rest.
- **Closed halfway:** about 50 are in the outbox and go next time; the rest are
  rows of the overlay, found again by `toCopy`.

What thousands of copies cost afterwards, whoever reads them: a load lists entries
100 at a time, one request after another, on the web too. One tracker of ten years
is 37 requests; eight are 29,200 entries and about 292 requests at every load, where
eight of one year are about 30. The web's saved copy of the account has about 5 MB
and stops being renewed past it (its first paint is then an older one, and the load
that follows is right); a visitor's page reads 10,000 of a tracker's entries, and
says so when there are more. §8.

## 6. Building it

### 6.1 The contract

What the two halves say to each other, beside the types of §3.1. What `HealthSource`
gained has a default in TrackerKit (no first day; `events` without an end), which only
a fake uses.

```swift
// HealthLinkFlow
/// §1.1's first two conditions: S asks `healthPast` only when it is true.
public var wantsPast: Bool { get }
public var past: HealthPastStep?                              // while step == .history, and on the outcome after it; else nil
Step.history
HealthFlowEvent.next(request:save:limitedFrom:past: HealthPastStep? = nil)
HealthSystemResult.completed(save:limitedFrom:past: HealthPastStep? = nil)
HealthFlowEvent.setRange(HealthPastRange), .setDay(String), .tick(String, Bool), .tickAll(Bool),
    .pastRead([HealthPastWorkout]?), .choosePast              // and today's .setCopyPast, .retry, .cancel, .done
public static func history(_ choice: HealthChoice, past: HealthPastStep, held: CopyConsent?, device: DeviceWord) -> HealthLinkFlow
public var pickedHere: Set<String>                            // beside firstDayHere, for the copy step's own box
public var pastBox: (from: String, count: Int)?               // nil: no box; count: workouts, else 0

// TrackerStore
/// nil when Apple Health couldn't be asked, or didn't answer in three seconds;
/// `first` nil when it shares nothing before the start.
func healthPast(_ choice: HealthChoice, for tracker: TrackerRef) async -> HealthPastStep?
/// Those before the start; nil when they couldn't be read.
func healthPastWorkouts(for tracker: TrackerRef) async -> [HealthPastWorkout]?
/// From a linked tracker's sheet opening, before `healthPast`, to its closing (§5.3).
func holdHealthPast(_ trackerURI: String)
func releaseHealthPast(_ trackerURI: String)
/// "Stop copying earlier days", with its toast.
func stopHealthPast(_ trackerURI: String)

// HealthStanding.past, HealthActiveLink.past; nil when it reads nothing here
public struct HealthPastStanding: Sendable, Hashable {
    public var firstDay: String                               // never before what is shared
    public var isAll: Bool
    public var isCut: Bool                                    // days: the range begins before a limited window. workouts: there is one
    public var picked: Int                                    // earlier workouts here, copied ones among them
    /// Days or sessions older than the newest slice are still to read, and Apple Health gives them.
    public var isReading: Bool
    /// Past copies are agreed and not all made.
    public var isCopying: Bool
    /// Picked workouts still to show; once there are none, rows to copy. 0 while `isReading`.
    public var left: Int
    public var isBringingIn: Bool                             // `left` is of the first kind
    public var resumesAt: Date?
}

// HealthStanding.pastCopies, HealthActiveLink.pastCopies; nil when it holds none: the row's older copies (§1.4)
public struct HealthPastCopies: Sendable, Hashable {
    public var firstDay: String
    public var count: Int                                     // days, sessions or workouts
}

// HealthStanding.Earlier, whose count and firstDay stay the copy step's words
public var agreesFrom: String?                                // the first day shown but for picked workouts; S: firstDayHere
public var picked: Set<String>                                // the picked workouts shown; S: pickedHere

// HealthFirstFigures.init gains `since: String? = nil`: S gives `standing.past?.firstDay`

// HealthSectionAction.history, .stopPast

// HealthWords+Past.swift; the section's words stay behind HealthWords.section and actionLabel, which gains
// the preset, since both new labels name its days, sessions or runs: S gives the linked one
static func actionLabel(_ action: HealthSectionAction, _ device: DeviceWord, _ preset: HealthPreset? = nil) -> String
static let pastTitle: String, pastFirstDay: String                     // "How far back?", "First day"
static func pastLegend(_ p: HealthPreset) -> String
static func pastCard(_ card: HealthPastCard, _ p: HealthPreset, _ c: Context) -> HealthCardWords     // description "" for none
static func pastNotes(_ step: HealthPastStep, _ p: HealthPreset, tracker: String, _ c: Context) -> [String]   // §1.2 parts 3, 4
static func pastBox(from: String, count: Int, _ p: HealthPreset, _ c: Context) -> HealthCardWords
static func pastPrimary(_ step: HealthPastStep, box: Int, _ p: HealthPreset, _ c: Context) -> String   // box: its number while it is on, else 0
static func pastFound(_ n: Int, _ p: HealthPreset, locale: Locale) -> String    // the legend, and announced; 0: the line of §1.3
static func pastTicked(_ n: Int, _ p: HealthPreset, locale: Locale) -> String   // announced
static func pastTickAll(_ areTicked: Bool) -> String                   // "Tick all", "Untick all"
static func pastRow(_ standing: HealthPastWorkout.Standing) -> String?
static func pastUnread(_ p: HealthPreset) -> String                    // the list couldn't be read
static func pastNothing(_ step: HealthPastStep, _ p: HealthPreset, _ c: Context) -> String   // §1.4's one line
static let pastNoAnswer: String                                        // the error toast
static func pastStopped(_ p: HealthPreset?) -> String                  // `stopHealthPast`'s toast
static func copyingRow(_ p: HealthPreset, past: HealthPastStep?, _ c: Context) -> HealthRowWords       // §1.5

// HealthSource
/// The local day of the first figure another app or device gave it, by the same rules as its
/// reading (a night's is the day it ends on); nil: none.
func firstDay(metric: String, sport: SportID?, cal: JSCalendar) async throws -> String?
func events(_ link: HealthLink, of tracker: TrackerRef, since: Date, until: Date?, cal: JSCalendar) async throws -> [AutoEntryDiff.Derived]
```

The flow, exactly:

- While `wantsPast`, S asks `healthPast` before `.next` when Apple Health would ask
  nothing, else before `.completed`, and gives it with that event. Where the flow
  would call `finish(asked:)` from the answer or from `afterCopy`, it opens
  `.history` instead when `wantsPast` and that step's `first` isn't nil, and keeps
  `asked` for later. Given nil it goes as today, so 25 §9.6's vectors stand.
- `.setRange` and `.setDay`: an earlier first day than before turns `copyPast` off.
  On a workout's step, a card but `start` with `found` nil sets `isReading`; with
  `found` in, `[.announce("{214 runs} found")]`. S reads the list whenever
  `past.isReading` turns true, in a task that ends with the sheet, and answers with
  `.pastRead`, which ends `isReading`: nil sets `hasFailed`, and `.retry` starts it
  again; rows are `found`, with the same announcement.
- `.choosePast` does nothing while a list it needs isn't in, failed or not. From
  `history(…)` with `choice` nil and the box off: the blocker. Else `finish`, whose
  `HealthApply` has `past` (on a first link always, `.year` too) and, with the box
  on, the consent of §4. From `history(…)`: `keepsRecord` true, `.toast("Saved.")`,
  closed.
- `.cancel`: closed, nothing applied. Every other event of the step changes only
  `past`, and clears the blocker.

| # | From | Event | To, and effects |
|---|---|---|---|
| F1 | waiting, new steps link, `past.first` 2019-02-03 | `completed` | `.history`, none |
| F2 | F1 | `choosePast` | `.outcome`; `apply` with `past: .days(.from("2025-12-27"))` |
| F3 | F1, `past` nil or its `first` nil | `completed` | `.outcome`; `apply` with `past: nil` |
| F4 | F1 | `setRange(.all)`, `choosePast` | `past: .days(.all)`, `consent` nil |
| F5 | F1 after `confirmCopy` | `setRange(.all)`, `setCopyPast(true)`, `choosePast` | `consent {from: today, copyPast: true, pastFrom: "2019-02-03"}` |
| F6 | F1 after `confirmCopy` | `setCopyPast(true)`, `setRange(.all)`, `choosePast` | the box went off: `consent {from: today, copyPast: false}` |
| F7 | F1 | `cancel` | `.closed`, `[.close]` |
| F8 | new run link | `setRange(.all)` | `isReading`; `choosePast` does nothing until read |
| F9 | F8, 3 found, one unticked | `choosePast` | `past: .workouts` of 2 |
| F10 | F9 after `confirmCopy`, the box on | `choosePast` | `consent.picked` = those 2, `copyPast` false |
| F11 | `history(…)` on `year` | `choosePast` | blocker `Nothing has changed` |
| F12 | `history(…)`, `held` with no past | `setCopyPast(true)`, `choosePast` | `past` nil, consent renewed with `pastFrom` 2025-12-27, `from` as it was; toast, closed |
| F13 | `history(…)`, `held.pastFrom` 2019-02-03 | `setRange(.year)`, `choosePast` | `past: .days(.from("2025-12-27"))`, no consent; the store cuts the held one |
| F14 | firstRun, scope, askingAgain, copyingHere | their events | never `.history` |
| F15 | newTracker | `choosePast` | `[apply, close]` |
| F16 | `history(…)` of runs, 3 picked | opened | `isReading` |
| F17 | scope, `renewing` with `picked`, `pastDone`, `pastDeleted`, `pastCopiedAt` | `confirmCopy` | the new consent has all four |

`applyHealth`, in `keepHealth`'s one write:

- an entry of days or sessions that reads and has no `history` gets the one it
  stands for, before its receipt is replaced (§2.2); one that starts to read or
  changes type gets `standard`, or for workouts nothing; one that no longer reads
  has neither key;
- with `past`, `history` or `picked` becomes it (an empty set is nil), and the
  consent in force is `cut` to it.

After the write: queued past copies the gate now holds are taken out
(`purgeHealthPuts`, those alone) and `pastDone` follows (§4.5); rows shown from
before the new first day go, but those typed through Apple Health, and `readFrom`
moves up to it; rows of workouts no longer picked go. The first pass reads, with
`force`, the last seven days as `days` and the newest slice as `past`, in place of a
fixed 365 days; then `continueHealthPast()`.

### 6.2 K: TrackerKit

| File | What |
|---|---|
| `Util/Health/HealthPast.swift`, `HealthPast+Workouts.swift` (new) | §3 |
| `Util/TID.swift` | `TID.micros(of:) -> Int?`, a TID's time, for a pick's day |
| `Util/Health/HealthConsent.swift`, `HealthGate.swift` | the keys, `rkey` |
| `Util/Health/HealthLinkFlow.swift` | the step; `renewing` |
| `Util/Health/HealthWorkouts+Plan.swift` | `picked`; `sorted` for the list |
| `Util/Health/HealthWords+Past.swift` (new), `+Section`, `+Sheet`, `HealthWords.swift` | §1's words. `Context` gains `today: String = ""` (in the contract commit; S fills it in), and `date` prints a day of another year with its year (`.monthDayYearShort`): the `History` row, `limited`, `copyPast` and this step all use it |
| `Util/Health/HealthFirstFigures.swift` | bars from the range's first day |
| `Util/Health/HealthSource.swift` | §6.1; `events(until:)` |
| `Store/HealthOverlay.swift` | `readFrom`, `readFor` |
| `Store/TrackerStore+HealthPast.swift` (new) | the job: holds, `stopHealthPast`, a slice read, a lot copied, `readWaiting`, what is sent, the pause |
| `Store/TrackerStore+HealthPastAsked.swift` (new) | what a screen asks: `healthPast`, `healthPastWorkouts`, the standing |
| `Store/TrackerStore+HealthPicks.swift` (new) | ticked workouts: brought in, copied, asked for again |
| `Store/TrackerStore+HealthRange.swift` (new) | the range in force, the first shared day, what a changed tracker or range does to what is shown |
| `Store/TrackerStore+Health.swift`, `+HealthWorkouts`, `+HealthApply`, `+HealthView`, `+HealthStanding`, `StoreHealth.swift` | the window, `HealthDue.past`, `readFor`, pairs, no `copyHealthPast`, the view per tracker, `past` in the standing |
| `Store/Pure/DrainOrder.swift`, `TrackerStore+Drain.swift`, `+Lifecycle`, `Store/Core/StoreEnvironment.swift` and the `Net` side | `split`, one entry at a time, the pause, `RateLimit?` handed back, what `pending` counts |

Tests (`Tests/TrackerKitTests`): `Health/HealthPastTests` (R, C, T, S, N, `choice`,
`toCopy` with a day of several sessions, `pairs`, `maybeGone` with a second row that
fits), `Health/HealthPastWorkoutTests` (the list, S's table), `HealthLinkFlowTests`
(F), `HealthGateMatrixTests` (G; every hold reason with a picked rkey),
`HealthConsentTests` (every new key there and back; today's file byte for byte when
none is set; a bad `history`), `HealthWordsTests` (every line of §1, one and many, in
two locales, a day of this year and of another), and in `Store/`
`HealthPastPassTests` (reading and copying), `HealthPastPicksTests` (workouts),
`HealthPastDrainTests` (sending) and `HealthPastKeptTests`:

- everything over ten years: slices newest first, each a year; a wake between two
  is served; `readFrom` after each; nothing after the last;
- no first day: `readFrom` stays; the type allowed later comes in; only this app's
  own samples: the same; a limit that moves back brings the days it opened;
- a sample five years old: shown under `.all`, not under `From today`; named in the
  background, read when next in front, after a relaunch too;
- from today: a wake naming last month shows nothing; a day typed through does;
- a unit changed, here and by a load: every day comes again in the new one, a typed
  one from before the range too, and nothing is copied in the old one;
- a copy deleted in the app: not made again by a slice, the reading after the
  update, a new range, a renewed or a wider agreement; a stored copy Apple Health
  doesn't give now: not deleted by any of them;
- a figure deleted in Apple Health before its lot: not copied, and gone from here,
  the last one too; an empty answer without a first day: nothing copied, nothing gone;
- narrowed: rows gone, copies still stored, consent cut, the queued ones it no longer
  covers out of the outbox;
- held: nothing queued or sent until let go, two holds counted; stopped: the rest
  not copied, the range as it was, the box offers it again and it goes on from there;
- asked again by Apple's sheet: an entry of today's keeps its first day;
- a relaunch in the middle, of reading and of copying: nothing twice, nothing lost;
- unlinked, deleted, archived, another account, flagged for deletion, in the
  background: nothing read, shown or queued after it;
- today's entry with none of the new keys: the same rows as before, read once more;
- ticks: only those; one deleted in Apple Health, with another row its uuid fits;
  one deleted in the app; one imported from a file or logged by hand afterwards: one
  row, no copy; a column turned on; another sport; 120 with routes in three
  portions, without routes in one;
- copies: 50 and the rest of a day at most in the outbox; rkeys and records equal to
  today's past copies; none of heart rate;
- the drain: `flush()` sends none; a log, a refresh and a sign-out made meanwhile
  wait for one entry; deletes of copies go in the background; a tenth left pauses and
  `resetIn` ends it; a 429 pauses only them; `pending` never counts them; one refused
  for good ends that tracker's until a relaunch;
- what someone did beside copies (`HealthPastKeptTests`; `swapRecord` as it goes
  over the wire in `LiveStoreServicesTests`): a note on a copy, or
  its Undo, after a stop and on another device; a session's times, category and note,
  through a pass and its deletion in Apple Health; a day logged elsewhere, today's too,
  and one corrected there and deleted in Apple Health; a copy whose
  answer was lost; a second device; another scale, here and by a load; a figure or a
  workout changed or deleted in Apple Health, through a relaunch too; a copy deleted
  and then archived, stopped, narrowed or relaunched, and agreed to again;
- the view: remade for a heart rate alone, for Archive and for another reader of the
  sport; not for another tracker's figure; a store made over a kept file has its
  rows in the first view.

### 6.3 S: the screens and HealthKit

| File | What |
|---|---|
| `Tracker/Screens/Health/HealthHistoryStep.swift` (new) | the step: `SheetScaffold`, `ChoiceGroup`, the date row, the notes, the box, `CheckboxList` |
| `HealthLinkSheet.swift`, `HealthLinkModel.swift` | the step's page; `past` with both answers (`askFirst`, `answered`); the list's task while `isReading`; the hold, from opening to closing; `history(of:tools:) async` beside `scope(of:tools:)`; the outcome's row and notes |
| `HealthSettingsSection.swift`, `AppleHealthModel.swift` | the two actions, the first busy while asked; the notes |
| `Platform/Health/HealthReads.swift`, `HealthSync*.swift`, `HealthKitStore.swift` | `firstDay`; `events(until:)`; `HealthQuery` can leave out this app's own (`isOthers`), take part of a type (`part`: sleep that is asleep, a workout's activity) and end (`until`) |
| `Platform/Health/HealthLinkRegistry.swift` | `HealthChange` names every day, however old: the filter of 365 days goes, and the same number stays as the most days one long sample names |
| `App/Preview/PreviewHealth.swift` | §6.4 |

Reuse: `ChoiceCard`, `FieldLabel` and `DatePicker` as in `DayPicker`,
`CheckboxLabel`, `CheckboxList` (lazy above its own threshold) with the import
sheet's row settings, `PrivacyNote`, `LoadingRegion`, `FormNote`, `HealthBlocker`.
No new primitive. New tracker and first run need no change of their own: the sheet
they open has the step, and `HealthApply.past` is applied with the rest.

Tests, in `ios/TrackerTests` (`ViewModels/`, `Platform/`) and `HealthUITests`:
`HealthLinkModelTests` (the step from settings, from New tracker, from a take-over;
none when nothing is shared or nothing answers; the list read as it opens on a card
with one, its task cancelled on close; the hold let go however it closes),
`HealthReadTests` (`firstDay` for a quantity, a night after hours only in bed, a
sport, this app's own samples alone, nothing; `events(until:)`),
`HealthObserversTests` (a change five years old named), `HealthNewTrackerTests` (put
away on this step: no tracker; ticks applied once it is made). Shots, iPhone and
iPad, light and dark, and one at the largest text size: the step for steps, for runs
with the list, with the box, the date row, a limited window, a later change with what
goes and stays, the empty line, a failure, the section with each note and `Stop
copying earlier days`.

### 6.4 Sample data

- **Preview**: `-health history`: what `samples` has, and one steps, water and sleep
  sample a day, and a weight and ten mindful minutes a week, back to 3 February 2019;
  214 runs over those years before today (two in the last month are the sample
  account's own rows, so `Already here.` is drawn) and one ride. `-health history-limited` shares from 21 September,
  `history-many` has 4,000 runs, and `history-unread` can't read its workouts.
  `-health-sheet history` opens the step on a first link with `all` chosen:
  `history-default` as it opens, `history-day` with the date row, `history-copy`
  copied and with the box on, `history-change` a later one that takes in less.
- **Simulator, real HealthKit**: copy `tmp/n63b-optin/seed` (`Seed.swift`,
  `build.sh`; bundle `to.atpota.healthseed`) into the item's own `tmp` folder and
  add `-years 10` (a steps sample a day and a weight a week, saved 1,000 at a time)
  and `-runs 400` (a run every nine days back, distance and energy, every tenth with
  a route). `-wipe` takes out all it wrote. Drive the app as
  `tmp/n63b-optin/e2e.sh` does, through `shoot` or `app test` only.
- **Kit tests**: `FakeHealth` gains `firstDay`, `until` and the list of ranges
  asked; the fake services answer a put with a `RateLimit`.

### 6.5 On a phone, before it ships

Years of real data (a Watch's sleep and heart rate): the time from `Continue` to
the step; a slice of sleep; the list of a few thousand workouts; memory while they
come in; the first paint with several trackers of ten years; an hour of copying with
a log made in the middle; whether the backend's `limit` comes back from a real host.

## 7. What it changes elsewhere

Carried in on 26 December 2026; each file's log of that day says where. What was
changed:

**`00-conventions.md`**
- Front matter and §8: I-105 `Decided 2026-12-26 (owner): (b), and a list of past
  workouts to tick; 26-health-history.md.` Strike "**Default: (a).**".
- §7, four rulings, C-276 to C-279: (1) how far back is this device's,
  kept in `HealthDeviceEntry.history` and `picked`, defaults 12 months and the link
  day; (2) a past workout is shown or copied only by its key, and
  `CopyConsent.picked` and `HealthGate.publish(rkey:)` carry that; (3) reading the
  past only shows it; past copies are of what is shown, read again just before, 50 at
  a time, never below `CopyConsent.pastDone` twice, sent by a job of their own one
  entry at a time and never by `flush()`, with a tenth of the host's limit left,
  outside `pending`, of what Apple Health still says (`readWaiting`) and only as new
  entries (`swapRecord: null`); (4) the view is made per tracker, and an overlay's rows count
  only for the tracker they were read for (`readFor`).
- §8: the questions of §8 below, I-130 to I-134. §3.17: `HealthPast`,
  `HealthHistory`, `HealthPastStep`, `HealthPastStanding`.
- §7's I-12 text: "copying earlier days is opt-in" stands.

**`20-healthkit.md`**
- §4, `HealthSource`: `firstDay`, `events(…until:)`.
- §7.3 "**Forward** (automatic): from `linkedAt`, over the last 7 days": from the
  first day of the tracker's range (26 §3.2). "**History import** (opt-in, off by
  default): from `max(intended start, earliestAuthorizedSampleDate)`": reading the
  past is 26 §5.3 and copying it 26 §4; still additive and `backfill: true`.
- §7.3 "a longer gap is 25's copy-past job": 26's job.
- §7.4 "delete the event entry whose rkey derives from the deleted UUID": the rkey
  only suggests it (26 §3.6); the day is read again and says.
- §7.6 step 3 "The window starts on the link's day…": add "An earlier one comes in
  when its rkey is in the device entry's `picked` (26 §3.6)."
- §7.6 step 8: the match is made again whenever the tracker's rows change (26 §3.6).
- §7.6 "Copying", "Copies are queued oldest first, with one call per pass": for
  what is on or after the consent day; earlier ones 26 §5.3, newest first.
- §7.6 "Waking", "A window longer than 30 days (copying history) runs in the
  foreground after 25's question": 26's job.
- §7.6 "Deletion goes one way": 26 §3.6.
- §11: 26 §6.2. §12: 26 §6.5.

**`25-health-opt-in.md`**
- §0: a line for the step. §2.2 and §9.1's tables: `history`, `picked` (this
  device, never leaves), and `readFrom` and `readFor` in the overlay's row.
- §3.1: first run takes the defaults, with no step. §3.2: "How far back?" follows
  Apple's sheet; put away there, no tracker. §3.7: a take-over has the step; range
  and ticks are each device's.
- §4.1's drawing: the step between Apple's sheet and apply.
- §4.4: "so the box copies only those (`pastFrom` = that day). How far back a
  workout tracker can show and copy is I-105.": "so the box agrees to those since
  that day and to the earlier ones shown, by key (26 §4)." The box's description
  ends `They’re copied while the app is open.` for every tracker. Origin `.scope`'s
  receipt keeps `picked`, `pastDone`, `pastDeleted` and `pastCopiedAt` too.
- §4.7: "it shows workouts from today": "or the past ones ticked"; no nothing-yet
  note and no limited note after the step; the Copying row (26 §1.5).
- §5.2, *Active here*: the `History` row always, the actions, the notes (26 §1.4).
  §5.3: `Stop copying earlier {days}` and its toast.
- §9.2: the keys, in the example and the prose ("how far back it agreed to copy
  history"). §9.4: the types and `publish`'s last lines. §9.5 steps 1, 2, 4 and 7:
  the range; the past copied and sent by 26's job. §9.6: P3 to P20, F6, F14 and W6
  stand; W6's date gains its year when it isn't this one.
- §10.3's review notes: add "The person chooses how far back a tracker is filled
  in, and which past workouts come in." §10.5's policy text stands: it names no
  period.
- §12: I-105 struck. "For 00": likewise.

**`12-screens-trackers.md`**
- §7.13: a line: Apple Health's past workouts have a list of their own in the link
  sheet (26 §1.3), with this sheet's rows and notes.
- §10, the Apple Health section: the row and the actions. §11, From Apple Health:
  the step in the sheet.

**`02-store.md`** §2.4: what `flush()` leaves out and who sends it, the pause, what
`pending` counts; the table of services: the two puts give back `RateLimit?`.

**`docs/ios/README.md`**: a row for `port/26-health-history.md` ("How far back
Apple Health fills a tracker in, and which past workouts; amends 20 and 25; settles
I-105"); two items after N6.5, **N6.6a** (TrackerKit) and **N6.6b** (screens and
HealthKit, after its contract commit); the owner list's "I-101 to I-106" without
I-105; "years of real data were not seen": 26 §6.5.

**The web**: nothing. `CLAUDE.md`, `docs/SPACES.md` and `legal.js` name no period.

## 8. For the owner

Each has a default, which is what is built. In 00 §8 they are I-130 to I-134, in this
order.

1. **Thousands of copies weigh on every load**, here and on the web, and are public
   for good once written. One tracker of ten years adds 37 requests to each load;
   someone who copies eight whole has about 292 where eight of one year have 30
   (§5.4). Default: allowed, with the box off. The simplest limit, if you want one:
   offer the box for the last 12 months only.
2. **Ticks are strict.** A past workout that reaches Apple Health later waits in
   the list. Default: yes. The other way (a range that takes what comes) would copy
   runs nobody ticked.
3. **First run has no step.** Default: 12 months for each, changed in settings.
4. **Past copies aren't in the sync words** and don't hold up a sign-out, which
   ends them. Default: the tracker's Apple Health settings say what is left.
5. **More days can finish a goal or lengthen a streak** on this device, as today's
   first year can. Default: left so.

Four limits that are kept, with no question asked:

- **A deletion is known where it was made.** `pastDone` and `pastDeleted` are this
  device's. A second phone with the same Apple Health, on which copying the past is
  agreed to as well, copies again a day whose copy was deleted on the first.
- **A past copy isn't corrected.** It never goes over an entry, so when Apple Health's
  figure for a day of the past changes after its copy was sent, this device shows the
  new one and the account keeps the old.
- **Delete them takes what is there.** A copy someone corrected on the web between
  choosing it and the delete goes too: asking the host about each would double
  thousands of requests.
- **A space's host takes no swap.** A day logged there in the moment between the look
  and the put is written over (§5.4).

## 9. Decided here

| Decision | Why, and what else it could have been |
|---|---|
| After Apple's sheet, before anything is written | Before it no first day or count is known. After the write, the default year would come in, and be shown, under someone who wants "from today" |
| `×` on the step cancels the link | As every step of the sheet. Taking the default instead would link a tracker someone was backing out of |
| One value for days, a set of keys for workouts | A range for workouts too would need a rule for the unticked ones in it |
| The day itself is kept, not "12 months" | A rolling year would take away a day already shown |
| On a later change a workout card only filters the list | A range there took out, without a word, runs brought in before and now out of sight |
| Consent lists workouts by key | "Also copy the 214 runs" is about 214 runs. A first day alone would let one ticked next year be copied unasked |
| `From a day you pick` is in | One row and the system's picker |
| An earlier range turns the box off | It was ticked for less, and consent isn't stretched. Ticks don't: the box and the button both say their number |
| Copies are of what is shown, read again just before, and again when they waited | The figure seen is the figure copied, and one deleted in Apple Health meanwhile isn't made public |
| One day, `pastDone`, says what is done with, and `pastDeleted` what was deleted while it could still move up | A list of every deleted day would grow for ever; without either, a copy someone deleted comes back at the next agreement |
| A past copy only as a new entry (`swapRecord: null`) | Looking first and then writing leaves a gap; a plain put would lose what the person logged elsewhere |
| Reading the past never writes | Only the last days and those a change names are known well enough to delete a copy by |
| `Stop copying earlier days` is an action of its own | A box already ticked on the step would have to mean both "stop" and "not these too" when the range grows |
| The past only in front | The background gives seconds; 25 says "while the app is open" |
| Past copies outside `flush()` | In its last lane, a pull to refresh would have waited for up to 50 of them |
| 50 at a time, a tenth left | At most 50 to take back when someone stops; room for 160 logs in the worst hour |
| How many are left, not how long | The time depends on the host and on the app being open; most hosts and most ranges never meet the limit |
| One query for the list, not year by year | Figures are in the workouts already; the list appears once and never moves under a finger |
| No route in the list | 30 ms each; and nothing is read that wasn't ticked |
| A run deleted in the app is listed and can't be ticked | Left out, it would look missing. Ticking it back would need a second meaning for "deleted here" |
