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

Run it after any change under `src/constants/`, `src/utils/` or
`scripts/preview/`, to the fixture at the top of
`scripts/check-tracker-models.mjs`, or to `src/ui/tokens.css` and
`scripts/design/check-tokens.mjs`. Until then the Swift tests pass against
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
| `preview-london-2026-10-18T2020.json` | Europe/London | 20:20 | `artboard`, `evening:2`, `random-due`, `count`, `no-checkins`, `dashboards` | check-home: 05 §5.8; check-you: 05 §5.14, 04 §5.13; the artboard and `dashboards` fixtures of 06 §5.0; 02 §5.21 |
| `preview-london-2026-10-18T2040.json` | Europe/London | 20:40 | `evening:2`, `evening:3` | check-home: 05 §5.8 |
| `preview-london-2026-10-18T2114.json` | Europe/London | 21:14 | `evening:done` | check-home: 05 §5.8 (D1b) |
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
