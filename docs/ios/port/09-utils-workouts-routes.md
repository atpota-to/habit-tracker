# iOS port spec 09: utils-workouts-routes (workouts, routes, GPX and FIT import)

Scope of this file, at web `ddecb23`:

- Routes and reading workout files (P8.6, D-28 decisions 2 to 4), each file
  read in full: `src/utils/route.js`, `src/utils/routeParse.js`,
  `src/services/routeFiles.js`, `src/services/routeParse.worker.js`
  (sections 1.1 to 1.4, 2.1 to 2.4, 3.2 to 3.5, 5.1 to 5.4).
- Workouts and the import's model (P8.5, P8.7): `src/utils/workout.js`,
  `src/utils/workoutImport.js`, `src/hooks/useWorkoutImport.js` (sections
  1.5 to 1.7 and on, written in their own pass).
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
- Benches: `scripts/check-routes.mjs` (817 checks; its last four groups are
  `workout.js`'s and belong to the second pass) and the `routeFiles.js`
  groups of `scripts/check-workout-import.mjs` (168 checks in all).

Target: `ios/Packages/TrackerKit`. **Everything in sections 1 to 3 belongs in
TrackerKit** and builds on Linux (Foundation only). The one Apple-only half
is reading a picked file's bytes under its security scope, which 23 §6.18
already specifies (`PickedFiles.read`, app target); TrackerKit takes those
bytes and returns previews (3.5).

This spec builds on `01-model.md` (`JSONValue`, `RouteValue`,
`RouteSettings`, `RouteVisibility`, `SportID`, `TID.from(micros:clockId:)`,
`ISOTime`, `JSDate`, `jsNumber`, `Array.stableSorted(by:)`), 00 §3.10's
`Util/Core/` helpers (`jsRound`, `jsNumberString`, `jsToFixed`,
`JSCalendar`; 06's `JSText.trim` and `JSText.isWhitespace`), `08`
(`fieldPrivacy.splitRow`, which routes a stored route into the entry or the
part), `02-store.md` (`importWorkouts`, `routeWriteState`,
`heldEntryRkeys`), 23 §6.18 (`PickedFiles`, `WorkoutFileTypes`) and 12
§7.12 to §7.13 (the drawing and the sheet). Other specs cite this one as
"09 `route.storedRoute`", "09 `routeParse.summarise`" and so on.

Every expected value quoted in section 5 was produced by running the JS under
`TZ=Europe/London` with Node 22 (default locale `en-US`). Nothing in these
four files reads the clock; `importTimes` reads the local zone (its `date`)
and takes `now` as a parameter.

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
   (section 5.1.12); path sums can differ in the last bit, so tests compare
   distances with a relative tolerance of 1e-12 and polylines exactly.
7. **An import's rkey** is `TID.from(micros: trunc(ms) * 1000, clockId:
   hash32(sourceId) & 0x3ff)` (01): the same workout from the same file
   always gets the same rkey on the web and on iOS, so a re-import from
   either upserts. `hash32` is FNV-1a over UTF-16 code units, not bytes.
   The instant is epoch milliseconds kept as a number end to end
   (C-new-09-5), never round-tripped through `Date`.
8. **The GPX reader is a hand scanner, not an XML parser and not a
   regular expression engine on iOS** (no `XMLParser`, `NSRegularExpression`
   or Swift `Regex`: ICU's and Swift's `\w` and `\s` are Unicode, the JS
   `\w` is ASCII). It reproduces the JS tokenizer's quirks exactly (2.2.2):
   a stray `<` is text, a closing tag matches by local name, an attribute
   is found by a raw search, not parsed.
9. **The FIT decoder never traps.** Every read is bounds-checked; a short,
   cut or corrupt file is `damaged`, a file without `.FIT` at byte 8 is
   `unknown`. It reads both CRCs (a header CRC of 0 is skipped, a file CRC
   never is), definition and data messages, both byte orders, compressed
   timestamp headers, developer fields (skipped) and chained files.
10. **The Web Worker has no iOS counterpart beyond `@concurrent`.** The
    reading runs off the main actor in TrackerKit; there is no main-thread
    fallback, so no `MAIN_THREAD_MAX_BYTES` cap and no "too big" line
    (C-new-09-1). The words stay in `FileProblem` for parity and are never
    produced on iOS.
11. **A file's format goes by its bytes, then its name** (`.FIT` at byte 8;
    `<?xml` or `<gpx` after a BOM and white space; else the extension),
    never by its type (a `.fit` file arrives as `application/octet-stream`
    or with no type at all).
12. **Table lookups read own keys only** (C-new-09-3). The JS looks words up
    in plain objects, so `sportFromFit("constructor")` returns the `Object`
    function and a GPX `<type>constructor</type>` breaks the worker's
    `postMessage` (section 2.2.9); the port returns nil there.
13. **`route.js` is the one file everything else imports**: the store, 08,
    the OG card, the drawing and the import model take only its geometry
    and keys. The readers stay in their own files so nothing outside the
    import calls them (the web keeps them out of the first chunk; on iOS it
    is a dependency rule, section 3.1).
14. **Test fixtures are the harness's own sample files, byte for byte**
    (C-new-09-2), and every fixture double is decoded with `JSONDecoder`,
    never `JSONSerialization`: on Linux the latter misreads the last bit of
    about 43 % of 17-digit doubles (measured, section 5).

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
| `decodePolyline(str, precision)` | fn | its points, `[]` when malformed | `RouteFigure.jsx` (12), `api/og.js` |
| `isRouteShape(route)` | fn | the lexicon's `#route` and nothing else | `fieldPrivacy.js` (08), `trackerStore.js` (02), `workoutImport.js` |
| `isPublicRoute(route)` | fn | a route that says 500 m or more were cut | `fieldPrivacy.js` (08), `workoutImport.js` |
| `despike(points)` | fn | the bad fixes at either end dropped | here |
| `clearOfEnds(points, ends, metres)` | fn | cut until clear of the ends as the crow flies | here |
| `storedRoute(points, visibility)` | fn | THE route a workout writes | `routeParse.js`, `fixture.mjs`; 20 (HealthKit) |
| `coarseRoute(polyline, opts)` | fn | the OG card's line | `utils/og.js` (06 `ogRouteParam`) |
| `routeBounds(points, { precision })` | fn | `{ minLat, maxLat, minLon, maxLon }` | here |
| `projectRoute(points, opts)` | fn | an SVG path in a box | `RouteFigure.jsx` (12), `api/og.js` |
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

### 1.2 `src/utils/routeParse.js` (875 lines; imports only `./route.js`)

| Export | Kind | What | Callers |
|---|---|---|---|
| `FILE_PROBLEMS` | frozen object | a file problem's words (2.2.1) | `routeFiles.js`, the worker, `workoutImport.js` (through `fileProblemLine`) |
| `fileProblemLine(name, code)` | fn | `Couldn’t read {name}: {why}.` | `workoutImport.js` (12 §7.13) |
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

Module-private: `isObj`, `isNum`, `validPos`, `realPos`, `fileError` (an
`Error` with `code`), `iso` (`new Date(ms).toISOString()`, null for a
non-number), `timeSpan`, `ENTITIES`, `decodeEntities`, `ATTR_RES` and
`attrOf`, `numOf`, `timeOf`, `emptyPoint`, `SEMI` (`180 / 2 ** 31`), `BASE`,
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
  Number(metres) || 0)`; `cut == 0` → a copy of `pts` (so `NaN`, a string
  and a negative all mean no cut). `j = Math.max(0, Number(jitter) || 0)`.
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
  of `core` within 30 s (`<= 30000` ms) of the first or the last timed
  point of `core`. The JS keeps them in a `Set` by identity; only `some(…)`
  reads them, so order and duplicates don't matter and Swift may use an
  array.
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
  string (no offset reads in the local zone). Null unless finite and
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
| `too-big` | `it’s too big to read in this browser` (never produced on iOS, C-new-09-1) |

`fileProblemLine(name, code)` = `Couldn’t read {who}: {why}.`, `why` the
code's words or `unknown`'s for any other code, `who` = `String(name ||
'').trim()` (06 `JSText.trim`), `this file` when that is empty. Readers
throw an error whose `code` is one of the four (an unknown code becomes
`unknown`).

#### 2.2.2 GPX: detection and the tokenizer

**Detection.** `parseGpx(text)` first requires, anywhere in the text, `<`,
then optionally one namespace prefix (`[A-Za-z0-9_.-]+:`), then `gpx`
(case-sensitive), then one of: a JS white-space character (06
`JSText.isWhitespace`, so U+00A0 counts), `>` or `/`. Otherwise `unknown`
(so `<GPX>` alone, KML and `''` are `unknown`; `<gpx ` with no `>` passes
and then reads as no workouts).

**The tokenizer** is one JS regular expression run with `lastIndex`; the
port is a scanner that finds the same matches. Every match starts with
`<`. At each `<` (from the current position, left to right) try, in this
order:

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
`<`. Only `<` and the ASCII syntax above matter, so the scanner walks the
UTF-8 bytes; it decodes a character only to test JS white space.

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
`<= 0x10FFFF` becomes that code point (a lone surrogate, which a JS string
can hold, becomes U+FFFD in Swift; it can only reach a name or a number,
and a number reads as null either way); otherwise the text stays as
written (`&#0;`, `&#x110000;`). A named one: `amp`, `lt`, `gt`, `quot`,
`apos` (any case); any other stays as written (`&nbsp;`). Own keys only
(C-new-09-3: the JS turns `&constructor;` into `function Object() { [native
code] }`, which only ever reaches a name or a number, where nothing
observable differs).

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
(U+2212) and `''` → null (C-new-09-6 for 01's `jsNumber`).

**`timeOf(s)`**: trimmed; `''` → null; `Date.parse` finite → ms, else
null. V8's `Date.parse` is lenient (C-new-09-4): ISO with `Z` or an offset;
ISO without an offset is local time; a date alone is UTC midnight;
`2026-10-20 07:00:00` (a space) is local time; `Tue, 20 Oct 2026 07:00:00
GMT` parses; `20/10/2026` and `nope` do not.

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
  msg[253]` (any message type).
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

#### 2.2.7 FIT: sessions into workouts (`fitWorkouts`)

- `timed(s)` = `start` and `elapsed` both numbers.
- **Order**: the sessions sorted by
  `(a, b) => both starts numbers ? a.start - b.start : a.seq - b.seq`. When every session is timed, or none is, this
  is a stable sort (by start, or file order). With some timed and some not
  the comparator is inconsistent and the result is V8's: for fewer than 64
  sessions V8's `Array.prototype.sort` is one run (`CountAndMakeRun`: from
  the first two, a strictly descending run (`cmp(a[i], a[i-1]) < 0`) or a
  non-descending one, as long as it lasts, a descending run reversed)
  followed by a binary insertion sort of the rest (`left = low, right =
  start; while left < right { mid = left + (right - left) >> 1; cmp(pivot,
  a[mid]) < 0 ? right = mid : left = mid + 1 }`, insert at `left`). The port
  runs exactly that for fewer than 64 sessions and 01's `stableSorted(by:)`
  otherwise (section 5.2.6 has three mixed orders).
- For each session in that order: `endMs` = `start + elapsed·1000` when
  timed (the double expression, so 1001 ms of elapsed gives
  1000.9999999999999 and the ISO truncates it), else its `ts`. Its records:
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
- **The JS reads the tables as plain objects**, so `constructor` and
  `__proto__` (any case, any white space around) return
  `Object.prototype` members, which then break the worker's
  `postMessage` (a `DataCloneError`; the page falls back to parsing on its
  own thread and shows a sport that is a function). The port reads own
  keys only and returns nil (C-new-09-3); a web fix is listed for the
  owner (For 00).

#### 2.2.10 `summarise(track, { sport = null })`

From `pts` (the track's points, `[]` when not an array) and `tot` (its
totals, `{}` when not an object):

- `startedAt` = the track's (truthy), else the **first** timed point's ISO
  in points order (not the earliest); `endedAt` likewise with the last.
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
- `cadence`, `cadenceUnit` = `cadenceFor(raw, track.sport || sport)`, `raw`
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
  → `no-start`; else neither `distance > 0` nor `moving > 0` →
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
    Parts `[parsed.time ?? '', t ? ISO(t) : '', first ? lat.toFixed(5) :
    '', first ? lon.toFixed(5) : '']` (00 `jsToFixed`), joined with `|`.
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
with it. The Swift suites read its output as fixture bytes (C-new-09-2);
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
  (C-new-09-1).

### 2.4 `routeParse.worker.js`

`previewFile(input, { sport = null, routes = null })` =
`parseWorkoutFile(input)` then `previewWorkouts`, each preview reduced to
`{ index, summary (SUMMARY_KEYS, undefined → null), sourceId ?? null, rkey
?? null, problem ?? null, route }`, `route` = `{ polyline, trimmed }` when
`trimmed` is an integer, `{ polyline }` when not, null without a string
polyline. Any error → `{ problem }`: its code when it has one of the four,
else `damaged`. **This is the privacy boundary**: what crosses it holds no
point, no time but the start and end, no heart rate but the mean and
maximum, no name. iOS keeps the boundary as the return type of the
reader (3.5): the parsed file and its points never leave the
`@concurrent` call.

---

## 3. Swift mapping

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
| `Util/Workouts/WorkoutFile.swift` | `routeParse.js`: `FILE_PROBLEMS`, `fileProblemLine`, `parseWorkoutFile`, `sportFromFit`, `summarise`, `importProblem`, `sourceIdOf`, `previewWorkouts`; the worker's `previewFile` | `FileProblem`, `WorkoutFileFormat`, `SourceValue`, `TrackPoint`, `WorkoutTotals`, `ParsedWorkout`, `ParsedWorkoutFile`, `CadenceUnit`, `WorkoutSummary`, `ImportProblem`, `WorkoutPreview`, `WorkoutFile` |
| `Services/WorkoutFileReader.swift` | `routeFiles.js` (`sniffFormat`, `readWorkoutFiles`) | `WorkoutFileBytes`, `WorkoutFileResult`, `WorkoutFileReader` |

The second pass adds its rows here (`Util/Workouts/Workout.swift`,
`Util/Workouts/WorkoutImport.swift`, and the import model).

**Dependency rule** (the web's chunk split, fact 13): only
`WorkoutFile.swift` and `WorkoutFileReader.swift` call `GpxReader` and
`FitDecoder`; everything outside the import calls `WorkoutRoute` only.

Types this spec takes from others: 01 `RouteValue` (built as `RouteValue(raw:
["polyline": .string(p), "trimmed": .number(500)])`), `RouteVisibility`,
`SportID`, `JSONValue`, `TID.from(micros:clockId:)`, `ISOTime`, `JSDate`,
`jsNumber`, `Array.stableSorted(by:)`; 00 §3.10 `jsRound`,
`jsNumberString`, `jsToFixed`, `JSCalendar`; 06 `JSText`.

Tests: `Tests/TrackerKitTests/Util/Workouts/{WorkoutRouteTests,
GpxReaderTests, FitDecoderTests, WorkoutFileTests}.swift` and
`Tests/TrackerKitTests/Services/WorkoutFileReaderTests.swift`, with section
5's vectors and the fixtures of C-new-09-2 under
`Tests/TrackerKitTests/Fixtures/WorkoutFiles/`.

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
}
```

Porting notes:

- **The pair form** `[lat, lon]` of `positions` has no Swift caller (only
  the web's galleries and the bench pass pairs); callers build `GeoPoint`s.
- **`maxPoints`**: Swift takes an `Int`; `0` means 500 (`Number(0) ||
  500`), a negative means 2. `coarseRoute`'s `maxPoints` has no `||`, so
  0 there means 2.
- **The codec** iterates `s.utf16` (the JS `charCodeAt`), keeps the running
  sums in `Int64` (exact, as the JS doubles are below 2^53) and divides by
  `pow(10, precision)` only to print a position; `encodeSigned` works on
  `Int64` with `% 32` and `/ 32` (non-negative `z`).
- **`inTimeOrder`** is `stableSorted(by: { $0.t! < $1.t! })` after the
  every-point-timed check; the check needs a finite `t` on every point.
- **`storedRoute`** builds `RouteValue(raw:)` with `polyline` first and
  `trimmed: 500` (a JSON integer) only for Public. It takes
  `RouteVisibility?` (nil = off); a caller holding a raw string uses
  `RouteVisibility(rawValue:)`, so `"Public"` is off, as on the web.
- **The trim's `endMarks`** may be an array with duplicates (2.1.7).
- **`importRkey` and `importTimes` work in epoch milliseconds as `Double`**
  (C-new-09-5): `startedAtMs` integral or not (`trunc` before ×1000);
  the string overloads parse with 01's `JSDate` into milliseconds and print
  with `ISOTime` from milliseconds. `importTimes.date` is
  `cal.dayKey(_:)` (00 §3.10) of the instant (a whole second at
  midnight, so the `Date` it goes through is exact there). A `Date` caller
  (20's `HKWorkout.startDate`) converts once with
  `(date.timeIntervalSince1970 * 1000).rounded(.towardZero)` (the web's
  `Math.trunc`); a whole millisecond came back exactly for every value
  tried from 2015 to 2036, not for every one from 1970 to 2100 (section
  5.1.11).
- **`sameWorkout`** takes the four values the JS reads, not a struct.

### 3.3 `GpxReader`, `FitDecoder` and the parse types

```swift
public enum FileProblem: String, Sendable, Hashable, CaseIterable, Error {
    case unknown, damaged, empty
    case tooBig = "too-big"                  // never produced on iOS (C-new-09-1)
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
- **`cal`** is only for `timeOf`'s local-time forms (`JSDate.parse`); the
  file's time and the points' are epoch ms.
- **Typed throws** carry the problem code; the reader never throws
  anything else (the worker's "any other error is `damaged`" has nothing
  to catch).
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

- `fileProblemLine`'s `code` may be any string on the web; Swift's
  `FileProblem?` nil reads as `unknown`.
- `sportFromFit` reads own keys only (C-new-09-3). The number form takes a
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

- **What replaces the worker** (C-new-09-1): `read` is `@concurrent` (00
  §6.1: CPU-heavy work), so it runs on the global executor whoever calls
  it; the app reads the bytes first (23's `PickedFiles.read`, also
  `@concurrent`, under each file's security scope) and hands them over.
  No ping, no transfer, no fallback, no size cap. `Task.isCancelled` is
  checked before each file (the sheet closed): the files read so far come
  back.
- **Per file**, as the web's: `bytes == nil` → `damaged` (the head read
  failed); empty → `empty`; `sniffFormat(bytes.prefix(64), name:)` nil →
  `unknown`; `.fit` → `previewFile(.bytes)`; `.gpx` → `previewFile(.text(
  String(decoding: bytes, as: UTF8.self) minus a leading U+FEFF))`.
- **Privacy**: `ParsedWorkoutFile` and every `TrackPoint` are locals of
  `previewFile`; the function returns before `read` resumes the caller,
  so the full track is freed with the call. Nothing is logged but counts
  (00 §3.11). 12's model holds `WorkoutFileResult`s only while the sheet
  is open.
- **The file picker** (UTTypes for `.gpx` and `.fit`, the security scope,
  reading whole without mapping) is 23 §6.18's and 12 §7.13's; TrackerKit
  never sees a URL.

---

## 4. Port order and dependencies

| Step | What | Needs |
|---|---|---|
| R0 | Fixtures: the export tool's routes part (C-new-09-2) | `scripts/preview/fixtures/build.mjs --check` passing |
| R1 | `WorkoutRoute`: constants, `positions`, `inTimeOrder`, `haversine`, `pathDistance`, the codec, `isRouteShape`, `isPublicRoute`, `hash32` | 01 `JSONValue`, `RouteValue`, `stableSorted`; 00 `jsRound` |
| R2 | `simplify`, `trimEnds`, `despike`, `clearOfEnds`, `storedRoute`, `coarseRoute`, `routeBounds`, `projectRoute` | R1; 00 `jsNumberString` |
| R3 | `importRkey`, `sameDistance`, `sameWorkout`, `importTimes` | R1; 01 `TID.from`, `JSDate`, `ISOTime` (C-new-09-5); 04 `JSCalendar` |
| R4 | `GpxReader` | R1; 06 `JSText`; 01 `jsNumber` (C-new-09-6), `JSDate` (C-new-09-4) |
| R5 | `FitDecoder` | R1 |
| R6 | `WorkoutFile`: dispatch, `sportFromFit`, `summarise`, `importProblem`, `sourceId`, `previews`, `previewFile` | R2 to R5; 00 `jsToFixed` |
| R7 | `WorkoutFileReader` | R6; 23's `PickedFiles` on the app side |

Who waits on what: 08's route split (`isRouteShape`, `isPublicRoute`)
needs R1; 02's `importWorkouts` needs R1 and R3; 12's `RouteFigureView`
needs R2 (`decodePolyline`, `projectRoute`); 06's `ogRouteParam` needs R2
(`coarseRoute`); 20's HealthKit workouts need R2 and R3 (`storedRoute`,
`importRkey`, `importTimes`); this spec's second pass (`workoutImport.js`)
needs R1, R3 and R6; 12 §7.13's sheet needs R7.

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

**Fixtures (C-new-09-2).** The Swift suites read files, not typed-in
copies:

- `Fixtures/WorkoutFiles/samples/`: `run-morning.gpx` (267,517 bytes,
  SHA-256 `f207bfe0…eabae`), `run-archive.gpx` (494,431,
  `810ff34c…0ba5`), `rides.fit` (74,566, `c87b4e49…e496`), `broken.gpx`
  (53,683, `1da91bdc…938c`), copied byte for byte from
  `scripts/preview/fixtures/` after `build.mjs --check` passes.
- `Fixtures/WorkoutFiles/encoded/`: the bench's FIT files from
  `encodeFitForTest` (5.2.5's spec in each layout, the corrupt cases, the
  session-order files), so the decoder is tested without a Swift encoder.
- `Fixtures/workout-files.json`: for each file above, `sniffFormat`, the
  parse head (format, name, time, fileId, activity, and each workout's
  sport, sourceSport, subSport, startedAt, endedAt, point count, first and
  last three points, totals, laps) and `previewFile` for routes off,
  public and private, polylines whole.
- `Fixtures/route-tracks.json`: 5.1.12's 45 tracks, every coordinate a
  string (`String(x)`, the shortest round trip), with `pathDistance` and
  the public, private and coarse polylines.

Decode them with `JSONDecoder` (01's `JSONValue`): on Linux
`JSONSerialization` misread 47,347 of 108,986 such doubles in the last bit
(measured with Swift 6.4.1), and `JSONDecoder` none.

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
points `[true, false]`; `trimmed` 500.5, -1, `"500"` or null, an extra key
`t`, an extra key with value `undefined`, no polyline, `""`, one point, a
malformed polyline, null, a string, an array, 7201 characters: `[false,
false]`. `trimmed: 800` public, 499 not. 600 points form a shape; 601
points (1208 characters) do not.

#### 5.1.5 `simplify`, `trimEnds`, `clearOfEnds` (`v2.mjs`, `v2b.mjs`)

Track A: 31 points due north from `(51.5,-0.1)`, 0.001° apart, 30 s apart
from 2026-10-17T07:00:00Z (`pathDistance` 3335.852407006114). L: A then 30
points east along 51.53 at 0.0015° (6448.726991859336). Zig: 11 points
north 0.001° apart, odd ones 0.0001° east (6.922056496746529 m).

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

#### 5.1.7 `storedRoute` (`v2.mjs`; bench "storedRoute", "against bad fixes")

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
`1983-12-17T16:36:34.317Z`): the reason for C-new-09-5.

#### 5.1.12 The Swift cross-check (`dump.mjs`, `swift/main.swift`)

The geometry above (`positions` to `coarseRoute`) was written in Swift and
compiled with Swift 6.4.1 on Linux (`swiftc -O`), then run over 45 tracks:
the five workouts of `run-morning.gpx`, `run-archive.gpx` and `rides.fit`,
and 40 seeded random walks of 200 to 2199 points, 1 to 5 s apart, starting between 60° S and 60° N.
Public, private and coarse polylines: 45 of 45 identical to node's.
`pathDistance`: 42 identical, 3 differing in the last bit (2528.711972084573
against node's 2528.7119720845735). These tracks are
`route-tracks.json` (C-new-09-2).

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
two laps; sessions run (start 07:00:00, elapsed 50, timer 49.5, distance
167, calories 12, hr 142, hrMax 145, cadence 84 + 0.5, ascent 5) and ride
(07:10:00, 30, 30, 333.6, 9, 120, 121, 88, ascent 0); activity at 07:10:40,
2 sessions.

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

#### 5.2.5 Summaries of FIT workouts (`v3c.mjs`)

| Workout | `summarise` |
|---|---|
| plain run | `{ sport: run, sportNamed: true, startedAt: 07:00:00.000Z, endedAt: 07:00:50.000Z, distance: 167, moving: 49.5, elevation: 5, hr: 142, hrMax: 145, cadence: 169, cadenceUnit: spm, calories: 12, points: 6 }` |
| plain ride | `{ ride, true, 07:10:00.000Z, 07:10:30.000Z, 333.6, 30, 0, 120, 121, 88, rpm, 9, 4 }` |
| records only | `{ null, false, …, distance: 167, moving: 50, elevation: 4, hr: 142.5, hrMax: 145, cadence: null, cadenceUnit: null, calories: null, points: 6 }` |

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
`constructor`, `CONSTRUCTOR`, `__proto__` → nil in Swift (the JS returns
an `Object.prototype` member; `v3a.mjs`).

#### 5.2.9 `parseWorkoutFile`, `fileProblemLine` (`v3c.mjs`, `v3d.mjs`)

FIT bytes and an `ArrayBuffer` → fit, 2 workouts; GPX bytes with a BOM →
gpx, 1; a GPX string → gpx, 1; `<gpx></gpx>` → `empty`; a FIT with only a
file_id → `empty`; null, 42 → `unknown`; `<gpx>` + `0xFF` + `</gpx>` as
bytes → `empty`.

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
too-big cases are web only (C-new-09-1): the Swift suite asserts instead
that a 7 MiB GPX reads.

### 5.4 The worker's `previewFile` and the sample files (`v3d.mjs`)

Shapes: keys `index, summary, sourceId, rkey, problem, route`; summary keys
as `SUMMARY_KEYS`; null → `{ problem: unknown }`; `hello` → `unknown`;
`<gpx><trk>` → `damaged`; `<gpx></gpx>` → `empty`.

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
`Date.parse`'s legacy forms beyond the two in C-new-09-4 read as no time
on iOS.

### For 00 and the README

**New Swift files for 00 §4.1 (TrackerKit, owner 09):**

| Canonical path | Contents | Suite |
|---|---|---|
| `Util/Workouts/WorkoutRoute.swift` | `GeoPoint`, `RouteTimed`, `RouteBounds`, `RouteProjection`, `ImportTimes`, `WorkoutRoute` (`route.js`) | `Tests/TrackerKitTests/Util/Workouts/WorkoutRouteTests` |
| `Util/Workouts/GpxReader.swift` | `GpxReader` (`routeParse.js`'s GPX half) | `GpxReaderTests` |
| `Util/Workouts/FitDecoder.swift` | `FitDecoder`, `FitFileId`, `FitActivity`, `FitLap` (`routeParse.js`'s FIT half) | `FitDecoderTests` |
| `Util/Workouts/WorkoutFile.swift` | `FileProblem`, `WorkoutFileFormat`, `SourceValue`, `TrackPoint`, `WorkoutTotals`, `ParsedWorkout`, `ParsedWorkoutFile`, `CadenceUnit`, `WorkoutSummary`, `ImportProblem`, `WorkoutPreview`, `WorkoutFileInput`, `WorkoutFile` (the rest of `routeParse.js`; the worker's `previewFile`) | `WorkoutFileTests` |
| `Services/WorkoutFileReader.swift` | `WorkoutFileBytes`, `WorkoutFileResult`, `WorkoutFileReader` (`routeFiles.js`) | `Tests/TrackerKitTests/Services/WorkoutFileReaderTests` |

00 §4.6: add `WorkoutRouteTests`, `GpxReaderTests`, `FitDecoderTests`,
`WorkoutFileTests` (owner 09) to the `Tests/TrackerKitTests/Util/` row (in
`Util/Workouts/`), `WorkoutFileReaderTests` to the `Services/` row, and
`Fixtures/WorkoutFiles/` (samples and encoded FIT files),
`workout-files.json` and `route-tracks.json` to the `Fixtures/` row. No
app-target file (23's `PickedFiles.swift` and `WorkoutFileTypes.swift`
already exist in 00's terms).

**Renames for 00 §5:**

- 12's `Route.decodePolyline`, `Route.projectRoute` (§7.12) and
  `Route.IMPORT_ACCEPT` (§7.13), and 23's `Route.IMPORT_ACCEPT` (§6.18) →
  `WorkoutRoute.decodePolyline`, `WorkoutRoute.projectRoute(polyline:…)`,
  `WorkoutRoute.importAccept` (`Route` is 23's navigation enum).
- 23's `PickedFile` (app target) → TrackerKit's `WorkoutFileBytes`, which
  `PickedFiles.read` returns, so the reader takes it without a mapping.
- 12's C-new-12-2 "a detached `Task`" → "a `@concurrent` function" (23
  §6.18 and 00 §6.1 already say so).
- JS → Swift names this spec introduces: `routeParse.parseGpx` →
  `GpxReader.parse`; `parseFit` → `FitDecoder.parse`; `parseWorkoutFile`
  → `WorkoutFile.parse(bytes:cal:)`; `FILE_PROBLEMS` → `FileProblem.words`;
  `fileProblemLine` → `WorkoutFile.problemLine`; `sourceIdOf` →
  `WorkoutFile.sourceId`; `previewWorkouts` → `WorkoutFile.previews`; the
  worker's `previewFile` → `WorkoutFile.previewFile`;
  `routeFiles.readWorkoutFiles` → `WorkoutFileReader.read`; `sniffFormat`
  → `WorkoutFileReader.sniffFormat`; `route.*` constants → `WorkoutRoute`
  statics (`ROUTE_TRIM_METRES` → `trimMetres`, …); a stored route's type
  is 01's `RouteValue` throughout.

**Proposed cross-spec rulings:**

- **C-new-09-1 No worker, no size cap.** iOS reads workout files in a
  `@concurrent` TrackerKit function (the app reads the bytes first, 23
  §6.18); there is no main-thread fallback, so `MAIN_THREAD_MAX_BYTES`
  has no counterpart, no file is refused for its size, and the line
  `…: it’s too big to read in this browser.` is never produced
  (`FileProblem.tooBig` keeps its web words for parity tests). This
  settles 12's I-new-12-2 at its default (a). Applies to 09, 12, 23.
- **C-new-09-2 Route and workout-file fixtures.** 05's
  `ios/Tools/export-trackerkit-data.mjs` gains a routes part: it runs
  `scripts/preview/fixtures/build.mjs --check`, copies the four sample
  files byte for byte to `Tests/TrackerKitTests/Fixtures/WorkoutFiles/samples/`,
  writes the bench's FIT files from `encodeFitForTest` to
  `…/WorkoutFiles/encoded/`, and writes `Fixtures/workout-files.json`
  (each file's sniff, parse head and previews for routes off, public and
  private) and `Fixtures/route-tracks.json` (5.1.12's 45 tracks, numbers
  as strings, with their polylines and lengths). Suites decode with
  `JSONDecoder`, never `JSONSerialization`. Porting `encodeFitForTest` to
  `Tests/TrackerKitTests/Support/` stays optional. Applies to 05 (the
  tool's owner) and 09.
- **C-new-09-3 Own keys only.** A ported table lookup (`SPORT_NAMES`,
  `SPORT_CODES`, `ENTITIES`, `FILE_PROBLEMS` and any like them in other
  specs) reads the table's own keys; the JS prototype members
  (`constructor`, `__proto__`, …) are never a value. Where the JS result
  differs (`sportFromFit("constructor")`), the Swift result is nil and the
  web behaviour is a bug (below). Precedent: 05's `own(table, key)`.
- **C-new-09-4 GPX times.** `timeOf` reads with 01's `JSDate.parse` plus
  two forms V8 accepts and GPX writers emit: `YYYY-MM-DD HH:MM:SS[.fff]`
  with a space for the `T` (local time, as without an offset) and RFC
  1123 (`Tue, 20 Oct 2026 07:00:00 GMT`). Any other V8 legacy form reads
  as no time on iOS. Either 01 adds them to `JSDate.parse` (it is the one
  date parser) or `GpxReader` tries them after it; 01 decides.
- **C-new-09-5 Import instants in milliseconds.** `importRkey`,
  `importTimes`, `sameWorkout`, `importProblem` and the readers keep epoch
  milliseconds as `Double` from parse to print. 01 adds
  `JSDate.parseMs(_:cal:) -> Double?` and `ISOTime.string(ms:)` beside the
  `Date` forms (or makes the `Date` forms go through them), because
  `Date(timeIntervalSince1970: ms / 1000)` and back does not return every
  millisecond (exact for every value tried from 2015 to 2036, about 4 %
  wrong across 1970 to 2100: 5.1.11), and an import's rkey must
  match the web's.
- **C-new-09-6 `jsNumber`'s string grammar.** 01's `jsNumber(.string(s))`
  is JS `StringNumericLiteral` after `JSText.trim`: decimal (sign,
  fraction, exponent, `Infinity`), unsigned `0x`, `0o`, `0b` integers in
  either case; everything else (`1_0`, `-0x10`, hex floats `0x1p3`,
  `nan`, `inf`) is `NaN`. Swift's `Double(String)` accepts hex floats,
  `nan` and `inf` and refuses `0b11` and `0o7`, so it can't be the whole
  implementation. 5.2.1's `lat` rows are the vectors.

**Pitfalls for 00 §6.4:** `JSONSerialization` on Linux is not correctly
rounded for doubles (47,347 of 108,986 17-digit values off in the last
bit; `JSONDecoder` exact), so fixtures and anything comparing numbers
decode with `JSONDecoder`. Epoch milliseconds through `Date` and back are
not exact for every value (about 4 % wrong across 1970 to 2100, none
found from 2015 to 2036; C-new-09-5).

**Owner questions:**

- **I-new-09-1 A size limit on iOS.** The web's worker reads any size, and
  so does iOS by C-new-09-1, holding the file and its points in memory
  while one file is read (its bytes, its decoded text and its points;
  not measured). Options: (a) no limit, as the web's worker; (b) refuse a file
  over 200 MB with `Couldn’t read {file}: it’s too big to read on this
  device.` Default: (a). 23 notes that how large a file an iPhone takes is
  unverified.

**A web fix for the owner** (not iOS work): `routeParse.js` looks words up
in plain objects, so a GPX whose `<type>` is `constructor` or `__proto__`
(any case) gets a sport that is a function, the worker's `postMessage`
throws `DataCloneError`, and the page parses the file on its own thread;
`fileProblemLine(name, 'constructor')` prints `function Object() { [native
code] }`. `Object.hasOwn` in `sportFromFit`, `decodeEntities` and
`fileProblemLine` would end it (the bench has no such case).

**Build-plan items (README):**

- **Phase 0**: the export tool's routes part (C-new-09-2), committed
  outputs beside the other fixtures.
- **Phase 2, new item after K2.1** (K2.11 or wherever the reconcile puts
  07 to 09): "Routes and workout files (09 §3: `WorkoutRoute`,
  `GpxReader`, `FitDecoder`, `WorkoutFile`, `WorkoutFileReader`) with 09
  §5's vectors and fixtures": after K1.1 (`jsRound`, `jsNumberString`,
  `jsToFixed`, `JSCalendar`, `JSText`, `JSDate` with C-new-09-4 and
  C-new-09-5, `jsNumber` with C-new-09-6) and K1.3 (`TID.from`).
  `WorkoutRoute` (R1 to R3) comes first: 08's port, 02's
  `importWorkouts`, 06's OG route and 20's workouts need it.
- **Phase 5**: 12's import item (after A5.8) also waits on this item's R7
  and 23's `PickedFiles`.
