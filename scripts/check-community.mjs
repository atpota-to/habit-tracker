#!/usr/bin/env node
/**
 * Community challenges, the ones the app hosts (D-81, docs/COMMUNITY.md):
 * which challenges are one (src/utils/community.js), whose notifications they
 * are and for how long, the page's sections and a card's words
 * (utils/communityView.js), what Groups and challenges and Friends offer
 * (utils/friendsGroups.js), what makes one in the app's account
 * (utils/groups.js' draft), the address, its card, the store end to end over a
 * fake host (bundled by esbuild, the reads stubbed), the harness's own, and
 * which files may load what.
 *
 *   node scripts/check-community.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'Europe/London'

import { existsSync, readFileSync, readdirSync, statSync } from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { APP_NAME } from '../src/constants/app.js'
import { COMMUNITY_KEPT, COMMUNITY_OWNER_DID, COMMUNITY_OWNER_HANDLE, COMMUNITY_PAGE, COMMUNITY_PATH } from '../src/constants/community.js'
import { NEWS_OWNER_DID } from '../src/constants/news.js'
import * as C from '../src/utils/community.js'
import * as V from '../src/utils/communityView.js'
import { featuredFromCommunity, featuredKicker, joinableCommunity } from '../src/utils/friendsGroups.js'
import { ABOUT_MAX, challengeFields, emptyDraft, eyebrowFor } from '../src/utils/groups.js'
import { challengeMeta } from '../src/utils/homeModel.js'
import { targetFor, textFor, TYPE_WORD } from '../src/utils/notifications.js'
import { notificationQuote, notificationTitle } from '../src/utils/youNotifications.js'
import { challengeCard, previewTarget } from '../src/utils/pagePreview.js'
import { cardFor } from '../og/read.js'
import { COMMUNITY_MODES, COMMUNITY_PEOPLE, buildCommunityFixture } from './preview/community.mjs'

const ROOT = path.dirname(path.dirname(fileURLToPath(import.meta.url)))
const read = (rel) => readFileSync(path.join(ROOT, rel), 'utf8')

let failures = 0
let checks = 0
function ok(cond, what) {
  checks++
  if (!cond) {
    failures++
    console.error(`    ✗ ${what}`)
  }
}
const same = (a, b, what) => {
  const A = JSON.stringify(a)
  const B = JSON.stringify(b)
  checks++
  if (A !== B) {
    failures++
    console.error(`    ✗ ${what}\n        got  ${A}\n        want ${B}`)
  }
}
async function group(name, fn) {
  const before = failures
  await fn()
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
}

const ME = 'did:plc:check7community7me'
const NSID = 'app.ethogram.challenge'
const NOW = new Date('2026-10-18T20:20:00.000Z')
const uri = (rkey, did = COMMUNITY_OWNER_DID) => `at://${did}/${NSID}/${rkey}`
const day = (d) => `2026-${d}T12:00:00.000Z`
const value = (over = {}) => ({
  $type: NSID,
  name: 'Outside every day',
  substrate: 'number',
  goal: { type: 'streak', cadence: { frequency: 'daily' } },
  template: { inputMethod: 'toggle' },
  visibility: 'public',
  startDate: day('10-14'),
  endDate: day('11-12'),
  createdAt: '2026-10-09T09:30:00.000Z',
  ...over,
})
const one = (rkey, over, did) => ({ uri: uri(rkey, did), cid: `cid-${rkey}`, value: value(over) })

// ---- which are one ------------------------------------------------------------------

await group('which challenges are one', () => {
  ok(C.isCommunity(one('a')), 'the app’s own account’s, public and open')
  ok(C.isCommunity(one('a', { visibility: undefined })), 'with no visibility said, which is public')
  ok(C.isCommunity(one('a', { allowlist: [] })), 'with an empty list of people')
  const not = {
    'anyone else’s, whatever it says': { uri: uri('a', ME), value: value({ community: true }) },
    'one it keeps to its link': one('a', { visibility: 'unlisted' }),
    'one for the people it invited': one('a', { allowlist: [ME] }),
    'one with no name': one('a', { name: '  ' }),
    'one that counts nothing': one('a', { substrate: undefined }),
    'another record of that account’s': { uri: `at://${COMMUNITY_OWNER_DID}/app.ethogram.number/a`, value: value() },
    'an account whose DID begins the same': { uri: `at://${COMMUNITY_OWNER_DID}x/${NSID}/a`, value: value() },
    'one in a space': { uri: `at:space/${COMMUNITY_OWNER_DID}/app.ethogram.group/x/${COMMUNITY_OWNER_DID}/${NSID}/a`, value: value() },
    'a row with no record': { uri: uri('a') },
    'nothing': null,
  }
  for (const [what, c] of Object.entries(not)) ok(!C.isCommunity(c), `not ${what}`)
  ok(C.isCommunityUri(uri('a')) && !C.isCommunityUri(uri('')) && !C.isCommunityUri(null), 'and by its address alone')
  const list = C.communityOf([one('old', { createdAt: '2026-09-01T00:00:00.000Z' }), one('new'), one('new'), one('mine', {}, ME), null])
  same(list.map((c) => c.uri), [uri('new'), uri('old')], 'a list of them: each once, the newest made first')
  ok(COMMUNITY_OWNER_DID === NEWS_OWNER_DID && COMMUNITY_OWNER_HANDLE === 'ethogram.app', 'the account is the one that publishes the updates')
})

// ---- notifications --------------------------------------------------------------------

await group('their rows in Notifications', () => {
  const since = Date.parse('2026-10-01T00:00:00.000Z')
  const list = [one('a'), one('before', { createdAt: '2026-09-20T00:00:00.000Z' }), one('over', { startDate: day('10-10'), endDate: day('10-17') }), one('ahead', { createdAt: '2026-10-19T00:00:00.000Z' })]
  const rows = C.communityRows(list, { since, me: ME, now: NOW })
  same(rows.map((r) => r.subject_uri), [uri('a')], 'made since you joined, not over, and not dated ahead')
  const [row] = rows
  same([row.key, row.type, row.record, row.created_at, TYPE_WORD[row.type]], [`community:${uri('a')}`, 'community', { name: 'Outside every day' }, '2026-10-09T09:30:00.000Z', 'Challenge'], 'a row')
  same([notificationTitle(row), notificationQuote(row)], [`${APP_NAME} started a community challenge`, 'Outside every day'], 'its words')
  same(textFor(row), `${APP_NAME} started a community challenge: Outside every day`, 'and as one sentence')
  same(targetFor(row), { kind: 'challenge', uri: uri('a') }, 'and it opens the challenge')
  same([C.communityRows(list, { since: null, me: ME, now: NOW }), C.communityRows(list, { since, me: null, now: NOW }), C.communityRows(list, { since: Infinity, me: ME, now: NOW })], [[], [], []], 'none before it is known when you joined, nor for nobody')
  same(C.communityRows(list, { since, me: COMMUNITY_OWNER_DID, now: NOW }), [], 'none for the account that hosts them')
  ok(!C.isOver(value({ endDate: day('10-18') }), NOW) && C.isOver(value({ endDate: day('10-17') }), NOW) && !C.isOver(value({ endDate: undefined }), NOW), 'its last day is still on; one with no end isn’t over')
})

// ---- the page -----------------------------------------------------------------------------

const MANY = [
  one('late', { name: 'Late', endDate: day('12-01') }),
  one('early', { name: 'Early', endDate: day('10-20') }),
  one('far', { name: 'Far', startDate: day('11-20'), endDate: day('12-20') }),
  one('near', { name: 'Near', startDate: day('10-24'), endDate: day('11-20') }),
  one('past', { name: 'Past', startDate: day('08-01'), endDate: day('08-31') }),
  one('just', { name: 'Just', startDate: day('09-01'), endDate: day('10-01') }),
]
await group('the page’s sections and a card’s words', () => {
  const s = V.communitySections(MANY, NOW)
  same(Object.fromEntries(Object.entries(s).map(([k, l]) => [k, l.map((c) => c.value.name)])), { now: ['Early', 'Late'], soon: ['Near', 'Far'], ended: ['Just', 'Past'] }, 'running, ending soonest; still to start, soonest; over, the last to end')
  same(V.communitySections([], NOW), { now: [], soon: [], ended: [] }, 'none')
  const w = V.cardWords(value({ description: ' Ten minutes. ' }), NOW)
  same([w.when, w.name, w.about], ['25 days left', 'Outside every day', 'Ten minutes.'], 'a running one')
  ok(/14 October|October 14/.test(w.rule), 'with its rule')
  ok(/^Starts Saturday,? (24 October|October 24)$/.test(V.cardWhen(value({ startDate: day('10-24') }), NOW)), 'one still to start says the day')
  same([V.cardPeople(214, 'Jonas'), V.cardPeople(1), V.cardPeople(0), V.cardPeople(null)], ['214 people in, including Jonas', '1 person in', '', ''], 'who is in, never a 0')
  const e = V.COMMUNITY_COPY.empty
  same([V.emptyWords(), V.emptyWords({ ended: true }), V.emptyWords({ signedOut: true }).line, V.emptyWords({ host: true }).line], [{ title: e.title, line: e.line }, { title: e.nothingOn, line: e.line }, e.visitor, e.host], 'with nothing on')
})

// ---- where else they are offered -----------------------------------------------------------

await group('Groups and challenges, and Friends', () => {
  const list = C.communityOf([one('old', { createdAt: '2026-10-01T00:00:00.000Z' }), one('new'), one('over', { startDate: day('09-01'), endDate: day('10-01') })])
  same(joinableCommunity(list, [], NOW).map((c) => c.uri), [uri('new'), uri('old')], 'the newest first, none that is over')
  same(joinableCommunity(list, [uri('new')], NOW).map((c) => c.uri), [uri('old')], 'nor one you are in')
  const entry = featuredFromCommunity(list, [], NOW)
  same([entry.uri, entry.community, entry.joined, entry.kind, entry.when], [uri('new'), true, false, 'Community challenge', '25 days left'], 'Friends offers the newest')
  same(featuredFromCommunity(list, [uri('new'), uri('old')], NOW), null, 'and nothing once you are in them all')
  same(featuredKicker(entry, 'en-GB'), 'Community challenge · 25 days left', 'its card’s line')
  const soon = featuredFromCommunity([one('soon', { startDate: day('10-24') })], [], NOW)
  ok(/^Community challenge · starts Saturday,? 24 October$/.test(featuredKicker(soon, 'en-GB')), 'and before it starts')
  same([eyebrowFor({ community: true, count: 214 }), eyebrowFor({ visibility: 'public', count: 3 })], ['Community challenge · 214 people', 'Public challenge · 3 people'], 'a challenge’s own page')
  same([challengeMeta(value(), { community: true, now: NOW }), challengeMeta(value(), { now: NOW })], ['Community challenge · 25 days left', 'Public challenge · 25 days left'], 'and Home’s card')
})

// ---- making one -------------------------------------------------------------------------------

await group('making one', () => {
  const d = emptyDraft(NOW, { hosting: true })
  same([d.takePart, d.about, emptyDraft(NOW).takePart], [false, '', true], 'the host takes part only when it says so')
  const made = (over) => challengeFields({ ...d, source: 'scratch', kind: 'yesno', win: 'most', name: 'Outside', ...over }, { myDid: COMMUNITY_OWNER_DID, locale: 'en-GB' })
  const fields = made({ about: '  Ten minutes counts.\n\nRain too. ' })
  same([fields.name, fields.description, 'allowlist' in fields, 'visibility' in fields], ['Outside', 'Ten minutes counts.\n\nRain too.', false, false], 'what it is about goes in the record')
  ok(C.isCommunity({ uri: uri('made'), value: { ...fields, visibility: 'public' } }), 'which is a community challenge')
  ok(!('description' in made({})), 'nothing said, nothing written')
  ok([...made({ about: 'x'.repeat(ABOUT_MAX + 50) }).description].length === ABOUT_MAX, 'no longer than the lexicon takes')
  const lex = JSON.parse(read('lexicons/app.ethogram.challenge.json')).defs.main.record.properties.description
  ok(ABOUT_MAX === lex.maxGraphemes, 'which is what it says')
  ok(!C.isCommunity({ uri: uri('made'), value: made({ invitees: [{ did: ME }] }) }), 'with someone invited it is a challenge for them')
})

// ---- the address -------------------------------------------------------------------------------

await group('the address and its card', async () => {
  same([previewTarget('/community'), previewTarget('/community/')].map((t) => t.kind), ['plain', 'plain'], 'the page has a card')
  const none = async () => {
    throw new Error('nothing is read for it')
  }
  const got = await cardFor('/community', { now: NOW, fetch: none, env: {} })
  same([got.settled, got.card.meta.title], [true, V.COMMUNITY_COPY.title], 'which asks nobody')
  const card = (c) => challengeCard({ challenge: c })
  same([card(one('a')).panel.eyebrow, card({ uri: uri('a', ME), value: value() }).panel.eyebrow], ['Community challenge', 'Challenge'], 'one’s own card says it is one')
  ok(card(one('a')).meta.title === `Outside every day · a community challenge on ${APP_NAME}`, 'and its title')
  ok(/community/.test(JSON.parse(read('vercel.json')).rewrites.find((r) => r.source.includes('privacy')).source), 'link readers are sent to it')
})

// ---- the store over a fake host -----------------------------------------------------------------

let esbuild = null
try {
  esbuild = await import('esbuild')
} catch {
  console.log('the store over a fake host  (skipped: esbuild is not installed)')
}
if (esbuild) {
  const storage = new Map()
  globalThis.localStorage = { getItem: (k) => (storage.has(k) ? storage.get(k) : null), setItem: (k, v) => void storage.set(k, String(v)), removeItem: (k) => void storage.delete(k) }
  const online = { onLine: true }
  Object.defineProperty(globalThis, 'navigator', { value: online, configurable: true })
  const G = (globalThis.__community = {})
  const resolver = path.join(ROOT, 'src/utils/didResolver.js')
  const stub = `export const fromTheirHost = async (did, fn) => fn('host:' + did)
export const listRecordsFromPds = async (...a) => globalThis.__community.list(...a)
export const getRecordFromPds = async () => null`
  const out = await esbuild.build({
    stdin: { contents: "export * from './src/state/communityStore.js'", resolveDir: ROOT, loader: 'js' },
    bundle: true, write: false, format: 'esm', platform: 'node', logLevel: 'silent',
    plugins: [
      {
        name: 'community-stubs',
        setup(build) {
          build.onResolve({ filter: /^react$/ }, () => ({ path: 'react', namespace: 'custom' }))
          build.onResolve({ filter: /didResolver\.js$/ }, () => ({ path: resolver, namespace: 'custom' }))
          build.onLoad({ filter: /.*/, namespace: 'custom' }, (a) => ({ contents: a.path === 'react' ? 'export const useSyncExternalStore = (_, get) => get()' : stub, loader: 'js' }))
        },
      },
    ],
  })
  const code = out.outputFiles[0].text
  let round = 0
  const load = () => import(`data:text/javascript;base64,${Buffer.from(`${code}\n// ${++round}`).toString('base64')}`)
  const asked = []
  let answer = () => ({ records: [one('a'), one('b', { allowlist: [ME] }), one('c', { createdAt: '2026-10-01T00:00:00.000Z' })] })
  G.list = (...a) => {
    asked.push(a)
    return answer()
  }

  await group('the store', async () => {
    const S = await load()
    same([S.getCommunity().status, S.getCommunity().challenges], ['idle', []], 'nothing held, nothing said')
    await S.refreshCommunity()
    same(asked[0], [`host:${COMMUNITY_OWNER_DID}`, COMMUNITY_OWNER_DID, NSID, { limit: COMMUNITY_PAGE }], 'one page, from the app’s own account, naming nobody')
    same([S.getCommunity().status, S.getCommunity().challenges.map((c) => c.uri)], ['ready', [uri('a'), uri('c')]], 'the community ones of it')
    const held = S.getCommunity().challenges
    await S.refreshCommunity({ maxAge: S.COMMUNITY_FRESH_MS })
    ok(asked.length === 1, 'not again within the hour')
    await S.refreshCommunity()
    ok(asked.length === 2 && S.getCommunity().challenges === held, 'the same ones keep the same list')
    const next = await load()
    same([next.getCommunity().status, next.getCommunity().challenges.length], ['ready', 2], 'the next launch has them at once')
    answer = () => {
      throw new Error('down')
    }
    await next.refreshCommunity()
    same([next.getCommunity().status, next.getCommunity().stale, next.getCommunity().challenges.length], ['ready', true, 2], 'a read that failed leaves them, and says so')
    answer = () => ({ records: [] })
    await next.refreshCommunity()
    same([next.getCommunity().status, next.getCommunity().stale, next.getCommunity().challenges], ['ready', false, []], 'ones that were deleted go')
    storage.clear()
    for (const [what, said] of [['a host that is down', () => { throw new Error('down') }], ['a page of something else', () => '<html>']]) {
      answer = said
      const cold = await load()
      await cold.refreshCommunity()
      same([cold.getCommunity().status, cold.getCommunity().challenges, storage.size], ['error', [], 0], `${what} is an error, never none`)
    }
    online.onLine = false
    const off = await load()
    const before = asked.length
    await off.refreshCommunity()
    same([off.getCommunity().status, asked.length], ['offline', before], 'offline, nobody is asked')
    online.onLine = true
    answer = () => ({ records: Array.from({ length: 90 }, (_, i) => one(`k${String(i).padStart(2, '0')}`, { description: 'x'.repeat(1500) })) })
    const big = await load()
    await big.refreshCommunity()
    const kept = JSON.parse([...storage.values()][0])
    ok(big.getCommunity().challenges.length === 90 && kept.challenges.length <= COMMUNITY_KEPT && JSON.stringify(kept).length < 70000, 'a device keeps only so much')
    storage.set([...storage.keys()][0], '{"at":1,"challenges":[{"uri":"at://did:plc:x/app.ethogram.challenge/a","value":{"name":"x","substrate":"number"}}]}')
    same((await load()).getCommunity().challenges, [], 'and what it kept is read by the same rule')
  })
}

// ---- the harness, and the rules on the files --------------------------------------------------------

await group('the harness’s own', () => {
  const f = buildCommunityFixture({ now: NOW, mode: 'open' })
  ok(f.rows.length === 5 && f.rows.every((r) => C.isCommunity(r)), 'five, each a community challenge')
  const s = V.communitySections(C.communityOf(f.rows), NOW)
  same([s.now.length, s.soon.length, s.ended.length], [2, 1, 2], 'in every section')
  same(Object.keys(COMMUNITY_PEOPLE).sort(), f.rows.map((r) => r.id).sort(), 'with people for each')
  for (const mode of ['empty', 'error', null]) same(buildCommunityFixture({ now: NOW, mode }).rows, [], `${mode || 'without the flag'}: none`)
  const help = read('scripts/preview/shoot.mjs')
  ok(COMMUNITY_MODES.every((m) => help.includes(m)) && /--community \[mode\]/.test(help), 'the help names every --community mode')
})

await group('the rules on the files', () => {
  // The shell's first chunk has which challenges are one, never the page's words.
  const lazyOnly = /from '[^']*(communityView|screens\/community)[^']*'/
  const eager = ['src/app/AppRoot.jsx', 'src/app/Shell.jsx', 'src/app/nav.js', 'src/app/routes.jsx', 'src/app/gate.js', 'src/app/effects/NewsSync.jsx', 'src/state/communityStore.js', 'src/state/notificationStore.js', 'src/services/communityService.js', 'src/utils/community.js', 'src/utils/notifications.js', 'src/constants/community.js']
  for (const f of eager) ok(!lazyOnly.test(read(f)), `${f} loads none of the page`)
  ok(read('src/app/screens.jsx').includes("Community: () => import('../screens/community/Community.jsx')") && existsSync(path.join(ROOT, 'src/screens/community/Community.jsx')), 'the page is a lazy screen')
  ok(read('src/app/routes.jsx').includes(`path: '${COMMUNITY_PATH.slice(1)}'`), 'at its address')
  // Joining and making one are what every challenge has: nothing of ours writes one apart.
  const files = (dir) => readdirSync(path.join(ROOT, dir)).flatMap((n) => (statSync(path.join(ROOT, dir, n)).isDirectory() ? files(`${dir}/${n}`) : [`${dir}/${n}`]))
  const ours = files('src').filter((f) => /community/i.test(f) && /\.jsx?$/.test(f))
  ok(ours.length >= 7 && !ours.some((f) => /putRecord|createRecord|enqueue|createChallenge|joinChallenge/.test(read(f).replace(/\/\/.*$/gm, ''))), 'no file of these writes a record')
  // Whose account it is is said once.
  const named = files('src').filter((f) => /\.jsx?$/.test(f) && read(f).includes(COMMUNITY_OWNER_DID))
  ok(!named.some((f) => /community/i.test(f) && f !== 'src/constants/community.js'), 'the account is named in constants alone')
  ok(/COMMUNITY_OWNER_DID/.test(read('src/hooks/useChallengeDiscovery.js')), 'Starting soon leaves that account out, so none is offered twice')
  const keys = read('src/utils/accountDeletion.js')
  ok(keys.includes('tracker-community-v1') && read('docs/design/account-deletion.md').includes('tracker-community-v1'), 'what a device keeps is in the list a deletion goes by')
  ok(/challenges \{app\} hosts for everyone[^\n]*IP address/.test(read('src/constants/legal.js')), 'the privacy policy says who is asked')
})

console.log(`\n${checks - failures}/${checks} checks passed`)
process.exit(failures ? 1 : 0)
