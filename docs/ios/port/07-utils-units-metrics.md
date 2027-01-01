# iOS port spec 07: utils-units-metrics (units, figures, measured records, metrics on a tracker)

Scope of this file, every one read in full at `ddecb23`, carried to web
`2ac5180` on 2026-12-17 with what the TrackerKit build found (none of
these files changed; `trackerStore.js` did, for P9.1, outside `set`,
`syncUnitsViewer` and `setUnits`), and to web `7ad3c23` the same day:
this spec follows the web at `7ad3c23`. #177 (P9.2, P9.3) and #176 (P10)
change none of these files, their parity copies or the `#metric` defs;
#177 changes what the connection editor does to a goal and to metric
targets on connect (fact 23):

- `src/utils/`: `units.js`, `figures.js`, `figureHelpers.js`,
  `measureRecord.js` (sections 1.1 to 1.4, 2.1 to 2.4, 3.2 to 3.5 and 5.1 to
  5.4).
- `src/utils/`: `trackerMetrics.js` (1264 lines) and `metricForm.js` (442),
  this spec's second half (sections 1.5 to 1.6, 2.5 to 2.6, 3.6 to 3.7 and
  5.5 to 5.6). Both arrived with 6fc6b4f and are identical at `ddecb23` and
  HEAD.
- The benches that assert them: `scripts/check-units.mjs` (in full, 719
  checks); the groups of `scripts/check-trackers.mjs` over these modules
  ("figureHelpers: measuredOf and measuredChange", "figureHelpers: feed items,
  goal figures, typed figures", "a measured Run: readings, the page, goals and
  words"); the `cleanMeasure` group of `scripts/check-you.mjs`.
- The benches that assert the second half: `scripts/check-metrics.mjs` (in
  full, 1061 checks in 23 groups); the metric groups of
  `scripts/check-tracker-form.mjs` ("metrics: read back, patch and Save",
  "metrics: columns, totals and measures move them", "metrics: the editor
  model (metricForm)", and the two private-fields groups on
  `metricPrivacyLine` and `startTarget`); the groups of
  `scripts/check-workouts.mjs` that read metrics ("defaultMetrics: P8.2’s
  metrics, computing real figures on sample rows", "metricsForSport: a sport
  change re-words its defaults, never what was made by hand", and the pace
  text and parsing it shares with `duration.js`); and
  the check in `scripts/check-tracker-models.mjs` that a workout challenge's
  clone has no broken metric.
- The parity copies (CLAUDE.md "Conventions"), read in full:
  `mcp/src/units.js` (the factor table), `jetstream-consumer/src/collections.js`
  (`DIMENSIONS`, `unitCols`, `challengeDimension`), `sql/025_units.sql` (the
  dimension lists and the leaderboard's `dimension` match); and the lexicons'
  `dimension`, `unitOverride` and `units` knownValues (`number`, `dataset`,
  `challenge`, `preferences`).
- Read for exact semantics of what these call or what calls them (ported by
  other specs, quoted here only where a rule leaks into this scope):
  `utils/scale.js`, `utils/spaceUri.js` (`isSpaceUri`, `parseSpaceUri`),
  `utils/duration.js#clockText`, `state/trackerStore.js` (`set`,
  `syncUnitsViewer`, `setUnits`, the create and update backstop),
  `app/effects/PreferencesSync.jsx` (which does not touch units),
  `utils/trackerForm.js#remeasure`, `screens/tracker/settings/FieldsEditor.jsx`
  (`measureOfferWords`, `MEASURE_FIXED_NOTE`), `InputFields.jsx` and
  `screens/groups/NewChallenge.jsx` (the `recogniseUnit` offers), and the
  import lists of every module that imports these four.
- Read for the second half's semantics (ported by other specs, quoted where
  a rule leaks into this scope): `utils/workout.js` (`timeUnitSeconds`,
  `movingUnitSeconds`, `isMovingField`, `paceDistanceFor`, `isWorkout`,
  `sportOf`, `defaultMetrics`), `utils/readings.js` (`fmtReal`,
  `fmtShort`), `utils/analytics.js` (`buckets`, `bucketLabel`),
  `utils/dates.js` (`dayKey`, `parseDayKey`, `shortDate`, `weekWindow`,
  `weekdayName`), `utils/dataset.js` (`NUMERIC_FIELD_TYPES`,
  `fieldScalesOf`, `rollupAstsFor`, `rowRollup`),
  `utils/format.js#formatNum`, `utils/duration.js`
  (`formatDurationPadded`, `parseClock`), `utils/connection.js#unitFor`,
  `utils/trackerDraft.js` (`clampText`, `buildFields`),
  `utils/trackerPage.js` (`figureSpec`, `repeatsFigure`, `metricTiles`),
  `utils/fieldPrivacy.js` (`hasFieldVisibility`, `metricInputs`,
  `metricVisibility`, `metricReadsPrivate`, `metricVisibilityWords`,
  `partKeysOf`), `utils/trackerForm.js` (the target movers),
  `hooks/useConnectionEditor.js` (on connect: a measured amount's goal
  figures, checkpoints included, through 04 `goalPace.mapGoalFigures`, and
  its `value` metrics' targets; a free amount's at another precision
  through 05 `trackerForm.rescaleGoal`; fact 23),
  `utils/challenge.js#templateFromTracker`,
  `state/trackerStore.js#joinChallengeByClone`, the `#metric` def of the
  `number`, `time` and `dataset` lexicons, and the import lists of every
  module that imports these two.

Target: `ios/Packages/TrackerKit` (SwiftPM, Swift 6 language mode, strict
concurrency; builds and tests on Linux with Foundation / FoundationNetworking /
Observation only). **Everything in this file belongs in TrackerKit.** Nothing
here needs SwiftUI, UIKit or HealthKit, and nothing uses Foundation's
`Measurement`, `UnitLength` or `MeasurementFormatter` (C-161). All of it
is pure: no store, no network, no clock. The one piece of JS module state, the
units viewer registry, becomes an explicit `UnitsViewer` parameter
(C-156).

This spec builds on:

- `00-conventions.md` (§3.1 `JSONValue`/`JSONObject`, §3.3 `RepoRecord`, §3.8
  `StoreClock.locale`, §6.2 no global mutable state, C-31 parameters without
  defaults).
- `01-model.md`: `JSONValue`, `RepoRecord` (`TrackerRef`), `LexEnum`,
  `UnitSystem`, `MeasureDimension` and `MeasureUnit` (declared in
  `Model/Enums.swift`, extended here: C-157), `Substrate`, `Scale.clamp` / `Scale.pow10`, `toStored`, `fromStored`,
  `jsRound`, `jsNumberString`, `jsToFixed`, `jsNumber`, `jsTruthy`, `jsString`,
  `SpaceURI.isSpace` / `SpaceURI.parse`. 01 owns the lexicons and the parity
  copies' collection names; this spec cites them only.
- `04-utils-core.md`: 04 `duration.clockText` (`DurationText.clockText`), and
  04 `GoalStatus` (read by `statusFigureOpts`).
- `06-utils-social.md`: 06 `JSText.trim` / `JSText.collapseWS` /
  `JSText.isWhitespace` (the JS whitespace set) and 06
  `JSLocaleNumber.fixed(_:digits:locale:)` (JS `toLocaleString` with fixed
  digits).
- `02-store.md` owns the store side: 02 `trackerStore.setUnits`, 02
  `trackerStore.syncUnitsViewer` (here: `TrackerStore.unitsViewer`) and the
  `cleanMeasure` backstop in 02 `trackerStore.createTracker` /
  `updateTracker`.
- For the second half: 01 `MetricDef` (with `basisRaw`, `aggregationRaw`,
  `periodRaw`), `MetricBasis`, `MetricAggregation`, `MetricPeriod`,
  `GoalDirection`, `Goal`, `FieldDef`, `TrackerRef` (its `substrate` is
  the port of `kinds.substrateOf`), `EntryRef`, `jsLocaleCompare` and
  `Array.stableSorted(by:)` (both 01's, 00 C-19); 04 `Analytics`, `Dates`, `DateWords`,
  `Readings` (`fmtReal`, `fmtShort`), `DatasetSchema`,
  `JSFormat.formatNum`, `DurationText` (`formatDurationPadded`,
  `parseClock`, `clockText`) and `GoalStatus`; 05 `Connections.unitFor`,
  `TrackerPage.figureSpec` and `TrackerPage.repeatsFigure`; 06
  `JSText.clampText` (00's `Util/Core/JSText.swift`); 08 `FieldPrivacy`
  (`hasFieldVisibility`, `metricInputs`, `metricReadsPrivate`,
  `metricVisibilityWords`, `partKeysOf`); 09 `workout` (`isMovingField`,
  `isWorkout`, `movingUnitSeconds`, `paceDistanceFor`, `sportOf`,
  `timeUnitSeconds`; in Swift 09's `Workout`, C-183: 3.6's last
  note).

Every expected value quoted in section 5 was produced by running the JS under
`TZ=Europe/London` with Node 22 (default locale `en-US`) unless a row says
otherwise; each group names the bench or the throwaway script that produced
it.

---

## 0. The facts a builder must not get wrong

Facts 1 to 12 cover units, figures, the figure helpers and measured records;
facts 13 to 25 cover metrics on a tracker.

1. **A measured record stores its dimension's base unit at the dimension's
   fixed scale, whatever its own `unit` and `scale` say.** Distance and
   elevation are metres at scale 3, length metres at 4, mass grams at 1,
   volume millilitres at 1, temperature °C at 2, speed m/s at 3. `measureOf`
   takes `base` and `scale` from the dimension, never from the record.
   Goals, sums, streaks, guardrails and standings compute on those stored
   integers; only printing and typing convert (D-24).
2. **The conversion arithmetic is the JS's, operation by operation.** A linear
   unit is `lin(f)`: to base `x * f`, from base `x / f` (never `x * (1 / f)`).
   km/h's factor is the double `1 / 3.6` (0.2777777777777778), so 10 m/s
   reads `10 / (1 / 3.6)` = 36 and 1 m/s reads 3.5999999999999996. °F is
   `((f - 32) * 5) / 9` and `(c * 9) / 5 + 32`. Stored to real divides by
   `10^scale`; real to stored multiplies by `10^scale` and rounds with
   `jsRound`. Foundation's `Measurement` must not be used: its factors differ
   (a mile is 1609.34 m, a pound 453.592 g, 100 °C reads 211.99999999999454
   °F), so stored integers would drift from the web's (C-161).
3. **Figures print in the reader's signs (since 26 December 2026; they were
   always en-US, 00 C-274).** Every number in this scope goes through
   `format.js#formatPlaces` at the unit's places (04 §2.0.2): grouped, the
   shortest decimal rounded half away from zero (1005 m reads "1.01 km",
   "1,01 km" in German, although `(1.005).toFixed(2)` is "1.00"). Swift prints
   in `viewer.locale` (C-159), never a `NumberFormatter`. What rounds to zero
   has no minus ("0.0 °C"). A post's figures take `viewer.forOthers`.
4. **Whose unit (D-25).** The owner reads and types in their pin
   (`unitOverride`); everyone else reads the pin itself when it is a unit of
   their own system, else its counterpart; with no pin, the system's unit. The
   owner is `measure.ownerDid == viewer.did` unless the caller passes `owner`.
   A record's owner is its URI's author: a public URI's authority, a space
   record's DID after the skey (never the space's authority). A workout's
   swim or row distance reads metres or yards by the reader's system (D-28).
5. **The viewer is a parameter.** The JS keeps a module registry
   (`setUnitsViewer`, filled by the store's `set()` before listeners run);
   Swift passes `viewer: UnitsViewer` with no default (C-156), from 02's
   `TrackerStore.unitsViewer`. Its system is `preferences.units` when it is
   `metric` or `imperial`, else the device's region: imperial for US, LR, MM,
   PR, GU, VI, AS, MP and UM, metric everywhere else. iOS reads the region
   from `Locale.region` (C-158), never `Locale.measurementSystem`, which
   is not one to one with that table (Myanmar reads the UK system and Puerto
   Rico, Guam, the Virgin Islands, American Samoa, the Northern Marianas and
   the Minor Outlying Islands read metric).
6. **Only an amount or a number column measures, and the two gates differ on
   purpose.** `measureOf` measures a number tracker whose `inputMethod` is
   falsy or `value` and whose `connection` is falsy, a dataset column whose
   `type` is falsy or `number`, and any rollup with a known dimension.
   `cleanMeasure` keeps a measure only where `inputMethod` is `null`/absent or
   `value` (so `""` drops it) and `connection` is falsy, and on a column only
   where `type` is `null`/absent or `number` (so `type: ""` measures on screen
   and loses its `dimension` at the next write). Keep both tests as written.
7. **The free-text path is byte-identical.** For a tracker with no dimension
   every figures function either returns `nil` (`measuredFigure`,
   `measuredFigureStored`, `measuredOf`, `measuredChange`, `goalFigure`,
   `goalTyped`, `goalFigureOpts`) or does the old arithmetic (`recordScale`
   from `Number(scale)`, decimals `min(scale, 3)`, step `1 / 10^scale`,
   `toStored`). Callers write `measuredFigure(...) ?? <the old code>`
   (architecture rule 11).
8. **A typed figure enters a record only through
   `Figures.displayToStoredNumber`** (or `FigureHelpers.typedToStored`,
   `storedDelta`, `goalTyped`, which call it or its twin). A display number is
   never written. A seed keeps its stored figure when the typed text is what
   the seed printed: 5230 m read as 3.25 mi and saved unchanged stays
   5230000, not 5230368.
9. **`recogniseUnit` offers, it never applies.** A typed unit the app knows
   becomes a "Measure as …" offer (12's words, `Measure as ` + the
   dimension's label lowercased: "Measure as weight" for mass); nothing
   changes until the person takes it. The lookup is an exact word match after
   JS trim, lowercase and whitespace collapse; "m" is distance unless the hint
   says elevation or length, "ft" is elevation, "in", "cm" and "mm" are
   length.
10. **The native app writes the numbers every other reader expects.** The
    MCP server (`mcp/src/units.js`) converts with the same factors, the
    consumer promotes exactly the seven dimension ids, and `sql/025`'s
    leaderboard sums stored base integers matched on `dimension` (SQL converts
    nothing). None of these runs on iOS; `UnitsParityTests` pins them (5.1.12).
11. **`cleanMeasure` is the store's backstop on every create and update**
    (02). It drops `dimension` and `unitOverride` wherever they do not
    measure (keeping `unit` and `scale`), forces a kept measure's `unit` and
    `scale` to the base, drops a pin that is not a unit of the dimension, and
    keeps a rollup's known dimension but never its pin. Connecting a tracker
    or making it a counter therefore drops its measure.
12. **Two asymmetries in `figures.js` are load-bearing.** `opts.unit` is
    honoured by `displayToStoredNumber`, `measuredFigure` and
    `measuredFigureStored` (through `units.js`) and ignored by
    `recordToDisplay`, `displayToRecord`, `storedToDisplayNumber`,
    `figureUnit`, `figureDecimals` and `figureStep`. And a goal's figures are
    stored at `goalStoredScale` (a rollup or a count at 0), never at
    `recordScale` (a measured rollup's is its dimension's), so a goal figure
    never goes through the `*Stored` helpers.
13. **A metric is derived, never stored, and never the tracker's goal.**
    `value.metrics[]` holds at most 8 `#metric` objects (01 `MetricDef`:
    `{ key, label, basis, field?, over?, choice?, aggregation, period, goal?
    }`, byte-identical on number, time and dataset). The same record and
    entries give the same figure on any device. The tracker's own `goal`
    stays the only one Home, check-ins, challenges, linked steps and
    auto-share read; a metric's `goal` is a target on its own figure only
    (`type: 'reach'`, `targetValue`, `direction`). Metrics exist on a number
    amount or counter (no `inputMethod`, or the retired `timer`, reads as an
    amount; connected ones too), a time tracker and a form; never on a yes or
    no, a rating, a list, a game or a project.
14. **Every metric computes on record numbers** (stored / 10^scale): a
    measured tracker's or column's base unit, seconds for a time tracker and
    for a duration column with a time unit, else the record's own free-text
    unit. Only printing and typing convert. `value` reads a number tracker's
    day value at `Figures.recordScale` (a measured one's dimension scale) or
    a time session's seconds as stored; `field` a numeric column (number,
    duration, rating, toggle); `rollup` a total per row (04
    `DatasetSchema.rowRollup`: a row missing an input gives nothing, never
    0); `count` 1 per entry (a time entry only when its `value` is a finite
    number); `ratio` the total of `field` over the total of `over` across the
    window's rows that carry both, never a mean of per-row ratios. Backfilled
    and auto entries count, as in every tracker figure.
15. **A duration column reads as seconds only when its unit word is a time
    unit** (09 `workout.timeUnitSeconds`; case, outer spaces and one trailing
    "." ignored): h, hr, hrs, hour, hours = 3600; m, min, mins, minute,
    minutes = 60; s, sec, secs, second, seconds = 1. A blank or any other
    word is not time: the column prints its plain number and offers no Pace
    or Speed. A workout's `moving` column (09 `workout.isMovingField`)
    always reads as time: its unit word's seconds, else 1. Seconds come
    first, so a pace's record number is always seconds per metre and a
    speed's metres per second, whatever the column's unit.
16. **A target's scale is `metricTargetScale`, one rule in one place**: 0 for
    a count, a duration and a total (rollup); 6 (`RATIO_SCALE`) for pace,
    speed and any other ratio (a pace target is s/m × 10^6, a speed m/s ×
    10^6); a column's `recordScale` for `field`; the tracker's `recordScale`
    for `value`. A target is typed in the viewer's units (settings pass
    `owner: true`, so the owner's pin), never written as a display number,
    and a seed keeps a stored target when the typed text is what it printed
    (10,000,000 m read as "6.21" mi and saved stays 10,000,000).
17. **Pace and speed ignore a pin.** They print in the viewer's system
    through 07 `Units.formatPace` and `Units.formatSpeed`: a pace per km or
    mi, or per a workout sport's distance (09 `workout.paceDistanceFor`: a
    swim per 100 m or 100 yd, a row per 500 m), a speed in km/h or mph. A
    pace's target defaults to At most (`decrease`); every other kind's to At
    least.
18. **Windows are local day keys around an explicit `now`.** `day` is today,
    `week` the current Monday-start week (04 `Dates.weekWindow`), `month` and
    `year` the current calendar ones, `all` no window. An empty window gives
    `value` nil and `text` "". Against a target, a sum or a count reads an
    empty window as 0 (At least 10 is not met, At most 10 is; a pace or a
    speed too, its stored aggregation being `sum`: 2.5.10); any other
    aggregation is open (`met` nil, `progress` 0, no label). Without a target
    `met` is nil, never true (04 `GoalStatus`, the R12 shape).
19. **A broken metric computes nothing, and a save keeps it.**
    `metricProblem` names the first problem in a fixed order (2.5.3). A
    broken metric has kind nil, no figure, no target words and an
    indeterminate status; screens leave it out (05 `trackerPage.metricTiles`,
    05 `boardTiles.metricLines`, 12's History) and settings say why
    (`metricProblemWords`). `cleanMetrics` keeps a metric that names a gone
    column, total or category, and drops one with an unknown basis unless
    `keepUnknown` (05 `trackerDraft.buildFields` passes it, so another
    client's basis rides through a Save).
20. **A temperature never sums.** Its scale is affine, so its How offers no
    Total, a fresh metric on it starts as an Average, and a stored Total is
    broken (`{ code: 'aggregation', name: 'sum' }`, "A temperature doesn’t
    add up"). Its target may be below zero (`signed`; an elevation's too).
21. **One locale prints a metric, the reader's.** Measured figures and speed
    go through 07's printers (fact 3); a pace is a clock, in 0 to 9
    everywhere. Counts, plain ratios and a form's
    free-text columns go through 04 `JSFormat.formatNum` (at most 3 fraction
    digits); a number tracker's free-text amount through
    04 `Readings.fmtReal` and `fmtShort` (`formatFixed` above scale 0, so 1234.5
    km prints "1234.5 km", ungrouped); a duration through 04
    `DurationText.formatDurationPadded`; the series' labels through 04
    `Analytics.bucketLabel` and `DateWords` (device locale). So
    `TrackerMetrics` takes `locale:` as well as `viewer:` (C-163). The
    vectors in section 5 are en-US.
22. **A running clock counts.** A time tracker's `value` metric with
    aggregation `sum` adds the running clock's whole seconds (floored, at
    least 0) when the metric has no category or the clock's is its category:
    to the value and to the series' last bar (every window holds today).
23. **What the rest of the app does to metrics.** A precision change, a
    measure set or dropped on an amount, and a column or total renamed or
    re-measured move the targets that read it (05 `trackerForm`'s
    movers); a ratio's target goes when a column it divides changes; a
    count's never moves. Connecting a number amount (12 §10.9's connection
    editor, `hooks/useConnectionEditor.js`), when the connection writes a
    new shape (a first connection, a new source with nothing counted, or
    another way of counting), keeps the figures its owner read:
    - **A measured amount** stops measuring. `read(v) =
      toStored(storedToDisplayNumber(t, v, { owner: true }) ?? 0, scale)`,
      the figure in the owner's unit (their pin, else their system) at the
      new scale, moves the goal's figures through 04
      `goalPace.mapGoalFigures(goal, read)` (`targetValue`, `min`, `max`,
      `startValue` and each checkpoint's `value`, a finite one only; a goal
      with a type, not a count goal, `basis: 'count'`), each
      `value` metric's finite target (not How `count`), the quick picks (an
      add pick as `read(v) - read(0)`) and the entry bounds. `20 km` a week
      (`20000000` at `m`, 3) becomes 20, its checkpoints at 5 and 12.5 km
      become 5 and 13; pinned to mi, 10 km becomes 6 and 5 km 3.
    - **A free amount kept at another precision** (the editor's scale is
      not the stored one) moves its goal through 05
      `trackerForm.rescaleGoal(goal, from, to)` (the same figures and
      checkpoints; not a count goal) and every `value` metric's target that
      is set and not How `count` as `toStored(fromStored(Number(t) || 0,
      from), to)`, and its quick picks and entry bounds the same way (05
      `TrackerForm.rescaleAmount`, 12 §10.9). A goal
      of 155 at scale 1 with a start of 12 and checkpoints 55 and 105,
      connected as a count at scale 0, becomes 16, 1, 6 and 11 (15.5 rounds
      up); a "Most in a day" target of 25 becomes 3; a count metric's 20
      and How `count`'s 12 stay.
    - What was written rides to the page in `fields`. `fields.goal` is
      there whenever either branch wrote the goal, that is whenever the
      goal has a type and is not a count goal, even when no figure moved (a
      streak's goal is written as a copy of itself). `fields.metrics` is
      there when the metrics were written: a measured amount's when a
      `value` metric not How `count` had a finite target; a free amount's
      when such a metric has any target set (one that is not a number
      becomes 0). Otherwise neither key. A free amount connected at its
      stored scale writes neither, and a connection that writes no new
      shape passes no `fields` at all (`null`).

    Changing how a number tracker is logged runs `metricsOnInputSwitch`.
    Duplicate and Track this too keep metrics; a challenge's template never
    carries them (06 `challenge.templateFromTracker`); a clone made by
    joining a workout challenge gets its sport's defaults less the broken
    ones (02 `trackerStore.joinChallengeByClone`, 09 `workout.defaultMetrics`).
    New tracker has no Metrics section (a workout starts with its sport's
    defaults). Nothing server side reads metrics.
24. **A metric is as private as its most private input (P8.3).** 08
    `fieldPrivacy.metricVisibility` decides; the name and the target stay in
    the public tracker record either way. So `startTarget` never seeds a
    first target from a private value (the default instead), and the
    editor's line says what stays public (`METRIC_PRIVATE_NOTE`).
25. **Names and keys.** A blank label reads `suggestedLabel` (sentence case,
    the typographic apostrophe U+2019: "This week’s distance"). A key is made
    once, at Add a metric, from the offered name (`newMetricKey`:
    "this-weeks-distance", then "-2", "-3") and never changes on a rename.

---

## 1. Inventory

One line per export. "JS" is the source signature; the Swift name follows in
section 3.

### 1.1 `units.js`

| Export | Signature | Purpose |
|---|---|---|
| `SYSTEMS` | `['metric', 'imperial']` | the two systems, in order |
| `SYSTEM_WORDS` | `{ metric: 'Metric', imperial: 'Imperial' }` | the Units row's words |
| `UNITS` | `{ [id]: { id, family, system, decimals, step, words, toBase, fromBase } }` | the 19 units (2.1.2) |
| `DIMENSIONS` | `{ [id]: { id, label, base, scale, metric, imperial, units, counterpart } }` | the 7 dimensions (2.1.2) |
| `DIMENSION_ORDER` | `['distance', 'mass', 'volume', 'length', 'elevation', 'temperature', 'speed']` | the Measures picker's order |
| `isDimension` | `(id) → boolean` | a string naming an own key of `DIMENSIONS` |
| `isUnitOf` | `(unitId, dimension) → boolean` | `unitId` is in that dimension's `units` |
| `unitsForDimension` | `(dimension) → string[]` | a copy of its `units`; `[]` for anything else |
| `setUnitsViewer` | `({ system, did } = {}) → void` | the registry; an omitted key is kept, an invalid one cleared |
| `viewerSystem` | `() → 'metric' \| 'imperial'` | the registry's system, else the device's |
| `viewerDid` | `() → string \| null` | the registry's DID |
| `defaultSystem` | `(locale) → system` | a BCP 47 tag's region against the imperial table |
| `resolveSystem` | `(pref, locale) → system` | `pref` when valid, else `defaultSystem(locale)` |
| `systemFromPreference` | `(pref) → system` | `resolveSystem(pref, deviceLocale())` |
| `SPORT_DISTANCE_UNITS` | frozen `{ swim: { metric: 'm', imperial: 'yd' }, row: { metric: 'm', imperial: 'yd' } }` | a workout distance's own units by sport |
| `measureOf` | `(tracker, fieldKey = null) → measure \| null` | what a tracker, column or rollup measures |
| `measureOfSpec` | `(spec, ownerDid = null) → measure \| null` | the same for a bare spec |
| `displayUnit` | `(measure, opts = {}) → unitId \| null` | the unit a reader reads it in |
| `toDisplay` | `(realBase, unitId) → number \| null` | a real base figure in a unit |
| `toBase` | `(realDisplay, unitId) → number \| null` | a real figure in a unit, to base |
| `storedToDisplay` | `(stored, measure, opts = {}) → number \| null` | a stored integer to the reader's real number |
| `displayToStored` | `(realDisplay, measure, opts = {}) → integer \| null` | a reader's real number to the stored integer |
| `storedToBase` | `(stored, measure) → number \| null` | a stored integer to the real base figure |
| `decimalsFor` | `(unitId) → number` | the unit's places, 0 for an unknown unit |
| `stepFor` | `(unitId) → number` | the unit's nudge step, 1 for an unknown unit |
| `unitWords` | `(unitId) → string` | the unit's words, else the id, else `''` |
| `formatNumberIn` | `(realDisplay, unitId, { trim = false } = {}) → string` | a real figure as text at the unit's places |
| `formatMeasure` | `(realBase, measure, opts = {}) → string` | a real base figure as the reader reads it, with its unit |
| `formatStoredMeasure` | `(stored, measure, opts = {}) → string` | the same from a stored integer |
| `paceUnit` | `(system = viewerSystem()) → 'km' \| 'mi'` | the pace's distance unit |
| `formatPace` | `(seconds, metres, opts = {}) → string` | "5:30 /km", "1:52 /100 m" |
| `formatSpeed` | `(seconds, metres, opts = {}) → string` | "30.0 km/h" |
| `measureFields` | `(dimension, picked = null, system = viewerSystem()) → fields \| null` | the record fields for a measured tracker or column |
| `pickedUnit` | `(spec, system = viewerSystem()) → unitId \| null` | the unit a draft is typed in |
| `recogniseUnit` | `(text, hint = null) → { dimension, unit } \| null` | a typed unit the app can convert |

Private but load-bearing: `lin(factor)`, the viewer object `{ system, did }`
(the web's locale is `format.js#viewerLocale`),
`deviceLocale()` (`navigator.language`, else `Intl.DateTimeFormat()`'s
resolved locale, else `'en-GB'`), `IMPERIAL_REGIONS`, `didOfUri(uri)`,
`UNIT_WORDS`, `WORD_TO_UNIT`, `FAMILY_DIMENSION`.

Out-of-scope deps: `spaceUri.isSpaceUri`, `spaceUri.parseSpaceUri` (01
`SpaceURI`), `duration.clockText` (04).

### 1.2 `figures.js`

The one adapter every screen and model prints and takes figures through
(architecture rule 11). `t` is a store record `{ uri, value }` or a bare value;
`opts` carries `field` (a column key or `{ rollup: key }`), `system`, `owner`,
`unit`, `trim`, `bare`.

| Export | Signature | Purpose |
|---|---|---|
| `measureFor` | `(t, opts = {}) → measure \| null` | `units.measureOf(t, opts.field \|\| null)` |
| `isMeasured` | `(t, opts = {}) → boolean` | `!!measureFor` |
| `recordScale` | `(t, opts = {}) → 0…6` | the dimension's scale, else the holder's `Number(scale)` clamped |
| `figureUnit` | `(t, opts = {}) → string` | the reader's unit id, else the holder's free-text unit |
| `figureDecimals` | `(t, opts = {}) → number` | the reader's unit's places, else `min(recordScale, 3)` |
| `figureStep` | `(t, opts = {}) → number` | the reader's unit's step, else `1 / 10^recordScale` |
| `recordToDisplay` | `(t, record, opts = {}) → number \| null` | a record (real base) number to the reader's number |
| `displayToRecord` | `(t, display, opts = {}) → number \| null` | the reader's number to a record (real base) number |
| `storedToDisplayNumber` | `(t, stored, opts = {}) → number \| null` | a stored integer to the reader's number |
| `displayToStoredNumber` | `(t, display, opts = {}) → integer \| null` | the one way a typed figure enters a record |
| `measuredFigure` | `(t, record, opts = {}) → string \| null` | "5.23 km"; `null` for free text |
| `measuredFigureStored` | `(t, stored, opts = {}) → string \| null` | the same from a stored integer |
| `pickName` | `(t, pick, opts = {}) → string \| null` | a quick pick's own words, or `null` to print its figure |
| `displayNumberText` | `(t, display, opts = {}) → string` | a display number at the reader's places, no unit |

Private but load-bearing: `holderOf(t, field)`, `FIGURE_TEXT`
(`/^[+\-−]?\s*\d[\d.,]*\s*[^\s\d]*$/u`).

Out-of-scope deps: `scale.fromStored`, `scale.toStored` (01).

### 1.3 `figureHelpers.js`

| Export | Signature | Purpose |
|---|---|---|
| `measuredOf` | `(t, curRecord, targetRecord, opts = {}) → string \| null` | "14.10 of 20 km" |
| `measuredChange` | `(t, fromRecord, toRecord, opts = {}) → { zero, sign, text, display } \| null` | a change as the reader reads it |
| `itemTracker` | `(item) → { uri, value }` | the figures holder for a feed item |
| `goalFigureOpts` | `(t, goal = valueOf(t).goal) → opts \| null` | the figures opts for a goal's figures, `null` when they don't convert |
| `statusFigureOpts` | `(t, status, goal = valueOf(t).goal) → opts \| null` | the same for a derived goal status |
| `goalStoredScale` | `(t, goal) → number` | the scale a goal's figures are stored at (`trackerSettings.goalScaleOf`'s copy) |
| `goalFigure` | `(t, goal, raw, opts = {}) → string \| null` | a stored goal figure as the reader reads it |
| `goalTyped` | `(t, goal, display, opts = {}) → integer \| null` | a typed goal figure to its stored integer |
| `inputText` | `(t, display, opts = {}) → string` | a display number as an input field's text (ungrouped) |
| `typedToStored` | `(t, display, { seeds = [], ...opts } = {}) → integer \| null` | a typed number to the stored integer, keeping a seed's |
| `storedDelta` | `(t, display, opts = {}) → integer \| null` | a typed amount to add, as a stored delta |
| `storedZero` | `(t, opts = {}) → number` | the stored integer a reader's 0 is: 0, but -1778 for 0 °F |
| `pickReading` | `(t, pick, opts = {}) → number` | a quick pick's stored figure as the reading it prints from: an add pick counted from the reader's 0 |

Private but load-bearing: `valueOf(t)`, `finite(x)`.

Out-of-scope deps: `scale.fromStored`, `scale.toStored` (01); 04
`GoalStatus`'s `type` and `unit` (read here; 04 builds `GoalStatus`, in
`Util/Goals/GoalEngine.swift`).

### 1.4 `measureRecord.js`

| Export | Signature | Purpose |
|---|---|---|
| `cleanMeasure` | `(substrate, value) → value` | a tracker record's value with `dimension`/`unitOverride` kept only where they measure; the same object when nothing changes |

Private but load-bearing: `isObject`, `withoutMeasure(spec)`,
`cleanSpec(spec, allowed)`, `cleanRollup(r)`, `mapSame(list, fn)`,
`numberColumn(f)`, `amount(v)`.

### 1.5 `trackerMetrics.js` (1264 lines; 44 exports)

`t` is a store record `{ uri, substrate, value }` or a draft spec of the
same shape (05 `trackerForm.previewTracker`); `metric` one `#metric` object;
`opts` carries `system` and `owner` (the only keys read: `viewerOpts`), plus
`now` and `live` where named.

| Export | Signature | Purpose |
|---|---|---|
| `MAX_METRICS` | `8` | the lexicon's `maxLength` |
| `METRIC_BASES` | `['value', 'field', 'rollup', 'count', 'ratio']` | `basis` knownValues |
| `METRIC_AGGREGATIONS` | `['sum', 'mean', 'max', 'min', 'latest', 'count']` | `aggregation` knownValues |
| `METRIC_PERIODS` | `['day', 'week', 'month', 'year', 'all']` | `period` knownValues |
| `METRIC_SUBSTRATES` | `['number', 'time', 'dataset']` | the lexicons carrying `#metric` |
| `BASES_FOR` | `{ number: ['value', 'count'], time: ['value', 'count'], dataset: ['field', 'rollup', 'count', 'ratio'] }` | the bases each substrate reads |
| `PERIOD_WORDS` | `{ day: 'today', week: 'this week', month: 'this month', year: 'this year', all: 'all time' }` | a period in a sentence |
| `PERIOD_OPTIONS` | `[{ id, label }]`: Today, This week, This month, This year, All time | Over's choices |
| `AGGREGATION_OPTIONS` | `[{ id, label }]`: sum Total, mean Average, max Most, min Least, latest Latest | How's choices (never `count`) |
| `IMPLIED_AGGREGATION` | `{ count: 'count', ratio: 'sum' }` | what count and ratio write |
| `SERIES_LENGTH` | `{ day: 7, week: 8, month: 6, year: 5, all: 12 }` | bars in a series (`all` draws months) |
| `RATIO_SCALE` | `6` | a ratio target's scale |
| `metricsOfferedFor` | `(substrate, inputMethod) → boolean` | does this substrate and input take metrics |
| `offersMetrics` | `(t) → boolean` | the same for a tracker |
| `metricsOf` | `(t) → metric[]` | its metrics as stored, objects only, at most 8; one frozen `[]` for none |
| `durationUnitSeconds` | `(unit) → number \| null` | seconds in a duration column's unit word (09 `workout.timeUnitSeconds`) |
| `columnSeconds` | `(field, tracker = null) → number \| null` | seconds per record unit of a column, or null |
| `metricProblem` | `(t, metric) → { code, name } \| null` | what is wrong, or null when it computes |
| `isBrokenMetric` | `(t, metric) → boolean` | `!!metricProblem` |
| `ratioKind` | `(t, metric) → 'pace' \| 'speed' \| 'ratio'` | a ratio's reading |
| `metricKind` | `(t, metric) → kind \| null` | count, duration, pace, speed, ratio, measure or number |
| `metricFigureOpts` | `(metric) → {} \| { field } \| { field: { rollup } }` | the figures opts that print it |
| `metricTargetScale` | `(t, metric) → number` | the scale its target is stored at |
| `metricWindow` | `(period, now = new Date()) → { from, to } \| null` | a period's inclusive day keys; null for `all` |
| `metricTargetSpec` | `(t, metric, opts = {}) → spec \| null` | how a target is typed (unit, step, decimals, scale, direction…) |
| `metricTargetToDisplay` | `(t, metric, stored, opts = {}) → number \| null` | a stored target as the number typed |
| `metricTargetInputText` | `(t, metric, stored, opts = {}) → string` | a stored target as an input's text ("6.21", "5:30") |
| `metricTargetToStored` | `(t, metric, display, opts = {}) → integer \| null` | a typed target to its stored integer (`opts.seeds`, `opts.seed`) |
| `metricTargetText` | `(t, metric, stored, opts = {}) → string` | a stored target as a reader reads it ("10 km", "5:30 /km") |
| `parsePace` | `(text) → seconds \| null` | a typed pace to seconds per the pace's distance |
| `paceText` | `(seconds) → string` | seconds as a pace's clock text (04 `clockText`) |
| `metricGoalOf` | `(metric) → { targetValue, direction } \| null` | a usable reach target, else null |
| `deriveMetric` | `(t, entries, metric, opts = {}) → derived` | one metric worked out for a viewer |
| `deriveMetrics` | `(t, entries, opts = {}) → derived[]` | every metric, in order; the frozen `[]` for none |
| `metricOptions` | `(t) → option[]` | What it counts, in the editor's order |
| `metricOptionId` | `(metric) → string` | the option id a metric reads as |
| `metricCategories` | `(t) → string[]` | a time tracker's categories with text |
| `withMetricOption` | `(metric, option) → metric` | a metric switched to another What it counts |
| `suggestedLabel` | `(t, metric) → string` | the name offered until one is typed |
| `metricKeyFrom` | `(label) → string` | a key made from a label, at most 64 characters |
| `newMetricKey` | `(label, existing = []) → string` | a key unique among `existing` (metrics or keys) |
| `freshAggregation` | `(t, option) → aggregation` | How a fresh metric on an option starts |
| `newMetric` | `(t, existing = []) → metric \| null` | the first option, this week, a fresh How, its name and key |
| `cleanMetrics` | `(list, { keepUnknown = false } = {}) → metric[]` | metrics as a record takes them |

Private but load-bearing: `NO_METRICS` (one frozen `[]`), `SIGNED`
(temperature, elevation), `PERIOD_DAYS` (`{ day: 1, week: 7, month: 31,
year: 366 }`), `BUCKET_AGG` (latest → `'last'`), `POSSESSIVE`
(`'Today’s'`, `'This week’s'`, `'This month’s'`, `'This year’s'`),
`valueOf(t)` (`t.value` when an object, else `{}`), `round2`, `withUnit`,
`lowerFirst`, `capFirst`, `hasText`, `columnOf`, `rollupOf`, `typeOf`,
`isNumericColumn`, `isDistanceColumn`, `rollupAst`, `readsTemperature`,
`fieldReal`, `pointsOf`, `inWindow`, `fold`, `sumsUp`, `systemOf`,
`viewerOpts`, `plainRatio`, `printerOf`, `unitBag`, `paceWords`, `typedText`,
`shape` (04 `goals.js`'s R12 builder, copied), `clamp01`, `statusOf`,
`periodEnd`, `longLabel`, `seriesOf`, `HOW`, `ORDER` and `ordered`,
`SUP_MAX`, `SUP_MIN`, `ALONE`, `dimensionOf`, `workoutSuperlative`,
`READINGS`, `goalTotals`, `segmenter` and `clampText` (its own copy of 05
`trackerDraft.clampText`), `cleanGoal`.

Out-of-scope deps: 01 `scale.fromStored`/`toStored`; 04 `format.formatNum`,
`analytics.buckets`/`bucketLabel`, `dataset` (`NUMERIC_FIELD_TYPES`,
`fieldScalesOf`, `rollupAstsFor`, `rowRollup`), `dates` (`dayKey`,
`parseDayKey`, `shortDate`, `weekWindow`, `weekdayName`), `duration`
(`formatDurationPadded`, `clockText`, `parseClock`), `readings`
(`fmtReal`, `fmtShort`); 05 `connection.unitFor`; 01 `kinds.substrateOf`; 09
`workout` (`isMovingField`, `isWorkout`, `movingUnitSeconds`,
`paceDistanceFor`, `sportOf`, `timeUnitSeconds`); this spec's `figures.js`,
`figureHelpers.inputText` and `units.js` (`DIMENSIONS`, `SYSTEMS`, `UNITS`,
`decimalsFor`, `formatPace`, `formatSpeed`, `stepFor`, `toBase`,
`toDisplay`, `viewerSystem`).

Its callers: 05 `trackerPage` (`PERIOD_WORDS`, `deriveMetric`,
`deriveMetrics`, `metricsOf`), 05 `boardTiles` (`deriveMetrics`,
`metricsOf`), 05 `trackerDraft` (`cleanMetrics`, `suggestedLabel`), 05
`trackerForm` (`isBrokenMetric`), 08 `fieldPrivacy` (`metricProblem`,
`suggestedLabel`), 02 `trackerStore` (`isBrokenMetric`), this spec's
`metricForm.js`, and 12's screens: History and the page (`metricsOf`,
`isBrokenMetric`), someone else's tracker (`metricsOf`), the columns editor
(`durationUnitSeconds`), the Metrics editor (`AGGREGATION_OPTIONS`,
`MAX_METRICS`, `PERIOD_OPTIONS`, `metricCategories`, `metricOptionId`,
`metricOptions`, `metricProblem`, `suggestedLabel`).

### 1.6 `metricForm.js` (442 lines; 16 exports)

The Metrics editor's model. `spec` is the tracker as Save would leave it
(05 `trackerForm.previewTracker` over the settings patch); every figure is
the owner's (`{ system, owner: true }`).

| Export | Signature | Purpose |
|---|---|---|
| `METRIC_LABEL_MAX` | `64` | a name's graphemes (and 640 UTF-8 bytes, private) |
| `metricsSectionOffered` | `(spec, metrics = []) → boolean` | is the Metrics section offered |
| `addMetric` | `(spec, metrics, { entries = null, now = new Date() } = {}) → { metrics, added } \| null` | Add a metric, skipping what the page already prints |
| `moveMetric` | `(metrics, index, delta) → metrics` | Move up (-1) or down (+1); the same array when it can't |
| `removeMetric` | `(metrics, index) → { metrics, removed: { metric, index } \| null }` | Remove, with what Undo needs |
| `restoreMetric` | `(metrics, removed) → metrics` | Undo a removal |
| `labelFollows` | `(spec, metric) → boolean` | does the name still follow its choices |
| `editMetric` | `(spec, metric, change = {}) → metric` | one edit: option, choice, aggregation, period or label |
| `targetOf` | `(spec, metric, { system } = {}) → { direction, display, text, spec }` | a target as its row edits it |
| `setMetricTarget` | `(spec, metric, { direction, display } = {}, { system } = {}) → metric` | set, flip or remove a target |
| `startTarget` | `(spec, entries, metric, direction, { now = new Date(), system } = {}) → metric` | a first target from the reading, else a default |
| `metricProblemWords` | `(problem) → string` | a problem in its row's words |
| `metricRowMeta` | `(spec, entries, metric, { now = new Date(), system } = {}) → string` | the line under a row |
| `METRIC_PRIVATE_NOTE` | `'Its name and target stay in the public record.'` | said after a private metric's reading |
| `metricPrivacyLine` | `(spec, metric, name = null) → string` | an open row's reading line (P8.3) |
| `metricsOnInputSwitch` | `(metrics, from, to) → metrics` | a number tracker's metrics when Logged as changes |

Private but load-bearing: `METRIC_LABEL_BYTES` (640), `IMPLIED` (count,
ratio), `ADD_PERIODS` (`['week', 'month', 'year', 'all', 'day']`),
`readsAs`, `viewer(system)`, `withoutGoal`, `directionOf`,
`DEFAULT_DISPLAY` (`{ count: 1, duration: 3600, pace: 300, speed: 20 }`),
`stepPlaces`, `readsHeldValue`, `PROBLEM_WORDS`, `AMOUNTS`, `asAmount`.

Out-of-scope deps: 05 `trackerPage.figureSpec`/`repeatsFigure`, 05
`trackerDraft.clampText`, 08 `fieldPrivacy` (`hasFieldVisibility`,
`metricInputs`, `metricReadsPrivate`, `metricVisibilityWords`,
`partKeysOf`), 01 `scale.toStored`; everything else from `trackerMetrics.js`.

Its callers are 12's: the settings page (`metricsSectionOffered`), Logged as
(`metricsOnInputSwitch`) and the Metrics editor (the rest).

---

## 2. Semantics and gotchas the port must preserve

### 2.1 `units.js`

#### 2.1.1 Inputs, outputs and coercions (all of this spec)

- **`Number(x)`** is 01 `jsNumber(_ v: JSONValue?)`: `nil` (undefined) →
  NaN, `.null` → 0, `""` and `" "` → 0, `"3.1"` → 3.1, `"1,650"` → NaN,
  `true` → 1. Every function below whose JS coerces with `Number(x)` takes
  `JSONValue?` so that the null/undefined/string cases stay exact, and has a
  `Double` overload that forwards `.double(x)` for the common call.
- **`x == null`** (JS loose null) is `v == nil || v == .null`.
- **`finite(x)`** (figureHelpers only) is `x != null && x !== '' &&
  Number.isFinite(Number(x))`: `""` is not finite, `" "` is (it reads 0).
  `figures.js` has no such guard, so there `""` reads as 0 (5.2).
- A JS `null` result is Swift `nil`. A stored integer result is `Int?`: `nil`
  where JS would return a non-finite number or one past `Int`'s range (01
  `toStored`'s rule); `Math.round` of `-0.5` is `-0` in JS and `0` in Swift,
  which serialises the same.
- A unit id argument is `String?` resolved with `MeasureUnit.named(_:)`
  (3.2: the case whose raw value has the id's exact UTF-8 bytes, else
  nil). The JS looks it up as an object key (`UNITS[unitId]`); no
  reachable id is an `Object.prototype` name, so own-key lookup is the
  intended behaviour.

#### 2.1.2 The tables

`UNITS`, in key order (= `MeasureUnit.allCases` = the lexicons'
`unitOverride` knownValues). `toBase(1)` and `fromBase(1)` are the JS
results, printed by `jsNumberString`.

| Id | Family | System | Decimals | Step | Words | Factor | `toBase(1)` | `fromBase(1)` |
|---|---|---|---|---|---|---|---|---|
| `km` | m | metric | 2 | 0.1 | kilometres | 1000 | 1000 | 0.001 |
| `m` | m | metric | 0 | 1 | metres | 1 | 1 | 1 |
| `cm` | m | metric | 1 | 0.5 | centimetres | 0.01 | 0.01 | 100 |
| `mm` | m | metric | 1 | 0.5 | millimetres | 0.001 | 0.001 | 1000 |
| `mi` | m | imperial | 2 | 0.1 | miles | 1609.344 | 1609.344 | 0.0006213711922373339 |
| `yd` | m | imperial | 0 | 1 | yards | 0.9144 | 0.9144 | 1.0936132983377078 |
| `ft` | m | imperial | 0 | 1 | feet | 0.3048 | 0.3048 | 3.280839895013123 |
| `in` | m | imperial | 1 | 0.5 | inches | 0.0254 | 0.0254 | 39.37007874015748 |
| `kg` | g | metric | 1 | 0.1 | kilograms | 1000 | 1000 | 0.001 |
| `g` | g | metric | 0 | 1 | grams | 1 | 1 | 1 |
| `lb` | g | imperial | 1 | 0.1 | pounds | 453.59237 | 453.59237 | 0.002204622621848776 |
| `oz` | g | imperial | 1 | 0.1 | ounces | 28.349523125 | 28.349523125 | 0.035273961949580414 |
| `ml` | ml | metric | 0 | 10 | millilitres | 1 | 1 | 1 |
| `L` | ml | metric | 2 | 0.1 | litres | 1000 | 1000 | 0.001 |
| `fl oz` | ml | imperial | 1 | 1 | fluid ounces | 29.5735295625 | 29.5735295625 | 0.033814022701843 |
| `°C` | C | metric | 1 | 0.1 | degrees Celsius | 1 | 1 | 1 |
| `°F` | C | imperial | 1 | 0.1 | degrees Fahrenheit | (affine) | -17.22222222222222 | 33.8 |
| `km/h` | mps | metric | 1 | 0.1 | kilometres an hour | `1 / 3.6` | 0.2777777777777778 | 3.5999999999999996 |
| `mph` | mps | imperial | 1 | 0.1 | miles an hour | 0.44704 | 0.44704 | 2.2369362920544025 |

`DIMENSIONS`, in key order (= `MeasureDimension.allCases` = the lexicons'
`dimension` knownValues = the consumer's set and sql/025's lists, sorted
differently in none of them):

| Id | Label | Base | Scale | Metric | Imperial | Units (picker order) | Counterpart |
|---|---|---|---|---|---|---|---|
| `distance` | Distance | m | 3 | km | mi | km, mi, m, yd | km→mi, mi→km, m→yd, yd→m |
| `elevation` | Elevation | m | 3 | m | ft | m, ft | m→ft, ft→m |
| `length` | Length | m | 4 | cm | in | cm, in, mm, m, ft | cm→in, in→cm, mm→in, m→ft, ft→m |
| `mass` | Weight | g | 1 | kg | lb | kg, lb, g, oz | kg→lb, lb→kg, g→oz, oz→g |
| `volume` | Volume | ml | 1 | ml | fl oz | ml, L, fl oz | ml→fl oz, L→fl oz, fl oz→ml |
| `temperature` | Temperature | °C | 2 | °C | °F | °C, °F | °C→°F, °F→°C |
| `speed` | Speed | m/s | 3 | km/h | mph | km/h, mph | km/h→mph, mph→km/h |

- Speed's base `m/s` is **not** a unit in `UNITS`, so `toBase(x, 'm/s')` is
  `null` (the MCP copy accepts `m/s` as `lin(1)`; the app does not). Swift
  keeps `MeasureDimension.base` a `String` for that reason.
- `DIMENSION_ORDER` (distance, mass, volume, length, elevation, temperature,
  speed) is the Measures picker's order; the key order above is everywhere
  else (the lexicons, `allCases`).
- Mass's label is "Weight" (so 12's offer reads "Measure as weight").
- `°C` and `°F` carry U+00B0; `fl oz` has one U+0020.

#### 2.1.3 Conversions

```
lin(f) = { toBase: x => x * f, fromBase: x => x / f }      // f computed once: 1 / 3.6 for km/h
°F     = { toBase: f => ((f - 32) * 5) / 9, fromBase: c => (c * 9) / 5 + 32 }

toDisplay(realBase, unitId):    u = UNITS[unitId]; n = Number(realBase); !u || !isFinite(n) → null; u.fromBase(n)
toBase(realDisplay, unitId):    u = UNITS[unitId]; n = Number(realDisplay); !u || !isFinite(n) → null; u.toBase(n)
storedToDisplay(stored, m, o):  !m → null; n = Number(stored); !isFinite(n) → null
                                unit = o.unit || displayUnit(m, o); toDisplay(n / 10 ** m.scale, unit)
displayToStored(real, m, o):    !m → null; unit = o.unit || displayUnit(m, o); base = toBase(real, unit)
                                base == null → null; Math.round(base * 10 ** m.scale)
storedToBase(stored, m):        n = Number(stored); !m || !isFinite(n) → null; n / 10 ** m.scale
```

- `Number(null)` is 0, so `toDisplay(null, 'km')` is 0 and
  `displayToStored(null, temperature, { unit: '°F' })` is -1778 (0 °F);
  `Number(undefined)` is NaN, so `toDisplay(undefined, 'km')` is `null`.
- `10 ** scale` is `Scale.pow10[scale]` (exact powers of ten); divide by it,
  never multiply by `0.001`.
- `storedToDisplay` checks `!measure` before the number, `storedToBase` checks
  both together; both give `nil` either way.

#### 2.1.4 Systems, the viewer and the device default

```
viewer = { system: null, did: null }
setUnitsViewer({ system, did } = {}):
  system !== undefined → viewer.system = SYSTEMS.includes(system) ? system : null
  did !== undefined    → viewer.did = typeof did === 'string' && did ? did : null
viewerSystem() = viewer.system || defaultSystem(deviceLocale())
viewerDid()    = viewer.did

IMPERIAL_REGIONS = { US, LR, MM, PR, GU, VI, AS, MP, UM }
defaultSystem(locale):
  tag = String(locale || '').trim(); !tag → 'metric'
  try   { loc = new Intl.Locale(tag); region = loc.region || loc.maximize().region || '' }
  catch { m = /[-_]([A-Za-z]{2})\b/.exec(tag); region = m ? m[1] : '' }
  IMPERIAL_REGIONS.has(region.toUpperCase()) ? 'imperial' : 'metric'
resolveSystem(pref, locale) = SYSTEMS.includes(pref) ? pref : defaultSystem(locale)
systemFromPreference(pref)  = resolveSystem(pref, deviceLocale())
```

- **Who fills the registry.** `units.js`'s comments say
  `app/effects/PreferencesSync.jsx`; at HEAD it is the store:
  `trackerStore.set()` calls `syncUnitsViewer()` before notifying listeners
  (so a screen re-rendering on a change of the Units setting already reads the
  new system), and so do `initTrackers` and the sign-out reset (P9.1,
  web `2ac5180`: a switch of account reloads, and the next account's
  `initTrackers` sets its DID). `syncUnitsViewer` sets `{ system:
  systemFromPreference(preferences.units), did: did || null }` when
  `pref|did` changed. Signed out (a public page) the DID is null and the
  system is the device's. `PreferencesSync.jsx` does not touch units.
- **Swift (C-156).** No registry. `UnitsViewer { system: UnitSystem; did:
  String?; locale: Locale }` is a value; 02's `TrackerStore` exposes `var unitsViewer:
  UnitsViewer { UnitsViewer(system: Units.systemFromPreference(preferences
  units raw, locale: clock.locale), did: did, locale: clock.locale) }`, an `@Observable`-tracked
  computed property, so a view reading it re-renders when the Units setting
  or the account changes. The store also re-reads it when
  `NSLocale.currentLocaleDidChangeNotification` fires (the JS reads the
  device locale on every call; 02's `localeChanged()` bumps the observed
  `localeRevision`, C-122). Every function that falls back to the
  registry takes `viewer:` (or `system:`) without a default. An account
  change (P9.1, 03 §2.2a) rebinds the same store in process (02
  C-127): its `did` and `preferences` become the next account's, so
  the computed viewer follows with nothing to reset, and an owner's pin
  (2.1.6) reads only while its owner is the account bound. Nothing in
  this spec holds a viewer across calls.
- **The device's region on iOS (C-158).** The web reads
  `navigator.language`; iOS reads the Region setting:
  `deviceSystem(locale:)` = `locale.region?.identifier`, when there is
  one, against the table (imperial when listed, else metric); with no
  region, `defaultSystem(identifier: locale.identifier)`. (Read as
  "imperial when listed, else `defaultSystem`", `en_US@rg=gbzzzz` would be
  imperial, GB not listed and the scan finding US; 5.1.11 says metric.)
  `Locale.region` honours the
  `rg` extension (`en_GB@rg=uszzzz` reads imperial) where the web's
  `Intl.Locale.region` ignores it (`en-GB-u-rg-uszzzz` reads metric through
  `defaultSystem`). Never `Locale.measurementSystem`: on Linux Foundation
  `my_MM` reports `uksystem` and `es_PR`, `en_GU`, `en_VI`, `en_AS`, `en_MP`
  and `en_UM` report `metric` (all imperial in the table), and it also follows
  the iOS Measurement System setting, which the web cannot see (I-66).
- **`defaultSystem(identifier:)` in Swift** (built at K2.1a, as the JS
  reads `new Intl.Locale(tag)`). `tag` = 06 `JSText.trim`; empty → metric.
  When `Intl.Locale` accepts the tag (a structurally valid BCP 47 tag:
  `LocaleTag.parse` checks `unicode_language_id`, no repeated variant or
  singleton, the `-u` and `-t` grammars and `-x`, as V8 does), the region
  is its region subtag, canonicalized (`BU` and `104` → MM; `JT`, `MI`,
  `PU`, `WK` and `581` → UM; `840` → US; `430` → LR; `630` → PR; `316` →
  GU; `850` → VI; `016` → AS; `580` → MP; `582` and `PC` → the language's
  likely region when it is FM, MH, MP or PW, else FM: `cal-582` is MP and
  imperial, `en-582` FM); with no region subtag, the region of
  `Locale.Language(identifier: language[-script]).maximalIdentifier`
  (likely subtags: `en` → `en-Latn-US`, `my` → `my-Mymr-MM`, `und` →
  `en-Latn-US`, `zh-Hant` → `zh-Hant-TW`), a deprecated language code
  first read as its CLDR replacement (the 13 that change the system:
  `ayx bur ccq cka cmk esk gbo kdv kpp mof umu xpe ybd`; `bur` → `my` →
  MM), and none when there is no likely region. Only a tag `Intl.Locale`
  refuses reads the JS fallback scan: the first `-` or `_` followed by two
  ASCII letters followed by the end or a character outside
  `[A-Za-z0-9_]` (so `zz-x-us` is metric, a valid tag with no region;
  `en-USA` and `en_US_POSIX` are metric, refused and no match;
  `de-US-1901-1901` and `en-US-u` are refused and scanned, imperial).
  Uppercase it and look it up. Foundation's likely subtags may lag Node's:
  `aes`, `kro`, `nxk`, `stu` and `pli-Mymr` have no likely region (or IN)
  in Linux Foundation's ICU, where Node 22 (ICU 78.3, CLDR 48) reads them
  imperial; they are left as they are (matching would mean shipping CLDR's
  likelySubtags) and not pinned, since the answer moves with the ICU
  version. This reproduces the 32 JS vectors of 5.1.11 and the Node rows
  `UnitsTests.defaultSystems` adds (5.1.11).
- `resolveSystem(pref, identifier:)` and `systemFromPreference(pref,
  locale:)` take the raw preference string (`preferences.units` is a
  knownValues string; anything else, `nil` included, falls through).

#### 2.1.5 A measure: `measureOf`, `measureOfSpec`, the owner

```
didOfUri(uri):
  s = String(uri || '')
  isSpaceUri(s) → author = parseSpaceUri(s)?.did || ''; author.startsWith('did:') ? author : null
  !s.startsWith('at://') → null          // after the space test: a space's address has no `at://`
  authority = s.slice(5).split('/')[0]; authority.startsWith('did:') ? authority : null

measureOf(tracker, fieldKey = null):
  !tracker → null
  value   = tracker.value is an object ? tracker.value : tracker
  ownerDid = didOfUri(tracker.uri) || (typeof tracker.did === 'string' ? tracker.did : null)
  holder = value
  if fieldKey is an object with a truthy .rollup:
    holder = (value.rollups || []).find(r => r && r.key === fieldKey.rollup) || null
  else if fieldKey (truthy):
    holder = (value.fields || []).find(f => f && f.key === fieldKey) || null
    holder && holder.type && holder.type !== 'number' → null
    m = measureOfSpec(holder, ownerDid)
    m && m.dimension === 'distance' && value.entryMode === 'workout' →
      reads = SPORT_DISTANCE_UNITS[value.sport]
      return reads ? { ...m, reads, trim: true } : { ...m, trim: true }
    return m
  else:
    value.inputMethod && value.inputMethod !== 'value' → null
    value.connection → null
  return measureOfSpec(holder, ownerDid)

measureOfSpec(spec, ownerDid = null):
  !spec || !isDimension(spec.dimension) → null
  { dimension, base: dim.base, scale: dim.scale,
    override: isUnitOf(spec.unitOverride, spec.dimension) ? spec.unitOverride : null,
    ownerDid: ownerDid || null }
```

- `fieldKey` `''` is falsy: it measures the tracker itself. `{ rollup: '' }`
  falls into the column branch with an object key and finds nothing: `null`.
  Swift: `FieldRef.column("")` behaves as no field; `.rollup("")` measures
  nothing.
- The rollup branch has no type gate and no input gate; the tracker-level
  branch's gates are truthiness tests (`inputMethod: ''` and `connection: ''`
  measure; `connection: {}` does not).
- A column's `type` gate is truthiness too: no type and `type: ''` measure.
- Only a workout's **distance** column gains `trim: true`, and only a swim's
  or a row's gains `reads`; an unknown sport (`kayak`) gets `trim` alone; an
  elevation column of a workout gets neither; a generic form's distance
  column gets neither.
- `SPORT_DISTANCE_UNITS` must agree with 09 `workout.SPORTS[*].distanceDisplay`
  (the JS asserts it in `check-workouts.mjs`; 09's tests carry it). Swift keys
  it by the raw sport string so that this file does not import 09.
- The owner: a public URI's authority when it is a DID (a handle authority
  gives `null`), a space record's author DID (the segment after the skey), a
  bare space URI gives `null`; else a string `did` on the passed object (a
  draft, a bare spec). `ownerDid || null`, so `""` is `null`.
- A pin that is not a unit of the dimension (`kg` on a distance) is no pin.

#### 2.1.6 `displayUnit`

```
displayUnit(measure, opts = {}):
  !measure || !isDimension(measure.dimension) → null
  system = SYSTEMS.includes(opts.system) ? opts.system : viewerSystem()
  owner  = typeof opts.owner === 'boolean' ? opts.owner
         : !!measure.ownerDid && measure.ownerDid === viewerDid()
  pin = measure.override
  pin && owner → pin
  own = (measure.reads && UNITS[measure.reads[system]] && measure.reads[system]) || dim[system]
  pin → UNITS[pin].system === system ? pin : dim.counterpart[pin] || own
  own
```

- A non-owner whose system is the pin's reads the pin itself (an imperial
  reader of a yd pin reads yd); otherwise its counterpart (a metric reader of
  a yd pin reads m). Every pin has a counterpart in the tables, so the `||
  own` fallback is unreachable today; keep it.
- A pinned swim read by an imperial non-owner follows the pin's counterpart,
  not `reads`: a km pin reads mi, an m pin reads yd (5.1.6).
- Signed out (`viewer.did` nil) nobody is the owner, so even your own pin
  reads as its counterpart until the session is known.

#### 2.1.7 Printing

```
formatNumberIn(realDisplay, unitId, { trim = false } = {}):
  n = Number(realDisplay); realDisplay == null || !isFinite(n) → ''
  formatPlaces(n, decimalsFor(unitId), { trim })                    // 04 §2.0.2: the reader's signs
formatMeasure(realBase, measure, opts = {}):
  !measure || realBase == null || !isFinite(Number(realBase)) → ''
  unit = opts.unit || displayUnit(measure, opts)
  trim = opts.trim != null ? !!opts.trim : !!measure.trim
  s = formatNumberIn(toDisplay(realBase, unit), unit, { trim })
  opts.bare ? s : `${s} ${unit}`
formatStoredMeasure(stored, measure, opts) = formatMeasure(storedToBase(stored, measure), measure, opts)
decimalsFor(u) = UNITS[u]?.decimals ?? 0;  stepFor(u) = UNITS[u]?.step ?? 1;  unitWords(u) = UNITS[u]?.words || u || ''
```

- Swift: `JSFormat.formatPlaces(_:_:trim:locale:)` over 06's `JSLocaleNumber`
  (C-159), in the viewer's locale. It must expand numbers at or past 1e21 as
  V8's ICU does: `formatNumberIn(1e21, 'm')` is
  `"1,000,000,000,000,000,000,000"`, not an exponent.
- An unknown unit (a free-text id such as `glasses`) prints at 0 places,
  rounding half away from zero: 5.5 → `"6"`.
- `trim` drops the zeros at the end of the decimals: `"10.10"` → `"10.1"`,
  `"100.00"` → `"100"`, `"1,000"` untouched. What rounds to zero has no minus
  (`-0.004 km` → `"0.00"`, trimmed `"0"`); `-1.5` keeps it (`"-1.50"`).
- `formatMeasure`'s trim: `opts.trim` wins when given (true or false), else
  the measure's own `trim` (a workout distance: `"10.2 km"`, `"10 km"`; with
  `trim: false` `"10.20 km"`).
- The separator is one U+0020; `bare` drops it and the unit.

#### 2.1.8 Pace and speed

```
paceUnit(system) = system === 'imperial' ? 'mi' : 'km'
formatPace(seconds, metres, opts = {}):
  s = Number(seconds); m = Number(metres)
  !isFinite(s) || !isFinite(m) || s <= 0 || m <= 0 → ''
  per   = (UNITS[opts.per] && opts.per) || paceUnit(valid opts.system or viewerSystem())
  count = isFinite(Number(opts.count)) && Number(opts.count) > 0 ? Number(opts.count) : 1
  clock = clockText(s / (m / (UNITS[per].toBase(1) * count))) || '0:00'
  opts.bare ? clock : `${clock} /${count !== 1 ? `${count} ` : ''}${per}`
formatSpeed(seconds, metres, opts = {}):
  s, m as above; !isFinite(s) || !isFinite(m) || s <= 0 || m < 0 → ''
  unit = DIMENSIONS.speed[valid opts.system or viewerSystem()]
  formatMeasure(m / s, measureOfSpec({ dimension: 'speed' }), { ...opts, unit })
```

- Keep the pace's expression tree: per-piece metres `toBase(1) * count`, then
  pieces `m / that`, then `s / pieces`, then 04 `DurationText.clockText`
  (rounds to whole seconds; `''` for 0 or less, hence `'0:00'`).
- The count prints through `jsNumberString` ("100", "2.5"); a count of 0,
  NaN or less reads per 1. A `per` that is not a unit id (`furlong`) is
  ignored.
- `formatSpeed` forces the system's speed unit: a caller's `unit` is
  overridden; its `trim` and `bare` pass through. Zero metres is a speed
  (`"0.0 km/h"`); zero seconds is not.
- Callers: 09 `workout.paceOf` / `speedOf` / `rowFigure` and
  `trackerMetrics`' pace and speed metrics (2.5.8).

#### 2.1.9 Record fields: `measureFields`, `pickedUnit`

```
measureFields(dimension, picked = null, system):
  !isDimension(dimension) → null
  out = { dimension, unit: dim.base, scale: dim.scale }
  sys = SYSTEMS.includes(system) ? system : 'metric'
  picked && isUnitOf(picked, dimension) && picked !== dim[sys] → out.unitOverride = picked
pickedUnit(spec, system):
  !spec || !isDimension(spec.dimension) → null
  isUnitOf(spec.unitOverride, spec.dimension) → spec.unitOverride
  DIMENSIONS[spec.dimension][SYSTEMS.includes(system) ? system : 'metric']
```

- A pin is written only when it differs from what the owner's own system
  would give them (`mi` on imperial writes no pin; `yd` on imperial does).
- Callers: 05 `trackerForm`, `trackerDraft`, `dataset` (the draft builders);
  the store forces the same `unit`/`scale` again through `cleanMeasure`.

#### 2.1.10 `recogniseUnit`

```
key = String(text || '').trim().toLowerCase().replace(/\s+/g, ' ')
!key → null; unit = WORD_TO_UNIT.get(key); !unit → null
hint && isUnitOf(unit, hint) → { dimension: hint, unit }
family m → FAMILY_DIMENSION[unit] || 'distance'; g → mass; ml → volume; C → temperature; mps → speed
isUnitOf(unit, dimension) ? { dimension, unit } : null
```

The word table (exact; the lookup is the whole key, no prefix or stemming):

| Unit | Words |
|---|---|
| `km` | km, kms, kilometer, kilometers, kilometre, kilometres |
| `mi` | mi, mile, miles |
| `m` | m, meter, meters, metre, metres |
| `yd` | yd, yds, yard, yards |
| `ft` | ft, foot, feet |
| `cm` | cm, cms, centimeter, centimeters, centimetre, centimetres |
| `mm` | mm, millimeter, millimeters, millimetre, millimetres |
| `in` | in, inch, inches |
| `kg` | kg, kgs, kilo, kilos, kilogram, kilograms |
| `g` | g, gram, grams, gramme, grammes |
| `lb` | lb, lbs, pound, pounds |
| `oz` | oz, ounce, ounces |
| `ml` | ml, milliliter, milliliters, millilitre, millilitres |
| `L` | l, liter, liters, litre, litres |
| `fl oz` | fl oz, floz, fl. oz, fluid ounce, fluid ounces |
| `°C` | °c, celsius, degc, deg c |
| `°F` | °f, fahrenheit, degf, deg f |
| `km/h` | km/h, kmh, kph, kmph |
| `mph` | mph, mi/h |

`FAMILY_DIMENSION` = km, mi, yd, m → distance; ft → elevation; cm, mm, in →
length.

- Trim and collapse are JS's (06 `JSText.trim`, `JSText.collapseWS`): U+00A0,
  U+3000 and U+FEFF are whitespace, U+0085 and U+200B are not
  (`"\u{0085}km"` → nil). `toLowerCase` is `String.lowercased()` (both are
  locale-independent Unicode lowercasing).
- A hint applies only when the unit belongs to it (`m` with hint `mass` is
  still distance; `ft` with hint `distance` is still elevation, because ft is
  not a distance unit). `m/s`, `k`, `c`, `f`, `hrs`, `min` are not units here.
- The callers only offer it (fact 9): 05 `trackerForm.remeasure` (a free-text
  unit typed before measuring comes back unless it names another unit), and
  12's "Measure as …" button in `FieldsEditor.jsx`, `InputFields.jsx` and
  `NewChallenge.jsx`, shown only while nothing is measured.

#### 2.1.11 Parity contracts

The native app writes records that four other readers decode. None of them
runs on iOS, but each fixes something the port must write byte for byte:

| Copy | What it holds | What the port must match |
|---|---|---|
| `mcp/src/units.js` | `TO_BASE` (the 19 `lin` factors and °F, plus `m/s` as `lin(1)`), `DIMENSIONS` (label, base, scale, units) | the factors as written (`1 / 3.6` for km/h), so an agent's log and a native log store the same integer (5.1.3) |
| `jetstream-consumer/src/collections.js` | `const DIMENSIONS = new Set(['distance', 'elevation', 'length', 'mass', 'volume', 'temperature', 'speed'])`; `unitCols` promotes `dimension` and the raw `unitOverride` only for an amount that is not connected; `challengeDimension` | the seven raw values, exactly (an unknown id is dropped to null and the tracker leaves the leaderboard) |
| `sql/025_units.sql` | two `IN ('distance', 'elevation', 'length', 'mass', 'volume', 'temperature', 'speed')` backfills; the leaderboard matches `(SELECT t.dimension …) IS NOT DISTINCT FROM c.dimension` and sums stored values unconverted | base-unit stored integers in `value`, so a native and a web log sum together |
| lexicons | `dimension` knownValues on `number`, dataset `#field` and `#rollup`, challenge `#template`, `#field` and `#rollup`; `unitOverride` (maxLength 16) on `number`, dataset `#field`, challenge `#field`; `preferences.units` `["metric", "imperial"]` | `MeasureDimension.allCases`, `MeasureUnit.allCases` and `UnitSystem.allCases` raw values, in order |

The store's `setUnits(system)` (02) writes `preferences.units` only for a
valid system; the lexicon says an absent value means the device's region
decides "(imperial for the US, Liberia and Myanmar)".

### 2.2 `figures.js`

```
holderOf(t, field):
  v = t?.value is an object ? t.value : t || {}
  field is an object with a truthy .rollup → (v.rollups || []).find(r => r && r.key === field.rollup) || {}
  field truthy → (v.fields || []).find(f => f && f.key === field) || {}
  v
measureFor(t, opts) = U.measureOf(t, opts.field || null)
recordScale(t, opts):
  m = measureFor(t, opts); m → m.scale
  s = Number(holderOf(t, opts.field).scale); isFinite(s) ? max(0, min(6, trunc(s))) : 0
figureUnit(t, opts):     m ? U.displayUnit(m, opts) : holderOf(t, opts.field).unit || ''
figureDecimals(t, opts): m ? U.decimalsFor(U.displayUnit(m, opts)) : min(recordScale(t, opts), 3)
figureStep(t, opts):     m ? U.stepFor(U.displayUnit(m, opts)) : 1 / 10 ** recordScale(t, opts)
recordToDisplay(t, record, opts):
  n = Number(record); record == null || !isFinite(n) → null; !m → n; U.toDisplay(n, U.displayUnit(m, opts))
displayToRecord(t, display, opts):
  n = Number(display); display == null || !isFinite(n) → null; !m → n; U.toBase(n, U.displayUnit(m, opts))
storedToDisplayNumber(t, stored, opts):
  n = Number(stored); stored == null || !isFinite(n) → null
  recordToDisplay(t, fromStored(n, recordScale(t, opts)), opts)
displayToStoredNumber(t, display, opts):
  n = Number(display); display == null || !isFinite(n) → null
  m → U.displayToStored(n, m, opts); else toStored(n, recordScale(t, opts))
measuredFigure(t, record, opts)       = m ? U.formatMeasure(record, m, opts) : null
measuredFigureStored(t, stored, opts) = m ? U.formatStoredMeasure(stored, m, opts) : null
pickName(t, pick, opts):
  label = String(pick?.label || '').trim(); !label → null
  !isMeasured(t, opts) → label; FIGURE_TEXT.test(label) ? null : label
displayNumberText(t, display, opts):
  n = Number(display); display == null || !isFinite(n) → ''
  m → U.formatNumberIn(n, U.displayUnit(m, opts), m.trim && opts.trim == null ? { ...opts, trim: true } : opts)
  formatPlaces(n, figureDecimals(t, opts), { trim: opts.trim })
```

- **`recordScale` is not `Scale.clamp`.** It coerces with `Number`: a scale
  `"2"` reads 2 and `true` reads 1, where 01 `Scale.clamp` gives 0 for both.
  9 clamps to 6, -1.5 to 0, 2.9 truncates to 2. Then `fromStored` and
  `toStored` clamp again (a no-op on 0…6).
- **`figureStep`** is a division: `1 / Scale.pow10[s]` (0.001 for 3, 0.000001
  for 6), not a literal table.
- **`figureUnit`'s free path** returns the holder's raw `unit` when truthy
  (`jsTruthy` then `jsString`), else `""`; a missing column and a tracker-level
  call on a dataset both give `""`.
- **`opts.unit`**: see fact 12. `recordToDisplay(run, 5000, { unit: 'km' })`
  for an imperial reader is 3.1068559611866697 (miles), while
  `displayToStoredNumber(run, 3.1, { unit: 'km' })` is 3100000 (kilometres).
- **`measuredFigure`'s record** goes into `formatMeasure`, which coerces with
  `Number`: `null` prints `""`, `""` prints `"0.00 km"`.
- **`displayNumberText`** never prints a unit. Measured: `formatNumberIn`
  with the measure's trim unless the caller said otherwise, so `-0.001 km`
  prints `"0.00"`. Free text: at `figureDecimals` places, trimmed when
  `opts.trim` is true, with no minus on what rounds to zero either (`-0.01`
  at one place prints `"0.0"`; it was `"-0.0"` until 26 December 2026).
- **`FIGURE_TEXT`** (`u` flag): an optional sign (U+002B, U+002D or U+2212),
  JS whitespace, one ASCII digit, then `[0-9.,]*`, JS whitespace, then a tail
  holding neither JS whitespace nor an ASCII digit, to the end. In JS `\d` is
  ASCII only even with `u`, so `"２ km"` (U+FF12) is not a figure; U+00A0 is
  `\s`, so `"5\u{00A0}km"` is. Swift implements it as a hand-written scan
  (sign?, whitespace*, digit, `[0-9.,]*`, whitespace*, then no whitespace and
  no ASCII digit to the end); the greedy scan is exact because the classes
  overlap only where both choices lead to the same result.
- `pickName`'s label: `pick?.label || ''` then `String(...)` (a number label
  5 is `"5"`, a 0 label is `""`), then JS trim. A free-text tracker keeps any
  label; a measured one keeps only a name.

### 2.3 `figureHelpers.js`

```
valueOf(t) = t?.value is an object ? t.value : t || {}
measuredOf(t, cur, target, opts):
  !isMeasured(t, opts) → null
  `${measuredFigure(t, cur, { ...opts, bare: true })} of ${measuredFigure(t, target, { ...opts, trim: true })}`
measuredChange(t, from, to, opts):
  !isMeasured(t, opts) → null
  display = (recordToDisplay(t, to ?? 0, opts) ?? 0) - (recordToDisplay(t, from ?? 0, opts) ?? 0)
  mag = displayNumberText(t, Math.abs(display), opts)
  { zero: mag === displayNumberText(t, 0, opts), sign: display < 0 ? '−' : '+', text: `${mag} ${figureUnit(t, opts)}`, display }
itemTracker(item):
  item?.tracker?.value → item.tracker
  { uri: item?.trackerUri || item?.uri || null,
    value: { inputMethod: item?.inputMethod || undefined, unit: item?.unit || '', scale: item?.scale || 0,
             dimension: item?.dimension, unitOverride: item?.unitOverride,
             fields: item?.fieldSchema || undefined,
             ...(item?.entryMode === 'workout' ? { entryMode: 'workout', ...(item.sport ? { sport } : {}) } : {}),
             ...(item?.trackerRecord?.connection ? { connection } : {}) } }          // Swift: the item's `connection`
goalFigureOpts(t, goal = valueOf(t).goal):
  !goal || !['reach', 'range', 'limit'].includes(goal.type) → null
  goal.basis === 'count' → null
  opts = basis 'field' ? { field: goal.key } : basis 'rollup' ? { field: { rollup: goal.key } } : {}
  isMeasured(t, opts) ? opts : null
statusFigureOpts(t, status, goal = valueOf(t).goal):
  !status || status.type === 'streak' → null; status.unit === 'days' || '%' → null
  goalFigureOpts(t, goal)
goalStoredScale(t, goal):
  goal?.basis === 'field' && goal.key → (v.fields || []).find(f => f && f.key === goal.key)?.scale || 0
  goal?.basis === 'count' || 'rollup' → 0
  v.scale || 0
goalFigure(t, goal, raw, opts):  o = goalFigureOpts(t, goal); !o → null
  measuredFigure(t, fromStored(Number(raw) || 0, goalStoredScale(t, goal)), { ...o, ...opts })
goalTyped(t, goal, display, opts): o = goalFigureOpts(t, goal); !o → null
  record = displayToRecord(t, finite(display) ? display : null, { ...o, ...opts }); record == null → null
  toStored(record, goalStoredScale(t, goal))
inputText(t, display, opts):  !finite(display) → ''
  String(Number(Number(display).toFixed(figureDecimals(t, opts))))
typedToStored(t, display, { seeds = [], ...opts }):
  !finite(display) → null; typed = inputText(t, display, opts)
  for seed of seeds: !seed || !Number.isInteger(seed.stored) → skip
    shown = seed.display ?? storedToDisplayNumber(t, seed.stored, opts)
    inputText(t, shown, opts) === typed → return seed.stored
  displayToStoredNumber(t, display, opts)
storedDelta(t, display, opts): !finite(display) → null
  displayToStoredNumber(t, display, opts) - displayToStoredNumber(t, 0, opts)
```

- **`measuredOf`** with a `null` current prints `" of 20 km"` (a leading
  space): keep it, the callers never pass null for a shown figure.
- **`measuredChange`** subtracts **display** numbers (a °F change is right:
  +1 °C reads `"1.8 °F"`, never `recordToDisplay(to - from)`). The sign is
  U+2212 `−` for a negative and `+` otherwise, including a change that prints
  as nothing; `zero` is true when the magnitude text has no digit 1 to 9 (20 g
  at one place of kg reads `"0.0 kg"`). `display` is the raw difference
  (0.01999999999999602 for 82400 → 82420 g).
- **`itemTracker`**: an item whose `tracker` has a `value` object is that
  tracker (any object is truthy in JS; a `RepoRecord` always has one). Else
  the holder is built from the item's denormalised fields under the
  **tracker's** URI (whose DID is the owner): keys absent in JS
  (`undefined`) are omitted in Swift; `unit` is always a string, `scale`
  always a number; `inputMethod: ''` is dropped; `fields` is kept even when
  empty (an empty array is truthy); `entryMode` and `sport` appear only for a
  workout, `connection` only for a tracker that counts itself (05 `unitFor`
  reads it). Never pass the item itself to the figures adapter: its `value` is
  the entry's figure. In Swift the item's fields come from 06's `FeedItem`
  through `FigureItemFields` (C-160).
- **`goalFigureOpts`** reads the goal's raw `type`, `basis` and `key` (JS
  presence semantics; 00 §3.2): a range with no basis on a dataset is a
  tracker-level check and does not measure.
- **The JS default argument** applies only to `undefined`: an explicit `null`
  goal is no goal. Swift has two overloads, one reading `t.value["goal"]`.
- **`goalStoredScale`** returns the raw scale in JS (`"2"` or `2.9` stay as
  they are); every caller (`goalFigure`, `goalTyped`, 06 `challengeEdit`, 06
  `groups`) passes it through `fromStored`/`toStored`, which clamp, so Swift
  returns `Scale.clamp` of it as an `Int`: identical at every call site.
- **`goalFigure`'s raw** is `Number(raw) || 0` (NaN and `"x"` read 0).
- **`inputText`** uses `toFixed` (01 `jsToFixed`, the binary value), not the
  locale rounding: `inputText(run, 1.005)` is `"1"` (`(1.005).toFixed(2)` is
  `"1.00"`) where `displayNumberText` prints `"1.01"`. Then `Number` then
  `String` (01 `jsNumberString`): `-0.001` is `"0"`, and `1e21` is `"1e+21"`
  because `toFixed` returns the exponent form at or past 1e21 (01 `jsToFixed`
  must do the same; C-159).
- **`typedToStored`'s seeds** are `{ stored, display? }`; a seed is skipped
  unless `stored` is a JS integer (`.int`, or a finite `.double` with no
  fraction: `Number.isInteger`, so an integral double past `Int` counts);
  `display` defaults when `null` or absent. The first match wins. A seed
  past `Int` (a JS integer such as 2^63 or 1e300) is still a seed: its
  shown figure is worked out from the raw value, and a match gives nil (the
  JS answer has no `Int`), never the next seed (built at K2.1a;
  `FigureHelpersTests.typedFigures`).
- **`storedDelta`** is the difference from zero, so an affine unit adds a
  true step: +1.8 °F is +100 (1 °C at scale 2), +1 °F is +56. Swift
  subtracts as the JS does, `Double(a) - Double(b)` (each is exact, as both
  came from a rounded double), nil past `Int`; exact `Int` subtraction
  differs in the low bits once the difference passes 2^53
  (62549994824590226 against the JS's 62549994824590224 at
  1125899906842624 °F, an imperial viewer).
- **`pickReading`** is `stored + storedZero` for a pick that adds, else
  `stored`: `{ value: 56, op: 'add' }` prints `1 °F`, never `33 °F`
  (`measuredFigureStored` over a difference would read it as a temperature).
- **Stored figures are `Int?`** in Swift (2.1.1): where the JS's stored
  integer is at or past 2^63 (an absurd input such as 1e300 typed), or
  NaN or ±∞, Swift gives nil (as `displayToStored` gives in the JS for
  NaN); where the JS's `Math.round` gives −0, Swift gives 0 (JSON writes
  both as 0). Both are pinned in `UnitsTests`, `FiguresTests` and
  `FigureHelpersTests`.

### 2.4 `measureRecord.js`

```
isObject(o) = !!o && typeof o === 'object' && !Array.isArray(o)
withoutMeasure(spec) = spec.dimension === undefined && spec.unitOverride === undefined ? spec
                     : copy without dimension and unitOverride
cleanSpec(spec, allowed):
  !isObject(spec) → spec
  !allowed || !isDimension(spec.dimension) → withoutMeasure(spec)
  badPin = spec.unitOverride !== undefined && !isUnitOf(spec.unitOverride, spec.dimension)
  spec.unit === dim.base && spec.scale === dim.scale && !badPin → spec
  out = { ...spec, unit: dim.base, scale: dim.scale }; badPin → delete out.unitOverride
cleanRollup(r):
  !isObject(r) → r
  dropPin = r.unitOverride !== undefined; dropDim = r.dimension !== undefined && !isDimension(r.dimension)
  neither → r; else a copy without what drops
numberColumn(f) = isObject(f) && (f.type == null || f.type === 'number')
amount(v)       = (v.inputMethod == null || v.inputMethod === 'value') && !v.connection
cleanMeasure(substrate, value):
  !isObject(value) || !substrate → value
  substrate === 'number' → cleanSpec(value, amount(value))
  out = withoutMeasure(value)
  dataset → fields: mapSame(cleanSpec(f, numberColumn(f))); rollups: mapSame(cleanRollup)
  game    → roundFields: mapSame(isObject(f) ? withoutMeasure(f) : f)
  out
```

- **Presence, not truthiness:** `withoutMeasure` and `badPin` test `!==
  undefined`, so a JSON `null` `dimension` or `unitOverride` counts as present
  and is removed. Swift: `value["dimension"] != nil` (absent vs present,
  `.null` included).
- **Strict equality** on `unit` and `scale`: `scale: "3"` is rewritten to the
  number 3. In Swift compare with `== .int(dim.scale)` (00 §3.1: a decoded
  `3.0` is already `.int(3)`) and `== .string(dim.base)`.
- **What survives where:** a number tracker keeps its measure only as an
  amount; every other substrate loses a top-level measure (time, list,
  project, and unknown substrates included); a dataset keeps a measure on
  number columns (untyped included) and forces their unit and scale; a
  rollup keeps a known dimension (with its `unit`/`scale` untouched) and never
  a pin; a game's round fields lose theirs. A time tracker's `fields` are not
  walked. `unit` and `scale` are never removed: a dropped measure leaves the
  base unit as a free-text unit ("m" at 3 on a counter).
- **"The same object when nothing changes"** becomes value equality in Swift
  (value types); `MeasureRecordTests` assert `==` where the bench asserts
  `===`. Non-object elements of `fields`/`rollups`/`roundFields` (a `null`)
  are kept as they are; a non-array `fields` is untouched.
- **Where it runs:** 02 `trackerStore.createTracker` (copies, challenge
  clones, first-run seeds; inside `cleanRoutes` and `cleanFieldPrivacy`) and
  02 `trackerStore.updateTracker` (`{ ...cur.value, ...fields }` cleaned
  before `cleanFieldPrivacy`). 02 `trackerStore.joinChallengeByClone` also
  forces the template dimension's `unit`/`scale` on a number amount's clone
  (else it drops the `dimension`) and strips each column's `unitOverride`
  before `createTracker` cleans it.
- **The column gate is not `measureOf`'s.** `numberColumn` asks `f.type ==
  null || f.type === 'number'`; `measureOf` asks `!f.type || f.type ===
  'number'` (truthiness). So a column with `type: ''` measures on screen but
  loses its `dimension` at the next create or update (5.4). Keep both tests
  as written (fact 6).

### 2.5 `trackerMetrics.js`

#### 2.5.1 Inputs and coercions

- `t` is a store record (`{ uri, substrate, value }`) or a draft spec of
  that shape (05 `trackerForm.previewTracker`). `valueOf(t)` is `t.value`
  when it is an object, else `{}`; the substrate is 01
  `kinds.substrateOf(t)` (`t.substrate ?? t.kind`). Swift: `TrackerRef?`,
  nil reading as `{}` with no substrate; every call into 07's first half
  passes `FigureHolder(t)`.
- `metric` is one `#metric` object; `isObj` is a non-null object that is
  not an array. Every export reads a non-object as `{}` or answers its "not
  a metric" value (`metricProblem` → `{ basis, '' }`, `metricKind` → null,
  `metricOptionId` → `''`, `suggestedLabel` → `"Total"`, or `"Total time"`
  on a time tracker). Swift takes
  `MetricDef?` (01's lens), nil for a non-object.
- `hasText(s)`: a JSON string with a character other than JS whitespace (06
  `JSText.trim(s) != ""`). A number, a bool or null has no text.
- Keys, bases, aggregations, periods, choices and column keys compare with
  JS `===` on the raw value: `" value "` is an unknown basis everywhere
  except `cleanMetrics`, which trims before it checks. Swift compares the
  raw JSON string (01 `MetricDef.basisRaw`, `aggregationRaw`, `periodRaw`;
  `choice`, `field`, `over` as read), never a trimmed or enum-parsed copy.
- `Number(x)` (a target, a field value, a typed amount) is 01 `jsNumber`:
  `" 12 "` → 12, `""` → 0, `true` → 1, `"0x10"` → 16, `"x"` → NaN. So a
  stored `targetValue: ""` is a usable target of 0 to `metricGoalOf`, while
  `cleanMetrics`' `cleanGoal` drops it (5.5.5, 5.5.7). `String(x)` (a problem's
  `name`, a label that is a number) is 01 `jsString`.
- `Math.round` is 01 `jsRound` (ties toward +∞: `-2.5` → `-2`).

#### 2.5.2 Which trackers carry metrics

`metricsOfferedFor(substrate, inputMethod)`: `time` and `dataset` → true; a
`number` tracker → true when its input method (a falsy one reads as
`value`) is `value`, `counter` or the retired `timer`; everything else
false (a yes or no, a rating, a list, a game, a project, an unknown or
missing substrate). Connected number trackers are offered: their entries
are real.

`metricsOf(t)`: one frozen `[]` when the tracker isn't offered or holds no
non-empty array; the stored array itself when it has at most 8 elements,
all objects; else the objects in order, cut to 8 (`[]` when none is an
object). So a yes or no whose record still lists metrics reads none on
every screen; only the editor shows them (`metricsSectionOffered`, 2.6.1).
Swift returns `[MetricDef]`; "the same array" becomes "equal".

#### 2.5.3 What is wrong with a metric, in order

`metricProblem(t, metric)` answers the first that applies, else null:

| # | When | `{ code, name }` |
|---|---|---|
| 1 | `metric` is not an object | `{ basis, '' }` |
| 2 | the tracker isn't offered (2.5.2) | `{ input, String(v.inputMethod \|\| substrate \|\| '') }` |
| 3 | `basis` isn't in `BASES_FOR[substrate]` | `{ basis, String(basis ?? '') }` |
| 4 | `period` isn't a known period | `{ period, String(period ?? '') }` |
| 5 | the basis implies no aggregation (not count, not ratio) and `aggregation` isn't one of the six | `{ aggregation, String(aggregation ?? '') }` |
| 6 | `choice` is neither null nor `''`, and the tracker is not a time tracker whose `categories` array holds it exactly | `{ choice, String(choice) }` |
| 7 | `field` basis and the column isn't numeric | `{ field, String(field ?? '') }` |
| 8 | `rollup` basis and the total is gone or doesn't parse | `{ rollup, String(field ?? '') }` |
| 9 | `ratio` basis: `field` isn't a numeric column; else `over` isn't | `{ field, … }`; `{ over, … }` |
| 10 | `aggregation === 'sum'` and it reads a temperature | `{ aggregation, 'sum' }` |

- A column (`columnOf`) is the first object in `fields` whose `key` equals
  the metric's exactly; a key without text finds none. Numeric means its
  `type` (a missing one reads `number`) is in 04
  `DatasetSchema.numericFieldTypes` (number, rating, duration, toggle).
- A total (`rollupAst`) is the first object in `rollups` with that key,
  parsed by 04 `DatasetSchema.rollupAsts([r], fieldKeys:)` with the keys
  of 04 `DatasetSchema.fieldScales(fields)`; no AST is gone.
- "Reads a temperature" (`readsTemperature`): the basis is value, field or
  rollup and 07 `Figures.measureFor(t, metricFigureOpts(metric))` has
  dimension `temperature`. Row 10 runs for any basis, so only those three
  can trip it.
- A choice of only spaces is not `''`, so it is checked and fails unless a
  category is spelled the same.

#### 2.5.4 Kind and the target's scale

`metricKind(t, metric)`: not an object → null; basis `count` → count;
`ratio` → `ratioKind`; any basis but value, field and rollup → null;
`aggregation === 'count'` → count; then by basis:

| Basis | Kind |
|---|---|
| value | `duration` on a time tracker; else `measure` when 07 `Figures.isMeasured(t)`, else `number` |
| field | `duration` when `columnSeconds(column, t)` is not null; else `measure` when `isMeasured(t, field: .column(key))`, else `number` |
| rollup | `measure` when `isMeasured(t, field: .rollup(key))`, else `number` |

`metricKind` does not ask `metricProblem`: a metric on a gone column reads
`number`, which is why a broken metric still gets a target spec and
`startTarget`'s default (2.6.3).

`ratioKind`: `pace` when the `field` column has seconds (`columnSeconds`)
and the `over` column is a distance (type `number`, or missing, with
`dimension: 'distance'`); `speed` when `field` is a distance and `over` has
seconds; else `ratio`.

`columnSeconds(field, tracker)`: null unless the column's type is
`duration`; a workout's moving column (09 `workout.isMovingField(tracker,
field)`) → 09 `workout.movingUnitSeconds(field)` (its unit word's seconds,
else 1); else `durationUnitSeconds(field.unit)`, which is 09
`workout.timeUnitSeconds` (fact 15's word table; null for any other word).

`metricFigureOpts(metric)`: `{ field: key }` for `field`, `{ field: {
rollup: key } }` for `rollup`, `{}` otherwise. Swift: `FigureOpts(field:
.column(key))`, `.rollup(key)`, or `.init()`; a key that is not a string
reads as no field.

`metricTargetScale(t, metric)`: 0 for kind count or duration; 6 for pace,
speed and ratio; 0 for a rollup basis; `Figures.recordScale(t, field:
.column(key))` for field; `Figures.recordScale(t)` otherwise (value, and a
null kind).

#### 2.5.5 Windows

`metricWindow(period, now)` gives inclusive local day keys (04
`Dates.dayKey`):

- `day`: `{ from: today, to: today }`.
- `week`: 04 `Dates.weekWindow(anchor: now, now: now)`, its first and
  seventh columns' keys (Monday to Sunday).
- `month`: the 1st to the last day (`new Date(y, m + 1, 0)`, so February
  2028 ends on the 29th).
- `year`: `"<year>-01-01"` to `"<year>-12-31"` (the year as `dayKey`
  writes it).
- `all`, or anything else: null, no window (every point).

Points are in the window when `from <= date <= to` as strings, so a date
key of another shape (an ISO time) still compares as text.

#### 2.5.6 Reading entries: the points

`pointsOf(t, entries, metric)` reads one point per entry, `{ date, value,
over, at }`:

1. Skip an entry whose `value.date` is not a non-empty string, and, when
   the metric names a choice (neither null nor `''`), one whose
   `value.choice` is not that choice exactly.
2. Read it by basis (a reading that is null, or not a finite number, skips
   the entry):
   - `count`: 1; on a time tracker only when `value.value` is a finite
     number (a time entry without one is no session).
   - `value` on a time tracker: `Number(value.value)` as stored (seconds,
     scale 0).
   - `value` on a number tracker: `fromStored(Number(value.value),
     recordScale(t))`.
   - `field`: the first `fields[]` item whose `key` is the column's (a
     later item with the same key is never read); its `value` must be
     non-null with `Number(value)` finite (a string `"140"` reads 140), else
     the entry is skipped; then `fromStored(Number(value), recordScale(t,
     field: key))`, times `columnSeconds` when that is not null.
   - `ratio`: the `field` reading and the `over` reading, each as `field`
     reads; both must be there, else the entry is skipped.
   - `rollup`: 04 `DatasetSchema.rowRollup(entry, ast:, fieldScales:)` (a
     row missing an input gives nothing, never 0).
3. `at` is `String(value.startedAt || value.createdAt || '')`.
4. Sort by `date`, then `at`, both with `localeCompare`. JS `sort` is
   stable, so entries equal on both keep their input order, which decides
   `latest` between two rows logged at the same instant. Swift:
   `stableSorted(by:)` with 01 `jsLocaleCompare` on both keys (00 C-19).

#### 2.5.7 Folding a window

`fold(points, metric)`: none → null; basis count or aggregation count →
the number of points; ratio → (sum of `value`) / (sum of `over`), null
when the denominator is 0 or the quotient isn't finite; otherwise by
aggregation over the values in sorted order: `mean` the sum divided by the
count, `max` and `min`, `latest` the last, and `sum` or anything else the
sum. Sums run left to right in that order (the vectors' last digits depend
on it: `5.566666666666666`).

`sumsUp(metric)`: basis count, or aggregation sum or count. Such a metric
reads an empty window as 0 against a target and draws 0 for an empty bar;
any other draws no bar (null).

#### 2.5.8 Printing

`printerOf(t, metric, kind, opts)` makes `{ text, bare, trim, unit(n),
base }` (`text` the figure with its unit, `bare` without, `trim` a
target's, `unit(n)` the unit a reader sees beside n, `base` the record unit
the status carries). `system` is `opts.system` when it is `metric` or
`imperial`, else the viewer's; `fo` is `metricFigureOpts(metric)` plus only
`system` and `owner` from `opts` (`viewerOpts`).

| Kind | `text` / `bare` / `trim` | `unit(n)` | `base` |
|---|---|---|---|
| count | 04 `JSFormat.formatNum(jsRound(n))` (device locale), all three | `''` | `''` |
| duration | 04 `DurationText.formatDurationPadded(jsRound(n))`, all three | `''` | `s` |
| pace | `Units.formatPace(seconds: n, metres: 1, per:, count:, system:)`; `bare` with `bare: true`; `trim` = `text` | `/km`, `/mi`, `/100 m`, `/100 yd`, `/500 m` | `s/m` |
| speed | `Units.formatSpeed(seconds: 1, metres: n, system:)`; `bare: true`; `trim: true` | `km/h` or `mph` | `m/s` |
| ratio | `plainRatio(n)`, all three | `''` | `''` |
| measure | 07 `Figures.measuredFigure(t, n, fo)`; `bare: true`; `trim: true` | `Figures.figureUnit(t, fo)` | `Figures.measureFor(t, fo)?.base` or `''` |
| number, basis value | `withUnit(num(n), unitFor(t, n))`; `bare` = `num(n)`; `trim` = `withUnit(fmtShort(n, scale), unitFor(t, n))` | 05 `connection.unitFor(t, n)` | `v.unit` or `''` |
| number, field or rollup | `withUnit(formatNum(round2(n)), unit)`; `bare` without the unit; `trim` = `text` | the column's or total's `unit` or `''` | the same |

- Pace: `per` and `count` come from 09 `workout.paceDistanceFor(t,
  system)` (km or mi; a workout's sport may give 100 m, 100 yd or 500 m);
  the unit words are `"/" + (count != 1 ? "\(count) " : "") + per`.
- `plainRatio(n)`: not finite → `''`; non-zero with |n| < 1 →
  `formatNum(Number(n.toPrecision(3)))`; else `formatNum(round2(n))`.
  `toPrecision(3)` rounds the exact binary value to 3 significant digits,
  a tie going away from zero, and `formatNum` then rounds again to 3
  fraction digits: `0.0004996` prints `"0.001"` where `formatNum` alone
  gives `"0"` (5.5.2). Swift has no `toPrecision` helper: for 0 < |n| < 1,
  `Double(jsToFixed(n, 2 - e))!` with `e` the largest integer such that
  `10^e <= |n|`, found by comparison, never by `log10` alone (01
  `jsToFixed` has the same tie rule).
- `round2(n)` is `jsRound(n * 100) / 100` on the binary product: `1.005` →
  `1`, `2.345` → `2.35`.
- `num(n)` for a free-text amount: `fmtShort(jsRound(n * 10) / 10,
  max(scale, 1))` when the aggregation is `mean`, else `fmtReal(n, scale)`,
  with `scale = recordScale(t)`; 04 `Readings.fmtReal` is `jsToFixed(n,
  min(scale, 3))` above scale 0 (ungrouped: `"1234.5"`), else
  `formatNum(n)`; `fmtShort` drops the trailing zeros after a point, and
  the point when none is left (`"8.0"` → `"8"`, `"5.60"` → `"5.6"`).
- `withUnit(s, unit)` is `s` plus `" " + unit` when the unit is not empty.
- A printer's `''` stays `''` (`text(value) || ''`).

Everything here prints in the reader's locale (fact 21; until 26 December 2026
a measured figure was en-US whatever the device), but a pace and a duration,
which are in 0 to 9 everywhere. A count of 3975 prints `"3,975"` in en-US and
`"3.975"` in de-DE; a measured 3975 kg `"3,975.0 kg"` and `"3.975,0 kg"`.

#### 2.5.9 Targets

`metricTargetSpec(t, metric, opts)` (null when `metricKind` is null; `scale`
is `metricTargetScale`; `direction` is `decrease` for a pace, else
`increase`):

| Kind | `unit` | `step` | `decimals` | Also |
|---|---|---|---|---|
| count | `''` | 1 | 0 | |
| duration | `''` | 60 | 0 | |
| pace | `/km`, `/mi`, `/100 m`… | 5 | 0 | `per` (a unit id), `count` only when not 1 |
| speed | `km/h` or `mph` | `Units.stepFor(unit)` | `Units.decimalsFor(unit)` | |
| ratio | `''` | 0.01 | 3 | |
| measure | `Figures.figureUnit(t, fo)` | `Figures.figureStep(t, fo)` | `Figures.figureDecimals(t, fo)` | `dimension` (or null), `signed` (temperature or elevation) |
| number | the tracker's (value), column's or total's `unit`, or `''` | `1 / 10^scale` | `min(scale, 3)` | |

The display number by kind: count and duration and ratio and number the
record number (`fromStored(stored, scale)`); pace the record number ×
`per`'s metres (`MeasureUnit.toBase(1)`) × `count` (seconds per km, mi,
100 m…); speed `Units.toDisplay(record, unit)`; measure
`Figures.recordToDisplay(t, record, fo)`. A stored value that is null,
`''` or not finite has no display (null).

`typedText` (what an input holds for a display number): not finite → `''`;
pace → `paceText(n)`; count and duration → `String(jsRound(n))`; measure →
07 `FigureHelpers.inputText(t, n, fo)`; else
`jsNumberString(Double(jsToFixed(n, decimals))!)`. `metricTargetInputText`
is `typedText` of the stored target's display: ungrouped, so it reads back.

`metricTargetToStored(t, metric, display, opts)`:

1. No spec → null.
2. `n`: a pace given as a string → `parsePace(display)`; else `display`
   when it is not null, not `''` and `Number(display)` is finite (a string
   `"6.21"` reads through `Number`; a pace given as a number is seconds);
   else null → null.
3. Seeds, `opts.seeds` (`[{ stored }]`) then `opts.seed`: the first whose
   `Number(stored)` is an integer and whose `typedText` (of its display)
   equals `typedText(n)` is returned (that integer). So opening and saving never
   rewrites a target: 10,000,000 m read as `"6.21"` mi and saved stays
   10,000,000.
4. count, duration → `jsRound(n)`; pace → n > 0 ? `jsRound(n / (per's
   metres × count) × 10^6)` : null; speed → `toStored(Units.toBase(n,
   unit), 6)`; ratio, number → `toStored(n, scale)`; measure →
   `Figures.displayToRecord(t, n, fo)` then `toStored(record, scale)`, null
   when there is no record.

`metricTargetText(t, metric, stored, opts)`: `''` for a stored value that is
null, `''` or not finite, or a null kind; else the printer's `trim` of
`fromStored(stored, metricTargetScale)` (`"10 km"`, `"5:30 /km"`, `"2h"`,
`"12"`).

`parsePace(text)`: `String(text ?? '')`, JS-trimmed, lowercased; then two
suffix strips, each optional and anchored at the end, then another trim:

1. `\s*(?:min\s*)?(?:\/|per)\s*(?:km|mi|mile|kilometre|kilometer)s?\.?$`
2. `\s*(?:min\s*)?(?:\/|per)\s*\d+\s*(?:m|metre|meter|yd|yard)s?\.?$`

and the rest through 04 `DurationText.parseClock` (a clock with seconds
under 60, or whole or decimal minutes; `"0"`, `"-5:00"` and `"5:60"` read
null). `\s` is the JS whitespace set and `\d` ASCII digits only
(00's Foundation gotchas). A suffix without its slash or `per` (`"5:30
km"`) is not stripped, so the whole fails (null).

`paceText(seconds)` is 04 `DurationText.clockText`.

`metricGoalOf(metric)`: a `goal` object with `type === 'reach'` and a
`targetValue` that is not null and whose `Number` is finite → `{
targetValue: Number(targetValue), direction: 'decrease' only when it says
so, else 'increase' }`; anything else null (a streak, a missing type, no
target).

#### 2.5.10 The status

`statusOf(metric, value, target, printer)` builds 04 `GoalStatus` with the
R12 shape's defaults (`type 'none'`, every number null, `unit ''`,
`direction` null, `label` null, `indeterminate` false):

- No goal: `{ type: 'none', current: value, unit: base }`; `met` stays
  null, never true.
- `current = value ?? (sumsUp(metric) ? 0 : null)`.
- `current` null: `{ type: 'reach', met: null, progress: 0, target, unit,
  direction }`, no label: nothing in the window is at least or at most
  anything, so the target is open, not failed.
- Else `met` = `current >= target` (increase) or `current <= target`
  (decrease); `progress` = `current / target` when `target > 0`, else 1
  when met and 0 when not; clamped to 0...1 (not finite → null); `label` =
  `"\(bare(current)) / \(trim(target))"` (`"16.7 / 25 km"`, `"2:24 / 2:30
  /km"`).

`unit` is the printer's `base`: the record unit, not what a reader sees.

`sumsUp` reads the metric's stored `aggregation`, and a ratio's is `sum`
(the implied one `cleanMetrics` writes), so a pace or a speed with a
target reads an empty window as 0 too: At most 5:30 /km is met (`met`
true, `progress` 0, `label` `" / 5:30 /km"`, the bare pace of 0 being
`""`), At least 25 km/h is not (`"0.0 / 25 km/h"`). A ratio record with no
`aggregation` key (never written by the app) reads it open. Port it as is
(5.5.4); no screen draws a metric's `met` (05 `trackerPage.metricTiles`
draws a bar only for At least).

#### 2.5.11 `deriveMetric`

1. `m` = the metric, or `{}`; `goal = metricGoalOf(m)`; `problem =
   metricProblem(t, m)`; `label` = `String(m.label ?? '')` JS-trimmed, or
   `suggestedLabel(t, m)` when that is empty.
2. The base: `key` (`String(m.key ?? '')`), `label`, `basis`,
   `aggregation`, `period` (the raw values, null when absent),
   `periodWords` (`PERIOD_WORDS[period]` or `''`), `direction` (the goal's,
   else null).
3. `kind` = null when broken, else `metricKind`; the printer only when
   neither is missing.
4. The target comes from the record, so it reads while the entries load:
   `target = fromStored(goal.targetValue, metricTargetScale)`, `targetText
   = trim(target)`, `targetWords = "at least \(targetText)"` or `"at most
   \(targetText)"`; all null or `''` without a printer or a goal.
5. No printer, or `entries` null: `value` null, `count` 0, `text`,
   `figure`, `unit`, `unitText` `''`, the target fields as step 4,
   `status` = the R12 shape with `type` `reach` (with a goal) or `none`,
   `indeterminate: true` and the direction (its `target` stays null:
   5.5.4), `series` `[]`.
6. Else: the points, the window's, `value = fold(window)`. A running clock
   (`live`) adds `max(0, floor(Number(live.seconds) || 0))` seconds when
   the tracker is a time tracker, the basis `value`, the aggregation `sum`,
   and the metric names no category or the clock's category is it: to the
   value (`(value || 0) + seconds`) and to the series' last bar. `count`
   is the window's points (the clock adds none).
7. `text` = `printer.text(value)`, `figure` = `printer.bare(value)`,
   `unit` = `unitText` = `printer.unit(value)`, each `''` when `value` is
   null; `status` (2.5.10); `series` (2.5.12).

`deriveMetrics(t, entries, opts)`: `deriveMetric` for each of
`metricsOf(t)`, in order; the frozen `[]` when none.

#### 2.5.12 The series

`seriesOf(points, metric, printer, now, live)`, every point (not only the
window's):

- The bucket period is the metric's, `all` reading `month`; `n` =
  `SERIES_LENGTH[metric.period]` (day 7, week 8, month 6, year 5, all 12).
- `end` = the current period's last day (`metricWindow`, `all` reading
  `month`); points after it are dropped.
- 04 `Analytics.buckets` over 04 `DayValue(date:value:)` per point, with
  `period`, `scale: 0` (the points are record numbers already), `fill:
  true`, `rangeDays = PERIOD_DAYS[period] × (n + 1)` (`{ day: 1, week: 7,
  month: 31, year: 366 }`), `now`, then the last `n`.
- A ratio: buckets of the `value`s and of the `over`s, both `sum` with
  `empty: null`; a bar is top / bottom when the top is not null and the
  bottom is neither null nor 0, else null; `empty` is the top bucket's.
- Otherwise the aggregation is `sum` for a count basis, else
  `BUCKET_AGG[aggregation]` (`latest` → `last`, the rest by name) or
  `sum`, with `empty: 0` when `sumsUp`, else null.
- A running clock adds its seconds to the last bar, which then is not
  empty.
- Each bar: `key`, `label` (the bucket's, else 04 `Analytics.bucketLabel`),
  `long`, `value` (null for none), `text` (`printer.text(value)` or `''`),
  `empty`.
- `long` by period: day `"\(weekdayName(key)), \(shortDate(key))"`
  (`"Monday, Oct 12"`); week `"Week of \(shortDate(key))"`; year the key's
  first four characters; month and all `toLocaleDateString(undefined, {
  month: 'long', year: 'numeric' })` (`"October 2026"`). 04
  `Dates.weekdayName` is English; `shortDate` and the month words follow
  the device locale, so the day label can mix languages on a non-English
  device, as the web does. The month and year words are K1.1's
  `DateTemplate.monthLongYear` (C-164).

#### 2.5.13 What it counts: options

`metricOptions(t)` (`[]` when the tracker isn't offered), each `{ id,
label, basis, field?, over?, aggregation?, kind, aggregations, categories
}`, `kind` being `metricKind` of the option read as a metric:

- number: `value` "The amount", `count` "Days logged" (aggregation
  `count`).
- time: `value` "Time", `count` "Sessions" (aggregation `count`), both with
  `categories: true`.
- dataset: each column with a key with text and a numeric type, in order,
  `field:<key>` labelled by its `label` or else its key (JS `||`: an empty
  label reads the key); each total with a key with text that parses,
  `rollup:<key>`, labelled the same way; `count` "Rows"; then, for each
  column with seconds (`columnSeconds`) and each distance column, in
  column order, `ratio:<time>/<distance>` "Pace" (field the time, over the
  distance) and `ratio:<distance>/<time>` "Speed" (the reverse), both with
  aggregation `sum`. With more than one pair each is named `"Pace (<time
  label>, <distance label>)"` and `"Speed (<time label>, <distance
  label>)"`, the time column first in both.
- `aggregations`: `[]` where the option implies one; `[mean, max, min,
  latest]` where it reads a temperature; else all five How ids.

`metricOptionId(metric)`: `value` and `count` as they are; field and
rollup `"<basis>:<field>"`; ratio `"ratio:<field>/<over>"` (a missing one
reads `''`); else `String(basis ?? '')`.

`metricCategories(t)`: a time tracker's `categories` with text, in order;
else `[]`.

`withMetricOption(metric, option)`: the metric without `field`, `over`,
`choice` and `goal`, with the option's `basis`, and its `field` and `over`
when set; `aggregation` = the option's implied one, else the metric's when
the option's How offers it, else `sum`, else `mean`, else the first
offered (an option whose `aggregations` is empty offers all five); the
`choice` kept (as it was, untrimmed) only when the option takes
categories and the choice has text; the `goal` kept only when the
metric's option id was already this option's. `key`, `label` and `period`
stay. `ordered` puts the lexicon's keys first (`key, label, basis, field,
over, choice, aggregation, period, goal`, then the rest); Swift's
`JSONObject` has no order (00 C-33), so it has no twin.

#### 2.5.14 Names

`suggestedLabel(t, metric)` (a non-object reads `{}`):

1. `period` is the metric's when known, else `all`; `inPeriod(s)` is `s`
   for `all`, else `"\(s) \(PERIOD_WORDS[period])"`. `kind` =
   `metricKind`; `choice` = the trimmed choice when it has text, else
   `''`; `colLabel(key)` = the column's `label` or the key, trimmed.
2. Ratio: pace → `inPeriod("Pace")`; speed → `inPeriod("Speed")`; else
   `capFirst(inPeriod("\(colLabel(field) or "Ratio") per
   \(lowerFirst(colLabel(over)) or "row")"))` (`"Heart rate per moving
   time"`).
3. `sport` = 09 `workout.sportOf(t)` when 09 `workout.isWorkout(t)`, else
   none; `rows` = `capFirst(sport.plural)` or `"Rows"`.
4. Kind count: number → `inPeriod("Days logged")`; time →
   `inPeriod("\(choice) sessions")` or `inPeriod("Sessions")`; basis count
   → `inPeriod(rows)`; else (aggregation count on a column or total)
   `capFirst(inPeriod("\(rows) with \(lowerFirst(what) or "a value")"))`,
   `what` the total's label or key, or `colLabel(field)`.
5. `dim`: `duration` for kind duration; the measure's dimension for kind
   measure (`Figures.measureFor(t, metricFigureOpts(metric))`); else none.
   `noun`: number → 07 `MeasureDimension.label` lowercased when `dim`
   (`distance`, `weight`), else `total`; time → `lowerFirst(choice)` or
   `time`; rollup → `lowerFirst(total's label or field or "total")`; field
   → `lowerFirst(colLabel(field) or "total")`.
6. Aggregation `sum` or unknown: `all` → `"Total"` (noun `total`) or
   `"Total \(noun)"`; else `"\(POSSESSIVE[period]) \(noun)"` (`Today’s`,
   `This week’s`, `This month’s`, `This year’s`, with U+2019).
7. `mean`: a workout whose noun starts `"average "` → `capFirst(inPeriod(
   noun))`; number → `inPeriod("Daily average")`; time →
   `inPeriod("Average \(noun) session")` or `inPeriod("Average session")`;
   else `inPeriod("Average \(noun)")`.
8. `latest`: number → `inPeriod("Latest")`; time → `inPeriod("Latest
   \(noun) session")` or `inPeriod("Latest session")`; else
   `inPeriod("Latest \(noun)")`.
9. `max` and `min` (and anything else that reaches here): a workout's
   column → `capFirst(inPeriod(workoutSuperlative(field, most, sport,
   noun)))`. Else `sup` = `SUP_MAX` or `SUP_MIN` for `dim`: number → `"Best
   day"` / `"Lowest day"` without one, `sup` alone for mass and
   temperature (`ALONE`), else `"\(sup) day"`; time → `"\(sup) \(noun)
   session"` or `"\(sup) session"`; a form without `sup` → `"Most \(noun)"`
   / `"Least \(noun)"`; `ALONE` → `sup`; else, when the tracker's trimmed
   name is ASCII letters only and at most 16 long, `"\(sup) \(name
   lowercased)"` (`"Longest ride"`), else `"\(sup) \(noun)"`. Then
   `capFirst(inPeriod(words))`.

| `dim` | `SUP_MAX` | `SUP_MIN` |
|---|---|---|
| distance, length | Longest | Shortest |
| elevation | Highest | Lowest |
| mass | Heaviest | Lightest |
| volume | Most | Least |
| temperature | Highest | Lowest |
| speed | Fastest | Slowest |
| duration | Longest | Shortest |

`workoutSuperlative(key, most, sport, noun)`: `distance` → `"Longest
\(sport.noun)"` / `"Shortest …"`; `moving` → `"Longest \(noun)"` /
`"Shortest \(noun)"`; `elevation`, `calories` → `"Most \(noun)"` / `"Least
\(noun)"`; `hr`, `hrMax`, `cadence` → `"Highest \(noun)"` / `"Lowest
\(noun)"`; any other key → `"Most \(noun)"` / `"Least \(noun)"`. `sport` is 09's sport
entry, or 09's `WORKOUT_FALLBACK` (noun `workout`, plural `workouts`) for a
sport the app doesn't know.

`lowerFirst(s)`: JS-trimmed; when it starts with an ASCII capital followed
by an ASCII small letter, that capital lowered (`"Heart rate"` →
`"heart rate"`; `"HR"`, `"VO2"` stay). `capFirst(s)`: the first UTF-16
unit uppercased (JS `s[0].toUpperCase()`: `"ß"` → `"SS"`; a surrogate is
left alone), the rest as it is.

#### 2.5.15 Keys

`metricKeyFrom(label)`: `String(label || '')`, then NFKD
(`decomposedStringWithCompatibilityMapping`), every U+0300 to U+036F
removed, JS-lowercased, `’` and `'` removed, each run outside `[a-z0-9]`
made one `-`, leading and trailing `-` stripped, the first 64 characters
kept, trailing `-` stripped again (`"This week’s distance"` →
`"this-weeks-distance"`, `"ﬁve"` → `"five"`, `"日本語"` → `""`).

`newMetricKey(label, existing)`: `taken` = the strings in `existing` and
the `key` of each object in it, empty ones dropped; `base` =
`metricKeyFrom(label)` or `"metric"`; `base` when free, else the first free
of `base.prefix(64 - suffix.count) + suffix` for suffix `-2`, `-3`… (a cut
that ends in `-` keeps it). Made once, at Add a metric; a rename never
changes it.

#### 2.5.16 A fresh metric

`freshAggregation(t, option)`: the option's implied aggregation when it has
one; when its How has no `sum`, `mean` if offered, else `sum`; when the
option reads a temperature or a speed (`READINGS`, a measured column's
dimension, not a ratio's speed), or a mass the tracker's own goal doesn't
total (`goalTotals`: the tracker's `goal` is a `reach` with aggregation
`sum`, and either the option reads `value` or the goal's `basis` and `key`
are the option's), `mean` if offered, else `sum`; else `sum`.

`newMetric(t, existing)`: the first option (null when none); `{ period:
'week', aggregation: freshAggregation }` through `withMetricOption`; its
`suggestedLabel`; a key from that label unique among `existing`.

#### 2.5.17 `cleanMetrics`

For each element, until 8 are kept:

1. Skip a non-object and one whose `basis` has no text. `basis` is trimmed;
   an unknown one is skipped unless `keepUnknown`.
2. `label` = `String(label ?? '')`, each run of JS whitespace made one
   space (06 `JSText.collapseWS`), JS-trimmed, then 06
   `JSText.clampText(_, graphemes: 64, bytes: 640)` (a grapheme that would
   pass 640 UTF-8 bytes stops it).
3. `key` = `String(key ?? '')` JS-trimmed and cut to 64 UTF-16 units (06
   `JSText.utf16Prefix`), else `metricKeyFrom(label)`, else `"metric"`;
   while taken, `JSText.utf16Prefix(base, 64 - String(n).count - 1) +
   "-\(n)"` for n = 2, 3… (JS `base.slice`: a stored key may be non-ASCII,
   so the cut counts UTF-16 units, never `Character`s; 5.5.7's emoji keys)
4. `field` (trimmed, cut to 64 UTF-16 units) when it has text and the
   basis is field, rollup, ratio or unknown; `over` likewise for ratio or
   unknown; `choice` when it has text, trimmed and clamped to 40 graphemes
   and 80 bytes.
5. `aggregation` = the trimmed stored one when it has text (kept even when
   unknown, or when the basis implies another), else the implied one
   (count, ratio's sum), else `sum`. `period` = the trimmed stored one,
   else `all`. Neither is checked: an unknown one is kept and reads as
   broken.
6. `goal` (`cleanGoal`): kept only for an object whose `type` is absent,
   null or `reach` and whose `targetValue` is not null, not `''` and finite as a
   `Number`: `{ type: 'reach', targetValue: jsRound(Number(targetValue)),
   direction }`, the direction `decrease` only when it says so.

So a metric naming a gone column, total or category is kept; one with an
unknown basis rides through only with `keepUnknown` (05
`trackerDraft.buildFields` passes it, after giving a blank label
`suggestedLabel`). `[]` means "write no `metrics` key".

### 2.6 `metricForm.js`

`spec` is the tracker as Save would leave it (05
`trackerForm.previewTracker` over the settings patch), so What it counts
follows columns, totals and categories edited but not yet saved. Every
figure is the owner's: the core is called with `{ system, owner: true }`
(`viewer(system)`; without a `system` the JS falls back to the registry,
Swift takes `system:` with no default, C-165). Metrics live in the
settings draft as `draft.metrics` (05 `trackerForm.draftFromTracker`) and
ride the one Save through 05 `trackerDraft.buildFields` (2.5.17).

#### 2.6.1 The section and the list

- `metricsSectionOffered(spec, metrics)`: `offersMetrics(spec)`, or the
  draft holds at least one metric (a hand-made record's metrics on a yes or
  no can still be removed). A non-array reads `[]`.
- `addMetric(spec, metrics, { entries, now })`: null at 8 or when
  `newMetric` gives none. `shown` = 05 `trackerPage.figureSpec` for the
  head and for the row (`{ now, where }`; no clock, no context); `taken` =
  `readsAs` of each object in the list, `readsAs(m)` being `"\(optionId)|
  \(choice with text, else '')|\(aggregation ?? '')|\(period ?? '')"`. A
  candidate is free when 05 `trackerPage.repeatsFigure` finds it in
  neither `shown` and its `readsAs` isn't taken. `newMetric` when free;
  else, for each option in order and each period of `ADD_PERIODS` (`week,
  month, year, all, day`), the first free `withMetricOption({ period,
  aggregation: freshAggregation(spec, option) }, option)`, given
  `suggestedLabel` and a key from it unique in the list (`{ key, label,
  …draft }`); `newMetric`'s when every one is taken. Returns `{ metrics:
  [...list, added], added }`. So the first metric an owner adds shows on
  the page: a time tracker whose row prints this week's time gets "This
  month’s time" (5.6.1).
- `moveMetric(metrics, index, delta)`: swaps `index` and `index + delta`;
  the same array when either is not an integer, out of range, or equal.
  Swift: `Int` arguments, so only the range checks remain.
- `removeMetric(metrics, index)`: `{ metrics: the list without it,
  removed: { metric, index } }`; `{ metrics: the same, removed: null }` for
  an index that isn't there.
- `restoreMetric(metrics, removed)`: unchanged when `removed.metric` is not
  an object, the list is full, or another metric now has its key (a
  non-null key); else inserted at its index clamped to `0...count` (a
  non-integer index → the end).

#### 2.6.2 Editing one

`labelFollows(spec, metric)`: the trimmed label is empty, or equals
`suggestedLabel(spec, metric)`. While it follows, a change to What it
counts, the category, How or Over renames it.

`editMetric(spec, metric, change)`, one key read in this order (the first
present wins), else the metric as it is:

1. `label`: `JSText.clampText(String(label ?? ''), graphemes: 64, bytes:
   640)`, untrimmed (05 `trackerDraft.clampText`); the same metric when it
   equals the stored label, else the metric with it. The key never changes.
2. `option`: the same metric when it is the current option id or no
   option of `metricOptions(spec)` has it; else `withMetricOption`.
3. `choice`: null or `''` removes the `choice` key (the same metric when
   there is none); else `String(choice)`, the same metric when unchanged.
4. `aggregation`: ignored (the same metric) where the basis is count or
   ratio, the value has no text, or it is unchanged; else set, and the goal
   dropped when `metricKind` or `metricTargetScale` differs before and
   after (a count's 12 days is no 12 mm under a Total).
5. `period`: ignored when it has no text or is unchanged; else set.

Then, for 2 to 5, when the metric's label followed before the change, the
new metric takes `suggestedLabel(spec, after)`. "The same metric" is JS
identity; Swift returns an equal value and callers compare with `==`.

#### 2.6.3 The target on its row

`targetOf(spec, metric, { system })` → `{ direction, display, text, spec }`:
no usable goal (`metricGoalOf`) → `{ 'none', null, '', spec }`; else the
goal's direction, `metricTargetToDisplay` and `metricTargetInputText` of
its `targetValue`, and the spec, all with the owner's options.

`setMetricTarget(spec, metric, { direction, display }, { system })`, a
non-object coming back as it is:

1. `direction: 'none'` → the metric without its `goal` key.
2. `dir` = the direction when it is `increase` or `decrease`, else the
   goal's, else the spec's default, else `increase`.
3. No `display` key (JS `undefined`): with no goal, `startTarget(spec,
   null, metric, dir, { system })` (the default amount); else the goal
   with `dir` and its amount.
4. Else `stored = metricTargetToStored(…, display, seed: the goal's
   targetValue)`. Nothing readable (null, not finite) keeps the goal as it
   was with `dir`, or the metric unchanged when it had none. Else `{ type:
   'reach', direction: dir, targetValue: stored }`.

The goal written is always exactly `{ type: 'reach', direction,
targetValue }`: any other key the stored goal had goes.

`startTarget(spec, entries, metric, direction, { now, system })`, a
non-object, or a metric with no target spec, coming back as it is:

1. `dir` = the direction when it is `increase` or `decrease`, else the
   spec's default.
2. A metric with a goal keeps its amount and takes `dir`.
3. When `entries` is not null and the reading is not private
   (`readsHeldValue`), `deriveMetric` with the owner's options; when its
   value is finite and the metric not broken: `display` =
   `metricTargetToDisplay(toStored(value, metricTargetScale))`, rounded to
   the step (`jsRound(display / step) × step`, then `jsToFixed` at
   `max(decimals, stepPlaces(step))` places and back to a number;
   `stepPlaces` counts the digits after the point of `String(step)`, or
   the exponent of an `e-` form), and stored through
   `metricTargetToStored` when it is above 0.
4. Else the default display by kind through `metricTargetToStored`: count
   1, duration 3600 (an hour), pace 300 (5:00 per the pace's distance),
   speed 20, anything else 1.
5. Nothing storable → the metric as it is; else the goal `{ type: 'reach',
   direction: dir, targetValue }`.

`readsHeldValue(spec, entries, metric)`: true when 08
`fieldPrivacy.metricReadsPrivate(spec, metric)`; else true when any entry's
08 `fieldPrivacy.partKeysOf(row)` holds a key of 08
`fieldPrivacy.metricInputs(spec, metric)` (a column made public since keeps
its old values in the parts). A target is saved in the public tracker
record, so a private reading never seeds it (D-26, P8.3).

#### 2.6.4 What its row says

`metricProblemWords(problem)`, `''` for none:

| Code | Words |
|---|---|
| `field` | `Its column is gone` |
| `over` | `A column it reads is gone` |
| `rollup` | `Its total is gone` |
| `choice` | `Its category is gone` |
| `basis` (and any unknown code) | `It counts something this tracker doesn’t have` |
| `input` | `This tracker doesn’t take metrics` |
| `period`, `aggregation` | `This app can’t read it` |
| `aggregation` named `sum` | `A temperature doesn’t add up` |

`metricRowMeta(spec, entries, metric, { now, system })`, the line under a
row:

1. A problem → its words.
2. `entries` null → `''` (loading).
3. `deriveMetric` with the owner's options. `words` = its `periodWords`
   (or `PERIOD_WORDS[period]`), left out when the lowercased label already
   contains them (`"This month"` reads `"47.60 km"`, `"Distance"` reads
   `"47.60 km this month"`).
4. No value or no text: `"Nothing yet"` for an `all` metric or when
   `words` was left out, else `"Nothing \(words)"` (`"Nothing this
   month"`, `"Nothing today"`).
5. Else `"\(text) \(words)"`, or `text` alone.

#### 2.6.5 The privacy line

`metricPrivacyLine(spec, metric, name)`: `''` unless 08
`fieldPrivacy.hasFieldVisibility(spec)` (a form one of whose columns has a
visibility of its own) and 08 `fieldPrivacy.metricVisibilityWords(spec,
metric, name)` gives words (it gives none in a space or for a broken
metric); then `"\(words). \(METRIC_PRIVATE_NOTE)"` when
`metricReadsPrivate(spec, metric)`, else `"\(words)."`. Every other tracker's
editor draws exactly what it did before P8.3. `METRIC_PRIVATE_NOTE` is
`Its name and target stay in the public record.`

#### 2.6.6 When Logged as changes

`metricsOnInputSwitch(metrics, from, to)` (an input method that is null,
`''` or `timer` reads `value`):

- the same → the same array;
- to `toggle` or `rating` → `[]` (the same array when it was already
  empty);
- between `value` and `counter` → each object metric with basis `value`,
  an aggregation other than `count` and a `goal` key loses the goal; the
  same array when none had one;
- anything else (to a connected source, from a yes or no) → the same
  array.

---

## 3. Swift mapping

### 3.1 Files

All under `ios/Packages/TrackerKit/Sources/TrackerKit/`. One folder,
`Util/Measure/`, for the measured-figure stack (this spec's units, figures and
records, and the second half's metrics), because every file in it is frozen
together by architecture rule 11, is asserted by the same benches, and is
imported by almost every other util spec: a folder of its own keeps that
dependency visible and the basenames clear of 04's `Util/Metrics.swift` and
`Util/Pace.swift`. Basenames below are unique in TrackerKit (00 §4.1 has no
`Units`, `Measure`, `Figures`, `FigureHelpers` or `MeasureRecord`; the app
target's `TrackerFigure.swift` is another target).

| Path | Ports | Main types |
|---|---|---|
| `Util/Measure/Units.swift` | `units.js`: tables, systems, conversions, printing, pace and speed, record fields, `recogniseUnit` | `extension UnitSystem`, `extension MeasureDimension`, `extension MeasureUnit` (01 declares the three, C-157), `SportUnits`, `RecognisedUnit`, `UnitsViewer`, `Units` |
| `Util/Measure/Measure.swift` | `units.js`: `measureOf`, `measureOfSpec`, `displayUnit`, stored and display, `formatMeasure` | `Measure`, `FigureHolder`, `FieldRef`, `FigureOpts`, `extension Units` |
| `Util/Measure/Figures.swift` | `figures.js` | `Figures` |
| `Util/Measure/FigureHelpers.swift` | `figureHelpers.js` | `FigureHelpers`, `MeasuredChange`, `FigureSeed`, `FigureItemFields` |
| `Util/Measure/MeasureRecord.swift` | `measureRecord.js` | `MeasureRecord` |
| `Util/Measure/TrackerMetrics.swift` | `trackerMetrics.js` | `TrackerMetrics`, `MetricKind`, `MetricProblemCode`, `MetricProblem`, `MetricWindow`, `LiveSession`, `MetricBar`, `DerivedMetric`, `MetricBasisOption`, `MetricTargetSpec`, `MetricGoal`, `MetricChoice` |
| `Util/Measure/MetricForm.swift` | `metricForm.js` | `MetricForm`, `MetricTargetDirection`, `MetricTargetRow`, `AddedMetric`, `RemovedMetric`, `MetricRemoval`, `MetricChange` |

Basenames `TrackerMetrics`, `MetricForm` are unique too (04's
`Util/Metrics.swift` ports `metrics.js`, the streak stats, not these).

Tests: `Tests/TrackerKitTests/Util/Measure/{UnitsTests, UnitsParityTests,
FiguresTests, FigureHelpersTests, MeasureRecordTests, TrackerMetricsTests,
MetricFormTests}.swift` with the vectors of section 5. Every suite builds
its viewer explicitly (`UnitsViewer(system: .metric, did: "did:plc:me")`),
and the metrics suites their `TrackerMetrics(cal:locale:words:)` for
`Europe/London` and `en_US`, so suites run in parallel with no shared state
(the JS benches set and clear a registry between blocks). Number assertions
compare `Double`s parsed from the quoted literals (`Double("3.099999751451523")!`),
never strings, except where a row quotes printed text.

Conventions for every file:

- Value types; `Sendable`; no global mutable state (§6.2). The tables are
  `static let` literals; `WORD_TO_UNIT` is a `static let` dictionary built
  from the word table.
- Enum names avoid Foundation's classes: `MeasureDimension`, never
  `Dimension`; `MeasureUnit`, never `Unit` (C-157). 01 declares the
  three enums (cases and raw values) in `Model/Enums.swift` (01's
  C-109); this spec only extends them. Raw values are the JS ids
  exactly; `allCases` is the JS key order (01's cases match `UNITS` and
  `DIMENSIONS` key for key, checked 2026-12-16).
- Where JS falls back to the registry, Swift takes `viewer: UnitsViewer` (for
  the system and the owner) or `system: UnitSystem` (system only), without a
  default. `opts.system` and `opts.owner` still win when given.
- Copy strings are `static let` constants with the exact characters (U+00B0
  in `°C`/`°F`, U+2212 in `measuredChange`'s sign).

### 3.2 `units.js`: tables, systems, conversions, printing

```swift
// Util/Measure/Units.swift

// UnitSystem, MeasureDimension and MeasureUnit are declared once, cases and raw values only,
// by 01 in Model/Enums.swift (01's C-109, this spec's C-157). This file adds their
// members in extensions and never declares them again. 01's cases, for reference:
//   UnitSystem: metric, imperial (SYSTEMS, in order; preferences.units' knownValues)
//   MeasureDimension: distance, elevation, length, mass, volume, temperature, speed
//     (DIMENSIONS' keys in the JS object's order; not `Dimension`, Foundation)
//   MeasureUnit: km, m, cm, mm, mi, yd, ft, inch "in", kg, g, lb, oz, ml, litre "L",
//     flOz "fl oz", celsius "°C", fahrenheit "°F", kmh "km/h", mph
//     (UNITS' keys in order = unitOverride's knownValues; not `Unit`, Foundation)

extension UnitSystem {
    /// SYSTEM_WORDS: "Metric", "Imperial".
    public var words: String { get }
}

extension MeasureDimension {
    /// DIMENSION_ORDER: the Measures picker's order.
    public static let pickerOrder: [MeasureDimension] = [.distance, .mass, .volume, .length, .elevation, .temperature, .speed]
    public var label: String { get }                        // "Distance", …, mass: "Weight"
    public var base: String { get }                         // "m", "m", "m", "g", "ml", "°C", "m/s" (speed's base is no MeasureUnit)
    public var scale: Int { get }                           // 3, 3, 4, 1, 1, 2, 3
    public func unit(_ system: UnitSystem) -> MeasureUnit   // dim.metric / dim.imperial
    public var units: [MeasureUnit] { get }                 // picker order within the dimension
    public func counterpart(_ unit: MeasureUnit) -> MeasureUnit?   // dim.counterpart[unit]
    /// Swift internal (no modifier): an own key of DIMENSIONS, by its exact code units (C-179).
    static func named(_ id: String?) -> MeasureDimension?
}

extension MeasureUnit {
    /// Swift internal (no modifier): UNITS[u].family, "m", "g", "ml", "C" or "mps".
    var family: String { get }
    public var system: UnitSystem { get }
    public var decimals: Int { get }
    public var step: Double { get }
    public var words: String { get }                        // "kilometres", …, "degrees Fahrenheit", "miles an hour"
    /// lin(f)'s f; nil for °F. km/h's is the double `1.0 / 3.6`, computed once.
    public var factor: Double? { get }
    public func toBase(_ x: Double) -> Double               // x * f; °F: ((x - 32) * 5) / 9
    public func fromBase(_ x: Double) -> Double             // x / f; °F: (x * 9) / 5 + 32
    /// Swift internal (no modifier): an own key of UNITS, by its exact code units (C-179).
    static func named(_ id: String?) -> MeasureUnit?
}

public struct SportUnits: Sendable, Hashable {
    public let metric: MeasureUnit, imperial: MeasureUnit
    public subscript(_ system: UnitSystem) -> MeasureUnit { get }
}

public struct RecognisedUnit: Sendable, Hashable {
    public let dimension: MeasureDimension
    public let unit: MeasureUnit
}

/// Who is reading, and in which system (C-156): the JS registry as a value. Built by
/// TrackerStore.unitsViewer (02); tests build their own.
public struct UnitsViewer: Sendable, Hashable {
    public var system: UnitSystem      // resolved: preferences.units, else the device's region
    public var did: String?            // the signed-in DID; nil signed out ("" is stored as nil)
    public var locale: Locale          // whose signs a figure is printed in (00 C-274)
    public init(system: UnitSystem, did: String?, locale: Locale = Units.enUS)
    public var forOthers: UnitsViewer { get }   // the same reader in enUS: what is written once for others
}

public enum Units {
    public static let systems: [UnitSystem]                        // SYSTEMS
    /// SPORT_DISTANCE_UNITS, keyed by the raw sport ("swim", "row"); 09 workout.SPORTS must agree.
    public static let sportDistanceUnits: [String: SportUnits]
    public static let imperialRegions: Set<String>                 // US LR MM PR GU VI AS MP UM
    public static let enUS: Locale                                 // Locale(identifier: "en_US"): what is written for others is printed in it

    public static func isDimension(_ id: String?) -> Bool
    public static func isUnitOf(_ unit: String?, _ dimension: String?) -> Bool
    public static func unitsForDimension(_ dimension: String?) -> [MeasureUnit]

    // Systems (2.1.4)
    public static func defaultSystem(identifier: String?) -> UnitSystem
    /// Swift only (C-158): the Region setting, else defaultSystem(identifier:).
    public static func deviceSystem(locale: Locale) -> UnitSystem
    public static func resolveSystem(_ pref: String?, identifier: String?) -> UnitSystem
    public static func systemFromPreference(_ pref: String?, locale: Locale) -> UnitSystem

    // Conversions (2.1.3); each JSONValue? parameter also has a Double overload.
    public static func toDisplay(_ realBase: JSONValue?, _ unit: String?) -> Double?
    public static func toBase(_ realDisplay: JSONValue?, _ unit: String?) -> Double?
    public static func decimalsFor(_ unit: String?) -> Int
    public static func stepFor(_ unit: String?) -> Double
    public static func unitWords(_ unit: String?) -> String

    // Printing (2.1.7)
    public static func formatNumberIn(_ realDisplay: JSONValue?, _ unit: String?, trim: Bool = false, locale: Locale) -> String

    // Pace and speed (2.1.8)
    public static func paceUnit(_ system: UnitSystem) -> MeasureUnit
    public static func formatPace(seconds: JSONValue?, metres: JSONValue?, per: MeasureUnit? = nil,
                                  count: Double? = nil, bare: Bool = false, system: UnitSystem) -> String
    public static func formatSpeed(seconds: JSONValue?, metres: JSONValue?, trim: Bool? = nil,
                                   bare: Bool = false, system: UnitSystem, locale: Locale = enUS) -> String

    // Record fields (2.1.9). The dictionary is the record patch: dimension, unit, scale (.int), unitOverride?.
    public static func measureFields(_ dimension: String?, picked: String?, system: UnitSystem) -> JSONObject?
    public static func pickedUnit(_ spec: JSONObject?, system: UnitSystem) -> MeasureUnit?

    // Typed units (2.1.10)
    public static func recogniseUnit(_ text: String?, hint: String? = nil) -> RecognisedUnit?

    // Helpers shared by the measured-figure files and 04's Analytics and GameAnalytics:
    // Swift internal (no modifier), never private.
    static func isNullish(_ v: JSONValue?) -> Bool                 // JS `x == null`: nil or .null (2.1.1)
    static func jsSame(_ a: JSONValue?, _ b: JSONValue?) -> Bool   // JS `a === b` on two JSON values
    static func isString(_ v: JSONValue?, _ text: String) -> Bool  // JS `v === 'text'`
    static func hasPrefix(_ s: String, _ prefix: String) -> Bool   // JS s.startsWith(prefix) on code units
}
```

- `formatPace`'s `per` and `formatSpeed`'s missing `unit` follow 2.1.8; the
  callers pass `system: opts.system ?? viewer.system`.
- `measureFields` and `pickedUnit` take a valid `UnitSystem`; the JS's
  invalid-system fallback to metric is the caller's `UnitSystem(rawValue:) ??
  .metric`.
- `isNullish`, `jsSame`, `isString` and `hasPrefix` are
  Swift `internal`, never `private`, because other files read them:
  this spec's `Measure` (3.3's `extension Units`, in `Measure.swift`)
  reads `isNullish`, `isString` and `hasPrefix`; `Figures`
  `isNullish`; `FigureHelpers` and `MeasureRecord` `isNullish`,
  `jsSame` and `isString`; 04's `GameAnalytics` the same three and
  `Analytics` `isNullish` and `isString` (04 §4, step 7). `jsSame` is
  `===` on two JSON values: strings by their UTF-8 bytes, numbers by
  value through 01's `jsNumber` (an `.int` and a `.double` of one value
  are the same; NaN never), `nil` (undefined) with `nil` and `.null`
  with `.null` (never `nil` with `.null`), booleans by value; an array or
  an object is never the same as another. `isString(v, text)` is true
  only for a `.string` equal to `text`. `hasPrefix` compares UTF-8 bytes,
  as JS compares code units (`String.hasPrefix` compares characters).
  `UnitsTests` also reads the word tables, `unitWordTable` and
  `wordToUnit` (`static let`, `internal`), through `@testable import`.
- `MeasureDimension.named(_:)`, `MeasureUnit.named(_:)` and
  `MeasureUnit.family` are Swift `internal` too, never `private`:
  `Measure` (`measureOfSpec`) reads both `named`s, `MeasureRecord`
  (`cleanSpec`) reads `MeasureDimension.named`, `UnitsParityTests`
  reads both `named`s and `UnitsTests` reads `family`, through
  `@testable import`. Each `named` gives the case whose raw value has the
  id's exact UTF-8 bytes, else nil (nil for nil); every unit or
  dimension id `Units` looks up goes through them, and `recogniseUnit`
  reads `family`.

### 3.3 `units.js`: a measure, whose unit, stored figures

```swift
// Util/Measure/Measure.swift

/// units.js measureOf's object. `base`/`scale` are the dimension's (fact 1).
public struct Measure: Sendable, Hashable {
    public var dimension: MeasureDimension
    public var override: MeasureUnit?        // the owner's pin, only a unit of the dimension
    public var ownerDid: String?
    public var reads: SportUnits?            // a swim's or a row's distance column only
    public var trim: Bool                    // a workout's distance column only
    public var base: String { dimension.base }
    public var scale: Int { dimension.scale }
}

/// What the JS passes as `tracker`: a store record ({ uri, value }), a bare value, or a draft spec.
public struct FigureHolder: Sendable, Hashable {
    public var uri: String?
    public var did: String?                  // JS `tracker.did` (a draft, a bare spec)
    public var value: JSONObject
    public init(uri: String?, did: String? = nil, value: JSONObject)
    public init(_ record: RepoRecord)        // uri: record.uri, did: nil, value: record.value
    /// The JS shape test: `o.value` an object → (o.uri, o.did, o.value); else (o.uri, o.did, o).
    public init(jsObject o: JSONObject)
}

/// opts.field: a column key or { rollup: key }. `.column("")` is no field (JS falsy).
public enum FieldRef: Sendable, Hashable { case column(String), rollup(String) }

/// The JS opts bag. nil = the key absent.
public struct FigureOpts: Sendable, Hashable {
    public var field: FieldRef?
    public var system: UnitSystem?           // nil: viewer.system
    public var owner: Bool?                  // nil: measure.ownerDid == viewer.did (ownerDid non-nil)
    public var unit: MeasureUnit?            // force a unit where units.js honours it (fact 12)
    public var trim: Bool?                   // nil: the measure's own trim
    public var bare: Bool
    public init(field: FieldRef? = nil, system: UnitSystem? = nil, owner: Bool? = nil,
                unit: MeasureUnit? = nil, trim: Bool? = nil, bare: Bool = false)
    /// JS `{ ...self, ...other }` for the keys `other` sets (its non-nil values; `bare` when true).
    public func merged(with other: FigureOpts) -> FigureOpts
}

extension Units {
    public static func measureOf(_ t: FigureHolder?, field: FieldRef? = nil) -> Measure?
    public static func measureOfSpec(_ spec: JSONObject?, ownerDid: String? = nil) -> Measure?
    public static func displayUnit(_ m: Measure?, _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> MeasureUnit?
    public static func storedToDisplay(_ stored: JSONValue?, _ m: Measure?, _ opts: FigureOpts = .init(),
                                       viewer: UnitsViewer) -> Double?
    public static func displayToStored(_ realDisplay: JSONValue?, _ m: Measure?, _ opts: FigureOpts = .init(),
                                       viewer: UnitsViewer) -> Int?
    public static func storedToBase(_ stored: JSONValue?, _ m: Measure?) -> Double?
    public static func formatMeasure(_ realBase: JSONValue?, _ m: Measure?, _ opts: FigureOpts = .init(),
                                     viewer: UnitsViewer) -> String
    public static func formatStoredMeasure(_ stored: JSONValue?, _ m: Measure?, _ opts: FigureOpts = .init(),
                                           viewer: UnitsViewer) -> String
    /// Swift only, no JS twin: a REAL base figure (metres, grams, ml, °C, m/s) → the stored integer,
    /// jsRound(realBase * 10^scale); nil when not finite or past Int. For 20/25's Health copies and
    /// 09's import, which hold base figures (C-161). Equal to displayToStored(.double(x), m,
    /// FigureOpts(unit: base), viewer: any) wherever the base is a MeasureUnit (a forced unit reads
    /// no viewer); speed's m/s has none, hence this.
    public static func baseToStored(_ realBase: Double, _ m: Measure) -> Int?

    // Swift internal (no modifier), never private: 3.4's Figures reads findByKey and unitFor,
    // UnitsTests reads didOfUri.
    static func didOfUri(_ uri: String?) -> String?                          // 2.1.5's didOfUri
    static func findByKey(_ list: JSONValue?, _ key: String) -> JSONObject?  // list.find(f => f && f.key === key)
    static func unitFor(_ m: Measure, _ opts: FigureOpts, viewer: UnitsViewer) -> MeasureUnit  // displayUnit's, m non-nil
}
```

### 3.4 `figures.js` and `figureHelpers.js`

```swift
// Util/Measure/Figures.swift
public enum Figures {
    public static func measureFor(_ t: FigureHolder?, _ opts: FigureOpts = .init()) -> Measure?
    public static func isMeasured(_ t: FigureHolder?, _ opts: FigureOpts = .init()) -> Bool
    public static func recordScale(_ t: FigureHolder?, _ opts: FigureOpts = .init()) -> Int
    public static func figureUnit(_ t: FigureHolder?, _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> String
    public static func figureDecimals(_ t: FigureHolder?, _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> Int
    public static func figureStep(_ t: FigureHolder?, _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> Double
    public static func recordToDisplay(_ t: FigureHolder?, _ record: JSONValue?, _ opts: FigureOpts = .init(),
                                       viewer: UnitsViewer) -> Double?
    public static func displayToRecord(_ t: FigureHolder?, _ display: JSONValue?, _ opts: FigureOpts = .init(),
                                       viewer: UnitsViewer) -> Double?
    public static func storedToDisplayNumber(_ t: FigureHolder?, _ stored: JSONValue?, _ opts: FigureOpts = .init(),
                                             viewer: UnitsViewer) -> Double?
    /// The ONE way a typed figure enters a record.
    public static func displayToStoredNumber(_ t: FigureHolder?, _ display: JSONValue?, _ opts: FigureOpts = .init(),
                                             viewer: UnitsViewer) -> Int?
    public static func measuredFigure(_ t: FigureHolder?, _ record: JSONValue?, _ opts: FigureOpts = .init(),
                                      viewer: UnitsViewer) -> String?
    public static func measuredFigureStored(_ t: FigureHolder?, _ stored: JSONValue?, _ opts: FigureOpts = .init(),
                                            viewer: UnitsViewer) -> String?
    /// pick.label, raw (a number label reads as its jsString).
    public static func pickName(_ t: FigureHolder?, label: JSONValue?, _ opts: FigureOpts = .init()) -> String?
    public static func displayNumberText(_ t: FigureHolder?, _ display: JSONValue?, _ opts: FigureOpts = .init(),
                                         viewer: UnitsViewer) -> String
    /// FIGURE_TEXT as a scan (2.2).
    static func isFigureText(_ label: String) -> Bool
}

// Util/Measure/FigureHelpers.swift
public struct MeasuredChange: Sendable, Hashable {
    public var zero: Bool
    public var sign: String          // "+" or "−" (U+2212)
    public var text: String          // "5.90 km"
    public var display: Double
}

public struct FigureSeed: Sendable, Hashable {
    public var stored: JSONValue?    // used only when a JS integer
    public var display: JSONValue?   // nil or .null: storedToDisplayNumber(stored)
    public init(stored: JSONValue?, display: JSONValue? = nil)
}

/// The feed item's denormalised tracker fields (06 FeedItem.figureFields, C-160).
public struct FigureItemFields: Sendable, Hashable {
    public var tracker: RepoRecord?
    public var trackerUri: String?
    public var uri: String?
    public var inputMethod: String?
    public var unit: String?
    public var scale: Int?
    public var dimension: String?
    public var unitOverride: String?
    public var fieldSchema: [JSONValue]?   // the tracker's raw #field objects
    public var entryMode: String?
    public var sport: String?
    public var connection: JSONObject?     // the tracker's raw #connection
}

public enum FigureHelpers {
    public static func measuredOf(_ t: FigureHolder?, _ cur: JSONValue?, _ target: JSONValue?,
                                  _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> String?
    public static func measuredChange(_ t: FigureHolder?, from: JSONValue?, to: JSONValue?,
                                      _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> MeasuredChange?
    public static func itemTracker(_ item: FigureItemFields?) -> FigureHolder
    /// goal = t.value["goal"] (the JS default argument).
    public static func goalFigureOpts(_ t: FigureHolder?) -> FigureOpts?
    public static func goalFigureOpts(_ t: FigureHolder?, goal: JSONObject?) -> FigureOpts?
    /// Internal: the status's type and unit as a tuple (nil: no status); 2.3's logic.
    static func statusFigureOpts(_ t: FigureHolder?, status: (type: String, unit: String)?,
                                 goal: JSONObject?) -> FigureOpts?
    static func statusFigureOpts(_ t: FigureHolder?, status: (type: String, unit: String)?) -> FigureOpts?
    /// Over 04's GoalStatus (Util/Goals/GoalEngine.swift): one line each over the internal pair above.
    public static func statusFigureOpts(_ t: FigureHolder?, status: GoalStatus?) -> FigureOpts?
    public static func statusFigureOpts(_ t: FigureHolder?, status: GoalStatus?, goal: JSONObject?) -> FigureOpts?
    /// Scale.clamp of the JS result (every caller clamps it; 2.3).
    public static func goalStoredScale(_ t: FigureHolder?, goal: JSONObject?) -> Int
    public static func goalFigure(_ t: FigureHolder?, goal: JSONObject?, raw: JSONValue?,
                                  _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> String?
    public static func goalTyped(_ t: FigureHolder?, goal: JSONObject?, display: JSONValue?,
                                 _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> Int?
    public static func inputText(_ t: FigureHolder?, _ display: JSONValue?, _ opts: FigureOpts = .init(),
                                 viewer: UnitsViewer) -> String
    public static func typedToStored(_ t: FigureHolder?, _ display: JSONValue?, seeds: [FigureSeed?] = [],
                                     _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> Int?
    public static func storedDelta(_ t: FigureHolder?, _ display: JSONValue?, _ opts: FigureOpts = .init(),
                                   viewer: UnitsViewer) -> Int?
    public static func storedZero(_ t: FigureHolder?, _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> Double
    public static func pickReading(_ t: FigureHolder?, _ pick: JSONObject, _ opts: FigureOpts = .init(),
                                   viewer: UnitsViewer) -> Double
    /// x != null && x !== '' && isFinite(Number(x)).
    static func finite(_ x: JSONValue?) -> Bool
}
```

- `goalFigure` and `goalTyped` merge as the JS spreads: `o.merged(with:
  opts)` (the caller's keys win).
- `measuredOf` passes `opts` with `bare = true` for the current and `trim =
  true` for the target, keeping the caller's other keys.
- **`statusFigureOpts` is two pairs.** The internal pair takes the
  status's `type` and `unit` as a tuple and holds 2.3's logic; the public
  pair takes 04's `GoalStatus?` and passes its `type` and `unit` to the
  internal pair. A bare `nil` for `status:` fits both pairs, so the call
  is ambiguous wherever the internal pair is visible: inside TrackerKit,
  and in tests under `@testable import`. Write the type there: `nil as
  GoalStatus?`, or `nil as (type: String, unit: String)?` for the internal
  pair (`FigureHelpersTests` writes both). A caller outside the module
  sees only the public pair, so `status: nil` needs no type there.

### 3.5 `measureRecord.js`

```swift
// Util/Measure/MeasureRecord.swift
public enum MeasureRecord {
    /// cleanMeasure(substrate, value): a non-object value, or a nil or "" substrate, comes back as it is.
    public static func cleanMeasure(_ substrate: String?, _ value: JSONValue?) -> JSONValue?
    /// The store's call (02): the substrate's raw value, the record's value object.
    public static func cleanMeasure(_ substrate: Substrate, _ value: JSONObject) -> JSONObject
}
```

### 3.6 `trackerMetrics.js`

```swift
// Util/Measure/TrackerMetrics.swift

/// metricKind's values.
public enum MetricKind: String, Sendable, Hashable, CaseIterable {
    case count, duration, pace, speed, ratio, measure, number
}

/// metricProblem's codes, in the order 2.5.3 checks them.
public enum MetricProblemCode: String, Sendable, Hashable { case input, basis, period, aggregation, choice, field, over, rollup }
public struct MetricProblem: Sendable, Hashable {
    public var code: MetricProblemCode
    public var name: String                  // the word the metric names; "" when none
}

/// A period's inclusive local day keys.
public struct MetricWindow: Sendable, Hashable { public var from: String; public var to: String }

/// opts.live: a running clock on a time tracker (02's running timer, read by 05 trackerPage.metricTiles).
public struct LiveSession: Sendable, Hashable {
    public var seconds: Double               // floored and held at 0 or more where it is read
    public var category: String?
    public init(seconds: Double, category: String?)
}

/// One bar of a metric's small chart, oldest first.
public struct MetricBar: Sendable, Hashable {
    public var key: String; public var label: String; public var long: String
    public var value: Double?; public var text: String; public var empty: Bool
}

/// deriveMetric's result. Field names are the JS keys.
public struct DerivedMetric: Sendable, Hashable {
    public var key: String
    public var label: String
    public var basis: String?                // the raw string, nil when absent or not a string
    public var aggregation: String?
    public var period: String?
    public var periodWords: String           // "today" … "all time"; "" for an unknown period
    public var direction: GoalDirection?
    public var kind: MetricKind?
    public var broken: Bool
    public var problem: MetricProblem?
    public var value: Double?                // a record number; nil for an empty window or not loaded
    public var count: Int
    public var text: String
    public var figure: String
    public var unit: String
    public var unitText: String { unit }
    public var target: Double?               // a record number
    public var targetText: String
    public var targetWords: String           // "at least 10 km", "at most 5:30 /km"
    public var status: GoalStatus            // 04's R12 shape
    public var series: [MetricBar]
}

/// metricOptions' element.
public struct MetricBasisOption: Sendable, Hashable {
    public var id: String                    // "value", "count", "field:distance", "rollup:volume", "ratio:time/distance"
    public var label: String
    public var basis: MetricBasis
    public var field: String?
    public var over: String?
    public var aggregation: MetricAggregation?   // the implied one: count, ratio's sum
    public var kind: MetricKind?
    public var aggregations: [MetricAggregation] // How's choices; [] where the basis implies one
    public var categories: Bool              // a time category may narrow it
}

/// metricTargetSpec's result.
public struct MetricTargetSpec: Sendable, Hashable {
    public var kind: MetricKind
    public var unit: String                  // "km", "/km", "/100 m", "km/h", "" for a count or a duration
    public var per: MeasureUnit?             // pace only
    public var count: Int?                   // pace only, and only when not 1 (100, 500)
    public var step: Double
    public var decimals: Int
    public var scale: Int                    // metricTargetScale
    public var direction: GoalDirection      // .decrease for a pace
    public var dimension: MeasureDimension?  // measure only
    public var signed: Bool?                 // measure only: a temperature or an elevation
}

/// metricGoalOf's result.
public struct MetricGoal: Sendable, Hashable { public var targetValue: Double; public var direction: GoalDirection }

/// PERIOD_OPTIONS' and AGGREGATION_OPTIONS' elements.
public struct MetricChoice<ID: Hashable & Sendable>: Sendable, Hashable { public var id: ID; public var label: String }

public struct TrackerMetrics: Sendable {
    public let cal: JSCalendar
    public let locale: Locale                // counts, plain ratios, free-text figures, durations, chart labels (fact 21)
    public let words: DateWords
    public init(cal: JSCalendar, locale: Locale, words: DateWords)

    // The vocabulary (1.5).
    public static let maxMetrics = 8
    public static let bases: [MetricBasis]               // value, field, rollup, count, ratio
    public static let aggregations: [MetricAggregation]  // sum, mean, max, min, latest, count
    public static let periods: [MetricPeriod]            // day, week, month, year, all
    public static let substrates: [Substrate]            // number, time, dataset
    public static let basesFor: [Substrate: [MetricBasis]]
    public static let periodWords: [MetricPeriod: String]
    public static let periodOptions: [MetricChoice<MetricPeriod>]           // Today … All time
    public static let aggregationOptions: [MetricChoice<MetricAggregation>] // Total, Average, Most, Least, Latest
    public static let impliedAggregation: [MetricBasis: MetricAggregation]  // count → count, ratio → sum
    public static let seriesLength: [MetricPeriod: Int]                     // 7, 8, 6, 5, 12
    public static let ratioScale = 6

    // Which trackers carry metrics (2.5.2).
    public static func metricsOfferedFor(_ substrate: Substrate?, inputMethod: String?) -> Bool
    public static func offersMetrics(_ t: TrackerRef?) -> Bool
    public static func metricsOf(_ t: TrackerRef?) -> [MetricDef]

    // Columns (2.5.4).
    public static func durationUnitSeconds(_ unit: String?) -> Double?
    public static func columnSeconds(_ field: FieldDef?, tracker: TrackerRef?) -> Double?

    // What a metric is (2.5.3, 2.5.4).
    public static func metricProblem(_ t: TrackerRef?, _ metric: MetricDef?) -> MetricProblem?
    public static func isBrokenMetric(_ t: TrackerRef?, _ metric: MetricDef?) -> Bool
    public static func ratioKind(_ t: TrackerRef?, _ metric: MetricDef?) -> MetricKind      // .pace, .speed or .ratio
    public static func metricKind(_ t: TrackerRef?, _ metric: MetricDef?) -> MetricKind?
    public static func metricFigureOpts(_ metric: MetricDef?) -> FigureOpts                // field: .column, .rollup or nil
    public static func metricTargetScale(_ t: TrackerRef?, _ metric: MetricDef?) -> Int

    // Windows (2.5.5).
    public func metricWindow(_ period: String?, now: Date) -> MetricWindow?

    // Targets (2.5.9). `opts` carries only system and owner here; nil falls back to `viewer`.
    public static func metricTargetSpec(_ t: TrackerRef?, _ metric: MetricDef?, _ opts: FigureOpts = .init(),
                                        viewer: UnitsViewer) -> MetricTargetSpec?
    public static func metricTargetToDisplay(_ t: TrackerRef?, _ metric: MetricDef?, _ stored: JSONValue?,
                                             _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> Double?
    public static func metricTargetInputText(_ t: TrackerRef?, _ metric: MetricDef?, _ stored: JSONValue?,
                                             _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> String
    /// display: a JSON number, or a string (a pace's text through parsePace; anything else through jsNumber).
    /// seeds: opts.seeds' `stored` values, then opts.seed.
    public static func metricTargetToStored(_ t: TrackerRef?, _ metric: MetricDef?, _ display: JSONValue?,
                                            seeds: [JSONValue?] = [], _ opts: FigureOpts = .init(),
                                            viewer: UnitsViewer) -> Int?
    public func metricTargetText(_ t: TrackerRef?, _ metric: MetricDef?, _ stored: JSONValue?,
                                 _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> String
    public static func parsePace(_ text: String?) -> Int?
    public static func paceText(_ seconds: Double?) -> String
    public static func metricGoalOf(_ metric: MetricDef?) -> MetricGoal?

    // Deriving (2.5.10 to 2.5.12).
    public func deriveMetric(_ t: TrackerRef?, _ entries: [EntryRef]?, _ metric: MetricDef?, now: Date,
                             live: LiveSession? = nil, _ opts: FigureOpts = .init(),
                             viewer: UnitsViewer) -> DerivedMetric
    public func deriveMetrics(_ t: TrackerRef?, _ entries: [EntryRef]?, now: Date, live: LiveSession? = nil,
                              _ opts: FigureOpts = .init(), viewer: UnitsViewer) -> [DerivedMetric]

    // What it counts (2.5.13).
    public static func metricOptions(_ t: TrackerRef?) -> [MetricBasisOption]
    public static func metricOptionId(_ metric: MetricDef?) -> String
    public static func metricCategories(_ t: TrackerRef?) -> [String]
    public static func withMetricOption(_ metric: MetricDef?, _ option: MetricBasisOption) -> MetricDef

    // Names and keys (2.5.14 to 2.5.16).
    public static func suggestedLabel(_ t: TrackerRef?, _ metric: MetricDef?) -> String
    public static func metricKeyFrom(_ label: String?) -> String
    /// existing: the keys taken (callers pass `metrics.compactMap(\.key)`); empty strings are ignored.
    public static func newMetricKey(_ label: String?, existing: [String]) -> String
    public static func freshAggregation(_ t: TrackerRef?, _ option: MetricBasisOption) -> MetricAggregation
    public static func newMetric(_ t: TrackerRef?, existing: [MetricDef]) -> MetricDef?

    // Cleaning for a write (2.5.17).
    public static func cleanMetrics(_ list: [JSONValue]?, keepUnknown: Bool = false) -> [MetricDef]
}
```

- `TrackerMetrics` holds the calendar, the locale and the date words as 04
  `Readings` does, and takes the units viewer per call (C-163): the
  measured figures print in `viewer.locale` through 07's first half,
  everything else in `locale`, the same one (a post passes en-US for both).
  Its printers build 04's helpers from those three
  (`Analytics(cal:words:)`, `Dates(cal:words:)`, `JSFormat.formatNum(_:locale:)`,
  `Readings(cal:locale:words:viewer:)` for `fmtReal` and `fmtShort`).
- The statics need no calendar or locale: they never print a count or read
  a date. `metricTargetToDisplay`, `metricTargetInputText` and
  `metricTargetToStored` are ungrouped and locale-free (2.5.9).
- `opts` is the first half's `FigureOpts`; only `system` and `owner` are
  read (JS `viewerOpts`), and `field` comes from the metric, never the
  caller. `system` falls back to `viewer.system` (`systemOf`).
- `MetricDef` values made here (`withMetricOption`, `newMetric`,
  `cleanMetrics`) are built over a `JSONObject` with exactly the JS keys;
  `withMetricOption` keeps the metric's other keys as they were.
- A metric is read through its raw JSON where JS coerces: `label` and
  `key` through 01 `jsString` (a number label `42` reads `"42"`),
  `goal.targetValue` through 01 `jsNumber`, `basis`, `aggregation` and
  `period` as raw strings (01 `basisRaw`, `aggregationRaw`, `periodRaw`).
- `DerivedMetric.basis`, `aggregation` and `period` are `String?`: a
  non-string raw value (never written by the app) reads nil where the JS
  echoes it.
- The two sorts are `stableSorted(by:)` with `jsLocaleCompare`; `max` and
  `min` over the window are a plain fold (no `NaN` reaches them).
- `parsePace` is two anchored suffix strips; Swift `Regex` literals are
  fine on Linux, with `[0-9]` for `\d` and 06 `JSText.isWhitespace` for
  `\s` (00's gotchas 7 and 8).
- `metricKeyFrom` uses `decomposedStringWithCompatibilityMapping`
  (Foundation, present on Linux) and works on Unicode scalars; everything
  that survives is ASCII, so the 64 cut is plain.
- 09's workout calls in their Swift form (09 §3.6, C-183; each takes
  the `TrackerRef?` overload): `isWorkout(t)` and `sportOf(t)` are
  `Workout.isWorkout(t)` and `Workout.sportOf(t)` (a `Workout.Sport?`);
  `isMovingField(t, field)` and `movingUnitSeconds(field)` are
  `Workout.isMovingField(t, field?.raw)` and
  `Workout.movingUnitSeconds(field?.raw)` (09 takes the column's record
  object; 07 holds 01's `FieldDef` lens); `timeUnitSeconds(word)` is
  `Workout.timeUnitSeconds(word)`; `paceDistanceFor(t, system)` is
  `Workout.paceDistance(Workout.sportEntry(of: t), system:)`, whose
  `unit` (a `MeasureUnit`) and `count` are the JS's `per` and `count`
  (no sport reads the fallback's km or mi and 1, as the JS's
  `paceUnit(sys)`).

### 3.7 `metricForm.js`

```swift
// Util/Measure/MetricForm.swift

/// targetOf's direction: no target, At least, At most.
public enum MetricTargetDirection: String, Sendable, Hashable { case none, increase, decrease }

public struct MetricTargetRow: Sendable, Hashable {
    public var direction: MetricTargetDirection
    public var display: Double?              // nil without a target
    public var text: String                  // what the input holds: "6.21", "5:30"; "" without a target
    public var spec: MetricTargetSpec?
}

public struct AddedMetric: Sendable, Hashable { public var metrics: [MetricDef]; public var added: MetricDef }
public struct RemovedMetric: Sendable, Hashable { public var metric: MetricDef; public var index: Int }
public struct MetricRemoval: Sendable, Hashable { public var metrics: [MetricDef]; public var removed: RemovedMetric? }

/// editMetric's one change.
public enum MetricChange: Sendable, Hashable {
    case label(String)                       // held to 64 graphemes and 640 bytes, never re-keys
    case option(String)                      // an id from metricOptions(spec)
    case choice(String?)                     // nil or "": every session
    case aggregation(String)                 // ignored on count and ratio
    case period(String)
}

public struct MetricForm: Sendable {
    public let core: TrackerMetrics
    public init(core: TrackerMetrics)

    public static let labelMax = 64                       // METRIC_LABEL_MAX
    static let labelBytes = 640
    public static let privateNote = "Its name and target stay in the public record."   // METRIC_PRIVATE_NOTE
    static let addPeriods: [MetricPeriod] = [.week, .month, .year, .all, .day]
    static let defaultDisplay: [MetricKind: Double] = [.count: 1, .duration: 3600, .pace: 300, .speed: 20]

    // The section and the list (2.6.1).
    public static func metricsSectionOffered(_ spec: TrackerRef?, metrics: [MetricDef]) -> Bool
    /// viewer: what 05 TrackerPage.figureSpec reads (the head and the row); the new metric's own words need none.
    public func addMetric(_ spec: TrackerRef, _ metrics: [MetricDef], entries: [EntryRef]?, now: Date,
                          viewer: UnitsViewer) -> AddedMetric?
    public static func moveMetric(_ metrics: [MetricDef], index: Int, delta: Int) -> [MetricDef]
    public static func removeMetric(_ metrics: [MetricDef], index: Int) -> MetricRemoval
    public static func restoreMetric(_ metrics: [MetricDef], _ removed: RemovedMetric?) -> [MetricDef]

    // Editing one (2.6.2).
    public static func labelFollows(_ spec: TrackerRef?, _ metric: MetricDef) -> Bool
    public static func editMetric(_ spec: TrackerRef?, _ metric: MetricDef, _ change: MetricChange) -> MetricDef

    // The target (2.6.3). Every figure is the owner's: FigureOpts(system: system, owner: true).
    public static func targetOf(_ spec: TrackerRef?, _ metric: MetricDef, system: UnitSystem) -> MetricTargetRow
    /// direction nil: keep (the goal's, else the spec's default). display nil: the JS `display` key absent
    /// (a direction alone); .null and anything unreadable keep the stored amount.
    public func setMetricTarget(_ spec: TrackerRef?, _ metric: MetricDef, direction: MetricTargetDirection?,
                                display: JSONValue?, system: UnitSystem) -> MetricDef
    public func startTarget(_ spec: TrackerRef?, entries: [EntryRef]?, _ metric: MetricDef,
                            direction: GoalDirection?, now: Date, system: UnitSystem) -> MetricDef

    // What its row says (2.6.4, 2.6.5).
    public static func metricProblemWords(_ problem: MetricProblem?) -> String
    public func metricRowMeta(_ spec: TrackerRef?, entries: [EntryRef]?, _ metric: MetricDef, now: Date,
                              system: UnitSystem) -> String
    public static func metricPrivacyLine(_ spec: TrackerRef?, _ metric: MetricDef, name: String?) -> String

    // When Logged as changes (2.6.6).
    public static func metricsOnInputSwitch(_ metrics: [MetricDef], from: String?, to: String?) -> [MetricDef]
}
```

- `system:` has no default (C-165). Inside, the owner's options are
  `FigureOpts(system: system, owner: true)` and the viewer the core needs
  is `UnitsViewer(system: system, did: nil)`: with `owner` set, the DID is
  never read.
- `editMetric` and `setMetricTarget` return an equal value where the JS
  returns the same object; 12's editor compares with `==` before it marks
  the draft changed.
- A non-object metric is not representable: 05's draft holds `MetricDef`s
  (C-166), so the JS branches that hand a non-object back have no
  Swift twin. A bogus direction string is not representable either: the
  enum has three cases.
- `restoreMetric`'s index is an `Int`, so the JS "not an integer → the
  end" case is gone; the clamp to `0...metrics.count` stays.
- `addMetric` reads what the page already prints through 05
  `TrackerPage.figureSpec(spec, entries, now:, where: .head, running: nil,
  context: nil, viewer:)` and the same with `.row` (the JS passes no clock
  and no context), then 05 `TrackerPage.repeatsFigure` over each.

---

## 4. Port order and dependencies

| Step | Swift files | Depends on (this spec) | Depends on (other specs) |
|---|---|---|---|
| 1 | `Units.swift`: the enums and tables, `isDimension`, `isUnitOf`, `unitsForDimension`, the systems, the conversions, `decimalsFor`, `stepFor`, `unitWords`, `measureFields`, `pickedUnit`, `recogniseUnit` | | 01 `UnitSystem`, `MeasureDimension`, `MeasureUnit` (`Model/Enums.swift`, extended here), `LexEnum`, `JSONValue`, `jsNumber`; 06 `JSText.trim`, `JSText.collapseWS` |
| 2 | `Measure.swift` and `Units.swift`'s printing: `measureOf`, `measureOfSpec`, `displayUnit`, stored and display, `formatNumberIn`, `formatMeasure`, `formatStoredMeasure`, `paceUnit`, `formatPace`, `formatSpeed`, `baseToStored` | 1 | 01 `SpaceURI.isSpace`, `SpaceURI.parse`, `jsRound`, `jsNumberString`, `Scale.pow10`; 04 `DurationText.clockText`; 06 `JSLocaleNumber.fixed` |
| 3 | `Figures.swift` | 1, 2 | 01 `toStored`, `fromStored`, `jsTruthy`, `jsString`; 06 `JSText` (`isWhitespace`, `trim`) |
| 4 | `FigureHelpers.swift` | 3 | 01 `jsToFixed`, `jsNumberString`, `Scale.clamp`; 04 `GoalStatus` (a type only) |
| 5 | `MeasureRecord.swift` | 1 | 01 `Substrate` |
| 6 | `TrackerMetrics.swift` | 1 to 4 | 01 `MetricDef`, `TrackerRef`, `EntryRef`, `FieldDef`, `jsNumber`, `jsString`, `jsRound`, `jsLocaleCompare`, `Array.stableSorted(by:)` (00 C-19); 04 `Analytics`, `Dates`, `DateWords` (with C-164's `monthLongYear`), `Readings`, `DatasetSchema`, `JSFormat.formatNum`, `DurationText`, `GoalStatus`; 05 `Connections.unitFor`; 06 `JSText`; 09 `Workout` (`isMovingField`, `movingUnitSeconds`, `timeUnitSeconds`, `paceDistance` with `sportEntry(of:)`, `isWorkout`, `sportOf`: 3.6's last note) |
| 7 | `MetricForm.swift` | 6 | 01 `toStored`; 05 `TrackerPage.figureSpec`, `TrackerPage.repeatsFigure`; 06 `JSText.clampText`; 08 `FieldPrivacy` (`hasFieldVisibility`, `metricInputs`, `metricReadsPrivate`, `metricVisibilityWords`, `partKeysOf`) |

Steps 1 to 5 are built. K2.1a (2026-12-17) built them with
`UnitsTests`, `UnitsParityTests`, `FiguresTests`, `FigureHelpersTests`
and `MeasureRecordTests` (43 tests). Step 4's two public
`statusFigureOpts` overloads over 04's `GoalStatus` were built with 04's
goal engine at K2.2 wave 3 (2026-12-18, `8075ecc8`), one line each over
the internal `(type, unit)` pair (3.4), with
`FigureHelpersTests.statusOptsOverGoalStatus`; the five suites hold 44
tests.
Steps 1 and 2 need only the K1 foundation plus 04's `clockText` and 06's
`JSLocaleNumber`; step 5 needs only step 1. Step 6, the metrics, comes after
step 4 and after 04's readings, dataset schema and chart buckets and 09's
moving time and pace distance; step 7 after step 6 and 05's
`TrackerPage.figureSpec`, so the second half lands later than the first
(section "For 00 and the README": K2.4a).

Who waits for this spec (its Swift ports call these by name): 04 `goals`,
`goalPace`, `goalText`, `goalForm`, `readings`, `dataset`, `checkinFlow`; 05
`trackerForm`, `trackerDraft`, `trackerSettings`, `spec`, `trackerPage`,
`trackerPageLog`, `boardTiles`, `charts`, `dashboard`, `homeModel`, `kept`,
`guardrails`, `entryActions`, `exportData`, `agentInstructions`,
`youSettings`, `onboardingPresets`; 06 `feedItem`, `friendsFeed`,
`friendsGroups`, `friendsProfile`, `challenge`, `challengeEdit`,
`challengeView`, `groups`, `shareText`, `shareLog`; 09 `workout`; the second
half's `trackerMetrics`; 02 (`setUnits`, `unitsViewer`, `cleanMeasure`). So
this spec is ported before 04's goal stack (README K2.2).

Who waits for the second half: 05 `trackerPage` (`metricTiles`, the period
words, `deriveMetric`, `deriveMetrics`, `metricsOf`), 05 `boardTiles`
(`metricLines`: `deriveMetrics`, `metricsOf`), 05 `trackerDraft`
(`buildFields`: `cleanMetrics`, `suggestedLabel`), 05 `trackerForm`
(`isBrokenMetric`); 08 `fieldPrivacy`
(`metricProblem`, `suggestedLabel`); 02 `trackerStore` (`isBrokenMetric` in
`joinChallengeByClone`); 12's screens: the tracker page and History
(`metricsOf`, `isBrokenMetric`), someone else's tracker (`metricsOf`),
Settings (`metricsSectionOffered`), How you log it (`metricsOnInputSwitch`),
the columns editor (`durationUnitSeconds`) and the Metrics editor (every
`metricForm` export and the options, categories, problems and names of
`trackerMetrics`). 09 `workout` is a dependency, not a waiter (`workout.js`
never imports `trackerMetrics`); 09's `defaultMetrics` vectors in 5.5.6 run
`metricProblem` over its output.

---

## 5. Test vectors

All vectors: `TZ=Europe/London`, Node 22, locale `en-US`; Swift suites pin
`Locale(identifier: "en_US")` (in 5.1 to 5.4 only `deviceSystem` reads a
locale, and only where a row names one; 5.5 and 5.6 build `TrackerMetrics`
with it). `V(system, did)` is `UnitsViewer(system:, did:)`.
`ME = "did:plc:me"`, `THEM = "did:plc:them"`. Fixtures (record values as
JSON; a holder is `FigureHolder(uri:value:)`):

- `RUN(did, extra)`: `at://<did>/app.ethogram.number/run`, `{ name:
  "Run", inputMethod: "value", dimension: "distance", unit: "m", scale: 3,
  goal: RUN_GOAL, ...extra }`, `RUN_GOAL = { type: "reach", basis: "value",
  aggregation: "sum", direction: "increase", targetValue: 20000000, period:
  "week", scope: "current", cadence: { frequency: "weekly" } }`. `RUN` alone is
  `RUN(ME, {})`. (Some benches use rkey `3krun` and no goal; nothing below
  depends on either.)
- `WATER`: `at://ME/…number/3kw`, `{ inputMethod: "counter", unit: "glasses",
  scale: 0 }`. `SLEEP`: `at://ME/…number/s`, `{ inputMethod: "value", unit:
  "hrs", scale: 1 }`. `ODD`: `{ inputMethod: "value", unit: "x", scale: 9 }`.
  `GLASSES`: `at://ME/…number/g`, `{ inputMethod: "value", unit: "glasses",
  scale: 0, goal: { type: "reach", targetValue: 8 } }`.
- `MASS(extra)`: `at://ME/…number/w`, `{ inputMethod: "value", dimension:
  "mass", unit: "g", scale: 1, ...extra }`. `TEMP`: `at://ME/…number/t`, `{
  inputMethod: "value", dimension: "temperature", unit: "°C", scale: 2 }`.
- `LIFT` (THEM's): `at://THEM/app.ethogram.dataset/3kl`, `{ fields: [ {
  key: "weight", type: "number", dimension: "mass", unit: "g", scale: 1,
  unitOverride: "lb" }, { key: "reps", type: "number", unit: "reps", scale: 0
  }, { key: "secs", type: "duration", unit: "min", scale: 2 } ], rollups: [ {
  key: "vol", expr: "reps * weight", dimension: "mass" }, { key: "n", expr:
  "reps", unit: "r", scale: 1 } ] }`.
- `LIFTS` (ME's, check-trackers): `at://ME/…dataset/lifts`, `{ name: "Lifts",
  inputMethod: "form", fields: [ { key: "sets", label: "Sets", type: "number",
  scale: 0 }, { key: "reps", label: "Reps", type: "number", scale: 0 }, { key:
  "weight", label: "Weight", type: "number", dimension: "mass", unit: "g",
  scale: 1 } ], rollups: [ { key: "volume", label: "Volume", expr: "sets *
  reps * weight", dimension: "mass", unit: "g", scale: 0 } ] }`; `VOL = {
  type: "reach", basis: "rollup", key: "volume", targetValue: 10000000 }`.
- `WORK(did, sport, extra, mode = "workout")`:
  `at://<did>/app.ethogram.dataset/3kw`, `{ entryMode: mode, sport,
  fields: [ { key: "distance", label: "Distance", type: "number", dimension:
  "distance", unit: "m", scale: 3, ...extra }, { key: "elevation", type:
  "number", dimension: "elevation", unit: "m", scale: 3 }, { key: "moving",
  type: "duration", unit: "s", scale: 0 } ] }`.
- `DS(did)` (measureOf's columns): `at://<did>/…dataset/3kx`, `{ fields: [ {
  key: "exercise", type: "text" }, { key: "weight", type: "number", dimension:
  "mass", unit: "g", scale: 1, unitOverride: "lb" }, { key: "reps", type:
  "number", unit: "reps", scale: 0 }, { key: "d", type: "duration", dimension:
  "distance" }, { key: "notype", dimension: "mass" }, { key: "emptytype",
  type: "", dimension: "mass" } ], rollups: [ { key: "volume", expr: "reps *
  weight", dimension: "mass" }, { key: "pinned", expr: "reps", dimension:
  "mass", unitOverride: "lb" } ] }`.

### 5.1 Units (`UnitsTests`, `UnitsParityTests`)

Produced by `check-units.mjs` (asserted lines) and throwaway scripts importing
`src/utils/units.js` (every printed value).

#### 5.1.1 Tables

- Every cell of the two tables in 2.1.2 (the `toBase(1)`/`fromBase(1)`
  columns are node output, compared as `Double`s).
- `MeasureDimension.pickerOrder` → distance, mass, volume, length, elevation,
  temperature, speed. `UnitSystem.allCases.map(\.words)` → `["Metric",
  "Imperial"]`. `Units.sportDistanceUnits` → swim `(m, yd)`, row `(m, yd)`.
- For every dimension (check-units "every dimension"): base and scale as the
  table; `unit(.metric)` and `unit(.imperial)` are units of it; every unit's
  counterpart is a unit of it with the opposite system; each pin's system is
  the unit's.
- `unitsForDimension("mass")` → `[kg, lb, g, oz]`; `("nope")` → `[]`.
  `isDimension("distance")` true; `("constructor")`, `("toString")`, `(nil)`
  false. `isUnitOf("yd", "distance")` true; `("ft", "distance")` false;
  `("km", "nope")` false.

#### 5.1.2 Conversions

| Call | Expected |
|---|---|
| `toBase(1, "mi")`, `(1, "lb")`, `(1, "oz")`, `(1, "fl oz")`, `(1, "mph")` | 1609.344, 453.59237, 28.349523125, 29.5735295625, 0.44704 |
| `toBase(100, "°F")`, `(32, "°F")`, `(98.6, "°F")`, `(-40, "°F")` | 37.77777777777778, 0, 37, -40 |
| `toBase(10, "km/h")`, `(36, "km/h")` | 2.7777777777777777, 10 |
| `toBase(3.1, "mi")`, `(26.2, "mi")`, `(0.1, "km")`, `(0.3, "km")` | 4988.9664, 42164.8128, 100, 300 |
| `toDisplay(100, "°F")`, `(0, "°F")`, `(37, "°F")` | 212, 32, 98.6 |
| `toDisplay(10, "km/h")`, `(1609.344, "mi")`, `(5230, "mi")` | 36, 1, 3.2497713354012565 |
| `toDisplay(1000, "L")`, `(42195, "km")`, `(1508.76, "yd")` | 1, 42.195, 1650 |
| `toDisplay(.null, "km")`, `toBase(.null, "km")`, `toBase("", "km")`, `toBase("3.1", "mi")` | 0, 0, 0, 4988.9664 |
| `toDisplay(5, "furlong")`, `toBase("x", "km")`, `toDisplay(nil, "km")` | nil, nil, nil |
| `storedToDisplay(.null, distance, unit km)`; `displayToStored(.null, distance, unit km)`; `displayToStored(.null, temperature, unit °F)` | 0; 0; -1778 |
| `storedToBase(.null, distance)`, `storedToBase(nil, distance)` | 0, nil |
| `displayToStored(5.23, distance, unit km)`, `(3.1, distance, unit mi)` | 5230000, 4988966 |
| `displayToStored(68, temperature, unit °F)`, `(-0.005, temperature, unit °C)` | 2000, 0 |
| `displayToStored(0.0005, distance, unit m)`, `(-0.0005, distance, unit m)` | 1, 0 (JS `-0`) |
| `storedToDisplay(4988966, distance, unit mi)`, `(2000, temperature, unit °F)` | 3.099999751451523, 68 |
| `storedToBase(5230000, distance)` | 5230 |

check-units "stored integers": for every dimension and each of its units, each of
0.5, 3.1, 25, 26.2, 98.6, 1650 and 180.4 (cut to the unit's places) stores as an
integer and reads back the same at the unit's places.

#### 5.1.3 Stored integers and the MCP parity (check-units "parity", node)

Samples `S = [0, 1, 2.5, 3.1, 5, 21.0975, 42.195, 80, 98.6, 123.456, -40,
1e6]`. `displayToStored(x, measureOfSpec({ dimension }), unit: u)` for each
dimension and unit, in sample order (the MCP's `toStoredIn` gives the same
integers):

| Dimension | Unit | Stored |
|---|---|---|
| distance | `km` | 0, 1000000, 2500000, 3100000, 5000000, 21097500, 42195000, 80000000, 98600000, 123456000, -40000000, 1000000000000 |
| distance | `mi` | 0, 1609344, 4023360, 4988966, 8046720, 33953135, 67906270, 128747520, 158681318, 198683173, -64373760, 1609344000000 |
| distance | `m` | 0, 1000, 2500, 3100, 5000, 21098, 42195, 80000, 98600, 123456, -40000, 1000000000 |
| distance | `yd` | 0, 914, 2286, 2835, 4572, 19292, 38583, 73152, 90160, 112888, -36576, 914400000 |
| elevation | `m` | 0, 1000, 2500, 3100, 5000, 21098, 42195, 80000, 98600, 123456, -40000, 1000000000 |
| elevation | `ft` | 0, 305, 762, 945, 1524, 6431, 12861, 24384, 30053, 37629, -12192, 304800000 |
| length | `cm` | 0, 100, 250, 310, 500, 2110, 4220, 8000, 9860, 12346, -4000, 100000000 |
| length | `in` | 0, 254, 635, 787, 1270, 5359, 10718, 20320, 25044, 31358, -10160, 254000000 |
| length | `mm` | 0, 10, 25, 31, 50, 211, 422, 800, 986, 1235, -400, 10000000 |
| length | `m` | 0, 10000, 25000, 31000, 50000, 210975, 421950, 800000, 986000, 1234560, -400000, 10000000000 |
| length | `ft` | 0, 3048, 7620, 9449, 15240, 64305, 128610, 243840, 300533, 376294, -121920, 3048000000 |
| mass | `kg` | 0, 10000, 25000, 31000, 50000, 210975, 421950, 800000, 986000, 1234560, -400000, 10000000000 |
| mass | `lb` | 0, 4536, 11340, 14061, 22680, 95697, 191393, 362874, 447242, 559987, -181437, 4535923700 |
| mass | `g` | 0, 10, 25, 31, 50, 211, 422, 800, 986, 1235, -400, 10000000 |
| mass | `oz` | 0, 283, 709, 879, 1417, 5981, 11962, 22680, 27953, 34999, -11340, 283495231 |
| volume | `ml` | 0, 10, 25, 31, 50, 211, 422, 800, 986, 1235, -400, 10000000 |
| volume | `L` | 0, 10000, 25000, 31000, 50000, 210975, 421950, 800000, 986000, 1234560, -400000, 10000000000 |
| volume | `fl oz` | 0, 296, 739, 917, 1479, 6239, 12479, 23659, 29160, 36510, -11829, 295735296 |
| temperature | `°C` | 0, 100, 250, 310, 500, 2110, 4220, 8000, 9860, 12346, -4000, 100000000 |
| temperature | `°F` | -1778, -1722, -1639, -1606, -1500, -606, 566, 2667, 3700, 5081, -4000, 55553778 |
| speed | `km/h` | 0, 278, 694, 861, 1389, 5860, 11721, 22222, 27389, 34293, -11111, 277777778 |
| speed | `mph` | 0, 447, 1118, 1386, 2235, 9431, 18863, 35763, 44078, 55190, -17882, 447040000 |

`toBase(x, u)` over the same samples, the doubles a port gets wrong first
(compare as `Double`; the integer-looking rows of km, m, kg, g, ml, L and °C
are `x * f` exactly):

| Unit | `toBase` |
|---|---|
| `cm` | 0, 0.01, 0.025, 0.031000000000000003, 0.05, 0.210975, 0.42195, 0.8, 0.986, 1.23456, -0.4, 10000 |
| `mm` | 0, 0.001, 0.0025, 0.0031000000000000003, 0.005, 0.0210975, 0.042195, 0.08, 0.0986, 0.12345600000000001, -0.04, 1000 |
| `mi` | 0, 1609.344, 4023.36, 4988.9664, 8046.72, 33953.13504, 67906.27008, 128747.52, 158681.3184, 198683.17286400002, -64373.76, 1609344000 |
| `yd` | 0, 0.9144, 2.286, 2.8346400000000003, 4.572, 19.291554, 38.583108, 73.152, 90.15983999999999, 112.8881664, -36.576, 914400 |
| `ft` | 0, 0.3048, 0.762, 0.94488, 1.524, 6.430518, 12.861036, 24.384, 30.05328, 37.6293888, -12.192, 304800 |
| `in` | 0, 0.0254, 0.0635, 0.07874, 0.127, 0.5358765, 1.071753, 2.032, 2.5044399999999998, 3.1357824, -1.016, 25400 |
| `lb` | 0, 453.59237, 1133.980925, 1406.1363470000001, 2267.96185, 9569.665026075001, 19139.330052150002, 36287.3896, 44724.207682, 55998.69963072, -18143.6948, 453592370 |
| `oz` | 0, 28.349523125, 70.8738078125, 87.88352168750001, 141.747615625, 598.1040641296876, 1196.2081282593751, 2267.96185, 2795.262980125, 3499.91872692, -1133.980925, 28349523.125 |
| `fl oz` | 0, 29.5735295625, 73.93382390625, 91.67794164375, 147.8676478125, 623.9275399448437, 1247.8550798896874, 2365.882365, 2915.9500148624998, 3651.029665668, -1182.9411825, 29573529.5625 |
| `°F` | -17.77777777777778, -17.22222222222222, -16.38888888888889, -16.055555555555557, -15, -6.0569444444444445, 5.663888888888889, 26.666666666666668, 37, 50.808888888888895, -40, 555537.7777777778 |
| `km/h` | 0, 0.2777777777777778, 0.6944444444444444, 0.8611111111111112, 1.3888888888888888, 5.860416666666667, 11.720833333333333, 22.22222222222222, 27.38888888888889, 34.29333333333334, -11.11111111111111, 277777.7777777778 |
| `mph` | 0, 0.44704, 1.1176, 1.385824, 2.2352, 9.4314264, 18.8628528, 35.7632, 44.078143999999995, 55.18977024, -17.8816, 447040 |

#### 5.1.4 `measureOf` (node; check-units "whose units", "whose units in a space", "form columns and rollups", "measureOf")

`m(d, o, owner)` = `Measure(dimension: d, override: o, ownerDid: owner, reads: nil, trim: false)`.

| Call | Expected |
|---|---|
| `measureOf(RUN(ME))` | `m(distance, nil, ME)` |
| `measureOf(RUN(THEM, { unitOverride: "yd" }))` | `m(distance, yd, THEM)` |
| `measureOf(RUN(ME, { unitOverride: "kg" }))` | `m(distance, nil, ME)` |
| holder `{ value: { name: "Water", unit: "glasses", scale: 0 } }` | nil |
| holder `{ value: { dimension: "parsecs", unit: "pc" } }` | nil |
| `jsObject { inputMethod: "value", dimension: "mass", unit: "g", scale: 1 }` | `m(mass, nil, nil)` |
| `jsObject { did: "did:plc:x", dimension: "mass" }` | `m(mass, nil, "did:plc:x")` |
| uri `at://alice.test/app.ethogram.number/1`, value `{ dimension: "mass" }` | `m(mass, nil, nil)`; with `did: "did:plc:x"` → owner `did:plc:x` |
| value `{ inputMethod: "counter", dimension: "distance" }` | nil |
| value `{ inputMethod: "value", dimension: "distance", connection: { collection: "x.y.z" } }` | nil |
| value `{ dimension: "distance" }`; `{ inputMethod: "", … }`; `{ connection: "", … }` | `m(distance, nil, nil)` each |
| value `{ dimension: "distance", connection: {} }`; `{ inputMethod: "form", dimension: "distance" }` | nil; nil |
| `DS(ME)` field `"weight"` | `m(mass, lb, ME)` |
| `DS(ME)` fields `"reps"`, `"nope"`, `"d"`, `""` | nil each (`""` is the tracker level, which has no dimension) |
| `DS(ME)` fields `"notype"`, `"emptytype"` | `m(mass, nil, ME)` each |
| `DS(ME)` `.rollup("volume")`, `.rollup("pinned")` | `m(mass, nil, ME)`, `m(mass, lb, ME)` |
| `DS(ME)` `.rollup("nope")`, `.rollup("")` | nil, nil |
| uri `at:space/did:plc:alex/app.ethogram.group/3abc/did:plc:mira/app.ethogram.number/r1` | owner `did:plc:mira` |
| uri `at:space/did:plc:alex/app.ethogram.group/3abc` (a bare space) | owner nil |
| `WORK(THEM, "swim")` field `distance` | `m(distance, nil, THEM)` with `reads (m, yd)`, `trim true` |
| `WORK(THEM, "run")` field `distance` | `trim true`, no `reads` |
| `WORK(THEM, "swim", {}, "generic")` field `distance` | no `trim`, no `reads` |
| `WORK(ME, "swim", { unitOverride: "yd" })` field `distance` | override yd, owner ME, `reads (m, yd)`, `trim true` |
| sport `"ride"` distance; sport `"kayak"` distance; `"kayak"` elevation | trim, no reads; trim, no reads; neither |

#### 5.1.5 `displayUnit` (node; check-units "whose units")

Columns: (metric, owner), (metric, other), (imperial, owner), (imperial,
other), through explicit `opts.system` and `opts.owner`; `measureOfSpec({
dimension, unitOverride: pin }, ME)`.

| Dimension | Pin | Units |
|---|---|---|
| distance | none | km, km, mi, mi |
| distance | km | km, km, km, mi |
| distance | mi | mi, km, mi, mi |
| distance | m | m, m, m, yd |
| distance | yd | yd, m, yd, yd |
| elevation | none | m, m, ft, ft |
| elevation | m | m, m, m, ft |
| elevation | ft | ft, m, ft, ft |
| length | none | cm, cm, in, in |
| length | cm | cm, cm, cm, in |
| length | in | in, cm, in, in |
| length | mm | mm, mm, mm, in |
| length | m | m, m, m, ft |
| length | ft | ft, m, ft, ft |
| mass | none | kg, kg, lb, lb |
| mass | kg | kg, kg, kg, lb |
| mass | lb | lb, kg, lb, lb |
| mass | g | g, g, g, oz |
| mass | oz | oz, g, oz, oz |
| volume | none | ml, ml, fl oz, fl oz |
| volume | ml | ml, ml, ml, fl oz |
| volume | L | L, L, L, fl oz |
| volume | fl oz | fl oz, ml, fl oz, fl oz |
| temperature | none | °C, °C, °F, °F |
| temperature | °C | °C, °C, °C, °F |
| temperature | °F | °F, °C, °F, °F |
| speed | none | km/h, km/h, mph, mph |
| speed | km/h | km/h, km/h, km/h, mph |
| speed | mph | mph, km/h, mph, mph |

From the viewer (no `owner` in opts):

- `V(metric, ME)`: `RUN(ME, { unitOverride: "yd" })` → yd; `RUN(THEM, {
  unitOverride: "yd" })` → m.
- `V(metric, nil)` (signed out): `RUN(ME, { unitOverride: "yd" })` → m;
  `measureOfSpec({ dimension: "distance", unitOverride: "yd" })` (no owner) → m.
- `V(metric, ME)`, `RUN(ME, { unitOverride: "yd" })`: `opts.owner false` → m;
  `opts.system .imperial, owner false` → yd.
- check-units "figures": `figureUnit(RUN(ME), system .metric)` with
  `V(imperial, ME)` → km (an explicit system wins).

#### 5.1.6 Workouts (node; check-units "pace per a workout's distance", "a workout's distance")

- `WORK(ME, "swim", { unitOverride: "km" })` distance, the four columns of
  5.1.5 → km, km, km, mi. With `unitOverride: "m"` → m, m, m, yd.
- `SWIM = measureOf(WORK(THEM, "swim"), distance)`, `RUNW =
  measureOf(WORK(THEM, "run"), distance)`:

| Call | Expected |
|---|---|
| `formatStoredMeasure(1500000, SWIM, system .metric)` | `"1,500 m"` |
| `formatStoredMeasure(1500000, SWIM, system .imperial)` | `"1,640 yd"` |
| `formatStoredMeasure(1500500, SWIM, system .metric)` | `"1,501 m"` |
| `formatStoredMeasure(400000, SWIM, system .imperial)` | `"437 yd"` |
| `formatStoredMeasure(10200000, RUNW, system .metric)` | `"10.2 km"` |
| `formatStoredMeasure(10000000, RUNW, system .metric)` | `"10 km"` |
| `formatStoredMeasure(10250000, RUNW, system .metric)` | `"10.25 km"` |
| `formatStoredMeasure(10200000, RUNW, system .metric, trim false)` | `"10.20 km"` |
| `formatStoredMeasure(10200000, RUNW, system .imperial)` | `"6.34 mi"` |
| `formatStoredMeasure(42195000, ride distance, system .imperial)` | `"26.22 mi"` |
| `displayToStored(1500, SWIM, system .metric)`, `(1640, SWIM, system .imperial)` | 1500000, 1499616 |

#### 5.1.7 Printing (node; check-units "printing")

`dist`, `mass`, … are `measureOfSpec({ dimension })` (no owner); every row
forces `unit`.

| Call | Expected |
|---|---|
| `formatMeasure(42195, dist, unit km)`, `(unit mi)` | `"42.20 km"`, `"26.22 mi"` |
| `formatMeasure(100000, dist, unit km, trim)`, `(1000000, dist, unit km, trim)` | `"100 km"`, `"1,000 km"` |
| `formatMeasure(1000000, dist, unit m, trim)` | `"1,000,000 m"` |
| `formatMeasure(1508.76, dist, unit yd)` | `"1,650 yd"` |
| `formatMeasure(5000, dist, unit km, bare)` | `"5.00"` |
| `formatMeasure(.null, dist)`, `formatMeasure(.double(.nan), dist)` | `""`, `""` |
| `formatMeasure(-0.0001, temp, unit °C)`, `(-0.04, …)`, `(-0.06, …)` | `"0.0 °C"`, `"0.0 °C"`, `"-0.1 °C"` |
| `formatMeasure(82400, mass, unit kg)`, `(unit lb)` | `"82.4 kg"`, `"181.7 lb"` |
| `formatMeasure(1005, dist, unit km)`, `(1450, dist, unit km)` | `"1.01 km"`, `"1.45 km"` |
| `formatMeasure(37, temp, unit °F)` | `"98.6 °F"` |
| `formatMeasure(1234567, volume, unit L)`, `(unit fl oz)` | `"1,234.57 L"`, `"41,745.7 fl oz"` |
| `formatMeasure(2.5, speed, unit km/h)` | `"9.0 km/h"` |
| `formatMeasure(0.178, length, unit cm)` | `"17.8 cm"` |
| `formatStoredMeasure(5230000, dist, unit km)`, `(unit mi)` | `"5.23 km"`, `"3.25 mi"` |
| `formatNumberIn(1650.5, "yd")` | `"1,651"` |
| `formatNumberIn(5, "glasses")`, `(5.5, "glasses")` | `"5"`, `"6"` |
| `formatNumberIn(-0.004, "km")`, trimmed | `"0.00"`, `"0"` |
| `formatNumberIn(-1.5, "km")`, `(10.10, "km", trim)` | `"-1.50"`, `"10.1"` |
| `formatNumberIn(1e21, "m")` | `"1,000,000,000,000,000,000,000"` |
| `formatNumberIn(.double(.infinity), "m")`, `formatNumberIn("3.1", "km")` | `""`, `"3.10"` |
| `decimalsFor("glasses")`, `stepFor("glasses")`, `unitWords("glasses")`, `unitWords("")` | 0, 1, `"glasses"`, `""` |

#### 5.1.8 Pace and speed (node; check-units "pace and speed")

| Call | Expected |
|---|---|
| `paceUnit(.metric)`, `paceUnit(.imperial)` | km, mi |
| `formatPace(1650, 5000, system .metric)`, `(system .imperial)` | `"5:30 /km"`, `"8:51 /mi"` |
| `formatPace(10830, 42195, bare, system .metric)` | `"4:17"` |
| `formatPace(7200, 1000, system .metric)` | `"2:00:00 /km"` |
| `formatPace(0, 5000)`, `formatPace(100, 0)` | `""`, `""` |
| `formatPace(1, 1e9, system .metric)` | `"0:00 /km"` |
| `formatPace(112, 100, per m, count 100)`, `(per yd, count 100)` | `"1:52 /100 m"`, `"1:42 /100 yd"` |
| `formatPace(125, 500, per m, count 500)` | `"2:05 /500 m"` |
| `formatPace(29.5, 100, per m, count 100)` | `"0:30 /100 m"` |
| `formatPace(1650, 5000, system .metric)` with JS `per: "furlong"` (Swift: `per: nil`) | `"5:30 /km"` |
| `formatPace(1650, 5000, count 0, system .metric)`, `(count 2.5)` | `"5:30 /km"`, `"13:45 /2.5 km"` |
| `formatSpeed(3600, 30000, system .metric)`, `(system .imperial)` | `"30.0 km/h"`, `"18.6 mph"` |
| `formatSpeed(3600, 0, system .metric)`, `formatSpeed(0, 100, system .metric)` | `"0.0 km/h"`, `""` |
| `formatSpeed(3600, 30000, bare)`, `(trim)` (metric) | `"30.0"`, `"30 km/h"` |
| JS `formatSpeed(3600, 30000, { system: "metric", unit: "mph" })` (JS only: Swift's `formatSpeed` has no `unit`, and the forced unit is what it does) | `"30.0 km/h"` (the unit is forced) |
| `formatSpeed(5400, 40000, system .metric)` | `"26.7 km/h"` |

#### 5.1.9 Record fields (node; check-units "record fields")

| Call | Expected |
|---|---|
| `measureFields("distance", picked "km", .metric)` | `{ dimension: "distance", unit: "m", scale: 3 }` |
| `measureFields("distance", "mi", .metric)` | `{ …, unitOverride: "mi" }` |
| `measureFields("distance", "mi", .imperial)`, `("distance", "kg", .metric)` | no `unitOverride` |
| `measureFields("distance", "yd", .imperial)` | `unitOverride: "yd"` |
| `measureFields("nope", nil, .metric)` | nil |
| `measureFields("mass", nil, .imperial)` | `{ dimension: "mass", unit: "g", scale: 1 }` |
| `measureFields("mass", "lb", .metric)` (JS `system: "furlongs"` reads metric) | `unitOverride: "lb"` |
| `measureFields("temperature", "°F", .imperial)`, `(…, .metric)` | no pin; `unitOverride: "°F"` (`unit: "°C"`, `scale: 2`) |
| `measureFields("volume", "L", .metric)` | `{ dimension: "volume", unit: "ml", scale: 1, unitOverride: "L" }` |
| `measureFields("speed", "mph", .metric)` | `{ dimension: "speed", unit: "m/s", scale: 3, unitOverride: "mph" }` |
| `pickedUnit({ dimension: "distance" }, .imperial)` | mi |
| `pickedUnit({ dimension: "distance", unitOverride: "yd" }, .metric)` | yd |
| `pickedUnit({ dimension: "distance", unitOverride: "kg" }, .imperial)` | mi |
| `pickedUnit({ dimension: "nope" }, .metric)`, `pickedUnit(nil, .metric)` | nil, nil |
| `pickedUnit({ dimension: "mass" }, .metric)` (JS `"bogus"` reads metric) | kg |

#### 5.1.10 `recogniseUnit` (node; check-units "recognising a typed unit")

| Text (hint) | Expected |
|---|---|
| `km`, `Kilometres`, `Kms`, `"  KM  "`, `km` (hint mass), `"\u{FEFF}km"` | distance km |
| `miles` | distance mi |
| `m`, `metre`, `"m\u{00A0}"` | distance m |
| `m` (hint elevation), `m` (hint length), `m` (hint mass) | elevation m, length m, distance m |
| `ft`, `feet`, `ft` (hint distance) | elevation ft |
| `ft` (hint length) | length ft |
| `in`, `inch`, `mm`, `cm` (hint distance) | length in, length in, length mm, length cm |
| `yard`, `yd` (hint elevation) | distance yd |
| `lbs`, `kg`, `kilo`, `g`, `grammes`, `oz`, `ounce` | mass lb, kg, kg, g, g, oz, oz |
| `L`, `l`, `ml` | volume L, L, ml |
| `fl oz`, `"fl  oz"`, `"fl\u{00A0}oz"`, `"fl\toz"`, `FL. OZ`, `floz`, `fluid ounces` | volume fl oz |
| `°C`, `°c`, `"°c "`, `celsius`, `deg c` | temperature °C |
| `degF`, `Fahrenheit`, `°F` (hint temperature) | temperature °F |
| `km/h`, `KM/H`, `KPH`, `kmph` | speed km/h |
| `mph`, `mi/h`, `Mi/H` | speed mph |
| `glasses`, `$`, `pages`, `min`, `hrs`, `steps`, `bpm`, `k`, `c`, `f`, `m/s`, `""`, nil | nil |
| `"\u{0085}km"`, `"km\u{200B}"` | nil (neither is JS whitespace) |

#### 5.1.11 Systems (node; check-units "the device default and the account choice")

`defaultSystem(identifier:)`:

| Tag | Expected |
|---|---|
| `en-US`, `en_US`, `es-US`, `EN-us`, `my-MM`, `my`, `en-LR`, `es-PR`, `en-GU`, `en-VI`, `en-AS`, `en-MP`, `en-UM`, `en`, `und`, `en-US-u-ms-metric` | imperial |
| `en-GB`, `fr-FR`, `fr`, `es`, `zh-Hant`, `pt-BR`, `en-CA`, `en-AU`, `""`, `"  "`, `nonsense!!`, `x`, `en-150`, `es-419`, `en-GB-u-rg-uszzzz`, `en_GB@rg=uszzzz` | metric |

Node 22 rows added at K2.1a (`UnitsTests.defaultSystems` holds all of
them, about 100; what `new Intl.Locale` accepts, canonicalizes and
maximizes, 2.1.4):

| Tag | Expected |
|---|---|
| `en-840`, `en-430`, `en-104`, `en-630`, `en-316`, `en-850`, `en-016`, `en-580`, `en-581`, `en-JT`, `en-MI`, `en-PU`, `en-WK`, `en-BU` (canonicalized regions) | imperial |
| `de-US-1901-1901`, `en-US-u`, `abcdefghi-US`, `-US`, `en--US` (refused, then scanned) | imperial |
| `bur`, `BUR`, `bur-Latn`, `ayx`, `ccq`, `cka`, `cmk`, `esk`, `gbo`, `kdv`, `kpp`, `mof`, `umu`, `xpe`, `ybd` (deprecated codes read as their replacement) | imperial |
| `cal`, `cal-582`, `cal-PC`, `cal-Latn-582`, `en-US-582`; `haw`, `chr`, `en-Latn`, `de-LR`, `de-mm` | imperial |
| `en-USA`, `en_US_POSIX`, `en_us_x`, `en-USB`, `en-US1` (refused, no match) | metric |
| `zz-x-us`, `de-x-us-x-gb`, `en-826`, `en-UK`, `en-GB-1901-1901`, `root`, `en-Latn-GB`, `en-001`, `bur-GB` | metric |
| `en-582`, `en-PC`, `ch-582`, `mh-582`, `pau-582`, `my-582`, `und-582` (582 and PC → FM) | metric |

- `resolveSystem("metric", "en-US")` → metric; `(nil, "en-US")` → imperial;
  `("furlongs", "en-GB")` → metric; `("imperial", "en-GB")` → imperial;
  `(nil, "en-GB")` → metric.
- JS registry rules (Swift: `UnitsViewer.init`): `did: ""` → nil.
- `deviceSystem(locale:)` (Swift only; expected values are the ruling
  C-158 applied to the region Foundation reports, checked with swiftc
  6.4.1 on Linux): `en_US` imperial, `en_GB` metric, `en_GB@rg=uszzzz`
  imperial, `en_US@rg=gbzzzz` metric, `my_MM` imperial, `es_PR` imperial,
  `en` imperial (no region: the maximal `en-Latn-US`), `fr_FR` metric,
  `en_001` metric.

#### 5.1.12 Parity files (`UnitsParityTests`; check-units "parity")

Read from the checkout with C-51's walk-up (skip outside a checkout; record an
`Issue` when the checkout is there but a file is missing):

- `jetstream-consumer/src/collections.js`: the match of `const DIMENSIONS =
  new Set\((\[[^\]]*\])\)`, quotes swapped, parsed as JSON and sorted, equals
  `MeasureDimension.allCases.map(\.rawValue).sorted()`.
- `sql/025_units.sql`: every match of `IN \(('distance'[^)]*)\)` (two at
  HEAD), split on `,\s*` with quotes removed and sorted, equals the same.
- `mcp/src/units.js`: every line `<id>: lin(<expr>),` (ids quoted or not; a
  trailing `// …` comment allowed, as on the `m/s` line) names a `MeasureUnit` or `m/s`, and `<expr>` is the factor's JS text: `1000`,
  `1609.344`, `1`, `0.9144`, `0.3048`, `0.01`, `0.0254`, `0.001`, `1000`,
  `453.59237`, `1`, `28.349523125`, `1`, `1000`, `29.5735295625`, `1`, `1 /
  3.6`, `0.44704`, `1` (in the file's order: km, mi, m, yd, ft, cm, in, mm,
  kg, lb, g, oz, ml, L, fl oz, °C, km/h, mph, m/s); °F is `(f) => ((f - 32) *
  5) / 9`. Its `DIMENSIONS` labels, bases, scales and units equal 2.1.2's.
- The lexicons (`lexicons/app.ethogram.number.json`, `…dataset.json`,
  `…challenge.json`, `…preferences.json`): every `dimension` knownValues equals
  `MeasureDimension.allCases` raw values in order; every `unitOverride`
  knownValues equals `MeasureUnit.allCases` in order, `maxLength` 16;
  `preferences.units` equals `["metric", "imperial"]`.

#### 5.1.13 `baseToStored` (Swift only; expected values from node's `displayToStored(x, m, { unit: base })` and `Math.round(x * 10 ** 3)` for speed)

`baseToStored(42195, distance)` 42195000; `(82.35, mass)` 824; `(823.45,
mass)` 8235; `(250, volume)` 2500; `(36.65, temperature)` 3665; `(0.1755,
length)` 1755; `(1.005, elevation)` 1005; `(2.5, speed)` 2500; `(3.3335,
speed)` 3334; `(2.7777777777777777, speed)` 2778; `(-0.0005, speed)` 0.

### 5.2 Figures (`FiguresTests`; check-units "figures", "a quick pick", and a throwaway script)

`V(imperial, ME)` unless a row says otherwise.

| Call | Expected |
|---|---|
| `isMeasured(WATER)`, `isMeasured(SLEEP)` | false, false |
| `figureUnit`, `recordScale`, `figureDecimals`, `figureStep` of `SLEEP` | `"hrs"`, 1, 1, 0.1 |
| the same four of `ODD` (scale 9) | `"x"`, 6, 3, 0.000001 |
| `recordScale` of scale `"2"`, `-1.5`, `2.9` | 2, 0, 2 |
| `figureStep` of `{ scale: 2 }`, `{ scale: 3 }` | 0.01, 0.001 |
| `recordToDisplay(SLEEP, 7.5)`, `displayToRecord(SLEEP, 7.5)` | 7.5, 7.5 |
| `displayToStoredNumber(SLEEP, 7.5)`, `storedToDisplayNumber(SLEEP, 75)` | 75, 7.5 |
| `measuredFigure(SLEEP, 7.5)` | nil |
| `figureUnit`, `figureDecimals`, `figureStep` of `RUN` | `"mi"`, 2, 0.1 |
| `displayToStoredNumber(RUN, 3.1)` | 4988966 |
| `storedToDisplayNumber(RUN, 4988966)` | 3.099999751451523 |
| `measuredFigureStored(RUN, 4988966)` | `"3.10 mi"` |
| `measuredFigure(RUN, 5000, system .metric)`, with `trim` | `"5.00 km"`, `"5 km"` |
| `measuredFigure(RUN, .null)` | `""` |
| `displayNumberText(RUN, 3.1)`, `(SLEEP, 7.5)` | `"3.10"`, `"7.5"` |
| `displayNumberText(SLEEP, -0.01)`, `(SLEEP, 1234.56)` | `"-0.0"`, `"1,234.6"` |
| `displayNumberText(SLEEP, 7.5, trim)`, `(SLEEP, 7, trim)`, `(WATER, 1234)` | `"7.5"`, `"7"`, `"1,234"` |
| `displayNumberText(RUN, -0.001)`, `(RUN, .null)`, `(RUN, "")` | `"0.00"`, `""`, `"0.00"` |
| `recordToDisplay(RUN, 5230)`, `displayToRecord(RUN, 3.25)` | 3.2497713354012565, 5230.368 |
| `recordToDisplay(RUN, .null)`, `(RUN, "x")`, `(RUN, "")` | nil, nil, 0 |
| `displayToStoredNumber(RUN, 3.1, unit km)` | 3100000 |
| `recordToDisplay(RUN, 5000, unit km)` (the unit is ignored) | 3.1068559611866697 |

With `V(metric, ME)` and `LIFT` (THEM's):

| Call | Expected |
|---|---|
| `figureUnit` of fields `weight`, `reps`, `secs` | `"kg"`, `"reps"`, `"min"` |
| `recordScale`, `figureDecimals`, `figureStep` of `secs` | 2, 2, 0.01 |
| `figureUnit`, `recordScale` of `.rollup("vol")`; of `.rollup("n")` | `"kg"`, 1; `"r"`, 1 |
| `figureUnit`, `recordScale` of field `nope` | `""`, 0 |
| `figureUnit(LIFT)` (tracker level) | `""` |
| `displayToStoredNumber(LIFT, 100, weight)` | 1000000 |
| `storedToDisplayNumber(LIFT, 1000000, weight)` | 100 |
| `displayToStoredNumber(LIFT, 1.239, secs)` | 124 |
| `measuredFigureStored(LIFT, 1000000, weight, owner true)` | `"220.5 lb"` |

`pickName(RUN, label:)` (no viewer):

| Label | Expected |
|---|---|
| `"5 km"`, `"5k"`, `"+2.5"`, `" 10 mi "`, `"−3"`, `"5 km/h"`, `"1,000 m"`, `"5 "`, `"5."`, `"- 5 km"`, `"5 km "`, `"5\u{00A0}km"`, `.int(5)` | nil |
| `"5km2"`, `"10 km loop"`, `"Short loop"`, `".5 km"`, `"２ km"` | the label |
| `""`, nil | nil |

`pickName(SLEEP, "8 hrs")` → `"8 hrs"` (free text keeps any label).

### 5.3 Figure helpers (`FigureHelpersTests`; check-trackers "figureHelpers" groups and a throwaway script)

With `V(metric, ME)`:

| Call | Expected |
|---|---|
| `measuredOf(RUN, 14100, 20000)` | `"14.10 of 20 km"` |
| `measuredOf(RUN, .null, 20000)`, `(RUN, 0, 0)` | `" of 20 km"`, `"0.00 of 0 km"` |
| `measuredOf(GLASSES, 5, 8)` | nil |
| `measuredChange(RUN, from 14100, to 20000)` | `{ zero false, "+", "5.90 km", 5.9 }` |
| `measuredChange(RUN, 20000, 14100)` | `{ zero false, "−", "5.90 km", -5.9 }` |
| `measuredChange(MASS(), 82400, 82420)` | `{ zero true, "+", "0.0 kg", 0.01999999999999602 }` |
| `measuredChange(MASS(), 82400, 82450)` | `{ zero true, "+", "0.0 kg", 0.04999999999999716 }` |
| `measuredChange(MASS(), 82400, 82400)` | `{ zero true, "+", "0.0 kg", 0 }` |
| `measuredChange(RUN, .null, 5000)` | `{ zero false, "+", "5.00 km", 5 }` |
| `measuredChange(TEMP, 20, 21)` | `{ zero false, "+", "1.0 °C", 1 }` |
| `measuredChange(RUN, 1000, 1000.004)` | `{ zero true, "+", "0.00 km", 0.000004000000000115023 }` |
| `measuredChange(GLASSES, 1, 2)` | nil |

With `V(imperial, ME)`: `measuredOf(RUN, 14100, 20000)` → `"8.76 of 12.43
mi"`; `measuredChange(TEMP, 20, 21)` → `{ zero false, "+", "1.8 °F",
1.7999999999999972 }`; `(TEMP, 21, 20)` → `{ zero false, "−", "1.8 °F",
-1.7999999999999972 }`.

Pins (`PINNED = RUN(ME, { unitOverride: "mi" })`): `V(metric, ME)` →
`"8.76 of 12.43 mi"`; `V(metric, THEM)` → `"14.10 of 20 km"`; `V(imperial,
THEM)` → `"8.76 of 12.43 mi"`; `RUN(ME, { unitOverride: "km" })` with
`V(imperial, ME)` → `"14.10 of 20 km"`. Opts win: `measuredOf(RUN, 14100,
20000, system .metric, owner false)` with any viewer → `"14.10 of 20 km"`.

`itemTracker` (no viewer; JSON of the holder's `uri` and `value`):

| Item | Expected |
|---|---|
| `tracker: RUN` (with any other fields) | `RUN` itself |
| `trackerUri: RUN.uri, uri: "at://x/entry/1", inputMethod "value", unit "m", scale 3, dimension "distance", unitOverride "mi"` | `{ uri: RUN.uri, value: { inputMethod: "value", unit: "m", scale: 3, dimension: "distance", unitOverride: "mi" } }` |
| `trackerUri: "at://x/n/1", unit "glasses"` | `{ uri: "at://x/n/1", value: { unit: "glasses", scale: 0 } }` |
| `uri: "at://did:plc:a/app.ethogram.entry/1"` only | `{ uri: that, value: { unit: "", scale: 0 } }` |
| `trackerUri: "at://did:plc:a/app.ethogram.dataset/w", entryMode "workout", sport "swim", fieldSchema [{ key "distance", type "number", dimension "distance", unit "m", scale 3 }]` | `value: { unit: "", scale: 0, fields: [that], entryMode: "workout", sport: "swim" }` |
| the same with no sport and no schema | `value: { unit: "", scale: 0, entryMode: "workout" }` |
| `entryMode "generic", sport "swim"` | `value: { unit: "", scale: 0 }` |
| nil | `{ uri: nil, value: { unit: "", scale: 0 } }` |
| `trackerUri "t", scale nil, unit nil, inputMethod ""` | `{ uri: "t", value: { unit: "", scale: 0 } }` |

JS-only row (Swift's `tracker` is a `RepoRecord`, which always has a value):
`{ tracker: { uri: "at://a/b/c" }, trackerUri: "at://a/b/c", unit: "x" }` →
`{ uri: "at://a/b/c", value: { unit: "x", scale: 0 } }`.

Goals (no viewer unless shown):

| Call | Expected |
|---|---|
| `goalFigureOpts(RUN)` | `FigureOpts()` (empty) |
| `goalFigureOpts(RUN({ goal: { type: "streak", cadence: { frequency: "daily" } } }))`, `goalFigureOpts(GLASSES)` | nil, nil |
| `goalFigureOpts(LIFTS, goal: { type: "reach", basis: "count", targetValue: 3 })` | nil |
| `goalFigureOpts(LIFTS, { type: "reach", basis: "field", key: "weight" })` | `field: .column("weight")` |
| `goalFigureOpts(LIFTS, { type: "reach", basis: "field", key: "reps" })` | nil |
| `goalFigureOpts(LIFTS, { type: "limit", basis: "rollup", key: "volume" })` | `field: .rollup("volume")` |
| `goalFigureOpts(LIFTS, { type: "range" })`, `goalFigureOpts(RUN, { type: "range", min: 1, max: 2 })` | nil, empty |
| `goalFigureOpts` of `RUN` with no goal | nil |
| `statusFigureOpts(RUN, status { type "reach", unit "m" })` | empty |
| `statusFigureOpts(RUN, { type "streak" })`, `(RUN, { type "limit", unit "days" })`, `(RUN, { type "reach", unit "%" })`, `(RUN, nil)` | nil each |
| `statusFigureOpts(RUN, { type "limit", unit "m" })`, `(RUN, { type "range", unit "m" })` | empty, empty |
| `statusFigureOpts(LIFTS, { type "reach", unit "kg" }, goal: VOL)`, `(LIFTS, { type "reach", unit "kg" }, goal: { type "reach", basis "field", key "weight" })` | `field: .rollup("volume")`, `field: .column("weight")` |
| `statusFigureOpts(LIFTS, nil, goal: VOL)`, `(LIFTS, { type "streak" }, goal: VOL)`, `(GLASSES, { type "reach", unit "glasses" })`, `(nil, { type "reach", unit "m" })` | nil each |
| `goalStoredScale(RUN, RUN_GOAL)` | 3 |
| `goalStoredScale(LIFTS, { basis "field", key "weight" })`, `({ basis "rollup", key "volume" })`, `({ basis "count" })` | 1, 0, 0 |
| `goalStoredScale(LIFTS, { basis "field", key "nope" })`, `({ basis "field" })`, `goalStoredScale(SLEEP, nil)` | 0, 0, 1 |

`FigureHelpersTests.statusOptsOverGoalStatus` runs every
`statusFigureOpts` row above through the public pair (3.4), over a
`GoalStatus` with that `type` and `unit`; `statusOpts` runs the
internal pair over a `(type, unit)` tuple on a subset of them; each
writes `nil` with its type. Through 04's engine
(`GoalEngine(cal:viewer:)` in London with `V(metric, ME)`, `now`
Sunday 18 October 2026 20:20, no entries; the JS's `deriveGoalStatus`):
`RUN(ME, { goal: { type: "limit", targetValue: 0, cadence: { frequency:
"daily" } } })`'s status has `unit` `"days"` and gives nil; `RUN(ME,
{ goal: { type: "reach", aggregation: "sum", targetValue: 20000 } })`'s
has `unit` `"m"` and gives empty.

With `V(metric, ME)`: `goalFigure(RUN, RUN_GOAL, raw 20000000, trim)` →
`"20 km"`; untrimmed `"20.00 km"`; `goalFigure(GLASSES, its goal, 8)` → nil;
`goalFigure(LIFTS, VOL, 10000000, trim)` → `"10,000 kg"`; `goalFigure(LIFTS, {
type "reach", basis "field", key "weight", targetValue 1000000 }, 1000000)` →
`"100.0 kg"`; `goalFigure(RUN, RUN_GOAL, "x")` → `"0.00 km"`.
`goalTyped(RUN, RUN_GOAL, 20)` → 20000000; `(LIFTS, VOL, 10000)` → 10000000;
`(RUN, RUN_GOAL, "")` → nil; `(RUN, RUN_GOAL, " ")` → 0; `(RUN, RUN_GOAL,
"5.5")` → 5500000; `goalTyped(GLASSES, …, 8)` → nil.

With `V(imperial, ME)`: `goalFigure(RUN, RUN_GOAL, 20000000, trim)` →
`"12.43 mi"`; `goalFigure(LIFTS, VOL, 10000000, trim)` → `"22,046.2 lb"`;
`goalTyped(RUN, RUN_GOAL, 12.4274238447)` → 20000000; `(…, 12.43)` →
20004146.

Typed figures, `V(metric, ME)`:

| Call | Expected |
|---|---|
| `inputText(RUN, 1650.123)`, `(RUN, 3.1)`, `(RUN, 1.005)`, `(RUN, -0.001)` | `"1650.12"`, `"3.1"`, `"1"`, `"0"` |
| `inputText(RUN, 1e21)`, `(RUN, "")`, `(RUN, .null)` | `"1e+21"`, `""`, `""` |
| `inputText(SLEEP, 7.25)`, `(GLASSES, 2.5)` | `"7.3"`, `"3"` |
| `typedToStored(RUN, 5.23, seeds [{ stored 5230400 }])` | 5230400 |
| `typedToStored(RUN, 5.24, seeds [{ stored 5230400 }])`, `typedToStored(RUN, 5.24)` | 5240000, 5240000 |
| `typedToStored(RUN, "")` | nil |
| `typedToStored(RUN, 2, seeds [{ stored "x" }, { stored 1999000, display 2 }])` | 1999000 |
| `typedToStored(RUN, 5.23, seeds [{ stored 5229999.5 }])` (not an integer: skipped) | 5230000 |
| `typedToStored(RUN, 5.23, seeds [nil, { stored 5230400 }, { stored 5230001 }])` | 5230400 |
| `storedDelta(RUN, 0.5)`, `(RUN, -0.5)`, `(RUN, "")` | 500000, -500000, nil |
| `storedDelta(GLASSES, 2)`, `typedToStored(GLASSES, 3, seeds [{ stored 3 }])` | 2, 3 |
| `storedDelta(SLEEP, 0.25)`, `typedToStored(SLEEP, 7.25)` | 3, 73 |

With `V(imperial, ME)`: `typedToStored(RUN, 3.25, seeds [{ stored 5230000 }])`
→ 5230000; `typedToStored(RUN, 3.25)` → 5230368; `storedDelta(TEMP, 1.8)` →
100; `storedDelta(TEMP, 1)` → 56; `typedToStored(TEMP, 68)` → 2000;
`storedDelta(RUN, 0.1)` → 160934.

### 5.4 Measured records (`MeasureRecordTests`; check-you "cleanMeasure" and a throwaway script)

`RUNV = { name: "Run", inputMethod: "value", dimension: "distance", unit: "m",
scale: 3 }`; "same" means equal to the input.

| `cleanMeasure(substrate, value)` | Expected |
|---|---|
| `number`, `{ name "Water", inputMethod "counter", unit "glasses", scale 0 }` | same |
| `number`, `RUNV`; `RUNV + { unitOverride "yd" }` | same; same |
| `number`, `RUNV + { unit "km", scale 2 }` | `RUNV` |
| `number`, `RUNV + { unitOverride "kg" }` | `RUNV` |
| `number`, `RUNV + { inputMethod "counter", unitOverride "mi" }` | `{ name "Run", inputMethod "counter", unit "m", scale 3 }` |
| `number`, `RUNV + { unitOverride "mi", connection { collection "app.bsky.feed.post", metric "count" } }` | `{ name "Run", inputMethod "value", unit "m", scale 3, connection {…} }` |
| `number`, `{ inputMethod "value", dimension "parsecs", unitOverride "pc", unit "pc", scale 0 }` | `{ inputMethod "value", unit "pc", scale 0 }` |
| `number`, `{ dimension "distance", unit "m", scale 3 }` | same |
| `number`, `RUNV + { scale "3" }` | `RUNV` (scale the number 3) |
| `number`, `RUNV + { unitOverride .null }` | `RUNV` |
| `number`, `{ name "x", inputMethod "value", dimension .null, unit "x", scale 0 }` | `{ name "x", inputMethod "value", unit "x", scale 0 }` |
| `number`, `{ name "x", inputMethod "value", unitOverride "km", unit "x", scale 0 }` | `{ name "x", inputMethod "value", unit "x", scale 0 }` |
| `number`, `RUNV + { inputMethod "", connection "" }` | `{ name "Run", inputMethod "", unit "m", scale 3, connection "" }` |
| `number`, `RUNV + { connection {} }` | `{ name "Run", inputMethod "value", unit "m", scale 3, connection {} }` |
| `number`, `RUNV + { connection .null }` | same |
| `number`, `.null`; `number`, `[1]`; `""` (or nil), `RUNV` | `.null`; same; same |
| `weird`, `RUNV` | `{ name "Run", inputMethod "value", unit "m", scale 3 }` |
| `dataset`, `LIFT_IN` (below) | `LIFT_OUT` |
| `dataset`, `{ name "L", inputMethod "form", dimension "mass", unitOverride "lb", fields [{ key "reps", type "number", unit "reps", scale 0 }] }` | the same without `dimension` and `unitOverride` |
| `dataset`, `{ name "L", fields "x" }` | same |
| `dataset`, `{ name "L", fields [.null, { key "w", type "number", dimension "mass", unit "kg", scale 1 }] }` | `fields [.null, { key "w", type "number", dimension "mass", unit "g", scale 1 }]` |
| `dataset`, `{ rollups [{ key "v", expr "a", dimension "mass", unit "g", scale 0 }] }` | same |
| `dataset`, `{ fields [{ key "e", type "", dimension "mass", unit "g", scale 1 }] }` | `{ fields [{ key "e", type "", unit "g", scale 1 }] }` (`measureOf` measures this column; `cleanMeasure` does not, fact 6) |
| `game`, `{ name "Darts", roundFields [{ key "points", type "number", dimension "mass", unitOverride "lb" }, { key "darts", type "number" }] }` | `roundFields [{ key "points", type "number" }, { key "darts", type "number" }]` |
| `game`, `{ name "Darts", dimension "mass" }` | `{ name "Darts" }` |
| `time`, `list`, `project` with `{ name "X", unit "min", dimension "distance", unitOverride "mi" }` | `{ name "X", unit "min" }` each |
| `time`, `{ name "X", fields [{ key "w", dimension "mass" }] }` | same (a time tracker's fields are not walked) |

`LIFT_IN = { name "Lift", inputMethod "form", fields [ { key "exercise", type
"text" }, { key "weight", type "number", dimension "mass", unit "kg", scale 2,
unitOverride "lb" }, { key "reps", type "number", unit "reps", scale 0 }, {
key "time", type "duration", dimension "distance", unitOverride "km" }, { key
"load", dimension "mass", unit "g", scale 1 } ], rollups [ { key "volume",
expr "reps * weight", dimension "mass", unitOverride "lb" }, { key "odd", expr
"reps", dimension "parsecs" }, { key "sets", expr "reps" } ] }`.

`LIFT_OUT`: `exercise` and `reps` unchanged; `weight` → `{ key "weight", type
"number", dimension "mass", unit "g", scale 1, unitOverride "lb" }`; `time` →
`{ key "time", type "duration" }`; `load` unchanged; rollups → `[{ key
"volume", expr "reps * weight", dimension "mass" }, { key "odd", expr "reps"
}, { key "sets", expr "reps" }]`.

### 5.5 Metrics (`TrackerMetricsTests`)

Produced by `check-metrics.mjs` (23 groups, 1061 checks, all asserted) and
throwaway scripts in the scratch directory importing
`src/utils/trackerMetrics.js` with the bench's fixtures, copied from
`check-metrics.mjs` lines 50 to 190 (every printed value). `TM` is
`TrackerMetrics(cal:locale:words:)` for `Europe/London` and `en_US`; `D(t,
entries, m, opts)` is `TM.deriveMetric(t, entries, m, now: NOW, …)` with
`system: .metric` unless a row says otherwise, and `viewer:` `V(metric,
nil)` (the bench sets no registry, so no one is the owner unless `owner:
true` is passed). `NOW = 2026-10-18T20:20:00Z` (Sunday 18 October, 21:20
BST); `LATER = 2026-10-20T09:00:00Z` (Tuesday of a new week, nothing in
it). `MET(extra)` = `{ key "m", label "A metric", basis "value",
aggregation "sum", period "week", ...extra }`.

Fixtures (`at://ME/…`, `ME = "did:plc:me"`):

- `FREE_RUN(extra)`: `…number/3krun`, `{ name "Run", inputMethod "value",
  unit "km", scale 1, ...extra }`; entries one per day, value = km × 10,
  `createdAt` 07:00Z, on `2025-12-31` 21.1, `2026-09-30` 8, `2026-10-05`
  10, `2026-10-11` 6 (last week's Sunday), `2026-10-12` 5, `2026-10-14`
  4.5, `2026-10-18` 7.2 (`RUN_DAYS`).
- `METRE_RUN(extra)`: `…number/3krunm`, `{ name "Run", inputMethod
  "value", dimension "distance", unit "m", scale 3, ...extra }`; the same
  days, value = km × 10^6.
- `FOCUS`: `…time/3kwork`, `{ name "Focus", inputMethod "clock",
  categories ["Deep work", "Admin"] }`; sessions (`startedAt`
  `<date>T<hh>:00:00Z`): `2026-10-10` 09 7200 Deep work, `2026-10-12` 09
  3600 Deep work, `2026-10-12` 14 1800 Admin, `2026-10-14` 10 5400 Deep
  work, `2026-10-18` 08 2700 Deep work, and `2026-10-15` Admin with no
  value (skipped).
- `STRENGTH`: `…dataset/3kgym`, `{ name "Strength", inputMethod "form",
  fields [ exercise text, sets number 0, reps number 0, weight number
  dimension mass unit g scale 1 ], rollups [{ key "volume", label
  "Volume", expr "sets * reps * weight", dimension "mass", unit "g" }] }`;
  rows (date, hour, exercise, sets, reps, kg): `2026-10-05` 18 Squat 3 5
  95; `2026-10-12` 18 Squat 3 5 100; `2026-10-12` 19 Bench 3 5 60;
  `2026-10-15` 18 Squat 3 5 105; `2026-10-15` 19 Pull-up 3 8 and no
  weight. `STRENGTH_KG`: the same with `weight` `unit "kg", scale 1` (no
  dimension), the total `unit "kg", scale 0`, and weights stored in kg ×
  10.
- `RIDE(time)`: `…dataset/3kride`, `{ name "Ride", inputMethod "form",
  fields [ { distance, label "Distance", number, dimension distance, unit
  m, scale 3 }, { time, label "Moving time", duration, unit "min", scale
  0, ...time }, { hr, label "Heart rate", number, unit "bpm", scale 0 } ]
  }`. `TRIPS`: `2026-10-12` 30 km 70 min, `2026-10-14` 20 km 50 min,
  `2026-10-15` 10 km no time, `2026-10-16` no distance 30 min.
  `PACE` = `{ key "pace", basis "ratio", field "time", over "distance",
  aggregation "sum", period "all" }`, `SPEED` its reverse (`key "speed"`).
- `WORKOUT(sport, name)`: `…dataset/3k<sport>`, `{ name, inputMethod
  "form", entryMode "workout", sport, fields [ distance as `RIDE`'s, {
  moving, label "Moving time", duration, unit "s", scale 0 }, { hr, label
  "Average heart rate", number, unit "bpm", scale 0 } ] }`; `LAP(date, m,
  s)` a row with distance m × 1000 and moving s; `WPACE` = `{ key "pace",
  basis "ratio", field "moving", over "distance", aggregation "sum", period
  "week" }`.
- `OVERNIGHT`: `…number/3ktemp`, `{ name "Overnight", inputMethod
  "value", dimension "temperature", unit "°C", scale 2 }`; readings
  `2026-10-12` 2.0, `2026-10-13` -1.5, `2026-10-18` 5.8 (value × 100).

#### 5.5.1 The vocabulary, offers, windows, problems, kinds

- Constants as in 1.5 (`maxMetrics` 8 … `ratioScale` 6; check-metrics
  asserts them against the lexicon's knownValues and the `#metric` copies'
  byte identity).
- `metricsOfferedFor`: number with `value`, `counter`, `timer`, nil →
  true; `toggle`, `rating` → false; `time` (any) and `dataset` → true;
  `list`, `game`, `project`, nil substrate → false. `offersMetrics(nil)` →
  false; `{ kind "number", value { inputMethod "counter" } }` → true.
- `metricsOf`: ten objects → the first 8; `[1, null, {a}, "x", {b}]` →
  `[{a}, {b}]`; a non-array → `[]`; a yes or no with metrics → `[]`.

`metricWindow(period, now)`:

| `now` | day | week | month | year |
|---|---|---|---|---|
| `NOW` | 2026-10-18 … 18 | 2026-10-12 … 18 | 2026-10-01 … 31 | 2026-01-01 … 12-31 |
| `LATER` | 2026-10-20 … 20 | 2026-10-19 … 25 | 2026-10-01 … 31 | 2026-01-01 … 12-31 |
| `2026-10-11T23:30:00Z` (Monday 00:30 BST) | | 2026-10-12 … 18 | | |
| `2026-10-25T23:30:00Z` (the clock change, Sunday 23:30 GMT) | | 2026-10-19 … 25 | | |
| `2028-02-10T12:00:00Z` | | | 2028-02-01 … 29 | |

`all` and `"bogus"` → nil.

`metricProblem` (`FREE_RUN` unless named; `MET` with the change):

| Case | Expected |
|---|---|
| `MET()` | nil |
| a non-object, nil | `{ basis, "" }` |
| `{ substrate number, value { inputMethod toggle } }` | `{ input, "toggle" }` |
| `{ substrate list, value { inputMethod note } }` | `{ input, "note" }` |
| basis `field` on a number tracker | `{ basis, "field" }` |
| period `fortnight` | `{ period, "fortnight" }` |
| aggregation `median` | `{ aggregation, "median" }` |
| basis `count` with aggregation `median`; aggregation `count` on value | nil; nil |
| choice `x` on a number tracker; choice `""` | `{ choice, "x" }`; nil |
| `FOCUS`, choice `Admin`; choice `Email` | nil; `{ choice, "Email" }` |
| `RIDE`, field `cadence`; field `exercise` on `STRENGTH` (text) | `{ field, "cadence" }`; `{ field, "exercise" }` |
| `RIDE`, field `time` (duration); `STRENGTH`, rollup `volume` | nil; nil |
| `STRENGTH`, rollup `nope` | `{ rollup, "nope" }` |
| `RIDE`, ratio field `nope` over `distance`; field `time` over `nope` | `{ field, "nope" }`; `{ over, "nope" }` |
| `RIDE`, `PACE` with aggregation `median` | nil |
| `OVERNIGHT`, `MET()` | `{ aggregation, "sum" }` |
| the same with `mean`; basis `count` | nil; nil |
| a number amount `{ unit "C", scale 1 }` (no `dimension`), `MET()` | nil (only a measured temperature refuses a Total) |

`metricKind` and `metricTargetScale`, as `[kind, scale]`: `FREE_RUN` value
`[number, 1]`; `METRE_RUN` value `[measure, 3]`; `FREE_RUN` count `[count,
0]`, aggregation count `[count, 0]`; `FOCUS` value `[duration, 0]`; `RIDE`
field time `[duration, 0]`, with `unit "hours"` `[duration, 0]`, with
`unit "laps"` `[number, 0]`; field distance `[measure, 3]`; field hr
`[number, 0]`; `STRENGTH` rollup volume `[measure, 0]`; `STRENGTH_KG`
rollup volume `[number, 0]`; `STRENGTH` field weight `[measure, 1]`;
`RIDE` `PACE` `[pace, 6]`, `SPEED` `[speed, 6]`, ratio hr over time
`[ratio, 6]`; `RIDE(unit "laps")` `PACE` `[ratio, 6]`; an unknown basis
`[nil, 1]`; a number amount with no scale `[number, 0]`.

`durationUnitSeconds`: `s`, `sec`, `secs`, `second`, `seconds` → 1;
`min`, `mins`, `min.`, `minute`, `minutes`, `m`, `" Min "` → 60; `h`,
`hr`, `hrs`, `hour`, `hours`, `H` → 3600; `laps`, `""`, nil → nil.
`columnSeconds`: a number column → nil; on `WORKOUT("run", "Running")`
the column `{ key moving, type duration }` with unit `s` → 1, no unit →
1, `min` → 60; the same no-unit column on `RIDE` → nil.

#### 5.5.2 Deriving (`D`)

The keys, in order: `key, label, basis, aggregation, period, periodWords,
direction, kind, broken, problem, value, count, text, figure, unit,
unitText, target, targetText, targetWords, status, series`.

| Tracker, metric | `text` | `figure` | `unit` | `value` | `count` | status `unit` |
|---|---|---|---|---|---|---|
| `FREE_RUN`, `MET()` | `16.7 km` | `16.7` | `km` | 16.7 | 3 | `km` |
| `MET(aggregation mean)` | `5.6 km` | `5.6` | `km` | 5.566666666666666 | 3 | |
| `MET(max, all)` | `21.1 km` | | | 21.1 | 7 | |
| `MET(min, month)` | `4.5 km` | | | 4.5 | 5 | |
| `MET(latest, year)` | `7.2 km` | | | 7.2 | 6 | |
| `MET(mean, all)` | `8.8 km` | | | 8.82857142857143 | 7 | |
| `MET(basis count)` | `3` | `3` | `` | 3 | 3 | `` |
| `MET(period day)` | `7.2 km` | | | 7.2 | 1 | |
| `METRE_RUN`, `MET()` | `16.70 km` | `16.70` | `km` | 16700 | 3 | `m` |
| the same, `system: .imperial` | `10.38 mi` | `10.38` | `mi` | 16700 | 3 | `m` |
| `MET(mean)` | `5.57 km` | `5.57` | | 5566.666666666667 | 3 | |
| `METRE_RUN(unitOverride mi)`, `owner: true` | `10.38 mi` | | `mi` | | | |
| the same, no owner | `16.70 km` | | `km` | | | |
| `FOCUS`, `MET()` | `3h 45m` | `3h 45m` | `` | 13500 | 4 | `s` |
| `MET(choice Admin)` | `30m` | | | 1800 | 1 | |
| `MET(mean)` | `56m` | | | 3375 | 4 | |
| `MET(basis count)` | `4` | | | 4 | 4 | `` |
| `MET()`, `live: { 1200.7, "Deep work" }` | `4h 05m` | | | 14700 | 4 | |
| `STRENGTH`, rollup volume, week | `3,975.0 kg` | `3,975.0` | `kg` | 3975000 | 3 | `g` |
| the same, imperial | `8,763.4 lb` | `8,763.4` | `lb` | 3975000 | 3 | `g` |
| field weight, max, all | `105.0 kg` | | | 105000 | 4 | `g` |
| `STRENGTH_KG`, rollup volume | `3,975 kg` | `3,975` | `kg` | 3975 | 3 | `kg` |
| field reps, sum; mean | `23`; `5.75` | | `` | 23; 5.75 | 4 | `` |
| `STRENGTH`, basis count | `4` | | | 4 | 4 | |
| `RIDE`, field time | `2h 30m` | | `` | 9000 | 3 | `s` |
| `RIDE`, ratio hr over time, all, one row 140 bpm and 70 min | `0.033` | | `` | 0.03333333333333333 | 1 | `` |
| `RIDE`, ratio hr over distance, all, one row 1 bpm and 30 km | `0` | | | 0.000033333333333333335 | 1 | |
| `FREE_RUN(scale 0, unit "pages")`, mean, rows 3 and 4 | `3.5 pages` | `3.5` | `pages` | 3.5 | 2 | |
| `FREE_RUN(scale 0, unit "page")`, one row 1 | `1 page` | | `page` | 1 | 1 | |

- `live` with the metric's choice `Admin` and the clock's `Deep work` →
  1800 (not added); with `mean` → 3375 (not added); `live { seconds -5 }`
  and `live { seconds "x" }` → 13500. The last bar of the live week:
  `{ 2026-10-12, "Oct 12", "Week of Oct 12", 14700, "4h 05m", empty false
  }`.
- Latest between two rows on `2026-10-12` (value 50 at 20:00Z, 30 at
  07:00Z) → `"5.0 km"` (the later `createdAt`).
- Entries with no date, a `""` date, or a value `"x"` → `count` 0.
- `RIDE`, field `hr`, all, one row whose `fields` are `[{ hr, "x" }, { hr,
  140 }]` → `count` 0 (only the first `hr` is read); one row `[{ hr, "140"
  }]` → `value` 140.
- `FOCUS`, basis count, all → `count` 5 (the valueless entry skipped).
- `LATER`, `FREE_RUN`, `MET()`: `text ""`, `value` nil, `count` 0, status
  `{ none, met nil, current nil, unit "km" }`. Entries nil: the same with
  status `indeterminate: true` and `unit ""`, `series []`.
- `MET(goal { reach, 250, increase })`: `target` 25, `targetText "25 km"`,
  status `{ reach, met false, progress 0.6679999999999999, current 16.7,
  target 25, unit "km", direction "increase", label "16.7 / 25 km" }`.
  `goal { reach, 100, decrease }`: `target` 10, `"10 km"`, `{ met false,
  progress 1, label "16.7 / 10 km" }`.
- `deriveMetrics(METRE_RUN(metrics [MET(key a), MET(key b, basis count)]))`
  → `[["a", "16.70 km"], ["b", "3"]]`; `deriveMetrics(FREE_RUN)` → `[]`.

Plain ratios (a form with columns `a` number scale 6 and `b` number scale
0, ratio `a` over `b`, all; one row; produced by a throwaway script):

| a / b | `value` | `text` |
|---|---|---|
| 0.4996 / 1000 | 0.0004996 | `0.001` |
| 0.03125 / 1; -0.03125 / 1 | 0.03125; -0.03125 | `0.031`; `-0.031` |
| 0.001234 / 1 | 0.001234 | `0.001` |
| 0.12345 / 1 | 0.12345 | `0.123` |
| 0.5 / 1; -0.5 / 1 | 0.5; -0.5 | `0.5`; `-0.5` |
| 1.005 / 1; 2.345 / 1 | 1.005; 2.345 | `1`; `2.35` |
| 1234.5678 / 1; 123456.789 / 1 | | `1,234.57`; `123,456.79` |
| 0 / 1; 1 / 0 | 0; nil | `0`; `` |

The ratio's `suggestedLabel` is `"A per B"`; its target spec `{ ratio, "",
0.01, 3, scale 6, increase }`; `metricTargetText(33000)` and
`metricTargetInputText(33000)` → `"0.033"`.

#### 5.5.3 Series

As `[key | label | long | value | text | empty]`, oldest first:

- `FREE_RUN`, `MET()`: `2026-08-24 | Aug 24 | Week of Aug 24 | 0 | 0.0 km
  | E`, the same for Aug 31, Sep 7, Sep 14, Sep 21; then `2026-09-28 | Sep
  28 | Week of Sep 28 | 8 | 8.0 km`, `2026-10-05 | Oct 5 | Week of Oct 5 |
  16 | 16.0 km`, `2026-10-12 | Oct 12 | Week of Oct 12 | 16.7 | 16.7 km`.
- `MET(mean)`: the five empty weeks have value nil and text `""` (E);
  `Sep 28` 8 `"8 km"`, `Oct 5` 8 `"8 km"`, `Oct 12` 5.566666666666666
  `"5.6 km"`.
- `MET(period day)`: `2026-10-12 | Oct 12 | Monday, Oct 12 | 5 | 5.0 km`,
  `10-13 | Oct 13 | Tuesday, Oct 13 | 0 | 0.0 km | E`, `10-14 | Wednesday,
  Oct 14 | 4.5`, `10-15`, `10-16`, `10-17` empty (`Thursday`, `Friday`,
  `Saturday`), `10-18 | Oct 18 | Sunday, Oct 18 | 7.2 | 7.2 km`.
- `MET(max, week)`, the last three: `[8, "8.0 km", false]`, `[10, "10.0
  km", false]`, `[7.2, "7.2 km", false]`.
- `MET(max, all)` (12 months, `2025-11-01` to `2026-10-01`): `Nov 25 |
  November 2025 | nil | "" | E`, `Dec 25 | December 2025 | 21.1 | 21.1
  km`, January to August 2026 empty (nil), `Sep 26 | September 2026 | 8 |
  8.0 km`, `Oct 26 | October 2026 | 10 | 10.0 km`.
- `METRE_RUN`, `MET(period month)`: `2026-05-01 | May 26 | May 2026 | 0 |
  0.00 km | E`, June, July, August the same (`Jun 26 | June 2026`…),
  `2026-09-01 | Sep 26 | September 2026 | 8000 | 8.00 km`, `2026-10-01 |
  Oct 26 | October 2026 | 32700 | 32.70 km`.
- `MET(period year)`: `2022-01-01 | 2022 | 2022 | 0 | 0.00 km | E`, 2023
  and 2024 the same, `2025-01-01 | 2025 | 2025 | 21100 | 21.10 km`,
  `2026-01-01 | 2026 | 2026 | 40700 | 40.70 km`.
- `MET(period all)`: `2025-11-01 | Nov 25 | November 2025 | 0 | 0.00 km |
  E`, `2025-12-01 | Dec 25 | December 2025 | 21100 | 21.10 km`, January to
  August 2026 `0 | 0.00 km | E`, `September 2026 | 8000 | 8.00 km`,
  `October 2026 | 32700 | 32.70 km`.
- `FOCUS`, `MET()`, `live { 1200.7, "Deep work" }`: six empty weeks `0 |
  0m | E` (Aug 24 to Sep 28), `2026-10-05 | 7200 | 2h`, `2026-10-12 |
  14700 | 4h 05m`.
- `FOCUS`, `MET(period day)`, texts: `10-12 "1h 30m"`, `10-13 "0m"`,
  `10-14 "1h 30m"`, `10-15`, `10-16`, `10-17 "0m"`, `10-18 "45m"`.
- `RIDE`, `PACE` with period week over trips `2026-10-12` 30 km 70 min and
  `2026-10-06` 20 km 50 min, the last three: `2026-09-28 | Sep 28 | Week
  of Sep 28 | nil | "" | E`, `2026-10-05 | Oct 5 | Week of Oct 5 | 0.15 |
  2:30 /km`, `2026-10-12 | Oct 12 | Week of Oct 12 | 0.14 | 2:20 /km`.

#### 5.5.4 Pace, speed, workouts and targets on the figure

| Tracker, metric, entries | `text` | `figure` | `unit` | `value` | `count` |
|---|---|---|---|---|---|
| `RIDE`, `PACE`, `TRIPS` | `2:24 /km` | `2:24` | `/km` | 0.144 | 2 |
| the same, imperial | `3:52 /mi` | `3:52` | `/mi` | 0.144 | 2 |
| `RIDE`, `SPEED`, `TRIPS` | `25.0 km/h` | `25.0` | `km/h` | 6.944444444444445 | 2 |
| the same, imperial | `15.5 mph` | `15.5` | `mph` | | |
| `WORKOUT(swim, "Pool swims")`, `WPACE`, laps 1500 m 1680 s (10-12), 2000 m 2400 s (10-14), 1000 m 1150 s (10-18) | `1:56 /100 m` | `1:56` | `/100 m` | 1.1622222222222223 | 3 |
| the same, imperial | `1:46 /100 yd` | | `/100 yd` | | |
| the swim, field distance, sum, week | `4,500 m` | `4,500` | `m` | 4500 | 3 |
| the same, imperial | `4,921 yd` | | `yd` | | |
| `WORKOUT(row, "Erg")`, `WPACE`, 2000 m 500 s | `2:05 /500 m` | | `/500 m` | 0.25 | 1 |
| `WORKOUT(run, "Running")`, `WPACE`, 10200 m 3130 s | `5:07 /km` | | `/km` | 0.30686274509803924 | 1 |
| the run, field distance | `10.2 km` | | `km` | 10200 | 1 |

Status units: pace `s/m`, speed `m/s`, a distance `m`. `PACE` with `goal {
reach, 150000, decrease }`: `target` 0.15, `targetText "2:30 /km"`, status
`{ reach, met true, progress 0.96, current 0.144, target 0.15, unit "s/m",
direction "decrease", label "2:24 / 2:30 /km" }`. `RIDE`, field `cadence`
(gone): `kind` nil, `broken` true, `problem { field, cadence }`, every text
`""`, status indeterminate.

Edge cases (a throwaway script):

| Case | `[text, value, targetText, targetWords, status type, met, progress, label]` |
|---|---|
| `OVERNIGHT`, `MET(mean)` | `["2.1 °C", 2.1, "", "", none, nil, nil, nil]` |
| the same, imperial | `["35.8 °F", 2.1, …]` |
| `OVERNIGHT`, `MET(min, goal { reach, -500, increase })` | `["-1.5 °C", -1.5, "-5 °C", "at least -5 °C", reach, true, 1, "-1.5 / -5 °C"]` |
| the same, imperial | `["29.3 °F", -1.5, "23 °F", "at least 23 °F", reach, true, 1, "29.3 / 23 °F"]` |
| `FREE_RUN` at `LATER`, `MET(goal { reach, 100, increase })` | `["", nil, "10 km", "at least 10 km", reach, false, 0, "0.0 / 10 km"]` |
| the same with `max` | `["", nil, "10 km", "at least 10 km", reach, nil, 0, nil]` |
| the same with `sum` and `decrease` | `["", nil, "10 km", "at most 10 km", reach, true, 0, "0.0 / 10 km"]` |
| `FREE_RUN`, `MET(goal { reach, 0, increase })` | `["16.7 km", 16.7, "0 km", "at least 0 km", reach, true, 1, "16.7 / 0 km"]` |
| `RIDE` at `LATER`, `PACE` with period week and `goal { reach, 330000, decrease }`, entries `2026-10-12` 30 km 70 min and `2026-10-14` 20 km 50 min | `["", nil, "5:30 /km", "at most 5:30 /km", reach, true, 0, " / 5:30 /km"]` (status `current` 0) |
| the same, `SPEED` with `goal { reach, 6944444, increase }` | `["", nil, "25 km/h", "at least 25 km/h", reach, false, 0, "0.0 / 25 km/h"]` |
| the same `PACE` with no `aggregation` key | not broken; status `{ reach, met nil, progress 0, current nil, label nil }` |

- Entries nil with `goal { reach, 250 }`: `target` 25, `"25 km"`, `"at
  least 25 km"`, status `{ type reach, met nil, progress nil, current nil,
  target nil, min nil, max nil, unit "", direction "increase", label nil,
  indeterminate true }`, `series []`.
- `MET(period decade, goal { reach, 250 })`: `kind` nil, `target` nil,
  `targetText ""`, `targetWords ""`, status `{ reach, indeterminate true }`,
  `periodWords ""`.
- `label "  Mine  "` → `"Mine"`; `label "  "` → `"This week’s total"`; the
  metric `"x"` (not an object) → `key ""`, `label "Total"`, `basis` nil,
  `broken` true, `problem { basis, "" }`, `periodWords ""`.

#### 5.5.5 Targets

`metricTargetSpec` (`system: .metric` unless `I`):

| Tracker, metric | Spec |
|---|---|
| `FREE_RUN`, `MET()` | `{ number, "km", step 0.1, decimals 1, scale 1, increase }` |
| `METRE_RUN`, `MET()`; `I` | `{ measure, "km", 0.1, 2, 3, increase, distance, signed false }`; unit `"mi"` |
| `FREE_RUN`, count | `{ count, "", 1, 0, 0, increase }` |
| `FOCUS`, `MET()` | `{ duration, "", 60, 0, 0, increase }` |
| `RIDE`, `PACE`; `I` | `{ pace, "/km", per km, 5, 0, 6, decrease }`; `"/mi"`, per mi |
| `RIDE`, `SPEED`; `I` | `{ speed, "km/h", 0.1, 1, 6, increase }`; `"mph"` |
| `RIDE`, ratio hr over time | `{ ratio, "", 0.01, 3, 6, increase }` |
| `RIDE`, field hr | `{ number, "bpm", 1, 0, 0, increase }` |
| `STRENGTH`, rollup volume | `{ measure, "kg", 0.1, 1, scale 0, increase, mass, signed false }` |
| `STRENGTH_KG`, rollup volume | `{ number, "kg", 1, 0, 0, increase }` |
| `OVERNIGHT`, `MET(mean)` | `{ measure, "°C", 0.1, 1, 2, increase, temperature, signed true }` |
| swim, `WPACE`; `I` | `{ pace, "/100 m", per m, count 100, 5, 0, 6, decrease }`; `"/100 yd"`, per yd |
| row, `WPACE` | `{ pace, "/500 m", per m, count 500, … }` |
| unknown basis | nil |

Round trips, `[toStored(display), toDisplay(stored), inputText(stored),
text(stored)]`:

| Tracker, metric, display, system | Expected |
|---|---|
| `METRE_RUN`, `MET()`, 10, M | `[10000000, 10, "10", "10 km"]` |
| the same, 6.21, I | `[9994026, 6.209999850870914, "6.21", "6.21 mi"]` |
| `FREE_RUN`, 25; 2.55 | `[250, 25, "25", "25 km"]`; `[26, 2.6, "2.6", "2.6 km"]` |
| `FREE_RUN`, count, 12.4 | `[12, 12, "12", "12"]` |
| `FOCUS`, 3600 | `[3600, 3600, "3600", "1h"]` |
| `RIDE`, `PACE`, 330 and `"5:30"`, M | `[330000, 330, "5:30", "5:30 /km"]` |
| `RIDE`, `PACE`, `"8:51 /mi"`, I | `[329948, 530.999834112, "8:51", "8:51 /mi"]` |
| `RIDE`, `PACE`, 0 and `"0:00"` | `[nil, nil, "", ""]` |
| `RIDE`, `SPEED`, 25, M | `[6944444, 24.9999984, "25", "25 km/h"]` |
| `RIDE`, `SPEED`, 15.5, I | `[6929120, 15.5, "15.5", "15.5 mph"]` |
| `RIDE`, ratio hr over time, 0.033 | `[33000, 0.033, "0.033", "0.033"]` |
| `STRENGTH`, volume, 4000, M | `[4000000, 4000, "4000", "4,000 kg"]` |
| `STRENGTH`, volume, 8800, I | `[3991613, 8800.000317465658, "8800", "8,800 lb"]` |
| `OVERNIGHT`, mean, -5, M; 23, I | `[-500, -5, "-5", "-5 °C"]`; `[-500, 23, "23", "23 °F"]` |
| swim, `WPACE`, `"1:56"`, M | `[1160000, 115.99999999999999, "1:56", "1:56 /100 m"]` |
| swim, `WPACE`, `"1:46 /100 yd"`, I | `[1159230, 105.99999119999998, "1:46", "1:46 /100 yd"]` |
| row, `WPACE`, `"2:05"` | `[250000, 125, "2:05", "2:05 /500 m"]` |
| `METRE_RUN`, `""`, nil, `"abc"` | `[nil, nil, "", ""]` each |

- Seeds, `METRE_RUN`, I: 6.21 with seed 10000000 → 10000000; 6.2 with the
  same seed → 9977933; `"6.21"` with seeds `[{ stored "x" }, { stored
  10000000 }]` → 10000000.
- `metricTargetInputText`: `METRE_RUN` 10000000 I → `"6.21"`; `PACE`
  330000 M → `"5:30"`; `PACE` 205052 I → `"5:30"`.
- `metricTargetText`: `PACE` 150000 M → `"2:30 /km"`; `SPEED` 6944444 I →
  `"15.5 mph"`; `FOCUS` 18000 → `"5h"`; count 12 → `"12"`; nil → `""`.
  `metricTargetToDisplay` on an unknown basis → nil.

`parsePace`: `"5:30"` 330; `"1:05:30"` 3930; `"5:30 /km"`, `"5:30/km"`,
`"5:30 per km"`, `"5:30 min/km"`, `" 5:30 /KM. "`, `"5:30 /kilometres"`
330; `"8:03 /mi"`, `"8:03 per mile"` 483; `"1:52 /100 m"`, `"1:52 /100m"`
112; `"2:05 per 500 m"` 125; `"1:46 /100 yd"` 106; `"5"` 300; `"5.5"`
330; `"4:05 /kms"` 245; `"5:30 /mile"`, `"5:30/100yd"`, `"5:30 per 100
yards"` 330; `"5:5"` 305; `"0:30"` 30; `"1:00:00"` 3600; `"5:30 km"`,
`"5:60"`, `"0"`, `""`, nil, `"fast"`, `"-5:00"` nil; `"5.123"` 307; `"0.001"`
0 (04 `parseClock` rounds a positive decimal minute, so not nil;
`metricTargetToStored` then gives nil, a pace not above 0).

`paceText`: 330 `"5:30"`; 3930 `"1:05:30"`; 3600 `"1:00:00"`; 59.6
`"1:00"`; 59.4 `"0:59"`; 483.4 `"8:03"`; 0, -1, nil, NaN `""`.

`metricGoalOf`: nil → nil; `{ reach, 10 }` → `{ 10, increase }`; with
`decrease` → `{ 10, decrease }`; with `sideways` → `{ 10, increase }`;
`{ streak, 10 }`, `{ reach }`, `{ reach, "x" }`, `{ reach, null }`,
`{ targetValue 5 }` (no type) → nil; `{ reach, "12" }` → `{ 12, increase
}`; `{ reach, "" }` → `{ 0, increase }`; `{ reach, true }` → `{ 1,
increase }`.

#### 5.5.6 What it counts, names, keys, a fresh metric

"A temperature" in this group is `OVERNIGHT` (a measured temperature; an
undimensioned `unit "C"` amount sums like any other).

`metricOptions`, as `[id, label, kind, aggregations, categories, implied]`
(`implied` is the option's own `aggregation`):

- `FREE_RUN`: `[value, "The amount", number, sum…latest, false, nil]`,
  `[count, "Days logged", count, [], false, count]`. `METRE_RUN`: the
  amount's kind `measure`. A temperature amount: its aggregations `mean,
  max, min, latest`.
- `FOCUS`: `[value, "Time", duration, all five, true, nil]`, `[count,
  "Sessions", count, [], true, count]`.
- `STRENGTH`: `field:sets "Sets" number`, `field:reps "Reps" number`,
  `field:weight "Weight" measure`, `rollup:volume "Volume" measure`,
  `count "Rows"`.
- `RIDE`: `field:distance "Distance" measure`, `field:time "Moving time"
  duration`, `field:hr "Heart rate" number`, `count "Rows"`,
  `ratio:time/distance "Pace" pace` (implied sum), `ratio:distance/time
  "Speed" speed`. `RIDE(unit "laps")`: `field:time` is `number` and there
  is no Pace or Speed.
- `RIDE` plus `{ climb, "Climb time", duration, unit "s" }`: `Pace (Moving
  time, Distance)` `ratio:time/distance`, `Speed (Moving time, Distance)`
  `ratio:distance/time`, `Pace (Climb time, Distance)`
  `ratio:climb/distance`, `Speed (Climb time, Distance)`
  `ratio:distance/climb`.
- `WORKOUT(run, "Running")`: `field:moving "Moving time" duration`,
  `field:hr "Average heart rate" number`, `ratio:moving/distance "Pace"`.
- A yes or no: `[]`.

`metricOptionId`: `{ value }` `value`; `{ count }` `count`; `{ field,
distance }` `field:distance`; `{ rollup, volume }` `rollup:volume`; `{
ratio, time, distance }` `ratio:time/distance`; `{ field }`
`field:`; `{ ratio }` `ratio:/`; `{ zzz }` `zzz`; `{}`, nil `""`.
`metricCategories`: `FOCUS` `["Deep work", "Admin"]`; `FREE_RUN` `[]`;
`["A", "", "  ", "B", 3]` → `["A", "B"]`.

`withMetricOption`:

| Metric, option | Expected |
|---|---|
| `{ period week }`, `RIDE`'s `field:distance` | `{ basis field, field distance, aggregation sum, period week }` |
| `{ key k, label L, basis field, field distance, aggregation max, period month, goal }`, `RIDE`'s Pace | `{ key k, label L, basis ratio, field time, over distance, aggregation sum, period month }` (no goal) |
| the same metric, `field:distance` | unchanged, goal kept |
| `{ key k, basis count, aggregation count, period week }`, `field:distance` | `{ key k, basis field, field distance, aggregation sum, period week }` |
| `{ basis count, aggregation sum, period week }`, a temperature's `value` | `{ basis value, aggregation mean, period week }` |
| `{ choice Admin, … sum, week }`, `FOCUS`'s `value` | `{ basis value, choice Admin, aggregation sum, period week }` |
| the same, `FREE_RUN`'s `value` | the choice dropped |
| `{ zed 1, period week, aggregation max }`, `FREE_RUN`'s `value` | `{ basis value, aggregation max, period week, zed 1 }` |

`suggestedLabel` (`MET` with the change):

| Tracker, metric | Label |
|---|---|
| `FREE_RUN`: sum week; sum all; mean week | `This week’s total`; `Total`; `Daily average this week` |
| max all; min month; latest all | `Best day`; `Lowest day this month`; `Latest` |
| count month; aggregation count, year | `Days logged this month`; `Days logged this year` |
| `METRE_RUN`: sum week; max all; min day | `This week’s distance`; `Longest day`; `Shortest day today` |
| a temperature: mean week; max all; min all | `Daily average this week`; `Highest`; `Lowest` |
| `FOCUS`: sum week; Admin sum month | `This week’s time`; `This month’s admin` |
| mean all; Deep work mean all | `Average session`; `Average deep work session` |
| max all; Deep work max all; latest all | `Longest session`; `Longest deep work session`; `Latest session` |
| count week; Admin count week | `Sessions this week`; `Admin sessions this week` |
| `STRENGTH`: weight max all; volume sum week | `Heaviest`; `This week’s volume` |
| reps max week; reps min all; count week | `Most reps this week`; `Least reps`; `Rows this week` |
| reps aggregation count all; reps mean month; reps latest all | `Rows with reps`; `Average reps this month`; `Latest reps` |
| `RIDE`: distance max all; time max all; hr max all | `Longest ride`; `Longest ride`; `Most heart rate` |
| `PACE`; pace week; speed month | `Pace`; `Pace this week`; `Speed this month` |
| ratio hr over time, all; hr over `nope`, all | `Heart rate per moving time`; `Heart rate per nope` |
| `RIDE` named `Bike ride`, distance max all; named `Abcdefghijklmnopq` | `Longest distance`; `Longest distance` |
| a form whose column `hr` is labelled `HR`, mean week | `Average HR this week` |
| `WORKOUT(run)`: distance max all; distance min month | `Longest run`; `Shortest run this month` |
| moving max all; hr mean week; hr max all | `Longest moving time`; `Average heart rate this week`; `Highest average heart rate` |
| count week; hr aggregation count week | `Runs this week`; `Runs with average heart rate this week` |
| `WORKOUT(ride)`, count all; sport `kayak`, count week | `Rides`; `Workouts this week` |
| a workout with no sport, distance max all | `Longest workout` |
| a non-object; period `fortnight`; aggregation `median` | `Total`; `Total`; `This week’s total` |
| `FOCUS`, a non-object; Deep work mean week | `Total time`; `Average deep work session this week` |

`metricKeyFrom`: `"This week’s distance"` → `this-weeks-distance`;
`"Today's time"` → `todays-time`; `"Café au lait"` → `cafe-au-lait`;
`"  --Pace!!  "` → `pace`; `""`, nil → `""`; `"ÆØÅ"` → `a`; 70 × `a` → 64
× `a`; 63 × `a` + `" b"` → 63 × `a`; `"日本語"` → `""`; `"Ｆｕｌｌ
ｗｉｄｔｈ"` → `full-width`; `"ﬁve"` → `five`.
`newMetricKey("Pace", ["pace", "pace-2"])` → `pace-3`; `("", [])` →
`metric`; `(70 × a, [64 × a])` → 62 × `a` + `-2`.

`freshAggregation` over each option: `FREE_RUN` `[value sum, count
count]`; a temperature `value mean`; `FOCUS` `[value sum, count count]`;
`STRENGTH` `[sets sum, reps sum, weight mean, volume mean, count count]`;
`STRENGTH_KG` every column and total `sum`, count `count`; `RIDE` `[distance, time, hr sum, count count,
both ratios sum]`; a weigh-in (`mass` amount) with no goal `mean`, with a
`reach` goal aggregating `sum` → `sum`; a column `{ dimension speed, unit
"m/s", scale 3 }` → `mean`.

`newMetric`: `FREE_RUN` `{ this-weeks-total, "This week’s total", value,
sum, week }`; `METRE_RUN` `this-weeks-distance`; a temperature `{
daily-average-this-week, "Daily average this week", value, mean, week }`;
`FOCUS` `this-weeks-time`; `STRENGTH` and `STRENGTH_KG` `{
this-weeks-sets, "This week’s sets", field sets, sum, week }`; `RIDE` and
`WORKOUT(run)` `{ this-weeks-distance, field distance }`; a yes or no
nil; `FREE_RUN` with existing `[{ key this-weeks-total }]` →
`this-weeks-total-2`.

09's `workout.defaultMetrics("run")` (a cross-check, 09 owns it; in
Swift `Workout.defaultMetrics(Workout.sportEntry("run"))`, record shapes,
read here through `MetricDef(raw:)`):
`[{ this-weeks-distance, "This week’s distance", field distance, sum, week
}, { pace-this-month, "Pace this month", ratio moving over distance, sum,
month }, { longest-run, … max, all }, { runs-this-week, … count, week }]`;
`"ride"`: `speed-this-month` (ratio distance over moving), `longest-ride`,
`rides-this-week`. For each of the six sports every default has no problem on `WORKOUT(<sport>)`.

#### 5.5.7 `cleanMetrics`

Input, in order: `{ key " a ", label "  Two   spaces  ", basis " value ",
aggregation " max ", period " week ", field "x", over "y", choice "  Admin
 ", goal { reach, 12.6, decrease }, extra 1 }`, `{ label "Pace", basis
ratio, field " time ", over " distance " }`, `{ label "Pace", basis count
}`, `{ key "a", label "", basis field, field "w", goal { targetValue "7" }
}`, `{ key "", label "", basis rollup }`, `{ basis zzz, field q, over r,
label "Other" }`, `{ basis "" }`, `"x"`, nil, `[1]`. Output:

1. `{ key "a", label "Two spaces", basis value, choice "Admin", aggregation
   max, period week, goal { reach, 13, decrease } }`
2. `{ key "pace", label "Pace", basis ratio, field "time", over
   "distance", aggregation sum, period all }`
3. `{ key "pace-2", label "Pace", basis count, aggregation count, period
   all }`
4. `{ key "a-2", label "", basis field, field "w", aggregation sum, period
   all, goal { reach, 7, increase } }`
5. `{ key "metric", label "", basis rollup, aggregation sum, period all }`

- `keepUnknown`: `{ basis zzz, field " q ", over r, label "Other",
  aggregation weird, period decade }` → `{ key "other", label "Other",
  basis zzz, field "q", over "r", aggregation weird, period decade }`; `{
  basis zzz, field " f ", over " o ", choice " c " }` → `{ key "metric",
  label "", basis zzz, field "f", over "o", choice "c", aggregation sum,
  period all }`.
- Goals: `{ streak, 3 }`, `{ targetValue "" }`, `"x"` → none; `{ type
  null, 4.5 }` → `{ reach, 5, increase }`; `{ reach, -2.5 }` → `{ reach,
  -2, increase }`; `{ targetValue 5 }` (no type) → `{ reach, 5, increase
  }`; `{ reach, "" }` → none (where `metricGoalOf` reads 0).
- Ten `{ basis count, label "Rows" }` → 8, keys `rows`, `rows-2` …
  `rows-8`. Four `{ basis value }` keyed `a`, `a`, `a` and one labelled
  `A` → `a`, `a-2`, `a-3`, `a-4`.
- Keys: 70 × `k` then 64 × `k` → lengths 64 and 64, the second ending
  `kk-2`. `{ basis " value ", key " k ", label " a\n\tb  c " }` → key `k`,
  label `"a b c"`. Two `{ basis value }` keyed 40 × `😀` → the first 32 ×
  `😀` (64 UTF-16 units), the second 31 × `😀` + `-2` (64 units: the cut
  counts UTF-16 units, 2.5.17).
- Labels: 40 × `👨‍👩‍👧` → 35 graphemes (630 bytes, 280 UTF-16 units); 70
  ASCII → 64; 300 × `語` → 192 bytes (64 graphemes). Choices: 50 ASCII →
  40; 30 × `語` → 26.
- A non-array → `[]`; `{ basis value, field x }` → `{ key metric, label
  "", basis value, aggregation sum, period all }` (the field dropped); `{
  basis count, field x, over y }` → no field or over; `{ basis count,
  label 42 }` → `{ key "42", label "42", basis count, aggregation count,
  period all }`; `[{ basis ratio, field t, over d }, { basis count }]` →
  keys `metric`, `metric-2`, aggregations `sum`, `count`.

### 5.6 The editor model (`MetricFormTests`)

Produced by `check-tracker-form.mjs` (1382 checks; its groups "metrics:
read back, patch and Save", "metrics: columns, totals and measures move
them", "metrics: the editor model (metricForm)", and the two private-fields
groups on `metricPrivacyLine` and `startTarget`) and a throwaway script
importing `src/utils/metricForm.js` with the bench's fixtures (every
printed value). `F` is `MetricForm(core: TM)`; `NOW_M =
2026-10-18T20:20:00Z`; `system: .metric` unless `I`. Fixtures:

- `RUN_M(extra)`: `at://ME/app.ethogram.number/run`, `{ name "Run",
  inputMethod "value", dimension "distance", unit "m", scale 3, ...extra
  }` (the bench's `measuredRun` without presets). With `goal { reach, sum,
  20000000, week, current }` it is the weekly-goal run.
- `RUN_ENTRIES` (km, value km × 10^6, 07:00Z): `2026-09-20` 12.4,
  `2026-10-02` 10, `2026-10-09` 12.1, `2026-10-12` 5.2, `2026-10-14`
  12.1, `2026-10-18` 8.2 (October: 47.6 km).
- `RUN_METRICS`: `{ this-month, "This month", value, sum, month }`, `{
  longest-day, "Longest day", value, max, all, goal { reach, 10000000,
  increase } }`, `{ days, "Days logged this month", count, count, month,
  goal { reach, 12, increase } }`. `METRIC_RUN` = `RUN_M(metrics
  RUN_METRICS)`, no goal.
- `WATER`: `{ number, { name "Water", inputMethod "counter", scale 0 } }`.
  `FLOSS`: `{ number, { name "Floss", inputMethod "toggle" } }`.
- `READING`: `…time/reading`, `{ categories ["Fiction", "Non-fiction"],
  metrics [{ fiction-week, "Fiction this week", value, choice Fiction,
  sum, week }] }`.
- `STRENGTH_F(metrics)`: as 5.5's `STRENGTH` with an undimensioned total
  `volume`.
- `METRIC_RIDE`: `…dataset/ride`, fields distance (m, 3) and `{ moving,
  "Moving time", duration, unit "min", scale 0 }`; metrics `{
  week-distance, "This week’s distance", field distance, sum, week, goal
  60000000 increase }`, `{ longest-ride, "Longest ride", field distance,
  max, all }`, `{ speed, "Speed", ratio distance over moving, sum, all,
  goal 6944444 increase }`, `{ pace, "Pace this month", ratio moving over
  distance, sum, month, goal 150000 decrease }`. `RIDE_ROWS`:
  `2026-10-13` 30 km 70 min, `2026-10-16` 20 km 50 min.
- `RIDE_OF(vis)`: a public form `Ride` with columns distance, moving (min),
  `{ hr, "Heart rate", number, unit "bpm" }`, `{ kcal, "Calories", number,
  unit "kcal" }`, each with `visibility` from `vis` (default hr private,
  kcal unlisted).

#### 5.6.1 The section, Add, the list

- `metricsSectionOffered`: `METRIC_RUN`, `WATER`, `READING`, `STRENGTH_F`
  → true; `FLOSS` → false, and true with `[{ key a, basis count }]`.
- Eight adds on `METRIC_RUN` from `[]` (key, label, basis, aggregation,
  period): `this-weeks-distance` "This week’s distance" week;
  `this-months-distance` month; `this-years-distance` year;
  `total-distance` "Total distance" all; `todays-distance` "Today’s
  distance" day (all value, sum); `days-logged-this-week` "Days logged
  this week" (count, count, week); `days-logged-this-month`;
  `days-logged-this-year`. A ninth → nil.
- `addMetric([])`, `.added`: the weekly-goal run → `{
  this-months-distance, "This month’s distance", value, sum, month }`
  (its head prints the week's total); the same run with a monthly goal
  (80000000) → `this-weeks-distance`; `WATER` → `{ this-weeks-total,
  "This week’s total", value, sum, week }`; `READING` → `{
  this-months-time, "This month’s time", value, sum, month }`;
  `METRIC_RIDE` → `{ this-weeks-distance, field distance, sum, week }`;
  `STRENGTH_F([])` → `{ this-weeks-sets, "This week’s sets", field sets,
  sum, week }`; `FLOSS` → nil.
- With `[a, b, c]` (keys): move 0 by +1 → `b, a, c`; 2 by -1 → `a, c, b`;
  0 by -1 → unchanged. Remove 1 → `[a, c]`, removed index 1; remove 7 →
  removed nil. Restore → `a, b, c`; restoring `c` into `[a]` at index 5 →
  `a, c`, at index -3 → `c, a`.

#### 5.6.2 Editing

From `this-weeks-distance` on `METRIC_RUN`, one change at a time (label,
basis, aggregation, period; the key stays `this-weeks-distance`):

| Change | After |
|---|---|
| `.period("month")` | `This month’s distance`, value, sum, month |
| `.aggregation("max")` | `Longest day this month`, value, max, month |
| `.period("all")` | `Longest day`, value, max, all |
| `.option("count")` | `Days logged`, count, count, all |
| `.period("week")` | `Days logged this week`, count, count, week |
| `.label("Run days")` | `Run days` |
| `.period("month")` | `Run days`, month (a typed name stays) |
| `.label("")` | `""` |
| `.period("year")` | `Days logged this year` (a blank name follows again) |

- `.label(80 × "x")` → 64 characters. `.label("A")` on `{ label "A" }` →
  unchanged. `.option("field:x")` on a number tracker → unchanged.
- `{ runs, "Days run this month", value, count, month, goal 12 }` with
  `.aggregation("sum")` → the goal dropped, label kept.
- `this-weeks-distance` with `goal 20000000`: `.aggregation("mean")` →
  `"Daily average this week"`, goal kept; `.aggregation("count")` →
  `"Days logged this week"`, goal dropped.
- `READING`'s added `this-months-time`: `.choice("Fiction")` → `"This
  month’s fiction"`, choice Fiction; then `.choice(nil)` → `"This month’s
  time"`, no choice key.

#### 5.6.3 Targets

`targetOf` (`METRIC_RUN` and `METRIC_RIDE`'s metrics):

| Metric, system | `direction`, `display`, `text`, spec unit |
|---|---|
| `this-month` (no goal) | `none`, nil, `""`, `km` (spec `measure`, step 0.1, decimals 2, scale 3) |
| `longest-day`, I | `increase`, 6.2137119223733395, `"6.21"`, `mi` |
| `longest-day`, M | `increase`, 10, `"10"`, `km` |
| `pace`, M | `decrease`, 150, `"2:30"`, `/km` |
| `pace`, I | `decrease`, 241.4016, `"4:01"`, `/mi` |
| `speed`, I | `increase`, 15.534278811739442, `"15.5"`, `mph` |
| `days` | `increase`, 12, `"12"`, `""` (count) |

`setMetricTarget` (the goal written):

| Metric, change, system | Goal |
|---|---|
| `longest-day`, increase, 6.21 (and `"6.21"`), I | `{ reach, increase, 10000000 }` (the seed) |
| `longest-day`, increase, 6.3, I | `{ reach, increase, 10138867 }` |
| `longest-day`, increase, 12, M | `{ reach, increase, 12000000 }` |
| `pace`, decrease, `"5:30"`, M | `{ reach, decrease, 330000 }` |
| `speed`, increase, 25, M; 15.5, I | `{ reach, increase, 6944444 }` both |
| `longest-day`, `.none` | no `goal` key |
| `longest-day`, decrease, no display | `{ reach, decrease, 10000000 }` |
| `longest-day`, increase, `""` | `{ reach, increase, 10000000 }` |
| `this-month`, increase, `""` | unchanged (no goal) |
| `this-month`, increase, no display | `{ reach, increase, 1000000 }` (1 km) |
| `pace` without its goal, no direction, no display, M | `{ reach, decrease, 300000 }` |
| `pace`, decrease, `"abc"`, M | `{ reach, decrease, 150000 }` (kept) |

`startTarget` (the goal it adds):

| Case | Goal |
|---|---|
| `longest-day` without its goal, `RUN_ENTRIES`, increase, M | `{ increase, 12400000 }` |
| the same, I | `{ increase, 12391949 }` (7.7 mi) |
| `this-month`, `RUN_ENTRIES`, M | `{ increase, 47600000 }` |
| `longest-day`, entries nil, M; `[]`, I | `{ increase, 1000000 }`; `{ increase, 1609344 }` |
| `days` without its goal, `RUN_ENTRIES`; entries nil | `{ increase, 5 }`; `{ increase, 1 }` |
| `READING`'s `fiction-week`, entries nil | `{ increase, 3600 }` |
| `pace` without its goal, `RIDE_ROWS`, decrease, M | `{ decrease, 145000 }` (2:25 /km, from 2:24) |
| `pace`, entries nil, M; I | `{ decrease, 300000 }`; `{ decrease, 186411 }` (5:00 /mi) |
| `pace`, entries nil, no direction, M | `{ decrease, 300000 }` |
| `speed` without its goal, `RIDE_ROWS`, M | `{ increase, 6944444 }` |
| `speed`, entries nil, M; I | `{ increase, 5555556 }`; `{ increase, 8940800 }` |
| `longest-day` with its goal, decrease | `{ decrease, 10000000 }` (the amount kept) |
| `{ key x, value, sum, period decade }`, `RUN_ENTRIES` | `{ increase, 1000000 }` (broken: the default) |
| `{ basis zzz }` | unchanged |

Private columns (check-tracker-form, now `2026-10-08T12:00` local, with
the bench's rows): a metric on a private `hr` with joined rows → 1 (the
default); the column made public but the parts still holding `hr` → 1;
public `hr` with bare rows → 132; an unlisted `kcal` → 900.

#### 5.6.4 Row words

`metricRowMeta` (`METRIC_RUN` with `RUN_ENTRIES`, `METRIC_RIDE` with
`RIDE_ROWS`, `NOW_M`):

| Metric | Line |
|---|---|
| `this-month` ("This month") | `47.60 km` |
| `this-month` labelled `Distance`; with `[]` | `47.60 km this month`; `Nothing this month` |
| `longest-day`, M; I | `12.40 km all time`; `7.71 mi all time` |
| `longest-day` with `[]`; `this-month` with `[]` | `Nothing yet`; `Nothing yet` |
| any, entries nil | `""` |
| `days` | `5` |
| `pace` ("Pace this month") | `2:24 /km` |
| `speed` ("Speed") | `25.0 km/h all time` |
| `week-distance`; the same with a blank label | `50.00 km`; `50.00 km` |
| `READING`'s `fiction-week` with `[]` | `Nothing yet` |
| `{ d, "Run", value, sum, day }`; with `[]` | `8.20 km today`; `Nothing today` |

`metricProblemWords`: field `Its column is gone`; over `A column it reads
is gone`; rollup `Its total is gone`; choice `Its category is gone`; basis
`It counts something this tracker doesn’t have`; input `This tracker
doesn’t take metrics`; period and aggregation `This app can’t read it`;
aggregation named `sum` `A temperature doesn’t add up`; nil `""`.

`metricPrivacyLine` (`RIDE_OF`, check-tracker-form):

| Case | Line |
|---|---|
| Pace (moving over distance) | `Pace uses Distance and Moving time, and both are public.` |
| `{ Average heart rate, field hr, mean }` | `Average heart rate uses Heart rate, which is private. Its name and target stay in the public record.` |
| Pace with moving private | `Pace uses Distance and Moving time, and Moving time is private, so it is too. Its name and target stay in the public record.` |
| `{ Rides, count }` | `Rides counts rows, which are public.` |
| a total `Beats` over moving and hr | `Beats uses Moving time and Heart rate, and Heart rate is private, so it is too. Its name and target stay in the public record.` |
| Pace with `name: "My pace"` | `My pace uses Distance and Moving time, and both are public.` |
| Pace with every column unlisted | `Pace uses Distance and Moving time, and both are off your profile.` |
| no column with a visibility; in a space; a broken metric; not a form | `""` |

#### 5.6.5 Logged as

`metricsOnInputSwitch(RUN_METRICS, from, to)`, as `[key, target]`:
value → toggle, counter → rating → `[]`; value → counter, counter →
value, nil → counter → `[this-month nil, longest-day nil, days 12]`;
timer → value, value → value, `""` → timer, value → `connected`, toggle →
value → unchanged; `[]` from value to toggle → unchanged.

Not in Swift (2.6.1, 3.7): `moveMetric` with `"1"` and `"1"` (JS coerces,
→ `a, c, b`), with 1.5 (unchanged); `restoreMetric` with no index (→ the
end); `setMetricTarget` with direction `"up"` (→ the stored direction) and
a non-object metric (→ that value, as given: `"x"` → `"x"`).

---

## Verification log

### First pass (2026-12-16: web `ddecb23`)

A new spec. Every scoped file was read in full at HEAD with `git show
HEAD:<path>` (`units.js` 563 lines, `figures.js` 165, `figureHelpers.js` 186,
`measureRecord.js` 102), with the benches and parity copies listed in the
header. All four modules arrived with 6fc6b4f (D-24 to D-28 and Phase 8);
nothing in them changed after. `check-units.mjs` ran green (719/719) and
`check-trackers.mjs` ran green (810/810). Every vector was produced by
throwaway scripts in the scratch directory importing the repo's modules by
absolute path, Node 22.23.5, `TZ=Europe/London`. Foundation behaviour was
probed with swiftc 6.4.1 on Linux: `Locale.measurementSystem` per region,
`Locale.Language` region and likely subtags, `Locale.region` with `rg`, and
`Measurement` conversion factors; a Swift port of `defaultSystem` matched all
32 JS tags of 5.1.11.

| Section | Change | Web source at HEAD |
|---|---|---|
| Header, 0 | new: scope, target, the twelve units facts | `units.js`, `figures.js`, `figureHelpers.js`, `measureRecord.js` |
| 1.1 to 1.4 | new: every export (35 + 14 + 11 + 1) and the private helpers that carry rules | the same |
| 2.1 | new: coercions, the two tables, the arithmetic, systems and the device default (C-156, C-158), `measureOf`, `displayUnit`, printing (C-159), pace and speed, record fields, `recogniseUnit` and its word table, the parity contracts | `units.js`, `mcp/src/units.js`, `jetstream-consumer/src/collections.js`, `sql/025_units.sql`, lexicons, `trackerStore.js#syncUnitsViewer` |
| 2.2 | new: the adapter, `recordScale`'s `Number`, the `opts.unit` asymmetry, `FIGURE_TEXT` | `figures.js` |
| 2.3 | new: the helpers, `itemTracker`'s shape (C-160), `goalStoredScale`, `inputText`'s `toFixed`, seeds | `figureHelpers.js` |
| 2.4 | new: `cleanMeasure`'s presence and equality rules, where it runs | `measureRecord.js`, `trackerStore.js` |
| 3.1 to 3.5 | new: `Util/Measure/` and its five files, the Swift API | |
| 4 | new: port order, who waits | import lists of every importer |
| 5.1 to 5.4 | new: vectors | `check-units.mjs`, `check-trackers.mjs`, `check-you.mjs`, throwaway scripts |

**Checked and unchanged.** `app/effects/PreferencesSync.jsx`: it sets the
theme and haptics only, although `units.js`'s comments name it as the
viewer's filler (the store is; 2.1.4). `utils/scale.js`, `utils/spaceUri.js`
and `utils/duration.js#clockText` are quoted, not ported here (01, 04).
`mcp/src/units.js`'s `measureOfTracker`/`measureOfColumn` gates match
`measureOf`'s (check-units asserts five cases). The consumer's `unitCols`
copies `unitOverride` unvalidated; harmless to the port, which never writes an
invalid pin past `cleanMeasure`.

**Not verified.** No Swift was compiled for the API in section 3 (only the
scratch probes above). `check-you.mjs` does not run here (`react` is not
installed, it stops on `src/hooks/useYouBack.js`), so its `cleanMeasure`
group was re-run by hand with the bench's fixtures and more (5.4). No screen
was shot. The JS `Intl` behaviour quoted for 1e21 and half-away rounding is
Node 22's ICU; the iOS build's 06 `JSLocaleNumber` must reproduce it in code,
not by calling `NumberFormatter`.

### Second pass (2026-12-16: web `ddecb23`): `trackerMetrics.js` and `metricForm.js`

The second half. Both modules were read in full with `git show
HEAD:<path>` (`trackerMetrics.js` 1264 lines, 44 exports; `metricForm.js`
442 lines, 16 exports), with the benches and the files the header lists.
`git diff ddecb23 HEAD` over `src/utils` and the benches is empty. Both
modules arrived with 6fc6b4f (#163) and nothing in them changed after. The
benches ran green under `TZ=Europe/London` with Node 22.23.5:
`check-metrics.mjs` 1061 of 1061 (23 groups), `check-tracker-form.mjs` 1382
of 1382, `check-workouts.mjs` 672 of 672, `check-tracker-models.mjs` 1633 of
1633. Every vector in 5.5 and 5.6 that is not quoted from a bench was
produced by throwaway scripts in the scratch directory that import the
repo's modules by absolute path, with the benches' fixtures copied out of
`check-metrics.mjs` and `check-tracker-form.mjs`; each group names its
source.

| Section | Change | Web source at HEAD |
|---|---|---|
| Header | the second half's scope, benches, semantic reads and builds-on | `trackerMetrics.js`, `metricForm.js`, the benches, the importers |
| 0 | new: facts 13 to 25 (derived never stored, record numbers per basis, a duration column's time units, `metricTargetScale`, pace and speed, windows, broken metrics, temperature, the two locales, the running clock, what the rest of the app does, privacy, names and keys) | the same, the lexicons' `#metric` |
| 1.5, 1.6 | new: every export (44 + 16), the private helpers that carry rules, dependencies and callers | the same, the importers' lists |
| 2.1.8 | the callers line names `trackerMetrics`' pace and speed metrics | `trackerMetrics.js` |
| 2.5 | new: inputs and coercions, which trackers carry metrics, problems in order, kinds and the target scale, windows, the points, the fold, the printers (C-163; a plain ratio's double rounding), targets and `parsePace`, the status, `deriveMetric` and the running clock, the series (C-164), options, names, keys, a fresh metric, `cleanMetrics` | `trackerMetrics.js`, `workout.js`, `readings.js`, `analytics.js`, `dataset.js` |
| 2.6 | new: the section and the list, editing, the target row (`startTarget` never seeds from a private value), row words, the privacy line, `metricsOnInputSwitch` | `metricForm.js`, `fieldPrivacy.js`, `trackerPage.js` |
| 3.1 | two rows and two test suites | |
| 3.6, 3.7 | new: `TrackerMetrics.swift`, `MetricForm.swift` (C-162, C-163, C-165, C-166) | |
| 4 | steps 6 and 7; who waits for the second half | the importers' lists |
| 5.5, 5.6 | new: vectors | `check-metrics.mjs`, `check-tracker-form.mjs`, `check-workouts.mjs`, throwaway scripts |

**Checked and unchanged.** The three lexicons' `#metric` defs are
byte-identical, and their limits match the code: `metrics` at most 8
(`MAX_METRICS`), `key`, `field` and `over` 64, `label` 64 graphemes and 640
bytes (`METRIC_LABEL_MAX`, `cleanMetrics`), `choice` 40 graphemes and 80
bytes. `hooks/useConnectionEditor.js` re-writes each `value` metric's
target on connect (fact 23); it is 12's and is not ported here. (At
`ddecb23` only a measured amount's; since `7ad3c23` a free amount kept at
another precision too, and a measured goal's checkpoints, fact 23.)
`utils/challenge.js#templateFromTracker` never carries metrics, and
`trackerStore#joinChallengeByClone` filters 09's defaults through
`isBrokenMetric` (06 and 02 port them; 5.5.6 confirms none of the six
sports' defaults is broken on its own workout). `utils/trackerForm.js`
imports only `isBrokenMetric` from these modules; its target movers are
05's. `workout.js` never imports `trackerMetrics.js` (a
`check-workouts.mjs` check), so 09 is a dependency only.

**Not verified.** No Swift was compiled for the API in 3.6 and 3.7. No
screen was shot. The device-locale outputs (counts, plain ratios,
free-text figures, durations, the series' labels and `long`) were produced
only under `en-US`; another locale's digits and month words were not
compared with Foundation's. `Intl.Segmenter`'s grapheme cut in
`clampText` was not compared with Swift's `Character` on emoji sequences
(05's `trackerDraft.clampText` vectors own that; 00 moves the function to
`JSText.clampText`, owner 06). The private-fields vectors of
5.6.3 and 5.6.4 are quoted from `check-tracker-form.mjs` (which ran green),
not re-run separately. 05's static `TrackerPage` functions take no calendar
or locale today; how they reach a `TrackerMetrics` (C-163) was not
checked against 05's current draft, which another pass is editing.

**Verification (adversarial), 2026-12-17.** A third pass, against a clean
`git archive ddecb23` extract (Node 22, `TZ=Europe/London`, the repo's
`node_modules` linked in), with scripts of its own rather than the earlier
passes'. Every vector row of 5.1 to 5.6 was re-run (5.6's private-fields
rows excepted: `check-tracker-form` asserts them word for word, and the
`My pace` line, which it checks only by its start, was run here): 440 scripted
assertions (over 1,000 values: tables, conversions, the stored and toBase
tables, the MCP copy against the app for every dimension, unit and sample,
`measureOf`, `displayUnit`, workouts, printing, pace and speed, record
fields, `recogniseUnit`, the systems; the adapter, the helpers,
`cleanMeasure`; the metric vocabulary, problems, kinds, windows, every
derived row, plain ratios, targets and round trips, `parsePace`,
`paceText`, `metricGoalOf`, options, labels, keys, fresh metrics, 09's
defaults, `cleanMetrics`; the whole editor model), the seven series of
5.5.3 printed and read by eye, all passing. About 60 semantic claims of
sections 0, 2 and 3 were read against the JS (`metricProblem`'s order,
`sumsUp`, `statusOf`, `cleanGoal`, `cleanMetrics`' cuts, `metricKeyFrom`,
`parseClock`, the target conversions, `IMPERIAL_REGIONS`, the consumer's
and SQL's gates), 59 cross-spec names were looked up in their owners'
specs (01, 02, 04, 05, 06, 08, 09), and the 20 names other specs call in
07 (`Units.`, `Figures.`, `FigureHelpers.`, `TrackerMetrics.`,
`MeasureRecord.`) were looked up here (all declared; one under the other
enum, below). The benches ran green in the extract:
`check-units` 719, `check-metrics` 1061, `check-trackers` 810,
`check-tracker-form` 1382, `check-workouts` 672 and `check-you` 62 (it runs
where `react` is installed). Swift 6.4.1 probes on Linux: `metricKeyFrom`
over `decomposedStringWithCompatibilityMapping` gives the JS keys for nine
of 5.5.6's label vectors; a `Character` grapheme cut gives 35 graphemes, 630
bytes, 280 UTF-16 units for 40 × `👨‍👩‍👧` and 64 graphemes, 192 bytes
for 300 × `語`, as `Intl.Segmenter` does. Corrections:

- 2.5.17 step 3: the dedupe cut is `JSText.utf16Prefix`, not `prefix`
  over `Character`s (a stored key may be non-ASCII); a 5.5.7 vector added.
- Fact 18 and 2.5.10: a pace's or speed's stored aggregation is `sum`, so
  an empty window reads 0 against its target (At most 5:30 /km met, label
  `" / 5:30 /km"`); three 5.5.4 rows added.
- 5.5.5: `parsePace` `"5.123"` 307 and `"0.001"` 0 added (`Int?` is right:
  04 `parseClock` always rounds).
- Second pass "Not verified": the `clampText` vectors are 05's
  (`trackerDraft.clampText`), not 06's.
- "For 00 and the README": the cross-spec names below.

Checked and unchanged: `sql/025`'s backfill gates (`COALESCE(inputMethod,
'value') = 'value'`, `NOT (record ? 'connection')`) differ from the
consumer's `unitCols` for an `inputMethod` of `""` and a `connection` that
is null or `""`; a one-off migration, already applied, that the port never
runs. Still not verified: no Swift was compiled for the API of section 3;
the private-fields rows of 5.6.3 are quoted from `check-tracker-form`
(green), not re-run; outputs in a locale other than `en-US`;
C-158's `Locale.measurementSystem` probes were not repeated; 05's
`TrackerPage` still builds no `TrackerMetrics` (C-163's ripple).

### Reconcile (2026-12-17: web ddecb23 → 2ac5180, and what the build found)

Read against `git diff ddecb23 2ac5180`: none of the six files in scope
changed (`units.js`, `figures.js`, `figureHelpers.js`, `measureRecord.js`,
`trackerMetrics.js`, `metricForm.js`), nor the parity copies, the
lexicons, `workout.js` or `fieldPrivacy.js`. `trackerStore.js` changed for
P9.1 (`resetTrackers`' `keepDeviceSubscription`, `forgetAccountOnDevice`,
`deviceClockOf`), not in `set`, `syncUnitsViewer`, `setUnits` or the
create and update backstop; `youSettings.js` (an importer here) gained
`carryOnWords`; `check-you.mjs` gained two `eq` in its sign-out check, not
the `cleanMeasure` group. The benches ran green at HEAD (Node 22,
`TZ=Europe/London`): `check-units` 719, `check-metrics` 1061,
`check-workouts` 672, `check-you` 62. No correction in the build's
reports is addressed to 07.

| Section | Change | Rests on |
|---|---|---|
| Header | carried to `2ac5180` | `git diff` |
| 2.1.4, the web | P9.1: a switch reloads, and the next account's `initTrackers` sets its DID | `trackerStore.js` at `2ac5180` |
| 2.1.4, Swift | the locale re-read is 02's `localeChanged()` and `localeRevision`; an account change rebinds the store, so the computed viewer follows with nothing to reset, and a pin reads only for the account bound | 02 C-122, C-127, §2.27; 03 §2.2a |
| Builds on (second half) | 09's calls named in Swift | 09 §3.6, C-183 |
| 3.3 `baseToStored` | its comment writes the real `displayToStored` call (`FigureOpts(unit:)`, a `viewer:` that a forced unit never reads) | `units.js#displayToStored` (`opts.unit \|\| displayUnit(…)`) |
| 3.6 | new note: 09's workout calls in Swift (`Workout.isWorkout`, `sportOf`, `isMovingField(t, field?.raw)`, `movingUnitSeconds(field?.raw)`, `timeUnitSeconds`, `paceDistance(sportEntry(of:), system:)`) | 09 §3.6, C-183 |
| 4 step 6 | the same names | as 3.6 |
| 5.5.6 | the `defaultMetrics` cross-check in Swift, read through `MetricDef(raw:)` | 09 §3.6; K1.2's `MetricDef` |
| 2.5.12, 4 step 6, C-164, the second pass's build plan | the month and year words are the built `DateTemplate.monthLongYear = "MMMMy"`, not `monthYearLong = "yMMMM"`; the ruling keeps its id and is now built (K1.1), not left for K2.1 | `Util/Core/DateWords.swift`, `JSFormatTests` ("October 2026"); 04's reconcile ("07 and 00 should take the built name") |
| For 00, "Still pending" | brought up to date: 06 writes `FigureHelpers.goalFigureOpts`, 05 builds `TrackerMetrics`, 04 needs nothing more; 00 §3.16 and 05's `FigureSpec` comments remain | 06 §3.7 and its table; 05 2.13 and its reconcile (`TrackerMetrics(cal:locale:words:)`); K1.1 |

Checked, unchanged: K1.2 builds what 07 names. `UnitSystem`,
`MeasureDimension` (seven cases) and `MeasureUnit` (19 cases, `inch` "in",
`litre` "L", `flOz` "fl oz", `celsius` "°C", `fahrenheit` "°F", `kmh`
"km/h") are in `Model/Enums.swift` (C-157); `MetricDef` has
`basisRaw`, `aggregationRaw` and `periodRaw`; `MetricBasis`,
`MetricAggregation` and `MetricPeriod` are 01's; `FieldDef.dimension`,
`.dimensionRaw` and `unitOverride: String?` (C-113);
`RollupDef.dimension`; `TrackerValue.dimension`, `unitOverride`,
`metrics`; `ChallengeTemplate.dimension`. `Scale.pow10` is internal to
TrackerKit, which 07's files are in. 21's `IntentUnit` has `MeasureUnit`'s
19 cases, names and raw values, so `MeasureUnit(rawValue:)` maps it; 22
cites 07 by its JS names (`measureOf`, `measureFor`, `unitWords`,
`recogniseUnit`, `displayToStoredNumber`), all present. Still not
verified: no Swift of 07's own API (K2.1a and K2.4a are not built).

### For 00 and the README

**New Swift files (00 §4.1, §4.6, §1.1's tree gains `Util/Measure/`):**

| Canonical path | Contents | Owner | Suite |
|---|---|---|---|
| `Util/Measure/Units.swift` | extensions of 01's `UnitSystem`, `MeasureDimension` and `MeasureUnit` (their members, C-157), `SportUnits`, `RecognisedUnit`, `UnitsViewer`, `Units` (tables, systems, `deviceSystem`, conversions, printing, pace and speed, `measureFields`, `pickedUnit`, `recogniseUnit`) | 07 | `UnitsTests`, `UnitsParityTests` |
| `Util/Measure/Measure.swift` | `Measure`, `FigureHolder`, `FieldRef`, `FigureOpts`, `extension Units` (`measureOf`, `measureOfSpec`, `displayUnit`, `storedToDisplay`, `displayToStored`, `storedToBase`, `formatMeasure`, `formatStoredMeasure`, `baseToStored`) | 07 | `UnitsTests` |
| `Util/Measure/Figures.swift` | `Figures` | 07 | `FiguresTests` |
| `Util/Measure/FigureHelpers.swift` | `FigureHelpers`, `MeasuredChange`, `FigureSeed`, `FigureItemFields` | 07 | `FigureHelpersTests` |
| `Util/Measure/MeasureRecord.swift` | `MeasureRecord` | 07 | `MeasureRecordTests` |

Tests in `Tests/TrackerKitTests/Util/Measure/`. 00 §3.16 gains the
single-owner types `UnitsViewer`, `Measure`, `FigureHolder`, `FigureOpts`
(owner 07), and lists `MeasureDimension`, `MeasureUnit` and `UnitSystem` as
declared by 01 (`Model/Enums.swift`) and extended by 07
(`Util/Measure/Units.swift`), as 01's C-109 and C-157 say.

**Renames (00 §5):** none (a new spec). Name map for readers of the JS:
`DIMENSIONS` → `MeasureDimension`, `UNITS` → `MeasureUnit` (`in` → `.inch`,
`L` → `.litre`, `fl oz` → `.flOz`, `°C` → `.celsius`, `°F` → `.fahrenheit`,
`km/h` → `.kmh`), `SYSTEMS` → `UnitSystem.allCases`, `SYSTEM_WORDS` →
`UnitSystem.words`, `DIMENSION_ORDER` → `MeasureDimension.pickerOrder`, the
viewer registry → `UnitsViewer`, the `opts` bag → `FigureOpts`, a figures
`tracker` → `FigureHolder`.

**Proposed rulings:**

- **C-156 The units viewer is a parameter, owned by the store.** The JS
  registry (`setUnitsViewer`, filled by `trackerStore.set()` before listeners)
  becomes `UnitsViewer { system, did }`, passed as `viewer:` with no default
  to every Swift function whose JS falls back to the registry, like `locale:`
  under C-31. 02's `TrackerStore` exposes `var unitsViewer: UnitsViewer`
  (computed from `preferences.units`, `did` and `clock.locale`, so
  Observation re-renders on a Units change) and refreshes on
  `NSLocale.currentLocaleDidChangeNotification`. Ripple: every Swift port in
  04, 05, 06, 08, 09 and the second half whose JS calls these modules without
  an explicit `system`/`owner` gains a `viewer:` parameter on the path that
  reaches them; screens (10 to 13) pass `store.unitsViewer`; 21's intents and
  widget snapshot format figures with the store's viewer and the snapshot is
  rewritten when `unitsViewer` changes. Reason: a module-level `Mutex`
  would be legal under §6.2 but shared across parallel Swift Testing suites,
  and the JS itself treats the registry as only a default.
- **C-157 Enum names and homes.** `MeasureDimension`, `MeasureUnit`,
  `UnitSystem` (never `Dimension`/`Unit`, Foundation classes). 01 declares
  them once, cases and raw values only, in `Model/Enums.swift` (01's
  C-109, with this spec's case names: `inch`, `litre`, `flOz`,
  `celsius`, `fahrenheit`, `kmh`); 07 adds every member (`words`, `label`,
  `base`, `scale`, `pickerOrder`, `unit(_:)`, `units`, `counterpart`,
  `system`, `decimals`, `step`, `factor`, `toBase`, `fromBase`) in
  extensions in `Util/Measure/Units.swift` and never declares them again.
- **C-158 The device default reads the Region setting.**
  `Units.deviceSystem(locale:)`: `locale.region?.identifier` against
  `IMPERIAL_REGIONS` (US, LR, MM, PR, GU, VI, AS, MP, UM), else
  `defaultSystem(identifier: locale.identifier)` (the JS algorithm on the
  tag), with `locale` from `StoreClock.locale`. Never
  `Locale.measurementSystem` (not one to one with the table: MM, PR, GU, VI,
  AS, MP and UM differ). Differs from the web only where a region extension
  (`rg`) is set: iOS follows the Region, the web the language tag.
- **C-159 Figures print with JS rounding**, in the reader's signs since 26
  December 2026 (00 C-274; en-US before). Every figure in 07
  goes through 06 `JSLocaleNumber`, in `viewer.locale`; 06's implementation must expand values at or past 1e21
  (`"1,000,000,000,000,000,000,000"`), and 01's `jsToFixed` must return
  `jsNumberString(x)` for |x| ≥ 1e21 as JS `toFixed` does (`"1e+21"`).
- **C-160 Feed items carry the figure fields.** 06's `FeedItem` gains
  `dimension`, `unitOverride`, `entryMode`, `sport` (when 06 lacks them) and a
  computed `figureFields: FigureItemFields` (`tracker`, `trackerUri`, `uri`,
  `inputMethod`, `unit`, `scale`, `dimension`, `unitOverride`, `fieldSchema`
  as raw field objects, `entryMode`, `sport`) for
  `FigureHelpers.itemTracker`, so 07 does not import 06.
- **C-161 No Foundation measurement types for tracker figures.**
  `Measurement`, `UnitLength`/`UnitMass`/…, `MeasurementFormatter` and
  `NumberFormatter` are not used for stored or printed figures (their factors
  and rounding differ from the web's). Health (20, 25) reads a quantity in the
  dimension's base `HKUnit` (`.meter()`, `.gram()`,
  `.literUnit(with: .milli)`, `.degreeCelsius()`,
  `.meter().unitDivided(by: .second())`) and stores it with
  `Units.baseToStored`; Siri and App Intents (21) and the on-device parser
  (22) take a typed amount in the viewer's unit and store it with
  `Figures.displayToStoredNumber`, and speak or show it with
  `Figures.measuredFigure`.

**Owner question:**

- **I-66 Honour iOS's Measurement System setting?** iOS has a
  Measurement System setting (Metric, US, UK) separate from the Region. The
  web cannot see it and reads the region table. Options: (a) the region table
  only (C-158), the web's behaviour; (b) `Locale.measurementSystem`,
  `.us` → imperial, else metric (follows the setting, but Myanmar and the US
  territories then read differently from the web); (c) the setting when it
  differs from the region's default, else the table. Default: (a). The
  account's Units setting overrides all three either way.

**Build plan (README Phase 2):** a new item **K2.1a Units and figures (07,
first half)**: `Util/Measure/Units.swift`, `Measure.swift`, `Figures.swift`,
`FigureHelpers.swift`, `MeasureRecord.swift` with 07 §5.1 to §5.4, including
`UnitsParityTests`. After K1.1 (`JSText`, `JSLocaleNumber`), K1.2 (`JSONValue`,
`LexEnum`, `jsNumber`, and 01's `UnitSystem`, `MeasureDimension` and
`MeasureUnit` in `Model/Enums.swift`, which `Units.swift` extends), K1.3 (`Scale`, `SpaceURI`) and K2.1 (04's
`clockText`); before K2.2, whose goal engine, goal words, goal form and
readings call it. K2.4a (below) follows it.

**Second pass: new Swift files (00 §4.1, §4.6):**

| Canonical path | Contents | Owner | Suite |
|---|---|---|---|
| `Util/Measure/TrackerMetrics.swift` | `TrackerMetrics` (the vocabulary statics, offers, problems, kinds, `metricTargetScale`, windows, targets, `parsePace`, `paceText`, `metricGoalOf`, `deriveMetric`, `deriveMetrics`, options, names, keys, `newMetric`, `cleanMetrics`), `MetricKind`, `MetricProblemCode`, `MetricProblem`, `MetricWindow`, `LiveSession`, `MetricBar`, `DerivedMetric`, `MetricBasisOption`, `MetricTargetSpec`, `MetricGoal`, `MetricChoice` | 07 | `TrackerMetricsTests` |
| `Util/Measure/MetricForm.swift` | `MetricForm` (the section, Add, move, remove and restore, editing, the target row, row words, the privacy line, `metricsOnInputSwitch`), `MetricTargetDirection`, `MetricTargetRow`, `AddedMetric`, `RemovedMetric`, `MetricRemoval`, `MetricChange` | 07 | `MetricFormTests` |

Tests in `Tests/TrackerKitTests/Util/Measure/`. 00 §3.16 gains the
single-owner types `DerivedMetric`, `LiveSession`, `MetricKind`,
`MetricBasisOption`, `MetricTargetSpec` (owner 07); a metric itself stays
01's `MetricDef`.

**Second pass: renames (00 §5):** none (new code). Name map for readers of
the JS: `MAX_METRICS` → `TrackerMetrics.maxMetrics`, `METRIC_BASES` →
`.bases`, `METRIC_AGGREGATIONS` → `.aggregations`, `METRIC_PERIODS` →
`.periods`,
`METRIC_SUBSTRATES` → `.substrates`, `BASES_FOR` → `.basesFor`,
`PERIOD_WORDS` → `.periodWords`, `PERIOD_OPTIONS` → `.periodOptions`,
`AGGREGATION_OPTIONS` → `.aggregationOptions`, `IMPLIED_AGGREGATION` →
`.impliedAggregation`, `SERIES_LENGTH` → `.seriesLength`, `RATIO_SCALE` →
`.ratioScale`; a metric object → `MetricDef`; `opts.live` →
`LiveSession`; `metricOptions`' element → `MetricBasisOption`;
`metricTargetSpec`'s result → `MetricTargetSpec`; `targetOf`'s result →
`MetricTargetRow`; `METRIC_LABEL_MAX` → `MetricForm.labelMax`;
`METRIC_PRIVATE_NOTE` → `MetricForm.privateNote`; `editMetric`'s patch
object → `MetricChange`.

**Second pass: proposed rulings:**

- **C-162 Metrics files and type names.** The two files are
  `Util/Measure/TrackerMetrics.swift` and `Util/Measure/MetricForm.swift`,
  beside the first half (frozen together, rule 11). A metric is 01's
  `MetricDef` everywhere (the record, 05's draft, every argument and
  result here), never a second struct. `DerivedMetric` and `LiveSession`
  are 07's, under the names 05 `TrackerPage.metricTiles` already uses.
  `metricOptions`' element is `MetricBasisOption`, because 05
  `ConnectionForm` has a `MetricOption`; `targetOf`'s result is
  `MetricTargetRow`, because 06 `GroupsDraft` has a `MetricTarget`. The
  other new names (`MetricKind`, `MetricProblemCode`, `MetricProblem`,
  `MetricWindow`, `MetricBar`, `MetricTargetSpec`, `MetricGoal`,
  `MetricChoice`, `MetricTargetDirection`, `AddedMetric`,
  `RemovedMetric`, `MetricRemoval`, `MetricChange`) appear in no other spec.
- **C-163 `TrackerMetrics` holds a calendar, a locale and date words;
  the units viewer is per call.** Like 04 `Readings`, `TrackerMetrics(cal:
  locale: words:)` is built from the store's `StoreClock` (calendar,
  locale) and 04 `DateWords`, because counts, plain ratios, free-text
  figures, durations and the series' labels print in the device locale
  (fact 21). The statics (vocabulary, offers, problems, kinds, scales,
  target conversions, options, names, keys, `cleanMetrics`) need neither.
  Every function that reaches 07's first half takes `viewer: UnitsViewer`
  with no default (C-156), and `now:` has no default (C-31). Ripple:
  05 `TrackerPage.metricTiles`, `BoardTiles.metricLines` and whatever else
  calls `deriveMetric(s)` take or build a `TrackerMetrics` from the same
  clock and words they use for 04's `Readings`.
- **C-164 04 adds a month-and-year template.** The series' `long`
  for a month or all time is JS `toLocaleDateString(undefined, { month:
  'long', year: 'numeric' })` ("October 2026"). 04's `DateTemplate` gains
  `monthLongYear = "MMMMy"` (built in K1.1, pinned "October 2026" by
  `JSFormatTests`; this ruling first named it `monthYearLong = "yMMMM"`);
  `TrackerMetrics` prints it through `DateWords.string(_:_:)`.
- **C-165 `MetricForm` takes `system:`, not a viewer.** Every figure
  in the editor is the owner's, so the JS calls the core with `{ system,
  owner: true }`. Swift: each `MetricForm` function that prints or converts
  takes `system: UnitSystem` with no default, builds `FigureOpts(system:
  system, owner: true)` and `UnitsViewer(system: system, did: nil)` (with
  `owner` set the DID is never read). `addMetric` alone takes `viewer:`, for
  05 `TrackerPage.figureSpec`. 12's Metrics editor passes
  `store.unitsViewer.system`.
- **C-166 05's draft holds `MetricDef`s.** 05 `TrackerDraft.metrics`
  becomes `[MetricDef]?` (nil = the key absent, as now), replacing
  `[JSONObject]?` ("typed once 07 names its row type"). The JS identity
  checks (`editMetric` returning the same object) become `==` in 12's
  editor.

**Second pass: owner questions:** none new (I-66 stands; the next
number is I-67).

**Second pass: build plan (README Phase 2):** a new item **K2.4a Metrics on
a tracker (07, second half)**: `Util/Measure/TrackerMetrics.swift` with 07
§5.5 (`TrackerMetricsTests`), in 04's wave 4 together with K2.2's
`Readings`, `ProjectModel`, `ProjectSteps`, `Completions` and 08's
`FieldPrivacy` (their JS imports one another in a ring); after K2.1a, K2.4's
`DatasetSchema`, 09's `workout` (moving time, pace distance, the sports) and
05's `Connections.unitFor`; before K2.5, whose `TrackerDraft.buildFields`
calls `cleanMetrics`. Then `Util/Measure/MetricForm.swift` with 07 §5.6
(`MetricFormTests`), after `TrackerMetrics.swift`, 08's `FieldPrivacy`, 06's
`JSText.clampText` and 05's `TrackerPage.figureSpec` and `repeatsFigure`;
12's Metrics editor is its only screen. C-164's template is built
(K1.1).

**Adversarial pass (2026-12-17): cross-spec names for reconciliation.**
No new ruling (the next is C-167) and no new owner question (the
next is I-67).

- 06's challenge paragraph (`groups.js`' private `measure(v)`) calls
  `Figures.goalFigureOpts`; it is `FigureHelpers.goalFigureOpts` (JS
  `figureHelpers.js`, which `groups.js` imports). 06 renames it.
- 05's notes on `TrackerPage` and its part 2 "Not verified" name
  `MetricBasis`, `MetricAggregation` and `MetricPeriod` as 07's; they are
  01's (`Model/Enums.swift`), which 07 uses as declared. `DerivedMetric`
  and `LiveSession` are 07's under the names 05 assumed, so 05 renames
  nothing.
- 02's `TrackerMetrics.isBrokenMetric` ("provisional name") is the name 07
  declares.
- Pending, not drift: 04's `DateTemplate` has no `monthYearLong` yet
  (C-164); 00 §3.16 lists none of 07's types yet; 05's
  `TrackerPage.metricTiles` builds no `TrackerMetrics` yet (C-163).
- Basenames: the seven files under `Util/Measure/` collide with no
  basename in 00 §4.1 or in any path specs 01 to 25 propose (08 and 09
  included), and no type 07 declares is declared by another spec.

**Added by the reconcile:**

- **New files for 00 §4:** none. **Renames for 00 §5:** none. **Pitfalls
  for 00 §6.4:** none new.
- **C-161 (changed: it takes in 21's C-218).** Add to it: a
  unit an intent or the on-device parser receives (21's `IntentUnit`, a
  `Measurement`'s unit, a word said or typed) is mapped to a 07 unit id
  by identity (`MeasureUnit(rawValue:)`, `Units.recogniseUnit`), and the
  figure is converted by 07 alone (`Figures.displayToStoredNumber`, or
  `Units.displayToStored(.double(x), measure, FigureOpts(unit: u),
  viewer:)` with the unit forced). 21's C-218 then cites this one.
- **C-156** stands: its refresh on the locale notification is 02's
  `localeChanged()` (C-122), and an account change needs nothing of
  07, since 02's rebind changes the computed viewer's inputs (2.1.4).
- **C-164 (changed: the built name).** 04's template is
  `DateTemplate.monthLongYear = "MMMMy"`, built in K1.1 and pinned
  "October 2026" by `JSFormatTests`, not `monthYearLong = "yMMMM"`; 04
  follows the build, and 00 takes the built name.
- No new C-new or I-new (the next stay C-167 and I-67).
- **Still pending in other specs.** Of the adversarial pass's list, 06
  now writes `FigureHelpers.goalFigureOpts`, 05's `TrackerPage` and
  `BoardTiles` build `TrackerMetrics(cal:locale:words:)` (C-163),
  and 04's template is built (C-164), so these remain: 00 §3.16's
  rows for `UnitsViewer`, `Measure`, `FigureHolder` and `FigureOpts`
  and for `DerivedMetric`, `LiveSession`, `MetricKind`,
  `MetricBasisOption` and `MetricTargetSpec` (the two passes' For 00).
  05's `FigureSpec` code comments now mark `MetricBasis`,
  `MetricAggregation` and `MetricPeriod` 01's (checked by the fold).
  New: 21 placed `MeasureUnit` in "07 `Util/Measure/Units.swift`" (it
  is 01's `Model/Enums.swift`, extended there) and called
  `Units.displayToStored(value, measure, unit:)`; the fold corrected
  both in 21 (`IntentLogging.resolveNumber` takes the unit id as a
  `String?`, so its call is `Units.displayToStored(.double(value),
  measure, FigureOpts(unit: unit.flatMap(MeasureUnit.init(rawValue:))),
  viewer:)`).
- **Build plan (README):** K2.1a and K2.4a as the passes above give them,
  but for K2.4a's last sentence: C-164's template is built (K1.1),
  not left for K2.1.

### Build (2026-12-17: TrackerKit K2.1a, what the build found)

K2.1a built 4's steps 1 to 5 (`Util/Measure/`: `Units.swift`,
`Measure.swift`, `Figures.swift`, `FigureHelpers.swift`,
`MeasureRecord.swift`), with `UnitsTests`, `UnitsParityTests`,
`FiguresTests`, `FigureHelpersTests` and `MeasureRecordTests` (43 tests
in 5 suites; the package at 480 in 45), and its verify ran a
differential harness of 501,691 cases over 54 functions against Node 22.
Each section below now says what was built and why.

| Section | Change | Rests on |
|---|---|---|
| 2.1.4 | Build (2026-12-17): `deviceSystem(locale:)` reads a region, when there is one, against the table (imperial when listed, else metric) and only a locale with no region reads `defaultSystem` (the other reading made `en_US@rg=gbzzzz` imperial); `defaultSystem(identifier:)` as `Intl.Locale` reads a tag: `LocaleTag.parse`'s validity, the canonical region aliases and the 582/PC rule, the 13 deprecated language codes that change the system, the fallback scan only for a refused tag, and the likely subtags Foundation lacks (aes, kro, nxk, stu, pli-Mymr) | `Units.swift`, `UnitsTests.defaultSystems`; C-158; Node |
| 2.3 | Build (2026-12-17): `typedToStored`'s seeds are `Number.isInteger`, a seed past `Int` still counts and a match gives nil; `storedDelta` subtracts as `Double`, nil past `Int`; a stored figure is `Int?` (nil past 2^63 or NaN, −0 is 0) | `FigureHelpers.swift`, `FigureHelpersTests`; the verify's harness |
| 3.4 | Build (2026-12-17): the two `statusFigureOpts` overloads that take 04's `GoalStatus` land with K2.2, one line each over the internal `(type, unit)` form K2.1a built and checked (20,856 cases) | `FigureHelpers.swift`; README K2.2 |
| 4 | Build (2026-12-17): steps 1 to 5 built, but step 4's `GoalStatus` overloads (K2.2) | the build |
| 5.1.8 | Build (2026-12-17): the `formatSpeed` row with `unit: "mph"` is JS only (the Swift `formatSpeed` has no `unit`) | `UnitsTests` |
| 5.1.11 | Build (2026-12-17): the Node rows `UnitsTests.defaultSystems` adds (canonical regions, refused tags scanned, the deprecated codes, 582 and PC) | `UnitsTests`; Node |

### Update (2026-12-17: web 7ad3c23, #177's rest and #176)

`git diff 2ac5180 7ad3c23e` over the six modules in scope (`units.js`,
`figures.js`, `figureHelpers.js`, `measureRecord.js`,
`trackerMetrics.js`, `metricForm.js`), the parity copies
(`mcp/src/units.js`, `jetstream-consumer/src/collections.js`,
`sql/025_units.sql`) and the `#metric` defs is empty. #177 changed one
file this spec reads for its semantics, `hooks/useConnectionEditor.js`:
connecting a measured amount moves its goal's checkpoints too (through
04 `goalPace.mapGoalFigures`), and a free amount connected at another
precision moves its goal and its value metrics' targets. #176 (P10)
changes nothing here. #177's `trackerPage.js#repeatsFigure` now compares
a total's field as it did a column's; `metricForm.addMetric` reads it
over `figureSpec`, which never gives a total (`basis: 'rollup'` comes
only from `planFigureSpec`, which `metricForm` doesn't read), so Add a
metric is unchanged. Vectors: Node 22, `TZ=Europe/London`, en-GB for
the device, the hook driven whole by the session's
`s09p10/0607w/connect.mjs` with check-tracker-models' own mini React and
store stubs (its group "hooks · useConnectionEditor", line 2072, covers
the measured branch's goal and metrics; no bench covers the checkpoints
or the free branch; check-goal-pace line 363 covers `rescaleGoal`).

| Section | Change | Rests on |
|---|---|---|
| Header | Update (2026-12-17, web `7ad3c23`): the file follows `7ad3c23`; none of its files changed; the connection editor's reads named (`mapGoalFigures`, `rescaleGoal`) | `git diff 2ac5180 7ad3c23e` |
| 0, fact 23 | Update (2026-12-17, web `7ad3c23`): connecting an amount when the connection writes a new shape: a measured one moves the goal's figures and checkpoints (04 `goalPace.mapGoalFigures`), its value metrics' finite targets, the quick picks and the bounds by `read`; a free one at another precision moves its goal (05 `trackerForm.rescaleGoal`) and its value metrics' set targets, not its quick picks or bounds; `fields.goal` and `fields.metrics`; vectors | `useConnectionEditor.js` at `7ad3c23`; `connect.mjs`; 12 §10.9 |
| Verification log, the second pass | Update (2026-12-17, web `7ad3c23`): its "Checked and unchanged" line says the editor re-wrote only a measured amount's targets at `ddecb23` | fact 23 |
| 0, fact 23 | Update (2026-12-17, web `7ad3c23`), checked again: `fields.goal` and `fields.metrics` as the hook writes them (the goal whenever it has a type and is not a count, a streak's as an unchanged copy; the metrics on the targets each branch reads; `null` with no new shape), where it said "neither key when nothing moved"; the owner's unit is their pin, else their system | `useConnectionEditor.js` at `7ad3c23`; `0607v/conn.mjs` |
| 3.2 | Critic (2026-12-18): `Units`' internal helpers named, as built: `isNullish`, `jsSame` and `isString` are Swift `internal`, never `private`, because this spec's `Figures`, `FigureHelpers` and `MeasureRecord` and 04's `Analytics` and `GameAnalytics` (04 §4, step 7) read them; what `jsSame` and `isString` compare | `Units.swift` L622, L632, L644 at `cbf4c1d3` (`static func`, no modifier); the reads of `Units.isNullish`, `isString`, `jsSame` in `Figures.swift`, `FigureHelpers.swift`, `MeasureRecord.swift`, `Analytics.swift`, `GameAnalytics.swift`; the critic's G6 |
| 3.2, 3.3 | Critic (2026-12-18): every internal `Units` static another file reads, as built: 3.2's block adds `hasPrefix` and `trimZeros`, and its note names each reader's helpers, `Measure` (3.3's `extension Units`, in another file) among them, says `hasPrefix` compares UTF-8 bytes and that `UnitsTests` reads `unitWordTable` and `wordToUnit`; 3.3's `extension Units` block adds the internal `didOfUri`, `findByKey` and `unitFor` (`Figures` reads the last two, `UnitsTests` the first). Not read outside their file: `groupNumber`, `dropNegativeZero`, `familyDimension`, `system(named:)`, `forcedUnit` | `Measure.swift` L109 (`extension Units {`), L116, L119, L123 (`hasPrefix`), L130, L153, L155, L161 (`isString`), L273 (`isNullish`), L115, L127, L188 (`didOfUri`, `findByKey`, `unitFor`); `Figures.swift` L214 (`Units.trimZeros`), L29, L34 (`Units.findByKey`), L63, L71, L78, L89, L103, L210 (`Units.unitFor`); `Units.swift` L461, L650 (`static func`, no modifier); `UnitsTests.swift` L464, L784, L786; at `7b52685d`, the `Util/Measure/` files unchanged since `3ecea517`; the critic's H4 |
| 2.1.1, 3.2 | Critic (2026-12-18): the internal members of the two extended enums another file reads, as built: 3.2's `extension MeasureDimension` adds `static func named(_ id: String?) -> MeasureDimension?` and `extension MeasureUnit` adds `var family: String` and `static func named(_ id: String?) -> MeasureUnit?`, each Swift `internal` (C-179's own keys, by the id's exact UTF-8 bytes); a note names their readers (`Measure.measureOfSpec` both `named`s, `MeasureRecord.cleanSpec` `MeasureDimension.named`, `UnitsParityTests` both, `UnitsTests` `family`); 2.1.1 says a unit id resolves through `MeasureUnit.named(_:)`, as every unit or dimension id `Units` looks up does. The extensions' one other non-public member, `kmhFactor`, is `private`; `UnitSystem`'s extension has only the public `words` | `Units.swift` L142, L155, L250 (no modifier), L152 (`private static let kmhFactor`), L324 to L605 (each lookup through `named`); `Measure.swift` L172, L173; `MeasureRecord.swift` L78; `UnitsParityTests.swift` L83, L111; `UnitsTests.swift` L151; `units.js` L59 to L87 (`family`), L175 (`hasOwnProperty`); at `9d9b7be0`, the `Util/Measure/` files unchanged since `3ecea517`; the critic's J2 |
| 1.3 | Update (2026-12-18, K2.2 wave 3): the out-of-scope line says this spec reads `GoalStatus`'s `type` and `unit` and 04 builds `GoalStatus` (`Util/Goals/GoalEngine.swift`) | `GoalEngine.swift` L41 at `8075ecc8` |
| 3.4 | Update (2026-12-18, K2.2 wave 3): the two public `statusFigureOpts` overloads over 04's `GoalStatus?` are built, one line each over the internal `(type: String, unit: String)?` pair, which the block lists; a note says a bare `nil` for `status:` is ambiguous inside TrackerKit and under `@testable import` while both pairs are visible (write `nil as GoalStatus?`, or `nil as (type: String, unit: String)?` for the internal pair, as `FigureHelpersTests` does), and a caller outside the module sees only the public pair | `FigureHelpers.swift` L202, L210 (internal), L217, L222 (public) at `8075ecc8`; `FigureHelpersTests.statusOpts` and `statusOptsOverGoalStatus`; a `swiftc -typecheck` of the two overloads (Swift 6.4.1: "ambiguous use of 's(_:status:)'", clean with `nil as GoalStatus?`); `tk4/final/report.md` item 32; the fold's decision 5 |
| 4 | Update (2026-12-18, K2.2 wave 3): steps 1 to 5 are built, step 4's two `GoalStatus` overloads with 04's goal engine at K2.2 wave 3 (`8075ecc8`); the five suites hold 44 tests (`FigureHelpersTests` 10); "Who waits for this spec" names 04 `goalPace`, whose port calls `FigureHelpers.goalFigureOpts` | the `@Test` counts at `8075ecc8` (`UnitsTests` 22, `UnitsParityTests` 5, `FiguresTests` 5, `FigureHelpersTests` 10, `MeasureRecordTests` 2); `goalPace.js` L38 (`import { goalFigureOpts }`) at `7ad3c23`; `GoalPace.swift` L429 at `8075ecc8` |
| 5.3 | Update (2026-12-18, K2.2 wave 3): three `statusFigureOpts` rows (a limit and a range in `m`; `LIFTS` with `VOL` and with a `weight` goal; a nil and a streak status with `VOL`, `GLASSES`, a nil tracker), two through 04's engine (`RUN` with a limit of 0 reads `"days"` and gives nil; with a sum reach it reads `"m"` and gives empty), and which test runs which pair | Node 22 (`k3fold/f07/js/status.mjs`, `TZ=Europe/London`, `now` 18 October 2026 20:20); `FigureHelpersTests.statusOptsOverGoalStatus` at `8075ecc8` |

Checked: the benches pass on main under London: check-units 719,
check-metrics 1061, check-workouts 672, check-tracker-form 1459,
check-you 62, check-trackers 848, check-tracker-models 1631,
check-goal-pace 405. The fact's figures were printed by the hook: the
measured goal (`20000000` at `m`, 3) becomes 20 with checkpoints 5 and
13 (5 km, 12.5 km), the add pick of 5 km 5 and the bounds 0 to 50;
pinned to mi, 6 and a checkpoint of 3; the free Water (`L`, scale 1;
goal 155, start 12, checkpoints 55 dated and named, and 105) connected
as a count at scale 0 becomes 16, 1, 6 and 11, its "Most in a day"
target 25 becomes 3, Days logged's 20 and How `count`'s 12 stay, the
quick picks and bounds are not in the patch; at scale 2 from 1 the goal
is 1550, 120, 550 and 1050 and the target 250; from 2 to 0, 1234 and
1235 become 12. No Swift was compiled. A second pass drove the hook
again with the same stubs (the session's `s09p10/0607v/conn.mjs`):
all ten cases, the eight above and two more, gave the same figures (0
differed), and two of them show the `fields` rule the fact had not
stated: a measured amount's streak goal is written and rides
`fields.goal` with no figure moved, and a free amount's "Most in a
day" target of `'abc'` is written as 0 and rides `fields.metrics`.

### For 00 and the README

- **New files and suites:** none. The connection editor is 12's (its
  TrackerKit state, `ConnectionEditorState`, 12 §13), so its vectors are
  12 §10.9's; 07 states the rule its metric targets follow.
- **Rulings:** none proposed.
- **Build plan:** none for 07. The README's S0.9 line for 07 and 12
  §10.9 is carried here (fact 23) and in 12 §10.9; its "`repeatsFigure`'s
  total clause where `MetricForm` reads it" changes nothing in
  `MetricForm` (above), and 05 §2.5.10 carries the clause.

## Update log (2026-12-26: the web's faults, mended in both)

`../web-faults.md` §2 has each. Here: fact 23 (a free amount connected at another
precision moves its quick picks and entry bounds too, where the notes above
say they are not in the patch). The web reads a unit's name, a metric's
targets and a column's settings by their own keys now, as here (C-179). The
second round: `storedZero` and `pickReading` (§2.3), for a quick pick that adds
to a temperature, and a target's unit beside a 1 where a source is counted
(`MetricRow`'s stepper: `1 post`).

## Update log (2026-12-26: the web's last round)

`../web-faults.md` §2; 00 C-274. Here: a figure prints in its reader's signs
(facts 3 and 21, §2.1.7, §2.3, §2.5.8, §3.2: `UnitsViewer.locale` and
`forOthers`; `groupNumber`, `trimZeros` and `dropNegativeZero` are gone), what
rounds to zero never has a minus, `measuredChange`'s `zero` is compared with
what 0 prints as, and a pace takes no locale (§2.1.8): it is a clock. The
vectors stand: they are en-US, the default. Suite: `ReaderSignsTests`.
