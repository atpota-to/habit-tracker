#!/usr/bin/env node
/**
 * check-tracker-form — the tracker form model's test bench
 * (src/utils/trackerForm.js: New tracker, P4.4, and a tracker's settings, P4.5).
 *
 *   node scripts/check-tracker-form.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'Europe/London'

import * as F from '../src/utils/trackerForm.js'
import { EMPTY_DRAFT, buildFields } from '../src/utils/trackerDraft.js'
import { PRESETS } from '../src/constants/onboardingPresets.js'
import { rollupsToRows, serializeRollups } from '../src/utils/dataset.js'
import { configLine, fieldDetail, goalMeasure, goalPeriod, goalPeriods, lockNote, settingsSummary } from '../src/utils/trackerSettings.js'
import * as G from '../src/utils/goalForm.js'
import * as U from '../src/utils/units.js'
import { rowReading, tileModel } from '../src/utils/boardTiles.js'
import { dayKey } from '../src/utils/dates.js'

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
  ok(F.KINDS.length === 9, 'nine kinds plus From another app')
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
    project: ['project', null],
    game: ['game', 'scorecard'],
  }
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
  ok(F.stepBlocker('details', { ...amount, name: 'Run' }) === '', 'named')
  ok(F.stepBlocker('goal', amount) === '' && F.stepBlocker('who', amount) === '', 'goal and who never block')
  const form = { ...F.pickKind(EMPTY_DRAFT, 'form'), name: 'Strength' }
  ok(F.stepBlocker('details', form) === 'Name your column to continue', 'a form needs a named column')
  const rating = { ...F.pickKind(EMPTY_DRAFT, 'rating'), name: 'Mood' }
  ok(F.stepBlocker('details', { ...rating, config: { rating: { min: 5, max: 1 } } }).startsWith('Make the top'), 'a rating range upside down')
  const auto = { ...F.pickKind(EMPTY_DRAFT, 'auto'), name: 'Posts' }
  ok(F.stepBlocker('details', auto) === 'Pick where it counts from to continue', 'auto needs a source')
  ok(F.stepBlocker('details', { ...auto, connection: { ...auto.connection, collection: 'posts' } }).startsWith('Name the records'), 'and a real NSID')
  ok(F.stepBlocker('details', { ...auto, connection: { ...auto.connection, collection: 'app.bsky.feed.post' } }) === '', 'a source is enough')
  ok(F.reachableStep('goal', EMPTY_DRAFT) === 'kind', 'a cold link to the goal step starts at the beginning')
  ok(F.reachableStep('goal', amount) === 'details', 'or at the first step still blocked')
  ok(F.reachableStep('who', { ...amount, name: 'Run' }) === 'who', 'a ready draft opens where asked')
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
  ok(F.goalLineFor({ type: 'reach', basis: 'count', targetValue: 10 }, { substrate: 'list' }) === '10 entries in all', 'a list counts entries')
  ok(F.goalLineFor({ type: 'limit', targetValue: 0, cadence: { frequency: 'daily' } }, { substrate: 'number', inputMethod: 'toggle' }) === 'Not once a day', 'a cap of 0 reads as not once')
  ok(F.goalLineFor({ type: 'reach', aggregation: 'sum', targetValue: 18000, period: 'week' }, { substrate: 'time' }) === '5h a week, in total', 'time')
  const ds = { substrate: 'dataset', fields: [{ key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 }] }
  ok(F.goalLineFor({ type: 'reach', basis: 'field', key: 'weight', aggregation: 'latest', targetValue: 1000 }, ds) === '100 kg, the latest one', 'a dataset field reads its own unit and decimals')
  ok(F.goalLineFor(null, run) === '', 'no goal')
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
})

group('the preview', () => {
  const d = { ...F.pickKind(EMPTY_DRAFT, 'amount'), name: 'Run', color: 'brick', prompt: 'How far did you run?', config: { unit: 'km', scale: 1, presets: [{ id: 'a', value: '5', op: 'set' }, { id: 'b', value: '10', op: 'set' }] } }
  const m = F.previewModel(d)
  ok(m.question === 'How far did you run?', 'the typed question')
  ok(m.card.kind === 'amount' && m.card.value === '0.0' && m.card.unit === 'km', 'DD4 "0.0 km"')
  ok(same(m.card.picks, ['5 km', '10 km']), 'the quick picks')
  const named = F.previewModel({ ...d, config: { ...d.config, presets: [{ ...d.config.presets[0], label: 'Short loop' }, d.config.presets[1]] } })
  ok(same(named.card.picks, ['Short loop', '10 km']), 'a named pick reads its name, as the real card does')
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
    uri: 'at://did:plc:me/to.atpota.tracker.number/run',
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

  const mood = { substrate: 'number', uri: 'at://x/y/m', value: { name: 'Mood', inputMethod: 'rating', scale: 0, rating: { min: 1, max: 5 } } }
  const md = F.draftFromTracker(mood)
  const ratingPatch = F.settingsPatch(md, { ...md, config: { ...md.config, rating: { min: 0, max: 10, labels: ['Awful'] } } }, mood, F.locksFor(mood, 4))
  ok(ratingPatch.rating.min === 1 && ratingPatch.rating.max === 5 && ratingPatch.rating.labels[0] === 'Awful', 'a rating\'s range is fixed, its names are not')

  const strength = {
    substrate: 'dataset',
    uri: 'at://x/to.atpota.tracker.dataset/s',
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

  const proj = { substrate: 'project', uri: 'at://x/to.atpota.tracker.project/p', value: { name: 'Reno', milestones: [{ id: 'a', title: 'Plan', done: true, order: 0 }], targetDate: '2026-12-01T00:00:00.000Z' } }
  const pd = F.draftFromTracker(proj)
  ok(pd.config.targetDate === '2026-12-01', 'a project\'s due date as a day')
  ok(!('milestones' in F.settingsPatch(pd, { ...pd, name: 'Kitchen' }, proj)), 'steps are saved by their own actions, never rewritten (done stays done)')

  const game = { substrate: 'game', uri: 'at://x/to.atpota.tracker.game/g', value: { name: 'Darts', inputMethod: 'scorecard', format: 'versus', roundFields: [{ key: 'score', label: 'Score', type: 'number', scale: 0 }] } }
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
  const d = { ...EMPTY_DRAFT, substrate: 'dataset', inputMethod: 'form', name: 'Strength', config: { fields: rows, rollups: totals } }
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
  ok(same(F.removedParts(stored, d), { columns: [], totals: [] }), 'nothing removed')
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
  const folders = [{ uri: 'at://me/to.atpota.tracker.folder/a', value: { name: 'Body' } }, { uri: 'at://me/space/to.atpota.tracker.group/x/me/to.atpota.tracker.folder/d', space: 'at://me/space/to.atpota.tracker.group/x', value: { name: 'Crew' } }]
  ok(same(F.folderChoices(folders, {}).map((f) => f.value.name), ['Body']), 'a group descriptor is never a folder choice')
  ok(F.folderChoices(folders, { inSpace: true }).length === 0, 'a space tracker has no folders')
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
const numEntry = (k, value) => ({ uri: `at://me/to.atpota.tracker.entry/e${k}`, value: { date: daysAgo(k), value, trackerKind: 'number' } })
const water = (goal, extra = {}) => ({
  uri: 'at://me/to.atpota.tracker.number/water',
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
  const sp = { ...stored, space: 'at://me/space/to.atpota.tracker.personal/self' }
  ok(F.previewTracker(sp, { ...draft, visibility: 'public' }, {}).value.visibility === undefined, 'a space tracker keeps its space')
  // A workout with rows reads its last session, not "No rows yet".
  const strength = {
    uri: 'at://me/to.atpota.tracker.dataset/s',
    substrate: 'dataset',
    value: { name: 'Strength', fields: [{ key: 'exercise', label: 'Exercise', type: 'text' }, { key: 'sets', label: 'Sets', type: 'number' }] },
  }
  const rows = [{ uri: 'at://me/to.atpota.tracker.entry/r1', value: { date: daysAgo(0), trackerKind: 'dataset', createdAt: new Date().toISOString(), fields: [{ key: 'exercise', text: 'Squat' }, { key: 'sets', value: 5 }] } }]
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
  const artists = F.autoPreviewTile({ ...facts, today: 3 }, { connection: { collection: 'fm.teal.alpha.feed.play', metric: 'distinct', field: 'artistName' }, unit: 'artists', importPast: true })
  ok(artists.unit === 'artists' && /^Today\. 11 artists/.test(artists.note), `a distinct count in its unit: ${artists.unit} ${artists.note}`)
  ok(F.autoPreviewTile(null) === null && F.autoPreviewTile({ ...facts, records: 0 }) === null && F.autoPreviewTile({ ...facts, days: 0 }) === null, 'nothing to draw: the tile says it fills in once made')
  ok([withPast.note, fromToday.note, withPast.subtitle].every((w) => !w.includes('—')), 'no em dashes')
})

group('settings: a stored change read again keeps the column rows (P6.18)', () => {
  const strength = {
    substrate: 'dataset',
    uri: 'at://x/to.atpota.tracker.dataset/s',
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
  const game = { substrate: 'game', uri: 'at://x/to.atpota.tracker.game/g', value: { name: 'Darts', inputMethod: 'scorecard', format: 'versus', roundFields: [{ key: 'score', label: 'Score', type: 'number', scale: 0 }] } }
  const gShown = F.draftFromTracker(game)
  const gNext = F.keepRowIds(gShown, F.draftFromTracker({ ...game, value: { ...game.value, name: 'Darts night' } }))
  ok(gNext.config.roundFields[0].id === gShown.config.roundFields[0].id && gNext.name === 'Darts night', 'a game\'s round columns too, when another field changed')
  const run = { substrate: 'number', uri: 'at://x/to.atpota.tracker.number/r', value: { name: 'Run', inputMethod: 'value', scale: 1, unit: 'km' } }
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
  uri: `at://${ME}/to.atpota.tracker.number/run`,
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
      uri: `at://${ME}/to.atpota.tracker.dataset/s`,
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

    const free = { substrate: 'number', uri: `at://${ME}/to.atpota.tracker.number/f`, value: { name: 'Run', inputMethod: 'value', unit: 'km', scale: 1, presets: [{ id: 'a', value: 50, op: 'set' }] } }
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
      uri: `at://${ME}/to.atpota.tracker.dataset/s`,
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

console.log(`\n${checks - failures} of ${checks} checks passed`)
if (failures) process.exit(1)
