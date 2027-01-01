/**
 * The public challenge board against the app (D-57, sql/036): the
 * `trackerapp_challenge_leaderboard` view scores every kind of challenge the
 * app can start, and says what this device works out for the same people
 * (src/utils/challenge.js#challengeProgressFor over src/utils/goals.js). Every
 * migration is run in order, the rows are made by the consumer's own mapping,
 * and each person's figure is read from the view as the app reads it
 * (src/utils/groups.js#boardMeasure, boardFigure). The app's key reads it
 * through sql/038's trackerapp_challenge_standings (D-59), which the last
 * check reads as that key does.
 *
 * The SQL runs in PGlite, which isn't in package.json: without it this says so
 * and checks nothing else. To run it:
 *
 *   npm i --no-save --no-package-lock @electric-sql/pglite
 */
import { existsSync, readFileSync, readdirSync } from 'node:fs'
import { createRequire } from 'node:module'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { challengeProgressFor } from '../src/utils/challenge.js'
import { deriveGoalStatus } from '../src/utils/goals.js'
import { boardFigure, boardMeasure, boardSelfValue, newerBoard } from '../src/utils/groups.js'
import { substrateOf } from '../src/constants/kinds.js'

let passed = 0
let failed = 0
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
const eq = (a, b, msg = '') => {
  if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error(`${msg ? `${msg}: ` : ''}expected ${JSON.stringify(b)}, got ${JSON.stringify(a)}`)
}

async function findPGlite() {
  const froms = [import.meta.url, ...(process.env.PGLITE_FROM ? [pathToFileURL(`${process.env.PGLITE_FROM}/x.js`).href] : [])]
  for (const from of froms) {
    try {
      const at = createRequire(from).resolve('@electric-sql/pglite')
      if (existsSync(at)) return await import(pathToFileURL(at).href)
    } catch {
      /* not there */
    }
  }
  return null
}

const NS = 'app.ethogram.'
const OWNER = 'did:plc:owner'
const PEOPLE = ['did:plc:ana', 'did:plc:bo', 'did:plc:cy']
const now = new Date(2026, 9, 18, 9, 0)
const WINDOW = { startDate: '2026-10-01T12:00:00.000Z', endDate: '2026-10-31T12:00:00.000Z' }
const day = (n) => `2026-10-${String(n).padStart(2, '0')}`

const distance = { key: 'distance', label: 'Distance', type: 'number', unit: 'm', scale: 3, dimension: 'distance' }
const moving = { key: 'moving', label: 'Moving time', type: 'duration', unit: 's', scale: 0 }
const run = { inputMethod: 'form', entryMode: 'workout', sport: 'run', fields: [distance, moving] }
const runRow = (d, km, s) => ({ date: d, fields: [{ key: 'distance', value: Math.round(km * 1e6) }, ...(s ? [{ key: 'moving', value: s }] : [])] })
const value = (d, v) => ({ date: d, value: v })
const session = (d, s) => ({ date: d, value: s, startedAt: `${d}T08:00:00.000Z`, endedAt: `${d}T09:00:00.000Z` })
const step = (id, done, extra) => ({ id, title: id, done, ...extra })

// Each: the challenge, the tracker everyone counts with, and what each person
// logged (the last day is before the challenge, so it never counts).
const before = '2026-09-30'
const CASES = [
  {
    name: 'Most km, a number',
    substrate: 'number',
    template: { inputMethod: 'value', unit: 'km', scale: 1 },
    goal: { type: 'reach', aggregation: 'sum', direction: 'increase' },
    logs: [[value(day(1), 52), value(day(3), 104), value(before, 900)], [value(day(2), 31)], []],
  },
  {
    name: 'Every day, a yes or no',
    substrate: 'number',
    template: { inputMethod: 'toggle', scale: 0 },
    goal: { type: 'streak', cadence: { frequency: 'daily', timesPerPeriod: 1 } },
    logs: [[1, 2, 3, 4].map((d) => value(day(d), 1)), [value(day(2), 1)], []],
  },
  {
    name: 'Highest average, a rating',
    substrate: 'number',
    template: { inputMethod: 'rating', scale: 0, rating: { min: 1, max: 5 } },
    goal: { type: 'reach', aggregation: 'mean', direction: 'increase' },
    logs: [[value(day(1), 4), value(day(2), 5), value(before, 1)], [value(day(2), 3), value(day(3), 4), value(day(4), 4)], [value(day(9), 2)]],
  },
  {
    name: 'Most time',
    substrate: 'time',
    template: { inputMethod: 'clock' },
    goal: { type: 'reach', aggregation: 'sum', direction: 'increase' },
    logs: [[session(day(1), 3600), session(day(1), 1200)], [session(day(4), 5000)], []],
  },
  {
    name: 'Most entries, notes',
    substrate: 'list',
    template: { inputMethod: 'note' },
    goal: { type: 'reach', basis: 'count', aggregation: 'sum', direction: 'increase' },
    logs: [[value(day(1), 1), value(day(1), 1), value(day(5), 1)], [value(day(6), 1)], []],
  },
  {
    name: 'Most runs',
    substrate: 'dataset',
    template: run,
    goal: { type: 'reach', basis: 'count', aggregation: 'sum', direction: 'increase' },
    logs: [[runRow(day(1), 5.2), runRow(day(1), 3), runRow(before, 10)], [runRow(day(8), 21.1)], []],
  },
  {
    name: 'Reach 100 km, a workout’s distance',
    substrate: 'dataset',
    template: run,
    goal: { type: 'reach', basis: 'field', key: 'distance', aggregation: 'sum', direction: 'increase', targetValue: 100000000 },
    logs: [[runRow(day(1), 5.25, 1500), runRow(day(3), 10), runRow(before, 42)], [runRow(day(8), 21.1, 6000), { date: day(9), fields: [{ key: 'moving', value: 60 }] }], []],
  },
  {
    name: 'Most time, a workout’s moving time',
    substrate: 'dataset',
    template: run,
    goal: { type: 'reach', basis: 'field', key: 'moving', aggregation: 'sum', direction: 'increase' },
    logs: [[runRow(day(1), 5.25, 1500), runRow(day(3), 10, 3000)], [runRow(day(8), 21.1, 6000)], []],
  },
  {
    name: 'A run every day',
    substrate: 'dataset',
    template: run,
    goal: { type: 'streak', cadence: { frequency: 'daily', timesPerPeriod: 1 } },
    logs: [[runRow(day(1), 5), runRow(day(1), 4), runRow(day(2), 5)], [runRow(day(8), 21.1)], []],
  },
  {
    name: 'Most steps done, a project',
    substrate: 'project',
    template: { milestones: [step('a'), step('b'), step('c')] },
    goal: undefined,
    steps: [[step('a', true), step('b', true), step('c', false)], [step('a', true, { trackerUri: 'at://x/y/z' }), step('b', true), step('c')], [step('a'), step('b'), step('c')]],
  },
]

function build() {
  const rows = []
  const put = (did, coll, rkey, record) => {
    rows.push({ did, coll, rkey, record: { $type: NS + coll, createdAt: '2026-09-29T09:00:00.000Z', ...record } })
    return `at://${did}/${NS}${coll}/${rkey}`
  }
  const cases = CASES.map((c, i) => {
    const v = { name: c.name, substrate: c.substrate, template: c.template, ...(c.goal ? { goal: c.goal } : {}), ...WINDOW }
    const uri = put(OWNER, 'challenge', `c${i}`, v)
    const people = PEOPLE.map((did, p) => {
      const record = { name: c.name, visibility: 'public', ...c.template, ...(c.steps ? { milestones: c.steps[p] } : {}) }
      const tracker = put(did, c.substrate, `t${i}`, record)
      put(did, 'challengeParticipant', `p${i}`, { challenge: uri, tracker, trackerKind: c.substrate })
      const entries = (c.logs?.[p] || []).map((e, n) => {
        put(did, 'entry', `e${i}-${n}`, { tracker, trackerKind: c.substrate, ...e })
        return { rkey: `e${i}-${n}`, value: e }
      })
      const held = { uri: tracker, substrate: c.substrate, value: record }
      return { did, entries, status: challengeProgressFor(v, held, entries, { substrateOf, deriveGoalStatus }) }
    })
    return { ...c, uri, v, people }
  })
  return { rows, cases }
}

await check('the app reads the board of every kind it can start', () => {
  const reads = Object.fromEntries(CASES.map((c) => [c.name, boardMeasure({ substrate: c.substrate, template: c.template, goal: c.goal })]))
  eq(reads, {
    'Most km, a number': 'total',
    'Every day, a yes or no': 'days',
    'Highest average, a rating': 'mean',
    'Most time': 'total',
    'Most entries, notes': 'total',
    'Most runs': 'total',
    'Reach 100 km, a workout’s distance': 'total',
    'Most time, a workout’s moving time': 'total',
    'A run every day': 'days',
    'Most steps done, a project': 'total',
  })
  const older = CASES.filter((c) => !newerBoard({ substrate: c.substrate, template: c.template, goal: c.goal })).map((c) => c.name)
  eq(older, ['Most km, a number', 'Every day, a yes or no', 'Most time', 'Most entries, notes'], 'what the view scored before 036')
})

const lib = await findPGlite()
if (!lib) console.log('skip  the board’s figures are this device’s  (PGlite isn’t installed: npm i --no-save --no-package-lock @electric-sql/pglite)')
else {
  const { COLLECTIONS } = await import('../jetstream-consumer/src/collections.js')
  const { buildRow } = await import('../jetstream-consumer/src/mapper.js')
  const SQL = fileURLToPath(new URL('../sql/', import.meta.url))
  const files = readdirSync(SQL).filter((x) => /^\d{3}_.*\.sql$/.test(x)).sort()
  const db = new lib.PGlite()
  await db.exec('CREATE ROLE anon NOLOGIN; CREATE ROLE authenticated NOLOGIN; CREATE ROLE service_role NOLOGIN BYPASSRLS; CREATE SCHEMA trackerapp;')
  for (const f of files) await db.exec(readFileSync(SQL + f, 'utf8'))
  const defs = Object.fromEntries(Object.values(COLLECTIONS).map((d) => [d.nsid, d]))
  const insert = async (r) => {
    const { table, row } = buildRow(defs[NS + r.coll], { did: r.did, commit: { rkey: r.rkey, record: JSON.parse(JSON.stringify(r.record)), cid: 'c' } }, 'someone.example')
    const cols = Object.keys(row).join(', ')
    await db.query(`INSERT INTO trackerapp.${table} (${cols}) SELECT ${cols} FROM jsonb_populate_recordset(NULL::trackerapp.${table}, $1::jsonb)`, [JSON.stringify([row])])
  }
  const { rows, cases } = build()
  for (const r of rows) await insert(r)
  const refresh = () => db.exec('SELECT trackerapp.trackerapp_refresh_leaderboard()')
  const board = async (uri) => (await db.query('SELECT participant_did, total, days_logged, rank_by, score, measure FROM trackerapp.trackerapp_challenge_leaderboard WHERE challenge_uri = $1 ORDER BY score DESC NULLS LAST, participant_did', [uri])).rows
  await refresh()

  for (const c of cases) {
    await check(`${c.name}: everyone’s figure on the board is what the app works out`, async () => {
      const got = await board(c.uri)
      for (const p of c.people) {
        const row = got.find((r) => r.participant_did === p.did)
        const mine = boardSelfValue(c.v, { status: p.status, entries: p.entries, now })
        const logged = c.steps || p.entries.some((e) => e.value.date >= day(1))
        if (!logged) eq(row, undefined, `${p.did} logged nothing in the window`)
        else eq(boardFigure(row, c.v), mine, p.did)
      }
      const scores = got.map((r) => Number(r.score))
      eq(scores, [...scores].sort((a, b) => b - a), 'best first')
    })
  }

  await check('a column that means something else, or went private, adds nothing', async () => {
    const c = cases.find((x) => x.name.startsWith('Reach 100 km'))
    const other = { key: 'distance', label: 'Distance', type: 'number', unit: 'km', scale: 1 }
    for (const [did, field] of [['did:plc:miles', other], ['did:plc:shy', { ...distance, visibility: 'private' }], ['did:plc:quiet', { ...distance, visibility: 'unlisted' }]]) {
      const tracker = `at://${did}/${NS}dataset/t`
      await insert({ did, coll: 'dataset', rkey: 't', record: { name: 'Run', ...run, fields: [field] } })
      await insert({ did, coll: 'challengeParticipant', rkey: 'p', record: { challenge: c.uri, tracker, trackerKind: 'dataset' } })
      await insert({ did, coll: 'entry', rkey: 'e', record: { tracker, trackerKind: 'dataset', ...runRow(day(2), 7) } })
    }
    await refresh()
    const dids = (await board(c.uri)).map((r) => r.participant_did)
    eq([dids.includes('did:plc:miles'), dids.includes('did:plc:shy'), dids.includes('did:plc:quiet')], [false, false, true])
  })

  await check('a record another app wrote any way it likes never stops the refresh', async () => {
    const c = cases.find((x) => x.name.startsWith('Reach 100 km'))
    const steps = cases.find((x) => x.substrate === 'project')
    const did = 'did:plc:odd'
    const tracker = `at://${did}/${NS}dataset/t`
    await insert({ did, coll: 'dataset', rkey: 't', record: { name: 'Run', ...run } })
    await insert({ did, coll: 'challengeParticipant', rkey: 'p', record: { challenge: c.uri, tracker, trackerKind: 'dataset' } })
    for (const [n, fields] of [{}, 'x', [null, 3, 'y', { key: 'distance' }, { key: 'distance', value: 'far' }], [{ key: 'distance', value: 1000000 }]].entries()) {
      await insert({ did, coll: 'entry', rkey: `e${n}`, record: { tracker, trackerKind: 'dataset', date: day(3), fields } })
    }
    const project = `at://${did}/${NS}project/p`
    await insert({ did, coll: 'project', rkey: 'p', record: { name: 'Odd', milestones: [null, 'a', { done: 'yes' }, { done: true }] } })
    await insert({ did, coll: 'challengeParticipant', rkey: 'q', record: { challenge: steps.uri, tracker: project, trackerKind: 'project' } })
    await refresh()
    eq(Number((await board(c.uri)).find((r) => r.participant_did === did)?.total), 1000000)
    eq(Number((await board(steps.uri)).find((r) => r.participant_did === did)?.total), 1)
  })

  await check('036 can be run again, and anyone may read the board, through the view sql/038 keeps over it', async () => {
    const n = (await db.query('SELECT COUNT(*)::int AS n FROM trackerapp.trackerapp_challenge_leaderboard')).rows[0].n
    const again = (f) => db.exec(readFileSync(SQL + files.find((x) => x.startsWith(f)), 'utf8'))
    // 038's trackerapp_challenge_standings reads the board, so 036's DROP is
    // refused while it stands, and nothing is changed: both files' headers
    // say to drop that view, run 036, then run 038 again.
    let refused = false
    try {
      await again('036_')
    } catch {
      refused = true
      await db.exec('ROLLBACK')
    }
    eq(refused, true, '036 over 038, with the view standing')
    await db.exec('DROP VIEW trackerapp.trackerapp_challenge_standings')
    await again('036_')
    await again('038_')
    await db.exec('GRANT USAGE ON SCHEMA trackerapp TO anon; SET ROLE anon')
    const seen = (await db.query('SELECT COUNT(*)::int AS n, COUNT(measure)::int AS measured FROM trackerapp.trackerapp_challenge_standings')).rows[0]
    eq([seen.n, seen.measured], [n, n], 'the view has every row, and 036’s column')
    // The board itself is the server's alone since 038 (D-59).
    let closed = false
    try {
      await db.query('SELECT 1 FROM trackerapp.trackerapp_challenge_leaderboard LIMIT 1')
    } catch {
      closed = true
    }
    eq(closed, true, 'the board by its own name')
    await db.exec('RESET ROLE')
  })
}

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
