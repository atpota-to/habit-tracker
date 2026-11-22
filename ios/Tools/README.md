# ios/Tools

The generators for the iOS app (00 §1.1). Each reads the web app's own files
and writes files that are committed with it. Never edit an output by hand:
change the JS, run the tool, commit both. They run with Node 22 from the repo
root, and the port never changes `scripts/`.

00 §1.1 also names `export-icons.mjs` (10 §7) and `export-tokens.mjs`
(10 §3.2 to 3.3). Each gets a section here when it is added.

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
resource folders), and after changing anything under `src/constants/`,
`src/utils/` or `scripts/preview/`, or the fixture at the top of
`scripts/check-tracker-models.mjs`. `--check` says whether anything moved.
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

## models-fixture.mjs

Lines 95 to 305 of `scripts/check-tracker-models.mjs`, copied verbatim: the
bench's fixture (a pinned Saturday, 16 trackers and their entries), which is
local to that script (00 C-57). `trackerkit-data/models.mjs` imports it and
writes `Fixtures/models-fixture.json`.

Never edit the copied lines. When the bench's fixture changes, the exporter
stops and says so: copy the lines between the two markers again, correct the
line numbers in the header, and run the tool.
