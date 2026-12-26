# iOS port spec 09: utils-workouts-routes (workouts, routes, GPX and FIT import)

Scope of this file, at web `ddecb23`, carried to web `2ac5180` on
2026-12-17 with what the TrackerKit build found (none of the seven files
changed; P9.1's account change, 01's date answers, K1.2's names), and to
`42a9fe7` (main at its merge into this branch, the same day): #175 changed
three of the seven, `routeParse.js` (its word tables read by own key, and
a new export, `isFileProblem`), `routeParse.worker.js` (it reads
`isFileProblem`) and `workoutImport.js` (`workoutProblemLine` by own key).
That is C-179's behaviour, so the web now gives the port's results for a
name every object inherits (`constructor`, `__proto__`, `toString`): see
facts 12 and 14, 1.2, 2.2.1, 2.2.3, 2.2.9, 2.4, 2.6.2, 5.2.8, 5.6.4 and
the merge log. #177 (P9.2, P9.3) touched none of them. Carried to
`7ad3c23` (main after #176, the same day): #176 changed none of the
seven, their benches, the `#route` lexicon, `RouteFigure.jsx`,
`ImportSheet.jsx`, the OG card's route, D-28 or the store's
`importWorkouts` and `routeWriteState`; `scripts/preview/fixture.mjs`
gained only 14's `library` variant. Carried to `d56a583` (main after
#179, 2026-12-18): #179 changed one of the seven, `routeParse.js`, whose
GPX tokenizer is a scanner (`gpxTokenizer`) finding the matches of the
expression kept in its comment, with a test-only export
(`gpxTokensForTest`) that `check-routes` reads in the first of its two
new groups (and lists among the split group's exports): see fact 8,
1.2, 2.2.2, 5.2.1 and the merge log. This spec follows the web
at `d56a583`.

- Routes and reading workout files (P8.6, D-28 decisions 2 to 4), each file
  read in full: `src/utils/route.js`, `src/utils/routeParse.js`,
  `src/services/routeFiles.js`, `src/services/routeParse.worker.js`
  (sections 1.1 to 1.4, 2.1 to 2.4, 3.2 to 3.5, 5.1 to 5.4).
- Workouts and the import's model (P8.5, P8.7, P8.6), each file read in
  full: `src/utils/workout.js`, `src/utils/workoutImport.js`,
  `src/hooks/useWorkoutImport.js` (sections 0.2, 1.5 to 1.7, 2.5 to 2.7,
  3.6 to 3.8, W1 to W5 in 4, 5.5 to 5.7; the second pass).
- Read for context, ported by other specs: `api/og.js` and `src/utils/og.js`
  (the OG card's route, 06 and 13), `src/screens/shared/RouteFigure.jsx`
  (12 §7.12), `src/screens/tracker/workout/ImportSheet.jsx` (12 §7.13), the
  store's `importWorkouts` and `routeWriteState` (02), `fieldPrivacy.js`'s
  route split (08), `scripts/preview/fixture.mjs` and
  `scripts/preview/fixtures/build.mjs` (the harness's sample files),
  `lexicons/to.atpota.tracker.entry.json` `#route`,
  `docs/design/decisions.md` D-28, `docs/OG.md` "The route",
  `docs/design/companion-app.md` (the planned HealthKit import keys by the
  same `importRkey`).
- Benches: `scripts/check-routes.mjs` (817 checks at `2ac5180`, 843 at
  `42a9fe7` and `7ad3c23` with #175's group "the word tables read their
  own keys only", 995 at `d56a583` with #179's two GPX tokenizer groups,
  its last two, section 5.2.1; the four before them are `workout.js`'s,
  section 5.5.9),
  `scripts/check-workouts.mjs` (672 checks, section 5.5; its presets and
  areas groups are 05's and 08's) and `scripts/check-workout-import.mjs`
  (168 checks in all at `2ac5180`, 172 at `42a9fe7` with #175's four
  `workoutProblemLine` rows: the `routeFiles.js` groups in 5.3, the
  `workoutImport.js` groups in 5.6, the overlay group 11's).

Target: `ios/Packages/TrackerKit`. **Everything in sections 1 to 3 belongs in
TrackerKit** and builds on Linux (Foundation only), except the import
sheet's view model (3.8's `WorkoutImportViewModel`, app target), which
holds the picked bytes and calls the store. The other Apple-only half is
reading a picked file's bytes under its security scope, which 23 §6.18
already specifies (`PickedFiles.read`, app target); TrackerKit takes those
bytes and returns previews (3.5).

This spec builds on `01-model.md` (`JSONValue`, `RouteValue`,
`RouteSettings`, `RouteVisibility`, `SportID`, `TID.from(micros:clockId:)`,
`ISOTime` with C-115's `string(ms:)`, `JSDate` with C-115's
`parseMs` and C-116's `Forms`, `jsNumber`,
`Array.stableSorted(by:)`), 00 §3.10's
`Util/Core/` helpers (`jsRound`, `jsNumberString`, `jsToFixed`,
`JSCalendar`; 06's `JSText.trim` and `JSText.isWhitespace`), `08`
(`fieldPrivacy.splitRow`, which routes a stored route into the entry or the
part), `02-store.md` (`importWorkouts`, `routeWriteState`,
`heldEntryRkeys`), 23 §6.18 (`PickedFiles`, `WorkoutFileTypes`) and 12
§7.12 to §7.13 (the drawing and the sheet). The second pass also builds
on 07 (`Units`: `formatPace`, `formatSpeed`, `paceUnit`, `toBase`,
`SportUnits`, `UnitsViewer`; 01's `UnitSystem` and `MeasureUnit`, which
07 extends; `Figures`:
`measuredFigureStored`, `FigureHolder`, `FigureOpts`), 04
(`DurationText`: `clockText`, `parseClock`; `JSFormat.formatNum`;
`Dates`: `hhmm`, `routeDayWords`), 05 (`TrackerPage.dayWords`;
`TrackerForm`: `routePublicWords`, `routesUnavailableNote`), 08
(`FieldPrivacy.routeVisibility`), 01 (`toStored`, `fromStored`,
`FormEntryMode`, `SpaceCopy`), 02 (`ImportWorkout`, `ImportResult`,
`RouteWriteState`, `TrackerStore.importWorkouts`), 00 §3.12's
`ToastCenter` and 13's `MinuteClock`. Other specs cite this one as "09
`route.storedRoute`", "09 `routeParse.summarise`", "09
`workout.rowFigure`" and so on.

Every expected value quoted in section 5 was produced by running the JS under
`TZ=Europe/London` with Node 22 (default locale `en-US`). Nothing in these
seven files reads the clock: `importTimes` reads the local zone (its `date`)
and takes `now` as a parameter, `importCandidates` takes `now`, and the
hook's `useMinute` is 13's `MinuteClock` on iOS.

---

## 0. The facts a builder must not get wrong

### 0.1 Routes and the readers (`route.js`, `routeParse.js`, `routeFiles.js`, the worker)

1. **A route is off until its owner turns routes on** (the dataset's
   `routes: { visibility }`, 01 `RouteSettings`; 09 `workout.routesOf`
   reads it). Then only an **import** writes one: the log sheet, a manual
   log and an edit never make a route (02 `importWorkouts`).
2. **`storedRoute` is the only producer** of a route a caller writes, and a
   route is `{ polyline, trimmed? }` and nothing else: Public `{ polyline,
   trimmed: 500 }`, A private space `{ polyline }` (whole), anything else
   none. `isRouteShape` refuses any other key, so times, elevation or heart
   rate can never ride along.
3. **The public trim** reads the points in time order (`inTimeOrder`),
   drops the bad fixes at either end (`despike`), cuts 505 m (500 plus a
   5 m margin) along the path from each end with GPS wander under 5 m
   filtered out, then keeps cutting until the line is 505 m as the crow
   flies from every point of the first and last 10 points and 30 seconds
   (`endMarks`, `clearOfEnds`), simplifies, encodes, and checks the
   **decoded** ends again. A track of about 1 km or less, or a loop
   that never goes 505 m from its start, keeps no public route. A loop that
   passes the door again mid-way still shows that pass (`route.js`'s
   header calls it an open question for the owner).
4. **The full track lives only in memory while a file is read.** Every
   point, its time, its heart rate and the file's and track's names stay
   inside the parse call; only previews come back (a workout's figures,
   its source id and rkey, why it can't be imported, its stored-shape
   route). Never the outbox, the snapshot, `UserDefaults`, a file, a URL, a
   post, a toast or a log line (00 §3.11: no point or name is ever logged).
   A GPX name can name a place: shown nowhere, written nowhere.
5. **The polyline** is Google's encoded polyline at precision 5 (1e-5
   degrees), latitude before longitude, at most 500 points and 7200
   characters, rounding with JS `Math.round` (00 `jsRound`: ties toward
   +infinity). A route read from a record may hold up to 600 points (the
   lexicon's sizing).
6. **The geometry is plain `Double` arithmetic in the JS order** (haversine
   on radius 6371008.8 m, `Foundation`'s `sin`, `cos`, `asin`, `sqrt`).
   Checked: the same algorithm in Swift 6.4.1 on Linux produced the same
   public, private and coarse polylines as node for all 45 tracks tried
   (section 5.1.12); path sums can differ in the last bit (V8's fdlibm and
   the platform's libm disagree for a few percent of `sin`, `cos` and
   `asin` inputs; near the antipode `haversine` can differ by about 0.2 m,
   9.5e-9 relative, as K2.1b's verify measured), so tests compare
   distances with a relative tolerance of 1e-12 on points that are not
   nearly antipodal, and polylines exactly; an exact distance vector that
   fails on Apple's libm (a third implementation, not checked on Linux)
   moves to the tolerance.
7. **An import's rkey** is `TID.from(micros: trunc(ms) * 1000, clockId:
   hash32(sourceId) & 0x3ff)` (01): the same workout from the same file
   always gets the same rkey on the web and on iOS, so a re-import from
   either upserts. `hash32` is FNV-1a over UTF-16 code units, not bytes.
   The instant is epoch milliseconds kept as a number end to end
   (C-181; 01's `JSDate.parseMs` and `ISOTime.string(ms:)`,
   C-115), never round-tripped through `Date`; `trunc(ms)` comes after
   refusing a negative or non-finite `ms` (so `-0.5` is nil, not `-0`).
8. **The GPX reader is a hand scanner, not an XML parser and not a
   regular expression engine** (on iOS no `XMLParser`,
   `NSRegularExpression` or Swift `Regex`: ICU's and Swift's `\w` and
   `\s` are Unicode, the JS `\w` is ASCII). The web's tokenizer is a
   scanner too (`gpxTokenizer`): it finds, left to right, the matches the
   expression in its comment finds run with its `g` flag (2.2.2 quotes
   it), and the port finds the same matches. Both read a file in linear
   time. The port reproduces the expression's quirks exactly (2.2.2): a
   stray `<` is text, a closing tag matches by local name, an attribute
   is found by a raw search, not parsed.
9. **The FIT decoder never traps.** Every read is bounds-checked; a short,
   cut or corrupt file is `damaged`, a file without `.FIT` at byte 8 is
   `unknown`. It reads both CRCs (a header CRC of 0 is skipped, a file CRC
   never is), definition and data messages, both byte orders, compressed
   timestamp headers, developer fields (skipped) and chained files. A
   float time outside JS's Date range is `damaged` too (the JS's
   `RangeError`, answered `damaged` by its worker).
10. **The Web Worker has no iOS counterpart beyond `@concurrent`.** The
    reading runs off the main actor in TrackerKit; there is no main-thread
    fallback, so no `MAIN_THREAD_MAX_BYTES` cap and no "too big" line
    (C-177). The words stay in `FileProblem` for parity and are never
    produced on iOS.
11. **A file's format goes by its bytes, then its name** (`.FIT` at byte 8;
    `<?xml` or `<gpx` after a BOM and white space; else the extension),
    never by its type (a `.fit` file arrives as `application/octet-stream`
    or with no type at all).
12. **Table lookups read own keys only** (C-179). The port returns nil
    for a name every object inherits (`sportFromFit("constructor")`), and
    so does the web since #175 (`hasOwnProperty.call`, merged on main at
    `42a9fe7`). At `2ac5180` the JS looked words up in plain objects, so
    `sportFromFit("constructor")` returned the `Object` function and a GPX
    `<type>constructor</type>` broke the worker's `postMessage` (section
    2.2.9).
13. **`route.js` is the one file everything else imports**: the store, 08,
    the OG card, the drawing and the import model take only its geometry
    and keys. The readers stay in their own files so nothing outside the
    import calls them (the web keeps them out of the first chunk; on iOS it
    is a dependency rule, section 3.1).
14. **Test fixtures are the harness's own sample files, byte for byte**
    (C-178), and every fixture double is decoded with `TrackerJSON.decode`
    (`TrackerJSON.decoder` reads the same values, some 15 times slower
    under `swift test` on `route-tracks.json`), never
    `JSONSerialization`: on Linux the latter misreads the last bit of
    about 43 % of 17-digit doubles (measured, section 5).

### 0.2 Workouts and the import (`workout.js`, `workoutImport.js`, `useWorkoutImport.js`)

1. **A workout is a form, not a kind** (D-28): a `to.atpota.tracker.dataset`
   with `entryMode: 'workout'` (01 `FormEntryMode`) and a `sport` (01
   `SportID`'s six, or another client's string, kept as stored). No new
   collection, no SQL, no consumer change. `entryMode` is fixed at create
   (05 `trackerForm.locksFor`; 02's `updateTracker` keeps the stored one);
   the sport is editable and never changes a stored figure.
2. **Its columns have fixed keys, types, units and scales**
   (`WORKOUT_FIELDS`): `distance` (number, dimension distance, `m`, 3),
   `moving` (duration, `s`, 0), `elevation` (number, dimension elevation,
   `m`, 3), `hr` and `hrMax` (`bpm`, 0), `cadence` (the sport's `spm` or
   `rpm`, 0; none for a swim), `calories` (`kcal`, 0). They are turned on
   and off, never renamed or retyped; a workout takes no columns of its own
   and no totals. A column another client added reads after the known ones
   (`orderedColumns`).
3. **`isWorkout` reads three shapes** (the JS `modeHolder`): a store
   record's `value`; a draft's `config` when it carries `entryMode`; else
   the object itself. A top-level `substrate` other than `dataset` is never
   a workout. Swift gives the three shapes one input type,
   `WorkoutSubject` (3.6, C-183), with a `TrackerRef` initializer.
4. **A sport the app doesn't know is not an error.** `sportOf` returns
   `WORKOUT_FALLBACK` ("workout", per km or mi, a pace) for it and for
   none; `storedSportOf` returns the string as stored, trimmed. `sportOf`
   matches the id exactly (`" run "` is the fallback) while `storedSportOf`
   and so `importSportLine` trim (`" ride "` is a ride there): port both as
   written.
5. **Moving time is the one duration typed and printed as a clock**, and
   only where `isMovingField` holds (a workout, key `moving`, type
   `duration`; a column with no type is a `number`, so not). It is stored
   in whole seconds; another client's column in minutes or hours reads
   through `movingUnitSeconds`. `parseMoving` takes at most `MAX_MOVING`
   (359999 s, 99:59:59).
6. **Record numbers in, the viewer's units out.** Everything computes on
   metres and seconds and prints through 07 (`Figures.measuredFigureStored`,
   `Units.formatPace`, `Units.formatSpeed`) in the viewer's system: 07's
   `UnitsViewer` is passed as a value (C-156), where the JS reads a
   registry. A swim's and a row's distance read in m or yd through 07's
   `Units.sportDistanceUnits`, which must equal `SPORTS[*].distanceDisplay`
   (bench "units.js’s sport table is workout.js’s").
7. **The routes setting has two readings.** `routesOf` is the stored one (a
   settings screen shows it); 08 `fieldPrivacy.routeVisibility` is the
   effective one (nil in a space), which every privacy decision and the
   import read. `cleanRoutes` only deletes, never adds.
8. **`importFields` is the one place an imported figure becomes a stored
   one**: only the columns the tracker has on, each still in the workout's
   own type and unit (else left out), at the column's scale; a cadence goes
   only into a column of the summary's own unit (a ride's rpm never into a
   run's spm). 20's Health import goes through it too, so a Health workout
   and a file of the same run store the same integers (C-185).
9. **The import is previews, then candidates, then rows, then the store.**
   The reader (3.5) returns `WorkoutPreview`s; `importCandidates` lists
   them (figures, notes, what starts ticked); `importRows` turns the
   ticked ones into 02's `ImportWorkout`s; 02 `importWorkouts` writes them
   (the 48 h backfill, held rows, the outbox: 02's, not this spec's).
   Nothing between them holds a point.
10. **"Already here" is a hint** read from what this device holds (02's
    `heldEntryRkeys`, this tracker's rows, the snapshot included), never
    proof that a workout is new (architecture rule 9); a re-import upserts
    its rkey anyway. A row is the same workout by its rkey, by
    `sameWorkout` (a row with a start), or by the same local day and
    `sameDistance` (a row logged by hand). The match is public in Swift
    (`WorkoutImport.rowIsWorkout`) because 20's Health import uses it
    (C-185, settling C-215).
11. **A row's route is the tracker's routes now**: public only when the
    preview's route says 500 m were cut (`isPublicRoute`), private the
    polyline alone, none when routes are off, the tracker is in a space, or
    the part can't be written (the reader is then asked for no route at
    all: the hook's `routes` is nil when `routeWriteState` is
    `unavailable`). When the setting changes under an open sheet, the files
    held are read again.
12. **The full track never reaches these files.** A candidate and a row
    hold figures, two times, an rkey and a stored-shape route. The view
    model holds the picked bytes only while the sheet is open, in memory
    (never on disk, the snapshot, `UserDefaults`, the outbox, a URL, a
    toast or a log line), and drops them when it closes (C-186),
    an account change included (P9.1: 11's `closeAllOverlays()`, 2.7).
13. **`now` is a parameter**, a `Date` (the JS throws a `TypeError` on a string, `d.getFullYear is not a function`: 2.6.4):
    `importCandidates` reads it for the day words, the sheet's minute clock
    supplies it, and the commit hands 02 the exact time.
14. **Own keys only** (C-179) for the import's problem words: Swift's
    typed `ImportProblem?` can't name a code like `'constructor'`, and nil
    reads as `no-figures` (5.6.4). The web matches since #175:
    `workoutProblemLine(name, 'constructor')` prints "…: it has no
    distance or time." At `2ac5180` it printed `…: undefined.`

---

## 1. Inventory

Callers are the importers at `HEAD` (`git grep`), with the spec that ports
each.

### 1.1 `src/utils/route.js` (705 lines; imports only `./tid.js#tidFrom`)

| Export | Kind | What | Callers (spec) |
|---|---|---|---|
| `ROUTE_TRIM_METRES` | const `500` | metres cut along the path from each end of a public route; the copy's "500 m" | `trackerForm.js` (05 `routePublicWords`), here |
| `ROUTE_TRIM_MARGIN` | const `5` | cut this much further so rounding never brings an end inside | here |
| `ROUTE_JITTER_METRES` | const `5` | a point counts along the path once this far from the last counted | here |
| `ROUTE_SPIKE_SPEED` | const `30` | m/s; a faster hop between timed points is a bad fix | here |
| `ROUTE_SPIKE_METRES`, `ROUTE_SPIKE_FACTOR` | consts `200`, `20` | a hop longer than both (metres, times the median hop) is a bad fix | here |
| `ROUTE_SPIKE_GAP` | const `300` | seconds; a longer gap cuts a track in two | here |
| `ROUTE_END_POINTS`, `ROUTE_END_SECONDS` | consts `10`, `30` | the points that stand for the door at each end | here |
| `ROUTE_SPIKE_SHARE` | const `0.1` | an end piece cut off by a bad hop is dropped when it holds at most this share (or 10 points) | here |
| `ROUTE_MAX_POINTS` | const `500` | most points a stored route keeps | here |
| `ROUTE_MAX_CHARS` | const `7200` | the lexicon's `#route.polyline` maxLength | here, the lexicon (01) |
| `ROUTE_LEXICON_POINTS` | const `600` | most points a route read from a record may decode to | here |
| `ROUTE_PRECISION` | const `5` | the stored polyline's precision | here |
| `OG_ROUTE_MAX_CHARS`, `OG_ROUTE_EXTRA_TRIM` | consts `600`, `25` | the OG card's coarse route | here |
| `IMPORT_BACKFILL_MS` | const `172800000` (48 h) | an import that started longer before is a backfill | here |
| `IMPORT_ACCEPT` | const `'.gpx,.fit,application/gpx+xml,application/vnd.ant.fit'` | the file input's accept list | `ImportSheet.jsx` (12, 23 `WorkoutFileTypes`) |
| `SAME_WORKOUT_SECONDS`, `SAME_WORKOUT_RATIO` | consts `60`, `0.02` | one workout from two sources | here |
| `positions(points)` | fn | the points with a position, objects kept, `[lat, lon]` pairs as objects | `routeParse.js` |
| `inTimeOrder(points)` | fn | a stable sort by `t` when every point has one | `routeParse.js` |
| `haversine(a, b)` | fn | great-circle metres | `routeParse.js` |
| `pathDistance(points)` | fn | a path's length | `fixture.mjs` (harness) |
| `simplify(points, { maxPoints, tolerance })` | fn | Douglas-Peucker on local metres, to at most `maxPoints` | here |
| `trimEnds(points, metres, { jitter })` | fn | the along-path cut | here |
| `encodePolyline(points, precision)` | fn | Google's algorithm | here; the UI gallery's 20-Data and 23-Social (dev only) |
| `decodePolyline(str, precision)` | fn | its points, `[]` when malformed | `RouteFigure.jsx` (12), `api/og.js`; the UI gallery's 20-Data and 23-Social (dev only) |
| `isRouteShape(route)` | fn | the lexicon's `#route` and nothing else | `fieldPrivacy.js` (08), `trackerStore.js` (02), `workoutImport.js` |
| `isPublicRoute(route)` | fn | a route that says 500 m or more were cut | `fieldPrivacy.js` (08), `workoutImport.js` |
| `despike(points)` | fn | the bad fixes at either end dropped | here |
| `clearOfEnds(points, ends, metres)` | fn | cut until clear of the ends as the crow flies | here |
| `storedRoute(points, visibility)` | fn | THE route a workout writes | `routeParse.js`, `fixture.mjs`; 20 (HealthKit) |
| `coarseRoute(polyline, opts)` | fn | the OG card's line | `utils/og.js` (06 `ogRouteParam`) |
| `routeBounds(points, { precision })` | fn | `{ minLat, maxLat, minLon, maxLon }` | here |
| `projectRoute(points, opts)` | fn | an SVG path in a box | `RouteFigure.jsx` (12), `api/og.js`; the UI gallery's 20-Data and 23-Social (dev only) |
| `hash32(str)` | fn | FNV-1a, 32 bits | `routeParse.js` |
| `importRkey(sourceId, startedAt)` | fn | an import's deterministic TID | `routeParse.js`, `fixture.mjs`; 20 |
| `sameDistance(da, db, ratio)` | fn | within 2 % of the larger | `workoutImport.js` |
| `sameWorkout(a, b, opts)` | fn | starts within 60 s and distances within 2 % | `workoutImport.js` |
| `importTimes(summary, { now })` | fn | `{ date, startedAt, endedAt, createdAt, backfill }` | `trackerStore.js` (02), `workoutImport.js`, `fixture.mjs`; 20 |

Module-private: `isObj`, `isNum` (a finite number), `validPos` (finite,
`|lat| <= 90`, `|lon| <= 180`), `realPos` (valid and not exactly 0, 0),
`toPos`, `alongFiltered`, `localXY`, `segDist2`, `douglasPeucker`,
`encodeSigned`, `decodeStrict` (null when malformed), `hasLength`,
`fitPolyline`, `endMarks`, `asPoints`, `roundTo`, `two`, `EARTH_RADIUS`
(6371008.8), `RAD` (`Math.PI / 180`).

### 1.2 `src/utils/routeParse.js` (875 lines at `2ac5180`, 882 at `42a9fe7` and `7ad3c23`, 1035 at `d56a583`; imports only `./route.js`)

| Export | Kind | What | Callers |
|---|---|---|---|
| `FILE_PROBLEMS` | frozen object | a file problem's words (2.2.1) | `routeFiles.js`, the worker, `workoutImport.js` (through `fileProblemLine`) |
| `fileProblemLine(name, code)` | fn | `Couldn’t read {name}: {why}.` | `workoutImport.js` (12 §7.13) |
| `isFileProblem(code)` | fn (#175, `42a9fe7`) | `code` is a string and one of `FILE_PROBLEMS`' own keys | `fileError`, `fileProblemLine`, the worker (2.4) |
| `parseGpx(text)` | fn | a GPX file's workouts | `parseWorkoutFile`, `fixture.mjs` |
| `FIT_EPOCH` | const `631065600` | Unix seconds at the FIT epoch (1989-12-31T00:00:00Z) | the bench |
| `parseFit(input)` | fn | a FIT file's workouts | `parseWorkoutFile` |
| `parseWorkoutFile(input)` | fn | either, by the bytes; `empty` when none | the worker |
| `sportFromFit(code)` | fn | a FIT code, profile word or GPX type → the app's sport | `parseGpx`, `fitWorkouts` |
| `summarise(track, { sport })` | fn | a workout's figures in base units | `previewWorkouts`, `fixture.mjs` |
| `importProblem(summary)` | fn | `'no-start'`, `'no-figures'` or null | `previewWorkouts` |
| `sourceIdOf(parsed, workout)` | fn | `fit:…` or `gpx:…` (8 hex digits) | `previewWorkouts`, `fixture.mjs` |
| `previewWorkouts(parsed, { sport, routes })` | fn | `[{ index, summary, sourceId, rkey, problem, route }]` | the worker |
| `encodeFitForTest(spec, opts)` | fn, TEST ONLY | a small FIT file's bytes | the bench, `fixtures/build.mjs` |
| `gpxTokensForTest(text)` | fn, TEST ONLY (#179, `d56a583`) | every match `parseGpx`'s tokenizer finds in `text`, in order, each `[index, end, group 1 … group 5]` (UTF-16 offsets; `undefined` for a group that took no part) | `check-routes` only (2.2.2, 5.2.1) |

Module-private: `isObj`, `isNum`, `validPos`, `realPos`, `hasOwn`
(`Object.prototype.hasOwnProperty.call`), `fileError` (an
`Error` with `code`), `iso` (`new Date(ms).toISOString()`, null for a
non-number), `timeSpan`, `ENTITIES`, `decodeEntities`, `ATTR_RES` and
`attrOf`, `numOf`, `timeOf`, `emptyPoint`, the tokenizer's char codes
`C_BANG`, `C_DQ`, `C_SQ`, `C_SLASH`, `C_GT` and `C_QUESTION`,
`isNameStart` (`[A-Za-z_]`) and `isNameChar` (`[\w.:-]`), `gpxMatch` (a
match shaped as `RegExp#exec`'s, with its `end`), `gpxTokenizer` (2.2.2),
`SEMI` (`180 / 2 ** 31`), `BASE`,
`CRC_TABLE`, `fitCrc`, `toBytes`, `readField`, `FIT_MIN_DATE`
(`0x10000000`), `fitTime`, `scaled`, `readFitMessages`, `fitMessage`,
`fitWorkouts`, `SPORT_CODES`, `SPORT_NAMES`, `cadenceFor`, `mean`,
`elevationGain`, `segmentDistance`, `movingFromPoints`, `sportNamedBy`,
`hex8`.

### 1.3 `src/services/routeFiles.js` (imports `routeParse.js#FILE_PROBLEMS` and the worker's `previewFile`)

| Export | Kind | What | Callers |
|---|---|---|---|
| `sniffFormat(head, name)` | fn | `'fit'`, `'gpx'` or null from the first bytes, then the extension | here, the bench |
| `MAIN_THREAD_MAX_BYTES` | frozen `{ gpx: 6291456, fit: 1048576 }` | the biggest file parsed on the page where there is no worker | here, the bench |
| `readWorkoutFiles(files, { sport, routes, onFile })` | async fn | `[{ name, workouts } \| { name, problem }]` in the order given | `useWorkoutImport.js` (09 second pass, 12) |

Module-private: `FIT_MAGIC`, `yieldToPage`, `MB`, `TOO_BIG`, `tooBigHere`,
`sniffFile` (a 64-byte head), `readBody`, `parseHere`, `READY_MS` (5000),
`makeWorker`, `workerParser` (ping, pong, transfer, fail, close).

### 1.4 `src/services/routeParse.worker.js` (imports `routeParse.js`)

| Export | Kind | What | Callers |
|---|---|---|---|
| `previewFile(input, { sport, routes })` | fn | `{ workouts: [preview] }` or `{ problem: code }`; never throws | the worker's `onmessage`, `routeFiles.js#parseHere` |

Module-private: `SUMMARY_KEYS` (`sport, sportNamed, startedAt, endedAt,
distance, moving, elevation, hr, hrMax, cadence, cadenceUnit, calories,
points`, in that order), `pickSummary`, `pickRoute`, `inWorker` and the
message protocol (`{ ping }` → `{ pong }`; `{ id, input, sport, routes }` →
`{ id, workouts }` or `{ id, problem }`).

### 1.5 `src/utils/workout.js` (790 lines; imports only `scale.js`, `format.js#formatNum`, `duration.js`, `figures.js#measuredFigureStored`, `units.js`)

It must not import `trackerMetrics.js`, `dataset.js`, `trackerDraft.js`,
`trackerForm.js`, `constants/onboardingPresets.js` or `areas.js`, which
build on it, and `units.js` must not import it (bench "pure"). Callers
below are by named import at `HEAD` (a scan of every `import { … } from
'…/workout.js'`, multi-line ones included); the benches and the harness
are left out.

| Export | Kind | What | Callers (spec) |
|---|---|---|---|
| `ENTRY_MODES` | frozen `['generic', 'workout']` | a form's entry modes | here (the lexicon's knownValues, 01 `FormEntryMode`) |
| `WORKOUT_KEYS` | frozen, 7 keys | `distance, moving, elevation, hr, hrMax, cadence, calories`: every screen's column order | `trackerForm.js` (05) |
| `SPORTS` | frozen, 6 entries | the sports in picker order, each with 14 keys (2.5.1) | `create/Steps.jsx`, `settings/DetailsFields.jsx` (12), `trackerForm.js` (05) |
| `SPORT_IDS` | frozen | `run, ride, swim, walk, hike, row` | `onboardingPresets.js` (05), `trackerStore.js` (02) |
| `WORKOUT_FALLBACK` | frozen | the words for a sport the app doesn't know, or none; `known: false` | `goalForm.js` (04), `workoutImport.js` |
| `isSport(id)` | fn | a known sport id, exactly | `trackerForm.js` (05), `trackerGlyph.js` (05) |
| `getSport(id)` | fn | its `SPORTS` entry, or null | `onboardingPresets.js`, `trackerForm.js` (05), `settings/DetailsFields.jsx` (12), `workoutImport.js` |
| `isWorkout(t)` | fn | a form with `entryMode: 'workout'` | 26 importers: `trackerStore.js` (02); `checkinFlow.js`, `goalForm.js` (04); `agentInstructions.js`, `boardTiles.js`, `homeModel.js`, `kept.js`, `trackerForm.js`, `trackerPage.js` (05); `challenge.js`, `feedItem.js`, `friendsFeed.js`, `friendsProfile.js`, `groups.js`, `shareText.js` (06); `trackerMetrics.js` (07); `useCheckinFlow.js`, `checkin/CheckinDone.jsx` (11); `tracker/History`, `RemoteTracker`, `Tracker`, `TrackerBody`, `settings/GoalFields`, `workout/ImportSheet` (12); `groups/NewChallenge.jsx` (13); `workoutImport.js` |
| `sportOf(t)` | fn | its `SPORTS` entry, `WORKOUT_FALLBACK`, or null when not a workout | 25 importers: `checkinFlow.js`, `goalForm.js` (04); `boardTiles.js`, `kept.js`, `trackerPage.js`, `trackerPageLog.js` (05); `challengeEdit.js`, `feedItem.js`, `friendsProfile.js`, `groups.js`, `shareText.js` (06); `trackerMetrics.js` (07); `checkin/CardInput`, `checkin/WorkoutForm` (11); `log/LogBodies`, `log/LogSheet`, `tracker/History`, `RemoteTracker`, `Tracker`, `TrackerFoot`, `settings/GoalFields`, `settings/WorkoutEditor` (12); `groups/NewChallenge` (13); `useWorkoutImport.js`, `workoutImport.js` |
| `storedSportOf(t)` | fn | the sport string as stored, trimmed, or null | `goalForm.js` (04), `agentInstructions.js`, `trackerForm.js` (05), `challenge.js`, `groups.js` (06) |
| `countWords(n, sport)` | fn | "3 runs", "1 ride" | `checkinFlow.js` (04); `boardTiles.js`, `kept.js`, `trackerForm.js`, `trackerPage.js` (05); `groups.js`, `shareText.js` (06); `checkin/WorkoutForm` (11); `tracker/History` (12); `workoutImport.js` |
| `WORKOUT_FIELDS` | frozen, 7 `#field`s | the columns in record shape (cadence's unit null) | `trackerForm.js` (05) |
| `isWorkoutKey(key)` | fn | one of the 7 keys | `trackerForm.js` (05) |
| `columnsOffered(sport)` | fn | the keys a sport offers (a swim: no cadence) | `trackerForm.js` (05) |
| `workoutField(key, sport)` | fn | one column in record shape, fresh, or null | `trackerForm.js` (05), `settings/WorkoutEditor` (12) |
| `workoutColumns(sport, keys)` | fn | a sport's columns in record shape | `onboardingPresets.js` (05) |
| `orderedColumns(t)` | fn | the known columns first, then any other | `trackerStore.js` (02), `trackerForm.js` (05), `checkin/WorkoutForm` (11), `log/LogBodies` (12) |
| `isMovingField(t, field)` | fn | a workout's moving time column | `dataset.js` (04), `dashboard.js`, `exportData.js`, `trackerForm.js` (05), `challengeEdit.js`, `groups.js` (06), `trackerMetrics.js` (07), `checkin/WorkoutForm` (11), `log/LogBodies`, `settings/GoalFields` (12) |
| `MAX_MOVING` | const `359999` | 99:59:59 | here |
| `timeUnitSeconds(word)` | fn | seconds in a unit word, or null | `trackerMetrics.js` (07) |
| `movingUnitSeconds(col)` | fn | seconds per stored unit of a moving column | `dataset.js` (04), `dashboard.js` (05), `trackerMetrics.js` (07) |
| `parseMoving(text)` | fn | a typed moving time → whole seconds, or null | `dataset.js` (04) |
| `movingText(seconds)` | fn | "52:10", "1:02:05" | `dataset.js` (04) |
| `paceDistanceFor(t, system)` | fn | `{ unit, count }` a pace is per | `trackerMetrics.js` (07) |
| `paceUnitText(t, system)` | fn | "/km", "/100 m" | here (the bench) |
| `paceOf(s, m, opts)`, `speedOf(s, m, opts)` | fns | "5:07 /km", "24.3 km/h" | here (`rowReading`) |
| `rowReading(t, row, opts)` | fn | a row's figures and texts | `boardTiles.js`, `trackerPage.js` (05), `friendsFeed.js`, `shareText.js` (06), `workoutImport.js` |
| `rowFigure(t, row, opts)` | fn | its one line, or null for a non-workout | `checkinFlow.js` (04), `boardTiles.js`, `trackerPage.js` (05), `feedItem.js`, `friendsFeed.js` (06), `workoutImport.js` |
| `workoutBests(t, entries, opts)` | fn | `{ longest, fastest }` | `trackerPage.js` (05) |
| `defaultMetrics(sport)` | fn | 4 `#metric`s | `trackerStore.js` (02), `onboardingPresets.js`, `trackerForm.js` (05) |
| `metricsForSport(metrics, from, to)` | fn | the defaults re-worded for a new sport | `trackerForm.js` (05) |
| `weeklyDistanceGoal(sport, system)` | fn | a `#goal` reach on this week's distance | `trackerForm.js` (05) |
| `ROUTE_VISIBILITIES` | frozen `['public', 'private']` | `#routeSettings` knownValues | `trackerDraft.js`, `trackerForm.js` (05) |
| `routesOf(t)` | fn | the stored routes setting | `fieldPrivacy.js` (08), `boardTiles.js`, `trackerForm.js`, `trackerPage.js` (05), `useTrackerSettings.js` (12) |
| `cleanRoutes(substrate, record, { inSpace })` | fn | the write's backstop, delete only | `trackerStore.js` (02) |
| `importSportLine(t, summary)` | fn | "This is a ride." | `workoutImport.js` |
| `routeLabel(t, { day, distance })` | fn | "Route of the run on Saturday, 10.2 km" | `boardTiles.js`, `trackerPage.js` (05), `friendsFeed.js` (06), `checkin/CheckinDone` (11), `workoutImport.js` |
| `importFields(t, summary)` | fn | an import's `#fieldValue[]` | `workoutImport.js`; 20 (HealthKit) |

Module-private: `freezeDeep`, `KM_MI`, `BY_ID` (a `Map`), `sportEntry`,
`isObj`, `modeHolder`, `FIELD_BY_KEY` (a `Map`), `SECONDS_PER_WORD` (a
`Map`), `systemOf`, `round2`, `fieldsOfRow`, `holderOf`, `columnIn`,
`storedOf`, `secondsOf`, `plainText`, `capFirst`, `SHAPE`, `sameShape`,
`realOf`, `importValue`. Every lookup table here is a `Map`, so
`isSport('constructor')` is false (no prototype quirk).

### 1.6 `src/utils/workoutImport.js` (329 lines; imports `dates.js`, `route.js`, `routeParse.js#fileProblemLine`, `workout.js`, `fieldPrivacy.js#routeVisibility`, `trackerForm.js`, `constants/spaces.js#SPACE_COPY`, `trackerPage.js#dayWords`)

| Export | Kind | What | Callers |
|---|---|---|---|
| `importTitle(t)` | fn | "Import runs" | `ImportSheet.jsx` (12) |
| `foundWords(found, t)` | fn | "2 runs found", "3 workouts found" | `ImportSheet.jsx` (12) |
| `commitWords(k, t)` | fn | "Import 2 runs", "Import runs" | `ImportSheet.jsx` (12) |
| `readingWords(n)` | fn | "Reading 1 file", "Reading 3 files" | `ImportSheet.jsx` (12) |
| `importedWords(k, t)` | fn | "Imported 2 runs" (the toast) | `useWorkoutImport.js` |
| `chooseWords(hasFiles)` | fn | "Choose files", "Choose more files" | `ImportSheet.jsx` (12) |
| `IMPORT_DESCRIPTION` | const | `'GPX or FIT files, several at once.'` | `ImportSheet.jsx` (12) |
| `IMPORT_WAITING_WORDS` | const | `'Waiting for your private space.'` | here (`importPrivacyNote`) |
| `IMPORT_NOTHING_WORDS` | const | `'Nothing was imported. Try again.'` | `useWorkoutImport.js` |
| `workoutProblemLine(name, code, n)` | fn | "Couldn’t import 2 workouts in rides.fit: they have no distance or time." | here (`importCandidates`) |
| `importPrivacyNote(writeState)` | fn | `{ kind, text, notEncrypted? }` or null | `ImportSheet.jsx` (12) |
| `importPrivacyLine(writeState)` | fn | the note as one string | the bench only |
| `importCandidates(t, files, { held, rows, trackersByUri, now })` | fn | `{ found, problems }` | `useWorkoutImport.js` |
| `importRows(t, picked)` | fn | 02's `importWorkouts` input | `useWorkoutImport.js`; 20 (the row shape) |

Module-private: `isObj`, `sportWords` (`sportOf(t) || WORKOUT_FALLBACK`),
`WORKOUT_PROBLEMS` (read by own key since #175: C-179), `rowShape`,
`rowIsWorkout` (public in Swift, C-185), `holderOf` (a `Map` or an
object), `nameOf`.

### 1.7 `src/hooks/useWorkoutImport.js` (175 lines; imports `app/overlays.js`, `state/trackerStore.js`, `state/toastStore.js`, `services/routeFiles.js`, `fieldPrivacy.js`, `workout.js#sportOf`, `workoutImport.js`, `useMinute.js`)

| Export | Kind | What | Callers |
|---|---|---|---|
| `useWorkoutImport(trackerUri, { open, onClose })` (also default) | hook | the import sheet's state: `{ tracker, sport, writeState, routesShown, found, problems, isChecked, checkedCount, toggle, choose, reading, readingCount, hasFiles, importing, commit, error }` | `screens/tracker/workout/ImportSheet.jsx` (12 §7.13) |

Module-private: `claimed` (a module `Set` of overlay ids) and
`useImportBusy` (claims the sheet's own `import` overlay through 11's
`findOverlay` and sets it busy through `setOverlayBusy`). iOS ports
neither (2.7).

---

## 2. Semantics and gotchas the port must preserve

### 2.1 `route.js`

#### 2.1.1 Points

- A **point** is anything with numeric `lat` and `lon` (an optional `t` in
  epoch ms is read by the trim and the time order; nothing else is read).
  `positions` keeps those whose position is valid (finite, `|lat| <= 90`,
  `|lon| <= 180`), in order, and turns a `[lat, lon]` pair into `{ lat, lon
  }`; a non-array input is `[]`. `0, 0` is a valid position here; only
  `storedRoute` and the readers drop it (`realPos`).
- `inTimeOrder(points)`: when **every** point has a finite numeric `t`, a
  stable sort by `t` (`a.t - b.t`), else the list as it is. One point
  without a time, a `NaN` or a string `t` leaves the whole list unsorted.
  Already in order: the same list.

#### 2.1.2 Distance

- `haversine(a, b) = 2 R asin(min(1, sqrt(s)))`, `s = sin(dLat/2)^2 +
  cos(a.lat·RAD) cos(b.lat·RAD) sin(dLon/2)^2`, `R = 6371008.8`, `RAD =
  π/180`, `dLat = (b.lat - a.lat)·RAD`. The JS squares with `** 2`, which
  V8 computes exactly as `x * x`; Swift writes `x * x`.
- `pathDistance(points)`: the sum of `haversine` between consecutive
  positions (`positions` first), 0 for fewer than two.
- `alongFiltered(pts, jitter)` (private): `out[0] = 0`; walking `i` from 1,
  `d = haversine(pts[anchor], pts[i])`; when `d >= jitter`, `total += d`
  and `anchor = i`; `out[i] = total`. With `jitter` 0 every hop counts.

#### 2.1.3 `simplify(points, { maxPoints = 500, tolerance = 1 })`

- `pts = positions(points)`;
  `max = Math.max(2, Math.floor(Number(maxPoints) || 500))`: 0 and `NaN` mean 500, a negative means 2, 2.7 means 2.
  `tol = tolerance > 0 ? tolerance : 1`.
- `out = douglasPeucker(pts, tol)`; while `out.length > max`: `tol *= 1.5`
  and `out = douglasPeucker(out, tol)` (on the previous output, not the
  input).
- `douglasPeucker(pts, tol)`: fewer than 3 points → a copy. Local metres
  about the middle latitude: `k = cos(((lo + hi) / 2)·RAD)` from the lowest
  and highest latitude, `x = lon·RAD·R·k`, `y = lat·RAD·R`. Keep the first
  and last; a stack `[0, n-1]`, popped as `b` then `a`; the farthest point
  strictly inside (`segDist2`, the squared distance to the segment, with
  `t` clamped to 0...1, `t = 0` for a zero-length segment) is found by
  strict `>` from `max = -1`, so the first of equal distances wins; when
  `at > 0 && max > tol²` keep it and push `a, at, at, b`. Output in input
  order.

#### 2.1.4 `trimEnds(points, metres = 500, { jitter = 0 })`

- `pts = positions(points)`; fewer than 2 → `[]`. `cut = Math.max(0,
  Number(metres) || 0)`; `cut == 0` → a copy of `pts` (so `NaN`, a
  non-numeric string and a negative all mean no cut; `"500"` cuts 500).
  `j = Math.max(0, Number(jitter) || 0)`.
- `fwd = alongFiltered(pts, j)`, `bwd = alongFiltered(reversed pts, j)`;
  keep `pts[i]` when `fwd[i] >= cut && bwd[n-1-i] >= cut`. Fewer than 2
  kept → `[]`. The first and last points always go (their own distance is
  0), so a 3-point line keeps at most its middle point, which is `[]`.

#### 2.1.5 The polyline

- `encodeSigned(v)`: `z = v < 0 ? -2v - 1 : 2v`; while `z >= 32` emit
  `chr((z % 32) + 32 + 63)` and `z = floor(z / 32)`; emit `chr(z + 63)`.
- `encodePolyline(points, precision = 5)`: `f = 10 ** precision`; for each
  of `positions(points)`, `lat = Math.round(p.lat·f)`, `lon =
  Math.round(p.lon·f)` (00 `jsRound`), emit `encodeSigned(lat - pLat) +
  encodeSigned(lon - pLon)`. `''` for no points.
- `decodeStrict(str, precision = 5)` (private) is null when: not a string;
  a UTF-16 code unit outside 63...126; a value's multiplier passing 2^35;
  a value cut short; an odd count of values; or a decoded position not
  valid. Each value: `acc += (c % 32)·mul`, continuing while `c >= 32`;
  then `acc` odd → `-(acc + 1) / 2`, else `acc / 2`. Positions are the
  running sums divided by `f`. `''` decodes to `[]` (not null).
- `decodePolyline(str, precision)` = `decodeStrict(...) || []`. So `?`,
  `_`, a truncated string, `' abc'`, a non-ASCII character, `42` and null
  all read as `[]`; `??` is one point at 0, 0.
- `hasLength(polyline)` (private): `pathDistance(decoded) > 0`, so a line
  whose points all round to one place is not a route.
- `fitPolyline(pts)` (private): for `max` from 500, `s =
  encodePolyline(simplify(pts, { maxPoints: max }))`; return `s` when
  `s.length <= 7200` (UTF-16 length, all ASCII), else `max =
  Math.floor(max·0.8)` while `max >= 2`; null after.

#### 2.1.6 `isRouteShape` and `isPublicRoute`

`isRouteShape(route)`: a plain object (not an array, not null) whose own
keys are only `polyline` and `trimmed`; `trimmed`, when present (any
value but `undefined`, so `null` fails), `Number.isInteger` and `>= 0`
(`-0` passes); `polyline` a string of 2 to 7200 code units that decodes
strictly to 2 to 600 points. `isPublicRoute(route)`: `isRouteShape(route)
&& route.trimmed >= 500`. In Swift the check reads `RouteValue.raw` (01),
so an unknown key fails it.

#### 2.1.7 `despike`, `endMarks`, `clearOfEnds`

- `despike(points)`: `pts = positions(points)`; fewer than 3 → `pts`.
  `hops[i] = haversine(pts[i], pts[i+1])`; `median` = the hops sorted
  numerically, element `(n - 1) >> 1` (with `n - 1` hops: the upper of the
  two middle ones when their count is even); `far = max(200, 20·median)`.
  `jump(i)`: `hops[i] > far`, or both points timed and `dt = (t1 - t0) /
  1000` with `dt > 300` or (`dt > 0` and `hops[i] / dt > 30`). `limit =
  max(10, floor(n·0.1))`. `from = 0`; for `i` in `0 ..< min(limit, n -
  1)`, a jump sets `from = i + 1` (the last one wins). `to = n - 1`; for
  `i` from `n - 2` down to `max(0, n - 1 - limit)`, a jump sets `to = i`
  (the lowest wins). Returns `pts[from...to]` when `to - from >= 1`, else
  `[]`. It only ever drops points from the ends.
- `endMarks(full, core)` (private): the first and last
  `min(10, count)` points of `full` and of `core`, plus every timed point
  `p` of `core` with `p.t - t0 <= 30000 || t1 - p.t <= 30000`, where `t0`
  and `t1` are the times of the first and the last timed point of `core`
  in list order. The test is signed, not a distance in time: when `core`
  is not in time order (a point without a time leaves the list unsorted,
  `inTimeOrder`), a point timed before `t0` or after `t1` is marked
  however far, which can cut the public line further (5.1.7); when every
  point is timed, `t0` and `t1` are the earliest and latest and it reads
  as "within 30 s of either end". Port it signed. The JS keeps the marks
  in a `Set` by identity; only `some(…)` reads them, so order and
  duplicates don't matter and Swift may use an array.
- `clearOfEnds(points, ends, metres = 500)`: `near(p)` = some end within
  `< metres`; advance `i` from the start while near, then `j` from the end
  while near and `j >= i`; `pts[i...j]` when `j - i >= 1`, else `[]`. A
  pass near an end mid-way is kept.

#### 2.1.8 `storedRoute(points, visibility)`

```
visibility not exactly 'public' or 'private' → null   ('Public', true, 'unlisted', null: null)
full = inTimeOrder(positions(points).filter(realPos))  // 0, 0 out, then time order
full.length < 2 → null
private: polyline = fitPolyline(full); polyline && hasLength(polyline) ? { polyline } : null
public:
  cut = 505
  core = despike(full);                       core.length < 2 → null
  ends = endMarks(full, core)
  kept = clearOfEnds(trimEnds(core, 505, { jitter: 5 }), ends, 505);   kept.length < 2 → null
  polyline = fitPolyline(kept); dec = decodeStrict(polyline)
  !dec || dec.length < 2 || !(pathDistance(dec) > 0) → null
  505 - haversine(dec[0], kept[0]) < 500 → null            // the rounding moved the first end back
  505 - haversine(dec.last, kept.last) < 500 → null
  any end e with haversine(dec[0], e) < 500 or haversine(dec.last, e) < 500 → null
  → { polyline, trimmed: 500 }
```

The object keys are written in that order (`polyline`, then `trimmed`).
Points are read for `lat`, `lon` and `t` only; whatever else a point holds
never reaches the result.

#### 2.1.9 `coarseRoute(polyline, { maxPoints = 80, precision = 4, maxChars = 600 })`

`decodeStrict(polyline)` at precision 5; null or fewer than 2 → null.
`kept = trimEnds(pts, 25)` (no jitter); fewer than 2 → null. `max =
Math.max(2, Math.floor(maxPoints))`; while `max >= 2`: `s =
encodePolyline(simplify(kept, { maxPoints: max }), precision)`; `s.length <=
maxChars` → `s`; else `max = Math.floor(max·0.8)`. Null after. Because
`trimEnds` always drops the two ends, a stored route of 2 or 3 points has
no coarse line.

#### 2.1.10 `routeBounds` and `projectRoute`

- `asPoints(points, precision)`: a string is `decodePolyline(points,
  precision)`, anything else `positions(points)`.
- `routeBounds(points, { precision = 5 })`: min and max latitude and
  longitude, null for none.
- `projectRoute(points, { width = 100, height = 100, pad = 0, precision = 5,
  decimals = 1 })`: fewer than 2 points → null. `k = cos(((minLat +
  maxLat) / 2)·RAD)`, `spanX = (maxLon - minLon)·k`, `spanY = maxLat -
  minLat`; both not `> 0` → null (one place). `innerW = max(0, width -
  2·pad)`, `innerH` likewise; `scale = min(spanX > 0 ? innerW / spanX :
  ∞, spanY > 0 ? innerH / spanY : ∞)`; `drawnW = spanX·scale`, `drawnH =
  spanY·scale`; `left = pad + (innerW - drawnW) / 2`,
  `top = pad + (innerH - drawnH) / 2`; `at(p) = (roundTo(left + (p.lon -
  minLon)·k·scale),
  roundTo(top + (maxLat - p.lat)·scale))`. `roundTo(n, d) =
  Math.round(n·10^d) / 10^d`, and `-0` becomes `0`.
- `d`: for each point, skip it when its rounded `(x, y)` equals the last
  one written; else append `M` (the first) or `L`, then `x`, a space, `y`,
  each printed with JS number-to-string (00 `jsNumberString`: `0.3`,
  `100`, `85.32`). `start` and `end` are `at` of the first and last
  points (even when `d` skipped them); `box` is `{ x: roundTo(left), y:
  roundTo(top), width: roundTo(drawnW), height: roundTo(drawnH) }`;
  `width`, `height` as given; `viewBox = "0 0 {width} {height}"` with
  `jsNumberString`.

#### 2.1.11 `hash32`, `importRkey`, `sameDistance`, `sameWorkout`, `importTimes`

- `hash32(str)`: `s = String(str ?? '')` (null and undefined are `''`);
  `h = 0x811c9dc5`; for each UTF-16 code unit `h ^= unit; h = Math.imul(h,
  0x01000193)`; `h >>> 0`. In Swift: `UInt32` with `&*` over `s.utf16`.
- `importRkey(sourceId, startedAt)`: null unless `sourceId` is a non-empty
  string. `ms` = a `Date`'s time, a number as is, else `Date.parse` of the
  string (a date-time with no offset reads in the local zone, a date alone
  as UTC midnight: 5.1.10). Null unless finite and
  `>= 0`. Then `tidFrom(Math.trunc(ms)·1000, hash32(sourceId) & 0x3ff)`
  (01 `TID.from`, null past `Number.MAX_SAFE_INTEGER` µs).
- `sameDistance(da, db, ratio = 0.02)`: both `> 0` (`NaN` fails) and
  `|da - db| <= ratio·max(da, db)`.
- `sameWorkout(a, b, { seconds = 60, ratio = 0.02 })`: both starts parse
  (`Date.parse`) and differ by at most `seconds·1000` ms; then, when either
  distance is not `> 0`, true (the start alone decides); else
  `sameDistance`.
- `importTimes(summary, { now })`: `ms = Date.parse(summary.startedAt)`;
  not finite → null. `date` = the local calendar day of `ms`
  (`getFullYear` unpadded, month and day padded to 2: 00 §3.10 `cal.dayKey`);
  `startedAt` = `new Date(ms).toISOString()` (re-printed: `…T07:00:00Z`
  becomes `…T07:00:00.000Z`); `endedAt` = the ISO of `Date.parse(endedAt)`
  only when finite and `>= ms`, else null; `createdAt = startedAt`;
  `backfill` = `now` missing, or `now` (a `Date`, ms, or a string through
  `Date.parse`) not finite, or `now - ms > 172800000` (exactly 48 h is not
  a backfill).

### 2.2 `routeParse.js`

#### 2.2.1 The words (verbatim; curly apostrophes U+2019)

| Code | `FILE_PROBLEMS[code]` |
|---|---|
| `unknown` | `it isn’t a GPX or FIT file` |
| `damaged` | `it’s damaged or incomplete` |
| `empty` | `it holds no workouts` |
| `too-big` | `it’s too big to read in this browser` (never produced on iOS, C-177) |

`fileProblemLine(name, code)` = `Couldn’t read {who}: {why}.`, `why` the
code's words or `unknown`'s for any other code, `who` = `String(name ||
'').trim()` (06 `JSText.trim`), `this file` when that is empty. Since
#175 (`42a9fe7`) both it and `fileError` test the code with
`isFileProblem` (a string and an own key, through the module's `hasOwn`,
`Object.prototype.hasOwnProperty.call`), so `'constructor'` reads as
`unknown` on the web as in Swift (C-179). Readers
throw an error whose `code` is one of the four (an unknown code becomes
`unknown`), with one exception: `parseFit`'s `RangeError` for a float
time out of the Date range, which has no `code` and which `previewFile`
answers `damaged` (2.2.6, "ISO and the Date range").

#### 2.2.2 GPX: detection and the tokenizer

**Detection.** `parseGpx(text)` first requires, anywhere in the text, `<`,
then optionally one namespace prefix (`[A-Za-z0-9_.-]+:`), then `gpx`
(case-sensitive), then one of: a JS white-space character (06
`JSText.isWhitespace`, so U+00A0 counts), `>` or `/`. Otherwise `unknown`
(so `<GPX>` alone, KML and `''` are `unknown`; `<gpx ` with no `>` passes
and then reads as no workouts).

**The tokenizer** is a scanner on both sides. The web's
(`gpxTokenizer`, module-private) finds, left to right, the matches this
expression, kept in its comment, finds run with its `g` flag:

```
/<!\[CDATA\[([\s\S]*?)\]\]>|<!--[\s\S]*?-->|<\?[\s\S]*?\?>|<![^>]*>|<(\/?)([A-Za-z_][\w.:-]*)((?:[^>"']|"[^"]*"|'[^']*')*?)(\/?)>/g
```

Each match is shaped as `RegExp#exec`'s: groups 1 to 5 (`undefined` for
one that took no part), its start and its end (the expression's
`lastIndex`), counted in UTF-16 code units; `parseGpx` reads the text
only through these matches and its detection. The port finds the same
matches. Every match starts with `<`. At each `<` (from the current
position, left to right) try, in this order:

1. `<![CDATA[`, then the first `]]>` at or after the 9th character: a CDATA
   match; its content is the text between.
2. `<!--`, then the first `-->` at or after the 4th character: a comment.
3. `<?`, then the first `?>` at or after the 2nd character: a processing
   instruction.
4. `<!`, then the first `>` after it: a declaration (also an unterminated
   CDATA or comment that has a `>` further on).
5. A tag: `<`, an optional `/` (closing), a name (`[A-Za-z_]` then
   `[A-Za-z0-9_.:-]*`, longest), then attributes: scan on; `>` ends the
   tag; `"` or `'` must find its closing quote (any characters between,
   `>` included), or this `<` matches nothing; any other character is
   taken; the end of the text means no match. The tag is self-closing when
   the character just before the ending `>` is `/` (then the attributes
   are the text between the name and that `/`).

When nothing matches at a `<`, it stays text and the scan moves to the next
`<`. Only `<` and the ASCII syntax above matter, so the port's scanner
walks the UTF-8 bytes (the web's walks UTF-16 code units); it decodes a
character only to test JS white space.

**Cost.** Both scanners read a file in linear time. The web's keeps each
terminator's last search (`]]>`, `-->`, `?>` and a declaration's `>`),
whose answer holds until a `<` passes it, and marks the positions a
failed attribute scan walked (the scan from a position goes the same way
whatever `<` it began at, so a later scan reaching a marked position
fails there), so no position is walked by two failed scans. The port
remembers each terminator's last answer (searched at increasing
positions), the earliest position with no closing `"` or `'` after it,
and, for the same reason, the positions a failed attribute scan reached
(built at K2.1c, `GpxReaderTests.unmatchedTextIsLinear`; the old and new
scanners gave the same tokens on 2.4 million strings). The expression
whose matches they find retries every `<` against the rest of the text,
so on text where `<` never matches (an unclosed `<!--`,
`<![CDATA[`, `<?`, `<!` or a tag left open, `<a "`) it takes time
quadratic in its length (Node 22: 300 KB of `<a "` in 27 s, #179's
measure; `check-routes`' sixteen such texts take 4 to 77 s each at
300 KB), and on a tag whose attributes run to millions of characters
(Node 22: from about 8 MB outside quotes) it runs out of backtracking
stack and throws a `RangeError`. Neither scanner does either: a file
with such a tag reads on in both (Node 22 at `d56a583`: a `<trk>` with
9 MB of attributes gives the expression's `RangeError` and the
scanner's four matches; `GpxReader.parse` reads it as a file with no
workouts; 5.2.1).

**Events**, for each match in order:

- The text between the previous match's end and this match's start is
  appended to the current text **after entity decoding** (each chunk
  decoded on its own, so an entity split by a comment stays as written).
- CDATA: its content appended raw (no entity decoding). Comment, PI,
  declaration: nothing (the text is kept, so `1<!-- c -->3` reads `13`).
- An opening tag (closing slash absent): `name` = its local name (the part
  after the last `:`), ASCII-lowercased; `parent` = the top of the stack.
  - `trk` or `rte` (at any depth): a new current track `{ kind, name:
    null, type: null, points: [], seg: rte ? 0 : -1 }` replaces the
    current one (an outer `trk` is lost).
  - else `trkseg` with a current track: its `seg` += 1.
  - else (`trkpt` with parent `trkseg`) or (`rtept` with parent `rte`): a
    new open point `{ lat, lon, ele: null, t: null, hr: null, cad: null,
    dist: null, seg }`, `lat` and `lon` read from the attributes (below),
    `seg` = `max(0, current.seg)` or 0 with no current track;
    self-closing → the point ends at once.
  - Not self-closing → push `name`. Self-closing `trk` or `rte` → the
    current track is dropped (even an open one).
  - The current text is cleared.
- A closing tag: when the stack's top is not `name` (by local name, so
  `<a:x>…</b:x>` is accepted) → `damaged`. Pop; `parent` = the new top;
  `value` = the current text trimmed (06 `JSText.trim`); clear the text.
  - With an open point: `ele` → `numOf(value)`; `time` → `timeOf(value)`;
    `hr` or `heartrate` → `numOf`; `cad` or `cadence` → `numOf`; `trkpt`
    or `rtept` → the point ends. Every other closing tag is ignored while
    a point is open. These match at any depth inside the point (an
    `<extensions><x><time>` inside a `trkpt` sets its time; the last one
    wins).
  - Else: `time` with parent `metadata` or `gpx` → the file's time
    (`timeOf(value)`, kept when null); `name` with parent `metadata` → the
    file's name (`value`, kept when empty); with a current track, `name`
    with parent its kind → its name (`value`, else null); `type` with
    parent its kind → its type (`value`, else null; a later empty `type`
    clears an earlier one); `trk` or `rte` → the current track is pushed to
    the tracks or routes list **by the closing tag's name**, and dropped.
- A point that ends is pushed to the current track's points only when
  there is a current track and its position is real (valid and not 0, 0).
- After the last match: a non-empty stack → `damaged`. Text after the last
  tag is ignored.

**Entities** (`decodeEntities`): `&` followed by `#x` hex digits, `#`
decimal digits, or ASCII letters, then `;`, matched case-insensitively
(`&#X43;` and `&GT;` decode). A numeric one whose value is `> 0` and
`<= 0x10FFFF` becomes that code point. A high surrogate's entity
followed by a low one's (with nothing between but entities or CDATA)
joins into one character, as the JS string does (`&#xD83D;&#xDE00;` →
😀; the port keeps a surrogate entity as generalized UTF-8 and decodes
the text again as UTF-16 at its close, `GpxReaderTests.entities`). A lone
surrogate, which a JS string can hold, becomes U+FFFD in Swift; it can
only reach a name, a type (`sourceSport`, which no sport word holds and
no preview carries) or a number, and a number reads as null either way.
Otherwise the text stays as
written (`&#0;`, `&#x110000;`, and digits too many for an integer,
`&#99999999999999999999;`, which `parseInt` reads as a large finite
number or `Infinity`: Swift treats an overflowing parse as out of range,
never a trap). A named one: `amp`, `lt`, `gt`, `quot`,
`apos` (any case); any other stays as written (`&nbsp;`). Own keys only
(C-179), as the web reads them since #175 (`hasOwn(ENTITIES, name)`):
`&constructor;` stays as written on both. At `2ac5180` the JS turned it
into `function Object() { [native code] }`, which only ever reached a
name or a number, where nothing observable differed.

**Attributes** (`attrOf(attrs, name)`): the first place in the raw
attribute text where `name` (case-sensitive) starts either at the start or
just after a JS white-space character, followed by optional white space,
`=`, optional white space and a value in `"…"` or `'…'` (no quote of its
own kind inside); the value is the raw text between the quotes, never
entity-decoded. A raw search, not a parse: in `name=' lat="9"' lat="51.5"`
the latitude is 9, and `xlat="9" lat="51.5"` reads 51.5.

**`numOf(s)`**: null for null; trimmed (06 `JSText.trim`); `''` → null;
`Number(t)` (JS `StringNumericLiteral`: decimal with optional sign,
fraction and exponent, `Infinity`; unsigned `0x`, `0o`, `0b` integers in
either case) when finite, else null. So `0x10` → 16, `0b11` → 3, `0o7` →
7, `1e1` → 10, `+5` → 5, `.5` → 0.5, `5.` → 5; `Infinity`, `1_0`, `−5`
(U+2212) and `''` → null (C-182 for 01's `jsNumber`).

**`timeOf(s)`**: trimmed; `''` → null; `Date.parse` finite → ms, else
null. V8's `Date.parse` is lenient (C-180): ISO with `Z` or an offset;
ISO without an offset is local time; a date alone is UTC midnight;
`2026-10-20 07:00:00` (a space) is local time; `Tue, 20 Oct 2026 07:00:00
GMT` parses; `20/10/2026` and `nope` do not. iOS reads with 01's
`JSDate.parseMs(t, cal:, forms: .gpx)` (C-116, 01's answer to
C-180; vectors in 01 §4.13): the record forms plus the space form and
RFC 1123, and with them `T24:00:00Z` as the next midnight
(2026-10-21T00:00:00.000Z; `24:00:00.001` is NaN in V8 too) and the
extended year (`+002026-10-20T07:00:00Z` → 07:00:00.000Z, C-115). V8
also reads, and iOS does not (checked with Node at `ddecb23` and
`2ac5180`, `TZ=Europe/London`): an impossible day rolled over
(`2026-02-30T07:00:00Z` → 2026-03-02T07:00:00.000Z, `2026-02-29…` → 1
March), the US form `10/20/2026` as local midnight
(2026-10-19T23:00:00.000Z), `2026-10` and `2026` as UTC midnight on the
first (ECMAScript's own date-only forms, which 01's `.model` and `.gpx`
refuse), a year-month or a year with a time (`2026-10T06:17:05+02:00` →
2026-10-01T04:17:05.000Z, `2026T07:00Z` → 2026-01-01T07:00:00.000Z),
`±HHMM` after a `T` (`2026-10-20T07:00:00+0200` → 05:00Z), a one-digit
day before a time (`2026-10-1:18:59Z`), junk before a year (`/2026`),
and the looser spellings 01 §4.13 lists (two spaces or a one-digit
hour, ` GMT` after the space form, RFC 1123 with no zone, read as local,
or no space after its comma, a two-digit or pre-0100 year, a fraction or
an offset past 23 hours or 59 minutes in RFC 1123, a space-form year 0000
to 0099, which V8 reads as 1950 to 2049, and the other spellings 01 §4.13
names after its list).
`2026-13-01`, `2026-10-32`, `07:60` and `2026-10-20T07Z` are NaN there
too. A point whose time V8 reads this way has a time on the web and none
on iOS.

#### 2.2.3 GPX: the result

`chosen` = the tracks when any track has a point, else the routes. Each
with points becomes a workout: `points = inTimeOrder(points)`; start and
end = the earliest and latest time among the points (`timeSpan`, not the
first and last), ISO, null without times; `type` = the track's type unless
it is all ASCII digits (then null); `sport = sportFromFit(type)`;
`sourceSport` = the raw type text (`"9"` stays `"9"`); `name`; `totals:
null`; `laps: []`. The file: `{ format: 'gpx', name, time (ISO), workouts }`.
A route (`rte`) has no times, so its summary has no start and it can't be
imported (`no-start`).

#### 2.2.4 FIT: files, headers and CRCs

`toBytes(input)`: a `Uint8Array`, an `ArrayBuffer` or any typed-array view;
anything else (a string, null) → `unknown`. Fewer than 12 bytes →
`unknown`. Then from `pos = 0`, while `pos < length`:

- `hs = u8[pos]`; it is a FIT header when at least 12 bytes remain, `hs >=
  12` and bytes `pos+8 ... pos+11` are `.FIT`. Not one: after at least one
  whole file, stop (trailing bytes are ignored); else `unknown`.
- `dataSize` = little-endian `UInt32` at `pos + 4`; `start = pos + hs`;
  `end = start + dataSize`. `hs > length - pos` or `end + 2 > length` →
  `damaged`.
- `hs >= 14`: the header CRC (little-endian `UInt16` at `pos + 12`) is
  checked unless it is 0: it must equal `fitCrc(pos ..< pos + 12)`. A
  header of 13 bytes has no CRC check.
- The file CRC (little-endian `UInt16` at `end`) must equal `fitCrc(pos ..<
  end)`, header included; 0 is not skipped.
- Read the messages of `start ..< end`, `pos = end + 2`, next file. Chained
  files add to one accumulator; each file starts with no definitions, no
  last timestamp and a message counter `seq` of 0.

`fitCrc`: CRC-16/ARC by nibbles over `CRC_TABLE = [0x0000, 0xCC01, 0xD801,
0x1400, 0xF001, 0x3C00, 0x2800, 0xE401, 0xA001, 0x6C00, 0x7800, 0xB401,
0x5000, 0x9C01, 0x8801, 0x4400]`; for each byte `b`: `tmp = T[crc & 0xF];
crc = (crc >> 4) & 0x0FFF; crc ^= tmp ^ T[b & 0xF]`, then the same with
`(b >> 4) & 0xF`. Starts at 0.

#### 2.2.5 FIT: messages

`need(n)`: `p + n > end` → `damaged`. While `p < end`, `h = u8[p++]`:

- **Definition** (`h & 0x80 == 0` and `h & 0x40 != 0`): `need(5)`; `dev =
  h & 0x20 != 0`; `local = h & 0x0F`; byte `p` is reserved;
  `little = u8[p + 1] == 0` (any other value is big endian); `global` =
  `UInt16` at `p + 2` in that order; `n = u8[p + 4]`; `p += 5`; `need(3n)`; each field `{
  num: u8[p], size: u8[p+1], base: u8[p+2] & 0x1F }`, `size` summed; with
  `dev`: `need(1)`, `nd = u8[p++]`, `need(3·nd)`, their sizes summed into
  `devSize` and skipped. `defs[local]` = the definition (replacing any).
- **Data**, normal (`h & 0x80 == 0`): `local = h & 0x0F`. **Compressed
  timestamp** (`h & 0x80 != 0`): `local = (h >> 5) & 0x03`, `offset = h &
  0x1F`. No definition for `local` → `damaged`. `need(size + devSize)`;
  each field read into `msg[num]` (a later field with the same number
  replaces an earlier one); developer bytes skipped.
- Compressed with a last timestamp: `low = lastTs % 32`, `ts = lastTs -
  low + offset`, plus 32 when `offset < low`; `lastTs = ts`; `msg[253] =
  ts`. Compressed with none: `msg[253]` stays whatever its fields held,
  and `lastTs` is not set. Normal: when `msg[253]` is a number, `lastTs =
  msg[253]` (any message type). `lastTs` is a double: a field 253 declared
  float or signed can leave it fractional or negative, and `%` is JS's
  remainder (the dividend's sign, the fraction kept), so after a float64
  timestamp of t0 + 0.25 (t0 % 32 = 16, `low` 16.25) the offsets 5, 0 and
  16 give t0 + 21, t0 + 16 and t0 + 32 (an integer port gives t0 for 16).
  A time below `0x10000000` is no date anyway, so a negative `lastTs`
  changes nothing seen.
- Every data message, known or not, takes the next `seq`.

**`readField`**: an unknown base (17 to 31) → null. Base 7 (string): bytes
until a NUL or `size`, each byte a character by its Latin-1 value (`0xE9`
is `é`, never UTF-8 decoded), `''` → null. Otherwise `size` below the base
size → null; an array field reads its first element only. Bases: 0 enum, 2
uint8, 10 uint8z, 13 byte → `UInt8`; 1 → `Int8`; 3 → `Int16`; 4, 11 →
`UInt16`; 5 → `Int32`; 6, 12 → `UInt32`; 8 → `Float32` (non-finite →
null); 9 → `Float64` (non-finite → null); 14, 15, 16 (64-bit) → null.
Invalid sentinels → null: enum, uint8, byte `0xFF`; sint8 `0x7F`; sint16
`0x7FFF`; uint16 `0xFFFF`; sint32 `0x7FFFFFFF`; uint32 `0xFFFFFFFF`;
uint8z, uint16z, uint32z `0`. A field is a number or a string
(`SourceValue`, 3.3).

#### 2.2.6 FIT: what each message gives

Helpers: `fitTime(s)` = `(s + 631065600)·1000` ms when `s` is a number
`>= 0x10000000`, else null (a smaller value is seconds since power-on);
`scaled(v, scale, offset = 0)` = `v / scale - offset` for a number, else
null; `SEMI = 180 / 2^31`.

| Global | Fields read | Gives |
|---|---|---|
| 0 file_id | 0 type, 1 manufacturer, 2 product, 3 serial_number, 4 time_created | `fileId` (the **first** in the whole input only): `{ type, manufacturer, product, serialNumber }` as read (null when absent), `timeCreated` = ISO of `fitTime(m[4])` |
| 20 record | 0 lat, 1 lon (semicircles), 2 altitude, 78 enhanced_altitude, 253 timestamp, 3 heart_rate, 4 cadence, 53 fractional_cadence, 5 distance, 6 speed, 73 enhanced_speed | a point: `lat`, `lon` = value·SEMI when a number, both null unless the pair is real (valid, not 0, 0); `ele` = `scaled(m[78], 5, 500) ?? scaled(m[2], 5, 500)`; `t = fitTime(m[253])`; `hr` = `m[3]` when `> 0`; `cad` = `m[4] + m[53] / 128` (the fraction only when a number), null without `m[4]`; `dist = scaled(m[5], 100)`; `speed = scaled(m[73], 1000) ?? scaled(m[6], 1000)`; `seg: 0`; and its `seq` |
| 19 lap | 2 start_time, 253, 7 total_elapsed_time, 8 total_timer_time, 9 total_distance | `{ start, ts, elapsed (/1000), timer (/1000), distance (/100), seq }` |
| 18 session | 2 start_time, 253, 5 sport, 6 sub_sport, 7, 8, 59 total_moving_time, 9, 11 total_calories, 16 avg_heart_rate, 17 max_heart_rate, 18 avg_cadence, 92 avg_fractional_cadence, 22 total_ascent | `{ start, ts, sport, subSport (as read), elapsed, timer, moving (/1000), distance (/100), calories (as read), hr and hrMax (when `> 0`), cadence (`m[18] + m[92] / 128`), ascent (as read), seq }` |
| 34 activity | 253, 0 total_timer_time, 1 num_sessions | `activity` (the last one): `{ timestamp (ISO), timer (/1000), sessions (as read) }` |

"As read" means a number or a string, null when absent or invalid: a file
that declares `sport` as a string keeps the string, and `sportFromFit`
reads it as a word.

**ISO and the Date range.** `iso(ms)` is `new Date(ms).toISOString()`,
which prints a year outside 0000 to 9999 in the extended form
(`+011496-08-14T05:20:00.000Z`, `-001143-12-04T21:13:20.000Z`) and throws
a `RangeError` (no `code`) for a time outside ±8.64e15 ms. Only a field
declared float can reach either (a `UInt32` time ends on 2126-02-06): a
float `time_created`, activity `timestamp`, session `start_time` or record
timestamp (as a workout's start or end), a float `total_elapsed_time`
on a timed session (its `endMs`), or a float `timestamp` on an untimed
session (its `endMs` is that `ts`). `parseFit` then throws the
`RangeError`, `previewFile` answers `damaged` (2.4), and so does the
port (3.3). Those are the only times `iso` prints: a lap's times and a
timed session's `timestamp` stay milliseconds and are never printed, so
a float 1e300 there reads (5.2.4). An extended-year start is importable
in neither: past 2255-06-05T23:47:34.740Z `importRkey` is null, so
`importCandidates` lists it as a problem (`no-start` when it has a
distance or a moving time; 5.2.4). An extended-year end with a real
start is importable on the web: an untimed session whose float
`timestamp` is 3e11 gives `endedAt` `+011496-08-14T05:20:00.000Z`, a
valid rkey and no problem, `importTimes` keeps the end (it is after the
start), and the entry is written with that `endedAt` (5.2.4). 01's
`JSDate.parseMs` reads V8's extended years and `ISOTime.string(ms:)`
prints them (C-115, 01's answer to C-181), so iOS lists and
writes these as the web does: an extended-year start's `problem` is the
web's, and an extended-year end is kept by `importTimes` and written.

#### 2.2.7 FIT: sessions into workouts (`fitWorkouts`)

- `timed(s)` = `start` and `elapsed` both numbers.
- **Order**: the sessions sorted by
  `(a, b) => both starts numbers ? a.start - b.start : a.seq - b.seq`. When every session has a start, or none has, this
  is a stable sort (by start, or file order). With some starts and some
  not (the comparator reads `start` alone, so a start with no elapsed time
  counts, though that session is not `timed`) the comparator is
  inconsistent and the result is V8's: for fewer than 64
  sessions V8's `Array.prototype.sort` is one run (`CountAndMakeRun`: from
  the first two, a strictly descending run (`cmp(a[i], a[i-1]) < 0`) or a
  non-descending one, as long as it lasts, a descending run reversed)
  followed by a binary insertion sort of the rest (`left = low, right =
  start; while left < right { mid = left + (right - left) >> 1; cmp(pivot,
  a[mid]) < 0 ? right = mid : left = mid + 1 }`, insert at `left`). The port
  runs exactly that for fewer than 64 sessions and 01's `stableSorted(by:)`
  otherwise (section 5.2.6 has three mixed orders). With 64 or more
  sessions, some with a start and some without, the two differ (V8's TimSort merges
  runs; a merge sort gave another order in all of 20,000 random mixed
  files of 64 to 143 sessions, checked with Node at `ddecb23`), and so do
  which records an untimed session takes: an accepted difference, as no
  device writes such a file; with a start on every session, or on none,
  the orders agree at any size.
- For each session in that order: `endMs` = `start + elapsed·1000` when
  timed (the double expression: `elapsed` is the raw value / 1000, so
  1001 raw gives 1.001 s and `1.001·1000` is 1000.9999999999999, but
  added to any FIT-range start the sum rounds back to `start + 1001`
  exactly: checked with Node on 200,000 random `UInt32` elapsed values
  and starts, never a fraction; only a float field can leave one, which
  the ISO truncates toward zero), else its `ts`. Its records:
  timed → every record with a time in `[start, endMs]` (a record can belong
  to two overlapping sessions, and chained copies of one file give each
  session both copies' records); untimed → the records with `seq` between
  the previous session's `seq` (in sorted order; -1 at first) and its own,
  exclusive. Then `inTimeOrder`. Laps: when timed and the lap has a
  start, laps starting in `[start, endMs]`; otherwise every lap with `seq`
  below the session's (not only those since the last session).
- `startedAt` = ISO of `start`, else the first timed record's time; `endedAt`
  = ISO of `endMs` when a number, else the last timed record's; `sport =
  sportFromFit(s.sport)`, `sourceSport = s.sport`, `subSport`, `name: null`,
  `points` and `laps` without `seq`, `totals = { distance, elapsed, timer,
  moving, ascent, hr, hrMax, cadence, calories }`.
- No sessions but some records: one workout of every record in time order,
  start and end the earliest and latest record times, `sport`,
  `sourceSport`, `subSport` and `totals` null, every lap.
- The file: `{ format: 'fit', name: null, time: fileId.timeCreated ?? null,
  fileId, activity, workouts }`.

#### 2.2.8 `parseWorkoutFile(input)`

A string → `parseGpx`. Bytes (as `toBytes`; else `unknown`): `.FIT` at
bytes 8 to 11 of at least 12 → `parseFit`; else UTF-8 decoded with the
`TextDecoder` rules (a leading BOM dropped, invalid sequences as U+FFFD) →
`parseGpx`. No workouts → `empty`. Swift: `String(decoding:as: UTF8.self)`
repairs the same way for every input the readers can tell apart (only
names and numbers see a replaced character); drop a leading U+FEFF to
match.

#### 2.2.9 `sportFromFit(code)`

- A number: `SPORT_CODES` `{ 1: run, 2: ride, 5: swim, 11: walk, 15: row,
  17: hike }`, else null (0 generic, 255, 1.5, `NaN`).
- A string: trim; insert `_` between an ASCII lowercase letter and the
  ASCII uppercase letter after it, left to right without overlap (`aBcD` →
  `a_Bc_D`); then a leading `E` followed by an uppercase letter becomes
  `E_` (`EBike_Ride` → `E_Bike_Ride`); lowercase (Unicode default, so the
  Kelvin sign U+212A becomes `k`); every run of JS white space or `-`
  becomes one `_`; look the word up in `SPORT_NAMES`: `run, running,
  trail_run, trail_running, virtual_run, treadmill_running` → run; `ride,
  cycling, biking, road_biking, mountain_biking, mountain_bike_ride,
  gravel_ride, e_bike_ride, virtual_ride, indoor_cycling` → ride; `swim,
  swimming, lap_swimming, open_water_swimming, pool_swimming` → swim;
  `walk, walking` → walk; `hike, hiking` → hike; `row, rowing,
  indoor_rowing` → row. Else null (`EMountainBikeRide` →
  `e_mountain_bike_ride` → null).
- Anything else (null, a boolean) → null.
- **Own keys only** (C-179). A word that comes out of the steps above
  as `constructor`, `__proto__` or `toString` (`constructor`,
  `CONSTRUCTOR`, ` Constructor `; not `constructoR` or `cOnstructor`,
  which the `_` step turns into `constructo_r` and `c_onstructor`) is
  null: the port reads own keys only, and the web does too since #175
  (`hasOwn(SPORT_NAMES, word)`, and `hasOwn(SPORT_CODES, code)` for a
  number; merged on main at `42a9fe7`). The sheet reads it as a sport it
  doesn't know ("This isn’t a run." on Running, unchecked). So
  `summarise`'s `track.sport || sport` (2.2.10) falls back to the
  tracker's sport for the cadence on both: a GPX `__proto__` type on a
  run, points at 76 spm, gives 152 spm, `sportNamed` true
  (`WorkoutFileTests.protoTypeCadence`, built at K2.1c; main's web run
  with Node 22 at the merge gives the same). At `2ac5180` the JS read
  the tables as plain objects: `constructor` gave the `Object` function,
  which broke the worker's `postMessage` (a `DataCloneError`; the page
  fell back to parsing on its own thread and showed a sport that was a
  function), and `__proto__` gave `Object.prototype` itself, which
  cloned as `{}` and kept the tracker's sport out of the cadence (null).
  Those were the differences C-179 accepted; #175 ended them.

#### 2.2.10 `summarise(track, { sport = null })`

From `pts` (the track's points, `[]` when not an array) and `tot` (its
totals, `{}` when not an object):

- `startedAt` = the track's (truthy), else the **first** timed point's ISO
  in points order (not the earliest); `endedAt` likewise with the last.
  (A time `iso` can't print, which throws a `RangeError` in the JS,
  reaches here only from a hand-built track: GPX times come from
  `Date.parse` and the FIT decoder has already printed or refused each
  workout's start and end. The port gives nil there, and `sourceId` an
  empty part, rather than throwing.)
- `distance` = `tot.distance` when `> 0`, else the largest numeric point
  `dist` when `> 0`, else `segmentDistance` when `> 0`, else null.
  `segmentDistance`: `haversine` between consecutive valid positions whose
  `seg` (default 0) is equal; the previous position is the last valid one.
- `moving` = `tot.timer` when `> 0` (the session's `moving`, field 59, is
  never read), else `movingFromPoints` when `> 0`, else null.
  `movingFromPoints`: over timed points only, `prev` the last timed point:
  same `seg` and `dt = (t - prev.t) / 1000 > 0` → `dd` = the `dist`
  difference when both have one, else `haversine` when both have valid
  positions, else null; `dd != null && dd / dt < 0.5` → `slow += dt`;
  else (`slow <= 10` adds `slow` to `moving`), `slow = 0`, `moving += dt`.
  `dt <= 0` changes nothing but `prev`. A new `seg` (or the first point):
  `slow <= 10` adds it, `slow = 0`. At the end the same. Null when no
  interval had `dt > 0`. So a stop up to 10 s counts as moving, a longer
  one does not, and a gap between segments never counts.
- `elevation` = `tot.ascent` when a number (0 counts), else
  `elevationGain`: over points with a numeric `ele`, a reference starting
  at the first; a rise of `>= 2` m from the reference adds the rise and
  moves the reference; a fall of `>= 2` m moves it; null with fewer than 2
  such points.
- `hr` = `tot.hr` when a number, else the mean of point `hr > 0` (null for
  none); `hrMax` = `tot.hrMax` when a number, else the largest. Means sum
  left to right, then divide.
- `cadence`, `cadenceUnit` = `cadenceFor(raw, track.sport || sport)` (a
  `__proto__` type: 2.2.9's last bullet), `raw`
  = `tot.cadence` when `> 0`, else the mean of point `cad > 0`. `raw` not
  `> 0` → both null. run, walk, hike → `raw·2`, `spm` (strides a minute
  doubled to steps); ride → `raw`, `rpm`; row → `raw`, `spm`; anything
  else (swim, none) → null.
- `calories` = `tot.calories` when a number `> 0`, else null.
- `sportNamed` = `track.sport` truthy, or the `sourceSport` names one: a
  number that is an integer `> 0` and not 255, or a string that is not
  blank after trimming and not all ASCII digits.
- `points` = how many points have a valid position.
- Result key order (the worker's `SUMMARY_KEYS`): `sport, sportNamed,
  startedAt, endedAt, distance, moving, elevation, hr, hrMax, cadence,
  cadenceUnit, calories, points`. Nothing is rounded.

#### 2.2.11 `importProblem`, `sourceIdOf`, `previewWorkouts`

- `importProblem(summary)`: no `startedAt`, or one `Date.parse` can't read
  (Swift: `JSDate.parseMs(_, cal:, forms: .model)`, the same reading as
  `importRkey`, 2.1.11; a summary's start is always a string `iso`
  printed, so nothing differs in practice) → `no-start`; else neither `distance > 0` nor `moving > 0` →
  `no-figures`; else null.
- `sourceIdOf(parsed, workout = parsed.workouts[0])`: null without
  `parsed` or a workout object.
  - FIT: with `fileId.serialNumber != null` and a `timeCreated`, the
    parts are `[manufacturer ?? '', serialNumber, timeCreated]`; else, with
    the workout's `startedAt`, `[manufacturer ?? '', startedAt]`; else
    null. Joined with `|` (a number printed with `jsNumberString`, so
    `0` is `0`; a string as is). Every session of one file with a serial
    number shares one source id; their rkeys differ by their starts.
  - GPX: `first` = the first point with a valid position, `t` = the first
    point with a numeric time (both in points order); neither → null.
    Parts `[parsed.time ?? '', t a number ? ISO(t) : '', first ?
    lat.toFixed(5) : '', first ? lon.toFixed(5) : '']` (00 `jsToFixed`),
    joined with `|`. The test is `isNum(t)`, not truthiness: a time of 0
    (1970-01-01T00:00:00.000Z) is printed. `toFixed` keeps the sign of a
    negative value that rounds to zero (−0.000001 → `-0.00000`) and drops
    it for −0 (`0.00000`), as 00's `jsToFixed` does (5.2.8).
  - Any other format → null.
  - The id is `fit:` or `gpx:` plus `hash32(parts)` as 8 lowercase hex
    digits. It never goes in a record; 10 bits of its hash reach the rkey.
- `previewWorkouts(parsed, { sport, routes })`: for each workout with its
  index: `summary = summarise(w, { sport })`, `sourceId`, `problem =
  importProblem(summary)`, `rkey` = null when `no-start`, else
  `importRkey(sourceId, summary.startedAt)` (null without a source id),
  `route` = `routes` truthy ? `storedRoute(w.points, routes)` : null.

#### 2.2.12 `encodeFitForTest` (test only)

Builds a FIT file: header 14 bytes (or 12), protocol `0x20`, profile 2132,
`.FIT`; file_id (local 0), records (local 1; local 2 for compressed ones,
which carry no timestamp field), laps (local 4), sessions (local 5),
activity (local 6); options `bigEndian` (every definition), `compressed`
(a record 0 to 31 s after the last timestamp gets a compressed header),
`developer` (records carry a 2-byte developer field), `headerSize`,
`badCrc` (the file CRC XOR `0x5A5A`). The harness's `rides.fit` is built
with it. The Swift suites read its output as fixture bytes (C-178);
porting it to `Tests/TrackerKitTests/Support/` is optional.

### 2.3 `routeFiles.js`

- **`sniffFormat(head, name = '')`**: `.FIT` at bytes 8 to 11 of a head of
  at least 12 bytes → `fit`. Else, for a non-empty head: skip a UTF-8 BOM
  (`EF BB BF`), then ASCII space, tab, LF and CR (not U+00A0); the next 5
  bytes as Latin-1 characters, lowercased: `<?xml` exactly, or starting
  with `<gpx` → `gpx` (`<GPX` and `<gpx:gpx` count; `<g:gpx` and a leading
  comment do not). Else the name's extension (`/\.([a-z0-9]+)$/` on the
  lowercased name): `fit` or `gpx`, else null (`ride.fit.gz`, `a.`,
  `a.g px` → null).
- **`readWorkoutFiles(files, { sport, routes, onFile })`**: for each file
  in order: read its first 64 bytes (a failure → `damaged`; none →
  `empty`); sniff (null → `unknown`); read the body (FIT as bytes, GPX as
  UTF-8 text; a failure → `damaged`); `previewFile(body, { sport, routes
  })`; push `{ name, workouts }` or `{ name, problem }`; `onFile(i,
  result)` (only the bench passes `onFile` at `HEAD`). `name` =
  `String(file.name || '')`. A FIT file sniffed by its extension alone goes in as bytes and
  is read as GPX text when it has no `.FIT` (2.2.8).
- **The worker and its fallback** (web only): a module worker answers a
  ping within 5 s or is broken; a broken worker, or none, means the same
  `previewFile` on the page, one file at a time, yielding between files,
  refusing a file over `MAIN_THREAD_MAX_BYTES` (6 MiB of GPX, 1 MiB of
  FIT, by `file.size`) as `too-big` unread. FIT bytes are transferred to
  the worker and read again for the fallback. iOS has none of this
  (C-177).

### 2.4 `routeParse.worker.js`

`previewFile(input, { sport = null, routes = null })` =
`parseWorkoutFile(input)` then `previewWorkouts`, each preview reduced to
`{ index, summary (SUMMARY_KEYS, undefined → null), sourceId ?? null, rkey
?? null, problem ?? null, route }`, `route` = `{ polyline, trimmed }` when
`trimmed` is an integer, `{ polyline }` when not, null without a string
polyline. Any error → `{ problem }`: its code when it has one of the four
(`isFileProblem(e?.code)` since #175, `42a9fe7`; `e?.code &&
FILE_PROBLEMS[e.code]` at `2ac5180`), else `damaged`. **This is the privacy boundary**: what crosses it holds no
point, no time but the start and end, no heart rate but the mean and
maximum, no name. iOS keeps the boundary as the return type of the
reader (3.5): the parsed file and its points never leave the
`@concurrent` call.

### 2.5 `workout.js`

#### 2.5.1 The vocabulary and the holder

- **`SPORTS`**, in picker order, each with exactly these keys in this
  order: `id, label, name, noun, plural, past, question, none, figure,
  paceDistance, distanceDisplay, cadenceUnit, defaultColumns, weekly`
  (there is no `known` key on them: the header comment says `known` is
  true there, but nothing reads it; Swift's `known` is `id != nil`).
  Verbatim:

  | id | label | name | noun / plural | past | question | none | figure | paceDistance metric / imperial | distanceDisplay | cadenceUnit | defaultColumns | weekly metric / imperial |
  |---|---|---|---|---|---|---|---|---|---|---|---|---|
  | `run` | Run | Running | run / runs | Ran | Did you run today? | No run today | pace | km 1 / mi 1 | km / mi | `spm` | distance, moving, elevation, hr | 20 / 12 |
  | `ride` | Ride | Cycling | ride / rides | Rode | Did you ride today? | No ride today | speed | km 1 / mi 1 | km / mi | `rpm` | distance, moving, elevation, hr, cadence | 100 / 60 |
  | `swim` | Swim | Swimming | swim / swims | Swam | Did you swim today? | No swim today | pace | m 100 / yd 100 | m / yd | null | distance, moving | 5000 / 5000 |
  | `walk` | Walk | Walking | walk / walks | Walked | Did you walk today? | No walk today | pace | km 1 / mi 1 | km / mi | `spm` | distance, moving | 20 / 12 |
  | `hike` | Hike | Hiking | hike / hikes | Hiked | Did you hike today? | No hike today | pace | km 1 / mi 1 | km / mi | `spm` | distance, moving, elevation | 20 / 12 |
  | `row` | Row | Rowing | row / rows | Rowed | Did you row today? | No row today | pace | m 500 / m 500 | m / yd | `spm` | distance, moving, hr | 20000 / 20000 |

  `WORKOUT_FALLBACK`: `id` null, `label` and `name` "Workout", `noun`
  "workout", `plural` "workouts", `past` null, `question` "Did you work
  out today?", `none` "No workout today", `figure` pace, `paceDistance`
  km 1 / mi 1, `distanceDisplay` km / mi, `cadenceUnit` `spm`,
  `defaultColumns` distance, moving, `weekly` 20 / 12, `known: false`.
  `weekly` is in `distanceDisplay`'s unit.
- **`isSport(id)`** is a string that is exactly a key of `BY_ID` (a
  `Map`): `'Run'`, `' run'` and `'constructor'` are not. **`getSport(id)`**
  is that entry or null.
- **`sportEntry(x)`** (private) resolves what a words function takes: an
  object with a string `noun` and a `paceDistance` is itself (a `SPORTS`
  entry or the fallback); a string is `getSport(x) || WORKOUT_FALLBACK`;
  another object is `sportOf(x) || WORKOUT_FALLBACK`; anything else the
  fallback. Swift resolves once at the call site (3.6, C-183):
  `Workout.sportEntry(_ id:)`, `Workout.sportEntry(of:)`, or a `Sport` in
  hand.
- **`modeHolder(t)`** (private): not a plain object → `{}`; `t.value` a
  plain object → it; `t.config` a plain object whose `entryMode` is not
  `undefined` (null counts as present) → it; else `t`. So a draft whose
  `config` has no `entryMode` key falls back to `t`'s own keys (bench and
  5.5.2: `{ substrate: 'dataset', config: { sport }, entryMode: 'workout' }`
  is a workout), and a `value` that is an array or null falls back to `t`.
- **`isWorkout(t)`**: a plain object, whose `substrate` is falsy (`''`
  counts as unsaid) or `'dataset'`, and whose holder's `entryMode` is
  exactly `'workout'` (`'Workout'` is not).
- **`sportOf(t)`**: null unless a workout; then `getSport(holder.sport) ||
  WORKOUT_FALLBACK` (exact match: `' run '` and `'Run'` are the fallback).
  **`storedSportOf(t)`**: null unless a workout; the holder's `sport`
  trimmed (JS `trim`, 06 `JSText.trim`) when a non-blank string, else null
  (`5` → null).
- **`countWords(n, sport)`**: `k = max(0, Math.round(Number(n) || 0))`
  (`jsRound`: 1.5 → 2, 2.5 → 3, 0.4 → 0, −3 → 0, `'7'` → 7, null and NaN
  → 0), then `` `${formatNum(k)} ${k === 1 ? noun : plural}` ``
  (`formatNum` is 04's en-US grouping: "1,200 rows").

#### 2.5.2 The columns

- **`WORKOUT_FIELDS`** in `WORKOUT_KEYS` order: `distance` "Distance"
  number, dimension `distance`, `m`, 3; `moving` "Moving time" duration,
  `s`, 0; `elevation` "Elevation gain" number, dimension `elevation`, `m`,
  3; `hr` "Average heart rate" number, `bpm`, 0; `hrMax` "Maximum heart
  rate" number, `bpm`, 0; `cadence` "Cadence" number, unit null, 0;
  `calories` "Calories" number, `kcal`, 0.
- **`isWorkoutKey(key)`**: a string among the 7 (`'HR'` is not).
- **`columnsOffered(sport)`**: `WORKOUT_KEYS` less `cadence` when the
  sport's `cadenceUnit` is null (a swim only; the fallback offers all 7).
- **`workoutField(key, sport)`**: null for an unknown key and for a swim's
  cadence; else a fresh `{ key, label, type, dimension? , unit, scale }`
  (`dimension` only when the definition has one; `unit` the sport's
  `cadenceUnit` for cadence, else the definition's).
- **`workoutColumns(sport, keys)`**: the wanted set is `keys` when an
  array, else the sport's `defaultColumns` (a string `keys` is not an
  array: the defaults); then `WORKOUT_KEYS` in order, kept when wanted, as
  `workoutField`, nulls dropped. `[]` gives `[]`; unknown keys and a
  swim's cadence drop out.
- **`orderedColumns(t)`**: the holder's `fields` that are plain objects; a
  non-workout gets them as they are (duplicates included); a workout gets
  the FIRST column of each known key in `WORKOUT_KEYS` order, then every
  column whose key is not a known one, in record order. A second column
  with a known key is dropped (5.5.3).
- **`isMovingField(t, field)`**: `isWorkout(t)`, `field.key === 'moving'`
  and `(field.type || 'number') === 'duration'`: a `moving` column with no
  `type` is not one.

#### 2.5.3 Moving time

- **`MAX_MOVING`** = `100 * 3600 - 1` = 359999.
- **`timeUnitSeconds(word)`**: `String(word ?? '')`, trimmed, lowercased,
  one trailing `.` removed (`'min.'` → 60, `'h.'` → 3600, `'MIN..'` →
  null); blank → null; then `h hr hrs hour hours` 3600, `m min mins minute
  minutes` 60, `s sec secs second seconds` 1, else null (`'ms'`, `'km'`,
  `'laps'`, `'.'`, the number 5).
- **`movingUnitSeconds(col)`**: `timeUnitSeconds(col?.unit) ?? 1` (a
  blank, missing or unknown unit reads as seconds; `'Hours'` → 3600).
- **`parseMoving(text)`**:
  1. `s = String(text ?? '').trim().toLowerCase()`; blank → null.
  2. `secs = parseClock(s)` (04 `DurationText.parseClock`: a number with
     an optional decimal is minutes, `Math.round(min * 60)`, null unless
     `min > 0`; else `^(?:(\d+):)?(\d{1,2}):(\d{1,2})$` with seconds under
     60, minutes under 60 when hours are given, a total over 0).
  3. When that is null and `s` holds an ASCII letter: `parts =
     s.match(/\d+(?:\.\d+)?\s*[a-z]+/g)`; null, or `parts.join('')` with
     white space removed differing from `s` with white space removed →
     null (so `'1h 30'`, `'h1'`, `'1h2'`, `'5 km'` refuse). For each part,
     its number and word (`^(\d+(?:\.\d+)?)\s*([a-z]+)$`); `per =
     timeUnitSeconds(word)`; null, or `per >= last` (a unit repeated or
     out of order: `'10m 1h'`, `'1h 1h'`) → null; `total += Number(num) *
     per`. `secs = Math.round(total)`; `!(secs > 0)` → null (`'0.4s'`,
     `'0h'`).
  4. null, not finite, `<= 0` or `> MAX_MOVING` → null; else `secs`.

  The regular expressions are ASCII (`[a-z]` after lowercasing, `\d`
  ASCII, `\s` the JS white space set on the parts only): port them as
  scans over `unicodeScalars` (fact 8 of 0.1), never `Regex` or
  `NSRegularExpression`. A number input reads through `String(n)` (52.5 →
  `'52.5'` → 3150); Swift takes text only.
- **`movingText(seconds)`** = 04 `DurationText.clockText`: rounded,
  `h:mm:ss` or `m:ss`, unpadded hours and minutes, `''` for 0, negative,
  null or not finite; 360000 prints `100:00:00` (only `parseMoving`
  refuses it).

#### 2.5.4 Pace and speed

- **`paceDistanceFor(t, system = viewerSystem())`**: the system is
  `system` when it is `metric` or `imperial`; omitted (`undefined`), the
  default parameter makes it the units viewer's; any other value passed
  (`null`, a misspelling) → `metric`, not the viewer's. Its two callers
  (07's `trackerMetrics.js`) pass a valid one; the sport is
  `getSport(t)` for a string, `t` itself for a sport object, else
  `sportOf(t)`; with none, `{ unit: units.paceUnit(sys), count: 1 }` (km
  or mi, the same as the fallback's). **`paceUnitText`** =
  `` `/${count !== 1 ? `${count} ` : ''}${unit}` `` ("/km", "/100 yd",
  "/500 m").
- **`paceOf(seconds, metres, { sport, system, bare })`**: the system is
  `opts.system` when valid, else the units viewer's (`systemOf`); the
  pace's `{ unit, count }` from `paceDistanceFor(opts.sport ?? null, system)`;
  then 07 `units.formatPace(seconds, metres, { system, per: unit, count,
  bare })` ('' for a missing, zero or negative input; whole seconds by
  `clockText`: 299.5 s/km → "5:00 /km", 299.4 → "4:59 /km").
- **`speedOf(seconds, metres, { system, bare, trim })`**: `''` when either
  is null, undefined or `''`; else 07 `units.formatSpeed` with the system
  and only the flags that are true ("30 km/h" trimmed, "30.0 km/h" not).
  Zero seconds is `''` (07's rule); zero metres is a speed.

#### 2.5.5 Reading a row

- **`fieldsOfRow(row)`** (private): an array → it; `row.value.fields` an
  array → it; `row.fields` an array → it; else `[]`. So an entry, its
  value and the bare `fields` array read alike.
- **`holderOf(t)`** (private, not the import's): the holder's columns,
  plus every known key it lacks as `workoutField(k, sport) ||
  workoutField(k, 'run')` (a swim gets the run's spm cadence column for
  reading), `entryMode` forced to `workout`; wrapped as `{ ...t, value }`
  when `t.value` is an object, else `{ uri: t.uri, did: t.did, value }`.
  This is what 07's figures read, so the owner's pin on a column still
  reads, and a row keeps printing a figure after its column was turned
  off.
- **`storedOf(fields, key)`** (private): the FIRST `#fieldValue` with the
  key; its `value` as `Number(value)` when not null and finite, else null.
  So a string `'10200000'` reads as a number (JS `Number`: 01 `jsNumber`),
  `'x'` and a `text`-only value do not.
- **`rowReading(t, row, { system, owner })`**: null unless a workout.
  `distance` = `fromStored(storedOf('distance'), 3)` metres (always scale
  3, whatever the column says); `moving` = `fromStored(stored,
  col.scale || 0) * movingUnitSeconds(col)` seconds (52 stored under
  `min` → 3120 s; 87 at scale 2 under `h` → 3132 s); `distanceText` = 07
  `measuredFigureStored(holder, dStored, { field: 'distance', system?,
  owner? })` or `''`; `movingText` = `clockText(moving)` (`''` for 0);
  `figure` = the sport's `figure` only when `distance > 0` and `moving >
  0`, with `figureText` = `speedOf(moving, distance)` for a speed, else
  `paceOf(moving, distance, { sport })`. `others`: for `elevation, hr,
  hrMax, cadence, calories` in that order, each stored value present →
  `{ key, label (the column's, else the key), text }`, the text through
  `measuredFigureStored` for a column with a `dimension` (elevation:
  "85 m", "279 ft"; dropped when it prints nothing), else
  `` `${formatNum(round2(fromStored(stored, col.scale || 0)))}${unit ? ` ${unit}` : ''}` ``
  ("148 bpm", "148.46 bpm", "1,234" with a blank unit). `text` is the
  non-empty of `distanceText`, `movingText`, `figureText` joined with
  `' · '` (U+00B7 between spaces), or, when all three are empty, the
  others as `` `${label} ${text}` `` joined the same way. Only `system`
  and `owner` pass to 07, and only when valid (`system` metric or
  imperial, `owner` a boolean).
- **`rowFigure(t, row, opts)`** = `rowReading(...)?.text`, null for a
  non-workout (the caller keeps its own line).
- **`workoutBests(t, entries, opts)`**: null unless a workout. Over the
  entries in order: `longest` is the first row with the strictly greatest
  `distance > 0` (`{ metres, text: distanceText, date: e.value.date ||
  null, entry }`); `fastest` the first row with a `figure` and the
  strictly greatest `distance / moving` (`{ figure, text: figureText,
  date, entry }`). Ties keep the earlier row.

#### 2.5.6 Metrics and the weekly goal

- **`defaultMetrics(sport)`** (fresh objects, keys in this order):
  1. `{ key: 'this-weeks-distance', label: 'This week’s distance', basis:
     'field', field: 'distance', aggregation: 'sum', period: 'week' }`;
  2. a pace sport: `{ key: 'pace-this-month', label: 'Pace this month',
     basis: 'ratio', field: 'moving', over: 'distance', aggregation:
     'sum', period: 'month' }`; a ride: `{ key: 'speed-this-month', label:
     'Speed this month', basis: 'ratio', field: 'distance', over:
     'moving', aggregation: 'sum', period: 'month' }`;
  3. `` { key: `longest-${noun}`, label: `Longest ${noun}`, basis:
     'field', field: 'distance', aggregation: 'max', period: 'all' } ``;
  4. `` { key: `${plural}-this-week`, label: `${Plural} this week`,
     basis: 'count', aggregation: 'count', period: 'week' } `` (the first
     character upper-cased: JS `toUpperCase` of `s[0]`, ASCII here).

  The apostrophe in "This week’s distance" is U+2019.
- **`metricsForSport(metrics, from, to)`**: a non-array → `[]`. Each item
  that is not a plain object, or has a `goal` that is not null or
  undefined (`goal: null` counts as none), is kept as it is. Else the
  index `i` of the first default of `from` whose shape (`basis, field,
  over, aggregation, period`, each `?? null`, so an absent `field` equals
  `field: null`) equals the item's AND whose `label` equals
  `String(m.label ?? '')` exactly (case counts); none → kept. Found → `{
  ...after[i], key: m.key ?? after[i].key }`: the new sport's default
  whole, any other key the item had dropped, its own key kept. The same
  sport maps a default to itself.
- **`weeklyDistanceGoal(sport, system = viewerSystem())`**: the system
  as `paceDistanceFor`'s (omitted → the viewer's; passed and invalid →
  metric; 05's `trackerForm.js` passes `U.viewerSystem()`); `metres = units.toBase(weekly,
  distanceDisplay)`; `{ type: 'reach', basis: 'field', key: 'distance',
  aggregation: 'sum', direction: 'increase', period: 'week', scope:
  'current', targetValue: Math.round(metres * 1000) }` (metres at scale
  3: 20 km → 20000000; 12 mi → 19312128; 5000 yd → 4572000).

#### 2.5.7 Routes and imports

- **`routesOf(t)`**: null unless a workout; the holder's
  `routes.visibility` when it is exactly `'public'` or `'private'`, else
  null (`'Public'`, `'unlisted'`, a string `routes`, an array → null).
  Spaces are not its business (fact 7 of 0.2).
- **`cleanRoutes(substrate, record, { inSpace })`**: a record that is not
  a plain object, or has no `routes` key, comes back as it is (the same
  object). Kept only when `substrate === 'dataset'`, `record.entryMode ===
  'workout'`, not `inSpace`, and `routes` a plain object whose
  `visibility` is one of the two: then the same record when `routes` has
  exactly one key, else `{ ...record, routes: { visibility } }` (extra
  keys dropped). Everything else drops the key (`routes` undefined, null,
  7, `{}`, `'unlisted'`, a generic form, another or a missing substrate,
  in a space). Run after the `entryMode` lock (02).
- **`importSportLine(t, summary)`**: `own = getSport(storedSportOf(t))`;
  null when none (a sport the app doesn't know: nothing to compare) or
  the summary is not a plain object; `other = getSport(summary.sport)`:
  known → null when `other.id === own.id`, else `` `This is a
  ${other.noun}.` ``; unknown or none → `` `This isn’t a ${own.noun}.` ``
  when `summary.sportNamed`, else null. Because `storedSportOf` trims, a
  stored `' ride '` compares as a ride here, though `sportOf` reads it as
  the fallback.
- **`routeLabel(t, { day, distance })`**: the words from `sportEntry(t)`;
  `d` = `String(day || '').trim()`, `km` = `String(distance ||
  '').trim()` (so 0 is blank); `when` = `''` for a blank `d`, `` ` ${d.toLowerCase()}` ``
  when `d` is `today` or `yesterday` in any case, else `` ` on ${d}` ``;
  then `` `Route of the ${noun}${when}${km ? `, ${km}` : ''}` ``. Nothing
  strips a leading "on" from `d` ("Route of the hike on on Monday").
- **`importValue(key, col, summary)`** (private): `def` the key's
  definition; the column's `type || 'number'` must equal `def.type`;
  `scale` = the column's when an integer (2.5 is not), else `def.scale`;
  `unit` = the SUMMARY's `cadenceUnit` for cadence, else `def.unit`; no
  unit or `col.unit !== unit` → null; `real` = the summary's value when a
  finite number (a string `'10200'` is not); elevation: `real < 0` → null
  (0 and −0 pass); every other key: `!(real > 0)` → null; moving: `secs =
  Math.round(real)`, kept when `0 < secs <= MAX_MOVING` as
  `toStored(secs, scale)`; else `toStored(real, scale)`
  (`Math.round(real * 10^scale)`). The `> 0` test is on the real figure,
  before rounding, so hr 0.4 stores 0 and distance 0.0004 m stores 0
  (I-71).
- **`importFields(t, summary)`**: `[]` unless a workout and a plain-object
  summary; for each key of `WORKOUT_KEYS`, the FIRST column with that key
  (a later duplicate never decides), `importValue`, kept as `{ key, value
  }` when not null. Never a `value` key on the row (R15). A swim tracker
  that has an `spm` cadence column takes a summary's `spm` cadence: the
  unit is compared with the summary, never the sport.

### 2.6 `workoutImport.js`

#### 2.6.1 The words

`sportWords(t)` = `sportOf(t) || WORKOUT_FALLBACK` (so a non-workout
reads as "workouts").

| Function | Output |
|---|---|
| `importTitle(t)` | `` `Import ${plural}` ``: "Import runs", "Import workouts" (unknown sport or null) |
| `foundWords(found, t)` | `n` = the array's length, or `found` itself when not an array; the noun is the fallback's when the array holds any plain object whose `importSportLine(t, f.summary)` is not null, else the tracker's; `` `${countWords(n, …)} found` ``: "3 runs found", "1 run found", "3 workouts found" (a ride among runs), "1 workout found" (a summary naming a sport the app lacks, `sportNamed`) |
| `commitWords(k, t)` | `k > 0` → `` `Import ${countWords(k, sport)}` `` ("Import 2 runs"; 1.5 → "Import 2 runs"); else `importTitle` |
| `readingWords(n)` | `k = max(1, Math.round(Number(n) \|\| 0))`; `` `Reading ${k} ${k === 1 ? 'file' : 'files'}` `` (0 and null read "Reading 1 file"; 2.6 → 3; `'4'` → 4) |
| `importedWords(k, t)` | `` `Imported ${countWords(k, sport)}` `` |
| `chooseWords(hasFiles)` | truthy → "Choose more files", else "Choose files" |
| `IMPORT_DESCRIPTION` | "GPX or FIT files, several at once." |
| `IMPORT_WAITING_WORDS` | "Waiting for your private space." |
| `IMPORT_NOTHING_WORDS` | "Nothing was imported. Try again." |

#### 2.6.2 Problems and the privacy note

- **`workoutProblemLine(name, code, n = 1)`**: `why` = `WORKOUT_PROBLEMS[
  code]` when `code` is a string and an own key, else
  `WORKOUT_PROBLEMS['no-figures']` (`no-start`: "it has no start
  time" / "they have no start time"; `no-figures`: "it has no distance or
  time" / "they have no distance or time"); `who` = `String(name ||
  '').trim() || 'this file'`; `k = max(1, Math.round(Number(n) || 1))`
  (0 → 1, 1.4 → 1, 1.5 → 2, −2 → 1); one →
  `` `Couldn’t import a workout in ${who}: ${why[0]}.` ``, more →
  `` `Couldn’t import ${k} workouts in ${who}: ${why[1]}.` ``. Since
  #175 (`42a9fe7`) `why` is the code's words only when the code is a
  string and an own key (`hasOwnProperty.call`), so `'constructor'`
  reads as `no-figures`, as Swift's nil `ImportProblem?` does (C-179).
  At `2ac5180` the table was read as a plain object: `'constructor'`
  found `Object` and printed `undefined`.
- **`importPrivacyNote(writeState)`** (02's `routeWriteState`):
  `'public'` → `{ kind: 'public', text: routePublicWords() }` (05,
  in the viewer's system: "Routes are public for good once saved. The
  first and last 500 m are cut off before saving.", imperial "… 0.3 mi
  …"); `'private'` → `{ kind: 'space', text: 'Routes are kept in your
  private space.', notEncrypted: SPACE_COPY.notEncrypted }`;
  `'unavailable'` → `{ kind: 'note', text: ROUTES_UNAVAILABLE_NOTE }`
  ("Private spaces aren’t available here, so no route is saved on this
  device."); `'loading'` → `{ kind: 'note', text: IMPORT_WAITING_WORDS }`;
  anything else (null: routes off, a tracker in a space) → null. Every
  surface that offers the private space shows `notEncrypted` beside it
  (12 §7.13 draws the `space` kind with it).
- **`importPrivacyLine(writeState)`**: the note's `text`, followed by a
  space and `notEncrypted` when it has one; null for none.

#### 2.6.3 The row match

- **`rowShape(t, row)`** (private): `{ startedAt: row.value.startedAt ||
  null, date: row.value.date || null, distance: rowReading(t,
  row)?.distance ?? null }` (metres; only the number, so no viewer is
  needed for it).
- **`rowIsWorkout(shape, workout)`** (private; public in Swift): a shape
  with a `startedAt` → `route.sameWorkout(shape, workout)` (starts within
  60 s, both inclusive, and distances within 2 % of the larger, the
  start alone when either distance is missing: 5.1's `sameWorkout`);
  else (a row logged by hand, which asks no start) a `date` equal to the
  workout's AND `sameDistance(shape.distance, workout.distance)` (a hand
  row with no distance never matches). The workout side is `{ startedAt:
  times.startedAt, date: times.date, distance: summary.distance ?? null }`.
- **`holderOf(held, rkey)`** (private): null for no rkey or no `held`;
  `held.get(rkey) ?? null` for a `Map` (02's `heldEntryRkeys`), `held[
  rkey] ?? null` for a plain object. Swift takes 02's `[String: String]`.
- **`nameOf(trackersByUri, uri)`** (private): that tracker's
  `value.name`, trimmed, else `'another tracker'` (not loaded, no name, a
  blank name).

#### 2.6.4 `importCandidates(t, files, { held, rows, trackersByUri, now })`

Not a workout → `{ found: [], problems: [] }`. Else, with `own = t.uri`,
`shapes` = `rows.map(rowShape)` and `ownRkeys` the rows' truthy rkeys:

1. For each file that is a plain object, in order, `name =
   String(file.name || '').trim()`:
   - `file.problem` → `problems.push(fileProblemLine(name, file.problem))`
     (3.4's `WorkoutFile.problemLine`), next file.
   - Else for each workout that is a plain object: `times = w.problem ?
     null : importTimes(w.summary, { now })`; when `w.problem`, no
     `times` or no `w.rkey`, count it under `w.problem || 'no-start'` and
     go on. A `w.rkey` already seen in this call (the same file chosen
     twice) is skipped silently. Else build the item (step 2).
   - After the file's workouts, one `workoutProblemLine(name, code, n)`
     per code counted, in the order each code was first met.
2. The item:
   - `fields = importFields(t, w.summary)`; `fileSport` = the summary's
     sport when `getSport` knows it and it differs from `t.value.sport`
     (the raw stored string); the `reader` is `t` with `value.sport` set
     to `fileSport` (else `t`), so a ride found on Running reads as a
     ride: `figure = rowFigure(reader, { value: { fields } }) || ''`.
     The figure reads what would be STORED (`fields`), so a column the
     tracker has off is missing from it.
   - `holder = holderOf(held, w.rkey)`; `shape = { startedAt:
     times.startedAt, date: times.date, distance: w.summary.distance ??
     null }`. `already` = `'elsewhere'` when `holder` is set and is not
     `own` (with `elsewhereName = nameOf(trackersByUri, holder)`); else
     `'here'` when `holder === own`, or `ownRkeys` has the rkey, or any
     `shapes` entry `rowIsWorkout` the shape; else null.
   - `sportLine = importSportLine(t, w.summary)`; `note` = `` `Already in
     ${elsewhereName}.` `` for elsewhere, else `sportLine`, else
     `'Already here.'` for here, else null. (A ride held here reads "This
     is a ride." with `already: 'here'`.)
   - `day = dayWords(times.date, now)` (05 `TrackerPage.dayWords`:
     "Today", "Yesterday", "Thu 15", "Sat 26 Sep", "Wed 31 Dec 2025", and
     a future day as "Sun 18"); `time = hhmm(times.startedAt)` (04, local
     "08:00").
   - The item, keys in this order: `id` (the rkey), `fileName`, `date`,
     `day`, `time`, `label` (= `day`), `figure`, `note`, `already`,
     `checked` (`!note`), `disabled` (`already === 'elsewhere'`),
     `summary`, `startedAt`, `endedAt`, then `elsewhereName` (elsewhere
     only), then `route` when `isRouteShape(w.route)`: `{ polyline,
     trimmed? (only when the preview's is not undefined), label }`, the
     label `routeLabel(named, { day: routeDayWords(times.date, now),
     distance: rowReading(reader, { value: { fields } }).distanceText })`
     where `named` is the summary's sport when known, else `t` ("Route of
     the ride on Thursday, 25.12 km" on Running; 04's `routeDayWords`
     reads "today", "yesterday", a weekday within the last six days, else
     "26 Sep" or "31 Dec 2025": not the row's "Thu 15").
3. **Order**: a stable sort by `Date.parse(startedAt)` descending (a
   non-finite one last), so two that start together keep file order.
4. **Twins**: for `i` from 1, an item with no `already` whose start and
   distance (`summary.distance`) are `sameWorkout` with ANY earlier item
   (whatever that one's `already`) becomes `already: 'listed'`, `checked:
   false`, and, when it has no note yet, `` `Also in ${twin.fileName
   trimmed || 'another file'}.` ``. The pass only looks up the list: a
   twin listed above one that is already here (the newer of the two
   copies) keeps its tick.
5. **Labels**: an item whose `date` is shared by another found item, and
   whose `time` is not empty, gets `label` = `` `${day}, ${time}` ``.

`problems` are in file order. `now` must be a `Date` (`dayWords` calls
`getFullYear` on it); `importTimes` is called with it too, which only
decides `backfill`, unused here.

#### 2.6.5 `importRows(t, picked)`

Not a workout → `[]`. `rv = fieldPrivacy.routeVisibility(t)` (08: nil in
a space or with routes off). For each plain-object item that is not
`disabled`: `rkey = p.rkey || p.id` (a candidate has `id`, a preview
`rkey`); `times = importTimes(p.summary || { startedAt: p.startedAt,
endedAt: p.endedAt })` with no `now`; skip when `rkey` is not a non-empty
string or `times` is null; `fields = importFields(t, p.summary)`, skip
when empty (so a null summary is skipped); `row = { rkey, startedAt:
times.startedAt, endedAt: times.endedAt, fields }` (`importTimes`
re-prints the start as ISO in UTC and nulls an end before the start);
then the route, from `p.route` when it is a plain object, reduced to `{
polyline, trimmed? }` (the candidate's `label` dropped): `rv ===
'public'` and `isPublicRoute` → that; `rv === 'private'` and
`isRouteShape({ polyline })` → `{ polyline }` only; else none. A private
preview (no `trimmed`) written public gets no route; a public one written
private keeps only its polyline. The rkey is not checked here (`'notatid'`
passes; 02 skips a non-TID as `invalid`). Nor is `p.problem`: a preview
marked `no-figures` whose summary still fills a column the tracker has on
(a heart rate, calories) comes back as a row (5.6.6). The sheet never
hands one in (`importCandidates` lists it as a problem line), so a caller
of the previews form gates on `importProblem` first (2.6.6).

#### 2.6.6 What a HealthKit import must reuse

20 §7.6 writes the row a file import writes, key for key (C-185).
A file's workout reaches the record through the calls below, in this
order; 20's engine makes the same calls with its own inputs, and never a
copy or a re-implementation of any of them:

| Step | The file import (web) | What 20 calls (Swift) | What it decides |
|---|---|---|---|
| 1. The figures | `routeParse.summarise(track, { sport })` | nothing: 20 builds the `WorkoutSummary` (3.4) from the `HKWorkout` in `summarise`'s base units (metres, whole or fractional seconds, bpm, `cadence` with its `cadenceUnit`, kcal), `startedAt` and `endedAt` as `ISOTime.string` (milliseconds, `Z`), `sport` one of the six, `sportNamed: true` | the figures, unrounded |
| 2. Importable at all | `routeParse.importProblem(summary)` in `previewWorkouts`; `importCandidates` turns a problem into a line, never a row | `WorkoutFile.importProblem(summary, cal:)` must be nil | `no-start`: nothing to key it by; `no-figures`: no distance and no moving time, refused even when a heart rate or calories would fill a column (`importRows` alone would write it, 2.6.5) |
| 3. The key | `route.importRkey(sourceIdOf(file, track), summary.startedAt)` in `previewWorkouts` | `WorkoutRoute.importRkey(sourceId, startedAt:cal:)` with `sourceId = "healthkit:" + uuid` (C-208) and step 1's `startedAt` | the rkey; nil (no start, or before 1970) is not imported |
| 4. Where routes go | the hook's `routes`: `writeState === 'unavailable' ? null : routeVisibility(t)` | `WorkoutImport.readerRoutes(tracker, writeState: store.routeWriteState(tracker))` (08 `FieldPrivacy.routeVisibility` inside: nil with routes off or in a space; nil where a private route has nowhere to go) | nil: no route is read at all |
| 5. The route | `route.storedRoute(points, routes)` in `previewWorkouts`, inside the worker | `WorkoutRoute.storedRoute(points, visibility: <step 4>)`, inside the one call that holds the points (20's `HealthSource.route(of:visibility:)`, which returns its `.raw`) | `{ polyline, trimmed: 500 }`, `{ polyline }` or nil; never a point |
| 6. Held already | `heldEntryRkeys` (another tracker's: elsewhere), `rowShape` and `rowIsWorkout` over this tracker's rows, `sameWorkout` against the workouts listed above it | 02 `heldEntryRkeys`; `WorkoutImport.rowShape(row)` and `WorkoutImport.rowIsWorkout(shape, startedAt:date:distance:cal:)` with `ImportTimes`' start and date and the summary's distance; `WorkoutRoute.sameWorkout` between two workouts of one pass | not written, or paired (20's steps 4, 8, 9) |
| 7. The row | `workoutImport.importRows(t, picked)`: `importTimes(summary)` with no `now` (the start re-printed as UTC, an end before the start dropped), `importFields(t, summary)` (empty → skipped), the route kept as step 4's setting says (`isPublicRoute` for public, `{ polyline }` alone for private) | either `WorkoutImport.importRows(tracker, previews: [WorkoutPreview(index: 0, summary:, sourceId:, rkey:, problem: nil, route:)], cal:)`, or its three calls: `WorkoutRoute.importTimes(startedAt:endedAt:nowMs: nil, cal:)`, `Workout.importFields(tracker, summary)`, and the route reduced as `importRows` reduces it | 02's `ImportWorkout` |
| 8. The write | `trackerStore.importWorkouts(t, rows, { now })`: `importTimes(…, { now })` for `date`, `createdAt` and `backfill`, `importCell`, 08 `splitRow`, `auto: true`, the tracker's `visibility`, the outbox | 02 `TrackerStore.importWorkouts(_:_:now:)`, with C-211's `backfill`, `visibility` and `origin` | the entry, its part, the queue |

The two forms of step 7 give the same `ImportWorkout` (5.6.6, a Health
shaped workout: `hk.mjs`). The integers are `importFields`' alone: a
Health workout and a file of the same run store the same cells (20's
`copySummary`, which removes the heart rate first, is 20's own choice,
I-81). Not reused: `importCandidates`, `importSportLine` and the
words (a file sheet's list; 20 picks its tracker by sport), the readers
(`GpxReader`, `FitDecoder`, `WorkoutFile.parse`, `summarise`,
`sourceId`, `previews`, `WorkoutFileReader`) and `WorkoutImportState`.

Two places where 20 §7.6, as written at `ddecb23`'s pass, differs from
this list, for the reconcile: its plan has no step 2 (a Health workout
with no distance and a zero duration but some calories would be copied
where a file's is refused: `importProblem` belongs beside its step 10's
`.noFigures`), and its route reads `tracker.routes.visibility` where the
file import reads step 4's effective value (nil in a space, nil where the
part can't be written): `readerRoutes`. 20's reconcile (2026-12-17) takes
both.

### 2.7 `useWorkoutImport.js`

State: `reads` (the reader's answers, in the order read), `pending` (a
count of files being read), `picks` (`{ [candidateId]: bool }`, the
user's ticks), `importing`, `error` (`''` or a line); refs: `files` (the
`File` handles chosen, kept while the sheet is open), `gen` (a read
generation), `alive`. Derived on every render: `tracker` (the store's
tracker with that uri, else null), `writeState` (02's
`useRouteWriteState`), `sport` (`sportOf`), `routes` = `writeState ===
'unavailable' ? null : routeVisibility(tracker)` (what the reader puts in
each preview), `rows` = the store's `entriesByTracker[uri] || []`,
`trackersByUri`, `held` (02's `heldEntryRkeys()`), and `{ found,
problems }` = `importCandidates(tracker, reads, { held, rows,
trackersByUri, now })` with `now` from `useMinute` (a new minute
re-words "Today" at midnight).

- **`read(list, { replace })`**: nothing for an empty list. `mine =
  replace ? ++gen : gen`; `error = ''`; `pending = replace ? list.length
  : pending + list.length`; `await readWorkoutFiles(list, { sport:
  sport?.id ?? null, routes })` (the fallback's id is null, so an unknown
  sport passes null: the reader's cadence fallback only); then, when the
  hook is still mounted and `mine === gen`: `reads = replace ? res :
  [...reads, ...res]`, `pending = replace ? 0 : max(0, pending -
  list.length)`. A stale answer is dropped.
- **`choose(fileList)`**: the files appended to `files`, then `read(list)`
  (append).
- **Routes changed**: when `routes` differs from the value the files were
  last read for, and files are held, `read(files, { replace: true })`, so
  no preview carries a route for the old setting.
- **`isChecked(c)`** = `!c.disabled && (picks[c.id] ?? c.checked)`;
  `checkedCount` the found items checked; `toggle(id, on)` sets
  `picks[id] = !!on` (a tick outlives a re-read, keyed by rkey).
- **`reading`** = `pending > 0`; `readingCount` = `pending`; `hasFiles`
  = `reads.length > 0 || pending > 0`; `routesShown` = `!!routes`.
- **Busy** (web only): `open && (reading || reads.length > 0 ||
  importing)` marks the sheet's overlay busy so a waiting PWA update never
  reloads over it.
- **`commit()`**: returns at once without a tracker, while importing or
  reading, or while `writeState === 'loading'`. `picked` = the found items
  checked; `input = importRows(tracker, picked)`; none → return.
  `importing = true`, `error = ''`; `res = await importWorkouts(tracker,
  input, { now: new Date() })`; unmounted → stop; `res.routes ===
  'loading'` → stop, the sheet stays and its line says it waits; `res.ok`
  with written rkeys → toast `importedWords(written.length, tracker)` (success,
  2.5 s) and `onClose()`; else `error = IMPORT_NOTHING_WORDS`. A thrown
  error → its message or `IMPORT_NOTHING_WORDS`. `importing = false` at
  the end (when mounted).
- **Unmount**: `alive = false`, `gen++` (an answer in flight is dropped),
  `files = []`.

**A quirk** the port does not keep (C-186): after a replace read
starts, an append read started later shares its generation; if the
replace answers first, `pending` drops to 0 while the append is still
reading (the status hides, Import is enabled), and the append's answer
then lands on top. A read that is dropped as stale never lowers `pending`
either, but a replace has already reset it, so that one is harmless.

**On iOS** the hook is two halves (C-186): the pure state machine
is TrackerKit's `WorkoutImportState` (3.8, tested on Linux), which keeps
one ticket per read in flight, so `pending` is the sum of the current
generation's outstanding tickets; the app's `WorkoutImportViewModel`
(`@Observable @MainActor`) owns the picked bytes (`[WorkoutFileBytes]`,
23's `PickedFiles.read` output, in place of the web's `File` handles),
runs the reader (3.5) in a `Task` per read, reads the store, and calls
`importWorkouts` and `ToastCenter.push`. There is no Web Worker (C-177), no
overlay claim (`findOverlay` is not ported and `setOverlayBusy` is a
no-op: an App Store update never reloads a running app, 11), and
`useMinute` is 13's `MinuteClock`. 02's `importWorkouts` is synchronous
and never throws in Swift, so the thrown-error branch has no
counterpart; a write the store refuses comes back as `ok: false` or no
written rkeys, which reads `IMPORT_NOTHING_WORDS`.

**An account change** (P9.1, D-29; web `2ac5180`). The web reloads into
the other account, so the hook and all it read are gone with the page.
iOS rebinds the same stores in process (03 §2.2a, 02 C-127) and
11's `closeAllOverlays()` (C-197) closes the sheet; the view
model's `close()` cancels the reads in flight and drops the bytes and
previews (12 §1.6, §7.13). Nothing read for one account is written to
the next: the store the view model holds is the same object, rebound,
whose trackers never hold this `trackerUri` (a tracker's URI names the
account that wrote it), so `tracker` is nil and `canCommit` is false;
and `importWorkouts` is synchronous on the main actor, so no commit
straddles the swap. A read that answers after it is stale (`close()`
moved the generation on) and is dropped.

---

## 3. Swift mapping

**As built (2026-12-25).** The code blocks below were written before the
files. Where a name, a type or a parameter differs from the Swift file, the
file is right; the differences the build noted are in this spec's log
("As built", at the end). The behaviour in §1 and §2, as corrected there, is
binding on both.

### 3.1 Files

All under `ios/Packages/TrackerKit/Sources/TrackerKit/`. Foundation only.
One folder, `Util/Workouts/`, for this spec's pure files and the second
pass's (`workout.js`, `workoutImport.js`); basenames are unique in
TrackerKit (00 §4.1 has none of these; `WorkoutRoute` avoids 23's `Route`
navigation enum and HealthKit's `HKWorkoutRoute`).

| Path | Ports | Main types |
|---|---|---|
| `Util/Workouts/WorkoutRoute.swift` | `route.js` | `GeoPoint`, `RouteTimed`, `RouteBounds`, `RouteProjection`, `ImportTimes`, `WorkoutRoute` |
| `Util/Workouts/GpxReader.swift` | `routeParse.js`: `parseGpx`, the tokenizer, entities, `attrOf`, `numOf`, `timeOf` | `GpxReader` |
| `Util/Workouts/FitDecoder.swift` | `routeParse.js`: `parseFit`, `fitCrc`, `readField`, the messages, `fitWorkouts` | `FitDecoder`, `FitFileId`, `FitActivity`, `FitLap` |
| `Util/Workouts/WorkoutFile.swift` | `routeParse.js`: `FILE_PROBLEMS`, `fileProblemLine`, `parseWorkoutFile`, `sportFromFit`, `summarise`, `importProblem`, `sourceIdOf`, `previewWorkouts`; the worker's `previewFile` | `FileProblem`, `WorkoutFileFormat`, `SourceValue`, `TrackPoint`, `WorkoutTotals`, `ParsedWorkout`, `ParsedWorkoutFile`, `CadenceUnit`, `WorkoutSummary`, `ImportProblem`, `WorkoutPreview`, `WorkoutFileInput`, `WorkoutFile` |
| `Services/WorkoutFileReader.swift` | `routeFiles.js` (`sniffFormat`, `readWorkoutFiles`) | `WorkoutFileBytes`, `WorkoutFileResult`, `WorkoutFileReader` |
| `Util/Workouts/Workout.swift` | `workout.js` (every export) | `WorkoutKey`, `WorkoutFigureKind`, `WorkoutSubject`, `Workout` (with `Workout.Sport`, `PaceDistance`, `PerSystem`, `KnownField`, `RowReading`, `ReadingOther`, `Bests`, `Longest`, `Fastest`) |
| `Util/Workouts/WorkoutImport.swift` | `workoutImport.js` (every export; `rowShape` and `rowIsWorkout` made public) | `ImportAlready`, `ImportCandidate`, `ImportCandidates`, `ImportPrivacyNote`, `ImportRowShape`, `WorkoutImport` |
| `Util/Workouts/WorkoutImportState.swift` | `useWorkoutImport.js`: its state and rules, no React, store or files | `WorkoutImportState` |

And one app-target file (C-186; owner 09, drawn by 12 §7.13):

| Path (app target `Tracker/`) | Ports | Main types |
|---|---|---|
| `Screens/Tracker/Workout/WorkoutImportViewModel.swift` | `useWorkoutImport.js`: the picked bytes, the reads, the store's reads and the commit | `WorkoutImportViewModel` (12's `WorkoutImportModel`, renamed by C-25) |

**Dependency rules.** (1) The web's chunk split (fact 13 of 0.1): only
`WorkoutFile.swift` and `WorkoutFileReader.swift` call `GpxReader` and
`FitDecoder`; everything outside the import calls `WorkoutRoute` only.
(2) `workout.js`'s import rule: `Workout.swift` uses only 01's
`toStored`/`fromStored`, 04's `JSFormat.formatNum` and `DurationText`,
07's `Units` and `Figures`, 01's and 3.4's plain types (`SportID`,
`FormEntryMode`, `RouteVisibility`, `JSONValue`, `CadenceUnit`,
`WorkoutSummary`) and 06's `JSText.trim`; it never calls 07's
`TrackerMetrics`, 04's `DatasetSchema`, 05's `TrackerDraft`, `TrackerForm`,
`OnboardingPresets` or 08's `Areas`, which build on it, and 07's `Units`
never calls it. (3) `WorkoutImport.swift` may call `Workout`,
`WorkoutRoute`, `WorkoutFile.problemLine`, 04's `Dates`, 05's
`TrackerPage.dayWords` and `TrackerForm` words, 08's
`FieldPrivacy.routeVisibility` and 01's `SpaceCopy`, never the store.
(4) `WorkoutImportState.swift` holds no bytes, no store and no clock.

Types this spec takes from others: 01 `RouteValue` (built as `RouteValue(raw:
["polyline": .string(p), "trimmed": .int(500)])`), `RouteVisibility`,
`SportID`, `FormEntryMode`, `JSONValue`, `JSONObject`, `TID.from(micros:clockId:)`, `ISOTime`, `JSDate`
(with `JSDate.parseMs`, `JSDate.Forms` and `ISOTime.string(ms:)`:
C-115, C-116),
`jsNumber`, `Array.stableSorted(by:)`, `toStored`, `fromStored`,
`SpaceCopy`, `UnitSystem`, `MeasureUnit`, `MeasureDimension` (01 declares
the three, 07 extends them); 00 §3.10 `jsRound`, `jsNumberString`,
`jsToFixed`, `JSCalendar`; 00 §3.3 `RepoRecord` (`TrackerRef`, `EntryRef`); 06
`JSText`; 07 `Units`, `Figures`, `SportUnits`, `UnitsViewer`,
`FigureHolder`, `FigureOpts`, `FieldRef`; 04 `Dates`, `DurationText`,
`JSFormat`; 02 `ImportWorkout`, `ImportResult`, `ImportRoutes`,
`RouteWriteState`.

Tests: `Tests/TrackerKitTests/Util/Workouts/{WorkoutRouteTests,
GpxReaderTests, FitDecoderTests, WorkoutFileTests, WorkoutTests,
WorkoutImportTests, WorkoutImportStateTests}.swift` and
`Tests/TrackerKitTests/Services/WorkoutFileReaderTests.swift`, with section
5's vectors and the fixtures of C-178 under
`Tests/TrackerKitTests/Fixtures/WorkoutFiles/`. The app's view model has
no unit test of its own: its rules are `WorkoutImportState`'s, and 12's
harness shots cover the sheet.

### 3.2 `WorkoutRoute` (`route.js`)

```swift
/// A position and its time: route.js's point (only lat, lon and t are ever read).
public struct GeoPoint: Sendable, Hashable, RouteTimed {
    public var lat: Double
    public var lon: Double
    public var t: Double?          // epoch ms
    public init(lat: Double, lon: Double, t: Double? = nil)
}
/// inTimeOrder's input: GeoPoint and 09's TrackPoint.
public protocol RouteTimed { var t: Double? { get } }

public struct RouteBounds: Sendable, Hashable { public var minLat, maxLat, minLon, maxLon: Double }
public struct RouteProjection: Sendable, Hashable {
    public struct Point: Sendable, Hashable { public var x, y: Double }
    public struct Box: Sendable, Hashable { public var x, y, width, height: Double }
    public var d: String           // "M99.7 100L87.8 53.7L0.3 0" (jsNumberString)
    public var points: [Point]     // C-188: the points d prints, in order (rounded, a repeat left out); Swift only
    public var start, end: Point
    public var box: Box
    public var width, height: Double
    public var viewBox: String     // "0 0 100 100"
}
public struct ImportTimes: Sendable, Hashable {
    public var date: String        // the local day of startedAt
    public var startedAt: String   // ISO, re-printed
    public var endedAt: String?
    public var createdAt: String   // = startedAt
    public var backfill: Bool
}

public enum WorkoutRoute {
    // 1.1's constants, as Int or Double by use:
    public static let trimMetres = 500, trimMargin = 5, jitterMetres = 5.0
    public static let spikeSpeed = 30.0, spikeMetres = 200.0, spikeFactor = 20.0, spikeGap = 300.0
    public static let endPoints = 10, endSeconds = 30.0, spikeShare = 0.1
    public static let maxPoints = 500, maxChars = 7200, lexiconPoints = 600, precision = 5
    public static let ogMaxChars = 600, ogExtraTrim = 25.0
    public static let importBackfillMs = 172_800_000.0
    public static let importAccept = ".gpx,.fit,application/gpx+xml,application/vnd.ant.fit"
    public static let sameWorkoutSeconds = 60.0, sameWorkoutRatio = 0.02

    public static func positions(_ points: [GeoPoint]) -> [GeoPoint]                  // valid positions only
    public static func positions(_ points: [TrackPoint]) -> [GeoPoint]                // drops nil and invalid, keeps t
    public static func inTimeOrder<P: RouteTimed>(_ points: [P]) -> [P]
    public static func haversine(_ a: GeoPoint, _ b: GeoPoint) -> Double
    public static func pathDistance(_ points: [GeoPoint]) -> Double
    public static func simplify(_ points: [GeoPoint], maxPoints: Int = 500, tolerance: Double = 1) -> [GeoPoint]
    public static func trimEnds(_ points: [GeoPoint], metres: Double = 500, jitter: Double = 0) -> [GeoPoint]
    public static func encodePolyline(_ points: [GeoPoint], precision: Int = 5) -> String
    public static func decodePolyline(_ s: String?, precision: Int = 5) -> [GeoPoint]   // [] when malformed
    public static func isRouteShape(_ raw: JSONValue?) -> Bool
    public static func isRouteShape(_ route: RouteValue?) -> Bool                     // over route.raw
    public static func isPublicRoute(_ route: RouteValue?) -> Bool
    public static func despike(_ points: [GeoPoint]) -> [GeoPoint]
    public static func clearOfEnds(_ points: [GeoPoint], ends: [GeoPoint], metres: Double = 500) -> [GeoPoint]
    public static func storedRoute(_ points: [GeoPoint], visibility: RouteVisibility?) -> RouteValue?
    public static func storedRoute(_ points: [TrackPoint], visibility: RouteVisibility?) -> RouteValue?
    public static func coarseRoute(_ polyline: String?, maxPoints: Int = 80, precision: Int = 4, maxChars: Int = 600) -> String?
    public static func routeBounds(_ points: [GeoPoint]) -> RouteBounds?
    public static func routeBounds(polyline: String, precision: Int = 5) -> RouteBounds?
    public static func projectRoute(_ points: [GeoPoint], width: Double = 100, height: Double = 100,
                                    pad: Double = 0, decimals: Int = 1) -> RouteProjection?
    public static func projectRoute(polyline: String, width: Double = 100, height: Double = 100,
                                    pad: Double = 0, precision: Int = 5, decimals: Int = 1) -> RouteProjection?
    public static func hash32(_ s: String?) -> UInt32
    public static func importRkey(_ sourceId: String?, startedAtMs: Double?) -> String?
    public static func importRkey(_ sourceId: String?, startedAt: String?, cal: JSCalendar) -> String?
    public static func sameDistance(_ a: Double?, _ b: Double?, ratio: Double = 0.02) -> Bool
    public static func sameWorkout(startedAtA: String?, distanceA: Double?, startedAtB: String?, distanceB: Double?,
                                   seconds: Double = 60, ratio: Double = 0.02, cal: JSCalendar) -> Bool
    public static func importTimes(startedAt: String?, endedAt: String?, nowMs: Double?, cal: JSCalendar) -> ImportTimes?

    // JS Math.max and Math.min of two numbers: Swift internal (no modifier), never private.
    static func jsMax(_ a: Double, _ b: Double) -> Double   // NaN when either is; +0 over -0
    static func jsMin(_ a: Double, _ b: Double) -> Double   // NaN when either is; -0 over +0
}
```

Porting notes:

- **`jsMax` and `jsMin`** are Swift `internal`, never `private`: this
  enum's `trimEnds`, `despike`, `projectRoute` and `sameDistance` use
  them, this spec's `Workout` reads `jsMax` (`countWords`), and 04's
  `Analytics` reads both (04 §4, step 7). They are `Math.max(a, b)` and
  `Math.min(a, b)`: NaN when either is NaN, and on two zeros `jsMax`
  gives `+0` and `jsMin` `-0`. Swift's `max` and `min` follow the
  argument order in both cases (`max(1, .nan)` is 1, `max(0, -0.0)` is
  `-0`; checked with Swift 6.4.1 on Linux).
- **The pair form** `[lat, lon]` of `positions` has no Swift caller (only
  the web's galleries and the bench pass pairs); callers build `GeoPoint`s.
- **`maxPoints`**: Swift takes an `Int`; `0` means 500 (`Number(0) ||
  500`), a negative means 2. `coarseRoute`'s `maxPoints` has no `||`, so
  0 there means 2.
- **The codec** iterates `s.utf16` (the JS `charCodeAt`) and keeps the
  running sums as `Double`, as the JS does (exact below 2^53; `Int64`
  would trap on a NaN, an infinity or a value past it, which a
  `precision` of 19 or more, or a large one on a longitude, reaches), with
  the JS's 2^35 guard on a decode, and divides by `pow(10, precision)`
  only to print a position. The encoder is `jsRound(p.lat * f)`, and
  `encodeSigned` uses `z.truncatingRemainder(dividingBy: 32)` and `(z /
  32).rounded(.down)`, writing nothing for a delta that is not finite
  (only from a `precision` of 309 or more, where the JS loops forever on
  ±Infinity or writes U+0000 for NaN). Built at K2.1b: the codec matched
  the JS on 340 encodes and 819 decodes. V8's runtime `10 ** p` is not
  always the nearest double past p 22 (26, 29, 34, …) and at some
  negative p (`10 ** -5` is 0.000009999999999999999); Foundation's `pow`
  on Linux is the nearest at every p from −323 to 308 but 23 (an exact
  tie, which it breaks away from even) and 210. So at a precision past
  22 an encode's integers and a decode's last bit can differ, and below
  0 only a decode's last bit can (where V8 is off there, from −4 down,
  an encode rounds every position to 0); no caller uses a precision
  other than 5 (4 for the coarse line), where both agree.
- **`inTimeOrder`** is `stableSorted(by: { $0.t! < $1.t! })` after the
  every-point-timed check; the check needs a finite `t` on every point.
- **`storedRoute`** builds `RouteValue(raw:)` with `polyline` first and
  `trimmed: 500` (a JSON integer) only for Public. It takes
  `RouteVisibility?` (nil = off); a caller holding a raw string uses
  `RouteVisibility(rawValue:)`, so `"Public"` is off, as on the web.
- **The trim's `endMarks`** may be an array with duplicates (2.1.7).
- **`RouteProjection.points`** (10's C-188) has no JS counterpart:
  it is the list of rounded `(x, y)` that 2.1.10's `d` writes, in the
  same order and with the same skip, so `d` is exactly those points as
  `M` and `L` commands (`d` stays for parity tests). 10's `RouteLine` and
  23 §6.19's `RoutePath` draw `points`; nothing parses `d`.
- **`importRkey` and `importTimes` work in epoch milliseconds as `Double`**
  (C-181): `startedAtMs` integral or not (`trunc` before ×1000);
  the string overloads parse with 01's `JSDate.parseMs` into milliseconds
  and print with `ISOTime.string(ms:)` (C-115). `importTimes.date` is
  `cal.dayKey(_:)` (00 §3.10) of the instant (a whole second at
  midnight, so the `Date` it goes through is exact there). A `Date` caller
  (20's `HKWorkout.startDate`) prints it once with 01's
  `ISOTime.string(_:)`, the string the record carries, and passes that
  string, as 20 §7.6 does; never `(date.timeIntervalSince1970 *
  1000).rounded(.towardZero)` by hand: for a `Date` built from a whole
  millisecond, that is one short for 8,742 of 200,001 instants from 1970
  to 2100, where `ISOTime.string(_:)` (04's `JSEpoch.ms` inside) printed
  Node's string for all of them (the reconcile's probe against the built
  K1.1; section 5.1.11).
- **`sameWorkout`** takes the four values the JS reads, not a struct.

### 3.3 `GpxReader`, `FitDecoder` and the parse types

```swift
public enum FileProblem: String, Sendable, Hashable, CaseIterable, Error {
    case unknown, damaged, empty
    case tooBig = "too-big"                  // never produced on iOS (C-177)
    public var words: String                 // 2.2.1, verbatim
}
public enum WorkoutFileFormat: String, Sendable, Hashable { case gpx, fit }
/// A field as a file holds it: a FIT number, or a string (a FIT string field, a GPX type).
public enum SourceValue: Sendable, Hashable {
    case number(Double), text(String)
    public var jsString: String              // number via jsNumberString (sourceIdOf's join)
}
public struct TrackPoint: Sendable, Hashable, RouteTimed {
    public var lat: Double?, lon: Double?    // nil: a FIT record with no position (GPX points always have one)
    public var ele: Double?, t: Double?      // metres; epoch ms
    public var hr: Double?, cad: Double?     // as the file holds them (GPX keeps hr 0 and cad -3)
    public var dist: Double?                 // FIT record distance, metres
    public var speed: Double?                // FIT only, m/s
    public var seg: Int                      // GPX trkseg index; 0 for FIT
}
public struct WorkoutTotals: Sendable, Hashable {   // a FIT session's
    public var distance, elapsed, timer, moving: Double?
    public var ascent: SourceValue?
    public var hr, hrMax, cadence: Double?
    public var calories: SourceValue?
}
public struct FitLap: Sendable, Hashable { public var start, ts, elapsed, timer, distance: Double? }
public struct FitFileId: Sendable, Hashable {
    public var type, manufacturer, product, serialNumber: SourceValue?
    public var timeCreated: String?
}
public struct FitActivity: Sendable, Hashable { public var timestamp: String?; public var timer: Double?; public var sessions: SourceValue? }
public struct ParsedWorkout: Sendable, Hashable {
    public var sport: SportID?
    public var sourceSport: SourceValue?     // FIT code, or the GPX type text (digits kept)
    public var subSport: SourceValue?        // FIT only
    public var name: String?                 // a GPX trk or rte name: may name a place, never written
    public var startedAt, endedAt: String?
    public var points: [TrackPoint]
    public var totals: WorkoutTotals?        // FIT sessions only
    public var laps: [FitLap]
}
public struct ParsedWorkoutFile: Sendable, Hashable {
    public var format: WorkoutFileFormat
    public var name: String?                 // GPX metadata name; never written
    public var time: String?
    public var fileId: FitFileId?            // FIT only
    public var activity: FitActivity?        // FIT only
    public var workouts: [ParsedWorkout]
}

public enum GpxReader {
    public static func parse(_ text: String, cal: JSCalendar) throws(FileProblem) -> ParsedWorkoutFile
}
public enum FitDecoder {
    public static let epoch = 631_065_600.0
    public static func parse(_ bytes: Data, cal: JSCalendar) throws(FileProblem) -> ParsedWorkoutFile
    static func crc(_ bytes: UnsafeRawBufferPointer, _ range: Range<Int>) -> UInt16   // internal, tested
}
```

Porting notes:

- **No traps.** `FitDecoder` reads inside one `bytes.withUnsafeBytes`
  with 0-based offsets (never `data[i]`, whose index starts at
  `startIndex` for a slice), every read behind `need(n)` or the header
  checks. Multi-byte reads assemble bytes by hand in the definition's
  order; `Float32(bitPattern:)` and `Float64(bitPattern:)` for floats.
- **`GpxReader`** scans `text.utf8` (made contiguous with
  `withUTF8`); values are `String(decoding:)` of the byte ranges. It
  allocates per point, not per byte, so 50,000 points read in one pass.
- **`cal`** is only for `timeOf`'s local-time forms (`JSDate.parseMs(t,
  cal:, forms: .gpx)`, C-116); the file's time and the points' are
  epoch ms.
- **Typed throws** carry the problem code; the reader never throws
  anything else. The one error the JS throws without a code, `iso`'s
  `RangeError` for a float time outside ±8.64e15 ms (2.2.6, "ISO and the
  Date range"), which the worker answers `damaged`, is `.damaged` here:
  `FitDecoder` prints exactly the times the JS passes to `iso` (the
  file_id's `time_created`, the activity's `timestamp`, each workout's
  `startedAt` and `endedAt`; never a lap's times, a point's `t` or a
  timed session's `timestamp`, which stay milliseconds) with
  C-181's `ISOTime.string(ms:)`, which is nil outside the range,
  and throws `.damaged` on nil. Printing more would refuse files the web
  reads (5.2.4's lap row). Inside the range it prints JS's extended years
  (`+011496-08-14T05:20:00.000Z`, `-001143-12-04T21:13:20.000Z`), so a
  summary and a FIT source id built from such a time match the web's.
- **`lastTs`** (2.2.5) is a `Double?`, and `low` is
  `lastTs.truncatingRemainder(dividingBy: 32)` (JS `%`), never an integer
  conversion: 5.2.4's fractional row tells them apart.
- `FitDecoder.parse` of fewer than 12 bytes throws `.unknown` (a string
  input, which the JS also refuses, has no Swift spelling).

### 3.4 `WorkoutFile` (the rest of `routeParse.js`, and the worker's `previewFile`)

```swift
public enum CadenceUnit: String, Sendable, Hashable { case spm, rpm }
public enum ImportProblem: String, Sendable, Hashable { case noStart = "no-start", noFigures = "no-figures" }

public struct WorkoutSummary: Sendable, Hashable {   // SUMMARY_KEYS, in order
    public var sport: SportID?
    public var sportNamed: Bool
    public var startedAt, endedAt: String?
    public var distance, moving, elevation, hr, hrMax, cadence: Double?
    public var cadenceUnit: CadenceUnit?
    public var calories: Double?
    public var points: Int
}
/// What crosses back from the reader: never a point, a point's time, a heart rate sample or a name.
public struct WorkoutPreview: Sendable, Hashable {
    public var index: Int
    public var summary: WorkoutSummary
    public var sourceId: String?
    public var rkey: String?
    public var problem: ImportProblem?
    public var route: RouteValue?            // { polyline, trimmed? } only
}

public enum WorkoutFile {
    public static func problemLine(name: String?, problem: FileProblem?) -> String     // fileProblemLine
    public static func parse(bytes: Data, cal: JSCalendar) throws(FileProblem) -> ParsedWorkoutFile
    public static func parse(text: String, cal: JSCalendar) throws(FileProblem) -> ParsedWorkoutFile
    public static func sportFromFit(_ code: SourceValue?) -> SportID?
    public static func summarise(_ track: ParsedWorkout, sport: SportID? = nil) -> WorkoutSummary
    public static func importProblem(_ s: WorkoutSummary, cal: JSCalendar) -> ImportProblem?
    public static func sourceId(_ file: ParsedWorkoutFile, workout: ParsedWorkout? = nil) -> String?
    public static func previews(_ file: ParsedWorkoutFile, sport: SportID?, routes: RouteVisibility?,
                                cal: JSCalendar) -> [WorkoutPreview]
    /// The worker's previewFile: never throws, a problem instead.
    public static func previewFile(_ input: WorkoutFileInput, sport: SportID?, routes: RouteVisibility?,
                                   cal: JSCalendar) -> Result<[WorkoutPreview], FileProblem>
}
public enum WorkoutFileInput: Sendable { case text(String), bytes(Data) }
```

- `fileProblemLine`'s `code` may be any value on the web (anything but
  one of the four own keys reads as `unknown` since #175); Swift's
  `FileProblem?` nil reads as `unknown`.
- `sportFromFit` reads own keys only (C-179), as the web does since #175. The number form takes a
  `SourceValue.number`; 1.5 and `NaN` are nil.
- `summarise` reads `ascent` and `calories` only when `.number` (a string
  is treated as absent, as `isNum` does).
- `previews` = `previewWorkouts` with `pickSummary` and `pickRoute`
  folded into the types: there is no wider preview to reduce.
- A track's `sport` in the JS is `track.sport || null`, a string;
  `SportID?` holds the same six values.

### 3.5 `WorkoutFileReader` (`routeFiles.js` and the worker)

```swift
/// A picked file read whole (23 §6.18's PickedFile, renamed: For 00). nil bytes: it couldn't be read.
public struct WorkoutFileBytes: Sendable {
    public let name: String
    public let bytes: Data?
    public init(name: String, bytes: Data?)
}
public struct WorkoutFileResult: Sendable, Hashable {
    public enum Outcome: Sendable, Hashable { case workouts([WorkoutPreview]), problem(FileProblem) }
    public var name: String
    public var outcome: Outcome
}
public enum WorkoutFileReader {
    public static let headBytes = 64
    public static func sniffFormat(_ head: some Collection<UInt8>, name: String) -> WorkoutFileFormat?
    /// readWorkoutFiles: off the main actor, one file at a time, in the order given.
    @concurrent public static func read(_ files: [WorkoutFileBytes], sport: SportID?, routes: RouteVisibility?,
                                        cal: JSCalendar,
                                        onFile: (@MainActor @Sendable (Int, WorkoutFileResult) -> Void)? = nil)
        async -> [WorkoutFileResult]
}
```

- **What replaces the worker** (C-177): `read` is `@concurrent` (00
  §6.1: CPU-heavy work), so it runs on the global executor whoever calls
  it; the app reads the bytes first (23's `PickedFiles.read`, also
  `@concurrent`, under each file's security scope) and hands them over.
  No ping, no transfer, no fallback, no size cap. `Task.isCancelled` is
  checked before each file (the sheet closed): the files read so far come
  back.
- **Per file**, as the web's: `bytes == nil` → `damaged` (the head read
  failed); empty → `empty`; `sniffFormat(bytes.prefix(64), name:)` nil →
  `unknown` (`sniffFormat` reads byte offsets, so it walks the
  collection or copies it into an `Array`: a `Data` slice keeps its
  parent's indices); `.fit` → `previewFile(.bytes)`; `.gpx` → `previewFile(.text(
  String(decoding: bytes, as: UTF8.self) minus a leading U+FEFF))`.
- **Privacy**: `ParsedWorkoutFile` and every `TrackPoint` are locals of
  `previewFile`; the function returns before `read` resumes the caller,
  so the full track is freed with the call. Nothing is logged but counts
  (00 §3.11). The view model (3.8) holds `WorkoutFileResult`s only while
  the sheet is open.
- **The file picker** (UTTypes for `.gpx` and `.fit`, the security scope,
  reading whole without mapping) is 23 §6.18's and 12 §7.13's; TrackerKit
  never sees a URL.

### 3.6 `Workout` (`workout.js`)

```swift
/// WORKOUT_KEYS, in order (= allCases).
public enum WorkoutKey: String, Sendable, Hashable, CaseIterable, Codable {
    case distance, moving, elevation, hr, hrMax, cadence, calories
}
public enum WorkoutFigureKind: String, Sendable, Hashable { case pace, speed }

/// workout.js's `t`: the object modeHolder reads, and the top-level substrate isWorkout checks (C-183).
public struct WorkoutSubject: Sendable, Hashable {
    public var substrate: String?     // t.substrate ("" = unsaid); a store record's from its collection
    public var uri: String?
    public var did: String?
    public var holder: JSONObject     // modeHolder(t): entryMode, sport, fields, routes live here
    public init(substrate: String? = nil, uri: String? = nil, did: String? = nil, holder: JSONObject)
    public init(_ record: TrackerRef)                // substrate: record.substrate?.rawValue, uri, holder: record.value
    public init(jsObject o: JSONObject)              // modeHolder's rule (2.5.1); substrate: a string as it is, a truthy non-string a value neither "" nor "dataset", a falsy one nil
    /// workoutImport's `reader`: the same subject with holder["sport"] = sport.
    public func readingSport(_ sport: String) -> WorkoutSubject
}

public enum Workout {
    public struct PaceDistance: Sendable, Hashable { public let unit: MeasureUnit; public let count: Int }
    public struct PerSystem<T: Sendable & Hashable>: Sendable, Hashable {
        public let metric: T, imperial: T
        public subscript(_ s: UnitSystem) -> T { get }
    }
    /// A SPORTS entry or WORKOUT_FALLBACK (id nil). The stored value is 01's SportID.
    public struct Sport: Sendable, Hashable {
        public let id: SportID?
        public let label, name, noun, plural: String
        public let past: String?
        public let question, none: String
        public let figure: WorkoutFigureKind
        public let paceDistance: PerSystem<PaceDistance>
        public let distanceDisplay: SportUnits            // 07; equals Units.sportDistanceUnits for swim and row
        public let cadenceUnit: CadenceUnit?              // 3.4
        public let defaultColumns: [WorkoutKey]
        public let weekly: PerSystem<Double>              // in distanceDisplay's unit
        public var known: Bool { id != nil }
    }
    /// A WORKOUT_FIELDS entry (not 01's FieldDef, the #field lens). `record` is the #field object workoutField writes.
    public struct KnownField: Sendable, Hashable {
        public let key: WorkoutKey, label: String, type: FieldType     // 01 FieldType: .number, .duration
        public let dimension: MeasureDimension?, unit: String?, scale: Int
        public var record: JSONObject { get }                          // { key, label, type, dimension?, unit, scale }
    }

    public static let entryModes: [FormEntryMode]                // ENTRY_MODES
    public static let keys: [WorkoutKey]                         // WORKOUT_KEYS
    public static let sports: [Sport]                            // SPORTS, picker order
    public static let sportIds: [String]                         // SPORT_IDS (02's name)
    public static let fallback: Sport                            // WORKOUT_FALLBACK
    public static let fields: [KnownField]                       // WORKOUT_FIELDS (cadence: unit nil)
    public static let maxMoving = 359_999                        // MAX_MOVING
    public static let routeVisibilities: [RouteVisibility]       // ROUTE_VISIBILITIES

    // The vocabulary (2.5.1)
    public static func isSport(_ id: String?) -> Bool
    public static func getSport(_ id: String?) -> Sport?
    public static func sportEntry(_ id: String?) -> Sport        // getSport ?? fallback
    public static func sportEntry(of t: WorkoutSubject?) -> Sport  // sportOf ?? fallback
    public static func isWorkout(_ t: WorkoutSubject?) -> Bool
    public static func sportOf(_ t: WorkoutSubject?) -> Sport?
    public static func storedSportOf(_ t: WorkoutSubject?) -> String?
    public static func countWords(_ n: Double?, _ sport: Sport, locale: Locale) -> String     // "20.000 swims" for a German reader, as the web

    // The columns (2.5.2)
    public static func isWorkoutKey(_ key: String?) -> Bool
    public static func columnsOffered(_ sport: Sport) -> [WorkoutKey]
    public static func workoutField(_ key: String?, _ sport: Sport) -> JSONObject?
    public static func workoutColumns(_ sport: Sport, keys: [String]? = nil) -> [JSONObject]
    public static func orderedColumns(_ t: WorkoutSubject?) -> [JSONObject]
    public static func isMovingField(_ t: WorkoutSubject?, _ field: JSONObject?) -> Bool

    // Moving time (2.5.3)
    public static func timeUnitSeconds(_ word: String?) -> Int?
    public static func movingUnitSeconds(_ column: JSONObject?) -> Int
    public static func parseMoving(_ text: String?) -> Int?
    public static func movingText(_ seconds: Double?) -> String          // DurationText.clockText

    // Pace and speed (2.5.4)
    public static func paceDistance(_ sport: Sport, system: UnitSystem) -> PaceDistance     // paceDistanceFor
    public static func paceUnitText(_ sport: Sport, system: UnitSystem) -> String
    public static func paceOf(seconds: Double?, metres: Double?, sport: Sport = fallback,
                              system: UnitSystem, bare: Bool = false) -> String
    public static func speedOf(seconds: Double?, metres: Double?, system: UnitSystem, bare: Bool = false,
                               trim: Bool = false, locale: Locale = Units.enUS) -> String

    // Reading a row (2.5.5)
    public struct ReadingOther: Sendable, Hashable { public let key: WorkoutKey; public let label: String; public let text: String }
    public struct RowReading: Sendable, Hashable {
        public let distance: Double?          // metres
        public let moving: Double?            // seconds
        public let figure: WorkoutFigureKind?
        public let distanceText, movingText, figureText: String
        public let others: [ReadingOther]
        public let text: String               // rowFigure's line
    }
    public struct Longest: Sendable, Hashable { public let metres: Double; public let text: String; public let date: String?; public let entry: EntryRef? }
    public struct Fastest: Sendable, Hashable { public let figure: WorkoutFigureKind; public let text: String; public let date: String?; public let entry: EntryRef? }
    public struct Bests: Sendable, Hashable { public let longest: Longest?; public let fastest: Fastest? }
    /// `fields`: a row's #fieldValue items (fieldsOfRow's three shapes reduce to this array).
    public static func rowReading(_ t: WorkoutSubject?, fields: [JSONValue], system: UnitSystem? = nil,
                                  owner: Bool? = nil, viewer: UnitsViewer) -> RowReading?
    public static func rowReading(_ t: WorkoutSubject?, _ row: EntryRef, system: UnitSystem? = nil,
                                  owner: Bool? = nil, viewer: UnitsViewer) -> RowReading?
    public static func rowFigure(_ t: WorkoutSubject?, fields: [JSONValue], system: UnitSystem? = nil,
                                 owner: Bool? = nil, locale: Locale, viewer: UnitsViewer) -> String?
    public static func rowFigure(_ t: WorkoutSubject?, _ row: EntryRef, system: UnitSystem? = nil,
                                 owner: Bool? = nil, locale: Locale, viewer: UnitsViewer) -> String?
    /// rowReading's `distance` alone (metres; no viewer): what rowShape reads.
    public static func rowDistance(fields: [JSONValue]) -> Double?
    public static func workoutBests(_ t: WorkoutSubject?, _ entries: [EntryRef], system: UnitSystem? = nil,
                                    owner: Bool? = nil, viewer: UnitsViewer) -> Bests?

    // Metrics and the weekly goal (2.5.6): record shapes, fresh each call
    public static func defaultMetrics(_ sport: Sport) -> [JSONObject]
    public static func metricsForSport(_ metrics: [JSONValue], from: Sport, to: Sport) -> [JSONValue]
    public static func weeklyDistanceGoal(_ sport: Sport, system: UnitSystem) -> JSONObject

    // Routes and imports (2.5.7)
    public static func routesOf(_ t: WorkoutSubject?) -> RouteVisibility?
    public static func cleanRoutes(substrate: String?, _ record: JSONObject, inSpace: Bool = false) -> JSONObject
    public static func importSportLine(_ t: WorkoutSubject?, _ summary: WorkoutSummary?) -> String?
    public static func routeLabel(_ sport: Sport, day: String? = nil, distance: String? = nil) -> String
    /// #fieldValue items `{ key, value: .int }`, in WORKOUT_KEYS order: 02's ImportWorkout.fields (C-184).
    public static func importFields(_ t: WorkoutSubject?, _ summary: WorkoutSummary?) -> [JSONValue]
}
```

Porting notes:

- **`WorkoutSubject`** (C-183) is the one input for a tracker,
  because the JS takes three shapes (fact 3). `init(_ record:)` serves
  every store caller; 05's drafts build `WorkoutSubject(substrate:
  draft.substrate, holder: draft.config)` (or `init(jsObject:)` over the
  draft's JSON); a feed item's holder (06) is
  `WorkoutSubject(item.holderRecord)` (06 3.4's `TrackerRef`, which keeps
  the `uri` the owner's pin reads, as `holderOf`/`itemTracker` do). Each
  function also has a `TrackerRef?` overload that wraps it
  (`isWorkout(_ t: TrackerRef?)`, …), so store code never builds one by
  hand. `init(jsObject:)` keeps the JS edge cases: `config.entryMode:
  null` present → `config`; a `value` that is an array or null → `o`;
  and `isWorkout`'s `t.substrate && t.substrate !== 'dataset'`, so the
  substrate is a string as it is, a truthy non-string a value that is
  neither `""` nor `"dataset"` (its `jsString`, or `"[object Array]"`
  where that would read `""` or `"dataset"`: the JS's `!==` never
  matches one, so `5`, `["dataset"]`, `[]` and `{}` are not workouts),
  and a falsy one (`0`, `false`, `null`) nil. Built at K2.1b
  (`WorkoutTests.isWorkoutOverSubjects`).
- **`sportEntry`**: Swift resolves a sport once, at the call site, and
  every words function takes a `Sport` (C-183). JS calls with a
  string become `Workout.sportEntry("ride")`, with a tracker
  `sportEntry(of:)`; a JS call with null is `Workout.fallback`. The
  results are the JS's: `paceDistanceFor`'s "no sport → `paceUnit(sys)`"
  equals the fallback's km and mi.
- **`countWords`** takes `Double?` (`nil`, NaN → 0, then `jsRound`, then
  `max(0, …)`), printed with 04 `JSFormat.formatNum(_, locale:)`, the reader's.
  A string count is the caller's `jsNumber`.
- **`workoutField`** and `workoutColumns` return record-shape
  `JSONObject`s (`key`, `label`, `type`, `dimension` when set, `unit`,
  `scale` as `.int`); `KnownField.record` builds the same (named so as not to shadow 01's
  `FieldDef` inside `Workout`). `orderedColumns`
  keeps each column's object as stored (not re-built).
- **Systems.** The JS reads the units viewer when `opts.system` is not
  valid; Swift takes `system: UnitSystem` where the JS falls back to
  metric (`paceDistanceFor`, `paceUnitText`, `weeklyDistanceGoal`: a
  caller holding a raw value passes `UnitSystem(rawValue: raw) ??
  .metric`, and one that would omit it, which the JS's default parameter
  makes the viewer's, passes `viewer.system`) and `system ?? viewer.system`
  where it falls back to the viewer (`paceOf`, `speedOf`, `rowReading`).
  `rowReading` passes `FigureOpts(field: .column("distance"), system:
  system, owner: owner)` to 07 (nil = absent, as the JS's `vo`), and the
  holder it builds is a `FigureHolder(uri:did:value:)` (2.5.5).
- **`parseMoving`** is a hand scan (fact 8 of 0.1): ASCII digits, an
  optional `.` and digits, optional white space (`JSText.isWhitespace`),
  ASCII letters; the `per >= last` order check and the "parts cover the
  text" check as written. `parseClock` is 04's.
- **`rowReading`'s `storedOf`** reads a `#fieldValue`'s `value` through
  01's `jsNumber` (a numeric string reads; `.null` and a non-numeric
  string don't), the first item with the key winning.
- **`metricsForSport`** compares `label` with `String(m.label ?? '')`: a
  number label compares by its `jsNumberString`; a JSON `null` field
  equals an absent one. The result keeps non-object items in place.
- **`defaultMetrics` and `metricsForSport` keep the record's shape**
  (`JSONObject`, `JSONValue`), as the JS's objects go straight into
  `metrics[]`. A caller holding K1.2's `MetricDef` lenses (07's
  `metricsOf`, 05's draft) wraps with `MetricDef(raw:)` and unwraps with
  `.raw`, or with `MetricDef(json:)` and `.json` across
  `metricsForSport`'s `[JSONValue]` (a non-object item has no
  `MetricDef`); the lens keeps every key, so nothing is lost either way.
- **`cleanRoutes`** returns the record unchanged (value-equal) where the
  JS returns the same object; callers that tested identity test `==`.
- **`importFields`'s values** are `.int(toStored(real, scale))`; a
  `toStored` that is nil (past `Int`) leaves the key out.
- **`importSportLine`** takes 3.4's `WorkoutSummary`, whose `sport` can
  only be one of the six (`sportFromFit`), so the JS's "a sport the app
  doesn't know in the summary" arrives as `sport: nil, sportNamed: true`.

### 3.7 `WorkoutImport` (`workoutImport.js`)

```swift
public enum ImportAlready: String, Sendable, Hashable { case here, elsewhere, listed }

/// One workout found, as the sheet lists it (importCandidates's item, keys in the JS order).
public struct ImportCandidate: Sendable, Hashable, Identifiable {
    public var id: String              // the rkey
    public var fileName: String
    public var date: String            // the local day of the start
    public var day: String             // TrackerPage.dayWords: "Today", "Thu 15"
    public var time: String            // Dates.hhmm of the start: "08:00"
    public var label: String           // day, or "Thu 15, 07:30" when two share a day
    public var figure: String          // rowFigure in the file's sport; "" when none
    public var note: String?
    public var already: ImportAlready?
    public var checked: Bool           // where it starts; the user's tick is WorkoutImportState's
    public var disabled: Bool          // already in another tracker
    public var summary: WorkoutSummary
    public var startedAt: String
    public var endedAt: String?
    public var elsewhereName: String?  // only with .elsewhere
    public var route: RouteValue?      // { polyline, trimmed? } as the preview carried it
    public var routeLabel: String?     // set with route: "Route of the run today, 10.2 km"
}
public struct ImportCandidates: Sendable, Hashable { public var found: [ImportCandidate]; public var problems: [String] }

public struct ImportPrivacyNote: Sendable, Hashable {
    public enum Kind: String, Sendable, Hashable { case `public`, space, note }
    public var kind: Kind
    public var text: String
    public var notEncrypted: String?   // SpaceCopy.notEncrypted with .space only
}

/// A held row as the match reads it (rowShape); also 20's Health rows.
public struct ImportRowShape: Sendable, Hashable {
    public var startedAt: String?
    public var date: String?
    public var distance: Double?       // metres
}

public enum WorkoutImport {
    public static let description = "GPX or FIT files, several at once."     // IMPORT_DESCRIPTION
    public static let waitingWords = "Waiting for your private space."      // IMPORT_WAITING_WORDS
    public static let nothingWords = "Nothing was imported. Try again."     // IMPORT_NOTHING_WORDS

    public static func importTitle(_ t: TrackerRef?) -> String
    public static func foundWords(_ found: [ImportCandidate], _ t: TrackerRef?) -> String
    public static func foundWords(count: Double?, _ t: TrackerRef?) -> String
    public static func commitWords(_ k: Int, _ t: TrackerRef?) -> String
    public static func readingWords(_ n: Int) -> String
    public static func importedWords(_ k: Int, _ t: TrackerRef?) -> String
    public static func chooseWords(_ hasFiles: Bool) -> String
    public static func workoutProblemLine(name: String?, problem: ImportProblem?, count: Int = 1) -> String
    public static func importPrivacyNote(_ writeState: RouteWriteState?, viewer: UnitsViewer) -> ImportPrivacyNote?
    public static func importPrivacyLine(_ writeState: RouteWriteState?, viewer: UnitsViewer) -> String?

    /// The hook's `routes`: what the reader is asked to put in each preview.
    public static func readerRoutes(_ t: TrackerRef?, writeState: RouteWriteState?) -> RouteVisibility?
    public static func rowShape(_ row: EntryRef) -> ImportRowShape
    public static func rowIsWorkout(_ shape: ImportRowShape, startedAt: String, date: String,
                                    distance: Double?, cal: JSCalendar) -> Bool
    public static func importCandidates(_ t: TrackerRef?, _ files: [WorkoutFileResult],
                                        held: [String: String], rows: [EntryRef],
                                        trackerNames: [String: String], now: Date,
                                        dates: Dates, viewer: UnitsViewer) -> ImportCandidates
    public static func importRows(_ t: TrackerRef?, _ picked: [ImportCandidate], cal: JSCalendar) -> [ImportWorkout]
    public static func importRows(_ t: TrackerRef?, previews: [WorkoutPreview], cal: JSCalendar) -> [ImportWorkout]
}
```

Porting notes:

- **`files`** is 3.5's `[WorkoutFileResult]` (a name and `.workouts` or
  `.problem`); a JS entry that is not an object, or a workout that is not
  one, has no Swift spelling. The JS's `w.problem` is
  `WorkoutPreview.problem`, its `w.rkey` the preview's `rkey`.
- **`held`** is 02's `heldEntryRkeys` (`[rkey: trackerUri]`, first holder
  kept); **`trackerNames`** is `[uri: name]` for the store's trackers (the
  JS passes the trackers and reads `value.name`; a blank or missing name
  reads "another tracker").
- **`now`** is a `Date`; `dates` (04's `Dates`, which carries the
  `JSCalendar`) gives `hhmm`, `routeDayWords` and the calendar for 3.2's
  `importTimes(startedAt:endedAt:nowMs:cal:)` and `sameWorkout`. The day
  words are 05's `TrackerPage.dayWords(_:now:)`.
- **The reader for a figure** is `WorkoutSubject(t).readingSport(fileSport)`
  when the file's sport is known and differs from the stored string
  (`t.tracker.sportRaw`), and the figure and the route's distance read
  `Workout.rowFigure(_, fields: importFields(…))` and
  `rowReading(…).distanceText` with the `viewer`.
- **Sorting**: `stableSorted(by:)` on the start's epoch milliseconds
  (01's `JSDate.parseMs`; a nil one sorts last), descending.
- **`importRows`** builds 02's `ImportWorkout(rkey:startedAt:endedAt:
  fields:route:)`, `route` the raw `{ polyline, trimmed? }` object
  (`RouteValue.raw` reduced to those two keys). `importTimes` runs with
  `nowMs: nil`. The previews overload is the JS's "or previews with {
  rkey, summary, route }" form; like the JS it never reads
  `WorkoutPreview.problem` (2.6.5), so its caller gates on
  `WorkoutFile.importProblem` first. 20 may call it with a preview it
  builds, or make its three calls itself (2.6.6, step 7).
- **`importPrivacyNote`** takes the viewer, whose system and locale 05's
  `routePublicWords(system:locale:)` prints in (the JS reads the units viewer). Its
  `.space` note always carries `notEncrypted`, and 12 always draws it.
- **`rowShape`** takes only the row: its `distance` is
  `Workout.rowDistance(fields:)`, which needs no tracker (the JS passes
  the tracker only to gate `rowReading` on a workout, and every caller's
  tracker is one).

### 3.8 `WorkoutImportState` and the app's `WorkoutImportViewModel` (`useWorkoutImport.js`)

```swift
// Util/Workouts/WorkoutImportState.swift (TrackerKit)
/// useWorkoutImport's rules without React, the store, the clock or the bytes.
public struct WorkoutImportState: Sendable, Equatable {
    public struct ReadTicket: Sendable, Hashable { public let id: Int; public let generation: Int; public let count: Int; public let replace: Bool }
    public enum CommitOutcome: Sendable, Equatable {
        case imported(Int)     // toast WorkoutImport.importedWords(n, t), success, 2.5 s; close
        case waiting           // res.routes == .loading: stay, the line says it waits
        case nothing           // error = WorkoutImport.nothingWords
    }
    public private(set) var reads: [WorkoutFileResult]
    public private(set) var picks: [String: Bool]
    public private(set) var importing: Bool
    public private(set) var error: String
    public private(set) var generation: Int
    public private(set) var readFor: RouteVisibility?          // the routes the held files were read for
    public private(set) var outstanding: [ReadTicket]          // reads in flight
    public init(routes: RouteVisibility?)

    public var pending: Int { get }       // the current generation's outstanding counts, summed
    public var reading: Bool { get }      // pending > 0
    public var hasFiles: Bool { get }     // !reads.isEmpty || pending > 0

    public mutating func beginRead(count: Int, replace: Bool) -> ReadTicket?      // nil for 0 files
    @discardableResult
    public mutating func finishRead(_ ticket: ReadTicket, _ results: [WorkoutFileResult]) -> Bool   // false: stale, dropped
    /// true when the files held must be read again with replace (the routes changed and files are held).
    public mutating func routesChanged(to routes: RouteVisibility?, holdingFiles: Bool) -> Bool
    public mutating func toggle(_ id: String, _ on: Bool)
    public func isChecked(_ c: ImportCandidate) -> Bool
    public func checkedCount(_ found: [ImportCandidate]) -> Int
    public func canCommit(trackerPresent: Bool, writeState: RouteWriteState?) -> Bool
    public mutating func beginCommit()
    public mutating func finishCommit(_ result: ImportResult) -> CommitOutcome
    public mutating func close()          // generation += 1; reads, picks, outstanding, error cleared
}
```

```swift
// Tracker/Screens/Tracker/Workout/WorkoutImportViewModel.swift (app target; owner 09, drawn by 12 §7.13)
@MainActor @Observable
final class WorkoutImportViewModel {
    let trackerUri: String
    private(set) var state: WorkoutImportState
    @ObservationIgnored private var files: [WorkoutFileBytes] = []     // the picked bytes, in memory, while open
    @ObservationIgnored private var tasks: [Int: Task<Void, Never>] = [:]

    init(trackerUri: String, store: TrackerStore, toasts: ToastCenter, dates: Dates)

    // Read from the store when the view reads them (observation goes through the store):
    var tracker: TrackerRef? { get }              // store.trackers.first { $0.uri == trackerUri }
    var sport: Workout.Sport? { get }             // Workout.sportOf
    var writeState: RouteWriteState? { get }      // store.routeWriteState(tracker)
    var readerRoutes: RouteVisibility? { get }    // WorkoutImport.readerRoutes
    var routesShown: Bool { get }                 // readerRoutes != nil
    func candidates(now: Date) -> ImportCandidates   // over store.heldEntryRkeys, entriesByTracker[uri], tracker names

    func choose(_ urls: [URL])                    // Task { PickedFiles.read(urls) }, then files += them, then read (append)
    func routesMayHaveChanged()                   // .onChange(of: readerRoutes): re-read the held files (replace)
    func toggle(_ id: String, _ on: Bool)
    func commit(_ found: [ImportCandidate], close: () -> Void)   // importRows, store.importWorkouts(now: Date()), finishCommit
    func close()                                  // cancel the tasks, drop files and previews, state.close()
}
```

- **Reading.** `choose` reads the URLs with 23's `PickedFiles.read`
  (`@concurrent`; it returns `WorkoutFileBytes`, the first pass's rename
  of 23's `PickedFile`), appends them to `files`, takes a ticket
  (`beginRead(count:replace: false)`) and starts `Task { let r = await
  WorkoutFileReader.read(bytes, sport: sport?.id, routes: readerRoutes,
  cal:); state.finishRead(ticket, r) }`. `routesMayHaveChanged` calls
  `state.routesChanged(to: readerRoutes, holdingFiles: !files.isEmpty)`
  and, when true, reads every held file again with `replace: true`
  (which also cancels the tasks of the older generation). `sport?.id` is
  nil for the fallback, as the JS's `sport?.id ?? null`.
- **The commit** guards with `canCommit` (a tracker, not importing, not
  reading, `writeState != .loading`), builds `WorkoutImport.importRows(
  tracker, found.filter(state.isChecked), cal:)`, returns when empty,
  `beginCommit()`, calls `store.importWorkouts(tracker, rows, now:
  Date())` (02: synchronous, offline first), then `finishCommit`:
  `.imported(n)` → `toasts.push(WorkoutImport.importedWords(n, tracker),
  .success, ttl: .milliseconds(2500))` and `close()`; `.waiting` → stay;
  `.nothing` → the error line.
- **Now.** The view passes `now` from 13's `MinuteClock` to
  `candidates(now:)`, so "Today" re-words at midnight; the commit's `now`
  is the exact time.
- **Privacy.** `files` and `state.reads` live only in this object; it is
  created when the sheet opens and released when it closes (`close()`
  first, which cancels the reads in flight). Nothing in it is
  `Codable`-persisted, logged (00 §3.11: counts only) or put in a URL.
- **An account change** (P9.1) closes the sheet with every overlay
  (`close()` first), and the next account's store never holds this
  `trackerUri`, so `canCommit` is false (2.7).
- **Busy.** Nothing marks the overlay busy (11: `setOverlayBusy` is a
  no-op natively); the sheet's own `interactiveDismissDisabled` while
  importing is 12's call.

---

## 4. Port order and dependencies

| Step | What | Needs |
|---|---|---|
| R0 | Fixtures: the export tool's routes part (C-178): the samples, the encoded FIT files, the import bench's files and their JSON (5 intro, 5.6.1) | `scripts/preview/fixtures/build.mjs --check` passing; 05's verbatim copies of the benches' builders and the committed walks (C-149) |
| R1 | `WorkoutRoute`: constants, `positions`, `inTimeOrder`, `haversine`, `pathDistance`, the codec, `isRouteShape`, `isPublicRoute`, `hash32` | 01 `JSONValue`, `RouteValue`, `stableSorted`; 00 `jsRound`; 3.3's `TrackPoint` (the declaration only, in `WorkoutFile.swift`) |
| R2 | `simplify`, `trimEnds`, `despike`, `clearOfEnds`, `storedRoute`, `coarseRoute`, `routeBounds`, `projectRoute` | R1; 00 `jsNumberString` |
| R3 | `importRkey`, `sameDistance`, `sameWorkout`, `importTimes` | R1; 01 `TID.from`, `JSDate.parseMs`, `ISOTime.string(ms:)` (C-181, answered by C-115: 01's K1.1 follow-up); 04 `JSCalendar` |
| R4 | `GpxReader` | R1; 06 `JSText`; 01 `jsNumber` (C-182, built), `JSDate.parseMs` with `forms: .gpx` (C-180, answered by C-116: 01's K1.1 follow-up) |
| R5 | `FitDecoder` | R1 |
| R6 | `WorkoutFile`: dispatch, `sportFromFit`, `summarise`, `importProblem`, `sourceId`, `previews`, `previewFile` | R2 to R5; 00 `jsToFixed` |
| R7 | `WorkoutFileReader` | R6; 23's `PickedFiles` on the app side |
| W1 | `Workout`: the vocabulary, `WorkoutSubject`, the columns, moving time, pace and speed | 01 `SportID`, `FormEntryMode`, `FieldType`, `RouteVisibility`, `JSONValue`, `toStored`, `fromStored`, `jsNumber`; 04 `DurationText`, `JSFormat.formatNum`; 06 `JSText`; 07 `Units` (`formatPace`, `formatSpeed`, `paceUnit`, `toBase`, `SportUnits`, `MeasureUnit`, `MeasureDimension`); 3.4's `CadenceUnit` and `WorkoutSummary` (the declarations only, ahead of R6's logic, in `WorkoutFile.swift` with R1's `TrackPoint`; R4 to R6 extend that file) |
| W2 | `rowReading`, `rowFigure`, `rowDistance`, `workoutBests`, `defaultMetrics`, `metricsForSport`, `weeklyDistanceGoal`, `routesOf`, `cleanRoutes`, `importSportLine`, `routeLabel`, `importFields` | W1; 07 `Figures.measuredFigureStored`, `FigureHolder`, `FigureOpts`, `UnitsViewer` |
| W3 | `WorkoutImport`: the words, `workoutProblemLine`, the privacy note, `readerRoutes`, `rowShape`, `rowIsWorkout`, `importCandidates`, `importRows` | W2; R1, R3; R6 (`WorkoutFile.problemLine`, `WorkoutPreview`); R7's `WorkoutFileResult` (the type); 04 `Dates`; 05 `TrackerPage.dayWords`, `TrackerForm.routePublicWords`, `routesUnavailableNote`; 08 `FieldPrivacy.routeVisibility`; 01 `SpaceCopy`; 02 `ImportWorkout`, `RouteWriteState` (the types, in 02's `Store/Core/StoreTypes.swift`); R0's import fixtures (tests) |
| W4 | `WorkoutImportState` | W3; 02 `ImportResult`, `ImportRoutes` |
| W5 (app) | `WorkoutImportViewModel` | W4, R7; 02 `TrackerStore` (`routeWriteState`, `heldEntryRkeys`, `entriesByTracker`, `importWorkouts`); 23 `PickedFiles`; 00 §3.12 `ToastCenter`; 13 `MinuteClock` (through the view) |

Who waits on what: 08's route split (`isRouteShape`, `isPublicRoute`)
needs R1; 02's `importWorkouts` needs R1 and R3; 12's `RouteFigureView`
needs R2 (`decodePolyline`, `projectRoute`); 06's `ogRouteParam` needs R2
(`coarseRoute`); 20's HealthKit workouts need R2 and R3 (`storedRoute`,
`importRkey`, `importTimes`, `sameWorkout`) and R6's `importProblem`
(2.6.6); the second pass's W3 needs R1, R3 and R6;
12 §7.13's sheet needs R7 and W5.

`Workout` is read nearly everywhere a form is, so W1 and W2 come early:
07's `TrackerMetrics` needs W1 (`isWorkout`, `sportOf`, `isMovingField`,
`movingUnitSeconds`, `timeUnitSeconds`, `paceDistance`); 08's
`FieldPrivacy.routeVisibility` needs W2 (`routesOf`); 04 (`DatasetSchema`,
`GoalForm`, `CheckinFlow`), 05 (`TrackerForm`, `TrackerPage`,
`TrackerPageLog`, `BoardTiles`, `HomeModel`, `Kept`, `Dashboard`,
`ExportData`, `AgentInstructions`, `TrackerGlyph`, `TrackerDraft`,
`OnboardingPresets`) and 06 (`FeedItem`, `FriendsFeed`,
`FriendsProfile`, `Groups`, `Challenge`, `ChallengeEdit`, `ShareText`)
need W1 or W2 for their workout branches; 02 needs W1 and W2
(`sportIds`, `isWorkout`, `orderedColumns`, `defaultMetrics`,
`cleanRoutes`); 20 needs W2 and W3 (`importFields`, `rowShape`,
`rowIsWorkout`, `readerRoutes`, and `importRows(previews:)` when it takes
2.6.6's first form of step 7). W1 and W2 never wait on any of those
(dependency rule 2). W3 waits on 05's and 08's words and routes reading,
so it lands after them; W3 and W4 need only 02's plain import types, so
they can land before 02's import step if those types come first (the
build-plan items in the verification log); W5 waits on 02's import
step.

**Built so far (2026-12-17).** R0 at S0.8 (the export tool's routes
part); R1 to R3 with W1 and W2 at K2.1b (`WorkoutRoute.swift`,
`Workout.swift`, and the `TrackPoint`, `CadenceUnit` and
`WorkoutSummary` declarations in `WorkoutFile.swift`; `WorkoutRouteTests`
and `WorkoutTests`, 66 tests); R4 to R7 at K2.1c (`GpxReader.swift`,
`FitDecoder.swift`, the rest of `WorkoutFile.swift` and
`Services/WorkoutFileReader.swift`, exactly as 3.3 to 3.5 declare them;
`GpxReaderTests`, `FitDecoderTests`, `WorkoutFileTests` and
`WorkoutFileReaderTests`, 57 tests). W3 and W4 wait on 05's and 08's
words and 02's import types, W5 on the app. Two ties between the items:
`WorkoutFileTests.benchRunIsFitRun` checks that K2.1c's decoder and
`summarise` give `WorkoutTests.fitRun`, the Node literal K2.1b's FIT
end-to-end rows use; and 5.5.8's "With 07" rows wait for K2.4a.

---

## 5. Test vectors

Sources: the benches, run at `HEAD` in a scratch copy (`check-routes.mjs`
817/817, `check-workout-import.mjs` 168/168, `check-workouts.mjs` 672/672,
`scripts/preview/fixtures/build.mjs --check` all four files "same"), and
throwaway scripts in the scratch directory importing the repo's modules:
`v1.mjs` (points, distance, the codec, `isRouteShape`, `hash32`), `v2.mjs`
and `v2b.mjs` (geometry, the trim, `storedRoute`, `coarseRoute`,
projection, `inTimeOrder`), `v2c.mjs` (import keys and times), `v3a.mjs`
(the prototype quirk, float end times), `v3b.mjs` (GPX), `v3c.mjs` (FIT),
`v3d.mjs` (CRC, the sample files, `sniffFormat`, the worker's shapes,
`fileProblemLine`), `v3e.mjs` (`summarise`, `sourceIdOf`,
`sportFromFit`), `v3f.mjs` (session order), `v3g.mjs` (more cut and short FIT files), and the Swift cross-check
(`dump.mjs` and `swift/main.swift`, 5.1.12). Numbers quoted with all their
digits are compared as parsed `Double`s; strings exactly.

The second pass (5.5 to 5.7) adds, in a scratch `git archive` of `HEAD`
with Node 22 and `TZ=Europe/London`: `w1.mjs` (the vocabulary, the holder,
the columns, the unit words), `w2.mjs` (moving time, pace and speed),
`w3.mjs` (a row's reading, bests), `w4.mjs` (metrics, the weekly goal,
the routes setting, the import's fields), `wi.mjs` (the import's list,
days, problems, rows, words and privacy notes), `wi2.mjs` (Already
here, twins, Already in another tracker) and `rv.mjs` (the reader's
routes over 08's `routeVisibility`). `w3.mjs` uses
`check-workouts.mjs`'s `workout` and `row` builders; `wi.mjs` and
`wi2.mjs` copy `check-workout-import.mjs`'s track, GPX and FIT builders
and its trackers, so their files are the bench's. 5.7 is not run against
the JS (the hook needs React); its cases come from 2.7's rules. The
finishing pass re-ran `w1.mjs` to `wi2.mjs` in a scratch `git archive`
of `ddecb23` (the same output, byte for byte, but a stack trace's path)
and adds two scripts on `wi.mjs`'s builders: `fin.mjs` (`importRows`
over previews, a `no-figures` preview, `rowDistance`, `rowShape` and
`rowIsWorkout` direct) and `hk.mjs` (a Health-shaped workout through
2.6.6's calls).

**Fixtures (C-178).** The Swift suites read files, not typed-in
copies:

- `Fixtures/WorkoutFiles/samples/`: `run-morning.gpx` (267,517 bytes,
  SHA-256 `f207bfe0…eabae`), `run-archive.gpx` (494,431,
  `810ff34c…0ba5`), `rides.fit` (74,566, `c87b4e49…e496`), `broken.gpx`
  (53,683, `1da91bdc…938c`), copied byte for byte from
  `scripts/preview/fixtures/` after `build.mjs --check` passes.
- `Fixtures/WorkoutFiles/encoded/` (61 files): the FIT files 5.2
  reads: 5.2.3's spec in its six layouts and 5.2.4's cuts, chains and
  session orders (from `encodeFitForTest`, as this spec's own passes
  built them), 5.2.4's hand-built `raw-*.fit`, and check-routes' own
  (`bench-*`: its `fitSpec` in the layouts and cuts the bench reads, and
  its two paused-run GPX texts), so the decoder is tested without a Swift
  encoder.
- `Fixtures/WorkoutFiles/import/` (4 files): 5.6.1's `run.gpx`,
  `rides.fit`, `broken.gpx` and `plan.gpx`, check-workout-import's
  builders through `ios/Tools/workout-import-fixture.mjs`.
- `Fixtures/workout-files.json`: for each file in `samples/` and
  `encoded/`, its size, SHA-256 and `sniffFormat`, the parse head
  (format, name, time, fileId, activity, and each workout's sport,
  sourceSport, subSport, startedAt, endedAt, point count, first and last
  three points, totals, laps) and `readWorkoutFiles`' answer
  (`previewFile`'s, with the file name: `{ name, workouts }` or `{ name,
  problem }`) for routes off, public and private, with the tracker sport
  the entry names (`run` for the GPX samples, `ride` for `rides.fit`,
  none for `encoded/`), polylines whole and the coarse line of each
  public one. It serves both `WorkoutFileReader.read` and
  `WorkoutFile.previewFile`.
- `Fixtures/workout-import.json`: 5.6.1's files read as the bench's
  `read` reads them (each import file's `WorkoutFileResult` for run and
  ride and routes off, public and private) and the bench's seven-file
  `readWorkoutFiles` run, at its NOW, 2026-10-17T18:00:00Z.
- `Fixtures/route-tracks.json` (3.7 MB): 5.1.12's 45 tracks, every
  coordinate a string (`String(x)`, the shortest round trip), with
  `pathDistance` and the public, private and coarse polylines.

S0.8 built all of them (2026-12-17): 69 workout files and the three
JSONs; a second run writes nothing; `PackageTests` checks the samples'
and 5.2.3's bytes and that the route fixtures decode exactly.

The bench's builders live only inside `check-routes.mjs` and
`check-workout-import.mjs`, so the export reads verbatim copies of them,
`ios/Tools/routes-fixture.mjs` and `ios/Tools/workout-import-fixture.mjs`,
checked against the scripts on every run, and takes 5.1.12's 40 walks
from `ios/Tools/route-walks.mjs` with its seed (05's C-149 and 4.2
step 0, extending C-57).

Decode them with `TrackerJSON.decode` (01's `JSONValue`, 00 pitfall
43): on Linux `JSONSerialization` misread 47,347 of 108,986 such doubles
in the last bit (measured with Swift 6.4.1), and neither `TrackerJSON`
path any (0 of the 60,503 numbers in the three JSONs). `TrackerJSON.decoder`
reads the same values but is some 15 times slower under `swift test` on
`route-tracks.json` (7.3 s against 0.44 s; `JSONValue.init(from:)` probes
each of its 109,000 strings with `try?`, and the test runner handles
every throw), so the suites use `decode`.

### 5.1 `WorkoutRouteTests` (`route.js`)

#### 5.1.1 Constants (bench "the constants and their parity with the lexicons")

`ROUTE_TRIM_METRES` 500, `ROUTE_TRIM_MARGIN` 5, `ROUTE_JITTER_METRES` 5,
`ROUTE_SPIKE_SPEED` 30, `ROUTE_SPIKE_METRES` 200, `ROUTE_SPIKE_FACTOR` 20,
`ROUTE_SPIKE_GAP` 300, `ROUTE_END_POINTS` 10, `ROUTE_END_SECONDS` 30,
`ROUTE_SPIKE_SHARE` 0.1, `ROUTE_MAX_POINTS` 500, `ROUTE_MAX_CHARS` 7200
(the entry lexicon's `#route.polyline` maxLength), `ROUTE_LEXICON_POINTS`
600, `ROUTE_PRECISION` 5, `OG_ROUTE_MAX_CHARS` 600, `OG_ROUTE_EXTRA_TRIM`
25, `IMPORT_BACKFILL_MS` 172800000, `SAME_WORKOUT_SECONDS` 60,
`SAME_WORKOUT_RATIO` 0.02, `IMPORT_ACCEPT`
`.gpx,.fit,application/gpx+xml,application/vnd.ant.fit`. The lexicon's
`#route` has exactly `polyline` (string, maxLength 7200) and `trimmed`
(integer, minimum 0).

#### 5.1.2 Points and distance (`v1.mjs`)

| Call | Result |
|---|---|
| `haversine((0,0), (1,0))` | 111195.0802335329 |
| `haversine((51.5,-0.1), (48.85,2.35))` | 342401.2200030364 |
| `haversine((51.5,-0.1), (51.501,-0.1))` | 111.19508023327376 |
| `haversine((51.5,-0.1), (51.5,-0.099))` | 69.22056496693065 |
| antipodes `(0,0)`, `(0,180)` | 20015114.442035925 |
| `pathDistance([(51.5,-0.1), (51.501,-0.1), (51.501,-0.099)])` | 180.4141263661543, the same with invalid points interleaved |
| `positions` of `(51.5,-0.1)`, `[51.6,-0.2]`, `(90,-180)`, lat 91, lon 181, null, `"x"`, no lon, `NaN` | the first three |

#### 5.1.3 The polyline (`v1.mjs`; bench "the encoded polyline")

| Input | Output |
|---|---|
| Google's `[(38.5,-120.2), (40.7,-120.95), (43.252,-126.453)]` | `` _p~iF~ps\|U_ulLnnqC_mqNvxq`@ `` |
| the same at precision 4 | `o}nV~sjhA_~i@vsM_zp@jnjB` |
| the same at precision 6 | `` _izlhA~rlgdF_{geC~ywl@_kwzCn`{nI `` |
| `[]` | `''` |
| `[(51.5,-0.1)]` | `_riyH~oR` |
| `[(0,0)]` | `??` |
| `[(-0.000001,0.000004), (0.000005,-0.000005)]` | `??A?` (rounding: ties toward +∞) |
| `[(0.000005,-0.000005), (1.000005,-1.000005), (-0.000025,0.000025)]` | `A?_ibE~hbEdibEeibE`, decoding to `(0.00001,0)`, `(1.00001,-1)`, `(-0.00002,0.00003)` |
| `[(51.5,-0.1), (51.51,-0.11), (51.52,-0.1)]` | `_riyH~oRo}@n}@o}@o}@` |
| `[(89.99999,-179.99999), (-89.99999,179.99999)]` | `}bidP\|fsia@zfsia@{ngtcA`, decoding to the same two points |
| `[(80,0), (80.1,0)]` at precision 6 | `__yqwC?_ibE?`: `[]` at precision 5 (80 × 10 is off the globe), 2 points at 6 |

`decodePolyline` is `[]` for `?`, `_`, `_p~iF~ps|U_`, ` abc`, `AĀ`, the
Google string cut short, `42`, null, `~~~~~~~~?` (multiplier past 2^35),
`_______???` and `________???`; `??` → `[(0,0)]`; `@@` →
`[(-0.00001,-0.00001)]`.

#### 5.1.4 `isRouteShape`, `isPublicRoute` (`v1.mjs`; bench group)

`[shape, public]`: `{ polyline }` `[true, false]`; `trimmed: 0` and
`trimmed: -0` `[true, false]`; `trimmed: 500` `[true, true]`; two identical
points `[true, false]`, and `[true, true]` with `trimmed: 500` (neither
checks a length: `storedRoute` never writes such a line); `trimmed` 500.5, -1, `"500"` or null, an extra key
`t`, an extra key with value `undefined`, no polyline, `""`, one point, a
malformed polyline, null, a string, an array, 7201 characters: `[false,
false]`. `trimmed: 800` public, 499 not. 600 points form a shape; 601
points (1208 characters) do not.

#### 5.1.5 `simplify`, `trimEnds`, `clearOfEnds` (`v2.mjs`, `v2b.mjs`)

Track A: 31 points due north from `(51.5,-0.1)`, 0.001° apart, 30 s apart
from 2026-10-17T07:00:00Z (`pathDistance` 3335.852407006114). L: A then 30
points east along 51.53 at 0.0015° (6448.726991859336). Coordinates are
built unrounded, `51.5 + i·0.001` and `-0.1 + k·0.0015` (rounding them
first gives L 6448.7269918593365). Zig: 11 points
north 0.001° apart, odd ones 0.0001° east (an offset of 6.922056496746529 m at 51.5°).

| Call | Kept indices |
|---|---|
| `trimEnds(A, 500)`, and with `jitter: 5` | 5 ... 25 |
| `trimEnds(A, 0)`; `trimEnds(A, "x")` | all 31 |
| `trimEnds(A, 1600)`, `trimEnds(A, 2000)`, `trimEnds([A0], 0)` | `[]` |
| `clearOfEnds(A, [A0, A30], 505)` | 5 ... 25 |
| `clearOfEnds(A, A0...A9 + A21...A30, 505)` | 14, 15, 16 |
| `clearOfEnds(A, [A15], 2000)` | `[]` |
| `simplify(A)` | 0, 30 |
| `simplify(L)` | 0, 30, 60; with `maxPoints: 2`: 0, 60 |
| `simplify(zig)`, `tolerance` 3, 0 or -1, `maxPoints` 0 or `"x"` | all 11 |
| `simplify(zig, tolerance 10)` | 0, 10 |
| `simplify(zig, tolerance 3, maxPoints 5)` | 0, 1, 10 |
| `simplify([p])`; `simplify([p, q])`; `simplify(null)` | `[p]`; both; `[]` |

`inTimeOrder` (by `lat` labels): times `[3000, 1000, none, 2000, 1000]` →
unchanged (one untimed); all untimed → unchanged; `[t5, t5, t4]` → `[3, 1,
2]` (stable); a `NaN` or a string `t` → unchanged.

#### 5.1.6 `despike` (`v2.mjs`; bench "despike")

On A: unchanged. A stale fix 3.3 km away 1 s before A0 → dropped (31 left,
A0 first). A last fix 1.1 km on 1 s after → dropped (31). A fix 55 m south
an hour before → dropped (gap over 300 s; 31). The same fix 30 s before →
kept (32). Untimed A with a fix 3.3 km away first → dropped (31); with one
150.11335831551213 m before (under `far` = 200) → kept (32). A jump of 2 km
east from point 15 on → nothing dropped (31): the jump is further in
than the 10 points each end looks at. Two points → both. `[{lat:"x"}, A0, null]` → `[A0]`.

#### 5.1.7 `storedRoute` (`v2.mjs`; bench "storedRoute", "against bad fixes"; the last three rows the second adversarial pass's `c2.mjs` and `c3.mjs`)

| Track, visibility | Result |
|---|---|
| A, public | `{ polyline: "oilyH~oRoK?", trimmed: 500 }` → `(51.514,-0.1)`, `(51.516,-0.1)` |
| A untimed, public | the same |
| A, private | `{ polyline: "_riyH~oRozD?" }` → `(51.5,-0.1)`, `(51.53,-0.1)` |
| A with `"off"`, null, nil, `"unlisted"`, `"Public"`, `true` | null |
| B (101 points, 0.001° apart, 10 s), public | `{ polyline: "oilyH~oR_aM?", trimmed: 500 }` → `(51.514,-0.1)`, `(51.586,-0.1)` |
| L, public | `{ polyline: "oilyH~oR_cB??_uC", trimmed: 500 }` → `(51.514,-0.1)`, `(51.53,-0.1)`, `(51.53,-0.076)` |
| L, private | `{ polyline: "_riyH~oRozD??gxG" }` → `(51.5,-0.1)`, `(51.53,-0.1)`, `(51.53,-0.055)` |
| L with its two halves swapped in the list | the same as L (time order) |
| B with a `(0,0)` point first, public and private | the same as B |
| 50 points at one place, private and public | null, null |
| 10 points 1 km north, public; private | null; `{ polyline: "_riyH~oRgw@?" }` |
| one point; `[]` | null |
| B with its first point's time removed (so the list stays in file order) and point 17's set 100 s before point 1's, public | `{ polyline: "o{myH~oR_oK?", trimmed: 500 }` → `(51.522,-0.1)`, `(51.586,-0.1)`: point 17 is an end mark (2.1.7's signed test) |
| the same, point 17's time 100 s after point 1's | B's route (`(51.514,-0.1)` first): not marked |
| the same, point 83's time 100 s after point 100's | `{ polyline: "oilyH~oR_oK?", trimmed: 500 }` → `(51.514,-0.1)`, `(51.578,-0.1)` |

The bench also asserts, over seeded loops, out-and-backs, wanders and
paused runs with bad fixes at either end, that no decoded end of a public
route is within 500 m of the true door or destination, along the path or
as the crow flies.

#### 5.1.8 `coarseRoute` (`v2.mjs`, `v2b.mjs`)

`encodePolyline(L)` (188 characters) → `c{l^n}@cQ??eZ`, decoding at
precision 4 to `(51.501,-0.1)`, `(51.53,-0.1)`, `(51.53,-0.0565)`; with
`maxChars` 6 or 5 → null. `encodePolyline(A)` → `c{l^n}@oP?`. Null for the
Google string (3 points: only the middle survives the 25 m cut), B's and
L's public routes (2 and 3 points), a 22 m line, `""`, `?`,
`_p~iF~ps|U_`, null, 7. `run-morning.gpx`'s public route → 152 characters,
72 points, beginning `sme[|chRS?I?QBSDQFQJ` (the whole string is in
`workout-files.json`).

#### 5.1.9 `routeBounds`, `projectRoute` (`v2.mjs`)

| Call | Result |
|---|---|
| `routeBounds(google)` | `{ minLat: 38.5, maxLat: 43.252, minLon: -126.453, maxLon: -120.2 }`; `routeBounds([])` null |
| `projectRoute(google)` | `d` `M99.7 100L87.8 53.7L0.3 0`, start (99.7, 100), end (0.3, 0), box (0.3, 0, 99.5, 100), `viewBox` `0 0 100 100` |
| `projectRoute(google, 64×48, pad 5)` | `M50.9 43L46.4 25.4L13.1 5`, box (13.1, 5, 37.8, 38) |
| `projectRoute(L public, 160×100, pad 7)` | `M39.9 93L39.9 7L120.1 7`, box (39.9, 7, 80.3, 86) |
| `projectRoute(L private, 320×180, pad 10, decimals 2)` | `M85.32 170L85.32 10L234.68 10`, box (85.32, 10, 149.35, 160) |
| east line `(51.5,-0.1)`, `(51.5,-0.09)`, 100×50 | `M0 25L100 25`, box (0, 25, 100, 0) |
| north line `(51.5,-0.1)`, `(51.51,-0.1)`, 100×50 | `M50 50L50 0`, box (50, 0, 0, 50) |
| `[(0,0), (0,0.00001), (0,1), (1,1)]`, 10×10, decimals 0 | `M0 10L10 10L10 0` (the second point rounds onto the first and is skipped) |
| `[(0,0), (1,1)]`, 10×10, pad 5 | `M5 5`, start and end (5, 5): the inner box is empty |
| one point; one place twice; `?` | null |
| `run-morning.gpx`'s public route, 64×48, pad 5 | start (43.9, 20.1) |

Swift's `points` (C-188) are `d`'s pairs in order: `projectRoute(google)`
→ (99.7, 100), (87.8, 53.7), (0.3, 0); the skip row → (0, 10), (10, 10),
(10, 0); the empty inner box → (5, 5) alone.

#### 5.1.10 `hash32`, `importRkey` (`v1.mjs`, `v2c.mjs`; 01's cross-check)

`hash32`: `''`, null, undefined → 2166136261; `a` → 3826002220; `foobar`
→ 3214735720; `fit:1` → 3422898537; `fit:2` → 3372565680; `é` →
1812687940; `😀` (two code units) → 3409036472; `gpx:0badf00d` →
2856192109; `fit:a1b2c3d4` → 4150226530;
`gpx:run-morning.gpx:2026-10-20T07:00:00Z` → 122858431.

| `importRkey(sourceId, startedAt)` | Result |
|---|---|
| `gpx:run-morning.gpx:2026-10-20T07:00:00Z`, `2026-10-20T07:00:00Z` | `3myc2qxaj22xz` (01's row) |
| `fit:123456789`, the same | `3myc2qxaj22v3` |
| `x`, 1792479600000 / a `Date` of it / 1792479600000.9 | `3myc2qxaj226b` |
| `x`, `2026-10-20T08:00:00` (no offset: BST) | `3myc2qxaj226b` |
| `x`, `2026-10-20T07:00:00.123Z` | `3myc2qxeb5s6b` |
| `x`, `2026-10-20` (UTC midnight) | `3mybdbwnk226b` |
| `x`, 0 | `222222222226b` |
| `x`, `2255-06-05T23:47:34.740Z` / 9007199254740.999 (the last whole ms whose µs are safe) | `bzzzzzzzz326b` |
| `x`, `2255-06-05T23:47:34.741Z` / 9007199254741 | null (past `Number.MAX_SAFE_INTEGER` µs) |
| `x`, -1 / `nope` / null; `""` or 42 as the id | null |

#### 5.1.11 `importTimes`, `sameWorkout`, `sameDistance` (`v2c.mjs`)

`now` = `2026-10-20T09:00:00Z` unless named:

| `summary` | Result |
|---|---|
| `07:00:00Z` to `07:52:10Z` on 20 Oct | `{ date: "2026-10-20", startedAt: "2026-10-20T07:00:00.000Z", endedAt: "2026-10-20T07:52:10.000Z", createdAt: = startedAt, backfill: false }` |
| `2026-10-17T23:30:00Z` to `2026-10-18T00:20:00Z` | `date` `2026-10-18` (BST), `backfill: true` |
| start `2026-10-18T08:59:59Z` | `backfill: true` (48 h and 1 s) |
| start `2026-10-18T09:00:00Z` | `backfill: false` (exactly 48 h) |
| end before start; end `nope` | `endedAt: null` |
| `2026-01-15T23:30:00Z` | `date` `2026-01-15` (GMT) |
| `2026-10-20T07:00:00.5Z` | `startedAt` `2026-10-20T07:00:00.500Z` |
| start `nope`; `{}`; null | null |
| no `now`; `now` `junk` | `backfill: true` |
| `now` as ms or a `Date` | `backfill: false` |

`sameWorkout(a = { 07:00:00Z, 10000 m }, b)`: `07:01:00Z`, 10200 → true;
`07:01:00.001Z`, 10000 → false; `06:59:00Z`, 9800 → true; same start, 9795
→ false; 10205 → false; 10204.08 → true; `07:00:30Z` with no distance or
0 → true; `nope` → false; `seconds: 10` at 30 s → false; `ratio: 0.05` at
10500 → true; `a` null → false. `sameDistance`: (10000, 10200) true,
(10000, 10201) true, (0, 0) false, (-1, 5) false, (5, `NaN`) false, (100,
98) true, (100, 97.9) false, (5, 5, ratio 0) true.

Epoch milliseconds through `Date` (Swift 6.4.1, Linux):
`Int64((Date(timeIntervalSince1970: ms / 1000).timeIntervalSince1970 *
1000).rounded(.towardZero))` returned `ms` for 2,000,000 random values in
2015 to 2036, and missed for about 4 % of values from 1970 to 2100 (for
example 1091356063327, `2004-08-01T10:27:43.327Z`, and 440526994317,
`1983-12-17T16:36:34.317Z`): the reason for C-181. Against the
built K1.1 (the reconcile, 2026-12-17): over 200,001 Node pairs of a
whole millisecond and its `toISOString()` from 1970 to 2100, that
expression missed 8,742; `ISOTime.string(Date(timeIntervalSince1970: ms
/ 1000))` printed Node's string for all of them, and so did
`ISOTime.string` of `JSDate.parse` of each string.

#### 5.1.12 The Swift cross-check (`dump.mjs`, `swift/main.swift`)

The geometry above (`positions` to `coarseRoute`) was written in Swift and
compiled with Swift 6.4.1 on Linux (`swiftc -O`), then run over 45 tracks:
the five workouts of `run-morning.gpx`, `run-archive.gpx` and `rides.fit`,
and 40 seeded random walks of 200 to 2199 points, 1 to 5 s apart, starting between 60° S and 60° N.
Public, private and coarse polylines: 45 of 45 identical to node's.
`pathDistance`: 42 identical, 3 differing in the last bit (2528.711972084573
against node's 2528.7119720845735). These tracks are
`route-tracks.json` (C-178; 3.7 MB, 54,493 points with string
coordinates), and `WorkoutRouteTests` reads all 45 at K2.1b with the
same results. The last-bit differences are libm's: V8 uses fdlibm, Swift
on Linux glibc, which differ in the last bit for 3.5 %, 3.2 % and 5.9 %
of random `sin`, `cos` and `asin` inputs; near the antipode one ulp of
`asin` grows to 0.19 m (fact 6). No public, private or coarse polyline
differed over K2.1b's 59,085 differential cases.

### 5.2 `GpxReaderTests`, `FitDecoderTests`, `WorkoutFileTests` (`routeParse.js`)

#### 5.2.1 GPX (`v3b.mjs`; bench "parseGpx")

G1, a whole GPX 1.1 (an XML declaration, a `gpxtpx` namespace, metadata
`Morning &amp; run` at `2026-10-20T06:59:00Z`, a trk named
`<![CDATA[Run <1>]]>` of type `running`, a first trkseg of three points
(the third at 0, 0) and a second of two, the first self-closing):

```json
{"format":"gpx","name":"Morning & run","time":"2026-10-20T06:59:00.000Z","workouts":[{"sport":"run","sourceSport":"running","name":"Run <1>","startedAt":"2026-10-20T07:00:00.000Z","endedAt":"2026-10-20T07:00:10.000Z","points":[
 {"lat":51.5,"lon":-0.1,"ele":12.5,"t":1792479600000,"hr":140,"cad":85,"dist":null,"seg":0},
 {"lat":51.501,"lon":-0.1,"ele":13,"t":1792479610000,"hr":150,"cad":86,"dist":null,"seg":0},
 {"lat":51.502,"lon":-0.1,"ele":null,"t":null,"hr":null,"cad":null,"dist":null,"seg":1},
 {"lat":51.503,"lon":-0.1,"ele":null,"t":1792479605000,"hr":null,"cad":null,"dist":null,"seg":1}],"totals":null,"laps":[]}]}
```

(`1<!-- c -->3` reads 13; the 0, 0 point is left out; one point has no
time, so the points stay in file order and the start and end are the
earliest and latest times.)

| Input | Result |
|---|---|
| two trksegs, the second's point earlier | points in time order, seg 1 then 0; start 07:00, end 07:10 |
| `<rte><name>Loop</name>` with two rtepts | one workout `Loop`, 2 points, no times |
| an empty trk and an rte | the rte's workout |
| type `9`, ` 9 ` | sport null, sourceSport `"9"` |
| type `TrailRun`, `EBikeRide`, `E-Bike Ride`, `Mountain Bike Ride`, `cycling`, `Hiking` | run, ride, ride, ride, ride, hike |
| type `yoga`; `""` | sport null, sourceSport `yoga`; both null |
| GPX 1.0 top-level `<time>2026-10-20T06:00:00Z` | `time` `2026-10-20T06:00:00.000Z` |
| `<kml>…`; `<GPX>…`; `''` | `unknown` |
| `<g:gpx>` with prefixed trk, trkseg, trkpt | one workout, one point |
| unclosed trk; `</trkseg>` closing a trk; a document cut inside a tag | `damaged` |
| `<gpx ` (nothing else) | no workouts (then `empty` from `parseWorkoutFile`) |
| `<a:gpx>…</b:gpx>` | read (local names match) |
| name `&#65;&#x42;&#X43;&lt;&GT;&nbsp;&#0;&#x110000;&amp;lt;` | `ABC<>&nbsp;&#0;&#x110000;&lt;` |
| `<ele>&#160;12 </ele>` | `ele` 12 |
| `<trkpt name=' lat="9"' lat="51.5" lon="-0.1">` | `lat` 9 |
| `<trkpt xlat="9" lat = "51.5"  lon="-0.1"/>` | `lat` 51.5 |
| `<trkpt desc="a>b" lat="51.5" …/>` | read |
| `lat="51&#46;5"` | not a number: that point is left out |
| `lat` `0x10`, `1e1`, `+5`, `.5`, `5.`, `0b11`, `0o7`, ` 5 `, `-90` | 16, 10, 5, 0.5, 5, 3, 7, 5, -90 |
| `lat` `Infinity`, `1_0`, `−5`, `""`, `91` | the point is left out |
| a self-closing `<trk/>` inside the open trk | no workouts |
| a trk nested in a trk | one workout, `inner`, its point; the outer's point is lost |
| `<name>a < b</name>` | `a < b` |
| `<!DOCTYPE gpx><?xml-stylesheet x?>` first | read |
| `<!-- open >` never closed | read (a declaration up to its `>`) |
| a trkpt directly in a trk | no workouts |
| `<trkpt … / >` (a space after the slash) | read, not self-closing |
| `<time>` 07:00 then `<extensions><x><time>` 08:00 in one trkpt | `t` 08:00 |
| `<hr>0</hr><cad>-3</cad>` | kept on the point as 0 and -3 |
| a BOM first; `<gpx` then U+00A0 | read |
| `<type>run</type><type></type>` | type null |
| metadata `<name>A</name><name> </name>` | name `A` |

Times (`timeOf`, `TZ=Europe/London`): `2026-10-20T07:00:00` →
06:00:00.000Z; `…07:00:00+02:00` → 05:00:00.000Z; `2026-10-20 07:00:00`
→ 06:00:00.000Z; `…07:00:00.123456Z` → 07:00:00.123Z; `2026-10-20` →
00:00:00.000Z; `Tue, 20 Oct 2026 07:00:00 GMT` → 07:00:00.000Z;
`20/10/2026`, `nope` → null.

**The tokenizer's equivalence and cost** (2.2.2). `check-routes`' last
two groups are the web's own checks of its scanner. "The GPX tokenizer:
the same matches as the expression, on generated text, the samples and
every GPX built here" compares `gpxTokensForTest` with the expression
run with its `g` flag, match for match (each `[index, end, group 1 …
group 5]`, `===` on each, so `''` and `undefined` differ): one fixed
text, `<gpx a="1"><!-- c --><![CDATA[x]]><b/></gpx>`, whose five
matches are a tag, a comment, CDATA, a self-closing tag and a closing
one; 60,000 generated texts (through `parseGpx` too, which throws only
`unknown` or `damaged` on them); every string of up to six characters
over `<`, `a`, `"`, `'`, `>`, `/` and a space, and of up to four pieces
over twelve of the syntax's; the sixteen unmatched texts below at 3 KB;
the harness's samples (`rides.fit` read as Latin-1 text too); and every
GPX `check-routes` and `check-workout-import` build (219,923 texts and
852,515 matches at `d56a583`, none differing; counted in a scratch
copy). "The GPX tokenizer reads in linear time: 300 KB where no `<`
matches, well under a second each" reads sixteen such texts at 30, 60,
120 and 300 KB, each `damaged` (the `<gpx>` left open) in under
1,000 ms. Their counterparts in the port:
`GpxReaderTests.unmatchedTextIsLinear` (eleven such texts at 1 MiB
each, `damaged`, within 20 s in all, and a point read after a MiB of
failed `<`s) and K2.1c's differential (the old and new scanners gave
the same tokens on 2.4 million strings; its verify read 10,000 fuzzed
GPX files against Node 22). The web's sixteen texts hold eight that
test doesn't read (an unclosed `<!--`, `<![CDATA[` or `<?` then `<a`s,
`<a b="` then `<a `s, one long name, `<a/ `, `<a b='x'` with no `>`,
`<a "<a '` alternating); a scratch Swift test on `GpxReader` as K2.1c
built it (Swift 6.4.1, a debug build, 2026-12-18) read all sixteen at
300 KB and 1.2 MB with `GpxReader.parse`, each `damaged` in at most
0.65 s, the time growing with the length, and the 9 MB tag of 2.2.2 as
a file with no workouts. `gpxTokensForTest` has no Swift counterpart:
the port's matches are private to `GpxReader`, so its tests read
through `GpxReader.parse`; `Fixtures/workout-files.json`'s parse heads,
which the export writes unchanged at `d56a583`, are the scanner's
results and the expression's alike.

#### 5.2.2 FIT CRC (`v3d.mjs`)

`fitCrc("123456789")` = 47933 (`0xBB3D`, CRC-16/ARC's check value); `[]`
→ 0; `[0x00]` → 0; `[0xFF]` → 16448; the 12 header bytes `0e 20 54 08 ec
01 00 00 2e 46 49 54` → 3239 (`0x0CA7`, written `a7 0c`).

#### 5.2.3 FIT layouts (`v3c.mjs`; bench "parseFit")

The spec: file_id `{ type 4, manufacturer 1, product 3121, serial
3141592653, time_created 06:59:00Z }`; six run records from 07:00:00Z, 10 s
apart, at 51.5 + 0.0003·i, -0.1, ele 12 + i, hr 140 + i, cad 84 with
fraction 0.5, dist 33.4·i, speed 3.34; four ride records from 07:10:00Z at
51.6 + 0.001·i, -0.2, ele 30, hr 120, cad 88, dist 111.2·i, speed 11.12;
two laps, `{ start 07:00:00, time 07:00:50, elapsed 50, timer 50,
distance 167 }` and `{ 07:10:00, 07:10:30, 30, 30, 333.6 }`; sessions run
(start 07:00:00, time 07:00:50, elapsed 50, timer 49.5, distance 167,
calories 12, hr 142, hrMax 145, cadence 84 + 0.5, ascent 5) and ride
(07:10:00, 07:10:30, 30, 30, 333.6, 9, 120, 121, 88, ascent 0); activity
at 07:10:40, 2 sessions. `encodeFitForTest` of exactly this gives the six
files below.

| Layout | Bytes | SHA-256 (16 hex) | File CRC | Parses as plain |
|---|---|---|---|---|
| plain (header `0e 20 54 08 ec 01 00 00 2e 46 49 54 a7 0c`) | 508 | `7284a85130d8fd2f` | `63 c7` | (this one) |
| big endian | 508 | `98d6632fae22a0e2` | `1c 46` | yes |
| compressed timestamps | 506 | `220668afb8d7a6bc` | `86 cb` | yes |
| developer fields | 532 | `dedb319fc85d4ebc` | `59 c0` | yes |
| 12-byte header | 506 | `752de67d9cc6adcd` | `e4 ec` | yes |
| all four | 532 | `6a9c6d82eaa3407c` | `0a ce` | yes |

The plain parse: `time` and `fileId.timeCreated` `2026-10-20T06:59:00.000Z`;
`activity` `{ timestamp: "2026-10-20T07:10:40.000Z", timer: null, sessions:
2 }`; run `sourceSport` 1, `startedAt` 07:00:00.000Z, `endedAt`
07:00:50.000Z, 6 points, the first `{ lat: 51.50000003166497, lon:
-0.09999996051192284, ele: 12, t: 1792479600000, hr: 140, cad: 84.5, dist:
0, speed: 3.34, seg: 0 }`, the last `{ lat: 51.501499973237514, …, ele:
17, hr: 145, dist: 167 }`, totals `{ distance: 167, elapsed: 50, timer:
49.5, moving: null, ascent: 5, hr: 142, hrMax: 145, cadence: 84.5,
calories: 12 }`; ride 07:10:00 to 07:10:30, 4 points. The bench's own
two-session file: run totals `{ distance: 5012.34, elapsed: 1800, timer:
1795.5, moving: null, ascent: 42, hr: 151, hrMax: 178, cadence: 84.5,
calories: 412 }`, 361 points each, every compressed timestamp exact.

#### 5.2.4 FIT failures and files (`v3c.mjs`, `v3d.mjs`; bench)

| Bytes | Result |
|---|---|
| `badCrc` | `damaged` |
| a header CRC byte flipped | `damaged` |
| header CRC set to 0 (file CRC not fixed) | `damaged` (the file CRC covers the header) |
| `v3d.mjs`'s two-record file, header CRC set to 0 and its file CRC recomputed | read (its one workout) |
| the same file with its file CRC set to 0 | `damaged` |
| the plain file less its last 3 bytes; less 20 | `damaged` |
| 11 bytes; 4 bytes; 40 bytes of 7; byte 8 changed to `/` | `unknown` |
| the first 12 or 14 bytes alone | `damaged` |
| the plain file plus `01 02 03` | read (2 workouts) |
| the first definition's header byte changed to a data header for local 9 | `damaged` |
| two files chained (the second with serial 7) | 4 workouts; `time` from the first file |
| the plain file twice | 4 workouts: run (12 points, 2 laps), run (12, 2), ride (8, 2), ride (8, 2) |
| `time_created` 1990-01-01 (relative) | `time` null |
| records only (the six run records) | one workout: sport, sourceSport, totals null, 07:00:00 to 07:00:50, 6 points |

Hand-built files (the adversarial pass's `f3.mjs` to `f6.mjs`, and for
the last three rows the second adversarial pass's `e2.mjs` and `c5.mjs`, not the
bench; t0 = 1161414000 FIT seconds, 2026-10-20T07:00:00Z, t0 % 32 = 16;
two records at t0 and t0 + 10 unless said):

| Bytes | Result |
|---|---|
| a session `start_time` declared float64 holding 1e300; a valid start with a float64 `total_elapsed_time` of 1e13 s; a file_id `time_created` float64 1e300; an activity `timestamp` float32 3e38 | the JS throws a `RangeError` ("Invalid time value", no `code`); `previewFile` → `damaged`; Swift `.damaged` |
| a session (run) with a float64 `start_time` of 3e11 and a float64 elapsed of 1000 s | `startedAt` `+011496-08-14T05:20:00.000Z`, `endedAt` `+011496-08-14T05:36:40.000Z`; preview problem `no-figures` (no distance), rkey null (`importRkey` is null past 2255) |
| a session (run, `start_time` t0, distance 5000 m) with a float64 elapsed of −1e11 s | `endedAt` `-001143-12-04T21:13:20.000Z`, 0 points; preview `sourceId` `fit:dd942c79`, rkey `3myc2qxaj222c`, problem null; `importTimes` drops the end (before the start) |
| one record with a float64 timestamp t0 + 0.25, then two compressed records, offsets 5 and 12; 0 and 7; 16 and 23 | point times t0 + 0.25, t0 + 21, t0 + 28; t0 + 0.25, + 16, + 23; t0 + 0.25, + 32, + 39 |
| an untimed session (no `start_time`; run) whose float64 `timestamp` is 1e300 | a `RangeError`; `previewFile` → `damaged`; Swift `.damaged` |
| an untimed session (run) whose float64 `timestamp` is 3e11 | `startedAt` `2026-10-20T07:00:00.000Z` (its first record), `endedAt` `+011496-08-14T05:20:00.000Z`, 2 points; preview `sourceId` `fit:dd942c79`, rkey `3myc2qxaj222c`, problem null; `importTimes` (now 09:00Z) keeps the end, so the web writes it, and so does iOS (C-115, 2.2.6) |
| a lap whose float64 `start_time` and `timestamp` are 1e300 before a timed session (start t0, elapsed 10 s); a timed session whose float64 `timestamp` is 1e300 | read: 07:00:00.000Z to 07:00:10.000Z, 2 points (the lap starts outside the session: no laps); neither time is printed |

#### 5.2.5 Summaries of FIT workouts (`v3c.mjs`)

| Workout | `summarise` |
|---|---|
| plain run | `{ sport: run, sportNamed: true, startedAt: 07:00:00.000Z, endedAt: 07:00:50.000Z, distance: 167, moving: 49.5, elevation: 5, hr: 142, hrMax: 145, cadence: 169, cadenceUnit: spm, calories: 12, points: 6 }` |
| plain ride | `{ ride, true, 07:10:00.000Z, 07:10:30.000Z, 333.6, 30, 0, 120, 121, 88, rpm, 9, 4 }` |
| records only (no tracker sport; with `sport: 'run'` the cadence is 169 spm) | `{ null, false, …, distance: 167, moving: 50, elevation: 4, hr: 142.5, hrMax: 145, cadence: null, cadenceUnit: null, calories: null, points: 6 }` |

`sourceId`: both sessions `fit:fdd4a162` (parts `1|3141592653|2026-10-20T06:59:00.000Z`);
rkeys `3myc2qxaj22ia`, `3myc3cth2k2ia`; public routes null (167 m and 333.6
m are too short); private `_riyH~oRkH?` and `` _c}yH~`f@wQ? ``. Without a
serial (manufacturer 255): `fit:08fe1003` and `fit:ce4a8c82` (parts
`255|2026-10-20T07:00:00.000Z`, then the ride's start).

#### 5.2.6 Session order (`v3f.mjs`)

Records at 0, 10, 20, 100, 110, 300 and 310 s after 07:00:00Z; sessions in
file order; each result as `[sport, start, end, points]`:

| Sessions | Workouts |
|---|---|
| run (start 300), ride (no start), swim (start 100) | run 07:05:00–07:05:20, 2; ride null–07:05:30, 0; swim 07:01:40–07:02:00, 2 |
| run (300), ride (100), swim (no start) | ride 07:01:40–07:02:00, 2; run 07:05:00–07:05:20, 2; swim null–07:05:30, 0 |
| run (no start), ride (100), swim (0) | run 07:00:00–07:00:50, 7; swim 07:00:00–07:00:20, 3; ride 07:01:40–07:02:00, 2 |
| both sessions of 5.2.3 without a start | run 07:00:00–07:00:50 with all 10 records; ride null–07:10:30, 0 |

#### 5.2.7 `summarise` by hand (`v3e.mjs`; bench "summarise")

Points at `(51.5 + 0.0001·i, -0.1)`, `t` = 07:00:00Z + i s unless named:

| Case | Result |
|---|---|
| elevations 10, 11, 11.9, 12.5, 12, 10.4, 10.6, 13, 13, 15.5 | `elevation` 7.6 |
| one elevation | null |
| 10 s moving, 15 s standing, 5 s moving, 8 s standing, 3 s moving | `moving` 26 |
| two segments, the second starting 99 s after the first ends | `moving` 2; `distance` 22.239016047444842 |
| four timed points with no position and no dist | `moving` 3; `points` 0 |
| 13 points 111 m apart whose `dist` says 0.1 m a second | `moving` null (all slow, over 10 s); `distance` 1.2000000000000002 (the largest `dist`) |
| cad 80 and 90, sport run, walk, hike / ride / row / swim, none | 170 spm / 85 rpm / 85 spm / null |
| the track's own `ride`, sport `run` | 80 rpm |
| totals cadence 0, a point cad 80, ride | 80 |
| hr 0, 150, 161 | `hr` 155.5, `hrMax` 161; totals hr 0 → `hr` 0 |
| points in order 5 s, 1 s, 3 s, no track times | `startedAt` 07:00:05.000Z, `endedAt` 07:00:03.000Z (first and last, not min and max) |

The bench's paused GPX run: `moving` 1895 (990 + 400 + 5 + 200 + 300: the
60 s stop and the segment gap left out, the 5 s stop kept), cadence 170
spm, calories null; a ride with no extensions: cadence, hr, hrMax and
elevation null, `moving` 490.

`sportNamed` with no `sport`, by `sourceSport`: 0 false, 255 false, 3 true,
1.5 false, `"12"` false, `" "` false, `"Yoga"` true, none false; with
`sport` run: true.

`importProblem`: `{}` → `no-start`; `startedAt: "x"` → `no-start`; a
start alone, or with distance and moving 0 → `no-figures`; with `moving: 1`
or `distance: 1` → null.

#### 5.2.8 `sourceIdOf`, `sportFromFit` (`v3e.mjs`)

| Call | Result |
|---|---|
| GPX, time `2026-10-20T06:59:00.000Z`, points (51.5,-0.1, no time), (51.6,-0.1, 07:00) | `gpx:2e2b67bb` (parts `2026-10-20T06:59:00.000Z\|2026-10-20T07:00:00.000Z\|51.50000\|-0.10000`) |
| GPX, no times, a point at (1.000005, 2.123456789) | `gpx:a924acdb` (parts `\|\|1.00001\|2.12346`) |
| GPX, no points; format `kml` | null |
| GPX, no file time, one point (51.5,-0.12) at time 0 | `gpx:6746f0f1` (parts `\|1970-01-01T00:00:00.000Z\|51.50000\|-0.12000`; read as "no time" it would be `gpx:9fd81138`, `plan.gpx`'s id) |
| GPX, no times, a point at (-0.000001, 1.000005) | `gpx:64f76cf8` (parts `\|\|-0.00000\|1.00001`) |
| GPX, no times, a point at (-0, -0.000004) | `gpx:e556b6fc` (parts `\|\|0.00000\|-0.00000`) |
| FIT, no fileId, no start | null |
| FIT, no fileId, start 07:00:00.000Z | `fit:dd942c79` (parts `\|2026-10-20T07:00:00.000Z`) |
| FIT, manufacturer 1, serial 0, created 06:59:00.000Z | `fit:93e5611d` (parts `1\|0\|2026-10-20T06:59:00.000Z`) |

`sportFromFit`: 1 run, 2 ride, 5 swim, 11 walk, 15 row, 17 hike; 0, 3,
255, 1.5, `NaN`, null, `true` → null; `running`, `Running`,
`" trail running "` (with its spaces), `TrailRun`, `VirtualRun`, `treadmill_running`, `RUNNING`,
`run` + U+00A0 → run; `EBikeRide`, `E-Bike-Ride`, `mountain-biking`,
`MountainBikeRide`, `GravelRide`, `bi` + U+212A + `ing` → ride;
`EMountainBikeRide`, `Workout` → null; `Swim`, `open water swimming` →
swim; `Walk` walk; `Hike` hike; `Rowing`, `IndoorRowing` → row.
`constructor`, `CONSTRUCTOR`, `__proto__` → nil in Swift, and null on
the web since #175 (`42a9fe7`; at `2ac5180` the JS returned an
`Object.prototype` member; `v3a.mjs`). Swift: `true` has no form
(`SourceValue` is a number or a string), and format `kml` none
(`WorkoutFileFormat` is GPX or FIT).

#### 5.2.9 `parseWorkoutFile`, `fileProblemLine` (`v3c.mjs`, `v3d.mjs`)

FIT bytes and an `ArrayBuffer` → fit, 2 workouts; GPX bytes with a BOM →
gpx, 1; a GPX string → gpx, 1; `<gpx></gpx>` → `empty`; a FIT with only a
file_id → `empty`; null, 42 → `unknown`; `<gpx>` + `0xFF` + `</gpx>` as
bytes → `empty`. Swift: an `ArrayBuffer`, `null` and `42` have no form;
`Data` (a slice whose indices don't start at 0 included) stands for the
buffer, and `Data()` and `.text("")` are `unknown`.

`fileProblemLine`: (`morning.fit`, damaged) → `Couldn’t read morning.fit:
it’s damaged or incomplete.`; (`big ride.gpx`, too-big) → `Couldn’t read
big ride.gpx: it’s too big to read in this browser.`; (`""`, empty) →
`Couldn’t read this file: it holds no workouts.`; (`"  "`, unknown) and
(null, `nope`) → `Couldn’t read this file: it isn’t a GPX or FIT file.`;
(` x.gpx `, none) → `Couldn’t read x.gpx: it isn’t a GPX or FIT file.`

### 5.3 `WorkoutFileReaderTests` (`routeFiles.js`)

`sniffFormat` (`v3d.mjs`; the bench's sniff group): `.FIT` at byte 8 named
`a.gpx` → fit; the same head cut to 11 bytes named `a.bin` → null;
`<?xml`, `<?XML` → gpx; BOM + space, LF, tab, CR + `<gpx>` → gpx; `<GPX`,
`<gpx:gpx` → gpx; `<g:gpx` named `x.GPX` → gpx (by the name); a comment
first named `x.txt` → null, named `Run.GPX` → gpx; U+00A0 then `<gpx` →
null; `<?xm` → null; `abc` named `ride.FIT` → fit, `ride.fit.gz`, `ride`,
`a.`, `a.g px`, `a.gpx` + `é` → null; an empty head named `a.gpx` → gpx
(the reader says `empty` before sniffing); no head named `a.fit` → fit.

`readWorkoutFiles` (`check-workout-import`'s group "readWorkoutFiles"),
seven files in order: `run.gpx` (1 workout), `rides.fit` (2), `rides.fit`
renamed `renamed.gpx` (read as FIT, the same rkeys), a text file named
`notes.txt` with a GPX type (`unknown`), an empty `empty.gpx` (`empty`), a
GPX cut short `broken.gpx` (`damaged`), a planned route `plan.gpx` (one
workout, problem `no-start`): one answer per file, in order. Previews
carry exactly `index, summary, sourceId, rkey, problem, route` and the
summary exactly `SUMMARY_KEYS`; nothing in what comes back holds a point, a time but
`startedAt` and `endedAt`, or a name (the bench's leak checks).
`MAIN_THREAD_MAX_BYTES` = `{ gpx: 6291456, fit: 1048576 }` and the
too-big cases are web only (C-177): the Swift suite asserts instead
that a 7 MiB GPX reads.

### 5.4 The worker's `previewFile` and the sample files (`v3d.mjs`)

Shapes: keys `index, summary, sourceId, rkey, problem, route`; summary keys
as `SUMMARY_KEYS`; null → `{ problem: unknown }`; `hello` → `unknown`;
`<gpx><trk>` → `damaged`; `<gpx></gpx>` → `empty`. Swift: `previewFile(null)`
has no form; `Data()` is `unknown`, and the reader's nil bytes (`readBody`
failing) `damaged`.

The four samples, with the tracker's sport `run` for the GPX files and
`ride` for `rides.fit` (summaries are the same with routes off, public and
private):

| File, workout | Summary | sourceId, rkey | Public route | Private route |
|---|---|---|---|---|
| `run-morning.gpx` #0 | run, named, 2026-10-17T08:20:00.000Z to 09:02:30.000Z, distance 8399.87057376107, moving 2550, elevation 68.7, hr 152.94788858939802, hrMax 155, cadence 170.0305480682839 spm, calories null, 1113 points | `gpx:e9e5dece`, `3my2ntain22b5` | 413 chars, 112 points, `trimmed` 500, `hash32` 1027044580, starts `an_yGhpz_EaBEeB?aBBgBJyA` | 377 chars, 99 points, `hash32` 1421313812, starts `_m~xG~zz_EsDwAaDgAcD}@uC` |
| `run-archive.gpx` #0 | run, 2026-09-18T07:30:00.000Z to 08:04:00.000Z, 6400.05074645355, 2040, 53.599999999999994, 148.9568261376896, 151, 168 spm, 857 points | `gpx:297cf3d5`, `3mvrnj545k2nb` | 292, 79, 1964384162, `ml_yGnl{_EqCtBuBlBiBvB_B` | 363, 97, 1774813383, `_m~xG~zz_E}MrFkHfDsBfAoB` |
| `run-archive.gpx` #1 | run, 2026-09-25T07:30:00.000Z to 08:18:00.000Z, 9000.538774519848, 2880, 89.9, 151.02, 153, 167.94 spm, 1200 points | `gpx:d59dd311`, `3mwdarldfk2mh` | 428, 115, 429502229, `ca_yGbb\|_EyCvH_ApC{@lCs@` | 414, 109, 1543011883, `_m~xG~zz_EcGbOqIbSwBnFiC` |
| `rides.fit` #0 | ride, 2026-10-17T14:00:00.000Z to 14:55:00.000Z, 24603.41, 3300, 180, hr 139, hrMax 141, 86 rpm, calories 578, 3033 points | `fit:ad8d0f79`, `3my3at7ha226x` | 758, 197, 3126089469, `cj_yGhd\|_EkFlKwFxLsFpMwF` | 751, 194, 912602111, `` _m~xG~zz_EiCjDsC`EiCzDqC `` |
| `rides.fit` #1 | run, 15:00:00.000Z to 15:26:00.000Z, 5100.31, 1560, 25, 158, 160, 172 spm (the session's 86 doubled), 325, 680 points | `fit:ad8d0f79`, `3my3e6ioj226x` | 243, 64, 2309783892, `` ul~xGnk\|_EZxE\vD\xC`@jCd `` | 326, 89, 3882921992, `_m~xG~zz_EWfCSjCKxCExC@z` |
| `broken.gpx` | `{ problem: "damaged" }` for every setting | | | |

Parse heads: `run-morning.gpx` name `Morning run`, time
`2026-10-17T08:20:00.000Z`, one trk `Morning run` of type `running`;
`run-archive.gpx` name `Runs`, time `2026-09-25T08:18:00.000Z`, two trks;
`rides.fit` fileId `{ type: 4, manufacturer: 255, product: 1, serialNumber:
3141592653, timeCreated: "2026-10-17T15:26:00.000Z" }`, activity `{
timestamp: "2026-10-17T15:26:00.000Z", timer: null, sessions: 2 }`, one lap
per session. Every sample sniffs as its extension says.

### 5.5 `WorkoutTests` (`workout.js`)

The trackers are `check-workouts.mjs`'s `workout(sport, { keys, extra,
fieldExtra })`: `at://did:plc:me/to.atpota.tracker.dataset/3kw<sport>`,
substrate dataset, the sport's `workoutColumns`, public. A row is
`row(date, metres, secs, other)`: distance stored as `Math.round(metres *
1000)`, moving in whole seconds, `other` stored as given. `M` and `I` are
`system: .metric` and `.imperial` passed in; the viewer is not the owner
unless a case says so. A JS input with no Swift spelling (a number where
Swift takes text, a string where it takes a number, a non-object record)
is left out or given as the caller's conversion.

#### 5.5.1 The vocabulary (`w1.mjs`; bench "the sports: their order, words and figures", "the lexicon: entryMode and sport are the model’s…", "units.js’s sport table is workout.js’s")

- `entryModes` `[generic, workout]`; `keys` `[distance, moving,
  elevation, hr, hrMax, cadence, calories]`; `sportIds` `[run, ride, swim,
  walk, hike, row]`; `maxMoving` 359999; `routeVisibilities` `[public,
  private]`. `entryModes` and `sportIds` equal the dataset lexicon's
  `entryMode` and `sport` knownValues and the challenge `#template`'s (01's
  `FormEntryMode` and `SportID`, in order).
- `sports`: every value of 2.5.1's table; `fallback` as 2.5.1. Swim's and
  row's `distanceDisplay` equal 07's `Units.sportDistanceUnits` (the
  bench's parity group).
- `fields`: 2.5.2's seven definitions, cadence with unit nil.
- `isSport`: true only for `run` among `run`, `Run`, `" run"`, `kayak`,
  nil, `constructor`, `__proto__`, `toString`. `getSport`: `row` → row;
  `kayak`, `constructor`, `""`, nil → nil.
- `countWords(n, sport)`: (3, run) "3 runs"; (1, ride) "1 ride"; (0,
  swim) "0 swims"; (1200, row) "1,200 rows"; (2, kayak's fallback) "2
  workouts"; (1.5, run) "2 runs"; (0.4, run) "0 runs"; (−3, run) "0 runs";
  (7, hike) "7 hikes" (the JS's `'7'`); (nil, run) "0 runs"; (NaN, walk)
  "0 walks"; (2.5, run) "3 runs"; (1, fallback) "1 workout"; (1e6, run)
  "1,000,000 runs".

#### 5.5.2 The holder (`w1.mjs`; bench "isWorkout, sportOf, orderedColumns and isMovingField")

`isWorkout` over `WorkoutSubject(jsObject:)`:

| Subject | isWorkout |
|---|---|
| `{ uri, value: { entryMode: "workout", sport: "run" } }` | true |
| `{ entryMode: "workout", sport: "run" }` | true |
| `{ substrate: "dataset", config: { entryMode: "workout", sport: "swim" } }` | true |
| `{ substrate: "dataset", config: { entryMode: "generic" }, entryMode: "workout" }` | false |
| `{ substrate: "dataset", config: { sport: "run" }, entryMode: "workout" }` | true |
| `{ substrate: "game", value: { entryMode: "workout" } }` | false |
| `{ substrate: "number", entryMode: "workout" }` | false |
| `{ substrate: "dataset", value: { entryMode: "workout" } }` | true |
| `{ substrate: "", value: { entryMode: "workout" } }` | true |
| `{ value: { entryMode: "generic" } }`, `{ value: { entryMode: "Workout" } }` | false |
| `{ value: [], entryMode: "workout" }`, `{ value: null, entryMode: "workout" }` | true |
| `{ config: { entryMode: null }, entryMode: "workout" }` | false |
| nil | false |

`sportOf` with the stored sport `ride`, `kayak`, none, `Run`, `" run "`
→ ride, then the fallback four times; a plain form → nil.
`storedSportOf` with `ride`, `" kayak "`, `"   "`, `5`, none → `ride`,
`kayak`, nil, nil, nil; a plain form holding `sport: "run"` → nil.

#### 5.5.3 The columns (`w1.mjs`; bench "the columns: fixed keys and types, as the record writes them")

- `isWorkoutKey`: `distance`, `hrMax` true; `HR`, `value`, nil,
  `constructor` false.
- `columnsOffered`: all seven for every sport and the fallback, but a swim
  (no cadence).
- `workoutField("cadence", _)` for run, ride, swim, walk, hike, row, the
  fallback: unit `spm`, `rpm`, nil (no column), `spm`, `spm`, `spm`,
  `spm`. `workoutField("nope", run)` nil.
- `workoutColumns(sport)` with no keys: the sport's `defaultColumns` as
  record objects, e.g. run → `{ key: distance, label: Distance, type:
  number, dimension: distance, unit: m, scale: 3 }`, `{ moving, "Moving
  time", duration, unit s, scale 0 }`, `{ elevation, "Elevation gain",
  number, dimension elevation, m, 3 }`, `{ hr, "Average heart rate",
  number, bpm, 0 }` (no `dimension` key on moving and hr); ride adds `{
  cadence, Cadence, number, rpm, 0 }`. Ride with `[calories, distance,
  nope, cadence]` → distance, cadence (`rpm`), calories, in key order;
  run with `[]` → `[]`.
- `orderedColumns` over fields `[calories, hr, distance]` (ride columns,
  reversed), `{ key: gear, label: Gear, type: text }`, null, `"x"`, `{
  key: distance, label: Dup, type: number }`: a workout → `distance:Distance`,
  `hr:Average heart rate`, `calories:Calories`, `gear:Gear` (the second
  distance and the non-objects dropped); the same fields on a plain form
  → `calories`, `hr`, `distance`, `gear`, `distance:Dup` (record order,
  the duplicate kept); a workout with no `fields` → `[]`.
- `isMovingField` on the run: `{ key: moving, type: duration }` true; `{
  key: moving }`, `{ moving, number }`, `{ moving, "" }` false; a plain
  form's `{ moving, duration }` false; nil false; `{ distance, duration }`
  false.

#### 5.5.4 Moving time (`w1.mjs`, `w2.mjs`; bench "parseMoving: its forms and its refusals", "timeUnitSeconds and movingUnitSeconds…")

- `timeUnitSeconds`: `min`, `m`, `" Mins "`, `min.` → 60; `MIN..` → nil;
  `hrs.`, `h`, `H`, `hour`, `hours` → 3600; `s`, `sec`, `secs`, `second`,
  `seconds` → 1; `ms`, `""`, nil, `km`, `laps`, `.` → nil; `h.` → 3600.
- `movingUnitSeconds` of a column with unit `s` 1, `min` 60, `m` 60, `""`
  1, `laps` 1, none 1, nil column 1, `Hours` 3600.
- `parseMoving` reads: `52` 3120; `52.5` 3150; `5:30` 330; `05:30` 330;
  `52:10` 3130; `1:02:05` 3725; `1:2:5` 3725; `0:45` 45; `" 52:10 "`
  3130; `1h 05m` 3900; `1h` 3600; `52 min` 3120; `45s` 45; `1 hour 2
  minutes 5 seconds` 3725; `90m` 5400; `1.5h` 5400; `2:00:00` 7200; `0.5`
  30; `0.01` 1; `1h5m` 3900; `1 h` 3600; `1hr 30min` 5400; `1.25 hours`
  4500; `2h 0.5m` 7230; `0.6s` 1; `99:59:59` 359999; `5999` 359940;
  `5999.99` 359999; `0:0:1` 1; `00:00:30` 30; `1H 2M` 3720; `1h 2m 3s`
  3723; `61m` 3660; `1m 61s` 121; `3600s` 3600; `359999s` 359999; `1:2`
  62; `12:3` 723; `0:59:59` 3599; `99:59` 5999; `"5:30:00 "` 19800.
- `parseMoving` refuses (nil): `0.008`, `0.4s`, `H`, `360000s`, `52.`,
  `.5`, `+52`, `1e2`, `1:60`, `100:00`, `1 h 2`, `""`, `"   "`, nil, `0`,
  `0:00`, `-5`, `-5:00`, `5:75`, `1:75:00`, `5:`, `:30`, `1:2:3:4`, `abc`,
  `5 km`, `10m 1h`, `1h 1h`, `100:00:00`, `6000`, `Infinity`, `52,10`,
  `5::30`, `1h 30`, `h1`, `1 hour hour`, `m`, `1ms`, `1h2`, `0h`, `0m 0s`.
  The JS's number inputs, as their `jsNumberString`: `52` 3120, `52.5`
  3150, `0` nil, `-1` nil, `3130` 187800 (minutes).
- `movingText`: 3130 "52:10"; 330 "5:30"; 3725 "1:02:05"; 59.6 "1:00";
  59.4 "0:59"; 1 "0:01"; 60 "1:00"; 3599 "59:59"; 3600 "1:00:00"; 359999
  "99:59:59"; 360000 "100:00:00"; 86399 "23:59:59"; 0, nil, −5 `""`.
- 04's `parseClock`, as `parseMoving` relies on it: `5:30` 330; `5` 300;
  `5:30 /km` nil; `0` nil; `52.5` 3150; `1:02:05`, `1:2:5`, `01:02:05`
  3725; `5:60` nil; `60:00` 3600; `100:00:00` 360000; `1:60:00` nil.

#### 5.5.5 Pace and speed (`w2.mjs`; bench "paceOf and speedOf, every sport, metric and imperial")

- `paceDistance` and `paceUnitText`, metric | imperial: run, ride, walk,
  hike and the fallback `km 1` "/km" | `mi 1` "/mi"; swim `m 100` "/100 m"
  | `yd 100` "/100 yd"; row `m 500` "/500 m" | the same. The JS's invalid
  system reads as metric (the caller's `?? .metric`); an omitted one is
  the viewer's (`paceDistanceFor('run')` with an imperial viewer `mi 1`,
  `paceUnitText('swim')` "/100 yd", `weeklyDistanceGoal('run')` 19312128;
  with `null` passed: `km 1`, 20000000).
- `paceOf(seconds: 3130, metres: 10200)`, metric | imperial: run, ride,
  walk, hike and the fallback "5:07 /km" | "8:14 /mi"; swim "0:31 /100 m"
  | "0:28 /100 yd"; row "2:33 /500 m" | the same. A swim 1680 s over
  1500 m "1:52 /100 m" | "1:42 /100 yd", bare "1:52"; a row 1250 s over
  5000 m "2:05 /500 m" | the same.
- `paceOf` is `""` for (0, 1000), (100, 0), (nil, 1000), (1000, nil),
  (−100, 1000). Per km, metric: 299.5 s "5:00 /km", 299.4 "4:59 /km",
  3599.6 "1:00:00 /km", 36000 "10:00:00 /km".
- `speedOf`: (3600, 24300) "24.3 km/h" | "15.1 mph", bare "24.3"; (3600,
  30000) trimmed "30 km/h", not "30.0 km/h"; (3540, 25123.45) "25.5
  km/h"; (0, 1000) and (3600, nil) `""` (the JS's `''` inputs are nil).

#### 5.5.6 Reading a row (`w3.mjs`; bench "rowFigure and rowReading: a row in one line, in the viewer’s units")

The run row is `row(2026-10-12, 10200, 3130, { hr: 148, elevation: 85000
})`.

- `rowReading(run, r, M)`: distance 10200, moving 3130, figure pace,
  distanceText "10.2 km", movingText "52:10", figureText "5:07 /km",
  others `[elevation "Elevation gain" "85 m", hr "Average heart rate"
  "148 bpm"]`, text "10.2 km · 52:10 · 5:07 /km". With `I`: "6.34 mi",
  "8:14 /mi", others "279 ft" and "148 bpm", text "6.34 mi · 52:10 · 8:14
  /mi". The row as its `fields` array or its `value` reads the same.
- `rowFigure`, metric | imperial: 10000 m in 3000 s "10 km · 50:00 · 5:00
  /km"; a ride 24300 m in 3600 s "24.3 km · 1:00:00 · 24.3 km/h" | "15.1
  mi · 1:00:00 · 15.1 mph"; a swim 1500 m in 1680 s "1,500 m · 28:00 ·
  1:52 /100 m" | "1,640 yd · 28:00 · 1:42 /100 yd"; a row 5000 m in 1250
  s "5,000 m · 20:50 · 2:05 /500 m" | "5,468 yd · 20:50 · 2:05 /500 m"; a
  walk 4000 m in 2700 s, metric, "4 km · 45:00 · 11:15 /km"; a hike 15300
  m in 16200 s, imperial, "9.51 mi · 4:30:00 · 28:24 /mi"; a stored sport
  `kayak` reads as the run's line.
- Halves: distance only "10.2 km"; moving only "52:10"; 0 m with 3130 s
  "0 km · 52:10"; 10200 m with 0 s "10.2 km"; 0.0004 m (stored 0) with 1
  s "0 km · 0:01".
- Others only: `{ hr: 148, calories: 420 }` "Average heart rate 148 bpm ·
  Calories 420 kcal" (the run has no calories column: `holderOf` lends
  it); a ride with every column and only `{ elevation:
  120500, hr: 140, hrMax: 171, cadence: 88, calories: 650 }` "Elevation
  gain 121 m · Average heart rate 140 bpm · Maximum heart rate 171 bpm ·
  Cadence 88 rpm · Calories 650 kcal"; the same ride with 24300 m, 3600 s
  and hr 140.4, imperial, others "395 ft", "140.4 bpm", "171 bpm", "88
  rpm", "650 kcal". An hr column at scale 1 holding 1484 "Average heart
  rate 148.4 bpm"; hr 148.456 at scale 0 "Average heart rate 148.46 bpm";
  a calories column with unit `""` holding 1234 "Calories 1,234".
- Values: `"10200000"` and `"3130"` as strings read "10.2 km · 52:10 ·
  5:07 /km"; `{ distance: "x" }`, `{ moving: null }`, `{ hr, text: "150"
  }` read `""`; two `distance` values 5000000 then 9000000 read "5 km"
  (the first); an empty row `""`; a plain form nil.
- Columns: a `moving` column with unit `min` holding 52 "10.2 km · 52:00 ·
  5:06 /km"; unit `h` at scale 2 holding 87 "10.2 km · 52:12 · 5:07 /km";
  a run with only the distance column on still reads "10.2 km · 52:10 ·
  5:07 /km". Distance pinned to `mi` (`unitOverride`): the owner reads
  "6.34 mi · 52:10 · 5:07 /km" (the pace stays the system's), anyone else
  "10.2 km · 52:10 · 5:07 /km".
- Rounding: 10050 m in 3000 s "10.05 km · 50:00 · 4:59 /km"; 1005 m in
  300 s "1.01 km · 5:00 · 4:59 /km".
- `rowDistance(fields:)` (`fin.mjs`, as the JS's `rowReading(run, {
  value: { fields } }).distance`): `[distance 10200000]` 10200;
  `[distance "10200000"]` 10200; `[distance 0]` 0 (not nil); `[]` nil;
  `[distance "x"]`, `[distance null]`, `[{ key: distance, text: "10" }]`
  nil; `[distance 5000000, distance 9000000]` 5000 (the first);
  `[moving 3130]` nil; 1020000 on a run whose distance column says scale
  2 → 1020 (always scale 3, whatever the column says); the same fields on
  a swim → 10200. A value that is not a number reads as JS `Number` reads
  it (01's `jsNumber`): `[distance []]` 0, `[distance ""]` 0, `[distance
  true]` 0.001 (`fin.mjs` was silent on these; checked with Node at
  `ddecb23` in the adversarial pass). The JS's non-workout tracker gives null; the Swift
  function takes no tracker (its callers hold a workout, 3.7).

#### 5.5.7 Bests (`w3.mjs`)

`RUNS` (the bench's): `row(2026-09-28, 8000, 2520)`, `(2026-10-05, 21100,
6900, { hr: 151 })`, `(2026-10-11, 6000, 1860)`, `(2026-10-12, 10200,
3130, { hr: 148, elevation: 85000 })`, `(2026-10-14, 5000, 1500)`,
`(2026-10-14, 3000, 960)` at 18:00, `(2026-10-17, 9300, 2950)`.

- `workoutBests(run, RUNS, M)`: longest `{ metres: 21100, text: "21.1
  km", date: "2026-10-05" }` (the 10-05 row); fastest `{ figure: pace,
  text: "5:00 /km", date: "2026-10-14" }` (the 5000 m row, not the 18:00
  one at 5:20). Imperial: "13.11 mi", "8:03 /mi". A ride over 24300 m
  and 30000 m, an hour each, imperial: fastest "18.6 mph".
- Two equal rows on 10-01 and 10-02: both bests are 10-01's. `[]` → `{
  longest: nil, fastest: nil }`; a plain form → nil. One row with a
  distance and no moving time: longest "5 km", fastest nil. A row with no
  `date`: longest's date nil.

#### 5.5.8 Metrics and the weekly goal (`w4.mjs`; bench "defaultMetrics…", "metricsForSport…", "weeklyDistanceGoal…")

- `defaultMetrics`: exactly 2.5.6's four objects per sport (keys in that
  order). Run: `this-weeks-distance` "This week’s distance", `pace-this-month`
  "Pace this month", `longest-run` "Longest run", `runs-this-week` "Runs
  this week"; ride: `speed-this-month` "Speed this month" (`field:
  distance, over: moving`), `longest-ride`, `rides-this-week`; swim, walk,
  hike, row: the pace, `longest-<noun>`, `<plural>-this-week` ("Swims
  this week", "Rows this week"); the fallback: `longest-workout` "Longest
  workout", `workouts-this-week` "Workouts this week". Fresh each call.
- `metricsForSport` (from, to):
  - run → ride over the run's defaults with "Longest run" given a reach
    goal (`targetValue` 21097000), plus `{ …this-weeks-distance, key: k,
    label: "My week" }` → labels "This week’s distance", "Speed this
    month" (key `pace-this-month`, `field: distance, over: moving`),
    "Longest run" (kept with its goal), "Rides this week" (key
    `runs-this-week`), "My week" (kept).
  - run → ride, untouched → the third is "Longest ride" with key
    `longest-run`; ride → swim, untouched → "Pace this month" under key
    `speed-this-month`, "Longest swim" under `longest-ride`, "Swims this
    week" under `rides-this-week`; run → kayak → "This week’s distance",
    "Pace this month", "Longest workout", "Workouts this week"; run → walk
    → "Longest walk", "Walks this week"; run → run → unchanged.
  - run → row, one item each: "Runs this week" with no key → key
    `rows-this-week`; with `goal: null` → converted ("Rows this week", key
    `runs-this-week`); label `runs this week` → kept; `{ key: x, label:
    "Runs this week", basis: count, aggregation: count, period: week,
    field: null }` → converted, key `x`; "This week’s distance" with an
    extra key → the default whole (the extra key dropped).
  - Non-object items `[null, 5, "x"]` kept in place; nil → `[]`.
- `weeklyDistanceGoal` `targetValue`, metric | imperial (an invalid
  system as metric): run, walk, hike, fallback 20000000 | 19312128; ride
  100000000 | 96560640; swim 5000000 | 4572000; row 20000000 | 18288000.
  Run, metric, whole: `{ type: reach, basis: field, key: distance,
  aggregation: sum, direction: increase, period: week, scope: current,
  targetValue: 20000000 }`.
- **With 07** (once 07's `TrackerMetrics` and 04's goals exist; W1 and W2
  do not wait for them, so K2.1b left these rows out: they go with the
  item that builds `TrackerMetrics`, the README's K2.4a, after K2.2's
  goals, in its suite or in `WorkoutTests` with a cross-reference): the bench's `NOW` is `2026-10-18T20:20:00Z`. A
  run with its defaults over `RUNS`: "27.5 km", "5:17 /km", "21.1 km",
  "4" (imperial "17.09 mi", "8:30 /mi", "13.11 mi", "4"; values 27500,
  21100 and 4); a swim over 1500 m/1680 s (10-12), 2000/2400 (10-15),
  2500/2900 (10-03): "3,500 m", "1:56 /100 m", "2,500 m", "2" | "3,828
  yd", "1:46 /100 yd", "2,734 yd", "2"; a ride, 24300 m in 3600 s on
  10-13: "24.3 km/h". Each default passes `cleanMetrics` as it is, has
  no `metricProblem`, its label is `suggestedLabel`'s and its key
  `metricKeyFrom(label)`, and the second's `metricKind` is the sport's
  `figure`. `weeklyDistanceGoal(run, metric)` on the run is met by
  `RUNS` (27.5 km), `weeklyDistanceGoal(ride, metric)` is not.

#### 5.5.9 Routes and imports (`w4.mjs`; the four `check-routes.mjs` groups before its last two)

`RUN` is a Running workout with `routes: { visibility: public }`.

- `routesOf`: `RUN`, its value → public; `{ substrate: dataset, config:
  { entryMode: workout, routes: { visibility: private } } }` → private;
  routes absent, `{ visibility: unlisted }`, `"public"`, `{ visibility:
  Public }`, `["public"]` → nil; `{ substrate: number, value: RUN.value }`
  → nil; nil → nil.
- `cleanRoutes(substrate:_:inSpace:)` on `RUN.value`: dataset → the same
  record; routes `{ visibility: private, trim: 900 }` → `{ visibility:
  private }`; routes `{ visibility: public, __proto__x: 1 }` → `{
  visibility: public }`; in a space, routes nil or null, `unlisted`, 7,
  `{}`, substrate number, `entryMode: generic`, substrate nil → the record
  without `routes` (keys `$type, name, inputMethod, entryMode, sport,
  fields`); `{ name: x }` → the same.
- `importSportLine(RUN, summary)` (Swift summaries: `sport`, `sportNamed`):
  ride → "This is a ride."; (nil, named) → "This isn’t a run."; (run,
  named) → nil; (nil, not named) → nil; the JS's `kayak` named is (nil,
  named) → "This isn’t a run.", not named → nil. Stored `kayak` with a
  ride → nil; stored `" ride "` with a ride → nil, with a run → "This is
  a run."; nil summary → nil; (ride, not named) → "This is a ride."; a
  plain form → nil; swim → "This is a swim.".
- `routeLabel(sport, day:, distance:)`: (run, Saturday, 10.2 km) "Route of
  the run on Saturday, 10.2 km"; (ride, Today) "Route of the ride today";
  (swim, Yesterday, 1,500 m) "Route of the swim yesterday, 1,500 m";
  (fallback, 3 Oct) "Route of the workout on 3 Oct"; (run) "Route of the
  run"; (run, today) and (run, " TODAY ") "Route of the run today"; (run,
  Today ago) "Route of the run on Today ago"; (run, "  ", " 5 km ")
  "Route of the run, 5 km"; (fallback, Friday) "Route of the workout on
  Friday"; (hike, "on Monday") "Route of the hike on on Monday";
  (fallback) "Route of the workout".
- `importFields` with `s = { distance: 10200.4, moving: 3130.6,
  elevation: 42.4, hr: 151.3, hrMax: 178, cadence: 169, cadenceUnit: spm,
  calories: 412 }`: `RUN` (distance, moving, elevation, hr on) →
  `[distance 10200400, moving 3131, elevation 42400, hr 151]`; a ride
  with every column and `cadence 88 rpm` → those, `hrMax 178`, `cadence
  88`, `calories 412`; the same ride with `s` (spm) → no cadence.
- One key changed in `s`: moving 359999.4 → 359999; 359999.5 → none; 0.4
  → none; elevation 0 and −0 → 0; −3 → none; distance NaN or Infinity →
  none (the JS's `"10200"` too); 0.0004 → 0; 10200.0005 → 10200001; hr
  151.5 → 152; 0.4 → 0; −150 → none.
- One column on `RUN`, its shape changed: distance `km` scale 2 → `[]`;
  `m` scale 1 → 102004; `m` with no scale → 10200400; no `type` →
  10200400; `type: duration` → `[]`; moving `min` → `[]`; `s` scale 2 →
  313100; scale 2.5 → 3131 (the definition's 0); cadence `spm` → 169; hr
  scale 1 → 1513. A swim with an `spm` cadence column → 169; a kayak's
  `spm` column → 169, and with a summary of 80 `rpm` → `[]`; calories 0
  → `[]`; two distance columns `m` then `km` → 10200400, `km` then `m` →
  `[]`. A plain form, a nil summary → `[]`.
- The bench's own (`check-routes.mjs`): "routesOf: the stored setting,
  on a workout only", "cleanRoutes: delete only, the same record when
  nothing changes", "importFields: the tracker’s columns only, at their
  scale, never a value", "importSportLine and routeLabel". Port them
  whole.

#### 5.5.10 A plain form (bench "a form that isn’t a workout is untouched by every helper")

The run's tracker without `entryMode` and `sport`: `isWorkout` false;
`sportOf`, `storedSportOf`, `rowFigure`, `rowReading`, `workoutBests` nil;
`paceDistance` for it (no sport: the fallback) km 1. The bench's other
asserts in that group (a plain form's metric "5:07 /km", its target
spec, "Longest running", "Rows this week", "10.20 km", and 06's
`itemTracker` gaining no `entryMode`) are 07's and 06's suites. The
bench's "pure" group has no Swift test: 3.1's dependency rules and the
build say it.

### 5.6 `WorkoutImportTests` (`workoutImport.js`)

#### 5.6.1 Fixtures

The bench builds its files in code: `run.gpx` (a 10.2 km loop from
`DOOR` 51.5007, −0.1246, starting `2026-10-17T07:00:00Z`, 627 points 5 s
apart, with height, heart rate and cadence; named "Morning run by the
river", type `running`), `rides.fit` (`encodeFitForTest`: a run from
`2026-10-15T06:30:00.000Z` then a ride from 07:05, two sessions),
`broken.gpx` (cut inside a `trkpt`) and `plan.gpx` (a `rte` with no
times). Its builders use no clock and no random numbers, so the bytes are
fixed: C-178's export writes them to
`Fixtures/WorkoutFiles/import/` and writes `Fixtures/workout-import.json`
with each file's `WorkoutFileResult` for routes off, public and private
and the sports `run` and `ride` (polylines whole), which is what
`importCandidates` takes, and the bench's seven-file `readWorkoutFiles`
run (5.3), both built at S0.8 (2026-12-17). The suite builds the bench's trackers:
`RUNNING` `at://did:plc:me/to.atpota.tracker.dataset/running` (run,
columns distance, moving and hr, routes public unless a case says),
`CYCLING` `…/cycling` (ride, distance, moving, elevation and hr, routes
private, named Cycling) and `SPACE_RUN` in the personal space. `NOW` is
`2026-10-17T18:00:00Z` (a `Date`), the viewer metric.

The previews (`wi.mjs`, routes public, sport run):

| File, workout | rkey, sourceId | Summary |
|---|---|---|
| `run.gpx` #0 | `3my2je6ub22oy`, `gpx:aba02873` | run, named, 07:00:00.000Z to 07:52:10.000Z, distance 10199.95741026328, moving 3130, elevation 28.599999999999998, hr 149.4274322169059, hrMax 159, cadence 170 spm, calories nil, 627 points |
| `rides.fit` #0 | `3mxvgqpd4k2pe`, `fit:c4ef3342` | run, named, 2026-10-15T06:30:00.000Z to 07:00:00.000Z, 5012.34, 1795.5, 42, 151, 178, 169 spm, 412, 361 points |
| `rides.fit` #1 | `3mxvipbzzs2pe`, `fit:c4ef3342` | ride, named, 07:05:00.000Z to 08:05:00.000Z, 25123.45, 3540, 210, 132, 160, 88 rpm, 650, 361 points |
| `broken.gpx` | | problem `damaged` |

#### 5.6.2 The list (`wi.mjs`; bench "importCandidates: the list, its days, figures and what starts checked")

On `RUNNING` (public), `held` and `rows` empty:

| id | fileName | date | day, time, label | figure | note | already | checked | route |
|---|---|---|---|---|---|---|---|---|
| `3my2je6ub22oy` | run.gpx | 2026-10-17 | Today, 08:00, "Today" | 10.2 km · 52:10 · 5:07 /km | nil | nil | true | 487 chars, trimmed 500, "Route of the run today, 10.2 km" |
| `3mxvipbzzs2pe` | rides.fit | 2026-10-15 | Thu 15, 08:05, "Thu 15, 08:05" | 25.12 km · 59:00 · 25.5 km/h | This is a ride. | nil | false | 13 chars, trimmed 500, "Route of the ride on Thursday, 25.12 km" |
| `3mxvgqpd4k2pe` | rides.fit | 2026-10-15 | Thu 15, 07:30, "Thu 15, 07:30" | 5.01 km · 29:56 · 5:58 /km | nil | nil | true | 12 chars, trimmed 500, "Route of the run on Thursday, 5.01 km" |

All three: `disabled` false, `startedAt` and `endedAt` the summary's.
Problems: `["Couldn’t read broken.gpx: it’s damaged or incomplete."]`. The
JS item's keys, in order: `id, fileName, date, day, time, label, figure,
note, already, checked, disabled, summary, startedAt, endedAt`, then
`elsewhereName` only when elsewhere, then `route`.

- On `CYCLING` (private, the FIT read for a ride, routes private): the
  ride first, no note, checked, route without `trimmed`; the run "This is
  a run.", unchecked.
- Imperial: "6.34 mi · 52:10 · 8:14 /mi" with "Route of the run today,
  6.34 mi"; "15.61 mi · 59:00 · 15.9 mph", "Route of the ride on
  Thursday, 15.61 mi"; "3.11 mi · 29:56 · 9:37 /mi", "Route of the run on
  Thursday, 3.11 mi".
- The figure reads what would be stored: the FIT run's 1795.5 s is
  stored as 1796, so its line says "29:56" and its pace "5:58 /km".

#### 5.6.3 Days (`wi.mjs`)

`run.gpx`'s workout with its start moved (no end), `NOW` as above → day,
date, time, the route's label:

| Start | day | date | time | Route label |
|---|---|---|---|---|
| 2026-10-16T07:00:00Z | Yesterday | 2026-10-16 | 08:00 | Route of the run yesterday, 10.2 km |
| 2026-09-26T07:00:00Z | Sat 26 Sep | 2026-09-26 | 08:00 | Route of the run on 26 Sep, 10.2 km |
| 2025-12-31T09:00:00Z | Wed 31 Dec 2025 | 2025-12-31 | 09:00 | Route of the run on 31 Dec 2025, 10.2 km |
| 2026-10-16T23:30:00Z | Today | 2026-10-17 | 00:30 | Route of the run today, 10.2 km |
| 2026-10-17T22:59:00Z | Today | 2026-10-17 | 23:59 | Route of the run today, 10.2 km |
| 2026-10-17T23:30:00Z | Sun 18 | 2026-10-18 | 00:30 | Route of the run on 18 Oct, 10.2 km |
| 2026-10-12T07:00:00Z | Mon 12 | 2026-10-12 | 08:00 | Route of the run on Monday, 10.2 km |
| 2026-10-11T07:00:00Z | Sun 11 | 2026-10-11 | 08:00 | Route of the run on Sunday, 10.2 km |
| 2026-10-01T06:00:00Z | Thu 1 | 2026-10-01 | 07:00 | Route of the run on 1 Oct, 10.2 km |

Three workouts in one file starting 06:00, 07:00 and 08:00Z on 10-17
list newest first with labels "Today, 09:00", "Today, 08:00", "Today,
07:00".

#### 5.6.4 Problems (`wi.mjs`; bench "importCandidates: problems, routes off, not a workout")

Files in this order: `plan.gpx` (one workout, problem `no-start`);
`still.fit` (two workouts with problem `no-figures`, one with no rkey);
`nokey.gpx` (one with no rkey and no problem, one starting `"nope"`);
`notes.txt` (`unknown`); `empty.gpx` (`empty`); an unnamed file with an
unknown problem; `"  big.fit "` (`too-big`). `found` is empty; `problems`:

1. "Couldn’t import a workout in plan.gpx: it has no start time."
2. "Couldn’t import 2 workouts in still.fit: they have no distance or
   time."
3. "Couldn’t import 2 workouts in nokey.gpx: they have no start time."
4. "Couldn’t read notes.txt: it isn’t a GPX or FIT file."
5. "Couldn’t read empty.gpx: it holds no workouts."
6. "Couldn’t read this file: it isn’t a GPX or FIT file."
7. "Couldn’t read big.fit: it’s too big to read in this browser."

The unknown problem is the JS's `'weird'` (Swift's `FileProblem` has no
such case: give `.unknown`); 7 is web only (C-177), kept for the
words. The JS's `null`, `'x'`, a file with neither workouts nor a
problem, and non-object workouts add nothing and have no Swift spelling.
A tracker that is not a workout, and a nil tracker, give `{ found: [],
problems: [] }`.

`workoutProblemLine(name:problem:count:)`: (`a.gpx`, no-start)
"Couldn’t import a workout in a.gpx: it has no start time."; (`a.gpx`,
no-figures, 3) "Couldn’t import 3 workouts in a.gpx: they have no
distance or time."; (`""`, no-start, 2) "Couldn’t import 2 workouts in
this file: they have no start time."; (nil, nil) "Couldn’t import a
workout in this file: it has no distance or time." (the JS's `'weird'`);
(`" b.fit "`, no-start, 0) "Couldn’t import a workout in b.fit: it has
no start time."; (`c.fit`, no-start, 1) a workout (the JS's 1.4); the
JS's 1.5 is 2 workouts; (`c.fit`, no-figures, −2) "Couldn’t import a
workout in c.fit: it has no distance or time.". The JS's (`c.fit`,
`'constructor'`) has no Swift case (C-179); since #175 (`42a9fe7`) it
prints "Couldn’t import a workout in c.fit: it has no distance or
time.", nil's line (at `2ac5180` it printed "…: undefined.").

#### 5.6.5 Already here, twins, elsewhere (`wi2.mjs`; bench "importCandidates: Already here (the rkey, the same workout), Already in another tracker")

`files` as 5.6.2 (public). Each case gives, per item in list order:
fileName, label, note, already, checked, disabled, elsewhereName.

- `held` `[run rkey: RUNNING]` → run.gpx "Today", "Already here.", here,
  unchecked; the ride and the FIT run as 5.6.2.
- `held` `[ride rkey: RUNNING]` → the ride "This is a ride.", already
  here, unchecked (the sport line wins the note).
- `rows` holding the run's rkey (`{ date: 2026-10-17, fields: [] }`) →
  the run "Already here.", here.
- A row started 07:00:40Z with 10150 m → here; rows started 07:01:30Z
  (90 s) with 10200 m, or 07:00:10Z with 9800 m (3.9 %) → nothing; a row
  at 07:01:00Z with 9999 m (exactly 60 s, 1.97 %) → here; a row started
  06:59:30Z with only a moving time → here (the start alone).
- Rows logged by hand (no start): `{ date: 2026-10-17, distance 10200 m
  }` → here; 9800 m, or 10200 m on 10-16, or only a moving time →
  nothing.
- Twins: `run.gpx` and `run-reexport.gpx` (the same workout, rkey
  `3mzzzzzzzzzz2`, starting 20 s later, distance × 1.01), in either order
  → `[run-reexport.gpx "Today, 08:00" nil nil checked]`, `[run.gpx "Today,
  08:00" "Also in run-reexport.gpx." listed unchecked]`. With the same
  start → run.gpx first and checked, the re-export "Also in run.gpx.",
  listed. The re-export's distance a further 5 % on (× 1.0605 in all) →
  both checked, no note. The re-export unnamed, listed first → run.gpx
  "Also in another file.".
- A ride twin (`ride2.fit`, 5 s later) → `[ride2.fit "Thu 15, 08:05"
  "This is a ride." nil unchecked]`, `[rides.fit "Thu 15, 08:05" "This
  is a ride." listed unchecked]` (the note kept), then the FIT run.
- The twin with `held [run rkey: RUNNING]` → the re-export checked, no
  note; run.gpx "Already here.", here (the pass only looks up, so the
  newer copy keeps its tick).
- Elsewhere: `held [ride rkey: CYCLING, FIT run rkey: RUNNING]` and
  `trackerNames [CYCLING: Cycling]` → the run checked; the ride "Already
  in Cycling.", elsewhere, unchecked, disabled, elsewhereName "Cycling";
  the FIT run "Already here.", here. With no names, or the name `"  "` →
  "Already in another tracker.", elsewhereName "another tracker".
- `files` plus `run.gpx` again as `run copy.gpx` → 3 found (the repeated
  rkey skipped).

#### 5.6.6 `importRows` (`wi.mjs`; bench "importRows: only the columns on, no value, the route as the tracker’s routes say")

- `RUNNING` public, the 5.6.2 list in order → `3my2je6ub22oy` (07:00:00Z
  to 07:52:10Z, `[distance 10199957, moving 3130, hr 149]`, route 487
  chars with `trimmed` 500), `3mxvipbzzs2pe` (`[25123450, 3540, 132]`, 13
  chars, 500), `3mxvgqpd4k2pe` (06:30 to 07:00, `[5012340, 1796, 151]`,
  12 chars, 500). Keys `rkey, startedAt, endedAt, fields, route`; never a
  `value` field.
- `RUNNING` private with previews read private → every row's route is `{
  polyline }` only. Routes public from private previews (no `trimmed`) →
  no route. Routes private from public previews → `{ polyline }`. Routes
  off → no route. `SPACE_RUN` → no route.
- The first item `disabled` → only the ride is written. A run tracker
  with only a cadence column (`spm`) and the ride (`rpm`) → `[]` (no
  fields, skipped). Distance, moving and cadence on, the FIT run →
  `[distance 5012340, moving 1796, cadence 169]`. A tracker that is not a
  workout → `[]`. An id `notatid` → written as `notatid` (02 refuses it).
  A nil summary → `[]`. A summary ending before it starts → `endedAt`
  nil, fields `[distance 5000000]`. A start with no offset
  `2026-10-17T08:00:00` → `startedAt` `2026-10-17T07:00:00.000Z`. A public
  route whose polyline is `abc` → no route. A private route with an
  extra `label` → `{ polyline }`. Nothing picked → `[]`.
- The previews form (`fin.mjs`), `RUNNING` public: `importRows(previews:)`
  over `run.gpx`'s one preview → the `3my2je6ub22oy` row above; over
  `rides.fit`'s two → `3mxvgqpd4k2pe` then `3mxvipbzzs2pe` (file order:
  the form never sorts), each equal to its candidate-form row.
- `problem` is not read (`fin.mjs`): a preview `{ rkey 3my2je6ub22pj
  (importRkey("gpx:00000001", 07:00:00.000Z)), summary { run, named,
  2026-10-17T07:00:00.000Z to 07:30:00.000Z, distance nil, moving nil,
  hr 150, hrMax 170, calories 300 }, problem no-figures }` on `RUNNING`
  with distance, moving, hr and calories on → one row, `fields [hr 150,
  calories 300]`, `startedAt` 07:00:00.000Z, `endedAt` 07:30:00.000Z, no
  route. The same preview through `importCandidates` → no found item and
  the problem "Couldn’t import a workout in h.gpx: it has no distance or
  time." (`importProblem` of that summary is `no-figures`).
- A Health-shaped workout through 2.6.6's calls (`hk.mjs`): `sourceId`
  `healthkit:8F4A2C1E-3B5D-4E6F-9A0B-1C2D3E4F5A6B`, summary `{ run, named,
  2026-12-12T08:30:00.000Z to 2026-12-12T09:02:10.500Z, distance 5012.34,
  moving 1930.4, elevation 12, calories 310, the rest nil, points 0 }`,
  `RUNNING` public with distance, moving, elevation, hr and calories on,
  and the bench's run track moved to start then. `importProblem` nil;
  `importRkey` `3n4hiioj6k23w` (20's own vector); `importTimes` with no
  now `{ date 2026-12-12, startedAt 2026-12-12T08:30:00.000Z, endedAt
  2026-12-12T09:02:10.500Z, createdAt = startedAt, backfill true }`, with
  now 2026-12-17T12:00:00Z backfill true, with now 2026-12-12T10:00:00Z
  false; `importFields` `[distance 5012340, moving 1930, elevation 12000,
  calories 310]`; `storedRoute(_, .public)` 487 characters with `trimmed`
  500. `importRows(previews:)` over that one preview → `{ rkey
  3n4hiioj6k23w, startedAt, endedAt, fields as above, route { polyline
  (487), trimmed 500 } }`, equal to the three calls made by hand. On
  `RUNNING` private with `storedRoute(_, .private)` → the route's keys
  `[polyline]`. `sameWorkout` of that workout and a row a GPX of it wrote
  (started 08:29:40.000Z, 5050 m) → true.

#### 5.6.7 The words and the privacy note (`wi.mjs`; bench "the words: the title, the legend, the commit, reading, the toast, the privacy sentence")

- `importTitle`: RUNNING "Import runs"; CYCLING "Import rides"; a kayak
  workout "Import workouts"; nil "Import workouts".
- `foundWords`: counts 3, 1, 0 on RUNNING "3 runs found", "1 run found",
  "0 runs found"; 5.6.2's list "3 workouts found" (a ride among runs); the
  two with no note "2 runs found"; one whose summary is (nil, named) "1
  workout found"; (nil, not named) "1 run found"; `[]` "0 runs found"; 2
  on CYCLING "2 rides found"; 2 with no tracker "2 workouts found". The
  JS's `[null, 'x']` ("2 runs found") has no Swift spelling.
- `commitWords`: (2, RUNNING) "Import 2 runs"; (1, CYCLING) "Import 1
  ride"; 0 and −1 "Import runs" (the JS's 1.5 is "Import 2 runs").
- `readingWords`: 1 "Reading 1 file"; 3 "Reading 3 files"; 0 "Reading 1
  file" (the JS's null, 2.6 and `'4'`: 1, 3, 4 files).
- `importedWords`: "Imported 2 runs", "Imported 1 ride", "Imported 0
  runs". `chooseWords`: false "Choose files", true "Choose more files".
  `description`, `waitingWords`, `nothingWords` as 2.6.1.
- `importPrivacyNote` and `importPrivacyLine`:

  | Write state | Kind | Line |
  |---|---|---|
  | `.public` | public | "Routes are public for good once saved. The first and last 500 m are cut off before saving." (imperial: "… 0.3 mi …") |
  | `.private` | space, `notEncrypted` set | "Routes are kept in your private space. A space limits who can ask for the data. It isn’t encrypted: the server that hosts your account, and any app you sign in to, can still read it." |
  | `.unavailable` | note | "Private spaces aren’t available here, so no route is saved on this device." |
  | `.loading` | note | "Waiting for your private space." |
  | nil | nil | nil |

  The space note's `text` is "Routes are kept in your private space." and
  its `notEncrypted` is 01's `SpaceCopy.notEncrypted` exactly.
- `readerRoutes` (`rv.mjs`, over 08's `routeVisibility`): RUNNING public
  with write state `.public` → public, with `.unavailable` → nil; private
  with `.private` or `.loading` → private, with `.unavailable` → nil;
  routes off → nil; `SPACE_RUN` with routes public or private → nil; nil
  → nil.
- The bench's leak checks carry over, on the candidates, problems and
  rows encoded as JSON: no key `lat`, `lon`, `ele`, `t`, `cad`, `seg`,
  `dist` or `hrs`, no `points` array, no point time (ISO or epoch
  milliseconds) but the workouts' own starts and ends, and not the GPX's
  name ("river").

#### 5.6.8 `rowShape` and `rowIsWorkout`, direct (`fin.mjs`; public in Swift for 20, C-185)

Both are private in the JS, so these run their parts: `rowShape` as
`{ startedAt: v.startedAt || null, date: v.date || null, distance:
rowReading(RUNNING, row).distance }`, `rowIsWorkout` as `route.sameWorkout`
for a shape with a start and `date === workout.date &&
route.sameDistance` for one without; 5.6.5 checks the same cases through
`importCandidates`.

- `rowShape`: `{ date 2026-10-17, startedAt 07:00:40.000Z, fields
  [distance 10150000] }` → `{ 07:00:40.000Z, 2026-10-17, 10150 }`; `{
  date 2026-10-17, fields [moving 3130] }` → `{ nil, 2026-10-17, nil }`;
  `{ date "", startedAt "", fields [] }` → all nil (a blank string reads
  as none); a row with no value → all nil.
- The workout side is `run.gpx`'s: `startedAt 2026-10-17T07:00:00.000Z`,
  `date 2026-10-17`, `distance 10199.95741026328`.
- Shapes with a start (distance in metres) → `rowIsWorkout`: 07:00:40.000Z,
  10150 → true; 07:01:30.000Z, 10200 → false (90 s); 07:00:10.000Z, 9800
  → false (3.9 %); 07:01:00.000Z, 9999 → true (60 s and 1.97 %, both
  bounds inclusive); 06:59:30.000Z, nil → true (the start alone);
  06:59:00.000Z, nil → true; 06:58:59.999Z, nil → false;
  `2026-10-17T08:00:00+01:00`, 10200 → true (the same instant); `nope`,
  10200 → false.
- Shapes without a start (a row logged by hand): (2026-10-17, 10200) →
  true; (2026-10-17, 9800) → false; (2026-10-16, 10200) → false;
  (2026-10-17, nil) → false (no distance never matches); (nil, 10200) →
  false; (2026-10-17, 10000) → true; (2026-10-17, 9995.95) → false (the
  2 % bound is 9995.958…).
- `sameDistance`: (10000, 10204.0816) true, (10000, 10204.0817) false, (0,
  0) false, (−1, −1) false.

### 5.7 `WorkoutImportStateTests` (`useWorkoutImport.js`'s rules)

Not run against the JS (the hook needs React and the store); each case
follows 2.7 and the C-186 fix. `r(n)` is n `WorkoutFileResult`s.

1. `init(routes: .public)`: no reads, `pending` 0, `reading` false,
   `hasFiles` false, `generation` 0.
2. `beginRead(count: 0, …)` → nil, nothing changes.
3. Append: `t1 = beginRead(2, replace: false)` → `pending` 2, `hasFiles`
   true; `finishRead(t1, r(2))` → true, `reads` 2, `pending` 0.
4. Two appends: `t1` (2), `t2` (1) → `pending` 3; `t2` answers first →
   `reads` its 1, `pending` 2; then `t1` → `reads` 3 in answer order,
   `pending` 0.
5. Replace: with 3 reads held, `t3 = beginRead(3, replace: true)` →
   `generation` +1, `pending` 3, `reads` kept until it answers;
   `finishRead(t3, r(3))` → `reads` exactly those 3.
6. A stale answer: `t1` (append), then `t2` (replace); `finishRead(t1,
   …)` → false, `reads` unchanged, `pending` still `t2`'s count.
7. The web quirk fixed: `t2` (replace, 3), then `t3` (append, 1) in the
   same generation; `t2` answers → `pending` 1 (`t3` still reading,
   `reading` true, `canCommit` false); `t3` answers → its 1 appended,
   `pending` 0. (The web drops `pending` to 0 at `t2`'s answer.)
8. `routesChanged(to: .private, holdingFiles: true)` from `.public` →
   true, `readFor` private; the same value again → false;
   `holdingFiles: false` → false, `readFor` updated (no read needed).
9. `toggle("a", false)` then `isChecked` of a candidate `a` with
   `checked: true` → false; of `b` (untouched, `checked: false`) →
   false; `toggle("b", true)` → true; a `disabled` candidate whose id is
   toggled on → false. `checkedCount` counts the same way. A tick
   survives a replace read (keyed by rkey).
10. `canCommit`: false without a tracker, while importing, while
    `reading`, with write state `.loading`; true otherwise (with
    `.unavailable`, `.public`, `.private`, nil).
11. `beginCommit()` → `importing` true, `error` `""`. `finishCommit`
    with `routes: .loading` → `.waiting`, `importing` false, `error`
    `""`; `ok` with written `["x", "y"]` → `.imported(2)`; `ok` with none
    written, or `ok: false` → `.nothing` and `error` = `nothingWords`.
12. `close()` → `generation` +1, `reads`, `picks`, `outstanding` and
    `error` empty; a ticket from before → `finishRead` false.

The view model (W5) has no unit test; 12's sheet item checks it on a
device with 5.4's samples.

---

## Verification log

### First pass (2026-12-16: web `ddecb23`)

New spec (the first of two passes: routes and the readers). Read in full at
`HEAD` (`git show HEAD:<path>`): `src/utils/route.js`,
`src/utils/routeParse.js`, `src/services/routeFiles.js`,
`src/services/routeParse.worker.js`, `scripts/check-routes.mjs`,
`scripts/check-workout-import.mjs`, `scripts/preview/fixtures/build.mjs`;
read for the callers and the boundary: every importer at `HEAD` (`git
grep`, 1.1's table), `src/hooks/useWorkoutImport.js`'s call, the entry
lexicon's `#route`, 01's `TID.from`, `RouteValue`, `JSDate`, `jsNumber`
and its `importRkey` cross-check, 12 §7.12 and §7.13 and its rulings, 23
§6.18, 20's workout rows, 03's note that these files are 09's, 00 §4.1,
§4.6, §6.1, §6.2. Benches at `HEAD` in a scratch `git archive` copy with
Node 22 and `TZ=Europe/London`: `check-routes` 817/817,
`check-workout-import` 168/168 (with the repo's `node_modules` linked for
its overlay group), `check-workouts` 672/672, `build.mjs --check` "same"
for all four samples. Vectors not quoted from a bench come from the
scratch scripts named in section 5. Swift 6.4.1 on Linux compiled the
route geometry (5.1.12) and two probes (`JSONDecoder` against
`JSONSerialization` on 108,986 doubles; epoch milliseconds through
`Date`).

| Section | Change | Web source at HEAD |
|---|---|---|
| Header, 0.1 | new: scope, dependencies, 14 facts | the four files' header comments, D-28, `docs/OG.md` |
| 1.1 to 1.4 | new: every export with callers, the private helpers | the four files; importers at `HEAD` |
| 2.1 | new: points, distance, simplify, the trim, the codec, the shape, despike, `storedRoute`, the coarse line, the projection, the import's keys and times | `route.js` |
| 2.2 | new: the words, the GPX scanner and its quirks, entities, attributes, numbers and times, the FIT header, CRCs, messages, fields and sessions (with V8's short sort), dispatch, sports (and the prototype quirk), summaries, source ids, previews, the test encoder | `routeParse.js` |
| 2.3, 2.4 | new: sniffing, the reading flow, the worker and what iOS drops; the privacy boundary | `routeFiles.js`, `routeParse.worker.js` |
| 3.1 to 3.5 | new: five TrackerKit files, their types and API | |
| 4 | new: steps R0 to R7 and who waits on them | |
| 5.1 to 5.4 | new: about 330 vectors and the fixture plan | the benches, scratch scripts |

**Checked and unchanged.** `importRkey`'s three rows match 01's
cross-check (`3myc2qxaj22xz`, `3myc2qxaj22v3`, `3myc2qxaj226b`). 23 §6.18
already reads files whole off the main actor and leaves the too-big
question to this spec; 12 §7.13's sheet consumes exactly the preview this
spec returns. `workout.js` imports nothing from these files (its
`routesOf` and `cleanRoutes` are the second pass's). The OG card's server
side (`api/og.js`, `decodePolyline` and `projectRoute`) is the web's only;
iOS needs `coarseRoute` for 06's `ogRouteParam` and the projection for
12's figure. `fixture.mjs` builds the harness's `--variant routes` entries
with `parseGpx`, `sourceIdOf`, `summarise`, `importRkey`, `importTimes`
and `storedRoute`, so 05's exported preview fixture already carries
routes these functions made.

**Not verified.** `GpxReader`, `FitDecoder`, `WorkoutFile` and
`WorkoutFileReader` were not compiled (only the route geometry was); the
API in 3.2 to 3.5 is a sketch to type-check at K2. V8's handling of 64 or
more FIT sessions with mixed start times (a merge sort) is not ported
(2.2.7). `String(decoding:as:)` and `TextDecoder` were not compared byte
for byte on invalid UTF-8 (only names and numbers can see a difference).
No device read of a large file (23's open question on memory).
`Date.parse`'s legacy forms beyond the two in C-180 read as no time
on iOS. (Since built, 2026-12-17: K2.1c built 3.3 to 3.5 exactly as
declared, no API change, with 5.2 to 5.4 as tests and a differential run
against the JS, 2.2.7's mixed-session order the only port difference
beyond C-179, C-180, a lone surrogate and libm noise. `String(decoding:as:)`
and `TextDecoder` agree on invalid UTF-8: 16 sequences pinned in
`WorkoutFileTests.invalidUTF8`, and K2.1c's verify put random invalid
sequences, with and without a BOM, in 3,000 GPX names and types. The
64-session mixed-start order stays unported, seen on 54 of 84 random
files; the device read stands.)

### Second pass (2026-12-16 to 2026-12-17: web `ddecb23`, the workout half)

The workout half: `src/utils/workout.js` (790 lines),
`src/utils/workoutImport.js` (329) and `src/hooks/useWorkoutImport.js`
(175). Its writer read the three files in full at `ddecb23`, with their
importers (`git grep`, 1.5 to 1.7's tables), 07's `units.js` sport table
and `figures.js`, 08's `routeVisibility`, 02's `importWorkouts`,
`routeWriteState` and `heldEntryRkeys`, 12 §7.13 and 20 §7.6; wrote 0.2,
1.5 to 1.7, 2.5 to 2.7, 3.1's workout rows, 3.6 to 3.8, W1 to W5 and 5.5
to 5.7 from the benches and the scratch scripts `w1.mjs` to `wi2.mjs`,
`rv.mjs` and `v20.mjs`; and was stopped by a usage limit before this log
(the snapshot `2e47bcf`). A finishing pass (2026-12-17) read the three
files again in full at `ddecb23` (`git show ddecb23:<path>`), export by
export beside the spec; read `route.js`'s import keys and times,
`routeParse.js`'s `importProblem`, `sourceIdOf` and `previewWorkouts`, and
the store's `routeWriteState`, `heldEntryRkeys`, `importCell` and
`importWorkouts` for 2.6.6; re-ran the benches in a scratch `git archive`
of `ddecb23` with Node 22 and `TZ=Europe/London` (`check-workouts`
672/672, `check-workout-import` 168/168, `check-routes` 817/817) and the
second writer's scripts (the same output, byte for byte, but the path in
`wi2.mjs`'s deliberate stack trace); and added `fin.mjs` and `hk.mjs`
(5's introduction). The scope files are the same at `HEAD` as at
`ddecb23` except `src/state/trackerStore.js`, whose change is P9.1's
accounts (no import code).

| Section | Change | Web source at `ddecb23` |
|---|---|---|
| Header, 0.2 | second pass: the scope, what it builds on, 14 facts | the three files' header comments, D-28 |
| 1.5 to 1.7 | second pass: every export with its callers, the private helpers | the three files; importers at `ddecb23` |
| 2.5 | second pass: the vocabulary (`SPORTS`' words for all six sports, `WORKOUT_FALLBACK`), the holder, `WORKOUT_FIELDS` and the columns, moving time, pace and speed, a row's reading, bests, metrics, the weekly goal, routes, `importFields` | `workout.js` |
| 2.6 | second pass: the words, the problem lines, the privacy note, the reader's routes, Already here and its twins, the candidates, the rows. Finishing: 2.6.5 says `importRows` never reads `p.problem`; 2.6.6 rewritten as the eight calls a HealthKit import makes, with the two places 20 §7.6 differs | `workoutImport.js`; for 2.6.6 `route.js`, `routeParse.js` and the store's import |
| 2.7 | second pass: the hook's state, reads, generations, commit and its quirk. Finishing: the toast is `importedWords(written.length, tracker)` (the tracker was missing) | `useWorkoutImport.js` |
| 3.1, 3.6 to 3.8 | second pass: three TrackerKit files and the app's view model, their types and API. Finishing: 3.7's note on `importRows(previews:)` | |
| 4 | second pass: W1 to W5. Finishing: R0 carries the import bench's files; W3's import types are 02's `StoreTypes`; who waits names 20's calls (R2, R3, R6's `importProblem`, W2, W3) | |
| 5.5 to 5.7 | second pass: the vectors. Finishing: 5.5.6's `rowDistance`; 5.6.6's previews form, a `no-figures` preview and a Health-shaped workout; 5.6.8 `rowShape` and `rowIsWorkout` direct | the benches; `w1.mjs` to `wi2.mjs`, `rv.mjs`; `fin.mjs`, `hk.mjs` |
| Verification log | finishing: this entry; "For 00 and the README" now covers both passes | |

**Checked and unchanged.** Every export of the three files is in 1.5 to
1.7 and has its Swift in 3.6 to 3.8 (39 in `workout.js`, 14 in
`workoutImport.js`, the hook). `SPORTS`' words for the six sports,
`WORKOUT_FALLBACK`, and `WORKOUT_FIELDS`' keys, types, units and scales in
2.5 equal the file, and `SPORTS[*].distanceDisplay` equals 07's
`Units.sportDistanceUnits` (bench "units.js’s sport table is
workout.js’s"). 02's provisional `Workout.sportIds`, `cleanRoutes`,
`isWorkout`, `orderedColumns` and `defaultMetrics` are 3.6's names
(`defaultMetrics` takes a resolved `Workout.Sport`); its `Route.importTimes`
and `Route.isRouteShape` are `WorkoutRoute`'s (renames below). 3.1 and
3.7 take 02's `ImportWorkout` as 02 declares it in `StoreTypes`, which is
I-58's default (a). 20's vectors for `importFields` (`v20.mjs`:
`distance 10200400, moving 3130, elevation 84250, hr 152, hrMax 178,
calories 712`) and for a Health workout's rkey (`hk.mjs`: `3n4hiioj6k23w`)
come out of the JS as 20 quotes them. 12 §1 and §7.13 draw the sheet over
this spec's view model (named `WorkoutImportModel` there).

**Not verified.** No Swift was compiled for 3.6 to 3.8; like 3.2 to 3.5's,
the API is a sketch to type-check at K2. 5.7 was not run against the JS
(the hook needs React); its cases follow 2.7's rules and C-186's
fix. The view model (W5) has no unit test; 12's harness shots and a device
run cover it. 5.6.8 runs `rowShape`'s and `rowIsWorkout`'s parts, since
the JS keeps both private (5.6.5 reaches the same cases through
`importCandidates`). 5.5.8's "With 07" rows need 07's and 04's ports to
run in Swift (since 2026-12-17: K2.1b built 3.6, and the rows go with
K2.4a's `TrackerMetrics`; 3.7 and 3.8 are not built). No HealthKit run: 2.6.6 and `hk.mjs` check the calls with a
Health-shaped summary, not a device.

**Verification (adversarial), 2026-12-17.** Read in full at `ddecb23`
(`git show ddecb23:<path>`): `route.js`, `routeParse.js`, `workout.js`,
`workoutImport.js`, `routeFiles.js`, `routeParse.worker.js`,
`useWorkoutImport.js`, the three benches and the four samples; re-ran the
benches in a scratch `git archive` of `ddecb23` (Node 22,
`TZ=Europe/London`, en-US: 817/817, 672/672, 168/168) and re-derived the
importer counts of every export (1.1 to 1.7 agree). About 600 concrete
claims checked against the running JS (constants, every user-visible
string, branches, defaults, sort orders, rounding, error words and the
vectors of 5.1 to 5.6: the codec, shapes, the trim and despike,
`storedRoute`, the coarse line, the projection, `hash32` and `importRkey`
bit for bit, every GPX and FIT row, the six FIT layouts' bytes and CRCs,
the session orders and a model of V8's short sort against
`Array.prototype.sort` on 200,000 random mixed arrays, the samples,
`workout.js`'s words, moving time, pace, rows, bests, metrics and
`importFields`, and `workoutImport.js`'s list, days, problems, twins,
rows, words and Health rows), plus 2.7 line by line against the hook.
Corrections, each made in place:
- FIT times out of JS's Date range: `iso`'s `RangeError` (no `code`)
  made `parseFit` throw and the worker answer `damaged`, where 3.3 said
  the reader throws nothing else; now 2.2.1, fact 9, 2.2.6 ("ISO and the
  Date range"), 3.3, 5.2.4's hand-built rows and C-181 (`.damaged`).
- Years past 9999 (and before 0) print in JS's extended form
  (`+011496-…`, `-001143-…`); `ISOTime.string(ms:)` must too (C-181,
  3.3, 5.2.4), and what differs if `parseMs` cannot read it back (2.2.6).
- Compressed timestamps: `lastTs` is a double and `%` keeps its fraction
  and sign; an integer port differs (offset 16 after t0 + 0.25: t0 + 32,
  not t0): 2.2.5, 3.3, 5.2.4.
- `sourceIdOf`'s GPX time test is `isNum(t)`, not truthiness (a time of 0
  counts), and `toFixed` keeps `-0.00000`: 2.2.11, three 5.2.8 rows.
- `timeOf`: V8's lenient ISO readings (an impossible day rolled over,
  `T24:00`, `10/20/2026`, `+002026-…`, `2026-10`) were unlisted, and iOS
  reads them as no time: 2.2.2, C-180.
- `paceDistanceFor`, `paceUnitText`, `weeklyDistanceGoal`: an omitted
  system is the viewer's (a default parameter), only a passed invalid one
  is metric: 2.5.4, 2.5.6, 3.6's "Systems", 5.5.5.
- The FIT session sort is consistent when every session has a start, or
  none has (a start with no elapsed time counts), not "timed"; with 64 or
  more mixed sessions the port's order differs from V8's (all 20,000
  random files tried), stated as accepted: 2.2.7.
- 3.2's `RouteProjection` gains 10's C-188 `points` (10 and 23
  §6.19 already draw them), with 5.1.9 vectors.
- Added vectors: `importRkey`'s last whole millisecond
  (`2255-06-05T23:47:34.740Z` → `bzzzzzzzz326b`, `.741Z` null, 5.1.10);
  `rowDistance` of `[]`, `""` and `true` values (0, 0, 0.001, 5.5.6).
- Wording: fact 13 cites 2.6.4 and the `TypeError`; `paceOf`'s call
  carries the system; Zig's 6.92 m is named as the offset.
Unverified: 5.7 (the hook needs React; checked by reading only); no Swift
compiled (3.2 to 3.8 stay sketches; 5.1.12's Swift run not repeated);
`String(decoding:)` against `TextDecoder` on invalid UTF-8; 20 §7.6
re-read only where 2.6.6 cites it (its `HealthSource.route(of:
visibility:)` takes a `String` where 09 passes `RouteVisibility?`: for
the reconcile); 01's answer on extended years in `JSDate.parseMs`.

**Verification (adversarial), 2026-12-17.** A second adversarial pass,
after a restart cut the first one short of its final read. It read the
seven scope files again in a scratch `git archive` of `ddecb23` (hashes
equal to `ddecb23`'s), re-ran the three benches there (Node v22.23.5,
`TZ=Europe/London`, en-US: 817/817, 672/672, 168/168), and checked about
850 concrete claims by running the JS in throwaway scripts (`c1.mjs` to
`c13.mjs`, `e1.mjs` to `e3.mjs`, `dp.mjs`, and the first pass's `f1.mjs`,
`v3f.mjs`, `wi_v.mjs` and `wi_v2.mjs` re-run): 5.1's codec, shapes,
`hash32` and `importRkey` rows bit for bit, the trim, `despike`,
`storedRoute`, the coarse line, the projection, `importTimes` and
`sameWorkout`; every 5.2.1 GPX row and `timeOf` form; the FIT CRCs, the
six layouts (sizes, hashes, CRCs), the plain parse, summaries, source
ids, failures, session orders and the fractional compressed rows; every
5.4 sample value; 5.5's words, moving time, pace, rows, bests, metrics
and `importFields`; 5.6's list, days, problems, twins, rows and words.
It also checked 3.1 to 3.8's names against 00 §3.3, 01, 02, 04, 05, 07,
08, 12 and 23, and 09's basenames against every other spec (unique).
Corrections, each made in place:
- 2.1.7: `endMarks`' 30 s test is signed in list order, not "within 30
  s": with an untimed point the list stays unsorted and a point timed
  before the first or after the last is marked; three 5.1.7 rows.
- 2.2.6: a float `timestamp` on an untimed session also reaches `iso`
  (1e300 → `damaged`); an extended-year end with a real start is written
  by the web, and is nil on iOS if `parseMs` can't read it; three 5.2.4
  rows.
- 3.3: the decoder prints exactly the times the JS passes to `iso`, not
  "every time it keeps" (a lap's float 1e300 must read).
- 2.2.7: the `endMs` example (1001 ms → 1000.9999999999999, truncated)
  was wrong for any real start: the sum is exact (200,000 random cases).
- 2.2.9 and the web fixes: `__proto__` does not break `postMessage`
  (`Object.prototype` clones as `{}`); "any case" narrowed to the cases
  the camel-case step leaves whole (`constructoR` is null).
- 5.2.3: the spec of the six FIT files lacked the laps and the
  timestamps, so its hashes did not reproduce; now they do.
- 3.1: `UnitSystem`, `MeasureUnit` and `MeasureDimension` are 01's (07
  extends them), not 07's; `WorkoutFile.swift`'s row gains
  `WorkoutFileInput`, as For 00 had it.
- 1.1: `decodePolyline` and `projectRoute` are imported by the gallery
  too (dev only).
- Wording: 2.1.4 (a non-numeric string; `"500"` cuts 500), 2.1.11 (a
  date alone reads as UTC), 2.2.3 (overflowing entity digits stay, no
  trap), 3.5 (`sniffFormat` over a `Data` slice; the view model, not
  "12's model"), 5.1.4 (two identical points with `trimmed: 500` are
  public), 5.1.5 (coordinates unrounded).
Unverified: 5.7 (React; read only); no Swift compiled; `hk.mjs`'s Health
rows and 5.5.8's "With 07" rows were not re-run here (the earlier passes
ran them); `String(decoding:)` against `TextDecoder` on invalid UTF-8;
01's answer on extended years in `JSDate.parseMs`.

### Reconcile (2026-12-17: web ddecb23 → 2ac5180, and what the build found)

Read against `git diff ddecb23 2ac5180`: none of the seven files in
scope changed, nor `api/og.js`, `utils/og.js`, `RouteFigure.jsx`,
`ImportSheet.jsx`, `fieldPrivacy.js`, the harness's fixtures or the three
benches. `trackerStore.js` changed for P9.1 only (`resetTrackers`'
`keepDeviceSubscription`, `forgetAccountOnDevice`, `deviceClockOf`), not
in `importWorkouts`, `routeWriteState` or `heldEntryRkeys`; `overlays.js`
gained `openAccounts` and the `accounts` kind, `findOverlay` and
`setOverlayBusy` as they were. The benches ran green at HEAD (Node 22,
`TZ=Europe/London`): `check-routes` 817, `check-workouts` 672,
`check-workout-import` 168. No correction in the build's reports is
addressed to 09; what changed comes from 01's answers and P9.1.

| Section | Change | Rests on |
|---|---|---|
| Header | carried to `2ac5180`; `UnitSystem` and `MeasureUnit` are 01's (07 extends them), not 07's; 01's date additions named | `git diff`; C-109, C-157, C-115, C-116 |
| Builds on | `string(ms:)` named under `ISOTime`, `parseMs` and `Forms` under `JSDate`, as 01 declares them | C-115, C-116 |
| 0.1 fact 7 | the milliseconds go through 01's `JSDate.parseMs` and `ISOTime.string(ms:)` | C-115 |
| 0.2 fact 12 | an account change drops the picked bytes too | P9.1; 11 C-197 |
| 2.2.2 `timeOf` | iOS reads with `JSDate.parseMs(t, cal:, forms: .gpx)`; `T24:00:00Z` and the extended year read as in V8 (the list had them refused; K1.1's `.model` already read `24:00`); the refused list gains 01 §4.13's looser spellings, all of them (a pre-0100 year, `0026` read as 2026, and an RFC 1123 offset past 23 hours or 59 minutes, `+2400` a day back and `+0260` as 04:00Z, added by the check) | C-116, 01 §4.13; Node 22 at `2ac5180` |
| 2.2.6 | iOS reads and prints extended years, so an extended-year start and end import as on the web (the difference is gone) | C-115 |
| 2.6.6 | the closing paragraph says 20's reconcile takes both differences | 20 §7.6 as read in this pass (step 2, `readerRoutes`, `route(of:visibility: RouteVisibility)`) |
| 2.7 | new paragraph: an account change on iOS (the sheet closes, `close()` drops the reads, `canCommit` false for the next account's store) | 03 §2.2a; 02 C-127; 11 §2.1, C-197; 12 §1.6, §7.13 |
| 3.1 | 01's date names in the types list | C-115, C-116 |
| 3.2 `importTimes` note | the string overloads through `parseMs` and `string(ms:)`; a `Date` caller prints once with `ISOTime.string(_:)` and passes the string, never the hand truncation | the probe below; 20 §7.6 |
| 3.3 `cal` | `JSDate.parseMs(…, forms: .gpx)` | C-116 |
| 3.6 | new note: `defaultMetrics` and `metricsForSport` keep record shapes, `MetricDef(raw:)` and `.raw` at the boundary, `MetricDef(json:)` and `.json` across `metricsForSport`'s `[JSONValue]` | K1.2's `MetricDef`, `LexiconObject`; 07 C-166 |
| 3.7 sorting | `JSDate.parseMs` | C-115 |
| 3.8 | an account-change bullet | as 2.7 |
| 4 R3, R4 | wait on 01's K1.1 follow-up (C-115, C-116); `jsNumber` is built | 01's For 00; K1.2 |
| 5.1.11 | the probe's result | below |
| 5.2.4 | the extended-year end row: iOS writes it too | C-115 |
| 5 intro, 4 R0 | the export builds the fixtures from 05's verbatim copies of the benches' builders and the committed walks | 05 C-149, 4.2 step 0 |

Probe (Swift 6.4.1 on Linux, a scratch package over HEAD's TrackerKit,
built with `--scratch-path` in the scratchpad): 200,001 Node 22 pairs of
a whole millisecond from 1970 to 2100 and its `toISOString()`.
`Int((Date(timeIntervalSince1970: ms / 1000).timeIntervalSince1970 *
1000).rounded(.towardZero))` missed 8,742 (4.4 %);
`ISOTime.string(Date(timeIntervalSince1970: ms / 1000))` matched all;
`ISOTime.string(JSDate.parse(iso, cal:)!)` matched all. The built
`JSDate.parse` reads `2026-10-20T24:00:00Z` as 2026-10-21T00:00:00.000Z
and gives nil for `24:00:00.001`, `+002026-10-20T07:00:00Z` and
`2026-10-20 07:00:00` (01's follow-up adds the last two, the second for
`.gpx` only). Node 22 at
`2ac5180` (`TZ=Europe/London`) re-printed 2.2.2's V8 readings:
`T24:00:00Z` → 2026-10-21T00:00:00.000Z, `+002026-10-20T07:00:00Z` →
07:00:00.000Z, `24:00:00.001` NaN, `10/20/2026` → 2026-10-19T23:00Z,
`2026-10` and `2026` → the first at 00:00Z, `2026-02-30T07:00:00Z` → 2
March, and the looser forms 01 refuses (two spaces, ` GMT` after the
space form, RFC 1123 with no zone at local 06:00Z, no space after the
comma, a two-digit year, a fraction).

Checked, unchanged: every K1.2 name 09 uses is built as written
(`RouteValue(raw:)`, `RouteSettings`, `RouteVisibility`, `SportID`,
`FormEntryMode`, `FieldType`, `Substrate`, `TrackerRef` and `EntryRef` as
`RepoRecord` with its public `tracker` lens and `sportRaw`,
`TID.from(micros:clockId:)`, `jsNumber(string:)`, `FieldValue.json`).
The dataset's mode on the lens is `formEntryMode` (C-110); 09 never
names it, as `WorkoutSubject` reads the holder's raw `entryMode`. 01
confirms C-182 as built. 12 §1.6 and §7.13 agree with 2.7; 11 §2.8
keeps `setOverlayBusy` a no-op and drops `findOverlay` (C-186). Not
done: no Swift of 09's own API (K2.1b is not built), 5.7 still read only,
and 01's `.gpx` and extended-year rows wait on its follow-up.

### For 00 and the README

Both passes. Paths under `ios/Packages/TrackerKit/` unless they start
`Tracker/` (the app target, `ios/Tracker/`).

**New Swift files for 00 §4.1 (TrackerKit, owner 09):**

| Canonical path | Contents | Suite |
|---|---|---|
| `Util/Workouts/WorkoutRoute.swift` | `GeoPoint`, `RouteTimed`, `RouteBounds`, `RouteProjection`, `ImportTimes`, `WorkoutRoute` (`route.js`) | `Tests/TrackerKitTests/Util/Workouts/WorkoutRouteTests` |
| `Util/Workouts/GpxReader.swift` | `GpxReader` (`routeParse.js`'s GPX half) | `GpxReaderTests` |
| `Util/Workouts/FitDecoder.swift` | `FitDecoder`, `FitFileId`, `FitActivity`, `FitLap` (`routeParse.js`'s FIT half) | `FitDecoderTests` |
| `Util/Workouts/WorkoutFile.swift` | `FileProblem`, `WorkoutFileFormat`, `SourceValue`, `TrackPoint`, `WorkoutTotals`, `ParsedWorkout`, `ParsedWorkoutFile`, `CadenceUnit`, `WorkoutSummary`, `ImportProblem`, `WorkoutPreview`, `WorkoutFileInput`, `WorkoutFile` (the rest of `routeParse.js`; the worker's `previewFile`) | `WorkoutFileTests` |
| `Services/WorkoutFileReader.swift` | `WorkoutFileBytes`, `WorkoutFileResult`, `WorkoutFileReader` (`routeFiles.js`) | `Tests/TrackerKitTests/Services/WorkoutFileReaderTests` |
| `Util/Workouts/Workout.swift` | `WorkoutKey`, `WorkoutFigureKind`, `WorkoutSubject`, `Workout` (with `Sport`, `PaceDistance`, `PerSystem`, `KnownField`, `RowReading`, `ReadingOther`, `Bests`, `Longest`, `Fastest`) (`workout.js`) | `WorkoutTests` |
| `Util/Workouts/WorkoutImport.swift` | `ImportAlready`, `ImportCandidate`, `ImportCandidates`, `ImportPrivacyNote`, `ImportRowShape`, `WorkoutImport` (`workoutImport.js`) | `WorkoutImportTests` |
| `Util/Workouts/WorkoutImportState.swift` | `WorkoutImportState` (`useWorkoutImport.js`'s state and rules) | `WorkoutImportStateTests` |

**New app-target file for 00 §4.3 (owner 09):**
`Tracker/Screens/Tracker/Workout/WorkoutImportViewModel.swift`,
`WorkoutImportViewModel` (`@Observable @MainActor`: the picked bytes, the
reads, the store's reads and the commit; C-186), beside 12's
`ImportSheet.swift` in the same folder, which draws it (12 §7.13). No
unit suite: its rules are `WorkoutImportStateTests`'. The folder's row in
00 §4.3 reads `ImportSheet.swift` (12), `WorkoutImportViewModel.swift`
(09). This replaces the first pass's "no app-target file".

**00 §4.6:** add `WorkoutRouteTests`, `GpxReaderTests`, `FitDecoderTests`,
`WorkoutFileTests`, `WorkoutTests`, `WorkoutImportTests` and
`WorkoutImportStateTests` (owner 09, in `Util/Workouts/`) to the
`Tests/TrackerKitTests/Util/` row, `WorkoutFileReaderTests` to the
`Services/` row, and to the `Fixtures/` row (C-178):
`Fixtures/WorkoutFiles/samples/` (the harness's four files),
`Fixtures/WorkoutFiles/encoded/` (the bench's FIT files),
`Fixtures/WorkoutFiles/import/` (the import bench's files),
`workout-files.json`, `route-tracks.json` and `workout-import.json`.

**The file pickers are not 09's.** 12 §7.13 presents `.fileImporter`
(`allowedContentTypes: WorkoutFileTypes.allowed`, several files) in
`ImportSheet.swift`; 23 §6.18 owns `Tracker/Platform/WorkoutFileTypes.swift`
(the GPX and FIT types, I-98's `.data` fallback) and
`Tracker/Platform/PickedFiles.swift` (`PickedFiles.read`, the bytes under
the file's security scope, off the main actor). 09 starts at the bytes:
the view model holds `[WorkoutFileBytes]` from `PickedFiles.read` and
hands them to `WorkoutFileReader.read`.

**Renames for 00 §5:**

- 12's `Route.decodePolyline`, `Route.projectRoute` (§7.12) and
  `Route.IMPORT_ACCEPT` (§7.13), and 23's `Route.IMPORT_ACCEPT` (§6.18) →
  `WorkoutRoute.decodePolyline`, `WorkoutRoute.projectRoute(polyline:…)`,
  `WorkoutRoute.importAccept` (`Route` is 23's navigation enum).
- 23's `PickedFile` (app target) → TrackerKit's `WorkoutFileBytes`, which
  `PickedFiles.read` returns, so the reader takes it without a mapping.
- 12's C-199 "a detached `Task`" → "a `@concurrent` function" (23
  §6.18 and 00 §6.1 already say so).
- 12's `WorkoutImportModel` (§1's folder list, §7.13, its build-plan
  rows) → `WorkoutImportViewModel` (C-25), an app-target file of 09's.
- 02's provisional `Route.importTimes` → `WorkoutRoute.importTimes(startedAt:endedAt:nowMs:cal:)`
  (`now` as epoch milliseconds, C-181) and `Route.isRouteShape` →
  `WorkoutRoute.isRouteShape`. 02's provisional `Workout.sportIds`,
  `Workout.cleanRoutes(substrate:_:inSpace:)`, `Workout.isWorkout`,
  `Workout.orderedColumns` and `Workout.defaultMetrics` stand;
  `defaultMetrics` takes a resolved sport, so 02's
  `defaultMetrics(record.sport ?? null)` is
  `Workout.defaultMetrics(Workout.sportEntry(record.sport))` (C-183).
- JS → Swift names, routes: `routeParse.parseGpx` → `GpxReader.parse`;
  `parseFit` → `FitDecoder.parse`; `parseWorkoutFile` →
  `WorkoutFile.parse(bytes:cal:)`; `FILE_PROBLEMS` → `FileProblem.words`;
  `fileProblemLine` → `WorkoutFile.problemLine`; `sourceIdOf` →
  `WorkoutFile.sourceId`; `previewWorkouts` → `WorkoutFile.previews`; the
  worker's `previewFile` → `WorkoutFile.previewFile`;
  `routeFiles.readWorkoutFiles` → `WorkoutFileReader.read`; `sniffFormat`
  → `WorkoutFileReader.sniffFormat`; `route.*` constants → `WorkoutRoute`
  statics (`ROUTE_TRIM_METRES` → `trimMetres`, …); a stored route's type
  is 01's `RouteValue` throughout.
- JS → Swift names, workouts: `ENTRY_MODES` → `Workout.entryModes`;
  `WORKOUT_KEYS` → `Workout.keys` (`WorkoutKey.allCases`); `SPORTS` →
  `Workout.sports`; `SPORT_IDS` → `Workout.sportIds`; `WORKOUT_FALLBACK`
  → `Workout.fallback`; `WORKOUT_FIELDS` → `Workout.fields`
  (`KnownField`); `MAX_MOVING` → `Workout.maxMoving`;
  `ROUTE_VISIBILITIES` → `Workout.routeVisibilities`; `getSport(id) ??
  WORKOUT_FALLBACK` and `sportOf(t) ?? WORKOUT_FALLBACK` →
  `Workout.sportEntry(_:)` and `Workout.sportEntry(of:)`;
  `paceDistanceFor` → `Workout.paceDistance(_:system:)`;
  `IMPORT_DESCRIPTION`, `IMPORT_WAITING_WORDS`, `IMPORT_NOTHING_WORDS` →
  `WorkoutImport.description`, `waitingWords`, `nothingWords`;
  `useWorkoutImport` → `WorkoutImportState` (TrackerKit) and
  `WorkoutImportViewModel` (app). Other specs keep citing the JS names
  ("09 `workout.rowFigure`").

**Proposed cross-spec rulings:**

- **C-177 No worker, no size cap.** iOS reads workout files in a
  `@concurrent` TrackerKit function (the app reads the bytes first, 23
  §6.18); there is no main-thread fallback, so `MAIN_THREAD_MAX_BYTES`
  has no counterpart, no file is refused for its size, and the line
  `…: it’s too big to read in this browser.` is never produced
  (`FileProblem.tooBig` keeps its web words for parity tests). This
  settles 12's I-77 at its default (a). Applies to 09, 12, 23.
- **C-178 Route and workout-file fixtures.** 05's
  `ios/Tools/export-trackerkit-data.mjs` gains a routes part: it runs
  `scripts/preview/fixtures/build.mjs --check`, copies the four sample
  files byte for byte to `Tests/TrackerKitTests/Fixtures/WorkoutFiles/samples/`,
  writes the bench's FIT files from `encodeFitForTest` to
  `…/WorkoutFiles/encoded/`, writes the import bench's files (`run.gpx`,
  `rides.fit`, `broken.gpx`, `plan.gpx`: 5.6.1) to `…/WorkoutFiles/import/`,
  and writes `Fixtures/workout-files.json` (each file's sniff, parse head
  and previews for routes off, public and private),
  `Fixtures/route-tracks.json` (5.1.12's 45 tracks, numbers as strings,
  with their polylines and lengths) and `Fixtures/workout-import.json`
  (each import file's `WorkoutFileResult` for routes off, public and
  private and the sports `run` and `ride`). Suites decode with
  `JSONDecoder`, never `JSONSerialization`. Porting `encodeFitForTest` to
  `Tests/TrackerKitTests/Support/` stays optional. Applies to 05 (the
  tool's owner) and 09.
- **C-179 Own keys only.** A ported table lookup (`SPORT_NAMES`,
  `SPORT_CODES`, `ENTITIES`, `FILE_PROBLEMS`, `WORKOUT_PROBLEMS` and any
  like them in other specs) reads the table's own keys; the JS prototype
  members (`constructor`, `__proto__`, …) are never a value. Where the JS
  result differed at `2ac5180` (`sportFromFit("constructor")`,
  `workoutProblemLine(name, "constructor")`), the Swift result is nil (a
  typed `ImportProblem?` can't name such a code). The web's behaviour
  was a bug, fixed on main by #175 (`42a9fe7`), so the web now gives the
  port's results (below). The rule stays for the port. Precedent: 05's
  `own(table, key)`.
- **C-180 GPX times.** `timeOf` reads with 01's `JSDate.parse` plus
  two forms V8 accepts and GPX writers emit: `YYYY-MM-DD HH:MM:SS[.fff]`
  with a space for the `T` (local time, as without an offset) and RFC
  1123 (`Tue, 20 Oct 2026 07:00:00 GMT`). Any other V8 legacy form reads
  as no time on iOS, and so do V8's lenient readings of ISO-shaped text
  (2.2.2: an impossible day rolled over, `2026-02-30T07:00:00Z` → 2 March;
  `T24:00:00Z` as the next midnight; `10/20/2026` as local midnight; the
  extended year `+002026-…`), which 01's "Swift choice" (`2026-02-30` →
  nil) already settles for the model. Either 01 adds the two forms to
  `JSDate.parse` (it is the one date parser) or `GpxReader` tries them
  after it; 01 decides.
- **C-181 Import instants in milliseconds.** `importRkey`,
  `importTimes`, `sameWorkout`, `importProblem` and the readers keep epoch
  milliseconds as `Double` from parse to print. 01 adds
  `JSDate.parseMs(_:cal:) -> Double?` and `ISOTime.string(ms:) ->
  String?` beside the `Date` forms (or makes the `Date` forms go through
  them). `ISOTime.string(ms:)` is `toISOString` whole: milliseconds
  truncated toward zero, a year outside 0000 to 9999 in the extended form
  (`+011496-08-14T05:20:00.000Z`, `-001143-12-04T21:13:20.000Z`), and nil
  outside ±8.64e15 ms, where the JS throws a `RangeError` (`FitDecoder`
  turns that nil into `.damaged`, 3.3). Whether `parseMs` reads the
  extended form back, as V8 does, is 01's call (2.2.6 says what differs
  if it does not). The milliseconds are needed because
  `Date(timeIntervalSince1970: ms / 1000)` and back does not return every
  millisecond (exact for every value tried from 2015 to 2036, about 4 %
  wrong across 1970 to 2100: 5.1.11), and an import's rkey must
  match the web's. 02's `importWorkouts` passes its `now` the same way.
- **C-182 `jsNumber`'s string grammar.** 01's `jsNumber(.string(s))`
  is JS `StringNumericLiteral` after `JSText.trim`: decimal (sign,
  fraction, exponent, `Infinity`), unsigned `0x`, `0o`, `0b` integers in
  either case; everything else (`1_0`, `-0x10`, hex floats `0x1p3`,
  `nan`, `inf`) is `NaN`. Swift's `Double(String)` accepts hex floats,
  `nan` and `inf` and refuses `0b11` and `0o7`, so it can't be the whole
  implementation. 5.2.1's `lat` rows are the vectors.
- **C-183 One subject, one resolved sport.** The JS functions take a
  tracker in three shapes (a store record's `value`, a draft's `config`,
  the object itself: `modeHolder`); Swift gives them one input,
  `WorkoutSubject` (`init(_ record: TrackerRef)`, `init(substrate:uri:did:holder:)`,
  `init(jsObject:)` keeping `modeHolder`'s edge cases), and every function
  also takes a `TrackerRef?` so store code never builds one. A sport is
  resolved once at the call site to a `Workout.Sport` (`sportEntry(_:)`,
  `sportEntry(of:)`: an unknown or absent id is `Workout.fallback`), and
  every words, metrics and goal function takes that `Sport`, never a
  string. Applies to 02, 04, 05, 06, 07, 08, 12, 20 wherever they call
  `workout.js`.
- **C-184 An import's cells are 02's.** `Workout.importFields`
  returns `[JSONValue]`, `#fieldValue` objects `{ key, value: .int }` in
  `WORKOUT_KEYS` order, the type of 02's `ImportWorkout.fields`; a cell
  whose `toStored` is nil (past `Int`) is left out. 20's
  `HealthWorkoutCopy.fields` (written `[JSONObject]` at `ddecb23`'s pass)
  takes `[JSONValue]`, so a copy reaches `importWorkouts` without a
  mapping. Applies to 02, 09, 20.
- **C-185 A HealthKit import reuses the file import's functions.**
  `WorkoutImport.rowShape` and `WorkoutImport.rowIsWorkout` are public in
  Swift (private in the JS), which settles C-215. 20's engine makes
  2.6.6's calls and never copies one: `WorkoutFile.importProblem` (must be
  nil), `WorkoutRoute.importRkey`, `WorkoutImport.readerRoutes` (the
  effective routes setting: nil in a space or where the part can't be
  written), `WorkoutRoute.storedRoute` inside the call that holds the
  points, 02's `heldEntryRkeys`, `rowShape`, `rowIsWorkout`,
  `WorkoutRoute.sameWorkout`, then `WorkoutImport.importRows(_:previews:cal:)`
  or its three calls (`WorkoutRoute.importTimes` with no `now`,
  `Workout.importFields`, the route reduced as `importRows` reduces it),
  then 02's `importWorkouts`. So a Health workout and a file of the same
  run get the same rkey rule, cells and route. Applies to 09 and 20 (20
  §7.6 adds the `importProblem` gate beside its step 10's `.noFigures`,
  and reads `readerRoutes` where it reads `tracker.routes.visibility`).
- **C-186 The import hook in two halves.** `useWorkoutImport`'s
  rules are TrackerKit's `WorkoutImportState` (pure, Linux-tested; one
  ticket per read in flight, so a replace read never hides an append
  still reading: the web's quirk, 2.7, is not kept); the app's
  `WorkoutImportViewModel` holds the picked bytes, runs the reader in a
  `Task` per read, reads the store and commits. It claims no overlay
  (`findOverlay` is not ported and 11's `setOverlayBusy` is a no-op: an
  App Store update never reloads a running app), so 12 §7.13's "the
  sheet's overlay is busy (11's `setOverlayBusy`)" sentence drops out.
  The bytes, previews and candidates never outlive the sheet (never the
  disk, the snapshot, `UserDefaults`, the outbox, a URL, a toast or a log
  line). Applies to 09, 11, 12.

I-58 is settled at its default (a): 02 declares `ImportWorkout`
in `Store/Core/StoreTypes.swift` and 09's `importRows` returns it.
10's C-188 is taken: 3.2's `RouteProjection` carries `points`, the
pairs its `d` prints (5.1.9).

**Pitfalls for 00 §6.4:** `JSONSerialization` on Linux is not correctly
rounded for doubles (47,347 of 108,986 17-digit values off in the last
bit; `JSONDecoder` exact), so fixtures and anything comparing numbers
decode with `JSONDecoder`. Epoch milliseconds through `Date` and back are
not exact for every value (about 4 % wrong across 1970 to 2100, none
found from 2015 to 2036; C-181). A JS `%` on a double is
`truncatingRemainder(dividingBy:)`, never `Int`'s `%` after a conversion
(the fraction and the sign are kept: FIT's compressed timestamps, 2.2.5).
`toISOString` prints a year outside 0000 to 9999 as a sign and six
digits (`+011496`, `-001143`, `+275760`) and throws outside ±8.64e15 ms
(C-181).

**Owner questions:**

- **I-70 A size limit on iOS.** The web's worker reads any size, and
  so does iOS by C-177, holding the file and its points in memory
  while one file is read (its bytes, its decoded text and its points;
  not measured). Options: (a) no limit, as the web's worker; (b) refuse a file
  over 200 MB with `Couldn’t read {file}: it’s too big to read on this
  device.` Default: (a). 23 notes that how large a file an iPhone takes is
  unverified.
- **I-71 A figure that rounds to nothing.** `importFields` tests
  `> 0` on the real figure before rounding (2.5), so a heart rate of 0.4
  bpm stores `hr 0` and a distance of 0.0004 m stores `distance 0`, cells
  no hand-logged row would hold (moving time already drops 0.4 s, which
  rounds to 0; checked with Node at `ddecb23`). Options: (a) as the web; (b) leave out a
  cell that rounds to 0, elevation excepted (0 m is a real elevation).
  Default: (a). (b) would be a web change in `workout.js#importValue` and
  the same in Swift, since a file and a Health import on either platform
  must store the same integers.

**Web fixes for the owner** (not iOS work; fixed on main by #175,
`42a9fe7`): at `2ac5180` `routeParse.js` looked words up in plain
objects, so a GPX whose `<type>` was `constructor` (in a case the
camel-case step leaves whole: `CONSTRUCTOR`, ` Constructor `) got a sport
that was a function, the worker's `postMessage` threw `DataCloneError`,
and the page parsed the file on its own thread (`__proto__` gave
`Object.prototype`, which cloned as `{}` and read as a sport the app
doesn't know, 2.2.9); `fileProblemLine(name, 'constructor')` printed
`function Object() { [native code] }` (`'toString'` its own function),
and `workoutImport.js`'s `workoutProblemLine(name, 'constructor')`
printed `…: undefined.` (5.6.4). #175 reads every one of those tables by
own key, with `Object.prototype.hasOwnProperty.call` (the web's own
convention, as in `units.js`; `Object.hasOwn` is missing before Safari
15.4), and adds `routeParse.js#isFileProblem`, which the worker reads.
The web now gives the port's results for these inputs, checked with
Node 22 on the merged tree: `&constructor;` stays as written, the sport
is null, the problem lines read `unknown` and `no-figures`, and a
`__proto__` type on a run gives cadence 152 spm (2.2.9).
`check-routes` gained a group for it (843 checks) and
`check-workout-import` four rows (172).

**Build-plan items (README):**

- **Phase 0**: the export tool's routes part (C-178), its committed
  outputs beside the other fixtures, the import bench's files included.
- **Phase 2, new item K2.1b "Workouts and routes, the core"** (09 §3.2,
  §3.6: `Workout.swift`, steps W1 and W2, and `WorkoutRoute.swift`, R1 to
  R3, with 5.1 and 5.5): after K1.1 (`jsRound`, `jsNumberString`,
  `jsToFixed`, `JSCalendar`, `JSText`, `JSDate` with C-180 and
  C-181, `jsNumber` with C-182), K1.2 (`JSONValue`, `RouteValue`,
  `SportID`, `FormEntryMode`, `toStored`), K1.3 (`TID.from`), K2.1
  (`DurationText`, `JSFormat`) and 07's K2.1a (`Units`, `Figures`); before
  K2.2 and 08's `FieldPrivacy` item, 07's K2.4a, K2.4's `DatasetSchema`, K2.5
  and K2.6 to K2.8, which call it, and before K3.5 and K3.6, whose
  `cleanRoutes`, `copyTracker`, workout clone and `importWorkouts` call
  it (02 §4 steps 8 and 11c; 3.4's `CadenceUnit` and `WorkoutSummary`
  declarations come with it).
- **Phase 2, new item K2.1c "Workout files"** (09 §3.3 to §3.5:
  `GpxReader`, `FitDecoder`, `WorkoutFile`, `WorkoutFileReader`, R4 to
  R7, with 5.2 to 5.4 and the fixtures): any time after K2.1b.
- **Phase 2, new item "The import's model"** (09 §3.7 and §3.8:
  `WorkoutImport.swift` and `WorkoutImportState.swift`, W3 and W4, with
  5.6 and 5.7): after K2.1c, 08's `FieldPrivacy` item
  (`routeVisibility`), K2.5 (`TrackerForm`'s route words) and 05's
  `TrackerPage.dayWords`, and after 02's plain import types
  (`ImportWorkout`, `ImportResult`, `ImportRoutes`, `RouteWriteState`, in
  `Store/Core/StoreTypes.swift`): with K2.9 if those types land first,
  else right after the K3 item that declares them.
- **K3.6** (02 §4 step 11c, `importWorkouts`) needs K2.1b, as 02 says.
- **Phase 5, A5.8**: 12's import sheet (§7.13) with W5's
  `WorkoutImportViewModel`, after K3.6, the import's model and 23's
  `PickedFiles` and `WorkoutFileTypes`.
- **20's K3.7b and N6.3c** need K2.1b, K2.1c (`WorkoutFile.importProblem`
  and `WorkoutSummary`), the import's model (`readerRoutes`, `rowShape`,
  `rowIsWorkout`, `importRows(_:previews:cal:)`) and K3.6.

**For 20 (the HealthKit workout import), exactly what it calls** so that
it writes what a file import writes (2.6.6, C-185), per workout:
build a `WorkoutSummary` in `summarise`'s base units (`startedAt` and
`endedAt` as `ISOTime.string`, `sport` one of the six, `sportNamed:
true`); `WorkoutFile.importProblem(summary, cal:)`, which must be nil;
`WorkoutRoute.importRkey("healthkit:" + uuid, startedAt:cal:)`;
`WorkoutImport.readerRoutes(tracker, writeState:
store.routeWriteState(tracker))`; `WorkoutRoute.storedRoute(points,
visibility:)` inside `HealthSource.route(of:visibility:)`, returning its
`.raw`; 02's `heldEntryRkeys`, `WorkoutImport.rowShape(row)` and
`WorkoutImport.rowIsWorkout(shape, startedAt:date:distance:cal:)` against
the tracker's rows, `WorkoutRoute.sameWorkout` between workouts of one
pass; then `WorkoutImport.importRows(tracker, previews:
[WorkoutPreview(…)], cal:)`, or
`WorkoutRoute.importTimes(startedAt:endedAt:nowMs: nil, cal:)`,
`Workout.importFields(tracker, summary)` and the route
reduced as `importRows` reduces it; then 02's
`TrackerStore.importWorkouts(_:_:now:)`. Not its: `importCandidates`,
the sheet's words, the readers and `WorkoutImportState`.

**Added by the reconcile:**

- **New files for 00 §4:** none. **Renames for 00 §5:** none.
- **Pitfall for 00 §6.4** (replacing the `Date` sentence above): a `Date`
  that stands for a JS time becomes milliseconds or a string only through
  01's `ISOTime.string(_:)` (its internal `JSEpoch.ms` snaps to the whole
  millisecond) and `JSDate.parseMs`, or inside TrackerKit 04's
  `JSEpoch.ms`, never `(t.timeIntervalSince1970 *
  1000).rounded(.towardZero)` by hand: that gives one short for 8,742 of
  200,001 whole milliseconds from 1970 to 2100 (the reconcile's probe,
  5.1.11). It applies to 02's `importWorkouts` `now`, which now reads
  `JSEpoch.ms` (02 §2.29, settled by the fold), and to 20.
- **C-180** is answered by 01's C-116 (`JSDate.Forms.gpx`): of
  its "either 01 adds the two forms or `GpxReader` tries them", the first.
  `T24:00:00Z` and the extended year, which it lists among V8's readings
  iOS refuses, are read on iOS (01's `.model`, C-115).
- **C-181** is answered by 01's C-115 (`JSDate.parseMs`,
  `ISOTime.string(ms:)`); `parseMs` reads the extended form back, so
  2.2.6's difference is gone.
- **C-182** is built (K1.2's `jsNumber(string:)`, `JSCoercionTests`;
  01 confirms it).
- **C-149** (05's, proposed; it applies to 09's suites) is taken:
  the fixtures 5 and R0 name come from `ios/Tools/routes-fixture.mjs`
  and `ios/Tools/workout-import-fixture.mjs`, verbatim copies of the
  benches' builders, and 5.1.12's walks from `ios/Tools/route-walks.mjs`.
  C-178 stands beside it.
- **Conflict for 05:** its reconcile names this spec's file
  `Util/Workout/Workout.swift`; it is `Util/Workouts/Workout.swift`
  (3.1).
- No new C-new or I-new (the next stay C-187 and I-72).
- **Build plan (README):** K2.1b's "`JSDate` with C-180 and
  C-181" is 01's K1.1 follow-up (`JSDate.parseMs`, `JSDate.Forms`,
  `ISOTime.string(ms:)`), which lands before K2.1b (R3) and K2.1c (R4);
  "`jsNumber` with C-182" is done (K1.2).
- **For 20:** 20's reconcile takes both of 2.6.6's differences (its step
  2 is `WorkoutFile.importProblem`, its routes `readerRoutes`) and
  `HealthSource.route(of:visibility:)` now takes a `RouteVisibility`,
  called only with `readerRoutes` set, as step 5 has it (20 §7.6 as read
  in this pass).

### Build (2026-12-17: TrackerKit S0.8, K2.1b and K2.1c, what the build found)

S0.8 built R0 (the export tool's routes part: 69 workout files and three
JSONs, 05 §4.2 step 0); K2.1b built R1 to R3, W1 and W2
(`WorkoutRouteTests` 26, `WorkoutTests` 40); K2.1c built R4 to R7
(`GpxReaderTests` 16, `FitDecoderTests` 14, `WorkoutFileTests` 20,
`WorkoutFileReaderTests` 7). The package stands at 480 tests in 45 suites.
Their verifies ran differential harnesses against Node 22 (K2.1b 59,085
cases, every difference C-180, C-184, libm or V8's `10 ** p`; K2.1c
10,000 fuzzed GPX files, 3,000 FIT files and the GPX times), and each
section below now says what was built and why.

| Section | Change | Rests on |
|---|---|---|
| 0.1 fact 6 | Build (2026-12-17): libm's drift as measured (fdlibm against glibc for a few percent of `sin`, `cos`, `asin`; 0.2 m near the antipode); the tolerance on points not nearly antipodal; Apple's libm, unchecked, moves an exact vector to it | K2.1b's verify |
| 0.1 fact 7 | Build (2026-12-17): `trunc(ms)` after refusing a negative or non-finite `ms` | `route.js#importRkey`; `WorkoutRouteTests` |
| 0.1 fact 14 | Build (2026-12-17): decode with `TrackerJSON.decode` (`decoder` some 15× slower under `swift test`) | S0.8's verify; 00 pitfall 43 |
| 2.2.2 | Build (2026-12-17): the tokenizer's quadratic cost on unmatched `<` and the port's memo (linear, `unmatchedTextIsLinear`); paired surrogate entities join; a lone surrogate can reach a type too; the forms V8 reads and iOS refuses gain a year-month or year with a time, `±HHMM` after `T`, a one-digit day before a time and junk before a year | K2.1c's build and verify; C-180; Node |
| 2.2.9 | Build (2026-12-17): C-179's cadence consequence (a `__proto__` type: the web's cadence null, the port's the tracker sport's) | `WorkoutFileTests.protoTypeCadence`; C-179 |
| 2.2.10 | Build (2026-12-17): a time `iso` can't print gives `startedAt` nil and an empty `sourceId` part; the cadence line points to 2.2.9 | `WorkoutFile.swift` |
| 2.2.11 | Build (2026-12-17): `importProblem` parses with `JSDate.parseMs(.model)` | `WorkoutFile.swift`; C-115 |
| 3.2 | Build (2026-12-17): the codec on `Double` (`truncatingRemainder`, `rounded(.down)`, nothing for a non-finite delta), and V8's runtime `10 ** p` | `WorkoutRoute.swift`; K2.1b's build and verify |
| 3.6 | Build (2026-12-17): `WorkoutSubject.init(jsObject:)`'s substrate (a string as it is; a truthy non-string never `""` or `"dataset"`; a falsy one nil) | `workout.js#isWorkout`; `isWorkoutOverSubjects` |
| 4 | Build (2026-12-17): R1 needs 3.3's `TrackPoint`, declared in `WorkoutFile.swift` with W1's `CadenceUnit` and `WorkoutSummary`; what is built; `benchRunIsFitRun` ties `WorkoutTests.fitRun` to the decoder | K2.1b, K2.1c |
| 5 intro | Build (2026-12-17): `encoded/` described as built (5.2.3's spec, 5.2.4's cuts, chains, orders and `raw-*`, check-routes' `bench-*`); `import/` and `workout-import.json` listed; `workout-files.json` holds `readWorkoutFiles`' answer with the entry's tracker sport; the sizes; built at S0.8; `TrackerJSON.decode` | S0.8's build and verify |
| 5.1.12 | Build (2026-12-17): 54,493 points in 3.7 MB; `WorkoutRouteTests` reads all 45; the libm figures | K2.1b's verify |
| 5.2.5 | Build (2026-12-17): the records-only row holds with no tracker sport (with `run`, cadence 169 spm) | S0.8's build |
| 5.2.8, 5.2.9, 5.4 | Build (2026-12-17): the inputs with no Swift form (`true`, `kml`, an `ArrayBuffer`, `null`, `42`); `Data()` is `unknown`, nil bytes `damaged` | K2.1c's build |
| 5.5.8 | Build (2026-12-17): the "With 07" rows go with K2.4a's `TrackerMetrics` | README K2.4a |
| 5.6.1 | Build (2026-12-17): `workout-import.json` also holds the seven-file `readWorkoutFiles` run; built at S0.8 | S0.8's build |
| Verification log | Build (2026-12-17): the first and second passes' "Not verified" notes say what is since built and checked | K2.1b, K2.1c |

### Merge (2026-12-17: main `42a9fe7`, #175's own keys)

Main moved from `2ac5180` to `42a9fe7` with #177 (P9.2, P9.3) and #175.
#177 touched none of this spec's seven files. #175 changed three:
`routeParse.js` (its tables read by own key, `isFileProblem`),
`routeParse.worker.js` (it reads `isFileProblem`) and `workoutImport.js`
(`workoutProblemLine` by own key). That is C-179, so the port's results
are unchanged and the web now matches them. Checked with Node 22 on the
merged tree: `check-routes` 843 pass, `check-workout-import` 172/172,
`check-workouts` 672/672, and a probe of each changed input against the
same probe at `2ac5180`.

| Section | Change | Rests on |
|---|---|---|
| Header, benches | Merge (2026-12-17): the files at `42a9fe7`; the benches' counts at both commits | `git diff 2ac5180 42a9fe7`; Node 22 |
| 0 facts 12, 14 | Merge (2026-12-17): the web reads own keys since #175; what it printed at `2ac5180` | #175; Node 22 |
| 1.2 | Merge (2026-12-17): 882 lines; `isFileProblem` | `routeParse.js` |
| 1.6 | Merge (2026-12-17): `WORKOUT_PROBLEMS` read by own key | `workoutImport.js` |
| 2.2.1, 2.2.3, 2.2.9 | Merge (2026-12-17): `isFileProblem`, `hasOwn(ENTITIES, …)`, `hasOwn(SPORT_NAMES, …)`; a `__proto__` type's cadence now 152 spm on the web too | Node 22 (`{"sport":null,"cadence":152,"cadenceUnit":"spm","sportNamed":true}`) |
| 2.4, 2.6.2 | Merge (2026-12-17): the worker's `isFileProblem`; `workoutProblemLine`'s own-key `why` | #175 |
| 3.4, 5.2.8, 5.6.4 | Merge (2026-12-17): the web's results now nil's | Node 22 |
| For 00 (C-179), web fixes | Merge (2026-12-17): fixed on main by #175; the rule stays for the port | 00's C-179 row |

### Update (2026-12-17: web 7ad3c23, #177's rest and #176)

`git diff 42a9fe7a 7ad3c23e` over the seven files in scope, their
benches (`check-routes`, `check-workouts`, `check-workout-import`), the
entry lexicon's `#route`, `RouteFigure.jsx`, `RouteLine.jsx`,
`ImportSheet.jsx`, `api/og.js`, `utils/og.js`, `docs/OG.md` and the
harness's `fixtures/` is empty. #176 changed `trackerStore.js` only in
what 14 reads (`syncConnectedTracker`'s `records`, `syncLibraryCount`,
`networkAccount`), not `importWorkouts` or `routeWriteState`, and
`scripts/preview/fixture.mjs` only by its `library` variant. Checked
with Node 22 at `7ad3c23`: `check-routes` 843, `check-workouts`
672/672, `check-workout-import` 172/172, as at `42a9fe7`. Nothing for
00 or the README.

| Section | Change | Rests on |
|---|---|---|
| Header | Critic (2026-12-18): the spec follows `7ad3c23`; #176 changed none of its files, benches, the `#route` lexicon or what it reads for context but the harness's `library` variant | `git diff 42a9fe7a 7ad3c23e`; Node 22 |
| 3.2 | Critic (2026-12-18): `WorkoutRoute`'s internal `jsMax` and `jsMin` named, as built: Swift `internal`, never `private`, because `Workout.countWords` reads `jsMax` and 04's `Analytics` (04 §4, step 7) reads both; JS `Math.max` and `Math.min` of two numbers (NaN, signed zeros), where Swift's `max` and `min` follow the argument order | `WorkoutRoute.swift` L758, L765 at `cbf4c1d3` (`static func`, no modifier); `Workout.swift` L296 and `Analytics.swift` L413, L414; Swift 6.4.1 and Node 22 on `max(1, NaN)` and `max(0, -0)`; the critic's G6 |
| 3.2 | Critic (2026-12-18, wave 3 fold): the codec note's powers of ten as measured: V8's runtime `10 ** p` is the nearest double up to p 22 and not always past it (off at 26, 29, 34, 36, 39, …; the nearest at 23, 24, 25, 27, 28, 30), off at some negative p (4, 5, 17, 20, 21, 23, …); Foundation's `pow` on Linux off only at 23 (an exact tie) and 210; the coarse line's precision is 4 (`og.js`'s `coarseRoute(polyline, { maxPoints: 80, precision: 4 })`), not 1. Agrees with 00's pitfall 60, which cites this section | Node 22.23.5 (`b ** p` and `Math.pow` through a function parameter against `Number('1e' + p)`, p −323 to 308); Swift 6.4.1 on Linux (`pow(10, p)` against `Double("1e\(p)")`; `pow(10, 23)` is 100000000000000008388608, `1e23` 99999999999999991611392); `route.js` L541, `utils/og.js` L43, `api/og.js` L265 at `7ad3c23`; `WorkoutRoute.swift` L351 to L352 |
| 3.2 | Update (2026-12-18, K2.2 wave 3): the codec note's consequence checked again: past p 22 an encode's integers can differ too, not only a decode's last bit (both sides compute the factor once for both directions); below 0 only a decode's last bit can, since from p −4 down, where V8 is first off, every position rounds to 0 on both. The first fold's figures stand | Node 22.23.5: `b ** p` against `Number('1e' + p)`, p −323 to 308 (off at 26, 29, 34, 36, 39, 42, …; at −4, −5, −17, −20, −21, −23, …; the nearest at 1 to 22 and at 23, 24, 25, 27, 28, 30), and `encodePolyline([{ lat: 1, lon: 1 }], 26)` against the same encoder over `Number('1e26')`, which differ; Swift 6.4.1 on Linux, `pow(10, p)` against `Double("1e\(p)")`: off at 23 and 210 only; `route.js` L303 to L304 and L320 to L322; `WorkoutRoute.swift` L351, L371 and L391 |

### Merge (2026-12-18: main d56a583, #179's GPX scanner)

Main moved from `7ad3c23` to `d56a583` with #179 ("Read GPX in linear
time: a scanner in place of parseGpx's expression"), merged into this
branch at `88e10b9`. #179 changed one of this spec's seven files and one
of its benches: `routeParse.js` (1035 lines; `parseGpx` reads its
matches from `gpxTokenizer`, a scanner finding, left to right, the
matches of the expression kept in its comment, with the module-private
`gpxMatch`, `isNameStart`, `isNameChar` and six char codes, and a
test-only export, `gpxTokensForTest`) and `check-routes.mjs` (two new
groups, the scanner against the expression match for match and its
time on sixteen unmatched texts, and `gpxTokensForTest` in the split
group's export list); it also notes `gpxTokensForTest` in
`docs/design/data-map.md`. The expression on an unmatched `<` took time
quadratic in the text, and past about 8 MB of attributes outside quotes
threw a `RangeError` the worker answered `damaged`; the scanner reads
both in linear time and reads such a file on, as the port's `GpxReader`
does, so the port's results are unchanged and one difference from the
web is gone. Checked with Node 22 on the merged tree: `check-routes`
995/995, `check-workout-import` 172/172, `check-workouts` 672/672, and
the three exporters write nothing (`export-trackerkit-data` 86 files,
0 written; `export-tokens` 3 files and `export-collation` 1, 0 written;
run in a scratch `git archive` of `88e10b9`). For 00 and the README:
a line in either that says the web's GPX tokenizer is quadratic, or
that the web keeps the cost (00's list cites 09 §2.2.2 for it), no
longer holds.

| Section | Change | Rests on |
|---|---|---|
| Header, benches | Merge (2026-12-18): the spec follows `d56a583`; what #179 changed of its files; `check-routes` 995 checks at `d56a583` (843 at `42a9fe7` and `7ad3c23`), its last two groups the GPX tokenizer's and the four before them `workout.js`'s | `git diff 7ad3c23e d56a5833`; Node 22 |
| 0 fact 8 | Merge (2026-12-18): the web's tokenizer is a scanner too, finding the expression's matches; both read in linear time; the port reproduces the expression's quirks | `routeParse.js` L119 to L255 at `d56a583` |
| 1.2 | Merge (2026-12-18): 1035 lines at `d56a583`; `gpxTokensForTest(text)` (TEST ONLY, `check-routes` only); the module-private list gains `C_BANG`, `C_DQ`, `C_SQ`, `C_SLASH`, `C_GT`, `C_QUESTION`, `isNameStart`, `isNameChar`, `gpxMatch` and `gpxTokenizer`, and names `hasOwn`, the own-key test #175 added at `42a9fe7`, which the list left out | `routeParse.js` L48, L149 to L167, L1030 at `d56a583`; `git show 42a9fe7a:src/utils/routeParse.js` L48 |
| 2.2.2 | Merge (2026-12-18): the tokenizer is a scanner on both sides, the expression quoted from `routeParse.js`'s comment with its match shape; the cost as behaviour: both scanners linear (the web's terminator memos and marked dead ends, the port's as built at K2.1c), the expression quadratic where `<` never matches (#179's 27 s for 300 KB of `<a "`, the bench's 4 to 77 s for its sixteen texts) and out of stack past about 8 MB of attributes, which neither scanner is; "the web still has the quadratic cost" dropped; the port's scanner walks UTF-8 bytes, the web's UTF-16 code units | `routeParse.js` L119 to L147 at `d56a583`; `check-routes.mjs` L1365 to L1385; Node 22 (9 MB of attributes in a `<trk>`: the expression `RangeError: Maximum call stack size exceeded`, the scanner 4 matches, `parseGpx` no workouts; 4 MB: both 4 matches) |
| 5.2.1 | Merge (2026-12-18): the web's two tokenizer groups named as its own equivalence and timing checks, with what each reads; their port counterparts (`unmatchedTextIsLinear`, K2.1c's differential); the eight unmatched texts that test doesn't read, read by a scratch Swift test; `gpxTokensForTest` has no Swift counterpart and the fixtures' parse heads are unchanged. No vector ported | `check-routes.mjs` L1297 to L1517 at `d56a583`, run with a count printed in a scratch copy (219,923 texts, 852,515 matches, 0 differing); a scratch `GpxWebRowsTests` on `GpxReader` (Swift 6.4.1, debug: the sixteen texts at 300 KB in 0.01 to 0.19 s and at 1.2 MB in 0.03 to 0.65 s, each `damaged`; the 9 MB tag no workouts in 0.58 s); the exporter writing nothing |
| 5.5.9 | Merge (2026-12-18): its heading names the four `check-routes` groups before the last two | `check-routes.mjs` L1220 to L1295 |
| Header | Critic (2026-12-18, wave 3 fold): `check-routes` reads `gpxTokensForTest` in the first of its two new groups and lists it among the split group's exports, where the header said it reads it in both new groups; the timing group calls only `parseGpx` | `check-routes.mjs` at `d56a583`: L286 (the split group's export list), L1393 to L1413 (the tokenizer group's calls), L1496 to L1517 (the timing group, `R.parseGpx` alone); the critic's c2B-5 |

## Update log (2026-12-25: as built)

Built (README K2.1b, K2.1c, K2.6, K3.3a, A5.8, N6.3c). Corrected in place: §3's
`countWords`. The rest:

| Section | As built |
|---|---|
| §2.7, "A quirk" | there are two. Besides the count dropping to 0, an append that answers before the replace it was begun after is lost, since the replace writes over it. The port keeps neither (`WorkoutImportState`: one ticket a read; `aReplaceNeverDropsAnAppend`) |
| §3 | `Workout.rowFigure` takes `locale:` too: its plain figures are grouped as the reader's are ("Calories 1.234 kcal") |
| §3.8 | the import's view model takes a `StoreClock`; the picked file is read with `NSFileCoordinator`, off the main actor, and one over 100 MB reads as damaged (C-177) |
| §2.4 to §2.6 | `simplify` and the trim are quadratic on a track that turns back on itself, or whose points share one time (a 2 MB file took 43 to 50 s). Both stop after a set number of measures (100 million, and 50 million for the ends): past it `simplify` keeps evenly spaced points, and a public line whose ends can't be cleared is cut whole, so no route is saved. The web does the same since 26 December 2026 |

## Update log (2026-12-26: the web's last round)

`../web-faults.md` §2; 00 C-274. Here: a row's distance, elevation and speed,
a count of workouts and the import's "0.3 mi" print in the reader's signs
("10,2 km" in German); a moving time and a pace are clocks and stay in 0 to 9.
`speedOf` takes a locale, `paceOf` none, and `importPrivacyNote` and
`importPrivacyLine` take the viewer (§3).
