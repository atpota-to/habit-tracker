// First run's ideas (pure; plan P6.2, artboard D0a): what a new person can
// pick to start tracking, in plain words.
//
// Two layers:
//   IDEAS         D0a's chips, in its order: everyday things anyone tracks,
//                 each a ready tracker (a preset in the shape of
//                 constants/onboardingPresets.js, plus the check-in question
//                 and which check-in asks it). Whether one is about health,
//                 so nobody can see it until you say who (D-35), goes by its
//                 name and unit: utils/healthData.js.
//   ideaGroups()  "More ideas": the persona catalogue of
//                 constants/onboardingPresets.js (Athlete, Writer, …), each
//                 group's presets as ideas, minus the ones IDEAS already
//                 covers (Water, Sleep, Mood, Meditation, Steps, Coffee).
//
//   findIdea()    the idea typed words already name ("water" is the Water chip)
//
// An idea is { id, label, note?, preset, prompt?, slot, asked }:
//   id         'idea:<key>' (IDEAS), 'preset:<preset id>' (the catalogue),
//              'custom:<words>' (typed under "Something else?") or
//              'app:<key>' (suggested from another app's records, D-45:
//              utils/appSuggestions.js, which makes those)
//   label      the chip's words, and the tracker's name
//   note       a short second word on the chip ("counts itself")
//   preset     what draftFromPreset() takes (REAL figures), its emoji (`icon`,
//              D-37) included; a typed idea has none, and firstRun.js's
//              seedItemsFor gives it the one its words point at
//   prompt     the question a check-in asks (D-1), or none (questionFor words one)
//   slot       'morning' | 'evening': which check-in it joins when both are on
//   asked      false when a check-in can't ask it (it counts itself, or a
//              project), so it stays on Trackers
//
// An idea that measures (Running, Weight, Workouts' weight) names its
// `dimension` and its figures in the metric `unit`, as the catalogue does
// (constants/onboardingPresets.js): its owner gets their own unit, its labels
// stay as written (D-24, D-25).
//
// No React, no store: scripts/check-welcome.mjs covers it.

import { PERSONAS, PRESETS } from '../constants/onboardingPresets.js'

const RATING_WORDS = ['Awful', 'Low', 'Okay', 'Good', 'Great']

/** D0a's ideas, in the artboard's order. */
export const IDEAS = [
  {
    key: 'running',
    label: 'Running',
    prompt: 'How far did you run?',
    slot: 'evening',
    preset: {
      substrate: 'number',
      inputMethod: 'value',
      name: 'Running',
      icon: '🏃',
      dimension: 'distance',
      unit: 'km',
      color: 'brick',
      presets: [
        { id: 'easy', label: '5 km', value: 5, op: 'set' },
        { id: 'long', label: '10 km', value: 10, op: 'set' },
      ],
    },
  },
  {
    key: 'water',
    label: 'Water',
    prompt: 'How many glasses of water today?',
    slot: 'evening',
    preset: { ...PRESETS['gen-water'], name: 'Water', color: 'slate' },
  },
  {
    key: 'mood',
    label: 'Mood',
    prompt: 'How was today, overall?',
    slot: 'evening',
    preset: { substrate: 'number', inputMethod: 'rating', name: 'Mood', icon: '🙂', color: 'plum', rating: { min: 1, max: 5, labels: RATING_WORDS } },
  },
  {
    key: 'reading',
    label: 'Reading',
    prompt: 'How long did you read today?',
    slot: 'evening',
    preset: { substrate: 'time', name: 'Reading', icon: '📖', color: 'mustard', categories: ['Fiction', 'Non-fiction'] },
  },
  {
    key: 'sleep',
    label: 'Sleep',
    prompt: 'How long did you sleep?',
    slot: 'morning',
    preset: { ...PRESETS['gen-sleep'], name: 'Sleep', color: 'slate' },
  },
  {
    key: 'meditation',
    label: 'Meditation',
    prompt: 'Did you meditate today?',
    slot: 'morning',
    preset: { ...PRESETS['gen-meditate'], name: 'Meditation', color: 'moss' },
  },
  {
    key: 'workouts',
    label: 'Workouts',
    prompt: 'Did you train today?',
    slot: 'evening',
    preset: {
      substrate: 'dataset',
      name: 'Workouts',
      icon: '🏋️',
      color: 'kraft',
      fields: [
        { key: 'exercise', label: 'Exercise', type: 'text', required: true },
        { key: 'sets', label: 'Sets', type: 'number', scale: 0 },
        { key: 'reps', label: 'Reps', type: 'number', scale: 0 },
        { key: 'weight', label: 'Weight', type: 'number', dimension: 'mass', unit: 'kg' },
      ],
      rollups: [{ key: 'volume', label: 'Volume', expr: 'sets * reps * weight', dimension: 'mass' }],
    },
  },
  {
    key: 'steps',
    label: 'Steps',
    prompt: 'How many steps today?',
    slot: 'evening',
    preset: { ...PRESETS['gen-steps'], name: 'Steps', color: 'brick' },
  },
  {
    key: 'weight',
    label: 'Weight',
    prompt: 'What did you weigh this morning?',
    slot: 'morning',
    preset: { substrate: 'number', inputMethod: 'value', name: 'Weight', icon: '⚖️', dimension: 'mass', unit: 'kg' },
  },
  {
    key: 'journal',
    label: 'Journal',
    prompt: 'Anything to write down today?',
    slot: 'evening',
    preset: { substrate: 'list', inputMethod: 'composer', name: 'Journal', icon: '📓', color: 'kraft' },
  },
  {
    key: 'stretching',
    label: 'Stretching',
    prompt: 'Did you stretch today?',
    slot: 'evening',
    preset: { substrate: 'number', inputMethod: 'toggle', name: 'Stretching', icon: '🤸', color: 'moss', goal: { type: 'streak', frequency: 'daily' } },
  },
  {
    key: 'gardening',
    label: 'Gardening',
    prompt: 'Anything from the garden today?',
    slot: 'evening',
    preset: { substrate: 'list', inputMethod: 'note', name: 'Gardening', icon: '🌱', color: 'moss' },
  },
  {
    key: 'guitar',
    label: 'Guitar practice',
    prompt: 'How long did you play today?',
    slot: 'evening',
    preset: { substrate: 'time', name: 'Guitar practice', icon: '🎸', color: 'plum', categories: [] },
  },
  {
    key: 'coffee',
    label: 'Coffee',
    prompt: 'How many cups of coffee today?',
    slot: 'evening',
    preset: { ...PRESETS['coffee-cups'], name: 'Coffee', color: 'kraft' },
  },
  {
    key: 'bluesky',
    label: 'Bluesky posts',
    note: 'counts itself',
    slot: 'evening',
    preset: {
      substrate: 'number',
      inputMethod: 'value',
      name: 'Bluesky posts',
      icon: '🦋',
      unit: 'posts',
      color: 'slate',
      connection: { collection: 'app.bsky.feed.post', metric: 'count' },
    },
  },
].map((x) => ({ ...x, id: `idea:${x.key}`, asked: asked(x.preset) }))

// The catalogue presets IDEAS already stands for, so "More ideas" never offers
// the same thing twice.
const COVERED = new Set(['gen-water', 'gen-sleep', 'gen-mood', 'gen-meditate', 'gen-steps', 'coffee-cups'])

/** Can a check-in ask it (canAsk's rule, plus: a project's steps are its own page's job)? */
function asked(preset) {
  if (!preset) return false
  if (preset.connection) return false
  return preset.substrate !== 'project'
}

function presetIdea(p) {
  return {
    id: `preset:${p.id}`,
    label: p.name,
    note: p.connection ? 'counts itself' : undefined,
    preset: p,
    slot: 'evening',
    asked: asked(p),
  }
}

/**
 * "More ideas": `[{ id, label, ideas }]`, one group per persona in the
 * catalogue's order, each preset once (in the first group that suggests it)
 * and none IDEAS already covers. A group left empty is dropped.
 */
export function ideaGroups() {
  const seen = new Set(COVERED)
  const out = []
  for (const persona of PERSONAS) {
    const ideas = []
    for (const pid of persona.presetIds) {
      if (seen.has(pid) || !PRESETS[pid]) continue
      seen.add(pid)
      ideas.push(presetIdea(PRESETS[pid]))
    }
    if (ideas.length) out.push({ id: persona.id, label: persona.label, ideas })
  }
  return out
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
