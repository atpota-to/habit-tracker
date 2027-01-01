/**
 * Someone else's page opened by its address: what it asks for, when, and what
 * it remembers of them.
 *
 * Covers:
 *   utils/didResolver.js      a person's host is looked up once for a page's
 *     reads and kept a few minutes. Nothing a remembered host refuses is
 *     believed before the directory has been asked again, so a person who
 *     moved is found at their new host and their records are never said to be
 *     gone; your own records always ask the directory; a failure is kept by
 *     nobody
 *   services/bskyService.js   profiles the same: one question for a person,
 *     however many parts of a page ask, and the ones it didn't answer asked
 *     again
 *   utils/headStart.js, hooks/useHeadStart.js, and the reads begun with it
 *     (services/challengeService.js, feedService.js): a board, notes and
 *     replies asked for beside the record, handed out once, never after a
 *     failure, a Try again, a block, or for somebody else, and never for
 *     anything in a private space
 *
 *   node scripts/check-page-reads.mjs     → exits 0, prints a line per check
 */
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import * as esbuild from 'esbuild'
import { MINI_REACT } from './mini-react.mjs'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')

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
async function thrown(fn) {
  try {
    await fn()
    return null
  } catch (e) {
    return e
  }
}
const tick = (ms = 5) => new Promise((r) => setTimeout(r, ms))

/** Bundle the modules in `{ Name: path }` so that they share theirs, a fresh copy each time. */
async function load(modules, stubs = {}) {
  const out = await esbuild.build({
    stdin: { contents: Object.entries(modules).map(([name, at]) => `export * as ${name} from ${JSON.stringify(at === 'react' ? at : `./${at}`)}`).join('\n'), resolveDir: ROOT },
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
    logLevel: 'silent',
    define: { 'import.meta.env': '{}', 'process.env.NODE_ENV': '"production"' },
    plugins: [
      {
        name: 'stubs',
        setup(build) {
          build.onResolve({ filter: /.*/ }, (args) => {
            const hit = Object.keys(stubs).find((k) => args.path === k || args.path.endsWith(`/${k}`))
            return hit ? { path: hit, namespace: 'stub' } : undefined
          })
          build.onLoad({ filter: /.*/, namespace: 'stub' }, (args) => ({ contents: stubs[args.path], loader: 'js' }))
        },
      },
    ],
  })
  return import(`data:text/javascript;base64,${Buffer.from(`${out.outputFiles[0].text}\n//${Math.random()}`).toString('base64')}`)
}

const ME = 'did:plc:me'
const MIRA = 'did:plc:mira'
const SAM = 'did:plc:sam'
const json = (body, status = 200) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } })
const gone = () => json({ error: 'RecordNotFound', message: 'Could not locate record' }, 400)
const MINUTE = 60_000

/** The page's clock, in the check's hands. */
const realNow = Date.now
let late = 0
Date.now = () => realNow() + late

/** A device's settings. */
function device(held = {}) {
  const all = new Map(Object.entries(held))
  globalThis.localStorage = { getItem: (k) => all.get(k) ?? null, setItem: (k, v) => void all.set(k, String(v)), removeItem: (k) => void all.delete(k) }
}

/**
 * A network: who is asked what, `asked` a word each ("directory", "old
 * host"). `answers(name, url)` says what comes back.
 */
function network(answers) {
  const asked = []
  const names = { 'plc.directory': 'directory', 'other.directory': 'other directory', 'old.host': 'old host', 'new.host': 'new host', 'public.api.bsky.app': 'bluesky', 'other.view': 'other view' }
  globalThis.fetch = async (at) => {
    const url = new URL(String(at))
    const who = names[url.host]
    asked.push(who)
    await tick(1)
    return answers(who, url)
  }
  return asked
}
const docAt = (host) => json({ id: MIRA, service: [{ id: '#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint: `https://${host}` }] })
const record = (url) => json({ uri: `at://${MIRA}/a.b.c/${url.searchParams.get('rkey')}`, cid: 'c', value: { at: url.host } })
const RESOLVER = { R: 'src/utils/didResolver.js', T: 'src/utils/trackerPage.js', P: 'src/utils/plcDirectoryService.js' }

/* ------------------------------------------------------ where they are */

await check('one look at the directory answers for a page’s reads of one person, asked together or one after another', async () => {
  device()
  const asked = network((who, url) => (who === 'directory' ? docAt('old.host') : record(url)))
  const { R } = await load(RESOLVER)
  await Promise.all([R.getRecordFromPds(MIRA, 'a.b.c', '1'), R.getRecordFromPds(MIRA, 'a.b.c', '2'), R.resolvePdsEndpoint(MIRA)])
  eq(asked, ['directory', 'old host', 'old host'], 'together')
  asked.length = 0
  eq((await R.getRecordFromPds(MIRA, 'a.b.c', '3')).value, { at: 'old.host' })
  eq(await R.fromTheirHost(MIRA, async (host) => host), 'https://old.host')
  eq(asked, ['old host'], 'after')
  await R.resolvePdsEndpoint(MIRA)
  eq(asked, ['old host', 'directory'], 'asked where they are, it is always looked up')
})

await check('…for a few minutes, and at the directory this device uses', async () => {
  device()
  const asked = network((who, url) => (who.endsWith('directory') ? docAt(who === 'directory' ? 'old.host' : 'new.host') : record(url)))
  const { R, P } = await load(RESOLVER)
  await R.getRecordFromPds(MIRA, 'a.b.c', '1')
  late = 6 * MINUTE
  await R.getRecordFromPds(MIRA, 'a.b.c', '1')
  late = -MINUTE
  await R.getRecordFromPds(MIRA, 'a.b.c', '1')
  late = 0
  eq(asked, ['directory', 'old host', 'directory', 'old host', 'directory', 'old host'], 'after its time, and when the clock goes back')
  asked.length = 0
  P.setPlcDirectoryUrl('https://other.directory')
  eq((await R.getRecordFromPds(MIRA, 'a.b.c', '1')).value, { at: 'new.host' })
  eq(asked, ['other directory', 'new host'])
})

await check('someone who moved is found at their new host, whatever the one they left says', async () => {
  for (const [how, left] of Object.entries({
    'there is no such record': gone,
    'the repo has gone': () => json({ error: 'RepoDeactivated', message: 'Repo is deactivated' }, 400),
    'an error of its own': () => json({ error: 'InternalServerError' }, 500),
    'no answer': () => Promise.reject(new TypeError('Failed to fetch')),
  })) {
    device()
    let at = 'old.host'
    const asked = network((who, url) => (who === 'directory' ? docAt(at) : who === 'old host' && at !== 'old.host' ? left() : record(url)))
    const { R } = await load(RESOLVER)
    await R.getRecordFromPds(MIRA, 'a.b.c', '1')
    at = 'new.host'
    asked.length = 0
    eq((await R.getRecordFromPds(MIRA, 'a.b.c', '1')).value, { at: 'new.host' }, how)
    eq(asked, ['old host', 'directory', 'new host'], how)
    asked.length = 0
    await R.getRecordFromPds(MIRA, 'a.b.c', '1')
    eq(asked, ['new host'], `${how}: then that one is remembered`)
  }
})

await check('a record that is gone is gone once the directory says they are still there, and is a failed read while it can’t say', async () => {
  device()
  let directory = () => docAt('old.host')
  const asked = network((who, url) => (who === 'directory' ? directory() : url.searchParams.get('rkey') === 'x' ? gone() : record(url)))
  const { R, T } = await load(RESOLVER)
  await R.getRecordFromPds(MIRA, 'a.b.c', '1')
  asked.length = 0
  const e = await thrown(() => R.getRecordFromPds(MIRA, 'a.b.c', 'x'))
  eq([e.code, e.status, T.remoteReadFailure(e), asked], ['RecordNotFound', 400, 'missing', ['old host', 'directory']], 'asked once more, and read once')
  asked.length = 0
  await R.getRecordFromPds(MIRA, 'a.b.c', '1')
  eq(asked, ['old host'], 'a host that says so has answered: it stays remembered')
  for (const [how, away] of Object.entries({ 'an error': () => json({}, 503), 'no answer': () => Promise.reject(new TypeError('Failed to fetch')) })) {
    directory = away
    eq(T.remoteReadFailure(await thrown(() => R.getRecordFromPds(MIRA, 'a.b.c', 'x'))), 'failed', how)
    directory = () => docAt('old.host')
    await R.getRecordFromPds(MIRA, 'a.b.c', '1')
  }
})

await check('what failed is kept by nobody, and your own record asks the directory every time', async () => {
  device()
  let down = true
  const asked = network((who, url) => (who === 'directory' ? (down ? json({}, 503) : docAt('old.host')) : record(url)))
  const { R } = await load(RESOLVER)
  eq(!!(await thrown(() => R.getRecordFromPds(MIRA, 'a.b.c', '1'))), true)
  down = false
  await R.getRecordFromPds(MIRA, 'a.b.c', '1')
  eq(asked, ['directory', 'directory', 'old host'])
  asked.length = 0
  await R.getRecordFromPds(MIRA, 'a.b.c', '1', { own: true })
  eq(asked, ['directory', 'old host'], 'an edit writes it back')

  // A host that failed is looked up again by a Try again.
  let away = true
  const then = network((who, url) => (who === 'directory' ? docAt('old.host') : away ? json({}, 502) : record(url)))
  const fresh = await load(RESOLVER)
  eq(!!(await thrown(() => fresh.R.getRecordFromPds(MIRA, 'a.b.c', '1'))), true)
  away = false
  await fresh.R.getRecordFromPds(MIRA, 'a.b.c', '1')
  eq(then, ['directory', 'old host', 'directory', 'old host'])
})

/* --------------------------------------------------------- who they are */

const SERVICE = { B: 'src/services/bskyService.js', V: 'src/utils/appViewService.js' }
const faces = (url, name = (d) => d.slice(-4)) => json({ profiles: url.searchParams.getAll('actors').filter((d) => !d.includes('nobody')).map((did) => ({ did, handle: `${did.slice(8)}.test`, displayName: name(did) })) })

await check('a profile is asked for once by all the parts of a page, and remembered a few minutes', async () => {
  device()
  const urls = []
  const asked = network((who, url) => (urls.push(url.searchParams.getAll('actors')), faces(url)))
  const { B, V } = await load(SERVICE)
  const [a, b, c] = await Promise.all([B.getProfiles([MIRA]), B.getProfiles([MIRA, SAM]), B.getProfiles([SAM, MIRA, SAM])])
  eq(urls, [[MIRA], [SAM]], 'together')
  eq([[...a.keys()], [...b.keys()].sort(), [...c.keys()].sort()], [[MIRA], [MIRA, SAM], [MIRA, SAM]], 'each gets whom it asked for, and nobody else')
  a.get(MIRA).displayName = 'changed'
  eq((await B.getProfiles([MIRA])).get(MIRA).displayName, 'mira', 'one reader’s copy is its own')
  eq(urls.length, 2)
  await B.getProfiles([MIRA], { fresh: true })
  eq(urls.length, 3, 'a Try again asks')
  late = 6 * MINUTE
  await B.getProfiles([MIRA])
  late = 0
  eq(urls.length, 4, 'and so does a later visit')
  asked.length = 0
  V.setAppViewUrl('https://other.view')
  await B.getProfiles([SAM])
  eq(asked, ['other view'], 'another AppView starts with none')
})

await check('someone it doesn’t know, and a question that failed, are asked about again', async () => {
  device()
  let down = true
  const asked = network((who, url) => (down ? json({}, 502) : faces(url)))
  const { B } = await load(SERVICE)
  eq((await B.getProfiles([MIRA])).size, 0)
  down = false
  eq((await B.getProfiles([MIRA, 'did:plc:nobody'])).size, 1)
  await B.getProfiles([MIRA, 'did:plc:nobody'])
  eq(asked.length, 3)
})

await check('a long list goes out side by side, 25 to a question, and one that fails leaves out its own', async () => {
  device()
  let open = 0
  let most = 0
  const sizes = []
  globalThis.fetch = async (at) => {
    const url = new URL(String(at))
    sizes.push(url.searchParams.getAll('actors').length)
    most = Math.max(most, ++open)
    await tick(5)
    open--
    return sizes.length && url.searchParams.getAll('actors').includes('did:plc:p30') ? json({}, 500) : faces(url)
  }
  const { B } = await load(SERVICE)
  const all = Array.from({ length: 60 }, (_, i) => `did:plc:p${i}`)
  const got = await B.getProfiles(all)
  eq([sizes, most, got.size], [[25, 25, 10], 3, 35])
})

/* ---------------------------------------------- asked beside the record */

/** An index whose every read is `answer(table, filters)`, with what was asked. */
function index(answer) {
  const asked = []
  const supabase = {
    from(table) {
      const filters = {}
      const q = new Proxy(
        {},
        {
          get(_, name) {
            if (name === 'then') {
              asked.push(table.replace('trackerapp_', ''))
              return (yes, no) => tick(1).then(() => answer(table, filters)).then(yes, no)
            }
            return (...args) => ((filters[name] = [...(filters[name] || []), args]), q)
          },
        },
      )
      return q
    },
  }
  return { asked, supabase }
}
const ENTRY = `at://${MIRA}/app.ethogram.entry/1`
const CHALLENGE = `at://${MIRA}/app.ethogram.challenge/1`
const IN_SPACE = `at:space/${MIRA}/app.ethogram.group/3kg/${MIRA}/app.ethogram.challenge/1`
const INDEX = { 'supabase.js': 'export const supabase = globalThis.__index', 'bskyService.js': 'export const getProfiles = async (dids) => { (globalThis.__faces ||= []).push(dids); return new Map() }', 'levelingService.js': 'export const loadLevels = async () => new Map()', 'useUserLevel.js': 'export const primeUserLevels = () => {}' }
const none = { blockedDids: [], localOutgoing: false }

await check('an answer begun early is handed out once, and never an old one, a failed one, or one let go of', async () => {
  const { H } = await load({ H: 'src/utils/headStart.js' })
  let n = 0
  const read = (a = {}) => async () => ({ n: ++n, ...a })
  H.headStart('a', read())
  H.headStart('a', read())
  eq([(await H.pickUp('a', read())).n, (await H.pickUp('a', read())).n], [1, 2], 'begun once, taken once')
  H.headStart('a', read())
  late = MINUTE
  eq((await H.pickUp('a', read())).n, 4, 'a minute on')
  late = 0
  H.headStart('a', read({ failed: true }))
  await tick()
  eq((await H.pickUp('a', read())).n, 6, 'it failed')
  const letGo = H.headStart('a', read())
  letGo()
  H.headStart('a', read())
  letGo()
  eq((await H.pickUp('a', read())).n, 8, 'letting go of one leaves the next')
})

await check('replies begun with the entry are the thread’s only for the same reader with the same blocks, and never for a Try again', async () => {
  const { asked, supabase } = index((table) => ({ data: table.includes('like') ? [{ did: SAM }] : table.includes('comment') ? [{ uri: 'c', did: SAM, text: 'Well run' }] : [], error: null }))
  globalThis.__index = supabase
  const { F } = await load({ F: 'src/services/feedService.js' }, INDEX)
  F.beginEngagement(ENTRY, null, none)
  const first = asked.length
  eq(first > 0, true)
  const e = await F.readEngagement(ENTRY, null, none)
  eq([e.likeCount, e.comments.length, e.failed, asked.length], [1, 1, false, first], 'a visitor')
  await F.readEngagement(ENTRY, null, none)
  eq(asked.length > first, true, 'the next reader asks')

  const again = async (begin, read, opts) => {
    const end = F.beginEngagement(ENTRY, ...begin)
    await tick()
    const at = asked.length
    const got = await F.readEngagement(ENTRY, ...read, opts)
    end()
    return [asked.length > at, got]
  }
  eq((await again([ME, none], [ME, none]))[0], false, 'signed in')
  eq((await again([ME, none], [ME, { blockedDids: [SAM], localOutgoing: true }]))[1].comments, [], 'someone they blocked since is left out')
  eq((await again([ME, { blockedDids: [SAM], localOutgoing: false }], [ME, none]))[0], true)
  eq((await again([ME, none], [ME, { blockedDids: [], localOutgoing: true }]))[0], true, 'the store’s blocks have come')
  eq((await again([null, none], [ME, none]))[0], true, 'somebody else')
  eq((await again([ME, none], [ME, none], { again: true }))[0], true, 'Try again')
  const at = asked.length
  F.beginEngagement(IN_SPACE, ME, none)
  eq(asked.length, at, 'nothing in a private space')
})

await check('a challenge’s board and its people are asked for beside it, and never for one in a private space', async () => {
  const { asked, supabase } = index((table) => (table.includes('leaderboard') ? { data: [{ participant_did: SAM, participant_handle: 'sam.test', total: 12, days_logged: 3 }], error: null } : { count: 4, error: null }))
  globalThis.__index = supabase
  globalThis.__faces = []
  const world = (globalThis.__world = { online: true })
  const M = await load(
    { C: 'src/services/challengeService.js', Board: 'src/hooks/useChallengeStandings.js', People: 'src/hooks/useChallengePeople.js', React: 'react' },
    { ...INDEX, react: MINI_REACT, 'syncStore.js': 'export const useOnline = () => globalThis.__world.online' },
  )
  M.C.beginChallengeReads(IN_SPACE)
  eq(asked, [], 'in a space')
  const v = { substrate: 'number', goal: { type: 'reach', aggregation: 'sum', targetValue: 100 }, template: {} }
  const page = (uri) => {
    const h = M.React.renderHook(() => [M.Board.useChallengeStandings({ uri, value: v }), M.People.useChallengePeople({ uri, value: v })])
    h.render()
    return h
  }
  M.C.beginChallengeReads(CHALLENGE)
  eq([...asked].sort(), ['challenge_leaderboard', 'challenge_participant_records'])
  await tick()
  eq(globalThis.__faces, [[SAM]], 'and who is on it')
  const h = page(CHALLENGE)
  await tick()
  const [board, people] = h.result
  eq([board.rows.map((r) => r.current), people.count, asked.length], [[12], 4, 2], 'the page asks for neither again')
  board.retry()
  people.retry()
  await tick()
  eq(asked.length, 4, 'Try again does')
  // One that failed before the page drew it is asked for again, not shown as failed.
  let down = true
  const second = index(() => (down ? { data: null, count: null, error: { message: '503' } } : { data: [], count: 2, error: null }))
  supabase.from = second.supabase.from
  M.C.beginChallengeReads(CHALLENGE)
  await tick()
  down = false
  const late = page(CHALLENGE)
  await tick()
  eq([late.result[0].failed, late.result[1].count, world.online], [false, 2, true])
})

await check('a page lets go of what it began when it goes or turns to another address, not as its record lands', async () => {
  const M = await load({ H: 'src/hooks/useHeadStart.js', React: 'react' }, { react: MINI_REACT })
  const said = []
  let key = 'a'
  const h = M.React.renderHook(() =>
    M.H.useHeadStart(key, () => {
      const k = key
      said.push(`begin ${k}`)
      return () => said.push(`let go of ${k}`)
    }),
  )
  h.render()
  h.render()
  key = null
  h.render()
  eq(said, ['begin a'], 'the record is here')
  key = 'b'
  h.render()
  eq(said, ['begin a', 'let go of a', 'begin b'])
  h.unmount()
  eq(said.slice(3), ['let go of b'])
})

/* ---------------------------------------------------------------- result */

Date.now = realNow
console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
