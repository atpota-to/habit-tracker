// Tracker colours: the six labels and any colour (spec §3.3, D-37).
//
// A tracker's `color` field (a ≤32-char string on every tracker lexicon)
// holds one of six label ids, or a hex colour of the owner's own choosing.
// Absent, empty or unknown ⇒ grey (no colour). The UI never turns either
// into paint itself: it sets `data-label="<id or hex>"` and CSS maps that to
// the --l-* roles (architecture rule 3): src/ui/tokens.css for the six, and
// for a hex a rule utils/labelStyles.js writes once per colour, with the
// roles utils/customColor.js derives.
//
// `labelOf` is where every colour is read, so it is also where a hex's rule
// is asked for (ensureLabelStyle: one Set lookup, and nothing at all outside
// a browser), before anything can draw with it.

import { normalizeHex } from './customColor.js'
import { ensureLabelStyle } from './labelStyles.js'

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

/**
 * The colour a tracker wears: a label id, a hex colour ("#RRGGBB", upper
 * case), or `null` for none (grey).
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
  if (!v.startsWith('#')) return null
  const hex = normalizeHex(v)
  if (hex) ensureLabelStyle(hex)
  return hex
}

/** True for a colour that is a hex of the owner's own, not one of the six. */
export function isCustomLabel(id) {
  return typeof id === 'string' && id.startsWith('#')
}

/** The words for a colour: a label's name ("Brick"), a hex as it is, "None" for grey. */
export function labelName(id) {
  if (isCustomLabel(id)) return id
  return LABELS.find((l) => l.id === id)?.name || 'None'
}

export default labelOf
