// Screenshot the LOGGED-IN app with a mocked session + seeded offline cache.
// The BFF session endpoint is mocked (Playwright route); PDS reads are aborted
// so the offline-first store keeps painting the seeded localStorage snapshot.
// Run with: VITE_BACKEND_URL=https://mock.backend npm run dev -- --port 3778
import { chromium } from 'playwright-core'

const OUT = '/tmp/claude-0/-home-user-habit-tracker/1d3c9a3b-93fe-5163-8c2c-6312ca88a519/scratchpad'
const BASE = 'http://localhost:3778'
const DID = 'did:plc:demoobservatory'
const NS = 'to.atpota.tracker'

// ---- seed builders ----
const iso = (d) => d.toISOString()
const day = (offset) => {
  const d = new Date()
  d.setDate(d.getDate() + offset)
  const y = d.getFullYear()
  const m = String(d.getMonth() + 1).padStart(2, '0')
  const dd = String(d.getDate()).padStart(2, '0')
  return `${y}-${m}-${dd}`
}
const at = (coll, rkey) => `at://${DID}/${NS}.${coll}/${rkey}`

function tracker(sub, rkey, fields) {
  return {
    substrate: sub,
    rkey,
    uri: at(sub, rkey),
    cid: null,
    value: { $type: `${NS}.${sub}`, visibility: 'unlisted', ...fields, createdAt: iso(new Date(Date.now() - 190 * 864e5)), updatedAt: iso(new Date()) },
  }
}
function numEntry(trackerUri, date, value, extra = {}) {
  const rkey = `d-${date}-${trackerUri.slice(-6)}`
  return {
    rkey,
    uri: at('entry', rkey),
    cid: null,
    value: { $type: `${NS}.entry`, tracker: trackerUri, trackerKind: 'number', date, value, visibility: 'unlisted', createdAt: `${date}T20:04:00.000Z`, ...extra },
  }
}
function tidEntry(trackerUri, kind, date, time, extra = {}) {
  const rkey = `t${date.replace(/-/g, '')}${time.replace(':', '')}${Math.floor(Math.random() * 90 + 10)}`
  const v = { $type: `${NS}.entry`, tracker: trackerUri, trackerKind: kind, date, visibility: 'unlisted', createdAt: `${date}T${time}:00.000Z`, ...extra }
  if (kind === 'list') v.value = 1
  return { rkey, uri: at('entry', rkey), cid: null, value: v }
}

// ---- the account ----
const water = tracker('number', 'water1', {
  name: 'Water', icon: '💧', inputMethod: 'counter', unit: 'ml', scale: 0, presets: [250, 500],
  goal: { type: 'reach', basis: 'value', aggregation: 'latest', direction: 'increase', targetValue: 2000 },
})
const medit = tracker('number', 'medit1', {
  name: 'Meditation', icon: '🧘', inputMethod: 'toggle',
  goal: { type: 'streak', cadence: { frequency: 'daily' } },
})
const reading = tracker('number', 'read1', {
  name: 'Reading', icon: '📚', inputMethod: 'counter', unit: 'books', scale: 0,
  goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 24 },
})
const running = tracker('number', 'run1', { name: 'Running', icon: '🏃', inputMethod: 'value', unit: 'km', scale: 1 })
const workout = tracker('dataset', 'work1', {
  name: 'Workout', icon: '🏋️', inputMethod: 'form',
  fields: [
    { key: 'exercise', label: 'Exercise', type: 'text' },
    { key: 'sets', label: 'Sets', type: 'number', scale: 0 },
    { key: 'reps', label: 'Reps', type: 'number', scale: 0 },
    { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 0 },
  ],
})
const garden = tracker('list', 'gard1', { name: 'Garden log', icon: '🌱', inputMethod: 'composer' })
const planting = tracker('project', 'plant1', {
  name: 'Spring planting', icon: '🌾', startDate: iso(new Date(Date.now() - 90 * 864e5)),
  milestones: [
    { id: 'm1', title: 'Prep the soil', order: 0, done: true, doneAt: `${day(-4)}T19:59:00.000Z` },
    { id: 'm2', title: 'Order seed', order: 1, done: true, doneAt: `${day(-4)}T19:59:30.000Z` },
    { id: 'm3', title: 'Plant the field', order: 2, done: true, doneAt: `${day(-4)}T19:59:50.000Z` },
    { id: 'm4', title: 'First harvest', order: 3 },
  ],
})

const entries = {}
// Water: ~30 days, today short of goal
entries[water.uri] = []
for (let i = 30; i >= 1; i--) entries[water.uri].push(numEntry(water.uri, day(-i), 900 + ((i * 137) % 1400)))
entries[water.uri].push(numEntry(water.uri, day(0), 1250))
// Meditation: 12-day streak incl. today
entries[medit.uri] = []
for (let i = 11; i >= 0; i--) entries[medit.uri].push(numEntry(medit.uri, day(-i), 1))
// Reading: 14 books over the year (sparse)
entries[reading.uri] = []
for (let i = 0; i < 14; i++) entries[reading.uri].push(numEntry(reading.uri, day(-4 - i * 11), 1))
// Running: ~10 runs, none today
entries[running.uri] = []
for (let i = 1; i <= 10; i++) entries[running.uri].push(numEntry(running.uri, day(-i * 2), 30 + ((i * 17) % 55))) // scale 1 → 3.0–8.4 km
// Workout: 3 rows today
entries[workout.uri] = [
  tidEntry(workout.uri, 'dataset', day(0), '18:40', { fields: [{ key: 'exercise', text: 'Bench' }, { key: 'sets', value: 3 }, { key: 'reps', value: 8 }, { key: 'weight', value: 60 }] }),
  tidEntry(workout.uri, 'dataset', day(0), '18:52', { fields: [{ key: 'exercise', text: 'Row' }, { key: 'sets', value: 3 }, { key: 'reps', value: 10 }, { key: 'weight', value: 45 }] }),
  tidEntry(workout.uri, 'dataset', day(0), '19:06', { fields: [{ key: 'exercise', text: 'OHP' }, { key: 'sets', value: 3 }, { key: 'reps', value: 6 }, { key: 'weight', value: 35 }] }),
]
// Garden log: notes
entries[garden.uri] = [
  tidEntry(garden.uri, 'list', day(-4), '06:30', { note: 'First ripe cherry tomato. Ate it standing in the garden. No regrets.' }),
  tidEntry(garden.uri, 'list', day(-2), '19:12', { note: 'Watered deep. Squash leaves looking tired in the heat; moved the shade cloth over.' }),
  tidEntry(garden.uri, 'list', day(0), '09:40', { note: 'Tomatoes staked. First flowers on the beans — earlier than last year.' }),
]

const dashRkey = 'dash1'
const widgets = [
  { rkey: 'w1', uri: at('dashboard.widget', 'w1'), cid: null, value: { $type: `${NS}.dashboard.widget`, dashboard: at('dashboard', dashRkey), tracker: water.uri, type: 'line', config: { rangeDays: 30, showGoal: true }, createdAt: iso(new Date()) } },
  { rkey: 'w2', uri: at('dashboard.widget', 'w2'), cid: null, value: { $type: `${NS}.dashboard.widget`, dashboard: at('dashboard', dashRkey), tracker: medit.uri, type: 'stat', config: { stat: 'streak' }, createdAt: iso(new Date()) } },
  { rkey: 'w3', uri: at('dashboard.widget', 'w3'), cid: null, value: { $type: `${NS}.dashboard.widget`, dashboard: at('dashboard', dashRkey), tracker: water.uri, type: 'heatmap', config: { rangeDays: 91 }, createdAt: iso(new Date()) } },
]
const dashboards = [
  { rkey: dashRkey, uri: at('dashboard', dashRkey), cid: null, value: { $type: `${NS}.dashboard`, title: 'Health', widgets: widgets.map((w) => w.uri), createdAt: iso(new Date()) } },
]

const snapshot = {
  trackers: [water, medit, reading, running, workout, garden, planting],
  entriesByTracker: entries,
  folders: [
    { rkey: 'fold1', uri: at('folder', 'fold1'), cid: null, value: { $type: `${NS}.folder`, name: 'Health', members: [water.uri, medit.uri, running.uri, workout.uri], createdAt: iso(new Date()) } },
  ],
  challenges: [], participations: [], follows: [], likes: [], blocks: [],
  dashboards, widgets,
  preferences: { rkey: 'self', uri: at('preferences', 'self'), cid: null, value: { $type: `${NS}.preferences`, theme: 'system', scheme: 'indigo', uiStyle: 'default', hand: 'right', haptics: false, onboardedAt: iso(new Date(Date.now() - 180 * 864e5)), createdAt: iso(new Date(Date.now() - 180 * 864e5)) } },
  progress: null, referral: null, profile: null,
}

// ---- browser ----
const browser = await chromium.launch({ executablePath: '/opt/pw-browsers/chromium' })
const ctx = await browser.newContext({ viewport: { width: 390, height: 844 }, deviceScaleFactor: 2 })

await ctx.route('https://mock.backend/**', (route) => {
  const url = route.request().url()
  if (url.includes('/oauth/session')) {
    return route.fulfill({
      contentType: 'application/json',
      body: JSON.stringify({ authenticated: true, user: { did: DID, handle: 'dame.art', displayName: 'Dame' } }),
    })
  }
  return route.abort('failed') // PDS reads fail → offline-first cache stays painted
})

const page = await ctx.newPage()
await page.addInitScript(
  ({ did, snap }) => {
    localStorage.setItem('tracker-had-session', '1')
    localStorage.setItem('tracker-backend-did', did)
    localStorage.setItem('tracker-backend-session-' + did, 'demo-session-token')
    localStorage.setItem('tracker-cache-v2-' + did, JSON.stringify(snap))
    localStorage.setItem('tracker-hand', 'right')
  },
  { did: DID, snap: snapshot },
)

const shots = []
async function shot(name, path, opts = {}) {
  await page.goto(`${BASE}${path}`, { waitUntil: 'networkidle' }).catch(() => {})
  await page.waitForTimeout(opts.wait ?? 1400)
  if (opts.act) await opts.act(page)
  await page.screenshot({ path: `${OUT}/app-${name}.png` })
  shots.push(name)
  console.log('shot', name)
}

await shot('home-night', '/?skyt=22:00')
await shot('home-day', '/?skyt=10:30')
await shot('quicklog', '/?skyt=21:00', {
  act: async (p) => {
    await p.locator('.dock-add').click().catch(() => console.log('  ! no .dock-add'))
    await p.waitForTimeout(900)
  },
})
await shot('feed', '/feed?skyt=6:40')
await shot('insights', '/insights?skyt=12:30')
await shot('profile', '/profile?skyt=22:15')
await shot('profile-activity-day', '/profile?skyt=12:30', {
  act: async (p) => {
    await p.evaluate(() => window.scrollTo(0, document.body.scrollHeight))
    await p.waitForTimeout(500)
  },
})
await shot('challenges', '/challenges?skyt=19:00')

// detail: tap the hero/first tracker on home
await page.goto(`${BASE}/?skyt=22:00`, { waitUntil: 'networkidle' }).catch(() => {})
await page.waitForTimeout(1200)
const heroSel = ['.hero-instrument', '.tcard', '[class*="hero"]']
for (const sel of heroSel) {
  const el = page.locator(sel).first()
  if (await el.count()) {
    await el.click().catch(() => {})
    break
  }
}
await page.waitForTimeout(1100)
await page.screenshot({ path: `${OUT}/app-detail.png` })
console.log('shot detail')

await browser.close()
console.log('DONE:', shots.join(', '))
