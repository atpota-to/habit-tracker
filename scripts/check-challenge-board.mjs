/**
 * The public challenge board against the app (D-57, D-67, sql/039): the
 * `trackerapp_challenge_leaderboard` view scores every kind of challenge the
 * app can start, and says what this device works out for the same people
 * (src/utils/challenge.js#challengeProgressFor over src/utils/goals.js and
 * src/utils/challengeStreaks.js). Every
 * migration is run in order, the rows are made by the consumer's own mapping,
 * and each person's figure is read from the view as the app reads it
 * (src/utils/groups.js#boardMeasure, boardFigure). The app's key reads it
 * through sql/038's trackerapp_challenge_standings (D-66), which the last
 * check reads as that key does. What everyone in one has added up (D-81 §14) is
 * sql/043's, held to the sum of the same figures.
 *
 * The SQL runs in PGlite, which isn't in package.json: without it this says so
 * and checks nothing else. To run it:
 *
 *   npm i --no-save --no-package-lock @electric-sql/pglite
 */
import { existsSync, readFileSync, readdirSync } from 'node:fs'
import { createRequire } from 'node:module'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { challengeProgressFor, dayTrackers } from '../src/utils/challenge.js'
import { deriveGoalStatus } from '../src/utils/goals.js'
import { boardFigure, boardMeasure, boardSays, boardSelfValue, hasShared, newerBoard } from '../src/utils/groups.js'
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
const WINDOW = { startDate: '2026-10-01T12:00:00.000Z', endDate: '2026-10-31T12:00:00.000Z' }
const day = (n) => `2026-10-${String(n).padStart(2, '0')}`

const distance = { key: 'distance', label: 'Distance', type: 'number', unit: 'm', scale: 3, dimension: 'distance' }
const moving = { key: 'moving', label: 'Moving time', type: 'duration', unit: 's', scale: 0 }
const run = { inputMethod: 'form', entryMode: 'workout', sport: 'run', fields: [distance, moving] }
const runRow = (d, km, s) => ({ date: d, fields: [{ key: 'distance', value: Math.round(km * 1e6) }, ...(s ? [{ key: 'moving', value: s }] : [])] })
const value = (d, v) => ({ date: d, value: v })
const yes = (d) => value(d, 1)
const no = (d) => value(d, 0)
const session = (d, s) => ({ date: d, value: s, startedAt: `${d}T08:00:00.000Z`, endedAt: `${d}T09:00:00.000Z` })
const step = (id, done, extra) => ({ id, title: id, done, ...extra })

// Each: the challenge, the tracker everyone counts with, and what each person
// logged (the last day is before the challenge, so it never counts). `figures`:
// what those won on days come to, worked out by hand.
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
    // Ana: four days with a miss and a No between them, two in a row at best.
    // Bo: nothing but a No. Cy: three in a row, one of them logged twice.
    name: 'Longest streak, a yes or no',
    substrate: 'number',
    template: { inputMethod: 'toggle', scale: 0 },
    goal: { type: 'streak', cadence: { frequency: 'daily', timesPerPeriod: 1 } },
    logs: [
      [yes(before), ...[1, 2].map((d) => yes(day(d))), no(day(3)), yes(day(4)), yes(day(6))],
      [no(day(2))],
      [yes(day(9)), yes(day(10)), yes(day(10)), yes(day(11))],
    ],
    figures: [2, 0, 3],
  },
  {
    name: 'Most days done, as a count of them',
    substrate: 'number',
    template: { inputMethod: 'toggle', scale: 0 },
    goal: { type: 'streak', cadence: { frequency: 'daily' } },
    winBy: 'periods',
    logs: [[yes(day(1)), yes(day(3)), no(day(4)), yes(day(5))], [no(day(2))], []],
    figures: [3, 0, null],
  },
  {
    // October's weeks start on the 5th, 12th, 19th and 26th; the 1st to the 4th
    // is the end of one. Ana makes the first, the second and the fourth; Bo
    // has two days in each; Cy makes the third, with a day logged twice.
    name: 'Most 3-day weeks',
    substrate: 'number',
    template: { inputMethod: 'toggle', scale: 0 },
    goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } },
    winBy: 'periods',
    logs: [
      [1, 2, 4, 5, 7, 11, 12, 13, 19, 20, 25].map((d) => yes(day(d))),
      [1, 4, 5, 11, 12, 18].map((d) => yes(day(d))),
      [yes(day(12)), yes(day(12)), yes(day(13)), no(day(14)), yes(day(18))],
    ],
    figures: [3, 0, 1],
  },
  {
    name: 'Longest run of 3-day weeks',
    substrate: 'number',
    template: { inputMethod: 'toggle', scale: 0 },
    goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } },
    winBy: 'run',
    logs: [[1, 2, 4, 5, 7, 11, 12, 13, 19, 20, 25].map((d) => yes(day(d))), [1, 2, 3, 12, 13, 14, 26, 27, 28].map((d) => yes(day(d))), []],
    figures: [2, 1, null],
  },
  {
    // Over a year's end: a run of months goes on through it.
    name: 'Longest run of months',
    substrate: 'number',
    template: { inputMethod: 'value', unit: 'pages', scale: 1 },
    goal: { type: 'streak', cadence: { frequency: 'monthly', timesPerPeriod: 2 } },
    window: { startDate: '2026-10-01T12:00:00.000Z', endDate: '2027-02-28T12:00:00.000Z' },
    logs: [
      ['2026-11-02', '2026-11-30', '2026-12-01', '2026-12-31', '2027-01-01', '2027-01-31', '2027-02-01'].map((d) => value(d, 120)),
      ['2026-10-31', '2026-11-01', '2026-12-01', '2026-12-02'].map((d) => value(d, 50)),
      [],
    ],
    figures: [3, 1, null],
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
    name: 'Longest streak, a run a day',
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
    const v = { name: c.name, substrate: c.substrate, template: c.template, ...(c.goal ? { goal: c.goal } : {}), ...(c.winBy ? { winBy: c.winBy } : {}), ...(c.window || WINDOW) }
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
  const reads = Object.fromEntries(CASES.map((c) => [c.name, boardMeasure(c)]))
  eq(reads, {
    'Most km, a number': 'total',
    'Longest streak, a yes or no': 'run',
    'Most days done, as a count of them': 'periods',
    'Most 3-day weeks': 'periods',
    'Longest run of 3-day weeks': 'run',
    'Longest run of months': 'run',
    'Highest average, a rating': 'mean',
    'Most time': 'total',
    'Most entries, notes': 'total',
    'Most runs': 'total',
    'Reach 100 km, a workout’s distance': 'total',
    'Most time, a workout’s moving time': 'total',
    'Longest streak, a run a day': 'run',
    'Most steps done, a project': 'total',
  })
  const older = CASES.filter((c) => !newerBoard(c)).map((c) => c.name)
  eq(older, ['Most km, a number', 'Most time', 'Most entries, notes'], 'what the view scored before 036, and scores the same')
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
        const mine = boardSelfValue(c.v, p.status)
        const logged = c.steps || p.entries.some((e) => e.value.date >= day(1))
        if (c.figures && logged) eq(mine, c.figures[c.people.indexOf(p)], `${p.did}, worked out by hand`)
        if (!logged) eq(row, undefined, `${p.did} logged nothing in the window`)
        else eq(boardFigure(row, c.v), mine, p.did)
      }
      const scores = got.map((r) => Number(r.score))
      eq(scores, [...scores].sort((a, b) => b - a), 'best first')
      eq(boardSays(got, c.v), true, 'it says what it is won by')
    })
  }

  // sql/043: what everyone has added up (D-81 §14), asked as the app asks it.
  const together = async (uris) => {
    await db.exec('GRANT USAGE ON SCHEMA trackerapp TO anon; SET ROLE anon')
    try {
      const { rows: got } = await db.query('SELECT challenge_uri, total FROM trackerapp.trackerapp_challenge_together($1)', [uris])
      return new Map(got.map((r) => [r.challenge_uri, r.total]))
    } finally {
      await db.exec('RESET ROLE')
    }
  }
  await check('everyone’s figures add up to what the index says they come to, wherever they add up', async () => {
    const got = await together(cases.map((c) => c.uri))
    for (const c of cases) {
      const adds = boardMeasure(c.v) === 'total' && c.substrate !== 'project'
      if (!adds) {
        eq(got.has(c.uri), false, `${c.name}: an average, a run or a project’s steps`)
        continue
      }
      const sum = c.people.reduce((n, p) => n + (boardSelfValue(c.v, p.status) || 0), 0)
      eq(Math.round(boardFigure({ total: got.get(c.uri) }, c.v) * 1e6), Math.round(sum * 1e6), c.name)
      const { targetValue, ...most } = c.goal
      eq(hasShared({ ...c.v, goal: most, sharedTarget: 1 }), true, `${c.name}: the app offers one`)
    }
  })

  await check('it says nothing of a hidden challenge, or of a stopped account, or of one with no logs', async () => {
    const c = cases.find((x) => x.name === 'Most km, a number')
    const whole = Number((await together([c.uri])).get(c.uri))
    const act = (action, type, did, uri) => db.query("INSERT INTO trackerapp.trackerapp_moderation_actions (action, subject_type, subject_did, subject_uri, actor_did) VALUES ($1, $2, $3, $4, 'did:plc:moderator')", [action, type, did, uri])
    const lift = () => db.exec("DELETE FROM trackerapp.trackerapp_moderation_actions WHERE actor_did = 'did:plc:moderator'")
    await act('stop', 'account', PEOPLE[1], null)
    eq(Number((await together([c.uri])).get(c.uri)), whole - 31, 'Bo’s 3.1 km are out of it')
    await lift()
    await act('hide', 'challenge', OWNER, c.uri)
    eq((await together([c.uri])).size, 0, 'hidden')
    await lift()
    eq(Number((await together([c.uri])).get(c.uri)), whole, 'and back')
    eq([(await together([`at://${OWNER}/${NS}challenge/none`])).size, (await together([])).size], [0, 0])
    eq((await together([...Array.from({ length: 100 }, (_, i) => `at://x/y/${i}`), c.uri])).size, 0, 'a hundred at once at most')
  })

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

  await check('a yes or no won on days counts any tracker: a run in metres, a clock, a form’s rows (D-67)', async () => {
    const c = cases.find((x) => x.name === 'Longest streak, a yes or no')
    const others = [
      ['did:plc:runner', 'number', { inputMethod: 'value', unit: 'm', scale: 3, dimension: 'distance' }, [1, 2, 3, 5].map((d) => value(day(d), 5200000)), 3],
      ['did:plc:reader', 'time', { inputMethod: 'clock' }, [session(day(6), 1200), session(day(6), 600), session(day(7), 900)], 2],
      ['did:plc:lifter', 'dataset', run, [runRow(day(8), 5), runRow(day(9), 6), runRow(day(11), 4)], 2],
    ]
    for (const [did, coll, record, entries] of others) {
      const tracker = `at://${did}/${NS}${coll}/t`
      await insert({ did, coll, rkey: 't', record: { name: 'Mine', visibility: 'public', ...record } })
      await insert({ did, coll: 'challengeParticipant', rkey: 'p', record: { challenge: c.uri, tracker, trackerKind: coll } })
      for (const [n, e] of entries.entries()) await insert({ did, coll: 'entry', rkey: `e${n}`, record: { tracker, trackerKind: coll, ...e } })
    }
    await refresh()
    const got = await board(c.uri)
    for (const [did, coll, record, entries, figure] of others) {
      const held = { uri: `at://${did}/${NS}${coll}/t`, substrate: coll, value: { name: 'Mine', visibility: 'public', ...record } }
      eq(dayTrackers({ uri: c.uri, value: c.v }, [held], () => null), [held], `${coll}: the app offers it`)
      eq(challengeProgressFor(c.v, held, entries.map((e) => ({ value: e })), { substrateOf, deriveGoalStatus }).current, figure, `${coll}: what the app makes of it`)
      eq(boardFigure(got.find((r) => r.participant_did === did), c.v), figure, `${coll}: and the board`)
    }
  })

  await check('a streak whose cadence says anything at all is still scored as the app scores it', async () => {
    const odd = [
      { frequency: 'fortnightly', timesPerPeriod: 9 },
      { frequency: 'weekly', timesPerPeriod: '3' },
      { frequency: 'weekly', timesPerPeriod: 40 },
      { frequency: 'weekly', timesPerPeriod: -2 },
      { frequency: 'yearly', timesPerPeriod: 5 },
      'daily',
      undefined,
    ]
    const logs = [5, 6, 7, 8, 9, 10, 11, 12, 13].map((d) => yes(day(d)))
    const expected = []
    for (const [i, cadence] of odd.entries()) {
      const v = { name: 'Odd', substrate: 'number', template: { inputMethod: 'toggle' }, goal: { type: 'streak', cadence }, ...WINDOW }
      const did = 'did:plc:ana'
      const tracker = `at://${did}/${NS}number/odd${i}`
      await insert({ did: OWNER, coll: 'challenge', rkey: `odd${i}`, record: { ...v, createdAt: `${before}T09:00:00.000Z` } })
      await insert({ did, coll: 'number', rkey: `odd${i}`, record: { name: 'Odd', inputMethod: 'toggle' } })
      await insert({ did, coll: 'challengeParticipant', rkey: `odd${i}`, record: { challenge: `at://${OWNER}/${NS}challenge/odd${i}`, tracker, trackerKind: 'number' } })
      for (const [n, e] of logs.entries()) await insert({ did, coll: 'entry', rkey: `odd${i}-${n}`, record: { tracker, trackerKind: 'number', ...e } })
      expected.push(challengeProgressFor(v, { uri: tracker, substrate: 'number', value: { inputMethod: 'toggle' } }, logs.map((e) => ({ value: e })), { substrateOf, deriveGoalStatus }).current)
    }
    await refresh()
    const got = []
    for (const i of odd.keys()) got.push(Number((await board(`at://${OWNER}/${NS}challenge/odd${i}`))[0]?.score))
    eq(got, expected)
    eq(expected, [9, 2, 1, 2, 1, 9, 9], 'worked out by hand')
  })

  const again = (f) => db.exec(readFileSync(SQL + files.find((x) => x.startsWith(f)), 'utf8'))
  const one = async (sql) => (await db.query(sql)).rows[0]
  const count = async () => (await one('SELECT COUNT(*)::int AS n FROM trackerapp.trackerapp_challenge_leaderboard')).n
  const overBoard = async () => (await one("SELECT pg_get_viewdef(to_regclass('trackerapp.trackerapp_challenge_standings')) AS d")).d
  const streaks = async () => (await one("SELECT COUNT(*)::int AS n FROM trackerapp.trackerapp_challenge_leaderboard WHERE measure IN ('run', 'periods')")).n
  // What the app's key gets by asking, null where it is refused.
  const asApp = async (sql) => {
    await db.exec('GRANT USAGE ON SCHEMA trackerapp TO anon; SET ROLE anon')
    try {
      return await one(sql)
    } catch {
      return null
    } finally {
      await db.exec('RESET ROLE')
    }
  }
  const BOARD = 'SELECT COUNT(*)::int AS n FROM trackerapp.trackerapp_challenge_leaderboard'
  const VIEW = 'SELECT COUNT(*)::int AS n, COUNT(measure)::int AS measured FROM trackerapp.trackerapp_challenge_standings'

  await check('039 over 038 puts its view back word for word, still hides what it hid, and leaves the board closed', async () => {
    const [n, was, won] = [await count(), await overBoard(), await streaks()]
    eq(won > 0, true, 'boards won on days are in it')
    const c = cases.find((x) => x.name === 'Longest streak, a yes or no')
    await db.exec(`INSERT INTO trackerapp.trackerapp_moderation_actions (action, subject_type, subject_did, subject_uri, actor_did)
      VALUES ('hide', 'challenge', '${OWNER}', '${c.uri}', 'did:plc:moderator')`)
    const hidden = (await board(c.uri)).length
    eq(hidden > 0, true, 'the hidden challenge has people on its board')
    await again('039_')
    eq([await count(), await overBoard(), await streaks()], [n, was, won])
    eq(await asApp(VIEW), { n: n - hidden, measured: n - hidden }, 'the view, less the hidden challenge')
    eq(await asApp(BOARD), null, 'the board by its own name')
    await db.exec("DELETE FROM trackerapp.trackerapp_moderation_actions WHERE actor_did = 'did:plc:moderator'")
    eq(await asApp(VIEW), { n, measured: n }, 'and lifted again')
  })

  await check('039 without 038 leaves the board open, as 036 did, and 038 closes it when its turn comes', async () => {
    const [n, was, won] = [await count(), await overBoard(), await streaks()]
    await db.exec('DROP VIEW trackerapp.trackerapp_challenge_standings')
    await again('039_')
    eq([await overBoard(), await asApp(BOARD)], [null, { n }])
    await again('038_')
    eq([await asApp(BOARD), await asApp(VIEW), await overBoard(), await streaks()], [null, { n, measured: n }, was, won])
  })

  await check('036 run again takes the steps its header says, and 039 after it', async () => {
    const [n, won] = [await count(), await streaks()]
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
    eq([refused, await count()], [true, n], '036 over 038, with the view standing')
    await db.exec('DROP VIEW trackerapp.trackerapp_challenge_standings')
    await again('036_')
    await again('038_')
    eq(await streaks(), 0, '036 knows nothing of a streak’s run')
    await again('039_')
    eq([await streaks(), await asApp(VIEW), await asApp(BOARD)], [won, { n, measured: n }, null])
  })
}

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
