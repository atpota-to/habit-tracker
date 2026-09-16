// Seed data for the screenshot harness. Shapes mirror what trackerService
// returns: a tracker is { substrate, rkey, uri, cid, value } with `substrate`
// at the TOP level (not inside value).
const DID = 'did:plc:harness'
const iso = (d) => d.toISOString()
// The seed's "today". Every dated entry counts back from this day, so a run of
// the harness on any later date shows an account that stopped logging weeks
// ago (empty strips, "0 of 10 kept"). shoot.mjs pins the browser clock here.
export const TODAY = '2026-07-28T12:00:00Z'
const day = (n) => { const d = new Date(TODAY); d.setUTCDate(d.getUTCDate() - n); return d.toISOString().slice(0, 10) }
const uri = (c, r) => `at://${DID}/to.atpota.tracker.${c}/${r}`

const T = (substrate, rkey, value) => ({ substrate, rkey, uri: uri(substrate, rkey), cid: 'bafy', value: { visibility: 'public', createdAt: iso(new Date(Date.UTC(2026, 3, 1))), ...value } })
const E = (trackerUri, rkey, value) => ({ uri: uri('entry', rkey), cid: 'bafy', rkey, value: { tracker: trackerUri, ...value } })

const trackers = [
  T('number', 'water', { name: 'Water', inputMethod: 'value', unit: 'ml', scale: 0, icon: '💧',
    goal: { type: 'reach', targetValue: 2000, aggregation: 'latest', cadence: { frequency: 'daily' } } }),
  T('number', 'weight', { name: 'Body weight', inputMethod: 'value', unit: 'kg', scale: 1, description: 'Morning, before breakfast.' }),
  T('number', 'mood', { name: 'Mood', inputMethod: 'rating', rating: { min: 1, max: 10, labels: ['flat','low','meh','ok','fine','fine','steady','good','great','flying'] } }),
  T('number', 'pushups', { name: 'Push-ups', inputMethod: 'counter', unit: 'reps', icon: '💪' }),
  T('number', 'steps', { name: 'Steps', inputMethod: 'value', unit: 'steps', scale: 0,
    connection: { collection: 'app.bsky.feed.post', metric: 'count', connectedAt: iso(new Date(Date.UTC(2026, 5, 1))) } }),
  T('time', 'practice', { name: 'Practice', inputMethod: 'clock', categories: ['Scales', 'Repertoire', 'Sight-reading'], icon: '🎻',
    goal: { type: 'reach', targetValue: 3600, aggregation: 'latest', cadence: { frequency: 'daily' } } }),
  T('list', 'garden', { name: 'Garden log', inputMethod: 'note', icon: '🌱' }),
  T('list', 'films', { name: 'Films watched', inputMethod: 'choice', vocabulary: ['Cinema', 'Home', 'Plane'] }),
  T('dataset', 'workout', { name: 'Workout', inputMethod: 'form', icon: '🏋️',
    fields: [ { key: 'exercise', label: 'Exercise', type: 'text' }, { key: 'sets', label: 'Sets', type: 'number', scale: 0 },
              { key: 'reps', label: 'Reps', type: 'number', scale: 0 }, { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 0 } ],
    rollups: [ { key: 'volume', label: 'Volume', expr: 'reps * weight' } ],
    goal: { type: 'reach', basis: 'rollup', key: 'volume', targetValue: 12000, aggregation: 'sum', cadence: { frequency: 'weekly' } } }),
  T('game', 'darts', { name: 'Darts', inputMethod: 'scorecard', game: { id: 'x01', label: '501' } }),
  T('project', 'shed', { name: 'Build the shed', inputMethod: 'milestones',
    milestones: [ { id: 'm1', title: 'Clear the ground', done: true, order: 0 }, { id: 'm2', title: 'Pour the base', done: true, order: 1 },
                  { id: 'm3', title: 'Frame and roof', done: false, order: 2 }, { id: 'm4', title: 'Doors, felt, paint', done: false, order: 3 } ] }),
  T('number', 'archived', { name: 'Old habit', inputMethod: 'toggle', archivedAt: iso(new Date(Date.UTC(2026, 4, 1))) }),
]
const byName = (n) => trackers.find((t) => t.value.name === n).uri

const entriesByTracker = {}
for (const t of trackers) entriesByTracker[t.uri] = []
const push = (u, e) => entriesByTracker[u].push(e)
for (let i = 29; i >= 0; i--) {
  const d = day(i)
  const water = i === 0 ? 1250 : [1900, 2000, 1500, 800, 2000, 1750, 900][i % 7]
  push(byName('Water'), E(byName('Water'), `water-${d}`, { trackerKind: 'number', date: d, value: water, createdAt: d + 'T09:00:00.000Z' }))
  push(byName('Body weight'), E(byName('Body weight'), `weight-${d}`, { trackerKind: 'number', date: d, value: 742 + ((i * 3) % 7), createdAt: d + 'T07:00:00.000Z' }))
  if (i % 3) push(byName('Mood'), E(byName('Mood'), `mood-${d}`, { trackerKind: 'number', date: d, value: 4 + (i % 6), createdAt: d + 'T21:00:00.000Z' }))
  push(byName('Steps'), E(byName('Steps'), `steps-${d}`, { trackerKind: 'number', date: d, value: 6200 + i * 97, auto: true, createdAt: d + 'T23:00:00.000Z' }))
}
for (let i = 13; i >= 0; i--) {
  const d = day(i)
  for (const [k, cat] of [[0, 'Scales'], [1, 'Repertoire']]) {
    if ((i + k) % 2) continue
    push(byName('Practice'), E(byName('Practice'), `p-${d}-${k}`, { trackerKind: 'time', date: d, value: 1200 + k * 900, choice: cat,
      startedAt: `${d}T1${8 + k}:00:00.000Z`, endedAt: `${d}T1${8 + k}:40:00.000Z`, createdAt: `${d}T18:40:00.000Z` }))
  }
}
const NOTES = ['Tomatoes finally staked — the twine from last year has completely perished, so I used wire.',
  'Basil has given up.', 'Repotted the mint before it took the whole bed.', 'Frost tonight. Covered the beds.',
  'Planted tomato starts.', 'Broad beans in, two rows, cloched.']
NOTES.forEach((note, i) => push(byName('Garden log'), E(byName('Garden log'), `g-${i}`, { trackerKind: 'list', date: day(i), value: 1, note, createdAt: day(i) + 'T14:0' + i + ':00.000Z' })))
;['Cinema', 'Home', 'Home', 'Plane'].forEach((c, i) => push(byName('Films watched'), E(byName('Films watched'), `f-${i}`, { trackerKind: 'list', date: day(i * 2), value: 1, choice: c, title: ['Stalker', 'Paris, Texas', 'The Long Good Friday', 'Aftersun'][i], createdAt: day(i * 2) + 'T20:00:00.000Z' })))
for (let i = 11; i >= 0; i--) {
  const d = day(i)
  push(byName('Workout'), E(byName('Workout'), `w-${i}`, { trackerKind: 'dataset', date: d, createdAt: d + 'T07:40:00.000Z',
    fields: [ { key: 'exercise', text: ['Bench press', 'Back squat', 'Romanian deadlift'][i % 3] }, { key: 'sets', value: 3 + (i % 3) },
              { key: 'reps', value: 8 }, { key: 'weight', value: 80 + i * 2 } ] }))
}
for (let i = 5; i >= 0; i--) {
  const d = day(i * 3)
  push(byName('Darts'), E(byName('Darts'), `d-${i}`, { trackerKind: 'game', date: d, value: 1, createdAt: d + 'T20:00:00.000Z',
    game: { opponent: 'Sam', result: i % 2 ? 'win' : 'loss', rounds: [{ scores: { me: 60, them: 45 } }, { scores: { me: 100, them: 81 } }] } }))
}

const folders = [
  { uri: uri('folder', 'health'), cid: 'bafy', rkey: 'health', value: { name: 'Health', members: [byName('Water'), byName('Body weight'), byName('Mood')], createdAt: iso(new Date()) } },
  { uri: uri('folder', 'making'), cid: 'bafy', rkey: 'making', value: { name: 'Making', members: [byName('Practice'), byName('Garden log')], createdAt: iso(new Date()) } },
]
const challenges = [
  { uri: uri('challenge', 'c1'), cid: 'bafy', rkey: 'c1', value: { name: 'July hydration', substrate: 'number', description: 'Two litres a day, all month.',
      startDate: iso(new Date(Date.UTC(2026, 6, 1))), endDate: iso(new Date(Date.UTC(2026, 7, 1))), visibility: 'public', icon: '💧',
      goal: { type: 'reach', targetValue: 2000, aggregation: 'latest', cadence: { frequency: 'daily' } }, template: { inputMethod: 'value', unit: 'ml', scale: 0 } } },
  { uri: uri('challenge', 'c2'), cid: 'bafy', rkey: 'c2', value: { name: 'Deep work week', substrate: 'time',
      startDate: iso(new Date(Date.UTC(2026, 6, 20))), endDate: iso(new Date(Date.UTC(2026, 6, 27))), visibility: 'public',
      goal: { type: 'reach', targetValue: 7200, aggregation: 'sum', cadence: { frequency: 'daily' } }, template: { inputMethod: 'clock' } } },
]
const participations = [{ uri: uri('challengeParticipant', 'p1'), cid: 'bafy', rkey: 'p1', value: { challenge: challenges[0].uri, tracker: byName('Water'), substrate: 'number', displayName: 'dame', joinedAt: iso(new Date()) } }]
const dashboards = [{ uri: uri('dashboard.widget', 'dash1'), cid: 'bafy', rkey: 'dash1', value: { title: 'Health', widgets: [uri('dashboard.widget', 'w1'), uri('dashboard.widget', 'w2'), uri('dashboard.widget', 'w3')], createdAt: iso(new Date()) } }]
const widgets = [
  { uri: uri('dashboard.widget', 'w1'), cid: 'bafy', rkey: 'w1', value: { dashboard: dashboards[0].uri, tracker: byName('Water'), type: 'line', config: { rangeDays: 30, showGoal: true }, createdAt: iso(new Date()) } },
  { uri: uri('dashboard.widget', 'w2'), cid: 'bafy', rkey: 'w2', value: { dashboard: dashboards[0].uri, tracker: byName('Body weight'), type: 'line', config: { rangeDays: 60 }, createdAt: iso(new Date()) } },
  { uri: uri('dashboard.widget', 'w3'), cid: 'bafy', rkey: 'w3', value: { dashboard: dashboards[0].uri, tracker: byName('Practice'), type: 'heatmap', config: { rangeDays: 90 }, createdAt: iso(new Date()) } },
]

export const SNAPSHOT = {
  trackers, entriesByTracker, folders, challenges, participations, dashboards, widgets,
  follows: [], likes: [], blocks: [],
  preferences: { uri: uri('preferences', 'self'), cid: 'bafy', rkey: 'self', value: { hand: 'right', scheme: 'sky', onboardedAt: iso(new Date(Date.UTC(2026, 3, 1))), defaultEngagement: 'everyone' } },
  progress: { uri: uri('progress', 'self'), cid: 'bafy', rkey: 'self', value: { claimedLevel: 12, badge: 'recruiter' } },
  referral: null,
  profile: { uri: uri('profile', 'self'), cid: 'bafy', rkey: 'self', value: { displayName: 'dame', description: 'Building a habit tracker on the AT Protocol. Mostly gardening and scales.' } },
  runningTimer: null,
}
export const CACHE_KEY = `tracker-cache-v2-${DID}`
export { DID }
