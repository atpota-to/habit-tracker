// Any colour for a tracker (D-37): one picked colour → the fifteen label
// roles, in light and in dark.
//
// A tracker's `color` holds a label id (brick, slate, mustard, moss, plum,
// kraft; utils/labels.js) or a hex colour. The six labels have their
// roles written out in src/ui/tokens.css. A hex has none, so this file works
// them out, to the same contrast rules scripts/design/check-tokens.mjs holds
// the six to: that script runs every pair it asserts for a label over a
// sweep of the whole colour space through `customRoles`, so a picked colour
// can't draw words nobody can read.
//
//   normalizeHex(v)     '#RRGGBB', or null for anything that isn't a hex colour
//   isCustomColor(v)    true for a hex
//   customRoles(hex)    { hex, solid, nudged, onDark, held, light: { role: css }, dark: { role: css } }
//   customCss(hex)      the two rules that give [data-label="#RRGGBB"] its --l-* roles
//   hexToHsv, hsvToHex  the colour sheet's field and hue slider
//
// The rules, in order:
//
// 1. The solid is the colour as picked, with ink words on it when ink reads
//    (4.5:1) on the solid and on the two washes primitives lay over a solid,
//    else white words when white reads. About a quarter of all colours,
//    the mid-bright ones, take neither: there the solid is drawn a little
//    darker (2% toward ink at a time, until white reads) or a little
//    lighter (toward white, until ink reads), whichever moves it less
//    (`nudged`). The record keeps the colour as picked; only the drawing
//    changes.
// 2. The tint is the solid let down into the page (84% page in light, 80% in
//    dark), and further until the page's own text reads on it. A near-white
//    colour's (in light) or a near-black one's (in dark) would then be the
//    page itself, so it is held a shade off it (TINT_SHOWS), as far as the
//    faintest label's tint stands.
// 3. Words and marks on the tint are the solid pulled toward ink (light) or
//    white (dark) until they read: 4.6:1 for words, 3:1 for marks, the marks
//    on the page, the canvas and a panel too.
// 4. The dot and the bright shade (the check-in's dark page) are the solid
//    lifted toward white until they show there, in both themes at once.
// 5. A solid that doesn't show against the page gets an inner ring: a darker
//    shade in light (as mustard has), a stronger white in dark.
// 6. A solid too near the page to be a fill on it at all (near white in
//    light, near black in dark: a head that is the page, a button that is
//    an outline, a logged day paler than an empty one) is drawn a shade off
//    the page in that theme, and every role above is then worked out from
//    that shade. A solid stands off a ground by lightness (SOLID_SHOWS) or
//    by hue (a channel SOLID_HUE away: a pale yellow is no lighter than a
//    cream, and shows), and is held off the page, the surface and the
//    canvas alike. A held colour has next to no hue, so its words on the
//    tint at 4.6:1 would be the grey of something switched off: they are
//    as strong as the grey label's own (HELD_WORDS). The other theme draws
//    the colour as picked.
//
// Pure: no imports, no DOM. The numbers below are copies of tokens (named
// beside each), since a pure module can't read CSS; check-tokens.mjs fails
// when one drifts (TOKEN_MIRROR).

/** The role names, as tokens.css lists them (`--l-<name>`). */
export const ROLE_NAMES = [
  'solid', 'on-solid', 'on-solid-dim', 'on-solid-line', 'on-white', 'glass', 'tint', 'ink',
  'ink-deep', 'mark', 'soft', 'mid', 'dot', 'bright', 'ring',
]

const WHITE = [255, 255, 255] // --white
const INK = [23, 22, 29] // --ink (light): the dark words on a light solid, as --mustard-on-solid
const WASH = 0.18 // --on-solid-wash: rgba(23, 22, 29, .18)
const WASH_2 = 0.22 // --on-solid-wash-2: rgba(23, 22, 29, .22)
const DARK_RING = 0.18 // --solid-ring (dark): rgba(255, 255, 255, .18)

const THEMES = {
  light: {
    page: [255, 255, 255], // --page
    canvas: [247, 246, 250], // --canvas
    surface: [255, 255, 255], // --surface
    ink: [23, 22, 29], // --ink
    ink2: [62, 60, 71], // --ink-2
    dim: [92, 90, 102], // --dim
    checkinPage: [23, 22, 29], // --checkin-page
    checkinChip: [42, 41, 51], // --checkin-chip
  },
  dark: {
    page: [19, 18, 24],
    canvas: [14, 13, 18],
    surface: [28, 27, 34],
    ink: [242, 241, 246],
    ink2: [217, 215, 224],
    dim: [169, 167, 179],
    checkinPage: [19, 18, 24],
    checkinChip: [51, 50, 60],
  },
}

/**
 * The token each copied number stands for, for check-tokens.mjs:
 * `[token, [r, g, b] or [r, g, b, alpha]]` per theme, and those that are the
 * same in both.
 */
export const TOKEN_MIRROR = {
  both: [
    ['--white', WHITE],
    ['--on-solid-wash', [...INK, WASH]],
    ['--on-solid-wash-2', [...INK, WASH_2]],
  ],
  light: [
    ...Object.entries({ '--page': 'page', '--canvas': 'canvas', '--surface': 'surface', '--ink': 'ink', '--ink-2': 'ink2', '--dim': 'dim', '--checkin-page': 'checkinPage', '--checkin-chip': 'checkinChip' }).map(([t, k]) => [t, THEMES.light[k]]),
  ],
  dark: [
    ['--solid-ring', [...WHITE, DARK_RING]],
    ...Object.entries({ '--page': 'page', '--canvas': 'canvas', '--surface': 'surface', '--ink': 'ink', '--ink-2': 'ink2', '--dim': 'dim', '--checkin-page': 'checkinPage', '--checkin-chip': 'checkinChip' }).map(([t, k]) => [t, THEMES.dark[k]]),
  ],
}

const TEXT = 4.5
const LABEL_TEXT = 4.6 // a hair over, so a rounded channel never lands under 4.5
const UI = 3
// How far a tint stands off the page, so a tile of it still shows: a hair
// under the faintest label's (mustard's in light, slate's in dark;
// scripts/design/check-tokens.mjs holds every swept colour to these).
export const TINT_SHOWS = { light: 1.12, dark: 1.25 }
// How far a solid stands off the page, the surface and the canvas, so a
// fill of it is a fill (rule 6). More in dark, where a near-black step is
// harder to see.
export const SOLID_SHOWS = { light: 1.25, dark: 1.5 }
// Or how far its furthest channel is from the ground's, of 255: a colour
// that far off is told from the page by its hue.
export const SOLID_HUE = 48
// The words on the tint of a colour held off the page: a hair under the grey
// label's own on its tint (--grey-ink on --grey-tint, 7.65:1 in light).
export const HELD_WORDS = 7.6

/* -------------------------------------------------------------- colour maths */

/**
 * "#RRGGBB" for a hex colour (six digits or three, in either case, with or
 * without the #), or null. Three digits are doubled; alpha forms and
 * anything else are not a tracker colour.
 */
export function normalizeHex(v) {
  const s = String(v ?? '').trim().replace(/^#/, '')
  if (!/^(?:[0-9a-fA-F]{3}|[0-9a-fA-F]{6})$/.test(s)) return null
  const full = s.length === 3 ? [...s].map((c) => c + c).join('') : s
  return `#${full.toUpperCase()}`
}

/** True for a `color` that is a hex, the form a custom colour is stored in. */
export function isCustomColor(v) {
  return typeof v === 'string' && v.trim().startsWith('#') && normalizeHex(v) !== null
}

const parse = (hex) => [1, 3, 5].map((i) => parseInt(hex.slice(i, i + 2), 16))
const toHex = (rgb) => `#${rgb.map((c) => Math.round(c).toString(16).padStart(2, '0')).join('').toUpperCase()}`
const rgba = (rgb, a) => `rgba(${rgb.join(', ')}, ${String(+a.toFixed(2)).replace(/^0\./, '.')})`

// `t` of the way from a to b, in sRGB, rounded to whole channels (so every
// ratio below is of a colour that can be written down).
const mix = (a, b, t) => a.map((c, i) => Math.round(c + (b[i] - c) * t))
// `top` at alpha over an opaque `bottom`.
const over = (top, alpha, bottom) => bottom.map((c, i) => top[i] * alpha + c * (1 - alpha))

function luminance(rgb) {
  const [r, g, b] = rgb.map((c) => {
    const x = c / 255
    return x <= 0.04045 ? x / 12.92 : ((x + 0.055) / 1.055) ** 2.4
  })
  return 0.2126 * r + 0.7152 * g + 0.0722 * b
}

/** The WCAG contrast ratio of two opaque colours ([r, g, b] each). */
export function contrast(a, b) {
  const [x, y] = [luminance(a), luminance(b)].sort((p, q) => q - p)
  return (x + 0.05) / (y + 0.05)
}

// The first of `from` mixed toward `to` in steps of `step`, from `start`,
// that `ok` accepts; `to` itself when none does.
function toward(from, to, ok, { start = 0, step = 0.02 } = {}) {
  for (let t = start; t < 1; t += step) {
    const c = mix(from, to, t)
    if (ok(c)) return c
  }
  return to.map(Math.round)
}

/* -------------------------------------------------------------------- roles */

const inkReads = (s) => Math.min(contrast(INK, s), contrast(INK, over(INK, WASH, s)), contrast(INK, over(INK, WASH_2, s))) >= TEXT
const whiteReads = (s) => contrast(WHITE, s) >= TEXT

// How far a colour moved: its furthest channel.
const shift = (a, b) => Math.max(...a.map((c, i) => Math.abs(c - b[i])))

// The solid as drawn, and the words on it. A colour neither ink nor white
// reads on moves the shorter way: darker until white reads, or lighter
// until ink does (darker on a tie).
function solidOf(picked) {
  if (inkReads(picked)) return { solid: picked, on: INK, nudged: false }
  if (whiteReads(picked)) return { solid: picked, on: WHITE, nudged: false }
  const darker = toward(picked, INK, whiteReads, { start: 0.02 })
  const lighter = toward(picked, WHITE, inkReads, { start: 0.02 })
  return shift(lighter, picked) < shift(darker, picked) ? { solid: lighter, on: INK, nudged: true } : { solid: darker, on: WHITE, nudged: true }
}

// Rule 6: the solid a theme draws. One too near that theme's page moves
// away from it (darker in light, lighter in dark) until it shows, and the
// words on it are read again for the shade it lands on.
function shownSolid(picked, on, theme) {
  const t = THEMES[theme]
  const shows = (c) => [t.page, t.surface, t.canvas].every((bg) => contrast(c, bg) >= SOLID_SHOWS[theme] || shift(c, bg) >= SOLID_HUE)
  if (shows(picked)) return { solid: picked, on, held: false }
  const moved = solidOf(toward(picked, theme === 'light' ? INK : WHITE, shows, { start: 0.01, step: 0.01 }))
  return { solid: moved.solid, on: moved.on, held: true }
}

// The roles worked out from the solid alone (the same in both themes for a
// colour both draw as picked).
function shared(solid, on) {
  const dark = on === WHITE // white words: a dark solid
  // A hint on the solid: the words, a touch toward the solid.
  const dim = dark
    ? [0.06, 0.03, 0].map((t) => mix(WHITE, solid, t)).find((c) => contrast(c, solid) >= TEXT)
    : [0.15, 0.08, 0].map((t) => mix(INK, solid, t)).find((c) => contrast(c, solid) >= TEXT)
  // An outline button on the solid: the words at an alpha that still shows (3:1).
  let alpha = dark ? 0.7 : 0.6
  while (alpha < 1 && contrast(over(on, alpha, solid), solid) < UI) alpha += 0.05
  const light = THEMES.light
  const darkT = THEMES.dark
  // The check-in's page is dark in both themes, and not the same dark.
  const dot = toward(solid, WHITE, (c) => contrast(c, light.checkinChip) >= UI && contrast(c, darkT.checkinChip) >= UI, { start: 0.15, step: 0.05 })
  const bright = toward(solid, WHITE, (c) => contrast(c, light.checkinPage) >= UI && contrast(c, darkT.checkinPage) >= UI, { start: 0.45, step: 0.05 })
  return {
    solid: toHex(solid),
    'on-solid': toHex(on),
    'on-solid-dim': toHex(dim || on),
    'on-solid-line': rgba(on, Math.min(1, alpha)),
    // The unselected answer on a card: the dark wash under white words, white glass under ink ones.
    glass: dark ? rgba(INK, WASH) : rgba(WHITE, 0.3),
    dot: toHex(dot),
    bright: toHex(bright),
  }
}

function lightRoles(solid, held = false) {
  const t = THEMES.light
  const readsOn = (bg) => (c) => contrast(c, bg) >= TEXT
  const pale = toward(solid, t.page, (c) => [t.ink, t.ink2, t.dim].every((x) => contrast(x, c) >= TEXT), { start: 0.84 })
  // A near-white colour's tint would be the page itself: a shade darker, so its tile shows.
  const tint = contrast(pale, t.page) >= TINT_SHOWS.light ? pale : toward(pale, INK, (c) => contrast(c, t.page) >= TINT_SHOWS.light, { start: 0.01, step: 0.01 })
  const ink = toward(solid, INK, (c) => contrast(c, tint) >= (held ? HELD_WORDS : LABEL_TEXT))
  const mark = toward(solid, INK, (c) => [tint, t.page, t.surface, t.canvas].every((bg) => contrast(c, bg) >= UI))
  const shows = [t.page, t.surface, t.canvas].every((bg) => contrast(solid, bg) >= UI)
  // A pale solid: a darker ring of its own hue (the mustard outline). A
  // near-black one: a faint light ring, for its card on the check-in's page.
  const ring = shows
    ? contrast(solid, t.checkinPage) < 1.3
      ? rgba(WHITE, DARK_RING)
      : 'transparent'
    : toHex(toward(solid, INK, (c) => [t.page, t.surface, t.canvas].every((bg) => contrast(c, bg) >= UI), { start: 0.1 }))
  return {
    'on-white': toHex(readsOn(WHITE)(ink) ? ink : INK),
    tint: toHex(tint),
    ink: toHex(ink),
    'ink-deep': toHex(mix(ink, INK, 0.4)),
    mark: toHex(mark),
    soft: toHex(mix(solid, t.page, 0.68)),
    mid: toHex(mix(solid, t.page, 0.5)),
    ring,
  }
}

function darkRoles(solid, held = false) {
  const t = THEMES.dark
  const deep = toward(solid, t.page, (c) => [t.ink, t.ink2, t.dim].every((x) => contrast(x, c) >= TEXT), { start: 0.8 })
  // A near-black colour's tint would be the page itself: a shade lighter, so its tile shows.
  const tint = contrast(deep, t.page) >= TINT_SHOWS.dark ? deep : toward(deep, WHITE, (c) => contrast(c, t.page) >= TINT_SHOWS.dark, { start: 0.01, step: 0.01 })
  const ink = toward(solid, WHITE, (c) => contrast(c, tint) >= (held ? HELD_WORDS : LABEL_TEXT), { start: 0.5 })
  const mark = toward(solid, WHITE, (c) => [tint, t.page, t.surface, t.canvas].every((bg) => contrast(c, bg) >= UI))
  // Every solid wears the white inner ring in dark; one that still doesn't
  // show against the page wears it stronger.
  const shows = (a) => [t.page, t.surface, t.canvas].every((bg) => Math.max(contrast(solid, bg), contrast(over(WHITE, a, solid), bg)) >= UI)
  let alpha = DARK_RING
  while (alpha < 1 && !shows(alpha)) alpha += 0.04
  return {
    tint: toHex(tint),
    ink: toHex(ink),
    'ink-deep': toHex(mix(ink, WHITE, 0.45)),
    mark: toHex(mark),
    soft: toHex(mix(solid, t.page, 0.59)),
    mid: toHex(mix(solid, t.page, 0.33)),
    ring: rgba(WHITE, Math.min(1, alpha)),
  }
}

const cache = new Map()
const CACHE_MAX = 400

/**
 * The roles a custom colour paints with.
 *
 * @param {string} color  a hex colour (any form normalizeHex takes)
 * @returns {{ hex: string, solid: string, nudged: boolean, onDark: boolean,
 *   held: { light: boolean, dark: boolean },
 *   light: Record<string, string>, dark: Record<string, string> } | null}
 *   `hex` the colour as picked, `solid` as drawn where it shows, `nudged`
 *   when the two differ, `onDark` when its words are white, `held` the
 *   themes that draw it a shade off their page (rule 6: there
 *   `light.solid` or `dark.solid` is that shade); `light` and `dark` each
 *   hold every role in ROLE_NAMES as a CSS colour. null for anything but a
 *   hex.
 */
export function customRoles(color) {
  const hex = normalizeHex(color)
  if (!hex) return null
  const hit = cache.get(hex)
  if (hit) return hit
  const { solid, on, nudged } = solidOf(parse(hex))
  const inLight = shownSolid(solid, on, 'light')
  const inDark = shownSolid(solid, on, 'dark')
  const light = lightRoles(inLight.solid, inLight.held)
  const dark = darkRoles(inDark.solid, inDark.held)
  const out = {
    hex,
    solid: toHex(solid),
    nudged,
    onDark: on === WHITE,
    held: { light: inLight.held, dark: inDark.held },
    light: { ...shared(inLight.solid, inLight.on), ...light },
    dark: { ...shared(inDark.solid, inDark.on), 'on-white': light['on-white'], ...dark },
  }
  // A drag across the colour sheet's field asks for hundreds of colours, and
  // the share card takes any from a URL: keep the last few hundred, not all.
  if (cache.size >= CACHE_MAX) cache.clear()
  cache.set(hex, out)
  return out
}

/**
 * The CSS that gives `[data-label="<the hex>"]` its roles: one rule for light,
 * one under the dark theme. '' for anything but a hex. `as` addresses the
 * rules to another `data-label` value instead (the colour sheet's
 * "preview", a colour still being picked). The attribute is named twice so
 * the rule outranks tokens.css's `[data-label]` wherever its sheet loads.
 */
export function customCss(color, { as } = {}) {
  const r = customRoles(color)
  if (!r) return ''
  const decls = (roles) => ROLE_NAMES.map((n) => `--l-${n}:${roles[n]}`).join(';')
  const sel = `[data-label="${as || r.hex}"][data-label]`
  return `${sel}{${decls(r.light)}}:root[data-theme="dark"] ${sel}{${decls(r.dark)}}`
}

/* ------------------------------------------------- the colour sheet's maths */

/**
 * A hex as hue (0 to 360), saturation and value (0 to 1 each). The hue is
 * kept as a fraction: rounding it here would move a colour that is read and
 * written back.
 */
export function hexToHsv(color) {
  const hex = normalizeHex(color)
  if (!hex) return null
  const [r, g, b] = parse(hex).map((c) => c / 255)
  const max = Math.max(r, g, b)
  const d = max - Math.min(r, g, b)
  let h = 0
  if (d) {
    if (max === r) h = ((g - b) / d) % 6
    else if (max === g) h = (b - r) / d + 2
    else h = (r - g) / d + 4
    h *= 60
    if (h < 0) h += 360
  }
  return { h, s: max ? d / max : 0, v: max }
}

/** Hue, saturation and value as "#RRGGBB". */
export function hsvToHex({ h = 0, s = 0, v = 0 } = {}) {
  const hue = ((Number(h) % 360) + 360) % 360
  const sat = Math.min(1, Math.max(0, Number(s) || 0))
  const val = Math.min(1, Math.max(0, Number(v) || 0))
  const c = val * sat
  const x = c * (1 - Math.abs(((hue / 60) % 2) - 1))
  const m = val - c
  const [r, g, b] = hue < 60 ? [c, x, 0] : hue < 120 ? [x, c, 0] : hue < 180 ? [0, c, x] : hue < 240 ? [0, x, c] : hue < 300 ? [x, 0, c] : [c, 0, x]
  return toHex([r, g, b].map((k) => (k + m) * 255))
}

export default customRoles
