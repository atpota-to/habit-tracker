// Organic atmospheric elements over the living sky (docs/observatory.md).
//
// sky.js renders the DETERMINISTIC time-of-day gradient + the sun/moon arcs.
// This module models the WEATHER and TRAFFIC that drift across that sky:
//   - ambient conditions: cloud cover, rain, fog (slow-rolling "fronts")
//   - transient flybys: airplanes + bird flocks by day; airplanes (nav lights),
//     shooting stars + satellites by night.
//
// It is a PURE model: every function takes an injected random source (`rnd`,
// default Math.random) and the current sky/weather, and returns plain
// descriptors. SkyElements.jsx owns the timers and the DOM. None of this is
// persisted or synced — it is ambient decoration, deliberately ephemeral and
// different every session (no two skies alike), which is exactly why Math.random
// is right here (unlike the deterministic, cross-device moon phase in sky.js).

const rand = (rnd, a, b) => a + (b - a) * rnd()
const randInt = (rnd, a, b) => Math.floor(rand(rnd, a, b + 1))

// A range spec is either a constant number or a [min,max] pair sampled uniformly.
function spanVal(spec, rnd) {
  return Array.isArray(spec) ? rand(rnd, spec[0], spec[1]) : spec
}

// ---- weather: slow-rolling fronts --------------------------------------
// A regime is a weather "front". The component picks a new one every few
// minutes and eases the live intensities toward its sampled targets (via long
// CSS opacity transitions), so conditions roll in and clear out — never snap.
// Rain is clamped to the cloud cover (rain needs cloud to fall from).
export const WEATHER_REGIMES = [
  { id: 'clear', weight: 26, cloud: [0.0, 0.1], rain: 0, fog: [0.0, 0.04] },
  { id: 'fair', weight: 30, cloud: [0.14, 0.4], rain: 0, fog: [0.0, 0.08] },
  { id: 'cloudy', weight: 20, cloud: [0.45, 0.72], rain: [0.0, 0.08], fog: [0.0, 0.1] },
  { id: 'overcast', weight: 9, cloud: [0.72, 0.96], rain: [0.0, 0.22], fog: [0.04, 0.2] },
  { id: 'rain', weight: 8, cloud: [0.62, 0.92], rain: [0.32, 0.8], fog: [0.05, 0.28] },
  { id: 'fog', weight: 7, cloud: [0.1, 0.42], rain: 0, fog: [0.36, 0.72] },
]

export function pickRegime(rnd = Math.random, forceId = null) {
  if (forceId) {
    const found = WEATHER_REGIMES.find((r) => r.id === forceId)
    if (found) return found
  }
  const total = WEATHER_REGIMES.reduce((s, r) => s + r.weight, 0)
  let n = rnd() * total
  for (const r of WEATHER_REGIMES) {
    n -= r.weight
    if (n <= 0) return r
  }
  return WEATHER_REGIMES[0]
}

// Concrete target intensities sampled from a regime's ranges.
export function regimeTargets(regime, rnd = Math.random) {
  const cloud = spanVal(regime.cloud, rnd)
  const rain = Math.min(spanVal(regime.rain, rnd), cloud)
  const fog = spanVal(regime.fog, rnd)
  return { cloud, rain, fog }
}

// How long a front holds before the next one rolls through (ms).
export function regimeHold(rnd = Math.random) {
  return rand(rnd, 3, 8) * 60_000
}

// A stable set of cloud sprites for the session — varied altitude, size, speed
// and phase so cover never reads as a repeating band. Regenerated only per
// mount; cover is applied as the container's opacity, so the same sprites
// persist while fronts roll in and out. `wind` (±1) is the shared drift dir.
export function makeClouds(rnd = Math.random, wind = 1, n = 7) {
  return Array.from({ length: n }, (_, i) => {
    const scale = rand(rnd, 0.55, 1.5)
    return {
      id: i,
      top: rand(rnd, 1, 46), // % from top — upper/mid sky
      scale,
      dur: rand(rnd, 90, 210) / Math.max(0.6, scale), // s to cross — big & slow
      delay: -rand(rnd, 0, 210), // negative → already mid-journey on first paint
      opacity: rand(rnd, 0.4, 1) * (0.7 + 0.3 * scale), // nearer (bigger) reads denser
      wind,
    }
  })
}

// Rain as a field of individually varied drops (not a repeating gradient sheet,
// which read as a jerky, uniform grid). Each drop is short + fast with its own
// column, length, speed, opacity and phase, so the shower looks dense and
// dynamic rather than tiled. Two depths (near = bigger/faster/brighter, far =
// smaller/slower/fainter) add parallax. Slant follows the shared `wind`; the
// per-drop horizontal drift is derived from the slant so each streak travels
// along its own axis (no direction/orientation mismatch). Generated once per
// mount; the container opacity carries the intensity.
export function makeRain(rnd = Math.random, wind = 1, n = 66) {
  const angle = rand(rnd, 8, 15) // degrees off vertical
  const driftVh = Math.tan((angle * Math.PI) / 180) * 132 // matches the 132vh fall
  return Array.from({ length: n }, (_, i) => {
    const near = rnd() < 0.42
    return {
      id: i,
      left: rand(rnd, -8, 108), // % — overscan so the slant never bares an edge
      len: near ? rand(rnd, 11, 20) : rand(rnd, 6, 12), // px — short, drop-like
      width: near ? 1.5 : 1,
      dur: near ? rand(rnd, 0.42, 0.62) : rand(rnd, 0.6, 0.95), // s — fast
      delay: -rand(rnd, 0, 1.4), // negative → mid-fall on first paint, desynced
      opacity: near ? rand(rnd, 0.42, 0.72) : rand(rnd, 0.2, 0.42),
      angle: wind * angle,
      drift: wind * driftVh,
    }
  })
}

// ---- flyby traffic ------------------------------------------------------
// A flyby is one moving element with a full lifecycle. The component schedules
// them at organic (jittered) intervals, gates the eligible types by day/night +
// weather here, weight-picks one, and unmounts it after `life` ms.

// Weighted list of the flyby types that fit the current sky + weather.
// `env` = { sunUp: 0|1, stars: 0..1, cloud: 0..1 }.
export function eligibleFlybys(env) {
  const { sunUp, stars, cloud } = env
  const out = []
  // Daytime jets leave contrails — which wash out under heavy overcast.
  if (sunUp && stars < 0.3) out.push({ type: 'plane-day', weight: cloud > 0.75 ? 1 : 3 })
  // Birds fly by day through dusk; thin out and go rare as it darkens; grounded in rain.
  if (stars < 0.72 && cloud < 0.85) out.push({ type: 'birds', weight: stars > 0.4 ? 0.8 : 3 })
  // Once it is dim enough, aircraft show red/green nav lights instead.
  if (stars > 0.35) out.push({ type: 'plane-night', weight: 3 })
  // Shooting stars + satellites need a genuinely dark, mostly-clear sky.
  if (stars > 0.55 && cloud < 0.6) out.push({ type: 'shooting-star', weight: cloud < 0.3 ? 2 : 0.8 })
  if (stars > 0.5 && cloud < 0.55) out.push({ type: 'satellite', weight: 1.4 })
  return out
}

// Weight-pick one eligible type (or null if nothing fits, e.g. mid golden-hour
// with heavy cloud). `forceType` (dev ?flyby=…) overrides the roll.
export function pickFlyby(env, rnd = Math.random, forceType = null) {
  if (forceType) return forceType
  const opts = eligibleFlybys(env)
  if (!opts.length) return null
  const total = opts.reduce((s, o) => s + o.weight, 0)
  let n = rnd() * total
  for (const o of opts) {
    n -= o.weight
    if (n <= 0) return o.type
  }
  return opts[0].type
}

// Jittered gap until the next flyby is attempted (ms). Kept sparse so the sky
// stays calm — traffic is a punctuation, not a stream.
export function flybyGap(rnd = Math.random) {
  return rand(rnd, 14_000, 52_000)
}

let flybyCounter = 0

// Build a concrete descriptor for a flyby of `type`. Geometry is randomized so
// no two crossings look alike. Returns { id, type, life, ...params } where the
// params feed inline CSS custom props in SkyElements.jsx.
export function makeFlyby(type, env, rnd = Math.random) {
  const id = `fly-${++flybyCounter}`
  const dir = rnd() < 0.5 ? 1 : -1 // 1 = L→R, -1 = R→L

  if (type === 'plane-day' || type === 'plane-night') {
    // dist 0 = far/high (small, faint, slow-crossing, short thin trail),
    // 1 = near (bigger, bolder, quicker, a long fat contrail). One knob drives
    // scale/opacity/speed/trail so a plane reads at a consistent distance.
    const dist = rand(rnd, 0, 1)
    return {
      id,
      type,
      dir,
      top: rand(rnd, 6, 34) - dist * 4, // far planes sit a touch higher
      dur: rand(rnd, 20, 26) - dist * 8, // near ≈ 15s, far ≈ 26s
      dist,
      scale: 0.42 + dist * 0.82, // 0.42 (far) .. 1.24 (near)
      opacity: 0.4 + dist * 0.55, // haze thins the far ones
      life: 34_000,
    }
  }

  if (type === 'satellite') {
    const dur = rand(rnd, 16, 30) // slow + steady — the tell vs. a plane
    return {
      id,
      type,
      dir,
      top: rand(rnd, 3, 26), // very high
      dur,
      angle: rand(rnd, -8, 8), // a faint slant across the field
      life: dur * 1000 + 400,
    }
  }

  if (type === 'shooting-star') {
    const dur = rand(rnd, 0.6, 1.5)
    return {
      id,
      type,
      dir,
      top: rand(rnd, 3, 38), // upper sky
      left: dir === 1 ? rand(rnd, 4, 46) : rand(rnd, 54, 96), // start with room to streak
      angle: rand(rnd, 16, 42), // downward tilt
      len: rand(rnd, 90, 240), // tail length px
      travel: rand(rnd, 30, 52), // vw distance streaked
      dur,
      life: dur * 1000 + 200,
    }
  }

  if (type === 'birds') {
    const dur = rand(rnd, 22, 42)
    const count = randInt(rnd, 4, 14)
    const size = rand(rnd, 0.7, 1.5)
    const members = makeFlock(count, size, rnd)
    return {
      id,
      type,
      dir,
      top: rand(rnd, 22, 58), // mid sky
      dur,
      size,
      members,
      life: dur * 1000 + 400,
    }
  }

  return null
}

// A loose V / echelon, described facing RIGHT (the inner wrapper's scaleX flips
// it for leftward flocks). The leader sits at the origin; the rest trail back
// (−x) and fan out (±y) with a little organic jitter, each flapping on its own
// slightly offset clock so the flock never pulses in unison.
function makeFlock(count, size, rnd) {
  const gap = 13 * size
  return Array.from({ length: count }, (_, i) => {
    if (i === 0) return { dx: 0, dy: 0, w: 17 * size, flap: rand(rnd, 0.34, 0.6), delay: 0 }
    const rank = Math.ceil(i / 2)
    const sideSign = i % 2 === 0 ? 1 : -1
    return {
      dx: -rank * gap + rand(rnd, -3, 3),
      dy: sideSign * rank * gap * 0.62 + rand(rnd, -3, 3),
      w: (17 - rank * 0.8) * size, // farther birds a touch smaller
      flap: rand(rnd, 0.34, 0.62),
      delay: -rand(rnd, 0, 0.6),
    }
  })
}
