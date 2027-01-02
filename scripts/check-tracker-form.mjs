#!/usr/bin/env node
/**
 * check-tracker-form — the tracker form model's test bench
 * (src/utils/trackerForm.js: New tracker, P4.4, and a tracker's settings, P4.5;
 * metrics through the draft and the Metrics editor's model, src/utils/metricForm.js, P8.2).
 *
 *   node scripts/check-tracker-form.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'Europe/London'

import { readFileSync } from 'node:fs'
import * as F from '../src/utils/trackerForm.js'
import { EMPTY_DRAFT, buildFields, presetFields, previewReading } from '../src/utils/trackerDraft.js'
import * as MF from '../src/utils/metricForm.js'
import * as TM from '../src/utils/trackerMetrics.js'
import { PRESETS, SEARCH_PRESETS } from '../src/constants/onboardingPresets.js'
import { rollupsToRows, serializeFields, serializeRollups } from '../src/utils/dataset.js'
import { configLine, fieldDetail, goalMeasure, goalPeriod, goalPeriods, lockNote, settingsSummary } from '../src/utils/trackerSettings.js'
import * as G from '../src/utils/goalForm.js'
import * as U from '../src/utils/units.js'
import { rowReading, tileModel } from '../src/utils/boardTiles.js'
import { dayKey } from '../src/utils/dates.js'
import { SPACE_COPY } from '../src/constants/spaces.js'
import * as W from '../src/utils/workout.js'
import { defaultMetrics } from '../src/utils/workout.js'
import { setTimeFormatViewer } from '../src/utils/timeOfDay.js'

// The times below are written as the artboards write them (20:30); how each reads
// by default, 8:30 PM, is check-time-format's (D-64).
setTimeFormatViewer('24h')

let failures = 0
let checks = 0
function ok(cond, what) {
  checks++
  if (!cond) {
    failures++
    console.error(`  ✗ ${what}`)
  }
}
function group(name, fn) {
  const before = failures
  try {
    fn()
  } catch (e) {
    failures++
    console.error(`  ✗ ${name} threw: ${e.stack || e}`)
  }
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
}
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b)
const SUBSTRATE_WORDS = /\b(substrate|number|dataset|list|toggle|counter|scorecard|composer|inputMethod)\b/i

group('kinds: plain words, each maps to one substrate and input', () => {
  ok(F.KINDS.length === 13, 'thirteen kinds plus From another app')
  // A workout (D-28, P8.5) is the tenth, right after A form, whose words stop saying workouts.
  const formAt = F.KINDS.findIndex((k) => k.id === 'form')
  ok(F.KINDS[formAt + 1]?.id === 'workout', 'A workout follows A form')
  ok(!/workout/i.test(F.KINDS[formAt].sub), `the form's sub no longer says workouts ("${F.KINDS[formAt].sub}")`)
  ok(F.kindById('workout')?.title === 'A workout' && F.kindById('workout').sub === 'Runs, rides, swims' && F.kindById('workout').icon === 'run', 'A workout: Runs, rides, swims, the run glyph')
  ok(!/\p{Extended_Pictographic}/u.test(F.KINDS.map((k) => k.icon).join('')), 'no kind wears an emoji')
  for (const k of [...F.KINDS, F.AUTO_KIND]) {
    ok(!SUBSTRATE_WORDS.test(`${k.title} ${k.sub}`), `no code words in "${k.title}: ${k.sub}"`)
    ok(!/—/.test(`${k.title} ${k.sub}`), `no em dash in ${k.title}`)
  }
  const want = {
    yesno: ['number', 'toggle'],
    count: ['number', 'counter'],
    amount: ['number', 'value'],
    rating: ['number', 'rating'],
    time: ['time', 'clock'],
    notes: ['list', 'note'],
    form: ['dataset', 'form'],
    workout: ['dataset', 'form'],
    project: ['project', null],
    game: ['game', 'scorecard'],
    // Books, Films (D-31) and Coffee (D-82): amounts with their app's connection.
    books: ['number', 'value'],
    films: ['number', 'value'],
    coffee: ['number', 'value'],
  }
  ok(same(Object.keys(want).sort(), F.KINDS.map((k) => k.id).sort()), 'every kind is checked')
  for (const [id, [sub, input]] of Object.entries(want)) {
    const d = F.pickKind(EMPTY_DRAFT, id)
    ok(d.substrate === sub && (d.inputMethod || null) === input, `${id} → ${sub}/${input} (got ${d.substrate}/${d.inputMethod})`)
    ok(F.kindOf(d) === id, `kindOf reads ${id} back`)
  }
  const auto = F.pickKind(EMPTY_DRAFT, 'auto')
  ok(auto.substrate === 'number' && auto.inputMethod === 'value' && auto.connection, 'From another app is an amount with a connection')
  ok(F.kindOf(auto) === 'auto', 'and reads back as auto')
  const fromYes = F.pickKind(F.pickKind(EMPTY_DRAFT, 'yesno'), 'auto')
  ok(fromYes.inputMethod === 'value', 'auto from a yes or no becomes an amount')
})

group('Books and Films (D-31): the library connection, fixed, named, the past brought in', () => {
  const books = F.pickKind(EMPTY_DRAFT, 'books')
  ok(books.name === 'Books' && books.config.unit === 'books' && books.config.scale === 0 && books.connectionBackfill === true && books.goal === null, 'Books: named, counted in books, the past brought in')
  ok(books.connection.collection === 'buzz.bookhive.book' && books.connection.dateField === 'finishedAt' && books.connection.filters[0].equals === 'buzz.bookhive.defs#finished', 'counting finished books')
  const films = F.pickKind(books, 'films')
  ok(films.name === 'Films' && films.config.unit === 'films' && films.connection.collection === 'social.popfeed.feed.log' && F.kindOf(films) === 'films', 'Books to Films: the name it filled in follows')
  const typed = F.pickKind({ ...books, name: 'Reading 2027' }, 'films')
  ok(typed.name === 'Reading 2027', 'a typed name stays')
  const auto = F.pickKind(books, 'auto')
  ok(F.kindOf(auto) === 'auto' && !auto.connection?.collection && auto.connectionBackfill === false, 'From another app after Books starts empty')
  const amount = F.pickKind(books, 'amount')
  ok(F.kindOf(amount) === 'amount' && !amount.connection, 'An amount after Books has no connection')
  ok(F.logsItself('books') && F.logsItself('films') && F.logsItself('auto') && !F.logsItself('amount'), 'all three log themselves')
  ok(F.inputWords(books) === 'Kept in Bookhive' && F.inputWords(films) === 'Kept in Popfeed', 'how it is logged, in words')
  ok(F.createBlocker({ ...books, space: 'at:space/did:plc:x/app.ethogram.personal/self' }) === 'Books and films can’t go in a private space', 'never in a space')
  ok(F.createBlocker(books) === null || F.createBlocker(books) === '', 'ready to make as it is')
  ok(F.kindById('books').icon === 'book' && F.kindById('films').icon === 'film', 'a book and a film')
})

group('picking a kind keeps what was typed; re-picking keeps the tuned draft', () => {
  let d = F.pickKind(EMPTY_DRAFT, 'amount')
  d = { ...d, name: 'Run', color: 'brick', prompt: 'How far did you run?', config: { ...d.config, unit: 'km', scale: 1 }, goal: { type: 'reach', targetValue: 200 } }
  const again = F.pickKind(d, 'amount')
  ok(again === d, 're-picking the same kind returns the same draft')
  const other = F.pickKind(d, 'count')
  ok(other.name === 'Run' && other.color === 'brick' && other.prompt === 'How far did you run?', 'another kind keeps name, colour and question')
  ok(other.goal === null && !other.config.unit, 'and drops the goal and the old settings')
  const form = F.pickKind(EMPTY_DRAFT, 'form')
  ok(form.config.fields.length === 1 && form.config.fields[0].id, 'a form starts with one column to fill in')
  const game = F.pickKind(EMPTY_DRAFT, 'game')
  ok(game.config.roundFields.every((f) => f.id), 'a game\'s columns become editor rows')
  const proj = F.pickKind(EMPTY_DRAFT, 'project')
  ok(proj.config.milestones.length === 1, 'a project starts with one step')
})

group('notes: a line, a page, a word', () => {
  const d = F.pickKind(EMPTY_DRAFT, 'notes')
  ok(F.setNoteStyle(d, 'choice').inputMethod === 'choice' && Array.isArray(F.setNoteStyle(d, 'choice').config.vocabulary), 'pick a word gets a word list')
  ok(F.setNoteStyle(d, 'composer').inputMethod === 'composer', 'a page')
  ok(F.setNoteStyle(d, 'clock') === d, 'an input another substrate owns is refused')
  ok(F.kindOf(F.setNoteStyle(d, 'choice')) === 'notes', 'still Notes')
  ok(F.inputWords(F.setNoteStyle(d, 'composer')) === 'A page', 'in words')
})

group('precision and the goal', () => {
  ok(same(F.precisionOptions(0).map((o) => o.label), ['5', '5.2', '5.25']), 'D8 draws 5 | 5.2 | 5.25')
  ok(F.precisionOptions(3).length === 4, 'a stored 3 decimals stays offered')
  let d = F.pickKind(EMPTY_DRAFT, 'amount')
  d = { ...d, name: 'Run', goal: { type: 'reach', aggregation: 'sum', targetValue: 20, period: 'week' } }
  const d1 = F.setPrecision(d, 1)
  ok(d1.config.scale === 1 && d1.goal.targetValue === 200, `20 km at 0 decimals is 200 at 1 (${d1.goal.targetValue})`)
  ok(F.setPrecision(d1, 1) === d1, 'no change, same draft')
  ok(F.rescaleGoal({ type: 'range', min: 70, max: 90 }, 1, 0).min === 7, 'a range rescales both ends')
})

group('what stops Next', () => {
  const amount = F.pickKind(EMPTY_DRAFT, 'amount')
  ok(F.stepBlocker('kind', EMPTY_DRAFT) === 'Pick a kind to continue', 'no kind')
  ok(F.stepBlocker('kind', amount) === '', 'a kind')
  ok(F.stepBlocker('details', amount) === 'Name it to continue', 'no name')
  // Every new tracker has an emoji of its own (D-37), asked after its name.
  ok(F.stepBlocker('details', { ...amount, name: 'Run' }) === F.EMOJI_BLOCKER && F.EMOJI_BLOCKER === 'Pick an emoji to continue', 'named, no emoji yet')
  ok(F.stepBlocker('details', { ...amount, name: 'Run', icon: 'PenLine' }) === F.EMOJI_BLOCKER, 'a legacy icon name is no emoji')
  ok(F.stepBlocker('details', { ...amount, name: 'Run', icon: '🏃' }) === '', 'named, with its emoji')
  ok(F.createBlocker({ ...amount, name: 'Run' }, { emoji: false }) === '' && F.settingsBlocker({ ...amount, name: 'Run' }) === '', 'a tracker made before it saves without one')
  ok(F.stepBlocker('goal', amount) === '' && F.stepBlocker('who', amount) === '', 'goal and who never block')
  const form = { ...F.pickKind(EMPTY_DRAFT, 'form'), name: 'Strength' }
  ok(F.stepBlocker('details', form) === 'Name your column to continue', 'a form needs a named column')
  const rating = { ...F.pickKind(EMPTY_DRAFT, 'rating'), name: 'Mood', icon: '🙂' }
  ok(F.stepBlocker('details', { ...rating, config: { rating: { min: 5, max: 1 } } }).startsWith('Make the top'), 'a rating range upside down')
  const auto = { ...F.pickKind(EMPTY_DRAFT, 'auto'), name: 'Posts', icon: '💬' }
  ok(F.stepBlocker('details', auto) === 'Pick where it counts from to continue', 'auto needs a source')
  ok(F.stepBlocker('details', { ...auto, connection: { ...auto.connection, collection: 'posts' } }).startsWith('Name the records'), 'and a real NSID')
  ok(F.stepBlocker('details', { ...auto, connection: { ...auto.connection, collection: 'app.bsky.feed.post' } }) === '', 'a source is enough')
  ok(F.reachableStep('goal', EMPTY_DRAFT) === 'kind', 'a cold link to the goal step starts at the beginning')
  ok(F.reachableStep('goal', amount) === 'details', 'or at the first step still blocked')
  ok(F.reachableStep('who', { ...amount, name: 'Run', icon: '🏃' }) === 'who', 'a ready draft opens where asked')
  ok(F.reachableStep('who', { ...amount, name: 'Run' }) === 'details', 'one with no emoji goes back for it')
  ok(F.stepForPath('') === 'kind' && F.stepForPath('details') === 'details' && F.stepForPath('/who/') === 'who' && F.stepForPath('all') === 'all', 'paths')
  ok(F.stepForPath('nope') === null, 'an unknown path is null')
  ok(F.pathForStep('kind') === '' && F.pathForStep('goal') === 'goal' && F.pathForStep('all') === 'all', 'and back')
})

group('the step list says what was chosen', () => {
  const d = { ...F.pickKind(EMPTY_DRAFT, 'amount'), name: 'Run', config: { unit: 'km', scale: 1 } }
  ok(F.stepValue('kind', d) === 'An amount', 'DD4 "An amount"')
  ok(F.stepValue('details', d) === 'Run', 'the name')
  ok(F.stepValue('goal', d) === 'No goal', 'no goal')
  ok(F.stepValue('goal', { ...d, goal: { type: 'reach', aggregation: 'sum', targetValue: 200, period: 'week', scope: 'current' } }) === '20 km a week, in total', 'D9 "20 km a week, in total"')
  ok(F.stepValue('who', d, { visibility: 'unlisted' }) === 'Off your profile', 'the three words')
  ok(F.stepValue('who', d, { space: 'at://x' }) === 'A private space', 'a space')
})

group('goal lines', () => {
  const run = { substrate: 'number', inputMethod: 'value', scale: 1, unit: 'km' }
  ok(F.goalLineFor({ type: 'streak', cadence: { frequency: 'daily' } }, run) === 'Every day', 'streak')
  ok(F.goalLineFor({ type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } }, run) === '3 times a week', '3 times a week')
  ok(F.goalLineFor({ type: 'reach', aggregation: 'mean', targetValue: 80 }, { ...run, unit: 'hrs' }) === '8 hrs a day on average', 'mean')
  ok(F.goalLineFor({ type: 'reach', aggregation: 'latest', targetValue: 715 }, { ...run, unit: 'kg' }) === '71.5 kg, the latest one', 'latest')
  ok(F.goalLineFor({ type: 'reach', aggregation: 'sum', targetValue: 1000 }, run) === '100 km in all', 'all time')
  ok(F.goalLineFor({ type: 'reach', aggregation: 'latest', targetValue: 8 }, { substrate: 'number', inputMethod: 'counter', unit: 'glasses' }) === '8 glasses a day', "a count's latest is the day's")
  ok(F.goalLineFor({ type: 'reach', aggregation: 'latest', targetValue: 8, cadence: { frequency: 'daily' } }, { substrate: 'number', inputMethod: 'value', unit: 'glasses' }) === '8 glasses a day', 'a latest goal with a cadence reads it')
  ok(F.goalLineFor({ type: 'range', min: 70, max: 90 }, { ...run, unit: 'hrs' }) === '7 to 9 hrs', 'range')
  ok(F.goalLineFor({ type: 'limit', targetValue: 20, cadence: { frequency: 'daily' } }, { ...run, unit: 'coffees' }) === 'Under 2 coffees a day', 'limit')
  ok(F.goalLineFor({ type: 'reach', basis: 'count', targetValue: 10 }, { substrate: 'list' }) === '10 notes in all', 'a journal counts notes')
  ok(F.goalLineFor({ type: 'reach', basis: 'count', targetValue: 10 }, { substrate: 'list', inputMethod: 'choice' }) === '10 picks in all', 'a choice list counts picks')
  ok(F.goalLineFor({ type: 'reach', basis: 'count', targetValue: 1 }, { substrate: 'game' }) === '1 match in all', 'a game counts matches')
  ok(F.goalLineFor({ type: 'limit', targetValue: 0, cadence: { frequency: 'daily' } }, { substrate: 'number', inputMethod: 'toggle' }) === 'Not once a day', 'a cap of 0 reads as not once')
  ok(F.goalLineFor({ type: 'reach', aggregation: 'sum', targetValue: 18000, period: 'week' }, { substrate: 'time' }) === '5h a week, in total', 'time')
  const ds = { substrate: 'dataset', fields: [{ key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 }] }
  ok(F.goalLineFor({ type: 'reach', basis: 'field', key: 'weight', aggregation: 'latest', targetValue: 1000 }, ds) === '100 kg, the latest one', 'a dataset field reads its own unit and decimals')
  ok(F.goalLineFor(null, run) === '', 'no goal')
  // One of what a source counts reads singular, as on the tracker's page.
  const posts = { substrate: 'number', inputMethod: 'value', unit: 'posts', scale: 0, connection: { collection: 'app.bsky.feed.post', metric: 'count' } }
  const cap = (n) => ({ type: 'limit', targetValue: n, cadence: { frequency: 'daily' } })
  ok(F.goalLineFor(cap(1), posts) === 'Under 1 post a day' && F.goalLineFor(cap(2), posts) === 'Under 2 posts a day', `one post (${F.goalLineFor(cap(1), posts)})`)
  ok(F.goalLineFor({ type: 'reach', aggregation: 'sum', period: 'week', targetValue: 1 }, posts) === '1 post a week, in total', 'one post a week')
  ok(F.goalLineFor(cap(1), { ...posts, connection: undefined }) === 'Under 1 posts a day', 'a unit typed by hand stays as typed')
})

group('default goals start on something real', () => {
  const run = { substrate: 'number', inputMethod: 'value', scale: 1 }
  const r = F.defaultGoal('reach', run)
  ok(r.targetValue === 100 && r.period === 'week' && r.aggregation === 'sum', `reach 10 a week at 1 decimal (${JSON.stringify(r)})`)
  ok(F.defaultGoal('reach', { substrate: 'list' }).basis === 'count', 'a list reach counts')
  ok(F.defaultGoal('reach', { substrate: 'number', inputMethod: 'rating' }) === null, 'a rating reach is left to the form (its top)')
  ok(F.defaultGoal('limit', { substrate: 'time' }).targetValue === 3600, 'an hour a day of time')
  ok(F.defaultGoal('streak', { substrate: 'number' }).cadence.frequency === 'daily', 'a daily streak')
})

group('ideas search', () => {
  const water = F.searchIdeas('water', PRESETS)
  ok(water.length && water[0].name === 'Water', `"water" finds Water first (${water.map((p) => p.name).join(', ')})`)
  ok(F.searchIdeas('sleep', PRESETS).some((p) => p.name === 'Sleep'), 'sleep')
  ok(F.searchIdeas('w', PRESETS).length === 0, 'one letter is not a search')
  const names = F.searchIdeas('read', PRESETS, 20).map((p) => p.name.toLowerCase())
  ok(new Set(names).size === names.length, 'each idea once')
  const d = F.draftFromIdea(PRESETS['gen-water'])
  ok(d.name === 'Water' && F.kindOf(d) === 'count' && d.config.unit === 'glasses', 'an idea becomes a draft of its kind')
  ok(F.ideaWords(PRESETS['gen-water']) === 'A count · glasses', 'its row says what it is')
  ok(d.visibility === undefined, 'an idea leaves visibility to the account default')
  // New tracker's typed ideas search SEARCH_PRESETS: no workout template and
  // no Cycling area's own. The catalogue's own workouts (Running, Cycling:
  // D-60's fit- ideas, each with a goal) are found as any idea is.
  ok(Object.isFrozen(SEARCH_PRESETS) && !SEARCH_PRESETS.some((p) => p.id.startsWith('workout-') || p.id === 'cycling-maintenance'), 'SEARCH_PRESETS: frozen, no workout and no bike maintenance')
  ok(SEARCH_PRESETS.length === Object.keys(PRESETS).length - 7, `…and every other preset (${SEARCH_PRESETS.length} of ${Object.keys(PRESETS).length})`)
  const typed = (q) => F.searchIdeas(q, SEARCH_PRESETS).map((p) => p.name).join(', ')
  // Best first: a name that starts with the letters (shortest first), then a
  // word of it that does, then a name that holds them, then its other words.
  // "li": three names start with it; Cycling, Replies and Job applications hold it.
  ok(typed('li') === 'Likes given, Links shared, Livestock check, Cycling, Replies, Job applications', `"li" (${typed('li')})`)
  // "fo": two names start with it, three have a word that does, and Eggs' line says "for".
  ok(typed('fo') === 'Focus time, Focus hours, New follows, New followers, New foods tried, Eggs', `"fo" (${typed('fo')})`)
  // "ev": no name starts with it; "evening" is a word of one, and the rest hold the letters in their line ("every", "seven", "whatever").
  ok(typed('ev') === 'Phone-free evening, Books, Films, Floss, Sleep, Journal', `"ev" (${typed('ev')})`)
  // "pa": Pages read starts with it, "paper" and "party" are words, and Golf's "par" and the others' lines hold it.
  ok(typed('pa') === 'Pages read, Term paper, Birthday party, Golf, Journal, Running', `"pa" (${typed('pa')})`)
  ok(F.searchIdeas('running', SEARCH_PRESETS)[0]?.id === 'fit-run' && F.searchIdeas('cycling', SEARCH_PRESETS)[0]?.entryMode === 'workout', 'a typed sport finds its workout idea')
})

group('the preview', () => {
  const d = { ...F.pickKind(EMPTY_DRAFT, 'amount'), name: 'Run', color: 'brick', prompt: 'How far did you run?', config: { unit: 'km', scale: 1, presets: [{ id: 'a', value: '5', op: 'set' }, { id: 'b', value: '10', op: 'set' }] } }
  const m = F.previewModel(d)
  ok(m.question === 'How far did you run?', 'the typed question')
  ok(m.card.kind === 'amount' && m.card.value === '0.0' && m.card.unit === 'km', 'DD4 "0.0 km"')
  ok(same(m.card.picks, ['5 km', '10 km']), 'the quick picks')
  const named = F.previewModel({ ...d, config: { ...d.config, presets: [{ ...d.config.presets[0], label: 'Short loop' }, d.config.presets[1]] } })
  ok(same(named.card.picks, ['Short loop', '10 km']), 'a named pick reads its name, as the real card does')
  const bath = F.previewModel({ ...d, name: 'Bath', config: { dimension: 'temperature', unitPick: '°F', presets: [{ id: 'a', value: '1', op: 'add' }, { id: 'b', value: '68', op: 'set' }] } })
  ok(same(bath.card.picks, ['1 °F', '68 °F']), `a degree more and a temperature: ${JSON.stringify(bath.card.picks)}`)
  ok(m.tile.unit === 'km this week' && m.row.action === 'Log', 'tile and row')
  ok(m.row.subtitle === 'No goal yet', 'DD4 "No goal yet"')
  const blank = F.previewModel({ ...d, prompt: '' })
  ok(blank.question === 'How many km today?', `a stand-in question (${blank.question})`)
  ok(F.previewModel({ ...F.pickKind(EMPTY_DRAFT, 'yesno'), name: 'Meditate' }).question === 'Meditate today?', 'yes or no')
  ok(F.previewModel({ ...F.pickKind(EMPTY_DRAFT, 'rating'), name: 'Mood' }).card.words.length === 5, 'a rating has five answers')
  ok(F.previewModel({ ...F.pickKind(EMPTY_DRAFT, 'count'), name: 'Water' }).row.action === '+1', 'a count logs +1')
  ok(F.previewModel({ ...F.pickKind(EMPTY_DRAFT, 'notes'), name: 'Garden log' }).color === 'grey', 'no colour is grey')
})

group('settings: a stored tracker as a draft reads back the same', () => {
  const run = {
    substrate: 'number',
    uri: 'at://did:plc:me/app.ethogram.number/run',
    value: {
      name: 'Run',
      inputMethod: 'value',
      unit: 'km',
      scale: 1,
      color: 'brick',
      prompt: 'How far did you run?',
      visibility: 'public',
      presets: [{ id: 'p1', value: 50, op: 'set' }, { id: 'p2', value: 100, op: 'set' }],
      entry: { step: 1, min: 0, max: 1000 },
      goal: { type: 'reach', aggregation: 'sum', targetValue: 200, period: 'week', scope: 'current' },
    },
  }
  const d = F.draftFromTracker(run)
  ok(d.name === 'Run' && d.prompt === 'How far did you run?' && d.config.scale === 1 && d.config.unit === 'km', 'details and input')
  ok(d.config.presets[0].value === '5' && d.config.presets[1].value === '10', 'picks as real values')
  ok(F.kindOf(d) === 'amount', 'an amount')
  const back = buildFields(d)
  ok(back.unit === 'km' && back.scale === 1 && back.presets[0].value === 50 && back.prompt === 'How far did you run?', 'and back')
  ok(same(F.settingsPatch(d, d, run, F.locksFor(run, 3)), {}), 'nothing changed, nothing to save')
  ok(!F.draftChanged(d, d), 'and draftChanged says so')

  const edited = { ...d, name: 'Morning run', prompt: '', config: { ...d.config, unit: 'mi', scale: 2 } }
  const locked = F.settingsPatch(d, edited, run, F.locksFor(run, 3))
  ok(locked.name === 'Morning run' && locked.unit === 'mi', `the edits (${JSON.stringify(locked)})`)
  ok('prompt' in locked && locked.prompt === undefined, 'a cleared question is removed')
  ok(!('scale' in locked), 'precision is fixed once you log')
  ok(F.draftChanged(d, edited), 'draftChanged sees it')
  const free = F.settingsPatch(d, edited, run, F.locksFor(run, 0))
  ok(free.scale === 2, 'with no entries precision can change')
  ok(free.presets && free.presets[0].value === 500, 'and the picks follow it')
  ok(!('goal' in free) && !('visibility' in free), 'goal and visibility have their own setters')
  ok(F.settingsPatch(d, { ...d, name: '  ' }, run).name === undefined && !('name' in F.settingsPatch(d, { ...d, name: '  ' }, run)), 'a name is never cleared')

  const count = { substrate: 'number', uri: 'at://x/y/z', value: { name: 'Water', inputMethod: 'counter', scale: 0, entry: { step: 1, max: 30 } } }
  const cd = F.draftFromTracker(count)
  const stepPatch = F.settingsPatch(cd, { ...cd, config: { ...cd.config, step: 2 } }, count)
  ok(same(stepPatch.entry, { max: 30, step: 2 }), `each tap keeps the guardrail beside it (${JSON.stringify(stepPatch)})`)
  // Said as a sentence, so a goal is never typed there (spec §10.95).
  const taps = (step, unit) => F.tapAddsWords({ ...cd, config: { ...cd.config, step, unit } })
  ok(taps(undefined, 'glasses') === 'Each tap adds 1' && taps(1, '') === 'Each tap adds 1', `a tap of one (${taps(1, 'glasses')})`)
  ok(taps(26, ' rides ') === 'Each tap adds 26 rides' && taps(5, '') === 'Each tap adds 5', `and of more (${taps(26, 'rides')})`)
  ok([undefined, 0, -3, 1, 2.7, 26, '5'].every((step) => F.tapStep({ config: { step } }) === F.shapeOf({ ...cd, config: { ...cd.config, step } }).step), 'the step said is the step the record holds')

  const mood = { substrate: 'number', uri: 'at://x/y/m', value: { name: 'Mood', inputMethod: 'rating', scale: 0, rating: { min: 1, max: 5 } } }
  const md = F.draftFromTracker(mood)
  const ratingPatch = F.settingsPatch(md, { ...md, config: { ...md.config, rating: { min: 0, max: 10, labels: ['Awful'] } } }, mood, F.locksFor(mood, 4))
  ok(ratingPatch.rating.min === 1 && ratingPatch.rating.max === 5 && ratingPatch.rating.labels[0] === 'Awful', 'a rating\'s range is fixed, its names are not')

  const strength = {
    substrate: 'dataset',
    uri: 'at://x/app.ethogram.dataset/s',
    value: {
      name: 'Strength',
      inputMethod: 'form',
      fields: [
        { key: 'exercise', label: 'Exercise', type: 'text' },
        { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 },
      ],
      rollups: [{ key: 'volume', label: 'Volume', expr: 'weight * 2' }],
    },
  }
  const sd = F.draftFromTracker(strength)
  ok(sd.config.fields.length === 2 && sd.config.fields[0].id, 'columns become rows')
  ok(same(buildFields(sd).fields, strength.value.fields), 'and read back')
  const sEdit = { ...sd, config: { ...sd.config, fields: sd.config.fields.map((f) => (f.key === 'weight' ? { ...f, type: 'text', scale: 0, label: 'Load' } : f)) } }
  const sp = F.settingsPatch(sd, sEdit, strength, F.locksFor(strength, 2))
  const w = sp.fields.find((f) => f.key === 'weight')
  ok(w.type === 'number' && w.scale === 1 && w.label === 'Load', 'a column with data keeps its type and precision, renames freely')

  const proj = { substrate: 'project', uri: 'at://x/app.ethogram.project/p', value: { name: 'Reno', milestones: [{ id: 'a', title: 'Plan', done: true, order: 0 }], targetDate: '2026-12-01T00:00:00.000Z' } }
  const pd = F.draftFromTracker(proj)
  ok(pd.config.targetDate === '2026-12-01', 'a project\'s due date as a day')
  ok(!('milestones' in F.settingsPatch(pd, { ...pd, name: 'Kitchen' }, proj)), 'steps are saved by their own actions, never rewritten (done stays done)')

  const game = { substrate: 'game', uri: 'at://x/app.ethogram.game/g', value: { name: 'Darts', inputMethod: 'scorecard', format: 'versus', roundFields: [{ key: 'score', label: 'Score', type: 'number', scale: 0 }] } }
  const gd = F.draftFromTracker(game)
  ok('format' in F.settingsPatch(gd, { ...gd, config: { ...gd.config, format: 'solo' } }, game, F.locksFor(game, 0)), 'a game with no matches can change its format')
  {
    // Once matches exist (P6.6): the format is fixed, a stored score column keeps its type, who wins stays open.
    const edited = { ...gd, config: { ...gd.config, format: 'solo', scoring: { key: 'score', aggregation: 'sum', direction: 'low' }, roundFields: gd.config.roundFields.map((r) => ({ ...r, type: 'text', label: 'Points' })) } }
    const gp = F.settingsPatch(gd, edited, game, F.locksFor(game, 3))
    ok(!('format' in gp), 'a game with matches keeps its format')
    ok(gp.scoring?.direction === 'low', 'who wins can change after matches')
    ok(gp.roundFields?.[0]?.type === 'number' && gp.roundFields?.[0]?.label === 'Points', 'a stored score column keeps its type and takes its new name')
  }
})

group('project steps keep what they had', () => {
  const stored = [
    { id: 'a', title: 'Plan', done: true, doneAt: '2026-10-01T10:00:00.000Z', order: 0 },
    { id: 'b', title: 'Tiles', trackerUri: 'at://x/y/z', order: 1 },
    { id: 'c', title: 'Paint', done: false, order: 2 },
  ]
  const out = F.mergeMilestones(stored, [
    { id: 'c', title: 'Paint walls' },
    { id: 'a', title: 'Plan' },
    { id: 'b', title: 'Tiles', trackerUri: 'at://x/y/z' },
    { id: 'n', title: ' Grout ' },
    { id: 'blank', title: '  ' },
  ])
  ok(out.length === 4, 'a blank new step is dropped')
  ok(out[0].id === 'c' && out[0].title === 'Paint walls' && out[0].order === 0, 'renamed and moved')
  ok(out[1].done === true && out[1].doneAt === stored[0].doneAt, 'a done step stays done')
  ok(out[2].trackerUri === 'at://x/y/z' && !('done' in out[2]), 'a linked step keeps its link, no done')
  ok(out[3].title === 'Grout' && out[3].done === false, 'a new step starts not done')
  ok(F.mergeMilestones(stored, [{ id: 'a', title: '' }])[0].title === 'Plan', 'a step cleared keeps its old title')
})

group('who can see it', () => {
  ok(F.VISIBILITY.public.title === 'Public' && F.VISIBILITY.unlisted.title === 'Off your profile' && F.VISIBILITY.space.title === 'A private space', 'the three words')
  for (const v of Object.values(F.VISIBILITY)) ok(!/—|private[^ ]/i.test(v.description) && !/encrypt/i.test(v.description), `no em dash, never "encrypted" (${v.title})`)
})

group('check-in membership', () => {
  const list = [
    { id: 'morning', name: 'Morning', trackers: ['a', 'b'] },
    { id: 'evening', name: 'Evening', trackers: ['b', 'c'] },
  ]
  ok(same(F.checkinsWith(list, 'b'), ['morning', 'evening']), 'b is in both')
  ok(same(F.checkinsWith(list, 'x'), []), 'x is in none')
  ok(same(F.membershipToggles(['morning'], ['evening']), ['evening', 'morning']), 'add one, drop one')
  ok(same(F.membershipToggles(['morning'], ['morning']), []), 'no change')
  ok(F.checkinTitle(list[1]) === 'Evening check-in', 'D10 "Evening check-in"')
  ok(F.checkinWhen({ schedule: { kind: 'times', count: 1 } }, { times: ['20:30'] }) === '20:30', 'D10 "20:30", from this device')
  ok(F.checkinWhen({ schedule: { kind: 'times', count: 1 } }, {}) === 'Times not set here', 'a device with no times says so')
  ok(F.checkinWhen({ schedule: { kind: 'count', count: 2, period: 'week' } }) === 'Twice a week', 'twice a week')
  ok(F.checkinWhen({ schedule: { kind: 'random', count: 3 } }, { window: { from: '10:00', to: '20:00' } }) === '3 times between 10:00 and 20:00', 'a random window')
  ok(F.checkinWhen({ schedule: { kind: 'anytime' } }) === 'When you start it', 'anytime')
  ok(F.checkinWhen({ paused: true, schedule: { kind: 'times' } }, { times: ['07:00'] }) === 'Paused', 'paused')
})

group('settings: Save checks, removals, renamed keys (review fixes)', () => {
  const rows = [
    { id: 'r1', key: 'exercise', label: 'Exercise', type: 'text' },
    { id: 'r2', key: 'sets', label: 'Sets', type: 'number', scale: 0 },
    { id: 'r3', key: 'reps', label: 'Reps', type: 'number', scale: 0 },
  ]
  const totals = [{ id: 't1', key: 'volume', label: 'Volume', expr: 'sets * reps', unit: 'kg', scale: 0 }]
  const d = { ...EMPTY_DRAFT, substrate: 'dataset', inputMethod: 'form', name: 'Strength', icon: '🏋️', config: { fields: rows, rollups: totals } }
  const stored = { substrate: 'dataset', value: { name: 'Strength', fields: [{ key: 'exercise', label: 'Exercise', type: 'text' }, { key: 'sets', label: 'Sets', type: 'number' }, { key: 'reps', label: 'Reps', type: 'number' }], rollups: [{ key: 'volume', label: 'Volume', expr: 'sets * reps', unit: 'kg', scale: 0 }] } }
  ok(F.settingsBlocker(d, { storedKeys: new Set(['exercise', 'sets', 'reps']) }) === '', 'an intact form saves')
  const blank = { ...d, config: { ...d.config, fields: rows.map((r) => (r.key === 'sets' ? { ...r, label: '' } : r)) } }
  ok(F.settingsBlocker(blank, { storedKeys: new Set(['exercise', 'sets', 'reps']) }) === 'Name every column that holds data', 'a stored column left blank stops Save')
  ok(F.createBlocker(blank) === 'Fix how Volume is worked out, or remove it', 'a total that no longer works out says so')
  ok(F.settingsBlocker({ ...d, name: ' ' }) === 'Name it to save', 'the create rules, worded for saving')
  ok(/column/i.test(F.settingsBlocker({ ...d, config: { fields: [{ id: 'x', key: 'a', label: '', type: 'number' }] } })), 'a form needs a named column (fields minLength 1)')
  const goalGone = { ...d, goal: { type: 'reach', basis: 'field', key: 'weight', aggregation: 'sum', targetValue: 10 } }
  ok(F.createBlocker(goalGone) === 'Choose what the goal measures', 'a goal bound to a missing column stops Create and Save')
  const removed = F.removedParts(stored, { ...d, config: { fields: rows.filter((r) => r.key !== 'sets'), rollups: [] } })
  ok(same(removed.columns, ['Sets']) && same(removed.totals, ['Volume']), 'a removed column and its total are named')
  ok(same(F.removedParts(stored, d), { columns: [], totals: [], metrics: [] }), 'nothing removed')
  // A new column renamed: its key follows, and so do the totals and the goal.
  const fresh = { ...d, config: { fields: [{ id: 'n1', key: 'sets', label: 'Sets', type: 'number' }, { id: 'n2', key: 'reps', label: 'Reps', type: 'number' }], rollups: [{ id: 't', key: 'vol', label: 'Vol', expr: 'sets * reps' }] }, goal: { type: 'reach', basis: 'field', key: 'sets', aggregation: 'sum', targetValue: 3 } }
  const renamed = F.setColumns(fresh, [{ id: 'n1', key: 'rounds', label: 'Rounds', type: 'number' }, fresh.config.fields[1]])
  ok(renamed.config.rollups[0].expr === 'rounds * reps', 'a total follows a renamed column')
  ok(renamed.goal.key === 'rounds', 'a goal follows a renamed column')
  const t2 = F.setTotals({ ...fresh, goal: { type: 'reach', basis: 'rollup', key: 'vol', aggregation: 'sum', targetValue: 1 } }, [{ id: 't', key: 'load', label: 'Load', expr: 'sets * reps' }])
  ok(t2.goal.key === 'load', 'a goal follows a renamed new total')
  // A stored total keeps its unit and scale through an edit.
  const back = serializeRollups(rollupsToRows(stored.value.rollups, () => 'id'), ['sets', 'reps'])
  ok(same(back, [{ key: 'volume', expr: 'sets * reps', label: 'Volume', unit: 'kg', scale: 0 }]), 'rollup unit and scale round-trip')
})

group('yes or no polarity, copies, folders, projects (review fixes)', () => {
  const y = { ...EMPTY_DRAFT, substrate: 'number', inputMethod: 'toggle', name: 'Smoking', config: {} }
  const stop = F.setPolarity(y, 'bad')
  ok(stop.goal?.type === 'limit' && stop.goal.targetValue === 0, 'To stop seeds a daily limit of 0')
  ok(F.setPolarity(stop, 'good').goal?.type === 'streak', 'back to To do: a daily streak')
  const own = { ...y, goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } } }
  ok(same(F.setPolarity(own, 'bad').goal, own.goal), 'a goal of your own is kept')
  ok(F.copyName('Run') === 'Run copy', 'Run copy')
  const long = F.copyName('x'.repeat(100))
  ok([...long].length === 100 && long.endsWith(' copy'), 'a copy of a 100-character name stays at 100')
  const folders = [{ uri: 'at://did:plc:me/app.ethogram.folder/a', value: { name: 'Body' } }, { uri: 'at:space/did:plc:me/app.ethogram.group/x/did:plc:me/app.ethogram.folder/d', space: 'at:space/did:plc:me/app.ethogram.group/x', value: { name: 'Crew' } }]
  ok(same(F.folderChoices(folders, {}).map((f) => f.value.name), ['Body']), 'a group descriptor is never a folder choice')
  // Areas (D-27, P8.4): a tracker in a space by the kind of space.
  const PERSONAL = 'at:space/did:plc:me/app.ethogram.personal/self'
  const GROUP = 'at:space/did:plc:me/app.ethogram.group/x'
  const pulse = { uri: `${PERSONAL}/me/app.ethogram.number/p`, space: PERSONAL, value: { name: 'Resting pulse' } }
  const crewKm = { uri: `${GROUP}/me/app.ethogram.number/k`, space: GROUP, value: { name: 'Crew km' } }
  const run = { uri: 'at://did:plc:me/app.ethogram.number/r', space: null, value: { name: 'Run' } }
  ok(same(F.folderChoices(folders, { tracker: run }).map((f) => f.value.name), ['Body']), 'a public tracker gets the public areas')
  ok(same(F.folderChoices(folders, { tracker: run, partSpace: PERSONAL }).map((f) => f.value.name), ['Body']), 'a public tracker gets them with a part space too')
  ok(F.folderChoices(folders, { tracker: crewKm }).length === 0, 'a group-space tracker gets no areas')
  ok(F.folderChoices(folders, { tracker: crewKm, partSpace: PERSONAL }).length === 0, 'a group-space tracker gets none even where a part can be written')
  ok(same(F.folderChoices(folders, { tracker: pulse, partSpace: PERSONAL }).map((f) => f.value.name), ['Body']), 'a personal-space tracker with a part space gets the public areas')
  ok(F.folderChoices(folders, { tracker: pulse }).length === 0, 'a personal-space tracker without a part space gets no areas')
  ok(F.folderChoices(folders, { tracker: pulse, partSpace: GROUP }).length === 0, 'a group space is never a part space')
  ok(F.folderChoices(folders, { tracker: pulse, partSpace: 'at:space/did:plc:you/app.ethogram.personal/self' }).length === 0, 'someone else’s personal space is not this tracker’s')
  // New tracker: its destination's kind.
  ok(same(F.folderChoices(folders, { inSpace: 'personal', partSpace: PERSONAL }).map((f) => f.value.name), ['Body']), 'a new tracker headed for your private space gets the public areas where a part can be written')
  ok(F.folderChoices(folders, { inSpace: 'personal' }).length === 0, 'a new tracker headed for your private space without a part space gets none')
  ok(F.folderChoices(folders, { inSpace: 'group', partSpace: PERSONAL }).length === 0, 'a new tracker headed for a group’s space gets none')
  ok(F.folderChoices(folders, { inSpace: true, partSpace: PERSONAL }).length === 0, 'a space of unknown kind gets none')
  ok(F.areaSpaceKind(null) === null && F.areaSpaceKind(PERSONAL) === 'personal' && F.areaSpaceKind(GROUP) === 'group' && F.areaSpaceKind(pulse) === 'personal', 'the kind of space a tracker is in')
  ok(F.AREA_CHOICE_NOTES.group === 'A tracker in a group or circle can’t be in an area.', 'the group note, the store’s refusal words')
  ok(F.AREA_CHOICE_NOTES.personal === 'Your private space isn’t available here, so this tracker can’t join an area.', 'the private space note')
  ok(Object.values(F.AREA_CHOICE_NOTES).every((w) => !/folder|—/i.test(w)), 'the notes say area, never folder, and no em dash')
  const whoSrc = readFileSync(new URL('../src/screens/tracker/settings/WhoFields.jsx', import.meta.url), 'utf8')
  const choiceSrc = whoSrc.slice(whoSrc.indexOf('export function FolderChoice'))
  ok(/legend = 'Areas'/.test(choiceSrc) && /label="New area"/.test(choiceSrc) && /'An area'/.test(choiceSrc), 'FolderChoice says Areas, New area and An area')
  ok(!/Folders are public records|New folder|'A folder'/.test(whoSrc), 'no folder words left in WhoFields')
  const p = { ...EMPTY_DRAFT, substrate: 'project', name: 'Reno', config: { milestones: [{ id: 'a', title: 'Demo', done: true }, { id: 'b', title: 'Paint' }, { id: 'c', title: '' }] } }
  ok(F.projectStepsWords(p) === '1 of 2 steps done', 'a project lists its steps, not a goal')
  ok(F.projectStepsWords({ ...p, config: { milestones: [] } }) === 'No steps yet', 'no steps yet')
  ok(same(F.previewModel(p).card.rows, ['Paint']), 'the card shows what is next, not done steps')
  const noSteps = F.previewModel({ ...p, config: { milestones: [] } }).tile
  ok(!noSteps.value && noSteps.note === 'No steps yet' && noSteps.chart === 'none', 'no steps: the board’s empty tile, never 0 of 0')
  ok(goalPeriod({ type: 'reach', aggregation: 'latest', cadence: { frequency: 'daily' } }) === 'day', 'a daily latest goal is read in days')
  ok(goalPeriod({ type: 'reach', aggregation: 'sum', period: 'week' }) === 'week', 'a weekly total in weeks')
})

// Entries `k` days back from the real today (goalPeriods buckets on the real clock).
const daysAgo = (k) => {
  const d = new Date()
  d.setHours(12, 0, 0, 0)
  d.setDate(d.getDate() - k)
  return dayKey(d)
}
const numEntry = (k, value) => ({ uri: `at://did:plc:me/app.ethogram.entry/e${k}`, value: { date: daysAgo(k), value, trackerKind: 'number' } })
const water = (goal, extra = {}) => ({
  uri: 'at://did:plc:me/app.ethogram.number/water',
  substrate: 'number',
  value: { name: 'Water', inputMethod: 'counter', unit: 'glasses', scale: 0, createdAt: new Date(Date.now() - 60 * 864e5).toISOString(), goal, ...extra },
})

group('goal periods: the period under way is never a miss (second review)', () => {
  const goal = { type: 'reach', aggregation: 'latest', direction: 'increase', targetValue: 8, cadence: { frequency: 'daily' } }
  // The artboard's week: 8, 7, 8, 6, 8, 8, then 5 so far today.
  const week = [8, 8, 6, 8, 7, 8].map((v, i) => numEntry(i + 1, v)).concat([numEntry(0, 5)])
  const p = goalPeriods(water(goal), week, goal, 4)
  ok(p.period === 'day' && p.of === 4 && p.met === 3 && !p.current, `5 of 8 today is still under way: the 4 days before it, 3 met (${p.met} of ${p.of})`)
  ok(!p.bars.some((b) => b.key === daysAgo(0)), 'today is left out while it is short')
  const done = week.slice(0, -1).concat([numEntry(0, 9)])
  const q = goalPeriods(water(goal), done, goal, 4)
  ok(q.current && q.of === 4 && q.met === 3 && q.bars[3].met, `a day already met counts (${q.met} of ${q.of}, today last)`)
  const limit = { type: 'limit', targetValue: 2, direction: 'decrease', cadence: { frequency: 'daily' } }
  const r = goalPeriods(water(limit), [numEntry(0, 1), numEntry(1, 3)], limit, 4)
  ok(!r.current && !r.bars.some((b) => b.key === daysAgo(0)), 'a limit under it so far is not yet met: today is left out')
  const young = water(goal, { createdAt: new Date(Date.now() - 1 * 864e5).toISOString() })
  const y = goalPeriods(young, [numEntry(1, 8), numEntry(0, 3)], goal, 4)
  ok(y.of === 1 && y.met === 1, `days before the tracker existed are not read (${y.met} of ${y.of})`)
  const imported = water(goal, { createdAt: new Date().toISOString() })
  ok(goalPeriods(imported, [numEntry(3, 8), numEntry(2, 8)], goal, 4).of === 3, 'imported history older than the record counts from its first day')
})

group('the preview tile and row (second review)', () => {
  const count = { ...F.pickKind(EMPTY_DRAFT, 'count'), name: 'Water', config: { unit: 'glasses' } }
  ok(F.previewModel(count).tile.chart === 'bars', 'a count with no target draws the week, not a 0/1 ring')
  const withGoal = { ...count, goal: { type: 'reach', aggregation: 'latest', targetValue: 8, cadence: { frequency: 'daily' } } }
  const t = F.previewModel(withGoal).tile
  ok(t.chart === 'ring' && t.max === 8, `a count against 8 a day rings 0 of 8 (${t.chart} ${t.max})`)
  // Settings: the tracker as Save would leave it, over its own entries.
  const goal = withGoal.goal
  const stored = water(goal)
  const draft = F.draftFromTracker(stored)
  const entries = [8, 8, 6, 8, 7, 8].map((v, i) => numEntry(i + 1, v)).concat([numEntry(0, 5)])
  const pt = F.previewTracker(stored, draft, F.settingsPatch(draft, draft, stored))
  const tile = tileModel(pt, entries)
  ok(tile.kind === 'ring' && tile.chart.value === 5 && tile.chart.max === 8, `the tile is today's 5 of 8 (${tile.kind} ${tile.chart?.value}/${tile.chart?.max})`)
  ok(/^5 of 8 glasses/.test(rowReading(pt, entries)), `the row reads the list's line: ${rowReading(pt, entries)}`)
  const renamed = { ...draft, name: 'Fluids', color: 'moss', config: { ...draft.config, unit: 'cups' } }
  const pr = F.previewTracker(stored, renamed, F.settingsPatch(draft, renamed, stored))
  ok(pr.value.name === 'Fluids' && pr.value.unit === 'cups' && pr.value.color === 'moss' && pr.value.goal === goal, 'edits show before Save')
  const noGoal = F.previewTracker(stored, { ...draft, goal: null }, {})
  ok(noGoal.value.goal === undefined && tileModel(noGoal, entries).kind === 'bars', 'No goal: the week as bars')
  ok(F.previewTracker(stored, { ...draft, visibility: 'public' }, {}).value.visibility === 'public', 'who sees it follows the draft')
  const sp = { ...stored, space: 'at:space/did:plc:me/app.ethogram.personal/self' }
  ok(F.previewTracker(sp, { ...draft, visibility: 'public' }, {}).value.visibility === undefined, 'a space tracker keeps its space')
  // A workout with rows reads its last session, not "No rows yet".
  const strength = {
    uri: 'at://did:plc:me/app.ethogram.dataset/s',
    substrate: 'dataset',
    value: { name: 'Strength', fields: [{ key: 'exercise', label: 'Exercise', type: 'text' }, { key: 'sets', label: 'Sets', type: 'number' }] },
  }
  const rows = [{ uri: 'at://did:plc:me/app.ethogram.entry/r1', value: { date: daysAgo(0), trackerKind: 'dataset', createdAt: new Date().toISOString(), fields: [{ key: 'exercise', text: 'Squat' }, { key: 'sets', value: 5 }] } }]
  const sd = F.draftFromTracker(strength)
  const st = tileModel(F.previewTracker(strength, sd, {}), rows)
  ok(st.kind === 'session' && st.chart.rows.length === 1, `a workout with rows shows its last session (${st.kind})`)
})

group('from another app: the rail draws the preview\'s figures (P6.18)', () => {
  const posts = { collection: 'app.bsky.feed.post', metric: 'count' }
  const facts = { records: 40, capped: false, days: 11, total: 21, past: 9, today: 2, last7: [1, null, 3, 2, 2, 1, 2], dates: [], firstDate: '' }
  const withPast = F.autoPreviewTile(facts, { connection: posts, importPast: true })
  ok(withPast && withPast.value === '2' && withPast.unit === 'posts', `today's figure: ${JSON.stringify(withPast)}`)
  ok(withPast.note === 'Today. 11 posts in the last 7 days' && withPast.values.join(',') === '1,,3,2,2,1,2', `with an import, the last seven days: ${withPast.note} ${withPast.values}`)
  ok(withPast.subtitle === '2 posts today · automatic', `the row's line: ${withPast.subtitle}`)
  const fromToday = F.autoPreviewTile({ ...facts, today: 1, last7: [1, null, 3, 2, 2, 1, 1] }, { connection: posts })
  ok(fromToday.unit === 'post' && fromToday.note === 'Today, its first day', `without one, it counts from today: ${fromToday.unit} ${fromToday.note}`)
  ok(fromToday.values.slice(0, 6).every((v) => v == null) && fromToday.values[6] === 1, 'and only today has a bar')
  const artists = F.autoPreviewTile({ ...facts, today: 3 }, { connection: { collection: 'fm.teal.alpha.feed.play', metric: 'distinct', field: 'artists.artistName' }, unit: 'artists', importPast: true })
  ok(artists.unit === 'artists' && /^Today\. 11 artists/.test(artists.note), `a distinct count in its unit: ${artists.unit} ${artists.note}`)
  ok(F.autoPreviewTile(null) === null && F.autoPreviewTile({ ...facts, records: 0 }) === null && F.autoPreviewTile({ ...facts, days: 0 }) === null, 'nothing to draw: the tile says it fills in once made')
  ok([withPast.note, fromToday.note, withPast.subtitle].every((w) => !w.includes('—')), 'no em dashes')
})

group('settings: a stored change read again keeps the column rows (P6.18)', () => {
  const strength = {
    substrate: 'dataset',
    uri: 'at://x/app.ethogram.dataset/s',
    value: {
      name: 'Strength',
      fields: [
        { key: 'exercise', label: 'Exercise', type: 'text' },
        { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 },
      ],
      rollups: [{ key: 'volume', label: 'Volume', expr: 'weight * 2' }],
    },
  }
  const shown = F.draftFromTracker(strength)
  const fresh = F.draftFromTracker(strength)
  ok(fresh.config.fields[0].id !== shown.config.fields[0].id, 'a read mints new row ids (why they must be kept)')
  // Another device renamed a column and added one: the rows it didn't add keep their ids.
  const edited = { ...strength, value: { ...strength.value, fields: [{ ...strength.value.fields[0], label: 'Lift' }, strength.value.fields[1], { key: 'reps', label: 'Reps', type: 'number' }] } }
  const next = F.keepRowIds(shown, F.draftFromTracker(edited))
  ok(next.config.fields[0].id === shown.config.fields[0].id && next.config.fields[1].id === shown.config.fields[1].id, 'each stored column keeps its row id, matched by key')
  ok(next.config.fields[0].label === 'Lift', 'and takes the stored change')
  ok(next.config.fields[2].id && !shown.config.fields.some((f) => f.id === next.config.fields[2].id), 'a new column gets a new id')
  ok(next.config.rollups[0].id === shown.config.rollups[0].id, 'a total keeps its row id too')
  ok(same(buildFields(next).fields, buildFields(F.draftFromTracker(edited)).fields), 'what it would save is unchanged')
  const game = { substrate: 'game', uri: 'at://x/app.ethogram.game/g', value: { name: 'Darts', inputMethod: 'scorecard', format: 'versus', roundFields: [{ key: 'score', label: 'Score', type: 'number', scale: 0 }] } }
  const gShown = F.draftFromTracker(game)
  const gNext = F.keepRowIds(gShown, F.draftFromTracker({ ...game, value: { ...game.value, name: 'Darts night' } }))
  ok(gNext.config.roundFields[0].id === gShown.config.roundFields[0].id && gNext.name === 'Darts night', 'a game\'s round columns too, when another field changed')
  const run = { substrate: 'number', uri: 'at://x/app.ethogram.number/r', value: { name: 'Run', inputMethod: 'value', scale: 1, unit: 'km' } }
  const rd = F.draftFromTracker(run)
  ok(F.keepRowIds(rd, rd) === rd && F.keepRowIds(null, rd) === rd, 'nothing to keep: the draft as read')
})

/* ==========================================================================
   Units (D-24, D-25, P8.1): the Measures control, its goal and its locks.
   Each group pins the units viewer and resets it after.
   ========================================================================== */

const ME = 'did:plc:me'
function asViewer(system, fn) {
  U.setUnitsViewer({ system, did: ME })
  try {
    fn()
  } finally {
    U.setUnitsViewer({ system: null, did: null })
  }
}
const amountDraft = (extra = {}) => ({
  ...F.pickKind(EMPTY_DRAFT, 'amount'),
  name: 'Run',
  config: { unit: 'km', scale: 1, presets: [{ id: 'a', value: '5', op: 'set' }, { id: 'b', value: '10', op: 'set' }] },
  goal: { type: 'reach', aggregation: 'sum', targetValue: 200, period: 'week', scope: 'current' },
  ...extra,
})
const measuredRun = (extra = {}) => ({
  substrate: 'number',
  uri: `at://${ME}/app.ethogram.number/run`,
  value: {
    name: 'Run',
    inputMethod: 'value',
    dimension: 'distance',
    unit: 'm',
    scale: 3,
    presets: [{ id: 'p1', value: 5000000, op: 'set' }, { id: 'p2', value: 1609344, op: 'set' }],
    goal: { type: 'reach', aggregation: 'sum', targetValue: 20000000, period: 'week', scope: 'current' },
    ...extra,
  },
})

group('units: Measures on an amount moves its goal, never its typed picks', () => {
  asViewer('metric', () => {
    const d = amountDraft()
    ok(F.draftMeasure(d) === null, 'a free-text amount measures nothing')
    ok(!('dimension' in d.config) && !('unitPick' in d.config), 'and carries no measure keys')
    const km = F.setMeasure(d, 'distance', 'km')
    const dm = F.draftMeasure(km)
    ok(dm && dm.dimension === 'distance' && dm.unit === 'km' && dm.scale === 3, `Measure as distance in km (${JSON.stringify(dm && { ...dm, measure: undefined })})`)
    ok(km.config.dimension === 'distance' && km.config.unitPick === 'km', 'the draft names the dimension and the pick')
    ok(km.config.unit === 'km' && km.config.scale === 1, 'the free-text unit and precision are kept, hidden')
    ok(km.goal.targetValue === 20000000, `20 km a week (200 at 1 place) is 20000000 m at scale 3 (${km.goal.targetValue})`)
    ok(same(km.config.presets.map((p) => p.value), ['5', '10']), 'quick picks stay as typed')
    const built = buildFields(km)
    ok(built.dimension === 'distance' && built.unit === 'm' && built.scale === 3 && !('unitOverride' in built), `the record: base unit and scale, no pin on metric (${JSON.stringify(built)})`)
    ok(same(built.presets.map((p) => p.value), [5000000, 10000000]), 'picks stored in metres')
    ok(F.setMeasure(km, 'distance', 'km') === km, 'the same measure is no change')
    ok(F.setMeasure(F.pickKind(EMPTY_DRAFT, 'count'), 'distance') === F.pickKind(EMPTY_DRAFT, 'count') || !F.draftMeasure(F.setMeasure(F.pickKind(EMPTY_DRAFT, 'count'), 'distance')), 'a count never measures')
    const sysDefault = F.setMeasure(amountDraft(), 'mass')
    ok(sysDefault.config.unitPick === 'kg', 'with no unit given, the owner\'s system\'s')

    // A pin change leaves the goal (base) and re-expresses the picks.
    const mi = F.setMeasureUnit(km, 'mi')
    ok(mi.config.unitPick === 'mi' && mi.goal === km.goal, 'a pin never moves the stored goal')
    ok(Math.abs(Number(mi.config.presets[0].value) - 3.10686) < 1e-4, `5 km reads 3.107 mi at full precision (${mi.config.presets[0].value})`)
    const mib = buildFields(mi)
    ok(mib.unitOverride === 'mi' && same(mib.presets.map((p) => p.value), [5000000, 10000000]), `pinned miles on metric, the picks the same metres (${JSON.stringify(mib)})`)
    ok(F.setMeasureUnit(mi, 'kg') === mi && F.setMeasureUnit(mi, 'mi') === mi, 'a unit of another dimension, or the same one, is no change')

    // Another dimension: the goal reads the same number in the new unit.
    const kg = F.setMeasure(km, 'mass', 'kg')
    ok(kg.goal.targetValue === 200000, `20 km becomes 20 kg (200000 at grams' scale 1): ${kg.goal.targetValue}`)

    // Back to Something else: the typed unit and precision return, the goal in them.
    const free = F.setMeasure(km, '')
    ok(!('dimension' in free.config) && !('unitPick' in free.config) && F.draftMeasure(free) === null, 'Something else drops the keys')
    ok(free.config.unit === 'km' && free.config.scale === 1 && free.goal.targetValue === 200, `km at 1 place again, 20 km a week (${JSON.stringify(free.goal)})`)
    ok(same(buildFields(free), buildFields(d)), 'and builds what it built before')
    const freeMi = F.setMeasure(mi, '')
    ok(freeMi.config.unit === 'mi' && freeMi.goal.targetValue === 124 && freeMi.config.presets[0].value === '3.1', `a pick of miles comes back as miles, at the precision (${freeMi.config.unit} ${freeMi.goal.targetValue} ${freeMi.config.presets[0].value})`)
    const fromIdea = F.setMeasure(F.draftFromIdea(PRESETS['athlete-run']), '')
    ok(fromIdea.config.unit === 'km', `nothing typed: the pick becomes the free-text unit (${fromIdea.config.unit})`)

    // Precision is hidden while it measures: it moves only the hidden figure.
    const p2 = F.setPrecision(km, 2)
    ok(p2.config.scale === 2 && p2.goal === km.goal, 'setPrecision on a measured amount leaves the goal')

    // Leaving the amount kind drops the measure.
    const auto = F.pickKind(km, 'auto')
    ok(auto.connection && !('dimension' in auto.config) && !('unitPick' in auto.config), 'one that logs itself measures nothing')
    ok(!('dimension' in F.pickKind(km, 'count').config), 'nor does a count')
  })
})

group('units: how precise a measured amount is (D-54)', () => {
  const ozOf = (n) => U.displayToStored(n, U.measureOfSpec({ dimension: 'volume' }), { unit: 'fl oz' })
  const water = (extra = {}) => ({
    ...F.pickKind(EMPTY_DRAFT, 'amount'),
    name: 'Water',
    icon: '💧',
    config: { dimension: 'volume', unitPick: 'fl oz', unit: '', scale: 1, presets: [{ id: 'a', value: '8', op: 'set' }, { id: 'b', value: '16.9', op: 'set' }, { id: 'c', value: '17', op: 'set' }, { id: 'd', value: '0.3', op: 'set' }, { id: 'e', value: '', op: 'set' }] },
    goal: { type: 'reach', aggregation: 'sum', period: 'day', scope: 'current', targetValue: ozOf(67.6), checkpoints: [{ value: ozOf(33.8) }] },
    ...extra,
  })
  asViewer('imperial', () => {
    const d = water()
    ok(F.draftMeasure(d).places === 1, 'fl oz reads at its own tenth to begin with')
    ok(same(F.precisionOptions(1, U.placesOffered('fl oz', 'volume')).map((o) => o.label), ['5', '5.2', '5.25']) && same(F.precisionOptions(0, U.placesOffered('ml', 'volume')).map((o) => o.value), [0, 1]), 'the choices are the unit’s, as a typed unit’s read')
    const whole = F.setPlaces(d, 0)
    ok(same(whole.config.precision, { unit: 'fl oz', places: 0 }) && F.draftMeasure(whole).places === 0, `whole fl oz (${JSON.stringify(whole.config.precision)})`)
    ok(same(whole.config.presets.map((p) => p.value), ['8', '17', '']), `its picks are whole: one that reads as another, or as nothing, goes, and a row still being typed stays (${JSON.stringify(whole.config.presets.map((p) => p.value))})`)
    ok(whole.goal.targetValue === ozOf(68) && whole.goal.checkpoints[0].value === ozOf(34), `a goal of 67.6 is 68, its checkpoint 34 (${JSON.stringify(whole.goal)})`)
    ok(d.config.precision === undefined && d.goal.targetValue === ozOf(67.6) && d.config.presets.length === 5, 'the draft it came from is untouched')
    const exact = F.setPlaces(water({ goal: { ...d.goal, targetValue: ozOf(64), checkpoints: undefined } }), 0)
    ok(exact.goal.targetValue === ozOf(64), 'a goal already whole keeps the very integer it had')
    ok(F.setPlaces(water({ goal: { ...d.goal, targetValue: ozOf(0.4), checkpoints: undefined } }), 0).goal.targetValue === ozOf(1), 'one that would read 0 is the least it can show')
    const back = F.setPlaces(whole, 1)
    ok(!('precision' in back.config) && back.goal === whole.goal && back.config.presets === whole.config.presets, 'back to the unit’s own places removes the key, and more places move nothing')
    ok(F.setPlaces(whole, 0) === whole && F.setPlaces(d, 3) === d && F.setPlaces(d, -1) === d && F.setPlaces(F.pickKind(EMPTY_DRAFT, 'count'), 0).config?.precision === undefined, 'the same places, ones not offered, and a tracker that measures nothing: no change')
    ok(F.previewModel(whole).card.value === '0' && F.previewModel(d).card.value === '0.0' && same(F.previewModel(whole).card.picks, ['8 fl oz', '17 fl oz']), 'the preview shows it')
    ok(F.goalLineFor(whole.goal, F.shapeOf(whole)).startsWith('68 fl oz') && same(F.shapeOf(whole).precision, { unit: 'fl oz', places: 0 }), `and the goal’s line (${F.goalLineFor(whole.goal, F.shapeOf(whole))})`)

    const built = buildFields(whole)
    ok(same(built.precision, { unit: 'fl oz', places: 0 }) && built.unit === 'ml' && built.scale === 1 && !('unitOverride' in built) && built.goal.targetValue === ozOf(68), `the record: millilitres as ever, with how it is read (${JSON.stringify(built)})`)
    ok(!('precision' in buildFields(d)), 'nothing is written for the unit’s own places')

    // Another unit keeps the choice for the first; another dimension, a typed unit or another app's records drop it.
    const ml = F.setMeasureUnit(whole, 'ml')
    ok(F.draftMeasure(ml).places === 0 && same(ml.config.precision, whole.config.precision) && F.draftMeasure(F.setMeasureUnit(ml, 'fl oz')).places === 0, 'millilitres read as they do, and fl oz still whole on the way back')
    ok(F.draftMeasure(F.setMeasureUnit(whole, 'L')).places === 2, 'litres at their own two')
    ok(!('precision' in F.setMeasure(whole, 'mass', 'oz').config), 'a weight starts at its own places')
    const typed = F.setMeasure(whole, '')
    ok(!('precision' in typed.config) && typed.config.scale === 0 && typed.goal.targetValue === 68, `a typed unit takes the places chosen as its precision (${JSON.stringify(typed.config)} ${typed.goal.targetValue})`)
    ok(!('precision' in F.pickKind(whole, 'auto').config) && !('precision' in F.pickKind(whole, 'count').config), 'one that logs itself, or counts, has none')

    // A metric on the amount is a target too; one on a count is not.
    const withM = { ...d, metrics: [{ key: 'best', label: 'Best', basis: 'value', aggregation: 'max', period: 'all', goal: { type: 'reach', direction: 'increase', targetValue: ozOf(20.4) } }, { key: 'n', label: 'Logs', basis: 'count', aggregation: 'sum', period: 'week', goal: { type: 'reach', direction: 'increase', targetValue: 5 } }] }
    ok(same(F.setPlaces(withM, 0).metrics.map((m) => m.goal.targetValue), [ozOf(20), 5]), 'a metric’s target on it rounds too, a count’s never')
  })
  asViewer('imperial', () => {
    // Settings: open once logged, and the only thing saved is what changed.
    const built = buildFields(water({ goal: null, config: { dimension: 'volume', unitPick: 'fl oz', presets: [{ id: 'a', value: '8', op: 'set' }] } }))
    const t = { substrate: 'number', uri: `at://${ME}/app.ethogram.number/water`, value: built }
    const locks = F.locksFor(t, 12)
    const open = F.draftFromTracker(t)
    const patch = F.settingsPatch(open, F.setPlaces(open, 0), t, locks)
    ok(same(patch, { precision: { unit: 'fl oz', places: 0 } }), `logged 12 times, How precise still saves, alone (${JSON.stringify(patch)})`)
    const kept = { ...t, value: { ...built, ...patch } }
    const reopened = F.draftFromTracker(kept)
    ok(F.draftMeasure(reopened).places === 0 && same(F.settingsPatch(reopened, reopened, kept, locks), {}) && same(F.settingsPatch(reopened, { ...reopened, name: 'Water, daily' }, kept, locks), { name: 'Water, daily' }), 'it reads back as it was saved, and another edit leaves it')
    const undone = F.settingsPatch(reopened, F.setPlaces(reopened, 1), kept, locks)
    ok('precision' in undone && undone.precision === undefined, 'back to its own places removes the key')
    const odd = { ...t, value: { ...built, precision: { unit: 'km', places: 0 } } }
    ok(!('precision' in F.draftFromTracker(odd).config), 'one for no unit of a volume is read as none')
    const free = { substrate: 'number', uri: `at://${ME}/app.ethogram.number/f`, value: { name: 'Water', inputMethod: 'value', unit: 'fl oz', scale: 1 } }
    const fd = F.draftFromTracker(free)
    ok(same(F.settingsPatch(fd, F.setPlaces(F.setMeasure(fd, 'volume', 'fl oz'), 0), free, F.locksFor(free, 3)), {}), 'a free-text one already logged never takes it')
  })
})

group('units: how precise a form’s measured column is (D-54)', () => {
  asViewer('metric', () => {
    const kg = (n) => U.displayToStored(n, U.measureOfSpec({ dimension: 'mass' }), { unit: 'kg' })
    const metric = (key, field) => ({ key, label: key, basis: 'field', field, aggregation: 'max', period: 'all', goal: { type: 'reach', direction: 'increase', targetValue: kg(100.4) } })
    const d = {
      ...F.pickKind(EMPTY_DRAFT, 'form'),
      name: 'Strength',
      config: {
        fields: [
          { id: 'r1', key: 'weight', label: 'Weight', type: 'number', dimension: 'mass', unitPick: 'kg' },
          { id: 'r2', key: 'bar', label: 'Bar', type: 'number', dimension: 'mass', unitPick: 'kg' },
          { id: 'r3', key: 'reps', label: 'Reps', type: 'number', scale: 0 },
        ],
        rollups: [],
      },
      goal: { type: 'reach', basis: 'field', key: 'weight', aggregation: 'latest', direction: 'increase', targetValue: kg(82.4) },
      metrics: [metric('heavy', 'weight'), metric('bars', 'bar')],
    }
    const w = F.setColumnPlaces(d, 'r1', 0)
    ok(same(w.config.fields[0].precision, { unit: 'kg', places: 0 }) && F.columnMeasure(w.config.fields[0]).places === 0 && w.config.fields[1] === d.config.fields[1], 'one column, whole kg')
    ok(w.goal.targetValue === kg(82) && same(w.metrics.map((m) => m.goal.targetValue), [kg(100), kg(100.4)]), 'its goal and its metric round, the other column’s don’t')
    ok(F.setColumnPlaces(d, 'r2', 0).goal === d.goal, 'nor does a goal on another column')
    ok(F.setColumnPlaces(d, 'r3', 0) === d && F.setColumnPlaces(d, 'nope', 0) === d, 'a column that measures nothing, or isn’t there: no change')
    const built = buildFields(w)
    ok(same(built.fields[0].precision, { unit: 'kg', places: 0 }) && !('precision' in built.fields[1]) && built.fields[0].unit === 'g', `stored on the column alone (${JSON.stringify(built.fields[0])})`)

    const t = { substrate: 'dataset', uri: `at://${ME}/app.ethogram.dataset/s`, value: buildFields(d) }
    const locks = F.locksFor(t, 4)
    const open = F.draftFromTracker(t)
    const rowId = open.config.fields.find((r) => r.key === 'bar').id
    const patch = F.settingsPatch(open, F.setColumnPlaces(open, rowId, 0), t, locks)
    ok(same(Object.keys(patch), ['fields', 'metrics']) && patch.metrics[1].goal.targetValue === kg(100) && same(patch.metrics[0], t.value.metrics[0]) && same(patch.fields[1].precision, { unit: 'kg', places: 0 }) && patch.fields[1].dimension === 'mass' && !('precision' in patch.fields[0]), `a column with data takes it in settings (${JSON.stringify(patch)})`)
    const kept = { ...t, value: { ...t.value, ...patch } }
    const again = F.draftFromTracker(kept)
    ok(F.columnMeasure(again.config.fields[1]).places === 0 && same(F.settingsPatch(again, again, kept, locks), {}), 'and reads back')
    const off = F.settingsPatch(again, F.setColumnPlaces(again, again.config.fields[1].id, 1), kept, locks)
    ok(off.fields && !('precision' in off.fields[1]), 'its own places remove the key')
  })
})

group('units: a form column measures, and a goal bound to it moves with it', () => {
  asViewer('imperial', () => {
    const d = {
      ...F.pickKind(EMPTY_DRAFT, 'form'),
      name: 'Strength',
      config: {
        fields: [
          { id: 'r1', key: 'exercise', label: 'Exercise', type: 'text' },
          { id: 'r2', key: 'weight', label: 'Weight', type: 'number', unit: 'lb', scale: 1 },
        ],
        rollups: [],
      },
      goal: { type: 'reach', basis: 'field', key: 'weight', aggregation: 'latest', direction: 'increase', targetValue: 2000 },
    }
    const m = F.setColumnMeasure(d, 'r2', 'mass')
    const row = m.config.fields[1]
    ok(row.dimension === 'mass' && row.unitPick === 'lb' && row.unit === 'lb' && row.scale === 1, `the column measures weight in lb (${JSON.stringify(row)})`)
    ok(F.columnMeasure(row)?.unit === 'lb' && F.columnMeasure(m.config.fields[0]) === null, 'columnMeasure reads it; a text column never measures')
    ok(m.goal.targetValue === 907185, `200 lb (2000 at 1 place) is 90718.5 g (${m.goal.targetValue})`)
    ok(buildFields(m).fields[1].dimension === 'mass' && buildFields(m).fields[1].unit === 'g', 'stored in grams')
    const kg = F.setColumnMeasure(m, 'r2', 'mass', 'kg')
    ok(kg.goal === m.goal && kg.config.fields[1].unitPick === 'kg', 'a pin on a column leaves its goal')
    const back = F.setColumnMeasure(m, 'r2', '')
    ok(!('dimension' in back.config.fields[1]) && back.goal.targetValue === 2000, `back to free text: 200 lb again (${back.goal.targetValue})`)
    const other = { ...d, goal: { ...d.goal, key: 'exercise' } }
    ok(F.setColumnMeasure(other, 'r2', 'mass').goal === other.goal, 'a goal bound to another column stays')
    ok(F.setColumnMeasure(d, 'nope', 'mass') === d && F.setColumnMeasure(d, 'r1', 'mass') === d, 'an unknown row, or a text column, is no change')
  })
  // A goal on a total (stored at scale 0) moves when the column it reads
  // changes what the total measures.
  asViewer('metric', () => {
    const d = {
      ...F.pickKind(EMPTY_DRAFT, 'form'),
      name: 'Strength',
      config: {
        fields: [
          { id: 'r1', key: 'reps', label: 'Reps', type: 'number' },
          { id: 'r2', key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 },
        ],
        rollups: [{ id: 'v1', key: 'volume', label: 'Volume', expr: 'reps * weight' }],
      },
      goal: { type: 'reach', basis: 'rollup', key: 'volume', aggregation: 'sum', direction: 'increase', targetValue: 5000 },
    }
    const m = F.setColumnMeasure(d, 'r2', 'mass')
    ok(m.goal.targetValue === 5000000, `a 5,000 kg total is 5,000,000 g once weight measures (${m.goal.targetValue})`)
    const back = F.setColumnMeasure(m, 'r2', '')
    ok(back.goal.targetValue === 5000, `back to free text: 5,000 again (${back.goal.targetValue})`)
    const kg = F.setColumnMeasure(m, 'r2', 'mass', 'lb')
    ok(kg.goal === m.goal, 'a pin on the column leaves the total\'s goal (it stays mass)')
    const reps = F.setColumnMeasure(d, 'r1', 'mass')
    ok(reps.goal.targetValue === 5000000, 'measuring the other factor measures the total the same way')
  })
})

group('units: a stored measured tracker as a draft reads back exactly', () => {
  for (const system of ['metric', 'imperial']) {
    asViewer(system, () => {
      for (const pin of [undefined, 'yd', system === 'metric' ? 'mi' : 'km']) {
        const t = measuredRun(pin ? { unitOverride: pin } : {})
        const d = F.draftFromTracker(t)
        const want = pin || (system === 'metric' ? 'km' : 'mi')
        ok(d.config.dimension === 'distance' && d.config.unitPick === want && d.config.unit === '' && d.config.scale === U.decimalsFor(want), `${system}, pin ${pin || 'none'}: the draft picks ${want} (${JSON.stringify(d.config)})`)
        const b = buildFields(d)
        ok(b.dimension === 'distance' && b.unit === 'm' && b.scale === 3 && b.unitOverride === pin, `${system}, pin ${pin || 'none'}: buildFields gives the record's measure back (${JSON.stringify({ u: b.unit, s: b.scale, o: b.unitOverride })})`)
        ok(same(b.presets.map((p) => p.value), [5000000, 1609344]), `${system}, pin ${pin || 'none'}: the stored picks exactly`)
        ok(same(F.settingsPatch(d, d, t, F.locksFor(t, 3)), {}) && !F.draftChanged(d, d), `${system}, pin ${pin || 'none'}: nothing to save`)
      }
    })
  }
  asViewer('metric', () => {
    const strength = {
      substrate: 'dataset',
      uri: `at://${ME}/app.ethogram.dataset/s`,
      value: { name: 'Strength', inputMethod: 'form', fields: [{ key: 'exercise', label: 'Exercise', type: 'text' }, { key: 'weight', label: 'Weight', type: 'number', dimension: 'mass', unit: 'g', scale: 1, unitOverride: 'lb' }] },
    }
    const sd = F.draftFromTracker(strength)
    ok(sd.config.fields[1].dimension === 'mass' && sd.config.fields[1].unitPick === 'lb', 'a measured column comes back with its pick')
    ok(same(buildFields(sd).fields, strength.value.fields), `and builds the same columns (${JSON.stringify(buildFields(sd).fields)})`)
  })
})

group('units: what it measures is fixed once you log, its unit is not', () => {
  asViewer('metric', () => {
    const t = measuredRun()
    const locks = F.locksFor(t, 3)
    ok(locks.dimension === true && locks.dimension === locks.scale, 'the dimension locks with the precision, on the same entries')
    ok(F.locksFor(t, 0).dimension === false, 'no entries: free')
    ok(F.locksFor({ substrate: 'dataset', value: { fields: [] } }, 3).dimension === false, 'a form locks its columns, not a dimension')
    ok(lockNote(locks.count) === 'Fixed once you log: 3 entries already use it. Duplicate the tracker to start fresh.', 'and says so in the lock words precision uses')

    const d = F.draftFromTracker(t)
    const pinned = F.setMeasureUnit(d, 'mi')
    const pp = F.settingsPatch(d, pinned, t, locks)
    ok(same(Object.keys(pp), ['unitOverride']) && pp.unitOverride === 'mi', `a pin saves after logging, nothing else (${JSON.stringify(pp)})`)
    const pv = F.previewTracker(t, pinned, pp)
    ok(pv.uri === t.uri && pv.value.dimension === 'distance' && pv.value.unitOverride === 'mi' && pv.value.unit === 'm', 'the settings preview keeps the uri (its owner) and carries the pin')
    const unpin = F.settingsPatch(F.draftFromTracker(measuredRun({ unitOverride: 'mi' })), F.setMeasureUnit(F.draftFromTracker(measuredRun({ unitOverride: 'mi' })), 'km'), measuredRun({ unitOverride: 'mi' }), locks)
    ok('unitOverride' in unpin && unpin.unitOverride === undefined, 'back to the system\'s unit removes the pin')
    const freed = F.settingsPatch(d, F.setMeasure(d, ''), t, locks)
    ok(!('dimension' in freed) && !('unit' in freed) && !('scale' in freed) && !('presets' in freed), `locked: a measured record stays measured (${JSON.stringify(freed)})`)

    const free = { substrate: 'number', uri: `at://${ME}/app.ethogram.number/f`, value: { name: 'Run', inputMethod: 'value', unit: 'km', scale: 1, presets: [{ id: 'a', value: 50, op: 'set' }] } }
    const fd = F.draftFromTracker(free)
    const toMeasure = F.setMeasure(fd, 'distance', 'mi')
    const held = F.settingsPatch(fd, toMeasure, free, F.locksFor(free, 3))
    ok(same(held, {}), `locked: a free-text record never takes a dimension, a pin, a base unit or base picks (${JSON.stringify(held)})`)
    const open = F.settingsPatch(fd, toMeasure, free, F.locksFor(free, 0))
    ok(open.dimension === 'distance' && open.unit === 'm' && open.scale === 3 && open.unitOverride === 'mi' && open.presets[0].value === 8046720, `with no entries it becomes measured (${JSON.stringify(open)})`)
    const back = F.settingsPatch(d, F.setMeasure(d, ''), t, F.locksFor(t, 0))
    ok('dimension' in back && back.dimension === undefined && back.unit === 'km' && back.scale === 2, `and a measured one back to free text (${JSON.stringify(back)})`)

    // Locked columns: a measured one keeps its measure and takes a pin; a free one stays free.
    const strength = {
      substrate: 'dataset',
      uri: `at://${ME}/app.ethogram.dataset/s`,
      value: {
        name: 'Strength',
        fields: [
          { key: 'weight', label: 'Weight', type: 'number', dimension: 'mass', unit: 'g', scale: 1 },
          { key: 'load', label: 'Load', type: 'number', unit: 'kg', scale: 1 },
        ],
      },
    }
    const sd = F.draftFromTracker(strength)
    const edited = { ...sd, config: { ...sd.config, fields: sd.config.fields.map((r) => (r.key === 'weight' ? { ...r, unitPick: 'lb' } : { ...r, dimension: 'mass', unitPick: 'kg' })) } }
    const sp = F.settingsPatch(sd, edited, strength, F.locksFor(strength, 2))
    const w = sp.fields.find((f) => f.key === 'weight')
    const l = sp.fields.find((f) => f.key === 'load')
    ok(w.dimension === 'mass' && w.unit === 'g' && w.scale === 1 && w.unitOverride === 'lb', `a measured column keeps its measure, takes its pin (${JSON.stringify(w)})`)
    ok(!('dimension' in l) && !('unitOverride' in l) && l.unit === 'kg' && l.scale === 1, `a free-text column with data stays free text (${JSON.stringify(l)})`)
  })
})

group('units: the preview, the question, ideas and the goal line read the owner\'s unit', () => {
  asViewer('metric', () => {
    const km = F.setMeasure(amountDraft({ prompt: '' }), 'distance', 'km')
    const m = F.previewModel(km)
    ok(m.card.value === '0.00' && m.card.unit === 'km' && same(m.card.picks, ['5 km', '10 km']), `"0.00 km", picks in km (${JSON.stringify(m.card)})`)
    ok(m.tile.value === '0.00' && m.tile.unit === 'km this week', 'the tile too')
    ok(m.question === 'How many km today?', `the stand-in question (${m.question})`)
    ok(F.questionFor({ substrate: 'number', inputMethod: 'value', name: 'Run', unit: 'm', scale: 3, dimension: 'distance' }) === 'How many km today?', 'never the base unit')
    ok(F.goalLineFor(km.goal, F.shapeOf(km)) === '20 km a week, in total', `20 km a week (${F.goalLineFor(km.goal, F.shapeOf(km))})`)
    ok(F.stepValue('goal', km) === '20 km a week, in total', 'and the step list says so')
    ok(F.shapeOf(km).dimension === 'distance' && !('unitOverride' in F.shapeOf(km)) && !('dimension' in F.shapeOf(amountDraft())), 'shapeOf carries the measure only when it measures')
    const range = { type: 'range', min: 7000000, max: 9000000 }
    ok(F.goalLineFor(range, F.shapeOf(km)) === '7 to 9 km', `a range (${F.goalLineFor(range, F.shapeOf(km))})`)
    ok(F.ideaWords(PRESETS['athlete-run']) === 'An amount · km', `an idea names its owner's unit (${F.ideaWords(PRESETS['athlete-run'])})`)
    // A rollup's goal is stored at scale 0, in the base unit.
    const ds = { substrate: 'dataset', fields: [{ key: 'reps', label: 'Reps', type: 'number', scale: 0 }, { key: 'weight', label: 'Weight', type: 'number', dimension: 'mass', unit: 'g', scale: 1 }], rollups: [{ key: 'volume', label: 'Volume', expr: 'reps * weight', dimension: 'mass' }] }
    ok(F.goalLineFor({ type: 'reach', basis: 'rollup', key: 'volume', aggregation: 'sum', targetValue: 5000000, period: 'week' }, ds) === '5,000 kg a week, in total', `a rollup goal at scale 0 (${F.goalLineFor({ type: 'reach', basis: 'rollup', key: 'volume', aggregation: 'sum', targetValue: 5000000, period: 'week' }, ds)})`)
    ok(F.goalLineFor({ type: 'reach', basis: 'field', key: 'weight', aggregation: 'latest', targetValue: 1000000 }, ds) === '100 kg, the latest one', 'a measured column goal at its scale')
    // Free text unchanged.
    ok(F.goalLineFor(amountDraft().goal, F.shapeOf(amountDraft())) === '20 km a week, in total', 'a free-text km reads as before')
    ok(F.previewModel(amountDraft()).card.value === '0.0', 'and opens at its precision')
  })
  asViewer('imperial', () => {
    const km = F.setMeasure(amountDraft({ prompt: '' }), 'distance')
    ok(km.config.unitPick === 'mi', 'imperial picks miles')
    const goal = { type: 'reach', aggregation: 'sum', targetValue: 20000000, period: 'week', scope: 'current' }
    ok(F.goalLineFor(goal, F.shapeOf(km)) === '12.43 mi a week, in total', `20 km reads 12.43 mi (${F.goalLineFor(goal, F.shapeOf(km))})`)
    ok(F.ideaWords(PRESETS['athlete-run']) === 'An amount · mi', `the same idea on imperial (${F.ideaWords(PRESETS['athlete-run'])})`)
    const r = F.defaultGoal('reach', F.shapeOf(km))
    ok(r.targetValue === 16093440, `a fresh reach starts at 10 mi, 16093440 stored (${r.targetValue})`)
    ok(F.defaultGoal('limit', F.shapeOf(km)).targetValue === 3218688, 'a limit at 2 mi')
    ok(F.defaultGoal('reach', { substrate: 'number', inputMethod: 'value', scale: 1 }).targetValue === 100, 'a free-text one as before')
  })
})

group('units: the goal form types in the owner\'s unit and never rewrites a target', () => {
  asViewer('imperial', () => {
    const t = measuredRun()
    const d = F.draftFromTracker(t)
    const shape = F.shapeOf(d)
    const ctx = G.goalContext({ type: 'reach', substrate: shape.substrate, inputMethod: shape.inputMethod, scale: shape.scale, unit: shape.unit, rating: shape.rating, spec: shape })
    ok(ctx.measured && ctx.unit === 'mi' && ctx.step === 0.1 && ctx.decimals === 2 && ctx.scale === 3, `a measured context: mi, a 0.1 step, 2 places, stored at 3 (${JSON.stringify({ ...ctx, spec: undefined })})`)
    ok(G.goalFormSignature(ctx) === 'reach|||3|mi', `the signature names the unit (${G.goalFormSignature(ctx)})`)
    const f = G.goalFormFrom(t.value.goal, ctx)
    ok(Math.abs(Number(f.targetValue) - 12.4274238) < 1e-6, `the form reads 12.427… mi at full precision (${f.targetValue})`)
    ok(G.goalFromForm(f, ctx, t.value.goal).targetValue === 20000000, 'saving it unchanged keeps the stored target')
    ok(G.goalFromForm({ ...f, targetValue: '12.43' }, ctx, t.value.goal).targetValue === 20004146, 'a typed 12.43 mi is stored in metres')
    ok(G.goalFromForm({ ...f, targetValue: String(Math.round(Number(f.targetValue) * 100) / 100) }, ctx, null).targetValue === 20004146, 'without the goal it was read from, a figure is converted')
    const range = G.goalContext({ type: 'range', substrate: 'number', inputMethod: 'value', scale: 3, spec: shape })
    const rf = G.goalFormFrom({ type: 'range', min: 7000000, max: 9000000 }, range)
    const rb = G.goalFromForm(rf, range, { type: 'range', min: 7000000, max: 9000000 })
    ok(rb.min === 7000000 && rb.max === 9000000, 'a range read and saved keeps both ends')
    ok(G.goalFormPace({ ...f, sumPeriod: 'week', aggregation: 'sum' }, ctx) === 'That is 1.78 mi a day.', `the pace at the unit's places (${G.goalFormPace({ ...f, sumPeriod: 'week' }, ctx)})`)

    // A form's measured column and total bind with their figures opts.
    const fields = [{ key: 'reps', label: 'Reps', type: 'number', scale: 0 }, { key: 'weight', label: 'Weight', type: 'number', dimension: 'mass', unit: 'g', scale: 1 }]
    const rollups = [{ key: 'volume', label: 'Volume', expr: 'reps * weight', dimension: 'mass' }]
    const opts = G.bindingOptions(fields, rollups, 'reach')
    const w = opts.find((o) => o.key === 'weight')
    const v = opts.find((o) => o.key === 'volume')
    ok(w.unit === 'lb' && same(w.figure, { field: 'weight' }) && v.unit === 'lb' && same(v.figure, { field: { rollup: 'volume' } }), `measured bindings read lb (${JSON.stringify([w, v])})`)
    ok(!('figure' in opts.find((o) => o.key === 'reps')), 'a free-text one as before')
    const b = G.resolveBinding({ basis: 'rollup', key: 'volume' }, fields, rollups)
    ok(b.scale === 0 && b.unit === 'lb', 'a total\'s goal is stored at 0, read in lb')
    const rc = G.goalContext({ type: 'reach', substrate: 'dataset', inputMethod: 'form', binding: b, spec: { substrate: 'dataset', fields, rollups } })
    const rg = { type: 'reach', basis: 'rollup', key: 'volume', aggregation: 'sum', targetValue: 4535924 }
    const rform = G.goalFormFrom(rg, rc)
    ok(Math.abs(Number(rform.targetValue) - 10000) < 0.01, `4535924 g reads 10,000 lb (${rform.targetValue})`)
    ok(G.goalFromForm(rform, rc, rg).targetValue === 4535924, 'and saves back unchanged')
    ok(G.goalFromForm({ ...rform, targetValue: '20000' }, rc, rg).targetValue === 9071847, 'a typed 20,000 lb at scale 0')
  })
  asViewer('metric', () => {
    // Free text: the context, the signature and the figures as before.
    const ctx = G.goalContext({ type: 'reach', substrate: 'number', inputMethod: 'value', scale: 1, unit: 'km', spec: F.shapeOf(amountDraft()) })
    ok(!ctx.measured && ctx.unit === 'km' && G.goalFormSignature(ctx) === 'reach|||1', 'a free-text context is unchanged')
    ok(G.goalFormFrom({ type: 'reach', targetValue: 200 }, ctx).targetValue === '20', 'and reads its record figure')
  })
})

group('a goal\'s unit goes in one beside a 1', () => {
  const at = (shape, extra = {}) => G.goalContext({ type: 'reach', substrate: shape.substrate, inputMethod: shape.inputMethod, scale: shape.scale || 0, unit: shape.unit || '', spec: shape, ...extra })
  const said = (ctx, isCount = false) => [0, 1, 2].map((n) => G.goalUnit(ctx, n, { isCount })).join(' ')
  const from = (collection, unit, metric = 'count') => at({ substrate: 'number', inputMethod: 'value', unit, connection: { collection, metric } })
  ok(said(from('app.bsky.feed.post', 'posts')) === 'posts post posts', 'what a source counts')
  ok(said(from('social.popfeed.feed.log', 'films')) === 'films film films', 'a unit the app writes on it')
  ok(said(from('app.bsky.feed.post', 'posts', 'sum')) === 'posts posts posts', 'one it adds up stays as it is')
  ok(said(at({ substrate: 'number', inputMethod: 'counter', unit: 'glasses' })) === 'glasses glasses glasses', 'a unit someone typed stays as they typed it')
  ok(said(at({ substrate: 'number', inputMethod: 'value' })).trim() === '', 'none stays none')
  const counts = [
    [{ substrate: 'list', inputMethod: 'note' }, 'notes note notes'],
    [{ substrate: 'list', inputMethod: 'choice' }, 'picks pick picks'],
    [{ substrate: 'game', inputMethod: 'scorecard' }, 'matches match matches'],
    [{ substrate: 'dataset', inputMethod: 'form', fields: [] }, 'rows row rows'],
    [{ substrate: 'dataset', inputMethod: 'form', entryMode: 'workout', sport: 'run', fields: [] }, 'runs run runs'],
  ]
  for (const [shape, words] of counts) ok(said(at(shape), true) === words, `a count: ${words} (${said(at(shape), true)})`)
  // A metric's target, which looks the same.
  const posts = { substrate: 'number', value: { inputMethod: 'value', unit: 'posts', scale: 0, connection: { collection: 'app.bsky.feed.post', metric: 'count' } } }
  const most = (n) => MF.targetOf(posts, { key: 'm', basis: 'value', aggregation: 'max', period: 'week', goal: { type: 'reach', direction: 'decrease', targetValue: n } })
  ok(most(1).unit === 'post' && most(2).unit === 'posts', `a metric\'s target too (${most(1).unit}, ${most(2).unit})`)
})

group('units: the settings readers say the reader\'s unit', () => {
  asViewer('imperial', () => {
    const t = measuredRun()
    ok(settingsSummary(t, []) === 'Number · mi · nothing logged yet · off your profile', `never the base unit (${settingsSummary(t, [])})`)
    ok(same(configLine(t, [], 'number', 'value').config, ['Number', 'Value', 'mi']), 'configLine too')
    const gm = goalMeasure(t, [], t.value.goal)
    ok(gm.measured && gm.unit === 'mi' && gm.scale === 3 && gm.fmt(20000) === '12.43', `goalMeasure reads base figures in miles (${gm.unit} ${gm.fmt(20000)})`)
    ok(fieldDetail({ key: 'w', type: 'number', dimension: 'mass', unit: 'g', scale: 1 }) === 'lb', 'a measured column\'s detail is its unit, no step')
    ok(fieldDetail({ key: 'w', type: 'number', unit: 'kg', scale: 1 }) === 'kg · step 0.1', 'a free-text one as before')
    const conn = measuredRun({ connection: { collection: 'app.bsky.feed.post', metric: 'count' } })
    ok(!goalMeasure(conn, [], conn.value.goal).measured, 'one that logs itself never measures')
  })
})

/* ==========================================================================
   Metrics (D-26, P8.2): through the draft, the patch and Save, the setters
   that move their targets, and the Metrics editor's model (utils/metricForm.js).
   ========================================================================== */

const NOW_M = new Date('2026-10-18T20:20:00Z') // Sun 18 Oct 2026, as check-metrics
const km = (x) => Math.round(x * 1e6) // a distance at the base scale (metres at 3)
const runEntry = (date, kmRun, extra = {}) => ({ uri: `at://${ME}/app.ethogram.entry/${date}`, value: { date, value: km(kmRun), trackerKind: 'number', createdAt: `${date}T07:00:00.000Z`, ...extra } })
// A run a day, five in October (47.6 km) and a longer one in September.
const RUN_ENTRIES = [runEntry('2026-09-20', 12.4), runEntry('2026-10-02', 10), runEntry('2026-10-09', 12.1), runEntry('2026-10-12', 5.2), runEntry('2026-10-14', 12.1), runEntry('2026-10-18', 8.2)]
const RUN_METRICS = [
  { key: 'this-month', label: 'This month', basis: 'value', aggregation: 'sum', period: 'month' },
  { key: 'longest-day', label: 'Longest day', basis: 'value', aggregation: 'max', period: 'all', goal: { type: 'reach', targetValue: 10000000, direction: 'increase' } },
  { key: 'days', label: 'Days logged this month', basis: 'count', aggregation: 'count', period: 'month', goal: { type: 'reach', targetValue: 12, direction: 'increase' } },
]
const metricRun = (extra = {}) => measuredRun({ goal: undefined, presets: undefined, metrics: RUN_METRICS, ...extra })
const metricStrength = (metrics) => ({
  substrate: 'dataset',
  uri: `at://${ME}/app.ethogram.dataset/strength`,
  value: {
    name: 'Strength',
    inputMethod: 'form',
    fields: [
      { key: 'exercise', label: 'Exercise', type: 'text' },
      { key: 'sets', label: 'Sets', type: 'number', scale: 0 },
      { key: 'reps', label: 'Reps', type: 'number', scale: 0 },
      { key: 'weight', label: 'Weight', type: 'number', dimension: 'mass', unit: 'g', scale: 1 },
    ],
    rollups: [{ key: 'volume', label: 'Volume', expr: 'sets * reps * weight' }],
    metrics: metrics || [
      { key: 'week-volume', label: 'This week’s volume', basis: 'rollup', field: 'volume', aggregation: 'sum', period: 'week' },
      { key: 'heaviest', label: 'Heaviest', basis: 'field', field: 'weight', aggregation: 'max', period: 'all' },
    ],
  },
})
const metricReading = () => ({
  substrate: 'time',
  uri: `at://${ME}/app.ethogram.time/reading`,
  value: { name: 'Reading', inputMethod: 'clock', categories: ['Fiction', 'Non-fiction'], metrics: [{ key: 'fiction-week', label: 'Fiction this week', basis: 'value', choice: 'Fiction', aggregation: 'sum', period: 'week' }] },
})
const metricRide = () => ({
  substrate: 'dataset',
  uri: `at://${ME}/app.ethogram.dataset/ride`,
  value: {
    name: 'Ride',
    inputMethod: 'form',
    fields: [
      { key: 'distance', label: 'Distance', type: 'number', dimension: 'distance', unit: 'm', scale: 3 },
      { key: 'moving', label: 'Moving time', type: 'duration', unit: 'min', scale: 0 },
    ],
    metrics: [
      { key: 'week-distance', label: 'This week’s distance', basis: 'field', field: 'distance', aggregation: 'sum', period: 'week', goal: { type: 'reach', targetValue: 60000000, direction: 'increase' } },
      { key: 'longest-ride', label: 'Longest ride', basis: 'field', field: 'distance', aggregation: 'max', period: 'all' },
      { key: 'speed', label: 'Speed', basis: 'ratio', field: 'distance', over: 'moving', aggregation: 'sum', period: 'all', goal: { type: 'reach', targetValue: 6944444, direction: 'increase' } },
      { key: 'pace', label: 'Pace this month', basis: 'ratio', field: 'moving', over: 'distance', aggregation: 'sum', period: 'month', goal: { type: 'reach', targetValue: 150000, direction: 'decrease' } },
    ],
  },
})
const RIDE_ROWS = [
  { uri: 'at://did:plc:me/app.ethogram.entry/r1', value: { date: '2026-10-13', trackerKind: 'dataset', createdAt: '2026-10-13T08:00:00.000Z', fields: [{ key: 'distance', value: km(30) }, { key: 'moving', value: 70 }] } },
  { uri: 'at://did:plc:me/app.ethogram.entry/r2', value: { date: '2026-10-16', trackerKind: 'dataset', createdAt: '2026-10-16T08:00:00.000Z', fields: [{ key: 'distance', value: km(20) }, { key: 'moving', value: 50 }] } },
]
const byKey = (list, key) => (list || []).find((m) => m.key === key)
const targetOfKey = (d, key) => byKey(d.metrics, key)?.goal?.targetValue

group('metrics: read back, patch and Save', () => {
  asViewer('metric', () => {
    // No metrics: no key, nothing to save.
    const plain = [
      measuredRun(),
      { substrate: 'number', uri: 'at://x/n/w', value: { name: 'Water', inputMethod: 'counter', scale: 0 } },
      { substrate: 'time', uri: 'at://x/t/r', value: { name: 'Reading', inputMethod: 'clock', categories: ['Fiction'] } },
      { ...metricStrength(), value: { ...metricStrength().value, metrics: undefined } },
      { substrate: 'list', uri: 'at://x/l/j', value: { name: 'Journal', inputMethod: 'composer' } },
    ]
    for (const t of plain) {
      const d = F.draftFromTracker(t)
      ok(Array.isArray(d.metrics) && d.metrics.length === 0, `${t.value.name}: the draft holds no metrics`)
      ok(!('metrics' in buildFields(d)), `${t.value.name}: buildFields writes no metrics key`)
      ok(same(F.settingsPatch(d, d, t, F.locksFor(t, 3)), {}) && !F.draftChanged(d, d), `${t.value.name}: nothing to save`)
    }

    // Read back exactly, a broken one and another client's basis included.
    const withOdd = metricStrength([
      ...metricStrength().value.metrics,
      { key: 'gone', label: 'Longest hold', basis: 'field', field: 'hold', aggregation: 'max', period: 'all' },
      { key: 'hr', label: 'Heart rate', basis: 'heart', field: 'hr', aggregation: 'mean', period: 'week' },
    ])
    for (const t of [metricRun(), withOdd, metricReading(), metricRide(), metricRun({ connection: { collection: 'app.bsky.feed.post', metric: 'count' } })]) {
      const d = F.draftFromTracker(t)
      ok(d.metrics !== t.value.metrics && d.metrics.every((m, i) => m !== t.value.metrics[i]) && (d.metrics.find((m) => m.goal)?.goal || {}) !== t.value.metrics.find((m) => m.goal)?.goal, `${t.value.name}: the draft's metrics are copies`)
      const b = buildFields(d)
      ok(same(b.metrics, t.value.metrics), `${t.value.name}: buildFields reads them back (${JSON.stringify(b.metrics)})`)
      ok(same(b.metrics, TM.cleanMetrics(t.value.metrics, { keepUnknown: true })), `${t.value.name}: as cleanMetrics keeps them`)
      ok(same(F.settingsPatch(d, d, t, F.locksFor(t, 5)), {}) && !F.draftChanged(d, d), `${t.value.name}: opening it changes nothing`)
    }
    ok(byKey(buildFields(F.draftFromTracker(withOdd)).metrics, 'gone') && byKey(buildFields(F.draftFromTracker(withOdd)).metrics, 'hr')?.field === 'hr', 'a broken metric and an unknown basis ride through a save')

    // Edits, removal, a blank name.
    const t = metricRun()
    const d = F.draftFromTracker(t)
    const locks = F.locksFor(t, 10)
    ok(!Object.keys(locks).some((k) => /metric/i.test(k)), 'locksFor holds no metric (derived, never fixed once you log)')
    const renamed = { ...d, metrics: d.metrics.map((m, i) => (i === 0 ? MF.editMetric(t, m, { label: 'October' }) : m)) }
    const p1 = F.settingsPatch(d, renamed, t, locks)
    ok(same(Object.keys(p1), ['metrics']) && p1.metrics[0].label === 'October' && p1.metrics[0].key === 'this-month', `an edit saves the metrics, nothing else (${JSON.stringify(p1)})`)
    ok(F.draftChanged(d, renamed), 'draftChanged sees it')
    const pv = F.previewTracker(t, renamed, p1)
    ok(same(pv.value.metrics, p1.metrics), 'the settings preview carries the draft’s metrics')
    const none = F.settingsPatch(d, { ...d, metrics: [] }, t, locks)
    ok('metrics' in none && none.metrics === undefined && same(Object.keys(none), ['metrics']), 'removing every metric removes the key')
    ok(F.previewTracker(t, { ...d, metrics: [] }, none).value.metrics === undefined, 'and the preview has none')
    const blank = { ...d, metrics: d.metrics.map((m, i) => (i === 0 ? { ...m, label: '  ' } : m)) }
    const bp = F.settingsPatch(d, blank, t, locks)
    ok(bp.metrics[0].label === TM.suggestedLabel(t, d.metrics[0]) && bp.metrics[0].label === 'This month’s distance', `a blank name saves as the one it offered (${bp.metrics[0].label})`)
    ok(F.settingsBlocker(blank) === '', 'a blank name never stops Save')

    // New tracker never gains the key.
    ok(!('metrics' in EMPTY_DRAFT), 'EMPTY_DRAFT has no metrics')
    for (const k of [...F.KINDS.map((x) => x.id), 'auto']) ok(!('metrics' in F.pickKind(EMPTY_DRAFT, k)), `pickKind ${k}: no metrics`)
    // Except a workout preset (D-28, P8.5): it carries its sport's default metrics.
    for (const [id, p] of Object.entries(PRESETS)) {
      const f = presetFields(p, { now: NOW_M, system: 'metric' })
      const idea = F.draftFromIdea(p)
      if (p.entryMode === 'workout') {
        ok(same(f.metrics, defaultMetrics(p.sport)) && same(buildFields(idea).metrics, defaultMetrics(p.sport)), `presetFields ${id}: its sport's default metrics`)
        continue
      }
      if (f) ok(!('metrics' in f), `presetFields ${id}: no metrics`)
      if (idea) ok(!('metrics' in idea) && !('metrics' in buildFields(idea)), `draftFromIdea ${id}: no metrics`)
    }
    ok(!('metrics' in F.setMeasure(amountDraft(), 'distance', 'km')) && !('metrics' in F.setPrecision(amountDraft(), 2)), 'the setters never add the key to a draft without it')

    // A yes or no with hand-made metrics keeps them until removed; a list never writes them.
    const yes = { substrate: 'number', uri: 'at://x/n/y', value: { name: 'Floss', inputMethod: 'toggle', scale: 0, metrics: [{ key: 'days', label: 'Days', basis: 'count', aggregation: 'count', period: 'week' }] } }
    const yd = F.draftFromTracker(yes)
    ok(same(buildFields(yd).metrics, yes.value.metrics) && same(F.settingsPatch(yd, yd, yes), {}), 'a yes or no’s metrics read back')
    ok(F.settingsPatch(yd, { ...yd, metrics: [] }, yes).metrics === undefined && 'metrics' in F.settingsPatch(yd, { ...yd, metrics: [] }, yes), 'and can be removed')
    const list = { substrate: 'list', uri: 'at://x/l/j', value: { name: 'Journal', inputMethod: 'composer', metrics: yes.value.metrics } }
    const ld = F.draftFromTracker(list)
    ok(!('metrics' in buildFields(ld)) && same(F.settingsPatch(ld, ld, list), {}), 'a list writes none (and leaves its record alone)')
  })
})

group('metrics: columns, totals and measures move them', () => {
  asViewer('metric', () => {
    // An amount: Measures and precision move its metric targets as they move the goal; counts stay.
    const d = { ...amountDraft(), metrics: [
      { key: 'week', label: 'This week', basis: 'value', aggregation: 'sum', period: 'week', goal: { type: 'reach', targetValue: 200, direction: 'increase' } },
      { key: 'days', label: 'Days logged', basis: 'count', aggregation: 'count', period: 'week', goal: { type: 'reach', targetValue: 3, direction: 'increase' } },
      { key: 'runs', label: 'Runs', basis: 'value', aggregation: 'count', period: 'week', goal: { type: 'reach', targetValue: 4, direction: 'increase' } },
    ] }
    const m = F.setMeasure(d, 'distance', 'km')
    ok(targetOfKey(m, 'week') === m.goal.targetValue && m.goal.targetValue === 20000000, `Measure as distance: the metric reads 20 km as the goal does (${targetOfKey(m, 'week')})`)
    ok(targetOfKey(m, 'days') === 3 && targetOfKey(m, 'runs') === 4, 'counts stay')
    const mi = F.setMeasureUnit(m, 'mi')
    ok(mi.metrics === m.metrics, 'a pin moves no metric')
    const back = F.setMeasure(m, '')
    ok(targetOfKey(back, 'week') === back.goal.targetValue && back.goal.targetValue === 200 && targetOfKey(back, 'days') === 3, 'back to Something else, as the goal')
    const kg = F.setMeasure(m, 'mass', 'kg')
    ok(targetOfKey(kg, 'week') === kg.goal.targetValue, `another dimension, as the goal (${targetOfKey(kg, 'week')})`)
    const p2 = F.setPrecision(d, 2)
    ok(targetOfKey(p2, 'week') === p2.goal.targetValue && p2.goal.targetValue === 2000 && targetOfKey(p2, 'days') === 3 && targetOfKey(p2, 'runs') === 4, 'a precision rescales it as the goal, counts stay')
    ok(F.setPrecision(m, 2).metrics === m.metrics, 'a measured amount’s hidden precision moves nothing')

    // A form: renamed new columns are followed; a ratio keeps its target while its columns stay what they are.
    const fresh = {
      ...F.pickKind(EMPTY_DRAFT, 'form'),
      name: 'Ride',
      config: { fields: [{ id: 'n1', key: 'dist', label: 'Dist', type: 'number', dimension: 'distance', unitPick: 'km', unit: '', scale: 2 }, { id: 'n2', key: 'time', label: 'Time', type: 'duration', unit: 'min', scale: 0 }], rollups: [{ id: 't1', key: 'vol', label: 'Vol', expr: 'dist * 2' }] },
      metrics: [
        { key: 'far', label: 'Distance', basis: 'field', field: 'dist', aggregation: 'sum', period: 'week' },
        { key: 'pace', label: 'Pace', basis: 'ratio', field: 'time', over: 'dist', aggregation: 'sum', period: 'all', goal: { type: 'reach', targetValue: 300000, direction: 'decrease' } },
        { key: 'vol', label: 'Vol', basis: 'rollup', field: 'vol', aggregation: 'sum', period: 'all' },
      ],
    }
    const rn = F.setColumns(fresh, [{ ...fresh.config.fields[0], key: 'distance', label: 'Distance' }, fresh.config.fields[1]])
    ok(byKey(rn.metrics, 'far').field === 'distance' && byKey(rn.metrics, 'pace').over === 'distance' && byKey(rn.metrics, 'pace').field === 'time', 'a renamed new column moves a metric’s field and a ratio’s over')
    ok(targetOfKey(rn, 'pace') === 300000 && byKey(rn.metrics, 'vol').field === 'vol', 'the ratio keeps its target; a total’s metric is not a column’s')
    ok(F.setColumns(fresh, fresh.config.fields).metrics === fresh.metrics, 'no change, the same metrics')
    const typed = F.setColumns(fresh, [fresh.config.fields[0], { ...fresh.config.fields[1], type: 'number' }])
    ok(!('goal' in byKey(typed.metrics, 'pace')), 'a ratio loses its target when a column it divides changes type')
    const t2 = F.setTotals(fresh, [{ id: 't1', key: 'load', label: 'Load', expr: 'dist * 2' }])
    ok(byKey(t2.metrics, 'vol').field === 'load' && t2.metrics.filter((x) => x.basis !== 'rollup').every((x, i) => x === fresh.metrics.filter((y) => y.basis !== 'rollup')[i]), 'a renamed new total moves a metric on it, nothing else')
    ok(F.setTotals(fresh, fresh.config.rollups).metrics === fresh.metrics, 'totals as they were, the same metrics')

    // A rollup metric's target moves with what its total measures, as the goal does.
    const strength = {
      ...F.pickKind(EMPTY_DRAFT, 'form'),
      name: 'Strength',
      config: { fields: [{ id: 'r1', key: 'reps', label: 'Reps', type: 'number' }, { id: 'r2', key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 }], rollups: [{ id: 'v1', key: 'volume', label: 'Volume', expr: 'reps * weight' }] },
      goal: { type: 'reach', basis: 'rollup', key: 'volume', aggregation: 'sum', direction: 'increase', targetValue: 5000 },
      metrics: [
        { key: 'vol', label: 'Volume', basis: 'rollup', field: 'volume', aggregation: 'sum', period: 'week', goal: { type: 'reach', targetValue: 5000, direction: 'increase' } },
        { key: 'heavy', label: 'Heaviest', basis: 'field', field: 'weight', aggregation: 'max', period: 'all', goal: { type: 'reach', targetValue: 1000, direction: 'increase' } },
        { key: 'sets', label: 'Sets with weight', basis: 'field', field: 'weight', aggregation: 'count', period: 'all', goal: { type: 'reach', targetValue: 7, direction: 'increase' } },
        { key: 'rows', label: 'Rows', basis: 'count', aggregation: 'count', period: 'week', goal: { type: 'reach', targetValue: 9, direction: 'increase' } },
      ],
    }
    const sm = F.setColumnMeasure(strength, 'r2', 'mass')
    ok(targetOfKey(sm, 'vol') === sm.goal.targetValue && sm.goal.targetValue === 5000000, `measuring a column moves a total’s metric as the goal (${targetOfKey(sm, 'vol')})`)
    const heavyGoal = F.setColumnMeasure({ ...strength, goal: { type: 'reach', basis: 'field', key: 'weight', aggregation: 'max', direction: 'increase', targetValue: 1000 } }, 'r2', 'mass').goal
    ok(targetOfKey(sm, 'heavy') === heavyGoal.targetValue && heavyGoal.targetValue === 1000000, `and the column’s own metric as a goal on it (${targetOfKey(sm, 'heavy')})`)
    ok(targetOfKey(sm, 'sets') === 7 && targetOfKey(sm, 'rows') === 9, 'counts stay')
    const smBack = F.setColumnMeasure(sm, 'r2', '')
    ok(targetOfKey(smBack, 'vol') === 5000 && targetOfKey(smBack, 'heavy') === 1000, 'back to free text, back to the same figures')
    ok(F.setColumnMeasure(sm, 'r2', 'mass', 'lb').metrics === sm.metrics, 'a pin on the column moves nothing')
    const tm = F.setTotals(sm, [{ id: 'v1', key: 'volume', label: 'Volume', expr: 'reps * 2' }])
    ok(targetOfKey(tm, 'vol') === tm.goal.targetValue && tm.goal.targetValue === 5000, `a total that stops measuring moves its metric as the goal (${targetOfKey(tm, 'vol')})`)
  })
  asViewer('imperial', () => {
    // A column that stops measuring by changing type: the goal's move, for the metric too.
    const d = {
      ...F.pickKind(EMPTY_DRAFT, 'form'),
      name: 'Strength',
      config: { fields: [{ id: 'r1', key: 'exercise', label: 'Exercise', type: 'text' }, { id: 'r2', key: 'weight', label: 'Weight', type: 'number', unit: 'lb', scale: 1 }], rollups: [] },
      goal: { type: 'reach', basis: 'field', key: 'weight', aggregation: 'latest', direction: 'increase', targetValue: 2000 },
      metrics: [{ key: 'heavy', label: 'Heaviest', basis: 'field', field: 'weight', aggregation: 'max', period: 'all', goal: { type: 'reach', targetValue: 2000, direction: 'increase' } }],
    }
    const m = F.setColumnMeasure(d, 'r2', 'mass')
    ok(targetOfKey(m, 'heavy') === m.goal.targetValue && m.goal.targetValue === 907185, `200 lb measured, the metric as the goal (${targetOfKey(m, 'heavy')})`)
    const asDuration = F.setColumns(m, [m.config.fields[0], { ...m.config.fields[1], type: 'duration' }])
    ok(targetOfKey(asDuration, 'heavy') === asDuration.goal.targetValue && asDuration.goal.targetValue === 2000, `a type change moves it back as the goal (${targetOfKey(asDuration, 'heavy')})`)

    // A stored ride: a ratio loses its target when what its distance column measures changes; a pin keeps it.
    const ride = metricRide()
    const rd = F.draftFromTracker(ride)
    const distId = rd.config.fields.find((r) => r.key === 'distance').id
    const pinned = F.setColumnMeasure(rd, distId, 'distance', 'km')
    ok(pinned.metrics === rd.metrics, 'a pin on the distance column keeps every target')
    const len = F.setColumnMeasure({ ...rd, goal: { type: 'reach', basis: 'field', key: 'distance', aggregation: 'sum', direction: 'increase', targetValue: 60000000 } }, distId, 'length')
    ok(!('goal' in byKey(len.metrics, 'speed')) && !('goal' in byKey(len.metrics, 'pace')), 'a ratio’s target goes when its distance column measures something else')
    ok(targetOfKey(len, 'week-distance') === len.goal.targetValue, `the column’s own metric moves as the goal (${targetOfKey(len, 'week-distance')})`)
    const free = F.setColumnMeasure(rd, distId, '')
    ok(!('goal' in byKey(free.metrics, 'speed')) && !('goal' in byKey(free.metrics, 'pace')), 'or stops measuring')
  })

  asViewer('metric', () => {
    // What Save would break, named before it writes.
    const strength = metricStrength()
    const sd = F.draftFromTracker(strength)
    ok(same(F.removedParts(strength, sd).metrics, []), 'nothing removed, nothing broken')
    const noWeight = { ...sd, config: { ...sd.config, fields: sd.config.fields.filter((r) => r.key !== 'weight'), rollups: [] } }
    const r = F.removedParts(strength, noWeight)
    ok(same(r.columns, ['Weight']) && same(r.totals, ['Volume']) && same(r.metrics, ['This week’s volume', 'Heaviest']), `a removed column and its total break the metrics reading them (${JSON.stringify(r)})`)
    const totalOnly = F.removedParts(strength, { ...sd, config: { ...sd.config, rollups: [] } })
    ok(same(totalOnly.metrics, ['This week’s volume']) && same(totalOnly.totals, ['Volume']), 'a removed total breaks its metric')
    ok(same(F.removedParts(strength, { ...noWeight, metrics: sd.metrics.filter((m) => m.key === 'week-volume') }).metrics, ['This week’s volume']), 'a metric removed with its column is not named')
    const already = metricStrength([...strength.value.metrics, { key: 'gone', label: 'Longest hold', basis: 'field', field: 'hold', aggregation: 'max', period: 'all' }])
    ok(same(F.removedParts(already, F.draftFromTracker(already)).metrics, []), 'one already broken is not news')
    const reading = metricReading()
    const rd = F.draftFromTracker(reading)
    ok(same(F.removedParts(reading, { ...rd, config: { categories: ['Non-fiction'] } }).metrics, ['Fiction this week']), 'a removed category breaks a time metric')
    ok(same(F.removedParts(reading, rd), { columns: [], totals: [], metrics: [] }), 'a time tracker with nothing removed')
    ok(same(F.removedParts(metricRun(), F.draftFromTracker(metricRun())).metrics, []), 'an amount: nothing')
  })
})

group('metrics: the editor model (metricForm)', () => {
  asViewer('metric', () => {
    const run = metricRun()
    const count = { substrate: 'number', uri: 'at://x/n/w', value: { name: 'Water', inputMethod: 'counter', scale: 0 } }
    const conn = metricRun({ metrics: undefined, connection: { collection: 'app.bsky.feed.post', metric: 'count' } })
    const yes = { substrate: 'number', value: { name: 'Floss', inputMethod: 'toggle' } }
    const rating = { substrate: 'number', value: { name: 'Mood', inputMethod: 'rating' } }
    const others = [yes, rating, { substrate: 'list', value: { name: 'J', inputMethod: 'note' } }, { substrate: 'game', value: { name: 'Darts' } }, { substrate: 'project', value: { name: 'Reno' } }]
    for (const t of [run, count, conn, metricReading(), metricStrength()]) ok(MF.metricsSectionOffered(t), `the section is offered: ${t.value.name}`)
    for (const t of others) ok(!MF.metricsSectionOffered(t) && !MF.metricsSectionOffered(t, []), `not for ${t.value.name}`)
    ok(MF.metricsSectionOffered(yes, [{ key: 'a', basis: 'count' }]), 'unless the draft holds metrics (so they can be removed)')

    // Add a metric, to eight.
    let list = []
    for (let i = 0; i < TM.MAX_METRICS; i++) {
      const r = MF.addMetric(run, list)
      ok(r && r.metrics.length === i + 1 && r.added === r.metrics[i], `add ${i + 1}`)
      list = r.metrics
    }
    ok(new Set(list.map((m) => m.key)).size === TM.MAX_METRICS, `unique keys (${list.map((m) => m.key).join(' ')})`)
    ok(list[0].label === 'This week’s distance' && list[0].basis === 'value' && list[0].period === 'week', `a fresh one is this week’s total (${list[0].label})`)
    ok(MF.addMetric(run, list) === null, 'a ninth is refused')
    ok(MF.addMetric(yes, []) === null && MF.addMetric(others[2], []) === null, 'none where none is taken')

    // One fact, one place: Add a metric skips what the head or the row prints, and what the list already reads.
    ok(same(MF.addMetric(run, []).added, TM.newMetric(run, [])), 'newMetric’s when nothing prints it')
    const weekly = MF.addMetric(measuredRun({ metrics: undefined }), []).added
    ok(weekly.label === 'This month’s distance' && weekly.period === 'month' && weekly.key === 'this-months-distance', `a weekly summing goal’s week is the head’s and the row’s: this month (${weekly.label})`)
    const monthly = measuredRun({ metrics: undefined, goal: { type: 'reach', aggregation: 'sum', targetValue: 80000000, period: 'month', scope: 'current' } })
    ok(MF.addMetric(monthly, []).added.period === 'week', 'a monthly goal leaves this week free')
    const second = MF.addMetric(run, MF.addMetric(run, []).metrics).added
    ok(second.label === 'This month’s distance' && second.key === 'this-months-distance', `a second is another figure (${second.label})`)
    ok(MF.addMetric(count, []).added.period === 'week', 'a count: this week (its row prints today)')
    ok(new Set(list.map((m) => `${m.basis}|${m.period}`)).size === list.length, `eight adds, eight figures (${list.map((m) => m.label).join(' / ')})`)

    // Move, remove, restore.
    const three = [{ key: 'a', basis: 'count' }, { key: 'b', basis: 'count' }, { key: 'c', basis: 'count' }]
    ok(same(MF.moveMetric(three, 0, 1).map((m) => m.key), ['b', 'a', 'c']) && same(MF.moveMetric(three, 2, -1).map((m) => m.key), ['a', 'c', 'b']), 'Move down and Move up')
    ok(MF.moveMetric(three, 0, -1) === three && MF.moveMetric(three, 2, 1) === three && MF.moveMetric(three, 5, 1) === three, 'past an end, the same list')
    const rm = MF.removeMetric(three, 1)
    ok(same(rm.metrics.map((m) => m.key), ['a', 'c']) && rm.removed.metric === three[1] && rm.removed.index === 1, 'Remove says what and where')
    ok(MF.removeMetric(three, 7).removed === null && MF.removeMetric(three, 7).metrics === three, 'nothing there, nothing removed')
    ok(same(MF.restoreMetric(rm.metrics, rm.removed).map((m) => m.key), ['a', 'b', 'c']), 'Undo puts it back where it was')
    ok(same(MF.restoreMetric([three[0]], { metric: three[2], index: 5 }).map((m) => m.key), ['a', 'c']), 'at most at the end')
    const taken = [...rm.metrics, { key: 'b', basis: 'count' }]
    ok(MF.restoreMetric(taken, rm.removed) === taken, 'not when its key is taken again')
    ok(MF.restoreMetric(list, { metric: { key: 'z', basis: 'count' }, index: 0 }) === list, 'not past eight')

    // The name follows What, How and Over until one is typed.
    let m = MF.addMetric(run, []).added
    ok(MF.labelFollows(run, m) && MF.labelFollows(run, { ...m, label: '' }), 'an offered or blank name follows')
    m = MF.editMetric(run, m, { period: 'month' })
    ok(m.label === 'This month’s distance', `Over → "${m.label}"`)
    m = MF.editMetric(run, m, { aggregation: 'max' })
    ok(m.label === 'Longest day this month', `How → "${m.label}"`)
    m = MF.editMetric(run, m, { period: 'all' })
    ok(m.label === 'Longest day', `"${m.label}"`)
    const key = m.key
    m = MF.editMetric(run, m, { option: 'count' })
    ok(m.label === 'Days logged' && m.basis === 'count' && m.aggregation === 'count' && m.key === key, `What → "${m.label}", the key kept`)
    ok(MF.editMetric(run, m, { aggregation: 'max' }) === m, 'How is ignored for a count')
    const typed = MF.editMetric(run, m, { label: 'Run days' })
    ok(typed.label === 'Run days' && typed.key === key && !MF.labelFollows(run, typed), 'a typed name stops following, the key stays')
    ok(MF.editMetric(run, typed, { period: 'week' }).label === 'Run days', 'and stays as typed')
    ok(MF.editMetric(run, { ...typed, label: '' }, { period: 'week' }).label === 'Days logged this week', 'cleared, it follows again')
    ok([...MF.editMetric(run, typed, { label: 'x'.repeat(80) }).label].length === 64, 'a name holds 64 characters')
    const withTarget = { ...MF.addMetric(run, []).added, goal: { type: 'reach', targetValue: 20000000, direction: 'increase' } }
    ok(!('goal' in MF.editMetric(run, withTarget, { option: 'count' })) && MF.editMetric(run, withTarget, { option: 'value' }) === withTarget, 'another What drops the target; the same What is no change')
    ok(MF.editMetric(run, withTarget, { aggregation: 'mean' }).goal === withTarget.goal, 'How keeps it')
    const runsCounted = { key: 'runs', label: 'Days run this month', basis: 'value', aggregation: 'count', period: 'month', goal: { type: 'reach', targetValue: 12, direction: 'increase' } }
    ok(!('goal' in MF.editMetric(run, runsCounted, { aggregation: 'sum' })), 'How from a count to a Total drops its target (12 days is no distance)')
    ok(!('goal' in MF.editMetric(run, withTarget, { aggregation: 'count' })), 'and from a Total to a count')
    const reading = metricReading()
    let tmm = MF.addMetric(reading, []).added
    ok(tmm.label === 'This month’s time' && tmm.period === 'month', `a time tracker’s first is this month: the head prints its week (${tmm.label})`)
    tmm = MF.editMetric(reading, tmm, { choice: 'Fiction' })
    ok(tmm.choice === 'Fiction' && tmm.label === 'This month’s fiction', `a category (${tmm.label})`)
    tmm = MF.editMetric(reading, tmm, { choice: null })
    ok(!('choice' in tmm) && tmm.label === 'This month’s time', `every session again (${tmm.label})`)
    ok(MF.editMetric(reading, tmm, { choice: '' }) === tmm, 'already every session, no change')

    // Targets: typed in the owner's units, stored in base, never rewritten.
    const longest = byKey(run.value.metrics, 'longest-day')
    const ride = metricRide()
    const pace = byKey(ride.value.metrics, 'pace')
    const speed = byKey(ride.value.metrics, 'speed')
    ok(same(MF.targetOf(run, byKey(run.value.metrics, 'this-month')), { direction: 'none', display: null, text: '', spec: TM.metricTargetSpec(run, byKey(run.value.metrics, 'this-month'), { owner: true }) }), 'no target reads as none')
    const imp = MF.targetOf(run, longest, { system: 'imperial' })
    ok(imp.direction === 'increase' && imp.text === '6.21' && imp.spec.unit === 'mi', `10 km reads 6.21 mi (${imp.text} ${imp.spec.unit})`)
    ok(MF.setMetricTarget(run, longest, { direction: 'increase', display: 6.21 }, { system: 'imperial' }).goal.targetValue === 10000000, '6.21 typed as read keeps 10,000,000')
    ok(MF.setMetricTarget(run, longest, { direction: 'increase', display: '6.21' }, { system: 'imperial' }).goal.targetValue === 10000000, 'as text too')
    ok(MF.setMetricTarget(run, longest, { direction: 'increase', display: 6.3 }, { system: 'imperial' }).goal.targetValue === 10138867, 'a new 6.3 mi is stored in metres')
    ok(MF.setMetricTarget(run, longest, { direction: 'increase', display: 12 }, { system: 'metric' }).goal.targetValue === 12000000, '12 km on metric')
    const p530 = MF.setMetricTarget(ride, pace, { direction: 'decrease', display: '5:30' }, { system: 'metric' })
    ok(p530.goal.targetValue === 330000 && MF.targetOf(ride, p530, { system: 'metric' }).text === '5:30', `5:30 /km is 330,000 and reads back (${p530.goal.targetValue})`)
    ok(MF.setMetricTarget(ride, p530, { direction: 'decrease', display: '5:30' }, { system: 'metric' }).goal.targetValue === 330000, 'and saves back unchanged')
    const s25 = MF.setMetricTarget(ride, speed, { direction: 'increase', display: 25 }, { system: 'metric' })
    ok(s25.goal.targetValue === 6944444 && MF.targetOf(ride, s25, { system: 'metric' }).text === '25', `25 km/h is 6,944,444 (${s25.goal.targetValue})`)
    ok(MF.setMetricTarget(ride, speed, { direction: 'increase', display: 15.5 }, { system: 'imperial' }).goal.targetValue === 6944444, '15.5 mph typed as read keeps it')
    ok(!('goal' in MF.setMetricTarget(run, longest, { direction: 'none' })), 'No target removes the goal')
    const flipped = MF.setMetricTarget(run, longest, { direction: 'decrease' })
    ok(flipped.goal.direction === 'decrease' && flipped.goal.targetValue === 10000000 && flipped.goal.type === 'reach', 'a direction alone keeps the amount')
    ok(MF.setMetricTarget(run, longest, { direction: 'increase', display: '' }).goal.targetValue === 10000000, 'nothing typed keeps the amount')
    const plainMonth = byKey(run.value.metrics, 'this-month')
    ok(MF.setMetricTarget(run, plainMonth, { direction: 'increase', display: '' }) === plainMonth, 'nothing typed and no amount: no change')
    ok(MF.setMetricTarget(run, plainMonth, { direction: 'increase' }).goal.targetValue === 1000000, 'a direction alone with no amount starts one (1 km)')

    // A first target from the reading, else a default.
    const fresh = { ...longest, goal: undefined }
    ok(MF.startTarget(run, RUN_ENTRIES, fresh, 'increase', { now: NOW_M, system: 'metric' }).goal.targetValue === 12400000, 'Longest day reads 12.4 km: the first target is 12.4 km')
    const impStart = MF.startTarget(run, RUN_ENTRIES, fresh, 'increase', { now: NOW_M, system: 'imperial' })
    ok(impStart.goal.targetValue === 12391949 && MF.targetOf(run, impStart, { system: 'imperial' }).text === '7.7', `on imperial, 7.7 mi (${impStart.goal.targetValue})`)
    ok(MF.startTarget(run, RUN_ENTRIES, plainMonth, 'increase', { now: NOW_M, system: 'metric' }).goal.targetValue === 47600000, 'this month’s 47.6 km')
    ok(MF.startTarget(run, null, fresh, 'increase', { system: 'metric' }).goal.targetValue === 1000000 && MF.startTarget(run, [], fresh, 'increase', { now: NOW_M, system: 'imperial' }).goal.targetValue === 1609344, 'nothing to read: 1 km, or 1 mi')
    const days = byKey(run.value.metrics, 'days')
    ok(MF.startTarget(run, RUN_ENTRIES, { ...days, goal: undefined }, 'increase', { now: NOW_M }).goal.targetValue === 5 && MF.startTarget(run, null, { ...days, goal: undefined }, 'increase').goal.targetValue === 1, 'a count: 5 days so far this month, else 1')
    ok(MF.startTarget(reading, null, byKey(reading.value.metrics, 'fiction-week'), 'increase').goal.targetValue === 3600, 'a duration: an hour')
    const startPace = MF.startTarget(ride, RIDE_ROWS, { ...pace, goal: undefined }, 'decrease', { now: NOW_M, system: 'metric' })
    ok(startPace.goal.targetValue === 145000 && startPace.goal.direction === 'decrease', `a pace read as 2:24 /km starts at 2:25 (${startPace.goal.targetValue})`)
    ok(MF.startTarget(ride, null, { ...pace, goal: undefined }, 'decrease', { system: 'metric' }).goal.targetValue === 300000 && MF.startTarget(ride, null, { ...pace, goal: undefined }, 'decrease', { system: 'imperial' }).goal.targetValue === 186411, 'no reading: 5:00 /km, or 5:00 /mi')
    ok(MF.startTarget(ride, RIDE_ROWS, { ...speed, goal: undefined }, 'increase', { now: NOW_M, system: 'metric' }).goal.targetValue === 6944444 && MF.startTarget(ride, null, { ...speed, goal: undefined }, 'increase', { system: 'metric' }).goal.targetValue === 5555556, 'a speed: 25 km/h read, else 20')
    ok(MF.startTarget(ride, null, { ...pace, goal: undefined }, undefined, { system: 'metric' }).goal.direction === 'decrease', 'a pace starts At most')
    const kept = MF.startTarget(run, RUN_ENTRIES, longest, 'decrease', { now: NOW_M })
    ok(kept.goal.targetValue === 10000000 && kept.goal.direction === 'decrease', 'one with a target keeps its amount')

    // Its row's line.
    const month = TM.deriveMetric(run, RUN_ENTRIES, plainMonth, { now: NOW_M, owner: true, system: 'metric' })
    ok(MF.metricRowMeta(run, RUN_ENTRIES, plainMonth, { now: NOW_M, system: 'metric' }) === month.text && /^47\.6\d* km$/.test(month.text), `"This month" reads "${month.text}", its name already says the period`)
    const unnamed = { ...plainMonth, label: 'Distance' }
    ok(MF.metricRowMeta(run, RUN_ENTRIES, unnamed, { now: NOW_M, system: 'metric' }) === `${month.text} this month`, `a name without the period: "${month.text} this month"`)
    ok(MF.metricRowMeta(run, [], unnamed, { now: NOW_M }) === 'Nothing this month', 'a name without the period: Nothing this month')
    ok(/^12\.4\d* km all time$/.test(MF.metricRowMeta(run, RUN_ENTRIES, longest, { now: NOW_M, system: 'metric' })), `the longest (${MF.metricRowMeta(run, RUN_ENTRIES, longest, { now: NOW_M, system: 'metric' })})`)
    ok(/ mi all time$/.test(MF.metricRowMeta(run, RUN_ENTRIES, longest, { now: NOW_M, system: 'imperial' })), 'in the owner’s units')
    ok(MF.metricRowMeta(run, [], longest, { now: NOW_M }) === 'Nothing yet' && MF.metricRowMeta(run, [], plainMonth, { now: NOW_M }) === 'Nothing yet', 'Nothing yet, for all time and for "This month"')
    ok(MF.metricRowMeta(run, null, longest, { now: NOW_M }) === '', 'loading: nothing')
    const ds = metricStrength()
    const problems = [
      [ds, { key: 'x', label: 'X', basis: 'field', field: 'hold', aggregation: 'max', period: 'all' }, 'Its column is gone'],
      [ride, { key: 'x', label: 'X', basis: 'ratio', field: 'moving', over: 'gone', aggregation: 'sum', period: 'all' }, 'A column it reads is gone'],
      [ds, { key: 'x', label: 'X', basis: 'rollup', field: 'tonnage', aggregation: 'sum', period: 'all' }, 'Its total is gone'],
      [reading, { key: 'x', label: 'X', basis: 'value', choice: 'Poetry', aggregation: 'sum', period: 'week' }, 'Its category is gone'],
      [run, { key: 'x', label: 'X', basis: 'field', field: 'distance', aggregation: 'sum', period: 'week' }, 'It counts something this tracker doesn’t have'],
      [yes, { key: 'x', label: 'X', basis: 'count', aggregation: 'count', period: 'week' }, 'This tracker doesn’t take metrics'],
      [run, { key: 'x', label: 'X', basis: 'value', aggregation: 'sum', period: 'decade' }, 'This app can’t read it'],
      [run, { key: 'x', label: 'X', basis: 'value', aggregation: 'median', period: 'week' }, 'This app can’t read it'],
    ]
    for (const [t, mm, words] of problems) {
      ok(MF.metricRowMeta(t, RUN_ENTRIES, mm, { now: NOW_M }) === words && MF.metricRowMeta(t, null, mm) === words, `broken: "${words}" (${MF.metricRowMeta(t, RUN_ENTRIES, mm, { now: NOW_M })})`)
      ok(MF.metricProblemWords(TM.metricProblem(t, mm)) === words, `metricProblemWords: ${words}`)
    }
    ok(MF.metricProblemWords(null) === '', 'nothing wrong, no words')
    const overnight = { uri: 'at://did:plc:me/app.ethogram.number/3ktemp', substrate: 'number', value: { name: 'Overnight', inputMethod: 'value', dimension: 'temperature', unit: '°C', scale: 2 } }
    const tempTotal = { key: 'x', label: 'X', basis: 'value', aggregation: 'sum', period: 'week' }
    ok(MF.metricProblemWords(TM.metricProblem(overnight, tempTotal)) === 'A temperature doesn’t add up' && MF.metricRowMeta(overnight, [], tempTotal) === 'A temperature doesn’t add up', 'a Total of temperatures: its own words')
    for (const w of problems.map((x) => x[2])) ok(!/—/.test(w), `no em dash: ${w}`)

    // When How it's logged changes.
    const ms = run.value.metrics
    ok(same(MF.metricsOnInputSwitch(ms, 'value', 'toggle'), []) && same(MF.metricsOnInputSwitch(ms, 'counter', 'rating'), []), 'a yes or no or a rating takes none')
    const toCount = MF.metricsOnInputSwitch(ms, 'value', 'counter')
    ok(toCount.length === ms.length && !('goal' in byKey(toCount, 'longest-day')) && byKey(toCount, 'days').goal.targetValue === 12, 'an amount to a count: its targets go, a count’s stay')
    ok(!('goal' in byKey(MF.metricsOnInputSwitch(ms, 'counter', 'value'), 'longest-day')) && !('goal' in byKey(MF.metricsOnInputSwitch(ms, undefined, 'counter'), 'longest-day')), 'and back; no input reads as an amount')
    ok(MF.metricsOnInputSwitch(ms, 'timer', 'value') === ms && MF.metricsOnInputSwitch(ms, 'value', 'value') === ms && MF.metricsOnInputSwitch([], 'toggle', 'value').length === 0, 'otherwise the same list')
    const noGoals = ms.map(({ goal, ...rest }) => rest)
    ok(MF.metricsOnInputSwitch(noGoals, 'value', 'counter') === noGoals, 'nothing to drop, the same list')

    // Purity (architecture rule 10).
    // A form made in the app offers Pace and Speed: a Distance column that
    // measures, and a duration column at FieldsEditor's default unit (min).
    const madeRows = [
      { id: 'a', key: '', label: 'Distance', type: 'number', unit: '', scale: 0, dimension: 'distance', unitPick: 'km' },
      { id: 'b', key: '', label: 'Moving time', type: 'duration', unit: 'min', scale: 0 },
    ]
    const madeFields = serializeFields(madeRows, { system: 'metric' })
    const made = { substrate: 'dataset', uri: 'at://did:x/app.ethogram.dataset/t', value: { name: 'Ride', fields: madeFields } }
    const madeLabels = TM.metricOptions(made).map((o) => o.label)
    ok(madeFields[1].unit === 'min' && madeLabels.includes('Pace') && madeLabels.includes('Speed'), `a form made in the app: Pace and Speed (${madeLabels.join(', ')})`)
    const unitless = { ...made, value: { ...made.value, fields: madeFields.map((f) => (f.type === 'duration' ? { ...f, unit: undefined } : f)) } }
    const unitlessLabels = TM.metricOptions(unitless).map((o) => o.label)
    ok(!unitlessLabels.includes('Pace') && !unitlessLabels.includes('Speed'), 'a duration without a unit offers neither')
    ok(['min', 'h', 's'].every((u) => TM.columnSeconds({ type: 'duration', unit: u }) != null), 'min, h and s each read as seconds (the duration Unit select’s words)')

    const src = readFileSync(new URL('../src/utils/metricForm.js', import.meta.url), 'utf8')
    const imports = [...src.matchAll(/from '([^']+)'/g)].map((x) => x[1])
    ok(imports.every((i) => /^\.\/[A-Za-z]+\.js$/.test(i)) && !imports.some((i) => /state|hooks|ui|app/.test(i)), `metricForm imports only pure utils (${imports.join(', ')})`)
    ok(same(imports.sort(), ['./connection.js', './fieldPrivacy.js', './scale.js', './trackerDraft.js', './trackerMetrics.js', './trackerPage.js']), 'the core, clampText, scale, a source’s unit, the figures a page prints and what a column shows (P8.3)')
  })
})

// ---- private fields (D-26, P8.3) --------------------------------------------------------

// A Ride form: Distance (measured), Moving time, Heart rate (private), Calories (off your profile).
const RIDE_URI = 'at://did:plc:me/app.ethogram.dataset/ride'
const rideCols = (vis = {}) => [
  { key: 'distance', label: 'Distance', type: 'number', dimension: 'distance', unit: 'm', scale: 3, ...(vis.distance ? { visibility: vis.distance } : {}) },
  { key: 'moving', label: 'Moving time', type: 'duration', unit: 'min', scale: 0, ...(vis.moving ? { visibility: vis.moving } : {}) },
  { key: 'hr', label: 'Heart rate', type: 'number', unit: 'bpm', scale: 0, ...(vis.hr ? { visibility: vis.hr } : {}) },
  { key: 'kcal', label: 'Calories', type: 'number', unit: 'kcal', scale: 0, ...(vis.kcal ? { visibility: vis.kcal } : {}) },
]
const rideOf = (vis = { hr: 'private', kcal: 'unlisted' }, extra = {}) => ({
  substrate: 'dataset',
  uri: RIDE_URI,
  value: { name: 'Ride', inputMethod: 'form', visibility: 'public', fields: rideCols(vis), ...extra },
})

group('private fields: a column\'s Who can see it, in the tracker\'s words (P8.3)', () => {
  ok(F.COLUMN_VISIBILITY.public.title === 'Public' && F.COLUMN_VISIBILITY.unlisted.title === 'Off your profile' && F.COLUMN_VISIBILITY.private.title === 'A private space', 'the three words, the tracker\'s own')
  ok(same(Object.keys(F.COLUMN_VISIBILITY), ['public', 'unlisted', 'private']), 'keyed by the lexicon\'s values')
  ok(F.COLUMN_VISIBILITY.public.description === F.VISIBILITY.public.description, 'Public means what it means for a tracker')
  ok(/still in the public record/.test(F.COLUMN_VISIBILITY.unlisted.description), 'off your profile says its values are still in the public record')
  ok(/Its name and goal stay in the public record\./.test(F.COLUMN_VISIBILITY.private.description), 'a private space says its name and goal stay public')
  for (const v of Object.values(F.COLUMN_VISIBILITY)) {
    ok(!/—/.test(`${v.title} ${v.description}`), `no em dash (${v.title})`)
    ok(!/encrypt/i.test(v.description), `never "encrypted" (${v.title}: the editor adds the not-encrypted sentence)`)
  }
})

group('private fields: buildFields writes a column\'s visibility on a form outside a space (P8.3)', () => {
  const ride = rideOf()
  const d = F.draftFromTracker(ride)
  ok(d.config.fields[2].visibility === 'private' && d.config.fields[3].visibility === 'unlisted' && !('visibility' in d.config.fields[0]), 'the draft\'s rows carry the stored choices')
  const built = buildFields(d)
  ok(same(built.fields, ride.value.fields), `draftFromTracker → buildFields round-trips exactly (${JSON.stringify(built.fields)})`)
  ok(same(F.settingsPatch(d, d, ride, F.locksFor(ride, 5)), {}), 'nothing changed, nothing to save')
  // In a space every column is private already: nothing is written.
  ok(buildFields({ ...d, space: 'at:space/did:plc:me/app.ethogram.personal/self' }).fields.every((f) => !('visibility' in f)), 'with draft.space set no column carries it')
  // A game's round fields never do.
  const game = { substrate: 'game', inputMethod: 'scorecard', name: 'Darts', config: { format: 'versus', roundFields: [{ id: 'g', key: '', label: 'Score', type: 'number', visibility: 'private' }] } }
  ok(!('visibility' in buildFields(game).roundFields[0]), 'never on a game\'s round fields')
  // A new form's draft: private and off your profile written, public never.
  let nd = F.pickKind(EMPTY_DRAFT, 'form')
  nd = { ...nd, name: 'Ride', config: { ...nd.config, fields: [{ id: 'a', key: '', label: 'Distance', type: 'number', visibility: 'public' }, { id: 'b', key: '', label: 'Heart rate', type: 'number', visibility: 'private' }, { id: 'c', key: '', label: 'Calories', type: 'number', visibility: 'unlisted' }] } }
  const nb = buildFields(nd).fields
  ok(!('visibility' in nb[0]) && nb[1].visibility === 'private' && nb[2].visibility === 'unlisted', `a new form carries private and unlisted (${JSON.stringify(nb)})`)
  // Rule 1: a form with no column visibility builds exactly what it did.
  const plain = rideOf({})
  ok(same(buildFields(F.draftFromTracker(plain)).fields, plain.value.fields), 'a form with none is untouched')
  // Presets never carry it.
  for (const p of Object.values(PRESETS)) {
    const f = presetFields(p)
    if (f?.fields) ok(f.fields.every((c) => !('visibility' in c)), `preset ${p.id}: no column visibility`)
  }
})

group('private fields: Save carries a column\'s visibility, open once you log (P8.3)', () => {
  const ride = rideOf()
  const locks = F.locksFor(ride, 7)
  ok(locks.fieldKeys.has('hr') && !('visibility' in locks), 'locksFor never fixes a column\'s visibility')
  const d = F.draftFromTracker(ride)
  // Heart rate public again, Distance off your profile, on columns that hold rows.
  const edited = { ...d, config: { ...d.config, fields: d.config.fields.map((r) => (r.key === 'hr' ? F.withColumnVisibility(r, 'public') : r.key === 'distance' ? F.withColumnVisibility(r, 'unlisted') : r)) } }
  const patch = F.settingsPatch(d, edited, ride, locks)
  const by = Object.fromEntries((patch.fields || []).map((f) => [f.key, f]))
  ok(!('visibility' in by.hr) && by.distance?.visibility === 'unlisted' && by.kcal?.visibility === 'unlisted', `a locked column's change is carried (${JSON.stringify(patch.fields)})`)
  ok(by.distance.dimension === 'distance' && by.distance.unit === 'm' && by.distance.scale === 3, 'and it keeps what it measures')
  ok(F.draftChanged(d, edited), 'draftChanged sees it')
  const prev = F.previewTracker(ride, edited, patch)
  ok(prev.value.fields.find((f) => f.key === 'distance').visibility === 'unlisted', 'the preview reads the patch')
  // A column made private, the same way.
  const priv = { ...d, config: { ...d.config, fields: d.config.fields.map((r) => (r.key === 'moving' ? F.withColumnVisibility(r, 'private') : r)) } }
  ok(F.settingsPatch(d, priv, ride, locks).fields.find((f) => f.key === 'moving').visibility === 'private', 'made private')
  // The Strength trip is unchanged (no visibility anywhere).
  const strength = { substrate: 'dataset', uri: 'at://x/app.ethogram.dataset/s', value: { name: 'Strength', inputMethod: 'form', fields: [{ key: 'exercise', label: 'Exercise', type: 'text' }, { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 }] } }
  ok(same(buildFields(F.draftFromTracker(strength)).fields, strength.value.fields), 'Strength reads back as it was')
})

group('private fields: what a column offers and shows (columnVisibilityChoice, P8.3)', () => {
  const row = (visibility) => ({ id: 'r', key: 'hr', label: 'Heart rate', type: 'number', ...(visibility ? { visibility } : {}) })
  const ids = (c) => (c ? c.options.map((o) => o.id) : null)
  const pub = { visibility: 'public', inSpace: false, privateOffered: true }
  let c = F.columnVisibilityChoice(row(), pub)
  ok(same(ids(c), ['public', 'unlisted', 'private']) && c.value === 'public' && c.unavailable === false, `public with spaces: three (${JSON.stringify(c)})`)
  c = F.columnVisibilityChoice(row(), { ...pub, privateOffered: false })
  ok(same(ids(c), ['public', 'unlisted']) && c.value === 'public', 'public without spaces: Public and Off your profile')
  c = F.columnVisibilityChoice(row(), { visibility: 'unlisted', inSpace: false, privateOffered: true })
  ok(same(ids(c), ['unlisted', 'private']) && c.value === 'unlisted', 'unlisted with spaces: never more visible than its tracker')
  ok(F.columnVisibilityChoice(row(), { visibility: 'unlisted', inSpace: false, privateOffered: false }) === null, 'unlisted without spaces: one choice is no choice')
  ok(F.columnVisibilityChoice(row(), { visibility: undefined, inSpace: false, privateOffered: false }) === null, 'no visibility reads unlisted')
  c = F.columnVisibilityChoice(row('private'), { ...pub, privateOffered: false })
  ok(same(ids(c), ['public', 'unlisted', 'private']) && c.value === 'private' && c.unavailable === true && c.options[2].unavailable, `stored private without spaces: kept, unavailable (${JSON.stringify(c)})`)
  c = F.columnVisibilityChoice(row(), { ...pub, privateOffered: false, stored: 'private' })
  ok(same(ids(c), ['public', 'unlisted', 'private']) && c.value === 'public' && c.unavailable === false, 'moved off a stored private: it can still go back, and is not the value')
  ok(F.columnVisibilityChoice(row('private'), { ...pub, inSpace: true }) === null, 'in a space: not offered')
  ok(F.columnVisibilityChoice(row(), { visibility: 'space', inSpace: true, privateOffered: true }) === null, 'New tracker\'s A private space: not offered')
  c = F.columnVisibilityChoice(row('unlisted'), pub)
  ok(c.value === 'unlisted', 'a column\'s own off your profile on a public tracker')
  c = F.columnVisibilityChoice(row('private'), { visibility: 'unlisted', inSpace: false, privateOffered: true })
  ok(c.value === 'private' && same(ids(c), ['unlisted', 'private']), 'private on an unlisted tracker')
  ok(F.columnVisibilityChoice(null, pub) === null && F.columnVisibilityChoice(row(), null) === null, 'nothing to read: null')
})

group('private fields: what a column\'s card and its note say (columnChoiceWords, columnMovedNote, P8.3)', () => {
  const NE = SPACE_COPY.notEncrypted
  // The card: a word for what it means only once chosen; A private space always the not-encrypted sentence.
  ok(F.columnChoiceWords('public', true) === '' && F.columnChoiceWords('public', false) === '', 'Public: the tracker\'s own word, no words')
  ok(F.columnChoiceWords('unlisted', true) === F.COLUMN_VISIBILITY.unlisted.description, `Off your profile, chosen: its values are still in the public record (${F.columnChoiceWords('unlisted', true)})`)
  ok(/still in the public record/.test(F.columnChoiceWords('unlisted', true)), '…which it says')
  ok(F.columnChoiceWords('unlisted', false) === '', 'Off your profile, not chosen: no words')
  ok(F.columnChoiceWords('private', true) === `${F.COLUMN_VISIBILITY.private.description} ${NE}`, `A private space, chosen: its name and goal stay public, then the not-encrypted sentence (${F.columnChoiceWords('private', true)})`)
  ok(F.columnChoiceWords('private', true).endsWith(NE) && F.columnChoiceWords('private', true).split(NE).length === 2, '…once, last')
  ok(F.columnChoiceWords('private', false) === NE, 'A private space, not chosen: the not-encrypted sentence alone')
  ok(F.columnChoiceWords('space', true) === '' && F.columnChoiceWords(undefined) === '', 'an unknown id: nothing')
  // The note under a logged column whose choice changed.
  ok(F.columnMovedNote('public', 'private', { rows: 15, name: 'Distance' }) === 'The 15 rows already logged keep their Distance in the public record. Editing a row moves its Distance to your private space.', `into A private space, 15 rows (${F.columnMovedNote('public', 'private', { rows: 15, name: 'Distance' })})`)
  ok(F.columnMovedNote('unlisted', 'private', { rows: 15, name: 'Distance' }) === F.columnMovedNote('public', 'private', { rows: 15, name: 'Distance' }), 'into it from Off your profile: the same')
  ok(F.columnMovedNote('private', 'public', { rows: 15, name: 'Heart rate' }) === 'The 15 rows already logged keep their Heart rate in your private space. Editing a row puts its Heart rate in the public record.', `out of it, 15 rows (${F.columnMovedNote('private', 'public', { rows: 15, name: 'Heart rate' })})`)
  ok(F.columnMovedNote('private', 'unlisted', { rows: 15, name: 'Heart rate' }) === F.columnMovedNote('private', 'public', { rows: 15, name: 'Heart rate' }), 'out of it to Off your profile: the same')
  ok(F.columnMovedNote('public', 'private', { rows: 1, name: 'Distance' }) === 'The row already logged keeps its Distance in the public record. Editing it moves its Distance to your private space.', `into it, one row (${F.columnMovedNote('public', 'private', { rows: 1, name: 'Distance' })})`)
  ok(F.columnMovedNote('private', 'public', { rows: 1, name: 'Heart rate' }) === 'The row already logged keeps its Heart rate in your private space. Editing it puts its Heart rate in the public record.', 'out of it, one row')
  ok(F.columnMovedNote('public', 'private', { name: 'Distance' }) === 'Rows already logged keep their Distance in the public record. Editing a row moves its Distance to your private space.', 'how many not known: no count')
  ok(F.columnMovedNote('public', 'private', { rows: 15 }) === 'The 15 rows already logged keep their values in the public record. Editing a row moves its value to your private space.', 'a column without a name: values')
  ok(F.columnMovedNote('public', 'private', { rows: 1 }) === 'The row already logged keeps its value in the public record. Editing it moves its value to your private space.', 'one row, no name: its value')
  ok(F.columnMovedNote('public', 'private', { rows: '15', name: '  Distance  ' }) === F.columnMovedNote('public', 'private', { rows: 15, name: 'Distance' }), 'a count as text and a padded name read the same')
  ok(F.columnMovedNote('public', 'unlisted', { rows: 15, name: 'Calories' }) === 'Rows already logged keep their values where they are.' && F.columnMovedNote('unlisted', 'public', { rows: 15 }) === F.COLUMN_MOVED_NOTE, 'between Public and Off your profile: every value stays in the public record')
  ok(F.columnMovedNote(undefined, 'unlisted', { rows: 15 }) === 'Rows already logged keep their values where they are until you edit one.' && F.COLUMN_MOVED_UNKNOWN === F.columnMovedNote(undefined, 'public'), 'where it came from not known: nothing more can be said')
  ok(F.COLUMN_UNAVAILABLE_NOTE === 'Private spaces aren’t available here, so its values can’t be logged on this device.', 'a private column where spaces don\'t work')
  const said = [F.COLUMN_MOVED_NOTE, F.COLUMN_MOVED_UNKNOWN, F.COLUMN_UNAVAILABLE_NOTE, F.columnMovedNote('public', 'private', { rows: 15, name: 'Distance' }), F.columnMovedNote('private', 'public', { rows: 1 })]
  ok(said.every((t) => !/—/.test(t) && !/encrypt/i.test(t)), 'no em dash, and never "encrypted" outside the one sentence')
})

group('private fields: a choice made, and the draft\'s private columns (P8.3)', () => {
  const r = { id: 'r', key: 'hr', label: 'Heart rate', type: 'number' }
  ok(F.withColumnVisibility(r, 'private').visibility === 'private' && F.withColumnVisibility(r, 'unlisted').visibility === 'unlisted', 'unlisted and private are set')
  ok(F.withColumnVisibility(r, 'public') === r, 'public on a row without one: the same row')
  const p = F.withColumnVisibility(r, 'private')
  ok(!('visibility' in F.withColumnVisibility(p, 'public')) && same(F.withColumnVisibility(p, 'public'), r), 'public removes the key')
  ok(F.withColumnVisibility(p, 'private') === p, 'the same choice: the same row')
  ok(F.withColumnVisibility(p, 'whatever').visibility === undefined, 'an unknown value reads public')
  // Going there and back in settings leaves nothing to save.
  const unl = { visibility: 'unlisted', inSpace: false, privateOffered: true, stored: 'public' }
  const there = F.pickColumnVisibility(r, 'private', unl)
  ok(there.visibility === 'private', 'chosen private')
  ok(same(F.pickColumnVisibility(there, 'unlisted', unl), r), 'back to Off your profile on an unlisted tracker: as stored (no key)')
  ok(F.pickColumnVisibility(r, 'unlisted', { ...unl, stored: undefined }).visibility === 'unlisted', 'a new column: what was chosen')
  ok(F.pickColumnVisibility(r, 'unlisted', { visibility: 'public', stored: 'public' }).visibility === 'unlisted', 'a public tracker: off your profile is its own')
  ok(same(F.pickColumnVisibility(there, 'public', { visibility: 'public', stored: 'public' }), r), 'and back to Public')
  // privateColumns.
  const d = F.draftFromTracker(rideOf())
  ok(same(F.privateColumns(d).map((f) => f.key), ['hr']), 'a form\'s private columns, serialized')
  ok(F.privateColumns({ ...d, space: 'at:space/did:plc:me/app.ethogram.personal/self' }).length === 0, 'none in a space')
  ok(F.privateColumns({ ...d, visibility: 'space' }).length === 0, 'none when New tracker goes to a space')
  ok(F.privateColumns(F.draftFromTracker(rideOf({}))).length === 0, 'none without one')
  ok(F.privateColumns({ ...F.pickKind(EMPTY_DRAFT, 'game'), config: { roundFields: [{ id: 'x', label: 'S', type: 'number', visibility: 'private' }] } }).length === 0 && F.privateColumns(null).length === 0, 'none for a game, or nothing')
  ok(F.privateColumns({ ...d, config: { ...d.config, fields: [...d.config.fields, { id: 'n', key: '', label: '', type: 'number', visibility: 'private' }] } }).length === 1, 'an unnamed row is no column')
})

group('private fields: the metric\'s reading line (metricPrivacyLine, P8.3)', () => {
  const m = (o) => ({ key: o.key || 'm', label: o.label || '', basis: 'field', field: 'distance', aggregation: 'sum', period: 'week', ...o })
  const pace = m({ key: 'pace', label: 'Pace', basis: 'ratio', field: 'moving', over: 'distance' })
  const ahr = m({ key: 'ahr', label: 'Average heart rate', field: 'hr', aggregation: 'mean' })
  const ride = rideOf()
  ok(MF.metricPrivacyLine(ride, pace) === 'Pace uses Distance and Moving time, and both are public.', `D-26's public one (${MF.metricPrivacyLine(ride, pace)})`)
  ok(MF.metricPrivacyLine(ride, ahr) === 'Average heart rate uses Heart rate, which is private. Its name and target stay in the public record.', `D-26's private one (${MF.metricPrivacyLine(ride, ahr)})`)
  const mixed = rideOf({ hr: 'private', moving: 'private' })
  ok(MF.metricPrivacyLine(mixed, pace) === 'Pace uses Distance and Moving time, and Moving time is private, so it is too. Its name and target stay in the public record.', `the mixed form (${MF.metricPrivacyLine(mixed, pace)})`)
  ok(MF.metricPrivacyLine(ride, m({ key: 'rows', label: 'Rides', basis: 'count', aggregation: 'count' })) === 'Rides counts rows, which are public.', 'the count form')
  const withTotal = rideOf({ hr: 'private' }, { rollups: [{ key: 'beats', label: 'Beats', expr: 'moving * hr' }] })
  ok(MF.metricPrivacyLine(withTotal, m({ key: 'b', label: 'Beats', basis: 'rollup', field: 'beats' })) === 'Beats uses Moving time and Heart rate, and Heart rate is private, so it is too. Its name and target stay in the public record.', `a total's inputs (${MF.metricPrivacyLine(withTotal, m({ key: 'b', label: 'Beats', basis: 'rollup', field: 'beats' }))})`)
  ok(MF.metricPrivacyLine(ride, pace, 'My pace').startsWith('My pace uses'), 'the row\'s name')
  ok(MF.metricPrivacyLine(rideOf({}), pace) === '', 'no column visibility: no line (every other form draws as it did)')
  ok(MF.metricPrivacyLine({ ...ride, space: 'at:space/did:plc:me/app.ethogram.personal/self' }, pace) === '', 'in a space: no line')
  ok(MF.metricPrivacyLine(ride, m({ field: 'gone' })) === '', 'a broken metric: no line')
  const unlisted = { ...ride, value: { ...ride.value, visibility: 'unlisted' } }
  ok(MF.metricPrivacyLine(unlisted, pace) === 'Pace uses Distance and Moving time, and both are off your profile.', 'an unlisted tracker reads off your profile')
  const run = { substrate: 'number', uri: 'at://did:plc:me/app.ethogram.number/run', value: { name: 'Run', inputMethod: 'value', unit: 'km', scale: 1 } }
  ok(MF.metricPrivacyLine(run, { key: 'w', label: 'Week', basis: 'value', aggregation: 'sum', period: 'week' }) === '', 'not a form: no line')
  for (const line of [MF.metricPrivacyLine(ride, pace), MF.metricPrivacyLine(ride, ahr)]) ok(!/—/.test(line) && !/encrypt/i.test(line), 'no em dash, never "encrypted"')
  ok(MF.METRIC_PRIVATE_NOTE === 'Its name and target stay in the public record.', 'what a private metric says stays public (METRIC_PRIVATE_NOTE)')
  ok(MF.metricPrivacyLine(ride, pace).endsWith('public.') && !MF.metricPrivacyLine(unlisted, pace).includes(MF.METRIC_PRIVATE_NOTE), 'only a metric reading a private value adds it (the public and off-your-profile lines unchanged)')
})

group('private fields: a private metric\'s first target starts from the default, never its reading (startTarget, P8.3)', () => {
  const now = new Date('2026-10-08T12:00:00')
  const ahr = { key: 'ahr', label: 'Average heart rate', basis: 'field', field: 'hr', aggregation: 'mean', period: 'week' }
  const kcal = { key: 'kc', label: 'Calories', basis: 'field', field: 'kcal', aggregation: 'sum', period: 'week' }
  const at = (rkey, d, fields, partFields) => ({
    rkey,
    value: { tracker: RIDE_URI, trackerKind: 'dataset', date: d, fields, createdAt: `${d}T08:00:00.000Z` },
    ...(partFields ? { part: { rkey, value: { fields: partFields }, entryFields: fields.filter((f) => !partFields.some((p) => p.key === f.key)) } } : {}),
  })
  // The owner's joined rows: Heart rate held in each row's part.
  const joined = [at('r1', '2026-10-06', [{ key: 'hr', value: 130 }, { key: 'kcal', value: 400 }], [{ key: 'hr', value: 130 }]), at('r2', '2026-10-07', [{ key: 'hr', value: 134 }, { key: 'kcal', value: 500 }], [{ key: 'hr', value: 134 }])]
  const bare = joined.map(({ part, ...r }) => r)
  const target = (spec, rows, metric, dir = 'decrease') => MF.startTarget(spec, rows, metric, dir, { now, system: 'metric' })?.goal?.targetValue
  ok(target(rideOf(), joined, ahr) === 1, `a metric over a private column: the default (1), never the rounded reading (got ${target(rideOf(), joined, ahr)})`)
  ok(target(rideOf({ kcal: 'unlisted' }), joined, ahr) === 1, 'Heart rate made public in the draft, its values still in the rows\' parts: still the default')
  ok(target(rideOf({ kcal: 'unlisted' }), bare, ahr) === 132, `the same rows without parts: the reading (got ${target(rideOf({ kcal: 'unlisted' }), bare, ahr)})`)
  ok(target(rideOf(), joined, kcal, 'increase') === 900, `an off-your-profile column still starts from its reading (got ${target(rideOf(), joined, kcal, 'increase')})`)
})

group('private fields: the columns that follow the tracker to Public (columnsFollowingTracker, columnsFollowWords, P8.3)', () => {
  const hr = { id: 'a', key: 'hr', label: 'Heart rate', type: 'number' }
  const cal = { id: 'b', key: 'cal', label: 'Calories', type: 'number', visibility: 'unlisted' }
  const pw = { id: 'c', key: 'pw', label: 'Power', type: 'number', visibility: 'private' }
  const blank = { id: 'd', key: '', label: '  ', type: 'number' }
  const on = { visibility: 'unlisted', inSpace: false, privateOffered: true }
  const follow = F.columnsFollowingTracker
  ok(same(follow([hr, cal, pw, blank], on), ['Heart rate']), 'only a named column with no choice of its own, drawn Off your profile by the tracker')
  ok(same(follow([hr], { ...on, privateOffered: false }), []), 'none where the choice wasn\'t drawn (one choice is no choice)')
  ok(same(follow([hr], { ...on, visibility: 'public' }), []), 'none on a tracker drawn Public')
  ok(same(follow([hr], { ...on, inSpace: true }), []) && same(follow([hr], { ...on, visibility: 'space' }), []), 'none in a space')
  ok(same(follow([hr], { ...on, visibility: undefined }), ['Heart rate']), 'no visibility reads off your profile')
  ok(same(follow(null, on), []) && same(follow([hr], null), []), 'none for no rows or no privacy')
  ok(same(follow([F.pickColumnVisibility({ ...hr, visibility: 'private' }, 'unlisted', { ...on, stored: 'private' })], on), []), 'a column moved to Off your profile has a choice of its own')
  const words = F.columnsFollowWords
  ok(words(['Heart rate'], 'public') === 'Heart rate will be public too.', 'one name')
  ok(words(['Heart rate', 'Calories'], 'public') === 'Heart rate and Calories will be public too.', 'two names')
  ok(words(['A', 'B', 'C'], 'public') === 'A, B and C will be public too.', 'three names')
  ok(words(['A', 'B', 'C', 'D'], 'public') === 'Four columns will be public too.', 'more than three: counted')
  ok(words(['A'], 'unlisted') === '' && words(['A'], 'space') === '' && words([], 'public') === '', 'nothing unless Public is chosen and a column follows')
})

/* ---- workouts (D-28, P8.5): New tracker's tenth kind and a workout's settings ---- */

const WD = { did: 'did:plc:workout', now: new Date('2026-11-03T12:00:00Z') }
// A workout made through New tracker (pickKind → pickSport → buildFields), stored.
// The store stamps a visibility at create, so a stored one always has one.
function madeWorkout(sport, { system = 'metric', rkey = 'w1', patch = null } = {}) {
  const d = F.pickSport(F.pickKind(EMPTY_DRAFT, 'workout'), sport, { system })
  const value = { visibility: 'public', ...buildFields(d, { system, now: WD.now }), ...(patch || {}) }
  return { uri: `at://${WD.did}/app.ethogram.dataset/${rkey}`, substrate: 'dataset', value }
}
const keysOf = (rows) => (rows || []).map((r) => r.key)
// These groups read as an owner on the metric system unless they say otherwise.
function wgroup(name, fn) {
  group(name, () => {
    U.setUnitsViewer({ system: 'metric' })
    try {
      fn()
    } finally {
      U.setUnitsViewer({ system: null })
    }
  })
}

wgroup('workouts: A workout asks its sport first, in step 1 (D-28, P8.5)', () => {
  const w = F.pickKind(EMPTY_DRAFT, 'workout')
  ok(w.substrate === 'dataset' && w.inputMethod === 'form' && F.kindOf(w) === 'workout', 'a form, read back as A workout')
  ok(same(w.config, { entryMode: 'workout' }), `no sport, no columns yet, never seedConfig's blank column (${JSON.stringify(w.config)})`)
  ok(!('metrics' in w), 'no metrics key until a sport is picked')
  ok(F.kindOf({ substrate: 'dataset', config: { entryMode: 'workout' } }) === 'workout' && F.kindOf({ substrate: 'dataset', presetId: 'workout', config: {} }) === 'form', 'kindOf reads the mode, never the preset')
  ok(F.stepBlocker('kind', w) === 'Pick a sport to continue' && F.createBlocker(w) === 'Pick a sport to continue', 'Next and Create wait for a sport')
  ok(F.settingsBlocker({ ...w, name: 'Running' }) === 'Pick a sport to save', 'and Save, should a stored one have none')
  ok(F.reachableStep('goal', w) === 'kind' && F.reachableStep('details', w) === 'kind', 'a cold link past step 1 starts there')
  ok(F.stepValue('kind', w) === 'A workout', 'the step list before a sport')
  ok(F.pickKind(w, 'workout') === w, 're-picking A workout keeps the draft')
  ok(F.pickSport(F.pickKind(EMPTY_DRAFT, 'form'), 'run') !== undefined && F.kindOf(F.pickSport(F.pickKind(EMPTY_DRAFT, 'form'), 'run')) === 'form', 'pickSport only on a workout draft')
  ok(F.pickSport(w, 'ski') === w && F.pickSport(w, '') === w, 'a sport the app does not know is refused')
})

// A workout draft whose heart rate has been answered.
const pickHeart = (d, v) => F.setColumns(d, d.config.fields.map((r) => (r.key === 'hr' ? F.withColumnVisibility(r, v) : r)))

wgroup('workouts: each sport seeds its template, on either system', () => {
  for (const system of ['metric', 'imperial']) {
    for (const sp of W.SPORTS) {
      const d = F.pickSport(F.pickKind(EMPTY_DRAFT, 'workout'), sp.id, { system })
      ok(d.name === sp.name, `${system} ${sp.id}: named ${sp.name} (${d.name})`)
      ok(same(keysOf(d.config.fields), W.WORKOUT_KEYS.filter((k) => sp.defaultColumns.includes(k))), `${sp.id}: its default columns in WORKOUT_KEYS order (${keysOf(d.config.fields)})`)
      ok(d.config.fields.every((r) => r.id), `${sp.id}: every column is an editor row`)
      ok(same(d.config.rollups, []), `${sp.id}: no totals`)
      for (const r of d.config.fields.filter((x) => x.dimension)) ok(r.unitPick === U.DIMENSIONS[r.dimension][system], `${system} ${sp.id} ${r.key}: picked in the system's unit (${r.unitPick})`)
      ok(F.stepBlocker('kind', d) === '' && F.stepValue('kind', d) === `A workout · ${sp.label}`, `${sp.id}: Next goes on; the step list says "A workout · ${sp.label}"`)
      const b = buildFields(d, { system })
      ok(b.entryMode === 'workout' && b.sport === sp.id && b.inputMethod === 'form', `${sp.id}: buildFields writes its mode and sport`)
      // Its heart rate waits to be picked, and unpicked is never written public (D-35).
      ok(same(b.fields, W.workoutColumns(sp.id).map((f) => (f.key === 'hr' ? { ...f, visibility: 'unlisted' } : f))), `${system} ${sp.id}: its columns are workoutColumns (${JSON.stringify(b.fields)})`)
      ok(same(buildFields(pickHeart(d, 'public'), { system }).fields, W.workoutColumns(sp.id)), `${system} ${sp.id}: and exactly those once heart rate is Public`)
      ok(!('rollups' in b) && b.fields.every((f) => !('unitOverride' in f)), `${system} ${sp.id}: no totals and no pin`)
      ok(same(b.metrics, W.defaultMetrics(sp.id)), `${system} ${sp.id}: its sport's default metrics`)
      const keys = Object.keys(b)
      ok(keys.indexOf('entryMode') === keys.indexOf('inputMethod') + 1 && keys.indexOf('sport') === keys.indexOf('entryMode') + 1, `${sp.id}: entryMode and sport right after inputMethod (${keys.join(',')})`)
      ok(F.createBlocker(d) === '', `${sp.id}: nothing stops Create`)
      ok(F.pickSport(d, sp.id, { system }) === d, `${sp.id}: the same sport returns the same draft`)
    }
  }
  const run = F.pickSport(F.pickKind(EMPTY_DRAFT, 'workout'), 'run', { system: 'metric' })
  const typed = { ...run, name: 'Lunch loops', color: 'moss', prompt: 'How far today?', icon: '🌤️', description: 'At lunch' }
  const ride = F.pickSport(typed, 'ride', { system: 'metric' })
  ok(ride.name === 'Lunch loops' && ride.color === 'moss' && ride.prompt === 'How far today?' && ride.icon === '🌤️' && ride.description === 'At lunch', 'a typed name, colour, question, emoji and description survive a sport switch')
  // The sport's own emoji follows the sport (D-37); one the person picked stays (above).
  ok(run.icon === '🏃' && F.pickSport(run, 'ride', { system: 'metric' }).icon === '🚴' && F.pickSport(run, 'swim', { system: 'metric' }).icon === '🏊', 'a sport starts on its emoji, and a switch takes the new one')
  ok(F.pickKind(run, 'count').icon === '' && F.pickKind(typed, 'count').icon === '🌤️', 'leaving A workout drops the sport’s emoji, never a picked one')
  const books = F.pickKind(EMPTY_DRAFT, 'books')
  ok(books.icon === '📚' && F.pickKind(books, 'films').icon === '🎬' && F.pickKind(books, 'amount').icon === '', 'Books and Films start on theirs')
  ok(F.createBlocker(books) === '', 'so Books can be made as it starts')
  ok(same(keysOf(ride.config.fields), ['distance', 'moving', 'elevation', 'hr', 'cadence']) && ride.config.fields.find((r) => r.key === 'cadence').unit === 'rpm', 'and the columns are the new sport\'s (a ride\'s cadence in rpm)')
  ok(F.pickSport(run, 'swim').name === 'Swimming' && F.pickSport({ ...run, name: '  ' }, 'swim').name === 'Swimming', 'a template name, or none, follows the sport')
  ok(F.pickSport({ ...run, color: '' }, 'swim').color === 'slate', 'no colour: the template\'s')
  const goal = W.weeklyDistanceGoal('run', 'metric')
  ok(same(F.pickSport({ ...run, goal }, 'swim').goal, goal), 'a goal on the distance stays (a swim has one)')
  ok(F.pickSport({ ...run, goal: { type: 'reach', basis: 'field', key: 'elevation', targetValue: 1 } }, 'swim').goal === null, 'a goal on a column the new sport lacks goes')
  ok(same(F.pickSport({ ...run, goal: { type: 'streak', cadence: { frequency: 'weekly' } } }, 'swim').goal, { type: 'streak', cadence: { frequency: 'weekly' } }), 'a streak stays')
  const form = F.pickKind(run, 'form')
  ok(F.kindOf(form) === 'form' && !('entryMode' in form.config) && !('sport' in form.config) && !('metrics' in form), 'A form from a workout drops its mode, sport and metrics')
  ok(form.config.fields.length === 1 && !form.config.fields[0].label, 'and starts with one column to fill in')
  ok(!('metrics' in F.pickKind(run, 'auto')) && !('metrics' in F.pickKind(run, 'amount')), 'any other kind drops the metrics')
  ok(!('metrics' in F.pickKind(F.pickKind(run, 'form'), 'workout')), 'a workout picked again starts without them')
})

wgroup('workouts: the preview, the goal and the ideas read the sport', () => {
  const run = F.pickSport(F.pickKind(EMPTY_DRAFT, 'workout'), 'run', { system: 'metric' })
  const m = F.previewModel(run)
  ok(m.question === 'Did you run today?', `the check-in's question in the sport's words (${m.question}: checkinFlow.questionFor)`)
  ok(m.card.kind === 'form' && same(m.card.rows, ['Distance', 'Moving time', 'Elevation gain', 'Average heart rate']) && m.row.action === 'Log', 'the card lists its columns; the row logs')
  ok(same(m.tile, { value: '0', unit: 'km this week', chart: 'bars' }), `the tile reads the week's distance (${JSON.stringify(m.tile)})`)
  try {
    U.setUnitsViewer({ system: 'imperial' })
    const swim = F.pickSport(F.pickKind(EMPTY_DRAFT, 'workout'), 'swim', { system: 'imperial' })
    ok(F.previewModel(swim).tile.unit === 'yd this week' && F.previewModel(F.pickSport(swim, 'run', { system: 'imperial' })).tile.unit === 'mi this week', 'a swim in yards, a run in miles')
    const g = F.defaultGoal('reach', F.shapeOf(swim))
    ok(same(g, W.weeklyDistanceGoal('swim', 'imperial')), `a swim's Reach starts on its weekly distance (${JSON.stringify(g)})`)
    ok(F.goalLineFor(g, F.shapeOf(swim)) === '5,000 yd a week, in total', `in the sport's units (${F.goalLineFor(g, F.shapeOf(swim))})`)
    ok(previewReading({ ...swim, goal: g }) === '5,000 yd a week', `the preview's line too (${previewReading({ ...swim, goal: g })})`)
  } finally {
    U.setUnitsViewer({ system: 'metric' })
  }
  const swim = F.pickSport(F.pickKind(EMPTY_DRAFT, 'workout'), 'swim', { system: 'metric' })
  ok(F.previewModel(swim).tile.unit === 'm this week' && F.previewModel({ ...swim, config: { ...swim.config, fields: [] } }).tile.unit === 'm this week', 'a swim in metres, its distance on or off')
  ok(same(F.defaultGoal('reach', F.shapeOf(run)), W.weeklyDistanceGoal('run', U.viewerSystem())), 'defaultGoal reach is weeklyDistanceGoal')
  ok(F.defaultGoal('reach', F.shapeOf({ ...run, config: { ...run.config, fields: run.config.fields.filter((r) => r.key !== 'distance') } })) === null, 'no distance: no default reach')
  ok(F.defaultGoal('reach', F.shapeOf(F.pickKind(EMPTY_DRAFT, 'form'))) === null, 'a plain form still has none')
  ok(F.goalLineFor({ type: 'reach', basis: 'count', targetValue: 10 }, F.shapeOf(run)) === '10 runs in all', 'a count in the sport\'s nouns')
  ok(F.goalLineFor({ type: 'reach', basis: 'count', targetValue: 1 }, F.shapeOf(F.pickSport(run, 'ride'))) === '1 ride in all', 'one ride')
  ok(F.goalLineFor({ type: 'reach', basis: 'count', targetValue: 10 }, { substrate: 'dataset' }) === '10 rows in all', 'a plain form still counts rows')
  // A goal on the moving time reads as a time, as a time tracker's does (whole seconds, no unit).
  const mv = (g) => F.goalLineFor({ basis: 'field', key: 'moving', ...g }, F.shapeOf(run))
  ok(mv({ type: 'reach', aggregation: 'sum', period: 'week', targetValue: 18000 }) === '5h a week, in total', `moving: 5h a week (${mv({ type: 'reach', aggregation: 'sum', period: 'week', targetValue: 18000 })})`)
  ok(mv({ type: 'limit', targetValue: 3600, cadence: { frequency: 'daily' } }) === 'Under 1h a day', `moving: under 1h a day (${mv({ type: 'limit', targetValue: 3600, cadence: { frequency: 'daily' } })})`)
  ok(mv({ type: 'range', min: 1800, max: 3600 }) === '30m to 1h', `moving: 30m to 1h (${mv({ type: 'range', min: 1800, max: 3600 })})`)
  ok(mv({ type: 'reach', aggregation: 'sum', targetValue: 3600 }) === '1h in all', `moving: 1h in all (${mv({ type: 'reach', aggregation: 'sum', targetValue: 3600 })})`)
  const plainShape = { substrate: 'dataset', fields: W.workoutColumns('run') }
  ok(F.goalLineFor({ type: 'reach', basis: 'field', key: 'moving', aggregation: 'sum', period: 'week', targetValue: 18000 }, plainShape) === '18,000 s a week, in total', "a plain form's duration column reads as it did")
  ok(F.goalLineFor({ type: 'reach', basis: 'field', key: 'distance', aggregation: 'sum', period: 'week', targetValue: 20000000 }, F.shapeOf(run)) === '20 km a week, in total', 'the distance still reads in km')
  const shape = F.shapeOf(run)
  ok(shape.entryMode === 'workout' && shape.sport === 'run', 'shapeOf carries a workout\'s mode and sport')
  ok(!('entryMode' in F.shapeOf(F.pickKind(EMPTY_DRAFT, 'form'))) && !('sport' in F.shapeOf(F.pickKind(EMPTY_DRAFT, 'form'))), 'and a plain form\'s none')
  // The goal form: a workout counts its sport's nouns and has no totals.
  const opts = G.bindingOptions(shape.fields, [{ key: 'x', label: 'X', expr: 'distance * 2' }], 'reach', shape)
  ok(opts[0].label === 'Runs' && opts[0].unit === 'runs' && opts.every((o) => o.basis !== 'rollup'), `Goal on: Runs, its columns, no totals (${opts.map((o) => o.label).join(', ')})`)
  ok(same(opts.slice(1).map((o) => o.label), ['Distance', 'Moving time', 'Elevation gain', 'Average heart rate']), 'its columns by their fixed words')
  ok(G.resolveBinding({ type: 'reach', basis: 'count', targetValue: 10 }, shape.fields, [], shape).unit === 'runs', 'a count binding reads runs')
  ok(G.bindingOptions(shape.fields, [], 'reach')[0].label === 'Row count' && G.resolveBinding({ basis: 'count' }, [], []).unit === 'rows', 'a plain form still reads rows')
  const swimShape = F.shapeOf(swim)
  ok(G.bindingOptions(swimShape.fields, [], 'range', swimShape).find((o) => o.key === 'distance').unit === 'm', 'a swim\'s distance goal is set in metres')
  // The ideas: a workout template reads as an idea over PRESETS (New
  // tracker's own search leaves it out: SEARCH_PRESETS, above).
  ok(F.ideaWords(PRESETS['workout-run']) === 'A workout', `a workout idea's row (${F.ideaWords(PRESETS['workout-run'])})`)
  const ideas = F.searchIdeas('run', PRESETS)
  // Two presets are named Running, both workouts: the idea (fit-run, with a
  // goal for the year and no heart rate column) comes first in the catalogue
  // and a name is listed once, so the template never shows beside it.
  ok(ideas.filter((p) => p.name === 'Running').length === 1 && ideas.find((p) => p.name === 'Running').id === 'fit-run' && PRESETS['fit-run'].entryMode === 'workout', `"run" lists Running once, a workout (${ideas.map((p) => p.name).join(', ')})`)
  ok(F.ideaWords(PRESETS['fit-run']) === 'A workout' && !PRESETS['fit-run'].fields.some((f) => f.key === 'hr' || f.key === 'hrMax') && PRESETS['workout-run'].fields.some((f) => f.key === 'hr'), 'the idea asks for no heart rate; the template keeps its sport’s columns')
  const idea = F.draftFromIdea(PRESETS['workout-run'])
  ok(F.kindOf(idea) === 'workout' && idea.config.sport === 'run' && same(keysOf(idea.config.fields), W.SPORTS[0].defaultColumns) && same(idea.metrics, W.defaultMetrics('run')), 'picking it carries its sport, columns and metrics')
  ok(F.stepBlocker('kind', idea) === '' && F.reachableStep('details', idea) === 'details', 'so it goes straight to Details')
})

wgroup('workouts: the columns turn on and off, never retyped (setWorkoutColumn)', () => {
  const run = F.pickSport(F.pickKind(EMPTY_DRAFT, 'workout'), 'run', { system: 'metric' })
  const ch = F.workoutColumnChoices(run)
  ok(same(ch.map((c) => c.key), W.WORKOUT_KEYS) && same(ch.filter((c) => c.on).map((c) => c.key), ['distance', 'moving', 'elevation', 'hr']), 'every column a run offers, its defaults on')
  ok(same(ch.map((c) => c.label), W.WORKOUT_FIELDS.map((f) => f.label)), 'in their fixed words')
  const swim = F.pickSport(run, 'swim')
  ok(!F.workoutColumnChoices(swim).some((c) => c.key === 'cadence'), 'a swim offers no cadence')
  const swimCad = { ...swim, config: { ...swim.config, fields: [...swim.config.fields, { id: 'c', key: 'cadence', label: 'Cadence', type: 'number', unit: 'spm', scale: 0 }] } }
  ok(F.workoutColumnChoices(swimCad).find((c) => c.key === 'cadence')?.on === true, 'but a swim\'s cadence that is on stays listed, to turn off')
  const swimOff = F.setWorkoutColumn(swimCad, 'cadence', false)
  ok(!F.workoutColumnChoices(swimOff).some((c) => c.key === 'cadence') && F.workoutColumnChoices(swimOff, { storedKeys: new Set(['cadence']) }).find((c) => c.key === 'cadence')?.on === false, 'off, it goes, unless it is stored (the box stays under the finger)')
  ok(F.setWorkoutColumn(swim, 'cadence', true) === swim, 'a swim never takes a cadence it doesn\'t offer')
  ok(F.setWorkoutColumn(run, 'speed', true) === run && F.setWorkoutColumn(run, 'distance', true) === run && F.setWorkoutColumn(run, 'cadence', false) === run, 'an unknown key, or no change: the same draft')
  ok(F.setWorkoutColumn(F.pickKind(EMPTY_DRAFT, 'form'), 'distance', true).config.fields.length === 1, 'never on a plain form')
  // Order and ids.
  const ids = new Map(run.config.fields.map((r) => [r.key, r.id]))
  const plus = F.setWorkoutColumn(run, 'cadence', true, { create: true })
  ok(same(keysOf(plus.config.fields), ['distance', 'moving', 'elevation', 'hr', 'cadence']), 'cadence goes in its place')
  const hrMax = F.setWorkoutColumn(plus, 'hrMax', true, { create: true })
  ok(same(keysOf(hrMax.config.fields), ['distance', 'moving', 'elevation', 'hr', 'hrMax', 'cadence']), 'Maximum heart rate between average heart rate and cadence')
  ok(hrMax.config.fields.filter((r) => ids.has(r.key)).every((r) => r.id === ids.get(r.key)), 'every other row keeps its id')
  ok(new Set(hrMax.config.fields.map((r) => r.id)).size === hrMax.config.fields.length, 'a new row gets an id of its own')
  const back = F.setWorkoutColumn(F.setWorkoutColumn(run, 'elevation', false, { create: true }), 'elevation', true, { create: true })
  ok(same(keysOf(back.config.fields), keysOf(run.config.fields)), 'off and on: back in its place')
  ok(same(buildFields(back, { system: 'metric' }).fields, buildFields(run, { system: 'metric' }).fields), 'and the record writes the same column')
  const cad = buildFields(plus, { system: 'metric' }).fields.find((f) => f.key === 'cadence')
  ok(same(cad, W.workoutField('cadence', 'run')), 'a column turned on is the known one (spm for a run)')
  // New tracker: the metrics follow the columns.
  const noDist = F.setWorkoutColumn(run, 'distance', false, { create: true })
  ok(same(noDist.metrics.map((x) => x.key), ['runs-this-week']), `no distance: only the count is left (${noDist.metrics.map((x) => x.key)})`)
  const noMoving = F.setWorkoutColumn(run, 'moving', false, { create: true })
  ok(same(noMoving.metrics.map((x) => x.key), ['this-weeks-distance', 'longest-run', 'runs-this-week']), 'no moving time: no pace')
  ok(same(F.setWorkoutColumn(noDist, 'distance', true, { create: true }).metrics, W.defaultMetrics('run')), 'on again: they come back')
  ok(same(F.setWorkoutColumn(run, 'distance', false).metrics, run.metrics), 'in settings the metrics are never touched')
  // Every column off.
  let none = run
  for (const k of W.WORKOUT_KEYS) none = F.setWorkoutColumn(none, k, false, { create: true })
  ok(none.config.fields.length === 0, 'every column off')
  ok(F.createBlocker({ ...none, name: 'Running' }) === 'Pick a column to continue' && F.stepBlocker('details', none) === 'Pick a column to continue', 'Details waits for a column')
  ok(F.stepBlocker('kind', none) === '' && F.reachableStep('details', none) === 'details', 'but step 1 never sends you back for one')
  ok(F.settingsBlocker({ ...none, name: 'Running' }) === 'Pick a column to save', 'and Save says so')
  // Who can see a column (P8.3) rides along.
  const privacy = { visibility: 'public', inSpace: false, privateOffered: true }
  const hrRow = run.config.fields.find((r) => r.key === 'hr')
  ok(F.columnVisibilityChoice(hrRow, privacy)?.value === null, 'heart rate starts with nothing chosen (D-35)')
  ok(F.columnVisibilityChoice(run.config.fields.find((r) => r.key === 'moving'), privacy)?.value === 'public', 'the other columns start Public')
  ok(F.stepBlocker('details', run, { privacy }) === 'Pick who can see average heart rate to continue' && F.reachableStep('goal', run, { privacy }) === 'details', 'Details waits for it')
  ok(F.settingsBlocker(run, { privacy }) === 'Pick who can see average heart rate to save', 'and Save, when it is turned on there')
  ok(F.stepBlocker('details', run, { privacy: { ...privacy, visibility: 'unlisted', privateOffered: false } }) === '', 'not where there is nothing to choose between')
  const open = { visibility: 'unlisted', inSpace: false, privateOffered: false, open: true }
  ok(F.heartToPick(run, open)?.key === 'hr' && F.heartToPick(run, { ...open, open: false }) === null, 'asked while who can see the tracker is still open, whatever the default')
  for (const v of ['public', 'unlisted', 'private']) {
    const said = pickHeart(run, v)
    const row = said.config.fields.find((r) => r.key === 'hr')
    ok(!('undecided' in row) && F.columnVisibilityChoice(row, privacy).value === v && F.stepBlocker('details', said, { privacy }) === '', `picked ${v}: it goes on`)
  }
  const again = F.setWorkoutColumn(F.setWorkoutColumn(pickHeart(run, 'public'), 'hr', false, { create: true }), 'hr', true, { create: true })
  ok(F.heartToPick(again, privacy)?.key === 'hr', 'turned off and on again it asks again')
  ok(F.heartToPick(F.setWorkoutColumn(pickHeart(run, 'public'), 'hrMax', true, { create: true }), privacy)?.key === 'hrMax', 'Max heart rate asks for itself')
  const priv = F.setColumns(run, run.config.fields.map((r) => (r.key === 'hr' ? F.withColumnVisibility(r, 'private') : r)))
  ok(same(F.privateColumns(priv).map((f) => f.key), ['hr']), 'a workout\'s private column is kept in the personal space')
  ok(same(F.columnsFollowingTracker(run.config.fields, { visibility: 'unlisted', inSpace: false, privateOffered: true }), ['Distance', 'Moving time', 'Elevation gain']), 'a workout\'s columns follow its tracker as a form\'s do, heart rate never unasked')
})

wgroup('workouts: settings read a workout back, keep its mode, and switch its sport (setSport)', () => {
  for (const system of ['metric', 'imperial']) {
    try {
      U.setUnitsViewer({ system })
      for (const sp of W.SPORTS) {
        const t = madeWorkout(sp.id, { system })
        const d = F.draftFromTracker(t)
        ok(d.config.entryMode === 'workout' && d.config.sport === sp.id && F.kindOf(d) === 'workout', `${system} ${sp.id}: its draft is a workout`)
        const back = buildFields(d, { system, now: WD.now })
        ok(same(Object.keys(back).sort(), Object.keys(t.value).sort()) && F.sameValue(back, t.value), `${system} ${sp.id}: buildFields(draftFromTracker(t)) reads back the record`)
        ok(same(F.settingsPatch(d, d, t, F.locksFor(t, 0)), {}) && same(F.settingsPatch(d, d, t, F.locksFor(t, 5)), {}), `${sp.id}: nothing changed, nothing to save`)
        ok(!F.draftChanged(d, F.draftFromTracker(t)), `${sp.id}: read again, unchanged`)
      }
    } finally {
      U.setUnitsViewer({ system: 'metric' })
    }
  }
  const strength = { uri: `at://${WD.did}/app.ethogram.dataset/s1`, substrate: 'dataset', value: { name: 'Strength', inputMethod: 'form', fields: [{ key: 'reps', label: 'Reps', type: 'number', scale: 0 }] } }
  const sd = F.draftFromTracker(strength)
  ok(!('entryMode' in sd.config) && !('sport' in sd.config) && F.kindOf(sd) === 'form', 'a plain form\'s draft has no mode or sport')
  ok(!('entryMode' in buildFields(sd)) && !('sport' in buildFields(sd)), 'and its record gains none')
  ok(F.locksFor(strength, 0).entryMode === true && F.locksFor(strength, 0).game === false, 'a form\'s mode is fixed at create, not folded into the game\'s locks')
  const run = madeWorkout('run')
  ok(F.locksFor(run, 0).entryMode === true && F.locksFor(run, 3).entryMode === true, 'a workout\'s mode is fixed whatever the count')
  ok(F.locksFor({ substrate: 'number', value: {} }, 3).entryMode === false && F.locksFor({ substrate: 'game', value: {} }, 3).entryMode === false, 'nothing else carries it')
  const d = F.draftFromTracker(run)
  // The mode never moves, even if a draft says otherwise.
  const generic = { ...d, config: { ...d.config, entryMode: 'generic' } }
  ok(!('entryMode' in F.settingsPatch(d, generic, run, F.locksFor(run, 0))), 'settingsPatch never carries entryMode')
  // The sport: words and defaults, never a stored figure.
  const ride = F.setSport(d, 'ride', { locks: F.locksFor(run, 0) })
  const p = F.settingsPatch(d, ride, run, F.locksFor(run, 0))
  ok(p.sport === 'ride', 'a sport change patches the sport')
  ok(same(Object.keys(p).sort(), ['metrics', 'sport']), `and the re-worded defaults, nothing else (${Object.keys(p)})`)
  const keys = (ms) => ms.map((m) => `${m.key}:${m.label}`)
  ok(same(keys(p.metrics), ['this-weeks-distance:This week’s distance', 'pace-this-month:Speed this month', 'longest-run:Longest ride', 'runs-this-week:Rides this week']), `the defaults re-worded, their keys kept (${keys(p.metrics)})`)
  ok(p.metrics[1].basis === 'ratio' && p.metrics[1].field === 'distance' && p.metrics[1].over === 'moving', 'pace became speed')
  ok(same(F.setSport(d, 'run'), d) && F.setSport(d, 'ski') === d && F.setSport(sd, 'run') === sd, 'the same sport, an unknown one, or a plain form: unchanged')
  // A hand-edited metric is kept.
  const renamed = { ...d, metrics: d.metrics.map((m) => (m.key === 'longest-run' ? { ...m, label: 'My longest' } : m)) }
  ok(F.setSport(renamed, 'ride').metrics.find((m) => m.key === 'longest-run').label === 'My longest', 'a renamed metric keeps its name')
  const targeted = { ...d, metrics: d.metrics.map((m) => (m.key === 'pace-this-month' ? { ...m, goal: { direction: 'decrease', targetValue: 300 } } : m)) }
  const aimed = targeted.metrics.find((m) => m.key === 'pace-this-month')
  ok(F.setSport(targeted, 'swim').metrics.find((m) => m.key === 'pace-this-month') === aimed && F.setSport(targeted, 'ride').metrics.find((m) => m.key === 'pace-this-month') === aimed, 'a pace given a target is kept as it is, on a swim and on a ride (never a speed that drops it)')
  // Cadence: an unlogged one takes the new sport's unit; a logged one keeps its own.
  const withCad = madeWorkout('run', { patch: { fields: [...run.value.fields, W.workoutField('cadence', 'run')] } })
  const cd = F.draftFromTracker(withCad)
  const fresh = F.setSport(cd, 'ride', { locks: F.locksFor(withCad, 0) })
  ok(fresh.config.fields.find((r) => r.key === 'cadence').unit === 'rpm', 'an unlogged cadence becomes rpm on a ride')
  const fp = F.settingsPatch(cd, fresh, withCad, F.locksFor(withCad, 0))
  ok(fp.fields?.find((f) => f.key === 'cadence')?.unit === 'rpm' && same(Object.keys(fp).sort(), ['fields', 'metrics', 'sport']), `which the patch carries (${Object.keys(fp)})`)
  const logged = F.setSport(cd, 'ride', { locks: F.locksFor(withCad, 4) })
  ok(logged.config.fields.find((r) => r.key === 'cadence').unit === 'spm', 'a logged cadence keeps spm')
  ok(!('fields' in F.settingsPatch(cd, logged, withCad, F.locksFor(withCad, 4))), 'so nothing about the columns is saved')
  ok(F.setSport(cd, 'swim').config.fields.find((r) => r.key === 'cadence').unit === 'spm' && F.workoutColumnChoices(F.setSport(cd, 'swim')).find((c) => c.key === 'cadence')?.on, 'a swim leaves a cadence as it is, listed to turn off')
  ok(same(F.setSport({ ...cd, goal: W.weeklyDistanceGoal('run', 'metric') }, 'ride').goal, W.weeklyDistanceGoal('run', 'metric')), 'the goal is untouched')
  // A stored column off and on again saves nothing, its visibility and pin included.
  const pinned = madeWorkout('run', { patch: { fields: run.value.fields.map((f) => (f.key === 'distance' ? { ...f, unitOverride: 'mi' } : f.key === 'hr' ? { ...f, visibility: 'private' } : f)) } })
  const pd = F.draftFromTracker(pinned)
  const storedVisibility = new Map(pinned.value.fields.map((f) => [f.key, f.visibility || 'public']))
  const opts = { storedVisibility, storedFields: pinned.value.fields }
  for (const k of ['distance', 'hr', 'elevation']) {
    const again = F.setWorkoutColumn(F.setWorkoutColumn(pd, k, false, opts), k, true, opts)
    ok(same(F.settingsPatch(pd, again, pinned, F.locksFor(pinned, 3)), {}), `${k}: off then on saves nothing`)
  }
  // A stored cadence, unlogged, follows the sport when turned back on; a logged one is its stored self.
  const rideCd = F.setSport(cd, 'ride', { locks: F.locksFor(withCad, 0) })
  const cadOpts = (n) => ({ storedFields: withCad.value.fields, locks: F.locksFor(withCad, n) })
  ok(F.setWorkoutColumn(F.setWorkoutColumn(rideCd, 'cadence', false, cadOpts(0)), 'cadence', true, cadOpts(0)).config.fields.find((r) => r.key === 'cadence').unit === 'rpm', 'an unlogged stored cadence comes back in the sport\'s unit')
  ok(F.setWorkoutColumn(F.setWorkoutColumn(cd, 'cadence', false, cadOpts(4)), 'cadence', true, cadOpts(4)).config.fields.find((r) => r.key === 'cadence').unit === 'spm', 'a logged one as it was stored')
  const onlyVis = F.setWorkoutColumn(F.setWorkoutColumn(pd, 'hr', false), 'hr', true, { storedVisibility })
  ok(onlyVis.config.fields.find((r) => r.key === 'hr').visibility === 'private', 'its stored visibility, from storedVisibility alone')
  // Removing a stored column: Save names it, and what stops counting.
  const noElev = F.setWorkoutColumn(d, 'elevation', false)
  ok(same(F.removedParts(run, noElev), { columns: ['Elevation gain'], totals: [], metrics: [] }), `removedParts names a removed stored column (${JSON.stringify(F.removedParts(run, noElev))})`)
  const noDist = F.setWorkoutColumn(d, 'distance', false)
  ok(same(F.removedParts(run, noDist), { columns: ['Distance'], totals: [], metrics: ['This week’s distance', 'Pace this month', 'Longest run'] }), `and the metrics it breaks (${JSON.stringify(F.removedParts(run, noDist).metrics)})`)
  ok(F.settingsPatch(d, noDist, run, F.locksFor(run, 3)).fields?.length === 3, 'Save removes it')
})

// ---- routes (D-28, P8.6) -------------------------------------------------------

wgroup('routes: draftFromTracker reads them on a workout only, buildFields writes them last (P8.6)', () => {
  const run = madeWorkout('run')
  ok(!('routes' in run.value) && !('routes' in F.draftFromTracker(run).config), 'a workout made in New tracker keeps no routes')
  for (const v of ['public', 'private']) {
    const t = madeWorkout('run', { patch: { routes: { visibility: v } } })
    const d = F.draftFromTracker(t)
    ok(same(d.config.routes, { visibility: v }), `${v}: read into config.routes`)
    const back = buildFields(d, { now: WD.now })
    const keys = Object.keys(back)
    ok(F.sameValue(back, t.value) && same(Object.keys(back).sort(), Object.keys(t.value).sort()), `${v}: buildFields(draftFromTracker(t)) reads back the record`)
    ok(keys[keys.length - 1] === 'routes' && keys.indexOf('metrics') >= 0 && keys.indexOf('metrics') < keys.indexOf('routes'), `${v}: written last, after metrics (${keys.join(',')})`)
    const offKeys = Object.keys(buildFields(F.setRoutes(d, 'off'), { now: WD.now }))
    ok(same(keys.filter((k) => k !== 'routes'), offKeys), `${v}: every other key in the order it had (${offKeys.join(',')})`)
    ok(same(back.routes, { visibility: v }), `${v}: exactly { visibility }`)
  }
  // Anything else is left out: an unknown visibility, extra keys, a plain form, another substrate.
  const unknown = madeWorkout('run', { patch: { routes: { visibility: 'friends' } } })
  const ud = F.draftFromTracker(unknown)
  ok(!('routes' in ud.config), 'an unknown visibility is left out of the draft')
  ok(same(F.settingsPatch(ud, ud, unknown, F.locksFor(unknown, 3)), {}), 'so it rides through a save untouched')
  ok(same(F.settingsPatch(ud, F.setRoutes(ud, 'off'), unknown, F.locksFor(unknown, 3)), {}), 'Off on it saves nothing either')
  ok(same(F.settingsPatch(ud, F.setRoutes(ud, 'public'), unknown, F.locksFor(unknown, 3)), { routes: { visibility: 'public' } }), 'Public replaces it')
  const extra = madeWorkout('run', { patch: { routes: { visibility: 'public', note: 'x' } } })
  ok(same(F.draftFromTracker(extra).config.routes, { visibility: 'public' }), 'extra keys are dropped: exactly { visibility }')
  const strength = { uri: `at://${WD.did}/app.ethogram.dataset/s2`, substrate: 'dataset', value: { name: 'Strength', inputMethod: 'form', fields: [{ key: 'reps', label: 'Reps', type: 'number', scale: 0 }], routes: { visibility: 'public' } } }
  const sd = F.draftFromTracker(strength)
  ok(!('routes' in sd.config), 'a plain form\'s draft never gains routes')
  ok(!('routes' in buildFields({ ...sd, config: { ...sd.config, routes: { visibility: 'public' } } })), 'nor does its record, even from a draft carrying them')
  const num = { uri: `at://${WD.did}/app.ethogram.number/n1`, substrate: 'number', value: { name: 'Steps', inputMethod: 'counter', scale: 0, routes: { visibility: 'public' } } }
  ok(!('routes' in F.draftFromTracker(num).config), 'nor a number tracker\'s')
  ok(!('routes' in buildFields({ ...F.draftFromTracker(num), config: { ...F.draftFromTracker(num).config, routes: { visibility: 'public' } } })), 'nor its record')
  // Never for a space draft: a settings draft in a space, New tracker's 'space'.
  const on = F.setRoutes(F.draftFromTracker(run), 'public')
  ok(same(buildFields(on).routes, { visibility: 'public' }), 'on: written')
  ok(!('routes' in buildFields({ ...on, space: 'at:space/did:plc:workout/app.ethogram.personal/self' })), 'never for a draft in a space')
  ok(!('routes' in buildFields({ ...on, visibility: 'space' })), 'nor for one headed for a space')
  ok(!('routes' in buildFields(F.setRoutes(F.draftFromTracker(run), 'off'))), 'off: no key')
})

wgroup('routes: EMPTY_DRAFT, New tracker\'s kinds, every sport and every preset are unchanged (P8.6)', () => {
  ok(!('routes' in EMPTY_DRAFT) && !('routes' in (EMPTY_DRAFT.config || {})), 'EMPTY_DRAFT has no routes')
  ok(!('routes' in buildFields(EMPTY_DRAFT)), 'nor does its record')
  for (const k of F.KINDS) {
    const d = F.pickKind(EMPTY_DRAFT, k.id)
    ok(!('routes' in (d.config || {})) && !('routes' in buildFields({ ...d, name: 'X' })), `${k.id}: no routes`)
  }
  for (const system of ['metric', 'imperial']) {
    for (const sp of W.SPORTS) {
      const d = F.pickSport(F.pickKind(EMPTY_DRAFT, 'workout'), sp.id, { system })
      ok(!('routes' in d.config) && !('routes' in buildFields(d, { system, now: WD.now })), `${system} ${sp.id}: pickSport keeps no routes`)
    }
  }
  for (const p of Object.values(PRESETS)) {
    const f = presetFields(p, { now: WD.now, system: 'metric' })
    ok(!f || !('routes' in f), `${p.id}: its record has no routes`)
  }
  // A New tracker draft (no storedRoutes, no settings) is never offered Routes by
  // WorkoutEditor; routeChoice itself would still read Off for a workout draft.
  ok(F.routeChoice(F.pickSport(F.pickKind(EMPTY_DRAFT, 'workout'), 'run'), { privateOffered: true })?.value === 'off', 'a workout draft reads Off')
})

wgroup('routes: Save patches them, never fixed once you log (settingsPatch, P8.6)', () => {
  const run = madeWorkout('run')
  const d = F.draftFromTracker(run)
  for (const n of [0, 5]) {
    const locks = F.locksFor(run, n)
    ok(same(F.settingsPatch(d, F.setRoutes(d, 'public'), run, locks), { routes: { visibility: 'public' } }), `${n} logged: Off to Public patches { routes: { visibility: 'public' } }`)
    ok(same(F.settingsPatch(d, F.setRoutes(d, 'private'), run, locks), { routes: { visibility: 'private' } }), `${n} logged: Off to A private space`)
    ok(same(F.settingsPatch(d, F.setRoutes(F.setRoutes(d, 'public'), 'off'), run, locks), {}), `${n} logged: there and back saves nothing`)
  }
  const pub = madeWorkout('run', { patch: { routes: { visibility: 'public' } } })
  const pd = F.draftFromTracker(pub)
  const off = F.settingsPatch(pd, F.setRoutes(pd, 'off'), pub, F.locksFor(pub, 5))
  ok('routes' in off && off.routes === undefined && Object.keys(off).length === 1, `Off: routes undefined, so the store drops it (${JSON.stringify(Object.keys(off))})`)
  ok(same(F.settingsPatch(pd, F.setRoutes(pd, 'private'), pub, F.locksFor(pub, 5)), { routes: { visibility: 'private' } }), 'Public to A private space')
  ok(same(F.settingsPatch(pd, pd, pub, F.locksFor(pub, 5)), {}) && same(F.settingsPatch(pd, F.setRoutes(pd, 'public'), pub, F.locksFor(pub, 5)), {}), 'unchanged: nothing')
  ok(F.draftChanged(pd, F.setRoutes(pd, 'off')) && !F.draftChanged(pd, F.setRoutes(pd, 'public')), 'draftChanged follows')
  ok(F.previewTracker(pub, F.setRoutes(pd, 'off'), off).value.routes === undefined, 'the preview reads it off')
  const lk = F.locksFor(pub, 5)
  ok(!Object.values(lk).some((x) => x === 'routes') && !('routes' in lk), 'locksFor holds nothing about routes')
  // In a space no routes are offered, so a draft there patches none.
  const inSpace = { ...pub, space: 'at:space/did:plc:workout/app.ethogram.personal/self', uri: 'at:space/did:plc:workout/app.ethogram.personal/self/did:plc:workout/app.ethogram.dataset/w9', value: { ...pub.value, routes: undefined } }
  const sd = F.draftFromTracker(inSpace)
  ok(same(F.settingsPatch(sd, F.setRoutes(sd, 'public'), inSpace, F.locksFor(inSpace, 0)), {}), 'a tracker in a space: Public patches nothing')
})

wgroup('routes: setSport, setColumns and setWorkoutColumn keep them; setRoutes (P8.6)', () => {
  const pub = madeWorkout('run', { patch: { routes: { visibility: 'private' } } })
  const d = F.draftFromTracker(pub)
  const want = { visibility: 'private' }
  ok(same(F.setSport(d, 'ride').config.routes, want), 'setSport keeps them')
  ok(same(F.setSport(d, 'ride', { locks: F.locksFor(pub, 4) }).config.routes, want), 'setSport, logged, keeps them')
  ok(same(F.setColumns(d, d.config.fields).config.routes, want), 'setColumns keeps them')
  ok(same(F.setWorkoutColumn(d, 'elevation', false).config.routes, want) && same(F.setWorkoutColumn(F.setWorkoutColumn(d, 'elevation', false), 'elevation', true).config.routes, want), 'setWorkoutColumn off and on keeps them')
  ok(same(F.setWorkoutColumn(d, 'calories', true, { storedFields: pub.value.fields }).config.routes, want), 'setWorkoutColumn on a new column keeps them')
  ok(same(buildFields(F.setSport(d, 'ride')).routes, want), 'and the record still carries them')
  // setRoutes
  ok(F.setRoutes(d, 'private') === d, 'the same draft when nothing changes')
  ok(F.setRoutes(d, 'nearby') === d && F.setRoutes(d, undefined) === d, 'an unknown value changes nothing')
  const offD = F.setRoutes(d, 'off')
  ok(!('routes' in offD.config) && F.setRoutes(offD, 'off') === offD, 'Off removes the key, and Off again is the same draft')
  ok(same(F.setRoutes(offD, 'public').config.routes, { visibility: 'public' }), 'Public sets { visibility }')
  ok(same(Object.keys(F.setRoutes(d, 'public').config), Object.keys(d.config)), 'the rest of the config is untouched')
  const strength = F.draftFromTracker({ uri: `at://${WD.did}/app.ethogram.dataset/s3`, substrate: 'dataset', value: { name: 'Strength', inputMethod: 'form', fields: [{ key: 'reps', label: 'Reps', type: 'number', scale: 0 }] } })
  ok(F.setRoutes(strength, 'public') === strength, 'it acts only on a workout')
  ok(F.setRoutes(EMPTY_DRAFT, 'public') === EMPTY_DRAFT && F.setRoutes(null, 'public') === null, 'nor on an empty draft')
})

wgroup('routes: what Routes offers, by privacy (routeChoice, P8.6)', () => {
  const run = madeWorkout('run')
  const d = F.draftFromTracker(run)
  const spaces = { visibility: 'public', inSpace: false, privateOffered: true }
  const none = { visibility: 'public', inSpace: false, privateOffered: false }
  const c = F.routeChoice(d, spaces, { stored: null })
  ok(c && c.value === 'off' && c.unavailable === false, 'Off as stored')
  ok(same(c.options.map((o) => o.id), ['off', 'public', 'private']), `Off, Public, A private space where spaces work (${c.options.map((o) => o.id)})`)
  ok(same(c.options.map((o) => o.title), ['Off', F.VISIBILITY.public.title, F.VISIBILITY.space.title]), 'in the tracker\'s words')
  ok(same(F.ROUTE_CHOICES, { off: { title: 'Off' }, public: { title: 'Public' }, private: { title: 'A private space' } }), 'ROUTE_CHOICES')
  ok(!c.options[0].description, 'Off says nothing more')
  ok(c.options[1].description === F.routePublicWords('metric'), 'Public says it is for good and its ends are cut')
  ok(c.options[2].description === `${F.ROUTE_PRIVATE_WORDS} ${SPACE_COPY.notEncrypted}`, 'A private space carries the not-encrypted sentence')
  ok(!c.options.some((o) => o.unavailable), 'none unavailable where spaces work')
  ok(F.routeChoice(F.setRoutes(d, 'private'), spaces).options[2].description === c.options[2].description, 'chosen or not')
  ok(F.routeChoice(F.setRoutes(d, 'public'), spaces).value === 'public' && F.routeChoice(F.setRoutes(d, 'private'), spaces).value === 'private', 'value follows the draft')
  // Where spaces don't work: no private space, unless the routes are stored there.
  const n = F.routeChoice(d, none, { stored: null })
  ok(same(n.options.map((o) => o.id), ['off', 'public']) && !n.unavailable, 'spaces off: Off and Public only')
  ok(same(F.routeChoice(F.setRoutes(d, 'public'), none, { stored: 'public' }).options.map((o) => o.id), ['off', 'public']), 'stored public, spaces off: the same')
  const priv = madeWorkout('run', { patch: { routes: { visibility: 'private' } } })
  const pd = F.draftFromTracker(priv)
  const kept = F.routeChoice(pd, none, { stored: 'private' })
  ok(kept.value === 'private' && kept.unavailable === true, 'stored private, spaces off: still A private space, unavailable')
  ok(kept.options.find((o) => o.id === 'private')?.unavailable === true && same(kept.options.map((o) => o.id), ['off', 'public', 'private']), 'its option kept, marked unavailable')
  const movedOff = F.routeChoice(F.setRoutes(pd, 'off'), none, { stored: 'private' })
  ok(movedOff.value === 'off' && !movedOff.unavailable && movedOff.options.some((o) => o.id === 'private' && o.unavailable), 'moved to Off: the private option stays (unavailable), the note goes')
  ok(F.routeChoice(pd, spaces, { stored: 'private' }).unavailable === false, 'stored private where spaces work: available')
  // Not offered: not a workout, or in a space.
  ok(F.routeChoice(F.draftFromTracker({ uri: 'at://x/app.ethogram.dataset/s', substrate: 'dataset', value: { name: 'S', inputMethod: 'form', fields: [] } }), spaces) === null, 'a plain form: null')
  ok(F.routeChoice(F.draftFromTracker({ uri: 'at://x/app.ethogram.number/n', substrate: 'number', value: { name: 'N', inputMethod: 'toggle' } }), spaces) === null, 'a number tracker: null')
  ok(F.routeChoice({ ...d, space: 'at:space/did:plc:workout/app.ethogram.personal/self' }, spaces) === null, 'a tracker in a space: null')
  ok(F.routeChoice(d, { ...spaces, inSpace: true }) === null && F.routeChoice({ ...d, visibility: 'space' }, spaces) === null, 'privacy in a space, or a draft headed for one: null')
  ok(F.routeChoice(null, spaces) === null && F.routeChoice(EMPTY_DRAFT, spaces) === null, 'no draft: null')
  ok(same(F.routeChoice(d, null).options.map((o) => o.id), ['off', 'public']), 'no privacy read: as where spaces don\'t work')
})

group('routes: the words, metric and imperial, and the moved note (P8.6)', () => {
  const metric = 'Routes are public for good once saved. The first and last 500 m are cut off before saving.'
  const imperial = 'Routes are public for good once saved. The first and last 0.3 mi are cut off before saving.'
  ok(F.routePublicWords('metric') === metric, `metric: "${F.routePublicWords('metric')}"`)
  ok(F.routePublicWords('imperial') === imperial, `imperial: "${F.routePublicWords('imperial')}"`)
  ok(F.routeTrimWords('metric') === '500 m' && F.routeTrimWords('imperial') === '0.3 mi', 'the trim in each system')
  try {
    U.setUnitsViewer({ system: 'imperial' })
    ok(F.routePublicWords() === imperial, 'the viewer\'s system by default (imperial)')
    const d = F.draftFromTracker(madeWorkout('run'))
    ok(F.routeChoice(d, { privateOffered: true }).options[1].description === imperial, 'and Routes reads it')
    U.setUnitsViewer({ system: 'metric' })
    ok(F.routePublicWords() === metric, 'the viewer\'s system by default (metric)')
  } finally {
    U.setUnitsViewer({ system: null })
  }
  // The figure is worked out, never typed: the trim's own constant.
  const code = `${F.routeTrimWords}\n${F.routePublicWords}\n${F.routeChoice}`
  ok(!/0\.3\b|0\.31\b|\b500\b|\bmi\b(?!')|\bm\b(?!')/.test(code.replace(/'mi'|'m'/g, '')), 'no hardcoded figure in the words: worked out from route.js#ROUTE_TRIM_METRES')
  ok(F.ROUTE_PRIVATE_WORDS === 'Kept in your private space.', 'ROUTE_PRIVATE_WORDS')
  ok(F.ROUTES_UNAVAILABLE_NOTE === 'Private spaces aren’t available here, so no route is saved on this device.', 'ROUTES_UNAVAILABLE_NOTE')
  // routesMovedNote
  ok(F.routesMovedNote('public', 'off', { routed: 3 }) === 'Routes already saved stay in the public record.', 'public to off, routes saved')
  ok(F.routesMovedNote('public', 'private', { routed: 1 }) === 'Routes already saved stay in the public record.', 'public to private')
  ok(F.routesMovedNote('private', 'public', { routed: 2 }) === 'Routes already saved stay in your private space.', 'private to public')
  ok(F.routesMovedNote('private', 'off', { routed: 2 }) === 'Routes already saved stay in your private space.', 'private to off')
  ok(F.routesMovedNote('off', 'public', { routed: 4 }) === '' && F.routesMovedNote('off', 'private', { routed: 4 }) === '', 'from off: nothing')
  ok(F.routesMovedNote('public', 'public', { routed: 4 }) === '' && F.routesMovedNote('private', 'private', { routed: 4 }) === '', 'unchanged: nothing')
  ok(F.routesMovedNote('public', 'off', { routed: 0 }) === '' && F.routesMovedNote('public', 'off') === '', 'none saved: nothing')
  const words = [metric, imperial, F.ROUTE_PRIVATE_WORDS, F.ROUTES_UNAVAILABLE_NOTE, ...Object.values(F.ROUTES_MOVED_NOTES), ...Object.values(F.ROUTE_CHOICES).map((c) => c.title)]
  for (const w of words) ok(!/—|–/.test(w), `no em or en dash: "${w}"`)
  for (const w of words) ok(w.split(/(?<=\.)\s+/).every((x) => /^[A-Z0-9][^A-Z]*$/.test(x)), `sentence case: "${w}"`)
  // RoutesChoice's group is named Routes (spec §8), its note pointed to from the group.
  const who = readFileSync(new URL('../src/screens/tracker/settings/WhoFields.jsx', import.meta.url), 'utf8')
  const rc = who.slice(who.indexOf('export function RoutesChoice'), who.indexOf('export function SpaceVisibility'))
  ok(/legend="Routes"/.test(rc) && /aria-describedby=\{note \? noteId : undefined\}/.test(rc) && /id=\{noteId\}/.test(rc), 'RoutesChoice: legend Routes, its note described-by')
  ok(!/\boutline\b(?!\s*:)/.test(rc.replace(/\/\/.*|\/\*[\s\S]*?\*\//g, '').replace(/Not outlined/g, '')), 'its cards are not outlined')
  const we = readFileSync(new URL('../src/screens/tracker/settings/WorkoutEditor.jsx', import.meta.url), 'utf8')
  ok(/const routes = settings \? routeChoice\(/.test(we), 'WorkoutEditor offers Routes in settings only')
})

/* ---- the goal form: what it keeps, a time tracker's hours, counting from the start (D-30) ---- */

const { goalEquals } = await import('../src/utils/trackerSettings.js')
const { dayStamp } = await import('../src/utils/dates.js')
const NOW_P = new Date('2026-12-17T12:00:00Z') // Thursday 17 December 2026
// The same goal whatever its keys' order (a save writes its own order).
const canon = (v) => (Array.isArray(v) ? v.map(canon) : v && typeof v === 'object' ? Object.fromEntries(Object.keys(v).sort().map((k) => [k, canon(v[k])])) : v)
const sameGoal = (a, b) => same(canon(a), canon(b))

group('goal form: a reach keeps its cadence while it reads the same (goalFormFrom → goalFromForm)', () => {
  // A counter's "8 glasses a day": a latest reading with a daily cadence.
  const cctx = G.goalContext({ type: 'reach', substrate: 'number', inputMethod: 'counter', scale: 0, unit: 'glasses' })
  const water = { type: 'reach', aggregation: 'latest', direction: 'increase', targetValue: 8, cadence: { frequency: 'daily' } }
  const wf = G.goalFormFrom(water, cctx)
  ok(same(wf.reachKept?.cadence, { frequency: 'daily' }) && wf.reachKept.aggregation === 'latest', `the form keeps what it doesn't edit: ${JSON.stringify(wf.reachKept)}`)
  ok(same(G.goalFromForm(wf, cctx, water), water), `saved unchanged: the cadence stays (${JSON.stringify(G.goalFromForm(wf, cctx, water))})`)
  ok(goalEquals(water, G.goalFromForm(wf, cctx, water)), 'so Save isn’t offered for nothing')
  const ten = G.goalFromForm({ ...wf, targetValue: '10' }, cctx, water)
  ok(ten.targetValue === 10 && same(ten.cadence, { frequency: 'daily' }), 'a new target keeps the cadence')
  ok(same(Object.keys(ten), ['type', 'aggregation', 'direction', 'targetValue', 'cadence']), `its keys in their place: ${JSON.stringify(Object.keys(ten))}`)
  const toSum = G.goalFromForm({ ...wf, aggregation: 'sum' }, cctx, water)
  ok(toSum.aggregation === 'sum' && !('cadence' in toSum), 'a total instead: the cadence goes')
  ok(!G.formBuilds(wf, cctx), 'a per-day reading doesn’t build: no date')
  const typed = G.goalFromForm({ ...wf, deadline: '2026-12-31', checkpoints: [{ value: '4' }] }, cctx, water)
  ok(!('deadline' in typed) && !('checkpoints' in typed) && same(typed.cadence, { frequency: 'daily' }), 'nor keeps one typed, the cadence still kept')
  ok(!goalEquals(water, { ...water, cadence: undefined }), 'a latest reading’s cadence is part of the goal (goalEquals)')

  // A total with a weekly cadence: kept while it is a total in all.
  const vctx = G.goalContext({ type: 'reach', substrate: 'number', inputMethod: 'value', scale: 1, unit: 'km' })
  const run = { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 200, cadence: { frequency: 'weekly' } }
  const rf = G.goalFormFrom(run, vctx)
  ok(rf.sumPeriod === 'all' && rf.targetValue === '20', 'read as a total in all, 20 km')
  ok(same(G.goalFromForm(rf, vctx, run), run), `saved unchanged: the weekly cadence stays (${JSON.stringify(G.goalFromForm(rf, vctx, run))})`)
  const week = G.goalFromForm({ ...rf, sumPeriod: 'week' }, vctx, run)
  ok(week.period === 'week' && week.scope === 'current' && !('cadence' in week), 'a week’s total instead: the period, no cadence')
  const latest = G.goalFromForm({ ...rf, aggregation: 'latest' }, vctx, run)
  ok(latest.aggregation === 'latest' && !('cadence' in latest), 'a latest reading instead: no cadence')
  const mean = G.goalFromForm({ ...rf, aggregation: 'mean' }, vctx, run)
  ok(mean.aggregation === 'mean' && !('cadence' in mean) && mean.period === 'week', 'an average instead: its own period, no cadence')
  ok(goalEquals(run, { ...run, cadence: undefined }), 'a total’s cadence is no difference to Save (the engine doesn’t read it)')

  // A latest reading's period ("80 kg a day") is kept the same way.
  const kg = G.goalContext({ type: 'reach', substrate: 'number', inputMethod: 'value', scale: 1, unit: 'kg' })
  const daily = { type: 'reach', aggregation: 'latest', direction: 'increase', targetValue: 800, period: 'day' }
  const df = G.goalFormFrom(daily, kg)
  ok(same(G.goalFromForm(df, kg, daily), daily), `a latest reading’s day period round trips (${JSON.stringify(G.goalFromForm(df, kg, daily))})`)
  ok(!('period' in G.goalFromForm({ ...df, aggregation: 'sum' }, kg, daily)), 'a total in all instead: no period')
  // Nothing to keep: none.
  ok(G.goalFormFrom({ type: 'reach', aggregation: 'sum', targetValue: 200 }, vctx).reachKept === null, 'no cadence, no period: nothing kept')
  const lctx = G.goalContext({ type: 'reach', substrate: 'list', inputMethod: 'note' })
  ok(same(G.goalFromForm(G.goalFormFrom({ type: 'reach', basis: 'count', targetValue: 30, cadence: { frequency: 'weekly' } }, lctx), lctx), { type: 'reach', basis: 'count', targetValue: 30 }), 'a count keeps none (it never read one)')
})

group('goal form: a time tracker’s checkpoints in hours (D-30)', () => {
  const tctx = G.goalContext({ type: 'reach', substrate: 'time', inputMethod: 'clock' })
  const goal = { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 360000, deadline: dayStamp('2026-12-31'), startDate: dayStamp('2026-01-01'), checkpoints: [{ value: 90000, date: dayStamp('2026-03-31') }, { value: 180000, name: 'Halfway' }] }
  const f = G.goalFormFrom(goal, tctx)
  ok(f.targetHours === '100' && f.targetMinutes === '0' && f.sumPeriod === 'all', '100h in all')
  ok(same(f.checkpoints.map((c) => [c.value, c.date, c.name]), [['25', '2026-03-31', ''], ['50', '', 'Halfway']]), `read in hours: ${JSON.stringify(f.checkpoints.map((c) => [c.value, c.date, c.name]))}`)
  ok(G.formBuilds(f, tctx), 'hours in all build over time')
  ok(sameGoal(G.goalFromForm(f, tctx, goal), goal), `saved unchanged: the same goal (${JSON.stringify(G.goalFromForm(f, tctx, goal))})`)
  const typed = G.goalFromForm({ ...f, checkpoints: [{ ...f.checkpoints[0], value: '37.5' }, f.checkpoints[1], { value: '' }, { value: 'x' }] }, tctx, goal)
  ok(same(typed.checkpoints, [{ value: 135000, date: dayStamp('2026-03-31') }, { value: 180000, name: 'Halfway' }]), `typed 37.5 hours, stored in seconds; blanks dropped (${JSON.stringify(typed.checkpoints)})`)
  ok(same(G.checkpointIssues({ ...f, checkpoints: [{ value: '100' }, { value: '50' }] }, tctx, { now: NOW_P }), ['past', '']), 'at the target in hours: past')
  ok(same(G.checkpointIssues({ targetHours: '100', targetMinutes: '30', aggregation: 'sum', checkpoints: [{ value: '100.25' }, { value: '100.5' }] }, tctx, { now: NOW_P }), ['', 'past']), 'the target’s minutes count')
  ok(G.nextCheckpoint({ ...f, checkpoints: [{ value: '50' }] }, tctx).value === '75', 'Add: halfway on from the last, in hours')
  ok(G.nextCheckpoint({ ...f, checkpoints: [] }, tctx, { current: 84 }).value === '92', 'Add: halfway on from where it stands now (84h), whole hours')
  ok(!G.formBuilds(G.goalFormFrom({ type: 'reach', aggregation: 'sum', targetValue: 36000, period: 'week', scope: 'current' }, tctx), tctx), 'a week’s hours: no date')
  const fresh = G.goalFormFrom(null, tctx)
  ok(fresh.sumPeriod === 'week' && !G.formBuilds(fresh, tctx), 'a new time goal starts weekly, so no date until it is in all')
})

group('goal form: counting from the start (countFrom, D-30)', () => {
  const bctx = G.goalContext({ type: 'reach', substrate: 'number', inputMethod: 'value', scale: 0, unit: 'books' })
  const books = { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 24, deadline: dayStamp('2026-12-31'), startDate: dayStamp('2026-01-01'), countFrom: 'start' }
  const f = G.goalFormFrom(books, bctx)
  ok(f.countFrom === 'start' && G.formCanCountFrom(f, bctx) && G.formCountsFrom(f, bctx), 'read: counts from its start')
  ok(sameGoal(G.goalFromForm(f, bctx, books), books), `saved unchanged: the same goal (${JSON.stringify(G.goalFromForm(f, bctx, books))})`)
  const all = G.goalFromForm({ ...f, countFrom: 'all' }, bctx, books)
  ok(!('countFrom' in all) && all.startDate === books.startDate && all.deadline === books.deadline, 'counting everything: no countFrom, the plan’s start kept')
  ok(G.goalFormFrom({ ...books, countFrom: undefined }, bctx).countFrom === 'all', 'absent reads as all')
  const weekly = { ...f, sumPeriod: 'week' }
  ok(!G.formCanCountFrom(weekly, bctx) && !G.formCountsFrom(weekly, bctx), 'a week’s total can’t: its week windows it')
  const wg = G.goalFromForm(weekly, bctx, books)
  ok(!('countFrom' in wg) && !('startDate' in wg) && !('deadline' in wg), 'and keeps none of it')
  const latest = { ...f, aggregation: 'latest' }
  ok(G.formBuilds(latest, bctx) && !G.formCanCountFrom(latest, bctx) && !G.formCountsFrom(latest, bctx), 'a latest reading builds, but counts nothing to start from')
  const lg = G.goalFromForm(latest, bctx, books)
  ok(!('countFrom' in lg) && lg.deadline === books.deadline && lg.startDate === books.startDate, 'its date and start stay, countFrom goes')
  const kg = G.goalContext({ type: 'reach', substrate: 'number', inputMethod: 'value', scale: 1, unit: 'kg' })
  const wf = G.goalFormFrom({ type: 'reach', aggregation: 'latest', direction: 'decrease', targetValue: 700, countFrom: 'start' }, kg)
  ok(wf.countFrom === 'start' && !G.formCountsFrom(wf, kg) && !('countFrom' in G.goalFromForm(wf, kg)), 'a stray countFrom on a reading is dropped on save')
  // A count: from its start, with no date, keeps that start.
  const lctx = G.goalContext({ type: 'reach', substrate: 'list', inputMethod: 'note' })
  const notes = { type: 'reach', basis: 'count', targetValue: 30, countFrom: 'start', startDate: dayStamp('2026-11-01') }
  const nf = G.goalFormFrom(notes, lctx)
  ok(G.formCanCountFrom(nf, lctx) && G.formCountsFrom(nf, lctx), 'a count can count from its start')
  ok(sameGoal(G.goalFromForm(nf, lctx, notes), notes), `a count from its start alone (no date) round trips, its start kept (${JSON.stringify(G.goalFromForm(nf, lctx, notes))})`)
  ok(!('startDate' in G.goalFromForm({ ...nf, countFrom: 'all' }, lctx, notes)), 'counting everything with no date or checkpoint: no start')
  // A new total from a date: the day typed, stored as its noon.
  const fresh = { ...G.goalFormFrom(null, bctx), aggregation: 'sum', targetValue: '12', countFrom: 'start', startDate: '2026-12-17' }
  ok(G.formCanCountFrom(fresh, bctx), 'a new total in all can')
  ok(same(G.goalFromForm(fresh, bctx), { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 12, countFrom: 'start', startDate: dayStamp('2026-12-17') }), `stored with its start: ${JSON.stringify(G.goalFromForm(fresh, bctx))}`)
  // A time tracker's hours in all can count from the start too.
  const tctx = G.goalContext({ type: 'reach', substrate: 'time', inputMethod: 'clock' })
  ok(G.formCanCountFrom({ ...G.goalFormFrom(null, tctx), sumPeriod: 'all', aggregation: 'sum' }, tctx), 'hours in all can')
  // The plan's first day as the form knows it.
  ok(G.formStartDay({ startDate: '2026-03-01', planned: true }, NOW_P) === '2026-03-01', 'its start when it has one')
  ok(G.formStartDay({ planned: true }, NOW_P) === '', 'a plan from before starts were stamped: the tracker’s own')
  ok(G.formStartDay({}, NOW_P) === '2026-12-17', 'a new plan starts today')
})

group('Save’s blocker counts the marked checkpoints (checkpointBlocker)', () => {
  const g = (cps) => ({ type: 'reach', aggregation: 'sum', targetValue: 24, checkpoints: cps })
  ok(F.checkpointBlocker(g([{ value: 30 }])) === F.CHECKPOINT_BLOCKER, 'one: the blocker as it was')
  ok(F.checkpointBlocker(g([{ value: 30 }, { value: 40 }])) === 'Fix the 2 marked checkpoints to continue', 'two: says how many')
  ok(F.checkpointBlocker(g([{ value: 3 }])) === '' && F.checkpointBlocker(null) === '', 'none: nothing')
  ok(F.stepBlocker('goal', { goal: g([{ value: 30 }, { value: 40 }]) }) === 'Fix the 2 marked checkpoints to continue', 'the goal step says it')
})

// ---- a Save over a record that moved on meanwhile ------------------------------

const numberOf = (value) => ({ uri: 'at://did:plc:me/app.ethogram.number/n', rkey: 'n', substrate: 'number', value: { name: 'Distance', inputMethod: 'value', scale: 0, unit: 'km', visibility: 'public', ...value } })
// The record a Save leaves, as useTrackerSettings writes it.
function saved(initial, draft, tracker, count, goalBase = initial.goal) {
  const locks = F.locksFor(tracker, count)
  const value = { ...tracker.value, ...F.settingsPatch(initial, draft, tracker, locks) }
  const g = F.settingsGoal(initial, draft, tracker, locks, { goalBase })
  if (g.changed) value.goal = g.goal || undefined
  return value
}

group('Save: picks, the goal, targets and bounds are written at the precision that is saved', () => {
  const metric = { key: 'week', label: 'This week', basis: 'value', aggregation: 'sum', period: 'week', goal: { direction: 'increase', targetValue: 20 } }
  const count = { key: 'days', label: 'Days', basis: 'count', aggregation: 'count', period: 'week', goal: { direction: 'increase', targetValue: 3 } }
  const t = numberOf({ presets: [{ id: 'a', value: 5, op: 'add' }], entry: { method: 'manual', min: 1, max: 40, step: 2 }, goal: { type: 'reach', aggregation: 'sum', targetValue: 20, checkpoints: [{ value: 10 }] }, metrics: [metric, count] })
  const opened = F.draftFromTracker(t)
  const tenths = F.setPrecision(opened, 1)
  ok(tenths.config.presets[0].value === '5' && tenths.goal.targetValue === 200, 'the draft at one decimal place')
  const free = saved(opened, tenths, t, 0)
  ok(free.scale === 1 && free.presets[0].value === 50 && free.goal.targetValue === 200 && free.goal.checkpoints[0].value === 100, 'nothing logged: all of it at one place')
  ok(free.metrics[0].goal.targetValue === 200 && free.metrics[1].goal.targetValue === 3, 'a metric’s target too, a count’s left')
  ok(same(free.entry, { method: 'manual', min: 10, max: 400, step: 20 }), `and the bounds stored beside them (${JSON.stringify(free.entry)})`)
  const held = saved(opened, tenths, t, 1)
  ok(same(held, t.value), `a first entry meanwhile holds the precision, so nothing moves (${JSON.stringify(held)})`)
  // Figures typed at the unsaved precision are the figures they read.
  const typed = { ...tenths, config: { ...tenths.config, presets: [{ ...tenths.config.presets[0], value: '7' }] }, goal: { ...tenths.goal, targetValue: 250 }, metrics: [{ ...metric, goal: { ...metric.goal, targetValue: 300 } }, count] }
  const h2 = saved(opened, typed, t, 1)
  ok(h2.scale === 0 && h2.presets[0].value === 7 && h2.goal.targetValue === 25 && h2.goal.checkpoints[0].value === 10 && h2.metrics[0].goal.targetValue === 30, 'edited ones are written at the stored precision')
  // Another device changed the precision while this form was open.
  const now = { ...t, value: { ...t.value, scale: 1, presets: [{ id: 'a', value: 50, op: 'add' }], goal: { ...t.value.goal, targetValue: 200, checkpoints: [{ value: 100 }] }, metrics: [{ ...metric, goal: { ...metric.goal, targetValue: 200 } }, count], entry: { method: 'manual', min: 10, max: 400, step: 20 } } }
  ok(same(saved(opened, { ...opened, name: 'Miles' }, now, 0), { ...now.value, name: 'Miles' }), 'changed elsewhere: another edit leaves it')
  const more = saved(opened, { ...opened, config: { ...opened.config, presets: [{ ...opened.config.presets[0], value: '8' }] }, goal: { ...opened.goal, targetValue: 30 } }, now, 0)
  ok(more.scale === 1 && more.presets[0].value === 80 && more.goal.targetValue === 300 && more.goal.checkpoints[0].value === 100, 'and what is edited is written at it')
})

group('Save: what it measures arriving locked leaves the figures in the record’s unit', () => {
  const t = numberOf({ presets: [{ id: 'a', value: 5, op: 'set' }], goal: { type: 'reach', aggregation: 'sum', targetValue: 20 } })
  const opened = F.draftFromTracker(t)
  const metres = F.setMeasure(opened, 'distance', 'km', { system: 'metric' })
  ok(metres.goal.targetValue === 20000000, 'the draft in metres')
  ok(same(saved(opened, metres, t, 1), t.value), 'locked as a plain amount: 5 km and 20 km stay 5 and 20')
  const typed = { ...metres, goal: { ...metres.goal, targetValue: 25000000 } }
  ok(saved(opened, typed, t, 1).goal.targetValue === 25, 'a target typed meanwhile reads the same')
  const free = saved(opened, metres, t, 0)
  ok(free.dimension === 'distance' && free.scale === 3 && free.presets[0].value === 5000000 && free.goal.targetValue === 20000000, 'nothing logged: all of it measured')
  // And a record made to measure elsewhere.
  const m = { ...t, value: free }
  const back = saved(opened, { ...opened, goal: { ...opened.goal, targetValue: 30 } }, m, 3)
  ok(back.scale === 3 && back.goal.targetValue === 30000000 && back.presets[0].value === 5000000, 'measured elsewhere: 30 km is written in metres')
  const other = F.setMeasure(F.draftFromTracker(m), '', null, { system: 'metric' })
  ok(same(saved(F.draftFromTracker(m), other, m, 2), m.value), 'and one that measures stays so once logged')
})

group('Save: a form’s column keeps its precision and what is set on it', () => {
  const f = { uri: 'at://did:plc:me/app.ethogram.dataset/d', rkey: 'd', substrate: 'dataset', value: { name: 'Lifts', inputMethod: 'form', visibility: 'public', fields: [{ key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 0 }, { key: 'feel', label: 'Feel', type: 'rating', min: 1, max: 5 }], goal: { type: 'reach', basis: 'field', key: 'weight', aggregation: 'latest', targetValue: 90 }, metrics: [{ key: 'best', label: 'Best', basis: 'field', field: 'weight', aggregation: 'max', period: 'all', goal: { direction: 'increase', targetValue: 100 } }] } }
  const opened = F.draftFromTracker(f)
  const col = (d, p) => F.setColumns(d, d.config.fields.map((r) => (r.key === 'weight' ? { ...r, ...p } : r)))
  const tenths = col(opened, { scale: 1 })
  ok(tenths.goal.targetValue === 900 && tenths.metrics[0].goal.targetValue === 1000, 'a column’s precision takes the goal and targets on it along')
  const free = saved(opened, tenths, f, 0)
  ok(free.fields[0].scale === 1 && free.goal.targetValue === 900 && free.metrics[0].goal.targetValue === 1000, 'nothing logged: saved so')
  ok(same(saved(opened, tenths, f, 1), f.value), `logged: all of it stays (${JSON.stringify(saved(opened, tenths, f, 1))})`)
  const lb = F.setColumnMeasure(opened, opened.config.fields[0].id, 'mass', 'kg', { system: 'metric' })
  ok(lb.goal.targetValue === 900000 && same(saved(opened, lb, f, 1), f.value), 'and one made to measure')
  // 3.22: a rating column's range is part of its answers.
  const wide = F.setColumns(opened, opened.config.fields.map((r) => (r.key === 'feel' ? { ...r, rating: { ...r.rating, min: 0, max: 10 } } : r)))
  const feel = (v) => v.fields.find((x) => x.key === 'feel')
  ok(feel(saved(opened, wide, f, 0)).max === 10, 'a rating column’s range is open until something is logged')
  ok(feel(saved(opened, wide, f, 1)).min === 1 && feel(saved(opened, wide, f, 1)).max === 5, 'then it is fixed with its type')
})

group('a lock that arrives while the form is open (lockedDraft)', () => {
  const t = numberOf({ presets: [{ id: 'a', value: 5, op: 'set' }], goal: { type: 'reach', aggregation: 'sum', targetValue: 20 } })
  const opened = F.draftFromTracker(t)
  const tenths = { ...F.setPrecision(opened, 1), name: 'Far' }
  ok(F.lockedDraft(opened, tenths, t, F.locksFor(t, 0)) === tenths, 'nothing logged: the same draft')
  ok(F.lockedDraft(opened, opened, t, F.locksFor(t, 1)) === opened, 'nothing astray: the same draft')
  const h = F.lockedDraft(opened, tenths, t, F.locksFor(t, 1))
  ok(h.config.scale === 0 && h.config.presets[0].value === '5' && h.goal.targetValue === 20 && h.name === 'Far', 'the precision goes back, its figures with it, the name stays')
  ok(F.lockedDraft(opened, h, t, F.locksFor(t, 1)) === h, 'and it settles there')
  const counter = { ...opened, inputMethod: 'counter' }
  ok(F.lockedDraft(opened, counter, t, F.locksFor(t, 1)).inputMethod === 'value', 'how you log it goes back too')
  const g = { uri: 'at://x/app.ethogram.game/g', rkey: 'g', substrate: 'game', value: { name: 'Darts', format: 'solo', roundFields: [{ key: 'feel', label: 'Feel', type: 'rating', min: 1, max: 5 }], scoring: { basis: 'rounds' }, visibility: 'public' } }
  const gd = F.draftFromTracker(g)
  const gw = { ...gd, config: { ...gd.config, roundFields: gd.config.roundFields.map((r) => ({ ...r, rating: { ...r.rating, max: 10 } })) } }
  ok(F.lockedDraft(gd, gw, g, F.locksFor(g, 1)).config.roundFields[0].rating.max === 5, 'and a scorecard’s rating column')
})

group('Save: a figure reads the same whatever the precision or measure it lands in', () => {
  const read = (v, stored) => {
    if (!U.isDimension(v.dimension)) return stored / 10 ** (v.scale || 0)
    return U.toDisplay(U.fromStored ? U.fromStored(v.dimension, stored) : stored / 10 ** U.DIMENSIONS[v.dimension].scale, v.dimension, 'km')
  }
  let bad = 0
  for (const from of [0, 1, 2]) for (const to of [0, 1, 2]) for (const other of [0, 1, 2]) for (const n of [0, 1]) {
    const at = (x, p) => x * 10 ** p
    const t0 = numberOf({ scale: from, presets: [{ id: 'a', value: at(5, from), op: 'add' }], goal: { type: 'limit', aggregation: 'sum', targetValue: at(20, from) } })
    const opened = F.draftFromTracker(t0)
    const mine = F.setPrecision(opened, to)
    const now = numberOf({ ...t0.value, scale: other, presets: [{ id: 'a', value: at(5, other), op: 'add' }], goal: { type: 'limit', aggregation: 'sum', targetValue: at(20, other) } })
    const v = saved(opened, { ...mine, goal: { ...mine.goal, targetValue: at(30, to) } }, now, n)
    if (read(v, v.presets[0].value) !== 5 || read(v, v.goal.targetValue) !== 30) bad++
    if (n && v.scale !== other) bad++
  }
  ok(bad === 0, `5 and 30 read 5 and 30 (${bad} wrong)`)
})

group('a free amount connected at another precision (rescaleAmount)', () => {
  const v = { goal: { type: 'reach', targetValue: 20 }, presets: [{ id: 'a', value: 5, op: 'add' }], entry: { min: 1, max: 40 }, metrics: [{ key: 'm', basis: 'value', aggregation: 'sum', period: 'week', goal: { direction: 'increase', targetValue: 'soon' } }] }
  const out = F.rescaleAmount(v, 0, 2)
  ok(out.goal.targetValue === 2000 && out.presets[0].value === 500 && same(out.entry, { min: 100, max: 4000 }), 'the goal, the picks and the daily bounds move')
  ok(!('metrics' in out), 'a target that isn’t a number is left, never written as 0')
  ok(same(F.rescaleAmount(v, 1, 1), {}), 'the same precision: nothing')
  ok(!('goal' in F.rescaleAmount({ goal: { type: 'reach', basis: 'count', targetValue: 12 } }, 0, 2)), 'a count is no amount')
  const d = F.setPrecision({ ...F.draftFromTracker(numberOf({ goal: { type: 'reach', basis: 'count', targetValue: 12 } })) }, 1)
  ok(d.goal.targetValue === 12, 'nor in the form (setPrecision)')
})

group('a pace target names its distance whole (paceLegend)', () => {
  const pace = { key: 'pace', label: 'Pace', basis: 'ratio', field: 'moving', over: 'distance', aggregation: 'sum', period: 'month' }
  const legend = (sport, system) => MF.paceLegend(TM.metricTargetSpec(madeWorkout(sport), pace, { system, owner: true }))
  ok(legend('swim', 'metric') === 'Pace per 100 m' && legend('swim', 'imperial') === 'Pace per 100 yd', `a swim’s (${legend('swim', 'metric')})`)
  ok(legend('row', 'metric') === 'Pace per 500 m', 'a row’s')
  ok(legend('run', 'metric') === 'Pace per km' && legend('run', 'imperial') === 'Pace per mi', 'a run’s')
})

group('Save: a project’s steps, only what was changed of each (mergeMilestones)', () => {
  const uri = 'at://did:plc:me/app.ethogram.number/run'
  const rows = [{ id: 'a', title: 'Plan' }, { id: 'b', title: 'Tiles' }, { id: 'c', title: 'Paint' }].map((r) => ({ ...r, trackerUri: undefined }))
  const stored = [{ id: 'a', title: 'Plan', order: 0, trackerUri: uri }, { id: 'b', title: 'Tiles', done: true, doneAt: 'x', order: 1 }, { id: 'c', title: 'Paint', done: false, order: 2 }]
  const rename = rows.map((r) => (r.id === 'b' ? { ...r, title: 'Lay tiles' } : r))
  const out = F.mergeMilestones(stored, rename, rows)
  ok(out[0].trackerUri === uri && !('done' in out[0]), 'a step linked meanwhile stays linked')
  ok(out[1].title === 'Lay tiles' && out[1].done === true && out[1].doneAt === 'x', 'the one renamed is renamed, still done')
  const elsewhere = [{ id: 'a', title: 'Plan it', order: 0, done: false }, { id: 'n', title: 'Grout', order: 1, done: false }, { id: 'c', title: 'Paint', order: 2, done: false }]
  const m = F.mergeMilestones(elsewhere, [...rename, { id: 'z', title: 'Clean up' }], rows)
  ok(same(m.map((x) => [x.id, x.title, x.order]), [['a', 'Plan it', 0], ['b', 'Lay tiles', 1], ['n', 'Grout', 2], ['c', 'Paint', 3], ['z', 'Clean up', 4]]), `renamed, added and removed elsewhere (${JSON.stringify(m.map((x) => x.id))})`)
  ok(same(F.mergeMilestones(elsewhere, [...rows, { id: 'z', title: 'Z' }], rows).map((x) => x.id), ['a', 'n', 'c', 'z']), 'one removed elsewhere and untouched here stays gone')
  ok(same(F.mergeMilestones(stored, rows.filter((r) => r.id !== 'b'), rows).map((x) => x.id), ['a', 'c']), 'one removed here goes')
  ok(same(F.mergeMilestones(elsewhere, [rows[2], rows[0], rows[1]], rows).map((x) => x.id), ['c', 'a', 'n']), 'moved here: this order, one added elsewhere after the step it follows')
  const swapped = [{ ...stored[2], order: 0 }, { ...stored[0], order: 1 }, { ...stored[1], order: 2 }]
  ok(same(F.mergeMilestones(swapped, rename, rows).map((x) => [x.id, x.order]), [['c', 0], ['a', 1], ['b', 2]]), 'moved elsewhere: that order stays')
  const un = F.mergeMilestones(stored, rows.map((r) => (r.id === 'a' ? { ...r, trackerUri: null } : r)), [{ ...rows[0], trackerUri: uri }, rows[1], rows[2]])
  ok(!('trackerUri' in un[0]) && un[0].done === false, 'unlinked here: a step you tick')
  const re = F.mergeMilestones(stored, rows.map((r) => (r.id === 'c' ? { ...r, trackerUri: uri } : r)), rows)
  ok(re[2].trackerUri === uri && !('done' in re[2]), 'linked here')
  // The rows open in the order they are drawn in.
  const p = { uri: 'at://x/app.ethogram.project/p', substrate: 'project', value: { name: 'Kitchen', milestones: [{ id: 'q', title: 'Second', order: 1 }, { id: 'p', title: 'First', order: 0 }] } }
  ok(same(F.draftFromTracker(p).config.milestones.map((r) => r.id), ['p', 'q']), 'as drawn, not as stored')
})

console.log(`\n${checks - failures} of ${checks} checks passed`)
if (failures) process.exit(1)
