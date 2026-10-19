// Preset shapes: the kind of mark a preset (or a persona's suggestions)
// would draw, as one word.
//
// PURE. Salvaged from the legacy `onboarding/MiniLane.jsx#shapeOf` and
// `onboarding/PersonaGrid.jsx#personaShape` (data-map §7.1, optional) with
// their behaviour unchanged. The mark geometry itself is not salvaged: the new
// UI draws its own preview from the shape word.

import { getPreset } from '../constants/onboardingPresets.js'

/**
 * The shape a preset draws: 'bars' (an amount), 'ticks' (a count), 'yesno',
 * 'steps' (a rating), 'clips' (time), 'notes' or 'choice' (a list), 'rows' (a
 * dataset), 'game' or 'project'. Read off the preset's `substrate` and
 * `inputMethod`; no preset reads as 'bars'.
 */
export function shapeOf(preset) {
  if (!preset) return 'bars'
  const s = preset.substrate
  if (s === 'time') return 'clips'
  if (s === 'dataset') return 'rows'
  if (s === 'game') return 'game'
  if (s === 'project') return 'project'
  if (s === 'list') return preset.inputMethod === 'choice' ? 'choice' : 'notes'
  if (preset.inputMethod === 'toggle') return 'yesno'
  if (preset.inputMethod === 'counter') return 'ticks'
  if (preset.inputMethod === 'rating') return 'steps'
  return 'bars'
}

/**
 * The one shape that tells a persona apart: the first of its suggestions that
 * is not a plain yes/no habit (nearly every persona opens with one), else its
 * first, else 'bars'. `lookup(id)` resolves a preset id (default:
 * `onboardingPresets.getPreset`).
 */
export function personaShape(persona, lookup = getPreset) {
  const shapes = (persona?.presetIds || []).map((id) => shapeOf(lookup(id)))
  return shapes.find((s) => s !== 'yesno') || shapes[0] || 'bars'
}
