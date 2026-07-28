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
