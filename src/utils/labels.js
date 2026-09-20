// Tape labels — the track palette (MULTITRACK §A.2).
//
// A track's `color` field (a ≤32-char string on every tracker lexicon) holds
// one of six label ids. Absent, empty or unknown ⇒ grey. Colour NAMES the
// track and never its status: it paints the swatch, the marks and the clips,
// never text, never a background behind text, never chrome.
//
// The hexes themselves live in `public/theme.css` and NOWHERE else — this
// module only ever hands back a custom-property reference. Legacy values
// (GRAIN-era hexes somebody may have written into `color`) are mapped onto the
// nearest label by HUE, so each label carries the hue angle of its token
// instead of the token's literal.
//
// Pure: no imports, no DOM.

/** The six labels, in the order the Swatches picker shows them. */
export const LABELS = [
  { id: 'brick', name: 'Brick', hue: 10 }, // #A5432F
  { id: 'slate', name: 'Slate', hue: 212 }, // #3E6CA0
  { id: 'mustard', name: 'Mustard', hue: 46 }, // #C9A227
  { id: 'moss', name: 'Moss', hue: 78 }, // #6F8A2F
  { id: 'plum', name: 'Plum', hue: 313 }, // #7D3F70
  { id: 'kraft', name: 'Kraft', hue: 35 }, // #B8843A
]

export const LABEL_IDS = LABELS.map((l) => l.id)

/**
 * Category tints inside a time track: opacities of the track's label, in
 * category order (§A.2). Beyond the sixth category the faintest tint repeats —
 * a seventh bucket is still a bucket, and colour is never the only cue.
 */
export const TINTS = [1, 0.7, 0.45, 0.3, 0.2, 0.15]

function hexToHsl(hex) {
  const s = String(hex).trim().replace(/^#/, '')
  const full = s.length === 3 ? s.split('').map((c) => c + c).join('') : s
  if (!/^[0-9a-fA-F]{6}$/.test(full)) return null
  const r = parseInt(full.slice(0, 2), 16) / 255
  const g = parseInt(full.slice(2, 4), 16) / 255
  const b = parseInt(full.slice(4, 6), 16) / 255
  const max = Math.max(r, g, b)
  const min = Math.min(r, g, b)
  const d = max - min
  const l = (max + min) / 2
  if (!d) return { h: 0, s: 0, l }
  let h
  if (max === r) h = ((g - b) / d) % 6
  else if (max === g) h = (b - r) / d + 2
  else h = (r - g) / d + 4
  h *= 60
  if (h < 0) h += 360
  return { h, s: d / (1 - Math.abs(2 * l - 1) || 1), l }
}

/**
 * The label id a tracker wears, or `null` for "no label" (grey).
 * Accepts an id, or a legacy hex mapped to the nearest label by hue. A hex
 * with almost no saturation, or a near-black / near-white one, reads as grey.
 *
 * @param {object|string} tracker a tracker ({ value: { color } }) or the raw field
 * @returns {string|null}
 */
export function labelOf(tracker) {
  const raw = typeof tracker === 'string' ? tracker : tracker?.value?.color
  if (raw == null) return null
  const v = String(raw).trim()
  if (!v) return null
  const id = v.toLowerCase()
  if (LABEL_IDS.includes(id)) return id
  if (id === 'grey' || id === 'gray' || id === 'none') return null
  const hsl = hexToHsl(v)
  if (!hsl) return null
  if (hsl.s < 0.12 || hsl.l < 0.08 || hsl.l > 0.94) return null
  let best = null
  let bestD = Infinity
  for (const l of LABELS) {
    const raw2 = Math.abs(hsl.h - l.hue)
    const d = Math.min(raw2, 360 - raw2)
    if (d < bestD) {
      bestD = d
      best = l.id
    }
  }
  return best
}

/**
 * The CSS custom-property reference for a label id — never a literal.
 * `labelVar(null)` ⇒ the grey token, so a call site never has to branch.
 */
export function labelVar(id) {
  return `var(--label-${id && LABEL_IDS.includes(id) ? id : 'grey'})`
}

/** §A.2 spells this one `labelHex`; it returns the same variable reference. */
export const labelHex = labelVar

/** The display name of a label id ("Brick"); "None" for grey. */
export function labelName(id) {
  return LABELS.find((l) => l.id === id)?.name || 'None'
}

/**
 * The opacity a time track's Nth category is drawn at (§A.2).
 * @param {string|null} label the track's label id (kept in the signature so a
 *   future per-label ramp has somewhere to live; the ramp is label-independent)
 * @param {number} categoryIndex 0-based category order
 */
export function tintFor(label, categoryIndex) {
  const i = Number(categoryIndex)
  if (!Number.isFinite(i) || i <= 0) return TINTS[0]
  return TINTS[Math.min(Math.floor(i), TINTS.length - 1)]
}

export default labelOf
