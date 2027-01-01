// First run's ideas (pure; plan P6.2, artboard D0a; the catalogue behind them
// D-60): what a new person can pick to start tracking, in plain words.
//
// Two layers, both made of the catalogue's presets
// (constants/onboardingPresets.js):
//   IDEAS         the chips the step opens on, in D0a's spirit: everyday
//                 things anyone tracks, one of nearly every kind of tracker
//                 between them. Each is a catalogue preset under the chip's
//                 own name, with the question its check-in asks. Whether one
//                 is about health, so nobody can see it until you say who
//                 (D-35), goes by its name and unit: utils/healthData.js.
//   ideaGroups()  "More ideas": the catalogue's groups (Fitness, Health and
//                 body, …), each with all of its presets as ideas. A preset
//                 a chip above stands for is that same idea, so picking it in
//                 either place is one pick.
//
//   findIdea()    the idea typed words already name ("water" is the Water chip)
//
// An idea is { id, label, note, preset, presetId?, prompt?, slot, asked }:
//   id         'idea:<key>' (IDEAS), 'preset:<preset id>' (the catalogue),
//              'custom:<words>' (typed under "Something else?") or
//              'app:<key>' (suggested from another app's records, D-45:
//              utils/appSuggestions.js, which makes those)
//   label      the chip's words, and the tracker's name
//   note       what it will be, under the name on its chip ("8 a day",
//              "24 a year", "a clock", "counts itself": utils/presetNotes.js);
//              a getter, since a measure's words are its reader's ("500 km a
//              year", "310 mi a year")
//   preset     what draftFromPreset() takes (REAL figures), its emoji (`icon`,
//              D-37) included; a typed idea has none, and firstRun.js's
//              seedItemsFor gives it the one its words point at
//   presetId   the catalogue preset it is (utils/areas.js#presetIdOfIdea)
//   prompt     the question a check-in asks (D-1), or none (questionFor words one)
//   slot       'morning' | 'evening': which check-in it joins when both are on
//   asked      false when a check-in can't ask it (it counts itself, or a
//              project), so it stays on Trackers
//
// An idea that measures (Running, Weight, Strength training's weight) names
// its `dimension` and its figures in the metric `unit`, as the catalogue does
// (constants/onboardingPresets.js): its owner gets their own unit, its labels
// stay as written (D-24, D-25).
//
// No React, no store: scripts/check-welcome.mjs covers it.

import { PERSONAS, PRESETS } from '../constants/onboardingPresets.js'
import { presetNote } from './presetNotes.js'

// The chips, in order: the catalogue preset each stands for, and what the
// chip changes of it (its name and emoji, its colour, the question asked).
const TOP = [
  { key: 'running', presetId: 'fit-run', color: 'brick' },
  { key: 'water', presetId: 'gen-water', prompt: 'How many glasses of water today?', color: 'slate' },
  { key: 'mood', presetId: 'gen-mood', prompt: 'How was today, overall?', color: 'plum' },
  { key: 'books', presetId: 'reader-books', color: 'mustard' },
  { key: 'sleep', presetId: 'gen-sleep', prompt: 'How long did you sleep?', color: 'slate' },
  { key: 'meditation', presetId: 'gen-meditate', prompt: 'Did you meditate today?', slot: 'morning', color: 'moss' },
  { key: 'strength', presetId: 'athlete-strength', label: 'Strength training', prompt: 'Did you train today?', color: 'kraft' },
  { key: 'steps', presetId: 'gen-steps', prompt: 'How many steps today?', color: 'brick' },
  { key: 'weight', presetId: 'health-weight', prompt: 'What did you weigh this morning?', color: 'moss' },
  { key: 'journal', presetId: 'mind-journal', prompt: 'Anything to write down today?', color: 'kraft' },
  { key: 'reading', presetId: 'reader-timer', label: 'Reading', icon: '📖', prompt: 'How long did you read today?', color: 'mustard' },
  { key: 'films', presetId: 'film-count', color: 'plum' },
  { key: 'guitar', presetId: 'musician-timer', label: 'Guitar practice', icon: '🎸', prompt: 'How long did you play today?', color: 'plum' },
  { key: 'coffee', presetId: 'coffee-cups', prompt: 'How many cups of coffee today?', color: 'kraft' },
  { key: 'bluesky', presetId: 'online-posts', color: 'slate' },
]

// An idea over a preset: its note is worked out when it is read, in the
// reader's units.
function ideaOf(id, preset, extra = {}) {
  return Object.defineProperty({ id, label: preset.name, preset, slot: preset.slot === 'morning' ? 'morning' : 'evening', asked: asked(preset), ...extra }, 'note', {
    enumerable: true,
    get: () => presetNote(preset),
  })
}

/** The chips first run opens on, in order. */
export const IDEAS = TOP.map((x) => {
  const base = PRESETS[x.presetId]
  const preset = { ...base, name: x.label || base.name, icon: x.icon || base.icon, color: x.color || base.color }
  return ideaOf(`idea:${x.key}`, preset, { key: x.key, presetId: x.presetId, ...(x.prompt ? { prompt: x.prompt } : {}), ...(x.slot ? { slot: x.slot } : {}) })
})

// The catalogue presets a chip stands for: in "More ideas" each is its chip's
// idea, so the same thing is never two picks.
const TOP_BY_PRESET = new Map(IDEAS.map((i) => [i.presetId, i]))

/** Can a check-in ask it (canAsk's rule, plus: a project's steps are its own page's job)? */
function asked(preset) {
  if (!preset) return false
  if (preset.connection) return false
  return preset.substrate !== 'project'
}

function presetIdea(p) {
  return TOP_BY_PRESET.get(p.id) || ideaOf(`preset:${p.id}`, p, { presetId: p.id })
}

let groups = null

/**
 * "More ideas": `[{ id, label, emoji, ideas }]`, one group per group of the
 * catalogue, in its order, each with all of its presets as ideas, in its
 * order. A preset two groups name is the same idea in both, and one a chip
 * stands for is the chip's.
 */
export function ideaGroups() {
  if (groups) return groups
  const made = new Map()
  const out = []
  for (const persona of PERSONAS) {
    const ideas = []
    for (const pid of persona.presetIds) {
      if (!PRESETS[pid]) continue
      if (!made.has(pid)) made.set(pid, presetIdea(PRESETS[pid]))
      ideas.push(made.get(pid))
    }
    if (ideas.length) out.push({ id: persona.id, label: persona.label, emoji: persona.emoji, ideas })
  }
  groups = out
  return out
}

/** How many of a group's ideas are picked (`picked`: idea ids). */
export function pickedCount(group, picked) {
  const ids = new Set(picked || [])
  return (group?.ideas || []).filter((i) => ids.has(i.id)).length
}

/** Typed words → a name: trimmed, single spaces, the first letter capitalised, at most 64 characters. */
export function customName(text) {
  const t = Array.from(String(text || '').trim().replace(/\s+/g, ' ')).slice(0, 64).join('')
  return t ? t[0].toUpperCase() + t.slice(1) : ''
}

/**
 * "Something else? Type it": a yes or no a day under the typed name (the one
 * shape that fits anything; its page changes it before the first log), or
 * null for nothing typed.
 */
export function customIdea(text) {
  const label = customName(text)
  if (!label) return null
  return {
    id: `custom:${label.toLowerCase()}`,
    label,
    slot: 'evening',
    custom: true,
    asked: true,
    preset: { substrate: 'number', inputMethod: 'toggle', name: label },
  }
}

/**
 * The idea already on the page that typed words name ("water", " Water "
 * find the Water chip), from an ideaIndex() map; null when none does. So
 * "Something else?" presses the chip instead of adding a second Water.
 */
export function findIdea(text, index) {
  const key = customName(text).toLowerCase()
  if (!key || !index) return null
  for (const i of index.values()) if (String(i?.label || '').trim().replace(/\s+/g, ' ').toLowerCase() === key) return i
  return null
}

/**
 * Every idea first run knows, by id: what the account's other apps suggest
 * (`lead`, utils/appSuggestions.js: first, so typed words that name one find
 * it rather than a preset of the same name), IDEAS, the catalogue, then the
 * typed ones (`extra`).
 */
export function ideaIndex(extra = [], lead = []) {
  const map = new Map()
  for (const i of lead || []) if (i && !map.has(i.id)) map.set(i.id, i)
  for (const i of IDEAS) map.set(i.id, i)
  for (const g of ideaGroups()) for (const i of g.ideas) if (!map.has(i.id)) map.set(i.id, i)
  for (const i of extra || []) if (i && !map.has(i.id)) map.set(i.id, i)
  return map
}
