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
 *                          supporter null; the portal says so too, not 404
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
 * Bundle `rel` with esbuild (import.meta.env empty, so the AppView is unset)
 * and import it. `stubs` maps a path suffix ("services/feedService.js") to a
 * module's source, for the imports a check replaces.
 */
async function load(rel, stubs = {}) {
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
    define: { 'import.meta.env': '{}', 'process.env.NODE_ENV': '"production"' },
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
  const asked = code('src/screens/onboarding/InvitedStep.jsx')
  ok((first.match(/useReferralInvite\(/g) || []).length === 1 && !/useReferralInvite|acceptReferral|declineReferral|followUser|getProfiles/.test(asked), 'the step that asks first is the same hook, held by first run')
  ok(/INVITE_PUBLIC/.test(asked) && /CREDIT/.test(asked) && /Also follow them/.test(asked), 'and says the same things')
  ok((code('src/hooks/useReferralInvite.js').match(/useState\(true\)|setFollow\(true\)/g) || []).length === 2, 'Also follow them starts ticked (D-73)')
})

await check('the invite a link carries: kept until it is answered, and asked about once (D-73)', () => {
  const kept = new Map()
  globalThis.localStorage = { getItem: (k) => (kept.has(k) ? kept.get(k) : null), setItem: (k, v) => void kept.set(k, String(v)), removeItem: (k) => void kept.delete(k) }
  const open = (address, opts) => {
    globalThis.window = { location: new URL(`https://ethogram.app${address}`) }
    svc.captureRefFromUrl(opts)
  }
  const now = () => [kept.get('tracker-pending-ref') ?? null, svc.getPendingRef(), svc.getPendingInvite(), svc.getPendingVia()]
  try {
    eq(now(), [null, null, null, 'link'], 'nothing')
    open('/?ref=mira.example.com')
    eq(now(), ['mira.example.com', 'mira.example.com', null, 'link'], 'a shared link names who shared it, and invites nobody')
    open('/invite/mira.example.com')
    eq(now(), ['mira.example.com#app', 'mira.example.com', { ref: 'mira.example.com', to: 'app' }, 'link'], 'an invite to the app')
    open('/invite/mira.example.com/challenge/did:plc:jonas/3kabc')
    eq(now()[2], { ref: 'mira.example.com', to: 'challenge' }, 'to a challenge')
    eq(svc.getPendingVia(), 'challenge', 'as the record says it')
    open('/invite/did:plc:mira/group/longrun.example.com')
    eq([now()[2], svc.getPendingVia()], [{ ref: 'did:plc:mira', to: 'group' }, 'group'], 'to a group, by someone’s DID')
    eq(svc.pendingAsked(), false, 'not asked yet')
    svc.markPendingAsked()
    eq([svc.pendingAsked(), svc.getPendingInvite(), svc.getPendingVia()], [true, { ref: 'did:plc:mira', to: 'group' }, 'group'], 'asked, and the rest kept')
    open('/trackers')
    eq(svc.pendingAsked(), true, 'another page changes nothing')
    open('/?ref=sam.example.com')
    eq(svc.getPendingRef(), 'did:plc:mira', 'whoever invited them stands over a link shared by another')
    svc.clearPendingRef()
    open('/?ref=sam.example.com')
    svc.markPendingAsked()
    eq([now()[0], svc.getPendingRef(), svc.pendingAsked(), svc.getPendingInvite()], ['sam.example.com##asked', 'sam.example.com', true, null], 'asked about a plain link')
    svc.clearPendingRef()
    svc.markPendingAsked()
    eq(now(), [null, null, null, 'link'], 'answered: nothing is left to ask about')
  } finally {
    delete globalThis.localStorage
    delete globalThis.window
  }
})

await check('being invited: who it was from, where a visitor and a new account see it (D-73)', () => {
  for (const f of ['src/screens/landing/Landing.jsx', 'src/screens/auth/AuthFrame.jsx', 'src/app/PublicBar.jsx']) ok(/<InvitedBy/.test(code(f)), `${f} says who invited you`)
  const line = code('src/screens/invite/InvitedBy.jsx') + code('src/hooks/useInviter.js')
  ok(/getPendingInvite/.test(line) && !/getPendingRef/.test(line), 'only for an invite, never for a plain shared link')
  ok(!/trackerStore|acceptReferral|oauthClient/.test(line), 'and it writes nothing')
  const prompt = code('src/app/effects/InviterPrompt.jsx')
  ok(/shouldAskInviter/.test(prompt) && prompt.indexOf('markPendingAsked()') < prompt.indexOf('openReferral('), 'asked once, by the one rule')
  ok(/'referral'/.test(code('src/app/overlays.js').match(/OVERLAY_NEEDS_ACCOUNT = .*/)[0]), 'its sheet closes with the account')
  const store = code('src/state/trackerStore.js')
  const find = store.slice(store.indexOf('async function resolvePendingReferrer'))
  ok(find.slice(0, 1400).indexOf('HTTP 400') > 0, 'an invite that couldn’t be looked up is kept')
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

await check('the Support sheet: a Stripe plan that counts keeps Manage your support (supportSheetChoice)', async () => {
  const H = await load('src/hooks/useSupportInfo.js', {
    'services/supporterService.js': `export const PATREON_URL = ''; export const stripeEnabled = true; export function startCheckout() {} export function openBillingPortal() {} export async function fetchSupportInfo() { return { ok: false } }`,
    'hooks/useAuth.js': 'export function useAuth() { return {} }',
    'state/toastStore.js': 'export function pushToast() {}',
  })
  const pick = (supporter, { showStripe = true, patreonUrl = 'https://patreon.example/app' } = {}) =>
    H.supportSheetChoice({ isSupporter: !!supporter?.active, supporter, showStripe, patreonUrl })
  // The sheet's own order: Patreon, the Apple line, the portal, else nothing to press.
  const sheet = (c) => (c.manageOnPatreon ? 'patreon' : c.appStoreOnly ? 'apple-note' : c.manageStripe ? 'stripe' : 'none')
  // Patreon entered by hand after a Stripe plan: the newest row is Patreon's.
  const both = { active: true, tier: 'monthly', source: 'patreon', sources: ['patreon', 'stripe'] }
  eq(sheet(pick(both)), 'stripe', 'Patreon newest with a Stripe plan: Manage your support, so the plan can be cancelled from Settings')
  ok(pick(both).actions, 'and the sheet has something to press')
  eq(sheet(pick(both, { showStripe: false })), 'patreon', 'with Stripe off, Manage on Patreon (never no button at all)')
  ok(pick(both, { showStripe: false }).actions, 'which is something to press')
  eq(sheet(pick({ active: true, source: 'patreon', sources: ['patreon'] })), 'patreon', 'Patreon only: Manage on Patreon')
  const noLink = pick({ active: true, source: 'patreon', sources: ['patreon'] }, { patreonUrl: '' })
  ok(sheet(noLink) === 'none' && !noLink.actions, 'Patreon only, no Patreon link: nothing to press (never the portal, which has no customer to open)')
  const stripeOff = pick({ active: true, source: 'stripe', sources: ['stripe'] }, { showStripe: false })
  ok(sheet(stripeOff) === 'none' && !stripeOff.actions, 'Stripe only with Stripe off: nothing to press')
  eq(sheet(pick({ active: true, source: 'stripe', sources: ['patreon', 'stripe'] })), 'stripe', 'Stripe newest: Manage your support')
  eq(sheet(pick({ active: true, source: 'apple', sources: ['apple'] })), 'apple-note', 'App Store only: the Apple Account line')
  ok(!pick({ active: true, source: 'apple', sources: ['apple'] }).actions, 'with nothing to press')
  eq(sheet(pick({ active: true, source: 'apple', sources: ['apple', 'stripe'] })), 'stripe', 'App Store and Stripe: Manage your support')
  eq(sheet(pick({ active: true, source: 'patreon', sources: ['apple', 'patreon'] })), 'patreon', 'App Store and Patreon, Patreon newest: Manage on Patreon')
  eq(sheet(pick({ active: true, source: 'apple', sources: ['apple', 'patreon'] })), 'apple-note', 'App Store and Patreon, App Store newest: the Apple Account line')
  // An older backend sends `source` and no `sources`.
  eq(sheet(pick({ active: true, tier: 'monthly', source: 'stripe' })), 'stripe', 'no sources, Stripe: Manage your support')
  eq(sheet(pick({ active: true, source: 'patreon' })), 'patreon', 'no sources, Patreon: Manage on Patreon')
  const none = pick(null)
  ok(!none.manageOnPatreon && !none.appStoreOnly && none.actions, 'not a supporter: checkout and Patreon to press')
  ok(!pick(null, { showStripe: false, patreonUrl: '' }).actions, 'nothing set up: nothing to press')
  const rows = code('src/screens/settings/SupportSheet.jsx')
  ok(/supportSheetChoice\(support\)/.test(rows) && !/source === 'patreon'/.test(rows) && /\bmanageStripe && \(/.test(rows) && !/support\.showStripe && \(\s*<div className=\{s\.actions\}>\s*<Button ref=\{supportRef\} variant="secondary" size="sm" onClick=\{support\.manage\}/.test(rows),
    'the sheet reads the choice, not its own copy of the rule (Manage your support on manageStripe)')
})

/**
 * Require a backend (CommonJS) file fresh, with `stubs` mapping a require
 * specifier exactly ('./supabase', 'stripe') to the module it returns.
 */
const requireCjs = createRequire(import.meta.url)
function loadBackend(rel, stubs = {}) {
  const backend = path.join(ROOT, 'backend') + path.sep
  for (const k of Object.keys(requireCjs.cache)) if (k.startsWith(backend)) delete requireCjs.cache[k]
  const original = Module._load
  Module._load = function (request, ...rest) {
    if (Object.prototype.hasOwnProperty.call(stubs, request)) return stubs[request]
    return original.call(this, request, ...rest)
  }
  try {
    return requireCjs(path.join(ROOT, rel))
  } finally {
    Module._load = original
  }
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

await check('backend status: a supporter row it couldn’t read is a 503, never “not a supporter”', async () => {
  let client = null
  // The entitlement rows (sql/027): lib/supporters.js#liveStore reads a DID's
  // rows as a list (the query awaited), one row through maybeSingle, and its
  // Anisota membership from sql/037's view, where nobody here has one.
  const supabaseClient = (answer) => ({
    from: (table) => {
      const said = () => (table === 'trackerapp_anisota_members' && !answer().error ? { data: [], error: null } : answer())
      const q = {
        select: () => q,
        eq: () => q,
        limit: () => q,
        maybeSingle: async () => said(),
        then: (resolve, reject) => Promise.resolve().then(said).then(resolve, reject),
      }
      return q
    },
  })
  const day = 864e5
  const entitlement = (o) => ({
    did: 'did:plc:alex',
    state: 'active',
    tier: 'monthly',
    counts: true,
    expires_at: null,
    grace_expires_at: null,
    environment: null,
    customer_ref: null,
    signed_at: new Date(Date.now() - day).toISOString(),
    updated_at: new Date(Date.now() - day).toISOString(),
    ...o,
  })
  const stripeRow = entitlement({ provider: 'stripe', external_id: 'sub_1', customer_ref: 'cus_1' })
  const lapsedStripe = entitlement({ provider: 'stripe', external_id: 'sub_0', state: 'inactive', customer_ref: 'cus_1', signed_at: new Date(Date.now() - 90 * day).toISOString(), updated_at: new Date(Date.now() - 90 * day).toISOString() })
  const appleRow = entitlement({ provider: 'apple', external_id: '2000000999', tier: 'yearly', environment: 'Production', expires_at: new Date(Date.now() + 300 * day).toISOString() })
  const stubs = {
    './supabase': { getSupabaseClient: () => client },
    stripe: () => ({ billingPortal: { sessions: { create: async () => ({ url: 'https://billing.example/portal' }) } } }),
    '../../lib/oauth-storage': { frontendSessionStore: { validateWithDetails: async () => ({ userDid: 'did:plc:alex', error: null }) } },
    '../../lib/config': { frontendUrl: 'https://app.example' },
  }
  const status = loadBackend('backend/api/stripe/status.js', stubs)
  const lib = loadBackend('backend/lib/stripe.js', stubs)
  const ask = async () => {
    const res = fakeRes()
    await status({ method: 'GET', headers: { authorization: 'Bearer t' } }, res)
    return res
  }
  const quiet = console.error
  console.error = () => {}
  try {
    client = supabaseClient(() => ({ data: null, error: { message: 'connection reset' } }))
    let res = await ask()
    eq([res.code, res.body?.success, 'supporter' in (res.body || {})], [503, false, false], 'a read error')
    let thrown = null
    await lib.getSupporter('did:plc:alex').catch((e) => (thrown = e))
    ok(thrown && thrown.code === lib.SUPPORTER_READ_FAILED, 'getSupporter throws, coded')

    client = supabaseClient(() => {
      throw new Error('fetch failed')
    })
    res = await ask()
    eq([res.code, res.body?.success], [503, false], 'a thrown read')

    client = null
    res = await ask()
    eq([res.code, res.body?.success], [503, false], 'no Supabase')

    client = supabaseClient(() => ({ data: [], error: null }))
    res = await ask()
    eq([res.code, res.body?.success, res.body?.supporter], [200, true, null], 'no row: answered, not a supporter')
    eq(res.body?.appStoreConfigured, false, 'the App Store unset: appStoreConfigured false')

    client = supabaseClient(() => ({ data: [stripeRow], error: null }))
    res = await ask()
    eq([res.code, res.body?.supporter], [200, { active: true, tier: 'monthly', source: 'stripe', sources: ['stripe'], endedAt: null }], 'a row')

    // The union (docs/SUPPORTERS.md): an App Store subscription beside a lapsed Stripe one.
    client = supabaseClient(() => ({ data: [lapsedStripe, appleRow], error: null }))
    res = await ask()
    eq([res.code, res.body?.supporter], [200, { active: true, tier: 'yearly', source: 'apple', sources: ['apple'], endedAt: null }], 'Apple active, Stripe lapsed')

    client = supabaseClient(() => ({ data: [stripeRow, appleRow], error: null }))
    res = await ask()
    eq(res.body?.supporter?.sources, ['apple', 'stripe'], 'both counting: both sources (PROVIDERS order)')

    client = supabaseClient(() => ({ data: [lapsedStripe], error: null }))
    res = await ask()
    eq([res.code, res.body?.supporter], [200, { active: false, tier: 'monthly', source: 'stripe', sources: [], endedAt: res.body?.supporter?.endedAt }], 'only a lapsed row: not active')

    // The billing portal: a failed read is never "no Stripe customer on file".
    const key = process.env.STRIPE_SECRET_KEY
    process.env.STRIPE_SECRET_KEY = 'sk_test_check'
    try {
      const portal = loadBackend('backend/api/stripe/create-portal-session.js', stubs)
      const open = async () => {
        const r = fakeRes()
        await portal({ method: 'POST', headers: { authorization: 'Bearer t' }, body: {} }, r)
        return r
      }
      client = supabaseClient(() => ({ data: null, error: { message: 'timeout' } }))
      eq((await open()).code, 503, 'portal: a read error')
      client = supabaseClient(() => ({ data: [], error: null }))
      eq((await open()).code, 404, 'portal: no row')
      client = supabaseClient(() => ({ data: [appleRow], error: null }))
      eq((await open()).code, 404, 'portal: an App Store supporter has no Stripe customer')
      client = supabaseClient(() => ({ data: [stripeRow], error: null }))
      const r = await open()
      eq([r.code, r.location], [303, 'https://billing.example/portal'], 'portal: a customer')
      client = supabaseClient(() => ({ data: [lapsedStripe, appleRow], error: null }))
      const lapsed = await open()
      eq([lapsed.code, lapsed.location], [303, 'https://billing.example/portal'], 'portal: a lapsed Stripe supporter still reaches it')
    } finally {
      if (key === undefined) delete process.env.STRIPE_SECRET_KEY
      else process.env.STRIPE_SECRET_KEY = key
    }
  } finally {
    console.error = quiet
  }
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
const item = (id, did, minute, sup) => ({ id, uri: `at://${did}/app.ethogram.entry/${id}`, actorDid: did, loggedAt: `2026-10-18T19:${String(minute).padStart(2, '0')}:00.000Z`, date: '2026-10-18', ...(sup === undefined ? {} : { actorSupporter: sup }) })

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

await check('the supporter badge: a mark, neutral, named Supporter, and a press says what it means (D-47)', () => {
  const badge = read('src/screens/you/SupporterBadge.jsx')
  const profile = read('src/screens/profile/Profile.jsx')
  const code = badge.replace(/^\s*\/\/.*$/gm, '')
  ok(/Icons\.supporter/.test(code) && !/<Chip\b/.test(code) && !/>\s*Supporter\s*</.test(code), 'the seal mark, no chip and no word on it')
  ok(/aria-label=\{SUPPORTER_BADGE_NAME\}/.test(code) && /title=\{SUPPORTER_BADGE_NAME\}/.test(code) && /aria-haspopup="dialog"/.test(code), 'a button named Supporter, which a pointer resting on it reads too')
  ok(/openSupporter\(\{ name, own \}\)/.test(code) && /stopPropagation\(\)/.test(code), 'a press opens its sheet, and never the card round it')
  ok(/still \?/.test(code) && /className="sr"> · \{SUPPORTER_BADGE_NAME\}/.test(code), 'inside a link it is the mark alone, still named')
  ok(/<SupporterBadge name=\{[^}]+\} inline \/>/.test(profile) && !/>\s*Supporter\s*</.test(profile), 'the profile head wears the same mark after the name, not a chip')
  ok(!/color=|data-label|brick/.test(code), 'never coloured')
  ok(/<SupporterBadge size="xs" still \/>/.test(read('src/screens/leaderboard/Leaderboard.jsx')), 'a leaderboard row is a link, so its mark is not a button')
  for (const f of ['src/screens/you/You.jsx', 'src/screens/friends/FriendCard.jsx', 'src/screens/friends/FeedThread.jsx', 'src/screens/leaderboard/Leaderboard.jsx']) ok(/SupporterBadge/.test(read(f)), `${f} wears it`)
  ok(/useSupporterSet\(board\.rows/.test(read('src/screens/leaderboard/Leaderboard.jsx')), 'the leaderboard asks once for its rows')
})

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
