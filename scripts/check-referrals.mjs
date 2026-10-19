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
 *                          (one batched loadSupporterSet), never per row, and
 *                          a primed answer is never asked again
 *   utils/friendsFeed.js   a card carries actorSupporter (true from any item,
 *                          false only from the AppView's rows, else null), and
 *                          your merged items keep the AppView's flag
 *
 *   node scripts/check-referrals.mjs     → exits 0, prints a line per check
 */
import fs from 'node:fs'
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
  ok(live.known && !live.figure && live.line === 'Nobody has joined through your link yet.', 'live 0 is a fact')
  eq(R.countWords({ count: 3, state: 'unknown' }), { known: true, figure: '3', noun: 'people joined through your link', line: '' }, 'a count above 0 proves itself')
  eq(R.countWords({ count: 1, state: 'live' }).noun, 'person joined through your link')
  eq(R.countWords({ count: 1200, state: 'live' }).figure, '1,200')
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
  eq(R.answerWords(null, 'Mira'), '')
  eq(R.inviteQuestion('Mira Okafor'), 'Did Mira Okafor invite you?')
  eq(R.inviteQuestion(null), 'Did someone invite you?')
  ok(/public record/.test(R.INVITE_PUBLIC) && /names who invited you/.test(R.INVITE_PUBLIC), 'the honest line')
  for (const s of [R.INVITE_PUBLIC, R.INVITES_PUBLIC, R.answerWords('yes', 'A', { offline: true, followed: true })]) ok(!/—|!/.test(s), `no em dash or exclamation: ${s}`)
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
})

/* ------------------------------------------------------------ supporters */

const SUP_STUB = `
export async function loadSupporterSet(dids) {
  globalThis.__supCalls.push([...dids])
  await new Promise((r) => setTimeout(r, 5))
  return new Set(dids.filter((d) => globalThis.__supporters.has(d)))
}`
globalThis.__supCalls = []
globalThis.__supporters = new Set(['did:plc:priya'])
const S = await load('src/hooks/useSupporters.js', {
  'services/feedService.js': SUP_STUB,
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

await check('useSupporters: no AppView, no reads', async () => {
  globalThis.__supCalls.length = 0
  const D = await load('src/hooks/useSupporters.js', { 'services/feedService.js': SUP_STUB, 'services/supabase.js': 'export const supabase = null' })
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
