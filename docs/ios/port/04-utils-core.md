# iOS port spec 04: utils-core (the pure models)

Scope of this file, every one read in full:

- `src/utils/`: `checkin.js`, `checkinFlow.js`, `checkinFlowMerge.js`,
  `checkinSetup.js`, `reminders.js`, `goals.js`, `goalForm.js`, `goalText.js`,
  `metrics.js`, `analytics.js`, `readings.js`, `dates.js`, `duration.js`,
  `format.js`, `num.js`, `labels.js`, `leveling.js`, `levelText.js`, `pace.js`,
  `clock.js`, `timeTracking.js`, `timeEntry.js`, `dataset.js`, `project.js`,
  `projectSteps.js`, `completions.js`, `game.js`, `gameScorecard.js`,
  `cricket.js`, `journal.js`, `goalPace.js` (P9.2 and P9.3, D-30: pace
  toward a goal, 1.19, 2.21, 3.12).
- `src/constants/gamePresets.js`, `src/constants/schemes.js`.
- `backend/lib/push-schedule.js` (the reminders' server twin, 2.5.1) and its
  bench `backend/scripts/check-push.mjs`.
- The benches that assert them: `scripts/check-checkin.mjs`,
  `scripts/check-checkin-flow.mjs`, `scripts/check-checkin-setup.mjs`,
  `scripts/check-reminders.mjs`, `scripts/check-tracker-models.mjs` (the groups
  over these modules), `scripts/check-timeprojgame.mjs`,
  `scripts/check-journalboard.mjs` (journal groups), and the in-scope lines of
  `check-social-models.mjs` (levelText, duration, format), `check-referrals.mjs`
  (BADGES, XP), `check-welcome.mjs` (metrics at `now`), `check-trackers.mjs`
  (goal engine on a latest reach), `check-glyphs.mjs` (labels, cardKindFor),
  `check-home.mjs` (resolveOccurrence, soonestCheckin), `check-you.mjs`
  (leveling read at a given `now`; the Areas and Circles you named split),
  `check-workouts.mjs` (`clockText`, `parseClock`, a workout's question),
  `check-friends.mjs` and `check-spaces.mjs` (`routeDayWords`, `namesWords`,
  through their re-exports), and `check-goal-pace.mjs` (P9.2 and P9.3:
  every group over `goalPace.js`, `goals.js`, `goalForm.js` and
  `dates.js`; its groups over `trackerPage.js`, `trackerForm.js`,
  `onboardingPresets.js` and the lexicons are 05's and 01's, 5.20).
- Phase 8 (web P8.1 to P8.6) reaches these modules through three others,
  cited here by JS name only and never re-specified: 07 (`units.js`,
  `figures.js`, `figureHelpers.js`: measured figures), 08
  (`fieldPrivacy.js`, `areas.js`: private columns and parts) and 09
  (`workout.js`: workouts and their sports).

The spec follows the web at `7ad3c23`: #177 (P9.2 and P9.3, pace
toward a goal) is carried whole, and #176 (P10, Books and films) changed
none of the files above. Main is `d56a583`, which is `7ad3c23` plus #179
(09's GPX scanner), and #179 changed none of them either, so they are as
at main (00's Web baseline).

Target: `ios/Packages/TrackerKit` (SwiftPM, Swift 6 language mode, strict
concurrency, builds and tests on Linux with Foundation / FoundationNetworking /
Observation only). **Everything in this file belongs in TrackerKit.** Nothing
here needs an Apple-only framework. The only platform-flavoured pieces are
locale-aware date and number words (Foundation `DateFormatter` /
`Locale`, available on Linux) and the reminders "push support" helpers, which
the native app replaces (section 2.5).

This spec builds on `01-model.md` (JSON lenses, `TrackerRef`, `EntryRef`,
`OccurrenceRef`, `Goal`, `Cadence`, `FieldDef`, `RollupDef`, `FieldValue`,
`GameRound`, `ScoringRule`, `Milestone`, `CheckinDef`, `CheckinSchedule`,
`PauseStretch`, `CheckinOccurrenceValue`, `Scale`/`toStored`/`fromStored`,
`jsRound`, `jsNumberString`, `jsToFixed`, `jsLocaleCompare`, `stableSorted`,
`LocalDay`, `ISOTime`, `JSDate.parse`, `jsNumber`, `jsTruthy`) and on
`02-store.md` (the store that calls these). Swift names below reuse those.

Every expected value quoted in section 5 was produced by running the JS under
`TZ=Europe/London` with Node 22 (default locale `en-US`) unless a row says
otherwise. A row whose JS reads the real clock (5.14's dated goal words,
5.20's) was computed with that clock pinned at 2026-12-17 12:00 UTC: a
date's year shows when it is not the clock's, so those rows read
otherwise from 1 January 2027 (README S0.9).

---

## 0. The seventeen facts a builder must not get wrong

1. **Local days are JS local days.** Every day key is `YYYY-MM-DD` of the
   device's local civil day, built with `getFullYear/getMonth/getDate`. Day
   arithmetic in `checkin.js` goes through `new Date(y, m, d + n, 12)` (local
   noon, then read the day back); `metrics.js`/`analytics.js`/`dates.js` use
   `setDate(getDate() + n)` on local midnights. Both are DST-safe and both
   must be reproduced with the JS local-time algorithm of section 2.0.1, never
   with `86_400` second steps (two places do use raw milliseconds on purpose;
   they are listed in 2.0.1 as "ms arithmetic" gotchas).
2. **`new Date(y, m, d, h, min)` in a DST gap moves forward; a repeated wall
   time takes the earlier instant.** London `new Date(2026, 2, 29, 1, 30)` is
   `02:30 BST` (`01:30Z`); `new Date(2026, 9, 25, 1, 30)` is the first `01:30`
   (`00:30Z`). Santiago midnight `new Date(2026, 8, 6)` is `01:00` local. The
   Swift `JSCalendar.make` must do exactly this (2.0.1). Foundation's
   `Calendar.date(from:)` is not guaranteed to pick the earlier instant.
   The constructor also reads a year 0…99 as 1900 + y (`new Date(50, 0, 1)`
   is 1950-01-01); the setters and the ISO parse don't. `make` does the
   first, the internal `makeRaw` the second (2.0.1).
3. **The check-in PRNG is FNV-1a 32-bit over UTF-16 code units of
   `"\(id)|\(date)"`, then a Numerical Recipes LCG, warmed up once.**
   `seedFor('mood-sample','2026-10-18') = 4041516563`;
   `randomMinutes('mood-sample','2026-10-18',3,{from:'10:00',to:'20:00'}) = [701, 868, 1115]`.
   Exact algorithm in 2.1.4; the backend `backend/lib/push-schedule.js` draws
   the same moments, so Swift must match bit for bit.
4. **Goal status is derived, never stored, and `met` is `null` (Swift `nil`)
   for "no goal" and for anything unresolvable** (missing tracker, entries not
   loaded, dataset bound key gone, `basis:'value'` on a dataset, an unknown goal
   type). Never `true` for a no-goal tracker. Full matrix in 2.6.
5. **`progress` and `met` can disagree.** A latest-reach `decrease` goal with
   no `startValue` reads `progress: 1, met: false` (71.8 kg against 70 kg). Do
   not "fix" it; screens depend on the exact numbers.
6. **A `latest` reach ignores `scope`/`period`; `sum` and `mean` honour
   `scope:'current'`.** `entriesInScope` has a lower bound only (no upper bound:
   future-dated entries still count).
7. **Two different rollup evaluators exist.** `analytics.rollupSeries`
   evaluates every row (a missing field reads 0, so `reps * weight` with no
   weight is `0`); `dataset.rowRollup` returns `nil` when any field the
   expression reads is missing. Goals use the first, the dataset page the
   second. The parser is recursive descent (not shunting-yard); grammar in
   2.8.3.
8. **Two different number voices.** `formatNum` is
   `Number#toLocaleString(locale, {maximumFractionDigits: 3})`: grouping,
   rounding half away from zero on the **shortest round-trip decimal**
   (`1.0005` → `"1.001"`). `fmtReal(n, scale>0)` has the digits of
   `n.toFixed(min(scale,3))`: no grouping, rounding on the **exact binary
   value** (`1.005.toFixed(2)` → `"1.00"`, `2.345.toFixed(2)` → `"2.35"`), and
   since 26 December 2026 the reader's decimal sign (`formatFixed`, 2.0.2; 00
   C-274). No screen prints what `toFixed` itself gives.
9. **Durations have two voices.** `formatDuration` (`"1h 6m"`, used by goal
   labels and share text) and `formatDurationPadded` (`"1h 06m"`, every new
   screen). The goal engine's time labels use the unpadded one
   (`"2h 6m / 30m"`).
10. **Weeks start on Monday everywhere** (D-18). ISO weekday 1 = Monday ... 7 =
    Sunday in `checkin.js`/`checkinSetup.js`; `getDay()` (0 = Sunday) in the
    other modules, always converted with `(getDay() + 6) % 7`.
11. **`Infinity - Infinity` is `NaN`, and a `NaN` comparator result is falsy,
    so ties fall through to the next key.** `rankCheckins` and
    `nextOccurrence` sort on `rank`, then a time key that is `Infinity` when
    absent, then index/slot. Swift comparators must treat two `nil`/`inf` time
    keys as equal and fall through.
12. **Stable sorts.** `Array#sort` is stable; every Swift port of a JS sort
    uses `stableSorted(by:)` (01-model 4.14).
13. **`localeCompare` order** is used for date-key sorts (ASCII digits: plain
    `<` is identical) and for name sorts (`trackerChoices`, `linkCandidates`,
    `headToHead`, `distributionByChoice`): use `jsLocaleCompare` (01-model) for
    names, and `localeCompare(b, 'en', { sensitivity: 'base' })` in
    `trackerChoices` (case- and accent-insensitive primary compare, 0 on ties,
    then the URI).
14. **Leveling XP mirrors SQL (the `trackerapp_levels` view, `sql/035` since
    web D-46).** §2.14 has the rules: a day's first four trackers 20, 10, 6
    and 4, half where only an app logged one; a week with four days 30; the
    rest up to a cap each. A tracker counts once a day however many rows it
    has; backfilled entries, linked milestones and logs written over a week
    late never score. What a tracker reached (2.22) scores a goal or a finished
    project 100 and a checkpoint 25, the best one a month on each tracker and
    three a month in all. Every folder record scores `folder`, an area or a
    group's descriptor alike (the breakdown names them apart, "Areas" and
    "Circles you named", under one cap); an area's private part is never a
    folder. An imported workout row is `auto`, so its day earns half, and
    nothing when it is `backfill`.
15. **Nothing here reads the clock except where the JS defaults `now = new
    Date()`.** Swift takes `now: Date` and `cal: JSCalendar` (time zone)
    as parameters everywhere; where JS reads the real clock with no parameter
    (`metrics.lastNPeriods`, `lastNDays`, `heatmapDays`, `todayState`,
    `todayValueScaled`, `forgivingStreak`, `format.relativeTime`,
    `format.dayLabel`, and P9.2's `goalText.goalClause` and `goalWords`,
    whose dates print through `goalPace.dayText` with no `now`), Swift
    adds a `now:` parameter with no default (C-31): the caller passes the
    clock, so tests pin it.
16. **A measured figure converts only where it is printed or typed** (P8.1,
    D-24, D-25). A tracker or a form column with a `dimension` stores its
    base unit (metres at scale 3, grams at scale 1). Every sum, mean, goal
    status, streak, `progress`, `current`, `target` and `unit` field in
    this file stays a record number. Only the words convert, each through
    07 `figures` with the reader's `UnitsViewer`: a goal's `label`, the
    readings, the card's question, picks and meta, a form's row line, and a
    typed number on its way back in (07 `figureHelpers.typedToStored`).
    The owner's pin (`unitOverride`) reads for the owner only. A figure
    the form shows but nobody touched writes back the stored number it
    came from, never a re-converted one (20 km on imperial is
    `'12.427423844746679'` mi in the form and `20000000` again on save).
    A free-text unit takes its old path unchanged:
    `measuredFigure(...) ?? <the old code>`.
17. **A goal that reads a private column waits for the parts** (P8.3,
    architecture rule 9). Until this session has read the owner's
    personal-space parts, a linked form's goal is worked out from public
    values only. `project.goalPartsHold` then says `'loading'` (or
    `'unavailable'` where the parts cannot be read here). A held step is
    indeterminate: never done, and its project's progress is
    indeterminate too. `completionSnapshot` keeps `prev`'s value for a held
    goal (or leaves it out) rather than firing a completion from a guess. No
    `partsState` at all means "not read yet": the caller waits.

---

## 1. Inventory

One line per export: `name(signature)`: purpose. "Out-of-scope dep" names a
function this module calls that another spec ports.

### 1.1 `checkin.js` (the check-in model)

Constants: `SCHEDULE_KINDS`, `OCCURRENCE_STATES`, `CATCH_UP_UNTIL`,
`STARTED_GRACE_MINUTES`, `DEFAULT_RANDOM_WINDOW`, `SECONDS_PER_CARD`,
`MAX_COUNT`, `MAX_N`, `CHECKIN_ID_RE`, `DEVICE_ONLY_KEYS` (verbatim in 2.1.1).

| Export | Signature | Purpose |
|---|---|---|
| `dayKey` | `(date: Date) → 'YYYY-MM-DD' \| null` | local day of a valid Date; null for anything else |
| `isDay` | `(day) → bool` | true for a real calendar day string (`2026-02-30` false) |
| `parseDay` | `(day \| Date) → Date \| null` | first local instant of the day (00:00, or 01:00 where midnight is skipped) |
| `addDays` | `(day \| Date, n) → day \| null` | day `n` after (trunc n); DST-safe via local noon |
| `isoWeekday` | `(day \| Date) → 1..7 \| null` | ISO weekday, Monday = 1 |
| `weekStart` | `(day \| Date) → day \| null` | Monday of the week |
| `weekDays` | `(day \| Date) → day[]` | the seven days Monday..Sunday, `[]` if invalid |
| `parseClock` | `(s) → 0..1440 \| null` | `'HH:MM'`/`'H:MM'` to minutes; `'24:00'` = 1440 |
| `atClock` | `(day, clock: 'HH:MM' \| minutes) → Date \| null` | local instant `clock` on `day` (minutes ≥1440 roll over) |
| `hhmm` | `(date) → 'HH:MM' \| null` | 24-hour local wall clock |
| `withoutDeviceFields` | `(obj) → object` | shallow copy without `DEVICE_ONLY_KEYS`; non-object → `{}` |
| `isValidCheckinId` | `(id) → bool` | `CHECKIN_ID_RE` test on a string |
| `normalizeSchedule` | `(schedule) → { kind, count, period, days }` | lexicon read of a schedule |
| `runsOn` | `(checkin, day) → bool` | weekday filter (only `times`/`random` have days) |
| `isPaused` | `(checkin, now?, pausedUntil?) → bool` | own `paused`, or account pause until a future instant |
| `seedFor` | `(id, date) → uint32` | FNV-1a of `` `${id}\|${date}` `` |
| `lcg` | `(seed) → () → [0,1)` | Numerical Recipes LCG |
| `randomMinutes` | `(id, date, count, window) → minutes[]` | stratified seeded moments |
| `occurrenceRkey` | `(id, date, n) → string \| null` | `<id>-<date>-<n>` or null if any part invalid |
| `parseOccurrenceRkey` | `(rkey) → { id, date, n } \| null` | right-anchored parse |
| `readOccurrence` | `(record \| value) → ReadOccurrence \| null` | normalise a stored occurrence |
| `nextOccurrenceN` | `(records, checkinId, date \| Date) → n \| null` | one more than the day's highest n; null past 99 |
| `occurrencesFor` | `(checkin, device, day) → Slot[]` | planned slots of a day |
| `occurrenceStates` | `(checkin, device, records, day, now, opts?) → SlotState[]` | slots merged with records, state at `now` |
| `catchUpFor` | `(checkin, device, records, now, opts?) → CatchUp \| null` | last night's leftovers (`times` only) |
| `nextOccurrence` | `(checkin, device, records, now, opts?) → SlotState+rank \| null` | the hero's occurrence |
| `rankCheckins` | `(checkins, devices, records, now, opts?) → [{checkin,next,rank}]` | hero order |
| `soonestCheckin` | `(checkins, devices, records, now, opts?) → row \| null` | first ranked with a `next` |
| `startTarget` | `(checkin, device, records, now, opts?) → { date, n, rkey, record, resume } \| null` | what Start does |
| `slotProgress` | `(checkin, device, records, day, now, opts?) → counts` | "2 of 3 today" |
| `asksAgainAfterLogging` | `(tracker) → bool` | only a number `counter` |
| `queueFor` | `(checkin, occurrenceRecord?, trackers, entriesByTracker, laterSet, day) → [{uri,tracker,later}]` | cards still to ask |
| `progressFor` | `(same args) → { toGo, done, total, answered, skipped, logged, later, position, seconds }` | the flow's counters |
| `streak` | `(checkin, occurrenceRecords, today \| now, opts?) → { length, unit, longest, thisPeriodMet, rested }` | check-in streak (D-2) |

Private but load-bearing: `ymd`, `toDay`, `deviceTimes`, `windowMinutes`,
`pauseSpans`, `overlaps`, `occurrencesOf`, `mightBelong`, `slotOf`, `closeOf`,
`stateOf`, `fromRecord`, `classify`, `queueOf`, `checkinsOf`, `deviceOf`,
`timeKey`, `RANK`.

Out-of-scope deps: `kinds.substrateOf/inputMethodOf/usesDayRkey` (01-model),
`spaceUri.isSpaceUri` (01-model), `connection.hasConnection`
(`!!tracker?.value?.connection?.collection`).

### 1.2 `checkinFlow.js` (one card, one summary)

| Export | Signature | Purpose |
|---|---|---|
| `CARD_KINDS` | const | `['rating','amount','count','yesno','note','choice','workout','time','game','project']` |
| `APPENDING_KINDS` | const | `['note','choice','workout','time']` |
| `cardKindFor` | `(tracker) → CardKind` | card per substrate/input |
| `vocabularyOf` | `(tracker) → string[]` | list vocabulary trimmed, unique, no blanks |
| `categoriesOf` | `(tracker) → string[]` | time categories trimmed, unique, no blanks |
| `ratingOptions` | `(tracker) → [{value,label}]` | min..max (≤10), labels or the number |
| `ratingWord` | `(tracker, value) → string` | label of round(value) or `formatNum(value)` |
| `isLiftForm` | `(tracker) → bool` | a form (not a workout, 09 `workout.isWorkout`) with a field key `sets` or `reps` (lowercased); was `isWorkout` |
| `questionFor` | `(tracker, kind?, {day?}) → string` | the card's h1 (a workout's in its sport's words; a measured amount's unit through 07) |
| `noLabelFor` | `(tracker, kind?, {day?}) → string \| null` | the real no ("No run today" for a workout) |
| `takesNote` | `(kind) → bool` | not note/project/game |
| `hintFor` | `(kind, {layout, dayLabel}) → string \| null` | hint under the question |
| `keysLine` | `({rating, note, reviewing, later}) → string` | desktop keys line |
| `footHintFor` | `(kind, tracker, {rows}) → string \| null` | line under the card on a phone ("Each run is saved on its own") |
| `weekdayName` | `(day, locale) → string` | localized long weekday |
| `longDate` | `(day, locale) → string` | "Sunday 18 October" |
| `dayWord` | `(day, today, locale) → string` | today / yesterday / weekday / date |
| `sameAsTitle` | `(day, today, locale) → string` | "Same as Thursday?" |
| `queueTitle` | `(day, today, now) → string` | "Tonight" / "This morning" / "Last night" |
| `dayEntry` | `(entries, date) → entry \| null` | first entry with `value.date === date` |
| `occurrenceEntries` | `(occurrence, tracker, entries) → entry[]` | what an occurrence wrote (D-19) |
| `clockSessionFor` | `(occurrence, entries) → entry \| null` | the session a clock answer produced |
| `clockOnCard` | `(running, uri, date) → bool` | running clock belongs to this card's day |
| `gameSessionOn` | `(entries, date, {exclude}) → entry \| null` | last match that day |
| `importedRowsOn` | `(entries, date, {exclude}) → entry[]` | a day's imported workout rows (`auto`, never `backfill`), oldest start first (D-19, P8.6) |
| `claimedOn` | `(records, checkinId, date, {except}) → rkey[]` | entries other occurrences that day listed |
| `sessionTimesFor` | `(date, seconds, {now, startedAt}) → {startedAt, endedAt} \| null` | when a typed duration happened |
| `realValue` | `(tracker, entry) → number \| null` | unscaled entry value |
| `stepFor` | `(tracker) → number` | `1/10^scale` (scale clamped 0..6); a measured amount's display step (07 `figures.figureStep`) |
| `weeklySumGoal` | `(tracker) → {target} \| null` | weekly summed reach |
| `dailyTarget` | `(tracker) → number \| null` | a day's own target (P9.2: never a total in all, a month's or a year's) |
| `weekSum` | `(tracker, entries, date, {excludeDate}) → number` | Monday-week real sum up to date |
| `amountPicks` | `(tracker, entries, date) → [{value,label,sub?,stored?}]` | amount quick picks (≤3); a measured amount's in display numbers with `stored` |
| `countPicks` | `(tracker) → [{value,label,sub?}]` | count quick picks (≤3) |
| `amountStart` | `(tracker, entries, date) → number` | where the amount card opens (a measured amount's display number) |
| `amountSeed` | `(tracker, entries, date) → {display, stored} \| null` | a measured amount's opening figure with the stored value it reads (null for free text) |
| `rowDetail` | `(fields, entry, {skipKey, tracker}) → string` | "5 × 5 · 80 kg"; measured columns in the viewer's units |
| `sessionRows` | `(tracker, entries) → [{id,name,detail,entry}]` | rows for RepeatForm (a workout's: "Run", "Run 2", its `rowFigure`) |
| `lastSessionBefore` | `(entries, date, {exclude}) → {date, rows} \| null` | previous workout |
| `sameRows` | `(a, b) → bool` | same fields in order |
| `rowChanges` | `(entries, rows) → {keep, edit, add, remove}` | in-place workout edit |
| `cardMeta` | `(tracker, kind, entries, date, {locale, partsState}) → string \| null` | header right side (a workout's week distance; a measured amount's in the viewer's units; P9.2: a planned goal's figure and pace first, 2.2.6) |
| `runOfDays` | `(entries, date) → int` | days in a row with value > 0 |
| `weekSeries` | `(tracker, entries, date, {locale, today}) → series` | Mon..date chart columns |
| `lastNoteBefore` | `(entries, date) → {text, date} \| null` | newest note before date |
| `noteTitle` | `(noteDate, date, locale) → string` | "Your note yesterday" |
| `ratingWeekNote` | `(tracker, series) → string \| null` | "Average 3.3. Yesterday: Good." |
| `answerReading` | `(tracker, kind, answer) → {strip, value, extra}` | an answer in words (a workout's row figure or "2 runs"; P9.2: the summary's pace with `answer.pace`, 2.2.7) |
| `sequenceFor` | `(checkin, occurrence, trackers, entriesByTracker, later, day, {order}) → items` | every card in order |
| `resolveOccurrence` | `(checkin, now, ctx) → action` | which occurrence the flow opens |
| `summaryOccurrence` | `(checkinId, records, today) → record \| null` | default summary occurrence |
| `numberWord` | `(n) → string` | 0..10 in words |
| `summaryLine` | `({answered,skipped,later,open}, {layout}) → string` | D3 line |
| `challengePeriodWords` | `(startDate, endDate, locale) → string` | "in October" / "so far" |
| `raceRank` | `(ranked) → int \| null` | your rank on a board of ≥2 |
| `raceTitle` | `(name, rank) → string` | "Now 2nd in …" |
| `laterWords` | `(checkin) → string` | "Later, open till noon" |
| `privacySentence` | `(trackers) → {kind, text} \| null` | the one privacy sentence (names a form's off-profile and private columns, P8.3) |
| `streakWords` | `(checkin, result) → {value, rule} \| null` | streak with its rule |

Out-of-scope deps: `scale.fromStored`, `dataset.fieldDisplay/newestFirst/namingField` (in scope), `readings.fmtReal/fmtShort` (in scope), `kinds.goalOf`.
Phase 8 deps (cited, never re-specified here): 07 `figures.isMeasured`,
`figureUnit`, `figureStep`, `figureDecimals`, `measuredFigure`,
`measuredFigureStored`, `displayNumberText`, `pickName`, `recordToDisplay`,
`storedToDisplayNumber`; 07 `figureHelpers.measuredOf`; 09
`workout.isWorkout`, `sportOf`, `rowFigure`, `countWords` (a workout the
app doesn't know reads 09's `WORKOUT_FALLBACK` through `sportOf`, never
by name here); 08 `fieldPrivacy.fieldVisibility`, `hasFieldVisibility`,
`trackerVisibility`; 01 `SPACE_COPY.notEncrypted`. P9.2 deps: 05
`trackerPage.paceReading`, `paceClause` (05 §2.5.14, over 2.21's
`goalPlan` and `paceShort`; 2.2.6, 2.2.7).

### 1.3 `checkinFlowMerge.js`

| Export | Signature | Purpose |
|---|---|---|
| `mergeOccurrenceValues` | `(local, server, base) → value` | three-way merge of two devices' occurrence copies |
| `sameOccurrence` | `(a, b) → bool` | lists as sets + startedAt + finishedAt equal |

### 1.4 `checkinSetup.js` (the setup screens)

Constants: `WEEKDAYS`, `ALL_DAYS`, `SETUP_KINDS`, `PRIVACY_LINE`, `NAME_MAX`,
`MAX_TIMES`, `MAX_CHECKINS`, `MAX_CHECKIN_TRACKERS`, `ERROR_ORDER` (2.4.1).

| Export | Signature | Purpose |
|---|---|---|
| `howMany` | `(n) → string` | Once / Twice / N times (clamped 1..24) |
| `joinWords` | `(list) → string` | "a, b and c" |
| `cleanClock` | `(t) → 'HH:MM' \| null` | pad `7:00` → `07:00` |
| `cleanTimes` | `(list) → 'HH:MM'[]` | valid, unique, sorted, ≤24 |
| `cleanDays` | `(list) → int[]` | ISO weekdays unique sorted |
| `daysPhrase` | `(days) → {lead, tail, every}` | "Weekdays" / "on weekdays" |
| `windowOf` | `(device) → {from, to}` | device window or default |
| `scheduleWords` | `(checkin, device) → string` | schedule in words |
| `trackerCount` | `(n) → string` | "No trackers" / "1 tracker" / "6 trackers" |
| `canAsk` | `(tracker) → bool` | present, not archived, not in a space, not connected |
| `askedTrackers` | `(checkin, trackersByUri: Map) → tracker[]` | what it will ask |
| `checkinName` | `(checkin) → string` | name or "Untitled" |
| `checkinRow` | `(checkin, device, trackersByUri) → {id,title,subtitle,paused,count}` | list row |
| `dayAfter` | `(now, n=1) → day` | local day n after now |
| `pauseEndFor` | `(dayKey) → Date \| null` | local midnight of that day |
| `untilWords` | `(until, now, locale) → string` | "Monday 26 October", year/time when needed |
| `pauseState` | `(config, now) → {paused, until}` | account-wide pause |
| `suggestTime` | `(takenTimes) → string` | 20:30, 07:00, 12:00 or '' |
| `suggestName` | `(usedNames, time) → string` | name suggestion |
| `draftFrom` | `(checkin \| null, device, {suggest}) → Draft` | editable draft |
| `addTimeSlot` | `(draft) → patch \| null` | add a time slot |
| `removeTimeSlot` | `(draft, i) → patch \| null` | take a slot out |
| `timesNote` | `(draft) → string` | line under the times |
| `scheduleFromDraft` | `(draft) → schedule` | record schedule (no clock times) |
| `deviceFromDraft` | `(draft) → {times, window} \| {}` | device settings |
| `promptChanges` | `(draft, trackersByUri) → [{tracker, prompt}]` | prompts edited here |
| `draftKey` | `(draft) → string` | comparable JSON |
| `isDirty` | `(draft, initial, trackersByUri) → bool` | unsaved changes |
| `savedTrackerUris` | `(list) → uri[]` | public at-uris, once each |
| `validateDraft` | `(draft, {asked, missing, nameHint}) → {field: words}` | errors |
| `windowCrossesMidnight` | `(w) → bool` | to < from |
| `notAskedWhy` | `(tracker) → string` | why a tracker isn't asked |
| `trackerChoices` | `(trackers, included) → rows` | pickable trackers |
| `orderRows` | `(list, trackersByUri) → rows` | the ask order shown |
| `trackerCounts` | `(list, trackersByUri) → {asked, missing}` | counts for validation |
| `toggleIn` | `(list, uri, on, trackersByUri) → list` | add/remove a tracker |
| `moveIn` | `(list, uri, delta, isShown) → {list, index, total} \| null` | move among shown rows |
| `movedWords` | `(name, delta, index, total) → string` | screen-reader words |

Out-of-scope deps: `trackerGlyph.colorIdOf` (= `labelOf(t) ?? 'grey'`),
`trackerPage.sourceName(collection)` (`'your <Known source name>'` or
`'another app'`, from `connection.KNOWN_SOURCES`), `connection.hasConnection`,
`spaceUri.isSpaceUri`.

### 1.5 `reminders.js`

| Export | Signature | Purpose |
|---|---|---|
| `REMINDER_KINDS` | const `['times','random']` | kinds with moments |
| `reminderEligibility` | `(checkin, device) → 'ok'\|'kind'\|'no-time'` | can it remind |
| `reminderSchedule` | `(checkin, device, {timezone, pausedUntil}) → schedule \| null` | backend payload |
| `reminderFingerprint` | `(schedule) → string` | stable JSON array |
| `sameMoments` | `(a, b) → bool` | same moment-defining fields |
| `isIosLike` | `(nav) → bool` | web: iPhone/iPad detection |
| `pushSupportFrom` | `(env) → 'ios-home-screen'\|'unsupported'\|'ok'` | web push support |
| `REMINDER_LABEL`, `REMINDER_COPY` | consts | copy (verbatim 2.5) |
| `reminderPrivacy` | `(kind) → string` | privacy sentence |
| `reminderRow` | `(input) → {state, checked, disabled, description, showPrivacy}` | the switch row |

`backend/lib/push-schedule.js` (the server twin, CommonJS; semantics in
2.5.1): constants `MAX_COUNT`, `DEFAULT_RANDOM_WINDOW`, `CHECKIN_ID_RE`,
`REMINDER_KINDS`, `STALE_MS` (30 min), `LOOKAHEAD_DAYS` (9), `PUSH_HOSTS`;
functions `isDay`, `addDays`, `isoWeekday`, `parseClock`, `cleanClock`,
`isValidTimeZone`, `offsetAt`, `localDay`, `zonedInstant`, `seedFor`, `lcg`,
`windowMinutes`, `randomMinutes`, `normalizeScheduleInput`, `runsOn`,
`momentsForDay`, `nextMoment`, `isMoment`, `isStale`, `keepDueMoment`,
`isPausedAt`, `occurrenceRkey`, `reminderText`, `reminderPayload`,
`scheduleFromRow`, `freshVeto`, `isPushEndpoint`, `readSubscriptionInput`.
Only `reminderText`/`reminderPayload` (the notification's words and target)
and the moment rules reach the native app; the rest is server-only.

### 1.6 `goals.js`

| Export | Signature | Purpose |
|---|---|---|
| `deriveGoalStatus` (also default) | `(tracker, entries \| null, {now}) → GoalStatus` | the goal engine |
| `countFromDay` | `(goal, agg?, tracker?) → dayKey \| ''` | P9.3: the day a total or a count counts from (2.6.5) |
| `goalSeriesDays` | `(tracker, entries, goal?) → {agg, days, targetScale} \| null` | P9.2: a reach's figure day by day, for `goalPace.js` (2.6.9; its reader is 2.21's `goalPlan`) |

Private: `clamp01`, `startOfDay`, `targetFraction`, `latestReading`,
`daysSinceLastPositive`, `shape`, `resolveSeries`, `deriveStreak`,
`deriveReach`, `deriveRange`, `deriveLimit`, `round`.

Phase 8 deps: 07 `figureHelpers.goalFigureOpts` and 07
`figures.measuredFigure` (a measured goal's label, 2.6.5 to 2.6.7). P9.3:
`dates.stampDay` (in scope, 2.12.1).

### 1.7 `goalForm.js`

| Export | Signature | Purpose |
|---|---|---|
| `PER_DAY` | const `{day:1, week:7, month:30.4, year:365}` | pace divisors |
| `GOAL_KIND_WORDS`, `GOAL_FORM_OPTIONS` | consts | words (verbatim 2.9) |
| `goalKindsFor` | `(substrate, inputMethod) → kind[]` | `[]` for project, else `goalsForInput` |
| `reachAggFor` | `(substrate, inputMethod) → agg[]` | `REACH_AGG_FOR_INPUT` lookup |
| `defaultAgg` | `(substrate, inputMethod, bounds?) → agg` | mean for a bounded input, else first |
| `resolveBinding` | `(goal, fields, rollups, tracker?) → binding \| null` | dataset goal binding (measured: owner's unit + `figure`; workout: the sport's count noun) |
| `bindingOptions` | `(fields, rollups, goalType, tracker?) → options` | what a dataset goal can measure (a workout's count is "Runs"; a workout has no totals) |
| `bindingId` | `(binding) → string` | `'count::'`, `'field:k'`, `'rollup:k'`, `''` |
| `goalContext` | `({type, substrate, inputMethod, scale, unit, rating, binding, spec}) → ctx` | form context (+ `spec`, `figure`, `measured`, and `step`/`decimals` when measured) |
| `goalFormFrom` | `(goal, ctx) → form` | stored goal → form strings (a measured figure in its owner's unit, full precision) |
| `goalFromForm` | `(form, ctx, prev?) → goal` | form → `#goal` (an untouched measured figure keeps `prev`'s stored number) |
| `goalFormSignature` | `(ctx) → string` | re-init key (`\|<unit>` appended when measured) |
| `goalTargetSpan` | `(form, ctx) → {min, max}` | picker span (scaled) |
| `goalFormPace` | `(form, ctx) → string` | "That is 2.9 km a day." (measured: "That is 2.86 km a day.") |
| `goalFormDuration` | `(form) → string` | "That is 2h 15m." |
| `formBuilds` | `(form, ctx) → bool` | P9.2: the reach builds over time, so it offers By when and Checkpoints |
| `formCanCountFrom`, `formCountsFrom` | `(form, ctx) → bool` | P9.3: Counts can be, or is, From a date (a total or a count that builds) |
| `yearDays`, `yearGoal`, `formIsYearly`, `formCounts`, `countsPatch` (web, 2027-01-01, P9.4) | see `goalForm.js` | Counts' third choice on the web, This year; with `goalFormFrom`'s third argument `{ now }` and the form's `yearly` and `yearPrev`. NOT PORTED (00's I-151): `GoalFormModel` is the rows above |
| `formStartDay` | `(form, now?) → dayKey \| ''` | P9.2: the plan's first day as the form knows it |
| `checkpointIssues` | `(form, ctx, {now, detail}) → issue[]` | P9.2: `'past'`, `'late'`, `'early'`, `'order'` or `''` per row (Swift: the `detail` list, `[GoalPace.CheckpointIssue]`, 2.9) |
| `markedCheckpoints` | `(form, ctx, opts) → number` | P9.2: the rows marked (Save's blocker) |
| `nextCheckpoint` | `(form, ctx, {decimals, current}) → row` | P9.2: a new row, halfway to the target |
| `CHECKPOINT_NAME_MAX` | const `60` | a checkpoint's name in graphemes (and at most 300 UTF-8 bytes: the private `CHECKPOINT_NAME_BYTES`, Swift's internal `checkpointNameBytes`) |

The P9.2 and P9.3 rows are specified in 2.9; they read through
`goalPace.js` (its inventory 1.19, its rules 2.21).

Out-of-scope deps: `kinds.REACH_AGG_FOR_INPUT`, `kinds.goalsForInput` (01-model
3.14), `dates.dayKey`, `dayStamp`, `stampDay` (in scope; P9.2 replaced
`dateToIso`/`isoToDate` here). P9.2: `goalPace.MAX_CHECKPOINTS`,
`buildsOverTime`, `checkpointIssuesFor`, `orderCheckpoints`;
`trackerDraft.clampText`. Phase 8: 07 `figures.isMeasured`,
`figureUnit`, `figureStep`, `figureDecimals`, `recordToDisplay`,
`displayToRecord`; 07 `units.formatNumberIn`; 09 `workout.isWorkout`,
`sportOf`, `storedSportOf`, `WORKOUT_FALLBACK`.

### 1.8 `goalText.js`

| Export | Signature | Purpose |
|---|---|---|
| `goalLine` | `(goal, scale, substrate) → string` | spec-grammar line |
| `INPUT_WORDS` | const | input methods in words |
| `runOut` | `(targetDate, now) → string` | "6 weeks left" (Swift takes `cal:`, 2.10.3) |
| `goalClause` | `(tracker) → string \| null` | "goal 20 km a week" |
| `specLine` | `(tracker, {goal, now}) → string` | "Time · a timer · goal 30m a day" |
| `goalWords` | `(tracker, goal?) → string` | settings row phrase |
| `readTarget` | `(fmt, unit, value) → string` | value with unit |
| `countNouns`, `countText` | `(t) → {one, many}`, `(n, t) → string` | P9.2: a count in the tracker's nouns ("24 notes", "1 match"; 2.10.4) |
| `goalSpan` | `(tracker, g, agg, now?) → string` | P9.2: "by Dec 31", "from Jan 1 to Dec 31", "since Jan 1" (en-US, through `goalPace.dayText`) or `''` (2.10.4) |

Out-of-scope deps: `trackerSettings.goalScaleOf(v, goal)` and
`trackerSettings.goalMeasure(tracker, entries, goal).unit` (contracts in
2.10.5). Phase 8: 07 `figureHelpers.goalFigureOpts`, `goalFigure`; 07
`figures.isMeasured`, `figureUnit`, `measuredFigure` (2.10.4, 2.10.5).
P9.2: `dates.stampDay` and `goals.countFromDay` (in scope; `isoToDate` and
`shortDate` are no longer read here), `goalPace.buildsOverTime`, `dayText`
(1.19, 2.21), 09 `workout.sportOf`.

### 1.9 `metrics.js`

| Export | Signature | Purpose |
|---|---|---|
| `valuesByDate` | `(entries) → {date: value}` | last write wins |
| `habitPeriod` | `(tracker) → frequency` | `goal.cadence.frequency` or `'daily'` |
| `PERIOD_LABEL`, `PERIOD_THIS` | consts | words |
| `habitTarget` | `(tracker) → int ≥1` | `floor(timesPerPeriod)` or 1 |
| `habitRate` | `(tracker) → 0..100` | `cadence.rate` clamped, 0 absent |
| `habitMultiPerDay` | `(tracker) → bool` | daily and target > 1 |
| `habitPerDayMax` | `(tracker) → int` | target if daily else 0 |
| `periodData` | `(entries, period) → {key: {count, logged}}` | per-period tallies |
| `habitStreak` | `(entries, period, target, now) → int` | consecutive met periods |
| `successCount` | `(entries, period, target) → int` | met periods |
| `loggedPeriodCount` | `(entries, period) → int` | periods with any entry |
| `forgivingStreak` | `(entries, period, target, ratePct) → {...}` | reads the real clock |
| `periodProgress` | `(entries, period, target, now) → {count, target, met}` | current period |
| `lastNPeriods` | `(entries, period, n, target) → [...]` | reads the real clock |
| `lastNDays` | `(entries, n) → [...]` | reads the real clock |
| `heatmapDays` | `(entries, weeks) → [...]` | `lastNDays(entries, weeks*7)` |
| `todayState` | `(entries, period, target) → state` | reads the real clock |
| `targetCurrentScaled` | `(entries, aggregation, startValueScaled) → number` | latest or sum |
| `meanScaled` | `(entries) → number` | mean, 0 empty |
| `recentValues` | `(entries, n) → number[]` | last n values |
| `todayValueScaled` | `(entries) → value \| undefined` | reads the real clock |
| `goalReached` | `(tracker, entries) → bool` | reach met (share triggers) |
| `allTimeMaxScaled` | `(entries) → number` | max ≥ 0 |
| `STREAK_MILESTONES` | const `[3,7,14,30,60,100,150,200,365,500,1000]` | |
| `streakMilestone` | `(streak) → int` | streak if a milestone else 0 |
| `entriesInScope` | `(entries, {period, scope, rollingWindowDays}, now) → entries` | current window |

### 1.10 `analytics.js`

| Export | Signature | Purpose |
|---|---|---|
| `localKey` | `(Date) → day` | local day key |
| `parseDay` | `(key) → Date` | `new Date(key + 'T00:00:00')` (local midnight; Invalid Date for junk) |
| `dailyItemCounts` (alias `dailyCountEntries`) | `(entries) → [{value:{date,value}}]` | rows per day, ascending |
| `withinRange` | `(entries, rangeDays, now) → entries` | last N days (lower bound only) |
| `series` | `(entries, {rangeDays, scale, fill, empty, now}) → [{key,date,value}]` | real values per logged day |
| `fillDays` | `(points, {rangeDays, empty, now}) → points` | densify days (≤1830) |
| `bucketLabel` | `(Date, period) → string` | localized bucket label |
| `buckets` | `(entries, {period, aggregation, rangeDays, scale, fill, empty, now}) → bars` | per-period bars |
| `fillBuckets` | `(bars, {period, rangeDays, empty, now}) → bars` | densify periods (≤520) |
| `calendarCells` | `(entries, {weeks, scale, now}) → cells` | Mon..Sun grid |
| `maxValue` | `(items) → number` | max ≥ 0 |
| `distributionByChoice` | `(entries) → [{label,count,pct}]` | choice tally |
| `dailyDurationTotals` | `(entries) → [{value:{date,value}}]` | seconds per day |
| `durationByCategory` | `(entries, {rangeDays, now}) → [{label,seconds,count,pct}]` | time split |
| `sessionsForDay` | `(entries, dateKey) → sessions` | a day's sessions |
| `findSessionConflicts` | `(entriesByTracker) → conflicts` | double stops (time sessions only: a game match or a form row is skipped) |
| `fieldSeries` | `(entries, fieldKey, scale) → [{value:{date,value}}]` | dataset field series |
| `rollupSeries` | `(entries, rollupDef, fieldScales) → [{value:{date,value}}]` | rollup per row |
| `parseRollupExpr` | `(expr, fieldKeys) → AST` (throws) | the rollup parser |
| `evalRollup` | `(ast, values) → number` | evaluate (0 for missing/÷0/non-finite) |
| `gameSessionTotal` | `(session, scoring, {side, scale}) → number \| null` | match total |
| `deriveGameResult` | `(session, scoring, {scale}) → 'win'\|'loss'\|'draw'\|null` | result |
| `isFinishedMatch` | `(session) → bool` | has `result` or `endedAt` |
| `winLossRecord` | `(entries) → [{label,count,pct}]` | W/L/D tally |
| `headToHead` | `(entries) → [{opponent,wins,losses,draws,games}]` | per opponent |
| `sessionScoreSeries` | `(entries, scoring, {scale}) → series` | my totals |

### 1.11 `readings.js`

| Export | Signature | Purpose |
|---|---|---|
| `fmtReal` | `(n, scale) → string` | formatFixed(min(scale,3)) or formatNum |
| `fmtShort` | `(n, scale) → string` | fmtReal minus trailing zeros |
| `trackerReading` | `(tracker, entries, now, ctx) → string` | figure under a name |
| `runningTotal` | `(tracker, entries, date, now, ctx) → {text, cadence}` | a period's running figure |
| `entryText` | `(tracker, item) → string` | one entry in words |
| `notYetToday` | `(trackers, entriesByTracker, now) → [{uri,name,label}]` | nothing today |
| `soloFigure` | `(tracker, entries, now, liveSeconds, ctx) → {fig, sub} \| null` | page head |
| `figureFor` | `(tracker, entry) → string` | one number entry |
| `weekNumberFigures` | `(tracker, entries, win, now) → {...}` | week figures |
| `quickInputFor` | `(tracker) → input \| null` | one-tap input method |
| `itemReading` | `(item) → string` | an AppView feed item's reading |

Out-of-scope deps: `kept.paceFor(tracker)`, `kept.keptOnDate(...)` (contract
2.11.6), `connection.unitFor(tracker, n)` (singular unit for a connected count
of 1), `connection.hasConnection`, `format.formatReading` (in scope). Phase 8:
07 `figures.isMeasured`, `measuredFigure`, `measuredFigureStored`, `figureUnit`; 07
`figureHelpers.measuredOf`, `itemTracker` (2.11.3 to 2.11.5). `project.projectSteps`
reads `ctx.partsState` (2.18).

### 1.12 `dates.js`, `duration.js`, `format.js`, `num.js`, `labels.js`

`dates.js`: `dayKey(d=now)`, `parseDayKey(key)`, `dayName(d)` "Wed 16",
`isoWeek(d)`, `weekWindow(anchor, now)` → `{start, end, cols[7]}`,
`shiftWeek(anchor, delta)`, `weekDays(now)` (rolling 7, today last),
`dateToIso(d)` (local midnight ISO or undefined), `isoToDate(iso)` (local day
or ''), `dayStamp(key)` (that day's noon UTC or undefined; P9.2),
`stampDay(iso)` (a goal's stored date as a day key or ''; P9.2),
`plusDays(n, from)`, `hhmm(x)` ('' when none), `shortDate(iso)` ("Aug
20"), `weekdayName(d)` (English), `groupByDay(entries, now)`,
`routeDayWords(date, now)` ("today", "yesterday", "Friday", "11 Oct", "30 Dec
2025"; P8.6, 2.12.1).

`duration.js`: `formatDuration(s)` "2h 15m", `formatClock(s)` "MM:SS"/"H:MM:SS",
`formatDurationPadded(s)` "1h 06m", `hoursMins(s)` "1:32", `hoursSpaced(s)`
"1 h 06", `hmsToSeconds({hours, minutes, seconds})`, `clockText(s)` "52:10" /
"1:02:05" (unpadded; P8.5), `parseClock(text)` (typed clock or minutes →
seconds; not `checkin.parseClock`, 2.12.2).

`format.js`: `relativeTime(iso)` (real clock), `timeLabel(iso)`,
`dayLabel(dateStr)` (real clock), `viewerLocale()`, `formatNum(n)`,
`formatPlaces(n, places, { trim })`, `formatFixed(n, places, { trim })`,
`forOthers(write)`, `formatCompact(n)`,
`formatReading(value, unit, dash='—')`, `pluralize(n, one, many)`,
`namesWords(names)` ("A, B and C", "A, B, C and 2 more"; P8.4).

`num.js`: `clamp(v, lo, hi)`, `snapToStep(raw, step, min, max)`,
`ratio(value, min, max)`, `pct(...)`, `pctStr(...)`, `initials(name)`.

`labels.js`: `LABELS`, `LABEL_IDS`, `labelOf(trackerOrRaw)` (also default),
`labelName(id)`.

### 1.13 `leveling.js`, `levelText.js`, `constants/schemes.js`

`leveling.js`: `XP`, `cumulativeXpForLevel(level)`, `levelForXp(xp)`,
`levelProgress(xp)`, `TITLES`, `titleForLevel(level)`,
`schemesUnlockedBetween(from, to)`, `titleUnlockedBetween(from, to)`,
`nextSchemeUnlock(level)`, `BADGES`, `BADGES_BY_ID`, `deriveStats(state)`
(+ `groupNames`, the folders that are a group's descriptor),
`computeXp(stats)` (the folder line split into "Areas" and "Groups you
named"), `levelingFromXp(xp)`, `deriveLeveling(state)`, `scoredDay(v)`,
`checkinXp(state, answers)` (2.14.5b). Phase 8 dep: 05
`trackers.isSpaceDescriptor`.

`levelText.js`: `levelWords({level, title, progress})` →
`{head, xp, toNext, pct, into, span, left}`.

`schemes.js`: `COLOR_SCHEMES`, `DEFAULT_SCHEME`, `SCHEME_IDS`,
`UNLOCKABLE_SCHEMES`, `isSchemeUnlocked(scheme, level, referralPremium)`.

### 1.14 `pace.js`, `clock.js`, `timeTracking.js`, `timeEntry.js`

`pace.js`: `daysBetween(a, b)`, `projectPace({...})` (P9.2 removed the
unused `targetPace` and `targetPaceForTracker`; a goal's pace is
`goalPace.js`, §1.19, §2.21).

`clock.js`: `LAST_CLOCK_KEY = 'tracker-last-clock'`, `readLastClock(did)`,
`writeLastClock(did, uri)`, `elapsedSeconds(startedAt, nowMs)`,
`timeTrackers(trackers)`, `armedClockTracker(trackers, running, lastUri)`.

`timeTracking.js`: re-exports `CATEGORY_MAX_CHARS` (40), `MAX_CATEGORIES` (64)
from `trackerDraft.js`; `NO_CATEGORY = 'No category'`; `weekEntries(entries,
now)`, `weekByCategory(entries, now, {running, trackerUri, nowMs})`,
`todaySessions(entries, now)`, `clockModel(running, trackers, {trackerUri,
nowMs})`, `stopWords(seconds, name)`, `categoryChoices(categories, current)`,
`startCategory(categories, {picked, last})`, `segmentsFit(trackWidth, widths,
{max})`, `liveConflicts(stored, trackerUri, entries)`,
`conflictChoice(conflict)`, `categoryIssues(list)`, `renameCategory(list, i,
text)`, `removeCategory(list, i)`, `restoreCategory(list, removed, index)`,
`moveCategory(list, i, dir)`, `canAddCategory(list)`.
Out-of-scope dep: `trackerDraft.clampCategory(s)` = `clampText(s, 40, 80)`
(graphemes, UTF-8 bytes).

`timeEntry.js`: `DAY_MIN = 1440`, `MIN_STEP = 5`, `fmtMin(v)`, `parseMin(raw)`,
`dayBefore(key)`, `seedFor(entry, today, now)`, `spanMinutes(start, end)`,
`crossesMidnight(start, end)`, `timeLocked(editing, touched)`,
`canSaveSession({hasTracker, date, busy, locked, startMin, endMin})`,
`sessionTimes(date, startMin, endMin)`, `categoryOptions(categories,
current)`.

### 1.15 `dataset.js`

`NUMERIC_FIELD_TYPES`, `MEASURE_FIELD_TYPES`, `FIELD_TYPES`, `SELECT_AT`,
`MOVING_ERROR` (P8.5: `'Moving time needs h:mm:ss, mm:ss or minutes.'`),
`slug(s)`, `newField(id)`, `detailOf(f)`, `serializeFields(rows, {system,
withVisibility})`, `numericFieldKeys(rows)`, `fieldsToRows(fields, makeId,
{system})`, `rollupsToRows(rollups, makeId)`, `isValidExpr(expr, fieldKeys)`,
`inferRollupDimension(expr, fields)` (P8.1), `serializeRollups(rows,
fieldKeys, fields)`, `ratingOptions(f)`, `blankDraft(fields)`,
`rowToDraft(fields, entry, {tracker})`, `draftToFields(fields, draft,
{tracker, seed})`, `missingRequired(fields, draft, opts)`,
`movingError(fields, draft, {tracker})` (P8.5), `fieldDisplay(field, fv,
tracker?)`, `fieldFigure(field, fv, tracker?)`, `fieldHead(field, tracker?)`,
`fieldKeyLine(f, tracker?)`, `rollupAstsFor(rollups, fieldKeys)`,
`astVars(ast)`, `rowRollup(entry, ast, fieldScales)`, `rowLine(fields, entry,
{skipKey, tracker})`, `namingField(fields)`, `bestPerField(fields, entries,
tracker?)`, `bestByName(fields, entries, {limit, tracker})`,
`newestFirst(entries)`, `fieldScalesOf(fields)`, `headlineMeasure(fields,
rollups)` (+ `opts`), `measureValue(measure, entry, fieldScales)`,
`weeklyVolume(entries, weekKeys, measure, fieldScales)`,
`lastSession(entries)`, `tableLayout(fields, measure)`. Out-of-scope dep:
`tid.generateRkey` (01-model `generateTid()`). Phase 8 deps: 07
`units.DIMENSIONS`, `decimalsFor`, `isDimension`, `isUnitOf`, `measureFields`,
`pickedUnit`, `viewerSystem`; 07 `figures.isMeasured`, `figureUnit`,
`measuredFigure`, `measuredFigureStored`, `storedToDisplayNumber`; 07
`figureHelpers.inputText`, `typedToStored`; 09 `workout.isMovingField`,
`movingText`, `movingUnitSeconds`, `parseMoving` (2.17).

### 1.16 `project.js`, `projectSteps.js`, `completions.js`

`project.js`: `goalPartsHold(tracker, entries, partsState?)` (P8.3:
`null \| 'loading' \| 'unavailable'`), `resolveMilestones(project, trackers,
entriesByTracker, now?, {partsState})` (+ `held` on a held step),
`stepsInOrder(milestones)`, `missingLinkCtx(project, ctx, where)`,
`projectSteps(project, ctx, where)` (`ctx.partsState`),
`projectProgress(project, trackers, entriesByTracker, {partsState})`,
`linkedNote(m, trackers)`, `projectSpan(project, now)`. Phase 8 deps: 08
`fieldPrivacy.goalReadsPrivate`, `privatePartsHold`.

`projectSteps.js`: `MAX_STEPS = 100`, `STEP_TITLE_MAX = 200`,
`STEP_TITLE_MAX_BYTES = 400`, `clampStepTitle(s)`, `canLinkFrom(dest, uri)`,
`linkCandidates(trackers, {projectUri, space})`, `linkedLine(m, trackers)`,
`stepNote(m, trackers)`, `stepsModel(project, ctx)`, `stepsMeta(model)`,
`finishByWords(project, now)`, `paceLine(project, ctx, now)`, `addStep(steps,
{id, title, trackerUri})`, `renameStep(steps, id, title)`, `removeStep(steps,
id)`, `restoreStep(steps, removed, index)`, `moveStep(steps, id, dir)`,
`linkStep(steps, id, trackerUri)`, `linkedTitle(candidate)`, `untitled(m)`.
Out-of-scope deps: `kinds.hasActiveGoal`, `spaceUri.spaceOfUri`,
`trackerPage.goalRowWords(tracker)`, `trackerDraft.clampText`.

`completions.js`: `completionSnapshot(trackers, entriesByTracker,
{partsState, prev, now})` (a held goal or project keeps `prev`'s value or is
left out; P9.2 adds `now` and the snapshot's `checkpoints` and `goals`),
`checkpointKey(c)`, `goalSignature(goal)` (P9.2),
`completionEvents(prev, next, trackers)`, `completionTitle(event)`,
`rebaseOnLoad(prev, before, after)` (web `574c75f2`, 2.18.3). P9.2
deps: `goalPace.checkpointsOf`, `goalPlan`, `hasPlan` (§1.19, §2.21).

### 1.17 `game.js`, `gameScorecard.js`, `cricket.js`, `constants/gamePresets.js`

`game.js`: `RESULT_WORD`, `liveMatchRkey(entries)`, `scoreScale(tracker)`,
`resultModeOf(tracker)`, `scoreWord(tracker)`, `matchRecord(tracker,
entries)`, `recordLine(w, l, d)`, `matchReading(tracker, entry, {liveRkey})`
(alias `readingOf`), `matchWho(tracker, entry)`, `derivedResult(tracker,
session)`, `endButton(resultMode, picked, derived)`.

`gameScorecard.js`: `RESULTS`, `resultModes(format)`, `isVersus(t)`,
`isCricket(t)`, `roundFieldsOf(t)`, `blankRound(fields)`, `parseNumber(raw)`,
`roundFromDraft(fields, draft, {versus})`, `roundErrors(fields, draft,
{versus})`, `roundToDraft(fields, round)`, `sideWords(fields, bag)`,
`roundRows(tracker, session)`, `matchTotals(tracker, session)`,
`totalUnit(tracker)`, `cricketTurnWords(bag)`, `marksWords(n)`,
`cricketGrid(session, pending, thrower)`, `pendingWords(pending)`,
`recordRows(tracker, entries)`, `headToHeadRows(tracker, entries)`,
`recentOpponents(entries, limit)`, `matchHead(tracker, session)`,
`oppName(session)`, `gameLocks(tracker, count)`, `scoreFieldOptions(rows)`,
`draftResultMode(config)`, `restoreRoundOps(current, removed, index)`.

`cricket.js`: `CRICKET_TARGETS`, `CRICKET_KEYS`, `MARKS_TO_CLOSE`,
`faceValue(key)`, `cricketState(session)`, `cricketDecided(session)`,
`deriveCricketResult(session)`, `markGlyph(count)`.

`gamePresets.js`: `GAME_TEMPLATES` (two-level template tree with `config()`
factories), `toDraftRoundFields(fields)`.

### 1.18 `journal.js`

`JOURNAL_LIMITS`, `JOURNAL_PAGE = 25`, `newestEntries(entries)`,
`dayHeading(date, now, locale)`, `photosOf(entry)`, `entryName({title,
choice, time}, day)`, `journalItem(entry, {day})`, `journalDays(entries, {now,
limit, locale})`, `photoLabel(index, count)`, `photoName(img, index, count)`,
`stepPhoto(index, count, dir)`, `keptPhotos(entry, removed)`,
`photoRoom(kept)`, `imagesForEdit(entry, removed, uploaded)`,
`composerBlocker(kind, {text, choice})`, `choiceOptions(vocabulary,
current)`, `SPACE_PHOTOS`, `deleteEntryWords(item)`, `savedWords(name,
{edit})`.

### 1.19 `goalPace.js`

P9.2 and P9.3 (D-30): pace toward a goal. Pure, derived, never stored. The
rules are 2.21; the Swift API is 3.12 (`GoalPace`).

| Export | Signature | Purpose |
|---|---|---|
| `MAX_CHECKPOINTS` | const `12` | the most checkpoints a goal keeps |
| `GOAL_FIGURE_KEYS` | const `['targetValue', 'min', 'max', 'startValue']` | the goal's figures that move together |
| `daysFrom` | `(a, b) → int` | local days from day key `a` to `b` |
| `addDays` | `(day, n) → dayKey` | a day key `n` local days on |
| `reachAggOf` | `(tracker, goal?) → 'sum' \| agg` | a reach's aggregation as the goal reads it (a count is `'sum'`; Swift: `''` for one that isn't a string, 2.21.2) |
| `countsWhole` | `(tracker, goal?) → bool` | the figure is a whole count |
| `readsPerDay` | `(tracker, goal?) → bool` | a latest reading that is a per-day benchmark |
| `buildsOverTime` | `(tracker, goal?) → bool` | a reach that takes By when and checkpoints |
| `mapGoalFigures` | `(goal, fn) → goal` | every figure (and checkpoint value) through `fn`, copy on write |
| `checkpointsOf` | `(goal) → checkpoint[]` | the checkpoints with a number |
| `checkpointIssuesFor` | `(list, {target, down, deadline, startDay}) → {issue, prior?}[]` | each row's blocker |
| `checkpointProblem` | `(goal, {startDay}) → issue \| ''` | a stored goal's first blocker |
| `checkpointProblemCount` | `(goal, {startDay}) → int` | how many rows block |
| `hasPlan` | `(tracker, goal?) → bool` | builds and has a date or a checkpoint |
| `planStartDay` | `(tracker, days?, now) → dayKey` | the plan's first day |
| `orderCheckpoints` | `(list, direction?) → checkpoint[]` | by value toward the target, then date |
| `lineAt` | `(points, t) → number \| null` | the plan line's figure at day `t` |
| `paceAlong` | `({points, t, current, baseline, target, direction, whole, today}) → pace` | on pace or behind, At this rate, To get there |
| `goalPlan` | `(tracker, entries, {now}) → plan \| null` | the whole plan |
| `restartedGoal` | `(tracker, {now, countFrom}) → goal` | Start again's goal |
| `startAgainGoal` | `(tracker, now) → goal` | the one Start again writes |
| `startAgainWords` | `(tracker, now) → string` | "Started again, it would run from …" |
| `canStartAgain` | `(plan) → bool` | Start again is offered |
| `dayText`, `whenText` | `(day, now) → string` | "Dec 31", "today", "yesterday" |
| `rateWords` | `(remaining, daysLeft, fig, {reading}) → string` | "2.4 km a day" |
| `endText` | `(plan, fig, now) → string` | the plan's end in words |
| `paceShort`, `paceNote`, `paceLine` | see 2.21.9 | the pace in a few words, a note, a line |
| `paceRows` | `(plan, fig, now) → {title, value}[]` | Reached, At this rate, To get there |
| `checkpointRow` | `(plan, c, fig, now) → {title, subtitle, value}` | one checkpoint |
| `paceMark` | `(plan) → number \| null` | the progress bar's mark, 0 to 1 |
| `challengePaceWords` | `({current, target, startDay, endDay, now, fig, whole, reaches}) → string` | a challenge's pace |

Private: `MS_DAY`, `figureAsOf`, `firstAt`, `reachedSince`, `addMonths`,
`wholeMonthsTo`, `PERIODS`, `cap`, `amountOf`, `spanText`,
`printsSomething`, `behindShows`.

Imports: `kinds.goalOf`, `substrateOf` (01); `goals.countFromDay`,
`deriveGoalStatus`, `goalSeriesDays`, `dates.dayKey`, `dayStamp`,
`parseDayKey`, `stampDay` (in scope); `scale.fromStored` (01); 07
`figureHelpers.goalFigureOpts`; 09 `workout.isMovingField`.

Importers (13): `goalForm.js`, `goalText.js`, `completions.js` (in scope);
05's `trackerPage.js`, `trackerForm.js`, `trackerDraft.js`,
`boardTiles.js`; 06's `shareLog.js` and `challengeView.js`; 02's
`trackerStore.js` (a copy's plan, `hasPlan` and `restartedGoal`); 12's
hook `useConnectionEditor.js` and screens `TrackerBody.jsx` (Start
again) and `settings/GoalPlanFields.jsx`.

The words are spec §6 "Pace toward a goal" and §7; the record is
`docs/tracker-framework-build-spec.md` §11.

---
## 2. Semantics and gotchas the port must preserve

### 2.0 Cross-cutting rules

#### 2.0.1 JS local time (`JSCalendar`)

The JS code builds and walks local times with these primitives; each must
behave identically in Swift:

| JS | Meaning | Swift (`JSCalendar`, section 3.2) |
|---|---|---|
| `new Date(y, m0, d, h=0, mi=0, s=0, ms=0)` | MakeFullYear (a year 0…99 is 1900 + y), then `MakeDay`/`MakeTime` with overflow (`m0=12` is next January, `d=32` rolls, `mi=90` is +1h30), then local → UTC | `make(y, m0, d, h, mi, s, ms)` |
| `d.getFullYear()/getMonth()/getDate()/getHours()/getMinutes()/getDay()` | local fields (month 0-based, `getDay` 0 = Sunday) | `parts(of:)` |
| `x.setHours(0,0,0,0)` (`startOfDay`) | `makeRaw(y, m0, d)` from the local fields (no MakeFullYear) | `startOfDay(_:)` |
| `x.setDate(x.getDate() + n)` | `makeRaw(y, m0, d + n, h, mi, s, ms)` keeping the wall time | `addingDays(_:to:)` |
| `x.setMonth(x.getMonth() + n)` / `setFullYear(y + n)` | same through `makeRaw` with month / year (day overflow rolls: Jan 31 + 1 month = Mar 3) | `addingMonths`, `addingYears` |
| `new Date('YYYY-MM-DDT00:00:00')` / `` new Date(`${date}T${HH:MM}:00`) `` | local parse = `makeRaw(...)` (`0050-01-01` is year 50); invalid text = Invalid Date | `parseLocal(day:hour:minute:)` (nil for Invalid Date) |
| `new Date('YYYY-MM-DD')` | UTC midnight (not used for day keys) | `JSDate.parse` (01-model) |

**Local → UTC disambiguation (ECMAScript `UTC(t)`)**, which Swift must
implement by hand from `TimeZone.secondsFromGMT(for:)`:

```
localMs = epochMs of the wall time as if it were UTC (proleptic Gregorian, MakeDay/MakeTime overflow)
offBefore = tz.secondsFromGMT(for: Date(ms: localMs - 86_400_000)) * 1000
offAfter  = tz.secondsFromGMT(for: Date(ms: localMs + 86_400_000)) * 1000
candidates = [offBefore, offAfter] (deduplicated)
             .map { localMs - $0 }
             .filter { tz.secondsFromGMT(for: Date(ms: $0)) * 1000 == localMs - $0 }
if !candidates.isEmpty  → result = candidates.min()          // repeated wall time: the EARLIER instant
else                    → result = localMs - offBefore         // skipped wall time: offset before the gap (moves forward)
```

Pinned (Europe/London unless noted):

| JS | ISO result | local reading |
|---|---|---|
| `new Date(2026, 2, 29, 1, 30)` (spring gap) | `2026-03-29T01:30:00.000Z` | 02:30 |
| `new Date(2026, 2, 29, 0, 90)` | `2026-03-29T01:30:00.000Z` | 02:30 |
| `new Date(2026, 9, 25, 1, 30)` (repeated hour) | `2026-10-25T00:30:00.000Z` | first 01:30 (BST) |
| `new Date(2026, 9, 25, 0, 0)` | `2026-10-24T23:00:00.000Z` | 00:00 BST |
| `new Date(2026, 9, 25, 2, 0)` | `2026-10-25T02:00:00.000Z` | 02:00 GMT |
| `new Date(2026, 0, 32, 12)` | `2026-02-01T12:00:00.000Z` | day overflow |
| `new Date(2026, 1, 30)` | `2026-03-02T00:00:00.000Z` | Feb 30 rolls |
| `new Date(2026, 11, 31, 23, 60)` | `2027-01-01T00:00:00.000Z` | minute overflow |
| `x = new Date(2026, 2, 28, 1, 30); x.setDate(29)` | `2026-03-29T01:30:00.000Z` | lands in the gap, 02:30 |
| America/Santiago `new Date(2026, 8, 6)` | `2026-09-06T04:00:00.000Z` | 01:00 (midnight skipped) |

**Calendar.** Gregorian arithmetic only. The zone comes in as `cal:
JSCalendar` with no default (C-31; the composition root passes
`JSCalendar.current`); never `Calendar.current` (01-model 3.6). `make`
applies MakeFullYear; `startOfDay`, the `adding*` steps and `parseLocal`
go through the internal `makeRaw`, which doesn't, as the setters and the
ISO parse don't (`make(50, 0, 1)` is 1950, `addingYears(-1900, to:
make(1950, 0, 1))` is year 50). Date words (2.0.3) are not Gregorian
arithmetic: they use the locale's own default calendar, as a browser does.

**Places that use raw millisecond arithmetic** (reproduce them literally,
including their DST quirks):

- `goals.daysSinceLastPositive`: `Math.round((startOfDay(now) - startOfDay(last)) / 86400000)`.
- `goalText.runOut`: `Math.round((end - now) / 864e5)` (end = `new Date(targetDate)`).
- `pace.daysBetween`: `Math.round((startOfDay(b) - startOfDay(a)) / 86400000)`.
- `dates.isoWeek`: `Math.ceil(((x - jan1) / 86400000 + 1) / 7)` on local midnights.
- `analytics.fillDays`: the span check `Math.round((end - start) / 864e5) + 1 > 1830`.
- `dataset.weeklyVolume`: `prevFrom = dayKey(new Date(parseLocal(first).getTime() - 7 * 864e5))`.
  In a week that follows a spring-forward change this lands one day early (the
  previous Sunday 23:00), so `prev` includes one extra day. Keep it.
- `project.projectSpan`: `now + 30 * 864e5`.
- `checkinFlow.sessionTimesFor`: `anchor - secs * 1000`, `start + secs * 1000`.
- `clock.elapsedSeconds`, `checkin` grace (`began + 60 * 60000`), and
  `timeEntry.sessionTimes` (`start + durationSeconds * 1000`).

#### 2.0.2 Number to text

- `String(n)` / template literal of a number: `jsNumberString` (01-model 4.11).
  `goals.round(n)` was printed this way (`14.1`, `20`, `71.8`, `0.82`); it is
  `formatFixed(n, 2, { trim: true })` now.
- `n.toFixed(k)`: `jsToFixed` (exact binary value, ties away from zero on the
  exact expansion).
- `formatNum(n)` = `n == null || Number.isNaN(n) ? '0' : Number(n).toLocaleString(undefined, { maximumFractionDigits: 3 })`.
  Swift `formatNum(_ n: Double?, locale: Locale)`:
  1. `nil` or NaN → `"0"`. (`Number(undefined)` path is unreachable: undefined is `== null`.)
  2. `±Infinity` → `"∞"` / `"-∞"` (ICU); not reached by app data.
  3. Take the shortest round-trip decimal digits of `|n|` (as `jsNumberString`
     does), round to at most 3 fraction digits **half away from zero in
     decimal** (`1.0005` → `1.001`, `2.0015` → `2.002`, `1.0004999` → `1`,
     `0.0005` → `0.001`), strip trailing fraction zeros.
  4. Group the integer part in threes with the locale grouping separator;
     join the fraction with the locale decimal separator (en-US `1,234.568`,
     de-DE `1.234,5`, fr-FR `1 234,5` with U+202F).
  5. Negative: prefix the locale minus (`"-"` in en-US). `-0` prints `"-0"`
     (JS does; reachable via `Math.round(-0.4)`), and `-0.0004` prints `"-0"`.
  Do not use `NumberFormatter` with default settings: its default rounding is
  half-even on the binary value. If `NumberFormatter` is used, set
  `numberStyle = .decimal`, `maximumFractionDigits = 3`, `minimumFractionDigits = 0`,
  `roundingMode = .halfUp`, and feed it `Decimal(string: jsNumberString(abs(n)))`
  so it rounds the shortest decimal, not the binary value; then add the sign.
  As built (K1.1), `JSFormat.formatNum` calls 06's
  `JSLocaleNumber.format(_:minimumFractionDigits:maximumFractionDigits:locale:)`:
  the digits are worked out by hand and only the symbols come from
  Foundation, through the internal `NumberSymbols`, built from
  `Locale(identifier:)` alone (never a `Locale`'s user preferences, which JS
  never sees) and cached by identifier.
- `formatPlaces(n, places, { trim })`: grouped, at exactly `places` decimals
  (`trim`: at most), in the reader's signs: `1650.5` at 2 is "1,650.50",
  "1.650,50" in de-DE, "1.650,5" trimmed. What rounds to nothing has no minus.
  `formatFixed` is the same without grouping, over `toFixed`'s digits:
  "1500.25", "1500,25". Swift: `JSFormat.formatPlaces(_:_:trim:locale:)` and
  `formatFixed(_:_:trim:locale:)`.
- `forOthers(write)`: what `write` prints is in en-US: a post's figures, for
  readers nobody knows. Swift has no such mode: the caller passes
  `viewer.forOthers` and its `locale` (07 §3.2, 00 C-274).
- A clock's text ("1h 06m", "52:10", "5:07 /km", "07:12") is in 0 to 9 in every
  language.
- `toLocaleString()` with no options (levelText) is the same as `formatNum`
  for the integers it prints.
- `formatCompact(n)`: `n == null || Number.isNaN(n)` → `'0'`; `|n| < 1000` → `formatNum(n)`; else the first of
  `1e9 'B'`, `1e6 'M'`, `1e3 'k'` with `|n| >= v`:
  `formatFixed(n / v, 1, { trim: true }) + suffix` (`1250` → `"1.3k"`, "1,3k"
  in de-DE, `12000` → `"12k"`, `1e21` → `"1000000000000B"`).

#### 2.0.3 Dates to words (locale)

| JS options | Swift `DateFormatter.setLocalizedDateFormatFromTemplate` | en-GB / en-US |
|---|---|---|
| `{ weekday: 'long' }` | `"EEEE"` | Sunday / Sunday |
| `{ weekday: 'long', day: 'numeric', month: 'long' }` | `"EEEEdMMMM"` | Sunday 18 October / Sunday, October 18 |
| same + `year: 'numeric'` | `"EEEEdMMMMy"` | Monday 4 January 2027 (en-GB may print `Monday, 4 January 2027`; the bench accepts either) |
| `{ day: 'numeric', month: 'long' }` | `"dMMMM"` | 12 October / October 12 |
| same + `year: 'numeric'` | `"dMMMMy"` | 18 October 2026 / October 18, 2026 (Settings' build date) |
| `{ month: 'long' }` | `"MMMM"` | October |
| `{ month: 'long', year: 'numeric' }` | `"MMMMy"` | October 2026 (07 `trackerMetrics`) |
| `{ month: 'short', day: 'numeric' }` | `"MMMd"` | 20 Aug / Aug 20 |
| same + `year: 'numeric'` | `"MMMdy"` | 1 Oct 2026 / Oct 1, 2026 (06 `challengeView`; 2.21.9's `dayText`) |
| `{ day: 'numeric', month: 'short' }` | `"dMMM"` | 31 Oct / Oct 31 |
| `{ month: 'short', year: '2-digit' }` | `"MMMyy"` | Oct 26 / Oct 26 |
| `{ weekday: 'short', month: 'short', day: 'numeric' }` | `"EEEMMMd"` | Tue 30 Jun / Tue, Jun 30 (30 June 2026 is a Tuesday) |
| same + `year: 'numeric'` | `"EEEMMMdy"` | Tue, 30 Jun 2026 / Tue, Jun 30, 2026 (05 `youSettings`) |
| `toLocaleTimeString({ hour: 'numeric', minute: '2-digit' })` | `"jmm"` | 20:20 / 8:20 PM; 8:05 / 8:05 AM |

These are the 14 `DateTemplate` cases (3.2); a new option set is a new case.
`hour: 'numeric'` is one hour letter: V8 asks ICU to match the skeleton's
hour length, so en-GB and de-DE print "8:05", not the locale pattern's
"08:05"; `DateWords.numericHour` shrinks a run of H, h, k or K outside quoted
literals to one letter. An Invalid Date (text `Date.parse` or `parseLocal`
rejects) prints `"Invalid Date"` (`JSFormat.invalidDate`) where JS calls
`toLocaleDateString` or `toLocaleTimeString` on it.

`Intl.DateTimeFormat(locale, options).formatToParts(date)` is
`DateWords.parts(_:_:)` (2026-12-31; its one caller is 06's
`Groups.dayRange`): the same words in their pieces, `[DatePart]`, each a
`kind` (`.day`, `.month`, `.literal`; any other field is `.other`) and its
`value`, so joined they are `string(_:_:)`. `DateFormatter` has no such
call, so the pieces are read from the localized pattern
(`DateWords.pieces`): a run of one unquoted ASCII letter is a field (`d` a
day, `M` or `L` a month), and the text between two fields is one literal,
out of its quotes (`'de'` is `de`, `''` one quote), as V8 gives one literal
part. The fields' values come from a second cached formatter whose pattern
is the fields alone with U+001F between them, split there. en-GB `20`,
` `, `November`; en-US `November`, ` `, `20`; es-ES `20`, ` de `,
`noviembre`; ja-JP `11`, `月`, `20`, `日`.

Every formatter gets the injected `locale` and the zone of the injected `cal:`
(formatters are not `Sendable`: the built `DateWords` caches one per (locale
identifier, zone, template) behind a `Mutex` and uses it inside the lock).
The locale is read from its identifier alone, `Locale(identifier:)`, as the
web's `navigator.language` is: a Darwin `Locale` can carry user preferences
(a 24-hour override) its identifier doesn't show. Any calendar keyword is
dropped (`webLocaleIdentifier`), so the words use the locale's own default
calendar, as a browser does: Gregorian for most, Buddhist years for th-TH
("ตุลาคม 2569"), Persian dates for fa-IR ("۱۴۰۵ مهر"); never the iOS Calendar
setting. `undefined` locale in JS = the device locale. Test vectors pin
`en-GB` / `en-US`; Linux ICU and Darwin ICU can differ in punctuation, so
date-word tests must assert with the same tolerance the JS benches use
(regexes such as `/^Wednesday,? 31 December 2025$/`).

The **English-only** helpers do not localize: `dates.dayName`
(`DAY_SHORT = ['Sun','Mon','Tue','Wed','Thu','Fri','Sat']`),
`dates.weekdayName` (`DAY_LONG`), `checkinFlow` `WEEKDAY_LETTERS =
['M','T','W','T','F','S','S']`, `checkinSetup.WEEKDAYS`.

#### 2.0.4 JS coercions the port meets

- `Number(x) || 0` on a record value: read `raw[k]` with `jsNumber` and map
  NaN to 0. In practice entry `value` is an Int or absent. A JSON `null`
  `value` reads `0` through `Number(null)`; through `e.value?.value || 0` also
  0. Swift: `EntryValue.raw["value"]` → `jsNumber` → NaN → 0.
- `x?.y || ''`, `String(x || '')`: empty string for null/undefined/0/false/''.
- `!!x`: `jsTruthy`.
- `a.localeCompare(b)` on day keys and ISO strings: byte order is identical
  for these ASCII strings; Swift `<` on `String` (unicode scalar order) is
  fine for them. For free text (names, opponents, labels) use
  `jsLocaleCompare`.
- `[...new Set(list)]`: order of first appearance, dedupe by `===` (strings by
  value, numbers by value).
- `Array#sort` comparator `(a, b) => a - b` on numbers: ascending; on Dates
  (`instants.sort((a, b) => a - b)`) by time value.

#### 2.0.5 Purity

All of these modules are pure (`scripts/check-checkin.mjs` replaces `Date`
and `Math.random` with traps and freezes every input). Swift ports take
`now` and the calendar as parameters, never mutate inputs (value types make
that free), and never call `Date()`, `Calendar.current`, `Locale.current` or a
random source inside the model. The one exception is `project.missingLinkCtx`,
which logs a warning once per caller name (Swift: an injected logger or
`os.Logger`-free `print` guarded by a lock-protected `Set<String>`; never a
crash).

---

### 2.1 `checkin.js`

#### 2.1.1 Constants (verbatim)

```js
export const SCHEDULE_KINDS = ['anytime', 'times', 'random', 'count']
export const OCCURRENCE_STATES = ['upcoming', 'due', 'waiting', 'open', 'in-progress', 'done', 'missed', 'paused']
export const CATCH_UP_UNTIL = '12:00'
export const STARTED_GRACE_MINUTES = 60
export const DEFAULT_RANDOM_WINDOW = { start: '10:00', end: '20:00' }
export const SECONDS_PER_CARD = 20
export const MAX_COUNT = 24
export const MAX_N = 99
export const CHECKIN_ID_RE = /^[a-z0-9][a-z0-9-]{0,31}$/
const RKEY_RE = /^([a-z0-9][a-z0-9-]{0,31})-(\d{4}-\d{2}-\d{2})-([1-9]\d?)$/
const DAY_RE = /^(\d{4})-(\d{2})-(\d{2})$/
const CLOCK_RE = /^([01]?\d|2[0-3]):([0-5]\d)$/
const RANK = { 'in-progress': 0, due: 1, waiting: 2, catchUp: 3, upcoming: 4, open: 5, none: 6 }
export const DEVICE_ONLY_KEYS = ['times', 'window', 'remind', 'reminders', 'later']
```

`\d` in these regexes is ASCII `[0-9]` (JS without the `u` flag); Swift
regexes must use `[0-9]`, not `\d` (which in Swift Regex matches any Unicode
digit).

#### 2.1.2 Days and clocks

- `ymd(day)`: string matching `DAY_RE`, and `new Date(y, mo, d, 12)` reads
  back the same y/mo/d (rejects `2026-02-30`, `2026-13-01`). Returns
  `[y, monthIndex, d]`. The constructor's MakeFullYear makes `0050-01-01`
  read back as 1950, so years 0000…0099 are not days (`'0099-12-31'` false,
  `'0100-01-01'` true): Swift reads back through `make`, never `makeRaw`.
- `dayKey(date)`: only a valid `Date` (a string returns null). Year printed
  with `String(getFullYear())` (no padding), month/day padded to 2.
- `toDay(x)`: a valid Date → its `dayKey`; a valid day string → itself; else
  null. Every exported day function accepts either.
- `parseDay(day)` = `new Date(y, mo, d)` (local midnight; DST rule 2.0.1).
- `addDays(day, n)`: `n` must be finite (`NaN`, `Infinity` → null);
  `Math.trunc(n)` (so `1.7` → 1, `-1.7` → -1); `dayKey(new Date(y, mo, d + n, 12))`.
- `isoWeekday(day)` = `((new Date(y, mo, d, 12).getDay() + 6) % 7) + 1`.
- `weekStart(day)` = `addDays(day, 1 - isoWeekday)`.
- `parseClock(s)`: non-string → null; `trim()`; exactly `'24:00'` → 1440;
  `CLOCK_RE` → `h * 60 + m`; `'7:5'` null, `'24:01'` null, `'12:60'` null,
  number `730` null.
- `atClock(day, clock)`: `clock` a number (used as is, `Math.trunc`) or a
  string (`parseClock`); null if not finite or `< 0`; `new Date(y, mo, d, 0, trunc(mins))`.
  So `1500` minutes is 01:00 the next day; a wall time in a DST gap lands
  after it.
- `hhmm(date)`: valid Date → `HH:MM` padded local; else null. (Note
  `dates.hhmm` is a different function returning `''`.)

#### 2.1.3 Schedules

`normalizeSchedule(schedule)`:

```
s = schedule is object ? schedule : {}
kind   = SCHEDULE_KINDS.includes(s.kind) ? s.kind : 'anytime'
count  = Number.isInteger(s.count) ? min(24, max(1, s.count)) : 1     // '3' (string) → 1, 2.5 → 1
period = s.period === 'week' ? 'week' : 'day'
days   = Array.isArray(s.days) ? [...new Set(s.days.filter(int 1..7))].sort(asc) : []
```

- `runsOn(checkin, day)`: false if not a day; true for kinds other than
  `times`/`random`; else `days.length === 0 || days.includes(isoWeekday)`.
- `isPaused(checkin, now, pausedUntil)`: `checkin.paused === true` → true.
  Else `until` = `pausedUntil` Date's time, or `Date.parse(string)`; true iff
  `now` is a valid Date and `until > now`. (Without `now` only `paused`
  counts.)
- `pauseSpans(list)`: each `{start, end?}` → `[msOf(start), end == null ? Infinity : msOf(end)]`,
  kept only when `start` is finite and `end > start` (a backwards or garbage
  stretch is dropped; `end` NaN fails `> start`). `msOf` accepts a Date or an
  ISO string (`Date.parse`).
- `overlaps(spans, a, b)`: `a != null && b != null && spans.some(([s, e]) => s < b && e > a)`.
- `deviceTimes(device)`: `device.times` array → `parseClock` each → keep
  non-null and `< 1440` (`'24:00'` dropped) → unique → ascending.
- `windowMinutes(window)`: `start = parseClock(window.start ?? window.from)`,
  `end = parseClock(window.end ?? window.to)`; if either null, equal, or
  `start >= 1440` → the default `[600, 1200]`; then `if (end <= start) end += 1440`
  (a window past midnight runs into the next day, `22:00..02:00` → `[1320, 1560]`).
  Note `'24:00'` parses as 1440: as an end it is accepted (`10:00..24:00` →
  `[600, 1440]`), as a start it falls back to the default.

#### 2.1.4 Seeded random moments (exact)

```js
export function seedFor(id, date) {
  const s = `${id}|${date}`
  let h = 0x811c9dc5
  for (let i = 0; i < s.length; i++) {
    h ^= s.charCodeAt(i)
    h = Math.imul(h, 0x01000193) >>> 0
  }
  return h >>> 0
}
export function lcg(seed) {
  let s = seed >>> 0
  return () => {
    s = (s * 1664525 + 1013904223) >>> 0
    return s / 0x100000000
  }
}
export function randomMinutes(id, date, count, window) {
  const n = Number.isInteger(count) ? Math.min(MAX_COUNT, Math.max(1, count)) : 1
  const [start, end] = windowMinutes(window)
  const rand = lcg(seedFor(id, date))
  rand() // warm up
  const width = (end - start) / n
  return Array.from({ length: n }, (_, i) => Math.floor(start + width * (i + 0.1 + 0.8 * rand())))
}
```

Swift, bit-exact:

```swift
public enum CheckinPRNG {                        // the only LCG (00 §5)
    public static func seed(id: String, date: String) -> UInt32 {
        var h: UInt32 = 0x811c9dc5
        for unit in "\(id)|\(date)".utf16 {      // charCodeAt = UTF-16 code unit
            h ^= UInt32(unit)
            h = h &* 0x01000193                  // Math.imul then >>> 0
        }
        return h
    }
    public struct LCG: Sendable {
        private var s: UInt64
        public init(seed: UInt32) { s = UInt64(seed) }
        public mutating func next() -> Double {
            s = (s &* 1_664_525 &+ 1_013_904_223) & 0xFFFF_FFFF   // < 2^53 in JS too, so exact
            return Double(s) / 4_294_967_296.0
        }
    }
}
// CheckinModel
public static func randomMinutes(id: String, date: String, count: Int?, window: CheckinWindow?) -> [Int] {
    let n = count.map { min(24, max(1, $0)) } ?? 1            // JS: Number.isInteger(count) else 1
    let (start, end) = windowMinutes(window)
    var rand = CheckinPRNG.LCG(seed: CheckinPRNG.seed(id: id, date: date))
    _ = rand.next()                                           // warm up
    let width = Double(end - start) / Double(n)
    return (0..<n).map { i in
        Int((Double(start) + width * (Double(i) + 0.1 + 0.8 * rand.next())).rounded(.down))
    }
}
```

The floating expression must keep the JS evaluation order:
`start + width * ((i + 0.1) + (0.8 * r))`. The moments are minutes after the
day's midnight (≥1440 for a window past midnight) and are already ascending
(stratified: one per `width` slice, inside the middle 80% of it).

#### 2.1.5 Occurrence rkeys and records

- `occurrenceRkey(id, date, n)`: valid id, `isDay(date)`, `n` integer 1..99;
  else null. Longest rkey: 32 + 1 + 10 + 1 + 2 = 46 characters.
  Swift: this and `isValidCheckinId` are the free functions in 01's
  `Util/RecordKeys.swift` (built at K1.3), `occurrenceRkey(checkinId:
  String?, date: String?, n: Int?) -> String?` and `isValidCheckinId(_:)`,
  not `CheckinModel` statics. `n` is an `Int?`, so the JS rows with a
  non-integer `n` (`1.5`, `'1'`) can't be expressed; `date` must be a real
  calendar day of a year 100 or later (`2026-02-30` and `0050-01-01` give
  nil, as `isDay` does). 02's `startOccurrence` builds its key inline.
- `parseOccurrenceRkey(rkey)`: `RKEY_RE` (right-anchored: the id may contain
  `-` and digits that look like a date; `n` has no leading zero; `100` fails)
  plus `isDay(date)`. `'a-2026-10-18-2026-10-18-1'` → `{ id: 'a-2026-10-18', date: '2026-10-18', n: 1 }`;
  `'abc--2026-10-18-3'` → `{ id: 'abc-', ... }` (an id may end in `-`, though
  `isValidCheckinId` also allows that).
- `readOccurrence(record)`: non-object → null. `v = record.value` if object
  else `record` (a bare value). If `v.checkin`/`v.date`/`v.n` are not all
  valid, fall back to `parseOccurrenceRkey(record.rkey)` then to the last
  `/` segment of `record.uri`; if neither parses → null. Returns
  `{ checkin, date, n, rkey: occurrenceRkey(checkin, date, n), answered, skipped, entries, startedAt, finishedAt, finished, record }`
  where the three lists are `uriList` (array → unique non-empty strings, else
  `[]`), `startedAt`/`finishedAt` are the string when `Date.parse` is finite
  else null, `finished = isTime(v.finishedAt)`, and `record` is the input
  object itself (bare value included).
- `mightBelong(r, id)`: `v.checkin === id`, or the rkey (else the URI's last
  segment) starts with `` `${id}-` ``. A cheap pre-filter: `occurrencesOf`
  then reads and keeps `o.checkin === id`. Note `'evening'` pre-matches
  `'evening-x-...'` records; the full read discards them.
- `occurrencesOf(records, id)`: non-array or invalid id → `[]`; sorted by
  `date` (string), then `n` ascending.
- `nextOccurrenceN(records, checkinId, date)`: `toDay(date)` (a Date is its
  local day); highest `n` among that day's occurrences (0 when none) + 1;
  null when that exceeds 99. `records` null → 1.

#### 2.1.6 Planned slots (`occurrencesFor`)

Slot shape: `{ checkin, kind, slot, date, n, rkey, at, period, periodStart }`
with `rkey = n ? occurrenceRkey(id, date, n) : null`.

```
id invalid or day invalid → []
s = normalizeSchedule(checkin.schedule); range = 1..s.count
anytime → []
count, period week → range.map(k → { slot: k, date: null, n: null, at: null, period: 'week', periodStart: weekStart(date) })
count, period day  → range.map(k → { slot: k, date, n: k, at: null, period: 'day', periodStart: date })
!runsOn(checkin, date) → []
times  → ats = deviceTimes(device).slice(0, s.count).map(atClock(date, m)).sort(by instant)
         range.map(k → { slot: k, date, n: k, at: ats[k-1] || null, period: 'day', periodStart: date })
random → randomMinutes(id, date, s.count, device?.window).map(atClock(date, m)).sort(by instant)
         .map((at, i) → { slot: i+1, date, n: i+1, at, period: 'day', periodStart: date })
```

The instants are re-sorted because a time in a DST gap moves forward an hour
and can pass the next one. `kind` on a slot is the normalized kind (an unknown
kind is `anytime` and plans nothing).

#### 2.1.7 When a day closes (`closeOf`, private)

```
next = addDays(date, 1); endOfDay = parseDay(next)
times  → close = atClock(next, 720)                         // CATCH_UP_UNTIL 12:00
         first = occurrencesFor(checkin, device, next).find(o => o.at)
         if first: close = min(close, first.at)
         return max(close, endOfDay)                        // never before midnight
random → return max(endOfDay, atClock(date, windowMinutes(device?.window)[1]))
count/week → return parseDay(addDays(weekStart(date), 7))   // next Monday 00:00
else (count/day, anytime) → endOfDay
```

`min`/`max` on Dates compare time values; ties return the first argument
(`maxDate(a, b) = a >= b ? a : b`, `minDate(a, b) = a <= b ? a : b`).

#### 2.1.8 State of an occurrence (`stateOf`, private)

```
if o.finished                              → 'done'
if o.record                                → t < closesAt ? 'in-progress' : 'missed'
if paused                                  → 'paused'
if o.opensAt && t < opensAt                → 'upcoming'
if t >= closesAt                           → overlaps(spans, opensAt, closesAt) ? 'paused' : 'missed'
if !o.at                                   → 'open'
return o.kind === 'random' ? 'waiting' : 'due'
```

`overlaps` needs both bounds non-null: an extra (no `opensAt`) closed slot is
`missed` even inside a pause (it has a record anyway, so the record branch
decides first).

#### 2.1.9 `occurrenceStates(checkin, device, records, day, now, opts)`

`opts = { pausedUntil, pauses }`. Returns `[]` unless the id is valid, the day
is valid and `now` is a valid Date.

```
s, paused = isPaused(checkin, now, opts.pausedUntil)
spans = [...pauseSpans(checkin.pauses), ...pauseSpans(opts.pauses)]
plan = occurrencesFor(...), mine = occurrencesOf(records, id), close = closeOf(checkin, device, date)

fromRecord(o) = o ? { n: o.n, rkey: o.rkey, record: o.record, finished: o.finished, occurrence: o }
                  : { record: null, finished: false, occurrence: null }       // n/rkey NOT overridden

COUNT or ANYTIME:
  weekly = kind count && period week; days = weekly ? weekDays(date) : [date]
  inPeriod = mine.filter(o => days.includes(o.date))                  // already date,n sorted
  opensAt = parseDay(days[0])
  nextN = nextOccurrenceN(records, id, date)                          // over ALL records of that day
  plan.forEach((slot, i) =>
    o = inPeriod[i]
    item = { ...slot, ...fromRecord(o), opensAt, closesAt: close, extra: false }
    if o: item.date = o.date
    else if !weekly:
      item.n = nextN; item.rkey = nextN ? occurrenceRkey(id, date, nextN) : null
      nextN = nextN && nextN < 99 ? nextN + 1 : null
    push)
  for o of inPeriod.slice(plan.length):                              // extras (anytime: all of them)
    push { ...slotOf(id, kind, { slot: out.length + 1, date: o.date, n: o.n, at: null,
                                 period: weekly ? 'week' : 'day', periodStart: days[0] }),
           ...fromRecord(o), opensAt: null,
           closesAt: weekly ? close : closeOf(checkin, device, o.date), extra: true }

TIMES or RANDOM:
  dayRecs = mine.filter(o => o.date === date)
  startedClose(o, natural):
    if kind !== 'times' || natural is close (the same value, see note) → close
    began = Date.parse(o.startedAt)
    finite → min(close, max(natural, began + 60 min)) else natural
  plan.forEach((slot, i) =>
    o = dayRecs.find(r => r.n === slot.n)
    nextTimed = plan.slice(i + 1).find(p => p.at)
    natural = slot.at && nextTimed ? nextTimed.at : close
    push { ...slot, ...fromRecord(o), opensAt: slot.at || parseDay(date),
           closesAt: o && !o.finished ? startedClose(o, natural) : natural, extra: false })
  for o of dayRecs not matching any plan n:
    push { ...slotOf(id, kind, { slot: o.n, date, n: o.n, at: null, period: 'day', periodStart: date }),
           ...fromRecord(o), opensAt: null, closesAt: close, extra: true }

nextDay = startOfNext(date) = parseDay(addDays(date, 1))
for each o: o.state = stateOf(o, t, paused, spans)
            o.catchUp = kind === 'times' && (state due or in-progress) && t >= nextDay
```

Notes:

- `natural === close` in JS is **object identity**: true exactly when
  `natural` was assigned `close` (the slot has no `at`, or no later timed slot).
  Swift: carry a `naturalIsClose: Bool` instead of comparing Dates.
- A finished record (`done`) keeps `closesAt = natural`.
- An unscheduled slot filled by a record takes the record's `n`, `rkey` and
  `date` (a weekly count slot shows the day it happened).
- `opensAt` for a weekly count is Monday 00:00 for every slot; so a later week
  reads `upcoming`, the current week `open`, a past week `missed` (if unfilled).
- The slot's `kind` field is the normalized schedule kind.

#### 2.1.10 `catchUpFor(checkin, device, records, now, opts)`

`times` only (else null; null for an invalid `now`).

```
date = addDays(dayKey(now), -1)
occ  = occurrenceStates(checkin, device, records, date, now, opts)
open = occ.filter(o => o.catchUp)
          .sort((a, b) => (a.state === 'in-progress' ? 0 : 1) - (b.state === 'in-progress' ? 0 : 1) || b.slot - a.slot)
if open.length → { occurrence: open[0], date, until: open[0].closesAt, reason: 'unfinished', later: [] }
put = toUris(opts.later)                     // Set or array → unique non-empty strings, in order
until = closeOf(checkin, device, date)
done = occ.filter(o => o.state === 'done')
if put.length && done.length && t < until → { occurrence: done[done.length - 1], date, until, reason: 'later', later: put }
null
```

A paused check-in has no catch-up for a slot it never started (its planned
slots read `paused`, which is neither `due` nor `in-progress`). An occurrence
that was already **started** keeps its catch-up while paused: the record
branch of `stateOf` runs before the pause check, so yesterday's started,
unfinished `times` occurrence is `in-progress` with `catchUp: true` until the
close, and `catchUpFor` returns it with reason `unfinished` (and `startTarget`
resumes it). Verified: `{...evening, paused: true}` with yesterday n1 started
20:31 unfinished, at `MON_AM` → `{ reason: 'unfinished', occurrence.state: 'in-progress' }`.

#### 2.1.11 `nextOccurrence(checkin, device, records, now, opts)`

```
today = dayKey(now); invalid → null; invalid id → null
since  = weekStart(addDays(today, -1))
recent = occurrencesOf(records, id).filter(o => o.date >= since).map(o => o.record)
cands = []
cu = catchUpFor(checkin, device, recent, now, opts)
if cu?.reason === 'unfinished' → cands.push({ ...cu.occurrence, rank: 3 })
if kind === 'random':
   for o of occurrenceStates(..., recent, addDays(today, -1), now, opts)
      if o.state is 'waiting' or 'in-progress' → cands.push({ ...o, rank: RANK[o.state] })
for o of occurrenceStates(..., recent, today, now, opts)
   if RANK[o.state] != null → cands.push({ ...o, rank: RANK[o.state] })   // in-progress 0, due 1, waiting 2, upcoming 4, open 5
if cands.length → sort by rank, then timeKey, then slot; return first
if isPaused(checkin, now, opts.pausedUntil) → null
for i in 1...14: up = occurrenceStates(..., recent, addDays(today, i), now, opts).find(o => o.state === 'upcoming')
                 if up → return { ...up, rank: 4 }
null
timeKey(o) = ms(o.at) ?? ms(o.opensAt) ?? ms(o.closesAt) ?? Infinity
```

`done`, `missed`, `paused` never become candidates. A weekly count met this
week has no candidates today and finds next Monday's `upcoming` slot. The
returned object is the slot state plus `rank` (`0..5`).

#### 2.1.12 `rankCheckins`, `soonestCheckin`

- `checkinsOf(x)`: an array → `{ list: x }`; else `v = x.value ?? x`; `list =
  v.checkins` if array else `[]`; `pausedUntil = v.pausedUntil`, `pauses = v.pauses`.
- options: `pausedUntil: opts.pausedUntil ?? pausedUntil`, `pauses: opts.pauses ?? pauses`.
- `devices`: a function `(id) → settings` or an object keyed by id; missing →
  null.
- Drop entries whose id is invalid; map to `{ checkin, next, rank: next ? next.rank : 6, i }`;
  sort by `rank`, then `timeKey(next)` (null next → Infinity), then the list
  index; return `{ checkin, next, rank }`.
- `soonestCheckin` = the first row with a `next`, else null.

Sorting gotcha (fact 11): with both time keys `Infinity`, `Infinity - Infinity`
is NaN (falsy) and the comparator falls through to the index. Swift: compare
`Double` time keys with `if a != b { return a < b }` (two infinities are
equal), then the index.

#### 2.1.13 `startTarget(checkin, device, records, now, opts)`

```
today invalid / id invalid → null
next = nextOccurrence(...)
if next?.record → { date: next.date, n: next.n, rkey: next.rkey, record: next.record, resume: true }
if next && (next.state !== 'upcoming' || next.date === today) && next.date && next.n
   → { date: next.date, n: next.n, rkey: next.rkey, record: null, resume: false }
if isPaused → null
if kind not anytime/count → null
n = nextOccurrenceN(records, id, today)
n ? { date: today, n, rkey: occurrenceRkey(id, today, n), record: null, resume: false } : null
```

`record` is the stored record object (`readOccurrence(...).record`).

#### 2.1.14 `slotProgress`

`occ = occurrenceStates(...)`; `total` = non-extra count; `done` =
`state === 'done'` (extras included); `met = total > 0 && done >= total`;
counts per state (`inProgress` for `'in-progress'`). `period` = `'week'` for a
weekly count else `'day'`; `periodStart` = `weekStart(date)` or `date` (null
if the day is invalid).

#### 2.1.15 The queue (`classify`, `queueFor`, `progressFor`)

`classify(checkin, occurrenceRecord, trackers, entriesByTracker, day)`:

```
occ = readOccurrence(occurrenceRecord)                     // may be null
date = occ?.date ?? toDay(day)
byUri: a Map as is; an array or object's values → Map(uri → tracker) for trackers with a string uri
answered, skipped = sets from occ
for uri of toUris(checkin.trackers):                       // unique non-empty strings, in order
  skip isSpaceUri(uri)
  t = byUri.get(uri); skip !t, t.value.archivedAt (truthy), hasConnection(t)
  logged = !!date && usesDayRkey(t) && entriesOf(uri).some(e => (e?.value?.date ?? e?.date) === date)
  status = answered.has(uri) ? 'answered'
         : skipped.has(uri)  ? (logged ? 'logged' : 'skipped')
         : (logged && !asksAgainAfterLogging(t)) ? 'logged' : 'ask'
```

`queueOf(items, laterSet)`: `put = toUris(laterSet)`; `ask` = items with
status `'ask'`; result = asks not in `put` (in check-in order, `later:false`),
then `put` order mapped to asks (`later:true`), skipping put URIs that are not
asks.

`progressFor`: `answered`, `skipped`, `logged` counts; `done = a + s + l`;
`toGo = queue.length`; `total = done + toGo`; `later` = queue items with
`later`; `position = toGo ? done + 1 : total`; `seconds = toGo * 20`. With
everything null → all zeros.

A number tracker said no to and then logged on its own page that day reads
`logged` (the skip wrote nothing, so the entry came from outside); a list
keeps its `skipped` (it is not a day-rkey substrate). Answers for trackers no
longer in the check-in are not counted (only the check-in's URIs are walked).

#### 2.1.16 `streak(checkin, occurrenceRecords, today, opts)`

`today` is a day key or a Date. A Date is also `now`; else `opts.now`. Result
`{ length, unit: 'day' | 'week', longest, thisPeriodMet, rested }`; empty
`{0, unit, 0, false, 0}` for an invalid id/day or no kept periods.

```
s = schedule; weekly = count/week; unit = weekly ? 'week' : 'day'
now = Date(today) or Date(opts.now) or null; todayKey = toDay(today)
kept = Map period → count of FINISHED occurrences with date <= todayKey
       (period = weekly ? weekStart(o.date) : o.date)
need = kind === 'count' ? s.count : 1
restAllowed = !weekly && kind !== 'anytime'
step = weekly ? 7 : 1
current = weekly ? weekStart(todayKey) : todayKey
pending = {current}
if (kind times or random) && now:
   y = addDays(todayKey, -1)
   if now < closeOf(checkin, opts.device, y) → pending.add(y)       // catch-up or late window still open
earliest = min key of kept (string sort)
startOf(k) = ms(parseDay(k)); endOf(k) = ms(parseDay(addDays(k, step)))
periodOf(t) = weekly ? weekStart(dayKey(Date(t))) : dayKey(Date(t))
unpaused(k) = kept[k] >= need ? 'met' : pending.has(k) ? 'pending' : (!weekly && !runsOn(checkin, k)) ? 'off' : 'miss'

own = pauseSpans(checkin.pauses); account = pauseSpans(opts.pauses); spans = own + account
nowRef = (now || parseDay(todayKey)).getTime()
inferred(end):
   k = isFinite(end) ? periodOf(end - 1) : current
   if k > current: k = current
   for (k = k - step; k && k >= earliest; k -= step) if unpaused(k) === 'met' break
   return [endOf(k), end]
if checkin.paused === true && !own.some(e === Infinity) → spans.push(inferred(Infinity))
until = msOf(opts.pausedUntil)
if isFinite(until) && !account.some(a < until && e >= until) → spans.push(inferred(until > nowRef ? Infinity : until))

judge(k) = (j = unpaused(k)) === 'miss' && overlaps(spans, startOf(k), endOf(k)) ? 'off' : j

walk(from):
   length = 0, rested = 0, restsSinceKept = 0, used = Set()
   for (k = from; k && k >= earliest; k -= step):
      j = judge(k)
      if j === 'met': length++; rested += restsSinceKept; restsSinceKept = 0
      else if j === 'miss':
         w = weekStart(k)
         if !restAllowed || used.has(w) break
         used.add(w); restsSinceKept++
      // 'pending' and 'off' are neutral: continue
   return { length, rested }

cur = walk(current)
longest = cur.length
for k of kept.keys(): if judge(k) === 'met' && judge(k + step) !== 'met' → longest = max(longest, walk(k).length)
return { length: cur.length, unit, longest, thisPeriodMet: judge(current) === 'met', rested: cur.rested }
```

Rules that follow (all asserted, section 5.3): one rest day per Monday-start
week for `times`/`random`/`count per day`, none for `anytime` or a weekly
count; a rest day does not add to the length; a weekday the schedule skips is
`off` (neutral); a finished occurrence counts on its own `date` (a catch-up
finished Monday morning counts for Sunday); an unfinished one never counts;
future-dated records are ignored; paused periods are neutral during and after
the pause, and an unrecorded pause (a `paused` flag with no open stretch, or a
`pausedUntil` no account stretch reaches) is inferred to start right after the
last period kept before it ended.

`addDays(k, -step)` with step 7 steps back whole weeks (the keys are Mondays).
`k >= earliest` compares day strings. `rested` counts only the misses that
were followed (walking back) by a kept period.

Swift takes `kept` from `finishedDays(in:of:)`: which check-in, which day and
whether it was finished, of the records `occurrences(in:of:)` would read and no
others. A streak goes over every occurrence there has been each time Home's day
is worked out (each log, each minute), and reading what was answered in them was
most of it.

---

### 2.2 `checkinFlow.js`

#### 2.2.1 Card kinds

```
number: rating → 'rating', toggle → 'yesno', counter → 'count', anything else (value, timer, null) → 'amount'
time → 'time'
list: inputMethod 'choice' AND vocabularyOf(tracker).length > 0 → 'choice', else 'note'
dataset → 'workout'; game → 'game'; project → 'project'; unknown substrate → 'amount'
```

`vocabularyOf`/`categoriesOf`: `String(w ?? '').trim()`, drop empty, unique
(first appearance). `ratingOptions`: `min = finite(Number(r.min)) ? trunc : 1`,
`max = finite ? trunc : 5`, `if (max <= min) max = min + 4`; values `min..max`
but at most 10 options; `label = String(labels[v - min] || v)` (an empty label
falls back to the number). `ratingWord(t, value)`: option with `value ===
Math.round(Number(value))` → its label, else `formatNum(Number(value))`.
`isLiftForm` (renamed from `isWorkout` at web P8.5, so the name never
collides with 09 `workout.isWorkout`): false for a workout (09
`workout.isWorkout`: `entryMode: 'workout'`); else any field key lowercased
equals `sets` or `reps`. Every form, a workout included, is still the
`'workout'` card kind.

#### 2.2.2 Words

```
nameOf(t) = String(t.value.name || '').trim() || 'This tracker'
lower(s)  = /^[A-Z][a-z]/.test(s) ? s[0].toLowerCase() + s.slice(1) : s     // keeps "BJJ", "Garmin"? (Garmin → garmin; BJJ kept)
cap(s)    = s ? s[0].toUpperCase() + s.slice(1) : s
when(day) = !day || day === 'today' ? 'today' : /^[a-z]/.test(day) ? day : `on ${day}`   // 'yesterday' / 'on Thursday'
```

(`lower('Garmin')` is `'garmin'`: the comment overstates it; only a second
capital letter keeps the word.)

`questionFor(tracker, kind = cardKindFor(tracker), { day })`:

- an own `prompt` (trimmed, non-empty): returned as is for today; else every
  `/\btoday\b/gi` match is replaced by `when` (or `cap(when)` if the match
  starts with `T`): `'Today, how did it go?'` + Thursday → `'On Thursday, how did it go?'`.
- else, a `'workout'` card of a workout (09 `workout.isWorkout`): the sport's
  `question` (09 `workout.sportOf(tracker).question`, "Did you run today?")
  with its first lowercase `today` (`/\btoday\b/`, not global, not
  case-insensitive) replaced by `when`: "Did you run yesterday?", "Did you
  swim on Thursday?"; an unknown sport or none reads 09's
  `WORKOUT_FALLBACK` ("Did you work out today?"). Swift resolves the sport
  once, `Workout.sportEntry(of: t)` (09's `sportOf ?? Workout.fallback`,
  C-183), and reads its `question`, `noun` and `label` here, in
  `noLabelFor`, `footHintFor`, `sessionRows` and `answerReading` (which
  hands it to 09's `countWords`); never a sport id string.
- else by kind: rating `How was ${lower(name)} ${when}?`; amount/count `How
  many ${unit} ${when}?` when a unit exists else `${name} ${when}?`, where
  `unit` is 07 `figures.figureUnit(tracker)` for a measured tracker (07
  `figures.isMeasured`: the reader's unit, the owner's pin for the owner
  only: "How many mi today?") and the trimmed `value.unit` otherwise;
  time `How long for ${lower(name)} ${when}?`; note/choice `Anything for
  ${lower(name)} ${when}?`; project `Any progress on ${lower(name)}?`; others
  `${name} ${when}?`.

`noLabelFor(tracker, kind, { day })` (here `name` is `lower(nameOf(tracker))`
for every kind): amount/time `No ${name} ${when}`;
workout: a workout → `No ${sportOf(tracker).noun} ${when}` ("No run today",
"No swim on Thursday", "No ride yesterday"); else `No training ${when}` if
`isLiftForm` else `No ${name} ${when}` (a dataset `Yoga` with no sets/reps
field → `No yoga today`); game
`No game ${when}`; note/choice/project `Nothing ${when}`; rating/yesno/count →
null.

`takesNote(kind)` = not `note`/`project`/`game`.

`hintFor(kind, { layout = 'phone', dayLabel })`:

| kind | phone | desktop |
|---|---|---|
| rating | `Tap an answer to log it and move on.` | `Pick one to log it and move on.` |
| yesno | `Tap to log it.` | `Pick one to log it.` |
| choice | `Tap one to log it.` | `Pick one to log it.` |
| other | null | null |

With `dayLabel`: `` `${hint} It’s logged for ${dayLabel}.` `` or, with no hint,
`` `It’s logged for ${dayLabel}.` `` (U+2019 apostrophe).

`keysLine({ rating = 0, note = true, reviewing = false, later = true })`:
parts `1 to ${min(rating, 9)} answers` (rating > 0), `← goes back`, `N adds a
note` (note), `L goes to the next` / `L saves it for later` (later), `Esc
leaves`; `` `Keys: ${parts.join(', ')}. You can turn keys off in Settings.` ``

`footHintFor(kind, tracker, { rows = 0 })`: amount → `Drag the number, or tap
it to type`; workout with rows > 1 → a workout's `` `Each ${sportOf(tracker).noun} is saved on its own` ``
("Each run is saved on its own"), else `Each lift is saved as its own row` (if
`isLiftForm`) else `Each row is saved on its own`; else null.

`dayWord(day, today, locale)`: both must be days else `''`; equal →
`'today'`; `addDays(today, -1)` → `'yesterday'`; `day < today && day >=
addDays(today, -6)` → localized long weekday; else localized `day numeric,
month long` (future days included). `sameAsTitle`: no word → `Same as last
time?`; today → `Same as earlier today?`; else `` `Same as ${w}?` ``.
`queueTitle(day, today, now)`: both days and different → `Last night` if
yesterday else `Then`; else by `now.getHours()` (20 when `now` is not a Date):
`< 12` This morning, `< 17` This afternoon, else Tonight.

`numberWord(n)`: `k = trunc(Number(n) || 0)`; 0..10 → `['no','one','two',
'three','four','five','six','seven','eight','nine','ten'][k]`, else
`String(k)`. `summaryLine({ answered, skipped, later, open }, { layout })`:
parts `${w} answered`, `${w} said no to`, `${w} for later`, `${w} still to
ask` (non-zero only); none → `Nothing answered yet.`; else `` `${cap(parts.join(', '))}. ${desktop ? 'Choose' : 'Tap'} any to change it.` ``

`challengePeriodWords(start, end, locale)`: `String(x || '').slice(0, 7)`
both; not `^\d{4}-\d{2}$` or different → `so far`; else `` `in ${month long of `${a}-01`}` ``.
`raceRank(ranked)`: fewer than 2 rows → null; the row with `you` truthy; its
`rank` an integer > 0 else null. `raceTitle(name, rank)`: words = trimmed
name or `A challenge`; rank integer > 0 → `` `Now ${ordinal(rank)} in ${words}` `` else words.
`ordinal(n)`: `t = n % 100`, `last = n % 10`; `11..13` → th; 1 st; 2 nd; 3 rd;
else th.

`laterWords(checkin)`: times → `Later, open till noon` (`CATCH_UP_UNTIL ===
'12:00'`); count/week → `Later, open this week`; else `Later, open today`.

`privacySentence(trackers)`: falsy items dropped; empty → null. When any
tracker has a column visibility of its own (08
`fieldPrivacy.hasFieldVisibility`, P8.3), the column sentence below answers
instead. Otherwise `off` = visibility `!== 'public'` (absent counts as off):

```
none off  → { kind: 'public', text: n === 1 ? `${name} is public.` : 'Your answers are public.' }
all off   → { kind: 'off-profile', text: n === 1 ? `${name} is off your profile.` : 'Your answers are off your profile.' }
mixed, >3 → { kind: 'public', text: `${cap(numberWord(k))} of these are off your profile. The rest is public.` }
mixed     → { kind: 'public', text: `${listWords(names)} ${k === 1 ? 'is' : 'are'} off your profile. The rest is public.` }
listWords: 1 → the name; else `a, b and c`
```

The column sentence (private `columnPrivacySentence(list)`), in tracker order
then column order:

```
for t of list:
  vis = trackerVisibility(t)                       // 08: 'public' | 'unlisted' | 'private' (a space tracker is private)
  vis === 'public' ? publicTrackers++ : off.push(nameOf(t))
  if vis === 'private' || !hasFieldVisibility(t): continue
  for f of t.value.fields:
    col = `${nameOf(t)}’s ${trim(f.label || f.key) || 'column'}`      // U+2019
    v = fieldVisibility(t, f)                      // 08: never less private than the tracker
    v === 'private' → kept.push(col)
    v === 'unlisted' && vis === 'public' → off.push(col)
be(n)          = n === 1 ? 'is' : 'are'
named(xs, many) = xs.length <= 3 ? listWords(xs) : `${numberWord(xs.length)} ${many}`
allOff  = publicTrackers === 0
offPart = allOff ? (list.length === 1 ? `${nameOf(list[0])} is off your profile` : 'your answers are off your profile')
        : off.length ? `${named(off, 'of these')} ${be(off.length)} off your profile` : ''
keptPart = kept.length ? `${named(kept, 'columns')} ${be(kept.length)} kept in your private space` : ''
neither → { kind: 'public', text: n === 1 ? `${name} is public.` : 'Your answers are public.' }
head = cap([offPart, keptPart].filter(Boolean).join(', and '))
text = `${head}.` + (allOff ? '' : ' The rest is public.') + (kept.length ? ` ${SPACE_COPY.notEncrypted}` : '')
kind = allOff ? 'off-profile' : 'public'
```

An unlisted tracker is named once (its own unlisted columns add nothing; its
private ones are still kept). Swift reads `SpaceCopy.notEncrypted` (01), the
one sentence every surface offering a space shows; the sentence never calls
the space encrypted.

`streakWords(checkin, result)`: `n = Number(result.length) || 0`; `< 1` →
null. Week unit: `times = count 1 'once' | 2 'twice' | 'N times'`;
`{ value: `${n} week(s)`, rule: `Weeks you checked in ${times}.` }`. Day unit:
anytime → rule `Days you checked in.`; count with count > 1 → `Days you
checked in twice|N times. One rest day a week is fine.`; else `Days you checked
in. One rest day a week is fine.` (`1 day`, `24 days`).

#### 2.2.3 Entries and clocks

- `dayEntry(entries, date)`: first with `value.date === date`.
- `occurrenceEntries(occurrence, tracker, entries)`: `occ = readOccurrence`;
  none or no tracker → `[]`; day-rkey tracker → `[dayEntry(occ.date)]` or `[]`;
  else entries whose `rkey` is in `occ.entries.map(lastSegment)`; if that is
  empty and the tracker is `time` and the occurrence answered it →
  `[clockSessionFor(occ, entries)]` or `[]`.
- `clockSessionFor(occurrence, entries)`: `occ = readOccurrence(x) || x`;
  `from = Date.parse(occ.startedAt || '')`; no date or not finite → null;
  candidates: entries with an rkey not already listed, same `date`, a finite
  `startedAt` with `at >= from - 60000`; return the earliest by `startedAt`.
- `clockOnCard(running, uri, date)`: running exists, `running.trackerUri ===
  uri`, `isDay(date)`, `startedAt` parses, and its local day equals `date`.
- `gameSessionOn(entries, date, { exclude })`: entries with an rkey, that
  date, not excluded; the **last** in array order.
- `importedRowsOn(entries, date, { exclude = [] })` (P8.6, D-19): entries
  with an rkey, `value.auto === true`, `value.backfill !== true`,
  `value.date === date`, rkey not in `exclude`; stable-sorted by
  `String(value.startedAt || '').localeCompare(...)` (ISO strings: plain
  ordinal compare is the same). The caller (11's check-in flow,
  `hooks/useCheckinFlow.js`) passes the rkeys other occurrences already list,
  so one import answers one check-in; a row logged by hand is left to the
  card.
- `claimedOn(records, checkinId, date, { except })`: for every readable
  occurrence of that check-in and date whose `r.rkey !== except`, the last URI
  segment of each listed entry.
- `sessionTimesFor(date, seconds, { now, startedAt })`: `secs =
  max(0, round(Number(seconds) || 0))`; null when `secs` is 0, the day is
  invalid or `now` is not a Date. `anchor` = `now` if `date` is today; else
  `startedAt` when it falls on `date`; else `atClock(date, '21:00')`;
  `start = max(dayStart, anchor - secs*1000)`; `{ startedAt: start, endedAt: start + secs*1000 }`.
- `realValue(tracker, entry)`: `Number(entry.value.value)` finite →
  `fromStored(v, scale || 0)`; else null (null entry → null).

#### 2.2.4 Amounts and counts

- `stepFor(tracker)`: a measured tracker → 07 `figures.figureStep(tracker)`
  (the display unit's step: `0.1` for km, mi, kg, lb); else `scale =
  clamp(scale, 0, 6)`; `Number((1 / 10 ** scale).toFixed(scale))` (`1`,
  `0.1`, ..., `0.000001`).
- `weeklySumGoal(tracker)`: reach, aggregation `sum`, `targetValue != null`,
  and (`period === 'week'` or, with no period, cadence `weekly`) →
  `{ target: fromStored(Number(targetValue) || 0, scale) }`.
- `dailyTarget(tracker)`: reach with a target, not a weekly sum (`period
  week` or cadence weekly), a sum only when it is per day (`period day` or
  cadence daily; P9.2: a total in all, or over a month or a year, is no
  day's target, it builds over time, D-30), not mean → `fromStored(target,
  scale)`. (A `latest` reach with cadence daily is a daily target: Water 8;
  a reach with no aggregation reads as one too.)
- `weekSum(tracker, entries, date, { excludeDate })`: sum of
  `fromStored(value, scale)` for entries with `weekStart(date) <= d <= date`,
  `d !== excludeDate`, finite value. 0 when the date is invalid. Floating
  sum in array order.
- `round(n, scale)` = `Number(Number(n).toFixed(clamp(scale, 0, 6)))`.
- `amountPicks(tracker, entries, date)`:
  ```
  presets = tracker.value.presets (array) filtered p && p.op !== 'add' && finite(Number(p.value))
            .map(p => { value: round(fromStored(p.value, scale), scale),
                        label: String(p.label || withUnit(fmtReal(fromStored(p.value, scale), scale), unit)) })
  picks = presets with value > 0, first of each value
  goal = weeklySumGoal; if goal:
     left = round(goal.target - weekSum(..., { excludeDate: date }), scale)
     if left > 0: sub = `reaches ${fmtShort(goal.target, scale)}`
        same = picks.find(value === left) → same.sub = sub  else push { value: left, label: withUnit(fmtReal(left, scale), unit), sub }
  sort by value; ≤3 → return
  reach = index of the first pick with sub; none → first 3
  start = max(0, min(len - 3, reach - 1)); return picks.slice(start, start + 3)
  ```
  `withUnit(s, unit) = unit ? `${s} ${unit}` : s` (unit trimmed).
- `countPicks(tracker)`: presets as above (label `String(p.label ||
  fmtReal(...))`, no unit, positive filter not applied); `target =
  dailyTarget`; if `> 0`: mark/push `{ value: target, label: fmtShort(target,
  scale), sub: 'your goal' }`; if that leaves exactly one pick: `step =
  Number(tracker.value.entry.step) > 0 ? that : 1`; `gap = max(step,
  Math.round(target / 4 / step) * step)`; push `target - gap` when > 0 and
  `target + gap`. Sorted, first 3. (Water 8 → 6, 8 "your goal", 10; 20 → 15,
  20, 25.)
- `amountStart(tracker, entries, date)`: a measured tracker →
  `amountSeed(...)?.display ?? 0`. Else today's real value; else the pick
  with a `sub`; else the last entry before `date` (array order) when its value
  is > 0 (rounded to scale); else the first pick; else 0.

**A measured amount (P8.1, D-24, D-25).** Every sum, target and comparison
stays on record numbers (07's base unit at the tracker's scale); only the
picks and the start are display numbers, at `d = figureDecimals(tracker)`
places, each carrying the stored integer it came from (`stored`), so a
figure logged as shown writes exactly that integer and the reaching pick
meets the goal exactly. `amountPicks` on a measured tracker:

```
shown(stored) = round(storedToDisplayNumber(tracker, stored), d)            // 07
presets = presets filtered p && p.op !== 'add' && finite(Number(p.value))
          .map(p => { value: shown(p.value),
                      label: String(pickName(tracker, p) || measuredFigureStored(tracker, p.value, { trim: true })),
                      stored: Number(p.value) })
picks = presets with value > 0, skipping one whose stored OR value is already in picks
goal = weeklySumGoal; if goal:
   sumRecord  = weekSum(..., { excludeDate: date })                      // record numbers
   leftRecord = round(goal.target - sumRecord, 6)
   left       = round(recordToDisplay(tracker, goal.target) - recordToDisplay(tracker, sumRecord), d)
   if leftRecord > 0 && left > 0:
      stored = (Number(goalOf(tracker).targetValue) || 0) - weekSumStored(entries, date, { excludeDate: date })
      sub = `reaches ${measuredFigure(tracker, goal.target, { trim: true, bare: true })}`
      same = picks.find(p.stored === stored || p.value === left) → Object.assign(same, { sub, stored })
      else push { value: left, label: `${displayNumberText(tracker, left, { trim: true })} ${figureUnit(tracker)}`, sub, stored }
threePicks(picks)                                                         // the sort-and-keep-three tail above
```

`weekSumStored(entries, date, { excludeDate })` is `weekSum`'s window over
the raw stored integers (`Number(value.value)`, finite only). A preset that
reads the same as what is left takes the sub and writes exactly what is left
(its `stored` is replaced). `amountSeed(tracker, entries, date)`: null for
free text; `at(stored) = { display: round(storedToDisplayNumber(stored), d),
stored }`; today's entry with a finite value → `at(today)`; else the
reaching pick → `{ display: pick.value, stored: pick.stored }`; else the
last entry before `date` (array order) with a finite value > 0 →
`at(last)`; else the first pick; else null. (A free-text amount reads
exactly as above.)

#### 2.2.5 Workouts

- `rowDetail(fields, entry, { skipKey, tracker })`: per field (schema order)
  the `fieldDisplay(f, byKey[f.key], tracker)` text (2.17: a measured column
  reads in the viewer's units, "176.4 lb"; a moving time as a clock); skip
  `skipKey` and empties; `text`/`choice` → words; `number` without a unit →
  plain (a measured column carries its base `unit`, so it is never plain);
  everything else → rest. Result `[...words, plain.join(' × '),
  ...rest].filter(Boolean).join(' · ')`.
- `sessionRows(tracker, entries)`: a workout (09 `workout.isWorkout`) →
  `label = sportOf(tracker).label`; each row `{ id: e.rkey || `row-${i}`,
  name: i ? `${label} ${i + 1}` : label, detail: rowFigure(tracker, e) || '',
  entry: e }` ("Run", "Run 2"; detail "10.2 km · 52:10 · 5:07 /km", 09
  `workout.rowFigure`). Otherwise namer = first `text` field; name = trimmed
  `text || choice` of that field value, else `Row ${i+1}`; id = `e.rkey ||
  `row-${i}``; detail = `rowDetail(..., { skipKey: namer?.key, tracker })`.

"Same again", "Add another run" and "Log 2 runs" are the workout card's
controls (11, `WorkoutForm.jsx`; the "Same again" label is 05
`trackerPage`'s); this module supplies only the rows, `lastSessionBefore`,
`sameRows` and `rowChanges` behind them.
- `lastSessionBefore(entries, date, { exclude })`: pool = entries with a date
  `<= date` and rkey not excluded, `newestFirst`; the newest day's rows,
  reversed (oldest first). Note `<=`: the same day counts.
- `fieldsKey(e)` = `JSON.stringify(fields.map(f => [f.key, f.value ?? null, f.text ?? null, f.choice ?? null]).sort(by String(key) localeCompare))`.
  Swift: build the same tuples and compare arrays (exact JSON text is not
  needed, only equality).
- `sameRows(a, b)`: `a.length > 0 && equal lengths && every fieldsKey equal`.
- `rowChanges(entries, rows)`: pairwise up to the shorter length: equal
  fieldsKey → keep, else `{ entry, fields: rows[i] }` edit; `add =
  rows.slice(n)`, `remove = entries.slice(n)`.

#### 2.2.6 Card meta, week series, notes

`cardMeta(tracker, kind, entries, date, { locale, partsState })`:

P9.2 (D-30) first: `isDay(date)` and `kind !== 'project'` → `r =
trackerPage.paceReading(tracker, entries dated before date, { now:
dayNoon(date), partsState, carriesFigure: true })` (05 2.5.14, over
2.21's `goalPlan` and `paceShort`), `dayNoon(key)` = `checkin.parseDay(key)` set to 12:00; `r?.figure`
→ `` r.pace ? `${r.figure}, ${r.pace}` : r.figure `` ("23 of 24 books, on
pace", "11 of 30 notes, 1 note behind the pace", "84h of 100h, 11h 53m
behind the pace": as of the day before the card's, so answering doesn't
move it; `check-checkin-flow.mjs`' pace groups). Else, by kind (a total in
all is no `dailyTarget`, so "3,000 push-ups" never reads "Goal 3,000 a
day"):

| kind | text |
|---|---|
| amount | weekly sum → `This week: ${withUnit(`${fmtReal(weekSum excl date)} of ${fmtShort(target)}`, unit)}`; daily target → `Goal ${withUnit(fmtShort(target), unit)}`; else null. Measured: weekly sum → `` `This week: ${measuredOf(tracker, weekSum excl date, target)}` `` (07 `figureHelpers.measuredOf`: "14.10 of 20 km"); daily target → `` `Goal ${measuredFigure(tracker, target, { trim: true })}` ``; else null |
| count | daily target → `Goal ${fmtShort(target)} a day` else null |
| yesno | `runOfDays(entries, date) > 1` → `${n}-day streak` else null |
| workout | a workout's weekly distance (below) → `` `This week: ${distance}` ``; else streak goal, cadence weekly, `timesPerPeriod > 0` → `${distinct dates in [weekStart(date), date)} of ${per} this week` |
| note, choice | the last entry (array order) before `date` → `Last note ${dayWord(lastDate, date, locale)}` (null if no word) |
| project | `${done count} of ${milestones.length} steps` (stored `done` only; null without steps) |
| time, others | null |

A workout's weekly distance (private `workoutWeekDistance`, P8.5): null
unless the tracker is a workout whose goal is a reach, aggregation `sum`,
`targetValue != null`, `(basis || 'field') === 'field'`, `key ===
'distance'`, and (`period === 'week'` or, with no period, cadence
`weekly`); its `distance` column exists, is measured (07
`figures.isMeasured(tracker, { field: 'distance' })`) and is not private (08
`fieldPrivacy.fieldVisibility(tracker, col) !== 'private'`: its values may
sit in parts this device has not read). Sum the rows' stored `distance`
values (finite only) dated in `[weekStart(date), date)` (the card's day left
out, as an amount's); then `measuredOf(tracker, fromStored(sum, scale),
fromStored(targetValue, scale), { field: 'distance' })` → "17.3 of 20 km",
"3,500 of 5,000 m" (a swim reads metres or yards by system, 09).

`runOfDays(entries, date)`: `kept` = dates with `(Number(value) || 0) > 0`;
start at `date` if kept else the day before; count back while kept.

`weekSeries(tracker, entries, date, { locale, today })`: days from
`weekStart(date)` to `date`; value per day: none → null; time → `Math.round(sum
seconds / 60)` (minutes); else `realValue` of the **last** entry that day.
`other = isDay(today) && today !== date`. Labels: the last day is `'Today'`
unless `other`, else `WEEKDAY_LETTERS[isoWeekday - 1]`; longLabels likewise
with localized weekday names; `todayIndex = days.length - 1`; `todayEmpty =
values[todayIndex] == null`; `beforeWord = other ? weekdayName(date - 1) :
'Yesterday'`. Invalid date → empty series with `beforeWord: 'Yesterday'`.

`lastNoteBefore(entries, date)`: entries before `date` with a trimmed note;
the last (array order) → `{ text: trimmed note, date }`.
`noteTitle(noteDate, date, locale)`: word `yesterday` → `Your note yesterday`;
a word that is not `today` and has no digit → `Your note on ${w}`; else `Your
last note`.

`ratingWeekNote(tracker, series)`: `past` = values before `todayIndex`,
non-null; none → null; `avg = Math.round(mean * 10) / 10`; `y =
values[todayIndex - 1]`; `y != null` → `` `Average ${formatNum(avg)}. ${beforeWord || 'Yesterday'}: ${ratingWord(tracker, y)}.` ``
else `` `Average ${formatNum(avg)}.` ``

#### 2.2.7 `answerReading(tracker, kind, answer)`

`answer = { status = 'answered', entries = [], allEntries = [], previous,
running = false, date, today, locale }`; `e` = last of `entries`.

P9.2 (D-30): the reading below is `baseReading`; `answerReading` then adds
the pace when `answer.pace` (the summary's rows) is true, `status` is
`'answered'`, `extra` came back empty, `kind !== 'project'` and
`allEntries` is a non-empty array: `extra = trackerPage.paceClause(tracker,
allEntries, { now: answer.now || (isDay(day) ? dayNoon(day) : new Date()),
partsState: answer.partsState })` (`day = isDay(today) ? today : date`)
when that is non-empty (05 2.5.14). `value` and `strip` never carry it,
so a post never says it. Swift: `cardMeta(_:kind:entries:date:partsState:)`
and `AnswerInput`'s `pace`, `now` and `partsState` (3.11); a nil
`answer.now` reads `dayNoon(day)`; with neither a `now` nor a valid day
Swift adds no pace (JS reads the real clock there; the summary always
passes its day, and nothing defaults `now`, C-31).

```
skipped → day = (both days && date !== today) ? dayWord(date, today) : null
          no = noLabelFor(tracker, kind, { day }) || 'Not today'
          { strip: lower(no), value: no, extra: null }
later   → { strip: 'saved for later', value: 'Later', extra: null }
ask     → { strip: 'not asked yet', value: 'Not asked yet', extra: null }
rating  → v = realValue(e); null → blank; w = ratingWord → { w, w, null }
yesno   → v null → blank; v > 0 → { 'done', 'Done' } else { 'not today', 'Not today' }
count   → v null → blank; target > 0 → text `${fmtReal(v)} of ${fmtShort(target)}`, extra v >= target ? 'goal reached' : null
          else text withUnit(fmtReal(v), unit)
amount  → measured: v null → blank; text = measuredFigure(tracker, v)
          extra = weeklySumGoal && date ? `${measuredFigure(t, weekSum(allEntries, date), { bare: true })} of ${measuredFigure(t, target, { trim: true, bare: true })} this week` : null
amount  → v null → blank; text withUnit(fmtReal(v), unit)
          extra = weeklySumGoal && date ? `${fmtReal(weekSum(allEntries, date))} of ${fmtShort(target)} this week` : null
workout → none → blank; previous && sameRows(entries, previous.rows) → w = dayWord(previous.date, today || date)
          text = w ? `same as ${w}` : 'same as last time' → { text, cap(text) }
          else a workout: sport = sportOf(tracker); text = 1 row ? (rowFigure(tracker, row) || sport.label) : countWords(n, sport)   // "2 runs"
          else rows = sessionRows → text = 1 row ? its name : `${n} rows`
note    → text = firstWords(e.title || e.note || '', 28) → { 'noted', text } or blank
choice  → trimmed e.choice → { text, text } or blank
time    → running && no entries → { 'clock started', 'Clock running' }
          no entries → { 'clock stopped', 'Clock stopped' }
          secs = sum values; 0 → running ? clock started : blank
          text = formatDurationPadded(secs); cat = trimmed e.choice → value cat ? `${text} · ${cat}` : text
project → { 'a step done', 'A step done' }; game → { 'played', 'Played' }
blank   = { strip: 'done', value: 'Done', extra: null }
firstWords(text, 28): collapse whitespace, trim; longer than 28 → slice(0, 27).trimEnd() + '…'
```

Note `fmtReal(weekSum)` in the extra keeps the scale's decimals (`20.0 of 20
this week`). `slice` counts UTF-16 units (01-model `jsSlice`).

#### 2.2.8 `sequenceFor(checkin, occurrence, trackers, entriesByTracker, later, day, { order })`

```
queue = queueFor(...)
date = occ?.date ?? (isDay(day) ? day : null)
loggedOn(t) = !!date && usesDayRkey(t) && dayEntry(entriesOf(t.uri), date)
byUri = trackers array → Map (here ONLY an array is accepted; an object or Map gives an empty map)
for uri of checkin.trackers (array): skip non-string, repeats, space URIs; t missing/archived/connected → skip
   status = queued ? 'ask' : answered ? 'answered' : (skipped && !loggedOn(t)) ? 'skipped' : 'logged'
   push { uri, tracker: t, status, later: !!queued?.later }
order 'checkin' → all; else [...done (status !== 'ask'), ...queue order mapped to items]
```

#### 2.2.9 `resolveOccurrence(checkin, now, ctx)`

`ctx = { device, records = [], trackers = [], entriesByTracker = {},
laterFor = () => [], pausedUntil, pauses }`.

```
today = dayKey(now); no id or no today → { action: 'none', next: null }
next = nextOccurrence(...); target = startTarget(...)
target?.resume → { action: 'resume', rkey, date, n }
unscheduled = kind anytime or count
asks(date) = queueFor(checkin, null, trackers, entriesByTracker, laterFor(id, date), date)
             .some(q => cardKindFor(q.tracker) !== 'game' || !gameSessionOn(entriesByTracker[q.uri], date))
startable = !!target && (!unscheduled || asks(target.date))
if startable && next && next.state !== 'upcoming' → { action: 'start', date: target.date, n: target.n }
leftover(o) = o && queueFor(checkin, o.record, ..., laterFor(id, o.date), o.date).length > 0
todays = occurrenceStates(..., today, now, opts).filter(o => o.record && o.finished)
lastToday = last of todays
if leftover(lastToday) → { action: 'resume', rkey: lastToday.rkey, date, n }
cu = catchUpFor(..., { ...opts, later: laterFor(id, yesterday) })
if cu?.reason === 'later' && leftover(cu.occurrence) → resume it
if startable → start target
if lastToday && (!unscheduled || lastToday.date === today) → { action: 'summary', rkey, date }
if target → { action: 'none', next: null, logged: true }
→ { action: 'none', next: next?.at || null }
```

`summaryOccurrence(checkinId, records, today)`: readable occurrences of that
check-in with a `startedAt`, dated today or yesterday, sorted by date then n;
the newest of today's, else the newest of all → its `record`, else null.

### 2.3 `checkinFlowMerge.js`

```
LISTS = ['answered', 'skipped', 'entries'], MAX_LIST = { answered: 64, skipped: 64, entries: 128 }   // the lexicon's own (I-41 (a), settled)
strings(v) = array ? unique non-empty strings : []
time(s)    = Date.parse(s || '') finite ? ms : null
earliest(a, b): ta = time(a), tb = time(b)
   ta null → tb null ? undefined : b;  tb null → a;  else tb < ta ? b : a      // tie → a (local)
threeWay(local, server, base):
   removed = base items not in server
   out = local minus removed (local order)
   append server items not in base and not already in out (server order)
   return out.slice(0, 64)

mergeOccurrenceValues(local, server, base):
   server not an object → local; local not an object → server
   b = base object or {}
   out = { ...local }; merged[k] = threeWay(strings(local[k]), strings(server[k]), strings(b[k])) for the 3 lists
   for u in merged.answered ∩ merged.skipped (answered order):
      keepAnswer = local.answered has u ? true : local.skipped has u ? false : server.answered has u
      keepAnswer ? remove u from merged.skipped : remove u from merged.answered
   out.answered = merged.answered; out.skipped = merged.skipped
   merged.entries non-empty ? out.entries = it : delete out.entries
   started = earliest(local.startedAt, server.startedAt); if started → out.startedAt = started
   created = earliest(local.createdAt, server.createdAt); if created → out.createdAt = created
   remoteFinishChanged = (server.finishedAt || null) !== (b.finishedAt || null)
   if remoteFinishChanged: f = earliest(local.finishedAt, server.finishedAt); f ? out.finishedAt = f : delete
   else if !local.finishedAt: delete out.finishedAt
   return out
sameOccurrence(a, b): !a || !b → a === b; else each list as JSON of the sorted unique strings equal,
   and (startedAt || null), (finishedAt || null) equal
```

Every other key of `local` survives (`updatedAt`, `$type`, unknown keys). In
Swift operate on `JSONObject` (the `CheckinOccurrenceValue.raw`), not a typed
struct, to keep unknown keys.

### 2.4 `checkinSetup.js`

#### 2.4.1 Constants (verbatim)

```js
export const WEEKDAYS = [
  { value: 1, short: 'Mon', long: 'Monday' }, { value: 2, short: 'Tue', long: 'Tuesday' },
  { value: 3, short: 'Wed', long: 'Wednesday' }, { value: 4, short: 'Thu', long: 'Thursday' },
  { value: 5, short: 'Fri', long: 'Friday' }, { value: 6, short: 'Sat', long: 'Saturday' },
  { value: 7, short: 'Sun', long: 'Sunday' },
]
export const ALL_DAYS = [1, 2, 3, 4, 5, 6, 7]
export const SETUP_KINDS = [
  { value: 'times', title: 'At set times', description: 'On the days you pick' },
  { value: 'random', title: 'At random moments', description: 'A few times a day inside a window, for sampling something like mood' },
  { value: 'count', title: 'A number of times', description: 'Per day or per week, whenever you like' },
  { value: 'anytime', title: 'When you start it', description: 'No schedule' },
]
export const PRIVACY_LINE = 'Anyone can see when you check in and what you skip. The times you set aren’t public.'
export const NAME_MAX = 64
export const MAX_TIMES = 24        // MAX_COUNT
export const MAX_CHECKINS = 32
export const MAX_CHECKIN_TRACKERS = 64
export const ERROR_ORDER = ['name', 'trackers', 'times', 'days', 'window']
const DEFAULTS = { draws: 3, perPeriod: 2, period: 'week' }
const NAME_FOR_TIME = { '07:00': 'Morning', '12:00': 'Midday', '20:30': 'Evening' }
const NAMES = ['Evening', 'Morning', 'Midday', 'Night', 'Weekend review']
```

#### 2.4.2 Words

- `clampCount(n, fallback = 1)`: `x = Math.trunc(Number(n))`; finite →
  clamp 1..24 else fallback. (Unlike `normalizeSchedule`, a string `'3'` is
  3 here, and 2.5 is 2.)
- `howMany(n)`: 1 `Once`, 2 `Twice`, else `${c} times` (clamped).
- `joinWords(list)`: drop null/''; ≤1 → join; else `a, b and c`.
- `cleanClock(t)`: `CLOCK_RE` on `String(t ?? '').trim()` → `` `${pad(h)}:${mm}` ``
  (`'7:00'` → `'07:00'`; `'24:00'` → null).
- `cleanTimes(list)`: clean, drop null, unique, `sort()` (string order is time
  order for `HH:MM`), first 24.
- `cleanDays(list)`: `Math.trunc(Number(d))`, unique **before** filtering,
  keep 1..7, ascending.
- `daysPhrase(days)`: empty or all 7 → `{ lead: 'Every day', tail: 'every day', every: true }`;
  `1,2,3,4,5` → Weekdays / on weekdays; `6,7` → Weekends / on weekends; else
  `joinWords(short names)` and `on ${names}`.
- `windowOf(device)`: `from = cleanClock(w.from ?? w.start)`, `to =
  cleanClock(w.to ?? w.end)`; both and different → `{ from, to }`; else the
  default `{ from: '10:00', to: '20:00' }`.
- `scheduleWords(checkin, device = {})`: `sc` = schedule object or `{}`;
  `kind` = known kind else anytime; `count = clampCount(sc.count)`.
  - times: `times = cleanTimes(device.times).slice(0, count)`; none →
    `${lead} · ${count > 1 ? 'no times' : 'no time'} on this device yet`;
    `missing = count - times.length`; `more = missing > 0 ? ` · ${missing === 1 ? 'one' : missing} more with no time on this device yet` : ''`;
    `${lead} at ${joinWords(times)}${more}`.
  - random: `${howMany(count)} between ${from} and ${to}${every ? '' : ` ${tail}`}`.
  - count: `${howMany(count)} a ${sc.period === 'week' ? 'week' : 'day'}`.
  - else `When you start it`.
- `trackerCount(n)`: `c = max(0, trunc(Number(n) || 0))`; 0 `No trackers`;
  `1 tracker`; `N trackers`.
- `canAsk(t)` = present && !archivedAt && !(t.space || isSpaceUri(t.uri)) && !hasConnection(t).
- `askedTrackers(checkin, map)`: walk `checkin.trackers`, `canAsk`, no
  repeats (by object identity: the same tracker object).
- `checkinName` = trimmed name or `Untitled`.
- `checkinRow`: `count = map ? askedTrackers.length : checkin.trackers.length`;
  `subtitle = `${scheduleWords} · ${trackerCount(count)}``; `paused =
  checkin.paused === true`.

#### 2.4.3 Pausing

- `parseDay` here is its own: `DAY_RE` and `new Date(y, m-1, d)` round-trips
  (null otherwise). `pauseEndFor(dayKey)` returns it.
- `dayAfter(now, n = 1)`: `new Date(y, m, d + n)` → `YYYY-MM-DD`; `''` for an
  invalid `now`.
- `untilWords(until, now, locale)`: Date or `new Date(string)`; invalid →
  `''`; localized `weekday long, day numeric, month long` (+ `year numeric`
  when `now`'s year differs); `, HH:MM` appended when the local time is not
  midnight.
- `pauseState(config, now)`: `t = Date.parse(config.value.pausedUntil)`; not
  finite, invalid `now`, or `t <= now` → `{ paused: false, until: null }`;
  else `{ paused: true, until: Date(t) }`.

#### 2.4.4 Suggestions and the draft

- `suggestTime(taken)`: first of `20:30, 07:00, 12:00` not in
  `cleanTimes(taken)`, else `''`.
- `suggestName(usedNames, time)`: taken = trimmed lowercased names;
  candidates `[NAME_FOR_TIME[cleanClock(time)], ...NAMES]` (falsy dropped);
  first not taken, else `''`.
- `draftFrom(checkin, device = {}, { suggest = '20:30' })`:
  ```
  sc = schedule object or {}
  kind = checkin ? (non-empty string sc.kind or 'anytime') : 'times'     // an UNKNOWN kind is kept as is
  count = clampCount(sc.count); days = cleanDays(sc.days); deviceTimes = cleanTimes(device.times)
  !checkin       → times = [suggest || '']; timesCount = null
  kind 'times'   → timesCount = count; times = [...deviceTimes] padded with '' up to min(count, 24)
  else           → times = deviceTimes.length ? deviceTimes : [suggest || '']; timesCount = null
  return { name: String(checkin?.name || ''), trackers: (array of strings) or [], kind, times,
           spare: times.map((_, i) => timesCount != null && i >= timesCount), timesCount,
           days: days.length ? days : [1..7], draws: kind === 'random' ? count : 3, window: windowOf(device),
           perPeriod: kind === 'count' ? count : 2, period: kind === 'count' ? (sc.period === 'week' ? 'week' : 'day') : 'week',
           paused: checkin?.paused === true, prompts: {}, original: checkin ? sc : null }
  ```
- `spareOf(d)`: `d.spare` when it has one flag per slot (`Boolean` each);
  else slots at index `>= clampCount(timesCount)` (Infinity when null) are
  spare.
- `addTimeSlot(d)`: `times.length >= 24` → null; append `''` with spare
  `false`; `timesCount = null ? null : min(24, clampCount(timesCount) + 1)`.
- `removeTimeSlot(d, i)`: `i` must be an integer in range (else null). Remove
  slot `i` and its flag; if none left → `times [''], spare [false]`. If
  `timesCount == null` → `{ times, spare: all false, timesCount: null }`.
  Else `count = clampCount(timesCount) - (flags[i] ? 0 : 1)`; if `count < 1` or
  no non-spare slot remains: `count = max(1, count)` and, if no non-spare slot,
  `spare[0] = false`. Return `{ times, spare, timesCount: min(count, times.length) }`.
  Invariants (asserted over a 1000+ step random walk): `spare.length ===
  times.length`; non-spare count `=== timesCount`; `timesCount >= 1`; add
  moves the count by +1; removing a spare slot never changes it; removing a
  counted slot lowers it by one (never below 1); typing a time never changes
  it; three adds then three removals of the last slot restore `draftKey`.
- `timesNote(d)`: only `times` with a `timesCount`; `filled =
  cleanTimes(times).length`; more → `` `It asks ${howMany(c).toLowerCase()} a day, so this device uses the earliest ${c === 1 ? 'one' : c}.` ``;
  fewer → `A time left empty isn’t set on this device, so that one shows up when you open the app.`;
  equal → `''`.
- `scheduleFromDraft(d)`: days = cleanDays; `withDays` adds `days` only when
  non-empty and not all 7.
  - times → `withDays({ kind: 'times', count: timesCount != null ? clampCount(timesCount) : clampCount(cleanTimes(times).length || 1) })`
  - random → `withDays({ kind: 'random', count: clampCount(d.draws, 3) })`
  - count → `{ kind: 'count', count: clampCount(d.perPeriod, 2), period: d.period === 'week' ? 'week' : 'day' }` (never days)
  - anytime → `{ kind: 'anytime' }`
  - other → `d.original` when an object, else `{ kind: 'anytime' }` (a newer
    client's kind is kept whole).
- `deviceFromDraft(d)`: times → `{ times: cleanTimes(d.times), window: null }`;
  random → `{ times: null, window: { from: cleanClock(w.from), to: cleanClock(w.to) } }`;
  a known kind → `{ times: null, window: null }`; unknown → `{}`.
- `promptChanges(d, map)`: for each draft URI with an own key in `d.prompts`
  (`hasOwnProperty`), next = trimmed, cur = trimmed tracker prompt; different
  → `{ tracker, prompt: next }`.
- `draftKey(d)`: `JSON.stringify({ name: trimmed, trackers, schedule:
  scheduleFromDraft(d), device: deviceFromDraft(d), paused: !!paused })` (key
  order fixed; Swift: build a canonical JSON with sorted keys, or compare a
  `Hashable` struct).
- `isDirty(draft, initial, map)` = `draftKey` differs or any `promptChanges`.
- `savedTrackerUris(list)`: strings starting `at://`, not space URIs, unique.
- `validateDraft(d, { asked, missing = 0, nameHint = 'Evening' })`:
  ```
  name blank       → `Give it a name, like ${nameHint}.` or 'Give it a name.' (empty hint)
  n = asked ?? d.trackers.length; total = savedTrackerUris(d.trackers).length
  !n               → trackers: 'Pick at least one tracker to ask about.'
  total > 64       → trackers: `A check-in can ask up to 64 trackers${gone}. Take ${total - 64} out.`
                     gone = missing > 0 ? `, counting ${missing} deleted ${missing === 1 ? 'one' : 'ones'} it still lists` : ''
  times kind: filled = times.map(cleanClock).filter
       timesCount == null && !filled.length → 'Add a time, like 20:30.'
       duplicates in filled               → 'Two of the times are the same. Change one or take it out.'
  (times|random) && !cleanDays(days).length → days: 'Pick at least one day.'
  random: from/to cleanClock; missing → 'Give the window a start and an end.'; equal → 'The window needs to end at a different time.'
  ```
- `windowCrossesMidnight(w)`: both parse and `to < from`.

#### 2.4.5 Trackers in a check-in

- `notAskedWhy(t)`: space → `In a space, so it can’t be added: anyone can look up a check-in`;
  connected → `` `Logs itself from ${sourceName(t.value.connection.collection)}, so a check-in doesn’t ask it` ``;
  archived → `Archived, so it isn’t asked`; else `''`.
- `trackerChoices(trackers, included)`: skip no-uri; skip archived unless
  included; `blocked = inSpace ? 'space' : connected && !on ? 'connected' : null`;
  row `{ uri, name: trimmed || 'Untitled', color: colorIdOf(t), included, blocked, archived, connected, why }`;
  sort: unblocked first, then `name.localeCompare(other, 'en', { sensitivity: 'base' })`,
  then `uri.localeCompare`.
- `orderRows(list, map)`: present, not in a space, first occurrence of each
  URI; `{ uri, tracker, name, color, archived, connected, asked: canAsk(t), why }`.
- `trackerCounts(list, map)`: over `savedTrackerUris(list)`: missing (not in
  map) and asked (canAsk) counts.
- `toggleIn(list, uri, on, map)`: remove the URI; off → that; on: a space or
  connected tracker refuses (returns the **original** list); else append (an
  already-present URI moves to the end).
- `moveIn(list, uri, delta, isShown = () => true)`: `shown = list.filter(isShown)`;
  `from = shown.indexOf(uri)`, `to = from + (delta < 0 ? -1 : 1)`; out of range
  → null; swap the two URIs' positions in the full list; `{ list, index: to, total: shown.length }`.
- `movedWords(name, delta, index, total)` = `${name} moved ${up|down}, ${index + 1} of ${total}.`

### 2.5 `reminders.js`

Copy (verbatim):

```js
export const REMINDER_LABEL = 'Remind me on this device'
export const REMINDER_COPY = {
  unsupported: 'This browser can’t show reminders.',
  ios: 'Add the app to your home screen first, then turn this on there.',
  kind: 'Only check-ins at set times or random moments can remind you.',
  noTime: 'Add a time on this device first.',
  endsOnSave: 'Saving turns this check-in’s reminder off.',
  checking: 'Checking this app’s server.',
  unconfigured: 'Reminders aren’t set up on this app’s server yet, so a check-in shows up when you open the app.',
  offline: 'You’re offline, so this can’t change now.',
  unreachable: 'This app’s server can’t be reached just now. Try again later.',
  blocked: 'Notifications are blocked for this site. Allow them in your browser’s settings, then turn this on.',
  permission: 'Your browser will ask to allow notifications.',
  pending: 'Turns on when you save.',
  turningOn: 'Turning on',
  turningOff: 'Turning off',
}
reminderPrivacy(kind) = `Reminders send this check-in’s ${kind === 'random' ? 'window' : 'times'} and time zone to this app’s server, not to your public records.`
```

- `cleanClock` here = `parseClock(s)` < 1440 → padded `HH:MM` (accepts
  `' 7:00 '`); `cleanTimes` = clean, unique, `sort()` (no 24 cap here).
- `windowFor(device)`: `from = cleanClock(w.from ?? w.start)`, `to =
  cleanClock(w.to ?? w.end)`; both and different → `{ from, to }`, else the
  default `{ from: '10:00', to: '20:00' }`.
- `reminderEligibility`: kind not times/random → `'kind'`; times with no clean
  time → `'no-time'`; else `'ok'`.
- `reminderSchedule(checkin, device, { timezone, pausedUntil = null })`:
  valid id, eligibility `ok`, non-empty string timezone; else null.
  `{ checkinId, name: first 64 code points of the trimmed name ([...str]),
  kind, count, days, times: times ? cleanTimes : [], window: random ? windowFor : null,
  timezone, paused: checkin.paused === true, pausedUntil: parseable string or null }`.
  The key order matters only for the fingerprint.
- `reminderFingerprint(s)`: `''` for none; else
  `JSON.stringify([checkinId, name, kind, count, days, times, window, timezone, !!paused, pausedUntil || null])`.
  Swift: encode the same array with a `JSONEncoder` configured like JS
  (`.withoutEscapingSlashes`; window object keys `from` then `to`: use a
  hand-written encoder or ordered keys so the string is byte-identical if it is
  ever compared across platforms; within one device any stable encoding is
  enough).
- `sameMoments(a, b)`: both missing → true; one missing → false; else
  `[kind, count, days, times, window, timezone]` equal.
- `isIosLike`, `pushSupportFrom`: browser detection. **Native port:** not
  needed; the iOS app uses local notifications (`UNUserNotificationCenter`).
  Keep `reminderRow` (its state machine is UI copy for the setup row) with the
  native inputs: `support` from the notification authorization
  (`.notDetermined` → `permission: 'default'`, `.denied` → `'denied'`,
  `.authorized`/`.provisional`/`.ephemeral` → `'granted'`), `config:
  'configured'` when scheduling is local (no server), `online` ignored for
  local scheduling. The iPhone-specific `ios` and `unsupported` copy is
  browser copy and does not appear natively (open question 3).
- `reminderRow(input)` precedence (first that applies):
  ```
  off(state, desc, extra) = { state, checked: false, disabled: true, description: desc, showPrivacy: false, ...extra }
  ends(copy) = endsOnSave ? `${copy} ${REMINDER_COPY.endsOnSave}` : copy
  support 'ios-home-screen'                       → off('ios', ios)
  support 'unsupported' || permission 'unsupported' → off('unsupported', unsupported)
  eligibility 'kind'                              → off('kind', ends(kind))
  eligibility 'no-time'                           → off('no-time', ends(noTime))
  config 'unconfigured'                           → off('unconfigured', unconfigured)
  config 'loading'                                → off('checking', checking, { checked: !!on })
  config !== 'configured'                         → online === false ? off('offline', offline, { checked: !!on }) : off('unreachable', unreachable, { checked: !!on })
  permission 'denied'                             → off('blocked', blocked)
  busy 'on'                                       → off('turning-on', turningOn, { checked: true, showPrivacy: true })
  busy 'off'                                      → off('turning-off', turningOff, { showPrivacy: true })
  online === false                                → off('offline', offline, { checked: !!on })
  live = { disabled: false, showPrivacy: true }
  on && pending                                   → { state: 'pending', checked: true, description: pending, ...live }
  on && permission 'granted'                      → { state: 'on', checked: true, description: '', ...live }
  permission 'default'                            → { state: 'permission', checked: false, description: permission, ...live }
  → { state: 'off', checked: false, description: '', ...live }
  ```
  Note `unreachable` keeps `checked: !!on` (the bench only asserts `false`
  because `on` is absent there).

The **moments a reminder fires at** are exactly `occurrencesFor(checkin,
device, day).filter(o => o.at)` (the backend's `momentsForDay` equals it for
21 consecutive days in the bench). Native local notifications must be
scheduled from the same function.

#### 2.5.1 The backend twin: `backend/lib/push-schedule.js`

The server's copy of the reminder maths (no dependencies, no clock; asserted
by `backend/scripts/check-push.mjs`, 38 599 checks, and compared with the
app's model by `scripts/check-reminders.mjs`). TrackerKit does not port it
whole (it reads Postgres rows and Web Push subscriptions), but it fixes what a
reminder says and when it fires, and a native local notification must agree
with it so the iPhone and a web device remind on the same moment with the same
words.

**Parity contract** (copies of `checkin.js`; change one, change the other):
`seedFor`, `lcg`, the single warm-up, the stratified `randomMinutes`,
`windowMinutes` (missing/malformed/equal/start ≥ 1440 → 10:00..20:00; `end <=
start` runs past midnight and keeps the late moments on the start day),
the `times` rule (the earliest `count` device times, sorted, deduplicated,
`'24:00'` and malformed dropped), `runsOn` (empty `days` = every day), and
wall time → instant exactly as `new Date(y, m, d, 0, minutes)` in the zone.
Its civil-day helpers (`ymd`, `isDay`, `addDays`, `isoWeekday`) are zone-free
(`Date.UTC` arithmetic), which gives the same answers as the app's local-noon
versions.

- `zonedInstant(day, minutes, tz)`: `t = Date.UTC(y, m0, d, 0, trunc(minutes))`;
  `before = offsetAt(t - 86 400 000)`, `after = offsetAt(t + 86 400 000)`;
  candidates `[t - before, t - after]` deduplicated, kept when
  `offsetAt(u) === t - u`; the smallest, else `t - before`. Null for a non-day,
  non-finite or negative minutes. `offsetAt` reads the zone through `Intl`
  (whole seconds). This is the algorithm of 2.0.1: in Swift
  `JSCalendar(timeZone: TimeZone(identifier: tz)!).make(y, m0, d, 0, minutes)`
  serves both.
- `momentsForDay(schedule, day)`: `[]` unless kind `times`/`random`, a valid
  day, `runsOn`, and a valid zone; `count` an integer clamped 1..24 (else 1);
  minutes = `timeMinutes(times).slice(0, count)` or
  `randomMinutes(checkinId, day, count, window)`; instants by `zonedInstant`,
  nulls dropped, sorted; `[{ date: day, n: i + 1, at }]`. Equal to
  `occurrencesFor(...).filter(o => o.at)` (date, n, at ms).
- `nextMoment(schedule, afterMs)`: `start` = the zone's civil day of `afterMs`
  minus one; for `i = 0...9` (`LOOKAHEAD_DAYS`) take that day's moments with
  `at > afterMs` (strictly), keep the earliest; after a day, stop when a best
  exists, `i > 0` and the day is later than `best.date`. Null with no times,
  for `count`/`anytime`, or a bad zone. Pauses are not looked at here.
- `isMoment(schedule, date, n, atMs)`: a moment of that day with the same `n`
  and `at`. `isStale(atMs, nowMs) = nowMs - atMs > STALE_MS` (30 minutes: a
  reminder more than 30 minutes late is skipped, not sent).
- `keepDueMoment(row, schedule, nowMs)`: the stored `next_due_at` when it is
  at or before `nowMs`, not stale, `next_due_date` a day, `next_due_n` an
  integer, and still `isMoment` of the new schedule → `{ at, date, n }`; else
  null (a rename keeps it, a new time drops it).
- `isPausedAt(schedule, atMs)`: `paused === true`, or `pausedUntil` parses and
  is later than `atMs`. A pause is judged when the moment comes.
- `freshVeto(fresh, schedule, moment)` (against the public check-ins record
  read at send time; fresher data only ever skips): no fresh check-in → `''`;
  `paused` → `'paused'`; account `pausedUntil > moment.at` → `'paused'`; the
  fresh kind not `times`/`random` or not the device schedule's kind, `moment.n`
  above the fresh count (clamped 1..24), or the moment's date not on the fresh
  `days` (valid 1..7 only; empty = every day) → `'changed'`; else `''`.
- `occurrenceRkey(id, date, n)`: the app's rule (`n` integer 1..99), null otherwise.
- `reminderText(name)` → `{ title, body: '' }` (verbatim):
  ```js
  const base = String(name || '').trim().replace(/\s*check-?in$/i, '').trim()
  const said = /^[A-Z][a-z]/.test(base) ? base[0].toLowerCase() + base.slice(1) : base
  title = said ? `Time for your ${said} check-in` : 'Time for your check-in'
  ```
  (`checkinFlow.lower`'s rule: an acronym such as `AM meds` stays; only the
  first letter is lowered, `Weekend Review` → `weekend Review`.)
- `reminderPayload(schedule, moment)` → `{ v: 1, kind: 'checkin-reminder',
  title, body, url: `/check-in/${encodeURIComponent(checkinId)}`, tag:
  `checkin-${checkinId}`, checkinId, date: moment?.date || null, n:
  moment?.n || null, at: moment?.at || null }`.
- `normalizeScheduleInput(input)` → `{ ok: true, schedule }` or `{ ok: false,
  error }`, errors verbatim and in this order: `A schedule is required`,
  `Invalid check-in id`, `Only check-ins at set times or random moments can
  remind`, `Invalid time zone` (an IANA zone `Intl` knows, ≤ 64 characters),
  `A check-in at set times needs a time on this device`, `Invalid random
  window`. On success: name = first 64 code points of the trimmed name;
  `times` cleaned, deduplicated, sorted **and capped at 24** (the client's
  `reminderSchedule` does not cap); `window` `{ from, to }` cleaned (two
  different times) or null; `pausedUntil` re-serialized through
  `toISOString()` (null when it does not parse).
- `scheduleFromRow`, `PUSH_HOSTS` (`fcm.googleapis.com`,
  `android.googleapis.com`, `updates.push.services.mozilla.com`,
  `push.services.mozilla.com`, `web.push.apple.com`, `push.apple.com`,
  `notify.windows.com`, host-suffix match), `isPushEndpoint` (https, no
  credentials, ≤ 1024 characters) and `readSubscriptionInput` (`p256dh`
  16..256 and `auth` 8..128 base64url characters): server-only, not ported.

**Native mapping.** The iOS app plans `UNNotificationRequest`s itself
(03 §2.9 owns the planner, `LocalReminderPlanner`, on this file's model,
C-11): `content.title = Reminders.notificationTitle(checkin.name)` (JS
`reminderText(name).title`; empty body), the request identifier
`checkin.<id>.<date>.<n>` (unique per moment; 03's), the `threadIdentifier`
`Reminders.notificationThread(id)`, `checkin-<id>` (the web `tag`: one stack
per check-in), and
`userInfo` the web payload opening `/check-in/<id>`. A finished occurrence is
looked up by `occurrenceRkey(checkinId:date:n:)` (01's free function, 2.1.5).
Because a local notification cannot be vetoed when it fires, the planner
leaves out moments for which `isPausedAt` is true at planning time and
re-plans whenever `paused`, `pausedUntil`, the schedule, the device
times/window or the zone change (and at launch and midnight, within iOS's 64
pending requests; 3.11). An account change (P9.1: a switch, an added
account, a sign-out that carries on; C-197) removes every `checkin.*`
request and plans the new account's: only the active account's check-ins
are planned, from its own device settings (keyed by its DID, 02).

### 2.6 `goals.js` (the goal engine)

#### 2.6.1 Return shape (R12)

```
{ type, met, progress, current, target, min, max, unit, direction, label, indeterminate }
defaults: { type: 'none', met: null, progress: null, current: null, target: null, min: null, max: null,
            unit: '', direction: null, label: null, indeterminate: false }
```

`type` is the goal's raw `type` string (an unknown type is echoed back),
`current`/`target`/`min`/`max` are REAL (unscaled) numbers, `progress` is
`clamp01` (`Number.isFinite(n) ? max(0, min(1, n)) : null`).
`Math.max(0, -0)` is +0, while Swift's `max(0, -0)` keeps the -0, so
Swift's `clamp01` returns +0 for a clamped zero: a latest decrease toward
3.6 (36 at scale 1) with no start, read at 0, divides `0 / -3.6` and has
`progress` +0 and `label` `0 / 3.6`; an increase toward -3.6 reads
`0 / -3.6`, `progress` +0 (5.8). The other fields carry a -0 as given: a
range's `min` and reading of -0 stay -0 (`label` `0  (0–0.5)`). Only a
`JSONValue` built in code holds one: a -0 decoded from JSON reads as
`.int(0)` (01 §4.2), so a stored record's reaches the engine as +0,
where the JS keeps -0; the label is the same.

#### 2.6.2 Entry point

```
deriveGoalStatus(tracker, entries, { now = new Date() }):
  !tracker                         → shape({ indeterminate: true })               // type 'none'
  goal = tracker.value.goal
  !goal || goal.type == null       → shape({ type: 'none', current: substrate number ? latestReading(entries, scale) : null,
                                             unit: v.unit || '' })                // met null, NEVER true
  entries == null (not loaded)     → shape({ type: goal.type, indeterminate: true })
  type 'streak'                    → deriveStreak(...)
  resolved = resolveSeries(tracker, entries, goal)
  resolved.missing || .invalid     → shape({ type: goal.type, indeterminate: true })
  o = goalFigureOpts(tracker, goal)                // 07 figureHelpers: {} | {field: key} | {field: {rollup: key}} | null
  figure = o ? (n, x) => measuredFigure(tracker, n, { ...o, ...x }) : null      // 07 figures
  bag = { list: resolved.series, basisCount: !!resolved.basisCount, fmt: resolved.fmt || null, figure }
  'reach' → deriveReach(goal, bag, outputScale, targetScale, unit, now, tracker)   // P9.3: the tracker for countFromDay (2.6.5)
  'range' → deriveRange; 'limit' → deriveLimit
  else                             → shape({ type: goal.type, indeterminate: true })
```

**A measured goal (P8.1).** `goalFigureOpts` is non-null only for a reach,
range or limit that is not a `count`, on a measured amount (`{}`), a
measured column (`{ field: key }`) or a measured total (`{ field: { rollup:
key } }`). Then only the `label` reads in the viewer's units (the owner's
pin for the owner: 07 decides); every number in the shape (`current`,
`target`, `min`, `max`) and `unit` stay the record's (base units, R12): a
measured Run's `{ current: 14100, target: 20000, unit: 'm', label: '14.10 /
20 km' }`, a measured column goal's `unit: 'g'`, a measured total's `unit:
''`. Streaks and the limit-0 "days clean" shape never use `figure`.

`latestReading(series, scale)`: the **last element** of the array (no search
for an earlier valid one): `Number(last.value.value)` finite →
`fromStored(v, scale)`, else null; empty → null.

#### 2.6.3 `resolveSeries` per substrate

| substrate | series | outputScale | targetScale | unit | extra |
|---|---|---|---|---|---|
| number | the entries as given | `v.scale \|\| 0` | same | `v.unit \|\| ''` | |
| time | `dailyDurationTotals(entries)` (seconds per local day, ascending) | 0 | 0 | `''` | `fmt: formatDuration` |
| list | `dailyItemCounts(entries)` | 0 | 0 | `'items'` | `basisCount: true` |
| game | `dailyItemCounts(entries)` | 0 | 0 | `'games'` | `basisCount: true` |
| dataset, basis `count` | `dailyItemCounts` | 0 | 0 | `'rows'` | `basisCount: true` |
| dataset, basis `field` | `fieldSeries(entries, key, f.scale)` (REAL) | 0 | `f.scale \|\| 0` | `f.unit \|\| ''` | `{ missing: true }` when the field is gone |
| dataset, basis `rollup` | `rollupSeries(entries, r, fieldScales)` (REAL) | 0 | 0 | `''` | `{ missing: true }` when the rollup is gone |
| dataset, other basis (or none) | | | | | `{ invalid: true }` |
| project / unknown | the entries | `v.scale \|\| 0` | same | `v.unit \|\| ''` | |

Note: the number branch does **not** sort; it relies on the store's entry
order (`byEntryTime`: date then createdAt). The projected series are sorted by
date (stable).

The column and total are found by `(v.fields || []).find(x => x.key ===
goal.key)` (and `v.rollups` likewise). Swift's `findByKey` skips a null
item and a list that isn't an array, where the JS throws, so both read
`{ missing: true }` (indeterminate). A `field` goal whose `key` isn't a
string also reads as missing: the JS's absent key would match a column
with no `key` (`undefined === undefined`), and the lexicon requires both.
`targetScale` and `outputScale` are clamped (`Scale.clamp`, 2.6.9).

#### 2.6.4 Streak

```
series = substrate === 'number' ? entries || [] : dailyItemCounts(entries)      // time/list/dataset/game: rows per day
cadence = goal.cadence || {}; freq = cadence.frequency || 'daily'
times = max(1, floor(Number(cadence.timesPerPeriod)) || 1)
unitWord = PERIOD_LABEL[freq] || 'day'
streak = habitStreak(series, freq, times, now)
rate = floor(Number(cadence.rate)) || 0
rate > 0:
   done = successCount(series, freq, times); total = loggedPeriodCount(series, freq)
   pct = total ? Math.round(done / total * 100) : 0
   → { type: 'streak', met: pct >= rate, progress: clamp01(pct / rate), current: pct, target: rate, unit: '%',
       label: `${pct}% of ${unitWord}s (goal ${rate}%)` }
else:
   prog = periodProgress(series, freq, times, now)
   → { type: 'streak', met: prog.met, progress: clamp01(prog.count / times), current: streak, target: null,
       label: `${streak} ${unitWord} streak` }
```

So a strict streak's `met` is "this period is already met", and `current` is
the run length (which does not count an unmet current period). Note a time
streak counts **sessions** per day, not seconds (a 1-second session keeps the
day). The forgiving-rate branch ignores `now` (it is all-time).

#### 2.6.5 Reach

```
agg = basisCount ? 'sum' : goal.aggregation || 'latest'
startScaled = Number(goal.startValue) || 0
from = countFromDay(goal, agg, tracker)                                         // P9.3 (the entry point passes the tracker)
windowed = from ? series.filter(e => String(e.value?.date || '') >= from) : series
scoped = goal.scope && agg !== 'latest' ? entriesInScope(windowed, goal, now) : windowed
raw = agg === 'mean' ? meanScaled(scoped) : targetCurrentScaled(scoped, agg, startScaled)
currentReal = fromStored(raw, outputScale)
targetReal = fromStored(Number(goal.targetValue) || 0, targetScale)
startReal = fromStored(startScaled, targetScale)
direction = goal.direction || 'increase'
met = direction === 'increase' ? currentReal >= targetReal : currentReal <= targetReal
progress = clamp01(targetFraction(currentReal, startReal, targetReal, direction))
label = figure ? `${figure(currentReal, { bare: true })} / ${figure(targetReal, { trim: true })}`   // "14.10 / 20 km"
      : `${disp(currentReal)} / ${disp(targetReal)} ${unit}`.trim()        // disp = fmt (time: formatDuration) || round
```

- `countFromDay(goal, agg = goal?.aggregation || 'latest', tracker = null)`
  (exported; P9.3, D-30, Counts: From a date): no goal, not a reach, or
  `countFrom !== 'start'` → `''`; `agg !== 'sum'` or `scope === 'current'`
  → `''` (a latest reading or an average counts everything, a total over a
  period is windowed by its period); else `stampDay(goal.startDate) ||
  stampDay(tracker?.value?.createdAt)` (2.12.1; a goal saved with it carries
  its start, else the tracker's own day). A count's caller passes `'sum'`
  (the default reads `aggregation`, which a count has none of). Entries
  dated before that day count for nothing: `countFrom 'start'` from 1 Jan
  over 5 on 30 Dec 2025, 2 on 2 Jan and 3 on 1 Feb reads `current` 5, not 10.
  A `startDate` `stampDay` can't read is no day in Swift, so the tracker's
  `createdAt` stands in: a number or a short string (`5`, `"5"`,
  `'2026-10'`, `'2026/10/18'`) goes through `Dates.isoToDate`, which
  refuses V8's legacy forms (2.12.1), where the JS reads `2001-05-01`,
  `2001-05-01`, `2026-10-01` and `2026-10-18` (London). This is 2.12.1's
  known divergence; it reaches every goal day read through `stampDay`
  (5.8).
- `targetCurrentScaled(entries, agg, start)`: `vals = entries.map(e =>
  e.value?.value || 0)`; `sum` → total; otherwise (latest, or anything else)
  → the last value, or `startScaled` when there are no entries. So an empty
  latest reach reads `current = start` (80 kg for a start of 800 at scale 1).
- `meanScaled`: mean of the same `vals`, 0 when empty.
- `entriesInScope(entries, { period, scope, rollingWindowDays }, now)`: only
  `scope === 'current'` filters; `period` `day` → start of today; `week` →
  Monday 00:00; `month` → the 1st; `rolling` → start of today minus
  `(Number(rollingWindowDays) || 7) - 1` days; any other period → no filter.
  Keeps entries with `String(e.value.date) >= startKey` (**no upper bound**).
  A fractional window, an undated entry and a window past JS's dates:
  2.7.
- `targetFraction(current, start, target, direction)`:
  `denom = increase ? target - start : start - target`;
  `numer = increase ? current - start : start - current`;
  `!denom` (0 or NaN) `→ (current === target ? 1 : 0)`; else `numer / denom`.
  A `decrease` with no start uses start 0, so the denominator is negative:
  71.8 against 70 gives `-71.8 / -70 = 1.0257` → progress 1 while `met` is
  false (fact 5).
- `round(n)` = `n == null || !finite ? '' : formatFixed(n, 2, { trim: true })`
  (the reader's signs, no grouping).
- Any `direction` other than the exact string `'increase'` behaves as
  `decrease` (both in `met` and in `targetFraction`), but the shape echoes the
  raw string.

#### 2.6.6 Range

```
currentReal = latestReading(series, outputScale)
min = goal.min != null ? fromStored(Number(goal.min), targetScale) : null; max likewise
met = current != null && (min == null || current >= min) && (max == null || current <= max)
→ { type: 'range', met: current == null ? null : met, indeterminate: current == null,
    progress: current == null ? null : met ? 1 : 0, current, min, max, unit,
    label: figure ? `${figure(current)} (${figure(min, { bare: true, trim: true })}–${figure(max, { bare: true, trim: true })})`.trim()
                  : `${round(current)} ${unit} (${round(min)}–${round(max)})`.trim() }     // en dash U+2013
```

With no reading: `'h (7–9)'` (the empty `round` leaves the unit leading); a
measured range with no reading reads `'(5–7)'` (07 `measuredFigure(null)` is
empty). Measured with a reading: `'6.10 km (5–7)'`, imperial `'3.79 mi
(3.11–4.35)'`.
A range on time is never offered (`GOALS_FOR_INPUT`), but would read summed
seconds per day.

#### 2.6.7 Limit

```
window = goal.cadence?.frequency || 'daily'
targetReal = fromStored(Number(goal.targetValue) || 0, targetScale)
direction = goal.direction || 'decrease'
targetReal === 0 (a quit / "days since" goal):
   windowCount = fromStored(periodProgress(series, window, 1, now).count, outputScale)
   since = daysSinceLastPositive(series, now)
   → { type: 'limit', met: windowCount <= 0, progress: null, current: since, target: 0, unit: 'days', direction,
       label: since == null ? 'no logs yet' : `${since} days clean` }
else:
   currentReal = fromStored(periodProgress(series, window, 1, now).count, outputScale)
   met = currentReal <= targetReal
   progress = targetReal > 0 ? clamp01(current / target) : (current <= 0 ? 1 : 0)
   label = figure ? `${figure(current, { bare: true })} / ${figure(target, { trim: true })}`      // "14.10 / 10 km"
         : `${disp(current)} / ${disp(target)} ${unit}`.trim()
```

- `periodProgress(...).count` sums only **positive** values of the current
  period (`periodData`), so negative values never count.
- `daysSinceLastPositive(series, now)`: the latest (max string) date with a
  positive value; none → null; `max(0, Math.round((startOfDay(now) -
  startOfDay(new Date(`${latest}T00:00:00`))) / 86400000))`. A positive value
  today → `0 days clean` and `met: false`.

#### 2.6.8 Matrix of what is offered

From `kinds.GOALS_FOR_INPUT` (01-model 3.14): number toggle `none, streak,
reach, limit`; counter/value/rating `none, streak, reach, range, limit`; time
clock `none, streak, reach, limit`; list (note/composer/choice) `none, streak,
reach`; dataset form `none, streak, reach, range, limit`; game scorecard
`none, streak, reach`; project `[]`. The engine evaluates any combination it is
given (a project with a goal falls to the number-like branch).

#### 2.6.9 `goalSeriesDays(tracker, entries, goal = goalOf(tracker))` (P9.2)

A reach's figure day by day, as the engine reads it, for the plan (2.21.6).
Exported; its one reader is `goalPace.goalPlan`.

```
!tracker || !goal || goal.type !== 'reach' || entries == null → null
r = resolveSeries(tracker, entries, goal)                    // 2.6.3
!r || r.missing || r.invalid → null
agg = r.basisCount ? 'sum' : goal.aggregation || 'latest'
agg === 'mean' → null                                        // an average has no line
from = countFromDay(goal, agg, tracker)                      // 2.6.5: the engine's window
list = r.series kept where e?.value?.date && (!from || String(e.value.date) >= from)
list = stable sort by String(date).localeCompare             // equal dates keep the series' order
byDay (insertion order): v = fromStored(Number(e.value?.value) || 0, r.outputScale)
       agg 'sum' → byDay[d] = (byDay[d] || 0) + v; else byDay[d] = v      // 'latest': the day's last
→ { agg, days: [{ date, value }] in date order, targetScale: r.targetScale }
```

- `agg` is `'sum'` or `'latest'` (or any other stored string, which the
  engine reads as latest; `days` then keeps the day's last value).
- `days`' values are REAL (the record's base units for a measured goal);
  `targetScale` is the scale the goal's stored figures read at
  (`fromStored(goal.targetValue, targetScale)`). Swift's is an `Int`,
  clamped (`Scale.clamp`: a column's scale 2.7 is 2, `"1"` is 0), where
  the JS echoes `f.scale || 0` (2.7, `"1"`); every reader reads the same
  figure, since `fromStored` clamps.
- An entry with no `date` is left out. A number entry's non-numeric value
  reads 0 (`Number(x) || 0`), so a `'latest'` day can read 0.
- Vectors: 5.8 (`goalSeriesDays`), computed with the bench's fixtures.

### 2.7 `metrics.js`

- Period keys: `periodStart(d, period)`: `startOfDay`; weekly → Monday;
  monthly → the 1st; yearly → Jan 1; key = `localKey(periodStart)`. Each entry
  date is read as `new Date(`${date}T00:00:00`)` (local midnight; Swift:
  `Dates.parseDayKey`, 2.12.1). Period
  names here are the cadence frequencies `daily | weekly | monthly | yearly`
  (an unknown period, `''` included, is treated as daily).
- A month's or a year's start is `new Date(y, m, 1)` or `new Date(y, 0, 1)`,
  so the constructor's two-digit-year rule applies (years 0 to 99 are
  1900 + y); a day's or a week's start goes through the setters, which keep
  the year. `0050-03-15` keys `1950-03-01` monthly, `1950-01-01` yearly,
  `50-03-14` weekly and `50-03-15` daily; at 0100-02-10 the last four
  monthly keys run `1999-11-01`, `99-12-01`, `100-01-01`, `100-02-01`.
- `prevPeriodStart(d, period)`: from the period start, `setDate(-7)`,
  `setMonth(-1)`, `setFullYear(-1)` or `setDate(-1)`.
- `periodData(entries, period)`: per key `{ count, logged }`; only an entry
  with no date (absent or null) is skipped; any entry sets `logged`;
  `v = Number(value) || 0`; only
  `v > 0` adds to `count` (a day of 2 counts 2; a 0 logs the period without
  completing it). An entry whose day V8 can't read (`junk`, `''`,
  `2026-13-01`) is an Invalid Date keyed `'NaN-NaN-NaN'`, so every such
  entry falls in that one period: `loggedPeriodCount`, `successCount` and
  `forgivingStreak`'s `total` and `hits` count it, and no streak walk ever
  reaches its key.
- `periodStateOf(d, target)`: none if unlogged; `count >= target` hit;
  `count > 0` partial; else miss.
- `momentOf(now)`: `now == null` → `new Date()`; else `new Date(now)`, falling
  back to the clock when invalid.
- `habitStreak(entries, period = 'daily', target = 1, now)`: start at the
  period of `now`; if it is not met, start at the previous one; count back
  while met (`count >= target`). The current period never breaks the streak.
  With a target under 1 every period is met and the JS walk never ends;
  Swift reads such a target as 1 (C-238; every caller passes `habitTarget`
  or `max(1, …)`), while `successCount`, `periodProgress`, `todayState`,
  `lastNPeriods` and `forgivingStreak` keep the JS answers for a target of
  0 or below (`successCount([0 on 17 Oct], daily, 0)` is 1). The JS walk
  also never ends where `setDate` or `setMonth` lands on a met period it
  has already counted (Apia's skipped 30 Dec 2011, a daily walk; a monthly
  or yearly walk through year 100); Swift's `habitStreak` and
  `forgivingStreak` stop after as many steps as there are tallied periods,
  which never shortens a walk the JS finishes.
- `successCount`: periods with `count >= target`. `loggedPeriodCount`:
  number of keys.
- `forgivingStreak(entries, period = 'daily', target = 1, ratePct = 100)`: reads the real
  clock (`new Date()`); `threshold = clamp(Number(ratePct) || 0, 0, 100) / 100`;
  walk back over **logged** periods while `good / seen >= threshold`; returns
  `{ streak, rate, target: threshold, met: total > 0 && rate >= threshold, hits, total }`.
  Not used by the goal engine (which has its own rate branch); keep for
  parity.
- `periodProgress(entries, period, target, now)`: `{ count, target, met: count >= target }`
  for the period of `now`.
- `lastNPeriods(entries, period = 'daily', n = 7, target = 1)`: real clock; keys of the
  last `n` periods oldest first, each `{ key, state, count, target, current: i === n - 1 }`.
- `lastNDays(entries, n = 7)`: real clock; `valuesByDate`; `v >= 1` hit, `v ===
  0` miss, else none; `{ date, state, today: i === 0 }` with the loop counting
  `i` from `n - 1` down to 0 (so `today` is the last item).
- `heatmapDays(entries, weeks = 14)` = `lastNDays(entries, weeks * 7)`.
- `todayState(entries, period = 'daily', target = 1)`: real clock.
- `valuesByDate`: `map[date] = e.value.value` for entries with a date (later
  entries overwrite earlier; an absent value stores `undefined`). A day
  `__proto__` sets nothing in the JS object; Swift's dictionary keeps it
  (C-179).
- `recentValues(entries, n = 14)`: `entries.slice(-n).map(e => e.value?.value || 0)`.
  As `slice` reads it, an `n` of 0 keeps every entry and a negative `n`
  drops the first `-n` (`n = -1` over three values keeps the last two).
- `todayValueScaled(entries)`: real clock; `valuesByDate[today]` (may be
  undefined).
- `goalReached(tracker, entries)`: reach with a target; `cur = mean ?
  meanScaled(entries) : targetCurrentScaled(entries, aggregation, startValue || 0)`
  over **all** entries (no scope); `decrease ? cur <= target : cur >= target`.
  Scaled comparison (both at the tracker scale). A goal that isn't an
  object or a reach, or whose `targetValue` is absent or null, gives false.
  The comparison is JS's `<=`/`>=` on the values as stored: with no entries
  and an aggregation other than `sum` or `mean`, `cur` is `startValue || 0`
  as the record holds it. Both sides first become primitives (an array or
  an object its string: `[10]` is `'10'`); two strings compare as strings
  (start `'7'` against target `'10'` is met), and any other pair as numbers
  (`[10]` against a start of 10 is met; `[10, 1]` is NaN, never met; `true`
  is 1). Swift: `Metrics.goalReached` reads the raw goal and compares as JS
  IsLessThan does.
- `allTimeMaxScaled(entries)`: max of `Number(value) || 0`, floor 0.
- `streakMilestone(streak)`: `STREAK_MILESTONES.includes(streak) ? streak : 0`.
- `habitPeriod`, `habitTarget` (`floor(Number(timesPerPeriod))`, `>= 1` else
  1), `habitRate` (finite → clamp 0..100, else 0; `Math.max` gives +0 for
  -0), `habitMultiPerDay`
  (daily && target > 1), `habitPerDayMax` (daily ? target : 0) read
  `tracker.value.goal.cadence` directly (no goal type check). "Daily" in
  the last two is the JS `habitPeriod(t) === 'daily'`: true only with no
  frequency (absent or falsy) or the string `'daily'`, never for a truthy
  value that isn't a string (`['daily']` gives false and 0). `habitPeriod`
  hands a truthy non-string frequency on unchanged; Swift's is a `String`,
  JS `String(x)` of it. One JS quirk is not reproduced: `['weekly']` reads
  "week" in `PERIOD_LABEL` but daily in `periodStart`, and a `String`
  can't be both, so Swift reads it weekly in both (no record holds an array
  frequency). `habitTarget` returns `Infinity` for `'Infinity'` and 1e300
  for 1e300; Swift's `Int` is `Int.max` for both (3.4), which only a
  count of 2^63 (9.22e18) or more meets, so such a period reads `hit`
  where the JS reads `partial` (no stored value comes near it).
- `entriesInScope(entries, { period, scope, rollingWindowDays }, now)` (the
  goal engine's reader, 2.6.5): only `scope === 'current'` filters, and
  only for `period` `day` (start of today), `week` (Monday 00:00), `month`
  (`new Date(y, m, 1)`) or `rolling`: start of today, then
  `setDate(getDate() - (Number(rollingWindowDays) || 7) + 1)`. `setDate`
  truncates the whole sum, not the window: from 18 Oct a window of 1.5
  starts on the 17th, and 18.5 or 19.5 on 30 Sep. A window that is absent,
  null, 0 or NaN is 7. Keeps `String(date) >= startKey`, compared as UTF-16
  code units, with no upper bound: an entry with no date is always kept
  (`'undefined'` sorts after every key). A window past JS's dates (1e9)
  gives an Invalid Date and the start key `'NaN-NaN-NaN'`, which drops
  every entry whose day starts with a digit and keeps those starting with
  a later character (`junk`) and the undated ones. Swift
  (`Metrics.entriesInScope`, 3.4) takes `rollingWindowDays: Double?`
  (nil, 0 and NaN are 7) and works out that Invalid Date itself, where
  `JSCalendar` would clamp. The JS reads the field with `Number()`, so a
  stored `'3'` is 3; 01's `Goal` lens types it `Int?`, so the goal engine
  (step 8) passes `jsNumber` of the raw value (absent NaN, null 0, `'3'`
  3).
- `PERIOD_LABEL = { daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' }`,
  `PERIOD_THIS = { daily: 'today', weekly: 'this week', monthly: 'this month', yearly: 'this year' }`.

### 2.8 `analytics.js`

#### 2.8.1 Day helpers and projections

- `parseDay(key)` = `new Date(`${key}T00:00:00`)` (local midnight; an
  invalid key gives Invalid Date and every comparison with it is false).
  Swift: `Dates.parseDayKey` (2.12.1), nil for an Invalid Date, whose key
  is `'NaN-NaN-NaN'`; a walk that meets one ends, as each JS loop does.
- `dailyItemCounts(entries)`: count per non-empty `value.date`; sorted by
  date; `[{ value: { date, value: n } }]`. (The JS alias `dailyCountEntries`
  has no Swift twin: no web code calls it.)
- `dailyDurationTotals(entries)`: per date sum of `Number(value) || 0`, skipping
  entries with no date or `value == null` (absent or null); sorted by date.
- `withinRange(entries, rangeDays, now)`: falsy `rangeDays` → all; else
  `cutoff = startOfDay(now) - (rangeDays - 1) days` (`setDate`), keep
  `String(date) >= cutoffKey`, compared as UTF-16 code units (no upper
  bound; entries with no date become the
  string `'undefined'`, which sorts after digits and is kept). A window
  past JS's dates (`rangeDays` of a billion) makes the cutoff
  `'NaN-NaN-NaN'`, as in `entriesInScope` (2.7).
- `series(entries, { rangeDays, scale, fill, empty = 0, now })`: within range,
  with a date, `{ key: date, date: parseDay(date), value: fromStored(Number(value) || 0, scale) }`,
  sorted by key (stable; several entries on one day stay as several points),
  then `fillDays` if `fill`.
- `fillDays(points, { rangeDays, empty = 0, now })`: sorted copy; `todayKey`;
  first/last key (today when empty); `end = parseDay(rangeDays > 0 && todayKey >
  lastKey ? todayKey : lastKey)`; `start = parseDay(firstKey)`, moved earlier
  to `startOfDay(now) - (rangeDays - 1)` when that is earlier; if
  `Math.round((end - start) / 864e5) + 1 > 1830`, `start = end - 1829 days`
  (`setDate`). Walk `d` from start to end by `setDate(+1)`: a known key → that
  point (the **last** point with that key wins in the map), else
  `{ key, date, value: empty, empty: true }`. A first or last key that
  doesn't parse makes the walk empty (`[]`). The walk keeps the wall time,
  so after a skipped midnight it runs at 01:00 and passes the last day's
  00:00: in America/Santiago, `series` of 5 and 7 Sep 2026 filled at 8 Sep
  gives 5 Sep and an empty 6 Sep, dropping 7 Sep. The port mirrors it.
- `bucketStart(d, period)`: week → Monday, month → 1st, year → Jan 1, else
  start of day. The month's and the year's first day are `new Date(y, m, 1)`
  and `new Date(y, 0, 1)`, so years 0 to 99 read as 1900 + y
  (`0050-03-15` buckets as `1950-03-01` by month, `1950-01-01` by year and
  `50-03-14` by week), as `metrics.js`' periods do (2.7). `bucketLabel(d, period)`: year → `String(getFullYear())`;
  month → localized `{ month: 'short', year: '2-digit' }` (en-US `Oct 26`);
  week/day → `{ month: 'short', day: 'numeric' }` (en-US `Oct 12`).
- `reduce(vals, agg)`: empty → 0; mean, max, min, last, count, default sum.
- `buckets(entries, { period = 'week', aggregation = 'sum', rangeDays, scale, fill, empty, now })`:
  group real values by bucket start key; `[{ key, date, value, label }]` sorted
  by key; then `fillBuckets` if `fill`. Entries whose day doesn't parse
  make one bar keyed `'NaN-NaN-NaN'` with an Invalid Date (Swift: `date`
  nil), labelled `Invalid Date`, or `NaN` by year.
- `fillBuckets(list, { period, rangeDays, empty, now })`: `end =
  bucketStart(rangeDays > 0 && today > last ? today : last)`; `start =
  bucketStart(first or end)`, moved to `bucketStart(cutoff)` when earlier;
  walk **backwards** from `end` by one period while `d >= start` and fewer
  than 520 bars, then reverse (an over-long window keeps the newest end).
  Missing → `{ key, date, value: empty, label, empty: true }`. A last bar
  with an Invalid Date gives `[]`. Bars are found by key, so a fill by
  another period than the bars' finds those whose keys match. The backward
  walk keeps the wall time, so in Pacific/Apia, where 30 Dec 2011 was
  skipped, a day fill from 1 Jan 2012 steps back onto 31 Dec again and
  repeats it up to the 520-bar cap (519 bars of 31 Dec, then 1 Jan); the
  forward `fillDays` passes from 29 Dec to 31 Dec. The port mirrors both.
- `calendarCells(entries, { weeks = 26, scale, now })`: map date → real value
  (last wins); `end = endOfWeek(startOfDay(now))` (Sunday);
  `start = end - (weeks * 7 - 1)` days; one cell per day
  `{ key, date, value (null when unlogged), today, future: key > todayKey, weekday: (getDay() + 6) % 7 }`.
- `maxValue(items)`: max finite `Number(it.value)`, floor 0.
- `distributionByChoice(entries)`: count non-null, non-empty `choice`; `pct =
  count / total`; sorted by count desc, then `label.localeCompare`. Choices
  are `Map` keys, told apart by code units (`É` and `E` + U+0301 are two).
- `durationByCategory(entries, { rangeDays, now })`: within range; label =
  `choice` or null for null/''; sum `Number(value) || 0`, count; `pct =
  total ? seconds / total : 0`; sorted by seconds desc, then
  `String(label).localeCompare` (`'null'` for the uncategorized group).
  The groups are `Map` keys under SameValueZero: `5` and `'5'` are two
  groups, +0 and -0 one, every NaN one, each array or object its own, and
  the string `'null'` is a group of its own, not the uncategorized one.
  One order the port can't promise: when the sessions hold +∞ and -∞
  seconds together, the total is NaN, the comparator is inconsistent, and
  V8's order may differ from Swift's (no writer makes such a session).
- `sessionsForDay(entries, dateKey)`: `{ rkey, startedAt: startedAt || createdAt || null, endedAt, seconds, category, note, entry }`;
  `endedAt` falls back to `new Date(Date.parse(startedAt) + seconds * 1000).toISOString()`;
  sorted by `String(startedAt || '')`. A start with no offset is local
  time (a repeated hour takes the earlier instant, a skipped one moves on),
  so Swift's `sessionsForDay` is an instance method reading `cal`
  (`JSDate.parseMs(_:cal:)`). A start V8 reads and 01's `.model` refuses
  (a legacy form, `+0200` without its colon, a rolled day) leaves Swift's
  `endedAt` nil (C-180), and so does an end past JS's dates, where
  `toISOString` throws a RangeError.
- `findSessionConflicts(entriesByTracker)`: per tracker (object key order:
  insertion order of the store's map; Swift dictionaries are unordered, so
  Swift takes the trackers in URI order, compared as UTF-16 code units as
  JS `<` does (C-19); JS's own key order puts integer-like keys first, and
  no AT-URI is one), group entries that have both `startedAt` and `endedAt` by the exact
  `startedAt` value (a `Map` key under SameValueZero, as the categories
  above); groups of 2+ → `{ trackerUri, startedAt, sessions: [{ rkey, endedAt, seconds }] }`
  with sessions sorted by `String(endedAt)`; within one tracker the groups
  come in first-seen order of their `startedAt` (Map insertion order, not
  sorted). First, skip any entry whose `value.trackerKind` is set and is not
  `'time'`, or whose `value.fields` is an array (web P8.6): a game match and
  an imported workout row carry `startedAt` and `endedAt` too, and two of
  those sharing a start (a GPX and a FIT of one run) are no double stop. A
  session with no `trackerKind` still counts.
- `fieldSeries(entries, key, scale)`: per row with a date and a field value
  `!= null` (the first field whose `key === fieldKey`, so a key matches by
  code units): `{ value: { date, value: fromStored(Number(v) || 0, scale) } }`;
  sorted by date.
- `rollupSeries(entries, def, fieldScales)`: no `expr` → `[]`; parse with
  `Object.keys(fieldScales)` as the allowed keys; a parse error → `[]`; per
  row with a date: `vals[key] = fromStored(Number(v) || 0, fieldScales[key] || 0)`
  for field values with a key and a non-null value; `evalRollup(ast, vals)`
  (missing fields read 0); sorted by date. The tokenizer reads
  `String(expr || '')`, so a numeric `expr` (`5`) is parsed as its digits;
  01's `RollupDef.expr` lens reads a non-string as nil, so Swift reads
  `rollup.raw["expr"]` (truthy, then JS `String()`). `fieldScales[key]` is
  read by code unit. Assigning `vals['__proto__']` sets nothing, so that
  field reads 0, and Swift leaves it out of the values; the parser's names
  are ASCII, so a field whose key isn't is never read and Swift leaves it
  out too (it would meet `K` in a Swift dictionary as U+212A does).
- What is a Swift `String`: `CategoryTime.label`, `DaySession.category` and
  `note`, `SessionConflict.startedAt` and `Stop.endedAt`. A raw value that
  isn't a string prints there as JS `String()` prints it, where the JS
  keeps the raw value.
- Where the JS throws a `TypeError`, or keeps a value a Swift type can't
  hold, on a record no writer makes, Swift skips it and returns: a `date`
  or `choice` that isn't a string is skipped in `dailyItemCounts`,
  `dailyDurationTotals`, `distributionByChoice`, `fieldSeries`,
  `rollupSeries` and `sessionScoreSeries` (the JS keeps it, and throws
  once a sort's `localeCompare` is called on it); a truthy `fields` that
  isn't an array skips the row in `fieldSeries`, and in `rollupSeries`
  unless it is a string (a string's characters hold no field, so the row
  reads no values); rounds that can't be walked give the match no total,
  and a round whose bag is truthy and not an array gives no value while
  the match keeps its other rounds' values (the JS throws for the whole
  call; 2.8.2); a `rounds.length` that is text gives nil where the JS
  gives the string; an opponent that isn't a string skips the match in
  `headToHead`. Re-run with those records removed, the JS gives the
  Swift's answers, except for a match with such a round among readable
  ones, which Swift still totals.

#### 2.8.2 Games in analytics

- `roundFieldReal(bag, key, scale)`: the field value with that key and a
  non-null `value` → `fromStored(Number(v) || 0, scale)`, else null.
- `gameSessionTotal(session, scoring, { side = 'mine', scale = 0 })`:
  `rounds = session.value.rounds || session.rounds || []`; `agg = scoring.aggregation || 'sum'`;
  `count` → `rounds.length` (even without a key); no key → null; values from
  `fields` (mine) or `oppFields` (opp), skipping rounds without one; none →
  null; `last` → last; `mean` → mean; else sum. Swift takes the match's
  `EntryValue`, so `rounds` is `raw["rounds"] || []`, and `count` is its
  `length`: an array's count, a string's UTF-16 length, an object's own
  numeric `length`, 0 when absent, nil otherwise. The rule is read raw:
  an aggregation other than exactly `count`, `last` or `mean` (`'max'`,
  `'COUNT'`) is a sum. Past `count`, Swift gives nil for a `rounds` value
  that is truthy and neither an array nor a string (the JS's `for…of`
  throws) and for a string (its characters hold no round, as in the JS),
  and skips a round whose bag is truthy and not an array (the JS's `find`
  throws for the whole call), so a match with such a round among readable
  ones totals those (with key `s`, rounds `[{fields: [{key: 's', value:
  5}]}, {fields: {bad: 1}}]` total 5, and `sessionScoreSeries` keeps the
  match's point, 5.10).
- `deriveGameResult(session, scoring, { scale })`: no key → null; either total
  null → null; equal → draw; `higherWins = (scoring.direction || 'high') === 'high'`;
  `(mine > opp) === higherWins ? 'win' : 'loss'`. So any truthy direction
  other than exactly `'high'` makes the lower total win (`'up'`, `'HIGH'`,
  `'low'`), and `''` the higher. Swift reads `scoring.raw["direction"]`
  and `raw["aggregation"]`, never 01's `ScoringRule.effectiveDirection` or
  `effectiveAggregation` (which read an unknown value as the default), and
  callers must not hand it those instead.
- `isFinishedMatch(session)`: `!!v.result || !!v.endedAt` (`v = session.value || session`).
- `winLossRecord(entries)`: counts of `result` in `win/loss/draw`; output in
  the order win, loss, draw, zero counts dropped; `pct = count / total`.
- `headToHead(entries)`: finished matches; opponent `(value.opponent ||
  '').trim()`; `{ opponent, wins, losses, draws, games }`; sorted by games desc
  then `opponent.localeCompare` (`''` first among ties).
- `sessionScoreSeries(entries, scoring, { scale })`: finished matches with a
  date; total = `fromStored(value, scale)` when `value != null`, else
  `gameSessionTotal(mine)`; skip null; sorted by date.

#### 2.8.3 The rollup expression engine (recursive descent; verbatim grammar)

```
tokens:  whitespace ' ', '\t', '\n', '\r' skipped
         '(' | ')'                                   → { t: '(' } / { t: ')' }
         '+' | '-' | '*' | '/'                       → { t: 'op', op }
         [0-9.] run of [0-9.]                        → must match /^\d*\.?\d+$/ else throw `Invalid number "${num}"`
                                                       → { t: 'num', value: parseFloat(num) }
         [A-Za-z_] then [A-Za-z0-9_]*                → { t: 'id', name }
         anything else                               → throw `Unexpected character "${c}"`
expr    := term (('+' | '-') term)*                  left-assoc
term    := factor (('*' | '/') factor)*              left-assoc
factor  := '-' factor            → { type: 'neg', operand }
         | '+' factor            → the factor itself
         | '(' expr ')'          → missing ')' throws 'Expected ")"'
         | num                   → { type: 'num', value }
         | id                    → { type: 'var', name }; when fieldKeys is non-empty and lacks it: throw `Unknown field "${name}"`
         | end of input          → throw 'Unexpected end of expression'
         | other                 → throw 'Unexpected token'
after expr: tokens left → throw 'Unexpected trailing input'
```

- Numbers: `'.5'` valid (0.5), `'1.'` invalid, `'1..2'` invalid, `'1e3'`
  tokenizes as `1` then identifier `e3`.
- An empty or whitespace expression throws `Unexpected end of expression`.
  The JS's last guard, `Empty expression`, can't fire: `parseExpr` returns
  a node or throws.
- The tokenizer walks UTF-16 code units, as the JS indexes a string: a
  combining mark on its own (`'e\u0301'`) is `Unexpected character "́"`,
  and half of an astral character is one too, whose message holds a lone
  surrogate in the JS and U+FFFD in Swift (a `String` can't hold one;
  C-60's reasoning). Names and field keys compare by code unit (00 §6.4
  pitfall 28): field keys `['\u212A']` refuse `K` (`Unknown field "K"`).
  The whole expression is tokenized first, so a bad character anywhere
  wins over a grammar error.
- `evalRollup(ast, values)`: `num` → value; `var` → `Number(values[name])`
  finite → that, else 0; `neg` → negation; `op` → `+ - * /` with `b === 0 ? 0 : a / b`,
  a non-finite result → 0; unknown node → 0; null ast → 0. Only an `op`
  result and a `var` read are made finite: a `num` or a `neg` node is
  returned as it is (309 nines evaluate to ∞, and `-` before them to -∞,
  while 309 nines `+ 1` is 0). -0 survives (`-0` and `0 * -1` give -0);
  `1 / -0` gives +0, as `b === 0` holds for -0. `values` is read by own
  key (C-179): `__proto__`, `constructor` or `toString` with no value
  of their own read 0.
- Precedence check: `-(reps + 2) / 2 - -3 * +.5` parses as
  `((-(reps + 2)) / 2) - ((-3) * 0.5)`.
- No web surface shows a parse message: every caller catches the error
  and drops it (`dataset.isValidExpr`, `inferRollupDimension`,
  `rollupAstsFor`, `rollupSeries`), and the rollup editor shows its own
  sentence (12 §10.5.3). The messages matter for parity tests only.

Swift: a `RollupAST` indirect enum and a `RollupParseError: Error, Equatable`
carrying the exact JS message. One guard the JS doesn't need: the JS
recurses until V8's stack runs out (about 3,200 brackets or 8,900 signs
in Node 22, varying with the JIT), a `RangeError` every caller catches;
in Swift a stack overflow is a crash, and a straight recursive port in a
debug build overflowed a 512 KB thread at 190 nested brackets. So `Rollup.parse` runs the descent on an
explicit stack (one frame per waiting JS call) and caps both the nesting
(`parseFactor` calls open at once) and the tree's depth (a leaf is 1) at
`Rollup.maxDepth`, 512: the `#rollup.expr` maxLength, the deepest a
512-byte expression reaches (`-` 511 times, then a name). Past it,
`RollupParseError(message: Rollup.tooDeepMessage)`,
`"Maximum call stack size exceeded"`, V8's message. The end of input is
checked before the cap, so 512 openers (`(`, `-` or `+`) give the JS's
`Unexpected end of expression`, and every input of 512 UTF-8 bytes or
fewer gives the JS's tree or the JS's message, U+FFFD for a lone
surrogate aside (the web editor caps input at 200 characters). `eval`,
`vars` and the tree's own `==`, hash and release recurse on that depth,
and so will step 15's `inferRollupDimension` and 08's walks over a tree:
each relies on the cap (00 §6.4 pitfall 80). Stack used at depth 512 on Linux, Swift 6.4.1 (baseline 9 KB):

| Operation | Debug | Release |
|---|---|---|
| `eval` | 283 KB | 61 KB or less |
| `vars` | 181 KB | 61 KB or less |
| `==` and hash | 167 KB | 61 KB or less |
| release (deinit) | 57 KB | 61 KB or less |
| `parse` | 57 KB | 61 KB or less |

So a 512 KB thread holds the deepest tree even in debug; a higher cap
would need an iterative `eval`.

### 2.9 `goalForm.js`

Constants (verbatim):

```js
export const PER_DAY = { day: 1, week: 7, month: 30.4, year: 365 }
export const GOAL_KIND_WORDS = {
  none: { short: 'No goal', long: 'No goal', blurb: 'Just keep a record' },
  streak: { short: 'Streak', long: 'Do it often', blurb: 'A streak: every day, or 3 times a week' },
  reach: { short: 'Reach', long: 'Reach an amount', blurb: 'Add it up to a target' },
  range: { short: 'Range', long: 'Stay in a range', blurb: 'Like 7 to 9 hours of sleep' },
  limit: { short: 'Limit', long: 'Stay under a limit', blurb: 'Like fewer than 2 coffees a day' },
}
export const GOAL_FORM_OPTIONS = {
  frequency: [{ id: 'daily', label: 'Day' }, { id: 'weekly', label: 'Week' }, { id: 'monthly', label: 'Month' }, { id: 'yearly', label: 'Year' }],
  aggregation: { latest: 'Latest', sum: 'Total', mean: 'Average' },
  meanPeriod: [{ id: 'day', label: 'Day' }, { id: 'week', label: 'Week' }, { id: 'month', label: 'Month' }, { id: 'rolling', label: 'Rolling' }],
  sumPeriod: [{ id: 'all', label: 'All time' }, { id: 'day', label: 'Day' }, { id: 'week', label: 'Week' }, { id: 'month', label: 'Month' }],
  direction: [{ id: 'increase', label: 'Up' }, { id: 'decrease', label: 'Down' }],
  scope: [{ id: 'current', label: 'This one' }, { id: 'overall', label: 'All time' }],
}
const BINDABLE = ['number', 'rating', 'duration', 'toggle']
```

- `goalKindsFor(substrate, inputMethod)`: project → `[]`; else
  `goalsForInput` (`GOALS_FOR_INPUT[`${substrate}:${inputMethod}`] ?? ['none']`).
- `reachAggFor(substrate, inputMethod)`: number → `REACH_AGG_FOR_INPUT[`number:${im}`] || ['latest','sum','mean']`;
  else `REACH_AGG_FOR_INPUT[substrate] || ['latest']` (list `['count']`, game
  `['count']`, time `['sum','mean']`, dataset `['latest','sum','mean']`).
- `defaultAgg(substrate, im, bounds)`: `bounds && aggs.includes('mean') ? 'mean' : aggs[0] || 'latest'`.
  Note list/game give `'count'` (not a real aggregation; the count branch of
  `goalFromForm` ignores it).
- Phase 8 helpers (private):
  ```
  workoutOf(tracker) = isWorkout(tracker)                                      // 09
      ? { sport: storedSportOf(tracker), plural: (sportOf(tracker) || WORKOUT_FALLBACK).plural } : null
      // Swift: Workout.isWorkout(s) ? (sport: Workout.storedSportOf(s), plural: Workout.sportEntry(of: s).plural) : nil,
      // s = the TrackerRef, or WorkoutSubject(substrate:holder:) for a draft's shape (C-183)
  capFirst(s) = s ? s[0].toUpperCase() + s.slice(1) : s
  measuredBinding(binding, fields, rollups, figure, workout = null):
      spec = { fields: fields || [], rollups: rollups || [], ...(workout ? { entryMode: 'workout', sport: workout.sport } : {}) }
      !isMeasured(spec, figure) → binding                                       // 07
      → { ...binding, unit: figureUnit(spec, { ...figure, owner: true }), figure }
  ```
  `spec` is a shape, not a record: the unit is the one its owner reads (the
  owner's system; a column's pin). A workout's carries its mode and sport so a
  swim's distance reads `m`/`yd` (09, 07 `units.SPORT_DISTANCE_UNITS`).
- `resolveBinding(goal, fields, rollups, tracker = null)`: no basis → null;
  count → `{ basis: 'count', key: null, scale: 0, unit: w ? w.plural : 'rows' }`
  (`w = workoutOf(tracker)`: "runs", "swims", "workouts" for an unknown
  sport); field → `measuredBinding({ basis, key, scale: f?.scale || 0, unit:
  f?.unit || '' }, fields, rollups, { field: key }, w)` (even when the field
  is missing); rollup → `measuredBinding({ basis, key, scale: 0, unit: '' },
  fields, rollups, { field: { rollup: key } }, w)`; other (`value`) → null. A
  measured binding gains `unit` (the owner's: `'kg'`, `'lb'`) and `figure`.
- `bindingOptions(fields, rollups, goalType, tracker = null)`: `reach` adds
  `{ id: 'count::', basis: 'count', key: null, label: w ? capFirst(w.plural) :
  'Row count', scale: 0, unit: w ? w.plural : 'rows' }` first ("Runs" /
  "runs"); each field of a BINDABLE type `measuredBinding({ id:
  `field:${key}`, ..., label: f.label || f.key }, ..., { field: key }, w)`; a
  workout returns here (no totals); else each rollup `measuredBinding({ id:
  `rollup:${key}`, scale: 0, unit: '' }, ..., { field: { rollup: key } })`.
  Key order of an option: `id, basis, key, label, scale, unit` then `figure`
  when measured.
  Swift (3.5): each of `resolveBinding` and `bindingOptions` has a
  `subject: WorkoutSubject?` form (C-183: a draft's shape, a record or a
  bare holder), which the `tracker: TrackerRef?` form wraps;
  `resolveBinding`'s `fields` and `rollups` default to `[]`.
- `bindingId(b)`: count → `'count::'`; with a basis → `${basis}:${key}`; else `''`.
- Raw reads (Swift). The form's fields are `String`s, so a stored word
  that isn't a string (`unit: 5`, `aggregation: 5`, `direction: 1`,
  `label: 5`) is carried as its `String()` and written back as a string.
  A binding's `scale` is an `Int`: a whole stored scale as it is, a
  fraction through `Scale.clamp`, anything else 0. So a column's scale
  2.5 binds at 2 and `'2'` at 0, and `goalFormSignature` prints `2` and
  `0` where the JS prints `2.5` and `2`; the stored figures agree, since
  `toStored` reads the scale the same way. A key is carried as text (a
  numeric column key is not matched by number); a null key binds none, so
  `bindingId` prints `field:undefined` where the JS prints `field:null`
  (accepted: the id is display-only, and a binding and its option still
  match); an absent label is `''` (JS undefined). Only a malformed foreign
  record reaches any of these.
- `goalContext({ type, substrate, inputMethod, scale = 0, unit = '', rating, binding, spec = null })`:
  `needsBinding = dataset && type && type !== 'none' && type !== 'streak'`;
  `bounds` = number rating with finite `Number(min)`/`Number(max)`;
  `scale = number ? scale : needsBinding ? binding?.scale || 0 : 0`;
  `basis`/`bindKey` only when `needsBinding`. Phase 8 (P8.1): `figure` =
  null for no goal and a streak; `{}` for a number; for a dataset bound to a
  field `binding.figure || { field: binding.key }`, to a rollup
  `binding.figure || { field: { rollup: binding.key } }`; a count binding
  none. `measured = !!spec && !!figure && isMeasured(spec, figure)`. `unit`
  = measured ? `figureUnit(spec, { ...figure, owner: true })` : (number ?
  unit : needsBinding ? binding?.unit || '' : ''). The context also carries
  `spec: spec || null`, `figure: measured ? figure : null`, `measured`, and,
  only when measured, `step = figureStep(spec, own)` and `decimals =
  figureDecimals(spec, own)` (`own = { ...figure, owner: true }`). `scale`
  stays the goal's stored scale; `unit`, `step` and `decimals` are display.
  `spec` is what the figures belong to (the draft's shape, 05
  `trackerForm.shapeOf`, or `{ fields, rollups }`).
- `figureText(scaled, ctx)` (private): not measured → `numStr(scaled,
  scale)`; null, `''` or non-finite → `''`; else `d = recordToDisplay(spec,
  fromStored(Number(scaled), scale), own)` and `String(d)` (`jsNumberString`:
  full precision, `'12.427423844746679'`; `''` when `d` is null).
  `storedFigure(text, ctx)` (private): not measured → `toStored(Number(text)
  || 0, scale)`; else `toStored(displayToRecord(spec, Number(text) || 0, own)
  ?? 0, scale)`.
- `isCountCtx(ctx) = ctx.basis === 'count' || list || game`;
  `isTimeCtx = time`; `numStr(scaled, scale) = scaled == null || '' ? '' : String(fromStored(Number(scaled), scale))`
  (`String` = `jsNumberString`).
- P9.2 and P9.3 helpers (private; D-30). `CHECKPOINT_NAME_MAX = 60`
  (exported) and `CHECKPOINT_NAME_BYTES = 300`, the lexicon's
  `#checkpoint.name`. `count`/`time` below are `isCountCtx(ctx)`/`isTimeCtx(ctx)`.
  ```
  storedDay(day, read, raw):                // the form's 'YYYY-MM-DD' → the stored stamp
      d = String(day || '').trim(); !d → undefined
      raw && d === read → raw                // a day left as read keeps its stored string (an older instant too)
      → dates.dayStamp(d)                    // its noon UTC; undefined for anything but a real 'YYYY-MM-DD'
  hoursText(secs) = String(Math.round((Number(secs) / 3600) * 100) / 100)   // a time figure as the form's hours
  formHours(f) = (Number(f?.targetHours) || 0) + (Number(f?.targetMinutes) || 0) / 60
  num(x) = x == null || String(x).trim() === '' ? NaN : Number(x)
  checkpointForms(g, ctx):                  // a stored goal's checkpoints → the form's rows
      list = Array.isArray(g?.checkpoints) ? g.checkpoints : []
      rows with c && Number.isFinite(Number(c.value)) only, in stored order:
      read = count ? String(Math.floor(Number(c.value))) : time ? hoursText(c.value) : figureText(c.value, ctx)
      date = stampDay(c.date)
      → { value: read, read, stored: Number(c.value), date, dateRead: date,
          dateStored: typeof c.date === 'string' ? c.date : '', name: typeof c.name === 'string' ? c.name : '' }
  checkpointsFromForm(rows, ctx, direction):   // the form's rows → the stored #checkpoints
      for c of rows || []:
         text = String(c?.value ?? '').trim(); text === '' || !finite(Number(text)) → skipped
         kept = c.stored != null && finite(Number(c.stored)) && text === c.read     // left as read: its stored number
         value = kept ? Number(c.stored) : count ? max(0, floor(Number(text)))
               : time ? max(0, Math.round(Number(text) * 3600)) : storedFigure(text, ctx)
         row = { value }; date = storedDay(c.date, c.dateRead, c.dateStored); date → row.date
         name = clampText(String(c.name ?? '').trim(), 60, 300).trim(); name → row.name   // graphemes, UTF-8 bytes
      → goalPace.orderCheckpoints(out, direction).slice(0, goalPace.MAX_CHECKPOINTS)   // on the way to the target, at most 12
  formTracker(ctx) = { substrate: ctx.substrate, value: { ...(ctx.spec || {}), inputMethod: ctx.inputMethod } }
  keptShape(f):                             // what the stored reach said that the form doesn't edit, while it reads the same
      k = f.reachKept; !k || (f.aggregation || '') !== k.aggregation → null
      k.aggregation === 'sum' && (f.sumPeriod || 'all') !== k.sumPeriod → null
      k.aggregation === 'mean' && (f.period || 'all') !== k.period → null
      → k
  reachShape(f, ctx):                       // a reach's shape, its figures left out
      g = { type: 'reach', ...bind }; count → g.basis = 'count'; → g
      g.aggregation = f.aggregation || defaultAgg(substrate, inputMethod, bounds || null)
      g.direction = f.direction || 'increase'
      mean → f.period && f.period !== 'all' → g.scope = f.scope || 'current'; g.period = f.period
                 g.period === 'rolling' → g.rollingWindowDays = max(1, floor(Number(f.rollingWindowDays) || 7))
             (an average "in all", no period, writes neither scope nor period)
      sum && f.sumPeriod && f.sumPeriod !== 'all' → g.period = f.sumPeriod; g.scope = 'current'
      kept = keptShape(f); kept?.cadence → g.cadence = { ...kept.cadence }
      kept && g.aggregation === 'latest' && kept.latestPeriod → g.period = kept.latestPeriod
      → g
  withFigures(shape, figures):              // the figures inserted after `direction`, else `key`, else `basis`, else `type`
  ```
  `bind` is `goalFromForm`'s (below). `goalPace.orderCheckpoints`,
  `MAX_CHECKPOINTS` (12) and `buildsOverTime` are 2.21's (2.21.1,
  2.21.2, 2.21.4).
  `Number(null)` is 0, so a stored row whose `value` is `null` is kept (read
  `''` on an amount, free text or measured, and dropped on save; `'0'` in a
  count or a time tracker's hours, saved as 0), while a missing `value` is
  dropped; Swift reads the row's raw `value` to tell the two apart.
- P9.2 and P9.3 exports (D-30), the form's By when, Checkpoints and Counts:
  ```
  formBuilds(form, ctx) = ctx?.type === 'reach' && goalPace.buildsOverTime(formTracker(ctx), reachShape(form || {}, ctx))
  formCanCountFrom(form, ctx) = formBuilds(form, ctx)
      && (count || (form?.aggregation || defaultAgg(substrate, inputMethod, bounds || null)) === 'sum')
  formCountsFrom(form, ctx) = formCanCountFrom(form, ctx) && form?.countFrom === 'start'      // P9.3
  formStartDay(form, now = new Date()) = form?.startDate || (form?.planned ? '' : dayKey(now))
      // a plan from before starts were stamped reads '' (the tracker's own start); no plan yet: today
  checkpointIssues(form, ctx, { now = new Date(), detail = false } = {}):
      down = !count && form?.direction === 'decrease'
      target = time ? formHours(form) : num(form?.targetValue)
      list = (form?.checkpoints || []).map(c => ({ value: finite(num(c?.value)) ? num(c.value) : null, date: c?.date || '' }))
      out = goalPace.checkpointIssuesFor(list, { target, down, deadline: String(form?.deadline || ''), startDay: formStartDay(form, now) })
      → detail ? out : out.map(x => x.issue)   // 'past' | 'late' | 'early' | 'order' | ''; detail: { issue, prior }
  markedCheckpoints(form, ctx, opts) = checkpointIssues(form, ctx, opts).filter(Boolean).length
  nextCheckpoint(form, ctx, { decimals = 0, current = null } = {}):
      down = !count && form?.direction === 'decrease'
      target = time ? formHours(form) : Number(form?.targetValue) || 0
      places = count || time ? 0 : max(0, decimals); step = 10 ** -places; k = 10 ** places
      short(n) = finite(n) && (down ? n > target : n < target)
      known = [...(form?.checkpoints || []).map(c => num(c?.value)), num(current), num(form?.startValue)].filter(short)
      from = known.length ? (down ? min : max)(known) : down ? target * 1.1 : 0
      down && !(from > target) → from = target + 10 * step
      v = Math.round((from + (target - from) / 2) * k) / k
      down ? v <= target : v >= target → v = Math.round((down ? target + step : target - step) * k) / k
      !down && v < 0 → v = 0
      → { value: String(v), read: '', stored: null, date: '', dateRead: '', dateStored: '', name: '' }
  ```
  On a number amount, target `'24'` with a checkpoint at `'12'`,
  `nextCheckpoint(form, ctx, { decimals: 1 })` is `'18'` (halfway from 12);
  a checkpoint `'30'` reads `past`, and `'5'` dated after the deadline
  `late` (5.14 has the bench's rows).
  Swift: `checkpointIssues` has no `detail` flag; it returns the `{ issue,
  prior }` list (`[GoalPace.CheckpointIssue]`, 3.5), and a caller that
  wants the words alone maps `.issue`. `formStartDay` and
  `checkpointIssues` take `now` with no default (C-31). A row's `stored`
  is `Number(c.value)` as a `Double?`, so a stored fraction (3.9) is kept
  as read. `MAX_CHECKPOINTS` is `GoalPace.maxCheckpoints`.
  `nextCheckpoint`'s `10 ** -places` is V8's value, one ulp off the
  nearest double at places 4, 5, 17, 20 and 21 (`10 ** -4` is
  `0.00009999999999999999`; 00 §6.4 pitfall 60); Swift reads V8's values from a table for
  places 0 to 22 (`1 / 10^p` at the others) and `pow` beyond. The app
  passes 2 places at most.
- `goalFormFrom(goal, ctx)`: `g = goal && goal.type === ctx.type ? goal : {}`
  (a goal of another type is read as `{}`, so the form is still fully built,
  from the defaults below; the function never returns `{}`); `secs` (time,
  target present) = `max(0, floor(Number(target)) || 0)`;
  ```
  targetHours = secs != null ? String(floor(secs / 3600)) : ''
  targetMinutes = secs != null ? String(floor((secs % 3600) / 60)) : ''
  frequency = cadence.frequency || 'daily'
  timesPerPeriod = cadence.timesPerPeriod ? String(it) : '1'
  rate = cadence.rate ? String(it) : ''
  aggregation = g.aggregation || defaultAgg(substrate, inputMethod, bounds)
  direction = g.direction || (type === 'limit' ? 'decrease' : 'increase')
  targetValue = type === 'reach' && g.basis === 'count' ? (target == null ? '' : String(target))
                : figureText(target, ctx) || (bounds && type === 'reach' ? String(bounds.max) : '')
  startValue = figureText(g.startValue, ctx)
  min = figureText(g.min, ctx) || (bounds && type === 'range' ? String(bounds.min) : ''); max likewise with bounds.max
  deadline = stampDay(g.deadline); deadlineRead = deadline                 // P9.2: a day key or ''
  deadlineStored = typeof g.deadline === 'string' ? g.deadline : ''
  startDate = stampDay(g.startDate); startRead = startDate
  startStored = typeof g.startDate === 'string' ? g.startDate : ''
  planned = type === 'reach' && (!!deadline || checkpoints.length > 0)    // the goal as read had a plan: its start is kept, never re-stamped
  countFrom = g.countFrom === 'start' ? 'start' : 'all'                    // P9.3
  checkpoints = checkpointForms(g, ctx)                                     // (worked out before `planned`)
  reachKept = type === 'reach' && g.basis !== 'count' && (g.cadence || (aggregation === 'latest' && g.period))
    ? { aggregation, sumPeriod: g.period || 'all', period: g.period || 'all', cadence: g.cadence ? { ...g.cadence } : null,
        latestPeriod: aggregation === 'latest' ? g.period || '' : '' }
    : null                                                                  // P9.3: what the form doesn't edit (keptShape)
  scope = g.scope || 'current'
  period = g.period || (g.aggregation === 'mean' ? 'all' : 'week')        // an average with no period is "in all"
  sumPeriod = g.aggregation === 'sum' ? g.period || 'all'
            : g.aggregation === 'mean' && ['day', 'week', 'month'].includes(g.period) ? g.period   // an average's period carries to a total
            : time ? 'week' : 'all'                                         // a time tracker's total starts weekly
  rollingWindowDays = g.rollingWindowDays ? String(it) : '7'
  ```
  (A time form's `targetValue` is `numStr(seconds, 0)`, unused by the time
  path.)
- `goalFromForm(form, ctx, prev = null)`:
  ```
  seed = ctx.measured && prev?.type === type ? goalFormFrom(prev, ctx) : null
  stored(k) = seed && prev[k] != null && finite(Number(prev[k])) && String(f[k] ?? '') === seed[k]
              ? Number(prev[k])                      // untouched: the stored number, never re-converted
              : storedFigure(f[k], ctx)
  streak → cadence = { frequency: f.frequency || 'daily' }
           times = max(1, floor(Number(f.timesPerPeriod) || 1)); times > 1 → cadence.timesPerPeriod = times
           rate = clamp(floor(Number(f.rate) || 0), 0, 100); rate > 0 → cadence.rate = rate
           → { type: 'streak', cadence }                        // no basis written
  bind = basis ? { basis, ...(bindKey ? { key: bindKey } : {}) } : {}
  reach  → figures = count ctx ? { targetValue: max(0, floor(Number(f.targetValue) || 0)) }
                    : { targetValue: time ? hmsToSeconds({ hours: f.targetHours, minutes: f.targetMinutes }) : stored('targetValue'),
                        ...(!time && String(f.startValue ?? '').trim() !== '' ? { startValue: stored('startValue') } : {}) }
           g = withFigures(reachShape(f, ctx), figures)        // the figures after `direction` (a count's after `basis`/`key`)
           formBuilds(f, ctx) →                                 // P9.2: only a reach that builds over time (D-30)
             deadline = storedDay(f.deadline, f.deadlineRead, f.deadlineStored); deadline → g.deadline
             cps = checkpointsFromForm(f.checkpoints, ctx, g.direction); cps.length → g.checkpoints = cps   // dated or not, with or without a deadline
             counted = formCountsFrom(f, ctx); counted → g.countFrom = 'start'                              // P9.3: Counts: From a date
             start = storedDay(f.startDate, f.startRead, f.startStored)
             (deadline || cps.length || counted) && start → g.startDate = start
  range  → { type: 'range', ...bind, min: stored('min'), max: stored('max') }
  limit  → { type: 'limit', ...bind, targetValue: time ? hms : stored('targetValue'), direction: 'decrease', cadence: { frequency: f.frequency || 'daily' } }
  other  → { type }
  ```
  For free text `stored(k)` is `toStored(Number(f[k]) || 0, scale)` exactly
  as before. For a measured goal the round trip is exact when nothing was
  typed: 20 km read on imperial is `'12.427423844746679'` and writes back
  `20000000`, not a re-converted 12.43 mi. The caller (12's goal form hook)
  passes the goal it read the form from, or the one it last emitted.
  A checkpoint's figure keeps its stored number the same way, row by row
  (`read`, `stored`), for free text too; a time one is typed in hours
  (`hoursText`, two places) and stored as whole seconds.
  **Key order** of the produced object: as written above (`type`, then
  `basis`/`key`, then fields in assignment order; a reach's figures
  placed by `withFigures`, then `deadline`, `checkpoints`, `countFrom`,
  `startDate`). That is the web's in-memory order, which
  `check-tracker-form`'s `Object.keys` rows read; no record keeps it. A
  `Goal` is an unordered `JSONObject` (C-33; 00 §3.1b names the only
  order-sensitive paths), and the PDS re-encodes a record as DAG-CBOR,
  whose map keys are in canonical order (01 §4.2), so the order a client
  sends reaches neither a stored byte nor a CID. Swift's `goalFrom` keeps
  no order, `withFigures`' placement included; tests compare by value.
  Figures as the JSON holds them (Swift): a whole figure up to 2^53 is an
  `.int`, any other a `.double`; a figure past `Int`, or one that isn't
  finite, keeps the JS's double (`'1e22'` at scale 3 writes `1e+25`), and
  NaN and ±Infinity encode as null, as `JSON.stringify` writes them. A
  time target is worked out on doubles, as `hmsToSeconds` does
  (`DurationText.hmsToSeconds` answers 0 past `Int`).
  `rollingWindowDays: '0'` → `Number('0') || 7` → 7. A reach in a time ctx
  with `aggregation` unset uses `defaultAgg('time', 'clock')` = `'sum'`.
  Dates (P9.2): the form holds day keys. A stored date is read through
  `dates.stampDay` and written through `dates.dayStamp` (its noon UTC),
  unless the day is the one read, which keeps its stored string (a
  deadline written as local midnight before P9.2 stays as it is until its
  day is changed). So deadline `'2026-10-31'` writes
  `'2026-10-31T12:00:00.000Z'` and `'31/10/2026'` writes no key. A reach
  that doesn't build over time (an average, a total over a period) writes
  no `deadline`, `checkpoints`, `countFrom` or `startDate`, whatever the
  form holds. `startDate` is written only beside one of the other three.
- `goalFormSignature(ctx)` = `${type}|${basis || ''}|${bindKey || ''}|${scale || 0}`,
  plus `|${ctx.unit}` when `ctx.measured` (a new pin or system reads the same
  target in other numbers, so the form re-initialises; typing a free-text
  unit changes no figure and never re-inits).
- `goalTargetSpan(form, ctx)`: `cur = count ? floor(Number(target) || 0) : toStored(Number(target) || 0, scale)`;
  bounds → `{ min: toStored(bounds.min, scale), max: toStored(bounds.max, scale) }`;
  else `ten = count ? 100 : toStored(10, scale)`;
  `{ min: 0, max: max(cur > 0 ? cur * 2 : ten, count ? 10 : toStored(1, scale)) }`.
  Swift's `targetSpan` returns `(min: Int, max: Int)`: a figure past
  `Int` holds at `Int.max` (or `Int.min`), and NaN is 0. At scale 3 the
  JS gives `max` `2e+24` for `'1e21'`, `2e+303` for `'1e300'` and
  `Infinity` for `'Infinity'`; Swift gives `Int.max` for each. A picker
  never spans such a figure.
- `goalFormPace(form, ctx)`: only reach, agg `sum` (form's, else default),
  `sumPeriod` set and not `all`, not time, not count; `perDay =
  Number(target) / (PER_DAY[sumPeriod] || 1)`; positive finite → measured:
  `` `That is ${formatNumberIn(perDay, ctx.unit)} ${ctx.unit} a day.` `` (07
  `units.formatNumberIn`: the unit's places, "That is 2.86 km a day.",
  "That is 1.78 mi a day."); else
  `` `That is ${formatNum(Math.round(perDay * 10) / 10)}${unit ? ` ${unit}` : ''} a day.` ``,
  the unit of a connected count beside 1 in its singular (`unitFor`, 05
  §2.21.2: "That is 1 post a day."), as `goalWords`' is ("1 post a week, in
  total")
- `goalFormDuration(form)`: `secs = hmsToSeconds(...)`; `> 0` →
  `` `That is ${formatDurationPadded(secs)}.` `` else `''`.

**Not this file's: the steppers' helpers.** The Goal section's screen
file, `screens/tracker/settings/GoalFields.jsx`, exports three helpers
that `goalForm.js` doesn't have: `fmt(v)` (a stepper's figure,
`formatNum(Math.round(Number(v) * 1000) / 1000)`: "1,250", "5.25"),
`nudges(step, unit)` (`{ lessLabel, moreLabel }`, one step in its own
number, "1 glass less", "0.5 km more", through the file's private
`singular`) and `measuredStepper(ctx)` (a measured context's `{ step,
decimals, format }`, `format` being 07's `formatNumberIn(v, ctx.unit, {
trim: true })`; null when `ctx.measured` is false). The file's own
steppers (the amount, the range, `planLook`'s checkpoint) and the
Metrics editor (`MetricsEditor.jsx`) call them; no util does. By 00
§4.1 they are 12's: TrackerKit `Util/Goals/GoalFormState.swift` (owner
12, 12 §13), beside `planLook` and `currentFigure`, as
C-204 keeps a screen file's helpers in TrackerKit under 12.
`GoalFormModel` (3.5) holds none of them; they read its `GoalContext`
and `JSFormat.formatNum`. The file's other helpers (`startGoal`,
`startOn`, `readsAs`, `TIME_HOURS`, `MOVING_HOURS`) are 12's on the same
rule, and this spec specifies none of them.

### 2.10 `goalText.js`

#### 2.10.1 `goalLine(goal, scale = 0, substrate = '')` (the spec grammar)

```
no goal or no type → 'none'
b = basisWords(goal): no basis or 'value' → ''; 'count' → 'count '; else `${basis} ${key || ''} `.replace(/\s+/g, ' ')
fig(n) = substrate === 'time' ? formatDurationPadded(max(0, round(n))) : num6(fromStored(n, scale))
num6(n) = finite ? String(Math.round(n * 1e6) / 1e6) : '0'
streak → ['streak', frequency || 'daily', timesPerPeriod > 1 ? `×${n}` : -, rate > 0 ? `${rate}%` : -].join(' ')
range  → `range ${b}${fig(min ?? 0)}-${fig(max ?? 0)}`
limit  → `limit ${b}${fig(targetValue ?? 0)} ${cadence.frequency || 'daily'}`.trim()
reach  → [`reach ${b}${fig(targetValue ?? 0)}`.trim(), aggregation, direction 'decrease' ? 'down',
          startValue != null ? `from ${fig(startValue)}`, deadline ? `by ${stampDay(deadline) || String(deadline).slice(0, 10)}`,
          period ? `per ${period === 'rolling' ? `${rollingWindowDays || 7}d` : period}`, scope 'overall' ? 'overall'].join(' ')
```

`×` is U+00D7. `utils/spec.js#parseSpec` (out of scope) reads this back; the
time figures (`30m`, `2h 15m`, `1h 06m`) must round-trip.
The deadline reads through `dates.stampDay` (P9.2, 2.12.1: a day stamp's
date, an older instant's local day), as every goal date reader does.

#### 2.10.2 Words tables (verbatim)

```js
const KIND_WORD = { number: 'Number', time: 'Time', list: 'List', dataset: 'Dataset', game: 'Game', project: 'Project' }
export const INPUT_WORDS = { toggle: 'yes or no', counter: 'a count', value: 'an amount', rating: 'a rating', timer: 'an amount',
  clock: 'a timer', note: 'a line', composer: 'a page', choice: 'pick a word', form: 'rows of fields', scorecard: 'a game or match' }
const CADENCE_WORD = { daily: 'a day', weekly: 'a week', monthly: 'a month', yearly: 'a year' }
const SCOPE_WORD = { day: 'a day', week: 'a week', month: 'a month', year: 'a year' }
const PERIOD_WORD = { daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' }
const PERIOD_EVERY = { day: 'every day', week: 'every week', month: 'every month', rolling: 'over a rolling window' }
const AGG_WORD = { latest: 'latest', sum: 'in total', mean: 'on average' }
const PER_DAY = { day: 1, week: 7, month: 30.4, year: 365 }
```

#### 2.10.3 `runOut(targetDate, now)`

`end = new Date(targetDate)`; invalid → `''`; `days = Math.round((end - now) / 864e5)`;
`< 0` → `${-days} day(s) over`; 0 → `due today`; `< 14` → `${days} day(s) left`;
else `${Math.round(days / 7)} weeks left`.

Swift's is `runOut(_:now:cal:)` (3.5): `cal` reads a local date-time with
no offset, as `new Date(targetDate)` does (01's `JSDate.parse`). An
internal `runOut(raw:now:cal:)` reads a stored value that isn't a string
as the JS does: a falsy one is `''` (`!targetDate`), any other `new
Date(x)` (a number as a time value); `specLine` passes a project's
`targetDate` to it as stored.

#### 2.10.4 `goalClause`, `specLine`

`goalClause(tracker)`: no goal type → null. `time = substrate === 'time'`,
`scale = number ? v.scale || 0 : 0`, `unit = time ? '' : v.unit || ''`,
`freq = cadence.frequency || 'daily'`,
`measured = !time && !!goalFigureOpts(tracker, g)` (07 `figureHelpers`),
`amount(raw) = measured ? goalFigure(tracker, g, raw, { trim: true }) : time ? formatDurationPadded(fromStored(raw, scale)) : `${fmtShort(r, scale)}${unit ? ` ${unit}` : ''}``
(07 `figureHelpers.goalFigure`: the stored figure at the goal's scale, in
the reader's units, trailing zeros trimmed: "goal 20 km a week", "goal
12.43 mi a week").

```
streak → times > 1 ? `goal ${times} times a ${PERIOD_WORD[freq] || 'day'}` : `goal every ${PERIOD_WORD[freq] || 'day'}`
range  → `goal ${amount(min ?? 0)} to ${amount(max ?? 0)}`
limit  → `goal under ${amount(target ?? 0)} ${CADENCE_WORD[freq] || 'a day'}`
reach  → count = basis === 'count' || list || game
         agg = count ? 'sum' : aggregation || 'latest'
         head = `goal ${count ? countText(target, tracker) : amount(target ?? 0)}`     // P9.2: a count in its nouns
         span = goalSpan(tracker, g, agg); dated(w) = span ? `${w} ${span}` : w       // P9.2, D-30
         latest → dated(head)
         scope 'current' && SCOPE_WORD[period] → `${head} ${SCOPE_WORD[period]}`
         cadence.frequency set → `${head} ${CADENCE_WORD[freq] || 'a day'}`
         countFromDay(g, agg, tracker) → dated(head)                                    // P9.3: "since 1 Jan", no "in all"
         else → dated(`${head} ${agg === 'mean' ? 'on average' : 'in all'}`)
```

(The local `fmtShort` here is the same rule as `readings.fmtShort`.)

The P9.2 helpers (exported; D-30):

```
countNouns(t): sub = substrateOf(t); input = t?.value?.inputMethod ?? t?.inputMethod      // a tracker or a shape
   list    → input choice ? {pick, picks} : composer ? {entry, entries} : {note, notes}
   game    → {match, matches}
   dataset → sp = sportOf(t) (09) ? { one: sp.noun, many: sp.plural } : {row, rows}
   else    → {entry, entries}
countText(n, t) = k = max(0, floor(Number(n) || 0)); `${formatNum(k)} ${k === 1 ? one : many}`   // "24 notes", "1 match"; Swift takes locale:
goalSpan(tracker, g, agg, now = new Date()):
   !g || !goalPace.buildsOverTime(tracker, g) → ''
   by = stampDay(g.deadline); from = goals.countFromDay(g, agg, tracker)
   from && by → `from ${dayText(from, now)} to ${dayText(by, now)}`; from → `since ${dayText(from, now)}`
   by → `by ${dayText(by, now)}`; else ''
```

`goalPace.buildsOverTime` (2.21.2) and `goalPace.dayText(day, now)`
(2.21.9: "Dec 31" in the reader's locale, `{ month: 'short', day:
'numeric' }`, with the year when it is not `now`'s) are 2.21's.
`goalClause` calls `goalSpan` without `now`, so its year reads the real
clock in JS; Swift's `goalClause(_:now:)` and `specLine` pass the
caller's `now` (3.5; nothing defaults it, C-31), the same words on any
day of the clock's year. "goal 24 books in all by Dec 31" (a total in all
with By when), "goal 24 books from Jan 1 to Dec 31" (counting from its
start), "goal 30 notes since Nov 1" (a journal's count from its start,
no By when; en-US, `now` in 2026; 5.14).

`specLine(tracker, { goal = true, now })`: parts `[KIND_WORD[substrate] ||
'Tracker']`; input method words for non-projects (`INPUT_WORDS[m] ||
lowercased m`); list → vocabulary (truthy) joined `, ` or the first 3 + `and
${n - 3} more`; project → `due ${localized { day: 'numeric', month: 'short' }}`
then `runOut` when non-empty; number rating → `${min} to ${max}` (defaults 1,
5); a measured number (07 `figures.isMeasured`) → `figureUnit(tracker)` (the
reader's unit: "Number · an amount · mi"); number with a unit → the unit;
then the goal clause; joined with ` · `.
(`null` tracker → `''`.)
"lowercased m" is the JS's `String(m).toLowerCase()`, which applies
Final_Sigma: `'ΣΑΣ'` reads `σας` ("Game · σας"), where Swift's
`lowercased()` gives `σασ`. Swift's is GoalText's internal `jsLowerCase`
(3.5; 00 §6.4 pitfall 81). The project's date is DateWords' `.dayMonthShort` (the
JS's `{ day: 'numeric', month: 'short' }`, which prints as
`.monthDayShort` does in en-US: "due Oct 18"), read through `new
Date(targetDate)` with GoalText's `cal` (2.10.3).

#### 2.10.5 `goalWords`, `readTarget`

Out-of-scope helpers used here (port them in the same pass, they are tiny):

```js
goalScaleOf(v, goal) = goal?.basis === 'field' && goal.key ? (fields.find(key)?.scale || 0)
                     : goal?.basis === 'count' || goal?.basis === 'rollup' ? 0 : v?.scale || 0
goalMeasure(tracker, entries, goal).unit:
   time → ''; list → 'items'; game → 'games'
   dataset: field → measured ? figureUnit(tracker, { field: key }) : f.unit || '' (missing field → '')
            rollup → measured ? figureUnit(tracker, { field: { rollup: key } }) : '' (missing rollup → ''); else 'rows'
   other → measured ? figureUnit(tracker, {}) : v.unit || ''        // any basis, a count's too
```

`measured` is 07's `isMeasured(tracker, figure)` over those opts, and
`figureUnit` the reader's unit (`km` or `mi` for a measured amount, `kg`
or `lb` for a column or a total). Only `.unit` is ported here; the rest
of `goalMeasure` (`points`, `scale`, `fmt`) is 05's
`TrackerSettings.goalMeasure`. Swift: `GoalText.goalScaleOf(_:_:)`
returns an `Int`, clamped as `fromStored` reads it (07's
`FigureHelpers.goalStoredScale`; the JS returns the raw `"1"` or `9`), and
`GoalText.goalUnit(_:_:viewer:)` is `goalMeasure(...).unit` in `viewer`'s
units. A count goal (`basis: 'count'`) on a measured number tracker
therefore reads its unit: `goalWords` prints `Reach 20 km` (metric) or
`Reach 20 mi` (imperial), as the web does; only a foreign record makes
one (5.14). It is a web fault that only the benches reach, and it was left
([web-faults.md](../web-faults.md), "Looked at and left out").

`goalWords(tracker, goal = tracker.value.goal)` (an explicit `null` is "no
goal"; `undefined` reads the tracker's own):

```
no goal or no type → 'No goal, just a record'
amount(raw): measured (!time && goalFigureOpts(tracker, g)) → goalFigure(tracker, g, raw, { trim: true })
             r = fromStored(raw, goalScaleOf); time → formatDurationPadded(round(r))
             else n = formatNum(Math.round(r * 100) / 100) → unit ? `${n} ${unit}` : n
streak → head = times > 1 ? `Streak · ${times} times ${CADENCE_WORD[freq] || 'a day'}` : `Streak · every ${PERIOD_WORD[freq] || 'day'}`
         rate > 0 → `${head} · ${rate}% forgiving`
range  → `Between ${amount(min ?? 0)} and ${amount(max ?? 0)}`
limit  → `Under ${amount(target ?? 0)} ${CADENCE_WORD[freq] || 'a day'}`
reach  → [`${direction === 'decrease' ? 'Down to' : 'Reach'} ${amount(target ?? 0)}`,
          AGG_WORD[aggregation], PERIOD_EVERY[period],
          from = countFromDay(g, basis === 'count' || list || game ? 'sum' : aggregation || 'latest', tracker) → `from ${dayText(from)}`,   // P9.3
          stampDay(deadline) → `by ${dayText(stampDay(deadline))}`].join(' · ')                                                          // P9.2
```

P9.2 (#177): the dates read through `dates.stampDay` and print through
`goalPace.dayText` (2.21.9; no `now`, so the year shows by the real clock
in JS; Swift's `goalWords(_:goal:now:)` takes the caller's, 3.5); a
deadline `stampDay` can't read prints nothing. "Reach 24 books · in total
· from Jan 1 · by Dec 31" (a total counting from its start; en-US, `now`
in 2026; 5.14).

`readTarget(fmt, unit, value)`: null value → `''`; `unit ? `${fmt(v)} ${unit}` : fmt(v)`.

### 2.11 `readings.js`

#### 2.11.1 Number voices

```js
fmtReal(n, scale = 0) = n == null || !Number.isFinite(Number(n)) ? '' : scale > 0 ? formatFixed(Number(n), Math.min(scale, 3)) : formatNum(Number(n))
fmtShort(n, scale = 0) = scale > 0 && n != null && Number.isFinite(Number(n)) ? formatFixed(n, Math.min(scale, 3), { trim: true }) : fmtReal(n, scale)
```

Gotchas: `fmtReal` with scale > 0 has **no** thousands separator
(`1234.5` at scale 1 → `"1234.5"`); at scale 0 it groups (`"1,250"`). Scale
above 3 prints 3 decimals. The decimal sign is the reader's ("1234,5" in
de-DE). `fmtShort` drops the zeros at the end of the decimals and nothing of a
whole number: `fmtShort(1000, 0)` is "1.000" in de-DE (it once came out "1",
I-28). In Swift the static `fmtReal(_:scale:trim:locale:viewer:)` and
`fmtShort(_:scale:locale:viewer:)` print a figure at places in the viewer's
locale and a whole one in `locale`; a post passes the same for both.

#### 2.11.2 Helpers

- `periodBounds(period, date, now)`: `d` = Date or `parseDayKey(date ||
  dayKey(now))`; weekly → the week window's first and last keys; monthly →
  the 1st and `new Date(y, m + 1, 0)`; yearly → `${y}-01-01`/`${y}-12-31`;
  else `[key, key]`.
- `scopeWord(period, date, now)`: same period start as now →
  `PERIOD_THIS[period] || 'today'`; else `that ${PERIOD_LABEL[period] || 'day'}`.
- `ratingWord(tracker, value)` (private here, differs from checkinFlow's):
  `labels[Math.round(value) - min] || ''` (min default 1).
- `firstWords(text, max = 18)`: collapse whitespace; longer → `slice(0, max - 1) + '…'`
  (no `trimEnd`, unlike checkinFlow's).
- `between(entries, from, to)`: dated entries with `from <= date <= to`.

#### 2.11.3 `trackerReading(tracker, entries, now, ctx)`

`auto = number && connection.collection ? ' · auto' : ''`; `week =
weekWindow(now, now)`; `thisWeek = between(Mon, Sun)`.

| case | text |
|---|---|
| time | `${formatDurationPadded(sum seconds this week)} this week${auto}` |
| list | `${n} note(s) this week${auto}` |
| dataset | `${distinct days this week} session(s) this week${auto}` |
| game | `${thisWeek.length} played · ${wins this week} won${auto}` |
| project | `${done} of ${total} steps` (`projectSteps(tracker, ctx, 'readings.trackerReading')`) |
| number counter | `target = paceFor(t)`; `n = today's real or 0`; target ? `${fmtReal(n)} of ${fmtShort(target)} today${auto}` : `${fmtReal(n)} today${auto}` |
| number toggle | period = habitPeriod; scope = `PERIOD_THIS[period] \|\| 'today'`; within = entries in that period; kept = value > 0; `of = goal.type === 'streak' ? habitTarget(t) : within.length`; `!of` → `Not done yet ${scope}${auto}`; `kept > of` → `${kept} done ${scope}${auto}`; else `${kept} of ${of} done ${scope}${auto}` (since 80b1978: out of the times a streak asks for, else the days answered, never "0 of 0") |
| number rating | today logged → `${word ? `${word} · ` : ''}${fmtReal(today)}${auto}` else `Not rated today${auto}` |
| number, reach goal with target | `${measuredOf(t, status.current ?? 0, target) ?? withUnit(`${fmtReal(status.current ?? 0)} of ${fmtShort(target)}`, unit)}${auto}` (`deriveGoalStatus(..., { now })`; measured "14.10 of 20 km") |
| number, logged today | `${measuredFigure(t, today) ?? withUnit(fmtReal(today), unit)} today${auto}` ("71.4 kg today") |
| number, else | `${measuredFigure(t, sum) ?? withUnit(fmtReal(sum this week), unit)} this week${auto}` ("14.10 km this week") |

`input = inputMethodOf(t) || 'value'`; `todayReal` from `valuesByDate` (the
last entry of today); `withUnit(s, unit) = `${s}${unit ? ` ${unit}` : ''}``.

**Measured trackers (P8.1).** Every `measured… ?? old` above and below is
07's: `figureHelpers.measuredOf(t, current, target)` ("14.10 of 20 km":
current at the unit's places, target trimmed, one unit) and
`figures.measuredFigure(t, real, opts)` / `measuredFigureStored(t, stored,
opts)` return null for a free-text tracker, so free text reads exactly as
before (Run with `unit: 'km'`: "14.1 of 20 km" on either system). A
measured tracker's figures read in the viewer's system; the owner's pin
reads for the owner only (someone else on metric reads a mi-pinned Run as
"14.10 of 20 km"). Computation stays on record numbers. A connected
tracker never measures (07 `measureRecord.cleanMeasure`).

#### 2.11.4 `runningTotal(tracker, entries, date, now, ctx)` → `{ text, cadence }`

`period = habitPeriod`, `cadence = PERIOD_LABEL[period] || 'day'`,
`word = scopeWord(period, date, now)`, `within = between(periodBounds(period, date, now))`.

| case | text |
|---|---|
| time | `${formatDurationPadded(sum)} ${word}` |
| list | `${n} note(s) ${word}` |
| dataset | `${n} row(s) ${word}` |
| game | `${n} played ${word}` |
| project | `${done} of ${total} steps` |
| rating | `''` |
| toggle | `${kept} of ${within.length \|\| kept} done ${word}` where `kept` = number of in-period entries whose real value is `> 0` (non-finite values dropped first) |
| reach with a target | `${fmtReal(cur)} of ${fmtShort(target)} ${word}` where `cur` = latest (last value or 0), mean (or 0) or sum, by `goal.aggregation` (no aggregation → sum); measured → `${measuredFigure(t, cur, { bare: true })} of ${measuredFigure(t, target, { trim: true, bare: true })} ${word}` ("14.10 of 20 this week": unitless, as before) |
| else | measured → `${measuredFigure(t, cur)} ${word}` ("5.23 km today"); else `${withUnit(fmtReal(cur), unit)} ${word}` |

#### 2.11.5 Other readers

- `entryText(tracker, item)`: milestone → `item.title || 'Step done'`; time →
  `formatDurationPadded(value)`; list → `firstWords(title || note || choice || 'A note', 28)`;
  dataset → the first field value with `text` or `choice` → `firstWords(..., 24)`,
  else `'A row'`; game → `RESULT_WORD[result] || result` or `'A match'`;
  number: toggle `Done`/`Not done`; rating `${word ? `${word} · ` : ''}${fmtReal(real, scale)}`;
  else `measuredFigureStored(tracker, item.value) ?? withUnit(fmtReal(real, item.scale), item.unit)`
  ("6.10 km").
- `notYetToday(trackers, entriesByTracker, now)`: not archived, not project,
  no entry today → `{ uri, name: name || 'Untitled', label: color || null }`.
- `soloFigure(tracker, entries, now, liveSeconds = 0, ctx)`:
  time → `secs = today + max(0, liveSeconds)`; 0 → null; `{ fig: formatDurationPadded, sub: 'today' }`.
  project → no milestones → null; `{ fig: `${done} of ${total}`, sub: 'steps' }`.
  list/dataset/game → entries Monday..today; 0 → null; `{ fig: String(n), sub: 'note(s) this week' | 'row(s) this week' | 'played this week' }`.
  number → `status = deriveGoalStatus(tracker, entries, { now })` (since
  80b1978; at 80b1978 no `now` was passed and the real clock decided a
  `scope: 'current'` period); reach with a finite target > 0 →
  `{ fig: `${fmtReal(current ?? 0)} of ${fmtShort(target)}`, sub: `${unit || 'so far'} ${scope}` }`
  with `scope = aggregation 'latest' || freq 'daily' ? 'today' : `this ${PERIOD_LABEL[freq] || 'week'}``;
  measured → `{ fig: `${measuredFigure(t, current ?? 0, { bare: true })} of ${measuredFigure(t, target, { trim: true, bare: true })}`, sub: `${figureUnit(t)} ${scope}` }`
  ("14.10 of 20" / "km this week");
  else the last entry today (none or non-finite → null); counter with a pace →
  `{ fig: `${fmtReal(real)} of ${fmtShort(pace)}`, sub: unit || 'today' }`;
  measured → `{ fig: measuredFigure(t, real, { bare: true }), sub: figureUnit(t) }`
  ("3.00" / "km"); else `{ fig: fmtReal(real), sub: unit || 'today' }`.
- `figureFor(tracker, entry)`: toggle `Done`/`Not done`; rating
  `word ? `${word} · ${fmtShort(real)}` : fmtShort(real)`; else a truthy
  `measuredFigureStored(tracker, entry.value.value)` ("6.10 km"); else
  `withUnit(fmtReal(real), unitFor(tracker, real))`.
- `weekNumberFigures(tracker, entries, win, now)`: `days` = window columns up
  to today; values of entries on those days; `total`, `best` (max), `mean`;
  with a goal type: `kept = days.filter(keptOnDate(...)).length`, `short =
  max(0, days - kept)`; `{ kept, short, days, total: withUnit(fmtReal(total)), best: withUnit(fmtReal(best)), mean: withUnit(fmtShort(round1(mean), max(scale, 1))), unit }`
  (`days` here is the count of window columns up to today; `best` and `mean`
  are null with no values in the window; `kept`/`short` null without a goal type).
  Measured (07 `figures.isMeasured`): `total: measuredFigure(t, total)`,
  `best`/`mean` likewise (null stays null; the mean at the unit's places,
  not rounded to one place first), `unit: figureUnit(t)` ("14.10 km",
  "6.10 km", "4.70 km", "km").
- `quickInputFor(tracker)`: null for none, archived, non-number, connected;
  `inputMethod || 'value'`, with `timer` read as `value`.
- `pickerBounds`, `nextCeiling` and `numberWrite` had no caller but the checks
  and are gone from both apps (2026-12-26). What a log writes is 05's
  `trackerPageLog` (`amountPlan`, its own `numberWrite`).
- `itemReading(item)`: list/dataset → `choice || title || note || 'A row'/'A note'`;
  time → duration (`· choice`); project → `title || 'A step'`; toggle → `value >= 1 ? 'Done' : 'Not done'`;
  measured → `measuredFigureStored(itemTracker(item), item.value)` (07
  `figureHelpers.itemTracker` builds a tracker shape from the feed item's
  `dimension`, `unit`, `scale`, `unitOverride` and `trackerUri`, so the
  owner's pin reads only for the owner: "3.79 mi" for the owner, "6.10 km"
  for someone else on metric); else `formatReading(real, unitFor(holder,
  real), '')` (imported as `figureWithUnit`; `real = fromStored(value,
  scale)`, `holder = itemTracker(item)`, so one of what a source counts is
  `1 post`).

#### 2.11.6 Out-of-scope `kept.js` contract used here

```js
paceFor(tracker):  no goal type → null
   tScale = number ? scale : 0; per = { daily: 1, weekly: 7, monthly: 30, yearly: 365 }[cadence.frequency || 'daily'] || 1
   reach with target → target = REAL target
       counted = basis === 'count' || list || game              // a count sums, as goalPace.reachAggOf reads it
       !counted && aggregation !== 'sum' → target
       cadence.frequency → target / per
       days = { day: 1, week: 7, month: 30, year: 365 }[period]; days ? target / days : null   // in all builds over time (D-30)
   limit with target → target; range with max → max; streak → habitTarget(tracker); else null
keptOnDate(tracker, entries, date, now, ctx) → bool | null   (owned by the kept.js spec)
```

Note the `monthly: 30` here versus `PER_DAY.month = 30.4` in goal words.

### 2.12 `dates.js`, `duration.js`, `format.js`, `num.js`

#### 2.12.1 `dates.js`

- `dayKey(d = new Date())`: no validation (an Invalid Date gives
  `'NaN-NaN-NaN'`); Swift takes a valid `Date`.
- `parseDayKey(key)` = local midnight via `new Date(`${key}T00:00:00`)`.
  V8 reads the key as one of ECMAScript's date-only forms followed by the
  time: `YYYY`, `YYYY-MM`, `YYYY-MM-DD`, or the extended year `±YYYYYY`
  (`-000000` refused) with the same optional `-MM` and `-DD`; month 1…12,
  day 1…31, a day past the month's end rolling on (`2026-02-31` is 3
  March). The common legacy forms don't survive the added time
  (`2026/10/18`, `Oct 18 2026`, a padded key: invalid), but V8's legacy
  parser still reads two kinds of key: one holding a parenthesised
  comment (`2026-(10-18` is 1 Jan 2026 and `2026-10-18(T00:00` is 18 Oct,
  both local midnight) and one holding a NUL, where V8 stops reading
  (`2026-10-18\0` is 18 Oct at UTC midnight, in any zone). Swift reads
  all of these as no day, an Invalid Date (C-239, beside C-180). The
  wall time must be within 10 days of ±8.64e15 ms and the instant within
  ±8.64e15 ms (`+275760-09-13` and
  `-271821-04-20` read; `+275760-09-14` and `-271821-04-19` don't). A key
  V8 can't read prints `'undefined NaN'` (`dayName`), `undefined`
  (`weekdayName`) and `'NaN-NaN-NaN'` (`plusDays`). The same holds for
  `routeDayWords`' `Date.parse(`${date}T12:00:00`)`. Swift (built, K2.1):
  every key-reading function goes through the internal `Dates.esDay(_:)`
  and these range checks, not `JSCalendar.parseLocal(day:)`, which takes
  `YYYY-MM-DD` only (`+002026-10` → 2026-09-30T23:00:00.000Z, `Thu 1`,
  `Thursday`; `DatesTests.extendedYearKeysAsV8ReadsThem`).
- `dayName(d)`: Date or day key → `${DAY_SHORT[getDay()]} ${getDate()}` (`'Sat 19'`).
- `isoWeek(d)`: `x = startOfDay(d)`; `x.setDate(x.getDate() + 4 - (x.getDay() || 7))`
  (the Thursday of the week); `jan1 = new Date(x.getFullYear(), 0, 1)`;
  `Math.ceil(((x - jan1) / 86400000 + 1) / 7)`. (2026-01-01 → 1, 2026-12-31 →
  53, 2027-01-01 → 53, 2026-10-18 → 42, 2026-09-19 → 38.)
- `weekWindow(anchor = now, now = now)`: `a` = Date, or `new Date(anchor ||
  Date.now())`; `start = mondayOf(a)` (start of day minus `(getDay() + 6) % 7`
  days, via `setDate`); `end = start + 7 days`; seven columns
  `{ key, label: i === 0 || today ? dayName(cs) : DAY_SHORT[getDay()], long: dayName(cs), short: DAY_SHORT[getDay()], today, future: key > todayKey }`.
- `shiftWeek(anchor, delta)`: copy, `setDate(+7 * (Number(delta) || 0))`
  (keeps the wall time).
- `weekDays(now)`: `new Date(y, m, d - i)` for `i = 6..0`:
  `{ key, date, label: dayName(d), today: i === 0 }`.
- `dateToIso(d)`: trimmed `^\d{4}-\d{2}-\d{2}$`; `new Date(`${s}T00:00:00`)`
  (V8 accepts out-of-range days such as `2026-02-31` and rolls them; it
  rejects month 13 / day 32): valid → `toISOString()` (01-model `ISOTime`),
  else `undefined`. Swift: parse the digits, reject month ∉ 1..12 or day ∉
  1..31 (JS Date string parsing does; V8 rolls `02-31` to `03-03`), then
  `JSCalendar.parseLocal(day: s)` (`makeRaw`: the ISO parse keeps years
  0…99, so `0050-01-01` is year 50 as V8's string parse reads it, where
  `make`'s MakeFullYear would give 1950; `dateToIso('0000-01-01')` is
  `0000-01-01T00:01:15.000Z` in London, Node 22).
- `isoToDate(iso)`: falsy → `''`; `new Date(iso)` invalid → `''`; else the
  local `dayKey` (an ISO at UTC midnight west of Greenwich reads the day
  before: that is the point, a deadline written as local midnight reads back
  its day).
- `dayStamp(key)` (P9.2, D-30: how a goal stores By when, a checkpoint's
  date and its `startDate`): `s = String(key || '').trim()`; not
  `^\d{4}-\d{2}-\d{2}$` → `undefined`; `d = new Date(`${s}T12:00:00.000Z`)`;
  invalid, or `d.toISOString().slice(0, 10) !== s` (a rolled day such as
  `2026-02-31`) → `undefined`; else `d.toISOString()` (`'2026-10-31'` →
  `'2026-10-31T12:00:00.000Z'`; `'0000-01-01'` → `'0000-01-01T12:00:00.000Z'`).
  Noon UTC is the same date for every reader in every zone, as a
  challenge's dates are (06 `groups.dayIso`). Swift (built at the merge
  of `42a9fe7`): `static`, as it reads no zone. `JSText.trim` (JS's
  whitespace, so U+FEFF and U+3000 go and U+0085 stays), then
  `JSEpoch.isoDay` (ASCII digits, four-digit year), month 1…12 and day
  1…31, then `ISOTime.string(ms:)` of `daysFromCivil` plus 12 hours, nil
  unless its first ten characters are the key (`'1900-02-29'` and
  `'2026-02-31'` roll, so nil; `'0000-02-29'` is a real day).
  `dayStamp(raw:)` takes a `JSONValue?` as the JS's `String(key || '')`
  does (`jsTruthy`, then `jsString`: `["2026-10-31"]` is that day, `0`,
  `true` and `20261031` are nil). Node 22 agrees on all 98,923 cases of
  the differential run (years 0000 to 9999, every month and day 00 to
  32, JS and other whitespace, other shapes, non-strings, 20,000 random;
  `DatesTests.dayStampRows`, `dayStampOfRawValues`), and on all 96,362
  cases of the verification's own run, in each of 21 zones.
- `stampDay(iso)` (P9.2): falsy → `''`; `s = String(iso)`; matches
  `^\d{4}-\d{2}-\d{2}T12:00:00(\.000)?Z$` → `s.slice(0, 10)` (the pattern
  alone: `'2026-02-31T12:00:00Z'` → `'2026-02-31'`); else `isoToDate(s)`, the
  reader's local day of an older instant (a deadline written as local
  midnight before P9.2, a preset's "in 365 days", a start stamped as a
  moment). Swift (built at the merge of `42a9fe7`): the pattern is the
  internal `Dates.noonStampDay(_:)` (20 or 24 UTF-8 bytes, ASCII digits,
  `T12:00:00`, then `Z` or `.000Z`; no trim, so a padded stamp falls
  through to `isoToDate` and is `''`); anything else is `isoToDate`, with
  its year unpadded (`'0050-06-15T11:00:00.000Z'` → `'50-06-15'`, where
  the noon stamp gives `'0050-06-15'`). `stampDay(raw:)` takes a
  `JSONValue?` (falsy → `''`, else `jsString`). `stampDay(dayStamp(key))`
  is the key in every zone for every day of years 0, 1, 50, 1582, 1900,
  2000, 2026 and 9999 (`DatesTests.stampDayReadsBackDayStamp`). Where it
  differs, all in the `isoToDate` half (83,352 cases in 12 zones, 280
  per zone; the verification's own 96,362 in 21 zones, 2,596 per zone
  and the zone data below): what 01's `JSDate` `.model` refuses and V8
  reads (C-115, C-180) is `''`, so a day V8 rolls (`'2026-02-30'`,
  `'2026-02-30T00:00:00.000Z'`, Node `2026-03-02`), a month or day out
  of range that V8's legacy parser reads (`'0001-13-01'` is
  `2001-01-13`, `'0001-01-00'` `2000-01-01`), JS whitespace before a key
  (`'\t2026-10-31'`), an offset without its colon
  (`'2026-10-31T12:00:00+0000'`), a space for the `T`, the legacy forms
  (`'Oct 31 2026'`, `'2026/10/31'`, `'1'`, `'2026-10'`, `'2026'`) and a
  non-string whose `String()` is one (`1`, `-1`, `1.5`, `["2026","10"]`,
  `[" 2026-10-31 "]`, `["2026-10-31",null]`, `[1]`) are `''` in Swift.
  No writer of this app stores one: a goal's dates are `dayStamp`s, or
  `toISOString()`s before P9.2 (`DatesTests.stampDayWhereV8ReadsMore`
  pins twelve). The rest is zone data, not code: the `isoToDate` half
  reads the platform's offsets (2.0.1, `TimeZone.secondsFromGMT`) as V8
  reads ICU's, and Swift 6.4.1's Foundation on Linux carries tzdata 2025b
  where Node 22 carries 2026e. So an instant after a zone's rules changed
  in between reads that data's local day: Morocco's permanent +00 from
  2026-09-20 (2026c; `Africa/Casablanca`, 943 cases), British Columbia,
  Alberta, the Northwest Territories and Manitoba (`America/Vancouver`,
  `Edmonton`, `Inuvik`, `Winnipeg`, 316); each is the civil day of the
  instant plus Swift's own offset. On a device the data is the
  system's. A noon stamp reads no zone (`DatesTests.stampDayRows` pins
  Casablanca by `TimeZone.timeZoneDataVersion`, and leaves the 1 October case unchecked where the platform names no version).
- `plusDays(n, from = now)`: Date (copied) or `parseDayKey(String(from))`;
  `setDate(+ (Number(n) || 0))`; `dayKey`. Past ±8.64e15 ms, or from an
  Invalid Date, it is `'NaN-NaN-NaN'`. Swift (built) works on the day
  count (`JSEpoch.daysFromCivil + n`, then the civil day, `from`'s wall
  time kept, V8's `SetLocalDateValue` and TimeClip checks, an
  overflow-checked add), because `JSCalendar.addingDays` clamps a day of
  the month past ±10⁸ (`plusDays(-100_010_000, 2026-10-18 noon)` is
  `-271792-09-19`, as V8; `DatesTests.plusDaysFarJumps`,
  `plusDaysPastTheRange`).
- `hhmm(x)`: null/`''` → `''`; Date or `new Date(x)`; invalid → `''`; else
  `HH:MM` local.
- `shortDate(iso)`: falsy → `''`; a bare day → `parseDayKey`, else `new
  Date(iso)`; invalid → `''`; localized `{ month: 'short', day: 'numeric' }`.
  Swift reads and prints in `cal`'s zone (`DateWords(locale: words.locale,
  cal: cal)`); `words` gives only the locale (`DatesTests.shortDateRows`'
  mixed-zone row).
- `weekdayName(d)`: English `DAY_LONG[getDay()]`; `d` is a Date or a key
  (`d instanceof Date ? d : parseDayKey(String(d))`), so Swift has both
  overloads.
- `groupByDay(entries, now)`: in first-appearance order of `value.date`
  (entries without a date skipped): `{ date, label: dayName(parseDayKey(date)), sub: date === today ? 'today' : '', count, items }`.
  The JS keeps the raw `date`; Swift's `DayBlock.date` is a `String`, a
  non-string date read as `String(value)` (`20260918`, `true`), and only a
  string can be today. A `date` of `constructor` or `__proto__`, on which
  the JS throws a `TypeError`, is grouped like any other day (C-179).
- Where the built Swift still differs (K2.1's differential run, 1,119,711
  cases in 12 zones): text 01's `JSDate` `.model` refuses and V8 reads
  (`hhmm`, `isoToDate`, `shortDate` over legacy forms, `YYYY`, `YYYY-MM`,
  `+0100`; C-115, C-180) is `''`; days before 15 October 1582 print the
  Julian day in `shortDate` (K1.1's `DateWords`, 3.2); `isoWeek` at
  ±8.64e15 ms is an `Int` where the JS gives `NaN`; and `weekdayName` of a
  bad key is the word `"undefined"`, which the callers print.
- `routeDayWords(date, now = new Date())` (P8.6: a route's day as its
  accessible name says it; the callers are 05 `trackerPage`'s
  `historyItems` and `latestRoute`, 05 `boardTiles`' workout tile
  (`chart.route`), and 06 `friendsFeed`'s `cardRoute`, which also
  re-exports `routeDayWords`): `MONTH_SHORT = ['Jan', …, 'Dec']` (English,
  never the locale's, like `dayName`).
  ```
  ms = date ? Date.parse(`${date}T12:00:00`) : NaN          // local noon
  !finite(ms) → ''
  back = Math.round((startOfDay(now) - startOfDay(ms)) / 86400000)
  back === 0 → 'today'; back === 1 → 'yesterday'
  1 < back < 7 → DAY_LONG[getDay()]                          // 'Friday'
  else `${getDate()} ${MONTH_SHORT[getMonth()]}` + (getFullYear() !== now's year ? ` ${year}` : '')
  ```
  A future day (negative `back`) reads its date ("19 Oct"). `Math.round` of
  the local-midnight difference absorbs a DST day (23 or 25 hours). `now`
  may be a Date or a millisecond number.

#### 2.12.2 `duration.js` (verbatim rules)

```
formatDuration(s):        s = floor(Number(s)); !finite || s <= 0 → '0m'
                          s >= 3600 → m ? `${h}h ${m}m` : `${h}h`;  s >= 60 → `${floor(s/60)}m`;  else `${s}s`
formatDurationPadded(s):  same, but `${h}h ${String(m).padStart(2, '0')}m`
formatClock(s):           s = max(0, floor(Number(s) || 0)); h ? `${h}:${mm}:${ss}` : `${mm}:${ss}`   (mm, ss padded)
hoursMins(s):             m = max(0, round((Number(s) || 0) / 60)); `${floor(m/60)}:${pad2(m % 60)}`
hoursSpaced(s):           m as above; !h → `${m} min`; !(m % 60) → `${h} h`; else `${h} h ${pad2(m % 60)}`
hmsToSeconds({h, m, s}):  each floor(Number(x)) || 0; max(0, h*3600 + m*60 + s)
```

`Math.floor(Number(null))` is 0 → `'0m'`; `Number(undefined)` is NaN →
`'0m'`. `hoursMins(86399)` is `'24:00'` (rounds to 1440 minutes).

Swift's `hmsToSeconds` returns `Int` (3.3): a result that is NaN, ±∞ or
past `Int` (an `Infinity` or `1e20` field, which 04's goal form can send,
since `goalForm.js` passes the typed `targetHours` and `targetMinutes`) is
0, so no target, where the JS would print and store it
(`DurationTests.hmsToSecondsOutOfRangeIsZero`).

Added at web P8.5 (a workout's moving time and a pace print and are typed
this way; callers 07 `trackerMetrics`, 07 `units.formatPace`, 09 `workout`):

```
clockText(s):   n = Math.round(Number(s)); !finite(n) || n <= 0 → ''
                h = floor(n / 3600); mm = floor((n % 3600) / 60); ss = n % 60
                h > 0 ? `${h}:${pad2(mm)}:${pad2(ss)}` : `${mm}:${pad2(ss)}`      // unpadded minutes: '52:10', '5:30', '1:02:05'
parseClock(t):  x = String(t ?? '').trim(); '' → null
                /^\d+(?:\.\d+)?$/ → min = Number(x); min > 0 ? Math.round(min * 60) : null     // whole or decimal minutes
                m = /^(?:(\d+):)?(\d{1,2}):(\d{1,2})$/; no match → null
                h = Number(m[1] || 0); mm = Number(m[2]); ss = Number(m[3])
                ss >= 60 || (m[1] != null && mm >= 60) → null
                total = h*3600 + mm*60 + ss; total > 0 ? total : null
```

Gotchas: `parseClock('0.004')` is `0`, not null (`0.004 > 0`, then
`Math.round(0.24)` is 0). Swift keeps that result; no caller writes it,
since 09 `workout.parseMoving` refuses anything `<= 0` (a typed moving
time of `'0.004'` is left out of `draftToFields`, and `movingError` gives
`MOVING_ERROR`: 5.16) and 07 `trackerMetrics.metricTargetToStored`
refuses a pace `<= 0`. `'60:00'` is 3600 (minutes past 59 are fine without
hours) but `'100:00'` is null (two minute digits at most without hours);
`'1:2'` is 62 and `'2:3:4'` 7384 (one-digit parts pass). It reads back both
`clockText` and `formatClock` ('05:30'). `clockText` differs from
`formatClock` in padding the minutes only after an hour, and in rounding
(`59.6` → `'1:00'`). Not to be confused with `checkin.parseClock` ('HH:MM' →
minutes of the day, 2.1): Swift names this one `DurationText.parseClock`.
A `parseClock` result past `Int` (the JS gives 6e21, 2^63 or ∞) is nil in
Swift; 09's `parseMoving` refuses anything past 99:59:59 anyway.

#### 2.12.3 `format.js`

- `relativeTime(iso)`: falsy → `''`; `s = floor((now - t) / 1000)`; `< 45`
  `now`; `< 3600` `${floor(s/60)}m`; `< 86400` `${floor(s/3600)}h`; days `< 7`
  `${d}d`; else localized `{ month: 'short', day: 'numeric' }`. Real clock in JS.
- `timeLabel(iso)`: falsy → `''`; else localized `{ hour: 'numeric', minute: '2-digit' }`.
- `dayLabel(dateStr)`: real clock: today `Today`, yesterday `Yesterday`
  (`setDate(-1)`), else `{ weekday: 'short', month: 'short', day: 'numeric' }`
  of the local midnight.
- Text the date parse rejects prints `'Invalid Date'` in all three (every
  comparison with `NaN` is false, so `relativeTime` falls through to the
  date words): `relativeTime('garbage')`, `timeLabel('garbage')`,
  `dayLabel('garbage')`, `dayLabel('2026-13-01')`. Swift: `JSFormat.invalidDate`,
  through `JSDate.parse(_:cal:)` (`relativeTime`, `timeLabel`) and
  `cal.parseLocal(day:)` (`dayLabel`). `now` is a parameter with no
  default (C-31), and the zone is `cal:`.
- `formatNum`, `formatCompact`: 2.0.2.
- `formatReading(value, unit, dash = '—')`: `value == null || value === '' ||
  isNaN(Number(value))` → `dash`; else `formatNum(value)` with ` ${unit}` when
  a unit.
- `pluralize(n, one, many)`: `${n} ${n === 1 ? one : many || `${one}s`}`.
- `namesWords(names = [])` (P8.4; callers 08 `areas`, 06 `spacesView`, 12's
  area page): `list = (names || []).map(x => String(x || '').trim()).filter(Boolean)`;
  `> 3` → `` `${first three joined ', '} and ${n - 3} more` ``; `> 1` →
  `` `${all but last joined ', '} and ${last}` ``; else `list[0] || ''`. No
  Oxford comma; only the cut list ends in "N more".

#### 2.12.4 `num.js`

```
clamp(v, lo, hi)              = v < lo ? lo : v > hi ? hi : v
snapToStep(raw, step = 1, min = 0, max = 100):
   s = Number(step) || 1; n = Math.round(Number(raw) / s) * s
   fixed = |s| < 1 ? Number(n.toFixed(6)) : n; clamp(fixed, min, max)
ratio(value, min, max)        = span = max - min; !finite(span) || span === 0 ? 0 : clamp((value - min) / span, 0, 1)
pct(...)                      = ratio * 100
pctStr(...)                   = `${Math.round(pct * 100) / 100}%`
initials(name):               s = trimmed; '' → '?'; parts = s.replace(/^@/, '').split(/[\s._-]+/).filter(Boolean)
                              0 → '?'; 1 → parts[0].slice(0, 2).toUpperCase(); else (parts[0][0] + parts[1][0]).toUpperCase()
```

`Math.round` is `jsRound` (ties toward +∞: `snapToStep(-2.5, 1)` → -2).
`slice(0, 2)` and `[0]` are UTF-16 code units, and Swift slices code units
too (`JSText.utf16Prefix`), dropping a surrogate a cut leaves alone (06
§2.0.1, C-60): `'x😀'` → `X` where the JS gives `'X\uD83D'`, `'😀 Okafor'`
→ `O`. `Character`s would be wrong for combining marks:
`initials('e\u0301mile')` is `'E\u0301'` in JS, not `'ÉM'`, and
`initials('a \u0301b')` is `'A\u0301'`. The leading `@` is dropped by its
first code unit. `toUpperCase` is `uppercased()` (identical over every code
point, Node 22's ICU 78.3 against Swift 6.4.1; K2.1's sweep).

#### 2.12.1 Typed figures (`scale.js`: `typedText`, `typedNumber`, `typedDigits`, `latinDigits`, `plainFigure`)

Every number field reads what is typed in one place: `scale.js`, and
`Util/Core/TypedNumber.swift` (`typedNumber(_:locale:places:)`,
`TypedNumber.text`, `.digits`, `.plain`).

The app fills a field with the plain figure in every language
(`plainFigure(n, places)`: a point for the decimals, at most `places`, no
grouping: `1500`, `71.4`), which always reads back as it was. Anything else was
typed, by someone who reads figures as the app writes them for their locale:

1. grouped all through as the locale groups, a text is that number: `1,500`,
   `12,000` and `1,234.5` in English, `12,34,567` in Hindi, `1 500,5` in French
   (any space), `1.234,5` in German, `1’500` or `1'500` in Swiss German. Groups
   of three do in every locale (a measured figure prints them);
2. any other single comma is a decimal comma: `7,5`, `10,25`, `0,500` in every
   locale, `1,500` where the comma is the decimal sign (a German phone has no
   point on its number pad);
3. the locale's own digits and decimal sign read as 0 to 9 and a point;
4. any other text is what `Number()` makes of it.

Only `1.500` where the point groups could be two numbers: 1500 as people there
write it, or the app's own 1.5 in a field of three places. It is 1.5 where the
field keeps three places or more, or doesn't say (`places` absent), and 1500
where it keeps fewer, since the app never fills one of those with it. With no
locale nothing is grouped. The locale is the viewer's, passed in (C-31):
`format.js#viewerLocale()` on the web, `StoreClock.locale` here.

`typedDigits(text, { locale, places })` is what a stepper lets into its field:
digits, with a point or a comma where the value has `places`; a book's pages go
through it too. Swift writes a field over only where something in it can't stay
(`TypedNumber.cleaned`): the web's field has its new text before the next key,
SwiftUI's a moment later, and digits typed quickly in Arabic were lost. `latinDigits(text, locale)` (`TypedNumber.latinDigits`) turns
only the locale's digits, for what isn't a plain figure ("٥٢:١٠" is "52:10").

| Text | en-US, en-GB | de-DE | fr-FR | hi-IN |
|---|---|---|---|---|
| `1,500` | 1500 | 1.5 | 1.5 | 1500 |
| `1.500`, places 2 / 3 | 1.5 / 1.5 | 1500 / 1.5 | 1.5 / 1.5 | 1.5 / 1.5 |
| `7,5` | 7.5 | 7.5 | 7.5 | 7.5 |
| `1,234.5` / `1.234,5` | 1234.5 / NaN | NaN / 1234.5 | NaN / NaN | 1234.5 / NaN |
| `12,34,567` | NaN | NaN | NaN | 1234567 |

(`TypedNumberTests`, check-units; 40,000 random texts in ten locales read the
same in both on 26 December 2026.)

### 2.13 `labels.js`

```js
export const LABELS = [
  { id: 'brick', name: 'Brick', hue: 10 },
  { id: 'slate', name: 'Slate', hue: 212 },
  { id: 'mustard', name: 'Mustard', hue: 46 },
  { id: 'moss', name: 'Moss', hue: 78 },
  { id: 'plum', name: 'Plum', hue: 313 },
  { id: 'kraft', name: 'Kraft', hue: 35 },
]
export const LABEL_IDS = LABELS.map((l) => l.id)   // ['brick','slate','mustard','moss','plum','kraft']
```

`labelOf(trackerOrRaw)` (web D-37: a colour is one of the six or a hex of
the owner's own): raw = the string, or `tracker.value.color`;
null/undefined → null; `v = String(raw).trim()`; empty → null; `id =
v.toLowerCase()`; a label id → it; anything not beginning with `#` → null
(`grey`, `gray`, `none`, a bare `3E6CA0`); else `normalizeHex(v)`
(`customColor.js`: three or six hex digits in either case, three doubled,
upper case, `#RRGGBB`; an alpha form or anything else → null). A hex is no
longer brought to its nearest label: `hexToHsl` and the hue distance are
gone, and so are the saturation and lightness cut-offs, so `#888888`,
`#FFF` and `#000` are colours of their own. On the web `labelOf` also asks
for the hex's style rule (`labelStyles.js#ensureLabelStyle`); here the
palette is made where it is drawn (10 §3.3).

`isCustomLabel(id)`: a string beginning with `#`. `labelName(id)`: a hex as
it is, a label's name, else `'None'`. The UI never turns a label into a
colour (`data-label` → tokens); in SwiftUI the design system maps the id to
its colour roles (`10-design-system.md`), a hex's worked out by
`CustomColor` (§2.13.1).

Swift (C-23 as amended by C-285, built at K1.4 and rebuilt for D-37): the
views get a total type, `TrackerLabel`: a `RawRepresentable` struct whose
raw value is one of the seven named ids (the six and `grey`, the static
members and `allCases`, in the Swatches' order) or a hex, `#RRGGBB` in
upper case (`TrackerLabel.custom(_:)`, `isCustom`, `hex`). It was an enum
of seven cases; a hex needs a value of its own, and a struct keeps every
`.brick` and `allCases` in the code as it was. `labelOf` still mirrors the
JS (`TrackerLabel?`, nil for no label, never `.grey`) and `colorIdOf` (05's
`trackerGlyph.colorIdOf`, homed here) is `labelOf ?? .grey`. Both take the
raw string or a `TrackerRef` (`value.color`: absent or JSON `null` is no
label; any other value goes through `jsString`, as JS `String(raw)`). An
id is compared by code unit (`JSText.utf8Equal`), as JS `===` is, never
by Swift's canonical equivalence. `labelName(.grey)` is "None" and a hex's
is the hex; `TrackerLabel.displayName` says "Grey" (the Swatches picker's
name) and a hex as it is. `TrackerLabel(rawValue:)` takes a named id
exactly or a hex beginning with `#`, so a snapshot or an intent's stored
label decodes to the same value `labelOf` gives.

#### 2.13.1 `customColor.js` (web D-37)

A hex's fifteen roles in both themes, to the contrast rules the six labels
keep (spec §3.3 "A colour of your own"). It imports nothing (`api/og.js`
bundles it) and copies the neutrals it measures against (`TOKEN_MIRROR`,
which `scripts/design/check-tokens.mjs` holds to `tokens.css`). The rules
are 10 §3.3.1's; what a util reads of it:

- `normalizeHex(v)`: above. `isCustomColor(v)`: a string that begins with
  `#` and normalises.
- `customRoles(hex)` → `{ hex, solid, nudged, onDark, light: {…15 roles},
  dark: {…15 roles} }`, or null. `solid` is the colour the solid is drawn
  in: the picked one, or one a little darker or lighter where neither ink
  nor white would read on it (`nudged`; about a quarter of all colours).
  The record keeps the pick. The role names are `ROLE_NAMES`, the labels'
  own fifteen.
- `TINT_SHOWS` (`light: 1.12`, `dark: 1.25`): how far a tint stands from
  the page. `contrast(a, b)`: WCAG contrast of two hexes.
- `hexToHsv`, `hsvToHex`: the web's colour field. Not ported: the app picks
  in the system's colour picker (C-287).

Swift: `DesignTokens/CustomColor.swift` (`CustomColor.normalizeHex`,
`isCustomColor`, `roles(_:) -> CustomColorRoles?`, `contrast`,
`tintShows(_:)`) follows the module step for step, on `Double`, rounding
where the JS rounds (`mix` as `Math.round`, an alpha as `toFixed(2)`). Its
neutrals are `NeutralTokens`' (the exporter's copy of `tokens.css`), not a
second copy. `LabelTokens.colors(_:)` gives a named label its generated
roles and a hex `CustomColor.roles`', so everything that reads a label's
roles (`Contrast.composite`, the app's `LabelPalette`) takes either.
Parity: `Fixtures/custom-colours.json`, which `ios/Tools/export-tokens.mjs`
writes from `customRoles` over the colours `check-tokens` sweeps (every
colour through one digest, one in twenty line by line, and what
`normalizeHex`, `isCustomColor` and `labelOf` read), and `CustomColorTests`,
which also holds each swept colour to the contrast pairs the seven labels
keep.

### 2.14 `leveling.js`, `levelText.js`, `constants/schemes.js`

#### 2.14.1 XP weights (verbatim; SQL parity)

```js
export const XP = {
  day: [20, 10, 6, 4], auto: 0.5, week: 30, milestone: 30, tracker: 20, folder: 8,
  goal: 100, project: 100, checkpoint: 25,                       // what a tracker reached (2.22)
  challengeCreated: 50, challengeJoined: 30, follow: 6, like: 2, referral: 100,
}
export const XP_CAPS = { milestone: 3, reached: 3, tracker: 5, folder: 5, challengeCreated: 5, challengeJoined: 10, follow: 20, like: 100 }
export const WEEK_DAYS = 4
export const LATE_DAYS = 7
dayXp(hand, all = hand) = (upTo(hand) + upTo(max(hand, all))) * XP.auto   // upTo(n): the first n of XP.day, 0 below 0
```

Web D-46 (2026-12-31; `docs/design/leveling.md` says why). `XP.day` is a day's
first, second, third and fourth tracker, `XP.auto` what one only an app logged is
worth beside it, `XP.week` a Monday to Sunday with `WEEK_DAYS` scored days.
`XP_CAPS` is how many of each count earn; `milestone`'s is how many steps ticked
in one day do, and `reached`'s how many goals, projects and checkpoints of one
month do, taken together. `dayXp(1)` 20, `(0, 1)` 10, `(1, 3)` 28, `(5, 9)` 40: always whole,
as every step of `XP.day` is even. Swift: `XPWeights.day(byHand:of:)`,
`XPWeights.Cap`, `.weekDays`, `.lateDays`, `.dayMost` (40).

#### 2.14.2 Curve and titles

```js
LEVEL_STEP = 100; LEVEL_FAST = 5; LEVEL_RISE = 25; FAST_COST = 500; FAST_XP = 1500
cumulativeXpForLevel(level) {
  const L = Math.max(1, Math.floor(level))
  if (L <= LEVEL_FAST + 1) return (LEVEL_STEP * L * (L - 1)) / 2
  const more = L - LEVEL_FAST - 1
  return FAST_XP + FAST_COST * more + (LEVEL_RISE * more * (more + 1)) / 2
}
levelForXp(xp) {
  const x = Math.max(0, Number(xp) || 0)
  let level
  if (x < FAST_XP) level = Math.floor((1 + Math.sqrt(1 + (8 * x) / LEVEL_STEP)) / 2)
  else { const b = FAST_COST + LEVEL_RISE / 2
         level = LEVEL_FAST + 1 + Math.floor((Math.sqrt(b * b + 2 * LEVEL_RISE * (x - FAST_XP)) - b) / LEVEL_RISE) }
  if (level < 1) level = 1
  while (cumulativeXpForLevel(level + 1) <= x) level++
  while (level > 1 && cumulativeXpForLevel(level) > x) level--
  return level
}
levelProgress(xp) → { level, xp: x, floor: cum(level), ceil: cum(level + 1), into: x - floor, span: ceil - floor,
                      toNext: ceil - x, pct: span ? into / span : 0 }
export const TITLES = [
  { minLevel: 1, name: 'Sprout' }, { minLevel: 3, name: 'Habitual' }, { minLevel: 6, name: 'Committed' },
  { minLevel: 10, name: 'Dedicated' }, { minLevel: 15, name: 'Relentless' }, { minLevel: 20, name: 'Unstoppable' },
  { minLevel: 30, name: 'Legendary' },
]
titleForLevel(level): the last TITLES entry with level >= minLevel (Sprout for anything lower)
schemesUnlockedBetween(from, to) = UNLOCKABLE_SCHEMES.filter(s => s.unlockLevel > from && s.unlockLevel <= to)
titleUnlockedBetween(from, to) = titleForLevel(to) !== titleForLevel(from) ? titleForLevel(to) : null
nextSchemeUnlock(level) = UNLOCKABLE_SCHEMES.filter(unlockLevel > level).sort(by unlockLevel)[0] || null
```

`schemesUnlockedBetween` and `nextSchemeUnlock` have no caller at HEAD
(the source says so since 80b1978): a scheme changes nothing visible, so no
screen offers one as a reward (2.14.7). Port them for parity with their
vectors (5.13); nothing in the app reads them.

The first five levels cost 100, 200, 300, 400 and 500 XP, and each after
that 25 more than the last: 525, 550, ... (web D-46)
(`Number('x') || 0` = 0 for junk input). `xp` is a Double in JS; Swift uses
`Int` for XP (always an integer sum) and `Double` for `pct`.

#### 2.14.3 Badges (verbatim)

`badge(id, icon, name, desc, stat, at, family)`, 38 of them since web D-46 (P21.4),
in this order; `test: (s) => s[stat] >= at`:

| id | icon | name | desc | stat | at | family |
|---|---|---|---|---|---|---|
| firstSteps | 🌱 | First Steps | Log your first entry | entries | 1 |  |
| onFire | 🔥 | On Fire | Reach a 7-day streak | bestStreak | 7 | streak |
| unstoppable | ⚡ | A Month Straight | Reach a 30-day streak | bestStreak | 30 | streak |
| streak100 | 🔥 | 100 Days Straight | Reach a 100-day streak | bestStreak | 100 | streak |
| streak365 | 🔥 | A Year Straight | Reach a 365-day streak | bestStreak | 365 | streak |
| centurion | 💯 | Centurion | Log 100 entries | entries | 100 |  |
| collector | 🗂️ | Collector | Keep 5 trackers | trackers | 5 |  |
| finisher | 🏁 | Finisher | Complete a project milestone | milestones | 1 | project |
| project1 | 🏁 | All Done | Finish a project | projectsFinished | 1 | project |
| days10 | 📅 | 10 Days In | Be active on 10 days | activeDays | 10 | days |
| dedicated | 📅 | 30 Days In | Be active on 30 days | activeDays | 30 | days |
| days100 | 📅 | 100 Days In | Be active on 100 days | activeDays | 100 | days |
| days200 | 📅 | 200 Days In | Be active on 200 days | activeDays | 200 | days |
| days365 | 📅 | 365 Days In | Be active on 365 days | activeDays | 365 | days |
| comeback | 👋 | Back At It | Log on 7 days in a month after 2 weeks away | comebackDays | 7 |  |
| goal1 | 🎯 | First Goal | Reach a goal | goalsReached | 1 | goals |
| goal5 | 🎯 | Five Goals | Reach 5 goals | goalsReached | 5 | goals |
| workouts10 | 👟 | 10 Workouts | Work out on 10 days | workoutDays | 10 | workouts |
| workouts50 | 👟 | 50 Workouts | Work out on 50 days | workoutDays | 50 | workouts |
| workouts150 | 👟 | 150 Workouts | Work out on 150 days | workoutDays | 150 | workouts |
| journal10 | 📓 | 10 Pages | Write in a journal on 10 days | journalDays | 10 | journal |
| journal50 | 📓 | 50 Pages | Write in a journal on 50 days | journalDays | 50 | journal |
| journal150 | 📓 | 150 Pages | Write in a journal on 150 days | journalDays | 150 | journal |
| hours10 | ⏱️ | 10 Hours | Track 10 hours | clockHours | 10 | hours |
| hours100 | ⏱️ | 100 Hours | Track 100 hours | clockHours | 100 | hours |
| hours500 | ⏱️ | 500 Hours | Track 500 hours | clockHours | 500 | hours |
| books1 | 📚 | First Book | Finish a book | books | 1 | books |
| books12 | 📚 | 12 Books | Finish 12 books | books | 12 | books |
| books24 | 📚 | 24 Books | Finish 24 books | books | 24 | books |
| films1 | 🎬 | First Film | Log a film | films | 1 | films |
| films12 | 🎬 | 12 Films | Log 12 films | films | 12 | films |
| films24 | 🎬 | 24 Films | Log 24 films | films | 24 | films |
| competitor | 🏆 | Competitor | Join a challenge | challengesJoined | 1 |  |
| connected | 🤝 | Connected | Follow 5 people | follows | 5 |  |
| analyst | 📊 | Analyst | Build a dashboard | dashboards | 1 |  |
| recruiter | 🎟️ | Recruiter | Refer your first friend | referrals | 1 | referrals |
| evangelist | 📣 | Evangelist | Refer 3 people | referrals | 3 | referrals |
| ambassador | 🌟 | Ambassador | Refer 10 people | referrals | 10 | referrals |

A `family` is the same thing at 7, 30, 100 and 365 days (or 1, 12 and 24 books):
its badges stand in rising order and each stands for the ones before it, so a
screen shows the furthest earned and the next to earn (05's `badgeGallery`).
`unstoppable` and `dedicated` are the old ids under new names, since both were
titles too: whoever wears one still does.

Every test is "`stat >= threshold`": Swift encodes each badge as
`(id, icon, name, desc, stat: LevelStat, atLeast: Int)` so it is `Sendable`
data, and `referrals.js#badgeThreshold` (out of scope) can read `atLeast`
directly (the JS probes the closure; same answers: 1, 3, 10). The icons
`🗂️` and `🎟️` contain U+FE0F; keep the exact scalars.

#### 2.14.4 `deriveStats(state)`

`state = { trackers, entriesByTracker, folders, challenges, participations,
dashboards, follows, likes, checkins, checkinRecords, referrals, now }` (store
state; `referrals` injected by `useLeveling` from the AppView; `now`, new since
80b1978, the moment streaks are read up to: `useLeveling` passes its minute
clock). The web's change of 2026-12-31 is in below: streaks on every kind of
tracker and on check-ins, the longest there has been, and the public total
(§2.14.5a).

```
now = state.now is a valid Date ? state.now : new Date()          // the real clock only without one
byUri = trackers by uri; days = Set(); entries = 0; autoEntries = 0
for [uri, list] of entriesByTracker:
   sub = byUri[uri] ? substrateOf(byUri[uri]) : 'number'          // entries of a deleted tracker score as number
   manyPerDay = sub in { time, list, dataset, game }
   for e of list:
      v = e.value || {}
      if v.backfill → skip                                         // imported history: no XP, no active day
      if v.date → days.add(v.date)                                 // auto entries count as active days too
      if manyPerDay: key = v.date || e.rkey
           v.auto ? (first time key in seenAuto → autoEntries++) : (first time key in seenManual → entries++)
      else v.auto ? autoEntries++ : entries++
      // web D-46: what the day scores, apart from what the badges count
      day = scoredDay(v); if day != null: mine[day] ||= !v.auto                                     // per tracker
   for [day, byHand] of mine: scored[day].all++; if byHand: scored[day].hand++
scoredDay(v) = v.date is 'YYYY-MM-DD' and a day → its day number since 1970-01-01, else null;
   null too when createdAt's UTC day is more than LATE_DAYS after it, or more than 1 before; a createdAt missing or unreadable counts
scoredDays: per scored day { hand, all }: handDays++ if hand, handXp += dayXp(hand), autoDays++ if all > hand,
   autoXp += dayXp(hand, all) - dayXp(hand); fullWeeks = the Mondays with >= WEEK_DAYS scored days
milestones = Σ over project trackers of milestones with done === true and no trackerUri
comebackDays, workoutDays, journalDays, clockHours, books, films, and what was reached: 2.14.4a
scoredSteps = Σ over the days they were ticked (doneAt's first ten characters; '' for none) of min(count, XP_CAPS.milestone)
trackerStreak = over trackers with goal type 'streak': best = max of inDays(longestStreak(series, period, target, now), period),
                current = max of inDays(habitStreak(the same), period), one archived left out; period = habitPeriod, target = habitTarget;
                series = entries for a number, dailyItemCounts(entries) for any other (as deriveStreak reads it)
checkinsStreak = checkin.streak(c, checkinRecords, dayKey(now), { pausedUntil, pauses }), its longest and its length in days the
                 same way (a week's unit is weekly), over the check-ins set up, and over { id, schedule: { kind: 'times' } } for an id
                 only the occurrences name (a check-in since removed: never current); the last answer kept by (checkinRecords, checkins, day)
inDays(n, period) = n > 1 ? n * ({ weekly: 7, monthly: 30 }[period] || 1) : n        // web P21.4: from the second week or month on
bestStreak = the greater best; streakNow = the greater current
→ { entries, autoEntries, activeDays: days.size, bestStreak, streakNow, milestones, trackers: trackers.length,
    folders: folders.length, groupNames: folders.filter(isSpaceDescriptor).length,
    challengesCreated: challenges.length, challengesJoined: participations.length, dashboards,
    follows, likes, referrals: max(0, Number(state.referrals) || 0),
    comebackDays, workoutDays, journalDays, clockHours, books, films,                                 // web P21.4
    goalsReached, projectsFinished, checkpointsReached, scoredGoals, scoredProjects, scoredCheckpoints, // web P21.3
    handDays, handXp, autoDays, autoXp, fullWeeks, scoredSteps }                                      // web D-46
```

**2.14.4a What the badges count** (web P21.3, P21.4). None of it scores but the last.

- `comebackDays`: over the active days in order, a return is one more than 14 days
  after the day before it; the count is the days logged from it on that are less
  than 30 after it; the best of them, 0 with no return. Days `1, 16, 17, 45` give
  3, `1, 16, 17, 46` give 2, `1, 15, 16` give 0, `1, 16, 40, 60, 61, 62` give 4.
- `workoutDays`: the different days of rows on a workout (`isWorkout`), and
  `journalDays` of a list that isn't a Choice, over every such tracker together.
- `clockHours`: `floor(Σ max(0, value) / 3600)` over time trackers' entries.
- `books`, `films`: `Σ max(0, value)` over a Books or a Films tracker's entries
  (`library.js#libraryOf`). As everywhere here, a `backfill` entry is left out.
- What was reached, from every tracker's `reached` list (2.22), whatever its
  substrate: `goalsReached`, `projectsFinished` and `checkpointsReached` count all of
  it. The `scored…` ones are what earns: by the month it was written down (`at`'s
  first seven characters, so UTC's), the best on each tracker (a goal, then a
  project, then a checkpoint), then the month's best `XP_CAPS.reached` over all
  trackers. An unknown `kind` counts nowhere; a list that isn't an array is none.

Phase 8 (web P8.4, P8.6):

- **Folders.** Every folder record scores `XP.folder` (8), the first five: the areas
  and, kept in a group space, the descriptor naming each group you made (05
  `trackers.isSpaceDescriptor`: `!!folder.space || isSpaceUri(folder.uri)`).
  `groupNames` counts the descriptors so the breakdown can name them apart.
  An area's private part (08, `…folderPart`) is never a folder in
  `state.folders` and never scores.
- **Workouts and imports.** A workout is a dataset, so its rows score per
  active `(tracker, date)`: four hand-logged rows over two days, one a
  backfill, give `entries: 2, activeDays: 2`, the same XP as a plain
  form's (`check-tracker-models`). An import (02's store,
  `trackerStore#importWorkouts`) writes `auto: true`, so its tracker's day
  is worth half (web D-46), and nothing (not even an active day) when it
  is `backfill` (started more than 48 h before it was imported). A hand
  log and an import of one tracker on the same day score once, as by hand;
  `entries` and `autoEntries`, which badges read, count one of each
  (`seenManual` and `seenAuto` are separate sets); 5.13 has the vector.

`longestStreak(entries, period, target, now)` (`metrics.js`, new) is the
longest run of met periods up to `now`'s: what `habitStreak` has ever read, so
a streak that ends takes no badge back. Swift's `deriveStats(_:now:)` takes
`now` from the store's clock (13's `LevelingModel` passes its minute, as
`useLeveling` does). XP never depends on the clock (streaks feed badges only).

**2.14.5a The public total and yours.** `deriveLeveling` also returns
`publicXp`: the same sum over the state without what is kept in a space
(trackers, their entries, folders, challenges and participations whose uri is
a space's), which no server ever sees; the same as `xp` with nothing in one (a
tracker in a space keeps its `reached` list there, so that isn't in it either).
`ownLeveling(local, remoteXp)` is what your screens read: `publicXp =
max(remoteXp ?? 0, local.publicXp)`, `privateXp = max(0, local.xp -
local.publicXp)`, and `xp`, `level`, `progress`, `title` of their sum;
`publicLevel` the level of `publicXp`; `source` `'appview'` only when the
AppView's figure is the higher. Swift: `LevelingSummary.publicXp`,
`.privateXp`, `.publicLevel`, `Leveling.own(_:remote:)`; `LevelingInput` takes
`checkins`, `occurrences`, and how many of its challenges and participations
are in a space.
 The `days` set uses the raw
`v.date` string (no validation). `seenManual`/`seenAuto` are per tracker.
The SQL view (`sql/035` since web D-46)
works out the same score; the AppView XP is authoritative when
online (`02-store.md`), this is the offline fallback.

#### 2.14.5 `computeXp`, `levelingFromXp`, `deriveLeveling`

```
groupNames = max(0, min(Number(s.folders) || 0, Number(s.groupNames) || 0))
areas = max(0, (Number(s.folders) || 0) - groupNames)
sources (fixed order, count > 0 only):
  day 'Days logged' (handDays, xp handXp), auto 'Auto-tracked' (autoDays, xp autoXp), week 'Full weeks' (fullWeeks),
  milestone 'Milestones' (min(milestones, scoredSteps)),
  goal 'Goals reached' (scoredGoals), project 'Projects finished' (scoredProjects),
  checkpoint 'Checkpoints reached' (scoredCheckpoints),        // each XP[key]; of: all there are, where it is more
  tracker 'Trackers',
  folder 'Areas' (areas), groupFolder 'Circles you named' (at most what the areas leave of XP_CAPS.folder; xp: count * XP.folder),
  challengeCreated 'Challenges started', challengeJoined 'Challenges joined', follow 'Following',
  like 'Likes given', referral 'Referrals'
  each { key, label, count, xp, each?, of? }          // count: how many earn, cut at XP_CAPS[key]; each: what one is worth
                                                      // (none on day and auto); of: how many there are, only where it is more
total = Σ xp
levelingFromXp(xp) = { xp: progress.xp, level, progress, title }
deriveLeveling(state) = { stats, xp, sources, level, progress, title, earnedIds, earnedBadges }
```

**2.14.5b What a check-in earned: `checkinXp(state, { uris, rkeys, since, until })`**
(web P21.4). Your XP with the check-in's answers less your XP without, never below 0.
`uris` are the trackers it asked and `rkeys` the entries that answered them, `since`
and `until` when it began and ended (ISO).

```
its(at) = !(Date.parse(at) < Date.parse(since))                 // one that doesn't parse is its own
own row = its tracker in uris, its rkey in rkeys, its(createdAt)
without: every own row gone, and from the trackers in uris what `reached` holds that its(at)
         (left whole when since doesn't parse)
in both: any other row whose createdAt is after `until` is gone, so a log made after the
         check-in takes nothing from it
```

So the second check-in of a day earns less, one whose trackers had all scored
already earns 0, and an answer logged before it began isn't its own. Swift:
`Leveling.CheckinAnswers { uris, rkeys, since, until }`, which
`CheckinSummary.answers` carries, and `checkinXp(_:_:) -> Int`; 13's
`LevelingModel.earned(by:locale:)` gives the words (05's `earnedWords`).

#### 2.14.6 `levelWords({ level, title, progress })`

```
into = Number(progress?.into ?? 0); span = Number(progress?.span ?? 0)
left = span > 0 ? max(0, span - into) : 0
head = title ? `${level} · ${title}` : String(level)
xp = span > 0 ? `${into.toLocaleString()} of ${span.toLocaleString()} XP to level ${level + 1}` : ''
toNext = span > 0 ? `${left.toLocaleString()} XP to ${level + 1}` : ''
pct = span > 0 ? clamp(Math.round(into / span * 100), 0, 100) : 0
→ { head, xp, toNext, pct, into, span, left }
```

(`toLocaleString` = `formatNum` with the device locale. The doc comment's
example is now "7 · Committed" (it said "Sapling" at 80b1978); "Sapling"
does not exist in `TITLES`, and `check-social-models` still passes it in by
hand.)

#### 2.14.7 `constants/schemes.js` (verbatim)

```js
export const COLOR_SCHEMES = [
  { id: 'sky', label: 'Sky' }, { id: 'indigo', label: 'Starlight' }, { id: 'violet', label: 'Twilight' },
  { id: 'ocean', label: 'Moontide' }, { id: 'emerald', label: 'Verdant' }, { id: 'rose', label: 'Afterglow' },
  { id: 'amber', label: 'Ember' }, { id: 'slate', label: 'Mist' },
  { id: 'sunset', label: 'Horizon', unlockLevel: 3 }, { id: 'nebula', label: 'Nebula', unlockLevel: 6 },
  { id: 'aurora', label: 'Aurora', unlockLevel: 10 }, { id: 'gold', label: 'Solstice', unlockLevel: 16 },
]
export const DEFAULT_SCHEME = 'sky'
export const SCHEME_IDS = COLOR_SCHEMES.map((s) => s.id)
export const UNLOCKABLE_SCHEMES = COLOR_SCHEMES.filter((s) => s.unlockLevel)
isSchemeUnlocked(scheme, level = 1, referralPremium = false):
   unknown id → false; no unlockLevel → true; level >= unlockLevel → true; !!referralPremium → true
```

Twelve ids, kept for the `preferences.scheme` enum (01-model `PaletteScheme`);
a scheme changes nothing visible. At HEAD the source says so outright: the
app has only System, Light and Dark, nothing reads or sets
`preferences.scheme`, the referral ladder leaves the scheme rung out
(D-23), `unlockLevel` is only "the level a scheme was once a reward at",
and `isSchemeUnlocked` has no caller. The labels are kept so a stored
preference reads back with the name it was chosen by. Port the table and
`isSchemeUnlocked` for their vectors; no screen uses them.

### 2.15 `pace.js`

```
daysBetween(a, b) = Math.round((startOfDay(b) - startOfDay(a)) / 86400000)       // a, b: Date or ISO string
projectPace({ startDate, targetDate, actualPct = 0, today }):
   missing → { hasPace: false, onPace: null, expectedPct: null }
   expectedPct = elapsed / totalDays → { hasPace: true, onPace: actualPct >= expectedPct, expectedPct }
```

`startOfDay(d)` = `new Date(d)` then `setHours(0,0,0,0)`: an ISO string is
parsed by `JSDate.parse` semantics first.

Swift's `projectPace` takes `Date?` (3.8): the caller parses a stored date
first, so one that doesn't parse is nil and gives no pace. The JS's `new
Date('junk')` is an Invalid Date, `daysBetween` is NaN, and it gives `{
hasPace: true, onPace: false, expectedPct: NaN }` for a junk start or
finish-by, which no screen prints: `projectSteps.paceLine` (2.18.2), its only
caller, is `''` for a day that names no date, in both apps (C-253).

### 2.16 `clock.js`, `timeTracking.js`, `timeEntry.js`

#### 2.16.1 `clock.js`

- Device memory: key `'tracker-last-clock'`, JSON `{ [did]: trackerUri }`;
  unreadable or non-object → `{}`; `readLastClock(did)` returns a string
  value or null; `writeLastClock(did, uri)` merges and writes, swallowing
  errors. Swift: `02-store.md`'s `KeyValueStore` (UserDefaults on device, an
  in-memory store on Linux tests), same key and JSON shape.
  The memory is per DID, so it is per account as it stands (P9.1): an
  account switch reads the new DID's entry, and a sign-out keeps every
  entry, as the web does (the web never clears it). The caller passes the
  active account's DID (03 §2.2a's `tokens.activeDid()` for an App Intent).
- `elapsedSeconds(startedAt, nowMs)`: `Date.parse(startedAt || '')` not
  finite → 0; else `max(0, floor((now - t) / 1000))`.
- `timeTrackers(trackers)`: time substrate, not archived, store order.
- `armedClockTracker(trackers, running, lastUri)`: the running clock's tracker
  when found; else the live time tracker whose uri is `lastUri`; else the only
  live time tracker; else null.

#### 2.16.2 `timeTracking.js`

- `weekEntries(entries, now)`: `weekWindow(now, now)` first..last key
  (`e.value.date >= from && <= to`; an entry without a date fails both).
- `weekByCategory(entries, now, { running, trackerUri, nowMs = now.getTime() })`:
  list = week entries; when `running.trackerUri === trackerUri`: `started =
  new Date(running.startedAt || '')`; `secs = elapsedSeconds(startedAt,
  nowMs)`; valid, `secs > 0` and `dayKey(started)` inside this week → push
  `{ value: { date: dayKey(started), value: secs, choice: running.category || undefined } }`.
  Then `durationByCategory(list)` (no range), drop `seconds <= 0`, map to
  `{ label: label || 'No category', seconds, display: formatDurationPadded(seconds) }`.
- `todaySessions(entries, now)`: `sessionsForDay(entries, dayKey(now))` mapped
  `{ id: rkey || `${startedAt}-${i}`, rkey, entry, seconds, title: from && to ? `${from} to ${to}` : from || 'A session',
     subtitle: [category, note].filter(Boolean).join(' · ') || undefined, value: formatDurationPadded(seconds),
     label: from ? `the ${from} session` : 'this session' }` (`from`/`to` via `dates.hhmm`).
- `clockModel(running, trackers, { trackerUri, nowMs = Date.now() })`: no
  `running.trackerUri` → null; `{ uri, name: t?.value?.name || 'A tracker', category: running.category || null,
  categories: t?.value?.categories || [], seconds: elapsedSeconds, since: hhmm(startedAt), mine: !!trackerUri && equal, known: !!t }`.
- `stopWords(seconds, name)` = `Logged ${formatDurationPadded(seconds)}${name ? ` of ${name}` : ''}`.
- `categoryChoices(categories, current)`: a current category missing from the
  list goes first; then `{ value: c, label: c }` each; then `{ value: '', label: 'No category' }`.
- `startCategory(categories, { picked = null, last = null })`: `picked != null`
  → `picked === '' || cats.includes(picked) ? picked : cats[0] || ''`; else
  `last` when still a category; else `cats[0] || ''`.
- `segmentsFit(trackWidth, widths, { max = 4 })`: `n = widths.length`; `!n ||
  n > max || !(trackWidth > 0)` → false; `pad = trackWidth <= 360 ? 4 : 12`;
  `seg = (trackWidth - 8 - 4 * (n - 1)) / n`; every `Number(w) + 2 * pad + 2 <= seg`.
  (SwiftUI may use `ViewThatFits` instead; keep the function for parity.)
- `liveConflicts(stored, trackerUri, entries)`: `flagged` = startedAt of
  stored conflicts for that tracker; none → `[]`; else
  `findSessionConflicts({ [uri]: entries })` filtered to flagged `startedAt`.
- `conflictChoice(conflict)`: `startText = hhmm(startedAt) || 'the same time'`;
  `id = `${trackerUri || ''}::${startedAt || ''}``;
  `text = `The session that started at ${startText} was stopped on ${n === 2 ? 'two' : n} devices. Keep the stop that's right; the other ${n === 2 ? 'goes' : 'ones go'}.``
  (straight apostrophe in `that's`); options `{ value: rkey, title: `Stopped at ${hhmm(endedAt) || 'an unknown time'}`, description: formatDurationPadded(seconds) }`;
  `dropFor(keep)` = the other rkeys. Swift returns `dropFor` as a method on
  the struct.
- Category editor: `norm(s) = String(s ?? '').trim()`, `same(a, b)` =
  case-insensitive equality of `norm`.
  `categoryIssues(list)`: per row: blank → `Name it, or remove it.`; an
  earlier row the same → `${t} is there already.`; `clampCategory(t) !== t`
  (over 40 graphemes or 80 UTF-8 bytes) → `Up to 40 characters.`; else `''`.
  `renameCategory(list, i, text)` replaces index `i` with `String(text ?? '')`.
  `removeCategory(list, i)` → `{ list, removed, index }` (out of range →
  `{ list, removed: null, index: -1 }`). `restoreCategory(list, removed,
  index)`: null removed, or a same-named (non-blank) category present → the
  list unchanged; else insert at `clamp(index, 0, len)` (non-finite → end).
  `moveCategory(list, i, dir)` swaps `i` and `i + dir` when both in range (Swift
  takes the slot, `to:`, since a drag goes past more than one).
  `canAddCategory(list)` = `length < 64`.

#### 2.16.3 `timeEntry.js`

```
DAY_MIN = 1440; MIN_STEP = 5
fmtMin(v)          = m = ((Math.round(Number(v)) % 1440) + 1440) % 1440 → `${pad2(floor(m/60))}:${pad2(m % 60)}`
parseMin(raw)      = trimmed; /^(\d{1,2})\s*[:.h]?\s*(\d{2})?$/i; h = Number(g1); mi = g2 == null ? 0 : Number(g2)
                     mi > 59 → null; min(1440, h * 60 + mi)                // '730' → 450, '7h30' → 450, '99:00' → 1440, '24' → 1440
dayBefore(key)     = parseDayKey(key) setDate(-1) → dayKey, further back while that isn't an earlier day (Samoa's missing 30 December 2011; C-238)
seedFor(entry, today, now):
   entry: v = entry.value; started = v.startedAt || v.createdAt; d = started ? new Date(started) : new Date(now)
          sm = d.getHours() * 60 + d.getMinutes(); secs = Number(v.value) || 0
          → { date: v.date || dayKey(d), startMin: sm, endMin: sm + Math.round(secs / 60), category: v.choice || '', note: v.note || '' }
   none:  sm = now.getHours() * 60 + now.getMinutes() → { date: today, startMin: max(0, sm - 30), endMin: sm, category: '', note: '' }
spanMinutes(s, e)  = (((e - s) % 1440) + 1440) % 1440
crossesMidnight    = e <= s && spanMinutes(s, e) > 0
timeLocked(editing, touched) = !!editing && !touched
canSaveSession({ hasTracker = true, date, busy = false, locked = false, startMin, endMin })
                   = !!hasTracker && !!date && !busy && (locked || spanMinutes > 0)
sessionTimes(date, s, e): startedAt = new Date(`${date}T${fmtMin(s)}:00`) (local); invalid → null
                   durationSeconds = spanMinutes(s, e) * 60; endedAt = startedAt + durationSeconds * 1000
                   → { startedAt: iso, endedAt: iso, durationSeconds }
categoryOptions(categories, current) = current && !list.includes(current) ? [current, ...list] : list
```

`seedFor`'s `endMin` can exceed 1440 for an edited session that ran past
midnight (`fmtMin` wraps it on display). A typed session past midnight
belongs wholly to its start day (`sessionTimes('2026-09-19', 1380, 0)` →
23:00 to 00:00 the next day, 3600 s). JS `%` with a negative dividend is
negative: Swift uses the same double-mod formula with `Int` remainder
(`((x % 1440) + 1440) % 1440` works identically in Swift for `Int`).

### 2.17 `dataset.js`

Constants (verbatim):

```js
export const NUMERIC_FIELD_TYPES = ['number', 'rating', 'duration', 'toggle']
export const MEASURE_FIELD_TYPES = ['number', 'rating', 'duration']
export const FIELD_TYPES = [
  { id: 'number', label: 'Number', note: 'A figure you can chart and add up' },
  { id: 'text', label: 'Text', note: 'Free words, never charted' },
  { id: 'choice', label: 'Choice', note: 'One of a fixed set' },
  { id: 'rating', label: 'Rating', note: 'A number inside a range' },
  { id: 'duration', label: 'Duration', note: 'A length of time' },
  { id: 'toggle', label: 'Yes or no', note: 'Counts as 1 or 0' },
]
export const SELECT_AT = 12
export const MOVING_ERROR = 'Moving time needs h:mm:ss, mm:ss or minutes.'
const HIDDEN_VISIBILITIES = new Set(['unlisted', 'private'])     // P8.3: absent means public
```

**Phase 8 in this module.** Three things reach `dataset.js`, each only
through 07, 08 or 09's rules and each opt-in by an extra argument, so a
caller that passes nothing (a game's round fields, a challenge's template,
the key and name checks) reads and writes exactly what it did before:

- *Units* (P8.1): a number column may name a `dimension` (07
  `units.isDimension`); its stored figures are then in the dimension's base
  unit at its scale. A draft row holds `dimension` and `unitPick` (the unit
  its owner reads) in place of a typed unit and step; `serializeFields` turns
  a pick into record fields (07 `units.measureFields`); a rollup's dimension
  is never chosen, it is inferred from its expression on every save
  (`inferRollupDimension`). Every printed figure of a measured column goes
  through 07 `figures` with `{ field: key }`, every typed one back through 07
  `figureHelpers.typedToStored`. The readers take `tracker` (any holder whose
  `uri` names the owner and whose `value.fields` holds the column: the
  owner's pin reads for the owner only).
- *Private columns* (P8.3): `serializeFields(rows, { withVisibility: true })`
  writes a row's `'unlisted'` or `'private'` as the column's **last** key;
  `'public'` and anything unknown are never written. Only a form's settings
  and New tracker ask for it (05 `trackerDraft.buildFields`, a form outside a
  space). What the visibility means is 08's.
- *Workouts* (P8.5): a workout's moving time (09 `workout.isMovingField`:
  the `moving` duration column of a workout) is typed and read as a clock
  ("52:10", "1:02:05"), never "3,130 s". Private helpers:
  `movingSeconds(f, stored) = fromStored(Number(stored) || 0, f.scale || 0) * movingUnitSeconds(f)`,
  `movingStored(f, secs) = toStored(secs / movingUnitSeconds(f), f.scale || 0)`
  (09 `workout.movingUnitSeconds`: 1 for `s`, 60 for `min`, 3600 for `h`, so
  another client's minutes column still reads and writes true). A plain
  form's `s` duration reads as before ("3,130 s").

- `slug(s)`: trim, lowercase, `/[^a-z0-9]+/g → '_'`, strip leading/trailing
  `_`, first 64 characters. (`toLowerCase` is Unicode-aware; non-ASCII letters
  become `_` because they are not `[a-z0-9]`. `'  Rep Max (kg) '` → `rep_max_kg`.)
- `newField(id = generateRkey())` → `{ id, key: '', label: '', type: 'number', unit: '', scale: 0, rating: { min: 1, max: 5, labels: [] }, vocabulary: [], required: false }`
  (key order is asserted: `id, key, label, type, unit, scale, rating, vocabulary, required`).
- `detailOf(f)`: a measured number row (`type 'number'` and
  `isDimension(f.dimension)`) → only its `unitPick` (if any): `'lb ·
  required'`, `'km · optional'`; number/duration → trimmed unit (if any) + `step ${String(1 / 10 ** clamp(scale, 0, 6))}`
  (`String(0.1)` = `'0.1'`, `String(1e-6)` = `'0.000001'`, `String(1e-7)` would
  be `'1e-7'` but the clamp stops at 6); rating → `${min ?? 1} to ${max ?? 5}`;
  choice → `N choice(s)` or `no choices yet`; else the type note; then
  `required`/`optional`; joined `' · '` dropping empties.
- `serializeFields(rows, { system = viewerSystem(), withVisibility = false })`:
  ```
  for f of rows: label = trimmed; empty → skip
     key = trimmed f.key || slug(label); empty → `f${out.length + 1}`
     uniq: key, key_2, key_3, ... against keys already emitted
     field = { key, label, type: f.type || 'number' }
     f.required → field.required = true
     number && isDimension(f.dimension) → Object.assign(field, measureFields(f.dimension, isUnitOf(f.unitPick, f.dimension) ? f.unitPick : null, system))
                                          // 07: { dimension, unit: base, scale: base scale, unitOverride? (only when `system` would not give the pick) }
     number|duration → trimmed unit (if any) → field.unit; field.scale = clamp(floor(Number(f.scale) || 0), 0, 6)
     rating → min = floor(Number(f.rating.min)) finite else 1; max likewise 5; labels trimmed; any non-empty → field.labels (all, empties kept)
     choice → vocabulary trimmed, empties dropped; non-empty → field.vocabulary
     withVisibility && HIDDEN_VISIBILITIES.has(f.visibility) → field.visibility = f.visibility     // last key
  ```
  Key order of each field: `key, label, type, required?, unit?, scale?, min?, max?, labels?, vocabulary?, visibility?`
  (a measured one: `key, label, type, required?, dimension, unit, scale, unitOverride?, visibility?`:
  `{ key: 'weight', label: 'Weight', type: 'number', required: true, dimension: 'mass', unit: 'g', scale: 1 }`,
  plus `unitOverride: 'lb'` for a lb pick on metric). `system` defaults to
  07's viewer system in JS; Swift takes it as a parameter (3.8).
- `numericFieldKeys(rows)` = serialized NUMERIC keys.
- `fieldsToRows(fields, makeId, { system = viewerSystem() })`: `{ id: makeId(), key, label, type: type || 'number', unit, scale, rating: { min: f.min ?? 1, max: f.max ?? 5, labels: f.labels || [] }, vocabulary, required: !!required }`;
  a measured number column (`!f.type || f.type === 'number'`, a known
  dimension) adds `dimension`, `unitPick = pickedUnit(f, system)` (07: the
  pin, else the system's), sets `unit: ''` and `scale: decimalsFor(unitPick)`
  (both hidden while it measures); a stored `'unlisted'`/`'private'` rides
  along as `visibility` (a public column's row has no such key).
- `rollupsToRows(rollups, makeId)`: `{ id, key, label, expr }`; a measured
  rollup (`isDimension(r.dimension)`) stops there (its base unit must never
  come back as a typed one: its dimension is inferred again on save); else
  `unit` when truthy + `scale` when `!= null`.
- `isValidExpr(expr, keys)`: non-blank and parses.
- `inferRollupDimension(expr, fields = [])` (P8.1): what a rollup measures,
  or null. `measured` = `{ key → dimension }` over number columns (type
  absent or `'number'`) with a known dimension, key `trim(f.key) ||
  slug(f.label)` (draft rows may have no key yet). None measured, or a blank
  expression → null. Parse with every column's key (same key rule); a parse
  error → null. Then a degree walk over the AST (2.8.3):
  ```
  num → { deg: 0 }; var → measured ? { deg: 1, dim } : { deg: 0 }; neg → walk(operand)
  op: a = walk(left), b = walk(right) (a BAD side is BAD)
     '*' → a.deg && b.deg ? BAD : a.deg ? a : b
     '/' → b.deg ? BAD : (a.deg && right reads any column (astVars non-empty)) ? BAD : a
     '+' | '-' → a.deg || b.deg ? BAD : { deg: 0 }
  result: BAD, deg !== 1, or dim 'temperature' (affine) → null; else dim
  ```
  `reps * weight`, `sets * reps * weight`, `weight`, `2 * weight`, `-weight`,
  `weight / 2`, `(reps + 1) * weight` → `'mass'`; `weight / reps`, `reps /
  weight`, `weight + 5`, `weight - reps`, `weight * dist`, `weight * weight`,
  `reps * sets`, `temp * 2` → null.
- `serializeRollups(rows, keys, fields = [])`: map `{ key: trimmed key || slug(label), label: trimmed, expr: trimmed, unit: trimmed, scale }`;
  keep those with key, expr and a valid expression; emit `{ key, expr, label? }`
  then, when `inferRollupDimension(expr, fields)` gives a dimension, `dimension`
  and `unit: DIMENSIONS[dim].base` (07) and nothing typed; else `unit? (first
  32 UTF-16 units), scale? (clamp(floor, 0, 6) when finite)`;
  empty → `undefined` (Swift `nil`, meaning "write no `rollups` key").
  (`{ key: 'volume', expr: 'reps * weight', label: 'Volume', dimension: 'mass', unit: 'g' }`;
  `weight + 5` keeps its typed `unit: 'kg'`.)
- `ratingOptions(f)`: `min..max` (defaults 1, 5), at most 20,
  `{ id: String(n), label: labels[n - min] || String(n) }`.
- `blankDraft(fields)`: toggle → `false`, else `''`.
- `rowToDraft(fields, entry, { tracker = null })`: toggle `!!fv.value`; text `fv.text || ''`;
  choice `fv.choice || ''`; `fv.value == null` → `''`; a moving time →
  `movingText(movingSeconds(f, fv.value))` ("52:10"); a measured column →
  `inputText(tracker, storedToDisplayNumber(tracker, fv.value, { field }), { field })`
  (07: the reader's unit at its places, ungrouped, so it reads back: `'10.2'`);
  else `String(fromStored(Number(fv.value) || 0, f.scale || 0))`.
- `draftToFields(fields, draft, { tracker = null, seed = null })`: a moving
  time first: `secs = parseMoving(latinDigits(val, locale))` (09, 2.12.1); null → left out (`movingError`
  says so); `kept` = the seed row's stored value when
  `movingText(movingSeconds(f, seed.value)) === String(val).trim()`, so a time
  left as it read keeps its exact stored figure (another client's minutes);
  push `{ key, value: kept ?? movingStored(f, secs) }`. Then toggle → always `{ key, value: val ? 1 : 0 }`;
  text → `{ key, text: trimmed }` when non-blank; choice → `{ key, choice }`
  when truthy; else a figure as typed, `typedNumber(val, { locale, places })`
  (2.12.1; `places` the column's own), when not blank and not NaN →
  measured: `stored = typedToStored(tracker, n, { field: key, seeds })`
  with `seeds = [{ stored: seed's value }]` when the seed row has one (07: a
  figure left as it read keeps its stored value), pushed when non-null;
  else `{ key, value: toStored(n, f.scale || 0) }`. **Never a
  top-level `value`** (R15). ('52:10' → 3130, '1:02:05' → 3725, '52' → 3120,
  '5:75' and '0.004' → left out; 3.3 mi → 5310835 and 3.25 mi unseeded → 5230368, metres at scale 3.)
- `draftInSystem(tracker, defs, draft, seed, from, to)`: an open form whose
  reader changed units (11 §8.2); `LogSheetState.draftInSystem` in Swift.
  Text no figure is read from ("5 km"), and a figure whose stored form would
  be 2^53 or more ("1e400"), are nothing a record can hold: `draftToFields`
  leaves them out, and `unheldFigures(fields, draft, opts)` names each column
  with something typed that isn't written, so no row drops one without a word.
- `rowNeeds(missing, unheld, noun = 'row')`: why a row can't be logged yet:
  `Fill in ${labels} to log this ${noun}.` of what is empty, then
  `unheldWords(unheld)`: "Weight needs a number, like 12 or 7.5.", "Reps and
  Weight need a number, like 12 or 7.5." (7.5 in the reader's signs); '' when
  it can (00 C-271). Swift `DatasetSchema.rowNeeds(_:unheld:noun:)` and
  `unheldWords(_:)`.
- `missingRequired(fields, draft, opts = {})`: `opts` as `draftToFields`;
  required, not toggle, key not written → `{ key, label: label || key }`;
  then each of `unheldFigures`, required or not.
- `movingError(fields, draft, { tracker = null, locale })` (P8.5): the first
  moving column whose trimmed text is non-empty and `parseMoving` reads nothing
  of it, the viewer's own digits taken as 0 to 9 (`latinDigits`, 2.12.1) →
  `MOVING_ERROR`; else `''` (blank, readable, or not a workout).
- `columnUnit(field, tracker)` (private): a moving time → `''`; measured →
  `figureUnit(tracker, { field: key })`; else `field.unit`.
- `fieldDisplay(field, fv, tracker = null)`: none → `''`; toggle `Yes`/`No`; text/choice the
  string or `''`; `fv.value == null` → `''`; a moving time →
  `movingText(movingSeconds(...))`; a non-null `measuredFigureStored(tracker,
  fv.value, { field: key })` ("80.0 kg", "176.4 lb"); else
  `${formatNum(round2(real))}${unit ? ` ${unit}` : ''}`. `fieldFigure(field, fv, tracker)` = same
  without the unit (measured with `bare: true`). `round2(n) = Math.round(n * 100) / 100`.
- `fieldHead(f, tracker = null)` = `${label || key}${columnUnit ? ` (${columnUnit})` : ''}`
  ("Distance (km)", "Moving time"); `fieldKeyLine(f, tracker = null)` = that
  + `' *'` when required.
- `rollupAstsFor(rollups, keys)`: `[{ def, ast | null }]`.
- `astVars(ast)`: variable names in first-appearance order (left before right).
- `rowRollup(entry, ast, fieldScales)`: null ast → null; `vals` as in
  `rollupSeries`; any variable missing → null; `evalRollup` finite → value
  else null.
- Swift reads both as `Analytics.rollupSeries` does (2.8.1): the
  expression is `def.raw["expr"]` through JS `String(x || '')`, so a
  numeric `5` parses as its digits and a null gives a nil ast; a field
  keyed `__proto__`, or not ASCII, is left out of the values. The missing
  test reads own keys (C-179): a name such as `constructor`, `toString` or
  `__proto__` with no value of its own (a `__proto__` field never gives
  one) is missing, so the row gives nil. The JS finds the prototype's
  member there, which is not null, and evaluates it as 0: over a row with
  x = 2, `constructor + x` and `__proto__ + x` give 2 in the JS.
- `rowLine(fields, entry, { skipKey, tracker })`: every field but `skipKey` →
  `fieldDisplay(f, fv, tracker)`, non-empty, joined `' · '` ("Hill loop · 5.23 km · 2").
- `namingField(fields)` = the first `text` field or null.
- `bestPerField(fields, entries, tracker = null)`: MEASURE fields; if any has a unit, only
  those (a measured column carries its base unit, a moving time `s`); per
  field the max real value (found on record numbers) → a moving time `${label || key} ${movingText(best * movingUnitSeconds(f))}`
  ("Moving time 52:10", its longest); else `${label || key} ${measuredFigure(tracker, best, { field: key }) ?? `${formatNum(round2(best))}${unit}`}`
  ("Distance 10.2 km" on a workout, "Distance 10.00 km" on a plain form).
- `bestByName(fields, entries, { limit = 3, tracker })`: compared on record
  numbers; a measured measure prints `measuredFigure(tracker, v, { field })`
  in place of `formatNum(round2(v)) unit`. Otherwise: namer and the first MEASURE
  field with a unit (else `[]`); per row name (trimmed `text`) and value; keep
  the max per name (strictly greater replaces; the first max keeps its date);
  sort by value desc (stable), first `limit`:
  `${name} ${formatNum(round2(v))} ${unit} (${shortDate(date)})` (date part
  only when the row has a date).
- `newestFirst(entries)`: sort by `date` desc (`String(...).localeCompare`),
  then `createdAt` desc.
- `fieldScalesOf(fields)` = `{ key: scale || 0 }`.
- `headlineMeasure(fields, rollups)`: the first rollup that parses (allowed
  keys = all field keys) → `{ kind: 'rollup', key, label: label || key, unit: unit || '', ast, opts: { field: { rollup: key } } }`;
  else the first MEASURE field → `{ kind: 'field', key, label, unit, scale, opts: { field: key } }`; else null.
  Its values (`measureValue`, `weeklyVolume`) stay record numbers; `opts` is
  what 07's figures take to print one in the reader's unit (05's callers).
- `measureValue(measure, entry, scales)`: rollup → `rowRollup`; field → the
  first field value with that key and non-null value, real; else null.
- `weeklyVolume(entries, weekKeys, measure, scales)`: no measure or no keys →
  null; `prevFrom` (ms arithmetic, 2.0.1); per entry with a date and a
  measure value: inside `[first, last]` → `byDay[date] += n`; inside
  `[prevFrom, first)` → `prev += n`; no rows → null; `max = maxRow || 1`;
  `{ rows: [{ date, value, pct: value / max * 100 }] (date order), total, prev }`.
- `lastSession(entries)`: `newestFirst`, the newest date, its rows reversed
  (oldest written first); `{ date: null, rows: [] }` when none.
- `tableLayout(fields, measure)`: `namer`, `cols` = fields other than the
  namer, `asTable = cols.length > 0 && cols.length + (measure ? 1 : 0) <= 4`.

### 2.18 `project.js`, `projectSteps.js`, `completions.js`

#### 2.18.1 `project.js`

**Private fields (P8.3, D-26).** A linked form's goal may read a column
kept in the owner's personal space. Until this session has read those parts
(or where they cannot be read on this device) its rows hold only their
public values, and a goal worked out from them is a guess, never "done"
(architecture rule 9: values not read are never counted as none). The store
says what it knows as `partsState = { read, reachable }` (02
`trackerStore#getPartsState`); a caller that passes none waits rather than
guesses.

- `goalPartsHold(tracker, entries, partsState = undefined)` → `null |
  'loading' | 'unavailable'`:
  ```
  !Array.isArray(entries) || !entries.length → null      // nothing logged, or not loaded (the engine says indeterminate)
  !goalReadsPrivate(tracker) → null                      // 08: the goal reads no private column
  → privatePartsHold(tracker, entries, partsState || undefined)
       // 08: null in a space or with no private column; null when read, or when any row carries `part`
       //     (the snapshot's joined rows); else reachable (default true) ? 'loading' : 'unavailable'
  ```
  The one rule every goal reader asks (`resolveMilestones`, 2.18.3, 05's
  goal readers). A held goal is worked out from nothing
  (`deriveGoalStatus(tracker, null)`: indeterminate), never from the public
  values alone.
- `resolveMilestones(project, trackers, entriesByTracker, now?, { partsState } = {})`: per stored
  milestone (array order):
  - no `trackerUri` (falsy) → `{ ...m, done: !!m.done, linked: false, goalStatus: null, broken: false, indeterminate: false }`;
  - linked, tracker missing → `{ ...m, done: false, linked: true, goalStatus: null, broken: true, indeterminate: false }`;
  - linked, found → `entries = entriesByTracker[uri]`; `held =
    goalPartsHold(linked, entries, partsState)`; `goalStatus =
    deriveGoalStatus(linked, held ? null : entries, now ? { now } : undefined)`;
    `indeterminate = !!goalStatus.indeterminate`; `done = met === true`;
    `broken = !indeterminate && met == null` (a goalless tracker) →
    `{ ...m, done, linked: true, goalStatus, broken, indeterminate }`, plus
    `held` (as the last key) only when held. A step with no private goal
    keeps its exact keys (`id, title, trackerUri, done, linked, goalStatus,
    broken, indeterminate`); Swift: `held: PartsHold?`, nil when absent.
  Entries for a linked tracker that are absent from the map are `undefined`
  → the engine reads "not loaded" → `indeterminate` for a goal-carrying
  tracker. Swift: `entriesByTracker[uri]` optional, passed through as `nil`.
- `stepsInOrder(milestones)`: rank = `Number(m.order)` when finite and
  `order` is not `null`/`''`, else the array index; sort by rank then index
  (so an unordered step at index 0 ties a step with `order: 0` and the array
  decides). Returns the same objects.
- `missingLinkCtx(project, ctx, where = 'project')`: true when any milestone
  has a `trackerUri` and `ctx.trackers` is not an array; warns once per
  `where`: `${where}: a project with linked steps needs { trackers, entriesByTracker }; its linked steps read as not done`.
- `projectSteps(project, ctx, where)`: warn check, then `resolveMilestones(project, ctx?.trackers || [], ctx?.entriesByTracker || {}, undefined, { partsState: ctx?.partsState })`
  → `{ done: count done, total }` (without ctx a linked step is broken →
  not done; a held step is not done).
- `projectProgress(project, trackers, entriesByTracker, { partsState } = {})`
  (`partsState` passed to `resolveMilestones`; a held step is indeterminate): no steps →
  `{ percent: 0, indeterminate: false, done: 0, total: 0 }`; weight `w =
  Number(weight) > 0 ? Number(weight) : 1`; every step adds `w` to `den`; an
  indeterminate step adds nothing to `num` and makes the whole reading
  indeterminate; a done step adds `w`; `{ percent: den ? num / den : 0, indeterminate, done: num, total: den }`
  (`done`/`total` are weight sums).
- `linkedNote(m, trackers)`: not linked → `''`; tracker gone → `Linked, but that tracker is gone`;
  `m.held === 'unavailable'` → `` `Linked to ${linked.value?.name || 'a tracker'}, kept in your private space, which isn’t available here` ``
  (U+2019; checked before indeterminate);
  indeterminate (a `'loading'` hold too) → `Linked, still loading`; broken → `Linked, but that tracker has no goal`;
  else `Linked to ${name || 'a tracker'}${label ? `, ${label}` : ''}` (goal label).
- `projectSpan(project, now)`: `dates = milestones.map(doneAt || dueDate).filter(Boolean).sort()`
  (string sort); `start = startDate || dates[0] || now.toISOString()`;
  `end = targetDate || dates.last || new Date(now + 30 * 864e5).toISOString()`;
  `{ start: new Date(start), end: new Date(end) }`.

#### 2.18.2 `projectSteps.js`

- `clampStepTitle(s)` = `clampText(String(s ?? '').trim(), 200, 400).trim()`
  where `clampText(s, maxGraphemes, maxBytes)` keeps whole grapheme clusters
  while both limits hold (`Intl.Segmenter`; Swift `Character` is the grapheme
  cluster). 200 CJK characters (3 bytes each) cut to 133.
- `canLinkFrom(dest, uri)`: `target = spaceOfUri(uri)`; `!target || target === (dest || null)`
  (a public project names only public trackers; a space project names public
  ones or its own space's).
- `linkCandidates(trackers, { projectUri, space })`: not itself, not a
  project, not archived, `hasActiveGoal`, `canLinkFrom(space, uri)` →
  `{ uri, name: name || 'Untitled', goal: goalRowWords(t) || '', color, tracker }`,
  sorted by `name.localeCompare` (jsLocaleCompare). `goalRowWords` is
  05's (2.5.1), whose goal clause ends with its span on the real clock
  in JS ("24 books in all by Dec 31"). Swift:
  `linkCandidates(_:projectUri:space:now:)` passes its `now` (the store
  clock's, C-31) to `TrackerPage.goalRowWords(_:now:cal:locale:viewer:)`
  with `dates.cal`, `words.locale` and `project.engine.viewer`, the
  viewer the project models already read through `GoalEngine` (3.8).
- `goalWords(label)` (private): trim; `/^(\S+) \/ (\S+)/` → `'$1 of $2'`;
  `/\b(\d+) (day|week|month) streak\b/` → `'$1-$2 streak'` (`'14.1 / 20 km'` →
  `'14.1 of 20 km'`, `'13 day streak'` → `'13-day streak'`).
- `linkedLine(m, trackers)`: not linked, tracker gone, indeterminate or broken
  → `linkedNote`; else `line = [`Linked to ${name}`, goalWords(label)].filter(Boolean).join(' · ')`;
  done → `Done · ${line with its first character lowercased}`.
- `stepNote(m, trackers)`: linked → `linkedLine`; done with `doneAt` →
  `Done ${shortDate(isoToDate(doneAt))}`; `dueDate` → `Due ${shortDate(isoToDate(dueDate))}`; else `''`.
- `stepsModel(project, ctx)`: `stepsInOrder(resolveMilestones(project, ctx.trackers || [], ctx.entriesByTracker || {}, ctx.now, { partsState: ctx.partsState }))`
  each `{ ...m, note: stepNote, state: linked ? (broken ? 'broken' : done ? 'done' : 'linked') : done ? 'done' : 'todo' }`;
  `{ rows, done, total }`.
- `stepsMeta(model)` = `total ? `${done} of ${total}` : ''`.
- `finishByWords(project, now)`: no `targetDate` → `{ value: 'Not set', set: false }`;
  else `{ value: [shortDate(isoToDate(td)), runOut(td, now)].filter(Boolean).join(' · '), set: true }`.
- `paceLine(project, ctx, now)`: needs `startDate` and `targetDate`;
  `projectProgress(..., { partsState: ctx.partsState })`; no total, indeterminate or complete → `''`;
  `projectPace(...)` no pace → `''`, nor for a start or finish-by that names no
  date; `when = shortDate(isoToDate(targetDate))`;
  target already past (`new Date(td) < now`) → `Past ${when}, with steps to go.`;
  `onPace` → `On pace for ${when}.` else `Behind the pace for ${when}.`.
- Draft edits (all return new arrays):
  - `addStep(steps, { id, title = '', trackerUri })`: at 100 → unchanged;
    row `{ id, title: String(title ?? '') }` plus `trackerUri` when truthy,
    else `done: false`.
  - `renameStep(steps, id, title)`: title = `clampText(String(title ?? ''), 200, 400)` (no trim).
  - `removeStep(steps, id)` → `{ steps, removed, index }` (`index: -1` when absent).
  - `restoreStep(steps, removed, index)`: no removed or the id already present
    → the same array (identity); else insert at `clamp(index, 0, len)` (a
    non-finite or negative index → the end).
  - `moveStep(steps, id, dir)`: swap with the neighbour when in range (Swift takes
    the slot, `to:`, since a drag goes past more than one).
  - `linkStep(steps, id, trackerUri)`: truthy uri → drop `done`/`doneAt`, set
    `trackerUri`, keep the title only when `clean(title)` is non-empty (else
    `''`); `''`/null → `{ ...m, trackerUri: null, done: false }` (an explicit
    `null`, which a settings Save reads as "unlink"; Swift: model the draft
    row's link as a tri-state `.unchanged`/`.linked(uri)`/`.unlinked`, or keep
    a raw `JSONObject` with `.null`).
  - `linkedTitle(candidate)` = `[name, goal with its first character lowercased].filter(Boolean).join(' ')`.
  - `untitled(m)` = `!clampStepTitle(m.title) && !m.trackerUri`.
- `MAX_STEPS = 100`, `STEP_TITLE_MAX = 200`, `STEP_TITLE_MAX_BYTES = 400`.

#### 2.18.3 `completions.js`

```
completionSnapshot(trackers, entriesByTracker, { partsState, prev = null, now = new Date() } = {}):
   for t of trackers, not archived:
      not a project, goal type set → goals.set(uri, goalSignature(goal))      // P9.2: its shape, keys sorted
      held = false
      project → p = projectProgress(t, trackers, entriesByTracker, { partsState })
                held = p.indeterminate && resolveMilestones(t, trackers, entriesByTracker, undefined, { partsState }).some(m => m.held)
                complete = !p.indeterminate && p.percent >= 1 && p.total > 0
      goal type set → entries = entriesByTracker[t.uri] || []
                held = !!goalPartsHold(t, entries, partsState)
                complete = !held && deriveGoalStatus(t, entries).met === true     // real clock in JS
      !held → met.set(uri, complete)
      held && prev?.met?.has(uri) → met.set(uri, prev.met.get(uri))           // held: keep what the snapshot before said
      (held with nothing before → left out of met)
      not a project, checkpointsOf(goal).length && hasPlan(t) (P9.2, D-30):
         held → prev?.checkpoints?.has(uri) → checkpoints.set(uri, prev.checkpoints.get(uri))
         else plan = goalPlan(t, entriesByTracker[t.uri] || [], { now })
              plan → checkpoints.set(uri, Map(checkpointKey(c) → { reached: c.state === 'reached', name: c.name || '' }) over plan.checkpoints)
      number toggle → streaks.set(uri, streakMilestone(habitStreak(entries || [], 'daily', 1)))     // real clock in JS
   → { met: Map, streaks: Map, checkpoints: Map, goals: Map }
checkpointKey(c) = `${Number(c.value)}|${c.date || ''}`
goalSignature(goal) = JSON of the goal with every object's keys sorted
completionEvents(prev, next, trackers):
   !prev → []
   for [uri, complete] of next.met (insertion order):
      edited = prev.goals && next.goals && prev.goals.get(uri) !== next.goals.get(uri)   // an edit is a new baseline
      goalMet = !edited && prev.met.has(uri) && complete && !prev.met.get(uri)
      goalMet → { kind: substrate project ? 'project' : 'goal', uri }
      !edited && !goalMet && both snapshots have checkpoints for uri:
         the last key reached now that prev knew as not reached → { kind: 'checkpoint', uri, key, name }   // the furthest
      next.streaks.has(uri): ms = next.streaks.get(uri); prev.streaks.has(uri) && ms && ms > (prev.streaks.get(uri) || 0)
         → { kind: 'streak', uri, milestone: ms }
rebaseOnLoad(prev, before, after):   // web 574c75f2: the baseline after a load
    no prev or no before → after
    out = prev; for each uri in before's or after's met or streaks whose met,
    streak (absent = 0) or checkpoints differ between before and after:
      met, streaks, checkpoints and goals of it are after's (or gone with it)

completionTitle(e): project 'Project complete'; checkpoint name ? `${name} reached` : 'Checkpoint reached';
   streak `${milestone}-day streak`; else 'Goal reached'
```

Swift: ordered `[(uri, Bool)]` arrays (or an `OrderedDictionary`-free pair of
`[String]` order + `[String: Bool]`) so the event order is the tracker order;
`now` passed in for every derivation (the goal engine, the streak and
P9.2's `goalPlan`; 6, question 4).

A held goal (P8.3) is neither complete nor incomplete: left out, or carrying
the previous snapshot's value, so reading the parts later never reads as a
completion just made (`completionEvents` needs `prev.met.has(uri)`). A held
step's project is left out the same way. The watcher (11's
`GoalWatcher`) passes the store's `partsState` and its last snapshot as
`prev`.

Checkpoints (P9.2, D-30): a checkpoint is said only when `prev` knew it as
not reached, so a checkpoint added below the figure, or figures moved by a
re-scale, say nothing; a log passing two says the furthest; one that meets
the goal says only that. A held goal keeps `prev`'s checkpoint map. An edit
to the goal is never a completion: a goal whose `goalSignature` changed
since `prev` (a lower target, Start again and its Undo, Counts moved back to
Everything) takes where it stands as the new baseline, goal and checkpoints
alike. `goalSignature(goal)` is `JSON.stringify` of the goal (`null` when
absent) with every object's keys sorted and arrays kept in order, so the
same goal reads the same however its record was written; Swift: any
canonical encoding with that property (the string is only compared, never
stored). `checkpointKey` keys a plan's checkpoint, whose `value` is REAL
and whose `date` a day key or null: `'12|2026-06-30'`, a dateless one
`'12|'` (the figure through `jsNumberString`).

An account change (P9.1) starts the watcher over (11's `GoalWatcher`
baseline is reset per account, C-197): its first snapshot of the new
account has no `prev`, so it fires nothing. Even a stale `prev` could not
fire across accounts: an event needs the URI in both snapshots, and a URI
carries its DID.

### 2.19 Games: `game.js`, `gameScorecard.js`, `cricket.js`, `constants/gamePresets.js`

#### 2.19.1 `cricket.js` (verbatim rules)

```js
export const CRICKET_TARGETS = [20, 19, 18, 17, 16, 15]
export const CRICKET_KEYS = [...CRICKET_TARGETS.map((n) => `n${n}`), 'bull']   // ['n20','n19','n18','n17','n16','n15','bull']
export const MARKS_TO_CLOSE = 3
faceValue(key) = key === 'bull' ? 25 : Number(String(key).replace(/^n/, '')) finite ? that : 0
applyTurn(side, other, fieldValues):
   for fv: key must be a CRICKET key; m = max(0, floor(Number(fv.value) || 0)); 0 → skip
      toClose = min(m, 3 - side.marks[key]); side.marks[key] += max(0, toClose)
      overflow = m - max(0, toClose); overflow > 0 && other.marks[key] < 3 → side.points += overflow * faceValue(key)
cricketState(session):
   rounds = session.value.rounds || session.rounds || []; sorted by (index ?? 0) (stable)
   for r: non-empty fields → applyTurn(mine, opp, r.fields); non-empty oppFields → applyTurn(opp, mine, r.oppFields)
   decorate: closedCount = keys with marks >= 3; allClosed = closedCount === 7
   → { mine, opp, keys: CRICKET_KEYS }
cricketDecided = (mine.allClosed && mine.points >= opp.points) || (opp.allClosed && opp.points >= mine.points)
deriveCricketResult(session):
   anyPlay = mine.closedCount || opp.closedCount || mine.points || opp.points; none → null
   mineWins = mine.allClosed && mine.points >= opp.points; oppWins likewise
   only mine → 'win'; only opp → 'loss'; both → by points (equal 'draw')
   neither → points leader, equal 'draw'
markGlyph(count) = (c = max(0, floor(Number(count) || 0))) <= 0 ? '' : c === 1 ? '╱' : c === 2 ? '✕' : '⊘'
```

`anyPlay` ignores marks below three: a match with only two marks on 20 reads
`null` (no result yet). Points within one round apply `fields` before
`oppFields`, so the thrower in `fields` scores against the opponent's state
before that round's opponent marks.

#### 2.19.2 `game.js`

- `RESULT_WORD = { win: 'Won', loss: 'Lost', draw: 'Drew' }`.
- `liveMatchRkey(entries)`: entries without `endedAt` and `result`; key
  `` `${date || ''}T${createdAt || ''}` ``; the greatest key (`>=`, so a later
  array element wins a tie) → its rkey; null when none.
- `scoreScale(tracker)`: no scoring key or `aggregation === 'count'` → 0; else
  the scored round field's `scale || 0`.
- `resultModeOf(tracker)` = `v.resultMode || (v.format !== 'solo' ? 'derived' : 'none')`.
- `scoreWord(tracker)`: count → `rounds`; else the scored field's unit, or its
  label lowercased, or `''`.
- `matchRecord(tracker, entries)`: finished = `isFinishedMatch`; wins/losses/
  draws by `result`; `decisive = wins + losses`; `totals` = finite
  `gameSessionTotal(mine)` of finished matches (only when it is scored: a
  scoring key, or `aggregation === 'count'`, which needs none);
  `best` = min when `direction === 'low'` else max; `{ played: entries.length,
  unfinished: entries.length - finished.length, wins, losses, draws, decisive,
  winPct: decisive ? Math.round(wins / decisive * 100) : null, best,
  bestText: best == null ? '' : `${formatNum(best)}${word ? ` ${word}` : ''}`,
  headToHead: headToHead(finished).filter(r => r.opponent) }`.
  Note `gameSessionTotal` recomputes from rounds (the stored `value: 301` is
  not read here; 140 + 161 = 301 matches it in the bench).
- `recordLine(w, l, d = 0)` = `${w}–${l}${d ? `–${d}` : ''}` (en dash U+2013).
- `matchReading(tracker, entry, { liveRkey })`: a result → `RESULT_WORD[r] || r`;
  `live = rkey && rkey === liveRkey`; cricket → points from `cricketState`;
  else `mine` (a scoring key, or a count of rounds, which needs none) and
  `opp` (versus only); `mine == null` →
  `In play` / `Unfinished`; score `${formatNum(mine)}${versus && opp != null ? `–${formatNum(opp)}` : ''}`;
  live → `In play · ${score}`. Alias `readingOf`.
- `matchWho(tracker, entry)`: `[opponent ? `vs ${opponent}` : versus ? null : 'Solo', rounds ? `${n} round(s)|turn(s)` : null].filter(Boolean).join(' · ')`
  (cricket counts `turn`s).
- `derivedResult(tracker, session)`: none → null; cricket →
  `deriveCricketResult`; versus with a scoring key → `deriveGameResult(..., { scale: scoreScale })`; else null.
- `endButton(resultMode, picked, derived)`: manual → picked ?
  `{ label: `End as ${END_WORD[picked] || picked}`, disabled: false, result: picked }`
  : `{ label: 'Pick a result', disabled: true, result: null }`; derived with a
  derived result → `{ label: `End as ${END_WORD[derived]}`, disabled: false, result: undefined }`;
  else `{ label: 'End the match', disabled: false, result: undefined }`.
  `END_WORD = { win: 'a win', loss: 'a loss', draw: 'a draw' }`. (`undefined`
  vs `null` result: Swift `enum EndResult { case pick(String), needsPick, derived }`
  or `result: String?` plus `needsPick: Bool`.)

#### 2.19.3 `gameScorecard.js`

- `RESULTS = [{ value: 'win', label: 'Won' }, { value: 'loss', label: 'Lost' }, { value: 'draw', label: 'Drew' }]`.
- `resultModes(format = 'versus')`: solo → `[{ manual, 'I pick it' }, { none, 'No result' }]`;
  else `[{ derived, 'The scores' }, { manual, 'I pick it' }, { none, 'No result' }]`.
- `isVersus(t)` = `format !== 'solo'`; `isCricket(t)` = `entryMode === 'cricket'`;
  `roundFieldsOf(t)` = round fields that are objects with a key.
- `blankRound(fields)` → `{ mine: { key: toggle ? false : '' }, opp: same }`.
- `parseNumber(raw, { locale, places })`: a number → itself if finite else null;
  else `typedText(raw, { locale, places })` (2.12.1; `places` the column's
  scale);
  must match `/^-?\d*\.?\d+$/` (no exponent, no `+`); `Number(s)`.
- `sideValues(fields, values)`: toggle → `{ key, value: 1 }` only when `raw ===
  true`; blank → skip; text → `{ key, text: trimmed.slice(0, 300) }`; choice →
  `{ key, choice: String(raw) }`; else `parseNumber` → `{ key, value:
  toStored(n, number|duration ? scale || 0 : 0) }` (a rating stores its plain
  integer).
- `roundFromDraft(fields, draft, { versus = true })`: mine/opp side values
  (opp only when versus); both empty → null; `{ fields: mine }` plus
  `oppFields` when non-empty.
- `roundErrors(fields, draft, { versus })`: numeric non-toggle fields with a
  non-blank value that `parseNumber` rejects → `{ mine: [keys], opp: [keys] }`.
- `roundToDraft(fields, round)`: per side, toggle `!!fv && Number(fv.value) >= 1`;
  missing → `''`; text/choice the string; else `String(fromStored(...))`.
- `sideWords(fields, bag)`: per field with a value: text/choice the string;
  toggle → the label when `>= 1` else skip; else `formatNum(real)`; a part is
  `v` (plus ` ${unit}` when there is exactly one field) when the schema has one
  field or the field is a toggle, else `${label} ${v}`; joined `' · '`.
- `roundRows(tracker, session)`: `session.value.rounds` only (unlike
  `cricketState`/`gameSessionTotal`, a bare `session.rounds` is not read),
  sorted by `index ?? 0`;
  `{ index: r.index ?? i, n: i + 1, mine, opp, round }` with cricket rounds read
  by `cricketTurnWords`.
- `matchTotals(tracker, session)`: cricket → points; scoring key or count →
  `gameSessionTotal` (opp only versus); `mineText`/`oppText` via `formatNum`
  (`''` when null); `line = mineText && versus && oppText ? `${mineText} to ${oppText}` : mineText`.
- `totalUnit(tracker)`: cricket `points`; count `rounds`; the scored field's
  unit, its lowercased label, else `points`.
- `CRICKET_LABEL(key)` = `bull ? 'Bull' : String(faceValue(key))`.
- `cricketTurnWords(bag)`: cricket keys with value > 0 →
  `${label} ×${floor(value)}` joined `' · '` (the doc comment's `╱╱` example is
  stale; the code prints `×N`).
- `marksWords(n)`: `c = max(0, floor(Number(n) || 0))`; `>= 3` `Closed`; 0
  `No marks`; `1 mark` / `N marks`.
- `cricketGrid(session, pending = {}, thrower = 'mine')`: rows per key
  `{ key, label, mine: side, opp: side, pending: max(0, floor(Number(pending[key]) || 0)), scores: other side's marks < 3 }`
  where `side = { marks, glyph: markGlyph, closed: marks >= 3, words: marksWords }`
  and `other` is the side not throwing; `{ rows, mine: { points, closed: closedCount, allClosed }, opp: {...} }`.
- `pendingWords(pending)`: cricket keys with value > 0 as `${label} ×${n}`;
  one → itself; else `a, b and c`.
- `recordRows(tracker, entries)`: finished only; none → `[]`;
  `[{ Played, n }]`, then when any W/L/D: `{ label: draws ? 'Won, lost, drew' : 'Won, lost', value: recordLine }`
  and `{ Won, `${winPct}%` }` when `winPct != null`; then `Best (lowest)` /
  `Best` with `bestText` when non-empty.
- `headToHeadRows` → `{ label: `vs ${opponent}`, value: recordLine(w, l, d), games }`.
- `recentOpponents(entries, limit = 4)`: sort by `String(startedAt || createdAt || '')`
  desc; unique (case-insensitive) trimmed opponents, first `limit`.
- `matchHead(tracker, session)`: opponent → `vs ${opponent}`; versus →
  `Against someone`; else `Solo`. `oppName(session)` = opponent or `Them`.
- `gameLocks(tracker, count)`: `n = max(0, Number(count) || 0)`;
  `{ count: n, format: n > 0, cricket: n > 0 && isCricket, words: n > 0 ? `Fixed once you play: ${n} ${n === 1 ? 'match is' : 'matches are'} scored this way.` : '' }`.
- `scoreFieldOptions(rows)`: serialized fields of type number/rating/duration
  → `{ value: key, label }`.
- `draftResultMode(config)`: `fmt = format === 'solo' ? 'solo' : 'versus'`;
  `mode = config.resultMode || resultModeOf({ value: { format: fmt } })`; a
  valid mode for the format → it; else the format's first.
- `restoreRoundOps(current, removed, index)`: no removed → `[]`; `now` sorted
  by index; `at = clamp(index, 0, len)` (non-finite → end); `target = [...now[0..<at], removed, ...now[at...]]`;
  for `k < now.length` emit `{ op: 'edit', index: k, round: roundBody(target[k]) }`
  when `roundBody` JSON differs; for `k >= now.length` emit
  `{ op: 'add', round: roundBody(target[k]) }`. `roundBody(r)` =
  `{ fields: (r.fields || []).filter(f && f.key != null), oppFields?: same when non-empty }`
  (no `index`).

#### 2.19.4 `constants/gamePresets.js` (verbatim catalog)

`rf(key, label)` = a draft row `{ id: generateRkey(), key, label, type: 'number', unit: '', scale: 0, rating: { min: 1, max: 5, labels: [] }, vocabulary: [], required: false }`.

```
scoreConfig(key, label, { agg = 'sum', direction = 'high' }) → () => ({ format: 'versus', roundFields: [rf(key, label)], rollups: [],
                                                                        scoring: { key, aggregation: agg, direction }, resultMode: 'derived' })
golfConfig → { format: 'solo', roundFields: [rf('hole','Hole'), rf('strokes','Strokes'), rf('par','Par')],
               rollups: [{ key: 'vspar', label: 'vs Par', expr: 'strokes - par' }],
               scoring: { key: 'strokes', aggregation: 'sum', direction: 'low' }, resultMode: 'none' }
cricketConfig → { format: 'versus', entryMode: 'cricket', roundFields: [rf('n20','20') … rf('n15','15'), rf('bull','Bull')],
                  rollups: [], resultMode: 'derived' }                         // no scoring
GAME_TEMPLATES = [
  { id: 'custom', label: 'Custom', blurb: 'Build your own scorecard',
    config: () => ({ format: 'versus', roundFields: [rf('score','Score')], rollups: [], scoring: { key: 'score', aggregation: 'sum', direction: 'high' }, resultMode: 'derived' }) },
  { id: 'darts', label: 'Darts', blurb: '501, Cricket & more', variants: [
      { id: 'darts-501', label: '501', blurb: 'Points per visit', config: scoreConfig('score', 'Score') },
      { id: 'darts-301', label: '301', blurb: 'Shorter game', config: scoreConfig('score', 'Score') },
      { id: 'darts-cricket', label: 'Cricket', blurb: 'Close 15–20 + bull', config: cricketConfig },
      { id: 'darts-atc', label: 'Around the Clock', blurb: 'Hit 1→20 in order', config: scoreConfig('number', 'Number reached', { agg: 'last' }) } ] },
  { id: 'racket', label: 'Racket sports', blurb: 'Tennis, table tennis…', variants: [
      { id: 'tennis', label: 'Tennis', blurb: 'Sets won', config: scoreConfig('sets', 'Sets') },
      { id: 'tabletennis', label: 'Table tennis', blurb: 'Games won', config: scoreConfig('games', 'Games') },
      { id: 'pickleball', label: 'Pickleball', blurb: 'Games won', config: scoreConfig('games', 'Games') },
      { id: 'badminton', label: 'Badminton', blurb: 'Games won', config: scoreConfig('games', 'Games') } ] },
  { id: 'cards', label: 'Card / board', blurb: 'Points-based games', variants: [
      { id: 'rummy', label: 'Rummy', blurb: 'Total points', config: scoreConfig('points', 'Points') },
      { id: 'cribbage', label: 'Cribbage', blurb: 'First to 121', config: scoreConfig('points', 'Points') },
      { id: 'cards-generic', label: 'Generic points', blurb: 'Any point game', config: scoreConfig('points', 'Points') } ] },
  { id: 'golf', label: 'Golf', blurb: 'Strokes vs par', variants: [
      { id: 'golf-18', label: '18 holes', blurb: 'Full round', config: golfConfig },
      { id: 'golf-9', label: '9 holes', blurb: 'Short round', config: golfConfig } ] },
]
toDraftRoundFields(fields) = fields.map(f => ({ id: f.id || generateRkey(), key: f.key || '', label: f.label || '', type: f.type || 'number',
   unit: f.unit || '', scale: f.scale || 0, rating: f.rating || { min: f.min ?? 1, max: f.max ?? 5, labels: f.labels || [] },
   vocabulary: f.vocabulary || [], required: !!f.required }))
```

`config` is a factory so every application mints fresh row ids: Swift
`config(_ makeId: () -> String) -> GameConfigDraft`.

### 2.20 `journal.js`

```js
export const JOURNAL_LIMITS = Object.freeze({ title: 200, text: 3000, alt: 1000, choice: 100, photos: 4 })
export const JOURNAL_PAGE = 25
export const SPACE_PHOTOS = 'Photos can’t go in a private space yet.'
```

- `newestEntries(entries)`: entries with a `value.date`; sort by date desc,
  then `createdAt` desc (`String(... || '')`), then rkey desc.
- `dayHeading(date, now, locale)`: `''` for none; today `Today`; yesterday
  (`new Date(y, m, d - 1)`) `Yesterday`; else localized `{ weekday: 'long',
  day: 'numeric', month: 'long' }` (+ `year: 'numeric'` when the year is not
  `now`'s).
- `photosOf(entry)`: `value.images` array items that are truthy and have
  `image`.
- `entryName({ title, choice, time }, day)`: no day → `“${title}”` or `the
  entry at ${time}` or `the entry`; with a day: `d = Today/Yesterday`
  lowercased else the heading; `what = title ? “title” : choice ? “choice” :
  'the entry'`; `${what} from ${[d, time].filter(Boolean).join(', ')}`. The
  quotes are U+201C/U+201D.
- `journalItem(entry, { day })`: `{ id: rkey || `${date}-${createdAt || ''}`, rkey: rkey || null, date, time: dates.hhmm(createdAt), title: trimmed, text: String(note || ''), choice: String(choice || ''), photos, entry, name: entryName(...) }`.
- `journalDays(entries, { now, limit = Infinity, locale })`: `newestEntries`,
  the first `max(0, limit)` when finite; grouped by date in order:
  `{ days: [{ date, heading, items }], shown, total, more: total > shown }`.
- `photoLabel(i, n)` = `n > 1 ? `Photo ${i + 1} of ${n}` : 'Photo'`;
  `photoName(img, i, n)` = trimmed alt or `${photoLabel}, no description`;
  `stepPhoto(i, n, dir)` = `n > 0 ? clamp(i + (dir < 0 ? -1 : 1), 0, n - 1) : 0`.
- `keptPhotos(entry, removed)`: own photos minus removed indices;
  `photoRoom(kept)` = `max(0, 4 - kept.length)`;
  `imagesForEdit(entry, removed, uploaded)`: nothing uploaded and nothing
  removed → `undefined` (leave the record's images alone); else
  `[...kept, ...uploaded].slice(0, 4)` (an empty array removes them all).
- `composerBlocker(kind, { text, choice })`: choice → `''` with words or a
  pick, else `Pick one, or write a note.`; other kinds → `''` with words, else
  `Write something to save.`.
- `choiceOptions(vocabulary, current)`: trimmed non-empty vocabulary;
  `current` first when the trimmed list lacks it (untrimmed `current`
  compared); then the unique vocabulary.
- `deleteEntryWords(item)`: `n = photos.length`; what = `“${title}”` or
  `this entry`; photos = `n === 1 ? 'Its photo goes' : `Its ${n} photos go``;
  `{ title: `Delete ${what}?`, text: `${photos} with it. This can’t be undone.` }`.
- `savedWords(name, { edit })` = edit ? `Saved the entry` : `Added to ${name || 'the journal'}`.

### 2.21 `goalPace.js` (pace toward a goal; P9.2, P9.3, D-30)

Pure and derived, never stored: the same tracker and entries give the same
plan on any device, offline. The plan reads `goals.deriveGoalStatus` (its
`current`, `target`, `met`, `direction`) and `goals.goalSeriesDays`
(2.6.9), so the plan and the goal's status never disagree. Days are local
day keys (`dates.dayKey`, read back with `parseDayKey`); a goal's stored
dates are day stamps, noon UTC (`dates.dayStamp`), read with `stampDay`
(2.12.1). A dated point is reached by the END of its day and today is
compared at its START: a day's place on the line is `daysFrom(originDay,
day) + 1`, today's is `daysFrom(originDay, today)`, so the plan's first day
reads on pace. Every word takes `now` (a date's year shows when it is not
`now`'s) and the reader's figure formatter `fig` (2.21.11). All strings
are ASCII.

#### 2.21.1 Constants and days

```
MAX_CHECKPOINTS = 12
GOAL_FIGURE_KEYS = ['targetValue', 'min', 'max', 'startValue']
MS_DAY = 86400000                                              // private
daysFrom(a, b) = Math.round((parseDayKey(b) - parseDayKey(a)) / MS_DAY)
addDays(day, n): d = parseDayKey(day); d.setDate(d.getDate() + n); → dayKey(d)
```

- `daysFrom` rounds, so a day of 23 or 25 hours counts one:
  `('2026-03-28', '2026-03-30')` → 2 and `('2026-10-24', '2026-10-26')` →
  2 in London; `('2026-12-31', '2026-01-01')` → -364.
- `addDays` is `JSCalendar.addingDays` at local midnight (2.0.1): it rolls
  months and years (`('2026-03-01', -1)` → `'2026-02-28'`, `('2024-02-28',
  1)` → `'2024-02-29'`).
- A key `parseDayKey` can't read gives NaN in JS (`daysFrom`) or
  `'NaN-NaN-NaN'` (`addDays`). The store writes day keys and every goal
  day goes through `stampDay`, so only a stored entry's malformed `date`
  or a challenge's malformed day reaches it. Swift's `daysFrom` and
  `addDays` return nil there, and where the JS would carry the NaN into
  a plan or words Swift says nothing: `goalPlan` draws no line (no
  `points`, no `pace`) when a day on it doesn't parse, and
  `challengePaceWords` returns `''` where the JS prints "Behind the pace,
  250 km in NaN months gets you there." (`endDay: '2026-12-31x'`)
  (C-237). The goal's own days (its start, checkpoints and deadline)
  come through `stampDay` and today through `dayKey`, which give such a
  key only for a stamp on a noon key that names no day
  (`'2026-13-45T12:00:00Z'`) and for a day outside the years 1000 to
  9999, where `dayKey` writes a year that isn't four digits in both
  runtimes: a `now` there (`'100-06-01'`, `'10000-06-01'`,
  `'-5-06-01'`), or a stamp `stampDay` reads as a local day, one that
  isn't noon UTC on a four-digit year (`'0050-06-15T11:00:00.000Z'` is
  `'50-06-15'`, 5.12; 2.21.6). An entry's date can also reach a plan: a
  reading's first day after the start is the line's origin (2.21.6), so
  a weight read on `'2026-12-1'` after a start on Oct 1 gives the JS
  line a NaN end and "5.0 kg in NaN months" To get there; and a met
  plan's `reachedOn` is an entry's day, which `paceRows` can't print
  (2.21.9).
- Which keys those are: one off the day-key pattern (`'2026-12-31x'`,
  `'2026-12-1'`, `'junk'`), and one on it whose month is outside 1…12 or
  whose day is outside 1…31 (`'2026-13-45'`, `'2026-00-01'`). 06's
  `Groups.dayOf` passes only the pattern, so a challenge's window meets
  only the second kind. A day past its month's end that is still 31 or
  less (`'2026-02-30'`, `'2026-11-31'`) is no such key: `parseDayKey`
  rolls it on in both runtimes (Mar 2, Dec 1; Swift's reads as V8 does,
  2.12.1), and so does a noon stamp of one (`stampDay('2026-02-30T12:00:00Z')`
  is `'2026-02-30'`, read as Mar 2), though `dayStamp` never writes one.
  C-239's keys (`'2026-10-18(T00:00'`, `'2026-(10-18'`, `'2026-10-18\0'`)
  are off the pattern too, but V8 reads them as a day (local midnight on
  18 Oct and on 1 Jan, UTC midnight on 18 Oct; 2.12.1) while Swift's
  `Dates.esDay` reads none, so there the JS prints a figure and `GoalPace`
  says nothing (C-239). Only an entry's date can hold one: `Groups.dayOf`
  keeps a challenge day's first ten characters.

#### 2.21.2 Which goals build over time

```
reachAggOf(tracker, goal = goalOf(tracker)):
  goal?.basis === 'count' || sub === 'list' || sub === 'game' → 'sum'     // sub = substrateOf(tracker)
  → goal?.aggregation || 'latest'
countsWhole(tracker, goal = goalOf(tracker)):
  goal?.basis === 'count' || sub === 'list' || sub === 'game' → true
  sub === 'time' → false                                                  // seconds
  figureHelpers.goalFigureOpts(tracker, goal) → false                     // 07: a measured figure
  v = tracker?.value || {}
  sub === 'number' → !(Number(v.scale) > 0)
  sub === 'dataset' && goal?.basis === 'field' → f = (v.fields || []).find(x => x && x.key === goal.key)
                                                 → !!f && !(Number(f.scale) > 0)
  → false                                                                 // a total, anything else
readsPerDay(tracker, goal = goalOf(tracker)):
  !goal || (goal.aggregation || 'latest') !== 'latest' || goal.direction === 'decrease' → false
  → goal.cadence?.frequency === 'daily' || goal.period === 'day' || tracker?.value?.inputMethod === 'counter'
buildsOverTime(tracker, goal = goalOf(tracker)):
  goal?.basis === 'field' && workout.isMovingField(tracker, (v.fields || []).find(f => f?.key === goal.key)) → false   // 09
  → isReachedOnce(tracker, goal)
isReachedOnce(tracker, goal = goalOf(tracker)):                           // web P21.3: 2.22 asks this one, so a moving time is reached too
  !tracker || !goal || goal.type !== 'reach' → false
  sub === 'project' → false
  agg = reachAggOf(tracker, goal)
  agg === 'mean' → false
  agg === 'latest' → !readsPerDay(tracker, goal)
  → goal.scope !== 'current'
```

- What builds: a total with no period ("in all"), a count of entries, rows
  or matches, a latest reading that is not a per-day benchmark (a reading
  coming down builds even with a daily cadence: a weight down to 75 kg).
  What doesn't: an average, a total or a count over a period (`scope
  'current'`), a counter's latest or a daily cadence's (each day starts
  again), a workout's moving time, a streak, a range, a limit, a project.
- `Number(v.scale) > 0` is false for a missing or non-numeric scale, so
  such a number tracker counts whole.
- An `aggregation` that isn't a string: the JS's `reachAggOf` returns the
  value itself (`['sum']`, `5`), which equals no word, so the goal reads
  as a latest and doesn't count from its start. Swift's returns `''`, the
  value `Plan.agg` holds, so every caller's compare reads the same: no
  caller may read `'sum'` from it (2.21.8's `countFrom && reachAggOf(…)
  === 'sum'`, `startAgainGoal`, `countFromDay` given it, 05's
  `planFigureSpec`). Such a goal with `countFrom: 'start'` keeps that key
  through Start again (5.20).
- Odd input that no caller reaches (`buildsOverTime` and `goalPlan`
  refuse a goal that isn't a reach first): a dataset whose `fields` isn't
  an array (the JS throws in `countsWhole`; Swift finds no column, false),
  and a goal that isn't an object (`5`, `'reach'`) on a counter (the JS's
  `readsPerDay` is true; Swift's `Goal?` is nil, false).

#### 2.21.3 The goal's figures

```
mapGoalFigures(goal, fn):
  !goal || typeof fn !== 'function' → goal
  out = goal                                            // copied ({ ...goal }) on the first change
  for k of GOAL_FIGURE_KEYS:
     goal[k] == null || !Number.isFinite(Number(goal[k])) → skip
     next = fn(Number(goal[k]))
     next == null || !Number.isFinite(next) || next === Number(goal[k]) → skip
     out[k] = next
  Array.isArray(goal.checkpoints) && goal.checkpoints.length:
     cps = goal.checkpoints.map(c => !c || !Number.isFinite(Number(c.value)) → c
                                     next = fn(Number(c.value)); null, non-finite or === Number(c.value) → c
                                     else { ...c, value: next })
     any moved → out.checkpoints = cps
  → out
checkpointsOf(goal) = Array.isArray(goal?.checkpoints) ? goal.checkpoints.filter(c => c && Number.isFinite(Number(c.value))) : []
```

- A figure whose new value equals the old keeps its identity: it is left
  as stored, so a string `'24'` stays the string `'24'` when `fn` gives
  24 back, and only a moved figure becomes a number. A key keeps its place
  (a spread). `Number.isFinite(next)` is false for anything but a number,
  so `fn` returning a string or NaN leaves the figure.
- `checkpointsOf` keeps a checkpoint whose `value` is `null` or `''` (JS
  `Number` reads both as 0) and drops one with no `value` (NaN).
- Swift works on the goal's raw `JSONObject` (01's `Goal` lens): `fn`
  is `(Double) -> Double?`; nil, a non-finite result or the same number
  keeps the stored `JSONValue` (`.string("24")` stays a string). Each
  figure is read with `jsNumber` (2.0.4). Nothing moved returns the goal
  unchanged; no caller tests identity (they spread it).

#### 2.21.4 Checkpoints: their order and what blocks Save

```
orderCheckpoints(list, direction = 'increase'):                       // a sorted copy (stable)
  d = (Number(a.value) - Number(b.value)) * (direction === 'decrease' ? -1 : 1)
  d (non-zero and not NaN) → d
  → String(a.date || '9999').localeCompare(String(b.date || '9999'))
checkpointIssuesFor(list, { target, down = false, deadline = '', startDay = '' } = {}):
  t = Number(target)
  rows = (list || []).map(c => ({ v: c?.value == null || c.value === '' ? NaN : Number(c.value), date: c?.date || '' }))
  each row i:
    !Number.isFinite(v) → { issue: '' }
    Number.isFinite(t) && (down ? v <= t : v >= t) → { issue: 'past' }     // at or past the target
    !date → { issue: '' }
    deadline && date > deadline → { issue: 'late' }                        // after By when
    startDay && date < startDay → { issue: 'early' }                       // before the plan's start
    prior = over rows j !== i with a date, date_j < date and a finite v_j: the largest v_j (down: the smallest)
    prior != null && (down ? v >= prior : v <= prior) → { issue: 'order', prior }   // not past one dated before it
    → { issue: '' }
checkpointProblem(goal, { startDay } = {}):
  !goal || goal.type !== 'reach' → ''
  list = checkpointsOf(goal).map(c => ({ value: Number(c.value), date: stampDay(c.date) }))
  issues = checkpointIssuesFor(list, { target: goal.targetValue,
             down: goal.basis !== 'count' && goal.direction === 'decrease',
             deadline: stampDay(goal.deadline), startDay: startDay ?? stampDay(goal.startDate) })
  → the first non-empty issue, else ''
checkpointProblemCount(goal, { startDay } = {}):
  !goal || goal.type !== 'reach' → 0
  → the number of non-empty issues over the same list and options
```

- The order is toward the target first (rising: the smallest; coming
  down: the largest), then by date, an undated one last (`'9999'`); equal
  values on equal dates keep their order. A NaN difference falls to the
  date.
- Dates compare as strings (day keys, 2.0.1 fact 13). A row with no date
  is never late, early or out of order and is never another's prior; two
  rows on one day are not each other's prior.
- A count is checked rising even with `direction 'decrease'`.
- `startDay ?? …`: any string passed, `''` included, wins; only an absent
  one (Swift nil) reads `goal.startDate`.
- Swift: `checkpointIssuesFor` takes `[CheckpointProbe]` (`value:
  Double?`, nil for JS `null`, `''` or a string `jsNumber` reads as NaN;
  `date: String`) and returns `[CheckpointIssue]` (`issue: String`,
  `prior: Double?`).

#### 2.21.5 Where the plan starts

```
hasPlan(tracker, goal = goalOf(tracker)) = buildsOverTime(tracker, goal) && (!!stampDay(goal.deadline) || checkpointsOf(goal).length > 0)
planStartDay(tracker, days = [], now):
  today = dayKey(now); g = goalOf(tracker) || {}
  day = stampDay(g.startDate) || stampDay(tracker?.value?.createdAt) || days[0]?.date || today
  → day > today ? today : day
```

`planStartDay` reads the tracker's own goal, never a goal passed beside
it; `createdAt` is an instant, read as its local day (`stampDay`,
2.12.1: `'2025-06-01T10:00:00Z'` → `'2025-06-01'`); a start in the future
reads as today.

#### 2.21.6 `goalPlan(tracker, entries, { now })`

```
goal = goalOf(tracker)
!hasPlan(tracker, goal) || entries == null → null                     // not loaded: no plan
status = deriveGoalStatus(tracker, entries, { now })
!status || status.indeterminate || status.type !== 'reach' → null
series = goalSeriesDays(tracker, entries, goal); !series → null       // 2.6.9
{ agg, days, targetScale } = series
whole = countsWhole(tracker, goal)
direction = status.direction === 'decrease' ? 'decrease' : 'increase'; down = direction === 'decrease'
today = dayKey(now)
countFrom = countFromDay(goal, agg, tracker) || null                   // 2.6.5
startDay = countFrom && countFrom <= today ? countFrom : planStartDay(tracker, days, now)
deadlineDay = stampDay(goal.deadline) || null
asOf(day) = the figure on day: sum → the sum of days' values dated <= day (0 for none);
            else the last value dated <= day (null for none)            // days are in date order
hasStartValue = goal.startValue != null && Number.isFinite(Number(goal.startValue))
noReading = agg === 'latest' && !days.length && !hasStartValue
current = noReading ? null : Number(status.current) || 0
target = Number(status.target) || 0
met = !noReading && !!status.met

baseline = null; originDay = startDay
agg === 'sum'      → baseline = countFrom ? 0 : asOf(addDays(startDay, -1))
else hasStartValue → baseline = fromStored(Number(goal.startValue), targetScale)
else               → before = asOf(startDay)
                     before != null → baseline = before
                     else first = the first of days with date > startDay; first → baseline = first.value; originDay = first.date
baseline == null → originDay = null

reachedOn = met ? reachedSince(agg === 'sum' ? days : days.filter(d => !originDay || d.date >= originDay), agg, target, down) : null
reachedSince(days, agg, value, down): run = 0; since = null
   for d of days: sum → run += d.value; fig = sum ? run : d.value
                  at = down ? fig <= value : fig >= value
                  at && since == null → since = d.date; else !at → since = null
   → since                                                             // the first day of the last run at or past it

short(v) = down ? v > target : v < target
cps = orderCheckpoints(checkpointsOf(goal), direction)
        .map(c => ({ value: fromStored(Number(c.value), targetScale), date: stampDay(c.date) || null, name: String(c.name || '').trim() }))
        .filter(c => short(c.value))                                   // one at or past the target is left out
inPlan(c) = !!c.date && !!originDay && c.date >= originDay

end = null
deadlineDay && originDay && deadlineDay >= originDay → end = { day: deadlineDay, value: target, checkpoint: null }
else !deadlineDay → last = cps.filter(inPlan) sorted by date (localeCompare), then (down ? b.value - a.value : a.value - b.value); the last of them
                    last → end = { day: last.date, value: last.value, checkpoint: last }

points = []; t = 0
end && originDay:
   x(day) = daysFrom(originDay, day) + 1
   points = [{ x: 0, y: baseline }]; best = baseline; better = down ? Math.min : Math.max
   inside = cps.filter(c => inPlan(c) && c.date < end.day && c !== end.checkpoint) sorted by date (stable)
   for c of inside:
      px = x(c.date)
      then = c.date < today ? asOf(c.date) : null
      y = then != null && (down ? then > c.value : then < c.value) ? then : c.value   // a missed one bends through where it stood
      best = better(best, y)
      last = points[points.length - 1]
      px > last.x → points.push({ x: px, y: best }); else last.y = better(last.y, best)
   points.push({ x: x(end.day), y: better(best, end.value) })
   t = daysFrom(originDay, today)

pace = null
end && !noReading:
   endReached = end.checkpoint ? (down ? current <= end.value : current >= end.value) : met
   end.checkpoint && (met || endReached || today > end.day) → pace = null
   else met → pace = { state: 'met' }
   else today > end.day → pace = { state: 'past', short: Math.max(0, down ? current - target : target - current) }
   else points.length >= 2 → pace = paceAlong({ points, t, current, baseline, target: end.value, direction, whole, today })

nextGiven = false
checkpoints = cps.map(c => out = { ...c, state: 'later', reachedOn: null, toGo: null, short: null }
   noReading → out
   reached = firstAt(days, agg, c.value, down, agg === 'latest' ? originDay : null)
   !reached && agg === 'latest' && baseline != null && (down ? baseline <= c.value : baseline >= c.value) → reached = originDay || startDay
   reached → { ...out, state: 'reached', reachedOn: reached }
   inPlan(c) && c.date < today → then = asOf(c.date)
                                 { ...out, state: 'missed', short: then == null ? null : Math.max(0, down ? then - c.value : c.value - then) }
   !nextGiven → nextGiven = true; { ...out, state: 'next', toGo: Math.max(0, down ? current - c.value : c.value - current) }
   → out)
firstAt(days, agg, value, down, from): run = 0
   for d of days: sum → run += d.value; fig = sum ? run : d.value
                  from && d.date < from → continue               // the running sum still counts it
                  down ? fig <= value : fig >= value → d.date
   → null

→ { agg, whole, direction, current, target, met, noReading, startDay, originDay, baseline, countFrom,
    deadlineDay, reachedOn, end, pace, points, t, checkpoints }
```

- The plan runs from where the goal stood on its start day: a total's sum
  before that day (0 when it counts from its start), a reading's
  `startValue` when the goal names one, else its last reading on or
  before the start day, else its first reading after it, whose day then
  becomes the line's origin. A reading with no reading and no
  `startValue` is `noReading`: `current` null, no origin, no line, no
  pace, every checkpoint `later`.
- The end is By when, when it is on or after the origin. With no By when,
  the last dated checkpoint in the plan ends the line (the latest date;
  on one day, the furthest toward the target), so "10 by March" paces
  before a date is known. A By when before the origin gives no end at all.
- The line never turns back: each checkpoint's point is the better of the
  best so far and its value, or, for one already gone by that fell short,
  the figure it stood at on its day. Two checkpoints on one day merge into
  the better; the last point is the end, at least the best so far.
- A pace toward a checkpoint end is null once that checkpoint is reached,
  the goal is met or its day has gone (its row then says Reached or
  Missed). With By when: `met` once met, `past` after its day, else the
  pace along the line.
- Checkpoints: `reached` from the first day at or past it (a total counts
  every day; a reading only from the origin, or from the origin itself
  when its baseline is already past it), `missed` when dated in the plan
  before today, the first other `next` (`toGo`), the rest `later`. The
  states read `today`, the reached days only the entries.
- `current` reads `Number(status.current) || 0` (a null or NaN current is
  0) and `target` `Number(status.target) || 0`.
- Swift: `GoalPace.Plan` (3.12). `end.checkpoint` is the checkpoint's index in
  `plan.checkpoints` (the same order as `cps`), and `inside` leaves out
  that index: JS compares the object, and two checkpoints can be equal by
  value. `points` hold `x: Int` and `y: Double`; `t` is an `Int`. The
  line is broken where the origin's, the end's or today's key doesn't
  parse (`daysFrom` nil, 2.21.1): an origin day from an entry's malformed
  date; a By when, or a checkpoint that ends the line, stamped on a noon
  key that names no day (`'2026-13-45T12:00:00Z'`: `stampDay` keeps
  `'2026-13-45'`, which `deadlineDay` and `end.day` hold), or on an
  instant `stampDay` reads as a local day in a year outside 1000 to 9999
  whose key sorts after the origin as text (`'0050-06-15T11:00:00.000Z'`
  is `'50-06-15'`; the JS's end `x` is NaN and its pace `behind`: 5.20);
  or a `now` outside the years 1000 to 9999, where `dayKey` writes a
  year that isn't four digits in both runtimes (`'100-06-01'`,
  `'10000-06-01'`, `'-5-06-01'`; the JS's `t` is NaN, and Swift's
  `Dates.parseDayKey` reads none of them: 5.20). A broken line has no
  `points`, `t` 0 and no pace at all, `met` and `past` included, though
  the JS's `met` and `past` don't read the line (C-237). The rest is the JS's (`end`,
  `deadlineDay`, `baseline`, `current`, `met`, each checkpoint's state),
  and the goal's own status (`GoalEngine.deriveGoalStatus`) still says
  whether it is met, so the head is unaffected. `canStartAgain` (2.21.8)
  sees no `past`: on a broken line Start again is not offered for a By
  when gone by unmet, where the JS offers it whenever `today > end.day`,
  compared as text, gives `past` (`'100-06-01' > '0100-12-31'`: 5.20);
  a total or a count that is met is still offered, `plan.met` being the
  JS's (C-237). A checkpoint stamped on such a key shapes nothing in
  either runtime when a By when in its year ends the line (`'2026-13-45'
  < '2026-12-31'` is false as text). One inside the line whose day
  doesn't parse (a stamp `'2026-11-00T12:00:00Z'`, key `'2026-11-00'`)
  merges into the point before it, as the JS's `NaN > last.x` (false)
  does; no NaN is stored. A stamp on a day past its month's end rolls on
  in both (`'2026-02-30'` is Mar 2: 5.20).

#### 2.21.7 On pace and behind: `lineAt`, `paceAlong`

```
lineAt(points, t):
  !points.length → null
  t <= points[0].x → points[0].y
  for i in 1..<points.length: a = points[i - 1]; b = points[i]
     t <= b.x → b.x === a.x ? b.y : a.y + ((b.y - a.y) * (t - a.x)) / (b.x - a.x)
  → points[points.length - 1].y
paceAlong({ points, t, current, baseline, target, direction = 'increase', whole = false, today = null }):
  down = direction === 'decrease'
  span = points[points.length - 1].x
  raw = lineAt(points, t)
  expected = whole ? (down ? Math.ceil(raw - 1e-9) : Math.floor(raw + 1e-9)) : raw
  tol = whole ? 0 : Math.max(1e-9, Math.abs(target - baseline) * 0.001)
  ahead = down ? expected - current : current - expected
  elapsed = Math.min(span, Math.max(1, t + 1))
  daysLeft = Math.max(1, span - t)
  remaining = Math.max(0, down ? current - target : target - current)
  minDays = Math.min(14, Math.max(3, Math.round(span / 10)))
  projected = null; reachDay = null
  elapsed >= minDays && span > elapsed:
     rate = (current - baseline) / elapsed
     projected = Math.max(0, current + rate * (span - elapsed))
     whole → projected = down ? Math.ceil(projected - 1e-9) : Math.floor(projected + 1e-9)
     toward = down ? -rate : rate
     toward > 0 && remaining > 0:
        need = Math.ceil(remaining / toward - 1e-9)
        need <= span - elapsed && today → reachDay = addDays(today, need)
  on = ahead >= -tol
  → { state: on ? 'on' : 'behind', expected: raw, shown: expected,
      behindBy: on ? 0 : whole ? Math.round(-ahead) : -ahead,
      remaining, daysLeft, elapsed, span, projected, reachDay }
```

- On pace or behind: a count compares whole numbers, the line's figure
  rounded toward the start (down for a rise, up coming down, with 1e-9 of
  slack) and behind by a whole number; anything else is on pace within a
  thousandth of the plan's span (`|target - baseline| * 0.001`, at least
  1e-9). `expected` is the line's figure, `shown` the one compared (the
  bar's mark, 2.21.9).
- `elapsed` counts today (`t + 1`, at least 1, at most the span);
  `daysLeft` is at least 1; `remaining` never below 0.
- At this rate: only once a tenth of the plan has gone (`minDays`, 3 to
  14 days) and days remain (`span > elapsed`). `projected` is the figure
  at the end at the rate so far (from the baseline over `elapsed`; never
  below 0; a count rounded toward the start). `reachDay` is the day it
  would get there, only when that is moving toward the target, there is
  something left, it falls within the days left and `today` is given.
- To get there reads `remaining` over `daysLeft` (2.21.9 `rateWords`).
- Swift: `paceAlong` takes `points: [PlanPoint]` (at least one; every
  caller passes two or more), `t: Int`, `today: String?`; it returns
  `PaceAlong` (3.12), computing in `Double` (`span`, `elapsed`,
  `daysLeft` are whole).

#### 2.21.8 Start again

```
addMonths(day, n):                                                     // private
  d = parseDayKey(day); want = d.getDate()
  out = new Date(d.getFullYear(), d.getMonth() + n, 1)
  last = new Date(out.getFullYear(), out.getMonth() + 1, 0).getDate()
  out.setDate(Math.min(want, last)); → dayKey(out)                     // the same day of the month, clamped to its last
wholeMonthsTo(from, day):                                              // private
  daysFrom(from, day) < 27 → null
  for k in 1...120: end = addDays(addMonths(from, k), -1)
     end === day → k; end > day → null
  → null
restartedGoal(tracker, { now, countFrom } = {}):
  goal = goalOf(tracker)
  !goal || !hasPlan(tracker, goal) → goal
  today = dayKey(now)
  from = stampDay(goal.startDate) || stampDay(tracker?.value?.createdAt) || today
  deadline = stampDay(goal.deadline)
  start = today
  deadline && deadline < today:
     after = addDays(deadline, 1)
     after > from && daysFrom(after, today) <= 31 → start = after       // a By when gone by within the month
  moved(begin):
     move(iso): d = stampDay(iso); !d → iso
                months = wholeMonthsTo(from, d)
                → dayStamp(months != null ? addDays(addMonths(begin, months), -1) : addDays(d, daysFrom(from, begin)))
     out = { ...goal, startDate: dayStamp(begin) }
     goal.deadline → out.deadline = move(goal.deadline)
     end = stampDay(out.deadline)
     at(iso): d = move(iso); → end && stampDay(d) > end ? out.deadline : d
     Array.isArray(goal.checkpoints) → out.checkpoints = goal.checkpoints.map(c => c?.date ? { ...c, date: at(c.date) } : c)
     countFrom && reachAggOf(tracker, goal) === 'sum' → out.countFrom = countFrom
     → out
  out = moved(start)
  → start !== today && out.deadline && stampDay(out.deadline) < today ? moved(today) : out
startAgainGoal(tracker, now) = restartedGoal(tracker, { now, countFrom: reachAggOf(tracker) === 'sum' ? 'start' : undefined })
startAgainWords(tracker, now):
  next = startAgainGoal(tracker, now)
  !next || next === goalOf(tracker) → ''
  from = stampDay(next.startDate); to = stampDay(next.deadline)
  → from && to ? `Started again, it would run from ${dayText(from, now)} to ${dayText(to, now)}.` : ''
canStartAgain(plan):
  !plan || !plan.deadlineDay → false
  plan.pace?.state === 'past' → true
  → plan.agg === 'sum' && plan.met
```

- The same plan from a new start: today, or the day after a By when gone
  by within the last 31 days when that is after the old start (a year's
  goal that ended 31 Dec, started again on 3 Jan, runs from 1 Jan). If
  the moved By when would still be before today, it starts today.
- Each date moves by the plan's own span: a date that ends a whole number
  of months from the old start (27 days or more, the day before the same
  day of the month) ends that many whole months from the new one; any
  other moves by the same number of days. A checkpoint moved past the new
  By when is held at it.
- Every moved date is written as a day stamp (noon UTC, `dayStamp`); a
  date `stampDay` can't read is kept as stored. `startDate` is always
  written; `deadline` only when the goal had a truthy one; a checkpoint
  with no date is kept as it is; every other key is the goal's own.
- `countFrom` is written only when asked and the goal's reach is a total
  or a count (`reachAggOf` 'sum'); otherwise the goal's own stays (a goal
  already counting from its start keeps `'start'`). Start again asks for
  `'start'`, so a total started again counts from the new start; a
  reading never does. Nor does a goal whose `aggregation` isn't a string
  (Swift's `reachAggOf` `''`, the JS's the value itself, 2.21.2): it
  keeps its own `countFrom` (5.20).
- Offered (`canStartAgain`) when the plan has a By when and it has gone
  by unmet (`past`), or a total or a count is met before it. On a broken
  line (2.21.6) only the second: it has no `past` (C-237).
- 02's copy (`copyTracker`) calls `restartedGoal` with no `countFrom`, so
  a copy keeps the goal's Counts.
- Swift: `restartedGoal` and `startAgainGoal` return `Goal?`, nil where
  JS returns the goal itself (no goal, or no plan); a caller that needs
  the goal reads `?? t.goal` (02's copy), and 12's Start again does
  nothing on nil. A goal that moved is a new value even when it equals
  the old (JS: a new object, so the words still print), so
  `startAgainWords` tests nil, never `==`. The web's store reads the real
  clock for a copy (`now: new Date()`); Swift passes `now` (C-31).

#### 2.21.9 The words

```
PERIODS = [['day', 1], ['week', 7], ['month', 30.4375]]                // private
dayText(day, now):
  !day → ''; d = parseDayKey(day); invalid → ''
  opts = { month: 'short', day: 'numeric' }; d.getFullYear() !== now.getFullYear() → opts.year = 'numeric'
  → d.toLocaleDateString(undefined, opts)                              // en-US "Dec 31", "Jan 2, 2027"
whenText(day, now): today = dayKey(now)
  day === today → 'today'; day === addDays(today, -1) → 'yesterday'; → dayText(day, now)
cap(t) = t ? t[0].toUpperCase() + t.slice(1) : t                       // private
amountOf(fig, x) = typeof fig?.amount === 'function' ? fig.amount(x) : x   // private
spanText(days): days < 21 → `${days} days`; days < 61 → `${Math.round(days / 7)} weeks`
                → `${Math.round(days / 30.44)} months`                 // private
rateWords(remaining, daysLeft, fig, { reading = false } = {}):
  !(remaining > 0) → ''
  daysLeft <= 1 → `${fig(remaining)} today`
  per = remaining / daysLeft; lot = `${fig(remaining)} in ${spanText(daysLeft)}`
  reading → [word, len] = daysLeft > 7 ? ['week', 7] : ['day', 1]
            → Math.abs(amountOf(fig, per * len)) >= 0.05 ? `${fig(per * len, { places: 1 })} a ${word}` : lot
  first = the first of PERIODS with len <= daysLeft and amountOf(fig, per * len) >= 1
  → first ? `${fig(per * first[1], { places: 1 })} a ${first[0]}` : lot
printsSomething(fig, x) = fig(x, { bare: true }) !== fig(0, { bare: true })   // private; never by its digits, which may not be 1 to 9
behindShows(plan, fig): p = plan?.pace                                 // private
  !p || p.state !== 'behind' → false; plan.whole → p.behindBy >= 1; → printsSomething(fig, p.behindBy)
endText(plan, fig, now): e = plan?.end
  !e → ''; !e.checkpoint → dayText(e.day, now)
  → `${e.checkpoint.name || fig(e.value, { trim: true })} by ${dayText(e.day, now)}`
paceShort(plan, fig, now, { carriesFigure = false } = {}):
  p = plan?.pace; !p || p.state === 'met' → ''
  end = endText(plan, fig, now)
  p.state === 'past' → carriesFigure ? `past ${end}` : `${fig(p.short)} ${down ? 'to lose' : 'to go'}, past ${end}`
  plan.t < 1 → ''                                                       // the plan's first day says nothing
  p.state === 'on' || !behindShows(plan, fig) → 'on pace'
  → `${fig(p.behindBy)} behind the pace`
paceNote(plan, fig, toGo, now):                                         // toGo: the head's note less its full stop
  p = plan?.pace; !p || p.state === 'met' → null
  end = endText(plan, fig, now)
  p.state === 'past' → `${toGo}, past ${end}.`
  p.state === 'on' || !behindShows(plan, fig) → `${toGo}, on pace for ${end}.`
  → `${toGo}, ${fig(p.behindBy)} behind the pace for ${end}.`
paceLine(plan, fig, now):
  p = plan?.pace; !p || p.state === 'met' → ''
  end = endText(plan, fig, now)
  p.state === 'past' → cap(`${fig(p.short)} ${down ? 'to lose' : 'to go'}, past ${end}.`)
  p.state === 'on' || !behindShows(plan, fig) → `On pace for ${end}.`
  → cap(`${fig(p.behindBy)} behind the pace for ${end}.`)
paceRows(plan, fig, now):
  p = plan?.pace; !p → []
  p.state === 'met' → !plan.reachedOn → []; w = whenText(plan.reachedOn, now)
                      → [{ title: 'Reached', value: w[0].toUpperCase() + w.slice(1) }]   // not cap: w '' throws a TypeError
  p.state === 'past' → []
  rows = []; behind = behindShows(plan, fig)
  !behind && p.reachDay → rows.push({ title: 'At this rate', value: `${fig(plan.end.value, { trim: true })} by ${dayText(p.reachDay, now)}` })
  else behind && !p.reachDay && p.projected != null → rows.push({ title: 'At this rate', value: `${fig(p.projected)} by ${dayText(plan.end.day, now)}` })
  rate = rateWords(p.remaining, p.daysLeft, fig, { reading: plan.agg === 'latest' })
  rate → rows.push({ title: 'To get there', value: rate })
  → rows
checkpointRow(plan, c, fig, now):
  figure = `${fig(c.value, { trim: true })}${c.date ? ` by ${dayText(c.date, now)}` : ''}`
  value = c.state 'reached' → `Reached ${whenText(c.reachedOn, now)}`
          'missed' → c.short == null ? 'Missed' : `Missed by ${fig(c.short)}`
          'next' → `${fig(c.toGo)} ${down ? 'to lose' : 'to go'}`
          else ''
  → c.name ? { title: c.name, subtitle: figure, value } : { title: figure, subtitle: '', value }
paceMark(plan):
  p = plan?.pace; !p || (p.state !== 'on' && p.state !== 'behind') → null
  plan.direction === 'decrease' || !(plan.target > 0) → null
  → Math.max(0, Math.min(1, p.shown / plan.target))
```

`down` above is `plan.direction === 'decrease'`.

- Behind is said only when it prints: a count behind by at least 1, any
  other figure when `fig(behindBy, { bare: true })` shows a digit 1 to 9
  (a weight 0.01 kg behind, "0.0 kg", reads "on pace"). Otherwise on pace.
- At this rate says when the goal would be reached at the rate so far
  when that is on pace (`reachDay`), or where it would end when behind
  and short (`projected`); never both. A reading's To get there is per
  week with more than 7 days left, else per day, and falls back to the
  lot when the rate would print as 0.0 (`|amount| < 0.05`); anything
  else takes the first of a day, a week or a month (each no longer than
  the days left) that reads at least 1 in the reader's unit, else the
  lot ("1 books in 15 days", "4 books in 6 months").
- The words are the spec's (spec §6 "Pace toward a goal", §7): "on pace",
  "3 books behind the pace", "1 books to go, past Dec 31, 2026", "past
  Dec 31" (after a line that prints the target, 05 2.5.14), "On pace for
  Dec 31.", "Reached", "At this rate", "To get there", "Reached Apr 10",
  "Missed by 9 notes", "13 notes to go". A noun is the formatter's ("1
  books" is an owner's unit `books`, 05 2.5.14).
- `cap` upper-cases the first UTF-16 unit (every text here starts with a
  digit or an ASCII letter, so Swift's first `Character` is the same).
- `paceRows`' Reached upper-cases `w[0]` unguarded, so a met plan whose
  `reachedOn` `whenText` prints as `''` (an entry's malformed date, such
  as `'junk'` sorting after every real day) throws a TypeError in the JS;
  Swift returns `[]` there (C-237). A
  checkpoint's `Reached ${whenText(…)}` prints `Reached ` in both for a
  key that names no day (`'2026-13-45'`). For C-239's keys
  (`'2026-10-18(T00:00'`, `'2026-10-18\0'`) the JS prints the day
  (`Reached Oct 18`) and Swift `Reached ` (C-239).
- `checkpointRow` of a `next` checkpoint whose `toGo` is null prints
  `fig(0)` in Swift (`0 books to go`), where the JS passes the formatter
  `null` (the same words from a formatter that reads `Number(x) || 0`);
  `goalPlan` never makes one.
- Swift: `dayText` is `DateWords.string(_:_:)` with `.monthDayShort`
  (`"MMMd"`), or `.monthDayYearShort` (`"MMMdy"`) when the local year
  (the injected `cal`'s) differs from `now`'s (2.0.3); the locale is the
  injected one (JS `undefined`, the device's). An unreadable day is
  `''`, never "Invalid Date".

#### 2.21.10 A challenge's pace: `challengePaceWords`

```
challengePaceWords({ current, target, startDay, endDay, now, fig, whole = false, reaches = '' }):
  cur = Number(current); tgt = Number(target)
  !Number.isFinite(cur) || !Number.isFinite(tgt) || tgt <= 0 || cur >= tgt → ''
  !startDay || !endDay || endDay < startDay → ''
  today = dayKey(now); today < startDay || today > endDay → ''
  points = [{ x: 0, y: 0 }, { x: daysFrom(startDay, endDay) + 1, y: tgt }]
  p = paceAlong({ points, t: daysFrom(startDay, today), current: cur, baseline: 0, target: tgt, whole, today })
  behind = p.state === 'behind' && (whole ? p.behindBy >= 1 : printsSomething(fig, p.behindBy))
  there = reaches ? `reaches ${reaches}` : 'gets you there'
  p.daysLeft <= 1 && p.remaining > 0 → `${behind ? 'Behind the pace' : 'On pace'}, ${rateWords(p.remaining, 1, fig)} ${there}.`
  !behind → p.projected == null ? '' : p.projected >= tgt ? `On pace, ${fig(p.projected)} at this rate.` : 'On pace.'
  rate = rateWords(p.remaining, p.daysLeft, fig)
  → rate ? `Behind the pace, ${rate} ${there}.` : 'Behind the pace.'
```

A challenge counting up to a target in its window (06's
`challengeView.paceLine` passes the window's days, the challenge's
formatter `groups.challengeFigure` and, `withTarget`, the target's words
as `reaches`): nothing while on pace before At this rate starts (2.21.7:
a tenth of the window, 3 to 14 days; `projected` null), nothing once met
or outside the window. The
last day says what is left today. Swift returns `''` when either day
doesn't parse (C-237, 2.21.1). A nil day and `""` read the same, as no
day (the JS `!startDay`): 06's `paceLine` passes `Groups.dayOf`, which
gives `""` for none, and the answer is `''` either way.

#### 2.21.11 The figure formatter passed in

Every word takes `fig`, built by the caller and never by this file:
`fig(real, { places, bare, trim } = {})` prints a REAL figure in the
reader's units and nouns, and `fig.amount(real)` gives the number it
prints, in the reader's unit (absent: the real itself), so a rate's
period is picked by what the reader reads (a distance read in miles
picks its period in miles). It is 05's `trackerPage.goalFigureWords`
for a tracker (05 2.5.14) and 06's `groups.challengeFigure` for a
challenge. This file calls it four ways only: `fig(x)` (a figure), `fig(x,
{ places: 1 })` (a rate), `fig(x, { trim: true })` (a target or a
checkpoint's value) and `fig(x, { bare: true })` (`printsSomething`).
Swift: `GoalFigureFormatter` (3.12); its tests build their own (5.20).

### 2.22 `reached.js` (what a tracker reached; web D-46, P21.3)

A goal reached, one of its checkpoints, or every step of a project is written down on
the tracker's own record as it happens, in `reached` (the six tracker lexicons'
`#reached`, at most 500, oldest first): `{ kind: 'goal' | 'checkpoint' | 'project', at,
value?, startDate?, name? }`. The rest of a goal is derived and never stored; this is
stored because a target raised, a plan begun again or a step added would take it back.
Levels and badges read it (2.14.4a).

```
reachedOf(tracker) = value.reached when it is an array, else []
canWriteReached(tracker, trackers = []):
  not a project → isReachedOnce(tracker) && !goalReadsPrivate(tracker)              // 2.21.2; 08
  a project → no milestone's trackerUri names one of `trackers` whose goal reads a private column
reachedChanges(before, after, trackers, entriesByTracker, now) → [{ uri, reached }]     // before, after: completionSnapshot (2.18.3)
  !before → []
  for t of trackers, in both snapshots' met, its goalSignature the same in both:
    moved = marksOf(t, before, after); none, or !canWriteReached(t, trackers) → next
    list = reachedOf(t); for { mark, reached } of moved:
      has = some r of list is the same as mark
      !reached → drop from list what is the same as mark and whose `at` is on today's local day     // an Undo, a figure mistyped
      reached, !has, fewer than 500, inTime(…) → append { ...mark, at: now.toISOString() }
    a list of another length → push { uri, reached: list }
marksOf: met changed → { kind: project ? 'project' : 'goal', value: a project's step count, else Number(targetValue), startDate? }
           (only a whole number), reached: what it is now
         then, not a project, for each c of checkpointsOf(goal) in both snapshots' checkpoints (by checkpointKey of its REAL value
           and stampDay(date)) whose `reached` changed → { kind: 'checkpoint', value: Number(c.value), startDate?, name? (trimmed) }
the same as a mark: kind, Number(value), and stampDay(startDate) || '' equal          // the date it was to be by isn't asked
inTime: a project → true; else day = the day the figure got there (goalPlan's reachedOn, the checkpoint's reachedOn, or
        goalPace.reachedSince over goalSeriesDays): a day, no earlier than LATE_DAYS before today, with an entry of that date that
        isn't backfill and has a scoredDay (2.14.4)
```

So a goal met when it was set, or met by an edit, is never written; nor one that
imported history or a log more than a week late reached; nor one over a private column
(the record is public, D-26). Taken back the same day it comes off; after that it
stays. A list left empty is no key at all (02's `recordReached`).

Swift: `Util/Reached.swift`, `Reached(engine: GoalEngine)`:
`static of(_:) -> [JSONObject]`, `static canWrite(_:trackers:)`, `changes(before:after:
trackers:entries:now:) -> [Change]` (`Change { uri, reached: [JSONValue] }`).
02 §2.24's `ReachedRecorder` asks it. Suite: `ReachedTests`, `check-reached`'s cases.

---

## 3. Swift mapping

**As built (2026-12-25).** The code blocks below were written before the
files. Where a name, a type or a parameter differs from the Swift file, the
file is right; the differences the build noted are in this spec's log
("As built", at the end). The behaviour in §1 and §2, as corrected there, is
binding on both.

### 3.1 Files

All under `ios/Packages/TrackerKit/Sources/TrackerKit/`. No Apple-only
framework anywhere; `Foundation` only (`DateFormatter`, `Locale`, `TimeZone`,
`Calendar(identifier: .gregorian)` are in swift-corelibs-foundation /
swift-foundation on Linux).

| Path | Ports | Main types |
|---|---|---|
| `Util/Core/JSCalendar.swift` | 2.0.1 | `JSCalendar`, `JSDateParts` |
| `Util/Core/JSFormat.swift` | `format.js`, 2.0.2 | `JSFormat` (`formatNum`, `formatPlaces`, `formatFixed`, `formatCompact`, `formatReading`, `pluralize`, `relativeTime`, `timeLabel`, `dayLabel`, `namesWords`) |
| `Util/Core/DateWords.swift` | 2.0.3 | `DateTemplate` (14 cases), `DateWords` (template formatters, cached per (locale identifier, zone, template) behind a `Mutex`) |
| `Util/Core/DayValue.swift` | metrics input | `DayValue`, `EntryRef.dayValue` |
| `Util/Dates.swift` | `dates.js` (+ `routeDayWords`) | `Dates`, `WeekWindow`, `WeekColumn`, `DayBlock` |
| `Util/Duration.swift` | `duration.js` (+ `clockText`, `parseClock`) | `DurationText` |
| `Util/NumMath.swift` | `num.js` | `NumMath` |
| `Util/Labels.swift` | `labels.js` | `TrackerLabel` (C-23), `TrackerLabels` (`Entry`) |
| `Util/Metrics.swift` | `metrics.js` | `Metrics`, `PeriodTally`, `PeriodState`, `PeriodProgress`, `ForgivingStreak` |
| `Util/Analytics/Analytics.swift` | `analytics.js` (series, buckets, calendar, distributions, time) | `Analytics`, `SeriesPoint`, `Bucket`, `CalendarCell`, `ChoiceShare`, `CategoryTime`, `DaySession`, `SessionConflict`, `BucketPeriod`, `BucketAggregation` |
| `Util/Analytics/Rollup.swift` | the rollup engine | `RollupAST`, `RollupParseError`, `Rollup` (`parse`, `eval`, `vars`; the tokenizer and the parser are internal) |
| `Util/Analytics/GameAnalytics.swift` | game helpers of `analytics.js` | `GameAnalytics`, `MatchSide`, `HeadToHeadRow`, `ResultShare` |
| `Util/Goals/GoalEngine.swift` | `goals.js` | `GoalStatus`, `GoalEngine`, `GoalSeries` (P9.2, 2.6.9) |
| `Util/Goals/GoalForm.swift` | `goalForm.js` | `GoalFormModel`, `GoalFormDraft`, `GoalContext`, `GoalBinding`, `GoalBindingOption`, `GoalKindWords` (measured and workout bindings, P8.1, P8.5), `CheckpointRow`, `ReachKept` (P9.2, P9.3) |
| `Util/Goals/GoalText.swift` | `goalText.js` (+ `goalScaleOf`, `goalMeasure.unit`) | `GoalText` |
| `Util/Goals/GoalPace.swift` | `goalPace.js` (P9.2, P9.3, 2.21) | `GoalPace` (with `Plan`, `PlanEnd`, `PlanPoint`, `PlanPace`, `PaceState`, `PaceAlong`, `PlanCheckpoint`, `CheckpointState`, `CheckpointProbe`, `CheckpointIssue`, `PaceRow`, `CheckpointWords`), `GoalFigureFormatter` |
| `Util/Readings.swift` | `readings.js` | `Readings`, `SoloFigure`, `RunningTotal`, `WeekNumberFigures`, `QuickInput` |
| `Util/Leveling/Leveling.swift` | `leveling.js` | `XPWeights`, `LevelCurve`, `LevelProgress`, `LevelTitle`, `Badge`, `LevelStat`, `LevelStats`, `XPSource`, `LevelingInput`, `Leveling`, `LevelingSummary` |
| `Util/Leveling/LevelText.swift` | `levelText.js` | `LevelWords` |
| `Util/Reached.swift` | `reached.js` (P21.3, 2.22) | `Reached` (with `Change`) |
| `Model/Schemes.swift` | `constants/schemes.js` | `ColorSchemeDef`, `ColorSchemes` (ids = 01-model `PaletteScheme`) |
| `Util/Pace.swift` | `pace.js` | `Pace`, `ProjectPaceResult` |
| `Util/Time/ClockMemory.swift` | `clock.js` | `ClockMemory` (over 02-store `KeyValueStore`), `Clocks` |
| `Util/Time/TimeTracking.swift` | `timeTracking.js` | `TimeTracking`, `CategoryWeek`, `SessionRow`, `ClockModel`, `CategoryChoice`, `ConflictChoice`, `RemovedCategory` |
| `Util/Time/TimeEntry.swift` | `timeEntry.js` | `TimeEntryForm`, `TimeEntrySeed`, `TypedSessionTimes` |
| `Util/Dataset.swift` | `dataset.js` | `DatasetSchema`, `FieldDraftRow`, `RollupDraftRow`, `FieldTypeInfo`, `RowDraft`, `HeadlineMeasure`, `WeeklyVolume`, `TableLayout` (+ `movingError`, `inferRollupDimension`, P8.1, P8.5) |
| `Util/Project/Project.swift` | `project.js` | `ResolvedMilestone`, `ProjectModel`, `ProjectProgress`, `ProjectSpan` (+ `goalPartsHold`, P8.3) |
| `Util/Project/ProjectSteps.swift` | `projectSteps.js` | `ProjectSteps`, `StepState`, `StepRow`, `StepsModel`, `LinkCandidate`, `StepDraft`, `StepLink` |
| `Util/Completions.swift` | `completions.js` | `CompletionSnapshot`, `CompletionEvent`, `Completions`, `CheckpointMark` (P9.2) |
| `Util/Games/Cricket.swift` | `cricket.js` | `Cricket`, `CricketSide`, `CricketState` |
| `Util/Games/Game.swift` | `game.js` | `GameModel`, `MatchRecord`, `EndButton` |
| `Util/Games/GameScorecard.swift` | `gameScorecard.js` | `Scorecard`, `RoundDraft`, `RoundErrors`, `RoundRow`, `MatchTotals`, `CricketGrid`, `RecordRow`, `GameLocks`, `RoundRestoreOp` |
| `Model/GamePresets.swift` | `constants/gamePresets.js` | `GameTemplate`, `GameVariant`, `GameConfigDraft`, `GamePresets` |
| `Util/Journal.swift` | `journal.js` | `Journal`, `JournalItem`, `JournalDay`, `JournalPage` |
| `Util/Checkin/CheckinModel.swift` | `checkin.js` (days, schedules, PRNG, rkeys, records, slots, states) | `CheckinModel`, `NormalizedSchedule`, `CheckinDevice`, `CheckinWindow`, `CheckinPRNG`, `OccurrenceRecord`, `ReadOccurrence`, `CheckinSlot`, `SlotState`, `OccurrenceState`, `CatchUp`, `StartTarget`, `SlotProgress`, `RankedCheckin`, `CheckinOptions` |
| `Util/Checkin/CheckinQueue.swift` | `checkin.js` queue | `QueueItem`, `QueueProgress`, `QueueStatus` |
| `Util/Checkin/CheckinStreak.swift` | `checkin.js#streak` | `CheckinStreak`, `StreakResult` |
| `Util/Checkin/CheckinFlow.swift` | `checkinFlow.js` | `CheckinFlow`, `CardKind`, `RatingOption`, `QuickPick`, `AmountSeed`, `WeekSeries`, `AnswerReading`, `AnswerInput`, `SequenceItem`, `FlowAction`, `PrivacySentence`, `StreakWords`, `RowChanges` |
| `Util/Checkin/CheckinFlowMerge.swift` | `checkinFlowMerge.js` | `OccurrenceMerge` |
| `Util/Checkin/CheckinSetup.swift` | `checkinSetup.js` | `CheckinSetup`, `CheckinDraft`, `DraftSlotPatch`, `DaysPhrase`, `CheckinRow`, `TrackerChoice`, `OrderRow`, `DraftErrors`, `PauseState` |
| `Util/Checkin/Reminders.swift` | `reminders.js` | `Reminders`, `ReminderSchedule`, `ReminderEligibility`, `ReminderRowInput`, `ReminderRow` |

Tests (00 §4.6): `Tests/TrackerKitTests/Util/Core/{JSCalendarTests,
JSFormatTests}.swift` (`JSFormatTests` also holds the `DateWords` cases),
and under `Tests/TrackerKitTests/Util/`, each in the subfolder of its
source file (`SchemesTests` sits in `Util/`, though its source is
`Model/Schemes.swift`), `{DatesTests, DurationTests, NumMathTests, LabelsTests,
MetricsTests, AnalyticsTests, RollupTests, GameAnalyticsTests,
GoalEngineTests, GoalFormTests, GoalTextTests, GoalPaceTests, ReadingsTests,
LevelingTests, ReachedTests, LevelTextTests, SchemesTests, PaceTests, TimeTrackingTests,
TimeEntryTests, DatasetTests, ProjectTests, ProjectStepsTests,
CompletionsTests, CricketTests, GameTests, GameScorecardTests,
JournalTests, CheckinModelTests, CheckinStreakTests, CheckinFlowTests,
CheckinFlowMergeTests, CheckinSetupTests, RemindersTests,
PushScheduleParityTests}.swift`, with the vectors of section 5. The
`occurrenceRkey` and `isValidCheckinId` rows of 5.2 are 01's
`RecordKeyTests`. Every test sets
`JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)` and a fixed
`Locale(identifier: "en_US")` unless the vector names another.

Conventions for every file:

- Value types; `Sendable`; no global mutable state (the warn-once set of
  `project.missingLinkCtx` lives in a `Mutex<Set<String>>`, or the caller
  passes a logger).
- Inputs are the 01-model envelopes (`TrackerRef`, `EntryRef`,
  `OccurrenceRef`) and lenses (`TrackerValue`, `EntryValue`, `Goal`,
  `Cadence`, `FieldDef`, `RollupDef`, `FieldValue`, `GameRound`, `Milestone`,
  `CheckinDef`, `PauseStretch`). Utilities never decode JSON themselves.
- `entriesByTracker: [String: [EntryRef]]`; `trackers: [TrackerRef]`; a lookup
  `[String: TrackerRef]` is built inside where the JS builds a `Map`.
- Day keys are `String` (`typealias DayKey = String`); validate with
  `CheckinModel.isDay` / `LocalDay.isValid` exactly where the JS does.
- Where JS returns `null` Swift returns `nil`; where JS returns `undefined` to
  mean "leave the record alone" (`serializeRollups`, `imagesForEdit`) Swift
  returns `nil` and the caller omits the key.
- Enums with `String` raw values equal to the JS strings, `CaseIterable`, and
  the JS order (`CardKind.allCases` = `CARD_KINDS`).
- Copy strings are `static let` constants with the exact characters (U+2019
  apostrophes, U+2013 en dashes, U+00D7 ×, U+2026 …, U+201C/D quotes, the
  `←` arrow).
- **Phase 8 inputs (web P8.1 to P8.6).** The JS reads three things these
  modules never own; Swift passes each in explicitly:
  - *The units viewer.* JS keeps a module-level viewer (07
    `units.setUnitsViewer({ system, did })`, set by the store inside `set()`,
    read by every `figures` call). Swift has no global mutable state (00
    §6.2), so every 04 type that prints or types a measured figure holds a
    `viewer: UnitsViewer` (07's value: the reader's system and DID; the
    owner's pin reads only when the DID owns the record) next to its `cal`
    and `locale`: `CheckinFlow`, `GoalEngine`, `GoalText`, `GoalFormModel`,
    `Readings`, `DatasetSchema`, and through `GoalEngine` the project and
    completion models. Functions that were `static` and now read a figure
    become instance methods (marked below). The composition root builds them
    from the store's current viewer; a viewer change rebuilds them (they are
    values). The viewer has no default anywhere (07's C-156): JS's
    "no viewer set: the device's region" is the store's
    `TrackerStore.unitsViewer` (02), whose system falls back to the
    device's region and whose DID is nil signed out; a test builds its
    own `UnitsViewer(system:did:)`.
  - *What the store knows of the private parts.* `partsState: PartsState`
    and the hold it gives, `PartsHold` (`loading`, `unavailable`). Both are
    08's types (`Util/Privacy/PrivateInputs.swift`); the store fills the
    state (02 `getPartsState`), and 08 `FieldPrivacy.privatePartsHold`
    decides the hold. Its default, `PartsState()` (`read: false,
    reachable: true`), is what JS's absent argument means (`partsState ||
    undefined` reaches 08's defaults), so every 04 parameter defaults to it.
  - *09's workout words* (`Util/Workouts/Workout.swift`, C-183).
    `Workout.isWorkout`, `sportOf` (`-> Workout.Sport?`, nil for anything
    not a workout), `storedSportOf` (`-> String?`), `sportEntry(of:)`
    (`sportOf ?? Workout.fallback`: its `question`, `noun`, `label`,
    `plural`), `rowFigure(_:_:system:owner:viewer:)`, `countWords(_ n:
    Double?, _ sport: Workout.Sport)`, `isMovingField(_:_ field:
    JSONObject?)`, `movingText`, `movingUnitSeconds(_ column: JSONObject?)`,
    `parseMoving` (`-> Int?`). Those that read a tracker (`isWorkout`,
    `sportOf`, `storedSportOf`, `sportEntry(of:)`, `rowFigure`,
    `isMovingField`) take a `WorkoutSubject` (09: `init(_ record:
    TrackerRef)`, `init(substrate:uri:did:holder:)`, `init(jsObject:)`) and
    have a `TrackerRef?` overload, so 04 passes its `TrackerRef` as is;
    `countWords`, `movingText`, `movingUnitSeconds` and `parseMoving` take
    no subject. A draft's shape (`GoalContext.spec`) is
    `WorkoutSubject(substrate:holder:)`. A sport is resolved once at the
    call site (`sportEntry(of:)`, or `Workout.sportEntry(_ id:)` for a
    stored id) and every words call takes that `Sport`, never a string:
    where the JS reads `sportOf(tracker).noun` on a workout, Swift reads
    `Workout.sportEntry(of: t).noun`, and `WORKOUT_FALLBACK` is
    `Workout.fallback`. And 07's `Figures`
    (`isMeasured`, `figureUnit`, `figureStep`, `figureDecimals`,
    `measuredFigure`, `measuredFigureStored`, `recordToDisplay`,
    `displayToRecord`, `storedToDisplayNumber`, `displayNumberText`,
    `pickName`) with their opts value `FigureOpts` (`{}`, `{ field: key }`,
    `{ field: { rollup: key } }`, `trim`, `bare`, `owner`), and
    `FigureHelpers` (`measuredOf`, `goalFigureOpts`, `goalFigure`,
    `inputText`, `typedToStored`, `itemTracker`). What 07's figures read a
    measure from is a tracker or a bare shape (`{ fields, rollups,
    entryMode?, sport? }`, a draft's or a binding's); 07 names that
    `FigureHolder`, a struct, not a protocol: a tracker passes
    `FigureHolder(trackerRef)` (07's `init(_ record: RepoRecord)`), a bare
    shape `FigureHolder(uri:did:value:)`. 04's signatures keep taking
    `TrackerRef` and build the holder at the call; only `GoalContext.spec`
    and `GoalFormModel.context(spec:)`, which take a draft's shape, hold a
    `FigureHolder?` themselves.
  `UnitSystem` is 01-model's enum (`metric`, `imperial`), which 07
  extends; `UnitsViewer`, `FigureHolder`, `FigureOpts` (with 07's
  `FieldRef` for `{ field: key }` and `{ field: { rollup: key } }`) and the
  `Figures` and `FigureHelpers` namespaces are 07's
  (`Util/Measure/Measure.swift`, `Figures.swift`, `FigureHelpers.swift`);
  `PartsState`, `PartsHold` and `FieldPrivacy` are 08's; `Workout`,
  `WorkoutSubject` and `Workout.Sport` are 09's (C-138).
- **The account (P9.1).** An account switch (03 §2.2a: the same stores
  rebound in process, not a reload; 02 C-127) is a viewer change:
  the DID changes, so the composition root rebuilds every 04 value from
  the rebound store (C-197), and no 04 type keeps an account across
  it. Each per-account input (the device settings of 2.1, the clock
  memory of 2.16.1, the viewer, the parts state) comes from the active
  account's store.

### 3.2 Core

```swift
// Util/Core/JSCalendar.swift
public struct JSDateParts: Sendable, Hashable {
    public var year: Int, month0: Int, day: Int, hour: Int, minute: Int, second: Int, millisecond: Int
    public var weekday0: Int        // getDay(): 0 = Sunday
}
public struct JSCalendar: Sendable, Hashable {
    public let timeZone: TimeZone
    public init(timeZone: TimeZone)                                 // no default (C-31)
    public static var current: JSCalendar { get }                   // the composition root's
    /// new Date(y, m0, d, h, mi, s, ms): MakeFullYear (0...99 → 1900 + y), MakeDay/MakeTime overflow,
    /// ECMAScript local→UTC disambiguation (2.0.1).
    public func make(_ y: Int, _ m0: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0, _ s: Int = 0, _ ms: Int = 0) -> Date
    func makeRaw(_ y: Int, _ m0: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0, _ s: Int = 0, _ ms: Int = 0) -> Date   // internal: no MakeFullYear
    public func parts(of date: Date) -> JSDateParts
    public func startOfDay(_ date: Date) -> Date                    // setHours(0,0,0,0), through makeRaw
    public func addingDays(_ n: Int, to date: Date) -> Date         // setDate(getDate() + n), keeps wall time, makeRaw
    public func addingMonths(_ n: Int, to date: Date) -> Date       // setMonth, makeRaw
    public func addingYears(_ n: Int, to date: Date) -> Date        // setFullYear, makeRaw
    public func startOfWeek(_ date: Date) -> Date                   // Monday 00:00
    public func dayKey(_ date: Date) -> String                      // `${y}-${MM}-${dd}` (year unpadded)
    /// new Date(`${key}T00:00:00`) and new Date(`${key}T${HH:MM}:00`), through makeRaw (`0050-01-01` is year 50);
    /// nil when V8 would give Invalid Date (month 1...12, day 1...31, hour ≤ 24 and 24 only with :00, minute ≤ 59;
    /// overflow rolls like V8: 2026-02-31 → 2026-03-03).
    public func parseLocal(day key: String, hour: Int = 0, minute: Int = 0) -> Date?
    public var gregorian: Calendar { get }   // for the Apple APIs that take a Calendar (HealthKit, notification triggers); never the JS maths
}
```

```swift
// Util/Core/JSFormat.swift
public enum JSFormat {
    public static func formatNum(_ n: Double?, locale: Locale) -> String           // 2.0.2
    public static func formatPlaces(_ n: Double, _ places: Int, trim: Bool = false, locale: Locale) -> String   // grouped
    public static func formatFixed(_ n: Double, _ places: Int, trim: Bool = false, locale: Locale) -> String    // not grouped
    public static func formatCompact(_ n: Double?, locale: Locale) -> String
    public static func formatReading(_ value: Double?, unit: String, dash: String = "—", locale: Locale) -> String
    public static func pluralize(_ n: Int, _ one: String, _ many: String? = nil) -> String
    public static func relativeTime(_ iso: String?, now: Date, locale: Locale, cal: JSCalendar) -> String
    public static func timeLabel(_ iso: String?, locale: Locale, cal: JSCalendar) -> String
    public static func dayLabel(_ dateStr: String, now: Date, cal: JSCalendar, locale: Locale) -> String
    public static func namesWords(_ names: [String?]) -> String       // "A, B and C", "A, B, C and 2 more" (P8.4)
    public static let invalidDate = "Invalid Date"                    // an Invalid Date's words (2.0.3)
}

// Util/Core/DateWords.swift
public enum DateTemplate: String, Sendable, CaseIterable { case weekdayLong = "EEEE", weekdayDayMonth = "EEEEdMMMM",
    weekdayDayMonthYear = "EEEEdMMMMy", dayMonthLong = "dMMMM", dayMonthLongYear = "dMMMMy", monthLong = "MMMM",
    monthLongYear = "MMMMy", monthDayShort = "MMMd", monthDayYearShort = "MMMdy", dayMonthShort = "dMMM",
    monthYear2 = "MMMyy", weekdayMonthDayShort = "EEEMMMd", weekdayMonthDayYearShort = "EEEMMMdy", hourMinute = "jmm" }
public struct DateWords: Sendable {
    public let locale: Locale; public let cal: JSCalendar
    public init(locale: Locale, cal: JSCalendar)
    public var timeZone: TimeZone { get }                              // cal.timeZone
    public func string(_ date: Date, _ template: DateTemplate) -> String
    public func parts(_ date: Date, _ template: DateTemplate) -> [DatePart]   // formatToParts (2.0.3)
    // internal: makeFormatter(identifier:zone:template:), webLocale, webLocaleIdentifier, numericHour, pieces
}
public struct DatePart: Sendable, Hashable {
    public enum Kind: Sendable, Hashable { case day, month, literal, other }
    public var kind: Kind; public var value: String
    public init(kind: Kind, value: String)
}

// Util/Core/DayValue.swift
/// `{ value: { date, value } }` as the metric pipeline reads it. value == nil: absent, JSON null or not a number.
public struct DayValue: Sendable, Hashable { public var date: String?; public var value: Double? }
public extension EntryRef { var dayValue: DayValue { get } }   // date: value.date; value: raw["value"]?.doubleValue
```

`dayValue` reads only a JSON number: a string `value` (`"5"`, `"60"`) is
nil, no value, where the JS's `Number()` in the metric pipeline would
count it. The lexicon declares `value` an integer and no writer stores a
string (open question 6).

Two gaps in the built K1.1 files, found by K2.1's differential run and
left for a K1.1 follow-up (neither is reachable from a record or a
screen today):

- `DateWords` formats with a Gregorian calendar that switches to Julian
  before 15 October 1582, where JS is proleptic Gregorian (`shortDate`
  of `1582-10-09`: JS `Oct 9`, Swift `Sep 29`; 280 cases). `Date.distantPast`
  (year 1) is not early enough as the formatter calendar's
  `gregorianStartDate` (closed since, with the month and day clamps below:
  k11's follow-up, 2026-12-22);
  `Date(timeIntervalSince1970: -8.64e12 - 864e3)`,
  just before JS's first date, matched V8 in K2.2's probe on Linux
  Foundation. `Analytics.bucketLabel` reaches it too, and so do
  `GoalPace.dayText`, `whenText`, `paceRows` and `checkpointRow`, and
  GoalText's words over `DateWords` (`goalSpan`, `specLine`'s project
  date): a day in the year 50 prints `Jun 17, 50` where the JS prints
  `Jun 15, 50` (K2.2 wave 3's run; the same fix covers them).
- `JSEpoch.localMs` clamps the month and day at ±10⁸, so
  `JSCalendar.addingDays` and `addingMonths` are wrong for a jump of
  about 10⁸ days or more within the range, and `Dates.shiftWeek` inherits
  it past |delta| ≈ 1.4·10⁷ (it returns a `Date`, so it can't say Invalid
  Date either). `Dates.plusDays` avoids it (2.12.1). The fix: clamp only
  past ±(10⁸ + 400,000·366), or work on the day count.

Three more, found by K2.2 wave 1's differential runs, also for K1.1's
owners (none reached from a record a writer makes):

- On Linux, `DateWords` traps (SIGILL inside `DateFormatter`) for a zone
  ID that tzdata keeps only as a backward link, such as
  `America/Godthab` or `Asia/Calcutta`, and `Analytics.bucketLabel`
  reaches it. A fix could make the zone ID canonical first. Darwin is
  untested.
- Labels in `hi-IN` and `ru-RU` differ from Node's, and so (found by
  K2.2 wave 3) does September's short month in `en_GB`: "Sep" in Swift
  on Linux, "Sept" in Node 22 (ICU 78.3, CLDR 48), in every date
  `DateWords` prints, `GoalPace`'s and `GoalText`'s included. Both come
  from the ICU data (00 §6.4 pitfall 12).
- `JSCalendar` clamps near JS's first date (`-271821-04-20` and `-21`),
  where the JS gives an Invalid Date; its documentation accepts this.

Linux Foundation's bundled zone data (2025b under Swift 6.4.1) also lags
Node 22's tzdata 2026e in a few zones and spans, which 00 §4.6 lists
whole: `Africa/Casablanca` and `El_Aaiun` at UTC+0 from 2026-09-20,
`America/Vancouver`, `Edmonton`, `Inuvik` and `Winnipeg` each winter from
2026-11-01 (2.12.1), `Europe/Chisinau` for an hour at each clock change
from 2022, `Europe/Dublin` from 1925-09-20 to 1925-10-04, `Asia/Tehran` on
26 and 27 May 1979, `America/Bogota` on 2 and 3 May 1992,
`America/Tijuana` in 1953 and 1961 to 1975, and the links to them. A
suite pins a vector in one of those zones on those dates only by
`TimeZone.timeZoneDataVersion`, as
`DatesTests.stampDayRows` pins Casablanca's 1 October 2026 (5.12): Node
and Linux read it differently, and Darwin carries zone data of its own
(00 §4.6).

### 3.3 Small modules

```swift
// Util/Dates.swift  (dates.js; built at K2.1)
public struct WeekColumn: Sendable, Hashable { public var key: String, label: String, long: String, short: String; public var today: Bool, future: Bool
    public init(key:label:long:short:today:future:) }
public struct WeekWindow: Sendable, Hashable { public var start: Date, end: Date; public var cols: [WeekColumn]
    public init(start:end:cols:) }
public struct DayBlock: Sendable, Hashable { public var date: String, label: String, sub: String; public var count: Int; public var items: [EntryRef]   // date: String(value.date) for a non-string
    public init(date:label:sub:count:items:) }
public struct Dates: Sendable {
    public let cal: JSCalendar; public let words: DateWords
    public init(cal: JSCalendar, words: DateWords)   // public, as 05 and 07 build it per call (C-31; settled by the fold)
    public static let dayShort = ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"]
    public static let dayLong = ["Sunday","Monday","Tuesday","Wednesday","Thursday","Friday","Saturday"]
    public func dayKey(_ d: Date) -> String
    public func parseDayKey(_ key: String) -> Date?                   // V8's date-only forms (2.12.1), through the internal esDay(_:)
    public func dayName(_ d: Date) -> String; public func dayName(_ key: String) -> String
    public func isoWeek(_ d: Date) -> Int
    public func weekWindow(anchor: Date, now: Date) -> WeekWindow
    public func shiftWeek(_ anchor: Date, by delta: Int) -> Date
    public func weekDays(now: Date) -> [(key: String, date: Date, label: String, today: Bool)]
    public func dateToIso(_ typed: String?) -> String?
    public func isoToDate(_ iso: String?) -> String
    public static func dayStamp(_ key: String?) -> String?            // P9.2: a goal's day as noon UTC; nil for anything but a real YYYY-MM-DD
    public static func dayStamp(raw: JSONValue?) -> String?           // String(key || ''): jsTruthy, then jsString
    public func stampDay(_ iso: String?) -> String                    // P9.2: a noon-UTC stamp's own day (internal noonStampDay), else isoToDate
    public func stampDay(raw: JSONValue?) -> String                   // falsy → "", else jsString
    public func plusDays(_ n: Int, from: Date) -> String; public func plusDays(_ n: Int, fromDay: String) -> String
    public func hhmm(_ iso: String?) -> String; public func hhmm(_ date: Date) -> String
    public func shortDate(_ iso: String?) -> String                   // read and printed in cal's zone; words gives the locale
    public func weekdayName(_ key: String) -> String; public func weekdayName(_ d: Date) -> String
    public func groupByDay(_ entries: [EntryRef], now: Date) -> [DayBlock]
    public static let monthShort = ["Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"]
    public func routeDayWords(_ day: String?, now: Date) -> String    // "today", "yesterday", "Friday", "11 Oct", "30 Dec 2025"; "" (P8.6)
}

// Util/Duration.swift
public enum DurationText {
    public static func formatDuration(_ seconds: Double?) -> String
    public static func formatClock(_ seconds: Double?) -> String
    public static func formatDurationPadded(_ seconds: Double?) -> String
    public static func hoursMins(_ seconds: Double?) -> String
    public static func hoursSpaced(_ seconds: Double?) -> String
    public static func hmsToSeconds(hours: String?, minutes: String?, seconds: String? = nil) -> Int   // floor(Number(x)) || 0 each; NaN, ±∞ or past Int → 0
    public static func clockText(_ seconds: Double?) -> String        // "52:10", "1:02:05"; "" for none (P8.5)
    public static func parseClock(_ text: String?) -> Int?            // typed clock or minutes → whole seconds (≠ CheckinModel.parseClock); past Int → nil
}

// Util/NumMath.swift
public enum NumMath {
    public static func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T
    public static func snapToStep(_ raw: Double, step: Double = 1, min: Double = 0, max: Double = 100) -> Double
    public static func ratio(_ v: Double, _ min: Double, _ max: Double) -> Double
    public static func pct(_ v: Double, _ min: Double, _ max: Double) -> Double
    public static func pctStr(_ v: Double, _ min: Double, _ max: Double) -> String   // jsNumberString(round2) + "%"
    public static func initials(_ name: String?) -> String           // UTF-16 code units (JSText.utf16Prefix), a cut surrogate dropped (2.12.4)
}

// Util/Labels.swift (built at K1.4, C-23; a struct since D-37, C-285)
public struct TrackerLabel: RawRepresentable, Hashable, Codable, Sendable, CaseIterable {
    public let rawValue: String                                       // a named id, or "#RRGGBB" in upper case
    public static let brick, slate, mustard, moss, plum, kraft, grey: TrackerLabel
    public static let allCases: [TrackerLabel]                        // the seven named, Swatches order; never a hex
    public init?(rawValue: String)                                    // a named id exactly, or a hex beginning with "#"
    public static func custom(_ hex: String?) -> TrackerLabel?        // normalizeHex; nil for what is no hex
    public var isCustom: Bool { get }                                 // isCustomLabel
    public var hex: String? { get }                                   // the hex of a custom one
    public var displayName: String { get }                            // "Brick" … "Grey"; a hex as it is
}
public enum TrackerLabels {
    public struct Entry: Sendable, Hashable { public let id: TrackerLabel; public let name: String; public let hue: Double }
    public static let labels: [Entry]                                 // LABELS: the six, picker order (no grey)
    public static let ids: [TrackerLabel]                             // LABEL_IDS
    public static func labelOf(_ raw: String?) -> TrackerLabel?       // nil = no label; never .grey; a hex is itself (D-37)
    public static func labelOf(_ tracker: TrackerRef?) -> TrackerLabel?   // value["color"]: absent or null → nil, else jsString
    public static func labelName(_ id: TrackerLabel?) -> String       // "None" for nil and .grey; a hex as it is
    public static func colorIdOf(_ raw: String?) -> TrackerLabel      // trackerGlyph.colorIdOf: labelOf ?? .grey
    public static func colorIdOf(_ tracker: TrackerRef?) -> TrackerLabel
}
```

### 3.4 Metrics, analytics, rollups

```swift
// Util/Metrics.swift
// Period names are the raw cadence frequencies (01-model CadenceFrequency raw values: daily, weekly, monthly, yearly).
public struct PeriodTally: Sendable, Hashable { public var count: Double; public var logged: Bool }
public enum PeriodState: String, Sendable { case hit, partial, miss, none }
public struct PeriodProgress: Sendable, Hashable { public var count: Double; public var target: Int; public var met: Bool }
public struct ForgivingStreak: Sendable, Hashable { public var streak: Int; public var rate: Double; public var target: Double; public var met: Bool; public var hits: Int; public var total: Int }
public struct Metrics: Sendable {
    public let cal: JSCalendar
    public init(cal: JSCalendar)                      // reads days through Dates.parseDayKey (2.12.1); prints no words
    public static let periodLabel: [String: String]   // PERIOD_LABEL
    public static let periodThis: [String: String]    // PERIOD_THIS
    public static let streakMilestones = [3, 7, 14, 30, 60, 100, 150, 200, 365, 500, 1000]
    public func valuesByDate(_ e: [DayValue]) -> [String: Double?]
    public static func habitPeriod(_ t: TrackerRef) -> String          // raw frequency, default "daily"
    public static func habitTarget(_ t: TrackerRef) -> Int            // floor, at least 1; Int.max at 2^63 or more (JS Infinity, 1e300)
    public static func habitRate(_ t: TrackerRef) -> Double
    public static func habitMultiPerDay(_ t: TrackerRef) -> Bool
    public static func habitPerDayMax(_ t: TrackerRef) -> Int
    public func periodKey(_ d: Date, _ period: String) -> String
    public func periodData(_ e: [DayValue], period: String = "daily") -> [String: PeriodTally]
    public func habitStreak(_ e: [DayValue], period: String = "daily", target: Int = 1, now: Date) -> Int   // a target under 1 reads as 1 (C-238)
    public func successCount(_ e: [DayValue], period: String = "daily", target: Int = 1) -> Int
    public func loggedPeriodCount(_ e: [DayValue], period: String = "daily") -> Int
    public func forgivingStreak(_ e: [DayValue], period: String = "daily", target: Int = 1, ratePct: Double = 100, now: Date) -> ForgivingStreak
    public func periodProgress(_ e: [DayValue], period: String = "daily", target: Int = 1, now: Date) -> PeriodProgress
    public func lastNPeriods(_ e: [DayValue], period: String = "daily", n: Int = 7, target: Int = 1, now: Date) -> [(key: String, state: PeriodState, count: Double, target: Int, current: Bool)]
    public func lastNDays(_ e: [DayValue], n: Int = 7, now: Date) -> [(date: String, state: PeriodState, today: Bool)]
    public func heatmapDays(_ e: [DayValue], weeks: Int = 14, now: Date) -> [(date: String, state: PeriodState, today: Bool)]
    public func todayState(_ e: [DayValue], period: String = "daily", target: Int = 1, now: Date) -> PeriodState
    public static func targetCurrentScaled(_ e: [DayValue], aggregation: String?, startValueScaled: Double = 0) -> Double
    public static func meanScaled(_ e: [DayValue]) -> Double
    public static func recentValues(_ e: [DayValue], n: Int = 14) -> [Double]
    public func todayValueScaled(_ e: [DayValue], now: Date) -> Double??     // .none: no entry; .some(nil): entry without value
    public static func goalReached(_ t: TrackerRef, _ e: [DayValue]) -> Bool
    public static func allTimeMaxScaled(_ e: [DayValue]) -> Double
    public static func streakMilestone(_ streak: Int) -> Int
    public func entriesInScope(_ e: [DayValue], period: String?, scope: String?, rollingWindowDays: Double?, now: Date) -> [DayValue]   // a raw window: pass jsNumber of it (2.7)
}
```

The JS defaults (`period = 'daily'`, `target = 1`, `ratePct = 100`) are
Swift defaults; `now:` never has one (C-31). The structs have public
memberwise inits. Internal: `Metrics.invalidKey`, `"NaN-NaN-NaN"`, the
one period every unreadable day falls in (2.7).

Period names stay `String` (unknown → daily behaviour), because the goal's
`cadence.frequency` may hold an unknown raw value that JS treats as daily
(`periodStart` falls through) while `PERIOD_LABEL[freq] || 'day'` prints
`day`.

```swift
// Util/Analytics/Analytics.swift
public struct SeriesPoint: Sendable, Hashable { public var key: String; public var date: Date?; public var value: Double?; public var empty: Bool }   // init: empty = false
public struct Bucket: Sendable, Hashable { public var key: String; public var date: Date?; public var value: Double?; public var label: String; public var empty: Bool }   // date nil: the NaN-NaN-NaN bar (2.8.1); init: empty = false
public struct CalendarCell: Sendable, Hashable { public var key: String; public var date: Date; public var value: Double?; public var today: Bool; public var future: Bool; public var weekday: Int }
public struct ChoiceShare: Sendable, Hashable { public var label: String; public var count: Int; public var pct: Double }
public struct CategoryTime: Sendable, Hashable { public var label: String?; public var seconds: Double; public var count: Int; public var pct: Double }
public struct DaySession: Sendable, Hashable { public var rkey: String; public var startedAt: String?; public var endedAt: String?; public var seconds: Double; public var category: String?; public var note: String?; public var entry: EntryRef }
public struct SessionConflict: Sendable, Hashable, Codable { public var trackerUri: String; public var startedAt: String; public var sessions: [Stop]   // C-20: 04's type, Codable; 02 uses it
    public struct Stop: Sendable, Hashable, Codable { public var rkey: String; public var endedAt: String; public var seconds: Double } }
public enum BucketPeriod: String, Sendable { case day, week, month, year }
public enum BucketAggregation: String, Sendable { case sum, mean, max, min, last, count }
public struct Analytics: Sendable {
    public let cal: JSCalendar; public let words: DateWords
    public init(cal: JSCalendar, words: DateWords)   // public (settled by the fold)
    public func localKey(_ d: Date) -> String
    public func parseDay(_ key: String) -> Date?
    public static func dailyItemCounts(_ e: [EntryRef]) -> [DayValue]   // also the JS alias dailyCountEntries (no Swift twin)
    public static func dailyDurationTotals(_ e: [EntryRef]) -> [DayValue]
    public func withinRange(_ e: [EntryRef], rangeDays: Int, now: Date) -> [EntryRef]   // and an internal [DayValue] overload
    public func series(_ e: [DayValue], rangeDays: Int = 0, scale: Int = 0, fill: Bool = false, empty: Double? = 0, now: Date) -> [SeriesPoint]
    public func fillDays(_ p: [SeriesPoint], rangeDays: Int = 0, empty: Double? = 0, now: Date) -> [SeriesPoint]
    public func bucketLabel(_ d: Date, _ period: BucketPeriod) -> String
    public func buckets(_ e: [DayValue], period: BucketPeriod = .week, aggregation: BucketAggregation = .sum, rangeDays: Int = 0, scale: Int = 0, fill: Bool = false, empty: Double? = 0, now: Date) -> [Bucket]
    public func fillBuckets(_ b: [Bucket], period: BucketPeriod = .week, rangeDays: Int = 0, empty: Double? = 0, now: Date) -> [Bucket]
    public func calendarCells(_ e: [DayValue], weeks: Int = 26, scale: Int = 0, now: Date) -> [CalendarCell]
    public static func maxValue(_ values: [Double?]) -> Double
    public static func distributionByChoice(_ e: [EntryRef]) -> [ChoiceShare]
    public func durationByCategory(_ e: [EntryRef], rangeDays: Int = 0, now: Date) -> [CategoryTime]
    public func sessionsForDay(_ e: [EntryRef], _ dateKey: String) -> [DaySession]   // an instance method: a start with no offset is local time, read through cal
    public static func findSessionConflicts(_ byTracker: [String: [EntryRef]]) -> [SessionConflict]   // trackers in URI order by code unit (C-19); time sessions only (P8.6: skips trackerKind ≠ "time" and rows with `fields`)
    public static func fieldSeries(_ e: [EntryRef], fieldKey: String, scale: Int = 0) -> [DayValue]
    public static func rollupSeries(_ e: [EntryRef], rollup: RollupDef, fieldScales: [String: Int] = [:]) -> [DayValue]   // the expr from rollup.raw["expr"] (2.8.1)
}
```

Every struct here has a public memberwise init. Internal: `invalidKey`,
`maxDenseDays` (1830) and `maxDenseBuckets` (520), the JS's
`MAX_DENSE_DAYS` and `MAX_DENSE_BUCKETS`, and the helpers that order day
keys by code unit and key a JS `Map` by SameValueZero (2.8.1).

`series`/`buckets`/`calendarCells` take `[DayValue]` so a projected series
(item counts, durations, field values) and raw number entries share one path.
Note `withinRange` keeps an entry with no date (JS `'undefined' >= cutoff`);
on `[DayValue]` keep `date == nil` too, then `series` drops it.

```swift
// Util/Analytics/Rollup.swift
public indirect enum RollupAST: Sendable, Hashable {
    case num(Double), variable(String), neg(RollupAST), op(Character, RollupAST, RollupAST)
}
public struct RollupParseError: Error, Sendable, Equatable { public let message: String; public init(message: String) }   // the exact JS messages
public enum Rollup {
    public static let maxDepth = 512                                         // nesting and tree depth (2.8.3); Swift only
    public static let tooDeepMessage = "Maximum call stack size exceeded"    // past maxDepth: V8's message
    /// Throws RollupParseError("Unexpected end of expression" | "Invalid number \"1.\"" | "Unexpected character \"$\"" |
    /// "Expected \")\"" | "Unknown field \"foo\"" | "Unexpected token" | "Unexpected trailing input" | tooDeepMessage).
    /// The JS's "Empty expression" can't fire, so it has no Swift twin.
    public static func parse(_ expr: String, fieldKeys: [String] = []) throws(RollupParseError) -> RollupAST
    public static func eval(_ ast: RollupAST?, _ values: [String: Double]) -> Double
    public static func vars(_ ast: RollupAST?) -> [String]                         // dataset.astVars
}
```

`parseFloat` of a matched number token (`\d*\.?\d+`) is
`jsNumber(string:)` (00 §3.10), which reads `.5` as 0.5 and 309 nines
or more as ∞, as `parseFloat` does (verified on Linux). The tokenizer
(`RollupToken`) and the explicit-stack parser (`RollupParser`) are
internal.

```swift
// Util/Analytics/GameAnalytics.swift
public enum MatchSide: String, Sendable { case mine, opp }
public struct HeadToHeadRow: Sendable, Hashable { public var opponent: String; public var wins, losses, draws, games: Int }
public struct ResultShare: Sendable, Hashable { public var label: GameResult; public var count: Int; public var pct: Double }
public enum GameAnalytics {
    public static func sessionTotal(_ s: EntryValue, scoring: ScoringRule?, side: MatchSide = .mine, scale: Int = 0) -> Double?
    public static func deriveResult(_ s: EntryValue, scoring: ScoringRule?, scale: Int = 0) -> GameResult?
    public static func isFinishedMatch(_ s: EntryValue) -> Bool
    public static func winLossRecord(_ e: [EntryRef]) -> [ResultShare]
    public static func headToHead(_ e: [EntryRef]) -> [HeadToHeadRow]
    public static func sessionScoreSeries(_ e: [EntryRef], scoring: ScoringRule?, scale: Int = 0) -> [DayValue]
}
```

### 3.5 Goals

```swift
// Util/Goals/GoalEngine.swift
public struct GoalStatus: Sendable, Hashable {
    public var type: String               // "none" or the goal's raw type string (unknown echoed)
    public var met: Bool?                 // nil: no goal / unresolvable; never true for "none"
    public var progress: Double?          // 0...1
    public var current: Double?           // REAL
    public var target: Double?
    public var min: Double?
    public var max: Double?
    public var unit: String
    public var direction: String?         // raw: "increase" | "decrease" | unknown
    public var label: String?             // a measured goal's in the viewer's units (2.6); the numbers above stay the record's
    public var indeterminate: Bool
    public var stopped: ChallengeCountProblem? = nil   // C-153: set only by 06's Challenge.progress (08's type);
                                                       // a challenge status's reader tests it before any figure.
                                                       // Joins with K2.4a (08's type) or K2.8 (its setter); not in 8075ecc8's build
    public init(type: String = "none", met: Bool? = nil, progress: Double? = nil, current: Double? = nil,
                target: Double? = nil, min: Double? = nil, max: Double? = nil, unit: String = "",
                direction: String? = nil, label: String? = nil, indeterminate: Bool = false)   // 06's Challenge.progress builds one
    public static func shape(type: String = "none", indeterminate: Bool = false) -> GoalStatus
}
public struct GoalEngine: Sendable {
    public let cal: JSCalendar
    public let viewer: UnitsViewer        // P8.1: only a measured goal's `label` reads it (2.6)
    public init(cal: JSCalendar, viewer: UnitsViewer)
    /// entries == nil means "not loaded yet" (indeterminate). The clock is a parameter (JS default: the real clock).
    public func deriveGoalStatus(_ tracker: TrackerRef?, entries: [EntryRef]?, now: Date) -> GoalStatus
    public func countFromDay(_ g: Goal?, agg: String? = nil, tracker: TrackerRef? = nil) -> String   // P9.3 (2.6.5): a day key or ""; nil agg reads g.aggregation ?? "latest"
    /// P9.2 (2.6.9): a reach's figure day by day, for GoalPace.goalPlan; nil where the JS gives null.
    public func goalSeriesDays(_ tracker: TrackerRef?, entries: [EntryRef]?) -> GoalSeries?                // goal = goalOf(tracker)
    public func goalSeriesDays(_ tracker: TrackerRef?, entries: [EntryRef]?, goal: Goal?) -> GoalSeries?
}
public struct GoalSeries: Sendable, Hashable {        // P9.2 (2.6.9)
    public struct Day: Sendable, Hashable { public var date: String; public var value: Double   // REAL
        public init(date: String, value: Double) }
    public var agg: String                // "sum", or the goal's raw aggregation read as a latest ("latest" when absent)
    public var days: [Day]                // date order, one per day
    public var targetScale: Int           // clamped (Scale.clamp: 2.7 → 2, "1" → 0); JS echoes the raw `f.scale || 0` (2.6.9)
    public init(agg: String, days: [Day], targetScale: Int)
}
```

`GoalStatus` is the type 02-store's `MilestoneStatus.goalStatus` names.

`countFromDay` is an instance method because `stampDay` reads the
engine's `cal`. It is called with a tracker by the engine itself (2.6.5),
05's `TrackerPage`, `TrackerPageLog` and `BoardTiles`, and 06's
`ShareLog.logShareFigure`; and without one by 05's `TrackerForm`
(`goalLineFor`, over a draft with no `createdAt`). With no tracker and no
`startDate` it is `""` (5.8's rows). 02's auto-share goal trigger doesn't
call it: it reads `deriveGoalStatus`, which counts from that day.

```swift
// Util/Goals/GoalForm.swift
// GoalFields.jsx's fmt, nudges and measuredStepper (and its startGoal, startOn, readsAs,
// TIME_HOURS, MOVING_HOURS) are 12's Util/Goals/GoalFormState.swift, not this file's (2.9).
public struct GoalBinding: Sendable, Hashable { public var basis: GoalBasis; public var key: String?; public var scale: Int; public var unit: String
    public var figure: FigureOpts?        // P8.1: a measured column or total; `unit` is then its owner's ("kg", "lb")
    public init(basis: GoalBasis, key: String? = nil, scale: Int = 0, unit: String = "", figure: FigureOpts? = nil) }
public struct GoalBindingOption: Sendable, Hashable { public var id: String; public var basis: GoalBasis; public var key: String?; public var label: String; public var scale: Int; public var unit: String
    public var figure: FigureOpts?        // P8.1, as GoalBinding; a workout's count is "Runs" / "runs" (09)
    public init(id: String, basis: GoalBasis, key: String? = nil, label: String, scale: Int = 0, unit: String = "", figure: FigureOpts? = nil)
    public var binding: GoalBinding { get } }     // the option as the binding it picks
public struct RatingBounds: Sendable, Hashable { public var min: Double; public var max: Double   // a tuple would break Hashable
    public init(min: Double, max: Double) }
public struct GoalContext: Sendable, Hashable {
    public var type: GoalChoice; public var substrate: Substrate; public var inputMethod: InputMethod?
    public var scale: Int; public var unit: String; public var bounds: RatingBounds?
    public var basis: GoalBasis?; public var bindKey: String?; public var needsBinding: Bool
    // P8.1 (2.9): what the figures belong to and whether they convert; `unit`, `step`, `decimals` are display, `scale` stays the stored one
    public var spec: FigureHolder?; public var figure: FigureOpts?; public var measured: Bool; public var step: Double?; public var decimals: Int?
    public init(type: GoalChoice, substrate: Substrate, inputMethod: InputMethod? = nil, scale: Int = 0, unit: String = "",
                bounds: RatingBounds? = nil, basis: GoalBasis? = nil, bindKey: String? = nil, needsBinding: Bool = false,
                spec: FigureHolder? = nil, figure: FigureOpts? = nil, measured: Bool = false, step: Double? = nil, decimals: Int? = nil)
}
public struct GoalFormDraft: Sendable, Hashable {     // every figure a REAL-valued string, as the JS form
    public var targetHours: String, targetMinutes: String, frequency: String, timesPerPeriod: String, rate: String
    public var aggregation: String, direction: String, targetValue: String, startValue: String, min: String, max: String
    public var deadline: String, scope: String, period: String, sumPeriod: String, rollingWindowDays: String
    // P9.2, P9.3 (2.9): each date as read and as stored, whether the goal as read had a plan, Counts,
    // the checkpoint rows, and what the form doesn't edit (keptShape)
    public var deadlineRead: String, deadlineStored: String, startDate: String, startRead: String, startStored: String
    public var planned: Bool, countFrom: String, checkpoints: [CheckpointRow], reachKept: ReachKept?
    public init(...)                      // memberwise, every field defaulted ("", false, [], nil): GoalFormDraft() is the JS's {}
}
public struct CheckpointRow: Sendable, Hashable {     // P9.2: `stored` nil on a new row (nextCheckpoint)
    public var value: String, read: String; public var stored: Double?   // the JS's Number(c.value): a stored 3.9 round-trips
    public var date: String, dateRead: String, dateStored: String, name: String
    public init(value: String = "", read: String = "", stored: Double? = nil, date: String = "", dateRead: String = "",
                dateStored: String = "", name: String = "")
}
public struct ReachKept: Sendable, Hashable { public var aggregation: String, sumPeriod: String, period: String; public var cadence: Cadence?; public var latestPeriod: String
    public init(aggregation: String, sumPeriod: String, period: String, cadence: Cadence?, latestPeriod: String) }
public struct GoalKindWords: Sendable, Hashable { public let short: String, long: String, blurb: String
    public init(short: String, long: String, blurb: String) }
public struct GoalFormModel: Sendable {
    public let cal: JSCalendar; public let locale: Locale; public let viewer: UnitsViewer     // viewer: P8.1
    public init(cal: JSCalendar, locale: Locale, viewer: UnitsViewer)
    public static let perDay: [String: Double] = ["day": 1, "week": 7, "month": 30.4, "year": 365]
    public static let kindWords: [GoalChoice: GoalKindWords]
    public static let options: (frequency: [(id: String, label: String)], aggregation: [String: String], meanPeriod: [(id: String, label: String)],
                                sumPeriod: [(id: String, label: String)], direction: [(id: String, label: String)], scope: [(id: String, label: String)])
    public static func goalKinds(_ s: Substrate, _ im: InputMethod?) -> [GoalChoice]
    public static func reachAggs(_ s: Substrate, _ im: InputMethod?) -> [ReachAggChoice]
    public static func defaultAgg(_ s: Substrate, _ im: InputMethod?, bounds: Bool = false) -> ReachAggChoice
    // instance methods: these read a measured figure's unit (P8.1); `tracker` or `subject` gives a workout's count noun and sport (09).
    // The `subject:` forms take C-183's WorkoutSubject (a draft's shape, a record or a bare holder); the `tracker:` forms wrap them.
    public func resolveBinding(_ g: Goal?, fields: [FieldDef] = [], rollups: [RollupDef] = [], tracker: TrackerRef? = nil) -> GoalBinding?
    public func resolveBinding(_ g: Goal?, fields: [FieldDef] = [], rollups: [RollupDef] = [], subject: WorkoutSubject?) -> GoalBinding?
    public func bindingOptions(fields: [FieldDef], rollups: [RollupDef], goalType: GoalChoice, tracker: TrackerRef? = nil) -> [GoalBindingOption]
    public func bindingOptions(fields: [FieldDef], rollups: [RollupDef], goalType: GoalChoice, subject: WorkoutSubject?) -> [GoalBindingOption]
    public static func bindingId(_ b: GoalBinding?) -> String
    public func context(type: GoalChoice, substrate: Substrate, inputMethod: InputMethod?, scale: Int = 0, unit: String = "",
                        rating: RatingDef? = nil, binding: GoalBinding? = nil, spec: FigureHolder? = nil) -> GoalContext
    public func formFrom(_ g: Goal?, _ ctx: GoalContext) -> GoalFormDraft
    public func goalFrom(_ f: GoalFormDraft, _ ctx: GoalContext, prev: Goal? = nil) -> Goal   // an untouched measured figure keeps prev's stored number;
                                                                                             // compared as an unordered object (goalEquals, 05 §2.4; 2.9): DAG-CBOR
                                                                                             // sorts a record's keys, so no order reaches it (01 §4.2)
    public static func signature(_ ctx: GoalContext) -> String                           // + "|unit" when measured
    public static func targetSpan(_ f: GoalFormDraft, _ ctx: GoalContext) -> (min: Int, max: Int)   // held at Int's ends; NaN is 0 (2.9)
    public func pace(_ f: GoalFormDraft, _ ctx: GoalContext) -> String
    public static func durationWords(_ f: GoalFormDraft) -> String
    // P9.2, P9.3 (2.9); they read through GoalPace (2.21, 3.12)
    public static let checkpointNameMax = 60                                        // CHECKPOINT_NAME_MAX, graphemes
    static let checkpointNameBytes = 300                                            // internal: and at most 300 UTF-8 bytes
    public func builds(_ f: GoalFormDraft, _ ctx: GoalContext) -> Bool              // formBuilds
    public func canCountFrom(_ f: GoalFormDraft, _ ctx: GoalContext) -> Bool        // formCanCountFrom
    public func countsFrom(_ f: GoalFormDraft, _ ctx: GoalContext) -> Bool          // formCountsFrom
    public func startDay(_ f: GoalFormDraft, now: Date) -> String                   // formStartDay: a day key or ""
    public func checkpointIssues(_ f: GoalFormDraft, _ ctx: GoalContext, now: Date) -> [GoalPace.CheckpointIssue]   // the JS's { detail: true }; the plain list is .map(\.issue)
    public func markedCheckpoints(_ f: GoalFormDraft, _ ctx: GoalContext, now: Date) -> Int
    public static func nextCheckpoint(_ f: GoalFormDraft, _ ctx: GoalContext, decimals: Int = 0, current: Double? = nil) -> CheckpointRow
}
```

`Number(f.targetValue)` on a form string: JS `Number('')` is 0, `Number(' 12 ')`
is 12, `Number('1,5')` is NaN (→ `|| 0`). Swift uses `jsNumber(.string(s))`.

The JS's `MAX_CHECKPOINTS` is `GoalPace.maxCheckpoints` (3.12), read here,
not repeated. `startDay` and `checkpointIssues` take `now` with no default
(C-31; the JS's is `new Date()`). `context`'s `inputMethod` has no
default; `GoalContext.init`'s does (nil). `GoalFormDraft()`,
`CheckpointRow()` and the other inits stand in for the JS's absent keys,
so tests and 12's reducer build the shapes the JS writes as literals.

```swift
// Util/Goals/GoalText.swift
public struct GoalText: Sendable {
    public let cal: JSCalendar; public let locale: Locale; public let words: DateWords
    public let viewer: UnitsViewer        // P8.1: a measured goal's figures and unit (2.10)
    public init(cal: JSCalendar, locale: Locale, words: DateWords, viewer: UnitsViewer)
    public static let inputWords: [String: String]     // INPUT_WORDS
    public func goalLine(_ g: Goal?, scale: Int = 0, substrate: Substrate? = nil) -> String
    public static func runOut(_ targetDate: String?, now: Date, cal: JSCalendar) -> String   // cal: a local date-time with no offset (2.10.3)
    static func runOut(raw: JSONValue?, now: Date, cal: JSCalendar) -> String              // internal: a stored non-string as new Date(x) reads it (a project's targetDate)
    // P9.2: `now` dates the goal's span ("by Dec 31", with the year when it isn't now's year; 2.10.4, 2.10.5).
    // JS reads the real clock in goalClause and goalWords; nothing defaults it here (C-31), and specLine passes its own.
    public func goalClause(_ t: TrackerRef, now: Date) -> String?
    public func specLine(_ t: TrackerRef?, goal: Bool = true, now: Date) -> String
    public func goalWords(_ t: TrackerRef, goal: Goal??, now: Date) -> String           // .none: the tracker's own; .some(nil): "no goal"
    public static func readTarget(_ fmt: (Double) -> String, unit: String, value: Double?) -> String
    public static func goalScaleOf(_ v: TrackerValue, _ g: Goal?) -> Int      // trackerSettings.goalScaleOf, clamped as fromStored reads it
                                                                               // (07's FigureHelpers.goalStoredScale; JS: the raw "1", 9)
    public static func goalUnit(_ t: TrackerRef, _ g: Goal?, viewer: UnitsViewer) -> String   // trackerSettings.goalMeasure(...).unit: the reader's unit (2.10.5)
    // P9.2 (2.10.4)
    public static func countNouns(_ t: TrackerRef?) -> (one: String, many: String)    // "note"/"notes", "match"/"matches", a sport's noun
    public static func countText(_ n: Double?, _ t: TrackerRef?, locale: Locale) -> String   // "24 notes", "1 match"; floor, never below 0
    public func goalSpan(_ t: TrackerRef?, _ g: Goal?, agg: String?, now: Date) -> String   // "by Dec 31", "from Jan 1 to Dec 31", "since Jan 1", ""
}
```

`countNouns` also takes a tracker shape in JS (`t?.value?.inputMethod ??
t?.inputMethod`); Swift's callers pass a `TrackerRef` (05 builds one for a
draft). `countText` reads `Number(n) || 0` (nil is 0) and prints through
`JSFormat.formatNum` in its `locale` (`goalClause` passes the instance's).
`goalSpan`'s `agg` is the reach's aggregation as
`countFromDay` takes it (2.6.5; the callers pass `'sum'` for a count).
Of these four only `goalSpan` reads a clock (the JS's `now = new Date()`,
for `dayText`'s year), so only it takes `now:`; `countNouns` and
`countText` read none. Outside this file, 05's `TrackerForm.goalLineFor`
calls `countNouns` and `goalSpan`, 05's `TrackerPage` and 12's Goal
section `countNouns`; `countText` is read only by `goalClause`. The JS's
`goalLineFor` and `goalClause` call `goalSpan` on the real clock; their
Swift passes its caller's `now`.

GoalText's private `fmtShort(_:scale:locale:)` is `Readings.fmtShort`'s
rule (2.10.4, 3.6), read on the raw stored scale: `"1"` sets one place
(`"1" > 0`) while `fromStored`, clamping `"1"` to 0, divides by 1.
Readings (4, step 12, K2.4a) may share it once it lands, keeping that
raw-scale read. Its internal
`jsLowerCase` is the JS's `toLowerCase()`, Final_Sigma included (2.10.4;
00 §6.4 pitfall 81).

### 3.6 Readings

```swift
// Util/Readings.swift
public enum QuickInput: String, Sendable { case toggle, counter, value, rating }
public struct SoloFigure: Sendable, Hashable { public var fig: String; public var sub: String }
public struct RunningTotal: Sendable, Hashable { public var text: String; public var cadence: String }
public struct WeekNumberFigures: Sendable, Hashable { public var kept: Int?; public var short: Int?; public var days: Int; public var total: String; public var best: String?; public var mean: String?; public var unit: String }
public struct ProjectContext: Sendable { public var trackers: [TrackerRef]; public var entriesByTracker: [String: [EntryRef]]; public var now: Date?
    public var partsState: PartsState = PartsState() }   // P8.3: a linked form's private columns (2.18.1)
// FeedItem is 06's (Util/Social/Feed/FeedItem.swift, 00 §5). Readings reads a buildFeed row's type, substrate, value,
// scale, unit, title, note, choice, inputMethod, entry; P8.1, through 07 itemTracker: tracker, trackerUri, uri,
// dimension, unitOverride, fieldSchema, entryMode, sport.
public struct Readings: Sendable {
    public let cal: JSCalendar; public let locale: Locale; public let words: DateWords
    public let viewer: UnitsViewer        // P8.1: a measured tracker's figures (2.11)
    public init(cal: JSCalendar, locale: Locale, words: DateWords, viewer: UnitsViewer)   // public (settled by the fold)
    public func fmtReal(_ n: Double?, scale: Int = 0) -> String
    public func fmtShort(_ n: Double?, scale: Int = 0) -> String
    public func trackerReading(_ t: TrackerRef, entries: [EntryRef], now: Date, ctx: ProjectContext?) -> String
    public func runningTotal(_ t: TrackerRef, entries: [EntryRef], date: String, now: Date, ctx: ProjectContext?) -> RunningTotal
    public func entryText(_ t: TrackerRef, item: FeedItem) -> String
    public func notYetToday(_ trackers: [TrackerRef], _ byTracker: [String: [EntryRef]], now: Date) -> [(uri: String, name: String, label: String?)]
    public func soloFigure(_ t: TrackerRef, entries: [EntryRef], now: Date, liveSeconds: Double = 0, ctx: ProjectContext?) -> SoloFigure?
    public func figureFor(_ t: TrackerRef, entry: EntryRef?) -> String
    public func weekNumberFigures(_ t: TrackerRef, entries: [EntryRef], window: WeekWindow, now: Date) -> WeekNumberFigures
    public static func quickInputFor(_ t: TrackerRef?) -> QuickInput?
    public func itemReading(_ item: FeedItem?) -> String
}
```

`FeedItem` is 06's (`Util/Social/Feed/FeedItem.swift`, `utils/feed.js` and
`feedItem.js`); this file declares no placeholder and only reads the fields
listed. Readings depends on `kept.paceFor`/`keptOnDate` and
`connection.unitFor` from the kept/connection spec; declare them as internal
functions in that spec's files, not here.

### 3.7 Leveling

```swift
// Util/Leveling/Leveling.swift
public enum XPWeights {
    public static let day = [20, 10, 6, 4]                               // web D-46; the caps in XPWeights.Cap
    public static let week = 30, milestone = 30, tracker = 20, folder = 8, weekDays = 4, lateDays = 7
    public static func day(byHand hand: Int, of all: Int) -> Int         // dayXp
    public static let goal = 100, project = 100, checkpoint = 25         // web P21.3; Cap.reached 3
    public static let challengeCreated = 50, challengeJoined = 30, follow = 6, like = 2, referral = 100
}
public struct LevelProgress: Sendable, Hashable { public var level: Int; public var xp: Int; public var floor: Int; public var ceil: Int; public var into: Int; public var span: Int; public var toNext: Int; public var pct: Double }
public enum LevelCurve {
    public static func cumulativeXp(forLevel level: Int) -> Int          // 2.14.2; .max past an Int
    public static func level(forXp xp: Int) -> Int
    public static func progress(_ xp: Int) -> LevelProgress
    public static let titles: [(minLevel: Int, name: String)]
    public static func title(forLevel level: Int) -> String
    public static func schemesUnlocked(from: Int, to: Int) -> [ColorSchemeDef]
    public static func titleUnlocked(from: Int, to: Int) -> String?
    public static func nextSchemeUnlock(after level: Int) -> ColorSchemeDef?
}
public enum LevelStat: String, Sendable { case entries, bestStreak, trackers, milestones, projectsFinished, activeDays, comebackDays, goalsReached,
    workoutDays, journalDays, clockHours, books, films, challengesJoined, follows, dashboards, referrals }
public struct Badge: Sendable, Hashable, Identifiable { public let id: String, icon: String, name: String, desc: String; public let stat: LevelStat; public let atLeast: Int; public let family: String?
    public func test(_ s: LevelStats) -> Bool }
public struct LevelStats: Sendable, Hashable {
    public var entries, autoEntries, activeDays, bestStreak, streakNow, milestones, trackers, folders: Int
    public var comebackDays, workoutDays, journalDays, clockHours, books, films: Int                 // web P21.4
    public var goalsReached, projectsFinished, checkpointsReached, scoredGoals, scoredProjects, scoredCheckpoints: Int      // web P21.3
    public var groupNames: Int            // P8.4: the folders that are a group's descriptor (computeXp splits folders by it)
    public var challengesCreated, challengesJoined, dashboards, follows, likes, referrals: Int
    public var handDays, handXp, autoDays, autoXp, fullWeeks, scoredSteps: Int      // web D-46
    public func value(_ s: LevelStat) -> Int
}
public struct XPSource: Sendable, Hashable { public var key: String; public var label: String; public var count: Int; public var xp: Int
    public var each: Int?                 // what one is worth, where they are all worth the same
    public var of: Int? }                 // how many there are, where only `count` of them earn
public struct LevelingInput: Sendable {     // the store state slice
    public var trackers: [TrackerRef]; public var entriesByTracker: [String: [EntryRef]]
    public var folders: [FolderRef]       // P8.4: the records, not a count: groupNames = TrackerList.isSpaceDescriptor (05); never a folder part
    public var challenges: Int; public var participations: Int; public var dashboards: Int
    public var follows: Int; public var likes: Int; public var referrals: Int        // AppView-injected
}
public struct LevelingSummary: Sendable, Hashable {
    public var stats: LevelStats?; public var xp: Int; public var sources: [XPSource]; public var level: Int
    public var progress: LevelProgress; public var title: String; public var earnedIds: [String]; public var earnedBadges: [Badge]
}
public struct Leveling: Sendable {
    public let cal: JSCalendar
    public static let badges: [Badge]                      // BADGES, in order
    public static let badgesById: [String: Badge]
    public func deriveStats(_ s: LevelingInput, now: Date) -> LevelStats
    public static func computeXp(_ s: LevelStats) -> (total: Int, sources: [XPSource])
    public static func fromXp(_ xp: Int) -> LevelingSummary         // levelingFromXp (stats nil, no badges)
    public func derive(_ s: LevelingInput, now: Date) -> LevelingSummary
    public struct CheckinAnswers: Sendable, Hashable { public var uris: Set<String>; public var rkeys: Set<String>; public var since: String?, until: String? }
    public func checkinXp(_ s: LevelingInput, _ answers: CheckinAnswers) -> Int                    // 2.14.5b
}

// Util/Leveling/LevelText.swift
public struct LevelWords: Sendable, Hashable { public var head: String, xp: String, toNext: String; public var pct: Int; public var into: Int, span: Int, left: Int
    public static func make(level: Int, title: String?, into: Int?, span: Int?, locale: Locale) -> LevelWords }

// Model/Schemes.swift (built at K2.1)
public struct ColorSchemeDef: Sendable, Hashable { public let id: PaletteScheme; public let label: String; public let unlockLevel: Int?
    public init(id: PaletteScheme, label: String, unlockLevel: Int? = nil) }
public enum ColorSchemes {
    public static let all: [ColorSchemeDef]; public static let defaultScheme: PaletteScheme = .sky
    public static var ids: [PaletteScheme] { get }                    // SCHEME_IDS
    public static var unlockable: [ColorSchemeDef] { get }
    public static func isUnlocked(_ id: String, level: Int = 1, referralPremium: Bool = false) -> Bool
}
```

### 3.8 Pace, time, dataset, projects, completions

```swift
// Util/Pace.swift
public struct ProjectPaceResult: Sendable, Hashable { public var hasPace: Bool; public var onPace: Bool?; public var expectedPct: Double?
    public init(hasPace: Bool, onPace: Bool?, expectedPct: Double?) }
public struct Pace: Sendable {
    public let cal: JSCalendar
    public init(cal: JSCalendar)
    public func daysBetween(_ a: Date, _ b: Date) -> Int
    /// nil start or finish-by (none stored, or one that doesn't parse): no pace (2.15); today has no default (C-31)
    public func projectPace(startDate: Date?, targetDate: Date?, actualPct: Double = 0, today: Date) -> ProjectPaceResult
}

// Util/Time/ClockMemory.swift
public struct ClockMemory: Sendable {
    public static let key = "tracker-last-clock"
    public init(store: any KeyValueStore)                      // 02-store
    public func readLastClock(did: String?) -> String?
    public func writeLastClock(did: String?, uri: String?)
}
public enum Clocks {
    public static func elapsedSeconds(_ startedAt: String?, now: Date) -> Int       // and elapsedSeconds(_:now:cal:), which reads a start with no offset as local, as the JS
    public static func timeTrackers(_ t: [TrackerRef]) -> [TrackerRef]
    public static func armedClockTracker(_ t: [TrackerRef], running: RunningClock?, lastUri: String?) -> TrackerRef?
}

// Util/Time/TimeTracking.swift
public struct CategoryWeek: Sendable, Hashable { public var label: String; public var seconds: Double; public var display: String }
public struct SessionRow: Sendable, Hashable { public var id: String; public var rkey: String; public var entry: EntryRef; public var seconds: Double; public var title: String; public var subtitle: String?; public var value: String; public var label: String }
public struct ClockModel: Sendable, Hashable { public var uri: String; public var name: String; public var category: String?; public var categories: [String]; public var seconds: Int; public var since: String; public var mine: Bool; public var known: Bool }
public struct CategoryChoice: Sendable, Hashable { public var value: String; public var label: String }
public struct ConflictOption: Sendable, Hashable { public var value: String; public var title: String; public var description: String }   // value = the session rkey
public struct ConflictChoice: Sendable, Hashable { public var id: String; public var startText: String; public var text: String; public var options: [ConflictOption]; public func dropFor(_ keep: String) -> [String] }
public struct RemovedCategory: Sendable, Hashable { public var list: [String]; public var removed: String?; public var index: Int }
public struct TimeTracking: Sendable {
    public let cal: JSCalendar; public let dates: Dates
    public static let noCategory = "No category"; public static let maxCategories = 64; public static let categoryMaxChars = 40
    public func weekEntries(_ e: [EntryRef], now: Date) -> [EntryRef]
    public func weekByCategory(_ e: [EntryRef], now: Date, running: RunningClock? = nil, trackerUri: String? = nil) -> [CategoryWeek]
    public func todaySessions(_ e: [EntryRef], now: Date) -> [SessionRow]
    public func clockModel(_ running: RunningClock?, trackers: [TrackerRef], trackerUri: String? = nil, now: Date) -> ClockModel?
    public static func stopWords(_ seconds: Double, name: String?) -> String
    public static func categoryChoices(_ categories: [String], current: String?) -> [CategoryChoice]
    public static func startCategory(_ categories: [String], picked: String? = nil, last: String? = nil) -> String
    public static func segmentsFit(trackWidth: Double, widths: [Double], max: Int = 4) -> Bool
    public static func liveConflicts(_ stored: [SessionConflict], trackerUri: String, entries: [EntryRef]) -> [SessionConflict]
    public func conflictChoice(_ c: SessionConflict) -> ConflictChoice
    public static func categoryIssues(_ list: [String]) -> [String]
    public static func renameCategory(_ list: [String], at i: Int, to text: String?) -> [String]
    public static func removeCategory(_ list: [String], at i: Int) -> RemovedCategory
    public static func restoreCategory(_ list: [String], removed: String?, index: Int?) -> [String]
    public static func moveCategory(_ list: [String], at i: Int, to slot: Int) -> [String]
    public static func canAddCategory(_ list: [String]) -> Bool
}

// Util/Time/TimeEntry.swift
public struct TimeEntrySeed: Sendable, Hashable { public var date: String; public var startMin: Int; public var endMin: Int; public var category: String; public var note: String }
public struct TypedSessionTimes: Sendable, Hashable { public var startedAt: String; public var endedAt: String; public var durationSeconds: Int }
public struct TimeEntryForm: Sendable {
    public let cal: JSCalendar
    public static let dayMin = 1440, minStep = 5
    public static func fmtMin(_ v: Double) -> String
    public static func parseMin(_ raw: String?) -> Int?
    public func dayBefore(_ key: String) -> String
    public func seed(entry: EntryRef?, today: String, now: Date) -> TimeEntrySeed
    public static func spanMinutes(_ start: Int, _ end: Int) -> Int
    public static func crossesMidnight(_ start: Int, _ end: Int) -> Bool
    public static func timeLocked(editing: Bool, touched: Bool) -> Bool
    public static func canSaveSession(hasTracker: Bool = true, date: String?, busy: Bool = false, locked: Bool = false, startMin: Int, endMin: Int) -> Bool
    public func sessionTimes(date: String, startMin: Int, endMin: Int) -> TypedSessionTimes?
    public static func categoryOptions(_ categories: [String], current: String?) -> [String]
}

// Util/Dataset.swift
public struct FieldDraftRow: Sendable, Hashable {   // the StructuredFieldBuilder / gamePresets row; keys in this order
    public var id: String; public var key: String; public var label: String; public var type: String; public var unit: String
    public var scale: JSONValue                       // the editor may hold "0" or 9; serialize clamps
    public var rating: (min: JSONValue, max: JSONValue, labels: [String])   // use a struct
    public var vocabulary: [String]; public var required: Bool
    public var dimension: String?; public var unitPick: String?   // P8.1: a measured number column (unit "" and scale hidden while it measures)
    public var visibility: String?                                // P8.3: "unlisted" | "private" (absent: public)
}
public struct RollupDraftRow: Sendable, Hashable { public var id: String; public var key: String; public var label: String; public var expr: String; public var unit: String?; public var scale: Int? }   // a measured rollup's row has neither unit nor scale
public typealias RowDraft = [String: RowDraftValue]
public enum RowDraftValue: Sendable, Hashable { case text(String), flag(Bool) }
public enum HeadlineMeasure: Sendable, Hashable {
    case rollup(key: String, label: String, unit: String, ast: RollupAST)
    case field(key: String, label: String, unit: String, scale: Int)
    public var opts: FigureOpts { get }   // P8.1: { field: { rollup: key } } or { field: key }, for 07's figures; values stay record numbers
}
public struct WeeklyVolume: Sendable, Hashable { public var rows: [(date: String, value: Double, pct: Double)]; public var total: Double; public var prev: Double }
public struct TableLayout: Sendable, Hashable { public var namer: FieldDef?; public var cols: [FieldDef]; public var asTable: Bool }
public struct DatasetSchema: Sendable {
    public let cal: JSCalendar; public let locale: Locale; public let words: DateWords
    public let viewer: UnitsViewer        // P8.1: measured columns read and typed in the reader's units
    public static let numericFieldTypes: [String] = ["number", "rating", "duration", "toggle"]
    public static let measureFieldTypes: [String] = ["number", "rating", "duration"]
    public static let fieldTypes: [(id: FieldType, label: String, note: String)]
    public static let selectAt = 12
    public static let movingErrorText = "Moving time needs h:mm:ss, mm:ss or minutes."   // MOVING_ERROR (P8.5)
    public static func slug(_ s: String?) -> String
    public static func newField(id: String) -> FieldDraftRow
    public static func detailOf(_ f: FieldDraftRow) -> String
    // `system` is explicit (JS defaults it to 07's viewer system); withVisibility: P8.3, a form's settings and New tracker only
    public static func serializeFields(_ rows: [FieldDraftRow], system: UnitSystem, withVisibility: Bool = false) -> [FieldDef]
    public static func numericFieldKeys(_ rows: [FieldDraftRow]) -> [String]
    public static func fieldsToRows(_ f: [FieldDef], makeId: () -> String, system: UnitSystem) -> [FieldDraftRow]
    public static func rollupsToRows(_ r: [RollupDef], makeId: () -> String) -> [RollupDraftRow]
    public static func isValidExpr(_ expr: String?, fieldKeys: [String]) -> Bool
    public static func inferRollupDimension(_ expr: String?, fields: [FieldDraftRow]) -> String?   // P8.1; also takes [FieldDef] (an overload)
    public static func serializeRollups(_ rows: [RollupDraftRow], fieldKeys: [String], fields: [FieldDraftRow] = []) -> [RollupDef]?
    public static func ratingOptions(_ f: FieldDef) -> [(id: String, label: String)]
    public static func blankDraft(_ fields: [FieldDef]) -> RowDraft
    // was static: these read and type measured figures (P8.1) and a workout's moving time (P8.5, 09)
    public func rowToDraft(_ fields: [FieldDef], entry: EntryRef?, tracker: TrackerRef? = nil) -> RowDraft
    public func draftToFields(_ fields: [FieldDef], draft: RowDraft, tracker: TrackerRef? = nil, seed: EntryRef? = nil) -> [FieldValue]
    public func missingRequired(_ fields: [FieldDef], draft: RowDraft, tracker: TrackerRef? = nil, seed: EntryRef? = nil) -> [(key: String, label: String)]
    public static func movingError(_ fields: [FieldDef], draft: RowDraft, tracker: TrackerRef?, locale: Locale? = nil) -> String   // "" or movingErrorText
    public func fieldDisplay(_ f: FieldDef, _ fv: FieldValue?, tracker: TrackerRef? = nil) -> String
    public func fieldFigure(_ f: FieldDef, _ fv: FieldValue?, tracker: TrackerRef? = nil) -> String
    public func fieldHead(_ f: FieldDef, tracker: TrackerRef? = nil) -> String          // was static
    public func fieldKeyLine(_ f: FieldDef, tracker: TrackerRef? = nil) -> String       // was static
    public static func rollupAsts(_ r: [RollupDef], fieldKeys: [String]) -> [(def: RollupDef, ast: RollupAST?)]
    public static func rowRollup(_ e: EntryRef, ast: RollupAST?, fieldScales: [String: Int]) -> Double?
    public func rowLine(_ fields: [FieldDef], _ e: EntryRef, skipKey: String? = nil, tracker: TrackerRef? = nil) -> String
    public static func namingField(_ fields: [FieldDef]) -> FieldDef?
    public func bestPerField(_ fields: [FieldDef], _ e: [EntryRef], tracker: TrackerRef? = nil) -> [String]
    public func bestByName(_ fields: [FieldDef], _ e: [EntryRef], limit: Int = 3, tracker: TrackerRef? = nil) -> [String]
    public static func newestFirst(_ e: [EntryRef]) -> [EntryRef]
    public static func fieldScales(_ fields: [FieldDef]) -> [String: Int]
    public static func headlineMeasure(_ fields: [FieldDef], _ rollups: [RollupDef]) -> HeadlineMeasure?
    public static func measureValue(_ m: HeadlineMeasure?, _ e: EntryRef, fieldScales: [String: Int]) -> Double?
    public func weeklyVolume(_ e: [EntryRef], weekKeys: [String], measure: HeadlineMeasure?, fieldScales: [String: Int]) -> WeeklyVolume?
    public static func lastSession(_ e: [EntryRef]) -> (date: String?, rows: [EntryRef])
    public static func tableLayout(_ fields: [FieldDef], measure: HeadlineMeasure?) -> TableLayout
}
```

(Tuples are not `Hashable`; the builder replaces each tuple above with a small
named struct. They are written as tuples here for brevity.)

```swift
// Util/Project/Project.swift
public struct ResolvedMilestone: Sendable, Hashable {
    public var milestone: Milestone           // the stored object (raw kept)
    public var done: Bool; public var linked: Bool; public var goalStatus: GoalStatus?; public var broken: Bool; public var indeterminate: Bool
    public var held: PartsHold?           // P8.3: set only on a step whose linked goal waits for the private parts (the JS key is absent otherwise)
}
public struct ProjectProgress: Sendable, Hashable { public var percent: Double; public var indeterminate: Bool; public var done: Double; public var total: Double }
public struct ProjectModel: Sendable {
    public let engine: GoalEngine; public let warn: @Sendable (String) -> Void
    public static func goalPartsHold(_ t: TrackerRef?, entries: [EntryRef]?, partsState: PartsState = PartsState()) -> PartsHold?   // P8.3 (2.18.1)
    public func resolveMilestones(_ p: TrackerRef, trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]], now: Date, partsState: PartsState = PartsState()) -> [ResolvedMilestone]
    public static func stepsInOrder<M>(_ ms: [M], order: (M) -> JSONValue?) -> [M]        // generic: stored or resolved
    public func missingLinkCtx(_ p: TrackerRef, ctx: ProjectContext?, where: String) -> Bool
    public func projectSteps(_ p: TrackerRef, ctx: ProjectContext?, where: String, now: Date) -> (done: Int, total: Int)
    public func projectProgress(_ p: TrackerRef, trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]], now: Date, partsState: PartsState = PartsState()) -> ProjectProgress
    public static func linkedNote(_ m: ResolvedMilestone, trackers: [TrackerRef]) -> String
    public func projectSpan(_ p: TrackerRef, now: Date) -> (start: Date?, end: Date?)
}
```

`projectSpan`'s strings come from stored datetimes: `new Date(str)` via
`JSDate.parse` (an unparseable stored value gives an Invalid Date in JS; Swift
`nil`).

```swift
// Util/Project/ProjectSteps.swift
public enum StepState: String, Sendable { case done, todo, linked, broken }
public struct StepRow: Sendable, Hashable { public var resolved: ResolvedMilestone; public var note: String; public var state: StepState }
public struct StepsModel: Sendable, Hashable { public var rows: [StepRow]; public var done: Int; public var total: Int }
public struct LinkCandidate: Sendable, Hashable { public var uri: String; public var name: String; public var goal: String; public var color: String?; public var tracker: TrackerRef }
public enum StepLink: Sendable, Hashable { case unchanged, linked(String), unlinked }    // JS: absent / uri / null
public struct StepDraft: Sendable, Hashable { public var id: String; public var title: String; public var done: Bool?; public var doneAt: String?; public var link: StepLink; public var rest: JSONObject }
public struct ProjectSteps: Sendable {
    public let project: ProjectModel; public let words: DateWords; public let dates: Dates
    public static let maxSteps = 100, titleMax = 200, titleMaxBytes = 400
    public static func clampStepTitle(_ s: String?) -> String
    public static func canLinkFrom(_ dest: String?, _ uri: String) -> Bool
    public func linkCandidates(_ t: [TrackerRef], projectUri: String?, space: String?, now: Date) -> [LinkCandidate]   // goal: 05's TrackerPage.goalRowWords(t, now:, cal: dates.cal, locale: words.locale, viewer: project.engine.viewer)
    public static func linkedLine(_ m: ResolvedMilestone, trackers: [TrackerRef]) -> String
    public func stepNote(_ m: ResolvedMilestone, trackers: [TrackerRef]) -> String
    public func stepsModel(_ p: TrackerRef, ctx: ProjectContext, now: Date) -> StepsModel
    public static func stepsMeta(_ m: StepsModel?) -> String
    public func finishByWords(_ p: TrackerRef, now: Date) -> (value: String, set: Bool)
    public func paceLine(_ p: TrackerRef, ctx: ProjectContext, now: Date) -> String
    public static func addStep(_ s: [StepDraft], id: String, title: String = "", trackerUri: String? = nil) -> [StepDraft]
    public static func renameStep(_ s: [StepDraft], id: String, title: String?) -> [StepDraft]
    public static func removeStep(_ s: [StepDraft], id: String) -> (steps: [StepDraft], removed: StepDraft?, index: Int)
    public static func restoreStep(_ s: [StepDraft], removed: StepDraft?, index: Int?) -> [StepDraft]
    public static func moveStep(_ s: [StepDraft], id: String, to slot: Int) -> [StepDraft]
    public static func linkStep(_ s: [StepDraft], id: String, trackerUri: String?) -> [StepDraft]
    public static func linkedTitle(_ c: LinkCandidate?) -> String
    public static func untitled(_ s: StepDraft) -> Bool
}

// Util/Completions.swift
public struct CheckpointMark: Sendable, Hashable { public var key: String; public var reached: Bool; public var name: String }   // P9.2
public struct CompletionSnapshot: Sendable, Hashable { public var order: [String]; public var met: [String: Bool]; public var streaks: [String: Int]
    public var checkpoints: [String: [CheckpointMark]]   // P9.2: in the plan's order, a key once (a repeated key keeps its first place and its last value, as a JS Map)
    public var goals: [String: String] }                  // P9.2: goalSignature per uri
public enum CompletionKind: String, Sendable { case goal, project, streak, checkpoint }
public struct CompletionEvent: Sendable, Hashable { public var kind: CompletionKind; public var uri: String; public var milestone: Int?
    public var key: String?; public var name: String? }  // P9.2: a checkpoint's
public struct Completions: Sendable {
    public let engine: GoalEngine; public let project: ProjectModel; public let metrics: Metrics
    public func snapshot(_ t: [TrackerRef], _ byTracker: [String: [EntryRef]], now: Date, partsState: PartsState = PartsState(), prev: CompletionSnapshot? = nil) -> CompletionSnapshot   // P8.3: a held goal keeps prev's value; P9.2: checkpoints and goals
    public static func events(prev: CompletionSnapshot?, next: CompletionSnapshot, trackers: [TrackerRef]) -> [CompletionEvent]
    public static func title(_ e: CompletionEvent?) -> String
    public static func checkpointKey(value: Double, date: String?) -> String      // P9.2
    public static func goalSignature(_ g: Goal?) -> String                          // P9.2: any canonical encoding (2.18.3)
}
```

### 3.9 Games

```swift
// Util/Games/Cricket.swift
public struct CricketSide: Sendable, Hashable { public var marks: [String: Int]; public var points: Int; public var closedCount: Int; public var allClosed: Bool }
public struct CricketState: Sendable, Hashable { public var mine: CricketSide; public var opp: CricketSide; public var keys: [String] }
public enum Cricket {
    public static let targets = [20, 19, 18, 17, 16, 15]
    public static let keys = ["n20", "n19", "n18", "n17", "n16", "n15", "bull"]
    public static let marksToClose = 3
    public static func faceValue(_ key: String) -> Int
    public static func state(_ s: EntryValue) -> CricketState
    public static func decided(_ s: EntryValue) -> Bool
    public static func deriveResult(_ s: EntryValue) -> GameResult?
    public static func markGlyph(_ count: Int) -> String
}

// Util/Games/Game.swift
public struct MatchRecord: Sendable, Hashable { public var played, unfinished, wins, losses, draws, decisive: Int; public var winPct: Int?; public var best: Double?; public var bestText: String; public var headToHead: [HeadToHeadRow] }
public enum EndResult: Sendable, Hashable { case picked(GameResult), needsPick, byGame }      // JS result: picked / null / undefined
public struct EndButton: Sendable, Hashable { public var label: String; public var disabled: Bool; public var result: EndResult }
public struct GameModel: Sendable {
    public let locale: Locale
    public static let resultWord: [GameResult: String] = [.win: "Won", .loss: "Lost", .draw: "Drew"]
    public static func liveMatchRkey(_ e: [EntryRef]) -> String?
    public static func scoreScale(_ t: TrackerRef) -> Int
    public static func resultModeOf(_ t: TrackerRef) -> String          // raw: derived | manual | none | unknown
    public static func scoreWord(_ t: TrackerRef) -> String
    public func matchRecord(_ t: TrackerRef, _ e: [EntryRef]) -> MatchRecord
    public static func recordLine(_ w: Int, _ l: Int, _ d: Int = 0) -> String
    public func matchReading(_ t: TrackerRef, _ e: EntryRef, liveRkey: String? = nil) -> String
    public static func matchWho(_ t: TrackerRef, _ e: EntryRef) -> String
    public static func derivedResult(_ t: TrackerRef, _ s: EntryValue?) -> GameResult?
    public static func endButton(resultMode: String, picked: GameResult?, derived: GameResult?) -> EndButton
}

// Util/Games/GameScorecard.swift
public struct RoundDraft: Sendable, Hashable { public var mine: [String: RowDraftValue]; public var opp: [String: RowDraftValue] }
public struct RoundErrors: Sendable, Hashable { public var mine: [String]; public var opp: [String] }
public struct RoundRow: Sendable, Hashable { public var index: Int; public var n: Int; public var mine: String; public var opp: String; public var round: GameRound }
public struct MatchTotals: Sendable, Hashable { public var mine: Double?; public var opp: Double?; public var mineText: String; public var oppText: String; public var line: String }
public struct CricketGrid: Sendable, Hashable { /* rows: key, label, mine/opp { marks, glyph, closed, words }, pending, scores; mine/opp { points, closed, allClosed } */ }
public struct RecordRow: Sendable, Hashable { public var label: String; public var value: String; public var games: Int? }
public struct GameLocks: Sendable, Hashable { public var count: Int; public var format: Bool; public var cricket: Bool; public var words: String }
public enum RoundRestoreOp: Sendable, Hashable { case edit(index: Int, round: GameRound), add(round: GameRound) }
public struct Scorecard: Sendable {
    public let game: GameModel; public let locale: Locale
    public static let results: [(value: GameResult, label: String)]
    public static func resultModes(format: String) -> [(value: String, label: String)]
    public static func isVersus(_ t: TrackerRef) -> Bool; public static func isCricket(_ t: TrackerRef) -> Bool
    public static func roundFields(_ t: TrackerRef) -> [FieldDef]
    public static func blankRound(_ f: [FieldDef]) -> RoundDraft
    public static func parseNumber(_ raw: RowDraftValue?) -> Double?
    public static func roundFromDraft(_ f: [FieldDef], _ d: RoundDraft, versus: Bool = true) -> GameRound?
    public static func roundErrors(_ f: [FieldDef], _ d: RoundDraft, versus: Bool = true) -> RoundErrors
    public static func roundToDraft(_ f: [FieldDef], _ r: GameRound?) -> RoundDraft
    public func sideWords(_ f: [FieldDef], _ bag: [FieldValue]?) -> String
    public func roundRows(_ t: TrackerRef, _ s: EntryValue?) -> [RoundRow]
    public func matchTotals(_ t: TrackerRef, _ s: EntryValue?) -> MatchTotals
    public static func totalUnit(_ t: TrackerRef) -> String
    public static func cricketTurnWords(_ bag: [FieldValue]?) -> String
    public static func marksWords(_ n: Int) -> String
    public static func cricketGrid(_ s: EntryValue?, pending: [String: Int], thrower: MatchSide = .mine) -> CricketGrid
    public static func pendingWords(_ pending: [String: Int]) -> String
    public func recordRows(_ t: TrackerRef, _ e: [EntryRef]) -> [RecordRow]
    public func headToHeadRows(_ t: TrackerRef, _ e: [EntryRef]) -> [RecordRow]
    public static func recentOpponents(_ e: [EntryRef], limit: Int = 4) -> [String]
    public static func matchHead(_ t: TrackerRef, _ s: EntryValue?) -> String
    public static func oppName(_ s: EntryValue?) -> String
    public static func gameLocks(_ t: TrackerRef, count: Int) -> GameLocks
    public static func scoreFieldOptions(_ rows: [FieldDraftRow]) -> [(value: String, label: String)]
    public static func draftResultMode(format: String?, resultMode: String?) -> String
    public static func restoreRoundOps(current: [GameRound], removed: GameRound?, index: Int?) -> [RoundRestoreOp]
}

// Model/GamePresets.swift
public struct GameConfigDraft: Sendable, Hashable { public var format: GameFormat; public var entryMode: GameEntryMode?; public var roundFields: [FieldDraftRow]; public var rollups: [RollupDef]; public var scoring: ScoringRule?; public var resultMode: GameResultMode }
public struct GameVariant: Sendable { public let id: String, label: String, blurb: String; public let config: @Sendable (_ makeId: () -> String) -> GameConfigDraft }
public struct GameTemplate: Sendable { public let id: String, label: String, blurb: String; public let variants: [GameVariant]?; public let config: (@Sendable (_ makeId: () -> String) -> GameConfigDraft)? }
public enum GamePresets {
    public static let templates: [GameTemplate]
    public static func toDraftRoundFields(_ fields: [FieldDef], makeId: () -> String) -> [FieldDraftRow]
}
```

### 3.10 Journal

```swift
// Util/Journal.swift
public struct JournalItem: Sendable, Hashable { public var id: String; public var rkey: String?; public var date: String; public var time: String; public var title: String; public var text: String; public var choice: String; public var photos: [EntryImage]; public var entry: EntryRef; public var name: String }
public struct JournalDay: Sendable, Hashable { public var date: String; public var heading: String; public var items: [JournalItem] }
public struct JournalPage: Sendable, Hashable { public var days: [JournalDay]; public var shown: Int; public var total: Int; public var more: Bool }
public struct Journal: Sendable {
    public let cal: JSCalendar; public let words: DateWords; public let dates: Dates
    public static let limits = (title: 200, text: 3000, alt: 1000, choice: 100, photos: 4)
    public static let page = 25
    public static let spacePhotos = "Photos can\u{2019}t go in a private space yet."
    public static func newestEntries(_ e: [EntryRef]) -> [EntryRef]
    public func dayHeading(_ date: String?, now: Date) -> String
    public static func photosOf(_ e: EntryRef) -> [EntryImage]
    public static func entryName(title: String, choice: String, time: String, day: String) -> String
    public func journalItem(_ e: EntryRef, day: String) -> JournalItem
    public func journalDays(_ e: [EntryRef], now: Date, limit: Int? = nil) -> JournalPage
    public static func photoLabel(_ i: Int, _ n: Int) -> String
    public static func photoName(_ img: EntryImage, _ i: Int, _ n: Int) -> String
    public static func stepPhoto(_ i: Int, _ n: Int, _ dir: Int) -> Int
    public static func keptPhotos(_ e: EntryRef, removed: Set<Int>) -> [EntryImage]
    public static func photoRoom(_ kept: [EntryImage]) -> Int
    public static func imagesForEdit(_ e: EntryRef, removed: Set<Int>, uploaded: [EntryImage]) -> [EntryImage]?
    public static func composerBlocker(kind: String, text: String, choice: String) -> String
    public static func choiceOptions(_ vocabulary: [String], current: String) -> [String]
    public static func deleteEntryWords(title: String, photoCount: Int) -> (title: String, text: String)
    public static func savedWords(_ name: String?, edit: Bool = false) -> String
}
```

### 3.11 Check-ins

```swift
// Util/Checkin/CheckinModel.swift
public enum OccurrenceState: String, Sendable, CaseIterable {
    case upcoming, due, waiting, open, inProgress = "in-progress", done, missed, paused
    public var rank: Int? { [.inProgress: 0, .due: 1, .waiting: 2, .upcoming: 4, .open: 5][self] }   // RANK; catchUp = 3, none = 6
}
public struct NormalizedSchedule: Sendable, Hashable { public var kind: ScheduleKind; public var count: Int; public var period: SchedulePeriod; public var days: [Int] }
public struct CheckinWindow: Sendable, Hashable, Codable {     // decodes { from, to } and { start, end }; encodes { from, to }
    public var from: String?; public var to: String?
}
public struct CheckinDevice: Sendable, Hashable, Codable {     // state/checkinDevice.js settings for one check-in
    public var times: [String]?; public var window: CheckinWindow?; public var remind: Bool?
}
public enum CheckinPRNG {
    public static func seed(id: String, date: String) -> UInt32
    public struct LCG: Sendable { public init(seed: UInt32); public mutating func next() -> Double }
}
/// A stored occurrence as the JS reads it: { uri, rkey, value } or a bare value.
public struct OccurrenceRecord: Sendable, Hashable {
    public var uri: String?; public var rkey: String?; public var value: JSONObject
    public init(_ ref: OccurrenceRef); public init(bare value: JSONObject)
}
public struct ReadOccurrence: Sendable, Hashable {
    public var checkin: String; public var date: String; public var n: Int; public var rkey: String
    public var answered: [String]; public var skipped: [String]; public var entries: [String]
    public var startedAt: String?; public var finishedAt: String?; public var finished: Bool
    public var record: OccurrenceRecord
}
public struct CheckinSlot: Sendable, Hashable {
    public var checkin: String; public var kind: ScheduleKind; public var slot: Int
    public var date: String?; public var n: Int?; public var rkey: String?; public var at: Date?
    public var period: SchedulePeriod; public var periodStart: String
}
public struct SlotState: Sendable, Hashable {
    public var slot: CheckinSlot           // date/n/rkey replaced by the record's when filled
    public var record: OccurrenceRecord?; public var occurrence: ReadOccurrence?; public var finished: Bool
    public var opensAt: Date?; public var closesAt: Date; public var extra: Bool
    public var state: OccurrenceState; public var catchUp: Bool
    public var rank: Int?                  // set by nextOccurrence (0...5)
}
public struct CheckinOptions: Sendable, Hashable {
    public var pausedUntil: String?; public var pauses: [PauseStretch]?; public var later: [String]?
    public var device: CheckinDevice?; public var now: Date?             // streak's opts
}
public enum CatchUpReason: String, Sendable { case unfinished, later }
public struct CatchUp: Sendable, Hashable { public var occurrence: SlotState; public var date: String; public var until: Date; public var reason: CatchUpReason; public var later: [String] }
public struct StartTarget: Sendable, Hashable { public var date: String; public var n: Int; public var rkey: String?; public var record: OccurrenceRecord?; public var resume: Bool }
public struct SlotProgress: Sendable, Hashable {
    public var period: SchedulePeriod; public var periodStart: String?; public var total: Int; public var done: Int; public var met: Bool
    public var upcoming: Int, due: Int, waiting: Int, open: Int, inProgress: Int, missed: Int, paused: Int
}
public struct RankedCheckin: Sendable, Hashable { public var checkin: CheckinDef; public var next: SlotState?; public var rank: Int }
public enum CheckinDeviceLookup: Sendable { case map([String: CheckinDevice]), function(@Sendable (String) -> CheckinDevice?) }
public struct CheckinModel: Sendable {
    public let cal: JSCalendar
    public static let scheduleKinds: [ScheduleKind] = [.anytime, .times, .random, .count]
    public static let catchUpUntil = "12:00", startedGraceMinutes = 60, secondsPerCard = 20, maxCount = 24, maxN = 99
    public static let defaultRandomWindow = CheckinWindow(from: "10:00", to: "20:00")
    public static let deviceOnlyKeys = ["times", "window", "remind", "reminders", "later"]
    // days and clocks
    public func dayKey(_ d: Date) -> String
    public func isDay(_ s: String?) -> Bool
    public func parseDay(_ day: String) -> Date?;   public func parseDay(_ d: Date) -> Date
    public func addDays(_ day: String, _ n: Double) -> String?;  public func addDays(_ d: Date, _ n: Double) -> String?
    public func isoWeekday(_ day: String) -> Int?
    public func weekStart(_ day: String) -> String?
    public func weekDays(_ day: String) -> [String]
    public static func parseClock(_ s: String?) -> Int?
    public func atClock(_ day: String, _ clock: String) -> Date?;  public func atClock(_ day: String, minutes: Double) -> Date?
    public func hhmm(_ d: Date?) -> String?
    // schedules, ids, device fields
    public static func withoutDeviceFields(_ obj: JSONValue?) -> JSONObject
    // isValidCheckinId(_:) is 01's free function (Util/RecordKeys.swift, K1.3; 00 §5)
    public static func normalizeSchedule(_ s: CheckinSchedule?) -> NormalizedSchedule
    public func runsOn(_ c: CheckinDef, _ day: String) -> Bool
    public func isPaused(_ c: CheckinDef?, now: Date?, pausedUntil: String?) -> Bool      // an end with no offset is local, so it needs the calendar
    public static func randomMinutes(id: String, date: String, count: Int?, window: CheckinWindow?) -> [Int]
    // records
    // occurrenceRkey(checkinId:date:n:) is 01's free function (Util/RecordKeys.swift, K1.3; 2.1.5)
    public static func parseOccurrenceRkey(_ rkey: String?) -> (id: String, date: String, n: Int)?
    public func readOccurrence(_ r: OccurrenceRecord?) -> ReadOccurrence?
    public func nextOccurrenceN(_ records: [OccurrenceRecord], checkinId: String, date: String) -> Int?
    // slots and states
    public func occurrencesFor(_ c: CheckinDef, device: CheckinDevice?, day: String) -> [CheckinSlot]
    public func occurrenceStates(_ c: CheckinDef, device: CheckinDevice?, records: [OccurrenceRecord], day: String, now: Date, opts: CheckinOptions = .init()) -> [SlotState]
    public func catchUpFor(_ c: CheckinDef, device: CheckinDevice?, records: [OccurrenceRecord], now: Date, opts: CheckinOptions = .init()) -> CatchUp?
    public func nextOccurrence(_ c: CheckinDef, device: CheckinDevice?, records: [OccurrenceRecord], now: Date, opts: CheckinOptions = .init()) -> SlotState?
    public func rankCheckins(_ list: [CheckinDef], devices: CheckinDeviceLookup?, records: [OccurrenceRecord], now: Date, opts: CheckinOptions = .init()) -> [RankedCheckin]
    public func rankCheckins(_ singleton: CheckinsValue, devices: CheckinDeviceLookup?, records: [OccurrenceRecord], now: Date, opts: CheckinOptions = .init()) -> [RankedCheckin]
    public func soonestCheckin(/* same overloads */) -> RankedCheckin?
    public func startTarget(_ c: CheckinDef, device: CheckinDevice?, records: [OccurrenceRecord], now: Date, opts: CheckinOptions = .init()) -> StartTarget?
    public func slotProgress(_ c: CheckinDef, device: CheckinDevice?, records: [OccurrenceRecord], day: String, now: Date, opts: CheckinOptions = .init()) -> SlotProgress
}

// Util/Checkin/CheckinQueue.swift
public enum QueueStatus: String, Sendable { case ask, answered, skipped, logged }
public struct QueueItem: Sendable, Hashable { public var uri: String; public var tracker: TrackerRef; public var later: Bool }
public struct QueueProgress: Sendable, Hashable { public var toGo, done, total, answered, skipped, logged, later, position, seconds: Int }
public extension CheckinModel {
    static func asksAgainAfterLogging(_ t: TrackerRef) -> Bool
    func queueFor(_ c: CheckinDef?, occurrence: OccurrenceRecord?, trackers: [String: TrackerRef], entriesByTracker: [String: [EntryRef]], later: [String], day: String?) -> [QueueItem]
    func progressFor(/* same */) -> QueueProgress
}

// Util/Checkin/CheckinStreak.swift
public struct StreakResult: Sendable, Hashable { public var length: Int; public var unit: SchedulePeriod; public var longest: Int; public var thisPeriodMet: Bool; public var rested: Int }
public extension CheckinModel {
    func streak(_ c: CheckinDef?, records: [OccurrenceRecord], today: String, opts: CheckinOptions = .init()) -> StreakResult
    func streak(_ c: CheckinDef?, records: [OccurrenceRecord], now: Date, opts: CheckinOptions = .init()) -> StreakResult  // today = dayKey(now), now = now
}
```

`queueFor` in JS accepts an array, a plain object or a `Map`; Swift takes
the dictionary and offers `queueFor(..., trackers: [TrackerRef], ...)` that
builds it (only trackers with a string URI, last one wins on a duplicate URI,
as `new Map(list.map(...))` does).

```swift
// Util/Checkin/CheckinFlow.swift
public enum CardKind: String, Sendable, CaseIterable { case rating, amount, count, yesno, note, choice, workout, time, game, project }
public struct RatingOption: Sendable, Hashable { public var value: Int; public var label: String }
public struct QuickPick: Sendable, Hashable { public var value: Double; public var label: String; public var sub: String?
    public var stored: Int? }             // P8.1: a measured amount's pick, the stored value it writes (`value` is then a display number)
public struct AmountSeed: Sendable, Hashable { public var display: Double; public var stored: Int }   // P8.1 (2.2.4)
public struct WeekSeries: Sendable, Hashable { public var labels: [String]; public var longLabels: [String]; public var values: [Double?]; public var todayIndex: Int; public var todayEmpty: Bool; public var beforeWord: String }
public struct AnswerReading: Sendable, Hashable { public var strip: String; public var value: String; public var extra: String? }
public enum AnswerStatus: String, Sendable { case answered, skipped, logged, later, ask }
public struct AnswerInput: Sendable { public var status: AnswerStatus = .answered; public var entries: [EntryRef] = []; public var allEntries: [EntryRef] = []
    public var previous: (date: String, rows: [EntryRef])?; public var running: Bool = false; public var date: String?; public var today: String?
    // P9.2 (2.2.7): the summary's rows ask for the pace; `now` nil reads dayNoon(day); partsState as 08's PartsState() when unread (C-139)
    public var pace: Bool = false; public var now: Date? = nil; public var partsState: PartsState = PartsState() }
public struct SequenceItem: Sendable, Hashable { public var uri: String; public var tracker: TrackerRef; public var status: QueueStatus; public var later: Bool }
public enum FlowAction: Sendable, Hashable {
    case resume(rkey: String?, date: String, n: Int)
    case start(date: String, n: Int)
    case summary(rkey: String?, date: String)
    case none(next: Date?, logged: Bool)
}
public struct PrivacySentence: Sendable, Hashable { public var kind: String; public var text: String }   // "public" | "off-profile"
public struct StreakWordsResult: Sendable, Hashable { public var value: String; public var rule: String }
public struct RowChanges: Sendable { public var keep: [EntryRef]; public var edit: [(entry: EntryRef, fields: [FieldValue])]; public var add: [[FieldValue]]; public var remove: [EntryRef] }
public struct FlowContext: Sendable {
    public var device: CheckinDevice?; public var records: [OccurrenceRecord]; public var trackers: [TrackerRef]
    public var entriesByTracker: [String: [EntryRef]]; public var laterFor: @Sendable (String, String) -> [String]
    public var pausedUntil: String?; public var pauses: [PauseStretch]?
}
public struct CheckinFlow: Sendable {
    public let model: CheckinModel; public let words: DateWords; public let locale: Locale
    public let viewer: UnitsViewer        // P8.1: a measured amount's unit, step, picks and readings (2.2)
    public static let appendingKinds: [CardKind] = [.note, .choice, .workout, .time]
    public static func cardKind(_ t: TrackerRef) -> CardKind
    public static func vocabulary(_ t: TrackerRef) -> [String]
    public static func categories(_ t: TrackerRef) -> [String]
    public static func ratingOptions(_ t: TrackerRef) -> [RatingOption]
    public func ratingWord(_ t: TrackerRef, _ value: Double) -> String
    public static func isLiftForm(_ t: TrackerRef) -> Bool                 // was isWorkout (P8.5: 09's workout is another thing)
    public func question(_ t: TrackerRef, kind: CardKind? = nil, day: String? = nil) -> String   // was static: a measured amount's unit
    public static func noLabel(_ t: TrackerRef, kind: CardKind? = nil, day: String? = nil) -> String?
    public static func takesNote(_ k: CardKind) -> Bool
    public static func hint(_ k: CardKind, desktop: Bool = false, dayLabel: String? = nil) -> String?
    public static func keysLine(rating: Int = 0, note: Bool = true, reviewing: Bool = false, later: Bool = true) -> String
    public static func footHint(_ k: CardKind, _ t: TrackerRef, rows: Int = 0) -> String?
    public func weekdayName(_ day: String) -> String
    public func longDate(_ day: String) -> String
    public func dayWord(_ day: String?, today: String?) -> String
    public func sameAsTitle(_ day: String?, today: String?) -> String
    public func queueTitle(_ day: String?, today: String?, now: Date?) -> String
    public static func dayEntry(_ e: [EntryRef], date: String) -> EntryRef?
    public func occurrenceEntries(_ o: OccurrenceRecord?, tracker: TrackerRef?, entries: [EntryRef]) -> [EntryRef]
    public func clockSession(_ o: ReadOccurrence, entries: [EntryRef]) -> EntryRef?
    public func clockOnCard(_ running: RunningClock?, uri: String?, date: String?) -> Bool
    public static func gameSessionOn(_ e: [EntryRef]?, date: String, exclude: [String] = []) -> EntryRef?
    public static func importedRowsOn(_ e: [EntryRef]?, date: String, exclude: [String] = []) -> [EntryRef]   // P8.6 (2.2.3)
    public func claimedOn(_ records: [OccurrenceRecord], checkinId: String, date: String, except: String? = nil) -> [String]
    public func sessionTimes(date: String, seconds: Double, now: Date, startedAt: String? = nil) -> (startedAt: Date, endedAt: Date)?
    public static func realValue(_ t: TrackerRef?, _ e: EntryRef?) -> Double?
    public func step(_ t: TrackerRef) -> Double                            // was static: a measured amount's display step
    public static func weeklySumGoal(_ t: TrackerRef) -> Double?            // the REAL target
    public static func dailyTarget(_ t: TrackerRef) -> Double?
    public func weekSum(_ t: TrackerRef, _ e: [EntryRef], date: String, excludeDate: String? = nil) -> Double
    public func amountPicks(_ t: TrackerRef, _ e: [EntryRef], date: String) -> [QuickPick]
    public func countPicks(_ t: TrackerRef) -> [QuickPick]
    public func amountStart(_ t: TrackerRef, _ e: [EntryRef], date: String) -> Double     // a measured amount's display number
    public func amountSeed(_ t: TrackerRef, _ e: [EntryRef], date: String) -> AmountSeed?  // P8.1; nil for free text
    public func rowDetail(_ fields: [FieldDef], _ e: EntryRef?, skipKey: String? = nil, tracker: TrackerRef? = nil) -> String
    public func sessionRows(_ t: TrackerRef, _ e: [EntryRef]) -> [(id: String, name: String, detail: String, entry: EntryRef)]
    public static func lastSessionBefore(_ e: [EntryRef], date: String, exclude: [String] = []) -> (date: String, rows: [EntryRef])?
    public static func sameRows(_ a: [EntryRef], _ b: [EntryRef]) -> Bool
    public static func rowChanges(_ e: [EntryRef], rows: [[FieldValue]]) -> RowChanges
    public func cardMeta(_ t: TrackerRef, kind: CardKind, entries: [EntryRef], date: String,
                         partsState: PartsState = PartsState()) -> String?   // P9.2 (2.2.6): 05's TrackerPage.paceReading first
    public func runOfDays(_ e: [EntryRef], date: String) -> Int
    public func weekSeries(_ t: TrackerRef, _ e: [EntryRef], date: String, today: String? = nil) -> WeekSeries
    public static func lastNoteBefore(_ e: [EntryRef], date: String) -> (text: String, date: String)?
    public func noteTitle(_ noteDate: String?, date: String) -> String
    public func ratingWeekNote(_ t: TrackerRef, _ s: WeekSeries) -> String?
    public func answerReading(_ t: TrackerRef, kind: CardKind, answer: AnswerInput) -> AnswerReading
    public func sequenceFor(_ c: CheckinDef, occurrence: OccurrenceRecord?, trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]], later: [String], day: String?, checkinOrder: Bool = false) -> [SequenceItem]
    public func resolveOccurrence(_ c: CheckinDef?, now: Date, ctx: FlowContext) -> FlowAction
    public func summaryOccurrence(checkinId: String, records: [OccurrenceRecord], today: String) -> OccurrenceRecord?
    public static func numberWord(_ n: Double) -> String
    public static func summaryLine(answered: Int = 0, skipped: Int = 0, later: Int = 0, open: Int = 0, desktop: Bool = false) -> String
    public func challengePeriodWords(start: String?, end: String?) -> String
    public static func raceRank(_ board: [(rank: Int?, you: Bool)]) -> Int?
    public static func raceTitle(_ name: String?, rank: Int?) -> String
    public static func laterWords(_ c: CheckinDef?) -> String
    public static func privacySentence(_ t: [TrackerRef]) -> PrivacySentence?
    public static func streakWords(_ c: CheckinDef?, _ r: StreakResult?) -> StreakWordsResult?
}

// Util/Checkin/CheckinFlowMerge.swift
public enum OccurrenceMerge {
    public static let maxList = 64
    public static func merge(local: JSONObject?, server: JSONObject?, base: JSONObject?) -> JSONObject?
    public static func same(_ a: JSONObject?, _ b: JSONObject?) -> Bool
}
```

`FlowAction.none(next:logged:)` carries `logged: true` only for the "nothing
to ask today" case; `next` is the next occurrence's `at` otherwise.

```swift
// Util/Checkin/CheckinSetup.swift
public struct DaysPhrase: Sendable, Hashable { public var lead: String; public var tail: String; public var every: Bool }
public struct CheckinDraft: Sendable, Hashable {
    public var name: String; public var trackers: [String]; public var kind: String     // raw (unknown kept)
    public var times: [String]; public var spare: [Bool]; public var timesCount: Int?
    public var days: [Int]; public var draws: Int; public var window: CheckinWindow; public var perPeriod: Int; public var period: String
    public var paused: Bool; public var prompts: [String: String]; public var original: CheckinSchedule?
}
public struct DraftSlotPatch: Sendable, Hashable { public var times: [String]; public var spare: [Bool]; public var timesCount: Int? }
public struct DeviceFromDraft: Sendable, Hashable { public var touches: Bool; public var times: [String]?; public var window: CheckinWindow? }  // {} → touches false
public struct CheckinRow: Sendable, Hashable { public var id: String?; public var title: String; public var subtitle: String; public var paused: Bool; public var count: Int }
public enum ChoiceBlock: String, Sendable { case space, connected }
public struct TrackerChoice: Sendable, Hashable { public var uri: String; public var name: String; public var color: TrackerLabel; public var included: Bool; public var blocked: ChoiceBlock?; public var archived: Bool; public var connected: Bool; public var why: String }
public struct OrderRow: Sendable, Hashable { public var uri: String; public var tracker: TrackerRef; public var name: String; public var color: TrackerLabel; public var archived: Bool; public var connected: Bool; public var asked: Bool; public var why: String }
public struct PauseState: Sendable, Hashable { public var paused: Bool; public var until: Date? }
public typealias DraftErrors = [String: String]          // keys from ERROR_ORDER
public struct CheckinSetup: Sendable {
    public let cal: JSCalendar; public let words: DateWords
    public static let weekdays: [(value: Int, short: String, long: String)]; public static let allDays = [1, 2, 3, 4, 5, 6, 7]
    public static let setupKinds: [(value: ScheduleKind, title: String, description: String)]
    public static let privacyLine: String; public static let nameMax = 64, maxTimes = 24, maxCheckins = 32, maxCheckinTrackers = 64
    public static let errorOrder = ["name", "trackers", "times", "days", "window"]
    public static func howMany(_ n: JSONValue?) -> String
    public static func joinWords(_ l: [String?]) -> String
    public static func cleanClock(_ t: String?) -> String?
    public static func cleanTimes(_ l: [String?]) -> [String]
    public static func cleanDays(_ l: [JSONValue]) -> [Int]
    public static func daysPhrase(_ days: [JSONValue]?) -> DaysPhrase
    public static func windowOf(_ d: CheckinDevice?) -> CheckinWindow
    public static func scheduleWords(_ c: CheckinDef?, device: CheckinDevice?) -> String
    public static func trackerCount(_ n: Int) -> String
    public static func canAsk(_ t: TrackerRef?) -> Bool
    public static func askedTrackers(_ c: CheckinDef?, _ byUri: [String: TrackerRef]) -> [TrackerRef]
    public static func checkinName(_ c: CheckinDef?) -> String
    public static func checkinRow(_ c: CheckinDef, device: CheckinDevice?, byUri: [String: TrackerRef]?) -> CheckinRow
    public func dayAfter(_ now: Date, _ n: Int = 1) -> String
    public func pauseEnd(for dayKey: String?) -> Date?
    public func untilWords(_ until: Date?, now: Date?) -> String
    public func pauseState(_ config: CheckinsValue?, now: Date?) -> PauseState
    public static func suggestTime(_ taken: [String]) -> String
    public static func suggestName(_ used: [String], time: String) -> String
    public static func draftFrom(_ c: CheckinDef?, device: CheckinDevice?, suggest: String = "20:30") -> CheckinDraft
    public static func addTimeSlot(_ d: CheckinDraft) -> DraftSlotPatch?
    public static func removeTimeSlot(_ d: CheckinDraft, at i: Int) -> DraftSlotPatch?
    public static func timesNote(_ d: CheckinDraft) -> String
    public static func scheduleFromDraft(_ d: CheckinDraft) -> CheckinSchedule
    public static func deviceFromDraft(_ d: CheckinDraft) -> DeviceFromDraft
    public static func promptChanges(_ d: CheckinDraft, _ byUri: [String: TrackerRef]) -> [(tracker: TrackerRef, prompt: String)]
    public static func draftKey(_ d: CheckinDraft?) -> String                 // canonical JSON (sorted keys)
    public static func isDirty(_ d: CheckinDraft?, initial: CheckinDraft?, _ byUri: [String: TrackerRef]) -> Bool
    public static func savedTrackerUris(_ l: [String]) -> [String]
    public static func validateDraft(_ d: CheckinDraft, asked: Int? = nil, missing: Int = 0, nameHint: String = "Evening") -> DraftErrors
    public static func windowCrossesMidnight(_ w: CheckinWindow?) -> Bool
    public static func notAskedWhy(_ t: TrackerRef?) -> String
    public static func trackerChoices(_ t: [TrackerRef], included: [String]) -> [TrackerChoice]
    public static func orderRows(_ list: [String], _ byUri: [String: TrackerRef]) -> [OrderRow]
    public static func trackerCounts(_ list: [String], _ byUri: [String: TrackerRef]) -> (asked: Int, missing: Int)
    public static func toggleIn(_ list: [String], uri: String, on: Bool, _ byUri: [String: TrackerRef]) -> [String]
    public static func moveIn(_ list: [String], uri: String, delta: Int, isShown: (String) -> Bool = { _ in true }) -> (list: [String], index: Int, total: Int)?
    public static func movedWords(_ name: String, delta: Int, index: Int, total: Int) -> String
}

// Util/Checkin/Reminders.swift
public enum ReminderEligibility: String, Sendable { case ok, kind, noTime = "no-time" }
public struct ReminderSchedule: Sendable, Hashable, Codable {
    // `kind` is the raw string ("times" | "random"): 01-model's `LexEnum` is not `Codable`, so a
    // `ScheduleKind` stored property would stop `Codable` synthesis (verified with swiftc 6.4.1).
    public var checkinId: String; public var name: String; public var kind: String; public var count: Int; public var days: [Int]
    public var times: [String]; public var window: CheckinWindow?; public var timezone: String; public var paused: Bool; public var pausedUntil: String?
}
public struct ReminderRowInput: Sendable { public var support: String?; public var eligibility: ReminderEligibility = .ok; public var config: String?
    public var permission: String?; public var online: Bool?; public var on: Bool = false; public var pending: Bool = false; public var busy: String?; public var endsOnSave: Bool = false }
public struct ReminderRow: Sendable, Hashable { public var state: String; public var checked: Bool; public var disabled: Bool; public var description: String; public var showPrivacy: Bool }
public enum Reminders {
    public static let kinds: [ScheduleKind] = [.times, .random]
    public static let label = "Remind me on this device"
    public static let copy: [String: String]                 // REMINDER_COPY
    public static func eligibility(_ c: CheckinDef?, device: CheckinDevice?) -> ReminderEligibility
    public static func schedule(_ c: CheckinDef?, device: CheckinDevice?, timezone: String?, pausedUntil: String? = nil) -> ReminderSchedule?
    public static func fingerprint(_ s: ReminderSchedule?) -> String
    public static func sameMoments(_ a: ReminderSchedule?, _ b: ReminderSchedule?) -> Bool
    public static func privacy(kind: ScheduleKind?) -> String
    public static func row(_ i: ReminderRowInput) -> ReminderRow
    // backend/lib/push-schedule.js twins the native planner needs (2.5.1)
    public static let staleSeconds: TimeInterval = 30 * 60
    public static func notificationTitle(_ name: String?) -> String           // reminderText(name).title
    public static func notificationThread(_ checkinId: String) -> String      // "checkin-<id>" (the web tag)
    public static func deepLink(_ checkinId: String) -> String                // "/check-in/" + percent-encoded id
    public static func isPausedAt(paused: Bool, pausedUntil: String?, at: Date) -> Bool
}
```

`isIosLike` and `pushSupportFrom` are not ported (web only); the app maps
`UNAuthorizationStatus` into `ReminderRowInput` (section 2.5). Scheduling the
local notifications (`UNCalendarNotificationTrigger` per moment from
`occurrencesFor`, re-planned on launch, on check-in edits and at midnight,
within iOS's 64 pending-request limit) belongs to the app target, not
TrackerKit.

### 3.12 Goal pace

```swift
// Util/Goals/GoalPace.swift (P9.2, P9.3, D-30; 2.21)

/// The reader's figure formatter (2.21.11): the JS `fig(real, { places, bare, trim })` and `fig.amount(real)`.
/// Built by 05's TrackerPage.goalFigureWords (a tracker) and 06's Groups.challengeFigure (a challenge).
public struct GoalFigureFormatter: Sendable {
    public struct Options: Sendable, Hashable {
        public var places: Int?               // nil: the JS key absent
        public var bare: Bool; public var trim: Bool
        public init(places: Int? = nil, bare: Bool = false, trim: Bool = false)
    }
    public let text: @Sendable (Double, Options) -> String
    public let amount: @Sendable (Double) -> Double            // the number it prints, in the reader's unit
    public init(text: @escaping @Sendable (Double, Options) -> String,
                amount: @escaping @Sendable (Double) -> Double = { $0 })   // JS amountOf: the real itself when fig.amount is absent
    public func callAsFunction(_ real: Double, places: Int? = nil, bare: Bool = false, trim: Bool = false) -> String
}

public enum GoalPace {
    public static let maxCheckpoints = 12                                         // MAX_CHECKPOINTS
    public static let goalFigureKeys = ["targetValue", "min", "max", "startValue"]  // GOAL_FIGURE_KEYS

    // Every result type has a public memberwise init; tests and 05's, 06's and 12's fixtures build them.
    public struct PlanPoint: Sendable, Hashable { public var x: Int; public var y: Double
        public init(x: Int, y: Double) }
    public enum PaceState: String, Sendable { case on, behind }
    public struct PaceAlong: Sendable, Hashable {                                 // paceAlong's result (2.21.7)
        public var state: PaceState
        public var expected: Double           // the line's figure
        public var shown: Double              // the figure compared (a count's whole number)
        public var behindBy: Double; public var remaining: Double
        public var daysLeft: Int; public var elapsed: Int; public var span: Int
        public var projected: Double?; public var reachDay: String?
        public init(state: PaceState, expected: Double, shown: Double, behindBy: Double, remaining: Double,
                    daysLeft: Int, elapsed: Int, span: Int, projected: Double? = nil, reachDay: String? = nil)
    }
    public enum PlanPace: Sendable, Hashable {
        case met
        case past(short: Double)
        case along(PaceAlong)
        public var state: String { get }      // "met", "past", "on" or "behind", as the JS `state`
    }
    public enum CheckpointState: String, Sendable { case later, reached, missed, next }
    public struct PlanCheckpoint: Sendable, Hashable {
        public var value: Double              // REAL (fromStored at the plan's targetScale)
        public var date: String?              // a day key; nil: undated
        public var name: String               // trimmed; "" for none
        public var state: CheckpointState
        public var reachedOn: String?; public var toGo: Double?; public var short: Double?
        public init(value: Double, date: String? = nil, name: String = "", state: CheckpointState = .later,
                    reachedOn: String? = nil, toGo: Double? = nil, short: Double? = nil)
    }
    public struct PlanEnd: Sendable, Hashable {
        public var day: String; public var value: Double
        public var checkpoint: Int?           // its index in Plan.checkpoints; nil when By when ends the line
        public init(day: String, value: Double, checkpoint: Int? = nil)
    }
    public struct Plan: Sendable, Hashable {                                      // goalPlan's result (2.21.6)
        public var agg: String                // reachAggOf's: "" for an aggregation that isn't a string (2.21.2)
        public var whole: Bool
        public var direction: String          // "increase" or "decrease"
        public var current: Double?           // nil only when noReading
        public var target: Double; public var met: Bool; public var noReading: Bool
        public var startDay: String; public var originDay: String?; public var baseline: Double?
        public var countFrom: String?; public var deadlineDay: String?; public var reachedOn: String?
        public var end: PlanEnd?; public var pace: PlanPace?
        public var points: [PlanPoint]; public var t: Int
        public var checkpoints: [PlanCheckpoint]
        public init(agg: String = "sum", whole: Bool = false, direction: String = "increase", current: Double? = nil,
                    target: Double = 0, met: Bool = false, noReading: Bool = false, startDay: String = "",
                    originDay: String? = nil, baseline: Double? = nil, countFrom: String? = nil,
                    deadlineDay: String? = nil, reachedOn: String? = nil, end: PlanEnd? = nil,
                    pace: PlanPace? = nil, points: [PlanPoint] = [], t: Int = 0, checkpoints: [PlanCheckpoint] = [])
    }
    public struct CheckpointProbe: Sendable, Hashable {                           // a row checkpointIssuesFor reads
        public var value: Double?             // nil: JS null, '' or a string that reads as NaN
        public var date: String               // a day key or ""
        public init(value: Double?, date: String)
    }
    public struct CheckpointIssue: Sendable, Hashable {
        public var issue: String              // "", "past", "late", "early" or "order"
        public var prior: Double?             // only with "order"
        public init(issue: String, prior: Double? = nil)
    }
    public struct PaceRow: Sendable, Hashable { public var title: String; public var value: String
        public init(title: String, value: String) }
    public struct CheckpointWords: Sendable, Hashable { public var title: String; public var subtitle: String; public var value: String
        public init(title: String, subtitle: String, value: String) }

    // Days (2.21.1): nil where a key doesn't parse (C-237)
    public static func daysFrom(_ a: String, _ b: String, cal: JSCalendar) -> Int?
    public static func addDays(_ day: String, _ n: Int, cal: JSCalendar) -> String?

    // Which goals build (2.21.2). The overloads with no goal read t?.goal (goalOf, the JS default).
    public static func reachAggOf(_ t: TrackerRef?) -> String
    public static func reachAggOf(_ t: TrackerRef?, _ g: Goal?) -> String     // "" for an aggregation that isn't a string (2.21.2)
    public static func countsWhole(_ t: TrackerRef?) -> Bool
    public static func countsWhole(_ t: TrackerRef?, _ g: Goal?) -> Bool
    public static func readsPerDay(_ t: TrackerRef?) -> Bool
    public static func readsPerDay(_ t: TrackerRef?, _ g: Goal?) -> Bool
    public static func buildsOverTime(_ t: TrackerRef?) -> Bool
    public static func buildsOverTime(_ t: TrackerRef?, _ g: Goal?) -> Bool

    // The goal's figures and checkpoints (2.21.3, 2.21.4)
    /// Moves targetValue, min, max, startValue and each checkpoint's value; nil in, nil out; nothing moved: g unchanged.
    public static func mapGoalFigures(_ g: Goal?, _ fn: (Double) -> Double?) -> Goal?
    public static func checkpointsOf(_ g: Goal?) -> [JSONObject]                         // the raw #checkpoint objects kept
    public static func orderCheckpoints(_ list: [JSONObject], direction: String = "increase") -> [JSONObject]   // stable
    public static func checkpointIssuesFor(_ list: [CheckpointProbe], target: Double, down: Bool = false,
                                           deadline: String = "", startDay: String = "") -> [CheckpointIssue]   // target NaN: none
    public static func checkpointProblem(_ g: Goal?, startDay: String? = nil, cal: JSCalendar) -> String           // nil startDay reads g.startDate
    public static func checkpointProblemCount(_ g: Goal?, startDay: String? = nil, cal: JSCalendar) -> Int

    // The plan (2.21.5 to 2.21.7)
    public static func hasPlan(_ t: TrackerRef?, cal: JSCalendar) -> Bool
    public static func hasPlan(_ t: TrackerRef?, _ g: Goal?, cal: JSCalendar) -> Bool
    public static func planStartDay(_ t: TrackerRef?, days: [GoalSeries.Day] = [], now: Date, cal: JSCalendar) -> String
    public static func lineAt(_ points: [PlanPoint], _ t: Int) -> Double?
    public static func paceAlong(points: [PlanPoint], t: Int, current: Double, baseline: Double, target: Double,
                                 direction: String = "increase", whole: Bool = false, today: String? = nil,
                                 cal: JSCalendar) -> PaceAlong
    /// entries nil: not loaded (nil). viewer builds the GoalEngine; no figure here reads it.
    public static func goalPlan(_ t: TrackerRef, entries: [EntryRef]?, now: Date, cal: JSCalendar, viewer: UnitsViewer) -> Plan?

    // Start again (2.21.8): nil where the JS returns the goal itself (no goal, or no plan)
    public static func restartedGoal(_ t: TrackerRef, now: Date, countFrom: String? = nil, cal: JSCalendar) -> Goal?
    public static func startAgainGoal(_ t: TrackerRef, now: Date, cal: JSCalendar) -> Goal?
    public static func startAgainWords(_ t: TrackerRef, now: Date, cal: JSCalendar, locale: Locale) -> String
    public static func canStartAgain(_ plan: Plan?) -> Bool

    // The words (2.21.9)
    public static func dayText(_ day: String?, now: Date, cal: JSCalendar, locale: Locale) -> String       // "Dec 31", "Jan 2, 2027"
    public static func whenText(_ day: String?, now: Date, cal: JSCalendar, locale: Locale) -> String      // "today", "yesterday", dayText
    public static func rateWords(_ remaining: Double, daysLeft: Double, fig: GoalFigureFormatter, reading: Bool = false) -> String
    public static func endText(_ plan: Plan?, fig: GoalFigureFormatter, now: Date, cal: JSCalendar, locale: Locale) -> String
    public static func paceShort(_ plan: Plan?, fig: GoalFigureFormatter, now: Date, cal: JSCalendar, locale: Locale,
                                 carriesFigure: Bool = false) -> String
    public static func paceNote(_ plan: Plan?, fig: GoalFigureFormatter, toGo: String, now: Date, cal: JSCalendar,
                                locale: Locale) -> String?                                                 // nil: JS null
    public static func paceLine(_ plan: Plan?, fig: GoalFigureFormatter, now: Date, cal: JSCalendar, locale: Locale) -> String
    public static func paceRows(_ plan: Plan?, fig: GoalFigureFormatter, now: Date, cal: JSCalendar, locale: Locale) -> [PaceRow]
    public static func checkpointRow(_ plan: Plan, _ c: PlanCheckpoint, fig: GoalFigureFormatter, now: Date,
                                     cal: JSCalendar, locale: Locale) -> CheckpointWords
    public static func paceMark(_ plan: Plan?) -> Double?                                                    // 0...1

    // A challenge (2.21.10)
    /// A nil or "" startDay or endDay is no day (JS `!startDay`): ''.
    public static func challengePaceWords(current: Double, target: Double, startDay: String?, endDay: String?,
                                          now: Date, fig: GoalFigureFormatter, whole: Bool = false, reaches: String = "",
                                          cal: JSCalendar) -> String
}
```

- **Defaults.** Every JS `now = new Date()` is a required `now:` (C-31);
  every JS `goal = goalOf(tracker)` is the overload without the goal.
  Nothing here holds state, so `GoalPace` is a namespace; each call takes
  the injected `cal` (and `locale` where it prints a day). A function
  that reads a goal's stored day (`stampDay`) takes `cal`.
- **Callers** (what each reads; the JS imports of `goalPace.js` at
  `7ad3c23`):
  - 04: `GoalFormModel` (2.9: `maxCheckpoints`, `buildsOverTime`,
    `checkpointIssuesFor`, `orderCheckpoints`), `GoalText` (2.10.4,
    2.10.5: `buildsOverTime`, `dayText`) and `Completions` (2.18.3:
    `hasPlan`, `goalPlan`, `checkpointsOf`).
  - 05: `TrackerPage` (2.5.14: `goalPlan`, `hasPlan`, `reachAggOf`,
    `countsWhole`, `checkpointsOf`, `maxCheckpoints`, `paceShort`,
    `paceLine`, `paceNote`, `paceRows` giving `[PaceRow]`,
    `checkpointRow` giving `CheckpointWords`, `paceMark`,
    `canStartAgain`, `startAgainWords` and `dayText(_:now:cal:locale:)`,
    for `paceReading`, `paceClause`, `goalPlanSections` and
    `heroModel`'s pace note and mark; its `goalFigureWords` builds the
    `GoalFigureFormatter` they take), `TrackerForm`
    (`checkpointProblemCount(_:startDay:cal:)`, `mapGoalFigures`),
    `TrackerDraft` (`mapGoalFigures`) and `BoardTiles` (`dayText`).
  - 06: `ShareLog.logShareFigure` (`dayText`, with
    `GoalEngine.countFromDay`, 3.5) and `ChallengeReadings.paceLine`
    (`challengePaceWords`, with the `GoalFigureFormatter` that
    `Groups.challengeFigure` builds).
  - 02: `TrackerStore.copyTracker` (`hasPlan(_:_:cal:)` and
    `restartedGoal(_:now:countFrom:cal:)` read `?? goal`, with
    `Dates.dayStamp(_:)`, 2.12.1). Its auto-share goal trigger reads no
    `GoalPace`: `GoalEngine.deriveGoalStatus` (3.5) and
    `Dates.stampDay(_:)` for the latch.
  - 12: `ConnectionEditorState` (`mapGoalFigures`), `GoalPlanView`'s
    Start again (`startAgainGoal`; nil does nothing) and
    `GoalPlanFields` (`maxCheckpoints`, `dayText`). 12 names the rest
    (`buildsOverTime`, `checkpointProblemCount`, `checkpointRow`,
    `goalPlan`, `paceShort`, `paceNote`, `paceMark`, and
    `GoalEngine.countFromDay`) as the rules behind 05's models. It reads
    the form's checks through `GoalFormModel` (`builds`, `canCountFrom`,
    `startDay`, `checkpointIssues`, `nextCheckpoint`,
    `goalFrom(_:_:prev:)`; 3.5) and a goal held for the parts through
    `ProjectModel.goalPartsHold` (3.8).
- **Numbers.** Every figure is a REAL `Double`; the JS's `Number(x) ||
  0` reads are `jsNumber` with NaN as 0 (2.0.4). `daysLeft`, `elapsed`
  and `span` are whole; `rateWords` takes `daysLeft` as a `Double` (any
  caller here passes a whole number) and prints it with
  `jsNumberString` in `spanText`.
- **Identity.** `end.checkpoint` is an index, and `inside` leaves out that
  index, not a value (2.21.6). `restartedGoal`, `startAgainGoal` and
  `startAgainWords` test nil, never `==` (2.21.8). `mapGoalFigures`
  returns `g` unchanged when nothing moved (2.21.3).
- **Sorts.** `orderCheckpoints` and `goalPlan`'s sorts (the end's pick,
  the checkpoints inside the line) use an internal `v8Sort`: `Array#sort`
  as V8 runs it under 64 items (one run found, a strictly descending one
  reversed, then binary insertion; a NaN comparison reads 0), so an
  inconsistent comparator (a value that reads NaN) orders as the web
  does. From 64 items it is a stable sort; V8 merges runs there, and with
  an inconsistent comparator its order is its own. The lexicon caps
  checkpoints at 12 (`maxCheckpoints`) and `goalPlan`'s comparators are
  consistent, so no record reaches the difference.
- **Limits.** `paceAlong`'s `t` is always `daysFrom` of two parsed days
  (2.21.1), so it is bounded; a `t` near `Int.max` would trap on `t + 1`,
  and no caller passes one.

---

## 4. Port order and dependencies

| Step | Swift files | Depends on (this spec) | Depends on (other specs) |
|---|---|---|---|
| 1 | `JSCalendar`, `DayValue` | | 01-model `LocalDay`, `JSDate`, lenses |
| 2 | `JSFormat`, `DateWords` | 1 | 01-model `jsNumberString`, `jsToFixed`, `jsRound` |
| 3 | `Duration`, `NumMath`, `Labels`, `Schemes` | 2 | 01-model `PaletteScheme`, K1.2's `TrackerRef` (`Labels`' overloads), 06's `JSText.utf8Equal` (`Labels`, built K1.1) (`DurationText.clockText`/`parseClock` are read by 07 and 09) |
| 4 | `Dates` | 1, 2 | |
| 5 | `Metrics` | 1, 2, 4 (`Dates.parseDayKey`: period keys) | 01-model `Goal`, `Cadence`, `TrackerRef` |
| 6 | `Rollup` | | 01's `jsNumber(string:)` (C-182); 06's `JSText.utf8Equal` (built K1.1) |
| 7 | `Analytics`, `GameAnalytics` | 1, 2, 4 (`Dates.parseDayKey`), 5 (shapes), 6 | 01-model `EntryRef`, `FieldValue`, `GameRound`, `ScoringRule`, `Scale`; 06's `JSText` (built K1.1); 07 `Units` (`isNullish`, `isString`, `jsSame`, Swift `internal`, not `private`); 09 `WorkoutRoute` (`jsMax`, `jsMin`, Swift `internal`, not `private`) |
| 8 | `GoalEngine` (with `goalSeriesDays`), `GoalPace` (P9.2, 2.21, 3.12) | 2, 3, 4, 5, 7 | 01-model `Kinds` (`substrateOf`, `goalOf`), `Scale` (`fromStored`), the `Goal` lens; 07 `Figures`, `FigureHelpers` (`goalFigureOpts`), `UnitsViewer`; 09 `Workout.isMovingField` (`GoalPace.buildsOverTime`) |
| 9 | `Pace`, `GoalText` | 2, 3, 4, 8 | kinds `goalsForInput`; trackerSettings helpers (inlined, 2.10.5); 07 `Figures`, `FigureHelpers`; P9.2: step 8's `GoalPace` (`buildsOverTime`, `dayText`), 09 `workout.sportOf` |
| 10 | `GoalForm` | 3, 4, 8 | kinds `REACH_AGG_FOR_INPUT`, `GOALS_FOR_INPUT`; 07 `units.formatNumberIn`, `Figures`; 09 `Workout` (`isWorkout`, `storedSportOf`, `sportEntry(of:)`), `WorkoutSubject`; P9.2: step 8's `GoalPace` (`buildsOverTime`, `checkpointIssuesFor`, `orderCheckpoints`, `maxCheckpoints`), `trackerDraft.clampText` |
| 11 | `Project`, `ProjectSteps`, `Completions` | 4, 8, 9 | `spaceUri.spaceOfUri`, `trackerPage.goalRowWords`, `trackerDraft.clampText`; 08 `fieldPrivacy.goalReadsPrivate`, `privatePartsHold`, `PartsState` (02 fills it); P9.2: step 8's `GoalPace` (`checkpointsOf`, `goalPlan`, `hasPlan`) |
| 12 | `Readings` | 2, 3, 4, 5, 7, 8, 11 | `kept.paceFor/keptOnDate`, `connection.unitFor/hasConnection`, 06 `FeedItem`; 07 `Figures`, `FigureHelpers` (`measuredOf`, `itemTracker`) |
| 13 | `Leveling`, `LevelText` | 3, 5, 7 | 01-model `FolderRef`; 05 `TrackerList.isSpaceDescriptor` |
| 14 | `ClockMemory`, `TimeTracking`, `TimeEntry` | 4, 7 | 02-store `KeyValueStore`, `RunningClock`; `trackerDraft.clampCategory` |
| 15 | `Dataset` | 2, 4, 6, 7 | 01-model `generateTid`; 07 `units` (`DIMENSIONS`, `decimalsFor`, `isDimension`, `isUnitOf`, `measureFields`, `pickedUnit`), `Figures`, `FigureHelpers`; 09 `Workout` (`isMovingField`, `movingText`, `movingUnitSeconds`, `parseMoving`, `isWorkout`), `WorkoutSubject` |
| 16 | `Cricket`, `Game`, `GameScorecard`, `GamePresets` | 2, 7, 15 | |
| 17 | `Journal` | 4 | 01-model `EntryImage` |
| 18 | `CheckinModel`, `CheckinQueue`, `CheckinStreak` | 1 | 01-model `CheckinDef`, `CheckinSchedule`, `PauseStretch`, `OccurrenceRef`, `occurrenceRkey(checkinId:date:n:)`, `isValidCheckinId` (`Util/RecordKeys.swift`); `spaceUri.isSpaceUri`, `connection.hasConnection` |
| 19 | `CheckinFlowMerge` | | |
| 20 | `CheckinFlow` | 2, 3, 12 (`Readings.fmtReal`/`fmtShort`: the picks, `cardMeta`, `answerReading`), 15, 18; its P9.2 pace through 8 | 07 `Figures`, `FigureHelpers`; 09 `Workout` (`isWorkout`, `sportEntry(of:)`, `rowFigure`, `countWords`), `Workout.Sport`; 08 `FieldPrivacy` (`fieldVisibility` in `cardMeta`'s workout week; `hasFieldVisibility`, `trackerVisibility` in `privacySentence`); 01 `SpaceCopy.notEncrypted`; P9.2: 05 `TrackerPage.paceReading`, `paceClause` (05 2.5.14, built at 05 §4.2 step 5, over step 8's `GoalPace`; `cardMeta`'s pace and `answerReading`'s land with them) |
| 21 | `CheckinSetup`, `Reminders` | 3 (`TrackerLabels.colorIdOf`, 05's `trackerGlyph.colorIdOf` homed here), 18 | `trackerPage.sourceName` |

Steps 1 to 4 gate everything else. 6, 15-17 and 18-19 are independent of the
goal stack and can be built in parallel with 8-13.

Built so far: steps 1 and 2 (K1.1; `DayValue` reads K1.2's `EntryRef`),
and `Labels` of step 3 at K1.4 with K1.2's `TrackerRef` overloads (3.3).
01's `occurrenceRkey` and `isValidCheckinId` (K1.3) are what step 18
calls. K2.1 (2026-12-17) built the rest of steps 3 and 4: `Duration`,
`NumMath`, `Schemes` and `Dates` (53 tests in `DatesTests`,
`DurationTests`, `NumMathTests` and `SchemesTests`). `Dates.dayStamp` and
`stampDay` (P9.2, merged after K2.1) were built at the merge of `42a9fe7`
the same day (5 more `DatesTests`, so 58 in those four suites; 2.12.1,
5.12). K2.2 wave 1 (2026-12-18, commit `cbf4c1d3`) built steps 5 to 7:
`Metrics` (39 tests in `MetricsTests`), `Rollup` (21 in `RollupTests`),
`Analytics` (42 in `AnalyticsTests`) and `GameAnalytics` (14 in
`GameAnalyticsTests`), each compared with the JS under Node 22 across
zones and odd inputs, with no difference left but those this spec states
(2.7, 2.8, 3.4). So wave 1 below is built, and the package stands at
603 tests in 49 suites (487 in 45 before). Wave 2's ports, 07's `units`,
`figures` and `figureHelpers` (K2.1a) and 09's `workout` (K2.1b), are
built too (09's `WorkoutRoute` with `Workout`); they read nothing from
steps 5 to 7, and step 7 reads their internal helpers (wave 1 below).
K2.2 wave 3 (2026-12-18, commit `8075ecc8`) built steps 8 to 10:
`GoalEngine` with `goalSeriesDays` (25 tests in `GoalEngineTests`),
`GoalPace` with `GoalFigureFormatter` (32 in `GoalPaceTests`), `Pace` (7
in `PaceTests`), `GoalText` (31 in `GoalTextTests`) and `GoalForm` (38 in
`GoalFormTests`), with 07 §3.4's two `statusFigureOpts` overloads over
`GoalStatus` (one more in `FigureHelpersTests`, 10), each compared with
the JS under Node 22, with no difference left but those this spec states
(2.6, 2.9, 2.10, 2.15, 2.21, 3.5, 3.12). So K2.2 (steps 5 to 10) is
built. The package stood at 737 tests in 54 suites at `8075ecc8` (603
in 49 before) and stands at 738: the docs fold added 01's
`OrderedJSONTests.negativeZeroReadsAsZero` (01 §4.2) and pinned
`canStartAgain` false in `GoalPaceTests.aTodayThatDoesNotParse` (2.21.6,
still 32 tests).
`GoalStatus.stopped` (3.5, C-153) joins with 08's `ChallengeCountProblem`
(K2.4a) or its one setter, 06's `Challenge.progress` (K2.8). The rest
of wave 3 below, steps 13 and 15 (`Leveling` and `LevelText`;
`Dataset`), is built with steps 14, 16 and 17 as the README's K2.4
(steps 13 to 17). The README takes K2.3 (steps 18, 19 and 21, none
reading the goal stack) first, then K2.4, then wave 4: steps 11, 12
and 20 with 08's `fieldPrivacy` and 07's `trackerMetrics` (K2.4a).

Phase 8 (web P8.1 to P8.6) threads 07, 08 and 09 through the middle of this
order. Build it in four waves:

1. Steps 1 to 7 here (`DurationText.clockText`/`parseClock`,
   `Dates.routeDayWords` and `JSFormat.namesWords` included). Steps 1 to
   6 read nothing from 07, 08 or 09. Step 7 (`Analytics`,
   `GameAnalytics`) reads 07's `Units.isNullish`, `isString` and `jsSame`
   and 09's `WorkoutRoute.jsMax` and `jsMin`, helpers of wave 2's files
   that stay Swift `internal`, never `private`, so it is built after those
   (K2.2's wave 1 followed K2.1a and K2.1b).
2. 07's `units`, `figures` and `figureHelpers`, and 09's `workout` (with
   its `route`, `WorkoutRoute`). They need only steps 2 and 3 here (09's
   moving time is `clockText`) and 01-model's `Scale` (and `TID`, for a
   route's `importRkey`).
3. Steps 8 to 10, 13 and 15 here.
   Step 8 holds `GoalPace` beside `GoalEngine` (P9.2): `goalPlan` reads
   the engine's status and series, and `GoalText` and `GoalForm` (steps 9
   and 10) read `GoalPace`, so build it with the engine. It needs 07's
   `goalFigureOpts` and 09's `isMovingField` (wave 2). 05's
   `paceReading` and `paceClause` (05 2.5.14) wait on it, and step 20's
   pace (`cardMeta`, `answerReading`) waits on them; 06's
   `ChallengeReadings.paceLine` (06 §4 row 7) waits on its
   `challengePaceWords`.
4. 08's `fieldPrivacy` and 07's `trackerMetrics`, together with steps 11,
   12 and 20 here. In JS these modules
   import one another in a ring (`readings` → `project` → `fieldPrivacy` →
   `trackerMetrics` → `readings`, and `fieldPrivacy` → `dataset`). JS
   resolves the ring because its functions are hoisted. In Swift the ring
   is harmless: TrackerKit is one module, so its files see each other
   with no import order. Their tests still need all of them, so write
   them together. Step 20 (`CheckinFlow`) is built after step 12 and
   08's `FieldPrivacy`, in this wave: every card's picks, `cardMeta` and
   `answerReading` print through `Readings.fmtReal` and `fmtShort`, and
   `cardMeta`'s workout week and `privacySentence` read `fieldVisibility`
   (the JS imports both modules), and it is outside the ring (nothing
   it reads imports `checkinFlow.js`). Its P9.2 pace (what `cardMeta`
   puts first, and `answerReading`'s) lands once 05's
   `TrackerPage.paceReading` and `paceClause` are built (05 §4.2 step
   5), with 5.4's `pace:` rows; 5.4's other rows hold no goal with a
   plan, so they pass before it.

Every measured branch in wave 3 has the form `measuredFigure(...) ?? <the
old code>`. So the free-text vectors in section 5 exercise only the old
path, and they pass as soon as 07's functions exist and return nil for an
unmeasured tracker. The measured vectors need 07 complete. The store (02-store) needs
from this spec, in its own build order: `Metrics` (`habitStreak`,
`goalReached`, `allTimeMaxScaled`, `streakMilestone`, `todayValueScaled`,
`habitPeriod`, `habitTarget`), `Analytics` (`dailyItemCounts`,
`findSessionConflicts`), `GameAnalytics` + `Cricket` (`gameSessionTotal`,
`deriveGameResult`, `cricketState`, `deriveCricketResult`), `GoalEngine`,
`ProjectModel.stepsInOrder`, `CheckinModel.withoutDeviceFields`,
`OccurrenceMerge`. The app's HealthKit, App Intents and Siri layers
(20-healthkit, 21-appintents-siri) read goal status, streaks and readings
through `GoalEngine`, `Metrics`, `Readings` and `CheckinModel` only.

---
## 5. Test vectors

All vectors: `TimeZone(identifier: "Europe/London")`, locale `en_US` unless
stated. `D(y, m0, d, h, mi)` means `JSCalendar.make(...)` (a JS `new Date`).
`TODAY = '2026-10-18'` (a Sunday), `NOW = D(2026, 9, 18, 20, 20)`,
`MON_AM = D(2026, 9, 19, 7, 30)`, `MONDAY = '2026-10-19'`. Records in the
check-in groups are occurrence records
`{ uri: 'at://did:plc:test/app.ethogram.checkin/<rkey>', rkey, value: { checkin, date, n, answered, skipped, startedAt, createdAt, finishedAt? } }`
with `startedAt = iso(date, start)`, `finishedAt = iso(date, finish)`
(defaults start `20:31`, finish `20:52`; `finish: null` = no `finishedAt`).

### 5.1 JSCalendar (`JSCalendarTests`)

| Input | Expected |
|---|---|
| `make(2026, 2, 29, 1, 30)` (London) | `2026-03-29T01:30:00.000Z`, local hour 2 |
| `make(2026, 2, 29, 0, 90)` | `2026-03-29T01:30:00.000Z` |
| `make(2026, 9, 25, 1, 30)` | `2026-10-25T00:30:00.000Z` (earlier instant) |
| `make(2026, 9, 25, 0, 0)` | `2026-10-24T23:00:00.000Z` |
| `make(2026, 9, 25, 2, 0)` | `2026-10-25T02:00:00.000Z` |
| `make(2026, 0, 32, 12)` | `2026-02-01T12:00:00.000Z` |
| `make(2026, 1, 30)` | `2026-03-02T00:00:00.000Z` |
| `make(2026, 11, 31, 23, 60)` | `2027-01-01T00:00:00.000Z` |
| `addingDays(1, to: make(2026, 2, 28, 1, 30))` | `2026-03-29T01:30:00.000Z` (02:30 BST) |
| `addingDays(1, to: make(2026, 9, 24, 1, 30))` | `2026-10-25T00:30:00.000Z` |
| `startOfDay(make(2026, 9, 25, 12))` | `2026-10-24T23:00:00.000Z` |
| America/Santiago `make(2026, 8, 6)` | `2026-09-06T04:00:00.000Z`, local hour 1 |
| `parseLocal(day: '2026-02-31')` | `2026-03-03T00:00:00.000Z` |
| `parseLocal(day: '2026-13-01')`, `'2026-01-32'`, `'2026-01-00'`, `'2026-00-10'` | nil |
| `parseLocal(day: '2026-04-31')` | `2026-04-30T23:00:00.000Z` (May 1 00:00 BST) |
| `make(50, 0, 1, 12)` / `make(99, 0, 1)` / `make(0, 0, 1)` (MakeFullYear) | `1950-01-01T12:00:00.000Z` / year 1999 / year 1900 |
| `make(100, 0, 1)` (no MakeFullYear past 99; London's LMT offset) | `0100-01-01T00:01:15.000Z` |
| `parseLocal(day: '0050-01-01')`; `addingYears(-1900, to: make(1950, 0, 1))` (`makeRaw`) | year 50 each |

### 5.2 Check-in model (`CheckinModelTests`, from `check-checkin.mjs`)

Fixtures (inline in the bench; port them as Swift builders):

- Trackers (`at://did:plc:test/app.ethogram.<substrate>/<rkey>`, all
  `visibility: 'public'` unless noted): `water` number counter glasses scale 0
  goal `{ reach, latest, 8, cadence daily }`; `stretch` number toggle goal
  `{ streak, daily }`; `mood` number rating 1..5, unlisted, prompt `How was
  today, overall?`; `run` number value km scale 1 prompt `How far did you
  run?`; `strength` dataset form (fields exercise text, weight number kg scale
  1); `garden` list note; `meditate` number toggle; `weight` number value kg
  scale 1; `reading` time clock categories Fiction, Non-fiction; `old` number
  toggle archived; `steps` number with `connection: { collection: 'app.bsky.feed.post' }`;
  `secret` a space tracker (`uri` in `at:space/did:plc:test/app.ethogram.space.personal/self/...`).
- Entries (day `back(n)` = n days before Sunday 18 Oct): water `[8,7,8,6,8,8,5]`
  for back(6..0) (5 today); stretch `1` for back(5..1); mood `[3,4,2,3,4,4]` for
  back(6..1); run 80 back(3), 61 back(1); strength rows back(6), back(3); garden
  notes back(5), back(3); meditate `1` for back(12..0); weight
  `[718,719,717,716,716,715,714]` back(6..0).
- Check-ins: `morning` times count 1 days 1..7 trackers [meditate, weight];
  `evening` times count 1 trackers [water, stretch, mood, run, strength,
  garden]; `mood-sample` random count 3 **paused**; `moodLive` = the same not
  paused; `weigh-in` count 2 week [weight]; `weekend-review` anytime [garden,
  reading].
- Devices: morning `{ times: ['07:00'] }`, evening `{ times: ['20:30'] }`,
  mood-sample `{ window: { from: '10:00', to: '20:00' } }`.
- `RECORDS` = morning finished 07:00-07:12 for back(0..23) answering both +
  evening finished for back(1..23) answering all six.

**Constants:** `SCHEDULE_KINDS == ['anytime','times','random','count']`;
`CATCH_UP_UNTIL == '12:00'`; default window 10:00..20:00; `SECONDS_PER_CARD * 6 == 120`.

**Rkeys** (the `occurrenceRkey` and `isValidCheckinId` rows are 01's
`RecordKeyTests`, the free functions of 2.1.5; the rest `CheckinModelTests`):

| Call | Expected |
|---|---|
| `occurrenceRkey('evening','2026-10-18',1)` | `'evening-2026-10-18-1'` |
| `occurrenceRkey('weekend-review','2026-10-17',12)` | `'weekend-review-2026-10-17-12'` |
| `occurrenceRkey('m','0100-01-01',1)` / `('m','2028-02-29',1)` | `'m-0100-01-01-1'` / `'m-2028-02-29-1'` |
| `parseOccurrenceRkey('a-2026-10-18-2026-10-18-1')` | `{ id: 'a-2026-10-18', date: '2026-10-18', n: 1 }` |
| `parseOccurrenceRkey('x-1-2026-01-01-9')` | `{ id: 'x-1', date: '2026-01-01', n: 9 }` |
| `parseOccurrenceRkey('abc--2026-10-18-3')` | `{ id: 'abc-', ... n: 3 }` |
| `parseOccurrenceRkey('3kp2abcdefghi-2026-10-18-99')` | `{ id: '3kp2abcdefghi', n: 99 }` |
| `occurrenceRkey('a'*31 + 'z', '2026-10-18', 99).count` | 46, and round-trips |
| `occurrenceRkey` with id `'a'*33`, `'Evening'`, `'-evening'`, `'my_id'`, `''`, nil; date `'2026-02-30'`, `'2026-1-5'`, `'0050-01-01'`, `'0099-12-31'`, `'0000-01-01'`; n 0, 100 | nil each (JS also n 1.5, `'1'`, which Swift's `Int?` can't express) |
| `parseOccurrenceRkey` of `'evening-2026-10-18-01'`, `'-0'`, `'-100'`, `'evening-2026-10-18'`, `'evening'`, `'Evening-2026-10-18-1'`, `'evening-2026-02-30-1'`, `'-2026-10-18-1'`, `'evening-2026-10-18-1x'`, `' evening-2026-10-18-1'`, `''` | nil each |
| 10 ids × 5 dates (incl. `2028-02-29`) × n ∈ {1,2,9,10,42,99} | build then parse round-trips; every rkey matches `^[A-Za-z0-9._:~-]{1,512}$` |
| `isValidCheckinId('a'*32)` / `('a'*33)` / `('A')` / `('a b')` | true / false / false / false |
| `parseOccurrenceRkey('a-0050-01-01-1')` | nil |
| `nextOccurrenceN([], 'review', TODAY)` | 1 |
| records review TODAY n1, n2 (unfinished), back(1) n5, other TODAY n7 → `nextOccurrenceN(recs,'review',TODAY)` / `back(1)` / `NOW` (a Date) | 3 / 6 / 3 |
| `nextOccurrenceN([review TODAY n99], 'review', TODAY)` | nil |

**Records:** `readOccurrence(occ('evening', TODAY, 1, answered: [water, water, 5, null], skipped: [run], entries: ['at://x/e/1']))`
→ `answered == [water]`, `skipped == [run]`, `entries == ['at://x/e/1']`,
`finished == true`, `rkey == 'evening-2026-10-18-1'`; a bare value reads the
same rkey; `{ rkey: 'mood-sample-2026-10-18-2', value: { answered: [] } }` →
checkin `mood-sample`; `{ uri: '.../weigh-in-2026-10-14-1', value: {} }` →
date `2026-10-14`; `finishedAt: 'garbage'` → `finished == false`; `answered:
'x'` → `[]`; nil, 42, `'x'`, `{}`, `{ value: null }`, `{ value: { checkin:
'evening' } }`, checkin `'Evening'`, n 0 → nil.

**Local days** (London unless noted):

| Call | Expected |
|---|---|
| `dayKey(NOW)`, `dayKey(MON_AM)` | `2026-10-18`, `2026-10-19` |
| `dayKey(D(2026,9,18,23,59))`, `dayKey(D(2026,9,19,0,0))` | `2026-10-18`, `2026-10-19` |
| `isDay('2028-02-29')`, `isDay('2026-02-29')`, `'2026-13-01'`, `'2026-1-01'`, `'2026-10-18T00:00'` | true, false, false, false, false |
| `isDay('0050-01-01')`, `'0099-12-31'`, `'0000-01-01'`, `'0100-01-01'` (MakeFullYear, 2.1.2) | false, false, false, true |
| `addDays('2026-12-31', 1)`, `addDays('2027-01-01', -1)` | `2027-01-01`, `2026-12-31` |
| `addDays('2026-03-01', -1)`, `addDays('2028-03-01', -1)` | `2026-02-28`, `2028-02-29` |
| `addDays(TODAY, 1.7)`, `addDays(TODAY, 365)`, `addDays(TODAY, -365)` | `2026-10-19`, `2027-10-18`, `2025-10-18` |
| `addDays('x', 1)`, `addDays(TODAY, .nan)`, `addDays(TODAY, .infinity)` | nil |
| `isoWeekday(TODAY)`, `(MONDAY)`, `('2026-10-14')` | 7, 1, 3 |
| `weekStart(TODAY)`, `('2027-01-03')`, `('2026-03-01')` | `2026-10-12`, `2026-12-28`, `2026-02-23` |
| `weekDays(TODAY)` | `2026-10-12` ... `2026-10-18` |
| `parseClock('07:00')`, `'7:00'`, `' 20:30 '`, `'00:00'`, `'23:59'`, `'24:00'` | 420, 420, 1230, 0, 1439, 1440 |
| `parseClock('24:01')`, `'12:60'`, `'7:5'`, `''` | nil |
| `hhmm(atClock(TODAY, 1500))`, its day | `'01:00'`, `MONDAY` |
| `parseDay('2026-03-29')`, `parseDay('2026-10-25')` | `2026-03-29T00:00:00.000Z`, `2026-10-24T23:00:00.000Z` |
| `atClock('2026-03-29', '01:30')`, `atClock('2026-10-25', '01:30')` | `2026-03-29T01:30:00.000Z`, `2026-10-25T00:30:00.000Z` |
| For each zone in New_York, London, Sydney, Santiago, Auckland, Kolkata and 400 days from 2026-01-01 | `addDays` steps one calendar day (UTC oracle); `isoWeekday` matches; `weekStart` is the Monday on or before; `dayKey(parseDay(k)) == k` and `dayKey(atClock(k,'23:59')) == k`; exactly 2 DST days (0 for Kolkata) |
| On each DST day `d` in those zones | a `count` slot spans 23 or 25 hours from `parseDay(d)` to `parseDay(d+1)`; `times` at 00:30/01:30/02:30/03:30/23:30 stay on `d`; five times stay in order; four random moments in a 00:00-06:00 window stay on `d` in order; an evening `times` slot at 11:59 the next day is `due`, `catchUp`, closes `12:00` the next day; a 21-day run through `d` has streak 21 |

**Schedules:** `normalizeSchedule(nil)` → `{ anytime, 1, day, [] }`; kind
`'hourly'` → anytime; count 0 → 1, 30 → 24, 2.5 → 1, `'3'` → 1; period
`'month'` → day; days `[7,1,1,9,0,'x',3.5]` → `[1,7]`. `runsOn` weekdays
`[1..5]`: Fri `2026-10-16` true, Sat/Sun false, Mon true; days `[9]` → every
day; count/anytime ignore days. `isPaused(moodSample, NOW)` true;
`isPaused(evening, NOW, '2026-10-25T00:00:00.000Z')` true; with a past pause,
`'garbage'` or no clock → false.

**Seeded random moments (exact):**

| Call | Expected |
|---|---|
| `seedFor('mood-sample','2026-10-18')` | 4041516563 |
| `seedFor('mood-sample','2026-10-19')` | 4024738944 |
| `seedFor('a','2026-10-18')` | 4206221242 |
| `seedFor('evening','2026-01-01')` | 543050783 |
| `seedFor('night','2026-10-18')` | 3991405377 |
| `seedFor('x','2026-10-18')` | 743890927 |
| `seedFor('é','2026-10-18')`, `seedFor('😀','2026-10-18')` | 2933967042, 432282814 (UTF-16 units) |
| `lcg(12345)` first five | 0.02040268573909998, 0.01654784823767841, 0.5431557944975793, 0.6349040560889989, 0.9100295137614012 |
| `lcg(7)` first three | 0.23878083983436227, 0.9134932646993548, 0.6124916663393378 |
| `lcg(0)` first three | 0.23606797284446657, 0.278566908556968, 0.8195337599609047 |
| `randomMinutes('mood-sample','2026-10-18',3,{from:'10:00',to:'20:00'})` | `[701, 868, 1115]` |
| `randomMinutes('mood-sample','2026-10-19',3,nil)` | `[667, 945, 1037]` |
| `randomMinutes('night','2026-10-18',3,{from:'20:00',to:'02:00'})` | `[1237, 1400, 1509]` |
| `randomMinutes('mood-sample','2026-10-18',3,{start:'22:00',end:'02:00'})` | `[1360, 1427, 1526]` |
| `randomMinutes('tight','2026-10-18',24,{start:'10:00',end:'10:10'})` | `[600,600,600,601,601,602,602,603,603,604,604,604,605,605,605,606,606,607,607,608,608,609,609,609]` |
| `randomMinutes('x','2026-10-18',0,nil)` | `[769]` (count clamped to 1) |
| `randomMinutes('energy','2026-10-18',3,{from:'10:00',to:'20:00'})` | `[699, 825, 1154]` |
| `randomMinutes('mood-sample','2026-10-18',1,nil)` | `[905]` |
| `randomMinutes('mood-sample','2026-10-18',5,{from:'08:30',to:'21:45'})` | `[591, 723, 919, 1108, 1198]` |
| `randomMinutes('a','2026-10-18',3,{from:'10:00',to:'24:00'})` | `[636, 1021, 1246]` |
| `randomMinutes('a','2026-10-18',3,{from:'24:00',to:'10:00'})` | `[625, 901, 1061]` (start 1440 → default window) |
| `occurrencesFor(moodLive, {window: 10-20}, TODAY)` | n 1..3 at `2026-10-18T10:41Z`, `13:28Z`, `17:35Z` (11:41, 14:28, 18:35 BST); rkeys `mood-sample-2026-10-18-<n>` |
| same with window 22:00-02:00 | `2026-10-18T21:40Z`, `22:47Z`, `2026-10-19T00:26Z`, all `date == TODAY` |
| `occurrencesFor(moodLive /* id 'mood-sample' */, {window: {start:'00:00', end:'06:00'}}, '2026-03-29')` | draws `[14, 183, 310]` → `00:14Z`, `02:03Z`, `04:10Z` (00:14 GMT, 03:03 BST, 05:10 BST: no draw of this seed lands in the 01:00-02:00 gap) |
| same schedule with id `'mood'` | draws `[101, 163, 272]` → `01:41Z`, `01:43Z`, `03:32Z`: the 101-minute draw (01:41, inside the gap) moves forward to 02:41 BST and lands two minutes before the 02:43 draw; n stays 1, 2, 3 in instant order |
| `occurrencesFor(moodLive, nil \| {window:{start:'nope'}} \| {from:'09:00',to:'09:00'}, TODAY)` | the same three moments as the default |
| thirty consecutive days from `2026-10-01` | thirty distinct draws |
| `occurrencesFor({...moodLive, schedule: {random, 3, days: [1]}}, devR, TODAY)` | `[]` |

**Planned slots:** morning at 07:00 n1 rkey `morning-2026-10-18-1` period day
periodStart TODAY; `{times, count 2}` with times `['20:30','07:00','07:00']`
→ 07:00 then 20:30; morning with two device times → one slot; `{times, count
3}` with one time → `[at, nil, nil]`; evening with `nil`/`{}` device → `at ==
nil`; times `['7:5','25:00','abc',null,730,'24:00']` → `at == nil`; `'7:05'`
→ 07:05; weekdays-only check-in: Saturday `[]`, Monday 1 slot. weigh-in on
TODAY → two slots with `date/n/rkey/at == nil`, `period 'week'`,
`periodStart '2026-10-12'`; on `'2026-10-12'` and MONDAY the periodStart is
that day. Daily count 3 → three open slots n 1..3. anytime → `[]`; unknown
kind → `[]`; invalid check-in or day → `[]`.

**States (times and catch-up):**

| Setup | Expected |
|---|---|
| morning, RECORDS, TODAY, NOW | `done`, `occurrence.finishedAt == iso(TODAY,'07:12')` |
| evening, RECORDS, TODAY, NOW | `upcoming`, opensAt `2026-10-18T19:30:00.000Z` (20:30), closesAt `2026-10-19T11:00:00.000Z` (Mon 12:00), `catchUp == false`, n 1, rkey `evening-2026-10-18-1` |
| same at 20:30 / 23:59 | `due` |
| same at MON_AM | `due`, `catchUp`, `date == TODAY` |
| same at Mon 11:59 / 12:00 | `due` / `missed` |
| same, day TODAY, now Sat 17 Oct 10:00 | `upcoming` |
| + evening TODAY n1 started 20:31 unfinished → at 21:00 / MON_AM / Mon 12:00 | `in-progress` / `in-progress` with catchUp / `missed` |
| + started 20:20 unfinished, at NOW | `in-progress` |
| + finished 21:14, at Wed 21 Oct 09:00 | `done` |
| morning without today's record, at Mon 06:59 | `due`, catchUp, closesAt Mon 07:00 |
| same at Mon 07:00 | `missed` |
| morning, day MONDAY, at 06:00 / MON_AM | `upcoming` / `due` |
| weekdays times 07:00, day Fri 16, at Sat 17 11:59 | catchUp true (Saturday has no slot: noon) |
| `{lunch, times, 2}`, times 12:00, 18:00, no records, at 13:00 | `[due, upcoming]` |
| same at 18:30 | `[missed (closes 18:00), due]` |
| + lunch n1 started 17:55 unfinished, at 18:30 | `[in-progress (closes 18:55), due]` |
| `{twice-daily, times 2}` 07:00/20:30, n1 started 07:05 unfinished, at 21:00 | `[missed closes 20:30, due]`; at 12:00 slot 1 `in-progress`; `nextOccurrence(...).n == 2`, `startTarget(...).n == 2` at 21:00 |
| n2 started 20:35 unfinished, at Mon 06:30 | slot 2 `in-progress` with catchUp |
| lunch with one device time 12:00, at 09:00 | `[upcoming, open]` |
| lunch + a record n3 finished, at 19:00 | 3 items, the third `extra`, `done` |
| weekdays check-in with a record on Sunday | that item `extra` |
| evening at 20:31 with `pausedUntil: '2026-10-25T00:00:00.000Z'` | `paused`; with a past pausedUntil `due` |
| `{...evening, paused: true}` with a finished record | `done`; at MON_AM without a record `paused` and no catchUp |
| `now` nil or invalid; check-in nil | `[]` |
| junk records (`[null, 42, {}, {value:{checkin:'evening'}}]` or a non-array) | ignored (`upcoming`) |

**States (random, count, anytime)** with `d1, d2, d3` the three moments of
`occurrencesFor(moodLive, devR, TODAY)` and `plus(d, m)` = `d + m minutes`:
before d1 all `upcoming`; at d1+1 `[waiting, upcoming, upcoming]`; at d2+1
`[missed, waiting, ...]`; at 23:59 the third `waiting`; at Mon 00:00 the third
`missed` and no catchUp; n1 finished between d1 and d2 → at d2+1 `[done,
waiting]`; n2 started d2+2 unfinished → at d3+5 slot 2 `in-progress`; the
paused fixture → all `paused`. weigh-in with Wed 14 finished: at NOW `[done
(date 2026-10-14, rkey weigh-in-2026-10-14-1), open (date nil, closes Mon 19
00:00)]`, opensAt for both `2026-10-11T23:00:00.000Z`, closesAt
`2026-10-18T23:00:00.000Z`; at Mon 00:00 the second `missed`; day MONDAY at
MON_AM both `open`; day `2026-10-26` both `upcoming`; a Thu 15 unfinished →
first `in-progress`; three finished in the week → 3 items, the third `extra`;
last Sunday's (11 Oct) → both `open`. Daily count 3 with n1 finished and n3
unfinished, at 15:00 → `[done, in-progress (n 3), open (n 4, rkey
water-check-2026-10-18-4)]`. anytime: no records → `[]`; today n1 finished, n2
unfinished, yesterday n1 → 2 items, both `extra`, `[done, in-progress]`; an
unfinished one at MON_AM → `missed`.

**Catch-up:** `catchUpFor(evening, devE, RECORDS, MON_AM)` → reason
`unfinished`, date TODAY, until Mon 12:00, occurrence rkey
`evening-2026-10-18-1` state `due`; at Mon 12:00 nil; at NOW nil; a started
one → occurrence `in-progress`. Finished 20:31-21:14 answering five: no Later →
nil; `later: [garden]` → reason `later`, later `[garden]`, date TODAY,
occurrence `done`, until Mon 12:00; its `queueFor(..., later, MON_AM)` →
`[garden (later: true)]`; at Mon 12:00 nil. Random, weekly count, anytime → nil;
paused → nil; nil `now` or check-in → nil.

**Hero:** `nextOccurrence(evening, devE, RECORDS, NOW)` → `upcoming`, rank 4,
at 20:30, date TODAY; morning → `upcoming` on MONDAY at 07:00; at 20:31 →
`due`; anytime → nil; paused → nil; paused with one in progress → `in-progress`;
weigh-in → `open` rank 5; weigh-in met this week (13, 15 Oct) → `upcoming` with
periodStart MONDAY and opensAt Mon 00:00; weekdays 09:00 at Fri 10:00 → date
Fri 16; done Friday → date MONDAY; `{times, days [3]}` → `2026-10-21`.
`rankCheckins(CHECKINS, DEVICES, RECORDS, NOW)` ids →
`[evening, morning, weigh-in, mood-sample, weekend-review]`; at MON_AM morning
first, evening second with `next.catchUp`; at Mon 06:00 evening first; with a
morning MONDAY n1 started 07:05 unfinished, at Mon 20:31 morning first;
`[weighIn, evening]` at NOW → evening first; the singleton
`{ value: { checkins, pausedUntil: '2026-10-25...' } }` → every rank 6, next nil
and `soonestCheckin` nil; `{ checkins }` (bare value) works; devices as a
function works; junk check-ins dropped (`[null, {id:'Bad Id'}, 7, evening]` → 1
row); no check-ins → `[]`; no devices → 5 rows.

**Start:** `startTarget(evening, devE, RECORDS, NOW)` →
`{ date: TODAY, n: 1, rkey: 'evening-2026-10-18-1', record: nil, resume: false }`;
a started one at 21:00 → `resume: true`; morning done → nil; at MON_AM → date
TODAY; anytime → `{ TODAY, 1, 'weekend-review-2026-10-18-1', nil, false }`;
with n1, n2 today → n 3; weigh-in with Wed 14 → rkey `weigh-in-2026-10-18-1`;
weigh-in with TODAY n1 → n 2; paused → nil; random at 09:00 → n 1.

**Slot progress:** random 1 of 3 with one waiting (`period day`, periodStart
TODAY, total 3, done 1, waiting 1, upcoming 1, met false); weekly 1 of 2 (`week`,
`2026-10-12`, open 1); + TODAY → met; on MONDAY done 0; three in a week of two
→ total 2, done 3, met; anytime with one today → total 0, done 1, met false;
paused random → paused 3; evening upcoming 1 at NOW, due 1 at 20:31.

**Queue** (`queueFor(evening, occ, TRACKERS, ENTRIES, later, day)`):

| Case | Expected URIs / numbers |
|---|---|
| no occurrence, TODAY | `[water, stretch, mood, run, strength, garden]`; progress `toGo 6, done 0, total 6, position 1, seconds 120` |
| water/stretch answered | `[mood, run, strength, garden]`; position 3, total 6, done 2, answered 2, toGo 4 |
| + run skipped | `[mood, strength, garden]`; skipped 1, done 3, total 6 |
| two answered, later `[mood]` | `[run, strength, garden, mood]`, last `later: true`; progress later 1 |
| later `{garden, mood}` (ordered) | `[run, strength, garden, mood]` |
| later `[water, GONE, nil, mood, mood]` | `[run, strength, garden, mood]` |
| stretch logged today (1) outside | not asked; progress logged 1, done 1, total 6, toGo 5 |
| stretch logged today with 0 | not asked |
| garden (a list) logged today | still asked |
| last night's (water answered), stretch logged MONDAY, day MON_AM | stretch asked; stretch logged TODAY → not asked |
| morning's finished record | `[]`; progress toGo 0, done 2, total 2, position 2, seconds 0 |
| morning, no occurrence, MON_AM | toGo 2, seconds 40 |
| check-in trackers `[water, old, steps, secret, GONE, water, null, 42, mood]` | `[water, mood]`, total 2 |
| trackers as a dictionary; a bare occurrence value; no entries/no later; no day | as the array case; with no day nothing counts as logged |
| nil check-in or nil trackers; trackers `'nope'` | `[]` |
| `progressFor(nil, nil, nil, nil, nil, nil)` | all zeros |
| answered includes GONE and meditate (not in the check-in) | answered 1 |

`asksAgainAfterLogging`: water true; stretch, mood, run, garden false.

### 5.3 Check-in streak (`CheckinStreakTests`)

Same fixtures; `without(...offs)` drops evening records at those `back(n)`.

| Case | Expected `{length, longest, rested, ...}` |
|---|---|
| `streak(evening, RECORDS, TODAY)` | length 23, unit day, longest 23, thisPeriodMet false, rested 0 |
| + tonight finished 21:14 | 24, thisPeriodMet, longest 24 |
| morning at TODAY / MON_AM | 24 / 24 |
| evening + tonight at MON_AM | 24 |
| evening at NOW (a Date) | 23 |
| `without(5)` | 22, rested 1 |
| `without(5, 4)` | 3, longest 18 |
| `without(5, 9)` | 21, rested 2 |
| `without(6, 7)` | 21 (Sunday and Monday are different weeks) |
| `without(1)` | 22, rested 1 |
| `without(1, 2)` | 0 |
| RECORDS at MON_AM | 23, rested 0 |
| RECORDS at Mon 12:30 | 23, rested 1 |
| RECORDS, today `MONDAY` (a day key) | rested 1; with `opts.now = MON_AM` rested 0 |
| morning without today's, at Mon 07:10, `device: devM` | rested 1 |
| evening TODAY started 08:50 finished Mon 09:00, at Mon 10:00 | 24 |
| weekdays check-in kept Mon-Fri for 3 weeks from 28 Sep, TODAY | 15, rested 0 |
| same records, `times` every day | 5, rested 1, longest 5 |
| lunch times count 2: TODAY n1, n2, back(1) n1 | 2 |
| lunch only back(1) n2 | 1 |
| back(2) unfinished | 22 |
| count 2/day: back(1) n1, back(2) n1+n2, back(3) n1+n2 | 2, rested 1, unit day |
| random: back(1) n3, back(2) n1, back(3) n2 | 3 |
| paused, only records up to back(6) | 18; account `pausedUntil 2026-10-25` → 18; unpaused → 0, longest 18 |
| 10-day run back(30..39) then back(1..4) | 4, longest 10 |
| no records | `{0, day, 0, false, 0}` |
| junk + another check-in + bad timestamps | 0 |
| a future record + back(1) | 1 |
| nil check-in, today `'x'`, records `'x'` | 0 |
| kept 20 days to Thu 8 Oct, sun 09:00, `{paused: true}` | 20; with `pauses: [{start: 9 Oct 09:00}]` 20; with `pauses: [holiday 9 Oct 09:00 → 18 Oct 08:00]` 20 and rested 0 |
| same, account `pausedUntil: holiday.end, pauses: [holiday]` / only `pausedUntil` / still paused to 25 Oct recorded | 20 / 20 / 20 |
| holiday + a day kept 12 Oct | 21 |
| no pause | 0 |
| garbage, backwards and null stretches | 0 |
| holiday, at Wed 21 13:00 | 0 |
| holiday + TODAY + MONDAY kept, at Tue 20 09:00 | 22 |
| kept to Mon 5 Oct then the holiday | 0 (resumed or still paused) |
| weekly weigh-in 29 Sep, 2 Oct, 6 Oct, 8 Oct; `pauses: [12 Oct 08:00 → 18 Oct 20:00]`, today `2026-10-21` | 2; unpaused 0 |
| slot states: holiday pause, day 12 Oct at sun 09:00 | `paused` (own or account stretches); day 7 Oct `missed`; TODAY at 21:00 `due`; slotProgress paused 1 |
| night random `{20:00..02:00}`, at Mon 01:50: TODAY slots | third `waiting` on MONDAY's clock; `nextOccurrence` → `waiting`, date TODAY, n 3; `startTarget` → `{TODAY, 3, 'night-2026-10-18-3', nil, false}`; started 01:20 → `in-progress`, Start resumes; at Mon 02:00 → `upcoming` MONDAY n 1 |
| moodLive at Mon 01:50 | date MONDAY |
| night kept back(1..8) n2, at Mon 01:50 with `device: devN` | 8, rested 0; at 02:30 rested 1; without the device rested 1 |
| weekly weigh-in 29 Sep, 2 Oct, 5 Oct, 9 Oct, 14 Oct | 2 weeks, thisPeriodMet false; + TODAY → 3 met longest 3; at MON_AM 3; on `2026-10-27` 0; 29 Sep, 5, 9, 14, TODAY → 2; 11 + 12 Oct → 0; 10, 11, 12, TODAY → 2; two on 13 Oct → 1 |
| anytime review back(9,8,7,6,4,3,1) | 1, longest 4, rested 0; + TODAY → 2; back(1), back(2) twice → 2; unfinished back(1) → 0 |

Purity: every function, run with a `Date()` trap and frozen inputs, returns
the same output twice (Swift: no `Date()` calls; tests can inject a clock that
fails).

`withoutDeviceFields(merged)` drops `times`, `window`, `remind`, `reminders`,
`later` (on a check-in and on a schedule); the JSON then contains no `20:30`;
nil or an array → `{}`.

### 5.4 Check-in flow (`CheckinFlowTests`, from `check-checkin-flow.mjs`)

Inline trackers (the fixture's, `scripts/preview/fixture.mjs`): `Run`
(presets `{ label: '5 km', value: 50, op: 'set' }`, `{ label: '10 km', value:
100, op: 'set' }`: the labels are stored, an unlabelled preset would read
`5.0 km` through `fmtReal(…, 1)`; goal reach sum 200 period week scope current
cadence weekly; scale 1 km);
`Water` (counter, glasses, goal reach latest 8 cadence daily); `Mood` (rating
1..5 labels Awful, Low, Okay, Good, Great; unlisted); `Weight` (value kg scale
1, no goal); `Stretch` (toggle, streak daily); `Strength` (dataset fields
exercise text required, sets, reps number, weight number kg scale 1; goal
streak cadence weekly timesPerPeriod 3).

| Call | Expected |
|---|---|
| `cardKindFor` water / stretch / mood / run / weight / strength / garden / reading / reno | count / yesno / rating / amount / amount / workout / note / time / project |
| list choice with vocabulary `[' Soup ','Salad','Soup','']` | `choice`; `vocabularyOf` → `['Soup','Salad']` |
| list choice without vocabulary; game | `note`; `game` |
| `ratingOptions(mood)` labels | Awful, Low, Okay, Good, Great; no rating → values 1..5 |
| `ratingOptions({min:0,max:20})` values | 0..9 (ten at most); `{min:3,max:2}` → 3..7 |
| `stepFor` scale 1 / 0 / 3 / 9 / none | 0.1 / 1 / 0.001 / 0.000001 / 1 |
| `questionFor(run)`, `(mood)` | the prompts |
| no prompt: rating `Sleep` / value unit hours / toggle / project `Kitchen reno` | `How was sleep today?` / `How many hours today?` / `Sleep today?` / `Any progress on kitchen reno?` |
| rating day `yesterday`; list note day `Thursday` | `How was sleep yesterday?`; `Anything for sleep on Thursday?` |
| garden prompt `Anything from the garden today?` day yesterday | `Anything from the garden yesterday?` |
| prompt `Today, how did it go?` day Thursday | `On Thursday, how did it go?` |
| prompt `Did you run today? TODAY!` day Thursday | `Did you run on Thursday? On Thursday!` |
| `noLabelFor` run / strength / garden / mood / stretch / water / reading | `No run today` / `No training today` / `Nothing today` / nil / nil / nil / `No reading today` |
| `noLabelFor(run, amount, day: yesterday)`; garden Thursday | `No run yesterday`; `Nothing on Thursday` |
| `answerReading(run, amount, {status: skipped, date: '2026-10-17', today: TODAY}).value` | `No run yesterday` |
| `hintFor` rating phone/desktop; yesno desktop; choice desktop; yesno phone; amount | `Tap an answer to log it and move on.` / `Pick one to log it and move on.` / `Pick one to log it.` / `Pick one to log it.` / `Tap to log it.` / nil |
| `hintFor('note', dayLabel: 'Sunday')` | `It’s logged for Sunday.` |
| `keysLine({rating: 5})` | `Keys: 1 to 5 answers, ← goes back, N adds a note, L saves it for later, Esc leaves. You can turn keys off in Settings.` |
| `keysLine({note: false})` | `Keys: ← goes back, L saves it for later, Esc leaves. You can turn keys off in Settings.` |
| `keysLine({reviewing: true})` | `Keys: ← goes back, N adds a note, L goes to the next, Esc leaves. You can turn keys off in Settings.` |
| `footHintFor(amount, run)`; workout rows 2 / 1 | `Drag the number, or tap it to type`; `Each lift is saved as its own row` / nil |
| run entries 75 on 9 Oct, 80 on 15 Oct, 61 on 17 Oct: `cardMeta(run, amount, e, TODAY)` | `This week: 14.1 of 20 km` |
| `cardMeta(water, count, [], TODAY)` | `Goal 8 a day` |
| stretch kept 13-17 Oct: `cardMeta(stretch, yesno, e, TODAY)` | `5-day streak` |
| strength rows 12 Oct, 15 Oct ×2: `cardMeta(strength, workout, e, TODAY)` | `2 of 3 this week` |
| `amountPicks(run, runE, TODAY)` | `[{5, '5 km'}, {5.9, '5.9 km', sub 'reaches 20'}, {10, '10 km'}]` (same with 59 logged today) |
| `amountStart(run, runE, TODAY)` | 5.9 (also with 59 logged today: the answer) |
| weight 715 on 17 Oct, 714 on 18 Oct: `amountStart(weight, e, '2026-10-19')` | 71.4 |
| fresh Swim (value km scale 1, nothing) | 0; with presets 2 km (20), 1 km (10) → 1; + 15 on 12 Oct → 1.5 |
| `countPicks(water)` | `[{6,'6'}, {8,'8', sub 'your goal'}, {10,'10'}]`; target 20 → 15, 20, 25 |
| `rowDetail(fields, squat row)` / skipKey exercise | `Squat · 5 × 5 · 80 kg` / `5 × 5 · 80 kg` |
| `sessionRows(strength, rows)` | `[('Squat',''), ('Squat','5 × 5 · 80 kg'), ('Bench','5 × 5 · 55 kg')]`, ids = rkeys |
| `sameAsTitle('2026-10-15', TODAY)` / 17 Oct / `'2026-10-01'` en-GB | `Same as Thursday?` / `Same as yesterday?` / `Same as 1 October?` |
| `sameRows(rows, rows with other rkeys)`; fewer rows; `([], [])` | true; false; false |
| mood values 3,4,2,3,4,4 for 12-17 Oct: `weekSeries(mood, e, TODAY)` | labels `M,T,W,T,F,S,Today`, long `Monday … Saturday, Today`, values `[3,4,2,3,4,4,nil]`, todayIndex 6, todayEmpty, beforeWord `Yesterday`; `ratingWeekNote` → `Average 3.3. Yesterday: Good.` |
| same with `today: '2026-10-19'` | last label `S`, long `Sunday`, beforeWord `Saturday`; note `Average 3.3. Saturday: Good.` |
| midweek `'2026-10-14'` | labels `M,T,Today` |
| reading sessions per day → `weekSeries(reading).values` (fixture) | minutes, e.g. `[40, nil, 55, 30, nil, 80, 66]` |
| `noteTitle('2026-10-17', TODAY)` / 15 Oct / 1 Sep | `Your note yesterday` / `Your note on Thursday` / `Your last note` |
| `dayWord(TODAY,TODAY)`, 17 Oct, 15 Oct, 12 Oct (en-GB), 11 Oct en-GB / en-US, 20 Oct en-GB, `'x'` | today, yesterday, Thursday, Monday, `11 October` / `October 11`, `20 October`, `''` |
| `longDate(TODAY, 'en-GB')` | `Sunday 18 October` |
| `queueTitle(TODAY, TODAY, NOW)` / at 07:00 / `('2026-10-17', TODAY, MON_AM)` | Tonight / This morning / Last night |
| `runOfDays` 13-17 kept, TODAY / TODAY+17 kept, 16 = 0 | 5 / 2 |
| `answerReading(water, count, entries [8 today])` | `{ '8 of 8', '8 of 8', 'goal reached' }` |
| `answerReading(run, amount, entries [59 today], allEntries runE+59)` | `{ '5.9 km', '5.9 km', '20.0 of 20 this week' }` |
| rating 4 / yesno 0 | `{Good, Good, nil}` / `{not today, Not today, nil}` |
| note `Staked tomatoes along the south fence before the rain` | `{ noted, 'Staked tomatoes along the s…' }` |
| time entries 1500 (Fiction), 3960 | `{ '1h 31m', '1h 31m' }` (the last entry has no category) |
| time no entries, running false / true | `Clock stopped` / `Clock running` |
| rating skipped | `{ 'not today', 'Not today' }` |
| `sessionTimesFor(TODAY, 1800, now: D(2026,9,18,21,30))` | 21:00 to 21:30 local (`2026-10-18T20:00:00.000Z` to `20:30Z`) |
| `sessionTimesFor(TODAY, 1800, now: MON_AM, startedAt: D(2026,9,18,20,31))` | starts Sun 20:01 |
| startedAt this morning | Sunday 20:30 to 21:00 |
| 23 h, now MON_AM | starts Sunday 00:00 |
| 0 seconds | nil |
| `gameSessionOn([a 17 Oct, b TODAY, c TODAY], TODAY)` | `c`; `[]` → nil |
| `clockSessionFor({date: TODAY, startedAt: 'nope', entries: []}, [mine])` | nil |
| `clockOnCard` started Sun 20:40 for TODAY; Mon 06:48 for TODAY; Sun 23:50 for TODAY; Sun clock for MONDAY; Mon clock for MONDAY; other tracker; nil / bad start / nil date | true, false, true, false, true, false, false |
| `summaryLine({answered: 5, later: 1})` | `Five answered, one for later. Tap any to change it.` |
| `({answered: 2, open: 4})`; `({4, skipped 1, later 1})`; `({})`; desktop | `Two answered, four still to ask. Tap any to change it.`; `Four answered, one said no to, one for later. Tap any to change it.`; `Nothing answered yet.`; `… Choose any to change it.` |
| `challengePeriodWords('2026-10-01T12:00:00.000Z','2026-10-31T12:00:00.000Z','en-GB')`; across months; nil | `in October`; `so far`; `so far` |
| `raceRank([{1},{2, you},{3}])`; only you; `[]`; you absent; tie `[{1},{1, you}]` | 2; nil; nil; nil; 1 |
| `raceTitle('Autumn kilometres', 2)`, `(…, nil)`, `('', 11)` | `Now 2nd in Autumn kilometres`, `Autumn kilometres`, `Now 11th in A challenge` |
| `numberWord(10)`, `(12)` | `ten`, `12` |
| `laterWords` times / anytime / weekly count / random | `Later, open till noon` / `Later, open today` / `Later, open this week` / `Later, open today` |
| `privacySentence([Water, Stretch, Mood, Run, Strength])` | `{ public, 'Mood is off your profile. The rest is public.' }` |
| `[water, stretch]`; `[mood]`; `[mood, weight unlisted, run]`; `[]`; four off + one public | `Your answers are public.`; `{ off-profile, 'Mood is off your profile.' }`; `Mood and Weight are off your profile. The rest is public.`; nil; `Four of these are off your profile. The rest is public.` |
| `streakWords(evening, {24, day})` | `{ '24 days', 'Days you checked in. One rest day a week is fine.' }` |
| weekly count 2, `{6, week}`; anytime `{1, day}`; `{0}`; count 3/day `{2}`; count 3/week `{1, week}` | `{ '6 weeks', 'Weeks you checked in twice.' }`; `{ '1 day', 'Days you checked in.' }`; nil; `{ '2 days', 'Days you checked in 3 times. One rest day a week is fine.' }`; `{ '1 week', 'Weeks you checked in 3 times.' }` |
| `weeklySumGoal(run)`, `dailyTarget(run)`, `dailyTarget(water)` | `{target: 20}`, nil, 8 |
| `weekSum(run, runE, TODAY)`, excluding 17 Oct | 14.1, 8 |
| `rowChanges(rows, same fields)` | keep 2, edit 0, add 0, remove 0 |
| second row weight 600 | keep `[row1]`, edit `[row2]` |
| only the first row | remove `[row2]` |
| rows + one more | add 1 |

**Phase 8 (web P8.1, P8.3, P8.5, P8.6), from `check-checkin-flow.mjs` at
ddecb23.** Each block pins 07's viewer `(system, did)`; "owner" is the
tracker's DID. `mRun` = the fixture's Run measured: `dimension: 'distance'`,
`unit: 'm'`, `scale: 3`, its presets' and goal's values × 100000 and the
preset labels dropped (`mRunE`: its entries × 100000, so 5.9 km is
5900000). `mOpen` = `mRun` with no presets, no goal and `prompt: ''`;
`openE` = 5230000 on 16 Oct. `dRun` = the `evening:done` fixture's Run
measured the same way.

| Call | Expected |
|---|---|
| `question(mRun with prompt '')` metric / imperial; owner with `unitOverride 'mi'` on metric; someone else with that pin on metric | `How many km today?` / `How many mi today?`; `How many mi today?`; `How many km today?` |
| `question(mRun)` with its own prompt | `How far did you run?` (an own prompt is never rewritten) |
| `step(mRun)` metric / imperial | 0.1 / 0.1 |
| `amountPicks(mRun, mRunE, TODAY)` metric | `[{5, '5 km', stored 5000000}, {5.9, '5.9 km', sub 'reaches 20', stored 5900000}, {10, '10 km', stored 10000000}]` |
| the same, imperial | `[{3.11, '3.11 mi', stored 5000000}, {3.67, '3.67 mi', sub 'reaches 12.43', stored 5900000}, {6.21, '6.21 mi', stored 10000000}]` |
| `amountPicks(run, …)` (free text) on imperial | as on metric, no `stored` key |
| `amountStart(mRun, mRunE, TODAY)` metric / imperial; `amountStart(mOpen, openE, TODAY)` metric | 5.9 / 3.67; 5.23 (km's two places, not 5.2) |
| `amountSeed(mRun, mRunE, TODAY)` metric / imperial; `(mOpen, openE)` imperial; free-text `run` | `{5.9, 5900000}` / `{3.67, 5900000}`; `{3.25, 5230000}`; nil |
| `amountSeed(dRun, …)` (today answered) / `amountPicks(dRun, …)[1]` metric | `{5.9, 5900000}` / `{5.9, '5.9 km', sub 'reaches 20', stored 5900000}` |
| `cardMeta(mRun, amount, mRunE, TODAY)` metric / imperial; `mOpen`; `mOpen` + goal reach latest 5000000 | `This week: 14.10 of 20 km` / `This week: 8.76 of 12.43 mi`; nil; `Goal 5 km` |
| `answerReading(dRun, amount, today's answer)` metric `[value, extra]`; imperial `[strip, extra]` | `['5.90 km', '20.00 of 20 this week']`; `['3.67 mi', '12.43 of 12.43 this week']` |
| `mStrength` (weight `mass`, `g`, scale 1; rows × 1000): `rowDetail(fields, squat, tracker: mStrength)` metric / imperial; the free-text Strength | `Squat · 5 × 5 · 80.0 kg` / `Squat · 5 × 5 · 176.4 lb`; `Squat · 5 × 5 · 80 kg` |
| `sessionRows(mStrength, rows)` details, metric | `['5 × 5 · 80.0 kg', '5 × 5 · 55.0 kg']` |
| `importedRowsOn(rowsToday, TODAY)` rkeys: `3imp9` (auto, 18:00Z), `3hand` (hand log), `3imp1` (auto, 07:00Z), `3arch` (auto, backfill), `3yday` (auto, 17 Oct) | `['3imp1', '3imp9']` |
| the same, `exclude ['3imp1']`; exclude both; nil entries | `['3imp9']`; `[]`; `[]` |

Workouts (09): `wRun`, `wSwim`, `wRide` = a dataset with `entryMode
'workout'`, that `sport` and `workoutColumns(sport)` (09); `tenK` =
distance 10200000, moving 3130 on 15 Oct (`3w1`); `fiveK` = 5000000, 1500
(`3w2`).

| Call | Expected |
|---|---|
| `question(wRun)`; day yesterday; `wSwim` Thursday; own prompt `Out on the roads today?`, day yesterday | `Did you run today?`; `Did you run yesterday?`; `Did you swim on Thursday?`; `Out on the roads yesterday?` |
| `sport 'row'`; `'skate'` (unknown); no sport | `Did you row today?`; `Did you work out today?`; `Did you work out today?` |
| `noLabel(wRun)`; `wSwim` Thursday; `wRide` yesterday; `answerReading(wRun, workout, skipped 17 Oct).value` | `No run today`; `No swim on Thursday`; `No ride yesterday`; `No run yesterday` |
| `footHint(workout, wRun, rows 2)`; `wSwim` rows 3; `wRun` rows 1 | `Each run is saved on its own`; `Each swim is saved on its own`; nil |
| `isLiftForm(strength)`, `(wRun)`, `wRun` plus a `sets` column | true, false, false |
| `noLabel(strength)`, `footHint(workout, strength, rows 2)` | `No training today`, `Each lift is saved as its own row` |
| the metrics variant's Ride (a plain form): `noLabel`, `footHint` rows 2, `question` (prompt `''`) | `No ride today`, `Each row is saved on its own`, `Ride today?` |
| `sessionRows(wRun, [tenK, fiveK])` metric `(id, name, detail)` | `('3w1', 'Run', '10.2 km · 52:10 · 5:07 /km')`, `('3w2', 'Run 2', '5 km · 25:00 · 5:00 /km')` |
| `sessionRows(wSwim, [1500000, 1680])` detail; imperial `sessionRows(wRun, [tenK])` detail | `1,500 m · 28:00 · 1:52 /100 m`; `6.34 mi · 52:10 · 8:14 /mi` |
| `answerReading(wRun, workout, [tenK]).value`; `[tenK, fiveK]`; previous `{15 Oct, [tenK]}` | `10.2 km · 52:10 · 5:07 /km`; `{ '2 runs', '2 runs', nil }`; `Same as Thursday` |
| `answerReading(wRide, workout, [24300000, 3600])` | `24.3 km · 1:00:00 · 24.3 km/h` |
| goal = 09 `weeklyDistanceGoal('run', 'metric')`; week = 10200000 (12 Oct), 7100000 (14 Oct), 5000000 (TODAY), 9000000 (11 Oct): `cardMeta(goal, workout, week, TODAY)` metric / imperial | `This week: 17.3 of 20 km` (the card's own day and last week left out) / `This week: 10.75 of 12.43 mi` |
| the same without a goal; with Distance `private`; a swim (`weeklyDistanceGoal('swim', 'metric')`, 3500000 on 13 Oct); Strength | nil; nil; `This week: 3,500 of 5,000 m`; `2 of 3 this week` |

`privacySentence` (P8.3). `ride` = a public dataset with Distance (no
visibility), Heart rate `private` and Calories `unlisted`. NE = 01
`SpaceCopy.notEncrypted`, appended once, last, to every sentence that names
a private column.

| Call | Expected |
|---|---|
| `[ride]` | `{public, 'Ride’s Calories is off your profile, and Ride’s Heart rate is kept in your private space. The rest is public. ' + NE}` |
| `[mood, water, ride]` | `{public, 'Mood and Ride’s Calories are off your profile, and Ride’s Heart rate is kept in your private space. The rest is public. ' + NE}` |
| `[water, ride without Calories]` | `'Ride’s Heart rate is kept in your private space. The rest is public. ' + NE` |
| `[mood, ride unlisted]` | `{off-profile, 'Your answers are off your profile, and Ride’s Heart rate is kept in your private space. ' + NE}` |
| `[ride unlisted]` | `'Ride is off your profile, and Ride’s Heart rate is kept in your private space. ' + NE` |
| `[water, ride with only Distance marked public]` | `Your answers are public.` |
| `[water, ride with four private columns A to D]` | `'Four columns are kept in your private space. The rest is public. ' + NE` |
| `[water, ride without Heart rate]` | `Ride’s Calories is off your profile. The rest is public.` (no NE) |
| the fixture's evening (no column visibility) | `{public, 'Mood is off your profile. The rest is public.'}` (unchanged) |

`resolveOccurrence` (fixture-backed in the bench; Swift tests build the
equivalent state): tonight's evening not started → `.start(TODAY, 1)`; the
morning done 07:12 → `.summary('morning-2026-10-18-1')`; a paused check-in →
`.none`; evening under way → `.resume('evening-2026-10-18-1', TODAY, 1)`;
finished with a Later card → `.resume`; last night's Later at MON_AM →
`.resume('evening-2026-10-18-1', SUNDAY, 1)`, at Mon 12:30 → `.start`; a count
check-in whose tracker was logged today → `.none(next: nil, logged: true)`;
with today's finished occurrence present → `.summary`; with today's entry
removed → `.start`. `summaryOccurrence` finds tonight, else last night, else
nil.

P9.2's pace on the card and in the summary (`check-checkin-flow.mjs`
1011, 1055, 1079, 1108; computed with Node 22, `TZ=Europe/London`,
en-US). `P_TODAY = '2026-12-17'`; `pday(d, v)` a number entry `{ date: d,
value: v }`; `P_BOOKS` = `pday('2025-09-01', 3)`, then the 10th of each
month of 2026 at 2 (January to August) or 1 (September to December);
`pBooksGoal` = `{ type: 'reach', aggregation: 'sum', direction:
'increase', targetValue: 24, deadline: dayStamp('2026-12-31'),
startDate: dayStamp('2026-01-01'), checkpoints: [{ value: 10, date:
dayStamp('2026-06-30') }, { value: 20, name: 'Almost there' }] }`;
`pBooks` = a public number tracker Books (`value`, unit `books`, scale 0,
`createdAt '2025-06-01T10:00:00Z'`) with it. Each figure prints through
05's `goalFigureWords`, so these rows need 05's `TrackerPage` built.

| Call (1011) | Expected |
|---|---|
| `cardKind(pBooks)` | `.amount` |
| `cardMeta(pBooks, .amount, P_BOOKS, P_TODAY)` | `23 of 24 books, on pace` |
| the first 9 of `P_BOOKS` | `19 of 24 books, 3 books behind the pace` |
| `P_BOOKS` plus `pday(P_TODAY, 1)` | `23 of 24 books, on pace` (as of the day before the card's) |
| `P_BOOKS`, date `'2027-01-05'` | `23 of 24 books, past Dec 31, 2026` |
| `P_BOOKS` plus `pday('2026-12-14', 2)` | `25 of 24 books` (met: no pace) |
| the goal with `startDate: dayStamp('2026-12-17')`, no checkpoints | `23 of 24 books` (the plan's first day) |
| `cardMeta(pBooks, .project, …)` | nil |
| the goal with no deadline, checkpoints or startDate | nil (a total in all is no day's target) |
| a counter `push-ups`, `{ reach, sum, 3000 }`: `cardKind`; `cardMeta(.count, [])` | `.count`; nil |
| Sketches (a public note journal, `createdAt '2026-10-20T10:00:00Z'`, goal `{ reach, basis: 'count', targetValue: 30, deadline: dayStamp('2026-12-31'), startDate: dayStamp('2026-11-01'), checkpoints: [{25}, {20, dayStamp('2026-12-15')}, {10, dayStamp('2026-11-30')}] }`; notes on Nov 3, 6, …, 24 and Dec 2, 4, 8, 16) | `12 of 30 notes, on pace` |
| the same without Dec 16 | `11 of 30 notes, 1 note behind the pace` |
| Sketches with no goal, en-GB | `Last note yesterday` |
| Piano (time, `createdAt '2026-01-01T10:00:00Z'`, `{ reach, sum, increase, 360000, deadline Dec 31, startDate Jan 1 }`; 7 h on the 5th of each month of 2026): `cardMeta(piano, cardKind(piano), …)` | `84h of 100h, 11h 53m behind the pace` |

| Call (1055: Push-ups, a public form, `createdAt '2026-01-01T10:00:00Z'`, column `reps` number scale 0 unit `reps` `private`, goal `{ reach, basis: 'field', key: 'reps', sum, 3000, deadline Dec 31, startDate Jan 1 }`; 200 reps on the 5th of each month; `READ = { read: true, reachable: true }`) | Expected |
|---|---|
| `cardMeta(form, .workout, rows, P_TODAY)` | nil (the parts not read) |
| with `partsState: READ` | `2,400 of 3,000 reps, 476 reps behind the pace` |
| `answerReading(form, .workout, { answered, pace: true, entries: [today 50], allEntries: rows + today, date and today P_TODAY })` | `{ 'Row 1', 'Row 1', nil }` |
| the same with `partsState: READ` | extra `426 reps behind the pace` |

| Call (1079: `answer(all, over)` = `answerReading(pBooks, .amount, { answered, entries: [pday(P_TODAY, 1)], allEntries: all, date and today P_TODAY } + over)`; `behind` = the first 9 of `P_BOOKS` plus today's) | Expected |
|---|---|
| `answer(behind, pace: true)` | `{ '1 books', '1 books', '2 books behind the pace' }` |
| `answer(behind)` | `{ '1 books', '1 books', nil }` |
| `answer(behind, pace: true, now: D(2026, 11, 17, 21, 0)).extra` | `2 books behind the pace` |
| `answer(P_BOOKS + today, pace: true).extra` | nil (met by this answer) |
| `allEntries: []`; `allEntries` not passed | nil; nil |
| skipped, `pace: true` | `{ 'no books today', 'No books today', nil }` |
| answered `pday('2027-01-05', 0)` on `'2027-01-05'` over `P_BOOKS` plus it | `{ '0 books', '0 books', '1 books to go, past Dec 31, 2026' }` |
| the goal with no deadline or checkpoints | extra nil |
| Run (5.4's fixture) with `pace: true` | equal to the reading without it |

`dailyTarget` (1108), over `pNumber(goal)`: `pBooks` nil; `{ reach, sum, 24
}` nil; a month's (`period: 'month', scope: 'current'`) nil; a year's nil;
a week's nil; `cadence: { frequency: 'monthly' }` nil; `{ sum, 55, period:
'day', scope: 'current' }` at scale 1 → 5.5; `{ sum, 5, cadence daily }` →
5; a counter's `{ latest, 8 }` → 8; a mean nil; a streak nil.

### 5.5 Occurrence merge (`CheckinFlowMergeTests`)

`T(k)` = `at://did:example/app.ethogram.number/<k>`, `E(k)` = `.../entry/<k>`.
desktop = `{ checkin: 'evening', date: TODAY, n: 1, answered: [T(water), T(run), T(strength)], skipped: [T(mood)], entries: [E(s1), E(s2)], startedAt: '2026-10-18T19:30:00.000Z', finishedAt: '2026-10-18T19:34:00.000Z', createdAt: '2026-10-18T19:30:00.000Z' }`;
phone = `{ …, answered: [], skipped: [], startedAt: '2026-10-18T20:20:00.000Z', createdAt: '2026-10-18T20:20:00.000Z' }`.

| Call | Expected |
|---|---|
| `merge(phone, desktop, nil)` | answered/skipped/entries = desktop's; startedAt and finishedAt = desktop's |
| phone answered `[T(garden)]`, entries `[E(g1)]` | answered `[T(garden), …desktop]`, entries `[E(g1), …desktop]` |
| `merge(undone = desktop with answered [water, run], entries [], desktop, base: desktop)` | answered `[water, run]`, `entries` key absent |
| `same(merge(undone, base, base), undone)` | true |
| `merge(desktop + garden answered, remote = desktop with answered [water, run] and entries [s1], base: desktop)` | answered `[water, run, garden]`, entries `[s1]` |
| `merge(phone with skipped [run], desktop, nil)` | run in skipped, not in answered |
| `merge(reopened = desktop without finishedAt, desktop, desktop).finishedAt` | absent |
| `merge(desktop, nil, nil)` | desktop (identity) |
| phone entries e0..e39, desktop entries e30..e69 | all 70 (JS: 64 entries; I-41 (a)) |

### 5.6 Check-in setup (`CheckinSetupTests`, from `check-checkin-setup.mjs`)

| Call | Expected |
|---|---|
| `howMany` 1, 2, 3, 0, 99 | Once, Twice, 3 times, Once, 24 times |
| `joinWords([])`, `['a']`, `['a','b']`, `['a','b','c']` | `''`, `a`, `a and b`, `a, b and c` |
| `daysPhrase(nil).lead`, `[]`, `[7..1]`, `[1..5]`, `[7,6].tail`, `[5,1,3]`, `[0,8,2]` | Every day ×3, Weekdays, on weekends, `Mon, Wed and Fri`, `Tue` |
| `cleanTimes(['20:30','7:00','20:30','','nope','25:00'])` | `['07:00','20:30']` |
| `scheduleWords({times,1}, {times: ['20:30']})` | `Every day at 20:30` |
| `({times,2,days [1..5]}, ['12:30','07:00'])` | `Weekdays at 07:00 and 12:30` |
| `({times,1}, {})` / `({times,2}, {})` | `Every day · no time on this device yet` / `Every day · no times on this device yet` |
| `({times,1}, ['07:00','20:30'])` | `Every day at 07:00` |
| `({times,2}, ['20:30'])` / `({times,3}, ['20:30'])` | `Every day at 20:30 · one more with no time on this device yet` / `… · 2 more with no time on this device yet` |
| `({random,3}, {from 10, to 20})`, `({random,3}, {})` | `3 times between 10:00 and 20:00` |
| `({random,2,days [6,7]}, {start '09:00', end '17:00'})` | `Twice between 09:00 and 17:00 on weekends` |
| `({count,2,week})`, `({count,1})`, anytime, `'hourly'`, `{}` | `Twice a week`, `Once a day`, `When you start it` ×3 |
| `trackerCount(0/1/6)` | `No trackers`, `1 tracker`, `6 trackers` |
| `pauseState(nil, NOW)`; past | `{false, nil}`; paused false |
| `pauseEndFor('2026-10-26')` hour; `pauseState` with its ISO | 0; paused true |
| `untilWords(that, NOW, 'en-GB')` / `'en-US'` | `Monday 26 October` / `Monday, October 26` |
| `untilWords(D(2027,0,4), NOW, 'en-GB')` | matches `^Monday,? 4 January 2027$` |
| `untilWords(D(2026,9,20,14,0), NOW, 'en-GB')` | `Tuesday 20 October, 14:00` |
| `pauseEndFor('2026-02-30')` | nil |
| `dayAfter(NOW, 1)`, `(NOW, 7)` | `2026-10-19`, `2026-10-25` |
| `draftFrom(evening {times,1}, {times: ['20:30']})` | name Evening, kind times, times `['20:30']`, timesCount 1, days 1..7, paused false, prompts `{}`; schedule `{times, 1}`; device `{times ['20:30'], window nil}`; no errors; timesNote `''` |
| `draftFrom(evening, {})` | times `['']`; no times error; renamed + paused → schedule `{times,1}`, device `{times [], window nil}`; note `A time left empty isn’t set on this device, so that one shows up when you open the app.` |
| `{times,2}` with `['20:30']` | times `['20:30','']`, timesCount 2; remove slot 1 → `['20:30']`, count 1; add → `['20:30','','']`, count 3 |
| `{times,1}` with `['20:30','07:30']` | times `['07:30','20:30']`; device keeps both; note `It asks once a day, so this device uses the earliest one.` |
| `{times,2}` with three times | note `It asks twice a day, so this device uses the earliest 2.` |
| `{times,1}`, device `['07:30','12:30','20:30']` | spare `[false,true,true]`, timesCount 1; remove index 2 → count 1, device `['07:30','12:30']`, words `Every day at 07:30` (and `Every day at 20:30` for another device with 20:30) |
| add a slot | times + `''`, timesCount 2, note `…the earliest 2.`; remove index 3 → `draftKey` equal to the start, spare equal |
| typed `'22:00'` in the added slot then removed | count 1 |
| remove index 0 | times `['12:30','20:30']`, spare `[false,true]`, timesCount 1 |
| cleared spare `['07:30','12:30','']` remove 2 | count 1 |
| `{times,2}` cleared third → note `''`; remove 2 → count 2 | |
| `removeTimeSlot(d, 3)`, `(d, -1)` | nil |
| `{times,1}` with `['07:30']`, remove 0 | `{ [''], [false], 1 }` |
| random walk of 40 steps from 35 shapes (LCG `seed = (seed * 1103515245 + 12345) % 2147483648`, seed 7, `rand(n) = seed % n`, pool `['06:00','07:30','09:15','12:30','15:00','18:45','20:30','22:00','']`) | the invariants of 2.4.4 hold at every step; > 1000 steps |
| `{random,3}` turned into times, `suggest: ''` | timesCount nil; times `['']` → `Add a time, like 20:30.`; `['07:00','','12:00']` → `{times, 2}` |
| new draft suggest 20:30 + add slot | `['20:30','']`, timesCount nil; schedule count 1 |
| duplicate times `['20:30','20:30']` / `['7:00','07:00']` | `Two of the times are the same. Change one or take it out.` |
| 66 URIs, asked 64 | `A check-in can ask up to 64 trackers. Take 2 out.` |
| asked 63, missing 3 | `A check-in can ask up to 64 trackers, counting 3 deleted ones it still lists. Take 2 out.` |
| 64 URIs | no tracker error |
| `savedTrackerUris([u0, u0, 'nope', u1])` | `[u0, u1]` |
| `suggestName([], '20:30')`, `(['Morning','Evening'], '12:00')`, `(['evening'], '20:30')`, all five used | Evening, Midday, Morning, `''` |
| `validateDraft({name: ''}, nameHint: 'Midday')`, `nameHint: ''` | `Give it a name, like Midday.`, `Give it a name.` |
| `draftFrom(nil, {}, suggest: suggestTime(['20:30']))` | kind times, times `['07:00']`, name `''`, original nil, timesCount nil; errors `{ name: 'Give it a name, like Evening.', trackers: 'Pick at least one tracker to ask about.' }` |
| `suggestTime([])`, all three taken | `20:30`, `''` |
| times draft `['20:30','','07:00','07:00']` days 1..5 | schedule `{times, 2, days [1..5]}`, device `{['07:00','20:30'], nil}` |
| random draws 3 window 10-20 every day | `{random, 3}`; device `{nil, {10:00, 20:00}}` |
| count 2 week days [1] | `{count, 2, week}` (no days); device `{nil, nil}` |
| anytime | `{anytime}` |
| unknown kind `{kind: 'hourly', every: 2}` | draft kind `hourly`; schedule kept whole; device `{}` |
| validate: blank name, asked 0, days `[]`, count with days `[]`, window equal / missing / 22:00-02:00 | name error, trackers error, `Pick at least one day.`, none, `The window needs to end at a different time.`, `Give the window a start and an end.`, none |
| `windowCrossesMidnight({22:00, 02:00})`, `({10:00, 20:00})` | true, false |
| prompt `'  How far today?  '` for Run | dirty; promptChanges `[(Run, 'How far today?')]` |
| prompt typed back to Run's own | not dirty; a prompt for a tracker not in the check-in → no change |
| `toggleIn(['a','b'],'c',true)`, `(['a','b','c'],'b',false)`, space URI on, `(['a','b'],'a',true)` | `['a','b','c']`, `['a','c']`, `['a']`, `['b','a']` |
| connected tracker on → `[]`; off → `[]` | |
| `moveIn(['a','b','c'],'b',-1)`, `(…,'b',+1)`, `'a' -1`, `'c' +1`, `(['a','gone','b'],'b',-1, shown)`, `(['a'],'x',1)` | `{['b','a','c'],0,3}`, `{['a','c','b'],2,3}`, nil, nil, `{['b','gone','a'],0,2}`, nil |
| `movedWords('Run', -1, 1, 6)`, `('Run', 1, 5, 6)` | `Run moved up, 2 of 6.`, `Run moved down, 6 of 6.` |
| `trackerChoices` with a space tracker `Aardvark` | last, blocked `space`, why `In a space, so it can’t be added: anyone can look up a check-in`; archived not included left out; Run included color `brick`; Weight color `grey`; unblocked sorted by name (`localeCompare 'en' base`) |
| archived but included | `[('Old', archived, included, 'Archived, so it isn’t asked')]` |
| Run made connected (`app.bsky.feed.post`) | not `canAsk`; choice blocked `connected`, why `Logs itself from your Bluesky posts, so a check-in doesn’t ask it`; included → blocked nil; evening counts `{asked 5, missing 0}`; row subtitle `Every day at 20:30 · 5 trackers`; `trackerCounts([run, 'at://gone/x/y'])` → `{0, 1}` |
| `askedTrackers({trackers: [run, gone, archived, space, run]})` | `[Run]` |
| `PRIVACY_LINE` | `Anyone can see when you check in and what you skip. The times you set aren’t public.`; none of `—`, `!`, private, encrypt, remind, on this device, off your profile |

### 5.7 Reminders (`RemindersTests`)

| Call | Expected |
|---|---|
| `eligibility(EVENING {times 1}, {times ['20:30']})`, `{}`, `['nope','25:00']` | ok, no-time, no-time |
| MOOD random with `{}`; WEIGH count; REVIEW anytime; `'later-kind'` | ok, kind, kind, kind |
| `schedule(EVENING, {times ['20:30','7:00','20:30'], window…, remind: true}, timezone 'Europe/London')` | `{ checkinId 'evening', name 'Evening', kind times, count 1, days [], times ['07:00','20:30'], window nil, timezone, paused false, pausedUntil nil }` (no `remind`/`later`) |
| MOOD random `{window: nil}` | window `{10:00, 20:00}`, times `[]`, days `[1..5]` |
| MOOD `{start '22:00', end '02:00'}` | window `{22:00, 02:00}` |
| paused + `pausedUntil '2026-10-20T00:00:00.000Z'` | `paused true`, that pausedUntil; `'soon'` → nil |
| name `'é' × 100` | 64 characters |
| no time; count; id `'Not OK'`; no zone; nil | nil |
| fingerprints: same schedule twice equal and non-empty; new time / new zone (`Europe/Paris`) / new name differ; nil → `''` | |
| `sameMoments(a, renamed+paused)` true; new time false; `(a, nil)` false; `(nil, nil)` true | |
| moments: for 5 cases (evening; `{times 2 days [6,7]}` with 07:00/20:30/23:00; MOOD default; MOOD 22-02; random 24 in 06:00-23:30) and 21 days from 12 Oct | `occurrencesFor(...).filter(at)` = the backend's `momentsForDay` (date, n, at ms) |
| `row` states: `{on}` on (checked, live, privacy); off; permission default → permission (even with on); unsupported; permission unsupported; ios; ios + unsupported → ios; kind; no-time; unconfigured (on) → unchecked disabled; loading (on) → checking checked; unknown offline (on) → offline checked; unknown online → unreachable; denied → blocked; busy on → turning-on checked privacy; busy off → turning-off privacy; offline (on) → offline checked; on + pending → pending checked live | as listed in `check-reminders.mjs` |
| kind + on + endsOnSave description | `Only check-ins at set times or random moments can remind you. Saving turns this check-in’s reminder off.` |
| no-time + endsOnSave | `Add a time on this device first. Saving turns this check-in’s reminder off.` |
| precedence: unsupported beats unconfigured beats …; ios beats kind; kind beats unconfigured; unconfigured beats denied; denied beats offline | |
| copy: every line sentence case, no `—`/`!`, no `PDS`/`substrate`/`VAPID`/`endpoint`/`push service`; privacy lines one sentence ending in `.` | |

Backend twin (`backend/scripts/check-push.mjs`, `PushScheduleParityTests`;
values re-run against `backend/lib/push-schedule.js`):

| Call | Expected |
|---|---|
| `reminderText('Evening')`, `('Evening check-in')`, `('Weekend review')`, `('AM meds')`, `('PT with Sam')`, `('Weekend Review')` | `Time for your evening check-in`, `Time for your evening check-in`, `Time for your weekend review check-in`, `Time for your AM meds check-in`, `Time for your PT with Sam check-in`, `Time for your weekend Review check-in` |
| `reminderText('')`, `(nil)`, `('Check-in')`, `('  morning Checkin ')` | `Time for your check-in` ×3, `Time for your morning check-in`; body `''` always |
| `reminderPayload({checkinId 'evening', name 'Evening'}, {date TODAY, n 1, at 123})` | `{ v 1, kind 'checkin-reminder', title 'Time for your evening check-in', body '', url '/check-in/evening', tag 'checkin-evening', checkinId 'evening', date TODAY, n 1, at 123 }` |
| `zonedInstant('2026-10-18', 1500, 'Europe/London')`, `('2026-03-29', 90, London)`, `('2026-10-25', 90, London)`, `('2026-02-30', 600, 'UTC')` | `2026-10-19T00:00:00.000Z`, `2026-03-29T01:30:00.000Z`, `2026-10-25T00:30:00.000Z`, nil |
| `nextMoment({evening, times ['20:30'], count 1, London}, Date.parse('2026-10-18T19:20:00Z'))` | `{ date '2026-10-18', n 1, at 2026-10-18T19:30:00.000Z }`; from that `at` → the next day's; from `at - 1` → that `at` |
| `nextMoment` with no times / kind count / zone `Nowhere/Land` | nil |
| `isStale(at, at + 29 min)`, `(at, at + 31 min)` | false, true |
| `isPausedAt({paused: true})`, `pausedUntil '2026-10-20T00:00:00Z'` at 18 Oct, `'2026-10-01T00:00:00Z'` | true, true, false |

### 5.8 Goal engine (`GoalEngineTests`)

`NOW = D(2026, 9, 18, 20, 20)`; entries `e(date, value, extra)`.

| Case (tracker value; entries) | Expected (selected fields) |
|---|---|
| number scale 1 kg, no goal; 718 on 17 Oct | `type none, met nil, current 71.8, unit 'kg', indeterminate false` |
| goal `{cadence…}` without type; 3 | `type none, current 3` |
| goal reach target 5; entries nil | `type reach, indeterminate true, met nil` |
| tracker nil | `type none, indeterminate true` |
| reach latest 700 decrease kg; 718 | `met false, progress 1, current 71.8, target 70, direction decrease, label '71.8 / 70 kg'` |
| same + startValue 800 | `progress 0.8200000000000003` |
| same, no entries | `met false, progress 0, current 80, label '80 / 70 kg'` |
| reach sum 200 week current km; 75 (9 Oct), 80 (15), 61 (17) | `met false, progress 0.705, current 14.1, target 20, label '14.1 / 20 km'` |
| reach sum 200 (no scope) | `met true, progress 1, current 21.6, label '21.6 / 20 km'` |
| reach mean 4 week current; 1 (11 Oct), 3, 4, 5 (12-14) | `met true, current 4, label '4 / 4'` |
| reach mean 4 rolling 3 days; 1 (14), 3 (16), 4 (17), 5 (18) | `current 4, met true` |
| reach latest 0; 0 today | `met true, progress 1, label '0 / 0'` |
| range 70..90 h scale 1; 75 (17), 62 (18) | `met false, progress 0, current 6.2, min 7, max 9, label '6.2 h (7–9)'` |
| range min 70 only; 75 | `met true, progress 1, label '7.5 h (7–)'` |
| range, no entries | `met nil, progress nil, indeterminate true, label 'h (7–9)'` |
| limit 2 daily; 3 (17), 1 (18) | `met true, progress 0.5, current 1, target 2, direction decrease, label '1 / 2'` |
| limit 5 weekly; 3 (12), 4 (18) | `met false, progress 1, current 7, label '7 / 5'` |
| limit 0 daily; 2 (10 Oct), 0 (15) | `met true, progress nil, current 8, unit 'days', label '8 days clean'` |
| limit 0, no entries | `met true, current nil, label 'no logs yet'` |
| limit 0, 1 today | `met false, current 0, label '0 days clean'` |
| streak daily; 1 on 13-17 Oct | `met false, progress 0, current 5, label '5 day streak'` |
| streak daily; 1 on 14-18 Oct | `met true, progress 1, current 5` |
| streak weekly ×3; 5, 6, 8, 12, 13, 14, 16 Oct | `met true, progress 1, current 2, label '2 week streak'` |
| streak daily rate 80; 1, 0, 1, 1, 1 on 14-18 | `met true, progress 1, current 80, target 80, unit '%', label '80% of days (goal 80%)'` |
| list streak daily; two on 16, one on 17 | `met false, current 2, label '2 day streak'` |
| time reach sum 1800 cadence daily; 2100 (17), 1500 + 3960 (18) | `met true, current 7560, target 1800, label '2h 6m / 30m'` |
| time reach sum 36000 week current; 2100 (17), 1500 (18) | `met false, progress 0.1, current 3600, label '1h / 10h'` |
| time limit 3600 daily; 1500 + 3960 today | `met false, progress 1, current 5460, label '1h 31m / 1h'` |
| list reach count 10; 3 entries | `met false, progress 0.3, current 3, unit items, label '3 / 10 items'` |
| list reach count 10 month current; 30 Sep, 16 Oct, 17 Oct | `current 2, progress 0.2` |
| game reach 3; two matches | `current 2, unit games, progress 0.6666666666666666, label '2 / 3 games'` |
| dataset field weight (kg scale 1) latest 1000; 800, 850 | `current 85, target 100, progress 0.85, label '85 / 100 kg'` |
| dataset rollup `reps * weight` sum 1000; (5, 800), (8, none) | `current 400, target 1000, progress 0.4, label '400 / 1000'` |
| dataset count 3; two rows | `current 2, unit rows` |
| dataset field `gone` | `indeterminate true, met nil` |
| dataset without a basis | `indeterminate true` |
| goal type `'weird'` | `type 'weird', indeterminate true` |
| project with goal reach 1, no entries | `met false, current 0, target 1, label '0 / 1'` |
| `check-trackers.mjs`: latest decrease 700 kg with `cadence daily`, or `period day scope current`, or both; 718 on 17 Oct, now `D(2026,9,18,7,0)` | `current 71.8, met false`; + 699 on 18 Oct → `met true` |
| water linked (reach sum 8 daily) with 9 today | `met true` |

Measured goals (P8.1; scratch `vec2.mjs` and `vec4.mjs` run at ddecb23,
Node 22, `TZ=Europe/London`). `mRun` = `{ number, value, dimension
distance, unit m, scale 3, goal reach sum 20000000 period week scope current
cadence weekly }`, owned by `did:plc:me`; entries 3000000 (12 Oct), 5000000
(14 Oct), 6100000 (17 Oct). The viewer is `(system, did:plc:me)` unless a
row says otherwise. `current`, `target`, `min`, `max` and `unit` are the
record's on every row.

| Case | metric | imperial |
|---|---|---|
| reach: `label`; `unit`, `current`, `target` | `14.10 / 20 km`; `m`, 14100, 20000 | `8.76 / 12.43 mi`; `m`, 14100, 20000 |
| limit 10000000 weekly | `14.10 / 10 km` | `8.76 / 6.21 mi` |
| range 5000000..7000000 | `6.10 km (5–7)` | `3.79 mi (3.11–4.35)` |
| range, no entries | `label '(5–7)'`, met nil, progress nil, indeterminate, min 5000, max 7000, unit `m` | |
| reach, no entries; limit 0, no entries; streak daily, 3000000 today | `0.00 / 20 km`; `no logs yet`; `1 day streak` | |
| `unitOverride 'mi'`: the owner on metric; `did:plc:them` on metric | `8.76 / 12.43 mi`; `14.10 / 20 km` | |
| free-text Run (km, scale 1, target 200; 30, 50, 61) | | `14.1 / 20 km` (untouched) |
| Lifts (`reps`; `weight` mass g scale 1; rollup `volume` = `reps * weight`, mass, g); rows (5, 800000) on 17 Oct, (5, 825000) on 18 Oct: field `weight` latest 1000000 | `82.5 / 100 kg`, unit `g`, current 82500, target 100000 | `181.9 / 220.5 lb` |
| rollup `volume` sum 1000000 | `812.5 / 1,000 kg`, unit `''`, current 812500, target 1000000 | `1,791.3 / 2,204.6 lb` |

P9.3's Counts and P9.2's series (`check-goal-pace.mjs` 421, 439; scratch
`vec3.mjs`; Node 22, `TZ=Europe/London`). `NOW = 2026-12-17T12:00:00Z`.
`numberTracker(goal, over)` = Books (number, `value`, unit `books`, scale
0, `createdAt '2025-06-01T10:00:00Z'`); `BOOK_DAYS` = 3 on 2025-09-01,
then the 10th of each month of 2026 at 2 (January to August) or 1
(September to December); `booksGoal` = 5.4's `pBooksGoal` with its dates
as `dateToIso` (local midnight) stamps. `journalOf(goal)` = Sketches (list,
note, `createdAt '2026-10-20T10:00:00Z'`); `NOTES` = one note (`value: 1`)
on 2026-10-25, 10-28, 11-02, 11-05 and 12-01. `pagesOf(goal)` = Reading
(dataset, `createdAt '2026-01-01T10:00:00Z'`, `pages` number scale 0 unit
`pages`, `title` text); `PAGE_ROWS` = pages 100 (02-01), 50 (05-01), 60
(07-01), 40 (09-01). `clockOf(goal)` = Practice (time, clock, `createdAt
'2026-01-01T10:00:00Z'`); `SESSIONS` = 3600 (03-01), 1800 (06-30), 1800
and 600 (07-01), 3600 (12-01).

| `countFromDay` (421); `sum` = `{ reach, sum, 24, countFrom: 'start', startDate: dayStamp('2026-03-01') }` | Expected |
|---|---|
| `sum` | `2026-03-01` |
| `countFrom: 'all'`; absent; `aggregation: 'latest'`; `'mean'`; `scope: 'current', period: 'week'` | `''` ×5 |
| a streak with `countFrom: 'start'`, `agg: 'sum'`; nil goal | `''`; `''` |
| `count` = `{ reach, basis: 'count', 30, countFrom: 'start', startDate: dayStamp('2026-11-01') }` with `agg: 'sum'`; with no agg | `2026-11-01`; `''` |
| `sum` without startDate, `agg: 'sum'`, tracker `numberTracker({})`; without a tracker | `2025-06-01`; `''` |
| `sum` with `startDate '2026-05-31T23:00:00.000Z'` | `2026-06-01` |
| `sum` with `startDate` `5`, `'5'`, `'2026-10'`, `'2026/10/18'` and the tracker `numberTracker({})` (computed, f04 `v1.mjs`; 2.6.5) | JS `2001-05-01`, `2001-05-01`, `2026-10-01`, `2026-10-18`; Swift `2025-06-01` ×4 (the tracker's `createdAt`: `Dates.isoToDate` refuses V8's legacy forms, 2.12.1) |

| The engine (439) | Expected |
|---|---|
| `deriveGoalStatus(numberTracker(booksGoal({ countFrom: 'start' })), BOOK_DAYS, NOW).current`; `countFrom: 'all'`; absent; no startDate | 20; 23; 23; 23 |
| `jg` = `{ reach, basis: 'count', 10, countFrom: 'start', startDate: dayStamp('2026-11-01'), deadline: dayStamp('2026-12-31') }`: `journalOf(jg)` over `NOTES`; without countFrom; without startDate over a 2026-10-19 note plus `NOTES` | 3; 5; 5 |
| `goalSeriesDays(journalOf(jg), NOTES).days` | `[{2026-11-02, 1}, {2026-11-05, 1}, {2026-12-01, 1}]` |
| rows count 10 from `dayStamp('2026-06-01')` (deadline Dec 31) over `PAGE_ROWS`; `countFrom: 'all'` | 2; 4 |
| field `pages` sum 500 from 06-01; without countFrom | 100; 250 |
| `clockOf` sum 36000 from `dayStamp('2026-07-01')`; without countFrom | 6000; 11400 |
| `goalSeriesDays(clockOf(…), SESSIONS).days` | `[{2026-07-01, 2400}, {2026-12-01, 3600}]` |
| a weight (`{ reach, latest, decrease, 750, countFrom: 'start', startDate 10-01, deadline 12-31 }`, kg scale 1) over 820 on 2026-09-28 | current 82 |

| `goalSeriesDays` (2.6.9) | Expected |
|---|---|
| Books (`booksGoal()`) over `BOOK_DAYS` | `agg 'sum'`, 13 days from `{2025-09-01, 3}` to `{2026-12-10, 1}`, `targetScale 0` |
| `booksGoal({ countFrom: 'start' })` | 12 days, the first `{2026-01-10, 2}` |
| weight (`{ reach, latest, decrease, 750, deadline 12-31, startDate 10-01 }`, kg scale 1) over 820 (09-28), 800 and then 805 (10-15), 790 (11-15) | `agg 'latest'`, `[{2026-09-28, 82}, {2026-10-15, 80.5}, {2026-11-15, 79}]`, `targetScale 1` |
| a mean; a streak; entries nil; a form whose goal's field is gone | nil ×4 |
| `{ reach, sum, 10 }` over 1 (03-02), 2 (03-01), 4 (03-02) and one with no date (9) | `[{2026-03-01, 2}, {2026-03-02, 5}]` |
| `{ reach, latest, 10 }` at scale 1 over 11 (03-02), 25 (03-01), 14 (03-02) | `[{2026-03-01, 2.5}, {2026-03-02, 1.4}]` |
| a dataset `{ reach, sum, field w, 100 }` whose column `w` has scale 2.7; scale `'1'` (computed, f04 `v1.mjs`) | `targetScale` JS 2.7, `'1'`; Swift 2, 0 (clamped, 2.6.9) |

Signed zeros and own keys (GoalEngineTests' `signedZeros`; 2.6.1, C-179):

| Call | Expected |
|---|---|
| a number tracker at scale 1, `{ reach, latest, decrease, 36 }`, one entry of 0 | `{ reach, met true, progress +0, current 0, target 3.6, direction decrease, label '0 / 3.6' }` |
| the same with `{ increase, -36 }` | `{ met true, progress +0, current 0, target -3.6, label '0 / -3.6' }` |
| `{ range, min -0.0, max 5 }` at scale 1, one entry of -0.0 | `{ met true, progress 1, current -0, min -0, max 0.5, label '0  (0–0.5)' }` |
| a streak whose `cadence.frequency` is `__proto__`, `constructor` or `hasOwnProperty`, over entries on 17 and 18 Oct | `{ streak, met true, progress 1, current 2, label '2 day streak' }` (the JS prints the prototype member: `2 [object Object] streak` for `__proto__`) |

### 5.9 Metrics (`MetricsTests`)

| Call | Expected |
|---|---|
| `habitStreak(1 on 13-17 Oct, daily, 1, NOW)` / with 18 too | 5 / 6 |
| `habitStreak(same, daily, 1, D(2026,9,25,9,0))` | 0 |
| `periodProgress(13-17, daily, 1, D(2026,9,17,9,0)).met` / at 18 Oct | true / false |
| `habitStreak(28 Sep, 6 Oct, 12 Oct, weekly, 1, NOW)` / (21 Sep, 6 Oct, 12 Oct) | 3 / 2 |
| `habitStreak(3 Aug, 15 Sep, monthly)` / + 1 Oct | 2 / 3 |
| `habitStreak([2 on 16], [1, 1 on 17]), daily, 2)` | 2 |
| `periodData([0 on 12 Oct, 2 on 13, -1 on 19], weekly)` | `{ '2026-10-12': {2, logged}, '2026-10-19': {0, logged} }` |
| `periodProgress(12, 14 Oct, weekly, 3, NOW)` | `{count 2, target 3, met false}` |
| `successCount([0, 2, 1], daily, 1)`, `loggedPeriodCount` | 2, 3 |
| `entriesInScope([11, 12, 25 Oct], {week, current}, NOW)` dates | `['2026-10-12','2026-10-25']` (no upper bound) |
| `targetCurrentScaled([3, nil, 5], sum, 9)`, `([], latest, 9)`, `meanScaled([3, 4])` | 8, 9, 3.5 |
| `goalReached({reach 10 sum}, [4, 6])`, `allTimeMaxScaled([4, 'x', -2])` | true, 4 |
| `streakMilestone(7)`, `(8)` | 7, 0 |

Rows added at K2.2 wave 1 (Node 22, built as `MetricsTests`):

| Call | Expected |
|---|---|
| `periodData([1 on junk, 2 on '', 0 on 2026-13-01, 3 undated, 1 on 18 Oct], daily)` | `{ 'NaN-NaN-NaN': {3, logged}, '2026-10-18': {1, logged} }`; `loggedPeriodCount` 2; `successCount(…, 1)` 2 |
| `forgivingStreak([1 on junk, 18 Oct, 17 Oct], daily, 1, 100, NOW)`; `habitStreak` (same) | `{streak 2, rate 1, target 1, met true, hits 3, total 3}`; 2 |
| `habitStreak([1 on 17, 18 Oct], daily, target 0, NOW)` | 2 (a target under 1 reads as 1, C-238; the JS never returns) |
| `successCount([0 on 17 Oct], daily, 0)`; `todayState([0 on 18 Oct], daily, 0, NOW)`; `lastNPeriods([0 on 18 Oct], daily, 2, 0, NOW)` states | 1; `hit`; `none`, `hit` |
| `periodData([1 on 0050-03-15])` keys, monthly, yearly, weekly, daily | `1950-03-01`, `1950-01-01`, `50-03-14`, `50-03-15` |
| `lastNPeriods([], monthly, 4)`, `([], yearly, 3)` at 0100-02-10 12:00 | `1999-11-01`, `99-12-01`, `100-01-01`, `100-02-01`; `1998-01-01`, `99-01-01`, `100-01-01` |
| `entriesInScope([29 Sep, 30 Sep, 16, 17, 18 Oct, junk, undated], {rolling, current}, NOW)` dates, window 1.5; 18.5 and 19.5; nil, 0, NaN and 3; 1e9 | 17 Oct on, junk, undated; 30 Sep on; 16 Oct on; junk and undated only |
| `recentValues([1, 2, 3], n 0)`, `(n -1)` | `[1, 2, 3]`, `[2, 3]` |
| `goalReached` with no entries, a latest reach: target `'10'` from `'7'`; `[10]` from 10; `[10, 1]` from 10; target absent or null | true (strings compare as strings); true; false; false |
| `habitMultiPerDay`, `habitPerDayMax`, `habitPeriod` with frequency `['daily']` and 3 a period | false, 0, `'daily'` (JS `String(['daily'])`) |
| `habitTarget` with `timesPerPeriod` `'Infinity'`, `1e300`; `habitRate` with `rate` -0 | `Int.max` (JS Infinity), `Int.max` (JS 1e300); +0 |
| `lastNDays([1 on 29 Dec, 0 on 30 Dec, 2 on 31 Dec 2011], 4)` at 1 Jan 2012 12:00 in Pacific/Apia; `lastNPeriods([1 on 30 Dec], weekly, 2)` there | dates 29 Dec, 31 Dec, 31 Dec, 1 Jan (30 Dec was skipped), states hit, hit, hit, none, today on the last; `2011-12-19` none, `2011-12-26` hit. `habitStreak` over 29 Dec, 31 Dec and 1 Jan returns, at most 3 (C-238; the JS's walk meets the 31st again and again) |

Rows added at the round's critic (Node 22, London, x04 `f35.mjs`; the
Swift as built at `cbf4c1d3`, run in a scratch copy; for `MetricsTests`):

| Call | Expected |
|---|---|
| `successCount([v on 18 Oct], daily, habitTarget(timesPerPeriod t))` for `t` `'Infinity'` and `1e300`, `v` 9.3e18 and 9.2e18 | JS 0 each; Swift 1, 0 for either `t` (`Int.max` is met by a count of 2^63 or more, 2.7) |

### 5.10 Analytics and rollups (`AnalyticsTests`, `RollupTests`, `GameAnalyticsTests`)

`ents` = 3 (12 Oct), 5 (14), 2 (18), 7 (30 Sep); `now = NOW`.

| Call | Expected |
|---|---|
| `series(ents, rangeDays 7)` | `[(12 Oct, 3), (14, 5), (18, 2)]` |
| `series(…, fill, empty nil)` | 12: 3, 13: nil empty, 14: 5, 15-17 nil empty, 18: 2 |
| `fillDays(series([1 on 14, 2 on 16]))` | 14: 1, 15: 0, 16: 2 |
| `buckets(ents, week, sum)` | `[('2026-09-28', 7, 'Sep 28'), ('2026-10-12', 10, 'Oct 12')]` |
| `buckets(ents, month, mean)` | `[('2026-09-01', 7, 'Sep 26'), ('2026-10-01', 3.3333333333333335, 'Oct 26')]` |
| `buckets(ents, week, max, rangeDays 28, fill)` | `[('2026-09-21', 0, empty), ('2026-09-28', 7), ('2026-10-05', 0, empty), ('2026-10-12', 5)]` |
| `calendarCells(ents, weeks 2)` | 14 cells `2026-10-05` … `2026-10-18`, values nil except 12: 3, 14: 5, 18: 2; 18 `today`; weekday 0..6 Monday first; none future |
| `distributionByChoice(Curry, Soup, Curry, '', Apple, Soup)` | `[Curry 2 0.4, Soup 2 0.4, Apple 1 0.2]` |
| `durationByCategory(1500 Fiction, 3960 none, 2100 Papers, 600 '')` | `[(nil, 4560, 2, 0.5588235294117647), (Papers, 2100, 1, 0.25735294117647056), (Fiction, 1500, 1, 0.18382352941176472)]` |
| `dailyItemCounts(18, 16, 18, no date)` | `[(16, 1), (18, 2)]` |
| `dailyDurationTotals(1500 on 18, nil on 16, 60 on 18)` | `[(18, 1560)]` |
| `sessionsForDay(b: 600 start 09:00Z; a: 60 createdAt 08:00Z choice X note n)` | `a` (08:00 → 08:01, 60, X, n) then `b` (09:00 → 09:10, 600, nil, nil) |
| `findSessionConflicts({u: x (S, 19:52, 2820), y (S, 19:40, 2100), z (T, no end)})` | `[{u, S, [y, x]}]` |
| `findSessionConflicts` (P8.6): two time sessions sharing a start, with no `trackerKind` or with `'time'` (`check-timeprojgame.mjs`, `vec3.mjs`) | one conflict of two sessions |
| two dataset rows (`trackerKind 'dataset'`, `fields`, `auto`) sharing a start and an end; two rows with `fields` and no `trackerKind`; two game matches; a time session and a game match | `[]` each |
| `parseRollupExpr('reps * weight')` | `op('*', var reps, var weight)` |
| `parseRollupExpr('-(reps + 2) / 2 - -3 * +.5')` | `op('-', op('/', neg(op('+', reps, 2)), 2), op('*', neg(3), 0.5))` |
| eval `reps * weight` {5, 80}; `-(reps + 2) / 2` {5}; `a / b` {3, 0}; `a / b + 1` {3}; `2 + 3 * 4 - 6 / 3`; `(2 + 3) * (4 - 6) / 3`; `1 - 2 - 3`; `8 / 2 / 2`; `.5 + 1.25`; `x` with x `'7'` (`eval` takes numbers, so the caller makes `'7'` one: `eval(x, ["x": jsNumber(string: "7")])`) | 400; -3.5; 0; 1; 12; -3.3333333333333335; -4; 2; 1.75; 7 |
| parse errors (fieldKeys `[reps, weight]`): `'reps *'`, `''`, `'1..2'`, `'1.'`, `'a $ b'`, `'(1 + 2'`, `'1 + 2)'`, `'foo'`, `'1 2'`, `'()'` | `Unexpected end of expression`, `Unexpected end of expression`, `Invalid number "1..2"`, `Invalid number "1."`, `Unexpected character "$"`, `Expected ")"`, `Unexpected trailing input`, `Unknown field "foo"`, `Unexpected trailing input`, `Unexpected token` |
| `parseRollupExpr('- -1')` | `neg(neg(num 1))` |
| match rounds (140 vs 100), (161 vs 120): totals sum / last / mean / count | mine 301 / 161 / 150.5 / 2; opp 220 / 120 / 110 / 2 |
| `deriveGameResult(match, {key s})`, `direction low`, one-sided match | win, loss, nil |
| `winLossRecord(win, draw, win, 'x')` | `[(win, 2, 0.6666666666666666), (draw, 1, 0.3333333333333333)]` |
| `headToHead(' Sam ' win ended, Ada loss ended, Sam draw (result only), Bo (unfinished), win no opponent)` | `[(Sam, 1 win, 1 draw, 2 games), ('', 1 win, 1 game), (Ada, 1 loss, 1 game)]` |

Rows added at K2.2 wave 1 (Node 22; London unless a zone is named):

| Call | Expected |
|---|---|
| `buckets([3 on junk, 1 on 12 Oct], week)` | `[('2026-10-12', 1, 'Oct 12'), ('NaN-NaN-NaN', date nil, 3, 'Invalid Date')]`; by year, the bar's label is `'NaN'` |
| `fillBuckets(buckets([1 on 12 Oct, 3 on junk], week), week)` | `[]` (the last bar is invalid) |
| `buckets([1 on 0050-03-15])` keys by month, year, week | `1950-03-01`, `1950-01-01`, `50-03-14` |
| `durationByCategory` of 10 s choice `5`, 20 `'5'`, 30 `'null'`, 40 null, 1 and 2 NaN, 3 `0`, 4 `-0` | `(null, 40)`, `('null', 30)`, `('5', 20)`, `(5, 10)`, `(0, 7, 2 sessions)`, `(NaN, 3, 2 sessions)`, in that order |
| `rollupSeries([fields __proto__ 5, x 2 on 18 Oct], expr '__proto__ + x', [:])` | `[2]` |
| `deriveGameResult` of mine 10 against 5, key `s`, `direction` `'up'`, `'HIGH'`, `''`, `'high'`, absent, `'low'` | loss, loss, win, win, win, loss |
| `gameSessionTotal` of rounds 10 and 3, `aggregation` `'max'`, `'COUNT'`, `'count'` | 13, 13 (an unknown name sums), 2 |
| eval `-0`; `0 * -1`; `1 / -0` | -0; -0; +0 |
| eval 309 nines; `-` and 309 nines; 309 nines `+ 1` | ∞; -∞; 0 |
| parse `'('` × 512; `'-'` × 512 | `Unexpected end of expression` each |
| parse `'-'` × 511 then `x` (512 bytes); `'-'` × 512 then `x` | a tree of depth 512; `Rollup.tooDeepMessage` (the JS parses it, depth 513) |
| parse `'K'` with field keys `['\u212A']`; `'e\u0301'` | `Unknown field "K"`; `Unexpected character "́"` |
| `fillDays(series([1 on 5 Sep, 2 on 7 Sep]), now 8 Sep 12:00)` in America/Santiago | `[(5 Sep, 1), (6 Sep, 0, empty)]` (the walk after the skipped midnight runs at 01:00 and drops 7 Sep) |
| `fillBuckets(buckets([1 on 29 Dec 2011, 1 on 1 Jan 2012], day), day)` at 2 Jan 2012 12:00 in Pacific/Apia; the filled `series` | 520 bars: 519 of `2011-12-31`, then `2012-01-01`; `29 Dec`, `31 Dec`, `1 Jan` |

Rows added at the round's critic (Node 22, London, x04 `f33.mjs`; the
Swift as built at `cbf4c1d3`, run in a scratch copy; for `AnalyticsTests`
and `GameAnalyticsTests`; 2.8.1, 2.8.2):

| Call | Expected |
|---|---|
| `sessionScoreSeries([good, mixed], {key s})`, `good` dated 17 Oct (`date` `'2026-10-17'`, `endedAt` set) with rounds `[{fields: [{key s, value 3}]}]`, `mixed` dated 18 Oct (`date` `'2026-10-18'`, `endedAt` set) with rounds `[{fields: [{key s, value 5}]}, {fields: {bad: 1}}]`; `gameSessionTotal(mixed, {key s})` | JS throws a TypeError for both (`sessionScoreSeries([good])` is `[(17 Oct, 3)]`); Swift `[(17 Oct, 3), (18 Oct, 5)]`, 5 |
| `gameSessionTotal` with key `s` of rounds `{a: 1}`; `sessionScoreSeries([good, that match])`, that match dated 19 Oct (`date` `'2026-10-19'`, `endedAt` set) | JS throws a TypeError for both; Swift nil, `[(17 Oct, 3)]` |
| `gameSessionTotal({rounds: {length: 'abc'}}, {aggregation count})` | JS `'abc'`; Swift nil |
| `dailyItemCounts([date 5])`; `distributionByChoice([choice 5])`; `fieldSeries([date 5, fields [{key x, value 2}]], 'x')` | JS `[(5, 1)]`, `[(5, 1, 1)]`, `[(5, 2)]` (kept); Swift `[]` each |
| `distributionByChoice([choice 'a', choice 5])`; `([choice 5, choice 'a'])` | JS throws a TypeError (`a.label.localeCompare`); `[(5, 1, 0.5), ('a', 1, 0.5)]`; Swift `[('a', 1, 1)]` for both |

### 5.11 Readings (`ReadingsTests`, from `check-tracker-models.mjs`)

Fixture: `NOW = D(2026, 8, 19, 14, 32)` (Saturday), `day(n)` relative.
Trackers: `run` (value km scale 1, presets Easy 30 set, 50 add; goal reach sum
200 cadence weekly); `water` (counter gl, reach sum 8 daily); `floss` (toggle,
streak daily); `mood` (rating 1..5 labels low, flat, okay, good, high);
`weight` (value kg scale 1, `entry: {min 400, max 1200, step 1}`); `coffee`
(counter, limit 2 daily); `sleep` (value h scale 1, range 70..90); `posts`
(counter, connected); `reading` (time, categories, reach sum 1800 daily);
`garden` (list note); `meals` (list choice Pasta, Curry, Soup, Salad, Stew);
`strength` (dataset lift text, reps number, weight number kg scale 1 required;
rollup volume `reps * weight`); `darts` (game versus, score number, scoring
sum high, resultMode manual); `kitchen` (project, 4 milestones, the 4th linked
to water); `old`, `older` archived. Entries as in the bench (run 52 backfill
day -200, 75 day -9, 80 day -4, 61 day -2; water 8, 8, 3; floss 1, 0, 1; mood
3, 4; weight 712 day -3; coffee 3, 1; sleep 75, 62; posts 4 auto today;
reading 2100 Papers day -1, 1500 Fiction + 3960 today; garden two notes;
meals Curry, Curry, Soup; strength five rows; darts win (301), loss, live1).

| Call | Expected |
|---|---|
| `trackerReading` reading / garden / strength / darts / kitchen / water / floss / mood / posts / weight / sleep | `2h 06m this week` / `2 notes this week` / `2 sessions this week` / `3 played · 1 won` / `3 of 4 steps` (water met) / `3 of 8 today` / `1 of 1 done today` / `good · 4` / `4 today · auto` / `71.2 kg this week` / `6.2 h today` |
| without ctx: kitchen reading / runningTotal / soloFigure | `2 of 4 steps` / `2 of 4 steps` / `2 of 4`, three warnings starting `readings.trackerReading`, `readings.runningTotal`, `readings.soloFigure` |
| `trackerReading(mood, [])`, `(old, [])` | `Not rated today`, `0 this week` |
| `trackerReading(floss, [])` (daily streak, nothing answered) | `0 of 1 done today` (never `0 of 0`) |
| `flossOpen` = `tracker('number', 'floss-open', { name: 'Floss open', inputMethod: 'toggle', scale: 0 })` (no goal): `trackerReading(flossOpen, [])` | `Not done yet today` |
| generated: `flossOpen` with today 0 / today 1 / floss's entries; connected `flossOpen` with `[]` | `0 of 1 done today` / `1 of 1 done today` / `1 of 1 done today`; `Not done yet today · auto` |
| generated: `gym` (toggle, streak weekly `timesPerPeriod 3`): `[]`; today 1; Wednesday to Saturday (four days) 1; yesterday 0 | `0 of 3 done this week`; `1 of 3 done this week`; `4 done this week` (more than asked: no "of"); `0 of 3 done this week` |
| `runningTotal(water, day 0)` / day -2 | `3 of 8 today` / `8 of 8 that day` |
| `runningTotal(run, day -2)` / day -9 | `14.1 of 20 this week` / `7.5 of 20 that week` |
| `runningTotal(strength, day -2)`, `(reading, day 0)` | `2 rows that day`, `1h 31m today` |
| cadence of water / run | `day` / `week` |
| `entryText(reading, {time, 3960})` | `1h 06m` |
| `soloFigure(reading, e, NOW, 0)` | `{ '1h 31m', 'today' }` |
| generated, `soloFigure(t, e, NOW, 0, ctx)`: run, water, coffee, sleep, weight | `{ '26.8 of 20', 'km this week' }` (all-time sum: no `scope`), `{ '19 of 8', 'gl today' }`, `{ '1 of 2', 'today' }`, `{ '6.2', 'h' }`, `nil` |
| generated: run with `period: 'week', scope: 'current'` | `{ '14.1 of 20', 'km this week' }` (the week of `NOW`, which needs `now` passed to `deriveGoalStatus`) |
| `figureFor(floss, 1)`, `(floss, 0)`, `(mood, 4)`, `(run, 80)` | `Done`, `Not done`, `good · 4`, `8.0 km` |
| `quickInputFor(weight with timer)`, `(nil)` | `value`, nil |
| `fmtReal(nil)`, `('x')` | `''` |
| `fmtReal`/`fmtShort`: (14.1, 1), (20, 1), (5.9, 1), (1250, 0), (0.1+0.2, 1), (71.4, 2), (2.345, 2), (1.005, 2), (19.999, 1), (1234.5, 1), (7, 3), (7, 4) | `14.1/14.1`, `20.0/20`, `5.9/5.9`, `1,250/1,250`, `0.3/0.3`, `71.40/71.4`, `2.35/2.35`, `1.00/1`, `20.0/20`, `1234.5/1234.5`, `7.000/7`, `7.000/7` |
| `itemReading(nil)` | `''` |
| no em dash and no `wk`/`sess` in any reading | |

Measured trackers (P8.1; scratch `vec2.mjs` at ddecb23, `NOW = D(2026, 9,
18, 20, 20)`): 5.8's `mRun` and entries; `nog` = `mRun` with no goal. The
viewer is `(system, did:plc:me)`, the owner.

| Call | metric | imperial |
|---|---|---|
| `trackerReading(mRun)` | `14.10 of 20 km` | `8.76 of 12.43 mi` |
| `runningTotal(mRun, '2026-10-17')` | `{ '14.10 of 20 this week', week }` | `{ '8.76 of 12.43 this week', week }` |
| `soloFigure(mRun)` | `{ '14.10 of 20', 'km this week' }` | `{ '8.76 of 12.43', 'mi this week' }` |
| `trackerReading(nog)` | `14.10 km this week` | `8.76 mi this week` |
| `soloFigure(nog)` (nothing today); + 3000000 today, and its `trackerReading` | nil; `{ '3.00', 'km' }`, `3.00 km today` | nil; `{ '1.86', 'mi' }`, `1.86 mi today` |
| `figureFor(mRun, 6100000)`; `entryText(mRun, {value 6100000})` | `6.10 km` | `3.79 mi` |
| `weekNumberFigures(nog, e, weekWindow(NOW, NOW), NOW)` | `{kept nil, short nil, days 7, total '14.10 km', best '6.10 km', mean '4.70 km', unit 'km'}` | total `8.76 mi`, best `3.79 mi`, mean `2.92 mi`, unit `mi` |
| `itemReading({number, value, 6100000, unit m, scale 3, dimension distance, trackerUri})` | `6.10 km` | `3.79 mi` |
| the same item with `unitOverride 'mi'` | `3.79 mi` (its owner reads the pin) | `3.79 mi` |

`did:plc:them` on metric reads every metric row above, except the pinned
item: `6.10 km`. With the tracker pinned to `mi`, the owner on metric reads
`trackerReading` `8.76 of 12.43 mi` and `goalClause` `goal 12.43 mi a week`;
`did:plc:them` on metric reads `14.10 of 20 km` and `goal 20 km a week`.
The free-text Run on imperial reads `14.1 of 20 km`.

### 5.12 Format, dates, duration, num, labels

| Call | Expected |
|---|---|
| `formatNum` 0, 1, 12, 1234.5678, 1250, -3.14159, 0.0004, 1e21, NaN, nil, 2.5, 100000 | `0`, `1`, `12`, `1,234.568`, `1,250`, `-3.142`, `0`, `1,000,000,000,000,000,000,000`, `0`, `0`, `2.5`, `100,000` |
| `formatNum` 1.0005, 2.0015, 1.0004999, 0.0005, -0.0005, -1.0005, 1234567.891, 0.1+0.2, 1e-7, -0 | `1.001`, `2.002`, `1`, `0.001`, `-0.001`, `-1.001`, `1,234,567.891`, `0.3`, `0`, `-0` |
| `formatNum(1234.5)` de-DE / fr-FR | `1.234,5` / `1 234,5` (U+202F) |
| `formatCompact` 1234.5678, 1250, 1e21, 100000, -3.14159 | `1.2k`, `1.3k`, `1000000000000B`, `100k`, `-3.142` |
| `formatReading(2000, 'ml')`, `('', 'ml')`, `(nil, '', '')` | `2,000 ml`, `—`, `''` |
| `pluralize(3, 'chart')` | `3 charts` |
| `timeLabel('2026-10-18T07:05:00Z')` en-US / en-GB / de-DE (London) | `8:05 AM` (a space or U+202F before `AM`) / `8:05` / `8:05` (one hour letter, 2.0.3) |
| `relativeTime('nope', now: NOW)`, `timeLabel('nope')`, `dayLabel('garbage', now: NOW)`, `dayLabel('2026-13-01', now: NOW)` | `Invalid Date` each |
| `relativeTime('')`, `relativeTime(nil)`, `timeLabel(nil)` | `''` each |
| `dates.dayKey(NOW2)`, `dayName(NOW2)`, `dayName('2026-09-14')` (NOW2 = `D(2026,8,19,14,32)`) | `2026-09-19`, `Sat 19`, `Mon 14` |
| `isoWeek` NOW2, `D(2027,0,1)`, `D(2026,0,1)`, `D(2026,11,31)`, `D(2026,9,18)` | 38, 53, 1, 53, 42 |
| `parseDayKey('2026-09-19')` | `D(2026, 8, 19)` |
| `shiftWeek(NOW2, -1/0/2)` day keys | `2026-09-12`, `2026-09-19`, `2026-10-03` |
| `hhmm(iso of day 0 09:05)`, `''`, nil, `'nonsense'`, `D(2026,0,1,7,3)` | `09:05`, `''`, `''`, `''`, `07:03` |
| `shortDate(iso)`, `''`, `'2026-08-20'` | `Sep 19`, `''`, `Aug 20` |
| `weekWindow(NOW2, NOW2)` | 7 cols, first short `Mon`, Saturday (index 5) today, Sunday future, labels `Mon 14`, `Tue`, …, `Sat 19` |
| `weekWindow(D(2026,9,21,12), NOW2)` keys | `2026-10-19` … `2026-10-25`; `end` = Mon 26 Oct local midnight (hour 0, date 26) |
| `weekDays(NOW2)` | today last, first `day(-6)` |
| `groupByDay(water entries, NOW2)` subs | `['', '', 'today']` |
| `dateToIso('2026-10-31')` | `D(2026, 9, 31).toISOString()` = `2026-10-31T00:00:00.000Z` |
| `dateToIso('2026-1-31')`, `''`, `'2026-02-31x'` | nil |
| `isoToDate(D(2026,9,31) iso)`, `''`, `'x'` | `2026-10-31`, `''`, `''` |
| `dayStamp` `'2026-10-31'`, `' 2026-01-05 '`, `'0000-01-01'`, `'2026-02-31'`, `'31/10/2026'` (P9.2, Node) | `2026-10-31T12:00:00.000Z`, `2026-01-05T12:00:00.000Z`, `0000-01-01T12:00:00.000Z`, nil, nil |
| `stampDay` `'2026-10-31T12:00:00Z'`, `'2026-10-30T23:00:00.000Z'` (London), `'2026-02-31T12:00:00Z'`, `'nope'`, nil (P9.2, Node) | `2026-10-31`, `2026-10-30`, `2026-02-31`, `''`, `''` |
| `dayStamp` `'0000-02-29'`, `'9999-12-31'`, `'\u{FEFF}2026-10-31\u{3000}'`, `'1900-02-29'`, `'2026-13-01'`, `'+002026-10-31'`, `'2026-10-31T12:00:00.000Z'`, `'\u{85}2026-10-31'` (built at the merge of `42a9fe7`, Node 22) | `0000-02-29T12:00:00.000Z`, `9999-12-31T12:00:00.000Z`, `2026-10-31T12:00:00.000Z`, nil, nil, nil, nil, nil |
| `dayStamp(raw:)` nil, null, `true`, `0`, `20261031`, `{}`, `["2026-10-31"]`, `[" 2026-10-31 "]`, `[["2026-10-31"]]` (merge, Node 22) | nil × 6, then `2026-10-31T12:00:00.000Z` × 3 |
| `stampDay` in London / Kiritimati / Pago Pago / New York: `'2026-10-31T12:00:00.001Z'`, `'2026-10-31T00:00:00.000Z'`, `'2026-10-31T04:00:00.000Z'`, `'0050-06-15T12:00:00.000Z'`, `'0050-06-15T11:00:00.000Z'`, `' 2026-10-31T12:00:00.000Z'` (merge, Node 22) | `2026-10-31` / `2026-11-01` / `2026-10-31` / `2026-10-31`; `2026-10-31` / `2026-10-31` / `2026-10-30` / `2026-10-30`; `2026-10-31` / `2026-10-31` / `2026-10-30` / `2026-10-31`; `0050-06-15` each; `50-06-15` each (`isoToDate`'s unpadded year); `''` each |
| `stampDay(raw:)` nil, null, `false`, `0`, `{}`; `["2026-10-31T12:00:00.000Z"]` (merge, Node 22) | `''` each; `2026-10-31` |
| `stampDay` `'2026-02-30T00:00:00.000Z'`, `'2026-02-30'`, `'Oct 31 2026'`, `'2026-10'`; raw `1`, `[" 2026-10-31 "]` (merge; London; Swift differs, C-115, C-180) | Node `2026-03-02`, `2026-03-02`, `2026-10-31`, `2026-10-01`, `2001-01-01`, `2026-10-31`; Swift `''` each |
| `stampDay` `'0001-13-01'`, `'0001-01-00'`, `'\t2026-10-31'`, `'2026-10-31T12:00:00+0000'`, `'2026-10-31 12:00:00Z'`; raw `["2026-10-31",null]` (the merge's verification; London; Swift differs, C-115, C-180) | Node `2001-01-13`, `2000-01-01`, `2026-10-31`, `2026-10-31`, `2026-10-31`, `2026-10-31`; Swift `''` each |
| `stampDay` in Africa/Casablanca: `'2026-10-01T23:30:00.000Z'`, `'2026-09-19T23:30:00.000Z'`, `'2026-10-01T12:00:00.000Z'` (the merge's verification; zone data, 2.12.1) | `2026-10-01` with tzdata from 2026c (Node 22, 2026e), `2026-10-02` before it (Swift 6.4.1 on Linux, 2025b; unchecked where `TimeZone.timeZoneDataVersion` is empty); `2026-09-20`; `2026-10-01` |
| `check-goal-pace.mjs` 664 (P9.2, Node 22, London): `dayStamp` `'2026-12-31'`, `' 2026-01-05 '`; `'2026-02-30'`, `'2026-1-5'`, `'junk'`, `''`, nil | `2026-12-31T12:00:00.000Z`, `2026-01-05T12:00:00.000Z`; nil ×5 |
| 664: `stampDay` `'2026-12-31T12:00:00.000Z'`, `'2026-12-31T12:00:00Z'`, `'2026-06-29T23:00:00.000Z'`, `dateToIso('2026-12-31')`, `'2026-12-31T13:00:00.000Z'`; `''`, `'junk'`, nil, `raw: .null` | `2026-12-31`, `2026-12-31`, `2026-06-30`, `2026-12-31`, `2026-12-31`; `''` ×4 |
| 664: `stampDay(dayStamp(d))` for `2026-01-01`, `2026-03-29`, `2026-06-30`, `2026-10-25`, `2026-12-31` | each `d` (the days the clocks change included) |
| `plusDays(30, NOW2)`, `(0, NOW2)`, `(-1, '2026-03-01')` | `day(30)`, `day(0)`, `2026-02-28` |
| `weekdayName('2026-09-19')` | `Saturday` |
| `formatDurationPadded` 0, nil, 30, 60, 2700, 3600, 3960, 7200, 8100, 18300 | `0m`, `0m`, `30s`, `1m`, `45m`, `1h`, `1h 06m`, `2h`, `2h 15m`, `5h 05m` |
| `formatDuration(3960)` | `1h 6m` |
| `hoursMins` 0, 59, 2520, 3600, 5520, 86399, -5, nil | `0:00`, `0:01`, `0:42`, `1:00`, `1:32`, `24:00`, `0:00`, `0:00` |
| `hoursSpaced` 0, 59, 2520, 3600, 3660, 3959, 7200, nil | `0 min`, `1 min`, `42 min`, `1 h`, `1 h 01`, `1 h 06`, `2 h`, `0 min` |
| `clamp(5,0,10)`, `(-1,0,10)`, `(11,0,10)` | 5, 0, 10 |
| `snapToStep(13,5,0,100)`, `(0.123,0.01,0,1)`, `(150,10,0,100)`, `(-3,2,0,9)` | 15, 0.12, 100, 0 |
| `ratio(5,0,10)`, `pct`, `pctStr`; `ratio(5,5,5)`; `pctStr(20,0,10)` | 0.5, 50, `50%`; 0; `100%` |
| `initials` `''`, `'mira'`, `'Mira Okafor'`, `'@jonas.berg'`, `'a-b-c'`, nil | `?`, `MI`, `MO`, `JB`, `AB`, `?` |
| `initials` `'x😀'`, `'😀 Okafor'`, `'e\u0301mile'`, `'a \u0301b'` (built at K2.1, Node 22) | `X` (JS `'X\uD83D'`: the cut surrogate dropped, C-60), `O` (JS `'\uD83DO'`), `E\u0301`, `A\u0301` |
| `dateToIso('0000-01-01')`, `('0050-01-01')` (K2.1, Node) | `0000-01-01T00:01:15.000Z`, `0050-01-01T00:01:15.000Z` (year 50, not 1950) |
| `+002026-10` through `parseDayKey`'s ISO, `dayName`, `weekdayName`, `plusDays(1)`, `plusDays(-1)`, `routeDayWords(_, NOW)` (K2.1, Node) | `2026-09-30T23:00:00.000Z`, `Thu 1`, `Thursday`, `2026-10-02`, `2026-09-30`, `1 Oct` |
| `parseDayKey` `'+275760-09-13'`, `'+275760-09-14'`, `'-271821-04-20'`, `'-271821-04-19'`, `'2026-02-31'` (K2.1, Node) | `+275760-09-12T23:00:00.000Z`, nil, `-271821-04-20T00:01:15.000Z`, nil, 3 March 2026 |
| `dayName('2026-13-01')`, `weekdayName('2026-13-01')`, `plusDays(1, 'nope')` (K2.1, Node) | `undefined NaN`, `undefined` (Swift the word `"undefined"`), `NaN-NaN-NaN` |
| `plusDays(-100_010_000, D(2026,9,18,12))` (K2.1, Node) | `-271792-09-19` |
| `hmsToSeconds(hours: 'Infinity', minutes: '0')`, `(hours: '1e20')` (K2.1; JS `Infinity` and 3.6e23; `-Infinity` hours with `Infinity` minutes NaN) | 0, 0 |
| `elapsedSeconds(iso day 0 13:50, NOW2)` | 2520 |
| `armedClockTracker(trackers, running reading, nil)`; no running; + a second time tracker; that one as lastUri | reading; reading; nil; the second |
| `labelOf` `brick`, `' Slate '`, `'#3E6CA0'`, `'#888888'`, `{}`, `'grey'`, nil, `'moss'` (web D-37, Node 2026-12-28) | brick, slate, `#3E6CA0`, `#888888`, nil, nil, nil, moss |
| `labelOf` `#c0392b`, `#e67e22`, `#f1c40f`, `#27ae60`, `#8e44ad`, `#fff`, `#000`, `#a0522d`, `#abc`, `#7fff00`, `#ff00ff`, `#00ffff`, `#0000ff`, `Brick`, `' MOSS '`, `gray`, `#12345`, `3E6CA0`, `#3e6ca0ff`, `' #3e6ca0 '` (web D-37, Node 2026-12-28) | `#C0392B`, `#E67E22`, `#F1C40F`, `#27AE60`, `#8E44AD`, `#FFFFFF`, `#000000`, `#A0522D`, `#AABBCC`, `#7FFF00`, `#FF00FF`, `#00FFFF`, `#0000FF`, brick, moss, nil, nil, nil, nil, `#3E6CA0` |
| `LABEL_IDS` | `[brick, slate, mustard, moss, plum, kraft]`; `labelName('plum')` Plum, `(nil)` None, `('grey')` None, `('#C2267A')` `#C2267A`; `isCustomLabel('#C2267A')` true, `('brick')` and `(nil)` false |
| `clockText` 3130, 330, 3725, 3600, 59, 60, 36000, 59.6, 3599.5, `'90'` (scratch `vec1.mjs`; `check-workouts.mjs`) | `52:10`, `5:30`, `1:02:05`, `1:00:00`, `0:59`, `1:00`, `10:00:00`, `1:00`, `1:00:00`, `1:30` |
| `clockText` 0, -5, -1, NaN, nil | `''` each |
| `parseClock` `'52:10'`, `'5:30'`, `'1:02:05'`, `' 52:10 '`, `'60:00'`, `'00:30'`, `'1:2'`, `'10:5'`, `'1:02:5'`, `'2:3:4'` | 3130, 330, 3725, 3130, 3600, 30, 62, 605, 3725, 7384 |
| `parseClock` `'52'`, `'5'`, `'52.5'`, `'0.01'`, `'0.004'` (minutes) | 3120, 300, 3150, 1, 0 |
| `parseClock` `'0'`, `'0:00'`, `'5:75'`, `'1:60:00'`, `'1:00:60'`, `'100:00'`, `'5:30 /km'`, `'abc'`, `''`, nil | nil each |
| `routeDayWords(day, NOW)`: 18 Oct, 17, 16, 12, 11, 19, 25 Oct; `'2026-01-02'`; `'2025-12-30'`; `'nope'`; `''` (scratch `vec1.mjs`; `check-friends.mjs`) | `today`, `yesterday`, `Friday`, `Monday`, `11 Oct`, `19 Oct`, `25 Oct`; `2 Jan`; `30 Dec 2025`; `''`; `''` |
| `routeDayWords(day, D(2027, 0, 2, 9))`: `'2027-01-01'`, `'2026-12-31'`, `'2026-12-20'` | `yesterday`, `Thursday`, `20 Dec 2026` |
| `namesWords` `[]`, `['A']`, `['A','B']`, `['A','B','C']`, four, five, `[' A ', '', nil, 'B']`, nil (scratch `vec1.mjs`; `check-spaces.mjs`) | `''`, `A`, `A and B`, `A, B and C`, `A, B, C and 1 more`, `A, B, C and 2 more`, `A and B`, `''` |

### 5.13 Leveling (`LevelingTests`, `LevelTextTests`, `SchemesTests`)

| Call | Expected |
|---|---|
| `cumulativeXpForLevel` 1 to 7, 10, 15, 20, 30 | 0, 100, 300, 600, 1000, 1500, 2025, 3750, 7125, 11125, 21000 |
| `levelForXp` 0, 1, 99, 100, 101, 299, 300, 599, 600, 1499, 1500, 2024, 2025, 3749, 3750, 12345, 999999, -5, junk | 1, 1, 1, 2, 2, 2, 3, 3, 4, 5, 6, 6, 7, 9, 10, 21, 268, 1, 1 |
| `levelProgress(0)` | `{1, 0, 0, 100, 0, 100, 100, 0}` (level, xp, floor, ceil, into, span, toNext, pct) |
| `levelProgress(150)` | `{2, 150, 100, 300, 50, 200, 150, 0.25}` |
| `levelProgress(12345)` | `{21, 12345, 12000, 12900, 345, 900, 555, 0.38333333333333336}` |
| `titleForLevel` 1, 2, 3, 5, 6, 9, 10, 14, 15, 19, 20, 29, 30, 99 | Sprout, Sprout, Habitual, Habitual, Committed, Committed, Dedicated, Dedicated, Relentless, Relentless, Unstoppable, Unstoppable, Legendary, Legendary |
| `schemesUnlockedBetween(0,3)`, `(2,6)`, `(5,20)`, `(16,99)` | `[sunset]`, `[sunset, nebula]`, `[nebula, aurora, gold]`, `[]` |
| `nextSchemeUnlock` 1, 3, 9, 16 | sunset, nebula, aurora, nil |
| `titleUnlockedBetween(1,3)`, `(3,5)`, `(5,6)`, `(19,30)` | Habitual, nil, Committed, Legendary |
| badge thresholds `recruiter`, `evangelist`, `ambassador` | 1, 3, 10 (`test(referrals: n)` true, `n - 1` false) |
| `XP.referral` | 100 |
| deriveStats: two list entries the same day for one tracker | entries 1, activeDays 1 (per active day) |
| a `backfill: true` entry | no XP, no active day |
| an `auto` number entry | autoEntries 1 |
| entries under an unknown tracker URI | scored per entry (number) |
| a linked done milestone | milestones 0 |
| `deriveLeveling({ ...previewFixture, now: 2026-10-18T20:20 London })` (check-you's state, `en-GB`; web P21.4) | `xp 2870`, `stats.bestStreak 42`, `streakNow 42` (a weekly goal's six weeks, in days; the evening check-in's is 31), `journalDays 15`, `clockHours 28`, earned `firstSteps, onFire, unstoppable, centurion, collector, finisher, days10, dedicated, journal10, hours10, competitor` |
| the same with `now: D(2027, 2, 1, 12)` | `xp 2870` (XP never reads the clock), `bestStreak 42`, `streakNow 0` and the same badges: time takes none back |
| the same with `now: Invalid Date` | the real clock |
| `levelWords({9, 'Committed', {560, 900}})` | head `9 · Committed`, toNext `340 XP to 10`, left 340, pct 62 |
| `levelWords({7, 'Sapling', {240, 700}}).xp` | `240 of 700 XP to level 8` |
| `levelWords({1, '', {0, 100}}).head` | `1` |
| `levelWords({30, 'Legendary', {0, 0}})` | xp `''`, toNext `''`, pct 0 |
| `levelWords({12, 'Grove', {12500, 1200}})` | pct 100, left 0 |
| `levelWords({2, 'Sprout'})` | span 0 |
| `isSchemeUnlocked('sky')`, `('sunset', 2)`, `('sunset', 3)`, `('gold', 1, true)`, `('nope', 99)` | true, false, true, true, false |
| The preview fixture's local derivation (02-store / preview spec) | equals the AppView view's XP for the same records (`check-preview-social.mjs`: 2872 with the social variant) |
| `deriveStats` with folders `at://did:plc:me/app.ethogram.folder/a`, `…/b` and a group's descriptor at `at:space/did:plc:me/app.ethogram.group/3abc/did:plc:me/app.ethogram.folder/self` (scratch `vec3.mjs`) | `folders 3, groupNames 1` |
| a public-URI folder carrying a `space` field | `groupNames 1` |
| `computeXp({folders 3, groupNames 1})` | total 24; sources `[{folder, 'Areas', 2, 16}, {groupFolder, 'Circles you named', 1, 8, each 8}]` |
| `computeXp({folders 3, groupNames 9})`; `({folders 1, groupNames -2})` | `[{groupFolder, 'Circles you named', 3, 24, each 8}]` (clamped; no Areas row); `[{folder, 'Areas', 1, 8}]` |
| check-you's fixture: `stats.groupNames` | 0; 1 once a group's descriptor folder is appended, as check-you does (XP 2878) |
| a workout: four hand-logged rows over two days, one a backfill (`check-tracker-models.mjs`) | `entries 2, activeDays 2`; the same XP and sources as a plain form with those rows |
| imports (P8.6; scratch, the verification's `vC.mjs`): a workout with `auto` rows `a`, `b` on 17 Oct and `c` on 18 Oct, an `auto` + `backfill` row `d` on 1 Aug, and a hand-logged `e` on 18 Oct | `entries 1, autoEntries 2, activeDays 2, handDays 1, autoDays 1`, xp 50; sources `[{day, 'Days logged', 1, 20}, {auto, 'Auto-tracked', 1, 10}, {tracker, 'Trackers', 1, 20, each 20}]` (18 Oct counts as by hand) |
| web D-46: a day's trackers, late logs, weeks, steps, caps (`check-leveling`) | `LevelingTests`, over the same cases |
| web P21.3: a goal alone; a checkpoint, then a goal the same month and a checkpoint the next; five trackers with a goal, a checkpoint, a goal and two checkpoints in one month | 100; 125 (`goalsReached 1, checkpointsReached 2, scoredCheckpoints 1`); 225, `{checkpoint, 1, 25, each 25, of 3}` |
| web P21.4: a weekly streak goal kept 1, 2 and 5 weeks; a monthly one 1 and 3 months; a daily one 9 days | 1, 14, 35; 1, 90; 9 (`bestStreak`, and `streakNow` unless it is archived) |
| `checkinXp`: a goal of 3 reached by the evening's answer, the day's second tracker (20 for the first) | 110; the same with the first tracker's earlier log among the answers; 30 with no `since` and both; 120 with the day's other log made after `until`, 110 with no `until`; 0 with no answers |

### 5.14 Goal form and goal words (`GoalFormTests`, `GoalTextTests`)

`ctxN = {reach, number, value, scale 1}`; `ctxT = {reach, time, clock, 0}`;
`ctxS = {streak, number, toggle, 0}`; `ctxL = {limit, number, counter, 0}`;
`ctxR = {range, number, rating, 0, bounds 1..5}`; `ctxC = {reach, list,
note, 0}`; `ctxD = {reach, dataset, form, scale 1, basis field, bindKey weight}`.

| Call | Expected |
|---|---|
| `goalFormFrom(nil, ctxN)` | targetValue `''`, aggregation `latest`, sumPeriod `all`, direction `increase`, deadline `''` |
| `goalFromForm({…, targetValue '20', sum, sumPeriod week}, ctxN)` | `{type reach, aggregation sum, direction increase, targetValue 200, period week, scope current}` |
| same with sumPeriod all | `{reach, sum, increase, 200}` |
| `targetValue '5.5', mean, period rolling, rollingWindowDays '0'` | `{reach, mean, increase, 55, scope current, period rolling, rollingWindowDays 7}` |
| startValue `'95.5'` decrease target 80 | startValue 955; a blank start value → no key |
| deadline `'2026-10-31'` (a latest reach, which builds over time) | `2026-10-31T12:00:00.000Z` (its noon UTC, P9.2: the same day in every zone); `'31/10/2026'` → no key |
| P9.2 (`check-goal-pace.mjs`, `ctx0 = {reach, number, value, scale 0}`, `NOW` 2026-12-17 noon UTC): `goalFormFrom` of the books goal (sum 24, deadline 31 Dec, start 1 Jan, checkpoints 10 on 30 Jun and 20 "Almost there"; its dates local midnights through `dateToIso`) | deadline `2026-12-31`, startDate `2026-01-01`, rows `[10, 2026-06-30, ''], [20, '', Almost there]`; `formBuilds` true; back through `goalFromForm(form, ctx0, goal)` the same stored deadline, start and checkpoints (a day left as read keeps its string) |
| the same with no deadline, checkpoints 15 on 1 Aug named 80 × `x`, a blank, 5 named ` First ` | no deadline; checkpoints `[{5, First}, {15, 2026-08-01T12:00:00.000Z, 60 × x}]`; startDate kept; no deadline and no checkpoints → no startDate |
| the same with sumPeriod week | `formBuilds` false; no deadline, checkpoints or startDate |
| latest decrease 70, checkpoints 78, 74, 80; a list count 30 with checkpoint `'10.7'`; a counter's latest reach with a deadline | checkpoints 80, 78, 74; `[{value 10}]`; no deadline |
| `checkpointIssues` (target 24, deadline 31 Dec, start 1 Jan: 24; 10 on 2 Jan 2027; 12 on 1 Dec; blank) | `past, late, '', ''`; no start (a new plan starts today, `NOW`) with 12 on 1 Dec → `early`; 12 on 1 Jun then 10 on 1 Aug with detail → `{''}, {order, prior 12}` |
| `nextCheckpoint` (target 24 with none; with 12; decrease 70 from start 80) | `'12'`, `'18'`, `'75'` |
| a measured goal (metres at 3, pinned mi): checkpoint 123456789 untouched; typed `'100'` | stays 123456789; 160934400 (±1) |
| `goalFormFrom(reading goal 1800, ctxT)` | targetHours `0`, targetMinutes `30` |
| hours 2 minutes 15 → targetValue; as a limit hours 1 minutes 6 | 8100; 3960 |
| `goalFormDuration({1, 6})` | `That is 1h 06m.` |
| fresh streak round trip | `{streak, cadence {daily}}` |
| `{weekly, '3', rate '150'}` | `{streak, cadence {weekly, timesPerPeriod 3, rate 100}}` |
| `{daily, '0', '-5'}` | `{streak, cadence {daily}}` |
| limit target '2' | `{limit, targetValue 2, direction decrease, cadence {daily}}` |
| rating range form | min `1`, max `5`; rating reach form → targetValue `5`, aggregation `mean` |
| `{min '6.5', max '9'}` range value scale 1 | `{range, min 65, max 90}` |
| list reach `'12.7'` | `{reach, basis count, targetValue 12}` |
| dataset field reach `'100'` latest | `{reach, basis field, key weight, aggregation latest, direction increase, targetValue 1000}` |
| round trips (run goal; sum week current; mean month overall decrease; latest with deadline and start 10; reading; weekly ×3 80%; coffee limit; range 2..4 rating; list count 12) | `goalFromForm(goalFormFrom(g)) ≅ g` (trackerSettings.goalEquals; `GoalFormTests` compares with the goal Node writes, since `goalEquals` is 05's `TrackerSettings.goalEquals`, 05 §2.4, its rows in 05 §5.6) |
| a goal of another kind | the form starts fresh (frequency daily) |
| `reachAggFor(number, rating)`, `(list, note)`, `(number, x)` | `[latest, mean]`, `[count]`, `[latest, sum, mean]` |
| `defaultAgg(number, rating, bounds)`, `(number, value)`, `(time, clock)` | mean, latest, sum |
| `goalKindsFor(project)`, `(list, note)` | `[]`, `none,streak,reach` |
| `resolveBinding({field weight}, fields)`; count; `{}` | `{field, weight, 1, kg}`; `{count, nil, 0, rows}`; nil |
| `bindingOptions(fields + toggle ok, rollups, reach)` ids | `count::, field:reps, field:weight, field:ok, rollup:volume`; a limit's first is `field:reps` |
| `bindingId({count})`, `({rollup volume})`, nil | `count::`, `rollup:volume`, `''` |
| `goalContext(dataset reach scale 3, binding field weight 1 kg)` | needsBinding, scale 1, unit kg, basis field, bindKey weight; signature `reach\|field\|weight\|1` |
| rating context bounds | `{1, 5}`, needsBinding false; dataset streak needsBinding false |
| `goalTargetSpan({'20'}, ctxN)`, `({''}, ctxC)`, `({'3'}, ctxR)` | `{0, 400}`, `{0, 100}`, `{1, 5}` |
| `goalFormPace({'20', sum, week}, ctxN + unit km)`, sumPeriod all | `That is 2.9 km a day.`, `''` |
| `GOAL_KIND_WORDS.streak.long`, `.none.blurb` | `Do it often`, `Just keep a record` |
| `goalLine({reach 5, deadline local 31 Oct}, 0)` | `reach 5 by 2026-10-31` |
| `goalLine(reading goal, 0, time)` | `reach 30m sum` |
| `goalLine({limit 8100 daily}, 0, time)` | `limit 2h 15m daily` |
| `goalClause(reading)`, `(run)`, floss weekly ×3, `(coffee)`, `(sleep)` | `goal 30m a day`, `goal 20 km a week`, `goal 3 times a week`, `goal under 2 a day`, `goal 7 h to 9 h` |
| `specLine(reading)`, `(meals)`, `(run, goal: false)`, nil | `Time · a timer · goal 30m a day`, `List · pick a word · Pasta, Curry, Soup and 2 more`, `Number · an amount · km`, `''` |
| `runOut('', NOW2)`, `('x', NOW2)` | `''` |
| `goalWords(run, nil)` | `No goal, just a record` |
| `goalWords(run, {reach sum week 200})` | `Reach 20 km · in total · every week` |
| `goalWords(floss, {streak weekly ×3 rate 80})` | `Streak · 3 times a week · 80% forgiving` |
| `goalWords(reading, {limit 7200 daily})` | `Under 2h a day` |
| `goalWords(run, {reach latest 650 decrease deadline})` | `Down to 65 km · latest · by Oct 31` (en-US; P9.2: `goalPace.dayText` at the real clock, which the bench compares with `dates.shortDate`: the same only while it is 2026, so `check-tracker-models.mjs` line 866 fails from 1 January 2027, as `check-goal-pace.mjs` lines 383, 385 and 386 do, `md(2026, 12, 31)` with no year; a web fault for the owner, README S0.9. Pin the test's `now` in 2026) |

Measured goal forms and words (P8.1; scratch `vec2.mjs` and `vec3.mjs` at
ddecb23). `ctxM` = `goalContext({reach, number, value, scale 3, unit 'm',
spec: {value, distance, m, 3}})`; `RUN_GOAL` = reach sum 20000000 week
current; the viewer is the owner's.

| Call | metric | imperial |
|---|---|---|
| `ctxM`: `unit, scale, measured, figure, step, decimals` | `km, 3, true, {}, 0.1, 2` | `mi, 3, true, {}, 0.1, 2` |
| a streak context over the same spec | `unit 'm', measured false, figure nil`; signature `streak\|\|\|3` | the same |
| `goalFormFrom(RUN_GOAL, ctxM)`: `targetValue`, `sumPeriod` | `'20'`, `week` | `'12.427423844746679'`, `week` |
| `goalFromForm(that form, ctxM, RUN_GOAL)`; without `prev` | `RUN_GOAL` (targetValue 20000000); 20000000 | the same |
| typed `'15'` | 15000000 | 24140160 |
| `goalFormSignature(ctxM)` | `reach\|\|\|3\|km` | `reach\|\|\|3\|mi` |
| `goalFormPace(form, ctxM)` | `That is 2.86 km a day.` | `That is 1.78 mi a day.` |
| limit 10000000: form `targetValue` | `'10'` | `'6.2137119223733395'` |
| range 5000000..7000000: form `[min, max]`; back | `['5', '7']`; `{range, min 5000000, max 7000000}` | `['3.1068559611866697', '4.349598345661338']`; the same |
| spec pinned `mi`, owner on metric | unit `mi`, form `'12.427423844746679'`, signature `…\|mi`, pace `That is 1.78 mi a day.`, unchanged → 20000000 | |
| free text (no `spec`), km, scale 1, target 200 | measured false, unit `km`, form `'20'`, signature `reach\|\|\|1`, pace `That is 2.9 km a day.` | |
| `goalClause(mRun)` (5.8's) | `goal 20 km a week` | `goal 12.43 mi a week` |
| `goalWords(mRun)` | `Reach 20 km · in total · every week` | `Reach 12.43 mi · in total · every week` |
| `specLine(mRun, goal: false)` | `Number · an amount · km` | `Number · an amount · mi` |
| free-text Run on imperial: `goalClause`, `specLine(goal: false)` | | `goal 20 km a week`, `Number · an amount · km` (untouched) |

Lifts (`vec3.mjs`): fields `sets`, `reps` (scale 0), `weight` (mass, g,
scale 1), `note` (text); rollups `volume` = `sets * reps * weight` (mass, g)
and `reps2` = `reps * 2`.

| Call | metric | imperial |
|---|---|---|
| `bindingOptions(fields, rollups, reach)` | `count:: 'Row count' rows`; `field:sets` `''`; `field:reps` `''`; `field:weight` scale 1, unit `kg`, figure `{field: 'weight'}`; `rollup:volume` scale 0, unit `kg`, figure `{field: {rollup: 'volume'}}`; `rollup:reps2` unit `''`, no `figure` key | weight and volume unit `lb` |
| `resolveBinding({field weight})`; `({rollup volume})`; `({count})` | `{field, weight, 1, kg, figure}`; `{rollup, volume, 0, kg, figure}`; `{count, nil, 0, rows}` | `lb`, `lb`, `rows` |
| a context bound to `weight`: `unit, scale, measured, figure, step, decimals` | `kg, 1, true, {field: 'weight'}, 0.1, 1` | `lb`, otherwise the same |
| goal reach field weight 1000000: form `targetValue`, back, signature | `'100'`, 1000000, `reach\|field\|weight\|1\|kg` | `'220.46226218487757'`, 1000000, `…\|lb` |

Workouts (`vec3.mjs`): fields `distance` (distance, m, scale 3), `moving`
(duration, s), `hr` (bpm); the tracker `{entryMode 'workout', sport}`.

| Call | metric | imperial |
|---|---|---|
| `bindingOptions(fields, [a rollup], reach, run)` | `count:: 'Runs' runs`; `field:distance` unit `km` with figure; `field:moving` unit `s`; `field:hr` unit `bpm`; no rollup (a workout has no totals) | distance unit `mi` |
| `bindingOptions(…, limit, run)` ids | `field:distance, field:moving, field:hr` | the same |
| swim: `resolveBinding({count})`; `({field distance})` | `{count, nil, 0, swims}`; unit `m` with figure | `swims`; unit `yd` |
| sport `'skate'`: `resolveBinding({count})`; the first option | unit `workouts`; `{count::, 'Workouts', workouts}` | the same |

P9.2's goal words (`check-goal-pace.mjs` 382 and 469's lines through
`goalClause` and `goalWords`; scratch `vec3.mjs` and `vec5.mjs`, Node 22,
London, en-US, the real clock pinned at `NOW` = 2026-12-17 12:00 UTC;
Swift passes `now: NOW`). 5.8's `numberTracker`, `booksGoal` and
`journalOf`; `kg` = `numberTracker({ reach, latest, decrease, 750,
deadline: dayStamp('2026-12-31') }, { unit: 'kg', scale: 1 })`; `notes`
= `journalOf({ reach, basis: 'count', 30, deadline Dec 31 })`; `games` = a
game with `{ reach, basis: 'count', 30 }`.

| Call | Expected |
|---|---|
| `goalClause` of Books (`booksGoal()`); with no deadline; `journalOf({ reach, count, 30, deadline: dateToIso('2026-12-31') })`; `numberTracker({ reach, sum, 20, scope current, period week, deadline })`; `kg` | `goal 24 books in all by Dec 31`; `goal 24 books in all`; `goal 30 notes in all by Dec 31`; `goal 20 books a week`; `goal 75 kg by Dec 31` |
| `goalClause` of `booksGoal({ countFrom: 'start' })`; the same with no deadline; `journalOf({ reach, count, 30, countFrom: 'start', startDate: dayStamp('2026-11-01'), deadline: dayStamp('2026-12-31') })`; that journal with no deadline | `goal 24 books from Jan 1 to Dec 31`; `goal 24 books since Jan 1`; `goal 30 notes from Nov 1 to Dec 31`; `goal 30 notes since Nov 1` |
| `specLine` of that journal (with its deadline) | `List · a line · goal 30 notes from Nov 1 to Dec 31` |
| `goalWords` of Books; `booksGoal({ countFrom: 'start' })`; the journal counting from Nov 1 with its deadline; `kg` | `Reach 24 books · in total · by Dec 31`; `Reach 24 books · in total · from Jan 1 · by Dec 31`; `Reach 30 items · from Nov 1 · by Dec 31`; `Down to 75 kg · latest · by Dec 31` |
| `goalSpan(books, g, agg: 'sum', now: NOW)` for `booksGoal()`; `countFrom 'start'`; `countFrom 'start'` with no deadline; no deadline (checkpoints only); `booksGoal()` at `now` 2027-01-05 12:00 UTC; a week's total with a deadline | `by Dec 31`; `from Jan 1 to Dec 31`; `since Jan 1`; `''`; `by Dec 31, 2026`; `''` |
| `countNouns` of `notes`; `games`; a choice list; a composer list; a dataset; a workout `run`; a number tracker | `(note, notes)`; `(match, matches)`; `(pick, picks)`; `(entry, entries)`; `(row, rows)`; `(run, runs)`; `(entry, entries)` |
| `countText` (24, notes); (1, games); (2.7, notes); (-3, notes); (1234, notes) | `24 notes`; `1 match`; `2 notes`; `0 notes`; `1,234 notes` |

`check-tracker-form.mjs` 2022, 2066, 2085 (P9.2, P9.3; scratch `vec2.mjs`,
Node 22, London; `NOW_P` = 2026-12-17 12:00 UTC). A goal's JSON keys are
listed in order where the bench checks the order: the web's in-memory
order, which no record keeps (2.9); `GoalFormTests` compares by value.

| Call (2022: a reach keeps what the form doesn't edit) | Expected |
|---|---|
| counter context (`glasses`, scale 0); `water` = `{ reach, latest, increase, 8, cadence: { frequency: 'daily' } }`: `goalFormFrom(water).reachKept` | `{ aggregation: 'latest', sumPeriod: 'all', period: 'all', cadence: { frequency: 'daily' }, latestPeriod: '' }` |
| `goalFromForm(form, ctx, prev: water)`; `goalEquals(water, it)` | `water`; true (the second 05's, below) |
| targetValue `'10'` | `{ type, aggregation, direction, targetValue: 10, cadence }` (that key order) |
| aggregation `sum` | `{ reach, sum, increase, 8 }` (no cadence) |
| `formBuilds(form)`; deadline `'2026-12-31'` and a checkpoint `'4'` typed | false; `water` (no deadline, no checkpoints, the cadence kept) |
| `goalEquals(water, water without cadence)` (05's `TrackerSettings.goalEquals`, 05 §2.4, its rows in 05 §5.6; not `GoalFormTests`') | false |
| `run` = `{ reach, sum, increase, 200, cadence: { frequency: 'weekly' } }` (km, scale 1): `[sumPeriod, targetValue, reachKept]` | `['all', '20', { sum, all, all, { weekly }, '' }]` |
| back; sumPeriod `week`; aggregation `latest`; `mean` | `run`; `{ reach, sum, increase, 200, period: 'week', scope: 'current' }`; `{ reach, latest, increase, 200 }`; `{ reach, mean, increase, 200, scope: 'current', period: 'week' }` |
| `goalEquals(run, run without cadence)` (05's, as above) | true (a total's cadence is no difference) |
| `{ reach, latest, increase, 800, period: 'day' }` (kg, scale 1): back; aggregation `sum` | itself; `{ reach, sum, increase, 800 }` |
| `goalFormFrom({ reach, sum, 200 })`.reachKept; a count `{ reach, count, 30, cadence weekly }` through the list context and back | nil; `{ reach, basis: 'count', targetValue: 30 }` |

| Call (2066: a time tracker's checkpoints in hours) | Expected |
|---|---|
| time context; `goal` = `{ reach, sum, increase, 360000, deadline: dayStamp('2026-12-31'), startDate: dayStamp('2026-01-01'), checkpoints: [{ 90000, dayStamp('2026-03-31') }, { 180000, name: 'Halfway' }] }`: `[targetHours, targetMinutes, sumPeriod, rows (value, date, name)]` | `['100', '0', 'all', [['25', '2026-03-31', ''], ['50', '', 'Halfway']]]` |
| `formBuilds`; back | true; `{ type, aggregation, direction, targetValue: 360000, deadline: '2026-12-31T12:00:00.000Z', checkpoints: [{ 90000, '2026-03-31T12:00:00.000Z' }, { 180000, 'Halfway' }], startDate: '2026-01-01T12:00:00.000Z' }` (the same goal) |
| the first row typed `'37.5'`, plus rows `''` and `'x'` | checkpoints `[{ 135000, '2026-03-31T12:00:00.000Z' }, { 180000, name: 'Halfway' }]` |
| `checkpointIssues` with rows `'100'`, `'50'`; target 100 h 30 min with rows `'100.25'`, `'100.5'` | `['past', '']`; `['', 'past']` |
| `nextCheckpoint` after `'50'`; with none and `current: 84` | `'75'`; `'92'` |
| `formBuilds` of a week's 36000; a fresh time form `[sumPeriod, formBuilds]` | false; `['week', false]` |

| Call (2085: Counts, From a date) | Expected |
|---|---|
| books context (scale 0); `books` = `{ reach, sum, increase, 24, deadline: dayStamp('2026-12-31'), startDate: dayStamp('2026-01-01'), countFrom: 'start' }`: `[countFrom, formCanCountFrom, formCountsFrom]` | `['start', true, true]` |
| back | `{ type, aggregation, direction, targetValue: 24, deadline: '2026-12-31T12:00:00.000Z', countFrom: 'start', startDate: '2026-01-01T12:00:00.000Z' }` |
| countFrom `'all'`; the goal without countFrom, read | `{ …, targetValue: 24, deadline, startDate }` (no countFrom); `'all'` |
| sumPeriod `week`: `[canCountFrom, countsFrom, saved]` | `[false, false, { reach, sum, increase, 24, period: 'week', scope: 'current' }]` |
| aggregation `latest`: `[formBuilds, canCountFrom, countsFrom, saved]` | `[true, false, false, { reach, latest, increase, 24, deadline, startDate }]` |
| kg (scale 1) `{ reach, latest, decrease, 700, countFrom: 'start' }`: `[countFrom, countsFrom, saved]` | `['start', false, { reach, latest, decrease, 700 }]` |
| list count `{ reach, count, 30, countFrom: 'start', startDate: dayStamp('2026-11-01') }`: `[canCountFrom, countsFrom, back, back with countFrom 'all']` | `[true, true, { reach, basis: 'count', targetValue: 30, countFrom: 'start', startDate: '2026-11-01T12:00:00.000Z' }, { reach, basis: 'count', targetValue: 30 }]` |
| a fresh books form, sum, `'12'`, countFrom `'start'`, startDate `'2026-12-17'`: `[canCountFrom, saved]` | `[true, { reach, sum, increase, 12, countFrom: 'start', startDate: '2026-12-17T12:00:00.000Z' }]` |
| a fresh time form, sumPeriod `all`, sum: `formCanCountFrom` | true |
| `formStartDay({ startDate: '2026-03-01', planned: true }, NOW_P)`; `({ planned: true })`; `({})` | `2026-03-01`; `''`; `2026-12-17` |

Odd and outsized input (K2.2 wave 3: `GoalFormTests`, `GoalTextTests`; the
JS computed with Node 22, London, en-US, scratch f04 `v1.mjs` and
`v2.mjs`):

| Call | Expected |
|---|---|
| `goalWords` and `goalUnit` of a number tracker measuring distance (`m`, scale 3) with `{ reach, basis: 'count', 20 }` | metric `Reach 20 km`, `km`; imperial `Reach 20 mi`, `mi` (the JS's too; 2.10.5) |
| `specLine` of a game whose `inputMethod` is `'ΣΑΣ'` | `Game · σας` (Final_Sigma; 2.10.4) |
| `goalFormSignature` of a reach bound to field `w` stored at scale 2.5; at `'2'` | JS `reach\|field\|w\|2.5`, `reach\|field\|w\|2`; Swift `reach\|field\|w\|2`, `reach\|field\|w\|0` (2.9) |
| `bindingId` of a field binding whose key is null | JS `field:null`; Swift `field:undefined` (accepted, display-only; 2.9) |
| `goalTargetSpan` at scale 3 of `'1e21'`, `'1e300'`, `'Infinity'` | JS `max` `2e+24`, `2e+303`, `Infinity`; Swift `Int.max` ×3 (2.9) |
| `goalFromForm({ sum, targetValue '1e22' })` at scale 3 | `targetValue` `1e+25` (a `.double` in Swift) |
| `goalFormFrom` of a count goal (target 12.5) whose checkpoints are `null`, `5`, `{value: null}`, `{value: ''}`, `{value: '12'}`, `{value: 'x'}`, `{value: 3.9, name: 7}`, `[1]`; back with `prev` | targetValue `'12.5'`; rows (value, stored) `('0', 0)`, `('0', 0)`, `('12', 12)`, `('3', 3.9)`; `{ reach, basis: 'count', targetValue: 12, checkpoints: [0, 0, 3.9, 12] }` |

### 5.15 Pace, time tracking, time entry (`PaceTests`, `TimeTrackingTests`, `TimeEntryTests`)

`NOW = D(2026, 9, 18, 20, 20)`; `at(off, h, m) = D(2026, 9, 18 - off, h, m)`;
sessions `session(rkey, start, minutes, choice, note)` (value seconds, date =
local day of start).

| Call | Expected |
|---|---|
| `weekByCategory([a Mon 21:05 40m Fiction, b Wed 12:40 55m Non-fiction, c today 12:35 29m Non-fiction, d last week 90m Fiction, e Sat 09:00 10m none], NOW)` | labels `[Non-fiction, Fiction, No category]`; displays `1h 24m`, `40m` |
| running Fiction 42 min on `at://t` | Fiction 82 min; another tracker → 40 min; a clock started 9 days ago → `[]` |
| `todaySessions([b 17:30 37m Fiction Bus, a 12:35 29m Non-fiction, z yesterday])` | 2 rows; first title `12:35 to 13:04`, value `29m`, label `the 12:35 session`; second subtitle `Fiction · Bus` |
| `clockModel(running 66 min ago Fiction on Reading, {trackerUri})` | name Reading, seconds 3960, mine, known, since `19:14` |
| `clockModel(nil)`; unknown tracker | nil; known false |
| `stopWords(3965, 'Reading')`, `(2520)` | `Logged 1h 06m of Reading`, `Logged 42m` |
| `categoryChoices(['Fiction'], 'Old')` values | `['Old', 'Fiction', '']` |
| `startCategory(['A','B'], last B)`, `last Gone`, `picked ''`, `picked B last A`, `([], {})` | B, A, `''`, B, `''` |
| `conflictChoice({at://r, 19:05, [x 19:40 35m, y 19:52 47m]})` | startText `19:05`, 2 options, `Stopped at 19:40`, second description `47m`, `dropFor('y') == ['x']`, text contains `two devices` |
| `categoryIssues(['Fiction', '', 'fiction', 'x' × 41])` | `''`, `Name it, or remove it.`, `fiction is there already.`, `Up to 40 characters.` |
| rename / remove (index 1 of A, B, C) / restore / restore with `b` present / move / move past the end | `['A','C']`; `{['A','C'], B, 1}`; `['A','B','C']`; unchanged; `['B','A','C']`; unchanged |
| `canAddCategory(63 items)`, `(64)` | true, false |
| `liveConflicts(stored [{at://r, start}], at://r, [x, y])` | one conflict with 2 sessions; with only y → `[]`; nothing stored → `[]`; another tracker → `[]` |
| `segmentsFit(358, [56, 85, 90])`, `(358, [56, 85, 125, 90])`, `(800, five 40s)`, `(0, [40])`, `(358, [])` | true, false, false, false, false |
| `fmtMin(0)`, `(450)`, `(1440)`, `(-30)` | `00:00`, `07:30`, `00:00`, `23:30` |
| `parseMin` `7:30`, `07:30`, `730`, `7h30`, `7`, `24`, `7:61`, `x`, `''`, `99:00` | 450, 450, 450, 450, 420, 1440, nil, nil, nil, 1440 |
| `spanMinutes(1380, 60)`, `crossesMidnight(1380, 60)`, `(60, 120)`, `spanMinutes(60, 60)` | 120, true, false, 0 |
| `dayBefore('2026-03-01')`, `('2026-10-26')` | `2026-02-28`, `2026-10-25` |
| `seedFor(nil, day 0, NOW2)` | `{date day 0, 842, 872, '', ''}` (14:02 to 14:32) |
| `seedFor(reading 1500 Fiction 07:20, …)` | startMin 440, endMin 465, category Fiction |
| `timeLocked(true,false)`, `(true,true)`, `(false,false)` | true, false, false |
| `canSaveSession({day, 60, 60})`, with locked | false, true |
| `sessionTimes('2026-09-19', 1380, 0)` | 3600 s, start `D(2026,8,19,23,0)`, end `D(2026,8,20,0,0)` |
| `sessionTimes('nope', 0, 10)` | nil |
| `categoryOptions(['A','B'], 'Old')`, `(['A'], 'A')` | `['Old','A','B']`, `['A']` |
| `daysBetween`, `projectPace` | as 2.15 (no bench; P9.2 removed `targetPace` and its straight-line case: a goal's pace is `goalPace.js`, §2.21, §5.20) |
| `projectPace` with a start or finish-by stored as `'junk'` (computed, f04 `v1.mjs`) | JS `{ hasPace: true, onPace: false, expectedPct: NaN }` (`paceLine`: `''` in both since 25 December 2026); Swift: the caller's parse gives nil, so `{ hasPace: false, onPace: nil, expectedPct: nil }` (`PaceTests`' `projectPaceNeedsBothDates`; 2.15) |

### 5.16 Dataset (`DatasetTests`)

| Call | Expected |
|---|---|
| `draftToFields(strength fields, {lift ' Squat ', reps '5', weight '82.5'})` | `[{lift, text Squat}, {reps, value 5}, {weight, value 825}]`, no top-level value |
| `missingRequired(fields, {lift Chin-up, reps 8, weight ''})` | `[{weight, Weight}]`; a complete row → `[]`; a required toggle → `[]` |
| `rowRollup(chin-up row (no weight), volume ast)` | nil |
| `rowRollup` over `{x 2}`: `y + x`; `constructor + x`; `__proto__ + x` with a `__proto__` field of 5; `toString + x` with a `toString` field of 3 (Node 22) | nil; nil (JS 2, C-179); nil (JS 2, C-179); 5 |
| `rollupAstsFor([{a, expr 5}, {b, expr null}, {c, 'x*2'}], [x])` (Node 22) | asts `num 5`, nil, `x * 2` |
| `bestByName(fields, rows)[0]` | starts with `Squat 80 kg` |
| `serializeFields(rows a..h)` | `[{exercise, Exercise, text}, {sets, Sets, number, scale 0}, {weight, Weight, number, required, unit kg, scale 6}, {feel, Feel, rating, min 0, max 10, labels ['ok','']}, {where, Where, choice, vocabulary ['Gym','Home']}, {sets_2, Sets, number, scale 0}, {f7, '!!!', toggle}]` |
| `numericFieldKeys(rows)` | `['sets','weight','feel','sets_2','f7']` |
| `serializeFields(fieldsToRows(ser))` | `ser` (round trip); first id `id1`; `rating.min` 0 for feel |
| `serializeRollups(rollupsToRows([{v, Volume, 'sets * weight'}]), [sets, weight])` | `[{v, expr 'sets * weight', label Volume}]` |
| bad / empty expressions | nil |
| label `Total load` expr `' sets * weight '` | `[{total_load, 'sets * weight', 'Total load'}]` |
| `isValidExpr('reps * weight')`, `''`, `'reps +'` | true, false, false |
| `slug('  Rep Max (kg) ')`, `slug('x' × 80).count` | `rep_max_kg`, 64 |
| `newField('z1')` key order | `id, key, label, type, unit, scale, rating, vocabulary, required` |
| `detailOf({number, kg, scale 1, required})`, `({choice, ['a','']})`, `({text})` | `kg · step 0.1 · required`, `1 choice · optional`, `Free words, never charted · optional` |
| `ratingOptions({1..3, labels ['low']})`, `({0..100}).count` | `[{1 low}, {2 2}, {3 3}]`, 20 |
| `SELECT_AT`, `FIELD_TYPES.count`, `FIELD_TYPES[5].label` | 12, 6, `Yes or no` |
| `headlineMeasure(fields, rollups)` | rollup `volume`; without rollups field `reps`; only a toggle → nil |
| `weeklyVolume(rows, week keys, volume, scales)` | rows `[(day -4, 625), (day -2, 350)]`, total 975, prev 375, first pct 100; empty → nil |
| `lastSession(rows)` | date day -2, rows Bench then Chin-up |
| `tableLayout(fields, measure)` | namer lift, 2 cols, asTable; five fields → not a table |
| `check-tracker-form.mjs`: `serializeRollups(rollupsToRows(r))` keeps a stored unit and scale | |

Phase 8 (from `check-tracker-models.mjs` and `check-checkin-flow.mjs` at
ddecb23; each block pins 07's viewer). `cols` = lift (text), sets (number),
reps (number, scale 0), weight (number, mass, g, scale 1), dist (number,
distance), temp (no type, temperature), mins (duration, mass).

| Call | Expected |
|---|---|
| `inferRollupDimension(e, cols)`: `reps * weight`, `sets * reps * weight`, `weight`, `2 * weight`, `-weight`, `weight / 2`, `(reps + 1) * weight` | `mass` each |
| `weight / reps`, `reps / weight`, `weight + 5`, `weight - reps`, `weight * dist`, `weight * weight`, `reps * sets`, `temp * 2`, `mins * 2`, `reps *`, `''`, `nope * weight`; `('reps * weight', [])` | nil each |
| draft rows keyed by their names (`{key '', label 'Reps'}`, `{key '', label 'Weight', dimension mass}`): `reps * weight` | `mass` |
| `serializeFields([weight row: dimension mass, unitPick P, unit 'kg', scale 3, required], system S)` for (metric, kg), (imperial, lb) | `[{key weight, label Weight, type number, required true, dimension mass, unit g, scale 1}]` |
| the same for (metric, lb), (imperial, kg), (metric, oz) | plus `unitOverride` `lb` / `kg` / `oz` |
| `fieldsToRows(that, makeId, system S)[0]` | `dimension mass, unitPick P, unit '', scale decimalsFor(P)`; `serializeFields` of it gives the fields back |
| `fieldsToRows([{w, number, mass, g, 1}])` with no system: viewer imperial / metric | `unitPick` `lb` / `kg` |
| a free-text column's row | keys exactly `id, key, label, type, unit, scale, rating, vocabulary, required` |
| `serializeFields`: dimension `area` (unit m2, scale 0); a duration row with dimension mass | free text `{…, unit m2, scale 0}`; `{key weight, label Weight, type duration, required, scale 0}` (no measure) |
| `detailOf` measured: lb required; km optional; free-text kg scale 1 required | `lb · required`; `km · optional`; `kg · step 0.1 · required` |
| `serializeFields(rows, withVisibility: true)`: Distance (km 1, `public`), Heart rate (bpm, required, `private`), Calories (kcal, `unlisted`), Feel (rating 1..5, `'secret'`), Where (choice Road, `private`) | `[{distance, Distance, number, unit km, scale 1}, {heart_rate, Heart rate, number, required, unit bpm, scale 0, visibility private}, {calories, Calories, number, unit kcal, scale 0, visibility unlisted}, {feel, Feel, rating, min 1, max 5}, {where, Where, choice, vocabulary [Road], visibility private}]` |
| the same rows without the option | no column has `visibility` |
| a measured private column with the option | `dimension mass` …, `visibility` the last key |
| `fieldsToRows` of the `withVisibility` fields | rows 2, 3 and 5 carry `visibility` (`private`, `unlisted`, `private`); back to the same fields; a stored `'public'` or `'nope'` adds no key |
| `serializeRollups([{Volume, 'reps * weight', kg, 2}, {Odd, 'weight + 5', kg}], [reps, weight], fields)` (reps; weight mass g 1) | `[{volume, 'reps * weight', Volume, dimension mass, unit g}, {odd, 'weight + 5', Odd, unit kg}]` |
| the same without `fields` | `[{volume, 'reps * weight', Volume}]` |
| `rollupsToRows(that)[0]`; edited to `weight + reps` and serialized | `{id, volume, Volume, 'reps * weight'}` (no unit); `[{volume, 'weight + reps', Volume}]` |

Rides: route (text), dist (number, distance, m, scale 3, required), laps
(number, scale 0); `e1` = Hill loop, 5230000, 2; `e2` = Long way,
10000000.

| Call | metric | imperial |
|---|---|---|
| `fieldDisplay(dist, e1, rides)`; `fieldFigure` | `5.23 km`; `5.23` | `3.25 mi`; `3.25` |
| `fieldHead(dist, rides)`; `fieldKeyLine` | `Distance (km)`; `Distance (km) *` | `Distance (mi)`; `Distance (mi) *` |
| `rowLine(F, e1, tracker: rides)` | `Hill loop · 5.23 km · 2` | `Hill loop · 3.25 mi · 2` |
| `rowToDraft(F, e1, tracker: rides)`; `draftToFields(that, seed e1)` | `{route 'Hill loop', dist '5.23', laps '2'}`; e1's fields unchanged | dist `'3.25'`; the same |
| `bestPerField(F, [e1, e2], rides)` | `['Distance 10.00 km']` | `['Distance 6.21 mi']` |
| `bestByName(F, [e1, e2], tracker: rides)` | starts `Long way 10.00 km (`, then `Hill loop 5.23 km (` | `Long way 6.21 mi (`, `Hill loop 3.25 mi (` |
| `draftToFields(F, {dist}, …)`: `'5.23'` with seed e1; `'3.3'` with seed e1; `'3.25'` no seed | 5230000 | 5310835; 5230368 |
| no tracker: `fieldDisplay`, `fieldHead`, `rowToDraft.dist`; `draftToFields({dist '5230'})` | `5,230 m`, `Distance (m)`, `'5230'`; 5230000 | the same |

A workout's moving time (P8.5; `cols` = 09 `workoutColumns('run')`, `tenK`
and `fiveK` as in 5.4; metric viewer).

| Call | Expected |
|---|---|
| `rowToDraft(cols, tenK, tracker: wRun)`; `draftToFields(that, seed tenK)` | `{distance '10.2', moving '52:10', elevation '', hr ''}`; tenK's fields |
| `draftToFields(cols, {distance '10.2', moving '52:10'}, tracker: wRun)` | `[{distance, 10200000}, {moving, 3130}]` |
| moving 3725 drafted; moving typed `'1:02:05'`, `'52'`, `'5:75'` | `'1:02:05'`; 3725, 3120, left out |
| `movingError(cols, {moving '5:75'}, tracker: wRun)` | `MOVING_ERROR` = `Moving time needs h:mm:ss, mm:ss or minutes.` |
| moving typed `'0.004'`, `'0.008'`, `'0'`, `'0:00'` (each rounds to 0 s, or is 0; scratch, the verification's `vG.mjs`): `draftToFields(cols, {moving}, tracker: wRun)`; `movingError` | `[]` each; `MOVING_ERROR` each (09 `parseMoving` refuses `<= 0`, though `DurationText.parseClock('0.004')` is 0) |
| moving typed `'0.01'` | `[{moving, 1}]`; `''` |
| `movingError` with `''`, `'  '`, `'52:10'`, the key absent; `'5:75'` without the tracker | `''` each; `''` |
| `missingRequired(cols, {moving '5:75'}, tracker: wRun)` | `[]` (no workout column is required) |
| moving 3130: `fieldDisplay`, `fieldFigure`, `fieldHead`, `fieldKeyLine` (with `wRun`) | `52:10`, `52:10`, `Moving time`, `Moving time` |
| `bestPerField(cols, [tenK, fiveK], wRun)` | `['Distance 10.2 km', 'Moving time 52:10']` |
| another client's `min` moving column: stored 52 drafted; `'52:00'` back with that seed | `'52:00'`; 52 |
| a plain form's `s` duration column 3130: `fieldDisplay`, `fieldHead`, `fieldKeyLine`; drafted; `'52:10'` typed; `movingError` | `3,130 s`, `Moving time (s)`, `Moving time (s)`; `'3130'`; `[]`; `''` |
| the metrics variant's Ride (a plain form), its `min` column at 61 | `61 min` |

### 5.17 Projects and completions (`ProjectTests`, `ProjectStepsTests`, `CompletionsTests`)

| Call | Expected |
|---|---|
| `resolveMilestones(kitchen, trackers, entries)` | 4 rows; Demo, Worktop done; Splashback not; Paint linked, done = water's met, not broken |
| no trackers | Paint broken |
| a step linked to a goalless tracker | broken |
| `projectProgress(kitchen)` | total 4, done 3 (water met), not indeterminate; `{value: {}}` → `{0, false, 0, 0}` |
| `linkedNote(manual)` / linked / no trackers / broken | `''` / starts `Linked to Water` / `Linked, but that tracker is gone` / `Linked, but that tracker has no goal` |
| `projectSpan(kitchen, NOW2)` | start/target dates; steps only (due day +5, done day -5) → day -5 to day +5; nothing → now to now + 30 days |
| `linkCandidates([RUN, MOOD, OLD, SPACE_T, PROJECT], projectUri)` | `[Run]`, goal `20 km a week`; from the space → `[Pulse, Run]` |
| `canLinkFrom(nil, RUN)`, `(nil, SPACE_T)` | true, false |
| `linkedTitle(Run candidate)` | `Run 20 km a week` |
| `stepsModel(PROJECT, {[RUN], {RUN: []}})` | ids `a,b,c,d`; states `done, todo, linked, broken`; notes match `Done (13 Jul\|Jul 13)`, `Due (27 Oct\|Oct 27)`, `Linked to Run…`, contains `gone`; `stepsMeta` `1 of 4` |
| `finishByWords(PROJECT, NOW)` | matches `^(28 Nov\|Nov 28) · 6 weeks left$`; none → `Not set` |
| `paceLine(PROJECT, ctx, NOW)` | `Behind the pace for (28 Nov\|Nov 28).`; without startDate `''` |
| draft: add (blank, done false, untitled), rename, remove (index 1), restore, restore twice (same array), move, link (no done/doneAt), unlink (`trackerUri nil marker`, done false), 100 cap | as `check-timeprojgame.mjs` |
| `linkedLine({linked, u1, label '14.1 / 20 km'})` | `Linked to Run · 14.1 of 20 km` |
| `linkedLine({linked, done, u2, '13 day streak'})` | `Done · linked to Meditate · 13-day streak` |
| `clampStepTitle('漢' × 200)` | 133 characters, ≤ 400 bytes; `'  Paint  '` → `Paint`; `'a' × 250` → 200 |
| `stepsInOrder` A(2), B(0), C(1) | B, C, A; `[x, y(0), z]` → x, y, z; `[x(5), y, z(null)]` → y, z, x; `[x(1), y(1), z(0)]` → z, x, y |
| completions: first snapshot → `[]`; same → `[]`; archived skipped; floss watched | |
| water 3 → 8 today with the kitchen's manual steps all done | events include `goal water` and `project kitchen` |
| floss two days → three days (dated from the clock) | `streak` milestone 3 |
| a tracker first seen complete | no event |
| `completionTitle` goal / project / streak 7 | `Goal reached`, `Project complete`, `7-day streak` |

Phase 8 (from `check-timeprojgame.mjs` at ddecb23). `ride` = a dataset
with `km` (number) and `hr` (number, `private`), goal reach field `hr` mean
decrease 140; `rows` = r1 (km 10, 5 Oct), r3 (km 8, hr 120, 7 Oct);
`joined` = r1 joined with hr 150 (carrying `part`), then r3; `READ = {read
true, reachable true}`, `OFF = {read false, reachable false}`; `now =
2026-10-08T12:00` local; `project(uri)` = one step linked to `uri`.

| Call | Expected |
|---|---|
| `goalPartsHold(ride, rows)`; `OFF`; `READ`; `joined`; `[]`; nil | `loading`; `unavailable`; nil; nil; nil; nil |
| a goal over the public `km` column; a number tracker | nil; nil |
| `resolveMilestones(project(ride), [ride], rows, now)` `[done, indeterminate, broken, held]`; its `linkedNote` | `[false, true, false, 'loading']`; `Linked, still loading` |
| the same with `partsState: OFF` | held `unavailable`; note `Linked to Ride, kept in your private space, which isn’t available here` |
| the same with `READ` | done true, indeterminate false, no `held` key |
| a step linked to a number tracker | keys exactly `id, title, trackerUri, done, linked, goalStatus, broken, indeterminate` |
| `projectProgress(project(ride), …)` without / with `READ` | indeterminate true / false |
| `projectSteps(…).done` without / with `ctx.partsState READ` | 0 / 1 |
| `stepsModel(…, partsState OFF)`; `READ` | note the unavailable line, done 0; done 1 |
| `a = completionSnapshot([ride], {ride: [r3]})` | ride left out of `met` |
| `b = completionSnapshot(…, partsState READ, prev a)`; `completionEvents(a, b)` | `met` true; `[]` |
| `completionSnapshot(…, prev b)` (held again) | `met` true (kept) |
| `[ride, project(ride)]` held; then read with `prev` | the project left out; then complete with no event |
| a goal over a public column | `met` true, as before |
| measured linked step (Run: distance, m, scale 3, reach sum 20000000; 8000000 on 15 Oct, 6100000 on 17 Oct): `stepsModel(…).rows[0].note` metric / imperial; free-text Run | `Linked to Run · 14.10 of 20 km` / `Linked to Run · 8.76 of 12.43 mi`; `Linked to Run · 14.1 of 20 km` |

P9.2's checkpoints in the snapshot (`check-timeprojgame.mjs` 592, 605, 627,
653, 680; scratch `vec2.mjs`, Node 22, London). `NOW_P` = 2026-12-17 12:00
UTC; `goal` = `{ reach, sum, increase, 24, deadline: dayStamp('2026-12-31'),
startDate: dayStamp('2026-01-01'), checkpoints: [{ 10, dayStamp('2026-06-30')
}, { 15, name: 'Halfway' }, { 20, name: 'Almost there' }] }`; `books(g,
over)` = Books (number, `value`, unit `books`, scale 0, `createdAt
'2025-06-01T10:00:00Z'`) at `at://did:plc:me/app.ethogram.number/books`;
`snap(t, entries, prev)` = `completionSnapshot([t], {uri: entries}, now:
NOW_P, prev:)`; `FEB` = 8 on 2026-02-01; `states` = each checkpoint's
`(key, reached, name)`.

| Call | Expected |
|---|---|
| `a = snap(books(), FEB)`: `met`; `states` | false; `[('10\|2026-06-30', false, ''), ('15\|', false, 'Halfway'), ('20\|', false, 'Almost there')]` |
| `snap(books(), FEB + 3 on 2026-12-16, prev: a)`: `reached` each | `[true, false, false]` (11 reached it, late) |
| `checkpointKey({12, '2026-06-30'})`, `({'12'})`, `({12.5, date: null})` | `12\|2026-06-30`, `12\|`, `12.5\|` |
| checkpoints held for: no checkpoints; `{ reach, sum, 24, checkpoints: [{10}] }`; the same over a week (`period week, scope current`); an archived tracker | 0; 1; 0; 0 |
| `completionEvents(a, one)` (`one` = FEB + 3 on 12-16) | `[{ checkpoint, books, '10\|2026-06-30', '' }]` |
| the same snapshot again; FEB + 13 on 12-16 (three passed); FEB + 20 (met); with no `prev` | `[]`; `[{ checkpoint, books, '20\|', 'Almost there' }]` (the furthest only); `[{ goal, books }]`; `[]` |
| checkpoint 5 added below the figure: `states[0]`, events; the first moved to 6 | `('5\|', true, '')`, `[]`; `[]` (a new key) |
| `startAgainGoal(books(), NOW_P)` | `{ type, aggregation, direction, targetValue: 24, deadline: '2027-12-16T12:00:00.000Z', startDate: '2026-12-17T12:00:00.000Z', checkpoints: [{ 10, '2027-06-16T12:00:00.000Z' }, { 15, Halfway }, { 20, Almost there }], countFrom: 'start' }` (that key order) |
| `all` = FEB + 20 on 03-01: after Start again (prev: met over `all`) `[met, events]`; its Undo; a target lowered to 8 | `[false, []]`; `[true, []]`; `[true, []]` |
| after Start again, + 16 on 12-17 | `[{ checkpoint, books, '15\|', 'Halfway' }]` |
| `goalSignature({ b: 1, a: [{ d: 2, c: 3 }] })` and `({ a: [{ c: 3, d: 2 }], b: 1 })`; another target | both `{"a":[{"c":3,"d":2}],"b":1}`; different |
| Ride (dataset, `km` private, `{ reach, field km, sum, 1000, deadline, startDate, checkpoints: [{ 500, Halfway }] }`; 300 on 03-01): held with no `prev`; read (`READ`) | left out; `500\|` `{ reached: false, name: 'Halfway' }` |
| + 300 on 12-16 held (prev: read); then read | the same map as before (identity in JS, equal in Swift) and `[]`; `[{ checkpoint, ride, '500\|', 'Halfway' }]` |
| `completionTitle` `{checkpoint, 'Halfway'}`, `{checkpoint, ''}`, `{checkpoint}`, `{goal}`, `{project}`, `{streak, 7}`, nil | `Halfway reached`, `Checkpoint reached`, `Checkpoint reached`, `Goal reached`, `Project complete`, `7-day streak`, `Goal reached` |

### 5.18 Games (`CricketTests`, `GameTests`, `GameScorecardTests`)

| Call | Expected |
|---|---|
| cricket rounds `[0: n20 3, n19 1]`, `[1: opp n20 2]`, `[2: n20 1]` | mine marks n20 3, n19 1, points 20, closedCount 1; opp n20 2, points 0; result `win`; decided false |
| only two marks on 20; no rounds | result nil; nil |
| `markGlyph` 0, 1, 2, 3, 7; `faceValue` n17, bull, x | `''`, `╱`, `✕`, `⊘`, `⊘`; 17, 25, 0 |
| `cricketGrid(that, pending {n19: 2})` | 7 rows, last label Bull; n20 mine closed `Closed`, opp `2 marks`; n19 pending 2, mine `1 mark`; mine points 20 closed 1; n20 `scores` true |
| `pendingWords({n20: 2, bull: 1})`, `cricketTurnWords([n17 2])`, `marksWords(0)`, `(5)` | `20 ×2 and Bull ×1`, `17 ×2`, `No marks`, `Closed` |
| `liveMatchRkey(darts entries)`, `([])` | `live1`, nil |
| `scoreScale(darts)`; count; key with scale 2 | 0; 0; 2 |
| `resultModeOf(darts)`, versus, solo | manual, derived, none |
| `scoreWord(darts)`, count | `score`, `rounds` |
| `matchRecord(darts)` | played 3, unfinished 1, wins 1, losses 1, draws 0, winPct 50, best 301, bestText `301 score`, headToHead `[Sam]`; low direction → best 90 |
| `recordLine(3, 1)`, `(3, 1, 2)` | `3–1`, `3–1–2` |
| `matchReading` win / loss / live unfinished / tagged live / no score live / no score | `Won`, `Lost`, `121–98`, `In play · 121–98`, `In play`, `Unfinished` |
| `matchWho(darts, win)`, solo; cricket 3 turns vs Jonas; points 1 round vs Sam | `vs Sam · 2 rounds`, `Solo`, `vs Jonas · 3 turns`, `vs Sam · 1 round` |
| `derivedResult(derived darts, live1)`, nil, solo | win, nil, nil |
| `endButton('manual', nil, nil)`, `('manual', 'draw', 'win')`, `('derived', nil, 'win')`, `('derived', nil, nil)`, `('none')`, `('derived', nil, 'draw')`, `('manual', 'win', nil)` | `{Pick a result, disabled, needsPick}`, `{End as a draw, picked draw}`, `End as a win`, `End the match`, `End the match`, `End as a draw`, `End as a win` |
| NIGHT (versus, points, sum high, derived): blank round; nothing typed; both sides; empty opp; solo; `'abc'` | `{mine {points ''}, opp {points ''}}`; nil; `{fields [points 44], oppFields [points 38]}`; `{fields [44]}`; `{fields [44]}`; errors `{[points], []}` |
| GOLF (solo; hole 0dp, strokes 1dp, note text, water toggle): `{hole '3', strokes '4,5', note ' Windy ', water true}` | `[hole 3, strokes 45, note text Windy, water 1]`; back to the form `{'3', '4.5', 'Windy', true}`; side words `Hole 3 · Strokes 4.5 · Note Windy · In the water` |
| `parseNumber('7.5')`, `('')`, `('1e3')` | 7.5, nil, nil |
| NIGHT totals for 44/38, 29/35 | `73 to 73`; rows `[(1,'44','38'), (2,'29','35')]`; head `vs Sam`, oppName Sam / Them; GOLF head `Solo`; totalUnit points (NIGHT and cricket) |
| `recordRows(NIGHT, [131-108 Sam, 66-85 Ada, 70-70 Sam, live])` | labels `Played, Won, lost, drew, Won, Best`; values `3`, `1–1–1`, `50%`, `131 points` |
| `headToHeadRows` | first `vs Sam`, `1–0–1`, games 2 |
| `recentOpponents` (startedAt 10..13 Oct) | `['Sam', 'Ada']` |
| `restoreRoundOps([a, c], b, 1)` | `[edit(1, b.fields), add(c.fields)]`; `([a], b, 1)` → `[add(b)]`; nil removed → `[]` |
| `gameLocks(NIGHT, 0/3).format`; `(DARTS, 2).cricket`; `(NIGHT, 2).cricket`; `(NIGHT, 1).words` | false/true; true; false; `Fixed once you play: 1 match is scored this way.` |
| `resultModes('solo')` values; `draftResultMode({solo, derived})`, `({versus})` | `[manual, none]`; manual, derived |
| `scoreFieldOptions(GOLF fields)` | `[hole, strokes]` |
| every `resultModes('versus')` label ≤ 10 characters | |

### 5.19 Journal (`JournalTests`)

| Call | Expected |
|---|---|
| `newestEntries([a 3 days ago 09:00, b today 08:00, c today 21:00, d today 21:00])` rkeys | `d, c, b, a`; an entry without a date is left out |
| `dayHeading` 18 Oct / 17 Oct / 15 Oct at `D(2026,9,18,20,20)` en-GB | `Today`, `Yesterday`, `Thursday 15 October`; 2025-12-31 matches `^Wednesday,? 31 December 2025$`; `''` → `''`; `'2026-10-31'` at `D(2026,10,1,9)` → `Yesterday` |
| 30 notes, two a day, page 25 | total 30, shown 25, more; first heading `Today`; ≤ 2 items a day; unlimited shows 30 |
| item with title `'  Bean rows '`, choice Rain, images [blob c1 alt A, `{alt: 'no blob'}`] | title `Bean rows`, text, choice; 1 photo; name `“Bean rows”` |
| untitled item | name `the entry at HH:MM` |
| same time on two days with choice Cloudy | names `“Cloudy” from today, 07:00`, `“Cloudy” from yesterday, 07:00`; untitled `the entry from <weekday> <d> <Month>, 07:00`; all distinct |
| `entryName({Bean rows, Rain, 20:47}, 'Tuesday 13 October')` | `“Bean rows” from Tuesday 13 October, 20:47` |
| photos a, b, c: kept without index 1 | `[a, c]`; room 1; empty → 4 |
| `imagesForEdit(entry, [], [])`; remove 0; add d, e; remove all; none + new z | nil; 2; 4 with `added[3]` = d; `[]`; 1 |
| `deleteEntryWords({Bean rows, 1 photo})`, `({'', 2 photos})` | `Delete “Bean rows”?` / `Its photo goes…`; `Delete this entry?` / `Its 2 photos go…` |
| composer: note `'  '`; composer `x`; choice Rain; choice text x; choice nothing | blocked; `''`; `''`; `''`; blocked |
| `choiceOptions([' Clear','Rain','Rain','','Fog'], '')`, `(['Clear'], 'Sleet')`, `(['Clear'], 'Clear')` | `['Clear','Rain','Fog']`, `['Sleet','Clear']`, `['Clear']` |
| `savedWords('Garden log')` | `Added to Garden log` |
| `photoLabel(0, 3)`, `(0, 1)`; `photoName(alt ' Beans ')`, no alt at 1 of 2; `stepPhoto(0,3,-1)`, `(2,3,1)`, `(1,3,1)` | `Photo 1 of 3`, `Photo`; `Beans`, `Photo 2 of 2, no description`; 0, 2, 2 |
| limits | title 200, text 3000, alt 1000, photos 4 |

### 5.20 Goal pace (`GoalPaceTests`, from `check-goal-pace.mjs`)

Each row is the bench's own (405 of 405 on main at `7ad3c23`) or computed
beside it (scratch `vec3.mjs`, `vec4.mjs`, `vec6.mjs`: Node 22,
`TZ=Europe/London`, en-US, the real clock pinned at 2026-12-17 12:00 UTC).
Each table names its bench group by line. Dates print en-US (`Dec 31`):
the bench's `md(y, m, d)` is the machine's `toLocaleDateString(undefined,
{ month: 'short', day: 'numeric' })`, so the Swift test pins
`Locale(identifier: "en_US")` and London. Every function here takes its
`now`; the tests pin it in 2026 (the bench's rows that read the real
clock are 05's and 5.14's, which fail from 1 January 2027).

The bench's other groups belong to other specs. Groups 286, 570's
sections, 602's `paceReading` and `paceClause`, 637 and 690 are 05's
(5.5.2, 5.13.7). Group 371's blockers are 05's. Groups 310 and 351 are
5.14's goal form, 382 and 469's words are 5.14's, 421 and 439 are 5.8's
and 664 is 5.12's. Groups 390 and 677 are 01's lexicon parity.

Fixtures (bench lines 54 to 80 and 405 to 417; 05 5.5.2 states the same):

- `NOW` = 2026-12-17 12:00 UTC, `LATER` = 2027-01-05 12:00 UTC, `JAN3` =
  2027-01-03 12:00 UTC; the units viewer metric.
- `iso(day)` = `Dates.dateToIso` (a local midnight: `iso('2026-06-30')` =
  `2026-06-29T23:00:00.000Z`); `dayStamp(day)` = the day's noon UTC.
- `books(goal, over)` = Books: number, `value`, unit `books`, scale 0,
  `createdAt '2025-06-01T10:00:00Z'`, at
  `at://did:plc:me/app.ethogram.number/t1`. `day(d, v)` = an entry
  `{ date: d, value: v }`.
- `BOOK_DAYS` = 3 on 2025-09-01, then 2 on the 10th of each month from
  January to August 2026 and 1 from September to December (23 in all, 20
  since 1 Jan).
- `booksGoal(over)` = `{ reach, sum, increase, targetValue: 24, deadline:
  iso('2026-12-31'), startDate: iso('2026-01-01'), checkpoints: [{ 10,
  iso('2026-06-30') }, { 20, name: 'Almost there' }] }`; `t =
  books(booksGoal())`.
- `weight` = `books({ reach, latest, decrease, targetValue: 750,
  deadline: iso('2026-12-31'), startDate: iso('2026-10-01') }, { name:
  'Weight', unit: 'kg', scale: 1 })`; `READS` = 820 on 2026-09-28, 800
  on 10-15, 790 on 11-15, 780 on 12-15.
- `journalOf(goal)` = Sketches (list, `note`, `createdAt
  '2026-10-20T10:00:00Z'`); `NOTES` = one note each on 2026-10-25, 10-28,
  11-02, 11-05 and 12-01. `clockOf(goal)` = Practice (time, `clock`,
  `createdAt '2026-01-01T10:00:00Z'`); `SESSIONS` = 3600 s on 03-01,
  1800 on 06-30, 1800 and 600 on 07-01, 3600 on 12-01.
- `upTo(list, d)` = the entries dated on or before `d`.

**The test formatters.** The bench passes 05's
`TrackerPage.goalFigureWords(t)`. `GoalPaceTests` builds its own
`GoalFigureFormatter`, so it doesn't wait on 05 (§4 row 8). `testFig(unit:
places: whole: counted: (one, many)?)`:

- `text(n, o)`: `p = o.places != nil ? max(o.places!, whole ? 0 :
  places) : places`; `k = 10^clamp(p, 0, 3)`; `real = jsRound(|n| ·
  k) / k` (`n` NaN reads 0).
- The digits: `JSFormat.formatNum(real, locale: en_US)` when `o.places`
  is set or the formatter counts; else `places > 0 ?
  jsToFixed(real, min(places, 3)) : JSFormat.formatNum(real, locale:
  en_US)`, and with `o.trim` that text loses its trailing zeros and then
  a bare `.` when it holds a `.` (JS `replace(/\.?0+$/, '')`). This is
  `readings.fmtReal` and `fmtShort` (2.11.1) written out, so the suite
  doesn't wait on `Readings` (§4 row 12).
- `o.bare` returns the digits. Else the noun is `counted ? (real == 1 ?
  one : many) : unit`, and `"\(digits) \(noun)"` (the digits alone when
  the noun is empty).
- `amount(n) = |n|` (NaN reads 0).

The four used: `fb` = `testFig(unit: "books", places: 0, whole: true)`;
`fk` = `testFig(unit: "kg", places: 1, whole: false)`; `fn` =
`testFig(counted: ("note", "notes"))`; `fm` = `testFig(counted:
("match", "matches"))`. Against `goalFigureWords` of Books, Weight, a
journal count and a game count, over 21 figures (0 to 1234.5678 and
-3.2) and 7 option sets, 672 cases (588 texts and 84 amounts): none
differ. Two more are the bench's own lambdas: `km` (rateWords, group
159) = `"\(jsRound(n · 10^p) / 10^p) km"` with `p = o.places ?? 0`, and
`kmc` (the challenge, groups 298 and 783) the same with `p = o.places ??
1`; each prints the number with `jsNumberString`.

| Formatter call | Text |
|---|---|
| `fb(1)`, `fb(22.857)`, `fb(2.449, places: 1)`, `fb(24, trim: true)`, `fb(7, bare: true)` | `1 books`, `23 books`, `2.4 books`, `24 books`, `7` |
| `fk(1.86)`, `fk(2)`, `fk(77.28)`, `fk(0.2, places: 1)`, `fk(75, trim: true)` | `1.9 kg`, `2.0 kg`, `77.3 kg`, `0.2 kg`, `75 kg` |
| `fn(1)`, `fn(9)`, `fn(13)`, `fm(1)` | `1 note`, `9 notes`, `13 notes`, `1 match` |

Which goals build (group 82; `b(goal, over)` = `books(goal, over)`):

| Call | Expected |
|---|---|
| `buildsOverTime`: `{reach, sum, 24}`; `{reach, latest, 70}`; `{reach, latest, decrease, 70, cadence daily}`; `journalOf({reach, count, 30})` | true; true; true; true |
| `buildsOverTime`: `{reach, sum, 24, scope current, period week}`; `{reach, latest, 8, cadence daily}`; `{reach, mean, 7, current week}`; `{streak, daily}`; `{limit, 2, decrease, daily}` | false ×5 |
| `buildsOverTime(b({reach, latest, 8}, {inputMethod: counter}))` | false (a counter's reading is the day's) |
| `buildsOverTime` of a ride workout's `{reach, field moving, sum, 360000}` (`moving` a duration in `s`) | false |
| `buildsOverTime` of a project with `{reach, sum}` (computed) | false |
| `hasPlan`: the journal count (no date, no checkpoints); with `checkpoints [{10}]`; `{reach, sum, 24, current week, deadline iso('2026-12-31')}` | false; true; false |

The plan (group 105):

| Call | Expected |
|---|---|
| `goalPlan(t, BOOK_DAYS, now: NOW)` (computed whole) | `agg sum`, `whole true`, `direction increase`, `current 23`, `target 24`, `met false`, `noReading false`, `startDay 2026-01-01`, `originDay 2026-01-01`, `baseline 3`, `countFrom nil`, `deadlineDay 2026-12-31`, `reachedOn nil`, `end {2026-12-31, 24, checkpoint nil}`, `points [(0, 3), (181, 10), (365, 24)]`, `t 350` |
| its `pace` | `.along({ on, expected 22.858695652173914, shown 22, behindBy 0, remaining 1, daysLeft 15, elapsed 351, span 365, projected 23, reachDay nil })` (23.8 floors to 23 books) |
| its `checkpoints` | `[{10, 2026-06-30, '', reached, reachedOn 2026-04-10}, {20, nil, 'Almost there', reached, reachedOn 2026-09-10}]` |
| `paceMark(plan)`; `paceRows(plan, fb, NOW)`; `canStartAgain(plan)` | `0.9166666666666666` (22 / 24); `[{To get there, '1 books in 15 days'}]`; false |
| `paceShort`, `paceLine`, `paceNote(…, toGo: '1 books to go')`, `endText` (each `fb`, `NOW`) | `on pace`; `On pace for Dec 31.`; `1 books to go, on pace for Dec 31.`; `Dec 31` |
| `booksGoal(startDate: nil, checkpoints: nil)`: `startDay`, `baseline`, `points.count` | `2025-06-01` (its `createdAt`), 0, 2 |
| `planStartDay(books(booksGoal(startDate: iso('2027-02-01'))), [], NOW)` | `2026-12-17` (a start ahead is today) |

Behind (group 131):

| Call | Expected |
|---|---|
| `goalPlan(t, BOOK_DAYS[0..<9], NOW)`: `current`, `pace` | 19; `{ behind, expected 22.858695652173914, shown 22, behindBy 3, remaining 5, daysLeft 15, elapsed 351, span 365, projected 19, reachDay nil }` |
| `paceNote(…, toGo: '5 books to go')`; `paceLine` | `5 books to go, 3 books behind the pace for Dec 31.`; `3 books behind the pace for Dec 31.` |
| `paceAlong(points: [(0, 0), (10, 10)], t: 5, current: 5, baseline: 0, target: 10, whole: true)` | `{ on, expected 5, shown 5, behindBy 0, remaining 5, daysLeft 5, elapsed 6, span 10, projected 8 }` |
| the same, `current 4.99`, not whole | `{ on, …, remaining 5.01, projected 8.316666666666666 }` (within a thousandth of the span) |
| the same, `current 4.9` | `{ behind, expected 5, shown 5, behindBy 0.09999999999999964, remaining 5.1, projected 8.166666666666668 }` |

The projection waits for a tenth of the plan (group 150; `baseline 0`,
`current 1`): over `[(0, 0), (365, 24)]` with target 24, `t: 5` →
`projected nil`; `t: 13` → `26.07142857142857`. Over `[(0, 0), (20,
10)]` with target 10, `t: 1` → nil; `t: 2` → `6.666666666666666`.

`rateWords` (group 159, `km`; the edges computed with `fb` and `fk`):

| Call | Text |
|---|---|
| `(48, 20)`, `(6, 20)`, `(5, 120)` | `2.4 km a day`, `2.1 km a week`, `1.3 km a month` |
| `(1, 15)`, `(1, 20)`, `(1, 35)`, `(1, 60)`, `(4, 185)` | `1 km in 15 days`, `1 km in 20 days`, `1 km in 5 weeks`, `1 km in 9 weeks`, `4 km in 6 months` |
| `(3, 1)`, `(0, 10)` | `3 km today`, `''` |
| `(3, 15, reading: true)`, `(3, 5, reading: true)` | `1.4 km a week`, `0.6 km a day` |
| `fb`: `(7, 7)`, `(1, 7)`, `(10, 1.5)`, `(61, 61)`, `(2, 61)`, `(.nan, 10)` | `1 books a day`, `1 books a week`, `6.7 books a day`, `1 books a day`, `2 books in 2 months`, `''` |
| `fk`: `(0.04, 10, reading: true)` | `0.0 kg in 10 days` |

Past and met (group 175):

| Call | Expected |
|---|---|
| `goalPlan(t, BOOK_DAYS, LATER)`: `pace`, `t`, checkpoints | `.past(short: 1)`; 369; both reached |
| `paceNote(…, '1 books to go', LATER)`; `paceLine`; `paceShort`; `paceShort(carriesFigure: true)`; `paceRows` | `1 books to go, past Dec 31, 2026.` (×2); `1 books to go, past Dec 31, 2026`; `past Dec 31, 2026`; `[]` |
| `goalPlan(t, BOOK_DAYS + day('2026-12-14', 2), NOW)`: `met`, `current`, `pace`, `reachedOn` | true, 25, `.met`, `2026-12-14` |
| its `paceNote(…, 'Goal reached', NOW)`; `paceRows`; `paceMark` | nil; `[{Reached, 'Dec 14'}]`; nil |

Checkpoints (group 194; `J` = `journalOf({ reach, count, 30, deadline:
iso('2026-12-31'), startDate: iso('2026-11-01'), checkpoints: [{25},
{20, iso('2026-12-15')}, {10, iso('2026-11-30')}, {30}] })`, `NOTES12`
= one note on 2026-11-03, 06, …, 24 (eight) and on 12-02, 12-04, 12-08,
12-16):

| Call | Expected |
|---|---|
| `checkpointRow(plan(t), c0, fb, NOW)`, `(…, c1, …)` | `{ '10 books by Jun 30', '', 'Reached Apr 10' }`, `{ 'Almost there', '20 books', 'Reached Sep 10' }` |
| `goalPlan(J, NOTES12, NOW)`: `current`, `baseline`, `startDay`, `originDay`, `t` | 12, 0, `2026-11-01`, `2026-11-01`, 46 |
| its `pace` | `{ on, expected 12.1875, shown 12, behindBy 0, remaining 18, daysLeft 15, elapsed 47, span 61, projected 15, reachDay nil }` |
| its `checkpoints` (30, at the target, left out) | `[{10, 2026-11-30, reached, reachedOn 2026-12-04}, {20, 2026-12-15, missed, short 9}, {25, nil, next, toGo 13}]` |
| its `points` | `[(0, 0), (30, 8), (45, 11), (61, 30)]` (through 8 and 11, the figures on the days it missed) |
| `checkpointRow` of the missed and the next (`fn`) | `Missed by 9 notes`; `13 notes to go` |
| without the 12-16 note: `pace`; `paceLine` | `{ behind, behindBy 1, remaining 19, projected 14 }`; `1 note behind the pace for Dec 31.` |
| with notes on 11-28 and 11-29 added: `points[1]` | `(30, 10)` (met on its day: its own figure) |
| `J` with no deadline: `end.day`, `pace`, `(date, state)` each | `2026-12-15`, nil, `[(2026-11-30, reached), (2026-12-15, missed), (nil, next)]` |
| the same at 2026-12-10 12:00 UTC: `end.checkpoint`'s value; `endText(…, fn, …)` | 20; `20 notes by Dec 15` |

A reading coming down (group 258):

| Call | Expected |
|---|---|
| `goalPlan(weight, READS, NOW)` (computed whole) | `agg latest`, `whole false`, `direction decrease`, `current 78`, `target 75`, `startDay 2026-10-01`, `originDay 2026-10-01`, `baseline 82`, `points [(0, 82), (92, 75)]`, `t 77`, `checkpoints []` |
| its `pace` | `{ behind, expected 76.1413043478261, shown 76.1413043478261, behindBy 1.8586956521739069, remaining 3, daysLeft 15, elapsed 78, span 92, projected 77.28205128205128, reachDay nil }` |
| `paceNote(…, '3 kg to lose')`; `paceRows`; `paceMark` | `3 kg to lose, 1.9 kg behind the pace for Dec 31.`; `[{At this rate, '77.3 kg by Dec 31'}, {To get there, '1.4 kg a week'}]`; nil (a goal coming down draws no bar) |
| `startValue: 850`: `baseline` | 85 |
| `READS` without 09-28: `originDay`, `baseline` | `2026-10-15`, 80 |
| no entries (computed) | `current nil`, `noReading true`, `originDay nil`, `baseline nil`, `end nil`, `pace nil`, `points []`, `t 0`, `checkpoints []` |

A challenge's pace (groups 298 and 783; `challengePaceWords(current:,
target: 400, startDay: '2026-12-01', endDay: '2026-12-31', now: NOW, fig:
kmc)`):

| `current` (and more) | Words |
|---|---|
| 300 | `On pace, 547.1 km at this rate.` (projected 547.0588235294117, reachDay 2026-12-23) |
| 150; `whole: true` | `Behind the pace, 16.7 km a day gets you there.` (both) |
| 150, `reaches: '400 km'` | `Behind the pace, 16.7 km a day reaches 400 km.` |
| 390, `now` 2026-12-31 12:00 UTC | `On pace, 10 km today gets you there.` |
| 210 | `On pace.` (projected 382.94117647058823: short of the target) |
| 220; 205 | `On pace, 401.2 km at this rate.`; `Behind the pace, 13 km a day gets you there.` |
| 400; 10 at 2026-11-20; 30 with `startDay '2026-12-16'` | `''`; `''`; `''` (too soon for At this rate) |
| a bad current (`'x'` in JS: NaN), `endDay` before `startDay`, `now` past `endDay` | `''` ×3 |
| `endDay '2026-12-31x'`; `startDay '2026-12-1'` (vec6) | JS: `Behind the pace, 250 km in NaN months gets you there.` (both); Swift: `''` (C-237, 2.21.10) |
| 150: `endDay '2026-13-45'`; `startDay '2026-00-01'` (on the day-key pattern, so 06's `Groups.dayOf` passes them; computed, r04 `v237.mjs`) | JS: `Behind the pace, 250 km in NaN months gets you there.` (both); Swift: `''` (C-237) |
| 150: `startDay '2026-11-31'` (it rolls to Dec 1 in both runtimes; computed, r04 `v237.mjs`) | `Behind the pace, 16.7 km a day gets you there.` (as `'2026-12-01'`) |

The figure movers and Save's checks (groups 363 and 371; the rest
computed):

| Call | Expected |
|---|---|
| `g = {reach, sum, 240, startValue 10, checkpoints [{100, 'a'}, {200}]}`: `mapGoalFigures(g) { $0 }`; `{ _ in nil }` | `g` unchanged (identity in JS); equal to `g` |
| `mapGoalFigures({reach, targetValue '24', startValue 'x', min null, checkpoints [null, {value '10'}, {value 'y'}, {5, date 'd'}]}) { $0 * 2 }` | `{reach, targetValue 48, startValue 'x', min null, checkpoints [null, {value 20}, {value 'y'}, {10, date 'd'}]}` (a figure reads through `Number`; one that doesn't stays as it was) |
| the same goal, `{ $0 }` | unchanged, `'24'` still a string (2.21.3) |
| `mapGoalFigures({targetValue 5}) { _ in .nan }` | `{targetValue 5}` |
| `mapGoalFigures({targetValue 5, checkpoints [{1}]}) { $0 == 1 ? 3 : $0 }` | `{targetValue 5, checkpoints [{value 3}]}` |
| `checkpointProblem(booksGoal(checkpoints: [{30}]))`; `[{5, iso('2027-01-03')}]`; `booksGoal()` | `past`; `late`; `''` |
| `checkpointProblemCount({reach, sum, 24, checkpoints [{30}, {40}, {3}]})`; of nil | 2; 0 |
| `checkpointProblem({reach, count, decrease, 24, checkpoints [{30}]})`; `({limit, checkpoints [{30}]})` | `past` (a count is never read down); `''` |
| `checkpointIssuesFor([{78, '2026-11-01'}, {79, '2026-12-01'}, {70, ''}, {nil, ''}, {nil, ''}], target: 70, down: true)` | `['', {order, prior 78}, 'past', '', '']` |
| `checkpointIssuesFor([{5, '2026-01-02'}, {5, '2026-01-03'}], target: .nan)` | `['', {order, prior 5}]` |
| `orderCheckpoints([{5, 2026-02-01}, {5}, {5, 2026-01-01}, {2}])`; `([{5}, {8}], direction: 'decrease')` | `[{2}, {5, 2026-01-01}, {5, 2026-02-01}, {5}]`; `[{8}, {5}]` |

Counting from the start (group 469; the plan only, the rest is 05's and
5.14's):

| Call | Expected |
|---|---|
| `goalPlan(books(booksGoal(countFrom: 'start')), BOOK_DAYS, NOW)` | `countFrom 2026-01-01`, `startDay 2026-01-01`, `baseline 0`, `current 20`, `points [(0, 0), (181, 10), (365, 24)]`, pace behind by 2 |
| the same with no `startDate` and no checkpoints: `[countFrom, startDay, baseline]` | `[2025-06-01, 2025-06-01, 0]` |
| `journalOf({reach, count, 10, countFrom start, startDate dayStamp('2026-11-01'), deadline dayStamp('2026-12-31')})` over `NOTES`: `[startDay, baseline, current]` | `[2026-11-01, 0, 3]` |
| `clockOf({reach, sum, 36000, countFrom start, startDate dayStamp('2026-07-01'), deadline dayStamp('2026-12-31')})` over `SESSIONS` | `[2026-07-01, 0, 6000]` |

Start again (groups 507, 551 and 791; `restartedGoal(t, now:,
countFrom:)`; every stamp the day's noon UTC, `…T12:00:00.000Z`, and
`Dates.dayStamp(stampDay(s)) == s`):

| Call | `[startDate, deadline, the first checkpoint's date]` and more |
|---|---|
| `t`, `JAN3` | `[2027-01-01, 2027-12-31, 2027-06-30]`; checkpoints `[{10, 2027-06-30}, {20, 'Almost there'}]`; type, aggregation and target kept; no `countFrom` key |
| `booksGoal(deadline '2026-12-31T00:00:00.000Z', startDate '2026-01-01T00:00:00.000Z', checkpoints [{10, '2026-06-29T23:00:00.000Z'}])`, `JAN3` | the same, with its one checkpoint (local midnights read as their days) |
| `t` at 2027-02-01 12:00 UTC; at 2027-02-10 | start `2027-01-01` (31 days after: still the day after); `[2027-02-10, 2028-02-09, 2027-08-09]` (from today, 12 months kept) |
| `t`, `NOW` | `[2026-12-17, 2027-12-16, 2027-06-16]` (its date ahead: from today) |
| `{reach, sum, 10, startDate 02-01, deadline 02-28, checkpoints [{5, 02-14}]}` (2026, `dayStamp`) at 2026-03-02 | `[2026-03-01, 2026-03-31, 2026-03-14]` (the month's last day; the checkpoint by days) |
| `booksGoal(deadline dayStamp('2026-03-15'), checkpoints [{10, dayStamp('2026-02-10')}])` at 2026-03-20 | `[2026-03-16, 2026-05-28, 2026-04-25]` (no whole month: 74 days on) |
| `{reach, sum, 10, startDate 2027-01-01, deadline 2027-01-31, checkpoints [{8, 2027-01-30}]}` at 2027-02-01 | deadline and checkpoint both `2027-02-28`; `checkpointProblem(that, startDay: '2027-02-01')` `''`; with the checkpoint at `2027-03-02`, not `''` |
| `{reach, sum, 5, deadline 2026-12-05, startDate 2026-11-30}`, `NOW` | `[2026-12-17, 2026-12-22]` (from the day after it would end gone: from today) |
| `t`, `JAN3`, `countFrom: 'start'`; `books(booksGoal(countFrom: 'start'))`, `JAN3`, none asked | `countFrom start`; `start` (kept) |
| `journalOf({reach, count, 30, deadline dayStamp('2026-12-31'), startDate dayStamp('2026-11-01')})`, `JAN3`, `'start'` | `[2027-01-01, 2027-02-28]`, `countFrom start` |
| a `{reach, latest, decrease, 750, deadline 2026-12-31, startDate 2026-10-01}` kg reading, `JAN3`, `'start'` | `[2027-01-01, 2027-03-31]`, no `countFrom` key |
| `{reach, sum, 24}`; the weekly total with a deadline; `{streak, daily}` (each `JAN3`) | JS: the same goal object; Swift: nil (2.21.8) |
| `startAgainGoal(t, JAN3)` (computed); `startAgainWords(t, JAN3)` | `{reach, sum, increase, 24, deadline 2027-12-31, startDate 2027-01-01, checkpoints [{10, 2027-06-30}, {20, 'Almost there'}], countFrom start}`; `Started again, it would run from Jan 1 to Dec 31.` |
| Films `{reach, sum, increase, 12, deadline dayStamp('2026-12-07'), startDate dayStamp('2026-09-08'), countFrom start}`, `NOW`: `startAgainGoal`; `startAgainWords` | `[2026-12-08, 2027-03-07]`, `countFrom start`; `Started again, it would run from Dec 8 to Mar 7, 2027.` |
| `startAgainGoal`: the journal count (deadline 2026-12-07); the kg reading (deadline 2026-12-07) at `NOW` | `countFrom start`; `[2026-12-08, 2027-02-13]`, no `countFrom` key |
| `startAgainWords(books({reach, sum, 24}), NOW)` | `''` |

`canStartAgain` (group 570; the plan's fields alone): nil → false;
`deadlineDay nil` → false; past (a reading too) → true; a total met →
true; a reading met → false; on pace → false.

The pace in a few words (group 602; `few = BOOK_DAYS[0..<7]`, 15):

| Call | `paceShort` |
|---|---|
| `t` over `BOOK_DAYS`; over `few` (`NOW`) | `on pace`; `7 books behind the pace` |
| `t` over `BOOK_DAYS` at `LATER`; with `carriesFigure: true` | `1 books to go, past Dec 31, 2026`; `past Dec 31, 2026` |
| met (`+ day('2026-12-14', 2)`); `booksGoal(deadline: nil, checkpoints: [{10, dayStamp('2026-06-30')}])` (its end gone by); a nil plan | `''`; `''`; `''` |
| `booksGoal(startDate: iso('2026-12-17'), checkpoints: nil)` over `few`: `t`, words | 0, `''` (every plan is on pace on its first day) |
| a plan `{ pace: behind by 3, t: 0, whole, increase, end 2026-12-31 24 }` | `''` (`t < 1`) |
| a plan `{ pace: behind by 0.01, t: 5, not whole, decrease, end 2026-12-31 75 }`, `fk` | `on pace` (behind by less than prints) |
| `weight` over `[820 on 09-28, 762 on 12-15]` at `LATER`, `fk` | `1.2 kg to lose, past Dec 31, 2026` |

A missed checkpoint on a goal coming down (group 711; `weight` with
`startDate iso('2026-10-01')`, `deadline iso('2026-12-31')`, over
`READS`):

| Checkpoints | Expected |
|---|---|
| `[{770, dayStamp('2026-11-15')}]` | `points [(0, 82), (46, 79), (92, 75)]`; `[(77, missed, short 2)]`; pace `{ behind, expected 76.30434782608695, behindBy 1.6956521739130466, remaining 3, daysLeft 15, elapsed 78, span 92, projected 77.28205128205128 }` (computed); `checkpointRow(…, fk)` `{ '77 kg by Nov 15', '', 'Missed by 2.0 kg' }` |
| `[{800, dayStamp('2026-10-31')}]` | `points [(0, 82), (31, 80), (92, 75)]`; `[(reached, 2026-10-15)]` |

Dated checkpoints with no date (group 730; `B(cps)` = `books({reach,
sum, increase, 24, startDate iso('2026-01-01'), checkpoints: cps})`,
`T` = `B([{10, dayStamp('2026-06-30')}, {22, dayStamp('2026-10-31')}])`,
`SEP` = 2026-09-15 12:00 UTC, `seen` = `upTo(BOOK_DAYS, '2026-09-15')`,
20):

| Call | Expected |
|---|---|
| `goalPlan(T, seen, SEP)`: `deadlineDay`, `end`, `points`, `t` | nil; `(2026-10-31, 22, checkpoint 1)` (the 22 one's index; JS the object); `[(0, 3), (181, 10), (304, 22)]`; 257 |
| its `pace` | `{ on, expected 17.414634146341463, shown 17, behindBy 0, remaining 2, daysLeft 47, elapsed 258, span 304, projected 23, reachDay 2026-10-16 }` |
| `endText(…, fb, SEP)`; `paceShort`; `paceRows` | `22 books by Oct 31`; `on pace`; `[{At this rate, '22 books by Oct 16'}, {To get there, '1.3 books a month'}]` (the second computed) |
| the 22 checkpoint named `Most of the way`: `endText` | `Most of the way by Oct 31` |
| over `upTo(BOOK_DAYS, '2026-06-30')`: `[current, state, behindBy]`; `paceLine` | `[15, behind, 2]`; `2 books behind the pace for 22 books by Oct 31.` |
| at 2026-11-05 over `upTo(…, '2026-11-05')`: `pace`; `(value, state, short)` each | nil; `[(10, reached, nil), (22, missed, 1)]` |
| at `SEP` over `seen + day('2026-09-15', 2)`: `pace` | nil (reached before its day) |

At this rate (group 764; `books({reach, sum, increase, 24, deadline
iso('2026-12-31'), startDate iso('2026-01-01')} + over)`):

| Call | Expected |
|---|---|
| one book a day on 2026-12-04 to 12-17, `NOW`: `pace` | `{ behind, expected 23.013698630136986, shown 23, behindBy 9, remaining 10, daysLeft 15, elapsed 351, span 365, projected 14, reachDay nil }`; `paceRows[0]` `{At this rate, '14 books by Dec 31'}` |
| `checkpoints [{20, dayStamp('2026-03-31')}]`, 20 on 2026-01-10, at 2026-06-30 12:00 UTC: `points`, `t`, `pace` | `[(0, 0), (90, 20), (365, 24)]`, 180, `{ behind, expected 21.30909090909091, shown 21, behindBy 1, remaining 4, daysLeft 185, elapsed 181, span 365, projected 40, reachDay 2026-08-06 }` |
| its `paceRows` | `[{To get there, '4 books in 6 months'}]` (no At this rate beside "behind" when the rate gets there) |

The days and the words (computed; London):

| Call | Expected |
|---|---|
| `daysFrom('2026-03-28', '2026-03-30')`, `('2026-10-24', '2026-10-26')`, `('2026-12-31', '2026-01-01')` | 2, 2, -364 (whole days across both clock changes) |
| `addDays('2026-03-28', 2)`, `('2026-10-25', 1)`, `('2026-03-01', -1)`, `('2024-02-28', 1)`, `('2026-12-31', 1)` | `2026-03-30`, `2026-10-26`, `2026-02-28`, `2024-02-29`, `2027-01-01` |
| `daysFrom('2026-12-01', '2026-12-31x')`, `('2026-12-1', '2026-12-31')` | JS NaN; Swift nil |
| `daysFrom('2026-12-01', '2026-13-45')`; `addDays('2026-13-45', 1)` (computed, r04 `v237.mjs`, `v237b.mjs`) | JS NaN, `NaN-NaN-NaN`; Swift nil, nil |
| `daysFrom('2026-10-01', k)` and `addDays(k, 1)` for C-239's keys `k` = `'2026-10-18(T00:00'`, `'2026-(10-18'`, `'2026-10-18\0'` (computed, x04 `f5.mjs`) | JS 17, -273, 17; `2026-10-19`, `2026-01-02`, `2026-10-19`; Swift nil ×6 (C-239) |
| `daysFrom('2026-02-01', '2026-02-30')`, `('2026-11-31', '2026-12-31')`; `addDays('2026-02-30', 0)` (a day that rolls; computed, the same) | 29, 30; `2026-03-02` (both runtimes) |
| `goalPlan(weight, [day('2026-12-1', 800)], NOW)`: `originDay`, `points`, `t`, `pace`; `paceLine(…, fk, NOW)`, `paceRows` | JS `2026-12-1`, `[(0, 80), (NaN, 75)]`, NaN, `{ behind, expected 75, shown 75, behindBy 5, remaining 5, daysLeft NaN, elapsed NaN, span NaN, projected nil, reachDay nil }`, `5.0 kg behind the pace for Dec 31.`, `[{To get there, '5.0 kg in NaN months'}]`; Swift `2026-12-1`, `[]`, 0, nil, `''`, `[]` (C-237) |
| `goalPlan(t, BOOK_DAYS + [day('junk', 5)], NOW)`: `met`, `reachedOn`; `paceRows(…, fb, NOW)` | true, `junk`; JS throws a TypeError, Swift `[]` (2.21.9) |
| `lineAt([], 3)`; over `[(0, 3), (10, 13)]` at -1, 4, 12; over `[(0, 3), (0, 8), (10, 13)]` at 0 | nil; 3, 7, 13; 3 |
| `paceAlong([(0, 0), (100, 100)], t: 49, current: 60, baseline: 0, target: 100, today: '2026-06-01')` | `{ on, expected 49, shown 49, behindBy 0, remaining 40, daysLeft 51, elapsed 50, span 100, projected 120, reachDay 2026-07-05 }` |
| `paceAlong([(0, 10), (10, 0)], t: 5, current: 5, baseline: 10, target: 0, direction: 'decrease', whole: true)` | `{ on, expected 5, shown 5, behindBy 0, remaining 5, daysLeft 5, elapsed 6, span 10, projected 2, reachDay nil }` |
| the books line `[(0, 3), (181, 10), (365, 24)]`, `t: 350`, `current 23`, `baseline 3`, `target 24`, whole, `today '2026-12-17'` | the plan's pace above |
| `dayText` `'2026-12-31'`, `'2027-01-02'`, `''`, `'junk'`, `'2026-12-1'`, `'2026-13-01'` (`NOW`) | `Dec 31`, `Jan 2, 2027`, `''` ×4 |
| `whenText` `'2026-12-17'`, `'2026-12-16'`, `'2026-12-15'`, `'2025-12-16'` | `today`, `yesterday`, `Dec 15`, `Dec 16, 2025` |
| `planStartDay`: no `createdAt`, days `[2026-02-02]`; no `createdAt`, no days (`NOW`) | `2026-02-02`; `2026-12-17` |
| `reachAggOf` a journal count, `weight`, `books({reach})` | `sum`, `latest`, `latest` |
| `countsWhole`: Books, `weight`, a journal count, a time reach | true, false, true, false |
| `countsWhole` of a dataset field goal: field scale 0, scale 1, field missing, a rollup | true, false, false, false |
| `readsPerDay(books({reach, latest, period day}))`; with `direction decrease` | true; false |

Days that don't parse, and an aggregation that isn't a string
(`GoalPaceTests`, pinned by K2.2 wave 3's verification; Node 22, London;
2.21.2, 2.21.6, 2.21.9):

| Call | Expected |
|---|---|
| `goalPlan(books(booksGoal({ deadline: '2026-13-45T12:00:00Z' })), BOOK_DAYS, NOW)`: `deadlineDay`, `end`, `points`, `t`, `pace`; the checkpoints; `paceRows` | `2026-13-45`, `(2026-13-45, 24)`, `[]`, 0, nil (the JS: a NaN end and a `behind` pace); `[(reached, 2026-04-10), (reached, 2026-09-10)]`; `[]` |
| `booksGoal` with checkpoints `[{10, '2026-13-45T12:00:00Z'}, {20, iso('2026-09-30')}]`: `points`, `t`, `pace`; the checkpoints | `[(0, 3), (273, 20), (365, 24)]`, 350, `{ on, expected 23.347826086956523, shown 23, behindBy 0, remaining 1, daysLeft 15, elapsed 351, span 365, projected 23, reachDay nil }`; `[(2026-13-45, reached), (2026-09-30, reached)]` (the first sorts after Dec 31 as text, in both) |
| `booksGoal` with checkpoints `[{10, '2026-02-30T12:00:00Z'}]`: `points`; `expected` | `[(0, 3), (61, 7), (365, 24)]` (Mar 2 in both); 23.161184210526315 |
| `weight` over `[day(k, 800), day('2026-11-15', 790), day('2026-12-15', 780)]` for C-239's `k` = `'2026-10-18\0'`, `'2026-10-18(T00:00'`: `originDay`, `baseline`, `points`, `t`, `pace` | `k`, 80, `[]`, 0, nil (the JS: `[(0, 80), (75, 75)]`, behind by 2) |
| `books({ …booksGoal() without checkpoints, aggregation: ['sum'], countFrom: 'start' })`: `reachAggOf`, `buildsOverTime`; the plan's `agg`, `countFrom`, `current`, `baseline`, `whole`, `points`, `pace`; `canStartAgain` | `''` (the JS: `['sum']`), true; `''`, nil, 1, 3, true, `[(0, 3), (365, 24)]`, `{ behind, expected 23.136986301369863, shown 23, behindBy 22, remaining 23, daysLeft 15, elapsed 351, span 365, projected 0 }`; false |
| its `startAgainGoal(…, NOW)` | `startDate` 2026-12-17, `deadline` 2027-12-16, `countFrom: 'start'` and `aggregation: ['sum']` kept |
| a sum to 24 from `'0100-01-01T12:00:00.000Z'` to `'0100-12-31T12:00:00.000Z'`, 2 on 0100-02-10 and 0100-03-10, at `0100-06-01T12:00:00Z`: `startDay`, `originDay`, `deadlineDay`, `end`, `baseline`, `current`, `points`, `t`, `pace`; `canStartAgain` | `0100-01-01`, `0100-01-01`, `0100-12-31`, `(0100-12-31, 24)`, 4, 4, `[]`, 0, nil; false, pinned by `GoalPaceTests.aTodayThatDoesNotParse` (today's key `100-06-01` doesn't parse; the JS: `points` `[(0, 4), (365, 24)]`, `t` NaN, `pace` `{ past, short 20 }` from `'100-06-01' > '0100-12-31'` read as text, and `canStartAgain` true) |
| the same sum from `'2026-01-01T12:00:00.000Z'`, 2 on 2026-02-10 and 2026-03-10, at `NOW`, with a By when of `'0050-06-15T11:00:00.000Z'`; of `'+010000-12-31T12:00:00.000Z'`: `deadlineDay`, `end`, `baseline`, `current`, `points`, `t`, `pace`; `canStartAgain` (computed, r04 `v4.mjs` and a Swift probe of `GoalPace` as built; not yet in `GoalPaceTests`) | `50-06-15` (`stampDay` reads a local day), `(50-06-15, 24)`, 0, 4, `[]`, 0, nil; false (the JS: `points` `[(0, 0), (NaN, 24)]`, `t` 350, `pace` `{ behind, expected 24, shown 24, behindBy 20, remaining 20, daysLeft NaN, elapsed NaN, span NaN, projected null, reachDay null }`, `canStartAgain` false); `10000-12-31`, nil, 0, 4, `[]`, 0, nil; false in both (`'10000-12-31'` sorts before the origin as text, so there is no end) |
| the same with a By when of `'2026-12-31T12:00:00.000Z'`, at `'+010000-06-01T12:00:00Z'`; at `'-000005-06-01T12:00:00Z'`: `startDay`, `originDay`, `end`, `baseline`, `current`, `points`, `t`, `pace`; `canStartAgain` (computed, the same) | `10000-06-01`, `10000-06-01`, `(2026-12-31, 24)`, 4, 4, `[]`, 0, nil; false. `-5-06-01`, `-5-06-01`, the rest the same (today's key doesn't parse; the JS, each: `points` `[(0, 4), (NaN, 24)]`, `t` NaN, `pace` `{ behind, expected 24, shown 24, behindBy 20, remaining 20, daysLeft NaN, elapsed NaN, span NaN, projected null, reachDay null }`, `canStartAgain` false) |
| `checkpointRow` of a `reached` checkpoint (10) whose `reachedOn` is `'2026-10-18(T00:00'` or `'2026-10-18\0'`; `'2026-13-45'` (computed, f04 `v2.mjs`) | JS `Reached Oct 18`, Swift `Reached ` (C-239); `Reached ` in both |
| `checkpointRow` of a `next` checkpoint (10, no date) whose `toGo` is null, `fig` reading `Number(x) \|\| 0` (computed, the same) | `{ '10 books', '', '0 books to go' }` |

---

## 6. Open questions

1. **One record envelope.** 01-model defines `TrackerRef`/`RecordRef<V>` with
   typed lens values; 02-store keeps `RepoRecord { uri?, rkey, substrate?,
   space?, value: JSONObject }`. These utilities are specified over
   `TrackerRef`/`EntryRef`/`OccurrenceRef`; the coordinator should pick one
   (or have `RepoRecord` expose `trackerValue: TrackerValue` / `entryValue:
   EntryValue` lens views) before step 5 of section 4.
2. **`fmtShort` in a locale whose grouping separator is `.`** (de-DE):
   `fmtShort(1000, 0)` = `"1"` in JS (the trailing-zero regex eats `.000`).
   Replicate the bug, or strip only after the locale's decimal separator? The
   brief says "keep JS semantics exactly"; this spec recommends fixing it
   (strip only when the text contains the locale decimal separator) and needs
   the owner's yes.
3. **Reminders natively.** The web state machine has `ios` /
   `unsupported` / `unconfigured` states for browser push. Native local
   notifications need none of them; should the iOS setup row reuse
   `reminderRow` with fixed inputs (`support 'ok'`, `config 'configured'`),
   and should the device's times still be sent to the backend
   (`reminderSchedule`) for cross-device push, or only scheduled locally?
4. **Real-clock readers.** `soloFigure` (number branch) and
   `completionSnapshot` call the goal engine / `habitStreak` without `now`, so
   the web reads the real clock there while every other reader uses the `now`
   it was given. Swift passes `now` everywhere; confirm that is acceptable
   (results only differ when a caller passes a `now` that is not the present).
   **Update 2026-11-22:** at HEAD `soloFigure` passes `{ now }` and
   `leveling.deriveStats` reads streaks at `state.now`; only
   `completionSnapshot` still reads the real clock.
   **Update 2026-12-16 (ddecb23):** still so. `completionSnapshot` gained
   `{ partsState, prev }` (P8.3) but no `now`: its `deriveGoalStatus`,
   `projectProgress`, `resolveMilestones` and `habitStreak` calls read the
   real clock. Swift's `Completions.snapshot(_:_:now:partsState:prev:)`
   keeps `now`.
   **Update 2026-12-17 (the merge of #177, P9.2 and P9.3):**
   `completionSnapshot` now takes `{ partsState, prev, now }`, but only
   `goalPlan` (the checkpoints) reads `now`; `deriveGoalStatus`,
   `projectProgress`, `resolveMilestones` and `habitStreak` still read the
   real clock. Swift keeps `now` for all of them. `goalText.goalClause`
   (through `goalSpan`) and `goalWords` now read it too: `goalPace.dayText`
   prints a date's year when it is not the real clock's (2.10.4, 2.10.5).
   **Update 2026-12-17 (`7ad3c23`):** Swift's `GoalText.goalClause(_:now:)`
   and `goalWords(_:goal:now:)` take `now` and pass it to `goalSpan` and
   `GoalPace.dayText` (3.5), and every `GoalPace` function takes its `now`
   (3.12). The web still reads the real clock in those two, and
   `trackerStore`'s copy restarts a goal at `new Date()`. Their tests pin
   `now` in 2026 (5.14, 5.20).
5. **`findSessionConflicts` order.** JS iterates `entriesByTracker` in
   insertion order; Swift dictionaries are unordered. This spec sorts by
   tracker URI; confirm no screen depends on the store's insertion order
   (the conflicts toast shows the first).
   **Update 2026-12-18 (K2.2 wave 1):** settled by C-19 and C-20 and
   built so: trackers in URI order by code unit, the groups in the order
   their start was first seen.
6. **`targetCurrentScaled` with string values.** JS `e.value?.value || 0`
   would concatenate a string `value`; the web never writes one. Swift treats
   any non-number as absent (0). Accept.
   **Update 2026-12-18 (K2.2 wave 1):** built so, through
   `EntryRef.dayValue` (3.2), which reads a string `value` as nil in every
   metric: `"5"` counts as no value where the JS's `Number()` would count
   it.
7. **`levelWords()` with no argument** returns head `'undefined'` in JS (the
   bench asserts it). Swift's non-optional `level` cannot produce it; drop that
   one assertion.

---

## Verification log

Adversarial pass against the source (2026-10-20). Every scoped file was read
in full: the 30 `src/utils/*.js` modules, `src/constants/gamePresets.js`,
`src/constants/schemes.js`, `backend/lib/push-schedule.js`, plus the
out-of-scope helpers this spec quotes (`kinds.goalOf`/`GOALS_FOR_INPUT`/
`REACH_AGG_FOR_INPUT`, `kept.paceFor`, `connection.unitFor`/`hasConnection`,
`trackerSettings.goalScaleOf`/`goalMeasure`, `trackerDraft.clampText`/
`clampCategory`, `trackerPage.goalRowWords`). Values were re-run with Node
22.22.0 under `TZ=Europe/London` (and `America/Santiago` for the skipped
midnight) with throwaway scripts outside the repo; Swift snippets were
type-checked and run with swiftc 6.4.1 (Linux, `-swift-version 6`).

**Benches run:** `check-checkin-flow` 210/210, `check-checkin-setup` 33/33,
`check-reminders` 281/281, `check-tracker-models` 759/759 (hooks group skipped:
no esbuild), `check-timeprojgame` 139/139, `check-journalboard` 233/233,
`backend/scripts/check-push` 38 599/38 599. `check-checkin` passes every model
group, then stops at its last group on `import 'react'` from
`src/state/checkinDevice.js` (no `node_modules` here), so its final
store-facing assertions were not run.

**Completeness:** every `export` of every scoped file (230+ names, including
`APPENDING_KINDS`, `dailyCountEntries`, `BADGES_BY_ID`, `LAST_CLOCK_KEY`,
`NO_CATEGORY`, `REMINDER_KINDS`, the `CATEGORY_MAX_CHARS`/`MAX_CATEGORIES`
re-export) appears in sections 1 to 3. The one gap was
`backend/lib/push-schedule.js`, which was in scope but only mentioned.

**Claims checked (about 560), by category:**

| Category | Checked | How |
|---|---|---|
| JS local time and DST (2.0.1, 5.1, fact 2) | 15 | node, both zones |
| Check-in PRNG, seeds, LCG, random moments, slot instants | 32 | node + the Swift port run side by side (24-moment window past midnight identical) |
| Check-in model rules (rkeys, days, schedules, states, catch-up, hero, start, queue, streak) | 30 | code reading + node |
| Check-in flow words and vectors (5.4) | 48 | node |
| Check-in setup words and validation (5.6) | 26 | node |
| Reminders copy, row state machine, backend twin | 30 | code reading + node |
| Goal engine rows (5.8) | 38 | node, every row re-derived |
| Metrics (5.9) | 14 | node |
| Analytics, rollup grammar and errors, game analytics (5.10) | 42 | node |
| Goal form and goal words (5.14) | 46 | node |
| Readings, format, num, duration, dates, labels (5.11, 5.12, 2.0.2, 2.0.3) | 92 | node (incl. de-DE/fr-FR U+202F, en-GB/en-US date words) |
| Leveling, level words, schemes (5.13) | 47 | node |
| Time tracking, time entry, pace, clock (5.15) | 36 | node |
| Dataset (5.16) | 22 | node |
| Projects, steps, completions (5.17) | 16 | node |
| Games, scorecard, cricket, presets (5.18, 2.19.4) | 32 | node + verbatim catalog compare |
| Journal (5.19) | 16 | node |
| Swift mapping compiles (3.x) | 8 | swiftc 6.4.1 |

**Corrections made (old → new):**

1. Fact 7: rollup grammar "in 2.8.6" → "in 2.8.3" (2.8.6 does not exist).
2. 2.1.10: "A paused check-in has no catch-up" → true only for slots never
   started; a started, unfinished `times` occurrence stays `in-progress` with
   `catchUp` while paused (the record branch of `stateOf` precedes the pause
   check) and `catchUpFor` returns it (`reason: 'unfinished'`). Re-run in node.
3. 2.1.16: "Rules that follow (all asserted, section 5.1)" → "section 5.3"
   (5.1 is JSCalendar; the streak table is 5.3).
4. 2.2.2 `noLabelFor`: workout fallback `No ${name} ${when}` → the name is
   `lower(nameOf(tracker))` for every kind (`Yoga` → `No yoga today`).
5. 2.0.3 date-words table: `Mon 30 Jun / Mon, Jun 30` → `Tue 30 Jun / Tue, Jun 30`
   (30 June 2026 is a Tuesday; node prints the latter).
6. 2.9 `goalFormFrom`: "a goal of another type → `{}`" (read as the return
   value) → `g = goal.type === ctx.type ? goal : {}`, the form is still built
   from the defaults.
7. 2.11.4 `runningTotal` toggle row: `${count > 0} of …` (a boolean) →
   `${kept} of ${within.length || kept} done ${word}`, `kept` = in-period real
   values `> 0`.
8. 2.6.5 `targetFraction`: `denom === 0` → `!denom` (0 or NaN both take the
   `current === target ? 1 : 0` branch).
9. 5.2 DST random vector: "(the 02:03 local draw moved past the gap)" was
   wrong (`mood-sample` draws 14, 183, 310 minutes: 00:14 GMT, 03:03 BST,
   05:10 BST; none is in the gap) → corrected, and added the `'mood'` id
   vector whose 101-minute draw (01:41, in the gap) moves to 02:41 BST
   (`01:41Z`, `01:43Z`, `03:32Z`).
10. 5.4 fixture: `Run` "presets 5 km = 50 set, 10 km = 100 set" → the presets
    carry `label: '5 km'` / `'10 km'` (`scripts/preview/fixture.mjs`); without
    the labels `amountPicks` reads `5.0 km` / `10.0 km`, so the quoted
    expected values were not reproducible from the stated fixture.
11. 3.5 Swift: `GoalContext.bounds: (min: Double, max: Double)?` inside a
    `Hashable` struct does not compile → `RatingBounds` struct (verified).
12. 3.8 Swift: `ConflictChoice.options` tuple array inside a `Hashable`
    struct → `ConflictOption` struct.
13. 3.11 Swift: `ReminderSchedule: Codable` with `kind: ScheduleKind` does not
    compile (01-model `LexEnum` is not `Codable`) → `kind: String` raw
    (verified with swiftc).
14. 2.19.1 `markGlyph(c)`: added the `max(0, floor(Number(count) || 0))`
    normalization the code applies first.

**Added (omissions, semantics read from the source):**

- 2.5.1 and an inventory paragraph in 1.5 for `backend/lib/push-schedule.js`:
  the parity contract, `zonedInstant` (= the 2.0.1 algorithm with an explicit
  zone), `momentsForDay`, `nextMoment` (9-day lookahead, strict `>`),
  `isMoment`, `isStale` (30 min), `keepDueMoment`, `isPausedAt`, `freshVeto`,
  `reminderText` (verbatim regex and words), `reminderPayload` (`url
  /check-in/<id>`, `tag checkin-<id>`), the `normalizeScheduleInput` error
  strings and its 24-time cap, the server-only parts, and how the native
  planner maps them onto `UNNotificationRequest` (title, identifier,
  thread, user info, pause handled at planning time).
- 3.11 `Reminders`: `staleSeconds`, `notificationTitle`, `notificationThread`,
  `deepLink`, `isPausedAt`.
- 5.7: a backend-twin table (reminderText ×10, reminderPayload, zonedInstant
  ×4, nextMoment ×5, isStale ×2, isPausedAt ×3), every value re-run.
- 2.8.1 `findSessionConflicts`: groups within one tracker come in first-seen
  `startedAt` order (Map insertion order).
- 2.12.3: `formatCompact(null | NaN)` → `'0'`; `timeLabel('')` → `''`.
- 2.19.3 `roundRows` reads `session.value.rounds` only.
- 2.11.5 `weekNumberFigures`: `best` is `withUnit(fmtReal(best))`; `best`,
  `mean` null with no values; `kept`/`short` null without a goal type.
- Scope list at the top: the backend twin and `check-push.mjs`.

**Cross-spec conflicts (noted, not resolved):**

- `SessionConflict` is declared twice in the TrackerKit module: 02-store
  `Store/StoreTypes.swift` (`Codable`, nested `Session`) and this spec
  `Util/Analytics/Analytics.swift` (nested `Stop`). One owner is needed. The
  conflict order also differs: 02-store suggests sorting by
  `(trackerUri, startedAt)`; this spec sorts trackers by URI and keeps the
  JS first-seen `startedAt` order inside a tracker. Settled since: C-20
  (this spec's type, with `Stop`, made `Codable`; `timerConflicts` is
  recomputed, never stored) and C-19 (this spec's order); built so at
  K2.2 wave 1.
- 05-utils-trackers names this spec's types `Format` (`formatNum`,
  `formatReading`), `Duration` and `Goals` (`deriveGoalStatus`) in its
  dependency list and section 2.0.1, but `JSFormat`, `DurationText` and
  `GoalEngine` elsewhere (its section 4); this spec defines `JSFormat`,
  `DurationText`, `GoalEngine`.
- 06-utils-social expects `Rollup.rollupAstsFor` / `Rollup.astVars`; this spec
  puts them at `DatasetSchema.rollupAsts` and `Rollup.vars`. It also calls
  `DatasetSchema.fieldDisplay` as if static; here it is an instance method
  (it needs a locale for `formatNum`).
- `colorIdOf` (`trackerGlyph.js`) is specified by 05 (`labelOf(x) || 'grey'`)
  and also declared here as `TrackerLabels.colorIdOf`; pick one home.
- `RunningClock`, which `Clocks`, `TimeTracking` and `CheckinFlow` take, is
  declared in both 01-model and 02-store (`StoreTypes.swift`); and 02-store
  re-declares `Substrate` and `JSONValue` that 01-model owns.
- 01-model types the goal lens (`Goal.type: GoalType?`, `targetValue: Int?`,
  `Milestone.order: Int?`) while this spec needs the raw values (an unknown
  goal type is echoed, `direction` is compared as a raw string, `order` may
  be a string or `null`): the lens must expose `raw` (it does through
  `LexiconObject.raw`) and the ports must read it there.
- Open question 1 (one record envelope: `RecordRef<V>` vs 02-store's
  `RepoRecord`) still stands.

**Residual concerns:**

- `check-checkin.mjs` could not finish here (React import), so its last
  group was not re-run; the vectors of 5.2/5.3 were spot-checked (seeds, LCG,
  moments, rkeys, schedules, the paused catch-up) rather than all re-derived.
- The 5.2/5.3/5.11/5.17 rows that depend on the bench fixtures
  (`RECORDS`, the readings and kitchen fixtures) were taken on trust from the
  passing benches, not rebuilt; a Swift test author must port the fixtures
  exactly (labels, scales, dates) or the strings will drift (correction 10
  is an example).
- Date words through Foundation on Linux (swift-corelibs ICU) can differ from
  V8's ICU in punctuation (en-GB `Monday, 4 January 2027` vs
  `Monday 4 January 2027`); the tests must keep the benches' tolerant regexes.
- `formatNum`'s half-away-from-zero on the shortest decimal must be built by
  hand or with `Decimal(string: jsNumberString(abs(n)))`; `NumberFormatter`
  defaults would silently round half-even on the binary value.
- Native reminders cannot run the server's fire-time `freshVeto`/`isPausedAt`;
  the plan-time skip in 2.5.1 is a behaviour change for a pause set on
  another device while this one is offline (the iPhone would still fire
  until it next syncs). Open question 3 should decide whether the backend
  keeps sending push to iOS too.

---

## Update log (2026-11-22: web 80b1978 → 71efad6)

Every module in this file's scope was diffed against 80b1978
(`git diff 80b1978 HEAD -- <path>`) and the changed ones read at HEAD. Values
were re-run with Node 22.23.5 under `TZ=Europe/London` (and `en_GB` where a
row says so) with throwaway scripts in the session scratchpad; nothing in
the repo changed except this file.

**Sections changed, and the web source each now follows:**

- Front matter (benches): adds `check-you.mjs`, which now pins leveling read
  at a given `now`.
- Fact 14: the levels view is `sql/017`'s, re-created in `018`, `019`,
  `022` and `023` (`leveling.js`'s PARITY comment at HEAD; the SQL did not
  change, the old list of three was incomplete).
- 2.11.3 `trackerReading`, number toggle: out of `habitTarget` for a streak,
  else out of the days answered; `Not done yet ${scope}` with neither;
  `${kept} done ${scope}` past the target (`readings.js#trackerReading`).
  `runningTotal`'s toggle row is unchanged.
- 2.11.5 `soloFigure`: passes `{ now }` to `deriveGoalStatus`
  (`readings.js#soloFigure`).
- 2.14.2: `schemesUnlockedBetween` and `nextSchemeUnlock` have no caller
  (`leveling.js` comments).
- 2.14.4 `deriveStats` (changed again on 2026-12-31: §2.14.4 and §2.14.5a
  above stand): reads `state.now` (a valid Date, else the real
  clock) for `habitStreak` in `streakSum` and `bestStreak`; `useLeveling`
  passes its minute (`leveling.js#deriveStats`, `bestStreakOf`;
  `hooks/useLeveling.js`). Swift's `deriveStats(_:now:)` already had the
  parameter; the prose said the JS read the real clock.
- 2.14.6: the doc comment's example is "7 · Committed" now
  (`levelText.js`); behaviour unchanged.
- 2.14.7 `constants/schemes.js`: comments only at HEAD (nothing reads or
  sets `preferences.scheme`, the referral ladder leaves the scheme rung out
  per D-23, `isSchemeUnlocked` has no caller); the table and functions are
  unchanged, and the spec now says no screen uses them.
- 5.11: new vectors for the toggle reading (`floss` with nothing answered,
  the bench's `flossOpen`, a weekly `timesPerPeriod 3` streak, past the
  target, connected) and for `soloFigure` at `NOW` (including a
  `scope: 'current'` week goal that needs `now`). The existing row
  `floss → 1 of 1 done today` re-ran unchanged.
- 5.13: new `deriveLeveling` rows at a given `now` (the preview fixture's
  4160 XP, `bestStreak` 13 at its moment and 0 months later, XP the same).
- 6, open question 4: `soloFigure` and `deriveStats` now take `now`; only
  `completionSnapshot` still reads the real clock.

**Checked and found unchanged at HEAD** (no diff since 80b1978):
`checkin.js`, `checkinFlow.js`, `checkinFlowMerge.js`, `checkinSetup.js`,
`reminders.js`, `goals.js`, `goalForm.js`, `goalText.js`, `metrics.js`,
`analytics.js`, `dates.js`, `format.js`, `num.js`, `labels.js`, `pace.js`,
`clock.js`, `timeTracking.js`, `timeEntry.js`, `dataset.js`, `project.js`,
`projectSteps.js`, `completions.js`, `game.js`, `gameScorecard.js`,
`cricket.js`, `journal.js`, `constants/gamePresets.js`,
`backend/lib/push-schedule.js` and `backend/scripts/check-push.mjs`.
`duration.js` and `levelText.js` changed in comments only (the
`hoursSpaced` voice has no screen; the `levelWords` example title), so
2.12.2, 2.14.6's rules and their vectors stand. `trackerPageLog.js`'s new
header note (a check-in's amount card writes the day's total, the owner's
call of 2026-10-20) agrees with 2.2.4's `amountStart`, which did not
change; 00 I-37 can be closed on it.

**Benches run at HEAD, all green:** `check-checkin` 501,
`check-checkin-flow` 210, `check-checkin-setup` 33, `check-reminders` 281,
`check-tracker-models` 892, `check-timeprojgame` 139,
`check-journalboard` 234, `check-social-models` 355, `check-referrals` 21,
`check-welcome` 455, `check-trackers` 234, `check-glyphs` 29,
`check-home` 46, `check-you` 32, `check-shell` 708 and
`backend/scripts/check-push` 38 599 (`node_modules` is installed now, so
`check-checkin`'s last group, which the first pass could not run, passed).

**Not re-derived:** the section 5 vectors of functions with no diff (all of
5.1 to 5.10, 5.12, 5.14 to 5.19, and 5.11/5.13 apart from the rows above)
were not re-run one by one (their benches pass); the fixture-dependent rows
still rest on the benches, as the residual concerns above say.

## Update log (2026-12-16: web 71efad6 → ddecb23)

I diffed every module in this file's scope against 71efad6 (`git diff
71efad6..HEAD -- <path>`), read the 14 changed ones in full at HEAD
(ddecb23), and read their Phase 8 dependencies at HEAD for the names
cited: 07's `units.js`, `figures.js` and `figureHelpers.js`, 08's
`fieldPrivacy.js`, and 09's `workout.js`, plus `trackers.js` for
`isSpaceDescriptor`. Vectors come from the benches at HEAD and from
throwaway scripts in the session scratchpad (`vec1.mjs` to `vec4.mjs`,
named on each row). They ran with Node 22.23.5, `TZ=Europe/London` and
`en-US`, or `en_GB` where a bench's child sets it. Nothing in the repo
changed except this file. Units, metrics, privacy, areas and workouts are
cited to 07, 08 and 09 by spec and JS name only.

| Section | Change | Web source at HEAD |
|---|---|---|
| Front matter | Benches added: `check-workouts`, `check-friends` and `check-spaces` (through re-exports); `check-you`'s area split. A paragraph citing 07, 08 and 09 | `scripts/check-*.mjs` |
| 0 | "Fifteen" became "seventeen" facts. Fact 14 gains the folder split (Areas, Circles you named) and an import's XP. New fact 16: a measured figure converts only in words. New fact 17: a goal over a private column waits for the parts | `leveling.js`, `figures.js` (header), `project.js#goalPartsHold`, `completions.js` |
| 1.2 | `isWorkout` renamed `isLiftForm`. New `importedRowsOn` and `amountSeed`. `QuickPick.stored`; `rowDetail`'s `tracker`; Phase 8 deps | `checkinFlow.js` |
| 1.6 to 1.11 | `goalForm`'s `tracker?`, `spec` and `prev?`; the signature's unit; Phase 8 deps of goals, goalText and readings; `findSessionConflicts`' note | `goals.js`, `goalForm.js`, `goalText.js`, `analytics.js`, `readings.js` |
| 1.12 | `routeDayWords`, `clockText`, `parseClock`, `namesWords` | `dates.js`, `duration.js`, `format.js` |
| 1.13 | `groupNames`; the Areas and Circles you named sources | `leveling.js` |
| 1.15 | `MOVING_ERROR`, `inferRollupDimension`, `movingError`; options on 14 functions | `dataset.js` |
| 1.16 | `goalPartsHold`; `partsState` through steps and progress; `completionSnapshot`'s `{ partsState, prev }` | `project.js`, `projectSteps.js`, `completions.js` |
| 2.2.1 to 2.2.7 | Lift form vs workout. A workout's question, no, foot hint, rows, header and readings in its sport's words. A measured amount's question, step, picks, start, seed, header and readings in the viewer's units. `importedRowsOn`. `privacySentence` names a form's off-profile and private columns, then appends `SpaceCopy.notEncrypted` | `checkinFlow.js` |
| 2.6 | The bag's `figure`. A measured goal's label is in the viewer's units while its numbers stay the record's. A range with no reading reads `'(5–7)'` | `goals.js` |
| 2.8.1 | `findSessionConflicts` skips rows that are not time sessions (`trackerKind` other than `'time'`, or a `fields` array) | `analytics.js` |
| 2.9 | `measuredBinding`; a workout's count noun and no totals; `goalContext`'s `spec`, `figure`, `measured`, `step` and `decimals`; `figureText` and `storedFigure`; `goalFromForm`'s `prev`; the signature's `\|unit`; the measured pace | `goalForm.js` |
| 2.10 | `goalClause`, `specLine`, `goalWords` measured | `goalText.js` |
| 2.11 | `trackerReading`, `runningTotal`, `entryText`, `soloFigure`, `figureFor`, `weekNumberFigures`, `itemReading` measured | `readings.js` |
| 2.12.1 to 2.12.3 | `routeDayWords`; `clockText` and `parseClock`, with gotchas; `namesWords` | `dates.js`, `duration.js`, `format.js` |
| 2.14.4, 2.14.5 | `groupNames`; the folder split; workouts and imports | `leveling.js` |
| 2.17 | Constants; units, private columns and moving time through the module; `inferRollupDimension`'s degree walk | `dataset.js` |
| 2.18 | `goalPartsHold`; a step's `held`; `linkedNote`'s unavailable line; `completionSnapshot` keeps `prev` for a held goal | `project.js`, `projectSteps.js`, `completions.js` |
| 3.1 | File table rows; the "Phase 8 inputs" convention (the viewer, the parts state, 07 and 09's placeholders) | |
| 3.2 to 3.11 | `viewer: UnitsViewer` on `CheckinFlow`, `GoalEngine`, `GoalText`, `GoalFormModel`, `Readings` and `DatasetSchema`. Statics that read a figure became instance methods. New: `AmountSeed`, `QuickPick.stored`, `GoalBinding.figure`, `GoalContext`'s five fields, `ProjectContext.partsState`, `LevelStats.groupNames`, `XPSource.each`, `LevelingInput.folders: [FolderRef]`, `FieldDraftRow`'s `dimension`, `unitPick` and `visibility`, `HeadlineMeasure.opts`, `ResolvedMilestone.held`, `goalPartsHold`, `importedRowsOn`, `movingError`, `inferRollupDimension`. `findSessionConflicts`' comment | the JS signatures above |
| 4 | Each step's 07, 08 and 09 dependencies; the four waves; why the JS import ring is harmless in one Swift module | the imports at HEAD |
| 5.4, 5.8, 5.10 to 5.14, 5.16, 5.17 | New vectors (each block names its bench or script) | the benches at HEAD; `vec1.mjs` to `vec4.mjs` |
| 6, question 4 | `completionSnapshot` still reads the real clock; `now` is kept in Swift | `completions.js` |
| 2.11, 5.2, 5.14, 5.17 | Six older table rows had bare pipes inside code spans, which split their cells; they are now escaped as `\|`. No value changed | |

**Checked and unchanged.** These have no diff since 71efad6:
`checkin.js`, `checkinFlowMerge.js`, `checkinSetup.js`, `reminders.js`,
`metrics.js`, `num.js`, `labels.js`, `levelText.js`, `pace.js`, `clock.js`,
`timeTracking.js`, `timeEntry.js`, `game.js`, `gameScorecard.js`,
`cricket.js`, `journal.js`, `constants/gamePresets.js`,
`constants/schemes.js`, `backend/lib/push-schedule.js` and
`backend/scripts/check-push.mjs`. So 2.1, 2.3 to 2.5, 2.7, 2.13, 2.14.1
to 2.14.3, 2.14.6, 2.14.7, 2.15, 2.16, 2.19, 2.20 and their vectors stand.
The free-text rows of 5.4, 5.8, 5.11, 5.14 and 5.16 still hold: every
measured branch falls back to the old path, and the benches assert those
rows unchanged.

The benches below ran at HEAD, all green:

- **Run directly:** `check-checkin-flow` 374, `check-tracker-models` 1417,
  `check-timeprojgame` 171, `check-trackers` 810, `check-checkin-setup`
  33, `check-reminders` 281, `check-journalboard` 334,
  `check-social-models` 322, `check-welcome` 501, `check-glyphs` 32,
  `check-units` 719, `check-metrics` 1061, `check-private-fields` 2938,
  `check-areas` 322, `check-workouts` 672.
- **Run through a scratch `react` / `react-router-dom` stub** (no
  `node_modules` here): `check-checkin` 501, `check-home` 56,
  `check-shell` 591, `check-you` 51, `check-friends` 77, `check-spaces`
  82.

**Not verified.**

- No Swift was compiled; this environment has no Swift toolchain.
- `check-referrals` needs esbuild and was not run. Its BADGES and XP rows
  did not change in the JS.
- `backend/scripts/check-push.mjs` was not run; the code it tests has no
  diff.
- The esbuild-bundled groups of `check-tracker-models` and `check-spaces`
  were skipped.
- 07 and 09 were not in the tree when this update was written. 07 landed
  before the verification below, which aligned 04's names to it
  (`FigureSpec` became 07's `FigureHolder`). 09 is still missing, so
  `Workout` stays a placeholder and 04's citations of 09 JS names were
  checked against the JS only.
- The measured fixtures of 5.8, 5.11 and 5.14 are scratch constructions:
  they are the JS's output, but no bench asserts them. The scripts stay in
  the session scratchpad, not the repo.

**Verification (adversarial), 2026-12-16.** A second pass checked about
270 claims against `ddecb23` (HEAD differs from it in `src/` only in
`legal.js`, `useSupportInfo.js` and `SettingsRows.jsx`, out of scope). It
diffed all 14 changed modules from 71efad6 and found every export in §1,
including checkinFlow's 59 and all of dataset's. It compared each
module's `import` lines with §1's Phase 8 deps. It re-ran the vectors with
Node 22, `TZ=Europe/London` and `en-US`, from a `git archive` of
`ddecb23`, in its own scratch scripts (`vA.mjs` to `vG.mjs`):
- 5.8's measured goals and 5.11's measured readings, every row;
- 5.12's `clockText`, `parseClock`, `routeDayWords` and `namesWords`;
- 5.13's `groupNames` and `computeXp`;
- 5.14's measured, Lifts and workout goal forms;
- 5.16's and 5.17's Phase 8 rows;
- 2.6.6's range strings and 2.12.2's gotchas.

5.4's measured, workout, `importedRowsOn` and `privacySentence` rows and
5.10's `findSessionConflicts` rows were read against the bench assertions
they cite. 04's file paths, suites and the 07 and 08 type names were
checked against 00 §4, 07 and 08.

Corrections, one per line:

- 1.2: checkinFlow's 07 deps add `figureDecimals` and
  `storedToDisplayNumber`, and drop `displayToRecord`, which it does not
  import. It does not import 09's `WORKOUT_FALLBACK` either; that reaches
  it only through `sportOf`.
- 1.8 and 1.11: goalText and readings also import 07 `figures.isMeasured`.
- 1.15: dataset's 07 deps are `measuredFigureStored` and
  `storedToDisplayNumber`, not `recordToDisplay`. It does not import 09's
  `isWorkout`.
- 2.12.1: `routeDayWords`' callers are 05 `trackerPage`
  (`historyItems`, `latestRoute`), 05 `boardTiles`' workout tile and 06
  `friendsFeed#cardRoute`, which re-exports it. The draft named "09's
  `RouteFigure` callers".
- 2.12.2, 2.17 and 5.16: a moving time of `'0.004'` is left out, and
  `movingError` gives `MOVING_ERROR`, because 09 `parseMoving` refuses
  anything `<= 0`. Nothing writes 0 seconds. Two rows were added to 5.16.
  The owner question I-62, which said a 0 was written, is
  withdrawn.
- 2.14.4: the bench's four-rows workout vector is hand-logged, not an
  import. `importWorkouts` is 02's store, not 09's. A real import vector
  was added to 5.13: auto rows over two days, a backfill and a hand log
  give `entries 1, autoEntries 2, activeDays 2`, xp 46.
- 3.1 and 3.5: 07 now exists. `FigureSpec` became 07's `FigureHolder`, a
  struct, not a protocol, in `GoalContext.spec` and
  `GoalFormModel.context(spec:)`. The viewer has no default (C-156)
  and comes from 02's `TrackerStore.unitsViewer`. The draft gave
  `UnitsViewer` a default. Only `Workout` (09) is still a placeholder.
- Update log: "Not verified" and C-138 now say the same.

Still unverified:
- No Swift was compiled.
- 09 is not written, so `Workout` and the 09 names are checked against
  `workout.js` only.
- 02's `TrackerStore.unitsViewer` is cited as 07 names it; 02 was not
  read.
- The esbuild groups and `check-referrals` were not run.
- §4's step numbers within the waves were not re-derived. The import
  ring it names was confirmed.
- 2.2.6's "17.3 of 20 km" agrees with the bench, whose goal is 20 km,
  though a JS comment says 40. It was left as is.

### Reconcile (2026-12-17: web ddecb23 → 2ac5180, and what the build found)

No module in this file's scope changed between `ddecb23` and `2ac5180`
(`git diff ddecb23 2ac5180` over every path in the front matter, the
benches it names, `trackerGlyph.js` and `workout.js`). Three benches it
cites did, outside its rows: `check-you`'s sign-out words (05 and 13),
`check-social-models`' invite text (06) and `check-preview-social`'s count
of lazy screens (the Accounts sheet; its XP row, 4162, is unchanged).
`state/checkinDevice.js`, which 3.11's `CheckinDevice` mirrors, changed
only in `forgetCheckinDeviceAccount`'s `keepSubscription` (02's); the
settings' shape is unchanged. P9.1 (#173) reaches this file only through
the account change; #172 not at all. The rest is the build (K1.1, K1.3, K1.4,
K1.2's `TrackerRef`), 00's renames and the other specs' rulings. Vectors
re-run with Node 22, `TZ=Europe/London`, in scratch scripts; `swift test`
on `JSCalendarTests`, `JSFormatTests`, `LabelsTests` and `RecordKeyTests`
passed (43 tests).

| Section | Change | Rests on |
|---|---|---|
| 0, facts 2 and 15 | MakeFullYear in `make`, not in `makeRaw`; `now:` and `cal:` with no default | `JSCalendar.swift`; C-31 |
| 2.0.1 | The setter and local-parse rows go through `makeRaw`; `parseLocal(day:hour:minute:)`; the Calendar paragraph: `cal:` with no default, date words on the locale's own calendar | `JSCalendar.swift`, `JSCalendarTests`; Node |
| 2.0.2 | The built `formatNum` over 06's `JSLocaleNumber`; `NumberSymbols` from the identifier, cached by it | `JSFormat.swift`, `JSLocaleNumber.swift` |
| 2.0.3 | Four rows, 14 templates (`MMMdy`'s caller is 06 `challengeView`); `hour: 'numeric'` is one letter ("8:05"); `"Invalid Date"`; the cache per (identifier, zone, template); the identifier alone; no calendar keyword (th-TH, fa-IR) | `DateWords.swift`, `JSFormatTests`; Node |
| 2.1.2 | `ymd` reads back through `make`, so years 0000 to 0099 are not days | `checkin.js`; Node |
| 2.1.4 | `CheckinLCG` → `CheckinPRNG.LCG`, `seed` inside `CheckinPRNG` | 00 §5 |
| 2.1.5 | `occurrenceRkey(checkinId:date:n:)` and `isValidCheckinId` are 01's free functions; `n: Int?`; a real day of a year 100 or later | `RecordKeys.swift`, `RecordKeyTests`; 00 §5 |
| 2.2.2 | A workout's words through `Workout.sportEntry(of:)`, read in `noLabelFor`, `footHintFor`, `sessionRows` and `answerReading` | C-183; `checkinFlow.js` |
| 2.5.1 | Native mapping defers to 03 §2.9: `Reminders.notificationTitle` and `notificationThread`; identifier `checkin.<id>.<date>.<n>`; the finished lookup by `occurrenceRkey`; an account change re-plans | 03 §2.9; 00 §5; C-197 |
| 2.9 | `workoutOf`'s Swift form | C-183 |
| 2.12.3 | `"Invalid Date"` in `relativeTime`, `timeLabel`, `dayLabel`; `now` with no default | `format.js`, `JSFormat.swift`; Node |
| 2.13 | The Swift note: `TrackerLabel`, `colorIdOf` homed here, the `TrackerRef` overloads | C-23; `Labels.swift` (K1.4, K1.2) |
| 2.16.1 | The clock memory across a switch and a sign-out | `clock.js`; 12 §1.6; 03 §2.2a |
| 2.18.3 | Completions across an account change | 11 §2.11; C-197 |
| 3.1 | The DateWords and Labels rows; the test paths; 09's names in the Phase 8 inputs (which take a `WorkoutSubject`); the account, a convention of its own; the placeholder sentence dropped | 00 §4.6; C-183; C-127; C-197 |
| 3.2 | `JSCalendar` (no default, `makeRaw`, `gregorian`), `JSFormat` (`cal:`, `invalidDate`), `DateTemplate` (14), `DateWords` (`cal:`) as built | K1.1; 00 §5; C-31 |
| 3.3 | Labels as built | C-23; K1.4 |
| 3.4 | `Metrics`' `now: Date = Date()` defaults removed | C-31 |
| 3.5 | `GoalStatus.stopped` | C-153 |
| 3.6 | The `FeedItem` placeholder → 06's `FeedItem` | 00 §5 |
| 3.11 | The two statics → 01's free functions; `TrackerChoice.color` and `OrderRow.color` are `TrackerLabel` | 00 §5; C-23 |
| 4 | Rows 10, 15, 18, 20 name 09's and 01's functions; row 12 06's `FeedItem`; row 11 08's `PartsState`; row 21 step 3's `colorIdOf`; what is built | the build; C-169; C-23 |
| 5.1 | Two-digit years, `makeRaw` | `JSCalendarTests` |
| 5.2 | `occurrenceRkey` rows in `RecordKeyTests`; years under 100; `n` 1.5 and `'1'` JS only; `isDay` of years under 100 | `RecordKeyTests`; Node |
| 5.12 | `timeLabel`'s one hour letter; `Invalid Date`; empty input | `JSFormatTests`; Node |
| Update log | C-138 now names 09's types and the account switch | C-183; C-127; C-197 |

### For 00 and the README

**New Swift files for 00 §4.** None. Every addition lives in an existing
04 file:

- `Util/Duration.swift`: `clockText`, `parseClock`.
- `Util/Dates.swift`: `routeDayWords`.
- `Util/Core/JSFormat.swift`: `namesWords`.
- `Util/Checkin/CheckinFlow.swift`: the new `AmountSeed` type.
- The existing goal, readings, leveling, dataset, project and
  completions files.

The suites are the same. `DurationTests`, `DatesTests`, `JSFormatTests`,
`GoalEngineTests`, `GoalFormTests`, `GoalTextTests`, `ReadingsTests`,
`AnalyticsTests`, `LevelingTests`, `DatasetTests`, `ProjectTests`,
`ProjectStepsTests`, `CompletionsTests` and `CheckinFlowTests` gain the
5.x rows above.

**Renames and signature changes for 00 §5.**

- `CheckinFlow.isWorkout` → `CheckinFlow.isLiftForm` (JS `isLiftForm`;
  09's `isWorkout` is a different predicate).
- These statics become instance methods, because they read the units
  viewer:
  - `CheckinFlow.question` and `CheckinFlow.step`;
  - `GoalFormModel.resolveBinding`, `bindingOptions` and `context`;
  - `DatasetSchema.rowToDraft`, `draftToFields`, `missingRequired`,
    `fieldHead` and `fieldKeyLine`.

  05's `TrackerForm.questionFor` (over JS `checkinFlow.questionFor`) and
  any 11 or 12 caller now need a `CheckinFlow` value, or the viewer to
  build one.
- `LevelingInput.folders: Int` → `[FolderRef]`.
- `GoalFormModel.goalFrom(_:_:)` gains `prev:`;
  `Completions.snapshot(_:_:now:)` gains `partsState:` and `prev:`.

**Proposed rulings.**

- **C-138 (the units viewer is a value, passed in; 04's part of
  07's C-156).** Every 04 type that prints or types a measured
  figure holds `viewer: UnitsViewer` (07's value: the system and the
  reader's DID) as a stored property beside `cal` and `locale`, with no
  default, and passes it as `viewer:` to each 07 call. These are
  `CheckinFlow`, `GoalEngine`, `GoalText`, `GoalFormModel`, `Readings`
  and `DatasetSchema`.
  - JS's module-level `setUnitsViewer` registry is not ported (07's
    C-156; 05's C-142 says the same for 05). The composition
    root builds these models from 02's `TrackerStore.unitsViewer`.
  - A viewer change rebuilds these values; they are cheap structs.
  - 07's names are used as 07 settles them: `UnitsViewer`, `FigureHolder`
    (04's draft placeholder `FigureSpec`; a struct, so a `TrackerRef`
    passes `FigureHolder(trackerRef)`), `FigureOpts`, `FieldRef`,
    `Figures` and `FigureHelpers`. 09's are used as 09 settles them
    (C-183): `Workout`, whose functions that read a tracker take a
    `WorkoutSubject` and have a `TrackerRef?` overload, and a resolved
    `Workout.Sport` (`sportEntry(of:)`).
  - An account switch (P9.1, 03 §2.2a: the same stores rebound in
    process, 02's C-127) is a viewer change, since the DID changes:
    the composition root rebuilds these values from the rebound store
    (C-197), and every per-account input (the device settings, the
    clock memory, the parts state) is the active account's.
  - `serializeFields` and `fieldsToRows` take `system: UnitSystem` (01)
    explicitly, as 05's `buildFields` does.
- **C-139 (the parts state defaults, never optional).** 04 takes 08's
  `PartsState` and `PartsHold` as they are. Every 04 parameter is
  `partsState: PartsState = PartsState()`, not an optional: JS's absent
  argument reaches 08's defaults (`read: false, reachable: true`), so
  "not passed" and "not read yet" are one state. A caller that knows
  nothing waits (`'loading'`).
- **C-140 (leveling reads the folder records).**
  `LevelingInput.folders` is `[FolderRef]`, the store's `state.folders`
  (never a folder part, which is not in it). `groupNames` is counted with
  05's `TrackerList.isSpaceDescriptor`. 13's `LevelingModel` passes the
  records.
- **C-141 (two `parseClock`s, never a free function).**
  `CheckinModel.parseClock` (`'HH:MM'` → minutes of the day) and
  `DurationText.parseClock` (a typed duration → seconds) keep their
  types' names. Neither is exported as a top-level `parseClock`.

**Owner questions.** None. (The draft's I-62, a moving time of
`'0.004'` minutes written as 0 seconds, was withdrawn by the
verification: 09 `workout.parseMoving` refuses it, so nothing writes 0.)

**Build-plan items (README Phase 2).**

- **K2.1** also ports `DurationText.clockText` and `parseClock`,
  `Dates.routeDayWords` and `JSFormat.namesWords` (04 §4, wave 1). 07 and
  09 read the first two.
- **New, between K2.1 and K2.2:** 07's `units`, `figures` and
  `figureHelpers`, and 09's `workout` (04 §4, wave 2). 04's Phase 8
  branches need them to compile.
- **K2.2 and K2.4:** the measured goal engine, goal form and words, and
  `DatasetSchema`'s units, columns and moving time (wave 3). Then
  `Readings`, `ProjectModel`, `ProjectSteps` and `Completions`, with 08's
  `FieldPrivacy` and 07's `trackerMetrics` (wave 4). In JS these import
  one another in a ring, so write and test them together.
- **K2.3:** `CheckinFlow`'s measured and workout cards and
  `importedRowsOn` come after wave 2; `privacySentence`'s column sentence
  comes after 08 (wave 4).

Added by the reconcile:

- **New Swift files for 00 §4.** None.
- **Renames for 00 §5, now applied here.** `LabelID` → `TrackerLabel`
  (`colorIdOf -> TrackerLabel`; `TrackerChoice.color`, `OrderRow.color`);
  `CheckinLCG` → `CheckinPRNG.LCG`; the Readings `FeedItem` placeholder →
  06's `FeedItem`; `CheckinModel.occurrenceRkey`/`isValidCheckinId` →
  01's free functions; `JSFormat`'s and `DateWords`' `timeZone:` → `cal:`;
  `JSCalendar.init`'s and `Metrics`' defaults dropped (C-31); 09's
  `Workout`, `WorkoutSubject`, `Workout.Sport` for 04's placeholder.
- **Pitfalls for 00 §6.4.**
  - `JSCalendar.make` reads a year 0…99 as 1900 + y, as `new Date(y, …)`
    does; `startOfDay`, `adding*` and `parseLocal` go through `makeRaw`,
    which doesn't, as the setters and the ISO parse don't. A day check
    that reads back through `make` (`isDay`, `ymd`) rejects years under
    100.
  - `hour: 'numeric'` prints one hour letter ("8:05" in en-GB):
    `DateWords.numericHour`, not the locale pattern's "08:05".
  - A locale is its identifier alone (`Locale(identifier:)`), with any
    calendar keyword dropped: never `Locale.current`'s user preferences
    or the iOS Calendar setting. Date words use the locale's default
    calendar (Buddhist years for th-TH).
  - An Invalid Date prints `"Invalid Date"` where the JS calls
    `toLocale*String` on it (`JSFormat.invalidDate`).
- **Rulings.** C-138 changed: 09's names are settled (C-183),
  and an account switch (the same stores rebound in process, 02's
  C-127) is a viewer change that rebuilds 04's values
  (C-197). No new `C-new` or `I-new`.
- **Conflict for 00.** C-164 first named `DateTemplate.monthYearLong
  = "yMMMM"`; the build has `monthLongYear = "MMMMy"` (K1.1, 07
  `trackerMetrics`' case). This file and 07's reconcile follow the build;
  00 should take the built name (settled by the fold: C-164 now
  names `monthLongYear`). Related, not a conflict: 05 §2.0.5
  writes the skeletons `yEEEEdMMMM`, `EEEdMMM` and `yEEEdMMM` where the
  built cases are `weekdayDayMonthYear`, `weekdayMonthDayShort` and
  `weekdayMonthDayYearShort` (the same option sets).
- **README build plan.** K1.1 built 04 §2.0, §3.2 and §5.1
  (`JSCalendar`, `JSFormat`, `DateWords`, `DayValue`), and K1.4 built
  `Labels` (04 §3.3). K2.1 ("Dates, durations, number formats") is now
  `Dates`, `DurationText`, `NumMath` and `Schemes` (04 §4 steps 3 and 4):
  the number formats are built, and so is `JSFormat.namesWords`, which
  the build-plan items above still give K2.1.

### Build (2026-12-17: TrackerKit K2.1, what the build found)

K2.1 built 4's steps 3 (the rest) and 4: `Util/Dates.swift`,
`Util/Duration.swift` (`DurationText`), `Util/NumMath.swift` and
`Model/Schemes.swift`, with `DatesTests`, `DurationTests`,
`NumMathTests` and `SchemesTests` (53 tests in 4 suites; the package at
480 in 45). Each section below now says what was built and why; the
vectors added were re-run with Node 22, `TZ=Europe/London`.

| Section | Change | Rests on |
|---|---|---|
| 2.12.1 | Build (2026-12-17): `parseDayKey` reads V8's date-only forms (`+002026-10`, the range checks, how an invalid key prints); `dateToIso` through `JSCalendar.parseLocal(day:)` (`makeRaw`, so year 50 stays 50); `plusDays` prints NaN-NaN-NaN and works on the day count; `shortDate` reads and prints in `cal`'s zone; `weekdayName` takes a `Date` or a key; `groupByDay`'s `DayBlock.date` is `String(value)` and its table own keys only; where the built Swift still differs | `Dates.swift`, `DatesTests`; C-179; Node |
| 2.12.2 | Build (2026-12-17): `hmsToSeconds` returns `Int`, 0 for NaN, ±∞ or past `Int` (the goal form can send them); `parseClock` past `Int` is nil | `Duration.swift`, `DurationTests`; Node |
| 2.12.4 | Build (2026-12-17): `initials` cuts UTF-16 code units through `JSText.utf16Prefix` and drops a cut surrogate; the combining-mark rows; `uppercased()` matches `toUpperCase` here | `NumMath.swift`, `NumMathTests`; C-60; Node |
| 3.1 | Build (2026-12-17): `SchemesTests` sits in `Util/` though its source is in `Model/` | the build |
| 3.2 | Build (2026-12-17): two K1.1 gaps left for a K1.1 follow-up: `DateWords` is Julian before 1582 (`gregorianStartDate = Date.distantPast` fixes it) and `JSEpoch.localMs` clamps its month and day at ±10⁸ (`addingDays`, `addingMonths`, `shiftWeek`) | the K2.1 verify; Node |
| 3.3 | Build (2026-12-17): built at K2.1; public inits on `WeekColumn`, `WeekWindow` and `DayBlock`, `DayBlock` `Hashable`; `weekdayName(_ d: Date)`; the comments on `parseDayKey`, `shortDate`, `hmsToSeconds`, `parseClock` and `initials` | `Dates.swift`, `Duration.swift`, `NumMath.swift` |
| 3.7 | Build (2026-12-17): `Schemes` built at K2.1; `ColorSchemeDef`'s public init; `ColorSchemes.ids` (`SCHEME_IDS`) | `Schemes.swift`, `SchemesTests` |
| 4 | Build (2026-12-17): steps 3 and 4 built (53 tests); wave 1 ends with steps 5 to 7 (`Metrics`, `Rollup`, `Analytics`, `GameAnalytics`), which the README's K2.2 takes; wave 2's K2.1a and K2.1b are built | README; 07; 09 |
| 5.12 | Build (2026-12-17): seven rows built at K2.1 (`initials` astral and combining, `dateToIso` 0000 and 0050, `+002026-10`, `parseDayKey`'s range edges and 2026-02-31, an invalid key's print, `plusDays(-100_010_000)`, `hmsToSeconds` of Infinity and 1e20) | `DatesTests`, `DurationTests`, `NumMathTests`; Node |
| Front matter, 1.2, 1.6, 1.7, 1.8, 1.12, 1.14, 1.16, 2.2.4, 2.2.6, 2.2.7, 2.6.5, 2.9, 2.10.1, 2.10.4, 2.10.5, 2.11.6, 2.12.1, 2.15, 2.18.3, 3.1, 3.3, 3.5, 3.8, 4, 5.12, 5.14, 5.15, 6 (4) | Merge (2026-12-17): P9.2 and P9.3 (D-30) carried in from #177 at the merge of main into this branch. `goalForm.js`'s By when, checkpoints, `startDate`, `countFrom` and what the form doesn't edit (`reachKept`), written over 2.9's Phase 8 figures (`figureText`, `stored()`), with its helpers and the eight new exports; `completions.js`' `now`, `checkpoints`, `goals`, `checkpointKey`, `goalSignature` and the checkpoint event, over 2.18.3's held goals; `dates.js`' `dayStamp` and `stampDay`; `pace.js` without `targetPace` (3.8 and 5.15 too); `kept.paceFor`'s count and period; `goals.js`' `countFromDay` and the reach's window from it; `goalText.js`' `stampDay` reads, `countNouns`, `countText`, `goalSpan`, and `goalClause`'s and `goalWords`' dates; `checkinFlow.js`' `dailyTarget` (no total in all), and `cardMeta`'s and `answerReading`'s pace. Still to carry (all carried by the Update (2026-12-17: web 7ad3c23) at the end of this log): `goalPace.js` itself (named, not specified), `goals.goalSeriesDays`, 05's `trackerPage.paceReading` and `paceClause`, and the Swift API for `GoalText`'s P9.2 words and the check-in's pace (only `GoalEngine.countFromDay` is in 3.5). Vectors still to carry (carried there too): check-checkin-flow's four `pace:` groups (5.4), check-timeprojgame's checkpoint groups (`completionSnapshot` and `checkpointKey`, `completionEvents`, `goalSignature`'s edit baseline, held parts, `completionTitle`'s "Halfway reached" and "Checkpoint reached"; 5.17), check-tracker-form's three goal-form groups (a reach keeping its cadence, a time tracker's checkpoints in hours, `countFrom`; 5.14) and check-goal-pace's `countFrom` groups (5.8) | `goalForm.js`, `completions.js`, `dates.js`, `pace.js`, `kept.js`, `goals.js`, `goalText.js`, `checkinFlow.js` on main (42a9fe7); `check-goal-pace` 405/405, `check-tracker-models` 1631/1631, `check-checkin-flow` 415/415; Node |
| 2.12.1, 3.3, 5.12 | Build (2026-12-17, at the merge of `42a9fe7`): `Dates.dayStamp` (static, as it reads no zone) and `stampDay` built, each with a `raw: JSONValue?` overload for the JS's `String(x \|\| '')`; `stampDay`'s pattern is the internal `noonStampDay`, anything else `isoToDate`. Five `DatesTests` (`dayStampRows`, `dayStampOfRawValues`, `stampDayRows`, `stampDayWhereV8ReadsMore`, `stampDayReadsBackDayStamp`); 5.12's five built rows. Differential run against Node 22: `dayStamp` 98,923 cases, none differ; `stampDay` 83,352 in 12 zones, 280 per zone differ, all in its `isoToDate` half (what `JSDate` `.model` refuses and V8 reads: rolled days, `0001-13-01`, the legacy forms, a non-string whose `String()` is one), six pinned. The package at 487 tests in 45 suites | `Dates.swift`, `DatesTests`; `dates.js` on main (42a9fe7); C-115, C-180; Node |
| 2.12.1, 5.12 | Verify (2026-12-17, of the merge's build): a second differential run, its generator and harness written apart from the build's: 96,362 cases (the day grid, whitespace, near shapes, 30,000 random and edited strings, instants across the whole range, local times on every day of nine years with clock changes and skipped days, offsets, non-strings) in 21 zones (half-hour and 45-minute offsets, clock changes at midnight, Apia's and Kiritimati's skipped days). `dayStamp`: none differ. `stampDay`: 2,596 per zone, each a form `JSDate` `.model` refuses and V8 reads, and 1,259 from zone data (Swift's Foundation on Linux 2025b, Node 2026e: Casablanca, Vancouver, Edmonton, Winnipeg, Inuvik), each the civil day of the instant plus Swift's own offset. Six more pins in `stampDayWhereV8ReadsMore` (twelve), Casablanca in `stampDayRows` by `TimeZone.timeZoneDataVersion`; two 5.12 rows. Still 487 tests in 45 suites | `Dates.swift`, `DatesTests`; `dates.js` on main (42a9fe7); the tzdata changelog (2026c); C-115, C-180; Node |
| 2.12.1, 5.12, 5.14, 6 (the merge row) | Merge fix (2026-12-17, the merge's critic pass): `DatesTests.stampDayRows` checks Casablanca's 1 October case only where `TimeZone.timeZoneDataVersion` names a version (an empty one may carry either data); 5.14's `goalWords` deadline row names `check-goal-pace.mjs` lines 383, 385 and 386 beside line 866 (both fail from 1 January 2027; a web fault for the owner, README S0.9) and says to pin the test's `now` in 2026; the merge row lists the vectors still to carry (check-checkin-flow's `pace:` groups, check-timeprojgame's checkpoint groups, check-tracker-form's goal-form groups, check-goal-pace's `countFrom` groups) | the critic's F2, F4, F9; `scripts/check-goal-pace.mjs` lines 57 and 382 to 387; the benches' group lists on main |

### Update (2026-12-17: web 7ad3c23, #177's rest and #176)

The merge row above named what of #177 was still to carry. This update
carries it: `goalPace.js` in full, `goals.goalSeriesDays`, the Swift API
for P9.2's goal words and the check-in's pace, and the benches' vectors.
#176 (P10, Books and films) changed none of this file's modules. Every
vector was run with Node 22, `TZ=Europe/London`, en-US and the real clock
pinned at 2026-12-17 12:00 UTC; on main the benches pass
(`check-goal-pace` 405/405, `check-checkin-flow` 415/415, `check-timeprojgame`
203/203, `check-tracker-form` 1459/1459, `check-tracker-models`
1631/1631). One new ruling, C-237 (00 §7; its text under "For 00 and
the README" below).

| Section | Change | Rests on |
|---|---|---|
| Front matter, 0 (fact 15) | Update (2026-12-17, web `7ad3c23`): `goalPace.js` joins the scope (1.19, 2.21, 3.12) and `check-goal-pace.mjs` the benches (its groups over 05's and 01's modules named as theirs); the spec follows `7ad3c23`, #176 touching none of it; fact 15 names `goalClause` and `goalWords` among the real-clock readers Swift gives a `now` | `git diff 9c1794f 7ad3c23` over the scoped files (empty); `goalText.js` |
| 1.2, 1.6, 1.7, 1.8, 1.14, 1.16 | Update (2026-12-17, web `7ad3c23`): the P9.2 deps point at 1.19 and 2.21 (`checkinFlow`'s 05 `paceReading` and `paceClause`; `goals.goalSeriesDays`; `goalForm`'s and `goalText`'s `goalPace` reads; `pace.js` without `targetPace`; `completions`' `checkpointsOf`, `goalPlan`, `hasPlan`); every module named is now specified | `checkinFlow.js`, `goals.js`, `goalForm.js`, `goalText.js`, `pace.js`, `completions.js` at `7ad3c23` |
| 1.19 | Update (2026-12-17, web `7ad3c23`): new: `goalPace.js`'s 34 exports with their signatures, its private helpers, its imports and its 13 importers by spec (04's `goalForm`, `goalText`, `completions`; 05's `trackerPage`, `trackerForm`, `trackerDraft`, `boardTiles`; 06's `shareLog`, `challengeView`; 02's `trackerStore`; 12's connection editor, `TrackerBody`, `GoalPlanFields`) | `goalPace.js` at `7ad3c23`; `grep -l goalPace src/` |
| 2.2.6, 2.2.7 | Update (2026-12-17, web `7ad3c23`): `cardMeta`'s and `answerReading`'s pace cite 05 2.5.14 over 2.21's `goalPlan` and `paceShort`; with neither `answer.now` nor a valid day Swift adds no pace (C-31), where the JS reads the real clock | `checkinFlow.js`; check-checkin-flow 1011 to 1108 |
| 2.6.2, 2.6.9 | Update (2026-12-17, web `7ad3c23`): `deriveReach` takes `now` and the tracker (the window from `countFromDay`); new 2.6.9 `goalSeriesDays`: a reach's figure per day (sum per day, or the day's last reading), ordered by day key, for the plan; nil for a goal that isn't a reach, a mean, unloaded entries or a column that's gone | `goals.js` at `7ad3c23`; check-goal-pace 439 |
| 2.9, 2.10.4, 2.10.5 | Update (2026-12-17, web `7ad3c23`): `MAX_CHECKPOINTS`, `orderCheckpoints` and `buildsOverTime` cited as 2.21's; `goalSpan`, `goalClause` and `goalWords` print through `goalPace.dayText`, Swift passing the caller's `now` ("goal 24 books from Jan 1 to Dec 31", "goal 30 notes since Nov 1", "Reach 24 books · in total · from Jan 1 · by Dec 31") | `goalForm.js`, `goalText.js`; check-goal-pace 382, 469 |
| 2.21 | Update (2026-12-17, web `7ad3c23`): new: `goalPace.js`'s rules in eleven parts: constants and days, which goals build, the figures (`mapGoalFigures` keeping a figure's identity when its value doesn't change), checkpoints' order and Save's blockers, where the plan starts, `goalPlan` whole, `lineAt` and `paceAlong`, Start again, the words, `challengePaceWords`, the figure formatter passed in; every user-visible string verbatim | `goalPace.js` at `7ad3c23`; check-goal-pace 405/405; C-31; C-237 |
| 3.1 | Update (2026-12-17, web `7ad3c23`): `Util/Goals/GoalPace.swift` (`GoalPace` and its nested types, `GoalFigureFormatter`); `GoalEngine.swift` adds `GoalSeries`; `GoalPaceTests` | 3.12 |
| 3.5 | Update (2026-12-17, web `7ad3c23`): `GoalEngine.goalSeriesDays(_:entries:)` and `(_:entries:goal:)` returning `GoalSeries?`; `GoalText.goalClause(_:now:)`, `goalWords(_:goal:now:)`, `countNouns`, `countText` and `goalSpan(_:_:agg:now:)`; the `GoalForm` comment points at `GoalPace` | 2.6.9, 2.10.4, 2.10.5 |
| 3.11 | Update (2026-12-17, web `7ad3c23`): `AnswerInput` gains `pace`, `now` and `partsState`; `cardMeta(…, date:, partsState:)` | 2.2.6, 2.2.7 |
| 3.12 | Update (2026-12-17, web `7ad3c23`): new: `public struct GoalFigureFormatter` (`Options`, `text`, `amount`, `callAsFunction`) and `public enum GoalPace` (`Plan`, `PlanEnd` with the end's checkpoint as an index, `PlanPace` `.met`, `.past(short:)`, `.along`, `PaceAlong`, `PlanCheckpoint`, `CheckpointProbe`, `CheckpointIssue`, `PaceRow`, `CheckpointWords`; every function with `now`, `cal` and `locale` where it prints a day; `restartedGoal` and `startAgainGoal` nil where the JS returns the goal itself); its callers by spec | 2.21; C-31 |
| 4 | Update (2026-12-17, web `7ad3c23`): row 8 is `GoalEngine` (with `goalSeriesDays`) and `GoalPace`, after Dates, with 07's `goalFigureOpts` and 09's `isMovingField`; rows 9 to 11 and 20 updated (row 20, `CheckinFlow`'s pace, waits on row 8 and 05's `paceReading` and `paceClause`; 06 §4 row 7 waits on row 8); wave 3 says so | 07; 09; 05; 06 |
| 5.4 | Update (2026-12-17, web `7ad3c23`): check-checkin-flow 1011, 1055, 1079 (`cardMeta`'s and `answerReading`'s pace, a journal's, a time tracker's) and 1108 (`dailyTarget` with no total in all), 27 rows | check-checkin-flow at `7ad3c23`; scratch `vec1.mjs` |
| 5.8 | Update (2026-12-17, web `7ad3c23`): check-goal-pace 421 (`countFromDay`) and 439 (the engine from that day), and `goalSeriesDays`, 20 rows | check-goal-pace; `vec2.mjs`, `vec3.mjs` |
| 5.12 | Update (2026-12-17, web `7ad3c23`): check-goal-pace 664's day stamps, 3 rows | check-goal-pace |
| 5.14 | Update (2026-12-17, web `7ad3c23`): the P9.2 goal words (check-goal-pace 382 and 469's lines: `goalClause`, `specLine`, `goalWords`, `goalSpan`, `countNouns`, `countText`, `now` pinned) and check-tracker-form 2022 (a reach keeping its cadence), 2066 (a time tracker's checkpoints in hours) and 2085 (`countFrom`), 34 rows | check-goal-pace; check-tracker-form 1459/1459; `vec3.mjs`, `vec5.mjs` |
| 5.15 | Update (2026-12-17, web `7ad3c23`): the `projectPace` row points at 2.21 and 5.20 | `pace.js` |
| 5.17 | Update (2026-12-17, web `7ad3c23`): check-timeprojgame 592 (`completionSnapshot`'s checkpoints and `checkpointKey`), 605 (`completionEvents`), 627 (`goalSignature`: an edit is never a completion, Start again's goal), 653 (a private column's checkpoints held) and 680 (`completionTitle`), 14 rows | check-timeprojgame 203/203; `vec2.mjs` |
| 5.20 | Update (2026-12-17, web `7ad3c23`): new: `GoalPaceTests`, every check-goal-pace group over `goalPace.js` (82, 105, 131, 150, 159, 175, 194, 258, 298, 363, 371, 469, 507, 551, 570, 602, 711, 730, 764, 783, 791) and computed edges (the days across both clock changes, `lineAt`, `orderCheckpoints`, `mapGoalFigures` on strings, `checkpointIssuesFor`, `dayText`, `whenText`, `rateWords`, an unreadable day), with the fixtures and the tests' own formatters (672 cases against 05's `goalFigureWords`, none differ); the groups other specs carry named; 120 rows | check-goal-pace 405/405; `vec3.mjs`, `vec4.mjs`, `vec6.mjs`, `vec7.mjs` |
| 6 (4) | Update (2026-12-17, web `7ad3c23`): Swift's `goalClause` and `goalWords` take `now`, as every `GoalPace` function does; the web's copy restarts at `new Date()` | 3.5, 3.12 |
| The merge row | Update (2026-12-17, web `7ad3c23`): its "Still to carry" and "Vectors still to carry" are carried by this update | this table |
| 2.0.3, 2.21.1, 2.21.6, 2.21.9, 3.12, 5.20, this log | Verify (2026-12-17, web `7ad3c23`): every row this update added (218: 5.4 27, 5.8 20, 5.12 3, 5.14 34, 5.17 14, 5.20 120) recomputed by scripts written apart from the writer's (Node 22, London, en-US, the clock pinned at 2026-12-17 12:00 UTC; 232 checks and the test formatters' 672 cases), none differ, and the five benches pass on main. Fixed: an entry's malformed day reaches a plan (the first reading after the start is its origin: "5.0 kg in NaN months"; a met plan's `reachedOn`: `paceRows` throws a TypeError, where the pseudocode had `cap`), carried under C-237, whose resolution covers them (Swift: no line, `[]`), with two 5.20 rows (122, computed the same way); 5.20's test formatter writes out `fmtReal` and `fmtShort`, so `GoalPaceTests` doesn't wait on `Readings` (step 12); `dayText`'s templates by their case names (`.monthDayShort`, `.monthDayYearShort`) and 2.0.3's `MMMdy` row naming it; 3.12's callers name the connection editor as 12's (`ConnectionEditorState`); two web faults added (`#goal.checkpoints`' description, `dateToIso`'s comment); `check-checkin-flow` 415/415 | `goalPace.js`, `goals.js`, `goalText.js`, `goalForm.js`, `completions.js`, `checkinFlow.js` at `7ad3c23`; the 04v verify |
| 1.8 | Reconcile (2026-12-17, web `7ad3c23`): `goalSpan`'s examples in en-US, as `dayText` prints them ("by Dec 31", "from Jan 1 to Dec 31", "since Jan 1") | `goalText.js#goalSpan`; r04 `span.mjs` (Node 22, London) |
| 2.9, 3.5 | Reconcile (2026-12-17, web `7ad3c23`): `GoalFields.jsx`'s `fmt`, `nudges` and `measuredStepper` (and its `startGoal`, `startOn`, `readsAs`, `TIME_HOURS`, `MOVING_HOURS`) are 12's, in `Util/Goals/GoalFormState.swift`, not `GoalForm.swift`: a screen file's helpers, which `goalForm.js` doesn't have and no util calls (00 §4.1; C-204's rule); a comment in 3.5's `GoalForm.swift` block says so | `GoalFields.jsx`, `MetricsEditor.jsx`, `goalForm.js` at `7ad3c23`; 00 §4.1; the 12v items |
| 2.21.1, 5.20 | Reconcile (2026-12-17, web `7ad3c23`): which keys are C-237's: off the day-key pattern, or on it with a month or day out of range (`'2026-13-45'`, `'2026-00-01'`, the only kind 06's `Groups.dayOf` lets through); a day that rolls (`'2026-02-30'`, `'2026-11-31'`) reads as the day it rolls to in both runtimes, and so does a noon stamp of one; four 5.20 rows (two challenge words, two days rows) | `goalPace.js`, `dates.js` at `7ad3c23`; r04 `v237.mjs`, `v237b.mjs`; the 0607v item |
| 3.5 | Reconcile (2026-12-17, web `7ad3c23`): `countFromDay`'s callers with a tracker and without one (05's `TrackerForm.goalLineFor`; `""` with neither a tracker nor a `startDate`, 5.8), and 02's auto-share reading it only through `deriveGoalStatus`; of `countNouns`, `countText` and `goalSpan` only `goalSpan` takes `now:`, the other two reading no clock, and who calls them | `goals.js`, `goalText.js`, `trackerForm.js`, `trackerStore.js` at `7ad3c23`; the 05v items |
| 3.12 | Reconcile (2026-12-17, web `7ad3c23`): `mapGoalFigures`' comment names the figures it moves; Callers by spec: 05's `TrackerPage` (the fifteen names it imports, giving `[PaceRow]` and `CheckpointWords`), 06's `ShareLog.logShareFigure` and `ChallengeReadings.paceLine`, 02's `copyTracker` (`hasPlan(_:_:cal:)`, `restartedGoal(_:now:countFrom:cal:)`, `Dates.dayStamp`) and its auto-share (no `GoalPace`), 12's direct readers and the names it cites (`GoalFormModel`'s, `ProjectModel.goalPartsHold`, `GoalEngine.countFromDay`) | the importers of `goalPace.js` at `7ad3c23`; the 05v, 0607v, 12v and 0203v items |
| 4 | Reconcile (2026-12-17, web `7ad3c23`): step 20 (`CheckinFlow`) is built in wave 4, after step 12 (`Readings.fmtReal`, `fmtShort`) and 08's `FieldPrivacy` (`fieldVisibility` in `cardMeta`'s workout week as well as `privacySentence`'s reads); its P9.2 pace after 05 §4.2 step 5, with 5.4's `pace:` rows (5.4's other rows hold no goal with a plan) | `checkinFlow.js`' imports at `7ad3c23`; the 04v item |
| This log | Reconcile (2026-12-17): C-237 named as 00 §7's ruling, not a marker; the 02 line reads `hasPlan(_:_:cal:)` | the reconcile |
| 2.21.1, 5.20 | Critic (2026-12-18): C-239's keys (`'2026-10-18(T00:00'`, `'2026-(10-18'`, `'2026-10-18\0'`) are off the day-key pattern, yet V8 reads them as days, so there the JS prints a figure and `GoalPace` says nothing; only an entry's date can hold one (`Groups.dayOf` keeps a challenge day's first ten characters); one 5.20 row (`daysFrom`, `addDays`) | `goalPace.js`, `dates.js`, `groups.js#dayOf` at `7ad3c23`; C-237, C-239; Node 22 in London (x04 `f5.mjs`); the critic's F5 |

### For 00 and the README

- **00 §3.16:** a row for `GoalFigureFormatter`: owner 04,
  `Util/Goals/GoalPace.swift`; shape `{ text: (Double, Options) ->
  String, amount: (Double) -> Double }` with `Options { places: Int?,
  bare, trim }` and `callAsFunction` (04 3.12); built by 05's
  `TrackerPage.goalFigureWords` and 06's `Groups.challengeFigure`, read by
  `GoalPace`'s words.
- **00 §4.1:** `Util/Goals/GoalPace.swift` (`GoalPace`,
  `GoalFigureFormatter`); `Util/Goals/GoalEngine.swift` adds
  `GoalSeries`.
- **00 §4.6:** `GoalPaceTests` (04 5.20), beside `GoalEngineTests`.
- **README S0.9, 04's line:** carried: `goalPace.js` (1.19, 2.21, 3.12),
  `goals.goalSeriesDays` (2.6.9), the Swift API for `GoalText`'s P9.2
  words and the check-in's pace (3.5, 3.11), and the vectors of
  check-goal-pace, check-checkin-flow's pace groups, check-timeprojgame's
  checkpoint groups and check-tracker-form's goal-form groups (5.4, 5.8,
  5.12, 5.14, 5.17, 5.20).
- **README K2.2, wave 3:** step 8 is `GoalEngine` (with `goalSeriesDays`)
  and `GoalPace`, after `Dates`; it needs 07's
  `FigureHelpers.goalFigureOpts` and 09's `Workout.isMovingField`. 04
  §4 row 20 (`CheckinFlow`'s pace) and 06 §4 row 7 (`ChallengeReadings`,
  `Groups`) wait on it.
- **README K2.3 and K2.4a (04 §4 row 20, settled at the reconcile):**
  `CheckinFlow` is built in wave 4, after `Readings` (its `fmtReal` and
  `fmtShort` print every card's picks, `cardMeta` and `answerReading`)
  and 08's `FieldPrivacy` (`fieldVisibility` in `cardMeta`'s workout
  week, besides `privacySentence`), so it leaves K2.3 for K2.4a or just
  after it; K2.3 keeps the check-in model, merge, setup and the reminder
  planner. Its P9.2 pace (`cardMeta`, `answerReading`) lands once 05's
  `TrackerPage.paceReading` and `paceClause` are built (05 §4.2 step 5),
  with 04 §5.4's `pace:` rows.
- **C-237 (00 §7, new this round).** The text for its row. Conflict: a
  day key `parseDayKey` can't read gives NaN from the JS `daysFrom` and
  `'NaN-NaN-NaN'` from `addDays`, and the NaN reaches the words:
  `challengePaceWords` with an `endDay` of `'2026-12-31x'` or
  `'2026-13-45'` (or a `startDay` of `'2026-12-1'` or `'2026-00-01'`)
  prints "Behind the pace, 250 km in NaN months gets you there.", and a
  reading dated `'2026-12-1'` that becomes a plan's origin gives "5.0 kg
  behind the pace for Dec 31." and "5.0 kg in NaN months"; a met plan
  whose `reachedOn` is such an entry's day (`'junk'`) makes `paceRows`
  throw a TypeError (04 2.21.1, 2.21.6, 2.21.9, 2.21.10, 5.20). Such a
  key is off the day-key pattern or has a month or day out of range; a
  day that rolls (`'2026-02-30'`) is read as the day it rolls to in both
  runtimes and is not one. Resolution: `GoalPace.daysFrom` and `addDays`
  return nil for such a key; `goalPlan` then draws no line (no `points`,
  `t` 0, no `pace`), `paceRows` gives `[]` where `whenText` of
  `reachedOn` is `''`, and `challengePaceWords` returns `''`. Owner 04
  (05's pace words and 06's `ChallengeReadings.paceLine` read it).
  Reason: `Int` holds no NaN, a line that prints "NaN" is no reading and
  a page must not crash; only a malformed stored day reaches it (the
  store writes day keys, and a goal's own days come through `stampDay`).
- **What other specs must carry:**
  - 05 §2.5.14: `goalFigureWords` returns a `GoalFigureFormatter`;
    `paceReading` and `paceClause` read `GoalPace.goalPlan` and
    `paceShort` and pass that formatter; `goalPlanSections` uses
    `GoalPace.PaceRow`, `CheckpointWords` and `dayText(_:now:cal:locale:)`.
  - 06: `Groups.challengeFigure` returns a `GoalFigureFormatter`;
    `ChallengeReadings.paceLine` calls `GoalPace.challengePaceWords(current:
    target:startDay:endDay:now:fig:whole:reaches:cal:)`; 06 §4 row 7
    waits on 04's step 8.
  - 12: `GoalPlanFields.swift` reads `GoalPace.maxCheckpoints` and
    `dayText`, and the form's checks through 04's `GoalFormModel`;
    `GoalPlanView.swift`'s Start again does nothing when
    `GoalPace.startAgainGoal` returns nil. Settled at the reconcile:
    `GoalFields.jsx`'s `fmt`, `nudges` and `measuredStepper` (and
    `startGoal`, `startOn`, `readsAs`, `TIME_HOURS`, `MOVING_HOURS`) are
    12's, in `Util/Goals/GoalFormState.swift` beside `planLook` (04
    2.9), so 12 §13's `Forms/GoalForm.swift` row (04's file) drops them
    and its `GoalFormState` names them. The held goal is
    `ProjectModel.goalPartsHold(_:entries:partsState:)` (04 3.8), where
    12 §2.5 and §7.14 write `Project.goalPartsHold`.
  - 02: the copy writes `GoalPace.restartedGoal(…) ?? goal` (nil where
    the JS returns the goal itself) and reads `hasPlan(_:_:cal:)`; the
    auto-share goal trigger reads `GoalEngine.deriveGoalStatus` (which
    counts from `countFromDay`) and `Dates.stampDay`, no `GoalPace`.
  - 05 §2.5.14: the pseudocode's `GoalPace.MAX_CHECKPOINTS` is Swift's
    `GoalPace.maxCheckpoints`.
- **Web faults for the owner (S0.9's list):** the lexicon's
  `#checkpoint` description says "local midnight" and "only with the
  goal's deadline", `#goal.startDate`'s leaves out `countFrom`, and
  `#goal.checkpoints`' (number.json line 242) has a dated one bend the
  line "between startDate and the deadline", where with no deadline the
  last dated checkpoint ends it (2.21.6); `dates.js`' comment on
  `dateToIso` (lines 114 and 115) says it is how a goal's deadline and
  a challenge's dates are written, where the goal form writes `dayStamp`
  and its one caller is `spec.js#parseSpec` (line 406, which no screen
  calls), still writing a local midnight; check-goal-pace lines 383,
  385 and 386 and check-tracker-models line 866 fail from 1 January 2027
  (they read the real clock); `goalClause` and `goalWords` read the real
  clock; `trackerStore`'s copy restarts at `new Date()`;
  `challengeView.js#paceLine`'s comment says "On pace." early where the
  code gives `''`; an unparsable day prints "NaN months".

### Update (2026-12-18: K2.2 wave 1 built)

TrackerKit's K2.2 wave 1 (commit `cbf4c1d3`) built steps 5 to 7:
`Metrics`, `Rollup`, `Analytics` and `GameAnalytics`. This update folds
its spec corrections in, each checked against the JS at `7ad3c23` and
the Swift as built. Every new vector was run with Node 22,
`TZ=Europe/London` (or the zone a row names) and en-US. Two new rulings
are cited, C-238 (a `habitStreak` target under 1) and C-239 (day keys
V8's legacy parser still reads); 00 §7 holds their text. The two
Reconcile rows are this round's reconcile packet, and the Critic rows
after them its critics'.

| Section | Change | Rests on |
|---|---|---|
| 2.6.5 | Update (2026-12-18, K2.2 wave 1): `entriesInScope`'s rolling window points at 2.7 for a fractional window, an undated entry and a window past JS's dates | 2.7 |
| 2.7 | Update (2026-12-18, K2.2 wave 1): period keys read days through `Dates.parseDayKey`, an unknown period (`''` too) daily; a month's or a year's start is `new Date(y, m, 1)` with its two-digit-year rule (`0050-03-15`, the 0100-02-10 keys); `periodData` skips only an undated entry, every unreadable day falling in one `'NaN-NaN-NaN'` period that the counts count and no streak reaches; `habitStreak` reads a target under 1 as 1 (C-238), the other readers keeping the JS answers, and its walks and `forgivingStreak`'s end within the tallied periods where the JS's never end (Apia's 30 Dec 2011, year 100); the JS defaults in the signatures; `valuesByDate` keeps a `__proto__` day (C-179); `recentValues` as `slice(-n)`; `goalReached` with an absent or null target false, JS IsLessThan on the values as held; `habitRate(-0)` +0, `habitMultiPerDay` and `habitPerDayMax` on `=== 'daily'`, `habitPeriod` as JS `String()` (the `['weekly']` quirk not reproduced), `habitTarget` `Int.max` for Infinity and 1e300; `entriesInScope`'s rolling window (`setDate` truncating the sum, 7 for nil, null, 0 and NaN, code-unit comparison, an undated entry kept, a window past JS's dates, `Double?`, `jsNumber` for step 8) | `metrics.js` at `7ad3c23`; `Util/Metrics.swift` and `MetricsTests` at `cbf4c1d3`; Node 22 (scratch `metrics.mjs`, `more.mjs`, `apia-m.mjs`); C-179, C-238 |
| 2.8.1 | Update (2026-12-18, K2.2 wave 1): `parseDay` nil for an Invalid Date; `dailyCountEntries` has no Swift twin; `withinRange` by code unit, a billion-day window's cutoff `'NaN-NaN-NaN'`; `fillDays` `[]` past an unreadable end, and Santiago's skipped midnight dropping the last point; month and year bars on the two-digit-year rule; an unreadable day's bar (`'NaN-NaN-NaN'`, nil date, "Invalid Date" or "NaN"); `fillBuckets` `[]` after an invalid last bar, bars found by key, Apia's backward fill to the 520 cap; `distributionByChoice` and `durationByCategory` as JS `Map`s (SameValueZero; `'null'` its own group; a NaN total's order); `sessionsForDay` an instance method (a local start, C-180, an end past JS's dates nil); `findSessionConflicts` by code unit (C-19); `fieldSeries`' first field; `rollupSeries` reading `rollup.raw["expr"]`, `fieldScales` by code unit, a `__proto__` or non-ASCII key left out; which fields are `String`; the port's choices where the JS throws a `TypeError` | `analytics.js` at `7ad3c23`; `Util/Analytics/Analytics.swift` and `AnalyticsTests`; Node 22 (`analytics.mjs`, `dst.mjs` in America/Santiago and Pacific/Apia); C-19, C-179, C-180 |
| 2.8.2 | Update (2026-12-18, K2.2 wave 1): `rounds` is `raw["rounds"] \|\| []` and `count` its `length`; the rule is read raw (a truthy direction other than `'high'` lets the lower total win, `''` the higher; an unknown aggregation sums), never through `ScoringRule.effectiveDirection` or `effectiveAggregation` | `analytics.js#gameSessionTotal`, `deriveGameResult`; `GameAnalytics.swift`, `GameAnalyticsTests`; 01's `ScoringRule`; Node 22 |
| 2.8.3 | Update (2026-12-18, K2.2 wave 1): `Empty expression` can't fire; tokens are UTF-16 code units (a combining mark alone, half an astral character as U+FFFD, names and keys by code unit: `Unknown field "K"` against U+212A); only an `op` result and a `var` read are made finite (a literal or a sign can be ±∞; -0 survives; `1 / -0` is +0); `values` by own key; no web surface shows a parse message; Swift's depth guard (`Rollup.maxDepth` 512, `tooDeepMessage`, the end of input checked first, so every input of 512 bytes or fewer gives the JS's tree or message), and the stack each walk uses at depth 512 | `analytics.js#parseRollupExpr`, `evalRollup` at `7ad3c23`; `Rollup.swift`, `RollupTests`; the K2.2b build and verify reports; Node 22 (`more.mjs`); C-60, C-179; 00 §6.4 pitfalls 28 and 80 |
| 2.12.1 | Update (2026-12-18, K2.2 wave 1): V8's legacy parser still reads a key with a parenthesised comment (`2026-(10-18`, `2026-10-18(T00:00`) and stops at a NUL (`2026-10-18\0`, UTC midnight); Swift reads them as no day (C-239) | `dates.js#parseDayKey`; Node 22 in London, New York and Tokyo (`keys.mjs`); C-180, C-239 |
| 2.17, 5.16 | Update (2026-12-18, K2.2 wave 1): step 15's `rollupAstsFor` and `rowRollup` read as `rollupSeries` does (the raw `expr`; a `__proto__` or non-ASCII field left out), and `rowRollup`'s missing test reads own keys, so a prototype name with no value of its own gives nil where the JS evaluates it as 0; two rows | `dataset.js#rollupAstsFor`, `rowRollup` at `7ad3c23`; Node 22 (`rowrollup.mjs`); C-179 |
| 3.1 | Update (2026-12-18, K2.2 wave 1): the `Analytics.swift` row adds `BucketPeriod` and `BucketAggregation`; the `Rollup.swift` row names `RollupAST`, `RollupParseError` and `Rollup`, its tokenizer and parser internal | `Analytics.swift`, `Rollup.swift`; 00 §4.1 |
| 3.2 | Update (2026-12-18, K2.2 wave 1): `dayValue` reads a string `value` as nil; the 1582 gap's fix is a `gregorianStartDate` just before JS's first date, `Date.distantPast` not being early enough; three more K1.1 gaps (Linux's trap for a backward-link zone ID, `hi-IN` and `ru-RU` labels, `JSCalendar`'s clamp near JS's first date) and the zone-data lag | the K2.2 final report's "Still open"; 00 §4.6; open question 6 |
| 3.4 | Update (2026-12-18, K2.2 wave 1): the signatures as built. `Metrics`: `init(cal:)`, the JS defaults on `forgivingStreak`, `lastNPeriods` and `todayState`, `habitTarget`'s `Int.max`, `habitStreak`'s C-238, `entriesInScope`'s raw window. `Analytics`: `Bucket.date: Date?`, `SessionConflict` and `Stop` `Codable` (C-20), public inits, `fillBuckets`', `fieldSeries`' and `rollupSeries`' defaults, `sessionsForDay` an instance method, `findSessionConflicts`' code-unit order (C-19), `withinRange`'s internal overload, the internals. `Rollup`: `RollupParseError(message:)`, `maxDepth`, `tooDeepMessage`, no `Empty expression`, the number token through `jsNumber(string:)` (verified) | `Metrics.swift`, `Analytics.swift`, `Rollup.swift`, `GameAnalytics.swift` at `cbf4c1d3`; C-19, C-20, C-31, C-238 |
| 4 | Update (2026-12-18, K2.2 wave 1): steps 5 to 7 built (`cbf4c1d3`: `MetricsTests` 39, `RollupTests` 21, `AnalyticsTests` 42, `GameAnalyticsTests` 14; the package at 603 tests in 49 suites, from 487 in 45), so wave 1 is built; steps 8 to 10 come next | the K2.2 final report; `git show cbf4c1d3` |
| 5.9 | Update (2026-12-18, K2.2 wave 1): 12 rows: the `'NaN-NaN-NaN'` period, a target of 0 (C-238), the two-digit-year keys, the 0100-02-10 walk, rolling windows, `recentValues`, `goalReached`'s coercions, a frequency `['daily']`, `habitTarget`'s `Int.max`, `habitRate(-0)`, Pacific/Apia | Node 22 (`metrics.mjs`, `more.mjs`, `apia-m.mjs`); `MetricsTests` |
| 5.10 | Update (2026-12-18, K2.2 wave 1): the eval row's `'7'` is the caller's `jsNumber(string:)`; 14 rows: the invalid bar, `fillBuckets` `[]`, the two-digit-year bars, `durationByCategory`'s `Map` keys, `rollupSeries`' `__proto__`, the game rule read raw, signed zeros, ±∞ and 309 nines `+ 1`, the depth bound, U+212A and a combining mark, America/Santiago, Pacific/Apia | Node 22 (`analytics.mjs`, `more.mjs`, `dst.mjs`); `AnalyticsTests`, `RollupTests`, `GameAnalyticsTests` |
| 6 (5, 6) | Update (2026-12-18, K2.2 wave 1): question 5 settled by C-19 and C-20 and built so; question 6 built through `dayValue` | 3.2, 3.4 |
| Verification log | Update (2026-12-18, K2.2 wave 1): the `SessionConflict` conflict is settled (C-20, C-19) | 00 §7 |
| 2.18.2, 3.8 | Reconcile (2026-12-18): `ProjectSteps.linkCandidates(_:projectUri:space:now:)` passes its `now` to 05's `TrackerPage.goalRowWords(_:now:cal:locale:viewer:)` with `dates.cal`, `words.locale` and `project.engine.viewer`, the viewer the project models already read | 05 §2.5.1; `projectSteps.js#linkCandidates`, `trackerPage.js#goalRowWords` at `7ad3c23`; C-31; the r05 packet item |
| 2.21.10, 3.12 | Reconcile (2026-12-18): `challengePaceWords` reads a nil or `""` day as no day (JS `!startDay`) and returns `''`; 06's `paceLine` passes `Groups.dayOf`, `""` for none | `goalPace.js#challengePaceWords` at `7ad3c23`; 06 §2.25; C-237; the r06 packet item |
| 4 | Critic (2026-12-18): step 5 depends on steps 1, 2 and 4 (`Dates.parseDayKey`), step 7 on step 4 too and on 06's `JSText`, 07's internal `Units.isNullish`, `isString` and `jsSame` and 09's internal `WorkoutRoute.jsMax` and `jsMin`, step 6 on 01's `jsNumber(string:)` and 06's `JSText.utf8Equal`; wave 1's steps 5 to 7 are built after wave 2's files (K2.2's wave 1 followed K2.1a and K2.1b), and wave 2 names 09's `WorkoutRoute` | `Metrics.swift`, `Analytics.swift`, `GameAnalytics.swift`, `Rollup.swift` at `cbf4c1d3`; `Units.swift` (K2.1a) and `WorkoutRoute.swift` (K2.1b) at `cbf4c1d3`; the critic's F28 |
| 3.2 | Critic (2026-12-18): the zone-data note adds `America/Vancouver`, `Edmonton`, `Inuvik` and `Winnipeg` from 2026-11-01 (2.12.1), gives Dublin's span (1925-09-20 to 1925-10-04, not one day), and says a suite pins those zones on those dates only by `TimeZone.timeZoneDataVersion`, as `DatesTests.stampDayRows` pins Casablanca's 1 October 2026 | hourly offsets, Swift 6.4.1's Foundation on Linux (2025b) against Node 22 (2026e) (x04 `zones.swift`, `zones.mjs`); `DatesTests.swift` at `cbf4c1d3`; the critic's F29, F30 |
| 3.2 | Critic (2026-12-18), after 00's sweep: the zone-data note names the rest of 00 §4.6's list (`El_Aaiun`, `Chisinau`, `Bogota`, `Tijuana` and the links; Tehran's two days) and points there for the whole | 00 §4.6; the x00 fixer's hourly sweep of the 443 zone ids, Node 22 tz 2026e against Swift 6.4.1 Foundation 2025b |
| 2.8.1, 2.8.2, 5.10 | Critic (2026-12-18): the skip list covers a value the JS keeps that a Swift type can't hold as well as a `TypeError` (a lone `date` or `choice` that isn't a string, which the JS keeps until a sort calls `localeCompare` on it; a `rounds.length` that is text); rounds that can't be walked give the match no total, while a round whose bag is truthy and not an array is skipped and the match keeps its other rounds, so Swift totals a match the JS throws on; 2.8.2 says so for `gameSessionTotal`; five 5.10 rows | `analytics.js` at `7ad3c23`; `GameAnalytics.swift`, `Analytics.swift` at `cbf4c1d3` (probed in a scratch copy); Node 22 (x04 `f33.mjs`); the critic's F33, F34 |
| 2.7, 5.9 | Critic (2026-12-18): `habitTarget`'s `Int.max` is met by a count of 2^63 (9.22e18) or more (`count >= Double(target)`), so such a period reads `hit` where the JS reads `partial`; one 5.9 row (`successCount`) | `metrics.js` at `7ad3c23`; `Metrics.swift` at `cbf4c1d3` (probed); Node 22 (x04 `f35.mjs`); the critic's F35 |
| 5.10 | Critic (2026-12-18): the two `sessionScoreSeries` rows give each match its `date` (`'2026-10-17'`, `'2026-10-18'`, `'2026-10-19'`) and `endedAt`, as the runs had them: a match is read only when it is finished (`endedAt` or `result`) and has a `date` (a string, in Swift), and with `endedAt` alone both give `[]` | `analytics.js#isFinishedMatch`, `sessionScoreSeries` (L637, L679) at `7ad3c23`; `GameAnalytics.swift#sessionScoreSeries` (L165) at `cbf4c1d3`; Node 22 (y04 `g5.mjs`; x04 `f33.mjs`'s fixtures), x04's Swift probe re-run; the critic's G5 |
| 4 | Critic (2026-12-18): step 7 (`Analytics`, `GameAnalytics`) alone reads 07's `Units.isNullish`, `isString` and `jsSame` and 09's `WorkoutRoute.jsMax` and `jsMin`, and steps 1 to 6 read nothing from 07, 08 or 09; row 7 and wave 1 say those helpers stay Swift `internal`, never `private`; the README bullet below says step 7 | `Metrics.swift`, `Rollup.swift`, `Analytics.swift`, `GameAnalytics.swift` at `cbf4c1d3` (their reads of `Units.` and `WorkoutRoute.`); `Units.swift` L622, L632, L644 and `WorkoutRoute.swift` L758, L765 (`static func`, internal); `metrics.js` imports nothing, `analytics.js` only `scale.js`; the critic's G6 (07's and 09's part is another fixer's) |
| Update log | Critic (2026-12-18): this heading's note names the two Reconcile rows as the reconcile packet and the Critic rows after them as the critics' | the table as it stands |

### For 00 and the README

- **00 §7, C-238 and C-239:** cited here as 00 holds them; 04 §2.7,
  §3.4 and §5.9 carry C-238, and §2.12.1 carries C-239.
- **00 §6.4, pitfall 80, and §4.1's `Rollup.swift` row:** they match
  §2.8.3 and §3.4 (`RollupAST`, `RollupParseError`, `Rollup` with
  `maxDepth` and `tooDeepMessage`; `RollupParser` and `RollupToken`
  internal).
- **00 §4.6:** the zone-data note matches §3.2's.
- **Critic (2026-12-18), 00 §4.6, 00's 2026-12-18 log line and the
  README's Zone data:** as §3.2: `America/Vancouver`, `Edmonton`, `Inuvik`
  and `Winnipeg` from 2026-11-01, `Europe/Dublin` from 1925-09-20 to
  1925-10-04 (not 1925-09-24 alone); a suite pins those zones on those
  dates only by `TimeZone.timeZoneDataVersion`, as `DatesTests.stampDayRows`
  pins Casablanca's 1 October 2026.
- **Critic (2026-12-18), README's Phase 2 intro:** K2.2's steps 5 to 7
  were built after K2.1a and K2.1b, whose internal helpers step 7
  (`Analytics`, `GameAnalytics`) reads; steps 5 and 6 read nothing from
  07, 08 or 09 (§4's wave 1).
- **Critic (2026-12-18), 07 §3 and 09 §3 (or 00 §4.1's `Units.swift`
  and `WorkoutRoute.swift` rows):** `Units.isNullish`, `isString` and
  `jsSame` and `WorkoutRoute.jsMax` and `jsMin` stay Swift `internal`,
  never `private`: step 7 reads them (§4 row 7).
- **README:** K2.2 wave 1 built (`cbf4c1d3`), as §4 says.
- **Still open for K1.1's owners (3.2):** `DateWords` before 1582
  (`gregorianStartDate` at `Date(timeIntervalSince1970: -8.64e12 -
  864e3)`), Linux's trap for a backward-link zone ID, the `hi-IN` and
  `ru-RU` labels, `JSCalendar`'s clamp near JS's first date.
- **What other specs must carry:** 02's "Ordering" note says
  `findSessionConflicts` doesn't filter by `trackerKind`; since P8.6 it
  skips a `trackerKind` other than `time` and a row whose `fields` is an
  array (2.8.1). 12 §10.5.3 already names
  `DatasetSchema.isValidExpr(_:fieldKeys:)`.
- **Web faults for the owner:** none new. The JS never returns from
  `habitStreak` with a target under 1, from a daily walk across Apia's
  skipped 30 Dec 2011, or from a monthly or yearly walk through year
  100; no web caller reaches them (C-238).

### Update (2026-12-18: K2.2 wave 3 built)

TrackerKit's K2.2 wave 3 (commit `8075ecc8`) built steps 8 to 10:
`GoalEngine` with `goalSeriesDays`, `GoalPace` with
`GoalFigureFormatter`, `Pace`, `GoalText` and `GoalForm`, with 07
§3.4's `statusFigureOpts` overloads over `GoalStatus`. This update folds
its spec corrections in (the wave's final report, items 1 to 31, 39 and
45, and what it left out on purpose), each checked against the JS at
`7ad3c23` and the Swift as built. Every new vector was run with Node 22,
`TZ=Europe/London`, en-US and the clock pinned at 2026-12-17 12:00 UTC
(scratch f04 `v1.mjs`, `v2.mjs`), or read from the wave's tests. No new
ruling or owner question: C-237 is read as written (a plan whose days
don't parse has no pace at all), a goal's key order is the web's
in-memory order and no record's (C-33, 01 §4.2), V8's powers of ten are
kept as built, and `field:undefined` against `field:null` is accepted
(the id is display-only).

| Section | Change | Rests on |
|---|---|---|
| 1.7, 1.8, 1.19 | Update (2026-12-18, K2.2 wave 3): the inventory notes the Swift as built: `checkpointIssues` returns the detail list; `CHECKPOINT_NAME_MAX`'s 300 bytes are the private `CHECKPOINT_NAME_BYTES` (Swift's internal `checkpointNameBytes`); `runOut` takes `cal:`; `reachAggOf` is `''` for an aggregation that isn't a string | `goalForm.js`, `goalText.js`, `goalPace.js` at `7ad3c23`; `GoalForm.swift`, `GoalText.swift`, `GoalPace.swift` at `8075ecc8` |
| 2.6.1, 5.8 | Update (2026-12-18, K2.2 wave 3): `clamp01` returns +0 for a clamped zero (`Math.max(0, -0)` is +0, Swift's `max` keeps -0); the shape's other fields carry a -0 as given; four 5.8 rows (`signedZeros`, with C-179's frequency words) | `goals.js#clamp01`; `GoalEngine.swift#clamp01`; `GoalEngineTests.signedZeros`; C-179 |
| 2.6.3 | Update (2026-12-18, K2.2 wave 3): the column and total lookup skips a null item and a list that isn't an array (where the JS throws), and a `field` goal whose `key` isn't a string reads as missing (the JS's absent key would match a keyless column); both scales are clamped | `goals.js#resolveSeries` (L131, L138) at `7ad3c23`; `GoalEngine.swift#findByKey` |
| 2.6.5, 5.8 | Update (2026-12-18, K2.2 wave 3): `countFromDay` reads a numeric or short `startDate` (`5`, `"5"`, `'2026-10'`, `'2026/10/18'`) as no day, so `createdAt` stands in, where V8 reads `2001-05-01`, `2001-05-01`, `2026-10-01`, `2026-10-18` (2.12.1's known divergence); one 5.8 row | Node 22 (f04 `v1.mjs`); `Dates.isoToDate` (2.12.1) |
| 2.6.9, 3.5, 5.8 | Update (2026-12-18, K2.2 wave 3): `GoalSeries.targetScale` is an `Int`, clamped (2.7 → 2, `"1"` → 0) where the JS echoes the raw scale; every reader agrees, since `fromStored` clamps; one 5.8 row | Node 22 (f04 `v1.mjs`); `GoalEngine.swift` |
| 2.9 | Update (2026-12-18, K2.2 wave 3): the `subject: WorkoutSubject?` overloads (C-183); the raw reads (the form's fields as `String`s, a binding's `scale` an `Int`, so `goalFormSignature` prints `2` and `0` for a stored 2.5 and `'2'` where the JS prints `2.5` and `2`; `bindingId` `field:undefined` against the JS's `field:null`, accepted as display-only; a numeric key carried as text; an absent label `''`); `checkpointIssues` without `detail`, `now` required (C-31), a row's `stored` a `Double?`, `MAX_CHECKPOINTS` reused from `GoalPace`; `nextCheckpoint`'s `10 ** -places` as V8 gives it (one ulp off at 4, 5, 17, 20, 21; a table for 0 to 22, `pow` beyond); Key order: the web's in-memory order, which `check-tracker-form`'s `Object.keys` rows read and no record keeps (C-33, 00 §3.1b, 01 §4.2: the PDS re-encodes as DAG-CBOR), Swift keeping none; figures as the JSON holds them (`.int` to 2^53, the JS's double past `Int` or not finite, null for NaN and ±Infinity, time on doubles); `targetSpan` held at `Int`'s ends | `goalForm.js` at `7ad3c23`; `GoalForm.swift`, `GoalFormTests` at `8075ecc8`; `src/utils/scale.js#clampScale`; Node 22 (f04 `v1.mjs`, `v2.mjs`); C-31, C-33, C-183; 01 §4.2; 00 §3.1b, §6.4 pitfall 60 |
| 2.10.3, 3.5 | Update (2026-12-18, K2.2 wave 3): `runOut(_:now:cal:)`, `cal` reading a local date-time with no offset; the internal `runOut(raw:now:cal:)` reads a stored non-string as the JS does, a falsy one `''`, any other `new Date(x)` (a project's `targetDate`) | `goalText.js#runOut`; `GoalText.swift#runOut`, `jsNewDate` |
| 2.10.4, 3.5 | Update (2026-12-18, K2.2 wave 3): `countText` takes `locale:`; `specLine`'s "lowercased m" is `toLowerCase()` with Final_Sigma (`Game · σας`), GoalText's internal `jsLowerCase`; the project's date is DateWords' `.dayMonthShort` | Node 22 (f04 `v2.mjs`); `GoalTextTests.specLineLowersAnUnknownInputAsJSDoes`, `jsLowerCaseMatchesJS`; 00 §6.4 pitfall 81 |
| 2.10.5, 3.5, 5.14 | Update (2026-12-18, K2.2 wave 3): `goalMeasure(...).unit` is the reader's unit for a measured amount (any basis, a count's too), column or total, else the stored unit; only `.unit` is ported here (`goalUnit(_:_:viewer:)`), the rest being 05's `TrackerSettings.goalMeasure`; `goalScaleOf` returns an `Int`, clamped (07's `FigureHelpers.goalStoredScale`); a count goal on a measured amount reads `Reach 20 km` or `Reach 20 mi`, as the web does | `trackerSettings.js#goalMeasure` (L98 to L131), `goalScaleOf` (L80 to L84); `GoalText.swift`; `GoalTextTests.measuredUnitsAndPace`; Node 22 (f04 `v2.mjs`) |
| 2.15, 3.8, 5.15 | Update (2026-12-18, K2.2 wave 3): `projectPace` takes `Date?`, so a stored date that doesn't parse gives no pace, where the JS gives `{ hasPace: true, onPace: false, expectedPct: NaN }` and `paceLine` prints `Behind the pace for Jan 31.`; `ProjectSteps.paceLine` (K2.4a, step 11) says what such a project reads; `Pace.init(cal:)` and `ProjectPaceResult.init`; one 5.15 row | `pace.js`, `projectSteps.js#paceLine` at `7ad3c23`; `Pace.swift`, `PaceTests` at `8075ecc8`; Node 22 (f04 `v1.mjs`, `v2.mjs`) |
| 2.21.1 | Update (2026-12-18, K2.2 wave 3): the goal's own days give a key that doesn't parse for a stamp on a noon key that names no day (`'2026-13-45T12:00:00Z'`) and for a day outside the years 1000 to 9999 (a `now` there, or a stamp `stampDay` reads as a local day) | `GoalPaceTests.aDeadlineOnNoDay`, `aTodayThatDoesNotParse`; C-237 |
| 2.21.2, 2.21.8, 3.12 | Update (2026-12-18, K2.2 wave 3): `reachAggOf` is `''` for an aggregation that isn't a string (`Plan.agg` holds it; no caller reads `'sum'` from it, 05's `planFigureSpec` included), so such a goal doesn't count from its start and Start again keeps its own `countFrom`; `countsWhole` and `readsPerDay` on input no caller reaches; two 5.20 rows | `goalPace.js#reachAggOf` at `7ad3c23`; `GoalPace.swift#reachAggOf`; `GoalPaceTests.anAggregationThatIsNotAString`; Node 22 (f04 `v1.mjs`) |
| 2.21.6, 5.20 | Update (2026-12-18, K2.2 wave 3): the line is broken where the origin's, the end's or today's key doesn't parse (an entry's malformed date; a By when or an ending checkpoint stamped on `'2026-13-45T12:00:00Z'`; a `now` outside the years 1000 to 9999); a broken line has no points, `t` 0 and no pace at all, `met` and `past` included (C-237 as written), while `deriveGoalStatus`' `met` is unchanged; a checkpoint on such a key shapes nothing when a By when in its year ends the line; one inside whose day doesn't parse merges into the point before; a rolled day (`'2026-02-30'`) reads Mar 2 in both; five 5.20 rows | `GoalPace.swift#goalPlan`; `GoalPaceTests.aDeadlineOnNoDay`, `aCheckpointOnNoDay`, `anOriginOnC239sKey`, `aTodayThatDoesNotParse`; Node 22 (f04 `v1.mjs`); C-237, C-239 |
| 2.21.9, 5.20 | Update (2026-12-18, K2.2 wave 3): a checkpoint `Reached` on C-239's keys prints the day in the JS (`Reached Oct 18`) and `Reached ` in Swift; `checkpointRow` of a `next` checkpoint whose `toGo` is null prints `fig(0)`; two 5.20 rows | Node 22 (f04 `v2.mjs`); `GoalPace.swift#checkpointRow`; C-239 |
| 3.2 | Update (2026-12-18, K2.2 wave 3): the open `DateWords` gap before 1582 reaches `GoalPace.dayText`, `whenText`, `paceRows` and `checkpointRow`, and GoalText's `goalSpan` and `specLine`'s project date (a day in the year 50: `Jun 17, 50` against the JS's `Jun 15, 50`); the same fix covers them | the wave's GoalPace and GoalText verifications |
| 3.5 | Update (2026-12-18, K2.2 wave 3): the signatures as built. `GoalStatus.init` (every field defaulted) and `stopped` joining with K2.4a or K2.8 (C-153); `GoalEngine.init(cal:viewer:)`; `GoalSeries.init` and `Day.init`. GoalForm: the memberwise inits (`GoalBinding`, `GoalBindingOption` with `binding`, `RatingBounds`, `GoalContext`, `GoalFormDraft()` as the JS's `{}`, `CheckpointRow`, `ReachKept`, `GoalKindWords`, `Hashable`, `GoalFormModel(cal:locale:viewer:)`), `CheckpointRow.stored: Double?`, `checkpointIssues` returning `[GoalPace.CheckpointIssue]`, the `subject:` overloads and `resolveBinding`'s `[]` defaults, `defaultAgg`'s `bounds: Bool = false`, `context`'s defaults (`inputMethod` has none), `checkpointNameBytes`, `targetSpan` held at `Int`'s ends, and `goalFrom` compared as an unordered object. GoalText: `init(cal:locale:words:viewer:)`, `runOut(_:now:cal:)`, `countText(_:_:locale:)`, `goalUnit(_:_:viewer:)`, `goalScaleOf` clamped, and a note on the private `fmtShort` (Readings may share it at K2.4a, keeping the raw-scale read) and `jsLowerCase` | `GoalEngine.swift`, `GoalForm.swift`, `GoalText.swift` at `8075ecc8`; C-31, C-33, C-153, C-183 |
| 3.12 | Update (2026-12-18, K2.2 wave 3): public memberwise inits on `PlanPoint`, `PaceAlong`, `PlanCheckpoint`, `PlanEnd`, `Plan` (every field defaulted), `CheckpointIssue`, `PaceRow` and `CheckpointWords`; `Plan.agg` and `reachAggOf`'s `''`; Sorts (the internal `v8Sort`, V8's order below 64 items) and Limits (`paceAlong`'s `t`) | `GoalPace.swift` at `8075ecc8` |
| 4 | Update (2026-12-18, K2.2 wave 3): steps 8 to 10 built (`8075ecc8`: `GoalEngineTests` 25, `GoalPaceTests` 32, `PaceTests` 7, `GoalTextTests` 31, `GoalFormTests` 38, `FigureHelpersTests` one more, 10), so K2.2 (steps 5 to 10) is built; the package at 737 tests in 54 suites at `8075ecc8`, from 603 in 49, and 738 with the fold's pins; `GoalStatus.stopped` waits for K2.4a or K2.8; next, as the README orders them, K2.3 (steps 18, 19 and 21), then K2.4 (steps 13 to 17: the rest of wave 3, steps 13 and 15, with 14, 16 and 17), then wave 4 (K2.4a) | the wave's final report; `git show --stat 8075ecc8` |
| 5.14 | Update (2026-12-18, K2.2 wave 3): the `goalEquals` rows are 05's `TrackerSettings.goalEquals` (05 §2.4, its rows in 05 §5.6), and the round trips compare with the goal Node writes; the key-order note reads the web's in-memory order; seven rows (a count goal on a measured amount, Final_Sigma, the signature's scale, `bindingId`'s null key, `targetSpan` past `Int`, `1e+25`, odd stored checkpoints) | `GoalFormTests`, `GoalTextTests` at `8075ecc8`; Node 22 (f04 `v1.mjs`, `v2.mjs`); 05 §2.4, §5.6 |
| 2.10.4 | Critic (2026-12-18, wave 3 fold): `specLine` reads a project's `targetDate` with GoalText's own `cal` (set at `init`, 2.10.3); a tracker has none | `GoalText.swift` (`init(cal:locale:words:viewer:)`, `jsNewDate(v["targetDate"], cal: cal)`) at `8075ecc8` |
| 2.21.6, 2.21.8, 5.20 | Critic (2026-12-18, wave 3 fold): on a broken line `canStartAgain` sees no `past`, so a By when gone by unmet doesn't offer Start again where the JS's text comparison gives `past` and offers it; a total or a count that is met still does (`plan.met` is the JS's); the year-100 row adds `canStartAgain` (false) and the JS's `points` `[(0, 4), (365, 24)]`, `t` NaN, `pace` `{ past, short 20 }` and `canStartAgain` true | Node 22, London (scratch fix-04 `c1.mjs`, the critic's); `GoalPace.swift#canStartAgain`; `GoalPaceTests.aTodayThatDoesNotParse` (`pace == nil`, and `!canStartAgain(p)`, pinned at the fold); 00 C-237 |
| 3.2 | Critic (2026-12-18, wave 3 fold): the ICU-data line names `en_GB`'s September ("Sep" in Swift on Linux, "Sept" in Node 22, ICU 78.3, CLDR 48) in every date `DateWords` prints, `GoalPace`'s and `GoalText`'s included, which the "For 00 and the README" list below cites | Node 22 (`toLocaleDateString('en-GB', { month: 'short', day: 'numeric' })` gives `18 Sept`); 00 §6.4 pitfall 12 |
| 3.5 | Critic (2026-12-18, wave 3 fold): `GoalBindingOption.binding` is computed, `{ get }` | `GoalForm.swift` at `8075ecc8` |
| 4 | Critic (2026-12-18, wave 3 fold): what follows K2.2 is in the README's order, K2.3 (steps 18, 19 and 21) first, then K2.4 (steps 13 to 17, the rest of wave 3 with 14, 16 and 17), then wave 4 (K2.4a); the 4 row above says the same | `docs/ios/README.md`, the build plan's K2.3, K2.4 and K2.4a and the start-here list |
| 2.21.1, 2.21.6, 5.20 | Update (2026-12-18, K2.2 wave 3): today's key doesn't parse for a `now` outside the years 1000 to 9999, as C-237 says, not only before 1000: `dayKey` writes `'10000-06-01'` and `'-5-06-01'` too, which `parseDayKey` reads as NaN and Swift's `Dates.parseDayKey` as nil; a By when stamped on an instant `stampDay` reads as a local day in such a year (`'0050-06-15T11:00:00.000Z'` is `'50-06-15'`) breaks the line when its key sorts after the origin as text, and makes no end in either runtime when it sorts before (`'10000-12-31'`); 2.21.6 says C-237's words (no pace at all, `met` and `past` included, though the JS's don't read the line; the goal's own status unaffected; Start again not offered for a By when gone by unmet); two 5.20 rows, computed and not yet in `GoalPaceTests` | Node 22, London (scratch k3fold2/r04 `v1.mjs`, `v3.mjs`, `v4.mjs`); a Swift probe of `GoalPace.goalPlan`, `canStartAgain` and `Dates.stampDay` on the working tree (k3fold2/r04 `probe/`); 00 C-237 |
| 2.21.6, 4, 5.20 | Update (2026-12-18, K2.2 wave 3): `GoalPaceTests.aTodayThatDoesNotParse` pins `canStartAgain` false (the fold's pin; still 32 tests), and the year-100 row says so; the package stands at 738 tests in 54 suites (737 at `8075ecc8`, plus 01's `OrderedJSONTests.negativeZeroReadsAsZero`, 01 §4.2) | `GoalPaceTests.swift`, `OrderedJSONTests.swift` in the working tree (738 `@Test`s in 54 files; `OrderedJSONTests` 15, `GoalPaceTests` 32) |
| 2.6.1 | Update (2026-12-18, K2.2 wave 3): only a `JSONValue` built in code holds a -0: one decoded from JSON reads as `.int(0)` (01 §4.2), so a stored record's -0 reaches the engine as +0, where the JS keeps -0, with the same label | 01 §4.2; Node 22 (k3fold2/r04 `v5.mjs`: `JSON.parse`'s -0 gives `min` and `current` -0 and the label `0  (0–0.5)`, as +0 does) |
| 2.9, 2.10.4, 3.5 | Update (2026-12-18, K2.2 wave 3): `nextCheckpoint`'s V8 powers of ten cite 00 §6.4 pitfall 60 (C-60 is the lone-surrogate ruling); `jsLowerCase` cites pitfall 81, in 3.5 and the 2.10.4 row; `goalFrom`'s note in 3.5 cites 05 §2.4 for `goalEquals` and 01 §4.2 for why no key order reaches a record (DAG-CBOR sorts a map's keys) | 00 §6.4 pitfalls 60 and 81; 01 §4.2; 05 §2.4 |
| 2.10.5 | Update (2026-12-18, K2.2 wave 3): `Reach 20 km` for a count goal on a measured number tracker is a web fault, which the README's "Web faults for the owner" lists | `docs/ios/README.md` |
| 5.14 | Update (2026-12-18, K2.2 wave 3): the `goalEquals` rows and the round trips' note cite 05 §2.4 (the rule) and 05 §5.6 (its rows), not 05 §2.0.2 (the stable-equality helper) | 05 §2.0.2, §2.4, §5.6 |
| Update log | Critic (2026-12-18, wave 3 fold): the "2.21.6, 4, 5.20" row above gives the count as 738 tests in 54 suites (737 at `8075ecc8`, plus 01's `OrderedJSONTests.negativeZeroReadsAsZero`), as §4 does | §4; `OrderedJSONTests.swift` in the working tree (738 `@Test`s in 54 files) |

### For 00 and the README

- **00, C-237:** 04 §2.21.6 reads it as written: a plan whose
  origin's, end's or today's key doesn't parse draws no line and has no
  pace at all, `met` and `past` included, while `deriveGoalStatus` still
  says whether the goal is met, and Start again is not offered for a By
  when gone by unmet. Today's key doesn't parse outside the years 1000
  to 9999 (`dayKey` writes `'100-06-01'`, `'10000-06-01'`,
  `'-5-06-01'`), as C-237 says. Its reason column names a deadline or
  checkpoint stamped on a noon key that names no day
  (`'2026-13-45T12:00:00Z'`); a stamp `stampDay` reads as a local day
  outside those years reaches it too (`'0050-06-15T11:00:00.000Z'` is
  `'50-06-15'`: 04 §2.21.1, §2.21.6, §5.20), which the column could name.
- **00 §6.4, pitfall 60:** V8's `10 ** -p` is one ulp off the nearest double
  at p = 4, 5, 17, 20 and 21; `GoalForm.nextCheckpoint` keeps V8's values
  (04 §2.9).
- **00 §6.4, pitfall 81:** the JS's `toLowerCase()` applies Final_Sigma and Swift's
  `lowercased()` doesn't; 04 §2.10.4 names `GoalText.jsLowerCase`. Other
  `lowercased()` sites in TrackerKit are not yet audited (the README can
  carry the audit).
- **00 §6.4, pitfall 12 (ICU data):** in en_GB Swift on Linux prints
  "Sep" and Node 22 (ICU 78.3, CLDR 48) "Sept", in every date `DateWords`
  prints, `GoalPace`'s and GoalText's included (04 §3.2); it comes from
  the ICU data, not from these files.
- **00 C-179:** GoalEngine's frequency words (`__proto__`, `constructor`,
  `hasOwnProperty`) read as `day` (04 §5.8).
- **README:** K2.2 is built (04 §4): wave 3 at `8075ecc8`, 133 tests in
  5 new suites and one more in `FigureHelpersTests`, the package at 737
  tests in 54 suites at `8075ecc8` and at 738 with the fold's pins (01's
  `OrderedJSONTests.negativeZeroReadsAsZero`, and `canStartAgain` in
  `GoalPaceTests.aTodayThatDoesNotParse`). K1.1's `DateWords` follow-up now also reaches
  `GoalPace`'s and GoalText's day words (04 §3.2).
- **Critic (2026-12-18, wave 3 fold), README:** 5.20's year-100 row
  holds `canStartAgain` false (04 §2.21.6, C-237), pinned at the fold:
  `GoalPaceTests.aTodayThatDoesNotParse` has
  `#expect(!GoalPace.canStartAgain(p))` (still 32 tests). 5.20's two
  rows after it (a By when stamped in the year 50 and in 10000; a `now`
  in the years 10000 and -5) are computed with Node 22 and a Swift probe
  and are not yet in `GoalPaceTests`; a later TrackerKit session can pin
  them.
- **Web faults for the owner:** none new from this file; a count goal on
  a measured number tracker printing `Reach 20 km` is built as the web
  does (04 §2.10.5), and the README lists it.

### Merge (2026-12-18: main d56a583, #179's GPX scanner)

Main moved from `7ad3c23` to `d56a583` with #179 ("Read GPX in linear
time: a scanner in place of parseGpx's expression"), merged into this
branch at `88e10b9`. #179 changed only `src/utils/routeParse.js`,
`scripts/check-routes.mjs` and `docs/design/data-map.md`, which 09
reads; none of this spec's modules or benches changed, so its text and
vectors stand as at `7ad3c23`. Checked with Node 22 on the merged tree
(`TZ=Europe/London`): `check-checkin` 501, `check-checkin-flow` 415/415,
`check-checkin-setup` 33/33, `check-reminders` 281,
`check-tracker-models` 1631/1631, `check-timeprojgame` 203/203,
`check-journalboard` 334/334, `check-goal-pace` 405/405 and the
backend's `check-push` 38604, all passing.

| Section | Change | Rests on |
|---|---|---|
| Front matter | Critic (2026-12-18, wave 3 fold): the spec follows `7ad3c23`, and the files above are as at main `d56a583` (`7ad3c23` plus #179, 09's GPX scanner, which changed none of them; 00's Web baseline), so `7ad3c23` is no longer called main | `git diff --stat 7ad3c23e d56a5833` (`routeParse.js`, `check-routes.mjs`, `data-map.md`); 00's Web baseline |

### For 00 and the README

- None: 00's Web baseline already says every spec but 09 reads its
  files as at `7ad3c23`.

## Update log (2026-12-25: as built)

Built (README K2.1 to K2.4, K2.9). Corrected in place: §2.3, §2.11.1, §3.2,
§3.8, §3.11, §5.5, §5.13. The rest, where §3 and the files differ:

| Section | As built |
|---|---|
| §2.3 | a time that can't be read always counts as changed in the merge's compare (`NaN` equals nothing), in both apps |
| §2.7, §3.4 | `habitStreak` ends within the periods logged (C-238) |
| §2.19.3, `restoreRoundOps` | the JS also edits a round whose two equal cells list their members in another order; a `JSONObject` has no order, so that needless edit isn't written |
| §3 (`ProjectModel`, `Readings`) and 05 (`Kept`) | the lines that warn once take a `LogSink`; `sink.once()` is the web's one warning a caller |
| §3.6 | `Readings.notYetToday` gives a `NotYetToday` struct |
| §3.7 | `LevelStats`, `LevelingInput`, `XPSource` and `Leveling(cal:)` have public inits |
| §3.8 | `inferRollupDimension` and `serializeRollups` take stored fields and draft rows; `ProjectSteps.paceLine` is empty where the start or finish can't be read (JS: "Behind the pace for …") |
| §3.8 to §3.10 | inits: `TimeTracking(cal:dates:)`, `TimeEntryForm(cal:)`, `Journal(cal:words:)`, `GameModel(locale:)`, `Scorecard(locale:)`, `GameVariant`, `GameTemplate`; `CricketGrid.Cell`, `.Row`, `.Side` |
| §3.11 | `CheckinSetup(cal:words:)`, `CheckinModel(cal:)`; `OccurrenceMerge.merge(…, cal:)` and `Reminders.isPausedAt(…, cal:)` take the calendar; `CheckinWindow` reads `from`/`to` before `start`/`end`, field by field |
| §3 table, §4 row 20 | the check-in's flow is three files: `CheckinFlow.swift`, `CheckinFlowReadings.swift`, `CheckinFlowSummary.swift` |
| §5.4, the last-session row | `[('Squat',''), …]` is a session with a bare Squat row before the two; the bench's own is the two |
| §5.6, `howMany` and the random walk | a count kept as text reads as its number, so it takes a `JSONValue?`; the seed is a `Double`, since JS's product passes 2^53 and rounds |

## Update log (2026-12-26: the web's faults, mended in both)

`../web-faults.md` §2 has each. Here: §2.3 (128 entries), §2.11.1 (`fmtShort`),
§2.15 and §2.18.2 (a project's day that names no date), §2.17's figure a record
can't hold, a match scored by its rounds, the streak over a skipped day, and a
connected count's singular in a goal's words and pace. The second round:
a typed figure (§2.12.1), the unit beside a 1 in the goal's steppers (§3.4,
`GoalFormModel.goalUnit`), and `paceWords` and `typedStored`, which nothing
called, are gone. The web's goal tables,
its field scales and its choices are read by their own keys now, as here
(C-179), and `goalSpan` takes its clock from the caller.

## Update log (2026-12-26: the web's last round)

`../web-faults.md` §2; 00 C-274 and C-271. Here: `formatPlaces`, `formatFixed`
and `forOthers` (§2.0.2, §3.2), `goals.round`, `fmtReal` and `fmtShort` in the
reader's signs, `printsSomething` compared with what 0 prints as (§2.21.9; a
goal behind its pace read "on pace" where the digits aren't 0 to 9), `rowNeeds`
and `unheldWords` (§2.9), and `pickerBounds`, `nextCeiling` and `numberWrite`
gone (§1, §2.11.5, §3.6, §5). Suites: `ReaderSignsTests`, `GoalPaceTests`,
`ReadingsTests`.

## Update log (2026-12-31: goals, checkpoints and badges, with the web)

Web D-46, P21.3 and P21.4; 00 C-305. §2.22 is new (`reached.js`). §2.14: the weights and
cap for what was reached, 38 badges in families, streaks counted in days, the badges'
own counts (2.14.4a) and `checkinXp` (2.14.5b). §2.21.2: `isReachedOnce`, which
`buildsOverTime` now asks. Every value was printed by the web's code (Node 22,
`TZ=Europe/London`). Suites: `ReachedTests` new, `LevelingTests`.

## Update log (2026-12-31: a date in its parts)

`DateWords.parts` and `DatePart` (new; §2.0.3, §3.2), `formatToParts` for the
same option sets, read from the localized pattern. Its one caller is 06's
`Groups.dayRange`, a challenge's window inside one month (06's update log of
the same day). No template was added. Suite: `JSFormatTests`
(`dateWordsInTheirParts`, `patternPieces`).

## Update log (2027-01-01: a check-in's streak)

§2.1.16: the streak reads only the day of each finished occurrence
(`finishedDays(in:of:)`, `CheckinModelTests.theDaysItWasFinished`). No figure
changed.
