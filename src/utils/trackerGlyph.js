// A tracker's glyph and colour (pure): the one answer every screen draws
// (spec §5: a tracker wears the same glyph and colour on Home, the check-in
// card, the summary, the board, its page, the log sheet, check-in setup,
// groups and challenges). Plan cohesion before P6.18.
//
//   glyphNameFor(t, { kind })   the glyph a tracker wears: a name in src/ui/icons.jsx's Icons
//   colorIdOf(t)                the label id it paints with (data-label): its colour, or 'grey'
//   draftAsTracker(draft)       the tracker a New tracker or settings draft (or an idea) would save as
//   challengeAsTracker(v)       the tracker a challenge's clone would be (a streak's glyph before you count it)
//   emojiParts(icon)            the code points that name an emoji, modifiers dropped
//
// The artboards draw line glyphs, never the tracker's emoji itself: the emoji
// (and the name) only pick which glyph. glyphNameFor reads, in this order,
// stopping at the first that answers:
//
//   1. its emoji (`icon`): the first emoji's own code point, ignoring
//      variation selectors (U+FE0E/U+FE0F), skin tones (U+1F3FB–U+1F3FF),
//      keycaps and tags, so 🏋️, 🏋 and 🏋🏽 are all a lift; a ZWJ sequence is
//      read part by part, so 🏃‍♀️ is a run and 🧑‍🌾 a garden;
//   2. a word in its name ("Evening jog" is a run), the glyphs tried in a
//      fixed order (run, water, mood, stretch, strength, garden, book,
//      film, meditate, weight, sleep), so "Lift weights" is a lift, not a weight;
//   2b. a workout's sport (a form with `entryMode: 'workout'`, D-28:
//      SPORT_GLYPH, the run glyph for every sport, a sport this app doesn't
//      know too), so "Pool laps" or "Erg" wears the run, not the form;
//   2c. Books or Films (D-31: utils/library.js#libraryOf), the book or the
//      film, never the plug, so "What I watched" wears the film;
//   3. how it is logged: one that logs itself from another app wears the plug
//      (as New tracker's "From another app" does, D7); else its input method
//      (toggle → yesNo, counter → count, …); else the card `kind` a caller
//      passes (the check-in's cardKindFor: yesno, amount, workout, …), which
//      only answers when the tracker itself doesn't say;
//   4. its substrate (number → amount, time → time, list → notes, dataset →
//      form, game → trophy, project → project);
//   5. 'amount'.
//
// Every answer is a name src/ui/icons.jsx exports (scripts/check-glyphs.mjs
// checks it, and that every screen gets the same answer). No React, no DOM:
// runs under plain Node.

import { substrateOf, inputMethodOf } from '../constants/kinds.js'
import { hasConnection } from './connection.js'
import { labelOf } from './labels.js'
import { isSport } from './workout.js'
import { libraryById, libraryOf } from './library.js'

/** Every glyph name this file can answer (each one is an Icons key). */
export const TRACKER_GLYPHS = [
  'run',
  'water',
  'mood',
  'stretch',
  'strength',
  'garden',
  'book',
  'meditate',
  'weight',
  'sleep',
  'trophy',
  'yesNo',
  'count',
  'amount',
  'rating',
  'time',
  'notes',
  'form',
  'project',
  'film',
  'plug',
]

/** The glyph when nothing else answers. */
export const FALLBACK_GLYPH = 'amount'

// 1. An emoji's own code point (no variation selector, no skin tone) → glyph.
const EMOJI_GROUPS = {
  run: '🏃 👟 🥾 🚴 🏊 🚶',
  water: '💧 🚰 🥤 🫗',
  mood: '🙂 😊 😀 😃 😄 😐 🙁 😔 😌 🥰 😍 🤩 😢 😞 🫠',
  stretch: '🤸 🧎 🙆',
  strength: '🏋 💪 🤾',
  garden: '🌱 🌿 🪴 🥕 🌻 🌷 🍅 🌾',
  book: '📖 📚 📕 📗 📘 📙 🔖',
  meditate: '🧘 🕯 ☮',
  weight: '⚖',
  sleep: '😴 🛌 💤 🌙',
  // Not 🎯: it is the emoji picker's first suggestion, for any goal ("Focus
  // hours"), and the trophy is the game and race glyph. Darts is a game anyway.
  trophy: '🏆 🥇 🏅 🃏 🎲 ♟ 🂡',
  project: '🔨 🛠 🏗 🧱 🪵 🪚 🔧',
  notes: '📝 ✏ 📓 📔',
  time: '⏱ ⏰ ⌛',
  film: '🎬 🎞 🍿 📽 🎥',
}
export const EMOJI_GLYPH = Object.freeze(
  Object.fromEntries(Object.entries(EMOJI_GROUPS).flatMap(([glyph, list]) => list.split(' ').map((e) => [e, glyph]))),
)

// 2. Words in the name → glyph, tried in this order. "Workouts" is a lift:
// D2c's workout form (exercise, sets, reps, weight) wears the strength glyph.
// Beds in the plural, and a flower or raised bed, are a garden's (tried
// before sleep); a bed is sleep's ("In bed by 11"), but not one you make.
// The run glyph is any way of getting about on your own steam, as its
// emoji are (🚴 🏊 🚶): "Cycling", "Swims", "Night walks", "Hiking", but
// not a cycle that is a sleep, a period or a moon's ("Sleep cycles" is
// sleep), nor "Walkthrough" or "Bikes sold".
export const NAME_GLYPH = Object.freeze([
  [
    /\b(run|runs|running|runner|runners|jog\w*|marathon\w*|5k|10k|walk|walks|walking|walked|walker|walkers|hike|hikes|hiked|hiker|hikers|hiking|swim|swims|swimming|swimmer|swimmers|bike ride\w*|biking)\b|(?<!\b(?:sleep|menstrual|period|moon|life|spin|wash)\s)\bcycl(?:e|es|ed|ing|ist|ists)\b(?!\s+(?:track\w*|length\w*|day\w*|phase\w*|sync\w*))/i,
    'run',
  ],
  [/\b(water|hydrat\w*|drink\w*)\b/i, 'water'],
  [/\b(mood\w*|feel\w*|happiness)\b/i, 'mood'],
  [/\b(stretch\w*|yoga|mobility)\b/i, 'stretch'],
  [/\b(strength|lift\w*|gym|workouts?|weights|training|squat\w*)\b/i, 'strength'],
  [/\b(garden\w*|plant\w*|allotment\w*|beds|(?:flower|raised|seed|veg\w*) bed)\b/i, 'garden'],
  [/\b(read\w*|book\w*)\b/i, 'book'],
  [/\b(films?|movies?|cinema)\b/i, 'film'],
  [/\b(meditat\w*|mindful\w*|breath\w*)\b/i, 'meditate'],
  [/\b(weight|weigh\w*)\b/i, 'weight'],
  [/\b(sleep\w*|bedtime|naps?)\b|(?<!\b(?:make|makes|making|made) (?:the|my|your|our) )\bbed\b/i, 'sleep'],
])

// 2b. A workout's sport (D-28): every one is the run glyph (getting about on
// your own steam, as the run emoji and words are), so a workout named
// without a run word or emoji ("Pool laps", "Erg") never reads as a form.
export const SPORT_GLYPH = Object.freeze({ run: 'run', ride: 'run', swim: 'run', walk: 'run', hike: 'run', row: 'run' })
const WORKOUT_GLYPH = 'run'

// 3. How it is logged: a tracker's input method, or a check-in card's kind.
export const INPUT_GLYPH = Object.freeze({
  // input methods (constants/kinds.js INPUT_METHODS; `timer` is the retired number one)
  toggle: 'yesNo',
  counter: 'count',
  value: 'amount',
  timer: 'amount',
  rating: 'rating',
  clock: 'time',
  note: 'notes',
  composer: 'notes',
  choice: 'notes',
  form: 'form',
  scorecard: 'trophy',
  // check-in card kinds (utils/checkinFlow.js#cardKindFor)
  yesno: 'yesNo',
  count: 'count',
  amount: 'amount',
  time: 'time',
  workout: 'form',
  game: 'trophy',
  project: 'project',
})

// 4. What it is.
export const SUBSTRATE_GLYPH = Object.freeze({
  number: 'amount',
  time: 'time',
  list: 'notes',
  dataset: 'form',
  game: 'trophy',
  project: 'project',
})

const own = (table, key) => (key != null && Object.prototype.hasOwnProperty.call(table, key) ? table[key] : null)

// Code points that modify an emoji rather than name one.
const isModifier = (cp) =>
  cp === 0xfe0e || // text presentation
  cp === 0xfe0f || // emoji presentation
  (cp >= 0x1f3fb && cp <= 0x1f3ff) || // skin tones
  cp === 0x20e3 || // combining keycap
  (cp >= 0xe0020 && cp <= 0xe007f) // tags (subdivision flags)
const ZWJ = 0x200d

/**
 * The parts of the first emoji in `icon`, as single code points with every
 * modifier dropped: '🏋️' → ['🏋'], '🏃🏽‍♀️' → ['🏃', '♀'], '🧑‍🌾' → ['🧑', '🌾'].
 * A second emoji (not joined by a ZWJ) ends the first. Leading spaces are skipped.
 */
export function emojiParts(icon) {
  const cps = Array.from(String(icon ?? '').trim())
  const parts = []
  let joined = false
  for (const ch of cps) {
    const cp = ch.codePointAt(0)
    if (isModifier(cp)) continue
    if (cp === ZWJ) {
      joined = true
      continue
    }
    if (parts.length && !joined) break
    parts.push(ch)
    joined = false
  }
  return parts
}

/** The glyph a tracker's emoji picks, or null. */
export function glyphForEmoji(icon) {
  for (const part of emojiParts(icon)) {
    const g = own(EMOJI_GLYPH, part)
    if (g) return g
  }
  return null
}

/** The glyph a word in a tracker's name picks, or null. */
export function glyphForName(name) {
  const text = String(name ?? '')
  if (!text.trim()) return null
  for (const [re, glyph] of NAME_GLYPH) if (re.test(text)) return glyph
  return null
}

// A workout's glyph (step 2b), or null for anything that isn't one.
function sportGlyph(tracker, v) {
  const substrate = substrateOf(tracker)
  if (v.entryMode !== 'workout' || (substrate && substrate !== 'dataset')) return null
  return own(SPORT_GLYPH, v.sport) || WORKOUT_GLYPH
}

/**
 * The glyph a tracker wears, as a name in the `Icons` set (src/ui/icons.jsx):
 * its emoji, else a word in its name, else a workout's sport, else how it
 * is logged (the plug when it logs itself, its input method, the card
 * `kind` given), else its substrate, else 'amount'. The header of this file
 * has the full order.
 *
 * @param {object|null} tracker  a tracker record ({ substrate, value: { icon, name, inputMethod, connection, entryMode, sport } })
 * @param {{ kind?: string }} [opts]  a check-in card kind (yesno, amount, count, rating, note, choice, workout, time, game, project)
 * @returns {string}
 */
export function glyphNameFor(tracker, { kind } = {}) {
  const v = tracker?.value || {}
  return (
    glyphForEmoji(v.icon) ||
    glyphForName(v.name) ||
    sportGlyph(tracker, v) ||
    libraryById(libraryOf(tracker))?.glyph ||
    (substrateOf(tracker) === 'number' && hasConnection(tracker) ? 'plug' : null) ||
    own(INPUT_GLYPH, inputMethodOf(tracker)) ||
    own(INPUT_GLYPH, kind) ||
    own(SUBSTRATE_GLYPH, substrateOf(tracker)) ||
    FALLBACK_GLYPH
  )
}

// A source no saved tracker has: it only marks a draft that will log itself.
const SOURCE_TO_PICK = 'source.to.pick'

/**
 * The tracker a draft would save as, as far as glyphNameFor reads it:
 * `{ substrate, value: { name, icon, inputMethod, connection } }`, and a
 * workout's `entryMode` and `sport` (from `draft.config`, D-28). New
 * tracker's "How it will look", its idea rows and a draft's check-in card
 * draw it, so they wear the glyph the saved tracker will, following the
 * name and the emoji as they are typed (DD4: "Run" wears the run glyph). A
 * draft that will log itself (From another app) counts as connected before
 * its source is picked: it can't be saved without one. null without a
 * substrate (no kind picked yet).
 *
 * @param {object|null} draft  a utils/trackerDraft.js draft ({ substrate, inputMethod, name, icon, connection })
 */
export function draftAsTracker(draft) {
  if (!draft?.substrate) return null
  const c = draft.connection
  const value = { name: String(draft.name ?? '') }
  if (draft.icon) value.icon = draft.icon
  if (draft.inputMethod) value.inputMethod = draft.inputMethod
  if (c) value.connection = { ...c, collection: c.collection || SOURCE_TO_PICK }
  if (draft.substrate === 'dataset' && draft.config?.entryMode === 'workout') {
    value.entryMode = 'workout'
    if (draft.config.sport) value.sport = draft.config.sport
  }
  return { substrate: draft.substrate, value }
}

/**
 * The tracker a challenge's own setup makes: what joining it by clone
 * writes (state/trackerStore.js#joinChallengeByClone: the challenge's name,
 * its icon or its template's, the template's input method, else the
 * substrate's first, and a workout template's `entryMode` and `sport`,
 * D-28), as far as glyphNameFor reads it. A streak challenge
 * wears the glyph of the tracker you count it with, and before you count it
 * (you haven't joined, it is still a draft) the one this would wear, so the
 * glyph doesn't change when you join by clone. null without a substrate.
 *
 * @param {object|null} v  a challenge record's value ({ name, substrate, icon, template })
 */
export function challengeAsTracker(v) {
  const substrate = v?.substrate
  if (!substrate) return null
  const tpl = (v.template && typeof v.template === 'object' && v.template) || {}
  const value = { name: v.name || 'Challenge' }
  const icon = v.icon || tpl.icon
  if (icon) value.icon = icon
  if (substrate !== 'project') value.inputMethod = tpl.inputMethod || (substrate === 'dataset' ? 'form' : substrate === 'time' ? 'clock' : 'value')
  // As the clone gates it: a form's workout template, its sport one this app knows.
  if (substrate === 'dataset' && tpl.entryMode === 'workout') {
    value.entryMode = 'workout'
    if (isSport(tpl.sport)) value.sport = tpl.sport
  }
  return { substrate, value }
}

/**
 * The label id a tracker paints with, for `data-label` and the `color` prop
 * of the ui primitives: its colour (utils/labels.js#labelOf, which also maps
 * a legacy hex), else 'grey'. Takes a tracker record or the raw `color` field.
 */
export function colorIdOf(tracker) {
  return labelOf(tracker) || 'grey'
}
