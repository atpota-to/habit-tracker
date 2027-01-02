// Area templates (D-27, P8.4): a whole area at once, its trackers and their
// order. Each is named for what it holds (Training, Writing), never for a
// person: the catalogue's groups (constants/onboardingPresets.js PERSONAS)
// become templates one for one, in their order, keeping each group's presets
// in the group's order (the area's member order). Essentials is a starter
// set, not a what, so it makes no template.
//
//   AREA_TEMPLATES   [{ id, name, blurb, presetIds, starter, persona }], frozen
//   getAreaTemplate  a template by id, or null
//
// `starter` (D-60) is how many of `presetIds`, from the first, New area ticks
// to begin with: a group holds up to ten ideas, which is every tracker an
// account may have without supporting the app (D-43), so a template starts
// with three or four and offers the rest unticked (utils/areas.js#templateDraft).
//
// `persona` is the group a template came from (its id), so first run can
// keep to those templates (utils/areas.js#firstRunAreas); a template
// that comes from no group (P8.7: Running, Cycling) carries
// `persona: null` and goes in EXTRA, after the others, all of it ticked.
//
// `blurb` is the template's own: what a picker prints under the name, so it
// says what the area holds without the name's words (spec §7: never restate
// the row; "Training" over "Runs, rides and strength work", not over
// "Training, runs and recovery"). Plain words: no "&", no em dash. A
// group's blurb and a preset's are never drawn here.
//
// No React, no store: scripts/check-areas.mjs covers it.

import { PERSONAS } from './onboardingPresets.js'

// An area's name and blurb for each group: what it holds.
const AREAS = Object.freeze({
  athlete: { name: 'Training', blurb: 'Runs, rides and strength work' },
  health: { name: 'Health', blurb: 'Sleep, water, weight and how you feel' },
  care: { name: 'Personal care', blurb: 'Teeth, skin, hair and nails' },
  mind: { name: 'Mind', blurb: 'Mood, meditation and a journal' },
  reader: { name: 'Reading', blurb: 'Books, pages and time spent' },
  cinephile: { name: 'Film and TV', blurb: 'What you watch, and trips to the cinema' },
  musiclover: { name: 'Listening', blurb: 'Songs, new artists and albums' },
  writer: { name: 'Writing', blurb: 'Daily words, hours and drafts' },
  artist: { name: 'Art', blurb: 'Practice and finished work' },
  musician: { name: 'Music', blurb: 'Practice, songs and shows' },
  student: { name: 'Study', blurb: 'Sessions, languages and courses' },
  engineer: { name: 'Work', blurb: 'Focus time and what shipped' },
  money: { name: 'Money', blurb: 'Spending, saving and what renews' },
  home: { name: 'Home', blurb: 'Chores, plants and upkeep' },
  parent: { name: 'Family', blurb: 'Bedtime stories, dinners and keeping in touch' },
  gardener: { name: 'Garden', blurb: 'Beds, seedlings and harvest' },
  farmer: { name: 'Farm', blurb: 'Land, animals and seasons' },
  cook: { name: 'Kitchen', blurb: 'Home cooking and the food bill' },
  taster: { name: 'Tasting', blurb: 'Coffee, wine and eating out' },
  outdoors: { name: 'Outdoors', blurb: 'Hikes, nights under canvas and trips' },
  pets: { name: 'Pets', blurb: 'Walks, meals and the vet' },
  gamer: { name: 'Games', blurb: 'Scorecards, play time and a backlog' },
  online: { name: 'Online', blurb: 'Posts, likes and plays that count themselves' },
  less: { name: 'Cutting back', blurb: 'Limits, and days without' },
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
    freeze({ id: p.id, name: AREAS[p.id].name, blurb: AREAS[p.id].blurb, presetIds: p.presetIds, starter: Math.min(p.starter || p.presetIds.length, p.presetIds.length), persona: p.id }),
  ),
  ...EXTRA.map((t) => freeze({ ...t, starter: t.presetIds.length, persona: null })),
])

/** The template with this id, or null. */
export function getAreaTemplate(id) {
  return AREA_TEMPLATES.find((t) => t.id === id) || null
}
