#!/usr/bin/env node
// A tracker's emoji and colour, picked from its name (D-74): utils/trackerMark.js
// over constants/trackerWords.js and constants/emojiColours.js.
//
//   node scripts/check-tracker-mark.mjs
//
// The word list is sound (every emoji is one the picker has, a word is on one
// line only), names read as a person would read them, a name nobody could
// place picks nothing, every emoji has one of the six colours, and whose pick
// wins in New tracker: the owner's, then a template's under its own name, then
// the name's, then the kind's stand-in.

import { EMOJI_COLOURS } from '../src/constants/emojiColours.js'
import { ALL_EMOJIS, EMOJI_CATEGORIES } from '../src/constants/emojis.js'
import { PRESETS } from '../src/constants/onboardingPresets.js'
import { LIGHT_WORDS, PICKED_COLOURS, TRACKER_WORDS } from '../src/constants/trackerWords.js'
import { customIdea } from '../src/utils/firstRunIdeas.js'
import { ideaMark, seedItemsFor } from '../src/utils/firstRun.js'
import { LABEL_IDS } from '../src/utils/labels.js'
import { buildFields } from '../src/utils/trackerDraft.js'
import { createBlocker, draftFromIdea, pickKind, pickSport } from '../src/utils/trackerForm.js'
import { colourForEmoji, pickMark, suggestFor, wearMark, wordMark, wornMark } from '../src/utils/trackerMark.js'

let passed = 0
const failures = []
function section(name, fn) {
  const before = failures.length
  fn()
  console.log(`${failures.length === before ? '✓' : '✗'} ${name}`)
}
function ok(cond, what) {
  if (cond) passed++
  else failures.push(what)
}
const is = (got, want, what) => ok(JSON.stringify(got) === JSON.stringify(want), `${what}: got ${JSON.stringify(got)}, wanted ${JSON.stringify(want)}`)

const SIX = LABEL_IDS.filter((id) => id !== 'grey')
const EVERY = new Set(ALL_EMOJIS.map(([e]) => e))
const rows = (text) => text.trim().split('\n').map((l) => l.split(' '))

section('the word list', () => {
  const where = new Map()
  const lines = new Set()
  for (const [list, text] of [['words', TRACKER_WORDS], ['light words', LIGHT_WORDS]]) {
    for (const [emoji, ...words] of rows(text)) {
      ok(EVERY.has(emoji), `${list}: ${emoji} isn't an emoji the picker has`)
      ok(!lines.has(list + emoji), `${list}: ${emoji} has two lines`)
      lines.add(list + emoji)
      ok(words.length > 0, `${list}: ${emoji} has no words`)
      for (const w of words) {
        ok(/^[a-z0-9]+(-[a-z0-9]+)*$/.test(w), `${list}: “${w}” (${emoji}) isn't lower case letters and hyphens`)
        ok(!where.has(w), `“${w}” is ${where.get(w)} and ${emoji}`)
        where.set(w, emoji)
        // A phrase is read with its small words left out, so one written with them in never matches.
        is(wordMark(w.replaceAll('-', ' '))?.emoji, emoji, `“${w}” on its own`)
      }
    }
  }
})

section('names, as people write them', () => {
  const names = {
    'Run': '🏃', 'Morning run': '🏃', 'Evening jog': '🏃', 'Running': '🏃', '5k time': '🏃', 'Couch to 5k': '🏃',
    'Guitar practice': '🎸', 'Practice guitar': '🎸', 'Learn piano': '🎹', 'Play the drums': '🥁',
    'Drink water': '💧', 'Glasses of water': '💧', 'Water the plants': '🪴', 'Water the garden': '🚿', 'Water bill': '🧾', 'WATER!!': '💧',
    'Walk': '🚶', 'Walk the dog': '🐕', 'Dog walks': '🐕', 'Walk to work': '🚶', 'Cycle to work': '🚴', 'Horse riding': '🏇',
    'Blood pressure': '🩺', 'Blood sugar': '🩸', 'Resting heart rate': '❤️', 'Medication': '💊', 'Headaches': '🤕', 'Stress': '😮‍💨', 'Mood': '🙂',
    'Coffee': '☕', 'Café visits': '☕', 'Cold brew': '☕', 'Cold shower': '🚿', 'Power nap': '😴', 'Cups of tea': '🍵', 'Beer': '🍺', 'No sugar': '🍬',
    'Quit smoking': '🚭', 'Smoke free': '🚭', 'Cigarettes': '🚬', 'No phone in bed': '📵', 'Screen time': '📱', 'No-spend day': '🪙',
    'Push-ups': '💪', 'Pushups': '💪', 'push ups': '💪', 'Training': '💪', 'Trains': '🚆', 'Leg day': '🦵', 'Strength training': '🏋️',
    'Read': '📖', 'Reading': '📖', 'Books read': '📚', 'Writing': '✍️', 'Journaling': '📓', 'Gratitude': '🙏', 'Meditate': '🧘',
    'Spanish': '🗣️', 'Duolingo': '🗣️', 'Steps': '👟', '10k steps': '👟', 'Floss': '🦷', 'Brush teeth': '🪥', 'Mum’s phone call': '📞',
    'Clean the kitchen': '🧹', 'Dishes': '🧽', 'Laundry': '🧺', 'Mow the lawn': '🚜', 'Tomatoes': '🍅', 'Photos': '📷', 'Babies': '👶',
    'Zine time': '📰', 'New recipes': '🥘', 'D&D': '🎲', 'Side project': '💡', 'Inbox zero': '📥', 'Savings': '🏦', 'Spending': '💸',
    'Morning': '🌅', 'Time': '⏱️', 'Work': '💼',
  }
  for (const [name, emoji] of Object.entries(names)) is(wordMark(name)?.emoji, emoji, name)
  for (const name of ['', '   ', null, undefined, 'zzz', 'Thing', 'No', 'The', '日本語', '12', '!?', 'Caring', 'Shower gel'.slice(0, 2)]) is(wordMark(name), null, `“${name}” picks nothing`)
  // A word inside another is not that word.
  for (const [name, not] of [['Scarf', '🚗'], ['Team', '🍵'], ['Catering', '🐈'], ['Planes', '🗓️'], ['Begin', '🍸']]) ok(wordMark(name)?.emoji !== not, `${name} isn't ${not}`)
})

section('the catalogue’s own names', () => {
  const all = Object.values(PRESETS)
  const same = all.filter((p) => wordMark(p.name)?.emoji === p.icon)
  ok(same.length >= 135, `${same.length} of ${all.length} ideas' names pick the emoji they were given by hand (135 at least)`)
  const none = all.filter((p) => !wordMark(p.name)).map((p) => p.name)
  is(none, [], 'every idea’s name picks something')
})

section('a colour for every emoji', () => {
  for (const c of EMOJI_CATEGORIES) is((EMOJI_COLOURS[c.id] || '').length, c.emojis.length, `${c.id}: a letter each (run scripts/build-emoji-colours.mjs)`)
  is(Object.keys(EMOJI_COLOURS), EMOJI_CATEGORIES.map((c) => c.id), 'the nine groups')
  for (const e of EVERY) ok(SIX.includes(colourForEmoji(e)), `${e} is one of the six`)
  const seen = new Map()
  for (const [label, list] of Object.entries(PICKED_COLOURS)) {
    ok(SIX.includes(label), `${label} is one of the six`)
    for (const e of list.split(' ')) {
      ok(EVERY.has(e), `${label}: ${e} isn't an emoji the picker has`)
      ok(!seen.has(e), `${e} is picked for ${seen.get(e)} and ${label}`)
      seen.set(e, label)
      is(colourForEmoji(e), label, `${e}'s colour by hand`)
    }
  }
  for (const [e, label] of Object.entries({ '💧': 'slate', '🍃': 'moss', '🍎': 'brick', '🍋': 'mustard', '🍇': 'plum', '🥔': 'kraft', '🎸': 'plum', '☕': 'kraft', '🏃': 'brick' })) is(colourForEmoji(e), label, e)
  is(colourForEmoji('not one'), 'slate', 'an emoji the app doesn’t know')
  is(wordMark('Guitar'), { emoji: '🎸', color: 'plum' }, 'a name brings both')
})

section('New tracker: whose pick wins', () => {
  const count = pickKind(null, 'count')
  const mark = (d) => Object.values(wornMark(d))
  is(mark(count), ['🔢', colourForEmoji('🔢')], 'no name yet: the kind’s stand-in')
  const guitar = { ...count, name: 'Guitar' }
  is(mark(guitar), ['🎸', 'plum'], 'the name’s')
  is(mark({ ...count, name: 'Zorbing' }), ['🔢', colourForEmoji('🔢')], 'a name nobody could place')
  is(Object.values(wornMark(guitar, 'Gui')), ['🔢', colourForEmoji('🔢')], 'the name as it stood a moment ago')
  is(createBlocker(wearMark(guitar)), '', 'an emoji never holds Create')

  const drum = pickMark(guitar, { icon: '🥁' })
  is(mark(drum), ['🥁', colourForEmoji('🥁')], 'another emoji by hand brings its own colour')
  is(mark({ ...drum, name: 'Coffee' }), ['🥁', colourForEmoji('🥁')], 'and is kept whatever the name becomes')
  const moss = pickMark(guitar, { color: 'moss' })
  is(mark(moss), ['🎸', 'moss'], 'a colour by hand')
  is(mark({ ...moss, name: 'Coffee' }), ['☕', 'moss'], 'is kept while the emoji still follows the name')
  is(mark(pickMark(moss, { icon: '🥁' })), ['🥁', 'moss'], 'and when another emoji is picked')
  is(mark(pickMark(guitar, { color: 'grey' })), ['🎸', 'grey'], 'grey is a pick too')
  is(mark(pickMark(guitar, { color: '#12AB34' })), ['🎸', '#12AB34'], 'so is a colour of your own')

  const fields = buildFields(wearMark(drum))
  is([fields.icon, fields.color], ['🥁', colourForEmoji('🥁')], 'what is written')
  ok(!('picked' in fields) && !('markName' in fields), 'the draft’s own notes never are')
  ok(wearMark({ substrate: null, name: 'Guitar' }).icon === undefined, 'nothing before a kind is picked')
})

section('New tracker: an idea, a workout, Books and Films', () => {
  const words = PRESETS['writer-words']
  const idea = { ...draftFromIdea(words), markName: words.name }
  const mark = (d) => Object.values(wornMark(d))
  is(mark(idea), [words.icon, words.color], 'an idea keeps its own')
  is(mark({ ...idea, name: 'Guitar' }), ['🎸', 'plum'], 'until it is called something else')
  is(mark({ ...idea, name: 'Zorbing' }), [words.icon, words.color], 'that means something')
  is(mark({ ...idea, name: '' }), [words.icon, words.color], 'or has no name')
  const run = pickSport(pickKind(null, 'workout'), 'run')
  is(mark({ ...run, name: 'Morning coffee' })[0], run.icon, 'a workout wears its sport’s')
  is(mark(pickMark({ ...run, name: 'Morning coffee' }, { icon: '☕' }))[0], '☕', 'unless another is picked')
  const books = pickKind(null, 'books')
  is(mark({ ...books, name: 'Coffee table' }), [books.icon, 'mustard'], 'Books are books')
})

section('first run: a typed idea', () => {
  const typed = customIdea('Walk the dog')
  is(ideaMark(typed), { icon: '🐕', color: 'kraft' }, 'the same mark as New tracker’s')
  const [item] = seedItemsFor([typed], { [typed.id]: 'public' })
  is([item.fields.icon, item.fields.color], ['🐕', 'kraft'], 'and it is what is written')
  const odd = customIdea('Zorbing')
  is(ideaMark(odd).icon, '✅', 'one nobody could place wears its kind’s')
})

section('the emoji sheet’s first row', () => {
  is(suggestFor('Drink water', 8)[0], '💧', 'what the name picked comes first')
  for (const name of ['Guitar', 'Zine time', '', 'zzz', 'Walk the dog every morning before work']) {
    const list = suggestFor(name, 8)
    ok(list.length > 0 && list.length <= 8 && new Set(list).size === list.length, `“${name}”: one to eight, each once`)
  }
})

if (failures.length) {
  console.log(`\n${failures.map((f) => `  ✗ ${f}`).join('\n')}`)
  console.log(`\ncheck-tracker-mark: ${passed} passed, ${failures.length} failed`)
  process.exit(1)
}
console.log(`\ncheck-tracker-mark: ${passed} checks passed`)
