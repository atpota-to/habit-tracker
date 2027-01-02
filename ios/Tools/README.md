# ios/Tools

Committed Node generators for the native app (docs/ios/port/00-conventions.md
§1.1). Their outputs are committed and never edited by hand: when a JS module a
tool reads changes, run the tool from the repo root with Node 22 and commit
what it writes with that change. `scripts/` is not changed by the Swift port.

| Tool | Writes | Re-run after changing |
|---|---|---|
| `export-trackerkit-data.mjs` (05 §4.2 step 0, C-57) | `Packages/TrackerKit/Sources/TrackerKit/Resources/{emojis,tracker-words,onboarding-presets}.json`; `Packages/TrackerKit/Tests/TrackerKitTests/Fixtures/*.json` and its `README.md`; the routes part's `Fixtures/WorkoutFiles/{samples,encoded,import}/` (GPX and FIT files, as bytes) and `Fixtures/{workout-files,route-tracks,workout-import}.json` (09 §5, C-178); `Tracker/Resources/Preview/fixture-snapshot.json`; the preview parts' `Tracker/Resources/Preview/fixture-*.json` and `Fixtures/preview-worlds-*.json` (A4.3) (its header lists each file and its source) | `src/constants/emojis.js`, `src/constants/trackerWords.js` and `emojiColours.js` (D-77), `src/constants/onboardingPresets.js`, `src/utils/trackerDraft.js` (and what `presetFields` reads: `units.js`, `workout.js`, `dataset.js`, `trackerMetrics.js`, …), `src/utils/presetShape.js`, `src/utils/trackerGlyph.js` (and, for `Fixtures/tracker-marks.json`, D-37's emoji: `src/utils/emojiSearch.js`, `trackerMark.js`, `trackerForm.js`, `firstRun.js`, `firstRunIdeas.js`, `groups.js#challengeEmoji` and `pickers.js`, the two pickers' words), `src/utils/limits.js` (`Fixtures/limits.json`, D-43), `src/utils/boardGroups.js` (`Fixtures/trackers-grouping.json`, D-53: which grouping Trackers opens in), `src/utils/terms.js`, `src/utils/youSettings.js` and `src/constants/legal.js` (`Fixtures/terms.json`, D-40 and D-41), `src/utils/appSuggestions.js`, `firstRun.js` and `connectionForm.js` (`Fixtures/first-run.json`, D-45), `src/utils/landingFeatures.js` and the three words in `src/screens/landing/DataLevels.jsx` (`Fixtures/landing-features.json`), `src/ui/brandMark.js` and `src/ui/splash.css` (`Fixtures/splash.json`), `src/utils/moderator.js` (`Fixtures/moderator.json`, D-66: a moderator's rules and words), `src/utils/addSheet.js` with `oneTap.js` and `homeModel.js` (`Fixtures/add-sheet.json`, D-76: the sheet behind the tab bar's plus), `src/utils/landingSample.js`, `src/utils/dates.js`, `scripts/preview/fixture.mjs` (and `workout.js`, `route.js`, `routeParse.js`), `scripts/check-tracker-models.mjs`' fixture block; for the routes part `src/utils/route.js`, `src/utils/routeParse.js`, `src/services/routeFiles.js`, `src/services/routeParse.worker.js`, `src/utils/workout.js`, `src/utils/tid.js`, the samples in `scripts/preview/fixtures/` (and their `build.mjs`), and the builder blocks and group expressions of `scripts/check-routes.mjs` and `scripts/check-workout-import.mjs` it copies or reads |
| `preview-fixtures.mjs` (A4.3) | nothing by itself: the preview parts above, the sample account of the app's `-fixture` launch argument, one file per variant, everyone else, the catalogues, the Atmosphere Groups (`fixture-groups.json`), and what the web's own build and fakes say at a list of moments, as hashes | `scripts/preview/{fixture,socialFixture,appview,socialNet,shoot,groups}.mjs` and what they import; a new variant writes its file by itself |
| `models-fixture.mjs` (C-57) | nothing: a verbatim copy of `scripts/check-tracker-models.mjs`' module-local fixture, imported by `export-trackerkit-data.mjs`, which stops when the copy no longer matches the script | re-copy the block (its header names the line range) when the script's fixture changes |
| `routes-fixture.mjs` (C-149) | nothing: verbatim copies of `scripts/check-routes.mjs`' two builder blocks (from `const EARTH` to the end of `pausedRun`, and the FIT file's `FIT_T0`, `at` and `fitSpec`), imported by the routes part | re-copy a block when the script's block changes; the export stops and names the script and the block's line range |
| `workout-import-fixture.mjs` (C-149) | nothing: a verbatim copy of `scripts/check-workout-import.mjs`' builders (from `const EARTH` to the end of `filesFor`: `RUN_GPX`, `FIT`, `PLAN_GPX`, the trackers, `NOW`, `read`), imported by the routes part | the same |
| `route-walks.mjs` (09 §5.1.12) | nothing: the 40 seeded random walks of 09 §5.1.12 (`WALK_SEED` 42, the spec pass's generator), read by the routes part into `route-tracks.json` | never, unless 09's walks change |
| `export-collation.mjs` (01 §4.14, C-19) | the block between the `GENERATED` markers at the end of `Packages/TrackerKit/Sources/TrackerKit/Util/Core/JSCollation.swift`: the punctuation, currency, digit, Latin and script groups, contractions, variants, expansions (and the symbols ICU spells, 🆕 as NEW), accent weights, ignorables, the symbols' order and the zone overrides of `jsLocaleCompare` | a Node or ICU upgrade (the tables are read from the running Node's `Intl.Collator('en')`; its header names the ICU it read), or a change to the comparator's rules in the same file |
| `export-tokens.mjs` (10 §3.2–3.3, §3.3.1, §3.7, §13) | `Packages/TrackerKit/Sources/TrackerKit/DesignTokens/{NeutralTokens,LabelTokens}.swift` (`NeutralTokens.spectrum`, `--spectrum`'s stops, since D-37); `Packages/TrackerKit/Tests/TrackerKitTests/Design/TokenOracle.swift` (every contrast check `check-tokens.mjs` makes, with its exact ratio, the decorative pairs, the iOS-only `--l-mark` on `--sunken`, the composites of 10 §3.4 and `theme.js`' `PAGE_COLORS`); `Packages/TrackerKit/Tests/TrackerKitTests/Fixtures/custom-colours.json` (D-37: `customColor.js#customRoles` over the colours `check-tokens.mjs` sweeps, as one digest and one colour in twenty line by line, and what `normalizeHex`, `isCustomColor` and `labels.js#labelOf` read) | `src/ui/tokens.css`, the pairs, the sweep or the colour maths in `scripts/design/check-tokens.mjs`, `src/app/theme.js` `PAGE_COLORS`, a CSS module's `color-mix` that a composite in its `COMPOSITES` ports, `src/utils/customColor.js`, `src/utils/labels.js` |
| `export-mark.mjs` (10 §3.6, D-42) | `Tracker/Resources/Assets.xcassets/AppIcon.appiconset/AppIcon.png` (the app icon: the mark on its full-bleed tile at 1024, with no alpha channel) and `AppMark.imageset/` (the mark's sheets on a clear ground at 34 points, 1x to 3x, which `AppMark` draws over its tile). It needs Playwright and a Chromium, found as `scripts/icons/render-icons.mjs` finds them | `src/ui/brandMark.js`; a `--brand-*` token or `--checkin` in `src/ui/tokens.css` |
| `export-icons.mjs` (10 §7, S0.4) | `Tracker/Resources/Icons.xcassets/`: an `Icon-<name>` image set (an SVG, drawn as a template at any size) for each tracker glyph | `src/ui/icons.jsx`' drawing of a tracker glyph, `TRACKER_GLYPHS` in `src/utils/trackerGlyph.js` |

One writes a large account to measure the app with, in a folder outside the
repo that is never committed: `node ios/Tools/large-account.mjs <folder>` (300
trackers, 20,000 entries, 1,500 check-ins, or the numbers after it). A build
with its previews in opens it with `-fixture default -fixtures <folder>`, and
`-journey <file>` goes through every place and writes what each step cost the
main thread (`Tracker/App/Preview/PreviewJourney.swift`).

One reads a build instead and writes nothing: `node ios/Tools/check-release.mjs
<Tracker.xcarchive>` says what a Release build has that it shouldn't (README
F7.3; docs/ios/app-review.md "The release build").

One makes the build to upload: `ios/Tools/archive-release.sh` (zsh, a Mac's;
README, "Yours to do, in order", 12 and 15). From the commit that is checked
out: it stops if git sees anything under `ios/` that the commit doesn't have,
archives a Release build signed with the team of `Config/Local.xcconfig` into
Xcode's Archives folder, where the Organizer lists it, with the commit in its
name and in its Info.plist, and reads it with `check-release.mjs`. The first
time, Xcode registers the app's ids with the team. It uploads nothing, and it
stops where Xcode holds no Apple Account.

```
node ios/Tools/export-trackerkit-data.mjs
node ios/Tools/export-tokens.mjs
node ios/Tools/export-icons.mjs
node ios/Tools/export-collation.mjs
```

Two of them carry tables the running Node knows, not the repo:
`export-collation.mjs` its ICU's order, `export-trackerkit-data.mjs` its
Unicode's emoji (in `emojis.json`). Neither goes backwards: on a Node older than
the one a committed table came from, the first stops and the second keeps that
table and says so.

`export-icons.mjs` needs `npm install` at the repo root (esbuild and react-dom).
`export-trackerkit-data.mjs` needs none (every module it imports is pure), runs each zone in its own process (Europe/London; UTC with the
global `Date` pinned, as `check-trackers.mjs`), pins the locale, writes JSON in
the JS's own key order with a trailing newline, and leaves a file alone when
its bytes would not change, so a second run writes nothing.

Its routes part (Europe/London) first runs `scripts/preview/fixtures/build.mjs
--check` and stops unless all four samples are "same", then copies them
byte for byte to `Fixtures/WorkoutFiles/samples/`. It checks each verbatim
copy against its script on every run: a block is found by its first line
(once in the script) and ends before the first later line starting as the
next one does (less blank lines), and must equal the copy's text between its
`// ---- BEGIN verbatim` and `// ---- END verbatim` markers; the line ranges
go into the fixtures' `source`. A file the benches build inside a test group
(a cut of `encodeFitForTest(spec)`, the paused-run GPX) is made from the
group's own text, which the part checks the script still holds. The
encoded files 09 §5.2 quotes (its spec in six layouts, its cuts and session
orders, the hand-built `raw-*.fit`) are built in the part itself. It reads
each file through the web's own `readWorkoutFiles` (Node's `File`; with no
`Worker` in Node it takes its main-thread path), asserts that the import
bench's `filesFor` and a read of the written bytes give the same answers,
and refuses a value JSON would not keep (`undefined`, `NaN`, `-0`). A
child part hands a workout file's bytes to the parent as base64; any file
under `Fixtures/WorkoutFiles/` it no longer writes is removed, and its empty
folders.

Its preview parts run `scripts/preview/`'s builders as they are and read
three things out of `shoot.mjs`' text (its catalogues' fakes, its image, its
route shortcuts), stopping when a name they look for is gone. A variant's file
is what differs from `fixture-default.json`; `PreviewWorldTests` puts the two
together again and holds them to `preview-worlds-<zone>.json`, the web's own
build of each. Those hold counts and hashes only; to see what a hash that no longer matches is of, print the rows
on both sides (`checkOf`, and `PreviewRig.digests` in the package's tests).

`export-tokens.mjs` reads `tokens.css` through `check-tokens.mjs`' own code
(the script's constants, parser, colour maths and pair list, from `const
LABELS` up to its "run" section, evaluated as they stand), runs
`check-tokens.mjs --verbose` itself and stops unless every contrast and
decorative line it prints matches the tool's own evaluation. Its outputs are
plain Swift, so the package needs no resource for them.

`export-collation.mjs` has no access to ICU's weights, only to comparisons:
it sorts each range's characters with `Intl.Collator('en')` at base, accent
and variant strength and cuts them into the tables `jsLocaleCompare` reads
(its header says how each is found). `JSCollationTests` holds pairs it must
order as Node does; a change to the tool or a new ICU is checked by running
the comparator against Node over many pairs (every pair within each script,
random words), which is how the gaps in `JSCollation.swift`'s header were
measured.

`export-icons.mjs` needs the web's `node_modules` (esbuild, React and
react-dom): it renders each glyph of `icons.jsx` with React and keeps the
markup, so a path is never copied by hand. It removes the set of a glyph that
is gone, and a second run writes nothing. The app's own list is `ConceptIcon`:
`ConceptIconTests` fails when `GlyphName` has a glyph with no image. The other
icons are SF Symbols.
