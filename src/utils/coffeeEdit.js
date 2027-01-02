// Writing coffee to Arabica (D-82, P56): the drafts and the words of the brew,
// beans and gear sheets, and every write they make. Pure, no React, no network;
// loaded with those sheets alone (utils/coffee.js is what the page reads by).
//
//   newBrewForm / brewForm           the brew sheet's draft, new (from your last) or from a record
//   pickBean / pickBrewer / pickRecipe   a choice in it, and what that fills in
//   brewFields(book, form, held)     which fields that way of brewing has, and their words
//   detailsWords(form, fields)       what More details holds while it is folded
//   brewProblem / planBrewSave       what stops a save, and the writes it makes, in order
//   beanForm / beanProblem / planBeanSave, gearForm / gearProblem / planGearSave
//   planRemove / keptWords           taking one away, and why a bag or gear in use can't be
//
// The rules for writing another app's records (architecture rule 16), here as
// in utils/library.js: a record is built from the one it replaces; a field
// this app doesn't know, or that nobody changed in the sheet, stays exactly as
// it was stored (so a brew logged at 205°F there is never rewritten for a
// change to its notes); a write names the version it replaces.

import { ARABICA, dayOf, isDay } from './library.js'
import { GONE_BEANS, beanRows, brewsWords, kindOfBrewer, nameOf, positive, ratingOf, roasterOf, text } from './coffee.js'
import { formatNum, pluralize, viewerLocale } from './format.js'
import { latinDigits, plainFigure, typedNumber } from './scale.js'
import { movingText, parseMoving } from './workout.js'
import { viewerSystem } from './units.js'
import { clockTime } from './timeOfDay.js'
import { generateTid } from './tid.js'

/** A choice in a sheet that makes a new bag, roaster, brewer or grinder. */
export const ADD_NEW = 'new'

/** The most bytes each written text may hold (Arabica's lexicons count bytes). */
export const COFFEE_MAX = Object.freeze({ name: 200, origin: 200, variety: 200, process: 100, grind: 50, filter: 100, brewNotes: 2000, beanNotes: 2000, gearNotes: 1000, link: 500 })
// Arabica's own limits for a brew.
const MAX_COFFEE = 1000
const MAX_WATER = 10000
const MAX_BAR = 100
/** The most pours a brew keeps here. */
export const MAX_POURS = 20

const EMPTY = Object.freeze([])
const rkeyOf = (uri) => String(uri || '').split('/').pop() || ''
const didOf = (uri) => /^at:\/\/([^/]+)\//.exec(String(uri || ''))?.[1] || ''
const atUri = (did, collection, rkey) => `at://${did}/${collection}/${rkey}`
const norm = (s) => text(s).toLowerCase().replace(/\s+/g, ' ')
const bytes = (s) => new TextEncoder().encode(String(s ?? '')).length
const kindOf = (book, brewerUri) => kindOfBrewer(book.brewers.get(brewerUri)?.value)

/* ==========================================================================
   Ways of brewing, and figures
   ========================================================================== */

const NAME_KIND = [
  [/\b(v ?60|chemex|kalita|origami|melitta|orea|kono|april|bee ?house|pour[ -]?over|dripper|moccamaster|batch brew|drip)\b/i, 'pourover'],
  [/\b(aero ?press|french ?press|caf[eé]ti[eè]re|clever|siphon|syphon|hario switch|switch|plunger)\b/i, 'immersion'],
  [/\b(moka|bialetti|stovetop)\b/i, 'mokapot'],
  [/\b(cold ?brew|cold ?drip|toddy)\b/i, 'coldbrew'],
  [/\bcupping\b/i, 'cupping'],
  [/\b(espresso|gaggia|rancilio|silvia|breville|sage|la ?marzocco|linea|flair|robot|lelit|profitec|rocket|decent|picopresso|nanopresso|dedica|delonghi)\b/i, 'espresso'],
]
/** The kind a brewer's name says it is ("V60", "AeroPress"); '' where it says nothing. */
export function kindFromName(name) {
  return NAME_KIND.find(([re]) => re.test(String(name || '')))?.[1] || ''
}

/**
 * Which fields a way of brewing has, and what its time is called: an espresso
 * is measured by what comes out (its yield), never by its water; a moka pot
 * isn't timed. Arabica draws a brew by the same rules.
 */
export function brewLayout(kind) {
  const espresso = kind === 'espresso'
  return {
    water: !espresso,
    yield: espresso,
    time: kind !== 'mokapot',
    timeLabel: espresso ? 'Shot time' : kind === 'immersion' || kind === 'coldbrew' || kind === 'cupping' ? 'Steep time' : 'Brew time',
    pourover: kind === 'pourover',
    espresso,
  }
}

// A stored temperature in Celsius: tenths, and past any water's Celsius it was
// written in Fahrenheit (Arabica keeps whichever was typed).
const celsiusOf = (stored) => {
  if (!positive(stored)) return null
  const n = stored / 10
  return stored > 1000 ? ((n - 32) * 5) / 9 : n
}
const inSystem = (c, system) => (system === 'imperial' ? (c * 9) / 5 + 32 : c)
/** '°C' or '°F', as the reader has units. */
export const temperatureUnit = (system = viewerSystem()) => (system === 'imperial' ? '°F' : '°C')
// A whole degree in Fahrenheit, a tenth in Celsius where there is one.
const temperatureFigure = (stored, system) => {
  const c = celsiusOf(stored)
  return c == null ? '' : plainFigure(inSystem(c, system), system === 'imperial' ? 0 : 1)
}

// A figure as typed, NaN where it is none.
const numberTyped = (typed) => typedNumber(typed, { locale: viewerLocale(), places: 1 })

/** "Ratio 1:16.7": a draft's water, or an espresso's yield, to its coffee; '' without both. */
export function ratioWords(form, fields) {
  const a = numberTyped(form.coffee)
  const b = numberTyped(fields.yield ? form.yield : form.water)
  return a > 0 && b > 0 ? `Ratio 1:${formatNum(Math.round((b / a) * 10) / 10)}` : ''
}

/* ==========================================================================
   Choices in the sheets
   ========================================================================== */

/** The bags a brew can be made with: open ones, last brewed first, then finished ones, said to be, then Add a bag. `held` is the one a record names, which is offered though it is gone. */
export function beanOptions(book, held = '') {
  const { open, finished } = beanRows(book)
  const label = (r) => [r.title, roasterOf(book, book.beans.get(r.uri))].filter(Boolean).join(', ')
  const options = [...open.map((r) => ({ value: r.uri, label: label(r) })), ...finished.map((r) => ({ value: r.uri, label: `${label(r)} (finished)` }))]
  if (held && !book.beans.has(held)) options.unshift({ value: held, label: GONE_BEANS })
  return [...options, { value: ADD_NEW, label: 'Add a bag…' }]
}

/** The names of your roasters, for a field to suggest. */
export const roasterNames = (book) => [...new Set([...book.roasters.values()].map((r) => nameOf(r)).filter(Boolean))].sort((a, b) => a.localeCompare(b))

/** Your brewers, grinders or recipes as options: most used first, then by name; `none` the words for no choice, `add` for a new one (either left out with ''). */
export function namedOptions(book, which, { held = '', none = '', add = '' } = {}) {
  const map = book[which]
  const options = [...map.values()]
    .sort((a, b) => (book.uses.get(b.uri) || 0) - (book.uses.get(a.uri) || 0) || nameOf(a).localeCompare(nameOf(b)))
    .map((r) => ({ value: r.uri, label: nameOf(r, 'No name') }))
  if (held && held !== ADD_NEW && !map.has(held)) options.unshift({ value: held, label: 'One that was deleted' })
  return [...(none ? [{ value: '', label: none }] : []), ...options, ...(add ? [{ value: ADD_NEW, label: add }] : [])]
}

// One you have by that name, whatever its capitals and spaces.
const findNamed = (map, name) => [...map.values()].find((r) => norm(r.value.name) === norm(name)) || null

/* ==========================================================================
   The brew sheet's draft
   ========================================================================== */

const BLANK = Object.freeze({
  bean: '',
  beanName: '',
  roasterName: '',
  brewer: '',
  brewerName: '',
  brewerKind: '',
  grinder: '',
  grinderName: '',
  recipe: '',
  grind: '',
  coffee: '',
  water: '',
  yield: '',
  temperature: '',
  time: '',
  stars: null,
  notes: '',
  bloomWater: '',
  bloomTime: '',
  filter: '',
  pressure: '',
  preInfusion: '',
  pours: EMPTY,
  day: '',
  clock: '',
  // The fields typed since the sheet opened: what a choice of brewer never writes over.
  typed: Object.freeze({}),
})

const figure = (n, tenths = false) => (positive(n) ? plainFigure(tenths ? n / 10 : n, tenths ? 1 : 0) : '')
// As a time field holds it, whatever the reader's own way of writing one.
const clockOf = (d) => clockTime(d, '24h')
// A pour at the very start reads 0:00: Arabica always keeps a time.
const poursOf = (v) => (Array.isArray(v?.pours) ? v.pours.filter((p) => p && typeof p === 'object').map((p) => ({ water: figure(p.waterAmount), time: p.timeSeconds === 0 ? '0:00' : movingText(positive(p.timeSeconds)) || '' })) : EMPTY)

// What a brew was made with, which the next one starts from: never how it came
// out (its time, its yield, its stars, its notes).
const SETUP = ['recipe', 'grinder', 'grind', 'coffee', 'water', 'temperature', 'bloomWater', 'bloomTime', 'filter', 'pressure', 'preInfusion', 'pours']

/** A stored brew as the sheet's draft. */
export function brewForm(record, { system = viewerSystem() } = {}) {
  const v = record?.value || {}
  const made = new Date(v.createdAt || NaN)
  const known = !Number.isNaN(made.getTime())
  const over = v.pouroverParams || {}
  const shot = v.espressoParams || {}
  return {
    ...BLANK,
    bean: text(v.beanRef),
    brewer: text(v.brewerRef),
    grinder: text(v.grinderRef),
    recipe: text(v.recipeRef),
    grind: text(v.grindSize),
    coffee: figure(v.coffeeAmount),
    water: figure(v.waterAmount),
    yield: figure(shot.yieldWeight, true),
    temperature: temperatureFigure(v.temperature, system),
    time: movingText(positive(v.timeSeconds)) || '',
    stars: ratingOf(v),
    notes: String(v.tastingNotes ?? ''),
    bloomWater: figure(over.bloomWater),
    bloomTime: movingText(positive(over.bloomSeconds)) || '',
    filter: text(over.filter),
    pressure: figure(shot.pressure, true),
    preInfusion: movingText(positive(shot.preInfusionSeconds)) || '',
    pours: poursOf(v),
    day: known ? dayOf(made) : '',
    clock: known ? clockOf(made) : '',
  }
}

// The setup of `record` in `form`, leaving what was typed; none (a brewer not
// used yet) starts empty but for the grinder, which goes with any. A recipe or
// a grinder deleted since is not named again.
function withSetup(book, form, record, system) {
  const from = record ? brewForm(record, { system }) : { ...BLANK, grinder: form.grinder }
  const out = { ...form }
  for (const k of SETUP) if (!form.typed[k]) out[k] = from[k]
  if (out.recipe && !book.recipes.has(out.recipe)) out.recipe = ''
  if (out.grinder && out.grinder !== ADD_NEW && !book.grinders.has(out.grinder)) out.grinder = ''
  return out
}

/**
 * A new brew's draft: now, with the bag, brewer and setup of your last one,
 * since most mornings are the last one again. A bag finished since isn't
 * started from. With no beans, or no brewer, kept yet, the sheet asks for one
 * to add.
 */
export function newBrewForm(book, { now = new Date(), system = viewerSystem() } = {}) {
  const last = book.brews[0] || null
  const { open } = beanRows(book, now)
  const again = open.some((r) => r.uri === last?.value.beanRef) ? last.value.beanRef : ''
  const bean = again || (open.length === 1 ? open[0].uri : book.beans.size ? '' : ADD_NEW)
  const form = { ...BLANK, bean, day: dayOf(now), clock: clockOf(now) }
  if (!last) return { ...form, brewer: book.brewers.size ? '' : ADD_NEW }
  return withSetup(book, withBrewer(book, form, last), last, system)
}

// The brewer `record` was made with, where it is still kept and none was picked.
const withBrewer = (book, form, record) => (form.typed.brewer ? form : { ...form, brewer: book.brewers.has(record.value.brewerRef) ? record.value.brewerRef : '' })

/** One field typed or picked. */
export function setBrew(form, key, value) {
  return { ...form, [key]: value, typed: form.typed[key] ? form.typed : { ...form.typed, [key]: true } }
}

/**
 * Another bag: a new brew goes on from the last one made with it (beans are
 * dialled in one bag at a time), where nothing was typed over that. An edit
 * (`fill: false`), or a bag not brewed yet, changes the bag alone.
 */
export function pickBean(book, form, uri, { fill = true, system = viewerSystem() } = {}) {
  const next = { ...form, bean: uri }
  const last = fill && book.lastWith.get(uri)
  return last ? withSetup(book, withBrewer(book, next, last), last, system) : next
}

/** Another brewer: its last brew's setup, as pickBean has a bag's. */
export function pickBrewer(book, form, uri, { fill = true, system = viewerSystem() } = {}) {
  const next = setBrew(form, 'brewer', uri)
  return fill ? withSetup(book, next, uri && uri !== ADD_NEW ? book.lastWith.get(uri) : null, system) : next
}

/** A recipe: its coffee, water, pours and brewer, over whatever is there; none takes away only the pours the last one brought. */
export function pickRecipe(book, form, uri) {
  const was = book.recipes.get(form.recipe)
  const v = book.recipes.get(uri)?.value
  const fill = {}
  if (v) {
    // A recipe is in tenths of a gram, a brew in whole ones.
    for (const [k, n] of [['coffee', v.coffeeAmount], ['water', v.waterAmount]]) if (positive(n)) fill[k] = String(Math.max(1, Math.round(n / 10)))
    fill.pours = poursOf(v)
    if (book.brewers.has(v.brewerRef)) fill.brewer = v.brewerRef
  } else if (was && sameValue(poursOf(was.value), form.pours)) fill.pours = EMPTY
  // Picked, as much as if each had been typed: another brewer doesn't take it back.
  return Object.entries(fill).reduce((f, [k, value]) => setBrew(f, k, value), setBrew(form, 'recipe', uri))
}

/** The kind of brewer a draft is for: the picked one's, the new one's (said, or read from its name), else its recipe's. */
export function formKind(book, form) {
  const kind = form.brewer === ADD_NEW ? form.brewerKind || kindFromName(form.brewerName) : kindOf(book, form.brewer)
  return kind || kindOfBrewer(book.recipes.get(form.recipe)?.value)
}

/** What More details holds while it is folded, so nothing is saved unseen: "50 g bloom · 3 pours"; '' for nothing. */
export function detailsWords(form, fields) {
  const over = [form.bloomWater ? `${form.bloomWater} g bloom` : form.bloomTime ? `${form.bloomTime} bloom` : '', form.pours.length ? pluralize(form.pours.length, 'pour') : '', text(form.filter)]
  const shot = [form.pressure ? `${form.pressure} bar` : '', form.preInfusion ? `${form.preInfusion} pre-infusion` : '']
  return [...(fields.pourover ? over : []), ...(fields.espresso ? shot : [])].filter(Boolean).join(' · ')
}

/* ---------- reading what was typed ---------- */

/**
 * A brew's time as typed: bare digits are seconds ("28", "210"), then "3:30",
 * "0:28", "1:02:05" or words ("12h", "4 min"). Null when it doesn't read.
 */
export function parseBrewTime(typed) {
  const t = latinDigits(typed, viewerLocale()).trim()
  if (/^\d+$/.test(t)) return Number(t) > 0 && Number(t) < 360000 ? Number(t) : null
  return /^\d*[.,]\d+$/.test(t) ? null : parseMoving(t)
}

/** What a time typed as bare digits reads as, said under its field: "3:30" for 210, "28 seconds"; '' for one already written as a time. */
export function timeHint(typed) {
  const t = latinDigits(typed, viewerLocale()).trim()
  const s = /^\d+$/.test(t) ? parseBrewTime(t) : null
  if (!s) return ''
  return s < 60 ? pluralize(s, 'second') : `That’s ${movingText(s)}`
}

// A whole number of grams: null when empty, NaN when it isn't one.
const gramsTyped = (typed, max) => {
  if (!text(typed)) return null
  const n = numberTyped(typed)
  return Number.isInteger(n) && n > 0 && n <= max ? n : NaN
}
// Tenths, as an espresso's yield and pressure are kept.
const tenthsTyped = (typed, max) => {
  if (!text(typed)) return null
  const n = numberTyped(typed)
  return Number.isFinite(n) && n > 0 && n <= max ? Math.round(n * 10) : NaN
}
const secondsTyped = (typed) => (text(typed) ? parseBrewTime(typed) ?? NaN : null)
// A pour's time, which may be none at all, or the start.
const pourTyped = (typed) => (/^0*(:0+)*$/.test(latinDigits(typed, viewerLocale()).trim()) ? 0 : secondsTyped(typed))
// Celsius tenths, whichever the reader typed.
const temperatureTyped = (typed, system) => {
  if (!text(typed)) return null
  const n = numberTyped(typed)
  const c = system === 'imperial' ? ((n - 32) * 5) / 9 : n
  return Number.isFinite(c) && c > 0 && c <= 100 ? Math.round(c * 10) : NaN
}

/** When a draft's brew was made, as a Date; null when it doesn't say. */
function brewedAt(form) {
  const m = /^(\d{2}):(\d{2})$/.exec(form.clock || '')
  if (!isDay(form.day) || !m) return null
  const [y, mo, d] = form.day.split('-').map(Number)
  return new Date(y, mo - 1, d, Number(m[1]), Number(m[2]))
}

const WHOLE = (what) => `Arabica keeps ${what} in whole grams.`
const gramsProblem = (typed, what, max) => {
  const n = numberTyped(typed)
  if (Number.isFinite(n) && n > 0 && !Number.isInteger(n)) return WHOLE(what)
  return Number.isFinite(n) && n > max ? `That’s more ${what} than Arabica takes.` : `Write the ${what} in grams, such as ${what === 'coffee' ? 15 : 250}.`
}
const tooLong = (s, max) => bytes(text(s)) > max

// A draft without the fields its way of brewing doesn't have, so a yield left
// from a brewer picked by mistake is never saved unseen. What a stored brew
// already holds (`held`) is always shown, and stays.
function shownOnly(form, layout, held) {
  const out = { ...form }
  const drop = (keys) => keys.forEach((k) => { if (!held?.[k]?.length) out[k] = BLANK[k] })
  if (!layout.water) drop(['water'])
  if (!layout.yield) drop(['yield'])
  if (!layout.time) drop(['time'])
  if (!layout.pourover) drop(['bloomWater', 'bloomTime', 'filter', 'pours'])
  if (!layout.espresso) drop(['pressure', 'preInfusion'])
  return out
}

const sameValue = (a, b) => JSON.stringify(a) === JSON.stringify(b)

/**
 * What stops a save, in words; '' when nothing does. `held` is the draft the
 * stored brew reads as (brewForm) on an edit: what it holds and nobody changed
 * never stops one, however Arabica wrote it, since it isn't written again.
 */
export function brewProblem(book, draft, { now = new Date(), system = viewerSystem(), held = null } = {}) {
  const form = shownOnly(draft, brewLayout(formKind(book, draft)), held)
  const changed = (k) => !held || !sameValue(form[k], held[k])
  const bad = (k, read) => changed(k) && Number.isNaN(read(form[k]))
  const long = (k, max) => changed(k) && tooLong(form[k], max)
  const water = (t) => gramsTyped(t, MAX_WATER)
  if (!form.bean) return 'Pick the beans first.'
  if (form.bean === ADD_NEW && !text(form.beanName)) return 'Name the beans first.'
  // The first brew of all offers a brewer to name, and needs none.
  if (form.brewer === ADD_NEW && !text(form.brewerName) && (form.brewerKind || book.brewers.size)) return 'Name the brewer, or choose none.'
  if (form.grinder === ADD_NEW && !text(form.grinderName)) return 'Name the grinder, or choose none.'
  if (['beanName', 'roasterName', 'brewerName', 'grinderName'].some((k) => long(k, COFFEE_MAX.name))) return 'That name is too long for Arabica.'
  if (bad('coffee', (t) => gramsTyped(t, MAX_COFFEE))) return gramsProblem(form.coffee, 'coffee', MAX_COFFEE)
  if (bad('water', water)) return gramsProblem(form.water, 'water', MAX_WATER)
  if (bad('yield', (t) => tenthsTyped(t, MAX_WATER))) return 'Write the yield in grams, such as 36.'
  if (bad('time', secondsTyped) || bad('bloomTime', secondsTyped) || bad('preInfusion', secondsTyped)) return 'Write a time as minutes and seconds, such as 3:30.'
  if (bad('temperature', (t) => temperatureTyped(t, system))) return `Write the temperature in ${temperatureUnit(system)}, up to ${system === 'imperial' ? 212 : 100}.`
  if (long('grind', COFFEE_MAX.grind)) return 'That grind setting is too long for Arabica.'
  if (bad('bloomWater', water)) return gramsProblem(form.bloomWater, 'water', MAX_WATER)
  if (bad('pressure', (t) => tenthsTyped(t, MAX_BAR))) return 'Write the pressure in bar, such as 9.'
  if (long('filter', COFFEE_MAX.filter)) return 'That filter is too long for Arabica.'
  if (changed('pours') && form.pours.some((p) => !(water(p.water) > 0))) return 'Write each pour’s water in whole grams, or remove it.'
  if (changed('pours') && form.pours.some((p) => Number.isNaN(pourTyped(p.time)))) return 'Write a pour’s time as minutes and seconds, such as 0:45.'
  if (long('notes', COFFEE_MAX.brewNotes)) return 'Those notes are too long for Arabica. Shorten them a little.'
  if (!changed('day') && !changed('clock')) return ''
  const at = brewedAt(form)
  if (!at) return 'Say when you brewed it.'
  // A minute of grace: the field holds whole minutes.
  return at.getTime() > now.getTime() + 60000 ? 'That time hasn’t come yet.' : ''
}

/* ---------- the writes ---------- */

const put = (o, key, value) => {
  if (value == null || value === '') delete o[key]
  else o[key] = value
}
// A group of figures (an espresso's, a pour-over's) with `patch` in it, gone when nothing is left in it.
function putGroup(out, key, patch) {
  const group = { ...(out[key] && typeof out[key] === 'object' ? out[key] : {}) }
  for (const [k, v] of Object.entries(patch)) put(group, k, v)
  if (Object.keys(group).some((k) => k !== '$type')) out[key] = group
  else delete out[key]
}

/** The brew record a draft writes, from the one it replaces: only what the sheet changed. `refs` are the addresses of what was added with it. */
function brewRecord(prev, form, refs, { now, system }) {
  const out = prev ? { ...prev } : { $type: ARABICA.brew }
  const was = prev ? brewForm({ value: prev }, { system }) : BLANK
  const changed = (...keys) => !prev || keys.some((k) => !sameValue(form[k], was[k]))
  out.beanRef = refs.bean
  put(out, 'brewerRef', refs.brewer)
  put(out, 'grinderRef', refs.grinder)
  put(out, 'recipeRef', form.recipe)
  if (changed('grind')) put(out, 'grindSize', text(form.grind))
  if (changed('coffee')) put(out, 'coffeeAmount', gramsTyped(form.coffee, MAX_COFFEE))
  if (changed('water')) put(out, 'waterAmount', gramsTyped(form.water, MAX_WATER))
  if (changed('temperature')) put(out, 'temperature', temperatureTyped(form.temperature, system))
  if (changed('time')) put(out, 'timeSeconds', secondsTyped(form.time))
  if (changed('stars')) put(out, 'rating', form.stars)
  if (changed('notes')) put(out, 'tastingNotes', text(form.notes))
  if (changed('pours')) put(out, 'pours', form.pours.length ? form.pours.map((p, i) => ({ ...(prev?.pours?.length === form.pours.length ? prev.pours[i] : {}), waterAmount: gramsTyped(p.water, MAX_WATER), timeSeconds: pourTyped(p.time) })) : null)
  const shot = {}
  if (changed('yield')) shot.yieldWeight = tenthsTyped(form.yield, MAX_WATER)
  if (changed('pressure')) shot.pressure = tenthsTyped(form.pressure, MAX_BAR)
  if (changed('preInfusion')) shot.preInfusionSeconds = secondsTyped(form.preInfusion)
  if (Object.keys(shot).length) putGroup(out, 'espressoParams', shot)
  const over = {}
  if (changed('bloomWater')) over.bloomWater = gramsTyped(form.bloomWater, MAX_WATER)
  if (changed('bloomTime')) over.bloomSeconds = secondsTyped(form.bloomTime)
  if (changed('filter')) over.filter = text(form.filter)
  if (Object.keys(over).length) putGroup(out, 'pouroverParams', over)
  if (changed('day', 'clock')) {
    const at = brewedAt(form)
    // This very minute, or a slip of the clock past it, is now.
    out.createdAt = (Math.abs(now - at) < 60000 || at > now ? now : at).toISOString()
  }
  return out
}

/** The fields a draft shows: its way of brewing's, and any a stored brew holds. */
export function brewFields(book, form, held = null) {
  const layout = brewLayout(formKind(book, form))
  const has = (...keys) => keys.some((k) => !!held?.[k]?.length)
  return {
    timeLabel: layout.timeLabel,
    water: layout.water || has('water'),
    yield: layout.yield || has('yield'),
    time: layout.time || has('time'),
    pourover: layout.pourover || has('bloomWater', 'bloomTime', 'filter', 'pours'),
    espresso: layout.espresso || has('pressure', 'preInfusion'),
  }
}

/**
 * Every write a save makes, in order (services/libraryService.js#runOps): the
 * roaster, the bag, the brewer and the grinder that are new, then the brew,
 * created or put over the version it was read at. One named as something you
 * already have is that one.
 */
export function planBrewSave(book, prev, form, { did, now = new Date(), system = viewerSystem() }) {
  const ops = []
  const stamp = now.toISOString()
  const make = (collection, map, name, fields = {}) => {
    const held = findNamed(map, name)
    if (held) return held.uri
    const rkey = generateTid()
    ops.push({ op: 'create', collection, rkey, record: { $type: collection, name: text(name), ...fields, createdAt: stamp } })
    return atUri(did, collection, rkey)
  }
  const held = prev ? brewForm(prev, { system }) : null
  const f = shownOnly(form, brewLayout(formKind(book, form)), held)
  let bean = form.bean
  if (bean === ADD_NEW) bean = newBean(book, { name: form.beanName, roasterName: form.roasterName }, make)
  let brewer = form.brewer
  if (brewer === ADD_NEW) {
    const kind = formKind(book, form)
    brewer = text(form.brewerName) ? make(ARABICA.brewer, book.brewers, form.brewerName, kind ? { brewerType: kind } : {}) : ''
  }
  const grinder = form.grinder === ADD_NEW ? make(ARABICA.grinder, book.grinders, form.grinderName) : form.grinder
  const record = brewRecord(prev?.value || null, f, { bean, brewer, grinder }, { now, system })
  ops.push(prev ? { op: 'put', collection: ARABICA.brew, rkey: rkeyOf(prev.uri), record, swap: prev.cid } : { op: 'create', collection: ARABICA.brew, rkey: generateTid(), record })
  return ops
}

// A new bag from the brew sheet: one of the same name from the same roaster,
// still open, is that one.
function newBean(book, { name, roasterName }, make) {
  const roaster = text(roasterName) ? make(ARABICA.roaster, book.roasters, roasterName) : ''
  const same = [...book.beans.values()].find((r) => r.value.closed !== true && norm(r.value.name) === norm(name) && (!roaster || r.value.roasterRef === roaster))
  if (same) return same.uri
  return make(ARABICA.bean, new Map(), name, { ...(roaster ? { roasterRef: roaster } : {}), closed: false })
}

/* ==========================================================================
   A bag of beans
   ========================================================================== */

/** The roast levels Arabica offers. */
export const ROAST_LEVELS = Object.freeze(['Ultra-Light', 'Light', 'Medium-Light', 'Medium', 'Medium-Dark', 'Dark'])

/** A bag as its sheet's draft, its roaster by name; a new one with no record. */
export function beanForm(book, record) {
  const v = record?.value || {}
  return {
    name: text(v.name),
    roaster: record ? roasterOf(book, record) : '',
    origin: text(v.origin),
    variety: text(v.variety),
    process: text(v.process),
    roastLevel: text(v.roastLevel),
    roastDate: text(v.roastDate),
    stars: ratingOf(v),
    notes: String(v.notes ?? ''),
    link: text(v.link),
    closed: v.closed === true,
  }
}

/** The roast levels to offer: Arabica's, and the one a record holds that isn't among them. */
export function roastOptions(held = '') {
  const list = held && !ROAST_LEVELS.includes(held) ? [held, ...ROAST_LEVELS] : ROAST_LEVELS
  return [{ value: '', label: 'Not said' }, ...list.map((l) => ({ value: l, label: l }))]
}

/** A link's address as it can be opened and kept: https (or http) alone, "https://" put before a bare one; '' for anything else. */
export function linkOf(typed) {
  const t = text(typed)
  if (!t || /\s/.test(t)) return ''
  try {
    const url = new URL(/^[a-z][a-z0-9+.-]*:/i.test(t) ? t : `https://${t}`)
    return /^https?:$/.test(url.protocol) && url.hostname.includes('.') ? url.href : ''
  } catch {
    return ''
  }
}

/** What stops a bag being saved, in words; '' when nothing does. `held` is the draft its record reads as: what nobody changed never stops one. */
export function beanProblem(form, { today = dayOf(new Date()), held: was = null } = {}) {
  const same = (k) => !!was && form[k] === was[k]
  if (!text(form.name) && !same('name')) return 'Name the beans first.'
  for (const [k, max] of [['name', COFFEE_MAX.name], ['roaster', COFFEE_MAX.name], ['origin', COFFEE_MAX.origin], ['variety', COFFEE_MAX.variety], ['process', COFFEE_MAX.process]]) {
    if (!same(k) && tooLong(form[k], max)) return `That ${k === 'roaster' ? 'name' : k} is too long for Arabica.`
  }
  if (form.roastDate && !same('roastDate') && !isDay(form.roastDate)) return 'Pick a real day for the roast.'
  if (form.roastDate && !same('roastDate') && form.roastDate > today) return 'That roast day hasn’t come yet.'
  if (text(form.link) && !same('link') && (!linkOf(form.link) || bytes(linkOf(form.link)) > COFFEE_MAX.link)) return 'That link doesn’t look like a web address.'
  return !same('notes') && tooLong(form.notes, COFFEE_MAX.beanNotes) ? 'Those notes are too long for Arabica. Shorten them a little.' : ''
}

/** Every write saving a bag makes: its roaster when that is a new one (by name), then the bag. */
export function planBeanSave(book, prev, form, { did, now = new Date() }) {
  const ops = []
  const stamp = now.toISOString()
  const was = beanForm(book, prev)
  const out = prev ? { ...prev.value } : { $type: ARABICA.bean }
  const changed = (k) => !prev || form[k] !== was[k]
  for (const k of ['name', 'origin', 'variety', 'process', 'roastLevel', 'roastDate', 'notes']) if (changed(k)) put(out, k, text(form[k]))
  if (changed('link')) put(out, 'link', linkOf(form.link))
  if (changed('stars')) put(out, 'rating', form.stars)
  if (changed('roaster')) {
    const name = text(form.roaster)
    let roaster = name ? findNamed(book.roasters, name)?.uri : ''
    if (roaster == null) {
      const rkey = generateTid()
      roaster = atUri(did, ARABICA.roaster, rkey)
      ops.push({ op: 'create', collection: ARABICA.roaster, rkey, record: { $type: ARABICA.roaster, name, createdAt: stamp } })
    }
    put(out, 'roasterRef', roaster)
  }
  if (changed('closed')) out.closed = !!form.closed
  if (!prev) out.createdAt = stamp
  ops.push(prev ? { op: 'put', collection: ARABICA.bean, rkey: rkeyOf(prev.uri), record: out, swap: prev.cid } : { op: 'create', collection: ARABICA.bean, rkey: generateTid(), record: out })
  return ops
}

/* ==========================================================================
   A brewer or a grinder
   ========================================================================== */

/** Which gear an address is: 'brewer', 'grinder' or null. */
export const gearOf = (uri) => (String(uri).includes(`/${ARABICA.brewer}/`) ? 'brewer' : String(uri).includes(`/${ARABICA.grinder}/`) ? 'grinder' : null)

/** Is an address a bag of beans? */
export const isBean = (uri) => String(uri).includes(`/${ARABICA.bean}/`)

// Its notes are `description` on a brewer and `notes` on a grinder.
const gearNotes = (which) => (which === 'brewer' ? 'description' : 'notes')

/** A brewer or a grinder as its sheet's draft. */
export function gearForm(record, which) {
  const v = record?.value || {}
  return { name: text(v.name), kind: which === 'brewer' ? kindOfBrewer(v) : '', notes: String(v[gearNotes(which)] ?? '') }
}

/** What stops a brewer or a grinder being saved; '' when nothing does. */
export function gearProblem(form) {
  if (!text(form.name)) return 'It needs a name.'
  if (tooLong(form.name, COFFEE_MAX.name)) return 'That name is too long for Arabica.'
  return tooLong(form.notes, COFFEE_MAX.gearNotes) ? 'Those notes are too long for Arabica. Shorten them a little.' : ''
}

/** The write saving a brewer or a grinder makes. */
export function planGearSave(prev, form, which) {
  const was = gearForm(prev, which)
  const out = { ...prev.value }
  if (form.name !== was.name) out.name = text(form.name)
  if (which === 'brewer' && form.kind !== was.kind) put(out, 'brewerType', form.kind)
  if (form.notes !== was.notes) put(out, gearNotes(which), text(form.notes))
  return [{ op: 'put', collection: ARABICA[which], rkey: rkeyOf(prev.uri), record: out, swap: prev.cid }]
}

/** The delete for one record, naming the version it was read at. */
export function planRemove(record) {
  const collection = String(record.uri).split('/')[3]
  return [{ op: 'delete', collection, rkey: rkeyOf(record.uri), swap: record.cid }]
}

/** Why a bag, a brewer or a grinder can't be deleted: a brew names it, and would be left naming nothing. '' when none does. */
export function keptWords(book, uri) {
  const n = book.uses.get(uri) || 0
  if (!n) return ''
  const it = `${brewsWords(n)} ${n === 1 ? 'uses' : 'use'} it, so it can’t be deleted.`
  return isBean(uri) ? `${it} Mark the bag finished instead.` : it
}

/** A record's page on Arabica: a brew's or a bag's; '' for anything else (gear has none). */
export function arabicaUrl(uri) {
  const [, collection] = /^at:\/\/[^/]+\/([^/]+)\//.exec(String(uri || '')) || []
  const at = { [ARABICA.brew]: 'brews', [ARABICA.bean]: 'beans' }[collection]
  return at ? `https://alpha.arabica.social/${at}/${encodeURIComponent(didOf(uri))}/${encodeURIComponent(rkeyOf(uri))}` : ''
}
