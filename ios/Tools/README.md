# ios/Tools

Committed Node generators for the native app (docs/ios/port/00-conventions.md
§1.1). Their outputs are committed and never edited by hand: when a JS module a
tool reads changes, run the tool from the repo root with Node 22 and commit
what it writes with that change. `scripts/` is not changed by the Swift port.

| Tool | Writes | Re-run after changing |
|---|---|---|
| `export-trackerkit-data.mjs` (05 §4.2 step 0, C-57) | `Packages/TrackerKit/Sources/TrackerKit/Resources/{emojis,onboarding-presets}.json`; `Packages/TrackerKit/Tests/TrackerKitTests/Fixtures/*.json` and its `README.md`; `Tracker/Resources/Preview/fixture-snapshot.json` (its header lists each file and its source) | `src/constants/emojis.js`, `src/constants/onboardingPresets.js`, `src/utils/trackerDraft.js` (and what `presetFields` reads: `units.js`, `workout.js`, `dataset.js`, `trackerMetrics.js`, …), `src/utils/presetShape.js`, `src/utils/trackerGlyph.js`, `src/utils/landingSample.js`, `src/utils/dates.js`, `scripts/preview/fixture.mjs` (and `workout.js`, `route.js`, `routeParse.js`), `scripts/check-tracker-models.mjs`' fixture block |
| `models-fixture.mjs` (C-57) | nothing: a verbatim copy of `scripts/check-tracker-models.mjs`' module-local fixture, imported by `export-trackerkit-data.mjs`, which stops when the copy no longer matches the script | re-copy the block (its header names the line range) when the script's fixture changes |
| `export-collation.mjs` (01 §4.14, C-19) | the block between the `GENERATED` markers at the end of `Packages/TrackerKit/Sources/TrackerKit/Util/Core/JSCollation.swift`: the punctuation, currency, digit, Latin and script groups, contractions, variants, expansions (and the symbols ICU spells, 🆕 as NEW), accent weights, ignorables, the symbols' order and the zone overrides of `jsLocaleCompare` | a Node or ICU upgrade (the tables are read from the running Node's `Intl.Collator('en')`; its header names the ICU it read), or a change to the comparator's rules in the same file |
| `export-tokens.mjs` (10 §3.2–3.3, §3.7, §13) | `Packages/TrackerKit/Sources/TrackerKit/DesignTokens/{NeutralTokens,LabelTokens}.swift`; `Packages/TrackerKit/Tests/TrackerKitTests/Design/TokenOracle.swift` (every contrast check `check-tokens.mjs` makes, with its exact ratio, the decorative pairs, the iOS-only `--l-mark` on `--sunken`, the composites of 10 §3.4 and `theme.js`' `PAGE_COLORS`) | `src/ui/tokens.css`, the pairs or colour maths in `scripts/design/check-tokens.mjs`, `src/app/theme.js` `PAGE_COLORS`, a CSS module's `color-mix` that a composite in its `COMPOSITES` ports |

```
node ios/Tools/export-trackerkit-data.mjs
node ios/Tools/export-tokens.mjs
node ios/Tools/export-collation.mjs
```

`export-trackerkit-data.mjs` needs no `npm install` (every module it imports
is pure), runs each zone in its own process (Europe/London; UTC with the
global `Date` pinned, as `check-trackers.mjs`), pins the locale, writes JSON in
the JS's own key order with a trailing newline, and leaves a file alone when
its bytes would not change, so a second run writes nothing.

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

Still to come: `export-icons.mjs` (`icons.jsx` → the icon image sets, 10 §7).
