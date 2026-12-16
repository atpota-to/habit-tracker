# ios/Tools

Committed Node generators for the native app (docs/ios/port/00-conventions.md
§1.1). Their outputs are committed and never edited by hand: when a JS module a
tool reads changes, run the tool from the repo root with Node 22 and commit
what it writes with that change. `scripts/` is not changed by the Swift port.

| Tool | Writes | Re-run after changing |
|---|---|---|
| `export-trackerkit-data.mjs` (05 §4.2 step 0, C-57) | `Packages/TrackerKit/Sources/TrackerKit/Resources/{emojis,onboarding-presets}.json`; `Packages/TrackerKit/Tests/TrackerKitTests/Fixtures/*.json` and its `README.md`; `Tracker/Resources/Preview/fixture-snapshot.json` (its header lists each file and its source) | `src/constants/emojis.js`, `src/constants/onboardingPresets.js`, `src/utils/trackerDraft.js` (and what `presetFields` reads: `units.js`, `workout.js`, `dataset.js`, `trackerMetrics.js`, …), `src/utils/presetShape.js`, `src/utils/trackerGlyph.js`, `src/utils/landingSample.js`, `src/utils/dates.js`, `scripts/preview/fixture.mjs` (and `workout.js`, `route.js`, `routeParse.js`), `scripts/check-tracker-models.mjs`' fixture block |
| `models-fixture.mjs` (C-57) | nothing: a verbatim copy of `scripts/check-tracker-models.mjs`' module-local fixture, imported by `export-trackerkit-data.mjs`, which stops when the copy no longer matches the script | re-copy the block (its header names the line range) when the script's fixture changes |

```
node ios/Tools/export-trackerkit-data.mjs
```

It needs no `npm install` (every module it imports is pure), runs each zone in
its own process (Europe/London; UTC with the global `Date` pinned, as
`check-trackers.mjs`), pins the locale, writes JSON in the JS's own key order
with a trailing newline, and leaves a file alone when its bytes would not
change, so a second run writes nothing.

Still to come: `export-tokens.mjs` (`src/ui/tokens.css` → the design tokens,
K1.4) and `export-icons.mjs` (`icons.jsx` → the icon image sets, 10 §7).
