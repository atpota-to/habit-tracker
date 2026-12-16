# iOS port spec 07: utils-units-metrics (units, figures, measured records, metrics on a tracker)

Scope of this file, every one read in full at `ddecb23`:

- `src/utils/`: `units.js`, `figures.js`, `figureHelpers.js`,
  `measureRecord.js` (sections 1.1 to 1.4, 2.1 to 2.4, 3.2 to 3.5 and 5.1 to
  5.4).
- `trackerMetrics.js` and `metricForm.js` are this spec's second half
  (sections 1.5 to 1.6, 2.5 to 2.6, 3.6 to 3.7 and 5.5 to 5.6), written by the
  next pass, which extends this list, section 0, the table in 3.1 and section 4.
- The benches that assert them: `scripts/check-units.mjs` (in full, 719
  checks); the groups of `scripts/check-trackers.mjs` over these modules
  ("figureHelpers: measuredOf and measuredChange", "figureHelpers: feed items,
  goal figures, typed figures", "a measured Run: readings, the page, goals and
  words"); the `cleanMeasure` group of `scripts/check-you.mjs`.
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

Target: `ios/Packages/TrackerKit` (SwiftPM, Swift 6 language mode, strict
concurrency; builds and tests on Linux with Foundation / FoundationNetworking /
Observation only). **Everything in this file belongs in TrackerKit.** Nothing
here needs SwiftUI, UIKit or HealthKit, and nothing uses Foundation's
`Measurement`, `UnitLength` or `MeasurementFormatter` (C-new-07-6). All of it
is pure: no store, no network, no clock. The one piece of JS module state, the
units viewer registry, becomes an explicit `UnitsViewer` parameter
(C-new-07-1).

This spec builds on:

- `00-conventions.md` (§3.1 `JSONValue`/`JSONObject`, §3.3 `RepoRecord`, §3.8
  `StoreClock.locale`, §6.2 no global mutable state, C-31 parameters without
  defaults).
- `01-model.md`: `JSONValue`, `RepoRecord` (`TrackerRef`), `LexEnum`,
  `Substrate`, `Scale.clamp` / `Scale.pow10`, `toStored`, `fromStored`,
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

Every expected value quoted in section 5 was produced by running the JS under
`TZ=Europe/London` with Node 22 (default locale `en-US`) unless a row says
otherwise; each group names the bench or the throwaway script that produced
it.

---

## 0. The facts a builder must not get wrong

Facts 1 to 12 cover units, figures, the figure helpers and measured records;
the metrics facts follow them.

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
   °F), so stored integers would drift from the web's (C-new-07-6).
3. **Figures print in en-US, whatever the device locale.** Every number in
   this scope goes through `toLocaleString('en-US', { minimumFractionDigits:
   d, maximumFractionDigits: d })`: thousands grouped with `,`, the shortest
   decimal rounded half away from zero (1005 m reads "1.01 km", although
   `(1.005).toFixed(2)` is "1.00"). Use 06 `JSLocaleNumber.fixed` with a
   fixed `Locale(identifier: "en_US")`, never `locale:` from the clock
   (C-new-07-4). A negative that rounds to zero loses its sign in
   `formatNumberIn` ("0.0 °C") but keeps it in `displayNumberText`'s
   free-text path ("-0.0").
4. **Whose unit (D-25).** The owner reads and types in their pin
   (`unitOverride`); everyone else reads the pin itself when it is a unit of
   their own system, else its counterpart; with no pin, the system's unit. The
   owner is `measure.ownerDid == viewer.did` unless the caller passes `owner`.
   A record's owner is its URI's author: a public URI's authority, a space
   record's DID after the skey (never the space's authority). A workout's
   swim or row distance reads metres or yards by the reader's system (D-28).
5. **The viewer is a parameter.** The JS keeps a module registry
   (`setUnitsViewer`, filled by the store's `set()` before listeners run);
   Swift passes `viewer: UnitsViewer` with no default (C-new-07-1), from 02's
   `TrackerStore.unitsViewer`. Its system is `preferences.units` when it is
   `metric` or `imperial`, else the device's region: imperial for US, LR, MM,
   PR, GU, VI, AS, MP and UM, metric everywhere else. iOS reads the region
   from `Locale.region` (C-new-07-3), never `Locale.measurementSystem`, which
   is not one to one with that table (Myanmar reads the UK system and Puerto
   Rico, Guam, the Virgin Islands, American Samoa, the Northern Marianas and
   the Minor Outlying Islands read metric).
6. **Only an amount or a number column measures, and the two gates differ on
   purpose.** `measureOf` measures a number tracker whose `inputMethod` is
   falsy or `value` and whose `connection` is falsy, a dataset column whose
   `type` is falsy or `number`, and any rollup with a known dimension.
   `cleanMeasure` keeps a measure only where `inputMethod` is `null`/absent or
   `value` (so `""` drops it) and `connection` is falsy. Keep both tests as
   written.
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

Private but load-bearing: `lin(factor)`, the viewer object `{ system, did }`,
`deviceLocale()` (`navigator.language`, else `Intl.DateTimeFormat()`'s
resolved locale, else `'en-GB'`), `IMPERIAL_REGIONS`, `didOfUri(uri)`,
`groupNumber(n, decimals)`, `UNIT_WORDS`, `WORD_TO_UNIT`, `FAMILY_DIMENSION`.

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

Private but load-bearing: `valueOf(t)`, `finite(x)`.

Out-of-scope deps: `scale.fromStored`, `scale.toStored` (01); 04
`GoalStatus`'s `type` and `unit` (read, not built).

### 1.4 `measureRecord.js`

| Export | Signature | Purpose |
|---|---|---|
| `cleanMeasure` | `(substrate, value) → value` | a tracker record's value with `dimension`/`unitOverride` kept only where they measure; the same object when nothing changes |

Private but load-bearing: `isObject`, `withoutMeasure(spec)`,
`cleanSpec(spec, allowed)`, `cleanRollup(r)`, `mapSame(list, fn)`,
`numberColumn(f)`, `amount(v)`.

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
- A unit id argument is `String?` resolved with `MeasureUnit(rawValue:)`. The
  JS looks it up as an object key (`UNITS[unitId]`); no reachable id is an
  `Object.prototype` name, so own-key lookup is the intended behaviour.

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
  new system), and so do `initTrackers` and the sign-out reset.
  `syncUnitsViewer` sets `{ system: systemFromPreference(preferences.units),
  did: did || null }` when `pref|did` changed. Signed out (a public page) the
  DID is null and the system is the device's. `PreferencesSync.jsx` does not
  touch units.
- **Swift (C-new-07-1).** No registry. `UnitsViewer { system: UnitSystem; did:
  String? }` is a value; 02's `TrackerStore` exposes `var unitsViewer:
  UnitsViewer { UnitsViewer(system: Units.systemFromPreference(preferences
  units raw, locale: clock.locale), did: did) }`, an `@Observable`-tracked
  computed property, so a view reading it re-renders when the Units setting
  or the account changes. The store also re-reads it when
  `NSLocale.currentLocaleDidChangeNotification` fires (the JS reads the
  device locale on every call). Every function that falls back to the
  registry takes `viewer:` (or `system:`) without a default.
- **The device's region on iOS (C-new-07-3).** The web reads
  `navigator.language`; iOS reads the Region setting:
  `deviceSystem(locale:)` = `locale.region?.identifier` in the table, else
  `defaultSystem(identifier: locale.identifier)`. `Locale.region` honours the
  `rg` extension (`en_GB@rg=uszzzz` reads imperial) where the web's
  `Intl.Locale.region` ignores it (`en-GB-u-rg-uszzzz` reads metric through
  `defaultSystem`). Never `Locale.measurementSystem`: on Linux Foundation
  `my_MM` reports `uksystem` and `es_PR`, `en_GU`, `en_VI`, `en_AS`, `en_MP`
  and `en_UM` report `metric` (all imperial in the table), and it also follows
  the iOS Measurement System setting, which the web cannot see (I-new-07-1).
- **`defaultSystem(identifier:)` in Swift.** `tag` = 06 `JSText.trim`; empty →
  metric. Region: `Locale.Language(identifier: tag).region`, else the region
  of `Locale.Language(identifier: tag).maximalIdentifier` (likely subtags:
  `en` → `en-Latn-US`, `my` → `my-Mymr-MM`, `und` → `en-Latn-US`, `zh-Hant` →
  `zh-Hant-TW`), else the JS fallback scan: the first `-` or `_` followed by
  two ASCII letters followed by the end or a character outside
  `[A-Za-z0-9_]`. Uppercase it and look it up. This reproduces all 32 JS
  vectors of 5.1.11 (checked with swiftc 6.4.1 on Linux).
- `resolveSystem(pref, identifier:)` and `systemFromPreference(pref,
  locale:)` take the raw preference string (`preferences.units` is a
  knownValues string; anything else, `nil` included, falls through).

#### 2.1.5 A measure: `measureOf`, `measureOfSpec`, the owner

```
didOfUri(uri):
  s = String(uri || ''); !s.startsWith('at://') → null
  isSpaceUri(s) → author = parseSpaceUri(s)?.did || ''; author.startsWith('did:') ? author : null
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
groupNumber(n, d) = Number(n).toLocaleString('en-US', { minimumFractionDigits: d, maximumFractionDigits: d })
formatNumberIn(realDisplay, unitId, { trim = false } = {}):
  n = Number(realDisplay); realDisplay == null || !isFinite(n) → ''
  s = groupNumber(n, decimalsFor(unitId))
  trim && s.includes('.') → s = s.replace(/\.?0+$/, '')
  /^-0(\.0+)?$/.test(s) → s = s.slice(1)
  s
formatMeasure(realBase, measure, opts = {}):
  !measure || realBase == null || !isFinite(Number(realBase)) → ''
  unit = opts.unit || displayUnit(measure, opts)
  trim = opts.trim != null ? !!opts.trim : !!measure.trim
  s = formatNumberIn(toDisplay(realBase, unit), unit, { trim })
  opts.bare ? s : `${s} ${unit}`
formatStoredMeasure(stored, measure, opts) = formatMeasure(storedToBase(stored, measure), measure, opts)
decimalsFor(u) = UNITS[u]?.decimals ?? 0;  stepFor(u) = UNITS[u]?.step ?? 1;  unitWords(u) = UNITS[u]?.words || u || ''
```

- `groupNumber` is 06 `JSLocaleNumber.fixed(n, digits: d, locale: enUS)`
  with `enUS = Locale(identifier: "en_US")` (C-new-07-4). It must expand
  numbers at or past 1e21 as V8's ICU does: `formatNumberIn(1e21, 'm')` is
  `"1,000,000,000,000,000,000,000"`, not an exponent.
- An unknown unit (a free-text id such as `glasses`) prints at 0 places,
  rounding half away from zero: 5.5 → `"6"`.
- The trim regex runs only when the text has a `.`: `"10.10"` → `"10.1"`,
  `"100.00"` → `"100"`, `"1,000"` untouched. Then a lone `-0`, `-0.0` … loses
  its minus (`-0.004 km` → `"0.00"`, trimmed `"0"`); `-1.5` keeps it
  (`"-1.50"`).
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
- Callers: 09 `workout.paceOf` / `speedOf` / `rowFigure` and the second half's
  ratio metrics.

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
  d = figureDecimals(t, opts); s = n.toLocaleString('en-US', { min/max d })
  opts.trim && s.includes('.') → s = s.replace(/\.?0+$/, '')
  s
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
  prints `"0.00"`. Free text: `en-US` at `figureDecimals` places, trimmed
  when `opts.trim` is true, and **no** minus fix (`-0.01` at one place prints
  `"-0.0"`).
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
  { zero: !/[1-9]/.test(mag), sign: display < 0 ? '−' : '+', text: `${mag} ${figureUnit(t, opts)}`, display }
itemTracker(item):
  item?.tracker?.value → item.tracker
  { uri: item?.trackerUri || item?.uri || null,
    value: { inputMethod: item?.inputMethod || undefined, unit: item?.unit || '', scale: item?.scale || 0,
             dimension: item?.dimension, unitOverride: item?.unitOverride,
             fields: item?.fieldSchema || undefined,
             ...(item?.entryMode === 'workout' ? { entryMode: 'workout', ...(item.sport ? { sport } : {}) } : {}) } }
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
  workout. Never pass the item itself to the figures adapter: its `value` is
  the entry's figure. In Swift the item's fields come from 06's `FeedItem`
  through `FigureItemFields` (C-new-07-5).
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
  must do the same; C-new-07-4).
- **`typedToStored`'s seeds** are `{ stored, display? }`; a seed is skipped
  unless `stored` is a JS integer (`.int`, or a finite `.double` with no
  fraction); `display` defaults when `null` or absent. The first match wins.
- **`storedDelta`** is the difference from zero, so an affine unit adds a
  true step: +1.8 °F is +100 (1 °C at scale 2), +1 °F is +56.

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
  before `cleanFieldPrivacy`). 06 `challenge.joinChallengeByClone` also forces
  the template dimension's `unit`/`scale` on the clone.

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
| `Util/Measure/Units.swift` | `units.js`: tables, systems, conversions, printing, pace and speed, record fields, `recogniseUnit` | `UnitSystem`, `MeasureDimension`, `MeasureUnit`, `SportUnits`, `RecognisedUnit`, `UnitsViewer`, `Units` |
| `Util/Measure/Measure.swift` | `units.js`: `measureOf`, `measureOfSpec`, `displayUnit`, stored and display, `formatMeasure` | `Measure`, `FigureHolder`, `FieldRef`, `FigureOpts`, `extension Units` |
| `Util/Measure/Figures.swift` | `figures.js` | `Figures` |
| `Util/Measure/FigureHelpers.swift` | `figureHelpers.js` | `FigureHelpers`, `MeasuredChange`, `FigureSeed`, `FigureItemFields` |
| `Util/Measure/MeasureRecord.swift` | `measureRecord.js` | `MeasureRecord` |

The second half adds its rows here (`trackerMetrics.js`, `metricForm.js`).

Tests: `Tests/TrackerKitTests/Util/Measure/{UnitsTests, UnitsParityTests,
FiguresTests, FigureHelpersTests, MeasureRecordTests}.swift` with the vectors
of section 5. Every suite builds its viewer explicitly (`UnitsViewer(system:
.metric, did: "did:plc:me")`), so suites run in parallel with no shared state
(the JS benches set and clear a registry between blocks). Number assertions
compare `Double`s parsed from the quoted literals (`Double("3.099999751451523")!`),
never strings, except where a row quotes printed text.

Conventions for every file:

- Value types; `Sendable`; no global mutable state (§6.2). The tables are
  `static let` literals; `WORD_TO_UNIT` is a `static let` dictionary built
  from the word table.
- Enum names avoid Foundation's classes: `MeasureDimension`, never
  `Dimension`; `MeasureUnit`, never `Unit` (C-new-07-2). Raw values are the
  JS ids exactly; `allCases` is the JS key order.
- Where JS falls back to the registry, Swift takes `viewer: UnitsViewer` (for
  the system and the owner) or `system: UnitSystem` (system only), without a
  default. `opts.system` and `opts.owner` still win when given.
- Copy strings are `static let` constants with the exact characters (U+00B0
  in `°C`/`°F`, U+2212 in `measuredChange`'s sign).

### 3.2 `units.js`: tables, systems, conversions, printing

```swift
// Util/Measure/Units.swift

/// SYSTEMS, in order; raw values are `preferences.units`' knownValues.
public enum UnitSystem: String, LexEnum {
    case metric, imperial
    /// SYSTEM_WORDS: "Metric", "Imperial".
    public var words: String { get }
}

/// DIMENSIONS' keys in the JS object's order (= the lexicons' knownValues). Not `Dimension` (Foundation).
public enum MeasureDimension: String, LexEnum {
    case distance, elevation, length, mass, volume, temperature, speed
    /// DIMENSION_ORDER: the Measures picker's order.
    public static let pickerOrder: [MeasureDimension] = [.distance, .mass, .volume, .length, .elevation, .temperature, .speed]
    public var label: String { get }                        // "Distance", …, mass: "Weight"
    public var base: String { get }                         // "m", "m", "m", "g", "ml", "°C", "m/s" (speed's base is no MeasureUnit)
    public var scale: Int { get }                           // 3, 3, 4, 1, 1, 2, 3
    public func unit(_ system: UnitSystem) -> MeasureUnit   // dim.metric / dim.imperial
    public var units: [MeasureUnit] { get }                 // picker order within the dimension
    public func counterpart(_ unit: MeasureUnit) -> MeasureUnit?   // dim.counterpart[unit]
}

/// UNITS' keys in order (= unitOverride's knownValues). Not `Unit` (Foundation).
public enum MeasureUnit: String, LexEnum {
    case km, m, cm, mm, mi, yd, ft
    case inch = "in"
    case kg, g, lb, oz, ml
    case litre = "L"
    case flOz = "fl oz"
    case celsius = "°C", fahrenheit = "°F"
    case kmh = "km/h", mph
    public var system: UnitSystem { get }
    public var decimals: Int { get }
    public var step: Double { get }
    public var words: String { get }                        // "kilometres", …, "degrees Fahrenheit", "miles an hour"
    /// lin(f)'s f; nil for °F. km/h's is the double `1.0 / 3.6`, computed once.
    public var factor: Double? { get }
    public func toBase(_ x: Double) -> Double               // x * f; °F: ((x - 32) * 5) / 9
    public func fromBase(_ x: Double) -> Double             // x / f; °F: (x * 9) / 5 + 32
}

public struct SportUnits: Sendable, Hashable {
    public let metric: MeasureUnit, imperial: MeasureUnit
    public subscript(_ system: UnitSystem) -> MeasureUnit { get }
}

public struct RecognisedUnit: Sendable, Hashable {
    public let dimension: MeasureDimension
    public let unit: MeasureUnit
}

/// Who is reading, and in which system (C-new-07-1): the JS registry as a value. Built by
/// TrackerStore.unitsViewer (02); tests build their own.
public struct UnitsViewer: Sendable, Hashable {
    public var system: UnitSystem      // resolved: preferences.units, else the device's region
    public var did: String?            // the signed-in DID; nil signed out ("" is stored as nil)
    public init(system: UnitSystem, did: String?)
}

public enum Units {
    public static let systems: [UnitSystem]                        // SYSTEMS
    /// SPORT_DISTANCE_UNITS, keyed by the raw sport ("swim", "row"); 09 workout.SPORTS must agree.
    public static let sportDistanceUnits: [String: SportUnits]
    public static let imperialRegions: Set<String>                 // US LR MM PR GU VI AS MP UM
    public static let enUS: Locale                                 // Locale(identifier: "en_US"), the only print locale

    public static func isDimension(_ id: String?) -> Bool
    public static func isUnitOf(_ unit: String?, _ dimension: String?) -> Bool
    public static func unitsForDimension(_ dimension: String?) -> [MeasureUnit]

    // Systems (2.1.4)
    public static func defaultSystem(identifier: String?) -> UnitSystem
    /// Swift only (C-new-07-3): the Region setting, else defaultSystem(identifier:).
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
    public static func formatNumberIn(_ realDisplay: JSONValue?, _ unit: String?, trim: Bool = false) -> String

    // Pace and speed (2.1.8)
    public static func paceUnit(_ system: UnitSystem) -> MeasureUnit
    public static func formatPace(seconds: JSONValue?, metres: JSONValue?, per: MeasureUnit? = nil,
                                  count: Double? = nil, bare: Bool = false, system: UnitSystem) -> String
    public static func formatSpeed(seconds: JSONValue?, metres: JSONValue?, trim: Bool? = nil,
                                   bare: Bool = false, system: UnitSystem) -> String

    // Record fields (2.1.9). The dictionary is the record patch: dimension, unit, scale (.int), unitOverride?.
    public static func measureFields(_ dimension: String?, picked: String?, system: UnitSystem) -> JSONObject?
    public static func pickedUnit(_ spec: JSONObject?, system: UnitSystem) -> MeasureUnit?

    // Typed units (2.1.10)
    public static func recogniseUnit(_ text: String?, hint: String? = nil) -> RecognisedUnit?
}
```

- `formatPace`'s `per` and `formatSpeed`'s missing `unit` follow 2.1.8; the
  callers pass `system: opts.system ?? viewer.system`.
- `measureFields` and `pickedUnit` take a valid `UnitSystem`; the JS's
  invalid-system fallback to metric is the caller's `UnitSystem(rawValue:) ??
  .metric`.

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
    /// 09's import, which hold base figures (C-new-07-6). Equal to displayToStored(x, m, unit: base)
    /// wherever the base is a MeasureUnit; speed's m/s has none, hence this.
    public static func baseToStored(_ realBase: Double, _ m: Measure) -> Int?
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

/// The feed item's denormalised tracker fields (06 FeedItem.figureFields, C-new-07-5).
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
    /// x != null && x !== '' && isFinite(Number(x)).
    static func finite(_ x: JSONValue?) -> Bool
}
```

- `goalFigure` and `goalTyped` merge as the JS spreads: `o.merged(with:
  opts)` (the caller's keys win).
- `measuredOf` passes `opts` with `bare = true` for the current and `trim =
  true` for the target, keeping the caller's other keys.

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

---

## 4. Port order and dependencies

| Step | Swift files | Depends on (this spec) | Depends on (other specs) |
|---|---|---|---|
| 1 | `Units.swift`: the enums and tables, `isDimension`, `isUnitOf`, `unitsForDimension`, the systems, the conversions, `decimalsFor`, `stepFor`, `unitWords`, `measureFields`, `pickedUnit`, `recogniseUnit` | | 01 `LexEnum`, `JSONValue`, `jsNumber`; 06 `JSText.trim`, `JSText.collapseWS` |
| 2 | `Measure.swift` and `Units.swift`'s printing: `measureOf`, `measureOfSpec`, `displayUnit`, stored and display, `formatNumberIn`, `formatMeasure`, `formatStoredMeasure`, `paceUnit`, `formatPace`, `formatSpeed`, `baseToStored` | 1 | 01 `SpaceURI.isSpace`, `SpaceURI.parse`, `jsRound`, `jsNumberString`, `Scale.pow10`; 04 `DurationText.clockText`; 06 `JSLocaleNumber.fixed` |
| 3 | `Figures.swift` | 1, 2 | 01 `toStored`, `fromStored`, `jsTruthy`, `jsString`; 06 `JSText` (`isWhitespace`, `trim`) |
| 4 | `FigureHelpers.swift` | 3 | 01 `jsToFixed`, `jsNumberString`, `Scale.clamp`; 04 `GoalStatus` (a type only) |
| 5 | `MeasureRecord.swift` | 1 | 01 `Substrate` |

Steps 1 and 2 need only the K1 foundation plus 04's `clockText` and 06's
`JSLocaleNumber`; step 5 needs only step 1. The second half's metrics come
after step 4.

Who waits for this spec (its Swift ports call these by name): 04 `goals`,
`goalText`, `goalForm`, `readings`, `dataset`, `checkinFlow`; 05 `trackerForm`,
`trackerDraft`, `trackerSettings`, `spec`, `trackerPage`, `trackerPageLog`,
`boardTiles`, `charts`, `dashboard`, `homeModel`, `kept`, `guardrails`,
`entryActions`, `exportData`, `agentInstructions`, `youSettings`,
`onboardingPresets`; 06 `feedItem`, `friendsFeed`, `friendsGroups`,
`friendsProfile`, `challenge`, `challengeEdit`, `challengeView`, `groups`,
`shareText`, `shareLog`; 09 `workout`; the
second half's `trackerMetrics`; 02 (`setUnits`, `unitsViewer`,
`cleanMeasure`). So this spec is ported before 04's goal stack (README K2.2).

---

## 5. Test vectors

All vectors: `TZ=Europe/London`, Node 22, locale `en-US`; Swift suites pin
`Locale(identifier: "en_US")` (only `deviceSystem` reads a locale, and only
where a row names one). `V(system, did)` is `UnitsViewer(system:, did:)`.
`ME = "did:plc:me"`, `THEM = "did:plc:them"`. Fixtures (record values as
JSON; a holder is `FigureHolder(uri:value:)`):

- `RUN(did, extra)`: `at://<did>/to.atpota.tracker.number/run`, `{ name:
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
- `LIFT` (THEM's): `at://THEM/to.atpota.tracker.dataset/3kl`, `{ fields: [ {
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
  `at://<did>/to.atpota.tracker.dataset/3kw`, `{ entryMode: mode, sport,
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
| uri `at://alice.test/to.atpota.tracker.number/1`, value `{ dimension: "mass" }` | `m(mass, nil, nil)`; with `did: "did:plc:x"` → owner `did:plc:x` |
| value `{ inputMethod: "counter", dimension: "distance" }` | nil |
| value `{ inputMethod: "value", dimension: "distance", connection: { collection: "x.y.z" } }` | nil |
| value `{ dimension: "distance" }`; `{ inputMethod: "", … }`; `{ connection: "", … }` | `m(distance, nil, nil)` each |
| value `{ dimension: "distance", connection: {} }`; `{ inputMethod: "form", dimension: "distance" }` | nil; nil |
| `DS(ME)` field `"weight"` | `m(mass, lb, ME)` |
| `DS(ME)` fields `"reps"`, `"nope"`, `"d"`, `""` | nil each (`""` is the tracker level, which has no dimension) |
| `DS(ME)` fields `"notype"`, `"emptytype"` | `m(mass, nil, ME)` each |
| `DS(ME)` `.rollup("volume")`, `.rollup("pinned")` | `m(mass, nil, ME)`, `m(mass, lb, ME)` |
| `DS(ME)` `.rollup("nope")`, `.rollup("")` | nil, nil |
| uri `at://did:plc:alex/space/to.atpota.tracker.group/3abc/did:plc:mira/to.atpota.tracker.number/r1` | owner `did:plc:mira` |
| uri `at://did:plc:alex/space/to.atpota.tracker.group/3abc` (a bare space) | owner nil |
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
| `formatMeasure(100000, dist, unit km, trim)`, `(1000, dist, unit km, trim)` | `"100 km"`, `"1,000 km"` |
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
| `formatPace(12630, 42195, bare, system .metric)` | `"4:17"` |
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
| JS `formatSpeed(3600, 30000, { system: "metric", unit: "mph" })` | `"30.0 km/h"` (the unit is forced) |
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

- `resolveSystem("metric", "en-US")` → metric; `(nil, "en-US")` → imperial;
  `("furlongs", "en-GB")` → metric; `("imperial", "en-GB")` → imperial;
  `(nil, "en-GB")` → metric.
- JS registry rules (Swift: `UnitsViewer.init`): `did: ""` → nil.
- `deviceSystem(locale:)` (Swift only; expected values are the ruling
  C-new-07-3 applied to the region Foundation reports, checked with swiftc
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
- `mcp/src/units.js`: every line `<id>: lin(<expr>),` (ids quoted or not)
  names a `MeasureUnit` or `m/s`, and `<expr>` is the factor's JS text: `1000`,
  `1609.344`, `1`, `0.9144`, `0.3048`, `0.01`, `0.0254`, `0.001`, `1000`,
  `453.59237`, `1`, `28.349523125`, `1`, `1000`, `29.5735295625`, `1`, `1 /
  3.6`, `0.44704`, `1` (in the file's order: km, mi, m, yd, ft, cm, in, mm,
  kg, lb, g, oz, ml, L, fl oz, °C, km/h, mph, m/s); °F is `(f) => ((f - 32) *
  5) / 9`. Its `DIMENSIONS` labels, bases, scales and units equal 2.1.2's.
- The lexicons (`lexicons/to.atpota.tracker.number.json`, `…dataset.json`,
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
| `uri: "at://did:plc:a/to.atpota.tracker.entry/1"` only | `{ uri: that, value: { unit: "", scale: 0 } }` |
| `trackerUri: "at://did:plc:a/to.atpota.tracker.dataset/w", entryMode "workout", sport "swim", fieldSchema [{ key "distance", type "number", dimension "distance", unit "m", scale 3 }]` | `value: { unit: "", scale: 0, fields: [that], entryMode: "workout", sport: "swim" }` |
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
| `goalStoredScale(RUN, RUN_GOAL)` | 3 |
| `goalStoredScale(LIFTS, { basis "field", key "weight" })`, `({ basis "rollup", key "volume" })`, `({ basis "count" })` | 1, 0, 0 |
| `goalStoredScale(LIFTS, { basis "field", key "nope" })`, `({ basis "field" })`, `goalStoredScale(SLEEP, nil)` | 0, 0, 1 |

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
| 2.1 | new: coercions, the two tables, the arithmetic, systems and the device default (C-new-07-1, C-new-07-3), `measureOf`, `displayUnit`, printing (C-new-07-4), pace and speed, record fields, `recogniseUnit` and its word table, the parity contracts | `units.js`, `mcp/src/units.js`, `jetstream-consumer/src/collections.js`, `sql/025_units.sql`, lexicons, `trackerStore.js#syncUnitsViewer` |
| 2.2 | new: the adapter, `recordScale`'s `Number`, the `opts.unit` asymmetry, `FIGURE_TEXT` | `figures.js` |
| 2.3 | new: the helpers, `itemTracker`'s shape (C-new-07-5), `goalStoredScale`, `inputText`'s `toFixed`, seeds | `figureHelpers.js` |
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

### For 00 and the README

**New Swift files (00 §4.1, §4.6, §1.1's tree gains `Util/Measure/`):**

| Canonical path | Contents | Owner | Suite |
|---|---|---|---|
| `Util/Measure/Units.swift` | `UnitSystem`, `MeasureDimension`, `MeasureUnit`, `SportUnits`, `RecognisedUnit`, `UnitsViewer`, `Units` (tables, systems, `deviceSystem`, conversions, printing, pace and speed, `measureFields`, `pickedUnit`, `recogniseUnit`) | 07 | `UnitsTests`, `UnitsParityTests` |
| `Util/Measure/Measure.swift` | `Measure`, `FigureHolder`, `FieldRef`, `FigureOpts`, `extension Units` (`measureOf`, `measureOfSpec`, `displayUnit`, `storedToDisplay`, `displayToStored`, `storedToBase`, `formatMeasure`, `formatStoredMeasure`, `baseToStored`) | 07 | `UnitsTests` |
| `Util/Measure/Figures.swift` | `Figures` | 07 | `FiguresTests` |
| `Util/Measure/FigureHelpers.swift` | `FigureHelpers`, `MeasuredChange`, `FigureSeed`, `FigureItemFields` | 07 | `FigureHelpersTests` |
| `Util/Measure/MeasureRecord.swift` | `MeasureRecord` | 07 | `MeasureRecordTests` |

Tests in `Tests/TrackerKitTests/Util/Measure/`. 00 §3.16 gains the
single-owner types `UnitsViewer`, `Measure`, `FigureHolder`, `FigureOpts`,
`MeasureDimension`, `MeasureUnit`, `UnitSystem` (owner 07).

**Renames (00 §5):** none (a new spec). Name map for readers of the JS:
`DIMENSIONS` → `MeasureDimension`, `UNITS` → `MeasureUnit` (`in` → `.inch`,
`L` → `.litre`, `fl oz` → `.flOz`, `°C` → `.celsius`, `°F` → `.fahrenheit`,
`km/h` → `.kmh`), `SYSTEMS` → `UnitSystem.allCases`, `SYSTEM_WORDS` →
`UnitSystem.words`, `DIMENSION_ORDER` → `MeasureDimension.pickerOrder`, the
viewer registry → `UnitsViewer`, the `opts` bag → `FigureOpts`, a figures
`tracker` → `FigureHolder`.

**Proposed rulings:**

- **C-new-07-1 The units viewer is a parameter, owned by the store.** The JS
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
- **C-new-07-2 Enum names and homes.** `MeasureDimension`, `MeasureUnit`,
  `UnitSystem` (never `Dimension`/`Unit`, Foundation classes), declared once
  in `Util/Measure/Units.swift`; if 01 wants lexicon enums for `dimension`,
  `unitOverride` and `preferences.units` in `Model/Enums.swift`, it declares
  these same three there and 07 adds only extensions: one declaration each.
- **C-new-07-3 The device default reads the Region setting.**
  `Units.deviceSystem(locale:)`: `locale.region?.identifier` against
  `IMPERIAL_REGIONS` (US, LR, MM, PR, GU, VI, AS, MP, UM), else
  `defaultSystem(identifier: locale.identifier)` (the JS algorithm on the
  tag), with `locale` from `StoreClock.locale`. Never
  `Locale.measurementSystem` (not one to one with the table: MM, PR, GU, VI,
  AS, MP and UM differ). Differs from the web only where a region extension
  (`rg`) is set: iOS follows the Region, the web the language tag.
- **C-new-07-4 Figures print in en-US with JS rounding.** Every figure in 07
  goes through 06 `JSLocaleNumber.fixed(_:digits:locale: Units.enUS)`, never
  the device locale; 06's implementation must expand values at or past 1e21
  (`"1,000,000,000,000,000,000,000"`), and 01's `jsToFixed` must return
  `jsNumberString(x)` for |x| ≥ 1e21 as JS `toFixed` does (`"1e+21"`).
- **C-new-07-5 Feed items carry the figure fields.** 06's `FeedItem` gains
  `dimension`, `unitOverride`, `entryMode`, `sport` (when 06 lacks them) and a
  computed `figureFields: FigureItemFields` (`tracker`, `trackerUri`, `uri`,
  `inputMethod`, `unit`, `scale`, `dimension`, `unitOverride`, `fieldSchema`
  as raw field objects, `entryMode`, `sport`) for
  `FigureHelpers.itemTracker`, so 07 does not import 06.
- **C-new-07-6 No Foundation measurement types for tracker figures.**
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

- **I-new-07-1 Honour iOS's Measurement System setting?** iOS has a
  Measurement System setting (Metric, US, UK) separate from the Region. The
  web cannot see it and reads the region table. Options: (a) the region table
  only (C-new-07-3), the web's behaviour; (b) `Locale.measurementSystem`,
  `.us` → imperial, else metric (follows the setting, but Myanmar and the US
  territories then read differently from the web); (c) the setting when it
  differs from the region's default, else the table. Default: (a). The
  account's Units setting overrides all three either way.

**Build plan (README Phase 2):** a new item **K2.1a Units and figures (07,
first half)**: `Util/Measure/Units.swift`, `Measure.swift`, `Figures.swift`,
`FigureHelpers.swift`, `MeasureRecord.swift` with 07 §5.1 to §5.4, including
`UnitsParityTests`. After K1.1 (`JSText`, `JSLocaleNumber`), K1.2 (`JSONValue`,
`LexEnum`, `jsNumber`), K1.3 (`Scale`, `SpaceURI`) and K2.1 (04's
`clockText`); before K2.2, whose goal engine, goal words, goal form and
readings call it. The second half's metrics item follows it.
