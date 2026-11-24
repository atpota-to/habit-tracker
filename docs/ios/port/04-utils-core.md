# iOS port spec 04: utils-core (the pure models)

Scope of this file, every one read in full:

- `src/utils/`: `checkin.js`, `checkinFlow.js`, `checkinFlowMerge.js`,
  `checkinSetup.js`, `reminders.js`, `goals.js`, `goalForm.js`, `goalText.js`,
  `metrics.js`, `analytics.js`, `readings.js`, `dates.js`, `duration.js`,
  `format.js`, `num.js`, `labels.js`, `leveling.js`, `levelText.js`, `pace.js`,
  `clock.js`, `timeTracking.js`, `timeEntry.js`, `dataset.js`, `project.js`,
  `projectSteps.js`, `completions.js`, `game.js`, `gameScorecard.js`,
  `cricket.js`, `journal.js`.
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
  (leveling read at a given `now`).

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
otherwise.

---

## 0. The fifteen facts a builder must not get wrong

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
   (`1.0005` → `"1.001"`). `fmtReal(n, scale>0)` is `n.toFixed(min(scale,3))`:
   no grouping, rounding on the **exact binary value** (`1.005.toFixed(2)` →
   `"1.00"`, `2.345.toFixed(2)` → `"2.35"`). Use `jsToFixed` from 01-model for
   the second and the algorithm of 2.0.2 for the first.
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
    then the URI): `jsLocaleCompareBase` (01-model 4.14).
14. **Leveling XP mirrors SQL (`sql/017`'s `trackerapp_levels` view,
    re-created in `018`, `019`, `022` and last in `023`).** Weights:
    `entry 12, autoEntry 3, activeDay 4, milestone 30, tracker 20, folder 8,
    challengeCreated 50, challengeJoined 30, follow 6, like 2, referral 100`.
    Many-per-day substrates (`time`, `list`, `dataset`, `game`) score per
    `(tracker, date)`; backfilled entries never score; linked milestones never
    score. Level curve `cumulativeXp(L) = 50·L·(L-1)`.
15. **Nothing here reads the clock except where the JS defaults `now = new
    Date()`.** Swift takes `now: Date` and `cal: JSCalendar` (time zone)
    as parameters everywhere; where JS reads the real clock with no parameter
    (`metrics.lastNPeriods`, `lastNDays`, `heatmapDays`, `todayState`,
    `todayValueScaled`, `forgivingStreak`, `format.relativeTime`,
    `format.dayLabel`), Swift adds a `now:` parameter with no default
    (00 C-31): the caller hands it the clock's time, and tests pin it.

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
| `isWorkout` | `(tracker) → bool` | a field key `sets` or `reps` (lowercased) |
| `questionFor` | `(tracker, kind?, {day?}) → string` | the card's h1 |
| `noLabelFor` | `(tracker, kind?, {day?}) → string \| null` | the real no |
| `takesNote` | `(kind) → bool` | not note/project/game |
| `hintFor` | `(kind, {layout, dayLabel}) → string \| null` | hint under the question |
| `keysLine` | `({rating, note, reviewing, later}) → string` | desktop keys line |
| `footHintFor` | `(kind, tracker, {rows}) → string \| null` | line under the card on a phone |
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
| `claimedOn` | `(records, checkinId, date, {except}) → rkey[]` | entries other occurrences that day listed |
| `sessionTimesFor` | `(date, seconds, {now, startedAt}) → {startedAt, endedAt} \| null` | when a typed duration happened |
| `realValue` | `(tracker, entry) → number \| null` | unscaled entry value |
| `stepFor` | `(tracker) → number` | `1/10^scale` (scale clamped 0..6) |
| `weeklySumGoal` | `(tracker) → {target} \| null` | weekly summed reach |
| `dailyTarget` | `(tracker) → number \| null` | a day's own target |
| `weekSum` | `(tracker, entries, date, {excludeDate}) → number` | Monday-week real sum up to date |
| `amountPicks` | `(tracker, entries, date) → [{value,label,sub?}]` | amount quick picks (≤3) |
| `countPicks` | `(tracker) → [{value,label,sub?}]` | count quick picks (≤3) |
| `amountStart` | `(tracker, entries, date) → number` | where the amount card opens |
| `rowDetail` | `(fields, entry, {skipKey}) → string` | "5 × 5 · 80 kg" |
| `sessionRows` | `(tracker, entries) → [{id,name,detail,entry}]` | rows for RepeatForm |
| `lastSessionBefore` | `(entries, date, {exclude}) → {date, rows} \| null` | previous workout |
| `sameRows` | `(a, b) → bool` | same fields in order |
| `rowChanges` | `(entries, rows) → {keep, edit, add, remove}` | in-place workout edit |
| `cardMeta` | `(tracker, kind, entries, date, {locale}) → string \| null` | header right side |
| `runOfDays` | `(entries, date) → int` | days in a row with value > 0 |
| `weekSeries` | `(tracker, entries, date, {locale, today}) → series` | Mon..date chart columns |
| `lastNoteBefore` | `(entries, date) → {text, date} \| null` | newest note before date |
| `noteTitle` | `(noteDate, date, locale) → string` | "Your note yesterday" |
| `ratingWeekNote` | `(tracker, series) → string \| null` | "Average 3.3. Yesterday: Good." |
| `answerReading` | `(tracker, kind, answer) → {strip, value, extra}` | an answer in words |
| `sequenceFor` | `(checkin, occurrence, trackers, entriesByTracker, later, day, {order}) → items` | every card in order |
| `resolveOccurrence` | `(checkin, now, ctx) → action` | which occurrence the flow opens |
| `summaryOccurrence` | `(checkinId, records, today) → record \| null` | default summary occurrence |
| `numberWord` | `(n) → string` | 0..10 in words |
| `summaryLine` | `({answered,skipped,later,open}, {layout}) → string` | D3 line |
| `challengePeriodWords` | `(startDate, endDate, locale) → string` | "in October" / "so far" |
| `raceRank` | `(ranked) → int \| null` | your rank on a board of ≥2 |
| `raceTitle` | `(name, rank) → string` | "Now 2nd in …" |
| `laterWords` | `(checkin) → string` | "Later, open till noon" |
| `privacySentence` | `(trackers) → {kind, text} \| null` | the one privacy sentence |
| `streakWords` | `(checkin, result) → {value, rule} \| null` | streak with its rule |

Out-of-scope deps: `scale.fromStored`, `dataset.fieldDisplay/newestFirst/namingField` (in scope), `readings.fmtReal/fmtShort` (in scope), `kinds.goalOf`.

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
| `REMINDER_LABEL`, `REMINDER_COPY`, `PRIVACY_LINE_REMINDING` | consts | copy (verbatim 2.5) |
| `reminderPrivacy` | `(kind) → string` | privacy sentence |
| `deviceReminds` | `(deviceSnap) → bool` | any check-in with `remind: true` |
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

Private: `clamp01`, `startOfDay`, `targetFraction`, `latestReading`,
`daysSinceLastPositive`, `shape`, `resolveSeries`, `deriveStreak`,
`deriveReach`, `deriveRange`, `deriveLimit`, `round`.

### 1.7 `goalForm.js`

| Export | Signature | Purpose |
|---|---|---|
| `PER_DAY` | const `{day:1, week:7, month:30.4, year:365}` | pace divisors |
| `GOAL_KIND_WORDS`, `GOAL_FORM_OPTIONS` | consts | words (verbatim 2.9) |
| `goalKindsFor` | `(substrate, inputMethod) → kind[]` | `[]` for project, else `goalsForInput` |
| `reachAggFor` | `(substrate, inputMethod) → agg[]` | `REACH_AGG_FOR_INPUT` lookup |
| `defaultAgg` | `(substrate, inputMethod, bounds?) → agg` | mean for a bounded input, else first |
| `resolveBinding` | `(goal, fields, rollups) → binding \| null` | dataset goal binding |
| `bindingOptions` | `(fields, rollups, goalType) → options` | what a dataset goal can measure |
| `bindingId` | `(binding) → string` | `'count::'`, `'field:k'`, `'rollup:k'`, `''` |
| `goalContext` | `({type, substrate, inputMethod, scale, unit, rating, binding}) → ctx` | form context |
| `goalFormFrom` | `(goal, ctx) → form` | stored goal → form strings |
| `goalFromForm` | `(form, ctx) → goal` | form → `#goal` |
| `goalFormSignature` | `(ctx) → string` | re-init key |
| `goalTargetSpan` | `(form, ctx) → {min, max}` | picker span (scaled) |
| `goalFormPace` | `(form, ctx) → string` | "That is 2.9 km a day." |
| `goalFormDuration` | `(form) → string` | "That is 2h 15m." |

Out-of-scope deps: `kinds.REACH_AGG_FOR_INPUT`, `kinds.goalsForInput` (01-model
3.14), `dates.dateToIso/isoToDate` (in scope).

### 1.8 `goalText.js`

| Export | Signature | Purpose |
|---|---|---|
| `goalLine` | `(goal, scale, substrate) → string` | spec-grammar line |
| `INPUT_WORDS` | const | input methods in words |
| `runOut` | `(targetDate, now) → string` | "6 weeks left" |
| `goalClause` | `(tracker) → string \| null` | "goal 20 km a week" |
| `specLine` | `(tracker, {goal, now}) → string` | "Time · a timer · goal 30m a day" |
| `goalWords` | `(tracker, goal?) → string` | settings row phrase |
| `paceWords` | `(tracker, goal) → string` | "2.9 km a day" |
| `readTarget` | `(fmt, unit, value) → string` | value with unit |

Out-of-scope deps: `trackerSettings.goalScaleOf(v, goal)` and
`trackerSettings.goalMeasure(tracker, entries, goal).unit` (contracts in
2.10.5).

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
| `dailyItemCounts` (alias `dailyCountEntries`, the old name: no caller, not ported) | `(entries) → [{value:{date,value}}]` | rows per day, ascending |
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
| `findSessionConflicts` | `(entriesByTracker) → conflicts` | double stops |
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
| `fmtReal` | `(n, scale) → string` | toFixed(min(scale,3)) or formatNum |
| `fmtShort` | `(n, scale) → string` | fmtReal minus trailing zeros |
| `trackerReading` | `(tracker, entries, now, ctx) → string` | figure under a name |
| `runningTotal` | `(tracker, entries, date, now, ctx) → {text, cadence}` | a period's running figure |
| `entryText` | `(tracker, item) → string` | one entry in words |
| `notYetToday` | `(trackers, entriesByTracker, now) → [{uri,name,label}]` | nothing today |
| `soloFigure` | `(tracker, entries, now, liveSeconds, ctx) → {fig, sub} \| null` | page head |
| `figureFor` | `(tracker, entry) → string` | one number entry |
| `weekNumberFigures` | `(tracker, entries, win, now) → {...}` | week figures |
| `quickInputFor` | `(tracker) → input \| null` | one-tap input method |
| `pickerBounds` | `(tracker, entries, {ceiling, now}) → bounds \| null` | picker span |
| `typedStored` | `(text, scale) → int \| null` | exact typed figure |
| `nextCeiling` | `(value, max) → int` | grow the picker |
| `numberWrite` | `(tracker, entries, value, now) → {value, op}` | add vs set |
| `itemReading` | `(item) → string` | an AppView feed item's reading |

Out-of-scope deps: `kept.paceFor(tracker)`, `kept.keptOnDate(...)` (contract
2.11.6), `connection.unitFor(tracker, n)` (singular unit for a connected count
of 1), `connection.hasConnection`, `format.formatReading` (in scope).

### 1.12 `dates.js`, `duration.js`, `format.js`, `num.js`, `labels.js`

`dates.js`: `dayKey(d=now)`, `parseDayKey(key)`, `dayName(d)` "Wed 16",
`isoWeek(d)`, `weekWindow(anchor, now)` → `{start, end, cols[7]}`,
`shiftWeek(anchor, delta)`, `weekDays(now)` (rolling 7, today last),
`dateToIso(d)` (local midnight ISO or undefined), `isoToDate(iso)` (local day
or ''), `plusDays(n, from)`, `hhmm(x)` ('' when none), `shortDate(iso)` ("Aug
20"), `weekdayName(d)` (English), `groupByDay(entries, now)`.

`duration.js`: `formatDuration(s)` "2h 15m", `formatClock(s)` "MM:SS"/"H:MM:SS",
`formatDurationPadded(s)` "1h 06m", `hoursMins(s)` "1:32", `hoursSpaced(s)`
"1 h 06", `hmsToSeconds({hours, minutes, seconds})`.

`format.js`: `relativeTime(iso)` (real clock), `timeLabel(iso)`,
`dayLabel(dateStr)` (real clock), `formatNum(n)`, `formatCompact(n)`,
`formatReading(value, unit, dash='—')`, `pluralize(n, one, many)`.

`num.js`: `clamp(v, lo, hi)`, `snapToStep(raw, step, min, max)`,
`ratio(value, min, max)`, `pct(...)`, `pctStr(...)`, `initials(name)`.

`labels.js`: `LABELS`, `LABEL_IDS`, `labelOf(trackerOrRaw)` (also default),
`labelName(id)`.

### 1.13 `leveling.js`, `levelText.js`, `constants/schemes.js`

`leveling.js`: `XP`, `cumulativeXpForLevel(level)`, `levelForXp(xp)`,
`levelProgress(xp)`, `TITLES`, `titleForLevel(level)`,
`schemesUnlockedBetween(from, to)`, `titleUnlockedBetween(from, to)`,
`nextSchemeUnlock(level)`, `BADGES`, `BADGES_BY_ID`, `deriveStats(state)`,
`computeXp(stats)`, `levelingFromXp(xp)`, `deriveLeveling(state)`.

`levelText.js`: `levelWords({level, title, progress})` →
`{head, xp, toNext, pct, into, span, left}`.

`schemes.js`: `COLOR_SCHEMES`, `DEFAULT_SCHEME`, `SCHEME_IDS`,
`UNLOCKABLE_SCHEMES`, `isSchemeUnlocked(scheme, level, referralPremium)`.

### 1.14 `pace.js`, `clock.js`, `timeTracking.js`, `timeEntry.js`

`pace.js`: `daysBetween(a, b)`, `targetPace({...})`,
`targetPaceForTracker(tracker, {current, today})`, `projectPace({...})`.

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
`slug(s)`, `newField(id)`, `detailOf(f)`, `serializeFields(rows)`,
`numericFieldKeys(rows)`, `fieldsToRows(fields, makeId)`,
`rollupsToRows(rollups, makeId)`, `isValidExpr(expr, fieldKeys)`,
`serializeRollups(rows, fieldKeys)`, `ratingOptions(f)`, `blankDraft(fields)`,
`rowToDraft(fields, entry)`, `draftToFields(fields, draft)`,
`missingRequired(fields, draft)`, `fieldDisplay(field, fv)`,
`fieldFigure(field, fv)`, `fieldHead(field)`, `fieldKeyLine(f)`,
`rollupAstsFor(rollups, fieldKeys)`, `astVars(ast)`, `rowRollup(entry, ast,
fieldScales)`, `rowLine(fields, entry, {skipKey})`, `namingField(fields)`,
`bestPerField(fields, entries)`, `bestByName(fields, entries, {limit})`,
`newestFirst(entries)`, `fieldScalesOf(fields)`, `headlineMeasure(fields,
rollups)`, `measureValue(measure, entry, fieldScales)`, `weeklyVolume(entries,
weekKeys, measure, fieldScales)`, `lastSession(entries)`, `tableLayout(fields,
measure)`. Out-of-scope dep: `tid.generateRkey` (01-model `generateTid()`).

### 1.16 `project.js`, `projectSteps.js`, `completions.js`

`project.js`: `resolveMilestones(project, trackers, entriesByTracker, now?)`,
`stepsInOrder(milestones)`, `missingLinkCtx(project, ctx, where)`,
`projectSteps(project, ctx, where)`, `projectProgress(project, trackers,
entriesByTracker)`, `linkedNote(m, trackers)`, `projectSpan(project, now)`.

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

`completions.js`: `completionSnapshot(trackers, entriesByTracker)`,
`completionEvents(prev, next, trackers)`, `completionTitle(event)`.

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

---
## 2. Semantics and gotchas the port must preserve

### 2.0 Cross-cutting rules

#### 2.0.1 JS local time (`JSCalendar`)

The JS code builds and walks local times with these primitives; each must
behave identically in Swift:

| JS | Meaning | Swift (`JSCalendar`, section 3.2) |
|---|---|---|
| `new Date(y, m0, d, h=0, mi=0, s=0, ms=0)` | `MakeDay`/`MakeTime` with overflow (`m0=12` is next January, `d=32` rolls, `mi=90` is +1h30), then local → UTC | `make(y, m0, d, h, mi, s, ms)` |
| `d.getFullYear()/getMonth()/getDate()/getHours()/getMinutes()/getDay()` | local fields (month 0-based, `getDay` 0 = Sunday) | `parts(of:)` |
| `x.setHours(0,0,0,0)` (`startOfDay`) | `make(y, m0, d)` from the local fields | `startOfDay(_:)` |
| `x.setDate(x.getDate() + n)` | `make(y, m0, d + n, h, mi, s, ms)` keeping the wall time; the sum is made in `Double`, as JS makes it, so no `n` overflows (the result stops at ±8.64e15 ms where JS gives an Invalid Date) | `addingDays(_:to:)` |
| `x.setMonth(x.getMonth() + n)` / `setFullYear(y + n)` | same with month / year (day overflow rolls: Jan 31 + 1 month = Mar 3) | `addingMonths`, `addingYears` |
| `new Date('YYYY-MM-DDT00:00:00')` / `` new Date(`${date}T${HH:MM}:00`) `` | local parse = `make(...)`; invalid text = Invalid Date | `parseLocal(_:)` |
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

**Calendar.** Gregorian only, `timeZone` injected (default
`TimeZone.current`); never `Calendar.current` (01-model 3.6).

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
  `goals.round(n)` = `Math.round(n * 100) / 100` printed this way: `14.1`,
  `20`, `71.8`, `0.82` etc.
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
  4. Group the integer part as the locale groups it and in the locale's digits (threes with its
     grouping separator in most; `12,34,567` in en-IN; no separator below five digits in es-ES,
     it-IT or pl-PL; these conventions are read once per locale from Foundation's number format style);
     join the fraction with the locale decimal separator (en-US `1,234.568`,
     de-DE `1.234,5`, fr-FR `1 234,5` with U+202F).
  5. Negative: prefix the locale minus (`"-"` in en-US). `-0` prints `"-0"`
     (JS does; reachable via `Math.round(-0.4)`), and `-0.0004` prints `"-0"`.
  Do not use `NumberFormatter` with default settings: its default rounding is
  half-even on the binary value. If `NumberFormatter` is used, set
  `numberStyle = .decimal`, `maximumFractionDigits = 3`, `minimumFractionDigits = 0`,
  `roundingMode = .halfUp`, and feed it `Decimal(string: jsNumberString(abs(n)))`
  so it rounds the shortest decimal, not the binary value; then add the sign.
- `toLocaleString()` with no options (levelText) is the same as `formatNum`
  for the integers it prints.
- `formatCompact(n)`: `n == null || Number.isNaN(n)` → `'0'`; `|n| < 1000` → `formatNum(n)`; else the first of
  `1e9 'B'`, `1e6 'M'`, `1e3 'k'` with `|n| >= v`:
  `(n / v).toFixed(1).replace(/\.0$/, '') + suffix` (`1250` → `"1.3k"`,
  `12000` → `"12k"`, `1e21` → `"1000000000000B"`).

#### 2.0.3 Dates to words (locale)

| JS options | Swift `DateFormatter.setLocalizedDateFormatFromTemplate` | en-GB / en-US |
|---|---|---|
| `{ weekday: 'long' }` | `"EEEE"` | Sunday / Sunday |
| `{ weekday: 'long', day: 'numeric', month: 'long' }` | `"EEEEdMMMM"` | Sunday 18 October / Sunday, October 18 |
| same + `year: 'numeric'` | `"EEEEdMMMMy"` | Monday 4 January 2027 (en-GB may print `Monday, 4 January 2027`; the bench accepts either) |
| `{ day: 'numeric', month: 'long' }` | `"dMMMM"` | 12 October / October 12 |
| `{ month: 'long' }` | `"MMMM"` | October |
| `{ month: 'short', day: 'numeric' }` | `"MMMd"` | 20 Aug / Aug 20 |
| `{ day: 'numeric', month: 'short' }` | `"dMMM"` | 31 Oct / Oct 31 |
| `{ month: 'short', year: '2-digit' }` | `"MMMyy"` | Oct 26 / Oct 26 |
| `{ weekday: 'short', month: 'short', day: 'numeric' }` | `"EEEMMMd"` | Tue 30 Jun / Tue, Jun 30 (30 June 2026 is a Tuesday) |
| same + `year: 'numeric'` (05 §2.0.5) | `"EEEMMMdy"` | Mon, 4 Jan 2027 / Mon, Jan 4, 2027 |
| `{ month: 'short', day: 'numeric', year: 'numeric' }` (06 §2.0.3) | `"MMMdy"` | 1 Oct 2026 / Oct 1, 2026 |
| `toLocaleTimeString({ hour: 'numeric', minute: '2-digit' })` | `"jmm"`, then the hour field cut to one letter | 20:20 / 8:20 PM; 9:05 / 9:05 AM |

`hour: 'numeric'` never pads the hour: en-GB, de-DE and fr-FR read `9:05` and
`0:00`, where the locale's own pattern is `HH:mm` and the template alone
gives `09:05`. (`Intl.DateTimeFormat` asks ICU to keep the hour as wide as it
was asked for; `DateFormatter` cannot.) After
`setLocalizedDateFormatFromTemplate("jmm")`, collapse a doubled hour letter
(`HH`, `hh`, `kk`, `KK`) outside quoted text in `dateFormat`.

Every formatter gets the injected `locale` and the injected `timeZone`
(formatters are not `Sendable`: create per call or cache per (locale, tz) in a
lock). `undefined` locale in JS = the device locale. Test vectors pin
`en-GB` / `en-US`; Linux ICU and Darwin ICU can differ in punctuation, so
date-word tests must assert with the same tolerance the JS benches use
(regexes such as `/^Wednesday,? 31 December 2025$/`).

Every formatter also gets `gregorianStartDate =
Date(timeIntervalSince1970: -9_007_199_254_740.992)` (-(2^53) ms, before the
first JS date). ICU's Gregorian calendar is the Julian one before 15 October
1582, and V8 moves that change to this instant, so JS words every date in the
Gregorian calendar: `new Date('1500-03-01T12:00:00Z')` reads `Mar 1`, where a
formatter left as it is made writes `Feb 20` (and `JSCalendar`, so `dayName`,
says the 1st). ICU moves it for the Gregorian calendar alone: a locale whose
calendar is Buddhist or Japanese keeps the Julian days before 1582, as it
does in V8 (th-TH: `20 ก.พ.`).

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
  `[y, monthIndex, d]`.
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
public static func seed(id: String, date: String) -> UInt32 {
    var h: UInt32 = 0x811c9dc5
    for unit in "\(id)|\(date)".utf16 {          // charCodeAt = UTF-16 code unit
        h ^= UInt32(unit)
        h = h &* 0x01000193                      // Math.imul then >>> 0
    }
    return h
}
public struct CheckinLCG: Sendable {
    private var s: UInt64
    public init(seed: UInt32) { s = UInt64(seed) }
    public mutating func next() -> Double {
        s = (s &* 1_664_525 &+ 1_013_904_223) & 0xFFFF_FFFF   // < 2^53 in JS too, so exact
        return Double(s) / 4_294_967_296.0
    }
}
public static func randomMinutes(id: String, date: String, count: Int?, window: CheckinWindow?) -> [Int] {
    let n = count.map { min(24, max(1, $0)) } ?? 1            // JS: Number.isInteger(count) else 1
    let (start, end) = windowMinutes(window)
    var rand = CheckinLCG(seed: seed(id: id, date: date))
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
`isWorkout`: any field key lowercased equals `sets` or `reps`.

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
- else by kind: rating `How was ${lower(name)} ${when}?`; amount/count `How
  many ${unit} ${when}?` when a trimmed unit exists else `${name} ${when}?`;
  time `How long for ${lower(name)} ${when}?`; note/choice `Anything for
  ${lower(name)} ${when}?`; project `Any progress on ${lower(name)}?`; others
  `${name} ${when}?`.

`noLabelFor(tracker, kind, { day })` (here `name` is `lower(nameOf(tracker))`
for every kind): amount/time `No ${name} ${when}`;
workout `No training ${when}` if `isWorkout` else `No ${name} ${when}` (a
dataset `Yoga` with no sets/reps field → `No yoga today`); game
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
it to type`; workout with rows > 1 → `Each lift is saved as its own row` (if
`isWorkout`) else `Each row is saved on its own`; else null.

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

`privacySentence(trackers)`: falsy items dropped; empty → null. `off` =
visibility `!== 'public'` (absent counts as off).

```
none off  → { kind: 'public', text: n === 1 ? `${name} is public.` : 'Your answers are public.' }
all off   → { kind: 'off-profile', text: n === 1 ? `${name} is off your profile.` : 'Your answers are off your profile.' }
mixed, >3 → { kind: 'public', text: `${cap(numberWord(k))} of these are off your profile. The rest is public.` }
mixed     → { kind: 'public', text: `${listWords(names)} ${k === 1 ? 'is' : 'are'} off your profile. The rest is public.` }
listWords: 1 → the name; else `a, b and c`
```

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

- `stepFor(tracker)`: `scale = clamp(scale, 0, 6)`; `Number((1 / 10 ** scale).toFixed(scale))`
  (`1`, `0.1`, ..., `0.000001`).
- `weeklySumGoal(tracker)`: reach, aggregation `sum`, `targetValue != null`,
  and (`period === 'week'` or, with no period, cadence `weekly`) →
  `{ target: fromStored(Number(targetValue) || 0, scale) }`.
- `dailyTarget(tracker)`: reach with a target, not a weekly sum (`period
  week` or cadence weekly), not mean → `fromStored(target, scale)`.
  (A `latest` reach with cadence daily is a daily target: Water 8.)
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
- `amountStart(tracker, entries, date)`: today's real value; else the pick
  with a `sub`; else the last entry before `date` (array order) when its value
  is > 0 (rounded to scale); else the first pick; else 0.

#### 2.2.5 Workouts

- `rowDetail(fields, entry, { skipKey })`: per field (schema order) the
  `fieldDisplay(f, byKey[f.key])` text; skip `skipKey` and empties; `text`/
  `choice` → words; `number` without a unit → plain; everything else → rest.
  Result `[...words, plain.join(' × '), ...rest].filter(Boolean).join(' · ')`.
- `sessionRows(tracker, entries)`: namer = first `text` field; name =
  trimmed `text || choice` of that field value, else `Row ${i+1}`; id =
  `e.rkey || `row-${i}``; detail = `rowDetail(..., { skipKey: namer?.key })`.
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

`cardMeta(tracker, kind, entries, date, { locale })`:

| kind | text |
|---|---|
| amount | weekly sum → `This week: ${withUnit(`${fmtReal(weekSum excl date)} of ${fmtShort(target)}`, unit)}`; daily target → `Goal ${withUnit(fmtShort(target), unit)}`; else null |
| count | daily target → `Goal ${fmtShort(target)} a day` else null |
| yesno | `runOfDays(entries, date) > 1` → `${n}-day streak` else null |
| workout | streak goal, cadence weekly, `timesPerPeriod > 0` → `${distinct dates in [weekStart(date), date)} of ${per} this week` |
| note, choice | the last entry (array order) before `date` → `Last note ${dayWord(lastDate, date, locale)}` (null if no word) |
| project | `${done count} of ${milestones.length} steps` (stored `done` only; null without steps) |
| time, others | null |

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
amount  → v null → blank; text withUnit(fmtReal(v), unit)
          extra = weeklySumGoal && date ? `${fmtReal(weekSum(allEntries, date))} of ${fmtShort(target)} this week` : null
workout → none → blank; previous && sameRows(entries, previous.rows) → w = dayWord(previous.date, today || date)
          text = w ? `same as ${w}` : 'same as last time' → { text, cap(text) }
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
this week`). `slice` counts UTF-16 units (01-model `jsSlice`). A slice that
splits a pair drops its lead half (C-60) and is not trimmed: the JS's
`trimEnd` stops at that half, so a space before it stays.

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

Where `CheckinFlow` reads a record more narrowly than the JS (unit 2h2;
none is written by this app): an entry's `date`, `startedAt` and `choice`
are read where they are strings (a numeric `date` the JS's `weekSum` would
sum is no date); a dataset row's cells as `DatasetSchema` reads them (a
field or cell whose `key` is no string has none); a `fields`, `presets`,
`milestones` or `vocabulary` that is no list is an empty one, where the JS
throws or reads its `length`; `fieldsKey` writes an object among a row's
values with its keys sorted; `clockSession` takes a read occurrence;
`claimedOn` keeps a record whose `rkey` is JSON null when `except` is left
at its default (the JS's `null === null` skips it; an `OccurrenceRecord`
holds no null rkey).

### 2.3 `checkinFlowMerge.js`

```
LISTS = ['answered', 'skipped', 'entries'], MAX_LIST = 64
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
export const PRIVACY_LINE = 'Anyone can look up when you checked in and what you said no to, but the times stay on this device.'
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
  order fixed; Swift writes the same text through `OrderedJSON`, the keys in
  the JS's order, except a kind this app does not know, whose stored
  schedule has no order to keep and is written in `OrderedJSON`'s).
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
  (Swift only, 00 C-8) its Apple Health link reads → `Logs itself from Apple Health, so a check-in doesn’t ask it`
  (`HealthWords.checkinSetupWhy`, 25 §7; a connection is named first);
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
export const PRIVACY_LINE_REMINDING = 'Anyone can look up when you checked in and what you said no to, but not the times.'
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
- `deviceReminds(snap)`: any `snap.checkins[id].remind === true`.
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
  `occurrencesFor(...).filter(o => o.at)` (date, n, at ms), with one
  exception the JS already has: a device window that ends at `24:00`.
  checkin.js draws the app's moments up to midnight there, while
  reminders.js's `cleanClock` refuses `24:00` and sends the default window,
  so the push lands at other moments (`PushScheduleParityTests` pins both).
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
(00 C-12; 03's `LocalReminderPlanner` and `ReminderCenter`):
`content.title = reminderText(checkin.name).title` (empty body), the request
identifier `checkin.{id}.{date}.{n}` (unique per moment), the
`threadIdentifier` `checkin-{id}` (the web `tag`: one stack per check-in), and
`userInfo` = the web payload with `url` (`/check-in/{id}`). Because a local
notification cannot be vetoed when it fires, the planner leaves out moments
for which `isPausedAt` is true at planning time, and finished occurrences,
over a 7-day horizon, keeping the earliest 60 pending. It re-plans on
launch, foreground, `to.atpota.tracker.refresh`, a check-in save, a pause, a
finish, a time-zone change and a permission change (C-12).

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
  bag = { list: resolved.series, basisCount: !!resolved.basisCount, fmt: resolved.fmt || null }
  'reach' → deriveReach; 'range' → deriveRange; 'limit' → deriveLimit
  else                             → shape({ type: goal.type, indeterminate: true })
```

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
scoped = goal.scope && agg !== 'latest' ? entriesInScope(series, goal, now) : series
raw = agg === 'mean' ? meanScaled(scoped) : targetCurrentScaled(scoped, agg, startScaled)
currentReal = fromStored(raw, outputScale)
targetReal = fromStored(Number(goal.targetValue) || 0, targetScale)
startReal = fromStored(startScaled, targetScale)
direction = goal.direction || 'increase'
met = direction === 'increase' ? currentReal >= targetReal : currentReal <= targetReal
progress = clamp01(targetFraction(currentReal, startReal, targetReal, direction))
label = `${disp(currentReal)} / ${disp(targetReal)} ${unit}`.trim()        // disp = fmt (time: formatDuration) || round
```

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
- `targetFraction(current, start, target, direction)`:
  `denom = increase ? target - start : start - target`;
  `numer = increase ? current - start : start - current`;
  `!denom` (0 or NaN) `→ (current === target ? 1 : 0)`; else `numer / denom`.
  A `decrease` with no start uses start 0, so the denominator is negative:
  71.8 against 70 gives `-71.8 / -70 = 1.0257` → progress 1 while `met` is
  false (fact 5).
- `round(n)` = `n == null || !finite ? '' : Math.round(n * 100) / 100`
  printed by `jsNumberString`.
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
    label: `${round(current)} ${unit} (${round(min)}–${round(max)})`.trim() }     // en dash U+2013
```

With no reading: `'h (7–9)'` (the empty `round` leaves the unit leading).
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
   label = `${disp(current)} / ${disp(target)} ${unit}`.trim()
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

#### 2.6.9 Where the Swift engine is narrower than the JS

None of these is met in a record this app writes; the differential fixtures
leave them out and `GoalEngineTests` pins what Swift answers.

- A number entry's `value` that is not a number counts as none in the sums,
  streaks and windows (`EntryRef.dayValue`, open question 6); the JS reads
  `Number(x)` in `periodData` and joins strings in `targetCurrentScaled`.
  `latestReading` and `daysSinceLastPositive` read `Number(x)`, as the JS
  does, so an open tracker's `current` for a last value of `null` is 0 and
  for a missing one nil.
- An entry's `date` that is not a string is no date.
- A dataset goal's `key`, and a field's or rollup's, are strings: anything
  else binds nothing (indeterminate). The JS compares with `===`, so a goal
  with no `key` binds a definition with none.
- `PERIOD_LABEL[freq]` is a lookup by the frequency's text, so a frequency of
  `['weekly']` prints `week` while the period counts by the day (kept); one
  that names a member of `Object.prototype` (`constructor`) prints `day`,
  where the JS prints that member.
- A `timesPerPeriod` past `Int` (1e30) counts as `Int.max` in `habitStreak`
  and `successCount`; `met` and `progress` use the number itself.
- `status.type`, `unit` and `direction` are `String(x)` of what the record
  holds (the JS hands the value itself on: a `type` of `5` stays a number).
- The JS throws on a `null` among a dataset's `fields` (rollup basis); Swift
  passes it over.

A status keeps the JS's numbers, so some of its figures can be NaN:
`current` for a cap of 0 whose latest entry above zero has a date that is no
day (the label reads `NaN days clean`) and for a sum or a mean in which an
infinity meets its opposite; `min` and `max` for a bound that is no number.
`progress` and `target` never are. `Double`'s `==` calls NaN unequal to
itself, and a synthesized `==` would make such a status unequal to itself
(a SwiftUI `onChange(of:)` then fires on every pass, a `Set` holds it
twice), so `GoalStatus` writes `==` and `hash(into:)` out with NaN equal to
NaN (`FigureEquality`, `Util/Core/JSIdioms.swift`; 0 still equals -0).
`Int(_:)` of a NaN or an infinity traps: a reader that wants an `Int` of a
figure goes through `jsInt(saturating:)` (the web writes
`Number(status?.current) || 0`).

### 2.7 `metrics.js`

- Period keys: `periodStart(d, period)`: `startOfDay`; weekly → Monday;
  monthly → the 1st; yearly → Jan 1; key = `localKey(periodStart)`. Each entry
  date is read as `new Date(`${date}T00:00:00`)` (local midnight). Period
  names here are the cadence frequencies `daily | weekly | monthly | yearly`
  (an unknown period is treated as daily).
- `prevPeriodStart(d, period)`: from the period start, `setDate(-7)`,
  `setMonth(-1)`, `setFullYear(-1)` or `setDate(-1)`.
- `periodData(entries, period)`: per key `{ count, logged }`; entries without a
  date are skipped; any entry sets `logged`; `v = Number(value) || 0`; only
  `v > 0` adds to `count` (a day of 2 counts 2; a 0 logs the period without
  completing it). A date that is no day (`'junk'`, `''`, `'2026-13-01'`) is
  an Invalid Date, whose key is `NaN-NaN-NaN` in every period: such entries
  tally together as one logged period, in Swift too.
- `periodStateOf(d, target)`: none if unlogged; `count >= target` hit;
  `count > 0` partial; else miss.
- `momentOf(now)`: `now == null` → `new Date()`; else `new Date(now)`, falling
  back to the clock when invalid.
- `habitStreak(entries, period = 'daily', target = 1, now)`: start at the
  period of `now`; if it is not met, start at the previous one; count back
  while met (`count >= target`). The current period never breaks the streak.
  The JS never returns in two cases, and Swift does: a `target` below 1
  (every period is then met; every caller passes 1 or more, and Swift counts
  a smaller target as 1), and a daily walk that reaches a day whose yesterday
  the zone skipped (Pacific/Apia had no 30 December 2011, so
  `setDate(getDate() - 1)` from the 31st is the 31st again; Swift ends the
  run with that day, which it counts once at any hour of `now`: a step
  back that lands on the same period key ends the walk, since the first
  step starts from `now` and not from a midnight). `forgivingStreak`'s walk
  ends there the same way.
- `successCount`: periods with `count >= target`. `loggedPeriodCount`:
  number of keys.
- `forgivingStreak(entries, period, target, ratePct = 100)`: reads the real
  clock (`new Date()`); `threshold = clamp(Number(ratePct) || 0, 0, 100) / 100`;
  walk back over **logged** periods while `good / seen >= threshold`; returns
  `{ streak, rate, target: threshold, met: total > 0 && rate >= threshold, hits, total }`.
  Not used by the goal engine (which has its own rate branch); keep for
  parity.
- `periodProgress(entries, period, target, now)`: `{ count, target, met: count >= target }`
  for the period of `now`.
- `lastNPeriods(entries, period, n = 7, target = 1)`: real clock; keys of the
  last `n` periods oldest first, each `{ key, state, count, target, current: i === n - 1 }`.
- `lastNDays(entries, n = 7)`: real clock; `valuesByDate`; `v >= 1` hit, `v ===
  0` miss, else none; `{ date, state, today: i === 0 }` with the loop counting
  `i` from `n - 1` down to 0 (so `today` is the last item).
- `heatmapDays(entries, weeks = 14)` = `lastNDays(entries, weeks * 7)`.
- `todayState(entries, period, target)`: real clock.
- `valuesByDate`: `map[date] = e.value.value` for entries with a date (later
  entries overwrite earlier; an absent value stores `undefined`).
- `recentValues(entries, n = 14)`: `entries.slice(-n).map(e => e.value?.value || 0)`.
- `todayValueScaled(entries)`: real clock; `valuesByDate[today]` (may be
  undefined).
- `goalReached(tracker, entries)`: reach with a target; `cur = mean ?
  meanScaled(entries) : targetCurrentScaled(entries, aggregation, startValue || 0)`
  over **all** entries (no scope); `decrease ? cur <= target : cur >= target`.
  Scaled comparison (both at the tracker scale).
- `allTimeMaxScaled(entries)`: max of `Number(value) || 0`, floor 0.
- `streakMilestone(streak)`: `STREAK_MILESTONES.includes(streak) ? streak : 0`.
- `habitPeriod`, `habitTarget` (`floor(Number(timesPerPeriod))`, `>= 1` else
  1), `habitRate` (finite → clamp 0..100, else 0), `habitMultiPerDay`
  (daily && target > 1), `habitPerDayMax` (daily ? target : 0) read
  `tracker.value.goal.cadence` directly (no goal type check).
- `PERIOD_LABEL = { daily: 'day', weekly: 'week', monthly: 'month', yearly: 'year' }`,
  `PERIOD_THIS = { daily: 'today', weekly: 'this week', monthly: 'this month', yearly: 'this year' }`.

### 2.8 `analytics.js`

#### 2.8.1 Day helpers and projections

- `parseDay(key)` = `new Date(`${key}T00:00:00`)` (local midnight; an
  invalid key gives Invalid Date and every comparison with it is false).
- `dailyItemCounts(entries)`: count per non-empty `value.date`; sorted by
  date; `[{ value: { date, value: n } }]`.
- `dailyDurationTotals(entries)`: per date sum of `Number(value) || 0`, skipping
  entries with no date or `value == null` (absent or null); sorted by date.
  The running total is read through `|| 0` as well (`(byDate.get(d) || 0) + …`),
  so one that has become NaN (Infinity and -Infinity on one day) starts again
  from 0.
- `withinRange(entries, rangeDays, now)`: falsy `rangeDays` → all; else
  `cutoff = startOfDay(now) - (rangeDays - 1) days` (`setDate`), keep
  `String(date) >= cutoffKey` (no upper bound; entries with no date become the
  string `'undefined'`, which sorts after digits and is kept). A `rangeDays`
  so large (about 1e8 and up, or as far below zero) that the cutoff is past
  what a Date holds leaves an Invalid Date, whose key `NaN-NaN-NaN` sorts
  after every day key: every dated entry is dropped. Swift keeps that
  (`metrics.entriesInScope` with a huge `rollingWindowDays` is the same).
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
  `{ key, date, value: empty, empty: true }`.
- `bucketStart(d, period)`: week → Monday, month → 1st, year → Jan 1, else
  start of day. `bucketLabel(d, period)`: year → `String(getFullYear())`;
  month → localized `{ month: 'short', year: '2-digit' }` (en-US `Oct 26`);
  week/day → `{ month: 'short', day: 'numeric' }` (en-US `Oct 12`).
- `reduce(vals, agg)`: empty → 0; mean, max, min, last, count, default sum.
- `buckets(entries, { period = 'week', aggregation = 'sum', rangeDays, scale, fill, empty, now })`:
  group real values by bucket start key; `[{ key, date, value, label }]` sorted
  by key; then `fillBuckets` if `fill`. Entries whose date is no day gather
  in one bar: key `NaN-NaN-NaN`, `date` an Invalid Date (Swift: nil), label
  `Invalid Date` (`NaN` for a year), sorted last. `fillBuckets` then answers
  `[]`, as `fillDays` does when its first or last key is no day.
- `fillBuckets(list, { period, rangeDays, empty, now })`: `end =
  bucketStart(rangeDays > 0 && today > last ? today : last)`; `start =
  bucketStart(first or end)`, moved to `bucketStart(cutoff)` when earlier;
  walk **backwards** from `end` by one period while `d >= start` and fewer
  than 520 bars, then reverse (an over-long window keeps the newest end).
  Missing → `{ key, date, value: empty, label, empty: true }`. By the day,
  a step back from the day after one the zone skipped lands on the same day
  (Pacific/Apia, 31 December 2011), so its bar repeats until there are 520;
  Swift repeats it too.
- `calendarCells(entries, { weeks = 26, scale, now })`: map date → real value
  (last wins); `end = endOfWeek(startOfDay(now))` (Sunday);
  `start = end - (weeks * 7 - 1)` days; one cell per day
  `{ key, date, value (null when unlogged), today, future: key > todayKey, weekday: (getDay() + 6) % 7 }`.
  No cells for `weeks <= 0`, or for so many that `start` is an Invalid Date;
  short of that the count is not capped (a caller that takes `weeks` from a
  record bounds it).
- `maxValue(items)`: max finite `Number(it.value)`, floor 0.
- `distributionByChoice(entries)`: count non-null, non-empty `choice`; `pct =
  count / total`; sorted by count desc, then `label.localeCompare`.
- `durationByCategory(entries, { rangeDays, now })`: within range; label =
  `choice` or null for null/''; sum `Number(value) || 0`, count; `pct =
  total ? seconds / total : 0`; sorted by seconds desc, then
  `String(label).localeCompare` (`'null'` for the uncategorized group).
- `sessionsForDay(entries, dateKey)`: `{ rkey, startedAt: startedAt || createdAt || null, endedAt, seconds, category, note, entry }`;
  `endedAt` falls back to `new Date(Date.parse(startedAt) + seconds * 1000).toISOString()`;
  sorted by `String(startedAt || '')`. Where that end is past what a Date
  holds the JS throws a RangeError; Swift leaves `endedAt` nil.
- Swift reads a `date`, `choice`, `startedAt`, `endedAt`, `createdAt`, `note`
  or `opponent` that is not a string as absent in these functions (the typed
  lenses' rule), where the JS keeps the value and often throws on it later
  (`localeCompare` of a number). `withinRange` alone compares `String(date)`
  as the JS does. The numbers are read as the JS reads them: an entry's or a
  cell's `value` through `Number(x) || 0` (`"5"` is 5, `true` is 1).
- `findSessionConflicts(entriesByTracker)`: per tracker (object key order:
  insertion order of the store's map; Swift dictionaries are unordered, so
  Swift iterates trackers sorted by URI, by UTF-8 byte), group entries that have both `startedAt` and `endedAt` by the exact
  `startedAt` string; groups of 2+ → `{ trackerUri, startedAt, sessions: [{ rkey, endedAt, seconds }] }`
  with sessions sorted by `String(endedAt)`; within one tracker the groups
  come in first-seen order of their `startedAt` (Map insertion order, not
  sorted). (No `trackerKind` check: any entry with both stamps counts.)
- `fieldSeries(entries, key, scale)`: per row with a date and a field value
  `!= null`: `{ value: { date, value: fromStored(Number(v) || 0, scale) } }`;
  sorted by date.
- `rollupSeries(entries, def, fieldScales)`: no `expr` → `[]`; parse with
  `Object.keys(fieldScales)` as the allowed keys; a parse error → `[]`; per
  row with a date: `vals[key] = fromStored(Number(v) || 0, fieldScales[key] || 0)`
  for field values with a key and a non-null value; `evalRollup(ast, vals)`
  (missing fields read 0); sorted by date.

#### 2.8.2 Games in analytics

- `roundFieldReal(bag, key, scale)`: the field value with that key and a
  non-null `value` → `fromStored(Number(v) || 0, scale)`, else null.
- `gameSessionTotal(session, scoring, { side = 'mine', scale = 0 })`:
  `rounds = session.value.rounds || session.rounds || []`; `agg = scoring.aggregation || 'sum'`;
  `count` → `rounds.length` (even without a key); no key → null; values from
  `fields` (mine) or `oppFields` (opp), skipping rounds without one; none →
  null; `last` → last; `mean` → mean; else sum.
- `deriveGameResult(session, scoring, { scale })`: no key → null; either total
  null → null; equal → draw; `higherWins = (scoring.direction || 'high') === 'high'`;
  `(mine > opp) === higherWins ? 'win' : 'loss'`.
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
- `evalRollup(ast, values)`: `num` → value; `var` → `Number(values[name])`
  finite → that, else 0; `neg` → negation; `op` → `+ - * /` with `b === 0 ? 0 : a / b`;
  any non-finite result → 0; unknown node → 0; null ast → 0.
- Precedence check: `-(reps + 2) / 2 - -3 * +.5` parses as
  `((-(reps + 2)) / 2) - ((-3) * 0.5)`.

Swift: a `RollupAST` indirect enum and a `RollupParseError: Error, Equatable`
carrying the exact JS message (the rollup editor shows it). The Swift parser
and evaluator, `vars`, and `RollupAST`'s `==` and `hash(into:)` are loops
with their own stack, not recursive functions, and give the same tree, the
same error and the same number for every expression: an expression comes
from a record, and a thread of an iPhone has 512 KB of stack (00 §6.4
pitfall 43; a recursive evaluator took more than 256 KB for a tree 512
deep, in a debug build). A tree deeper than `Rollup.maxDepth` (512, the
deepest that the lexicon's 512 bytes of `expr` can nest) is refused with
`RollupParseError.tooDeep`, whose message is V8's own for a parser out of
stack, `Maximum call stack size exceeded`: a tree is still freed by
recursion, and a caller may walk one that way.
`'Empty expression'` cannot be reached in the JS and is never thrown. A
character outside the BMP is named whole in `Unexpected character`, where
the JS names the first half of its surrogate pair.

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
- `resolveBinding(goal, fields)`: no basis → null; count → `{ basis: 'count', key: null, scale: 0, unit: 'rows' }`;
  field → `{ basis, key, scale: f?.scale || 0, unit: f?.unit || '' }` (even
  when the field is missing); rollup → `{ basis, key, scale: 0, unit: '' }`;
  other (`value`) → null.
- `bindingOptions(fields, rollups, goalType)`: `reach` adds `{ id: 'count::',
  basis: 'count', key: null, label: 'Row count', scale: 0, unit: 'rows' }`
  first; each field of a BINDABLE type `{ id: `field:${key}`, ..., label: f.label || f.key }`;
  each rollup `{ id: `rollup:${key}`, scale: 0, unit: '' }`.
- `bindingId(b)`: count → `'count::'`; with a basis → `${basis}:${key}`; else `''`.
- `goalContext({ type, substrate, inputMethod, scale = 0, unit = '', rating, binding })`:
  `needsBinding = dataset && type && type !== 'none' && type !== 'streak'`;
  `bounds` = number rating with finite `Number(min)`/`Number(max)`;
  `scale = number ? scale : needsBinding ? binding?.scale || 0 : 0`; `unit`
  likewise; `basis`/`bindKey` only when `needsBinding`.
- `isCountCtx(ctx) = ctx.basis === 'count' || list || game`;
  `isTimeCtx = time`; `numStr(scaled, scale) = scaled == null || '' ? '' : String(fromStored(Number(scaled), scale))`
  (`String` = `jsNumberString`).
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
                : numStr(target, scale) || (bounds && type === 'reach' ? String(bounds.max) : '')
  startValue = numStr(g.startValue, scale)
  min = numStr(g.min, scale) || (bounds && type === 'range' ? String(bounds.min) : ''); max likewise with bounds.max
  deadline = isoToDate(g.deadline)                 // local day or ''
  scope = g.scope || 'current'; period = g.period || 'week'
  sumPeriod = g.aggregation === 'sum' && g.period ? g.period : 'all'
  rollingWindowDays = g.rollingWindowDays ? String(it) : '7'
  ```
  (A time form's `targetValue` is `numStr(seconds, 0)`, unused by the time
  path.)
- `goalFromForm(form, ctx)`:
  ```
  streak → cadence = { frequency: f.frequency || 'daily' }
           times = max(1, floor(Number(f.timesPerPeriod) || 1)); times > 1 → cadence.timesPerPeriod = times
           rate = clamp(floor(Number(f.rate) || 0), 0, 100); rate > 0 → cadence.rate = rate
           → { type: 'streak', cadence }                        // no basis written
  bind = basis ? { basis, ...(bindKey ? { key: bindKey } : {}) } : {}
  reach  → g = { type: 'reach', ...bind }
           count ctx → g.basis = 'count'; g.targetValue = max(0, floor(Number(f.targetValue) || 0))
           else → g.aggregation = f.aggregation || defaultAgg(...); g.direction = f.direction || 'increase'
                  g.targetValue = time ? hmsToSeconds({ hours: f.targetHours, minutes: f.targetMinutes }) : toStored(Number(f.targetValue) || 0, scale)
                  !time && String(f.startValue ?? '').trim() !== '' → g.startValue = toStored(Number(f.startValue) || 0, scale)
                  mean → g.scope = f.scope || 'current'; g.period = f.period || 'week'
                         rolling → g.rollingWindowDays = max(1, floor(Number(f.rollingWindowDays) || 7))
                  sum && f.sumPeriod && f.sumPeriod !== 'all' → g.period = f.sumPeriod; g.scope = 'current'
           deadline = dateToIso(f.deadline); if deadline → g.deadline
  range  → { type: 'range', ...bind, min: toStored(Number(f.min) || 0, scale), max: toStored(Number(f.max) || 0, scale) }
  limit  → { type: 'limit', ...bind, targetValue: time ? hms : toStored(...), direction: 'decrease', cadence: { frequency: f.frequency || 'daily' } }
  other  → { type }
  ```
  **Key order** of the produced object (matters for tests that compare JSON):
  as written above (`type`, then `basis`/`key`, then fields in assignment
  order). Swift builds a `Goal` lens; tests compare with key-order-insensitive
  equality.
  `rollingWindowDays: '0'` → `Number('0') || 7` → 7. A reach in a time ctx
  with `aggregation` unset uses `defaultAgg('time', 'clock')` = `'sum'`.
- `goalFormSignature(ctx)` = `${type}|${basis || ''}|${bindKey || ''}|${scale || 0}`.
- `goalTargetSpan(form, ctx)`: `cur = count ? floor(Number(target) || 0) : toStored(Number(target) || 0, scale)`;
  bounds → `{ min: toStored(bounds.min, scale), max: toStored(bounds.max, scale) }`;
  else `ten = count ? 100 : toStored(10, scale)`;
  `{ min: 0, max: max(cur > 0 ? cur * 2 : ten, count ? 10 : toStored(1, scale)) }`.
- `goalFormPace(form, ctx)`: only reach, agg `sum` (form's, else default),
  `sumPeriod` set and not `all`, not time, not count; `perDay =
  Number(target) / (PER_DAY[sumPeriod] || 1)`; positive finite →
  `` `That is ${formatNum(Math.round(perDay * 10) / 10)}${unit ? ` ${unit}` : ''} a day.` ``
- `goalFormDuration(form)`: `secs = hmsToSeconds(...)`; `> 0` →
  `` `That is ${formatDurationPadded(secs)}.` `` else `''`.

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
          startValue != null ? `from ${fig(startValue)}`, deadline ? `by ${isoToDate(deadline) || deadline.slice(0, 10)}`,
          period ? `per ${period === 'rolling' ? `${rollingWindowDays || 7}d` : period}`, scope 'overall' ? 'overall'].join(' ')
```

`×` is U+00D7. `utils/spec.js#parseSpec` (out of scope) reads this back; the
time figures (`30m`, `2h 15m`, `1h 06m`) must round-trip.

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

#### 2.10.4 `goalClause`, `specLine`

`goalClause(tracker)`: no goal type → null. `time = substrate === 'time'`,
`scale = number ? v.scale || 0 : 0`, `unit = time ? '' : v.unit || ''`,
`freq = cadence.frequency || 'daily'`,
`amount(raw) = time ? formatDurationPadded(fromStored(raw, scale)) : `${fmtShort(r, scale)}${unit ? ` ${unit}` : ''}``.

```
streak → times > 1 ? `goal ${times} times a ${PERIOD_WORD[freq] || 'day'}` : `goal every ${PERIOD_WORD[freq] || 'day'}`
range  → `goal ${amount(min ?? 0)} to ${amount(max ?? 0)}`
limit  → `goal under ${amount(target ?? 0)} ${CADENCE_WORD[freq] || 'a day'}`
reach  → head = `goal ${amount(target ?? 0)}`
         agg = basis === 'count' ? 'sum' : aggregation || 'latest'
         latest → head
         scope 'current' && SCOPE_WORD[period] → `${head} ${SCOPE_WORD[period]}`
         cadence.frequency set → `${head} ${CADENCE_WORD[freq] || 'a day'}`
         else → `${head} ${agg === 'mean' ? 'on average' : 'in all'}`
```

(The local `fmtShort` here is the same rule as `readings.fmtShort`. Swift
applies 00 I-28's default to it: the trailing zeros are stripped from a
`toFixed` figure only, never from a grouped `formatNum` one, so de-DE reads
`goal 20.000` where the JS reads `goal 20`. The JS compares the record's raw
`scale` (`scale > 0`, `Math.min(scale, 3)`) while `fromStored` clamps it, so
a `scale` of `"2"` or `true` prints decimals without scaling; Swift keeps
that. A unit, a frequency, a period, an aggregation and an input method are
looked up or printed by their text, `String(x)`; one that names a member of
`Object.prototype` is in no table in Swift.)

`specLine(tracker, { goal = true, now })`: parts `[KIND_WORD[substrate] ||
'Tracker']`; input method words for non-projects (`INPUT_WORDS[m] ||
lowercased m`); list → vocabulary (truthy) joined `, ` or the first 3 + `and
${n - 3} more`; project → `due ${localized { day: 'numeric', month: 'short' }}`
then `runOut` when non-empty; number rating → `${min} to ${max}` (defaults 1,
5); number with a unit → the unit; then the goal clause; joined with ` · `.
(`null` tracker → `''`.)

#### 2.10.5 `goalWords`, `paceWords`, `readTarget`

Out-of-scope helpers used here (port them in the same pass, they are tiny):

```js
goalScaleOf(v, goal) = goal?.basis === 'field' && goal.key ? (fields.find(key)?.scale || 0)
                     : goal?.basis === 'count' || goal?.basis === 'rollup' ? 0 : v?.scale || 0
goalMeasure(tracker, entries, goal).unit:
   time → ''; list → 'items'; game → 'games'
   dataset: field → f.unit || '' (missing field → ''); rollup → ''; else 'rows'
   other → v.unit || ''
```

`goalWords(tracker, goal = tracker.value.goal)` (an explicit `null` is "no
goal"; `undefined` reads the tracker's own; in Swift two overloads,
`goalWords(t)` and `goalWords(t, goal:)` with nil for the `null`):

```
no goal or no type → 'No goal, just a record'
amount(raw): r = fromStored(raw, goalScaleOf); time → formatDurationPadded(round(r))
             else n = formatNum(Math.round(r * 100) / 100) → unit ? `${n} ${unit}` : n
streak → head = times > 1 ? `Streak · ${times} times ${CADENCE_WORD[freq] || 'a day'}` : `Streak · every ${PERIOD_WORD[freq] || 'day'}`
         rate > 0 → `${head} · ${rate}% forgiving`
range  → `Between ${amount(min ?? 0)} and ${amount(max ?? 0)}`
limit  → `Under ${amount(target ?? 0)} ${CADENCE_WORD[freq] || 'a day'}`
reach  → [`${direction === 'decrease' ? 'Down to' : 'Reach'} ${amount(target ?? 0)}`,
          AGG_WORD[aggregation], PERIOD_EVERY[period], deadline ? `by ${shortDate(isoToDate(deadline)) || deadline.slice(0, 10)}`].join(' · ')
```

`paceWords(tracker, goal)`: reach + `sum` + a period in PER_DAY that is not
`day`, not time; `per = target / PER_DAY[period]`; positive finite →
`` `${formatNum(Math.round(per * 10) / 10)}${unit ? ` ${unit}` : ''} a day` ``.
`readTarget(fmt, unit, value)`: null value → `''`; `unit ? `${fmt(v)} ${unit}` : fmt(v)`.

### 2.11 `readings.js`

#### 2.11.1 Number voices

```js
fmtReal(n, scale = 0) = n == null || !Number.isFinite(Number(n)) ? '' : scale > 0 ? Number(n).toFixed(Math.min(scale, 3)) : formatNum(Number(n))
fmtShort(n, scale = 0) = (s = fmtReal(n, scale)).includes('.') ? s.replace(/\.?0+$/, '') : s
```

Gotchas: `fmtReal` with scale > 0 has **no** thousands separator
(`1234.5` at scale 1 → `"1234.5"`); at scale 0 it groups (`"1,250"`). Scale
above 3 prints 3 decimals. `fmtShort` strips trailing zeros only when the text
contains a `.`; in a locale whose **grouping** separator is `.` (de-DE)
`fmtShort(1000, 0)` = `"1.000"` → `"1"`, a JS bug (open question 2; the
port applies 00 I-28's default and strips a `toFixed` figure only).

#### 2.11.2 Helpers

- `periodBounds(period, date, now)`: `d` = Date or `parseDayKey(date ||
  dayKey(now))`; weekly → the week window's first and last keys; monthly →
  the 1st and `new Date(y, m + 1, 0)`; yearly → `${y}-01-01`/`${y}-12-31`;
  else `[key, key]`.
- `scopeWord(period, date, now)`: same period start as now →
  `PERIOD_THIS[period] || 'today'`; else `that ${PERIOD_LABEL[period] || 'day'}`.
- `ratingWord(tracker, value)` (private here, differs from checkinFlow's):
  `labels[Math.round(value) - min] || ''` (min default 1). A label is there
  by truthiness, so one that is truthy and spells nothing (`[]`) still writes
  `${word} · ` (` · 1`); Swift answers nil for the JS's `''`.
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
| number, reach goal with target | `${withUnit(`${fmtReal(status.current ?? 0)} of ${fmtShort(target)}`, unit)}${auto}` (`deriveGoalStatus(..., { now })`) |
| number, logged today | `${withUnit(fmtReal(today), unit)} today${auto}` |
| number, else | `${withUnit(fmtReal(sum this week), unit)} this week${auto}` |

`input = inputMethodOf(t) || 'value'`; `todayReal` from `valuesByDate` (the
last entry of today); `withUnit(s, unit) = `${s}${unit ? ` ${unit}` : ''}``.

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
| toggle | `${kept} of ${within.length || kept} done ${word}` where `kept` = number of in-period entries whose real value is `> 0` (non-finite values dropped first) |
| reach with a target | `${fmtReal(cur)} of ${fmtShort(target)} ${word}` where `cur` = latest (last value or 0), mean (or 0) or sum, by `goal.aggregation` (no aggregation → sum) |
| else | `${withUnit(fmtReal(cur), unit)} ${word}` |

#### 2.11.5 Other readers

- `entryText(tracker, item)`: milestone → `item.title || 'Step done'`; time →
  `formatDurationPadded(value)`; list → `firstWords(title || note || choice || 'A note', 28)`;
  dataset → the first field value with `text` or `choice` → `firstWords(..., 24)`,
  else `'A row'`; game → `RESULT_WORD[result] || result` or `'A match'`;
  number: toggle `Done`/`Not done`; rating `${word ? `${word} · ` : ''}${fmtReal(real, scale)}`;
  else `withUnit(fmtReal(real, item.scale), item.unit)`.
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
  else the last entry today (none or non-finite → null); counter with a pace →
  `{ fig: `${fmtReal(real)} of ${fmtShort(pace)}`, sub: unit || 'today' }`; else
  `{ fig: fmtReal(real), sub: unit || 'today' }`.
- `figureFor(tracker, entry)`: toggle `Done`/`Not done`; rating
  `word ? `${word} · ${fmtShort(real)}` : fmtShort(real)`; else
  `withUnit(fmtReal(real), unitFor(tracker, real))`.
- `weekNumberFigures(tracker, entries, win, now)`: `days` = window columns up
  to today; values of entries on those days; `total`, `best` (max), `mean`;
  with a goal type: `kept = days.filter(keptOnDate(...)).length`, `short =
  max(0, days - kept)`; `{ kept, short, days, total: withUnit(fmtReal(total)), best: withUnit(fmtReal(best)), mean: withUnit(fmtShort(round1(mean), max(scale, 1))), unit }`
  (`days` here is the count of window columns up to today; `best` and `mean`
  are null with no values in the window; `kept`/`short` null without a goal type).
- `quickInputFor(tracker)`: null for none, archived, non-number, connected;
  `inputMethod || 'value'`, with `timer` read as `value`. Swift: "connected"
  is `Connections.logsItself` with the device's Health entry (00 C-8), so
  `quickInputFor` and `pickerBounds` take a trailing `healthDevice:`; an input
  that is none of the four (`clock`, a word this app does not know, or a
  value that is no string, `["toggle"]`) is `.value`, where the JS hands the
  value on. Every reader compares `inputMethod || 'value'` with `===`, so an
  `inputMethod` that is truthy and no string is no input method (an amount),
  whatever its `String()` spells.
- `pickerBounds(tracker, entries, { ceiling = 0, now })`:
  ```
  input = quickInputFor; none → null
  today = valuesByDate(entries)[dayKey(now)]; logged = today != null; value = today ?? 0
  toggle → { input, value, logged, min: 0, max: 1, step: 1, target: null, scale }
  rating → rmin = finite(Number(r.min)) ? Number : 1; rmax likewise 5
           { min: toStored(rmin), max: toStored(max(rmax, rmin + 1)), step: toStored(1) || 1, target: null }
  else   → cfg = v.entry || {}; one = toStored(1, scale) || 1; pace = paceFor(tracker)
           target = pace != null ? toStored(pace, scale) : null
           min = Number.isFinite(cfg.min) ? cfg.min : 0           // Number.isFinite: a string guardrail is ignored
           max = Number.isFinite(cfg.max) ? cfg.max : max(ceil(max(target || 0, allTimeMaxScaled, value || 0, one * 10) * 1.5), Number(ceiling) || 0)
           if max <= min → max = min + one
           step = counter ? (toStored(Number(cfg.step) > 0 ? Number(cfg.step) : 1, scale) || 1)
                : Number.isFinite(cfg.step) && cfg.step > 0 ? cfg.step : max(1, Math.round((max - min) / 100))
  ```
  A guardrail `max` is never grown by `ceiling` (Weight with `entry.max:
  1200` stays 1200 for a ceiling of 5000).
- `typedStored(text, scale)`: `parseFloat(String(text ?? '').replace(/[^0-9.eE+-]/g, ''))`
  finite → `toStored(n, scale)` else null (`'5.25 km'` at 2 → 525). Swift:
  strip the same characters, then a `parseFloat`-like prefix parse (longest
  valid prefix: `'1.2.3'` → 1.2, `'12e'` → 12, `'1e3'` → 1000, `'-'` → NaN; so `typedStored('1.2.3', 0)` = 1).
  A stored figure past `Int` (`'1e300'`) is nil in Swift, where the JS writes the double.
- `nextCeiling(value, max)`: `value > max ? Math.round(value * 1.25) : 0`.
- `numberWrite(tracker, entries, value, now)`: reach + `sum` →
  `{ value: value - (today || 0), op: 'add' }`; else `{ value, op: 'set' }`.
  Swift: `value` stays the JS's double; the caller hands
  `NumberWrite.storedValue` (`Int64(exactly:)`) to 02's
  `logNumber(_:value: Int64, op:)` and writes nothing when it is nil (a
  fraction, or a figure past `Int64` from a day the PDS let hold 1e308),
  where the JS sends the double and the PDS refuses it.
- `itemReading(item)`: list/dataset → `choice || title || note || 'A row'/'A note'`;
  time → duration (`· choice`); project → `title || 'A step'`; toggle → `value >= 1 ? 'Done' : 'Not done'`;
  else `formatReading(fromStored(value, scale), unit, '')`.

#### 2.11.6 Out-of-scope `kept.js` contract used here

```js
paceFor(tracker):  no goal type → null
   tScale = number ? scale : 0; per = { daily: 1, weekly: 7, monthly: 30, yearly: 365 }[cadence.frequency || 'daily'] || 1
   reach with target → sum ? target / per : target          (REAL)
   limit with target → target; range with max → max; streak → habitTarget(tracker); else null
keptOnDate(tracker, entries, date, now, ctx) → bool | null   (owned by the kept.js spec)
```

Note the `monthly: 30` here versus `PER_DAY.month = 30.4` in goal words.

### 2.12 `dates.js`, `duration.js`, `format.js`, `num.js`

#### 2.12.1 `dates.js`

- `dayKey(d = new Date())`: no validation (an Invalid Date gives
  `'NaN-NaN-NaN'`); Swift takes a valid `Date`.
- `parseDayKey(key)` = local midnight via `new Date(`${key}T00:00:00`)`.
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
  `JSCalendar.make(y, m-1, d)`.
- `isoToDate(iso)`: falsy → `''`; `new Date(iso)` invalid → `''`; else the
  local `dayKey` (an ISO at UTC midnight west of Greenwich reads the day
  before: that is the point, a deadline written as local midnight reads back
  its day).
- `plusDays(n, from = now)`: Date (copied) or `parseDayKey(String(from))`;
  `setDate(+ (Number(n) || 0))`; `dayKey`.
- `hhmm(x)`: null/`''` → `''`; Date or `new Date(x)`; invalid → `''`; else
  `HH:MM` local.
- `shortDate(iso)`: falsy → `''`; a bare day → `parseDayKey`, else `new
  Date(iso)`; invalid → `''`; localized `{ month: 'short', day: 'numeric' }`.
- `weekdayName(d)`: English `DAY_LONG[getDay()]`.
- `groupByDay(entries, now)`: in first-appearance order of `value.date`
  (entries without a date skipped): `{ date, label: dayName(parseDayKey(date)), sub: date === today ? 'today' : '', count, items }`.
- A day key that is no day (measured): `dayName` → `'undefined NaN'` (so a
  block of `groupByDay` is labelled that), `plusDays` → `'NaN-NaN-NaN'`,
  `weekdayName` → `undefined` (Swift `""`). V8 also reads some keys that are
  not `YYYY-MM-DD` once `T00:00:00` follows them (`2026`, `2026-10`,
  `+002026-10-18`, a key with a NUL after it), so `dayName('2026-10')` is
  `'Thu 1'` and `format.js#dayLabel('2026-10')` `'Thu, Oct 1'` there; the port
  reads none of them (01 §3.6: `parseLocal(day:)` takes exactly `YYYY-MM-DD`)
  and answers as for a key that is no day, in `parseDayKey`, `dayName`,
  `weekdayName`, `plusDays`, a block's label and `dayLabel`. (`shortDate`,
  `isoToDate` and `hhmm` read anything else through `JSDate.parse`, narrower
  than V8 in the same way: `shortDate('2026-10')` is `'Oct 1'` in JS, `""`
  in Swift.) `groupByDay` keeps its blocks in
  a plain object, so a `date` of `constructor` or `__proto__` throws; Swift
  makes a block of it. A `date` that is not a string reads as none in Swift
  (the lens), where the JS makes a block of a number.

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

#### 2.12.3 `format.js`

- `relativeTime(iso)`: falsy → `''`; `s = floor((now - t) / 1000)`; `< 45`
  `now`; `< 3600` `${floor(s/60)}m`; `< 86400` `${floor(s/3600)}h`; days `< 7`
  `${d}d`; else localized `{ month: 'short', day: 'numeric' }`. Real clock in JS.
- `timeLabel(iso)`: falsy → `''`; else localized `{ hour: 'numeric', minute: '2-digit' }`.
- `dayLabel(dateStr)`: real clock: today `Today`, yesterday `Yesterday`
  (`setDate(-1)`), else `{ weekday: 'short', month: 'short', day: 'numeric' }`
  of the local midnight.
- `formatNum`, `formatCompact`: 2.0.2.
- `formatReading(value, unit, dash = '—')`: `value == null || value === '' ||
  isNaN(Number(value))` → `dash`; else `formatNum(value)` with ` ${unit}` when
  a unit.
- `pluralize(n, one, many)`: `${n} ${n === 1 ? one : many || `${one}s`}`.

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

`Math.round` is `jsRound` (ties toward +∞: `snapToStep(-2.5, 1, -10, 10)` →
-2; with the default range the clamp then answers 0).
`slice(0, 2)` and `[0]` are UTF-16 code units (an emoji name gives a lone
surrogate in JS; Swift should take `Character`s and accept the divergence for
astral characters, and for a letter written with a combining mark, which is
two units there and one character here).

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

`labelOf(trackerOrRaw)`: raw = the string, or `tracker.value.color`;
null/undefined → null; `v = String(raw).trim()`; empty → null; `id =
v.toLowerCase()`; a label id → it; `grey`/`gray`/`none` → null; else
`hexToHsl(v)` (`#` optional; 3 or 6 hex digits; else null → null); a
saturation `< 0.12`, lightness `< 0.08` or `> 0.94` → null; else the label with
the smallest circular hue distance `min(|h - hue|, 360 - |h - hue|)` (first
wins on a tie, in LABELS order). `String(raw)` is literal: a tracker whose
`color` is not a string answers as its text does (the number `123456` is
`#123456`, slate; `123` is `#123`; `['brick']` is brick; `true`, `{}` and
most numbers spell no label), and an object with a `toString` key of its own
throws (Swift: no label). The Swift overload reads `value["color"]` through
`jsString`, not the typed `color` lens.

`hexToHsl`: `r,g,b /255`; `max, min, d = max - min, l = (max + min) / 2`;
`d === 0` → `{ h: 0, s: 0, l }`; `h = max === r ? ((g - b) / d) % 6 : max ===
g ? (b - r) / d + 2 : (r - g) / d + 4`; `h *= 60`; `h < 0 → += 360`;
`s = d / (1 - |2l - 1| || 1)` (the `|| 1` guards l = 0 or 1). JS `%` keeps
the sign of the dividend: Swift uses `truncatingRemainder(dividingBy:)`.

`labelName(id)`: the label's name, else `'None'`. The UI never turns a label
into a colour (`data-label` → tokens); in SwiftUI the design system maps the
id to its colour roles (`10-design-system.md`).

### 2.14 `leveling.js`, `levelText.js`, `constants/schemes.js`

#### 2.14.1 XP weights (verbatim; SQL parity)

```js
export const XP = {
  entry: 12, autoEntry: 3, activeDay: 4, milestone: 30, tracker: 20, folder: 8,
  challengeCreated: 50, challengeJoined: 30, follow: 6, like: 2, referral: 100,
}
```

#### 2.14.2 Curve and titles

```js
cumulativeXpForLevel(level) { const L = Math.max(1, Math.floor(level)); return 50 * L * (L - 1) }
levelForXp(xp) {
  const x = Math.max(0, Number(xp) || 0)
  let level = Math.floor((1 + Math.sqrt(1 + x / 12.5)) / 2)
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

Level `L` costs `100·(L-1)` more than the last: 100, 200, 300, ... XP
(`Number('x') || 0` = 0 for junk input). `xp` is a Double in JS; Swift uses
`Int` for XP (always an integer sum) and `Double` for `pct`.

#### 2.14.3 Badges (verbatim)

```js
export const BADGES = [
  { id: 'firstSteps', icon: '🌱', name: 'First Steps', desc: 'Log your first entry', test: (s) => s.entries >= 1 },
  { id: 'onFire', icon: '🔥', name: 'On Fire', desc: 'Reach a 7-day streak', test: (s) => s.bestStreak >= 7 },
  { id: 'unstoppable', icon: '⚡', name: 'Unstoppable', desc: 'Reach a 30-day streak', test: (s) => s.bestStreak >= 30 },
  { id: 'centurion', icon: '💯', name: 'Centurion', desc: 'Log 100 entries', test: (s) => s.entries >= 100 },
  { id: 'collector', icon: '🗂️', name: 'Collector', desc: 'Keep 5 trackers', test: (s) => s.trackers >= 5 },
  { id: 'finisher', icon: '🏁', name: 'Finisher', desc: 'Complete a project milestone', test: (s) => s.milestones >= 1 },
  { id: 'dedicated', icon: '📅', name: 'Dedicated', desc: 'Be active on 30 days', test: (s) => s.activeDays >= 30 },
  { id: 'competitor', icon: '🏆', name: 'Competitor', desc: 'Join a challenge', test: (s) => s.challengesJoined >= 1 },
  { id: 'connected', icon: '🤝', name: 'Connected', desc: 'Follow 5 people', test: (s) => s.follows >= 5 },
  { id: 'analyst', icon: '📊', name: 'Analyst', desc: 'Build a dashboard', test: (s) => s.dashboards >= 1 },
  { id: 'recruiter', icon: '🎟️', name: 'Recruiter', desc: 'Refer your first friend', test: (s) => s.referrals >= 1 },
  { id: 'evangelist', icon: '📣', name: 'Evangelist', desc: 'Refer 3 people', test: (s) => s.referrals >= 3 },
  { id: 'ambassador', icon: '🌟', name: 'Ambassador', desc: 'Refer 10 people', test: (s) => s.referrals >= 10 },
]
```

Every test is "`stat >= threshold`": Swift encodes each badge as
`(id, icon, name, desc, stat: LevelStat, atLeast: Int)` so it is `Sendable`
data, and `referrals.js#badgeThreshold` (out of scope) can read `atLeast`
directly (the JS probes the closure; same answers: 1, 3, 10). The icons
`🗂️` and `🎟️` contain U+FE0F; keep the exact scalars.

#### 2.14.4 `deriveStats(state)`

`state = { trackers, entriesByTracker, folders, challenges, participations,
dashboards, follows, likes, referrals, now }` (store state; `referrals` injected by
`useLeveling` from the AppView; `now`, new since 80b1978, the moment
streaks are read at: `useLeveling` passes its minute clock).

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
milestones = Σ over project trackers of milestones with done truthy and no trackerUri
streakSum = Σ over trackers with goal type 'streak': number → habitStreak(entries, habitPeriod, habitTarget, now)
                                                     time   → habitStreak(dailyItemCounts(entries), ..., now)
bestStreak = max of the same per tracker, at now (list/dataset/game streaks are not counted)
→ { entries, autoEntries, activeDays: days.size, streakSum, bestStreak, milestones, trackers: trackers.length,
    folders, challengesCreated: challenges.length, challengesJoined: participations.length, dashboards,
    follows, likes, referrals: max(0, Number(state.referrals) || 0) }
```

`habitStreak` reads the streaks at `now` (at 80b1978 it took no `now` and
read the real clock, so the streak badges depended on when it ran); Swift's
`deriveStats(_:now:)` already takes it, from the store's clock (13's
`LevelingModel` passes its minute, as `useLeveling` does). XP never depends
on the clock (streaks feed badges only). The `days` set uses the raw
`v.date` value (no validation): any truthy value is a day, a string by its
code units, a number by its value, and a list or an object once for each
entry that holds one (Swift keeps this: XP parity). `backfill`, `auto`, a
step's `done` and `trackerUri` are read by truthiness. Where the JS throws
(a project whose `milestones` is truthy and no list, a `null` among them)
Swift passes the item over. `seenManual`/`seenAuto` are per tracker.
The SQL view (`sql/017`, re-created in `018`, `019`, `022`, `023`)
implements the same de-duplication; the AppView XP is authoritative when
online (`02-store.md`), this is the offline fallback.

#### 2.14.5 `computeXp`, `levelingFromXp`, `deriveLeveling`

```
sources (fixed order, count > 0 only):
  entry 'Logs', autoEntry 'Auto-tracked', activeDay 'Active days', milestone 'Milestones', tracker 'Trackers',
  folder 'Folders', challengeCreated 'Challenges started', challengeJoined 'Challenges joined', follow 'Following',
  like 'Likes given', referral 'Referrals'
  each { key, label, count, xp: count * XP[key] }
total = Σ xp
levelingFromXp(xp) = { xp: progress.xp, level, progress, title }
deriveLeveling(state) = { stats, xp, sources, level, progress, title, earnedIds, earnedBadges }
```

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
targetPace({ startValue = 0, targetValue, startDate, targetDate, direction = 'increase', current = 0, today = now }):
   startDate == null || targetDate == null → { hasPace: false, onPace: null, expectedToday: null, requiredRate: null,
                                               projectedFinishValue: null, deltaFromExpected: null }
   totalDays = max(1, daysBetween(startDate, targetDate))
   elapsed = clamp(daysBetween(startDate, today), 0, totalDays)
   requiredRate = (targetValue - startValue) / totalDays
   expectedToday = startValue + requiredRate * elapsed
   observedRate = elapsed > 0 ? (current - startValue) / elapsed : 0
   projectedFinishValue = current + observedRate * (totalDays - elapsed)
   onPace = increase ? current >= expectedToday : current <= expectedToday
   → { hasPace: true, onPace, expectedToday, requiredRate, projectedFinishValue, deltaFromExpected: current - expectedToday }
targetPaceForTracker(tracker, { current = 0, today }):
   goal = v.goal || {}; targetDate = goal.deadline ?? v.targetDate ?? null
   goal.type !== 'reach' || targetValue == null || v.startDate == null || targetDate == null → no pace
   else targetPace({ startValue: fromStored(Number(startValue) || 0, scale), targetValue: fromStored(target, scale),
                     startDate: v.startDate, targetDate, direction: goal.direction || 'increase', current, today })
projectPace({ startDate, targetDate, actualPct = 0, today }):
   missing → { hasPace: false, onPace: null, expectedPct: null }
   expectedPct = elapsed / totalDays → { hasPace: true, onPace: actualPct >= expectedPct, expectedPct }
```

`startOfDay(d)` = `new Date(d)` then `setHours(0,0,0,0)`: an ISO string is
parsed by `JSDate.parse` semantics first. Text that is no date is an Invalid
Date, not a missing one: `hasPace` is true, every figure is NaN and `onPace`
is false (Node: `projectPace({ startDate: 'x', targetDate: '2026-10-11', … })`
→ `{ hasPace: true, onPace: false, expectedPct: NaN }`), which
`projectSteps.paceLine` then reads as behind the pace. Swift keeps that
through the overloads that take the record's strings. In
`targetPaceForTracker` Swift reads a `startDate`, `deadline` or `targetDate`
that is not a string as missing (the JS makes a Date of a number).
`TargetPace` and `ProjectPaceResult` write `==` and `hash(into:)` out with
NaN equal to NaN, as `GoalStatus` does (2.6.9), so a pace of NaN is equal to
itself; an `Int` of one of its figures is read through `jsInt(saturating:)`.

### 2.16 `clock.js`, `timeTracking.js`, `timeEntry.js`

#### 2.16.1 `clock.js`

- Device memory: key `'tracker-last-clock'`, JSON `{ [did]: trackerUri }`;
  unreadable or non-object → `{}` (a list is an object to JS: it reads, and
  a write spreads it, as its index keys; `JSON.parse` refuses a byte order
  mark); `readLastClock(did)` returns a string
  value or null; `writeLastClock(did, uri)` merges and writes, swallowing
  errors. Swift: `02-store.md`'s `KeyValueStore` (UserDefaults on device, an
  in-memory store on Linux tests), same key and JSON shape.
- `elapsedSeconds(startedAt, nowMs)`: `Date.parse(startedAt || '')` not
  finite → 0; else `max(0, floor((now - t) / 1000))`. Swift takes `cal:`,
  which `JSDate.parse` reads a start with no offset in.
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
  Swift reads `categories` as its strings (one that is no list is `[]`) and
  `name` as the text of any truthy value (`jsTruthyText`).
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
  `moveCategory(list, i, dir)` swaps `i` and `i + dir` when both in range.
  `canAddCategory(list)` = `length < 64`.

#### 2.16.3 `timeEntry.js`

```
DAY_MIN = 1440; MIN_STEP = 5
fmtMin(v)          = m = ((Math.round(Number(v)) % 1440) + 1440) % 1440 → `${pad2(floor(m/60))}:${pad2(m % 60)}`
parseMin(raw)      = trimmed; /^(\d{1,2})\s*[:.h]?\s*(\d{2})?$/i; h = Number(g1); mi = g2 == null ? 0 : Number(g2)
                     mi > 59 → null; min(1440, h * 60 + mi)                // '730' → 450, '7h30' → 450, '99:00' → 1440, '24' → 1440
dayBefore(key)     = parseDayKey(key) setDate(-1) → dayKey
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
midnight (`fmtMin` wraps it on display). Two narrowings, where the JS holds
a number no `Int` can: a stored start that is no date seeds as `now` (the
JS seeds NaN minutes, `NaN:NaN`), and a stored length past an `Int` of
minutes holds `endMin` to `Int`'s range (`jsInt(saturating:)`). A third:
`sessionTimes` and `dayBefore` read a day key only as exactly `YYYY-MM-DD`
(`JSCalendar.parseLocal`), where V8 also reads the shorter ES forms (`2026-09`
is 1 September, `2026` is 1 January, `+002026-09-19` the 19th): here those
are nil and `NaN-NaN-NaN`. The app writes only `YYYY-MM-DD`; such a key can
come only from another client's `value.date` through `seedFor`. Since
`2026-9-19` is null in the JS too while `canSaveSession` is true, a nil
`sessionTimes` is a form that cannot save unless its times are locked
(11 §8.2). A typed session past midnight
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
```

- `slug(s)`: trim, lowercase, `/[^a-z0-9]+/g → '_'`, strip leading/trailing
  `_`, first 64 characters. (`toLowerCase` is Unicode-aware; non-ASCII letters
  become `_` because they are not `[a-z0-9]`. `'  Rep Max (kg) '` → `rep_max_kg`.)
- `newField(id = generateRkey())` → `{ id, key: '', label: '', type: 'number', unit: '', scale: 0, rating: { min: 1, max: 5, labels: [] }, vocabulary: [], required: false }`
  (key order is asserted: `id, key, label, type, unit, scale, rating, vocabulary, required`).
- `detailOf(f)`: number/duration → trimmed unit (if any) + `step ${String(1 / 10 ** clamp(scale, 0, 6))}`
  (`String(0.1)` = `'0.1'`, `String(1e-6)` = `'0.000001'`, `String(1e-7)` would
  be `'1e-7'` but the clamp stops at 6); rating → `${min ?? 1} to ${max ?? 5}`;
  choice → `N choice(s)` or `no choices yet`; else the type note; then
  `required`/`optional`; joined `' · '` dropping empties.
- `serializeFields(rows)`:
  ```
  for f of rows: label = trimmed; empty → skip
     key = trimmed f.key || slug(label); empty → `f${out.length + 1}`
     uniq: key, key_2, key_3, ... against keys already emitted
     field = { key, label, type: f.type || 'number' }
     f.required → field.required = true
     number|duration → trimmed unit (if any) → field.unit; field.scale = clamp(floor(Number(f.scale) || 0), 0, 6)
     rating → min = floor(Number(f.rating.min)) finite else 1; max likewise 5; labels trimmed; any non-empty → field.labels (all, empties kept)
     choice → vocabulary trimmed, empties dropped; non-empty → field.vocabulary
  ```
  Key order of each field: `key, label, type, required?, unit?, scale?, min?, max?, labels?, vocabulary?`.
- `numericFieldKeys(rows)` = serialized NUMERIC keys.
- `fieldsToRows(fields, makeId)`: `{ id: makeId(), key, label, type: type || 'number', unit, scale, rating: { min: f.min ?? 1, max: f.max ?? 5, labels: f.labels || [] }, vocabulary, required: !!required }`.
- `rollupsToRows(rollups, makeId)`: `{ id, key, label, expr }` + `unit` when
  truthy + `scale` when `!= null`.
- `isValidExpr(expr, keys)`: non-blank and parses.
- `serializeRollups(rows, keys)`: map `{ key: trimmed key || slug(label), label: trimmed, expr: trimmed, unit: trimmed, scale }`;
  keep those with key, expr and a valid expression; emit `{ key, expr, label?, unit? (first 32 UTF-16 units), scale? (clamp(floor, 0, 6) when finite) }`;
  empty → `undefined` (Swift `nil`, meaning "write no `rollups` key").
- `ratingOptions(f)`: `min..max` (defaults 1, 5), at most 20,
  `{ id: String(n), label: labels[n - min] || String(n) }`.
- `blankDraft(fields)`: toggle → `false`, else `''`.
- `rowToDraft(fields, entry)`: toggle `!!fv.value`; text `fv.text || ''`;
  choice `fv.choice || ''`; else `fv.value == null ? '' : String(fromStored(Number(fv.value) || 0, f.scale || 0))`.
- `draftToFields(fields, draft)`: toggle → always `{ key, value: val ? 1 : 0 }`;
  text → `{ key, text: trimmed }` when non-blank; choice → `{ key, choice }`
  when truthy; else `String(val ?? '').trim() !== '' && !isNaN(Number(val))` →
  `{ key, value: toStored(Number(val), f.scale || 0) }`. **Never a top-level
  `value`** (R15).
- `missingRequired(fields, draft)`: required, not toggle, key not written →
  `{ key, label: label || key }`.
- `fieldDisplay(field, fv)`: none → `''`; toggle `Yes`/`No`; text/choice the
  string or `''`; `fv.value == null` → `''`; else
  `${formatNum(round2(real))}${unit ? ` ${unit}` : ''}`. `fieldFigure` = same
  without the unit. `round2(n) = Math.round(n * 100) / 100`.
- `fieldHead(f)` = `${label || key}${unit ? ` (${unit})` : ''}`;
  `fieldKeyLine(f)` = that + `' *'` when required.
- `rollupAstsFor(rollups, keys)`: `[{ def, ast | null }]`.
- `astVars(ast)`: variable names in first-appearance order (left before right).
- `rowRollup(entry, ast, fieldScales)`: null ast → null; `vals` as in
  `rollupSeries`; any variable missing → null; `evalRollup` finite → value
  else null.
- `rowLine(fields, entry, { skipKey })`: every field but `skipKey` →
  `fieldDisplay`, non-empty, joined `' · '`.
- `namingField(fields)` = the first `text` field or null.
- `bestPerField(fields, entries)`: MEASURE fields; if any has a unit, only
  those; per field the max real value → `${label || key} ${formatNum(round2(best))}${unit}`.
- `bestByName(fields, entries, { limit = 3 })`: namer and the first MEASURE
  field with a unit (else `[]`); per row name (trimmed `text`) and value; keep
  the max per name (strictly greater replaces; the first max keeps its date);
  sort by value desc (stable), first `limit`:
  `${name} ${formatNum(round2(v))} ${unit} (${shortDate(date)})` (date part
  only when the row has a date).
- `newestFirst(entries)`: sort by `date` desc (`String(...).localeCompare`),
  then `createdAt` desc.
- `fieldScalesOf(fields)` = `{ key: scale || 0 }`.
- `headlineMeasure(fields, rollups)`: the first rollup that parses (allowed
  keys = all field keys) → `{ kind: 'rollup', key, label: label || key, unit: unit || '', ast }`;
  else the first MEASURE field → `{ kind: 'field', key, label, unit, scale }`; else null.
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

What the bullets above leave out, measured with Node (unit 2c):

- `serializeFields` writes `type: f.type || 'number'` and then adds a
  number's `unit` and `scale` by the row's own `f.type`, so a row with no
  type is written `{ key, label, type: 'number' }` with no `scale`, and
  `serializeFields(fieldsToRows(x))` gives that field a `scale: 0` it did
  not have.
- `detailOf` does not cut the scale to a whole number: a scale of `1.5`
  reads `step 0.03162277660168379`. (`serializeFields` floors it.)
- `Number(null)` is 0: a draft row's `rating.min` of `null` is written
  `min: 0`, where a missing one is 1, and `ratingOptions({ min: null })`
  starts at 0. A fractional bound steps by one from it (`1.5`, `2.5`).
- A row's cells are filed by key before they are read (`rowToDraft`,
  `rowLine`), so of two cells with one key the later is the one read;
  `measureValue`, `bestPerField` and `bestByName` walk the cells.
- `rollupAstsFor` and `headlineMeasure` parse `String(expr || '')`: a
  rollup with no `expr` does not parse.

Where `DatasetSchema` is narrower than the JS, on purpose (none is met in a
record this app writes):

- A `key` is a string. A field, a rollup or a cell whose `key` is missing or
  not a string has none: such a field reads no cell and such a cell is read
  by no field. (The JS files a keyless cell under the property `undefined`
  in some places and compares keys with `===` in others.)
- A field key that names a member of `Object.prototype` (`constructor`) is
  a key like any other. In the JS a row's cells sit in a plain object, so
  `rowRollup` finds such a field "present" in every row and works the
  rollup out with 0 for it; Swift answers nil for a row that lacks it.
- An entry's `date` and `createdAt` are strings, a day key is exactly
  `YYYY-MM-DD` (the date after a best is `Dates.shortDate`'s, which reads
  no other text as a day, where V8's older parser reads `2026/10/18` and
  `2026-1-5`), and a row's name in `bestByName` is a string (the JS throws
  on any other truthy `text`). What is printed (`label`, `unit`, a cell's
  `text` or `choice`) is the text JS prints for a truthy value.
- `draftToFields` writes no cell for a typed figure that is not finite or
  is past an `Int` once scaled (`Infinity`, `1e400`: the JS writes it, and
  JSON spells it `null`), and none for a flag in a choice field (the JS
  writes `choice: true`). `RowDraftValue` is text or a flag, so a draft
  holds nothing else.
- `rollupsToRows` reads a stored `scale` as `serializeRollups` would have
  written it (`floor(Number(scale))`, nil when that is not finite), since
  `RollupDraftRow.scale` is an `Int?` and the JS row keeps the raw value.
  `serializeRollups(rollupsToRows(x))` is the JS's for every `x`.
- `detailOf`'s step for a scale with a fraction is the platform's `pow`,
  which can differ from V8's in the last digit (`0.0012589254117941675`
  against `…73` for 2.9 on Linux). The editor only holds whole scales.
- `serializeRollups` cuts a unit at 32 UTF-16 units and never inside a
  surrogate pair (the JS keeps the lone half).
- `weeklyVolume`'s figures can be NaN (an infinity among a row's values
  meeting its opposite), as in the JS; `WeeklyVolume` and its `Row` write
  `==` and `hash(into:)` out so that such a week is equal to itself.

### 2.18 `project.js`, `projectSteps.js`, `completions.js`

#### 2.18.1 `project.js`

- `resolveMilestones(project, trackers, entriesByTracker, now?)`: per stored
  milestone (array order):
  - no `trackerUri` (falsy) → `{ ...m, done: !!m.done, linked: false, goalStatus: null, broken: false, indeterminate: false }`;
  - linked, tracker missing → `{ ...m, done: false, linked: true, goalStatus: null, broken: true, indeterminate: false }`;
  - linked, found → `goalStatus = deriveGoalStatus(linked, entriesByTracker[uri], now ? { now } : undefined)`;
    `indeterminate = !!goalStatus.indeterminate`; `done = met === true`;
    `broken = !indeterminate && met == null` (a goalless tracker) →
    `{ ...m, done, linked: true, goalStatus, broken, indeterminate }`.
  Entries for a linked tracker that are absent from the map are `undefined`
  → the engine reads "not loaded" → `indeterminate` for a goal-carrying
  tracker. Swift: `entriesByTracker[uri]` optional, passed through as `nil`.
- The steps are `project.value.milestones` as a list: an object is a step;
  any other item that is not `null` is a step with no keys (`{ ...5 }` is
  `{}`: manual, not done, no date); a `null` item, and a `milestones` that is
  truthy and no list, make the JS throw, where Swift passes the `null` over
  and reads such a `milestones` as no steps. A `trackerUri` that is truthy
  but no string is a linked step that finds no tracker: broken.
- `stepsInOrder(milestones)`: rank = `Number(m.order)` when finite and
  `order` is not `null`/`''`, else the array index; sort by rank then index
  (so an unordered step at index 0 ties a step with `order: 0` and the array
  decides). Returns the same objects.
- `missingLinkCtx(project, ctx, where = 'project')`: true when any milestone
  has a `trackerUri` and `ctx.trackers` is not an array; warns once per
  `where`: `${where}: a project with linked steps needs { trackers, entriesByTracker }; its linked steps read as not done`.
- `projectSteps(project, ctx, where)`: warn check, then `resolveMilestones(project, ctx?.trackers || [], ctx?.entriesByTracker || {})`
  → `{ done: count done, total }` (without ctx a linked step is broken →
  not done).
- `projectProgress(project, trackers, entriesByTracker)`: no steps →
  `{ percent: 0, indeterminate: false, done: 0, total: 0 }`; weight `w =
  Number(weight) > 0 ? Number(weight) : 1`; every step adds `w` to `den`; an
  indeterminate step adds nothing to `num` and makes the whole reading
  indeterminate; a done step adds `w`; `{ percent: den ? num / den : 0, indeterminate, done: num, total: den }`
  (`done`/`total` are weight sums).
- `linkedNote(m, trackers)`: not linked → `''`; tracker gone → `Linked, but that tracker is gone`;
  indeterminate → `Linked, still loading`; broken → `Linked, but that tracker has no goal`;
  else `Linked to ${name || 'a tracker'}${label ? `, ${label}` : ''}` (goal label).
- `projectSpan(project, now)`: `dates = milestones.map(doneAt || dueDate).filter(Boolean).sort()`
  (string sort); `start = startDate || dates[0] || now.toISOString()`;
  `end = targetDate || dates.last || new Date(now + 30 * 864e5).toISOString()`;
  `{ start: new Date(start), end: new Date(end) }`.

#### 2.18.2 `projectSteps.js`

- `clampStepTitle(s)` = `clampText(String(s ?? '').trim(), 200, 400).trim()`
  where `clampText(s, maxGraphemes, maxBytes)` keeps whole grapheme clusters
  while both limits hold (`Intl.Segmenter`; in Swift the clusters of
  `JSText.graphemes`, 00 §3.10). 200 CJK characters (3 bytes each) cut to 133.
- `canLinkFrom(dest, uri)`: `target = spaceOfUri(uri)`; `!target || target === (dest || null)`
  (a public project names only public trackers; a space project names public
  ones or its own space's).
- `linkCandidates(trackers, { projectUri, space })`: not itself, not a
  project, not archived, `hasActiveGoal`, `canLinkFrom(space, uri)` →
  `{ uri, name: name || 'Untitled', goal: goalRowWords(t) || '', color, tracker }`,
  sorted by `name.localeCompare` (jsLocaleCompare).
- `goalWords(label)` (private): trim; `/^(\S+) \/ (\S+)/` → `'$1 of $2'`;
  `/\b(\d+) (day|week|month) streak\b/` → `'$1-$2 streak'` (`'14.1 / 20 km'` →
  `'14.1 of 20 km'`, `'13 day streak'` → `'13-day streak'`).
- `linkedLine(m, trackers)`: not linked, tracker gone, indeterminate or broken
  → `linkedNote`; else `line = [`Linked to ${name}`, goalWords(label)].filter(Boolean).join(' · ')`;
  done → `Done · ${line with its first character lowercased}`.
- `stepNote(m, trackers)`: linked → `linkedLine`; done with `doneAt` →
  `Done ${shortDate(isoToDate(doneAt))}`; `dueDate` → `Due ${shortDate(isoToDate(dueDate))}`; else `''`.
- `stepsModel(project, ctx)`: `stepsInOrder(resolveMilestones(project, ctx.trackers || [], ctx.entriesByTracker || {}, ctx.now))`
  each `{ ...m, note: stepNote, state: linked ? (broken ? 'broken' : done ? 'done' : 'linked') : done ? 'done' : 'todo' }`;
  `{ rows, done, total }`.
- `stepsMeta(model)` = `total ? `${done} of ${total}` : ''`.
- `finishByWords(project, now)`: no `targetDate` → `{ value: 'Not set', set: false }`;
  else `{ value: [shortDate(isoToDate(td)), runOut(td, now)].filter(Boolean).join(' · '), set: true }`.
- `paceLine(project, ctx, now)`: needs `startDate` and `targetDate`;
  `projectProgress`; no total, indeterminate or complete → `''`;
  `projectPace(...)` no pace → `''`; `when = shortDate(isoToDate(targetDate))`;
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
  - `moveStep(steps, id, dir)`: swap with the neighbour when in range.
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
completionSnapshot(trackers, entriesByTracker):
   for t of trackers, not archived:
      project → p = projectProgress(t, trackers, entriesByTracker); complete = !p.indeterminate && p.percent >= 1 && p.total > 0
      goal type set → complete = deriveGoalStatus(t, entriesByTracker[t.uri] || []).met === true     // real clock in JS
      met.set(uri, complete)
      number toggle → streaks.set(uri, streakMilestone(habitStreak(entries || [], 'daily', 1)))     // real clock in JS
   → { met: Map, streaks: Map }
completionEvents(prev, next, trackers):
   !prev → []
   for [uri, complete] of next.met (insertion order):
      prev.met.has(uri) && complete && !prev.met.get(uri) → { kind: substrate project ? 'project' : 'goal', uri }
      next.streaks.has(uri): ms = next.streaks.get(uri); prev.streaks.has(uri) && ms && ms > (prev.streaks.get(uri) || 0)
         → { kind: 'streak', uri, milestone: ms }
completionTitle(e): project 'Project complete'; streak `${milestone}-day streak`; else 'Goal reached'
```

Swift: ordered `[(uri, Bool)]` arrays (or an `OrderedDictionary`-free pair of
`[String]` order + `[String: Bool]`) so the event order is the tracker order;
`now` passed in for both derivations.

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

A round's place is `index ?? 0` read as a number (`"2"` is 2, `true` 1), and
a mark count can be any number a record holds, so points are the JS's double
(`"Infinity"` marks score infinity; a count past 2^53 times a face value
passes `Int`). Where `Cricket` is narrower, met in no record the app writes: a
cell's `key` is a string (`key in marks` reads `["n20"]` as `n20`, and finds
`constructor` on `Object.prototype`, which changes no figure); a round whose
`index` reads as NaN sorts as 0 (V8's sort takes the comparator's NaN as a tie
with whatever it meets); `rounds`, `fields` and `oppFields` that are not lists
are empty.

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
  `gameSessionTotal(mine)` of finished matches (only with a scoring key);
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
  else `mine` (scoring key) and `opp` (versus only); `mine == null` →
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
- How a tracker is read: `format`, `entryMode`, `aggregation`, `direction` and
  a result are compared as the strings they are; a column is found with
  `x.key === scoring?.key`, so with no scoring (or one that is no object) a
  column with no key is the scored one. `scoreScale` hands the column's
  `scale || 0` on as it is (`'2'`, 2.5, 9), and every reader clamps it, so
  Swift answers `Scale.clamp` of it. `scoreWord` and `totalUnit` hand a unit
  that is no string on as it is; Swift answers its text. `RESULT_WORD` is
  looked up by `String(r)` (`['win']` reads `Won`); `constructor` and the
  other members of `Object.prototype` read as themselves in Swift.

#### 2.19.3 `gameScorecard.js`

- `RESULTS = [{ value: 'win', label: 'Won' }, { value: 'loss', label: 'Lost' }, { value: 'draw', label: 'Drew' }]`.
- `resultModes(format = 'versus')`: solo → `[{ manual, 'I pick it' }, { none, 'No result' }]`;
  else `[{ derived, 'The scores' }, { manual, 'I pick it' }, { none, 'No result' }]`.
- `isVersus(t)` = `format !== 'solo'`; `isCricket(t)` = `entryMode === 'cricket'`;
  `roundFieldsOf(t)` = round fields that are objects with a key.
- `blankRound(fields)` → `{ mine: { key: toggle ? false : '' }, opp: same }`.
- `parseNumber(raw)`: a number → itself if finite else null; else
  `String(raw ?? '').trim().replace(',', '.')` (the **first** comma only);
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
- Also kept: a column's `type` is compared as the string it is, so a column
  with none, or one the app does not know, is a number at scale 0 that
  `roundErrors` does not check; a typed flag in a text column is the text
  `false`; a stored figure past `Int` is the double the JS stores;
  `recentOpponents` asks for more only after it has looked at a match, so a
  `limit` of 0 or less still gives the first match's opponent; a cell
  `sideWords` finds that prints as nothing (`[]`) is still a part.
- Narrower in Swift, met in no record the app writes: a round column's key is
  a non-empty string (`roundFieldsOf` keeps any truthy key); `RoundRow.index`
  is the round's place where the record's `index` is not a whole number (the
  JS hands `"2"` or 0.5 on); `restoreRoundOps` compares rounds' JSON texts
  byte for byte, as the JS does, but with each object's keys in one order,
  so cells with the same keys in another order are written again,
  unchanged, by the JS only.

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

`toDraftRoundFields` keeps a column's `id` and its `rating` object when it has
one (an editor row passed through again), and reads the rest as
`dataset.js#fieldsToRows` does. Swift reads an `id` that is a non-empty
string, the words (`key`, `label`, `type`, `unit`, a word of `labels` or
`vocabulary`) that are strings, and a bound missing from a `rating` object as
its default (1, 5), which `serializeFields` and `detailOf` both take
`undefined` for.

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

Where `Journal` is narrower than the JS (unit 2c; none is met in a record
this app writes): an entry's `date` is a string, so an entry whose `date`
is anything else has no day and is left out of the journal (the JS keeps a
truthy one as a day of its own, headed `Invalid Date` unless its text is a
day); a day key is exactly
`YYYY-MM-DD` (a string that is no day is still a day of the journal, headed
`Invalid Date`, as in the JS); and `createdAt` is a string where the time of
day is read from it. `title`, `note`, `choice` and a photo's `alt` are the
text JS prints for a truthy value, and `photosOf` keeps every object whose
`image` is truthy, of whatever kind, as the JS does.

---

## 3. Swift mapping

### 3.1 Files

All under `ios/Packages/TrackerKit/Sources/TrackerKit/`. No Apple-only
framework anywhere; `Foundation` only (`DateFormatter`, `Locale`, `TimeZone`,
`Calendar(identifier: .gregorian)` are in swift-corelibs-foundation /
swift-foundation on Linux).

| Path | Ports | Main types |
|---|---|---|
| `Util/Core/JSCalendar.swift` | 2.0.1 | `JSCalendar`, `JSDateParts` |
| `Util/Core/JSFormat.swift` | `format.js`, 2.0.2 | `JSFormat` (`formatNum`, `formatCompact`, `formatReading`, `pluralize`, `relativeTime`, `timeLabel`, `dayLabel`) |
| `Util/Core/DateWords.swift` | 2.0.3 | `DateWords` (template formatters, cached per locale+zone behind a `Mutex`) |
| `Util/Core/DayValue.swift` | metrics input | `DayValue`, `EntryRef.dayValue` |
| `Util/Dates.swift` | `dates.js` | `Dates`, `WeekWindow`, `WeekColumn`, `DayBlock` |
| `Util/Duration.swift` | `duration.js` | `DurationText` |
| `Util/NumMath.swift` | `num.js` | `NumMath` |
| `Util/Labels.swift` | `labels.js` | `LabelID`, `TrackerLabels` |
| `Util/Metrics.swift` | `metrics.js` | `Metrics`, `PeriodTally`, `PeriodState`, `PeriodProgress`, `ForgivingStreak` |
| `Util/Analytics/Analytics.swift` | `analytics.js` (series, buckets, calendar, distributions, time) | `Analytics`, `SeriesPoint`, `Bucket`, `CalendarCell`, `ChoiceShare`, `CategoryTime`, `DaySession`, `SessionConflict` |
| `Util/Analytics/Rollup.swift` | the rollup engine | `RollupAST`, `RollupParseError`, `Rollup` (`parse`, `eval`, `vars`) |
| `Util/Analytics/GameAnalytics.swift` | game helpers of `analytics.js` | `GameAnalytics`, `MatchSide`, `HeadToHeadRow`, `ResultShare` |
| `Util/Goals/GoalEngine.swift` | `goals.js` | `GoalStatus`, `GoalEngine` |
| `Util/Goals/GoalForm.swift` | `goalForm.js` | `GoalFormModel`, `GoalFormDraft`, `GoalContext`, `GoalBinding`, `GoalBindingOption`, `GoalKindWords` |
| `Util/Goals/GoalText.swift` | `goalText.js` (+ `goalScaleOf`, `goalMeasure.unit`) | `GoalText` |
| `Util/Readings.swift` | `readings.js` | `Readings`, `ProjectContext`, `SoloFigure`, `RunningTotal`, `WeekNumberFigures`, `PickerBounds`, `NumberWrite`, `NotYetTodayRow`, `QuickInput` |
| `Util/Leveling/Leveling.swift` | `leveling.js` | `XPWeights`, `LevelCurve`, `LevelProgress`, `LevelTitle`, `Badge`, `LevelStat`, `LevelStats`, `XPSource`, `LevelingInput`, `Leveling`, `LevelingSummary` |
| `Util/Leveling/LevelText.swift` | `levelText.js` | `LevelWords` |
| `Model/Schemes.swift` | `constants/schemes.js` | `ColorSchemeDef`, `ColorSchemes` (ids = 01-model `PaletteScheme`) |
| `Util/Pace.swift` | `pace.js` | `Pace`, `TargetPace`, `ProjectPaceResult` |
| `Util/Time/ClockMemory.swift` | `clock.js` | `ClockMemory` (over 02-store `KeyValueStore`), `Clocks` |
| `Util/Time/TimeTracking.swift` | `timeTracking.js` | `TimeTracking`, `CategoryWeek`, `TimeSessionRow`, `ClockModel`, `CategoryChoice`, `ConflictOption`, `ConflictChoice`, `RemovedCategory` |
| `Util/Time/TimeEntry.swift` | `timeEntry.js` | `TimeEntryForm`, `TimeEntrySeed`, `TypedSessionTimes` |
| `Util/Dataset.swift` | `dataset.js` | `DatasetSchema`, `FieldDraftRow`, `FieldDraftRating`, `RollupDraftRow`, `FieldTypeInfo`, `FieldRatingOption`, `ParsedRollup`, `RowDraft`, `RowDraftValue`, `MissingField`, `HeadlineMeasure`, `WeeklyVolume`, `DatasetSession`, `TableLayout` |
| `Util/Project/Project.swift` | `project.js` | `ResolvedMilestone`, `ProjectModel`, `ProjectProgress`, `ProjectSpan` |
| `Util/Project/ProjectSteps.swift` | `projectSteps.js` | `ProjectSteps`, `StepState`, `StepRow`, `StepsModel`, `LinkCandidate`, `StepDraft`, `StepLink` |
| `Util/Completions.swift` | `completions.js` | `CompletionSnapshot`, `CompletionEvent`, `Completions` |
| `Util/Games/Cricket.swift` | `cricket.js` | `Cricket`, `CricketSide`, `CricketState` |
| `Util/Games/Game.swift` | `game.js` | `GameModel`, `MatchRecord`, `EndResult`, `EndButton` |
| `Util/Games/GameScorecard.swift` | `gameScorecard.js` | `Scorecard`, `GameOption`, `RoundDraft`, `RoundErrors`, `RoundRow`, `MatchTotals`, `CricketGrid`, `RecordRow`, `GameLocks`, `RoundRestoreOp` |
| `Model/GamePresets.swift` | `constants/gamePresets.js` | `GameTemplate`, `GameVariant`, `GameConfigDraft`, `GamePresets` |
| `Util/Journal.swift` | `journal.js` | `Journal`, `JournalItem`, `JournalDay`, `JournalPage` |
| `Util/Checkin/CheckinModel.swift` | `checkin.js` (days, schedules, PRNG, rkeys, records, slots, states) | `CheckinModel`, `NormalizedSchedule`, `CheckinDevice`, `CheckinWindow`, `CheckinPRNG`, `OccurrenceRecord`, `ReadOccurrence`, `CheckinSlot`, `SlotState`, `OccurrenceState`, `CatchUp`, `StartTarget`, `SlotProgress`, `RankedCheckin`, `CheckinOptions` |
| `Util/Checkin/CheckinQueue.swift` | `checkin.js` queue | `QueueItem`, `QueueProgress`, `QueueStatus` |
| `Util/Checkin/CheckinStreak.swift` | `checkin.js#streak` | `StreakResult` (and `CheckinModel.streak`, an extension) |
| `Util/Checkin/CheckinFlow.swift` | `checkinFlow.js` | `CheckinFlow`, `CardKind`, `RatingOption`, `QuickPick`, `WeekSeries`, `AnswerReading`, `AnswerStatus`, `AnswerInput`, `SequenceItem`, `FlowAction`, `PrivacySentence`, `StreakWordsResult`, `SessionRow`, `RowEdit`, `RowChanges`, `FlowContext` |
| `Util/Checkin/CheckinFlowMerge.swift` | `checkinFlowMerge.js` | `OccurrenceMerge` |
| `Util/Checkin/CheckinSetup.swift` | `checkinSetup.js` | `CheckinSetup`, `CheckinDraft`, `DraftSlotPatch`, `DeviceFromDraft`, `DaysPhrase`, `SetupWeekday`, `SetupKind`, `CheckinRow`, `ChoiceBlock`, `TrackerChoice`, `OrderRow`, `DraftErrors`, `PauseState` |
| `Util/Checkin/Reminders.swift` | `reminders.js` | `Reminders`, `ReminderSchedule`, `ReminderEligibility`, `ReminderRowInput`, `ReminderRow` |

Tests: `Tests/TrackerKitTests/Utils/{JSCalendarTests, JSFormatTests, DatesTests,
DurationTests, NumMathTests, LabelsTests, MetricsTests, AnalyticsTests,
RollupTests, GameAnalyticsTests, GoalEngineTests, GoalFormTests,
GoalTextTests, ReadingsTests, LevelingTests, LevelTextTests, SchemesTests,
PaceTests, TimeTrackingTests, TimeEntryTests, DatasetTests, ProjectTests,
ProjectStepsTests, CompletionsTests, CricketTests, GameTests,
GameScorecardTests, JournalTests, CheckinModelTests, CheckinStreakTests,
CheckinFlowTests, CheckinFlowMergeTests, CheckinSetupTests,
RemindersTests}.swift` with the vectors of section 5. Every test sets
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

### 3.2 Core

```swift
// Util/Core/JSCalendar.swift
public struct JSDateParts: Sendable, Hashable {
    public var year: Int, month0: Int, day: Int, hour: Int, minute: Int, second: Int, millisecond: Int
    public var weekday0: Int        // getDay(): 0 = Sunday
}
public struct JSCalendar: Sendable {
    public let timeZone: TimeZone
    public init(timeZone: TimeZone = .current)
    public static var current: JSCalendar { get }
    /// new Date(y, m0, d, h, mi, s, ms): MakeDay/MakeTime overflow + ECMAScript local→UTC disambiguation (2.0.1).
    /// As in JS, a year 0...99 means 1900 + year (`new Date(99, 0, 1)` is 1999).
    public func make(_ y: Int, _ m0: Int, _ d: Int, _ h: Int = 0, _ mi: Int = 0, _ s: Int = 0, _ ms: Int = 0) -> Date
    public func parts(of date: Date) -> JSDateParts
    public func startOfDay(_ date: Date) -> Date                    // setHours(0,0,0,0)
    public func addingDays(_ n: Int, to date: Date) -> Date         // setDate(getDate() + n), keeps wall time
    public func addingMonths(_ n: Int, to date: Date) -> Date       // setMonth
    public func addingYears(_ n: Int, to date: Date) -> Date        // setFullYear
    public func startOfWeek(_ date: Date) -> Date                   // Monday: startOfDay, then setDate back (00:00 unless the day's midnight was skipped)
    public func dayKey(_ date: Date) -> String                      // `${y}-${MM}-${dd}` (year unpadded)
    /// new Date(`${key}T00:00:00`) and new Date(`${key}T${HH:MM}:00`); nil when V8 would give Invalid Date
    /// (month 1...12 and day 1...31 accepted, overflow rolls like V8: 2026-02-31 → 2026-03-03), and for
    /// every key that is not exactly YYYY-MM-DD (V8 reads a few of those: 2.12.1).
    public func parseLocal(day key: String, hour: Int = 0, minute: Int = 0) -> Date?
}
```

```swift
// Util/Core/JSFormat.swift
public enum JSFormat {
    public static func formatNum(_ n: Double?, locale: Locale) -> String           // 2.0.2
    public static func formatCompact(_ n: Double?, locale: Locale) -> String
    public static func formatReading(_ value: Double?, unit: String, dash: String = "—", locale: Locale) -> String
    public static func pluralize(_ n: Int, _ one: String, _ many: String? = nil) -> String
    public static func relativeTime(_ iso: String?, now: Date, locale: Locale, timeZone: TimeZone) -> String
    public static func timeLabel(_ iso: String?, locale: Locale, timeZone: TimeZone) -> String
    public static func dayLabel(_ dateStr: String, now: Date, cal: JSCalendar, locale: Locale) -> String
}

// Util/Core/DateWords.swift
public enum DateTemplate: String, Sendable, CaseIterable { case weekdayLong = "EEEE", weekdayDayMonth = "EEEEdMMMM",
    weekdayDayMonthYear = "EEEEdMMMMy", dayMonthLong = "dMMMM", monthLong = "MMMM", monthDayShort = "MMMd",
    dayMonthShort = "dMMM", monthYear2 = "MMMyy", weekdayMonthDayShort = "EEEMMMd",
    weekdayMonthDayYearShort = "EEEMMMdy", monthDayYearShort = "MMMdy", hourMinute = "jmm" }
public struct DateWords: Sendable {
    public let locale: Locale; public let timeZone: TimeZone
    public func string(_ date: Date, _ template: DateTemplate) -> String
}

// Util/Core/DayValue.swift
/// `{ value: { date, value } }` as the metric pipeline reads it. value == nil: absent, JSON null or not a number.
public struct DayValue: Sendable, Hashable { public var date: String?; public var value: Double? }
public extension EntryRef { var dayValue: DayValue { get } }   // date: value.date; value: raw["value"]?.doubleValue
```

### 3.3 Small modules

```swift
// Util/Dates.swift  (dates.js)
public struct WeekColumn: Sendable, Hashable { public var key: String, label: String, long: String, short: String; public var today: Bool, future: Bool }
public struct WeekWindow: Sendable, Hashable { public var start: Date, end: Date; public var cols: [WeekColumn] }
public struct DayBlock: Sendable, Hashable { public var date: String, label: String, sub: String; public var count: Int; public var items: [EntryRef] }
public struct Dates: Sendable {
    public let cal: JSCalendar; public let words: DateWords
    public init(cal: JSCalendar, locale: Locale)      // words = DateWords(locale:cal:), so both read one zone
    public static let dayShort = ["Sun","Mon","Tue","Wed","Thu","Fri","Sat"]
    public static let dayLong = ["Sunday","Monday","Tuesday","Wednesday","Thursday","Friday","Saturday"]
    public func dayKey(_ d: Date) -> String
    public func parseDayKey(_ key: String) -> Date?
    public func dayName(_ d: Date) -> String; public func dayName(_ key: String) -> String
    public func isoWeek(_ d: Date) -> Int
    public func weekWindow(anchor: Date, now: Date) -> WeekWindow
    public func shiftWeek(_ anchor: Date, by delta: Int) -> Date
    public func weekDays(now: Date) -> [(key: String, date: Date, label: String, today: Bool)]
    public func dateToIso(_ typed: String?) -> String?
    public func isoToDate(_ iso: String?) -> String
    public func plusDays(_ n: Int, from: Date) -> String; public func plusDays(_ n: Int, fromDay: String) -> String
    public func hhmm(_ iso: String?) -> String; public func hhmm(_ date: Date) -> String
    public func shortDate(_ iso: String?) -> String
    public func weekdayName(_ key: String) -> String; public func weekdayName(_ d: Date) -> String
    public func groupByDay(_ entries: [EntryRef], now: Date) -> [DayBlock]
}

// Util/Duration.swift
public enum DurationText {
    public static func formatDuration(_ seconds: Double?) -> String
    public static func formatClock(_ seconds: Double?) -> String
    public static func formatDurationPadded(_ seconds: Double?) -> String
    public static func hoursMins(_ seconds: Double?) -> String
    public static func hoursSpaced(_ seconds: Double?) -> String
    public static func hmsToSeconds(hours: String?, minutes: String?, seconds: String? = nil) -> Int   // floor(Number(x)) || 0 each;
                                                              // Int.max where the JS total is past an Int (or Infinity), 0 where it is NaN
}

// Util/NumMath.swift
public enum NumMath {
    public static func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T
    public static func snapToStep(_ raw: Double, step: Double = 1, min: Double = 0, max: Double = 100) -> Double
    public static func ratio(_ v: Double, _ min: Double, _ max: Double) -> Double
    public static func pct(_ v: Double, _ min: Double, _ max: Double) -> Double
    public static func pctStr(_ v: Double, _ min: Double, _ max: Double) -> String   // jsNumberString(round2) + "%"
    public static func initials(_ name: String?) -> String
}

// Util/Labels.swift
public enum LabelID: String, CaseIterable, Sendable { case brick, slate, mustard, moss, plum, kraft }   // picker order
public enum TrackerLabels {
    public static let labels: [(id: LabelID, name: String, hue: Double)]
    public static func labelOf(_ raw: String?) -> LabelID?          // @_disfavoredOverload, as colorIdOf(_ raw: String?) is:
                                                                    // a bare nil then compiles, and reads as no tracker
    public static func labelOf(_ tracker: TrackerRef?) -> LabelID?
    public static func labelName(_ id: LabelID?) -> String          // "None" for nil
    public static func colorIdOf(_ tracker: TrackerRef?) -> String  // trackerGlyph.colorIdOf: id or "grey"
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
    public init(cal: JSCalendar)
    public static let periodLabel: [String: String]   // PERIOD_LABEL
    public static let periodThis: [String: String]    // PERIOD_THIS
    public static let streakMilestones = [3, 7, 14, 30, 60, 100, 150, 200, 365, 500, 1000]
    public func valuesByDate(_ e: [DayValue]) -> [String: Double?]
    public static func habitPeriod(_ t: TrackerRef) -> String          // raw frequency, default "daily"
    public static func habitTarget(_ t: TrackerRef) -> Int
    public static func habitRate(_ t: TrackerRef) -> Double
    public static func habitMultiPerDay(_ t: TrackerRef) -> Bool
    public static func habitPerDayMax(_ t: TrackerRef) -> Int
    public func periodKey(_ d: Date, _ period: String) -> String
    public func periodData(_ e: [DayValue], period: String = "daily") -> [String: PeriodTally]
    public func habitStreak(_ e: [DayValue], period: String = "daily", target: Int = 1, now: Date) -> Int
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
    public func entriesInScope(_ e: [DayValue], period: String?, scope: String?, rollingWindowDays: Double?, now: Date) -> [DayValue]
}
```

Period names stay `String` (unknown → daily behaviour), because the goal's
`cadence.frequency` may hold an unknown raw value that JS treats as daily
(`periodStart` falls through) while `PERIOD_LABEL[freq] || 'day'` prints
`day`.

```swift
// Util/Analytics/Analytics.swift
public struct SeriesPoint: Sendable, Hashable { public var key: String; public var date: Date?; public var value: Double?; public var empty: Bool }
public struct Bucket: Sendable, Hashable { public var key: String; public var date: Date?; public var value: Double?; public var label: String; public var empty: Bool }
    // date nil: the bar of the entries whose date is no day (JS: an Invalid Date, key "NaN-NaN-NaN", label "Invalid Date")
public struct CalendarCell: Sendable, Hashable { public var key: String; public var date: Date; public var value: Double?; public var today: Bool; public var future: Bool; public var weekday: Int }
public struct ChoiceShare: Sendable, Hashable { public var label: String; public var count: Int; public var pct: Double }
public struct CategoryTime: Sendable, Hashable { public var label: String?; public var seconds: Double; public var count: Int; public var pct: Double }
public struct DaySession: Sendable, Hashable { public var rkey: String; public var startedAt: String?; public var endedAt: String?; public var seconds: Double; public var category: String?; public var note: String?; public var entry: EntryRef }
public struct SessionConflict: Sendable, Hashable, Codable { public var trackerUri: String; public var startedAt: String; public var sessions: [Stop]
    public struct Stop: Sendable, Hashable, Codable { public var rkey: String; public var endedAt: String; public var seconds: Double } }
public enum BucketPeriod: String, Sendable, CaseIterable { case day, week, month, year }
public enum BucketAggregation: String, Sendable, CaseIterable { case sum, mean, max, min, last, count }
public struct Analytics: Sendable {
    public let cal: JSCalendar; public let words: DateWords
    public init(cal: JSCalendar, locale: Locale)      // words = DateWords(locale:cal:), so both read one zone
    public func localKey(_ d: Date) -> String
    public func parseDay(_ key: String) -> Date?
    public static func dailyItemCounts(_ e: [EntryRef]) -> [DayValue]      // the JS's old name `dailyCountEntries` is not ported
    public static func dailyDurationTotals(_ e: [EntryRef]) -> [DayValue]
    public func withinRange(_ e: [EntryRef], rangeDays: Int, now: Date) -> [EntryRef]
    public func withinRange(_ e: [DayValue], rangeDays: Int, now: Date) -> [DayValue]
    public func series(_ e: [DayValue], rangeDays: Int = 0, scale: Int = 0, fill: Bool = false, empty: Double? = 0, now: Date) -> [SeriesPoint]
    public func fillDays(_ p: [SeriesPoint], rangeDays: Int = 0, empty: Double? = 0, now: Date) -> [SeriesPoint]
    public func bucketLabel(_ d: Date, _ period: BucketPeriod) -> String
    public func buckets(_ e: [DayValue], period: BucketPeriod = .week, aggregation: BucketAggregation = .sum, rangeDays: Int = 0, scale: Int = 0, fill: Bool = false, empty: Double? = 0, now: Date) -> [Bucket]
    public func fillBuckets(_ b: [Bucket], period: BucketPeriod = .week, rangeDays: Int = 0, empty: Double? = 0, now: Date) -> [Bucket]
    public func calendarCells(_ e: [DayValue], weeks: Int = 26, scale: Int = 0, now: Date) -> [CalendarCell]
    public static func maxValue(_ values: [Double?]) -> Double
    public static func distributionByChoice(_ e: [EntryRef]) -> [ChoiceShare]
    public func durationByCategory(_ e: [EntryRef], rangeDays: Int = 0, now: Date) -> [CategoryTime]
    public func sessionsForDay(_ e: [EntryRef], _ dateKey: String) -> [DaySession]   // an instance method: a startedAt with no offset is local time
    public static func findSessionConflicts(_ byTracker: [String: [EntryRef]]) -> [SessionConflict]   // trackers in sorted-URI order
    public static func fieldSeries(_ e: [EntryRef], fieldKey: String, scale: Int) -> [DayValue]
    public static func rollupSeries(_ e: [EntryRef], rollup: RollupDef, fieldScales: [String: Int]) -> [DayValue]
}
```

`series`/`buckets`/`calendarCells` take `[DayValue]` so a projected series
(item counts, durations, field values) and raw number entries share one path.
Note `withinRange` keeps an entry with no date (JS `'undefined' >= cutoff`);
on `[DayValue]` keep `date == nil` too, then `series` drops it.

```swift
// Util/Analytics/Rollup.swift
public indirect enum RollupAST: Sendable, Hashable {
    case num(Double), variable(String), neg(RollupAST), op(Character, RollupAST, RollupAST)
}
public struct RollupParseError: Error, Sendable, Equatable, CustomStringConvertible { public let message: String   // the exact JS messages
    public static let tooDeep: RollupParseError }   // "Maximum call stack size exceeded", for a tree deeper than Rollup.maxDepth
public enum Rollup {
    public static let maxDepth = 512     // the deepest tree parse builds: what 512 bytes of expr can nest
    /// Throws RollupParseError("Unexpected end of expression" | "Invalid number \"1.\"" | "Unexpected character \"$\"" |
    /// "Expected \")\"" | "Unknown field \"foo\"" | "Unexpected token" | "Unexpected trailing input"), or .tooDeep
    public static func parse(_ expr: String, fieldKeys: [String] = []) throws(RollupParseError) -> RollupAST
    public static func eval(_ ast: RollupAST?, _ values: [String: Double]) -> Double
    public static func vars(_ ast: RollupAST?) -> [String]                         // dataset.astVars
}
```

`parseFloat` of a matched number token (`\d*\.?\d+`) is the number the
token spells: `jsStringToNumber` (`Util/Core/JSNumber.swift`), which rounds
as V8 does and reads `".5"`. `Double(_: String)` is not used.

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
public struct GoalStatus: Sendable, Hashable {   // == and hash(into:) written out: NaN equals NaN (2.6.9)
    public var type: String               // "none" or the goal's raw type string (unknown echoed)
    public var met: Bool?                 // nil: no goal / unresolvable; never true for "none"
    public var progress: Double?          // 0...1, never NaN
    public var current: Double?           // REAL; can be NaN or an infinity (2.6.9)
    public var target: Double?            // never NaN
    public var min: Double?               // NaN for a bound that is no number
    public var max: Double?
    public var unit: String
    public var direction: String?         // raw: "increase" | "decrease" | unknown
    public var label: String?
    public var indeterminate: Bool
    public init(type: String = "none", met: Bool? = nil, progress: Double? = nil, current: Double? = nil, target: Double? = nil,
                min: Double? = nil, max: Double? = nil, unit: String = "", direction: String? = nil, label: String? = nil,
                indeterminate: Bool = false)
    public static func shape(type: String = "none", indeterminate: Bool = false) -> GoalStatus
}
public struct GoalEngine: Sendable {
    public let cal: JSCalendar
    public init(cal: JSCalendar)
    /// entries == nil means "not loaded yet" (indeterminate). The clock is a parameter (JS default: the real clock).
    public func deriveGoalStatus(_ tracker: TrackerRef?, entries: [EntryRef]?, now: Date) -> GoalStatus
}
```

`GoalStatus` is the type 02-store's `MilestoneStatus.goalStatus` names.

```swift
// Util/Goals/GoalForm.swift
public struct GoalBinding: Sendable, Hashable { public var basis: GoalBasis; public var key: String?; public var scale: Int; public var unit: String }
public struct GoalBindingOption: Sendable, Hashable { public var id: String; public var basis: GoalBasis; public var key: String?; public var label: String; public var scale: Int; public var unit: String }
public struct RatingBounds: Sendable, Hashable { public var min: Double; public var max: Double }   // a tuple would break Hashable
public struct GoalContext: Sendable, Hashable {
    public var type: GoalChoice; public var substrate: Substrate; public var inputMethod: InputMethod?
    public var scale: Int; public var unit: String; public var bounds: RatingBounds?
    public var basis: GoalBasis?; public var bindKey: String?; public var needsBinding: Bool
}
public struct GoalFormDraft: Sendable, Hashable {     // every figure a REAL-valued string, as the JS form; init with every
                                                      // field "" by default: a field the JS leaves undefined reads the same
    public var targetHours: String, targetMinutes: String, frequency: String, timesPerPeriod: String, rate: String
    public var aggregation: String, direction: String, targetValue: String, startValue: String, min: String, max: String
    public var deadline: String, scope: String, period: String, sumPeriod: String, rollingWindowDays: String
}
public struct GoalKindWords: Sendable, Hashable { public let short: String, long: String, blurb: String }
public struct GoalFormModel: Sendable {
    public let cal: JSCalendar; public let locale: Locale
    public init(cal: JSCalendar, locale: Locale)
    public static let perDay: [String: Double] = ["day": 1, "week": 7, "month": 30.4, "year": 365]
    public static let kindWords: [GoalChoice: GoalKindWords]
    public static let options: (frequency: [(id: String, label: String)], aggregation: [String: String], meanPeriod: [(id: String, label: String)],
                                sumPeriod: [(id: String, label: String)], direction: [(id: String, label: String)], scope: [(id: String, label: String)])
    public static func goalKinds(_ s: Substrate, _ im: InputMethod?) -> [GoalChoice]
    public static func reachAggs(_ s: Substrate, _ im: InputMethod?) -> [ReachAggChoice]
    public static func defaultAgg(_ s: Substrate, _ im: InputMethod?, bounds: Bool) -> ReachAggChoice
    public static func resolveBinding(_ g: Goal?, fields: [FieldDef], rollups: [RollupDef]) -> GoalBinding?
    public static func bindingOptions(fields: [FieldDef], rollups: [RollupDef], goalType: GoalChoice) -> [GoalBindingOption]
    public static func bindingId(_ b: GoalBinding?) -> String
    public static func context(type: GoalChoice, substrate: Substrate, inputMethod: InputMethod?, scale: Int = 0, unit: String = "", rating: RatingDef? = nil, binding: GoalBinding? = nil) -> GoalContext
    public func formFrom(_ g: Goal?, _ ctx: GoalContext) -> GoalFormDraft
    public func goalFrom(_ f: GoalFormDraft, _ ctx: GoalContext) -> Goal                 // a JSONObject has no key order; a figure that is
                                                                                         // no Int is the .double the JS holds (1e30; JSON null for an infinity)
    public static func signature(_ ctx: GoalContext) -> String
    public static func targetSpan(_ f: GoalFormDraft, _ ctx: GoalContext) -> (min: Int, max: Int)   // a bound past Int: the nearest Int
    public func pace(_ f: GoalFormDraft, _ ctx: GoalContext) -> String
    public static func durationWords(_ f: GoalFormDraft) -> String
}
```

`Number(f.targetValue)` on a form string: JS `Number('')` is 0, `Number(' 12 ')`
is 12, `Number('1,5')` is NaN (→ `|| 0`). Swift uses `jsNumber(.string(s))`.

```swift
// Util/Goals/GoalText.swift
public struct GoalText: Sendable {
    public let cal: JSCalendar; public let locale: Locale; public let words: DateWords
    public init(cal: JSCalendar, locale: Locale)       // words = DateWords(locale:cal:)
    public static let inputWords: [String: String]     // INPUT_WORDS
    public func goalLine(_ g: Goal?, scale: Int = 0, substrate: Substrate? = nil) -> String
    public func runOut(_ targetDate: String?, now: Date) -> String           // an instance method: a date with no offset is local time
    public func goalClause(_ t: TrackerRef) -> String?
    public func specLine(_ t: TrackerRef?, goal: Bool = true, now: Date) -> String
    public func goalWords(_ t: TrackerRef) -> String                         // the tracker's own goal
    public func goalWords(_ t: TrackerRef, goal: Goal?) -> String            // nil, bare or in a variable, is the JS null: "no goal"
    public func paceWords(_ t: TrackerRef, goal: Goal?) -> String
    public static func readTarget(_ fmt: (Double) -> String, unit: String, value: Double?) -> String
    public static func goalScaleOf(_ v: TrackerValue, _ g: Goal?) -> Int      // trackerSettings.goalScaleOf
    public static func goalUnit(_ t: TrackerRef, _ g: Goal?) -> String         // trackerSettings.goalMeasure(...).unit
}
```

### 3.6 Readings

```swift
// Util/Readings.swift
public enum QuickInput: String, Sendable { case toggle, counter, value, rating }
public struct SoloFigure: Sendable, Hashable { public var fig: String; public var sub: String }
public struct RunningTotal: Sendable, Hashable { public var text: String; public var cadence: String }
public struct WeekNumberFigures: Sendable, Hashable { public var kept: Int?; public var short: Int?; public var days: Int; public var total: String; public var best: String?; public var mean: String?; public var unit: String }
public struct PickerBounds: Sendable, Hashable { public var input: QuickInput; public var value: Double; public var logged: Bool; public var min: Double; public var max: Double; public var step: Double; public var target: Double?; public var scale: Int }   // the JS's doubles: past Int for a record holding such a figure
public struct NumberWrite: Sendable, Hashable { public var value: Double; public var op: CounterOp   // 02-store CounterOp (set/add)
                                              public var storedValue: Int64? { Int64(exactly: value) } }   // what logNumber takes; nil (a fraction, past Int64) writes nothing
public struct NotYetTodayRow: Sendable, Hashable, Identifiable { public var uri: String; public var name: String; public var label: String?; public var id: String { uri } }
public struct ProjectContext: Sendable, Hashable { public var trackers: [TrackerRef]; public var entriesByTracker: [String: [EntryRef]]; public var now: Date?
                                              public init(trackers: [TrackerRef] = [], entriesByTracker: [String: [EntryRef]] = [:], now: Date? = nil) }
// FeedItem is 06's (Util/Social/Feed/FeedItem.swift, 00 §5): this file reads its type, substrate, value, scale, unit, title, note, choice, inputMethod, entry
public struct Readings: Sendable {
    public let cal: JSCalendar; public let locale: Locale; public let words: DateWords
    public let project: ProjectModel; public let kept: Kept; public let dates: Dates; public let metrics: Metrics
    public init(cal: JSCalendar, locale: Locale, words: DateWords? = nil, log: LogSink = .silent)   // words: DateWords(locale:cal:) when nil
    public init(project: ProjectModel, locale: Locale, words: DateWords? = nil)   // the app's one ProjectModel, its warn-once state shared
    public func fmtReal(_ n: Double?, scale: Int = 0) -> String
    public static func fmtReal(_ n: Double?, scale: Int = 0, locale: Locale) -> String   // the same voice without a calendar (ChartFormat)
    public func fmtShort(_ n: Double?, scale: Int = 0) -> String
    public func trackerReading(_ t: TrackerRef, entries: [EntryRef], now: Date, ctx: ProjectContext?) -> String
    public func runningTotal(_ t: TrackerRef, entries: [EntryRef], date: String, now: Date, ctx: ProjectContext?) -> RunningTotal
    public func entryText(_ t: TrackerRef, item: FeedItem) -> String
    public func notYetToday(_ trackers: [TrackerRef], _ byTracker: [String: [EntryRef]], now: Date) -> [NotYetTodayRow]
    public func soloFigure(_ t: TrackerRef, entries: [EntryRef], now: Date, liveSeconds: Double = 0, ctx: ProjectContext?) -> SoloFigure?
    public func figureFor(_ t: TrackerRef, entry: EntryRef?) -> String
    public func weekNumberFigures(_ t: TrackerRef, entries: [EntryRef], window: WeekWindow, now: Date) -> WeekNumberFigures
    public static func quickInputFor(_ t: TrackerRef?, healthDevice: HealthDeviceState?) -> QuickInput?   // C-8: no default
    public func pickerBounds(_ t: TrackerRef, entries: [EntryRef], ceiling: Double = 0, now: Date, healthDevice: HealthDeviceState?) -> PickerBounds?
    public static func typedStored(_ text: String?, scale: Int = 0) -> Int?
    public static func nextCeiling(_ value: Double, max: Double) -> Double
    public func numberWrite(_ t: TrackerRef, entries: [EntryRef], value: Double, now: Date) -> NumberWrite
    public func itemReading(_ item: FeedItem?) -> String
}
```

`FeedItem` is owned by the feed spec (`utils/feed.js`); this file only reads
the fields listed. Readings depends on `kept.paceFor`/`keptOnDate` and
`connection.unitFor` from the kept/connection spec; declare them as internal
functions in that spec's files, not here.

### 3.7 Leveling

```swift
// Util/Leveling/Leveling.swift
public enum XPWeights {
    public static let entry = 12, autoEntry = 3, activeDay = 4, milestone = 30, tracker = 20, folder = 8
    public static let challengeCreated = 50, challengeJoined = 30, follow = 6, like = 2, referral = 100
}
public struct LevelProgress: Sendable, Hashable { public var level: Int; public var xp: Int; public var floor: Int; public var ceil: Int; public var into: Int; public var span: Int; public var toNext: Int; public var pct: Double }
public enum LevelCurve {
    public static func cumulativeXp(forLevel level: Int) -> Int          // 50·L·(L-1), L = max(1, level)
    public static func level(forXp xp: Int) -> Int
    public static func progress(_ xp: Int) -> LevelProgress
    public static let titles: [LevelTitle]                               // LevelTitle { minLevel, name }
    public static func title(forLevel level: Int) -> String
    public static func schemesUnlocked(from: Int, to: Int) -> [ColorSchemeDef]
    public static func titleUnlocked(from: Int, to: Int) -> String?
    public static func nextSchemeUnlock(after level: Int) -> ColorSchemeDef?
}
public enum LevelStat: String, Sendable, CaseIterable { case entries, bestStreak, trackers, milestones, activeDays, challengesJoined, follows, dashboards, referrals }
public struct Badge: Sendable, Hashable, Identifiable { public let id: String, icon: String, name: String, desc: String; public let stat: LevelStat; public let atLeast: Int
    public func test(_ s: LevelStats) -> Bool }
public struct LevelStats: Sendable, Hashable {
    public var entries, autoEntries, activeDays, streakSum, bestStreak, milestones, trackers, folders: Int
    public var challengesCreated, challengesJoined, dashboards, follows, likes, referrals: Int
    public func value(_ s: LevelStat) -> Int
}
public struct XPSource: Sendable, Hashable { public var key: String; public var label: String; public var count: Int; public var xp: Int }
public struct LevelingInput: Sendable {     // the store state slice
    public var trackers: [TrackerRef]; public var entriesByTracker: [String: [EntryRef]]
    public var folders: Int; public var challenges: Int; public var participations: Int; public var dashboards: Int
    public var follows: Int; public var likes: Int; public var referrals: Int        // AppView-injected
}
public struct LevelingSummary: Sendable, Hashable {
    public var stats: LevelStats?; public var xp: Int; public var sources: [XPSource]; public var level: Int
    public var progress: LevelProgress; public var title: String; public var earnedIds: [String]; public var earnedBadges: [Badge]
}
public struct Leveling: Sendable {
    public let cal: JSCalendar
    public init(cal: JSCalendar)
    public static let badges: [Badge]                      // BADGES, in order
    public static let badgesById: [String: Badge]
    public func deriveStats(_ s: LevelingInput, now: Date) -> LevelStats
    public static func computeXp(_ s: LevelStats) -> (total: Int, sources: [XPSource])
    public static func fromXp(_ xp: Int) -> LevelingSummary         // levelingFromXp (stats nil, no badges)
    public func derive(_ s: LevelingInput, now: Date) -> LevelingSummary
}

// Util/Leveling/LevelText.swift
public struct LevelWords: Sendable, Hashable { public var head: String, xp: String, toNext: String; public var pct: Int; public var into: Int, span: Int, left: Int
    public static func make(level: Int, title: String?, into: Int?, span: Int?, locale: Locale) -> LevelWords
    public static func make(_ leveling: LevelingSummary, locale: Locale) -> LevelWords }      // the JS takes the summary

// Model/Schemes.swift
public struct ColorSchemeDef: Sendable, Hashable { public let id: PaletteScheme; public let label: String; public let unlockLevel: Int? }
public enum ColorSchemes {
    public static let all: [ColorSchemeDef]; public static let defaultScheme: PaletteScheme = .sky
    public static var ids: [PaletteScheme] { get }             // SCHEME_IDS
    public static var unlockable: [ColorSchemeDef] { get }
    public static func isUnlocked(_ id: String, level: Int = 1, referralPremium: Bool = false) -> Bool
}
```

### 3.8 Pace, time, dataset, projects, completions

```swift
// Util/Pace.swift
// Both results write == and hash(into:) out, so that one whose figures are NaN is equal to itself (2.15).
public struct TargetPace: Sendable, Hashable { public var hasPace: Bool; public var onPace: Bool?; public var expectedToday: Double?; public var requiredRate: Double?; public var projectedFinishValue: Double?; public var deltaFromExpected: Double? }
public struct ProjectPaceResult: Sendable, Hashable { public var hasPace: Bool; public var onPace: Bool?; public var expectedPct: Double? }
public struct Pace: Sendable {
    public let cal: JSCalendar
    public init(cal: JSCalendar)
    public func daysBetween(_ a: Date, _ b: Date) -> Int
    public func targetPace(startValue: Double = 0, targetValue: Double, startDate: Date?, targetDate: Date?, direction: String = "increase", current: Double = 0, today: Date) -> TargetPace
    public func targetPace(for t: TrackerRef, current: Double = 0, today: Date) -> TargetPace
    public func projectPace(startDate: Date?, targetDate: Date?, actualPct: Double = 0, today: Date) -> ProjectPaceResult
    // The same two from a record's own ISO strings (@_disfavoredOverload, so a bare nil is a Date?): text that is no
    // date is the JS's Invalid Date, a pace of NaN that is not on pace (2.15).
    public func targetPace(startValue: Double = 0, targetValue: Double, startDate: String?, targetDate: String?, direction: String = "increase", current: Double = 0, today: Date) -> TargetPace
    public func projectPace(startDate: String?, targetDate: String?, actualPct: Double = 0, today: Date) -> ProjectPaceResult
}

// Util/Time/ClockMemory.swift
public struct ClockMemory: Sendable {
    public static let key = "tracker-last-clock"
    public init(store: any KeyValueStore)                      // 02-store
    public func readLastClock(did: String?) -> String?
    public func writeLastClock(did: String?, uri: String?)
}
public enum Clocks {
    public static func elapsedSeconds(_ startedAt: String?, now: Date, cal: JSCalendar) -> Int   // cal: a start with no offset is local time
    public static func timeTrackers(_ t: [TrackerRef]) -> [TrackerRef]
    public static func armedClockTracker(_ t: [TrackerRef], running: RunningClock?, lastUri: String?) -> TrackerRef?
}

// Util/Time/TimeTracking.swift
public struct CategoryWeek: Sendable, Hashable { public var label: String; public var seconds: Double; public var display: String }
public struct TimeSessionRow: Sendable, Hashable { public var id: String; public var rkey: String; public var entry: EntryRef; public var seconds: Double; public var title: String; public var subtitle: String?; public var value: String; public var label: String }
public struct ClockModel: Sendable, Hashable { public var uri: String; public var name: String; public var category: String?; public var categories: [String]; public var seconds: Int; public var since: String; public var mine: Bool; public var known: Bool }
public struct CategoryChoice: Sendable, Hashable { public var value: String; public var label: String }
public struct ConflictOption: Sendable, Hashable { public var value: String; public var title: String; public var description: String }   // value = the session rkey
public struct ConflictChoice: Sendable, Hashable { public var id: String; public var startText: String; public var text: String; public var options: [ConflictOption]; public func dropFor(_ keep: String) -> [String] }
public struct RemovedCategory: Sendable, Hashable { public var list: [String]; public var removed: String?; public var index: Int }
public struct TimeTracking: Sendable {
    public let cal: JSCalendar; public let dates: Dates
    public init(cal: JSCalendar, locale: Locale)
    public static let noCategory = "No category"; public static let maxCategories = 64; public static let categoryMaxChars = 40
    public func weekEntries(_ e: [EntryRef], now: Date) -> [EntryRef]
    public func weekByCategory(_ e: [EntryRef], now: Date, running: RunningClock? = nil, trackerUri: String? = nil) -> [CategoryWeek]
    public func todaySessions(_ e: [EntryRef], now: Date) -> [TimeSessionRow]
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
    public static func moveCategory(_ list: [String], at i: Int, by dir: Int) -> [String]
    public static func canAddCategory(_ list: [String]) -> Bool
}

// Util/Time/TimeEntry.swift
public struct TimeEntrySeed: Sendable, Hashable { public var date: String; public var startMin: Int; public var endMin: Int; public var category: String; public var note: String }
public struct TypedSessionTimes: Sendable, Hashable { public var startedAt: String; public var endedAt: String; public var durationSeconds: Int }
public struct TimeEntryForm: Sendable {
    public let cal: JSCalendar
    public init(cal: JSCalendar)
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
public struct FieldDraftRow: Sendable, Hashable, Identifiable {   // the StructuredFieldBuilder / gamePresets row; keys in this order
    public var id: String; public var key: String; public var label: String; public var type: String; public var unit: String
    public var scale: JSONValue                       // the editor may hold "0" or 9; serialize clamps
    public var rating: (min: JSONValue, max: JSONValue, labels: [String])   // use a struct
    public var vocabulary: [String]; public var required: Bool
}
public struct RollupDraftRow: Sendable, Hashable, Identifiable { public var id: String; public var key: String; public var label: String; public var expr: String; public var unit: String?; public var scale: Int? }
public typealias RowDraft = [String: RowDraftValue]
public enum RowDraftValue: Sendable, Hashable { case text(String), flag(Bool) }
public enum HeadlineMeasure: Sendable, Hashable {
    case rollup(key: String, label: String, unit: String, ast: RollupAST)
    case field(key: String, label: String, unit: String, scale: Int)
    public var key: String { get }; public var label: String { get }; public var unit: String { get }
}
public struct WeeklyVolume: Sendable, Hashable { public var rows: [(date: String, value: Double, pct: Double)]; public var total: Double; public var prev: Double }
public struct TableLayout: Sendable, Hashable { public var namer: FieldDef?; public var cols: [FieldDef]; public var asTable: Bool }
public struct DatasetSchema: Sendable {
    public let cal: JSCalendar; public let locale: Locale; public let words: DateWords
    public init(cal: JSCalendar, locale: Locale)
    public static let numericFieldTypes: [String] = ["number", "rating", "duration", "toggle"]
    public static let measureFieldTypes: [String] = ["number", "rating", "duration"]
    public static let fieldTypes: [(id: FieldType, label: String, note: String)]
    public static let selectAt = 12
    public static func slug(_ s: String?) -> String
    public static func newField(id: String) -> FieldDraftRow
    public static func detailOf(_ f: FieldDraftRow) -> String
    public static func serializeFields(_ rows: [FieldDraftRow]) -> [FieldDef]
    public static func numericFieldKeys(_ rows: [FieldDraftRow]) -> [String]
    public static func fieldsToRows(_ f: [FieldDef], makeId: () -> String) -> [FieldDraftRow]
    public static func rollupsToRows(_ r: [RollupDef], makeId: () -> String) -> [RollupDraftRow]
    public static func isValidExpr(_ expr: String?, fieldKeys: [String]) -> Bool
    public static func serializeRollups(_ rows: [RollupDraftRow], fieldKeys: [String]) -> [RollupDef]?
    public static func ratingOptions(_ f: FieldDef) -> [(id: String, label: String)]
    public static func blankDraft(_ fields: [FieldDef]) -> RowDraft
    public static func rowToDraft(_ fields: [FieldDef], entry: EntryRef?) -> RowDraft
    public static func draftToFields(_ fields: [FieldDef], draft: RowDraft) -> [FieldValue]
    public static func missingRequired(_ fields: [FieldDef], draft: RowDraft) -> [(key: String, label: String)]
    public static func cell(_ field: FieldDef, in e: EntryRef?) -> FieldValue?   // the last cell of the field's key (byKey[fv.key] = fv)
    public func fieldDisplay(_ f: FieldDef, _ fv: FieldValue?) -> String
    public func fieldFigure(_ f: FieldDef, _ fv: FieldValue?) -> String
    public static func fieldHead(_ f: FieldDef) -> String
    public static func fieldKeyLine(_ f: FieldDef) -> String
    public static func rollupAsts(_ r: [RollupDef], fieldKeys: [String]) -> [(def: RollupDef, ast: RollupAST?)]
    public static func rowRollup(_ e: EntryRef, ast: RollupAST?, fieldScales: [String: Int]) -> Double?
    public func rowLine(_ fields: [FieldDef], _ e: EntryRef, skipKey: String? = nil) -> String
    public static func namingField(_ fields: [FieldDef]) -> FieldDef?
    public func bestPerField(_ fields: [FieldDef], _ e: [EntryRef]) -> [String]
    public func bestByName(_ fields: [FieldDef], _ e: [EntryRef], limit: Int = 3) -> [String]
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
named struct. They are written as tuples here for brevity. Built as:
`FieldDraftRating` (a row's `rating`), `FieldTypeInfo` (`fieldTypes`),
`FieldRatingOption` (`ratingOptions`), `MissingField` (`missingRequired`),
`ParsedRollup` (`rollupAsts`), `WeeklyVolume.Row` (`rows`) and
`DatasetSession` (`lastSession`). `fieldKeys` and `fieldScales` keep the JS
defaults, `[]` and `[:]`.)

```swift
// Util/Project/Project.swift
public struct ResolvedMilestone: Sendable, Hashable {
    public var milestone: Milestone           // the stored object (raw kept)
    public var done: Bool; public var linked: Bool; public var goalStatus: GoalStatus?; public var broken: Bool; public var indeterminate: Bool
    public init(milestone: Milestone, done: Bool, linked: Bool, goalStatus: GoalStatus? = nil, broken: Bool = false, indeterminate: Bool = false)
    public var id: String? { get }; public var title: String? { get }; public var trackerUri: String? { get }   // the milestone's
}
// == and hash(into:) written out, NaN equal to NaN (weights past a double's range make percent NaN).
public struct ProjectProgress: Sendable, Hashable { public var percent: Double; public var indeterminate: Bool; public var done: Double; public var total: Double }
public struct ProjectSpan: Sendable, Hashable { public var start: Date?; public var end: Date? }   // nil: the JS's Invalid Date
public struct ProjectModel: Sendable {
    public let engine: GoalEngine; public let log: LogSink    // 00 §3.11, C-72; the warn-once set is the model's own, shared by its copies
    public init(engine: GoalEngine, log: LogSink = .silent); public init(cal: JSCalendar, log: LogSink = .silent)
    public func resolveMilestones(_ p: TrackerRef, trackers: [TrackerRef] = [], entriesByTracker: [String: [EntryRef]] = [:], now: Date) -> [ResolvedMilestone]
    public static func stepsInOrder<M>(_ ms: [M], order: (M) -> JSONValue?) -> [M]        // generic: stored or resolved
    public static func stepsInOrder(_ ms: [Milestone]) -> [Milestone]                    // and the same for [ResolvedMilestone], [JSONValue] (the store's raw list)
    public func missingLinkCtx(_ p: TrackerRef, ctx: ProjectContext?, where: String = "project") -> Bool
    public func projectSteps(_ p: TrackerRef, ctx: ProjectContext?, where: String = "projectSteps", now: Date) -> (done: Int, total: Int)
    public func projectProgress(_ p: TrackerRef, trackers: [TrackerRef] = [], entriesByTracker: [String: [EntryRef]] = [:], now: Date) -> ProjectProgress
    public static func linkedNote(_ m: ResolvedMilestone, trackers: [TrackerRef] = []) -> String
    public func projectSpan(_ p: TrackerRef, now: Date) -> ProjectSpan
}
```

`projectSpan`'s strings come from stored datetimes: `new Date(str)` via
`JSDate.parse` (an unparseable stored value gives an Invalid Date in JS; Swift
`nil`), which reads a datetime with no offset in `cal`'s zone, so the function
is an instance method.

```swift
// Util/Project/ProjectSteps.swift
public enum StepState: String, Sendable { case done, todo, linked, broken }
public struct StepRow: Sendable, Hashable { public var resolved: ResolvedMilestone; public var note: String; public var state: StepState }
public struct StepsModel: Sendable, Hashable { public var rows: [StepRow]; public var done: Int; public var total: Int }
public struct LinkCandidate: Sendable, Hashable { public var uri: String; public var name: String; public var goal: String; public var color: String?; public var tracker: TrackerRef }
public enum StepLink: Sendable, Hashable { case unchanged, linked(String), unlinked }    // JS: absent / uri / null
public struct StepDraft: Sendable, Hashable, JSONConvertible { public var id: String; public var title: String; public var done: Bool?; public var doneAt: String?; public var link: StepLink; public var rest: JSONObject
    public init(row: JSONObject); public var row: JSONObject }     // the JS draft row: rest holds every other key, and a done or doneAt of another kind
public struct ProjectSteps: Sendable {
    public let project: ProjectModel; public let words: DateWords; public let dates: Dates; public let page: TrackerPage; public let pace: Pace
    public init(project: ProjectModel, locale: Locale); public init(cal: JSCalendar, locale: Locale, log: LogSink = .silent)
    public static let maxSteps = 100, titleMax = 200, titleMaxBytes = 400
    public static func clampStepTitle(_ s: String?) -> String
    public static func canLinkFrom(_ dest: String?, _ uri: String) -> Bool
    public func linkCandidates(_ t: [TrackerRef], projectUri: String? = nil, space: String? = nil) -> [LinkCandidate]
    public static func linkedLine(_ m: ResolvedMilestone, trackers: [TrackerRef]) -> String
    public func stepNote(_ m: ResolvedMilestone, trackers: [TrackerRef]) -> String
    public func stepsModel(_ p: TrackerRef, ctx: ProjectContext, now: Date) -> StepsModel   // a linked goal at ctx.now, else now (the JS's own clock)
    public static func stepsMeta(_ m: StepsModel?) -> String
    public func finishByWords(_ p: TrackerRef, now: Date) -> (value: String, set: Bool)
    public func paceLine(_ p: TrackerRef, ctx: ProjectContext, now: Date) -> String
    public static func addStep(_ s: [StepDraft], id: String, title: String = "", trackerUri: String? = nil) -> [StepDraft]
    public static func renameStep(_ s: [StepDraft], id: String, title: String?) -> [StepDraft]
    public static func removeStep(_ s: [StepDraft], id: String) -> (steps: [StepDraft], removed: StepDraft?, index: Int)
    public static func restoreStep(_ s: [StepDraft], removed: StepDraft?, index: Int?) -> [StepDraft]
    public static func moveStep(_ s: [StepDraft], id: String, dir: Int) -> [StepDraft]
    public static func linkStep(_ s: [StepDraft], id: String, trackerUri: String?) -> [StepDraft]
    public static func linkedTitle(_ c: LinkCandidate?) -> String
    public static func untitled(_ s: StepDraft) -> Bool
}

// Util/Completions.swift
public struct CompletionSnapshot: Sendable, Hashable { public var order: [String]; public var met: [String: Bool]; public var streaks: [String: Int] }
public enum CompletionKind: String, Sendable, Hashable, CaseIterable { case goal, project, streak }
public struct CompletionEvent: Sendable, Hashable { public var kind: CompletionKind; public var uri: String; public var milestone: Int? }
public struct Completions: Sendable {
    public let engine: GoalEngine; public let project: ProjectModel; public let metrics: Metrics
    public init(cal: JSCalendar)
    public func snapshot(_ t: [TrackerRef], _ byTracker: [String: [EntryRef]], now: Date) -> CompletionSnapshot
    public static func events(prev: CompletionSnapshot?, next: CompletionSnapshot, trackers: [TrackerRef] = []) -> [CompletionEvent]
    public static func title(_ e: CompletionEvent?) -> String
}
```

### 3.9 Games

```swift
// Util/Games/Cricket.swift
public struct CricketSide: Sendable, Hashable { public var marks: [String: Int]; public var points: Double; public var closedCount: Int; public var allClosed: Bool }   // points: the JS's double
public struct CricketState: Sendable, Hashable { public var mine: CricketSide; public var opp: CricketSide; public var keys: [String] }
public enum Cricket {
    public static let targets = [20, 19, 18, 17, 16, 15]
    public static let keys = ["n20", "n19", "n18", "n17", "n16", "n15", "bull"]
    public static let marksToClose = 3
    public static func faceValue(_ key: String) -> Double                 // Number() of the text after `n`: `n2.5` is 2.5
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
    public init(locale: Locale)
    public static let resultWord: [GameResult: String] = [.win: "Won", .loss: "Lost", .draw: "Drew"]
    public static func liveMatchRkey(_ e: [EntryRef]) -> String?
    public static func scoreScale(_ t: TrackerRef) -> Int                   // Scale.clamp of the column's `scale || 0`, as every reader takes it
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
public struct RoundRow: Sendable, Hashable, Identifiable { public var index: Int; public var n: Int; public var mine: String; public var opp: String; public var round: GameRound }   // id: n
public struct MatchTotals: Sendable, Hashable { public var mine: Double?; public var opp: Double?; public var mineText: String; public var oppText: String; public var line: String }   // == and hash: NaN equals NaN
public struct CricketGrid: Sendable, Hashable {
    public struct Marks: Sendable, Hashable { public var marks: Int; public var glyph: String; public var closed: Bool; public var words: String }
    public struct Row: Sendable, Hashable, Identifiable { public var key, label: String; public var mine, opp: Marks; public var pending: Int; public var scores: Bool }   // id: key
    public struct Side: Sendable, Hashable { public var points: Double; public var closed: Int; public var allClosed: Bool }
    public var rows: [Row]; public var mine: Side; public var opp: Side
}
public struct RecordRow: Sendable, Hashable { public var label: String; public var value: String; public var games: Int? }
public struct GameLocks: Sendable, Hashable { public var count: Int; public var format: Bool; public var cricket: Bool; public var words: String }
public enum RoundRestoreOp: Sendable, Hashable { case edit(index: Int, round: GameRound), add(round: GameRound) }
public struct GameOption<Value: Hashable & Sendable>: Sendable, Hashable, Identifiable { public var value: Value; public var label: String }   // id: value
public struct Scorecard: Sendable {
    public let game: GameModel; public let locale: Locale
    public init(locale: Locale)
    public static let results: [GameOption<GameResult>]
    public static func resultModes(format: String = "versus") -> [GameOption<String>]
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
    public static func cricketGrid(_ s: EntryValue?, pending: [String: Int] = [:], thrower: MatchSide = .mine) -> CricketGrid
    public static func pendingWords(_ pending: [String: Int] = [:]) -> String
    public func recordRows(_ t: TrackerRef, _ e: [EntryRef]) -> [RecordRow]
    public func headToHeadRows(_ t: TrackerRef, _ e: [EntryRef]) -> [RecordRow]
    public static func recentOpponents(_ e: [EntryRef], limit: Int = 4) -> [String]
    public static func matchHead(_ t: TrackerRef, _ s: EntryValue?) -> String
    public static func oppName(_ s: EntryValue?) -> String
    public static func gameLocks(_ t: TrackerRef, count: Int = 0) -> GameLocks
    public static func scoreFieldOptions(_ rows: [FieldDraftRow]) -> [GameOption<String>]
    public static func draftResultMode(format: String?, resultMode: String?) -> String
    public static func restoreRoundOps(current: [GameRound], removed: GameRound?, index: Int?) -> [RoundRestoreOp]
}

// Model/GamePresets.swift
public struct GameConfigDraft: Sendable, Hashable { public var format: GameFormat; public var entryMode: GameEntryMode?; public var roundFields: [FieldDraftRow]; public var rollups: [RollupDef]; public var scoring: ScoringRule?; public var resultMode: GameResultMode }
public struct GameVariant: Sendable, Identifiable { public let id: String, label: String, blurb: String; public let config: @Sendable (_ makeId: () -> String) -> GameConfigDraft }
public struct GameTemplate: Sendable, Identifiable { public let id: String, label: String, blurb: String; public let variants: [GameVariant]?; public let config: (@Sendable (_ makeId: () -> String) -> GameConfigDraft)? }
public enum GamePresets {
    public static let templates: [GameTemplate]
    public static func toDraftRoundFields(_ fields: [FieldDef], makeId: () -> String) -> [FieldDraftRow]
}
```

### 3.10 Journal

```swift
// Util/Journal.swift
public struct JournalItem: Sendable, Hashable, Identifiable { public var id: String; public var rkey: String?; public var date: String; public var time: String; public var title: String; public var text: String; public var choice: String; public var photos: [EntryImage]; public var entry: EntryRef; public var name: String }
public struct JournalDay: Sendable, Hashable { public var date: String; public var heading: String; public var items: [JournalItem] }
public struct JournalPage: Sendable, Hashable { public var days: [JournalDay]; public var shown: Int; public var total: Int; public var more: Bool }
public struct Journal: Sendable {
    public let cal: JSCalendar; public let words: DateWords; public let dates: Dates
    public init(cal: JSCalendar, locale: Locale)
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
    public static func photoName(_ img: EntryImage?, _ i: Int, _ n: Int) -> String
    public static func stepPhoto(_ i: Int, _ n: Int, _ dir: Int) -> Int
    public static func keptPhotos(_ e: EntryRef, removed: Set<Int>) -> [EntryImage]
    public static func photoRoom(_ kept: [EntryImage]) -> Int
    public static func imagesForEdit(_ e: EntryRef, removed: Set<Int>, uploaded: [EntryImage]) -> [EntryImage]?
    public static func composerBlocker(kind: String, text: String, choice: String) -> String
    public static func choiceOptions(_ vocabulary: [String], current: String) -> [String]
    public static func deleteEntryWords(title: String, photoCount: Int) -> (title: String, text: String)
    public static func deleteEntryWords(_ item: JournalItem) -> (title: String, text: String)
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
    public static func isValidCheckinId(_ id: String?) -> Bool         // 00 §5: the free isValidCheckinId(_:) of Util/RecordKeys.swift
    public static func normalizeSchedule(_ s: CheckinSchedule?) -> NormalizedSchedule
    public func runsOn(_ c: CheckinDef, _ day: String) -> Bool
    public func isPaused(_ c: CheckinDef?, now: Date?, pausedUntil: String? = nil) -> Bool   // Date.parse of pausedUntil reads the zone
    public static func randomMinutes(id: String, date: String, count: Int?, window: CheckinWindow?) -> [Int]
    // records
    public static func occurrenceRkey(_ id: String?, _ date: String?, _ n: Int?) -> String?   // 00 §5: the free occurrenceRkey(checkinId:date:n:)
    public static func parseOccurrenceRkey(_ rkey: String?) -> (id: String, date: String, n: Int)?   // the day checked with no zone; readOccurrence asks isDay in cal's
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
    func queueFor(_ c: CheckinDef?, occurrence: OccurrenceRecord?, trackers: [String: TrackerRef], entriesByTracker: [String: [EntryRef]], later: [String], day: String?, healthDevice: HealthDeviceState?) -> [QueueItem]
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

A tracker that logs itself is never asked (00 C-8; 25 §11.1, I-16): the
queue reads the web's `hasConnection` as `Connections.logsItself(_:device:)`,
which also needs this device's Health entry, since a sensitive link is in no
record. So `queueFor` and `progressFor` (each overload) take a trailing
`healthDevice: HealthDeviceState?` with no default (K2.10b), and pass
`healthDevice?.trackers[tracker.uri]`; the callers pass theirs on: 05's
`HomeModel`, `BoardGroups.checkinGroups`, and `CheckinFlow.sequenceFor` and
`resolveOccurrence`, each with a trailing `healthDevice: HealthDeviceState?`
of its own. `FlowContext` carries no Health state.

```swift
// Util/Checkin/CheckinFlow.swift
public enum CardKind: String, Sendable, CaseIterable { case rating, amount, count, yesno, note, choice, workout, time, game, project }
public struct RatingOption: Sendable, Hashable { public var value: Int; public var label: String }
public struct QuickPick: Sendable, Hashable { public var value: Double; public var label: String; public var sub: String? }
public struct WeekSeries: Sendable, Hashable { public var labels: [String]; public var longLabels: [String]; public var values: [Double?]; public var todayIndex: Int; public var todayEmpty: Bool; public var beforeWord: String }
public struct AnswerReading: Sendable, Hashable { public var strip: String; public var value: String; public var extra: String? }
public enum AnswerStatus: String, Sendable { case answered, skipped, logged, later, ask }
public struct AnswerInput: Sendable { public var status: AnswerStatus = .answered; public var entries: [EntryRef] = []; public var allEntries: [EntryRef] = []
    public var previous: (date: String, rows: [EntryRef])?; public var running: Bool = false; public var date: String?; public var today: String? }
public struct SequenceItem: Sendable, Hashable { public var uri: String; public var tracker: TrackerRef; public var status: QueueStatus; public var later: Bool }
public enum FlowAction: Sendable, Hashable {
    case resume(rkey: String?, date: String, n: Int)
    case start(date: String, n: Int)
    case summary(rkey: String?, date: String)
    case none(next: Date?, logged: Bool)
}
public struct PrivacySentence: Sendable, Hashable { public var kind: String; public var text: String }   // "public" | "off-profile"
public struct StreakWordsResult: Sendable, Hashable { public var value: String; public var rule: String }
public struct SessionRow: Sendable, Hashable, Identifiable { public var id: String; public var name: String; public var detail: String; public var entry: EntryRef }
public struct RowEdit: Sendable, Hashable { public var entry: EntryRef; public var fields: [FieldValue] }
public struct RowChanges: Sendable, Hashable { public var keep: [EntryRef]; public var edit: [RowEdit]; public var add: [[FieldValue]]; public var remove: [EntryRef] }
public struct FlowContext: Sendable {
    public var device: CheckinDevice?; public var records: [OccurrenceRecord]; public var trackers: [TrackerRef]
    public var entriesByTracker: [String: [EntryRef]]; public var laterFor: @Sendable (String, String) -> [String]
    public var pausedUntil: String?; public var pauses: [PauseStretch]?
}
public struct CheckinFlow: Sendable {
    public let model: CheckinModel; public let words: DateWords; public let locale: Locale
    public init(cal: JSCalendar, locale: Locale)
    public static let appendingKinds: [CardKind] = [.note, .choice, .workout, .time]
    public static func cardKind(_ t: TrackerRef) -> CardKind
    public static func vocabulary(_ t: TrackerRef) -> [String]
    public static func categories(_ t: TrackerRef) -> [String]
    public static func ratingOptions(_ t: TrackerRef) -> [RatingOption]
    public func ratingWord(_ t: TrackerRef, _ value: Double) -> String
    public static func isWorkout(_ t: TrackerRef) -> Bool
    public static func question(_ t: TrackerRef, kind: CardKind? = nil, day: String? = nil) -> String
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
    public func claimedOn(_ records: [OccurrenceRecord], checkinId: String, date: String, except: String? = nil) -> [String]
    public func sessionTimes(date: String, seconds: Double, now: Date, startedAt: String? = nil) -> (startedAt: Date, endedAt: Date)?
    public static func realValue(_ t: TrackerRef?, _ e: EntryRef?) -> Double?
    public static func step(_ t: TrackerRef) -> Double
    public static func weeklySumGoal(_ t: TrackerRef) -> Double?            // the REAL target
    public static func dailyTarget(_ t: TrackerRef) -> Double?
    public func weekSum(_ t: TrackerRef, _ e: [EntryRef], date: String, excludeDate: String? = nil) -> Double
    public func amountPicks(_ t: TrackerRef, _ e: [EntryRef], date: String) -> [QuickPick]
    public func countPicks(_ t: TrackerRef) -> [QuickPick]
    public func amountStart(_ t: TrackerRef, _ e: [EntryRef], date: String) -> Double
    public func rowDetail(_ fields: [FieldDef], _ e: EntryRef?, skipKey: String? = nil) -> String
    public func sessionRows(_ t: TrackerRef, _ e: [EntryRef]) -> [SessionRow]
    public static func lastSessionBefore(_ e: [EntryRef], date: String, exclude: [String] = []) -> (date: String, rows: [EntryRef])?
    public static func sameRows(_ a: [EntryRef], _ b: [EntryRef]) -> Bool
    public static func rowChanges(_ e: [EntryRef], rows: [[FieldValue]]) -> RowChanges
    public func cardMeta(_ t: TrackerRef, kind: CardKind, entries: [EntryRef], date: String) -> String?
    public func runOfDays(_ e: [EntryRef], date: String) -> Int
    public func weekSeries(_ t: TrackerRef, _ e: [EntryRef], date: String, today: String? = nil) -> WeekSeries
    public static func lastNoteBefore(_ e: [EntryRef], date: String) -> (text: String, date: String)?
    public func noteTitle(_ noteDate: String?, date: String) -> String
    public func ratingWeekNote(_ t: TrackerRef, _ s: WeekSeries) -> String?
    public func answerReading(_ t: TrackerRef, kind: CardKind, answer: AnswerInput) -> AnswerReading
    public func sequenceFor(_ c: CheckinDef, occurrence: OccurrenceRecord?, trackers: [TrackerRef], entriesByTracker: [String: [EntryRef]], later: [String], day: String?, checkinOrder: Bool = false, healthDevice: HealthDeviceState?) -> [SequenceItem]
    public func resolveOccurrence(_ c: CheckinDef?, now: Date, ctx: FlowContext, healthDevice: HealthDeviceState?) -> FlowAction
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
    public static func merge(local: JSONObject?, server: JSONObject?, base: JSONObject?, cal: JSCalendar) -> JSONObject?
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
    public init(/* every field, defaulted to the JS's `{}`: no name, no trackers, kind "" */)
    public func with(_ patch: DraftSlotPatch) -> CheckinDraft            // { ...d, ...patch }
}
public struct DraftSlotPatch: Sendable, Hashable { public var times: [String]; public var spare: [Bool]; public var timesCount: Int? }
public struct DeviceFromDraft: Sendable, Hashable { public var touches: Bool; public var times: [String]?; public var window: CheckinWindow? }  // {} → touches false
public struct CheckinRow: Sendable, Hashable { public var id: String?; public var title: String; public var subtitle: String; public var paused: Bool; public var count: Int }
public enum ChoiceBlock: String, Sendable { case space, connected }
public struct SetupWeekday: Sendable, Hashable, Identifiable { public var value: Int; public var short: String; public var long: String }
public struct SetupKind: Sendable, Hashable, Identifiable { public var value: ScheduleKind; public var title: String; public var description: String }
public struct TrackerChoice: Sendable, Hashable, Identifiable { public var uri: String; public var name: String; public var color: String; public var included: Bool; public var blocked: ChoiceBlock?; public var archived: Bool; public var connected: Bool; public var why: String }
public struct OrderRow: Sendable, Hashable, Identifiable { public var uri: String; public var tracker: TrackerRef; public var name: String; public var color: String; public var archived: Bool; public var connected: Bool; public var asked: Bool; public var why: String }
public struct PauseState: Sendable, Hashable { public var paused: Bool; public var until: Date? }
public typealias DraftErrors = [String: String]          // keys from ERROR_ORDER
public struct CheckinSetup: Sendable {
    public let cal: JSCalendar; public let words: DateWords
    public init(cal: JSCalendar, locale: Locale)
    public static let weekdays: [SetupWeekday]; public static let allDays = [1, 2, 3, 4, 5, 6, 7]
    public static let setupKinds: [SetupKind]
    public static let privacyLine: String; public static let nameMax = 64, maxTimes = 24, maxCheckins = 32, maxCheckinTrackers = 64
    public static let errorOrder = ["name", "trackers", "times", "days", "window"]
    public static func howMany(_ n: JSONValue?) -> String;  public static func howMany(_ n: Int) -> String
    public static func joinWords(_ l: [String?]) -> String
    public static func cleanClock(_ t: String?) -> String?
    public static func cleanTimes(_ l: [String?]) -> [String]
    public static func cleanDays(_ l: [JSONValue]) -> [Int];  public static func cleanDays(_ l: [Int]) -> [Int]   // a draft's days
    public static func daysPhrase(_ days: [JSONValue]?) -> DaysPhrase;  public static func daysPhrase(_ days: [Int]) -> DaysPhrase
    public static func windowOf(_ d: CheckinDevice?) -> CheckinWindow
    public static func scheduleWords(_ c: CheckinDef?, device: CheckinDevice?) -> String
    public static func trackerCount(_ n: Int) -> String
    // A tracker that logs itself (00 C-8) is never asked: these read `Connections.logsItself`, with
    // `healthDevice?.trackers[uri]`, where the JS reads `hasConnection` (no default: a sensitive link is on the device only).
    public static func canAsk(_ t: TrackerRef?, healthDevice: HealthDeviceState?) -> Bool
    public static func askedTrackers(_ c: CheckinDef?, _ byUri: [String: TrackerRef], healthDevice: HealthDeviceState?) -> [TrackerRef]
    public static func checkinName(_ c: CheckinDef?) -> String
    public static func checkinRow(_ c: CheckinDef, device: CheckinDevice?, byUri: [String: TrackerRef]?, healthDevice: HealthDeviceState?) -> CheckinRow
    public func dayAfter(_ now: Date, _ n: Int = 1) -> String
    public func pauseEnd(for dayKey: String?) -> Date?
    public func untilWords(_ until: Date?, now: Date?) -> String
    public func pauseState(_ config: CheckinsValue?, now: Date?) -> PauseState   // Date.parse of pausedUntil reads the zone
    public static func suggestTime(_ taken: [String]) -> String
    public static func suggestName(_ used: [String], time: String) -> String
    public static func draftFrom(_ c: CheckinDef?, device: CheckinDevice?, suggest: String = "20:30") -> CheckinDraft
    public static func addTimeSlot(_ d: CheckinDraft) -> DraftSlotPatch?
    public static func removeTimeSlot(_ d: CheckinDraft, at i: Int) -> DraftSlotPatch?
    public static func timesNote(_ d: CheckinDraft) -> String
    public static func scheduleFromDraft(_ d: CheckinDraft) -> CheckinSchedule
    public static func deviceFromDraft(_ d: CheckinDraft) -> DeviceFromDraft
    public static func promptChanges(_ d: CheckinDraft, _ byUri: [String: TrackerRef]) -> [(tracker: TrackerRef, prompt: String)]
    public static func draftKey(_ d: CheckinDraft?) -> String                 // the JS's own JSON text (its key order)
    public static func isDirty(_ d: CheckinDraft?, initial: CheckinDraft?, _ byUri: [String: TrackerRef]) -> Bool
    public static func savedTrackerUris(_ l: [String]) -> [String]
    public static func validateDraft(_ d: CheckinDraft, asked: Int? = nil, missing: Int = 0, nameHint: String = "Evening") -> DraftErrors
    public static func windowCrossesMidnight(_ w: CheckinWindow?) -> Bool
    public static func notAskedWhy(_ t: TrackerRef?, healthDevice: HealthDeviceState?) -> String
    public static func trackerChoices(_ t: [TrackerRef], included: [String], healthDevice: HealthDeviceState?) -> [TrackerChoice]
    public static func orderRows(_ list: [String], _ byUri: [String: TrackerRef], healthDevice: HealthDeviceState?) -> [OrderRow]
    public static func trackerCounts(_ list: [String], _ byUri: [String: TrackerRef], healthDevice: HealthDeviceState?) -> (asked: Int, missing: Int)
    public static func toggleIn(_ list: [String], uri: String, on: Bool, _ byUri: [String: TrackerRef], healthDevice: HealthDeviceState?) -> [String]
    public static func moveIn(_ list: [String], uri: String, delta: Int, isShown: (String) -> Bool = { _ in true }) -> (list: [String], index: Int, total: Int)?
    public static func movedWords(_ name: String, delta: Int, index: Int, total: Int) -> String
}

// Util/Checkin/Reminders.swift
public enum ReminderEligibility: String, Sendable { case ok, kind, noTime = "no-time" }
public struct ReminderSchedule: Sendable, Hashable, Codable {
    // `kind` is the raw string the server stores ("times" | "random").
    public var checkinId: String; public var name: String; public var kind: String; public var count: Int; public var days: [Int]
    public var times: [String]; public var window: CheckinWindow?; public var timezone: String; public var paused: Bool; public var pausedUntil: String?
}
public struct ReminderRowInput: Sendable, Hashable { public var support: String?; public var eligibility: ReminderEligibility = .ok; public var config: String?
    public var permission: String?; public var online: Bool?; public var on: Bool = false; public var pending: Bool = false; public var busy: String?; public var endsOnSave: Bool = false
    public init(/* every field, with these defaults */) }
public struct ReminderRow: Sendable, Hashable { public var state: String; public var checked: Bool; public var disabled: Bool; public var description: String; public var showPrivacy: Bool }
public enum Reminders {
    public static let kinds: [ScheduleKind] = [.times, .random]
    public static let label = "Remind me on this device"
    public static let copy: [String: String]                 // REMINDER_COPY
    public static let privacyLineReminding: String
    public static func eligibility(_ c: CheckinDef?, device: CheckinDevice?) -> ReminderEligibility
    public static func schedule(_ c: CheckinDef?, device: CheckinDevice?, timezone: String?, pausedUntil: String? = nil) -> ReminderSchedule?
    public static func fingerprint(_ s: ReminderSchedule?) -> String
    public static func sameMoments(_ a: ReminderSchedule?, _ b: ReminderSchedule?) -> Bool
    public static func privacy(kind: ScheduleKind?) -> String
    public static func deviceReminds(_ settings: [String: CheckinDevice]) -> Bool
    public static func row(_ i: ReminderRowInput) -> ReminderRow
    // backend/lib/push-schedule.js twins the native planner needs (2.5.1)
    public static let staleSeconds: TimeInterval = 30 * 60
    public static func notificationTitle(_ name: String?) -> String           // reminderText(name).title
    public static func notificationThread(_ checkinId: String) -> String      // "checkin-<id>" (the web tag)
    public static func deepLink(_ checkinId: String) -> String                // "/check-in/" + percent-encoded id
    public static func isPausedAt(paused: Bool, pausedUntil: String?, at: Date, cal: JSCalendar) -> Bool   // Date.parse reads the zone
}
```

`isIosLike` and `pushSupportFrom` are not ported (web only); the app maps
`UNAuthorizationStatus` into `ReminderRowInput` (section 2.5). The plan of
local notifications is 03's `LocalReminderPlanner` (00 C-12: a one-shot
`UNCalendarNotificationTrigger` per moment, horizon 7 days, at most 60
pending, identifier `checkin.{id}.{date}.{n}`, `userInfo` the web payload
with `url`, re-planned on C-12's triggers), and handing it to
`UNUserNotificationCenter` is the app's `ReminderCenter`; neither is here.

---

## 4. Port order and dependencies

| Step | Swift files | Depends on (this spec) | Depends on (other specs) |
|---|---|---|---|
| 1 | `JSCalendar`, `DayValue` | | 01-model `LocalDay`, `JSDate`, lenses |
| 2 | `JSFormat`, `DateWords` | 1 | 01-model `jsNumberString`, `jsToFixed`, `jsRound` |
| 3 | `Duration`, `NumMath`, `Labels`, `Schemes` | 2 | 01-model `PaletteScheme` |
| 4 | `Dates` | 1, 2 | |
| 5 | `Metrics` | 1 | 01-model `Goal`, `Cadence`, `TrackerRef` |
| 6 | `Rollup` | | |
| 7 | `Analytics`, `GameAnalytics` | 1, 2, 5 (shapes), 6 | 01-model `EntryRef`, `FieldValue`, `GameRound`, `ScoringRule`, `Scale` |
| 8 | `GoalEngine` | 3, 5, 7 | 01-model `Kinds` (`substrateOf`, `goalOf`) |
| 9 | `Pace`, `GoalText` | 2, 3, 4, 8 | kinds `goalsForInput`; trackerSettings helpers (inlined, 2.10.5) |
| 10 | `GoalForm` | 3, 4 | kinds `REACH_AGG_FOR_INPUT`, `GOALS_FOR_INPUT` |
| 11 | `Project`, `ProjectSteps`, `Completions` | 4, 5, 8, 9 | `spaceUri.spaceOfUri`, `trackerPage.goalRowWords`, `trackerDraft.clampText` (= `JSText.clampText`, 00 §3.10) |
| 12 | `Readings` | 2, 3, 4, 5, 7, 8, 11 | `kept.paceFor/keptOnDate`, `connection.unitFor/hasConnection`, feed `FeedItem` |
| 13 | `Leveling`, `LevelText` | 3, 5, 7 | |
| 14 | `ClockMemory`, `TimeTracking`, `TimeEntry` | 4, 7 | 02-store `KeyValueStore`, `RunningClock`; `trackerDraft.clampCategory` |
| 15 | `Dataset` | 2, 4, 6 | 01-model `generateTid` |
| 16 | `Cricket`, `Game`, `GameScorecard`, `GamePresets` | 2, 7, 15 | |
| 17 | `Journal` | 4 | 01-model `EntryImage` |
| 18 | `CheckinModel`, `CheckinQueue`, `CheckinStreak` | 1 | 01-model `CheckinDef`, `CheckinSchedule`, `PauseStretch`, `OccurrenceRef`; `spaceUri.isSpaceUri`, `connection.hasConnection` |
| 19 | `CheckinFlowMerge` | | |
| 20 | `CheckinFlow` | 2, 3, 15, 18, 12 (`fmtReal`/`fmtShort`) | |
| 21 | `CheckinSetup`, `Reminders` | 18 | `trackerGlyph.colorIdOf` (= `TrackerLabels.colorIdOf`), `trackerPage.sourceName` |

Steps 1 to 4 gate everything else. 6, 15-17 and 18-19 are independent of the
goal stack and can be built in parallel with 8-13. The store (02-store) needs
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
`{ uri: 'at://did:plc:test/to.atpota.tracker.checkin/<rkey>', rkey, value: { checkin, date, n, answered, skipped, startedAt, createdAt, finishedAt? } }`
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

### 5.2 Check-in model (`CheckinModelTests`, from `check-checkin.mjs`)

Fixtures (inline in the bench; port them as Swift builders):

- Trackers (`at://did:plc:test/to.atpota.tracker.<substrate>/<rkey>`, all
  `visibility: 'public'` unless noted): `water` number counter glasses scale 0
  goal `{ reach, latest, 8, cadence daily }`; `stretch` number toggle goal
  `{ streak, daily }`; `mood` number rating 1..5, unlisted, prompt `How was
  today, overall?`; `run` number value km scale 1 prompt `How far did you
  run?`; `strength` dataset form (fields exercise text, weight number kg scale
  1); `garden` list note; `meditate` number toggle; `weight` number value kg
  scale 1; `reading` time clock categories Fiction, Non-fiction; `old` number
  toggle archived; `steps` number with `connection: { collection: 'app.bsky.feed.post' }`;
  `secret` a space tracker (`uri` in `at://did:plc:test/space/to.atpota.tracker.space.personal/self/...`).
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

**Rkeys:**

| Call | Expected |
|---|---|
| `occurrenceRkey('evening','2026-10-18',1)` | `'evening-2026-10-18-1'` |
| `occurrenceRkey('weekend-review','2026-10-17',12)` | `'weekend-review-2026-10-17-12'` |
| `parseOccurrenceRkey('a-2026-10-18-2026-10-18-1')` | `{ id: 'a-2026-10-18', date: '2026-10-18', n: 1 }` |
| `parseOccurrenceRkey('x-1-2026-01-01-9')` | `{ id: 'x-1', date: '2026-01-01', n: 9 }` |
| `parseOccurrenceRkey('abc--2026-10-18-3')` | `{ id: 'abc-', ... n: 3 }` |
| `parseOccurrenceRkey('3kp2abcdefghi-2026-10-18-99')` | `{ id: '3kp2abcdefghi', n: 99 }` |
| `occurrenceRkey('a'*31 + 'z', '2026-10-18', 99).count` | 46, and round-trips |
| `occurrenceRkey` with id `'a'*33`, `'Evening'`, `'-evening'`, `'my_id'`, `''`, nil; date `'2026-02-30'`, `'2026-1-5'`; n 0, 100, 1.5, `'1'` | nil each |
| `parseOccurrenceRkey` of `'evening-2026-10-18-01'`, `'-0'`, `'-100'`, `'evening-2026-10-18'`, `'evening'`, `'Evening-2026-10-18-1'`, `'evening-2026-02-30-1'`, `'-2026-10-18-1'`, `'evening-2026-10-18-1x'`, `' evening-2026-10-18-1'`, `''` | nil each |
| 10 ids × 5 dates (incl. `2028-02-29`) × n ∈ {1,2,9,10,42,99} | build then parse round-trips; every rkey matches `^[A-Za-z0-9._:~-]{1,512}$` |
| `isValidCheckinId('a'*32)` / `('a'*33)` / `('A')` / `('a b')` | true / false / false / false |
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
| `occurrencesFor(moodLive, nil | {window:{start:'nope'}} | {from:'09:00',to:'09:00'}, TODAY)` | the same three moments as the default |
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
| `sessionRows(strength, rows)`, `rows` a row naming only `Squat` then Thursday's two | `[('Squat',''), ('Squat','5 × 5 · 80 kg'), ('Bench','5 × 5 · 55 kg')]`, ids = rkeys |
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

### 5.5 Occurrence merge (`CheckinFlowMergeTests`)

`T(k)` = `at://did:example/to.atpota.tracker.number/<k>`, `E(k)` = `.../entry/<k>`.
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
| phone entries e0..e39, desktop entries e30..e69 | 64 entries |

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
| `PRIVACY_LINE` | one sentence; contains `look up`, `said no to`, `on this device`; none of `—`, `!`, private, encrypt, remind, public, off your profile |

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
| `deviceReminds({checkins: {evening: {remind: true}}})` / none / `{}` / nil | true / false / false / false |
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
| `parseRollupExpr('reps * weight')` | `op('*', var reps, var weight)` |
| `parseRollupExpr('-(reps + 2) / 2 - -3 * +.5')` | `op('-', op('/', neg(op('+', reps, 2)), 2), op('*', neg(3), 0.5))` |
| eval `reps * weight` {5, 80}; `-(reps + 2) / 2` {5}; `a / b` {3, 0}; `a / b + 1` {3}; `2 + 3 * 4 - 6 / 3`; `(2 + 3) * (4 - 6) / 3`; `1 - 2 - 3`; `8 / 2 / 2`; `.5 + 1.25`; `x` with x `'7'` | 400; -3.5; 0; 1; 12; -3.3333333333333335; -4; 2; 1.75; 7 |
| parse errors (fieldKeys `[reps, weight]`): `'reps *'`, `''`, `'1..2'`, `'1.'`, `'a $ b'`, `'(1 + 2'`, `'1 + 2)'`, `'foo'`, `'1 2'`, `'()'` | `Unexpected end of expression`, `Unexpected end of expression`, `Invalid number "1..2"`, `Invalid number "1."`, `Unexpected character "$"`, `Expected ")"`, `Unexpected trailing input`, `Unknown field "foo"`, `Unexpected trailing input`, `Unexpected token` |
| `parseRollupExpr('- -1')` | `neg(neg(num 1))` |
| match rounds (140 vs 100), (161 vs 120): totals sum / last / mean / count | mine 301 / 161 / 150.5 / 2; opp 220 / 120 / 110 / 2 |
| `deriveGameResult(match, {key s})`, `direction low`, one-sided match | win, loss, nil |
| `winLossRecord(win, draw, win, 'x')` | `[(win, 2, 0.6666666666666666), (draw, 1, 0.3333333333333333)]` |
| `headToHead(' Sam ' win ended, Ada loss ended, Sam draw (result only), Bo (unfinished), win no opponent)` | `[(Sam, 1 win, 1 draw, 2 games), ('', 1 win, 1 game), (Ada, 1 loss, 1 game)]` |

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
| `pickerBounds(water)` | target 8, value 3, logged, step 1 |
| `pickerBounds(run)` | target 29, min 0, max 150, step 2, logged false |
| `pickerBounds(run, ceiling 500)` | max 500 |
| `pickerBounds(weight, ceiling 5000)` / no ceiling | max 1200 / min 400, logged false |
| `pickerBounds(mood)` | `{rating, value 4, logged, 1, 5, step 1, target nil, scale 0}` |
| `typedStored('5.25 km', 2)`, `('', 1)`, `('abc', 0)` | 525, nil, nil |
| `nextCeiling(900, 600)`, `(500, 600)` | 1125, 0 |
| `numberWrite(run, 50)`, `(water, 5)`, `(weight, 700)` | `{50, add}`, `{2, add}`, `{700, set}` |
| `fmtReal(nil)`, `('x')` | `''` |
| `fmtReal`/`fmtShort`: (14.1, 1), (20, 1), (5.9, 1), (1250, 0), (0.1+0.2, 1), (71.4, 2), (2.345, 2), (1.005, 2), (19.999, 1), (1234.5, 1), (7, 3), (7, 4) | `14.1/14.1`, `20.0/20`, `5.9/5.9`, `1,250/1,250`, `0.3/0.3`, `71.40/71.4`, `2.35/2.35`, `1.00/1`, `20.0/20`, `1234.5/1234.5`, `7.000/7`, `7.000/7` |
| `itemReading(nil)` | `''` |
| no em dash and no `wk`/`sess` in any reading | |

### 5.12 Format, dates, duration, num, labels

| Call | Expected |
|---|---|
| `formatNum` 0, 1, 12, 1234.5678, 1250, -3.14159, 0.0004, 1e21, NaN, nil, 2.5, 100000 | `0`, `1`, `12`, `1,234.568`, `1,250`, `-3.142`, `0`, `1,000,000,000,000,000,000,000`, `0`, `0`, `2.5`, `100,000` |
| `formatNum` 1.0005, 2.0015, 1.0004999, 0.0005, -0.0005, -1.0005, 1234567.891, 0.1+0.2, 1e-7, -0 | `1.001`, `2.002`, `1`, `0.001`, `-0.001`, `-1.001`, `1,234,567.891`, `0.3`, `0`, `-0` |
| `formatNum(1234.5)` de-DE / fr-FR | `1.234,5` / `1 234,5` (U+202F) |
| `formatCompact` 1234.5678, 1250, 1e21, 100000, -3.14159 | `1.2k`, `1.3k`, `1000000000000B`, `100k`, `-3.142` |
| `formatReading(2000, 'ml')`, `('', 'ml')`, `(nil, '', '')` | `2,000 ml`, `—`, `''` |
| `pluralize(3, 'chart')` | `3 charts` |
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
| `elapsedSeconds(iso day 0 13:50, NOW2)` | 2520 |
| `armedClockTracker(trackers, running reading, nil)`; no running; + a second time tracker; that one as lastUri | reading; reading; nil; the second |
| `labelOf` `brick`, `' Slate '`, `'#3E6CA0'`, `'#888888'`, `{}`, `'grey'`, nil, `'moss'` | brick, slate, slate, nil, nil, nil, nil, moss |
| `labelOf` `#c0392b`, `#e67e22`, `#f1c40f`, `#27ae60`, `#8e44ad`, `#fff`, `#000`, `#a0522d`, `#abc`, `#7fff00`, `#ff00ff`, `#00ffff`, `#0000ff`, `Brick`, `' MOSS '`, `gray`, `#12345` | brick, kraft, mustard, slate, plum, nil, nil, brick, slate, moss, plum, slate, slate, brick, moss, nil, nil |
| `LABEL_IDS` | `[brick, slate, mustard, moss, plum, kraft]`; `labelName('plum')` Plum, `(nil)` None |

### 5.13 Leveling (`LevelingTests`, `LevelTextTests`, `SchemesTests`)

| Call | Expected |
|---|---|
| `cumulativeXpForLevel` 1, 2, 3, 4, 5, 10, 30 | 0, 100, 300, 600, 1000, 4500, 43500 |
| `levelForXp` 0, 1, 99, 100, 101, 299, 300, 599, 600, 4499, 4500, 4950, 5000, 12345, 999999, -5, junk | 1, 1, 1, 2, 2, 2, 3, 3, 4, 9, 10, 10, 10, 16, 141, 1, 1 |
| `levelProgress(0)` | `{1, 0, 0, 100, 0, 100, 100, 0}` (level, xp, floor, ceil, into, span, toNext, pct) |
| `levelProgress(150)` | `{2, 150, 100, 300, 50, 200, 150, 0.25}` |
| `levelProgress(12345)` | `{16, 12345, 12000, 13600, 345, 1600, 1255, 0.215625}` |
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
| `deriveLeveling({ ...previewFixture, now: 2026-10-18T20:20 London })` (check-you's state, `en-GB`) | `xp 4160`, `stats.bestStreak 13`, `stats.streakSum 18`, earned `firstSteps, onFire, centurion, collector, finisher, dedicated, competitor` |
| the same with `now: D(2027, 2, 1, 12)` | `xp 4160` (XP never reads the clock), `bestStreak 0`, `streakSum 0`, `onFire` not earned |
| the same with `now: Invalid Date` | the real clock (`bestStreak 13` with check-you's clock pinned at the fixture's moment) |
| `levelWords({9, 'Committed', {560, 900}})` | head `9 · Committed`, toNext `340 XP to 10`, left 340, pct 62 |
| `levelWords({7, 'Sapling', {240, 700}}).xp` | `240 of 700 XP to level 8` |
| `levelWords({1, '', {0, 100}}).head` | `1` |
| `levelWords({30, 'Legendary', {0, 0}})` | xp `''`, toNext `''`, pct 0 |
| `levelWords({12, 'Grove', {12500, 1200}})` | pct 100, left 0 |
| `levelWords({2, 'Sprout'})` | span 0 |
| `isSchemeUnlocked('sky')`, `('sunset', 2)`, `('sunset', 3)`, `('gold', 1, true)`, `('nope', 99)` | true, false, true, true, false |
| The preview fixture's local derivation (02-store / preview spec) | equals the AppView view's XP for the same records (`check-preview-social.mjs`: 4162 with the social variant) |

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
| deadline `'2026-10-31'` | `2026-10-31T00:00:00.000Z` (local midnight; 31 Oct is GMT in London); `'31/10/2026'` → no key |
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
| round trips (run goal; sum week current; mean month overall decrease; latest with deadline and start 10; reading; weekly ×3 80%; coffee limit; range 2..4 rating; list count 12) | `goalFromForm(goalFormFrom(g)) ≅ g` (trackerSettings.goalEquals) |
| a goal of another kind | the form starts fresh (frequency daily) |
| `reachAggFor(number, rating)`, `(list, note)`, `(number, x)` | `[latest, mean]`, `[count]`, `[latest, sum, mean]` |
| `defaultAgg(number, rating, bounds)`, `(number, value)`, `(time, clock)` | mean, latest, sum |
| `goalKindsFor(project)`, `(list, note)` | `[]`, `none,streak,reach` |
| `resolveBinding({field weight}, fields)`; count; `{}` | `{field, weight, 1, kg}`; `{count, nil, 0, rows}`; nil |
| `bindingOptions(fields + toggle ok, rollups, reach)` ids | `count::, field:reps, field:weight, field:ok, rollup:volume`; a limit's first is `field:reps` |
| `bindingId({count})`, `({rollup volume})`, nil | `count::`, `rollup:volume`, `''` |
| `goalContext(dataset reach scale 3, binding field weight 1 kg)` | needsBinding, scale 1, unit kg, basis field, bindKey weight; signature `reach|field|weight|1` |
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
| `goalWords(run, {reach latest 650 decrease deadline})` | `Down to 65 km · latest · by Oct 31` (en-US `shortDate`) |
| `paceWords(run, {reach sum week 200})` | `2.9 km a day` |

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
| `daysBetween`, `targetPace` | as 2.15 (no bench; add a straight-line case: start 0, target 100, 10 days, 5 elapsed, current 40 → expectedToday 50, requiredRate 10, onPace false, projectedFinishValue 80, delta -10) |

### 5.16 Dataset (`DatasetTests`)

| Call | Expected |
|---|---|
| `draftToFields(strength fields, {lift ' Squat ', reps '5', weight '82.5'})` | `[{lift, text Squat}, {reps, value 5}, {weight, value 825}]`, no top-level value |
| `missingRequired(fields, {lift Chin-up, reps 8, weight ''})` | `[{weight, Weight}]`; a complete row → `[]`; a required toggle → `[]` |
| `rowRollup(chin-up row (no weight), volume ast)` | nil |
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
| `stepsModel(PROJECT, {[RUN], {RUN: []}})` | ids `a,b,c,d`; states `done, todo, linked, broken`; notes match `Done (13 Jul|Jul 13)`, `Due (27 Oct|Oct 27)`, `Linked to Run…`, contains `gone`; `stepsMeta` `1 of 4` |
| `finishByWords(PROJECT, NOW)` | matches `^(28 Nov|Nov 28) · 6 weeks left$`; none → `Not set` |
| `paceLine(PROJECT, ctx, NOW)` | `Behind the pace for (28 Nov|Nov 28).`; without startDate `''` |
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
5. **`findSessionConflicts` order.** JS iterates `entriesByTracker` in
   insertion order; Swift dictionaries are unordered. This spec sorts by
   tracker URI; confirm no screen depends on the store's insertion order
   (the conflicts toast shows the first).
6. **`targetCurrentScaled` with string values.** JS `e.value?.value || 0`
   would concatenate a string `value`; the web never writes one. Swift treats
   any non-number as absent (0). Accept.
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
  JS first-seen `startedAt` order inside a tracker.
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
- 2.14.4 `deriveStats`: reads `state.now` (a valid Date, else the real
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

---

## Build corrections

- 2026-11-22, §2.0.2 (`formatNum` step 4): "group the integer part in threes" is wrong for the locales where JS does not: `(1234).toLocaleString('es-ES')` is `1234`, `(1234567).toLocaleString('en-IN')` is `12,34,567`, and ar-EG writes its own digits. The digits and the rounding are still worked out by hand as steps 1 to 3 say; the locale's digits, separators, group sizes, minimum grouping digits and minus sign are read once per locale from Foundation's `IntegerFormatStyle` (ICU, as `Intl.NumberFormat` is), never from a `NumberFormatter`.
- 2026-11-22, §3.2 (`JSCalendar.make`): a year from 0 to 99 means 1900 + year, as `new Date(y, …)` does (Node: `new Date(99, 0, 1)` is 1999); `setFullYear` and a parsed day key take the year as written.
- 2026-11-22, §3.2 (`JSCalendar.startOfWeek`): "Monday 00:00" is the JS's `startOfDay` followed by `setDate`, which keeps the start of day's wall time: in a zone whose clocks skipped midnight on the day asked about (America/Santiago), the Monday reads 01:00, as `dates.js#weekWindow().start` does.
- 2026-11-22, §2.0.3 and §3.1 (`DateWords` on Linux): swift-corelibs-foundation's `DateFormatter` traps when its time zone's identifier is not a file under `/usr/share/zoneinfo` (`Asia/Katmandu`, ICU's spelling, on a machine that only has `Asia/Kathmandu`), although `TimeZone(identifier:)` accepts it. Tests name zones the machine has under that name.
- 2026-11-23, §2.0.3 (`DateWords`, 2d fixer round 1): the formatter's `gregorianStartDate` is moved back. Unit 2a found and fixed the same thing in its own review round (the entry below), and where the two met its constant is the one kept: -(2^53) ms, not the first JS date this entry first set. Without it a day before 15 October 1582 was worded by the Julian count (`1000-01-01`: `Wednesday, December 27`; `1582-10-14`: `Thursday, October 4`), where Node words the Gregorian day (`Wednesday, January 1`; `Thursday, October 14`). Found through 06's `Notifications.groupByDay`; equal to Node on about 3,650 such days in each of 25 locales (a scratch run; spacing aside in ja and zh), th-TH and fa-IR among them, whose calendars are not the Gregorian one.
- 2026-11-22, §2.0.3 and §3.2 (`DateTemplate.hourMinute`, K1.1 fixer round 1): the template `jmm` alone pads the hour in 24-hour locales (`09:05` in en-GB, de-DE, fr-FR; `09.05` in da-DK), where JS `hour: 'numeric'` writes `9:05` and `0:00` (Node 22). The table pinned 20:20 only. The hour field of the localized pattern is now cut to one letter.
- 2026-11-22, §2.0.3 and §3.2 (`DateTemplate`, K1.1 fixer round 1): two cases added, `weekdayMonthDayYearShort` (`EEEMMMdy`; 05 §2.0.5's `yEEEdMMM`, the same fields) and `monthDayYearShort` (`MMMdy`, 06 §2.0.3). The enum is closed and `DateWords.string` takes nothing else, so the items that port `youSettings.js#shortDay` and `challengeView.js#fmtDate` would each have needed a second formatter path.
- 2026-11-22, §2.0.1 (`addingDays`, `addingMonths`, `addingYears`, K1.1 fixer round 1): the sum with `n` is made in `Double`. As `Int` it trapped for an `n` near `Int.max`, and `n` is record data (a goal's `rollingWindowDays`, a chart's `rangeDays`). JS answers an Invalid Date there, which compares false with everything; Swift stops at ±8.64e15 ms, so a JS loop that ends by running off the range must be ended another way.
- 2026-11-23, §2.12.4 (`snapToStep`, unit 2a): the example `snapToStep(-2.5, 1)` → -2 is the rounding before the clamp; with the default range 0...100 the JS answers 0 (Node). The example now names a range that holds -2.
- 2026-11-23, §2.12.4 (`initials`, unit 2a): taking `Character`s differs from the JS for a letter written with a combining mark too, not only for astral characters (`'e\u0301a'` is `É` in JS, two units, and `ÉA` in Swift).
- 2026-11-23, §2.12.1 (unit 2a): added what the JS answers for a day key that is no day (`dayName` `'undefined NaN'`, `plusDays` `'NaN-NaN-NaN'`, `weekdayName` `undefined`), which the port keeps (`""` for `undefined`), and that `groupByDay` throws in JS for a `date` of `constructor` or `__proto__`. Measured with Node; the section was silent.
- 2026-11-23, §2.13 (`labelOf` of a tracker, unit 2a; K1.4's debt): `String(raw)` means a `color` that is not a string answers as its text (K1.4 measured slate for `{ value: { color: 123456 } }`: `"123456"` is six hex digits). The Swift overload reads the raw value through `jsString`, since the typed `color` lens reads nil there.
- 2026-11-23, §3.3 (unit 2a): `Dates` gets `init(cal:locale:)` (the listing had no initializer, and `words` must be in `cal`'s zone) and `weekdayName(_ d: Date)` (the JS takes a Date too); `DayBlock` is `Hashable`; `hmsToSeconds` says what it answers where the JS double is no `Int`. §3.7: `ColorSchemes.ids` added for `SCHEME_IDS`.
- 2026-11-23, §2.0.3 (`DateWords`, unit 2a fixer round 1): every formatter gets `gregorianStartDate` at -(2^53) ms. Left as ICU makes it, a `DateFormatter` words a day before 15 October 1582 in the Julian calendar (`shortDate('1500-03-01')` read `Feb 20`; Node says `Mar 1`, and `dayName` said the 1st), where V8 moves ICU's change to the start of time. Measured on Linux in en_US, en_GB, de_DE and ja_JP back to the first JS date; th_TH and the Japanese calendar stay as they were, as in Node. Darwin's `DateFormatter` has the same property: the rows added to `DatesTests` and `JSFormatTests` confirm it on the first Mac run.
- 2026-11-23, §2.12.1 and §3.2 (unit 2a fixer round 1): said that V8 reads some day keys that are not `YYYY-MM-DD` (`2026`, `2026-10`, `+002026-10-18`, a key with a NUL after it) where the port reads none (01 §3.6), so `dayName('2026-10')` is `Thu 1` in JS and `undefined NaN` in Swift. The paragraph unit 2a added read as if the port kept every JS answer for a key that is no day. No code change.
- 2026-11-23, §3.3 (`TrackerLabels`, unit 2a fixer round 1): the two `String?` overloads are `@_disfavoredOverload`. With the tracker overloads beside them a bare `nil` fitted both and did not compile (`TrackerLabels.colorIdOf(nil)`: ambiguous use); it now reads as no tracker, which answers the same.
- 2026-11-23, §3.4 (`Metrics`, unit 2b): `init(cal:)` added; the `now:` of `forgivingStreak`, `lastNPeriods`, `lastNDays`, `heatmapDays`, `todayState` and `todayValueScaled` has no default (00 C-31 rules it; the listing still wrote `= Date()`), and the JS defaults `period = 'daily'`, `target = 1`, `ratePct = 100` are kept where the listing had dropped them.
- 2026-11-23, §2.7 (`habitStreak`, `forgivingStreak`, unit 2b): said what Swift answers where the JS never returns. A `target` below 1 counts as 1. A daily walk that reaches a day whose yesterday the zone skipped ends there: measured with Node in Pacific/Apia, `habitStreak([1 on 2011-12-31], 'daily', 1, 1 January 2012)` does not return (`setDate(getDate() - 1)` from the 31st is the 31st again). A bug of the web's, kept out of the port.
- 2026-11-23, §2.7 and §2.8.1 (unit 2b): added what the JS does with an Invalid Date, on which the sections were silent and the port follows: a date that is no day has the period key `NaN-NaN-NaN` (`periodData` tallies such entries as one period, `buckets` gathers them in one bar), and a window too long for a Date (`withinRange`, `entriesInScope`) drops every dated entry. Measured with Node.
- 2026-11-23, §3.4 (`Bucket.date`, unit 2b): `Date?`, was `Date`. `buckets` gives a bar for entries whose date is no day, and the JS's `date` there is an Invalid Date (`fillBuckets` reads it and answers `[]`); a `Date` could not say so.
- 2026-11-23, §3.4 (`Analytics`, unit 2b): `init(cal:locale:)` added (as `Dates` has); `sessionsForDay` is an instance method, was static (`Date.parse` of a `startedAt` with no offset reads the zone); `withinRange` has the `[DayValue]` overload the paragraph under the listing asks for; `fillBuckets` keeps the JS defaults; `SessionConflict` and its `Stop` are `Codable` (00 §3.16); `BucketPeriod` and `BucketAggregation` are `CaseIterable`.
- 2026-11-23, §2.8.1 (unit 2b): said where the port reads a record more narrowly than the JS (a `date`, `choice`, timestamp, `note` or `opponent` that is not a string is absent), that `sessionsForDay` leaves `endedAt` nil where the JS throws a RangeError, that `fillBuckets` repeats a bar over a skipped day as the JS does, when `calendarCells` answers none, and that `findSessionConflicts` orders trackers by the UTF-8 bytes of their URIs.
- 2026-11-23, §2.8.3 and §3.4 (`Rollup`, unit 2b): the Swift parser and evaluator, `vars` and `RollupAST`'s `==` and `hash(into:)` are loops with their own stack, with the JS's trees, messages and numbers (750 expressions in the fixture, 7 319 in a larger run), because recursion uses the thread's stack in proportion to what a record's `expr` nests, and a thread of an iPhone has 512 KB (measured in a debug build on Linux: a recursive `eval` of a tree 512 deep needed more than 256 KB, and the loops under 64 KB); `Rollup.maxDepth` (512) and `RollupParseError.tooDeep` added, since a tree is still freed by recursion; `'Empty expression'` is unreachable in the JS and is not thrown; a number token is read by `jsStringToNumber`, not `Double(_:)`.
- 2026-11-23, §2.8.1 (`dailyDurationTotals`, unit 2b): the day's running total is read through `|| 0` too, so a NaN total starts again from 0 (Node: `Infinity`, `-Infinity`, 7 on one day total 7, not NaN). The section gave the sum only; the port follows the JS.
- 2026-11-23, §3.5 (`GoalStatus`, `GoalEngine`, `GoalText`, `GoalFormModel`, unit 2b): each gets the `public init` 00 §3 asks of a type another module makes (`GoalStatus` a memberwise one with the defaults of the JS's `shape`); `GoalFormDraft`'s defaults every field to `""`, which every reader of the form treats as the JS's `undefined`; `GoalKindWords` is `Hashable`; `context(…)` keeps the JS defaults (`scale = 0`, `unit = ''`, `rating = null`, `binding = null`).
- 2026-11-23, §3.5 (`GoalText.runOut`, unit 2b): an instance method, was static. `new Date(targetDate)` reads a date with no offset as local time (`2026-10-25T12:00`), so the zone is needed, as it was for `Analytics.sessionsForDay`.
- 2026-11-23, §3.5 (`GoalText.goalWords`, unit 2b; reworded by its fixer round 1): two overloads, `goalWords(_:)` and `goalWords(_:goal:)` with a `Goal?`. The JS's second argument is optional (`goalWords(tracker)` reads the tracker's own goal, an explicit `null` is no goal), and the listing had no default. The unit first wrote one function with `goal: Goal?? = nil`; there a bare `nil` read the tracker's own goal while a `Goal?` variable holding nil read "no goal", so inlining a variable changed the answer. Now nil is the JS `null` however it is written.
- 2026-11-23, §3.5 (`GoalFormModel.goalFrom`, `targetSpan`, unit 2b): the comment "builds the raw object in JS key order" could not hold (`JSONObject` is a dictionary). Said what a figure past an `Int` is: the form's numbers are JS doubles (`targetValue: '1e30'` gives 1e31 at scale 1, `'Infinity'` gives Infinity, which JSON writes as `null`), so `goalFrom` holds a whole number an `Int` fits as `.int` and any other as the `.double` the JS holds, and `targetSpan`, which answers `Int`s, the nearest `Int`. A time target goes through `DurationText.hmsToSeconds`, which is `Int.max` past an `Int` (unit 2a).
- 2026-11-23, §3.8 and §2.15 (`Pace`, unit 2b): `init(cal:)` added, and overloads of `targetPace` and `projectPace` that take the record's ISO strings, because the JS does (`projectSteps.paceLine` hands `v.startDate` and `v.targetDate` over as they are) and text that is no date is not a missing date there: Node answers `{ hasPace: true, onPace: false, expectedPct: NaN }`, where a `Date?` could only say "no pace". §2.15 was silent on it. `targetPace(for:)` reads a date that is not a string as missing.
- 2026-11-23, §2.6.9 (new, unit 2b): listed where `GoalEngine` is narrower than `goals.js` or meets a JS quirk, each measured with Node: a number entry that holds no number, a dataset goal key that is not a string, a frequency looked up by its text (`['weekly']` prints `week` and counts by the day; `constructor` prints the function in JS), a `timesPerPeriod` past `Int`, and the `null` field the JS throws on.
- 2026-11-23, §2.10.4 (`fmtShort`, unit 2b): applied 00 I-28's default, which this section did not mention: zeros are stripped from a `toFixed` figure only. In en-US the JS and the port agree on every input (`formatNum` never ends in a zero after its point); in a locale that groups with a full stop the JS reads `1.000` as `1` and the port does not. Also said that the JS reads the record's raw `scale` twice in two ways (`fromStored` clamps it, `toFixed` takes `Math.min(scale, 3)` of `Number(scale)`), which the port keeps.
- 2026-11-23, §2.7 (`habitStreak`, `forgivingStreak`, unit 2b fixer round 1): the walk ends when a step back lands on the same period key, where it compared moments. The first step starts from `now`, which is no midnight, so on the day after a skipped one (Pacific/Apia and Pacific/Fakaofo 31 December 2011, Pacific/Kiritimati 1 January 1995, Pacific/Kwajalein 22 August 1993) at any hour past midnight the step back landed on that day's midnight, another moment with the same key, and the day was counted twice (a streak of 2 for one met day). The JS never returns there, so there is no web answer; the section already said the run ends with that day.
- 2026-11-23, §0 fact 15 (unit 2b fixer round 1): "a `now:` parameter with a default of `Date()`" and "`calendar: JSCalendar`" contradicted 00 C-31 and the code (no function of this spec defaults `now`, and the parameter is `cal:`). §3.4's listing was corrected when the unit was built; the fact it came from was not.
- 2026-11-23, §1.10, §3.1 and §3.4 (unit 2b fixer round 1): `dailyCountEntries`, the old name of `dailyItemCounts`, has no caller in `src`, `backend`, `api`, `mcp` or `scripts` and is not ported (`analytics.mjs` stops if the alias ever stops being `dailyItemCounts`); the inventory listed it and the listing left it out without saying so. §3.1's row for `Rollup.swift` named a `RollupParser` type that does not exist: the parser is `Rollup.parse`, beside `eval` and `vars`.
- 2026-11-23, §2.6.9, §2.15, §3.5 and §3.8 (`GoalStatus`, `TargetPace`, `ProjectPaceResult`, unit 2b fixer round 1): said which figures can be NaN and from which inputs, and the three types write `==` and `hash(into:)` out with NaN equal to NaN. With the synthesized ones a status or a pace holding NaN was not equal to itself (`s == s` false, `Set([s, s]).count` 2), which nothing on Linux observes and a SwiftUI `onChange(of:)` or `animation(value:)` would on every pass. `jsInt(saturating:)` (00 §3.10) is the reader for an `Int` of such a figure, since `Int(_:)` traps on NaN and on an infinity.
- 2026-11-23, §3.11 (`CheckinModel.isPaused`, unit 2f): an instance method with `pausedUntil` defaulting to nil, was static. `Date.parse` reads a `pausedUntil` with no offset as local time, so the model's zone is needed, as it was for `GoalText.runOut`.
- 2026-11-23, §3.11 (`OccurrenceMerge.merge`, unit 2f): takes `cal: JSCalendar`. `earliest` compares `startedAt`, `createdAt` and `finishedAt` through `Date.parse`, which reads a timestamp with no offset in the zone; 00 C-31 rules out reading the device's. The listing's `occurrenceRkey` and `isValidCheckinId` lines now say they are 00 §5's free functions.
- 2026-11-23, §3.1 (unit 2f fixer round 1): the row for `CheckinStreak.swift` named a `CheckinStreak` type that does not exist. The file declares `StreakResult`, and `streak` is an extension of `CheckinModel`.
- 2026-11-23, §2.1.5 and §3.11 (`parseOccurrenceRkey`, unit 2f fixer round 1): the static parse, like 00 §5's free `occurrenceRkey`, checks the date as a calendar day with no zone, where the JS's `isDay` reads it in the zone (Pacific/Apia: `parseOccurrenceRkey('a-2011-12-30-1')` is null in JS, a parse here). A static function has no zone; `readOccurrence`, `nextOccurrenceN` and the model's other readers ask `isDay` in `cal`'s, so their answers are the JS's.
- 2026-11-23, §3.11 (`queueFor`, `progressFor`, unit 2f fixer round 1): said that the queue reads "logs itself" as `hasConnection` until K2.10b, and that K2.10b adds a parameter with this device's Health entries to both (and to their callers), since `Connections.logsItself(_:device:)` needs the device's entry. Found in review: a tracker Apple Health fills in would be asked as a card until then.
- 2026-11-23, §3.7 (`LevelCurve`, `Leveling`, `LevelStats`, `LevelingInput`, `LevelingSummary`, `Badge`, `XPSource`, `LevelProgress`, unit 2c): `titles` is `[LevelTitle]`, the type §3.1 names (the listing had a tuple, which is not `Hashable`); `Leveling` gets `init(cal:)`, and every value type the `public init` 00 §3 asks of a type another module makes (`LevelStats` and `LevelingInput` default every count to 0, as the JS's `state = {}` does); `LevelStat` is `CaseIterable`. XP is an `Int` where the JS has a double: the two agree up to 2^53, and past it nothing traps (`cumulativeXp(forLevel:)` and `computeXp` stop at `Int.max`; an `Int` of XP reaches level 429,496,730).
- 2026-11-23, §3.7 (`LevelWords`, unit 2c): a second `make(_:locale:)` takes a `LevelingSummary`, since the JS takes the summary itself (`levelWords(levelingFromXp(xp))`, 06 §2.5) and every caller would otherwise unpack it.
- 2026-11-23, §2.14.4 (unit 2c): said what a member of `days` is (any truthy `date`, as a JS `Set` holds it), which keys are read by truthiness, and that Swift passes over what the JS throws on. The section said "the raw `v.date` string".
- 2026-11-23, §5.13 (unit 2c): two rows have no Swift form and are not in `LevelingTests`: `levelForXp('junk')` (the parameter is an `Int`, §2.14.2) and `deriveLeveling` with `now: Invalid Date` (a `Date` is always a moment, and the caller always hands one over, 00 C-31). The suite says so where each would stand.
- 2026-11-23, §3.8 (`DatasetSchema`, unit 2c): `init(cal:locale:)` added; the tuples are the named structs the note under the listing now lists; `fieldKeys` and `fieldScales` keep the JS defaults; `FieldDraftRow`, `RollupDraftRow`, `FieldTypeInfo` and `FieldRatingOption` are `Identifiable`; `HeadlineMeasure` has `key`, `label` and `unit` readers, which both of its cases hold; `lastSession` answers a `DatasetSession`. Added `static func cell(_:in:)`: a row's cell for a field, the last of its key, as `dataset.js` files a row's cells before it prints one and as `checkinFlow.js` and `trackerPage.js` do (`byKey[fv.key] = fv`), so their ports have one reader. §3.1's row for the file lists every type it holds.
- 2026-11-23, §2.17 (unit 2c): added what the JS does that the bullets left out (a row with no type is written `number` with no `scale`; `detailOf` does not floor the scale; a `null` rating bound is 0; of two cells with one key the later is read) and where `DatasetSchema` is narrower than the JS, each measured with Node. The section was silent on all of it.
- 2026-11-23, §3.10 (`Journal`, unit 2c): `init(cal:locale:)` added; `JournalItem` is `Identifiable`; `entryName`, `journalItem`, `keptPhotos`, `imagesForEdit` and `composerBlocker` keep the JS defaults; `photoName` takes an `EntryImage?` (the JS reads `img?.alt`); `deleteEntryWords(_:)` of a `JournalItem` added beside the one the listing has, since 13 §2.6 calls it with the item. §2.20 says where `Journal` is narrower than the JS.
- 2026-11-23, §3.9 (`CricketSide.points`, `CricketGrid.Side.points`, unit 2c games): `Double`, was `Int`. A cell's marks are a record's integer, so marks past the third times a face value can pass what an `Int` holds (a trap), and a cell of `"Infinity"` scores infinity; the JS holds a double. `Cricket.faceValue` answers `Double` too: it is `Number()` of the text after `n`, so `n2.5` is 2.5 in the JS (no target's key is).
- 2026-11-23, §3.9 (`Scorecard`, `GameModel`, unit 2c games): the tuple arrays (`results`, `resultModes`, `scoreFieldOptions`) are `GameOption<Value>`, a named `Hashable`, `Identifiable` struct, since a tuple is neither and the screens list them; `GameModel` and `Scorecard` get `init(locale:)`; `CricketGrid` is spelled out (`Marks`, `Row`, `Side`); `RoundRow` and `CricketGrid.Row` are `Identifiable`; `MatchTotals` writes `==` and `hash(into:)` with NaN equal to NaN (a total of `Infinity` and `-Infinity` cells is NaN); every value type has a `public init`; the JS defaults are kept (`resultModes(format: = "versus")`, `cricketGrid(pending: = [:])`, `pendingWords(_: = [:])`, `gameLocks(count: = 0)`); §3.1's rows name `EndResult` and `GameOption`.
- 2026-11-23, §3.9 and §2.19.2 (`GameModel.scoreScale`, unit 2c games): answers `Scale.clamp` of the column's `scale || 0`. The JS hands the raw value on (`'2'`, 2.5, 9), and every reader of it (`gameSessionTotal`, `deriveGameResult`, through `fromStored`) clamps it so; an `Int` cannot hold the raw value.
- 2026-11-23, §2.19.1 to §2.19.4 (unit 2c games): added what the JS does that the bullets left out (a round's place read as a number, a column with no scoring key matched by a keyless column, a unit that is no string, `RESULT_WORD` looked up by `String(r)`, a column's `type` compared as written, `recentOpponents` at a limit of 0, a figure past `Int` stored as a double) and where `Cricket`, `GameModel`, `Scorecard` and `GamePresets.toDraftRoundFields` are narrower than the JS, each measured with Node. The sections were silent on all of it.
- 2026-11-23, §3.1 (tests, unit 2c games): `GamePresets` has no suite of its own in 00 §4.6; its rows (04 §2.19.4, and `js-games-presets.json`) are in `GameScorecardTests`, beside `scoreFieldOptions`, which reads the same editor rows.
- 2026-11-23, §3.6, §3.8 (`ProjectModel`, `Completions`, `Readings`, unit 2g builder 1): `ProjectModel` takes a `LogSink` (00 §3.11, C-72), not a `warn` closure, with `init(engine:log:)` and `init(cal:log:)`; the warn-once set of `missingLinkCtx` is the model's own state behind a `Mutex`, shared by its copies (00 §6.2), so the app keeps one model. The JS defaults are kept (`trackers = []`, `entriesByTracker = [:]`, `where` `"project"` and `"projectSteps"`, `trackers = []` for `linkedNote` and `events`). `stepsInOrder` has overloads for stored steps, resolved steps and a raw list (the store's). `projectSpan` is an instance method (a datetime with no offset is local time, as for `GoalText.runOut`) and answers `ProjectSpan`, the type §3.1 names, where the listing had a tuple. `ResolvedMilestone` gets an init and `id`, `title`, `trackerUri` readers; `ProjectProgress` writes `==` and `hash(into:)` with NaN equal to NaN; `Completions` gets `init(cal:)`; `Readings` gets `init(cal:locale:words:)` (words default to `DateWords(locale:cal:)`); `ProjectContext` gets an init and `Hashable`. The listing's placeholder `FeedItem` is not declared: 00 §5 replaces it with 06's.
- 2026-11-23, §2.18.1 (unit 2g builder 1): said how the steps are read where the JS is silent or throws (an item that is no object, a `null` item, a `milestones` that is no list, a `trackerUri` that is no string), each measured with Node in `js-projects-steps.json`. The section was silent. `projectSteps` and `projectProgress` judge a linked goal at the `now` they are handed; the JS hands the engine no moment (its clock), and `ctx.now` is not read there in either.
- 2026-11-23, §2.11.1 (`fmtShort`, unit 2g builder 1): 00 I-28's default applied, as §2.10.4 has it: the zeros are stripped from a `toFixed` figure only, through the one rule `GoalText.fmtShort` holds. In en-US the JS and the port agree on every input; in de-DE the JS reads `1.250` (a thousand two hundred and fifty) as `1.25` and the port does not (`js-projects-numbers-de.json` holds both, and `ReadingsTests` says which rows the fix changes).
- 2026-11-23, §4 step 11 (unit 2g builder 1): depends on step 5 too (`completions.js` imports `habitStreak` and `streakMilestone` from `metrics.js`); `trackerDraft.clampText` is `JSText.clampText` (00 §3.10), built in Phase 1, so step 11 does not wait for 05's draft.
- 2026-11-24, §3.8 ProjectSteps block (unit 2g builder 3): `ProjectSteps` holds `page: TrackerPage` (`goalRowWords`, and `runOut` through its `goalText`) and `pace: Pace` beside `project`, `words` and `dates`, and has `init(project:locale:)`, so the app's one `ProjectModel` and its warn-once state are handed on, and `init(cal:locale:log:)`. `stepsModel` takes `now:`: `resolveMilestones` needs a moment, and the JS judges a linked goal at `ctx.now` or, without one, at its own clock; `ctx.now ?? now` is that. `linkCandidates`' `projectUri` and `space` default to nil, as the JS's do. `StepDraft` is `JSONConvertible`, with `init(row:)` and `row` for the JS's draft rows (2j2's `trackerForm.mergeMilestones` and `serializeMilestones` read them), and `StepLink.uri` reads a link as the JS's truthy `m.trackerUri` does.
- 2026-11-24, §2.18.2 (unit 2g builder 3): a stored `doneAt`, `dueDate`, `startDate` or `targetDate` that is no string is read as `new Date(x)` reads it (a number or a boolean as milliseconds, a list through its text, an object as no date), through `ISOTime.string` into the string readers, so `Done`, `Due`, the finish-by words and the pace agree with Node for numbers up to the year 9999. `untitled` reads a `trackerUri` that is no string (kept in `rest`) as truthy, as the JS does.
- 2026-11-24, §2.19.3 (unit 2t fixer round 1): `restoreRoundOps` compared two rounds with `JSONValue`'s `==`, which calls `é` and `e` + U+0301 the same, so a neighbour spelled the other way was not written back and kept the deleted round's spelling. It compares their `OrderedJSON` texts by their bytes now (`JSON.stringify(a) === JSON.stringify(b)` with the keys sorted); `GameScorecardTests` and `js-page-state-match.json`'s `rounds` hold the cases, with node's answers.
- 2026-11-24, §3.6 Readings block (unit 2g fixer round 2): added `static func fmtReal(_:scale:locale:)`, the instance `fmtReal` in a locale alone, because `ChartFormat.text(_:locale:)` (05 §3.3) has no calendar to make a `Readings` from and the voice reads none; the `ChartModels.fmtReal` helper unit 2i left under a `MOVE(2g)` note is removed and `ChartFormat` reads this.
- 2026-11-24, §3.11 CheckinFlow block (unit 2h2): `CheckinFlow` gets `init(cal:locale:)` (the listing had no initializer; its `Readings` and `DatasetSchema` voices are made in the same zone and locale), and every value type a `public init` with the JS's defaults (`AnswerInput`'s `status = .answered`, empty lists, `running = false`; `FlowContext`'s `records = []`, `trackers = []`, `entriesByTracker = [:]`, `laterFor` answering `[]`). The tuples a `Hashable` value or a list a screen draws would hold are named structs: `sessionRows` answers `[SessionRow]` (`Identifiable` by its id), `RowChanges.edit` is `[RowEdit]` (`entry`, `fields`) and `RowChanges` is `Hashable`. `lastSessionBefore`, `lastNoteBefore`, `sessionTimes` and `AnswerInput.previous` keep the listing's tuples.
- 2026-11-24, §3.11 (C-8, unit 2h2): `sequenceFor` and `resolveOccurrence` take a trailing `healthDevice: HealthDeviceState?` with no default, and leave out a tracker `Connections.logsItself(_, device: healthDevice?.trackers[uri])` says fills itself in, where the JS asks `hasConnection`; the paragraph above the block had `FlowContext` carry the entries, and a field there could be left at a default, which C-8's ruling on `logsItself` (no default, 00's Build corrections, K2.10a) rules out. Until K2.10b gives `queueFor` this parameter, the flow takes those trackers out of `queueFor`'s answer, which is the same thing: the queue judges each tracker on its own. `FlowContext` is as listed.
- 2026-11-24, §2.2 (unit 2h2): said where `CheckinFlow` reads a record more narrowly than the JS, which the section was silent on: an entry's `date`, `startedAt` and `choice` are read where they are strings (a numeric `date` the JS's `weekSum` would sum is no date); a dataset row's cells as `DatasetSchema` reads them (a field or cell whose `key` is no string has none); a `fields`, `presets`, `milestones` or `vocabulary` that is no list is an empty one, where the JS throws (`ms.filter` of a string in `cardMeta`) or reads its `length`; `fieldsKey` writes an object among a row's values with its keys sorted; `clockSession` takes a read occurrence, as its one caller hands it. Each was compared with Node on the rest of the inputs (`js-checkin-flow-*.json`).
- 2026-11-24, §5.4 (unit 2h2): the row `sessionRows(strength, rows)` did not say what `rows` are; they are a row naming only its exercise (`Squat`) followed by Thursday's session (15 October: Squat and Bench, 5 × 5), which gives the three rows quoted (Node).
- 2026-11-24, §3.1 (unit 2h2 fixer round 1): the row for `CheckinFlow.swift` named a `StreakWords` type that does not exist (the listing and the code have `StreakWordsResult`) and left out `AnswerStatus`, `SessionRow`, `RowEdit` and `FlowContext`, which the file declares. It lists every public type the file holds.
- 2026-11-24, §2.2 (unit 2h2 fixer round 1): added to the list of narrower reads that `claimedOn` keeps a record whose `rkey` is JSON null when `except` is left at its default, which the JS skips (`null === null`): `OccurrenceRecord` holds no null rkey, and no writer stores one. Measured with Node.
- 2026-11-24, §2.2.7 (unit 2h2 fixer round 1): said that `firstWords`' 27-unit slice through a pair drops the lead half (C-60) and is not trimmed after, since the JS's `trimEnd` stops at the lone half and keeps a space before it. The port trimmed after dropping the half and lost that space (`"aaaaaaaaaaaaaaaaaaaaaaaaa \u{1F345} more"` read `aaaaaaaaaaaaaaaaaaaaaaaaa…`, the JS `aaaaaaaaaaaaaaaaaaaaaaaaa \ud83c…`); `CheckinFlowTests.answersInWords` holds the cases.
- 2026-11-24, §3.11 (`queueFor`, `progressFor`, K2.10b): the switch is made. Both functions, each overload, take a trailing `healthDevice: HealthDeviceState?` with no default, and the queue leaves out a tracker that `Connections.logsItself(tracker, device: healthDevice?.trackers[tracker.uri])` says logs itself, where it read `hasConnection`. So a tracker whose Apple Health link reads (in the record, or kept only on this device for a sensitive type) is never asked, and one whose link only saves is. `CheckinModelTests.aTrackerAppleHealthFillsInIsNeverAsked` holds it.
- 2026-11-24, §3.8 ClockMemory block (unit 2h builder 1): `Clocks.elapsedSeconds` takes `cal: JSCalendar` beside `now:`, because `Date.parse` reads a start written with no offset as local time and `JSDate.parse` needs the zone for it (fact 15); §2.16.1 says so. No caller had been written against the two-argument form.
- 2026-11-24, §3.8 TimeTracking and TimeEntry blocks (unit 2h builder 1): the listings had no initializers; `TimeTracking.init(cal:locale:)` (its `dates: Dates` needs a locale, and `weekByCategory` and `todaySessions` read `Analytics`, which it holds) and `TimeEntryForm.init(cal:)` are added.
- 2026-11-24, §2.16.1 (unit 2h builder 1): "unreadable or non-object → `{}`" left out that a list is an object to JS: `["a","b"]` reads as `{"0":"a","1":"b"}` and a write spreads it so; and that `JSON.parse` refuses a byte order mark, which `TrackerJSON`'s reader skips. `ClockMemory` does both, with `js-time-clock.json`'s rows from Node.
- 2026-11-24, §2.16.2 and §2.16.3 (unit 2h builder 1): recorded the narrowings of the port where the JS holds what the Swift types cannot: `clockModel`'s `categories` keeps a list's strings and `name` is the text of any truthy value; `seedFor` seeds a stored start that is no date as `now` (the JS seeds NaN minutes) and holds a length past an `Int` of minutes to `Int`'s range.
- 2026-11-24, §3.11 (unit 2h2 landing, after K2.10b): the two units rewrote the paragraph above the `CheckinFlow` block two ways, and neither text described the merged code. It now says both: `queueFor` and `progressFor` take `healthDevice` (K2.10b), `sequenceFor` and `resolveOccurrence` take their own trailing `healthDevice` (2h2), and `FlowContext` carries no Health state. `CheckinFlow` now hands `healthDevice` to `queueFor` and no longer filters the queue's answer through `logsItself` (2h2's interim step, written in its bullet above), since the queue does it.
- 2026-11-24, §3.1 and §3.8 TimeTracking block (unit 2h builder 2): `todaySessions` answers `[TimeSessionRow]`, was `[SessionRow]`. Unit 2h2 landed a public `SessionRow` in `CheckinFlow.swift` (the rows of `sessionRows`, §3.11), and two public types of one name in one module do not compile; the time page's row is the one renamed, since 2h2's is on the work branch.
- 2026-11-24, §3.11 CheckinSetup block and §2.4.5 (unit 2h builder 2, 00 C-8): `canAsk`, `askedTrackers`, `checkinRow`, `notAskedWhy`, `trackerChoices`, `orderRows`, `trackerCounts` and `toggleIn` take a trailing `healthDevice: HealthDeviceState?` with no default and read `Connections.logsItself(t, device: healthDevice?.trackers[t.uri])` where the JS reads `hasConnection` (a tracker that fills itself in), since a sensitive Apple Health link is in no record. `notAskedWhy` names Apple Health (`HealthWords.name`) in the same words for a tracker whose link reads and that has no connection; a connection is named first. `TrackerChoice.connected` and `OrderRow.connected` are `logsItself`.
- 2026-11-24, §3.11 CheckinSetup block (unit 2h builder 2): `init(cal:locale:)` added (the listing had none); `pauseState` is an instance method, was static, since `Date.parse` reads a `pausedUntil` with no offset as local time (as `CheckinModel.isPaused`); `weekdays` and `setupKinds` are `[SetupWeekday]` and `[SetupKind]`, named `Identifiable` structs where the listing had tuples, which are neither `Hashable` nor `Identifiable` and the form lists both; `TrackerChoice` and `OrderRow` are `Identifiable` by `uri`; `howMany(_: Int)`, `cleanDays(_: [Int])` and `daysPhrase(_: [Int])` overloads for a draft's numbers; `CheckinDraft` gets a public `init` whose defaults are the JS's `{}` and `with(_:)` for a slot patch.
- 2026-11-24, §3.11 and §2.4.4 (`CheckinSetup.draftKey`, unit 2h builder 2): the JS's own text, its keys in `JSON.stringify`'s order through `OrderedJSON`, where the listing said canonical JSON with sorted keys; so the key compares with the JS byte for byte (`js-checkin-setup.json`). A kind this app does not know keeps its stored schedule, whose `JSONObject` has no order: that part is written in `OrderedJSON`'s order, and two drafts still differ exactly where the JS's do.
- 2026-11-24, §3.11 Reminders block (unit 2h builder 2): `isPausedAt` takes `cal: JSCalendar`, since `Date.parse` reads a `pausedUntil` with no offset in the zone (00 C-31 rules out the device's); `ReminderRowInput` is `Hashable` with a public `init` holding the listed defaults; the note on `ReminderSchedule.kind` said `LexEnum` is not `Codable`, which it is now: `kind` stays the raw string the server stores.
- 2026-11-24, §2.5.1 (unit 2h builder 2): the parity claim `momentsForDay` = `occurrencesFor(...).filter(o => o.at)` has one exception in the JS itself, found by the larger differential run: a device window ending at `24:00` (checkin.js reads it as 1440 and draws to midnight; reminders.js's `cleanClock` refuses it and sends 10:00 to 20:00). The port keeps both sides as the JS has them; `PushScheduleParityTests.aWindowEndingAt2400IsWhereTheJSParts` pins them, and the exporter draws no such window for the parity rows.
- 2026-11-24, §2.5.1 Native mapping and §3.11's closing paragraph (unit 2h fixer round 1): the reminder plan follows 00 C-12, which is binding: the request identifier is `checkin.{id}.{date}.{n}` (was `occurrenceRkey(id, date, n)`), `userInfo` is the web payload with `url` (was `{ checkinId, date, n }`), the horizon is 7 days with at most 60 pending (was iOS's 64), finished occurrences are skipped, and the re-plan triggers are C-12's list (was launch and midnight). §3.11 said scheduling belongs to the app target; the plan is 03's `LocalReminderPlanner` in TrackerKit (00 §4.1, unit 2x) and the app's `ReminderCenter` hands it over. No 2h code reads either.
- 2026-11-24, §3.1 (unit 2h fixer round 1): the `Util/Time/TimeTracking.swift` row adds `ConflictOption`, and the `Util/Checkin/CheckinSetup.swift` row adds `DeviceFromDraft`, `SetupWeekday`, `SetupKind` and `ChoiceBlock`, public types each file declares and §3.8 and §3.11 list.
- 2026-11-24, §2.4.5 (unit 2h fixer round 1): `notAskedWhy`'s Apple Health reason is `HealthWords.checkinSetupWhy` (25 §7), the same words, now a named constant in HealthWords rather than composed here around `HealthWords.name`. Not `checkinBlocked`, New tracker step 4's full sentence: the setup list words every reason as a fragment in one pattern, and the connected tracker beside it reads `Logs itself from …, so a check-in doesn’t ask it`.
- 2026-11-24, §2.16.3 (unit 2h fixer round 1): a third narrowing written down: `sessionTimes` and `dayBefore` read only an exact `YYYY-MM-DD` day key, where V8 also reads `2026-09`, `2026` and `+002026-09-19` (Node, Europe/London: 2026-09-01T06:30Z, 2026-01-01T07:30Z, 2026-09-19T06:30Z for 07:30); here those are nil and `NaN-NaN-NaN`. `parseLocal` is Phase 1 and shared, so it is not widened; 11 §8.2 makes a nil `sessionTimes` a session that cannot save unless untouched. `TimeEntryForm.seed` reads a stored start through `JSDate.newDate` (2l's shared helper) and its private copy is gone.
- 2026-11-24, §3.6 Readings block and §2.11.5 (C-8, unit 2g2): `quickInputFor` and `pickerBounds` take a trailing `healthDevice: HealthDeviceState?` with no default and read "this tracker logs itself" as `Connections.logsItself(t, device: healthDevice?.trackers[t.uri])`, where the JS asks `hasConnection`: a sensitive Apple Health link lives only on the device, so a tracker it fills in would otherwise be offered a one-tap input and a picker. `hasConnection` keeps its JS meaning elsewhere (`figureFor`'s `unitFor`, `trackerReading`'s ` · auto`). `ReadingsTests.aTrackerAppleHealthFillsInTakesNoQuickInput` holds the case where only the device holds the link.
- 2026-11-24, §3.6 Readings block (unit 2g2): `Readings` holds `project` (the app's one `ProjectModel`, so the missing-context warning stays once per caller), `kept`, `dates` and `metrics`, made in its zone, and gets `init(project:locale:words:)` beside `init(cal:locale:words:log:)` (`log` defaults to `.silent`, as `ProjectModel`'s does); every value type gets a public memberwise init; `notYetToday` answers `[NotYetTodayRow]`, a named `Identifiable` struct where the listing had a tuple, which a list cannot draw by id (§3.1's row names it, and `ProjectContext`, which the file has held since unit 2g); `typedStored` keeps the JS default `scale = 0`. The placeholder `FeedItem` line is now a comment naming 06's type (00 §5), which unit 2g already said and did not change in the listing.
- 2026-11-24, §2.11.5 (unit 2g2): said where the port answers in its own types: a quick input that is none of the four reads `.value` (the JS hands `clock` or an unknown word on, and `pickerBounds` spans it as an amount), and `typedStored` of a figure past `Int` is nil (`'1e300'`; the JS writes the double). Both measured with Node in `js-readings-*.json`, which `ReadingsTests` reads with those two rules.
- 2026-11-24, §2.11 (unit 2g2): where `Readings` is narrower than `readings.js` (Readings.swift's header; none is written by this app): a number entry's `value` that is text reads as no value where the JS reads the day through `valuesByDate` (today's figure, a picker's span, `numberWrite`; 04 §6 question 6), an entry's `date` that is not a string is on no day, a table word naming a member of `Object.prototype` is in no table, and where the JS throws (a dataset row's `fields` truthy and no list or holding `null`, a project's `milestones` a non-empty string or an object) the reading is the one for nothing there.
- 2026-11-24, §2.11.5 (unit 2g2 fixer round 1): every reader compares `inputMethod || 'value'` with `===`, as the JS does, so an `inputMethod` that is truthy and no string (`["toggle"]`, `5`) is no input method and the tracker reads as an amount; the port had read its `String()` (`toggle`), so `trackerReading` said `1 of 1 done today` where the JS says `3 of 8`, and `quickInputFor` offered a toggle. Such an input is `.value` there, like `clock`. `ReadingsTests.anInputMethodThatIsNoStringIsNoInputMethod` and the drawn and items fixtures hold it (Node).
- 2026-11-24, §2.11.2 (unit 2g2 fixer round 1): `ratingWord` is the JS's `labels[i] || ''` by truthiness: a label that is truthy and spells nothing (`[]`, `[null]`, `[""]`) is there, so a rating of 1 reads ` · 1` in `trackerReading`, `entryText` and `figureFor` as in the JS (`{}` reads `[object Object] · 1`); the port had read an empty text as no label. `ReadingsTests.aRatingsLabelByItsTruthiness` and `js-readings-items.json` hold it.
- 2026-11-24, §2.11 (unit 2g2 fixer round 1): the narrower reads of the line above, said as wide as the code is: a number entry's `value` that is no number (text, a boolean, a list, an object) reads as no value where the JS reads the day through `valuesByDate`; a `scale` that is not a whole number from 0 to 6 (text, a boolean, a fraction, one out of range) is read as C-52's `effectiveScale`, where the JS hands `scale || 0` on (`scale: 0.5` prints `1234` where the port prints `1,234`; `scale: true` prints `8.0` where the port prints `8`); and a tracker's `unit` is read as its text, as `TrackerPage.unitOf`, `Connections.unitFor` and `FeedItem` read it, so a unit that is truthy and spells nothing (`[]`) is none, where the JS writes a space for it (`5.2  today`, `5.2 `) and hands it on as a head's `sub`.
- 2026-11-24, §3.6 and §2.11.5 (unit 2g2 fixer round 1): `NumberWrite` gains `storedValue: Int64?` (`Int64(exactly: value)`), the value 02's `logNumber(_:value: Int64, op:)` takes; nil (a fraction, or a figure past `Int64`: a PDS does not check this lexicon, so a day can hold 1e308 and a sum's difference is `-1e308`) writes nothing, where `Int64(value)` would trap and the JS sends the double for the PDS to refuse. `PickerBounds` keeps the JS's doubles, which can be past `Int` for such a record (`max` 1.5e308), and says so. `ReadingsTests.aWritePastWhatAnInt64HoldsIsNoStoredValue` holds both (Node).
- 2026-11-24, §2.11.5 `quickInputFor` and `pickerBounds` (coordinator, from 2g2's review): they read `Connections.logsItself` (C-8), so a `both` Apple Health link gets no quick input or picker. 25 §9.5 step 8's exemption for the syncing device, where saving is allowed, arrives with unit 3p as `HealthGate.acceptsHandInput`, passed to these two and to `OneTap.action(for:)` together; see 25 §9.5.
