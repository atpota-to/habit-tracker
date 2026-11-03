// Area templates (D-27, P8.4): a whole area at once, its trackers and their
// order. Each is named for what it holds (Training, Writing), never for a
// person: first run's personas (constants/onboardingPresets.js PERSONAS)
// become templates one for one, in their order, keeping each persona's
// presets in the persona's order (the area's member order). Essentials is a
// starter set, not a what, so it makes no template.
//
//   AREA_TEMPLATES   [{ id, name, blurb, presetIds, persona }], frozen
//   getAreaTemplate  a template by id, or null
//
// `persona` is the persona a template came from (its id), so first run can
// keep to persona templates (utils/areas.js#firstRunAreas); a template
// added later that comes from no persona (P8.7: Running, Cycling) carries
// `persona: null` and goes in EXTRA, after the persona ones.
//
// `blurb` is the persona's, in plain words ("and" for "&"): what a picker may
// print under the name. A preset's own blurb is never drawn here.
//
// No React, no store: scripts/check-areas.mjs covers it.

import { PERSONAS } from './onboardingPresets.js'

// An area's name for each persona: what it holds.
const NAMES = Object.freeze({
  athlete: 'Training',
  writer: 'Writing',
  artist: 'Art',
  engineer: 'Engineering',
  parent: 'Family',
  student: 'Study',
  gardener: 'Garden',
  farmer: 'Farm',
  cook: 'Kitchen',
  musician: 'Music',
  reader: 'Reading',
  cinephile: 'Film and TV',
  musiclover: 'Listening',
  taster: 'Tasting',
  gamer: 'Games',
})

// Templates from no persona, appended after the persona ones (P8.7 adds
// Running and Cycling here): { id, name, blurb, presetIds, persona: null }.
const EXTRA = []

const plainBlurb = (s) => String(s || '').replace(/\s*&\s*/g, ' and ').trim()

const freeze = (t) => Object.freeze({ ...t, presetIds: Object.freeze([...t.presetIds]) })

export const AREA_TEMPLATES = Object.freeze([
  ...PERSONAS.filter((p) => NAMES[p.id]).map((p) =>
    freeze({ id: p.id, name: NAMES[p.id], blurb: plainBlurb(p.blurb), presetIds: p.presetIds, persona: p.id }),
  ),
  ...EXTRA.map((t) => freeze({ ...t, persona: null })),
])

/** The template with this id, or null. */
export function getAreaTemplate(id) {
  return AREA_TEMPLATES.find((t) => t.id === id) || null
}
