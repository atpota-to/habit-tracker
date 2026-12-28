# 25 · Apple Health: the opt-in flow

Port target: iOS 27.0, Xcode 27.1 (Swift 6.4), as every other port file.
Written 2026-10-20 from the owner decision of that day: **Apple Health
needs a clear opt-in flow, so people understand what is happening.** Checked
against Apple's DocC JSON, the HIG (Privacy, HealthKit), the App Review
Guidelines (last updated 16 October 2026), the iOS 27 release notes and the
iPhone User Guide for iOS 27. Sources and the verification log are at the
end. Updated 2026-12-16 for the web at `ddecb23` (Phase 8: units, private
form columns, workouts and routes, and the web's privacy page), and
2026-12-17 for the web at `2ac5180` (P9.1, several accounts on one device,
and the Atmosphere wording), then for the web at `7ad3c23` (main after
#177, P9.2 and P9.3, and #176, P10 Books and Films); the update log at the
end lists what changed. **How far back a tracker is filled in, and which past
workouts come in, are `26-health-history.md`'s** (2026-12-26, I-105), which is
binding over this file: the step, its words, the consent for the past and the job
that reads and copies it. The sentences below say where it comes in.

Tags: **[27]** new in the iOS 27 SDK; **[unverified]** not confirmed in a
primary source, check on a device.

Precedence: `00-conventions.md` binds this file except where §11.1 lists a
change to it. Where this file and `20-healthkit.md` overlap, this file owns
everything the person sees and every consent rule (20 §4 "Rules that shape
the UX", 20 §8, the `LinkHealthButton` sketch); 20 keeps the HealthKit
engine (queries, writes, sync ids, reconcile). This file also replaces the
proposals in 12 §12.2 (Health), 13 §7.9 (Apple Health) and 13 §18
(HealthKit row).

---

## 0. The short version

1. **Three things, chosen separately, never bundled.**
   (a) What Apple Health lets the app **read** and **save**: only iOS's own
   sheet grants it, type by type, and only Settings can take it back.
   (b) For each tracker, **where its figures from Apple Health go**: *Only on
   this iPhone* (the default), or *Copied into the tracker*, which makes
   them entries in the person's account: public data, or entries in a private
   space with the not-encrypted sentence. A copied workout's private
   columns and a private route go into the row's part in the personal
   space beside its entry (08 `fieldPrivacy.splitRow`), never into the
   entry (§2.2).
   (c) Whether **what the person logs** in that tracker is also saved into
   Apple Health.
2. **Sensitive types never leave the device.** Reproductive health
   (menstrual flow, menopause and every type Apple files under Reproductive
   Health), state of mind, heart and blood-pressure readings, alcohol, and
   any type this app does not name as everyday: read-only, figures only on
   this device, and their link config is kept on the device too, so no
   record says the tracker reads Apple Health. The tracker record itself
   (its name, unit, choice words or columns) is still public data unless it
   is in a space, so New tracker seeds no name for a sensitive preset and
   says so (§3.2, I-46). The app never saves them into Apple Health in v1
   (§2.3). A workout's heart rate read from Apple Health is kept the same
   way inside an everyday link: shown on this device, never copied
   (I-81's default, §2.6).
3. **Entry points** (§3): first run (a step that appears only when a pick
   can fill in, all boxes off), New tracker (*From Apple Health*), each
   tracker's settings (an *Apple Health* section), Settings and You (an
   *Apple Health* row opening the review-and-revoke screen), a challenge's
   Join sheet (a consent box inside the card, off, Join waits for it). Siri,
   widgets and Shortcuts never ask and never read Apple Health themselves.
4. **One link sheet** does every change (§4): *Choose* (with Cancel) →
   *Stop* confirmations for anything turned off (with counts) → *Copy*
   confirmation before the first copy (with an opt-in to copy the days
   already shown, off) → the **explainer** (one button, `Continue`, as the
   HIG asks of a screen before a system request) → **Apple's sheet** → **How
   far back?** when Apple Health shares anything earlier (26 §1.1), its own
   opt-in to copy off too → the **outcome**, which says honestly that a
   refused read looks the same as no data and, on iOS 27, how far back Apple
   Health shares.
5. **Stopping is always one step away** and defaults to keeping data:
   copied entries are kept unless the person picks *Delete them*, samples
   saved to Apple Health stay unless they tick *Also remove* (consistent with
   I-15). The counts are shown. The review screen has *Stop everything* and
   says plainly that only Settings › Privacy & Security › Health can take
   away Apple Health's permission.
6. **Consent is enforced in code, not only in copy** (§9). A pure TrackerKit
   gate (`HealthGate`) decides before every read, every save and every
   publish, and the drain re-checks it at flush. Publishing needs the
   record's `health.publish`, a **consent receipt on this device** given
   since copying was last turned on (`publishFrom`), an everyday type, a
   matching repo, and a day on or after this device's consent day (earlier
   days only as history the person agreed to copy, and an earlier workout also
   when its key is one they ticked and agreed to, `backfill: true`: 26 §4).
   Receipts and device-only links live in one file outside every backup.
7. **App Review** (§10): the flow is built for 5.1.1(ii)–(iv), 5.1.2(i),
   (ii), (vi), 5.1.3(i)–(ii) and 2.5.1, and for Apple's "express permission"
   rule. The remaining risk is Apple's "only share with a third party that
   provides a health or fitness service" rule against a world-readable
   network; a single flag (`FeatureFlags.healthCopying`) removes copying
   everywhere if review objects. The privacy label declares Health and
   Fitness from the first release, for what people type by hand as well as
   for copying (00 C-80, §10.4). A build that can write a workout's route
   (Import from a file or copying) adds Precise Location (I-106), and the
   web's privacy page (`/privacy`, #168) needs an Apple Health section
   before Health ships (§10.5).
8. **Workouts and routes** (web Phase 8, D-28; 20 §7.6). A workout tracker
   (a form with `entryMode: 'workout'` and a `sport`) can fill in from
   Apple Health, one row per workout, through the same gate. Copying
   writes each workout as the web's file import does (02 `importWorkouts`),
   entries Off your profile, private columns and a private route in the
   personal space. The route is read only while the tracker's routes are
   on, and only a simplified line is ever kept. The copy confirmation says
   what goes where, and its receipt records it: a later setting that puts
   more into the account (a column turned on or made public, routes turned
   on) holds copying on this device until the person agrees again
   (`widened`, §2.6, I-101). A workout tracker stays loggable by hand
   and asked in check-ins (C-214).
9. **Units** (D-24, D-25; C-212). Weight, distance and water trackers
   measure their dimension and store its base unit; no unit is chosen at
   link time, and the Unit row is the owner's pin (§3.2).
10. **Several accounts on one iPhone** (P9.1, D-29; 20's C-216).
   Apple Health's permission is the app's, so every account here shares
   it. Links, receipts and the copy switch are per tracker, so per
   account. Only the active account reads Health into its trackers and
   copies; a switch keeps every account's links. Signing an account out
   of this iPhone (from Settings, or another one from Accounts) forgets
   its links here (§3.7, §9.2).

---

## 1. Scope and words used here

- **Figures**: the values a Health-read tracker shows (a day's steps, a
  night's sleep, a workout session). Used in copy because "data" and
  "values" read as jargon.
- **Device-only figures**: the on-device overlay of 00 §3.17
  (`HealthOverlay`); never enqueued, never in a record.
- **Copied figures**: `auto: true` entries written to the tracker's repo or
  space by the reconciler (20 §7.3, C-9).
- **Saving**: writing the person's own entries into Apple Health (20 §6).
- **Link**: a tracker's `health` config (C-8), in the record for everyday
  types, on the device for sensitive types (§9.3).
- **This iPhone**: every sentence names the device it runs on with
  `HealthWords.device` (`this iPhone` / `this iPad`). The copy below writes
  `this iPhone`.

Not in scope: the HealthKit queries and writes (20 §5–§7), the mapping of
types to tracker shapes (20 §9; this file only adds the tier and the words),
StoreKit supporter payments (I-6), the web app's read-only display of a
linked tracker (I-13 follow-up), and **clinical health records** (FHIR
records from providers): the app requests none (`com.apple.developer.healthkit.access`
is `[]`, 00 §2; Apple: "App Review may reject apps that don't use the data
appropriately"). Reading them would need the
`NSHealthClinicalHealthRecordsShareUsageDescription` key, the sensitive
tier and their own explainer lines here first.

---

## 2. The model the person sees

### 2.1 Three separate choices

| | What it is | Who decides | Where it is shown | Can the app tell the result? |
|---|---|---|---|---|
| (a) **Permission** | Apple Health lets this app read type X, save type Y | iOS's sheet; afterwards only Settings or the Apple Health app | The system sheet; the app only points to Settings | Saving: yes (`authorizationStatus(for:)`). Reading: **no**, a refused read looks like no data. iOS 27 can report a limited history window only (`earliestAuthorizedSampleDate(for:)` **[27]**) |
| (b) **Where its figures go** | Per tracker: *Only on this iPhone* or *Copied into the tracker* | The person, in the app | The link sheet, the tracker's Apple Health section, the review screen | Yes (record + device receipt) |
| (c) **Saving what you log** | Per tracker: the person's own entries go into Apple Health too | The person, in the app (and (a) for the save type) | Same as (b) | Yes |

Rules that keep them separate:

- The app never draws its own permission switches (HIG: "Avoid adding custom
  screens that replicate the standard permission screen's behavior or
  content"; "Manage health data sharing solely through the system's privacy
  settings. … Don't confuse people by building additional screens in your
  app that affect the flow of health data"). The app's controls are about
  **this tracker**, worded as what the tracker does (*Fill it in from Apple
  Health*, *Save what you log here to Apple Health*), never *Allow* or
  *Access*, and they decide only where this app puts what it already read
  (§10.2 risk 4).
- Choosing (b) or (c) never grants (a), and (a) never turns on (b) or (c).
  Turning off (b) or (c) in the app never changes (a); every place that stops
  something says so where it matters (§5.3, §6).
- (b) only exists when the tracker reads. A save-only link has no figures
  from Apple Health: what the person logs is an ordinary entry with the
  tracker's own visibility, and saving it copies it into Apple Health.

### 2.2 The three places a figure can live

| Destination | Applies when | Words (title / description) | What is written |
|---|---|---|---|
| **Only on this iPhone** (default) | any read link | `Only on this iPhone` / `The app shows them here and never sends them anywhere.` badge `Default` | Nothing. The overlay, on this device |
| **Copied into the tracker, public repo** | the tracker is in the person's public repo (Public or Off your profile) | `Copied into the tracker` / `Each day’s {steps} becomes an entry in the tracker. Entries are public data, kept off your profile and the feed.` | `auto: true` entries, **`visibility: "unlisted"`** whatever the tracker's own visibility (I-44). A workout row's A private space columns and a private route go into the row's `…entryPart` in the personal space instead (§2.6) |
| **Copied into the tracker, in a space** | the tracker is in a private space | `Copied into the tracker` / `Each day’s {steps} becomes an entry in the tracker, in its private space. {SpaceCopy.notEncrypted}` | `auto: true` entries in the space (C-28 leak rule unchanged); a workout row keeps every column there and no route (§2.6) |

A tracker's repo is fixed at create, so one tracker only ever offers two of
the three: *Only on this iPhone* and the *Copied into the tracker* that
matches its repo. How far back the figures go, and which past workouts are
brought in, is kept on this device alone and never leaves it (26 §2.1). New
tracker offers whichever matches the step-4 choice (§3.2). For event presets
(workouts, mindful sessions) the description says `Each {workout} becomes an
entry…` instead of `Each day’s {…}`.

Why copied entries are always written Off your profile: the feed and
profiles filter the **entry's** `visibility = 'public'` (CLAUDE.md;
`src/services/feedService.js` `loadGlobalFeed`, `loadFollowingFeed` and
`loadUserFeed`, the last also feeding a profile's tiles through
`usePeopleWeek`; sql/014 indexes the column), while challenge boards count
entries whatever their visibility (sql/020, re-created by sql/022 and again
by `sql/025_units.sql`, which also scores only matching dimensions). So the
figures reach a challenge board and the person's own devices but never a
feed or a public profile, which keeps one honest sentence for both
visibilities and avoids a daily broadcast of health figures (owner question
I-44).

Since web P8.2 one more surface reads them: a tracker that carries
`metrics` shows its metric tiles to anyone who opens its page, signed in
or out, worked out from **all** of the owner's entries, Off your profile
ones included (`src/screens/tracker/RemoteTracker.jsx` over
`hooks/useRemoteEntries.js`; only a private column is left out,
`fieldPrivacy.viewerRows` and `metricShownToOthers`). A workout tracker
starts with its sport's default metrics (09 `workout.defaultMetrics`), so
its copied runs show there as "This week" figures. The copy confirmation
says so in one sentence when the tracker has metrics anyone can see (§4.4;
I-104 asks whether that is enough).

**What a copied workout writes.** A workout tracker (20 §7.6) copies each
workout as one row. Where each part of it goes follows the tracker's own
settings, the same split the web uses for a row it imports from a file (08
`fieldPrivacy.splitRow`, 02 `importWorkouts`); while the personal space
hasn't loaded on this device, a row with a private route or a private
column waits and the next pass tries again (20 §7.6, "Copying"; the web's
import waits only for a private route and drops a private column's value,
which a copy that is never made again can't afford):

| Part of the row | Tracker in the public repo | Tracker in a private space |
|---|---|---|
| Columns that are Public or Off your profile | the entry (`visibility: "unlisted"`) | the entry, in the space |
| Columns that are A private space | the row's `…entryPart` in the personal space, same rkey; where the personal space can't be written, **saved nowhere** (never in the entry) | not offered (every column is private) |
| Heart rate (`hr`, `hrMax`) read from Apple Health | never copied, shown on this device only (§2.6) | never copied |
| The route, routes Public | the entry, simplified with the first and last 500 m cut off, **public for good once saved** | no route (routes are never offered in a space) |
| The route, routes A private space | the part only, simplified; where the part can't be written, **saved nowhere** | no route |
| The route, routes Off | not read | not read |

The full track (every point and its time) is read into memory only while
the row is built and is never stored, enqueued or sent (09
`route.storedRoute` is the only producer of a route, as on the web).

### 2.3 Sensitive types

`HealthPolicy` (§9.4) has an **allow-list** of everyday metric ids; every
other id, including any added later, is sensitive (fail-safe).

| Tier | Metric ids (20 §4 `HealthMetric`) | Read | Where figures go | Save to Apple Health | Link stored |
|---|---|---|---|---|---|
| everyday | `steps`, `walkingRunningDistance`, `activeEnergy`, `exerciseMinutes`, `standHours`, `flightsClimbed`, `bodyMass`, `bodyFat`, `sleep`, `mindfulSession`, `workout`, `water`, `caffeine`, `toothbrushing` | yes | device (default) or copied | where 20 §4 has share types (`bodyMass`, `bodyFat`, `mindfulSession`, `workout`, `water`, `caffeine`, `toothbrushing`) | in the record (`health` key, C-8) |
| sensitive | `stateOfMind`, `menstrualFlow`, `menopausalState`, `restingHeartRate`, `hrvSDNN`, `hrvRMSSD`, `bloodPressure`, `alcoholicDrinks`, and every other id (for example `bleedingAfterMenopause` **[27]**, medications, `sexualActivity`, scored assessments) | yes | **device only, fixed** | **never in v1** | **on this device only** (§9.2) |

Why these:

- The earlier lists: I-12's (menstrual, menopause, bleeding, medications,
  state of mind) and 20 §8 item 3's (adding sexual activity and
  mental-health assessments). The owner's words on 2026-10-20 name no
  types ("for health records and such, we should have a clear opt in flow
  so people understand what's happening"). Apple files menstrual flow,
  intermenstrual bleeding, cycle
  irregularities, cervical mucus, ovulation, progesterone and pregnancy
  tests, sexual activity, contraceptive, pregnancy, lactation, menopausal
  state and bleeding after menopause under **Reproductive Health**
  (`HKCategoryTypeIdentifier` topics), plus `basalBodyTemperature` among
  quantity types; the iOS 27 release notes classify the two new menopause
  types "under Reproductive Health".
- 20 §8 item 3 adds state of mind and mental-health assessments;
  medications use per-object authorization (20 §1).
- Added here, conservatively: heart readings and blood pressure (Apple's
  "Vital signs") and alcohol (Apple's "Alcohol consumption"), because a
  published series can reveal a condition. The owner can move any of these
  to everyday (I-42).
- **Why sensitive types are not saved either:** anything logged in this
  app is a record in the person's account first (public data, or a space the
  host and every signed-in app can read). Saving a period or a mood from the
  app would publish it on the way to Apple Health. In v1 these are logged in
  Apple Health and shown here (I-45 asks about state of mind).
- **Why the link stays on the device:** a public record saying
  `metric: "menstrualFlow"` tells everyone the person tracks it. The link is
  in `health-device.json` (§9.2); the web and other devices see an ordinary
  tracker with no entries. The record still carries the tracker's name and
  set-up (substrate, input, unit, a choice tracker's words, a form's
  columns), and 20 §9's shapes for sensitive types can say what they are
  (menopause stages as choice words, `systolic`/`diastolic` columns). So
  New tracker seeds no name for a sensitive preset, starts with nothing
  chosen for who can see it, as every tracker from Apple Health does (D-35),
  and says that its name and set-up are public data (§3.2); in a
  private space the record is off the firehose. I-46 asks whether to go
  further.

### 2.4 Copy rules applied, and the fixed words

Every string below is produced by TrackerKit `HealthWords` (§9.4) so views
never compose copy and tests can check it. Rules (spec §7, CLAUDE.md "Copy
earns its place"): sentence case, plain sentences, no exclamation marks, no
em dashes, units after values, curly apostrophes (12 §12.3), the three
visibility words exactly (*Public*, *Off your profile*, *A private space*),
one privacy sentence per screen, `SpaceCopy.notEncrypted` verbatim beside
every space (I-1). HIG editorial rules: always *Apple Health*, never
*HealthKit*; no Apple Health icon as a button (v1 draws no Apple Health icon
at all; if the owner wants one, it is Apple's unaltered asset, beside the
words, never tappable).

| Constant | Text |
|---|---|
| `HealthWords.name` | `Apple Health` |
| `HealthWords.device(.iPhone/.iPad)` | `this iPhone` / `this iPad` |
| `HealthWords.settingsPath` | `Settings › Privacy & Security › Health` **[unverified on iOS 27 labels, §12]** |
| `HealthWords.healthAppPath` | `in Apple Health, tap Summary, then your picture or initials, then Apps` (iPhone User Guide, iOS 27: "Tap Summary, then tap your picture or initials. Below Privacy, tap Apps") |
| `HealthWords.consentVersion` | `1` (bump when a consent sentence changes meaning; §9.5) |

`SpaceCopy.notEncrypted` is not a `HealthWords` string: views append the
one shared constant. D-8 (decided 2026-10-20; I-1 settled) fixed its words
for both apps, byte for byte `src/constants/spaces.js`: `A space limits who
can ask for the data. It isn’t encrypted: the server that hosts your
account, and any app you sign in to, can still read it.` It has no dash, so
every sentence here that ends with it keeps the no-dash rule.

### 2.5 What it reads: the presets and their words

`HealthPresets.all` (TrackerKit, §9.4) in picker order. Mapping to substrate,
input, aggregation and unit is 20 §9's table; 20 has no type for it yet, so
§11.2 adds `HealthMapping` (20 §9's rows as data, in 20's
`Util/Health/HealthMetric.swift`, owner 20). The words are this file's.

| Preset id | Metric | Group | Title | Description | Noun in sentences | Save line (when the person may save) |
|---|---|---|---|---|---|---|
| `steps` | steps | Activity | `Steps` | `Each day’s steps` | `steps` | |
| `distance` | walkingRunningDistance | Activity | `Walking and running` | `How far you walked or ran each day` | `walking and running distance` | |
| `activeEnergy` | activeEnergy | Activity | `Active energy` | `Energy burned moving, each day` | `active energy` | |
| `exerciseMinutes` | exerciseMinutes | Activity | `Exercise minutes` | `Minutes of brisk activity each day` | `exercise minutes` | |
| `standHours` | standHours | Activity | `Stand hours` | `Hours in which you stood for a minute or more` | `stand hours` | |
| `flights` | flightsClimbed | Activity | `Flights climbed` | `Flights of stairs each day` | `flights climbed` | |
| `weight` | bodyMass | Body | `Weight` | `Your latest weight each day` | `weight` | `Each weight you log here goes into Apple Health too.` |
| `bodyFat` | bodyFat | Body | `Body fat` | `Your latest body fat each day` | `body fat` | `Each reading you log here goes into Apple Health too.` |
| `sleep` | sleep | Sleep and mindfulness | `Sleep` | `Hours asleep each night` | `sleep` | |
| `mindfulMinutes` | mindfulSession | Sleep and mindfulness | `Mindful minutes` | `Minutes of mindfulness each day` | `mindful minutes` | |
| `meditated` | mindfulSession | Sleep and mindfulness | `Meditated` | `Yes on any day with mindful minutes` | `mindful minutes` | |
| `mindfulSessions` (event) | mindfulSession | Sleep and mindfulness | `Mindful sessions` | `Each session, timed` | `mindful session` | `Each session you time here goes into Apple Health as mindful minutes.` |
| `workouts` (event) | workout | Workouts | `Workouts` | `Each workout, as a timed session` | `workout` | `Sessions in the categories you match to a workout go into Apple Health as workouts.` |
| `workedOut` | workout | Workouts | `Worked out` | `Yes on any day with a workout` | `workouts` | |
| `workout-run` (event, workout tracker) | workout | Workouts | `Running` | `Each run, with its distance and time` | `run` (plural `runs`) | |
| `workout-ride` (event, workout tracker) | workout | Workouts | `Cycling` | `Each ride, with its distance and time` | `ride` (plural `rides`) | |
| `workout-swim` (event, workout tracker) | workout | Workouts | `Swimming` | `Each swim, with its distance and time` | `swim` (plural `swims`) | |
| `workout-walk` (event, workout tracker) | workout | Workouts | `Walking` | `Each walk, with its distance and time` | `walk` (plural `walks`) | |
| `workout-hike` (event, workout tracker) | workout | Workouts | `Hiking` | `Each hike, with its distance and time` | `hike` (plural `hikes`) | |
| `workout-row` (event, workout tracker) | workout | Workouts | `Rowing` | `Each row, with its distance and time` | `row` (plural `rows`) | |
| `water` | water | Food and drink | `Water` | `How much you drank each day` | `water` | `Each amount you log here goes into Apple Health too.` |
| `caffeine` | caffeine | Food and drink | `Caffeine` | `Caffeine each day, in mg` | `caffeine` | `Each amount you log here goes into Apple Health too.` |
| `brushedTeeth` | toothbrushing | Self care | `Brushed teeth` | `Each time you brush` | `toothbrushing` | `Each time you mark it here goes into Apple Health too.` |
| `stateOfMind` | stateOfMind | Kept on this iPhone only | `State of mind` | `Your daily mood from Apple Health` | `state of mind` | never |
| `menstrualFlow` | menstrualFlow | Kept on this iPhone only | `Menstrual flow` | `Each day’s flow` | `menstrual flow` | never |
| `menopause` | menopausalState | Kept on this iPhone only | `Menopause` | `Your menopause stage` | `menopause stage` | never |
| `restingHeartRate` | restingHeartRate | Kept on this iPhone only | `Resting heart rate` | `Each day’s resting heart rate` | `resting heart rate` | never |
| `hrv` | hrvSDNN | Kept on this iPhone only | `Heart rate variability` | `Each day’s average, in ms` | `heart rate variability` | never |
| `bloodPressure` | bloodPressure | Kept on this iPhone only | `Blood pressure` | `Each reading` | `blood pressure` | never |
| `alcoholicDrinks` | alcoholicDrinks | Kept on this iPhone only | `Alcoholic drinks` | `Drinks each day` | `alcoholic drinks` | never |

Group headings (h3 in the picker): `Activity`, `Body`, `Sleep and
mindfulness`, `Workouts`, `Food and drink`, `Self care`, `Kept on this
iPhone only`. Under the last heading, once: `The app never sends these
anywhere or saves them to Apple Health.` Presets 20 §9 lists but this file
leaves out of v1: `hrvRMSSD` (offer once it has data), symptoms, medications,
calories eaten, time in daylight, walking heart
rate, the emotions log and bleeding after menopause (symptoms, medications,
calories eaten, time in daylight, walking heart rate and bleeding after
menopause have no `HealthMetric` id in 20 §4 yet); each needs its words
here first. 20 §9's old workout log dataset is gone: the workout tracker
row (20 §7.6) replaced it, and the six `workout-*` presets are its words.

**The workout presets** (web P8.5 and P8.7, D-28; 20 §7.6). One per sport
of 09 `workout.SPORTS`, in its order; the title is the sport's `name`, the
noun its `noun` and `plural` (`run`/`runs` to `row`/`rows`), and counts go
through 09 `workout.countWords` (`12 runs`, `1 ride`, `1,234 rows`).
Sentences about one workout use the noun (`Each run in Apple Health shows
here`), sentences about them all the plural (`Reads runs`, `It asks
whether this app may read your runs`). Each
seeds the web's `workout-<sport>` template (`src/constants/onboardingPresets.js`,
12's port): the name, the sport's default columns (`run`: distance, moving
time, elevation, heart rate; `ride` adds cadence; `swim` and `walk`:
distance, moving time; `hike` adds elevation; `row`: distance, moving time,
heart rate) and its default metrics (09 `workout.defaultMetrics`). The
link is the everyday metric `workout`, direction `read` only (20 §4: a row
logged by hand has no start time to save), so they have no save line.
They are not in first run (the web's Athlete persona is unchanged) and
New tracker never offers routes on them (as on the web); the person turns
routes on later in the tracker's settings (§2.6). The `workouts` time
tracker preset above is unchanged: a timed session per workout, never a
form row.

### 2.6 Workouts: heart rate, the route, and what a consent covers

**Heart rate** (I-81, default (a)). Inside the everyday `workout`
link, the `hr` and `hrMax` figures Apple Health gives are treated as a
sensitive type is: shown on this device (20 §7.6's view adds them to a row
only here), never copied, whatever the column's own visibility, and never
saved to Apple Health (a workout tracker is read only). A heart rate the
person types into a row is their own input and is stored as the column
says. The overlay's heart rate is **display only** (C-231): every
path that writes or sends a row (an edit in the log sheet or History, the
check-in card's Same again, Duplicate, a CSV or Your data, a post or a
share card, Agent access) starts from the stored row (02
`entriesByTracker`), never from the view, so an edit never stores a figure
Health gave. The Choose step, the copy confirmation and the explainer say
it once each (§4).

Why not follow the column's visibility, as a file import does: a file is
something the person picked and read on this device; a Health link copies
every future workout from every app and watch, unattended, and 25 already
keeps heart readings on the device (§2.3, I-42). Moving heart rate to
everyday or to "the part when the column is A private space" is I-81's
option (b) or (c), an owner call.

**The route.** A workout tracker's routes setting (Off, Public, A private
space: 12's How you log it, web `trackerForm.js#ROUTE_CHOICES`) is the
person's choice, made in the tracker's settings with the web's own words
(`routePublicWords`: `Routes are public for good once saved. The first and
last 500 m are cut off before saving.`; `ROUTE_PRIVATE_WORDS`: `Kept in
your private space.`, beside `SpaceCopy.notEncrypted`). Health adds no
toggle of its own (I-86, default (a)):

- Routes Off: Apple Health's route type isn't asked for and no route is
  read (C-213).
- Routes on, figures only on this iPhone: the route is read for the overlay
  and drawn on this device only (09 `route.storedRoute` gives the line;
  nothing is written).
- Routes on, copying: the copy confirmation names where the route goes, in
  the same words (§4.4), and its receipt records it (below).
- Turning routes on asks Apple Health for the route type then, with the
  explainer's route line (§4.5).

**What a consent covers** (C-230, I-101). A copy confirmation is
agreement to copy particular things to particular places. For a workout
tracker that is not fixed: the person can turn a column on, make a private
column public, or turn routes on long after agreeing. So the receipt
records a **copy scope** (`HealthCopyScope`, §9.4), worked out from the
tracker when the person agrees:

- `entry`: the columns whose Health figures would go into the entry: the
  columns that are on, that Apple Health fills (`distance`, `moving`,
  `elevation`, `calories`, and `cadence` on a ride; never `hr` or `hrMax`,
  above), and that aren't A private space. In a private space tracker
  every such column, since the entry is in the space.
- `part`: those columns that are A private space (08
  `fieldPrivacy.privateFieldKeys`), which go to the row's part.
- `route`: `entry` (routes Public), `part` (routes A private space) or
  `off` (routes Off, or a tracker in a space, where 09
  `workout.cleanRoutes` drops routes).

`HealthGate.publish` compares the tracker's scope now with the receipt's.
The scope now is **covered** when every `entry` key was in the receipt's
`entry`, every `part` key was in its `entry` or `part`, and the route went
no further (`off` before `part` before `entry`). Anything else holds the
copy as `.hold(.widened)`: the figures stay in the overlay on this device,
the tracker's section says why (§5.2), and the person agrees again through
the link sheet (§4.4, origin `.scope`). Narrowing (a column turned off or
made private, routes turned off or made private) never asks. A tracker
that isn't a workout tracker has no scope, and its receipt none; a
workout tracker's receipt with none (written before this rule, which
nothing shipped yet has) counts as widened. The scope doesn't depend on
whether the personal space can be written here: where it can't, a private
column or route is saved nowhere (§2.2), which is never wider.

**One reader per sport** (20 §7.6, C-232). Two workout trackers of
one sport would show the same workouts. On this device, the reader of a
sport is 20's `HealthWorkouts.reader` (the earliest `linkedAt`, then URI
order); every other workout tracker of that sport skips its read as
`.skip(.notReader)` and its section says which tracker reads them (§5.2).
The link flows offer a sport's link only while it has no reader (§3.2,
§4.2), so two readers happen only when records from two devices meet.

---

## 3. Entry points

### 3.1 First run (11 §9): offered, never required

A conditional step `health` between `ideas` and `you`, shown only when all
hold: `HKHealthStore.isHealthDataAvailable()`; at least one pick maps to a
first-run Health preset (`steps`, `sleep`, `meditated` for Meditation,
`weight`); and that pick is not already a tracker (replay). The step count
`{i} of {n}` counts it only when shown. Skip keeps 11 §9.4's behaviour.

| Part | Text |
|---|---|
| Title (h1) | `Fill some in from Apple Health?` |
| Lede | `Optional. You can change it any time.` |
| `CheckboxList` (legend `From Apple Health`, hidden), one row per eligible pick, **all off** | `Steps` / `Each day’s steps`; `Sleep` / `Hours asleep each night`; `Meditation` / `Yes on any day with mindful minutes`; `Weight` / `Your latest weight each day` |
| Note, once, while any row is on | `These fill in by themselves, so no check-in asks for them.` |
| Privacy sentence (`PrivacyNote(kind: .device)`, new, §11.5) | `What Apple Health fills in stays on this iPhone.` |
| Foot status | `{2} from Apple Health` / `None from Apple Health` |
| Foot primary | `Next` |

- Next with nothing ticked goes on. Next with ticks: if
  `statusForAuthorizationRequest` says `.shouldRequest` (or `.unknown`), the
  explainer (§4.5, multi-tracker words) then Apple's sheet; then the next
  step, with no outcome screen (the trackers do not exist yet).
- No question of how far back either: each ticked tracker takes the last 12
  months, changed in its settings (26 §1.8).
- No destination question in first run: figures are *Only on this iPhone*.
  Copying is chosen later, per tracker, in its settings.
- Weight (`sensitive: 'weight'` in `firstRunIdeas.js`) still starts Off your
  profile; `bodyMass` is an everyday metric, so its link goes in the record.
  Since web P8.1 it measures mass (`dimension: 'mass'`), so its figures are
  stored in grams at scale 1 and no unit is chosen here (C-212, §3.2).
- First run's Running pick is still a number tracker of distance (now
  `dimension: 'distance'`), not a workout tracker, and stays out of this
  step: it isn't one workout per row, and the workout presets aren't in
  first run (the web's Athlete persona is unchanged).
- Finish (11 §9.4): `seedOnboarding` gives each ticked tracker `health`
  (direction `read`, `publish: false`, `linkedAt` now) and its device entry
  (`syncHere: true`, the receipt of §9.2). The setup step's `joinSentence`
  treats Health-filled picks like `Bluesky posts` (`left`, never asked):
  `{Steps and Sleep} fill in from Apple Health, so they stay on Trackers.`
  / one pick: `{Steps} fills in from Apple Health, so it stays on
  Trackers.`

### 3.2 New tracker (12 §11): *From Apple Health*

- **Step 1** (05's twelve `KINDS`, Books and Films last after A game,
  then the wide *From another app* card, 12 §11) gains a wide, outlined
  card under *From another app*, only where Apple Health is available:
  `From Apple Health` / `Fills in from
  steps, sleep, workouts and more` (icon `ConceptIcon.health`, an SF Symbol,
  §11.5; never the Apple Health icon). `KindID.health`; deep link
  `/trackers/new?kind=health`.
- **Step 2 (Details)**, first: `What it reads` (radio `ChoiceGroup`, legend
  visible) with §2.5's groups and cards. Choosing seeds name, unit,
  substrate and input from `HealthMapping` (§2.5, §11.2); the colour is New
  tracker's own (no list was ever drawn up; I-125). A sensitive
  preset seeds **no name** (the field shows the preset's title as its
  placeholder only, so nothing is stored unless the person types it) and
  adds one note under `Name`: `Its name and how it’s set up are public
  data. Only what Apple Health fills in stays on this iPhone.` (not in a
  space, whose own note covers it). **Every** preset, sensitive or not, has
  nothing chosen under `Who can see it` at step 4, and Create waits for a
  choice (D-35; 12 §11.5). That is who sees the tracker: where its figures go
  is its own question below, Only on this iPhone until changed, and copied
  figures are Off your profile whatever is chosen here (I-44). Then, only for a preset the
  person may save: `Save what you log here to Apple Health` (checkbox, off)
  with the preset's save line. Then the measure (web P8.1, D-24, D-25;
  C-212): for a preset of a dimension (weight: mass; walking and
  running distance: distance; water: volume) a read row `Measures` ·
  `{Weight}` (07 `units.DIMENSIONS[…].label`: `Weight`, `Distance`,
  `Volume`) with the lock `Fixed while it fills in from Apple Health.`,
  then 12's `Unit`, **open**: a select of the dimension's units (`kg`,
  `lb`, `g`, `oz`; `km`, `mi`, `m`, `yd`; `ml`, `L`, `fl oz`) starting on
  the account's system's unit (07 `units.pickedUnit`); a pick other than
  that is stored as the pin `unitOverride` (07 `units.measureFields`),
  display only, never a stored figure, read only by the owner (D-25).
  The stored figure is always the
  base unit at 07's fixed scale, so no unit is chosen at link time and
  `preferredUnits(for:)` is never read for it. A free-text preset
  (caffeine `mg`, steps, minutes, hours) keeps a read row `Unit` ·
  `{steps}` with the same lock. Then the emoji beside `Name`, and `Colour`
  (12 §10.4). **The emoji (web D-36, 00 C-284):** a Health type brings
  none, so the person is asked, as for any new tracker (the primary reads
  `Pick an emoji` and opens the sheet); only a workout type starts with
  one, its sport's. One the person picked stays when the type is changed.
  Blockers: `Pick what it reads to continue`; a sensitive preset left
  unnamed takes 12 §11.4's `Name it to continue`; then `Pick an emoji to
  continue`.
- **A workout preset** (§2.5) seeds the web's `workout-<sport>` template:
  the name, the sport's emoji (🏃 for a run, 🚴 a ride: 05 2.7.5
  `SPORT_EMOJI`), the sport (a read row `Sport` · `{Running}` with the lock
  `Fixed while it fills in from Apple Health.`, I-103), the default
  columns and metrics; the columns are changed in the tracker's settings
  afterwards, as on the web. Its card is disabled while another workout
  tracker reads that sport on this device, with the description `{Long
  runs} already fills in from these.` (C-232); a sport with no
  reader is offered. A workout tracker made the web's way (*A workout*,
  then a sport) fills in from Apple Health through its settings' section
  instead (§3.3, I-102).
- **Step 4 (When, and who sees it)**: `CheckinChoice` is blocked with `It
  fills in from Apple Health, so a check-in doesn’t ask for it.`, except
  for a workout preset: it stays open, and a check-in asks for it as for
  any workout (I-83, C-214; a copied run answers that day's
  card, §7). Then
  `VisibilityChoice` (unchanged). Then **`Where its figures go`** (legend
  visible): the two cards of §2.2 that match the visibility just chosen;
  for a sensitive preset a read row `Where its figures go` · `Only on this
  iPhone` with the lock `Fixed for {state of mind}. The app never sends it
  anywhere.` Then `EngagementChoice`, `FolderChoice`.
- **One page** (`/trackers/new/all`): the same parts, in the same sections.
- **Create** (replaces 12 §11.7 steps 4–6 for this kind), in order:
  1. Copying chosen: the copy confirmation (§4.4); *Keep on this iPhone*
     switches the choice to device and goes on.
  2. `statusForAuthorizationRequest` ≠ `.unnecessary`: the explainer (§4.5),
     then Apple's sheet (§4.6). Then *How far back?*, when Apple Health
     shares anything from before today (26 §1.1), whether or not Apple's
     sheet was needed. Put away on any of these, no tracker is made.
  3. `store.createTracker(…)` with `health` in the record (everyday) or with
     none and a device-local link (sensitive); the device entry and receipt
     (§9.2, with a workout preset's copy scope worked out from the record
     as created: its default columns, no routes), keyed by the URI of the
     record it returns. It returns
     `RepoRecord?`, nil with no account (02 §1.19): then neither is written
     and the flow stops before step 4. Restricted or unavailable (§4.7): the
     tracker is created without a link.
  4. Toast, dismiss, open the tracker's page:
     - `{Steps} is ready. It fills in from Apple Health on this iPhone.`
     - copying: `{Steps} is ready. Its figures from Apple Health are copied in each day.`
     - copying, a workout preset: `{Running} is ready. Each run from Apple Health is copied in.`
     - restricted: `{Steps} is ready to log by hand. Apple Health is restricted on this iPhone.`
     - saving refused (both on): `{Water} is ready. Apple Health didn’t allow saving, so it only fills in from there.`
- Preview rail (12 §11.6): the tile before Create reads `Fills in from
  Apple Health once it’s made`.

### 3.3 A tracker's settings (12 §10): the *Apple Health* section

A new section after *From another app* (`TrackerSettingsSection.health`,
native-only route `…/edit/health`). Every state, its rows and its sentences
are in §5. It writes at once, like *From another app*: linking asks Apple
Health and changes how the tracker is logged, so it cannot wait for the
page's Save (the page's draft follows, as `adoptConnection` does).

A workout tracker (made in New tracker's *A workout*, or from a workout
preset) has the section too, offered while its sport has no reader on
this device (§2.6). Its other settings change what Health copies, so the
page's Save checks them (C-233): after a Save that turns a column on
or routes on, makes a column more visible, or adds a read type (20 §4:
the sport's distance type, active energy, a ride's cadence, heart rate,
the route type), on a tracker this device reads, the link sheet opens on
the saved page with origin `.scope` (§4.1): the copy confirmation when
copying here and the scope is no longer covered, then the explainer and
Apple's sheet when Apple Health would ask, then the outcome. Nothing
opens when neither applies. `Not now` on its copy step leaves copying
waiting (`widened`, §5.2); the Save itself is never undone.

### 3.4 Settings and You (13 §11): the *Apple Health* row

| id | Group | Title | Value | Opens | Shown |
|---|---|---|---|---|---|
| `appleHealth` | Sharing (after `Private spaces`) | `Apple Health` | `Not used`, `{1} tracker`, `{3} trackers`; nothing until the store is ready | `AppRoute.appleHealth` (§6) | Settings: where Apple Health is available, or when any tracker uses it; You: only when a tracker uses it |

The count is every tracker of this account with a link this device knows:
record links (all devices) plus this device's local links.

### 3.5 A challenge's Join sheet (13 §7.9)

The board counts entries in the account, so a tracker whose figures stay on
the device cannot count. That holds where a board reads stored entries: a
public challenge the leaderboard scores (number, time and list,
`sql/025_units.sql`, which also scores only matching dimensions), and any
group challenge (its board reads each member's space records for every
substrate, web `hooks/useGroups.js#useGroupBoard`). A public form, game or
project challenge, workouts included, is on-device self-progress (web
`state/trackerStore.js#challengeSelfProgress`, 02's store
`challengeSelfProgress`) that no board reads, so its
cards stay 13's, with no checkbox and no Health sentence (C-234).
Where a board reads, `HealthJoinConsent.card(…)` (§9.4) decides, for each
compatible tracker card, from its `HealthLinkState`:

| Tracker's state | The card |
|---|---|
| Reads, everyday, active here, figures device-only | Description adds ` Its figures from Apple Health stay on this iPhone, so they count only once you copy them in.` A `Checkbox` inside the card, **off**: label `Copy my {steps} into {Steps}`, description public challenge `Each day’s {steps} from {1 November} becomes public data, like an unlisted link.`; group challenge `Each day’s {steps} from {1 November} goes into the group’s space.` While it is the chosen card and unticked, Join is disabled and the foot's reason (announced) reads `Tick “Copy my {steps}” to count {Steps}, or pick a new tracker.` |
| Reads, everyday, already copying (`copyingHere`) | Unchanged (13's words) |
| Linked on another device, or no Apple Health here | Disabled: `It fills in from Apple Health on another device. Join from there, or pick a new tracker.` |
| Apple Health would ask again here (`needsAccess`) | Disabled: `Apple Health needs to ask this iPhone again. Do that in {Steps}’s settings, or pick a new tracker.` |
| Sensitive preset | Disabled: `Its figures from Apple Health never leave this iPhone, so it can’t count.` |
| Save-only link | Unchanged: its entries are the person's own logs |

- The sheet's one privacy sentence stays 13's (`Joining is public: …` /
  the space version with `notEncrypted`). The checkbox description carries
  the Health consequence, which that sentence cannot show.
- On Join with the box ticked, before `joinChallenge`: the consent of §9.2
  with `origin: .challengeJoin`, `from` = the later of today and the
  challenge's first day (today when it has none), and, when the challenge
  began before today, `copyPast: true` with `pastFrom` = its first day (the
  days from then to yesterday count on the board, as `backfill: true`
  entries, so they earn no XP: the levels view and `leveling.js` skip
  `backfill`); then `updateTracker` with `health.publish = true`,
  `health.publishFrom = from`, and, with `copyPast`, 26's job
  (§9.5 step 7). No Apple Health request happens here: the tracker already
  reads on this device.
- The copy card (a new tracker logged by hand) needs no consent.
- Signed out (D-22), a challenge is a public page drawn read only, with no
  Join (13's signed-out variant; web `hooks/useSignedOut.js`), so neither
  the sheet nor its checkbox is ever shown; behind that, the store refuses
  `joinChallenge` and `updateTracker` with no account (02 §1.19,
  `noAccount`).

### 3.6 Siri, Shortcuts, widgets, Spotlight

No intent, widget, control or extension reads HealthKit (only the app
target has the HealthKit entitlement, 00 §2), and none ever triggers
Apple's sheet: a request needs the person's context (HIG). What they do:

- Mutating intents on a tracker that only fills in from Apple Health are
  refused with the store's words (one linked both ways types through where
  §9.5 step 8 lets it, `HealthGate.takesInput`): `{Steps} logs itself from Apple Health, so
  there’s nothing to log by hand.` (12 §12.2's `refusalFor` sentence, `{name}
  logs itself from {source}, so there’s nothing to log by hand.`, with
  source `Apple Health`; one sentence for the log sheet, intents and Siri).
  A workout tracker is the exception: its Health link doesn't make 05's
  `Connections.logsItself` true (C-214), so a row logged by hand or
  through an intent is written as usual, and the Health run of it pairs
  with it by 20 §7.6's row match.
- An intent logging to a save-linked tracker logs as usual; the save to
  Apple Health follows the store's gated path (§9.5). If this device lacks
  permission, the save waits and the tracker's section shows why. The
  intent says nothing extra.
- Figures from **everyday** Health links appear in `GetTodayProgressIntent`,
  `GetStreakIntent`, the Today widget and the widget snapshot like any
  figure (the owner's device, I-22's reasoning).
- Figures from **sensitive** links never appear in a widget, a control, the
  Live Activity, Spotlight or an intent result: those surfaces read
  `glanceEntriesByTracker` (§11.1), and the intent's dialog for such a
  tracker is `{Cycle} shows its figures only in the app.` (Lock-screen and
  Siri surfaces can be read without unlocking.)
- A workout tracker's rows reach those surfaces as everyday figures, but
  without the heart rate the overlay adds (§2.6): `glanceEntriesByTracker`
  gives the stored rows and the overlay rows less their Health `hr` and
  `hrMax` cells, and an overlay route is never drawn there.

### 3.7 A second device

Apple Health permission is per device; the link (everyday) is in the record;
`syncHere`, receipts and sensitive links are per device (C-66, §9.2).

| This device | What the tracker shows (page and section) | Action |
|---|---|---|
| Has Apple Health, does not sync this tracker | `Apple Health` · `On another device`; device-only: `Its figures from Apple Health show only on that device.`; copying: `Its figures are copied in from another device.`; saving: `What you log here goes into Apple Health from that device.` | `Use Apple Health on this iPhone` → the link sheet (take-over, §4), with *How far back?*: the range and the ticked workouts are each device's own |
| No Apple Health (a Mac running the iPad app) | `Apple Health` · `On an iPhone or iPad`, with the same notes | none |
| The web | read-only display, I-13 follow-up | |

A device that does not sync a tracker runs no Health diff, so it never
deletes `auto` entries (C-8), and never publishes (no receipt). Copied
figures from another device show as ordinary entries; device-only figures
from another device do not exist here. Two devices may both sync (both run
the convergent engine; today's figure can flap while one lags, 20 §7.5,
accepted).

**A second account on this iPhone** (P9.1, D-29; 03 §2.2a). What Apple
Health allows is the app's, not an account's, so every account signed in
here shares it: Apple's sheet doesn't ask again for a type another account
already asked for, and §4.5's explainer and §4.7's outcome read the same
status for each. The rest is per tracker, so per account: the record's
link, and this device's `syncHere`, receipts, `limitedFrom` and sensitive
links (one `health-device.json`, keyed by tracker URI, §9.2). Only the
active account (`tokens.activeDid()`) reads Health into its trackers,
saves what it logs and copies; the observers stay registered for every
account's linked types, and an account that isn't active catches up when
it next is (20 §7.3: the forward window and the workouts window). Each
account consents to copying for its own trackers; the copy confirmation
(§4.4) and the receipt never carry over. The Apple Health screen (§6)
lists the active account's trackers only; *Stop everything* stops only
them, and keeps the observers other accounts here need. A switch keeps
every account's links; signing an account out of this iPhone forgets that
account's (§7's sign-out row).

---

## 4. The link sheet

One sheet, `HealthLinkSheet`, for linking, changing, taking over and
first-run (first run uses only the explainer). Presented with
`.sheet` (phone: `.large` detent; iPad: `.presentationSizing(.form)`), drawn
with `SheetScaffold`. Steps replace one another inside it (no stack), driven
by the pure `HealthLinkFlow` (§9.4).

### 4.1 Overview

```
 Choose ──Cancel──▶ closed (nothing written)
   │ Next (blocker? stay)
   ▼
 any removal? ──yes──▶ Stop (keep or delete, counts) ──Keep using it──▶ Choose
   │ no                     │ Stop
   ▼                        ▼
 adding copying? ──yes──▶ Copy ──Keep on this iPhone──▶ (choice.destination = device)
   │ no                     │ Copy them
   ▼                        ▼
 Apple Health would ask (read or save type new, .shouldRequest/.unknown)?
   │ no ─────────────────────────────────────────────▶ apply ─▶ Outcome (or close + toast for removals only)
   │ yes
   ▼
 Explainer ── Continue (the only button) ──▶ Apple's sheet ──▶ apply ──▶ Outcome ── Done ──▶ closed
```

**How far back?** stands before `apply` on both ways to it, after Apple's sheet or
after Next where Apple has nothing to ask: when reading is newly on, or on for
another type, and Apple Health shares something from before the start (26 §1.1).
*Cancel* there writes nothing, as on every step. The section opens the sheet on this
step alone, and then `apply` toasts `Saved.` with no outcome (26 §1.4).

`apply` writes in one go (§9.5): the record patch, the device entry and
receipt, the range or the ticks, the queued-op purge and deletes for anything
stopped, then starts or stops the sync and 26's job for that tracker.

Origin `.scope` (a workout tracker's settings Save, §3.3, or the section's
`Review what’s copied`, §5.2) has no Choose and no Stop: it starts at the
copy confirmation when copying here and the scope is no longer covered
(§2.6), else at the explainer when Apple Health would ask for a type the
Save added, and closes with no outcome when neither applies. Its copy step
has a way out (`Not now`), since nothing new is asked of Apple Health
there.

### 4.2 Choose

Title `Apple Health for {Water}` (`for this tracker` when nameless); take-over
`Use Apple Health on this iPhone`. No description. Body, top to bottom:

1. **What it uses**: only when the tracker maps to more than one preset
   (`HealthPresets.candidates(for:)`): a radio `ChoiceGroup` (legend `What it
   uses`) of §2.5's cards. Fixed once copied entries exist: a read row `What
   it uses` · `{Water}` with the lock `Fixed once figures are copied in.`
2. **Fill it in from Apple Health** (checkbox): description
   - saving off: `Each day’s {water} comes from Apple Health, from every app
     and device that adds it, and you stop logging it by hand.`
   - saving on: `Each day’s {water} comes from Apple Health, from every app
     and device that adds it.`
   - event presets: `Each {workout} in Apple Health shows here, from every
     app and device that adds it.`
   - workout trackers: `Each {run} in Apple Health shows here, from every
     app and device that adds it. You can still log {runs} by hand, and a
     {run} already here isn’t added twice.` (20 §7.6's row match), then,
     while `hr` or `hrMax` is on, ` Heart rate from Apple Health stays on
     this iPhone.` A sport that already has a reader on this device: the
     checkbox is disabled, with the lock `{Long runs} already fills in
     from your {runs} in Apple Health on this iPhone.` (C-232).
   - with hand-logged entries, appended (not for workout trackers): ` Days
     you logged by hand keep their entries.`
3. **Save what you log here to Apple Health** (checkbox) with the preset's
   save line. Read-only presets (steps, sleep, …, and workout trackers):
   absent. Sensitive: a read
   row `Saves to Apple Health` · `Off` with the lock `Not for {state of
   mind}. Log it in Apple Health, and it shows here.`
4. **Where its figures go** (only while 2 is on): the two cards of §2.2;
   sensitive: the read row and lock of §3.2.
5. **The both-note**, once, only when 2 and 3 are on:
   - number, device: `What you log here goes into Apple Health. The day
     shows Apple Health’s total, on this iPhone only, so none of it goes into
     your account.`
   - number, copied: `What you log here goes into Apple Health. The day
     shows Apple Health’s total, and that total is copied into the tracker.`
   - event, device: `What you time here is saved in the tracker and in Apple
     Health. Sessions other apps add show on this iPhone only.`
   - event, copied: `What you time here is saved in the tracker and in Apple
     Health. Sessions other apps add are copied in too.`
6. Take-over only: the record's choices as read rows (`Fills in from Apple
   Health` · `{Water}`, `Saves to Apple Health` · `On`, `Its figures` ·
   `Copied in since {12 Oct}`) instead of 1–4; change them afterwards with
   *Change it*.

Foot: `Cancel` (secondary) / `Next` (primary). Blockers (announced, focus
moves to the first checkbox): `Choose at least one to continue` (2 and 3
off: that is *Stop using Apple Health*, offered in the section);
`Nothing has changed` (Next with the original choice, settings origin).

### 4.3 Stop confirmations (anything turned off)

One `ConfirmSheet`-style step built from the parts that apply (13 §1.4
shape); `.warning` haptic on appear.

| Turned off | Title | Message |
|---|---|---|
| Reading and saving (all) | `Stop using Apple Health for {Water}?` | `It stops filling in from Apple Health and stops saving to it. You log it by hand from now on.` |
| Reading | `Stop filling in {Water} from Apple Health?` | `You log it by hand from now on.` |
| Saving | `Stop saving {Water} to Apple Health?` | `What you log from now on stays in the tracker only.` |
| Copying (to device) | `Keep {water} on this iPhone from now on?` | `New figures stop being copied into {Water}. They show on this iPhone only.` |

Appended to the message when the tracker read device-only figures and stops
reading: ` The figures it showed from Apple Health leave the tracker, since
they were never in your account. Apple Health keeps them.`

Body, each only when it applies:

- **Copied entries** (any stored `auto` entries of this tracker, counted
  from the store): radio `ChoiceGroup`, legend `The {214} entries it
  copied`: `Keep them` / `They stay in your account as they are.` (chosen by
  default); `Delete them` / `They leave your account. Apps that already read
  them may keep a copy.` A workout tracker counts and deletes only the rows
  this device copied (20 §7.6's `ledger.copied`, by rkey; a row's part goes
  with it, 02 `deleteRow`), counted with 09 `workout.countWords`: legend
  `The {12 runs} this iPhone copied`; when the tracker also holds `auto`
  rows this device didn't copy (a file import, another device's copies),
  `Delete them`'s description adds ` {3 runs} from files or another device
  stay.` A copied row edited by hand since (a note, a title, photos) is
  deleted with the rest; `Keep them` is the default.
- **Samples saved to Apple Health** (stopping saving or stopping all, count
  from a query on the tracker key, 20 §6.7): checkbox, **off**, `Also remove
  the {58} entries this app saved to Apple Health` / `Left off, they stay in
  Apple Health.` (as built one entry reads `Left off, it stays in Apple
  Health.`, `change it`, `remove it`). When saving is no longer allowed: disabled, description
  `Apple Health no longer lets this app change them. You can remove them in
  Apple Health.` (Apple: "If the user revokes sharing permission for an
  object type, you can no longer delete those objects.") When the count
  can't be read: `Also remove the entries this app saved to Apple Health`.

Foot: `Keep using it` (secondary) / the primary: `Stop` (all), `Stop filling
in`, `Stop saving`, `Stop copying`. After a stop that is not part of a larger
change, the sheet closes with a toast (§5.3).

### 4.4 Copy confirmation (before the first copy, per device)

Shown when copying is newly chosen, and on take-over when the tracker
already copies but this device holds no receipt, or one older than the
record's `publishFrom` (copying was turned off and on again since, §9.4).

| Part | Public repo | In a space |
|---|---|---|
| Title | `Copy your {water} into {Water}?` | same |
| Message | `From today, each day’s {water} from Apple Health becomes an entry in {Water}. Entries are public data: any app can read them, though they stay off your profile and the feed.` | `From today, each day’s {water} from Apple Health becomes an entry in {Water}, in your private space.` / `…, in the {Runners} group’s space.` |
| Privacy note | (the message is the sentence) | `PrivacyNote(kind: .space(notEncrypted: SpaceCopy.notEncrypted))`: `Only you can ask for it.` / `Only the group’s members can ask for it.`, then the not-encrypted sentence |
| Metrics line (only when the tracker carries a metric others see, 08 `fieldPrivacy.metricShownToOthers`) | after the message: `Anyone who opens {Water} sees the metrics worked out from them.` (§2.2, I-104) | none (a space's tracker page is for its members) |
| Take-over message | `{Water}’s figures are copied into your account from another device. From now on this iPhone copies them too.` + the public sentence | the same with the space sentence |
| Body (only when this device shows earlier days) | checkbox, **off**: `Also copy the {214} days already here` / `From {12 Mar}. Left off, copying starts today. They’re copied while the app is open.` (one: `It’s copied`; the date has its year when that isn't this one; ticked: the consent's `copyPast: true`, `pastFrom` = that first day) | same |
| Foot | `Keep on this iPhone` (secondary) / `Copy them` (primary) | same |

Event presets read `each {workout}` for `each day’s {water}` and `{n}
sessions` for `{n} days`. The days counted are overlay days before today on
or after `limitedFrom`; a limited window never fills the gap with zeros. No
XP, level, badge or challenge is mentioned here (5.1.1(iv): no incentive to
consent).

**A workout tracker** (§2.2's table, §2.6). The same step, in its sport's
words (09 `workout.SPORTS`: `run`/`runs`), with lines saying what goes
where. Every line is worked out from the copy scope the receipt will
record (`HealthCopyScope.of`, §9.4), so the words and the receipt can't
disagree. Column names are 09 `workout.WORKOUT_FIELDS`' labels in lower
case (`distance`, `moving time`, `elevation gain`, `cadence`,
`calories`), joined `a, b and c`.

| Part | Public repo | In a space |
|---|---|---|
| Title | `Copy your {runs} into {Running}?` | same |
| Message | `From today, each {run} from Apple Health becomes an entry in {Running}. Entries are public data: any app can read them, though they stay off your profile and the feed.` | `From today, each {run} from Apple Health becomes an entry in {Running}, in your private space.` / `…, in the {Runners} group’s space.` |
| Entry line (scope `entry` not empty) | `The entry holds its {distance, moving time and elevation gain}.` | same |
| Part line (scope `part` not empty, the personal space not ruled out here) | `Your private space holds its {calories}.` | none |
| Part line, the personal space not available here (02 `routeWriteState`'s `unavailable` rule) | `Private spaces aren’t available here, so the app doesn’t copy its {calories}.` | none |
| Heart-rate line (`hr` or `hrMax` on) | `Heart rate from Apple Health stays on this iPhone.` | same |
| Route line, routes Public | `The entry also holds its route.` then the web's `routePublicWords(system)`: `Routes are public for good once saved. The first and last 500 m are cut off before saving.` (imperial: `…The first and last 0.3 mi are cut off before saving.`) | none (no routes in a space) |
| Route line, routes A private space | `Your private space holds its route.` | none |
| Route line, A private space not available here | the web's `ROUTES_UNAVAILABLE_NOTE`: `Private spaces aren’t available here, so no route is saved on this device.` | none |
| Metrics line | as above, `Anyone who opens {Running} sees the metrics worked out from them.` | none |
| Privacy note | the message's public sentence; then, when a part or route line names your private space, `PrivacyNote(kind: .space(…))`: `Only you can ask for it.` and `SpaceCopy.notEncrypted` | as the main table |
| Take-over message | `{Running}’s {runs} are copied into your account from another device. From now on this iPhone copies them too.` + the lines above | the same with the space sentence |
| Body (only when this device shows earlier rows) | checkbox, **off**: `Also copy the {5 runs} already here` / `From {12 Mar}. Left off, copying starts today. They’re copied while the app is open.` | same |
| Foot | `Keep on this iPhone` / `Copy them` | same |

Counts use 09 `workout.countWords` (`{5 runs}`, `{1 ride}`). The earlier
rows are the overlay's: a workout tracker shows workouts from the day it
was linked on this device (20 §7.6 plan step 3) and the earlier ones that
were ticked, so the box agrees to those since that day (`pastFrom`) and to
the earlier ones shown, by key (`picked`, 26 §4).

**Origin `.scope`** (§3.3, §4.1): title `Copy more of each {run} into
{Running}?`; message `{Running} now keeps more of each {run}. {Runs} from
Apple Health that aren’t copied yet are copied this way.` (public repo: then
the public sentence); then the lines above, worked out from the scope as it
is now; no body. Foot: `Not now` (secondary; copying keeps waiting on this
device, §5.2) / `Copy them` (primary), which writes a new receipt with the
current scope and the same `from`, `copyPast`, `pastFrom`, `picked`,
`pastDone`, `pastDeleted` and `pastCopiedAt` (§9.2). A row already copied
keeps what it has, where it is (02 `importWorkouts` never moves a stored
route or value).

### 4.5 The explainer (before Apple's sheet)

Shown only when Apple Health would ask (`statusForAuthorizationRequest`
returns `.shouldRequest` or `.unknown`, or throws). HIG, *Pre-alert screens*:
"Include only one button and make it clear that it opens the system alert …
Use a term like Continue or Next … don't provide a way for people to leave
the screen or window without viewing the system alert". So: no close button
(`showClose: false`), `.interactiveDismissDisabled(true)`, no Back, no
Cancel; Apple's sheet carries *Don't Allow*. It shows no switches and no
list of types to toggle (HIG: no screen that replicates the permission
screen).

Title `Apple Health asks next`. Lines, in order, each only when it applies:

| Line | Text |
|---|---|
| Read | `It asks whether this app may read your {water}. The app reads it only to fill in {Water}.` First run, several: `It asks whether this app may read your {steps, sleep and weight}. The app reads them only to fill in those trackers.` |
| Save | read too: `It also asks whether the app may save what you log in {Water}.`; save only: `It asks whether this app may save what you log in {Water}.` |
| Workout read (a workout tracker; in place of Read) | `It asks whether this app may read your {runs}. The app reads them only to fill in {Running}.` (the request names the workout type and each type a turned-on column needs, 20 §4) |
| Columns (origin `.scope`, a turned-on column's type is new) | `It asks whether this app may read the {calories and cadence} of your {runs}.` |
| Heart rate (a workout tracker asking for the heart rate type) | `It also asks whether the app may read your heart rate during workouts. That stays on this iPhone.` (`It asks whether this app may…` when no line above it asks) |
| Route (a workout tracker asking for the route type, routes on) | `It also asks whether the app may read your workout routes. The app keeps only a simplified line, never the full track.` (`It asks whether this app may…` when no line above it asks) |
| History **[27]** (read) | `It may then ask how much history to share. The tracker fills in only as far back as you allow.` |
| Where (the screen's privacy sentence; read) | device: `What the app reads stays on this iPhone.`; copied, public: `Each day’s {water} is copied into {Water} as public data.`; copied, space: `Each day’s {water} is copied into {Water}, in its private space.` followed by `SpaceCopy.notEncrypted`. A workout tracker: `Each {run} is copied into {Running} as public data.` / `…, in its private space.`, and when its copy scope sends a column or the route to the personal space, ` Some of it goes to your private space.` followed by `SpaceCopy.notEncrypted` (origin `.scope` keeps the same line) |
| Later | `You can change what the app does in the tracker’s settings, and what Apple Health allows in Settings › Privacy & Security › Health.` (first run: `in each tracker’s settings`) |

Foot: `Continue` (primary, full; accessibility hint `Opens Apple Health’s
request`). VoiceOver focus starts on the title.

### 4.6 Apple's sheet

- Presented by the explainer's `Continue` through
  `.healthDataAccessRequest(store:shareTypes:readTypes:trigger:completion:)`
  (iOS 17; "only available if you import both SwiftUI and HealthKitUI"),
  attached to the explainer view so it presents from that scene (iPad
  multi-window). `readTypes` = the read presets' `readTypes`; `shareTypes` =
  the save presets' `shareTypes` (20 §4). Only the types this change adds.
- The completion runs "on a background queue": hop with `Task { @MainActor
  in … }` (20 §3). `.success(true)` means the request **completed**, not that
  anything was granted.
- Then, still before showing the outcome: `authorizationStatus(for:)` of
  each share type (save result), and `earliestAuthorizedSampleDate(for:)`
  **[27]** of the read types (a date only for a limited window: "Your app
  can't distinguish between denied and full access").
- Results map to `HealthSystemResult`: completed (save status, limited
  date); `HKError.errorHealthDataRestricted` → restricted;
  `.errorHealthDataUnavailable` → unavailable; anything else → failed.
- Medications (per-object authorization, the
  `healthDataAccessRequest(store:objectType:predicate:trigger:completion:)`
  variant) are not in v1's presets; adding them needs their own explainer
  lines here.

### 4.7 Outcome

Title `{Water} uses Apple Health` (take-over: `{Water} uses Apple Health on
this iPhone`). Haptic `.success`, VoiceOver focus on the title and an
announcement of it. Rows and notes, each only when it applies:

| Case | Shown |
|---|---|
| Reads, once Apple Health has given a figure (as built: never the tracker's own hand-logged days) | `Today` · `{1,250 ml}` (07 `units.formatStoredMeasure` in the viewer's units: imperial `{42.3 fl oz}`); `Last 7 days` `MiniBars` (labelled as 12 §10.9's preview; the days before the tracker's range have no bar and no word, 26 §1.5). A workout tracker: `Latest {run}` · its row's figure (09 `workout.rowFigure`, `{10.2 km · 52:10 · 5:07 /km}`), no bars |
| Reads, nothing yet (refused, or genuinely empty: indistinguishable) | note: `Nothing from Apple Health yet. If you expected some, check that this app may read {water} in Settings › Privacy & Security › Health.` Never after *How far back?*, whose first day proves that Apple Health shares. A workout tracker (it shows workouts from today, 20 §7.6, or the past ones ticked): `No {runs} from Apple Health yet. If one from today is missing, check that this app may read workouts in Settings › Privacy & Security › Health.` |
| Reads, limited window **[27]** | note: `Apple Health shares your {water} from {21 Sep}, so earlier days stay blank. To share more, change it in Settings › Privacy & Security › Health.` (a limited window means read was granted, so the nothing-yet note never shows with it); not after *How far back?*, which says it itself |
| Saving allowed | row `Saves to Apple Health` · `On` |
| Saving refused | row `Saves to Apple Health` · `Not allowed`, note `Apple Health doesn’t allow saving {water}. To allow it, go to Settings › Privacy & Security › Health.` + save only: ` What you log stays in the tracker.`; both: ` It only fills in from there for now.` |
| Copying | row `Its figures` · `Copied in from today` (a workout tracker: `Its {runs}` · `Copied in from today`); with the step's box ticked, `Copied in from {3 Feb 2019}` (`Copied in from today, and {214 earlier runs}`) |
| Restricted | title `Apple Health isn’t available`, message `Apple Health is restricted on this iPhone, so {Water} can’t use it.` Nothing is written |
| Unavailable | title `Apple Health isn’t available`, message `This iPhone can’t use Apple Health.` Nothing is written |
| Failed | title `Apple Health didn’t answer`, message `Nothing changed. Try again.`, plus `Try again` (secondary; re-triggers the request without the explainer, which was already shown) |

Foot: `Done` (primary, full). A change that asked nothing (only removals or
only copying) skips the outcome and toasts `Saved.` or the stop toast.

---

## 5. A tracker's Apple Health section

### 5.1 Placement

- After *From another app* in the whole page; alone at
  `trackerSettings(uri:, section: .health)` titled `Apple Health`, kicker the
  tracker's name, back `Settings` (12 §10.1).
- Shown when the tracker has a link this device knows, or when Apple Health
  is available here and `HealthPresets.candidates(for:)` is non-empty. A
  project, game or journal with no mapping shows no section.
- A connected tracker has no candidates and no section: 20 §10's
  `health` link never sits beside a `connection`, so
  `candidates(for:)` is empty for a tracker made From another app and
  for Books and Films (P10, D-31; 14), whose connection is fixed at
  create. Books' and Films' settings draw 14's `LibrarySectionView` in
  *From another app*'s place (the web's `TrackerSettings.jsx`:
  `libraryOf(tracker) && <LibrarySection …/>`), so neither offers Apple
  Health.
- Also affected elsewhere on the page: *How it's logged* reads `Filled in
  from Apple Health` with the lock `To log it by hand, stop it filling in
  from Apple Health.`; a free-text unit and its precision lock `Fixed while
  it fills in from Apple Health.`; a measured tracker's `Measures` takes
  the same lock, while its `Unit` pin stays open (display only, D-25,
  C-212).
- A workout tracker keeps *How it's logged* open (it stays loggable by
  hand, C-214) and its columns and routes editable (a Save that
  widens what Health copies opens the link sheet, §3.3); only `Sport` in
  Details locks, `Fixed while it fills in from Apple Health.`
  (I-103), since a new sport would read other workouts and could
  meet another tracker's reader.

### 5.2 Every state (from `HealthGate.state`, §9.4)

| State | Rows (`ListRow` read rows) | Notes | Actions (secondary sm) |
|---|---|---|---|
| Not linked, can link | `Apple Health` · `Not used` | | `Use Apple Health` → the sheet |
| Not linked, unit cannot map (a free-text unit such as water in glasses or coffee in cups: caffeine is mg; a tracker that measures volume maps) | `Apple Health` · `Not used` | `Apple Health counts {water} in ml or fl oz, not {glasses}. A new tracker from Apple Health can use it.` | `New tracker from Apple Health` → New tracker, `kind: .health` |
| Active here | `Fills in from Apple Health` · `{Water}` / `Off`; `Saves to Apple Health` · `On` / `Off` / `Not allowed`; reading: `Its figures` · `Only on this iPhone` / `Copied in since {12 Oct}`, with the older copies once there are any (`Copied in from {3 Feb 2019}`, `Copied in since {12 Oct}, and {47 earlier runs}`); reading: `History` · `From {27 Dec 2025}` / `Everything it shares`, a workout tracker `From {5 Dec}, and {214 earlier runs}` (26 §1.4) | sensitive locks as §4.2; `Not allowed`: `Apple Health doesn’t allow saving {water}. To allow it, go to Settings › Privacy & Security › Health.`; limited, where the range begins before it: `Earlier days stay blank. To share more, go to Settings › Privacy & Security › Health.`; nothing yet: the §4.7 note; while some of the past is still to come, what is left of it (26 §1.4); copied, public: `PrivacyNote(kind: .offProfile)` `Copied figures are public data, like an unlisted link.`; copied, space: `PrivacyNote(kind: .space(notEncrypted:))` `Only members can ask for them.` + `notEncrypted` | `Change it` → the sheet with the current choice; `Change how far back` (a workout tracker: `Choose earlier {runs}`) → the sheet on that step; while earlier ones are still to copy, `Stop copying earlier {days}`; `Stop using Apple Health` → §4.3 |
| Active here, copying held (the record copies, this device has no receipt or an older one) | as active, `Its figures` · `Copied in from another device` | `On this iPhone they show here only.` | `Copy from this iPhone too` → §4.4 (take-over words); `Change it`; `Stop using Apple Health` |
| Active here, copying waits for a new agreement (`widened`, §2.6) | as active, `Its {runs}` · `Waiting on this iPhone` | `{Running} now keeps more of each {run} than when you agreed, so new {runs} show on this iPhone only until you agree again.` | `Review what’s copied` → §4.4 (origin `.scope`); `Change it`; `Stop using Apple Health` |
| Not read here (`.notRead`, as built: this version of the app has no way to read what the link names) | `Apple Health` · `Not read here` | `This version of the app can’t fill it in from Apple Health.` | `Stop using Apple Health` |
| Another tracker reads this sport here (`notReader`, §2.6) | `Apple Health` · `Read by {Long runs}` | `Your {runs} from Apple Health fill in {Long runs} on this iPhone, so they don’t fill in here.` | `Stop using Apple Health` |
| Needs access here (reinstall, a new type, Apple Health would ask) | `Apple Health` · `Needs to ask again` | `Apple Health needs to ask this iPhone again before {Water} can fill in here.` | `Use Apple Health again` → explainer → sheet → outcome |
| Linked elsewhere | §3.7 | §3.7 | `Use Apple Health on this iPhone` |
| No Apple Health here | §3.7 | §3.7 | none |
| Archived | `Apple Health` · `Paused while archived` | | none (Unarchive resumes it; the forward reconcile catches up its 7-day window, 20 §7.3, and 26's job goes on with the past while the app is open) |

### 5.3 Stopping, and its toasts

Through §4.3. After apply:

| Done | Toast |
|---|---|
| Stop all | `{Water} no longer uses Apple Health.` |
| Stop filling in | `{Water} no longer fills in from Apple Health.` |
| Stop saving | `{Water} no longer saves to Apple Health.` |
| Stop copying | `Its figures stay on this iPhone from now on.` |
| Stop copying earlier {days} (at once, with no sheet; the range stays) | `Earlier {days} are no longer copied in. Those already copied stay.` (26 §1.4) |
| + deleted copied entries | ` Deleted {214} entries.` appended (a workout tracker: ` Deleted {12 runs}.`, 09 `workout.countWords`) |
| + removed samples | ` Removed {58} from Apple Health.` appended |
| Removing samples failed | separate error toast `Couldn’t remove what it saved to Apple Health. You can remove it in Apple Health.` |

Stopping never changes Apple Health's permission. The section's notes do
not repeat that; the review screen says it once (§6).

---

## 6. The Apple Health screen (review and revoke)

`AppRoute.appleHealth` (native-only), pushed from the Settings or You row.
Phone: a sub-page titled `Apple Health`; iPad: a 680 pt column, each
section a surface panel (13 §16.3's pattern). Owner of `HealthReview`
(§9.4). With several accounts here (P9.1) it reads the active account's
trackers only (`rows(trackers:…)` takes the store's): another account's
device entries never show, and the empty state and the row's count are
this account's (§3.7).

| Part | Content |
|---|---|
| Title (h1) | `Apple Health` |
| Empty (no link anywhere) | `EmptyState(icon: .health, title: "No tracker uses Apple Health", message: "A tracker can fill in from steps, sleep, workouts and more, or save what you log.")` + `New tracker from Apple Health` (secondary sm) |
| `On this iPhone` (h2) | one `ListRow` per tracker this device syncs, sorted by name (`jsLocaleCompare`): `RowIcon` in the tracker's label with its glyph, title the name, subtitle `HealthWords.reviewLine` (below), chevron → the tracker's Apple Health section. Swipe action `Stop` and accessibility action `Stop using Apple Health` → §4.3 |
| `On other devices` (h2) | trackers whose record has a link this device does not sync; subtitle with `that device` for `this iPhone`; trailing `Use here` (secondary sm, label `Use Apple Health for {Steps} on this iPhone`) → take-over |
| `What Apple Health allows` (h2) | `Apple Health decides what this app may read and save. Stopping a tracker here doesn’t change that; only you can, in Settings › Privacy & Security › Health, or in Apple Health: tap Summary, then your picture or initials, then Apps.` |
| `How this app uses Apple Health` (`ConceptDisclosure`, closed) | the seven facts below |
| `Stop everything` (secondary sm, last; only with a link) | → the stop-all confirm below |

`HealthWords.reviewLine` joins parts with ` · `: the read part `Reads
{steps}` (`Reads {state of mind}`), the save part `saves what you log`
(after a read part, joined with `, `: `Reads water, saves what you log`;
alone `Saves what you log`), the figures part `Only on this iPhone` /
`Copied into the tracker` / `Copied in from another device`, and a status
when one applies: `Needs to ask again`, `Saving not allowed`, `Paused while
archived`, `Copying waits` (`widened`, §2.6), `Read by {Long runs}`
(`notReader`). A workout tracker's read part names its plural: `Reads
runs`.

The disclosure's facts (Apple: "You must clearly disclose to the user how
you and your app will use their HealthKit data"; kept behind a disclosure so
the screen itself stays to what changes what you do):

1. `It reads only the types you link to a tracker, and only to fill that tracker in.`
2. `What it reads stays on this iPhone unless you copy a tracker’s figures in. Copied figures are public data, or are kept in a private space where the tracker, a column or its routes say so.` + `SpaceCopy.notEncrypted` (where spaces are supported; without spaces the sentence ends at `public data.`)
3. `Reproductive health, state of mind, heart and blood pressure readings (heart rate during workouts too) and alcohol never leave this iPhone.`
4. `It saves to Apple Health only what you log, never a figure it worked out.`
5. `It never uses Apple Health data for ads or marketing, never sells it, and shares it only as you choose here.`
6. `It keeps nothing from Apple Health in iCloud.`
7. `It reads a workout’s route only when you turn routes on for that tracker, and keeps only a simplified line, never the full track. A public route is public for good once saved.`

**Stop everything** (`ConfirmSheet`, `.warning` on appear):

| Part | Text |
|---|---|
| Title | `Stop using Apple Health?` |
| Message | `All {3} trackers stop using Apple Health. Those that filled in from it are logged by hand from now on. What Apple Health allows this app stays as it is until you change it in Settings › Privacy & Security › Health.` (Apple: the app "appears in the Health app's Sources tab, even if the person didn't allow permission", so the app never says Apple Health will stop listing it) |
| Body | the copied-entries radio (`The {214} entries copied into {2} trackers`), the samples checkbox (§4.3), and the line `Anything linked only on another device stays linked there.` |
| Foot | `Keep using it` / `Stop everything` (not `Keep them`, which is the radio's first choice in the body) |
| After | every link of this account removed (record patches, and every device entry and overlay row of the account, whether its tracker is loaded or not) and this account's overlay deleted; observers rebuilt from what other accounts on this device still link: none → observers stopped, `disableAllBackgroundDelivery()` (async throws), anchors and hashes deleted; else `disableBackgroundDelivery(for:)` for each type no one links any more (as sign-out, §7); toast `None of your trackers use Apple Health now.` (I-108: it stops only this account's, so `Nothing uses Apple Health now.` would be false while another account here still links) |

---

## 7. Every other surface a Health figure touches

The rule: device-only figures appear only on this device's own screens, and
every path that could carry a figure off the device asks `HealthGate`
(§9.4) first.

| Surface | Behaviour and words |
|---|---|
| Tracker page about rows (12 §7.3.2) | `Counts` · `Apple Health · {Steps}`; a new row `Its figures` · `On this iPhone only` / `Copied in` / `On another device` (opens the section) |
| Tracker page, reading with no figures yet | the §4.7 nothing-yet note under the head, until the first figure arrives |
| Month grid and streaks with a limited window **[27]** | days before `limitedFrom` draw as days before the tracker existed (no mark, never a miss); `HealthOverlay.knownFrom` (§11.1) |
| Check-ins (I-16) | a tracker that fills in is never asked (`logsItself`); a save-only tracker is asked as usual. 11 §14's proposed `From Health: {71.4 kg}` pick is **dropped**: picking it would publish a Health figure as a hand entry without consent. A workout tracker is still asked (I-83, C-214): only a copied, stored row answers that day's card (web `checkinFlow.js#importedRowsOn`: `auto`, not `backfill`), never a device-only one, since the occurrence is a public record and would publish the workout's start; the summary then draws its route as the owner's |
| Log sheet, intents | the `logsItself` refusal (§3.6); a workout tracker logs by hand as usual. A row's edit (the log sheet, History) starts from the stored row, so the heart rate the overlay adds is never filled in: the edit's heart-rate inputs carry the note `Heart rate from Apple Health stays on this iPhone, so it isn’t filled in here.` when the view shows one (C-231) |
| Sharing, *Posting to Bluesky* (12 §10.8) | device-only: `Its figures come from Apple Health and stay on this iPhone, so nothing posts to Bluesky.`; copying: 12 §10.8's connected sentence with Apple Health as its source, `It logs itself from Apple Health, so there is nothing to post to Bluesky as you log.` (copied entries are `auto`, which never auto-share). A workout tracker keeps 12's words (it is logged by hand too); its copied rows are `auto` and never auto-share. A check-in summary the person shares may carry a copied run's public columns and, with routes Public, its stored route on the share card (web `og.js#ogRouteParam`): the person's own post, never automatic, and never the heart rate or a device-only row |
| Composer, board and chart *Share* (06 `ShareCompose`, 12 §5) | refused for a device-only Health tracker: the share action is not offered (no new copy); a post never carries a figure `HealthGate.mayLeaveDevice` refuses |
| Export (12 §10.10) | appended to the export note for a device-only tracker: `Its figures from Apple Health stay on this iPhone, so they aren’t in the file.` (replaces `Nothing logged yet, so nothing to export.` when it has no stored entries). *Your data* reads stored entries only (and the parts, web `exportData.js`' `entryParts`). A workout tracker's file has its stored rows, never the overlay's rows, heart rate or routes |
| Delete (12 §10.10) | the delete sheet's body gains the §4.3 samples checkbox (off) when this app saved any; deleting also removes the tracker's device entry and overlay, and rebuilds the observers |
| Duplicate, *Track this too*, challenge templates, Discover saves, area templates | the copy never carries `health` or a local link (challenge templates already can't: `TEMPLATE_KEYS` in `src/utils/challenge.js` is a whitelist without `health`; an area template's trackers, web `constants/areaTemplates.js` through `seedArea`, are built from presets and carry none); toast after duplicating a linked tracker `Made {Steps copy}. The copy doesn’t use Apple Health.` Duplicate keeps a workout's routes setting (web `copyTracker`), and the copy reads nothing until it is linked |
| Widgets, controls, Live Activity, Spotlight, intents | §3.6 |
| Route drawings (12's page, History, the board tile, the check-in summary) | a route the overlay read is drawn on this device only, as the owner's (09 `route.storedRoute`'s line, never the track); a stored route as the web draws it. A visitor never sees a route on the tracker page (web `RemoteTracker.jsx` draws none) |
| Leveling | overlay entries never score (leveling reads stored entries); copied `auto` entries score like connection entries (parity; I-43): a workout tracker's copied rows score `XP.autoEntry` per active day and nothing when `backfill` (web `leveling.js`, spec §10.31). Never mentioned at consent |
| Feed and profiles | copied entries are written Off your profile (§2.2), so they never reach a feed or a public profile, the Friends cards or Activity (a copied Public route included: those surfaces read only `visibility = 'public'` entries, web `feedService.js`, before `fieldPrivacy.js#broadcastRoute` picks a route). A visitor's view of the tracker, signed in or signed out (D-22), draws the record's setup (`What it tracks`, `Goal`, `Who can see it`, `Whose it is`) and, since web P8.2, the tiles of its metrics, worked out from **all** its stored entries, copied ones included (web `screens/tracker/RemoteTracker.jsx` over `hooks/useRemoteEntries.js`, which `Tracker.jsx#PublicTracker` renders for both addresses; private columns left out by `fieldPrivacy.viewerRows`). It never lists the entries and draws no route. The copy confirmation says so (§4.4, I-104) |
| Sign-out (13 §12.10) | warning line when this device has links for the account signing out (`HealthDeviceState.hasLinks(did:)`, §9.4): `This iPhone stops reading Apple Health for this account and forgets which trackers use it here.`, after the device line and before `You’ll carry on as {@handle}.`, which stays last (P9.1, C-236). At `leaving(did, .signedOut)`, Health's row of 02's account-change hub (02 §3.10, C-129; 20's C-216): this account's device entries and overlay rows removed (`removeAll(did:)`) and its workout ledger entries, the observers re-registered for the types other accounts here still link (none: stopped, background delivery off), anchors and hashes deleted only when no account here has a link; a sign-out that carries on leaves the next account's links as they are. A switch (`.switched`) removes nothing. Signing out of another account from Accounts (11 §11.3), or forgetting a signed-out one, runs the same clean-up through `.forgotten`, with no line: the web's one press there forgets that account's check-in times unasked (I-107) |
| Logs | `LogSink`/`os.Logger` never record a figure, a metric with a date, or a sample's source; counts and states only |
| Foundation Models | the on-device features of 22 read `effectiveEntriesByTracker`, so they may see device-only figures; never Private Cloud Compute (I-19); generated text that could quote a device-only figure (a reflection, a chart reading, alt text) is never written to a record (I-20's device-only default) |

---

## 8. Accessibility, haptics, themes, iPhone and iPad

**VoiceOver order** (focus starts at the first item):

| Screen | Order |
|---|---|
| Choose | title → *What it uses* group (legend, cards) → *Fill it in* checkbox → *Save* checkbox or its locked row and lock note → *Where its figures go* group → the both-note → `Cancel`, `Next`. A blocked Next announces the blocker and focuses the first checkbox |
| Stop | title → message → the entries radio group → the samples checkbox → `Keep using it` → the primary |
| Copy | title → message → (a workout tracker: the entry, part, heart-rate, route and metrics lines in §4.4's order) → space note and not-encrypted sentence → the copy-past checkbox → `Keep on this iPhone` (origin `.scope`: `Not now`) → `Copy them` |
| Explainer | title → each line in order → `Continue` (hint `Opens Apple Health’s request`). No way out before Apple's sheet, as the HIG asks of a pre-alert screen: the view adds `.accessibilityAction(.escape) {}` so the two-finger scrub does nothing (whether `interactiveDismissDisabled(true)` alone blocks it is **[unverified]**, §12 item 7); Apple's sheet that follows carries *Don't Allow* |
| How far back? | title → the group (legend, cards, the date row in `From a day you pick`) → notes → a workout tracker's list (its count, `Tick all`, each row a checkbox by its day, time and figure, or why it can't be ticked) → the copy box → `Cancel`, then `Next`, `Save` or its own words. The count found and the count ticked are announced (26 §1.2, §1.3) |
| Outcome | title (announced) → rows → notes → `Done` |
| Section | each read row is one element (`Saves to Apple Health, Not allowed`); its lock or note is the next element, kept visible, never moved into a hint (10 §9.6 PrivacyNote rule) |
| Review | h1 → `On this iPhone` header → rows (`{Water}, Reads water, saves what you log · Only on this iPhone`; custom action `Stop using Apple Health`) → `On other devices` → `What Apple Health allows` → disclosure → `Stop everything` |
| Join card | the card (radio, `.isSelected`) → its checkbox (`Toggle`) → the foot reason (a status, announced on change) |
| First run | title → lede → each checkbox row → the note → the privacy note → status → `Next` |

- Every checkbox is a native `Toggle` with `.conceptCheckbox`; every radio a
  `ChoiceCard` (`.isButton`, `.isSelected`) inside a labelled container.
- **Dynamic Type**: no consent or lock sentence truncates
  (`.fixedSize(horizontal: false, vertical: true)`); at accessibility sizes
  cards stack and the sheet grows to `.large` and scrolls, with the foot
  pinned by `.safeAreaInset(edge: .bottom)` so `Continue`, `Copy them` and
  `Stop` are never off screen. Button words wrap; their accessibility labels
  keep every word.
- **Haptics** (10 §5.7, gated by `preferences.haptics`): `.selection` on
  each checkbox and card; `.warning` when a stop sheet or *Stop everything*
  appears; `.success` on the outcome and after a join with consent; none on
  `Continue`.
- **Themes**: tokens only, no hex; lock notes in `ink3` with the 14 pt lock
  icon (12 §10.5); consent sentences `ink2`; `PrivacyNote` icons (`globe`,
  `eye.slash`, `lock`, and the new `.device` with SF Symbol `iphone` or
  `ipad`). Status is never a colour: *Not allowed* is a word and the alert
  icon in ink, never red; nothing turns green when linked. Checked in light
  and dark on every screen of this file.
- **iPhone**: sheets with the drag indicator except the explainer
  (`interactiveDismissDisabled`); *this iPhone* in copy.
- **iPad**: the sheet as a form (`.presentationSizing(.form)`, iOS 18: "slightly less wide than `.page`"; Apple gives no width),
  the review screen in a 680 pt column, first run on its centred panel, New
  tracker in DD4's three columns with the Health parts in the form column;
  *this iPad* in copy. Apple Health exists on iPadOS 17+.
- **Mac (iPad app)**: `isHealthDataAvailable()` is false; every entry point
  is hidden and linked trackers read as §3.7's no-Apple-Health row.

---

## 9. The data and the state machine

### 9.1 Where everything is stored

| What | Where | Leaves the device? |
|---|---|---|
| Apple Health's permission | iOS | no (the app cannot read the read half) |
| Everyday link config (`health` key: `metric`, `direction`, `aggregation`, `unit`, `publish`, **`publishFrom`**, `categoryMap`, `linkedAt`, `backfilledAt`) | the tracker record (C-8), off-lexicon | yes, as part of the tracker record: it says "fed from Apple Health" and whether figures are copied, never a figure |
| Sensitive link config | `health-device.json`, this device | no |
| `syncHere`, each link's `metric` (mirrored for the launch read, §9.2), consent receipts, `limitedFrom` | `health-device.json`, this device | no |
| How far back (`history`), and the past workouts ticked, by rkey (`picked`), 26 §2.1 | `health-device.json`, this device | no |
| Device-only figures, down to which day each tracker's past has been read (`readFrom`) and what its rows were read for (`readFor`), 26 §2.1 | `HealthOverlay` cache `health-overlay.json` (C-81) | no |
| Copied figures | `auto: true` entries (`backfill: true` for days before `publishFrom`), `visibility: "unlisted"`, in the tracker's repo or space; a workout row's private columns and private route in its `…entryPart` in the personal space (§2.2) | yes, by consent only |
| A workout's heart rate from Apple Health | `HealthOverlay` only (20 §7.6's view) | no |
| A workout's full route (every point) | memory, only while 20's `route(of:visibility:)` runs | no; only 09 `route.storedRoute`'s simplified line is kept, and only as the routes setting says |
| Which workouts this device copied or paired (rkeys only) | `health-workouts.json` (20 §7.6, `HealthWorkoutLedger`) | no |
| Anchors, sync-id hashes | `health-anchors.plist`, `health-hashes.plist` (20, 00 §2) | no |
| Widget snapshot figures | App Group `widgets/widget-snapshot.json`, everyday only (§3.6) | no |

Nothing sensitive is ever in a record: no figure outside a copied entry, no
sample UUID (event rkeys hash it, C-8), no source app or device name, no
permission state, no limited-history date, no sensitive metric id. Every
Health file is in Application Support with `isExcludedFromBackup = true` and
`.completeFileProtectionUntilFirstUserAuthentication` (5.1.3(ii): "may not
store personal health information in iCloud"; reading an iCloud backup as
iCloud storage is this file's conservative interpretation, as C-18's). That
is why the two `UserDefaults.standard` keys of 00 §2 and §3.9
(`health.linkedMetrics` from 20 §5.4, `health.syncHere` from C-66) move into
the file: `UserDefaults` is backed up.

### 9.2 The device file `health-device.json`

```json
{
  "version": 1,
  "trackers": {
    "at://did:plc:abc/app.ethogram.number/3l2x": {
      "syncHere": true,
      "metric": "steps",
      "localLink": null,
      "limitedFrom": "2026-09-21",
      "receipt": {
        "explainedAt": "2026-10-20T09:12:04.000Z",
        "wordsVersion": 1,
        "requestedRead": ["steps"],
        "requestedSave": [],
        "requestedAt": "2026-10-20T09:12:09.000Z",
        "copy": {
          "confirmedAt": "2026-10-20T09:12:01.000Z",
          "wordsVersion": 1,
          "from": "2026-10-20",
          "copyPast": false,
          "pastFrom": null,
          "repo": "publicRepo",
          "origin": "settings",
          "scope": null
        }
      }
    },
    "at://did:plc:abc/app.ethogram.dataset/3l2z": {
      "syncHere": true,
      "metric": "workout",
      "localLink": null,
      "limitedFrom": null,
      "receipt": {
        "explainedAt": "2026-12-16T08:30:02.000Z",
        "wordsVersion": 1,
        "requestedRead": ["workout"],
        "requestedSave": [],
        "requestedAt": "2026-12-16T08:30:06.000Z",
        "copy": {
          "confirmedAt": "2026-12-16T08:30:00.000Z",
          "wordsVersion": 1,
          "from": "2026-12-16",
          "copyPast": false,
          "pastFrom": null,
          "repo": "publicRepo",
          "origin": "settings",
          "scope": { "entry": ["distance", "moving", "elevation"], "part": ["calories"], "route": "entry" }
        }
      }
    },
    "at://did:plc:abc/app.ethogram.list/3l2y": {
      "syncHere": true,
      "metric": "menstrualFlow",
      "localLink": { "metric": "menstrualFlow", "direction": "read", "linkedAt": "2026-10-20T09:20:00.000Z" },
      "limitedFrom": null,
      "receipt": { "explainedAt": "…", "wordsVersion": 1, "requestedRead": ["menstrualFlow"], "requestedSave": [], "requestedAt": "…", "copy": null }
    }
  }
}
```

- Keyed by tracker AT-URI, so two accounts on one device never mix.
  Sign-out removes the keys whose **record DID** is the signed-out DID,
  read with `SpaceURI` (01): a tracker in a group space has the space
  owner as the URI's authority and the member's DID in its `{did}` segment
  (`at://{owner}/space/{type}/{skey}/{did}/{collection}/{rkey}`), so
  matching the authority would drop another account's links and keep this
  one's.
- **One file per device, not per account** (P9.1; C-88's question). The
  observers start in `didFinishLaunching`, before any account is bound,
  and must register every account's linked types, so they read one file;
  the URI key already separates the accounts. At `StoreSignOut.leaving(did,
  why)` (02 §3.10; 20's C-216): `.switched` removes nothing (the
  account is still signed in here, and its links wait for it);
  `.signedOut` (the account you're in, whether or not the sign-out carries
  on) and `.forgotten` (another account signed out of from Accounts, or a
  signed-out one forgotten) run `removeAll(did:)` for that DID, then the
  observers re-register for the types still linked. `.erased(inUse:)` (00
  C-258: its data was deleted, or it was forgotten here) runs
  `TrackerStore.eraseHealth(did:isAlone:)` and
  `HealthSync.forgetSaved(ofAccount:isAlone:)`, which also take a file here
  that can't be read, but only when no other account is on this device. What
  was saved to Apple Health stays there, and Delete account's page says so.
- Written through on every change (small file; consent must be durable
  before a publish), atomically, by the app's `HealthDeviceFileStore`.
  Read synchronously at launch, because `startObservers()` runs in
  `didFinishLaunching` (20 §5.4), before the store has applied its snapshot
  (02 `initialize` runs once the session resolves). So `linkedMetrics()`
  reads only this file: each entry mirrors its effective link's `metric`
  (written by `apply`, and refreshed when a load brings a changed record
  link), across every account on the device; the observer only marks days
  dirty, and the store processes the active account's trackers
  (`tokens.activeDid()`, 03 §2.2a); another account's catch up when it is
  active again (20 §7.3).
- Decoding is lenient: a missing, undecodable or other-version file reads
  as empty, which can only hold publishing (no receipts), never cause it.
  It never overwrites what it could not read: `HealthDeviceFile.read()`
  returns nil only for a missing file and throws for one that exists but
  can't be read (before the first unlock after a restart, an I/O error);
  after a throw the store works in memory and writes nothing until a later
  `reload()` (on foreground) succeeds. A file that reads but doesn't decode,
  or has another version, is moved aside (`health-device.unreadable.json`)
  before the first write. So a downgrade, a damaged file or an early
  background launch never erases sensitive links or receipts.
- An entry also holds `history` (a day, or `all`) and `picked` (rkeys), and a copy
  consent `pastCopiedAt`, `picked`, `pastDone` and `pastDeleted`: each is in the file
  only once it has been chosen or has happened, so the example above is what a link
  made with nothing changed writes. 26 §2.1 has each, and §2.2 what a file without
  them means.
- A receipt is evidence of what this device showed and when: `explainedAt`
  and `requestedAt` record the explainer and the request; `copy` records the
  copy consent, its words version, the consent day (`from`), how far back
  it agreed to copy history (`copyPast`, `pastFrom`; past workouts by key, `picked`;
  what of it is done, `pastDone`, `pastDeleted`, `pastCopiedAt`), the repo it was
  given for, and, for a workout tracker, the copy scope it showed
  (`scope`: `entry` and `part` in 09 `workout.WORKOUT_KEYS` order, `route`
  one of `off`, `part`, `entry`; null for every other tracker, §2.6). A file written before
  `scope` existed decodes it as null.

### 9.3 The record key

C-8's `health` lens gains **`publishFrom`** (a local day key: the `from` of
the consent that last turned copying on; the reconciler copies forward from
it). When copying is turned on (a new link or a stop undone, not a
take-over, which leaves the record alone): `updateTracker` with
`health.publish = true`, `health.publishFrom = from`. On stop copying, from
any device: `publish = false`, `publishFrom` removed; turning it on again
writes a later `publishFrom`, so every other device's older receipt holds
its copying (`staleConsent`, §9.4) until the person agrees there too. On
unlink: the whole key removed (`RecordPatch` removal). Sensitive links never write the
key; a tracker whose record holds a sensitive metric (written by an older
build or by hand) is treated as `.sensitive` by the gate: the device moves
the link into the file and removes the key on the next settings save.

### 9.4 TrackerKit types (pure, Linux-tested)

```swift
// Util/Health/HealthPolicy.swift (owner 25)
public enum HealthTier: String, Sendable, Hashable, Codable { case everyday, sensitive }
public struct HealthFlags: Sendable, Hashable {
    public var copying: Bool                 // FeatureFlags.healthCopying (true in v1)
    public var minimumWordsVersion: Int      // receipts older than this hold copying
    public init(copying: Bool, minimumWordsVersion: Int)
    public static let shipping: HealthFlags  // FeatureFlags.healthCopying, HealthWords.consentVersion
}
public enum HealthPresetGroup: String, Sendable, Hashable, CaseIterable {
    case activity, body, sleepAndMindfulness, workouts, foodAndDrink, selfCare, keptHere }
public struct HealthPreset: Sendable, Hashable, Identifiable {
    public let id: String; public let metric: String; public let group: HealthPresetGroup; public let isEvent: Bool
    public let sport: String?   // a workout preset's 09 workout.SPORTS id (`workout-run` → "run"); nil for the rest
}
public enum HealthPolicy {
    public static let everydayMetrics: Set<String>      // §2.3, exactly
    public static func tier(of metric: String) -> HealthTier      // not in everydayMetrics => .sensitive
    public static func mayCopy(_ metric: String, flags: HealthFlags) -> Bool   // everyday && flags.copying
    public static func maySave(_ metric: String) -> Bool  // everyday && HealthMetric(rawValue:)?.isWritable == true (20)
    public static func linkLivesInRecord(_ metric: String) -> Bool   // everyday
}
public enum HealthPresets {
    public static let all: [HealthPreset]                 // §2.5 order
    public static func preset(_ id: String) -> HealthPreset?
    public static func firstRun(ideaKey: String) -> HealthPreset?    // steps, sleep, meditation→meditated, weight
    public static func candidates(for tracker: TrackerRef) -> [HealthPreset]  // via HealthMapping (20 file, new: §11.2);
                                                                              // a workout tracker: its sport's preset only;
                                                                              // [] for a tracker with a connection (§5.1)
}

// Util/Health/HealthAccess.swift (owner 25): the seam to HealthKit's status calls; the app's
// `nonisolated struct HealthAccessProbe` implements it (§9.7). Metric ids in, never HealthKit types.
public protocol HealthAccess: Sendable {
    func isAvailable() -> Bool
    func requestStatus(read: Set<String>, save: Set<String>, workouts: [HealthWorkoutReads]) async -> HealthRequestStatus   // a throw → .unknown
    func saveStatus(_ metrics: Set<String>) -> HealthSaveStatus
    func limitedFrom(_ metrics: Set<String>, cal: JSCalendar) async -> [String: String]     // metric id → first whole known day
}

// What a workout tracker's link reads beyond `workoutType()` (20 §4's table), as TrackerKit names it;
// the app maps it to HealthKit types. Built from the tracker record by `HealthCopyScope.reads(tracker:)`.
public struct HealthWorkoutReads: Sendable, Hashable {
    public var sport: String                 // 09 workout.SPORTS id
    public var columns: [String]             // the on columns Health fills, hr and hrMax included (read, shown here, never copied)
    public var route: Bool                   // routes on (Public or A private space)
}

// Util/Health/HealthCopyScope.swift (owner 25, new): what a workout copy puts where (§2.6, C-230)
public enum HealthCopyRoute: String, Sendable, Hashable, Codable { case off, part, entry }   // off < part < entry
public struct HealthCopyScope: Sendable, Hashable, Codable {
    public var entry: [String]               // columns whose Health figures go into the entry, in 09 workout.WORKOUT_KEYS order
    public var part: [String]                // columns that go to the row's part (A private space), same order
    public var route: HealthCopyRoute
    /// Columns Health copies: distance, moving, elevation, calories, and cadence on a ride. Never hr or hrMax.
    public static func copied(sport: String) -> [String]
    /// nil for anything but a workout tracker (09 workout.isWorkout). Over 09 workout.orderedColumns and
    /// storedSportOf and 08 fieldPrivacy.trackerVisibility, privateFieldKeys and routeVisibility:
    /// in a space every copied column is `entry` and the route `off`.
    public static func of(tracker: JSONObject) -> HealthCopyScope?
    public static func reads(tracker: JSONObject) -> HealthWorkoutReads?
    /// True when `now` puts nothing anywhere this (agreed) scope didn't: now.entry ⊆ entry,
    /// now.part ⊆ entry ∪ part, now.route ≤ route.
    public func covers(_ now: HealthCopyScope) -> Bool
}

// Util/Health/HealthConsent.swift (owner 25)
public enum HealthWhere: String, Sendable, Hashable, Codable { case device, tracker }
public enum HealthRepo: String, Sendable, Hashable, Codable { case publicRepo, personalSpace, groupSpace }
public enum ConsentOrigin: String, Sendable, Hashable, Codable { case newTracker, settings, takeOver, challengeJoin, firstRun, scope }
public struct HealthChoice: Sendable, Hashable, Codable {
    public var preset: String; public var read: Bool; public var save: Bool
    public var destination: HealthWhere; public var copyPast: Bool
    public var direction: HealthLinkDirection? { get }   // both / read / write / nil
    public init(preset: String, read: Bool, save: Bool, destination: HealthWhere, copyPast: Bool)
}
public struct CopyConsent: Sendable, Hashable, Codable {
    public var confirmedAt: String; public var wordsVersion: Int
    public var from: String                  // the consent day: copied forward from here (backfill false)
    public var copyPast: Bool                // also copy earlier days, as backfill
    public var pastFrom: String?             // with copyPast: the first such day (§4.4's `From {12 Mar}`, a challenge's start)
    public var repo: HealthRepo; public var origin: ConsentOrigin
    public var scope: HealthCopyScope?       // a workout tracker's, as the confirmation showed it (§2.6); nil for the rest
    // 26 §2.1: pastCopiedAt, picked, pastDone, pastDeleted
    public init(…)
}
public struct HealthReceipt: Sendable, Hashable, Codable {
    public var explainedAt: String?; public var wordsVersion: Int
    public var requestedRead: [String]; public var requestedSave: [String]; public var requestedAt: String?
    public var copy: CopyConsent?
    public init(…)
}
public struct HealthDeviceEntry: Sendable, Hashable, Codable {
    public var syncHere: Bool
    public var metric: String?                // the effective link's metric, mirrored for the launch read (§9.2)
    public var localLink: JSONObject?         // read through the HealthLink lens
    public var limitedFrom: String?; public var receipt: HealthReceipt?
    public var history: HealthHistory?; public var picked: Set<String>?   // 26 §2.1
    public init(…)
}
public struct HealthDeviceState: Sendable, Hashable, Codable {
    public static let currentVersion = 1
    public var version: Int; public var trackers: [String: HealthDeviceEntry]
    public init(version: Int = HealthDeviceState.currentVersion, trackers: [String: HealthDeviceEntry] = [:])
    public static func decode(_ data: Data?) -> HealthDeviceState     // lenient (§9.2)
    public func encoded() -> Data                                     // sorted keys
    public func linkedMetrics() -> Set<String>                        // `metric` of every syncHere entry; no store needed
    public func hasLinks(did: String) -> Bool                         // P9.1: an entry with syncHere or a localLink whose
                                                                      // record DID (SpaceURI) is `did`; the sign-out line (§7)
    public mutating func removeAll(did: String)                       // by each key's record DID (SpaceURI), §9.2
}

// Store/HealthDeviceStore.swift (owner 25; 02's small-store pattern)
public protocol HealthDeviceFile: Sendable {
    func read() throws -> Data?               // nil: no file; throws: a file that exists but can't be read
    func write(_ data: Data) throws
    func moveAside() throws                   // an undecodable or other-version file → health-device.unreadable.json
}
@MainActor @Observable public final class HealthDeviceStore {
    public init(file: (any HealthDeviceFile)?, log: LogSink)
    public private(set) var state: HealthDeviceState
    public func entry(_ trackerURI: String) -> HealthDeviceEntry?
    @discardableResult
    public func update(_ trackerURI: String, _ mutate: (inout HealthDeviceEntry) -> Void) -> Bool   // writes through; false = not on disk
                                                                                                      // (held after a failed read, or the write threw)
    public func remove(_ trackerURI: String)
    public func removeAll(did: String)
    public func reload()                      // on foreground after a failed read; writes resume once it succeeds
}

// Util/Health/HealthGate.swift (owner 25)
public enum HealthLinkSource: String, Sendable, Hashable { case record, device }
public enum DeviceWord: String, Sendable, Hashable, Codable { case iPhone, iPad }
public enum HealthRequestStatus: String, Sendable, Hashable { case shouldRequest, unnecessary, unknown }
public enum HealthSaveStatus: String, Sendable, Hashable { case notApplicable, notDetermined, denied, allowed }
public struct HealthTrackerFacts: Sendable, Hashable {
    public var uri: String; public var exists: Bool; public var archived: Bool; public var repo: HealthRepo
    public var hasManualEntries: Bool; public var copiedCount: Int
    public var scope: HealthCopyScope?       // HealthCopyScope.of(tracker:) now; nil for anything but a workout tracker
    public var sport: String?                // a workout tracker's stored sport (09 workout.storedSportOf)
    public var reader: String?               // a workout tracker: the URI of its sport's reader here (20 HealthWorkouts.reader); nil for the rest
    public var readerName: String?           // that reader's name, for the words, when it isn't this tracker
    public init(…)
}
public struct HealthDeviceFacts: Sendable, Hashable {
    public var available: Bool; public var request: HealthRequestStatus; public var save: HealthSaveStatus
    public var hasFigures: Bool; public var device: DeviceWord
    public init(…)
}
public enum HoldReason: String, Sendable, Hashable, CaseIterable {
    case notLinked, noRead, noSave, unavailable, notSyncedHere, archived, sensitive, copyingOff,
         deviceOnly, noConsentHere, staleConsent, repoChanged, beforeFrom, derived, needsAccess, notAllowed,
         widened, notReader }   // §2.6; appended, so the existing cases keep their order
public enum PublishMode: String, Sendable, Hashable { case forward, copyPast }
public enum ReadDecision: Sendable, Hashable { case read(toOutbox: Bool), skip(HoldReason) }
public enum SaveDecision: Sendable, Hashable { case save, hold(HoldReason) }
public enum PublishDecision: Sendable, Hashable { case publish(backfill: Bool), hold(HoldReason) }
public enum FiguresWhere: Sendable, Hashable { case notApplicable, device(locked: Bool), copied(since: String), copiedElsewhere, waiting(since: String) }  // waiting: widened
public enum SavingState: String, Sendable, Hashable { case off, on, notAllowed, locked }
public struct HealthLinkSummary: Sendable, Hashable {
    public var preset: String; public var read: Bool; public var save: Bool; public var figures: FiguresWhere }
public struct HealthActiveLink: Sendable, Hashable {
    public var summary: HealthLinkSummary; public var saving: SavingState
    public var limitedFrom: String?; public var nothingYet: Bool
    public var past: HealthPastStanding?; public var pastCopies: HealthPastCopies? }   // 26 §1.4
public enum HealthOffer: Sendable, Hashable { case noOffer, link([String]), newTrackerOnly(unit: String), otherReader(name: String) }   // not `none` (00 §6.4 pitfall 2)
public enum HealthLinkState: Sendable, Hashable {
    case notLinked(HealthOffer), unavailableHere(HealthLinkSummary), elsewhere(HealthLinkSummary)
    case needsAccess(HealthLinkSummary), active(HealthActiveLink), paused(HealthLinkSummary)
    case otherReader(HealthLinkSummary, name: String) }   // §2.6: another workout tracker reads this sport here
public enum HealthGate {
    public static func effectiveLink(record: HealthLink?, device: HealthDeviceEntry?) -> (link: HealthLink, source: HealthLinkSource)?
    public static func read(link: HealthLink?, source: HealthLinkSource?, entry: HealthDeviceEntry?,
                            tracker: HealthTrackerFacts, available: Bool, flags: HealthFlags) -> ReadDecision
    public static func save(link: HealthLink?, source: HealthLinkSource?, entry: HealthDeviceEntry?,
                            tracker: HealthTrackerFacts, isAuto: Bool, status: HealthSaveStatus) -> SaveDecision
    public static func publish(link: HealthLink?, source: HealthLinkSource?, entry: HealthDeviceEntry?,
                               tracker: HealthTrackerFacts, day: String, mode: PublishMode, rkey: String? = nil, flags: HealthFlags) -> PublishDecision
    public static func state(link: HealthLink?, source: HealthLinkSource?, entry: HealthDeviceEntry?,
                             tracker: HealthTrackerFacts, facts: HealthDeviceFacts, offer: HealthOffer, flags: HealthFlags) -> HealthLinkState
    public static func mayLeaveDevice(link: HealthLink?, source: HealthLinkSource?, flags: HealthFlags) -> Bool  // posts, exports
    public static func onGlanceSurfaces(link: HealthLink?, source: HealthLinkSource?) -> Bool                   // widgets, Siri, Spotlight
}

// Util/Health/HealthLinkFlow.swift (owner 25; the `.history` step and all it needs: 26 §6.1)
public struct HealthLinkFlow: Sendable, Hashable {
    public enum Origin: String, Sendable, Hashable { case newTracker, settings, takeOver, firstRun, scope }   // scope: §3.3, §4.1
    public enum Step: String, Sendable, Hashable { case choose, confirmStop, confirmCopy, explain, waiting, history, outcome, closed }
    public var origin: Origin; public var step: Step
    public var original: HealthChoice?; public var choice: HealthChoice
    public var blocker: String?; public var outcome: HealthOutcome?
    public init(origin: Origin, original: HealthChoice?, choice: HealthChoice)
    public mutating func send(_ event: HealthFlowEvent, now: Date, cal: JSCalendar, locale: Locale,   // how a count is written
                              tracker: HealthTrackerFacts, flags: HealthFlags) -> [HealthFlowEffect]
    /// Origin .scope (§3.3, §4.1): starts at confirmCopy when this device copies and its receipt's scope
    /// doesn't cover tracker.scope, else at explain when `request` would ask; nil when neither applies.
    public static func scopeStart(entry: HealthDeviceEntry?, link: HealthLink?, tracker: HealthTrackerFacts,
                                  request: HealthRequestStatus, flags: HealthFlags) -> HealthLinkFlow?
}
public enum HealthFlowEvent: Sendable, Hashable {
    case setPreset(String), setRead(Bool), setSave(Bool), setDestination(HealthWhere), setCopyPast(Bool)
    case next(request: HealthRequestStatus, save: HealthSaveStatus, limitedFrom: String?, past: HealthPastStep?)   // past: 26 §1.1, when Apple has nothing to ask
    case setRange(HealthPastRange), setDay(String), tick(String, Bool), tickAll(Bool), pastRead([HealthPastWorkout]?), choosePast   // 26 §1.2
    case confirmStop(keepCopied: Bool, removeSaved: Bool), cancelStop
    case confirmCopy, keepOnDevice, notNow, continueToSystem, systemFinished(HealthSystemResult), retry, done, cancel }   // notNow: origin .scope
public enum HealthSystemResult: Sendable, Hashable {
    case completed(save: HealthSaveStatus, limitedFrom: String?, past: HealthPastStep?), restricted, unavailable, failed }
public enum HealthOutcome: Sendable, Hashable {
    case linked(save: HealthSaveStatus, limitedFrom: String?), restricted, unavailable, failed }
public struct HealthApply: Sendable, Hashable {
    public var choice: HealthChoice?          // nil = unlink
    public var linkIn: HealthLinkSource       // record (everyday) or device (sensitive)
    public var consent: CopyConsent?          // a new copy consent for this device
    public var stopCopying: Bool; public var deleteCopied: Bool; public var removeSaved: Bool
    public var receiptRequest: HealthReceipt? // explainedAt/requested… when Apple Health was asked
    public var limitedFrom: String?
    public var past: HealthPastChoice?        // the range or the ticks chosen (26 §3.1)
}
public enum HealthFlowEffect: Sendable, Hashable {
    case requestAccess(read: Set<String>, save: Set<String>, workouts: [HealthWorkoutReads])   // metric ids; the app maps them to HK types
    case apply(HealthApply)
    case recordRequest(HealthReceipt)   // first run: kept by FirstRunViewModel, written at seeding (§3.1)
    case haptic(HapticIntent), announce(String), toast(String), close }

// Util/Health/HealthJoinConsent.swift (owner 25)
public struct CheckboxWords: Sendable, Hashable { public var label: String; public var description: String }
public enum HealthJoinConsent {
    public struct Card: Sendable, Hashable {
        public var descriptionSuffix: String?; public var checkbox: CheckboxWords?
        public var disabledReason: String?; public var blocker: String? }
    public static func card(state: HealthLinkState, preset: HealthPreset, trackerName: String, challengeStart: String?,
                            today: String, isGroup: Bool, device: DeviceWord, words: DateWords) -> Card
    public static func consent(challengeStart: String?, today: String, repo: HealthRepo, now: Date) -> CopyConsent
}

// Util/Health/HealthReview.swift (owner 25)
public enum HealthReview {
    public struct Row: Sendable, Hashable, Identifiable {
        public var id: String; public var name: String; public var label: TrackerLabel?; public var line: String; public var here: Bool }
    public static func rows(trackers: [TrackerRef], device: HealthDeviceState, facts: [String: HealthDeviceFacts],
                            flags: HealthFlags, words: HealthWords.Context) -> (here: [Row], elsewhere: [Row])
    public static func settingsValue(linkedCount: Int?) -> String?     // nil while loading
}

// Util/Health/HealthWords.swift (owner 25): every string of §2–§8; HealthWords+Past.swift has 26 §1's
public enum HealthWords {
    public struct Context: Sendable { public var device: DeviceWord; public var dates: DateWords; public var spaces: Bool; public var today: String }  // not Hashable: DateWords isn't; today: a date of another year has its year
    public static let consentVersion = 1
    // one function per table row of §2–§8, e.g.
    public static func copyCard(_ p: HealthPreset, repo: HealthRepo) -> String
    public static func copyConfirm(_ p: HealthPreset, tracker: String, repo: HealthRepo, groupName: String?, takeOver: Bool) -> (title: String, message: String)
    /// §4.4's workout table (W14 to W17). `parts`: `.unavailable` only where 02's parts are known unreachable
    /// (`partsState.reachable` false); a personal space still loading reads `.writable`, and 20 §7.6 waits for it.
    public enum PartsHere: String, Sendable, Hashable { case writable, unavailable }
    public static func copyConfirmWorkout(_ p: HealthPreset, _ tracker: String, _ repo: HealthRepo, groupName: String? = nil, takeOver: Bool = false,
                                          scope: HealthCopyScope, heartRate: Bool, parts: PartsHere, metrics: Bool, system: UnitSystem) -> (title: String, lines: [String])
    public static func explainer(_ ps: [HealthPreset], trackers: [String], read: Bool, save: Bool, where: HealthWhere, repo: HealthRepo, firstRun: Bool, _ c: Context) -> [String]
    public static func nothingYet(_ p: HealthPreset) -> String
    public static func limited(_ p: HealthPreset, from: String, _ c: Context) -> String
    public static func reviewLine(_ s: HealthLinkSummary, status: HoldReason?, here: Bool, _ c: Context) -> String
    // … (the rest of the tables, one function each)
}
```

`(title:, message:)` returns a small struct in the real file (tuples are not
`Hashable`, 00 §6.4 pitfall 6); the sketch abbreviates.

**The gate's order** (first hold wins; this order is the contract the
vectors test):

`publish`: no link → `notLinked`; direction `write` → `noRead`; tracker
missing → `notLinked`; archived → `archived`; tier sensitive or source
`device` → `sensitive`; `!flags.copying` → `copyingOff`; `link.publish !=
true` → `deviceOnly`; `entry?.syncHere != true` → `notSyncedHere`; no
`receipt.copy` → `noConsentHere`; `copy.wordsVersion <
flags.minimumWordsVersion`, or `copy.from < link.publishFrom` (copying was
turned off and on again after this device agreed, §9.3) → `staleConsent`;
`copy.repo != tracker.repo` → `repoChanged`; `tracker.scope != nil` and
(`copy.scope == nil` or `!copy.scope!.covers(tracker.scope!)`) → `widened`
(§2.6); `day >= copy.from` →
`publish(backfill: false)`; an earlier day: in `.copyPast` with
`copy.copyPast` and `copy.pastFrom != nil` and `day >= copy.pastFrom`, or
with the entry's `rkey` in `copy.picked` (past workouts, 26 §4) →
`publish(backfill: true)`, else `beforeFrom`. (The record's `publishFrom`
is only ever the consent day of the device that turned copying on, so a
take-over device copies from its own consent day; the days between were
copied by the other device.)

`save`: no link or direction `read` → `noSave`; not `maySave` → `sensitive`;
`isAuto` → `derived` (20 invariants 1 and 3); archived → `archived`; not
synced here → `notSyncedHere`; status `notDetermined` → `needsAccess`;
`denied` → `notAllowed`; otherwise `save`.

`read`: no link or direction `write` → `skip(noRead)`; `!available` →
`skip(unavailable)`; not synced here → `skip(notSyncedHere)`; archived →
`skip(archived)`; a workout tracker (`tracker.sport != nil`) whose
`tracker.reader` isn't its own URI → `skip(notReader)` (§2.6); otherwise
`read(toOutbox:)` with `toOutbox` = the
`publish` decision for today in `.forward` is `.publish`. `read` gates
deriving figures only: a `write` link's own-deletion feed (20 §4
`requestAccess` comment, §7.4 tombstones) still runs, since it reads only
this app's own samples and writes nothing off the device.

`mayLeaveDevice`: true only when the effective link is nil, or reads
nothing (`write`), or is everyday, record-held and `publish == true`.
`onGlanceSurfaces`: false for a sensitive or device-held link, else true.

### 9.5 How the sync engine checks consent before every publish

In `Store/TrackerStore+Health.swift` (02 file, 20 engine, this gate):

1. **Reading.** For each tracker, `HealthGate.read`. `skip` → no figure
   query for it (a `write` link's own-deletion feed still runs, §9.4).
   `read` → 20's queries, then the derived set goes **always** into
   `HealthOverlay` (this device's view). From which day is the range's (26
   §3.2); what is older than the last days is read by 26's job.
2. **Publishing.** Each derived entry is checked with `HealthGate.publish(…,
   day: entry.date, mode:)`; only `.publish` entries go into
   `AutoEntryDiff.diff(…, mode: .health(deletableDays:))`, with
   `deletableDays` limited to published days the window vouches for. Puts are
   stamped `auto: true`, `backfill` from the decision, `visibility:
   "unlisted"`. A held entry is never enqueued; it stays in the overlay.
   A copied session is never put again: Apple Health doesn't change one, so
   other times, another category or a note are its owner's; and one with a
   note stays when it is deleted there, as a workout does (I-85).
   A workout tracker takes 20 §7.6's path instead (`HealthWorkouts.plan`,
   then each copy checked with `HealthGate.publish`, then one 02
   `importWorkouts` call with `visibility: "unlisted"` and `origin:
   "health"`, C-210, C-211); a day before the consent's is copied by 26's job
   alone, in `.copyPast` and with the entry's `rkey`; its gate decisions are the same,
   `widened` included, and its row split (entry, part, route) is 08
   `fieldPrivacy.splitRow`'s, as §2.2 shows.
3. **The view.** `effectiveEntriesByTracker`: for a tracker this device
   reads, its stored entries with each stored `auto` entry of a day replaced by
   the overlay entry of the same rkey (a stored session stands: it may carry a
   note or its owner's times; one that starts at the same moment under another
   key is the same, and isn't added), plus the overlay entries that match no
   stored entry; an overlay entry whose rkey matches a stored **manual**
   entry is dropped (a hand-logged number day keeps its entry, as C-9's
   diff skips it). For every other tracker, stored entries only. This
   replaces C-81's "overlay only while `publish != true`" rule: with consent
   checked per device and per day, one tracker can hold copied days and
   held days at once, and the old rule hid the held days wherever the
   record says `publish`. A workout tracker's view is 20's (C-209): a
   stored row is never replaced, and gains on this device only the `hr`
   and `hrMax` cells it lacks (display only, C-231).
4. **The drain re-checks** at flush: a put of an entry record marked `origin:
   "health"` is sent only if its tracker has an effective Health link and
   `HealthGate.publish` still says `.publish` (mode from the op's `backfill`);
   otherwise it is dropped with a log line (reason only). Deletes always go.
   Only marked ops, on every tracker (C-210: a session with a note, a copy put
   back with Undo, a hand edit of a row and a file import are `auto` too, and the
   person's own), and dropping an entry put also drops the part op queued with it (same rkey,
   the personal space), so no private part lands for an entry that didn't. Copies
   of the past aren't sent by `flush()`: 26's job sends each through a pass of its
   own, with these same checks (02 §2.4). As
   built a queued copy is dropped too when it holds a column or a route that
   the tracker's settings no longer allow there.
   **Never over the person's own.** A phone that Apple Health wakes may have
   read the account hours ago. A copy of a session, a workout or the past is
   put with `swapRecord: null`. For a day's figure, and for a delete by a pass
   (its op has a `base`), the drain first asks the host for the entry: a put
   names the version it read, or null where that isn't `auto`, and a delete goes
   only while it is `auto` and without a note. What is refused leaves the queue
   without a word, and the account is read again. A space's `putRecord` has no
   swap, so there every copy asks first (`StoreServices.spaceGetRecord`).
5. **Stopping purges** the outbox: stop copying, stop reading, unlink and
   stop everything remove that tracker's queued `origin: "health"` puts and
   their part ops
   (`Outbox.removeQueued(where:) throws`, new beside 02's `delete(key:)`:
   one `{"del": key}` log line per op; §11.5), then enqueue the chosen
   deletes. On a workout tracker *Delete them* deletes the rows in `ledger.copied`
   (02 `deleteRow`, which deletes a row's part only when the store holds
   it, never blind). A put the drain already sent cannot be recalled: it lands as
   one more copied entry, which *Delete them* also removes.
6. **Saving.** Before every `HealthSource.save`, `HealthGate.save`; `hold`
   leaves the entry unsaved (the mirror pass saves it later if the hold
   clears, 20 §6.1's hash map makes that idempotent).
7. **Consent order.** `apply` writes the device receipt first (synchronous,
   durable; the range and the ticks with it), then the record patch
   (optimistic, outbox), then starts 26's job, which copies the past
   (`.copyPast` mode) if that was agreed, so the gate already passes
   when the first derived op is built. If the receipt didn't reach the file
   (writes held after a failed read, §9.2, or the write threw), `apply`
   turns nothing on and the sheet toasts `Couldn’t save that on this
   iPhone. Try again.` (error), so no publish rests on a consent that
   would be gone after a relaunch.
8. **Input on a `both` link.** C-8's `logsItself` refuses hand entries for
   `read` and `both`. On the device that syncs the tracker and where
   `HealthGate.save` says `.save`, a `both` input is not refused: it goes to
   `HealthSource.save` (20 §7.2 invariant 5 for number, invariant 4 for
   events) and the day is re-derived. Everywhere else (the web, another
   device, saving not allowed) it is refused with the `logsItself` words.
   That is what the both-note of §4.2 tells the person.
9. **Signed out, and writes the server refuses.** With no account (02
   §1.19, `noAccount`: the web's `trackerStore.js` guard), every store
   action this flow reaches (`updateTracker`, `seedOnboarding`,
   `createTracker`) returns its refusal before any optimistic change, and
   the engine's pass returns before it derives anything, as the web's
   `syncConnectedTracker` does (`if (!agent || !did) return { ok: false }`).
   No signed-out screen offers the flow (the
   D-22 public pages carry no Apple Health surface, §3.5, §7), and sign-out
   has already removed this account's device entries and overlay and
   stopped the observers no other account here needs (C-47 as amended, 20's
   C-216), so a background wake that still arrives copies nothing for
   it. With several accounts here (P9.1) the pass acts as the active one
   only (`tokens.activeDid()`); a wake for a type another account links
   copies only into the active account's trackers, and a switch's
   `sessionGen` drops a pass in flight (02 §3.7, 20 §7.3). A record patch
   the server turns down for good (a 4xx the drain drops; 02's `refused`,
   `wasRefused`) is put back to the server's copy by the reload, and
   `HealthGate.effectiveLink(record:device:)` reads that copy: turning
   copying on that the server refused copies nothing,
   since a receipt alone never publishes (§9.4's gate order: `link.publish
   != true` holds as `deviceOnly`, a tracker the store no longer has as
   `notLinked`). The person hears it from the store's one toast,
   `A change couldn’t be saved and was reverted.`, or, for a new tracker
   from *From Apple Health* (§3.2) that the server refused, from its page
   (12; web `Tracker.jsx`: `This tracker wasn’t saved`, `The server refused
   it, so it isn’t in your account. Make it again.`). A copied entry the
   server refuses for good is dropped and reverted the same way and derived
   again on the next pass, as the web's connection sync
   (`syncConnectedTracker`) does after every load.

### 9.6 Test vectors (`Tests/TrackerKitTests/Health/HealthConsentTests.swift`)

Environment: `JSCalendar(timeZone: Europe/London)`, `en_US`, today
`2026-10-20`, `flags = HealthFlags(copying: true, minimumWordsVersion: 1)`.
Base publish case **B**: record link `{metric: steps, direction: read,
publish: true, publishFrom: "2026-10-20"}`, source `record`, tracker
`{exists, not archived, repo: publicRepo}`, entry `{syncHere: true, receipt:
{wordsVersion: 1, copy: {from: "2026-10-20", copyPast: false, wordsVersion:
1, repo: publicRepo}}}`.

**Publish gate**

| # | Change from B | Expected |
|---|---|---|
| P1 | none, day `2026-10-20`, forward | `.publish(backfill: false)` |
| P2 | day `2026-10-19`, forward | `.hold(.beforeFrom)` |
| P3 | day `2026-10-19`, copyPast, `copy.copyPast = true`, `copy.pastFrom = "2026-03-12"` | `.publish(backfill: true)` |
| P4 | day `2026-10-19`, copyPast, `copy.copyPast = false` | `.hold(.beforeFrom)` |
| P5 | `link.publish = false` | `.hold(.deviceOnly)` |
| P6 | metric `stateOfMind`, source `device`, no receipt | `.hold(.sensitive)` (before `noConsentHere`) |
| P7 | metric `bleedingAfterMenopause` (not in the allow-list), source `record` | `.hold(.sensitive)` |
| P8 | entry `nil` | `.hold(.notSyncedHere)` |
| P9 | `receipt.copy = nil` | `.hold(.noConsentHere)` |
| P10 | `copy.wordsVersion = 0` | `.hold(.staleConsent)` |
| P11 | `flags.copying = false` | `.hold(.copyingOff)` |
| P12 | tracker archived | `.hold(.archived)` |
| P13 | `copy.repo = personalSpace` | `.hold(.repoChanged)` |
| P14 | direction `write` | `.hold(.noRead)` |
| P15 | link `nil` | `.hold(.notLinked)` |
| P16 | direction `both`, day `2026-10-21` | `.publish(backfill: false)` |
| P17 | `link.publishFrom = "2026-11-01"` (copying turned on again elsewhere), day `2026-11-02` | `.hold(.staleConsent)` |
| P18 | as P3, day `2026-03-11` | `.hold(.beforeFrom)` (before `pastFrom`) |
| P19 | as P3 with `copy.pastFrom = nil` | `.hold(.beforeFrom)` (fail-safe) |
| P20 | join consent `{from: "2026-10-20", copyPast: true, pastFrom: "2026-10-01"}`, day `2026-10-05`, copyPast | `.publish(backfill: true)` |

Workout base **WB** (§2.6): as B with link metric `workout`, tracker
`at://did:plc:abc/app.ethogram.dataset/3l2w` with `sport: "run"`,
`reader` its own URI and `scope` **A**, and the receipt's `copy.scope` A.
The scopes are D8's: **A** `{entry: [distance, moving, elevation], part: [],
route: off}`, **B** `{entry: [distance, moving, elevation], part: [calories],
route: entry}`, **D** `{entry: [distance, moving, calories], part: [],
route: off}`, **E** `{entry: [distance, moving], part: [elevation], route:
part}`.

| # | Change from WB | Expected |
|---|---|---|
| P21 | none, day `2026-10-20`, forward | `.publish(backfill: false)` |
| P22 | `tracker.scope` B (calories on as A private space, routes Public) | `.hold(.widened)` |
| P23 | `copy.scope` B, `tracker.scope` A (narrower) | `.publish(backfill: false)` |
| P24 | `tracker.scope` E (routes turned on as A private space) | `.hold(.widened)` |
| P25 | `copy.scope` E, `tracker.scope` A (elevation made public, routes off) | `.hold(.widened)` |
| P26 | `copy.scope = nil` | `.hold(.widened)` |
| P27 | B (steps) as given: `tracker.scope` and `copy.scope` nil | `.publish(backfill: false)` (no scope, no check) |
| P28 | repo `personalSpace` in tracker and copy, both scopes D | `.publish(backfill: false)` |
| P29 | `tracker.scope` B and `copy.wordsVersion = 0` / `tracker.scope` B and `tracker.repo = personalSpace` | `.hold(.staleConsent)` / `.hold(.repoChanged)` (both before `widened`) |

**Save gate** (base: link `{metric: water, direction: both}`, record, synced
here, status `allowed`, `isAuto: false`)

| # | Change | Expected |
|---|---|---|
| S1 | none | `.save` |
| S2 | `isAuto: true` | `.hold(.derived)` |
| S3 | status `denied` | `.hold(.notAllowed)` |
| S4 | status `notDetermined` | `.hold(.needsAccess)` |
| S5 | direction `read` | `.hold(.noSave)` |
| S6 | metric `stateOfMind` | `.hold(.sensitive)` |
| S7 | metric `steps` (not writable) | `.hold(.sensitive)` (`maySave` false) |
| S8 | `syncHere: false` | `.hold(.notSyncedHere)` |

**Read gate**: R1 B → `.read(toOutbox: true)`; R2 B with `publish: false` →
`.read(toOutbox: false)`; R3 direction `write` → `.skip(.noRead)`; R4
`available: false` → `.skip(.unavailable)`; R5 entry nil → `.skip(.notSyncedHere)`;
R6 WB with `tracker.reader` another URI → `.skip(.notReader)`; R7 WB →
`.read(toOutbox: true)`; R8 WB archived with `tracker.reader` another URI →
`.skip(.archived)` (archived first); R9 WB with `tracker.scope` B →
`.read(toOutbox: false)` (`widened` holds the copy, never the read).

**Candidates** (`HealthPolicyTests`; no JS counterpart, §5.1): K1 a number
`value` tracker, unit `ml`, `dimension: volume`, no `connection` →
`candidates(for:)` is non-empty (water among them); K2 K1's record with a
`connection` added (`app.bsky.feed.post`, `count`; a record 07
`cleanMeasure` would never write, so the test builds it) → `[]`, the
connection read before the unit; K3 a Books tracker as
05 `pickLibrary` builds it (`unit: books`, `scale: 0`, `connection:
{ collection: buzz.bookhive.book, metric: count, dateField: finishedAt,
filters: [{ path: status, op: eq, equals: buzz.bookhive.defs#finished }]
}`) → `[]`.

**State**

| # | Input | Expected |
|---|---|---|
| T1 | no link, offer `.link(["water"])` | `.notLinked(.link(["water"]))` |
| T2 | record link, `available: false` | `.unavailableHere(…)` |
| T3 | record link, available, entry nil | `.elsewhere(…)`, figures `.copied(since: "2026-10-20")` for B |
| T4 | B, request `.shouldRequest` | `.needsAccess(…)` |
| T5 | B, request `.unnecessary`, `hasFigures: false` | `.active` with `nothingYet: true`, figures `.copied(since: "2026-10-20")` |
| T6 | B with `receipt.copy = nil` | `.active`, figures `.copiedElsewhere` |
| T7 | local `menstrualFlow` link, `entry.limitedFrom = "2026-09-21"`, `hasFigures: true` | `.active`, figures `.device(locked: true)`, saving `.locked`, `limitedFrom: "2026-09-21"`, `nothingYet: false` |
| T8 | B, archived | `.paused(…)` |
| T9 | link `{water, write}`, status `denied` | `.active`, figures `.notApplicable`, saving `.notAllowed` |
| T10 | WB with `tracker.scope` B, request `.unnecessary`, `hasFigures: true` | `.active`, figures `.waiting(since: "2026-10-20")` |
| T11 | WB with `tracker.reader` another URI, `readerName: "Long runs"` | `.otherReader(…, name: "Long runs")` |
| T12 | no link, a run workout tracker, offer `.otherReader(name: "Long runs")` | `.notLinked(.otherReader(name: "Long runs"))` |

**Flow** (`HealthLinkFlow`)

| # | Start | Events | Expected step and effects |
|---|---|---|---|
| F1 | settings, original nil, choice `{water, read, save, device}` | `next(.shouldRequest)` | `.explain`; no effects |
| F2 | F1 | `continueToSystem` | `.waiting`; `[.requestAccess(read: ["water"], save: ["water"])]` |
| F3 | F2 | `systemFinished(.completed(save: .allowed, limitedFrom: nil))` | `.outcome(.linked(save: .allowed, limitedFrom: nil))`; `[.apply(choice, linkIn: .record, consent: nil, receiptRequest: set), .haptic(.success), .announce("Water uses Apple Health")]` |
| F4 | choice `{steps, read, destination: tracker}`, original nil | `next(.unnecessary)` | `.confirmCopy` |
| F5 | F4 | `keepOnDevice` | `.outcome` path with `destination = .device`; `[.apply(…, consent: nil)]` (no request: unnecessary) |
| F6 | F4 | `confirmCopy` | `.outcome`; `.apply` carries `consent {from: "2026-10-20", copyPast: false, repo: publicRepo, origin: settings}` |
| F7 | original `{steps, read, tracker}`, choice `{steps, read, device}` | `next(.unnecessary)` | `.confirmStop` |
| F8 | F7 | `confirmStop(keepCopied: true, removeSaved: false)` | `.closed`; `[.apply(stopCopying: true, deleteCopied: false), .toast("Its figures stay on this iPhone from now on.")]` |
| F9 | choice `{stateOfMind, read}` | `setDestination(.tracker)`, `setSave(true)` | choice unchanged (`device`, `save: false`) |
| F10 | F1 → F2 | `systemFinished(.restricted)` | `.outcome(.restricted)`; no `.apply` |
| F11 | choice `{water, read: false, save: false}` | `next(.unknown)` | stays `.choose`; `blocker = "Choose at least one to continue"`; `[.announce(blocker)]` |
| F12 | first run, choices for `[steps, sleep]` | `next(.shouldRequest)`, `continueToSystem`, `systemFinished(.completed(save: .notApplicable, limitedFrom: nil))` | `.closed` (no outcome step); `[.recordRequest(receipt with requestedRead ["steps", "sleep"]), .close]`; no `.apply` (seeding writes the links) |
| F13 | `scopeStart(entry: WB's, link: WB's, tracker: scope B, request: .unnecessary)` | (none) | origin `.scope`, step `.confirmCopy` |
| F14 | F13 | `confirmCopy` | `.closed`; `[.apply(consent {from: "2026-10-20", copyPast: false, pastFrom: nil, repo: publicRepo, origin: scope, scope: B}), .toast("Saved."), .close]` |
| F15 | F13 | `notNow` | `.closed`; `[.close]`; no `.apply` (copying keeps waiting) |
| F16 | `scopeStart(…, copy.scope B, tracker: scope B, request: .shouldRequest)` | (none) | origin `.scope`, step `.explain` |
| F17 | F16 | `continueToSystem` | `.waiting`; `[.requestAccess(read: ["workout"], save: [], workouts: [{sport: "run", columns: [distance, moving, elevation, hr, calories], route: true}])]` |
| F18 | `scopeStart(…, copy.scope B, tracker: scope A, request: .unnecessary)` / WB with `link.publish = false`, tracker scope B, `.unnecessary` | (none) | `nil` / `nil` (nothing to agree to, nothing to ask) |

**Words**

| # | Call | Expected |
|---|---|---|
| W1 | `copyCard(steps, .publicRepo)` | `Each day’s steps becomes an entry in the tracker. Entries are public data, kept off your profile and the feed.` |
| W2 | `copyCard(workouts, .personalSpace)` | `Each workout becomes an entry in the tracker, in its private space.` (the view appends `SpaceCopy.notEncrypted`) |
| W3 | `copyConfirm(water, "Water", .publicRepo, nil, takeOver: false)` | title `Copy your water into Water?`, message `From today, each day’s water from Apple Health becomes an entry in Water. Entries are public data: any app can read them, though they stay off your profile and the feed.` |
| W4 | `explainer([steps, sleep, weight], firstRun: true, read, device)` | `["It asks whether this app may read your steps, sleep and weight. The app reads them only to fill in those trackers.", "It may then ask how much history to share. The tracker fills in only as far back as you allow.", "What the app reads stays on this iPhone.", "You can change what the app does in each tracker’s settings, and what Apple Health allows in Settings › Privacy & Security › Health."]` |
| W5 | `nothingYet(water)` | `Nothing from Apple Health yet. If you expected some, check that this app may read water in Settings › Privacy & Security › Health.` |
| W6 | `limited(steps, from: "2026-09-21")` | `Apple Health shares your steps from Sep 21, so earlier days stay blank. To share more, change it in Settings › Privacy & Security › Health.` (`DateWords` `.dayMonthShort`, which `en_US` renders `MMM d`; the copy tables' `{21 Sep}` is the en_GB rendering of the same placeholder; tolerant on punctuation) |
| W7 | `reviewLine({water, read, save, device}, nil, here)` | `Reads water, saves what you log · Only on this iPhone` |
| W8 | `reviewLine({steps, read, copied}, nil, elsewhere)` | `Reads steps · Copied into the tracker` |
| W9 | `reviewLine({water, write}, .notAllowed, here)` | `Saves what you log · Saving not allowed` |
| W10 | `settingsValue(linkedCount: 1)` / `3` / `0` / `nil` | `1 tracker` / `3 trackers` / `Not used` / `nil` |
| W11 | `HealthJoinConsent.card(device-only steps, "Steps", start "2026-11-01", group: false)` | suffix ` Its figures from Apple Health stay on this iPhone, so they count only once you copy them in.`; checkbox `Copy my steps into Steps` / `Each day’s steps from November 1 becomes public data, like an unlisted link.` (`.dayMonthLong`, `en_US` `MMMM d`); blocker `Tick “Copy my steps” to count Steps, or pick a new tracker.` |
| W12 | `HealthJoinConsent.consent(challengeStart: "2026-10-01", today: "2026-10-20", …)` / `challengeStart: "2026-11-01"` / `nil` | `from: "2026-10-20"`, `copyPast: true`, `pastFrom: "2026-10-01"`, `origin: challengeJoin` / `from: "2026-11-01"`, `copyPast: false`, `pastFrom: nil` / `from: "2026-10-20"`, `copyPast: false` |
| W13 | every string `HealthWords` produces for every preset and state | contains no `!`, no em dash, no `HealthKit`, no `encrypt` (the not-encrypted sentence is appended by views, never produced here), and `private` only in `private space` |
| W14 | `copyConfirmWorkout(run, "Running", .publicRepo, scope: B, heartRate: true, parts: .writable, metrics: true, system: .metric)` | title `Copy your runs into Running?`; lines `From today, each run from Apple Health becomes an entry in Running. Entries are public data: any app can read them, though they stay off your profile and the feed.`, `The entry holds its distance, moving time and elevation gain.`, `Your private space holds its calories.`, `Heart rate from Apple Health stays on this iPhone.`, `The entry also holds its route. Routes are public for good once saved. The first and last 500 m are cut off before saving.`, `Anyone who opens Running sees the metrics worked out from them.` |
| W15 | W14 with `system: .imperial` | the route line ends `The first and last 0.3 mi are cut off before saving.` |
| W16 | scope E, `parts: .unavailable`, `heartRate: false`, `metrics: false` | `The entry holds its distance and moving time.`, `Private spaces aren’t available here, so the app doesn’t copy its elevation gain.`, `Private spaces aren’t available here, so no route is saved on this device.` |
| W17 | Cycling (ride), scope `{entry: [distance, moving, elevation, cadence], part: [], route: part}`, `heartRate: true` | `Copy your rides into Cycling?`; `The entry holds its distance, moving time, elevation gain and cadence.`, `Heart rate from Apple Health stays on this iPhone.`, `Your private space holds its route.` |
| W18 | stop legend and toast for 12 copied runs; 1 ride; 1,234 rows | `The 12 runs this iPhone copied`, ` Deleted 12 runs.`; `1 ride`; `1,234 rows` |
| W19 | `explainer([workout-run], trackers: ["Running"], read, device)` with the heart rate type asked | `["It asks whether this app may read your runs. The app reads them only to fill in Running.", "It also asks whether the app may read your heart rate during workouts. That stays on this iPhone.", "It may then ask how much history to share. The tracker fills in only as far back as you allow.", "What the app reads stays on this iPhone.", "You can change what the app does in the tracker’s settings, and what Apple Health allows in Settings › Privacy & Security › Health."]` |
| W20 | origin `.scope`, only the route type asked, copying public | first line `It asks whether this app may read your workout routes. The app keeps only a simplified line, never the full track.`; Where line `Each run is copied into Running as public data.` |
| W21 | section notes: `widened` (Running); `otherReader` (Long runs) | `Running now keeps more of each run than when you agreed, so new runs show on this iPhone only until you agree again.`; `Your runs from Apple Health fill in Long runs on this iPhone, so they don’t fill in here.` |
| W22 | outcome `Today` for water stored `12500`, weight `714000`, walking and running distance `5230457` | metric `1,250 ml`, `71.4 kg`, `5.23 km`; imperial `42.3 fl oz`, `157.4 lb`, `3.25 mi` |

**Device state**

| # | Case | Expected |
|---|---|---|
| D1 | encode §9.2's example, decode it | equal; `encoded()` byte-stable (sorted keys) |
| D2 | `decode(nil)`, `decode("{")`, `decode({"version": 2})` | empty state, `version 1` |
| D3 | `linkedMetrics()` of D1 (no store, no record links) | `["menstrualFlow", "steps"]` |
| D4 | `removeAll(did: "did:plc:abc")` | no trackers left |
| D5 | D1 plus `at://did:plc:abc/space/app.ethogram.group/3k1/did:plc:bob/app.ethogram.number/3l2z`, then `removeAll(did: "did:plc:bob")` | only the `3l2z` key goes; `removeAll(did: "did:plc:abc")` keeps it |
| D6 (`HealthDeviceStoreTests`) | a file whose `read()` throws, then `update(…)` | state changes in memory, nothing written; after `reload()` reads it, writes resume; a file of another version is moved aside before the first write |
| D7 | the `3l2z` workout entry of §9.2's example | round-trips equal, `scope` keys in `WORKOUT_KEYS` order; the same receipt with `scope` removed decodes `scope: nil` |
| D8 (`HealthCopyScope.of`) | A: Running, Public, columns distance, moving, elevation, hr, routes Off. B: A plus calories as A private space, routes Public. C: Cycling, Off your profile, distance, moving, elevation, hr as A private space, cadence, routes A private space. D: a swim tracker in the personal space, distance, moving, calories, routes Public in the record. E: Running, Public, distance Off your profile, moving, elevation as A private space, routes A private space. And a steps number tracker | A `{entry: [distance, moving, elevation], part: [], route: off}`; B `{entry: [distance, moving, elevation], part: [calories], route: entry}`; C `{entry: [distance, moving, elevation, cadence], part: [], route: part}` (hr never); D `{entry: [distance, moving, calories], part: [], route: off}`; E `{entry: [distance, moving], part: [elevation], route: part}`; steps `nil` |
| D9 (`covers`, agreed → now) | A→B, B→A, A→E, E→A, E→B, B→E, A→A, C→C | false, true, false, false, false, true, true, true |
| D10 (`hasLinks`, P9.1) | D1; D1 with every `syncHere` false; that with `3l2y`'s `localLink` null too; D5's group-space key alone, its entry `syncHere: true` | `did:plc:abc` true, `did:plc:bob` false; still true (`3l2y`'s `localLink`); false; `did:plc:bob` true, `did:plc:abc` false |

**Review**: Q1 trackers `["Water", "steps", "Äpfel"]` (all here) sort by
`jsLocaleCompare` as `Äpfel, steps, Water`; Q2 a record link not in the
device state lands in `elsewhere`.

### 9.7 App-side glue (app target, Apple-only)

| File | Job |
|---|---|
| `Platform/Health/HealthAccessProbe.swift` | `nonisolated struct HealthAccessProbe: HealthAccess` (§9.4): `isAvailable()` (`isHealthDataAvailable()`), `requestStatus(read:save:workouts:)` (`statusForAuthorizationRequest(toShare:read:) async throws` over the metrics' types plus, for each `HealthWorkoutReads`, 20 §4's workout read types: the sport's distance type, active energy, a ride's cadence, heart rate, and `HKSeriesType.workoutRoute()` while `route` is true **[unverified]**; a throw → `.unknown`), `saveStatus(_:)` (`authorizationStatus(for:)` of every share type: none → `.notApplicable`; all `.sharingAuthorized` → `.allowed`; else any `.sharingDenied` → `.denied`; else `.notDetermined`), `limitedFrom(_:cal:)` (`earliestAuthorizedSampleDate(for:) async throws` **[27]**; per metric the **latest** boundary across its types, since a day is known only when every type it reads is; then the first whole local day: the boundary's `cal.dayKey` when the boundary is that day's local midnight, else the next day, because HealthKit compares the boundary with each sample's end date and a part day would show a partial total) |
| `Platform/Health/HealthDeviceFileStore.swift` | `nonisolated struct HealthDeviceFileStore: HealthDeviceFile` over `Application Support/health-device.json`: `read()` returns nil when the file is absent and throws when it exists but can't be read; atomic writes (`[.atomic, .completeFileProtectionUntilFirstUserAuthentication]`), `isExcludedFromBackup = true` after each write (an atomic write replaces the file, and Apple notes some operations reset the flag); `moveAside()` renames to `health-device.unreadable.json` |
| `Screens/Health/HealthExplainerView.swift` | the explainer; owns the `@State` trigger and `.healthDataAccessRequest(…)`; completion → `Task { @MainActor in … }` → probe save status and limited dates → `flow.send(.systemFinished(…))` |
| `Platform/Health/HealthLinkRegistry.swift` (20) | `linkedSampleTypes()` reads `HealthDeviceState.linkedMetrics()` from the file synchronously (no `UserDefaults`, no store): every account's links on this device (P9.1), so a sign-out re-registers from what is left |

---

## 10. App Review, privacy label, privacy manifest

### 10.1 What this flow satisfies

| Rule (verbatim source) | How |
|---|---|
| **2.5.1** "HealthKit should be used for health and fitness purposes and integrate with the Health app" and "indicate that integration in their app description" | trackers of steps, sleep, workouts, water, weight; the App Store description names Apple Health (§10.3) |
| **5.1.1(i)** privacy policy: what is collected, uses, retention and deletion, "how a user can revoke consent" | §10.5 adds an Apple Health section |
| **5.1.1(ii)** consent; "an easily accessible and understandable way to withdraw consent"; purpose strings that "clearly and completely describe your use of the data" | per-tracker consent (§4.4), the section's stop (§5), the review screen and *Stop everything* (§6); revised purpose strings (§10.6) |
| **5.1.1(iii)** minimization | only the linked tracker's types, asked when linking (HIG: "Request access to health data only when you need it"); copying past days is opt-in and off |
| **5.1.1(iv)** "not attempt to manipulate, trick, or force people to consent"; alternatives when they decline | Apple Health is optional everywhere; every tracker works by hand; no incentive at consent (§4.4); a refused permission leaves the tracker usable |
| **5.1.2(i)** no sharing "without first obtaining their permission"; "explicit permission" | copying figures into the account happens only after §4.4 on that device, enforced by the gate (§9.5) |
| **5.1.2(ii)** no repurposing | Health data is used only to fill in the tracker it is linked to (§6 fact 1) |
| **5.1.2(vi)** HealthKit data "may not be used for marketing, advertising or use-based data mining" | none; §6 fact 5 |
| **5.1.3(i)** no disclosure for advertising or data mining; "You must disclose the specific health data that you are collecting from the device" | the explainer names the types; §6; the label (§10.4) |
| **5.1.3(ii)** no false data; no personal health information in iCloud | only what the person logs is saved, marked `HKMetadataKeyWasUserEntered` (20 §6.1); never a derived figure; every Health file excluded from backup, `UserDefaults` keys moved into the file (§9.1) |
| HealthKit *Protecting user privacy*: "You must not disclose any information gained through HealthKit to a third party without express permission"; "You must clearly disclose to the user how you and your app will use their HealthKit data" | §4.4, §6 |
| HIG HealthKit: descriptive purpose strings; no custom screens that replicate the permission screen; manage sharing through Settings | §10.6; the app's controls are about the tracker (§2.1); Settings is named as the only place to change permission (§6) |
| HIG Privacy, *Pre-alert screens*: one button, `Continue`, no way out before the alert | §4.5 |
| iOS 27 (release note 172310874): limited or full history | §4.5 history line, §4.7, §5.2, §7 grid rule; never a zero for an unknown day |
| 5.1.1(iii) and 5.1.2(i) for workouts and routes | the route type is asked for only while a tracker's routes are on, the heart rate type only while a heart-rate column is on (C-213); a copy's receipt records what it agreed to put where, and anything wider waits for a new agreement (§2.6); Health heart rate never leaves the device; only a simplified route is ever kept, never the full track (§2.2) |

There is **no section 27** in today's guidelines (the numbered HealthKit
section of the pre-2016 guidelines is gone); the HealthKit rules are 2.5.1,
5.1.1, 5.1.2(vi) and 5.1.3. "27.x" rules are read here as iOS 27's own
HealthKit changes (limited history, menopause types), covered above.

### 10.2 Risks

1. **The third-party rule** ("Even with permission, you can only share
   information to a third party if they also provide a health or fitness
   service to the user"). A copied figure goes to the person's own PDS host
   and onto a public network that any app reads. The argument for review: the
   PDS is the person's own account storage, the AppView is this app's own
   health-and-fitness service, and the person copies their own figures into
   their own tracker after an explicit, per-tracker, per-device consent that
   says "any app can read them". Unconfirmed (20 §12 item 13). **Fallback:**
   `FeatureFlags.healthCopying = false` removes *Copied into the tracker*
   everywhere (cards, the join consent, the review lines) and the gate holds
   every publish (`copyingOff`); device-only figures and saving keep working;
   the label then lists only what people type.
2. **The pre-alert rule** is written for camera, location and the like
   ("including"); applying it to Apple Health is a choice, kept because a
   reviewer may read it so.
3. **Stand-alone sensitive tiers** may be wider than the owner wants
   (I-42).
4. **The HIG's "Don't confuse people by building additional screens in your
   app that affect the flow of health data"** (HealthKit, *Privacy
   protection*). The link sheet, a tracker's Apple Health section and the
   review screen decide where *this app* puts what it already read, never
   what Apple Health shares: no permission switches, never *Allow*, and
   each points to Settings for the permission (§2.1, §6). A reviewer could
   still read copying as such a screen; the fallback is the same flag.

### 10.3 Review notes to submit (App Store Connect, App Review Information)

**The text to paste is in `docs/ios/app-review.md`,** written from the finished app.
It takes the place of the draft below, which says nothing of how far back a person
chooses to fill a tracker in or of the past workouts they tick, and is wrong on three points: the screen
that explains comes after Create, not before the choice of Steps; a workout's
cadence is copied too; and "daily figures" leaves workouts out.

> This app is a tracker for habits and health, built on the AT Protocol
> (the open network behind Bluesky, which the app calls the Atmosphere): a
> person's trackers are records in their own account. Apple Health is
> optional. A tracker can fill in from Apple Health (for example steps or
> sleep) and can save what the person logs (for example water) to Apple
> Health.
>
> By default, figures read from Apple Health stay on the device: they are
> shown in the app and never sent anywhere. For each tracker, the person can
> choose to copy its daily figures into their account, which makes them
> public data. Before the first copy, the app shows a confirmation that says
> exactly that, and nothing is copied without it. Reproductive health, state
> of mind, heart and blood pressure readings and alcohol can never be copied.
>
> A workout tracker (for example Running) can fill in one row per workout
> from Apple Health: distance, moving time, elevation and calories. Heart
> rate during a workout is shown on the device and never copied. A workout's
> route is read only if the person turns routes on for that tracker, and
> only a simplified line is kept, never the full track: public, with the
> first and last 500 m cut off, or in the person's private space, as they
> chose. The copy confirmation names each of these, and a later setting
> that would copy more waits until the person agrees again.
> The app never saves a figure it worked out into Apple Health, never uses
> Apple Health data for advertising, marketing or analytics, and keeps
> nothing from Apple Health in iCloud.
>
> To see it: sign in with the demo account below, open Trackers, tap New,
> choose From Apple Health, then Steps. The Apple Health request follows a
> screen that explains it. Settings, then Apple Health, lists every linked
> tracker and lets you stop each one or all of them; Apple Health's own
> permission is changed in Settings › Privacy & Security › Health.

Plus: a demo account with a sample tracker of each kind, and a note that the
Simulator has no background delivery (20 §11).

### 10.4 Privacy label and privacy manifest

Apple's definitions (App privacy details): **Collect** is "transmitting data
off the device in a way that allows you and/or your third-party partners to
access it for a period longer than what is necessary to service the
transmitted request in real time"; "Data that is processed only on device is
not collected"; **Health** is "Health and medical data, including but not
limited to data from … HealthKit API … or any other user provided health or
medical data"; **Fitness** is "Fitness and exercise data".

| Situation | Label |
|---|---|
| Device-only figures and saving into Apple Health | not collected (processed on the device) |
| A build that offers copying (even off by default: the label describes the app, and optional disclosure needs collection "only in infrequent cases", which a daily copy is not; Apple adds "data collected on an ongoing basis after an initial request for permission must be disclosed") | **Health** and **Fitness**: Data Linked to You (the DID), purpose App Functionality, not used for tracking |
| Independently of Apple Health: what people type into health trackers (weight, mood, runs) is indexed by the AppView, which this app's developer runs | already "user provided health … data": **Health** and **Fitness**, declared from the first release (00 C-80), and with them **User ID**, **Name**, **Photos or Videos** and **Other User Content**, each Linked, App Functionality. The four others are I-12's first confirmation (default: declare them), which the owner (or counsel) confirms; as built they are declared, and Contacts with them (I-112) |
| Sensitive Info ("pregnancy or childbirth information", …) | not declared: sensitive types never leave the device |
| A build that can write workout routes: Import from a file (12 §7.13, README A5.8), which ships first, or copying (§2.2); routes Public or A private space | **Precise Location**: Data Linked to You, App Functionality, not used for tracking (I-106). A public route reaches the developer's AppView (`sql/026_routes.sql` keeps the polyline), and its points are latitude and longitude at five decimal places (09 `route`, precision 5), which is Apple's Precise Location ("the same or greater resolution as a latitude and longitude with three or more decimal places", App privacy details and the manifest reference, read 2026-12-18). A private route reaches only the person's host, which this app's developer doesn't run. The app is such a build, so it is declared. The web's file import already publishes routes, as the app's writes them (02 `importWorkouts`) |
| A build that offers 14's book and film search (`Find a book`, `Title, author or ISBN`; `Find a film`, `A film’s title`): the words typed go from the device to Bookhive's `buzz.bookhive.searchBooks` or Wikidata's SPARQL endpoint with no account and no key, never through the backend (14 §0 item 7, §2.8) | **Search History** (Apple: "Information about searches performed in the app"): Data Not Linked to You, App Functionality, not used for tracking. This is I-12's third item, declared as built on its default (not linked; §12), the owner's to confirm. The case against declaring it: Apple's third-party partners are those "whose code you’ve added to your app", and Bookhive and Wikidata are services the app calls, not code in it. Not linked: the request carries no account, DID or handle. The policy's *Services we rely on* already says the words go to Bookhive's or Wikidata's search (24 §9.5) |

`Tracker/Resources/PrivacyInfo.xcprivacy`, `NSPrivacyCollectedDataTypes`
(keys verified against Apple's manifest reference). **As built (2026-12-25) all
ten are declared and none waits in a comment**, so an archive can't go out
short of one: Health, Fitness, Purchase History (24 §9.5), User ID, Name,
Contacts (I-112), Photos or Videos, Other User Content and Precise Location,
each Linked, and Search History, which isn't. None is used for tracking; each
purpose is App Functionality. I-12, I-106 and I-112 stay the owner's to
confirm, and an answer against a default takes its dictionary out again. Each
has this shape:

```xml
<dict>
  <key>NSPrivacyCollectedDataType</key><string>NSPrivacyCollectedDataTypeHealth</string>
  <key>NSPrivacyCollectedDataTypeLinked</key><true/>
  <key>NSPrivacyCollectedDataTypeTracking</key><false/>
  <key>NSPrivacyCollectedDataTypePurposes</key>
  <array><string>NSPrivacyCollectedDataTypePurposeAppFunctionality</string></array>
</dict>
```

The widget's manifest is unchanged (the widget reads a local snapshot and
sends nothing). No new required-reason API: `health-device.json` is read
and written without reading its timestamps.

### 10.5 The privacy policy's Apple Health section (5.1.1(i), Apple's "Provide a privacy policy")

**The lines proposed for `src/constants/legal.js` are in `docs/ios/app-review.md`,**
with what they correct here: a figure copied into a private space is never
indexed, so only "the public ones" are in this app's index; and three more
paragraphs, for the reminders made on the device, for the Keychain and what a
sign-out removes, and for the names given to Spotlight and Siri.

It must say, in the policy linked from App Store Connect and from Settings
(13): which Apple Health types the app can read and save; that figures stay
on the device unless the person copies a tracker's figures into their
account, and that copied figures are public data in the Atmosphere (or in a
space the host and members' apps can read, not encrypted); that some types
never leave the device; that nothing from Apple Health is used for ads,
marketing or data mining, sold, or stored in iCloud; how to stop (a tracker's
settings, Settings › Apple Health, Stop everything) and how to take away
Apple Health's permission (Settings › Privacy & Security › Health); and how
copied entries are deleted (§4.3, or deleting the tracker), with the honest
limit that other apps may keep what they already read. Apple points to the
ONC's Personal Health Record model notice as a plain-language template.
Since Phase 8 it must also say how workouts and routes from Apple Health
are handled (§2.2, §2.6).

**What the web's page says today** (#168: `src/constants/legal.js`'s
`PRIVACY`, drawn at `/privacy` by `src/screens/legal/LegalPage.jsx`, public
signed out; quoted at `ddecb23`, and every quoted sentence is the same at
`2ac5180` and at `7ad3c23`, main, checked 2026-12-17; the short version,
*Keeping data out of public view* and *Index* items below re-quoted from the
2026-12-27 rewrite). It names neither Apple
Health nor HealthKit. What it already says
that an Apple Health section builds on:

- The short version: `**A private space** keeps a tracker off the public
  network. Only the people in the space can ask for it. You can keep single
  columns and workout routes there too. It isn’t encrypted: …`, and
  `Workout routes are off unless you turn them on, and a public route stays
  public.`
- *Keeping data out of public view*: `… Only a space’s members can read
  what’s in it, and none of it goes into our index of public records. **It
  isn’t encrypted.** Your account host, each member’s account host, and any
  app a member signs in to can read it. …`, and the
  *Columns* item: `… A private column’s values are saved in a separate
  record in your personal space, and the public entry leaves them out. Off
  your profile values stay in the public record but are kept out of feeds,
  profiles, posts and share images.`
- *Location*: `Workout routes are off unless you turn them on for a
  tracker. When you do, you choose Public or A private space.`; *Public*:
  `a simplified line of the route is saved with the entry, with the first
  and last 500 metres cut off so it doesn’t show where you started and
  finished. **A public route is public for good once saved.** …`; *A
  private space*: `the route is saved only in your personal space and
  never reaches our index.`; *Importing files*: `… The full track is never
  uploaded or kept.`
- *Health and fitness figures*: `Workout trackers can record heart rate,
  calories, cadence and similar figures, and you can track anything else
  you like, such as sleep or mood. These are saved like any other entry, so
  they’re public unless you put them in a private column or a private
  space. We use them only to run {app}, such as showing them to you and to
  people who can see them, and we never sell them.`
- *What our server keeps*, *Index of public records*: `… we keep a copy of
  the public {app} records published on the network, including ones set to
  “Off your profile”. … Nothing kept in a private space is in the index. …`
- *On your device*: only the browser's storage, and since `2ac5180` (P9.1)
  the accounts it has signed in with: `**Accounts on this device.** The
  browser also lists the accounts you’ve signed in with on it (each one’s
  handle, name and picture, all public, and when it was last used there),
  …`; *Services we rely on*: no Apple Health (it also names `Apple’s App
  Store`, for support in the iOS app, 24, and Bookhive and Wikidata, for
  Books' and Films' searches, 14).

**What F7.3 must add** (a web change, for the owner: it goes into
`legal.js` in its own block format, with `POLICY_DATE` moved on, before an
iOS build with Apple Health goes to review). A draft in that format, every
sentence matching this file's rules:

```js
// PRIVACY, the short version: one more item
'On iPhone and iPad, Apple Health is optional. What the app reads from it stays on your device unless you choose to copy a tracker’s figures into your account.',

// PRIVACY: a new section after 'Health and fitness figures'
['h', 'Apple Health'],
['p', 'On iPhone and iPad, a tracker can fill in from Apple Health, and can save what you log in it to Apple Health. Apple Health asks you first, type by type, and only your device’s settings can change what it allows.'],
['ul', [
  '**What it reads:** only the types you link to a tracker, such as steps, sleep, weight, water or your workouts, and only to fill that tracker in.',
  '**On your device by default:** what the app reads from Apple Health is shown on that device and isn’t sent to us or to your account.',
  '**Copying, only if you choose:** for each tracker, you can choose to copy its figures from Apple Health into your account. Copied figures are entries like any other: public records kept off your profile and the feeds, or kept in a private space where the tracker, a column or its routes are. Our index of public records includes them, challenges you join can count them, and anyone who opens the tracker can see figures worked out from them, such as this week’s distance.',
  '**Always on your device:** reproductive health, state of mind, heart and blood pressure readings, alcohol, and your heart rate during workouts are never copied into your account or sent to us.',
  '**Workout routes:** the app reads a workout’s route only if you turn routes on for that tracker, and copies it only as you chose there: a simplified line that is public for good once saved, or kept in your private space. The full track is never uploaded or kept.',
  '**Saving to Apple Health:** if you turn it on for a tracker, what you log there is saved to Apple Health too. The app never saves a figure it worked out.',
  '**What we never do:** use Apple Health data for ads, marketing or data mining, sell it, or keep it in iCloud.',
  '**Stopping:** stop a tracker in its settings, or stop everything in the app’s Settings under Apple Health. You choose whether copied entries are kept or deleted, and apps that already read them may keep a copy. To take away Apple Health’s permission, use Settings › Privacy & Security › Health on your device.',
]],

// PRIVACY, 'On your device': one more paragraph
['p', 'On iPhone and iPad, the app keeps what it reads from Apple Health, and which trackers use it, in its own storage on that device, never in iCloud or a device backup. Signing out of an account there removes what it keeps for that account.'],

// PRIVACY, 'Services we rely on': one more item
'**Apple Health** on your iPhone or iPad, only if you link a tracker to it. It stays on your device, and Apple’s privacy policy covers it.',
```

Every fact there is this file's: §2.2 and §2.6 (where figures, columns
and routes go, heart rate), §2.3 (the sensitive types), §6's facts, §9.1
(storage outside backups; sign-out clears it, C-47). The owner reviews it
as the page's own comment asks. The `Settings ›` path is
`HealthWords.settingsPath`, **[unverified on iOS 27 labels]** as there.

**I-48's default URL is real now.** I-48's default is "a privacy policy
page the owner publishes, at `{TRACKER_WEB_APP_URL}/privacy` once it
exists". It exists: `PRIVACY_PATH = '/privacy'`, public signed out, and
already named as the OAuth client's `policy_uri` (`backend/lib/config.js`
`legalUris`). So `TRACKER_PRIVACY_POLICY_URL` can be set to it now, and
F7.3's check becomes "the page has its Apple Health section", not "the
page exists". `/terms` (`TERMS_PATH`, the client's `tos_uri`) exists too;
I-48 keeps Apple's standard EULA as `TRACKER_TERMS_URL`'s default, which
the owner may now prefer to change (a note for 00, not a new question).

### 10.6 Purpose strings (replace 20 §2 and 00 §1.3 edit 5)

| Key | New text | Why |
|---|---|---|
| `NSHealthShareUsageDescription` | `Reads the Apple Health data you link to a tracker, such as steps, sleep or a run and its route, so that tracker fills in on its own. What it reads stays on this device unless you choose to copy it into your account.` | "clearly and completely describe your use": the app can copy into the person's account, so the string says so, in the UI's word (*copy*, not *publish*); a route is location data, so it is named (Phase 8) |
| `NSHealthUpdateUsageDescription` | `Saves what you log in a linked tracker, such as water or weight, to Apple Health.` | mood is no longer saved in v1 (§2.3) |

---

## 11. Changes to other files (not edited here)

### 11.1 `00-conventions.md`

Until 00 is edited, a builder applies these as if they were in it. (00's
own precedence line says 00 wins over every port spec, so a builder who
finds 00 unedited copies these into 00 before K2.10 starts, rather than
leaving two binding texts that disagree.)

- **Header**: "Owner questions still open are in §8 (I-1 … I-41)" becomes
  "(I-1 … I-46)", and the precedence line names `25-health-opt-in.md`
  among the port specs.
- **§1.1 tree**: `Tracker/Screens/` gains `Health/` (owner 25).
- **§3 preamble and §6.1**: `HealthDeviceStore` joins the classes another
  module constructs (explicit `public init`) and the explicitly
  `@MainActor` TrackerKit types.
- **§1.3 edit 5 and §2's two purpose-string rows**: §10.6's text.
- **§2**: the row *App sandbox defaults (Health only)* becomes "none: the
  Health device state is `Application Support/health-device.json` (C-88)";
  the *Health files* row adds `health-device.json` (`HealthDeviceFileStore`,
  same protection and backup exclusion); the *Privacy manifests* row's
  `NSPrivacyCollectedDataTypes` follows §10.4 (not "empty until I-12").
- **§3.9**: the last sentence becomes "Health keys are neither
  `KeyValueStore` keys nor `UserDefaults`: they live in
  `health-device.json` in the app sandbox (C-88)."
- **§3.14**: `TrackerSettingsSection` gains `case health` (native-only:
  `RouteParser` accepts `…/edit/health` in the app; the web has no such
  section); `AppRoute` gains `case appleHealth` (native-only, like
  `acknowledgements`); 05's `KindID` gains `case health` (`?kind=health`).
- **§3.15**: `AppContainer` gains `let healthDevice: HealthDeviceStore`
  (built before `store`; `TrackerStore` takes `healthDevice:` beside
  `health:`).
- **§3.16**: rows for `HealthPolicy`, `HealthPresets`, `HealthGate`,
  `HealthLinkFlow`, `HealthDeviceStore` (owner 25, the §4.1 files below).
- **§3.17**: `HealthOverlay` gains `public private(set) var knownFrom:
  [String: String]` (tracker URI → the first day Apple Health shares) and
  `replace(trackerURI:entries:knownFrom:)`. The reader rule becomes §9.5
  step 3 (for trackers this device reads, stored entries with each stored
  `auto` entry replaced by the overlay entry of its rkey, plus unmatched
  overlay entries, never over a stored manual entry; stored entries
  otherwise). New selector
  `glanceEntriesByTracker` (effective entries minus overlay entries of links
  where `HealthGate.onGlanceSurfaces` is false), read by
  `WidgetSnapshot.build`, every intent, Spotlight and the Live Activity
  instead of `effectiveEntriesByTracker`. New TrackerKit protocol
  `HealthAccess` (§9.4's declaration: `isAvailable()`,
  `requestStatus(read:save:) async`, `saveStatus(_:)`,
  `limitedFrom(_:cal:) async`), implemented by the app's
  `HealthAccessProbe`.
- **§4.1 rows** (TrackerKit, owner 25):

  | Canonical path | Contents | Owner |
  |---|---|---|
  | `Util/Health/HealthPolicy.swift` | `HealthTier`, `HealthFlags`, `HealthPresetGroup`, `HealthPreset`, `HealthPolicy`, `HealthPresets` | 25 |
  | `Util/Health/HealthConsent.swift` | `HealthWhere`, `HealthRepo`, `ConsentOrigin`, `HealthChoice`, `CopyConsent`, `HealthReceipt`, `HealthDeviceEntry`, `HealthDeviceState` | 25 |
  | `Util/Health/HealthGate.swift` | `HealthLinkSource`, `DeviceWord`, `HealthRequestStatus`, `HealthSaveStatus`, `HealthTrackerFacts`, `HealthDeviceFacts`, `HoldReason`, `PublishMode`, `ReadDecision`, `SaveDecision`, `PublishDecision`, `FiguresWhere`, `SavingState`, `HealthLinkSummary`, `HealthActiveLink`, `HealthOffer`, `HealthLinkState`, `HealthGate` | 25 |
  | `Util/Health/HealthAccess.swift` | `HealthAccess` protocol | 25 |
  | `Util/Health/HealthLinkFlow.swift` | `HealthLinkFlow`, `HealthFlowEvent`, `HealthSystemResult`, `HealthOutcome`, `HealthApply`, `HealthFlowEffect` | 25 |
  | `Util/Health/HealthJoinConsent.swift` | `CheckboxWords`, `HealthJoinConsent` | 25 |
  | `Util/Health/HealthReview.swift` | `HealthReview` | 25 |
  | `Util/Health/HealthWords.swift` | `HealthWords` (every string of 25) | 25 |
  | `Store/HealthDeviceStore.swift` | `HealthDeviceFile`, `HealthDeviceStore` | 25 (02's small-store pattern) |

  and the existing row `Util/Health/HealthMetric.swift` (owner 20) adds
  `isWritable` and `HealthMapping` (20 §9's table as data: substrate,
  input, aggregation, unit choices and scale per preset; §11.2).

- **§4.3 rows** (app):

  | Canonical path | Contents | Owner |
  |---|---|---|
  | `Tracker/Screens/Health/` | `HealthLinkSheet.swift`, `HealthLinkViewModel.swift`, `HealthChooseStep.swift`, `HealthStopStep.swift`, `HealthCopyStep.swift`, `HealthExplainerView.swift`, `HealthOutcomeView.swift`, `HealthPresetPicker.swift`, `HealthDestinationChoice.swift`, `AppleHealthView.swift`, `AppleHealthViewModel.swift` | 25 |
  | `Tracker/Screens/TrackerSettings/HealthSection.swift` | the section of §5 (was owner 20); `LinkHealthButton.swift` is removed | 25 |
  | `Tracker/Screens/Onboarding/HealthStepView.swift` | the first-run step of §3.1 (11's flow) | 25 |
  | `Tracker/Screens/Challenge/HealthJoinConsentView.swift` | the card part of §3.5, used by 13's `JoinChallengeSheet` | 25 |
  | `Tracker/Platform/Health/HealthAccessProbe.swift`, `HealthDeviceFileStore.swift` | §9.7 | 25 |

  New tracker uses `HealthPresetPicker` in `DetailsStepView` and
  `HealthDestinationChoice` in `WhoStepView` (12's files).
- **§4.6**: `Tests/TrackerKitTests/Health/` gains `HealthConsentTests`
  (suites `HealthPolicyTests`, `HealthGateTests`, `HealthLinkFlowTests`,
  `HealthWordsTests`, `HealthDeviceStateTests`, `HealthReviewTests`,
  `HealthJoinConsentTests`; §9.6), owner 25; `Store/` gains
  `HealthDeviceStoreTests` (25) and `HealthOverlayTests` asserts the new
  merge rule (copied days never counted twice).
- **§5 renames**: 20 `LinkHealthButton` → `HealthLinkSheet` +
  `HealthExplainerView`; 20 `HealthLinkRegistry`'s `UserDefaults` keys →
  `HealthDeviceState.linkedMetrics()`; 12 §12.2 `Read from Health` / `Save to
  Health` → `Fill it in from Apple Health` / `Save what you log here to Apple
  Health`; 13 §7.9's proposed `Publish my daily {km} from Apple Health to my
  public record so it counts.` → §3.5's words.
- **§7 amended**:
  - **C-8**: the lens gains `publishFrom`; sensitive links never go in the
    record (device-local, §9.3); `Connections.logsItself` reads the
    effective link (record or device); a `both` input on the syncing device
    with saving allowed goes to `HealthSource.save` instead of being refused
    (§9.5 step 8); copied entries are written `visibility: "unlisted"`.
  - **C-47**: `StoreSignOut` also removes this DID's Health device entries
    and calls the app's Health stop (observers, background delivery, and
    anchors and hashes when no account here has a link). With several
    accounts (P9.1, agreeing with 20's C-216), it runs through
    `StoreSignOut.leaving(did, why)` (02 §3.10): `.switched` removes and
    stops nothing; `.signedOut` and `.forgotten` remove that DID's device
    entries (`HealthDeviceStore.removeAll(did:)`), its overlay rows
    (`HealthOverlay.removeAll(did:)`, never `removeAll()`) and its workout
    ledger entries, then re-register the observers for the types other
    accounts here still link; anchors and hashes go only when none does.
  - **C-66**: `syncHere` lives in `health-device.json`, not `UserDefaults`.
  - **C-80**: the label and manifest declare Health and Fitness now
    (§10.4), not "only when I-12's publish path ships".
  - **C-81**: the merge rule is §9.5 step 3.
- **§7 new**:
  - **C-83 Sensitive tier.** `HealthPolicy`'s allow-list decides; every
    other metric is read-only, device-only, never saved, its link device-local
    (§2.3).
  - **C-84 Consent gate.** `HealthGate` runs before every read, save and
    publish, the drain re-checks puts at flush, and stopping purges queued
    puts (§9.5).
  - **C-85 Glance surfaces.** Widgets, controls, the Live Activity,
    Spotlight and intents read `glanceEntriesByTracker` (§3.6).
  - **C-86 Copies never carry a link.** `copyTracker`, `TrackThisToo.copy`
    and Discover saves strip `health`; challenge templates never carry it
    (the `TEMPLATE_KEYS` whitelist); onboarding presets carry none of their
    own, and only first run's Health step adds a link (§3.1, §7).
  - **C-87 Leaving the device.** Posts and exports consult
    `HealthGate.mayLeaveDevice`; export reads stored entries only (§7).
  - **C-88 Health device file.** `health-device.json` holds `syncHere`,
    each link's `metric` (the launch read), receipts, `limitedFrom` and
    sensitive links, out of every backup; it is never overwritten after a
    failed read (§9.1, §9.2).
- **§8**:
  - **I-12** becomes: "**Decided 2026-10-20 (owner): a clear opt-in flow,
    specified in 25.** Figures from Apple Health stay on the device by
    default; a tracker's figures are copied into the account only after the
    per-tracker, per-device confirmation (25 §4.4), kept as a receipt and
    enforced by `HealthGate` before every publish (C-84); copied entries are
    written Off your profile; copying earlier days is opt-in; sensitive
    types (25 §2.3) are read-only, never copied and never saved, and their
    link stays on the device (C-83); stopping keeps data unless the person
    deletes it, with counts; the Apple Health screen lists every link and
    points to Settings for the permission; `FeatureFlags.healthCopying` is
    the App Review fallback; the label declares Health and Fitness (25
    §10.4). Touches 01, 02, 05, 06, 10, 11, 12, 13, 20, 21."
  - **I-13** default amended: "the off-lexicon `health` key for everyday
    types (+ `publishFrom`); device-local only for sensitive types (25 §9.3)."
  - **I-16**: add "11 §14's `From Health` check-in pick is dropped (25 §7)."
  - **New I-42 to I-46** (§12; renumber if another session adds items
    first, for example a StoreKit spec answering I-6; the same holds for
    C-83 to C-88).

### 11.2 `20-healthkit.md`

- §0 item 6 and §8: superseded by this file (I-12 decided); keep §8's quotes.
- §2 Info.plist: the purpose strings of §10.6.
- §4 "Rules that shape the UX" and the `LinkHealthButton` sketch: replaced by
  §4 here (`HealthLinkSheet`, `HealthExplainerView`); `requestAccess` stays
  as the non-UI path (first run's combined request uses the modifier too).
- §4 `HealthMetric` (TrackerKit half): expose `isWritable` (non-empty share
  types) for `HealthPolicy.maySave`, and add `HealthMapping`, §9's table as
  data (per preset: substrate, input, aggregation, the unit choices and
  scale), which New tracker, `HealthPresets.candidates(for:)` and first run
  read. 20 has only the prose table today; no type of that name exists yet.
- §5.4 `HealthLinkRegistry`: reads the device file (`linkedMetrics()`),
  not `UserDefaults`.
- §7: every read, save and publish passes `HealthGate` (§9.5); copied
  entries are written `visibility: "unlisted"`; forward copies start at
  each device's consent day (`publishFrom` on the device that turned
  copying on); 26's job copies the past in `.copyPast` mode; `limitedFrom` is the
  first whole known day (§9.7).
- §7.4: unlink and delete offer §4.3's choices; "keep the tracker entry"
  (I-15) also governs copied entries.
- §7.5: per-device sync and take-over per §3.7.
- §9: sensitive rows become direction R only (blood pressure, daily mood,
  menstrual flow, menopausal state, alcoholic drinks, resting HR, HRV); the
  first-run presets of §3.1 exist in `HealthMapping`.
- §10: add `publishFrom`; the sensitive-link exception (§9.3).

### 11.3 `12-screens-trackers.md`

§10.1 (the `health` section in the list and titles), §10.5 (*How it's
logged* and unit locks of §5.1), §10.8 (the Bluesky reason lines of §7),
§10.10 (export note, delete checkbox, duplicate toast), §11.1 (`kind:
.health`, `?kind=health`), §11.3 (the *From Apple Health* card), §11.4
(the *What it reads* form, the unit default, a sensitive preset's unnamed
start and its note), §11.5 (step 4's *Where its figures go*, the blocked
check-in sentence, and nothing chosen for who can see it, D-35), §11.6 (the preview line), §11.7 (the create
order of §3.2), §7.3.2 (the *Its figures* about row), §12.2 and §12.4
(superseded).

### 11.4 `13-screens-social-you.md`

§7.9 (the join card rules of §3.5, replacing the proposal), §11.2 (the
`appleHealth` row), §12.10 (the sign-out line of §7, before the carry-on
line, C-236), §18 (HealthKit row
superseded), §1.2 routes (`AppRoute.appleHealth`), and
`TrackThisToo.copy` (13's file, `Screens/Friends/TrackThisToo.swift`)
strips `health` from the record it copies.

### 11.5 Others

- **11**: §9 the conditional `health` step (§3.1); §9.3 `joinSentence`
  with Health-filled picks; §14 drop the `From Health: {71.4 kg}` pick.
- **10**: `PrivacyNote(kind: .device)` (icon `iphone`/`ipad`, sentence as
  given); `ConceptIcon.health` (SF Symbol `heart.text.square` **[unverified
  name]**), distinct from the like `heart`; §10's string list gains none (the
  words are `HealthWords`).
- **21**: widgets, controls, the Live Activity, Spotlight and every intent
  read `glanceEntriesByTracker`; the dialog `{name} shows its figures only in
  the app.`; the `logsItself` refusal with `Apple Health`.
- **02**: `TrackerStore+Health` per §9.5; `Outbox.removeQueued(where:)
  throws` (new beside `delete(key:)`); the drain re-check; `copyTracker`
  strips `health`; `TrackerStore` takes `healthDevice`; `StoreSignOut`
  clears this DID's device entries (by record DID, §9.2) and calls the
  app's Health stop, both through Health's row of the account-change hub
  at `leaving` (02 §3.10, C-129, set by `AppContainer.live()`) for
  `.signedOut` and `.forgotten`, never
  `.switched` (P9.1, §7); a load that brings a changed record `health`
  refreshes the device entry's mirrored `metric`.
- **05**: `KindID.health`; `TrackerSettings` locks while linked;
  `seedOnboarding`'s presets carry no `health` of their own (only first
  run's Health step adds one, §3.1); `YouSettings.signOutMessage` gains the
  Health line, after the device line and before `carryOnWords(next)`, which
  stays last (`signOutMessage(_ pending: Int, _ hasDevice: Bool, hasHealth:
  Bool = false, next: AccountEntry? = nil)`, the caller passing
  `healthDevice.state.hasLinks(did:)` for the account signing out; C-236);
  `FirstRun.joinSentence` treats Health-filled picks like
  connected ones (`left`), with the singular and plural words of §3.1;
  `Connections.logsItself` reads the effective link (record or device).
  05 declares all of these in its §3.3a (`KindID.health`,
  `TrackerForm.healthLocks(_:device:)`, `Connections.logsItself(_:device:)`,
  `FirstRun.planCheckins(_:times:healthFilled:)` and `CheckinPlan.filled`);
  this file keeps the rules and the words (settled by the fold).
- **06**: `ShareCompose` and `ShareText` consult `HealthGate.mayLeaveDevice`;
  the challenge template builder needs no change (`TEMPLATE_KEYS` is a
  whitelist that never carries `health`), and a test pins that.
- **01**: the `HealthLink` lens gains `publishFrom`; `FeatureFlags` gains
  `healthCopying = true`.

### 11.6 `docs/ios/README.md`

- **K2.10** (new, last item of Phase 2, after K2.9): the Health opt-in core
  in TrackerKit: `HealthPolicy`, `HealthConsent`, `HealthGate`,
  `HealthAccess`, `HealthLinkFlow`, `HealthJoinConsent`, `HealthReview`,
  `HealthWords`, with §9.6's vectors; also 20's pure files (`HealthMetric`
  ids with `isWritable` and the new `HealthMapping`, `HealthSyncID`,
  `Intervals`, `MoodMapping`, `HealthDayValue`) so the gate is tested on
  Linux (25 §2, §9.4, §9.6; 20 §4, §9, §11).
- **K3.7** (amended): add `HealthDeviceStore` over an injected
  `HealthDeviceFile`, the gated `TrackerStore+Health` path, the merge rule,
  `glanceEntriesByTracker`, the drain re-check and the purge on stop (25
  §9.5; 00 §3.17 as changed in 25 §11.1).
- **N6.3** splits in two:
  - **N6.3a** the HealthKit engine (20 §2–§9, §11) behind `HealthGate`,
    plus `HealthAccessProbe` and `HealthDeviceFileStore` (25 §9.7).
  - **N6.3b** the opt-in flow screens: the link sheet (choose, stop, copy,
    explainer, Apple's sheet, outcome), the tracker's Apple Health section,
    the Apple Health screen and its Settings and You rows, the New tracker
    kind and step-4 destination, the first-run step, the join consent, and
    §7's other surfaces; both themes, iPhone and iPad, VoiceOver per §8;
    §12's device checks logged (25 §2–§8, §12). After A5.5, A5.9, A5.10,
    A5.13, A5.15 and N6.3a.
- **F7.3** (amended): the review notes of 25 §10.3, the privacy policy's
  Apple Health section (§10.5), the label and `PrivacyInfo.xcprivacy` of
  §10.4, the purpose strings of §10.6.
- *Decisions for the owner*: the I-12/I-13 bullet becomes "decided
  2026-10-20: a clear opt-in flow (25)"; the *Known risks* line on App Review
  points to 25 §10.2 and its fallback flag.

### 11.7 Phase 8 additions (2026-12-16)

The items the 2026-12-16 update needs elsewhere; the update log's *For 00
and the README* lists the rulings and owner questions.

- **00**: `Util/Health/HealthCopyScope.swift` (owner 25) joins the Health
  files; `HoldReason` gains `widened` and `notReader`; I-48's default URL
  exists (§10.5). 20 adds `health-workouts.json` to §2's Health files row.
- **02**: every path that writes or sends a row starts from the stored
  rows (`entriesByTracker`), never the view (C-231);
  `glanceEntriesByTracker` drops the overlay's Health `hr` and `hrMax`
  cells and its routes; the purge on stop and the drain re-check are
  scoped to `origin: "health"` ops and take a row's part op with its
  entry (C-210); *Delete them* on a workout tracker deletes the rows
  in `ledger.copied` through `deleteRow`.
- **11**: the workout card's Same again starts from a stored row
  (C-231); a check-in reads stored rows only (C-214).
- **12**: New tracker's *From Apple Health* gains the six workout presets
  (§2.5, §3.2), the Measures row and the open Unit pin (C-212),
  `CheckinChoice` open for a workout preset; Details' `Sport` locks while
  linked (I-103); the settings Save opens the link sheet with origin
  `.scope` (C-233); the log sheet's and History's edit carry the
  heart-rate note (§7).
- **13**: the Join card's Health checkbox only where a board reads stored
  entries (C-234); *Your data* and Export read stored rows only.
- **20**: `HealthAccess.requestStatus` and the flow's `requestAccess` carry
  `HealthWorkoutReads`, which the app maps to 20 §4's workout read types
  (C-235); the gate's facts take `HealthWorkouts.reader`; I-105
  is settled in 26, whose §3.6 adds to §7.6 plan step 3.
- **21**: widgets, controls and intents read `glanceEntriesByTracker`, so
  no Health heart rate and no overlay route reach them (§3.6).
- **docs/ios/README.md**: K2.10 adds `HealthCopyScope` and §9.6's new
  vectors (P21–P29, R6–R9, T10–T12, F13–F18, W14–W22, D7–D9); N6.3b adds
  the workout presets, the copy confirmation's workout lines, origin
  `.scope`, the `widened` and `otherReader` section states, and §12 items
  9 to 11; F7.3 adds the privacy page's Apple Health section (§10.5, a web
  change) and Precise Location on the label (§10.4, I-106).

---

## 12. Device checks and open questions

**Answered on iOS 27.2 simulators, 2026-12-23 to 24:** 1 `Settings › Privacy &
Security › Health` is right, and lists the app · 2 no Health row in the app's own
page in Settings, so no button · 3 and 8 the words are `Past 30 Days and Future
Data` and `All Recorded Data and Future Data`, and the boundary is the moment of the
grant less 30 days, so `limitedFrom` is the next day · 5 yes, an app asked to save
and never to read reads its own samples · 6 yes on both, as a sheet over ours · 7
Apple's sheet still offers Don't Allow after the explainer · 9 the route type has a
row of its own and needs no location permission · 10 Apple's sheet comes for the new
type alone · 11 yes, so a column needs no request for its figure (I-123). **Left:**
4, which needs two devices, and the scrub gesture of 7 under VoiceOver itself.

The checks as they were set (N6.3b):

1. The exact Settings path words on iOS 27 (`Settings › Privacy & Security ›
   Health › {app}`; Apple's security guide of January 2026 says `Settings >
   Health > Data Access & Devices`; the iOS 27 User Guide documents the
   Health app route). Change `HealthWords.settingsPath` only.
2. Whether `UIApplication.openSettingsURLString` shows a Health row for the
   app on iOS 27 (forum 842499 says no). If it does, the review screen may
   add an `Open Settings` button; until then, no button.
3. The limited-history choices' wording (a developer reports "Past 30 Days
   and Future Data" / "All Recorded Data and Future Data") and that
   `earliestAuthorizedSampleDate(for:)` returns the window start.
4. That a query for samples by the tracker metadata key counts samples this
   app saved on another device, and that `deleteObjects(of:predicate:)`
   removes them (the §4.3 counts).
5. That an app can read its own samples with read never requested
   (save-only links counting what they saved). Apple's
   `authorizationStatus(for:)` page covers the denied case ("If your app is
   given share permission but not read permission, you see only the data
   that your app has written to the store"); check the never-asked case.
6. That `healthDataAccessRequest` presents over a sheet that has
   `interactiveDismissDisabled(true)`, on iPhone and on an iPad with two
   windows.
7. That VoiceOver's escape (two-finger scrub) can't close the explainer
   with `interactiveDismissDisabled(true)` plus `.accessibilityAction(.escape) {}`
   (§8), and that Apple's sheet still offers *Don't Allow* when it follows.
8. Where the limited-history boundary falls in the day (local midnight or
   the moment of the grant), which decides whether `limitedFrom` is the
   boundary's day or the next (§9.7).
9. Workout routes: whether Apple's sheet lists the route type on its own
   row, whether reading `HKSeriesType.workoutRoute()` needs a Core Location
   permission or a location purpose string (20 §12 item 17), and whether
   the explainer's route line still describes what the sheet shows.
10. Asking again later: after the workout type was granted, whether a
    request naming only the heart rate or the route type shows Apple's
    sheet with only that type (origin `.scope`, §4.1), and what
    `statusForAuthorizationRequest` returns for it before and after.
11. Whether `HKWorkout.statistics(for:)` gives a figure for a type the app
    may not read (20 §4): if it does, turning a column on needs no request,
    and §3.3's continuation opens only for the copy step.

Owner questions (the build uses each default until answered):

- **I-42 Which types are sensitive.** Options: §2.3's tiers; only I-12's
  and 20 §8's lists (reproductive health, medications, sexual activity,
  state of mind, assessments); move heart, blood pressure or alcohol to
  everyday; or let sensitive figures be copied into a personal space only
  (I-12's earlier default, where Spaces work, with `notEncrypted` beside
  it). **Default: §2.3 (device only, no space).**
- **I-43 XP for copied Health figures.** Copied entries are `auto` entries,
  which score XP like connection entries in `utils/leveling.js` and
  `trackerapp_levels`; overlay figures score nothing. Options: keep parity;
  exclude Health-derived entries in both (a SQL and JS change). **Default:
  keep parity, and never mention XP, levels or badges where consent is
  asked.**
- **I-44 Copied figures always Off your profile.** Options: write copied
  entries `unlisted` whatever the tracker's visibility; follow the tracker's
  visibility. **Default: always `unlisted`.**
- **I-45 Saving state of mind.** Options: never in v1; allow a mood rating
  logged here to be saved as `HKStateOfMind`, knowing the rating itself is a
  record in the account first. **Default: never in v1.**
- **I-46 A sensitive tracker's public shape.** Its link and figures stay on
  the device, but its record (name, unit, choice words, columns) is public
  data unless it is in a space, and 20 §9's shapes can name what it is.
  Options: §3.2's default (no seeded name, one note, and who can see it
  picked by its owner, D-35); offer sensitive presets only as A private space where Spaces
  work; generic shapes (no words or columns in the record, the device
  supplying them). **Default: §3.2's.**
- **Privacy label now** (I-12's first item). Whether User ID, Name, Photos
  or Videos and Other User Content are declared from the first release
  beside Health and Fitness (which 00 C-80 declares from the first
  release), as §10.4 reads Apple's definitions. **Default: declare them.**
  As built they are in the manifest, on that default.
- **App Review fallback** (I-12's second item). If review objects to
  copying, ship with `FeatureFlags.healthCopying = false`. **Default: submit
  with copying on and §10.3's notes.**
- **Search History on the label** (I-12's third item). Whether 14's book
  and film searches, the words sent from the device to Bookhive's or
  Wikidata's search with no account, count as Search History on the label
  and in the manifest (§10.4). **Default: declare it, not linked, App
  Functionality, not tracking.** As built it is in the manifest, on that default.
- **I-101 What a copy consent covers on a workout tracker** (§2.6).
  (a) The receipt records the copy scope, and a setting that would put
  more into the account holds copying on that device (`widened`) until the
  person agrees again; (b) re-ask only when routes change; (c) no binding:
  the column and routes settings carry their own words, so saving them is
  the consent. **Default (a)**, since a Health link copies unattended, and
  5.1.2(i) asks for permission before each new kind of sharing.
- **I-102 Where a workout tracker links to Apple Health.** (a) The
  six per-sport presets in New tracker's *From Apple Health*, and the
  Apple Health section of any workout tracker; (b) the section only, after
  New tracker's *A workout*. **Default (a).**
- **I-103 A linked workout tracker's sport.** (a) Locked while it
  fills in from Apple Health; (b) editable, re-pointing what it reads and
  which tracker is the reader. **Default (a).**
- **I-104 Metric tiles show copied figures to visitors** (§2.2, §7).
  Since web P8.2 a tracker's page shows its metrics to anyone, worked out
  from all its entries, Off your profile ones included, and a workout
  tracker starts with metrics. (a) Accept it and say so in the copy
  confirmation and the privacy page; (b) a web change so a visitor's tiles
  read only `visibility: public` entries (it would also hide Off your
  profile entries logged by hand); (c) copy a workout tracker's figures
  only into a private space. **Default (a).**
- **I-105 How far back a workout tracker shows and copies.** **Decided
  2026-12-26 (owner): (b), for every tracker that reads, and a list of past
  workouts to tick; `26-health-history.md`.** It was: (a) From
  the day it was linked on this device (20 §7.6 plan step 3), and the copy
  confirmation's box copies only those; (b) a history choice when linking
  (`From today`, `The last 12 months`, `Everything Apple Health shares`)
  kept per device as the window's start (a new `HealthDeviceEntry` field,
  and a change to 20's step 3), with copying history in the foreground.
- **I-106 Precise Location on the privacy label** once a build can
  write a workout's route: Import from a file (12 §7.13, README A5.8),
  which ships first, or copying from Apple Health (§2.2). As built both are
  here, so it is in the manifest. (a) Declare it, Linked, App Functionality;
  (b) not declared, reading a five-decimal polyline as less than precise.
  **Default (a).**
- **I-107 Signing another account out from Accounts when it uses
  Apple Health here** (P9.1, §7). (a) As the web: one press, no question;
  that account's device entries (`syncHere`, receipts, sensitive links)
  are forgotten on this iPhone, its record links stay, so signing back in
  offers `Use Apple Health on this iPhone` and copying asks again; (b) a
  confirm when `hasLinks(did:)` is true, with §7's Health line naming the
  account. **Default (a):** nothing leaves the device and nothing is
  published, and the web forgets that account's check-in times the same
  way. Touches 11 §11.3, which now says so.
- **I-108 Stop everything's toast with several accounts** (P9.1,
  §6). Stop everything stops only the active account's trackers and keeps
  the observers other accounts here need, so `Nothing uses Apple Health
  now.` is false while another account here still links. (a) `None of
  your trackers use Apple Health now.` in every case; (b) the old words
  when no account here links any more (the observers stopped), else
  (a)'s. **Default (a):** one string, true either way. Touches 25 §6
  only.

---

## Sources

Apple (fetched 2026-10-20):

- App Review Guidelines (last updated 16 October 2026): https://developer.apple.com/app-store/review/guidelines/
- App privacy details on the App Store: https://developer.apple.com/app-store/app-privacy-details/
- Describing data use in privacy manifests and `NSPrivacyCollectedDataType`: https://developer.apple.com/documentation/bundleresources/describing-data-use-in-privacy-manifests, https://developer.apple.com/documentation/bundleresources/app-privacy-configuration/nsprivacycollecteddatatypes/nsprivacycollecteddatatype
- HIG, Privacy (Requesting permission, Pre-alert screens): https://developer.apple.com/design/human-interface-guidelines/privacy
- HIG, HealthKit (Privacy protection, Apple Health icon, Editorial guidelines): https://developer.apple.com/design/human-interface-guidelines/healthkit
- HealthKit, Protecting user privacy: https://developer.apple.com/documentation/healthkit/protecting-user-privacy
- HealthKit, Authorizing access to health data (limited history, the SwiftUI modifier, Journal suggestions, Sources tab): https://developer.apple.com/documentation/healthkit/authorizing-access-to-health-data
- `HKHealthStore` topics, `getRequestStatusForAuthorization(toShare:read:completion:)` / `statusForAuthorizationRequest(toShare:read:)`, `getEarliestAuthorizedSampleDate(for:completion:)` / `earliestAuthorizedSampleDate(for:)` (iOS 27.0), `deleteObjects(of:predicate:withCompletion:)` / `deleteObjects(of:predicate:) async throws -> Int`, `disableBackgroundDelivery(for:withCompletion:)`, `disableAllBackgroundDelivery(completion:)` / `disableAllBackgroundDelivery() async throws`, `authorizationStatus(for:)`, `preferredUnits(for:completion:)` (errors before any request), `isHealthDataAvailable()`: https://developer.apple.com/documentation/healthkit/hkhealthstore
- `NSHealthClinicalHealthRecordsShareUsageDescription`, `com.apple.developer.healthkit.access`: https://developer.apple.com/documentation/bundleresources/information-property-list/nshealthclinicalhealthrecordsshareusagedescription, https://developer.apple.com/documentation/bundleresources/entitlements/com.apple.developer.healthkit.access
- Foundation `Locale.measurementSystem` (iOS 16), `URLResourceValues.isExcludedFromBackup`, `NSData.WritingOptions.completeFileProtectionUntilFirstUserAuthentication`; SwiftUI `presentationSizing(_:)` and `.form` (iOS 18), `interactiveDismissDisabled(_:)` (iOS 15), `AccessibilityActionKind.escape` (iOS 13): https://developer.apple.com/documentation/foundation, https://developer.apple.com/documentation/swiftui
- `HKAuthorizationRequestStatus`, `HKError.Code`, `HKCategoryTypeIdentifier` (Reproductive Health topic), `HKQuantityTypeIdentifier` (topics): https://developer.apple.com/documentation/healthkit
- SwiftUI `healthDataAccessRequest(store:shareTypes:readTypes:trigger:completion:)`, `privacySensitive(_:)`; App Intents `IntentAuthenticationPolicy`: https://developer.apple.com/documentation/swiftui, https://developer.apple.com/documentation/appintents
- iOS & iPadOS 27 release notes, HealthKit (172310874, 178532053): https://developer.apple.com/documentation/ios-ipados-release-notes/ios-ipados-27-release-notes
- iPhone User Guide (iOS 27), Share your data in Health: https://support.apple.com/guide/iphone/share-your-health-data-iph5ede58c3d/ios
- Apple Platform Security, Protecting access to user's health data (published 28 January 2026): https://support.apple.com/guide/security/protecting-access-to-users-health-data-sec88be9900f/web

Developer reports (not Apple statements):

- "iOS 27 Health permissions: a reckoning is coming", forum 842499: https://developer.apple.com/forums/thread/842499

No WWDC26 session covers the iOS 27 permission flow (searched; 20 cites
WWDC26 207 for workout zones only).

Repo context: `docs/design/spec.md` §1, §2 (principles 4, 9), §7;
`docs/SPACES.md`; `src/constants/spaces.js` (`SPACE_COPY.notEncrypted`);
`src/utils/firstRunIdeas.js` and `src/constants/onboardingPresets.js` (the
first-run presets' shapes and units); `lexicons/app.ethogram.entry.json`
(`visibility` enum, default `unlisted`; `auto`, `backfill`);
`sql/014_social_graph_engagement.sql` (indexes the entry `visibility` the
feeds filter on); `src/services/feedService.js` and
`src/hooks/usePeopleWeek.js` (the feed and profile reads filter the entry's
`visibility = 'public'` and drop `backfill`); `sql/020_challenge_goal_rework.sql`
and `sql/022_time_substrate.sql`, which re-creates the board (neither
filters `backfill` or visibility); `sql/022`/`sql/023` and
`src/utils/leveling.js` (auto entries score 3 XP, backfill none);
`src/utils/challenge.js` (`TEMPLATE_KEYS`); `src/utils/firstRun.js`
(`joinSentence`, `left`); port files 00, 01, 02, 04, 05, 06, 10, 11, 12,
13, 20, 21, 22.

---

## Verification log

### Author's pass

2026-10-20, Linux session (no Xcode). Every Apple fact above was read from a
primary page fetched that day; claims checked: 41.

- **Confirmed**: the App Review texts quoted in §10.1 (5.1.1(i)–(iv),
  5.1.2(i), (ii), (vi), 5.1.3(i)–(ii), 2.5.1), and that no section 27
  exists; the privacy-label definitions of *collect*, Health, Fitness,
  on-device processing and optional disclosure; the manifest keys
  `NSPrivacyCollectedDataTypeHealth`, `…Fitness`, `…SensitiveInfo`,
  `…Linked`, `…Tracking`, `…PurposeAppFunctionality`; the HIG pre-alert rules
  (one button, `Continue`/`Next`, no way to leave) and the HealthKit HIG
  rules (no replica of the permission screen, manage sharing through
  Settings, *Apple Health* not *HealthKit*, icon rules); *Protecting user
  privacy*'s express-permission and third-party sentences; the limited-
  history behaviour and that `earliestAuthorizedSampleDate(for:)` is iOS
  27.0 with "no entry" for both full and denied access; that a refused read
  returns only the app's own samples; `statusForAuthorizationRequest` and
  `HKAuthorizationRequestStatus` (`.unknown`, `.shouldRequest`,
  `.unnecessary`); that a revoked share permission stops deletes; the
  `HKError.Code` cases used; the Reproductive Health grouping and the 27
  release note's classification of the menopause types; the
  `healthDataAccessRequest` declaration (iOS 17); `privacySensitive(_:)`
  (iOS 15); `IntentAuthenticationPolicy` (iOS 16); the iOS 27 User Guide's
  Health app route; the January 2026 security guide's Settings route.
- **Not confirmed, marked [unverified]**: the iOS 27 Settings path labels;
  whether the app's own Settings page shows Health; the limited-history
  option wording; own-sample counting and deletion across devices; reading
  own samples without a read request; the `heart.text.square` symbol name;
  how App Review treats copying to a public network (§10.2).
- **Checked against the repo**: entries carry `visibility` (default
  `unlisted`), so writing copied figures Off your profile needs no lexicon
  change; feeds filter on it; challenge boards count `backfill` entries; the
  first-run Steps, Sleep, Meditation and Weight presets map to Health
  presets with matching units, while Water (glasses), Coffee (cups), Running
  (km, not walking distance), Workouts (a strength form) and Mood (a check-in
  rating) do not, so they are not offered.
- **Not compiled**: the Swift in §9.4 is declarations only; the pure parts
  are to be built and tested on Linux in K2.10.

### Adversarial pass

2026-10-20, a second Linux session (Swift 6.4.1, no Xcode), against Apple's
DocC JSON (`developer.apple.com/tutorials/data/documentation/…`), the App
Review Guidelines page (footer "Last Updated: October 16, 2026"), the App
privacy details page, the HIG Privacy and HealthKit JSON, the iOS & iPadOS
27 release notes JSON, the iPhone User Guide (iOS 27) and the Apple Platform
Security page, forum 842499 (developer report), a WWDC26 search, the web
app's source, and port files 00, 01, 02, 04, 05, 06, 10, 11, 12, 13, 20, 21
and 22. Swift checks: §9.4's declarations (with stubs for other specs'
types) typecheck under `-swift-version 6` with the package's four upcoming
features; the app-side `nonisolated struct HealthAccessProbe:
HealthAccess` and `HealthDeviceFileStore: HealthDeviceFile` pass `-emit-sil`
with `-default-isolation MainActor`; the revised `HealthDeviceStore` shape
typechecks; `DateFormatter` templates were run for `en_US` and `en_GB`.

**Counts.** 108 claims checked: 26 Apple API names, signatures and
availabilities; 12 App Review citations and their wording; 13 privacy-label,
manifest, HIG, Protecting-user-privacy, User Guide, security-guide and forum
claims; 11 claims about the web app's code and SQL; 31 references to other
port sections (00's sections, C- and I-items, README ids, 01/02/04/05/06/
10/11/12/13/20/21/22); 15 consent-logic, concurrency and copy checks. 47
corrections, below. Server side: this file has no StoreKit, Apple Node
library or new SQL (StoreKit is out of scope, I-6); the SQL it cites was
read, and the one DID mapping it owns (the device file's keys) is
correction 12.

**Confirmed (selection).** `statusForAuthorizationRequest(toShare:read:)
async throws -> HKAuthorizationRequestStatus` (`.unknown`,
`.shouldRequest`, `.unnecessary`); `earliestAuthorizedSampleDate(for:
Set<HKObjectType>) async throws -> [HKObjectType : Date]`, iOS 27.0, no entry
for full or denied access; `authorizationStatus(for:)` is share-only;
`disableAllBackgroundDelivery() async throws`; `deleteObjects(of:predicate:)
async throws -> Int` and "If the user revokes sharing permission … you can
no longer delete those objects"; `isHealthDataAvailable()` true on iPadOS 17+
and false on macOS; `HKError.Code.errorHealthDataRestricted` (MDM) and
`.errorHealthDataUnavailable`; both `healthDataAccessRequest` declarations
(iOS 17, completion on a background queue, "only available if you import both
SwiftUI and HealthKitUI"); `presentationSizing(_:)`/`.form` (iOS 18),
`interactiveDismissDisabled(_:)` (iOS 15), `AccessibilityActionKind.escape`,
`Locale.measurementSystem` (iOS 16), `isExcludedFromBackup`,
`.completeFileProtectionUntilFirstUserAuthentication`,
`HKMetadataKeyWasUserEntered`, `NSHealthClinicalHealthRecordsShareUsageDescription`;
the Reproductive Health topic (menstrual flow through bleeding after
menopause, 16 category types, plus `basalBodyTemperature`), "Vital signs"
and "Alcohol consumption"; release notes 172310874 and 178532053
("classified under Reproductive Health"); every App Review quote in §10.1
and the absence of a section 27; the collect, on-device, Health, Fitness,
Sensitive Info and optional-disclosure definitions; every manifest key used;
the HIG pre-alert and HealthKit rules quoted; *Protecting user privacy*'s
four sentences and the ONC model; the security guide's Settings route; the
entry lexicon's `visibility` (default `unlisted`), `auto` and `backfill`;
`SPACE_COPY.notEncrypted`'s dash; the first-run ideas' shapes and the
`sensitive: 'weight'` flag; auto entries' 3 XP and backfill's none; every
port section the file cites exists and says what it is cited for, except
the corrections below.

**Corrections (old → new).**

1. §2.3 "The owner's list: reproductive health, menopause, medications,
   sexual activity" → those lists are I-12's and 20 §8 item 3's; the owner's
   words (quoted) name no types.
2. §0 item 2 and §2.3 "no record even says the tracker reads them", "the
   tracker record keeps only what the person typed (its name, colour)" → the
   record also keeps the set-up `HealthMapping` seeds (unit, choice words,
   columns), which can name a sensitive type; a sensitive preset now seeds
   no name, shows one note, starts Off your profile (§3.2); new I-46.
3. §3.2 unit "default from `preferredUnits(for:)`" in step 2, before any
   request → Apple: it "returns an authorization not determined error" for a
   type never requested; default from `measurementSystem` unless already
   asked.
4. `HealthMapping` "(owner 20)" cited as 20's → no such type exists in 20 or
   00; it is now a stated addition to 20's `HealthMetric.swift` (§2.5,
   §11.1, §11.2, K2.10).
5. §3.6 refusal `{Steps} fills in from Apple Health, so there’s nothing to
   log by hand.` called "the `logsItself` refusal with source Apple Health"
   → 12 §12.2's sentence is `{name} logs itself from {source}, …`, so
   `{Steps} logs itself from Apple Health, so there’s nothing to log by
   hand.`
6. §7 "the connected sentence `It fills in from Apple Health, so there is
   nothing to post…`" → 12 §10.8's sentence with its source: `It logs
   itself from Apple Health, so there is nothing to post to Bluesky as you
   log.`
7. §6 Stop everything "Apple Health still lists this app until you change
   it in Settings" → Apple lists the app in the Sources tab "even if the
   person didn't allow permission"; now `What Apple Health allows this app
   stays as it is until you change it in …`.
8. §6 Stop everything foot `Keep them` (the body's radio also reads `Keep
   them`) → `Keep using it`.
9. §6 After: `disableAllBackgroundDelivery()` and anchors and hashes deleted
   unconditionally → only when no other account on the device links
   anything, else `disableBackgroundDelivery(for:)` per unused type (sign-out
   already had this rule).
10. §2.4 and §6 `in Apple Health, tap your picture, then Apps` → `tap
    Summary, then your picture or initials, then Apps` (User Guide, iOS 27).
11. §9.2 and §9.4 `linkedMetrics(recordLinks:)` "read synchronously at
    launch" → record links are not loaded at `didFinishLaunching`; each
    device entry mirrors its link's `metric` and `linkedMetrics()` reads the
    file alone (D3).
12. §9.2 "Keyed by tracker AT-URI (which carries the DID); sign-out removes
    the signed-out DID's keys" → a group-space URI's authority is the space
    owner, so removal goes by the record DID read with `SpaceURI` (D5).
13. §9.2 "a missing, unreadable or other-version file reads as empty" with
    write-through → a later write would erase sensitive links and receipts;
    `read()` now throws for an unreadable file, writes are held until
    `reload()`, another version is moved aside, `update` returns whether it
    reached disk and `apply` refuses without it (D6, §9.5 step 7).
14. §9.4 publish gate `day < link.publishFrom ?? copy.from` → a receipt
    older than the record's `publishFrom` is `staleConsent` (copying turned
    off and on again elsewhere), forward copying starts at this device's
    consent day, and history needs `copyPast` with a `pastFrom` bound
    (P17–P20).
15. §3.5 join: `from` = the challenge's first day, `copyPast = from < today`
    → under the gate the past days were `backfill: false` (earning XP) and
    `copyPast` had no lower bound; now `from` = the later of today and the
    start, `copyPast` with `pastFrom` = the start, past days `backfill: true`
    (W12).
16. §9.3 "On consent: `publishFrom = from`" (take-overs included) → only
    when copying is turned on; a take-over leaves the record alone, or it
    would stale every other device's receipt.
17. §9.5 step 3 "stored manual entries plus the overlay, the overlay
    replacing any stored `auto` entry" and "C-81's rule … double-counted
    copied days" → the merge is stated exactly, a stored manual day wins over
    an overlay entry of its rkey, and the reason for replacing C-81 is that
    it hid held days (the old rule did not double-count).
18. §9.5 step 1 and the read gate: `skip` → "no query" also for `write`
    links → their own-deletion feed (20 §7.4) still runs.
19. §9.7 `limitedFrom` "the earliest across a preset's types", "mapped to
    day keys" → the latest boundary across its types, then the first whole
    local day (HealthKit compares the boundary with each sample's end date).
20. §9.7 `saveStatus` "all authorized → `.allowed`, any denied → `.denied`"
    → adds `.notApplicable` (no share types) and `.notDetermined`.
21. §9.4 `HealthOffer.none` → `noOffer` (00 §6.4 pitfall 2; swiftc warns
    "assuming you mean 'Optional<HealthOffer>.none'").
22. §9.4 had no declaration of the `HealthAccess` protocol that §9.7 and
    §11.1 use → declared.
23. §9.6 W6 `from 21 Sep`, W11 `from 1 November` under the pinned `en_US`
    locale → `en_US` renders `Sep 21` and `November 1` (checked with
    `DateFormatter` templates).
24. §9.6 vectors: P3 gains `pastFrom`; P17–P20, D5, D6 added; D3's
    signature; W12's expectations follow correction 15.
25. §11.5 "05: `TrackThisToo.copy` … strip `health`" → `TrackThisToo` is
    13's file (§11.4).
26. §11.5 "06: the challenge template builder strips `health`" and "05: …
    challenge-template capture strip `health`" → `TEMPLATE_KEYS` in
    `src/utils/challenge.js` is a whitelist that never carries it; a test
    pins that instead.
27. C-86 "onboarding presets … strip `health`" contradicted §3.1 (first run
    adds `health`) → presets carry none of their own; only first run's
    Health step adds one.
28. §9.1 "the two `UserDefaults.standard` keys of C-66" → C-66 names only
    `health.syncHere`; the keys are 00 §2's and §3.9's.
29. §9.1 "(5.1.3(ii): … an iCloud backup counts)" as if Apple said so →
    quoted rule plus this file's interpretation, as C-18's.
30. §2.2 "(CLAUDE.md, sql/014)" for the feed filter → the filter is in
    `feedService.js` (and `usePeopleWeek` for profile tiles), on the entry's
    `visibility`; sql/014 only indexes it; the board is sql/020 as re-created
    by sql/022.
31. §4.4 `Left off, only today on is copied.` → `Left off, copying starts
    today.`; the take-over case includes a stale receipt.
32. §3.5 ` … so they need copying in to count.` → ` … so they count only
    once you copy them in.` (W11).
33. §5.2 "unit cannot map (glasses, cups)" → water in glasses, coffee in cups
    (20 §9 maps water to `cupUS()`, so cups of water can map).
34. §8 explainer "No escape action: the two-finger scrub does nothing here,
    as the HIG asks" → the HIG says nothing about VoiceOver; the view adds
    `.accessibilityAction(.escape) {}`, and whether `interactiveDismissDisabled`
    alone blocks it is **[unverified]** (§12 item 7).
35. §8 iPad form "about 520 pt" → Apple documents no width for `.form`.
36. §2.1 HIG quote cut and missing "Don't confuse people by building
    additional screens in your app that affect the flow of health data" →
    quoted in full; §10.2 risk 4.
37. §7 Foundation Models "may read figures on the device (22)" → 22 never
    mentions Health; the row now says what reads the figures and that
    generated text quoting a device-only figure is never written to a record.
38. §10.4 manifest example listed Health and Fitness only while the label row
    declares User ID, Name, Photos or Videos and Other User Content → comment
    added so manifest and label match.
39. §2.5 the presets 20 §9 lists but v1 leaves out were incomplete → added
    time in daylight, walking heart rate, the emotions log, bleeding after
    menopause, and which have no `HealthMetric` id.
40. `PrivacyNote(.space)`, `PrivacyNote(.offProfile)`, `Disclosure` → 10's
    `PrivacyNote(kind: .space(notEncrypted:))`, `PrivacyNote(kind:
    .offProfile)`, `ConceptDisclosure`.
41. §1 had no word on clinical health records, though the owner's request
    says "health records" → out of scope, with the key, the entitlement and
    App Review's "may reject".
42. I-42's options dropped I-12's earlier default (sensitive types into a
    personal space) → restored as an option; the default stays device-only.
43. §3.1 `joinSentence` gave only the plural → the singular added.
44. §11.1 had no word on 00's own precedence line (00 wins over every port
    spec) or its "I-1 … I-41" header → both added.
45. §7 Delete row → also removes the device entry and overlay and rebuilds
    the observers.
46. §5.2 archived "the forward reconcile catches up" → its 7-day window;
    older days fill in on this device only.
47. §9.5 step 5 `Outbox.removeQueued(where:)` → `throws`, beside 02's
    `delete(key:)`; an op the drain already sent can't be recalled.

**Residual concerns.**

- Day granularity: copying stopped and turned on again on the same day as
  another device's consent leaves that device's receipt valid (correction
  14 compares day keys). A datetime `publishSince` would close it; not added.
- A Public tracker that copies shows on the person's profile Trackers tab
  with no figures (its entries are `unlisted`), which can read as nothing
  logged; I-44's default accepts that.
- I-46 is a real open design question: 20 §9's shapes for sensitive types
  put revealing words or columns in a public record.
- The `NSHealthShareUsageDescription` says "publish" where the app's
  controls say "copy"; both are honest, but the words differ.
- Sources still cite `privacySensitive(_:)` and `IntentAuthenticationPolicy`,
  which the body never uses.
- C-83 to C-88 and I-42 to I-46 may collide with numbers a parallel spec
  (StoreKit, I-6) takes; renumber at merge.
- Still open from the author's pass: the third-party rule (§10.2), the iOS
  27 Settings labels, `heart.text.square`, own-sample counting across
  devices, and reading own samples with read never requested (§12 items
  1–5). Applying the pre-alert rule to Apple Health and reading 5.1.1(iv)
  as "no incentive" are choices, not Apple's words.
- No iOS SDK here: the SwiftUI, HealthKit and HealthKitUI calls were checked
  against DocC signatures, not compiled.

## Update log (2026-11-22: web 80b1978 → 71efad6)

Read against the web at `71efad6` (PRs #158 to #164) with `git diff
80b1978 71efad6` on every web file this spec cites.

**Changed.**

- §2.4: D-8 is decided (I-1 settled). `SpaceCopy.notEncrypted` is quoted as
  `src/constants/spaces.js` now ships it (`A space limits who can ask for
  the data. It isn’t encrypted: …`); the note that its wording carried a
  dash and waited on I-1 is gone. Every `{SpaceCopy.notEncrypted}` this
  spec appends (§2.2, §4.4, §4.5, §5.2, §6, W2) reads the new sentence
  unchanged.
- §3.5: signed out (D-22) a challenge page is read only with no Join, so
  the Health checkbox never shows; the store's `noAccount` is the backstop.
- §7 "Feed and profiles": a visitor's view of a tracker, signed in or out,
  draws its setup and never its entries (`RemoteTracker.jsx`, rendered by
  `Tracker.jsx#PublicTracker` for a tracker and its `/history` signed
  out), so copied figures reach no visitor either.
- §3.2 Create step 3: `createTracker` returns `RepoRecord?` (nil signed
  out, 02); the device entry and receipt are keyed by the returned record's
  URI, so a nil writes neither and the flow stops.
- §9.5 step 9 (new): signed out, the flow's store actions refuse before any
  optimistic change and the engine's pass returns at once (web `noAccount`,
  `syncConnectedTracker`'s `!agent || !did`); a record patch the server
  refuses for good (02 `refused`, `wasRefused`) is reverted, so the gate
  reads no `publish` and copies nothing; how the person hears it (the
  store's dropped-write toast, or a refused new tracker's page, quoted from
  `Tracker.jsx`); a refused copied entry is reverted and derived again.

**Checked and unchanged.** `src/utils/leveling.js` changed only in comments
and a `now` argument for streaks: `XP.autoEntry` 3 and `backfill` scoring
nothing still hold (§3.5, §7, I-43). `src/services/feedService.js`:
`loadGlobalFeed`, `loadFollowingFeed` and `loadUserFeed` still filter the
entry's `visibility = 'public'` and drop `backfill` (§2.2); its changes are
the block reads (`localOutgoing`, `onError`). `src/hooks/usePeopleWeek.js`
now passes `ownBlockRead()` in place of `blockedDids()` (a failed block read
fails closed); it still reads `loadUserFeed`. `src/constants/onboardingPresets.js`
changed only in comments (the label palette); the presets' ids, shapes and
units are as §2.5 and §3.1 read them. `src/utils/firstRunIdeas.js`
(`sensitive: 'weight'`), `src/utils/firstRun.js` (`joinSentence`, `left`),
`src/utils/challenge.js` (`TEMPLATE_KEYS`), the lexicons and `sql/014` to
`sql/023` did not change. `docs/design/spec.md` §1, §2 and §7 are
unchanged. First run's own changes (the sync words in its top row, steps
through `stepTransition`, a first run on a shared link ending there, the
setup step no longer folding in "How your data works") are 11's and leave
§3.1's Health step as written. No string here names the app, so nothing
reads `AppInfo.name`. I-42 to I-46 are untouched by D-8, D-22 and D-23
(I-42's space option would carry the new `notEncrypted` sentence).

**Not re-run.** No vector in §9.6 depends on a changed web file, so none was
recomputed; the Swift was not compiled (no iOS SDK here).

## Update log (2026-12-16: web 71efad6 → ddecb23)

This update brings 25 to web Phase 8 (units P8.1, metrics P8.2, private fields P8.3, workouts
P8.5 and P8.7, routes P8.6; D-24 to D-28), to the web's privacy page (#168), and to what 20's
2026-12-16 update decided for workouts (20 §7.6, C-208 to C-215, I-81 to
I-86).

### Reconcile (2026-12-17: web ddecb23 → 2ac5180, and what the build found)

Read against `git diff ddecb23 2ac5180` on every file this spec cites
(#173: P9.1, several accounts and the Atmosphere wording, in
`src/constants/legal.js`, `spaces.js`, `trackerStore.js`, `spec.md`,
`CLAUDE.md`; #172 touches nothing here), against 00 (C-47, C-88), 02
§3.10, 03 §2.2a, 05's `signOutMessage`, 11 §11.3, 13 §12.10 and 20's
C-216 as they stand, and against the build reports (none addresses
25). #173 changed one line of this file (§10.5: copied figures are
"public data in the Atmosphere"); it stands. Changes by section:

- Header: the 2026-12-17 update for `2ac5180`.
- §0: item 10, several accounts on one iPhone.
- §3.7: a paragraph on a second account: Apple Health's permission is the
  app's and shared; links, receipts and `syncHere` are per tracker, so per
  account; only the active account reads, saves and copies; each account
  consents for its own trackers; the review screen and Stop everything are
  the active account's; a switch keeps every account's links.
- §6: the screen reads the active account's trackers only.
- §7, the Sign-out row: the Health line comes after the device line and
  before the carry-on line (C-236); the clean-up through
  `StoreSignOut.leaving` (`.signedOut`, `.forgotten`; `.switched` removes
  nothing), with the observers re-registered for what other accounts link
  (20's C-216); signing another account out from Accounts adds no
  line (I-107).
- §9.2: one file per device, not per account (C-88's question answered:
  the observers start before any account is bound and need every
  account's types); what each `leaving` case removes; the pass processes
  the active account's trackers.
- §9.4: `HealthDeviceState.hasLinks(did:)` for the sign-out line.
- §9.5 step 9: the observers other accounts need stay; the pass acts as
  `tokens.activeDid()`; a switch's `sessionGen` drops a pass in flight.
- §9.6: vector D10 (`hasLinks`).
- §9.7: the registry reads every account's links.
- §10.3: the review notes say what the Atmosphere is (the app's sign-in
  says "Atmosphere account" since `2ac5180`; the notes keep the protocol's
  name, as the legal pages do).
- §10.5: the quoted sentences checked at `2ac5180` and on this branch;
  *On your device* now lists the browser's accounts, and on this branch
  *Services* names Apple's App Store (24's S0.7 work, not the web range);
  the F7.3 draft's last sentence is per account.
- §11.1 (C-47's amendment): with several accounts, through `leaving`,
  agreeing with 20's C-216.
- §11.4, §11.5: 13 §12.10's line order; 05's `signOutMessage` gains
  `hasHealth:` before `next:`; 02's clean-up runs through `leaving`.
- §12: I-107.

**What the build found.** No report item names 25. 07's C-161 (no
Foundation measurement types; Health stores with `Units.baseToStored`) is
already true: this file prints with 07's `units.formatStoredMeasure` and
names no `Measurement` or `NumberFormatter`. 09's Swift names are settled
(`Workout.countWords`, `Workout.rowFigure`, `Workout.keys`,
`Workout.fields`, `Workout.sports`, `Workout.cleanRoutes`,
`Workout.defaultMetrics`, `WorkoutRoute.storedRoute`); this file cites 09
by the JS it ports (`workout.countWords`, `route.storedRoute`), which 09's
renames don't touch, so the citations stand.

**P9.1 not owned here, and #172.** The web's privacy page now says the
browser lists the accounts signed in on it (*Accounts on this device*); an
iOS build keeps the same list in the app's defaults (03 §2.2a), and the
policy's iOS wording is 11's I-74 (11 §10.3: the policy must add
the iOS facts, the HealthKit opt-in among them), not this file's Apple
Health section; §10.5's F7.3 draft is that question's Apple Health part.
#172's reveal has no Apple Health surface.

**Checked and unchanged.** `SPACE_COPY.notEncrypted` is byte-identical at
`2ac5180` (only `SPACE_COPY.alpha` changed, which this file doesn't
quote); no `HealthWords` string says atproto or AT Protocol (spec §7's new
rule); the sign-out line's words stand; `trackerStore.js`' new
`forgetAccountOnDevice` and `deviceClockOf` touch nothing this file reads.

### For 00 and the README

**New Swift files.**

| Canonical path | Contents | Owner | Suite |
|---|---|---|---|
| `Util/Health/HealthCopyScope.swift` (TrackerKit) | `HealthCopyRoute`, `HealthCopyScope` (`copied(sport:)`, `of(tracker:)`, `reads(tracker:)`, `covers(_:)`), `HealthWorkoutReads` | 25 | `HealthConsentTests` (P21–P29, D7–D9) |

**Changed types** (no renames; every new enum case is appended):
`HealthPreset.sport`; `CopyConsent.scope`; `ConsentOrigin.scope`; `HealthTrackerFacts.scope`,
`.sport`, `.reader`, `.readerName`; `HoldReason.widened`, `.notReader`;
`FiguresWhere.waiting(since:)`; `HealthOffer.otherReader(name:)`;
`HealthLinkState.otherReader(_:name:)`; `HealthLinkFlow.Origin.scope` and
`HealthLinkFlow.scopeStart(…)`; `HealthFlowEvent.notNow`; `HealthFlowEffect.requestAccess` and
`HealthAccess.requestStatus` gain `workouts: [HealthWorkoutReads]`. `HealthWords` gains the
workout words of §2.5, §3.2, §4.2 to §4.7, §5.2, §5.3 and §6 (one function per table row, as
before), among them `copyConfirmWorkout` and its `HealthWords.PartsHere` (`writable`,
`unavailable`), which W14 to W17 call. `HealthWords.consentVersion` stays `1`: nothing has
shipped, so no receipt exists to outdate.

**Proposed rulings.**

- **C-230 A workout copy's consent records its scope.** `CopyConsent.scope` is
  `HealthCopyScope.of(tracker)` when the person agrees: the columns whose Health figures go into
  the entry, those that go to the row's part, and where the route goes (`off`, `part`,
  `entry`). `HealthGate.publish` holds `.widened` after `repoChanged` when the tracker's scope
  now isn't covered (an entry key not agreed for the entry, a part key not agreed for either,
  or a route that goes further). Narrowing never asks. Trackers that aren't workout trackers
  have no scope. Owner 25.
- **C-231 Health heart rate on a row is display only.** 20's view (C-209) adds the
  overlay's `hr` and `hrMax` to a stored row on this device only; every path that writes or
  sends a row (the log sheet's and History's edit, the check-in card's Same again, Duplicate,
  Export, Your data, posts, share cards, Agent access) starts from the stored row, and
  `glanceEntriesByTracker` drops those cells and overlay routes. Owners 02, 11, 12, 21, 25.
- **C-232 One reader per sport in the offers and the read gate.** A workout tracker's link
  is offered only while its sport has no reader on this device (`HealthOffer.otherReader`); a
  workout tracker that isn't its sport's reader (20's `HealthWorkouts.reader`) reads nothing
  (`.skip(.notReader)`) and its section says which tracker reads (`HealthLinkState.otherReader`).
  Owner 25 (20 for `reader`).
- **C-233 A workout tracker's settings Save continues in the link sheet.** After a Save
  that turns a column or routes on, makes a column more visible, or adds a read type, on a
  tracker this device reads, the link sheet opens with origin `.scope`: the copy step when the
  scope is no longer covered (with `Not now`), then the explainer and Apple's sheet when Apple
  Health would ask. The Save is never undone. Owners 12 (the hook), 25.
- **C-234 The Join card asks to copy only where a board reads stored entries:** a public
  number, time or list challenge (`sql/025_units.sql`), or any group challenge. A public form,
  game or project challenge is on-device self-progress, so its cards are 13's. Owners 13, 25.
- **C-235 The workout read types travel as `HealthWorkoutReads`** (sport, the on columns
  Health fills including `hr` and `hrMax`, routes on), through `HealthAccess.requestStatus` and
  the flow's `requestAccess`; the app maps them to 20 §4's table. TrackerKit still never names
  a HealthKit type. Owners 25, 20 (the mapping).

**Adopted from 20, as its defaults.** I-81 (a): Health heart rate never leaves the
device (§2.6). I-82 (a): copies are `"unlisted"` (§2.2). I-83 (a): a linked workout
tracker stays loggable and asked (§3.2, §3.6, §7). I-86 (a): a Public route follows the
routes setting, with the copy confirmation naming it in the web's words (§4.4). C-212's
Unit row is §3.2's pin; C-213's read types are §4.5's lines; 20's "For 25's writer" items
are all carried (§2.5, §2.6, §3.2, §3.6, §4.2 to §4.5, §4.3's count by `ledger.copied`, §10.3,
§10.4).

**Owner questions** (each has a default; none blocks): I-101 what a copy consent covers
(default: hold until agreed again); I-102 where workouts link (default: per-sport presets
and every workout tracker's section); I-103 the sport while linked (default: locked);
I-104 metric tiles showing copied figures to visitors (default: accept and say so);
I-105 how far back a workout tracker shows and copies (decided 2026-12-26: 26);
I-106 Precise Location on the label (default: declare). Full text in §12.

**Build-plan items.**

- **K2.10** (amended): add `HealthCopyScope` and §9.6's new vectors P21–P29, R6–R9, T10–T12,
  F13–F18, W14–W22 and D7–D9. It needs 08's `fieldPrivacy` and 09's `workout` ports first
  (`privateFieldKeys`, `routeVisibility`, `trackerVisibility`, `orderedColumns`,
  `storedSportOf`, `countWords`, `WORKOUT_FIELDS`), so it moves after the items that port them.
- **K3.7** (amended) and 20's **K3.7b**: `glanceEntriesByTracker`'s workout rule, the
  `origin: "health"` re-check and purge with part ops (C-210), and *Delete them* by
  `ledger.copied`.
- **N6.3b** (amended): the workout presets, the copy confirmation's workout lines, origin
  `.scope` and its Save hook, the `widened` and `otherReader` states, and §12 items 9 to 11
  checked on a device. 20's **N6.3c** names N6.3b for a workout tracker's link sheet and words.
- **F7.3** (amended): the web's privacy page gains its Apple Health section (§10.5's draft, a
  web change, `POLICY_DATE` moved on); `TRACKER_PRIVACY_POLICY_URL` can point at `/privacy` now
  (I-48's default exists); Precise Location on the label and in `PrivacyInfo.xcprivacy`
  (I-106); the review notes' workout paragraph (§10.3); the new purpose string (§10.6).

**Added by the reconcile:**

- **00 §4 (files):** none new. `HealthDeviceState` gains `hasLinks(did:)`
  (`Util/Health/`, owner 25, `HealthDeviceStateTests` D10).
- **00 §5 (renames):** none.
- **00 §7:** C-88 stands (one file per device, entries per tracker URI);
  C-47's amendment reads as 20's C-216 and §11.1 here (through
  Health's row of 02's account-change hub, `StoreSignOut.leaving`, 02
  C-129; `.switched` removes nothing; `.signedOut` and
  `.forgotten` remove that DID's device entries, overlay rows and ledger
  entries, then re-register the observers for what other accounts link).
- **C-236 Apple Health with several accounts on one iPhone** (P9.1).
  Apple Health's permission is the app's, shared by every account here;
  links, receipts, `syncHere` and sensitive links are per tracker URI in
  the one `health-device.json`; only the active account
  (`tokens.activeDid()`) reads, saves and copies, and the Apple Health
  screen lists only its trackers; a switch keeps every account's entries;
  `.signedOut` and `.forgotten` remove that DID's (20's C-216). The
  sign-out question's Health line (`HealthDeviceState.hasLinks(did:)` for
  the account signing out) comes after the device line and before
  `carryOnWords(next)`, which stays last:
  `YouSettings.signOutMessage(_ pending: Int, _ hasDevice: Bool, hasHealth:
  Bool = false, next: AccountEntry? = nil)`. Signing another account out
  from Accounts adds no line (I-107). Owners 25, 05
  (`signOutMessage`), 13 §12.10, 11 §11.3, 20.
- **I-107** Signing another account out from Accounts when it uses
  Apple Health here: (a) as the web, no question; (b) a confirm with the
  Health line. Default (a), which 11 §11.3 now carries. Full text in §12.
- **I-108** (the fold) Stop everything's toast with several
  accounts: (a) `None of your trackers use Apple Health now.` always;
  (b) the old `Nothing uses Apple Health now.` only when no account here
  links. Default (a), applied in §6. Full text in §12.
- **README build plan:** K2.10 adds D10; N6.3b checks, with two accounts
  signed in, that a switch keeps both accounts' links, that Apple's sheet
  doesn't ask the second account again for a type the first allowed, and
  that signing one out leaves the other's observers running; 05's
  `signOutMessage` item gains `hasHealth:` (C-236).

### What changed

Read against the web at `ddecb23` with `git diff 71efad6 ddecb23` on every web file this spec
cites, and the Phase 8 files at `ddecb23`: `src/utils/fieldPrivacy.js`, `workout.js`,
`units.js`, `trackerForm.js` (the routes and column words, the measure), `trackerDraft.js`
(`draftMeasure`), `src/state/trackerStore.js` (`importWorkouts`, `routeWriteState`,
`heldEntryRkeys`), `src/screens/tracker/RemoteTracker.jsx` with `hooks/useRemoteEntries.js`,
`screens/tracker/settings/FieldsEditor.jsx` (Measures, Unit), `hooks/useGroups.js`
(`useGroupBoard`), `src/constants/legal.js`, `src/constants/onboardingPresets.js`,
`backend/lib/config.js` (`legalUris`), `sql/025_units.sql` and `docs/design/companion-app.md`;
and 20 at its 2026-12-16 update. Files under `src/`, `backend/` and `sql/` were read with
`git show` at `ddecb23`; the parts quoted here (the privacy page's Health-relevant sections,
`legalUris`) read the same at `HEAD`. The working tree's `src/utils`,
`src/constants/spaces.js` and `lexicons` equal `ddecb23`, so the vectors imported from them
are `ddecb23`'s.

| Section | Change | Web source at HEAD |
|---|---|---|
| Header, §0 | The update line; items 1 and 2 name where a workout's private columns, route and heart rate go; item 7 names Precise Location and the privacy page; items 8 (workouts and routes) and 9 (units) added | D-24 to D-28; `companion-app.md` |
| §2.2 | The copied rows name the part; challenge boards cite `sql/025_units.sql`; metric tiles now show copied figures to visitors (P8.2); the table of what a copied workout writes | `sql/025_units.sql`; `RemoteTracker.jsx`, `useRemoteEntries.js`; `fieldPrivacy.js` (`splitRow`, `viewerRows`, `metricShownToOthers`); `trackerStore.js` (`importWorkouts`, `routeWriteState`) |
| §2.5 | Six workout presets (`workout-run` to `workout-row`) and their paragraph; the old workout log dataset gone | `workout.js` (`SPORTS`, `countWords`, `defaultMetrics`); `onboardingPresets.js` (`workout-<sport>`) |
| §2.6 | New: heart rate, the route, the copy scope (`widened`), one reader per sport | `trackerForm.js` (`ROUTE_CHOICES`, `routePublicWords`, `ROUTE_PRIVATE_WORDS`); `fieldPrivacy.js`; `workout.js` (`cleanRoutes`); spec.md §10.30 |
| §3.1 | Weight measures mass; first run's Running is a distance number tracker, outside this step | `onboardingPresets.js`; `firstRunIdeas.js` |
| §3.2 | Measures and the open Unit pin replace the unit `Segmented`; the workout preset (sport lock, the reader rule); `CheckinChoice` open for a workout; the workout toast; the receipt's scope at create | `units.js` (`pickedUnit`, `measureFields`, `DIMENSIONS`); `FieldsEditor.jsx`; `trackerDraft.js` |
| §3.3 | A workout tracker's section and the Save continuation (origin `.scope`) | (none: C-233) |
| §3.5 | The checkbox only where a board reads stored entries | `sql/025_units.sql`; `useGroups.js`; `trackerStore.js` (`challengeSelfProgress`) |
| §3.6 | The `logsItself` exception for workouts; no Health heart rate or overlay route on glance surfaces | (none: C-214, C-231) |
| §4.1 to §4.7 | Origin `.scope`; Choose's workout words and the reader lock; Stop by `ledger.copied`; the copy confirmation's metrics line and its workout table; the explainer's workout, column, heart-rate and route lines; the outcome in `ml` and a workout's row figure | `trackerForm.js` (`routePublicWords`, `ROUTES_UNAVAILABLE_NOTE`); `workout.js` (`countWords`, `rowFigure`, `WORKOUT_FIELDS`); `units.js` (`formatStoredMeasure`) |
| §5 | Measures lock and open pin; a workout tracker's locks; `ml`; the `widened` and `otherReader` states; the workout toast | `units.js` |
| §6 | Facts 2 and 3 widened; fact 7 (routes) | `legal.js` (the Location section's wording) |
| §7 | Check-ins, log sheet, posting, export, Duplicate (area templates), leveling and feed rows for workouts; the feed row's visitor claim corrected for metric tiles; a route drawings row | `checkinFlow.js` (`importedRowsOn`); `leveling.js` (`XP.autoEntry`); `feedService.js`; `RemoteTracker.jsx`; `src/utils/og.js` (`ogRouteParam`); `constants/areaTemplates.js` |
| §8 | The Copy step's order with the workout lines | (none) |
| §9.1, §9.2 | Parts, Health heart rate, the full route and the ledger in the storage table; the receipt's `scope` and a workout example | (none: 20 §7.6) |
| §9.4 | `HealthCopyScope`, `HealthWorkoutReads` and the changed types; the gate's `widened` and `notReader` | `fieldPrivacy.js`; `workout.js` |
| §9.5 | Steps 2 to 5 for workout trackers (20's plan, its view, the scoped re-check and purge) | (none: C-209, C-210) |
| §9.6, §9.7 | New vectors; the probe's workout read types | the scripts below |
| §10.1, §10.3, §10.4 | The workouts and routes rule row; the review notes' workout paragraph; Precise Location | `sql/026_routes.sql`; `route.js` (precision 5) |
| §10.5 | What `/privacy` says today, quoted; the Apple Health section F7.3 must add, drafted in `legal.js`'s format; I-48's URL exists | `src/constants/legal.js` (`PRIVACY`, `PRIVACY_PATH`, `TERMS_PATH`); `backend/lib/config.js` (`legalUris`); `src/screens/legal/LegalPage.jsx` |
| §10.6 | `NSHealthShareUsageDescription` names a run and its route and says *copy* | (none) |
| §11.7, §12 | Phase 8 items for other files; device checks 9 to 11; I-101 to I-106 | (none) |

**Vectors.** Every web string and figure in §9.6's new rows came from running the web's JS
(Node 22, `TZ=Europe/London`, `en-US`) in three throwaway scripts in the session's scratch
directory, not in the repo:

- `words.mjs` imports `trackerForm.js`, `fieldPrivacy.js`, `workout.js`, `units.js` and
  `constants/spaces.js`: `routePublicWords('metric')` and `('imperial')` (W14, W15),
  `ROUTES_UNAVAILABLE_NOTE` (W16), `countWords` (W18), `WORKOUT_FIELDS`' labels (the column
  names in W14 to W17), `SPORTS` (the nouns and plurals, §2.5's default columns),
  `formatStoredMeasure` (W22, §4.7), and `SPACE_COPY.notEncrypted` (unchanged).
- `scope.mjs` builds the five workout trackers of D8 and reads 08's facts for each
  (`trackerVisibility`, `privateFieldKeys`, `routeVisibility`, `fieldVisibility`) with 09's
  `storedSportOf`, `orderedColumns` and `WORKOUT_KEYS`; the scope rule on top of them is this
  spec's, written once in JS to produce D8, and `covers.mjs` runs the covers rule for D9.
  P21–P29, R6–R9, T10–T12 and F13–F18 follow from D8 and D9 and the gate order by hand.

The composed workout sentences (W14 to W17, W19 to W21) are this spec's words around those
JS strings; no web file produces them.

**Checked and unchanged.** I-12's decided rules all stand: figures stay on the device by
default; copying is per tracker and per device, after the copy confirmation; copies are `auto`
and `"unlisted"`, `backfill` before the consent day; the sensitive tier's list and its
device-only links; the gate's hold order, which only gains `widened` after `repoChanged` and
`notReader` after `archived`; stopping keeps data unless the person deletes it. `leveling.js`
still has `XP.autoEntry: 3` and skips `backfill`; `feedService.js` still reads only
`visibility = 'public'` entries for the feeds and profiles; `challenge.js`' `TEMPLATE_KEYS`
still carries no `health`; `firstRunIdeas.js` still marks Weight `sensitive: 'weight'`;
`SPACE_COPY.notEncrypted` is byte-identical. The web's Health-relevant privacy sections read
the same at `ddecb23` and `HEAD`. §2.3's tiers, §3.4, §3.7, §6's other facts and the review
screen's structure need no change. No string here names the app.

**Not verified.** No iOS SDK here, so the Swift wasn't compiled, and every Apple name this
update adds is **[unverified]**: `HKSeriesType.workoutRoute()` as a read and request type,
whether a route needs a location permission, a later request naming one type, Apple's
Precise Location wording and the `NSPrivacyCollectedDataTypePreciseLocation` key, and the
Settings path (§12 items 1, 9 to 11; 20 §12 items 16 to 19). Other specs' Swift names are
assumed as their specs give them at this update: 02 `entriesByTracker`,
`effectiveEntriesByTracker`, `glanceEntriesByTracker`, `deleteRow`, `importWorkouts`; 08
`FieldPrivacy`'s ports of `privateFieldKeys`, `routeVisibility`, `trackerVisibility`,
`viewerRows`, `metricShownToOthers`; 09 `workout.*` and `route.storedRoute`; 20
`HealthWorkouts.reader` and `HealthWorkoutLedger`. Where a spec's real name differs, its name
wins. §10.5's draft is a web change for the owner and wasn't applied.

**Verification (adversarial), 2026-12-16.** A second reader checked about 80 of this update's
claims against the web's JS at `HEAD` (read with `git show`; `src/` and `lexicons/` there equal
`ddecb23` but for `legal.js`'s supporter lines and date, outside the sections quoted here). Run
again in fresh scripts (Node 22, `TZ=Europe/London`, `en-US`) and matched: `routePublicWords`
(metric and imperial), `ROUTE_PRIVATE_WORDS`, `ROUTES_UNAVAILABLE_NOTE` (U+2019),
`ROUTE_CHOICES`, `countWords` (W18), `formatStoredMeasure` (W22, both systems), `rowFigure`,
`WORKOUT_FIELDS`' labels, `SPORTS`' names, nouns, plurals and default columns (§2.5),
`DIMENSIONS`' labels and `unitsForDimension` (§3.2), `pickedUnit`, `measureFields` (a pin stored
only when it isn't the system's unit), `SPACE_COPY.notEncrypted`, and `scope.mjs` and `covers.mjs`
again (D8's five trackers and D9). Also checked: §10.5's quotes of the privacy page and
`PRIVACY_PATH`, `TERMS_PATH` and `legalUris`; `useRemoteEntries` reading every entry, signed out
too, and `RemoteTracker` drawing no route (I-104); `sql/025_units.sql`'s leaderboard
(number, time and list; matching dimensions); `useGroupBoard`; `importedRowsOn`;
`XP.autoEntry`; `TEMPLATE_KEYS`; the workout presets (no goal) and first run's Running idea (a
distance number tracker); `FieldsEditor.jsx`'s Measures row and Unit options. Corrections:
- §3.5 and this log's §3.5 row: `challengeSelfProgress` is the store's
  (`state/trackerStore.js`, 02), not `utils/challenge.js`'s.
- §2.2: a row with a private column waits for the personal space too, as 20 §7.6 "Copying" now
  rules. The web's import drops a private column's value while the space is still being looked
  up, which would break the copy confirmation's `Your private space holds its …` for a copy that
  is never made again.
- §9.4: W14 to W17 called `copyConfirmWorkout(…, parts: .writable)`, which nothing declared;
  `HealthWords.copyConfirmWorkout` and `HealthWords.PartsHere` (`writable`, `unavailable`; a space
  still loading reads `writable`) are now in the sketch and in "For 00 and the README".

Still unverified after this pass: every Apple name (no SDK), the Swift (not compiled), the other
specs' Swift names listed above, and the composed workout sentences (W14 to W17, W19 to W21),
which are this spec's words around the JS strings and have no web counterpart.

### Update (2026-12-17: web 7ad3c23, #177's rest and #176)

Read with `git diff 2ac5180 9c1794f` (#177) and `git diff 3ecea517 7ad3c23e` (#176) on every web
file this spec cites. Nine moved. `trackerForm.js` (#176's `KINDS`: Books and Films after A game,
twelve kinds, checked with Node 22) and `TrackerSettings.jsx` (#176: Books' and Films' settings
draw `LibrarySection` in From another app's place) reach §3.2 and §5.1. `legal.js` (#176's Books
and films, and Bookhive and Wikidata lines) reaches §10.5's services line; every sentence §10.5
quotes is still in `legal.js` at `7ad3c23` (12 of 12,
`<scratch>/s09p10/small-w/q25.mjs`). The rest need nothing:
`Tracker.jsx` (#176: the sticky foot is a `ScrollFoot`, 10's), `challenge.js` (#177: a joined
tracker's own goal counts over the challenge's days, not from its own start; `TEMPLATE_KEYS`
unchanged, still without `health`), `checkinFlow.js` (#177's pace words; `importedRowsOn`
byte-identical), `onboardingPresets.js` and `trackerDraft.js` (#177: day-stamped deadlines on the
reading presets, and Athlete's run a total for the month, `period: month`, `scope: current`, in
place of a deadline; none of §3.1's Health presets, and the route and
column words unchanged), and `trackerStore.js` (`challengeSelfProgress` byte-identical; the
`!agent || !did` guard §9's sync steps cite is unchanged; #176's `records` and `capped` are the
library path, 20 §7.3). The pace toward a goal (#177) reads the entries the goal engine already
reads, so a Health-linked tracker's pace reads what its goal reads (§9.5 item 3's view in the
app; §3.6's glance entries on glance surfaces, where 21 prints no pace) with nothing new here.

| Section | Change | Rests on |
|---|---|---|
| Header | Update (2026-12-17, web `7ad3c23`): the spec follows the web at `7ad3c23` | this log |
| §3.2 | Update (2026-12-17, web `7ad3c23`): step 1 is 05's twelve `KINDS`, Books and Films last after A game, then the wide *From another app* card; the Apple Health card still sits under it | `trackerForm.js#KINDS`, `AUTO_KIND` (Node 22: 12 kinds, `books` "Kept in Bookhive" and `films` "Kept in Popfeed" last); `Steps.jsx#KindGrid` |
| §5.1 | Update (2026-12-17, web `7ad3c23`): a connected tracker (From another app, Books, Films) has no candidates and no section, since 20 §10's `health` never sits beside a `connection`; Books' and Films' settings draw 14's `LibrarySectionView` in From another app's place | 20 §10; `TrackerSettings.jsx` (`libraryOf(tracker) && <LibrarySection …/>`, `isConnectable(tracker) && !libraryOf(tracker)`) |
| §9.4 | Update (2026-12-17, web `7ad3c23`): `candidates(for:)`'s comment: `[]` for a tracker with a connection | §5.1 |
| §9.6 | Update (2026-12-17, web `7ad3c23`): **Candidates** K1 to K3 (Swift only): with a `connection`, or a Books tracker's fixed one, `candidates(for:)` is `[]` | §5.1; `library.js#libraryConnection('books')` (Node 22) |
| §10.5 | Update (2026-12-17, web `7ad3c23`): the quotes checked at `7ad3c23`, main; *Services we rely on* also names Bookhive and Wikidata (14) | `src/constants/legal.js` at `7ad3c23` (line 91) |
| §10.4 | Reconcile (2026-12-17, web `7ad3c23`): a **Search History** row for 14's book and film search (Data Not Linked to You, App Functionality, not tracking), declared by the default of I-12's third item while the owner's confirmation is pending, with the case against declaring it (Apple's third-party partners are those "whose code you’ve added to your app"); the manifest gains its dictionary, `NSPrivacyCollectedDataTypeSearchHistory` with `NSPrivacyCollectedDataTypeLinked` false | packet (r00); 00 I-12 (third item), C-80 and §2's privacy manifests row; `catalogService.js` (no account, no key, never the backend); `library.js` (`find`, `findHint`); 14 §0 item 7, §2.8; `legal.js` line 91; Apple's App privacy details and `NSPrivacyCollectedDataType` reference (fetched 2026-12-18) |
| §10.4 | Reconcile (2026-12-17, web `7ad3c23`): Precise Location's wording and the key `NSPrivacyCollectedDataTypePreciseLocation` are confirmed and lose their **[unverified]** tags; the manifest comment names "the table's third row" for the four rows I-12's first item waits on | the same two Apple pages (fetched 2026-12-18: Location → Precise Location, "the same or greater resolution as a latitude and longitude with three or more decimal places") |
| §12 | Reconcile (2026-12-17, web `7ad3c23`): a third owner question inside I-12, **Search History on the label**, with its default (declare it, not linked, App Functionality, not tracking) | 00 I-12; §10.4 |
| §10.4 | Critic (2026-12-18): Search History is declared once the owner confirms I-12's third item (default: declare it, not linked), as 00 §2's privacy manifests row and C-80 say: the table's row says so, and its `NSPrivacyCollectedDataTypeSearchHistory` dictionary moves into the manifest's XML comment, with the four types the third row waits on and Precise Location; the manifest declares no Search History before then | 00 §2's privacy manifests row, C-80, I-12 (binding); critic findings F2, F36 |
| §12 | Critic (2026-12-18): Search History on the label says that its dictionary waits in §10.4's XML comment until the owner confirms | as §10.4's row above |
| For 00 and the README | Critic (2026-12-18): the Search History bullet says 00 carries it as declared once the owner confirms I-12's third item, not by its default while pending; the README bullet names it I-12's third confirmation | 00 §2's privacy manifests row, C-80; F36 |
| §0 item 7, §10.4, §12 | Critic (2026-12-18): Precise Location's trigger is a build that can write a workout's route, Import from a file (12 §7.13, README A5.8, which ships first) or copying (§2.2): §0 item 7, the table's route row, the manifest's XML comment and I-106 say so; until such a build its dictionary waits in the XML comment, and F7.3's fallback for I-12 does not cover it. The route row keeps the web's file import, written by the app's import as well (02 `importWorkouts`) | 00 §2's privacy manifests row, C-80 and I-106 (binding); `trackerStore.js#importWorkouts` and `fieldPrivacy.js#splitRow` (a Public route in the entry, `entryRoute`) at `7ad3c23`; 12 §7.13; README A5.8; third-pass finding H1 |
| §10.4, §12 | Critic (2026-12-18): every dictionary that waits on the owner says that F7.3 settles I-12's label confirmations, and with no answer by then it goes in on its default (00 C-80): the Search History row, the third row, both XML comments, §12's Search History bullet and *Privacy label now* (now marked I-12's first item; *App Review fallback* I-12's second) | 00 C-80 (binding); README step 5 and F7.3; third-pass findings H2 and H9 (one point, applied once) |
| §0 item 7, §10.4, §12 | Critic (2026-12-18): Health and Fitness are declared from the first release (00 C-80), stated in §0 item 7, the table's third row and §12's *Privacy label now*, which asks only about the four user-content types (I-12's first item); the manifest writes the Fitness dictionary out beside Health's, so the XML comment holds only what waits | 00 C-80, I-12 (binding); third-pass finding H7 |
| §10.4 | Critic (2026-12-18): the manifest's XML comments hold the dictionaries that wait, written out, as 00 §2's privacy manifests row and C-80 say: the four of I-12's first item (named as that item, the four others in the table's third row, whose Health and Fitness are live), Linked, in one comment, and Precise Location's, Linked, in a comment of its own (once a build can write a workout's route, on I-106's default; F7.3's fallback for I-12 does not cover it). The fragment is well-formed as written and with every comment's dictionaries uncommented (wrapped in a plist root, `xml.dom.minidom` and `xmllint`), and no comment holds `--` | 00 §2's privacy manifests row, C-80, I-12, I-106 (binding); fourth-pass finding J7 |
| §10.4 | Critic (2026-12-18): the manifest's lead-in calls the fragment the app's whole list and names Purchase History's label row as 24 §9.5's; the fragment holds Purchase History's dictionary (from N6.5, Linked, not Tracking, App Functionality, 24 §9.5's values) in an XML comment of its own, so §10.4 alone gives the app's whole `NSPrivacyCollectedDataTypes` (00 §2's row holds the manifest's other keys) | 00 §2's privacy manifests row (`NSPrivacyCollectedDataTypePurchaseHistory` from N6.5); 24 §9.5; README F7.3; fourth-pass finding J9 (the dictionary written out rather than pointed at, as J7's are) |
| For 00 and the README | Critic (2026-12-18): the Search History bullet carries the F7.3 fallback (00 C-80), as 24's does; a Precise Location bullet gives the trigger §0 item 7, §10.4 and §12 state, which 00 §2's privacy manifests row, C-80, I-106 and the README's F7.3 already carry; a bullet says §10.4's comments write out every waiting dictionary, with nothing to change elsewhere | 00 §2's privacy manifests row, C-80, I-106; README F7.3; 24's For 00 and the README; fourth-pass finding J8 |
| §10.4 | Critic (2026-12-18), the fifth pass: the Search History row says its dictionary waits in an XML comment of its own, as the fragment has it (the four types of I-12's first item wait in another); the J9 row says §10.4 gives the app's whole `NSPrivacyCollectedDataTypes`, 00 §2's row the manifest's other keys | §10.4's fragment; 00 §2's privacy manifests row |

### For 00 and the README

- No new Swift file, suite, ruling or owner question from 25, and no build-plan change.
- `HealthPolicyTests` (00 §4.6's `HealthConsentTests.swift`) gains §9.6's **Candidates** rows
  K1 to K3 (no JS counterpart): `candidates(for:)` is `[]` for a number tracker with a
  `connection`, a From another app tracker or a Books tracker built by 05 `pickLibrary`.
- F7.3 (the policy's Apple Health section) is unchanged; the owner's review of `legal.js` also
  covers #176's Books and films lines (24's I-48 and §9.5).
- README: S0.10's 25 item (step 1's twelve kinds; no Health section on a connected tracker) is
  carried.
- Search History (the reconcile and critic rows above): 00 C-80, I-12 and §2's privacy manifests
  row carry it, declared once the owner confirms I-12's third item (default: declare it, not
  linked); until then its dictionary waits in the manifest's XML comment, and with no answer by
  F7.3 it goes in on its default (00 C-80). 25 §10.4 holds the label's row and the manifest's
  dictionary, and §12 the question. 24 §9.5 points here. The question inside I-12 is I-12's
  third item, not a new one.
- Precise Location (I-106): 00 §2's privacy manifests row, C-80 and I-106, and the README's
  F7.3, give its trigger as a build that can write a workout's route, Import from a file
  (12 §7.13, README A5.8), which ships first, or copying (§2.2); until then its dictionary waits
  in §10.4's XML comment, and F7.3's fallback for I-12 does not cover it. Nothing more for 00
  or the README.
- §10.4's manifest fragment writes out, in its XML comments, every dictionary that waits:
  the four of I-12's first item, Search History's and Precise Location's, as 00 §2's privacy
  manifests row and C-80 say the comment holds them, and Purchase History's beside them (from
  N6.5, 24 §9.5's values). Nothing for 00, 24 or the README to change.
- 00 §2's privacy manifests row: `NSPrivacyCollectedDataTypePreciseLocation` is in Apple's
  manifest reference (fetched 2026-12-18), so its "(key name unverified)" can go.
- README: "Search History on the App Privacy label", I-12's third confirmation, and F7.3 can
  cite 25 §10.4 and §12 (the row and the question) beside C-80 and 14 §2.8.

## Update log (2026-12-25: as built)

Built (README K2.10, K3.7, N6.3a to N6.3c) and tried with the real Apple Health
on iOS 27.2 simulators, two accounts among it. Corrected in place: §3.2, §3.6,
§4.3, §4.7, §5.2, §6, §9.5 step 4, §10.3 to §10.5, §12. The rest, where this spec and
the files differ:

| Section | As built |
|---|---|
| §3.5 | a challenge's start is the record's datetime, read as its day here; the day has its year when it isn't this year's |
| §3.7, §4.2 | Next has a third reason to wait, in a take-over too: another tracker reads the sport here |
| §5.1 | with no preset that fits, the section isn't drawn (`.noOffer`); with one whose unit can't map, §5.2's row (`.newTrackerOnly`) |
| §9.2, §9.4 | a copy consent holds the `metric` it was given for and, for a workout, its `sport` (C-244): a link moved to another asks again (`.noConsentHere`). The device entry has `savesHere`, written only when true |
| §9.4 | `HealthPresets.offer(for:readerName:)` makes a `HealthOffer`; `HealthGate.read` takes `today`; `HealthTrackerFacts` has `name` and `reads`; the flow's words take the device's own ("iPhone", "iPad") |
| §9.5 | the gate is asked again right before each save, so a figure typed while saving was turned off is not saved |
| §9.6 D3 | the answer is `["menstrualFlow","steps","workout"]`, since §9.2's example has the workout entry too |
| §9.6 F8 | every step that ends in `.closed` also sends `.close`; F5 and F6 send the outcome's haptic and announcement |

A line only Apple Health's, shown on this device, is never written, edited or
deleted by the store's row actions, and has no Edit or Delete (`heldEntry`).

## Update log (2026-12-26: Delete account)

00 I-110 settled, C-258; `docs/design/account-deletion.md` §8, §14. Here: what
`.erased(inUse:)` clears (§9.2). A pass and a save to Apple Health ask
`mayWrite(did)` first and do nothing for an account that is being deleted.
Forget goes by `.erased` too, where it went by `.forgotten`.

## Update log (2026-12-26: the web's last round)

`../web-faults.md` §2. Here: the copy confirmation (§4.4) is a `ConfirmSheet`,
with the same words and places, so no press counts until it has been up for
0.6 s (13 §1.4, 00 C-275): it opens where Next was, and the end of a double tap
on Next agreed to copy. A count in this file's sentences is in the reader's
signs ("1.214 runs" in German, 00 C-274): `HealthLinkFlow.send` and the
`HealthWords` that hold one take the locale (§9.4).

## Update log (2026-12-26: Apple Health's past)

00 I-105 settled, C-276 to C-279; `26-health-history.md` is the spec. Here: the
head, §0, §2.2, §3.1, §3.2, §3.5, §3.7, §4.1, the copy box's words (§4.4), the
outcome (§4.7), *Active here* and its toast (§5.2, §5.3), the VoiceOver order (§8),
what is kept (§9.1, §9.2), the types and `publish`'s last lines (§9.4), §9.5 steps
1, 2, 4 and 7, §10.3, §11 and §12. §9.6's vectors stand; W6's date gains its year
when it isn't this one. §10.5's policy text names no period and stands.
