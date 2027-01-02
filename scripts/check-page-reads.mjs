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
 *     nobody, and a question nobody answers holds up only whoever asked it
 *   services/bskyService.js   profiles the same: one question for a person,
 *     however many parts of a page ask, and the ones it didn't answer asked
 *     again
 *   utils/headStart.js, hooks/useHeadStart.js, and the reads begun with it
 *     (services/challengeService.js, feedService.js): a board, notes and
 *     replies asked for beside the record, handed out once, never after a
 *     failure, a Try again, a block, or for somebody else, and never for
 *     anything in a private space
 *   app/earlyReads.js         the script index.html carries, which begins a
 *     public page's first reads before the app's code is here: index.html has
 *     it word for word; it asks, at every address nav.js#publicPageOf knows
 *     and at every other, for no more than the page then asks itself, by the
 *     same addresses; nothing where an account has been on the device, one is
 *     being deleted or a sign-in is coming back
 *   utils/earlyFetch.js       its answers taken once, and one that failed,
 *     broke off, is late or is old costs nothing: the page asks itself
 *
 *   node scripts/check-page-reads.mjs     → exits 0, prints a line per check
 */
import { readFileSync } from 'node:fs'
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

await check('a question nobody will ever answer takes only its own reader with it', async () => {
  device()
  let dead = true
  const asked = network((who, url) => (dead && who !== 'old host' ? new Promise(() => {}) : who === 'directory' ? docAt('old.host') : who === 'bluesky' ? json({ profiles: [{ did: MIRA, handle: 'mira.test' }] }) : record(url)))
  const { R, B } = await load({ ...RESOLVER, B: 'src/services/bskyService.js' })
  R.getRecordFromPds(MIRA, 'a.b.c', '1')
  B.getProfiles([MIRA])
  await tick()
  dead = false
  const inTime = (p) => Promise.race([p, tick(500).then(() => 'still waiting')])
  eq((await inTime(B.getProfiles([MIRA], { fresh: true })))?.size, 1, 'a Try again is a question of its own')
  late = 4000
  eq((await inTime(R.getRecordFromPds(MIRA, 'a.b.c', '1')))?.value, { at: 'old.host' }, 'nor does anyone who comes later wait for it')
  late = 0
  eq(asked.slice(2), ['bluesky', 'directory', 'old host'])
  dead = true
  const { B: again } = await load({ B: 'src/services/bskyService.js' })
  again.getProfiles([MIRA])
  await tick()
  dead = false
  late = 4000
  eq((await inTime(again.getProfiles([MIRA])))?.size, 1, 'a face the same')
  late = 0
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
const INDEX = { 'supabase.js': 'export const supabase = globalThis.__index', 'bskyService.js': 'export const getProfiles = async (dids) => { (globalThis.__faces ||= []).push(dids); return new Map() }' }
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

await check('…and one still on its way after a moment is asked for beside it', async () => {
  const { H } = await load({ H: 'src/utils/headStart.js' })
  const taken = async (begun, own, age) => {
    H.headStart('a', () => begun)
    late = age
    let asked = false
    const got = await Promise.race([H.pickUp('a', async () => ((asked = true), own)), tick(500).then(() => ({ n: 'still waiting' }))])
    late = 0
    return [got.n, !!got.failed, asked]
  }
  const in5 = (a) => tick().then(() => a)
  const never = new Promise(() => {})
  const own = { n: 'own' }
  const no = { failed: true }
  eq(await taken(in5({ n: 'begun' }), own, 1000), ['begun', false, false], 'a moment')
  eq(await taken(never, in5(own), 4000), ['own', false, true], 'it never comes')
  eq(await taken(in5({ n: 'begun' }), never, 4000), ['begun', false, true], 'whichever is first')
  eq(await taken(in5(no), tick(10).then(() => own), 4000), ['own', false, true], 'but not a failure, while the other may still come')
  eq(await taken(in5(no), no, 4000), [undefined, true, true], 'both failed')
  H.headStart('a', async () => ({ n: 'begun' }))
  await tick()
  late = 4000
  eq((await H.pickUp('a', async () => own)).n, 'begun', 'one that is here is the answer')
  late = 0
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
  // The board is read through its own view (sql/038, D-66), which leaves out
  // what a moderator took down.
  const { asked, supabase } = index((table) => (table.includes('standings') ? { data: [{ participant_did: SAM, participant_handle: 'sam.test', total: 12, days_logged: 3 }], error: null } : { count: 4, error: null }))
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
  eq([...asked].sort(), ['challenge_participant_records', 'challenge_standings'])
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
  // The board asked early is the one its page would ask for: the same viewer's, the same way up.
  const third = index((table) => (table.includes('standings') ? { data: [], error: null } : { count: 2, error: null }))
  supabase.from = third.supabase.from
  const boards = () => third.asked.filter((t) => t === 'challenge_standings').length
  const open = async (value, myDid) => {
    const end = M.C.beginChallengeReads(CHALLENGE, ME)
    const at = boards()
    M.React.renderHook(() => M.Board.useChallengeStandings({ uri: CHALLENGE, value }, { myDid })).render()
    await tick()
    end()
    return boards() - at
  }
  eq([await open(v, ME), await open(v, null), await open({ ...v, goal: { ...v.goal, direction: 'decrease' } }, ME)], [0, 1, 1])
  // One won on days needs what its rows measure, which the early read has asked (D-67).
  const streak = { ...v, goal: { type: 'streak', cadence: { frequency: 'daily' } } }
  eq(await open(streak, ME), 0, 'a streak’s board')
  // An index whose view can't say that (before sql/036) still answers an ordinary board, asked again without.
  // It hasn't sql/038's view either, so the leaderboard is what is asked.
  const old = index((table, filters) => {
    if (table.includes('standings')) return { data: null, error: { code: 'PGRST205' } }
    if (!table.includes('leaderboard')) return { count: 2, error: null }
    if (filters.select[0][0].includes('measure')) return { data: null, error: { code: '42703' } }
    return { data: [{ participant_did: SAM, participant_handle: 'sam.test', total: 12, days_logged: 3 }], error: null }
  })
  supabase.from = old.supabase.from
  const shown = async (value) => {
    M.C.beginChallengeReads(CHALLENGE)
    const one = M.React.renderHook(() => M.Board.useChallengeStandings({ uri: CHALLENGE, value }))
    one.render()
    await tick()
    await tick()
    return [one.result.rows.length, one.result.answered]
  }
  eq([await shown(v), await shown(streak)], [[1, true], [0, false]], 'and a streak’s isn’t online there')
})

await check('on an index without the board’s view the early read falls back to the leaderboard, and the page still asks for nothing again', async () => {
  // An index a migration behind (no sql/038): the view is missing, so the
  // older name is asked, once, and the view isn't asked for again for five
  // minutes (services/views.js).
  const gone = { data: null, count: null, error: { code: 'PGRST205', message: 'Could not find the table' } }
  const { asked, supabase } = index((table) =>
    table.includes('standings') ? gone : table.includes('leaderboard') ? { data: [{ participant_did: SAM, participant_handle: 'sam.test', total: 7, days_logged: 2 }], error: null } : { count: 3, error: null },
  )
  globalThis.__index = supabase
  globalThis.__faces = []
  globalThis.__world = { online: true }
  const M = await load(
    { C: 'src/services/challengeService.js', Board: 'src/hooks/useChallengeStandings.js', People: 'src/hooks/useChallengePeople.js', React: 'react' },
    { ...INDEX, react: MINI_REACT, 'syncStore.js': 'export const useOnline = () => globalThis.__world.online' },
  )
  const v = { substrate: 'number', goal: { type: 'reach', aggregation: 'sum', targetValue: 100 }, template: {} }
  M.C.beginChallengeReads(CHALLENGE)
  await tick(20)
  eq([...asked].sort(), ['challenge_leaderboard', 'challenge_participant_records', 'challenge_standings'], 'the view, then the name it stood in for')
  const h = M.React.renderHook(() => [M.Board.useChallengeStandings({ uri: CHALLENGE, value: v }), M.People.useChallengePeople({ uri: CHALLENGE, value: v })])
  h.render()
  await tick(20)
  const [board, people] = h.result
  eq([board.rows.map((r) => r.current), board.failed, people.count, asked.length], [[7], false, 3, 3], 'the page shows what the early read found')
  board.retry()
  await tick(20)
  eq(asked.slice(3), ['challenge_leaderboard'], 'and inside five minutes Try again asks the older name alone')
})

await check('what everyone has added up: asked once for every card, said as unknown where it is, and your own log counts at once (D-81 §14)', async () => {
  const other = `at://${MIRA}/app.ethogram.challenge/2`
  const calls = []
  let answer = (uris) => ({ data: uris.map((u) => ({ challenge_uri: u, total: u === CHALLENGE ? 34120 : 50 })), error: null })
  globalThis.__index = { rpc: async (name, { p_uris }, o) => (calls.push([name, p_uris, o]), answer(p_uris)) }
  const world = (globalThis.__world = { online: true })
  const modules = { C: 'src/services/challengeService.js', Total: 'src/hooks/useSharedTotal.js', AV: 'src/hooks/useFriendsAppView.js', React: 'react' }
  const stubs = { ...INDEX, react: MINI_REACT, 'syncStore.js': 'export const useOnline = () => globalThis.__world.online', 'trackerStore.js': "export const spaceOf = (c) => (String(c?.uri || '').startsWith('at:space/') ? 'space' : null)" }
  const M = await load(modules, stubs)
  const both = await Promise.all([M.C.loadChallengeTotal(CHALLENGE), M.C.loadChallengeTotal(other), M.C.loadChallengeTotal(CHALLENGE), M.C.loadChallengeTotal(IN_SPACE)])
  eq(both.map((r) => [r.total, r.answered]), [[34120, true], [50, true], [34120, true], [null, false]])
  eq(calls, [['trackerapp_challenge_together', [CHALLENGE, other], { get: true }]], 'one request, and never for one in a space')
  await Promise.all(Array.from({ length: 130 }, (_, i) => M.C.loadChallengeTotal(`at://${MIRA}/app.ethogram.challenge/n${i}`)))
  eq(calls.slice(1).map((c) => [c[1].length, c[2].get]), [[100, false], [30, false]], 'a hundred at a time, past an address’s length as a POST')

  const now = new Date('2026-10-18T20:20:00')
  const v = { substrate: 'number', goal: { type: 'reach', aggregation: 'sum' }, sharedTarget: 100000, template: { inputMethod: 'value', unit: 'km', scale: 1 }, startDate: '2026-10-09T12:00:00.000Z', endDate: '2026-11-07T12:00:00.000Z' }
  const NO_BOARD = { ranked: [], loading: false, error: null, status: null, ahead: 0 }
  const draw = async (m, challenge, board = NO_BOARD) => {
    const h = m.React.renderHook(() => m.Total.useSharedTotal(challenge, board, { now }))
    h.render()
    const first = h.result
    await tick(20)
    return { h, first }
  }
  const { h, first } = await draw(M, { uri: CHALLENGE, value: v })
  eq([first.loading, first.figure, h.result.loading, h.result.figure.strong, h.result.figure.rest], [true, null, false, '3,412', 'of 10,000 km'], 'read, then said')
  const mine = await draw(M, { uri: CHALLENGE, value: v }, { ...NO_BOARD, status: { type: 'reach', current: 12 }, ahead: 8 })
  eq(mine.h.result.figure.value, 3420, 'what this device has logged that the index hasn’t heard of')
  const waits = await draw(M, { uri: CHALLENGE, value: v }, { ...NO_BOARD, status: { type: 'reach', current: 12 }, loading: true })
  eq([waits.h.result.loading, waits.h.result.figure], [true, null], 'it waits for your own part, and never moves under you')
  // A group's is its board's sum, and nothing is asked.
  const before = calls.length
  const group = await draw(M, { uri: IN_SPACE, value: v }, { ...NO_BOARD, ranked: [{ id: 'a', current: 120 }, { id: 'b', current: null }, { id: 'c', current: 30.5 }] })
  eq([group.h.result.figure.value, calls.length - before], [150.5, 0])
  const shut = await draw(M, { uri: IN_SPACE, value: v }, { ...NO_BOARD, error: new Error('x'), retry: () => {} })
  eq([shut.h.result.failed, shut.h.result.figure], [true, null])
  // Any other challenge, and one still to start, ask for nothing.
  eq([(await draw(M, { uri: CHALLENGE, value: { ...v, sharedTarget: undefined } })).h.result, (await draw(M, { uri: CHALLENGE, value: { ...v, startDate: '2026-10-24T12:00:00.000Z' } })).h.result.figure, calls.length - before], [null, null, 0])

  // A read that failed is never 0, and one that comes back is read again.
  answer = () => ({ data: null, error: { code: '503', message: 'down' } })
  const down = await draw(M, { uri: CHALLENGE, value: v })
  eq([down.h.result.failed, down.h.result.figure], [true, null])
  answer = (uris) => ({ data: uris.map((u) => ({ challenge_uri: u, total: 500 })), error: null })
  down.h.result.retry()
  await tick(20)
  eq(down.h.result.figure.strong, '50')
  // An index from before sql/043 isn't online yet; nor does an empty answer from one never seen answering prove a thing.
  const F = await load(modules, stubs)
  answer = () => ({ data: null, error: { code: 'PGRST202', message: 'Could not find the function' } })
  const old = await draw(F, { uri: CHALLENGE, value: v })
  eq([old.h.result.online, old.h.result.failed, old.h.result.figure], [false, false, null])
  answer = () => ({ data: [], error: null })
  const quiet = await draw(F, { uri: CHALLENGE, value: v })
  eq([quiet.h.result.online, quiet.h.result.figure], [false, null])
  F.AV.markAppViewLive()
  eq((await draw(F, { uri: CHALLENGE, value: v })).h.result.figure.strong, '0', 'from one that is there, nobody has logged for it')
  eq(world.online, true)
})

await check('a group’s board reads a member’s public tracker from the index, else at their own host, and never anyone else’s (D-57)', async () => {
  const NUM = 'app.ethogram.number'
  const books = (did) => `at://${did}/${NUM}/books`
  const entry = (did, n, date) => ({ uri: `at://${did}/app.ethogram.entry/${n}`, did, tracker_uri: books(did), record: { tracker: books(did), date, value: 1, createdAt: `${date}T09:00:00.000Z` } })
  const JONAS = 'did:plc:jonas'
  const { supabase } = index((table, filters) => {
    if (table.includes('tracker_records')) return { data: [{ uri: books(MIRA), did: MIRA, record: { name: 'Books' } }], error: null }
    eq([filters.gte, filters.lte], [[['entry_date', '2026-10-01']], [['entry_date', '2026-10-31']]], 'the challenge’s days alone')
    return { data: [entry(MIRA, 1, '2026-10-02'), { ...entry(MIRA, 2, '2026-10-03'), did: SAM }], error: null }
  })
  globalThis.__index = supabase
  const SERVICES = { 'supabase.js': INDEX['supabase.js'], 'didResolver.js': `
    const W = () => globalThis.__hosts
    export const getRecordFromPds = async (did) => { W().asked.push(did); if (W().down.includes(did)) throw new Error('down'); return { value: { name: 'Books' } } }
    export const fromTheirHost = async (did, read) => { if (W().down.includes(did)) throw new Error('down'); return read('https://host.test') }
    export const listRecordsFromPds = async (host, did) => ({ records: W().entries[did] || [] })` }
  const hosts = (globalThis.__hosts = { asked: [], down: [], entries: {} })
  const at = (did, n, date) => ({ uri: `at://${did}/app.ethogram.entry/${n}`, value: entry(did, n, date).record })
  hosts.entries[JONAS] = [at(JONAS, 1, '2026-10-05'), at(JONAS, 2, '2026-09-30'), at(JONAS, 3, '2026-11-01')]
  const { T } = await load({ T: 'src/services/memberTrackers.js' }, SERVICES)
  const window = { start: '2026-10-01', end: '2026-10-31' }
  const got = await T.loadMemberTrackers([{ did: MIRA, uri: books(MIRA) }, { did: JONAS, uri: books(JONAS) }, { did: SAM, uri: books(MIRA) }, { did: SAM, uri: IN_SPACE }], window)
  eq(got.trackers.map((t) => t.did).sort(), [JONAS, MIRA])
  eq([got.entriesByTracker[books(MIRA)].length, got.entriesByTracker[books(JONAS)].map((e) => e.value.date), got.missed], [1, ['2026-10-05'], []], 'what they wrote themselves, inside the challenge')
  eq(hosts.asked, [JONAS], 'the one the index doesn’t know')
  // The index down: every host is asked. A host down: that one is named, the rest stand.
  supabase.from = index(() => ({ data: null, error: { message: '503' } })).supabase.from
  hosts.down = [JONAS]
  hosts.entries[MIRA] = [at(MIRA, 1, '2026-10-02')]
  const less = await T.loadMemberTrackers([{ did: MIRA, uri: books(MIRA) }, { did: JONAS, uri: books(JONAS) }], window)
  eq([less.trackers.map((t) => t.did), less.missed], [[MIRA], [books(JONAS)]])
  eq(await T.loadMemberTrackers([], window), { trackers: [], entriesByTracker: {}, missed: [] })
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

/* ------------------------------------------ before the app's code is here */

const { EARLY_READS_SCRIPT } = await import('../src/app/earlyReads.js')

let out = 0 // questions still out
/** Until the network has been quiet for a moment, however slow this machine is. */
async function quiet() {
  for (let still = 0; still < 3; still = out ? 0 : still + 1) await tick(1)
}
/** A page just opened at `address`: its script run over this device and network, and what it left once it was done, or after `wait` ms. */
async function opened(address, { local = {}, session = {}, wait = null } = {}) {
  const { pathname, search } = new URL(address, 'https://app.example')
  const storage = (held) => Object.defineProperty({ ...held }, 'getItem', { value: (k) => held[k] ?? null })
  const window = {}
  new Function('location', 'localStorage', 'sessionStorage', 'fetch', 'window', EARLY_READS_SCRIPT)({ pathname, search }, local === null ? null : storage(local), storage(session), globalThis.fetch, window)
  if (wait === null) await quiet()
  else if (wait) await tick(wait)
  globalThis.__early = window.__early
  return window.__early || null
}
/** The same without the wait: what it says of the address, and whether it asks at once. */
const openedAt = (address) => opened(address, { wait: 0 })
/** The network, by whole addresses. `answers(url)` may say what comes back in place of the usual. */
const TRACKER_URI = `at://${MIRA}/app.ethogram.number/run`
function hosts(answers = () => undefined) {
  const asked = []
  globalThis.fetch = async (at) => {
    const url = new URL(String(at))
    asked.push(url.href)
    out++
    await tick(1).finally(() => out--)
    const given = await answers(url)
    if (given) return given
    if (url.pathname.endsWith('resolveHandle')) return json({ did: MIRA })
    if (url.pathname.endsWith('getProfiles')) return json({ profiles: [{ did: MIRA, handle: 'mira.example' }] })
    if (url.pathname.endsWith('getRecord')) return json({ uri: 'at://x/y/z', cid: 'c', value: { tracker: TRACKER_URI } })
    return docAt('old.host')
  }
  return asked
}
const E = encodeURIComponent
const at = {
  who: `https://public.api.bsky.app/xrpc/com.atproto.identity.resolveHandle?handle=mira.example`,
  directory: `https://plc.directory/${E(MIRA)}`,
  face: `https://public.api.bsky.app/xrpc/app.bsky.actor.getProfiles?actors=${E(MIRA)}`,
  record: (collection, rkey) => `https://old.host/xrpc/com.atproto.repo.getRecord?repo=${E(MIRA)}&collection=app.ethogram.${collection}&rkey=${E(rkey)}`,
}

await check('index.html carries the script word for word, before anything a visitor waits for', () => {
  const html = readFileSync(path.join(ROOT, 'index.html'), 'utf8')
  const here = html.indexOf(`<script>${EARLY_READS_SCRIPT}</script>`)
  eq(here > 0 && here < html.indexOf('<!--screen-ahead-->') && here < html.indexOf('</head>') && here < html.indexOf('src="/src/main.jsx"'), true)
  eq(EARLY_READS_SCRIPT.length < 2000 && !EARLY_READS_SCRIPT.includes('</'), true, 'and it is small')
})

await check('a public page’s first reads begin from its address, each after the lookups it needs', async () => {
  const asked = hosts()
  const at3 = [at.directory, at.face]
  for (const [address, page, reads] of [
    [`/profile/${MIRA}`, 'profile', [...at3, at.record('profile', 'self')]],
    [`/profile/${E(MIRA)}/?ref=sam.example`, 'profile', [...at3, at.record('profile', 'self')]],
    ['/profile/mira.example', 'profile', [at.who, ...at3, at.record('profile', 'self')]],
    ['/profile/@mira.example', 'profile', [at.who, ...at3, at.record('profile', 'self')]],
    [`/profile/${MIRA}/app.ethogram.number/run`, 'tracker', [...at3, at.record('number', 'run')]],
    [`/profile/${MIRA}/app.ethogram.challenge/3k`, 'challenge', [at.directory, at.record('challenge', '3k')]],
    [`/challenge/${MIRA}/3k`, 'challenge', [at.directory, at.record('challenge', '3k')]],
    [`/activity/${MIRA}/3e`, 'activity', [...at3, at.record('entry', '3e'), at.record('number', 'run')]],
    [`/profile/${MIRA}/app.ethogram.entry/3e`, 'activity', [...at3, at.record('entry', '3e'), at.record('number', 'run')]],
  ]) {
    asked.length = 0
    const early = await opened(address)
    eq(early?.page, page, address)
    eq([...asked].sort(), [...reads].sort(), address)
    eq(Object.keys(early.got).sort(), [...reads].sort(), `${address}: kept by address`)
  }
  asked.length = 0
  await opened(`/profile/${MIRA}`, { local: { 'tracker-plc-directory-url': 'https://other.directory/', 'tracker-appview-url': 'https://other.view' } })
  eq(asked.slice(0, 2).sort(), [`https://other.directory/${E(MIRA)}`, at.face.replace('public.api.bsky.app', 'other.view')].sort(), 'the hosts this device has chosen')
})

await check('…and at no address the app doesn’t open to a visitor, nor for anything but a record of the app’s own', async () => {
  const asked = hosts()
  const { N } = await load({ N: 'src/app/nav.js' })
  const { TRACKER_COLLECTIONS: C, TRACKER_SUBSTRATES } = await import('../src/services/trackerService.js')
  const ACTORS = [MIRA, 'mira.example', 'edit', 'Edit', '%45dit', '', '%E0%A4%A', 'a%2Fb']
  const ENDS = ['', '/', '/x', '/badges', '/followers', '/app.bsky.feed.post/3k', '/app.ethogram.preferences/self', '/app.ethogram.entryPart/3k', '/app.ethogram.folder/3k', '/app.ethogram.number.x/3k', '/app.ethogram.Number/3k', '/app.ethogram.number/', '/app.ethogram.number/a%2Fb', '/app.ethogram.number//run']
  const kinds = [...new Set(Object.values(C))]
  const addresses = ['/', '/privacy', '/sign-in', '/create-account', '/trackers', '/check-in/evening', '/s', '/space/did:plc:mira/app.ethogram.group/3k/did:plc:mira/app.ethogram.challenge/3c', `//profile/${MIRA}`, '/Challenge/did:plc:mira/3k', '/friends/groups']
  for (const a of ACTORS) {
    for (const end of ENDS) addresses.push(`/profile/${a}${end}`)
    for (const nsid of kinds) for (const end of ['', '/history', '/log', '/edit', '/edit/goal', '/x']) addresses.push(`/profile/${a}/${nsid}/3k${end}`)
    for (const first of ['challenge', 'activity']) for (const end of ['', '/', '/3k', '/3k/', '/3k/x', '//3k']) addresses.push(`/${first}/${a}${end}`)
  }
  const all = [...TRACKER_SUBSTRATES.map((s) => C[s]), C.challenge, C.entry, C.profile]
  const begun = {}
  for (const address of addresses) {
    asked.length = 0
    const page = (await openedAt(address))?.page || null
    if (page) {
      begun[page] = (begun[page] || 0) + 1
      await quiet()
    }
    if (page && page !== N.publicPageOf(address)) throw new Error(`${address}: read as ${page}, opens as ${N.publicPageOf(address)}`)
    if (!page && asked.length) throw new Error(`${address}: asked ${asked}`)
    for (const u of asked.map((x) => new URL(x)).filter((u) => u.pathname.endsWith('getRecord'))) if (!all.includes(u.searchParams.get('collection'))) throw new Error(`${address}: asked for ${u.searchParams.get('collection')}`)
  }
  eq(Object.keys(begun).sort(), ['activity', 'challenge', 'profile', 'tracker'], `${addresses.length} addresses`)
  for (const nsid of TRACKER_SUBSTRATES.map((s) => C[s])) eq((await openedAt(`/profile/${MIRA}/${nsid}/3k`))?.page, 'tracker', nsid)
  // What an entry names is a record of the app's own as well, in public.
  for (const tracker of ['at:space/did:plc:mira/app.ethogram.personal/self/did:plc:mira/app.ethogram.number/run', `at://${MIRA}/app.bsky.feed.post/3k`, 'at://x', undefined, 7]) {
    const only = hosts((url) => (url.searchParams.get('collection') === C.entry ? json({ value: { tracker } }) : undefined))
    await opened(`/activity/${MIRA}/3e`)
    eq(only.filter((u) => u.includes('getRecord')).length, 1, String(tracker))
  }
})

await check('nothing for a device with an account, one being deleted, or a sign-in coming back', async () => {
  const asked = hosts()
  const key = (file, name) => new RegExp(`const ${name} = '([^']+)'`).exec(readFileSync(path.join(ROOT, file), 'utf8'))[1]
  const CLIENT = 'oauth-client-backend.js'
  const FLAGS = 'src/state/deletionStore.js'
  const address = `/profile/${MIRA}`
  for (const k of [key(CLIENT, 'ACTIVE_DID_KEY'), `${key(CLIENT, 'SESSION_PREFIX')}${ME}`, `${key(CLIENT, 'PROFILE_PREFIX')}${ME}`, key('src/hooks/useAuth.js', 'SESSION_HINT'), key('src/utils/accounts.js', 'ACCOUNTS_KEY'), `${key(FLAGS, 'FLAG_PREFIX')}${ME}`, key(FLAGS, 'NOTE_KEY'), 'tracker-backend-signin']) eq(await opened(address, { local: { 'ui-theme': 'dark', [k]: '1' } }), null, k)
  for (const k of [key(FLAGS, 'ERASED_KEY'), 'tracker-backend-signin']) eq(await opened(address, { session: { [k]: '1' } }), null, `${k}, for the session`)
  for (const q of ['?session=s&did=did:plc:me&signin=n', '?signin=n', '?ref=a&error=access_denied']) eq(await opened(address + q), null, q)
  eq(await opened(address, { local: null }), null, 'where storage is refused')
  eq(asked, [], 'asked')
  eq((await opened(address, { local: { 'ui-theme': 'dark', 'tracker-pending-ref': 'sam.example', 'tracker-keyboard-shortcuts': '1' }, session: { 'tracker-update-reveal': '{}' } }))?.page, 'profile', 'a visitor’s own settings are no account')
})

const PAGE = { R: 'src/utils/didResolver.js', B: 'src/services/bskyService.js' }

await check('the page’s own reads take every one of them, and ask nothing twice', async () => {
  device()
  const asked = hosts()
  const C = { entry: 'app.ethogram.entry', number: 'app.ethogram.number' }
  await opened('/activity/mira.example/3e')
  const begun = [...asked]
  eq(begun.length, 5)
  const { R, B } = await load(PAGE)
  const did = await R.resolveHandleToDid('mira.example')
  const [entry, faces] = await Promise.all([R.getRecordFromPds(did, C.entry, '3e'), B.getProfiles([did])])
  eq([entry.value, entry.did, faces.get(MIRA).handle], [{ tracker: TRACKER_URI }, MIRA, 'mira.example'])
  await R.getRecordFromPds(MIRA, C.number, 'run')
  eq(asked, begun, 'the page asked')
  eq(Object.keys(globalThis.__early.got), [], 'none is left')
  await R.getRecordFromPds(MIRA, C.entry, '3e')
  eq(asked.slice(begun.length), [at.record('entry', '3e')], 'a second look is at the network')
})

await check('a page that is here before the script is done goes on from where it was, and nothing is asked twice', async () => {
  for (const wait of [0, 2, 4, 6, 8, 10, 12, 14]) {
    device()
    const { R, B } = await load(PAGE)
    const asked = hosts()
    await opened('/activity/mira.example/3e', { wait })
    const did = await R.resolveHandleToDid('mira.example')
    const [entry] = await Promise.all([R.getRecordFromPds(did, 'app.ethogram.entry', '3e'), B.getProfiles([did])])
    eq((await R.getRecordFromPds(MIRA, 'app.ethogram.number', 'run')).did, entry.did, `${wait} ms`)
    await quiet()
    eq([...asked].sort(), [at.who, at.directory, at.face, at.record('entry', '3e'), at.record('number', 'run')].sort(), `here after ${wait} ms`)
  }
})

await check('one that was refused or never came is asked for again, and so is each Try again', async () => {
  for (const [what, answer] of [['refused', () => json({ error: 'InternalServerError' }, 502)], ['no record', gone], ['lost', () => Promise.reject(new TypeError('Failed to fetch'))]]) {
    device()
    let down = true
    const asked = hosts((url) => (down && url.pathname.endsWith('getRecord') ? answer() : undefined))
    await opened(`/profile/${MIRA}/app.ethogram.number/run`)
    const { R } = await load(PAGE)
    asked.length = 0
    const e = await thrown(() => R.getRecordFromPds(MIRA, 'app.ethogram.number', 'run'))
    eq([!!e, asked[0]], [true, at.record('number', 'run')], what)
    asked.length = 0
    down = false
    eq((await R.getRecordFromPds(MIRA, 'app.ethogram.number', 'run')).value, { tracker: TRACKER_URI }, `${what}, then back`)
    eq(asked.includes(at.record('number', 'run')), true, `${what}: asked for`)
  }
})

await check('one that broke off, or whose end never comes, is asked for again', async () => {
  for (const [what, ends] of Object.entries({ 'broke off': (c) => c.error(new TypeError('network error')), 'never ends': () => {} })) {
    device()
    let first = true
    const asked = hosts((url) => {
      if (!first || !url.pathname.endsWith('getRecord')) return undefined
      first = false
      return new Response(new ReadableStream({ start: (c) => (c.enqueue(new TextEncoder().encode('{"uri":"at://x')), setTimeout(ends, 1, c)) }))
    })
    await opened(`/profile/${MIRA}/app.ethogram.number/run`)
    await tick(5)
    const { R } = await load(PAGE)
    late = 2950
    eq((await R.getRecordFromPds(MIRA, 'app.ethogram.number', 'run')).value, { tracker: TRACKER_URI }, what)
    late = 0
    eq(asked.filter((u) => u.includes('getRecord')).length, 2, what)
  }
})

await check('one still out after a while is asked for beside it, and an old one is left', async () => {
  device()
  const { E: early } = await load({ E: 'src/utils/earlyFetch.js' })
  const asked = []
  globalThis.fetch = async (u) => {
    asked.push(u)
    return 'the page’s own'
  }
  const begun = (age, answer) => (globalThis.__early = { got: { u: { at: Date.now() - age, answer } } })
  begun(early.SLOW_MS, new Promise(() => {}))
  eq([await early.earlyFetch('u'), asked.length], ['the page’s own', 1], 'stuck')
  begun(early.SLOW_MS - 30, tick(10).then(() => 'early'))
  eq([await (await early.earlyFetch('u')).text(), asked.length], ['early', 1], 'nearly here')
  await tick(40)
  eq(asked.length, 1, 'and nothing is asked after it')
  begun(early.SLOW_MS, tick(1).then(() => 'early'))
  globalThis.fetch = () => new Promise(() => {})
  eq(await (await early.earlyFetch('u')).text(), 'early', 'whichever is first')
  globalThis.fetch = async () => 'the page’s own'
  for (const age of [early.LIFE_MS + 1, -5000]) {
    begun(age, Promise.resolve('early'))
    eq([await early.earlyFetch('u'), Object.keys(globalThis.__early.got)], ['the page’s own', []], `${age} ms old`)
  }
  delete globalThis.__early
  eq(await early.earlyFetch('u'), 'the page’s own', 'and where none was begun')
})

await check('your own record, and a sign-in’s lookup, are never an early one', async () => {
  device()
  const asked = hosts()
  await opened(`/profile/${MIRA}`)
  const { R, P } = await load({ ...PAGE, P: 'src/utils/plcDirectoryService.js' })
  asked.length = 0
  await P.fetchFromPlcDirectory(MIRA, { signal: new AbortController().signal })
  await R.getRecordFromPds(MIRA, 'app.ethogram.profile', 'self', { own: true })
  eq(asked.filter((u) => u.includes('getRecord')), [at.record('profile', 'self')])
  eq(asked.filter((u) => u === at.directory).length, 1)
})

/* ---------------------------------------------------------------- result */

Date.now = realNow
console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
