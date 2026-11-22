#!/usr/bin/env node
/**
 * check-referrals — asserts the supporters and referrals models (plan P6.15):
 *
 *   utils/referrals.js     the invites page's ladder (badges and ranks by
 *                          count, merged per step), the next step's words, the
 *                          honest count reading (dark, unknown, offline, live),
 *                          the model's reached, current and progress, and that
 *                          nothing it says promises a reward the app can't give
 *                          (premium colour schemes, supporter perks)
 *   the invite prompt      answerWords and inviteQuestion; the Settings row and
 *                          first run share one component and one lookup
 *                          (settings/ReferralSheet + hooks/useReferralInvite)
 *   hooks/useSupporters    a list asks once for the DIDs it doesn't know
 *                          (one batched readSupporterSet), never per row, a
 *                          primed answer is never asked again, and a failed
 *                          read records nothing (asked again, never "no")
 *   hooks/useSupportInfo   a failed status read keeps a known supporter
 *   backend stripe status  a supporter row the backend couldn't read is a 503
 *                          (lib/stripe#getSupporter throws), never a 200 with
 *                          supporter null; the portal says so too, not 404.
 *                          Since sql/025 the status is the union of a DID's
 *                          entitlement rows (Stripe, the App Store, Patreon)
 *                          and carries `sources`
 *   backend stripe webhook a Stripe subscription is one entitlement row; an
 *                          older event is not applied, and events of one
 *                          second apply in the order of a subscription's
 *                          life; ending one never clears support bought
 *                          through the App Store; a write or a lookup that
 *                          failed is a 500, never a 200; nothing unsigned is
 *                          taken (no webhook secret: 503); a subscription on
 *                          a price that isn't a supporter plan lights no badge
 *   backend stripe checkout the DID is the session's and the price the
 *                          plan's, never the form's; the web sends its token
 *   the Support sheet      an App Store supporter gets a line, not Manage
 *   the referral count     referralService#readReferralCount tells a failed
 *                          read (null) from 0; the page hedges it
 *   the invite's yes       acceptReferral keeps the invite when the yes
 *                          couldn't be saved; the follow box only when a
 *                          follow would write something
 *   utils/friendsFeed.js   a card carries actorSupporter (true from any item,
 *                          false only from the AppView's rows, else null), and
 *                          your merged items keep the AppView's flag
 *
 *   node scripts/check-referrals.mjs     → exits 0, prints a line per check
 */
import fs from 'node:fs'
import Module, { createRequire } from 'node:module'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
let esbuild = null
try {
  esbuild = await import('esbuild')
} catch {
  /* reported below */
}

let failed = 0
let passed = 0
async function check(name, fn) {
  try {
    await fn()
    passed++
    console.log(`ok    ${name}`)
  } catch (e) {
    failed++
    console.log(`FAIL  ${name}\n      ${e.message}`)
  }
}
function eq(a, b, msg = '') {
  const A = JSON.stringify(a)
  const B = JSON.stringify(b)
  if (A !== B) throw new Error(`${msg ? `${msg}: ` : ''}expected ${B}, got ${A}`)
}
function ok(cond, msg) {
  if (!cond) throw new Error(msg)
}
const read = (rel) => fs.readFileSync(path.join(ROOT, rel), 'utf8')
/** The source without its line comments (the headers name what they don't call). */
const code = (rel) => read(rel).replace(/^\s*\/\/.*$/gm, '').replace(/\/\*\*[\s\S]*?\*\//g, '')

/**
 * Bundle `rel` with esbuild (import.meta.env empty unless `env` is given, so
 * the AppView is unset) and import it. `stubs` maps a path suffix
 * ("services/feedService.js") to a module's source, for the imports a check
 * replaces.
 */
async function load(rel, stubs = {}, env = {}) {
  if (!esbuild) throw new Error('esbuild is not installed (npm install)')
  const file = path.join(ROOT, rel)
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
    entryPoints: [file],
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
    logLevel: 'silent',
    define: { 'import.meta.env': JSON.stringify(env), 'process.env.NODE_ENV': '"production"' },
    plugins: [plugin],
  })
  return import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
}

const R = await load('src/utils/referrals.js')
const svc = await load('src/services/referralService.js')
const { BADGES, XP } = await import('../src/utils/leveling.js')

/* ------------------------------------------------------------------ ladder */

await check('referralSteps: one step per count, badge and rank merged', () => {
  const steps = R.referralSteps()
  eq(
    steps.map((s) => [s.at, s.badge?.id || null, s.tier]),
    [
      [1, 'recruiter', 'Friend'],
      [3, 'evangelist', 'Advocate'],
      [10, 'ambassador', 'Ambassador'],
      [25, null, 'Champion'],
    ],
  )
  eq(steps.map(R.stepWords), ['Recruiter badge · Friend rank', 'Evangelist badge · Advocate rank', 'Ambassador badge and rank', 'Champion rank'])
})

await check('badgeThreshold: reads the catalog’s own tests', () => {
  for (const id of R.REFERRAL_BADGE_IDS) {
    const b = BADGES.find((x) => x.id === id)
    const at = R.badgeThreshold(b)
    ok(at > 0 && b.test({ referrals: at }) && !b.test({ referrals: at - 1 }), `${id} at ${at}`)
  }
  eq(R.badgeThreshold({ test: () => false }, 50), null, 'never passes')
  eq(R.badgeThreshold({ test: () => { throw new Error('x') } }), null, 'a test that throws')
  eq(R.badgeThreshold(null), null)
})

await check('referralSteps: the ranks are referralService’s REFERRAL_TIERS', () => {
  const ranks = R.referralSteps().filter((s) => s.tier).map((s) => [s.at, s.tier])
  eq(ranks, svc.REFERRAL_TIERS.map((t) => [t.min, t.name]))
  for (const n of [0, 1, 2, 3, 9, 10, 24, 25, 99]) {
    const reached = [...R.referralSteps()].reverse().find((s) => s.tier && n >= s.at)
    eq(reached?.tier || null, svc.referralTier(n), `rank at ${n}`)
  }
})

await check('nextStep: how many more, naming the badge first', () => {
  eq(R.nextStep(0).words, 'One person for the Recruiter badge')
  eq(R.nextStep(1).words, '2 more for the Evangelist badge')
  eq(R.nextStep(2).words, '1 more for the Evangelist badge')
  eq(R.nextStep(3).words, '7 more for the Ambassador badge')
  eq(R.nextStep(10).words, '15 more for the Champion rank')
  eq(R.nextStep(25), null, 'the top')
  eq(R.nextStep(-4).at, 1, 'a negative count is 0')
  eq(R.nextStep(2.7).left, 1, 'counts are whole')
})

/* --------------------------------------------------------- count, honestly */

await check('countWords: dark, loading, offline, unknown, live', () => {
  const dark = R.countWords({ count: 4, state: 'dark' })
  ok(!dark.known && !dark.figure && /comes online soon/.test(dark.line), 'dark: no figure, coming online')
  eq(R.countWords({ state: 'live', loading: true }), { known: false, figure: '', noun: '', line: '' }, 'loading says nothing yet')
  const off = R.countWords({ count: 0, state: 'unknown', online: false })
  ok(!off.known && /offline/.test(off.line), 'offline with 0: needs a connection')
  const unknown = R.countWords({ count: 0, state: 'unknown' })
  ok(!unknown.known && /may still be coming online/.test(unknown.line), 'unknown 0 is hedged')
  const live = R.countWords({ count: 0, state: 'live' })
  ok(live.known && !live.figure && live.line === 'Nobody yet.', 'live 0 is a fact')
  eq(R.countWords({ count: 3, state: 'unknown' }), { known: true, figure: '3', noun: 'people', line: '' }, 'a count above 0 proves itself')
  eq(R.countWords({ count: 1, state: 'live' }).noun, 'person')
  eq(R.countWords({ count: 1200, state: 'live' }).figure, '1,200')
  // The heading is "Joined through your link": the reading never repeats it.
  for (const n of [0, 1, 4]) for (const state of ['unknown', 'live']) {
    const r = R.countWords({ count: n, state })
    ok(!/joined through your link/i.test(`${r.noun} ${r.line}`), `no repeat of the heading at ${n} ${state}`)
  }
})

await check('countWords: a failed read is never a count', () => {
  const failed = R.countWords({ count: 4, state: 'live', failed: true })
  ok(!failed.known && !failed.figure && /Couldn’t count/.test(failed.line), 'failed: hedged, even once the AppView was live')
  ok(/offline/.test(R.countWords({ state: 'unknown', online: false, failed: true }).line), 'offline says offline')
  const m = R.invitesModel({ count: 5, state: 'unknown', failed: true })
  ok(!m.known && m.steps.every((s) => !s.reached) && !m.next && m.xp === 0, 'nothing reached on a failed read')
})

await check('invitesModel: reached, current, next and progress from a known count', () => {
  const m = R.invitesModel({ count: 3, state: 'live' })
  eq(m.steps.map((s) => s.reached), [true, true, false, false])
  eq(m.steps.map((s) => s.current), [false, true, false, false], 'where you are')
  eq(m.next.at, 10)
  eq(m.progress, { value: 3, max: 10, words: '3 of 10' })
  eq([m.xp, m.tier], [300, 'Advocate'])
  eq(m.xpEach, XP.referral)
  eq(m.xp, svc.referralPerks(3).xp, 'XP is referralPerks’')
  eq(m.steps.map((s) => s.people), ['1 person', '3 people', '10 people', '25 people'])
})

await check('invitesModel: nothing reached or promised while the count isn’t known', () => {
  for (const args of [{ count: 7, state: 'dark' }, { count: 0, state: 'unknown' }, { count: 0, state: 'unknown', online: false }, { count: 5, state: 'live', loading: true }]) {
    const m = R.invitesModel(args)
    ok(!m.known && m.steps.every((s) => !s.reached && !s.current) && !m.next && !m.progress && m.tier == null && m.xp === 0, JSON.stringify(args))
  }
  const zero = R.invitesModel({ count: 0, state: 'live' })
  ok(zero.known && !zero.next, 'at 0 the first row says it; no next card')
  const top = R.invitesModel({ count: 30, state: 'live' })
  ok(top.steps.every((s) => s.reached) && !top.next && top.steps.at(-1).current, 'past the top')
})

await check('honesty: no premium schemes or supporter perks, ever', () => {
  const said = []
  for (let n = 0; n <= 30; n++) for (const state of ['dark', 'unknown', 'live']) said.push(JSON.stringify(R.invitesModel({ count: n, state })))
  for (const n of [0, 1, 3, 9, 10, 25]) said.push(R.nextStep(n)?.words || '')
  const text = said.join('\n')
  ok(!/premium|scheme|perk|supporter|free/i.test(text), 'the model never names an unavailable reward')
  eq(
    R.OMITTED_REWARDS.map((r) => [r.id, r.at]),
    [
      ['premiumSchemes', svc.PREMIUM_SCHEMES_AT],
      ['supporter', svc.SUPPORTER_AT],
    ],
    'what is left out, at referralService’s thresholds',
  )
  // referralService still promises them; the page must not use those words.
  ok(/premium/.test(svc.nextReferralReward(0).reward), 'referralService’s own words (unchanged)')
  const page = read('src/screens/settings/Invites.jsx')
  ok(!/nextReferralReward|premiumSchemes|perks\.supporter/.test(page), 'Invites.jsx never reads the promised rewards')
  ok(!/premium|colour scheme|color scheme|perk/i.test(page.replace(/^\s*\/\/.*$/gm, '')), 'Invites.jsx never prints them')
})

/* ------------------------------------------------------- the invite prompt */

await check('answerWords and inviteQuestion', () => {
  eq(R.answerWords('yes', 'Mira Okafor'), 'Thanks. Mira Okafor gets the credit.')
  eq(R.answerWords('yes', 'Mira Okafor', { followed: true }), 'Thanks. Mira Okafor gets the credit, and you’re following them.')
  eq(R.answerWords('yes', 'Mira Okafor', { offline: true }), 'Thanks. Mira Okafor gets the credit. It saves when you’re back online.')
  eq(R.answerWords('yes', null), 'Thanks. They get the credit.')
  eq(R.answerWords('no', 'Mira'), 'No problem. Nothing was saved.')
  eq(R.answerWords('none', 'Mira'), 'That invite was already answered.')
  eq(R.answerWords('self', 'Mira'), 'That link is your own, so there’s nothing to answer.')
  eq(R.answerWords('failed', 'Mira'), 'Couldn’t save that. Try again.')
  eq(R.answerWords('failed', 'Mira', { offline: true }), 'Couldn’t save that while you’re offline. Try again once you’re back online.')
  eq(R.answerWords(null, 'Mira'), '')
  eq(R.inviteQuestion('Mira Okafor'), 'Did Mira Okafor invite you?')
  eq(R.inviteQuestion(null), 'Did someone invite you?')
  ok(/public record/.test(R.INVITE_PUBLIC) && /names who invited you/.test(R.INVITE_PUBLIC), 'the honest line')
  for (const s of [R.INVITE_PUBLIC, R.INVITES_PUBLIC, R.answerWords('yes', 'A', { offline: true, followed: true }), R.answerWords('failed', 'A', { offline: true })]) ok(!/—|!/.test(s), `no em dash or exclamation: ${s}`)
})

await check('one prompt, one lookup: Settings and first run share them', () => {
  const sheet = code('src/screens/settings/ReferralSheet.jsx')
  const rows = code('src/screens/settings/SettingsRows.jsx')
  const step = code('src/screens/onboarding/ProfileStep.jsx')
  ok(/export function ReferralPrompt/.test(sheet) && (sheet.match(/useReferralInvite\(/g) || []).length === 2, 'the sheet and the prompt both use the hook')
  ok(!/acceptReferral|declineReferral|followUser|getProfiles/.test(sheet), 'the sheet has no yes/no/lookup logic of its own')
  ok(/ReferralPrompt/.test(step) && !/function Invite\(/.test(step) && !/acceptReferral|followUser/.test(step), 'first run renders the shared prompt')
  ok(/useReferralInvite\(/.test(rows) && !/useProfiles|useReferrerName/.test(rows), 'the row names the inviter by the same lookup')
  ok(/INVITES_PATH/.test(rows) && !/shareLink\(/.test(rows), 'Invite friends opens the invites page')
  const hook = read('src/hooks/useReferralInvite.js')
  ok(/inviterName/.test(hook) && /getProfiles/.test(hook) && /acceptReferral/.test(hook) && /declineReferral/.test(hook) && /followUser/.test(hook), 'the hook owns all of it')
  const first = code('src/screens/onboarding/FirstRun.jsx')
  ok(!/acceptReferral|declineReferral|followUser|getProfiles|inviterName|answerInvite|onInvite/.test(first), 'first run keeps only the latched referrer')
})

await check('the invite’s yes: kept when it couldn’t be saved, follow only when it writes', () => {
  const store = code('src/state/trackerStore.js')
  const accept = store.slice(store.indexOf('export async function acceptReferral'), store.indexOf('export function declineReferral'))
  ok(accept.indexOf('recordReferral(') < accept.indexOf('clearPendingRef()'), 'the code is cleared after the write is decided, not before')
  ok(/res\.ok \|\| res\.reason === 'attributed' \|\| res\.reason === 'self'/.test(accept), 'cleared only once settled')
  const record = store.slice(store.indexOf('export async function recordReferral'), store.indexOf('async function resolvePendingReferrer'))
  for (const r of ['signedOut', 'self', 'unconfirmed', 'attributed']) ok(record.includes(`reason: '${r}'`), `recordReferral says ${r}`)
  const hook = code('src/hooks/useReferralInvite.js')
  ok(/canFollow = !!name && !following && !blocked/.test(hook), 'the box needs a name, no follow and no block')
  ok(/followed = !before && isFollowing\(did\)/.test(hook), '"following them" only when a follow was written')
  ok(/answerWords\('failed'/.test(hook) && /error: true/.test(hook), 'a yes that couldn’t be saved keeps the question and says why')
  const sheet = code('src/screens/settings/ReferralSheet.jsx')
  ok(/if \(!r \|\| r\.error\) return/.test(sheet), 'the sheet stays open on a failed yes')
  ok(/description=\{inv\.handle \|\| CREDIT\}/.test(sheet), 'the handle sits under the title')
})

/* ------------------------------------------------------------ supporters */

const SUP_STUB = `
export async function readSupporterSet(dids) {
  globalThis.__supCalls.push([...dids])
  await new Promise((r) => setTimeout(r, 5))
  if (globalThis.__supFail) return null
  return new Set(dids.filter((d) => globalThis.__supporters.has(d)))
}`
globalThis.__supCalls = []
globalThis.__supporters = new Set(['did:plc:priya'])
const S = await load('src/hooks/useSupporters.js', {
  'services/supporterService.js': SUP_STUB,
  'services/supabase.js': 'export const supabase = {}',
})

await check('useSupporters: one batched read for a list, none for what is known', async () => {
  S.resetSupporters()
  globalThis.__supCalls.length = 0
  S.requestSupporters(['did:plc:priya', 'did:plc:mira', 'did:plc:sam', 'did:plc:priya', '', null, 'not-a-did'])
  S.requestSupporters(['did:plc:mira', 'did:plc:sam']) // in flight: not asked again
  eq(globalThis.__supCalls, [['did:plc:priya', 'did:plc:mira', 'did:plc:sam']], 'one call, unique DIDs')
  await new Promise((r) => setTimeout(r, 20))
  ok(S.isKnownSupporter('did:plc:priya') && !S.isKnownSupporter('did:plc:mira'), 'answers kept')
  S.requestSupporters(['did:plc:priya', 'did:plc:mira', 'did:plc:jonas'])
  eq(globalThis.__supCalls.at(-1), ['did:plc:jonas'], 'only the unknown one')
  S.primeSupporters([['did:plc:alex', true], ['did:plc:ben', false], ['did:plc:x', 'yes']])
  const before = globalThis.__supCalls.length
  S.requestSupporters(['did:plc:alex', 'did:plc:ben'])
  eq(globalThis.__supCalls.length, before, 'a primed answer (from a feed row) is not asked')
  ok(S.isKnownSupporter('did:plc:alex') && !S.isKnownSupporter('did:plc:ben') && !S.isKnownSupporter('did:plc:x'), 'priming takes booleans only')
})

await check('useSupporters: a failed read records nothing, and is asked again', async () => {
  S.resetSupporters()
  globalThis.__supCalls.length = 0
  S.primeSupporters([['did:plc:priya', true]])
  globalThis.__supFail = true
  S.requestSupporters(['did:plc:mira'])
  await new Promise((r) => setTimeout(r, 20))
  ok(!S.isKnownSupporter('did:plc:mira'), 'unknown, not a supporter')
  S.requestSupporters(['did:plc:mira', 'did:plc:priya'])
  eq(globalThis.__supCalls, [['did:plc:mira'], ['did:plc:mira']], 'the failed DID is asked again; the known one is not')
  await new Promise((r) => setTimeout(r, 20))
  ok(S.isKnownSupporter('did:plc:priya'), 'a known yes survives a failed read')
  globalThis.__supFail = false
  globalThis.__supporters.add('did:plc:mira')
  S.requestSupporters(['did:plc:mira'])
  await new Promise((r) => setTimeout(r, 20))
  ok(S.isKnownSupporter('did:plc:mira'), 'answered once the read works')
  globalThis.__supporters.delete('did:plc:mira')
  const card = code('src/screens/friends/FriendCard.jsx')
  ok(/card\.actorSupporter === true\) primeSupporters\(\[\[card\.actorDid, true\]\]\)/.test(card), 'a feed card primes only a yes')
})

await check('readSupporterSet and readReferralCount: null when they couldn’t ask', async () => {
  const sb = (answer) => `export const supabase = { from: () => { const q = { select: () => q, eq: () => q, in: () => q, maybeSingle: () => q, then: (ok, bad) => Promise.resolve(globalThis.${'__sb'}()).then(ok, bad) }; return q } }`
  const Sup = await load('src/services/supporterService.js', { './supabase.js': sb() })
  const Ref = await load('src/services/referralService.js', { './supabase.js': sb() })
  globalThis.__sb = () => ({ data: [{ did: 'did:plc:a' }], error: null })
  eq([...(await Sup.readSupporterSet(['did:plc:a', 'did:plc:b']))], ['did:plc:a'])
  globalThis.__sb = () => ({ data: null, error: { message: 'boom' } })
  eq(await Sup.readSupporterSet(['did:plc:a']), null, 'an error answer')
  eq(await Ref.readReferralCount('did:plc:a'), null, 'an error answer')
  eq(await Ref.loadReferralCount('did:plc:a'), 0, 'the lenient reader still says 0')
  globalThis.__sb = () => {
    throw new Error('offline')
  }
  eq(await Sup.readSupporterSet(['did:plc:a']), null, 'a thrown read')
  eq(await Ref.readReferralCount('did:plc:a'), null, 'a thrown read')
  globalThis.__sb = () => ({ data: null, error: null })
  eq(await Ref.readReferralCount('did:plc:a'), 0, 'no row is a real 0')
  globalThis.__sb = () => ({ data: { referrals: 4 }, error: null })
  eq(await Ref.readReferralCount('did:plc:a'), 4)
  const none = await load('src/services/referralService.js', { './supabase.js': 'export const supabase = null' })
  eq(await none.readReferralCount('did:plc:a'), null, 'no AppView: unknown')
  const stats = code('src/hooks/useReferralStats.js')
  ok(/readReferralCount\(/.test(stats) && !/loadReferralCount\(/.test(stats), 'the invites page reads the strict count')
})

await check('useSupportInfo: a failed status read keeps a known supporter', async () => {
  let answer = null
  const H = await load('src/hooks/useSupportInfo.js', {
    'services/supporterService.js': `export const PATREON_URL = ''; export const stripeEnabled = true; export function startCheckout() {} export function openBillingPortal() {}
      export async function fetchSupportInfo() { return globalThis.__support() }`,
    'hooks/useAuth.js': 'export function useAuth() { return {} }',
    'state/toastStore.js': 'export function pushToast() {}',
  })
  globalThis.__support = () => answer
  const client = { session: { did: 'did:plc:alex' } }
  answer = { ok: true, supporter: { active: true, tier: 'monthly', source: 'stripe' }, stripeConfigured: true }
  await H.readSupportStatus(client, { force: true })
  ok(H.getSupportSnapshot().supporter?.active, 'read as a supporter')
  answer = { ok: false, supporter: null, stripeConfigured: null }
  await H.readSupportStatus(client, { force: true })
  ok(H.getSupportSnapshot().supporter?.active && H.getSupportSnapshot().stripeConfigured === true, 'a failed read (a 503, offline) keeps both')
  answer = { ok: true, supporter: null, stripeConfigured: true }
  await H.readSupportStatus(client, { force: true })
  eq(H.getSupportSnapshot().supporter, null, 'only an answered read says not a supporter')
  answer = { ok: true, supporter: { active: true }, stripeConfigured: true }
  await H.readSupportStatus(client, { force: true })
  answer = { ok: false, supporter: null, stripeConfigured: null }
  await H.readSupportStatus({ session: { did: 'did:plc:other' } }, { force: true })
  eq(H.getSupportSnapshot().supporter, null, 'another account never inherits it')
  const svc = code('src/services/supporterService.js')
  ok((svc.match(/return unknown/g) || []).length >= 4 && /ok: true/.test(svc), 'fetchSupportInfo says ok only for an answered read')
})

/**
 * Run `run(load)` over the backend (CommonJS), loaded fresh, with `stubs`
 * mapping a require specifier exactly ('./supabase', 'stripe') to the module
 * it returns. The stubs stay until `run` settles, not just while a file
 * loads: lib/supporters.js asks for './supabase' when it reads or writes.
 * `load(rel)` requires a backend file.
 */
const requireCjs = createRequire(import.meta.url)
async function withBackend(stubs, run) {
  const backend = path.join(ROOT, 'backend') + path.sep
  for (const k of Object.keys(requireCjs.cache)) if (k.startsWith(backend)) delete requireCjs.cache[k]
  const original = Module._load
  Module._load = function (request, ...rest) {
    if (Object.prototype.hasOwnProperty.call(stubs, request)) return stubs[request]
    return original.call(this, request, ...rest)
  }
  try {
    return await run((rel) => requireCjs(path.join(ROOT, rel)))
  } finally {
    Module._load = original
  }
}
/**
 * api/stripe/webhooks.js, the handler itself. The file also carries Vercel's
 * `export const config` (the raw body, for Stripe's signature) beside
 * `module.exports`, which Vercel's build takes and plain Node does not, so
 * this compiles the same source with that one keyword off. Call it inside
 * `withBackend`: its requires go through the stubs.
 */
function loadWebhook() {
  const file = path.join(ROOT, 'backend/api/stripe/webhooks.js')
  const src = fs.readFileSync(file, 'utf8')
  ok(/^export const config = \{\s*api: \{\s*bodyParser: false,\s*\},\s*\};$/m.test(src), 'the webhook still turns Vercel’s body parser off')
  const m = new Module(file)
  m.filename = file
  m.paths = Module._nodeModulePaths(path.dirname(file))
  m._compile(src.replace(/^export const config\b/m, 'const config'), file)
  return m.exports
}
function fakeRes() {
  return {
    code: 200,
    body: undefined,
    location: null,
    setHeader() {},
    status(c) {
      this.code = c
      return this
    },
    json(b) {
      this.body = b
      return this
    },
    redirect(c, url) {
      this.code = c
      this.location = url
      return this
    },
    end() {
      return this
    },
  }
}

const ALEX = 'did:plc:alex'
const ENTITLEMENTS = 'trackerapp_supporter_entitlements'
const T0 = Date.parse('2026-10-20T12:00:00Z')
const DAY = 24 * 60 * 60 * 1000
/**
 * As much of supabase-js as the supporter endpoints ask for since sql/025:
 * the private entitlement rows (one per Stripe subscription, App Store
 * subscription or Patreon row), read with an awaited
 * `from(…).select('*').eq('did', …)` (or one row with `.maybeSingle()`, and
 * `state.reads` counts both) and written through the
 * `trackerapp_apply_entitlement` rpc, whose rule here is its JS twin
 * (backend/lib/supporters.js#mergeEntitlement; backend/scripts/
 * check-appstore.mjs holds the two together). Any other table throws: the
 * backend reads the rows, never the public view. `state.fail` is an error to
 * answer with, or 'throw'.
 */
function entitlementsDb(rows = []) {
  const { mergeEntitlement } = requireCjs(path.join(ROOT, 'backend/lib/supporters.js'))
  const state = { fail: null, rpc: [], reads: 0, now: T0 }
  const answer = (make) => {
    if (state.fail === 'throw') return Promise.reject(new Error('fetch failed'))
    if (state.fail) return Promise.resolve({ data: null, error: state.fail })
    return Promise.resolve().then(make)
  }
  const client = {
    from(table) {
      if (table !== ENTITLEMENTS) throw new Error(`the backend asked for ${table}`)
      const filters = []
      let one = false
      const found = () => {
        state.reads++
        const hit = rows.filter((r) => filters.every((f) => f(r))).map((r) => ({ ...r }))
        if (!one) return { data: hit, error: null }
        return hit.length > 1 ? { data: null, error: { code: 'PGRST116', message: 'more than one row' } } : { data: hit[0] || null, error: null }
      }
      const q = {
        select: () => q,
        eq: (col, value) => (filters.push((r) => r[col] === value), q),
        maybeSingle: () => ((one = true), q),
        then: (res, rej) => answer(found).then(res, rej),
      }
      return q
    },
    rpc: (name, params) =>
      answer(() => {
        if (name !== 'trackerapp_apply_entitlement') throw new Error(`the backend called ${name}`)
        state.rpc.push(params)
        const row = Object.fromEntries(Object.entries(params).map(([k, v]) => [k.replace(/^p_/, ''), v]))
        const at = rows.findIndex((r) => r.provider === row.provider && r.external_id === row.external_id)
        const { row: next, applied } = mergeEntitlement(at < 0 ? undefined : rows[at], row, state.now)
        if (at < 0) rows.push(next)
        else rows[at] = next
        return { data: applied ? [{ ...next }] : [], error: null }
      }),
  }
  return { rows, state, client }
}
/** One entitlement row as sql/025 keeps it. */
const entitlement = (over = {}) => ({
  provider: 'stripe',
  external_id: 'sub_1',
  did: ALEX,
  state: 'active',
  tier: 'monthly',
  product_id: null,
  environment: null,
  counts: true,
  expires_at: null,
  grace_expires_at: null,
  will_renew: null,
  customer_ref: 'cus_1',
  signed_at: new Date(T0 - 30 * DAY).toISOString(),
  created_at: new Date(T0 - 30 * DAY).toISOString(),
  updated_at: new Date(T0 - 30 * DAY).toISOString(),
  ...over,
})
const appleRow = (over = {}) =>
  entitlement({ provider: 'apple', external_id: '2000000123456789', tier: 'yearly', product_id: 'to.atpota.tracker.supporter.yearly', environment: 'Production', expires_at: new Date(Date.now() + 300 * DAY).toISOString(), will_renew: true, customer_ref: null, updated_at: new Date(T0 - DAY).toISOString(), ...over })
/** Set env vars for `run`, then put back what was there. */
async function withEnv(vars, run) {
  const before = Object.fromEntries(Object.keys(vars).map((k) => [k, process.env[k]]))
  for (const [k, v] of Object.entries(vars)) {
    if (v == null) delete process.env[k]
    else process.env[k] = v
  }
  try {
    return await run()
  } finally {
    for (const [k, v] of Object.entries(before)) {
      if (v === undefined) delete process.env[k]
      else process.env[k] = v
    }
  }
}
/** The handlers log what they answer 500 and 503 for; these checks cause those on purpose. */
async function quietly(run) {
  const { error, warn, log } = console
  console.error = console.warn = console.log = () => {}
  try {
    return await run()
  } finally {
    Object.assign(console, { error, warn, log })
  }
}
const NO_APPSTORE = { APPSTORE_BUNDLE_ID: null, APPSTORE_APP_APPLE_ID: null }

await check('backend status: a supporter row it couldn’t read is a 503, never “not a supporter”', async () => {
  let db = null
  const portalAsked = []
  const stubs = {
    './supabase': { getSupabaseClient: () => (db ? db.client : null) },
    stripe: () => ({
      billingPortal: {
        sessions: {
          create: async (args) => {
            portalAsked.push(args.customer)
            return { url: 'https://billing.example/portal' }
          },
        },
      },
    }),
    '../../lib/oauth-storage': { frontendSessionStore: { validateWithDetails: async () => ({ userDid: ALEX, error: null }) } },
    '../../lib/config': { frontendUrl: 'https://app.example' },
  }
  await withEnv({ ...NO_APPSTORE, STRIPE_SECRET_KEY: 'sk_test_check', STRIPE_WEBHOOK_SECRET: 'whsec_check' }, () =>
    withBackend(stubs, (load) =>
      quietly(async () => {
        const status = load('backend/api/stripe/status.js')
        const lib = load('backend/lib/stripe.js')
        const ask = async () => {
          const res = fakeRes()
          await status({ method: 'GET', headers: { authorization: 'Bearer t' } }, res)
          return res
        }
        const answered = async (rows) => {
          db = entitlementsDb(rows)
          const res = await ask()
          eq(res.code, 200, 'answered')
          return res.body
        }

        db = entitlementsDb()
        db.state.fail = { message: 'connection reset' }
        let res = await ask()
        eq([res.code, res.body?.success, 'supporter' in (res.body || {})], [503, false, false], 'a read error')
        let thrown = null
        await lib.getSupporter(ALEX).catch((e) => (thrown = e))
        ok(thrown && thrown.code === lib.SUPPORTER_READ_FAILED, 'getSupporter throws, coded')

        db.state.fail = 'throw'
        res = await ask()
        eq([res.code, res.body?.success], [503, false], 'a thrown read')

        db = null
        res = await ask()
        eq([res.code, res.body?.success], [503, false], 'no Supabase')

        // Before sql/025 is applied (the backend deploys first): the table isn't there yet.
        db = entitlementsDb()
        db.state.fail = { code: 'PGRST205', message: `Could not find the table 'trackerapp.${ENTITLEMENTS}' in the schema cache` }
        res = await ask()
        eq([res.code, res.body?.success], [503, false], 'no entitlements table yet: unknown, never “not a supporter”')

        let body = await answered([])
        eq([body.success, body.supporter], [true, null], 'no row: answered, not a supporter')
        eq([body.stripeConfigured, body.appStoreConfigured], [true, false], 'which ways to pay this backend has')
        // Without the webhook secret no event is taken, so a payment would never become a badge.
        await withEnv({ STRIPE_WEBHOOK_SECRET: null }, async () => {
          eq((await answered([])).stripeConfigured, false, 'the secret key without the webhook secret: Stripe is not offered')
        })

        body = await answered([entitlement()])
        eq(body.supporter, { active: true, tier: 'monthly', source: 'stripe', sources: ['stripe'] }, 'a row')
        ok(!/cus_|sub_/.test(JSON.stringify(body)), 'no Stripe id leaves the backend')

        body = await answered([entitlement({ state: 'inactive' })])
        eq(body.supporter, { active: false, tier: 'monthly', source: 'stripe', sources: [] }, 'a lapsed row: known, not active')

        // Support bought in the iOS app (sql/025): a DID is a supporter while any of its rows is active.
        body = await answered([entitlement({ state: 'inactive', updated_at: new Date(T0).toISOString() }), appleRow()])
        eq(body.supporter, { active: true, tier: 'yearly', source: 'apple', sources: ['apple'] }, 'an App Store subscription beside a lapsed Stripe one')
        ok(!/2000000123456789|cus_|sub_/.test(JSON.stringify(body)), 'nor an App Store transaction id')

        body = await answered([entitlement(), appleRow()])
        eq(body.supporter, { active: true, tier: 'yearly', source: 'apple', sources: ['apple', 'stripe'] }, 'both: the one changed last names the source, both are listed')

        body = await answered([appleRow({ environment: 'Sandbox', counts: false })])
        eq(body.supporter, { active: false, tier: 'yearly', source: 'apple', sources: [] }, 'a Sandbox purchase lights no badge')

        body = await answered([appleRow({ expires_at: new Date(Date.now() - 2 * DAY).toISOString() })])
        eq(body.supporter?.active, false, 'an App Store period that ran out more than a day ago')

        await withEnv({ APPSTORE_BUNDLE_ID: 'to.atpota.tracker', APPSTORE_APP_APPLE_ID: '6700000000', STRIPE_SECRET_KEY: null }, async () => {
          body = await answered([])
          eq([body.stripeConfigured, body.appStoreConfigured], [false, true], 'the App Store set up, Stripe not')
        })

        // The billing portal: a failed read is never "no Stripe customer on file".
        const portal = load('backend/api/stripe/create-portal-session.js')
        const open = async (rows, fail = null) => {
          db = entitlementsDb(rows)
          db.state.fail = fail
          portalAsked.length = 0
          const r = fakeRes()
          await portal({ method: 'POST', headers: { authorization: 'Bearer t' }, body: {} }, r)
          return r
        }
        eq((await open([], { message: 'timeout' })).code, 503, 'portal: a read error')
        eq((await open([])).code, 404, 'portal: no row')
        let r = await open([entitlement()])
        eq([r.code, r.location, portalAsked], [303, 'https://billing.example/portal', ['cus_1']], 'portal: a customer')
        r = await open([entitlement({ state: 'inactive' })])
        eq([r.code, portalAsked], [303, ['cus_1']], 'portal: a lapsed Stripe supporter still gets in')
        eq((await open([appleRow()])).code, 404, 'portal: an App Store supporter has no Stripe customer')
        r = await open([
          entitlement({ external_id: 'sub_old', state: 'inactive', customer_ref: 'cus_old', updated_at: new Date(T0).toISOString() }),
          entitlement({ external_id: 'sub_new', customer_ref: 'cus_new', updated_at: new Date(T0 - 5 * DAY).toISOString() }),
          appleRow(),
        ])
        eq(portalAsked, ['cus_new'], 'portal: the subscription that is active, not the one changed last')
      }),
    ),
  )
})

await check('backend webhook: a Stripe subscription is one entitlement row; nothing unsigned, out of order or not ours is written; a failed write or lookup is a 500', async () => {
  let db = null
  const customers = new Map()
  const lookups = { retrieve: null, list: null } // a function to answer with instead, when set
  const stubs = {
    './supabase': { getSupabaseClient: () => (db ? db.client : null) },
    stripe: () => ({
      webhooks: {
        constructEvent: (raw, signature) => {
          if (signature !== 'good') throw new Error('No signatures found matching the expected signature')
          return JSON.parse(raw.toString())
        },
      },
      customers: { retrieve: async (id) => (lookups.retrieve ? lookups.retrieve(id) : customers.get(id) || { id, metadata: {} }) },
      checkout: { sessions: { list: async () => (lookups.list ? lookups.list() : { data: [] }) } },
      billingPortal: { sessions: { create: async () => ({ url: 'https://billing.example/portal' }) } },
    }),
    '../../lib/oauth-storage': { frontendSessionStore: { validateWithDetails: async () => ({ userDid: ALEX, error: null }) } },
    '../../lib/config': { frontendUrl: 'https://app.example' },
  }
  const env = { ...NO_APPSTORE, STRIPE_SECRET_KEY: 'sk_test_check', STRIPE_WEBHOOK_SECRET: 'whsec_check', STRIPE_PRICE_MONTHLY: 'price_m', STRIPE_PRICE_YEARLY: 'price_y' }
  await withEnv(env, () =>
    withBackend(stubs, (load) =>
      quietly(async () => {
        const webhook = loadWebhook()
        const status = load('backend/api/stripe/status.js')
        const portal = load('backend/api/stripe/create-portal-session.js')
        const sub = (over = {}) => ({ id: 'sub_1', customer: 'cus_1', status: 'active', metadata: { user_did: ALEX, user_handle: 'alex.example' }, items: { data: [{ price: { id: 'price_m' } }] }, ...over })
        const created = Math.floor(T0 / 1000)
        const post = async (type, object, at = created, signature = 'good') => {
          const res = fakeRes()
          const body = Buffer.from(JSON.stringify({ id: 'evt_1', type, created: at, data: { object } }))
          await webhook({ method: 'POST', headers: { 'stripe-signature': signature }, async *[Symbol.asyncIterator]() { yield body.subarray(0, 10); yield body.subarray(10) } }, res)
          return res
        }
        const supporter = async () => {
          const res = fakeRes()
          await status({ method: 'GET', headers: { authorization: 'Bearer t' } }, res)
          return [res.code, res.body?.supporter ?? null]
        }
        const row = (id = 'sub_1') => db.rows.find((r) => r.provider === 'stripe' && r.external_id === id)

        db = entitlementsDb()
        let res = await post('customer.subscription.created', sub())
        eq([res.code, res.body], [200, { success: true, received: true, event_type: 'customer.subscription.created' }], 'a new subscription')
        eq(db.state.rpc[0], {
          p_provider: 'stripe', p_external_id: 'sub_1', p_did: ALEX, p_state: 'active', p_tier: 'monthly', p_product_id: null, p_environment: null, p_counts: true,
          p_expires_at: null, p_grace_expires_at: null, p_will_renew: null, p_customer_ref: 'cus_1', p_signed_at: new Date(T0).toISOString(),
        }, 'written as one Stripe entitlement, signed at the event’s created; no handle kept')
        eq(await supporter(), [200, { active: true, tier: 'monthly', source: 'stripe', sources: ['stripe'] }], 'and the status reads it back')

        // What Stripe still calls paying, as before entitlements.
        for (const [state, want] of [['trialing', 'active'], ['past_due', 'active'], ['active', 'active'], ['unpaid', 'inactive'], ['canceled', 'inactive'], ['incomplete', 'inactive'], ['incomplete_expired', 'inactive'], ['paused', 'inactive']]) {
          res = await post('customer.subscription.updated', sub({ status: state }), created + 10)
          eq([res.code, row().state], [200, want], `status ${state}`)
        }
        res = await post('customer.subscription.updated', sub({ status: 'active', items: { data: [{ price: { id: 'price_y' } }] } }), created + 20)
        eq([row().state, row().tier], ['active', 'yearly'], 'a change of plan changes the tier')
        res = await post('customer.subscription.updated', sub({ status: 'active', items: { data: [{ price: { id: 'price_other' } }] } }), created + 21)
        eq([row().state, row().tier], ['active', 'yearly'], 'a price this backend doesn’t know leaves the tier')

        // Stripe retries and doesn't deliver in order: an older event never undoes a newer one.
        res = await post('customer.subscription.updated', sub({ status: 'canceled' }), created + 5)
        eq([res.code, row().state], [200, 'active'], 'an older event is answered 200 and not applied')

        res = await post('customer.subscription.deleted', sub({ status: 'canceled', items: undefined }), created + 30)
        eq([res.code, row().state, row().tier, row().customer_ref, row().did], [200, 'inactive', 'yearly', 'cus_1', ALEX], 'deleted: inactive, and the tier and the customer stay')
        eq(await supporter(), [200, { active: false, tier: 'yearly', source: 'stripe', sources: [] }], 'no longer a supporter')
        const r = fakeRes()
        await portal({ method: 'POST', headers: { authorization: 'Bearer t' }, body: {} }, r)
        eq(r.code, 303, 'and the portal still opens for them')
        eq(db.rows.length, 1, 'one subscription, one row, however many events')

        // A second subscription is its own row; the first one's end doesn't touch it.
        res = await post('customer.subscription.created', sub({ id: 'sub_2', customer: { id: 'cus_2' } }), created + 40)
        eq([db.rows.length, row('sub_2').state, row('sub_2').customer_ref, row().state], [2, 'active', 'cus_2', 'inactive'], 'a new subscription, an expanded customer')
        res = await post('customer.subscription.deleted', sub({ status: 'canceled' }), created + 50)
        eq((await supporter())[1]?.active, true, 'deleting the old one again leaves the new one standing')

        // The App Store beside Stripe: cancelling one never clears the other.
        db.rows.push(appleRow())
        res = await post('customer.subscription.deleted', sub({ id: 'sub_2', status: 'canceled' }), created + 60)
        eq(await supporter(), [200, { active: true, tier: 'yearly', source: 'apple', sources: ['apple'] }], 'cancelling Stripe keeps support bought through the App Store')
        eq(db.rows.find((x) => x.provider === 'apple').state, 'active', 'the App Store row is untouched')

        // The write failed: Stripe must hear it, or it never sends the event again.
        db = entitlementsDb([entitlement()])
        for (const [fail, what] of [
          [{ message: 'connection reset' }, 'an error answer'],
          ['throw', 'a request that threw'],
          [{ code: 'PGRST202', message: 'Could not find the function trackerapp.trackerapp_apply_entitlement in the schema cache' }, 'sql/025 not applied yet'],
        ]) {
          db.state.fail = fail
          res = await post('customer.subscription.deleted', sub({ status: 'canceled' }), created + 70)
          eq([res.code, res.body?.success, row().state], [500, false, 'active'], `${what}: 500, so Stripe retries`)
        }
        const kept = db
        db = null
        res = await post('customer.subscription.deleted', sub({ status: 'canceled' }), created + 70)
        eq([res.code, res.body?.success], [500, false], 'no Supabase: 500')
        db = kept
        db.state.fail = null
        res = await post('customer.subscription.deleted', sub({ status: 'canceled' }), created + 70)
        eq([res.code, row().state], [200, 'inactive'], 'the retry lands once the database is back')

        // What it answered before, unchanged.
        db = entitlementsDb()
        res = await post('customer.subscription.created', sub({ metadata: {} }))
        eq([res.code, db.state.rpc.length], [200, 0], 'no DID to give it to: 200, nothing written')
        customers.set('cus_1', { id: 'cus_1', metadata: { user_did: ALEX } })
        res = await post('customer.subscription.created', sub({ metadata: {} }))
        eq([res.code, db.state.rpc[0]?.p_did], [200, ALEX], 'the DID from the customer’s metadata')
        customers.clear()
        db = entitlementsDb()
        res = await post('invoice.paid', { id: 'in_1' })
        eq([res.code, res.body?.event_type, db.state.rpc.length], [200, 'invoice.paid', 0], 'another event: 200, nothing written')
        res = await post('customer.subscription.created', sub(), created, 'forged')
        eq([res.code, db.state.rpc.length], [400, 0], 'a bad signature: 400, nothing written')
        res = fakeRes()
        await webhook({ method: 'GET', headers: {} }, res)
        eq(res.code, 405, 'GET')

        // Nothing unsigned is ever taken. Without the webhook secret the old
        // handler parsed the body as it came: anyone could light a badge on
        // any DID, and an event dated in the future outranked every real one.
        await withEnv({ STRIPE_WEBHOOK_SECRET: null }, async () => {
          db = entitlementsDb()
          for (const [what, at, signature] of [['an unsigned event', created, null], ['one dated 2100', 4102444800, null], ['a signed one', created, 'good']]) {
            res = await post('customer.subscription.created', sub({ metadata: { user_did: 'did:plc:mallory' } }), at, signature)
            eq([res.code, res.body?.success, db.state.rpc.length, db.rows.length], [503, false, 0, 0], `no webhook secret, ${what}: 503, nothing written`)
          }
        })

        // event.created is in whole seconds and Stripe doesn't deliver in order.
        // Checkout makes `created` (incomplete) and `updated` (active) together.
        db = entitlementsDb()
        res = await post('customer.subscription.updated', sub(), created)
        res = await post('customer.subscription.created', sub({ status: 'incomplete' }), created)
        eq([res.code, row().state], [200, 'active'], 'updated (active) then created (incomplete), made in the same second: still active')
        eq(await supporter(), [200, { active: true, tier: 'monthly', source: 'stripe', sources: ['stripe'] }], 'and the status says so')
        db = entitlementsDb()
        await post('customer.subscription.created', sub({ status: 'incomplete' }), created)
        await post('customer.subscription.updated', sub(), created)
        eq(row().state, 'active', 'the same pair in order')
        await post('customer.subscription.deleted', sub({ status: 'canceled' }), created)
        await post('customer.subscription.updated', sub(), created)
        eq(row().state, 'inactive', 'deleted then updated, made in the same second: still inactive')
        res = await post('customer.subscription.deleted', sub({ status: 'canceled' }), created)
        eq([res.code, row().state], [200, 'inactive'], 'a retry of the same event applies again, harmlessly')
        eq(db.state.rpc.map((r) => Date.parse(r.p_signed_at) - T0), [0, 1, 2, 1, 2], 'created, updated and deleted are a millisecond apart within their second')
        await post('customer.subscription.created', sub(), created + 1)
        eq(row().state, 'active', 'and the second after outranks them all')
        const lib = load('backend/lib/stripe.js')
        eq([lib.eventSignedAt('customer.subscription.updated', created), lib.eventSignedAt('customer.subscription.updated', 0), lib.eventSignedAt('customer.subscription.updated', undefined)], [T0 + 1, null, null], 'eventSignedAt: ms, or null without a usable created')

        // "Couldn't ask" is not "nobody": a lookup that failed is a 500, so Stripe sends the event again.
        db = entitlementsDb()
        const down = () => Promise.reject(new Error('Stripe API 503'))
        const gone = () => Promise.reject(Object.assign(new Error('No such customer'), { statusCode: 404, code: 'resource_missing' }))
        lookups.retrieve = down
        res = await post('customer.subscription.created', sub({ metadata: {} }))
        eq([res.code, res.body?.success, db.state.rpc.length], [500, false, 0], 'no DID in the metadata and the customer lookup failed: 500, never a 200')
        lookups.retrieve = null
        lookups.list = down
        res = await post('customer.subscription.created', sub({ metadata: {} }))
        eq([res.code, db.state.rpc.length], [500, 0], 'the checkout-session lookup failed: 500')
        lookups.retrieve = lookups.list = gone
        res = await post('customer.subscription.created', sub({ metadata: {} }))
        eq([res.code, db.state.rpc.length], [200, 0], 'a customer Stripe no longer has is an answer: 200, nothing written')
        lookups.retrieve = lookups.list = null
        customers.set('cus_1', { id: 'cus_1', metadata: { user_did: ALEX } })
        res = await post('customer.subscription.created', sub({ metadata: {} }))
        eq([res.code, db.state.rpc[0]?.p_did], [200, ALEX], 'and the retry, once Stripe answers, lands')
        customers.clear()

        // Only this app's supporter plans light a badge (the App Store path's not_ours).
        db = entitlementsDb()
        const foreign = (over = {}) => sub({ id: 'sub_x', items: { data: [{ price: { id: 'price_other' } }] }, metadata: { user_did: 'did:plc:mallory', source: 'another-app' }, ...over })
        res = await post('customer.subscription.created', foreign())
        eq([res.code, db.state.rpc.length, db.rows.length], [200, 0, 0], 'a subscription on a price that is not a supporter plan: 200, nothing written')
        res = await post('customer.subscription.deleted', foreign({ status: 'canceled', items: undefined }), created + 1)
        eq([res.code, db.rows.length], [200, 0], 'nor its end')
        db.state.fail = { message: 'connection reset' }
        res = await post('customer.subscription.created', foreign())
        eq([res.code, res.body?.success], [500, false], 'whether it is on file couldn’t be read: 500, never a silent skip')
        db.state.fail = null
        // One already on file is followed whatever its price says now (the env's prices can change).
        db = entitlementsDb([entitlement({ external_id: 'sub_x', tier: 'monthly' })])
        res = await post('customer.subscription.deleted', foreign({ status: 'canceled', metadata: { user_did: ALEX } }), created + 1)
        eq([res.code, row('sub_x').state, row('sub_x').tier], [200, 'inactive', 'monthly'], 'a subscription on file still ends after its price left the env')
        db = entitlementsDb()
        const reads = db.state.reads
        await post('customer.subscription.created', sub())
        eq(db.state.reads, reads, 'a supporter plan is written without asking whether it is on file')

        const hook = code('backend/api/stripe/webhooks.js')
        ok(!/upsertSupporter|trackerapp_supporters\b/.test(hook + code('backend/lib/stripe.js')), 'nothing writes the old table (now a view)')
      }),
    ),
  )
})

await check('backend checkout: the DID is the session’s and the price the plan’s, never the form’s', async () => {
  const asked = []
  let session = { userDid: ALEX, error: null }
  const stubs = {
    './supabase': { getSupabaseClient: () => null },
    stripe: () => ({
      checkout: {
        sessions: {
          create: async (args) => {
            asked.push(args)
            return { url: 'https://checkout.example/pay' }
          },
        },
      },
    }),
    '../../lib/oauth-storage': { frontendSessionStore: { validateWithDetails: async (token) => (token === 't' ? session : { userDid: null, error: null }) } },
    '../../lib/config': { frontendUrl: 'https://app.example' },
  }
  const env = { STRIPE_SECRET_KEY: 'sk_test_check', STRIPE_WEBHOOK_SECRET: 'whsec_check', STRIPE_PRICE_MONTHLY: 'price_m', STRIPE_PRICE_YEARLY: 'price_y' }
  await withEnv(env, () =>
    withBackend(stubs, (load) =>
      quietly(async () => {
        const checkout = load('backend/api/stripe/create-checkout-session.js')
        const start = async (body, headers = {}) => {
          asked.length = 0
          const res = fakeRes()
          await checkout({ method: 'POST', headers, body }, res)
          return res
        }
        const sold = () => asked.map((a) => [a.line_items[0].price, a.metadata.user_did, a.subscription_data.metadata.user_did])

        let res = await start({ plan: 'monthly', session_token: 't', user_handle: 'alex.example' })
        eq([res.code, res.location, sold()], [303, 'https://checkout.example/pay', [['price_m', ALEX, ALEX]]], 'a form with the session token')
        eq(asked[0].metadata, { user_did: ALEX, user_handle: 'alex.example', plan: 'monthly', source: 'tracker-app' }, 'the metadata the webhook reads')
        res = await start({ plan: 'yearly' }, { authorization: 'Bearer t' })
        eq([res.code, sold()], [303, [['price_y', ALEX, ALEX]]], 'or a Bearer header')

        // Whoever pays no longer chooses the DID that wears the badge, or the price.
        res = await start({ plan: 'monthly', session_token: 't', user_did: 'did:plc:mallory', price_id: 'price_other' })
        eq([res.code, sold()], [303, [['price_m', ALEX, ALEX]]], 'a DID and a price in the form are not read')
        res = await start({ plan: 'monthly', user_did: 'did:plc:mallory' })
        eq([res.code, asked.length], [401, 0], 'no session: 401, nothing asked of Stripe')
        res = await start({ plan: 'monthly', session_token: 'someone-elses' })
        eq([res.code, asked.length], [401, 0], 'a token nobody holds: 401')
        res = await start({ plan: 'monthly', session_token: ['t'] })
        eq([res.code, asked.length], [401, 0], 'a token that is not a string: 401')
        session = { userDid: null, error: 'QUERY_ERROR' }
        res = await start({ plan: 'monthly', session_token: 't' })
        eq([res.code, asked.length], [503, 0], 'a session store that failed: 503 (try again), never a 401')
        session = { userDid: ALEX, error: null }
        for (const body of [{ session_token: 't' }, { plan: 'lifetime', session_token: 't' }, { price_id: 'price_other', session_token: 't' }, { plan: ['monthly'], session_token: 't' }, { plan: 'constructor', session_token: 't' }]) {
          res = await start(body)
          eq([res.code, asked.length], [400, 0], `no such plan (${JSON.stringify(body.plan ?? body.price_id ?? null)}): 400`)
        }
        res = fakeRes()
        await checkout({ method: 'GET', headers: {} }, res)
        eq(res.code, 405, 'GET')

        // Without the webhook secret the webhook takes no event: nothing is sold.
        await withEnv({ STRIPE_WEBHOOK_SECRET: null }, async () => {
          res = await start({ plan: 'monthly', session_token: 't' })
          eq([res.code, asked.length], [503, 0], 'no webhook secret: 503, nothing sold')
        })
      }),
    ),
  )

  // The web's side of it: the form carries the session token.
  const posted = []
  const before = globalThis.document
  globalThis.document = {
    createElement: (tag) => (tag === 'form' ? { fields: {}, appendChild(input) { this.fields[input.name] = input.value }, submit() { posted.push({ action: this.action, method: this.method, fields: this.fields }) } } : {}),
    body: { appendChild() {} },
  }
  try {
    const Sup = await load('src/services/supporterService.js', { './supabase.js': 'export const supabase = null' }, { VITE_BACKEND_URL: 'https://bff.example/' })
    Sup.startCheckout({ sessionToken: 'tok', session: { did: ALEX, handle: 'alex.example' } }, 'yearly')
    eq(posted, [{ action: 'https://bff.example/api/stripe/create-checkout-session', method: 'POST', fields: { plan: 'yearly', session_token: 'tok', user_did: ALEX, user_handle: 'alex.example' } }], 'startCheckout posts the plan and the session token (and the DID an older backend read)')
    let thrown = null
    try {
      Sup.startCheckout({ session: { did: ALEX } }, 'monthly')
    } catch (e) {
      thrown = e
    }
    eq([thrown?.message, posted.length], ['Not signed in.', 1], 'with no session token it posts nothing')
  } finally {
    globalThis.document = before
  }
})

await check('the Support sheet: support through the App Store has nothing to manage on the web', () => {
  const rows = code('src/screens/settings/SettingsRows.jsx')
  ok(/const appStoreOnly = support\.isSupporter && supportSources\.includes\('apple'\) && !supportSources\.includes\('stripe'\)/.test(rows), 'App Store only: an active Apple source and no Stripe one')
  ok(/supportSources = Array\.isArray\(support\.supporter\?\.sources\) \? support\.supporter\.sources : \[\]/.test(rows), 'a status without sources (an older backend) reads as before')
  ok(/support\.isSupporter \? manageOnPatreon \|\| \(support\.showStripe && !appStoreOnly\) : /.test(rows), 'the Manage button counts only where it is drawn')
  ok(/manageOnPatreon \? \([\s\S]*?\) : appStoreOnly \? \(\s*<p className=\{s\.sheetNote\}>You support the app through the App Store\. You can change it in your Apple Account settings\.<\/p>\s*\) : \(\s*support\.showStripe && \(/.test(rows), 'Patreon first, then the App Store line in place of Manage your support')
  eq((rows.match(/Manage your support/g) || []).length, 1, 'one Manage your support button')
  ok(!/apps\.apple\.com|itms-apps|finance-app/.test(rows), 'the line is words, not a link to Apple')
  const svc = code('src/services/supporterService.js')
  ok(/supporter: data\.supporter \|\| null/.test(svc), 'fetchSupportInfo passes the supporter through whole, sources and all')
})

await check('useSupporters: no AppView, no reads', async () => {
  globalThis.__supCalls.length = 0
  const D = await load('src/hooks/useSupporters.js', { 'services/supporterService.js': SUP_STUB, 'services/supabase.js': 'export const supabase = null' })
  D.requestSupporters(['did:plc:priya'])
  eq(globalThis.__supCalls.length, 0)
  ok(!D.isKnownSupporter('did:plc:priya'), 'nobody wears the badge')
})

/* ------------------------------------------------------------ feed cards */

const F = await import('../src/utils/friendsFeed.js')
const item = (id, did, minute, sup) => ({ id, uri: `at://${did}/to.atpota.tracker.entry/${id}`, actorDid: did, loggedAt: `2026-10-18T19:${String(minute).padStart(2, '0')}:00.000Z`, date: '2026-10-18', ...(sup === undefined ? {} : { actorSupporter: sup }) })

await check('friendsFeed: a card carries actorSupporter', () => {
  const [a] = F.clusterItems([item('a1', 'did:plc:a', 10, false), item('a2', 'did:plc:a', 12, true)])
  eq(a.actorSupporter, true, 'true from any item')
  const [b] = F.clusterItems([item('b1', 'did:plc:b', 10, false), item('b2', 'did:plc:b', 12)])
  eq(b.actorSupporter, false, 'false only from the AppView’s rows')
  const [c] = F.clusterItems([item('c1', 'did:plc:c', 10)])
  eq(c.actorSupporter, null, 'unknown without one')
})

await check('friendsFeed: your merged items keep the AppView’s supporter flag', () => {
  const app = [{ ...item('m1', 'did:plc:me', 10, true), likeCount: 2 }]
  const own = [{ ...item('m1', 'did:plc:me', 10), actorName: 'Alex' }, item('m2', 'did:plc:me', 20)]
  const merged = F.mergeOwnItems(app, own)
  eq(merged.map((i) => [i.id, i.actorSupporter ?? null, i.actorName || null]), [
    ['m1', true, 'Alex'],
    ['m2', null, null],
  ])
})

/* --------------------------------------------------------- the badge, copy */

await check('the supporter badge: D15’s chip, neutral, named by its words', () => {
  const badge = read('src/screens/you/SupporterBadge.jsx')
  const profile = read('src/screens/profile/Profile.jsx')
  ok(/tone=\{xs \? 'badge' : 'neutral'\}/.test(badge) && /Icons\.heart/.test(badge) && />\s*Supporter\s*</.test(badge), 'neutral chip, heart, the word')
  ok(/Chip tone="neutral" size="sm" icon=\{<Icons\.heart size=\{14\} \/>\}[^>]*>\s*Supporter/.test(profile), 'the profile head draws the same chip')
  ok(!/color=|data-label|brick/.test(badge.replace(/^\s*\/\/.*$/gm, '')), 'never coloured')
  for (const f of ['src/screens/you/You.jsx', 'src/screens/friends/FriendCard.jsx', 'src/screens/friends/FeedThread.jsx', 'src/screens/leaderboard/Leaderboard.jsx']) ok(/SupporterBadge/.test(read(f)), `${f} wears it`)
  ok(/useSupporterSet\(board\.rows/.test(read('src/screens/leaderboard/Leaderboard.jsx')), 'the leaderboard asks once for its rows')
})

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
