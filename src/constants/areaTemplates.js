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
// that comes from no persona (P8.7: Running, Cycling) carries
// `persona: null` and goes in EXTRA, after the persona ones.
//
// `blurb` is the template's own: what a picker prints under the name, so it
// says what the area holds without the name's words (spec §7: never restate
// the row; "Training" over "Workouts, runs and recovery", not over
// "Training, runs and recovery"). Plain words: no "&", no em dash. A
// persona's blurb (written to sit under a person) and a preset's are never
// drawn here.
//
// No React, no store: scripts/check-areas.mjs covers it.

import { PERSONAS } from './onboardingPresets.js'

// An area's name and blurb for each persona: what it holds.
const AREAS = Object.freeze({
  athlete: { name: 'Training', blurb: 'Workouts, runs and recovery' },
  writer: { name: 'Writing', blurb: 'Daily words and drafts' },
  artist: { name: 'Art', blurb: 'Practice and finished work' },
  engineer: { name: 'Engineering', blurb: 'Shipping and deep work' },
  parent: { name: 'Family', blurb: 'Bedtime stories, dinners and outings' },
  student: { name: 'Study', blurb: 'Sessions, books and a term paper' },
  gardener: { name: 'Garden', blurb: 'Beds, seedlings and harvest' },
  farmer: { name: 'Farm', blurb: 'Land, animals and seasons' },
  cook: { name: 'Kitchen', blurb: 'Home cooking and putting food up' },
  musician: { name: 'Music', blurb: 'Practice and recording' },
  reader: { name: 'Reading', blurb: 'Books, pages and progress' },
  cinephile: { name: 'Film and TV', blurb: 'Watch logs, ratings and a yearly goal' },
  musiclover: { name: 'Listening', blurb: 'Songs, new artists and albums' },
  taster: { name: 'Tasting', blurb: 'Wine and coffee notes' },
  gamer: { name: 'Games', blurb: 'Play, scores and backlog' },
})

// Templates from no persona, appended after the persona ones:
// { id, name, blurb, presetIds, persona: null }. P8.7 (D-28): Running and
// Cycling, each a workout (constants/onboardingPresets.js workout-run,
// workout-ride) with what goes beside it: resting heart rate and sleep for
// recovery, and a race plan or the bike's upkeep.
const EXTRA = [
  { id: 'running', name: 'Running', blurb: 'Distance, recovery and race day', presetIds: ['workout-run', 'athlete-rhr', 'gen-sleep', 'athlete-race'] },
  { id: 'cycling', name: 'Cycling', blurb: 'Rides, recovery and bike upkeep', presetIds: ['workout-ride', 'athlete-rhr', 'gen-sleep', 'cycling-maintenance'] },
]

const freeze = (t) => Object.freeze({ ...t, presetIds: Object.freeze([...t.presetIds]) })

export const AREA_TEMPLATES = Object.freeze([
  ...PERSONAS.filter((p) => AREAS[p.id]).map((p) =>
    freeze({ id: p.id, name: AREAS[p.id].name, blurb: AREAS[p.id].blurb, presetIds: p.presetIds, persona: p.id }),
  ),
  ...EXTRA.map((t) => freeze({ ...t, persona: null })),
])

/** The template with this id, or null. */
export function getAreaTemplate(id) {
  return AREA_TEMPLATES.find((t) => t.id === id) || null
}
