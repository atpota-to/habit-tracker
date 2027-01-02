// The harness's run-wide flags beyond the fixture (README.md "Flags"): the
// file-name suffix they add, the fake BFF's answers they change, the writes
// they record (--writes keeps them whole), --pds's people's PDS failing,
// --units's systems, --spaces off and what --variant private-fields needs
// (P8.3), the `choose:`, `--absent` and `--upload` steps (P8.6: files on
// a file input, the import sheet's) and the settle after a step; and signed out
// (--logged-out, P6.19) the names, screen keys and addresses the gate
// decides, the BFF's 401s and the fake /oauth/login with its sign-in nonce.
// Kept out of shoot.mjs so that file only gains the calls.

import { createHash } from 'node:crypto'
import { readFileSync, statSync } from 'node:fs'
import { basename, dirname, extname, join, relative, resolve, sep } from 'node:path'

// Which addresses a visitor who isn't signed in can read: the app's own
// predicates (P6.19, D-22), framework-free and importable from Node, so the
// harness names, expects and checks exactly what the gate draws.
import { signedOutView } from '../../src/app/gate.js'
import { publicPageOf } from '../../src/app/nav.js'
// What the OAuth trip puts on the way back and initialize() takes off the
// address (the sign-in's `signin` nonce among them), as the app reads them.
import { CALLBACK_PARAMS, readCallbackQuery } from '../../oauth-client-backend.js'
// The sample workout files --upload fixture:<name> builds for the run's own
// moment (P8.6): their names, and the builder.
import { SAMPLE_FILES, sampleFiles } from './fixtures/build.mjs'

/**
 * --spaces [on|off|early] (P8.3): `{ mode, next }`, `mode` 'on' (serve
 * atproto Spaces: the bare flag), 'off' (serve none, as a plain run does, and
 * say so: a device where spaces don't work, for --variant private-fields) or
 * 'early' (serve them to a sign-in whose grant lists only what the personal
 * space held before D-50), and `next` the index of the last word read. The
 * word is the flag's only when it is exactly one of them: a target is a path
 * or a shortcut, never either.
 */
export const SPACES_MODES = ['on', 'off', 'early']
export function parseSpaces(argv, i) {
  const word = argv[i + 1]
  if (SPACES_MODES.includes(word)) return { mode: word, next: i + 1 }
  return { mode: 'on', next: i }
}

/**
 * --updating [reload]: `{ mode, next }`, `mode` 'hold' (the bare flag: a new
 * build installing that never finishes, so the launch update gate holds the
 * boot screen) or 'reload' (it takes control once the hold says "Updating
 * the app": the gate reloads behind the boot screen, the build it loads
 * carries the words and dissolves into the app), and `next` the index of the
 * last word read. The word is the flag's only when it is exactly reload.
 */
export const UPDATING_MODES = ['reload']

export function parseUpdating(argv, i) {
  const word = argv[i + 1]
  if (UPDATING_MODES.includes(word)) return { mode: word, next: i + 1 }
  return { mode: 'hold', next: i }
}

/**
 * --variant private-fields keeps Ride's heart rates in the personal space,
 * so a run needs it served (--spaces) or said not to be (--spaces off):
 * the problem's words, or null. `variantFlags` is fixture.mjs's (what a
 * variant brings with it; an unknown variant is left for buildFixture to
 * refuse). --variant areas (P8.4) is never refused: its part is served
 * with --spaces and held in the snapshot with --spaces off, and without
 * either the variant changes nothing.
 */
export function privateFieldsProblem({ variant, spaces, spacesOff, variantFlags }) {
  if (!variant || spaces || spacesOff) return null
  let flags
  try {
    flags = variantFlags(variant)
  } catch {
    return null
  }
  if (!flags.has('private-fields')) return null
  return "--variant private-fields needs --spaces (its heart rates are parts in the personal space, which only --spaces serves), or --spaces off for a device where spaces don't work"
}

/**
 * --stripe <mode>: what the fake BFF's /api/stripe/status says. 'anisota' and
 * 'granted' have full access without paying (D-55), and 'anisota-ended' had it
 * until ten days ago; 'invites' earned it by bringing friends (D-78), and
 * 'invites-ended' had.
 */
export const STRIPE_MODES = ['off', 'configured', 'supporter', 'ended', 'appstore', 'appstore-ending', 'patreon', 'anisota', 'granted', 'anisota-ended', 'invites', 'invites-ended']
/** What each says of this account's support, as backend/lib/supporters.js#supporterUnion words it. */
const SUPPORT_OF = {
  supporter: { active: true, tier: 'monthly', source: 'stripe', sources: ['stripe'] },
  ended: { active: false, tier: 'monthly', source: 'stripe', sources: [] },
  appstore: { active: true, tier: 'yearly', source: 'apple', sources: ['apple'] },
  'appstore-ending': { active: true, tier: 'yearly', source: 'apple', sources: ['apple'] },
  patreon: { active: true, tier: null, source: 'patreon', sources: ['patreon'] },
  anisota: { active: true, tier: 'cocoon', source: 'anisota', sources: ['anisota'] },
  granted: { active: true, tier: 'member', source: 'grant', sources: ['grant'] },
  'anisota-ended': { active: false, tier: 'caterpillar', source: 'anisota', sources: [] },
  invites: { active: true, tier: null, source: 'invites', sources: ['invites'] },
  'invites-ended': { active: false, tier: null, source: 'invites', sources: [] },
}
const supportOf = (stripe, now) => {
  const s = SUPPORT_OF[stripe]
  return s ? { ...s, endedAt: s.active ? null : new Date(now.getTime() - 10 * 86400000).toISOString() } : null
}

/**
 * --access <mode>: this account keeps the list of people with full access
 * (D-55), and what /api/admin/access answers it.
 *   list    Alex and Mira are admins, Jonas, Priya and an account nobody knows
 *           have full access, and 12 come through Anisota
 *   alone   Alex is the only one on it, and the only admin
 *   denied  the status calls it no admin and the list is refused
 *   fail    an admin, and the list isn't answered
 */
export const ACCESS_MODES = ['list', 'alone', 'denied', 'fail']
export function accessAnswer(route, { http, postData, access, me, people, state }) {
  if (route !== '/api/admin/access' || !access) return null
  const say = (body, status = 200) => ({ status, contentType: 'application/json', body: JSON.stringify(body) })
  if (access === 'denied') return say({ success: false, error: 'NOT_ADMIN' }, 403)
  if (access === 'fail') return say({ success: false, error: 'UNAVAILABLE' }, 503)
  const list = (state.access ||= new Map([[me, 'admin'], ...(access === 'alone' ? [] : [[people.mira, 'admin'], [people.jonas, 'member'], [people.priya, 'member'], ['did:plc:previewnobodyknowsthis', 'member']])]))
  if (http === 'POST') {
    const b = JSON.parse(postData || '{}')
    if (b.role !== 'admin' && list.get(b.did) === 'admin' && [...list.values()].filter((r) => r === 'admin').length === 1) return say({ success: false, error: 'LAST_ADMIN' }, 409)
    if (b.role) list.set(b.did, b.role)
    else list.delete(b.did)
  }
  return say({ success: true, people: [...list].map(([did, role]) => ({ did, role })), anisota: access === 'alone' ? 0 : 12 })
}

/**
 * --usage <mode>: how much the app is used (D-71), and what /api/admin/usage
 * answers an admin. Made-up figures, the same for the same --now.
 *   year    a year of it, opens counted for the last three weeks
 *   new     its first week: opens counted since yesterday
 *   off     the database hasn't sql/040
 *   denied  not an admin
 *   fail    the figures aren't answered
 */
export const USAGE_MODES = ['year', 'new', 'off', 'denied', 'fail']
const two = (n) => String(n).padStart(2, '0')
const keyOfDay = (d) => `${d.getFullYear()}-${two(d.getMonth() + 1)}-${two(d.getDate())}`
export function usageAnswer(route, { usage, me, people = {}, now = new Date() }) {
  if (route !== '/api/admin/usage' || !usage) return null
  const say = (body, status = 200) => ({ status, contentType: 'application/json', body: JSON.stringify(body) })
  if (usage === 'denied') return say({ success: false, error: 'NOT_ADMIN' }, 403)
  if (usage === 'off') return say({ success: false, error: 'NOT_SET_UP' }, 503)
  if (usage === 'fail') return say({ success: false, error: 'UNAVAILABLE' }, 503)
  const back = (days) => keyOfDay(new Date(now.getFullYear(), now.getMonth(), now.getDate() - days))
  const first = back(usage === 'new' ? 6 : 330)
  const counted = back(usage === 'new' ? 1 : 20)
  // A bucket's figures: bigger the longer it is and the later, uneven from one to the next, and today's only part way.
  const row = (start, end, size, i, part) => {
    if (keyOfDay(end) < first) return null
    const age = Math.max(0, Math.round((now - start) / 86400000))
    const grown = usage === 'new' ? 0.5 : Math.max(0.12, 1 - age / 380)
    const n = (base, step) => Math.round(base * grown * part * (0.78 + (((i * step) % 9) / 20)))
    const people = Math.round(62 * grown * size.people * (0.9 + ((i * 5) % 7) / 34))
    return {
      d: keyOfDay(start),
      opened: keyOfDay(end) < counted ? null : people,
      logging: Math.round(people * 0.58),
      logs: n(148 * size.sum, 4),
      auto: n(39 * size.sum, 7),
      people: n(2.4 * size.sum, 2),
      trackers: n(6 * size.sum, 5),
      social: n(21 * size.sum, 4),
      challenges: Math.max(0, n(1.6 * size.sum, 7) - (size.sum === 1 && i % 3 ? 1 : 0)),
    }
  }
  const day = Array.from({ length: 56 }, (_, i) => {
    const d = new Date(now.getFullYear(), now.getMonth(), now.getDate() - i)
    return row(d, d, { people: 1, sum: 1 }, i + 1, i ? 1 : 0.6)
  })
  const monday = now.getDate() - ((now.getDay() + 6) % 7)
  const week = Array.from({ length: 27 }, (_, i) => {
    const d = new Date(now.getFullYear(), now.getMonth(), monday - 7 * i)
    return row(d, new Date(d.getFullYear(), d.getMonth(), d.getDate() + 6), { people: 1.9, sum: 6.6 }, i + 1, i ? 1 : 0.7)
  })
  const month = Array.from({ length: 24 }, (_, i) => {
    const d = new Date(now.getFullYear(), now.getMonth() - i, 1)
    return row(d, new Date(now.getFullYear(), now.getMonth() - i + 1, 0), { people: 3.1, sum: 28 }, i + 1, i ? 1 : 0.5)
  })
  const who = [people.mira, me, people.jonas, people.priya, people.sam, people.rowan, 'did:plc:previewnobodyknowsthis'].filter(Boolean)
  const top = (most) => who.map((did, i) => ({ did, logs: Math.max(1, Math.round(most / (i + 1) ** 0.7)), trackers: Math.max(1, 9 - i) }))
  const rows = (list) => list.filter(Boolean).reverse()
  return say({
    success: true,
    usage: { timeZone: 'America/New_York', today: keyOfDay(now), first, counted, totals: usage === 'new' ? { people: 36, trackers: 118, logs: 164 } : { people: 412, trackers: 2086, logs: 31240 }, day: rows(day), week: rows(week), month: rows(month), top: { day: top(9), week: top(41), month: top(168) } },
  })
}

// What goes on billing them in each (docs/design/account-deletion.md §9.2).
const BILLING_OF = {
  supporter: [{ provider: 'stripe', renews: true, until: null }],
  appstore: [{ provider: 'apple', renews: true, until: '2027-03-03T12:00:00.000Z' }],
  'appstore-ending': [{ provider: 'apple', renews: false, until: '2027-03-03T12:00:00.000Z' }],
  patreon: [{ provider: 'patreon', renews: null, until: null }],
}
export const billingOf = (stripe) => BILLING_OF[stripe] || []

/**
 * --prices <set>: what the same answer says each plan costs (D-47), as
 * backend/lib/stripe.js#planPrices words Stripe's prices. Without the flag a
 * backend that takes payments (--stripe, any mode but off) says `usd`.
 *   usd      $5 a month, $50 a year, tax on top ("2 months free")
 *   cents    $4.50 a month, $45.99 a year ("Save 14%")
 *   jpy      ¥600 a month, ¥6,000 a year, tax included (a currency with no cents)
 *   monthly  only the monthly plan is set up
 *   failed   both plans set up and neither price readable (Monthly, Yearly)
 *   none     a backend from before prices: no `prices` at all
 */
const price = (amount, currency, interval, taxIncluded = false) => ({ amount, currency, interval, count: 1, taxIncluded })
export const PRICE_SETS = {
  usd: { monthly: price(500, 'usd', 'month'), yearly: price(5000, 'usd', 'year') },
  cents: { monthly: price(450, 'usd', 'month'), yearly: price(4599, 'usd', 'year') },
  jpy: { monthly: price(600, 'jpy', 'month', true), yearly: price(6000, 'jpy', 'year', true) },
  monthly: { monthly: price(500, 'usd', 'month') },
  failed: { monthly: null, yearly: null },
  none: undefined,
}
export const PRICE_MODES = Object.keys(PRICE_SETS)
/** The `prices` the fake status carries: null where Stripe takes no payment, as the server says. */
export const pricesOf = (stripe, prices) => (stripe === 'off' ? null : PRICE_SETS[prices || 'usd'])

/**
 * --report <mode>: what the fake BFF's /moderation/report answers, so every
 * state of the report sheet can be shot: sent (the default: a stored
 * report), not-set-up (503 not_configured: nowhere to keep reports),
 * signed-out (401: the session has lapsed), rate-limited (429), error (500),
 * hold (no answer before the shot: Send stays busy).
 */
export const REPORT_MODES = ['sent', 'not-set-up', 'signed-out', 'rate-limited', 'error', 'hold']

/**
 * --terms <mode>: what the fake BFF says about the terms (D-40), so the step
 * that asks an account to accept them can be shot: accepted (this version is
 * kept: the app as ever, but from a backend that keeps acceptances), due
 * (none kept: the terms screen, and Agree and continue is kept), fail (due,
 * and the acceptance isn't kept: 503). Without the flag the backend keeps no
 * acceptances, as one from before sql/034, and nobody is asked.
 */
export const TERMS_MODES = ['accepted', 'due', 'fail']

/**
 * --email <mode>: a fake BFF that keeps addresses (D-41: capabilities.email),
 * and what /account/email answers: kept (an address, confirmed, both choices
 * off), news (kept, the newsletter on), unconfirmed, none (no address is
 * kept: the host gave none, or the sign-in is from before), fail (503).
 * With an address Settings gets its Email newsletter and Email notifications
 * rows, and with --terms due the terms screen its email line and the
 * newsletter's tick (the line alone with none or fail).
 */
export const EMAIL_MODES = ['kept', 'news', 'unconfirmed', 'none', 'fail']
/** The address the fake BFF shows. */
export const PREVIEW_EMAIL = 'alex@example.com'

const emailHeld = (email) => ['kept', 'news', 'unconfirmed'].includes(email)

/** What /oauth/session adds for --terms and --email; `state` remembers an acceptance. */
export function contactSession({ terms, email, state, version }) {
  const out = { capabilities: {} }
  if (terms) {
    out.capabilities.terms = true
    out.terms = { accepted: state.termsAccepted ?? (terms === 'accepted' ? version : 0) }
  }
  if (email) {
    out.capabilities.email = true
    out.email = { held: emailHeld(email) }
  }
  return out
}

/**
 * The fake BFF's /account/terms and /account/email, or null for any other
 * route. `state` remembers an acceptance and the two email choices.
 */
export function contactAnswer(route, { http, postData, terms, email, state }) {
  if (route !== '/account/terms' && route !== '/account/email') return null
  const json = (body, status = 200) => ({ status, contentType: 'application/json', body: JSON.stringify(body) })
  let b = {}
  try {
    b = JSON.parse(postData || '{}')
  } catch {}
  const held = emailHeld(email)
  if (route === '/account/terms') {
    if (!terms || terms === 'fail') return json({ success: false, code: 'not_configured' }, 503)
    state.termsAccepted = b.version
    // The newsletter's tick takes only where an address is kept.
    const news = b.news === true && held
    if (news) state.emailNews = true
    return json({ success: true, accepted: b.version, news })
  }
  if (!email || email === 'fail') return json({ success: false, error: 'UNAVAILABLE' }, 503)
  const choices = () => ({
    success: true,
    email: held ? PREVIEW_EMAIL : null,
    confirmed: held && email !== 'unconfirmed',
    news: held && (state.emailNews ?? email === 'news'),
    notifications: held && (state.emailNotify ?? false),
  })
  if (http === 'POST') {
    if (!held) return json({ success: false, error: 'NO_EMAIL' }, 409)
    if (typeof b.news === 'boolean') state.emailNews = b.news
    if (typeof b.notifications === 'boolean') state.emailNotify = b.notifications
  }
  return json(choices())
}

/** --bsky-profile: the account's own Bluesky bio, on the record and the public profile. */
export const BSKY_BIO = 'Runner, lifter, slow gardener.'

/**
 * --bsky-profile: the app.bsky.actor.profile record (rkey self) the harness
 * puts in the account's repo, so first run offers Use Bluesky and Import and
 * edit. No avatar or banner: the harness serves no image bytes.
 */
export function bskyProfileRecord(fixture) {
  return { $type: 'app.bsky.actor.profile', displayName: fixture.displayName, description: BSKY_BIO, createdAt: '2025-03-02T09:00:00.000Z' }
}

/**
 * --referrals <n>: how many people joined through the fixture account's link
 * (rows in trackerapp_referrals, from referral records in n crowd repos), so
 * the invites ladder's reached steps can be shot. 1 to REFERRALS_MAX.
 */
export const REFERRALS_MAX = 100
export function parseReferrals(spec) {
  const n = Number(String(spec || '').trim())
  if (!Number.isInteger(n) || n < 1 || n > REFERRALS_MAX) throw new Error(`--referrals ${spec}: want a whole number from 1 to ${REFERRALS_MAX}`)
  return n
}

/**
 * --invites <counted>[/<joined>]: what the same status answers about bringing
 * friends (D-78), as backend/lib/invites.js#invitesOf words it: so many count
 * of so many who joined (as many as count, without the second). Whoever
 * supports the app another way has what they earned waiting. Without the flag
 * the answer is a backend's with no sql/042: nothing is offered.
 */
export const INVITE_STEPS = [{ friends: 3, months: 3 }, { friends: 10, months: 12 }]
export const INVITES_MAX = 30
export function parseInvites(spec) {
  const m = /^(\d+)(?:\/(\d+))?$/.exec(String(spec || '').trim())
  const counted = m ? Number(m[1]) : NaN
  const joined = m?.[2] ? Number(m[2]) : counted
  if (!m || joined < counted || joined > INVITES_MAX) throw new Error(`--invites ${spec}: want <counted>[/<joined>], as 1/3 or 0, at most ${INVITES_MAX}`)
  return { counted, joined }
}
/** `friends`: who joined, as DIDs, from socialFixture.mjs#invitedBy. */
export function invitesOf(invites, { stripe, friends = [], now = new Date() }) {
  if (!invites) return undefined
  const { counted, joined } = invites
  const given = [...INVITE_STEPS].reverse().find((s) => counted >= s.friends)?.months || null
  const until = new Date(now)
  until.setUTCMonth(until.getUTCMonth() + (given || 0))
  const over = stripe === 'invites-ended'
  if (over) until.setTime(now.getTime() - 10 * 86400000)
  const other = !!SUPPORT_OF[stripe]?.active && stripe !== 'invites'
  return {
    steps: INVITE_STEPS,
    days: 3,
    joined,
    counted,
    given: other ? null : given,
    until: given && !other ? until.toISOString() : null,
    waiting: other ? given : null,
    granted: false,
    friends: friends.slice(0, joined).map((did, i) => ({ did, state: i < counted ? 'counted' : (i - counted) % 3 === 2 ? 'before' : 'started' })),
  }
}

/**
 * --share <Tracker>[:<trigger>]: that tracker posts to Bluesky as you log
 * (its `share` config on, every log, with the figure) and
 * preferences.autoShareEnabled is true, so the first auto-post's preview
 * (state/trackerStore.js#maybeAutoShare opens the composer before posting)
 * can be shot after logging it. The trigger is one of SHARE_TRIGGERS
 * (default cadence: every log).
 */
export const SHARE_TRIGGERS = ['cadence', 'goal', 'record', 'streak']
export function parseShare(spec) {
  const text = String(spec || '').trim()
  const m = /^(.*?)(?::([a-z]+))?$/.exec(text)
  const name = (m?.[1] || '').trim()
  const trigger = m?.[2] || 'cadence'
  if (!name || !SHARE_TRIGGERS.includes(trigger)) throw new Error(`--share ${spec}: want <Tracker>[:${SHARE_TRIGGERS.join('|')}] (--share Run, --share Run:goal)`)
  return { name, trigger }
}

/**
 * Applies --share to a freshly built fixture, in place: the tracker's record
 * (the fake PDS's row and the cold paint share the value object) gets
 * `share: { enabled, every: 1, includeStreak, trigger? }` (no `trigger` for
 * cadence, which is what the app reads as absent), and the preferences
 * singleton `autoShareEnabled: true`. Throws when the fixture has no tracker
 * of that name (the first-run variant has none).
 */
export function applyShare(fixture, share) {
  if (!share) return null
  const lower = (x) => String(x || '').trim().toLowerCase()
  const trackers = fixture?.snapshot?.trackers || []
  const t = trackers.find((x) => lower(x.value?.name) === lower(share.name))
  if (!t) throw new Error(`--share: no tracker named "${share.name}" in the fixture${trackers.length ? `. Have: ${trackers.map((x) => x.value?.name).join(', ')}` : ' (this variant has no trackers)'}`)
  t.value.share = { enabled: true, every: 1, includeStreak: true, ...(share.trigger !== 'cadence' ? { trigger: share.trigger } : {}) }
  const prefs = fixture.snapshot.preferences?.value
  if (prefs) prefs.autoShareEnabled = true
  return t
}

/**
 * --first-load <fail|hold>: the account's first load against the fake PDS
 * (the store's load(): every collection of its own repo, read with
 * com.atproto.repo.listRecords) goes wrong, so the loading and the
 * failed-first-load states can be shot:
 *   fail  the first read of each of the account's collections answers 503,
 *         as the BFF relays a PDS that isn't answering, so the store's first
 *         load fails (its entries read throws); every later read goes
 *         through, so Try again (the store's refresh) recovers;
 *   hold  every read of the account's collections is held open until the
 *         shot (then answered), so the first load never lands.
 * Either implies --cold (no snapshot to paint) unless --no-cold says otherwise.
 */
export const FIRST_LOAD_MODES = ['fail', 'hold']
export function parseFirstLoad(spec) {
  const mode = String(spec || '').trim()
  if (!FIRST_LOAD_MODES.includes(mode)) throw new Error(`--first-load ${spec}: want ${FIRST_LOAD_MODES.join(' | ')}`)
  return mode
}

/**
 * What --first-load does with one of the account's own reads: 'fail', 'hold',
 * or null to answer it as usual. `params` is the query (URLSearchParams or an
 * object), `did` the account's, `seen` a Set of the collections whose first
 * read has already failed (per target: shoot.mjs clears it as each one loads).
 * A read goes to the account's host first (`direct`, socialNet.mjs#OWN_PDS)
 * and is asked again through the fake BFF when that fails, so a collection's
 * first read has failed once the BFF's has.
 */
export function firstLoadAction(route, { xrpc, params, did, mode, seen, direct = false }) {
  if (!mode || (!direct && route !== '/oauth/proxy') || xrpc !== 'com.atproto.repo.listRecords') return null
  const get = (k) => (typeof params?.get === 'function' ? params.get(k) : params?.[k])
  if (get('repo') !== did) return null
  if (mode === 'hold') return 'hold'
  const collection = get('collection') || ''
  if (seen.has(collection)) return null
  if (!direct) seen.add(collection)
  return 'fail'
}

/**
 * The answer to a read --first-load fail fails: the fake BFF's for a PDS that
 * didn't answer, or (`direct`) what stands in front of that PDS.
 */
export function firstLoadFailure(direct = false) {
  if (direct) return { status: 503, contentType: 'text/html', headers: { 'access-control-allow-origin': '*' }, body: '<h1>503 Service Unavailable</h1>' }
  return json({ success: false, error: 'The PDS did not answer (preview --first-load fail)', code: 'UpstreamFailure' }, 503)
}

/**
 * --pds <error|hold>[:<who>]: the people's PDS (socialNet.mjs, the host every
 * repo a page reads directly lives on) goes wrong, so a page's failed and
 * loading states for someone else's records can be shot:
 *   error  every read answers 502, as a PDS that isn't answering behind its
 *          proxy (utils/trackerPage.js#remoteReadFailure reads it as failed,
 *          not missing);
 *   hold   no read answers before the shot (then answered).
 * With `:<who>` (a key, name, handle or DID; Alex too) only that person's
 * repo fails; with `:<method>` (listRecords, getRecord, describeRepo) only
 * that read, and `:<who>/<method>` both, so a page's entries can hold while
 * its record answers (shoot.mjs#pdsWho splits the method off `who`). The
 * account's own reads (its host and the fake BFF) are untouched. Needs the people's
 * repos served: --social or --logged-out (--all's signed-out rows).
 * `{ mode, who }`, `who` null for everyone.
 */
export const PDS_MODES = ['error', 'hold']
export function parsePds(spec) {
  const m = /^([a-z]+)(?::(.+))?$/.exec(String(spec || '').trim())
  if (!m || !PDS_MODES.includes(m[1])) throw new Error(`--pds ${spec}: want ${PDS_MODES.join(' | ')}, optionally :<who>, :<method> or :<who>/<method> (--pds error, --pds hold:mira, --pds hold:alex/listRecords)`)
  return { mode: m[1], who: m[2]?.trim() || null }
}

/**
 * --units <mode> (P8.1, D-24): which system the figures are read in.
 *   metric | imperial   the account's choice, preferences.units in the
 *                       fixture (signed out, where no account is read, the
 *                       device's language says it instead: en-GB, en-US);
 *   device:metric | device:imperial
 *                       only the device's language (en-GB, en-US), the
 *                       account's preferences.units left unset, so the app
 *                       reads the device's region (the Units row shows its
 *                       default and nothing is written).
 * `{ system, device }`.
 */
export const UNITS_MODES = ['metric', 'imperial', 'device:metric', 'device:imperial']
export function parseUnits(spec) {
  const text = String(spec || '').trim()
  if (!UNITS_MODES.includes(text)) throw new Error(`--units ${spec}: want metric | imperial | device:metric | device:imperial`)
  const device = text.startsWith('device:')
  return { system: device ? text.slice('device:'.length) : text, device }
}

// ------------------------------------------------------------- signed out

/**
 * --logged-out: a shot's base name. `/` is the landing (`landing-<query>`
 * with a query), `/sign-in` and `/create-account` their own pages, a public
 * page (app/gate.js#signedOutView says 'public': a profile, a tracker, a
 * challenge, a check-in) is `public-<name>`, and every other address, which
 * draws the sign-in there, `sign-in-<name>`. A name the target gave itself
 * (an --all row's) is kept as it is.
 */
export function signedOutName(name, path, { explicit = false } = {}) {
  if (explicit) return name
  if (path === '/') return 'landing'
  if (path === '/sign-in' || path === '/create-account') return path.slice(1)
  const view = signedOutView(path)
  return `${view === 'public' ? 'public' : view === 'landing' ? 'landing' : 'sign-in'}-${name}`
}

/**
 * The screen key an address must land on signed out
 * (main[data-screen]): the landing, Create an account, the public page's own
 * (app/nav.js#publicPageOf: 'profile', 'tracker', 'challenge', 'activity';
 * the three legal pages are screens of their own, named as their address),
 * or the sign-in.
 */
export function signedOutScreen(path) {
  const view = signedOutView(path)
  if (view !== 'public') return view
  const page = publicPageOf(path)
  return page === 'legal' ? /[a-z]+/i.exec(path)[0].toLowerCase() : page
}

/** Is `path` a page a visitor reads signed out (not the landing, Create an account or the sign-in)? */
export const isPublicPath = (path) => signedOutView(path) === 'public'

// An address (a path and its query) as a URL. Concatenated, not resolved, as
// oauth-client-backend.js#signIn builds its own: resolved, `//profile/x`
// would name a host called "profile".
const ADDRESS_BASE = 'http://preview.invalid'
const addressUrl = (path) => {
  const p = String(path ?? '')
  return new URL(p.startsWith('/') ? `${ADDRESS_BASE}${p}` : p, ADDRESS_BASE)
}

/**
 * Where a page loaded at `path` stays signed out, as
 * location.pathname + location.search: the same address less the params the
 * app takes off at boot, in its order: a `ref` with a value
 * (services/referralService.js#captureRefFromUrl), then, when any is there,
 * the OAuth trip's `session`, `did`, `signin` and `error`
 * (oauth-client-backend.js#initialize, through its own readCallbackQuery).
 * A signed-out page never redirects.
 */
export function landingAddress(path) {
  const u = addressUrl(path)
  // Taking a param off re-encodes the query, so only when there is one to
  // take, as the app does.
  if (u.searchParams.get('ref')) u.searchParams.delete('ref')
  const trip = readCallbackQuery(u.search)
  return u.pathname + (trip.found ? trip.search : u.search)
}

/** The session token an Authorization header carries ('Bearer <token>'), or null. */
export function bearerOf(headers = {}) {
  const h = headers.authorization || headers.Authorization || ''
  const m = /^Bearer\s+(\S+)$/.exec(String(h))
  return m ? m[1] : null
}

/** Is an HTTP method a write (anything but GET, HEAD and a preflight's OPTIONS)? */
export const isWriteMethod = (http) => !['GET', 'HEAD', 'OPTIONS'].includes(String(http || 'GET').toUpperCase())

const unauthorized = (body) => json(body, 401)

/**
 * What the real backend says to a request with no session, for the BFF
 * routes that need one, or null for a route that doesn't (/oauth/login,
 * /oauth/session, /oauth/logout, GET /push/config, which is public). Signed
 * out, a public page reads the owner's PDS and the AppView directly and
 * never needs these, so shoot.mjs answers with this AND records a problem:
 *   /oauth/proxy, /oauth/upload-blob          backend/api/oauth/*.js
 *   /moderation/report, /moderation/review    backend/api/moderation/*.js
 *   /spaces/read                              backend/api/spaces/read.js
 *   /api/stripe/*                             backend/api/stripe/*.js
 *   /api/admin/*                              backend/api/admin/*.js
 *   /push/* (not GET /push/config)            backend/api/push/*.js
 * `{ response, what }`: the 401 and a few words naming the call.
 */
export function signedOutRefusal(route, { http = 'GET', xrpc = '' } = {}) {
  const verb = String(http || 'GET').toUpperCase()
  if (route === '/oauth/proxy' || route === '/oauth/upload-blob') {
    return { response: unauthorized({ success: false, error: 'Missing or invalid authorization header' }), what: `${route}${xrpc ? ` (${xrpc})` : ''}` }
  }
  if (route === '/moderation/report' || route === '/moderation/review' || route === '/spaces/read' || route === '/api/stripe/status' || route === '/api/admin/access' || route === '/api/admin/groups' || route === '/api/admin/usage' || (route.startsWith('/push/') && !(route === '/push/config' && verb === 'GET'))) {
    return { response: unauthorized({ success: false, authenticated: false, error: 'Missing authorization' }), what: `${verb} ${route}` }
  }
  if (route.startsWith('/api/stripe/')) return { response: unauthorized({ error: 'Missing session token' }), what: `${verb} ${route}` }
  return null
}

/**
 * What your own PDS says of a repo it doesn't hold, asked through the BFF
 * (com.atproto.repo.* with someone else's `repo`): `{ error, code }`, or null
 * for yours, by DID or handle. Someone else's records come off their own PDS
 * (utils/didResolver.js#getRecordFromPds), which socialNet.mjs answers.
 */
export function foreignRepo(method, params, me) {
  const repo = params?.repo
  if (!repo || !/^com\.atproto\.repo\.(getRecord|listRecords|describeRepo)$/.test(method)) return null
  if (repo === me.did || repo.toLowerCase() === String(me.handle || '').toLowerCase()) return null
  return { error: `Could not find repo: ${repo}`, code: 'InvalidRequest' }
}

// The params the OAuth trip itself puts on the way back
// (oauth-client-backend.js#CALLBACK_PARAMS: `session`, `did`, the sign-in's
// `signin` nonce, `error`) and `ref`, which the app takes off at boot: none
// stays on the address. A redirect_uri the app sends carries none of them
// but the nonce its signIn() puts there
// (screens/auth/authWords.js#returnPathFor drops the rest).
export const TRIP_PARAMS = ['ref', ...CALLBACK_PARAMS]
const NONCE_PARAM = 'signin'

/**
 * The fake /oauth/login: the sign-in round trip with no account's host in
 * between. The real one sends the browser to the account's host and its
 * callback back to `redirect_uri`, its query kept, with `session` and `did`
 * added (backend/api/oauth/callback.js); this answers 302 to that address at
 * once, as the fixture account (any handle, or a host for Create an account,
 * signs in as it). `redirect_uri` must be on `origin`, as the backend's
 * isAllowedFrontend insists, and carries the sign-in's `signin` nonce
 * (oauth-client-backend.js#signIn), the only thing the app takes a token
 * with.
 * `{ response, problem, redirect }`: `problem` is a sentence when the request
 * is one the real backend would refuse (no handle, another origin) or the
 * app shouldn't send (a redirect_uri with no nonce, so the app would refuse
 * the token, or one that carries `ref` or the trip's other params);
 * `redirect` is the path + query the app asked to come back to, the nonce
 * included. `fail` (--sign-in fail): the account's host was told no, so it
 * comes back with `error` and nobody signed in.
 */
export function loginAnswer(params, { origin, token, did, fail = false }) {
  const get = (k) => (typeof params?.get === 'function' ? params.get(k) : params?.[k]) || ''
  const handle = get('handle')
  const raw = get('redirect_uri') || get('redirect_url')
  const refuse = (problem) => ({ response: json({ success: false, error: problem }, 400), problem, redirect: null })
  if (!handle) return refuse('the fake /oauth/login was sent no handle')
  let back
  try {
    back = new URL(raw)
  } catch {
    return refuse(`the fake /oauth/login was sent no usable redirect_uri (${JSON.stringify(raw)})`)
  }
  if (back.origin !== origin) return refuse(`the fake /oauth/login was sent a redirect_uri on another origin (${back.origin}, not ${origin})`)
  const redirect = back.pathname + back.search
  const carried = TRIP_PARAMS.filter((k) => k !== NONCE_PARAM && back.searchParams.has(k))
  const problems = [
    !back.searchParams.get(NONCE_PARAM) && `sign-in asked to come back to ${redirect} with no ${NONCE_PARAM} nonce (oauth-client-backend.js#signIn puts one on; without it the app refuses the token)`,
    carried.length && `sign-in asked to come back to ${redirect}, which carries ${carried.join(', ')} (returnPathFor drops them)`,
  ].filter(Boolean)
  if (fail) back.searchParams.set('error', 'access_denied')
  else {
    back.searchParams.set('session', token)
    back.searchParams.set('did', did)
  }
  return {
    response: { status: 302, contentType: 'text/plain', headers: { location: back.toString(), 'cache-control': 'no-store' }, body: '' },
    problem: problems.length ? problems.join('; ') : null,
    redirect,
    handle,
  }
}

// One path segment decoded, or as it is when its escape is malformed.
const decodeSegment = (seg) => {
  try {
    return decodeURIComponent(seg)
  } catch {
    return seg
  }
}

/**
 * An address as the router reads it, for comparing two: its path's segments
 * each decoded (so `/profile/did%3Aplc%3Ax`, which app/nav.js#profilePath
 * writes, is `/profile/did:plc:x`, which a shortcut names; an escaped `/`
 * stays inside its segment), and its query as it is.
 */
export function addressKey(at) {
  const s = String(at ?? '')
  const cut = s.search(/[?#]/)
  const path = cut < 0 ? s : s.slice(0, cut)
  return JSON.stringify([path.split('/').map(decodeSegment), cut < 0 ? '' : s.slice(cut)])
}

/**
 * --expect-path: why the address a page ended at is wrong, or null. `want`
 * is the address it must end at (pathname + search), compared segment by
 * segment decoded (addressKey); after a sign-in round trip none of
 * TRIP_PARAMS may be left on it either.
 */
export function addressProblem(at, { want = null, roundTrip = false } = {}) {
  if (roundTrip) {
    const left = TRIP_PARAMS.filter((k) => addressUrl(at).searchParams.has(k))
    if (left.length) return `back from signing in at ${at}, which still carries ${left.join(', ')}`
  }
  if (want != null && addressKey(at) !== addressKey(want)) return `ended at ${at}, wanted ${want}${roundTrip ? ' (back from signing in)' : ''}`
  return null
}

/**
 * The --absent step's name: `re:<pattern>` (or `re:/<pattern>/<flags>`) a
 * JavaScript regular expression the accessible name must match
 * (`re:^Follow\b` finds "Follow Mira Okafor", not "Following Mira Okafor.
 * Unfollow" or "212 followers"); `~<text>` a name containing it, any case
 * (Playwright's substring match); else exactly that name. `{ name, exact,
 * what }`: what Playwright's getByRole takes, and the words for a failure.
 */
export function absentName(arg) {
  const text = String(arg ?? '')
  if (text.startsWith('re:')) {
    const body = text.slice(3)
    const slashed = /^\/(.*)\/([a-z]*)$/s.exec(body)
    let re
    try {
      re = slashed ? new RegExp(slashed[1], slashed[2]) : new RegExp(body)
    } catch (e) {
      throw new Error(`--absent ${text}: not a regular expression (${e.message})`)
    }
    if (!re.source || re.source === '(?:)') throw new Error(`--absent ${text}: an empty pattern matches every name`)
    return { name: re, exact: undefined, what: `whose name matches ${re}` }
  }
  if (text.startsWith('~')) return { name: text.slice(1), exact: false, what: `whose name has "${text.slice(1)}"` }
  return { name: text, exact: true, what: `named "${text}"` }
}

/**
 * --limits <trackers>[/<boards>]: what the fake BFF says the app allows without
 * supporting it (D-43): `{ trackers, boards }`, null for no limit. "5/1" is
 * five active trackers and one custom board, "5" five trackers alone, "-/1"
 * one board alone.
 */
export function parseLimits(spec) {
  const m = /^(\d+|-)(?:\/(\d+|-))?$/.exec(String(spec || '').trim())
  const count = (v) => (v === undefined || v === '-' ? null : Number(v))
  const out = m && { trackers: count(m[1]), boards: count(m[2]) }
  if (!out || out.trackers === 0 || (out.trackers === null && out.boards === null)) throw new Error(`--limits ${spec}: want <trackers>[/<boards>], as 5/1, 5 or -/1`)
  return out
}

/**
 * What a run-wide flag appends to a file name, so shots with and without it
 * never overwrite each other: -accounts, -social, -appview-<mode>, -pds-<mode>[-<who>],
 * -unread, -referral, -referrals-<n>, -stripe-<mode>,
 * -limits-<trackers>-<boards> (`no` for no limit), -prices-<set>, -access-<mode>,
 * -hosted-groups-<mode>, -usage-<mode>,
 * -moderator, -moderated-<marks>,
 * -terms-<mode>, -feedback[-<mode>], -news[-<mode>] and -community[-<mode>] (bare for `open`), -email-<mode>, -bsky-profile,
 * -offline, -cold (alone) or -first-load-<mode>[-warm] (-warm with
 * --no-cold), -fail-writes-<kind>[-<collection>], -report-<mode> (any but
 * the default, sent), -share-<tracker>[-<trigger>], and last
 * -units-<system> or -units-device-<system> (--units) and -12h or -24h
 * (--time-format), so every suffix before them reads as it did. '' when none is on.
 */
export function flagSuffix(sc = {}) {
  const words = (s) => String(s).replace(/[^A-Za-z0-9]+/g, '-').replace(/^-+|-+$/g, '').toLowerCase()
  const fail = sc.failWrites && ['fail-writes', sc.failWrites.kind, sc.failWrites.collection && sc.failWrites.collection.replace(/[^A-Za-z0-9]+/g, '-')].filter(Boolean).join('-')
  const report = sc.report && sc.report !== 'sent' && `report-${sc.report}`
  const share = sc.share && ['share', words(sc.share.name), sc.share.trigger !== 'cadence' && sc.share.trigger].filter(Boolean).join('-')
  const pds = sc.pds && ['pds', sc.pds.mode, sc.pds.who && words(sc.pds.who)].filter(Boolean).join('-')
  const load = sc.firstLoad ? `first-load-${sc.firstLoad}${sc.cold ? '' : '-warm'}` : sc.cold && 'cold'
  const units = sc.units && ['units', sc.units.device && 'device', sc.units.system].filter(Boolean).join('-')
  return [
    sc.accounts && 'accounts',
    sc.spacesEarly && 'early',
    sc.social && 'social',
    sc.appview && `appview-${sc.appview}`,
    pds,
    sc.unread && 'unread',
    sc.referral && 'referral',
    sc.referrals && `referrals-${sc.referrals}`,
    sc.stripe && `stripe-${sc.stripe}`,
    sc.limits && `limits-${sc.limits.trackers ?? 'no'}-${sc.limits.boards ?? 'no'}`,
    sc.prices && `prices-${sc.prices}`,
    sc.access && `access-${sc.access}`,
    sc.hostedGroups && `hosted-groups-${sc.hostedGroups}`,
    sc.usage && `usage-${sc.usage}`,
    sc.terms && `terms-${sc.terms}`,
    sc.feedback && (sc.feedback === 'open' ? 'feedback' : `feedback-${sc.feedback}`),
    sc.news && (sc.news === 'open' ? 'news' : `news-${sc.news}`),
    sc.community && (sc.community === 'open' ? 'community' : `community-${sc.community}`),
    sc.email && `email-${sc.email}`,
    sc.moderator && 'moderator',
    sc.moderated && `moderated-${words(sc.moderated)}`,
    sc.bskyProfile && 'bsky-profile',
    sc.pictures && 'pictures',
    sc.offline && 'offline',
    sc.updating && (sc.updating === 'reload' ? 'updating-reload' : 'updating'),
    load,
    fail,
    report,
    share,
    units,
    sc.timeFormat,
  ]
    .filter(Boolean)
    .map((w) => `-${w}`)
    .join('')
}

/**
 * --fail-writes <5xx|4xx>[:<collection>]: `{ kind, collection }`. A 5xx is
 * transient (the outbox keeps the op queued and the app says it is syncing);
 * a 4xx is permanent (the outbox drops it, says so, and reloads). With a
 * collection, only writes to it fail: `4xx:app.bsky.feed.post` fails the
 * composer's post and nothing else.
 */
export function parseFailWrites(spec) {
  const m = /^(5xx|4xx)(?::([A-Za-z0-9.-]+))?$/.exec(String(spec || '').trim())
  if (!m) throw new Error(`--fail-writes ${spec}: want 5xx | 4xx, optionally :<collection> (4xx:app.bsky.feed.post)`)
  return { kind: m[1], collection: m[2] || null }
}

const WRITE_XRPC = /^com\.atproto\.(repo|space)\.(createRecord|putRecord|deleteRecord|applyWrites)$/

/**
 * The fake BFF's answer to a write --fail-writes fails, or null to let it
 * through: what the real BFF sends when the PDS refuses (`{ success: false,
 * error, code }`, the PDS's status).
 */
export function failedWrite(route, { http, xrpc, postData, failWrites }) {
  if (!failWrites || route !== '/oauth/proxy' || http === 'GET' || !WRITE_XRPC.test(xrpc || '')) return null
  let body = {}
  try {
    body = JSON.parse(postData || '{}')
  } catch {}
  const collections = [body.collection, ...(Array.isArray(body.writes) ? body.writes.map((w) => w?.collection) : [])].filter(Boolean)
  if (failWrites.collection && !collections.includes(failWrites.collection)) return null
  return failWrites.kind === '5xx'
    ? json({ success: false, error: 'The PDS did not answer (preview --fail-writes 5xx)', code: 'UpstreamFailure' }, 503)
    : json({ success: false, error: 'Record failed validation (preview --fail-writes 4xx)', code: 'InvalidRecord' }, 400)
}

const json = (body, status = 200, headers = {}) => ({
  status,
  contentType: 'application/json',
  headers: { 'cache-control': 'no-store', ...headers },
  body: body === undefined ? '' : JSON.stringify(body),
})

/**
 * The BFF routes these flags own, or null for shoot.mjs#handleBff's own:
 *   /api/stripe/status                with --stripe: off (not configured),
 *                                     configured (no subscription),
 *                                     supporter (an active monthly one),
 *                                     ended (that one, over ten days ago) or
 *                                     appstore (an active yearly one bought
 *                                     in the iOS app, none through Stripe),
 *                                     appstore-ending (that one, cancelled)
 *                                     or patreon (a patron)
 *                                     and, with --prices, what each plan
 *                                     costs (PRICE_SETS; `usd` without it)
 *                                     and, with --invites, what bringing
 *                                     friends has earned (invitesOf)
 *   /api/stripe/create-checkout-session, /api/stripe/create-portal-session
 *                                     a form POST the app navigates with:
 *                                     answered 204, so the page stays put
 *                                     (the dummy Stripe URL is only recorded)
 *   /oauth/upload-blob                a blob ref with a CID of its own per
 *                                     upload (two photos never share one)
 *   /oauth/proxy writes               with --fail-writes: 503 or 400, as the
 *                                     real BFF relays a PDS refusal
 *   /moderation/report                with --report: what
 *                                     backend/api/moderation/report.js
 *                                     answers in that state (hold is
 *                                     shoot.mjs's: the request is held)
 * `state` is per browser context ({ blobs: 0 }).
 */
export function bffExtra(route, { http, xrpc = '', postData, query = null, stripe, groups = false, limits = null, prices = null, invites = null, friends = [], access = null, now = new Date(), failWrites = null, report = null, state }) {
  const failed = failedWrite(route, { http, xrpc, postData, failWrites })
  if (failed) return failed
  const refused = route === '/moderation/report' && http === 'POST' ? reportAnswer(report) : null
  if (refused) return refused
  if (route === '/api/stripe/status' && stripe) {
    return json({
      success: true,
      authenticated: true,
      stripeConfigured: stripe !== 'off',
      appStoreConfigured: stripe.startsWith('appstore'),
      supporter: supportOf(stripe, now),
      admin: !!access && access !== 'denied',
      ...(limits ? { limits } : {}),
      // JSON leaves an undefined `prices` out: the answer of a backend from before them.
      groups: groups ? { free: 1, supporters: 5 } : null,
      prices: pricesOf(stripe, prices),
      invites: invitesOf(invites, { stripe, friends, now }),
      billing: billingOf(stripe),
    })
  }
  if ((route === '/api/stripe/create-checkout-session' || route === '/api/stripe/create-portal-session') && http === 'POST') {
    return { status: 204, contentType: 'text/plain', headers: { 'x-preview-redirect': stripeUrl(route, postData) }, body: '' }
  }
  // A photo on a private entry (D-50): the bytes this run uploaded.
  if (route === '/spaces/blob') {
    const photo = state.photos?.get(query?.get('cid'))
    return photo ? { status: 200, contentType: photo.type, body: photo.bytes } : json({ success: false, error: 'Blob not found', code: 'BlobNotFound' }, 400)
  }
  if (route === '/oauth/upload-blob') {
    let b = {}
    try {
      b = JSON.parse(postData || '{}')
    } catch {}
    const n = ++state.blobs
    const bytes = Buffer.from(String(b.blob || ''), 'base64')
    const digest = createHash('sha256').update(bytes).update(`#${n}`).digest('hex')
    const cid = `bafkreipreview${digest.slice(0, 40)}`
    ;(state.photos ||= new Map()).set(cid, { bytes, type: b.encoding || 'image/jpeg' })
    return json({ success: true, data: { blob: { $type: 'blob', ref: { $link: cid }, mimeType: b.encoding || 'image/jpeg', size: bytes.length || 1 } } })
  }
  return null
}

// The real endpoint's answer for a --report mode it refuses in, or null (sent,
// hold, none: shoot.mjs#handleBff stores it as before).
function reportAnswer(mode) {
  switch (mode) {
    case 'not-set-up':
      return json({ success: false, code: 'not_configured', error: 'Reporting is not set up here' }, 503)
    case 'signed-out':
      return json({ success: false, authenticated: false }, 401)
    case 'rate-limited':
      return json({ success: false, code: 'rate_limited', error: 'Too many reports. Try again later.' }, 429)
    case 'error':
      return json({ success: false, error: 'Could not save report' }, 500)
    default:
      return null
  }
}

function stripeUrl(route, postData) {
  const plan = new URLSearchParams(postData || '').get('plan') || 'monthly'
  return route.endsWith('create-checkout-session') ? `https://checkout.stripe.test/c/pay/preview_${plan}` : 'https://billing.stripe.test/p/session/preview'
}

const clip = (s, n = 600) => (s.length > n ? `${s.slice(0, n)}…` : s)

// The fields a privacy check reads, printed whole ahead of the clipped
// record: who sees it (visibility, engagement), where it came from (source),
// where it goes (space) and what it points at (subject, subjectDid).
const KEY_FIELDS = ['visibility', 'engagement', 'source', 'space', 'subject', 'subjectDid']
const keyFields = (record) =>
  record && typeof record === 'object'
    ? [
        ...KEY_FIELDS.filter((k) => record[k] !== undefined).map((k) => `${k}=${typeof record[k] === 'object' ? JSON.stringify(record[k]) : record[k]}`),
        // A workout's route (P8.6): how long its polyline is and how far
        // each end was cut (the clipped record after carries the line; a
        // record without one reads as it did).
        ...(record.route && typeof record.route === 'object' ? [routeWords(record.route)] : []),
      ]
    : []
const routeWords = (route) => `route=${typeof route.polyline === 'string' ? `${route.polyline.length} chars` : 'no polyline'}${route.trimmed != null ? `/trimmed=${route.trimmed}` : ''}`

/**
 * One line for a write the app made through the fake BFF, or null for a read:
 * a PDS write (create/put/delete, a space write, applyWrites), an upload, a
 * report, a Stripe hand-off, a reminder. A record's privacy fields
 * (KEY_FIELDS) come first and whole, then the record clipped at 600
 * characters.
 */
export function describeWrite(route, { http, xrpc, postData }) {
  let body = {}
  try {
    body = JSON.parse(postData || '{}')
  } catch {}
  if (route === '/oauth/proxy' && xrpc) {
    if (/^com\.atproto\.(repo|space)\.(createRecord|putRecord|deleteRecord|applyWrites)$/.test(xrpc) || /^com\.atproto\.(space\.(createSpace|updateSpace|deleteSpace)|memberspace\.(putMembers|removeMembers))$/.test(xrpc)) {
      const where = [body.space, body.collection && `${body.collection}/${body.rkey || '(new)'}`].filter(Boolean).join(' ')
      if (Array.isArray(body.writes)) return clip(`${xrpc} ${body.writes.map((w) => `${String(w?.$type).split('#')[1]} ${w?.collection}/${w?.rkey}`).join(', ')}`)
      const keys = keyFields(body.record)
      return `${xrpc} ${where}${keys.length ? ` [${keys.join(' ')}]` : ''}${body.record ? ` ${clip(JSON.stringify(body.record))}` : ''}`
    }
    return null
  }
  if (route === '/oauth/upload-blob') return `uploadBlob ${body.encoding || ''} (${Math.floor((String(body.blob || '').length * 3) / 4)} bytes)`
  if (route.startsWith('/moderation/')) return clip(`report ${JSON.stringify(body)}`)
  if (route.startsWith('/api/stripe/create-')) return `stripe ${route.slice('/api/stripe/'.length)} -> ${stripeUrl(route, postData)} (not followed)`
  if (route.startsWith('/push/') && http !== 'GET') return clip(`push ${http} ${route} ${postData || ''}`)
  return null
}

/**
 * --writes: one PDS write the app made through the fake BFF as a row of
 * <out>/writes.jsonl, WHOLE (never clipped, unlike describeWrite's line), or
 * null for anything else: `{ xrpc, public, space?, collection, rkey, record?,
 * writes? }`. `public` is true for the account's public repo
 * (com.atproto.repo.*) and false for a write into a space
 * (com.atproto.space.*, `space` the space's URI: a private part, P8.3), so a
 * privacy check can grep the public writes alone for a private value or a
 * space URI. A write made as a group (/groups/act, its method and input in
 * the body) is a row too, with `group` the DID whose repo it is.
 */
export function writeRow(route, { xrpc, postData }) {
  let body = {}
  try {
    body = JSON.parse(postData || '{}')
  } catch {}
  let group = null
  if (route === '/groups/act') ({ group, method: xrpc, input: body } = { input: {}, ...body })
  else if (route !== '/oauth/proxy') return null
  if (!/^com\.atproto\.(repo|space)\.(createRecord|putRecord|deleteRecord|applyWrites)$/.test(xrpc || '')) return null
  return {
    xrpc,
    ...(group ? { group } : {}),
    public: xrpc.startsWith('com.atproto.repo.'),
    ...(body.space ? { space: body.space } : {}),
    collection: body.collection ?? null,
    rkey: body.rkey ?? null,
    ...(body.record !== undefined ? { record: body.record } : {}),
    ...(body.writes !== undefined ? { writes: body.writes } : {}),
  }
}

/**
 * --upload <file>[,<file>…] (P8.6): the files a step puts on a file input,
 * checked before the run: `[{ path, name }]` for a path (from the cwd; it
 * must be a file: `--upload <p>: no such file`), or `{ fixture, name }` for
 * `fixture:<name>`, one of fixtures/build.mjs's samples (SAMPLE_FILES),
 * built when the step runs for this run's --now and --tz (resolveUploads)
 * rather than the committed copy, which reads as recent only at the
 * artboards' moment. Several at once, comma-separated.
 */
export function parseUpload(spec) {
  const words = String(spec ?? '')
    .split(',')
    .map((w) => w.trim())
    .filter(Boolean)
  if (!words.length) throw new Error('--upload needs a file: --upload scripts/preview/fixtures/run-morning.gpx')
  return words.map((w) => {
    if (w.startsWith('fixture:')) {
      const name = w.slice('fixture:'.length)
      if (!Object.hasOwn(SAMPLE_FILES, name)) throw new Error(`--upload ${w}: no such sample (have ${Object.keys(SAMPLE_FILES).map((n) => `fixture:${n}`).join(', ')})`)
      return { fixture: name, name }
    }
    const path = resolve(w)
    let file = false
    try {
      file = statSync(path).isFile()
    } catch {}
    if (!file) throw new Error(`--upload ${w}: no such file`)
    return { path, name: basename(path) }
  })
}

/**
 * An --upload step's files as setInputFiles takes them, for the moment
 * `now`: a path as it is (Playwright reads it), a `fixture:<name>` sample
 * built for `now` as `{ name, mimeType, buffer }`.
 */
export function resolveUploads(files, now) {
  let built = null
  return files.map((f) => {
    if (!f.fixture) return f
    built ||= sampleFiles(now)
    const b = built.get(f.fixture)
    return { name: b.name, mimeType: b.mimeType, buffer: b.buffer }
  })
}

/** Playwright's ceiling for files handed over as buffers (a path has none). */
export const UPLOAD_BUFFER_MAX = 50 * 1024 * 1024

/**
 * The --upload step: put `files` (resolveUploads's) on a file input, then
 * wait for what reads them. The input is the one inside the last open
 * [role=dialog] that has one (the import sheet's), else the page's; when
 * there are several, the one whose `accept` lists every file's extension.
 * Then it waits until no `[role=dialog] [aria-busy=true]` is left (a sheet
 * reading the files says so: aria-busy on its body), up to `timeout` ms: a
 * sheet is portalled outside <main>, so the screen's own settle can't see
 * it. Resolves { files, busyMs }.
 */
export async function uploadFiles(page, files, { timeout = 15_000 } = {}) {
  for (const f of files) if (f.buffer && f.buffer.length > UPLOAD_BUFFER_MAX) throw new Error(`--upload ${f.name}: ${f.buffer.length} bytes is over the 50 MB a buffer can carry; pass its path`)
  const exts = files.map((f) => extname(f.name || f.path || '').toLowerCase())
  const dialogs = page.locator('[role=dialog]')
  let scope = null
  for (let i = (await dialogs.count()) - 1; i >= 0; i--) {
    const d = dialogs.nth(i)
    if ((await d.locator('input[type=file]').count()) > 0) {
      scope = d
      break
    }
  }
  const inputs = (scope || page).locator('input[type=file]')
  const n = await inputs.count()
  if (!n) throw new Error('--upload: no file input in an open dialog or on the page')
  let input = inputs.first()
  if (n > 1) {
    input = null
    for (let i = 0; i < n; i++) {
      const accept = String((await inputs.nth(i).getAttribute('accept')) || '').toLowerCase().split(',').map((x) => x.trim())
      if (exts.every((e) => accept.includes(e))) {
        input = inputs.nth(i)
        break
      }
    }
    if (!input) throw new Error(`--upload: ${n} file inputs${scope ? ' in the dialog' : ''} and none accepts ${[...new Set(exts)].join(', ')}`)
  }
  await input.setInputFiles(files.map((f) => (f.buffer ? { name: f.name, mimeType: f.mimeType || 'application/octet-stream', buffer: f.buffer } : f.path)), { timeout: 4000 })
  const started = Date.now()
  await page.waitForTimeout(120)
  const busy = page.locator('[role=dialog] [aria-busy=true], [role=dialog][aria-busy=true]')
  while ((await busy.count()) > 0) {
    if (Date.now() - started > timeout) throw new Error(`--upload: a dialog was still busy reading ${files.map((f) => f.name).join(', ')} after ${Math.round(timeout / 1000)} s`)
    await page.waitForTimeout(100)
  }
  return { files: files.length, busyMs: Date.now() - started }
}

/**
 * The `choose:<label>=<option>` step: pick `option` (its text, else its
 * value, either ignoring case) in the native <select> labelled `label`.
 */
export async function chooseOption(page, arg, nth = 0) {
  const eq = arg.indexOf('=')
  if (eq < 0) throw new Error(`choose:${arg}: want choose:<label>=<option>`)
  const label = arg.slice(0, eq).trim()
  const option = arg.slice(eq + 1).trim()
  let select = page.getByLabel(label, { exact: true })
  if ((await select.count()) <= nth) select = page.getByRole('combobox', { name: label })
  if ((await select.count()) <= nth) select = page.getByLabel(label)
  if ((await select.count()) <= nth) throw new Error(`no <select> labelled "${label}"`)
  const target = select.nth(nth)
  const value = await target.evaluate((el, want) => {
    const w = want.toLowerCase()
    const opts = [...(el.options || [])]
    const hit = opts.find((o) => o.text.trim().toLowerCase() === w) || opts.find((o) => o.value.toLowerCase() === w) || opts.find((o) => o.text.trim().toLowerCase().includes(w))
    return hit ? hit.value : null
  }, option)
  if (value == null) throw new Error(`"${label}" has no option "${option}"`)
  await target.selectOption(value, { timeout: 4000 })
}

/**
 * --preload: the files whose lazily loaded modules it imports. The route
 * table's screens and the gate's (src/app/screens.jsx, LOADERS) and the
 * app-wide overlays (OverlayHost.jsx: the log sheet, the report sheet).
 * Paths are relative to the repo root.
 */
export const LAZY_SOURCES = ['src/app/screens.jsx', 'src/app/OverlayHost.jsx']

/**
 * The URLs the dev server serves those lazy modules at ('/src/screens/home/Home.jsx'),
 * read off the source files' `import('./…')` calls, in order, without repeats.
 * The app's own imports resolve to the same URLs, so importing them fills the
 * page's module map with exactly the modules its React.lazy() calls will ask for.
 */
export function lazyModuleUrls(root, sources = LAZY_SOURCES) {
  const out = []
  for (const file of sources) {
    let text = ''
    try {
      text = readFileSync(join(root, file), 'utf8')
    } catch {
      continue
    }
    for (const m of text.matchAll(/import\(\s*['"](\.{1,2}\/[^'"]+)['"]\s*\)/g)) {
      const url = '/' + relative(root, resolve(dirname(join(root, file)), m[1])).split(sep).join('/')
      if (!out.includes(url)) out.push(url)
    }
  }
  return out
}

/**
 * --preload: import every lazy module in the page (before --offline takes the
 * network away), as the PWA's precache would have them on hand in
 * production. Resolves the ones that failed: [{ url, error }].
 */
export async function preloadModules(page, urls) {
  return page.evaluate(async (list) => {
    const failed = []
    await Promise.all(
      list.map((u) =>
        import(u).then(
          () => null,
          (e) => failed.push({ url: u, error: String((e && e.message) || e).slice(0, 200) }),
        ),
      ),
    )
    return failed
  }, urls)
}

/**
 * The --goto step: move the loaded app to `path` without a reload. Through
 * the app's own router first (app/nav.js#go, the navigate() that
 * app/effects/RouterBridge.jsx registers, as a link in the app moves); if that
 * module can't be had, a history.pushState and a popstate event, which
 * createBrowserRouter listens for (it then reads the address as a back or
 * forward).
 *
 * Then it waits for the move to land, which a selector alone can't tell: the
 * router runs with v7_startTransition (src/main.jsx), so while the next
 * screen's lazy chunk loads React keeps the old screen up rather than the
 * loading fallback, and the old <main> would answer at once. So, in turn: the
 * address moves (to `path`, or on from where it was, should the route
 * redirect); every script the move asked this origin for (the chunk and what
 * it imports) has loaded or failed, and 150 ms pass with none asked; and a
 * new <main> has replaced the old one, or its data-screen changed, and isn't
 * the loading fallback. A route that renders the screen already up (another
 * check-in's setup, another tab of a profile) keeps its <main>: with nothing
 * left to load, after `sameAfter` ms that is taken as landed (`same`).
 * Resolves { how: 'router' | 'popstate', from, to, same }, where `from` and
 * `to` are { at: pathname + search, screen: main's data-screen }.
 */
export async function gotoPath(page, path, { timeout = 15_000, sameAfter = 1200 } = {}) {
  const origin = new URL(page.url()).origin
  const pending = new Set()
  let last = Date.now()
  const asked = (r) => r.resourceType() === 'script' && r.url().startsWith(origin + '/')
  const onRequest = (r) => {
    if (!asked(r)) return
    pending.add(r)
    last = Date.now()
  }
  const onSettled = (r) => {
    if (pending.delete(r)) last = Date.now()
  }
  page.on('request', onRequest)
  page.on('requestfinished', onSettled)
  page.on('requestfailed', onSettled)
  try {
    const start = await page.evaluate(async (p) => {
      // Mark the <main> that is up now (an expando React never touches), so a
      // new one can be told from it even when both name the same screen.
      const main = document.querySelector('main#main')
      const token = `preview-goto-${Date.now()}-${Math.random().toString(36).slice(2)}`
      if (main) main.__previewGoto = token
      const from = { at: location.pathname + location.search, screen: main ? main.getAttribute('data-screen') : null }
      let how = 'popstate'
      try {
        const nav = await import('/src/app/nav.js')
        if (typeof nav.go === 'function' && nav.go(p)) how = 'router'
      } catch {}
      if (how === 'popstate') {
        const idx = (history.state && typeof history.state.idx === 'number' ? history.state.idx : 0) + 1
        history.pushState({ usr: null, key: 'preview-goto', idx }, '', p)
        dispatchEvent(new PopStateEvent('popstate', { state: history.state }))
      }
      return { how, token, from }
    }, path)
    // 1. The address moves.
    await page
      .waitForFunction(
        ({ want, from }) => {
          const u = new URL(want, location.href)
          const here = location.pathname + location.search
          return here === u.pathname + u.search || here !== from
        },
        { want: path, from: start.from.at },
        { timeout },
      )
      .catch(() => {
        throw new Error(`--goto ${path}: the address stayed ${start.from.at}`)
      })
    // 2. The scripts it asked for are in.
    const until = Date.now() + timeout
    while (pending.size || Date.now() - last < 150) {
      if (Date.now() > until) throw new Error(`--goto ${path}: ${pending.size} script(s) still loading after ${timeout} ms (${[...pending].map((r) => r.url()).slice(0, 3).join(', ')})`)
      await page.waitForTimeout(25)
    }
    // 3. The new screen is up.
    let same = false
    try {
      await page.waitForFunction(
        ({ token, screen }) => {
          const main = document.querySelector('main#main[data-screen]')
          if (!main) return false
          const now = main.getAttribute('data-screen')
          return now !== 'loading' && (main.__previewGoto !== token || now !== screen)
        },
        { token: start.token, screen: start.from.screen },
        { timeout: sameAfter },
      )
    } catch {
      same = true
      await page.waitForSelector('main#main[data-screen]:not([data-screen="loading"])', { state: 'attached', timeout })
    }
    const to = await page.evaluate(() => ({ at: location.pathname + location.search, screen: document.querySelector('main#main')?.getAttribute('data-screen') || null }))
    return { how: start.how, from: start.from, to, same }
  } finally {
    page.off('request', onRequest)
    page.off('requestfinished', onSettled)
    page.off('requestfailed', onSettled)
  }
}

/**
 * The scripts `origin` serves a page that are in flight (a lazy screen's
 * chunk and what it imports), watched from now on: `{ pending, last, stop }`,
 * `last` the moment one was last asked for or settled. Attached before the
 * steps, so a chunk a click asked for is seen even when settleScreen is
 * called after it.
 */
export function watchScripts(page, origin) {
  const w = { pending: new Set(), last: 0 }
  const asked = (r) => r.resourceType() === 'script' && r.url().startsWith(origin + '/')
  const onRequest = (r) => {
    if (!asked(r)) return
    w.pending.add(r)
    w.last = Date.now()
  }
  const onSettled = (r) => {
    if (w.pending.delete(r)) w.last = Date.now()
  }
  page.on('request', onRequest)
  page.on('requestfinished', onSettled)
  page.on('requestfailed', onSettled)
  w.stop = () => {
    page.off('request', onRequest)
    page.off('requestfinished', onSettled)
    page.off('requestfailed', onSettled)
  }
  return w
}

/**
 * Runs in the page before the app does (addInitScript), for a run with steps:
 * the other screens' code never loads in the background. The app fetches it a
 * few screens at a time, each when the browser is idle
 * (src/app/screens.jsx#preloadScreens; the one other caller of
 * requestIdleCallback in src/ is app/visits.js, which asks only at the app's
 * own address), which on the dev server goes on for up to ten seconds, and
 * settleScreen waits for every script in flight: whatever shows for a few
 * seconds (a toast, from a step or from the launch) would be gone by the next
 * step or the shot. A screen a step opens loads then, and is waited for.
 */
export function holdPreloading() {
  window.requestIdleCallback = () => 0
}

/**
 * After a step (a click, a key, a --goto): wait for where it led to draw.
 * The router runs with v7_startTransition (src/main.jsx), so a click to a
 * lazy screen keeps the old <main> up while the chunk loads, and the fake
 * BFF going quiet says nothing about it. So: no script of `scripts`
 * (watchScripts) in flight and none for 150 ms, main#main's data-screen not
 * the loading fallback, and the address and the screen key unchanged for
 * `still` ms after both (no <main> at all counts as a screen: the DOM
 * contract says what is wrong with it). Resolves { settled, at, screen }
 * (settled false after `timeout` ms: the caller says so).
 */
export async function settleScreen(page, scripts, { timeout = 15_000, still = 300 } = {}) {
  const until = Date.now() + timeout
  let seen = null
  let since = Date.now()
  let now = { at: null, screen: null }
  while (Date.now() < until) {
    // A step that left the document has no page to read for a moment.
    now = await page.evaluate(() => ({ at: location.pathname + location.search, screen: document.querySelector('main#main')?.getAttribute('data-screen') ?? null })).catch(() => ({ at: null, screen: null }))
    const key = `${now.at}\u0000${now.screen}`
    if (key !== seen) {
      seen = key
      since = Date.now()
    }
    const loading = scripts.pending.size > 0 || Date.now() - scripts.last < 150
    const steady = Date.now() - Math.max(since, scripts.last) >= still
    if (!loading && steady && now.at != null && now.screen !== 'loading') return { settled: true, ...now }
    await new Promise((r) => setTimeout(r, 50))
  }
  return { settled: false, ...now }
}

/**
 * PREVIEW_URL: what the reused dev server was started with, read off the
 * module Vite serves (it injects `import.meta.env = {…}` at the top of each
 * one), or null when that can't be read (not a Vite dev server).
 */
export async function serverEnv(origin) {
  try {
    const res = await fetch(`${origin}/src/services/supabase.js`)
    if (!res.ok) return null
    const m = /^import\.meta\.env = (\{.*?\});/m.exec(await res.text())
    return m ? JSON.parse(m[1]) : null
  } catch {
    return null
  }
}

/**
 * The reasons a reused server can't run this scenario (none: []): the fake
 * BFF must be on `<origin><bffPath>`, and the AppView on `<origin><appviewPath>`
 * exactly when --social is on (without it, that origin's requests would go
 * to Vite unanswered). `env` null (unreadable) gives no reasons.
 */
export function serverEnvProblems(env, { origin, bffPath, appviewPath, social, feedbackOwner = '', newsOwner = '', communityOwner = '' }) {
  if (!env) return []
  const out = []
  if (env.VITE_BACKEND_URL !== `${origin}${bffPath}`) out.push(`VITE_BACKEND_URL is ${JSON.stringify(env.VITE_BACKEND_URL || '')}, want ${origin}${bffPath}`)
  const lit = env.VITE_SUPABASE_URL === `${origin}${appviewPath}`
  if (social && (!lit || !env.VITE_SUPABASE_ANON_KEY)) out.push(`--social needs VITE_SUPABASE_URL=${origin}${appviewPath} and a VITE_SUPABASE_ANON_KEY (it has ${JSON.stringify(env.VITE_SUPABASE_URL || '')})`)
  if (!social && lit) out.push(`VITE_SUPABASE_URL points at the fake AppView (${appviewPath}) but --social is off: add --social, or restart the server without it`)
  // --feedback owner | setup: the build names the sample account as the board's owner, and no other run's does.
  // --news owner | setup | ask: and as the one that publishes the updates.
  if ((env.VITE_NEWS_OWNER_DID || '') !== newsOwner) out.push(newsOwner ? `--news owner, setup and ask need VITE_NEWS_OWNER_DID=${newsOwner} (it has ${JSON.stringify(env.VITE_NEWS_OWNER_DID || '')})` : `VITE_NEWS_OWNER_DID is set (${env.VITE_NEWS_OWNER_DID}) but this run doesn't publish the updates: restart the server without it`)
  // --community host: and as the one that hosts the community challenges.
  if ((env.VITE_COMMUNITY_OWNER_DID || '') !== communityOwner) out.push(communityOwner ? `--community host needs VITE_COMMUNITY_OWNER_DID=${communityOwner} (it has ${JSON.stringify(env.VITE_COMMUNITY_OWNER_DID || '')})` : `VITE_COMMUNITY_OWNER_DID is set (${env.VITE_COMMUNITY_OWNER_DID}) but this run doesn't host the community challenges: restart the server without it`)
  if ((env.VITE_FEEDBACK_OWNER_DID || '') !== feedbackOwner) out.push(feedbackOwner ? `--feedback owner and setup need VITE_FEEDBACK_OWNER_DID=${feedbackOwner} (it has ${JSON.stringify(env.VITE_FEEDBACK_OWNER_DID || '')})` : `VITE_FEEDBACK_OWNER_DID is set (${env.VITE_FEEDBACK_OWNER_DID}) but this run doesn't own the feedback board: restart the server without it`)
  return out
}
