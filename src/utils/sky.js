// RETIRED with the Observatory — GRAIN's ground is paper and nothing renders this
// sky. Kept as the preserved time-of-day maths; the ONE line still live is
// `skyAt(now).mode`, which theme.js uses as the auto light/dark clock threshold.
//
// The living sky — the Observatory's time-of-day engine (see docs/observatory.md).
//
// Pure module: local clock time → an interpolated sky frame. A frame is the
// full description of the backdrop at one moment:
//
//   { stops: [c0,c1,c2,c3],  4 gradient colors, zenith → ground
//     horizon, horizonA,     horizon-glow color + alpha (sunrise/sunset band)
//     stars,                 star-field opacity 0–1
//     sun,                   sun-halo opacity 0–1
//     mode,                  'light' | 'dark' — which UI token set reads best
//     phase }                label for greetings: night/dawn/sunrise/morning/
//                            day/afternoon/golden/sunset/dusk
//
// Keyframes are hand-tuned RGB stops at fixed local times, linearly
// interpolated (wrapping midnight), so every minute of the day is a slightly
// different sky and sunrise/golden hour/sunset actually *happen*. The schedule
// is a deliberate fixed almanac (no geolocation): dawn ~6:15, sunrise ~7:05,
// golden hour ~18:30, sunset ~19:40, full night by ~22:00.
//
// UI mode flips are chosen where BOTH token sets stay legible against the
// transitional sky: light (daytime tokens) from 08:00 until 18:30; everything
// else — dawn, sunrise, golden hour, sunset, dusk, night — uses dark tokens.
// SkyBackdrop.jsx applies frames to the DOM; nothing here touches the DOM.

export const LIGHT_START = 480 // 08:00 — daytime tokens from here…
export const LIGHT_END = 1110 // …until 18:30 (golden hour begins)

// [minutes, [c0,c1,c2,c3], horizon, horizonA, stars, sun, phase]
const KEYFRAMES = [
  [0, ['#030514', '#070b26', '#10143a', '#0a0d28'], '#8a5344', 0, 1, 0, 'night'],
  [240, ['#030514', '#070b26', '#10143a', '#0a0d28'], '#8a5344', 0, 1, 0, 'night'],
  [330, ['#050920', '#0c1234', '#1a1f4a', '#141838'], '#6a4a55', 0.08, 0.9, 0, 'night'],
  [375, ['#0a1030', '#16204e', '#2b2f63', '#3a3057'], '#b06a4d', 0.22, 0.7, 0, 'dawn'],
  [405, ['#16234f', '#2b3a78', '#6a5578', '#b57055'], '#e8926a', 0.5, 0.35, 0.08, 'dawn'],
  [425, ['#2b3f7e', '#57679f', '#b08a78', '#eaa96e'], '#ffb877', 0.8, 0.12, 0.25, 'sunrise'],
  [450, ['#4a6fae', '#7d9ac9', '#d3bd9d', '#f5d9a2'], '#ffd9a0', 0.55, 0.04, 0.45, 'sunrise'],
  [480, ['#5f8cc6', '#8fb2dc', '#cfdeed', '#ecf2f7'], '#fff2cf', 0.25, 0, 0.4, 'morning'],
  [600, ['#6f9cd4', '#9fc0e4', '#cfe1f1', '#e9f1f8'], '#fff2cf', 0.15, 0, 0.35, 'morning'],
  [780, ['#5e93d1', '#93bbe3', '#c8ddf0', '#e6eff7'], '#ffffff', 0, 0, 0.3, 'day'],
  [1020, ['#6c95c9', '#9dbcdd', '#d3ddec', '#ece7da'], '#ffd9a0', 0.18, 0, 0.32, 'afternoon'],
  [1110, ['#6a86b8', '#9d90b4', '#dfae85', '#f5c987'], '#ffc27a', 0.5, 0.03, 0.45, 'golden'],
  [1150, ['#4a5695', '#7a6398', '#cd8763', '#f0a35f'], '#ff9e5c', 0.8, 0.1, 0.4, 'golden'],
  [1178, ['#333d7a', '#5a4a86', '#a86a62', '#d98a55'], '#ff8f55', 0.85, 0.22, 0.2, 'sunset'],
  [1210, ['#1c2450', '#33305f', '#6a4a63', '#8a5344'], '#c47a55', 0.5, 0.45, 0, 'dusk'],
  [1265, ['#0d1334', '#1c2450', '#3d3560', '#2b2145'], '#8a5344', 0.25, 0.7, 0, 'dusk'],
  [1335, ['#050820', '#0b102e', '#161b42', '#0f1232'], '#4a3550', 0.1, 0.95, 0, 'night'],
]

const DAY = 1440

// ---- celestial bodies: the sun + moon that actually rise, arc and set ----
// A fixed local almanac (no geolocation), matching the gradient keyframes: the
// sun clears the horizon at sunrise and meets it at sunset; the moon takes the
// complementary night arc. Positions are normalized — x: 0→1 across the sky,
// alt: 0 (on the horizon) → 1 (peak). `up` gates visibility.
const SUNRISE = 425 // ~07:05
const SUNSET = 1178 // ~19:38

function arcAt(min, start, end) {
  const span = (end - start + DAY) % DAY || DAY
  const into = (min - start + DAY) % DAY
  if (into > span) return { up: 0, x: 0, alt: 0 }
  const p = into / span
  return { up: 1, x: p, alt: Math.sin(Math.PI * p) }
}

// Illuminated fraction of the moon's disc (0 = new → 1 = full) and which limb
// is lit, from a deterministic synodic cycle. PURE — no API, no network: the
// phase is a function of the date alone, so it's identical on every device and
// works offline (computing it locally is more robust than a remote lookup).
const SYNODIC = 29.530588853 // mean synodic month, days
const NEW_MOON_MS = Date.UTC(2000, 0, 6, 18, 14) // a reference new moon
export function moonPhase(date) {
  const frac = (((date.getTime() - NEW_MOON_MS) / 86400000) % SYNODIC + SYNODIC) % SYNODIC / SYNODIC
  return { frac, illum: (1 - Math.cos(2 * Math.PI * frac)) / 2, waxing: frac < 0.5 }
}

// SVG path for the lit region of the moon's disc — a TRUE elliptical terminator
// (the curved shadow line), not an offset disc. On a viewBox of 100 with the
// disc at (c,c) radius r: the lit outer limb is a semicircle on the lit side and
// the terminator is a half-ellipse whose x-radius r·|1-2k| collapses to a
// straight line at the quarters (k=0.5) and to the limb at new/full. PURE.
// Used as a clip so the unlit limb is transparent (the sky shows through), which
// is why it reads correctly on any backdrop. Empty string at new (nothing lit).
export function moonLitPath(illum, waxing, r = 40, c = 50) {
  const k = Math.max(0, Math.min(1, illum || 0))
  if (k <= 0.004) return ''
  if (k >= 0.996) {
    return `M ${c} ${c - r} a ${r} ${r} 0 1 0 0 ${2 * r} a ${r} ${r} 0 1 0 0 ${-2 * r} Z`
  }
  const rx = (r * Math.abs(1 - 2 * k)).toFixed(2)
  const limbSweep = waxing ? 1 : 0
  // terminator bulges toward the lit limb for a crescent, toward the dark for a gibbous
  const termSweep = waxing ? (k < 0.5 ? 0 : 1) : (k < 0.5 ? 1 : 0)
  return `M ${c} ${c - r} A ${r} ${r} 0 0 ${limbSweep} ${c} ${c + r} A ${rx} ${r} 0 0 ${termSweep} ${c} ${c - r} Z`
}

// A small, deterministic tilt (degrees) so the phase doesn't sit bolt-upright —
// a nod to the moon riding the sky and to libration. A function of the date, so
// it's identical on every device; ±6° over the month, zero at new/full.
export function moonTilt(date) {
  const { frac } = moonPhase(date)
  return +(Math.sin(frac * 2 * Math.PI) * 6).toFixed(2)
}

// Full celestial state for a moment: the sun + moon arcs, the moon's phase, and
// a single ambient LUMINANCE (0–1) — the sun's altitude by day, moonlight
// (altitude × illumination) by night — that the UI can read so the sky's light
// subtly touches the interface (05-sky.css / theme.css `--sky-lum`).
export function celestialAt(date) {
  const m = minutesOfDay(date)
  const sunPos = arcAt(m, SUNRISE, SUNSET)
  const moonPos = arcAt(m, SUNSET, SUNRISE)
  const { illum, waxing } = moonPhase(date)
  const lum = sunPos.up ? 0.18 + 0.82 * sunPos.alt : 0.55 * moonPos.alt * illum
  return { sunPos, moonPos, moonIllum: illum, moonWaxing: waxing, lum }
}

// Static celestial frames for the pinned (opt-out) skies: a high sun for
// always-day, tonight's real moon for always-night.
function pinnedCelestial(date, mode) {
  if (mode === 'light') {
    return { sunPos: { up: 1, x: 0.72, alt: 0.92 }, moonPos: { up: 0, x: 0, alt: 0 }, moonIllum: 0, moonWaxing: true, lum: 0.9 }
  }
  const { illum, waxing } = moonPhase(date)
  const moonPos = { up: 1, x: 0.62, alt: 0.7 }
  return { sunPos: { up: 0, x: 0, alt: 0 }, moonPos, moonIllum: illum, moonWaxing: waxing, lum: 0.55 * moonPos.alt * illum }
}

// Pinned frames for users who opt out of the live sky. "Always night" is a
// deep clear night; "always day" is a settled mid-morning.
export const PINNED_DARK = Object.freeze({
  stops: ['#040617', '#090e2a', '#131840', '#0c1030'],
  horizon: '#4a3550',
  horizonA: 0.06,
  stars: 1,
  sun: 0,
  mode: 'dark',
  phase: 'night',
})
export const PINNED_LIGHT = Object.freeze({
  stops: ['#6795d0', '#99bde3', '#cde0f0', '#e8f0f8'],
  horizon: '#fff2cf',
  horizonA: 0.12,
  stars: 0,
  sun: 0.35,
  mode: 'light',
  phase: 'morning',
})

function hexToRgb(hex) {
  const n = parseInt(hex.slice(1), 16)
  return [(n >> 16) & 255, (n >> 8) & 255, n & 255]
}

function mixHex(a, b, t) {
  const ra = hexToRgb(a)
  const rb = hexToRgb(b)
  const c = ra.map((v, i) => Math.round(v + (rb[i] - v) * t))
  return `#${c.map((v) => v.toString(16).padStart(2, '0')).join('')}`
}

const lerp = (a, b, t) => a + (b - a) * t

// Minutes since local midnight, fractional (seconds count so the sky glides).
export function minutesOfDay(date) {
  return date.getHours() * 60 + date.getMinutes() + date.getSeconds() / 60
}

export function skyAt(date) {
  const m = minutesOfDay(date)

  // Bracketing keyframes, wrapping midnight.
  let prev = KEYFRAMES[KEYFRAMES.length - 1]
  let next = KEYFRAMES[0]
  for (let i = 0; i < KEYFRAMES.length; i++) {
    if (KEYFRAMES[i][0] <= m) prev = KEYFRAMES[i]
    if (KEYFRAMES[i][0] > m) {
      next = KEYFRAMES[i]
      break
    }
    next = KEYFRAMES[0] // ran past the last frame → wrap to tomorrow's first
  }
  const span = (next[0] - prev[0] + DAY) % DAY || DAY
  const into = (m - prev[0] + DAY) % DAY
  const t = Math.min(1, Math.max(0, into / span))

  const [, pStops, pHz, pHzA, pStars, pSun, pPhase] = prev
  const [, nStops, nHz, nHzA, nStars, nSun] = next

  return {
    stops: pStops.map((c, i) => mixHex(c, nStops[i], t)),
    horizon: mixHex(pHz, nHz, t),
    horizonA: lerp(pHzA, nHzA, t),
    stars: lerp(pStars, nStars, t),
    sun: lerp(pSun, nSun, t),
    mode: m >= LIGHT_START && m < LIGHT_END ? 'light' : 'dark',
    phase: pPhase, // the phase we're leaving reads truest mid-transition
    ...withMoonDebug(celestialAt(date)),
  }
}

// ?moonp=0..1 forces the moon's illumination (dev/screenshots) — the phase is
// otherwise a function of the real date, which isn't reachable via ?skyt.
function readMoonDebug() {
  try {
    if (typeof window === 'undefined') return null
    const raw = new URLSearchParams(window.location.search).get('moonp')
    if (raw == null) return null
    const n = Number(raw)
    return Number.isFinite(n) ? Math.max(0, Math.min(1, n)) : null
  } catch {
    return null
  }
}
const MOON_DEBUG = readMoonDebug()
function withMoonDebug(cel) {
  if (MOON_DEBUG == null) return cel
  const moonPos = { ...cel.moonPos, up: 1, alt: cel.moonPos.up ? cel.moonPos.alt : 0.7 }
  return { ...cel, moonPos, moonIllum: MOON_DEBUG }
}

// Dev/screenshot override: ?skyt=HH:MM (or decimal hours, e.g. ?skyt=19.5)
// freezes the whole sky system — the backdrop, the kicker's phase, and the
// Quick Log day/night title all read the SAME frozen clock. Captured ONCE at
// module load: sheet-overlay navigation rewrites the URL and would otherwise
// thaw some readers mid-session while the backdrop stayed frozen. Returns
// null in normal use (and outside a browser) so callers fall back to real time.
function readSkyDebugDate() {
  try {
    if (typeof window === 'undefined') return null
    const raw = new URLSearchParams(window.location.search).get('skyt')
    if (!raw) return null
    const d = new Date()
    if (raw.includes(':')) {
      const [h, m] = raw.split(':').map(Number)
      if (Number.isFinite(h)) d.setHours(h, Number.isFinite(m) ? m : 0, 0, 0)
    } else {
      const h = Number(raw)
      if (!Number.isFinite(h)) return null
      d.setHours(Math.floor(h), Math.round((h % 1) * 60), 0, 0)
    }
    return d
  } catch {
    return null
  }
}
const SKY_DEBUG_DATE = readSkyDebugDate()
export function skyDebugDate() {
  return SKY_DEBUG_DATE
}

// Resolve the user's theme choice to a frame. 'system' (the stored value kept
// for lexicon compatibility) means AUTO — the live local-time sky. 'dark' and
// 'light' pin a fixed sky. The ?skyt debug freeze applies to every caller so
// all sky-derived UI agrees on the hour.
export function skyForChoice(choice, date) {
  const d = date || skyDebugDate() || new Date()
  if (choice === 'dark') return { ...PINNED_DARK, ...withMoonDebug(pinnedCelestial(d, 'dark')) }
  if (choice === 'light') return { ...PINNED_LIGHT, ...pinnedCelestial(d, 'light') }
  return skyAt(d)
}

// A short human phrase for the current phase — used by greetings.
export function phaseGreeting(phase) {
  switch (phase) {
    case 'dawn':
      return 'First light'
    case 'sunrise':
      return 'Sunrise'
    case 'morning':
      return 'Morning'
    case 'day':
      return 'Midday'
    case 'afternoon':
      return 'Afternoon'
    case 'golden':
      return 'Golden hour'
    case 'sunset':
      return 'Sundown'
    case 'dusk':
      return 'Dusk'
    default:
      return 'Nightfall'
  }
}
