// ios/Tools/route-walks.mjs: the 40 seeded random walks of
// docs/ios/port/09-utils-workouts-routes.md §5.1.12, the tracks the Swift
// geometry was cross-checked on (beside the five workouts of the harness's
// sample files), for the export's routes part, which writes them into
// Fixtures/route-tracks.json (C-149, C-178 in
// docs/ios/port/00-conventions.md §7; 05 §4.2 step 0).
//
// The generator is the spec pass's `dump.mjs`, unchanged: a 32-bit
// generator from WALK_SEED, then per walk 200 to 2199 points, a start
// between 60° S and 60° N and between 179° W and 179° E, a step of up to
// about ±0.0001° of latitude and ±0.00015° of longitude drifting north-east,
// and a time 1 to 5 s after the last, from 1.7e12 ms plus up to 1e10. The
// points are `{ lat, lon, t }` as the generator makes them, unrounded.
//
// Pure: no clock, no zone, no randomness but the seed. Change nothing here
// without regenerating the fixture and re-running 09 §5.1.12's check.

/** The seed of the walks (dump.mjs's `s = 42`). */
export const WALK_SEED = 42

/** How many walks. */
export const WALK_COUNT = 40

/** The walks, in order: [{ name: 'walk-0', points: [{ lat, lon, t }] }, ...]. */
export function routeWalks() {
  let s = WALK_SEED
  const rng = () => {
    s = (s + 0x6d2b79f5) | 0
    let t = Math.imul(s ^ (s >>> 15), 1 | s)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
  const walks = []
  for (let k = 0; k < WALK_COUNT; k++) {
    const n = 200 + Math.floor(rng() * 2000)
    let lat = -60 + rng() * 120
    let lon = -179 + rng() * 358
    let t = 1.7e12 + Math.floor(rng() * 1e10)
    const points = []
    for (let i = 0; i < n; i++) {
      lat += (rng() - 0.45) * 0.0002
      lon += (rng() - 0.45) * 0.0003
      t += 1000 + Math.floor(rng() * 4000)
      points.push({ lat, lon, t })
    }
    walks.push({ name: `walk-${k}`, points })
  }
  return walks
}
