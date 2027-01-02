// What the Support sheet and the Support card say and draw (D-47): each plan's
// price in words, what a year saves, a button for each plan, how much of what
// is free the account uses, and what support gives. Pure: the sheet, the card,
// the sidebar and scripts/check-support.mjs all go by it.
//
// The prices are Stripe's own, sent with the supporter status
// (backend/lib/stripe.js#planPrices): nothing here knows a price, and with none
// the sheet says that Checkout shows it. A price's `amount` is in the
// currency's smallest unit as Stripe counts it, which isn't ISO 4217's for
// every currency (MINOR_UNITS).
import { challengeTrackers, countedTrackers, endedWords, graceEnds } from './limits.js'
import { APP_NAME } from '../constants/app.js'

/** The plans, in the order the sheet lists them. */
export const PLANS = Object.freeze(['monthly', 'yearly'])
const INTERVALS = { day: ['day', 'days'], week: ['week', 'weeks'], month: ['month', 'months'], year: ['year', 'years'] }

// Stripe's amounts: whole units for these, thousandths for those, hundredths
// for the rest (its "zero-decimal" and "three-decimal" currencies).
const WHOLE = new Set(['bif', 'clp', 'djf', 'gnf', 'jpy', 'kmf', 'krw', 'mga', 'pyg', 'rwf', 'vnd', 'vuv', 'xaf', 'xof', 'xpf'])
const THOUSANDTHS = new Set(['bhd', 'jod', 'kwd', 'omr', 'tnd'])
/** How many of Stripe's smallest units make one of the currency. */
export const MINOR_UNITS = (currency) => (WHOLE.has(currency) ? 1 : THOUSANDTHS.has(currency) ? 1000 : 100)

function cleanPrice(p) {
  if (!p || typeof p !== 'object') return null
  if (!Number.isInteger(p.amount) || p.amount <= 0) return null
  if (typeof p.currency !== 'string' || !/^[a-z]{3}$/.test(p.currency)) return null
  if (!INTERVALS[p.interval]) return null
  const count = p.count === undefined ? 1 : p.count
  if (!Number.isInteger(count) || count < 1) return null
  return { amount: p.amount, currency: p.currency, interval: p.interval, count, taxIncluded: p.taxIncluded === true }
}

/**
 * The server's `prices` as they may be worded: `{ monthly, yearly }`, each a
 * price, null for a plan whose price can't be said, or absent for a plan the
 * server didn't name; null when it sent none at all.
 */
export function cleanPrices(raw) {
  if (!raw || typeof raw !== 'object') return null
  const out = {}
  for (const plan of PLANS) if (plan in raw) out[plan] = cleanPrice(raw[plan])
  return Object.keys(out).length ? out : null
}

/** The plans the sheet offers: both while no price is known (as before there were any), else the ones the server named. */
export const plansOffered = (prices) => (prices ? PLANS.filter((p) => p in prices) : [...PLANS])

/**
 * "$5", "$4.50", "¥600", "5 €": the amount with the currency's own plain
 * symbol, the digits as the reader's locale writes them, the cents only where
 * there are some. The plain symbol everywhere ("$5", never "US$5" for a
 * reader in another country): the plans have one price, in one currency, and
 * Checkout names it before anyone pays. A currency with no symbol reads its
 * code ("KWD 2").
 */
export function amountWords(price, locale) {
  const per = MINOR_UNITS(price.currency)
  const value = price.amount / per
  const code = price.currency.toUpperCase()
  const digits = price.amount % per === 0 ? { minimumFractionDigits: 0, maximumFractionDigits: 0 } : {}
  // An engine from before narrowSymbol (2020) throws on it: then the locale's usual symbol.
  for (const currencyDisplay of ['narrowSymbol', 'symbol']) {
    try {
      return new Intl.NumberFormat(locale, { style: 'currency', currency: code, currencyDisplay, ...digits }).format(value)
    } catch {}
  }
  return `${value} ${code}`
}

/** "a month", "a year", "every 3 months". */
export function periodWords({ interval, count = 1 }) {
  const [one, more] = INTERVALS[interval]
  return count === 1 ? `a ${one}` : `every ${count} ${more}`
}

/** "$5 a month". */
export const priceWords = (price, locale) => `${amountWords(price, locale)} ${periodWords(price)}`

/**
 * What a year on the yearly plan saves over twelve months of the monthly one:
 * `{ months }` where it is whole months ("2 months free"), else `{ percent }`,
 * rounded down; null where the two can't be compared (another currency or
 * period, tax in one and not the other) or a year saves nothing.
 */
export function yearlySaving(prices) {
  const m = prices?.monthly
  const y = prices?.yearly
  if (!m || !y || m.currency !== y.currency || m.taxIncluded !== y.taxIncluded) return null
  if (m.interval !== 'month' || m.count !== 1 || y.interval !== 'year' || y.count !== 1) return null
  const twelve = m.amount * 12
  if (y.amount >= twelve) return null
  const months = (twelve - y.amount) / m.amount
  if (Number.isInteger(months)) return { months }
  const percent = Math.floor(((twelve - y.amount) / twelve) * 100)
  return percent >= 1 ? { percent } : null
}

/** "2 months free", "Save 16%", or ''. */
export function savingWords(saving) {
  if (!saving) return ''
  if (saving.months) return `${saving.months} ${saving.months === 1 ? 'month' : 'months'} free`
  return `Save ${saving.percent}%`
}

/** A plan's button: "Support for $5 a month", or "Support monthly" while the price isn't known. */
export function supportButtonWords(plan, prices, locale) {
  const price = prices?.[plan]
  return price ? `Support for ${priceWords(price, locale)}` : `Support ${plan === 'yearly' ? 'yearly' : 'monthly'}`
}

/**
 * The sheet's buttons, one for each plan offered, in the order they stand:
 * `[{ plan, words, sub, primary }]`. There is no plan to pick before a button
 * (the owner, 2027-01-01: on a phone the second plan of a list sat under the
 * fold, over a button that named the first, and was never seen). `words` says
 * what pressing it costs, `sub` what a year saves, on the yearly one, and the
 * first is the screen's primary: the monthly plan, the least to agree to.
 */
export function planButtons(prices, locale) {
  const saving = savingWords(yearlySaving(prices))
  return plansOffered(prices).map((plan, i) => ({
    plan,
    words: supportButtonWords(plan, prices, locale),
    sub: plan === 'yearly' ? saving : '',
    primary: i === 0,
  }))
}

/**
 * Under the buttons: how to stop, and what a price leaves out. Where a plan
 * has no price to say, that Checkout shows it.
 */
export function checkoutNote(prices) {
  const each = plansOffered(prices).map((plan) => prices?.[plan] || null)
  const priced = each.filter(Boolean)
  const stop = priced.length === each.length ? 'Stop any time in Settings.' : 'Checkout shows the price before you pay, and you can stop any time.'
  return priced.some((price) => !price.taxIncluded) ? `${stop} Tax may be added at checkout.` : stop
}

/** The card's price: the least there is to pay at once ("$5 a month"), or '' while none is known. */
export function cardPriceWords(prices, locale) {
  const price = PLANS.map((p) => prices?.[p]).find(Boolean)
  return price ? priceWords(price, locale) : ''
}

/* ---- what is free, and how much of it is used ---- */

/** Past this many, the free trackers are a bar rather than a slot each. */
export const SLOTS_MAX = 24
/** How many slots make a row: all of them up to 12, else two even rows. */
export const slotColumns = (limit) => (limit <= 12 ? limit : Math.ceil(limit / 2))

/**
 * How much of what is free this account uses, by the server's limits whether or
 * not they are in force yet (support that ended lately): null where nothing is
 * limited, else `{ trackers, boards }`, each null for no limit or
 * `{ limit, count, used, over }`. `trackers.marks` is the trackers that fill
 * the free ones, oldest first, as the limit keeps them.
 */
export function usageOf({ trackers, dashboards, participations } = {}, { limits, did, over } = {}) {
  if (!limits) return null
  const part = (limit, count) => ({ limit, count, used: Math.min(count, limit), over: Math.max(0, count - limit) })
  const counted = limits.trackers === null ? [] : countedTrackers(trackers, challengeTrackers(participations, did, over))
  return {
    trackers: limits.trackers === null ? null : { ...part(limits.trackers, counted.length), marks: counted.slice(0, limits.trackers) },
    boards: limits.boards === null ? null : part(limits.boards, (dashboards || []).length),
  }
}

const many = (n, one, more = `${one}s`) => `${n} ${n === 1 ? one : more}`

/** "7 of 10 active trackers", or past the limit what there is and how many of them take nothing: "13 active trackers, 3 read only". */
export function trackersUsedWords(t) {
  if (!t) return ''
  return t.over ? `${many(t.count, 'active tracker')}, ${t.over} read only` : `${t.count} of ${many(t.limit, 'active tracker')}`
}

/** "1 of 2 custom boards", past it "3 custom boards, 1 view only"; '' where none are free (the point above says they come with support). */
export function boardsUsedWords(b) {
  if (!b || b.limit === 0) return ''
  return b.over ? `${many(b.count, 'custom board')}, ${b.over} view only` : `${b.count} of ${many(b.limit, 'custom board')}`
}

/**
 * The free limits' reading in one line, for the sheet and the card. `pending`:
 * the limits aren't in force yet (support that ended lately), so nothing is
 * read only and the line is what there is to fit ("13 active trackers · 3
 * custom boards"), beside the sentence that says what will be kept.
 */
export function usageWords(usage, { pending = false } = {}) {
  const parts = pending
    ? [usage?.trackers && many(usage.trackers.count, 'active tracker'), usage?.boards && many(usage.boards.count, 'custom board')]
    : [trackersUsedWords(usage?.trackers), boardsUsedWords(usage?.boards)]
  return parts.filter(Boolean).join(' · ')
}

/* ---- the pitch ---- */

/**
 * The sheet's first words: how the app is paid for, for everyone. Never "No
 * ads" as the opening, which reads as something support buys (the owner,
 * 2027-01-01): nobody is shown an ad, supporter or not. The privacy policy
 * makes the promise (constants/legal.js; check-support holds the two together).
 */
export const SUPPORT_LEDE = `${APP_NAME} is paid for by the people who use it, not by ads or by selling your data.`

/** The card's line where nothing is limited. */
export const SUPPORT_CARD_LINE = 'Paid for by the people who use it, not by ads.'

/**
 * What support gives, as the sheet's points: `[{ id, words }]`; `room` only
 * where something is limited, `groups` only where a supporter may have more
 * groups (`groups`, how many: groupRoom.js#supporterGroups).
 */
export function supportPoints(limits, groups = null) {
  const more = [limits?.trackers == null ? null : 'active trackers', limits?.boards == null ? null : 'custom boards'].filter(Boolean)
  return [
    more.length ? { id: 'room', words: `As many ${more.join(' and ')} as you like` } : null,
    groups ? { id: 'groups', words: `Start up to ${groups} groups, with no wait` } : null,
    { id: 'badge', words: 'A supporter badge beside your name' },
  ].filter(Boolean)
}

/** For 30 days after support ends, the day the limits apply from ("30 January"), else ''. */
export function graceDay(reading, nowMs) {
  const until = graceEnds(reading)
  if (!reading?.limits || until === null || nowMs >= until) return ''
  return new Date(until).toLocaleDateString('en-GB', { day: 'numeric', month: 'long' })
}

/** The card's line in those 30 days. */
export const graceCardWords = (day, via) => `${endedWords(via)} The free limits apply from ${day}.`

/**
 * The card on You and Settings, as a model: `{ line, price, grace }`. `line` is
 * how much of what is free is used, the day the limits come back, or what
 * support is for where nothing is limited.
 */
export function supportCard({ reading, usage, prices }, nowMs, locale) {
  const day = graceDay(reading, nowMs)
  return {
    line: day ? graceCardWords(day, reading.via) : usageWords(usage) || SUPPORT_CARD_LINE,
    price: cardPriceWords(prices, locale),
    grace: !!day,
  }
}

/* ---- where it is offered ---- */

/**
 * Who is shown what (D-47). `supporter`: one now, or by what this device kept
 * until this launch's read says (so a supporter is never shown the card while
 * it is out). `card`: the Support card on You and Settings and the sidebar's
 * link, for someone who isn't one, once something says so (a read this launch,
 * or a reading kept here), where there is a way to support. `row`: Settings'
 * own row, which a supporter keeps, since it is where support is changed.
 *
 *   isSupporter    the status read this launch says so
 *   wasSupporter   the reading kept on this device says so
 *   heard          a status has been read this launch
 *   kept           this device holds a reading
 *   showStripe, patreonUrl   the ways to support
 */
export function supportPlaces({ isSupporter = false, wasSupporter = false, heard = false, kept = false, showStripe = false, patreonUrl = '' } = {}) {
  const supporter = isSupporter || (!heard && wasSupporter)
  const offered = showStripe || !!patreonUrl
  // With no Stripe path there is no status to wait for.
  const known = heard || kept || !showStripe
  return { supporter, card: !supporter && offered && known, row: supporter }
}

/* ---- what a supporter has without paying (D-55, D-77) ---- */

/**
 * What stands for support where nobody pays: 'anisota' (an Anisota
 * membership), 'grant' (given by an admin) or 'invites' (earned by bringing
 * friends), from the status read this launch (`supporter`), else what this
 * device kept (`reading`); null for
 * support that is paid for, which the server names first.
 */
export function supportVia(supporter, reading) {
  const via = supporter ? supporter.source : reading?.via
  return via === 'anisota' || via === 'grant' || via === 'invites' ? via : null
}

/** The Support sheet's line for someone who has what support gives. */
export const thanksWords = (via) =>
  via === 'anisota'
    ? 'Everything a supporter has comes with your Anisota membership. Thank you.'
    : via === 'grant'
      ? 'You’ve been given everything a supporter has.'
      : via === 'invites'
        ? 'You’re a supporter because you brought friends here. Thank you.'
        : 'You’re a supporter. Thank you.'

/** Settings' Support the app row, for the same people. */
export const supportRowWord = (via) => (via === 'anisota' ? 'Anisota member' : via === 'grant' ? 'Full access' : 'Supporter')

/* ---- the sheet behind a supporter badge ---- */

/** The badge's name: what a screen reader hears and a pointer resting on it reads. */
export const SUPPORTER_BADGE_NAME = 'Supporter'

const BADGE_COMES = {
  anisota: 'This badge comes with your Anisota membership.',
  grant: 'This badge comes with the full access you were given.',
  invites: 'You earned this badge by bringing friends here.',
}

/**
 * What the sheet behind a supporter badge says (D-47): whose badge it is, what
 * it means, and the one thing to do there. `own` for your own badge (`via` how
 * you came by it, supportVia: others are never told, and can't be),
 * `viewerSupports` when the person looking is a supporter, `offered` when they
 * could become one here (signed in, and Stripe or Patreon set up).
 *   { title, lede, line, action: 'support' | 'yours' | null, actionLabel }
 */
export function supporterSheetWords({ name = '', own = false, via = null, viewerSupports = false, offered = false } = {}) {
  const who = String(name || '').trim()
  const title = SUPPORTER_BADGE_NAME
  if (own && via) return { title, lede: BADGE_COMES[via], line: SUPPORT_LEDE, action: null, actionLabel: '' }
  if (own) return { title, lede: `You support ${APP_NAME}. Thank you.`, line: SUPPORT_LEDE, action: 'yours', actionLabel: 'Your support' }
  const lede = viewerSupports ? `${who || 'This account'} supports ${APP_NAME}, as you do.` : `${who || 'This account'} supports ${APP_NAME}.`
  const action = !viewerSupports && offered ? 'support' : null
  return { title, lede, line: SUPPORT_LEDE, action, actionLabel: action ? 'Support the app' : '' }
}
