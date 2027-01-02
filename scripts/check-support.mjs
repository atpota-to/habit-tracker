#!/usr/bin/env node
/**
 * check-support: Support the app as it is offered (D-47): the Support card,
 * the sidebar's link and the Support sheet all go by utils/supportPitch.js,
 * and the prices they say are Stripe's, sent with the supporter status.
 *
 *   the prices     what the server's `prices` may be read as, and that it is
 *                  what backend/lib/stripe.js#priceOf makes of a Stripe price
 *   the words      an amount in each kind of currency, a period, what a year
 *                  saves, the plans, the button, the line under them
 *   what is free   how much of the free limits an account uses, and its line
 *   the pitch      the points, the lede held to the privacy policy, the card
 *   who sees what  the card, the sidebar's link, Settings' row
 *   the service    services/supporterService.js#fetchSupportInfo carrying the
 *                  prices, and the screens reading the model, not their own
 *
 *   node scripts/check-support.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'UTC'

import fs from 'node:fs'
import path from 'node:path'
import Module, { createRequire } from 'node:module'
import { fileURLToPath } from 'node:url'
import * as P from '../src/utils/supportPitch.js'
import { supportWords, withoutSupportWords } from '../src/utils/limits.js'
import { PRIVACY } from '../src/constants/legal.js'
import { PRICE_SETS, pricesOf } from './preview/flags.mjs'

const ROOT = path.dirname(path.dirname(fileURLToPath(import.meta.url)))
const ME = 'did:plc:me'
const MIRA = 'did:plc:mira'
const DAY = 86400000

let failures = 0
function ok(cond, what) {
  if (!cond) {
    failures++
    console.error(`  ✗ ${what}`)
  }
}
const eq = (a, b, what) => ok(JSON.stringify(a) === JSON.stringify(b), `${what}: expected ${JSON.stringify(b)}, got ${JSON.stringify(a)}`)
async function group(name, fn) {
  const before = failures
  try {
    await fn()
  } catch (e) {
    ok(false, `threw ${e?.stack || e}`)
  }
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
}
const read = (rel) => fs.readFileSync(path.join(ROOT, rel), 'utf8')
/** The source without its comments (a header names what the code doesn't call). */
const code = (rel) => read(rel).replace(/^\s*\/\/.*$/gm, '').replace(/\/\*[\s\S]*?\*\//g, '').replace(/\{\s*\}/g, '{}')

const price = (amount, currency = 'usd', interval = 'month', more = {}) => ({ amount, currency, interval, count: 1, taxIncluded: false, ...more })
const USD = { monthly: price(500), yearly: price(5000, 'usd', 'year') }

/* ------------------------------------------------------------ the prices */

await group('the server’s prices: what may be worded, and what is left out', () => {
  eq(P.cleanPrices(USD), USD, 'both plans')
  eq(P.cleanPrices(null), null, 'none sent (Stripe not set up)')
  eq(P.cleanPrices(undefined), null, 'a backend from before prices')
  eq(P.cleanPrices('5'), null, 'not an object')
  eq(P.cleanPrices({}), null, 'no plan named')
  eq(P.cleanPrices({ weekly: price(100, 'usd', 'week') }), null, 'a plan the app doesn’t offer')
  eq(P.cleanPrices({ monthly: price(500) }), { monthly: price(500) }, 'one plan set up: the other stays absent')
  eq(P.cleanPrices({ monthly: null, yearly: null }), { monthly: null, yearly: null }, 'set up, and neither readable')
  for (const [bad, why] of [
    [price(0), 'free'],
    [price(-500), 'negative'],
    [price(4.5), 'not whole'],
    [price('500'), 'a string'],
    [price(500, 'USD'), 'an upper-case currency'],
    [price(500, 'dollars'), 'not a currency code'],
    [price(500, 'usd', 'fortnight'), 'an interval it can’t word'],
    [price(500, 'usd', 'month', { count: 0 }), 'no period'],
    [price(500, 'usd', 'month', { count: 1.5 }), 'half a period'],
  ])
    eq(P.cleanPrices({ monthly: bad }), { monthly: null }, `${why} is not a price`)
  eq(P.cleanPrices({ monthly: { amount: 500, currency: 'usd', interval: 'month' } }).monthly, price(500), 'no count is one; tax not said is not included')
  eq(P.cleanPrices({ monthly: price(500, 'usd', 'month', { taxIncluded: 'yes', extra: 1 }) }).monthly, price(500), 'only a true taxIncluded counts, and nothing else is kept')
})

await group('the server’s prices: what the backend makes of a Stripe price is what the app reads', () => {
  const requireCjs = createRequire(import.meta.url)
  const original = Module._load
  const stubs = { stripe: () => ({}), './supabase': { getSupabaseClient: () => null } }
  Module._load = function (request, ...rest) {
    return Object.prototype.hasOwnProperty.call(stubs, request) ? stubs[request] : original.call(this, request, ...rest)
  }
  let backend
  try {
    backend = requireCjs(path.join(ROOT, 'backend/lib/stripe.js'))
  } finally {
    Module._load = original
  }
  const stripePrice = (more = {}) => ({
    id: 'price_1',
    object: 'price',
    active: true,
    type: 'recurring',
    billing_scheme: 'per_unit',
    currency: 'usd',
    unit_amount: 500,
    tax_behavior: 'unspecified',
    transform_quantity: null,
    recurring: { interval: 'month', interval_count: 1, usage_type: 'licensed' },
    ...more,
  })
  eq(backend.priceOf(stripePrice()), price(500), 'a monthly price')
  eq(P.cleanPrices({ monthly: backend.priceOf(stripePrice()) }), { monthly: price(500) }, 'read by the app unchanged')
  eq(backend.priceOf(stripePrice({ currency: 'JPY', unit_amount: 600, tax_behavior: 'inclusive' })), price(600, 'jpy', 'month', { taxIncluded: true }), 'lower case, tax included')
  eq(backend.priceOf(stripePrice({ recurring: { interval: 'year', interval_count: 1, usage_type: 'licensed' }, unit_amount: 5000 })), price(5000, 'usd', 'year'), 'a yearly price')
  for (const [bad, why] of [
    [{ active: false }, 'archived'],
    [{ type: 'one_time', recurring: null }, 'paid once'],
    [{ billing_scheme: 'tiered', unit_amount: null }, 'tiered'],
    [{ unit_amount: null }, 'with no amount'],
    [{ unit_amount: 0 }, 'free'],
    [{ transform_quantity: { divide_by: 10, round: 'up' } }, 'sold by the pack'],
    [{ recurring: { interval: 'month', interval_count: 1, usage_type: 'metered' } }, 'metered'],
  ])
    eq(backend.priceOf(stripePrice(bad)), null, `a price ${why} is not said`)
  eq(backend.priceOf(null), null, 'nothing')
  // The harness's made-up prices are prices the app reads whole.
  for (const [name, set] of Object.entries(PRICE_SETS)) if (set) eq(P.cleanPrices(set), set, `--prices ${name}`)
  eq(pricesOf('off', 'usd'), null, 'the fake status sends none where Stripe is off')
  eq(pricesOf('configured', null), PRICE_SETS.usd, 'and usd where nothing else is asked')
})

/* ------------------------------------------------------------- the words */

await group('an amount: each kind of currency, and the cents only where there are some', () => {
  eq(P.amountWords(price(500), 'en-US'), '$5', 'whole dollars')
  eq(P.amountWords(price(450), 'en-US'), '$4.50', 'with cents')
  eq(P.amountWords(price(4599), 'en-US'), '$45.99', 'with cents')
  eq(P.amountWords(price(500), 'en-GB'), '$5', 'the plain symbol for a reader in another country too, never "US$5"')
  ok(/^5\s\$$/.test(P.amountWords(price(500), 'fr-CA')), `in the reader’s own order: got ${P.amountWords(price(500), 'fr-CA')}`)
  eq(P.amountWords(price(500, 'cad'), 'en-US'), '$5', 'and for another dollar: Checkout names the currency')
  eq(P.amountWords(price(500, 'gbp'), 'en-GB'), '£5', 'pounds')
  eq(P.amountWords(price(600, 'jpy'), 'en-US'), '¥600', 'yen have no cents: 600 is 600')
  eq(P.amountWords(price(6000, 'krw'), 'en-US'), '₩6,000', 'nor won')
  eq(P.MINOR_UNITS('jpy'), 1, 'whole units')
  eq(P.MINOR_UNITS('kwd'), 1000, 'thousandths')
  eq(P.MINOR_UNITS('eur'), 100, 'hundredths')
  ok(/^KWD\s2$/.test(P.amountWords(price(2000, 'kwd'), 'en-US')), `dinars count in thousandths: got ${P.amountWords(price(2000, 'kwd'), 'en-US')}`)
  ok(/5,00/.test(P.amountWords(price(500, 'eur'), 'de-DE')) === false && /5/.test(P.amountWords(price(500, 'eur'), 'de-DE')), 'the reader’s own number format')
  ok(/4,50/.test(P.amountWords(price(450, 'eur'), 'de-DE')), 'a comma where the reader writes one')
})

await group('a period, a price, and what a year saves', () => {
  eq(P.periodWords({ interval: 'month' }), 'a month', 'a month')
  eq(P.periodWords({ interval: 'year', count: 1 }), 'a year', 'a year')
  eq(P.periodWords({ interval: 'month', count: 3 }), 'every 3 months', 'every third month')
  eq(P.periodWords({ interval: 'week', count: 2 }), 'every 2 weeks', 'every other week')
  eq(P.priceWords(USD.monthly, 'en-US'), '$5 a month', 'the monthly plan')
  eq(P.priceWords(USD.yearly, 'en-US'), '$50 a year', 'the yearly plan')
  eq(P.yearlySaving(USD), { months: 2 }, '$50 against twelve $5: two months')
  eq(P.savingWords({ months: 2 }), '2 months free', 'in words')
  eq(P.savingWords({ months: 1 }), '1 month free', 'one month')
  eq(P.yearlySaving({ monthly: price(450), yearly: price(4599, 'usd', 'year') }), { percent: 14 }, 'not whole months: a percentage, rounded down')
  eq(P.savingWords({ percent: 14 }), 'Save 14%', 'in words')
  eq(P.savingWords(null), '', 'nothing saved, nothing said')
  eq(P.yearlySaving({ monthly: price(500), yearly: price(6000, 'usd', 'year') }), null, 'a year that costs twelve months saves nothing')
  eq(P.yearlySaving({ monthly: price(500), yearly: price(7000, 'usd', 'year') }), null, 'nor one that costs more')
  eq(P.yearlySaving({ monthly: price(500), yearly: price(5999, 'usd', 'year') }), null, 'under one percent is not a saving')
  eq(P.yearlySaving({ monthly: price(500), yearly: price(5000, 'eur', 'year') }), null, 'two currencies can’t be compared')
  eq(P.yearlySaving({ monthly: price(500), yearly: price(5000, 'usd', 'year', { taxIncluded: true }) }), null, 'nor tax in one and not the other')
  eq(P.yearlySaving({ monthly: price(500, 'usd', 'week'), yearly: price(5000, 'usd', 'year') }), null, 'nor a plan that isn’t monthly')
  eq(P.yearlySaving({ monthly: price(500), yearly: price(5000, 'usd', 'year', { count: 2 }) }), null, 'nor one that isn’t a year')
  eq(P.yearlySaving({ monthly: price(500) }), null, 'one plan')
  eq(P.yearlySaving(null), null, 'no prices')
})

await group('the plans: a button each, and the line under them', () => {
  eq(P.plansOffered(null), ['monthly', 'yearly'], 'no prices: both, as before there were any')
  eq(P.plansOffered(USD), ['monthly', 'yearly'], 'both')
  eq(P.plansOffered({ yearly: USD.yearly }), ['yearly'], 'only the plan that is set up')
  eq(
    P.planButtons(USD, 'en-US'),
    [
      { plan: 'monthly', words: 'Support for $5 a month', sub: '', primary: true },
      { plan: 'yearly', words: 'Support for $50 a year', sub: '2 months free', primary: false },
    ],
    'a button for each plan says what pressing it costs, the monthly one the primary, the yearly one with what it saves',
  )
  eq(P.planButtons(null, 'en-US').map((b) => [b.words, b.sub, b.primary]), [['Support monthly', '', true], ['Support yearly', '', false]], 'no prices: each plan by name')
  eq(P.planButtons({ yearly: USD.yearly }, 'en-US'), [{ plan: 'yearly', words: 'Support for $50 a year', sub: '', primary: true }], 'one plan set up: one button, the primary, and no saving claimed')
  eq(P.planButtons({ monthly: null, yearly: USD.yearly }, 'en-US').map((b) => [b.words, b.sub]), [['Support monthly', ''], ['Support for $50 a year', '']], 'one price unreadable: its plan by name, and no saving claimed')
  for (const prices of [USD, null, { yearly: USD.yearly }, { monthly: USD.monthly }, { monthly: null, yearly: null }])
    eq(P.planButtons(prices).filter((b) => b.primary).length, 1, `one primary whatever is offered: ${JSON.stringify(prices)}`)
  // A plan in a list under the fold of a phone's sheet was never seen (the owner, 2027-01-01).
  ok(!('planChoices' in P) && !('firstPlan' in P), 'there is no plan to pick before a button')
  eq(P.supportButtonWords('monthly', USD, 'en-US'), 'Support for $5 a month', 'a button says what it costs')
  eq(P.supportButtonWords('yearly', USD, 'en-US'), 'Support for $50 a year', 'each plan its own')
  eq(P.supportButtonWords('monthly', null), 'Support monthly', 'no price: the plan')
  eq(P.supportButtonWords('yearly', { monthly: USD.monthly, yearly: null }), 'Support yearly', 'no price for this plan')
  eq(P.checkoutNote(USD), 'Stop any time in Settings. Tax may be added at checkout.', 'prices before tax say so')
  eq(P.checkoutNote({ monthly: price(600, 'jpy', 'month', { taxIncluded: true }) }), 'Stop any time in Settings.', 'a price with tax in it')
  eq(P.checkoutNote({ monthly: price(600, 'jpy', 'month', { taxIncluded: true }), yearly: USD.yearly }), 'Stop any time in Settings. Tax may be added at checkout.', 'tax left out of either price says so')
  eq(P.checkoutNote(null), 'Checkout shows the price before you pay, and you can stop any time.', 'no price: Checkout shows it')
  eq(P.checkoutNote({ monthly: null, yearly: USD.yearly }), 'Checkout shows the price before you pay, and you can stop any time. Tax may be added at checkout.', 'a button with no price: Checkout shows it, and the price that is said is before tax')
  eq(P.cardPriceWords(USD, 'en-US'), '$5 a month', 'the card: the least to pay at once')
  eq(P.cardPriceWords({ monthly: null, yearly: USD.yearly }, 'en-US'), '$50 a year', 'or the plan there is')
  eq(P.cardPriceWords(null), '', 'or nothing')
})

/* ----------------------------------------------------------- what is free */

const iso = (n) => new Date(Date.UTC(2026, 0, 1) + n * DAY).toISOString()
const tr = (rkey, day, more = {}) => ({ uri: `at://${ME}/app.ethogram.number/${rkey}`, rkey, value: { name: rkey, createdAt: iso(day), ...more } })
const board = (rkey, day) => ({ uri: `at://${ME}/app.ethogram.dashboard/${rkey}`, rkey, value: { title: rkey, createdAt: iso(day) } })
const LIMITS = { trackers: 10, boards: 2 }

await group('how much of what is free an account uses', () => {
  const seven = Array.from({ length: 7 }, (_, i) => tr(`t${i}`, 7 - i))
  const u = P.usageOf({ trackers: seven, dashboards: [board('b', 1)], participations: [] }, { limits: LIMITS, did: ME, over: new Set() })
  eq([u.trackers.limit, u.trackers.count, u.trackers.used, u.trackers.over], [10, 7, 7, 0], 'seven of ten')
  eq(u.trackers.marks.map((t) => t.rkey), ['t6', 't5', 't4', 't3', 't2', 't1', 't0'], 'the slots fill oldest first, as the limit keeps them')
  eq(u.boards, { limit: 2, count: 1, used: 1, over: 0 }, 'one board of two')
  eq(P.usageWords(u), '7 of 10 active trackers · 1 of 2 custom boards', 'the line')

  const thirteen = Array.from({ length: 13 }, (_, i) => tr(`t${String(i).padStart(2, '0')}`, i))
  const over = P.usageOf({ trackers: thirteen, dashboards: [board('a', 1), board('b', 2), board('c', 3)] }, { limits: LIMITS, did: ME })
  eq([over.trackers.count, over.trackers.used, over.trackers.over, over.trackers.marks.length], [13, 10, 3, 10], 'thirteen: ten in use, three past it')
  eq(P.usageWords(over), '13 active trackers, 3 read only · 3 custom boards, 1 view only', 'past both limits')
  eq(P.usageWords(over, { pending: true }), '13 active trackers · 3 custom boards', 'limits not in force yet: only what there is')

  const archived = [...seven, tr('old', 0, { archivedAt: iso(20) })]
  eq(P.usageOf({ trackers: archived }, { limits: LIMITS, did: ME }).trackers.count, 7, 'an archived tracker isn’t counted')
  const joined = [...seven, tr('race', 30)]
  const parts = [{ value: { joinedVia: 'clone', tracker: joined[7].uri, challenge: `at://${MIRA}/app.ethogram.challenge/c1` } }]
  eq(P.usageOf({ trackers: joined, participations: parts }, { limits: LIMITS, did: ME, over: new Set() }).trackers.count, 7, 'nor one made for someone else’s challenge while it runs')
  eq(P.usageOf({ trackers: joined, participations: parts }, { limits: LIMITS, did: ME, over: new Set([`at://${MIRA}/app.ethogram.challenge/c1`]) }).trackers.count, 8, 'until it is over')

  eq(P.usageOf({ trackers: seven }, { limits: null, did: ME }), null, 'nothing limited, nothing counted')
  eq(P.usageOf({ trackers: seven, dashboards: [board('b', 1)] }, { limits: { trackers: null, boards: 2 }, did: ME }).trackers, null, 'no limit on trackers')
  eq(P.usageWords(P.usageOf({ trackers: seven, dashboards: [board('b', 1)] }, { limits: { trackers: null, boards: 2 }, did: ME })), '1 of 2 custom boards', 'only the boards’ line')
  eq(P.usageWords(P.usageOf({ trackers: seven, dashboards: [] }, { limits: { trackers: 10, boards: 0 }, did: ME })), '7 of 10 active trackers', 'no free boards: the point says they come with support')
  eq(P.trackersUsedWords({ limit: 1, count: 1, used: 1, over: 0 }), '1 of 1 active tracker', 'one')
  eq(P.usageWords(null), '', 'no usage, no line')

  eq([P.slotColumns(10), P.slotColumns(12), P.slotColumns(13), P.slotColumns(20), P.slotColumns(24)], [10, 12, 7, 10, 12], 'one row to twelve, then two even rows')
  ok(P.SLOTS_MAX >= 12 && P.slotColumns(P.SLOTS_MAX) <= 12, 'never more than twelve across')
})

/* -------------------------------------------------------------- the pitch */

await group('what support gives, and the promise behind the first words', () => {
  eq(P.supportPoints(LIMITS).map((p) => p.id), ['room', 'badge'], 'room, then the badge')
  eq(P.supportPoints(LIMITS)[0].words, 'As many active trackers and custom boards as you like', 'both limits')
  eq(P.supportPoints({ trackers: 10, boards: null })[0].words, 'As many active trackers as you like', 'only what is limited')
  eq(P.supportPoints(LIMITS, 5).map((p) => p.id), ['room', 'groups', 'badge'], 'and groups, where they can be started (D-73)')
  eq(P.supportPoints(LIMITS, 5)[1].words, 'Start up to 5 groups, with no wait', 'how many')
  eq(P.supportPoints(null), [{ id: 'badge', words: 'A supporter badge beside your name' }], 'nothing limited: the badge alone')
  // One fact, one place: the points say what the old paragraph said, so the sheet no longer prints it.
  ok(supportWords(LIMITS).includes('as many active trackers and custom boards as you like'), 'the same promise the iOS sheet’s sentence makes')
  const sheet = code('src/screens/settings/SupportSheet.jsx')
  ok(!/\bsupportWords\b/.test(sheet), 'the sheet doesn’t also print the paragraph')
  // The lede is a promise, and the privacy policy is where it is made.
  const policy = JSON.stringify(PRIVACY)
  ok(/We don’t sell your data, show ads/.test(policy), 'the privacy policy says no ads and no selling of data')
  eq(P.SUPPORT_LEDE, 'Ethogram is paid for by the people who use it, not by ads or by selling your data.', 'the sheet’s first words say the same, as how the app is paid for')
  eq(P.SUPPORT_CARD_LINE, 'Paid for by the people who use it, not by ads.', 'and the card’s')
  // "No ads" up front reads as what support buys; nobody is shown one, supporter or not.
  for (const words of [P.SUPPORT_LEDE, P.SUPPORT_CARD_LINE]) ok(!/^no ads/i.test(words) && !/ad[- ]free|without ads|remove/i.test(words), `never a perk: ${words}`)
  ok(!P.supportPoints(LIMITS).some((p) => /\bads?\b/i.test(p.words)), 'and no ads is never among what support gives')
  for (const words of [P.SUPPORT_LEDE, P.SUPPORT_CARD_LINE, P.graceCardWords('30 January'), ...P.supportPoints(LIMITS).map((p) => p.words), P.checkoutNote(USD), P.checkoutNote(null), P.checkoutNote({ monthly: null, yearly: USD.yearly })])
    ok(!/[—!]/.test(words), `no dash or exclamation mark: ${words}`)
})

await group('the card: its line, its price, and support that ended', () => {
  const now = Date.UTC(2026, 11, 31, 12)
  const reading = { limits: LIMITS, active: false, endedAt: null }
  const usage = P.usageOf({ trackers: [tr('a', 1), tr('b', 2)], dashboards: [] }, { limits: LIMITS, did: ME })
  eq(P.supportCard({ reading, usage, prices: USD }, now, 'en-US'), { line: '2 of 10 active trackers · 0 of 2 custom boards', price: '$5 a month', grace: false }, 'limits in force: how much is used')
  eq(P.supportCard({ reading: { limits: null, active: false, endedAt: null }, usage: null, prices: null }, now), { line: P.SUPPORT_CARD_LINE, price: '', grace: false }, 'nothing limited: what support is for')
  const ended = { limits: LIMITS, active: false, endedAt: new Date(now - 10 * DAY).toISOString() }
  eq(P.graceDay(ended, now), '20 January', 'ended ten days ago: the limits come back thirty days after')
  eq(P.supportCard({ reading: ended, usage, prices: USD }, now, 'en-US').line, 'Your support has ended. The free limits apply from 20 January.', 'the card says from when')
  ok(P.supportCard({ reading: ended, usage, prices: USD }, now).grace, 'and that it is in those days')
  ok(withoutSupportWords(ended, now).includes('From 20 January'), 'the same day the sheet’s sentence names')
  eq(P.graceDay(ended, now + 21 * DAY), '', 'past the thirty days: in force')
  eq(P.graceDay({ ...ended, active: true }, now), '', 'a supporter has no such day')
  eq(P.graceDay({ limits: null, active: false, endedAt: ended.endedAt }, now), '', 'nor an account nothing limits')
  eq(P.graceDay(null, now), '', 'nor one with no reading')
})

/* ---------------------------------------------------------- who sees what */

await group('who is shown the card, the link and the row', () => {
  const at = (more) => P.supportPlaces({ showStripe: true, patreonUrl: '', ...more })
  eq(at({ heard: true }), { supporter: false, card: true, row: false }, 'not a supporter, the status read: the card')
  eq(at({ heard: true, isSupporter: true }), { supporter: true, card: false, row: true }, 'a supporter: the row, where support is changed')
  eq(at({}), { supporter: false, card: false, row: false }, 'nothing known yet (a first launch here): neither, rather than a card a supporter would see go')
  eq(at({ kept: true }), { supporter: false, card: true, row: false }, 'a reading kept from before says not a supporter: the card at once')
  eq(at({ kept: true, wasSupporter: true }), { supporter: true, card: false, row: true }, 'kept as a supporter: the row until the read says (offline too)')
  eq(at({ kept: true, wasSupporter: true, heard: true }), { supporter: false, card: true, row: false }, 'the read says it ended: the card')
  eq(P.supportPlaces({ heard: true, showStripe: false, patreonUrl: '' }), { supporter: false, card: false, row: false }, 'no way to support: nothing')
  eq(P.supportPlaces({ showStripe: false, patreonUrl: 'https://patreon.example/app' }).card, true, 'Patreon alone: no status to wait for')
  eq(P.supportPlaces({ heard: true, isSupporter: true, showStripe: false, patreonUrl: '' }).row, true, 'a supporter keeps the row whatever is offered')
  eq(P.supportPlaces(), { supporter: false, card: false, row: false }, 'nothing said')
})

await group('the sheet behind a supporter badge', () => {
  eq(P.SUPPORTER_BADGE_NAME, 'Supporter', 'the badge’s name')
  const w = (o) => P.supporterSheetWords(o)
  eq(w({ name: 'Mira Okafor', offered: true }), { title: 'Supporter', lede: 'Mira Okafor supports Ethogram.', line: P.SUPPORT_LEDE, action: 'support', actionLabel: 'Support the app' }, 'someone else’s, to someone who could support')
  eq(w({ name: 'Mira Okafor' }).action, null, 'signed out, or with nothing set up: it only says')
  eq(w({ name: 'Mira Okafor', viewerSupports: true, offered: true }), { title: 'Supporter', lede: 'Mira Okafor supports Ethogram, as you do.', line: P.SUPPORT_LEDE, action: null, actionLabel: '' }, 'to a supporter: no pitch')
  eq(w({ name: 'Alex Rivera', own: true, viewerSupports: true }), { title: 'Supporter', lede: 'You support Ethogram. Thank you.', line: P.SUPPORT_LEDE, action: 'yours', actionLabel: 'Your support' }, 'your own: thanks, and the way to change it')
  eq(w({ name: '  ' }).lede, 'This account supports Ethogram.', 'no name known')
  eq(w().lede, 'This account supports Ethogram.', 'nothing said')
  for (const o of [{ name: 'Mira', offered: true }, { own: true }, { name: 'Mira', viewerSupports: true }]) ok(!/[—!]/.test(JSON.stringify(w(o))), 'no dash, no exclamation mark')
  const sheet = code('src/screens/you/SupporterSheet.jsx')
  ok(/supporterSheetWords\(/.test(sheet) && /offered: !signedOut && places\.card/.test(sheet), 'the sheet’s words are the model’s, and nothing is offered signed out')
  ok(/words\.action === 'support'/.test(sheet) && /openSupport\(\)/.test(sheet), 'its one way on is the Support sheet')
  const overlays = code('src/app/overlays.js')
  ok(/export function openSupporter\(/.test(overlays) && !/OVERLAY_NEEDS_ACCOUNT = Object\.freeze\(\[[^\]]*'supporter'/.test(overlays), 'an overlay that acts as nobody, so a visitor’s press opens it too')
  ok(/lazy\(\(\) => loadChunk\(\(\) => import\('\.\.\/screens\/you\/SupporterSheet\.jsx'\)\)\)/.test(code('src/app/OverlayHost.jsx')), 'drawn lazily by the overlay host')
})

await group('the screens read the model', () => {
  const sheet = code('src/screens/settings/SupportSheet.jsx')
  for (const name of ['SUPPORT_LEDE', 'checkoutNote', 'planButtons', 'supportPoints', 'usageWords'])
    ok(new RegExp(`\\b${name}\\b`).test(sheet), `the sheet uses ${name}`)
  ok(/planButtons\(prices\)\.map/.test(sheet) && /onClick=\{\(\) => start\(b\.plan\)\}/.test(sheet) && /support\.support\(plan\)/.test(sheet), 'each plan’s button starts checkout for its own plan')
  ok(/variant=\{b\.primary \? 'primary' : 'secondary'\}/.test(sheet) && /sub=\{b\.sub \|\| undefined\}/.test(sheet), 'one of them the ink primary, the yearly one saying what it saves')
  ok(/busy=\{busy\}/.test(sheet) && /busyLabel="Opening checkout"/.test(sheet) && /disabled=\{!online \|\| \(support\.starting && !busy\)\}/.test(sheet), 'the one pressed is busy and the other waits; offline neither can be pressed')
  ok(!/ChoiceGroup|ChoiceCard|type="radio"|role="radio/.test(sheet), 'the plans are never a list to pick from')
  // The foot is always in view; the body scrolls, and on a phone a plan in it sat under the fold.
  const foot = sheet.slice(sheet.indexOf('const footer ='), sheet.indexOf('<ResponsiveSheet'))
  const body = sheet.slice(sheet.indexOf('<ResponsiveSheet'))
  ok(/planButtons\(prices\)/.test(foot) && /checkoutNote\(prices\)/.test(foot), 'the buttons and the line about stopping are the sheet’s foot')
  ok(!/planButtons|checkoutNote/.test(body), 'and never in the part that scrolls')
  ok((sheet.match(/<Button\b(?![^>]*variant=)/g) || []).length <= 2, 'at most one ink primary is written per branch of the foot')
  ok(!/\$\d|US\$|€|£/.test(sheet), 'no price is written into the sheet')
  const preview = sheet.slice(sheet.indexOf('function BadgePreview'), sheet.indexOf('function Pitch'))
  ok(/aria-hidden="true"/.test(preview) && /<SupporterBadge size="xs" still \/>/.test(preview), 'the badge preview is decoration, not a second badge to press: its point says it')
  const card = code('src/screens/you/SupportCard.jsx')
  ok(/places\.card/.test(card) && /openSupport\(\)/.test(card) && /aria-haspopup="dialog"/.test(card), 'the card is a button that opens the sheet, only where it is offered')
  ok(/card\.line/.test(card) && /card\.price/.test(card), 'its words are the model’s')
  const rows = code('src/screens/settings/SettingsRows.jsx')
  ok(/supportPlaces\.row\s*\?/.test(rows) && !/support\.showStripe \|\| support\.patreonUrl/.test(rows), 'Settings’ row is a supporter’s')
  const shell = code('src/app/Shell.jsx')
  ok(/useSupportPlaces\(\)\.card/.test(shell) && /!booting && offerSupport/.test(shell), 'the sidebar’s link goes by the same rule, and never while the app loads')
  // The link is on every page from 1000px: what decides it must ask the server
  // nothing of its own (LimitsWatcher already asks once at sign-in).
  const places = code('src/hooks/useSupportPitch.js')
  const placesFn = places.slice(places.indexOf('export function useSupportPlaces'), places.indexOf('export function useSupportPitch'))
  ok(/useSupportReading\(\)/.test(placesFn) && !/useSupportInfo\(\)/.test(placesFn) && !/useTrackers\(\)/.test(placesFn), 'and adds no request to a launch, nor a redraw to a log')
  const info = code('src/hooks/useSupportInfo.js')
  const readingFn = info.slice(info.indexOf('export function useSupportReading'), info.indexOf('export function useSupportInfo'))
  ok(!/useEffect|readStatus\(/.test(readingFn), 'the reading it goes by has no read of its own')
  const you = code('src/screens/you/You.jsx')
  const settings = code('src/screens/settings/Settings.jsx')
  ok(/<SupportCard /.test(you) && /<SupportCard /.test(settings), 'the card is on You and on Settings')
  ok(settings.indexOf('<SupportCard') < settings.indexOf('<SettingsRows'), 'first on Settings')
  const slots = code('src/screens/shared/TrackerSlots.jsx')
  ok(/aria-hidden="true"/.test(slots) && /labelAttr\(colorIdOf\(tracker\)/.test(slots) && !/--l-/.test(slots), 'the slots are decoration in each tracker’s colour, by its label')
  // The iOS app's sentences are utils/limits.js's, which this change leaves as they were.
  ok(/export function supportWords/.test(read('src/utils/limits.js')) && /export function withoutSupportWords/.test(read('src/utils/limits.js')), 'the sentences the iOS sheet is held to are still there')
})

/* ------------------------------------------------------------ the service */

let esbuild = null
try {
  esbuild = await import('esbuild')
} catch {
  console.log('the service carries the prices  (skipped: esbuild is not installed)')
}
if (esbuild) {
  const bundle = async (rel, stubs = {}) => {
    const plugin = {
      name: 'stubs',
      setup(build) {
        build.onResolve({ filter: /.*/ }, (args) => {
          const hit = Object.keys(stubs).find((k) => args.path.endsWith(k))
          return hit ? { path: hit, namespace: 'stub' } : undefined
        })
        build.onLoad({ filter: /.*/, namespace: 'stub' }, (args) => ({ contents: stubs[args.path], loader: 'js' }))
      },
    }
    const out = await esbuild.build({
      entryPoints: [path.join(ROOT, rel)],
      bundle: true,
      write: false,
      format: 'esm',
      platform: 'node',
      logLevel: 'silent',
      define: { 'import.meta.env': '{"VITE_BACKEND_URL":"https://bff.test"}', 'process.env.NODE_ENV': '"production"' },
      plugins: [plugin],
    })
    return import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
  }

  await group('the service carries the prices, and a failed read says none', async () => {
    const S = await bundle('src/services/supporterService.js', { './supabase.js': 'export const supabase = null' })
    const client = { sessionToken: 'tok' }
    const realFetch = globalThis.fetch
    let answer = null
    let asked = null
    globalThis.fetch = async (url, init) => {
      asked = { url, auth: init?.headers?.Authorization }
      return answer()
    }
    const json = (body, status = 200) => () => ({ ok: status >= 200 && status < 300, status, json: async () => body })
    try {
      answer = json({ success: true, stripeConfigured: true, supporter: null, limits: LIMITS, prices: USD, billing: [] })
      const info = await S.fetchSupportInfo(client)
      eq(asked, { url: 'https://bff.test/api/stripe/status', auth: 'Bearer tok' }, 'one read of the status, with the session')
      eq(info.prices, USD, 'the prices come with it')
      eq(info.groups, null, 'no group host: nothing about groups')
      answer = json({ success: true, stripeConfigured: true, supporter: null, limits: LIMITS, groups: { free: 1, supporters: 5 }, prices: USD, billing: [] })
      eq((await S.fetchSupportInfo(client)).groups, { free: 1, supporters: 5 }, 'how many groups each may have')
      ok(info.ok && info.stripeConfigured === true, 'an answered read')
      answer = json({ success: true, stripeConfigured: true, supporter: null, limits: LIMITS, billing: [] })
      eq((await S.fetchSupportInfo(client)).prices, null, 'a backend from before prices: none')
      answer = json({ success: true, stripeConfigured: false, supporter: null, prices: null })
      eq((await S.fetchSupportInfo(client)).prices, null, 'Stripe off: none')
      answer = json({ success: true, stripeConfigured: true, prices: { monthly: { amount: 'lots' }, yearly: USD.yearly } })
      eq((await S.fetchSupportInfo(client)).prices, { monthly: null, yearly: USD.yearly }, 'a price it can’t read is not said')
      answer = json({ success: false }, 503)
      const failed = await S.fetchSupportInfo(client)
      ok(!failed.ok && failed.prices === null, 'a 503 is unknown')
      answer = () => {
        throw new Error('offline')
      }
      ok(!(await S.fetchSupportInfo(client)).ok, 'a thrown fetch is unknown')
      eq((await S.fetchSupportInfo({})).prices, null, 'signed out: nothing asked')
    } finally {
      globalThis.fetch = realFetch
    }
  })

  await group('the hook keeps the last prices through a failed read', async () => {
    const H = await bundle('src/hooks/useSupportInfo.js', {
      'services/supporterService.js': `export const PATREON_URL = ''; export const stripeEnabled = true; export function startCheckout() {} export function openBillingPortal() {}
        export async function fetchSupportInfo() { return globalThis.__support() }`,
      'hooks/useAuth.js': 'export function useAuth() { return {} }',
      'state/toastStore.js': 'export function pushToast() {}',
    })
    const client = { session: { did: ME } }
    globalThis.__support = () => ({ ok: true, supporter: null, stripeConfigured: true, prices: USD })
    await H.readSupportStatus(client, { force: true })
    eq(H.getSupportSnapshot().prices, USD, 'read')
    globalThis.__support = () => ({ ok: false, supporter: null, stripeConfigured: null, prices: null })
    await H.readSupportStatus(client, { force: true })
    eq(H.getSupportSnapshot().prices, USD, 'a failed read keeps what was heard')
    await H.readSupportStatus({ session: { did: MIRA } }, { force: true })
    eq(H.getSupportSnapshot().prices, USD, 'for another account too: the plans cost everyone the same')
    globalThis.__support = () => ({ ok: true, supporter: null, stripeConfigured: false, prices: null })
    await H.readSupportStatus(client, { force: true })
    eq(H.getSupportSnapshot().prices, null, 'an answer with none clears them')
  })
}

if (failures) {
  console.error(`\n${failures} failed`)
  process.exit(1)
}
console.log('\ncheck-support: all passed')
