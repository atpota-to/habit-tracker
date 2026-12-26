# 26 · Apple Health: how far back, and which workouts

The owner asked for importing past Apple Health data "for specific selected
data points" and said yes to a *How far back?* step when a tracker is linked
(from today, the last 12 months, or everything) and a list of past workouts to
tick. This settles I-105 as its option (b). iPhone and iPad only: no lexicon,
backend or web change, and a copy made here is written as today's are, so the
web reads it as it does now.

Written 2026-12-26 against `claude/ios-app-build`. It amends 20 and 25 and is
binding over them where they differ (§7 lists the sentences). Code names are
those of `ios/`; words in `code` are exact, `{…}` is filled in, and dates are
printed as a reader in Britain sees them. Two builders work from it at once:
**K** (TrackerKit) and **S** (the app's screens and HealthKit); §6 is the
contract between them.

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
   one way out.
6. The past is read a year at a time, newest first, while the app is in front.
   It is copied 50 at a time, after everything else that waits to be saved, and
   it pauses before it uses up what the host allows in an hour.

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
- Apple Health was asked and gave a first day earlier than the start (below).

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

Title `How far back?`. No description. The parts, top to bottom:

1. **The cards**: `ChoiceGroup`, legend `{Steps} from Apple Health` (the
   preset's title: `Steps`, `Sleep`, `Runs`), in this order:

   | Card | Title | Description | Starts on |
   |---|---|---|---|
   | start | `From today`; a workout tracker linked before today: `From {5 Dec}` | none | the start |
   | year | `The last 12 months` | `From {27 Dec 2025}` | the later of today less 364 days and the first shared day |
   | all | `Everything Apple Health shares` | `From {3 Feb 2019}` | the first shared day |
   | day | `From a day you pick` | none | the date row's day |

   A card that starts no earlier than the card above it is left out. `day` is
   left out when there is only one earlier day. On a first link the default has
   the badge `Default` and is selected: `year` for daily figures and sessions,
   `start` for a workout tracker. On a later change there is no badge and the
   selected card is what is so now (§3.3).
2. **The date row**, while `day` is selected: `FieldLabel` `First day` and the
   system's compact `DatePicker`, as `DayPicker` draws it, from the first shared
   day to the day before the start. It opens on the year card's day, or the
   first shared day when that is later.
3. **What stays** (`FormNote`), when the choice narrows what was chosen and
   copies exist from before it, with the tracker's name: `The {120 days} already
   copied into {Steps} stay there.` (`{12 runs}`, `{8 sessions}`; one: `The {1 day} already copied
   into {Steps} stays there.`)
4. **The copy box**, off, only while this device copies this tracker and the
   choice holds something earlier that no consent covers (§4). `Toggle`,
   `CheckboxLabel`:
   - title: `Also copy the earlier days` · `Also copy the earlier sessions` ·
     `Also copy the {214 runs}`;
   - description: `From {3 Feb 2019}. Left off, they stay on {this iPhone}.
     They’re copied while the app is open.`;
   - over 1,500 of them, then: ` Your host may limit how many are saved an hour,
     so this can take about {2 hours}.` (`{an hour}` for one; over 10,500: `…so
     this can take more than a day.`). Days and sessions aren't counted yet, so
     the number is the days from the first one to the start (§5.4).

   Under it one privacy note, the copy step's own. Public repo:
   `PrivacyNote(kind: .offProfile)` `Copied figures are public data, like an
   unlisted link.`, then `TrackerForm.routePublicWords(system:)` where the scope
   puts routes in the entry. A space, or a private part: `HealthWords.privacyNote`
   and `SpaceCopy.notEncrypted`.
5. **The workouts** (a workout tracker, with any card but `start`): §1.3.
6. The blocker line, as on the other steps.

Foot: `Cancel` (secondary) and the primary, full: `Next` on a first link, `Save`
on a later change, and `Bring in {214 runs}` in both when workouts are newly
ticked. The box is above the list so that 4,000 rows don't hide it.

### 1.3 The list of workouts

- It is read once, whole, the first time a card other than `start` is chosen.
  Meanwhile `LoadingRegion(label: "Reading Apple Health")` with skeleton lines,
  and the primary is busy.
- Then `CheckboxList`, legend `{214 runs} found`: the workouts from the card's
  first day to the day before the start, newest first. Each row is the import
  sheet's: the day (`Tue 29 Sep`, `Sat 9 Feb 2013` in another year) and its line
  (`10.2 km · 52:10 · 5:07 /km`). No route is drawn or read here.
- Beside the legend, with two or more that can be ticked: `Tick all`, or
  `Untick all` once they all are. It acts on the rows of the chosen card.
- Notes and states:

  | The workout | Row |
  |---|---|
  | new to the tracker | can be ticked; §3.4 says when it starts ticked |
  | copied, from a file, on another device, or logged by hand that day | `Already here.`, unticked, disabled |
  | another tracker of yours holds it | `Already in {Cycling}.`, unticked, disabled |
  | copied from here and then deleted in the app | `You deleted it here.`, unticked, can be ticked |
  | this app saved it, another sport, no start, nothing the tracker has a column for, or a second record of a run listed above | not listed |

- Nothing in the card's days: `Apple Health shares no {runs} from those days.`
- Couldn't be read: `Couldn’t read your {runs} from Apple Health.` and
  `Try again` (secondary). `start` can still be chosen.

VoiceOver: a row is one checkbox, "Sat 9 Feb 2013, 9.9 km, 36:20, 3:40 per
kilometre" and its note; when the list is in, `{214 runs} found` is announced;
`Tick all` announces `{214 runs} ticked` or `None ticked`.

### 1.4 A later change

The section (25 §5.2, *Active here*, while it reads) has a `History` row always,
not only under a limited window, and one more action between `Change it` and
`Stop using Apple Health`:

| Tracker | Row `History` | Action |
|---|---|---|
| days, sessions | `From {27 Dec 2025}`; everything: `Everything it shares` | `Change how far back` |
| workouts | `From {5 Dec}`; with earlier ones: `From {5 Dec}, and {214} earlier {runs}` | `Choose earlier {runs}` |
| either, when the range begins before a limited window | `From {21 Sep}`, with today's note `Earlier days stay blank. To share more, go to Settings › Privacy & Security › Health.` | the same |

A range that begins inside a limited window has no note: nothing chosen is
missing. The outcome's limited note follows the same rule.

The action is busy while Apple Health is asked for the first day, then opens the
sheet on this step. `Save` writes it, toasts `Saved.` and closes; there is no
outcome. With nothing changed the blocker is `Nothing has changed`. With nothing
shared from before the start, the step is one line, `Apple Health shares no
{runs} from before {5 Dec} with this app.` (days: `…no {steps} from before today
with this app.`), and `Done`. If Apple Health can't be asked, no sheet opens and
an error toast says `Apple Health didn’t answer. Try again.`

While past copies or past workouts are still to come, the section has one more
note:

| State | Note |
|---|---|
| copying | `{1,250 earlier days} left to copy in. They’re copied while the app is open.` |
| held back by the host | `{1,250 earlier days} left to copy in. Your host limits how much can be saved at a time. It goes on at about {15:40} if [App name] is still open.` (tomorrow, or another day: as `AccountDeletionWords.limit` puts it) |
| shown here only, workouts still being read | `{164 earlier runs} left to bring in. They’re read while the app is open.` |

Nothing else in the app speaks of it: the sync words count only what the person
logged (§5.4).

### 1.5 The outcome

As 25 §4.7, with one row changed when the box was ticked: `Its figures` ·
`Copied in from {3 Feb 2019}`; workouts: `Its {runs}` · `Copied in from today,
and {214} earlier {runs}`. The seven bars leave out days before the range (no bar
and no word), so a tracker that starts today never says six days had "none".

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
| One past workout | `1 run found`, no `Tick all`, `Bring in 1 run` |
| 4,000 workouts | One list, drawn lazily, all ticked when the card is chosen; `Untick all` then the few wanted, or the other way round. Bringing them in: §5.3 |
| A limited window | The first shared day is the window's, so no card and no date reaches before it. `year` is still kept as 12 months, so a day shared later comes in by itself |
| Permission given later, in Settings | Nothing said of days not read. The next time the app is in front the tracker's range is read, because an empty answer never counts as read (§3.5). Workouts from before the start wait in the list |
| The Watch or iCloud still syncing | A day that arrives later shows if it is in the range (the observer names the day). A past workout that arrives later waits in the list, unticked. A past day that arrives after the copying ended is shown and not copied, as today |
| Linked before this version | Nothing changes on screen but the `History` row. The entry has no `history`, which reads as the 12 months up to the day it was linked (§2.2), what it shows now. The first time in front, that range is read once more, and nothing goes meanwhile |
| Linked on two devices | Range and ticks belong to each device. Copies have the same keys, so two devices never make two; a workout copied by one is `Already here.` on the other. A heart rate shows only where it was read |
| A tracker in a space | The same, copies going to the space. The box's note is the space's. No routes |
| A type that never leaves the device | The same step without the box, whatever the range |
| Another tracker reads this sport here | As today: it can't be linked, so no step |
| The tracker is deleted, or unlinked, while it runs | The job stops at its next step; what was queued is taken out (`purgeHealthPuts`), and the range and ticks go with the device entry. A copy already sent stays, as 25 §9.5 step 5 says, and *Delete them* takes it |
| Archived meanwhile | It stops (`HealthGate.read` holds) and goes on after Unarchive |
| Signing out | Device entry, figures and ledger go, as today; copies that hadn't been made aren't. They aren't counted as unsaved changes |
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
| How far the past has been read | `health-overlay.json` | `"readFrom": { uri: "2024-12-27" }`: every day from it on has been read |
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
  That is what its first read took. It is worked out when asked and never written;
  the first change through the sheet writes one. No `picked`: none.
- No `readFrom`: the range is read again, once (§3.5).
- A receipt without `picked` allows what it allowed: `from`, and `pastFrom` with
  `copyPast`. It is neither asked again nor widened.
- `currentVersion` stays 1 in both files. A `history` that is neither `all` nor a
  local day reads as none. An older build that opens the newer file sets it aside
  (it doesn't know the keys) and the person links again there; only a downgrade
  meets that.

### 2.3 What clears it

Unlinking, *Stop filling in* and another type clear `history`, `picked`,
`readFrom` and the consent. *Stop copying* clears the consent and leaves the
range. Sign-out (`removeAll(did:)`), *Stop everything* and account deletion
(`eraseHealth`) clear the files' rows for the account, these keys with them:
nothing is added to `docs/design/account-deletion.md`'s table. A reinstall starts
with none, and the take-over's step asks again.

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

public enum HealthPastRange: String, Sendable, Hashable, CaseIterable { case start, year, all, day }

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
    public var canTick: Bool { get }          // offered, deletedHere
}

/// The step as it stands. `HealthLinkFlow.past`.
public struct HealthPastStep: Sendable, Hashable {
    /// What was so when it opened, on a later change.
    public struct Was: Sendable, Hashable {
        public var firstDay: String           // days: the range's. workouts: the earliest picked one's day, or the start
        public var picked: Set<String>
        public var copiedDays: [String]       // the day of each of its copied entries from before the start
    }
    public var start: String
    /// The first day shared, when it is before the start.
    public var first: String?
    public var sport: String?
    public var was: Was?

    public var range: HealthPastRange
    public var day: String
    public var ticks: [String: Bool] = [:]
    public var found: [HealthPastWorkout]?
    public var isReading = false
    public var hasFailed = false
    public var copyPast = false

    /// With the card selected that is so now, or the default.
    public init(start: String, first: String?, sport: String?, was: Was?, today: String, cal: JSCalendar)

    public func cards(today: String, cal: JSCalendar) -> [HealthPastCard]
    /// The first day of what is chosen.
    public func firstDay(today: String, cal: JSCalendar) -> String
    /// Those of the chosen days, newest first.
    public func listed(today: String, cal: JSCalendar) -> [HealthPastWorkout]
    public func isTicked(_ w: HealthPastWorkout) -> Bool
    /// Ticked now and not brought in before.
    public func added(today: String, cal: JSCalendar) -> [HealthPastWorkout]
    /// Copied entries from before what is chosen, when that is narrower than it was; else 0.
    public func staying(today: String, cal: JSCalendar) -> Int
    /// nil: neither the range nor a tick is different.
    public func choice(today: String, cal: JSCalendar) -> HealthPastChoice?
    /// What the box is about: earlier days or ticked workouts `consent` doesn't cover.
    public func uncovered(by consent: CopyConsent, today: String, cal: JSCalendar) -> (from: String, count: Int, picked: Set<String>)?
}
```

`HealthDeviceEntry` gains `history: HealthHistory?` and `picked: Set<String>?`;
`CopyConsent` gains `picked: Set<String>?`; `HealthApply` gains
`past: HealthPastChoice? = nil` (nil says nothing).

### 3.2 The window

```swift
public enum HealthPast {
    /// What an entry's range is: its own, or today's version's (§2.2).
    public static func history(of entry: HealthDeviceEntry, linkedAt: String?, today: String, cal: JSCalendar) -> HealthHistory
    /// The first day a tracker of days or sessions shows.
    public static func windowFirst(_ history: HealthHistory, consent: CopyConsent?, limitedFrom: String?) -> String
    public static func slice(first: String, readFrom: String?, today: String, cal: JSCalendar) -> [String]?
    public static func reached(_ days: Set<String>, readFrom: String?, today: String, cal: JSCalendar) -> String?
    public static func cut(_ consent: CopyConsent, to choice: HealthPastChoice) -> CopyConsent
    public static func renewed(_ consent: CopyConsent, from: String, picked: Set<String>, confirmedAt: String) -> CopyConsent
    public static func toCopy(_ shown: [EntryRef], held: Set<String>, before from: String, limit: Int,
                              agrees: (_ day: String, _ rkey: String) -> Bool) -> [EntryRef]
    public static func gone(_ shown: [EntryRef], deleted uuids: Set<String>, cal: JSCalendar) -> Set<String>
    public static func hours(_ copies: Int) -> Int
    public static func workouts(_ found: [HealthWorkout], tracker: TrackerRef, start: String, rows: [EntryRef], held: [String: String],
                                ledger: HealthWorkoutLedger.Entry, trackerNames: [String: String], now: Date, dates: Dates,
                                viewer: UnitsViewer) -> [HealthPastWorkout]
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
tracker that also saves (a narrower range, `healthFollows`), the days
`HealthSource.saved(for:link:)` names are due in the next pass.

### 3.3 The cards

`cards` follows §1.2. The selected card when the step opens:

- first link: the default;
- later, days and sessions: `e` = the later of `was.firstDay` and `first`; the
  card of `start`, `year`, `all` that starts on `e`, else `day` with `e`;
- later, workouts: the first card that starts on or before `was.firstDay`.

Today 2026-12-26, daily unless said:

| # | start | first | was | Cards (first days) | Selected |
|---|---|---|---|---|---|
| C1 | today | 2019-02-03 | nil | start, year 2025-12-27, all 2019-02-03, day | year |
| C2 | today | 2026-10-01 | nil | start, year 2026-10-01, day | year |
| C3 | today | 2026-12-25 | nil | start, year 2026-12-25 | year |
| C4 | today | nil | nil | start | no step |
| C5 | today | 2019-02-03 | 2025-12-01 | start, year, all, day | day, 2025-12-01 |
| C6 | today | 2019-02-03 | 1970-01-01 | start, year, all, day | all |
| C7 | today | 2026-09-21 (limited) | 1970-01-01 | start, year 2026-09-21, day | year; saved as it stands: unchanged, `.all` is kept |
| C8 | 2026-12-05, run | 2019-02-03 | nil (take-over) | start, year, all, day | start |
| C9 | 2025-06-01, run | 2019-02-03 | 2019-05-01 | start, all, day | all |
| C10 | 2026-12-05, run | 2019-02-03 | 2026-12-05 (none picked) | start, year, all, day | start |

`choice`: on a later change, nil when the first day (never before `first`) and
every tick are as they were. Otherwise `.from(today)` for `start`,
`.from(today − 364)` for `year` (not the first shared day), `.all`, `.from(day)`,
or `.workouts(set)` with

- the ticked workouts of the chosen days, and
- those picked before, in the chosen days, that can't be ticked (`here`) or that
  Apple Health doesn't give now: not being listed takes nothing away.

`start` with nothing read is `.workouts([])`.

### 3.4 Which workouts are offered, and ticked

`workouts` puts each found workout from before `start` through 20 §7.6's order of
checks (`HealthWorkouts.sorted`, made reachable for it) and says what follows.
`rows` are the tracker's stored entries only: a workout brought in and shown here
alone is `offered`, and ticked by `was.picked`.

| `sorted` / `kept` says | Standing |
|---|---|
| new, with a column to fill | `offered` |
| held by this tracker, `sameAs`, `matched` | `here` |
| `elsewhere` | `elsewhere(name)` |
| `deletedHere` | `deletedHere` |
| `ownWrite`, `otherSport`, `noStart`, `noKey`, `noFigures`, `duplicate` | left out |

`isTicked`: `ticks[rkey]` when there is one; false when it can't be ticked;
`was.picked.contains(rkey)` when its day is on or after the first day of the card
the step opened on; false for `deletedHere`; else true.

| # | Case | Ticked |
|---|---|---|
| T1 | first link, `all` chosen, new workout | yes |
| T2 | as T1, unticked by hand, then `year` and `all` again | no |
| T3 | opened on `year` with 3 of 214 picked | those 3 |
| T4 | as T3, `all` chosen: one from 2019 | yes |
| T5 | arrived since, inside the range it opened on | no |
| T6 | `here`, `elsewhere` | no, and can't be |
| T7 | `deletedHere` | no, and can be |
| T8 | `tickAll(true)` on `year`, then `all` | the year's yes; the rest by the rule |

### 3.5 Reading days and sessions

A **slice** is at most 365 days, ending the day before `readFrom` (today when
there is none) and starting no earlier than the window's first day; nil when
`readFrom` is on or before that day.

A pass that read every day from `d` up to there moves `readFrom` to `d`
(`reached`), but only if the answer held a figure or `HealthSource.firstDay` says
the type shares anything: an empty answer proves nothing, so a type that was
refused is asked again the next time the app is in front, and its past comes in
if it is allowed later. A slice that ends before the first shared day isn't
asked: `readFrom` goes straight to the window's first day.

A pass replaces only the days it read. `healthFollows` (a unit changed) drops the
rows older than the newest slice and takes `readFrom` away, so all of it is read
again in the new unit; today, days older than a year keep the old one.

| # | first | readFrom | slice |
|---|---|---|---|
| S1 | 2025-12-27 | nil | 2025-12-27 … 2026-12-26 |
| S2 | 1970-01-01 | 2025-12-27 | 2024-12-27 … 2025-12-26 |
| S3 | 2025-12-01 | 2025-12-27 | 2025-12-01 … 2025-12-26 |
| S4 | 2026-09-21 | 2025-12-27 | nil |
| S5 | 2026-12-26 | nil | 2026-12-26 |
| S6 | 2025-12-27, the limit moved from 2026-09-21 to none | 2026-09-21 | 2025-12-27 … 2026-09-20 |

### 3.6 Bringing in ticked workouts

`HealthWorkouts.plan` and `needsRoute` gain `picked: Set<String> = []`: a workout
before `windowStart` is skipped `.beforeWindow` unless its rkey is in it. No new
skip reason. What `showWorkouts` puts in place of the window's rows keeps the rows
from before the window whose rkey is picked.

| Then | On this device | A copy |
|---|---|---|
| not ticked | not shown, not copied, listed next time | none |
| ticked later | comes in | with the box |
| unticked later, shown only here | goes | none |
| unticked later, copied | can't be: `Already here.` | stays |
| deleted in Apple Health | goes: `gone` finds the row whose rkey is `HealthWorkouts.rkey` of a deleted uuid and the row's start | stays (I-85) |
| edited in Apple Health (its old record deleted, a new one added) | the old goes; the new is listed, unticked | the old copy stands and the new is `Already here.` (`sameWorkout`) |
| deleted in the app | stays away (`ledger.copied`), listed as `You deleted it here.` | ticking it takes it out of `ledger.copied`, so it comes in again |
| a column or the routes setting changes | its rows from before the window go and are read again | a copied row keeps what it has |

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
2. **What the box writes.** The consent of the copy step just answered, or the one
   held, with only this changed: `confirmedAt` now; days and sessions `copyPast:
   true` and `pastFrom` = the first day the box named (for `all` the first shared
   day, not `dawn`); workouts `picked` = what was there and the ticked ones;
   `pastCopiedAt` nil. `from`, `scope`, `repo` and `origin` stay: from which day
   new figures are copied isn't asked again.
3. **When it is offered.** Copying runs on this device (`copyHold` nil, or agreed a
   moment ago in this sheet) and `uncovered` isn't nil. Days: the chosen first day
   is before `pastFrom` (with `copyPast`), or before `from`. Workouts: any ticked
   one that is neither in `picked` nor in the `pastFrom` range. When copying waits
   for something (`widened`, `staleConsent`, `repoChanged`) the box isn't there and
   the section's own button comes first.
4. **Not ticked**: the consent stays word for word. A wider range alone never
   copies more.
5. **Narrowing cuts it** (`cut`): `pastFrom` moves up to the new first day, and
   `copyPast` goes once that is on or after `from`; `picked` keeps only what is
   still chosen. Copies stay.
6. **The copy step's own box** (`Also copy the {214 days} already here`) stays for
   someone who turns copying on later. A workout tracker's now agrees to
   `pastFrom` = its window's start and `picked` = the earlier ones shown, not to
   every run since the oldest of them. The flow is given both
   (`firstDayHere`, `pickedHere`).
7. **Asked again** as today: another type, sport, repo, a wider scope, or a newer
   `minimumWordsVersion`. `consentVersion` stays 1: the box says what the copy
   step's box says, and no line of the confirmation means something else.
8. **The kinds that never leave** have `destination` `.device` throughout, so no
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

## 5. Cost

### 5.1 Measured

TrackerKit's own code on this Mac (M3 Pro), 26 December 2026: CPU time of one
thread, best of three, a **debug** build (`-Onone`) with other builds running. A
release build is several times faster and an iPhone slower than this Mac; neither
was timed. HealthKit isn't in these figures: nothing of it runs on macOS, and only
a phone has years of real data (§6.5).

| ms | 365 days | 3,650 days | 8 trackers of 3,650 |
|---|---|---|---|
| overlay file: size | 0.12 MB | 1.2 MB | 9.4 MB |
| encode and write it (off the main actor) | 14 | 149 | 1,156 |
| read it at launch (**on** the main actor) | 19 | 212 | 1,807 |
| one tracker replaced, then the effective view | 17 | 233 | 1,768 |
| the view again, nothing changed | 0 | 0 | 0 |
| tracker page: head, tiles, month, week, 50 of History | 16 | 114 | 129 |
| all of History as lines | 15 | 180 | 137 |
| board tile; a row in Trackers | 0.5 | 3.6 | 3.3 |
| goal watcher's look at every tracker | 3 | 48 | 330 |

| ms | 500 workouts | 5,000 workouts |
|---|---|---|
| `plan`, none stored (half stored) | 46 (35) | 422 (273) |
| `needsRoute` | 25 | 177 |
| the list's rows | 70 | 526 |
| overlay file with routes: size | 0.87 MB | 8.7 MB |
| write; read at launch | 58; 75 | 519; 567 |
| page's bests; its latest route | 30; 24 | 287; 157 |
| `importWorkouts`, all at once | 143 | 1,525 |
| 50 of them, that many rows held | 26 | 84 |
| one drain pass's start: `ops(for:)` and `order`, all queued | 13 | 115 |

What follows from it:

- **Screens stand 3,650 days as they are.** A page is worked out once per change,
  and nothing reads every day while it scrolls.
- **The view must be made per tracker.** Today one tracker's new figure works out
  every tracker's rows again (1.8 s for eight). `HealthView` keeps each tracker's
  rows with the four things they came from (its stored list, its overlay list, its
  link and entry, its ledger entry) and makes only those that differ. Comparing an
  array that wasn't touched costs nothing in Swift.
- **A large overlay isn't read on the main actor.** `HealthOverlay` reads a file up
  to 2 MB in `init`, as now. A larger one is read and decoded off it: until then
  `isReady` is false, the stored entries show, every pass first awaits `ready()`,
  nothing is written, and a `forget`, `removeAll` or `eraseAll` asked meanwhile
  applies to what comes in (`eraseAll` also deletes the file at once).
- **A large file is written less often**: 250 ms after a change up to 2 MB, 30 s
  above, and at once when the app leaves the front, as now. A lost half minute is
  read again.
- `TrackerPage.latestRoute` looks at every row; it stops at the newest one with a
  route.
- 5,000 copies in one call hold the main actor for a second and a half and make
  every drain pass start by sorting them all. So copies are queued **50 at a
  time**.

### 5.2 What HealthKit is asked

| Question | Query | When |
|---|---|---|
| the first shared day | `HKSampleQueryDescriptor`, limit 1, by start ascending, one per sample type; a workout's by its activity | before the step; before the job's second slice |
| a year of days | today's: the last 14 days one by one, older ones in one `HKStatisticsCollectionQuery`; the types read as samples (sleep, mindful minutes, stand hours, mood, brushing, workout sessions) one sample query for the slice | the job |
| a year of sessions | today's `events`, with an end | the job |
| the past workouts | `workouts(sport:since:until:)`, one query, figures from the workouts themselves | the list; again to bring ticked ones in |
| a route | `route(of:visibility:)`, one workout at a time | after the ticks, never for the list |

A year at a time bounds what the sample types hold in memory (about 11,000 sleep
samples a year from a Watch) and `nights`, which compares every night with every
sample. In N6.3c's check 22 runs with their routes took 0.7 s on a simulator, some
30 ms each, so 5,000 are minutes, not seconds: they come 50 at a time. All of it
is off the main actor, the list's rows and the plan too. Closing the sheet cancels
its task; an answer that comes after that is dropped.

### 5.3 The job

`Store/TrackerStore+HealthPast.swift`. One job per account, one task, idle unless
there is work.

`continueHealthPast()` starts it unless it runs. It is called at the end of
`reconcileRecentDays`, after `applyHealth`'s own pass, when the drain has sent the
last past copy, and when a pause ends. The job runs while the account is the same
(`generation`), `mayWrite(did)`, the app is in front (`health.isInFront`), and any
tracker has a step to do. It gives each tracker that reads here one step in turn:

1. **Read.** Days and sessions: the next slice, as an ordinary
   `syncHealth(uri, HealthDue(days:))`, so it shares the tracker's pass, its locks
   and its checks, and what comes in meanwhile is served between slices. Workouts:
   the picked that are neither shown, stored, in `ledger.copied` nor in
   `ledger.sameAs`; the first time, one `workouts` query from the earliest one's
   day (its rkey's time) to the window's start, kept for the job; then the newest
   50 of them: their routes, `plan(picked:)`, shown. A tracker whose step failed or
   got nowhere waits for the next `continueHealthPast`; a pick that Apple Health
   doesn't give is asked for once per launch.
2. **Copy**, with every entry read (`hasReadEntries`), no pause, and no past copy
   of the account in the queue: `toCopy` takes the newest 50 rows shown here from
   before `copy.from` that no stored row or `ledger.copied` holds and the gate
   allows. Days and sessions go through `enqueueBatch` with
   `HealthDerivation.record(…, backfill: true)`; workouts through one
   `importWorkouts`, as `copyWorkouts` prepares them (no `hr` or `hrMax`, private
   cells only where there is a place for them, `ledger.copied`), their heart-rate
   cells moved beside the stored row.

A tracker's past is copied (`healthPastCopied`, as today) when it is read to
`pastFrom` or the limit, or no agreed pick is missing, and `toCopy` is empty.

This takes the place of `copyHealthPast` and of the past half of `copyWorkouts`: a
pass itself copies only what is on or after `from`. What is copied is what this
device shows, so nothing is read twice.

Accepted: a past day copied and then deleted in the app before the whole past is
done is copied again (a workout isn't: the ledger knows it).

### 5.4 The queue and the host

The reference host allows 5,000 points an hour and 35,000 a day for an account; a
create is 3, an update 2, a delete 1
([rate limits](https://bsky.network/docs/rate-limits)). `applyWrites` costs the
same per record, so it wouldn't help. A tenth is left for the person: 1,500 copies
an hour, 10,500 a day. (A relay's default for a small host of one's own is 2,600
events an hour and 21,000 a day, so that is under it too.) `hours(n)` =
(n − 1) / 1,500 in whole hours: 0 to 1,500, 2 for 3,650, 3 for 5,000.

- **Past copies are the last thing sent.** An op is past work when its origin is
  `health` and it is a delete or a put with `backfill`; its part goes with it.
  `DrainOrder.split(_:) -> (now: [OutboxOp], later: [OutboxOp])` keeps the order
  inside each. The drain sends `later` after `now`, and before each of them ends
  the pass if anything else was queued since it began (then another pass starts at
  once), if a pause is on, or if the app left the front; the rest are put back as
  `stop` does. So a log made meanwhile waits for one request at most. Deleting
  thousands of copies on *Delete them* goes the same way.
- **The pause.** `putRecord` and `spacePutRecord` of `StoreServices` give back the
  `RateLimit?` the backend's proxy already sends (`limit`, `remaining`, `resetIn`;
  `docs/design/account-deletion.md` §9.2). After any write with under a tenth left
  (`AccountDeletion.roomWait`) no past copy goes until `resetIn` has passed. A 429 to a past copy pauses them for
  `AccountDeletion.limitWait` (what it asks, doubling to 15 minutes) and doesn't
  delay other ops. It is kept in memory: after a relaunch the first answer says it
  again. A host or a space that says nothing leaves the 429.
- **They aren't "unsaved changes".** `SyncStatus.pending`, `flushPending` and the
  questions before a sign-out or a switch count and wait only for what isn't a past
  put. Those queued stay for their account at a switch and go with its outbox at a
  sign-out.
- **Closed halfway:** at most 50 are in the outbox and go out next time; the rest
  are rows of the overlay, found again by `toCopy`.

What thousands of copies cost afterwards, whoever reads them: a load lists entries
100 at a time, so 3,650 more are 37 more requests one after another, on the web
too; the web's saved copy of the account has about 5 MB and stops being renewed
past it (its first paint is then an older one, and the load that follows is
right); a visitor's page reads 10,000 of a tracker's entries, and says so when
there are more. None of it is
new, and today's one year for eight trackers is most of the way there. §8.

## 6. Building it

### 6.1 The contract

K lands first the types of §3.1 with their inits, and these signatures with bodies
that answer nothing (`nil`, `[]`), in one small commit; S builds on it. What
`HealthSource` gains has a default there (no first day; `events` without an end), so
the app and its fakes build before S has made theirs.

```swift
// HealthLinkFlow
public var past: HealthPastStep?                              // while step == .history, and on the outcome
Step.history
HealthFlowEvent.next(request:save:limitedFrom:past: HealthPastStep? = nil)
HealthSystemResult.completed(save:limitedFrom:past: HealthPastStep? = nil)
HealthFlowEvent.setRange(HealthPastRange), .setDay(String), .tick(String, Bool), .tickAll(Bool),
    .pastRead([HealthPastWorkout]?), .choosePast              // and today's .setCopyPast, .retry, .cancel, .done
HealthFlowEffect.readPast                                     // answer with .pastRead; nil: it couldn't be read
public static func history(_ choice: HealthChoice, past: HealthPastStep, held: CopyConsent?, device: DeviceWord) -> HealthLinkFlow
public var pickedHere: Set<String>                            // beside firstDayHere
public var pastBox: (from: String, count: Int)?               // nil: no box

// TrackerStore
/// nil when Apple Health couldn't be asked; `first` nil when it shares nothing before the start.
func healthPast(_ choice: HealthChoice, for tracker: TrackerRef) async -> HealthPastStep?
/// Those before the start; nil when they couldn't be read.
func healthPastWorkouts(for tracker: TrackerRef) async -> [HealthPastWorkout]?

// HealthStanding.past, HealthActiveLink.past; nil when it reads nothing here
public struct HealthPastStanding: Sendable, Hashable {
    public var firstDay: String                               // never before what is shared
    public var isAll: Bool
    public var isCut: Bool                                    // the range begins before a limited window
    public var picked: Int                                    // earlier workouts here, copied ones among them
    /// To copy: rows shown here that are agreed to and not copied yet. Else the picked still to read.
    public var left: Int
    public var isCopying: Bool
    public var resumesAt: Date?
}

// HealthSectionAction.history

// HealthSource
/// The local day of the first figure it shares of a type (a night's is the day it ends on); nil: none.
func firstDay(metric: String, sport: SportID?, cal: JSCalendar) async throws -> String?
func events(_ link: HealthLink, of tracker: TrackerRef, since: Date, until: Date?, cal: JSCalendar) async throws -> [AutoEntryDiff.Derived]
```

The flow, exactly:

- S asks `healthPast` before `.next` only when Apple Health would ask nothing, and
  before `.completed` always, reading being chosen. `.next` and `.completed` keep
  `past`. Where the flow would call `finish(asked:)` from the answer or from
  `afterCopy`, it opens `.history` instead when §1.1 holds and `past.first` isn't
  nil, and keeps `asked` for later. With `past` nil it goes as today, so 25 §9.6's
  vectors stand.
- `.setRange` to anything but `start` on a workout's step with `found` nil and
  nothing being read: `isReading`, `[.readPast]`. `.pastRead(nil)`: `hasFailed`;
  `.retry` asks again. `.pastRead(rows)`: `found`, `[.announce("{214 runs} found")]`.
- `.choosePast` does nothing while a workout's list it needs isn't in. From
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
| F3 | F1, `past.first` nil | `completed` | `.outcome`; `apply` with `past: nil` |
| F4 | F1 | `setRange(.all)`, `choosePast` | `past: .days(.all)`, `consent` nil |
| F5 | F1 after `confirmCopy` | `setRange(.all)`, `setCopyPast(true)`, `choosePast` | `consent {from: today, copyPast: true, pastFrom: "2019-02-03"}` |
| F6 | F5 without the box | `choosePast` | `consent {from: today, copyPast: false}` |
| F7 | F1 | `cancel` | `.closed`, `[.close]` |
| F8 | new run link | `setRange(.all)` | `[.readPast]`; `choosePast` does nothing until read |
| F9 | F8, 3 found, one unticked | `choosePast` | `past: .workouts` of 2 |
| F10 | F9 after `confirmCopy`, the box on | `choosePast` | `consent.picked` = those 2, `copyPast` false |
| F11 | `history(…)` on `year` | `choosePast` | blocker `Nothing has changed` |
| F12 | `history(…)`, `held` with no past | `setCopyPast(true)`, `choosePast` | `past` nil, consent renewed with `pastFrom` 2025-12-27, `from` as it was; toast, closed |
| F13 | `history(…)`, `held.pastFrom` 2019-02-03 | `setRange(.year)`, `choosePast` | `past: .days(.from("2025-12-27"))`, no consent; the store cuts the held one |
| F14 | firstRun, scope, askingAgain, copyingHere | their events | never `.history` |
| F15 | newTracker | `choosePast` | `[apply, close]` |

`applyHealth`, in `keepHealth`'s one write: with `past`, `history` or `picked`
becomes it (an empty set is nil) and the consent in force is `cut` to it; without,
an entry that starts to read or changes type gets `history` = `standard` (days and
sessions) or nothing (workouts); one that no longer reads has neither. After the
write: rows shown from before the new first day go and `readFrom` moves up to it;
rows of workouts no longer picked go; newly picked ones leave `ledger.copied`; the
first pass reads the newest slice of the range in place of a fixed 365 days, with
`force`; then `continueHealthPast()`.

### 6.2 K: TrackerKit

| File | What |
|---|---|
| `Util/Health/HealthPast.swift` (new) | §3 |
| `Util/TID.swift` | `TID.micros(of:) -> Int?`, a TID's time, for a pick's day |
| `Util/Health/HealthConsent.swift`, `HealthGate.swift` | the keys, `rkey` |
| `Util/Health/HealthLinkFlow.swift` | the step |
| `Util/Health/HealthWorkouts+Plan.swift` | `picked`; `sorted` for the list |
| `Util/Health/HealthWords+Past.swift` (new), `+Section`, `+Sheet`, `HealthWords.swift` | §1's words. `Context` gains `today: String = ""` (in the contract commit; S fills it in), and `date` prints a day of another year with its year (`.monthDayYearShort`): the `History` row, `limited`, `copyPast` and this step all use it |
| `Util/Health/HealthFirstFigures.swift` | bars from the range's first day |
| `Util/Health/HealthSource.swift` | §6.1; `events(until:)` |
| `Store/HealthOverlay.swift` | `readFrom`, `ready()`, the two sizes |
| `Store/TrackerStore+HealthPast.swift` (new) | the job, `healthPast`, `healthPastWorkouts` |
| `Store/TrackerStore+Health.swift`, `+HealthWorkouts`, `+HealthApply`, `+HealthView`, `+HealthStanding`, `StoreHealth.swift` | the window, no `copyHealthPast`, the view per tracker, `past` in the standing |
| `Store/Pure/DrainOrder.swift`, `TrackerStore+Drain.swift`, `Store/Core/StoreEnvironment.swift` and the `Net` side | the last lane, the pause, `RateLimit?` handed back |
| `Util/Trackers/TrackerPageHistory.swift` | `latestRoute` stops early |

Order: the contract; `HealthPast` with its tables; the flow; gate and consent; the
overlay and the view; reading; copying; the drain.

Tests (`Tests/TrackerKitTests`): `Health/HealthPastTests` (R, C, T, S, `choice`,
`cut`, `renewed`, `toCopy`, `hours` at 1, 1,500, 1,501, 3,650, 5,000, 10,500),
`HealthLinkFlowTests` (F), `HealthGateMatrixTests` (G; every hold reason with a
picked rkey), `HealthConsentTests` (both keys there and back; today's file byte for
byte when neither is set; a bad `history`), `HealthWordsTests` (every line of §1,
one and many, in two locales, a day of this year and of another),
`Store/HealthPastPassTests`:

- everything over ten years: slices newest first, each a year; a wake between two
  is served; `readFrom` after each; nothing after the last;
- an empty answer doesn't move `readFrom`; the type allowed later comes in; a
  limit that moves back brings the days it opened;
- from today: a wake naming last month shows nothing; a day typed through does;
- a unit changed: every day comes again in the new one, a typed one from before the
  range too;
- narrowed: rows gone, copies still stored, consent cut, a queued copy of a cut day
  dropped by the drain;
- a relaunch in the middle, of reading and of copying: nothing twice, nothing lost;
- unlinked, deleted, archived, another account, flagged for deletion, in the
  background: nothing read, shown or queued after it;
- today's entry with none of the new keys: the same rows as before, read once more;
- ticks: only those; a deleted one; one deleted in the app and ticked again; a
  column turned on; 120 of them in three portions;
- copies: 50 at most in the outbox; rkeys and records equal to today's past copies;
  none of heart rate; the web's reader (`check-scripts` untouched) needs nothing;
- the drain: a log made during the last lane is the next request; a tenth left
  pauses and `resetIn` ends it; a 429 pauses only them; `pending` never counts them.

### 6.3 S: the screens and HealthKit

| File | What |
|---|---|
| `Tracker/Screens/Health/HealthHistoryStep.swift` (new) | the step: `SheetScaffold`, `ChoiceGroup`, the date row, the box, `CheckboxList` |
| `HealthLinkSheet.swift`, `HealthLinkModel.swift` | the step's page; `past` with both answers (`askFirst`, `answered`); `.readPast` in a task that ends with the sheet; `history(of:tools:) async` beside `scope(of:tools:)`; the outcome's row |
| `HealthSettingsSection.swift`, `AppleHealthModel.swift` | the action, busy while asked; the note |
| `Platform/Health/HealthReads.swift`, `HealthSync*.swift`, `HealthKitStore.swift` | `firstDay`; `events(until:)` |
| `App/Preview/PreviewHealth.swift` | §6.4 |

Reuse: `ChoiceCard`, `FieldLabel` and `DatePicker` as in `DayPicker`,
`CheckboxLabel`, `CheckboxList` (lazy above its own threshold) with the import
sheet's row settings, `PrivacyNote`, `LoadingRegion`, `FormNote`, `HealthBlocker`.
No new primitive. New tracker and first run need no change of their own: the sheet
they open has the step, and `HealthApply.past` is applied with the rest.

Tests: `HealthLinkModelTests` (the step from settings, from New tracker, from a
take-over; none when nothing is shared; the list's task cancelled on close),
`HealthReadTests` (`firstDay` for a quantity, a night, a sport, nothing;
`events(until:)`), `HealthNewTrackerTests` (put away on this step: no tracker; ticks
applied once it is made). Shots, iPhone and iPad, light and dark, and one at the
largest text size: the step for steps, for runs with the list, with the box, the
date row, the empty line, a failure, the section with each note.

### 6.4 Sample data

- **Preview**: `-health history`: what `samples` has, and one steps, water and sleep
  sample a day back to 3 February 2019, 214 runs over those years (two in the last
  month are the sample account's own rows, so `Already here.` is drawn; one is a
  ride). `-health-sheet history` opens the step on a first link, `past` with `all`
  chosen, `history-change` the later one; `-health history-limited` shares from 21
  September.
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
come in; the first paint with an overlay over 2 MB; an hour of copying with a log
made in the middle; whether the backend's `limit` comes back from a real host.

## 7. What it changes elsewhere

For whoever carries it in. Nothing here is edited by this document.

**`00-conventions.md`**
- Front matter and §8: I-105 `Decided 2026-12-26 (owner): (b), and a list of past
  workouts to tick; 26-health-history.md.` Strike "**Default: (a).**".
- §7, four rulings, from C-258 or the next free: (1) how far back is this device's,
  kept in `HealthDeviceEntry.history` and `picked`, defaults 12 months and the link
  day; (2) a past workout is shown or copied only by its key, and
  `CopyConsent.picked` and `HealthGate.publish(rkey:)` carry that; (3) past copies
  come from the overlay, 50 at a time, in the drain's last lane, with a tenth of the
  host's limit left, outside `pending`; (4) the view is made per tracker, and an
  overlay over 2 MB is read off the main actor.
- §8: the questions of §8 below, from I-130 or the next free. §3.17: `HealthPast`,
  `HealthHistory`, `HealthPastStep`, `HealthPastStanding`.
- §7's I-12 text: "copying earlier days is opt-in" stands.

**`20-healthkit.md`**
- §4, `HealthSource`: `firstDay`, `events(…until:)`.
- §7.3 "**Forward** (automatic): from `linkedAt`, over the last 7 days": from the
  first day of the tracker's range (26 §3.2). "**History import** (opt-in, off by
  default): from `max(intended start, earliestAuthorizedSampleDate)`": reading the
  past is 26 §5.3 and copying it 26 §4; still additive and `backfill: true`.
- §7.3 "a longer gap is 25's copy-past job": 26's job.
- §7.6 step 3 "The window starts on the link's day…": add "An earlier one comes in
  when its rkey is in the device entry's `picked` (26 §3.6)."
- §7.6 "Copying", "Copies are queued oldest first, with one call per pass": for
  what is on or after the consent day; earlier ones 26 §5.3, newest first.
- §7.6 "Waking", "A window longer than 30 days (copying history) runs in the
  foreground after 25's question": 26's job.
- §7.6 "Deletion goes one way": a past row shown here is found by its uuid and
  start (26 §3.6).
- §11: 26 §6.2. §12: 26 §6.5.

**`25-health-opt-in.md`**
- §0: a line for the step. §2.2 and §9.1's tables: `history`, `picked` (this
  device, never leaves), and `readFrom` in the overlay's row.
- §3.1: first run takes the defaults, with no step. §3.2: "How far back?" follows
  Apple's sheet; put away there, no tracker. §3.7: a take-over has the step; range
  and ticks are each device's.
- §4.1's drawing: the step between Apple's sheet and apply.
- §4.4: "so the box copies only those (`pastFrom` = that day). How far back a
  workout tracker can show and copy is I-105.": "so the box agrees to those since
  that day and to the earlier ones shown, by key (26 §4)."
- §4.7: "it shows workouts from today": "or the past ones ticked"; the limited row
  only when the range begins before the window; the Copying row (26 §1.5).
- §5.2, *Active here*: the `History` row always, the action, the notes (26 §1.4).
- §9.2: the keys, in the example and the prose ("how far back it agreed to copy
  history"). §9.4: the types and `publish`'s last lines. §9.5 steps 1, 2 and 7: the
  range; the past copied by 26's job. §9.6: P3 to P20, F6, F14 and W6 stand; W6's
  date gains its year when it isn't this one.
- §10.3's review notes: add "The person chooses how far back a tracker is filled
  in, and which past workouts come in." §10.5's policy text stands: it names no
  period.
- §12: I-105 struck. "For 00": likewise.

**`12-screens-trackers.md`**
- §7.13: a line: Apple Health's past workouts have a list of their own in the link
  sheet (26 §1.3), with this sheet's rows and notes.
- §10, the Apple Health section: the row and the action. §11, From Apple Health:
  the step in the sheet.

**`02-store.md`** §2.4: the drain's last lane, the pause, what `pending` counts;
the table of services: the two puts give back `RateLimit?`.

**`docs/ios/README.md`**: a row for `port/26-health-history.md` ("How far back
Apple Health fills a tracker in, and which past workouts; amends 20 and 25; settles
I-105"); two items after N6.5, **N6.6a** (TrackerKit) and **N6.6b** (screens and
HealthKit, after its contract commit); the owner list's "I-101 to I-106" without
I-105; "years of real data were not seen": 26 §6.5.

**The web**: nothing. `CLAUDE.md`, `docs/SPACES.md` and `legal.js` name no period.

## 8. For the owner

Each has a default the build takes.

1. **Thousands of copies weigh on every load**, here and on the web (§5.4), and
   are public for good once written. Default: allowed, with the box off and the
   time said over 1,500.
2. **Ticks are strict.** A past workout that reaches Apple Health later waits in
   the list. Default: yes. The other way (a range that takes what comes) would copy
   runs nobody ticked.
3. **First run has no step.** Default: 12 months for each, changed in settings.
4. **Past copies aren't in the sync words** and don't hold up a sign-out, which
   ends them. Default: the tracker's Apple Health settings say what is left.
5. **More days can finish a goal or lengthen a streak** on this device, as today's
   first year can. Default: left so.

## 9. Decided here

| Decision | Why, and what else it could have been |
|---|---|
| After Apple's sheet, before anything is written | Before it no first day or count is known. After the write, the default year would come in, and be shown, under someone who wants "from today" |
| `×` on the step cancels the link | As every step of the sheet. Taking the default instead would link a tracker someone was backing out of |
| One value for days, a set of keys for workouts | A range for workouts too would need a rule for the unticked ones in it |
| The day itself is kept, not "12 months" | A rolling year would take away a day already shown |
| Consent lists workouts by key | "Also copy the 214 runs" is about 214 runs. A first day alone would let one ticked next year be copied unasked |
| `From a day you pick` is in | One row and the system's picker |
| Copies come from what is shown | The figure seen is the figure copied, and Apple Health is read once. Reading again was a second job |
| The past only in front | The background gives seconds; 25 says "while the app is open" |
| 50 at a time, a tenth left | One request's wait for a log, 84 ms to queue, room for 160 logs in the worst hour. All at once froze the main actor for 1.5 s |
| One query for the list, not year by year | Figures are in the workouts already; the list appears once and never moves under a finger |
| No route in the list | 30 ms each; and nothing is read that wasn't ticked |
