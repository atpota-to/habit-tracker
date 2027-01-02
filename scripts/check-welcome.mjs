#!/usr/bin/env node
/**
 * check-welcome — asserts the pure models behind the signed-out pages and
 * first run (plan P6.1, P6.2): utils/landingSample.js#buildLandingWeek (the
 * landing's sample week), utils/landingModel.js (what the landing draws from
 * it, through Home's and the board's own models), utils/landingPlay.js (the
 * same board pressed: what each press logs, the running clock, the standings
 * ranked again, every press back to where it began), utils/landingFeatures.js
 * (the headline's second line and "What else it does": the three cards and
 * the four shorter items, each in the app's own words), utils/firstRunIdeas.js
 * (D0a's ideas, and the chip typed words name), utils/firstRun.js (D0b:
 * which check-in asks what, the words, the seed items, the check-in writes,
 * a replay's starting boxes and this device's times, and the area writes),
 * the areas first run makes and its line about them over D0a's real ideas
 * (utils/areas.js#firstRunAreas, firstRunAreasLine; D-27),
 * utils/firstRunProfile.js (the Bluesky probe, what "Start fresh" writes, the
 * inviter's name), utils/metrics.js's streak at a given moment, and
 * screens/auth/authWords.js.
 *
 *   node scripts/check-welcome.mjs     → exits 0, prints a line per group
 */
import { spawnSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'

// The artboards' locale and a pinned zone, so every machine reads the same days.
if (process.env.CHECK_WELCOME_CHILD !== '1') {
  const r = spawnSync(process.execPath, [fileURLToPath(import.meta.url), ...process.argv.slice(2)], {
    stdio: 'inherit',
    env: { ...process.env, CHECK_WELCOME_CHILD: '1', TZ: 'Europe/London', LC_ALL: 'en_GB.UTF-8', LANG: 'en_GB.UTF-8' },
  })
  process.exit(r.status ?? 1)
}

const L = await import('../src/utils/landingSample.js')
const M = await import('../src/utils/landingModel.js')
const PL = await import('../src/utils/landingPlay.js')
const LF = await import('../src/utils/landingFeatures.js')
const { KNOWN_SOURCES } = await import('../src/utils/connection.js')
const { GROUP_COPY } = await import('../src/constants/groups.js')
const { LABEL_IDS } = await import('../src/utils/labels.js')
// ui/icons.jsx is JSX, which node can't import: its icon names are read from its text.
const ICON_NAMES = new Set([...(await import('node:fs')).readFileSync(new URL('../src/ui/icons.jsx', import.meta.url), 'utf8').matchAll(/^  (\w+): makeIcon\(/gm)].map((m) => m[1]))
const I = await import('../src/utils/firstRunIdeas.js')
const G = await import('../src/utils/trackerGlyph.js')
const F = await import('../src/utils/firstRun.js')
const H = await import('../src/utils/healthData.js')
const A = await import('../src/screens/auth/authWords.js')
const P = await import('../src/utils/firstRunProfile.js')
const { habitStreak, periodProgress } = await import('../src/utils/metrics.js')
const { PERSONAS, PRESETS } = await import('../src/constants/onboardingPresets.js')
const { dayKey, weekWindow } = await import('../src/utils/dates.js')
const R = await import('../src/utils/readings.js')
const { readOccurrence } = await import('../src/utils/checkin.js')
const U = await import('../src/utils/units.js')
const AR = await import('../src/utils/areas.js')
const LIB = await import('../src/utils/library.js')
const CS = await import('../src/utils/checkinSetup.js')
const { SPACE_COPY } = await import('../src/constants/spaces.js')
const { buildSpaceRecordUri, buildSpaceUri } = await import('../src/utils/spaceUri.js')

let failed = 0
let passed = 0
let current = ''
function group(name, fn) {
  current = name
  const before = failed
  try {
    fn()
  } catch (e) {
    failed++
    console.error(`  ✗ ${name}: threw ${e?.stack || e}`)
  }
  console.log(`${failed === before ? '✓' : '✗'} ${name}`)
}
function ok(cond, what) {
  if (cond) passed++
  else {
    failed++
    console.error(`  ✗ ${current}: ${what}`)
  }
}
const eq = (a, b, what) => ok(JSON.stringify(a) === JSON.stringify(b), `${what}: got ${JSON.stringify(a)}, want ${JSON.stringify(b)}`)
const EM_DASH = /—/

// The artboards' moment, a Monday before breakfast, a Wednesday lunchtime, a Saturday at midnight.
const MOMENTS = [
  ['Sun 20:20', new Date(2026, 9, 18, 20, 20)],
  ['Mon 06:30', new Date(2026, 9, 19, 6, 30)],
  ['Wed 13:00', new Date(2026, 9, 21, 13, 0)],
  ['Sat 23:59', new Date(2026, 9, 24, 23, 59)],
]

/* ---- the landing's sample week ---------------------------------------- */

group('landing week · the store’s own shapes, nothing after now', () => {
  for (const [label, now] of MOMENTS) {
    const w = L.buildLandingWeek(now)
    ok(JSON.stringify(L.buildLandingWeek(now)) === JSON.stringify(w), `${label}: deterministic`)
    ok(w.trackers.length === 10, `${label}: ten trackers`)
    ok(w.trackers.every((t) => t.uri.startsWith(`at://${L.LANDING_WEEK_DID}/app.ethogram.${t.substrate}/`) && t.value.$type === `app.ethogram.${t.substrate}`), `${label}: tracker records carry uri and $type`)
    const all = Object.values(w.entriesByTracker).flat()
    ok(all.every((e) => Date.parse(e.value.createdAt) <= now.getTime()), `${label}: no entry after now`)
    ok(all.every((e) => e.value.date <= dayKey(now)), `${label}: no entry dated after today`)
    ok(all.every((e) => e.uri && e.rkey && w.entriesByTracker[e.value.tracker]?.includes(e)), `${label}: entries carry uri, rkey and their tracker`)
    const ds = w.trackers.find((t) => t.substrate === 'dataset')
    ok((w.entriesByTracker[ds.uri] || []).every((e) => e.value.value === undefined && Array.isArray(e.value.fields)), `${label}: dataset rows omit value`)
    const time = w.trackers.find((t) => t.substrate === 'time')
    ok((w.entriesByTracker[time.uri] || []).every((e) => Number.isInteger(e.value.value) && e.value.startedAt && e.value.endedAt), `${label}: time sessions are whole seconds with start and end`)
    const ids = w.checkins.value.checkins.map((c) => c.id)
    eq(ids, ['morning', 'evening'], `${label}: the morning and evening check-ins`)
    ok(w.checkins.value.checkins.every((c) => c.trackers.every((u) => w.trackers.some((t) => t.uri === u))), `${label}: check-ins name the sample's trackers`)
    ok(w.checkinRecords.every((r) => readOccurrence(r) && Date.parse(r.value.finishedAt) <= now.getTime()), `${label}: occurrences are readable and finished by now`)
    ok(!w.checkinRecords.some((r) => r.value.checkin === 'evening' && r.value.date === dayKey(now)), `${label}: tonight's evening hasn't happened`)
    ok(JSON.stringify(w).indexOf('times') > 0 && !JSON.stringify(w.checkins).includes('20:30'), `${label}: clock times stay on the device, never on the record (D-1)`)
  }
})

// Moved from check-checkin.mjs (whose group pinned the legacy all-substrates
// buildLandingSample, now deleted): the week the landing really draws, at the
// moment it draws it (landingMoment).
group('landing week · deterministic for its moment, a whole fortnight, a reading each', () => {
  const readings = R
  for (const [label, visit] of MOMENTS) {
    const at = L.landingMoment(visit)
    const w = L.buildLandingWeek(at)
    ok(JSON.stringify(L.buildLandingWeek(L.landingMoment(visit))) === JSON.stringify(w), `${label}: the same sample every time for the same visit`)
    const win = weekWindow(at, at)
    const lastMonday = dayKey(new Date(win.start.getFullYear(), win.start.getMonth(), win.start.getDate() - 7))
    const all = Object.values(w.entriesByTracker).flat()
    ok(all.every((e) => e.value.date >= lastMonday && e.value.date <= dayKey(at)), `${label}: every entry is dated within last week or this one, up to the sample's day`)
    ok(all.some((e) => e.value.date < dayKey(win.start)), `${label}: last week is there`)
    for (const t of w.trackers) ok(typeof readings.trackerReading(t, w.entriesByTracker[t.uri] || [], at, w) === 'string', `${label}: ${t.value.name} has a reading`)
    const run = w.trackers.find((t) => t.value.name === 'Run')
    const reading = readings.trackerReading(run, w.entriesByTracker[run.uri], at, w)
    ok(reading === '14.1 of 20 km', `${label}: the week's run reads as D1 draws it: ${reading}`)
  }
  ok(JSON.stringify(L.buildLandingWeek(MOMENTS[0][1])) !== JSON.stringify(L.buildLandingWeek(MOMENTS[3][1])), 'another moment, another sample')
})

/* ---- what the landing draws ------------------------------------------- */

group('landing model · a whole week whatever day someone visits', () => {
  const sig = (m) =>
    JSON.stringify({
      tiles: m.tiles.map((t) => [t.model.kind, t.model.value, t.model.unit, t.model.meta, t.model.metaShort, t.model.caption, t.model.chart]),
    })
  // The days Monday to Saturday (the moment's six before it) with at least one entry.
  const filled = (m) => {
    const days = new Set()
    for (let o = 1; o <= 6; o++) days.add(dayKey(new Date(m.moment.getFullYear(), m.moment.getMonth(), m.moment.getDate() - o)))
    const hit = new Set(Object.values(m.sample.entriesByTracker).flat().map((e) => e.value.date).filter((d) => days.has(d)))
    return hit.size
  }
  let week = null
  // Monday 19 to Sunday 25 October 2026, at the small hours, breakfast, lunch, the evening and midnight.
  for (let day = 19; day <= 25; day++) {
    for (const [h, min] of [[0, 5], [7, 30], [13, 0], [20, 25], [23, 59]]) {
      const now = new Date(2026, 9, day, h, min)
      const label = now.toDateString() + ` ${h}:${String(min).padStart(2, '0')}`
      const m = M.landingModel(now)
      ok(m.moment.getDay() === 0 && m.moment.getHours() === 20 && m.moment.getMinutes() === 20, `${label}: drawn on a Sunday at 20:20`)
      ok(m.moment.getTime() - now.getTime() < 22 * 3600 * 1000 && now.getTime() - m.moment.getTime() < 7 * 86400 * 1000, `${label}: the Sunday on or before the visit`)
      ok(filled(m) >= 5, `${label}: at least five days of the week have something (${filled(m)})`)
      ok(`${m.tiles[0].model.value} ${m.tiles[0].model.unit}` === '14.1 of 20 km', `${label}: Run 14.1 of 20 km (${m.tiles[0].model.value} ${m.tiles[0].model.unit})`)
      const st = m.tiles[2].model
      const run = (st.chart?.days || []).slice(0, -1).reverse().findIndex((d) => d !== 'done')
      const boxes = run === -1 ? (st.chart?.days || []).length - 1 : run
      ok(Number(st.value) === boxes && boxes > 0, `${label}: Stretch's ${st.value} day streak matches its ${boxes} done boxes`)
      const mood = m.tiles.find((t) => t.tracker.value.name === 'Mood').model
      ok((mood.chart?.values || []).slice(0, 6).every((v) => v != null), `${label}: six days of mood before today`)
      if (day < 25) {
        if (!week) week = sig(m)
        ok(sig(m) === week, `${label}: the same sample all week`)
      }
    }
  }
  const weight = M.landingModel(MOMENTS[0][1]).tiles.find((t) => t.tracker.value.name === 'Weight').model
  ok(weight.metaShort === '−0.9 kg' && weight.meta === '−0.9 kg this month', `a trend's short meta fits a desktop tile (${weight.metaShort})`)
  ok(L.landingMoment(new Date('nope')) instanceof Date && Number.isFinite(L.landingMoment(new Date('nope')).getTime()), 'an invalid moment reads as now')
})

group('landing model · the board (P7.5)', () => {
  const m = M.landingModel(MOMENTS[0][1])
  eq(m.tiles.map((t) => t.tracker.value.name), M.LANDING_TILES, 'the board in order')
  eq(m.tiles.map((t) => t.model.kind), ['bars', 'ring', 'boxes', 'line', 'split', 'steps', 'trend', 'quote'], 'each drawn to fit what it tracks, no two alike')
  ok(`${m.tiles[0].model.value} ${m.tiles[0].model.unit}` === '14.1 of 20 km', `Run reads 14.1 of 20 km (${m.tiles[0].model.value} ${m.tiles[0].model.unit})`)
  ok(m.tiles[5].model.value === '5 of 9' && m.tiles[5].model.caption === 'Next: Splashback', 'Kitchen reno: 5 of 9, next Splashback')
  const mood = m.tiles[3]
  ok(mood.tracker.value.visibility !== 'public', 'Mood is the one tile off the profile (its eye-slash)')
  const garden = m.tiles[7].model
  ok(garden.chart?.text && garden.chart.text.length <= 80, `Garden log quotes its last note (${garden.chart?.text})`)
  ok(!m.tiles.some((t) => t.model.href), 'no tile links anywhere (nothing to open signed out)')
  ok(m.challenge.rows.filter((r) => r.you).length === 1 && /to 2nd/.test(m.challenge.line) && !/Mira|Jonas/.test(m.challenge.line), 'standings name ranks, not people')
  ok(!EM_DASH.test(JSON.stringify(m.tiles.map((t) => t.model))) && !EM_DASH.test(JSON.stringify(m.challenge)), 'no em dash')
})

/* ---- what else it does ------------------------------------------------ */

group('landing features · the headline’s second line, three cards, four shorter items', () => {
  const cards = LF.FEATURE_CARDS
  const notes = LF.FEATURE_NOTES
  const words = JSON.stringify([LF.HERO_SUB, LF.FEATURES_TITLE, cards, notes])

  ok(LF.HERO_SUB.length <= 48 && /\bown\b/i.test(LF.HERO_SUB) && /data/i.test(LF.HERO_SUB) && /apps?\b/i.test(LF.HERO_SUB), `the second line is short, and says whose the data is and that other apps use it (${LF.HERO_SUB})`)
  eq(LF.HERO_SUB_LINES.join(' '), LF.HERO_SUB, 'the second line is its sentences, in order')
  ok(LF.HERO_SUB_LINES.length === 2 && LF.HERO_SUB_LINES.every((l) => /^[A-Z].*\.$/.test(l) && l.length <= 28), 'two whole sentences, each short enough for a 320px phone’s tile, so the line breaks between them')
  eq(cards.map((c) => c.id), ['auto', 'challenges', 'groups'], 'the cards in order, the tracker that logs itself first (the wide one)')
  ok(cards.every((c) => c.title && c.text && c.sample && c.rows.length === 3), 'each card has a title, a sentence and a three-row sample')
  ok(cards.every((c) => c.text.length <= 160) && notes.every((n) => n.text.length <= 100), 'a card’s sentence and a shorter item stay short')
  eq(notes.map((n) => n.id), ['checkins', 'library', 'workouts', 'agent'], 'the four shorter items in order')
  ok(new Set([...cards.map((c) => c.id), ...notes.map((n) => n.id), ...cards.flatMap((c) => c.rows.map((r) => `${c.id}/${r.id}`))]).size === 3 + 4 + 9, 'every id is its own')

  // The copy rules (spec §7): the Atmosphere, never the protocol's name; no em dash, no exclamation mark.
  ok(!EM_DASH.test(words) && !/!/.test(words), 'no em dash, no exclamation mark')
  ok(!/atproto|at protocol|lexicon|\bpds\b/i.test(words.replace(/"source":"[^"]*"/g, '')), 'the Atmosphere, never the protocol’s words')
  ok(!/encrypt|\bprivate\b|\bsecure/i.test(words), 'nothing here is called private, secure or encrypted (spec §2.4)')

  // A tracker that logs itself names its source as the connection form does.
  const auto = cards[0]
  ok(/Atmosphere app/.test(auto.text) && /in your account/.test(auto.text), 'it counts another app’s records in your own account, and says so')
  ok(auto.rows.every((r) => r.source && r.from === LF.sourceWords(r.source)), 'each sample tracker carries its source in the form’s words')
  const known = new Map(KNOWN_SOURCES.map((s) => [s.collection, s.name]))
  ok(auto.rows.filter((r) => known.has(r.source)).every((r) => r.from === known.get(r.source)), 'an app the form knows is named as it names it')
  ok(auto.rows.filter((r) => known.has(r.source)).length >= 2, 'at least two sources the form knows by name')
  const unknown = auto.rows.filter((r) => !known.has(r.source))
  ok(unknown.length === 1 && unknown[0].from === unknown[0].source && /^[a-z0-9-]+(\.[a-zA-Z0-9-]+){2,}$/.test(unknown[0].source), 'and one it doesn’t, by its NSID: any app’s records count')
  ok(!auto.rows.some((r) => r.source.startsWith('app.ethogram.')), 'never this app’s own records (the form refuses them)')
  ok(LF.sourceWords('app.bsky.feed.post') === 'Bluesky posts' && LF.sourceWords('xyz.statusphere.status') === 'xyz.statusphere.status' && LF.sourceWords(null) === '', 'sourceWords: the form’s name, else the NSID, else nothing')

  // Trackers and challenges wear a label colour and an emoji; people and groups are never coloured.
  const marked = cards.flatMap((c) => c.rows).filter((r) => !r.avatar)
  ok(marked.every((r) => r.emoji && LABEL_IDS.includes(r.color)), 'a sample tracker or challenge has an emoji and a label colour')
  const people = cards.flatMap((c) => c.rows).filter((r) => r.avatar)
  ok(people.length === 3 && people.every((r) => !r.color && !r.emoji) && cards[2].rows.every((r) => r.avatar), 'a group and its members are avatars, never coloured (spec §2.3)')

  // Challenges: ranks, not people (spec §2.5).
  ok(cards[1].rows.every((r) => /\b\d+(st|nd|rd|th) of \d+\b/.test(r.reading)), 'a challenge’s row says a rank of how many')
  ok(!cards[1].rows.some((r) => /behind|ahead of [A-Z]/.test(r.reading)), 'never a score on a person')

  // Groups: in beta, and its way in in the app's words.
  ok(cards[2].tag === 'Beta' && /beta/i.test(GROUP_COPY.beta), 'Groups says it is in beta, as the app does')
  ok(cards[2].rows[0].reading.endsWith(GROUP_COPY.joinPolicy.open.short), 'the sample group’s way in is the app’s own words')
  ok(/Atmosphere Groups/.test(cards[2].text), 'and it names Atmosphere Groups')

  // The shorter items say only what the app does.
  const note = (id) => notes.find((n) => n.id === id).text
  ok(/Bookhive/.test(note('library')) && /Popfeed/.test(note('library')), 'books are Bookhive’s, films Popfeed’s')
  ok(/GPX/.test(note('workouts')) && /FIT/.test(note('workouts')) && /only if you turn routes on/.test(note('workouts')) && !/map|GPS|location/i.test(note('workouts')), 'a workout comes from a GPX or FIT file; a route is off until turned on, and never called a map')
  ok(!/reminder|notif/i.test(words), 'no reminders promised (they need a scheduler the deploy doesn’t have yet)')
  ok(ICON_NAMES.size > 40 && notes.every((n) => ICON_NAMES.has(n.icon)), 'each shorter item’s icon is one of ui/icons')
})

/* ---- the landing, pressed --------------------------------------------- */

// A fixed instant for the visitor's own clock, which only the reading clock reads.
const T0 = 1_800_000_000_000
const tileModels = (tiles) => JSON.stringify(tiles.map((t) => t.model))
const playedTile = (b, key) => b.tiles.find((t) => t.tracker.rkey === key)

group('landing play · as it opens: the sample’s own tiles, the clock running', () => {
  for (const [label, now] of MOMENTS) {
    const m = M.landingModel(now)
    const before = JSON.stringify(m.sample)
    const play = PL.startPlay(T0)
    eq(PL.playRoom(m), { run: 5.9, water: 3, stretch: true, moods: [4, 5], steps: 4, reading: true }, `${label}: what each press has to work with, read off the tiles`)

    // With the clock stopped and nothing logged, the tiles are the model's own.
    const still = PL.playedLanding(m, { ...play, clock: { since: null, sessions: [] } }, T0)
    ok(tileModels(still.tiles) === tileModels(m.tiles), `${label}: nothing pressed, the clock stopped: the landing model's own tiles`)
    ok(still.challenge === M.LANDING_CHALLENGE, `${label}: and its own standings`)

    const open = PL.playedLanding(m, play, T0)
    eq(open.tiles.map((t) => t.tracker.value.name), M.LANDING_TILES, `${label}: the board's order`)
    eq(open.tiles.filter((t) => t.press).map((t) => t.press.key), PL.PLAY_KEYS, `${label}: six tiles take a press`)
    eq(open.tiles.filter((t) => !t.press).map((t) => t.tracker.value.name), ['Weight', 'Garden log'], `${label}: Weight and Garden log take none`)
    ok(open.tiles.every((t) => !t.press || t.press.label.startsWith(t.tracker.value.name)), `${label}: a press is named from the tile's own name (spec §8)`)
    eq(open.tiles.filter((t) => t.press && t.press.pressed !== undefined).map((t) => [t.press.key, t.press.pressed]), [['run', false], ['stretch', false]], `${label}: Run and Stretch are on or off, both off`)
    eq(open.tiles.filter((t) => t.press).map((t) => t.press.label), ['Run, 5.9 km logged today', 'Water. Add 1', 'Stretch done today', 'Mood. Rate today Good', 'Reading. Stop the clock', 'Kitchen reno. Tick Splashback'], `${label}: what each press is called`)
    const others = (b) => JSON.stringify(b.tiles.filter((t) => t.tracker.rkey !== 'reading').map((t) => t.model))
    ok(others(open) === others(still), `${label}: only Reading differs while its clock runs`)

    const reading = playedTile(open, 'reading')
    ok(playedTile(still, 'reading').model.value === '4h 31m' && reading.model.value === '4h 43m', `${label}: Reading's week counts the running clock (${reading.model.value})`)
    eq(reading.clock, { running: true, text: 'Running · 12:00', spoken: 'Running for 12 minutes' }, `${label}: the clock opens 12 minutes in`)
    eq(PL.playedLanding(m, play, T0 + 64_000).tiles.find((t) => t.clock).clock, { running: true, text: 'Running · 13:04', spoken: 'Running for 13 minutes 4 seconds' }, `${label}: and counts on`)
    ok(PL.clockSeconds(play, T0) === PL.CLOCK_HEAD_START && PL.clockSeconds(play, T0 - 3_600_000) === 0, `${label}: clock seconds, never negative`)
    ok(JSON.stringify(m.sample) === before, `${label}: the sample is not changed`)
  }
})

group('landing play · each press logs, adds up, and comes back', () => {
  const m = M.landingModel(MOMENTS[0][1])
  const sampleBefore = JSON.stringify(m.sample)
  const tilesBefore = tileModels(m.tiles)
  const start = PL.startPlay(T0)
  const opened = tileModels(PL.playedLanding(m, start, T0).tiles)
  const said = []
  let play = start
  const press = (key, at = T0) => {
    const r = PL.pressLanding(m, play, key, at)
    play = r.play
    said.push(r.said)
    return { said: r.said, board: PL.playedLanding(m, play, at) }
  }

  // Run: the dashed bar, on then off; the standings count it.
  let r = press('run')
  let t = playedTile(r.board, 'run')
  ok(`${t.model.value} ${t.model.unit}` === '20.0 of 20 km' && t.model.note === 'Goal reached' && !t.model.chart.pending, `Run logs the 5.9 km that reach the goal (${t.model.value} ${t.model.unit})`)
  eq(t.press, { key: 'run', label: 'Run, 5.9 km logged today', pressed: true }, 'Run keeps its name and says it is on')
  eq(r.board.challenge.rows.map((x) => [x.id, x.rank, x.value]), [['jb', 1, '58.3'], ['you', 2, '53.5'], ['mo', 3, '52.0']], 'the standings rank it')
  ok(r.board.challenge.line === 'Now 2nd. 4.8 km to 1st.' && !/Mira|Jonas/.test(r.board.challenge.line), `the line is in ranks (${r.board.challenge.line})`)
  ok(r.said === 'Run, 20.0 of 20 km this week. Now 2nd in Autumn kilometres.', `Run says what changed (${r.said})`)
  r = press('run')
  ok(tileModels(r.board.tiles) === opened && r.board.challenge === M.LANDING_CHALLENGE, 'Run pressed again is as it opened')
  ok(/Now 3rd in Autumn kilometres\.$/.test(r.said), `and says so (${r.said})`)

  // Water: a glass at a time to the goal, then back.
  const glasses = []
  const waterNames = []
  for (let i = 0; i < 4; i++) {
    r = press('water')
    t = playedTile(r.board, 'water')
    glasses.push(t.model.chart.value)
    waterNames.push(t.press.label)
  }
  eq(glasses, [6, 7, 8, 5], 'Water adds a glass to the day’s goal, then goes back')
  eq(waterNames, ['Water. Add 1', 'Water. Add 1', 'Water. Back to 5 glasses', 'Water. Add 1'], 'and names what the next press does')
  ok(tileModels(r.board.tiles) === opened, 'Water is back where it was')

  // Stretch: today's box.
  r = press('stretch')
  t = playedTile(r.board, 'stretch')
  ok(t.model.value === '6' && !t.model.chart.days.includes('pending') && t.press.pressed === true, `Stretch ticks today (${t.model.value} day streak)`)
  r = press('stretch')
  ok(tileModels(r.board.tiles) === opened, 'Stretch pressed again is as it opened')

  // Mood: the scale's top two, then none.
  const moods = []
  for (let i = 0; i < 3; i++) {
    r = press('mood')
    t = playedTile(r.board, 'mood')
    moods.push([t.model.metaShort, t.press.label])
  }
  eq(moods, [['Average 3.4', 'Mood. Rate today Great'], ['Average 3.6', 'Mood. Clear today’s rating'], ['Average 3.3', 'Mood. Rate today Good']], 'Mood rates today Good, Great, then clears it')
  ok(tileModels(r.board.tiles) === opened, 'Mood is back where it was')

  // Kitchen reno: the next step until all are done, then back.
  const steps = []
  for (let i = 0; i < 5; i++) {
    r = press('kitchen')
    t = playedTile(r.board, 'kitchen')
    steps.push([t.model.value, t.press.label])
  }
  eq(steps.map((x) => x[0]), ['6 of 9', '7 of 9', '8 of 9', '9 of 9', '5 of 9'], 'Kitchen reno ticks a step at a time, then goes back')
  ok(steps[0][1] === 'Kitchen reno. Tick Paint' && steps[3][1] === 'Kitchen reno. Untick the last 4 steps' && steps[4][1] === 'Kitchen reno. Tick Splashback', `and names the step (${steps.map((x) => x[1]).join(' | ')})`)
  ok(tileModels(r.board.tiles) === opened, 'Kitchen reno is back where it was')

  // Reading: Stop logs the session, Start runs it again.
  r = press('reading', T0 + 7 * 60_000)
  t = playedTile(r.board, 'reading')
  eq(play.clock, { since: null, sessions: [19 * 60] }, 'Stop logs the 19 minutes the clock ran')
  eq(t.clock, { running: false, text: '1h 25m today' }, 'the tile says today’s time')
  ok(t.model.value === '4h 50m' && t.press.label === 'Reading. Start the clock', `the week counts the session (${t.model.value})`)
  ok(r.said === 'Logged 19m of Reading. Reading, 4h 50m this week.', `Stop says what it logged (${r.said})`)
  r = press('reading', T0 + 8 * 60_000)
  t = playedTile(r.board, 'reading')
  ok(play.clock.since === T0 + 8 * 60_000 && t.clock.text === 'Running · 00:00' && t.press.label === 'Reading. Stop the clock', 'Start runs it from nothing')
  ok(r.said === 'The clock on Reading is running.', `Start says so (${r.said})`)
  r = press('reading', T0 + 8 * 60_000)
  ok(play.clock.sessions.length === 1 && r.said === 'The clock on Reading stopped.', 'a clock stopped at once logs nothing')

  // A press with nothing to do is the same value, and says nothing.
  const idle = PL.pressLanding(m, play, 'weight', T0)
  ok(idle.play === play && idle.said === '' && PL.pressPlay(play, 'garden', PL.playRoom(m), T0) === play, 'Weight and Garden log take no press')
  const none = PL.playRoom({ tiles: [] })
  eq(none, { run: 0, water: 0, stretch: false, moods: [], steps: 0, reading: false }, 'a board with no tiles has nothing to press')
  ok(PL.PLAY_KEYS.every((k) => PL.pressPlay(start, k, none, T0) === start), 'and no press changes it')

  // The standings' figures are LANDING_CHALLENGE's own (a copy: held together here).
  const nudge = PL.playedChallenge({ run: true }, { run: 0.1 })
  const base = M.LANDING_CHALLENGE.rows
  eq(nudge.rows.map((x) => [x.id, x.rank, x.value]), [['jb', 1, base[0].value], ['mo', 2, base[1].value], ['you', 3, '47.7']], 'the standings start from the challenge’s own figures')
  ok(nudge.rows[1].fraction === base[1].fraction && nudge.line === 'Now 3rd. 4.3 km to 2nd.', `and its fractions (${nudge.line})`)
  ok(PL.playedChallenge({ run: true }, { run: 20 }).line === 'Now 1st. 9.3 km ahead of 2nd.', 'first place reads ahead of 2nd')
  ok(PL.playedChallenge({ run: false }, { run: 5.9 }) === M.LANDING_CHALLENGE && PL.playedChallenge({ run: true }, { run: 0 }) === M.LANDING_CHALLENGE, 'no run, the challenge itself')

  ok(JSON.stringify(m.sample) === sampleBefore && tileModels(m.tiles) === tilesBefore, 'the sample and the landing model are never changed')
  ok(said.every((x) => typeof x === 'string' && x && !EM_DASH.test(x)) && !EM_DASH.test(JSON.stringify(PL.playedLanding(m, play, T0))), 'every press says something, no em dash')
})

/* ---- D0a's ideas ------------------------------------------------------ */

group('ideas · D0a in its order, each a tracker', () => {
  eq(I.IDEAS.map((i) => i.label), ['Running', 'Water', 'Mood', 'Books', 'Sleep', 'Meditation', 'Strength training', 'Steps', 'Weight', 'Journal', 'Reading', 'Films', 'Guitar practice', 'Coffee', 'Bluesky posts'], 'the chips, in order (D-60)')
  ok(I.IDEAS.every((i) => i.id === `idea:${i.key}` && i.preset?.substrate), 'every idea has an id and a preset')
  // Each is a catalogue preset under the chip's own name, emoji and colour.
  ok(I.IDEAS.every((i) => PRESETS[i.presetId] && i.preset.substrate === PRESETS[i.presetId].substrate && i.preset.name === i.label), 'each stands for a catalogue preset, under its own name')
  eq(I.IDEAS.filter((i) => i.label !== PRESETS[i.presetId].name).map((i) => [i.label, PRESETS[i.presetId].name, i.preset.icon]), [['Strength training', 'Strength log', '🏋️'], ['Reading', 'Reading time', '📖'], ['Guitar practice', 'Practice time', '🎸']], 'three are renamed, two with an emoji of their own')
  eq([...new Set(I.IDEAS.map((i) => `${i.preset.substrate}${i.preset.entryMode === 'workout' ? ':workout' : ''}${i.preset.connection ? ':connected' : ''}`))].sort(), ['dataset', 'dataset:workout', 'list', 'number', 'number:connected', 'time'], 'between them a workout, a form, a clock, a journal, numbers and ones that count themselves')
  ok(I.IDEAS.find((i) => i.key === 'bluesky').note === 'counts itself' && I.IDEAS.find((i) => i.key === 'bluesky').asked === false, 'Bluesky posts counts itself, so no check-in asks it')
  eq(I.IDEAS.filter((i) => F.startVisibility(i, 'public') === null).map((i) => i.key), ['mood', 'sleep', 'weight'], 'mood, sleep and weight are health (D-35)')
  eq(I.IDEAS.filter((i) => i.slot === 'morning').map((i) => i.key), ['sleep', 'meditation', 'weight'], 'the morning ones')
  eq(I.IDEAS.filter((i) => i.asked !== false && !i.prompt).map((i) => i.key), ['running'], 'every asked idea carries its question, but the workout, which asks in its sport’s words')
  ok(I.IDEAS.filter((i) => i.prompt).every((i) => i.prompt.length <= 120 && /\?$/.test(i.prompt)), 'and each is a question')
  eq(I.IDEAS.filter((i) => i.asked === false).map((i) => i.key), ['books', 'films', 'bluesky'], 'Books, Films and Bluesky posts count themselves')
  const groups = I.ideaGroups()
  eq(groups.map((g) => g.id), PERSONAS.map((p) => p.id), 'More ideas: the catalogue’s groups, in its order')
  ok(groups.every((g) => g.label && g.emoji && g.ideas.length >= 4), 'each with a name, an emoji and four ideas or more')
  ok(groups.every((g) => new Set(g.ideas.map((i) => i.id)).size === g.ideas.length), 'each idea once in a group')
  eq(groups.map((g) => g.ideas.map((i) => i.presetId)), PERSONAS.map((p) => p.presetIds), 'every preset of the group, in its order')
  // A preset a chip stands for is the chip's idea there, so it is one pick.
  const health = groups.find((g) => g.id === 'health')
  ok(health.ideas[0] === I.IDEAS.find((i) => i.key === 'sleep') && health.ideas[1] === I.IDEAS.find((i) => i.key === 'water'), 'Health and body opens on the Sleep and Water chips themselves')
  ok(groups.find((g) => g.id === 'musician').ideas.some((i) => i.id === 'idea:guitar' && i.label === 'Guitar practice'), 'Practice time is the Guitar practice chip')
  // One two groups name is the same idea in both.
  const outside = groups.filter((g) => g.ideas.some((i) => i.presetId === 'mind-outside'))
  ok(outside.length === 2 && outside[0].ideas.find((i) => i.presetId === 'mind-outside') === outside[1].ideas.find((i) => i.presetId === 'mind-outside'), 'Time outside is one idea under Mind and Outdoors')
  ok(groups.every((g) => g.ideas.every((i) => PRESETS[i.presetId] && (i.id === `preset:${i.presetId}` || I.IDEAS.includes(i)))), 'More ideas come from the preset catalogue')
  eq([I.pickedCount(health, ['idea:sleep', 'preset:health-energy', 'idea:running']), I.pickedCount(health, []), I.pickedCount(null, ['idea:sleep'])], [2, 0, 0], 'a group counts its own picks')
  ok(groups.flatMap((g) => g.ideas).filter((i) => i.preset.substrate === 'project').every((i) => i.asked === false), 'a project stays on Trackers')
  const c = I.customIdea('  pottery   class ')
  ok(c.label === 'Pottery class' && c.id === 'custom:pottery class' && c.preset.inputMethod === 'toggle', 'typed words make a yes or no named for them')
  ok(I.customIdea('   ') === null, 'nothing typed, no idea')
  ok(I.ideaIndex([c]).get(c.id) === c && I.ideaIndex().get('idea:mood').label === 'Mood', 'the index finds every idea')
})

/* ---- D0b: which check-in, the words ----------------------------------- */

const by = Object.fromEntries(I.IDEAS.map((i) => [i.key, i]))
const four = ['running', 'water', 'mood', 'reading'].map((k) => by[k])
const times = (evening, morning) => ({ evening: { on: evening, time: '20:30' }, morning: { on: morning, time: '07:00' } })

group('plan · D0b’s check-ins', () => {
  const p1 = F.planCheckins(four, times(true, false))
  eq(p1.checkins.map((c) => [c.id, c.ideas.length, c.time]), [['evening', 4, '20:30']], 'evenings only: all four in the evening')
  ok(F.joinSentence(p1) === 'All four join the evening check-in. You can move any of them later.', `the artboard's line (${F.joinSentence(p1)})`)
  const p2 = F.planCheckins([...four, by.sleep, by.weight], times(true, true))
  eq(p2.checkins.map((c) => [c.id, c.ideas.map((i) => i.key)]), [['evening', ['running', 'water', 'mood', 'reading']], ['morning', ['sleep', 'weight']]], 'both: each idea to its own slot')
  ok(F.joinSentence(p2) === 'Sleep and Weight join the morning check-in. The other four join the evening one. You can move any of them later.', F.joinSentence(p2))
  const p3 = F.planCheckins(four, times(true, true))
  eq(p3.checkins.map((c) => c.id), ['evening'], 'both on, nothing for the morning: one check-in')
  const p4 = F.planCheckins([by.sleep], times(false, true))
  ok(F.joinSentence(p4) === 'Sleep joins the morning check-in. You can move it later.', F.joinSentence(p4))
  const p5 = F.planCheckins(four, times(false, false))
  ok(!p5.checkins.length && F.joinSentence(p5) === 'No check-in for now. Each one logs in one tap from Trackers.', 'none: Trackers logs each one (D-15)')
  const p6 = F.planCheckins([...four, by.bluesky], times(true, false))
  ok(F.joinSentence(p6) === 'All four join the evening check-in. Bluesky posts stays on Trackers. You can move any of them later.', F.joinSentence(p6))
  ok(F.joinSentence(F.planCheckins([], times(true, false))) === '', 'nothing picked, no line')
  ok(F.joinSentence(F.planCheckins([by.water, by.mood], times(true, false))).startsWith('Both join'), 'two: "Both join"')
  for (const p of [p1, p2, p3, p4, p5, p6]) ok(!EM_DASH.test(F.joinSentence(p)), 'no em dash')
})

group('plan · First check-in and the count', () => {
  const p = F.planCheckins(four, times(true, false))
  eq(F.firstCheckin(p, new Date(2026, 9, 18, 20, 20)), { id: 'evening', count: 4, sub: '4 questions, about a minute' }, 'D0b: "4 questions, about a minute"')
  const both = F.planCheckins([...four, by.sleep, by.weight], times(true, true))
  ok(F.firstCheckin(both, new Date(2026, 9, 18, 8, 0)).id === 'morning' && F.firstCheckin(both, new Date(2026, 9, 18, 14, 0)).id === 'evening', 'the morning one before noon, the evening after')
  ok(F.firstCheckin(F.planCheckins([by.sleep], times(false, true)), new Date(2026, 9, 18, 20, 0)).sub === 'One question, under a minute', 'one question')
  ok(F.firstCheckin(F.planCheckins(four, times(false, false))) === null, 'no check-in, nothing to open')
  const cfg = { value: { checkins: [{ id: 'evening', name: 'Evening', trackers: ['at://me/a', 'at://me/b', 'at://me/c'] }] } }
  const replay = F.planCheckins([by.running], times(true, false))
  eq(F.plannedCounts(replay, {}, cfg), { evening: 4 }, 'a replay adding Running to a three-tracker evening asks four')
  ok(F.firstCheckin(replay, new Date(2026, 9, 18, 20, 20), { counts: F.plannedCounts(replay, {}, cfg) }).sub === '4 questions, about a minute', 'and says so')
  ok(F.plannedCounts(replay, { 'idea:running': 'at://me/b' }, cfg).evening === 3, 'a tracker it already asks counts once')
  ok(F.pickedWords(4) === '4 picked' && F.pickedWords(0) === 'Nothing picked yet', 'the foot’s count')
})

group('plan · who sees each one', () => {
  ok(F.startVisibility(by.running, 'public') === 'public' && F.startVisibility(by.running, 'unlisted') === 'unlisted', 'an ordinary one starts as the account says (D-6)')
  for (const def of ['public', 'unlisted']) ok([by.mood, by.weight, by.sleep, I.customIdea('migraines')].every((i) => F.startVisibility(i, def) === null), `a health one starts on nothing, whatever the default (${def}, D-35)`)
  const rhr = I.ideaIndex().get('preset:athlete-rhr')
  ok(F.startVisibility(rhr, 'public') === null, 'More ideas’ Resting heart rate too')
  const picks = [by.sleep, by.running, by.mood]
  const said = { 'idea:mood': 'unlisted' }
  const visOf = (i) => said[i.id] || F.startVisibility(i, 'public')
  eq(F.stillToPick(picks, visOf).map((i) => i.key), ['sleep'], 'finishing waits for the ones nobody has answered')
  eq(F.stillToPick(picks, visOf, (i) => i === by.sleep), [], 'never for one a replay already tracks')
  ok(![...I.ideaIndex().values()].some((i) => H.hasOpenHeart(i.preset)), 'no idea is a workout with heart rate, which this step couldn’t ask about')
})

// A private space (2027-01-01): the third choice on D0b where spaces work.
group('plan · a private space, where spaces work', () => {
  const SPACE = buildSpaceUri('did:plc:me', 'app.ethogram.personal', 'self')
  const books = { id: 'app:books', label: 'Books', asked: false, preset: { substrate: 'number', inputMethod: 'value', name: 'Books', icon: '📚', connection: LIB.libraryConnection('books') } }
  const films = { id: 'app:films', label: 'Films', asked: false, preset: { substrate: 'number', inputMethod: 'value', name: 'Films', icon: '🎬', connection: LIB.libraryConnection('films') } }
  // Who is offered it.
  eq([...I.ideaIndex().values()].filter((i) => !F.spaceOffered(i)).map((i) => i.id), ['idea:books', 'idea:films', 'preset:coffee-brews'], 'every idea may be kept in one, but the Books and Films chips and Coffee brews')
  ok(!F.spaceOffered(books) && !F.spaceOffered(films) && !F.spaceOffered(null), 'never Books or Films: their records are public in their apps (D-31)')
  eq(F.whoChoices(by.mood, { spaces: true }), ['public', 'unlisted', 'space'], 'the third choice, last')
  eq([F.whoChoices(by.mood), F.whoChoices(by.mood, { spaces: false }), F.whoChoices(books, { spaces: true })], [['public', 'unlisted'], ['public', 'unlisted'], ['public', 'unlisted']], 'not where spaces don’t work, nor for Books')
  // What a choice comes to.
  const on = { spaces: true }
  eq([F.visibilityFor(by.running, 'space', 'public', on), F.visibilityFor(by.mood, 'space', 'public', on)], ['space', 'space'], 'chosen, it is the answer, a health one’s too')
  eq([F.visibilityFor(by.running, undefined, 'public', on), F.visibilityFor(by.mood, undefined, 'public', on), F.visibilityFor(by.running, 'unlisted', 'public', on)], ['public', null, 'unlisted'], 'nothing chosen starts as before; the other two as chosen')
  eq([F.visibilityFor(by.running, 'space', 'public'), F.visibilityFor(by.mood, 'space', 'unlisted', { spaces: false }), F.visibilityFor(books, 'space', 'public', on)], [null, null, null], 'chosen where it isn’t offered any more: asked again, never the Public it would have started on')
  eq(F.stillToPick([by.running, by.mood], (i) => F.visibilityFor(i, 'space', 'public')).map((i) => i.key), ['running', 'mood'], 'and Finish waits for it')
  // Where a private check-in can't be kept, no check-in asks about one.
  const apart = (...keys) => ({ inSpace: (i) => keys.includes(i.key) })
  const p1 = F.planCheckins([by.running, by.mood], times(true, false), apart('mood'))
  eq([p1.checkins.map((c) => c.ideas.map((i) => i.key)), p1.apart.map((i) => i.key), p1.askable.map((i) => i.key)], [[['running']], ['mood'], ['running']], 'the private one is apart, in no check-in')
  eq(F.joinSentence(p1), 'Running joins the evening check-in. You can move it later. Mood stays on Trackers: a public check-in can’t ask about a private tracker.', 'said last, with its reason')
  eq(F.firstCheckin(p1, new Date(2026, 9, 18, 20, 20)), { id: 'evening', count: 1, sub: 'One question, under a minute' }, 'First check-in counts only what it asks')
  const p2 = F.planCheckins([by.mood, by.sleep], times(true, true), apart('mood', 'sleep'))
  eq([p2.checkins.length, F.firstCheckin(p2)], [0, null], 'all private: no check-in to make or open')
  eq(F.joinSentence(p2), 'Mood and Sleep stay on Trackers: a public check-in can’t ask about a private tracker.', 'and the line says why')
  const p3 = F.planCheckins([...four, by.bluesky, by.sleep], times(true, false), apart('sleep'))
  eq(F.joinSentence(p3), 'All four join the evening check-in. Bluesky posts stays on Trackers. You can move any of them later. Sleep stays on Trackers: a public check-in can’t ask about a private tracker.', 'after what counts itself')
  const p4 = F.planCheckins([by.sleep, by.weight, by.running], times(true, true), apart('sleep', 'weight'))
  eq(p4.checkins.map((c) => [c.id, c.ideas.map((i) => i.key)]), [['evening', ['running']]], 'the morning ones private: nothing left for a Morning')
  const p5 = F.planCheckins([by.running, by.mood], times(false, false), apart('mood'))
  eq(F.joinSentence(p5), 'No check-in for now. Each one logs in one tap from Trackers.', 'no check-in at all: that line covers it')
  const five = ['running', 'water', 'mood', 'reading', 'sleep'].map((k) => by[k])
  ok(F.joinSentence(F.planCheckins(five, times(true, false), apart('running', 'water', 'mood', 'reading', 'sleep'))).startsWith('Five of them stay on Trackers: '), 'past three, a count')
  eq(F.planCheckins(four, times(true, false)).apart, [], 'none private: apart is empty, and the plan is as it was')
  eq(F.checkinWrites(p1, { 'idea:running': 'at://me/n/run', 'idea:mood': buildSpaceRecordUri(SPACE, 'did:plc:me', 'app.ethogram.number', 'mood') }, null).map((w) => w.trackers), [['at://me/n/run']], 'and a check-in write never names it')
  eq(F.checkinWrites(F.planCheckins([by.mood], times(true, false)), { 'idea:mood': buildSpaceRecordUri(SPACE, 'did:plc:me', 'app.ethogram.number', 'mood') }, null), [], 'even when the plan was wrong about it')
  // Where it can (D-50), one makes its check-in private with it.
  const MOOD = buildSpaceRecordUri(SPACE, 'did:plc:me', 'app.ethogram.number', 'mood')
  const keeps = (...keys) => ({ ...apart(...keys), privateOk: true })
  const q1 = F.planCheckins([by.running, by.mood], times(true, false), keeps('mood'))
  eq([q1.checkins.map((c) => [c.ideas.map((i) => i.key), c.private]), q1.apart], [[[['running', 'mood'], true]], []], 'asked with the public ones, by a private check-in')
  eq(F.joinSentence(q1), 'Both join the evening check-in. You can move any of them later. Mood is private, so the evening check-in is too.', F.joinSentence(q1))
  eq(F.checkinWrites(q1, { 'idea:running': 'at://me/n/run', 'idea:mood': MOOD }, null).map((w) => [w.private, w.trackers]), [[true, ['at://me/n/run', MOOD]]], 'and made so')
  const q2 = F.planCheckins([...four.slice(0, 1), by.sleep, by.mood], times(true, true), keeps('sleep'))
  eq(q2.checkins.map((c) => [c.id, !!c.private]), [['evening', false], ['morning', true]], 'only the one that asks it')
  ok(F.joinSentence(q2).endsWith('Sleep is private, so the morning check-in is too.'), F.joinSentence(q2))
  const q3 = F.planCheckins([by.mood, by.sleep], times(true, true), keeps('mood', 'sleep'))
  ok(F.joinSentence(q3).endsWith('Mood and Sleep are private, so both check-ins are too.') || F.joinSentence(q3).endsWith('Sleep and Mood are private, so both check-ins are too.'), F.joinSentence(q3))
  const had = (more) => ({ value: { checkins: [{ id: 'evening', name: 'Evening', trackers: ['at://me/n/x'], schedule: { kind: 'times' }, ...more }] } })
  const q4 = F.planCheckins([by.running, by.mood], times(true, false), { ...keeps('mood'), config: had({}) })
  eq([q4.checkins[0].private, q4.apart.map((i) => i.key)], [undefined, ['mood']], 'a replay never makes the public Evening it has private')
  const q5 = F.planCheckins([by.mood], times(true, false), { ...keeps('mood'), config: had({ private: true }) })
  eq(F.checkinWrites(q5, { 'idea:mood': MOOD }, had({ private: true }))[0].trackers, ['at://me/n/x', MOOD], 'one already private takes it')
  eq(F.planCheckins([by.mood], times(true, false), { inSpace: () => 'group', privateOk: true }).apart.length, 1, 'one in a group’s space is asked by none')
  eq(F.joinSentence(F.planCheckins([by.mood], times(false, false), keeps('mood'))), 'No check-in for now. Each one logs in one tap from Trackers.', 'and with no check-in there is nothing to say')
  // What is made.
  const now = new Date(2026, 9, 18, 20, 20)
  const vis = { 'idea:running': 'public', 'idea:mood': 'space', 'idea:strength': 'space' }
  const items = F.seedItemsFor([by.running, by.mood, by.strength], vis, { now, space: SPACE })
  eq(items.map((x) => [x.id, x.space || null, x.fields.visibility]), [['idea:running', null, 'public'], ['idea:mood', SPACE, 'unlisted'], ['idea:strength', SPACE, 'unlisted']], 'a private one carries the space, and is never stamped Public')
  ok(!('space' in items[0]), 'the others carry none')
  ok(items[2].fields.fields.every((f) => !('visibility' in f)) && items[1].fields.prompt === 'How was today, overall?', 'its fields are the idea’s, built as for a space')
  eq(JSON.stringify(F.seedItemsFor([by.running], vis, { now, space: SPACE })), JSON.stringify(F.seedItemsFor([by.running], vis, { now })), 'a public one is made the same with or without a space to hand')
  eq(F.seedItemsFor([by.running, by.mood, by.strength], vis, { now }).map((x) => x.id), ['idea:running'], 'with no space to go to, a private one is left out: never made in the public repo')
  for (const bad of ['at://did:plc:me/app.ethogram.number/x', buildSpaceUri('did:plc:me', 'app.ethogram.group', '3kgroup'), 'personal', true]) eq(F.seedItemsFor([by.mood], vis, { now, space: bad }), [], `nor into anything but the personal space (${bad})`)
  eq(F.seedItemsFor([books, by.mood], { 'app:books': 'space', 'idea:mood': 'space' }, { now, space: SPACE }).map((x) => x.id), ['idea:mood'], 'nor Books, whatever was asked')
  const songs = { id: 'app:music', label: 'Songs played', asked: false, suggestion: true, past: 30, preset: { substrate: 'number', inputMethod: 'value', name: 'Songs played', icon: '🎵', connection: { collection: 'fm.teal.feed.play', metric: 'count', dateField: 'playedTime' } } }
  const [song] = F.seedItemsFor([songs], { 'app:music': 'space' }, { now, space: SPACE })
  ok(song?.space === SPACE && song.fields.connection?.collection === 'fm.teal.feed.play', 'one that counts another app’s records may be kept in one')
  // The words.
  ok(/^A private space /.test(F.SPACE_MEANS) && !/encrypt/i.test(F.SPACE_MEANS) && !EM_DASH.test(F.SPACE_MEANS), 'what it means, leaving "encrypted" to the one sentence that follows it')
  for (const p of [p1, p2, p3, p4, p5, q1, q2, q3]) ok(!EM_DASH.test(F.joinSentence(p)), 'no em dash')
})

// The owner, from a phone shot of the step with Books alone (2027-01-01): no
// third choice and no reason, and a line about public check-ins where none
// was being made. And a check-in's own Who can see it, which its settings
// had and first run didn't (D-50: "when it is made or later").
group('plan · who can see each check-in it makes, and Books’ reason', () => {
  const lib = (id, label, icon) => ({ id: `app:${id}`, label, asked: false, preset: { substrate: 'number', inputMethod: 'value', name: label, icon, connection: LIB.libraryConnection(id) } })
  const books = lib('books', 'Books', '📚')
  const films = lib('films', 'Films', '🎬')
  const apart = (...keys) => ({ inSpace: (i) => keys.includes(i.key) })
  const keeps = (more = {}) => ({ privateOk: true, ...more })
  const had = (more) => ({ value: { checkins: [{ id: 'evening', name: 'Evening', trackers: ['at://me/n/x'], schedule: { kind: 'times' }, ...more }] } })
  const shape = (p) => p.checkins.map((c) => [c.id, c.who, c.choices, !!c.private])
  const uris = Object.fromEntries(four.map((i) => [i.id, `at://me/n/${i.key}`]))
  const MIXED = 'Anyone can see when you do a public check-in and what you skip. The times you set aren’t public.'

  // Where a private check-in can't be kept, nothing is asked and it is Public, as before.
  const p0 = F.planCheckins(four, times(true, false))
  eq(shape(p0), [['evening', 'public', [], false]], 'no menu where it can’t be kept')
  eq([F.checkinRows(p0), F.checkinsToPick(p0)], [[], []], 'so no row, and nothing to wait for')
  // Where it can, each new check-in has the menu, Public until said.
  const a = F.planCheckins(four, times(true, false), keeps())
  eq(shape(a), [['evening', 'public', ['public', 'space'], false]], 'a new one: Public or A private space')
  eq(F.checkinRows(a), [{ id: 'evening', label: 'Evening check-in', who: 'public', choices: ['public', 'space'], locked: false }], 'its row')
  eq(F.checkinWrites(a, uris, null).map((w) => [w.op, 'private' in w, w.trackers.length]), [['create', false, 4]], 'made public')
  const b = F.planCheckins(four, times(true, false), keeps({ chosen: { evening: 'space' } }))
  eq(shape(b), [['evening', 'space', ['public', 'space'], true]], 'said private, it is')
  ok(!('because' in b.checkins[0]) && b.apart.length === 0, 'with no pick to blame, and every pick still in it')
  eq(F.joinSentence(b), F.joinSentence(a), 'the sentence under the times is the same: the menu says it')
  eq(F.checkinWrites(b, uris, null).map((w) => [w.op, w.private, w.trackers]), [['create', true, four.map((i) => uris[i.id])]], 'made private, asking the public trackers all the same')
  eq(shape(F.planCheckins(four, times(true, false), keeps({ chosen: { evening: 'public' } }))), shape(a), 'said Public is Public')
  eq(shape(F.planCheckins(four, times(true, false), keeps({ chosen: { evening: 'nonsense', morning: 'space' } }))), shape(a), 'anything else, or another check-in’s answer, is nothing said')
  const two = F.planCheckins([...four, by.sleep], times(true, true), keeps({ chosen: { morning: 'space' } }))
  eq(shape(two), [['evening', 'public', ['public', 'space'], false], ['morning', 'space', ['public', 'space'], true]], 'each check-in for itself')
  eq(F.checkinRows(two).map((r) => r.label), ['Evening check-in', 'Morning check-in'], 'a row each')
  // A private pick decides it: A private space alone, locked.
  const c = F.planCheckins([by.running, by.mood], times(true, false), keeps(apart('mood')))
  eq(shape(c), [['evening', 'space', ['space'], true]], 'a private pick in it: private, with nothing else to choose')
  eq([F.checkinRows(c)[0].locked, c.checkins[0].because.map((i) => i.key)], [true, ['mood']], 'locked, and the plan says by which pick')
  ok(F.joinSentence(c).endsWith('Mood is private, so the evening check-in is too.'), 'the sentence gives the reason')
  eq(shape(F.planCheckins([by.running, by.mood], times(true, false), keeps({ ...apart('mood'), chosen: { evening: 'public' } }))), shape(c), 'Public said earlier doesn’t undo it')
  eq(F.planCheckins([by.running, by.mood], times(true, false), keeps({ ...apart('mood'), chosen: { evening: 'space' } })).checkins[0].because.map((i) => i.key), ['mood'], 'said private too: the reason stands')
  // One the account already has stays as it is (a replay).
  eq(shape(F.planCheckins([by.running], times(true, false), keeps({ config: had({}), chosen: { evening: 'space' } }))), [['evening', 'public', [], false]], 'a public Evening it has is never made private here')
  eq(shape(F.planCheckins([by.running], times(true, false), keeps({ config: had({ private: true }) }))), [['evening', 'space', [], true]], 'a private one stays private, with no menu')
  eq(F.checkinWrites(F.planCheckins([by.running], times(true, false), keeps({ config: had({}), chosen: { evening: 'space' } })), uris, had({})).map((w) => [w.op, 'private' in w]), [['update', false]], 'and is only added to')
  // Said private where that can't be kept any more: asked again, never made Public.
  const f = F.planCheckins(four, times(true, false), { chosen: { evening: 'space' } })
  eq(shape(f), [['evening', null, ['public'], false]], 'nobody’s answer any more')
  eq([F.checkinsToPick(f), F.checkinRows(f)], [[{ id: 'evening', label: 'the evening check-in' }], [{ id: 'evening', label: 'Evening check-in', who: null, choices: ['public'], locked: false }]], 'Finish waits, and the row asks with what is left')
  eq(H.pickEachWords(F.checkinsToPick(f).map((x) => x.label)), 'Pick who can see the evening check-in to go on.', 'in the foot’s words')
  eq(H.pickEachWords([...F.checkinsToPick(f), by.mood].map((x) => x.label)), 'Pick who can see the evening check-in and Mood to go on.', 'with a pick beside it')
  eq([F.checkinsToPick(a), F.checkinsToPick(b), F.checkinsToPick(c), F.checkinsToPick(null)], [[], [], [], []], 'otherwise nothing waits')

  // What anyone can see of them: only of check-ins the plan makes or adds to.
  eq([F.checkinsLine(p0), F.checkinsLine(a)], [CS.PRIVACY_LINE, CS.PRIVACY_LINE], 'a public one: the check-in records’ own sentence')
  eq([F.checkinsLine(b), F.checkinsLine(c)], ['', ''], 'private, by its menu or by a pick: nothing anyone can see')
  eq(F.checkinsLine(two), MIXED, 'one of each: about the public one alone')
  eq(F.checkinsLine(F.planCheckins([by.running], times(true, false), keeps({ config: had({ private: true }) }))), '', 'a private one it adds to')
  const alone = F.planCheckins([books], times(true, false), keeps())
  eq([alone.checkins.length, F.joinSentence(alone), F.checkinsLine(alone), F.checkinRows(alone)], [0, 'Books stays on Trackers, with nothing for a check-in to ask.', '', []], 'Books alone under a ticked time: no check-in is made, so no line about one and no row')
  eq([F.checkinsLine(F.planCheckins(four, times(false, false))), F.checkinsLine(F.planCheckins([by.mood], times(true, false), apart('mood'))), F.checkinsLine(F.planCheckins([], times(true, true))), F.checkinsLine(null)], ['', '', '', ''], 'nor with no time ticked, a private pick no check-in can ask, or nothing picked')

  // The lock line over the menus, by what they are.
  const BOTH = 'A private space keeps it to only you. A tracker can’t be moved out of one later.'
  eq([F.spaceMeans({ trackers: true }), F.spaceMeans({ trackers: true, checkins: true }), F.spaceMeans({ checkins: true }), F.spaceMeans({}), F.spaceMeans()], [F.SPACE_MEANS, BOTH, 'A private space keeps it to only you.', '', ''], 'a check-in can be made public again, so only a tracker is said to stay')
  for (const line of [BOTH, F.spaceMeans({ checkins: true })]) ok(/^A private space /.test(line) && !/encrypt/i.test(line) && !EM_DASH.test(line) && line !== SPACE_COPY.notEncrypted, 'leaving "encrypted" to the sentence that follows it')

  // Why Books and Films have no third word, said where the others do.
  const on = { spaces: true }
  eq(F.libraryLockLine([books], on), 'Books can’t go in a private space: it’s kept in Bookhive, where anyone can see it.', 'Books')
  eq(F.libraryLockLine([by.mood, films, by.running], on), 'Films can’t go in a private space: it’s kept in Popfeed, where anyone can see it.', 'Films, among others')
  eq(F.libraryLockLine([books, films], on), 'Books and Films can’t go in a private space: they’re kept in Bookhive and Popfeed, where anyone can see them.', 'both')
  eq([F.libraryLockLine([books]), F.libraryLockLine([books], { spaces: false }), F.libraryLockLine([by.mood, by.running], on), F.libraryLockLine([], on), F.libraryLockLine(null, on)], ['', '', '', '', ''], 'nothing where no menu has the word, or with neither picked')
  ok([books, films].every((i) => !F.whoChoices(i, on).includes('space')) && F.libraryLockLine([books, films], on) !== '', 'every pick whose menu lacks the word where spaces work has its reason')
  for (const l of [F.libraryLockLine([books], on), F.libraryLockLine([books, films], on)]) ok(!EM_DASH.test(l) && !/encrypt/i.test(l), 'no em dash')
})

group('plan · seed items through the New tracker producer', () => {
  const now = new Date(2026, 9, 18, 20, 20)
  // Every tracker first run makes has an emoji (D-37): the idea's own, a
  // typed idea's from its words, else its kind's.
  {
    const everything = [...I.ideaIndex().values()]
    const made = F.seedItemsFor(everything, {}, { now })
    eq(made.length, everything.length, 'every idea seeds a tracker')
    eq(made.filter((x) => !G.emojiOf(x.fields.icon)).map((x) => x.fields.name), [], 'every idea has an emoji')
    eq(made.filter((x) => G.emojiOf(x.fields.icon) !== x.fields.icon).map((x) => x.fields.name), [], 'and it is one emoji, whole')
    const iconOf = (id) => made.find((x) => x.id === id)?.fields.icon
    eq([iconOf('idea:running'), iconOf('idea:water'), iconOf('idea:guitar'), iconOf('idea:bluesky')], ['🏃', '💧', '🎸', '🦋'], 'an idea keeps its own emoji')
    const typed = F.seedItemsFor([I.customIdea('guitar'), I.customIdea('zzqx'), I.customIdea('the of and')], {}, { now })
    eq(typed.map((x) => x.fields.icon), ['🎸', G.GLYPH_EMOJI.yesNo, G.GLYPH_EMOJI.yesNo], 'a typed idea takes the emoji its words point at, else its kind’s')
  }
  const items = F.seedItemsFor([...four, by.bluesky, by.weight, by.running], { 'idea:running': 'public', 'idea:mood': 'unlisted' }, { now, skip: new Set(['idea:reading']) })
  eq(items.map((x) => x.id), ['idea:running', 'idea:water', 'idea:mood', 'idea:bluesky', 'idea:weight'], 'in pick order, each once, skipping what exists')
  const get = (id) => items.find((x) => x.id === id).fields
  ok(get('idea:running').visibility === 'public' && get('idea:mood').visibility === 'unlisted', 'the chosen visibility is written')
  ok(get('idea:water').visibility === undefined, 'no choice leaves it to createTracker (the account default)')
  {
    // Running is a workout (D-60): no question of its own, no heart rate,
    // and a goal for the year on its distance. 18 October: 75 of 365 days
    // are left, 500 km × 75/365 = 102.7, so 100 km by 31 December.
    const run = get('idea:running')
    ok(run.entryMode === 'workout' && run.sport === 'run' && !run.prompt, 'Running: a run workout, asked in the sport’s words')
    eq(run.fields.map((f) => f.key), ['distance', 'moving', 'elevation'], 'with no heart rate column to ask about')
    eq(run.goal, { type: 'reach', basis: 'field', aggregation: 'sum', direction: 'increase', key: 'distance', targetValue: 100000000, startDate: '2026-10-18T12:00:00.000Z', deadline: '2026-12-31T12:00:00.000Z' }, 'and the year’s 500 km as 100 km by 31 December')
    eq(run.metrics.length, 4, 'its sport’s four metrics')
  }
  eq(get('idea:mood').rating, { min: 1, max: 5, labels: ['Awful', 'Low', 'Okay', 'Good', 'Great'] }, 'Mood: five words')
  ok(get('idea:bluesky').connection?.collection === 'app.bsky.feed.post' && get('idea:bluesky').connection.connectedAt === now.toISOString(), 'Bluesky posts counts from now on')
  ok(items.every((x) => x.fields.name && !x.fields.$type && !x.fields.createdAt), 'fields only; createTracker stamps the rest')
})

// Units (D-24, D-25, P8.1): Running's distance, Weight and Strength
// training's weight measure. Whoever makes them, the record holds the base
// unit (metres, grams) at the dimension's scale and neither system pins
// anything (km and mi are each system's own). A goal for the year is a round
// figure where its owner reads it: 100 km, or 64 mi (500 km is 310.7 mi,
// × 75/365 = 63.8). An amount with quick picks (none in the catalogue now:
// `kmIdea`, the Running chip as it was) stores them in metres, their labels
// as written.
group('plan · the ideas that measure, on both systems', () => {
  const now = new Date(2026, 9, 18, 20, 20)
  try {
    for (const system of ['metric', 'imperial']) {
      U.setUnitsViewer({ system })
      const kmIdea = { id: 'idea:km', label: 'Kilometres', slot: 'evening', asked: true, preset: { substrate: 'number', inputMethod: 'value', name: 'Kilometres', icon: '🏃', dimension: 'distance', unit: 'km', presets: [{ id: 'easy', label: '5 km', value: 5, op: 'set' }, { id: 'long', label: '10 km', value: 10, op: 'set' }] } }
      const items = F.seedItemsFor([by.running, by.weight, by.strength, by.steps, by.sleep, kmIdea], {}, { now })
      const get = (id) => items.find((x) => x.id === id).fields
      const dist = get('idea:running').fields.find((f) => f.key === 'distance')
      ok(dist.dimension === 'distance' && dist.unit === 'm' && dist.scale === 3 && !('unitOverride' in dist), `${system}: Running’s distance is in metres at 3 places, no pin (${JSON.stringify(dist)})`)
      eq(get('idea:running').goal.targetValue, system === 'metric' ? 100000000 : 102998016, `${system}: its goal is ${system === 'metric' ? '100 km' : '64 mi'}, in metres`)
      const run = get('idea:km')
      ok(run.dimension === 'distance' && run.unit === 'm' && run.scale === 3 && !('unitOverride' in run), `${system}: an amount of km is a distance in metres at 3 places, no pin (${JSON.stringify(run)})`)
      eq(run.presets.map((p) => p.value), [5000000, 10000000], `${system}: its picks are 5 and 10 km, stored in metres`)
      eq(run.presets.map((p) => p.label), ['5 km', '10 km'], `${system}: their labels stay as written (D-25)`)
      const w = get('idea:weight')
      ok(w.dimension === 'mass' && w.unit === 'g' && w.scale === 1 && !('unitOverride' in w), `${system}: Weight is a mass in grams at 1 place (${JSON.stringify(w)})`)
      const wo = get('idea:strength')
      const col = wo.fields.find((f) => f.key === 'weight')
      ok(col.dimension === 'mass' && col.unit === 'g' && col.scale === 1 && !('unitOverride' in col), `${system}: Strength training's weight column is a mass (${JSON.stringify(col)})`)
      ok(wo.fields.filter((f) => f.key !== 'weight').every((f) => !('dimension' in f)), `${system}: its other columns don't measure`)
      eq(wo.rollups, [{ key: 'volume', expr: 'sets * reps * weight', label: 'Volume', dimension: 'mass', unit: 'g' }], `${system}: its volume is a mass too`)
      ok(!('dimension' in get('idea:steps')) && get('idea:steps').unit === 'steps', `${system}: Steps keeps its own word`)
      ok(!('dimension' in get('idea:sleep')) && get('idea:sleep').unit === 'hrs' && get('idea:sleep').scale === 1, `${system}: Sleep keeps hours`)
    }
  } finally {
    U.setUnitsViewer({ system: null })
  }
})

group('plan · check-in writes never make a second Evening', () => {
  const p = F.planCheckins([...four, by.sleep], times(true, true))
  const uris = { 'idea:running': 'at://me/n/run', 'idea:water': 'at://me/n/water', 'idea:mood': 'at://me/n/mood', 'idea:reading': 'at://me/t/read', 'idea:sleep': 'at://me/n/sleep' }
  eq(F.checkinWrites(p, uris, null).map((w) => [w.op, w.id, w.trackers.length, w.time]), [['create', 'evening', 4, '20:30'], ['create', 'morning', 1, '07:00']], 'first run: create both')
  const cfg = { value: { checkins: [{ id: 'evening', name: 'Evening', trackers: ['at://me/n/water', 'at://me/n/old'] }] } }
  const w = F.checkinWrites(p, uris, cfg)
  eq(w[0], { op: 'update', planId: 'evening', id: 'evening', name: 'Evening', time: '20:30', trackers: ['at://me/n/water', 'at://me/n/old', 'at://me/n/run', 'at://me/n/mood', 'at://me/t/read'], added: 3 }, 'a replay extends the evening it has')
  const named = F.checkinWrites(p, uris, { value: { checkins: [{ id: 'abc123', name: ' morning ', trackers: [] }] } })
  ok(named[1].op === 'update' && named[1].id === 'abc123', 'matched by name too')
  ok(F.checkinWrites(p, {}, null).length === 0, 'nothing created, nothing to ask: no check-in')
})

group('plan · a replay knows what it already tracks', () => {
  const trackers = [
    { substrate: 'number', uri: 'at://me/n/1', value: { name: ' water ' } },
    { substrate: 'number', uri: 'at://me/n/2', value: { name: 'Mood', archivedAt: '2026-01-01T00:00:00Z' } },
    { substrate: 'list', uri: 'at://me/l/3', value: { name: 'Running' } },
  ]
  ok(F.alreadyTracking(by.water, trackers)?.uri === 'at://me/n/1', 'same name and kind')
  ok(F.alreadyTracking(by.mood, trackers) === null, 'an archived one doesn’t count')
  ok(F.alreadyTracking(by.running, trackers) === null, 'another kind under the same name doesn’t count')
})

group('ideas · typed words find the chip they name', () => {
  const index = I.ideaIndex()
  ok(I.findIdea('water', index)?.id === 'idea:water' && I.findIdea('  WATER ', index)?.id === 'idea:water', '"water" is the Water chip, whatever the case and spaces')
  ok(I.findIdea('guitar   practice', index)?.id === 'idea:guitar', 'two words, one chip')
  ok(I.findIdea('pottery', index) === null && I.findIdea('', index) === null, 'something new, or nothing, finds no chip')
  const c = I.customIdea('Pottery')
  ok(I.findIdea('pottery', I.ideaIndex([c]))?.id === c.id, 'a typed idea is found again, so it is never added twice')
})

group('plan · a replay starts from the check-ins it has', () => {
  const dev = (map) => (id) => ({ times: map[id] || [] })
  eq(F.startTimes(null, dev({})), { evening: { on: true, time: '20:30' }, morning: { on: false, time: '07:00' } }, 'first run: Evenings at 20:30, Mornings off at 07:00')
  const both = { value: { checkins: [{ id: 'evening', name: 'Evening', trackers: [], schedule: { kind: 'times', count: 1 } }, { id: 'm1', name: 'Morning', trackers: [], schedule: { kind: 'times', count: 1 } }] } }
  eq(F.startTimes(both, dev({ evening: ['21:15'], m1: ['06:45'] })), { evening: { on: true, time: '21:15' }, morning: { on: true, time: '06:45' } }, 'both exist: both ticked at this device’s times (the Morning matched by name)')
  const onlyMorning = { value: { checkins: [{ id: 'morning', name: 'Morning', trackers: [], schedule: { kind: 'times', count: 1 } }] } }
  eq(F.startTimes(onlyMorning, dev({})), { evening: { on: false, time: '20:30' }, morning: { on: true, time: '07:00' } }, 'only a Morning: that one ticked, no device times means the default')
  const randomEvening = { value: { checkins: [{ id: 'evening', name: 'Evening', trackers: [], schedule: { kind: 'random', count: 3 } }] } }
  ok(F.startTimes(randomEvening, dev({ evening: ['11:00'] })).evening.time === '20:30', 'a random Evening lends no time')
  ok(F.existingCheckin(both, 'morning')?.id === 'm1' && F.existingCheckin(null, 'evening') === null, 'existingCheckin matches as checkinWrites does')
  // A replay with Sleep and Running, both boxes on: Sleep goes to the Morning it has.
  const plan = F.planCheckins([by.sleep, by.running], F.startTimes(both, dev({})))
  eq(plan.checkins.map((c) => [c.id, c.ideas.map((i) => i.key)]), [['evening', ['running']], ['morning', ['sleep']]], 'morning ideas join the Morning the account has')
})

group('plan · this device’s times only when they change', () => {
  const times = { id: 'evening', name: 'Evening', schedule: { kind: 'times', count: 2 } }
  eq(F.deviceTimesWrite({ op: 'create', time: '20:30' }, null, []), ['20:30'], 'a new check-in gets its time')
  ok(F.deviceTimesWrite({ op: 'update', time: '12:00' }, times, ['12:00', '20:30']) === null, 'an untouched time writes nothing (both times kept)')
  eq(F.deviceTimesWrite({ op: 'update', time: '12:30' }, times, ['12:00', '20:30']), ['12:30', '20:30'], 'a changed time replaces only the first')
  eq(F.deviceTimesWrite({ op: 'update', time: '20:30' }, times, []), ['20:30'], 'a times check-in with none on this device gets the one shown')
  ok(F.deviceTimesWrite({ op: 'update', time: '20:30' }, { id: 'x', schedule: { kind: 'random' } }, []) === null, 'a random check-in gets no times')
  ok(F.deviceTimesWrite({ op: 'update', time: '20:30' }, { id: 'x', schedule: { kind: 'anytime' } }, ['09:00']) === null, 'nor an anytime one')
})

{
  const agent = (fn) => ({ com: { atproto: { repo: { getRecord: fn } } } })
  const err = (props) => Object.assign(new Error(props.message || 'x'), props)
  const results = await Promise.all([
    P.probeBskyProfile(agent(async () => ({ data: { value: { displayName: 'Alex' } } })), 'did:plc:a'),
    P.probeBskyProfile(agent(async () => { throw err({ code: 'RecordNotFound', status: 400, message: 'Could not locate record' }) }), 'did:plc:a'),
    P.probeBskyProfile(agent(async () => { throw err({ status: 502, message: 'Proxy call failed (502)' }) }), 'did:plc:a'),
    P.probeBskyProfile(agent(async () => ({ data: {} })), 'did:plc:a'),
    P.probeBskyProfile(agent(async () => { throw new TypeError('Failed to fetch') }), 'did:plc:a'),
    P.probeBskyProfile(null, 'did:plc:a'),
  ])
  group('profile · the probe tells absent from failed', () => {
    ok(results[0].status === 'found' && results[0].record.displayName === 'Alex', 'a profile is found')
    ok(results[1].status === 'absent', 'RecordNotFound is "no profile"')
    ok(results.slice(2).every((r) => r.status === 'failed'), 'a 5xx, an answer with no record in it, a network error or no agent is "couldn’t check", never "no profile"')
  })
}

group('profile · Start fresh writes only what was typed', () => {
  const draft = { displayName: 'Alex Rivera', description: 'Runs on Sundays' }
  eq(P.profileWrite('sync', draft, { name: true, bio: true }), { displayName: '', description: '' }, 'Use Bluesky writes nothing')
  eq(P.profileWrite('import', draft, {}), draft, 'Import and edit writes the copy')
  eq(P.profileWrite('fresh', draft, {}), { displayName: '', description: '' }, 'fresh, untouched: the prefilled Bluesky name is not copied')
  eq(P.profileWrite('fresh', draft, { name: true }), { displayName: 'Alex Rivera', description: '' }, 'fresh, a typed name only')
})

group('profile · the invite names someone, or offers no follow', () => {
  ok(P.inviterName({ did: 'did:plc:x', ref: 'did:plc:x' }, null) === null, 'a bare DID names nobody')
  ok(P.inviterName({ did: 'did:plc:x', ref: 'mira.bsky.social' }, null) === '@mira.bsky.social', 'a handle ref names the handle')
  ok(P.inviterName({ did: 'did:plc:x', ref: 'did:plc:x' }, { displayName: 'Mira Okafor', handle: 'mira.bsky.social' }) === 'Mira Okafor', 'a resolved profile names the person')
  ok(P.inviterHandle({ did: 'did:plc:x', ref: 'did:plc:x' }, { handle: 'mira.bsky.social' }) === '@mira.bsky.social', 'and the handle goes under the name')
})

group('metrics · a streak and the period are read at `now`', () => {
  const day = (d) => ({ value: { date: d, value: 1 } })
  const entries = ['2026-10-13', '2026-10-14', '2026-10-15', '2026-10-16', '2026-10-17'].map(day)
  ok(habitStreak(entries, 'daily', 1, new Date(2026, 9, 18, 20, 20)) === 5, 'five days running on the Sunday')
  ok(habitStreak(entries, 'daily', 1, new Date(2026, 9, 25, 9, 0)) === 0, 'and none a week later')
  ok(periodProgress(entries, 'daily', 1, new Date(2026, 9, 17, 9, 0)).met && !periodProgress(entries, 'daily', 1, new Date(2026, 9, 18, 9, 0)).met, 'the current period is now’s')
  ok(Number.isInteger(habitStreak(entries, 'daily', 1, null)) && Number.isInteger(habitStreak(entries)), 'no `now` (or null) reads the clock, as before')
})

/* ---- D-27: the areas first run makes ---------------------------------- */

{
  const index = I.ideaIndex()
  const idea = (id) => {
    const i = index.get(id)
    if (!i) throw new Error(`no idea ${id}`)
    return i
  }
  const pre = (id) => idea(`preset:${id}`)
  // Training's own: the yes or no, and the Strength training chip, which
  // stands for the group's strength form. Steps is the shared one it lists.
  const workout = pre('athlete-workout')
  const strength = idea('idea:strength')
  const steps = idea('idea:steps')
  const names = (areas) => areas.map((a) => a.name)

  group('areas · first run’s areas from D0a’s real ideas', () => {
    eq(AR.firstRunAreas([workout, strength]), [{ templateId: 'athlete', name: 'Training', presetIds: ['athlete-strength', 'athlete-workout'], ideaIds: ['idea:strength', 'preset:athlete-workout'] }], 'two of Fitness’s own make one Training, in the template’s order')
    eq(AR.firstRunAreas([workout]), [], 'one makes none')
    eq(AR.firstRunAreas([workout, steps]), [], 'a shared preset never counts toward the two')
    const three = AR.firstRunAreas([workout, strength, pre('parent-read'), pre('parent-dinner'), pre('student-study'), pre('student-timer'), steps])
    eq(names(three), ['Training', 'Study', 'Family'], 'three templates, each with two of its own, in the templates’ order')
    eq(three.map((a) => a.ideaIds.includes('idea:steps')), [true, false, false], 'the Steps chip joins the area whose template lists it')
    eq(three[0].ideaIds, ['idea:strength', 'idea:steps', 'preset:athlete-workout'], 'Steps takes its place in Training’s order')
    eq(AR.firstRunAreas([pre('health-energy'), steps, idea('idea:sleep')]), [], 'and no area is made for it alone')
    eq(AR.firstRunAreas([idea('idea:coffee'), pre('wine-journal')]).map((a) => [a.name, a.ideaIds]), [['Tasting', ['idea:coffee', 'preset:wine-journal']]], 'the Coffee chip counts toward Tasting')
    const typed = I.customIdea('Pottery')
    const withOthers = AR.firstRunAreas([typed, idea('idea:running'), workout, strength])
    eq(withOthers.map((a) => a.ideaIds), [['idea:running', 'idea:strength', 'preset:athlete-workout']], 'a typed idea joins none; the Running chip is one of Fitness’s own')
    eq(AR.firstRunAreas([typed, workout]), [], 'nor does a typed one count toward two')
    eq(AR.firstRunAreas([idea('idea:books'), idea('idea:reading')]).map((a) => [a.name, a.ideaIds]), [['Reading', ['idea:books', 'idea:reading']]], 'the Books and Reading chips make Reading')
    eq(names(AR.firstRunAreas([pre('mind-outside'), pre('fit-hike')])), ['Outdoors'], 'one two groups name counts in each: here only Outdoors has two')
    eq(AR.firstRunAreas([pre('mind-outside'), pre('mind-gratitude'), pre('fit-hike')]).map((a) => [a.name, a.ideaIds.includes('preset:mind-outside')]), [['Mind', true], ['Outdoors', true]], 'and here both, Time outside in each')
    eq(AR.firstRunAreas(['water', 'sleep', 'mood', 'meditation', 'steps'].map((k) => idea(`idea:${k}`))), [], 'Essentials alone make none')
    // Every chip is a preset for this, by its id alone too.
    eq(I.IDEAS.map((i) => AR.presetIdOfIdea(i.id)), I.IDEAS.map((i) => i.presetId), 'each chip’s id names its preset')
  })

  group('areas · first run’s one line about them', () => {
    const training = AR.firstRunAreas([workout, strength])
    ok(AR.firstRunAreasLine([], { kept: [workout] }) === '' && AR.firstRunAreasLine(AR.firstRunAreas([workout]), { kept: [workout] }) === '', 'no area, no line')
    ok(AR.firstRunAreasLine(training, { kept: [workout, strength] }) === 'They go in one area: Training.', AR.firstRunAreasLine(training, { kept: [workout, strength] }))
    const kept2 = [workout, strength, pre('reader-daily'), pre('reader-pages')]
    const two = AR.firstRunAreas(kept2)
    ok(AR.firstRunAreasLine(two, { kept: kept2 }) === 'They go in two areas: Training and Reading.', AR.firstRunAreasLine(two, { kept: kept2 }))
    const kept3 = [workout, strength, pre('parent-read'), pre('parent-dinner'), pre('student-study'), pre('student-timer'), steps]
    ok(AR.firstRunAreasLine(AR.firstRunAreas(kept3), { kept: kept3 }) === 'They go in three areas: Training, Study and Family.', AR.firstRunAreasLine(AR.firstRunAreas(kept3), { kept: kept3 }))
    const more = [workout, strength, idea('idea:water')]
    ok(AR.firstRunAreasLine(AR.firstRunAreas(more), { kept: more }) === 'Two of them go in one area: Training.', AR.firstRunAreasLine(AR.firstRunAreas(more), { kept: more }))
    ok([training, two, AR.firstRunAreas(kept3), AR.firstRunAreas(more)].every((a) => !EM_DASH.test(AR.firstRunAreasLine(a, { kept: [...kept3, ...more] }))), 'no em dash')
  })

  group('plan · area writes make or extend each area, never twice', () => {
    const me = 'did:plc:me'
    const pub = (c, r) => `at://${me}/app.ethogram.${c}/${r}`
    const personal = buildSpaceUri(me, 'app.ethogram.personal', 'self')
    const groupSpace = buildSpaceUri(me, 'app.ethogram.group', '3kgroup')
    const privateUri = buildSpaceRecordUri(personal, me, 'app.ethogram.number', 'pulse')
    const groupUri = buildSpaceRecordUri(groupSpace, me, 'app.ethogram.number', 'crew')
    // Picked as Workout, Steps, Strength training; the template lists
    // Strength log, Steps, then Workout.
    const three = AR.firstRunAreas([workout, steps, strength])
    const uris = new Map([['idea:strength', pub('dataset', 's1')], ['preset:athlete-workout', pub('number', 'w1')], ['idea:steps', pub('number', 'z1')]])
    eq(F.areaWrites(three, uris), [{ templateId: 'athlete', name: 'Training', members: [pub('dataset', 's1'), pub('number', 'z1'), pub('number', 'w1')], into: null }], 'the template’s order, not the pick order')
    eq(F.areaWrites(three, { 'preset:athlete-workout': pub('number', 'w1'), 'idea:strength': pub('dataset', 's1') })[0].members, [pub('dataset', 's1'), pub('number', 'w1')], 'a missing tracker is dropped (an object works as the map)')
    eq(F.areaWrites(three, { 'preset:athlete-workout': pub('number', 'w1') }), [], 'fewer than two left: no area')
    eq(F.areaWrites(three, { 'preset:athlete-workout': pub('number', 'w1'), 'idea:strength': pub('number', 'w1') })[0]?.members ?? [], [], 'one tracker twice counts once, so too few')
    const priv = { 'preset:athlete-workout': pub('number', 'w1'), 'idea:strength': pub('dataset', 's1'), 'idea:steps': privateUri }
    eq(F.areaWrites(three, priv)[0].members, [pub('dataset', 's1'), pub('number', 'w1')], 'a personal-space tracker is dropped where no part can be written')
    eq(F.areaWrites(three, priv, { partSpace: personal })[0].members, [pub('dataset', 's1'), privateUri, pub('number', 'w1')], 'and kept where the part goes in its space')
    eq(F.areaWrites(three, { 'preset:athlete-workout': pub('number', 'w1'), 'idea:strength': privateUri }), [], 'dropping it can leave too few')
    const grp = { 'preset:athlete-workout': pub('number', 'w1'), 'idea:strength': pub('dataset', 's1'), 'idea:steps': groupUri }
    ok([null, personal, groupSpace].every((partSpace) => !F.areaWrites(three, grp, { partSpace })[0].members.includes(groupUri)), 'a group-space tracker is always dropped')
    const area = { uri: pub('folder', 'f1'), rkey: 'f1', value: { name: '  training ', members: [pub('number', 'old')] } }
    const descriptor = { uri: buildSpaceRecordUri(groupSpace, me, 'app.ethogram.folder', 'd1'), rkey: 'd1', space: groupSpace, value: { name: 'Training', members: [] } }
    const other = { uri: pub('folder', 'f2'), rkey: 'f2', value: { name: 'Training plan', members: [] } }
    ok(F.areaWrites(three, uris, { folders: [descriptor, other, area] })[0].into === area, 'an area with the same name, case and spacing aside, is extended (a replay makes no second Training)')
    ok(F.areaWrites(three, uris, { folders: [descriptor, other] })[0].into === null, 'a group’s descriptor or another name is never it')
    eq(F.areaWrites(null, uris), [], 'no areas, no writes')
  })
}

/* ---- sign-in words ---------------------------------------------------- */

group('auth words', () => {
  ok(A.signInErrorWords('access_denied') === A.SIGN_IN_WORDS.cancelled, 'a cancelled sign-in')
  ok(A.signInErrorWords('') === '' && A.signInErrorWords(null) === '', 'no error, no words')
  ok(A.returnPathFor('/sign-in') === '/' && A.returnPathFor('//evil.example') === '/' && A.returnPathFor('/friends') === '/friends', 'return paths stay on this app')
  {
    const group = 'at:space/did:plc:j/app.ethogram.group/3k'
    const back = A.returnPathFor(`/friends/groups?group=${encodeURIComponent(group)}&ref=mira.test&session=s1&did=did:plc:me`)
    ok(back.startsWith('/friends/groups?') && new URLSearchParams(back.split('?')[1]).get('group') === group && !/ref=|session=|did=/.test(back), 'a deep link keeps its query, less the referral code and the callback’s own')
    ok(A.returnPathFor('/sign-in?x=1') === '/' && A.returnPathFor('/friends?ref=mira.test') === '/friends' && A.returnPathFor('/\\evil.example/x') === '/x', 'the sign-in pages go Home with a query too; a backslash never names another host')
    ok(['/.//evil.example', '/a/..//evil.example', '/%2e//evil.example'].every((p) => A.returnPathFor(p) === '/') && A.returnPathFor('/friends/./groups') === '/friends/groups', 'a dot segment never leaves a path naming another host')
  }
  ok(A.cleanHandle(' @Alex.bsky.social ') === 'alex.bsky.social', 'a handle loses its @, spaces and case')
  ok(A.handleProblem('alex.bsky.social') === '' && A.handleProblem('did:plc:abc') === '' && A.handleProblem('') === '', 'a full handle, a DID or nothing passes')
  ok(A.handleProblem('alex bsky') !== '' && A.handleProblem('alex') !== '' && A.handleProblem('al&ex.com') !== '', 'a space, a bare name or a stray character is caught before the redirect')
  ok(Object.values(A.SIGN_IN_WORDS).every((w) => !EM_DASH.test(w)), 'no em dash')
})

console.log('')
if (failed) {
  console.error(`check-welcome: ${failed} of ${failed + passed} checks FAILED`)
  process.exit(1)
}
console.log(`check-welcome: ${passed} checks passed`)
