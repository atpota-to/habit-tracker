#!/usr/bin/env node
/**
 * check-bsky-apps: which Bluesky app things open in (D-72): the list we
 * curate, held to Aturi's catalogue, and the account's pick.
 *
 *   the list       every app on it is in @aturi.to/waypoints under the same
 *                  name, with a mark, and can open a profile and a post and
 *                  start a post with words in it
 *   the addresses  a profile's, a post's and a draft's in each, always https
 *                  and always on the app's own host, whatever a handle holds
 *   the pick       what a stored one reads as, and the words that say it
 *   the draft      the words another app is given
 *   the opener     app/bluesky.js over a fake store: straight to the app
 *                  picked, inside the press, else the list
 *   the code       who may import the catalogue and the marks, that no
 *                  screen writes a Bluesky address of its own, and the
 *                  privacy policy's line
 *
 *   node scripts/check-bsky-apps.mjs     → exits 0, prints a line per group
 */
import fs from 'node:fs'
import path from 'node:path'
import { createRequire } from 'node:module'
import { fileURLToPath } from 'node:url'
import { WAYPOINT_DESTINATIONS_DATA, describeComposeIntent } from '@aturi.to/waypoints'
import { BSKY_APPS } from '../src/constants/bskyApps.js'
import * as A from '../src/utils/bskyApps.js'
import { bskyAppUrl, bskyAppsFor } from '../src/utils/bskyLinks.js'
import { MARKS } from '../src/screens/bluesky/marks.js'
import { PRIVATE_KEYS } from '../src/utils/privateSettings.js'

const ROOT = path.dirname(path.dirname(fileURLToPath(import.meta.url)))
const read = (rel) => fs.readFileSync(path.join(ROOT, rel), 'utf8')
/** The source without its comments. */
const code = (rel) => read(rel).replace(/^\s*\/\/.*$/gm, '').replace(/\/\*[\s\S]*?\*\//g, '')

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

const DID = 'did:plc:mira'
const MIRA = { kind: 'profile', did: DID, handle: 'mira.test' }
const POST = { kind: 'post', uri: `at://${DID}/app.bsky.feed.post/3kpost`, handle: 'mira.test' }
const DRAFT = { kind: 'compose', text: 'Ran 10.2 km & back\n\nhttps://ethogram.app/?ref=alex.test#x' }
const HOSTS = { bluesky: 'bsky.app', anisota: 'anisota.net', blacksky: 'blacksky.community', deer: 'deer.social', mu: 'mu.social', northsky: 'northsky.app', witchsky: 'witchsky.app' }

await group('the list is the catalogue’s, with a mark each, and every app on it does all three', () => {
  ok(BSKY_APPS.length > 1, 'there is a choice')
  eq(BSKY_APPS[0].id, 'bluesky', 'Bluesky is first')
  const rest = BSKY_APPS.slice(1).map((a) => a.name)
  eq(rest, [...rest].sort((a, b) => a.localeCompare(b, 'en')), 'the others by name')
  eq(new Set(BSKY_APPS.map((a) => a.id)).size, BSKY_APPS.length, 'no app twice')
  eq(BSKY_APPS.map((a) => a.id).sort(), Object.keys(HOSTS).sort(), 'this check names each app’s host')
  for (const { id, name } of BSKY_APPS) {
    const app = WAYPOINT_DESTINATIONS_DATA[id]
    ok(!!app, `${id} is in the catalogue`)
    if (!app) continue
    eq(app.name, name, `${id}’s name`)
    ok(id !== A.ASK_EACH_TIME && id.length <= 64, `${id} can be saved as the pick`)
    ok(['profile', 'post'].every((t) => app.supportedTypes.includes(t)), `${name} opens profiles and posts`)
    ok(describeComposeIntent(app)?.prefillsText === true, `${name} starts a post with the words in it`)
    ok(/^<svg[\s>][\s\S]*<\/svg>\s*$/.test(MARKS[id] || ''), `${name} has a mark`)
    ok(/currentColor/.test(MARKS[id] || '') && !/<script|\son\w+=|href=/i.test(MARKS[id] || ''), `${name}’s mark draws in the ink around it, and only draws`)
  }
  eq(Object.keys(MARKS).sort(), BSKY_APPS.map((a) => a.id).sort(), 'no mark for an app that isn’t on the list')
})

await group('an address in each app, on its own host', () => {
  for (const { id, name } of BSKY_APPS) {
    eq(bskyAppUrl(id, MIRA), `https://${HOSTS[id]}/profile/mira.test`, `${name}: a profile`)
    eq(bskyAppUrl(id, { ...MIRA, handle: '@mira.test' }), `https://${HOSTS[id]}/profile/mira.test`, `${name}: a handle with its @`)
    eq(bskyAppUrl(id, { kind: 'profile', did: DID }), `https://${HOSTS[id]}/profile/${encodeURIComponent(DID)}`, `${name}: a profile by DID`)
    eq(bskyAppUrl(id, POST), `https://${HOSTS[id]}/profile/mira.test/post/3kpost`, `${name}: a post`)
    eq(bskyAppUrl(id, { kind: 'post', uri: POST.uri }), `https://${HOSTS[id]}/profile/${encodeURIComponent(DID)}/post/3kpost`, `${name}: a post by DID`)
    const draft = new URL(bskyAppUrl(id, DRAFT))
    eq([draft.protocol, draft.host, draft.pathname], ['https:', HOSTS[id], '/intent/compose'], `${name}: where a post is written`)
    eq([...draft.searchParams], [['text', DRAFT.text]], `${name}: the words come through whole, and nothing else does`)
    // A handle is a stranger's to write.
    for (const handle of ['../../evil', 'a/b?c#d', '//evil.test', 'x@evil.test', 'javascript:alert(1)']) {
      const url = new URL(bskyAppUrl(id, { ...MIRA, handle }))
      eq([url.protocol, url.host, url.search, url.hash, url.username], ['https:', HOSTS[id], '', '', ''], `${name}: the handle ${handle}`)
      ok(/^\/profile\/[^/]+$/.test(url.pathname), `${name}: ${handle} stays one part of the address (${url.pathname})`)
    }
  }
  eq(bskyAppUrl('bluesky', { kind: 'post', uri: `at://${DID}/app.ethogram.number/3k` }), null, 'not a post')
  eq(bskyAppUrl('bluesky', { kind: 'post', uri: 'nonsense' }), null, 'not an address')
  eq(bskyAppUrl('bluesky', { kind: 'profile' }), null, 'nobody')
  eq(bskyAppUrl('bluesky', { kind: 'compose', text: '  ' }), null, 'nothing to write')
  eq(bskyAppUrl('bluesky', { kind: 'feed' }), null, 'a kind it doesn’t know')
  eq(bskyAppUrl('bluesky', null), null, 'no target')
  eq(bskyAppUrl('impro', MIRA), null, 'an app in the catalogue and not on the list')
  for (const id of ['constructor', '__proto__', 'nope', null]) eq(bskyAppUrl(id, MIRA), null, `no app called ${id}`)
  for (const t of [MIRA, POST, DRAFT]) eq(bskyAppsFor(t).map((a) => a.id), BSKY_APPS.map((a) => a.id), `a ${t.kind} lists every app, in order`)
  eq(bskyAppsFor(MIRA)[1], { id: 'anisota', name: 'Anisota', url: 'https://anisota.net/profile/mira.test' }, 'a row')
})

await group('the pick, and its words', () => {
  eq(A.bskyAppOf({ bskyApp: 'anisota' }), 'anisota', 'an app')
  for (const s of [null, undefined, {}, { bskyApp: 'ask' }, { bskyApp: '' }, { bskyApp: 'gone' }, { bskyApp: 7 }, { bskyApp: 'constructor' }]) eq(A.bskyAppOf(s), null, `${JSON.stringify(s)} asks each time`)
  eq(['ask', 'anisota', 'impro', '', null, 'constructor'].map(A.isBskyAppChoice), [true, true, false, false, false, false], 'what may be saved')
  eq([null, 'anisota', 'bluesky'].map(A.bskyAppWord), ['Ask each time', 'Anisota', 'Bluesky'], 'the row’s value')
  eq(A.bskyAppChoices()[0], { value: 'ask', title: 'Ask each time' }, 'asking is the first choice')
  eq(A.bskyAppChoices().length, BSKY_APPS.length + 1, 'then every app')
  eq([null, 'anisota'].map(A.openWords), ['Open on Bluesky', 'Open in Anisota'], 'a profile’s menu')
  eq([null, 'anisota'].map(A.openWordsInside), ['open on Bluesky', 'open in Anisota'], 'inside the button’s name')
  eq([null, 'anisota'].map(A.takeWords), ['Open in another app', 'Open in Anisota'], 'the composer’s button')
  eq(
    [MIRA, { kind: 'profile', did: DID }, POST, DRAFT].map((t) => Object.values(A.listWords(t)).join(' / ')),
    ['Open in / @mira.test', 'Open in / This profile', 'Open in / The post you just made', 'Write it in / Your words go too, and you post it there.'],
    'the list’s title, and what it is about',
  )
  ok(PRIVATE_KEYS.includes('bskyApp'), 'kept in the private settings where the account can (D-50)')
  for (const id of ['preferences', 'privateSettings']) {
    const f = JSON.parse(read(`lexicons/app.ethogram.${id}.json`)).defs.main.record
    eq([f.properties.bskyApp?.type, f.properties.bskyApp?.maxLength], ['string', 64], `app.ethogram.${id} has the field`)
    ok(!f.properties.bskyApp?.knownValues && !f.properties.bskyApp?.enum, `${id}: the list can change without the lexicon`)
    ok(!(f.required || []).includes('bskyApp'), `${id}: absent is allowed`)
  }
})

await group('the words another app is given', () => {
  const link = 'https://ethogram.app/?ref=alex.test'
  const mentions = [{ did: DID, handle: 'mira.test' }, { did: 'did:plc:x', displayName: 'Nobody', status: 'missing' }, { did: 'did:plc:j', handle: '@jonas.test' }]
  eq(A.takenText({ message: ' Ran 10 km ', mentions, link }), `Ran 10 km\n\n@mira.test @jonas.test\n\n${link}`, 'the message, whoever was found, the link')
  eq(A.takenText({ message: `See ${link}`, link }), `See ${link}`, 'a link already in the message isn’t said twice')
  eq(A.takenText({ message: 'Hi' }), 'Hi', 'words alone')
  eq(A.takenText({ link }), link, 'a link alone')
  eq([A.takenText(), A.takenText({ message: '  ' })], ['', ''], 'nothing to take')
})

await group('the opener: the app picked inside the press, else the list', async () => {
  const { build } = createRequire(import.meta.url)('esbuild')
  const stub = {
    './overlays.js': 'export const openBskyApps = (target, more) => globalThis.__t.lists.push({ target, more })',
    '../state/trackerStore.js': 'export const getTrackerState = () => ({ settings: globalThis.__t.settings })',
    '../utils/chunkFiles.js': 'export const loadChunk = (f) => (globalThis.__t.fail ? Promise.reject(new Error("no file")) : f())',
  }
  const out = await build({
    entryPoints: [path.join(ROOT, 'src/app/bluesky.js')],
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
    plugins: [
      {
        name: 'stubs',
        setup(b) {
          b.onResolve({ filter: /.*/ }, (a) => (stub[a.path] ? { path: a.path, namespace: 'stub' } : undefined))
          b.onLoad({ filter: /.*/, namespace: 'stub' }, (a) => ({ contents: stub[a.path], loader: 'js' }))
        },
      },
    ],
  })
  const t = (globalThis.__t = { lists: [], opened: [], settings: null, fail: false })
  globalThis.window = { open: (...a) => t.opened.push(a) }
  const B = await import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
  let told = 0
  const onOpened = () => told++

  B.openOnBluesky(MIRA, { onOpened })
  eq([t.lists.length, t.opened.length, told], [1, 0, 0], 'no pick: the list, and nothing opened yet')
  eq(t.lists[0].target, MIRA, 'of this profile')
  ok(t.lists[0].more.onOpened === onOpened, 'which says when it has gone')

  t.settings = { value: { bskyApp: 'anisota' } }
  B.openOnBluesky(MIRA)
  eq([t.lists.length, t.opened.length], [2, 0], 'picked, but the addresses aren’t here yet: the list, never a wait the browser would block')

  t.fail = true
  await B.readyLinks()
  B.openOnBluesky(MIRA)
  eq([t.lists.length, t.opened.length], [3, 0], 'nor when they didn’t come')
  t.fail = false
  await B.readyLinks()
  B.openOnBluesky(MIRA, { onOpened })
  eq([t.lists.length, t.opened.length, told], [3, 1, 1], 'asked for again, they come, and the press opens it')
  eq(t.opened[0], ['https://anisota.net/profile/mira.test', '_blank', 'noopener,noreferrer'], 'in a window that can’t reach this one')

  B.openOnBluesky(POST)
  B.openOnBluesky(DRAFT)
  eq(t.opened.slice(1).map((a) => new URL(a[0]).pathname), ['/profile/mira.test/post/3kpost', '/intent/compose'], 'a post, and one to write')
  t.settings = { value: { bskyApp: 'gone' } }
  B.openOnBluesky(MIRA)
  t.settings = { value: { bskyApp: 'ask' } }
  B.openOnBluesky(MIRA)
  eq([t.lists.length, t.opened.length], [5, 3], 'an app no longer on the list, and asking each time')
  t.settings = { value: { bskyApp: 'bluesky' } }
  B.openOnBluesky({ kind: 'post', uri: 'nonsense' })
  eq([t.lists.length, t.opened.length], [6, 3], 'nothing is opened for a target with no address')
})

await group('the catalogue and the marks are loaded only where they are needed', () => {
  const files = []
  const walk = (dir) => {
    for (const e of fs.readdirSync(path.join(ROOT, dir), { withFileTypes: true })) {
      const rel = `${dir}/${e.name}`
      if (e.isDirectory()) walk(rel)
      else if (/\.jsx?$/.test(e.name)) files.push(rel)
    }
  }
  walk('src')
  const importing = (re) => files.filter((f) => re.test(code(f))).sort()
  eq(importing(/['"]@aturi\.to\/waypoints['"]/), ['src/utils/bskyLinks.js'], 'one file imports the catalogue')
  eq(importing(/['"]@aturi\.to\/waypoints\/icons['"]/), ['src/screens/bluesky/marks.js'], 'one the marks')
  eq(importing(/from ['"][^'"]*bskyLinks\.js['"]/), ['src/screens/bluesky/AppSheet.jsx'], 'the addresses are the list’s')
  eq(importing(/import\(['"][^'"]*bskyLinks\.js['"]\)/), ['src/app/bluesky.js'], 'and loaded ahead for a pick')
  eq(importing(/from ['"][^'"]*\/marks\.js['"]/), ['src/screens/bluesky/AppSheet.jsx'], 'the marks are the list’s')
  eq(importing(/import\(['"][^'"]*bluesky\/AppSheet\.jsx['"]\)/), ['src/app/OverlayHost.jsx'], 'which is a chunk of its own')
  eq(importing(/from ['"][^'"]*AppSheet\.jsx['"]/), [], 'never part of another')
  ok(/take a post to another Bluesky app[^']*gets its words/.test(read('src/constants/legal.js')), 'the privacy policy says what an app you take a post to gets')
  eq(importing(/bsky\.app\/(profile|intent)/).filter((f) => !f.startsWith('src/ui/gallery/')), [], 'no screen writes a Bluesky address of its own')
})

if (failures) {
  console.error(`\n${failures} failed`)
  process.exit(1)
}
console.log('\nall good')
