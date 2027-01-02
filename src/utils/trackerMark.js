// A tracker's mark, picked from its name (pure; D-77): the emoji its words
// mean and a label colour that goes with it, so nobody has to pick either.
//
//   wordMark(name)          the emoji and colour a name asks for, or null
//   colourForEmoji(emoji)   the label colour that goes with an emoji
//   suggestFor(name, limit) the emoji sheet's first row for that name
//   wornMark(draft, name)   what a New tracker draft wears: the owner's own
//                           picks, else its template's, else its name's
//   wearMark(draft, name)   the draft with that emoji and colour in it
//   pickMark(draft, patch)  the owner's own pick of either, kept from then on
//
// HOW A NAME IS READ. The words are ours (constants/trackerWords.js), never
// the emoji dataset's keywords, which are for searching: a pick made for
// someone has to be right or not be made. In order: the longest phrase in the
// name ("blood pressure"), the first word that says what it is ("Guitar
// practice"), then the first light word ("Morning", "Practice"). A name none
// of them know picks nothing, and the tracker wears its kind's stand-in.
//
// WHOSE PICK WINS. `draft.picked` holds what the owner chose by hand, and
// nothing changes it but them. A colour they never chose goes with the emoji
// worn, so choosing another emoji brings its own colour along. A template
// ('Running' with its 🏃) keeps its mark while its name is the one it came
// with (`draft.markName`), then the new name's words are asked. This is for
// making a tracker only: one that exists is never changed by its name.

import { EMOJI_COLOURS } from '../constants/emojiColours.js'
import { EMOJI_CATEGORIES } from '../constants/emojis.js'
import { LIGHT_WORDS, PICKED_COLOURS, TRACKER_WORDS } from '../constants/trackerWords.js'
import { suggestEmojis } from './emojiSearch.js'
import { libraryOf } from './library.js'
import { draftAsTracker, emojiFor, emojiOf } from './trackerGlyph.js'

const LETTERS = { b: 'brick', s: 'slate', m: 'mustard', o: 'moss', p: 'plum', k: 'kraft' }

// Between the words of a phrase: "Walk the dog" is walk-dog.
const SMALL = new Set(['a', 'an', 'and', 'at', 'for', 'my', 'of', 'our', 'the', 'with', 'your'])

// A name's words, lower case, without accents or apostrophes.
function wordsOf(text) {
  return String(text || '')
    .normalize('NFD')
    .replace(/[\u0300-\u036f'\u2019]/g, '')
    .toLowerCase()
    .split(/[^\p{L}\p{M}\p{N}]+/u)
    .filter((w) => w && !SMALL.has(w))
}

// A word's plurals and its -ing and -ed forms, as English spells them.
function formsOf(word) {
  if (word.length < 3) return [`${word}s`]
  // one short vowel before one last consonant says it twice: "run", "swim", "jog"
  if (/^[^aeiou]*[aeiou][^aeiouwxy]$/.test(word)) {
    const twice = word + word.at(-1)
    return [`${word}s`, `${twice}ing`, `${twice}ed`]
  }
  if (/[^aeiou]y$/.test(word)) return [`${word.slice(0, -1)}ies`, `${word}ing`, `${word.slice(0, -1)}ied`]
  if (/[^aeiouy]e$/.test(word)) return [`${word}s`, `${word.slice(0, -1)}ing`, `${word}d`]
  const plurals = word.endsWith('o') ? [`${word}s`, `${word}es`] : [/(s|x|z|ch|sh)$/.test(word) ? `${word}es` : `${word}s`]
  return [...plurals, `${word}ing`, `${word}ed`]
}

// Reads the two lists once: every word and phrase to its emoji, and every
// form to the word it is a form of.
let TABLE = null
function table() {
  if (TABLE) return TABLE
  const rows = (text) => text.trim().split('\n').map((line) => line.split(' '))
  const strong = rows(TRACKER_WORDS)
  const light = rows(LIGHT_WORDS)
  const listed = [...strong, ...light].flatMap(([, ...words]) => words)
  // Every form to its word; a word listed in its own right is no one's form.
  const base = new Map()
  const alone = new Set(listed.filter((w) => !w.includes('-')))
  const inPhrases = listed.filter((w) => w.includes('-')).flatMap((w) => w.split('-'))
  for (const word of [...alone, ...inPhrases]) {
    if (base.has(word)) continue
    for (const form of formsOf(word)) if (!alone.has(form) && !base.has(form)) base.set(form, word)
  }
  const plainOf = (w) => w.split('-').map((part) => base.get(part) ?? part).join(' ')
  const index = (list) => new Map(list.flatMap(([emoji, ...words]) => words.map((w) => [plainOf(w), emoji])))
  const words = index(strong)
  const longest = Math.max(...[...words.keys()].map((k) => k.split(' ').length))
  TABLE = { base, words, light: index(light), longest }
  return TABLE
}

// The emoji a name's words mean, the surest first: phrases by length, then
// words, then light words, each in the name's order.
function emojisIn(name) {
  const { base, words, light, longest } = table()
  const said = wordsOf(name).map((w) => base.get(w) ?? w)
  const out = []
  const take = (emoji) => emoji && !out.includes(emoji) && out.push(emoji)
  for (let n = Math.min(longest, said.length); n > 0; n--) {
    for (let i = 0; i + n <= said.length; i++) take(words.get(said.slice(i, i + n).join(' ')))
  }
  for (const w of said) take(light.get(w))
  return out
}

let COLOURS = null
function colours() {
  if (COLOURS) return COLOURS
  COLOURS = new Map()
  for (const c of EMOJI_CATEGORIES) {
    const letters = EMOJI_COLOURS[c.id] || ''
    c.emojis.forEach(([emoji], i) => COLOURS.set(emoji, LETTERS[letters[i]]))
  }
  for (const [label, list] of Object.entries(PICKED_COLOURS)) for (const emoji of list.split(' ')) COLOURS.set(emoji, label)
  return COLOURS
}

/** The label colour that goes with an emoji; Slate for one we don't know. */
export function colourForEmoji(emoji) {
  return colours().get(emoji) || 'slate'
}

/** The mark a name's own words ask for, `{ emoji, color }`, or null. */
export function wordMark(name) {
  const emoji = emojisIn(name)[0]
  return emoji ? { emoji, color: colourForEmoji(emoji) } : null
}

/** The emoji to offer first for a name: what its words mean, then the search's own. */
export function suggestFor(name, limit = 12) {
  return [...new Set([...emojisIn(name), ...suggestEmojis(name, limit)])].slice(0, limit)
}

/**
 * What a draft in New tracker wears under `name` (the name as typed, or a
 * moment behind it): `{ icon, color }`, both always there.
 */
export function wornMark(draft, name = draft.name) {
  const picked = draft.picked || {}
  const own = emojiOf(draft.icon)
  // A workout, Books, Films and Coffee say what they are by their kind, whatever they are called.
  const fixed = draft.config?.entryMode === 'workout' || !!libraryOf(draft)
  const words = String(name || '').trim()
  const asCame = !words || words === draft.markName
  const icon = picked.icon
    || ((fixed || asCame) && own)
    || wordMark(words)?.emoji
    || own
    || emojiFor(draftAsTracker(draft))
  const color = picked.color || (icon === own && draft.color) || colourForEmoji(icon)
  return { icon, color }
}

/** The draft with what it wears in its `icon` and `color`, as it is drawn and made. */
export function wearMark(draft, name = draft.name) {
  if (!draft?.substrate) return draft
  const mark = wornMark(draft, name)
  return mark.icon === draft.icon && mark.color === draft.color ? draft : { ...draft, ...mark }
}

/** The draft after its owner picks an emoji, a colour or both by hand. */
export function pickMark(draft, { icon, color }) {
  return { ...draft, picked: { ...draft.picked, ...(icon ? { icon } : {}), ...(color ? { color } : {}) } }
}
