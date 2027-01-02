#!/usr/bin/env node
/**
 * check-coffee — Coffee kept in Arabica (D-82, P56): which trackers are
 * Coffee, and how they read (a count by the day, never by the year); the
 * records joined and the page's rows in words (utils/coffee.js); the brew,
 * beans and gear sheets' drafts, what stops a save, and every write
 * (utils/coffeeEdit.js), each held to Arabica's own fields and limits, a field
 * nobody changed left exactly as it was stored; those writes sent by
 * services/libraryService.js; and that the app's first file never carries how
 * one is written.
 *
 *   node scripts/check-coffee.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'America/Los_Angeles'

import { readFileSync } from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import * as C from '../src/utils/coffee.js'
import * as E from '../src/utils/coffeeEdit.js'
import * as L from '../src/utils/library.js'
import { deriveEntries } from '../src/utils/connection.js'
import { runOps } from '../src/services/libraryService.js'
import { oneTapFor } from '../src/utils/oneTap.js'
import { heroModel } from '../src/utils/trackerPage.js'
import { rowReading } from '../src/utils/boardTiles.js'
import { createBlocker, kindOf, pickKind } from '../src/utils/trackerForm.js'
import { buildFields } from '../src/utils/trackerDraft.js'
import { staysLines } from '../src/utils/accountDeletion.js'
import { setUnitsViewer } from '../src/utils/units.js'

let failures = 0
let checks = 0
function ok(cond, what) {
  checks++
  if (!cond) {
    failures++
    console.error(`    ✗ ${what}`)
  }
}
const eq = (got, want, what) => {
  // A time's own narrow space, as a plain one.
  const [a, b] = [got, want].map((x) => JSON.stringify(x)?.replace(/[\u00a0\u202f]/g, ' '))
  ok(a === b, `${what}\n        got  ${a}\n        want ${b}`)
}
async function group(name, fn) {
  const before = failures
  try {
    await fn()
  } catch (e) {
    failures++
    console.error(`    ✗ ${name} threw: ${e.stack || e}`)
  }
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
}

const ROOT = path.dirname(path.dirname(fileURLToPath(import.meta.url)))
setUnitsViewer({ system: 'metric' })
const A = L.ARABICA
const DID = 'did:plc:me'
const NOW = new Date(2026, 11, 17, 18, 30) // Thursday 17 December 2026, 6:30 PM in LA
const TID = /^[234567abcdefghij][234567abcdefghijklmnopqrstuvwxyz]{12}$/
const at = (daysAgo, h = 8, m = 15) => new Date(2026, 11, 17 - daysAgo, h, m).toISOString()
const rec = (collection, rkey, value) => ({ uri: `at://${DID}/${collection}/${rkey}`, cid: `cid-${rkey}`, value: { $type: collection, ...value } })
const clone = (x) => JSON.parse(JSON.stringify(x))

// ---- Arabica's fields ----------------------------------------------------------
// What social.arabica.alpha.* takes, field by field, as its lexicons had it on
// 2027-01-02: [type, most bytes or the largest number], `ref:<name>` the
// record it points at.
const SHAPES = {
  brew: {
    required: ['beanRef', 'createdAt'],
    fields: {
      beanRef: ['ref:bean'],
      brewerRef: ['ref:brewer'],
      grinderRef: ['ref:grinder'],
      recipeRef: ['ref:recipe'],
      coffeeAmount: ['integer'],
      waterAmount: ['integer'],
      temperature: ['integer', 2120],
      timeSeconds: ['integer'],
      grindSize: ['string', 50],
      method: ['string', 100],
      tastingNotes: ['string', 2000],
      rating: ['integer', 10, 1],
      pours: ['list', { waterAmount: ['integer'], timeSeconds: ['integer'] }, ['waterAmount', 'timeSeconds']],
      espressoParams: ['object', { yieldWeight: ['integer'], pressure: ['integer'], preInfusionSeconds: ['integer'] }],
      pouroverParams: ['object', { bloomWater: ['integer'], bloomSeconds: ['integer'], drawdownSeconds: ['integer'], bypassWater: ['integer'], filter: ['string', 100] }],
      createdAt: ['date'],
    },
  },
  bean: {
    required: ['name', 'createdAt'],
    fields: { name: ['string', 200], origin: ['string', 200], variety: ['string', 200], roastLevel: ['string', 100], roastDate: ['string', 10], process: ['string', 100], description: ['string', 5000], notes: ['string', 2000], link: ['uri', 500], roasterRef: ['ref:roaster'], rating: ['integer', 10, 1], closed: ['boolean'], createdAt: ['date'], sourceRef: ['uri'] },
  },
  roaster: { required: ['name', 'createdAt'], fields: { name: ['string', 200], location: ['string', 200], website: ['uri', 500], createdAt: ['date'], sourceRef: ['uri'] } },
  brewer: { required: ['name', 'createdAt'], fields: { name: ['string', 200], brewerType: ['string', 100], description: ['string', 1000], link: ['uri', 500], createdAt: ['date'], sourceRef: ['uri'] } },
  grinder: { required: ['name', 'createdAt'], fields: { name: ['string', 200], grinderType: ['string', 20], burrType: ['string', 20], notes: ['string', 1000], link: ['uri', 500], createdAt: ['date'], sourceRef: ['uri'] } },
}
const KINDS = ['pourover', 'espresso', 'immersion', 'mokapot', 'coldbrew', 'cupping', 'other']
const bytes = (s) => new TextEncoder().encode(s).length

function faults(v, fields, required = [], where = '') {
  const out = []
  for (const k of required) if (v[k] == null || v[k] === '') out.push(`${where}${k} is required`)
  for (const [k, x] of Object.entries(v)) {
    if (k === '$type') continue
    const [type, a, b] = fields[k] || []
    const name = `${where}${k}`
    if (!type) out.push(`${name} is not a field of Arabica's`)
    else if (type === 'integer' && !(Number.isInteger(x) && x >= (b ?? 0) && x <= (a ?? Number.MAX_SAFE_INTEGER))) out.push(`${name} is ${x}`)
    else if (type === 'string' && !(typeof x === 'string' && bytes(x) <= a)) out.push(`${name} is no string of ${a} bytes`)
    else if (type === 'uri' && !(/^(https?|at):/.test(x) && bytes(x) <= (a ?? 8192))) out.push(`${name} is no address`)
    else if (type === 'date' && Number.isNaN(Date.parse(x))) out.push(`${name} is no date`)
    else if (type === 'boolean' && typeof x !== 'boolean') out.push(`${name} is no yes or no`)
    else if (type.startsWith('ref:') && !String(x).startsWith(`at://${DID}/social.arabica.alpha.${type.slice(4)}/`)) out.push(`${name} points at ${x}`)
    else if (type === 'object') out.push(...faults(x, a, [], `${name}.`))
    else if (type === 'list') x.forEach((y, i) => out.push(...faults(y, a, b, `${name}[${i}].`)))
  }
  return out
}
/** Every write of a plan, held to Arabica's fields. */
function plan(ops, what) {
  ok(Array.isArray(ops) && ops.length > 0, `${what}: a plan is a list of writes`)
  for (const o of ops) {
    const shape = SHAPES[String(o.collection).split('.').pop()]
    ok(shape && TID.test(o.rkey), `${what}: ${o.collection} at ${o.rkey}`)
    if (o.op === 'delete') continue
    eq(faults(o.record, shape.fields, shape.required), [], `${what}: the ${o.collection.split('.').pop()}`)
    ok(o.record.$type === o.collection, `${what}: its type`)
  }
  return ops
}

// ---- the shelf -----------------------------------------------------------------
const roaster = rec(A.roaster, '3roaster22222', { name: 'Onyx', createdAt: at(90) })
const light = rec(A.bean, '3beanlight222', { name: 'Chelbesa', roasterRef: roaster.uri, origin: 'Ethiopia', roastLevel: 'Light', roastDate: '2026-12-05', closed: false, createdAt: at(10) })
const dark = rec(A.bean, '3beandark2222', { name: 'House', roastDate: '2026-12-01', createdAt: at(14) })
const done = rec(A.bean, '3beandone2222', { origin: 'Kenya', closed: true, rating: 7, createdAt: at(80) })
const v60 = rec(A.brewer, '3brewerv22222', { name: 'V60', brewerType: 'Pour-Over', createdAt: at(90) })
const gaggia = rec(A.brewer, '3brewergag222', { name: 'Gaggia', brewerType: 'espresso', createdAt: at(90) })
const ode = rec(A.grinder, '3grinderode22', { name: 'Ode', createdAt: at(90) })
const recipe = rec(A.recipe, '3recipev22222', { name: 'One cup', brewerRef: v60.uri, coffeeAmount: 152, waterAmount: 2500, pours: [{ waterAmount: 50, timeSeconds: 0 }, { waterAmount: 200, timeSeconds: 45 }], createdAt: at(90) })
const morning = rec(A.brew, '3brewmorning2', {
  beanRef: light.uri, brewerRef: v60.uri, grinderRef: ode.uri, recipeRef: recipe.uri, grindSize: '4.5', coffeeAmount: 15, waterAmount: 250, temperature: 2050, timeSeconds: 210,
  pours: [{ waterAmount: 50, timeSeconds: 0, note: 'kept' }, { waterAmount: 200, timeSeconds: 45 }], pouroverParams: { bloomWater: 50, bloomSeconds: 45, drawdownSeconds: 40 }, tastingNotes: 'Peach', rating: 9, somethingNew: { a: 1 }, createdAt: at(0),
})
const shot = rec(A.brew, '3brewshot2222', { beanRef: dark.uri, brewerRef: gaggia.uri, grinderRef: ode.uri, grindSize: '1.2', coffeeAmount: 18, timeSeconds: 28, espressoParams: { yieldWeight: 365, pressure: 90 }, createdAt: at(1, 16, 2) })
const old = rec(A.brew, '3brewold22222', { beanRef: `at://${DID}/${A.bean}/3gone22222222`, method: 'Chemex', waterAmount: 500, timeSeconds: 43200, createdAt: at(400) })
const records = { [A.brew]: [shot, old, morning], [A.bean]: [done, dark, light], [A.roaster]: [roaster], [A.brewer]: [gaggia, v60], [A.grinder]: [ode], [A.recipe]: [recipe] }
const book = C.coffeeBook(records)
const none = C.coffeeBook({})

await group('which trackers are Coffee', () => {
  const coffee = { uri: 'x', substrate: 'number', value: { name: 'Coffee', inputMethod: 'value', unit: 'brews', connection: { ...L.libraryConnection('coffee'), connectedAt: at(30) } } }
  eq([L.libraryOf(coffee), L.yearlyLibraryOf(coffee)], ['coffee', null], 'by its connection; never read by the year')
  const some = clone(coffee)
  some.value.connection.filters = [{ path: 'brewerRef', op: 'eq', equals: v60.uri }]
  ok(L.libraryOf(some) === null, 'one that counts only some of the brews is an ordinary connected tracker')
  for (const k of ['books', 'films']) ok(L.libraryOfConnection(L.libraryConnection(k)) === k && L.yearlyLibraryOf({ substrate: 'number', value: { connection: L.libraryConnection(k) } }) === k, `${k}: still itself, by the year`)
  const draft = pickKind(null, 'coffee')
  eq([kindOf(draft), buildFields(draft).name, buildFields(draft).unit], ['coffee', 'Coffee', 'brews'], 'New tracker’s Coffee')
  eq(createBlocker({ ...draft, space: 'at:space/did:plc:me/app.ethogram.personal/self' }), 'Coffee can’t go in a private space', 'never in a private space: the brews are public in Arabica')
  eq(L.libraryOf(buildFields(draft).connection ? { substrate: 'number', value: buildFields(draft) } : null), 'coffee', 'what it makes is a Coffee tracker')
  eq(oneTapFor(coffee, [], { now: NOW }).label, 'Log', 'its row’s button')
  const entries = deriveEntries([morning.value, shot.value, old.value], coffee.value.connection, 0).map((e) => ({ rkey: e.rkey, value: e.value }))
  eq(entries.map((e) => [e.value.date, e.value.value]).sort(), [['2025-11-12', 1], ['2026-12-16', 1], ['2026-12-17', 1]], 'a brew counts on the day it was made')
  const head = heroModel(coffee, entries, { now: NOW })
  ok(!/year/i.test(JSON.stringify(head)) && /week/.test(JSON.stringify(head)), 'its head reads the day and the week')
  ok(!/automatic/.test(JSON.stringify(rowReading(coffee, entries, { now: NOW }))), 'its row never says automatic')
  eq(staysLines({ library: false, coffee: true, paid: false }).filter((l) => /Arabica/.test(l)).length, 1, 'Delete account says what stays there')
  ok(!staysLines({ library: true, coffee: false, paid: false }).some((l) => /Arabica/.test(l)), 'and only to someone who has a Coffee tracker')
  eq(Object.values(A).sort(), [...L.LIBRARIES.coffee.collections].sort(), 'every collection of it is read')
})

await group('the records joined, and the page’s rows', () => {
  eq(book.brews.map((r) => r.uri), [morning.uri, shot.uri, old.uri], 'the brews, newest first')
  eq([book.uses.get(ode.uri), book.uses.get(light.uri), book.uses.get(done.uri)], [2, 1, undefined], 'how many brews name each')
  ok(book.lastWith.get(ode.uri) === morning, 'and the newest that does')
  const rows = C.brewRows(book, NOW)
  eq(rows.map((r) => [r.title, r.line, r.when, r.stars]), [
    ['Chelbesa', 'V60 · 15 g to 250 g · 3:30', 'Today, 8:15 AM', 9],
    ['House', 'Gaggia · 18 g to 36.5 g · 0:28', 'Yesterday, 4:02 PM', null],
    ['Beans that were deleted', `Chemex · 500 g water · ${C.brewTimeWords(43200)}`, rows[2].when, null],
  ], 'a brew by its beans, how it was made, and when')
  ok(/2025/.test(rows[2].when), 'an old one says its year')
  const beans = C.beanRows(book, NOW)
  eq(beans.open.map((r) => [r.title, r.about, r.line]), [['Chelbesa', 'Onyx · Ethiopia · Light', 'Roasted 12 days ago · 1 brew'], ['House', '', 'Roasted 16 days ago · 1 brew']], 'the open bags, last brewed first')
  eq(beans.finished.map((r) => [r.title, r.about, r.line, r.stars]), [['Kenya', '', 'Not brewed yet', 7]], 'a finished one, by its origin where it has no name')
  eq(C.gearRows(book).map((r) => [r.title, r.line]), [['Gaggia', 'Espresso · 1 brew'], ['V60', 'Pour-over · 1 brew'], ['Ode', 'Grinder · 2 brews']], 'brewers, then grinders')
  eq([C.brewRows(none, NOW), C.beanRows(none, NOW), C.gearRows(none)], [[], { open: [], finished: [] }, []], 'nothing kept yet')
  const odd = C.coffeeBook({ [A.brew]: [rec(A.brew, '3odd222222222', { beanRef: 5, coffeeAmount: '15', rating: 40, pours: 'x' }), { uri: null }, null], [A.bean]: [rec(A.bean, '3odd222222223', {})] })
  ok(C.brewRows(odd, NOW).length === 1 && C.beanRows(odd, NOW).open[0].title === 'Beans with no name', 'a record nobody should have written doesn’t break the page')
})

await group('ways of brewing', () => {
  eq(C.BREWER_KINDS.map((k) => k.id).sort(), [...KINDS].sort(), 'Arabica’s kinds')
  eq(['Pour-Over', 'espresso_machine', 'French Press', 'moka pot', 'Cold Brew', 'Steampunk', ''].map((t) => C.kindOfBrewer({ brewerType: t })), ['pourover', 'espresso', 'immersion', 'mokapot', 'coldbrew', 'other', ''], 'what a record says, as Arabica reads it')
  eq(['Hario V60 02', 'AeroPress Go', 'Bialetti', 'Gaggia Classic', 'My mug'].map(E.kindFromName), ['pourover', 'immersion', 'mokapot', 'espresso', ''], 'what a name says')
  const shown = (kind) => Object.entries(E.brewLayout(kind)).filter(([, v]) => v === true).map(([k]) => k).sort()
  eq([shown('espresso'), shown('pourover'), shown('mokapot'), shown('')], [['espresso', 'time', 'yield'], ['pourover', 'time', 'water'], ['water'], ['time', 'water']], 'the fields of each')
})

await group('a new brew starts from the last', () => {
  const f = E.newBrewForm(book, { now: NOW })
  eq([f.bean, f.brewer, f.grinder, f.recipe, f.grind, f.coffee, f.water, f.temperature], [light.uri, v60.uri, ode.uri, recipe.uri, '4.5', '15', '250', '96.1'], 'its beans, gear and setup')
  eq([f.time, f.stars, f.notes, f.day, f.clock], ['', null, '', '2026-12-17', '18:30'], 'never how it came out; now')
  eq(E.brewProblem(book, f, { now: NOW }), '', 'ready to save as it is')
  const g = E.pickBean(book, f, dark.uri)
  eq([g.brewer, g.grind, g.coffee, g.recipe, g.pours.length], [gaggia.uri, '1.2', '18', '', 0], 'another bag goes on from its own last brew')
  const typed = E.pickBean(book, E.setBrew(E.setBrew(f, 'coffee', '17'), 'brewer', v60.uri), dark.uri)
  eq([typed.coffee, typed.brewer], ['17', v60.uri], 'never over what was typed or picked')
  eq(E.pickBean(book, f, dark.uri, { fill: false }), { ...f, bean: dark.uri }, 'an edit changes the bag alone')
  const other = E.pickBrewer(book, f, E.ADD_NEW)
  eq([other.grinder, other.coffee, other.grind], [ode.uri, '', ''], 'a brewer never used starts empty, but for the grinder')
  const r = E.pickRecipe(book, { ...f, coffee: '', recipe: '', pours: [] }, recipe.uri)
  eq([r.coffee, r.water, r.pours.map((p) => p.time)], ['15', '250', ['0:00', '0:45']], 'a recipe, its tenths as whole grams')
  eq(E.pickRecipe(book, r, '').pours, [], 'none takes away the pours it brought')
  eq(E.pickBrewer(book, r, gaggia.uri).coffee, '15', 'and another brewer keeps its dose')
  const first = E.newBrewForm(none, { now: NOW })
  eq([first.bean, first.brewer], [E.ADD_NEW, E.ADD_NEW], 'with nothing kept it asks for both')
  eq(E.newBrewForm(C.coffeeBook({ ...records, [A.bean]: [{ ...light, value: { ...light.value, closed: true } }, dark] }), { now: NOW }).bean, dark.uri, 'a finished bag isn’t started from: the one left open is')
  eq(E.brewFields(book, f, null).timeLabel, 'Brew time', 'a pour-over’s time')
  eq([E.detailsWords(f, E.brewFields(book, f, null)), E.detailsWords(g, E.brewFields(book, g, null))], ['50 g bloom · 2 pours', '9 bar'], 'what is folded away is said')
  eq(E.ratioWords(f, E.brewFields(book, f, null)), 'Ratio 1:16.7', 'the ratio')
})

await group('what was typed', () => {
  eq(['28', '210', '3:30', '0:28', '1:02:05', '12h', '4 min', '3.5', '0', 'x', ''].map(E.parseBrewTime), [28, 210, 210, 28, 3725, 43200, 240, null, null, null, null], 'a time')
  eq(['28', '210', '3:30'].map(E.timeHint), ['28 seconds', 'That’s 3:30', ''], 'bare digits say what they read as')
  const f = E.newBrewForm(book, { now: NOW })
  const say = (patch) => E.brewProblem(book, { ...f, ...patch }, { now: NOW })
  eq([
    say({ bean: '' }), say({ bean: E.ADD_NEW }), say({ coffee: '15.5' }), say({ water: 'lots' }), say({ coffee: '5000' }), say({ time: '3.5' }), say({ temperature: '150' }), say({ grind: 'x'.repeat(51) }),
    say({ notes: 'é'.repeat(1001) }), say({ pours: [{ water: '', time: '' }] }), say({ clock: '' }), say({ clock: '18:45' }),
  ], [
    'Pick the beans first.', 'Name the beans first.', 'Arabica keeps coffee in whole grams.', 'Write the water in grams, such as 250.', 'That’s more coffee than Arabica takes.', 'Write a time as minutes and seconds, such as 3:30.',
    'Write the temperature in °C, up to 100.', 'That grind setting is too long for Arabica.', 'Those notes are too long for Arabica. Shorten them a little.', 'Write each pour’s water in whole grams, or remove it.', 'Say when you brewed it.', 'That time hasn’t come yet.',
  ], 'what stops a save')
  ok(say({ coffee: '', water: '', temperature: '', grind: '' }) === '', 'only the beans are needed')
  eq(E.brewProblem(book, { ...f, temperature: '205' }, { now: NOW, system: 'imperial' }), '', 'Fahrenheit for whoever reads it')
})

await group('saving a brew', () => {
  const f = { ...E.newBrewForm(book, { now: NOW }), time: '210', stars: 8 }
  const [op, ...more] = plan(E.planBrewSave(book, null, f, { did: DID, now: NOW }), 'a new brew')
  eq([op.op, op.collection, more.length, op.record.timeSeconds, op.record.temperature, op.record.rating, op.record.createdAt], ['create', A.brew, 0, 210, 961, 8, NOW.toISOString()], 'one record, in Arabica’s units')
  eq(op.record.pours, [{ waterAmount: 50, timeSeconds: 0 }, { waterAmount: 200, timeSeconds: 45 }], 'its pours')
  const made = plan(E.planBrewSave(none, null, { ...E.newBrewForm(none, { now: NOW }), beanName: ' Kiandu ', roasterName: 'Square Mile', brewerName: 'Kalita Wave', grinder: E.ADD_NEW, grinderName: 'Comandante' }, { did: DID, now: NOW }), 'the first brew of all')
  eq(made.map((o) => o.collection), [A.roaster, A.bean, A.brewer, A.grinder, A.brew], 'what is new, each before what names it')
  const addr = (o) => `at://${DID}/${o.collection}/${o.rkey}`
  eq([made[1].record.roasterRef, made[4].record.beanRef, made[4].record.brewerRef, made[4].record.grinderRef], [made[0], made[1], made[2], made[3]].map(addr), 'and named by it')
  eq([made[1].record.name, made[2].record.brewerType], ['Kiandu', 'pourover'], 'a name trimmed, a kind read from the brewer’s')
  const same = E.planBrewSave(book, null, { ...f, bean: E.ADD_NEW, beanName: 'chelbesa', roasterName: 'ONYX', brewer: E.ADD_NEW, brewerName: 'v60' }, { did: DID, now: NOW })
  eq([same.length, same[0].record.beanRef, same[0].record.brewerRef], [1, light.uri, v60.uri], 'one you already have, under the same name, is that one')
  const espresso = plan(E.planBrewSave(book, null, { ...E.pickBean(book, E.newBrewForm(book, { now: NOW }), dark.uri), yield: '36.5' }, { did: DID, now: NOW }), 'an espresso')[0].record
  eq([espresso.waterAmount, espresso.pours, espresso.pouroverParams, espresso.espressoParams], [undefined, undefined, undefined, { yieldWeight: 365, pressure: 90 }], 'its yield, and no water, bloom or pours left from the pour-over before it')
})

await group('editing a brew', () => {
  const held = E.brewForm(morning)
  eq([held.temperature, held.time, held.day, held.clock], ['96.1', '3:30', '2026-12-17', '08:15'], 'a brew logged in Fahrenheit, read in Celsius')
  const untouched = E.planBrewSave(book, morning, held, { did: DID, now: NOW })
  eq([untouched[0].op, untouched[0].swap, untouched[0].record], ['put', morning.cid, morning.value], 'saved as it was, nothing in it moves')
  const [op] = E.planBrewSave(book, morning, E.setBrew(held, 'notes', 'Peach, all the way.'), { did: DID, now: NOW })
  eq(op.record, { ...morning.value, tastingNotes: 'Peach, all the way.' }, 'its notes alone: the 205°F, the drawdown and a field this app doesn’t know all stay')
  const [pour] = E.planBrewSave(book, morning, E.setBrew(held, 'pours', [{ water: '60', time: '0:00' }, held.pours[1]]), { did: DID, now: NOW })
  eq(pour.record.pours, [{ waterAmount: 60, timeSeconds: 0, note: 'kept' }, { waterAmount: 200, timeSeconds: 45 }], 'a pour changed, the rest of it kept')
  const [bare] = E.planBrewSave(book, morning, { ...held, coffee: '', grind: '', stars: null, notes: '', bloomWater: '', bloomTime: '' }, { did: DID, now: NOW })
  eq(['coffeeAmount', 'grindSize', 'rating', 'tastingNotes'].filter((k) => k in bare.record), [], 'emptied fields go')
  eq(bare.record.pouroverParams, { drawdownSeconds: 40 }, 'but not what the sheet never showed')
  const [moved] = E.planBrewSave(book, morning, { ...held, day: '2026-12-16' }, { did: DID, now: NOW })
  eq(C.brewedWords(moved.record.createdAt, NOW), 'Yesterday, 8:15 AM', 'another day, the same time')
  const odd = rec(A.brew, '3odd222222224', { beanRef: light.uri, coffeeAmount: 5000, grindSize: 'x'.repeat(50), temperature: 2120, createdAt: at(2) })
  eq(E.brewProblem(book, { ...E.brewForm(odd), notes: 'x' }, { now: NOW, held: E.brewForm(odd) }), '', 'what Arabica let in and nobody changed never stops a save')
  const gone = E.brewForm(old)
  ok(E.beanOptions(book, gone.bean)[0].label === 'Beans that were deleted' && E.brewProblem(book, gone, { now: NOW, held: gone }) === '', 'a brew of a bag since deleted can still be edited')
  plan(E.planBrewSave(book, shot, { ...E.brewForm(shot), yield: '', pressure: '' }, { did: DID, now: NOW }), 'an espresso with its figures taken out')
})

await group('beans and gear', () => {
  const held = E.beanForm(book, light)
  eq([held.roaster, held.roastDate, held.closed], ['Onyx', '2026-12-05', false], 'a bag, its roaster by name')
  eq(E.planBeanSave(book, light, held, { did: DID, now: NOW })[0].record, light.value, 'saved as it was')
  const closed = plan(E.planBeanSave(book, light, { ...held, closed: true }, { did: DID, now: NOW }), 'a bag finished')
  eq([closed.length, closed[0].swap, closed[0].record], [1, light.cid, { ...light.value, closed: true }], 'one put, over the version it was read at')
  const moved = plan(E.planBeanSave(book, dark, { ...E.beanForm(book, dark), roaster: 'Assembly', link: 'onyx.com/x', stars: 9 }, { did: DID, now: NOW }), 'a new roaster')
  eq([moved.map((o) => o.op), moved[1].record.roasterRef, moved[1].record.link, moved[1].record.rating], [['create', 'put'], `at://${DID}/${A.roaster}/${moved[0].rkey}`, 'https://onyx.com/x', 9], 'made first, then named')
  ok(!('roasterRef' in E.planBeanSave(book, light, { ...held, roaster: '' }, { did: DID, now: NOW })[0].record), 'a roaster taken off')
  const fresh = plan(E.planBeanSave(book, null, { ...E.beanForm(book, null), name: 'Kiandu', roaster: 'onyx' }, { did: DID, now: NOW }), 'a new bag')
  eq([fresh.length, fresh[0].record.roasterRef, fresh[0].record.closed], [1, roaster.uri, false], 'from a roaster you have')
  const say = (patch) => E.beanProblem({ ...held, ...patch }, { today: '2026-12-17', held })
  eq([say({ name: ' ' }), say({ roastDate: '2026-12-18' }), say({ link: 'not a link' }), say({ link: 'javascript:alert(1)' }), say({ process: 'x'.repeat(101) }), say({})], ['Name the beans first.', 'That roast day hasn’t come yet.', 'That link doesn’t look like a web address.', 'That link doesn’t look like a web address.', 'That process is too long for Arabica.', ''], 'what stops a bag')
  const gear = { ...E.gearForm(v60, 'brewer'), notes: 'Plastic' }
  eq(plan(E.planGearSave(v60, gear, 'brewer'), 'a brewer')[0].record, { ...v60.value, description: 'Plastic' }, 'a brewer’s notes, its kind as Arabica wrote it')
  eq(plan(E.planGearSave(ode, { ...E.gearForm(ode, 'grinder'), notes: 'Loud' }, 'grinder'), 'a grinder')[0].record.notes, 'Loud', 'a grinder’s notes')
  eq([E.keptWords(book, ode.uri), E.keptWords(book, light.uri), E.keptWords(book, done.uri)], ['2 brews use it, so it can’t be deleted.', '1 brew uses it, so it can’t be deleted. Mark the bag finished instead.', ''], 'one in use stays')
  eq(E.planRemove(done), [{ op: 'delete', collection: A.bean, rkey: '3beandone2222', swap: done.cid }], 'one that isn’t goes, at the version it was read')
  eq([E.arabicaUrl(morning.uri), E.arabicaUrl(ode.uri)], [`https://alpha.arabica.social/brews/${encodeURIComponent(DID)}/3brewmorning2`, ''], 'its page on Arabica')
  eq([E.gearOf(v60.uri), E.gearOf(ode.uri), E.gearOf(light.uri), E.isBean(light.uri), E.isBean(morning.uri), E.gearOf(null)], ['brewer', 'grinder', null, true, false, null], 'which sheet an address opens')
})

await group('what is sent', async () => {
  const sent = []
  const agent = { com: { atproto: { repo: Object.fromEntries(['applyWrites', 'createRecord', 'putRecord', 'deleteRecord'].map((m) => [m, async (body) => (sent.push([m, body]), { data: { uri: 'u', cid: 'c', results: [] } })])) } } }
  const f = E.newBrewForm(book, { now: NOW })
  const added = await runOps(agent, DID, E.planBrewSave(book, null, { ...f, bean: E.ADD_NEW, beanName: 'New' }, { did: DID, now: NOW }))
  eq([added.ok, sent.map(([m]) => m), sent[0][1].writes.length], [true, ['applyWrites'], 2], 'a new bag and its brew in one commit, so neither is left alone')
  sent.length = 0
  await runOps(agent, DID, E.planBrewSave(book, morning, E.setBrew(E.brewForm(morning), 'notes', 'x'), { did: DID, now: NOW }))
  eq([sent[0][0], sent[0][1].swapRecord], ['putRecord', morning.cid], 'an edit over the version it was read at')
})

await group('where the code is loaded', () => {
  const read = (rel) => readFileSync(path.join(ROOT, rel), 'utf8')
  const imports = (rel) => [...read(rel).matchAll(/from '([^']+)'/g)].map((m) => m[1])
  for (const f of ['src/utils/coffee.js', 'src/screens/library/CoffeeParts.jsx']) ok(!imports(f).some((m) => /coffeeEdit/.test(m)), `${f}: the page reads coffee without what writes it`)
  for (const f of ['src/utils/library.js', 'src/utils/trackerPage.js', 'src/utils/oneTap.js', 'src/state/libraryStore.js', 'src/app/overlays.js']) ok(!imports(f).some((m) => /coffee(Edit)?\.js$/.test(m)), `${f} doesn’t bring it into the app’s first file`)
  const words = [read('src/utils/coffee.js'), read('src/utils/coffeeEdit.js'), read('src/screens/library/BrewSheet.jsx'), read('src/screens/library/BeanSheet.jsx'), read('src/screens/library/CoffeeParts.jsx')].join('')
  ok(!/—/.test(words), 'no em dash')
})

console.log(failures ? `\ncheck-coffee: ${failures} of ${checks} checks FAILED` : `\n${checks} checks passed`)
process.exit(failures ? 1 : 0)
