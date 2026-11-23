// F-shell (11 §16; unit 2q of K2.9): what the web's own shell code answers,
// so the Swift ports (Util/Routing/Paths.swift and PageTransition.swift,
// Util/Shell/GatePhase.swift, SyncWords.swift, OverlayQueue.swift,
// KeyboardRules.swift and Theme.swift, Util/Auth/AuthWords.swift and
// PDSHosts.swift) are checked against the JS row by row.
//
//   js-shell-paths.json        app/nav.js: its path constants and builders, recordKind, isMe, tabForPath, and, over one
//                              list of addresses, recordTarget, publicPageOf and flowOf with gate.js#signedOutView,
//                              BootScreen.jsx#shapeOf and the redirects of app/routes.jsx as React Router matches them;
//                              friendsProfile.js#profileTab
//   js-shell-transitions.json  app/pageTransition.js: sameScreen and transitionFor
//   js-shell-gate.json         app/gate.js: gatePhase and awaitingFirstLoad (with what utils/onboarding.js answered for
//                              the same store), flowBootShape, bootChrome
//   js-shell-words.json        app/syncWords.js, app/overlays.js, app/keyboard.js, app/theme.js
//   js-shell-auth.json         screens/auth/authWords.js and config/pdsHosts.js
//
// Every case is either on a list of awkward inputs or drawn from a seeded
// generator (mulberry32), so a second run writes the same bytes. Nothing
// reads the clock or Math.random.
//
// How values are spelled, because JSON cannot hold them all:
// - an argument the JS was not given (`undefined`) is a key left out;
// - `me` (your DID, or `{ did, handle }`) is always the object: the exporter
//   stops if the JS answers differently for the bare DID.
// The Swift suites that read these are PathsTests, PageTransitionTests,
// GatePhaseTests, SyncWordsTests, OverlayQueueTests, KeyboardRulesTests,
// ThemeTests and AuthWordsTests, through JSShellFixture.

import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..')
const NS = 'to.atpota.tracker'
const read = (rel) => fs.readFileSync(path.join(ROOT, rel), 'utf8')

/* ---- the generator --------------------------------------------------------- */

function mulberry32(seed) {
  let a = seed >>> 0
  return () => {
    a = (a + 0x6d2b79f5) | 0
    let t = Math.imul(a ^ (a >>> 15), 1 | a)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

function random(seed) {
  const next = mulberry32(seed)
  const int = (lo, hi) => lo + Math.floor(next() * (hi - lo + 1))
  const pick = (list) => list[int(0, list.length - 1)]
  return { next, int, pick, chance: (p) => next() < p }
}

// How much is drawn. The committed files are one helping from the seeds as
// they are written; `build` below can ask for more, from other seeds.
const ONCE = { times: 1, seed: 0 }

// A row with the keys whose value is undefined left out, in the order given.
const row = (fields) => Object.fromEntries(Object.entries(fields).filter(([, v]) => v !== undefined))
const unique = (list) => [...new Set(list)]

/* ---- the things addresses are made of -------------------------------------- */

const ME = 'did:plc:me'
const MIRA = 'did:plc:mira'
const JONAS = 'did:plc:jonas'
const RUN = `at://${ME}/${NS}.number/run1`
const RUN9 = `at://${MIRA}/${NS}.number/run9`
const SPACE_RUN = `at://${ME}/space/${NS}.personal/self/${ME}/${NS}.number/r2`
const CH = `at://${JONAS}/${NS}.challenge/c1`
const ENTRY = `at://${MIRA}/${NS}.entry/e1`
const SPACE_CH = `at://${ME}/space/${NS}.group/g1/${JONAS}/${NS}.challenge/c2`
const SPACE_ENTRY = `at://${ME}/space/${NS}.group/g1/${MIRA}/${NS}.entry/e2`
const BAD = '%E0%A4%A' // an escape that is not UTF-8: decodeURIComponent throws

// The accounts a path is read for. The second is the one every address is
// read for; the rest are read where they change the answer.
const MES = [
  { did: ME },
  { did: ME, handle: 'me.test' },
  { did: ME, handle: 'alexrivera.bsky.social' },
  { did: ME, handle: '@Me.Test' },
  { did: '', handle: 'me.test' },
  { handle: 'me.test' },
  { did: MIRA, handle: 'mira.test' },
  { did: ME, handle: '' },
  {},
  null,
]
const STANDARD = MES[1]

// check-shell's own addresses, 11's vectors, then crafted ones.
function listedAddresses(nav) {
  const enc = encodeURIComponent
  const run = nav.trackerPath(RUN)
  const run9 = nav.trackerPath(RUN9)
  const spaceRun = nav.trackerPath(SPACE_RUN)
  return unique([
    // check-shell: publicPageOf.
    `/profile/${MIRA}`, nav.profilePath(MIRA), '/profile/miraokafor.bsky.social', '/profile/@miraokafor.bsky.social', '/profile/miraokafor.bsky.social/',
    '/profile/miraokafor.bsky.social?ref=alexrivera.bsky.social', '/profile/miraokafor.bsky.social#top',
    ...['trackers', 'check-ins', 'badges', 'followers', 'following', 'activity', 'checkins', 'people'].map((t) => nav.profilePath(MIRA, t)),
    '/profile/miraokafor.bsky.social/People', '/profile/miraokafor.bsky.social/followers/', '/profile/miraokafor.bsky.social/bogus',
    '/profile', '/profile/', '/profile/edit', '/profile/edit/', '/profile/edit/followers',
    run9, `${run9}/`, nav.trackerHistoryPath(RUN9), `${run9}?ref=miraokafor.bsky.social`, `/profile/${enc(MIRA)}/${NS}.number/run9`, `/profile/miraokafor.bsky.social/${NS}.time/t1`,
    ...['number', 'time', 'list', 'dataset', 'game', 'project'].map((k) => `/profile/${MIRA}/${NS}.${k}/r1`),
    nav.trackerPath(RUN9, 'log'), nav.trackerSettingsPath(RUN9), nav.trackerSettingsPath(RUN9, 'goal'), `${run9}/bogus`,
    nav.challengePath(CH), `/challenge/${JONAS}/c1`, `/challenge/${JONAS}/c1/`, `/challenge/${JONAS}/c1?ref=jonasberg.bsky.social`,
    `/profile/${JONAS}/${NS}.challenge/c1`, `/profile/jonasberg.bsky.social/${NS}.challenge/c1`, `/profile/${JONAS}/${NS}.challenge/c1/edit`,
    `/challenge/${JONAS}`, `/challenge/${JONAS}/c1/extra`,
    nav.activityPath(ENTRY), `/activity/${MIRA}/e1/`, `/profile/${MIRA}/${NS}.entry/e1`, `/profile/${MIRA}/${NS}.entry/e1/history`, `/activity/${MIRA}`,
    `/profile/${ME}/${NS}.folder/f1`, spaceRun, nav.challengePath(SPACE_CH), nav.activityPath(SPACE_ENTRY),
    `/profile/${ME}/app.bsky.feed.post/x`, `/profile/${ME}/${NS}.checkins/self`, `/profile/edit/${NS}.number/r1`, `/profile/${BAD}/${NS}.number/r1`,
    '/profile/Edit', '/profile/EDIT', '/profile/%45dit', '/profile/%65dit', '/profile/eDiT/',
    `/profile//${MIRA}`, `//profile/${MIRA}`, `/profile/${MIRA}//followers`, `/profile/${MIRA}//${NS}.number/run9`, `/activity//${MIRA}/e1`,
    `/challenge//${JONAS}/c1`, `/challenge/${JONAS}//c1`, `/profile/${MIRA}//`, `${run9}//`,
    `/profile/${BAD}`, `/profile/${BAD}/followers`, `/profile/${MIRA}/${BAD}`, `/challenge/${JONAS}/${BAD}`, `/activity/${BAD}/e1`,
    '/', '/friends', '/friends/groups', '/friends/groups/new', '/trackers', '/trackers/board', '/trackers/new', '/check-ins', '/check-in/evening',
    '/settings', '/notifications', '/achievements', '/leaderboard', '/sign-in', '/create-account', '/feed', '/nowhere', '',
    // check-shell: tabForPath, flowOf, signedOutView, recordTarget.
    '/check-in/evening/done', '/check-ins/evening', `/profile/${ME}`, `/profile/${MIRA}/people`, run, `/profile/${MIRA}/${NS}.number/run9/history`,
    '/settings/blocked', '/settings/spaces', '/settings/invites', '/friends/groups/new-group', '/trackers/',
    '/profile/alexrivera.bsky.social', '/profile/@AlexRivera.bsky.social', `/profile/alexrivera.bsky.social/${NS}.number/run1`, `/profile/mira.bsky.social/${NS}.number/run9`,
    '/check-in/evening/', '/trackers/new/details', '/check-in', '/trackers/newer', '/create-account/', '/sign-in/',
    `${run}/history`, `${run}/log`, `${run}/edit`, `${run}/edit/goal`, `${run}/bogus`, `/profile/alice.bsky.social/${NS}.time/t1`, `/space/${ME}/${NS}.personal/self/${ME}/${NS}.list/l1`,
    `/profile/${ME}/${NS}.folder/f1/edit`, `/profile/${BAD}/x/y`,
    // 11 §2.1, §2.2, §2.15.
    '/trackers/new/x', '/check-in/ev', '/check-ins/x', '/profile/@ME.test', '/profile/other.test', `/profile/me.test/${NS}.number/abc`, `/profile/other.test/${NS}.number/abc`, '/zzz',
    '/check-in/ev/done', '/check-in/ev/done/x', '/trackers/newx', '/trackers/new/goal', '/profile/mira.test', '/profile/mira.test/badges', '/profile/mira.test/followers',
    `/profile/mira.test/${NS}.number/abc`, `/profile/mira.test/${NS}.number/abc/history`, `/profile/mira.test/${NS}.number/abc/log`, `/profile/mira.test/${NS}.number/abc/edit`,
    `/profile/mira.test/${NS}.number/abc/edit/goal`, `/profile/mira.test/${NS}.number/abc/zzz`, `/profile/mira.test/${NS}.folder/abc`, `/profile/mira.test/${NS}.entry/abc`,
    `/profile/mira.test/${NS}.challenge/abc`, `/profile/mira.test/${NS}.challenge/abc/x`, '/profile/mira.test/app.bsky.feed.post/abc', '/challenge/did:plc:a/r1', '/activity/did:plc:a/r1',
    '/challenge/did:plc:a', '/profile/@mira.test/', '/profile/did%3Aplc%3Amira', '/profile/mira.test?ref=x#y', '/profile/mira.test/activity', '/profile/mira.test/zzz', '/profile//mira', '//profile/mira',
    '/friends/groups?group=x', `/space/did:plc:a/${NS}.group/x/did:plc:a/${NS}.number/abc`,
    // The legacy paths (routes.jsx), in their cases and spellings.
    '/feed/', '/feed/x', '/feed/x/y', '/Feed', '/FEED/x', '/%66eed', '/feed%2Fx', '/feed//', '//feed', '/feedx', '/feed/%0A', '/feed/x%0Ay', '/feed/%E2%80%A8', `/feed/${BAD}`, `/%66eed/${BAD}`,
    '/challenges', '/challenges/', '/challenges/new', '/challenges/new/', '/challenges/NEW', '/challenges/new/x', '/challenges//new', '/challenges/x', '/Challenges/New',
    '/insights', '/insights/x', '/folder', '/folder/', '/folder/x', '/folder/x/y', '/log', '/log/', '/log/x', '/logs', '/quick-log', '/quick-log/x', '/quick-logs', '/record', '/record/', '/record/x',
    '/SIGN-IN', '/sign-in/x', '/create-account/x', '/Create-Account/', '/sign-in?x=1', '/feed?x=/y', '/feed#/x',
    // What follows a `/*` stem holds no line break: LF, CR, U+2028 and U+2029 are breaks; U+0085, a vertical tab and a form feed are not.
    '/feed/%0D', '/feed/x%0Dy', '/feed/%E2%80%A9', '/feed/x%E2%80%A9y', '/folder/%0D', '/log/a/%E2%80%A9', '/feed/%C2%85', '/feed/%0B', '/feed/%0C',
    // A DID is compared as written: your DID in another case is someone else.
    '/profile/DID:PLC:ME', `/profile/DID:PLC:ME/${NS}.number/run1`, '/profile/Did:plc:me/badges',
    // A `?` or `#` left in the path, then a tab that does not decode: shapeOf throws.
    '/profile/x/#%', `/profile/imani.tracker.test/Followers#${BAD}`, '/profile/x?a/%', `/profile/${MIRA}/#${BAD}`,
    // Crafted: cases, escapes, slashes, queries and hashes in every place.
    '/Trackers', '/TRACKERS/board', '/trackers/Board', '/trackers/board/', '//trackers/board', 'trackers/board', '/trackers/new/', '/trackers//new', '/trackers/new//goal', '/trackers/new/all', '/trackers/new/who/x', '/trackers?group=folder', '/trackers#x',
    '/Check-in/ev', '/check-in/a%2Fb/done', '/check-in/é/done/', 'check-in/ev/done', '/check-in//done', '/check-in/ev/Done', '/check-in/ev//done', '/check-in/%20', '/check-in/a%2Fb', '/check-in/ev?x=1', '/check-in/é', '/check-in/ev\n',
    '/friends/', '/Friends', '/friends/groups/', '/friends/groups/new/', '/friends/groups/New', '/friends/groups/new/x', '/friends/groups/new-group/x', '/friends/x',
    '/profile/edit?x', '/profile/edit#x', '/profile/ed\u0130t', '/profile/ed\u0131t', '/profile/edit%20', '/profile/EdIt/x/y', '/profile/\u212a', '/profile/é', '/profile/%C3%A9', '/profile/a%2Fb',
    `/profile/${MIRA}/badges?x=${BAD}`, `/profile/${MIRA}/followers?x=1`, `/profile/${MIRA}?x=/followers`, `/profile/${MIRA}/badges#/followers`, `/profile/${MIRA}/Followers`, `/profile/${MIRA}/%66ollowers`, `/profile/${MIRA}/followers%20`,
    `/profile/${MIRA}/%70eople`, `/profile/${MIRA}/CHECKINS`, `/profile/${MIRA}/constructor`, `/profile/${MIRA}/__proto__`, `/profile/${MIRA}/trackers/x`,
    `${run9}/history/`, `${run9}/History`, `${run9}/history/more`, `${run9}/log/more`, `${run9}/edit/goal/more`, `${run9}?x=/history`, `${run9}/history?x=1`, `${run9}/%68istory`,
    `/profile/${MIRA}/${NS}.Number/run9`, `/profile/${MIRA}/${NS}.habit/run9`, `/profile/${MIRA}/${NS}.challengeParticipant/p1`, `/profile/${MIRA}/${NS}.entry/e1/edit`, `/profile/${MIRA}/${NS}.folder/f1/history`,
    `${spaceRun}/history`, `${spaceRun}/edit/goal`, `${spaceRun}/log`, `/space/${ME}/${NS}.personal/self/${MIRA}/${NS}.number/r2`, `/space/${ME}/${NS}.personal/self/me.test/${NS}.number/r2`,
    `/space/${ME}/${NS}.personal/self/${ME}/${NS}.folder/f1`, `/space/${ME}/${NS}.personal/self`, `/space/${BAD}/${NS}.personal/self/${ME}/${NS}.number/r2`, '/space', '/Space/a/t/k/d/n/r',
    `/space/a%3Ab/t/k/${enc(ME)}/${NS}.time/3ky/edit/categories`,
    '/Challenge/did:plc:a/r1', '/challenge/%20/r1', '/challenge/a/b/', '/activity/a/b/c', '/Activity/a/b', '/activity/a%2Fb/c',
    '/settings/', '/Settings', '/settings/blocked/x', '/notifications/x', '/achievements/', '/leaderboard?x', '/check-ins/', '/check-ins/new', '/Check-ins',
    '//', '///', '/?x=1', '/#x', '?x=1', '#x', '/ ', ' /', '/%2F', '/\\profile\\x', 'profile/x', 'trackers', '/é', '/\u212a',
  ])
}

// Drawn addresses: a route's parts, with slashes doubled, cases changed,
// parts escaped, and a query or a hash now and then.
function drawnAddress(r) {
  // Now and then, no route at all: the words and marks of a path in any order.
  if (r.chance(0.15)) {
    const bits = [
      '/', '/', '/', '/', '/', '/', 'profile', 'profile', 'space', 'challenge', 'activity', 'check-in', 'check-ins', 'trackers', 'friends', 'groups', 'new', 'new-group', 'board', 'feed', 'challenges', 'folder',
      'log', 'record', 'sign-in', 'create-account', 'edit', 'done', 'history', 'followers', 'badges', 'people', ME, 'me.test', `${NS}.number`, `${NS}.challenge`, `${NS}.entry`, `${NS}.folder`, 'r1', 'x', 'E', 'D',
      '%2F', '%', BAD, '%45', '%0A', '%E2%80%A8', '?', '#', '=', 'é', '\n', '\u2028', '.', '..', '\\', ' ', '@', ':',
    ]
    return Array.from({ length: r.int(1, 9) }, () => r.pick(bits)).join('')
  }
  const actors = [ME, MIRA, JONAS, 'me.test', '@me.test', '@ME.test', 'ME.TEST', 'mira.test', 'did%3Aplc%3Ame', 'did%3Aplc%3Amira', 'edit', 'Edit', '%45dit', BAD, '%', 'é', '%C3%A9', 'a%2Fb', '%6De.test']
  const nsids = [`${NS}.number`, `${NS}.time`, `${NS}.list`, `${NS}.dataset`, `${NS}.game`, `${NS}.project`, `${NS}.challenge`, `${NS}.entry`, `${NS}.folder`, `${NS}.checkins`, 'app.bsky.feed.post', 'n', `${NS}.Number`]
  const tabs = ['trackers', 'check-ins', 'badges', 'followers', 'following', 'activity', 'people', 'checkins', 'People', 'FOLLOWERS', 'bogus', '%62adges', 'followers%20']
  const keys = ['run9', 'r1', 'self', 'a%2Fb', BAD, 'é', 'edit', 'history']
  const fourths = ['history', 'log', 'edit', 'History', 'bogus', '%68istory', BAD, 'done']
  const fifths = ['goal', 'details', 'zzz', BAD, '%67oal']
  const first = r.pick([
    'profile', 'profile', 'profile', 'profile', 'profile', 'profile', 'space', 'space', 'challenge', 'activity', 'check-in', 'check-in', 'check-ins', 'trackers', 'trackers', 'friends', 'friends',
    'settings', 'notifications', 'achievements', 'leaderboard', 'feed', 'challenges', 'insights', 'folder', 'log', 'quick-log', 'record', 'sign-in', 'create-account', 'Profile', 'FEED', '%66eed', 'zzz',
  ])
  let parts
  if (first === 'profile' || first === 'Profile') parts = [first, r.pick(actors), r.chance(0.45) ? r.pick(tabs) : r.pick(nsids), r.pick(keys), r.pick(fourths), r.pick(fifths), 'more'].slice(0, r.int(1, 7))
  else if (first === 'space') parts = ['space', r.pick([ME, 'a%3Ab', BAD]), r.pick([`${NS}.personal`, `${NS}.group`, 't']), r.pick(['self', 'g1']), r.pick(actors), r.pick(nsids), r.pick(keys), r.pick(fourths), r.pick(fifths)].slice(0, r.int(5, 9))
  else if (first === 'challenge' || first === 'activity') parts = [first, r.pick(actors), r.pick(keys), 'extra'].slice(0, r.int(2, 4))
  else if (first === 'check-in') parts = [first, r.pick(['evening', 'ev', 'a%2Fb', 'é', 'done', BAD]), r.pick(['done', 'Done', 'x']), 'x'].slice(0, r.int(1, 4))
  else if (first === 'check-ins') parts = [first, r.pick(['evening', 'new', BAD])].slice(0, r.int(1, 2))
  else if (first === 'trackers') parts = [first, r.pick(['board', 'new', 'new', 'newer', 'Board', 'New']), r.pick(['details', 'goal', 'who', 'all', 'zzz', 'Details']), 'x'].slice(0, r.int(1, 4))
  else if (first === 'friends') parts = [first, r.pick(['groups', 'groups', 'Groups', 'x']), r.pick(['new', 'new-group', 'New', 'newer']), 'x'].slice(0, r.int(1, 4))
  else if (first === 'settings') parts = [first, r.pick(['blocked', 'spaces', 'invites', 'x'])].slice(0, r.int(1, 2))
  else parts = [first, r.pick(['new', 'x', 'NEW', '%0A', 'a%2Fb', BAD, 'é']), 'y'].slice(0, r.int(1, 3))
  const sep = () => r.pick(['/', '/', '/', '/', '/', '/', '/', '/', '//'])
  const lead = r.pick(['/', '/', '/', '/', '/', '/', '', '//'])
  const tail = r.pick(['', '', '', '', '', '/', '/', '//', '?ref=x', '#y', '?x=/history', '?x=/followers', '/?a=1'])
  return lead + parts.map((p, i) => (i ? sep() : '') + p).join('') + tail
}

function addressesFor(nav, r, count) {
  const list = listedAddresses(nav)
  const seen = new Set(list)
  let tries = 0
  while (list.length < count && tries++ < count * 20) {
    const p = drawnAddress(r)
    if (seen.has(p)) continue
    seen.add(p)
    list.push(p)
  }
  return list
}

/* ---- nav.js, the gate's reading of an address, the route table -------------- */

// BootScreen.jsx#shapeOf is private to a file Node cannot load (JSX): it is
// evaluated from its source text, unchanged, against its real imports. The
// places come from that file's PLACES, by the name of the boot each draws.
function bootShapes(nav, tabs, fail) {
  const source = read('src/app/BootScreen.jsx')
  const fn = /\nfunction shapeOf\(pathname\) \{\n[\s\S]*?\n\}\n/.exec(source)
  const places = /\nconst PLACES = \{([^}]*)\}\n/.exec(source)
  if (!fn || !places) fail('BootScreen.jsx no longer has shapeOf and PLACES as this exporter reads them')
  const table = {}
  for (const [, key, boot] of places[1].matchAll(/\[(\w+)\]: (\w+)/g)) {
    if (typeof nav[key] !== 'string') fail(`BootScreen.jsx#PLACES names ${key}, which nav.js does not export`)
    table[nav[key]] = boot
  }
  const want = { '/': 'HomeBoot', '/trackers': 'TrackersBoot', '/trackers/board': 'BoardBoot', '/friends': 'FriendsBoot', '/profile': 'YouBoot' }
  if (JSON.stringify(table) !== JSON.stringify(want)) fail(`BootScreen.jsx#PLACES is ${JSON.stringify(table)}: GatePhase.bootShape must follow`)
  const shapeOf = new Function('PLACES', 'flowOf', 'publicPageOf', 'isPeopleTab', 'profileTab', `${fn[0]}\nreturn shapeOf`)(table, nav.flowOf, nav.publicPageOf, tabs.isPeopleTab, tabs.profileTab)
  return { table, shapeOf }
}

// The route table of routes.jsx (JSX too), read from its text: every path in
// its order, and where each redirect goes. React Router itself matches them.
async function routeTable(fail) {
  const source = read('src/app/routes.jsx')
  const block = (name) => {
    const m = new RegExp(`\\n(?:export )?const ${name} = \\[\\n([\\s\\S]*?)\\n\\]\\n`).exec(source)
    if (!m) fail(`routes.jsx no longer has ${name} as this exporter reads it`)
    return m[1]
  }
  const redirects = new Function(`return [${block('REDIRECTS')}]`)()
  const targets = new Map(redirects)
  const leaves = (text) => {
    const out = []
    for (const line of text.split('\n')) {
      const p = /^\s*\{ path: '([^']+)'/.exec(line)
      if (/^\s*\{ index: true/.test(line)) out.push({ index: true })
      else if (/^\s*\.\.\.REDIRECTS\.map\(/.test(line)) out.push(...redirects.map(([p2]) => ({ path: p2 })))
      else if (p) out.push({ path: p[1] })
    }
    return out
  }
  const shell = leaves(block('SHELL_ROUTES'))
  const focus = leaves(block('FOCUS_ROUTES'))
  // Signed in, the two ways in go Home: `{ path: 'sign-in', element: to('/') }`.
  const direct = [...block('routes').matchAll(/\{ path: '([^']+)', element: to\('([^']+)'\) \}/g)].map(([, p, t]) => [p, t])
  for (const [p, t] of direct) targets.set(p, t)
  if (shell.length < 30 || focus.length !== 5 || direct.length !== 2 || redirects.length !== 13) {
    fail(`routes.jsx has ${shell.length} shell routes, ${focus.length} flows, ${redirects.length} redirects and ${direct.length} ways in: RouteParser.redirect must follow`)
  }
  const routes = [{ path: '/', children: [{ children: [{ children: shell }] }, { children: [{ children: focus }] }, ...direct.map(([p]) => ({ path: p }))] }]
  const { matchRoutes } = await import('react-router')
  // React Router warns, once a path, about one it cannot decode: that is an
  // answer here, not news.
  const routeOf = (p) => {
    const warn = console.warn
    console.warn = () => {}
    try {
      const leaf = (matchRoutes(routes, p) || []).at(-1)?.route
      return leaf ? (leaf.index ? '(index)' : leaf.path) : null
    } finally {
      console.warn = warn
    }
  }
  return { redirects: [...targets], routeOf, redirectOf: (p) => targets.get(routeOf(p)) ?? null }
}

// A `me` for the JS, and the check that the bare DID reads the same.
function withMe(fn, fail, what) {
  return (arg, me) => {
    const result = fn(arg, me === null ? undefined : me)
    if (me && Object.keys(me).length === 1 && typeof me.did === 'string') {
      const bare = fn(arg, me.did)
      if (bare !== result) fail(`${what}(${JSON.stringify(arg)}) answers ${bare} for the DID and ${result} for { did }`)
    }
    return result
  }
}

async function pathsFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const nav = await load('src/app/nav.js')
  const gate = await load('src/app/gate.js')
  const tabs = await load('src/utils/friendsProfile.js')
  const { TRACKER_COLLECTIONS: C } = await load('src/services/trackerService.js')
  const { holdsCompose } = await load('src/app/overlays.js')
  const boot = bootShapes(nav, tabs, fail)
  const table = await routeTable(fail)

  // The constants: every *_PATH nav.js exports, and the paths its movers write inline.
  const NAMES = ['HOME_PATH', 'TRACKERS_PATH', 'BOARD_PATH', 'NEW_TRACKER_PATH', 'FRIENDS_PATH', 'GROUPS_PATH', 'NEW_CHALLENGE_PATH', 'NEW_GROUP_PATH', 'YOU_PATH', 'CHECKINS_PATH', 'SETTINGS_PATH', 'SPACES_PATH', 'INVITES_PATH']
  const exported = Object.keys(nav).filter((k) => /_PATH$/.test(k))
  const unread = exported.filter((k) => !NAMES.includes(k))
  if (unread.length || NAMES.some((k) => typeof nav[k] !== 'string')) fail(`nav.js exports ${unread.join(', ') || 'fewer paths'}: add it to Paths and to this exporter`)
  const constants = Object.fromEntries(NAMES.map((k) => [k, nav[k]]))
  const movers = Object.fromEntries([...read('src/app/nav.js').matchAll(/\nexport const (open\w+) = \(\) => go\('([^']+)'\)/g)].map(([, name, p]) => [name, p]))
  if (JSON.stringify(Object.keys(movers)) !== JSON.stringify(['openNotifications', 'openAchievements', 'openLeaderboard', 'openEditProfile', 'openBlockedAccounts'])) {
    fail(`nav.js writes a path inline in ${Object.keys(movers).join(', ')}: Paths must follow`)
  }

  // recordKind.
  const kinds = [...Object.values(C), `${NS}.Number`, `${NS}.habit`, `${NS}.`, NS, 'app.bsky.feed.post', 'number', '', ` ${NS}.number`, `${NS}.number `, `${NS}.dashboard.widget`, `${NS}.number\u0301`, null]
    .map((nsid) => ({ nsid, r: nav.recordKind(nsid) }))

  // The builders. A key left out is an argument not given.
  const uris = [RUN, RUN9, SPACE_RUN, CH, ENTRY, SPACE_CH, SPACE_ENTRY, 'nonsense', 'x', '', null, 'at://bad', 'at://a/b/c/d', 'at://did:plc:a/b c/é', `at://${ME}/space/${NS}.personal/self`, `at://${MIRA}/${NS}.list/a%2Fb`]
  const ids = ['evening', 'new', 'a b', 'é', 'a/b', "it's", 'x?y#z', '😀', '', 'did:plc:a', '-_.!~*()', 'A%20B', '\u212a', 'é@:/?']
  const built = []
  const add = (fn, args, call) => built.push(row({ fn, ...args, r: call() }))
  for (const uri of uris) {
    add('trackerPath', { uri }, () => nav.trackerPath(uri))
    for (const suffix of ['history', 'log']) add('trackerPath', { uri, suffix }, () => nav.trackerPath(uri, suffix))
    add('trackerHistoryPath', { uri }, () => nav.trackerHistoryPath(uri))
    add('trackerSettingsPath', { uri }, () => nav.trackerSettingsPath(uri))
    add('challengePath', { uri }, () => nav.challengePath(uri))
    add('groupPagePath', { uri }, () => nav.groupPagePath(uri))
    add('activityPath', { uri }, () => nav.activityPath(uri))
  }
  for (const section of ['goal', 'details', 'input', 'checkins', 'sharing', 'connection', 'more', 'health', '', null, 'a b', 'é/x', 'Goal']) {
    for (const uri of [RUN, SPACE_RUN, 'nonsense']) add('trackerSettingsPath', { uri, section }, () => nav.trackerSettingsPath(uri, section))
  }
  // The settings path is the tracker path with `edit` after it.
  if (nav.trackerPath(RUN, 'edit') !== nav.trackerSettingsPath(RUN)) fail('nav.js#trackerSettingsPath is no longer trackerPath(uri, "edit")')
  for (const id of ids) {
    add('checkinPath', { id }, () => nav.checkinPath(id))
    add('checkinDonePath', { id }, () => nav.checkinDonePath(id))
    add('checkinSetupPath', { id }, () => nav.checkinSetupPath(id))
  }
  for (const actor of [null, '', MIRA, 'mira.bsky.social', '@mira', 'é', 'a/b', 'edit']) {
    add('profilePath', { actor }, () => nav.profilePath(actor))
    for (const tab of ['', null, 'people', 'check-ins', 'badges', 'followers', 'a b']) add('profilePath', { actor, tab }, () => nav.profilePath(actor, tab))
  }
  for (const [uri, rkey] of [
    [MIRA, 'e1'], [null, 'e1'], ['', 'e1'], [MIRA, ''], [MIRA, null], ['é', 'a/b'], [ENTRY, 'ignored'], [SPACE_ENTRY, 'ignored'], ['at://bad', 'e1'], ['at://a/b/c/d', 'e1'], [RUN, 'x'],
    ['at:/x', 'e1'], ['AT://a/b/c', 'e1'], ['at://\u0301a/b/c', 'e1'],
  ]) {
    add('activityPath', { uri, rkey }, () => nav.activityPath(uri, rkey))
  }

  // isMe.
  const mine = []
  for (const actor of [ME, MIRA, 'me.test', '@me.test', 'ME.TEST', '@Me.Test', 'alexrivera.bsky.social', 'mira.test', '', null, '@', 'me.test ', '\u212ae.test', 'ΜΕ.TEST', 'DID:PLC:ME', 'Did:plc:me', '@did:plc:me']) {
    for (const me of MES) mine.push(row({ actor, me, r: withMe(nav.isMe, fail, 'isMe')(actor, me) }))
  }
  if (nav.isMe('x', null) !== false || nav.isMe('x', '') !== false) fail('nav.js#isMe no longer refuses no account')

  // One list of addresses, and everything that reads one.
  const r = random(211 + seed)
  const list = addressesFor(nav, r, 496 * times)
  const tab = withMe(nav.tabForPath, fail, 'tabForPath')
  const some = (v) => v ?? undefined
  const addresses = list.map((p) => {
    const target = nav.recordTarget(p)
    let shape
    try {
      shape = boot.shapeOf(p)
    } catch (e) {
      if (!(e instanceof URIError)) throw e
    }
    if (target.screen === 'NotFound' ? Object.keys(target).length !== 1 : !['Tracker', 'TrackerSettings', 'Challenge', 'Activity', undefined].includes(target.screen)) {
      fail(`recordTarget(${JSON.stringify(p)}) is ${JSON.stringify(target)}: RecordTarget must follow`)
    }
    return row({
      p,
      pub: some(nav.publicPageOf(p)),
      view: gate.signedOutView(p),
      flow: some(nav.flowOf(p)),
      shape,
      target: target.redirect ? 'redirect' : target.screen === 'NotFound' ? undefined : target.screen,
      suffix: target.screen === 'Tracker' ? some(target.props.suffix) : undefined,
      section: target.screen === 'TrackerSettings' ? some(target.props.section) : undefined,
      to: target.redirect,
      redirect: some(table.redirectOf(p)),
      tab: some(tab(p, STANDARD)),
      // With nothing open, only the check-in's cards hold the composer.
      holds: holdsCompose(p, { open: [] }) || undefined,
    })
  })
  if (nav.publicPageOf(undefined) !== null || nav.flowOf(undefined) !== null || gate.signedOutView(undefined) !== 'landing') fail('nav.js no longer reads no address as ""')

  // tabForPath for the other accounts: every address where one of them
  // changes the answer, and a draw of the rest.
  const rt = random(212 + seed)
  const tabRows = []
  for (const p of list) {
    const standard = tab(p, STANDARD)
    const others = MES.filter((me) => me !== STANDARD)
    const differ = others.filter((me) => tab(p, me) !== standard)
    const tried = differ.length ? unique([...differ, rt.pick(others)]) : rt.chance(0.2) ? [rt.pick(others)] : []
    for (const me of tried) tabRows.push(row({ p, me, r: some(tab(p, me)) }))
  }

  // friendsProfile.js#profileTab, which publicPageOf and shapeOf ask.
  const params = [
    null, '', 'trackers', 'check-ins', 'badges', 'followers', 'following', 'activity', 'people', 'checkins', 'Trackers', 'TRACKERS', 'Check-Ins', 'CHECKINS', 'PEOPLE', 'People', 'bogus', 'constructor',
    '__proto__', 'toString', ' trackers', 'trackers ', 'trackers\u0301', 'badge', 'followers/x', 'é', '\u212a', 'ACT\u0130V\u0130TY', 'ΟΔΟΣ',
  ]
  const profileTabs = params.map((param) => ({ param, r: tabs.profileTab(param), people: tabs.isPeopleTab(tabs.profileTab(param)) }))

  return {
    about: {
      constants: 'nav.js: every *_PATH it exports, by its JS name.',
      movers: 'nav.js: the paths its movers write inline, by the mover that goes there.',
      kinds: 'recordKind(nsid).',
      built: 'A path builder (`fn`) and its arguments by name; a key left out was not given. `uri` is the first argument of activityPath too (a DID or an at-uri).',
      mine: 'isMe(actor, me).',
      addresses:
        'For an address `p`, with every answer that is null left out: `pub` publicPageOf(p); `view` gate.js#signedOutView(p); `flow` flowOf(p); `shape` BootScreen.jsx#shapeOf(p), a place being its own path, left out where the JS throws (a `?` or `#` left in the path, then a tab that does not decode); `target` the screen recordTarget(p) names (Tracker, TrackerSettings, Challenge, Activity), `redirect` for a folder, left out for NotFound, with `suffix` or `section` where the screen has one and `to` where a folder goes; `redirect` where app/routes.jsx sends p, as React Router matches it, left out when p draws a screen or is not found; `tab` tabForPath(p, { did: "did:plc:me", handle: "me.test" }); `holds` (true or left out) overlays.js#holdsCompose(p) with no overlay open.',
      tabs: 'tabForPath(p, me) for the other accounts: every address where one of them changes the answer, and a draw of the rest. `r` left out is null.',
      profileTabs: 'friendsProfile.js: `r` profileTab(param), `people` isPeopleTab(profileTab(param)).',
      bootPlaces: 'BootScreen.jsx#PLACES: the boot each place path draws.',
      redirects: 'routes.jsx: REDIRECTS, then the two ways in, each with where it goes.',
    },
    constants,
    movers,
    kinds,
    built,
    mine,
    addresses,
    tabs: tabRows,
    profileTabs,
    bootPlaces: boot.table,
    redirects: table.redirects,
  }
}

/* ---- pageTransition.js ------------------------------------------------------ */

async function transitionsFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const nav = await load('src/app/nav.js')
  const { transitionFor, sameScreen, NEW_TRACKER_STEPS, PLACE_PATHS } = await load('src/app/pageTransition.js')
  const form = await load('src/utils/trackerForm.js')
  const formSteps = [...form.STEPS.map((s) => s.path), form.ONE_PAGE]
  if (JSON.stringify(NEW_TRACKER_STEPS) !== JSON.stringify(formSteps)) fail('pageTransition.js#NEW_TRACKER_STEPS no longer agrees with trackerForm.js')

  const run = nav.trackerPath(RUN)
  const run2 = nav.trackerPath(`at://${ME}/${NS}.number/run2`)
  const mira = `/profile/${MIRA}/${NS}.number/m1`
  const spaceRun = nav.trackerPath(SPACE_RUN)
  // check-shell's rows: from, to, the history action, the account.
  const listed = [
    ['/', '/trackers', 'PUSH'], ['/trackers', '/friends', 'PUSH'], [run, '/profile', 'PUSH'], ['/feed', '/friends', 'REPLACE'],
    ['/trackers', run, 'PUSH'], [run, `${run}/history`, 'PUSH'], ['/profile', '/settings', 'PUSH'], ['/settings', '/settings/blocked', 'PUSH'], ['/friends', mira, 'PUSH'],
    [`/profile/${MIRA}`, `/profile/${MIRA}/followers`, 'PUSH'], [`${run}/history`, run, 'PUSH'], ['/settings', '/profile', 'POP'], [run, '/trackers', 'POP'],
    [run, '/trackers', 'PUSH'], ['/friends/groups', '/friends', 'PUSH'],
    ['/', '/check-in/evening', 'PUSH'], ['/trackers', '/trackers/new', 'PUSH'], ['/friends/groups', '/friends/groups/new', 'PUSH'], ['/check-in/evening', '/check-in/evening/done', 'REPLACE'],
    ['/check-in/evening/done', '/', 'PUSH'], ['/trackers/new/who', run, 'REPLACE'], ['/trackers/new', '/trackers', 'POP'],
    ['/trackers/new', '/trackers/new/details', 'REPLACE'], ['/trackers/new/goal', '/trackers/new/details', 'REPLACE'], ['/trackers/new/who', '/trackers/new/all', 'REPLACE'],
    ['/trackers/new/all', '/trackers/new', 'REPLACE'],
    ['/trackers', '/trackers', 'PUSH'], ['/trackers?group=folder', '/trackers', 'REPLACE'], ['/trackers', '/trackers/board', 'PUSH'], ['/trackers/board', '/trackers', 'POP'],
    [`/profile/${MIRA}`, `/profile/${MIRA}/badges`, 'PUSH'], [`/profile/${MIRA}/check-ins`, `/profile/${MIRA}`, 'POP'], [`${run}/edit`, `${run}/edit/goal`, 'REPLACE'],
    ['/trackers', null, 'PUSH'], [null, '/trackers', 'PUSH'], [null, null, 'POP'],
    [`/profile/${ME}`, '/trackers', 'PUSH'], [`/profile/${MIRA}`, '/friends', 'PUSH'],
    // 11 §2.18.
    ['/', '/check-in/ev', 'PUSH'], ['/check-in/ev', '/check-in/ev/done', 'REPLACE'], ['/check-in/ev/done', '/', 'PUSH'], ['/trackers/new/goal', '/trackers/new/details', 'POP'],
    ['/profile/mira.test', '/profile/mira.test/badges', 'REPLACE'], ['/profile/mira.test', '/profile/mira.test/followers', 'PUSH'],
  ].map(([from, to, action]) => ({ from, to, action, me: { did: ME } }))

  // A pool of pages of every sort, and pairs drawn from it.
  const pool = [
    '/', '/trackers', '/trackers/board', '/friends', '/profile', '/trackers/', '/trackers?group=folder', '/trackers#x', '/friends/groups', '/friends/groups?group=x', '/settings', '/settings/blocked',
    '/check-ins', '/check-ins/evening', '/notifications', '/achievements', '/leaderboard', '/profile/edit', '/nowhere', '/feed',
    '/check-in/evening', '/check-in/evening/', '/check-in/evening/done', '/check-in/morning', '/trackers/new', '/trackers/new/', '/trackers/new/details', '/trackers/new/goal', '/trackers/new/who',
    '/trackers/new/all', '/trackers/new/zzz', '/trackers/new/details/x', '/trackers/new?kind=auto', '/friends/groups/new', '/friends/groups/new-group',
    run, `${run}/`, `${run}/history`, `${run}/log`, `${run}/edit`, `${run}/edit/goal`, `${run}/edit/details`, `${run}/edit?x=1`, `${run2}/edit`, `${run2}/edit/goal`, run2, mira, `${mira}/history`,
    spaceRun, `${spaceRun}/edit`, `${spaceRun}/edit/goal`, `/space/${ME}/${NS}.group/self/${ME}/${NS}.number/r2/edit`, `/space/${MIRA}/${NS}.personal/self/${ME}/${NS}.number/r2/edit`,
    `/profile/${ME}`, `/profile/${ME}/badges`, `/profile/${MIRA}`, `/profile/${MIRA}/`, `/profile/${MIRA}/trackers`, `/profile/${MIRA}/check-ins`, `/profile/${MIRA}/checkins`, `/profile/${MIRA}/activity`,
    `/profile/${MIRA}/badges`, `/profile/${MIRA}/followers`, `/profile/${MIRA}/following`, `/profile/${MIRA}/people`, `/profile/${MIRA}/bogus`, `/profile/${encodeURIComponent(MIRA)}`,
    `/profile/${encodeURIComponent(MIRA)}/badges`, '/profile/mira.test', '/profile/Mira.test', '/profile/mira.test/badges', '/profile/me.test', '/profile/@me.test/badges',
    `/profile/${BAD}`, `/profile/${BAD}/badges`, '/profile/Edit', nav.challengePath(CH), nav.activityPath(ENTRY), `/profile/${JONAS}/${NS}.challenge/c1`,
  ]
  const r = random(221 + seed)
  const pairs = [...listed]
  const mes = [{ did: ME }, { did: ME, handle: 'me.test' }, { did: MIRA }, null, {}]
  while (pairs.length < 400 * times) {
    const from = r.pick(pool)
    // Half the draws stay near where they started, where the rules are.
    const to = r.chance(0.5) ? r.pick(pool) : r.pick(pool.filter((p) => p.split('/')[1] === from.split('/')[1]))
    pairs.push({ from, to, action: r.pick(['PUSH', 'PUSH', 'REPLACE', 'POP']), me: r.pick(mes) })
  }
  const kinds = pairs.map(({ from, to, action, me }) => {
    const answer = transitionFor(from, to, { action, me: me === null ? undefined : me })
    if (me && Object.keys(me).length === 1 && transitionFor(from, to, { action, me: me.did }) !== answer) fail(`transitionFor(${from}, ${to}) answers differently for the bare DID`)
    return row({ from, to, action, me, r: answer })
  })
  if (transitionFor('/', '/trackers') !== 'tab') fail('transitionFor no longer takes PUSH when no action is given')

  // sameScreen, both ways round.
  const sames = [[`${run}/edit`, `${run}/edit/details`], [`${run}/edit`, `${run2}/edit`], ['/trackers', '/trackers/board'], ['', '/'], ['/x?a', '/x#b']]
  const rs = random(222 + seed)
  while (sames.length < 180 * times) sames.push([rs.pick(pool), rs.pick(pool)])
  const same = sames.flatMap(([from, to]) => [{ from, to, r: sameScreen(from, to) }, { from: to, to: from, r: sameScreen(to, from) }])

  return {
    about: {
      places: 'PLACE_PATHS.',
      steps: 'NEW_TRACKER_STEPS, which the exporter holds to trackerForm.js (its STEPS, then ONE_PAGE).',
      kinds: 'transitionFor(from, to, { action, me }): `r` is the kind, null for none. A `from` or `to` that is null was null.',
      same: 'sameScreen(from, to).',
    },
    places: PLACE_PATHS,
    steps: NEW_TRACKER_STEPS,
    kinds,
    same,
  }
}

/* ---- gate.js ---------------------------------------------------------------- */

async function gateFixture(load, fail, more = ONCE) {
  const { times } = more
  const gate = await load('src/app/gate.js')
  const { needsOnboarding, looksFirstRun } = await load('src/utils/onboarding.js')

  // What a store holds, by name.
  const HOLDS = {
    empty: { trackers: [], folders: [], preferences: null },
    trackers: { trackers: [{}], folders: [], preferences: null },
    folders: { trackers: [], folders: [{}], preferences: null },
    onboarded: { trackers: [], folders: [], preferences: { value: { onboardedAt: '2026-10-01T08:00:00Z' } } },
    preferences: { trackers: [], folders: [], preferences: { value: { theme: 'dark' } } },
  }
  const phase = []
  const flags = [false, true]
  // A flag is written only where it is true.
  const on = (v) => (v ? true : undefined)
  for (const isReady of flags) for (const isAuthenticated of flags) for (const offline of flags) {
    // Until someone is signed in the store is not read: one row of each is
    // enough, unless more is asked for.
    const signedIn = isReady && isAuthenticated
    for (const status of ['idle', 'loading', 'ready', 'error']) for (const loaded of flags) for (const settled of flags) for (const holds of Object.keys(HOLDS)) {
      for (const online of flags) for (const open of flags) {
        if (!signedIn && times === 1 && !(status === 'ready' && loaded && !settled && holds === 'empty' && online)) continue
        const auth = { isReady, isAuthenticated, offline }
        const store = { status, loadedAt: loaded ? 1 : null, settledAt: settled ? 5 : null, ...HOLDS[holds] }
        const sync = { online }
        phase.push(row({
          ready: on(isReady), authed: on(isAuthenticated), unreachable: on(offline), status, loaded: on(loaded), settled: on(settled), holds, online: on(online), open: on(open),
          needs: on(needsOnboarding(store, sync)),
          looks: on(looksFirstRun(store)),
          awaiting: on(gate.awaitingFirstLoad({ auth, store, sync })),
          r: gate.gatePhase({ auth, store, sync, onboardingOpen: open }),
        }))
      }
    }
  }

  const flowBoot = []
  for (const authReady of flags) for (const isFlow of flags) for (const offline of flags) for (const hadSession of flags) {
    flowBoot.push({ authReady, isFlow, offline, hadSession, r: gate.flowBootShape({ auth: { isReady: authReady }, isFlow, offline, hadSession }) })
  }

  // bootChrome reads the store's preferences record: none, one without
  // `onboardedAt`, an empty one, and a date.
  const STORES = [
    ['no store', null, undefined],
    ['no preferences', { status: 'loading', preferences: null }, undefined],
    ['no onboardedAt', { status: 'loading', preferences: { value: { theme: 'dark' } } }, undefined],
    ['an empty onboardedAt', { status: 'loading', preferences: { value: { onboardedAt: '' } } }, ''],
    ['onboarded', { status: 'loading', preferences: { value: { onboardedAt: '2026-10-01T08:00:00Z' } } }, '2026-10-01T08:00:00Z'],
  ]
  const chrome = []
  for (const authReady of flags) for (const offline of flags) for (const hadSession of flags) for (const [store, state, onboardedAt] of STORES) {
    chrome.push(row({ authReady, store, onboardedAt, offline, hadSession, r: gate.bootChrome({ auth: { isReady: authReady }, store: state, offline, hadSession }) }))
  }

  return {
    about: {
      phases: 'GATE_PHASES.',
      phase:
        'gatePhase({ auth, store, sync: { online }, onboardingOpen: open }) as `r`, for a session that is `ready` (isReady), `authed` (isAuthenticated) and `unreachable` (auth.offline) and a store with `status`, a `loadedAt` when `loaded`, a `settledAt` when `settled`, and what `holds` names (empty; trackers; folders; onboarded: preferences with onboardedAt; preferences: a record without it). `needs` and `looks` are utils/onboarding.js#needsOnboarding(store, sync) and looksFirstRun(store), which the gate asks; `awaiting` is awaitingFirstLoad. A flag is written only where it is true.',
      flowBoot: 'flowBootShape({ auth: { isReady: authReady }, isFlow, offline, hadSession }).',
      chrome: 'bootChrome({ auth: { isReady: authReady }, store, offline, hadSession }): `store` names the store, `onboardedAt` is its preferences.value.onboardedAt (left out when there is none).',
    },
    phases: gate.GATE_PHASES,
    phase,
    flowBoot,
    chrome,
  }
}

/* ---- syncWords.js, overlays.js, keyboard.js, theme.js ----------------------- */

// A copy of a module that keeps state, loaded fresh for one run.
let serial = 0
const fresh = (rel) => import(`${pathToFileURL(path.join(ROOT, rel)).href}?shell=${++serial}`)

async function overlayScripts(fail, r, count) {
  const KINDS = ['compose', 'log', 'report']
  const PATHS = ['/', '/check-in/evening', '/check-in/evening/', '/check-in/evening/done', '/trackers/new', '/check-ins/evening']
  const scripts = []
  // check-shell's run, then draws.
  const listed = [
    ['holds', '/check-in/evening'], ['holds', '/check-in/evening/'], ['holds', '/check-in/evening/done'], ['holds', '/'], ['holds', '/trackers/new'],
    ['compose', 'a'], ['compose', 'b'], ['release'], ['holds', '/'], ['busy', 0, true], ['close', 0], ['release'], ['closeAll'], ['release'], ['open', 'compose', 'now'], ['close', 'nope'], ['closeAll'],
  ]
  for (let n = 0; n < count; n++) {
    const overlays = await fresh('src/app/overlays.js')
    const ids = []
    const steps = []
    const length = n === 0 ? listed.length : r.int(4, 14)
    for (let i = 0; i < length; i++) {
      let step
      if (n === 0) step = listed[i]
      else {
        const known = () => (ids.length && r.chance(0.85) ? r.int(0, ids.length - 1) : 'nope')
        step = r.pick([
          () => ['open', r.pick(KINDS), `p${i}`], () => ['hold', r.pick(KINDS), `p${i}`], () => ['compose', `p${i}`], () => ['release'], () => ['release'],
          () => ['close', known()], () => ['close', known()], () => ['busy', known(), r.chance(0.7)], () => ['holds', r.pick(PATHS)], () => ['closeAll'],
        ])()
      }
      const [op, a, b] = step
      const id = typeof a === 'number' ? ids[a] : a
      let result
      if (op === 'open') ids.push((result = overlays.openOverlay(a, b)))
      else if (op === 'hold') ids.push((result = overlays.holdOverlay(a, b)))
      else if (op === 'compose') overlays.composeHandler(a)
      else if (op === 'release') result = overlays.releaseHeld()
      else if (op === 'close') overlays.closeOverlay(id)
      else if (op === 'busy') overlays.setOverlayBusy(id, b)
      else if (op === 'holds') result = overlays.holdsCompose(a)
      else if (op === 'closeAll') overlays.closeAllOverlays()
      const state = overlays.getOverlays()
      // composeHandler makes an id the script was not handed: read it back.
      if (op === 'compose') ids.push(state.held.at(-1).id)
      const shown = (o) => ({ id: o.id, kind: o.kind, payload: o.payload, busy: !!o.busy })
      steps.push(row({
        op,
        kind: op === 'open' || op === 'hold' ? a : undefined,
        payload: op === 'open' || op === 'hold' ? b : op === 'compose' ? a : undefined,
        id: op === 'close' || op === 'busy' ? id : undefined,
        busy: op === 'busy' ? b : undefined,
        path: op === 'holds' ? a : undefined,
        r: result,
        open: state.open.map(shown),
        held: state.held.map(shown),
        anyBusy: overlays.overlaysBusy(),
      }))
    }
    if (overlays.holdsCompose('/', { open: [] }) !== false || overlays.holdsCompose('/', { open: [{}] }) !== true) fail('overlays.js#holdsCompose no longer reads the state it is handed')
    scripts.push(steps)
  }
  return scripts
}

// keyboard.js against a fake document, as check-shell runs it: one layer that
// binds every key says whether a press reached the layers.
async function keyboardRows(load, fail, r, count) {
  const keyboard = await fresh('src/app/keyboard.js')
  const device = await load('src/state/checkinDevice.js')
  if (typeof globalThis.document !== 'undefined') fail('a document is already defined: keyboard.js cannot be run against a fake one')
  const handlers = []
  let modal = false
  globalThis.document = {
    addEventListener: (t, fn) => t === 'keydown' && handlers.push(fn),
    removeEventListener: () => handlers.splice(0),
    querySelector: (sel) => (modal && sel === '[aria-modal="true"]' ? {} : null),
  }
  const wasOn = device.keyboardShortcutsEnabled()
  try {
    const uninstall = keyboard.installKeyboard()
    let fired = false
    const all = new Proxy({}, { get: () => () => { fired = true } })
    const off = keyboard.registerShortcuts(() => all)
    const press = (c) => {
      fired = false
      modal = c.modal
      device.setKeyboardShortcuts(c.on)
      const target = {
        nodeType: 1,
        tagName: c.text ? 'INPUT' : 'BODY',
        isContentEditable: false,
        getAttribute: () => null,
        closest: (sel) => ((c.typeahead && sel.includes('[role="menu"]')) || (c.spaceTarget && sel.startsWith('button')) ? {} : null),
      }
      handlers[0]({ key: c.key, target, defaultPrevented: c.handled, isComposing: c.composing, ctrlKey: c.ctrl, metaKey: c.meta, altKey: c.alt, preventDefault() {} })
      return fired
    }
    const plain = { handled: false, composing: false, ctrl: false, meta: false, alt: false, text: false, modal: false, on: true, typeahead: false, spaceTarget: false }
    const KEYS = ['n', 'N', 'l', '1', '9', '/', ' ', 'Spacebar', 'Escape', 'ArrowLeft', 'Enter', 'Tab', 'é', 'É', '\u0130', 'ß', '😀', 'Dead', '', undefined]

    // keyName, and whether the name is a character key: with the setting
    // off a plain press reaches the layers only when it is not one.
    const keys = KEYS.map((key) => row({ key, name: keyboard.keyName(key === undefined ? {} : { key }), reaches: press({ ...plain, key }), reachesOff: press({ ...plain, key, on: false }) }))
    if (keyboard.keyName(undefined) !== '' || keyboard.keyName(null) !== '') fail('keyboard.js#keyName no longer reads no event as no key')

    // The gate: each rule alone and in pairs for every key, then draws.
    const FLAGS = Object.keys(plain)
    const presses = []
    const add = (c) => presses.push({ key: c.key, set: FLAGS.filter((f) => c[f]), fired: press(c) })
    for (const key of ['n', '1', ' ', 'Escape', 'ArrowLeft']) {
      add({ ...plain, key })
      for (const a of FLAGS) {
        add({ ...plain, key, [a]: !plain[a] })
        for (const b of FLAGS) if (a < b) add({ ...plain, key, [a]: !plain[a], [b]: !plain[b] })
      }
    }
    while (presses.length < count) {
      const c = { key: r.pick(KEYS.filter((k) => k !== undefined)) }
      for (const f of FLAGS) c[f] = r.chance(f === 'on' ? 0.7 : 0.2)
      add(c)
    }
    off()
    uninstall()

    // The layers: newest first, and a handler that answers false passes the
    // key down. `null` is a layer that does not bind the key.
    const stacks = [[true], [false], [null], [], [true, true], [true, false], [false, true], [true, null], [null, false], [false, false, false], [true, undefined], [undefined, false]]
    while (stacks.length < 60) stacks.push(Array.from({ length: r.int(0, 5) }, () => r.pick([true, false, false, null, undefined])))
    const layers = stacks.map((stack) => {
      const un = keyboard.installKeyboard()
      const asked = []
      const offs = stack.map((answer, i) => keyboard.registerShortcuts(answer === null ? {} : { n: () => (asked.push(i), answer) }))
      const e = { key: 'n', target: null, prevented: false, preventDefault() { this.prevented = true } }
      device.setKeyboardShortcuts(true)
      modal = false
      handlers[0](e)
      offs.forEach((o) => o())
      un()
      // A handler that answers nothing has taken the key: only `false` passes it on.
      return { stack: stack.map((a) => (a === null ? 'unbound' : a === false ? 'passes' : 'takes')), asked, taken: e.prevented }
    })
    return { keys, presses, layers }
  } finally {
    device.setKeyboardShortcuts(wasOn)
    delete globalThis.document
  }
}

// theme.js#resolveTheme reads the system through window.matchMedia: run it
// once with a light system and once with a dark one.
async function themeRows(load, fail) {
  const theme = await load('src/app/theme.js')
  if (typeof globalThis.window !== 'undefined' || typeof globalThis.document !== 'undefined') fail('a window is already defined: theme.js cannot be run against a fake one')
  const choices = ['system', 'light', 'dark', 'System', 'LIGHT', 'Dark', '', ' dark', 'dark ', 'auto', 'sepia', null, undefined]
  const resolve = []
  try {
    for (const system of ['light', 'dark']) {
      globalThis.window = { matchMedia: () => ({ matches: system === 'dark' }) }
      globalThis.document = {}
      for (const choice of choices) resolve.push(row({ choice, system, r: theme.resolveTheme(choice) }))
    }
  } finally {
    delete globalThis.window
    delete globalThis.document
  }
  return { key: theme.THEME_KEY, choices: theme.THEME_CHOICES, pageColors: theme.PAGE_COLORS, resolve }
}

async function wordsFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const { syncWords, syncShown, connectionOf, UPDATING_WORDS } = await load('src/app/syncWords.js')
  if (UPDATING_WORDS !== 'Updating the app') fail('syncWords.js#UPDATING_WORDS changed: it is the one row SyncWords does not port')

  const sync = []
  const flags = [false, true]
  for (const online of flags) for (const unreachable of flags) for (const syncing of flags) for (const waited of flags) for (const pending of [-1, 0, 1, 2, 3, 12, 1000]) {
    const state = { online, pending, syncing, unreachable, waited }
    sync.push({ ...state, text: syncWords(state), shown: syncShown(state), connection: connectionOf(state) })
  }
  if (syncWords() !== '' || syncShown() !== false || connectionOf() !== 'online') fail('syncWords.js no longer reads no state as synced and online')

  const r = random(231 + seed)
  const overlays = await overlayScripts(fail, r, 16 * times)
  const keyboard = await keyboardRows(load, fail, random(232 + seed), 420 * times)
  const theme = await themeRows(load, fail)

  return {
    about: {
      sync: 'syncWords.js: `text` syncWords(state), `shown` syncShown(state), `connection` connectionOf(state), for a state of online, pending, syncing, unreachable and waited.',
      overlays:
        'overlays.js, a fresh copy for each script. A step is one call: `open` openOverlay(kind, payload), `hold` holdOverlay(kind, payload), `compose` composeHandler(payload), `release` releaseHeld(), `close` closeOverlay(id), `busy` setOverlayBusy(id, busy), `holds` holdsCompose(path), `closeAll`. `r` is what the call answered (left out for none); `open`, `held` and `anyBusy` (overlaysBusy()) are the store after it.',
      keys: 'keyboard.js#keyName({ key }) as `name` (no `key`: an event with none). `reaches`: whether a plain press of the key reached the layers; `reachesOff`: the same with the Keyboard shortcuts setting off, which only a key that is not a character key does.',
      presses:
        'keyboard.js#onKeyDown: whether a press reached the layers (`fired`). `set` names what is true of the press: `handled` defaultPrevented, `composing` isComposing, `ctrl`, `meta`, `alt`; `text` the target is a text field; `modal` a sheet is open; `on` the Keyboard shortcuts setting; `typeahead` the target is inside a menu; `spaceTarget` the target is a button.',
      layers: 'keyboard.js: a stack of layers, oldest first, each binding "n" with a handler that `takes` it or `passes` it down (answers false), or `unbound`. `asked` is the layers whose handler ran, in the order asked; `taken` whether one took the key.',
      theme: 'theme.js: `key` THEME_KEY, `choices` THEME_CHOICES, `pageColors` PAGE_COLORS, and `resolve`: resolveTheme(choice) where the device is in `system`.',
    },
    sync,
    overlays,
    keys: keyboard.keys,
    presses: keyboard.presses,
    layers: keyboard.layers,
    theme,
  }
}

/* ---- authWords.js and pdsHosts.js ------------------------------------------- */

// Hosts the URL standard runs through IDNA, which the Swift reader does not
// (06 §2.15): not ASCII, or spelling an "xn--" label.
const needsIdna = (host) => /[^\u0000-\u007f]|(^|\.)xn--/i.test(host)

async function authFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const A = await load('src/screens/auth/authWords.js')
  const { PDS_HOSTS } = await load('src/config/pdsHosts.js')
  const { CALLBACK_PARAMS } = await load('oauth-client-backend.js')
  if (JSON.stringify([...CALLBACK_PARAMS].sort()) !== JSON.stringify(['did', 'error', 'session', 'signin'])) fail('oauth-client-backend.js#CALLBACK_PARAMS changed: returnPathFor drops them')

  // signInErrorWords: check-shell's and 11 §11.1's rows, each rule's words in
  // every spelling, then letters that only look like a match.
  const errors = [
    'access_denied', 'The user rejected the request', 'This sign-in link has expired or was already used. Please sign in again.', 'temporarily_unavailable', 'VITE_BACKEND_URL is not set.',
    'server_error', 'invalid_request', null, undefined, '', '  ', 'invalid_grant', 'fetch failed', 'boom',
    'ACCESS_DENIED', 'Denied', 'REJECT', 'Cancelled by the user', 'cancel', 'canc el', 'Expired', 'Already Used', 'already  used', 'alreadyused', 'unknown authorization session', 'Unknown Authorization Session',
    'unavailable', 'Timed out', 'timedout', 'time out', 'timeout', 'TIMEOUT', 'timed  out', 'time  out', 'timedd out', 'ECONNREFUSED', 'econnreset', 'Fetch Failed', 'fetch  failed', 'NetworkError when attempting to fetch',
    'network', 'vite_backend_url', 'Vite_Backend_Url', 'VITE_BACKEND_URL', 'xVITE_BACKEND_URLx', 'VITE_BACKEND_URL denied', 'expired and denied', 'network expired', 'timeout cancel',
    ' access_denied ', '\u00a0cancel\u00a0', '\ufeffexpired', 're\u017fect', 'cance\u017f', 'networ\u212a', 'NETWOR\u212a', 't\u0131meout', 'T\u0130MEOUT', 'ｃａｎｃｅｌ', 'cancél', 'cance\u0301l', 'can\u200bcel',
    'time\nout', 'timed\tout', 'time\u00a0out', 'error: access_denied (the user said no)', '{"error":"invalid_grant"}', 'Error: connect ECONNREFUSED 127.0.0.1:443', 'x', '0', 'false',
  ].map((raw) => row({ raw, r: A.signInErrorWords(raw) }))

  // cleanHandle and handleProblem.
  const handles = [
    'alex bsky', 'al_ex.bsky', 'alex', '@Alex.Bsky.Social', 'did:plc:x', 'https://pds.x', ' @Alex.bsky.social ', 'alex.bsky.social', 'did:plc:abc', '', null, undefined, 'al&ex.com',
    'http://pds.x', 'HTTPS://PDS.X', 'https:/pds.x', 'httpss://x', 'DID:PLC:X', 'did:', 'did', '@', '@@alex.test', '@ alex.test', '.alex.test', 'alex.test.', 'alex..test', 'a.b', '-.-', '.', '..', '-',
    'alex\u00a0bsky.social', 'alex\tbsky.social', 'alex\u200bbsky.social', 'alex\u3000.test', '\ufeffalex.test\ufeff', 'ALEX.TEST', 'álex.test', 'ÁLEX.TEST', 'alex.tést', '\u212a.test', '\u0130.test', 'ΟΔΟΣ.test',
    'alex_.test', 'alex.test/x', 'alex.test?x', 'alex@test.com', 'alex.test:443', '😀.test', '1.2', '123', 'xn--bcher-kva.example', 'a b.c d',
  ].map((raw) => row({ raw, clean: A.cleanHandle(raw), problem: A.handleProblem(raw) }))

  // returnPathFor: check-shell's, check-welcome's and 11 §11.1's rows, then
  // what a browser's reading changes, then draws.
  const group = `at://${JONAS}/space/${NS}.group/3k`
  const listed = [
    null, undefined, '', 'x', '/', '//evil.com/x', '/sign-in', '/sign-in/', '/create-account?x=1', '/.//host', '/a/../sign-in', '/profile/mira.test', '/friends/groups?group=at%3A%2F%2Fx&ref=me',
    '/profile/x?session=a&did=b&signin=c&error=d&keep=1', '/profile/x#hash', '/%2e%2e/x',
    `/challenge/${JONAS}/c1`, '/create-account/', '//evil.example', 'https://x', `/profile/${encodeURIComponent(MIRA)}?ref=alexrivera.bsky.social&tab=x`, `/profile/${encodeURIComponent(MIRA)}?tab=x`,
    `/challenge/${JONAS}/c1?ref=jonas&session=t&did=d&error=e`, '/profile/x?signin=abc&tab=1',
    '/friends', `/friends/groups?group=${encodeURIComponent(group)}&ref=mira.test&session=s1&did=did:plc:me`, '/sign-in?x=1', '/friends?ref=mira.test', '/\\evil.example/x',
    '/.//evil.example', '/a/..//evil.example', '/%2e//evil.example', '/friends/./groups',
    // The sign-in pages in every spelling.
    '/sign-in/x', '/Sign-in', '/sign-in?x', '/sign-in#x', '/./sign-in', '/sign-in/.', '/sign-in/..', '/sign-in//', '/create-account/./', '/create-account/x/..', '/x/../create-account', '/sign%2Din', '/%73ign-in',
    '/sign-in\\', '/\\sign-in', '/sign-in\t', '/sign\n-in', ' /sign-in', '/sign-in ',
    // A path as a browser reads it.
    '/x ', '/x\u0000', '/a b', '/a^b`c{d}e|f', '/a"b<c>d', "/a'b", '/a\\b', '/a/\\/b', '/é', '/%C3%A9', '/😀', '/%', '/%2', '/%2F', '/%2f%2Fhost', '/a//b', '/a/./b/../c', '/..', '/.', '/a/..', '/a/.', '/a/%2E',
    '/a/%2e/', '/a/.%2E/b', '/a/%2e%2E', '/a/..b', '/a/...', '/.../x', '/a/b/../../../c', '/\u00a0x', '/x\u00a0', ' /x', '/x\n', '/\n', '/\r/', '/\tx', '/x\ty', '/a\u0001b', '/a\u007fb', '/a\u0085b', '/a\u2028b',
    // A query as URLSearchParams writes it again.
    '/a?b c', '/a?b\'c"d<e>f', '/a?x=%41+b&y', '/a?', '/a??x=1', '/a?&&x=1&&', '/a?=1', '/a?x', '/a?x=1=2', '/é?é=é', `/a?x=${BAD}`, '/a?x=%zz', '/a?REF=1&ref=2&Ref=3', '/a?ref', '/a?ref=&x', '/a#?x=1',
    '/a?x=1#y?z', '/x?a=1&a=2&b=%26&c=%3D&d=+&e=%2B', '/x?%72ef=1', '/x?re%66=1', '/x?did=1&DID=2', '/x?a=é', '/x?a=%C3%A9', '/x?a=%FF', '/x?a b=c d', '/x?a=*-._~!', "/x?a=()'", '/x?a=%2520', '/x?a=\u0000',
    '/x?ref=1&ref=2&x=ref', '/x?session', '/x?error=&error', '/x?signin=%20', '/x? ref=1', '/x?ref%20=1', '/x?ref\u0301=1', '/x?\u212a=1', '/x?a=😀', '/x?a=1&', '/x?&', '/x?=', '/x?==', '/x?a==&=b',
    // An address that names a host: its path is what comes back, or `/` where no browser reads it.
    '/\\evil.example', '/\\evil.example?x=1&ref=2', '/\\evil.example#x', '/\\\\evil.example/x', '/\\/evil.example/x', '/\t/evil.com/x?y=1', '/\n\\evil.com/x', '/\\EVIL.example/../sign-in', '/\\evil.example/sign-in',
    '/\\evil.example//x', '/\\evil.example\\x', '/\\app.invalid/x', '/\\a b/x', '/\\ host/x', '/\\host /x', '/\\host:80/x?ref=1&k=2', '/\\host:443/x', '/\\host:99999/x', '/\\host:/x', '/\\host:8a/x', '/\\:80/x',
    '/\\user@host/x', '/\\user:pw@host/x', '/\\@host/x', '/\\user@/x', '/\\a@b@c/x', '/\\[::1]/x', '/\\[::1/x', '/\\[::1]:80/x', '/\\[1::2::3]/x', '/\\1.2.3.4/x', '/\\1.2.3.4.5/x', '/\\0x7f.1/x', '/\\1.2.3/x',
    '/\\999.1/x', '/\\a..b/x', '/\\.../x', '/\\ho%73t/x', '/\\h%20st/x', '/\\ho%st/x', '/\\a%00b/x', '/\\a^b/x', '/\\a|b/x', '/\\a<b/x', '/\\', '/\\\\', '/\\?x', '/\\#x', '/\\/', '/\t/', '/\\\t',
  ].map((p) => ({ path: p }))
  const idna = ['/\\évil.example/x', '/\\xn--bcher-kva.example/x', '/\\XN--BCHER-KVA.example/x?ref=1&a=b', '/\\bücher.example/sign-in', '/\\faß.de/x', '/\\%C3%A9.com/x', '/\\xn--/x', '/\\a.xn--b/x', '/\\xn--a/x', '/\\\ufffd.com/x', '/\\a\u00adb.com/x']
    .map((p) => ({ path: p, idna: true }))

  // Whether the browser's reader refuses the address outright.
  const refuses = (p) => {
    try {
      new URL(p, 'https://app.invalid')
      return false
    } catch {
      return true
    }
  }
  // The host an address names, as a browser finds it: tabs and line breaks
  // out, then what follows a second "/" or "\". Its escapes are read too
  // ("%C3%A9" is "é").
  const hostOf = (p) => {
    if (typeof p !== 'string' || !/^\/(?!\/)/.test(p)) return ''
    const m = /^\/[/\\]+([^/\\?#]*)/.exec(p.replace(/[\t\n\r]/g, ''))
    if (!m) return ''
    if (/[^\u0000-\u007f]/.test(m[1])) return m[1]
    return Buffer.from(m[1].replace(/%([0-9a-fA-F]{2})/g, (_, hex) => String.fromCharCode(parseInt(hex, 16))), 'latin1').toString('utf8')
  }
  const r = random(241 + seed)
  const segs = ['a', 'profile', 'mira.test', 'friends', 'groups', 'sign-in', 'create-account', '.', '..', '%2e', '%2E%2e', '.%2e', 'é', 'a b', '%41', '%', '', '', 'x\\y', 'a^b', 'did:plc:mira', "it's"]
  const pairs = ['ref=me', 'session=s', 'did=d', 'signin=n', 'error=e', 'keep=1', 'group=at%3A%2F%2Fx', 'a=b+c', 'x', '=y', 'a=%zz', 'é=é', "q='\"<>", 'REF=1', 'a=1', 'a=2', '', 'ref', 'tab=x y', 'e=%2B%20', 'ref=%72', '%72ef=x']
  const hosts = ['evil.example', 'app.invalid', 'EVIL.example', 'a b', 'host:80', 'host:99999', 'user@host', '[::1]', '1.2.3.4', '1.2.3.4.5', 'ho%73t', '']
  const drawn = []
  while (listed.length + idna.length + drawn.length < 420 * times) {
    const lead = r.pick(['/', '/', '/', '/', '/', '/', '/', '/', '//', '/\\', '/\t/', '', 'x/', ' /'])
    const host = lead === '/\\' || lead === '/\t/' ? `${r.pick(hosts)}/` : ''
    const body = Array.from({ length: r.int(0, 4) }, () => r.pick(segs)).join(r.pick(['/', '/', '/', '\\', '//']))
    const query = r.chance(0.6) ? `?${Array.from({ length: r.int(0, 4) }, () => r.pick(pairs)).join('&')}` : ''
    const hash = r.chance(0.15) ? r.pick(['#h', '#?x=1', '#']) : ''
    const p = lead + host + body + r.pick(['', '', '', '/']) + query + hash
    drawn.push(row({ path: p, idna: needsIdna(hostOf(p)) || undefined }))
  }
  const returns = [...listed, ...idna, ...drawn].map(({ path: p, idna: listedIdna }) => {
    const marked = needsIdna(hostOf(p)) || undefined
    if (!marked !== !listedIdna) fail(`${JSON.stringify(p)} ${marked ? 'names a host IDNA reads: move it to the idna list' : 'is on the idna list, and names no host IDNA reads'}`)
    return row({ path: p, idna: marked, refused: marked ? refuses(p) : undefined, r: A.returnPathFor(p) })
  })
  // What returnPathFor answers, it answers again for (a public page's bar hands it on).
  for (const { path: p, r: back } of returns) if (A.returnPathFor(back) !== back) fail(`returnPathFor(${JSON.stringify(p)}) is ${JSON.stringify(back)}, which it reads as ${JSON.stringify(A.returnPathFor(back))}`)

  return {
    about: {
      words: 'authWords.js: SIGN_IN_WORDS, by its keys.',
      errors: 'signInErrorWords(raw).',
      handles: '`clean` cleanHandle(raw), `problem` handleProblem(raw).',
      returns:
        'returnPathFor(path). Rows marked `idna` name a host that is not ASCII or spells an xn-- label: the URL standard runs those through IDNA, which the Swift reader does not (06 §2.15); `refused` says whether the browser refuses that address outright, the one case where the two may differ.',
      hosts: 'config/pdsHosts.js: PDS_HOSTS, whole.',
    },
    words: A.SIGN_IN_WORDS,
    noHandle: A.NO_HANDLE,
    appName: A.APP_NAME,
    errors,
    handles,
    returns,
    hosts: PDS_HOSTS,
  }
}

/* ---- registration ----------------------------------------------------------- */

const FIXTURES = {
  'js-shell-paths': pathsFixture,
  'js-shell-transitions': transitionsFixture,
  'js-shell-gate': gateFixture,
  'js-shell-words': wordsFixture,
  'js-shell-auth': authFixture,
}

export default function register({ fixture, load, fail, LONDON }) {
  for (const [name, build] of Object.entries(FIXTURES)) fixture(name, () => build(load, fail), { zone: LONDON, depth: 2 })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many draws from seeds moved on by `seed` (and, for the gate, every
 * combination). Nothing here writes a file. A script outside the repo
 * imports this, writes each answer as `<name>.json` into a scratch folder,
 * and runs the Swift suites with TRACKERKIT_SHELL_FIXTURES naming that
 * folder (JSShellFixture.swift):
 *
 *   for (const name of names) fs.writeFileSync(`${dir}/${name}.json`, JSON.stringify(await build(name, { load, fail, times: 20, seed: 1000 })))
 *
 * Run it with TZ=Europe/London, as the tool runs this module. `load` is
 * import() of a path from the repo root and `fail` throws.
 */
export const names = Object.keys(FIXTURES)
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name](load, fail, { times, seed })
}
