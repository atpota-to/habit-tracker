# ios/Tools

The generators for the iOS app (00 §1.1). Each reads the web app's own files
and writes files that are committed with it. Never edit an output by hand:
change the JS, run the tool, commit both. They run with Node 22 from the repo
root, and the port never changes `scripts/`.

00 §1.1 also names `export-tokens.mjs` (10 §3.2 to 3.3). It gets a section
here when it is added.

## export-trackerkit-data.mjs

```sh
node ios/Tools/export-trackerkit-data.mjs            # write every output
node ios/Tools/export-trackerkit-data.mjs --check    # write nothing; exit 1 if one is missing, stale or stray
node ios/Tools/export-trackerkit-data.mjs --list     # every output, its zone and its module
node ios/Tools/export-trackerkit-data.mjs --only preview,models-fixture   # some outputs, by name or by module
```

It writes the JSON the Swift package reads, so none of it is typed by hand
(05 §4.2 step 0, 00 C-57):

| Writes | Reads |
|---|---|
| `ios/Packages/TrackerKit/Sources/TrackerKit/Resources/emojis.json` | `src/constants/emojis.js` |
| `ios/Packages/TrackerKit/Sources/TrackerKit/Resources/onboarding-presets.json` | `src/constants/onboardingPresets.js` |
| `ios/Packages/TrackerKit/Tests/TrackerKitTests/Fixtures/*.json` | `scripts/preview/fixture.mjs`, `models-fixture.mjs` below, and the `src/` modules whose answers a test compares with. That folder's `README.md` lists each file. |
| `ios/Tracker/Resources/Preview/fixture-snapshot.json` | `scripts/preview/fixture.mjs` |

**Run it** before the package's first build (the manifest declares both
resource folders), and after changing anything under `lexicons/`,
`src/constants/`, `src/utils/` or `scripts/preview/`, or the fixture at the
top of `scripts/check-tracker-models.mjs`. `--check` says whether anything
moved.
Commit what changes with the JS change that caused it.

A second run changes nothing. Each output is built in its own zone and locale
(a child process with `TZ` and `LC_ALL` set, as the check scripts pin
theirs), every moment is passed in, and keys keep the order the JS gave
them. The tool stops rather than write a value JSON would change (`NaN`,
`-0`, `undefined` in a list, a `Set`).

**To add a fixture**, add a call to the module for its area in
`trackerkit-data/`, or add a module there. The tool loads every module in
that folder, so two build items never edit the same file. The header of
`export-trackerkit-data.mjs` has the whole contract; in short:

```js
// ios/Tools/trackerkit-data/scale.mjs
export default function register({ fixture, load, LONDON }) {
  fixture('scale-to-stored', async () => {
    const { toStored } = await load('src/utils/scale.js')
    const inputs = [[14.1, 1], [0.005, 2], ['', 0]]
    return { cases: inputs.map((args) => ({ args, result: toStored(...args) })) }
  }, { zone: LONDON, depth: 2 })
}
```

That writes `Fixtures/scale-to-stored.json`: the inputs and what the JS made
of them, for a Swift test to assert against. Add a line for it to
`Fixtures/README.md`.

| Module | Outputs |
|---|---|
| `trackerkit-data/catalogues.mjs` | `emojis.json`, `onboarding-presets.json`, `preset-fields.json` |
| `trackerkit-data/preview.mjs` | `preview-*.json`, `fixture-snapshot.json` |
| `trackerkit-data/models.mjs` | `models-fixture.json` |
| `trackerkit-data/landing.mjs` | `landing-weeks-london.json` |
| `trackerkit-data/core.mjs` | `js-core-*.json`: what JavaScript itself answers for the helpers of `Util/Core` (numbers, `Number()` / `String()` / `!!` of a JSON value, strings, URLs, `localeCompare`, `format.js`, and dates in seven time zones) |
| `trackerkit-data/ids.mjs` | `js-ids-*.json`: what the web's `tid.js`, `scale.js`, `spaceUri.js` and `checkin.js` answer for SHA-256 and base32, the worked-out record keys, TIDs, scaled integers and space URIs |
| `trackerkit-data/json.mjs` | `js-json.json`: what `JSON.parse` and `JSON.stringify` answer for whole and broken JSON texts, for each way of writing a number, and at each indent |
| `trackerkit-data/registry.mjs` | `js-model-registry.json`: `trackerService.js`'s `NS`, `TRACKER_COLLECTIONS`, `TRACKER_SUBSTRATES` and `buildAtUri`, and the collection `folders.js` reads out of a public record URI |
| `trackerkit-data/enums.mjs` | `js-model-enums.json`: the lists the web has for the enums no lexicon declares (`GOAL_TYPES`, `REACH_AGG_FOR_INPUT`, the share triggers, `DESTINATION`, a chart's types and what it draws of a dataset) and the ones it keeps beside a lexicon's, `kinds.js#hasActiveGoal` of whole and broken goals, and `images.js#imageCid` of whole and broken blobs |
| `trackerkit-data/records.mjs` | `js-model-records.json`: a record with every declared key set for each of the 23 record lexicons, made from `lexicons/*.json` itself, with the keys the web writes beyond the lexicons (`quicklog.js`, `charts.js`, `challenge.js`, `shareTriggers.js`), and how the web reads a key that is missing or holds something else (`engagement.js`, `game.js`, `checkin.js`, `youSettings.js`, and three readings it has inline) |
| `trackerkit-data/model.mjs` | `js-model-app.json`, `js-model-kinds.json`, `js-model-spaces.json`, `js-model-order.json`, `js-model-builders.json`: `constants/app.js`, `features.js`, `kinds.js` and `spaces.js` whole, with every predicate of `kinds.js` over substrates and whole trackers, `policyLabel` and `spaceAcceptsCollection`; and `services/trackerService.js`: its three orders over lists with ties, and the records its writers put (`createTracker`, `updateTracker`, `logNumber`, `appendEntry`, `stripLinkedDone`, `toggleMilestone`), with `projectPercent` |

`core.mjs` reads `src/` less than the others do: most of its answers come from
the engine (`Math.round`, `toFixed`, `Date`, `localeCompare`,
`URLSearchParams`), so they move with the Node version, not with the app: the
committed files were written with Node 22.23.5 (ICU 78.3, CLDR 48, tz 2026e,
Unicode 17), and another Node may word a date, order a symbol or date an old
change of clocks differently. Its cases are a list of awkward inputs plus
draws from a seeded generator, never `Math.random` or the clock, so a second
run still changes nothing.

`json.mjs` reads nothing of `src/`: every answer is the engine's own
`JSON.parse` or `JSON.stringify`. `registry.mjs` takes the one expression
`folders.js#collectionOf` reads a public URI with out of that file's text
(the function is private), and stops if it is no longer there or no longer
agrees with `isChallengeUri`.

`model.mjs` runs `trackerService.js`'s writers as they are: each is handed an
agent that keeps the record it is asked to put, with the clock pinned
(`atClock`), so a row is the record the web would have written. The module
keeps `stripLinkedDone` and its newest-first comparator to itself; the first
is reached through `mutateProject` and the second through the loaders, and
the exporter stops if two loaders sort differently. `toggleMilestone`'s
mapper is watched through the list it maps: the project's steps are handed
over in a list whose own `map` keeps what the mapper returned. It also stops when
`app.js`, `features.js`, `kinds.js` or `spaces.js` exports a name it does
not read, so a new constant or predicate cannot go unported unnoticed.

`ids.mjs` gives `tid.js#generateTid` its clock and its random draw: each
sequence imports its own copy of the module (a query string on the URL) with
`Math.random` and `Date.now` pinned for that call only. `tid.js` keeps its
base32 private, so the exporter takes that one function out of the file's
text, and stops if it is no longer there or no longer agrees with
`deterministicRkey`.

**The app's preview file.** `ios/Tracker/Resources/Preview/fixture-snapshot.json`
is the snapshot of the default (`artboard`) account and nothing else, so it
decodes as a `StoreSnapshot` (00 §3.15). It is built at 20:20 on 18 October
2026 in Europe/London (`2026-10-18T19:20:00.000Z`), the moment and zone
`PreviewFixture` pins. Its `preferences.theme` is `system`, where the
harness's default is `light`: the loaded record wins over the device's
appearance (10 §3.6), so a `#Preview` or a `-fixture` run can be seen in
light and in dark. It holds no device state. A check-in's clock times and
Later stay on the device (D-1); they are `device` in the test fixtures.

A preview that needs them, or another variant, adds an `appPreview` output
to `trackerkit-data/preview.mjs`. Its name starts with `fixture-`: the app's
folder is synchronized, so every file in it is bundled, and `ios/project.yml`
leaves `fixture-*.json` out of Release (00 §1.3 edit 8). The tool refuses
any other name.

## models-fixture.mjs

Lines 95 to 305 of `scripts/check-tracker-models.mjs`, copied verbatim: the
bench's fixture (a pinned Saturday, 16 trackers and their entries), which is
local to that script (00 C-57). `trackerkit-data/models.mjs` imports it and
writes `Fixtures/models-fixture.json`.

Never edit the copied lines. When the bench's fixture changes, the exporter
stops and says so: copy the lines between the two markers again, correct the
line numbers in the header, and run the tool.

## export-icons.mjs

```sh
node ios/Tools/export-icons.mjs            # write every output
node ios/Tools/export-icons.mjs --check    # write nothing; exit 1 if one is missing, stale or stray
node ios/Tools/export-icons.mjs --list     # every glyph, its stroke width and its image set
```

It writes the 20 tracker glyphs as template vector assets (10 §7), so a
tracker wears the same line glyph on iOS as on the web. Every other icon is
an SF Symbol and has no asset (I-27).

| Writes | Reads |
|---|---|
| `ios/Tracker/Resources/Assets.xcassets/Icons/Icon-<name>.imageset/Icon-<name>.svg` | `src/ui/icons.jsx`: how `Icons.<name>` is drawn |
| `…/Icons/Icon-<name>.imageset/Contents.json`, `…/Icons/Contents.json` | `src/utils/trackerGlyph.js`: `TRACKER_GLYPHS`, the names a tracker can wear |

**Run it** after changing either file. `--check` says whether anything
moved, and names anything under `Icons/` the tool does not write. Commit what
changes with the JS change that caused it.

The names are `TRACKER_GLYPHS`, which are TrackerKit's `GlyphName` cases, and
the app's `ConceptIcon` has a case for each, so the asset for a glyph is
`Image("Icon-\(name)")`: `Icon-run`, `Icon-yesNo`. `Icons/` is a plain group
(no namespace). Each image set holds one universal vector with Preserve
Vector Data on and Render As set to Template Image, so a view tints it and
draws it at any size.

Each svg is what React renders for `Icons.<name>` at size 24 with no other
prop (the glyph's default stroke width, round caps and joins, a part's own
stroke width where it has one), made to stand alone: the `xmlns` is added,
`currentColor` becomes `#000`, and `aria-hidden` and `focusable` go. The tool
bundles `icons.jsx` with esbuild, as the check scripts bundle JSX, so it
needs the root's `npm install` and nothing else.

A second run changes nothing: nothing in it reads the clock, the zone or the
locale. The tool stops rather than write a glyph an asset catalog would not
draw as a browser does (one off the 24 grid, an element that is not a basic
shape, text, a `class` or a `style`).

In a browser each file draws pixel for pixel what the web's own svg draws.
What Xcode's asset compiler makes of them has not been seen: look at the
glyphs on the first Mac build (10 §7 has the fallback if the strokes render
poorly).
