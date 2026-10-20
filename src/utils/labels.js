// Tracker labels: the palette a tracker's colour comes from (spec §3.3).
//
// A tracker's `color` field (a ≤32-char string on every tracker lexicon)
// holds one of six label ids. Absent, empty or unknown ⇒ grey (no label).
// The UI never turns an id into a colour itself: it sets `data-label="<id>"`
// and src/ui/tokens.css maps that to the --l-* roles (architecture rule 3).
// Older values (hexes somebody may have written into `color`) are mapped onto
// the nearest label by HUE, so each label carries the hue angle of the colour
// it once stood for instead of a literal.
//
// Pure: no imports, no DOM.

/** The six labels, in the order the Swatches picker shows them. */
export const LABELS = [
  { id: 'brick', name: 'Brick', hue: 10 },
  { id: 'slate', name: 'Slate', hue: 212 },
  { id: 'mustard', name: 'Mustard', hue: 46 },
  { id: 'moss', name: 'Moss', hue: 78 },
  { id: 'plum', name: 'Plum', hue: 313 },
  { id: 'kraft', name: 'Kraft', hue: 35 },
]

export const LABEL_IDS = LABELS.map((l) => l.id)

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

/** The display name of a label id ("Brick"); "None" for grey. */
export function labelName(id) {
  return LABELS.find((l) => l.id === id)?.name || 'None'
}

export default labelOf
