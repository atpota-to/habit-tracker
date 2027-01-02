// Coffee kept in Arabica (D-82, P56), as the tracker page reads it: pure, no
// React, no network. A Coffee tracker (utils/library.js#libraryOf) counts your
// brews, and its page draws the records Arabica keeps in your repo: a brew,
// which names its beans, and may name a brewer, a grinder and a recipe; and
// beans, which may name their roaster. How one is written, and every word of
// the sheets, is utils/coffeeEdit.js, loaded with them.
//
//   coffeeBook(records)              the records joined once: what names what, newest first
//   brewRows / beanRows / gearRows   the page's rows, in words
//   kindOfBrewer(value)              a brewer's kind, as Arabica reads it
//
// What Arabica stores: a brew's coffee and water in whole grams, its
// temperature in tenths of a degree, its time in seconds, a rating from 1 to
// 10 (drawn as five stars in halves), an espresso's yield in tenths of a gram
// and its pressure in tenths of a bar; a recipe's coffee and water in tenths
// of a gram.

import { ARABICA, dayOf, isDay } from './library.js'
import { dateInWords, formatNum } from './format.js'
import { formatDuration } from './duration.js'
import { clockTime } from './timeOfDay.js'
import { movingText } from './workout.js'

/** A record's text, trimmed; '' for none. */
export const text = (s) => String(s ?? '').trim()
/** A whole number above none, else null: how an amount is read. */
export const positive = (n) => (Number.isInteger(n) && n > 0 ? n : null)
/** A rating as stored, 1 to 10, or null. */
export const ratingOf = (v) => (Number.isInteger(v?.rating) && v.rating >= 1 && v.rating <= 10 ? v.rating : null)
/** A record's name, or `none`. */
export const nameOf = (r, none = '') => text(r?.value?.name) || none

/* ==========================================================================
   Ways of brewing
   ========================================================================== */

/** The kinds of brewer Arabica knows, in the order a picker offers them. */
export const BREWER_KINDS = Object.freeze([
  Object.freeze({ id: 'pourover', label: 'Pour-over' }),
  Object.freeze({ id: 'immersion', label: 'Immersion (French press, AeroPress)' }),
  Object.freeze({ id: 'espresso', label: 'Espresso' }),
  Object.freeze({ id: 'mokapot', label: 'Moka pot' }),
  Object.freeze({ id: 'coldbrew', label: 'Cold brew' }),
  Object.freeze({ id: 'cupping', label: 'Cupping' }),
  Object.freeze({ id: 'other', label: 'Something else' }),
])
const KIND_SHORT = { pourover: 'Pour-over', immersion: 'Immersion', espresso: 'Espresso', mokapot: 'Moka pot', coldbrew: 'Cold brew', cupping: 'Cupping' }

// What people (and Arabica, before it had a list) write for each kind.
const KIND_WORDS = {
  espresso: 'espresso espressomachine leverespresso leverespressomachine',
  pourover: 'pourover dripper',
  immersion: 'immersion frenchpress aeropress siphon clever cleverdripper',
  mokapot: 'mokapot moka bialetti',
  coldbrew: 'coldbrew colddrip',
  cupping: 'cupping',
}
const KIND_BY_WORD = new Map(Object.entries(KIND_WORDS).flatMap(([id, list]) => list.split(' ').map((w) => [w, id])))

/** A brewer's kind as Arabica reads it from what its record says: one of BREWER_KINDS' ids, or '' where it says nothing. */
export function kindOfBrewer(value) {
  const said = text(value?.brewerType).toLowerCase().replace(/[\s_-]/g, '')
  return said ? KIND_BY_WORD.get(said) || 'other' : ''
}

/* ==========================================================================
   The records, joined
   ========================================================================== */

const EMPTY = Object.freeze([])
const byUri = (list) => new Map((list || EMPTY).filter((r) => r?.uri && r.value).map((r) => [r.uri, r]))

/** When a brew was made, in milliseconds; 0 where its record doesn't say. */
const madeAt = (r) => {
  const t = Date.parse(r?.value?.createdAt || '')
  return Number.isFinite(t) ? t : 0
}

/**
 * Arabica's records as the screens read them: each kind by its address, the
 * brews newest first, and for each bag, brewer and grinder how many brews name
 * it (`uses`) and the newest that does (`lastWith`). `records` is the library
 * store's `{ [collection]: [{ uri, cid, value }] }`.
 */
export function coffeeBook(records) {
  const brews = (records?.[ARABICA.brew] || EMPTY).filter((r) => r?.uri && r.value).sort((a, b) => madeAt(b) - madeAt(a) || (b.uri < a.uri ? -1 : 1))
  const uses = new Map()
  const lastWith = new Map()
  for (const b of brews) {
    for (const ref of [b.value.beanRef, b.value.brewerRef, b.value.grinderRef]) {
      if (!ref) continue
      uses.set(ref, (uses.get(ref) || 0) + 1)
      if (!lastWith.has(ref)) lastWith.set(ref, b)
    }
  }
  return {
    brews,
    beans: byUri(records?.[ARABICA.bean]),
    roasters: byUri(records?.[ARABICA.roaster]),
    brewers: byUri(records?.[ARABICA.brewer]),
    grinders: byUri(records?.[ARABICA.grinder]),
    recipes: byUri(records?.[ARABICA.recipe]),
    uses,
    lastWith,
  }
}

/** A bag a brew names that isn't in the account any more. */
export const GONE_BEANS = 'Beans that were deleted'
/** A bag's name: its own, else its origin (Arabica shows one with no name so). */
export const beanName = (record) => nameOf(record) || text(record?.value?.origin) || 'Beans with no name'
/** The name of a bag's roaster; '' for none. */
export const roasterOf = (book, bean) => nameOf(book.roasters.get(bean?.value?.roasterRef))

/* ==========================================================================
   Figures in words
   ========================================================================== */

/** "3:30", "0:28", "12h": a brew's time; '' for none. */
export function brewTimeWords(seconds) {
  const s = positive(seconds)
  if (!s) return ''
  return s < 3600 ? movingText(s) : formatDuration(s)
}

/** "15 g to 250 g", "18 g to 36 g", "15 g coffee", "250 g water"; '' for neither. */
function doseWords(v) {
  const coffee = positive(v?.coffeeAmount)
  const out = positive(v?.espressoParams?.yieldWeight)
  const water = out ? out / 10 : positive(v?.waterAmount)
  if (coffee && water) return `${formatNum(coffee)} g to ${formatNum(water)} g`
  if (coffee) return `${formatNum(coffee)} g coffee`
  return water ? `${formatNum(water)} g ${out ? 'yield' : 'water'}` : ''
}

const DAY_MS = 24 * 60 * 60 * 1000
const noonOf = (day) => {
  const [y, m, d] = day.split('-').map(Number)
  return new Date(y, m - 1, d, 12)
}
const daysBetween = (day, now) => Math.round((noonOf(dayOf(now)) - noonOf(day)) / DAY_MS)

/** "Today, 8:15 AM", "Yesterday, 4:02 PM", "Tue, Dec 29, 8:15 AM", with its year in another one. */
export function brewedWords(iso, now = new Date()) {
  const d = new Date(iso || NaN)
  if (Number.isNaN(d.getTime())) return ''
  const days = daysBetween(dayOf(d), now)
  const day =
    days === 0 ? 'Today' : days === 1 ? 'Yesterday' : dateInWords(d, { weekday: 'short', month: 'short', day: 'numeric', ...(d.getFullYear() === now.getFullYear() ? {} : { year: 'numeric' }) })
  return `${day}, ${clockTime(d)}`
}

/** "Roasted today", "Roasted 12 days ago", "Roasted 3 months ago"; '' for no day, or one still to come. */
export function roastedWords(day, now = new Date()) {
  if (!isDay(day)) return ''
  const n = daysBetween(day, now)
  if (n < 0) return ''
  if (n === 0) return 'Roasted today'
  if (n === 1) return 'Roasted yesterday'
  if (n < 60) return `Roasted ${n} days ago`
  const months = Math.round(n / 30.4)
  return months < 24 ? `Roasted ${months} months ago` : `Roasted ${Math.round(n / 365)} years ago`
}

/** "1 brew", "12 brews". */
export const brewsWords = (n) => `${formatNum(n)} ${n === 1 ? 'brew' : 'brews'}`

/* ==========================================================================
   The page's rows
   ========================================================================== */

/**
 * The brews, newest first: the beans as each row's title, how it was made
 * ("V60 · 15 g to 250 g · 3:30"), when, and its stars.
 */
export function brewRows(book, now = new Date()) {
  return book.brews.map((r) => {
    const v = r.value
    const bean = book.beans.get(v.beanRef)
    return {
      uri: r.uri,
      title: bean ? beanName(bean) : v.beanRef ? GONE_BEANS : 'A brew',
      line: [nameOf(book.brewers.get(v.brewerRef)) || text(v.method), doseWords(v), brewTimeWords(v.timeSeconds)].filter(Boolean).join(' · '),
      when: brewedWords(v.createdAt, now),
      stars: ratingOf(v),
    }
  })
}

/**
 * The bags, those last brewed first and a new one among them by the day it was
 * added: `{ open, finished }`, each row its name, "Onyx · Ethiopia · Light",
 * "Roasted 12 days ago · 8 brews" and its stars.
 */
export function beanRows(book, now = new Date()) {
  const last = (r) => Math.max(madeAt(book.lastWith.get(r.uri)), madeAt(r))
  const rows = [...book.beans.values()]
    .sort((a, b) => last(b) - last(a) || beanName(a).localeCompare(beanName(b)))
    .map((r) => {
      const v = r.value
      const uses = book.uses.get(r.uri) || 0
      const closed = v.closed === true
      return {
        uri: r.uri,
        title: beanName(r),
        about: [roasterOf(book, r), nameOf(r) ? text(v.origin) : '', text(v.roastLevel)].filter(Boolean).join(' · '),
        line: [closed ? '' : roastedWords(v.roastDate, now), uses ? brewsWords(uses) : 'Not brewed yet'].filter(Boolean).join(' · '),
        stars: ratingOf(v),
        closed,
      }
    })
  return { open: rows.filter((r) => !r.closed), finished: rows.filter((r) => r.closed) }
}

/** The brewers, then the grinders, each most used first: `{ uri, title, line }`, "Pour-over · 31 brews". */
export function gearRows(book) {
  const rows = (map, kindWords) =>
    [...map.values()]
      .map((r) => ({ uri: r.uri, title: nameOf(r, 'No name'), uses: book.uses.get(r.uri) || 0, kind: kindWords(r.value) }))
      .sort((a, b) => b.uses - a.uses || a.title.localeCompare(b.title))
      .map(({ uri, title, uses, kind }) => ({ uri, title, line: [kind, uses ? brewsWords(uses) : 'Not used yet'].filter(Boolean).join(' · ') }))
  return [...rows(book.brewers, (v) => KIND_SHORT[kindOfBrewer(v)] || 'Brewer'), ...rows(book.grinders, () => 'Grinder')]
}
