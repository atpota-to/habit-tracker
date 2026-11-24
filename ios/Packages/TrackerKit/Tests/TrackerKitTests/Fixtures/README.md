# Fixtures

Every `.json` here is written by `ios/Tools/export-trackerkit-data.mjs` from
the web app's own JS (00 C-57, 05 §4.2 step 0). Never edit one, and never
add one by hand. A fixture's content changes when the JS it was built from
changes; to add one, add an exporter to the tool (`ios/Tools/README.md` says
how). Either way, run the tool from the repo root and commit what changes:

```sh
node ios/Tools/export-trackerkit-data.mjs
node ios/Tools/export-trackerkit-data.mjs --check   # exit 1 if a file here is missing, stale or not the tool's
```

Run it after any change under `lexicons/`, `src/constants/`, `src/utils/`
or `scripts/preview/`, to the fixture at the top of
`scripts/check-tracker-models.mjs`, to a primitive under `src/ui/`, to the
shell's pure modules under `src/app/` (with `src/screens/auth/authWords.js`
and `src/config/pdsHosts.js`), to the small stores under `src/state/`
(`toastStore.js`, `syncStore.js`, `celebrationStore.js`, `shareStore.js`,
`spaceStore.js`), to `oauth-client-backend.js`, to `src/state/outbox.js` or
`trackerStore.js`, to the installed `@supabase/supabase-js` or
`postgrest-js`, or to
`src/ui/tokens.css` and `scripts/design/check-tokens.mjs`. Until then the Swift tests pass against
the old JSON; `--check` tells.

The package copies this folder as it is (`.copy("Fixtures")`, 00 §1.2), so a
test finds a file with
`Bundle.module.url(forResource: "models-fixture", withExtension: "json", subdirectory: "Fixtures")`
(checked on Linux with Swift 6.4.1).

In every file: `zone` is the time zone the JS ran in (a file no zone can
change has none, and its row says zone-free), a moment is an ISO
instant (London's 20:20 on 18 October 2026 is `2026-10-18T19:20:00.000Z`),
keys keep the JS's order, and a key the JS left `undefined` is absent.

## The preview account (`scripts/preview/fixture.mjs`)

Alex Rivera's week, the account the artboards draw. One file per zone and
build moment:

```
{ zone, built, variants: { <variant>: { did, handle, displayName, now, variant, snapshot, storage, device } } }
```

`built` is the local time `buildFixture` was given and `now` the same moment
as an instant. `snapshot` has the keys `trackerStore.persist()` writes (02
`StoreSnapshot`) except `known`: 17 of the 18. `known` is absent, so no
singleton slice is marked confirmed, and a test of `persist()`'s key set
(02 §5.21) adds it to these. `storage` is this device's localStorage, key to
JSON string (the check-in times, and Later when there is one); `device` is
the same, parsed. The default variant is `artboard`.

| File | Zone | Built (18 October 2026) | Variants | Read by |
|---|---|---|---|---|
| `preview-utc-2026-10-18T2020.json` | UTC | 20:20 | `artboard`, `connected`, `journal` | check-trackers: 05 §5.5, §5.9; 12's vectors |
| `preview-london-2026-10-18T0900.json` | Europe/London | 09:00 | `random-due` | check-home: 05 §5.8 |
| `preview-london-2026-10-18T1400.json` | Europe/London | 14:00 | `artboard` | check-home: 05 §5.8 (due soon) |
| `preview-london-2026-10-18T2020.json` | Europe/London | 20:20 | `artboard`, `evening:2`, `random-due`, `count`, `no-checkins`, `dashboards` | check-home: 05 §5.8; check-you: 05 §5.14, 04 §5.13; the artboard and `dashboards` fixtures of 06 §5.0; 02 §5.21; 04 §5.4: `CheckinFlowTests` |
| `preview-london-2026-10-18T2040.json` | Europe/London | 20:40 | `evening:2`, `evening:3` | check-home: 05 §5.8; 04 §5.4: `CheckinFlowTests` |
| `preview-london-2026-10-18T2114.json` | Europe/London | 21:14 | `evening:done` | check-home: 05 §5.8 (D1b); 04 §5.4: `CheckinFlowTests` |
| `preview-space-london-2026-10-18T2020.json` | Europe/London | 20:20 | (none) `{ zone, built, space }`, `space` being `buildSpaceFixture`'s whole answer | check-spaces: 06 §5.0 |

A test that needs another variant or moment adds it to the list at the top
of `ios/Tools/trackerkit-data/preview.mjs`.

## The others

| File | What it holds | Read by |
|---|---|---|
| `design-tokens.json` | The colour tokens as `ios/Tools/export-tokens.mjs` resolved them from `src/ui/tokens.css`, the same run that writes `NeutralTokens.swift` and `LabelTokens.swift`: `{ source, tool, themes, neutral: [{ token, swift, light, dark }], shadows, labels, roles, labelRoles: [{ label, role, swift, light, dark }], solidRingWidth, composites: [{ kind, layers, light, dark }] }`. A colour is `{ r, g, b, a }` (channels 0 to 255, alpha 0 to 1); a composite is a hex for each label, in exact arithmetic, ties half up. Zone-free. | 10 §3.2 to §3.4: `ContrastTests` |
| `contrast-checks.json` | What `node scripts/design/check-tokens.mjs --verbose` prints, line for line: `{ source, count, checks: [{ theme, label, pair, min, ratio, fg, bg }], decorative: [{ theme, pair, ratio }] }`. `ratio` is the printed text (two places); `fg` of a swatch is `<solid> ring <ring on the solid>`. 520 checks. Zone-free. | 10 §3.7: `ContrastTests` |
| `labels-of-hex.json` | `utils/labels.js#labelOf` over raw `color` values: `{ ids, names, noneName, codes, digits, grid, samples: [{ hex, codes }], cutOff: [{ hex, codes }], strings: [{ raw, units, label }] }`. An answer is one letter (`codes`; `-` is none). `grid[r]` holds the 256 answers for `#rgb`, green digit by green digit, then blue; `samples` are 1792 six-digit hexes, 32 a row, from a fixed walk (any colour, then near-greys, near-blacks, near-whites); `cutOff` are the 144 six-digit hexes whose saturation is exactly the 0.12 cut-off (the largest channel 0x70, the smallest 0x58), which keep their label and are the only ones that tell `<` from `<=`; `strings` are what is not a hex, each as UTF-16 `units` (build the string from those: several hold a character no editor shows). Zone-free. | 04 §5.12: `LabelsTests` |
| `models-fixture.json` | The check-tracker-models fixture (F-models): `{ zone, now, trackers, entriesByTracker, runningTimer, week }`. `now` is Saturday 19 September 2026, 14:32 London; the 16 trackers are `run water floss mood weight coffee sleep posts reading garden meals strength darts kitchen old older`, by `rkey`; `week` is `dates.weekWindow(NOW, NOW)`. | 05 §5.2, §5.6, §5.10, §5.17; 04 §5.11 |
| `preset-fields.json` | `{ zone, now, presets: [{ id, substrate, shape, glyph, fields }] }` for all 70 onboarding presets in catalogue order, at 2026-10-18 20:20 London: `shapeOf(preset)`, `presetFields(preset, { now })` and `glyphNameFor` of a tracker with those fields. The random `id` of each step and quick pick is left out; strip it from the Swift side too. The same 70 lines as 05 §2.33.4. | 05 §5.2, §5.13.5 |
| `landing-weeks-london.json` | `{ zone, moments: [{ label, now, week }] }`: `landingSample.js#buildLandingWeek(now)` at check-welcome's four moments (F-welcome). | 05 §5.13.6 |

## JavaScript's own answers (`js-core-*.json`)

Written by `ios/Tools/trackerkit-data/core.mjs` for the helpers in
`Sources/TrackerKit/Util/Core/`: each row is an input and what the JS engine
(Node 22) or the web app's own function made of it, and a Swift suite runs
every row. The inputs are a list of awkward cases plus draws from a seeded
generator, so the files are stable. Most answers are the engine's, not the
app's, so these files can also move with the Node version (`--check` tells).

A double is spelled as the 16 hex digits of its bits (`x`, `r`), so it is
exact and can be NaN, an infinity or -0. An instant is whole milliseconds
since 1970 (`t`), `null` for an Invalid Date. Each file's `about` says what
its rows hold.

| File | What it holds | Read by |
|---|---|---|
| `js-core-number.json` | `Math.round(x)`, `String(x)`, `x.toFixed(d)` | `JSNumberTests` |
| `js-core-coercion.json` | `Number(v)`, `String(v)` and `!!v` (`n`, `s`, `t`). `undefined`: of a key a record does not have. `values`: of JSON values of every kind (lists inside lists, objects). `numbers`: of doubles, by their bits. `wholes`: of whole numbers past 2^53, as decimal digits. `strings`: `Number()` of about 1,700 strings: each part of the number grammar and what is just outside it, `0x` / `0o` / `0b`, whitespace JS trims and whitespace it does not, the ends of what a double holds, runs of more than 800 digits, and the decimal exactly half way between two doubles with a hair to each side | `JSCoercionTests` |
| `js-core-text.json` | the code points `\s` matches and `trim` strips; `trim`, `trimEnd`, `replace(/\s+/g, …)`, `length`, `Array.from` and `richtext.js#utf8Len` per string; `slice(0, n)` as UTF-16 units and as code points; `lastIndexOf`; `trackerDraft.js#clampText` and `graphemesOf` (with stacked consonants in twenty scripts); `===` | `JSTextTests` |
| `js-core-url.json` | `encodeURIComponent`, `decodeURIComponent` (`null` where it throws), `URLSearchParams` as a serializer and as a parser, an XRPC query, `og.js#qs` | `FormURLEncodingTests` |
| `js-core-collation.json` | `localeCompare`: `pairs` with their sign; `orders`, whole lists sorted by it (every ASCII character, every accent of U+0300 to U+036F, the Latin letters plain and accented, the other Latin letters of six blocks, the signs of Latin-1 Supplement, Spacing Modifier Letters and General Punctuation, the fullwidth forms); `base`, pairs with the sign of `localeCompare(b, 'en', { sensitivity: 'base' })` | `JSCollationTests` |
| `js-core-format.json` | `format.js` in en-US (`formatNum`, `formatCompact`, `formatReading`, `pluralize`, `relativeTime` at a pinned clock), and `toLocaleString` with at most three and with exactly `d` fraction digits in `en_US`, `en_GB`, `de_DE`, `fr_FR`, `es_ES`, `en_IN` and `sv_SE` | `JSFormatTests`, `JSLocaleNumberTests` |
| `js-core-date-<zone>.json` | One per zone, built with `TZ` set to it (`zone`): `new Date(y, m, d, …)`, the getters, `setDate` / `setMonth` / `setFullYear` / `setHours(0, 0, 0, 0)`, `dates.js#dayKey`, `parseDayKey` and `weekWindow().start`, `Date.parse` (the ISO forms, and the two other apps write: a space for the `T`, an offset with no colon), `toISOString`, `toLocaleDateString("en-US", …)` for each `DateTemplate`, and the time of day in six locales with a 24-hour clock (`l`). `tz` is the time zone database Node read, and `offsets` the zone's every change of offset from 1971 to 2038 as Node has it. The wall times crowd around each change of the zone's clocks. Zones: `london` (Europe/London, the fullest), `los-angeles`, `santiago` (midnight is skipped), `lord-howe` (a half-hour change), `st-johns` (UTC-3:30), `chatham` (UTC+12:45), `apia` (30 December 2011 never happened). | `JSCalendarTests`, `JSDateTests`, `JSFormatTests` |

The date words (`words`) are compared loosely, without commas, full stops or
the kind of space: ICU versions differ there (04 §2.0.3). Every zone is one
the machine's own `/usr/share/zoneinfo` has under that name, because on Linux
`DateFormatter` crashes on a zone it cannot find there (`Asia/Katmandu`,
ICU's spelling, on a machine that only has `Asia/Kathmandu`).

The date rows hold Node's time zone database (`tz`), and the Swift side
reads the machine's: on Linux the one in the toolchain's ICU, on Apple
platforms the operating system's. Where the two disagree about a zone, a row
near that date can differ with every rule right. The suites check each
fixture's `offsets` against the machine first (`ZoneData` in
`JSCoreFixture.swift`): a row that differs within eight days of a
disagreement is reported as a warning that names the database, and every
other row still has to match. With tz 2026e in Node and 2025b on this Linux
the seven zones agree throughout.

## The web's small modules (`js-small-*.json`)

Written by `ios/Tools/trackerkit-data/small.mjs` for `Util/Dates`,
`Util/Duration`, `Util/NumMath`, the tracker overloads of `Util/Labels` and
`Model/Schemes` (04 §2.12 to §2.14, §5.12, §5.13): each row is an input and
what the web's own function made of it, and a Swift suite runs every row.
The inputs are the specs' vectors, a list of awkward cases and draws from a
seeded generator, so the files are stable; they change only when
`src/utils/dates.js`, `duration.js`, `format.js`, `num.js`, `labels.js`,
`trackerGlyph.js` or `src/constants/schemes.js` does (the date files also
with Node's time zone database, as `js-core-date-<zone>.json` does).

Values are spelled as in the `js-core-*` files: a double is the 16 hex
digits of its bits, an instant is whole milliseconds since 1970, and a key
the JS left `undefined` is absent. Each file's `about` says what its rows
hold. A row is only ever an input the Swift port is meant to answer as the
JS does; where the port is narrower on purpose the input is left out (a day
key that is not `YYYY-MM-DD`, a timestamp of a day its month lacks, a name
whose characters are more than one UTF-16 unit), and the hand-written tests
beside each suite say what Swift answers there.

| File | What it holds | Read by |
|---|---|---|
| `js-small-dates-<zone>.json` | One per zone, built with `TZ` set to it, in en-US: `dates.js` whole (`dayName` and `weekdayName` of a Date and of a day key, `isoWeek`, `weekWindow` with each column as `key\|label\|long\|short\|today\|future`, `shiftWeek`, `weekDays`, `dateToIso`, `isoToDate`, `hhmm`, `shortDate`, `plusDays`, `groupByDay` with each block as `date\|label\|sub\|count\|the places of its entries`), and `format.js` where it reads the zone and the clock (`dayLabel` and `relativeTime` from a week on, each with the clock pinned at `now`, and `timeLabel`). `tz` and `offsets` are as in `js-core-date-<zone>.json`. The moments crowd around each change of the zone's clocks. Zones: `london` (the fullest, with a few years below 100, and days before 15 October 1582 for `shortDate`, `dayLabel` and `relativeTime`: JS words those in the Gregorian calendar, where ICU's own is the Julian one), `los-angeles`, `santiago` (midnight is skipped), `lord-howe` (a half-hour change), `apia` (30 December 2011 never happened, so its week has one day twice). | `DatesTests`, `JSFormatTests` |
| `js-small-duration.json` | `duration.js`: `formatDuration`, `formatDurationPadded`, `formatClock`, `hoursMins` and `hoursSpaced` of the same 331 numbers of seconds (`null` stands for null and undefined, which answer alike), and `hmsToSeconds` of three form fields, a field left out being `undefined`; its answer `r` is a double, which can be an infinity or NaN. | `DurationTests` |
| `js-small-num.json` | `num.js`: `clamp`, `snapToStep` (a row that leaves the step or the range out leaves it to the default), `ratio` with `pct` and `pctStr`, and `initials` of names built from characters that are one UTF-16 unit each. | `NumMathTests` |
| `js-small-labels.json` | `labels.js#labelOf(tracker)` (`label`, `null` for none) and `trackerGlyph.js#colorIdOf(tracker)` (`color`) of whole tracker records and of things that are not one, with every kind of JSON value where `color` is. A row with `throws` is one the JS throws on (an object with a `toString` key of its own). Zone-free. | `LabelsTests` |
| `js-small-schemes.json` | `constants/schemes.js`, whole: `schemes` (`COLOR_SCHEMES`), `defaultScheme`, `ids` (`SCHEME_IDS`), `unlockable` (the ids of `UNLOCKABLE_SCHEMES`), and `unlocked`: `isSchemeUnlocked(id, level, premium)`, an argument a row leaves out left to its default. The exporter stops on an export it does not read. Zone-free. | `SchemesTests` |

The date words (`shortDate`, `dayLabel`, `relativeTime`, `timeLabel`) are
compared loosely, and a row near a date where the machine's time zone
database differs from Node's is a warning, both as for `js-core-date-<zone>.json`.

**A larger run.** The committed files are the exporter at scale 1. The
suites read a fixture from the folder the environment variable
`TRACKERKIT_SMALL_FIXTURES` names, when it is set and holds the file
(`JSSmallFixture.load`). `small.mjs` exports its `builders`; a script that
calls each with a larger `scale` (the date builder in a process whose `TZ`
is the zone) and writes the JSON to such a folder gives the same tests
thousands of rows. Nothing of it is committed.

## The web's metrics and analytics (`js-analytics-*.json`)

Written by `ios/Tools/trackerkit-data/analytics.mjs` for `Util/Metrics` and
`Util/Analytics` (`Analytics`, `Rollup`, `GameAnalytics`; 04 §2.7, §2.8,
§5.9, §5.10): each row is an input and what the web's own `metrics.js` or
`analytics.js` made of it, and a Swift suite runs every row. The inputs are
the specs' vectors, lists of awkward cases and draws from a seeded generator,
so the files are stable; they change only when `src/utils/metrics.js`,
`analytics.js` or `scale.js` does (the zone files also with Node's time zone
database, and `js-analytics-accounts.json` with the two accounts it reads).
The exporter stops when either module exports a name it does not read.

A number is itself when it is a whole number JSON holds exactly, else the 16
hex digits of its bits, as a string (so a fraction, NaN, an infinity and -0
all pass). An instant is whole milliseconds since 1970, `null` for an Invalid
Date. Each file's `about` says what its rows hold. A row is only ever an
input the Swift port is meant to answer as the JS does; where the port is
narrower on purpose the input is left out and the exporter stops if one
slips in (a day key that V8 reads and is not `YYYY-MM-DD`; a value in a list
of `{ date, value }` that is not a number; a date, choice, opponent, note or
timestamp that is not a string; a timestamp `JSDate.parse` does not read;
`rounds` or `fields` that are not a list), and so is what the JS never
answers (`habitStreak` with a target below 1, or walking onto the day after
one a zone skipped). The hand-written tests beside each suite say what Swift
answers there.

| File | What it holds | Read by |
|---|---|---|
| `js-analytics-metrics-<zone>.json` | One per zone, built with `TZ` set to it: `metrics.js` over lists of `{ date, value }`, each list read at a moment, in a period, against a target: `valuesByDate`, `periodData`, `habitStreak`, `successCount`, `loggedPeriodCount`, `periodProgress`, `targetCurrentScaled`, `meanScaled`, `recentValues`, `allTimeMaxScaled`, `entriesInScope` for several scopes and windows, and, with the clock pinned at the moment, `forgivingStreak`, `lastNPeriods`, `lastNDays`, `todayState` and `todayValueScaled`. The lists hold dates that are no day, days a month lacks, entries with no date or no value, and numbers no record should hold (fractions, negatives, 1e300, NaN, the infinities). `tz` and `offsets` are as in `js-core-date-<zone>.json`. Zones: `london` (the fullest: 04 §5.9's lists in all four periods, and years below 100), `santiago` (midnight is skipped), `apia` (30 December 2011 never happened). | `MetricsTests` |
| `js-analytics-charts-<zone>.json` | The same zones: `analytics.js` over lists of `{ date, value }`: `localKey`, `withinRange`, `series` and `buckets`, each plain and filled (`fillDays`, `fillBuckets`), `calendarCells` and `maxValue`, for a range, a scale, a period, an aggregation and what an empty day is worth. A filled answer of more than 70 rows is kept as its length, its ends and the rows that are not filled in. London also holds windows too long to draw whole (1830 days, 520 bars) and too long to have a start; Apia the bars around its skipped day. The bar labels are date words, compared loosely. | `AnalyticsTests` |
| `js-analytics-trackers.json` | `metrics.js` where it reads a tracker record: `habitPeriod`, `habitTarget`, `habitRate`, `habitMultiPerDay` and `habitPerDayMax` of trackers with every kind of value where a cadence's frequency and numbers are; `goalReached` of every kind of goal, with what should never stand where its target and start are; `STREAK_MILESTONES`, `PERIOD_LABEL`, `PERIOD_THIS` whole, and `streakMilestone`. Zone-free. | `MetricsTests` |
| `js-analytics-entries.json` | `analytics.js` over whole entries (`{ rkey, value }`), in London at 20:20 on 18 October 2026: `dailyItemCounts`, `dailyDurationTotals`, `distributionByChoice`, `withinRange`, `durationByCategory`, `sessionsForDay`, `fieldSeries` and `rollupSeries` over time sessions, list entries and dataset rows whose `value` and cells hold every kind of JSON value; `conflicts`: `findSessionConflicts` over maps of entries by tracker, the trackers put in by URI. | `AnalyticsTests` |
| `js-analytics-rollup.json` | `parse`: `parseRollupExpr(expr, keys)` as the tree (one line, in the order it is read) or the message of the error it threw: 04 §5.10's rows, the grammar's corners (numbers, signs, brackets, what is no character of it), trees as deep as 512, and 260 well-formed expressions each with one or two edits. `eval`: `evalRollup` of each tree over three rows of values. Zone-free. | `RollupTests` |
| `js-analytics-games.json` | The game helpers: `gameSessionTotal` for both sides and `deriveGameResult` of matches whose rounds and cells hold every kind of value, against 32 scorings (every aggregation and direction, and what is neither); `isFinishedMatch`, `winLossRecord`, `headToHead` and `sessionScoreSeries` over lists of matches. Zone-free. | `GameAnalyticsTests` |
| `js-analytics-accounts.json` | Both modules over two whole accounts, by tracker URI, at each account's own moment: `models` is `models-fixture.json`, `preview` the `artboard` and `dashboards` variants of `preview-london-2026-10-18T2020.json`. The inputs are read from those files; this one holds the answers: the cadence readers, streaks, progress, sums, the daily projections, a series, weeks and months of bars, the calendar, choices, categories, today's sessions, a dataset's field and rollup series, a game's totals and tallies, and the account's double stops. | `AnalyticsTests` (it runs `Metrics` and `GameAnalytics` too) |

A row near a date where the machine's time zone database differs from Node's
is a warning, as for `js-core-date-<zone>.json`.

**A larger run.** The committed files are the exporter at scale 1. The
suites read a fixture from the folder the environment variable
`TRACKERKIT_ANALYTICS_FIXTURES` names, when it is set and holds the file
(`JSAnalyticsFixture.load`), and then print how many comparisons each made.
`analytics.mjs` exports its `builders`; a script that calls each with a
larger `scale` (the zone builders in a process whose `TZ` is the zone) and
writes the JSON to such a folder gives the same tests tens of thousands of
rows. Nothing of it is committed.

## The web's goals, goal words, goal form and pace (`js-goals-*.json`)

Written by `ios/Tools/trackerkit-data/goals.mjs` for `Util/Goals`
(`GoalEngine`, `GoalText`, `GoalForm`) and `Util/Pace` (04 §2.6, §2.9, §2.10,
§2.15, §5.8, §5.14, §5.15): each row is an input and what the web's own
`goals.js`, `goalText.js`, `goalForm.js` or `pace.js` made of it, and a Swift
suite runs every row. The inputs are the specs' vectors, the check scripts'
rows, lists of awkward cases and draws from a seeded generator, so the files
are stable; they change only when one of those four modules, `metrics.js`,
`analytics.js`, `scale.js`, `duration.js`, `dates.js`, `format.js`,
`constants/kinds.js` or `trackerSettings.js` does (the zone files also with
Node's time zone database, the words of a date with the Node version, and
`js-goals-accounts.json` with the two accounts it reads). The exporter stops
when one of the four modules exports a name it does not read.

A number is spelled as in the `js-analytics-*` files: itself when it is a
whole number JSON holds exactly, else the 16 hex digits of its bits. An
instant is whole milliseconds since 1970. Each file's `about` says what its
rows hold. A row is only ever an input the Swift port is meant to answer as
the JS does; where the port is narrower on purpose the input is left out and
the exporter stops if one slips in (a number entry that holds no number
where the engine reads it through `metrics.js`; a date that is not a string,
or a day key V8 reads and is not `YYYY-MM-DD`; a dataset goal's key that is
not a string and matches a definition; a frequency, period, aggregation or
input method that names a member of `Object.prototype`; a deadline that is a
date to V8 in a form `JSDate.parse` does not read; a record the JS throws
on), and so is what the JS never answers (a streak whose walk reaches the day
after one a zone skipped). The hand-written tests beside each suite say what
Swift answers there (04 §2.6.9).

| File | What it holds | Read by |
|---|---|---|
| `js-goals-status-<zone>.json` | One per zone, built with `TZ` set to it: `deriveGoalStatus(tracker, entries, { now })` as its eleven fields, over a table of trackers (`trackers`: a substrate and a record value) and lists of entries (`lists`), each case naming one of each and a moment. Every goal type on every substrate (number, time, list, dataset, game, project, and one this app does not know), with every aggregation, cadence, scope, period and basis, and with what a record should not hold where each is read (a frequency of `5`, a target of `" 7 "`, a scale of `"2"`, a unit of `[]`); trackers with no goal and with a type that is not one; entries not loaded; a tracker that is missing. `tz` and `offsets` are as in `js-core-date-<zone>.json`. Zones: `london` (the fullest: every row of 04 §5.8, and a number tracker's last value of every kind under no goal and under a range), `santiago` (midnight is skipped), `apia` (30 December 2011 never happened). | `GoalEngineTests` |
| `js-goals-pace-<zone>.json` | The same zones: `pace.js`. `days`: `daysBetween` of two instants. `target`: `targetPace`, a date given as an instant, as an ISO string in each form `JSDate.parse` reads, as text that is no date, or not at all. `tracker`: `targetPaceForTracker` of record values with every kind of goal and date. `project`: `projectPace`. | `PaceTests` |
| `js-goals-words.json` | `goalText.js` in London and en-US. `trackers`: for a tracker, at a moment, `goalClause`, `specLine` with and without the goal, `goalWords` and `paceWords` of its own goal, `trackerSettings.js#goalScaleOf` and the unit of `goalMeasure`. `given`: `goalWords` and `paceWords` for a goal that is handed in (`null`: no goal). `lines`: `goalLine(goal, scale, substrate)`. `runOut`: a due date against a moment. `inputWords`: `INPUT_WORDS` whole. `readTarget`: four calls. | `GoalTextTests` |
| `js-goals-words-gb.json` | The rows of `trackers` and `given` that word a date (`due 31 Oct`, `by 31 Oct`) or group a number, built with `LC_ALL=en_GB.UTF-8`. | `GoalTextTests` |
| `js-goals-form.json` | `goalForm.js`, whole: `PER_DAY`, `GOAL_KIND_WORDS` and `GOAL_FORM_OPTIONS`; `goalKindsFor`, `reachAggFor` and `defaultAgg` for every substrate and input method; `resolveBinding`, `bindingOptions` and `bindingId` over three lists of fields and rollups; `goalContext` with `goalFormSignature`; `goalFormFrom` of stored goals as the form's sixteen fields; `goalFromForm` of forms a person might type, each with `goalTargetSpan` and `goalFormPace`; `goalFormDuration`. London, en-US. | `GoalFormTests` |
| `js-goals-accounts.json` | All four modules over two whole accounts, by tracker URI, at each account's own moment: `models` is `models-fixture.json`, `preview` the `artboard` and `dashboards` variants of `preview-london-2026-10-18T2020.json`. The inputs are read from those files; this one holds the answers: the status with entries and without, the goal clause, both spec lines, the goal words, the pace words, the goal line, the goal's scale and unit, and `targetPaceForTracker` at the status's own reading. | `GoalEngineTests`, `GoalTextTests`, `PaceTests` |

A line of words is compared part by part (the parts are joined by ` · `):
each part exactly, except the words of a date (`due …`, `by …`), which are
compared loosely where they are not the same, so an amount on the same line
keeps the JS's decimal point and grouping. A row near a date where the
machine's time zone database differs from Node's is a warning. Both as for
`js-core-date-<zone>.json`.

**A larger run.** The committed files are the exporter at scale 1. The
suites read a fixture from the folder the environment variable
`TRACKERKIT_GOALS_FIXTURES` names, when it is set and holds the file
(`JSGoalsFixture.load`), and then print how many comparisons each made.
`goals.mjs` exports its `builders`; a script that calls each with a larger
`scale` (the zone builders in a process whose `TZ` is the zone, the en-GB
words with `LC_ALL=en_GB.UTF-8`) and writes the JSON to such a folder gives
the same tests tens of thousands of rows. Nothing of it is committed.

## The check-in model and the occurrence merge (`js-checkin-*.json`)

Written by `ios/Tools/trackerkit-data/checkin.mjs` for 04 §5.2, §5.3 and
§5.5: `Util/Checkin/CheckinModel.swift`, `CheckinQueue.swift`,
`CheckinStreak.swift` and `CheckinFlowMerge.swift`, against the web's own
`checkin.js` and `checkinFlowMerge.js`. Each row is an input and what the
JS made of it, and a Swift suite runs every row. The inputs are the specs'
vectors, a list of awkward cases and draws from a seeded generator, so the
files are stable; they change when one of those two modules does. The
exporter stops when a module exports a name it does not read.

A moment is whole milliseconds since 1970, built from a day and a clock in
the file's zone. In a slot, a key whose value is null, undefined or false is
left out, and `checkin`, `kind` and `rkey` are not written: the exporter
checks that each is the case's id, the normalized kind and
`occurrenceRkey(id, date, n)`, and the suites check the same of the port.
A record a slot, a start or a queue item holds is its index in the list the
case was handed (a pool, or the pools of a rank case joined in order), since
the JS hands back the very object. Every timestamp is one `JSDate.parse`
reads or one V8 calls NaN: the exporter stops on a string only V8's older
parser reads (01 §3.6). The suites read the files through
`Util/Checkin/JSCheckinFixture.swift`, which reads a larger run of the same
exporter from a scratch folder when `TRACKERKIT_CHECKIN_FIXTURES` names one.

The files are made in Europe/London and America/Santiago, whose rules are
the same in Node's time zone database (2026e) and this Linux toolchain's
(`TimeZone.timeZoneDataVersion` 2025b). These files hold no `offsets` check,
so a run in a zone whose rules changed between the two differs from the
change on, with every rule right: Africa/Casablanca is +00 on 20 October
2026 in 2026e and +01 in 2025b, and every row there after mid-September
2026 is an hour apart. Choose zones whose rules have not changed since 2025b.

| File | What it holds | Read by |
|---|---|---|
| `js-checkin-model.json` | `checkin.js`'s helpers, in Europe/London. `constants`: every exported constant. `days`: for each day text (real days, the clock-change Sundays, leap days, impossible days, the years 99, 100, 999, 1000 and 9999, other digits, other shapes) `isDay`, `parseDay`, `isoWeekday`, `weekStart`, `weekDays`, and `addDays(d, n)` and `atClock(d, c)` for each of `dayArgs`. `dates`: `dayKey`, `hhmm`, `parseDay`, `addDays(d, 1)` and `addDays(d, -7)` of instants. `clocks`: `parseClock` of text, every kind of space and digit among it. `schedules`: `normalizeSchedule` of whatever a record can hold, and `runsOn` for each day of one week. `seeds`, `lcgs`, `draws`: `seedFor`, the first six of `lcg(seed)`, `randomMinutes(id, date, count, window)` with counts and windows of every kind. `rkeys`, `parses`: `occurrenceRkey` and `parseOccurrenceRkey`. `reads`: `readOccurrence` of records of every shape (placed by the value, the rkey or the URI; bare values; lists with junk), its `record` left out (it is the input). `device`: `withoutDeviceFields`. `paused`: `isPaused(c, now, pausedUntil)`. `slots`: `occurrencesFor`. `nexts`: `nextOccurrenceN` over pools with records of other ids that look like this one's. | `CheckinModelTests` |
| `js-checkin-states.json` | Europe/London. `pools`: one check-in id's records around a day, with records of other ids, of no id and of no value among them. `cases`: a drawn check-in (every kind, count, period and weekday list, paused or not, its own pauses), a device (times, windows past midnight and malformed), a pool, a day, a moment (its slots' times and a minute either side, the catch-up's noon, midnights, a started record's grace) and `opts` (`pausedUntil`, `pauses`, `later`), with `occurrenceStates`, `slotProgress`, `nextOccurrenceN`, `catchUpFor`, `nextOccurrence` and `startTarget`; the last quarter are `times` check-ins asked the morning after. `ranks`: `rankCheckins` of lists of check-ins (or the singleton, with its `pausedUntil` and `pauses`) with a device table, each answer's `i` its place in `list`. | `CheckinModelTests` |
| `js-checkin-streaks.json` | Europe/London. `pools` of denser runs, three cases a pool: `streak(c, records, new Date(now), opts)` (`atNow`) and `streak(c, records, day, opts)` with `opts.now` (`onDay`), `opts` holding a device, a `pausedUntil` and `pauses` or not. | `CheckinStreakTests` |
| `js-checkin-santiago.json` | `states` and `streaks` as above, fewer, built with `TZ=America/Santiago` around 4 to 6 April and 5 to 7 September 2026, where the clocks change at midnight (it is skipped in September and repeated in April). | `CheckinModelTests`, `CheckinStreakTests` |
| `js-checkin-queue.json` | `queueFor` and `progressFor` over one list of `trackers` (archived, connected, in a space, a counter, two that share a URI, the two spellings of é) and one table of `entries` (the decomposed é has none, so the port is asked for a key it holds only in the other spelling), with check-in tracker lists holding junk, occurrences of every shape, Later lists and days; `entries` is `none` or `empty` where the case was handed no table or `{}`. `asks`: `asksAgainAfterLogging` of each tracker. | `CheckinModelTests` |
| `js-checkin-merge.json` | `checkinFlowMerge.js`. `merges`: `mergeOccurrenceValues(local, server, base)` of two devices' copies and the copy last seen, with lists that overlap, junk in them, timestamps of every form (and falsy values, `true`, `{}` and `[]`, none of which is a time), finish times added, changed and removed, and keys merged nothing: `r` is the merged value. `sames`: `sameOccurrence(a, b)`. | `CheckinFlowMergeTests` |

## The check-in flow (`js-checkin-flow-*.json`)

Written by `ios/Tools/trackerkit-data/checkin-flow.mjs` for 04 §5.4:
`Util/Checkin/CheckinFlow.swift` against the web's own `checkinFlow.js`, in
Europe/London and en-US (the date words in en-GB too, where a row names
it). Each row is an input and what the JS made of it; `CheckinFlowTests`
(in `CheckinFlowTests.swift`, the bench's vectors, and
`CheckinFlowTests+JS.swift`, these rows) runs every row through
`Util/Checkin/JSCheckinFlowFixture.swift`, which reads a larger run from a
scratch folder when `TRACKERKIT_CHECKIN_FLOW_FIXTURES` names one
(`checkin-flow.mjs` exports `build(load, fail, times, seed)`). A number is
itself when it is a whole number JSON holds exactly, else the 16 hex digits
of its bits; a moment is whole milliseconds; an entry a result names is its
index in the list the case was handed, a record its rkey, and a tracker of
the preview account its place in that account's list (a URI that is none,
as it is). Date words are compared without commas, full stops and the kind
of space. The exporter stops when `checkinFlow.js` exports a name it does
not read.

The occurrence files read the preview account out of the `preview-*.json`
files above (`sources`: a file and a variant), as the bench reads it. The
bench builds `evening:3` and `evening:done` at 20:20, the files at 20:40 and
21:14; the exporter stops unless the two builds hold the same trackers,
entries, records, check-ins and device state, so 04 §5.4's vectors hold for
the files.

| File | What it holds | Read by |
|---|---|---|
| `js-checkin-flow-numbers.json` | A drawn pool of `trackers` (every substrate and input method, junk names, prompts, units, scales, ratings, presets, goals, vocabularies, categories, fields, steps) with their `entries` around 18 October 2026 (junk dates and values among them, some with no rkey), and fixed counters and amounts whose picks a draw seldom reaches. `statics`, per tracker: `cardKindFor`, `vocabularyOf`, `categoriesOf`, `ratingOptions`, `ratingWord` of nine values, `isWorkout`, `stepFor`, `weeklySumGoal`, `dailyTarget`, `countPicks`, `realValue` of each entry, `questionFor` and `noLabelFor` on seven days (and another kind), `footHintFor`. `days`, per tracker and probe day (one of them no day): `amountPicks`, `amountStart`, `weekSum` (and excluding the day, and the 17th), `cardMeta` for its kind and another, `runOfDays`, `weekSeries` with and without a `today` and `ratingWeekNote` of it, `lastNoteBefore` and `noteTitle`, `lastSessionBefore` (and excluding its first row), `dayEntry`, `gameSessionOn` (and excluding the last entry), `sessionRows` of the day's entries. `answers`: `answerReading` of each status over chosen entries, a previous session, a running clock, a day and today. | `CheckinFlowTests` |
| `js-checkin-flow-words.json` | `dayWords`: `dayWord`, `sameAsTitle` and `noteTitle` of day texts (real days, the clock-change Sundays, impossible days, other shapes) beside six todays, in en-US and en-GB; `dates`: `weekdayName` and `longDate`; `queueTitles`; `hints`; `keys` (`keysLine`); `numberWords`; `summaryLines`; `periods` (`challengePeriodWords`); `races` (`raceRank` of boards of every shape) and `raceTitles`; `laterWords` and `streaks` (`streakWords`) of every schedule; `privacy` (`privacySentence` of lists of names and visibilities); `sessionTimes` (`sessionTimesFor` around midnights and the clock changes); `clockOnCard`; `clockSessions` (`clockSessionFor` of readable occurrences over drawn sessions); `details` (`rowDetail`); `sameRows`; `rowChanges`; `takesNote`, `CARD_KINDS` and `APPENDING_KINDS`. | `CheckinFlowTests` |
| `js-checkin-flow-occurrences.json` | `sources`, the preview variants (`artboard`, `evening:2`, `random-due`, `count`, `no-checkins` at 20:20, `evening:3` at 20:40, `evening:done` at 21:14); `extra`, what each gets added (a game with matches, records and Later lists for the added check-ins, their devices) and the added check-ins (anytime with a game, a daily and a weekly count, two times a day, a live random one with junk among its trackers, games only, a paused one), which are asked on the `extraOn` sources only. `resolves`: `resolveOccurrence` of each check-in at forty moments around 17 to 20 October (a few with an account-wide pause till Monday 09:00): `[source, check-in, ms, paused, action, ...]`. `summaries`: `summaryOccurrence` of each id and an unknown one on four days. `claims`: `claimedOn` of each recent record's day, with and without `except`. | `CheckinFlowTests` |
| `js-checkin-flow-sequences.json` | Over the same sources and `extra`: `sequences`, `sequenceFor` of each check-in with no record and with each of its recent records, on its day and another, with Later lists and either order; `occEntries`, `occurrenceEntries` of each recent record for each of its trackers; `answers`, `answerReading` of those (with `lastSessionBefore` for a workout, a running clock for a time card) for the tracker's status and one other. | `CheckinFlowTests` |

## Leveling, datasets and journals (`js-leveling-*.json`, `js-dataset-*.json`, `js-journal-*.json`)

Written by `ios/Tools/trackerkit-data/leveling-dataset.mjs` for
`Util/Leveling` (`Leveling`, `LevelText`), `Util/Dataset.swift` and
`Util/Journal.swift` (04 §2.14, §2.17, §2.20, §5.13, §5.16, §5.19): each row
is an input and what the web's own `leveling.js`, `levelText.js`,
`dataset.js` or `journal.js` made of it, and a Swift suite runs every row.
The inputs are the specs' vectors, the check scripts' rows, lists of awkward
cases and draws from a seeded generator, so the files are stable; they
change only when one of those four modules, `metrics.js`, `analytics.js`,
`scale.js`, `dates.js`, `format.js`, `constants/kinds.js` or
`constants/schemes.js` does (the words of a date with the Node version, and
the `accounts` files and sections with the accounts they read). The exporter
stops when one of the four modules exports a name it does not read, when
`XP` gains or loses a key, and when a badge's test is no longer "one stat
has reached a number".

A number is spelled as in the `js-analytics-*` files: itself when it is a
whole number JSON holds exactly, else the 16 hex digits of its bits. An
instant is whole milliseconds since 1970. Each file's `about` says what its
rows hold. A row is only ever an input the Swift port is meant to answer as
the JS does; where the port is narrower on purpose the input is left out and
the exporter stops if one slips in (the `key` of a field, a rollup or a cell
that is not a string, or a field key that names a member of
`Object.prototype`; an entry's `date` that is not a string where a day is
read from it, or a day key V8 reads and is not `YYYY-MM-DD` (`2026/10/18`,
which its older parser takes after a dataset's best); a timestamp that
is a date to V8 in a form `JSDate.parse` does not read; a typed figure JSON
cannot hold once stored; a flag in a choice field; the step of a scale with
a fraction, which is `Math.pow`'s to the last digit; XP past 2^53; a record
the JS throws on). The hand-written tests beside each suite say what Swift
answers there.

| File | What it holds | Read by |
|---|---|---|
| `js-leveling-curve.json` | `leveling.js`'s tables and curve, zone-free: `xp` (the `XP` table, which `XPWeights` must equal key for key), `titles`, `badges` (each with the `stat` its test reads and the number it asks for, found by asking the test), `cumulative`, `levels` (`levelProgress`, `levelForXp` and `levelingFromXp` of totals at, beside and far from every boundary, up to 2^53), `titlesAt`, `unlocks` (`schemesUnlockedBetween` and `titleUnlockedBetween` of every pair of 25 levels), `nextScheme`, `xpOf` (`computeXp` and the badges earned over drawn stats), and `words`: `levelText.js#levelWords` in en-US. | `LevelingTests`, `LevelTextTests` |
| `js-leveling-words-de.json` | `levelWords` again, built with `LC_ALL=de_DE.UTF-8`: the figures are grouped with full stops. | `LevelTextTests` |
| `js-leveling-stats.json` | `deriveLeveling` over 118 accounts, in London: the eight rows of 04 §5.13 first (`what` names each), then drawn accounts with every substrate (and one this app does not know), entries by hand, by connection and backfilled, many a day, under a URI that is no tracker, under two trackers of one URI, with a record key that is empty or reads like a day, and with a `date` of every kind (a number, a list, `true`) on trackers whose streak is not read; streak goals of every cadence; projects with steps ticked by hand and linked. Each answer is the stats, the XP, its sources, the level, the title, the progress and the badges earned. | `LevelingTests` |
| `js-leveling-accounts.json` | `deriveLeveling` over two whole accounts: `models-fixture.json` at its moment, and each variant of `preview-london-2026-10-18T2020.json` at its moment (4160 XP, a best streak of 13: check-you), on 1 March 2027 (the same XP, no streak) and with one like more (4162: check-preview-social). The inputs are read from those files; this one holds the answers. | `LevelingTests` |
| `js-dataset-schema.json` | `dataset.js`'s schema half, zone-free: the constants; `slug`; `newField` and the order of its keys; `serialize`: tables of draft rows (check-tracker-models' first) with `serializeFields`, `numericFieldKeys`, `fieldsToRows` of the result, `serializeFields` of that, and `detailOf` of each row; `toRows`: `fieldsToRows` of stored fields as a record may hold them; `rollups`: `serializeRollups` of draft rollup rows; `rollupRows`: `rollupsToRows` of stored rollups and `serializeRollups` of those; `valid`: `isValidExpr`; `rating`: `ratingOptions`. | `DatasetTests` |
| `js-dataset-rows.json` | Its row half over 63 schemas, in London and en-US: three named ones (two names with one best and a name whose best comes twice; a field that shares the naming field's key; no rows), then 60 drawn ones, each with up to twelve rows. It holds for every row `fieldDisplay`, `fieldFigure`, `rowLine` (whole and without the first field), `rowToDraft`, `rowRollup` of every rollup and `measureValue`; for the schema `bestPerField`, `bestByName` at five limits, `blankDraft`, `fieldHead`, `fieldKeyLine`, `namingField`, `fieldScalesOf`, `rollupAstsFor` with `astVars`, `headlineMeasure`, `tableLayout`, `newestFirst` and `lastSession`; and three typed drafts with `draftToFields` and `missingRequired`. The drawn rows hold what a row should not and can: a value that is text, a cell twice, a cell with no key or for no field, a scalar among the cells, `fields` that is no list. | `DatasetTests` |
| `js-dataset-rows-gb.json` | For each case of the file above, in its order, what prints a number or a date, built with `LC_ALL=en_GB.UTF-8` (`15 Sept` for `Sep 15`). It holds the answers alone. | `DatasetTests` |
| `js-dataset-volume-<zone>.json` | `weeklyVolume` in `london` and `santiago`: weeks at each zone's changes of clocks in 2026 and away from them, as a Monday-to-Sunday week, as seven days, one day and none from the day itself, and with a key that is no day; and a last case whose values are text that reads as an infinity, where a day's sum is NaN and starts again from 0. The week before starts seven times 24 hours before the first day's midnight, so after the clocks go forward it holds eight days (04 §2.0.1). | `DatasetTests` |
| `js-dataset-accounts.json` | The row half over the dataset trackers of the two whole accounts (`models-fixture.json`'s `strength`, the preview account's `Strength`), by tracker URI, with the week of each account's moment and every row typed back (`draftToFields` of `rowToDraft`). | `DatasetTests` |
| `js-journal-composer.json` | `journal.js`'s zone-free half: the constants; `newestEntries` over lists with ties on the day, the time and the record key; `photosOf`, `keptPhotos`, `photoRoom` and `imagesForEdit` over `images` of every kind (six photos, more than an entry may hold, among them); `entryName`, `photoLabel`, `photoName`, `stepPhoto`, `composerBlocker`, `choiceOptions`, `deleteEntryWords` and `savedWords`. | `JournalTests` |
| `js-journal-days-<name>.json` | `dayHeading`, `journalItem` and `journalDays` (check-journalboard's thirty notes first), one file per zone and locale: `london` (en-US), `gb` (London, en-GB), `santiago` (the clocks skip midnight) and `utc`. `london` also holds the journals of `models-fixture.json`'s two lists, and `utc` those of the `journal` variant of `preview-utc-2026-10-18T2020.json`, whole and five to a page (`account`). | `JournalTests` |

The words of a date (a day's heading, the day in an entry's name, the date
after a best) are compared as date words are (04 §2.0.3): without commas,
full stops and the kind of space, which ICU versions disagree about, and
with `Sept` read as `Sep` after a best (CLDR 42 and later shorten September
that way in en-GB, and swift-corelibs-foundation's ICU does not yet).
Everything else is compared by code unit. Where this machine's time zone
database differs from Node's for London or Santiago between 2024 and 2028
(read from `js-small-dates-<zone>.json`'s `offsets`), a row of that zone
that differs is a warning.

**A larger run.** The committed files are one helping of draws. The suites
read a fixture from the folder the environment variable
`TRACKERKIT_LEVELING_DATASET_FIXTURES` names, when it is set and holds the
file (`JSLevelingDatasetFixture.load`), and then print how many comparisons
each made. `leveling-dataset.mjs` exports `names`, `zoneOf`, `localeOf` and
`build(name, { load, fail, times, seed })`; a script that calls `build` with
more `times` (each file in a process whose `TZ` and `LC_ALL` are the file's)
and writes the JSON to such a folder gives the same tests tens of thousands
of rows. Nothing of it is committed. `js-dataset-rows-gb.json` is read
beside `js-dataset-rows.json`, so build the two with the same `times` and
`seed`.

## Games (`js-games-*.json`)

Written by `ios/Tools/trackerkit-data/games.mjs` for `Util/Games`
(`Cricket`, `GameModel`, `Scorecard`) and `Model/GamePresets.swift` (04
§2.19, §5.18): each row is an input and what the web's own `cricket.js`,
`game.js`, `gameScorecard.js` or `constants/gamePresets.js` made of it, and a
Swift suite runs every row. The inputs are the specs' vectors, the check
scripts' rows (check-timeprojgame's NIGHT, GOLF and DARTS, check-tracker-models'
darts), lists of awkward cases and draws from a seeded generator, so the
files are stable; they change only when one of those four modules,
`analytics.js`, `scale.js`, `format.js` or `dataset.js` does. The exporter
stops when one of the four exports a name it does not read.

A number is spelled as in the `js-analytics-*` files: itself when it is a
whole number JSON holds exactly, else the 16 hex digits of its bits. Each
file's `about` says what its rows hold. A row is only ever an input the
Swift ports are meant to answer as the JS does; where they are narrower on
purpose the input is left out and the exporter stops if one slips in (a round
column whose key is not a string, a cell keyed by a list, an index that reads
as NaN, `rounds` or a side that is no list, an opponent or a date that is not
a string, a result named for a member of `Object.prototype`, rounds that
differ only in the order of their keys, a figure JSON cannot hold once
stored, an editor row's words that are not strings). The hand-written tests
beside each suite say what Swift answers there. A row id that
`tid.js#generateRkey` made is written as `#1`, `#2`, … in the order made; the
suites hand the ports a `makeId` that counts the same way.

| File | What it holds | Read by |
|---|---|---|
| `js-games-cricket.json` | `cricket.js` whole, zone-free: the tables, `faceValue` of 26 keys, `markGlyph` of 12 counts; 60 matches (04 §5.18's first, then matches at the edges of the rules, then drawn ones, a quarter of them long games at every target) played turn by turn through legal and illegal throws (marks past nine, fractions, text, a list, `Infinity`, keys for no target, cells with no key, scalars, rounds out of order, without an index or with `"2"`), each with both sides' marks, points, closed count and whether all are closed after every turn, `cricketDecided` and `deriveCricketResult`; each turn's `cricketTurnWords` and the whole match's `cricketGrid` for a pending turn and a thrower; and `marksWords`, `pendingWords` and `cricketTurnWords` of awkward inputs. | `CricketTests`, `GameScorecardTests` |
| `js-games-matches.json` | 44 game trackers in London and en-US: check-timeprojgame's three and check-tracker-models' darts with their benches' matches, then 40 drawn ones of every format (and `Solo`), entry mode, result mode and scoring rule (sum, last, mean, count, `max`, none, a key that names no column or a rollup, a scoring that is no object), with round columns of every type and scale, each with up to five matches played round by round. For each tracker `scoreScale`, `resultModeOf`, `scoreWord`, `totalUnit`, `isVersus`, `isCricket`, `roundFieldsOf`, `blankRound`, `gameLocks`, what no match reads, `liveMatchRkey`, `matchRecord`, `recordRows`, `headToHeadRows` and `recentOpponents` at four limits; for each match `matchTotals`, `matchReading` (also as the match in play), `matchWho` and `derivedResult` after every round, and its `roundRows`, `matchHead`, `oppName` and `readingOf` whole; and `endButton` whole. | `GameTests`, `GameScorecardTests` |
| `js-games-matches-de.json` | For each case of the file above, in its order, what prints a number (`bestText`, `recordRows`, `matchTotals`, `matchReading`, `roundRows`), built with `LC_ALL=de_DE.UTF-8`. It holds the answers alone. | `GameTests`, `GameScorecardTests` |
| `js-games-form.json` | The round form: `RESULTS`, `resultModes`, `draftResultMode` of every pair, `parseNumber` of 35 typed words; 51 sets of round columns (check-timeprojgame's NIGHT and GOLF first) with `blankRound` and three typed drafts each (the benches' drafts first), and for each draft, against someone and solo, `roundFromDraft`, `roundErrors`, `roundToDraft` of the round and `sideWords` of its sides; 30 stored rounds read back the same way; `restoreRoundOps` over 43 cases (the bench's three first); `scoreFieldOptions` of editor rows. | `GameScorecardTests` |
| `js-games-presets.json` | `GAME_TEMPLATES` whole, each config made; `toDraftRoundFields` of 26 lists of stored columns and editor rows (ids held and missing, `rating` objects whole and in part, bounds that are text or `null`), with `dataset.js`'s `serializeFields` of the rows and `detailOf` of each. | `GameScorecardTests` |

**A larger run.** The committed files are one helping of draws. The suites
read a fixture from the folder the environment variable
`TRACKERKIT_GAMES_FIXTURES` names, when it is set and holds the file
(`JSGamesFixture.load`), and then print how many comparisons each made.
`games.mjs` exports `names`, `zoneOf`, `localeOf` and `build(name, { load,
fail, times, seed })`; a script that calls `build` with more `times` (each
file in a process whose `TZ` and `LC_ALL` are the file's) and writes the JSON
to such a folder gives the same tests a quarter of a million comparisons.
Nothing of it is committed. `js-games-matches-de.json` is read beside
`js-games-matches.json`, so build the two with the same `times` and `seed`.

## Projects, completions and the number voices (`js-projects-*.json`)

Written by `ios/Tools/trackerkit-data/projects.mjs` for
`Util/Project/Project.swift`, `Util/Completions.swift` and the two number
voices of `Util/Readings.swift` (04 §2.18.1, §2.18.3, §2.11.1, §5.17,
§5.11): each row is an input and what the web's own `project.js`,
`completions.js` or `readings.js#fmtReal`/`#fmtShort` made of it, and a
Swift suite runs every row. The inputs are the benches' cases
(check-tracker-models' kitchen, check-timeprojgame's orders), lists of
awkward values and draws from a seeded generator, so the files are stable;
they change only when one of those modules, `goals.js`, `metrics.js`,
`analytics.js`, `format.js`, `scale.js`, `dates.js` or `constants/kinds.js`
does. The exporter stops when `project.js` or `completions.js` exports a
name it does not read. `projectSteps`, `projectProgress` and
`completionSnapshot` read the JS's own clock, so each is run with the clock
pinned to the case's moment, which the Swift takes as `now`.

A number is spelled as in the `js-analytics-*` files; an instant is whole
milliseconds since 1970, `null` for an Invalid Date. Each file's `about`
says what its rows hold. Left out, as the Swift is narrower there on
purpose: a `null` step where `resolveMilestones` or `projectSpan` reads one
(the JS throws), a `milestones` that is truthy and no list (the JS throws),
a stored date V8 reads in a form `JSDate.parse` does not, an entry value
that is not a number where a streak reads it. The hand-written tests beside
each suite say what Swift answers there.

| File | What it holds | Read by |
|---|---|---|
| `js-projects-steps.json` | 119 projects in London at 2026-10-18 20:20 (nine named, the kitchen first; then drawn ones with steps of every kind: orders of every kind of value, `done` truthy and not, weights above, at and below 0 and that are text, dates in every form both V8 and `JSDate.parse` read and values that are no date, items that are no object, links to a pool of trackers whose goals are met, short, cannot be told or are missing, and links that are no string), each against the pool with some trackers and some entry lists left out. For each: `resolveMilestones` with `linkedNote` of every row, `stepsInOrder` of the rows and of the stored list, `missingLinkCtx` and its warning, `projectSteps` with and without the context, `projectProgress` with the pool and bare, `projectSpan`. | `ProjectTests` |
| `js-projects-order.json` | `stepsInOrder` of 126 raw lists (the bench's four first), items that are no object and `null` among them. Zone-free. | `ProjectTests` |
| `js-projects-completions.json` | 14 accounts (goals of every kind, toggles with and without a goal, goals whose `type` is falsy, archived trackers, projects manual, linked and of nothing, a URI listed twice), each through six states of its entries, the clock moving a day on now and then and a list sometimes not loaded: each state's snapshot (`met` and `streaks` in insertion order), the events since the last, against an empty snapshot, and their titles; and `completionTitle` of hand-made events. | `CompletionsTests` |
| `js-projects-numbers.json` | `fmtReal` and `fmtShort` of 448 pairs of a number and a scale (04 §5.11's and every awkward one with every scale from -1 to 9, then stored figures read at their scale), en-US. | `ReadingsTests` |
| `js-projects-numbers-de.json` | The same inputs built with `LC_ALL=de_DE.UTF-8`, where 00 I-28's fix of `fmtShort` shows (the suite says which rows). | `ReadingsTests` |

**A larger run.** The suites read a fixture from the folder the environment
variable `TRACKERKIT_PROJECTS_FIXTURES` names, when it is set and holds the
file (`JSProjectsFixture.load`), and then print how many comparisons each
made. `projects.mjs` exports `names`, `zoneOf`, `localeOf` and `build(name,
{ load, fail, times })`; with `times: 20` (each file in a process whose `TZ`
and `LC_ALL` are the file's) the suites make about 57,000 comparisons.
Nothing of it is committed.

## A tracker's page head, kept days and your own records (`js-kept-page-*.json`)

Written by `ios/Tools/trackerkit-data/kept-page.mjs` for
`Util/Trackers/Kept.swift`, `OwnRecords.swift` and the head of
`TrackerPage.swift` (05 §2.5.1, §2.5.8, §2.16, §2.36, §5.5, §5.17, §5.18):
each row is an input and what the web's own `kept.js`, `ownRecords.js` or
`trackerPage.js` (its lines 1 to 289) made of it, and a Swift suite runs
every row. The inputs are the benches' trackers (check-trackers',
check-spaces'), lists of awkward values and draws from a seeded generator,
so the files are stable; they change only when one of those modules,
`project.js`, `goals.js`, `goalText.js`, `metrics.js`, `connection.js`,
`format.js`, `duration.js`, `scale.js`, `dates.js`, `spaceUri.js` or
`constants/kinds.js` does. The exporter stops when one of the three modules
exports a name it does not read. The private `lastDayWord` is cut out of
`trackerPage.js`'s source and run with its own imports. A project's linked
steps are judged by the goal engine, which `kept.js` hands no moment, so
every `kept.js` call runs with the clock pinned to its case's `now`, which
the Swift takes as `now`.

A number is spelled as in the `js-analytics-*` files; an instant is whole
milliseconds since 1970. Each file's `about` says what its rows hold. Left
out, as the Swift is narrower there on purpose: a `scale` that is not a
whole number from 0 to 6 (00 C-52), a word looked up in a table that names
a member of `Object.prototype`, a `foreignCopy` step that is a non-empty
string or list, a check-in that is not an object, an error status that is
not a whole number, an error of a fetch, a timeout, an abort or a page that
is not JSON whose words also carry an `HTTP nnn`, a number entry that is no
number on a tracker a project links to (04 §6 question 6), and a day key
V8 reads only by its fallback parser (`2026-10-1`; 01 §3.6).

| File | What it holds | Read by |
|---|---|---|
| `js-kept-page-head.json` | `sourceName` of 16 collections; `inSpace` and `visibilityOf` of 35 trackers (every visibility, a space by its address, its field, both or an empty field); `goalRowWords`, `latestPerDay`, `goalScopeOf`, `scopeWords` and `listWords` of 275 trackers (05 §5.5's fifteen first, Run, Water, Mood, the kitchen, the Scale four ways, the crew three ways; then drawn ones of every substrate, goal, cadence, period, scope, direction and aggregation, goals that are no object among them) and of 65 goals alone; `askedIn` of seven trackers (connected on two substrates, in a space by address and by field) against 156 lists of drawn check-ins (names with every spelling of `check-in`, ids and `paused` of every kind, `trackers` that is no list); `foreignCopy` of 46 records; `listWords` of ten input methods; `lastDayWord` of 144 keys around six moments near both changes of clocks. London, en-US. | `TrackerPageTests` |
| `js-kept-page-states.json` | `missingState` and `ownRecordsState` of 320 store states (every status, stamp and `online`, absent included) and of no store; `remoteReadFailure` of 795 errors: an `Error` with each of 17 statuses (none, 0, negative ones among them) and 43 messages (the resolver's own, `HTTP nnn` in every position and spelling), and a `TypeError`, a `SyntaxError` and errors named `AbortError` and `TimeoutError` with words that carry no status; and the plain values 05 §5.5 names. | `TrackerPageTests`, `OwnRecordsTests` |
| `js-kept-page-kept-london.json` | 14 drawn accounts (five to nine trackers of every substrate with drawn goals, some archived, projects with steps ticked and linked, one to a tracker gone) at seven moments in London (DD1's Sunday evening, the nights the clocks change, the F-models moment, a New Year), each over a week window, the week before or after, or a span that starts at no midnight, with a context that leaves some trackers out: `paceFor`, `keptOnDate` of eleven days with the context and without, `weekSummary` with and without, `keptOn`, `ledgerDays` and `ledgerRows`, and the zone's changes of offset. | `KeptTests` |
| `js-kept-page-kept-santiago.json` | The same, seven accounts at five moments in America/Santiago, whose clocks skip and repeat midnight. | `KeptTests` |
| `js-kept-page-singles.json` | `paceFor`, `keptOnDate` of eight days and `weekSummary` of the week of 200 single trackers in London at DD1's moment, on entries of every kind (values that are text, empty or `null`, dates that are no day). | `KeptTests` |

**A larger run.** The suites read a fixture from the folder the environment
variable `TRACKERKIT_KEPT_PAGE_FIXTURES` names, when it is set and holds the
file (`JSKeptPageFixture.load`), and then print how many comparisons each
made. `kept-page.mjs` exports `names`, `zoneOf` and `build(name, { load,
fail, times })`; with `times: 20` (each file in a process whose `TZ` is the
file's) the suites make about 143,000 comparisons. Nothing of it is
committed.

## A project's steps, links and drafts (`js-project-steps-*.json`)

Written by `ios/Tools/trackerkit-data/project-steps.mjs` for
`Util/Project/ProjectSteps.swift` (04 §2.18.2, §5.17): each row is an input
and what the web's own `projectSteps.js` made of it, and `ProjectStepsTests`
runs every row. The inputs are check-timeprojgame's records, lists of
awkward values and draws from a seeded generator, so the files are stable;
they change only when `projectSteps.js`, `project.js`, `trackerPage.js`,
`goalText.js`, `pace.js`, `goals.js`, `dates.js`, `trackerDraft.js`,
`spaceUri.js` or `constants/kinds.js` does. The exporter stops when
`projectSteps.js` exports a name it does not read, or changes its limits.
`stepsModel` without a `ctx.now` and `paceLine`'s `projectProgress` read the
JS's own clock, so each case runs with the clock pinned to its moment, which
the Swift takes as `now`. London, en-US.

Trackers are in the persisted form, entries `{ rkey, value }`, moments whole
milliseconds since 1970. Left out, as the Swift is narrower there on
purpose: a `null` step and a `milestones` that is truthy and no list (the JS
throws), a stored date V8 reads in a form `JSDate.parse` does not and a
number of milliseconds past the year 9999, a candidate name that is no
string (the JS's sort throws), a draft row whose `id` or `title` is no
string, and an edit's `dir` or `index` that is no whole number.

| File | What it holds | Read by |
|---|---|---|
| `js-project-steps-titles.json` | `clampStepTitle` and `renameStep`'s clamp of 123 titles (04 §5.17's, the limits at 199, 200 and 201 clusters and at 400 bytes, CJK, emoji sequences, Khmer stacks, every kind of space, then drawn); the line `linkedLine` makes of 120 goal labels (`goalWords`: the slash and the streak rewritten, word boundaries, digits that are not ASCII, spaces that are not U+0020), not done and done. | `ProjectStepsTests` |
| `js-project-steps-model.json` | `stepsModel`, `stepsMeta`, `finishByWords` and `paceLine` of 128 projects (check-timeprojgame's PROJECT and seven named, then drawn with steps of every kind and dates in every form, numbers and lists among them), at six moments, a third with a `ctx.now` of another, against a pool of 13 trackers with some left out and some entry lists not loaded. | `ProjectStepsTests` |
| `js-project-steps-links.json` | `linkCandidates` of 46 pools (check-timeprojgame's first; then drawn trackers of every substrate, archived, with goals of every kind or none, in two spaces by field and by address) from a public project, the project itself, two spaces and an empty space, with `linkedTitle` of each candidate; `canLinkFrom` of 48 pairs. | `ProjectStepsTests` |
| `js-project-steps-drafts.json` | 72 sequences of draft edits (check-timeprojgame's first, the 100-step cap, then 70 drawn: rows whose `done` is no bool, `doneAt` no string, `trackerUri` absent, `null`, empty or no string, keys the app does not know), 327 edits in all, with the draft and each row's `untitled` after every edit. | `ProjectStepsTests` |

**A larger run.** The suite reads a fixture from the folder the environment
variable `TRACKERKIT_PROJECT_STEPS_FIXTURES` names, when it is set and holds
the file, and then prints how many comparisons each test made.
`project-steps.mjs` exports `names` and `build(name, { load, fail, times
})`; with `times: 20` (in a process whose `TZ` is Europe/London) the suite
makes about 38,000 comparisons. Nothing of it is committed.

## Readings (`js-readings-*.json`)

Written by `ios/Tools/trackerkit-data/readings.mjs` for the readers in
`Util/Readings.swift` (04 §2.11, §5.11; unit 2g2): each row is an input and
what the web's own `readings.js` made of it, and `ReadingsTests` runs every
row. (The two number voices, `fmtReal` and `fmtShort`, are in
`js-projects-numbers*.json`.) The inputs are check-tracker-models' account
(`models-fixture.json`), the trackers its readings group and 04 §5.11 make,
the landing's sample week at check-welcome's moments, lists of awkward
values and draws from a seeded generator, so the files are stable; they
change only when `readings.js`, `kept.js`, `project.js`, `goals.js`,
`metrics.js`, `analytics.js`, `connection.js`, `format.js`, `duration.js`,
`scale.js`, `dates.js`, `landingSample.js` or `constants/kinds.js` does.
The exporter stops when `readings.js` exports a name it does not read. A
project's linked steps are judged by the goal engine, which readings.js
hands no moment there, so every call runs with the clock pinned to its
case's `now`, which the Swift takes as `now`.

A number is spelled as in the `js-analytics-*` files; an instant is whole
milliseconds since 1970; trackers are in the persisted form, entries
`{ rkey, value }`, feed rows as `FeedItem(row:)` reads them. Each file's
`about` says what its rows hold. Left out, as the Swift is narrower there on
purpose (Readings.swift's header): a tracker `scale` that is not a whole
number from 0 to 6 (00 C-52) and a `unit` that is no string, a word looked up in a table that names a
member of `Object.prototype`, a number entry's `value` that is text (04 §6
question 6) and a `date` that is no day key on a tracker the goal engine
reads, a dataset row's `fields` that is truthy and no list or holds `null`
and a project's `milestones` that is a non-empty string or an object (the
JS throws), a `date` for `runningTotal` that V8 reads only by its fallback
parser, and a feed row's words that are no string. Three answers the suite
reads in the Swift's own terms: a quick input that is none of the four is
`.value` (one that is no string, such as `["toggle"]`, is spelled as its
JSON), a typed figure past `Int` is nil, and a lone surrogate the JS
keeps where `firstWords` cuts a pair is dropped (the exporter drops it).

| File | What it holds | Read by |
|---|---|---|
| `js-readings-bench.json` | check-tracker-models' 16 trackers at its NOW, each with `trackerReading` with and without the context, `runningTotal` of twelve days (its week, day -9, -2, +1, -30 and `''`), `soloFigure` with three running clocks and without the context, `quickInputFor`, and for a number tracker `figureFor` of each entry and of none, `weekNumberFigures` of its week, `pickerBounds` at three ceilings and `numberWrite` of four values; `entryText` of each entry's feed row; then 11 trackers the readings group and 04 §5.11 make (Floss open four ways and connected, Gym four ways, All linked, Run in the current week); then `trackerReading` of the landing's sample week (ten trackers) at check-welcome's four moments. | `ReadingsTests` |
| `js-readings-drawn-london.json` | 10 drawn accounts (78 trackers of every substrate and input method, retired and unknown inputs and ones that are no string, goals of every kind, cadence and aggregation, guardrails of every kind, connections, archived ones, projects with steps ticked and linked; 1,051 entries over six weeks, some with fractional and negative values, dates that are no day where no goal engine reads them) at eight moments in London (the bench's, the nights the clocks change, month ends, a New Year, a leap day), each with a week window of now or a week either side and a context that leaves some trackers out or none at all: every reader above for every tracker, 23 `runningTotal` keys among them `''`, `garbage`, `2026-02-31` and `2026-13-01`, and `notYetToday`; and the zone's changes of offset. | `ReadingsTests` |
| `js-readings-drawn-santiago.json` | The same, 6 accounts (48 trackers, 627 entries) at five moments in America/Santiago, whose clocks skip and repeat midnight. | `ReadingsTests` |
| `js-readings-items.json` | `entryText` of 300 drawn feed rows against eleven trackers (milestones, substrates the row names or not, values of every kind, scales from -1 to 9, titles, notes and choices with runs of whitespace and emoji at the cut, dataset fields with text, choices and neither, results of every kind), then of seven figures against each of three trackers whose rating labels (`[]`, `[null]`, `{}`) or `inputMethod` (`["toggle"]`, `["rating"]`) are no strings; `itemReading` of 251 AppView rows; `typedStored` of 110 texts at seven scales (770 rows: signs, points and exponents in every place, digits that are not ASCII, `1e300`, `1e400`); `nextCeiling` of 40 pairs; and 20 time trackers whose entries' values are text, read by `trackerReading`, `runningTotal` and `soloFigure`. | `ReadingsTests` |

**A larger run.** The suite reads a fixture from the folder the environment
variable `TRACKERKIT_READINGS_FIXTURES` names, when it is set and holds the
file (`Util/JSReadingsFixture.swift`), and then prints how many comparisons
each test made. `readings.mjs` exports `names`, `zoneOf` and `build(name, {
load, fail, times })`; with `times: 20` (each file in a process whose `TZ`
is the file's) the suite makes about 99,000 comparisons. Nothing of it is
committed.

## Feed items and their words (`js-feed-item-*.json`)

Written by `ios/Tools/trackerkit-data/feed-item.mjs` for
`Util/Social/Feed/FeedItem.swift` (06 §2.1, §2.2, §5.0, §5.7): each row is an
input and what the web's own `feed.js` or `feedItem.js` made of it, and
`FeedItemTests` runs every row. The inputs are check-social-models' account,
lists of awkward values and draws from a seeded generator, so the files are
stable; they change only when one of those modules, `scale.js`,
`format.js`, `duration.js`, `spaceUri.js`, `game.js` or `constants/kinds.js`
does. The exporter stops when either module exports a name it does not
read. London; en-US except the de-DE file.

An item is spelled key by key: its numbers as in the `js-analytics-*` files,
its `tracker` and `entry` as their URIs. A text that held half of a surrogate
pair (a cut inside a pair) is written without it, and its row says so in
`lone`: the port leaves that half out (06 §6 item 3). Left out, as the Swift
is narrower there on purpose (the list is at the top of the module): an
entry with no `uri` and an empty `rkey`; a stored value an item hands on in
a field the port types (a `date`, a `name` or a `color` that is no string, a
`scale` that is no whole number, a `value` that is no number), whose
readings `texts` holds; two items of different trackers with one
`createdAt` where entriesByTracker's keys are not in the trackers' order
(06 §6 item 7); a count that is no whole number. A discovery row whose
`kind` is no substrate is in, marked: the JS hands the kind on, the port
reads the record's `$type`, then the URI (06 §2.2). An entry that
`entriesFromItems` gives `createdAt: null` is compared without that key,
which the port leaves out (06 §6 item 12); its `value: null` stays.

| File | What it holds | Read by |
|---|---|---|
| `js-feed-item-accounts.json` | 23 accounts (check-social-models' at NOW_SOCIAL, then 22 drawn: 109 trackers of every substrate, visibility and placing in a space, twins sharing a URI, 148 entries with dates, stamps, own visibilities, imports, rkeys shared, fields, results and photos of every kind, projects' steps done and not): `buildFeed`, `myFeedItems` with seven option sets (the gate on and off, `totalOf` answering words, `''` and `null`, `from` and `to`), and `feedItemFor` of each tracker's first entry. | `FeedItemTests` |
| `js-feed-item-texts.json` | 283 rows (06 §5.7's twelve, eleven at the edges: a cut inside a pair after a space at each length, texts exactly as long as the cut, a yes/no between 0 and 1, a row's `null` and 0 cells; then drawn with values and scales of every kind, words cut inside a surrogate pair, DIDs, stamps): `feedEntryText`, `feedDetailText`, `whoOf` three ways, `trackOf`, `clockOf`, `stampOf` of two stamps, `engagementWord`, `isTextPayload`, `isNotes`. | `FeedItemTests` |
| `js-feed-item-texts-de.json` | `feedEntryText` of the same draws' 129 number rows, built with `LC_ALL=de_DE.UTF-8`. | `FeedItemTests` |
| `js-feed-item-records.json` | `feedItemFromRecords` of 73 entries (06 §5.7's three, then drawn with trackers and profiles missing or partial and URIs of every form), `entriesFromItems` of 42 lists (06 §5.7's, one of rows holding `value: null` and `createdAt: null`, then drawn), `trackerFromRow` of 43 rows (9 whose kind is no substrate) and `runningItem` of 43 clocks. | `FeedItemTests` |

**A larger run.** The suite reads a fixture from the folder the environment
variable `TRACKERKIT_FEED_ITEM_FIXTURES` names, when it is set and holds the
file, and then prints how many comparisons each test made. `feed-item.mjs`
exports `names`, `localeOf` and `build(name, { load, fail, times })`; with
`times: 20` (each file in a process whose `TZ` is Europe/London and whose
`LC_ALL` is the file's) the suite makes about 280,000 comparisons. Nothing
of it is committed.

## The engagement gate, challenges and their notes (`js-challenges-*.json`)

Written by `ios/Tools/trackerkit-data/challenges.mjs` for the first part of
unit 2l: `Util/Social/Engagement.swift`, `Challenges/Challenge.swift`,
`Challenges/ChallengeReadings.swift` and `Groups/GroupsNotes.swift` (06
§5.4, §5.15, §2.9). Each row is an input and what the web's own
`engagement.js`, `challenge.js`, `challengeView.js` or `groupsNotes.js` made
of it, and a Swift suite runs every row. The inputs are the specs' vectors,
the check scripts' rows (check-social-models, check-moderation,
check-groups), a list of awkward cases and draws from a seeded generator, so
the files are stable. They change when one of those four modules does, or
`goals.js` or `trackerDraft.js` (the progress rows read the goal engine, the
draft rows the real `buildFields`); the date words are the engine's
(`toLocaleDateString`), so the readings files can also move with the Node
version. The exporter stops when one of the four modules exports a name it
does not read.

An argument or a key the JS was not given is a key left out (where the port
reads `undefined` and `null` alike, it is written `null`); a number is itself
when it is whole, else the 16 hex digits of its bits; an id `generateRkey()`
made is `*new*`. Each file's `about` says what its rows hold. The suites read
them through `Util/Social/Challenges/JSChallengesFixture.swift`, which reads
a larger run of the same exporter from a scratch folder when
`TRACKERKIT_CHALLENGES_FIXTURES` names one. Words that hold a date are
compared exactly, but for the three things ICU versions write differently in
one (`JSChallengesFixture.dateWords`): the kind of space, `Sept` for `Sep`,
and en-GB's comma after a weekday before its day.

| File | What it holds | Read by |
|---|---|---|
| `js-challenges-engagement.json` | `engagement.js`: each mode (the five, unknown, empty and near spellings) through `engagementLabel`, `engagementToSave`, `needsOwnerEdge`, `needsViewerEdge`, `engagementBlockedReason` and `engagementOptions`; `effectiveEngagement` of a record and a feed item; `ENGAGEMENT_OPTIONS`, `FOLLOWS_UNKNOWN`, `FOLLOW_WAITS`; 06 §2.10's 49 cells; `canEngage` over owners, viewers (signed out, empty, another case), modes and edges; `likeCountWithLocal` (the bench's rows, then 260 drawn, `known` and `unliked` among them). | `EngagementTests` |
| `js-challenges-model.json` | `challenge.js` in Europe/London at NOW_SOCIAL: `rankDescriptor`; `challengeLifecycle` over windows (dates alone, local datetimes, offsets, milliseconds, what is no date) and moments; `challengeProgressFor` over check-social-models' trackers and entries under eight windows and nine goals, and four projects, with the real `deriveGoalStatus`; check-groups' window case; `templateFromTracker` and `buildTemplate` of trackers; `templateFromDraft` and `buildTemplate` of drafts through the real `buildFields`; `metricFor` with and without serializers; `goalAggregation`; check-social-models' `compatibleTrackers` rows; `rankParticipants`. | `ChallengeTests` |
| `js-challenges-compatible.json` | `compatibleTrackers` of 70 drawn challenges, each over six trackers drawn near its template (input methods, units, scales, ratings, goals, columns and totals, visibility, archive and space), and thirty of them over a pool of fifty. | `ChallengeTests` |
| `js-challenges-readings.json` | `challengeView.js` in Europe/London and en_US: `clamp01`; `challengeWindow` over windows and moments (the clock changes, a day its month lacks, what is no date); `heroReading`, `readingText` and `paceLine` of the bench's statuses and drawn ones under each lifecycle and window, with `formatNum` and the duration voice; `valueFormatter`; `challengeCount`; `whenText`; `fmtDate` and `windowText`. | `ChallengeReadingsTests` |
| `js-challenges-readings-gb.json` | `fmtDate` and `windowText` again with `LC_ALL=en_GB.UTF-8` (`1 Oct`). | `ChallengeReadingsTests` |
| `js-challenges-new-york.json` | America/New_York: `fmtDate` and `windowText` (a date alone is the evening before), `challengeWindow`, and `challengeLifecycle` over the London file's windows. | `ChallengeReadingsTests`, `ChallengeTests` |
| `js-challenges-notes.json` | `groupsNotes.js`: `NOTE_MAX`; `mergeNotes` (check-groups' rows, then 90 drawn: public and space URIs, ones with no rkey, blank text of every kind of space, stamps that are no time, two keys only code units tell apart); `noteAuthor`; `notesPrivacy`. | `GroupsTests` |

## Groups, joining, starting one and the owner's edit (`js-groups-*.json`)

Written by `ios/Tools/trackerkit-data/groups.mjs` for the second part of
unit 2l: `Util/Social/Groups/Groups.swift`, `GroupsJoin.swift`,
`GroupsDraft.swift` and `Util/Social/Challenges/ChallengeEdit.swift` (06
§5.13, §5.14). Each row is an input and what the web's own `groups.js` or
`challengeEdit.js` made of it, and a Swift suite runs every row. The inputs
are the specs' vectors, check-groups' rows, a list of awkward cases and draws
from a seeded generator, so the files are stable. They change when one of
those two modules does, or `challenge.js` (joining reads
`compatibleTrackers`, a draft `templateFromTracker`), `format.js`,
`duration.js`, `dates.js`, `scale.js` or `labels.js`; the date words are the
engine's (`toLocaleDateString`), so the rules, join, draft and start files can
also move with the Node version. The exporter stops when either module
exports a name it does not read.

A key the JS was not given is a key left out; a number the readers take as a
figure is itself when it is whole, else the 16 hex digits of its bits (so NaN
and -0 survive), and a record value is written as JSON writes it. A moment is
whole milliseconds, built from a local wall time in the file's zone. An
edit's field set to `undefined` is `{ remove: true }`. The port's narrowings
(06 §2.8's build corrections) are left out of the draws. Each file's `about`
says what its rows hold. The suites read them through
`Util/Social/Groups/JSGroupsFixture.swift`, which reads a larger run of the
same exporter from a scratch folder when `TRACKERKIT_GROUPS_FIXTURES` names
one. Words that hold a date are compared as the challenges files' are
(`dateWords`), so the code's own commas and full stops are compared exactly.

| File | What it holds | Read by |
|---|---|---|
| `js-groups-words.json` | The small words: `ordinal` and `joinedCount` of numbers and strings, `peopleWords`, `memberWords`, `dayOf` and `dayIso` of strings, `tidTime`, the hash label through `challengeColor` (by URI and by name), `eyebrowFor`, `groupLine`, `copyWords`, `checkinWords`, `actionWords`; `NAME_MAX`. | `GroupsTests` |
| `js-groups-window.json` | Europe/London: `phaseOf`, `windowDays`, `whenWords`, `wholeMonth` and `joinable` over drawn windows (day keys, noon UTC, offsets, rolled days, what is no date) and 18 moments; `daysLogged` without and with misses over drawn entries. | `GroupsTests` |
| `js-groups-window-auckland.json` | The same in Pacific/Auckland, where a date part and the local day part ways. | `GroupsTests` |
| `js-groups-rules.json` | en_US: per drawn challenge `whatWords`, `ruleLine`, `ruleSentence`, `rowLine`, `boardNote`, `hasTarget`, `rankOrder`, `boardMeasure`, `joinSentence`, `qualifyWords`, `challengeColor`, `challengeGlyph`, `notInvited` for five viewers; `fmtFor` of fifteen figures under five kinds. | `GroupsTests` |
| `js-groups-rules-gb.json` | The same with `LC_ALL=en_GB.UTF-8`. | `GroupsTests` |
| `js-groups-boards.json` | D13's board and 150 drawn: `rankRows`, `gapWords` (defaults, a figure formatter, a days one), `standingFor` of the board and of a status with entries, `boardValue`, `boardSelfValue`, `togetherWords`. | `GroupsTests` |
| `js-groups-join.json` | en_GB: `joinModel`, `colorTrackerFor` and `challengeColor` of 90 drawn challenges (public, a group's, a personal space's) over trackers and check-ins drawn from a pool. | `GroupsTests` |
| `js-groups-draft.json` | en_GB: per drawn draft `metricOf`, `winOptions`, `targetKind`, `goalForWin`, `scratchTemplate`, `draftProblem` at each step, `draftBlocker`, `challengeFields` and `draftRule`. | `GroupsTests` |
| `js-groups-start.json` | en_GB: `SCRATCH_KINDS`, `sourceTrackers`, `goalForWin` of hand-made metrics, wins and targets, `bindsAsIs`, `takePartWords` and `setupLeaves` of each pool tracker under six drafts, `defaultDates` and `emptyDraft`, `groupChoices` (check-groups' rows and drawn names and keys). | `GroupsTests` |
| `js-groups-edit.json` | `challengeEdit.js`: `LOCK`, `othersJoined`, `targetField` and `targetToStored` of 120 drawn challenges, `editModel` and `editFields` of each at two moments and drawn drafts, `leaveModel` of drawn copies and participations. | `ChallengeEditTests` |

## The web's ids, scaled integers and space URIs (`js-ids-*.json`)

Written by `ios/Tools/trackerkit-data/ids.mjs` for `Util/SHA256`, `Base32`,
`TID`, `RecordKeys`, `Scale` and `SpaceURI` (01 §6.1 to §6.4, §6.7): each row
is an input and what the web's own function made of it, and a Swift suite
runs every row. The inputs are the specs' vectors, a list of awkward cases
and draws from a seeded generator, so the files are stable; they change only
when `src/utils/tid.js`, `scale.js`, `spaceUri.js` or `checkin.js` does.

A double is the 16 hex digits of its bits (`x`, `stored`, `real`), bytes are
hex (`b`, `h`), a number past 2^53 is a decimal string (`us`), and an
argument the JS was not given is a key left out (a scale `s`). Each file's
`about` says what its rows hold.

| File | What it holds | Read by |
|---|---|---|
| `js-ids-hash.json` | `sha256`: WebCrypto's SHA-256 (what `tid.js` asks for) of messages of every length from 0 to 130 bytes and the block edges up to 4097. `base32`: `tid.js#base32FromBytes` of 0 to 120 bytes. The function is private to `tid.js`; the exporter takes it from the file's text and checks it against `deterministicRkey`. | `SHA256Tests`, `Base32Tests` |
| `js-ids-keys.json` | `entryRkey`: `tid.js#deterministicEntryRkey(uri, date)`. `rkey`: `tid.js#deterministicRkey(input)`. `occurrence`: `checkin.js#occurrenceRkey(id, date, n)`, `null` where it refuses; the exporter stops if `backend/lib/push-schedule.js` answers a row differently. `checkinId`: `checkin.js#isValidCheckinId`. | `RecordKeyTests` |
| `js-ids-tid.json` | `tid.js#generateTid`: each of `sequences` is a fresh copy of the module with its clock id drawn as `clock` and `Date.now()` answering each step's `ms`. `tid` is what it returned and `us` the microseconds that TID holds. Single calls from 1970 to the last JS date (a 65-bit number from the year 2540), and runs where the clock stands still or goes back. | `TIDTests` |
| `js-ids-scale.json` | `scale.js`. `clampNumber` and `clampJSON`: what a scale clamps to (read through `toStored(1, s)`). `rows`: `toStored`, `fromStored` and `formatStored` of `(x, s)` as `stored`, `real` and `text`. `ints`: `formatStored(i, s)` of a whole number. `coerced`: the same three for a value `v` that is not a number, with `x` = `Number(v)`. | `ScaleTests` (`coerced` also checks `jsNumber`: `jsNumber(v)` is `x`) |
| `js-ids-space.json` | `spaceUri.js`: `isSpaceUri`, `parseSpaceUri`, `spaceOfUri`, `rkeyOfUri` and `shortSpaceLabel` of 700 whole and broken URIs (`uris`), `buildSpaceUri` and `buildSpaceRecordUri` (`build`, `buildRecord`), and `sameRepo` over two records' `space` (`sameRepo`; in `absent` the first record is `undefined`). `uriPairs`: `sameRepo` handed a tracker's URI and a challenge's, as `NewChallenge.jsx` hands them (`uris`, true for every pair, since a string has no `space`), beside the answer for the two records (`records`). | `SpaceURITests` |

## Rich text, the app's links and permalinks (`js-richtext-*.json`, `js-links-*.json`)

Written by `ios/Tools/trackerkit-data/links.mjs` for
`Util/Social/Share/RichText.swift`, `OG.swift` and
`Util/Routing/Permalinks.swift` (06 §5.2, §5.3, §5.18): each row is an input
and what the web's own function made of it, and a Swift suite runs every
row. The inputs are the specs' vectors, the check scripts' rows, a list of
awkward cases and draws from a seeded generator, so the files are stable.
They change when `src/utils/richtext.js`, `og.js`, `appLink.js`,
`permalinks.js`, `src/services/postService.js` or `api/share.js` does;
`js-richtext-host.json` and `js-links-share.json` also hold the engine's
reading of an address (`new URL`), so they can move with the Node version.

An argument the JS was not given is a key left out; `null` is `null`. Each
file's `about` says what its rows hold. The suites read them through
`Util/Social/Share/JSLinksFixture.swift`, which reads a larger run of the
same exporter from a scratch folder when `TRACKERKIT_LINKS_FIXTURES` names
one.

| File | What it holds | Read by |
|---|---|---|
| `js-richtext-posts.json` | `richtext.js`. `build`: `buildRichText(segments)`, a segment being a string, `null` or `{ text?, mention?, link?, tag? }`; `result` has no `facets` key when there are none. `clamp`: `clampPostText(text, max)`, most rows with a small `max` so the cut, the last space and the 0.6 line are inside a short string, and about fifty with a `max` below 1, which no caller passes and the JS answers all the same; `lone` says the JS text holds one more UTF-16 unit before its `…`, the first half of a pair the cut fell inside (only at -2 and below; 06 §2.15), which the row leaves out. `budget`: `postBudget(message, mentions, max)`, `handles` being each mention's handle (`null` for a mention that is `null` or has none). `embed`: `externalEmbed({ uri, title, description, image })`; `titleLone` or `descriptionLone` says the JS text ends with one more UTF-16 unit, the first half of a surrogate pair the cut fell inside, which the row leaves out (a Swift `String` cannot hold it; 06 §2.0.1). `composed`: `services/postService.js#sendComposedPost(agent, did, { message, mentions })`: the `text` and `facets` of the record it put, or `error` where it threw (`empty post`). | `RichTextTests` (`composed` is there for 03's `PostServiceTests` too) |
| `js-richtext-host.json` | `hosts`: `richtext.js#hostOf(s)`, which is `new URL(s).host`, or `s` itself where `parsed` is false. About 620 addresses: every scheme the URL standard knows and some it does not, each way of writing the slashes, a user, a port on both sides of 65535 and of the scheme's own, IPv4 in decimal, octal and hexadecimal, IPv6, `file:`, and what a host may not hold. Fifteen more rows, marked `idna`, have a host that is not ASCII or spells an `xn--` label: the standard runs those through IDNA and `RichText.hostOf` does not (06 §2.15), so they are listed and not compared. | `RichTextTests` |
| `js-links-og.json` | `origins`: what `appLink.js#appOrigin` makes of `VITE_APP_URL` (`env`). `og`: `og.js#ogImageUrl(params)`. `share`: `og.js#shareUrl({ ...params, ref })`. `app`: `appLink.js#buildAppLink({ ref, path, params })`. `params` is the object's entries in order and `origin` the page's origin (`""` for none). | `OGTests` |
| `js-links-share.json` | `sites`: for each `origin`, `rows` of a query `q` and where `api/share.js` sends a person who opens `<origin>/s?<q>` (`dest`). Where `throws` is true the handler threw, because the link's `to` is no address a browser can read, and `home` is where the same query lands with every `to` taken out, which is what `AppLinks.shareDestination` answers. About 700 queries: 06 §5.3's table, every spelling of another site (`//`, `/\`, a tab between slashes, dot segments, a user before the host), this site named, the four parameters of a sign-in, a `ref` inside `to`, and three more origins (one with a port, one an IPv4 address, one whose name is not ASCII, spelled `xn--` as a browser's origin spells it). Twenty-four rows marked `idna` have a `to` whose host is this site's only once IDNA has mapped it (fullwidth letters, a soft hyphen, the written-out name of the `xn--` site): `api/share.js` keeps the path (`dest`), and `AppLinks.shareDestination`, which runs no IDNA, reads another site and answers `home` (06 §2.21), so they are listed with both answers and not compared with `dest`. `q` never holds a raw `#`, tab or line break, which the request's own address would cut. | `OGTests` |
| `js-links-permalinks.json` | `permalinks.js`. `tabs`: `PROFILE_TABS`. `split`: `splitAtUri(uri)`. `recordPath`: `recordPathForUri(uri, suffix)`. `uri`: `recordUri(actor, nsid, rkey, space)`, `null` where a part of a record in a space is empty. `route`: `parseRecordRoute(p)`. `flow`: `isFlowPath(p, { firstRun, busy })`. `composer`: `composerForCollection(nsid)`. | `PermalinksTests` |

## Moderation, notifications and the effective profile (`js-social-basics-*.json`)

Written by `ios/Tools/trackerkit-data/social-basics.mjs` for
`Util/Social/Moderation.swift`, `Notifications.swift` and
`EffectiveProfile.swift` (06 §5.5, §5.6, §5.19): each row is an input and
what the web's own function made of it, and a Swift suite runs every row.
The inputs are the specs' vectors, the check scripts' rows, a list of awkward
cases and draws from a seeded generator, so the files are stable. They
change when `src/utils/moderation.js`, `notifications.js` or `profile.js`
does; the words of a day older than yesterday are the engine's
(`toLocaleDateString`), so the two notification files can also move with the
Node version. The exporter stops when one of the three modules exports a
name it does not read.

An argument or a key the JS was not given is a key left out; `null` is
`null`. Each file's `about` says what its rows hold. The suites read them
through `Util/Social/JSSocialBasicsFixture.swift`, which reads a larger run
of the same exporter from a scratch folder when
`TRACKERKIT_SOCIAL_BASICS_FIXTURES` names one.

| File | What it holds | Read by |
|---|---|---|
| `js-social-basics-moderation.json` | `moderation.js`. `types`: `REPORT_TYPES`. `failureWords`: `FAILURE_WORDS`. `block`: `blockWords({ following })`. `person`: `whoWords(p)`, `personWords(p)` and `ownerWords(p)` of `{ handle, name }` (`who`, `person`, `owner`): a handle with and without its `@`, space of every kind, the placeholder `Someone` and what only looks like it. `snippet`: `snippet(text, max)`, most rows with a small `max` so the cut, the last space and the half-way line are inside a short string, some with a limit no caller passes (0, negative). `target`: for a target `t` and a `viewer`, `canReportTarget(t, viewer)` (`can`), `reportSubject(t)`, `reportTitle(t)`, `reportDetail(t)` and `reportDraftKey(t)`: check-moderation's six targets, then every type with parts missing, empty or spelled another way. `failure`: `reportFailure({ status, code }, { online })`, every status against every code. `lone` on a row says the JS text holds one more UTF-16 unit, the first half of a surrogate pair the cut fell inside, which the row leaves out (a Swift `String` cannot hold it; 06 §2.0.1). | `ModerationTests` |
| `js-social-basics-notifications.json` | `notifications.js`, in Europe/London and `en_US`. `typeWord`: `TYPE_WORD`. `rows`: for a `trackerapp_notifications` row `n`, `notificationTime(n)` as `t` (whole milliseconds, `0` for a row with no time, `null` for NaN), `textFor(n)`, `targetFor(n)` and `clockFor(n)`: check-social-models' ten rows, a `record` of every kind of JSON, and each form a timestamp comes in (with `Z`, PostgREST's microseconds and `+00:00`, another meridian, no offset, a date alone, the epoch, and what is no time). `groups`: `groupByDay(items, now)`, a day's `rows` naming each row by its place in `items` (`i`) with its time (`at`): the first minutes of a day, both days the clocks change, a year's first day, a year that is not four digits (keys of unequal length, in the order plain text gives them), and days before 15 October 1582, which JS words in the Gregorian calendar all the same (`1000-01-01` is `Wednesday, January 1`). Every timestamp is one `JSDate.parse` reads (01 §3.6) or one V8 calls NaN; the exporter stops on any other. | `NotificationsTests` |
| `js-social-basics-notifications-gb.json` | `groups` again, built with `LC_ALL=en_GB.UTF-8` (`locale`): the words of a day older than yesterday are the locale's (`Thursday 15 October`). | `NotificationsTests` |
| `js-social-basics-profile.json` | `profile.js`. `limits`: `DISPLAY_NAME_MAX` and `BIO_MAX`. `rows`: `effectiveProfile(value, session)` as `r`, for a profile record's `value` and the Bluesky side `session`. A row marked `coerced` has a record whose name or bio is not a string, or whose avatar or banner is not an object: `js` is what the JS answered (it hands the value on as it is) and `r` its answer for the record as a typed lens reads it, with that field missing, which is what `EffectiveProfile.resolve` answers; `hasCustom` is the same in both. | `EffectiveProfileTests` |

## The leaves of 05: connections, the Trackers list, folders, Quick Log, entries, the landing's week (`js-leaves-*.json`)

Written by `ios/Tools/trackerkit-data/trackers-leaves.mjs` for the modules of
05 that lean on nothing else in 05 (05 §4.2 step 1, §5.15, §5.17):
`Util/Connections/Connections.swift`, `Util/Trackers/BoardGroups.swift`
(`TrackerList`), `FolderMembers.swift`, `QuickLog.swift`,
`EntryGuardrails.swift`, `EntryActions.swift`, `Util/You/YouNotifications.swift`,
`Util/FirstRun/FirstRunProfile.swift`, `Util/Emoji/EmojiCatalog.swift` and
`Util/Landing/Landing.swift` (`LandingSample`). Each row is an input and what
the web's own function made of it, and a Swift suite runs every row. The
inputs are the specs' vectors, the check scripts' rows, a list of awkward
cases and draws from a seeded generator, so the files are stable. They
change when one of those JS modules does. The exporter stops when a module
exports a name it does not read.

An argument or a key the JS was not given is a key left out; an answer that
is `undefined` is `undef: true`, so `null` can be told from it; a moment is
whole milliseconds since 1970. Each file's `about` says what its rows hold.
A record in a row is as the JS holds one, `{ substrate, uri, rkey, space?,
value }` for a tracker and `{ rkey, value }` for an entry. The suites read
them through `Util/JSLeavesFixture.swift`, which reads a larger run of the
same exporter from a scratch folder when `TRACKERKIT_LEAVES_FIXTURES` names
one.

Where the port is narrower than the JS on purpose, the row says so and holds
both sides, or the exporter keeps the input out and stops if one slips in:

- A timestamp only V8's older parser reads (`May 1, 2024`, `2024/05/01`): the
  row is marked `v8`, `r` is the JS's day, and the port has none (01 §3.6).
  Every other timestamp is one `JSDate.parse` reads or one V8 calls NaN.
- A path that reads what a value inherits, or a character of a string
  (`text.constructor`, `text.0`): `getByPath` reads an object's keys, a
  list's items and `length` alone (00 C-52). The `paths` rows marked `beyond`
  are those, with what the value holds itself as the answer; no other row
  uses such a path.
- A day's figure past what a record stores (a sum beyond an `Int`, or not
  finite): the row lists the day under `left`, and the port leaves it out.
- A cut inside a surrogate pair (a preview, initials): the row holds the
  text without the lone half and says so (`lone`).
- A toast `deleteEntry` hands no time: the port hands the time the web's
  toast store then keeps it up (`stays`), not nil (00 §3.12).

| File | What it holds | Read by |
|---|---|---|
| `js-leaves-connection.json` | `connection.js`, in Europe/London. `knownSources`, `filterOps`: `KNOWN_SOURCES`, `FILTER_OPS`. `sources`: `knownSource(c)?.name`, `usualDateField(c)`. `trackers`: `hasConnection`, `countsRecords` and `unitFor(t, n)` of trackers whose `connection`, `metric` and `unit` are of every kind. `paths`: `getByPath` over a post, a play and values that are no object. `dates`, `localDates`: `recordLocalDate(rec, field)` and `localDateOf(iso)`: each form a timestamp comes in, a number, a list, the fallbacks to `createdAt` and `indexedAt`, a field that is there but empty. `filters`: `matchesFilters` of every record against every list of conditions (`matches[i][j]`), lists with a `null` or a value that is no condition among them. `flatten`: `flattenPaths`, the record given as text so that its key order is the JS's. `pools` and `derive`: `deriveEntries(records, connection, scale, { since })` as `[date, value]` pairs, check-connection's cases and three pools of records (posts, plays, and what else a collection can hold) read by many connections each. `clean`: `cleanConnection(draft)`. `nsid`: `looksLikeNsid`. `windows`, `previews`: `previewWindowStart` and `summarizePreview` (with `summarizeEntries`). | `ConnectionTests` |
| `js-leaves-connection-los-angeles.json` | `dates`, `localDates`, `pools`, `derive` and `windows` again, built with `TZ=America/Los_Angeles`: a record's day is the device's local day. | `ConnectionTests` |
| `js-leaves-trackers.json` | `trackers.js` and `folders.js`. `lists`: a store's `trackers` and `folders` (the folders of check-tracker-models first, then drawn ones: archived trackers, two trackers with one URI, folders with no name, no members, members that are gone, a challenge, a space's descriptor), and for each `groupTracks` with and without a folder filter, `archivedTracks`, `trackerFolders`, `isSpaceDescriptor`, `folderWords`, `seedMembers`, `folderCandidates`, and for a list of `members`: `shownMembers`, `outsideMembers`, `moveMember` and `setMember`. A tracker is named by its place in `trackers`. `query`: `matchesQuery` of every tracker against every query (`matches[i][j]`): capitals, accents typed two ways, a final sigma, a dotted capital I, every kind of space. `challenges`: `isChallengeUri`. | `BoardGroupsTests`, `FolderMembersTests` |
| `js-leaves-quicklog.json` | `quicklog.js`. `modes`: `QL_MODES`. `normalize`: `normalizeQuickLog(raw)` of whatever a record can hold; a folder that had no id is written `new0`, `new1`, ... where the JS made a TID. `states` and `ops`: arrangements as the store holds them, and each query and change on them by `op` (the file's `about` lists them); `referenced` is the Set's values in the order they were added. The last five arrangements hold one spelling of a URI where the other is asked for, removed, live or its neighbour in a folder (a composed and a decomposed é, K and the Kelvin sign, a Hangul syllable and its jamo: two URIs each to the JS), with the moves inside their folders, and the suite compares every answer as written, since Swift's `==` calls each pair one string. `taps`: `tapOptions` and `resolveTap` for each substrate and input method. | `QuickLogTests` |
| `js-leaves-entries.json` | `guardrails.js` and `entryActions.js`, in `en_US`. `guardrails`: `checkGuardrail` and `hasGuardrail`, bounds of every kind. `trackers`: the trackers the rest names by rkey. `edits`: `editTargetFor`, every tracker against every entry and every `{ milestoneId, item }`. `actions`: `deleteActionFor`. `photos`: `photoCount`. `words`: `deletedWords`. `liveEntries`, `live`: `liveEntryFor`. `readings`: `readingOf`, every tracker against values of every kind. `deletes`: `deleteEntry` with the store calls, the toast and the confirm handed in recorded: what it returned, what it called and with what, what it said, what the confirm was told, and the Undo's `restoreEntry` once pressed. A toast has the arguments the JS handed it (`ttl` left out where it handed none) and `stays`, how many milliseconds `state/toastStore.js#pushToast` keeps a toast handed those arguments (the delay of the timer it starts): the port hands its toast `ttl`, and `stays` where there is none, because to `ToastCenter.push` no time is a toast that stays. `stays` with an action is there for K3.3's `ToastCenter` too. | `EntryGuardrailsTests`, `EntryActionsTests` |
| `js-leaves-people.json` | `notifications`: `youNotifications.js` (in Europe/London): `notificationTitle(n, name)`, `notificationQuote`, `notificationMeta` (new and not) and `actorInitials` of rows of every type, with handles whose capitals are not one letter for one (`ß`, `ﬁ`, `ǆ`). `notFound`, `inviters`, `writes`: `firstRunProfile.js`'s `isRecordNotFound`, `inviterName` and `inviterHandle`, `profileWrite` (the probe reads the network and is not here). `glyphs`: `emojis.js#isEmojiGlyph`. `catalogue`: what `emojis.js` exports, to hold `Resources/emojis.json` against: each category's id, label, icon, count, first and last entry; `ALL_EMOJIS` by its length, first and last entry and every 97th emoji; `SUGGESTED_EMOJIS`. | `YouNotificationsTests`, `FirstRunProfileTests`, `EmojiSearchTests` |
| `js-leaves-landing-london.json`, `js-leaves-landing-los-angeles.json` | `landingSample.js`, one file per zone. `did`, `time`: `LANDING_WEEK_DID`, `LANDING_TIME`. `moments`: `[now, landingMoment(now)]` for 220 visits: check-welcome's, a Sunday through its hours, the days the clocks change, and draws across two years. `weeks`: `buildLandingWeek(now)` at 160 moments (visits, and the moments of visits) by its digest, the SHA-256 and byte count of its JSON with every object's keys sorted, with its entry and occurrence counts. `landing-weeks-london.json` holds four weeks whole. | `LandingTests` |

## The catalogues of 05: presets, emoji search, glyphs, first run's ideas (`js-catalogues-*.json`)

Written by `ios/Tools/trackerkit-data/trackers-catalogues.mjs` for 05 §4.2
step 2 (§5.7, §5.12, §5.13): `Model/OnboardingPresets.swift`,
`Util/Trackers/PresetShape.swift`, `Util/Emoji/EmojiSearch.swift`,
`Util/Trackers/TrackerGlyph.swift` and `Util/FirstRun/FirstRunIdeas.swift`.
Each row is an input and what the web's own function made of it, and a Swift
suite runs every row. The inputs are the specs' vectors, the check scripts'
rows (`check-glyphs.mjs` whole), a list of awkward cases and draws from a
seeded generator, so the files are stable. They change when one of those JS
modules does, or the preview fixtures' trackers do. The exporter stops when
a module exports a name it does not read.

An argument or a key the JS was not given is a key left out; an answer that
is `null` is `null`; a moment is whole milliseconds since 1970. Each file's
`about` says what its rows hold. The suites read them through
`Util/JSCataloguesFixture.swift`, which reads a larger run of the same
exporter from a scratch folder when `TRACKERKIT_CATALOGUES_FIXTURES` names
one.

Where the port is narrower than the JS on purpose, the row says so, or the
exporter keeps the input out and stops if one slips in:

- `getPreset('toString')` and the like find what every JS object inherits:
  the row is marked `inherited`, and the port has no such preset.
- `buildPresetFields` throws on a list key that is no list and on a deadline
  that is no date; the port does not, and no row holds one. A goal target
  that is no number is NaN, which JSON cannot hold: the row says `nanTarget`
  and leaves `targetValue` out, and the port's value is a NaN (written as
  `null`, as `JSON.stringify` writes it).
- A draft or a challenge is given with the kinds of value the typed port can
  hold: a draft's substrate and input method are values of the enums or
  empty, and a challenge's substrate is text.

| File | What it holds | Read by |
|---|---|---|
| `js-catalogues-presets.json` | `constants/onboardingPresets.js` and `presetShape.js`. `order`, `presets`, `personas`, `essentials`: `Object.keys(PRESETS)`, `PRESETS`, `PERSONAS`, `ESSENTIALS`, to hold `Resources/onboarding-presets.json` against. `labels`: `LABEL_IDS`. `lookups`: `getPreset(id)` and `getPersona(id)` by the id of what they found. `shapes`: `shapeOf({ substrate, inputMethod })` for every pair, known and not; `catalogueShapes`: of each preset; `personaShapes`, `drawnShapes`: `personaShape` of each persona and of drawn lists of ids. `built`: `buildPresetFields(preset)` with the clock at `now` (20:20 on 18 October 2026, London): every catalogue preset, every first-run idea's, targets and deadlines whose rounding tells `Math.round` from a tie away from zero and a cut to the millisecond from a rounding, then 300 drawn presets whose keys are missing, empty or of another kind (scales written as text, goals of every shape, connections, columns that are no object). | `OnboardingPresetsTests`, `PresetShapeTests` |
| `js-catalogues-emoji.json` | `emojiSearch.js`. `limit`: `SEARCH_LIMIT`. `search`: `searchEmojis(q, limit, minScore)` as `{ total, emojis }`: 05 §5.12's queries, queries that are not plain words (capitals, accents, other scripts, punctuation, emoji and pieces of emoji), limits and scores no caller passes, two queries wider than the limit in full, then draws from the catalogue's own words and emoji. `suggest`: `suggestEmojis(text, limit)`: 05 §5.12's, awkward texts, every preset's name and blurb, then draws. | `EmojiSearchTests` |
| `js-catalogues-glyphs.json` | `trackerGlyph.js`. `glyphs`, `fallback`, `emoji`, `names`, `input`, `substrate`: its tables (`names` holds each pattern's source and flags). `parts`: `emojiParts(icon)` and `glyphForEmoji(icon)`: 05 §5.7's cases, space of every kind, modifiers and joiners in every place, the ends of each range of modifiers and what lies just outside them, each table key bare and with a selector, then drawn sequences. `picker`: `glyphForEmoji` over every emoji of the picker. `forName`: `glyphForName(name)` for about 1400 names: check-glyphs' and the fixtures', the edges of each pattern (plurals, word boundaries, one space or two, every kind of space, the words a lookbehind shuts out), letters that are not ASCII, then drawn names. `patterns`: the syntax the ten patterns are written with, in 66 smaller ones, each against 125 texts: `matches[i]` has a `1` or a `0` a text, `1` where `new RegExp(sources[i], 'i').test(text)`. They hold `NamePattern`, the port's own matcher, to V8. `trackers`: `glyphNameFor(t, { kind })`, check-glyphs' cases in its order, records whose keys are not text, connections of every kind, then draws. `fixtures`: every different tracker of the preview account (all variants), its space and the people around it, with its card kind, glyph and `colorIdOf`. `drafts`: what `draftAsTracker` reads of a draft, the tracker it makes and its glyph: New tracker's kinds as `pickKind` makes them, each fixture tracker's settings draft, each preset's and idea's `draftFromIdea`, then draws. `challenges`: `challengeAsTracker(v)` and its glyph. | `TrackerGlyphTests` |
| `js-catalogues-ideas.json` | `firstRunIdeas.js`. `ideas`, `groups`: `IDEAS` and `ideaGroups()` whole. `made`: for each chip, the tracker it makes at `now`: `fields` (`trackerDraft.js#presetFields`), `seeded` (`firstRun.js#seedItemsFor`, 05 §5.13.1's last column), the glyph of each and the chip's `shapeOf`. `names`: `customName(text)` and the id of `customIdea(text)`: every kind of space, 64 code points, first letters whose capital is two letters or lies outside the BMP. `index`: the ids of `ideaIndex(extra)`. `finds`: `findIdea(text, index)` by id, every idea by its own label typed four ways. | `FirstRunIdeasTests`, `TrackerGlyphTests` (`made`); `fields` and `seeded` are there for 05 §4.2 steps 4 and 6 too |

## The shell: addresses, the gate, the shell's words and sign-in (`js-shell-*.json`)

Written by `ios/Tools/trackerkit-data/shell.mjs` for `Util/Routing/Paths.swift`
and `PageTransition.swift`, `Util/Shell/GatePhase.swift`, `SyncWords.swift`,
`OverlayQueue.swift`, `KeyboardRules.swift` and `Theme.swift`, and
`Util/Auth/AuthWords.swift` and `PDSHosts.swift` (11 §2.1, §2.2, §2.6, §2.8,
§2.12, §2.13, §2.15, §2.18, §11): each row is an input and what the web's own
function made of it, and a Swift suite runs every row. The inputs are 11's
vectors, check-shell's and check-welcome's rows, a list of awkward cases and
draws from a seeded generator, so the files are stable. They change when
`src/app/nav.js`, `gate.js`, `routes.jsx`, `BootScreen.jsx`,
`pageTransition.js`, `syncWords.js`, `overlays.js`, `keyboard.js` or
`theme.js`, `src/utils/onboarding.js` or `friendsProfile.js`,
`src/screens/auth/authWords.js` or `src/config/pdsHosts.js` does.
`js-shell-auth.json` also holds the engine's reading of an address
(`new URL`), and `js-shell-paths.json` React Router's matching of one, so
those two can move with the Node version and with `react-router`.

An argument the JS was not given is a key left out; `null` is `null`. Each
file's `about` says what its rows hold. The suites read them through
`Util/Shell/JSShellFixture.swift`, which reads a larger run of the same
exporter from a scratch folder when `TRACKERKIT_SHELL_FIXTURES` names one.

| File | What it holds | Read by |
|---|---|---|
| `js-shell-paths.json` | `nav.js`. `constants`: every `*_PATH` it exports; `movers`: the five paths its movers write inline. `kinds`: `recordKind(nsid)`. `built`: each path builder (`fn`) with its arguments by name. `mine`: `isMe(actor, me)`. `addresses`: about 500 addresses `p` (check-shell's, 11's, the legacy paths in every spelling, crafted ones, drawn routes and, one draw in seven, the words and marks of a path in any order) with every reading of each, an answer that is null left out: `pub` `publicPageOf(p)`; `view` `gate.js#signedOutView(p)`; `flow` `flowOf(p)`; `shape` `BootScreen.jsx#shapeOf(p)` (a place is its own path; left out on the rows where the JS throws: a `?` or `#` left in the path, then a tab that does not decode); `target`, `suffix`, `section` and `to` for `recordTarget(p)` (no `target` is NotFound, `redirect` is a folder); `redirect`, where `app/routes.jsx` sends `p`, as React Router itself matches it against the route table read from that file; `tab` `tabForPath(p, me)` for `{ did: "did:plc:me", handle: "me.test" }`; `holds`, true where `overlays.js#holdsCompose(p)` holds the composer with nothing open. `tabs`: `tabForPath(p, me)` for nine other accounts (a DID alone, a handle alone, an empty DID, none), on every address where one of them changes the answer and a draw of the rest. `profileTabs`: `friendsProfile.js#profileTab(param)` and whether it is a list of people, which `publicPageOf` and `shapeOf` ask. `bootPlaces`: `BootScreen.jsx#PLACES`. `redirects`: `routes.jsx`'s `REDIRECTS`, then the two ways in. `me` is always `{ did, handle }`: the exporter stops if the JS answers differently for the bare DID. | `PathsTests`; `GatePhaseTests` (`view`, `shape`); `OverlayQueueTests` (`holds`) |
| `js-shell-transitions.json` | `pageTransition.js`. `places`: `PLACE_PATHS`. `steps`: `NEW_TRACKER_STEPS` (held to `trackerForm.js`). `kinds`: `transitionFor(from, to, { action, me })`, 400 pairs: check-shell's and 11 §2.18's, then pairs drawn from a pool of pages of every sort, half of them within one place. `same`: `sameScreen(from, to)`, each pair both ways round. | `PageTransitionTests` |
| `js-shell-gate.json` | `gate.js`. `phases`: `GATE_PHASES`. `phase`: `gatePhase` and `awaitingFirstLoad` for every store a signed-in session can meet (four statuses, with and without `loadedAt` and `settledAt`, five things it can hold, online and off, the backend reachable or not, a replay open or not: 640 rows) and a few for a session that is not signed in. `needs` and `looks` are what `utils/onboarding.js#needsOnboarding` and `looksFirstRun` answered for the same store: `GatePhase.of` is handed `looks` with the store's other facts, and what it makes of them (`GatePhase.needsOnboarding`) is held to `needs`. A flag is written only where it is true. `flowBoot`: `flowBootShape`, all 16 cases. `chrome`: `bootChrome`, for no store, no preferences, a record without `onboardedAt`, an empty one and a date. | `GatePhaseTests` |
| `js-shell-words.json` | `sync`: `syncWords.js`'s `syncWords`, `syncShown` and `connectionOf` over every state. `overlays`: 16 scripts of calls to `overlays.js` (a fresh copy of the module each), with what each call answered and the store after it; the first is check-shell's own run. `keys`: `keyboard.js#keyName`, and whether a plain press reaches the layers with the Keyboard shortcuts setting on and off. `presses`: `keyboard.js#onKeyDown` against a fake document, as check-shell runs it: 420 presses, each rule alone and in pairs for five keys, then draws; `set` names what is true of the press. `layers`: stacks of layers that take a key, pass it down or do not bind it, with the layers asked and whether one took it. `theme`: `theme.js`'s `THEME_KEY`, `THEME_CHOICES` and `PAGE_COLORS`, and `resolveTheme(choice)` on a light and on a dark device (a fake `matchMedia`). | `SyncWordsTests`, `OverlayQueueTests`, `KeyboardRulesTests`, `ThemeTests` |
| `js-shell-auth.json` | `authWords.js`. `words`: `SIGN_IN_WORDS`; `noHandle`; `appName`. `errors`: `signInErrorWords(raw)`: each rule's words in every spelling, and letters that only look like a match. `handles`: `cleanHandle(raw)` and `handleProblem(raw)`. `returns`: `returnPathFor(path)`, 420 paths: check-shell's, check-welcome's and 11 §11.1's, the sign-in pages in every spelling, what a browser's reading changes (dot segments, `\`, tabs, what a path may not hold), queries as `URLSearchParams` writes them again, addresses that name a host, then draws. Rows marked `idna` name a host that is not ASCII or spells an `xn--` label: the standard runs those through IDNA and `WebURL` does not (06 §2.15); `refused` says whether a browser refuses that address outright, the one case where the two may differ, so those rows are listed and not compared. `hosts`: `config/pdsHosts.js`'s `PDS_HOSTS`, whole. | `AuthWordsTests` |

## The design system's pure half (`js-design-*.json`)

Written by `ios/Tools/trackerkit-data/design-pure.mjs` for
`Sources/TrackerKit/DesignTokens/` (10 §5, §9, §10, §13): `DesignMetrics`,
`StepValue`, `ChartGeometry` and `A11yText` with `DesignStrings`. A row is
what a primitive of `src/ui/` was given and what it answered. The module
renders the web's own components and reads their markup back, so a chart's
text, a control's name and a bar's height are the component's, not a second
copy of its code; the three number inputs' rounding and reading, which only
run on an event, are taken from the files' text (`ios/Tools/README.md` has
the how). The rows are the spec's vectors, a list of awkward cases and draws
from a seeded generator, so the files are stable; they change when a
primitive's maths or words do. Each file's `about` says what its rows hold.

A double a function or a component is handed is the 16 hex digits of its
bits, so a row's input is exact on every platform, can be NaN, an infinity
or -0, and no suite asks a JSON reader what a decimal means: every number of
`js-design-step.json`, and in `js-design-charts.json` and
`js-design-text.json` a chart's values, the ends of its scale, a pending
amount, a baseline, a ring's value and target, a segment's value, a total
and a clock's seconds. A whole number that counts or names something (an
index, a day, a level, a length) is a JSON number, and so is a token of
`js-design-metrics.json`, which is the short decimal `tokens.css` writes. A
number a chart drew is the text it wrote into the markup (`"43.75"` of
`height:max(8px, 43.75%)`), which is how JS prints the double: a suite
prints its own with `jsNumberString` and compares the strings. A prop the
component was not given is a key left out. All four are zone-free (built in
Europe/London, en_US: `toLocaleString` groups a level's XP in en-US).

| File | What it holds | Read by |
|---|---|---|
| `js-design-metrics.json` | `src/ui/tokens.css`: every declaration of the `Radius`, `Space`, `Sizes`, `Layers` and `Motion` groups of `:root`, in order, as `{ token, px }`, `{ token, ms }`, `{ token, number }`, `{ token, bezier: [x1, y1, x2, y2] }`, `{ token, clamp: [px, vw, px] }` or `{ token, env }`; `reducedMotion`, what the `prefers-reduced-motion` block sets (`{ token, var }` names the token it becomes). | `DesignMetricsTests` |
| `js-design-step.json` | `decimals`: `decimalsOf(x)`. `round`: `clamp(v)` at a `step`, `min` and `max` (`null` is no bound), with both sides of every tie the two `toFixed` calls are there for. `parse`: the number a typed draft `s` commits in Stepper and CountInput (`n`) and in AmountInput (`amount`), `null` where the field goes back; the two differ only for a draft of nothing but whitespace. `filter`: what Stepper and CountInput keep of a keystroke at a whole step and at a decimal one. `prints`: the three inputs rendered with a value, a step, a unit and a target: the figure, the value text, the nudges' names and the Log label. `mathMaxMin`: `Math.max(a, b)` and `Math.min(a, b)` of every pair of 13 zeros, infinities, NaN and plain numbers, which `clamp` holds a value with. | `StepValueTests`; `JSNumberTests` (`mathMaxMin`, for `jsMathMax` and `jsMathMin`) |
| `js-design-charts.json` | `bars` (MiniBars: `alt`, each column as a bar or a pending outline with its percentage of the plot's height, or a stub, and the column marked today), `line` (MiniLine: `alt`, the dots, each polyline's points, the pending point, the baseline), `trend` (TrendLine: `alt`, the points, `null` when no line is drawn), `ring` (`alt`, the arc as `none`, `full` or its dash array, the centre), `month` (MonthGrid: `alt`, the leading blanks, each day's state), `hbar` (`alt` and `flex-grow` of the stacked bar, the fill widths of the same segments as rows), `boxes` (DayBoxes: `alt`), `progress` (the value text, the clamped numbers, each segment's state, the printed count). | `ChartGeometryTests` |
| `js-design-text.json` | `initials` (`Avatar.jsx#initialsOf`), `elapsed` (`ClockFace.jsx#formatElapsed` and the timer's name in words), `counts` (`TextArea.jsx#countShows` and what `CharCount` draws), `badges` and `sidebar` (the names TabBar and Sidebar give a place with a badge and the check-in button), `likes`, `replies`, `figures`, `replyFields` (FeedCard), `sections` (a Section action's name: the spec's pairs, pairs with a Greek capital sigma, and draws of words that change with their case), `lower` (`s.toLowerCase()` as `r`, which that name is decided through: a capital sigma in every kind of company, the letters whose case mapping is not one to one, and draws), `finalSigma` (every code point that `toLowerCase()` reads as a letter before a capital sigma, `letters`, or passes over on the way to one, `passedOver`, as runs `[first, last]`), `levels` (LevelCard's name and drawn XP line), `heroes` (CheckinHero's big line and Start word per state), `steps` (StepList), `queue` (CheckinQueue's done rows), `ordinals` (MonthGrid's), `ledgerCells`, `ledgerWords`, `ledgerNames` and `ledgerMissing` (what a reader hears for each kind of Ledger cell, with the default words and with `ledgerWords`, a row's name, and the cells of a row that has none), `strings` (every default word of 10 §10 that a primitive renders, read off that primitive). | `A11yTextTests`; `JSTextTests` (`lower` and `finalSigma`, for `JSText.lowercased`) |

The web's initials are code points and TrackerKit's are graphemes (10 §9.6):
`A11yTextTests` lists the names of `initials` where the two differ on
purpose and holds every other row to the web's answer.

## JSON itself, the web's registry, its enums and its records (`js-json.json`, `js-model-registry.json`, `js-model-enums.json`, `js-model-records.json`)

Written by `ios/Tools/trackerkit-data/json.mjs`, `registry.mjs`, `enums.mjs`
and `records.mjs` for `Model/JSON/` (`TrackerJSON`, `OrderedJSON`; 00 §3.1
and §3.1b), `Model/Collections.swift`, `Util/AtURI.swift`,
`Model/Enums.swift`, `Model/Defs/EntryDefs.swift` and the record lenses of
`Model/Records/`.

The enums and the properties a lexicon declares are not in a fixture:
`EnumsTests`, `DefLensTests`, `RecordLensTests` and `LexiconFixtureTests`
read `lexicons/*.json` where they are (00 C-51). `js-model-enums.json` holds
what the lexicons cannot say: the web's own lists. `js-model-records.json`
holds a record made from each record lexicon (one with every declared key
set, so a test can ask each lens for each key), the keys the web writes
beyond the lexicons, and how the web reads a key that is missing or holds
something else.

In `js-json.json` a JSON text is a string (`text`), so its key order, its
spacing and the way it writes each number reach the Swift side untouched. A
double is the 16 hex digits of its bits (`x`) and a whole number is decimal
digits (`i`), past 2^53 too. The texts are a list of awkward cases plus draws
from a seeded generator, and about 700 texts one edit away from a whole one,
so the file is stable; the answers are the engine's (Node 22).

| File | What it holds | Read by |
|---|---|---|
| `js-json.json` | `parse`: is `text` JSON (`ok`), and if so `JSON.stringify` of what `JSON.parse` made of it: `compact`, `two` with two spaces (not on every row) and `sorted`, with each object's keys put in again in sorted order. A `lone` row's text makes half a surrogate pair by an escape, which a Swift `String` cannot hold: its three answers are of the value with each half replaced by U+FFFD. An `equivalentKeys` row has an object with two keys that are one `String` to Swift (`"é"` and `"e"` + U+0301, `"K"` and the Kelvin sign); two of them write such a pair more than once, where the value a Swift dictionary keeps depends on the order. `numbers`: the double `JSON.parse` reads each of about 630 spellings as (`x`), and the whole number the text spells exactly where 64 bits hold it (`i`; worked out from the text with BigInt, since the engine only has the double). `indents`: `JSON.stringify(JSON.parse(text), null, n)` for `n` from -1 to 100. `doubles`: `JSON.stringify(x)`, NaN, the infinities and -0 included. `wholes`: `JSON.stringify(Number(i))`, the digits JS writes for a whole number past 2^53. | `OrderedJSONTests`, `JSONValueTests` |
| `js-model-registry.json` | `trackerService.js`: `ns` (`NS`), `collections` (`TRACKER_COLLECTIONS`, in its own key order) and `substrates` (`TRACKER_SUBSTRATES`); `buildAtUri`: `buildAtUri(...a)`. `publicCollection`: what the expression in `folders.js#collectionOf` reads as the collection of a URI (`c`), for whole and broken URIs; `uri` is `null` for a value that is not a string. That function is private to `folders.js`, so the exporter takes its expression from the file's text and checks it against `isChallengeUri`. | `CollectionsTests`, `AtURITests` |
| `js-model-enums.json` | The web's lists, each in the JS's order: `substrateOrder` (`SUBSTRATE_ORDER`), `inputMethods` (`INPUT_METHODS`, by substrate), `inputMethodMeta` (the keys of `INPUT_METHOD_META`), `goalTypes` (`GOAL_TYPES`), `destinations` (`DESTINATION`), `widgetTypes`, `widgetPeriods`, `widgetStats` and `widgetAggregations` (`charts.js`), `engagementModes`, `scheduleKinds`. Where the JS has no list of its own, the values its tables hold, each once, in the order first met: `goalsOffered` (`GOALS_FOR_INPUT`), `reachAggs` (`REACH_AGG_FOR_INPUT`), `shareTriggers` (`shareTriggers.js#TRIGGERS`), `widgetBases` (the `basis` `charts.js#widgetConfig` writes for each of `datasetSources`). `activeGoal`: `kinds.js#hasActiveGoal({ value })` for a tracker's `value` with every kind of thing where its goal and the goal's type are. `blobCid`: `images.js#imageCid({ image: blob })` as `cid`, for whole and broken blobs, where the answer is `null` or the text the ref holds. `coerced`: the blobs whose `ref` is truthy and is no CID, with what the JS made of each (`js`: `[object Object]`, a number); `BlobRef.cid` is nil for these. | `EnumsTests`, `DefLensTests` |
| `js-model-records.json` | `records`: for each of the 23 record lexicons (`id`), a `record` with every key its lexicon declares set, in the record and in every object inside it. Each value is made from the property's type, format, enum and bounds (an enum's last value, a boolean the default would not give, numbers that differ from key to key), so the file follows `lexicons/*.json` and nothing else; `beyond` lists, as paths, the keys the web writes that no lexicon declares (01 §2.10): `share` and `share.trigger`, `template.icon` (`challenge.js#buildTemplate`), `config.basis` and `config.fieldKey` (`charts.js#widgetConfig`), `autoShareEnabled`, and the `type` of a Quick Log item (that record's `quickLog` is `quicklog.js#normalizeQuickLog`'s). `templateKeys`: `challenge.js` `TEMPLATE_KEYS`. `quickLog`: `normalizeQuickLog(stored)` as `items` and `removed`, for whole and broken layouts (01 §6.13 test 8 first); `quickLogWholes`, the same for a layout that is not an object; `quickLogCoerced`, the same where a `tap` is not a string, which the JS keeps as it is. `widgetConfigs`: `charts.js#widgetConfig(args)` for every chart type, of a plain tracker and of a dataset's rows, field and rollup. `templates`: `challenge.js#buildTemplate({ tracker: { value } })`. `engagement`: `engagement.js#effectiveEngagement({ value })`. `resultMode`: `game.js#resultModeOf({ value })` where it is one of the three modes, and `resultModeCoerced` where the JS handed back anything else (`js`). `schedules`: `checkin.js#normalizeSchedule(schedule)`; a row with no `schedule` is the call with `undefined`. `preferences`: `youSettings.js#defaultVisibilityOf`, `engagementOf` and `showStreakOf` of `value`, and the three readings the web has inline, which the exporter repeats after checking the source still holds them: `haptics` and `theme` (`PreferencesSync.jsx`), `autoShare` (`trackerStore.js#isAutoShareEnabled`). `entrySubstrate`: `feedItem.js`'s `ev.trackerKind \|\| 'number'` where it is a substrate, and `entrySubstrateCoerced` where it is anything else. | `RecordLensTests`, `LensRoundTripTests` (01 §6.13 test 14) |

## The web's constants, orders and record builders (`js-model-app.json`, `js-model-kinds.json`, `js-model-spaces.json`, `js-model-order.json`, `js-model-builders.json`)

Written by `ios/Tools/trackerkit-data/model.mjs` for `Model/AppInfo.swift`,
`Features.swift`, `Kinds.swift`, `Spaces.swift`, `RecordOrder.swift` and
`RecordBuilders.swift` (01 §3.10, §3.14 to §3.16, §4.9, §4.10, §4.14, §4.15,
§4.17). The first three hold a JS module's constants whole, so a value that
changes on the web, or an export that is added there, fails a Swift test
until the Swift follows (the exporter itself stops on an export it does not
read). The rest are rows: an input, and what the web's own function made of
it. The inputs are the specs' vectors, a list of awkward cases and draws
from a seeded generator, so the files are stable.

A key the JS left `undefined` is absent, and a row whose call throws in JS
has `throws: true` and no answer. `trackerService.js`'s writers are run as
they are, with the clock pinned and an agent that keeps the record it is
asked to put, so a private function (`stripLinkedDone`, `byNewest`, the
mapper inside `toggleMilestone`) is reached through the exported one that
calls it. Each file's `about` says
what its rows hold.

| File | What it holds | Read by |
|---|---|---|
| `js-model-app.json` | `app`: every export of `src/constants/app.js`, by its JS name (`APP_NAME`, `APP_SHORT_NAME`, `APP_TAGLINE`, `APP_DESCRIPTION`). `features`: every export of `src/constants/features.js` (`SHOW_PROFILE_BANNER`). | `AppInfoTests`, `FeaturesTests` |
| `js-model-kinds.json` | `constants/kinds.js`. The tables, whole: `substrates` (`SUBSTRATES`), `substrateOrder`, `substrateMeta`, `inputMethods`, `inputMethodMeta`, `goalTypes` (`GOAL_TYPES`), `goalsForInput` (`GOALS_FOR_INPUT`), `reachAggForInput`, `presetCatalog`. `bySubstrate`: `usesDayRkey`, `usesTidRkey`, `isConnectable`, `isChallengeEligible` and `canAttachImages` (`day`, `tid`, `connectable`, `challenge`, `images`) of `{ substrate: s }`, for the six substrates and for strings that are none; `none` is the call with no tracker. `trackers`: every reader of a whole tracker `t` as the store holds one (`{ substrate, uri, rkey, value }`, or an older one with `kind`): `substrateOf`, `inputMethodOf`, `goalOf`, `hasActiveGoal` (`active`), the five predicates, and `goalsForInput(substrateOf(t), inputMethodOf(t))` (`goals`). `coerced`: the same for a tracker whose `inputMethod` or `substrate` is a list, which the JS joins into the key of `GOALS_FOR_INPUT` (`['toggle']` finds the goals of `toggle`); the typed readers offer no goal there. `lenient`: the same for a `substrate` that names no substrate beside a `kind` that names one: the JS reads `substrate` as it is, and `RepoRecord` reads on to the `kind`. `goalsFor`: `goalsForInput(s, i)` over strings, `null` and `undefined`. | `KindsTests` |
| `js-model-spaces.json` | `constants/spaces.js`. The constants, whole: `types` (`SPACE_TYPES`), `personalSkey`, `collections` (`SPACE_COLLECTIONS`), `policy` (`POLICY.public`, `.memberList`), `appAccess` (`APP_ACCESS.open`), `destination` (`DESTINATION`), `copy` (`SPACE_COPY`). `managingApp`: `POLICY.managingApp(app)`. `allowList`: `APP_ACCESS.allowList(allowed)`. `policyLabels`: `policyLabel(policy)`; it throws for a `$type` that is truthy and no string. `accepts`: `spaceAcceptsCollection(type, collection)` (`ok`) for 20 type strings with 34 collection strings; it throws for a type that names something every JS object has (`constructor`). | `SpacesTests` |
| `js-model-order.json` | `services/trackerService.js`. `entryTime`, `occurrence` and `newest`: lists of `records` (`{ rkey, value }`, as the store holds a record it has just made) and each list's sorted `order`, the places its records came from, counted from 0, so ties show that the sort keeps their order. The lists have many ties, values that are not strings, and up to 160 records. One list of each table (44 records) has `signs`: character b of `signs[a]` is `<`, `>` or `=`, how the comparator orders records a and b. `entryTime` is `byEntryTime`, `occurrence` `byOccurrence`, and `newest` the order the loaders return records in: the module keeps `byNewest` to itself, and the exporter stops if `loadChallenges`, `loadFolders`, the other six loaders or `loadAllTrackers` sort differently from each other. | `RecordOrderTests` |
| `js-model-builders.json` | `services/trackerService.js`, each writer run at `now`: `record` is what it put. A patch's keys that are set to `undefined` are listed in `removed`. `created`: `createTracker(agent, did, substrate, fields)`. `typed`: the same with a `$type` among the fields, which the JS writes over the collection's and Swift does not (01 §3.8). `updated`: `updateTracker`, where a read returns `existing`. `numbers`: `logNumber`, with the `rkey` it put at. `appended`: `appendEntry(agent, did, input)`. `stripped`: `stripLinkedDone(milestones)`, through `mutateProject`. `toggled`: `toggleMilestone`: `mapped`, what its mapper makes of the steps, and `result`, the `milestones` it puts (those after `stripLinkedDone`); it throws on a `null` among the steps. `percents`: `projectPercent(project, { resolveDone })` as the 16 hex digits of a double's bits (`x`: it can be NaN, where a weight is text); `resolve` names the `resolveDone` (`none`, `true`, `false`, `null`, or `byId`: true for the step whose id is `a`, false for `b`, null for the rest); it throws on a `null` among the steps and on steps that are text. | `RecordBuilderTests` |

## The value types the utils take (`js-value-types.json`)

Written by `ios/Tools/trackerkit-data/value-types.mjs` for the value types
of 02 and 03 that unit 2w declared ahead of their stores and services
(`Services/ReferralService.swift`, `BskyService.swift`,
`ChallengeService.swift`, `Store/Core/StoreTypes.swift`,
`Store/Persistence/KeyValueStore.swift`): a service's or the store's own
answer for each row, so a table or a reading that changes on the web fails
a Swift test until the Swift follows. Each module is run as it is, with
`fetch`, the AppView client and, for the store, its outbox, localStorage
and PDS stood in for and its clock pinned; a key the JS left `undefined` is
absent. Zone-free.

| File | What it holds | Read by |
|---|---|---|
| `js-value-types.json` | `referrals`: `services/referralService.js`, `xp` (`REFERRAL_XP`), `premiumSchemesAt`, `supporterAt`, `tiers` (`REFERRAL_TIERS`), and for each count `n` of `counts` (below zero, 0 to 30, and far out) `tier` (`referralTier(n)`), `next` (`nextReferralReward(n)`) and `perks` (`referralPerks(n)`). `actors`: an `actor` as Bluesky sends one and `out`, what `bskyService.js#searchActorsTypeahead` (`search`) and `friendsService.js#loadBskyFollows` (`follows`) made of it; `out` is absent for an actor the follow list leaves out (no `did`). The search rows all have a `did` and a `handle`, and no row holds a name or an avatar that is not text: the JS passes those through as they are, which an `ActorSummary` cannot hold. `openChallenges`: `listed`, each `row` of `trackerapp_challenge_records` and the `item` `challengeService.js#loadOpenChallenges` listed for it (`joined` from the count the fake AppView gave: a number, a fraction, an error); `dropped`, rows it did not list, a row with no `record` among them. `clocks`: `steps`, the running clock `state/trackerStore.js` left in its snapshot after each way of making or changing one, in order: `how` (`startClock`, `restoreClock` and `load` begin with no clock running; `setClockCategory` and `setClockNote` change the clock of the step before), the call's `args` (a `load`'s is the timer record another device left on the PDS) and the `clock`, which always has its four keys, `category` and `note` as `null` when there is none; the exporter stops if the state's clock or `exportData.js#exportDocument`'s differs from it. `keys`: `rows`, 44 keys as their UTF-16 code `units`, each with `same`, the rows a `Map` holding it finds it under (itself only), and `startsWith`, the rows it starts with by `String#startsWith`, both as places in the list; the keys are ones Swift's `==` or `hasPrefix` reads otherwise (a composed and a decomposed letter, the Kelvin sign and K, CR before CR LF, part of an emoji) beside the app's own. | 03 §5.12: `SocialServicesTests`; 03 §5.9: `BskyFriendsServiceTests`; 03 §5.11: `ChallengeServiceTests`; `clocks`: `SnapshotTests`; `keys`: `SmallStoresTests` |

## The sign-in trip's parameters on an address (`js-callback-query.json`)

Written by `ios/Tools/trackerkit-data/callback.mjs` for
`Net/BFF/CallbackQuery.swift` (03 §5.16, unit 3a): the web's own
`oauth-client-backend.js#readCallbackQuery` for each row, over 03 §5.16's
table, the cases of `scripts/check-shell.mjs`, a list of awkward queries
and draws from a seeded generator. Zone-free. Two kinds of input are left
out, and the exporter stops if one slips in: a search where a name or a
value holds both a broken escape and a character past U+007F (Node's
`URLSearchParams` reads it wrongly there, as `core.mjs` says of its own
rows), and an address the URL parser respells outside its query (the Swift
keeps everything outside the query as it was written).

| File | What it holds | Read by |
|---|---|---|
| `js-callback-query.json` | `params`: `CALLBACK_PARAMS`, in its order. `rows`: a search `s` (null for none) and `readCallbackQuery(s)`: `found`, `session`, `did`, `signin`, `error`, and `query`, its `search` without the "?". `urls`: a whole address `url`, `readCallbackQuery(new URL(url).search)`, and `out`, the address `initialize()` leaves the page on: scheme and host, `pathname`, the trip's `search` and `hash` when one of the four was found, else the address as it was. | `CallbackQueryTests` |

**A larger run.** `CallbackQueryTests` reads the file from the folder
`TRACKERKIT_CALLBACK_FIXTURES` names, when it is set. `callback.mjs`
exports `build(name, { load, fail, times, seed })` for it, which draws
`times` as many rows from seeds moved on by `seed` and writes nothing; a
script outside the repository writes its answer as
`js-callback-query.json` into a scratch folder.

## The backend client, step by step (`js-bff-client.json`)

Written by `ios/Tools/trackerkit-data/bff.mjs` for `Net/BFF/BFFClient.swift`
(03 §5.1, §5.2, unit 3a): the web's own
`oauth-client-backend.js#BackendOAuthClient`, bundled with its backend
address set and run over a fake window, `localStorage`, `navigator` and
`fetch`. Every scenario is one browser and a list of calls, with a new
client for each page it loads (a sign-in's return, and the reload after a
sign-out, as on the web); 03 §5.2's rows
come first, then every answer of every endpoint (03 §2.4) and the ways
between the states, then scenarios drawn from a seeded generator.
Zone-free, and nothing in it depends on the clock. Left out, and the
exporter stops if one slips in: what the port does differently on purpose
(an upload with no session, which the web sends as `Bearer null`), answers
no backend sends and the port reads without the odd key (a `code` that is
not text or is a name every JS object has, an `error` that is not text, a
session's `user` with no `did`, a body that is the JSON `null`), and two
calls at once other than two `revalidate()`s (the port drops an answer
about a token the client no longer holds; `BFFClient.swift` says why).

| File | What it holds | Read by |
|---|---|---|
| `js-bff-client.json` | `backend`, `origin`; `timeout`, the seconds the session check may take; `scenarios`, each `name`, `storage` (localStorage before the first client is made), `online: false` where `navigator.onLine` is false, `backend: false` where `VITE_BACKEND_URL` is not set, and `steps`. A step: `do` (`initialize`, `callback` (on a new page), `revalidate`, `revalidateTwice`, `proxy`, `readSpace`, `upload`, `signOut` (then a new page), `net`) and the call's arguments (`query`, the trip's parameters a `callback` came back with; `method`, `nsid`, `params` as `[name, value]` pairs, `body`, `atprotoProxy`; `space`, `collections`, `dids`; `bytes`, `encoding`; `online`); `answers`, what `fetch` answered in the order the requests took them (`{ status, body }` with the body as text, or `{ throws: true }`); `requests` (`method`, `url`, `headers`, `body` as text, `timeout` in seconds when it carried an abort signal); `background: true` when the last request is the session check a proxy call started and did not wait for; `result` (`authenticated`, `session`, `offline` of a launch; a status; `{ ok, value }`; or `{ threw: { message, code, status } }`, `{ threw: { network: true, message } }` for a request with no answer, `message` being Node's `fetch failed`); `emitted`, each status the listener was handed; `state` (`token`, `did`, `session`, `spaces`, `authError`, `offline`, `needsSignIn`, `reason`) and `storage` (`active`, `tokens` and `profiles` by DID), each only when the step changed it. In `state`, `result` and `emitted` a key is absent where the JS has null, undefined or false. `logins`: `handle`, `callback` and `url`, `${backend}/oauth/login` as `signIn()` builds one (`new URL`, `searchParams.set`), with the native callback where the web puts its page and nonce. | `BFFClientTests` (`BFFClientTests+Differential.swift`) |

**A larger run.** The suite reads the file from the folder
`TRACKERKIT_BFF_FIXTURES` names, when it is set. `bff.mjs` exports
`build(name, { fail, times, seed })` for it, which draws `times` as many
scenarios from a seed moved on by `seed` and writes nothing; a script
outside the repository writes its answer as `js-bff-client.json` into a
scratch folder.
## The public hosts and the identity resolver (`js-identity.json`)

Written by `ios/Tools/trackerkit-data/identity.mjs` for
`Net/Public/HostSettings.swift`, `PublicAppView.swift` and
`IdentityResolver.swift` (03 §5.1, §5.13, unit 3c): the web's own
`src/utils/appViewService.js`, `plcDirectoryService.js` and
`didResolver.js`, run over a fake `localStorage` and `fetch`. Each scenario
is a module instance of its own (so one handle cache) and a list of calls:
03 §5.13's vectors first, then each answer of each host (03 §2.7, with
`scripts/preview/socialNet.mjs`'s error bodies), then scenarios drawn from a
seeded generator. Zone-free. Left out of the scenarios, and the exporter
stops if one slips in: what the port reads as a typed value where the JS
hands on whatever it found (a PDS endpoint that is not text, a record's
`uri` or `cid` that is truthy and not text, a `value` that is truthy and not
an object), a TypeError the JS throws reading a DID document (`extract`
holds those), and a request address the URL parser respells.

| File | What it holds | Read by |
|---|---|---|
| `js-identity.json` | `defaults`: `appView`, `plc`, `proxyHeader`. `reads`: a `stored` override (absent for none) and `getAppViewUrl()`, `getPlcDirectoryUrl()` over it. `writes`: `before`, `set` (absent: undefined, which null answers the same), `stored` afterwards (absent: removed) and `appView` read back. `xrpc`: `stored`, `method`, `params` as `[name, value]` pairs, `text` (buildXrpcUrl's string) and `href` (`new URL(text).href`, absent where the parser refuses it). `plc`: `stored`, `did`, `subPath`, `text`, `href`. `extract`: `doc` and extractPdsEndpoint's `result` (absent for null) or `threw` (the error's name). `profiles`: `actors` and getProfiles' query for them. `scenarios`: `name`, `storage` (`appView`, `plc`), `steps` of `do` (`handle`, `did`, `doc`, `plc`, `pds`, `record`, `list`) with the call's arguments, `answers` (`{ status, body }` with the body as text, or `{ throws: true }`), `requests` (each address handed to fetch, a GET with no options), and `result` (absent for undefined) or `threw` (`name`, `message`, its own `status`, and `failure`, what `utils/trackerPage.js#remoteReadFailure` makes of it). | `IdentityTests` |

**A larger run.** `IdentityTests` reads the file from the folder
`TRACKERKIT_IDENTITY_FIXTURES` names, when it is set. `identity.mjs`
exports `build(name, { load, fail, times, seed })` for it, which draws
`times` as many scenarios from a seed moved on by `seed` and writes
nothing; a script outside the repository writes its answer as
`js-identity.json` into a scratch folder.

## The AppView's reads (`js-postgrest.json`)

Written by `ios/Tools/trackerkit-data/postgrest.mjs` for
`Net/AppView/PostgRESTQuery.swift` and `AppViewClient.swift` (03 §2.6,
§5.4, unit 3c): the installed `@supabase/supabase-js` and
`@supabase/postgrest-js` (their versions are in the file, so a dependency
bump makes it stale), with the client made as `src/services/supabase.js`
makes it and handed a fake `fetch`, and `setTimeout` stood in for while a
read runs (each wait is kept and runs at once). Every query `src/services/`
makes, 03 §5.4's seven first, then each builder rule, then queries drawn
from a seeded generator; and 03 §5.4's responses, then each rule of
`processResponse` and the retries, then drawn reads. Zone-free.
supabase-js's `X-Client-Info` header is left out (the port sends none, and
it names the Node version). A HEAD is handed no body, as a real `fetch`
never reads one, though its answer row keeps one: the port is handed it and
must not read it.

| File | What it holds | Read by |
|---|---|---|
| `js-postgrest.json` | `versions` (`postgrestJs`, `supabaseJs`), `supabaseURL`, `anonKey`, `schema`. `bases`: a `url` and the `request` `from('trackerapp_levels').select()` sends with it, or `threw`, createClient's words for an address it refuses. `queries`: `name` (listed rows), `table`, `steps` (builder calls: `["select", columns, { count, head }]`, `["eq" \| "gt" \| "gte" \| "lt" \| "lte" \| "ilike", column, value]`, `["in", column, [values]]`, `["not", column, op, value]`, `["or", filters]`, `["order", column, ascending]`, `["limit", n]`, `["maybeSingle"]`; `select` first and once, `maybeSingle` last), and the first request's `method`, `url` and `headers` (names lowercased). `responses`: `table`, `steps`, `answers` (one per request: `{ status, headers, body }` with the body as text, absent for none, or `{ throws: "fetch" \| "abort" }`), `requests` (`method`, and `retry`, the `X-Retry-Count` header), `delays` (each wait in ms as handed to `setTimeout`), and `result` (`data`, `error` as the JS had it, `count`, "NaN" where `parseInt` found none, and `status`; no `details` for a request with no answer, which is a stack trace). | `PostgRESTQueryTests`, `AppViewClientTests` |

**A larger run.** Both suites read the file from the folder
`TRACKERKIT_POSTGREST_FIXTURES` names, when it is set. `postgrest.mjs`
exports `build(name, { fail, times, seed })` for it, which draws `times`
as many queries and reads from seeds moved on by `seed` and writes nothing;
a script outside the repository writes its answer as `js-postgrest.json`
into a scratch folder.

## The repo-side services: loads, singletons, writes, the project chain (`js-services-repo.json`)

Written by `ios/Tools/trackerkit-data/services-repo.mjs` for
`Services/TrackerService.swift` and `ProjectWriteChain.swift` (03 §2.8.1,
§5.5, unit 3d): `services/trackerService.js` itself over an agent that
answers from a script and keeps every call it is made, with the clock
pinned. The record shapes its writers build are `js-model-builders.json`'s;
this is what is around them: the calls, the paging, odd answers, which
failures read as "no record", and the order the project chain runs its
writes in. Lists first (03 §5.5's two pages, 01 §6.15's cases), then draws
from a seeded generator. A TID a writer drew is written as a name of its
own (`tid001`), which the test hands out in its place: a TID is the clock
and a random clock id. Left out, and the exporter stops if one slips in:
what the port reads as `AtprotoOutputs.swift` says where the JS throws or
hands on a value no host sends (a listed row with no `uri`, a cursor that
is not text, a getRecord value that is text or a list, a tracker URI that
names a key every JS object has).

| File | What it holds | Read by |
|---|---|---|
| `js-services-repo.json` | `did`, `now`. A `script` maps `"<nsid> <collection>"` to the answers that pair gives in turn (`{ data }`, no `data` where the proxy sent none, or `{ error: { status, code, message } }`); a call is `{ nsid, params }`, the object the service handed the agent; a record is `{ uri, rkey, cid, substrate, space, value }` as the port holds it (`cid` only when it is text and not empty, `value` `{}` where there is none or one that is no object); `throws` is the error's `status`, `code` and `message`, or `{ type: true }` where the JS throws a TypeError reading the answer. `lists`: `loader` (`substrate`, `trackerUri` where it takes one), `script`, `calls`, and `result` (a list, or loadEntriesByTracker's lists by tracker) or `throws`. `all`: loadAllTrackers, `script`, `held` (null: no onError; else its answer by substrate), `calls`, `errored` (each onError call), `result`. `singletons`: `loader`, `script`, `calls`, `result` (null, `{ rkey, uri, cid, value }` with no `uri` where the JS has none, or loadBskyProfileRecord's value) or `throws`. `writes`: `call`, `args` (`fields` and `removed` for an update), `script`, `tids`, `calls`, `result` or `throws`. `projects`: `runs` (`rkey`, `space`, and `mutator` (a name: `none`, `returnNull`, `rename`, `tickAll`, `replace`, `oddSteps`, `dropSteps`, `stamp`) or `toggle`, a milestone id), started in one tick, `script`, `calls` in order, `results` (one per run). | `TrackerServiceTests` (`TrackerServiceTests+Differential.swift`) |

**A larger run.** The suite reads the file from the folder
`TRACKERKIT_SERVICES_REPO_FIXTURES` names, when it is set.
`services-repo.mjs` exports `build({ load, atClock, fail, times, seed })`
for it, which draws `times` as many loads, six-substrate reads and project
chains from seeds moved on by `seed` and writes nothing; a script outside
the repository writes its answer as `js-services-repo.json` into a scratch
folder.

## Foreign records and Bluesky posts (`js-services-post-*.json`)

Written by `ios/Tools/trackerkit-data/services-post.mjs` for
`Services/ConnectionService.swift` and `PostService.swift` (03 §2.8.3,
§2.8.4, §5.7, §5.8, unit 3d): `services/connectionService.js` and
`services/postService.js` themselves, over an agent that answers from a
script and keeps every call it is made, and, for a post's card image, a
`fetch` that answers from the row, with the clock pinned. Lists first
(03 §5.7's page cap and sort, 03 §5.8's posts and scripts/check-sharing.mjs's
challenge invite), then draws from a seeded generator. Each file keeps the
key order the JS had: the sample's keys are part of the answer, and the
suites read the files with `OrderedJSON.parse`. Left out, and the exporter
stops if one slips in: a cursor or a collection that is not text, an image
type with spaces at either end, a sample preview cut inside a surrogate
pair (05 §2.0.1), and two keys of one object that are one Swift string
(`é` composed and decomposed, which `JSONDecoder` refuses and
`JSONValueTests` reads every committed file with; `ConnectionServiceTests`
builds that case in memory).

| File | What it holds | Read by |
|---|---|---|
| `js-services-post-connection.json` | `did`. A `script` maps `"<nsid> <collection>"` to the answers that pair gives in turn (`{ data }` or `{ error: { status, code, message } }`); a call is `{ nsid, params }`; `throws` is the error's `status`, `code` and `message`, or `{ type: true }` where the JS throws a TypeError reading a page. `lists`: listForeignRecords, `collection` and `maxPages` (absent: undefined, the default), `script`, `calls`, `result` (`{ records, capped }`, a record the JS read as undefined written `null`) or `throws`. `collections`: listRepoCollections, `script`, `calls`, `result` (a list or `null`). `previews`: previewConnection, `connection` (absent: undefined), `scale`, `script`, `calls`, `result` (`{ records, entries: [{ date, value }], capped }`) or `throws`. `samples`: fetchSampleFields, `collection`, `script`, `calls`, `result` (`{ sample, fields: [{ path, preview, array? }], count? }`). | `ConnectionServiceTests` |
| `js-services-post.json` | `did`, `now`. `posts`: sendComposedPost, `did` (absent: the file's), `args` (`message`, `mentions`, `embed`, `ogImageUrl`, `langs`), `image` (what fetching the OG image answers: `{ status, type, size }`, `{ throws: true }`, or `{ slow: true }`, no answer within the five seconds; absent: nothing was fetched), `script` (only the answers the calls took), `tids` (the TIDs drawn, by name), `fetched`, `calls` (an upload is `{ nsid: "uploadBlob", size, encoding }`), `result` (`{ uri, cid, rkey }`) or `throws`. `creates`: createBskyPost, `did`, `args` (`text`, `facets`, `embed`, `langs`), `script`, `tids`, `calls`, `result` or `throws`. | `PostServiceTests` |

**A larger run.** The suites read both files from the folder
`TRACKERKIT_SERVICES_POST_FIXTURES` names, when it is set.
`services-post.mjs` exports `build({ load, atClock, fail, times, seed })`
for it, which draws `times` as many reads and posts from seeds moved on by
`seed` and writes nothing; a script outside the repository writes its
`connection` and `post` as the two files into a scratch folder.

## The social reads over the network (`js-services-social.json`)

Written by `ios/Tools/trackerkit-data/services-social.mjs` for
`Services/BskyService.swift`, `FriendsService.swift` and
`LevelingService.swift` (03 §2.8.5, §2.8.6, §2.8.10, §5.9, §5.12; unit
3f): `services/bskyService.js`, `friendsService.js` and
`levelingService.js` themselves, with `fetch` answering from each row's
script and a real supabase-js client made as `services/supabase.js` makes
one (its requests through the same `fetch`; `setTimeout` runs at once, so
its retries wait for nothing). A row marked `dark` runs with
`supabase === null`. 03 §5.9's and §5.12's own cases come first, then a
list of awkward answers and draws from a seeded generator. Left out, and
the exporter stops if one slips into a result: an actor or follow whose
`did` is not non-empty text, a name, handle, avatar, bio or `created_at`
that is truthy and not text, a level whose XP is not finite. The suites
hold those readings by hand.

| File | What it holds | Read by |
|---|---|---|
| `js-services-social.json` | `appView` (the default public AppView), `supabaseURL`, `anonKey`. Every row has `answers` (what fetch answered each request in turn: `{ status, body }`, the body as text and absent for none, or `{ throws: true }`, a fetch that threw; only the answers the requests took), `requests` (each request's address, all GETs) and `result`; a row may have `override`, the AppView address held under `tracker-appview-url`. `search`: `searchActorsTypeahead(query, limit, { onError })`, `query` and `limit` absent for undefined, `errors` what `onError` heard (`{ kind }`: `http` with its `message`, `fetch`, `syntax`, `type`, or `postgrest` with `code` and `message`). `profiles`: `getProfiles(dids)`, `result` the `Map` as `[did, profile]` pairs in its order. `follows`: `loadBskyFollows(did, { max })`, `result` `{ follows, answered }`. `trackerNames`: `loadPublicTrackerNames(dids)`, `result` `{ byDid: [did, [{ name, createdAt }]] pairs, answered }`. `level`: `loadLevel(did, { onError })`, `result` a level or `null`, `errors`. `levels`: `loadLevels(dids)`, `result` `[did, level]` pairs. `leaderboard`: `loadLeaderboard({ limit, onError })`, `result`, `errors`. A level is `{ did, handle, xp, equippedBadge }` as `toLevel` made it (`did` absent where the JS left it undefined). A `Map` key that is not text is left out: no caller asks for one. | 03 §5.9: `BskyFriendsServiceTests`; 03 §5.12: `SocialServicesTests` (`SocialServicesTests+Leveling.swift`) |

**A larger run.** The suites read the file from the folder
`TRACKERKIT_SERVICES_SOCIAL_FIXTURES` names, when it is set.
`services-social.mjs` exports `build({ fail, times, seed })` for it, which
draws `times` as many rows from seeds moved on by `seed` and writes
nothing; a script outside the repository writes its answer as
`js-services-social.json` into a scratch folder.

## The social calls over the network (`js-services-social-2.json`)

Written by `ios/Tools/trackerkit-data/services-social-2.mjs` for
`Services/DiscoveryService.swift`, `ReferralService.swift`,
`ReportService.swift` and `SupporterService.swift` (03 §2.4.8, §2.4.10,
§2.8.9, §2.8.12 to §2.8.14, §5.12; unit 3f, its second part):
`services/discoveryService.js`, `referralService.js`, `reportService.js`
and `supporterService.js` themselves, run as
`js-services-social.json`'s services are (a scripted `fetch`, a real
supabase-js client, `setTimeout` at once, `dark` for `supabase ===
null`). Each module is built with the `VITE_BACKEND_URL` or `VITE_APP_URL`
its row names. 03 §5.12's own cases come first, then a list of awkward
answers and draws from a seeded generator. Left out, and the exporter
stops if one slips in: a supporter set's member that is not text, and a
report whose note is cut inside a surrogate pair (the port drops the
half; `SocialServicesTests` holds that case by hand).

| File | What it holds | Read by |
|---|---|---|
| `js-services-social-2.json` | `supabaseURL`, `anonKey`. Every network row has `answers` (as in `js-services-social.json`) and `requests`: an AppView row's are addresses (all GETs), a backend row's `{ method, url, headers, body }`. `discover`: `loadDiscoverTrackers(args)` (`args.kind`, `search`, `sort`, `limit`, each absent for the default), `dark`, `result` `{ configured, items }` (the items as the JS handed them on, a truthy answer that is no list included) or `thrown` `{ code, message }`. `savers`: `loadTrackerSavers(uri, limit)`, `result` the rows or `thrown`. `referralCount`: `loadReferralCount(did)` and `readReferralCount(did)` over the same answers, `load` and `read` (`null` for null). `leaderboard`: `loadReferralLeaderboard({ limit })`, `result` `[{ did, handle, referrals }]` as the JS made them. `inviteLinks`: `buildInviteLink(...)`, `origin` the build's `VITE_APP_URL` (absent: none), `params` as `[name, value]` pairs, `result`. `captureRef`: `captureRefFromUrl()` with `location.href` `href` and `tracker-pending-ref` holding `stored`, `result` and `storedAfter` (absent: nothing kept). `reports`: `submitReport({ sessionToken: token }, subject, reason, details)`, `backend` (absent: none), `result` (absent for undefined) or `thrown` `{ message, status, code }`. `supportInfo`: `fetchSupportInfo({ sessionToken: token })`, `backend`, `result` `{ ok, supporter, stripeConfigured }` with `supporter` as the JS handed it on. `supporterSet`: `readSupporterSet(dids)`, `dark`, `result` the Set's members in order, or `null`. | 03 §5.12: `SocialServicesTests` |

**A larger run.** The suite reads the file from the folder
`TRACKERKIT_SERVICES_SOCIAL_FIXTURES` names, when it is set (the same
folder as `js-services-social.json`'s). `services-social-2.mjs` exports
`build({ fail, times, seed })` for it, which draws `times` as many rows
from seeds moved on by `seed` and writes nothing; a script outside the
repository writes its answer as `js-services-social-2.json` into a
scratch folder.

## Spaces: the probe, the spaces, their records (`js-services-space.json`)

Written by `ios/Tools/trackerkit-data/services-space.mjs` for
`Services/SpaceService.swift` (03 §2.8.2, §5.6, unit 3e):
`services/spaceService.js` itself, over an agent that answers from a script
and keeps every call it is made, a backend client whose `readSpace`
resolves the row's answer, and a localStorage kept in a `Map`, with the
clock pinned. Lists first (03 §5.6's vectors, every device text the probe
reads and every error it judges), then draws from a seeded generator. A TID
the service drew is written as a name of its own (`tid001`), which the test
hands out in its place. Left out, and the exporter stops if one slips in:
what the port reads as `AtprotoOutputs.swift` and `BFFModels.swift` say,
where the JS builds a URI with `undefined` in it or hands on a value no
host sends (a row with no rkey, a row collection, cid or cursor that is not
text, a member with no did, a read-across row that is no record), a tracker
or substrate that names a key every JS object has, and a descriptor cut
inside a surrogate pair (`SpaceServiceTests` holds that case). Where the JS
names a bundle's failed collections in the order they failed, which the
network decides, the test compares them as a set: the port lists them in
the order the reads are listed.

| File | What it holds | Read by |
|---|---|---|
| `js-services-space.json` | `did`, `now`. A `script` maps `"<nsid> <collection>"` (`… undefined` where the call names none) to the answers that pair gives in turn (`{ data }`, no `data` where the proxy sent none, or `{ error: { status, code, message } }`); a call is `{ nsid, params }`; a record is `{ uri, rkey, cid, substrate, space, value }` as the port holds it; `throws` is the error's `status`, `code` and `message`. `probes`: sequences, each from a reset cache, `storage` (the device's text first; absent: none) and `steps`: `{ do: "probe", at, agent, capabilities, force, script, calls, result: { supported, reason, error }, storage }`, `{ do: "store", text }` or `{ do: "reset" }`. `lists`: listSpaces, listMembers, getSpace, getSpaceRecord, listSpaceRecords (a row `{ uri, cid, rkey, did, space, collection, value }`), `args`, `script`, `calls`, `result` or `throws`. `writes`: `call`, `args`, `script`, `tids`, `calls`, `result` (none where the JS answers undefined) or `throws`. `loads`: loadSpaceBundle, loadSpaceTrackers (`held` and `errored` with an onError), loadSpaceEntriesByTracker, loadSpaceFolders: `space`, `script`, `calls`, `result` or `throws`. `reads`: loadSpaceLabel, loadSpaceChallengeField (`substrate`, absent: undefined), `answer` (what `readSpace` resolved, `{ data }`, or `{ error }`), `read` (what it was asked: `{ space, collections, dids? }`), `result` or `throws`. `own`: isOwnSpace, `uri`, `did`, `result`. | `SpaceServiceTests` (`SpaceServiceTests+Differential.swift`) |

**A larger run.** The suite reads the file from the folder
`TRACKERKIT_SERVICES_SPACE_FIXTURES` names, when it is set.
`services-space.mjs` exports `build({ load, atClock, fail, times, seed })`
for it, which draws `times` as many pages, bundles, loads and fields from
seeds moved on by `seed` and writes nothing; a script outside the
repository writes its answer as `js-services-space.json` into a scratch
folder.

## The small stores, step by step (`js-store-leaf-*.json`)

Written by `ios/Tools/trackerkit-data/store-leaf.mjs` for the leaf stores of
02 §1.17 (`Store/ToastCenter.swift`, `SyncStatus.swift`,
`CelebrationCenter.swift`, `ShareLedger.swift` and the state half of
`SpaceStore.swift`): sequences of calls to the web's own store, and what the
store held or answered after each, so the Swift store is run through the
same steps and compared at every one. A store is a state machine, so its
rows are steps, not inputs.

Each store is bundled as it is, with `react` replaced by a
`useSyncExternalStore` that answers the snapshot (which is how
`useToasts()` is read outside a component); each sequence has a module of
its own, since a store's state is its module's. While a sequence runs,
`setTimeout`, `clearTimeout` and `Date.now` are a clock the exporter moves
(an `advance` step, in ms: a timer runs when the clock reaches its time, the
earliest first), and localStorage is a `Map`. The Swift side moves the same
kind of clock (`Tests/TrackerKitTests/Support/ManualStoreTimers.swift`).
Every file starts with a list of awkward sequences, the first of them the
web's own check (`scripts/check-shell.mjs`'s groups, 02 §5.15's and §5.22's
cases), followed by about a hundred drawn from a seeded generator. An
argument the JS was not given is a key left out. Zone-free.

The committed files are one helping. `store-leaf.mjs#build` writes as many
as it is asked for from other seeds; a test reads those from the folder
`TRACKERKIT_STORE_LEAF_FIXTURES` names (`Store/JSStoreLeafFixture.swift`).

| File | What it holds | Read by |
|---|---|---|
| `js-store-leaf-toasts.json` | `state/toastStore.js`. `actionTTL`: `ACTION_TTL`. `sequences`: `steps` of `do`: `push` (`pushToast(message, type, ttl, action, { dismissible })` with what was given of them: a missing `ttl` is the default and `ttl: null` is no timer; `action` is its label; `id` is the answer and `toast` the `kind` and `dismissible` the list holds for it), `hold` (`holdToast(id, held)`), `dismiss` (`dismissToast(id)`), `advance` (`ms`). `up`: the ids `useToasts()` lists after the step, in order; the exporter stops if `toastShowing` disagrees. Left out: a `ttl` that is NaN, a fraction of a millisecond, or past 2^31 - 1 ms. | 02 §5.22: `SmallStoresTests` |
| `js-store-leaf-sync.json` | `state/syncStore.js`, loaded as in a browser that is online. `waitMs`: `WAIT_MS`. `sequences`: `steps` of `do`: `set` (`setSync(patch)`, the patch being what the step has of `online`, `pending`, `syncing`) or `advance` (`ms`). `state`: `getSync()` after the step. | 02 §5.22: `SmallStoresTests` |
| `js-store-leaf-celebration.json` | `state/celebrationStore.js`. `payloads`: the payloads a step and a state name by their place in this list. `sequences`: `steps` of `do`: `celebrate` (`payload`; `id` is the answer), `retract` (`retractCelebration(id)`; the id may be null, or one never given), `clear`, `hold` (`holdCelebrations()`), `release` (`hold`: which of the sequence's holds, counted from 0; one can be released twice). `state`: `getCelebration()` after the step, its `pending` as `{ id, payload }`. Left out: a payload with a key `id`. | 02 §5.22: `SmallStoresTests` |
| `js-store-leaf-share.json` | `state/shareStore.js`. `dids`, `uris`: the accounts and trackers a step names by their place (the last of each is `""`, for none). `sequences`: `stored`, localStorage before the steps (key to text: nothing, a text that is not JSON, texts the store wrote, with counts at and below zero, flags that are not `true`, and keys it does not know); `steps` of `do`: `bump` (`bumpAndShouldShare(did, uri, every)`, `every` as the 16 hex digits of the double's bits or left out; the answer is `count` and `fire`), `has` (`hasSharedBefore`; the answer is `is`), `mark` (`markSharedBefore`), `fired` (`hasFiredMilestone(did, uri, event)`; `is`), `latch` (`markMilestone`); `left`, localStorage after them. Left out: a stored text the JS throws on, and a count that is not a whole number (`ShareLedger.swift`'s header; `SharingStoreTests` holds the Swift's reading of those). | 02 §5.15: `SharingStoreTests` |
| `js-store-leaf-spaces.json` | `state/spaceStore.js`, bundled with its private `writeCache` exported as well. `idle`: the state after `resetSpaces`. `rows`: for an account `did` and its cached text `stored` (left out for none: no text, texts that are not JSON, every kind of JSON value, caches the store writes, and ones with keys missing or falsy), `painted`: the state `initSpaces` leaves before its first `await` (the cache painted, the network not yet read); `uris`: `allSpaceUris()` then; `rewritten`: the text `writeCache` writes from that state; `forget`: whether the `resetSpaces` that followed was asked to forget the cache. The exporter stops unless the listener was called once for the paint, not at all for a second `initSpaces` of the same account, and once for the reset, the reset left `idle`, and the cache was kept or removed as asked. `rebinds`: two accounts (`first`, `second`) bound one after the other with no reset between, and the same four answers: what the second cache does not paint is still the first's. Left out: a cache whose `personal`, `groups` or `labelsBySpace` holds what a Swift value cannot (`SpaceStore.swift`; `SpaceStoreTests` holds the Swift's reading of those). | 02 §1.17, §2.23: `SpaceStoreTests` |

## A tracker page's state, step by step (`js-page-state-*.json`)

Written by `ios/Tools/trackerkit-data/tracker-page-state.mjs` for unit 2t of
K2.9 (12 §1.4, §8.2, §8.4, §13): `Util/Games/GameMatchState.swift`,
`CricketTurn.swift`, `Util/Trackers/PhotoViewerState.swift` and
`Util/Time/ClockWords.swift`. The web's hooks and screen parts are bundled as
they are (`hooks/useGameMatch.js`, `useCricketTurn.js`, `useTrackerClock.js`,
`useArmedClock.js`, `game/GameFoot.jsx`, `game/Scorecard.jsx#CricketBoard`,
`journal/PhotoViewer.jsx`), with a small React that re-renders on each state
change and runs effects in order, and stand-ins for the store (a state the
exporter sets; writes that record their arguments and answer as a step says,
held open until released when it says so), the toasts (ids from 1), the
account, a photo's URL, `src/ui` (components that render nothing; the
exporter reads the props they were handed) and the CSS; everything under
`src/utils` is the real module. Time is moved by hand and `Date.now` is
pinned. Each file starts with awkward sequences (the spec's words, the
web's own check where there is one), then draws from a seeded generator, so
the files are stable. Left out on purpose: a Cricket key that names a member
of `Object.prototype`, and a tracker name, opponent or result that is no
string. An entry is `{ rkey, value }`, a game tracker `{ k, v }`, a toast
`{ message, type, ttl, action }` (`action` is its button's label). Zone-free,
in en-US.

`tracker-page-state.mjs#build` writes as many rows as it is asked for from
other seeds; a test reads those from the folder
`TRACKERKIT_PAGE_STATE_FIXTURES` names (`Util/JSPageStateFixture.swift`).

| File | What it holds | Read by |
|---|---|---|
| `js-page-state-match.json` | `games`: nine game trackers (cricket, points against someone, solo, a count of rounds, manual results, low wins, unnamed). `end`: a match ended through `useGameMatch.end` (`g` the tracker, `done` the match as the store holds it once ended or null, `ok` the store's answer) and the toast it pushed or null. `rounds`: `deleteRound(before, index)` (`ok` the store's answer), the toast or null, and when there is one, `now`, the match when Undo is pressed (null: gone), and `ops`, the writes the Undo made in order. `foot`: a tracker's matches (`entries`) through `GameFoot`: `live`, the primary button's words, `Log a past one`'s label, the polite status and `EndSheet`'s description. `sequences`: `steps` of `do`: `start`, `add`, `end`, `discard` (`gone`: a match not in the store), `drop`, `undo` (the `toast`th toast's button, while it is up), `release` (the oldest held write), `advance` (`ms`), with `hold`; `after` each: the steps whose call answered and what, `busy`, the toast ids pushed and dismissed so far, the store calls made; and `toasts`, every toast pushed. `parts`: the same on a page whose three parts (`top`, `foot`, `sheet`) each call the hook: a step's `part` names the one that acts, and `reopen` closes the page and opens it again (a write still held runs on); `busy` is each open part's. | `GameMatchStateTests` |
| `js-page-state-cricket.json` | `boards`: `CricketBoard` over a match (`opponent`, `rounds`), with `steps` of `do`: `bump` (a target's button), `throw` (`side`), `score` (the Score button; the store answers `answer`, and the match gains the round unless that is `{ ok: false }`), `clear`, `busy` (`on`), `match` (another, or the same, `rkey` with `rounds`); `after` each: the round written or null, the thrower, the throw choices' words, each target's label, the status line, whether Score is inert and whether Clear shows. `turns`: the hook alone over keys the board never offers (array indices, `007`, `4294967295`, `""`, two spellings of é): `pending` as `Object.entries` lists it, the count, the thrower and what a commit wrote. | `CricketTurnTests` |
| `js-page-state-photo.json` | `PhotoViewer` inside `Journal.jsx`'s `viewer`: an entry's photos (`alts`, `states`: loaded, loading or failed) and `steps` of `do`: `open` (`index`), `close`, `prev`, `next` (the foot's buttons, Close with one photo), `key` (`ArrowLeft`, `ArrowRight`, `Enter`), `gone`, `back` (the entry leaves the page and returns), `fewer` (`count`); `after` each: whether the sheet is open, the viewer's index, the title, the foot (`first`/`last` inert, or `Close`), the picture's label (and the stand-in's words), the caption and the polite line. | `PhotoViewerStateTests` |
| `js-page-state-clock.json` | `now`, and rows of `stopClockWithToast` (`startedAt`, `seconds` the clock ran, `name` of its tracker when `known`), `startClockWithToast` (`running`: `other`, `same` or `none`; `other`'s name, this tracker's `name`) and `useArmedClock`'s `stop`, each with the store's `ok` and the toast or null. `lastCategory`: `lastCategoryFor` over a time tracker's `categories` (left out, lists, strings, other values) and the store's entries for it (`{ rkey, value }`, a `choice` or none), and the `answer` (a string or null). | `ClockWordsTests` |

## The outbox and the journal, step by step (`js-store-outbox*.json`)

Written by `ios/Tools/trackerkit-data/store-outbox.mjs` for unit 3i of K3.3
(02 §1.1, §1.17, §2.3, §2.4, §2.6: `Store/Outbox/*.swift`,
`Store/Pure/LoadJournal.swift`, `Store/Pure/Retryable.swift`,
`Store/Core/StoreTypes.swift` and `StoreCollections.swift`). The outbox and
the journal are state machines, so their rows are sequences of steps, each
run through the Swift as through the JS and compared at every step. Each
file starts with 02 §5.3's or §5.4's cases as sequences of their own,
followed by about ninety drawn from a seeded generator. An op is the object
the JS holds, named by its place in the file's `pool`: no `id` on a legacy
op, no `record` on a delete, `space` null in the public repo. Zone-free.

How the JS is run: `state/outbox.js` as it is, with `indexedDB` a small one
of the exporter's (one object store keyed by `key`, requests answered in
order, `getAll` in key order by UTF-16 code unit, values stored as given);
the journal of `state/trackerStore.js`, its source from `let writeClock = 0`
to the end of `localWritesFor` run as it is, a fresh copy per sequence (the
exporter stops if that section moves); and the store bundled (esbuild, as
`scripts/check-shell.mjs` bundles it) with its outbox in memory and its
private names exported.

The committed files are one helping. `store-outbox.mjs#build` writes as many
as it is asked for from other seeds; a test reads those from the folder
`TRACKERKIT_STORE_OUTBOX_FIXTURES` names (`Store/JSStoreOutboxFixture.swift`).

| File | What it holds | Read by |
|---|---|---|
| `js-store-outbox.json` | `state/outbox.js`. `keys`: `opKey(...args)`, the space the fourth argument (null, `""` or left out for none). `pool`: the ops. `sequences`: from an empty outbox, `steps` of `do`: `add` (`addOp(pool[op])`), `adds` (`addOps`, a key twice in some), `delete` (`deleteOp(key)`, some of a key not queued), `deleteIf` (`deleteOpIf(key, pool[op])`: the op stored, or one with the same key and the same or another `id` and `ts`, or none), `get` (`getOp(key)`; `answer` the op's place or null), `ops` (`getOps(did)`; `answer` the places), `count` (`countOps(did)`); `end`: `getOps` of each account after the last step. | 02 §5.1, §5.3: `OutboxTests` (each sequence's log is also read back into a new outbox) |
| `js-store-outbox-journal.json` | `trackerStore.js`'s journal. `pool`: the ops. `sequences`: `steps` of `do`: `write` (`journalWrite`), `flushed` (`journalFlushed(op, dropped)`; no `dropped` key is false), `forget` (`journalForget`), `begin` (`beginLoad()`; `answer` the token), `end` (`endLoad(token)`), `local` (`localWritesFor(token, queued)`, `queued` mostly as `getOps` orders them; `answer` the Map's values in order as `[op, queued]`), `reset` (what `resetTrackers` does to the journal: `journal.clear()`, `activeLoads.clear()`). After each step, `journal`: the entries in the Map's order as `[op, done]`, `done` null while queued (the JS `Infinity`); `clock`: `writeClock`. A token of 99 was never given. | 02 §5.4: `LoadJournalTests` |
| `js-store-outbox-store.json` | `trackerStore.js`, bundled. `retryable`: for each `online`, no error (`error: null`) and an error of each status and code, a key left out where the JS error lacks it; `retry` is the answer. `slices`: `LIST_SLICE`, `SINGLETON_SLICE`, `SUBSTRATE_OF` as `[key, value]` pairs in the objects' order. `words`: `LEAK_REFUSED` and `NOT_LOADED` as pairs, `droppedWords(n)` for five `n`, and `toasts`, the first argument of every `pushToast` the store words itself (a string literal, or a template filled with the constants), in source order. `constants`: the numbers of 02 §1.1, `PROMPT_MAX` and `scheduleFlush`'s debounce. | 02 §5.2: `RetryableTests`; 02 §1.1, §2.21: `StoreTypesTests` |

## The snapshot, painted and written back (`js-store-snapshot.json`)

Written by `ios/Tools/trackerkit-data/store-snapshot.mjs` for unit 3i of K3.3
(02 §1.2, §2.7, §3.6, §5.21: `Store/Persistence/StoreSnapshot.swift` and
`SnapshotCache.swift`). `trackerStore.js` is bundled (esbuild, as
`scripts/check-shell.mjs` bundles it) with its outbox in memory and `persist`
and `known` exported, and run offline over a localStorage of the
exporter's: a cached text is set under `tracker-cache-v2-<did>`, the store
is reset, `initTrackers` paints (its resync reads nothing offline), and
`persist()` writes the painted state straight back. The cases are a list of
awkward ones, then sixty drawn from a seeded generator out of the same pools.
Zone-free but for the preview snapshots, built in Europe/London.

The committed file is one helping. `store-snapshot.mjs#build` writes as many
as it is asked for from other seeds; a test reads those from the folder
`TRACKERKIT_STORE_SNAPSHOT_FIXTURES` names (`Store/JSStoreSnapshotFixture.swift`).

| File | What it holds | Read by |
|---|---|---|
| `js-store-snapshot.json` | `did`: the account of every case. `cases`: `text`, what localStorage held (`null`: no key; texts that are not JSON, values that are no object, each slice falsy, truthy but no list, or a list of rows of every shape: with and without `uri`, `rkey`, `collection`, `$type`, `space`, in a space or not, null, a number; trackers by `substrate`, `kind`, `$type`, URI or nothing; the clock with keys missing and of other types; `known` of every kind, `Object.prototype`'s names among them); `paints`, whether `initTrackers` painted (status `ready`, else `loading`); `threw`, its message when it threw instead (a `TypeError` in `findSessionConflicts`: an entry list that is no list, or a null entry), which paints nothing; and when it painted, `persisted`, what `persist()` wrote then, parsed, and `known`, the store's `[...known]`. `preview`: the six variants of `preview-london-2026-10-18T2020.json` (the same `buildFixture` call), each painted with `known` added: `persist()` wrote the snapshot back as it was, with `known` as `knownAfter` (the exporter stops otherwise); `trackers`, `entries` and `checkinRecords` count what was painted, so a test knows it reads the same snapshot. | 02 §5.21: `SnapshotTests` |

## The readers of 05: spec text, one-tap, agent instructions, the connection form, charts (`js-readers-*.json`)

Written by `ios/Tools/trackerkit-data/readers.mjs` for the readers of 05
§4.2 step 3 that unit 2i builds: `Util/Forms/Spec.swift`,
`Util/Trackers/OneTap.swift`, `Util/Agent/AgentInstructions.swift`,
`Util/Connections/ConnectionForm.swift` and `Util/Boards/ChartModels.swift`. Each
row is an input and what the web's own function made of it, and a Swift
suite runs every row. The inputs are the specs' vectors (05 §5.4, §5.16,
§5.17, §5.15, §5.10), the check scripts' rows (check-tracker-models' sixteen trackers,
check-you's space trackers) and draws from a seeded generator, so the files
are stable. A record in a row is as the JS holds one, `{ substrate, uri,
rkey?, space?, value }` (an empty `uri` is the JS's "no uri"), a moment is
an ISO instant, a key the JS left `undefined` is left out, and -0 is written
0. The generator draws nothing the JS throws on (a list that is a number),
no half of a surrogate pair, and no fractional `scale` in the agent's sets
(`10 ** 2.5` is V8's own pow). The suites read them through
`Util/JSReadersFixture.swift`, which reads a larger run of the same exporter
from a scratch folder when `TRACKERKIT_READERS_FIXTURES` names one.

| File | What it holds | Read by |
|---|---|---|
| `js-readers-spec.json` | `spec.js` in Europe/London. `serialize`: `serializeSpec(tracker, hint)` as `text` and `specItems(tracker, hint)` as `items` (for the named records and the first 30 drawn), over 05 §5.4's four records, check-tracker-models' sixteen, `run` with a `list` hint, and 120 drawn records holding every kind of value where a key is read (strings where lists go, numbers where text goes, a `color` that is an object, spaces that are none), then 40 whose description is drawn from whitespace runs, line feeds, `\r\n`, U+2028 and U+2029 (the `about:` line's collapse). `bare`: `serializeSpec(value, hint)` of a bare record value. `verdicts`: `specVerdict(text, errors)`. | `SpecTests` |
| `js-readers-spec-parse.json` | `parseSpec(text)` as `{ ok, errors, value }`, `value.visibility` left out where it is undefined: 05 §5.4's texts, the JS quirks kept (`input: constructor`, `goal: reach 10 hours`, an empty `share:` line, a filter cut where the lowered text's index falls), the round trips of the serialized named records and of 40 drawn ones, 260 drawn texts (keys in any case, JS whitespace of every kind around them, `\r\n` line ends, durations, dates a month lacks, U+2028 inside a line), and 160 `pattern` rows: `column`, `preset`, `rollup`, `rating`, `bounds`, `goal`, `share` and `filter` lines drawn from the units spec.js's regular expressions turn on (each separator, digits, brackets, `dp`, duration letters, runs of up to 24 spaces, a pair, a capital İ), which hold `CodeUnitPattern` to V8's backtracking. | `SpecTests` |
| `js-readers-onetap.json` | `oneTapFor(tracker, entries, running)` in Europe/London with the clock pinned at `now`: 05 §5.17's table, then 300 drawn trackers of every substrate and input method, steps, scales, entries today, yesterday and tomorrow, and clocks running here, elsewhere or not at all, at six moments (midnight, a day's last minute, both of 2026's clock changes). | `OneTapTests` |
| `js-readers-agent.json` | `agentInstructions.js`. `sets`: tracker lists by name (05 §5.16's `spec`, check-you's `spaces` with an archived, a project and a connected space tracker, 40 drawn). `docs`: `buildAgentInstructions(ctx)` or `buildSkillFile(ctx)` as `length` (UTF-16 units), `lines`, `sha256` of the UTF-8 bytes and, for `alice`, the `text`. `lists`: for every set (`scales` holds whole scales past 10^22), the URIs `loggableTrackers` and `spaceTrackersLeftOut` keep, and the table body of `buildAgentInstructions({ trackers })` as `rows`. `pow10`: `String(10 ** n)` for n = 0 to 330, V8's own powers (`AgentInstructions.v8Pow10`). Zone-free. | `AgentInstructionsTests` |
| `js-readers-connectionform.json` | `connectionForm.js` in Europe/London, en-US. `constants`: KNOWN_SOURCES, METRICS and ConnectionFields.jsx's `CONNECTION_HONESTY` (read from the screen file's text, which imports React). `sources`: for 31 collections (the five known apps, padded with JS whitespace, this app's own and look-alikes, the one-per-account ones, names an NSID is not, `constructor`), what `isHiddenSource`, `hiddenWhy`, `authorityOf`, `sourceOf`, `typedError`, `namePlaceholderFor`, `metricOptions` and ConnectionFields.jsx's `autoUnitHint` (its function's text, run) say. `records`: `recordsWords`. `choices`: `sourceChoices(list, { query })`. `samples`: `fieldChoices` and `dateChoices` over drawn sample paths and previews (numbers in every spelling, dates cut short, long text, emoji whose cut ends a pair), with every `max`. `drafts`: 110 drawn connections and what the form's edits make of them (written short: `[collection, metric, field, dateField, connectedAt, backfilledAt, [[id, path, op, equals]]]`, a row id the JS made written `*`), and its readings. `pairs`: a stored connection and a draft (`definitionChanged`, `metricChanged`, `changesSource`, `recountWords`, `followUnit`). `trackerDrafts`: `withSource` and `withMetric`. | `ConnectionFormTests` |
| `js-readers-connectionform-preview.json` | `connectionForm.js` in Europe/London, en-US. `facts`: `previewFacts(res, { scale, connectedAt, now })` over `deriveEntries` of drawn records at the six moments. `words`: `previewWords(facts, { connection, unit, connectedAt, backfilledAt, changed, counted })` and `last7Label` with and without a connection, over drawn facts. `none`: the three with nothing. Then `connectOffer`, `keptDays`, `shapeScale`, `sourceLocked` and `checkinStopWords` (names ending in `check-in`, `checkin`, any case, after JS whitespace of every kind). | `ConnectionFormTests` |
| `js-readers-charts.json` | `charts.js` in Europe/London, en-US: the constants (the word maps as `Object.entries`, in order), `splitWord`, `TYPE_WORDS`, `rangeWord`, `emptyDayValue`, `cellTint`, `capBars`, `widgetConfig`, `sourceOf`, `goalLineOf` of handmade statuses, `chartableTrackers` of the widget pool's trackers and `datasetSources` of its datasets; `projections`, `stats` and `goals`: `projectSeries`, `computeStat` (every stat, a duration format for time, with and without a streak series) and `goalLineOf(deriveGoalStatus(...))` over the first 80 widgets' trackers and configs (by `i` in `js-readers-chart-widgets.json`); `formats`: `readings.js#fmtReal`, `formatNum` and `formatDurationPadded` of seconds and of minutes, for `ChartFormat`. | `ChartModelsTests` |
| `js-readers-chart-widgets.json` | `charts.js#widgetModel(widget, tracker, entries, now)` in Europe/London, en-US. `pool`: 60 drawn trackers of every substrate (the first is none: a deleted tracker) with entries about one of the six moments. `widgets`: 300 drawn widgets, each naming a tracker of the pool by its place (`t`), with every type, range, period, reduction, stat, goal line, dataset basis and field key, an unknown one of each included, at one of the moments. The model's `fmt` and a split's `format` are written `number` or `duration`, a headline's value as text, and the body short: a calendar's first and last keys, the weekday of the first, the index of today, how many cells are future and its `[index, value]` cells with a value; bars' and days' first key, values and the indexes of empty ones. | `ChartModelsTests` |

## The boards of 05: the Trackers list's groups and the custom boards (`js-boards-*.json`)

Written by `ios/Tools/trackerkit-data/boards.mjs` for 05 §4.2 step 5's
first half, which unit 2k builds: `BoardGroups` (in
`Util/Trackers/BoardGroups.swift`) and `Util/Boards/Dashboard.swift`. Each
row is an input and what the web's own `boardGroups.js` or `dashboard.js`
made of it, and a Swift suite runs every row. The inputs are draws from a
seeded generator, so the files are stable; 05 §5.9's and §5.10's vectors
are ported by hand in the suites (over `preview-utc-2026-10-18T2020.json`
and, for the bench that reads the real clock, a pinned Sunday). A record in
a row is as the JS holds one, `{ substrate, uri, rkey?, space?, value }`
(an empty `uri` is the JS's "no uri"), a tracker in an answer is its place
in the file's pool, a moment is an ISO instant, a key the JS left
`undefined` is left out, and -0 is written 0. Nothing drawn is something no
writer makes: a check-in's records are its own occurrences, an entry's
`date` is a day key, and no tracker carries a `health` link (the web knows
none; the port's reading of one, 00 C-8, is checked by hand). The suites
read them through `Util/Boards/JSBoardsFixture.swift`, which reads a larger
run of the same exporter from a scratch folder when
`TRACKERKIT_BOARDS_FIXTURES` names one.

| File | What it holds | Read by |
|---|---|---|
| `js-boards-groups.json` | `boardGroups.js` in Europe/London. `pool`: sixteen trackers of every substrate (a connected one, an archived one, one in a space, a URI that is not ASCII, one with no URI, two sharing a URI). `checkins`: 90 drawn cases of `checkinGroups`: the trackers (`ts`, places in the pool), the check-ins as the singleton's value, the bare array or null (`shape`), with every schedule kind (an unknown one too), counts in every spelling, ids that are no id, URIs listed twice or gone, paused ones and an account-wide pause; their own occurrences on the days about `now` (answered, skipped, finished or not); this device's times and windows (`device`), Later (`later`) and entries logged today or yesterday (`entries`), at seven moments (a Sunday evening, a Monday just after midnight, both of 2026's clock changes, a morning, a month's last minute); each group with its trackers as places. `picks`: `folderPickList`. `saves`: `folderMembersToSave(...args)` over short strings (blanks, repeats, two spellings of é). `moves`: `moveMember(list, uri, dir)` with steps of 0, 1 and 2. `counted`: `countTrackers` of none, of two groups sharing a tracker, and of one tracker with no URI twice. | `BoardGroupsTests` |
| `js-boards-folders.json` | `folderGroups(pool at ts, folders)` (`board`) and with `{ withEmpty: true }` (`list`) over 70 drawn folder lists of the same pool (descriptors with a `space`, space-form URIs, a folder with no URI, no name, no members, members that are challenges, gone or listed twice), `countTrackers` of each, and `filterGroups` of each for five queries as `[key, places]`. | `BoardGroupsTests` |
| `js-boards-dashboards.json` | `dashboard.js` in Europe/London, en-US. `constants`: the limits, `RANGES`, `PERIODS`, `AGGREGATIONS`, `STATS` and `chartKinds(current)`; `emptyName`: `boardName(null)`. `boards`: 40 drawn board lists (titles blank, padded, in other cases, the default board's, two spellings of é; created at the same moment or not at all; archived), each with `liveBoards` (places), `boardOptions`, `boardName`, `boardForKey` of every key and `boardNameError` of every name of `names` (200 and 201 characters and code points) for each self. `charts`: `boardCharts` over drawn widgets of this board, another and none, a list naming gone and repeated charts. `words`: `deleteBoardWords`. `moves`: `moveChart` and `placeChart`. `spans`: `phoneSpans`. `geometry`: `lineGoalTop`, `barGoalTop` over grids, and `heatmapColumns` of drawn cells. | `DashboardTests` |
| `js-boards-rates.json` | `dashboard.js` in Europe/London, en-US, over 70 drawn trackers of every substrate with every kind of goal (streaks of each cadence, reaches latest, summed, averaged, narrowed to a period or not, limits, ranges, a type that is none, `{}`), in a space or not, archived or not. `sheet`: `chartPickList` and `archivedChartable`; their answers for no tracker; and for each tracker `chartRefusal` on four boards, `ratePeriod`, `statOptions`, `defaultDraft`, `sourceOptions` and `leadStat` for eight types and eight configs (a row a type, the stats space-separated). `rates`: `goalRate`, `rateFigure` and `hasGoalLine` over drawn entries at the moments. `drafts`: `draftFromWidget` of a drawn widget (unknown types, periods, reductions and stats among them), an edit of it, `draftFields` of both with the clock pinned at `now`, and `saved`: the drawn widget's record with each spread over it as `trackerStore.updateWidget` spreads it (a blank title takes the stored one off). | `DashboardTests` |
| `js-boards-tiles.json` | `dashboard.js#widgetTile(widget, tracker, entries, now)` in Europe/London, en-US, with the clock pinned at `now`. `pool`: 60 drawn trackers (the first is none: a deleted tracker). `tiles`: 200 drawn widgets of every type, range, period, reduction, stat, goal line, dataset basis and field key (an unknown one of each included), each naming a tracker of the pool by its place (`t`), with drawn entries about `now`. A calendar's chart is written short: its column sizes, first and last keys, every cell's step, today's place, how many days are to come and the `[place, value]` of its days with a value. `preview`: `widgetTile` of every widget of `preview-london-2026-10-18T2020.json`'s `dashboards` variant (check-sharing's), at its moment, by the widget's URI. | `DashboardTests` |

## The readers of 05 that read a project or an occurrence: tracker settings, the export, Let it go (`js-readers-late-*.json`)

Written by `ios/Tools/trackerkit-data/readers-late.mjs` for unit 2i2:
`Util/Forms/TrackerSettings.swift`, `Util/Export/ExportData.swift` and
`Util/Home/HomeLetGo.swift`. Each row is an input and what the web's own
function made of it, and a Swift suite runs every row. The inputs are the
specs' vectors (05 §5.6, §5.11, §5.17), the check scripts' rows
(check-tracker-form's goal periods, check-you's and check-timeprojgame's
CSVs, check-home's sidebar case) and draws from a seeded generator, so the
files are stable. The clock is pinned where the JS reads it (`goalPeriods`
buckets on it; `configLine` and a project CSV judge a linked step's goal at
it; the downloads stamp `exportedAt` with it). A record in a row is
`{ substrate, uri, rkey, space?, value }` and an entry `{ rkey, value }`; a
number is itself when whole, else the 16 hex digits of its bits. A record a
whole document holds is drawn in the shape and key order the JS store holds
(`{ substrate, uri, cid, rkey, space, value }`, `cid` null for none), so the
JS's text and the port's are compared byte for byte. A drawn dataset goal
never binds by a key that is none (the port binds nothing there, 00 C-52;
TrackerSettingsTests pins that by hand). The
suites read them through `Util/JSReadersLateFixture.swift`, which reads a
larger run of the same exporter from a scratch folder when
`TRACKERKIT_READERS_LATE_FIXTURES` names one.

| File | What it holds | Read by |
|---|---|---|
| `js-readers-late-settings.json` | `trackerSettings.js` in Europe/London, en-US: `plural` and `lockNote` of counts; `fieldTypeWord` and `fieldDetail` of drawn fields (every type, scales that are text, negative, `true` or past 6, vocabularies holding `null`); `rollupDetail` of drawn expressions over drawn fields (digits, `_`, a label that is `0`, a key there twice, `é`, labels holding `*` and `/`); `goalEquals` of every pair of 22 variants (`pairs`, by index into `variants`: the bench's, key order, a `null` value, two spellings of é) and of 120 drawn pairs; `goalPeriod` and `goalScaleOf` of drawn goals; `form`: check-tracker-form's five goal-period cases at a pinned today. | `TrackerSettingsTests` |
| `js-readers-late-trackers.json` | `trackerSettings.js` over 110 drawn trackers of every substrate (and one this app does not know), their entries (dates a month lacks, `garbage`, none) and goals, at 16 moments (both of 2026's clock changes, month and year ends): `settingsSummary`, `firstEntryDay`, `visibilityWords`, `goalScaleOf`, `goalMeasure` (points, scale, unit and its `fmt` of nine samples), `goalPeriods` with `n` of 1 to 6 (bars, target, `fmt`, counts, period and its word, `current`), `categoryRows` and `configLine` (with a draft's substrate and method, and a project's linked steps resolved from `ctx`). | `TrackerSettingsTests` |
| `js-readers-late-export.json` | `exportData.js` in Europe/London. `csv`: `trackerCsv` over 05 §5.11's five, check-you's game, cricket and number, check-timeprojgame's project with and without `ctx` (and with a `ctx` with no `now`, judged at the pinned clock), awkward cells (quotes, commas, line feeds, carriage returns, a list, an object, a `createdAt` that is no date, a number or `true`), a game whose rounds are no list, and 90 drawn trackers. `downloads`: the files `exportTrackerCsv` and `exportTrackerJson` hand `downloadFile` (a stand-in DOM), for 15 names `slug` turns into file names (`İstanbul`, the Kelvin sign, 70 letters, symbols only, `null`, a number). `documents`: what `exportAllJson` hands `downloadFile` for an empty state, the two running clocks of 05 §5.11, an optimistic follow (`cid: null`) and six drawn accounts (records in and out of a space, numbers like `1e21`, control characters). | `ExportDataTests` |
| `js-readers-late-letgo.json` | `homeLetGo.js` in Europe/London. `keys`: `letGoKey`. `with`: `withLetGo(records, new Set(letGo), now)` over 100 drawn record lists (store records and bare values, finished or not, keys that do and do not name an occurrence: `01`, `1e0`, `0x1`, a day a month lacks, a key there twice) and moments (none, an Invalid Date), each record read back as `{ uri, rkey, value }`. `later`: `laterWithLetGo` asked of drawn days. `sidebar`: check-home's "let go: kept on this device" (the artboard variant, built 20:20 Sunday, read 09:00 Monday): the check-ins cut to the evening, the device settings, the records, the key of last night's catch-up, and `soonestCheckin` before and after `withLetGo`. | `HomeLetGoTests` |

## The store's pure load and leak logic (`js-store-pure-*.json`)

Written by `ios/Tools/trackerkit-data/store-pure.mjs` for unit 3j of K3.3
(02 §1.5, §2.6, §2.8, §2.10, §2.11: `Store/Pure/LeakRule.swift`,
`LocalOverlay.swift`, `ClockResolution.swift`, `SpaceMerge.swift` and
`AutoEntryDiff.swift`). `trackerStore.js` is bundled (esbuild, as
`scripts/check-shell.mjs` bundles it) with its private names exported and a
setter of its `did`, `agent`, `state`, `timerEpoch` and `_spaceFailStreak`
added at the end, and four modules stood in for: the outbox (in memory,
every op it is handed noted), `spaceStore.js` (the space state and URIs a
case gives), `spaceService.js` (`loadSpaceBundle` answers a case's bundle, or
throws for a space the case names) and `connectionService.js`
(`listForeignRecords` answers a case's records and `capped`). A connection
case runs offline, with the flush's timer cleared after it, so nothing is
drained. Each file starts with the spec's own cases (02 §5.5, §5.6 A to O,
§5.20), then cases from a list of awkward ones and a seeded generator. A
record is the object the store holds (`{ uri, cid, rkey, space?, value }`,
`substrate` on a tracker), with no key for what it lacks. London.

The committed files are one helping. `store-pure.mjs#build` writes as many
as it is asked for from other seeds; a test reads those from the folder
`TRACKERKIT_STORE_PURE_FIXTURES` names (`Store/JSStorePureFixture.swift`).

| File | What it holds | Read by |
|---|---|---|
| `js-store-pure-leak.json` | `canReference(dest, uri)` of ten destinations and twenty URIs (a missing key is `undefined`: permissioned and public URIs, bare spaces, another app's space type, malformed ones); `namesSpace(value)` of scalars, lists and objects, and of chains of objects, of lists and of both by turns, 0 to 20 deep around a space record's URI; `inferSpace(collection, record)` of 22 collections and 25 records (parents in each field, in two at once, not strings, naming no space, another app's type), `result` absent for null; `spaceOf(record)` of `{ uri, space? }`. | 02 §5.7: `LeakRuleTests` |
| `js-store-pure-overlay.json` | `did`: the account. `cases`: `slices` (the store's slices, an empty list and a null singleton left out; every key was passed), `local` (`[{ op, queued }]`, the Map's order by op key) and `result`, what `overlayLocalWrites` left, spelled like `slices`. The first case is 02 §5.5's; then a case of the rules under it (an emptied entry list, a space op, singleton ops in a space or under another key, a timer and a comment op), one with no writes, and 62 drawn: trackers in and out of spaces (some with only a space-form URI), entries under trackers that are gone, list slices, singletons with an empty `cid`, `updatedAt` missing, odd or tied, and ops of every kind with tied `ts`. | 02 §5.5: `LocalOverlayTests` |
| `js-store-pure-overlay-entries.json` | Spelled as `js-store-pure-overlay.json`: `did` and `cases` of `slices`, `local` and `result`, over entry writes alone. 36 drawn cases: one or two trackers (one in a space or not), their lists unsorted and often holding one rkey twice (in its space or not, some with a space-form URI only), entries tied on `date` and `createdAt`, every entry its own `cid`, and up to twelve puts and deletes mostly of keys a list holds, with tied `ts`, queued or flushed, some under a tracker with no list. Which record a put replaces, and whose `cid` it keeps, depends on the order the list is in at that write. | 02 §2.6: `LocalOverlayTests` |
| `js-store-pure-clock.json` | `cases`: `current` (`state.runningTimer`), `read` (`"failed"`, `"absent"` or the timer record's value), `local` (the load's write of `timer/self` as `type`, the put's `tracker` and `startedAt`, `ts`, `queued`; the op is `{ key, id: "timer-<ts>", did, type, collection, rkey: "self", record: { $type, tracker, startedAt, createdAt }, space: null, ts }`), `epochMoved` (the epoch at the start was 1, the store's 0) and `result`, `resolveClock`'s answer with no key for what it left out. The first fifteen are 02 §5.6's A to O; then every pairing of four clocks, eleven reads and nine writes, the epoch moved in one of seven. | 02 §5.6: `ClockResolutionTests` |
| `js-store-pure-spaces.json` | `sequences`: one session each, `_spaceFailStreak` starting empty and `state` holding `held` (trackers, entries, folders, challenges and participations, public and in each space) at every step. A step: `space` (`state`, what `getSpaceState()` answered, and `uris`, `allSpaceUris()`), `base` (the public load), `bundles` (each space's, `failed` naming what did not read), `throws` (a space whose read threw), and `result` (`mergeSpaceData(base, read)`, no `partial` key where it gave none), `reads` (the `read` Map as `[space, collections]`) and `streak` (`_spaceFailStreak` after, as `[key, count]`). The first sequence has the reads throw three times and then read whole; 18 are drawn, one space of each failing more often than the others, so a streak reaches three. | 02 §2.10: `SpaceMergeTests` (in `LocalOverlayTests.swift`) |
| `js-store-pure-connection.json` | `rows`: `tracker` (a connected number tracker, in a space or not, scale 0 or 1, `visibility` of every kind), `existing` (its entries: hand-logged, `auto` true or 1, `backfill`, a value as text or none), `records` (the source's, by `createdAt`), `history`, `capped`; `derived` (`utils/connection.js#deriveEntries` of the records with the sync's `since`, as `[date, value]`), `result` (`syncConnectedTracker(tracker, { history })`) and `ops` (every op it queued, in order: `type`, `rkey`, `space` where there is one, `record` for a put). The first three rows are 02 §5.20's forward, history and capped history; 70 are drawn. | 02 §5.20: `AutoEntryDiffTests` |

## The device stores and the check-in setup's normalisers (`js-store-device-*.json`)

Written by `ios/Tools/trackerkit-data/store-device.mjs` for unit 3j of K3.3
(02 §1.14, §1.17, §2.18, §2.22, §2.24: `Store/Pure/CheckinSetupNormalize.swift`,
`Store/CheckinDeviceStore.swift` and `Store/ComposeRequests.swift`).
`trackerStore.js` is bundled (esbuild) with its private names exported and a
setter of its `state`, and two modules stood in for: `utils/tid.js` (its
`generateRkey` answers `tid`, the rest is the real module) and
`state/toastStore.js` (a toast is noted, with no timer).
`state/checkinDevice.js` is bundled with React's hook stood in for and
`services/pushService.js` replaced by one that notes each
`forgetPushAccount`; each sequence gets a module of its own over a
localStorage of its own, imported once that is seeded. `state/uiStore.js`
is loaded as it is, a module for each sequence. While a case runs `Date` is
pinned to its moment. A key left out is an argument the JS was not given
(`undefined`). A timestamp is one both V8's `Date.parse` and `JSDate.parse`
read alike, or one neither reads. Each file starts with the spec's own
cases (02 §5.9, §5.11, §5.12) and the check scripts' (`check-checkin.mjs`'s
device group, `check-home.mjs`'s Let go, `check-shell.mjs`'s composer
registry), then cases from a list of awkward ones and a seeded generator.

The committed files are one helping. `store-device.mjs#build` writes as many
as it is asked for from other seeds (`zones` gives each one's zone); a test
reads those from the folder `TRACKERKIT_STORE_DEVICE_FIXTURES` names
(`Store/JSStoreDeviceFixture.swift`).

| File | What it holds | Read by |
|---|---|---|
| `js-store-device-setup.json` | `now`, the clock; `tid`, `newCheckinId`'s TID; `refusedWords`, the toast `refuseSpaceTrackers` pushes. Rows of `clampText(value, max)` (text of every kind, emoji past 64, whitespace JS trims and does not, maxes down to -2), `cleanPauses(list)` (stamps with `Z`, an offset, none, a date alone; ones that do not parse; ends at, before and after starts; ties; 70 stretches; lists that are no list), `endPausesAt(pauses, at)` (`at` an ISO instant), `normalizeSchedule(schedule)` (every kind, a kind unknown, `""` and not a string; counts as text, fractions, negatives, `"Infinity"`; periods; days of every kind; the device's keys), `normalizeCheckin(checkin)` with its own `now` (`result` null for none), `cleanCheckinTrackers(list)` and `refuseSpaceTrackers(list)` (public, space and malformed URIs, 70 of them), `newCheckinId(wanted)` over `states` (the setup's check-in ids and the occurrences' `checkin`, either of which may be no string; one with `a` to `a-999` taken), and `reorderBy` of check-ins by `id` (`reorderCheckins`) and of tracker URIs (`reorderTrackers`), `keys` left out for none. | 02 §5.9: `CheckinSetupNormalizeTests` |
| `js-store-device-settings.json` | `zone` (London); `sequences`: `now`, the clock as the sequence starts; `stored`, localStorage before it (nothing, texts the store writes, texts that are not JSON or the wrong kind of JSON, let-go lists with keys it refuses, the shortcuts switch spelled every way); `steps`, each what it did (`bind` did, `set` id fields, `forgetCheckin` id, `setLater` id date uri on?, `clearLater` id date, `setLetGo` key on?, `shortcuts` on, `forgetAccount` did, `clock` now), `result` for the calls that answer, `forgot` (the DIDs `forgetPushAccount` was told) for `forgetAccount`, then `snapshot` (`getCheckinDevice()`), `settings` (`deviceSettingsFor` of each id the snapshot holds and of the step's) and `stored` (localStorage after). The spec's and the check scripts' sequences come first, then one at each moment of the zone list with Let go keys 2, 3 and 4 days old and Later days 13, 14 and 15 days old (the prunes' cut-offs), then 70 drawn; the moments sit around London's two clock changes. Left out: a stored settings entry that is not an object, and a Later entry that is not a list of strings (`CheckinDeviceStore.swift`'s header; `CheckinDeviceStoreTests` holds the Swift's reading of those). | 02 §5.11: `CheckinDeviceStoreTests` |
| `js-store-device-settings-santiago.json` | The same in America/Santiago, whose clocks change at midnight (a day's 00:30 can be a time that day never has): the cut-off sequences and 30 drawn. | 02 §2.22: `CheckinDeviceStoreTests` |
| `js-store-device-compose.json` | `maxQueued`: `MAX_QUEUED`. `sequences`: `steps` of `do`: `open` (`openBskyCompose({ n })`, or with no payload when `n` is left out) or `handler` (`setBskyComposeHandler` of `record`, which notes each payload's `n`; `echo`, which notes it and, for an `n` that leaves 1 by 4 and is below 100, opens `n + 100` from inside itself; or `none`, which clears it); then `got`, every payload a handler has had so far (its `n`, null for none), and `pending`, `pendingBskyCompose()`. The first is 02 §5.12's, then one that opens from inside the handler while the queue is handed over, then 60 drawn. | 02 §5.12: `ComposeRequestsTests` |

## The draft and its producer (`js-drafts-*.json`)

Written by `ios/Tools/trackerkit-data/drafts.mjs` for 05 §4.2 step 4's
producer, which unit 2j builds: `Util/Forms/TrackerDraft.swift`
(`TrackerDraft`, `Drafts`, `DraftLimits`). Each row is an input and what
the web's own `trackerDraft.js` made of it, in Europe/London and en-US, and
`TrackerDraftTests` runs every row. A draft is written as the JS holds one
(the keys of `EMPTY_DRAFT`, a `visibility` left out where it is undefined,
quick picks' figures as text, editor rows with their ids) and is read with
`JSDraftsFixture.draft`. A record key the JS made with `generateRkey()` (a
TID) is written `*new*`, which is what the Swift side's `newId` hands out;
the drawn rows' own ids are `id-…`. -0 is written 0. The generator draws
only what a Swift draft can hold (a whole `scale`, the input methods, entry
modes and result modes this app knows, text where the JS would throw on
anything else). The suite reads a larger run of the same exporter from a
scratch folder when `TRACKERKIT_DRAFTS_FIXTURES` names one.

| File | What it holds | Read by |
|---|---|---|
| `js-drafts-build.json` | `now`: the bench's T0, 19 September 2026 09:00 London. `rows`: check-tracker-models' twelve `buildFields` cases and the other drafts its "tracker draft" group asks about, check-timeprojgame's two project drafts and `EMPTY_DRAFT`, then 170 drawn drafts of every substrate (and none), input method (and the retired `timer`, and one of another substrate), colour, visibility, connection and goal, with quick picks, ratings, categories, columns, totals, scorecards and steps holding the awkward values (figures as text, `0x10`, `1e2`, blanks, scales of `"2"` and 9, CJK, emoji, ZWJ families and stacked consonants past the limits). For each: `buildFields`, `blockerFor`, `withDefaultGoal` (`same` where it answered the draft itself), `summaryLine` with `label`, `previewReading`, `specReadBack`, `namePlaceholder`, `previewPace` with `paceArgs` (scale, unit, substrate), `draftGoalPeriod` and the glyph `trackerGlyph.js#draftAsTracker` gives. | `TrackerDraftTests` |
| `js-drafts-spec.json` | `now`: T0. `rows`: spec texts (the bench's, then `serializeSpec` of 150 drawn drafts' fields with lines cut and added: no visibility line, `bounds: step …`, `decimals`, `input: constructor`, repeated and overlong categories, a substrate that is none) with `draftFromSpec(parseSpec(text))` (null without a substrate), `buildFields` of it and `specReadBack`. | `TrackerDraftTests` |
| `js-drafts-presets.json` | `now`: 05 §2.33.4's moment, 18 October 2026 20:20 London. `draftFromPreset` and `presetFields` of each catalogue preset (`catalogue`, by id), each first-run idea's preset (`ideas`, the preset as it is) and 120 drawn presets (`drawn`) with every kind of value where a key is read (`scale` of `'Infinity'` and `[3]`, units of `0`, quick picks that are not a list, connections that are text, columns that are scalars, steps that are `null`). | `TrackerDraftTests` |
| `js-drafts-parts.json` | The smaller exports: `clampText` and `graphemesOf` of texts in every script the limits meet, `cleanRating`, `cleanCategories`, `addCategory`, `serializePresets` (drawn rows) and `deserializePresets`, `serializeMilestones`, the kinds (`OPTION_GROUPS`, `NOTE_PRESET`, `presetFor` of every substrate and input method, `optionForPreset`), `applyPreset` and `pickPreset` (`same` where it answered the draft itself) and `withConnection` of drawn drafts, and the limits with `emptyPreset` and `EMPTY_DRAFT`. | `TrackerDraftTests` |

## The clock, time tracking and a typed session (`js-time-*.json`)

Written by `ios/Tools/trackerkit-data/time-setup-reminders.mjs` for 04
§5.15 (unit 2h, its first builder): `Util/Time/ClockMemory.swift`
(`ClockMemory`, `Clocks`), `TimeTracking.swift` and `TimeEntry.swift`,
against the web's own `clock.js`, `timeTracking.js` and `timeEntry.js`.
Each row is an input and what the JS made of it, and a Swift suite runs
every row. The inputs are a list of awkward cases and draws from a seeded
generator, so the files are stable; they change when one of those modules
does. The exporter stops when a module exports a name it does not read, or
when one of their constants changes. A number is itself when it is a whole
number JSON holds exactly, else the 16 hex digits of its bits; a moment is
whole milliseconds since 1970; an entry is `{ rkey, value }` and a tracker
`{ substrate, uri, value }`. Left out, as the Swift is narrower there on
purpose: a `choice`, `note`, `startedAt`, `endedAt` or `createdAt` that is no
string where a session is read; a tracker's `categories` that is no list of
strings; a session start that is no date, or a length past an `Int`, in
`seedFor`; a day text only V8 reads (`+002026-09-19`); a memory text nested
deeper than `TrackerJSON.maxDepth`. The suites read the files through
`Util/Time/JSTimeFixture.swift`, which reads a larger run of the same
exporter from a scratch folder when `TRACKERKIT_TIME_FIXTURES` names one.

| File | What it holds | Read by |
|---|---|---|
| `js-time-clock.json` | Europe/London. `elapsed`: `elapsedSeconds(s, now)` of starts of every form (none, empty, no date, a bare day, local times, offsets, fractions, a space for the `T`) at three moments. `armed`: `armedClockTracker(trackers, running, last)` and `timeTrackers(trackers)` over drawn lists (time trackers archived and not, other substrates, none, two that share a URI, the two spellings of é), each answer an index into `trackers`. `memory`: a stand-in localStorage holding `raw` (nothing, text that is no JSON, JSON that is no object, lists, duplicate keys, nested values, numbers JSON writes another way, `__proto__`, a byte order mark, array-index keys), then `steps` of `read` (`did`, the answer `r`) and `write` (`did`, `uri`, the text left in the store `raw`), with DIDs that are array indexes, names on `Object.prototype` and both spellings of é. | `TimeTrackingTests` |
| `js-time-tracking.json` | Europe/London. `weeks`: drawn sessions (with values, dates, starts and ends of every form the port reads as the JS does) at eight moments around both clock changes, a running clock or none and the asking page's `trackerUri`: `weekEntries` (indexes), `weekByCategory` (`cats`) and `todaySessions` (`today`, `i` the row's entry's index). `clocks`: `clockModel`. `conflicts`: `conflictChoice`, with `drop`, `dropFor` of each stop's rkey and of one that is none. `live`: `liveConflicts`. Then the rows that read no zone: `stops`, `choices`, `starts`, `fits`, `issues` (every script, emoji and ZWJ families at the limits, the final sigma, both é), `renames`, `removes`, `restores` (`index` null where the JS was handed none), `moves`, `adds`. | `TimeTrackingTests` |
| `js-time-tracking-santiago.json` | `weeks`, `clocks` and `conflicts` in America/Santiago, around 6 September 2026 (midnight skipped) and 5 April 2026 (an hour repeated). | `TimeTrackingTests` |
| `js-time-entry.json` | Europe/London. `fmt`: `fmtMin` of whole and half minutes, NaN, the infinities, -0 and numbers past 2^53. `parse`: `parseMin` of typed text (the spec's, every separator, the JS whitespace and what is not, other digits, the regex's backtracking, drawn strings of digits and separators). `before`: `dayBefore`. `seeds`: `seedFor` of no session and of drawn sessions (a start as an ISO instant, a local time, a number of milliseconds, a bare day, `createdAt` or none; values as text, booleans and fractions; days and categories that are no string). `spans`: `spanMinutes` and `crossesMidnight`. `saves`: `canSaveSession` over every flag. `times`: `sessionTimes` over the days of `before` and drawn minutes past either end of a day. `options`: `categoryOptions`. `locks`: `timeLocked`. | `TimeEntryTests` |
| `js-time-entry-santiago.json` | `before`, `seeds` and `times` in America/Santiago, around the same two days. | `TimeEntryTests` |

## The check-in setup and reminders (`js-checkin-setup*.json`, `js-reminders*.json`)

Written by `ios/Tools/trackerkit-data/time-setup-reminders.mjs` for 04 §5.6
and §5.7 (unit 2h, its second builder): `Util/Checkin/CheckinSetup.swift`
and `Reminders.swift`, against the web's own `checkinSetup.js`,
`reminders.js` and `backend/lib/push-schedule.js`. Each row is an input and
what the JS made of it, and a Swift suite runs every row. The inputs are a
list of awkward cases and draws from a seeded generator (mulberry32), so the
files are stable; they change when one of those modules does. The exporter
stops when `checkinSetup.js` or `reminders.js` exports a name it does not
read, or when one of the limits it checks changes. A moment is whole
milliseconds since 1970; a tracker is `{ substrate, uri, space?, value }`; a
draft is the JS's draft object, every field. Left out, as the Swift is
narrower there on purpose: a device time or a draft number that is no string
or no whole number, a window with both spellings, a timestamp V8 reads that
`JSDate.parse` does not (`2026-02-30T00:00:00Z`), a tracker with a `health`
key (the Swift reads it as Apple Health's link, 00 C-8), two canonically
equal spellings of one URI in a table, and in the parity rows a device window
ending at `24:00` (where the web app and its server already part; 04
§2.5.1). The suites read the files through `Util/Checkin/JSSetupFixture.swift`,
which reads a larger run of the same exporter from a scratch folder when
`TRACKERKIT_SETUP_FIXTURES` names one.

| File | What it holds | Read by |
|---|---|---|
| `js-checkin-setup.json` | Europe/London. `howMany` of record values (numbers past the limits, text, booleans, lists), `joins`, `clocks` (`cleanClock`), `cleanTimes`, `days` (`cleanDays`, `daysPhrase`), `trackerCounts`, `windows` (`windowOf` of drawn devices), `schedules` (`scheduleWords` and `checkinName` of drawn check-ins and devices). `drafts`: `draftFrom` of a drawn check-in (or none) and device, then drawn edits as the form makes them, with the draft's `schedule`, device (`saves`), `key` (`draftKey`), `note` (`timesNote`), `errors` (`validateDraft` with drawn `opts`), `add` (`addTimeSlot`), `removes` (`removeTimeSlot` at -1, 0 and the last slot), `dirty` (`isDirty` against the first draft) and `prompts` (`promptChanges`). `walks`: add, take out and type, step by step (`op`, `i`, `t`), with the slots, flags, count and key after each. `suggestTime`, `suggestName`, `moves` (`moveIn` with and without hidden URIs), `moved` (`movedWords`), `saved` (`savedTrackerUris`), `crosses` (`windowCrossesMidnight`). | `CheckinSetupTests` |
| `js-checkin-setup-trackers.json` | Europe/London. `pool`: every tracker (archived, connected to a known app, another app, an empty or numeric collection, in a space by field or by URI, an empty `space`, names with accents and case, colours as labels, hex and numbers, a twin URI). `cases`: a drawn `set` of the pool's indexes with `ask` (`canAsk`, `notAskedWhy` per tracker), `included` and `choices` (`trackerChoices`), `list` and `order` (`orderRows`, the tracker as its index in the set), `counts` (`trackerCounts`), `asked` (`askedTrackers`, indexes), `checkin`, `device`, `row` and `bare` (`checkinRow` with the table and without), `toggles` (`toggleIn`). | `CheckinSetupTests` |
| `js-checkin-setup-pause.json` | Europe/London, around both clock changes and the year's end. `after` (`dayAfter`, an Invalid Date at 1e9 days), `ends` (`pauseEndFor` of real and impossible days), `states` (`pauseState` of ISO instants, local times, a bare day and what is no date), `words` (`untilWords` in en-GB and en-US, with `now` and without). | `CheckinSetupTests` |
| `js-checkin-setup-pause-santiago.json` | The same in America/Santiago, whose clocks skip midnight on 6 September 2026. | `CheckinSetupTests` |
| `js-reminders.json` | Europe/London. `schedules`: drawn check-ins and devices, zones (one that is no string, one `Intl` does not know) and account pauses: `reminderEligibility`, `reminderSchedule`, `reminderFingerprint`, and `sameMoments` with the row `against` names. `rows`: `reminderRow` of drawn inputs (keys left out where the JS had `undefined`), and of none. `privacy`, `reminds` (`deviceReminds`), `texts` (`reminderText` of names around the `check-in` suffix: case, NBSP and tab, the Kelvin sign, a non-breaking hyphen, drawn strings), `payloads` (`reminderPayload`'s `url` and `tag` of ids to encode), `paused` (`isPausedAt`). | `RemindersTests` |
| `js-reminders-parity.json` | `bench`: check-reminders' five cases, `momentsForDay` of the schedule `reminderSchedule` sends (read back through `normalizeScheduleInput`), 21 days from Monday 12 October in London. `moments`: the same for set and drawn cases in nine zones (London, Santiago, Los Angeles, St John's, Lord Howe, Chatham, Kolkata, Kathmandu, UTC) on the days around each zone's 2026 clock changes. `instants` (`zonedInstant`), `next` (`nextMoment` of seven schedules from ten moments), `stale` (`isStale`). | `PushScheduleParityTests` |

## The tracker form: New tracker and a tracker's settings (`js-tracker-form-*.json`)

Written by `ios/Tools/trackerkit-data/tracker-form.mjs` for unit 2j2:
`Util/Forms/TrackerForm.swift` (`TrackerForm`). Each row is an input and
what the web's own `trackerForm.js` made of it, in Europe/London and
en-US, and `TrackerFormTests` runs every row. Drafts are written as in
`js-drafts-*.json` and read with `JSDraftsFixture.draft`; a record key the
JS made with `generateRkey()` is `*new*`, except in `draftFromTracker`'s
draft, whose minted ids are `tid-1`, `tid-2`, ... in the order the JS
minted them (a counting `newId` gives the same). A step row always has its
`trackerUri` key (05 §2.3.21). The suite reads a larger run of the same
exporter from a scratch folder when `TRACKERKIT_TRACKER_FORM_FIXTURES`
names one.

| File | What it holds | Read by |
|---|---|---|
| `js-tracker-form-drafts.json` | `rows`: check-tracker-form's drafts (each kind as `pickKind` makes it, the amount `Run`, the form `Strength` and its Save cases, the rating upside down, From another app with three sources, the yes-or-no `Smoking`, the project `Reno`, the counts), then 105 drawn drafts of every substrate (and none), with quick picks, ratings, categories, columns, totals, scorecards, steps, connections and goals bound to columns. For each: `kindOf`, `inputWords`, `createBlocker`, `settingsBlocker` with drawn `storedKeys`, each step's `stepBlocker`, `reachableStep` and `stepValue` (with drawn `visibility` and `space`), `shapeOf` (its connection with no `connectedAt`), `questionFor`, `previewModel` with a drawn `subtitle`, `projectStepsWords`, and what `pickKind` (a drawn kind), `setNoteStyle`, `setPrecision` and `setPolarity` make of it (`same` where the JS answered the draft itself). | `TrackerFormTests` |
| `js-tracker-form-settings.json` | `rows`: check-tracker-form's stored trackers and edits, then 80 drawn stored trackers of every substrate (retired and unknown inputs, scales as text, past 6 and below 0, steps as text and 0, quick picks with and without ids, colours as hex, step rows linked, unlinked and with no id, finish-by instants near midnight and none, some in a space), each with `draftFromTracker`, `locksFor` at a drawn count, a drawn edit of the draft (names, prompts, who sees it, goals, inputs, precision, steps, quick picks, columns retyped, renamed, added, removed and blanked, totals, scorecards, project steps relinked and reordered), its `settingsPatch` (`{ set, removed }`), `draftChanged`, `previewTracker` and `removedParts`, and for columns and totals `keepRowIds` of the draft read again after a drawn stored change. `keepDrafts`: `keepRowIds` of hand-made drafts. | `TrackerFormTests` |
| `js-tracker-form-parts.json` | The constants (`KINDS`, `AUTO_KIND`, `NOTE_STYLES`, `NUMBER_INPUTS`, `STEPS`, `ONE_PAGE`, `VISIBILITY`, `kindById`); `precisionOptions`; `rescaleGoal` of drawn goals; `goalLineFor` of 160 drawn goals over 13 shapes (a dataset column with no key among them); `defaultGoal` of every type and shape; `copyName` (CJK, emoji, ZWJ families, no-break spaces at the cut); `folderChoices`; `stepForPath` and `pathForStep`; `searchIdeas` of 35 queries (accents, compatibility letters, capitals, one letter) at two limits; `draftFromIdea` and `ideaWords` of every preset and first-run idea; `checkinsWith`, `membershipToggles` (two spellings of é), `checkinTitle` and 60 drawn `checkinWhen`; 42 `mergeMilestones` cases; 28 `setColumns`/`setTotals` cases; `autoPreviewTile` over facts, connections, units and imports; 120 drawn `sameValue` pairs. | `TrackerFormTests` |

## The store's queue and drain, step by step (`js-store-core-drain.json`)

Written by `ios/Tools/trackerkit-data/store-core.mjs` for unit 3k of K3.4
(02 §1.3, §1.18, §2.4, §2.21: `Store/TrackerStore+Drain.swift` and
`TrackerStore+Lifecycle.swift`). `state/trackerStore.js` is bundled
(esbuild, as `scripts/check-shell.mjs` bundles it) with its outbox in memory
(ordered as IndexedDB orders it: `ts`, then the key by UTF-16 code unit), its
toasts recorded (up until a `close` step), and `enqueuePut`,
`enqueueDelete`, `enqueueDeletes`, `forgetRefused`, the flush timer,
`setSync` and `getSync` exported. Each sequence starts from `resetTrackers`,
online, and `initTrackers` for `did:plc:me` with a fake agent whose reads
answer empty and whose writes take the step's `answers` in order (past the
end, a write lands). `setTimeout` is the exporter's own while the sequences
run: only the flush's debounce fires, and only at a `tick`; `Date.now()` is
pinned to `start` and moves only at a `wait`. The sequences are 02 §5.18 and
§5.23's rows and check-shell's "refused writes" cases, then forty drawn from
a seeded generator. Zone-free.

The committed file is one helping. `store-core.mjs#build` writes as many as
it is asked for from other seeds; the test reads those from the folder
`TRACKERKIT_STORE_CORE_FIXTURES` names (`Store/JSStoreCoreFixture.swift`).

| File | What it holds | Read by |
|---|---|---|
| `js-store-core-drain.json` | `did`, `start` (the pinned moment), `flushDebounceMs`. `sequences`: `steps` of `do`: `put` (`enqueuePut(collection, rkey, record, space)`: trackers public or in a space, entries whose space follows their tracker, folders, some naming a space, the clock's singleton), `delete`, `deletes` (`enqueueDeletes`, none to three keys), `flush` and `tick` (the debounce runs out) with `answers` (`"ok"` or `{ status, code }`, `{}` for no answer), `claim` (`claimRefused(uri)`, the URI null in some), `wasRefused`, `forget` (`forgetRefused(uri)`, what `deleteTracker` calls), `close` (every toast taken down), `offline`, `online` (`navigator.onLine`), `wait` (`ms`), `reset`, `init`. After each step: `calls` (the writes, `kind`, `collection`, `rkey`, `space`, a put's `record`), `toasts` (`message`, `kind`), `refused`, `queued` (`key`, `type`, in the drain's order), `sync` (`online`, `pending`, `syncing`), `timer` (a flush is set to come), `loads` (the loads the step started) and `result` (a claim's or `wasRefused`'s answer). | 02 §5.18, §5.23: `DrainLoadTests` (in `DrainLoadTests+JS.swift`) |

## The store's load, time sessions and clock, step by step (`js-store-load-steps.json`)

Written by `ios/Tools/trackerkit-data/store-load.mjs` for unit 3k of K3.4,
its second half (02 §1.4, §1.9, §2.5 to §2.8: `Store/TrackerStore+Load.swift`
and `TrackerStore+Time.swift`). `state/trackerStore.js` is bundled as for
`js-store-core-drain.json`, with `generateRkey` handing out the file's
`tids` in order and `known` exported, and run with `localStorage` a map of
the exporter's (what a `paint` step writes, and what `persist()` writes).
The account is signed in with a fake agent over a PDS in memory, answering
as TrackerKit's `PreviewStoreServices` does: `listRecords` a collection's
records in the order first put, `getRecord` a record or `RecordNotFound`, a
write kept there (a put's `cid` is `bafypreview<n>`, n counting the puts).
`setTimeout` fires only the flush's debounce, at a `tick`; `Date.now()` is
pinned to `start` and moves only at a `wait`. Each sequence starts from
`resetTrackers`, online, over an empty PDS. Before a load with an entry of a
space tracker queued (or a queued entry op whose key such an entry has), the
run drains, as a `tick` step of its own: there the JS's optimistic row,
which names no space, and the Swift's, which has its space-form URI, differ
on purpose (02, Build corrections). The sequences are 02 §5.16 #7, #8, #12,
§5.17, §5.18 rows 8 to 12, §5.24, §5.26 and the clock a load settles, then
twenty-four drawn from a seeded generator. Zone: London.

The committed file is one helping. `store-load.mjs#build` writes as many as
it is asked for from other seeds; the test reads those from the folder
`TRACKERKIT_STORE_LOAD_FIXTURES` names (`Store/JSStoreLoadFixture.swift`).

| File | What it holds | Read by |
|---|---|---|
| `js-store-load-steps.json` | `did`, `start`, `tids` (the record keys each sequence hands out, in order). `sequences`: `steps` of `do`: `seed` (`records`: `collection`, `rkey`, `cid`, `value`, into the PDS), `paint` (a `snapshot` for the next sign-in), `init`, `reset`, `load` (started, not waited for), `fail` (the reads of `collection` fail with `error` `{ status, message }`, the next `times` of them or all), `clearFailures`, `hold` and `release` (the next read of `collection` held in flight, then let go, or failed with `error`), `offline`, `online`, `wait` (`ms`), `tick`, `put` (`enqueuePut`), `startClock` (`tracker`, `category`), `stopClock`, `cancelClock`, `settleLocalClock`, `restoreClock` (`running`), `setClockCategory` and `setClockNote` (`value`), `addTimeEntry` (`tracker`, `startedAt`, `endedAt`, `category`, `note`, `durationSeconds`), `editTimeEntry` (`tracker`, `rkey`, and the keys it changes; `null` clears), `deleteTimeEntry`, `resolveTimerConflict` (`tracker`, `drop`, `keep`); an `rkey` of `tid:n` is the n-th of `tids`. `result`: what the step's call answered (`{ ok, rkey }`, null, a boolean). `after`: what the store held (`status`, `retrying`, `error`, `loadedAt`, `settledAt`, `trackers`, `entries` by tracker with each `rkey` and `value`, `folders`, `preferences` and `progress` as `uri`, `cid`, `value`, `known`, `running`, `conflicts`, `queued` with a put's `record`, `toasts`, the step's `calls` and `loads`); on a later step of a sequence only the keys that changed. | 02 §5.16, §5.17, §5.18, §5.24, §5.26: `DrainLoadTests` (in `DrainLoadTests+LoadJS.swift`) |

## Home and first run (`js-home-*.json`)

Written by `ios/Tools/trackerkit-data/home.mjs` for unit 2n2 of K2.6 and
K2.7 (05 §2.10, §2.27, §5.8, §5.13.2: `Util/Home/HomeModel.swift` and
`Util/FirstRun/FirstRun.swift`), from the web's own `homeModel.js` and
`firstRun.js`, in London, en-US. The states file reads the preview account
through the `preview-london-*.json` files above (each case names its file
and variant), as check-home's `stateOf` reads `buildFixture`. Drawn cases
come from seeded generators. A moment is whole milliseconds; a described
check-in, a catch-up card and a ledger row are arrays in a fixed order (each
file's `about` names the slots), a JS `undefined` written as null.

`home.mjs#build` writes `js-home-synth` and `js-home-firstrun` with as many
draws as asked, from other seeds; the suites read them from the folder
`TRACKERKIT_HOME_FIXTURES` names (`Util/Home/JSHomeFixture.swift`).

| File | What it holds | Read by |
|---|---|---|
| `js-home-states.json` | 48 states of the preview account: check-home's moments (D1, DD1, D1b, due soon, the catch-up hero, the random moment, the weekly count, no check-ins) and the hours around them, with what a case changes (`remindersLive`, `letGo` keys, `only` the check-ins kept, `pausedUntil`, `device` settings replaced, `later` lists, `upTo` the last entry day). Per state: `homeCheckins`, `soFarToday`, `newWeekReadings`, `todayTrackers`, `whenAsked` and `lastFinishedRkey` of each tracker and check-in, `greetingFor`; for some, `weekLedger` (order hero, upcoming, others; `hrefFor` `/t/<rkey>`) and each tracker's `rowReading` and `trackerSubtitle` with and without `offProfile`. | `HomeModelTests` |
| `js-home-synth.json` | 60 drawn check-in setups on a pool of 16 trackers (every substrate, a counter, a toggle with a weekly streak, a connected one, an archived one, one in a space): one to three check-ins of every schedule kind (an unknown one too), paused ones and an account pause, device times, windows and `remind`, occurrence records over nine days (`records`, compact), Later lists, let-go keys (malformed ones too), `remindersLive`, at 20 clocks on eight days (the changes of clocks among them). The pool's entries are one drawn set per day (`entrySets`, compact). Per case `homeCheckins`, `soFarToday`, `todayTrackers`; every fifth also `weekLedger`, `newWeekReadings` and the pool's row readings. | `HomeModelTests` |
| `js-home-words.json` | `randomStretch` over 20 windows (both spellings, past midnight, empty, none) and drawn counts and slots; `timeWords`, `daysFmt`, `ordinal` 0 to 124, `streakText`, `listWords`, `spaceSentence`, `visibilitySentence`, `friendsQuiet` (all 128 combinations), `friendsCountText`, `FRIENDS_FAILED`; `friendsToday` over drawn feed rows; `pickChallenge` over drawn challenges and participations; `dueSoon` drawn and at exactly 60 minutes and 60 minutes and 1 ms; `remindsHere`; `greetingFor`, `partOfDay`, `dateLine` (en-GB and en-US) and `weekdayOf` of 40 moments; `weekFigure` and `dayWords` over the pool. | `HomeModelTests` |
| `js-home-firstrun.json` | 80 drawn plans (chips, catalogue ideas and typed ones, both boxes, times, Apple Health picks for the iOS addition): `planCheckins`, `joinSentence`, `firstCheckin` at four hours with counts, `checkinWrites` and `plannedCounts` against drawn configs and URIs (as `[idea id, uri]` pairs); `startTimes` and `existingCheckin` of 40 drawn configs and devices; `deviceTimesWrite`; `alreadyTracking` and `startVisibility` of every idea; `seedItemsFor` of 25 drawn picks with visibilities (as pairs) and skips (step and quick pick ids left out); then directed plans and seeds over two typed ideas whose ids differ only in normal form; `numberWord` and `pickedWords`. | `FirstRunTests` |

## The store's entry actions, step by step (`js-store-entries-steps.json`), and its project-step helpers (`js-store-entries-milestones.json`)

Written by `ios/Tools/trackerkit-data/store-entries.mjs` for unit 3l of K3.4
(02 §1.8, §2.9, §2.13, §2.25: `Store/TrackerStore+Number.swift`,
`+List.swift`, `+Dataset.swift`, `+Game.swift`, `+Entries.swift` and
`Store/Pure/GameScoring.swift`). `state/trackerStore.js` is bundled as for
`js-store-core-drain.json`, with its haptics recorded, `generateRkey`
handing out the file's `tids` in order, and `localStorage` the exporter's,
empty at each sequence's start (no snapshot paints). The account is signed in with a fake
agent whose reads answer the file's `trackers` (those not `loaded: false`)
and `entries`, and whose writes are never made: the flush's timer never
fires. `Date.now()` is pinned to `start` and moves only at a `wait`. Each
sequence starts from `resetTrackers` and `initTrackers` over the same
records. The sequences are 02 §5.16 #1 to #6 and #9 to #11, §2.25's entry
quirks, 01 correction 10, the game helpers' cases, the trackers kept in a
space, and records no writer makes (a toggle day whose value is `"1"`,
`true` or `[1]`, a match whose rounds are not all objects), then
twenty-four drawn from a seeded generator. Zone: London.

Where Swift types an argument the JS takes as any value (00 C-7), the steps
hold only what a caller can pass: `endGameSession`'s and `logGameSession`'s
`result` is `win`, `loss`, `draw`, `null` or left out; a visibility word
that is not `public` and a `setGameResult` word that is not a result are
read on the Swift side as `.unlisted` and nil, which the JS does too. A
`null` note for `editDay` or title for `editListEntry` is run in the JS as
`''` (Swift's `.some(nil)`; no JS caller passes `null`: 02 §2.25 #22).

The committed file is one helping. `store-entries.mjs#build` writes as many
as it is asked for from other seeds; the test reads those from the folder
`TRACKERKIT_STORE_ENTRIES_FIXTURES` names (`Store/JSStoreEntriesFixture.swift`).

| File | What it holds | Read by |
|---|---|---|
| `js-store-entries-steps.json` | `did`, `start`, `trackers` (by name: `substrate`, `rkey`, `uri`, `collection`, `space`, `loaded`, `value`), `entries` (`uri`, `rkey`, `value`; a number entry at its day's own key), `tids`, `loadedConflicts` (the double stops a load finds). `sequences`: `steps` of `do`, the JS export called (`logNumber`, `applyPreset`, `clearDay`, `editDay`, `tapToggle`, `untapToggle`, `stepCounter`, `addListEntry`, `editListEntry`, `deleteListEntry`, `addRow`, `editRow`, `deleteRow`, `deleteTimeEntry`, `restoreEntry`, `setEntryVisibility`, the game writers, `cancelGameSession`) or `wait` (`ms`), with its arguments: `tracker` (a name; `passed` overrides keys of its value for that call), `value`, `delta`, `date`, `index`, `visibility`, `opts`, `fields` (the object argument), `round`, `preset`, `note`, `result`, `opponent`, `entry` (`{ rkey, value }` handed in; a step may spell one whole,
for `restoreEntry` to put back as it is) and `session` (a match's key); a JSON `null` is the JS's `null`, a key left out `undefined`. After each step: `answer` (left out for `undefined`), `rows` (`order`: the tracker's keys, null for no list; `set`: the rows the step made or changed), `ops` (those queued or replaced: `key`, `type`, `space`, a put's `record` or `"row"` for the value in `set`), `queued`, `toasts` (`message`, `kind`), `haptics`, and `conflicts` when the step changed them. | 02 §5.16, §5.25: `EntryWriterTests` (in `EntryWriterTests+JS.swift`) |
| `js-store-entries-milestones.json` | `cases`: `op` and its arguments, then `result`. trackerStore.js's private `stripLinkedDone` and `keepReachableLinks` (with its `canReference` and utils/spaceUri.js's `spaceOfUri`) and its `moveMilestone`, `moveMilestoneTo` and `reorderMilestones` (with utils/project.js's `stepsInOrder`, `currentTracker` finding nothing and `putProject` recording the steps it is handed), lifted out of the store's text as check-timeprojgame.mjs lifts the moves. `op` is `strip`, `reach` (`space`: null, `""`, a personal or a group space), `move` (`id`, `dir`), `moveTo` (`id`, `to`) or `reorder` (`ids`); `milestones` is the record's list, items that are no object (`null`, strings, numbers, lists) included. `result` is the steps answered or written, or `null` when a move wrote nothing, with `threw: true` where the JS threw (reading `id` of a `null`). The first 33 are 02 §5.8's and check-timeprojgame.mjs's lists and the awkward ones (shared ids, a `null` step, steps that are no object, ids that differ only in how an accent is typed, orders that are text, `true` or `null`); 220 are drawn. A larger run is read from `TRACKERKIT_STORE_ENTRIES_FIXTURES` when that folder holds one. | 02 §5.8: `MilestoneOpsTests` |

## The sharing layer's words and payloads (`js-sharing-*.json`)

Written by `ios/Tools/trackerkit-data/sharing.mjs` for the first part of
unit 2o (06 §5.17: `Util/Social/Share/ShareText.swift`, `ShareCompose.swift`
and `ShareTriggers.swift`). Each row is an input and what the web's own
`shareText.js`, `shareCompose.js` or `shareTriggers.js` made of it, and a
Swift suite runs every row. The inputs are check-sharing's and
check-social-models' cases, a list of awkward ones (a blank or non-string
name, whitespace JS trims and does not, two spellings only code units tell
apart, a cut inside a surrogate pair, every privacy gate: unlisted, a space
by its key and by its URI) and draws from a seeded generator, so the files
are stable. They change when one of those three modules does, or
`richtext.js`, `og.js`, `appLink.js`, `challenge.js#rankDescriptor`,
`format.js#pluralize` or `constants/app.js`. Nothing here reads the zone or
the locale. The exporter stops when one of the three modules exports a name
it does not read.

An argument the JS was not given is a key left out. A record is written
once under the file's `records` and named in a row as `{ "$ref": key }`, or
written in place; it always has an `rkey`, and a `uri` of `""` stands for
none. A string the JS cut inside a surrogate pair (a list note's 140 UTF-16
units, a card's 300) is written without the lone half, and the row says so
(`lone`; 06 §2.0.1). A payload row has `origin`, the page origin its links
were built on (`""` for none, as `AppLinks(origin: nil)`). A challenge
payload whose name or description is a list (truthy, printing as `""`) has
its links written without the empty `title=` or `subtitle=` og.js writes,
and the row says so (`emptyPairs`, with the JS's link as `jsLink`; 06
Build corrections, unit 2o fixer round 1). Each file's
`about` says what its rows hold. The suites read them through
`Util/Social/Share/JSSharingFixture.swift`, which reads a larger run of the
same exporter (`sharing.mjs#build`) from a scratch folder when
`TRACKERKIT_SHARING_FIXTURES` names one.

| File | What it holds | Read by |
|---|---|---|
| `js-sharing-text.json` | `shareText.js`: `APP_NAME`, `APP_TAGLINE`, the paths and `SUMMARY_ANSWER_MAX`; `logPostText`, `logCardEmbed` and `accountabilityPost` (06 §5.17's tables, then drawn names, kinds, events, figures, notes, share configs, handles, refs and targets); the legacy `challengeInviteText` and `challengeCardEmbed`; `referralInviteText`, `inviteCardEmbed`, `widgetPostText`, `widgetCardEmbed`; `recordSharePath`, `challengeSharePath`, `profileSharePath`, `inSpace` and `shareableTracker` over awkward URIs, sessions and trackers; `cleanMentions`; `challengeInvitePayload` (records, bare values, spaces, a name, a description or a unit that is a list), `reportSharePayload`, `widgetSharePayload`, `shareableAnswer`, `fitPostLines`, `checkinSummaryPayload` (check-sharing's summaries, then drawn ones) and `referralInvitePayload`. | `ShareTextTests` |
| `js-sharing-compose.json` | `shareCompose.js`: `bskyPostUrl` of each URI with each handle; `isComposable`, `namesSpace`, `postableMentions` (the indexes kept), `draftBudget`, `budgetWords`, `overWords`, `shortDid`, `mentionName`, `mentionWords`, `composeBlocker` (each payload and message, each state, then drawn), `blockerAnnouncement`, `offProfileName` (each tracker under six on-screen visibilities), `composerPrivacy`, `firstRunLine`, `notNowWords`, `autoShareWords`, `copiedWords` and `draftChanged`. | `ShareComposeTests` |
| `js-sharing-triggers.json` | `shareTriggers.js`: `TRIGGERS` and `STREAK_MILESTONES_NOTE`; `triggersFor` of each substrate (an unknown one among them) under each goal; `triggerFor` under each stored trigger, then drawn; `clampEvery` of numbers (NaN, the infinities, -0, fractions, past 2^53), strings, booleans, null and none; `shareUnitWords`; `everyText`. | `ShareTriggersTests` |

`js-sharing-log.json` and `js-sharing-log-de.json` are written by
`ios/Tools/trackerkit-data/sharing-log.mjs`, for the second part of unit 2o
(`Util/Social/Share/ShareLog.swift`): what `shareLog.js` answers. Unlike the
three above, these read the zone and the locale (a time tracker's today,
every goal window and streak, and `formatNum`), so they run in
Europe/London, the first in en_GB (check-sharing's locale) and the second
in de_DE. A `logShareFigure` row names its tracker as a key into the
file's `trackers`, as `{ "preview": uri }` (a tracker of
`preview-london-2026-10-18T2020.json`'s `dashboards` variant, the account
check-sharing reads) or as null, and its entries as a key into
`entrySets` (each entry only its value, `{ date, value }`),
`{ "preview": uri }` or nothing (`[]`); `now` is an instant. The rows are
the preview account's trackers at six moments (with no entries, and with
each of seven stored values), every reach aggregation in every window and
every streak cadence over six weeks of entries, drawn number, time and
other trackers, and number trackers whose unit is a list under each kind of
goal (the JS still writes the space before it). A number entry's value is never a string (04 §6 question 6).
They change when `shareLog.js` does, or `goals.js`, `metrics.js`,
`analytics.js`, `duration.js`, `format.js#formatNum`, `scale.js` or the
preview fixture.

| File | What it holds | Read by |
|---|---|---|
| `js-sharing-log.json` | `shareLog.js`, en_GB: `goalPeriodWords` of every scope and period, a rolling window's days of every kind a record can hold, and goals that are no object; `logShareFigure` as above. | `ShareLogTests` |
| `js-sharing-log-de.json` | `logShareFigure` again in de_DE, fewer rows (the preview account at two moments with three stored values, the listed reach and streak trackers at one moment, 30 drawn trackers), so the numbers are written in the locale handed in. | `ShareLogTests` |
