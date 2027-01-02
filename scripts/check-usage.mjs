#!/usr/bin/env node
// How much the app is used, on the admins' page (D-71): the web's side. The
// counting itself, sql/040 run for real, and the endpoint are
// backend/scripts/check-usage.mjs.
//
//   node scripts/check-usage.mjs
//
//   utils/usage.js          what the server's answer reads as, every figure
//                           and word worked by hand: a period before counting
//                           began is never a zero, people are never added up
//   the service             over a fake backend: a failed read is never empty
//   the harness's fake      answers in the endpoint's own shape
//   the sources             one Admin row, its page's parts to whom they
//                           belong, the same figures the SQL sends, nothing
//                           kept on the device, the policy
import { readFileSync } from 'node:fs'
import path from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { isDeepStrictEqual } from 'node:util'

process.env.TZ = process.env.TZ || 'America/New_York' // days are the server's, whatever this device's zone
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
const load = (rel) => import(pathToFileURL(path.join(ROOT, rel)).href)
const read = (rel) => readFileSync(path.join(ROOT, rel), 'utf8')
const code = (rel) => read(rel).replace(/^\s*\/\/.*$/gm, '').replace(/\/\*[\s\S]*?\*\//g, '')

let passed = 0
let failures = 0
const ok = (cond, what) => {
  if (cond) passed++
  else {
    failures++
    console.error(`  ✗ ${what}`)
  }
}
const eq = (a, b, what) => ok(isDeepStrictEqual(a, b), `${what}: expected ${JSON.stringify(b)}, got ${JSON.stringify(a)}`)
async function group(name, fn) {
  const before = failures
  try {
    await fn()
  } catch (e) {
    failures++
    console.error(e)
  }
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
}

const U = await load('src/utils/usage.js')
const F = await load('scripts/preview/flags.mjs')

// Wednesday 6 January 2027. Records since Sunday 27 December, opens counted since Saturday 2 January.
const ANN = 'did:plc:ann'
const BEN = 'did:plc:ben'
const row = (d, o = {}) => ({ d, opened: null, people: 0, logging: 0, logs: 0, auto: 0, trackers: 0, social: 0, challenges: 0, ...o })
const ANSWER = {
  success: true,
  usage: {
    timeZone: 'America/New_York',
    today: '2027-01-06',
    first: '2026-12-27',
    counted: '2027-01-02',
    totals: { people: 36, trackers: 1, logs: 1204 },
    day: [row('2026-12-31', { logging: 4, logs: 9 }), row('2027-01-02', { opened: 20, logging: 6, logs: 12 }), row('2027-01-05', { opened: 31, logging: 8, logs: 1100 }), row('2027-01-06', { opened: 1, logging: 1, logs: 3, challenges: 1 })],
    week: [row('2026-12-21', { logs: 2, logging: 1 }), row('2026-12-28', { opened: 24, logging: 9, logs: 21 }), row('2027-01-04', { opened: 33, logging: 8, logs: 1103, challenges: 1 })],
    month: [row('2026-12-01', { logging: 7, logs: 11 }), row('2027-01-01', { opened: 35, logging: 12, logs: 1115, challenges: 1 })],
    top: { day: [], week: [{ did: ANN, logs: 1050, trackers: 1 }, { did: BEN, logs: 1, trackers: 2 }], month: [] },
  },
}
const u = U.readUsage(ANSWER)
const values = (id, by, n) => U.usageSeries(u, id, by, n).map((x) => x.value)

await group('the answer: whole, or none at all', () => {
  eq([U.readUsage(null), U.readUsage({ success: false, error: 'UNAVAILABLE' }), U.readUsage({ success: true }), U.readUsage({ success: true, usage: { ...ANSWER.usage, today: 'x' } }), U.readUsage({ success: true, usage: { ...ANSWER.usage, month: undefined } })], [null, null, null, null, null], 'anything short of it is no answer, never an empty one')
  eq([u.day.size, u.week.get('2027-01-04').logs, u.day.get('2026-12-31').opened], [4, 1103, null], 'by their start, an uncounted open null')
  const odd = U.readUsage({ success: true, usage: { ...ANSWER.usage, counted: null, day: [{ d: 'x' }, { d: '2027-01-06', logs: -4, people: '9', opened: 'many' }], top: { day: [{ did: 'ann.example', logs: 2 }, null] } } })
  eq([odd.counted, odd.day.size, odd.day.get('2027-01-06').logs, odd.day.get('2027-01-06').people, odd.day.get('2027-01-06').opened, odd.top.day, odd.top.week], [null, 1, 0, 0, null, [], []], 'only figures and whole rows')
  eq([U.usagePeriod('day'), U.usagePeriod('month'), U.usagePeriod('year'), U.usagePeriod(null), U.usagePeriod('constructor')], ['day', 'month', 'week', 'week', 'week'], 'the address’s word, a week for anything else')
  eq([U.usageMeasure('logs')?.title, U.usageMeasure('toString'), U.usageMeasure(undefined)], ['Logs', null, null], 'a measure by its id')
})

await group('periods: the server’s days, and never a zero from before counting began', () => {
  eq(U.usageSeries(u, 'logs', 'day', 3).map((x) => x.key), ['2027-01-04', '2027-01-05', '2027-01-06'], 'days, today last')
  eq(U.usageSeries(u, 'logs', 'week', 3).map((x) => x.key), ['2026-12-21', '2026-12-28', '2027-01-04'], 'weeks begin on Monday')
  eq(U.usageSeries(u, 'logs', 'month', 3).map((x) => x.key), ['2026-11-01', '2026-12-01', '2027-01-01'], 'calendar months')
  eq(U.usageSeries({ ...u, today: '2027-01-03' }, 'logs', 'week', 1)[0].key, '2026-12-28', 'a Sunday is in the week that is ending')
  eq(U.usageSeries({ ...u, today: '2027-03-31' }, 'logs', 'month', 3).map((x) => x.key), ['2027-01-01', '2027-02-01', '2027-03-01'], 'a month’s last day steps back a month at a time')
  eq(values('logs', 'day', 12), [null, 0, 0, 0, 0, 9, 0, 12, 0, 0, 1100, 3], 'a day with nothing since 27 December is 0, one before it isn’t known')
  eq(values('opened', 'day', 7), [null, null, 20, 0, 0, 31, 1], 'opens from the day they were counted')
  eq([values('logs', 'week', 4), values('opened', 'week', 4)], [[null, 2, 21, 1103], [null, null, 24, 33]], 'a week counting began in counts')
  eq(U.usageSeries(u, 'logs', 'week', 2).map((x) => x.now), [false, true], 'the last is under way')
})

await group('the tiles', () => {
  const tiles = U.usageTiles(u, 'week')
  eq(tiles.map((t) => t.id), U.USAGE_MEASURES.map((m) => m.id), 'one a measure, in order')
  const by = Object.fromEntries(tiles.map((t) => [t.id, t]))
  eq([by.logs.value, by.logs.note, by.logs.label], ['1,103', '21 last week', 'Logs, 1,103 this week, 21 last week'], 'the figure, the one before, and the link’s whole name')
  eq([by.opened.value, by.opened.note], ['33', '24 last week'], 'people')
  eq([by.people.value, by.people.note], ['0', '0 last week'], 'a period with none is 0 where it was counted')
  eq(by.logs.chart.values, [null, null, null, null, null, 2, 21, 1103], 'eight weeks of bars')
  eq([by.logs.chart.todayIndex, by.logs.chart.labels], [7, undefined], 'no letters under weeks')
  ok(by.logs.chart.label.startsWith('Logs by week. Week of 16 Nov 2026: not counted then,') && by.logs.chart.label.endsWith('Week of 28 Dec 2026: 21, Week of 4 Jan: 1,103.'), `the bars in words: ${by.logs.chart.label}`)
  const day = Object.fromEntries(U.usageTiles(u, 'day').map((t) => [t.id, t]))
  eq([day.logs.value, day.logs.note, day.logs.chart.labels.join('')], ['3', '1,100 yesterday', 'TFSSMTW'], 'a week of days, their letters')
  const month = Object.fromEntries(U.usageTiles(u, 'month').map((t) => [t.id, t]))
  eq([month.opened.value, month.opened.note, month.opened.chart.labels.join('')], ['35', 'Counted since 2 Jan', 'ASONDJ'], 'with no month before it, since when')
  eq(month.logs.note, '11 last month', 'the others have one')
  const none = U.usageTiles({ ...u, counted: null, week: new Map() }, 'week').find((t) => t.id === 'opened')
  eq([none.value, none.note, none.label], ['–', 'Not counted yet', 'Active people, Not counted yet'], 'opens not counted at all: no figure, never 0')
  const colours = new Set(['brick', 'slate', 'mustard', 'moss', 'plum', 'kraft'])
  ok(U.USAGE_MEASURES.every((m) => colours.has(m.color) && m.emoji && m.title && /\.$/.test(m.about)), 'each has an emoji, a label’s colour and what it counts')
  // Four across, three across or two: no tile beside or under one of its own colour.
  for (const n of [2, 4]) ok(U.USAGE_MEASURES.every((m, i, l) => (i % n === n - 1 || l[i + 1]?.color !== m.color) && l[i + n]?.color !== m.color), `no two alike touch, ${n} across`)
})

await group('a measure’s page', () => {
  eq(U.usageHead(u, 'logs', 'week'), { label: 'This week', value: '1,103', unit: 'logs', note: '21 last week.' }, 'the head')
  eq(U.usageHead(u, 'opened', 'day'), { label: 'Today', value: '1', unit: 'person', note: '31 yesterday.' }, 'one person')
  eq(U.usageHead(u, 'opened', 'month').note, 'Counted since 2 Jan.', 'since when')
  eq(U.usageHead({ ...u, counted: null, day: new Map() }, 'opened', 'day'), { label: 'Today', value: '–', unit: '', note: 'Not counted yet.' }, 'nothing counted')

  const t = U.usageTrend(u, 'logs', 'day')
  eq([t.points.length, t.points[0].key, t.points[10].key, t.pick], [11, '2026-12-27', '2027-01-06', 10], 'no longer than there has been anything to count')
  eq(t.stats, [{ label: 'Since 27 Dec 2026', value: '1,124', unit: 'logs' }, { label: 'Average day', value: '112', unit: 'logs' }, { label: 'Highest, Tue 5 Jan', value: '1,100', unit: 'logs' }], 'in all since then, the average of the ten days that are over, the highest')
  eq(t.points.map((p) => p.tick).filter(Boolean), ['28 Dec', '4 Jan'], 'Mondays under the axis')
  eq(t.axis, { min: 0, max: 1500, ticks: [{ value: 0, label: '0' }, { value: 500, label: '500' }, { value: 1000, label: '1,000' }, { value: 1500, label: '1,500' }] }, 'round steps')
  eq([t.points[9].text, t.points[9].when, t.points[9].note, t.points[10].text, t.points[10].note], ['1,100 logs', 'Tue 5 Jan', '', '3 logs', 'so far'], 'the picked bar')
  eq([t.range, t.kind, t.label, t.empty], ['day', 'bars', 'Logs by day', false], 'bars by day')

  const w = U.usageTrend(u, 'opened', 'week')
  eq(w.points.map((p) => p.value), [null, null, null, null, null, null, 24, 33], 'eight weeks while there are fewer to show')
  eq([w.points[0].text, w.points[0].before, w.points[7].before], ['Not counted then', true, false], 'a week before it is said, not drawn as none')
  eq(w.stats, [{ label: 'Average week', value: '24', unit: 'people' }, { label: 'Highest, week of 4 Jan', value: '33', unit: 'people' }], 'people are never added up')
  const m = U.usageTrend(u, 'opened', 'month')
  eq([m.points.length, m.stats], [6, []], 'with this month alone, nothing its head doesn’t say')
  const y = { ...u, today: '2028-06-15', month: new Map([['2028-06-01', { logs: 30 }], ['2028-05-01', { logs: 7 }]]) }
  const long = U.usageTrend(y, 'logs', 'month')
  eq([long.points.length, long.points[0].key, long.stats[0].label, long.stats[1].value], [12, '2027-07-01', 'The last year', '0.6'], 'a whole year of it, and a small average to a tenth')
  const none = U.usageTrend({ ...u, counted: null, day: new Map() }, 'opened', 'day')
  eq([none.points.length, none.stats, none.empty, none.axis.max], [7, [], true, 1], 'nothing counted at all')
  const c = U.usageTrend(u, 'challenges', 'week')
  eq([c.stats[0], c.points.at(-1).text], [{ label: 'Since 27 Dec 2026', value: '1', unit: '' }, '1 made or joined'], 'challenges')
})

await group('who logged the most, and the lines under it', () => {
  eq(U.topPeople(u, 'week'), [{ did: ANN, logs: 1050, trackers: 1, value: '1,050 logs', sub: '1 tracker' }, { did: BEN, logs: 1, trackers: 2, value: '1 log', sub: '2 trackers' }], 'in the server’s order')
  eq([U.topPeople(u, 'day'), U.topTitle('month'), U.topEmpty('day')], [[], 'Most logs this month', 'Nobody has logged by hand today yet.'], 'nobody yet')
  eq(U.totalsLine(u), 'In all, 36 people · 1 tracker · 1,204 logs', 'everything so far')
  eq([U.zoneWords('UTC'), U.zoneWords(''), U.zoneWords('America/New_York'), U.zoneWords('Europe/London')], ['UTC', 'UTC', 'New York time', 'London time'], 'whose midnight')
  ok(U.usageFoot(u).endsWith('Days start at midnight, New York time.') && /private space/.test(U.usageFoot(u)), 'what isn’t in it')
  const words = JSON.stringify([U.USAGE_MEASURES, U.USAGE_OFF, U.USAGE_FAILED, U.usageFoot(u)])
  ok(!/—| - |atproto|PDS|DID/.test(words), 'no dash, no protocol')
})

await group('the service: a read that failed is never an empty one', async () => {
  const src = code('src/services/usageService.js').replace(/import \{ readUsage \} from '[^']+'\n/, '').replace(/import\.meta\.env/g, 'ENV').replace(/export /g, '')
  const make = (answer, env = { VITE_BACKEND_URL: 'https://bff.test/' }) => {
    const asked = []
    const fetch = async (url, init) => {
      asked.push([url, init.headers.Authorization])
      if (answer instanceof Error) throw answer
      return { ok: answer.status < 400, status: answer.status, json: async () => (answer.body === undefined ? JSON.parse('<') : answer.body) }
    }
    return { asked, run: new Function('readUsage', 'ENV', 'fetch', `${src}\nreturn fetchUsage`)(U.readUsage, env, fetch) }
  }
  const client = { sessionToken: 'tok', settled: async () => {} }
  const good = make({ status: 200, body: ANSWER })
  const r = await good.run(client)
  eq([r.ok, r.usage.today, good.asked], [true, '2027-01-06', [['https://bff.test/api/admin/usage', 'Bearer tok']]], 'asked once, as you')
  eq(await make({ status: 403, body: { success: false, error: 'NOT_ADMIN' } }).run(client), { ok: false, error: 'NOT_ADMIN' }, 'not an admin')
  eq(await make({ status: 502 }).run(client), { ok: false, error: 'HTTP_502' }, 'no JSON at all')
  eq(await make({ status: 200, body: { success: true } }).run(client), { ok: false, error: 'HTTP_200' }, 'an answer with no figures')
  eq(await make(new Error('offline')).run(client), { ok: false, error: 'NETWORK' }, 'no connection')
  const out = make({ status: 200, body: ANSWER })
  eq([await out.run({}), out.asked.length], [{ ok: false, error: 'SIGNED_OUT' }, 0], 'signed out: nothing asked')
  const order = []
  await make({ status: 200, body: ANSWER }).run({ settled: async () => order.push('settled'), get sessionToken() { return order.push('token') && 'tok' } })
  eq(order, ['settled', 'token'], 'the token is read once the launch’s own check is in')
})

await group('the harness’s figures are the endpoint’s shape', () => {
  const now = new Date(2026, 9, 18, 20, 20)
  for (const mode of ['year', 'new']) {
    const a = F.usageAnswer('/api/admin/usage', { usage: mode, me: ANN, people: { mira: BEN }, now })
    const body = JSON.parse(a.body)
    eq(Object.keys(body.usage).sort(), Object.keys(ANSWER.usage).sort(), `${mode}: the same parts`)
    eq(Object.keys(body.usage.week[0]).sort(), Object.keys(row('x')).sort(), `${mode}: the same row`)
    const got = U.readUsage(body)
    ok(got && U.usageSeries(got, 'logs', 'week', 1)[0].value > 0, `${mode}: read`)
    ok(body.usage.day.every((r, i, l) => !i || l[i - 1].d < r.d), `${mode}: oldest first`)
  }
  eq(['denied', 'off', 'fail'].map((m) => JSON.parse(F.usageAnswer('/api/admin/usage', { usage: m, me: ANN, now }).body).error), ['NOT_ADMIN', 'NOT_SET_UP', 'UNAVAILABLE'], 'and its refusals')
  eq([F.usageAnswer('/api/admin/access', { usage: 'year', now }), F.usageAnswer('/api/admin/usage', { usage: null, now })], [null, null], 'nothing else')
})

await group('the sources', () => {
  const sql = read('sql/040_usage.sql')
  for (const m of U.USAGE_MEASURES) ok(new RegExp(`'${m.id}'`).test(sql), `sql/040 sends ${m.id}`)
  const rows = code('src/screens/settings/SettingsRows.jsx')
  ok(/staff\.moderator \|\| supportPlaces\.admin \? \{ id: 'admin', group: 'support', title: ADMIN_ROW, value: reportsWord\(staff\.state\), href: ADMIN_PATH \} : null/.test(rows), 'one row in Settings, for a moderator or an admin')
  ok(!/ACCESS_PATH|MODERATION_PATH/.test(rows) && !/SettingsRows|ADMIN_PATH/.test(code('src/screens/you/You.jsx')), 'its parts are on its page, and none of it on You')
  const page = code('src/screens/settings/Admin.jsx')
  ok(/staff\.moderator && \{ id: 'moderation'[^}]*href: MODERATION_PATH \}/.test(page), 'Moderation for a moderator')
  ok(/admin && \{ id: 'access'[^}]*href: ACCESS_PATH \}/.test(page), 'People with full access for an admin')
  ok(/\{admin && <UsageSection \{\.\.\.read\} \/>\}/.test(page), 'Usage for an admin')
  for (const f of ['Access', 'Moderation', 'Usage']) ok(/useYouBack\('admin'\)/.test(code(`src/screens/settings/${f}.jsx`)), `${f} goes back to Admin`)
  const routes = code('src/app/routes.jsx')
  ok(/'settings\/admin'/.test(routes) && /'settings\/admin\/usage\/:measure'/.test(routes), 'both addresses')
  const hook = code('src/hooks/useUsage.js')
  ok((hook.match(/mayWrite\(did\)/g) || []).length === 2, 'the hook asks mayWrite before and after the read')
  for (const f of ['src/hooks/useUsage.js', 'src/services/usageService.js', 'src/utils/usage.js', 'src/screens/settings/Admin.jsx', 'src/screens/settings/Usage.jsx']) ok(!/localStorage|sessionStorage|indexedDB|caches\./.test(code(f)), `${f} keeps nothing on the device`)
  const legal = read('src/constants/legal.js')
  ok(/How many people use/.test(legal) && /the first and the last day your account opened/.test(legal), 'the policy says what is kept for it')
})

console.log(`\n${passed}/${passed + failures} checks passed`)
process.exit(failures ? 1 : 0)
