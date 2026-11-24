# 25 · Apple Health: the opt-in flow

Port target: iOS 27.0, Xcode 27.1 (Swift 6.4), as every other port file.
Written 2026-10-20 from the owner decision of that day: **Apple Health
needs a clear opt-in flow, so people understand what is happening.** Checked
against Apple's DocC JSON, the HIG (Privacy, HealthKit), the App Review
Guidelines (last updated 16 October 2026), the iOS 27 release notes and the
iPhone User Guide for iOS 27. Sources and the verification log are at the
end.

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
   space with the not-encrypted sentence.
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
   (§2.3).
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
   HIG asks of a screen before a system request) → **Apple's sheet** → the
   **outcome**, which says honestly that a refused read looks the same as no
   data and, on iOS 27, how far back Apple Health shares.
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
   days only as history the person agreed to copy, `backfill: true`).
   Receipts and device-only links live in one file outside every backup.
7. **App Review** (§10): the flow is built for 5.1.1(ii)–(iv), 5.1.2(i),
   (ii), (vi), 5.1.3(i)–(ii) and 2.5.1, and for Apple's "express permission"
   rule. The remaining risk is Apple's "only share with a third party that
   provides a health or fitness service" rule against a world-readable
   network; a single flag (`FeatureFlags.healthCopying`) removes copying
   everywhere if review objects. The privacy label must declare Health and
   Fitness as soon as copying ships, and probably already does for what
   people type by hand (C-80 is understated).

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
| **Copied into the tracker, public repo** | the tracker is in the person's public repo (Public or Off your profile) | `Copied into the tracker` / `Each day’s {steps} becomes an entry in the tracker. Entries are public data, kept off your profile and the feed.` | `auto: true` entries, **`visibility: "unlisted"`** whatever the tracker's own visibility (I-44) |
| **Copied into the tracker, in a space** | the tracker is in a private space | `Copied into the tracker` / `Each day’s {steps} becomes an entry in the tracker, in its private space. {SpaceCopy.notEncrypted}` | `auto: true` entries in the space (C-28 leak rule unchanged) |

A tracker's repo is fixed at create, so one tracker only ever offers two of
the three: *Only on this iPhone* and the *Copied into the tracker* that
matches its repo. New tracker offers whichever matches the step-4 choice
(§3.2). For event presets (workouts, mindful sessions) the description says
`Each {workout} becomes an entry…` instead of `Each day’s {…}`.

Why copied entries are always written Off your profile: the feed and
profiles filter the **entry's** `visibility = 'public'` (CLAUDE.md;
`src/services/feedService.js` `loadGlobalFeed`, `loadFollowingFeed` and
`loadUserFeed`, the last also feeding a profile's tiles through
`usePeopleWeek`; sql/014 indexes the column), while challenge boards count
entries whatever their visibility (sql/020, re-created by sql/022). So the
figures reach a challenge board and the person's own devices but never a
feed or a public profile, which keeps one honest sentence for both
visibilities and avoids a daily broadcast of health figures (owner question
I-44).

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
  New tracker seeds no name for a sensitive preset, starts it Off your
  profile, and says that its name and set-up are public data (§3.2); in a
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

An event preset's noun is the one `each` reads (`Each workout`, where the
others read `Each day’s {steps}`, in every sentence of §3 to §7 that has
it); every other sentence takes its plural (`Copy your workouts into
{Workouts}?`, `Reads mindful sessions`): `HealthWords.dataName`.

Group headings (h3 in the picker): `Activity`, `Body`, `Sleep and
mindfulness`, `Workouts`, `Food and drink`, `Self care`, `Kept on this
iPhone only`. Under the last heading, once: `The app never sends these
anywhere or saves them to Apple Health.` Presets 20 §9 lists but this file
leaves out of v1: `hrvRMSSD` (offer once it has data), symptoms, medications,
the workout log dataset, calories eaten, time in daylight, walking heart
rate, the emotions log and bleeding after menopause (symptoms, medications,
calories eaten, time in daylight, walking heart rate and bleeding after
menopause have no `HealthMetric` id in 20 §4 yet); each needs its words
here first.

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
- No destination question in first run: figures are *Only on this iPhone*.
  Copying is chosen later, per tracker, in its settings.
- Weight (`sensitive: 'weight'` in `firstRunIdeas.js`) still starts Off your
  profile; `bodyMass` is an everyday metric, so its link goes in the record.
- Finish (11 §9.4): `seedOnboarding` gives each ticked tracker `health`
  (direction `read`, `publish: false`, `linkedAt` now) and its device entry
  (`syncHere: true`, the receipt of §9.2). The setup step's `joinSentence`
  treats Health-filled picks like `Bluesky posts` (never asked; held apart from `left` as `CheckinPlan.health`, whose words these are):
  `{Steps and Sleep} fill in from Apple Health, so they stay on Trackers.`
  / one pick: `{Steps} fills in from Apple Health, so it stays on
  Trackers.`

### 3.2 New tracker (12 §11): *From Apple Health*

- **Step 1** gains a wide, outlined card under *From another app*, only
  where Apple Health is available: `From Apple Health` / `Fills in from
  steps, sleep, workouts and more` (icon `ConceptIcon.health`, an SF Symbol,
  §11.5; never the Apple Health icon). `KindID.health`; deep link
  `/trackers/new?kind=health`.
- **Step 2 (Details)**, first: `What it reads` (radio `ChoiceGroup`, legend
  visible) with §2.5's groups and cards. Choosing seeds name, unit, colour,
  substrate and input from `HealthMapping` (§2.5, §11.2). A sensitive
  preset seeds **no name** (the field shows the preset's title as its
  placeholder only, so nothing is stored unless the person types it) and
  adds one note under `Name`: `Its name and how it’s set up are public
  data. Only what Apple Health fills in stays on this iPhone.` (not in a
  space, whose own note covers it); it also starts Off your profile at step
  4, like first run's sensitive ideas (11 §9.3). Then, only for a preset the
  person may save: `Save what you log here to Apple Health` (checkbox, off)
  with the preset's save line. Then `Unit`: a `Segmented` for mass, distance
  and volume (`kg` · `lb`, `km` · `mi`, `mL` · `fl oz`), else a read row
  `Unit` · `{steps}`; either way the lock `Fixed while it fills in from
  Apple Health.` The default comes from `preferredUnits(for:)` only when
  this app already asked Apple Health for that type (before any request it
  fails: "If you have never requested access for a type, this method
  returns an authorization not determined error"), else from
  `storeClock.locale.measurementSystem` (`.us`: lb, mi, fl oz; `.uk`: kg,
  mi, mL; otherwise kg, km, mL). Then `Name`, `Colour`. Blockers: `Pick
  what it reads to continue`; a sensitive preset left unnamed takes 12
  §11.4's `Name it to continue`.
- **Step 4 (When, and who sees it)**: `CheckinChoice` is blocked with `It
  fills in from Apple Health, so a check-in doesn’t ask for it.` Then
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
     then Apple's sheet (§4.6).
  3. `store.createTracker(…)` with `health` in the record (everyday) or with
     none and a device-local link (sensitive); the device entry and receipt
     (§9.2), keyed by the URI of the record it returns. It returns
     `RepoRecord?`, nil with no account (02 §1.19): then neither is written
     and the flow stops before step 4. Restricted or unavailable (§4.7): the
     tracker is created without a link.
  4. Toast, dismiss, open the tracker's page:
     - `{Steps} is ready. It fills in from Apple Health on this iPhone.`
     - copying: `{Steps} is ready. Its figures from Apple Health are copied in each day.`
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

### 3.4 Settings and You (13 §11): the *Apple Health* row

| id | Group | Title | Value | Opens | Shown |
|---|---|---|---|---|---|
| `appleHealth` | Sharing (after `Private spaces`) | `Apple Health` | `Not used`, `{1} tracker`, `{3} trackers`; nothing until the store is ready | `AppRoute.appleHealth` (§6) | Settings: where Apple Health is available, or when any tracker uses it; You: only when a tracker uses it |

The count is every tracker of this account with a link this device knows:
record links (all devices) plus this device's local links.

### 3.5 A challenge's Join sheet (13 §7.9)

The board counts entries in the account, so a tracker whose figures stay on
the device cannot count. `HealthJoinConsent.card(…)` (§9.4) decides, for each
compatible tracker card, from its `HealthLinkState`:

| Tracker's state | The card |
|---|---|
| Reads, everyday, active here, figures device-only | Description adds ` Its figures from Apple Health stay on this iPhone, so they count only once you copy them in.` A `Checkbox` inside the card, **off**: label `Copy my {steps} into {Steps}`, description public challenge `Each day’s {steps} from {1 November} becomes public data, like an unlisted link.`; group challenge `Each day’s {steps} from {1 November} goes into the group’s space.` While it is the chosen card and unticked, Join is disabled and the foot's reason (announced) reads `Tick “Copy my {steps}” to count {Steps}, or pick a new tracker.` |
| Reads, everyday, already copying (`copyingHere`), or copying held here (the record copies from another device, §5.2) | Unchanged (13's words): its figures are already copied into the account, and a Join here writes no consent, so it never moves the other device's `publishFrom` (§9.3) |
| Reads, copying switched off (`FeatureFlags.healthCopying` false, §10.2) | Disabled: `Its figures from Apple Health never leave this iPhone, so it can’t count.` |
| Linked on another device, or no Apple Health here | Disabled: `It fills in from Apple Health on another device. Join from there, or pick a new tracker.` |
| Apple Health would ask again here (`needsAccess`) | Disabled: `Apple Health needs to ask this iPhone again. Do that in {Steps}’s settings, or pick a new tracker.` |
| Sensitive preset | Disabled: `Its figures from Apple Health never leave this iPhone, so it can’t count.` |
| Save-only link | Unchanged: its entries are the person's own logs |

- The sheet's one privacy sentence stays 13's (`Joining is public: …` /
  the space version with `notEncrypted`). The checkbox description carries
  the Health consequence, which that sentence cannot show. Its `{1
  November}` is the first day the consent below copies (`pastFrom ??
  from`): the challenge's first day when it has one, earlier or later
  than today, else today.
- On Join with the box ticked, before `joinChallenge`: the consent of §9.2
  with `origin: .challengeJoin`, `from` = the later of today and the
  challenge's first day (today when it has none), and, when the challenge
  began before today, `copyPast: true` with `pastFrom` = its first day (the
  days from then to yesterday count on the board, as `backfill: true`
  entries, so they earn no XP: the levels view and `leveling.js` skip
  `backfill`); then `updateTracker` with `health.publish = true`,
  `health.publishFrom = from`, and, with `copyPast`, the copy-past job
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

- Mutating intents on a tracker that fills in from Apple Health are refused
  with the store's words: `{Steps} logs itself from Apple Health, so
  there’s nothing to log by hand.` (12 §12.2's `refusalFor` sentence, `{name}
  logs itself from {source}, so there’s nothing to log by hand.`, with
  source `Apple Health`; one sentence for the log sheet, intents and Siri).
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

### 3.7 A second device

Apple Health permission is per device; the link (everyday) is in the record;
`syncHere`, receipts and sensitive links are per device (C-66, §9.2).

| This device | What the tracker shows (page and section) | Action |
|---|---|---|
| Has Apple Health, does not sync this tracker | `Apple Health` · `On another device`; device-only: `Its figures from Apple Health show only on that device.`; copying: `Its figures are copied in from another device.`; saving: `What you log here goes into Apple Health from that device.` | `Use Apple Health on this iPhone` → the link sheet (take-over, §4) |
| No Apple Health (a Mac running the iPad app) | `Apple Health` · `On an iPhone or iPad`, with the same notes | none |
| The web | read-only display, I-13 follow-up | |

A device that does not sync a tracker runs no Health diff, so it never
deletes `auto` entries (C-8), and never publishes (no receipt). Copied
figures from another device show as ordinary entries; device-only figures
from another device do not exist here. Two devices may both sync (both run
the convergent engine; today's figure can flap while one lags, 20 §7.5,
accepted).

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
 adding copying? ──yes──▶ Copy ──Keep on this iPhone──▶ (choice.destination = device; take-over: the record's, unchanged)
   │ no                     │ Copy them
   ▼                        ▼
 Apple Health would ask (read or save type new, .shouldRequest/.unknown)?
   │ no ─────────────────────────────────────────────▶ apply ─▶ Outcome (or close + toast for removals only)
   │ yes
   ▼
 Explainer ── Continue (the only button) ──▶ Apple's sheet ──▶ apply ──▶ Outcome ── Done ──▶ closed
```

`apply` writes in one go (§9.5): the record patch, the device entry and
receipt, the queued-op purge and deletes for anything stopped, the
copy-past job, then starts or stops the sync for that tracker.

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
   - with hand-logged entries, appended: ` Days you logged by hand keep
     their entries.`
3. **Save what you log here to Apple Health** (checkbox) with the preset's
   save line. Read-only presets (steps, sleep, …): absent. Sensitive: a read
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
| Saving and copying (reading goes on) | `Stop saving {Water} to Apple Health, and keep {water} on this iPhone from now on?` | `What you log from now on stays in the tracker only. New figures stop being copied into {Water}. They show on this iPhone only.` |

Appended to the message when the tracker read device-only figures and stops
reading: ` The figures it showed from Apple Health leave the tracker, since
they were never in your account. Apple Health keeps them.`

Body, each only when it applies:

- **Copied entries** (any stored `auto` entries of this tracker, counted
  from the store): radio `ChoiceGroup`, legend `The {214} entries it
  copied`: `Keep them` / `They stay in your account as they are.` (chosen by
  default); `Delete them` / `They leave your account. Apps that already read
  them may keep a copy.`
- **Samples saved to Apple Health** (stopping saving or stopping all, count
  from a query on the tracker key, 20 §6.7): checkbox, **off**, `Also remove
  the {58} entries this app saved to Apple Health` / `Left off, they stay in
  Apple Health.` When saving is no longer allowed: disabled, description
  `Apple Health no longer lets this app change them. You can remove them in
  Apple Health.` (Apple: "If the user revokes sharing permission for an
  object type, you can no longer delete those objects.") When the count
  can't be read: `Also remove the entries this app saved to Apple Health`.

Foot: `Keep using it` (secondary) / the primary: `Stop` (all), `Stop filling
in`, `Stop saving`, `Stop copying`, `Stop saving and copying`. After a stop that is not part of a larger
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
| Take-over message | `{Water}’s figures are copied into your account from another device. From now on this iPhone copies them too.` + the public sentence | the same with the space sentence |
| Body (only when this device shows earlier days) | checkbox, **off**: `Also copy the {214} days already here` / `From {12 Mar}. Left off, copying starts today.` (ticked: the consent's `copyPast: true`, `pastFrom` = that first day) | same |
| Foot | `Keep on this iPhone` (secondary) / `Copy them` (primary) | same |

Event presets read `each {workout}` for `each day’s {water}` and `{n}
sessions` for `{n} days`. The days counted are overlay days before today on
or after `limitedFrom`; a limited window never fills the gap with zeros. No
XP, level, badge or challenge is mentioned here (5.1.1(iv): no incentive to
consent).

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
| History **[27]** (read) | `It may then ask how much history to share. The tracker fills in only as far back as you allow.` |
| Where (the screen's privacy sentence; read) | device: `What the app reads stays on this iPhone.`; copied, public: `Each day’s {water} is copied into {Water} as public data.`; copied, space: `Each day’s {water} is copied into {Water}, in its private space.` followed by `SpaceCopy.notEncrypted` |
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
| Reads, figures already there (the first read after the sheet) | `Today` · `{1,250 mL}`; `Last 7 days` `MiniBars` (labelled as 12 §10.9's preview) |
| Reads, nothing yet (refused, or genuinely empty: indistinguishable) | note: `Nothing from Apple Health yet. If you expected some, check that this app may read {water} in Settings › Privacy & Security › Health.` |
| Reads, limited window **[27]** | note: `Apple Health shares your {water} from {21 Sep}, so earlier days stay blank. To share more, change it in Settings › Privacy & Security › Health.` (a limited window means read was granted, so the nothing-yet note never shows with it) |
| Saving allowed | row `Saves to Apple Health` · `On` |
| Saving refused | row `Saves to Apple Health` · `Not allowed`, note `Apple Health doesn’t allow saving {water}. To allow it, go to Settings › Privacy & Security › Health.` + save only: ` What you log stays in the tracker.`; both: ` It only fills in from there for now.` |
| Copying | row `Its figures` · `Copied in from today` |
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
- Also affected elsewhere on the page: *How it's logged* reads `Filled in
  from Apple Health` with the lock `To log it by hand, stop it filling in
  from Apple Health.`; the unit and precision lock `Fixed while it fills in
  from Apple Health.`

### 5.2 Every state (from `HealthGate.state`, §9.4)

| State | Rows (`ListRow` read rows) | Notes | Actions (secondary sm) |
|---|---|---|---|
| Not linked, can link | `Apple Health` · `Not used` | | `Use Apple Health` → the sheet |
| Not linked, unit cannot map (water in glasses, coffee in cups: caffeine is mg). Not shown until the owner rules on which preset such a tracker is about (§12, *A tracker whose unit cannot map*): until then §5.1 shows no section for it and nothing produces `HealthOffer.newTrackerOnly` | `Apple Health` · `Not used` | `Apple Health counts {water} in mL or fl oz, not {glasses}. A new tracker from Apple Health can use it.` | `New tracker from Apple Health` → New tracker, `kind: .health` |
| Active here | `Fills in from Apple Health` · `{Water}` / `Off`; `Saves to Apple Health` · `On` / `Off` / `Not allowed`; reading: `Its figures` · `Only on this iPhone` / `Copied in since {12 Oct}`; limited: `History` · `From {21 Sep}` | sensitive locks as §4.2; `Not allowed`: `Apple Health doesn’t allow saving {water}. To allow it, go to Settings › Privacy & Security › Health.`; limited: `Earlier days stay blank. To share more, go to Settings › Privacy & Security › Health.`; nothing yet: the §4.7 note; copied, public: `PrivacyNote(kind: .offProfile)` `Copied figures are public data, like an unlisted link.`; copied, space: `PrivacyNote(kind: .space(notEncrypted:))` `Only members can ask for them.` + `notEncrypted` | `Change it` → the sheet with the current choice; `Stop using Apple Health` → §4.3 |
| Active here, copying held (the record copies, this device has no receipt or an older one) | as active, `Its figures` · `Copied in from another device` | `On this iPhone they show here only.` | `Copy from this iPhone too` → §4.4 (take-over words); `Change it`; `Stop using Apple Health` |
| Needs access here (reinstall, a new type, Apple Health would ask) | `Apple Health` · `Needs to ask again` | `Apple Health needs to ask this iPhone again before {Water} can fill in here.` | `Use Apple Health again` → explainer → sheet → outcome |
| Linked elsewhere | §3.7 | §3.7 | `Use Apple Health on this iPhone` |
| No Apple Health here | §3.7 | §3.7 | none |
| Archived | `Apple Health` · `Paused while archived` | | none (Unarchive resumes it; the forward reconcile catches up its 7-day window, 20 §7.3, and older days fill in only on this device) |

### 5.3 Stopping, and its toasts

Through §4.3. After apply:

| Done | Toast |
|---|---|
| Stop all | `{Water} no longer uses Apple Health.` |
| Stop filling in | `{Water} no longer fills in from Apple Health.` |
| Stop saving | `{Water} no longer saves to Apple Health.` |
| Stop copying | `Its figures stay on this iPhone from now on.` |
| Stop saving and copying | `{Water} no longer saves to Apple Health. Its figures stay on this iPhone from now on.` |
| + deleted copied entries | ` Deleted {214} entries.` appended |
| + removed samples | ` Removed {58} from Apple Health.` appended |
| Removing samples failed | separate error toast `Couldn’t remove what it saved to Apple Health. You can remove it in Apple Health.` |

Stopping never changes Apple Health's permission. The section's notes do
not repeat that; the review screen says it once (§6).

---

## 6. The Apple Health screen (review and revoke)

`AppRoute.appleHealth` (native-only), pushed from the Settings or You row.
Phone: a sub-page titled `Apple Health`; iPad: a 680 pt column, each
section a surface panel (13 §16.3's pattern). Owner of `HealthReview`
(§9.4).

| Part | Content |
|---|---|
| Title (h1) | `Apple Health` |
| Empty (no link anywhere) | `EmptyState(icon: .health, title: "No tracker uses Apple Health", message: "A tracker can fill in from steps, sleep, workouts and more, or save what you log.")` + `New tracker from Apple Health` (secondary sm) |
| `On this iPhone` (h2) | one `ListRow` per tracker this device syncs, sorted by name (`jsLocaleCompare`): `RowIcon` in the tracker's label with its glyph, title the name, subtitle `HealthWords.reviewLine` (below), chevron → the tracker's Apple Health section. Swipe action `Stop` and accessibility action `Stop using Apple Health` → §4.3 |
| `On other devices` (h2) | trackers whose record has a link this device does not sync; subtitle with `that device` for `this iPhone`; trailing `Use here` (secondary sm, label `Use Apple Health for {Steps} on this iPhone`) → take-over |
| `What Apple Health allows` (h2) | `Apple Health decides what this app may read and save. Stopping a tracker here doesn’t change that; only you can, in Settings › Privacy & Security › Health, or in Apple Health: tap Summary, then your picture or initials, then Apps.` |
| `How this app uses Apple Health` (`ConceptDisclosure`, closed) | the six facts below |
| `Stop everything` (secondary sm, last; only with a link) | → the stop-all confirm below |

`HealthWords.reviewLine` joins parts with ` · `: the read part `Reads
{steps}` (`Reads {state of mind}`), the save part `saves what you log`
(after a read part, joined with `, `: `Reads water, saves what you log`;
alone `Saves what you log`), the figures part `Only on this iPhone` /
`Copied into the tracker` / `Copied in from another device`, and a status
when one applies: `Needs to ask again`, `Saving not allowed`, `Paused while
archived`.

The disclosure's facts (Apple: "You must clearly disclose to the user how
you and your app will use their HealthKit data"; kept behind a disclosure so
the screen itself stays to what changes what you do):

1. `It reads only the types you link to a tracker, and only to fill that tracker in.`
2. `What it reads stays on this iPhone unless you copy a tracker’s figures in. Copied figures are public data, or stay in the tracker’s private space.` + `SpaceCopy.notEncrypted` (where spaces are supported; without spaces the sentence ends at `public data.`)
3. `Reproductive health, state of mind, heart and blood pressure readings and alcohol never leave this iPhone.`
4. `It saves to Apple Health only what you log, never a figure it worked out.`
5. `It never uses Apple Health data for ads or marketing, never sells it, and shares it only as you choose here.`
6. `It keeps nothing from Apple Health in iCloud.`

**Stop everything** (`ConfirmSheet`, `.warning` on appear):

| Part | Text |
|---|---|
| Title | `Stop using Apple Health?` |
| Message | `All {3} trackers stop using Apple Health. Those that filled in from it are logged by hand from now on. What Apple Health allows this app stays as it is until you change it in Settings › Privacy & Security › Health.` (one tracker: `1 tracker stops using Apple Health. If it filled in from Apple Health, it’s logged by hand from now on. What Apple Health allows …`) (Apple: the app "appears in the Health app's Sources tab, even if the person didn't allow permission", so the app never says Apple Health will stop listing it) |
| Body | the copied-entries radio (`The {214} entries copied into {2} trackers`), the samples checkbox (§4.3), and the line `Anything linked only on another device stays linked there.` |
| Foot | `Keep using it` / `Stop everything` (not `Keep them`, which is the radio's first choice in the body) |
| After | every link of this account removed (record patches and device entries) and this account's overlay deleted; observers rebuilt from what other accounts on this device still link: none → observers stopped, `disableAllBackgroundDelivery()` (async throws), anchors and hashes deleted; else `disableBackgroundDelivery(for:)` for each type no one links any more (as sign-out, §7); toast `Nothing uses Apple Health now.` |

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
| Check-ins (I-16) | a tracker that fills in is never asked (`logsItself`); a save-only tracker is asked as usual. A check-in's setup says why beside it (04 `notAskedWhy`, the connected row's words): `Logs itself from Apple Health, so a check-in doesn’t ask it` (`checkinSetupWhy`). 11 §14's proposed `From Health: {71.4 kg}` pick is **dropped**: picking it would publish a Health figure as a hand entry without consent |
| Log sheet, intents | the `logsItself` refusal (§3.6) |
| Sharing, *Posting to Bluesky* (12 §10.8) | device-only: `Its figures come from Apple Health and stay on this iPhone, so nothing posts to Bluesky.`; copying: 12 §10.8's connected sentence with Apple Health as its source, `It logs itself from Apple Health, so there is nothing to post to Bluesky as you log.` (copied entries are `auto`, which never auto-share) |
| Composer, board and chart *Share* (06 `ShareCompose`, 12 §5) | refused for a device-only Health tracker: the share action is not offered (no new copy); a post never carries a figure `HealthGate.mayLeaveDevice` refuses |
| Export (12 §10.10) | appended to the export note for a device-only tracker: `Its figures from Apple Health stay on this iPhone, so they aren’t in the file.` (replaces `Nothing logged yet, so nothing to export.` when it has no stored entries). *Your data* reads stored entries only |
| Delete (12 §10.10) | the delete sheet's body gains the §4.3 samples checkbox (off) when this app saved any; deleting also removes the tracker's device entry and overlay, and rebuilds the observers |
| Duplicate, *Track this too*, challenge templates, Discover saves | the copy never carries `health` or a local link (challenge templates already can't: `TEMPLATE_KEYS` in `src/utils/challenge.js` is a whitelist without `health`); toast after duplicating a linked tracker `Made {Steps copy}. The copy doesn’t use Apple Health.` |
| Widgets, controls, Live Activity, Spotlight, intents | §3.6 |
| Leveling | overlay entries never score (leveling reads stored entries); copied `auto` entries score like connection entries (parity; I-43). Never mentioned at consent |
| Feed and profiles | copied entries are written Off your profile (§2.2), so they never reach a feed or a public profile. Nor does a visitor's view of the tracker show them, signed in or signed out (D-22): someone else's tracker, and every tracker page and its history signed out, draws the record's setup (`What it tracks`, `Goal`, `Who can see it`, `Whose it is`) and never its entries (web `screens/tracker/RemoteTracker.jsx`, which `Tracker.jsx#PublicTracker` renders for both addresses) |
| Sign-out (13 §12.10) | warning line when this device has links: `This iPhone stops reading Apple Health for this account and forgets which trackers use it here.`; sign-out stops observers, clears this account's overlay and device entries, and deletes anchors and hashes when no account here has a link |
| Logs | `LogSink`/`os.Logger` never record a figure, a metric with a date, or a sample's source; counts and states only |
| Foundation Models | the on-device features of 22 read `effectiveEntriesByTracker`, so they may see device-only figures; never Private Cloud Compute (I-19); generated text that could quote a device-only figure (a reflection, a chart reading, alt text) is never written to a record (I-20's device-only default) |

---

## 8. Accessibility, haptics, themes, iPhone and iPad

**VoiceOver order** (focus starts at the first item):

| Screen | Order |
|---|---|
| Choose | title → *What it uses* group (legend, cards) → *Fill it in* checkbox → *Save* checkbox or its locked row and lock note → *Where its figures go* group → the both-note → `Cancel`, `Next`. A blocked Next announces the blocker and focuses the first checkbox |
| Stop | title → message → the entries radio group → the samples checkbox → `Keep using it` → the primary |
| Copy | title → message → space note and not-encrypted sentence → the copy-past checkbox → `Keep on this iPhone` → `Copy them` |
| Explainer | title → each line in order → `Continue` (hint `Opens Apple Health’s request`). No way out before Apple's sheet, as the HIG asks of a pre-alert screen: the view adds `.accessibilityAction(.escape) {}` so the two-finger scrub does nothing (whether `interactiveDismissDisabled(true)` alone blocks it is **[unverified]**, §12 item 7); Apple's sheet that follows carries *Don't Allow* |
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
| Device-only figures | `HealthOverlay` cache `health-overlay.json` (C-81) | no |
| Copied figures | `auto: true` entries (`backfill: true` for days before `publishFrom`), `visibility: "unlisted"`, in the tracker's repo or space | yes, by consent only |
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
    "at://did:plc:abc/to.atpota.tracker.number/3l2x": {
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
          "origin": "settings"
        }
      }
    },
    "at://did:plc:abc/to.atpota.tracker.list/3l2y": {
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
- Written through on every change (small file; consent must be durable
  before a publish), atomically, by the app's `HealthDeviceFileStore`.
  Read synchronously at launch, because `startObservers()` runs in
  `didFinishLaunching` (20 §5.4), before the store has applied its snapshot
  (02 `initialize` runs once the session resolves). So `linkedMetrics()`
  reads only this file: each entry mirrors its effective link's `metric`
  (written by `apply`, and refreshed when a load brings a changed record
  link), across every account on the device; the observer only marks days
  dirty, and the store processes the signed-in account's trackers.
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
  What decodes (Build corrections): an optional key (`trackers`, `metric`,
  `localLink`, `limitedFrom`, `receipt`, `explainedAt`, `requestedAt`,
  `copy`, `pastFrom`) that is missing or `null` is nothing there, and a key
  this build does not know is passed over; a required key (`version`,
  `syncHere`, `wordsVersion`, `requestedRead`, `requestedSave`,
  `confirmedAt`, `from`, `copyPast`, `repo`, `origin`) that is missing or
  `null`, or a value of the wrong kind (a `syncHere` that is no Boolean, a
  `repo` with no case), makes the whole file one that doesn't decode, so no entry is read by
  halves and written back by halves. `HealthDeviceState(fileData:)` is nil
  for such a file, which is how the store tells it from an empty one.
  `encoded()` writes every key, `null` for a value there is none of, as the
  example above has it.
- A receipt is evidence of what this device showed and when: `explainedAt`
  and `requestedAt` record the explainer and the request; `copy` records the
  copy consent, its words version, the consent day (`from`), how far back
  it agreed to copy history (`copyPast`, `pastFrom`), and the repo it was
  given for.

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
    public static let shipping: HealthFlags  // FeatureFlags.healthCopying, HealthWords.consentVersion;
                                             // declared in an extension in HealthWords.swift (Build corrections)
}
public enum HealthPresetGroup: String, Sendable, Hashable, CaseIterable {
    case activity, body, sleepAndMindfulness, workouts, foodAndDrink, selfCare, keptHere }
public struct HealthPreset: Sendable, Hashable, Identifiable {
    public let id: String; public let metric: String; public let group: HealthPresetGroup; public let isEvent: Bool }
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
    public static func candidates(for tracker: TrackerRef) -> [HealthPreset]  // via HealthMapping (20 file, new: §11.2)
}

// Util/Health/HealthAccess.swift (owner 25): the seam to HealthKit's status calls; the app's
// `nonisolated struct HealthAccessProbe` implements it (§9.7). Metric ids in, never HealthKit types.
public protocol HealthAccess: Sendable {
    func isAvailable() -> Bool
    func requestStatus(read: Set<String>, save: Set<String>) async -> HealthRequestStatus   // a throw → .unknown
    func saveStatus(_ metrics: Set<String>) -> HealthSaveStatus
    func limitedFrom(_ metrics: Set<String>, cal: JSCalendar) async -> [String: String]     // metric id → first whole known day
}

// Util/Health/HealthConsent.swift (owner 25)
public enum HealthWhere: String, Sendable, Hashable, Codable { case device, tracker }
public enum HealthRepo: String, Sendable, Hashable, Codable { case publicRepo, personalSpace, groupSpace }
    // + init(space: String?): the kind of a tracker's repo from `RepoRecord.spaceURI` (Build corrections)
public enum ConsentOrigin: String, Sendable, Hashable, Codable { case newTracker, settings, takeOver, challengeJoin, firstRun }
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
    public init(…)
}
public struct HealthDeviceState: Sendable, Hashable, Codable {
    public static let currentVersion = 1
    public var version: Int; public var trackers: [String: HealthDeviceEntry]
    public init(version: Int = HealthDeviceState.currentVersion, trackers: [String: HealthDeviceEntry] = [:])
    public init?(fileData: Data)                                      // nil: not a device file of this version (§9.2)
    public static func decode(_ data: Data?) -> HealthDeviceState     // lenient (§9.2)
    public func encoded() -> Data                                     // sorted keys
    public func linkedMetrics() -> Set<String>                        // `metric` of every syncHere entry; no store needed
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
    public init(…)
}
public struct HealthDeviceFacts: Sendable, Hashable {
    public var available: Bool; public var request: HealthRequestStatus; public var save: HealthSaveStatus
    public var hasFigures: Bool; public var device: DeviceWord
    public init(…)
}
public enum HoldReason: String, Sendable, Hashable, CaseIterable {
    case notLinked, noRead, noSave, unavailable, notSyncedHere, archived, sensitive, copyingOff,
         deviceOnly, noConsentHere, staleConsent, repoChanged, beforeFrom, derived, needsAccess, notAllowed }
public enum PublishMode: String, Sendable, Hashable { case forward, copyPast }
public enum ReadDecision: Sendable, Hashable { case read(toOutbox: Bool), skip(HoldReason) }
public enum SaveDecision: Sendable, Hashable { case save, hold(HoldReason) }
public enum PublishDecision: Sendable, Hashable { case publish(backfill: Bool), hold(HoldReason) }
public enum FiguresWhere: Sendable, Hashable { case notApplicable, device(locked: Bool), copied(since: String), copiedElsewhere }
public enum SavingState: String, Sendable, Hashable { case off, on, notAllowed, locked }
public struct HealthLinkSummary: Sendable, Hashable {
    public var preset: String; public var read: Bool; public var save: Bool; public var figures: FiguresWhere }
public struct HealthActiveLink: Sendable, Hashable {
    public var summary: HealthLinkSummary; public var saving: SavingState
    public var limitedFrom: String?; public var nothingYet: Bool }
public enum HealthOffer: Sendable, Hashable { case noOffer, link([String]), newTrackerOnly(unit: String) }   // not `none` (00 §6.4 pitfall 2)
public enum HealthLinkState: Sendable, Hashable {
    case notLinked(HealthOffer), unavailableHere(HealthLinkSummary), elsewhere(HealthLinkSummary)
    case needsAccess(HealthLinkSummary), active(HealthActiveLink), paused(HealthLinkSummary) }
public struct HealthEffectiveLink: Sendable, Hashable { public var link: HealthLink; public var source: HealthLinkSource }
public enum HealthGate {
    public static func effectiveLink(record: HealthLink?, device: HealthDeviceEntry?) -> HealthEffectiveLink?
    public static func read(link: HealthLink?, source: HealthLinkSource?, entry: HealthDeviceEntry?,
                            tracker: HealthTrackerFacts, available: Bool, flags: HealthFlags) -> ReadDecision
    public static func save(link: HealthLink?, source: HealthLinkSource?, entry: HealthDeviceEntry?,
                            tracker: HealthTrackerFacts, isAuto: Bool, status: HealthSaveStatus) -> SaveDecision
    public static func publish(link: HealthLink?, source: HealthLinkSource?, entry: HealthDeviceEntry?,
                               tracker: HealthTrackerFacts, day: String, mode: PublishMode, flags: HealthFlags) -> PublishDecision
    public static func state(link: HealthLink?, source: HealthLinkSource?, entry: HealthDeviceEntry?,
                             tracker: HealthTrackerFacts, facts: HealthDeviceFacts, offer: HealthOffer, flags: HealthFlags) -> HealthLinkState
    public static func mayLeaveDevice(link: HealthLink?, source: HealthLinkSource?, flags: HealthFlags) -> Bool  // posts, exports
    public static func onGlanceSurfaces(link: HealthLink?, source: HealthLinkSource?) -> Bool                   // widgets, Siri, Spotlight
}

// Util/Health/HealthLinkFlow.swift (owner 25)
public struct HealthLinkFlow: Sendable, Hashable {
    public enum Origin: String, Sendable, Hashable { case newTracker, settings, takeOver, firstRun }
    public enum Step: String, Sendable, Hashable { case choose, confirmStop, confirmCopy, explain, waiting, outcome, closed }
    public let origin: Origin; public private(set) var step: Step
    public private(set) var original: HealthChoice?; public private(set) var choice: HealthChoice
    public private(set) var blocker: String?; public private(set) var outcome: HealthOutcome?
    // what the view model tells it (as built, Build corrections)
    public var trackerName: String; public var device: DeviceWord; public var locale: Locale
    public private(set) var others: [HealthChoice]       // first run: the picks after `choice`
    public var consentHere: Bool                         // this device holds a consent the gate accepts (default false)
    public var pastFrom: String?                         // the first earlier day shown, for the copy-past box
    public var savedCount: Int?                          // samples this app saved, for the stop toast
    public var saveStatus: HealthSaveStatus              // saving now, for an outcome reached without asking
    public private(set) var requestAll: Bool             // take-over, ask-again: every type of the choice
    public init(origin: Origin, original: HealthChoice?, choice: HealthChoice, tracker: String, words: HealthWords.Context)
    public static func firstRun(_ picks: [HealthChoice], words: HealthWords.Context) -> HealthLinkFlow
    public static func stopping(_ original: HealthChoice, tracker: String, words: HealthWords.Context) -> HealthLinkFlow  // §5.2's Stop
    public static func askAgain(_ choice: HealthChoice, tracker: String, words: HealthWords.Context) -> HealthLinkFlow   // needsAccess
    public var requestRead: [String] { get }; public var requestSave: [String] { get }   // metric ids this change asks for
    public var stopping: HealthWords.Stopping? { get }; public var figuresLeave: Bool { get }
    public var copyAdded: Bool { get }; public var copyTakesOver: Bool { get }; public var presets: [HealthPreset] { get }
    public var openingEffects: [HealthFlowEffect] { get }   // run once as the sheet appears: `stopping`'s `.warning`
    public mutating func send(_ event: HealthFlowEvent, now: Date, cal: JSCalendar,
                              tracker: HealthTrackerFacts, flags: HealthFlags) -> [HealthFlowEffect]
}
public enum HealthFlowEvent: Sendable, Hashable {
    case setPreset(String), setRead(Bool), setSave(Bool), setDestination(HealthWhere), setCopyPast(Bool)
    case next(request: HealthRequestStatus)
    case confirmStop(keepCopied: Bool, removeSaved: Bool), cancelStop
    case confirmCopy, keepOnDevice, continueToSystem, systemFinished(HealthSystemResult), retry, done, cancel }
public enum HealthSystemResult: Sendable, Hashable {
    case completed(save: HealthSaveStatus, limitedFrom: String?), restricted, unavailable, failed }
public enum HealthOutcome: Sendable, Hashable {
    case linked(save: HealthSaveStatus, limitedFrom: String?), restricted, unavailable, failed }
public struct HealthApply: Sendable, Hashable {
    public var choice: HealthChoice?          // nil = unlink
    public var linkIn: HealthLinkSource       // record (everyday) or device (sensitive)
    public var consent: CopyConsent?          // a new copy consent for this device
    public var stopCopying: Bool; public var deleteCopied: Bool; public var removeSaved: Bool
    public var receiptRequest: HealthReceipt? // explainedAt/requested… when Apple Health was asked
    public var limitedFrom: String?
    public init(choice: HealthChoice?, linkIn: HealthLinkSource, consent: CopyConsent? = nil, stopCopying: Bool = false,
                deleteCopied: Bool = false, removeSaved: Bool = false, receiptRequest: HealthReceipt? = nil, limitedFrom: String? = nil)
}
public enum HealthFlowEffect: Sendable, Hashable {
    case requestAccess(read: Set<String>, save: Set<String>)   // metric ids; the app maps them to HK types
    case apply(HealthApply)
    case recordRequest(HealthReceipt)   // first run: kept by FirstRunViewModel, written at seeding (§3.1)
    case haptic(HapticIntent), announce(String), toast(String), close }

// Util/Health/HealthJoinConsent.swift (owner 25)
public struct CheckboxWords: Sendable, Hashable { public var label: String; public var description: String }
public enum HealthJoinConsent {
    public struct Card: Sendable, Hashable {
        public var descriptionSuffix: String?; public var checkbox: CheckboxWords?
        public var disabledReason: String?; public var blocker: String?
        public static let unchanged: Card }                 // all nil: 13's card
    public static func card(state: HealthLinkState, preset: HealthPreset, trackerName: String, challengeStart: String?,
                            today: String, isGroup: Bool, device: DeviceWord, words: DateWords, flags: HealthFlags) -> Card
    public static func consent(challengeStart: String?, today: String, repo: HealthRepo, now: Date) -> CopyConsent
}

// Util/Health/HealthReview.swift (owner 25)
public enum HealthReview {
    public struct Row: Sendable, Hashable, Identifiable {
        public var id: String; public var name: String; public var label: TrackerLabel?; public var line: String; public var here: Bool }
    public struct Sections: Sendable, Hashable { public var here: [Row]; public var elsewhere: [Row]; public var isEmpty: Bool { get } }
    public static func rows(trackers: [TrackerRef], device: HealthDeviceState, facts: [String: HealthDeviceFacts],
                            flags: HealthFlags, words: HealthWords.Context) -> Sections
    public static func settingsValue(linkedCount: Int?) -> String?     // nil while loading
    public static func linkedCount(trackers: [TrackerRef], device: HealthDeviceState) -> Int   // §3.4's count
}

// Util/Health/HealthWords.swift (owner 25): every string of §2–§8
public enum HealthWords {
    public struct Context: Sendable { public var device: DeviceWord; public var dates: DateWords; public var spaces: Bool }  // not Hashable: DateWords isn't
    public static let consentVersion = 1
    // one function per table row of §2–§8, e.g.
    public static func copyCard(_ p: HealthPreset, repo: HealthRepo) -> String
    public static func copyConfirm(_ p: HealthPreset, tracker: String, repo: HealthRepo, groupName: String?, takeOver: Bool, _ c: Context) -> TitleAndMessage
    public static func explainer(_ ps: [HealthPreset], trackers: [String], read: Bool, save: Bool, where: HealthWhere, repo: HealthRepo, firstRun: Bool, _ c: Context) -> [String]
    public static func nothingYet(_ p: HealthPreset) -> String
    public static func limited(_ p: HealthPreset, from: String, _ c: Context) -> String
    public static func reviewLine(_ s: HealthLinkSummary, status: HoldReason?, here: Bool, _ c: Context) -> String
    // … (the rest of the tables, one function each)
}
```

`(title:, message:)` returns a small struct in the real file (tuples are not
`Hashable`, 00 §6.4 pitfall 6); the sketch abbreviates. `effectiveLink`
returns one too, `HealthEffectiveLink` (Build corrections).

**The gate's order** (first hold wins; this order is the contract the
vectors test):

`publish`: no link → `notLinked`; direction `write` → `noRead`; tracker
missing → `notLinked`; archived → `archived`; tier sensitive or source
`device` → `sensitive`; `!flags.copying` → `copyingOff`; `link.publish !=
true` → `deviceOnly`; `entry?.syncHere != true` → `notSyncedHere`; no
`receipt.copy` → `noConsentHere`; `copy.wordsVersion <
flags.minimumWordsVersion`, or `copy.from < link.publishFrom` (copying was
turned off and on again after this device agreed, §9.3) → `staleConsent`;
`copy.repo != tracker.repo` → `repoChanged`; `day >= copy.from` →
`publish(backfill: false)`; an earlier day: in `.copyPast` with
`copy.copyPast` and `copy.pastFrom != nil` and `day >= copy.pastFrom` →
`publish(backfill: true)`, else `beforeFrom`. (The record's `publishFrom`
is only ever the consent day of the device that turned copying on, so a
take-over device copies from its own consent day; the days between were
copied by the other device.) Beside the order, each failing safe (Build
corrections): a link whose `source` is not `record` is `sensitive`, in
`save` too; a `copy.from` that is no day key is `noConsentHere`; a
`publishFrom` key holding anything but a day key is `staleConsent`; a `day`
or a `pastFrom` that is no day key is `beforeFrom`; and in `save`, after
`sensitive`, a link whose row of `HealthMapping` only reads (§2.5 gives it
no save line), or whose row cannot be told, is `noSave`.

`save`: no link or direction `read` → `noSave`; not `maySave` → `sensitive`;
`isAuto` → `derived` (20 invariants 1 and 3); archived → `archived`; not
synced here → `notSyncedHere`; status `notDetermined` → `needsAccess`;
`denied` → `notAllowed`; otherwise `save`.

`read`: no link or direction `write` → `skip(noRead)`; `!available` →
`skip(unavailable)`; not synced here → `skip(notSyncedHere)`; archived →
`skip(archived)`; otherwise `read(toOutbox:)` with `toOutbox` = `publish`
would copy a day on or after the consent day (`read` takes no day: the
tracker exists and every hold before `beforeFrom` passes; each entry is
still asked for by its own day). `read` gates
deriving figures only: a `write` link's own-deletion feed (20 §4
`requestAccess` comment, §7.4 tombstones) still runs, since it reads only
this app's own samples and writes nothing off the device.

`mayLeaveDevice`: true only when the effective link is nil, or reads
nothing (`write`), or is everyday, record-held and `publish == true`.
`onGlanceSurfaces`: false for a sensitive or device-held link, else true.

`state` (as built, Build corrections; the first that applies, the middle
three in `read`'s order): no link, or the tracker missing → `notLinked`
with the `offer` as given, or `noOffer` where Apple Health is not available
or the tracker is missing; `!facts.available` → `unavailableHere`;
`entry?.syncHere != true` → `elsewhere`; archived → `paused`;
`facts.request == .shouldRequest`, or `save` for a hand entry says
`hold(needsAccess)` → `needsAccess` (`unknown` alone is not it); otherwise
`active`. `effectiveLink`: the device's `localLink` where the entry has
one, else the record's. `figures`: a link that reads nothing →
`notApplicable`; sensitive or device-held → `device(locked: true)`;
`!flags.copying` or `publish != true` → `device(locked: false)`; a device
that does not sync it → `copied(since: publishFrom)`, or `copiedElsewhere`
when the record names no day; its consent missing, stale or for another
repo → `copiedElsewhere`; otherwise `copied(since:)` the record's
`publishFrom`, or the consent day when the record names none. `saving`:
`on` when `save` says `.save`, `notAllowed` for `hold(notAllowed)`,
otherwise `locked` for a sensitive or device-held link and `off` for the
rest. `limitedFrom` (a day key, else nil) and `nothingYet` (no figure and
no `limitedFrom`) are for a link that reads. `summary.preset`:
`HealthMapping.row(for:)`'s id, else the metric's first row, else the
metric.

### 9.5 How the sync engine checks consent before every publish

In `Store/TrackerStore+Health.swift` (02 file, 20 engine, this gate):

1. **Reading.** For each tracker, `HealthGate.read`. `skip` → no figure
   query for it (a `write` link's own-deletion feed still runs, §9.4).
   `read` → 20's queries, then the derived set goes **always** into
   `HealthOverlay` (this device's view).
2. **Publishing.** Each derived entry is checked with `HealthGate.publish(…,
   day: entry.date, mode:)`; only `.publish` entries go into
   `AutoEntryDiff.diff(…, mode: .health(deletableDays:))`, with
   `deletableDays` limited to published days the window vouches for. Puts are
   stamped `auto: true`, `backfill` from the decision, `visibility:
   "unlisted"`. A held entry is never enqueued; it stays in the overlay.
3. **The view.** `effectiveEntriesByTracker`: for a tracker this device
   reads, its stored entries with each stored `auto` entry replaced by the
   overlay entry of the same rkey, plus the overlay entries that match no
   stored entry; an overlay entry whose rkey matches a stored **manual**
   entry is dropped (a hand-logged number day keeps its entry, as C-9's
   diff skips it). For every other tracker, stored entries only. This
   replaces C-81's "overlay only while `publish != true`" rule: with consent
   checked per device and per day, one tracker can hold copied days and
   held days at once, and the old rule hid the held days wherever the
   record says `publish`.
4. **The drain re-checks** at flush: a put of an entry record with `auto ==
   true` whose tracker has an effective Health link is sent only if
   `HealthGate.publish` still says `.publish` (mode from the op's `backfill`);
   otherwise it is dropped with a log line (reason only). Deletes always go.
5. **Stopping purges** the outbox: stop copying, stop reading, unlink and
   stop everything remove queued puts of that tracker's `auto` entries
   (`Outbox.removeQueued(where:) throws`, new beside 02's `delete(key:)`:
   one `{"del": key}` log line per op; §11.5), then enqueue the chosen
   deletes. A put the drain already sent cannot be recalled: it lands as
   one more copied entry, which *Delete them* also removes.
6. **Saving.** Before every `HealthSource.save`, `HealthGate.save`; `hold`
   leaves the entry unsaved (the mirror pass saves it later if the hold
   clears, 20 §6.1's hash map makes that idempotent).
7. **Consent order.** `apply` writes the device receipt first (synchronous,
   durable), then the record patch (optimistic, outbox), then starts the
   copy-past job (`.copyPast` mode) if chosen, so the gate already passes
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
   That is what the both-note of §4.2 tells the person. The exemption is
   one predicate, `HealthGate.acceptsHandInput(link:source:entry:tracker:status:)`
   (true only for a `both` link where `save(…, isAuto: false, …)` says
   `.save`), built in unit 3p, which holds the save status. Every input
   surface takes its answer: `OneTap.action(for:)`, `Readings.quickInputFor`
   and `pickerBounds`, and the store's refusals. Until 3p a `both` link
   takes no hand input anywhere. The check-in exclusion and the
   `· automatic` words stay on `logsItself`: this step is about input only.
9. **Signed out, and writes the server refuses.** With no account (02
   §1.19, `noAccount`: the web's `trackerStore.js` guard), every store
   action this flow reaches (`updateTracker`, `seedOnboarding`,
   `createTracker`) returns its refusal before any optimistic change, and
   the engine's pass returns before it derives anything, as the web's
   `syncConnectedTracker` does (`if (!agent || !did) return { ok: false }`).
   No signed-out screen offers the flow (the
   D-22 public pages carry no Apple Health surface, §3.5, §7), and sign-out
   has already stopped the observers and removed this account's device
   entries and overlay (C-47), so a background wake that still arrives
   copies nothing. A record patch the server turns down for good (a 4xx the
   drain drops; 02's `refused`, `wasRefused`) is put back to the server's
   copy by the reload, and `HealthGate.effectiveLink(record:device:)` reads
   that copy: turning copying on that the server refused copies nothing,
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
`available: false` → `.skip(.unavailable)`; R5 entry nil → `.skip(.notSyncedHere)`.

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

**Flow** (`HealthLinkFlow`)

| # | Start | Events | Expected step and effects |
|---|---|---|---|
| F1 | settings, original nil, choice `{water, read, save, device}` | `next(.shouldRequest)` | `.explain`; no effects |
| F2 | F1 | `continueToSystem` | `.waiting`; `[.requestAccess(read: ["water"], save: ["water"])]` |
| F3 | F2 | `systemFinished(.completed(save: .allowed, limitedFrom: nil))` | `.outcome(.linked(save: .allowed, limitedFrom: nil))`; `[.apply(choice, linkIn: .record, consent: nil, receiptRequest: set), .haptic(.success), .announce("Water uses Apple Health")]` |
| F4 | choice `{steps, read, destination: tracker}`, original nil | `next(.unnecessary)` | `.confirmCopy` |
| F5 | F4 | `keepOnDevice` | `.outcome` path with `destination = .device`; `[.apply(…, consent: nil), .haptic(.success), .announce("Steps uses Apple Health")]` (no request: unnecessary) |
| F6 | F4 | `confirmCopy` | `.outcome`; `.apply` carries `consent {from: "2026-10-20", copyPast: false, repo: publicRepo, origin: settings}`, then the outcome's haptic and announcement as F5 |
| F7 | original `{steps, read, tracker}`, choice `{steps, read, device}` | `next(.unnecessary)` | `.confirmStop`; `[.haptic(.warning)]` |
| F8 | F7 | `confirmStop(keepCopied: true, removeSaved: false)` | `.closed`; `[.apply(stopCopying: true, deleteCopied: false), .toast("Its figures stay on this iPhone from now on."), .close]` |
| F9 | choice `{stateOfMind, read}` | `setDestination(.tracker)`, `setSave(true)` | choice unchanged (`device`, `save: false`) |
| F10 | F1 → F2 | `systemFinished(.restricted)` | `.outcome(.restricted)`; no `.apply`; `[.announce("Apple Health isn’t available")]` |
| F11 | choice `{water, read: false, save: false}` | `next(.unknown)` | stays `.choose`; `blocker = "Choose at least one to continue"`; `[.announce(blocker)]` |
| F12 | first run, choices for `[steps, sleep]` | `next(.shouldRequest)`, `continueToSystem`, `systemFinished(.completed(save: .notApplicable, limitedFrom: nil))` | `.closed` (no outcome step); `[.recordRequest(receipt with requestedRead ["steps", "sleep"]), .close]`; no `.apply` (seeding writes the links) |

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

**Device state**

| # | Case | Expected |
|---|---|---|
| D1 | encode §9.2's example, decode it | equal; `encoded()` byte-stable (sorted keys) |
| D2 | `decode(nil)`, `decode("{")`, `decode({"version": 2})` | empty state, `version 1` |
| D3 | `linkedMetrics()` of D1 (no store, no record links) | `["menstrualFlow", "steps"]` |
| D4 | `removeAll(did: "did:plc:abc")` | no trackers left |
| D5 | D1 plus `at://did:plc:abc/space/to.atpota.tracker.group/3k1/did:plc:bob/to.atpota.tracker.number/3l2z`, then `removeAll(did: "did:plc:bob")` | only the `3l2z` key goes; `removeAll(did: "did:plc:abc")` keeps it |
| D6 (`HealthDeviceStoreTests`) | a file whose `read()` throws, then `update(…)` | state changes in memory, nothing written; after `reload()` reads it, writes resume; a file of another version is moved aside before the first write |

**Review**: Q1 trackers `["Water", "steps", "Äpfel"]` (all here) sort by
`jsLocaleCompare` as `Äpfel, steps, Water`; Q2 a record link not in the
device state lands in `elsewhere`.

### 9.7 App-side glue (app target, Apple-only)

| File | Job |
|---|---|
| `Platform/Health/HealthAccessProbe.swift` | `nonisolated struct HealthAccessProbe: HealthAccess` (§9.4): `isAvailable()` (`isHealthDataAvailable()`), `requestStatus(read:save:)` (`statusForAuthorizationRequest(toShare:read:) async throws`, a throw → `.unknown`), `saveStatus(_:)` (`authorizationStatus(for:)` of every share type: none → `.notApplicable`; all `.sharingAuthorized` → `.allowed`; else any `.sharingDenied` → `.denied`; else `.notDetermined`), `limitedFrom(_:cal:)` (`earliestAuthorizedSampleDate(for:) async throws` **[27]**; per metric the **latest** boundary across its types, since a day is known only when every type it reads is; then the first whole local day: the boundary's `cal.dayKey` when the boundary is that day's local midnight, else the next day, because HealthKit compares the boundary with each sample's end date and a part day would show a partial total) |
| `Platform/Health/HealthDeviceFileStore.swift` | `nonisolated struct HealthDeviceFileStore: HealthDeviceFile` over `Application Support/health-device.json`: `read()` returns nil when the file is absent and throws when it exists but can't be read; atomic writes (`[.atomic, .completeFileProtectionUntilFirstUserAuthentication]`), `isExcludedFromBackup = true` after each write (an atomic write replaces the file, and Apple notes some operations reset the flag); `moveAside()` renames to `health-device.unreadable.json` |
| `Screens/Health/HealthExplainerView.swift` | the explainer; owns the `@State` trigger and `.healthDataAccessRequest(…)`; completion → `Task { @MainActor in … }` → probe save status and limited dates → `flow.send(.systemFinished(…))` |
| `Platform/Health/HealthLinkRegistry.swift` (20) | `linkedSampleTypes()` reads `HealthDeviceState.linkedMetrics()` from the file synchronously (no `UserDefaults`, no store) |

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

> This app is a tracker for habits and health, built on the AT Protocol: a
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
| Independently of Apple Health: what people type into health trackers (weight, mood, runs) is indexed by the AppView, which this app's developer runs | already "user provided health … data": Health and Fitness should be declared now, with User ID, Name, Photos or Videos and Other User Content, each Linked, App Functionality. **C-80's "empty until I-12" understates the label**; the owner (or counsel) confirms |
| Sensitive Info ("pregnancy or childbirth information", …) | not declared: sensitive types never leave the device |

`Tracker/Resources/PrivacyInfo.xcprivacy`, `NSPrivacyCollectedDataTypes`
(keys verified against Apple's manifest reference):

```xml
<dict>
  <key>NSPrivacyCollectedDataType</key><string>NSPrivacyCollectedDataTypeHealth</string>
  <key>NSPrivacyCollectedDataTypeLinked</key><true/>
  <key>NSPrivacyCollectedDataTypeTracking</key><false/>
  <key>NSPrivacyCollectedDataTypePurposes</key>
  <array><string>NSPrivacyCollectedDataTypePurposeAppFunctionality</string></array>
</dict>
<!-- and the same dictionary with NSPrivacyCollectedDataTypeFitness; once the owner confirms
     the row above, one each for NSPrivacyCollectedDataTypeUserID, …Name, …PhotosorVideos
     and …OtherUserContent (Linked, not Tracking, AppFunctionality), so the manifest and
     the App Store Connect answers match -->
```

The widget's manifest is unchanged (the widget reads a local snapshot and
sends nothing). No new required-reason API: `health-device.json` is read
and written without reading its timestamps.

### 10.5 The privacy policy's Apple Health section (5.1.1(i), Apple's "Provide a privacy policy")

It must say, in the policy linked from App Store Connect and from Settings
(13): which Apple Health types the app can read and save; that figures stay
on the device unless the person copies a tracker's figures into their
account, and that copied figures are public data on the AT Protocol (or in a
space the host and members' apps can read, not encrypted); that some types
never leave the device; that nothing from Apple Health is used for ads,
marketing or data mining, sold, or stored in iCloud; how to stop (a tracker's
settings, Settings › Apple Health, Stop everything) and how to take away
Apple Health's permission (Settings › Privacy & Security › Health); and how
copied entries are deleted (§4.3, or deleting the tracker), with the honest
limit that other apps may keep what they already read. Apple points to the
ONC's Personal Health Record model notice as a plain-language template.

### 10.6 Purpose strings (replace 20 §2 and 00 §1.3 edit 5)

| Key | New text | Why |
|---|---|---|
| `NSHealthShareUsageDescription` | `Reads the Apple Health data you link to a tracker, such as steps or sleep, so that tracker fills in on its own. What it reads stays on this device unless you choose to publish it.` | "clearly and completely describe your use": the app can publish, so the string says so |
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
  | `Util/Health/HealthGate.swift` | `HealthLinkSource`, `DeviceWord`, `HealthRequestStatus`, `HealthSaveStatus`, `HealthTrackerFacts`, `HealthDeviceFacts`, `HoldReason`, `PublishMode`, `ReadDecision`, `SaveDecision`, `PublishDecision`, `FiguresWhere`, `SavingState`, `HealthLinkSummary`, `HealthActiveLink`, `HealthOffer`, `HealthLinkState`, `HealthEffectiveLink`, `HealthGate` | 25 |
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
    anchors and hashes when no account here has a link).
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
  copying on); the copy-past job is `.copyPast` mode; `limitedFrom` is the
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
check-in sentence, and a sensitive preset starting Off your profile), §11.6 (the preview line), §11.7 (the create
order of §3.2), §7.3.2 (the *Its figures* about row), §12.2 and §12.4
(superseded).

### 11.4 `13-screens-social-you.md`

§7.9 (the join card rules of §3.5, replacing the proposal), §11.2 (the
`appleHealth` row), §12.10 (the sign-out line of §7), §18 (HealthKit row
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
  app's Health stop; a load that brings a changed record `health` refreshes
  the device entry's mirrored `metric`.
- **05**: `KindID.health`; `TrackerSettings` locks while linked;
  `seedOnboarding`'s presets carry no `health` of their own (only first
  run's Health step adds one, §3.1); `YouSettings.signOutMessage` gains the
  Health line; `FirstRun.joinSentence` treats Health-filled picks like
  connected ones (never asked: `planCheckins(_:times:healthFilled:)` holds
  them as `CheckinPlan.health`), with the singular and plural words of §3.1;
  `Connections.logsItself` reads the effective link (record or device).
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

---

## 12. Device checks and open questions

Check on a device in N6.3b (log each in the README session log):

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
  Options: §3.2's default (no seeded name, one note, starts Off your
  profile); offer sensitive presets only as A private space where Spaces
  work; generic shapes (no words or columns in the record, the device
  supplying them). **Default: §3.2's.**
- **Privacy label now.** Whether Health and Fitness (and User ID, Name,
  Photos or Videos, Other User Content) are declared from the first release,
  as §10.4 reads Apple's definitions. **Default: declare them.**
- **App Review fallback.** If review objects to copying, ship with
  `FeatureFlags.healthCopying = false`. **Default: submit with copying on and
  §10.3's notes.**
- **A tracker whose unit cannot map** (§5.2's second row). A tracker with
  no candidate (`HealthPresets.candidates(for:)` empty) can still be about
  something Apple Health counts in another unit (Water in glasses, Coffee in
  whole cups), but nothing in the record says which preset: by shape a
  glasses counter fits most number rows, and only the name (or a synonym
  table, Coffee to caffeine) could tell. Options: no section, as §5.1 reads;
  a near-miss rule by name, `HealthPresets.nearMiss(for:) -> (preset:
  HealthPreset, unit: String)?`, that feeds `HealthOffer.newTrackerOnly` and
  §5.1 ("candidates non-empty, or a near miss"). **Default: no section;
  nothing produces `newTrackerOnly`.**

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
first-run presets' shapes and units); `lexicons/to.atpota.tracker.entry.json`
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

## Build corrections

- 2026-11-23, §9.4 `HealthFlags` (K2.10a): `HealthFlags.shipping` reads `HealthWords.consentVersion`, so it is declared in an extension in `HealthWords.swift` (K2.10b's file), not in `HealthPolicy.swift`; the gate's tests pass their own flags. `HealthPreset` has no public initializer: the presets are `HealthPresets.all`'s and no others, since only those have words and a mapping row.
- 2026-11-23, §9.4 `HealthPresets.candidates(for:)` (K2.10a): no section said what makes a tracker a candidate. As built, by the record's shape alone: the row's substrate and input (`HealthMapping.fits`); the tracker's unit is one of the row's, and a row with no unit takes a tracker with none (so Water in glasses has no candidate, §5.2); a choice list has every one of the row's words and a form has each of the row's columns as a number, in the row's unit or in none; and the tracker has no `connection` (20 §10: the two exclude each other). It does not read the tracker's name. A unit New tracker does not offer (cups of water) is taken only where the tracker's `scale` is at least the unit's (fixer round 1: 20 §9's "avoid a scale-0 counter in cups"), so the web's Coffee preset, whole cups, has no candidate, and a tracker in cups to one decimal place is a candidate for water. Nothing in TrackerKit decides `HealthOffer.newTrackerOnly`: §5.1's rule, "candidates non-empty", shows no section for a tracker whose unit cannot map, and which preset such a tracker is about is an owner question (§12, with §5.2's row marked).
- 2026-11-23, §9.2 and §9.4 `HealthDeviceState` (K2.10a): "lenient" is made exact (§9.2's last sentences). The file is read and written through `TrackerJSON`, not a `JSONEncoder` with sorted keys, so the same state is the same bytes on every platform, and every key is written with `null` where there is nothing: the example of §9.2, key for key. The four file types are `JSONConvertible` and are `Codable` through that one form. `HealthDeviceState(fileData:)` is added: `decode` alone could not tell a file that doesn't decode from an empty one, and the store has to move the first aside.
- 2026-11-23, §9.4 `HealthRepo` (K2.10a): `HealthRepo.init(space:)` is added, the kind of a tracker's repo from `RepoRecord.spaceURI`: the public repo for none, the personal space for that type, a group's space for any other. A consent and the tracker's facts have to name the repo the same way, or every publish holds as `repoChanged`.
- 2026-11-23, §9.4 the gate's order (K2.10a): five fail-safes stand beside the order, none of which changes a vector. A link whose `source` is not `record` is `sensitive` in `publish` and in `save` (the listing passes `source` to `save` and the order never read it); a `copy.from` that is no day key is `noConsentHere`; a `publishFrom` key that holds anything but a day key is `staleConsent`; a `day` or a `pastFrom` that is no day key is `beforeFrom`. Day keys are compared as text, so an empty `from` would otherwise have let every day through. And `save` holds with `noSave`, after `sensitive`, for a link whose row of `HealthMapping` (`row(for:)`) only reads or cannot be told: `maySave` goes by the metric, and `mindfulSession` and `workout` each have rows §2.5 gives no save line (minutes a day, "any that day"), where saving a typed number as a session would make up its hours (20 §9). So a link that saves has to carry the aggregation of its row, and none for a per-sample row.
- 2026-11-23, §9.4 `read` (K2.10a): "`toOutbox` = the `publish` decision for today" could not be built, since `read` takes no day. It is whether `publish` would copy a day on or after the consent day. With a consent that starts later (a challenge yet to begin) it is true before any entry passes; each entry is still asked for by its own day.
- 2026-11-23, §9.4 `state` (K2.10a): the section gave `state` vectors and no rule. The paragraph after `mayLeaveDevice` is the rule as built: the order of the states (the vectors leave open which of no Apple Health, not synced here and archived comes first; it is `read`'s), `needsAccess` (the request status, or a save type never decided; `unknown` alone is not it), where the figures are, the saving row, `limitedFrom`, `nothingYet` and the summary's preset. `effectiveLink` prefers the device's link where both exist, the stricter of the two. It returns a small struct, `HealthEffectiveLink { link, source }`, where the listing had a tuple: a tuple is not `Hashable` (00 §6.4 pitfall 6), and the pair is what a view model keeps and every gate call takes.
- 2026-11-23, §9.2 (K2.10a fixer round 1): the sentence on what decodes said a key that is missing or `null` is nothing there, which holds only for the optional keys. It now names them, and says a required key that is missing or `null` makes the file one that doesn't decode, as the code does (and as the listing's synthesized `Codable` would). No code change.
- 2026-11-23, §9.4 `HealthMapping.row(for:)` (K2.10a fixer round 1): for a metric with several rows (`mindfulSession`, `workout`), an `aggregation` key that is there and holds nothing this build can read (a name a later build added, `"SUM"`, a number, `null`) tells no row, and the link's row is nil. It had read as "no aggregation", the per-sample row, which saves, so a later build's daily-figure link would have saved hand-typed numbers as sessions or workouts; now `save` holds it with `noSave`, the section's saving row reads `Off`, and `summary.preset` is the metric's first row. A metric with one row is still that row whatever the key holds.
- 2026-11-23, §9.4 and §11.2 (K2.10a fixer round 1): `HealthMapping.unit(healthUnit:)` (a row's unit whose HealthKit string is the given one, byte for byte) and `HealthMapping.unit(for: HealthLink)` (the link's row, then its unit) are added. A link's `unit` is record data and `HKUnit(from:)` raises an Objective-C exception on a string it cannot parse, which Swift cannot catch, so the app builds its `HKUnit` from the catalogued `HealthUnit.healthUnit` these find, never from the record's string, and reads a link whose unit finds none as one it cannot read (20 §6.2, §12 item 16).
- 2026-11-23, §5.1, §5.2 and §12 (K2.10a fixer round 1): §5.1 shows the section only where `candidates(for:)` is non-empty, which leaves §5.2's "unit cannot map" row unreachable, and no rule said which preset such a tracker is about (by shape a glasses counter fits most number rows; only its name could tell). The row is marked as waiting on a new owner question in §12, *A tracker whose unit cannot map*, whose default is §5.1's: no section, and nothing produces `HealthOffer.newTrackerOnly`, which stays in the type for the rule the owner may choose.
- 2026-11-24, §9.4 `HealthWords` (K2.10b): the words as built. A function that names the device, a day or spaces takes `_ c: Context`, so `copyConfirm` takes one too (its take-over message names the device), and it returns `HealthWords.TitleAndMessage`, not a tuple (00 §6.4 pitfall 6; the sketch line is changed). Three more small structs carry the tables' pairs: `Card` (a choice card or a checkbox: `title`, `description`), `Row` (a read row: `label`, `value`, and `accessibilityLabel`, §8's `Saves to Apple Health, Not allowed`) and `TitleAndMessage`; `Stopping` (`all`, `reading`, `saving`, `copying`) picks §4.3's and §5.3's words. `settingsValue(linkedCount:)` is a `HealthWords` function, for `HealthReview.settingsValue` to give (W10 is ported on the words). `HealthFlags.shipping` is declared at the foot of the file.
- 2026-11-24, §2.5 (K2.10b): the noun column holds an event preset's noun in the singular, which reads after `each` and nowhere else (`Copy your workout into Workouts?` is not a sentence). Every other sentence takes the plural, `workouts` and `mindful sessions` (`HealthWords.dataName`), and an event preset's `Each day’s {…}` reads `Each {workout}` in every sentence that has it, as §2.2 and §4.4 say for theirs (§3.5's checkbox description, §4.5's where line). A note under §2.5's table says so. The explainer's single read line keeps `The app reads it`, as written, for every noun.
- 2026-11-24, §4.3, §4.4, §5.3 and §6 (K2.10b): a count of one reads in the singular (`The 1 entry it copied`, `Also copy the 1 day already here`, `Deleted 1 entry.`, `The 1 entry copied into 1 tracker`), through `JSFormat.pluralize`, and *Stop everything* for one tracker has its own first sentences (added to §6's table): the tables gave only the plural.
- 2026-11-24, §3 to §7 (K2.10b), what the tables left open: a tracker with no name is `This tracker` (`this tracker` inside a sentence), as `refusalFor` names one; §4.4's group space with no name is `in the group’s space`; a take-over in a space is the take-over sentence alone, its space sentence being the privacy note; a review line or *Fills in* row for a metric no preset reads (`hrvRMSSD`, a later build's id) reads `Reads from Apple Health` and `On`; a day key that is no day is written as it is. §6's *What Apple Health allows* keeps its colon (`or in Apple Health: tap Summary, …`) where §2.4's `healthAppPath` has a comma; both are built from one string of steps. §3.6's refusal (`logsItself(tracker:)`), §7's copying line for *Posting to Bluesky* (`sharingCopying`), §3.1's setup line (`firstRunJoin`), §7's sign-out line and §9.5 step 7's toast (`receiptNotSaved`) are `HealthWords` strings for 12's `refusalFor`, 12's sharing section, 05's `FirstRun.joinSentence`, `YouSettings.signOutMessage` and the link sheet to use, since none of those can name Apple Health as a source.
- 2026-11-24, §9.4 `HealthLinkFlow` (K2.10b builder 2), as built: the sketch's `init(origin:original:choice:)` could not speak F3's `Water uses Apple Health` or F8's `this iPhone`, hold first run's several picks (F12), or know the day the copy step's *Also copy the days already here* starts from. So the initializer takes `tracker:` (the name) and `words:` (the device and locale are kept; the flow builds its words' context with `send`'s `cal`), and the view model sets the inputs it knows: `consentHere`, `pastFrom`, `savedCount` (the stop toast's `Removed {58}`) and `saveStatus` (an outcome reached without asking). `firstRun(_:words:)`, `stopping(_:tracker:words:)` (§5.2's and §6's *Stop using Apple Health*: the stop step alone, which unlinks; `Keep using it` closes) and `askAgain(_:tracker:words:)` (*Use Apple Health again*, which asks for every type, `requestAll`) make the other entry points. The state the machine owns is `private(set)` (`origin` a `let`), and `requestRead`, `requestSave`, `stopping`, `figuresLeave`, `copyAdded`, `copyTakesOver` and `presets` are what the steps draw. `HealthApply` gains its `init` (defaults for all but `choice` and `linkIn`).
- 2026-11-24, §4.1, §4.7 and §9.6 F5 to F8 and F10 (K2.10b builder 2): one rule for the effects, which the vectors had in part. Every way into `.closed` ends with `.close` (F12 had it; F8 gains it). A change that adds a type for Apple Health (a new link, saving added, another metric) reaches the outcome whether or not Apple Health had to ask, with `.haptic(.success)` and the title announced (F3 had them; F5 and F6 gain them). An outcome with no link (restricted, unavailable, failed) announces its title and plays no haptic (F10). The stop step plays `.warning` as it appears (§4.3; F7). A change that adds no type (only removals, only copying) applies, toasts (the stop toast for removals alone, else `Saved.`) and closes; one that ends as it began (copying chosen, then `Keep on this iPhone`) closes and writes nothing.
- 2026-11-24, §4.1 to §4.4 (K2.10b builder 2), what the steps left open: a type is new when the choice reads or saves it and the link did not, or reads another metric (`mindfulMinutes` to `meditated` adds none); a take-over and an ask-again ask for every type, first run for its picks' read types and never a save. Copying is new when the choice copies and the link did not, or this device holds no consent the gate accepts (`consentHere`, false unless told: it can only ask more often). The copy step reads as a take-over when the link already copies, and its consent's origin is then `takeOver` wherever the sheet was opened, so the store, which writes `publishFrom` only when copying is turned on (§9.3), never moves another device's day. `Nothing has changed` compares the preset, the two boxes and, for a link that reads, where its figures go. A take-over's and first run's choices are read only (their set events change nothing); `setPreset` is passed over once copied entries exist (§4.2's lock); `setCopyPast` is taken at the copy step only, and only with a `pastFrom` before today; the explainer and the wait for Apple's sheet take no `cancel` (§4.5). `Delete them` counts only where the radio was offered (a stop of reading or copying with copied entries), `Also remove` only where saving stops. New tracker has no outcome step (§3.2 step 4): a completed request applies and closes, with the outcome kept for the toast; restricted or unavailable closes with nothing applied (the tracker is made without a link, step 3); a failed request shows the outcome with `Try again`. First run closes after Apple's sheet with `.recordRequest` (an empty receipt when Apple Health had nothing to ask), and with nothing recorded after restricted, unavailable or failed.
- 2026-11-24, §3.5 and §9.4 `HealthJoinConsent` (K2.10b builder 2): `Card` gains an `init` and `Card.unchanged` (all nil, 13's card). As built: a tracker this device syncs whose record copies but whose consent is not here (`copiedElsewhere`) gets the box as a device-only one does, since its figures stay on this device; a paused (archived) tracker and one with no link are unchanged; a sensitive type is told by its figures (`device(locked: true)`) or by its preset's tier. In `consent`, a first day that is no day key is none, and a challenge that begins today takes no history.
- 2026-11-24, §6 and §9.4 `HealthReview` (K2.10b builder 2): `rows` returns `HealthReview.Sections` (`here`, `elsewhere`, `isEmpty`), not a tuple (00 §6.4 pitfall 6). A row is `here` when this device's entry syncs the tracker, else `elsewhere` (Q2), an entry that does not sync it included. A tracker with no facts in `facts` reads as Apple Health there with nothing to say, so its line adds no status; an archived tracker another device syncs reads `Paused while archived` too. `linkedCount(trackers:device:)` is added: §3.4's count (record links plus this device's own) that `settingsValue` is given.
- 2026-11-24, §4.1, §4.4, §5.2 and §9.3 (K2.10b fixer round 1): `Keep on this iPhone` at a copy step in take-over words (the link already copies from another device: a take-over, an ask-again, or settings where copying is held here) leaves the choice's destination as the record's. The flow had switched it to device, which read as a stop of copying: it sent the flow back to the stop step (an edge §4.1 does not draw, and from a take-over's read-only Choose the only ways out were stopping or closing) and, confirmed, stopped copying for every device, where §9.3 says a take-over leaves the record alone. It now applies with no consent and no `stopCopying`, which leaves this device as §5.2's *copying held*; only copying chosen at Choose goes back to the device. §4.1's diagram says so. With it, the toast after a change that asks nothing is the stop toast unless copying was agreed to (a consent), where it was `Saved.` whenever the copy step had been shown.
- 2026-11-24, §4.3 and §5.3 (K2.10b fixer round 1): a change that turns off saving and copying and keeps reading read as a stop of saving alone: copying ended unseen, `Delete them` was passed over and the toast named saving only. `HealthWords.Stopping` gains `savingAndCopying`, whose title, message, button and toast join the two rows' (added to §4.3's and §5.3's tables, which had no combined words), and its stop step offers the copied entries' radio. Reading turned off with copying is still the reading stop, whose words and radio cover both.
- 2026-11-24, §4.3, §8 and §9.4 `HealthLinkFlow` (K2.10b fixer round 1): `openingEffects` is added. `stopping(_:tracker:words:)` opens on the stop step, which no `send` reaches, so its `.warning` came from nowhere; the view runs `openingEffects` once as the sheet appears (`[.haptic(.warning)]` for that flow while it is on the stop step, empty for one that opens on Choose). And the copy-past box starts off (§4.4): `init` and `Next` clear a `copyPast` the choice came in with, so only `setCopyPast` at the copy step ticks it.
- 2026-11-24, §3.5 and §9.4 `HealthJoinConsent` (K2.10b fixer round 1): the box names the first day the consent copies (`pastFrom ?? from`: the challenge's first day, earlier or later than today, else today); it named today for a challenge under way while the consent made the days from its first day public too. `card` takes `flags: HealthFlags` (the §9.4 sketch line is changed): with copying switched off a tracker Apple Health fills in gets a disabled card with `joinSensitive`'s sentence (a row added to §3.5's table), where it offered a consent the gate then always holds (`copyingOff`). And a tracker whose record copies from another device while this device's copying is held (`copiedElsewhere`) is unchanged, as one copying here is, reversing builder 2's line above: its figures are already in the account, and a consent given here would have had §3.5's patch write a later `publishFrom`, holding the other device's copying as `staleConsent`. So the box is offered only where the record does not copy yet, and the patch never moves another device's day.
- 2026-11-24, §5.2 (K2.10b fixer round 1): `HealthWords.unitCannotMap(_:trackerUnit:)` holds *Not linked, unit cannot map*'s note, with the units New tracker offers for the preset joined by `or` (`mL or fl oz`); nil for a preset with no unit or a tracker with none. Nothing shows it until the owner rules (§12).
- 2026-11-24, §7 Check-ins row (unit 2h fixer round 1): a check-in setup row's reason for a tracker Apple Health fills in is `HealthWords.checkinSetupWhy`, `Logs itself from Apple Health, so a check-in doesn’t ask it`, which 04 `CheckinSetup.notAskedWhy` reads. The row had no words here, and 2h had composed the sentence in CheckinSetup around `HealthWords.name`. Kept apart from `checkinBlocked` (New tracker step 4's full sentence) because the setup list words every reason as a fragment in one pattern: the connected tracker beside it reads `Logs itself from your Bluesky posts, so a check-in doesn’t ask it`.
- 2026-11-24, §9.5 step 8 (coordinator, from 2g2's review): where the exemption is decided. `HealthGate.save` needs the save status, which only 3p's `HealthSource` holds, so no pure reader can decide it alone and a reader that tried would disagree with `OneTap`. One predicate, `HealthGate.acceptsHandInput`, is built in 3p and handed to every input surface; until then a `both` link takes no hand input, which is right while there is nowhere to save it.
- 2026-11-24, §3.1 and §11's 05 line (unit 2n2): the picks Apple Health fills in are not put in firstRun.js's `left`, whose sentence is `{names} stay on Trackers.`: `FirstRun.planCheckins(_:times:healthFilled:)` holds them as `CheckinPlan.health`, and `joinSentence` writes §3.1's words for them (`HealthWords.firstRunJoin`) after the `left` line, before `You can move…`, when a check-in is planned (05 Build corrections).
