// The preview harness's sample account (scripts/preview/fixture.mjs, Alex
// Rivera's week) at the moments and in the zones the benches read it, and
// the one snapshot the app's DEBUG previews paint from.
//
// A fixture file is one zone and one build moment:
//   { zone, built, variants: { <variant>: { did, handle, displayName, now,
//     variant, snapshot, storage, device } } }
// `built` is the local wall-clock time buildFixture was given, `now` the same
// moment as an ISO instant, `variant` the name fixture.mjs gives it (the
// default is 'artboard'). `snapshot` holds trackerStore.persist()'s keys
// except `known` (absent, so no singleton slice is marked confirmed);
// `storage` is the device's localStorage (key → JSON string) and `device`
// the same values parsed. The repo rows (`records`) are left out: every
// bench reads the snapshot.

// zone tag, built, variants. To read another state in a test, add it here.
const SETS = [
  // check-trackers (05 §5.5, §5.9; 12's vectors): the clock pinned in UTC.
  ['utc', '2026-10-18T20:20', ['artboard', 'connected', 'journal']],
  // check-home's stateOf(variant, built, now) (05 §5.8), in built order.
  ['london', '2026-10-18T09:00', ['random-due']],
  ['london', '2026-10-18T14:00', ['artboard']],
  // 20:20 is also check-you's and check-friends' account (05 §5.14, 04 §5.13,
  // 06 §5.0), and `dashboards` check-sharing's (06 §5.0).
  ['london', '2026-10-18T20:20', ['artboard', 'evening:2', 'random-due', 'count', 'no-checkins', 'dashboards']],
  ['london', '2026-10-18T20:40', ['evening:2', 'evening:3']],
  ['london', '2026-10-18T21:14', ['evening:done']],
]

export default function register({ fixture, appPreview, load, LONDON, UTC }) {
  const zones = { utc: UTC, london: LONDON }
  const stamp = (built) => built.replace(':', '')

  for (const [tag, built, names] of SETS) {
    fixture(
      `preview-${tag}-${stamp(built)}`,
      async () => {
        const { buildFixture, PREVIEW_DID } = await load('scripts/preview/fixture.mjs')
        const variants = {}
        for (const variant of names) {
          const f = buildFixture(PREVIEW_DID, new Date(built), { variant })
          variants[variant] = { did: f.did, handle: f.handle, displayName: f.displayName, now: f.now, variant: f.variant, snapshot: f.snapshot, storage: f.storage, device: f.device }
        }
        return { zone: zones[tag], built, variants }
      },
      { zone: zones[tag], depth: 6 },
    )
  }

  // The permissioned side (06 §5.0, check-spaces): buildSpaceFixture's whole
  // answer at the artboards' moment, under `space`.
  fixture(
    'preview-space-london-2026-10-18T2020',
    async () => {
      const { buildSpaceFixture, PREVIEW_DID, ARTBOARD_NOW } = await load('scripts/preview/fixture.mjs')
      return { zone: LONDON, built: ARTBOARD_NOW, space: buildSpaceFixture(PREVIEW_DID, new Date(ARTBOARD_NOW)) }
    },
    { zone: LONDON, depth: 6 },
  )

  // ios/Tracker/Resources/Preview/fixture-snapshot.json (00 §3.15): the
  // default account's snapshot and nothing else, so it decodes as a
  // StoreSnapshot. Built at the artboards' moment in London (19:20Z);
  // PreviewFixture pins its clock and calendar to that moment and zone.
  // It is preview-london-2026-10-18T2020's `artboard` snapshot but for
  // `preferences.theme`: 'system' here, where fixture.mjs defaults to
  // 'light'. The loaded record wins over the device's appearance (10 §3.6),
  // so a light record would hold every #Preview and `-fixture` run in light.
  // It carries no device state (the check-in clock times and Later, D-1):
  // those are `device` in the test fixtures above. A preview that needs
  // them adds an appPreview output for them here.
  appPreview(
    'fixture-snapshot',
    async () => {
      const { buildFixture, PREVIEW_DID, ARTBOARD_NOW } = await load('scripts/preview/fixture.mjs')
      return buildFixture(PREVIEW_DID, new Date(ARTBOARD_NOW), { theme: 'system' }).snapshot
    },
    { zone: LONDON, depth: 3 },
  )
}
