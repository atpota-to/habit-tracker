# Screenshot harness

Renders the **real** app with seeded data so every screen and sheet can be
looked at (and measured) without signing in to a PDS.

Only two things are faked:

- `authStub.js` reports an always-signed-in session. Its agent is a no-op.
- `harness.html` writes a seeded snapshot into the store's localStorage cache
  **before** the app boots, and forces `navigator.onLine` false so
  `trackerStore.load()` short-circuits to that snapshot instead of reading the
  network.

Nothing under `src/` is modified or stubbed, so what you see is the real
component tree, the real store and the real stylesheet.

```sh
npx vite --config dev/vite.harness.mjs
# http://127.0.0.1:5310/insights?mode=light&hand=left&fresh=1
```

Query params: `mode=dark|light`, `hand=left|right`, `fresh=1` (drops the seed to
get empty states).

The seed's dated entries count back from `TODAY` (exported by `seed.mjs`,
2026-07-28), and `shoot.mjs` pins the browser clock to that day with
`page.clock.setFixedTime`, so the board reads as a live account whenever you
run it. Opening the harness by hand in a normal browser shows the real clock,
which by now is weeks past the seed: every strip empty, "0 of 10 kept".

`seed.mjs` deliberately omits `theme` from the seeded preferences. If it sets
one, `SettingsSync` applies that record to the DOM once the store hydrates and
silently overrides `?mode=` — which made every `--mode=light` run shoot dark
pages. Goal objects have three traps worth knowing, all of which produce a
plausible-looking but wrong readout rather than an error:

- the target field is `targetValue`, not `target` (a wrong key derives 0, and
  every goal prints "Goal met — 46650 / 0 ml");
- cadence is `{ frequency: 'daily' | 'weekly' | … }`, not `{ period: 'day' }`;
- a **daily target** is `reach` + `aggregation: 'latest'`. `reach` + `sum` is a
  *cumulative* goal and sums the whole series, so a "2 L a day" goal written
  with `sum` correctly reads "46,650 / 2,000 ml".

Screenshot everything:

```sh
node dev/shoot.mjs /tmp/shots --mode=dark --w=390 --h=844
```

`seed.mjs` covers all six substrates, a connected tracker, an archived one,
folders, challenges, a dashboard with widgets, and the preferences/profile/
progress singletons. A tracker's real shape is
`{ substrate, rkey, uri, cid, value }` — `substrate` is at the TOP level.

When shooting a **sheet**, screenshot the viewport rather than `fullPage`: a
sheet is an overlay, so a full-page capture also renders the page beneath it.
