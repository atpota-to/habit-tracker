// Search and commands and the keyboard shortcuts as data (D-49, P24):
// asserts the pure models, as they ship.
//
//   utils/palette.js     what the palette lists for an account and a page
//                        (your trackers and what logging each is, a clock to
//                        start or stop, areas, boards, check-ins, challenges,
//                        groups, the places, what can be made, the few
//                        actions), what is shown before a search (On this
//                        page, Suggested, Go to, Make something), how a
//                        search ranks and cuts it, people searched only when
//                        asked (a search that begins with @, or the row that
//                        offers one) and the People group's words (a failed
//                        search never read as no one), the list as the arrow
//                        keys walk it, what a reader hears; and that nothing
//                        it lists deletes, archives or signs out
//   utils/shortcuts.js   the key that opens it per platform, G then a
//                        letter, the tracker page's keys, the sheet's
//                        groups, the keys in words
//   app/nav.js           PLACE_PATHS: every place the models name has a
//                        path, and a kind picked from the palette has a step
//                        New tracker can open
//
//   node scripts/check-palette.mjs
//
// Shaped like check-shell.mjs: ok(cond, what) inside group(name, fn), a final
// count, exit 1 on any failure.
import path from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
const load = (rel) => import(pathToFileURL(path.join(ROOT, rel)).href)

let passed = 0
const failures = []
let current = ''
function ok(cond, what) {
  if (cond) passed++
  else failures.push(`${current} · ${what}`)
}
async function group(name, fn) {
  current = name
  try {
    await fn()
  } catch (e) {
    failures.push(`${name} · threw ${e?.stack || e}`)
  }
}
const eq = (a, b) => JSON.stringify(a) === JSON.stringify(b)

const P = await load('src/utils/palette.js')
const K = await load('src/utils/shortcuts.js')
const nav = await load('src/app/nav.js')
const { KINDS, AUTO_KIND, kindById, pickKind } = await load('src/utils/trackerForm.js')
const { libraryConnection } = await load('src/utils/library.js')
const { challengeEntries } = await load('src/utils/friendsGroups.js')

const ME = 'did:plc:me'
const NS = 'app.ethogram'
const now = new Date('2027-01-06T18:00:00')
const at = (coll, rkey) => `at://${ME}/${NS}.${coll}/${rkey}`
const tracker = (substrate, rkey, value, extra = {}) => ({ uri: at(substrate, rkey), rkey, substrate, value: { createdAt: '2026-10-01T08:00:00Z', ...value }, ...extra })

const RUN = tracker('number', 'run', { name: 'Run', inputMethod: 'value', unit: 'km', description: 'Easy miles around the park' })
const WATER = tracker('number', 'water', { name: 'Water', inputMethod: 'counter' })
const STRETCH = tracker('number', 'stretch', { name: 'Stretch', inputMethod: 'toggle' })
const READING = tracker('time', 'reading', { name: 'Reading', categories: [{ id: 'book', label: 'Book' }] })
const PIANO = tracker('time', 'piano', { name: 'Piano practice' })
const GARDEN = tracker('list', 'garden', { name: 'Garden log', inputMethod: 'note' })
const LIFTS = tracker('dataset', 'lifts', { name: 'Strength', fields: [{ key: 'reps', label: 'Reps', type: 'number' }] })
const HOUSE = tracker('project', 'house', { name: 'Paint the house', milestones: [] })
const BOOKS = tracker('number', 'books', { name: 'Books', inputMethod: 'counter', connection: libraryConnection('books') })
const FILMS = tracker('number', 'films', { name: 'Films', inputMethod: 'counter', connection: libraryConnection('films') })
const POSTS = tracker('number', 'posts', { name: 'Social posts', inputMethod: 'counter', connection: { collection: 'app.bsky.feed.post', metric: 'count' } })
const OLD = tracker('number', 'old', { name: 'Runway budget', inputMethod: 'value', archivedAt: '2026-11-01T08:00:00Z' })
const OVER = tracker('number', 'over', { name: 'Café visits', inputMethod: 'counter' }, { overLimit: 'trackers' })
const OVER_CLOCK = tracker('time', 'overclock', { name: 'Side project' }, { overLimit: 'trackers' })
const TRACKERS = [RUN, WATER, STRETCH, READING, PIANO, GARDEN, LIFTS, HOUSE, BOOKS, FILMS, POSTS, OLD, OVER, OVER_CLOCK]

const FOLDERS = [
  { uri: at('folder', 'body'), rkey: 'body', value: { name: 'Body', description: 'Moving and resting', members: [RUN.uri] } },
  { uri: at('folder', 'running'), rkey: 'running', value: { name: 'Running', members: [] } },
  // A group's descriptor (a folder in a space) is never an area.
  { uri: `at:space/${ME}/${NS}.group/g1/${ME}/${NS}.folder/self`, rkey: 'self', space: `at:space/${ME}/${NS}.group/g1`, value: { name: 'Crew' } },
]
const DASHBOARDS = [
  { uri: at('dashboard', 'd2'), rkey: 'd2', value: { title: 'Fitness', createdAt: '2026-11-02T08:00:00Z' } },
  { uri: at('dashboard', 'd1'), rkey: 'd1', value: { title: 'Mornings', createdAt: '2026-11-01T08:00:00Z' } },
  { uri: at('dashboard', 'd0'), rkey: 'd0', value: { title: 'Gone', createdAt: '2026-10-01T08:00:00Z', archivedAt: '2026-12-01T08:00:00Z' } },
]
const CHALLENGES = challengeEntries({
  challenges: [
    { uri: `at://did:plc:jonas/${NS}.challenge/c1`, value: { name: 'Autumn kilometres', startDate: '2026-12-20', endDate: '2027-01-20' } },
    { uri: at('challenge', 'c2'), value: { name: 'Spring rides', startDate: '2027-03-01', endDate: '2027-03-31' } },
  ],
  participations: [],
  now,
})
const GROUPS = [
  { key: `at:space/${ME}/${NS}.group/g1`, name: 'Crew' },
  { key: 'longrun.ethogram.app', name: 'The long run' },
]
const CHECKINS = [
  { id: 'morning', name: 'Morning' },
  { id: 'evening', name: 'Evening' },
]
const NEXT = { checkin: { id: 'evening' }, name: 'Evening check-in', text: '6 to go' }
const ALL_KINDS = [...KINDS, AUTO_KIND]

const base = (over = {}) => ({
  trackers: TRACKERS,
  running: null,
  folders: FOLDERS,
  did: ME,
  checkins: CHECKINS,
  next: NEXT,
  challenges: CHALLENGES,
  dashboards: DASHBOARDS,
  groups: GROUPS,
  kinds: ALL_KINDS,
  page: { path: '/' },
  theme: 'system',
  can: { spaces: true, groups: true },
  paths: nav.PLACE_PATHS,
  ...over,
})
const items = P.paletteItems(base())
const byId = (list, id) => list.find((it) => it.id === id)
const titles = (list) => list.map((it) => it.title)
const search = (q, list = items) => P.searchPalette(list, q)
const found = (q, list = items) => P.flatten(search(q, list))

/* ========================================================================== */

await group('items · shape', () => {
  const ids = items.map((it) => it.id)
  ok(new Set(ids).size === ids.length, 'every item has its own id')
  ok(items.every((it) => it.title && typeof it.title === 'string'), 'every item has a title')
  ok(items.every((it) => P.GROUP_ORDER.includes(it.group)), 'every item is filed under a group a search knows')
  ok(items.every((it) => P.GROUP_LABELS[it.group]), 'every group has a label')
  ok(items.every((it) => it.glyph && (it.glyph.tracker || it.glyph.nav || it.glyph.icon || it.glyph.person)), 'every item has a mark')
  ok(
    items.every((it) => {
      const r = it.run || {}
      return typeof r.go === 'string' || r.overlay || r.clock || r.theme || r.profile
    }),
    'every item says what it runs',
  )
  ok(items.every((it) => !it.run.go || it.run.go.startsWith('/')), 'a page is an address inside the app')
  ok(items.every((it) => !it.home || ['page', 'start', 'go', 'make'].includes(it.home)), 'home is one of the four groups shown before a search')
  ok(!items.some((it) => /[—–]/.test(`${it.title} ${it.subtitle || ''}`)), 'no dash in a title (spec §7)')
})

await group('items · nothing destructive', () => {
  const risky = /\b(delete|archive|unarchive|sign out|remove|block|leave|forget)\b/i
  const hits = items.filter((it) => risky.test(it.title))
  ok(eq(titles(hits), ['Delete account']), `only the page that asks is listed (${titles(hits).join(', ')})`)
  ok(byId(items, 'go:deleteAccount').run.go === '/settings/delete-account', 'and it opens that page, nothing more')
  const kinds = new Set(items.map((it) => Object.keys(it.run)[0]))
  ok(eq([...kinds].sort(), ['clock', 'go', 'overlay', 'theme']), 'the runs are a page, a sheet, a clock or the theme')
  const overlays = new Set(items.filter((it) => it.run.overlay).map((it) => it.run.overlay))
  ok(eq([...overlays].sort(), ['accounts', 'feedback', 'library', 'log', 'newArea', 'newBoard', 'shortcuts']), 'the sheets it opens')
  ok(byId(items, 'go:feedback').run.go === '/feedback' && byId(items, 'do:feedback').title === 'Send feedback', 'Feedback is a page, and Send feedback opens its form (D-61)')
  ok(byId(items, 'go:updates').run.go === '/updates' && !items.some((it) => /write an update/i.test(it.title)), 'Updates is a page (D-68), and writing one is offered only there')
})

await group('items · trackers', () => {
  const run = byId(items, `tracker:${RUN.uri}`)
  ok(run && run.group === 'trackers' && run.title === 'Run' && run.run.go === nav.trackerPath(RUN.uri), 'a tracker opens its page')
  ok(run.glyph.tracker === RUN, 'and wears its own mark')
  ok(!run.subtitle, 'with nothing under its name')
  const old = byId(items, `tracker:${OLD.uri}`)
  ok(old && old.subtitle === 'Archived' && old.quiet === true, 'an archived one says so, under the live ones')
  const edit = byId(items, `edit:${RUN.uri}`)
  ok(edit && edit.title === 'Edit Run' && edit.run.go === nav.trackerSettingsPath(RUN.uri) && eq(edit.verbs, ['edit', 'settings']), 'Edit Run opens its settings')
  const hist = byId(items, `history:${RUN.uri}`)
  ok(hist && hist.title === 'History of Run' && hist.run.go === nav.trackerHistoryPath(RUN.uri), 'History of Run opens its history')
  ok(!byId(items, `edit:${OLD.uri}`), 'an archived tracker has no Edit command')
  const space = tracker('number', 'sp', { name: 'Resting pulse' })
  space.uri = `at:space/${ME}/${NS}.personal/self/${ME}/${NS}.number/sp`
  const withSpace = P.paletteItems(base({ trackers: [space] }))
  ok(byId(withSpace, `tracker:${space.uri}`)?.run.go === nav.trackerPath(space.uri), 'a tracker in a space opens its space permalink')
  const blank = P.paletteItems(base({ trackers: [tracker('number', 'x', { name: '  ' })] }))
  ok(blank.some((it) => it.title === 'Untitled tracker'), 'a tracker with no name is still listed')
})

await group('items · log', () => {
  const log = (t) => byId(items, `log:${t.uri}`)
  ok(log(RUN)?.title === 'Log Run' && eq(log(RUN).run, { overlay: 'log', uri: RUN.uri }), 'Log Run opens the log sheet on Run')
  ok(log(WATER) && log(STRETCH) && log(GARDEN) && log(LIFTS) && log(READING), 'a count, a yes or no, notes, a form and time are logged by hand')
  ok(!log(HOUSE), 'a project is ticked on its page, never logged')
  ok(!log(POSTS), 'a tracker that logs itself is never logged by hand')
  ok(!log(OLD), 'nor an archived one')
  ok(!log(OVER), 'nor one past the free limit')
  ok(log(BOOKS)?.title === 'Add a book to Books' && eq(log(BOOKS).run, { overlay: 'library', uri: BOOKS.uri }), 'Books opens its own sheet')
  ok(log(FILMS)?.title === 'Log a film in Films' && log(FILMS).run.overlay === 'library', 'and Films')
  const start = byId(items, `clock:${READING.uri}`)
  ok(start?.title === 'Start the clock on Reading' && eq(start.run, { clock: 'start', uri: READING.uri }) && start.group === 'log', 'a time tracker can start its clock')
  ok(!byId(items, `clock:${RUN.uri}`), 'only a time tracker has a clock')
  ok(!byId(items, `clock:${OVER_CLOCK.uri}`), 'a clock past the free limit can’t be started')

  const running = P.paletteItems(base({ running: { trackerUri: READING.uri } }))
  const stop = byId(running, `clock:${READING.uri}`)
  ok(stop?.title === 'Stop the clock on Reading' && eq(stop.run, { clock: 'stop', uri: READING.uri }), 'the one running is stopped')
  ok(stop.home === 'start', 'and is suggested before a search')
  ok(running.filter((it) => it.id === `clock:${READING.uri}`).length === 1, 'listed once')
  ok(byId(running, `clock:${PIANO.uri}`)?.title === 'Start the clock on Piano practice', 'another can still be started')
  const overRunning = P.paletteItems(base({ running: { trackerUri: OVER_CLOCK.uri } }))
  ok(byId(overRunning, `clock:${OVER_CLOCK.uri}`)?.run.clock === 'stop', 'a clock running past the free limit can still be stopped (D-43)')
})

await group('items · the rest of the account', () => {
  ok(eq(titles(items.filter((it) => it.group === 'areas')), ['Body', 'Running']), 'your areas, never a group’s descriptor folder')
  ok(byId(items, `area:${FOLDERS[0].uri}`).run.go === nav.PLACE_PATHS.area(FOLDERS[0]), 'an area opens its page')
  ok(eq(titles(items.filter((it) => it.group === 'boards')), ['Mornings', 'Fitness']), 'your boards, oldest first, never an archived one')
  ok(byId(items, `board:${DASHBOARDS[1].uri}`).run.go === '/trackers/board?board=d1', 'a board opens on Trackers')
  ok(eq(titles(items.filter((it) => it.group === 'challenges')), ['Autumn kilometres', 'Spring rides']), 'the challenges you are in or made')
  ok(byId(items, `challenge:${CHALLENGES[0].uri}`).run.go === nav.challengePath(CHALLENGES[0].uri), 'a challenge opens its page')
  ok(items.find((it) => it.title === 'Spring rides').subtitle === 'Not started yet', 'one that hasn’t begun says so')
  ok(eq(titles(items.filter((it) => it.group === 'groups')), ['Crew', 'The long run']), 'your groups, of both kinds')
  ok(byId(items, 'group:longrun.ethogram.app').run.go === nav.groupPagePath('longrun.ethogram.app'), 'a group opens its page')
  const c = items.filter((it) => it.group === 'checkins')
  ok(eq(titles(c), ['Start the Evening check-in', 'Edit the Morning check-in', 'Edit the Evening check-in']), 'check-ins: the one to start, and each one’s setup')
  ok(c[0].run.go === '/check-in/evening' && c[0].subtitle === '6 to go', 'Start opens the check-in, and says how much is left')
  ok(c[1].run.go === '/check-ins/morning', 'Edit opens its setup')
  const none = P.paletteItems(base({ next: null }))
  ok(!none.some((it) => it.id.startsWith('checkin:start:')), 'nothing to start, no Start')
})

await group('items · make something', () => {
  const make = items.filter((it) => it.group === 'make' && !it.quiet)
  ok(eq(titles(make), ['New tracker', 'New check-in', 'Start something together', 'New circle', 'New area', 'New board']), 'what can be made, in order')
  ok(byId(items, 'make:tracker').run.go === '/trackers/new' && eq(byId(items, 'make:tracker').keys, ['N']), 'New tracker, with its key')
  ok(byId(items, 'make:checkin').run.go === '/check-ins/new', 'New check-in')
  ok(byId(items, 'make:challenge').run.go === '/friends/groups/new', 'Start something together')
  ok(byId(items, 'make:group').run.go === '/friends/groups/new-group', 'New circle')
  ok(byId(P.paletteItems(base({ can: { spaces: true, groups: true, ownGroups: true } })), 'make:group').title === 'New group or circle', 'a group too where one can be started (D-84)')
  ok(eq(byId(items, 'make:area').run, { overlay: 'newArea' }) && eq(byId(items, 'make:board').run, { overlay: 'newBoard' }), 'an area and a board are sheets')
  ok(!P.paletteItems(base({ can: {} })).some((it) => it.id === 'make:group'), 'no New circle where circles can’t be made')
  const kinds = items.filter((it) => it.id.startsWith('make:tracker:'))
  ok(kinds.length === ALL_KINDS.length, 'one New tracker command per kind')
  ok(kinds.every((it) => it.quiet), 'found only by a search')
  ok(byId(items, 'make:tracker:yesno').title === 'New tracker: Yes or no', 'named for its kind')
  ok(byId(items, 'make:tracker:amount').run.go === '/trackers/new/details?kind=amount', 'a kind opens New tracker on its details')
  ok(byId(items, 'make:tracker:workout').run.go === '/trackers/new?kind=workout', 'a workout opens on the step that asks its sport')
  ok(byId(items, 'make:tracker:auto').run.go === '/trackers/new/details?kind=auto', 'From another app as its settings link to it')
  for (const k of ALL_KINDS) {
    ok(kindById(k.id), `${k.id} is a kind New tracker knows`)
    const draft = k.id === 'auto' || pickKind(null, k.id)
    ok(draft, `${k.id} can be picked from an empty draft`)
  }
})

await group('items · go to', () => {
  const go = items.filter((it) => it.group === 'go')
  ok(go.every((it) => typeof it.run.go === 'string' && it.run.go.startsWith('/')), 'every place has a path')
  for (const g of K.GO_KEYS) {
    const it = byId(items, `go:${g.place}`)
    ok(it && it.title === g.label, `${g.place}: the palette and the key agree on its name`)
    ok(it && eq(it.keys, ['G', g.key.toUpperCase()]) && it.then === true, `${g.place}: its hint is G then ${g.key.toUpperCase()}`)
    ok(typeof nav.PLACE_PATHS[g.place] === 'string', `${g.place}: has a path`)
  }
  ok(!byId(items, 'go:home').home, 'the page you are on isn’t offered before a search')
  ok(byId(items, 'go:friends').home === 'go', 'the others are')
  ok(byId(P.paletteItems(base({ page: { path: '/friends' } })), 'go:home').home === 'go', 'from Friends, Home is')
  ok(!byId(items, 'go:list').home && !byId(items, 'go:privacy').home, 'the long tail is found by a search')
  ok(byId(items, 'go:spaces') && !byId(P.paletteItems(base({ can: {} })), 'go:spaces'), 'Private spaces only where spaces work')
  ok(byId(items, 'go:trackers').run.go === nav.TRACKERS_PATH && byId(items, 'go:list').run.go === nav.LIST_PATH, 'Trackers is the board, the list its own row (D-39)')
  const insights = byId(items, 'go:insights')
  ok(insights && insights.title === 'Insights' && insights.run.go === nav.INSIGHTS_PATH && insights.run.go === '/trackers/insights', 'Insights, Trackers’ third view, is a row of its own (D-51)')
  ok(!insights.home && !insights.keys, 'found by a search, as the list is: it has no key')
  ok(eq(insights.glyph, { icon: 'trend' }), 'with the mark an area’s See insights wears')
  ok(!byId(P.paletteItems(base({ page: { path: '/trackers/insights' } })), 'go:insights').home, 'and is never offered before a search, on its own page or off it')
})

await group('items · actions', () => {
  ok(eq(byId(items, 'do:log').run, { overlay: 'log' }) && eq(byId(items, 'do:log').keys, ['L']), 'Log something opens the picker, with its key')
  ok(!byId(items, 'do:theme:system') && byId(items, 'do:theme:dark') && byId(items, 'do:theme:light'), 'the theme you have isn’t offered')
  const dark = P.paletteItems(base({ theme: 'dark' }))
  ok(!byId(dark, 'do:theme:dark') && eq(byId(dark, 'do:theme:system').run, { theme: 'system' }), 'in dark, light and the device’s are')
  ok(eq(byId(items, 'do:shortcuts').run, { overlay: 'shortcuts' }) && eq(byId(items, 'do:shortcuts').keys, ['?']), 'Keyboard shortcuts, with its key')
  ok(eq(byId(items, 'do:accounts').run, { overlay: 'accounts' }), 'Switch account opens Accounts')
})

await group('before a search', () => {
  const home = P.paletteHome(items)
  ok(eq(home.map((g) => g.id), ['start', 'make', 'go']), 'Suggested, Make something, Go to')
  ok(eq(home.map((g) => g.label), ['Suggested', 'Make something', 'Go to']), 'their labels')
  ok(eq(titles(home[0].items), ['Start the Evening check-in', 'Log something']), 'suggested: the check-in to start, then Log something')
  ok(eq(titles(home[1].items), ['New tracker', 'New check-in', 'Start something together', 'New circle', 'New area', 'New board']), 'what can be made')
  ok(eq(titles(home[2].items), ['Trackers', 'Friends', 'You', 'Check-ins', 'Groups and challenges', 'Notifications', 'Settings']), 'the places with a key, less the one you are on')
  ok(P.flatten(home).every((it) => !it.quiet || it.home === 'page'), 'nothing that only a search finds')
  const ids = P.flatten(home).map((it) => it.id)
  ok(new Set(ids).size === ids.length, 'nothing twice')

  const onRun = P.paletteItems(base({ page: { path: nav.trackerPath(RUN.uri), tracker: RUN.uri } }))
  const page = P.paletteHome(onRun)[0]
  ok(page.id === 'page' && page.label === 'On this page', 'on a tracker’s page, On this page comes first')
  ok(eq(titles(page.items), ['Log Run', 'History of Run', 'Edit Run']), 'log it, its history, its settings')
  ok(eq(page.items.map((it) => it.keys), [['L'], ['H'], ['E']]), 'with the page’s keys')
  for (const t of K.TRACKER_KEYS) ok(page.items.some((it) => eq(it.keys, [t.key.toUpperCase()])), `${t.id}: the page’s key is in the palette`)
  ok(!byId(onRun, 'do:log').keys, 'Log something loses L there: L logs the page’s tracker')
  ok(onRun.filter((it) => it.title === 'Log Run').length === 1 && onRun.filter((it) => it.title === 'Edit Run').length === 1, 'and nothing is listed twice')

  const onReading = P.paletteHome(P.paletteItems(base({ page: { path: nav.trackerPath(READING.uri), tracker: READING.uri } })))[0]
  ok(eq(titles(onReading.items), ['Log Reading', 'Start the clock on Reading', 'History of Reading', 'Edit Reading']), 'a time tracker’s page offers its clock')
  const runningHere = P.paletteItems(base({ page: { path: nav.trackerPath(READING.uri), tracker: READING.uri }, running: { trackerUri: READING.uri } }))
  ok(titles(P.paletteHome(runningHere)[0].items)[1] === 'Stop the clock on Reading', 'or stops it')
  ok(!P.paletteHome(runningHere).find((g) => g.id === 'start').items.some((it) => it.run.clock), 'the clock isn’t suggested twice')
  const onHouse = P.paletteHome(P.paletteItems(base({ page: { path: nav.trackerPath(HOUSE.uri), tracker: HOUSE.uri } })))[0]
  ok(eq(titles(onHouse.items), ['History of Paint the house', 'Edit Paint the house']), 'a project has nothing to log')
  const theirs = P.paletteHome(P.paletteItems(base({ page: { path: '/profile/did:plc:mira/app.ethogram.number/x', tracker: `at://did:plc:mira/${NS}.number/x` } })))
  ok(theirs[0].id === 'start', 'someone else’s tracker has no page group')

  const empty = P.paletteHome(P.paletteItems(base({ trackers: [], folders: [], checkins: [], next: null, challenges: [], dashboards: [], groups: [] })))
  ok(eq(titles(empty[0].items), ['Log something']), 'an empty account still has Log something')
  ok(empty.length === 3, 'and the places and what can be made')
})

await group('a search · matching', () => {
  ok(eq(P.tokensOf('  Log   RUN '), ['log', 'run']), 'words, lower case')
  ok(eq(P.tokensOf('Café'), ['cafe']), 'accents folded')
  ok(search('').length === 0 && search('   ').length === 0, 'an empty search is the home view’s to answer')
  const item = { title: 'Garden log', keywords: 'plants', subtitle: 'Outside' }
  const score = (q) => P.scoreItem(item, P.tokensOf(q))
  ok(score('garden') === 5 && score('garden l') === 5, 'a title that begins with the search scores most')
  ok(score('log') === 4 && score('log gar') === 4, 'then every word starting a word of the title')
  ok(score('arden') === 3, 'then every word somewhere in the title')
  ok(score('garden plants') === 2, 'then some in the title, the rest in its keywords')
  ok(score('plants') === 1 && score('outside') === 1, 'then only its keywords or subtitle')
  ok(score('garden zebra') === 0 && score('zebra') === 0, 'every word has to be found')
  ok(P.scoreItem({ ...item, quiet: true }, ['garden']) === 4.5, 'a quiet item ranks under its peers')
  const verb = { title: 'Edit Run', keywords: 'settings', verbs: ['edit', 'settings'] }
  ok(P.scoreItem(verb, ['run']) === 0, 'a verb command isn’t found by the name alone')
  ok(P.scoreItem(verb, ['edit', 'run']) > 0 && P.scoreItem(verb, ['ed', 'run']) > 0 && P.scoreItem(verb, ['settings', 'run']) > 0, 'but by its verb, or the start of it')
  ok(P.scoreItem(verb, ['e', 'run']) === 0, 'one letter isn’t a verb')
  ok(found('café').some((it) => it.title === 'Café visits') && found('cafe').some((it) => it.title === 'Café visits'), 'a name with an accent is found either way')
})

await group('a search · ranking', () => {
  const run = search('run')
  ok(run[0].id === 'trackers' && run[0].items[0].title === 'Run', 'run: the tracker Run is first')
  ok(eq(titles(run[0].items), ['Run', 'Runway budget']), 'then the archived one that begins with it; never Edit Run')
  ok(run[0].items[1].subtitle === 'Archived', 'which says it is archived')
  ok(run.some((g) => g.id === 'log' && g.items[0].title === 'Log Run'), 'and Log Run, under Log')
  ok(run.some((g) => g.id === 'areas' && g.items[0].title === 'Running'), 'and the area Running')
  ok(run.findIndex((g) => g.id === 'trackers') < run.findIndex((g) => g.id === 'log'), 'the group with the better answer comes first')
  ok(eq(titles(found('log run')).slice(0, 1), ['Log Run']), 'log run: Log Run alone is first')
  ok(!found('log run').some((it) => it.title === 'Run'), 'and the tracker, which says no "log", is not there')
  ok(found('edit run')[0].title === 'Edit Run' && found('history run')[0].title === 'History of Run', 'edit run and history run find their commands')
  ok(found('settings run').some((it) => it.title === 'Edit Run'), 'settings is a word for Edit')
  ok(found('park').some((it) => it.title === 'Run'), 'a tracker is found by its description')
  ok(found('stop').length === 0, 'stop: nothing while no clock runs')
  ok(found('clock read')[0].title === 'Start the clock on Reading', 'clock read: start Reading’s clock')

  const made = search('new')
  ok(made[0].id === 'make', 'new: Make something first')
  ok(eq(titles(made[0].items), ['New tracker', 'New check-in', 'New circle', 'New area', 'New board', 'New tracker: Yes or no']), 'the commands, then the first kind')
  ok(made[0].more > 0, 'and it says there are more')
  ok(found('workout')[0].title === 'New tracker: A workout', 'workout: the kind')
  ok(found('new tracker')[0].title === 'New tracker', 'new tracker: the command before its kinds')
  ok(found('challenge').some((it) => it.title === 'Start something together'), 'challenge finds Start something together')
  ok(found('folder').some((it) => it.title === 'New area') && found('folder').some((it) => it.title === 'Areas'), 'folder is a word for an area')

  ok(found('home')[0].id === 'go:home', 'home: the place')
  ok(found('insights')[0].id === 'go:insights' && found('ins')[0].id === 'go:insights', 'insights, or the start of it: the view')
  ok(['trends', 'charts', 'stats', 'analytics'].every((q) => found(q).some((it) => it.id === 'go:insights')), 'trends, charts, stats and analytics are words for it')
  ok(eq(titles(search('trackers').find((g) => g.id === 'go').items), ['Trackers', 'Trackers as a list', 'Areas', 'Insights']), 'trackers: the place and its list by name, then its other views by their keywords')
  ok(found('dark')[0].id === 'do:theme:dark' && found('theme').length === 2, 'dark: the theme; theme: the two you don’t have')
  ok(found('keys')[0].id === 'do:shortcuts' && found('shortcuts')[0].id === 'do:shortcuts', 'keys and shortcuts find the sheet')
  ok(found('evening')[0].title === 'Start the Evening check-in', 'evening: start it')
  ok(found('fitness')[0].title === 'Fitness' && found('crew')[0].title === 'Crew' && found('autumn')[0].title === 'Autumn kilometres', 'a board, a group, a challenge by name')
  ok(found('delete')[0].title === 'Delete account', 'delete: only the page')
  ok(found('zzzz').length === 0, 'nothing matches nothing')
})

await group('a search · caps', () => {
  const many = Array.from({ length: 12 }, (_, i) => tracker('number', `w${i}`, { name: `Walk ${i + 1}`, inputMethod: 'value' }))
  const list = P.paletteItems(base({ trackers: many }))
  const groups = search('walk', list)
  const t = groups.find((g) => g.id === 'trackers')
  const l = groups.find((g) => g.id === 'log')
  ok(t.items.length === 6 && t.more === 6, 'trackers: six, and six more')
  ok(l.items.length === 4 && l.more === 8, 'log: four, and eight more')
  ok(eq(titles(t.items), ['Walk 1', 'Walk 2', 'Walk 3', 'Walk 4', 'Walk 5', 'Walk 6']), 'ties keep the order they were listed in')
  ok(found('walk 12', list)[0].title === 'Walk 12', 'a longer search reaches the rest')
  const ids = found('walk', list).map((it) => it.id)
  ok(new Set(ids).size === ids.length, 'nothing twice in a search')
  const onWalk = P.paletteItems(base({ trackers: many, page: { path: nav.trackerPath(many[0].uri), tracker: many[0].uri } }))
  const again = found('log walk 1', onWalk).filter((it) => it.title === 'Log Walk 1')
  ok(again.length === 1, 'the page’s own command isn’t found twice')
})

await group('people · only when asked', () => {
  ok(P.isPeopleQuery('@mira') && P.isPeopleQuery('  @') && !P.isPeopleQuery('mira') && !P.isPeopleQuery('m@x'), 'a search for people begins with @')
  ok(P.peopleQuery('@mira ') === 'mira' && P.peopleQuery(' @@mira.example') === 'mira.example' && P.peopleQuery('@') === '', 'what it asks for')
  const offer = P.peopleOffer('mira')
  ok(offer.id === 'people' && offer.label === 'People' && offer.items.length === 1, 'an ordinary search ends with one People row')
  ok(offer.items[0].title === 'Find “mira” on Bluesky' && eq(offer.items[0].run, { people: 'mira' }), 'which offers to look for people by the same words')
  ok(P.peopleOffer('m') === null && P.peopleOffer('') === null && P.peopleOffer(' m ') === null, 'not under two characters')
  ok(P.peopleOffer('@mira') === null, 'nor in a people search')

  const idle = { results: [], loading: false, failed: false, settled: false, online: true }
  const plain = P.paletteGroups(items, 'run', idle)
  ok(plain.at(-1).id === 'people' && plain.at(-1).items[0].id === 'people:find', 'the offer is the last group of a search')
  ok(plain[0].id === 'trackers', 'after everything of your own')
  ok(eq(P.paletteGroups(items, 'zzzz', idle).map((g) => g.id), ['people']), 'a search that finds nothing of yours still offers people')
  ok(P.paletteGroups(items, 'z', idle).length === 0, 'one letter that finds nothing shows nothing')
  ok(eq(P.paletteGroups(items, '', idle).map((g) => g.id), ['start', 'make', 'go']), 'nothing typed: the home groups')
  ok(eq(P.paletteGroups(items, '@', idle).map((g) => g.id), ['people']), 'a people search shows People alone')
  ok(!P.flatten(P.paletteGroups(items, '@run', { ...idle, settled: true })).some((it) => it.title === 'Run'), 'and none of your trackers')
})

await group('people · the group', () => {
  const mira = { did: 'did:plc:mira', handle: 'mira.example', displayName: 'Mira Okafor', avatar: 'https://cdn.example/a.jpg' }
  const bare = { did: 'did:plc:bare', handle: 'bare.example', displayName: '' }
  ok(P.peopleGroup({ query: '@' }).note === 'Type a name or a handle.' && P.peopleGroup({ query: '@m' }).note === 'Type a name or a handle.', 'under two characters it says what to type')
  const g = P.peopleGroup({ query: '@mira', results: [mira, bare], settled: true })
  ok(g.id === 'people' && g.label === 'People' && g.items.length === 2 && !g.note, 'a group of the people found')
  ok(g.items[0].title === 'Mira Okafor' && g.items[0].subtitle === '@mira.example', 'a name, then the handle')
  ok(g.items[1].title === '@bare.example' && !g.items[1].subtitle, 'no name: the handle alone')
  ok(eq(g.items[0].run, { profile: mira.did, hint: { handle: mira.handle, displayName: mira.displayName, avatar: mira.avatar } }), 'opens the profile, with what is known of it')
  ok(g.items[0].glyph.person === mira, 'and shows the face')
  const seven = Array.from({ length: 7 }, (_, i) => ({ did: `did:plc:p${i}`, handle: `p${i}.example` }))
  ok(P.peopleGroup({ query: '@pp', results: seven, settled: true }).items.length === 5, 'five at most')
  const wait = P.peopleGroup({ query: '@mira', loading: true })
  ok(wait.items.length === 0 && wait.note === 'Searching…' && !wait.retry, 'searching says so')
  ok(P.peopleGroup({ query: '@mira' }).note === 'Searching…', 'before the first answer too')
  const off = P.peopleGroup({ query: '@mira', online: false, results: [mira] })
  ok(off.items.length === 0 && off.note === 'Searching for people needs a connection.', 'offline says it needs a connection')
  const bad = P.peopleGroup({ query: '@mira', failed: true, settled: true })
  ok(bad.note === 'Couldn’t search just now.' && bad.retry === true, 'a failed search says so, with Try again (rule 9)')
  const none = P.peopleGroup({ query: '@mira', results: [], settled: true })
  ok(none.items.length === 0 && none.note === 'No one on Bluesky matches “mira”.' && !none.retry, 'no one, said only once the answer is in')
})

await group('the list and its words', () => {
  const groups = search('run')
  const flat = P.flatten(groups)
  ok(flat.length === groups.reduce((n, g) => n + g.items.length, 0), 'flatten is every option in order')
  ok(P.moveIndex(0, 1, 3) === 1 && P.moveIndex(2, 1, 3) === 0, 'down moves on, and wraps')
  ok(P.moveIndex(0, -1, 3) === 2 && P.moveIndex(1, -1, 3) === 0, 'up moves back, and wraps')
  ok(P.moveIndex(-1, 1, 3) === 0 && P.moveIndex(-1, -1, 3) === 2, 'from nothing: the first, or the last')
  ok(P.moveIndex(1, 'first', 3) === 0 && P.moveIndex(1, 'last', 3) === 2, 'Home and End')
  ok(P.moveIndex(0, 1, 0) === -1, 'an empty list has no option')
  ok(P.statusWords(groups, 'run') === `${flat.length} results`, 'how many there are')
  ok(P.statusWords([{ items: [{}] }], 'x') === '1 result', 'one result')
  ok(P.statusWords([], '') === '' && P.statusWords(P.paletteHome(items), '') === '', 'nothing said before a search')
  ok(P.statusWords([], 'zzzz') === 'Nothing of yours matches “zzzz”.', 'nothing found')
  const offerOnly = P.paletteGroups(items, 'zzzz', { results: [], loading: false, failed: false, settled: false, online: true })
  ok(P.onlyTheOffer(offerOnly, 'zzzz'), 'nothing of yours, only the offer to look for people')
  ok(P.statusWords(offerOnly, 'zzzz') === 'Nothing of yours matches “zzzz”.', 'is said as nothing of yours, never as "1 result"')
  ok(!P.onlyTheOffer(P.paletteGroups(items, 'run', {}), 'run') && !P.onlyTheOffer([], 'zzzz') && !P.onlyTheOffer(offerOnly, ''), 'not when something of yours matched, nor with nothing listed')
  ok(!P.onlyTheOffer([P.peopleGroup({ query: '@mira', results: [{ did: 'did:plc:m', handle: 'mira.example' }], settled: true })], '@mira'), 'nor in a search for people')
  ok(P.statusWords([P.peopleGroup({ query: '@zzzz', loading: true })], '@zzzz') === 'Searching…', 'still looking for people: that, not nothing')
  ok(P.statusWords([P.peopleGroup({ query: '@zzzz', failed: true })], '@zzzz') === 'Couldn’t search just now.', 'a failed people search is never "nothing matches"')
  ok(P.statusWords([P.peopleGroup({ query: '@zzzz', settled: true })], '@zzzz') === 'No one on Bluesky matches “zzzz”.', 'no one, in its own words')
  ok(P.emptyWords(' zzzz ') === 'Nothing of yours matches “zzzz”.', 'the words in the list’s place')
  ok(P.PALETTE_WORDS.title === 'Search and commands' && P.PALETTE_WORDS.button === 'Search', 'its name, and the button’s')
})

await group('shortcuts · the platform', () => {
  ok(K.isApplePlatform({ platform: 'MacIntel' }) && K.isApplePlatform({ userAgentData: { platform: 'macOS' } }), 'a Mac')
  ok(K.isApplePlatform({ platform: 'iPhone' }) && K.isApplePlatform({ platform: 'iPad' }), 'an iPhone, an iPad')
  ok(!K.isApplePlatform({ platform: 'Win32' }) && !K.isApplePlatform({ platform: 'Linux x86_64' }), 'not Windows or Linux')
  ok(K.isApplePlatform({ platform: '', userAgent: 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7)' }), 'by the user agent where there is no platform')
  ok(!K.isApplePlatform(null) && !K.isApplePlatform({}), 'unknown is not Apple')
  ok(eq(K.paletteKeys(true), ['⌘', 'K']) && eq(K.paletteKeys(false), ['Ctrl', 'K']), '⌘K, or Ctrl K')
  ok(K.SEQUENCE_MS === 1500, 'a second and a half for the second key')
})

await group('shortcuts · the keys', () => {
  const keys = K.GO_KEYS.map((g) => g.key)
  ok(new Set(keys).size === keys.length, 'no G key twice')
  ok(keys.every((k) => /^[a-z]$/.test(k)), 'each a letter')
  ok(eq(K.goKeysFor('home'), ['G', 'H']) && K.goKeysFor('leaderboard') === null, 'the hint for a place, none for a place without a key')
  const tk = K.TRACKER_KEYS.map((t) => t.key)
  ok(eq(tk, ['l', 'e', 'h']), 'a tracker’s page: L, E and H')
  const groups = K.shortcutGroups({ apple: true })
  ok(eq(groups.map((g) => g.id), ['anywhere', 'go', 'tracker', 'home', 'checkin']), 'the sheet’s groups')
  ok(eq(groups[0].rows[0].keys, ['⌘', 'K']) && groups[0].rows[0].single === false, 'the palette’s key is not a single key, so it stays on')
  ok(eq(K.shortcutGroups({ apple: false })[0].rows[0].keys, ['Ctrl', 'K']), 'Ctrl K elsewhere')
  ok(groups[1].rows.length === K.GO_KEYS.length && groups[1].rows.every((r) => r.then && r.single), 'every G key is listed, as a sequence')
  ok(groups[2].rows.length === K.TRACKER_KEYS.length, 'and every tracker key')
  const rows = groups.flatMap((g) => g.rows)
  ok(rows.every((r) => r.label && Array.isArray(r.keys) && r.keys.length && typeof r.single === 'boolean'), 'every row has keys, a label and whether the setting turns it off')
  ok(rows.filter((r) => !r.single).every((r) => ['⌘', 'Ctrl', '←', 'Esc'].includes(r.keys[0])), 'only a chord, an arrow and Esc stay on with the setting off')
  ok(!rows.some((r) => /[—–]/.test(r.label)), 'no dash in a label')
  ok(K.keysSpoken({ keys: ['G', 'H'], then: true }) === 'G then H', 'a sequence in words')
  ok(K.keysSpoken({ keys: ['⌘', 'K'] }) === 'Command K' && K.keysSpoken({ keys: ['Ctrl', 'K'] }) === 'Control K', 'a chord in words')
  ok(K.keysSpoken({ keys: ['1', '5'], range: true }) === '1 to 5', 'a range in words')
  ok(K.keysSpoken({ keys: ['?'] }) === 'Question mark' && K.keysSpoken({ keys: ['/'] }) === 'Slash' && K.keysSpoken({ keys: ['Esc'] }) === 'Escape', 'marks by name')
})

console.log(`\ncheck-palette: ${passed} passed, ${failures.length} failed`)
if (failures.length) {
  for (const f of failures) console.log(`  ✗ ${f}`)
  process.exit(1)
}
