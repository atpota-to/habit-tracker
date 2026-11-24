// F-sharing (06 §5.17; unit 2o of K2.8, its first part): what the web's own
// shareText.js, shareCompose.js and shareTriggers.js answer, so the Swift
// ports (Util/Social/Share/ShareText.swift, ShareCompose.swift and
// ShareTriggers.swift) are checked against the JS row by row.
//
//   js-sharing-text.json      shareText.js: every export
//   js-sharing-compose.json   shareCompose.js: every export
//   js-sharing-triggers.json  shareTriggers.js: every export
//
// Every case is either on a list of awkward inputs or drawn from a seeded
// generator (mulberry32), so a second run writes the same bytes. Nothing
// here reads the clock; nothing these modules do depends on the zone or the
// locale.
//
// How values are spelled, because JSON cannot hold them all:
// - an argument or a key the JS was not given (`undefined`) is a key left
//   out;
// - a record the JS was given with no `uri` is written with `uri: ''`,
//   which every reader here treats as the JS treats none (`inSpace`,
//   `recordSharePath`, `subject: uri || undefined`), and always with an
//   `rkey`;
// - a string the JS cut inside a surrogate pair (a list note's 140 units, a
//   card's 300) is written without the lone half, and the row says so
//   (`lone`): a Swift string cannot hold the half (06 §2.0.1);
// - a challenge payload whose link holds an empty `title=` or `subtitle=`
//   (a name or a description that is a list) is written without those
//   pairs, and the row says so (`emptyPairs`, with the JS's `jsLink`): the
//   port leaves them out on purpose (06 Build corrections);
// - clampEvery's input is `{ number }` (whole, or the 16 hex digits of its
//   bits, so NaN, an infinity, -0 and a fraction survive), `{ text }` (the
//   Swift side reads it with `jsNumber`), or `{}` for none.
// The Swift suites that read these are ShareTextTests, ShareComposeTests and
// ShareTriggersTests (JSSharingFixture.swift).

const NS = 'to.atpota.tracker'
const DID = 'did:plc:alex'
const MIRA = 'did:plc:mira7okafor7fixturez'
const SPACE = `at://${DID}/space/${NS}.personal/self`
const GROUP = `at://${DID}/space/${NS}.group/3kgroup`
const BLOB = { $type: 'blob', ref: { $link: 'bafkreigh2akiscaildc' }, mimeType: 'image/png', size: 1234 }

/* ---- the generator --------------------------------------------------------- */

function mulberry32(seed) {
  let a = seed >>> 0
  return () => {
    a = (a + 0x6d2b79f5) | 0
    let t = Math.imul(a ^ (a >>> 15), 1 | a)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

function random(seed) {
  const next = mulberry32(seed)
  const int = (lo, hi) => lo + Math.floor(next() * (hi - lo + 1))
  const pick = (list) => list[int(0, list.length - 1)]
  const some = (list, lo, hi) => Array.from({ length: int(lo, hi) }, () => pick(list))
  return { next, int, pick, some, chance: (p) => next() < p }
}

const view = new DataView(new ArrayBuffer(8))
const bitsOf = (x) => {
  view.setFloat64(0, x)
  return view.getBigUint64(0).toString(16).padStart(16, '0')
}
const num = (x) => (Number.isInteger(x) && Math.abs(x) <= 2 ** 53 && !Object.is(x, -0) ? x : bitsOf(x))
// A row with the keys whose value is undefined left out, in the order given.
const row = (fields) => Object.fromEntries(Object.entries(fields).filter(([, v]) => v !== undefined))
const json = (v) => (v === undefined ? undefined : JSON.parse(JSON.stringify(v)))

// A lone half of a surrogate pair, which a Swift string cannot hold.
const LONE = /[\ud800-\udbff](?![\udc00-\udfff])|(?<![\ud800-\udbff])[\udc00-\udfff]/g
const hasLone = (s) => typeof s === 'string' && new RegExp(LONE.source).test(s)
function anyLone(v) {
  if (typeof v === 'string') return hasLone(v)
  if (Array.isArray(v)) return v.some(anyLone)
  if (v && typeof v === 'object') return Object.values(v).some(anyLone)
  return false
}
function dropLone(v) {
  if (typeof v === 'string') return v.replace(LONE, '')
  if (Array.isArray(v)) return v.map(dropLone)
  if (v && typeof v === 'object') return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, dropLone(x)]))
  return v
}
// The answer as a row holds it: `lone` when the JS's held a half pair.
const answer = (r) => ({ lone: anyLone(r) || undefined, result: json(dropLone(r)) ?? null })

// A challenge payload as the port writes it: og.js keeps a `title` or a
// `subtitle` whose raw value is truthy and prints as "" (a list) as an
// empty pair, which AppLinks leaves out (06 Build corrections, unit 2o
// fixer round 1). The row says so (`emptyPairs`) and keeps the JS's link
// as it was (`jsLink`).
const EMPTY_PAIR = /^(title|subtitle)=$/
function withoutEmptyPairs(url) {
  const at = url.indexOf('?')
  if (at < 0) return url
  return url.slice(0, at + 1) + url.slice(at + 1).split('&').filter((part) => !EMPTY_PAIR.test(part)).join('&')
}
function emptyPairs(a) {
  const p = a.result
  if (!p || withoutEmptyPairs(p.link) === p.link) return a
  const link = withoutEmptyPairs(p.link)
  const embed = p.embed ? { ...p.embed, external: { ...p.embed.external, uri: withoutEmptyPairs(p.embed.external.uri) } } : p.embed
  return { ...a, emptyPairs: true, jsLink: p.link, result: { ...p, link, embed, ogImageUrl: withoutEmptyPairs(p.ogImageUrl) } }
}

// Stops when a module exports a name this file does not read, so a new
// function cannot go unported unnoticed.
function readsAll(fail, file, module, read) {
  for (const name of Object.keys(module)) if (!read.includes(name)) fail(`${file} exports ${name}, which sharing.mjs does not read: add its rows, and its port`)
  for (const name of read) if (!(name in module)) fail(`${file} no longer exports ${name}`)
}

// appLink.js#appOrigin reads the page's origin; a pinned `window` is the
// page. Every row says its origin ("" for none).
function atOrigin(origin, fn) {
  const had = 'window' in globalThis
  const before = globalThis.window
  if (origin) globalThis.window = { location: { origin } }
  try {
    return fn()
  } finally {
    if (had) globalThis.window = before
    else delete globalThis.window
  }
}

/* ---- records ----------------------------------------------------------------- */

const T = (substrate, rkey, value, { space = null, uri } = {}) => ({
  substrate,
  uri: uri ?? (space ? `${space}/${DID}/${NS}.${substrate}/${rkey}` : `at://${DID}/${NS}.${substrate}/${rkey}`),
  rkey,
  ...(space ? { space } : {}),
  value: { $type: `${NS}.${substrate}`, createdAt: '2026-09-01T08:00:00.000Z', ...value },
})
const E = (rkey, value) => ({ uri: `at://${DID}/${NS}.entry/${rkey}`, rkey, value: { $type: `${NS}.entry`, ...value } })

const run = T('number', 'run', { name: 'Run', unit: 'km', scale: 1, visibility: 'public', goal: { type: 'reach', aggregation: 'sum', targetValue: 200, period: 'week', scope: 'current' } })
const water = T('number', 'water', { name: 'Water', unit: 'glasses', visibility: 'public' })
const stretch = T('number', 'stretch', { name: 'Stretch', visibility: 'public', goal: { type: 'streak' } })
const mood = T('number', 'mood', { name: 'Mood', visibility: 'unlisted' })
const noVis = T('number', 'novis', { name: 'Weight' })
const odd = T('number', 'odd', { name: '  Caf\u00e9\u00a0au   lait  ', visibility: 'public' })
const accent = T('number', 'accent', { name: 'e\u0301clair', visibility: 'unlisted' })
const precomposed = T('number', 'precomposed', { name: '\u00e9clair', visibility: 'unlisted' })
const unnamed = T('number', 'unnamed', { visibility: 'public' })
const blankName = T('number', 'blank', { name: '   ', visibility: 'unlisted' })
const longName = T('number', 'long', { name: `Tracker ${'x'.repeat(50)} 🏃🏽‍♀️`, visibility: 'public' })
const numberName = T('number', 'numname', { name: 5, visibility: 'unlisted' })
const capital = T('number', 'capital', { name: 'Capital', visibility: 'Public' })
const pulse = T('number', 'p1', { name: 'Resting pulse', visibility: 'public' }, { space: SPACE })
const uriOnly = T('number', 'p2', { name: 'Space by uri', visibility: 'public' }, { uri: `${GROUP}/${DID}/${NS}.number/p2` })
const spaceKey = T('number', 'sk', { name: 'Space by key', visibility: 'public' }, { space: GROUP, uri: `at://${DID}/${NS}.number/sk` })
const read = T('time', 'read', { name: 'Reading', visibility: 'public' })
const garden = T('list', 'garden', { name: 'Garden log', visibility: 'public' })
const noUri = { substrate: 'number', uri: '', rkey: 'nouri', value: { name: 'No address', visibility: 'public' } }
const TRACKERS = [run, water, stretch, mood, noVis, odd, accent, precomposed, unnamed, blankName, longName, numberName, capital, pulse, uriOnly, spaceKey, read, garden, noUri]

// The records the rows hand over, written once under `records`: a row names
// one as `{ "$ref": key }`, so a record is not repeated in every row.
const POOL = new Map()
const records = {}
function pool(key, record) {
  POOL.set(record, key)
  records[key] = record
  return record
}
function refs(v) {
  if (v && typeof v === 'object' && POOL.has(v)) return { $ref: POOL.get(v) }
  if (Array.isArray(v)) return v.map(refs)
  if (v && typeof v === 'object') return Object.fromEntries(Object.entries(v).map(([k, x]) => [k, refs(x)]))
  return v
}
for (const t of TRACKERS) pool(`tracker:${t.rkey}`, t)

const offEntry = E('off', { visibility: 'unlisted' })
const pubEntry = E('pub', { visibility: 'public' })
const bareEntry = E('bare', {})
const capEntry = E('cap', { visibility: 'Unlisted' })
for (const e of [offEntry, pubEntry, bareEntry, capEntry]) pool(`entry:${e.rkey}`, e)
const ENTRY_SETS = [undefined, [], [offEntry], [pubEntry], [pubEntry, offEntry], [bareEntry], [capEntry]]

/* ---- shareText ------------------------------------------------------------------ */

const NAMES = [undefined, '', '  ', 'Run', 'Reading time', 'Caf\u00e9 au lait', 'e\u0301clair', '🏃🏽‍♀️ Run', 'Garden\tlog', '\u00a0Mood\u00a0', 'x'.repeat(45), 'Line\u2028two']
const VALUES = [undefined, '', '5 km', '1h 30m', '14.1 of 20 km', '50% complete', '  ', '😀😀😀', '0']
const STREAKS = [undefined, 0, 1, 2, 7, 30, -3]
const NOTES = [
  undefined, '', '   ', '  Garlic\n in  ', 'Garlic in', 'x'.repeat(150), `${'a'.repeat(139)}😀tail`, `${'a'.repeat(138)}😀tail`,
  `${'a'.repeat(140)}b`, '\u00a0x\u2028y\u3000z ', 'Mulched\u0085beds', '\u200bzero\u200b', '\ufeffbom\ufeff', '\u180eMongolian',
]
const CUSTOMS = [undefined, '', '  Honest.  ', '\u00a0', 'Keeping myself honest.', '\ufeffBOM\ufeff', 'two\nlines']
const KINDS = [undefined, 'number', 'time', 'list', 'project', 'dataset', 'game', 'habit']
const EVENTS = [undefined, 'log', 'goal', 'record', 'streak']
const PERIODS = [undefined, '', 'this week', 'in the last 14 days']
const BOOLS = [undefined, true, false]
const LINKS = ['/s?kind=log&title=Run', 'https://app.test/s?x=1', '']
const HANDLES = [undefined, '', 'alex.test', '@alex.test', '@', '@@x', ' sp ace ', 'alexrivera.bsky.social']
const DIDS = [undefined, '', DID, 'did:web:a.test']
const TOS = [undefined, '', '/', '/profile/alex.test', '/challenges', '/friends?x=1&y=2']
const SESSIONS = [
  undefined, null, {}, { did: DID }, { handle: 'alex.test' }, { did: DID, handle: 'alex.test' }, { did: DID, handle: '@alex.test' },
  { did: DID, handle: '' }, { did: DID, handle: '@' }, { handle: '@' }, { did: '', handle: '' }, { did: 'did:plc:preview7harness7fixturez', handle: 'alexrivera.bsky.social' },
  { did: DID, handle: '\u00dcn\u00efcode.test' },
]
const FIGURES = [
  undefined, {}, { valueText: '14.1 of 20 km', period: 'this week' }, { valueText: '5 km', total: true, streak: 4 }, { streak: 7 },
  { valueText: '1h 30m', streak: 3 }, { valueText: '', period: 'this week' }, { valueText: '71.4 kg' }, { valueText: '20.3 of 20 km', period: 'this week', streak: 2 },
  { streak: -2, valueText: '3' }, { valueText: 'a & b = c?', period: 'in the last 14 days' },
]
const SHARES = [undefined, null, {}, { includeStreak: false }, { includeStreak: true, message: 'Keeping myself honest.' }, { includeStreak: false, message: '  Mine.  ' },
  { includeStreak: 0 }, { message: '  ' }, { message: 5 }, { includeStreak: 'false' }, { message: true }]
const ORIGINS = ['', '', '', 'https://app.test']

// shareText's own arguments, as each function takes them.
function textRows(T_, fail, { times = 1, seed = 0 } = {}) {
  const r = random(20261124 + seed)
  const out = {}

  const lpt = []
  const listed = [
    {}, { trackerName: 'Run', valueText: '5 km' }, { trackerName: 'Run', valueText: '5 km', streak: 3 }, { trackerName: 'Run', valueText: '5 km', streak: 1 },
    { trackerName: 'Run', valueText: '5 km', period: 'this week' }, { trackerName: 'Run', valueText: '5 km', total: true, streak: 4 },
    { trackerName: 'Run', streak: 4 }, { trackerName: 'Run', event: 'goal' }, { trackerName: 'Run', event: 'goal', valueText: '20 km', period: 'this week' },
    { trackerName: 'Run', event: 'record', valueText: '9 km', period: 'this week' }, { trackerName: 'Run', event: 'streak', streak: 7 },
    { trackerName: 'Run', event: 'streak' }, { trackerName: 'Read', kind: 'time', valueText: '1h 30m', streak: 2 }, { trackerName: 'Read', kind: 'time' },
    { trackerName: 'Garden', kind: 'list', note: '  Garlic\n in  ' }, { trackerName: 'Garden', kind: 'list' }, { trackerName: 'Garden', kind: 'list', note: 'x'.repeat(150) },
    { trackerName: 'Shed', kind: 'project', valueText: '50% complete' }, { trackerName: 'Shed', kind: 'project' },
    { trackerName: 'Run', valueText: '5 km', custom: '  Honest.  ' }, { trackerName: 'Run', valueText: '5 km', custom: '   ' },
    { trackerName: 'Weight', kind: 'number', valueText: '82.4 kg', includeStreak: false }, { trackerName: 'Weight', kind: 'number', valueText: '82.4 kg' },
    { trackerName: 'Garden log', kind: 'list', note: 'Garlic in' },
  ]
  for (const args of listed) lpt.push(args)
  for (let i = 0; i < 100 * times; i++) {
    lpt.push(row({
      trackerName: r.pick(NAMES), kind: r.pick(KINDS), valueText: r.pick(VALUES), streak: r.pick(STREAKS), note: r.pick(NOTES), custom: r.pick(CUSTOMS),
      includeStreak: r.pick(BOOLS), event: r.pick(EVENTS), period: r.pick(PERIODS), total: r.pick(BOOLS),
    }))
  }
  // A note cut inside a pair, for each event and kind.
  for (const kind of ['list']) for (const note of NOTES.slice(6, 8)) lpt.push({ trackerName: 'Garden', kind, note })
  out.logPostText = lpt.map((args) => ({ args, ...answer(T_.logPostText(args)) }))
  if (!out.logPostText.some((x) => x.lone)) fail('no logPostText row cuts a pair in two')

  const lce = [
    { link: 'L', trackerName: 'Run', valueText: '5 km' }, { link: 'L', event: 'goal', valueText: '5 km', period: 'this week' }, { link: 'L', trackerName: 'Run', event: 'record' },
    { link: 'L', trackerName: 'Run', event: 'streak', streak: 7 }, { link: 'L', trackerName: 'Run', event: 'streak', streak: 7, nameOnly: true }, { link: '', trackerName: 'Run' },
    { link: 'L', trackerName: 'Run', image: BLOB, valueText: '5 km' }, { link: 'L', trackerName: '😀'.repeat(160) }, { link: 'L', trackerName: `a${'😀'.repeat(160)}` },
  ]
  for (let i = 0; i < 35 * times; i++) {
    lce.push(row({
      link: r.pick(LINKS), trackerName: r.pick(NAMES), event: r.pick(EVENTS), valueText: r.pick(VALUES), streak: r.pick(STREAKS),
      image: r.chance(0.2) ? BLOB : undefined, period: r.pick(PERIODS), nameOnly: r.pick(BOOLS),
    }))
  }
  out.logCardEmbed = lce.map((args) => ({ args, ...answer(T_.logCardEmbed(args)) }))

  const ap = [
    { args: { name: 'Run', substrate: 'number', event: 'streak', figure: { streak: 7 }, handle: 'alex.test', ref: '@alex.test' } },
    { args: { name: '  ', substrate: 'time', figure: { valueText: '1h 30m', streak: 3 } } },
    { args: { name: 'Run', substrate: 'number', figure: { valueText: '14.1 of 20 km', period: 'this week' }, handle: 'alexrivera.bsky.social', ref: 'alexrivera.bsky.social' } },
    { args: { name: 'Weight', substrate: 'number', figure: { valueText: '82.4 kg' }, share: { includeStreak: false, message: 'Keeping myself honest.' } } },
    { args: { name: 'Kitchen reno', substrate: 'project', figure: { valueText: '50% complete' }, share: { includeStreak: false } } },
    { origin: 'https://app.test', args: { name: 'Run', substrate: 'number', event: 'goal', figure: { valueText: '20.3 of 20 km', period: 'this week' }, ref: 'did:plc:alex', to: '/profile/alex.test' } },
  ]
  for (let i = 0; i < 40 * times; i++) {
    ap.push({
      origin: r.pick(ORIGINS),
      args: row({
        name: r.pick(NAMES), substrate: r.pick(KINDS), event: r.pick(EVENTS), figure: r.pick(FIGURES), note: r.pick(NOTES), share: r.pick(SHARES),
        handle: r.pick(HANDLES), ref: r.pick([...HANDLES, 'did:plc:alex']), to: r.pick(TOS),
      }),
    })
  }
  out.accountabilityPost = ap.map(({ origin = '', args }) => ({ origin, args: refs(args), ...answer(atOrigin(origin, () => T_.accountabilityPost(args))) }))

  const UNITS = [undefined, '', 'km', 'glasses', 'pages read']
  const GOALS = [undefined, 'streak', 'limit', 'reach', 'range', '']
  out.challengeInviteText = [{}, ...Array.from({ length: 40 * times }, () => row({ challengeName: r.pick(NAMES), unit: r.pick(UNITS), goalType: r.pick(GOALS) }))]
    .map((args) => ({ args, ...answer(T_.challengeInviteText(args)) }))
  out.challengeCardEmbed = [{ link: 'L' }, { link: '' }, { link: 'L', challengeName: 'Long', description: `a${'😀'.repeat(520)}` }, ...Array.from({ length: 25 * times }, () => row({ link: r.pick(LINKS), challengeName: r.pick(NAMES), description: r.pick([undefined, '', 'Most km in October.']) }))]
    .map((args) => ({ args, ...answer(T_.challengeCardEmbed(args)) }))
  out.referralInviteText = T_.referralInviteText()
  out.inviteCardEmbed = [...HANDLES.map((handle) => row({ link: 'L', handle })), { link: '', handle: 'a' }].map((args) => ({ args, ...answer(T_.inviteCardEmbed(args)) }))
  const SUBS = [undefined, '', 'this week', '3 charts']
  out.widgetPostText = [{}, ...Array.from({ length: 40 * times }, () => row({ title: r.pick(NAMES), valueText: r.pick(VALUES), sublabel: r.pick(SUBS) }))]
    .map((args) => ({ args, ...answer(T_.widgetPostText(args)) }))
  out.widgetCardEmbed = [{ link: 'L' }, ...Array.from({ length: 40 * times }, () => row({ link: r.pick(LINKS), title: r.pick(NAMES), valueText: r.pick(VALUES), image: r.chance(0.2) ? BLOB : undefined }))]
    .map((args) => ({ args, ...answer(T_.widgetCardEmbed(args)) }))

  const URIS = [
    undefined, '', 'at://did:plc:a/to.atpota.tracker.number/r', 'at://a/b/c', 'at://a/b/c/d', 'at://a//c', 'at://a/b/', 'at:///b/c', 'at://a/b/c?x=1#y',
    'AT://a/b/c', ' at://a/b/c', 'at://a/b/c ', 'at://a/b/c\n', 'at://a/b', `${SPACE}/${DID}/${NS}.number/p1`, SPACE, 'https://a/b/c', 'at://\u00e9/b/c', 'at://a/b/😀',
    'at://did:plc:a/app.bsky.feed.post/3kpost', 'at://a/b/c#',
  ]
  out.recordSharePath = URIS.map((uri) => row({ uri, ...answer(T_.recordSharePath(uri)) }))
  out.challengeSharePath = URIS.map((uri) => row({ uri, ...answer(T_.challengeSharePath(uri === undefined ? {} : { uri })) }))
  out.profileSharePath = SESSIONS.map((session) => row({ session, ...answer(T_.profileSharePath(session)) }))
  const PLACES = [null, {}, { space: SPACE }, { space: '' }, { uri: `${SPACE}/${DID}/${NS}.number/p1` }, { uri: `at://${DID}/space` }, { uri: `at://${DID}/x/space` },
    { uri: 'at://a/b/c' }, { uri: 'at:/a/space/x' }, { space: GROUP, uri: 'at://a/b/c' }, { uri: `at:///space/${NS}.group/x` }]
  out.inSpace = PLACES.map((record) => ({ record, result: T_.inSpace(record) }))
  out.shareableTracker = [null, ...TRACKERS].map((tracker) => ({ tracker: refs(tracker), result: T_.shareableTracker(tracker) }))

  const MENTION_POOL = [
    null, { did: MIRA, handle: 'mira.test', avatar: 'x' }, { did: MIRA, handle: '@mira.test' }, { did: 'did:plc:nohandle', handle: '' }, { did: 'did:plc:a', handle: ' @x ' },
    { did: 'did:plc:a', handle: 'y' }, { did: 'did:plc:b', handle: '@' }, { did: 'did:plc:c', handle: 'z' }, { handle: 'nodid' }, { did: '', handle: 'emptydid' },
    { did: 'did:plc:d', handle: '\u00a0@w\u00a0' }, { did: 'did:plc:e\u0301', handle: 'e1' }, { did: 'did:plc:\u00e9', handle: 'e2' }, { did: 'did:plc:f', handle: '@@ff' },
    { did: 'did:plc:g', displayName: 'No handle', status: 'missing' },
  ]
  const mentionLists = [[], [null], MENTION_POOL, [MENTION_POOL[4], MENTION_POOL[5], MENTION_POOL[6], MENTION_POOL[7]], ...Array.from({ length: 30 * times }, () => r.some(MENTION_POOL, 0, 6))]
  out.cleanMentions = mentionLists.map((mentions) => ({ mentions, ...answer(T_.cleanMentions(mentions)) }))

  const autumnValue = {
    name: 'Autumn kilometres', description: 'Most km in October.', substrate: 'number', goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase' },
    template: { inputMethod: 'value', unit: 'km', scale: 1 }, startDate: '2026-10-01T11:00:00.000Z', endDate: '2026-10-31T12:00:00.000Z', visibility: 'public',
  }
  const CH = (rkey, value, extra = {}) => pool(`challenge:${rkey}`, { uri: `at://${MIRA}/${NS}.challenge/${rkey}`, rkey, value: { $type: `${NS}.challenge`, ...value }, ...extra })
  const CHALLENGES = [
    { challenge: CH('c1', autumnValue) },
    { challenge: CH('c2', { ...autumnValue, description: '' }) },
    { challenge: CH('c3', { substrate: 'time', goal: { type: 'streak' } }) },
    { challenge: CH('c4', { name: 'Less sugar', goal: { type: 'limit', direction: 'decrease' }, template: { unit: 'g' } }) },
    { challenge: CH('c5', { name: 'Steps', goal: { type: 'reach', direction: 'decrease' }, template: { unit: 'kg' } }) },
    { challenge: CH('c6', { name: 'Shed', substrate: 'project' }) },
    { challenge: CH('c7', { name: 5, description: 7, goal: 'streak', template: 'km' }) },
    { challenge: CH('c8', { name: 'Range', goal: { type: 'range' }, template: { unit: 5 } }) },
    { challenge: CH('c9', autumnValue, { space: GROUP }) },
    { challenge: pool('challenge:c10', { uri: `${GROUP}/${DID}/${NS}.challenge/c10`, rkey: 'c10', value: autumnValue }) },
    { challenge: pool('challenge:c11', { uri: '', rkey: 'c11', value: autumnValue }) },
    { challenge: pool('challenge:c12', { uri: 'https://x.test/c', rkey: 'c12', value: { name: 'Odd uri' } }) },
    { bare: true, challenge: { substrate: 'number', goal: { type: 'streak' } } },
    { bare: true, challenge: { name: 'Bare', template: { unit: 'km' } } },
    { bare: true, challenge: { name: 'Bare with uri', uri: `at://${MIRA}/${NS}.challenge/b1` } },
    { bare: true, challenge: { name: 'Bare in a space', space: SPACE } },
    { bare: true, challenge: { name: 'Bare by its uri', uri: `${SPACE}/${DID}/${NS}.challenge/b2` } },
    { bare: true, challenge: {} },
    { bare: true },
  ]
  const cip = []
  for (const c of CHALLENGES) cip.push({ ...c, mentions: [MENTION_POOL[1], MENTION_POOL[3], null], session: { did: DID, handle: 'alex.test' } })
  cip.push({ ...CHALLENGES[0], to: '/challenges', session: { did: DID, handle: 'alex.test' } })
  for (let i = 0; i < 20 * times; i++) {
    cip.push(row({ ...r.pick(CHALLENGES), mentions: r.chance(0.7) ? r.some(MENTION_POOL, 0, 4) : undefined, session: r.pick(SESSIONS), to: r.pick(TOS), origin: r.pick(ORIGINS) }))
  }
  // A name, a description or a unit that is a list: truthy, printing as
  // "" (another person's record can hold one). Not drawn from above, so
  // the drawn rows keep their bytes.
  const listy = [
    CH('l1', { name: [] }), CH('l2', { name: [''], template: { unit: [null] } }), CH('l3', { name: 'Lists', description: [], template: { unit: [] } }),
    CH('l4', { description: [''], goal: { type: 'streak' }, template: { unit: [] } }), CH('l5', { name: [[]], description: [] }),
  ]
  for (const [k, challenge] of listy.entries()) cip.push(k % 2 ? { challenge, origin: 'https://app.test' } : { challenge, session: { did: DID, handle: 'alex.test' } })
  cip.push({ bare: true, challenge: { name: [], template: { unit: [] } } })
  out.challengeInvitePayload = cip.map(({ origin = '', ...args }) => {
    const { bare, ...jsArgs } = args
    return row({ origin, args: refs(args), ...emptyPairs(answer(atOrigin(origin, () => T_.challengeInvitePayload(jsArgs)))) })
  })
  if (!out.challengeInvitePayload.some((x) => x.emptyPairs)) fail('no challengeInvitePayload row writes an empty pair')

  const DASHBOARDS = [undefined, null, { uri: `at://${DID}/${NS}.dashboard/b1`, rkey: 'b1', value: { title: 'Weekly review' } },
    { uri: `${SPACE}/${DID}/${NS}.dashboard/b2`, rkey: 'b2', value: {} }, { uri: '', rkey: 'b3', space: SPACE, value: {} }, { uri: '', rkey: 'b4', value: {} }]
  for (const d of DASHBOARDS) if (d) pool(`dashboard:${d.rkey}`, d)
  const rsp = [{ title: 'Autumn', widgetCount: 3, session: { did: DID, handle: 'alex.test' } }, {}, { title: 'B', widgetCount: 1 }]
  for (let i = 0; i < 25 * times; i++) {
    rsp.push(row({ title: r.pick([...NAMES, 'Weekly review']), widgetCount: r.pick([undefined, 0, 1, 2, 5, 12]), session: r.pick(SESSIONS), to: r.pick(TOS), dashboard: r.pick(DASHBOARDS), origin: r.pick(ORIGINS) }))
  }
  out.reportSharePayload = rsp.map(({ origin = '', ...args }) => row({ origin, args: refs(args), ...answer(atOrigin(origin, () => T_.reportSharePayload(args))) }))

  const HEADLINES = [undefined, null, { value: '22.6', unit: 'km', sublabel: 'this week' }, { value: '14.1', unit: 'km' }, { value: ' 3 ', unit: '' }, { value: '', unit: 'km' },
    { value: '3.3', sublabel: 'average, last 30 days' }, { value: `a${'😀'.repeat(20)}`, unit: 'km' }, { value: 'a&b', unit: 'c d', sublabel: '' }]
  const wsp = [
    { heading: 'Run', headline: HEADLINES[2], session: { did: DID } }, { heading: 'Run' }, { heading: 'Mood', headline: HEADLINES[6], tracker: mood },
    { heading: 'Pulse', headline: HEADLINES[6], tracker: pulse }, { heading: 'Run', headline: HEADLINES[3], tracker: run, session: { did: DID, handle: 'alex.test' } },
    { heading: `a${'😀'.repeat(150)}`, headline: HEADLINES[3] }, { heading: '😀'.repeat(150), headline: HEADLINES[3] },
  ]
  for (let i = 0; i < 30 * times; i++) {
    wsp.push(row({ heading: r.pick(NAMES), headline: r.pick(HEADLINES), session: r.pick(SESSIONS), to: r.pick(TOS), tracker: r.pick([undefined, null, ...TRACKERS]), origin: r.pick(ORIGINS) }))
  }
  out.widgetSharePayload = wsp.map(({ origin = '', ...args }) => row({ origin, args: refs(args), ...answer(atOrigin(origin, () => T_.widgetSharePayload(args))) }))

  const TEXTS = [undefined, '', '  ', '5.9 km', '8 of 8', 'Done', `  ${'x'.repeat(80)}  `, 'Good\n\tday', '😀'.repeat(70), `${'y'.repeat(58)}  😀z`]
  const answerOf = () => row({ tracker: r.chance(0.1) ? undefined : r.pick(TRACKERS), text: r.pick(TEXTS), entries: r.pick(ENTRY_SETS) })
  const sa = [null, { tracker: run, text: '5.9 km', entries: [offEntry] }, { tracker: run, text: '5.9 km', entries: [] }, { tracker: run, text: '5.9 km' }, { tracker: mood, text: 'Good' }]
  for (let i = 0; i < 40 * times; i++) sa.push(answerOf())
  out.shareableAnswer = sa.map((a) => ({ answer: refs(a), result: T_.shareableAnswer(a) }))

  const LINES = ['a', '', 'Run: 5.9 km', 'x'.repeat(100), '😀'.repeat(90), 'y'.repeat(200), 'z'.repeat(299), '\u00e9'.repeat(150)]
  const fpl = [{ head: 'H', lines: ['a', 'b'], tail: 'T' }, { lines: ['x'.repeat(200), 'y'.repeat(200), 'z'.repeat(200)] }, {}, { lines: [] }, { head: 'x'.repeat(400) }]
  for (let i = 0; i < 25 * times; i++) fpl.push(row({ head: r.pick([undefined, '', 'Evening check-in done.', 'x'.repeat(120)]), lines: r.chance(0.9) ? r.some(LINES, 0, 9) : undefined, tail: r.pick([undefined, '', 'Check-in streak: 24 days.', '😀'.repeat(100)]) }))
  out.fitPostLines = fpl.map((args) => ({ args, ...answer(T_.fitPostLines(args)) }))

  const many = Array.from({ length: 12 }, (_, i) => ({ tracker: pool(`tracker:t${i}`, T('number', `t${i}`, { name: `Tracker number ${i + 1}`, visibility: 'public' })), text: 'x'.repeat(80) }))
  const csp = [
    { name: 'Evening check-in', answers: [{ tracker: water, text: '8 of 8' }, { tracker: stretch, text: 'Done' }, { tracker: mood, text: 'Good' }, { tracker: run, text: '5.9 km' }, { tracker: pulse, text: '52 bpm' }], session: { did: DID, handle: 'alexrivera.bsky.social' } },
    { name: 'Evening check-in', answers: many, streak: '24 days', session: { did: DID, handle: 'alexrivera.bsky.social' } },
    { name: 'Evening check-in', dateLabel: 'Saturday 17 October', answers: [{ tracker: run, text: '6.1 km' }], streak: '24 days' },
    { answers: [] }, {}, { answers: [{ tracker: run, text: '  ' }] }, { name: 'Evening check-in', answers: [{ tracker: mood, text: 'Good' }], streak: '24 days' },
    { name: 'E', answers: [{ tracker: accent, text: 'a' }, { tracker: precomposed, text: 'b' }, { tracker: accent, text: 'c' }, { tracker: blankName, text: 'd' }, { tracker: unnamed, text: 'e' }] },
  ]
  for (let i = 0; i < 30 * times; i++) {
    csp.push(row({
      name: r.pick([undefined, '', '  ', 'Evening check-in', 'Morning', '😀'.repeat(5)]), dateLabel: r.pick([undefined, '', 'Saturday 17 October']),
      answers: r.chance(0.95) ? Array.from({ length: r.int(0, 7) }, answerOf) : undefined, streak: r.pick([undefined, '', '24 days', '  24   days ', 'x'.repeat(30)]),
      session: r.pick(SESSIONS), to: r.pick(TOS), origin: r.pick(ORIGINS),
    }))
  }
  out.checkinSummaryPayload = csp.map(({ origin = '', ...args }) => row({ origin, args: refs(args), ...answer(atOrigin(origin, () => T_.checkinSummaryPayload(args))) }))
  if (!out.checkinSummaryPayload.some((x) => x.result?.omittedAll) || !out.checkinSummaryPayload.some((x) => x.result?.omitted?.length > 3)) fail('the summary rows miss omittedAll or a long omitted list')

  const rip = [...SESSIONS.map((session) => row({ session })), ...SESSIONS.slice(3, 6).map((session) => row({ session, to: '/friends' }))]
  rip.push({ session: { did: DID, handle: 'alex.test' }, origin: 'https://app.test' })
  out.records = records
  out.referralInvitePayload = rip.map(({ origin = '', ...args }) => row({ origin, args, ...answer(atOrigin(origin, () => T_.referralInvitePayload(args))) }))
  return out
}

/* ---- shareCompose ---------------------------------------------------------------- */

function composeRows(C, fail, { times = 1, seed = 0 } = {}) {
  const r = random(61217 + seed)
  const out = {}
  const POST = 'app.bsky.feed.post'
  const URIS = [undefined, '', `at://${DID}/${POST}/3kpost`, `at://${DID}/${POST}/3k?x`, `at://${DID}/${POST}/3k#y`, `at://${DID}/${POST}/a b`, `at://${DID}/${POST}/`,
    `at://${DID}/${NS}.number/run`, `at://${DID}/${POST}/3k/extra`, `AT://${DID}/${POST}/3k`, `at://did:web:\u00e9.test/${POST}/\u00fc`, `at://${DID}/${POST}/3kpost\n`]
  const HS = [undefined, '', 'alexrivera.bsky.social', '@alex.test', '  @alex.test ', '@ alex', 'a/b?c', '\u00fc.test', ' ']
  out.bskyPostUrl = URIS.flatMap((uri) => HS.map((handle) => row({ uri, handle, ...answer(C.bskyPostUrl(uri, handle)) })))

  const EMBED = { $type: 'app.bsky.embed.external', external: { uri: 'https://x.test', title: 't', description: 'd' } }
  const PAYLOADS = [null, {}, { message: 'x' }, { message: '  ' }, { link: 'https://x' }, { mentions: [{ did: MIRA }] }, { mentions: [] }, { embed: EMBED },
    { embed: { external: { uri: '' } } }, { message: '\u00a0\ufeff' }, { message: '\u200b' }, { kind: 'challenge' }, { kind: 'invite', message: 'Hi' }]
  out.isComposable = PAYLOADS.map((payload) => ({ payload, result: C.isComposable(payload) }))
  const SUBJ = [undefined, '', `${SPACE}/${DID}/${NS}.number/p1`, `at://${DID}/${NS}.number/run`, SPACE, `at://${DID}/space`]
  out.namesSpace = [null, ...SUBJ.flatMap((subject) => SUBJ.map((trackerUri) => row({ subject, trackerUri })))].map((payload) => ({ payload, result: C.namesSpace(payload) }))

  const M = [
    { did: MIRA, handle: 'mira.test', status: 'ok' }, { did: MIRA, handle: '' }, { did: 'did:plc:j', handle: 'jonas.test' }, { did: '', handle: 'x' }, { handle: 'nodid' },
    { did: 'did:plc:nobody7fixturez1', status: 'missing' }, { did: 'did:plc:nobody7fixturez1', displayName: 'Nobody', status: 'missing' }, { did: 'did:plc:nobody7fixturez1', status: 'finding' },
    { did: 'did:plc:k', handle: '@kay.test', status: 'finding' }, { did: 'did:plc:l', handle: 'el.test', status: 'missing' }, { did: 'did:web:a.test' }, { displayName: '  Name  ' }, {},
    { did: 'did:plc:m', handle: 'em.test', status: 'bogus' }, { did: 'did:plc:😀😀😀😀😀😀', handle: '' }, { did: 'did:plc:n', handle: '😀'.repeat(4) }, { did: 'did:plc:o', handle: '@' },
  ]
  const lists = [[], [M[0]], [M[1]], [M[0], M[2]], M, ...Array.from({ length: 25 * times }, () => r.some(M, 0, 5))]
  out.postableMentions = lists.map((mentions) => ({ mentions, result: C.postableMentions(mentions).map((m) => mentions.indexOf(m)) }))

  const MSGS = [undefined, null, '', 'Hello', 'Hi', '  ', 'x'.repeat(295), 'x'.repeat(305), 'x'.repeat(301), '😀'.repeat(150), '👍🏽', 'e\u0301'.repeat(150), 'y'.repeat(284)]
  const db = []
  for (const message of MSGS) for (const mentions of [[], [M[0]], [M[1]], [M[0], M[2]]]) db.push(row({ message, mentions }))
  for (let i = 0; i < 40 * times; i++) db.push(row({ message: r.pick(MSGS), mentions: r.some(M, 0, 4), max: r.pick([undefined, 300, 10, 0, 1]) }))
  out.draftBudget = db.map((args) => ({ args, result: C.draftBudget(args.message, args.mentions, args.max) }))

  const budgets = [null, ...out.draftBudget.filter((_, i) => i % 4 === 0).slice(0, 16).map((x) => x.result), { used: 5, left: 0, max: 3, over: 2 }, { used: 0, left: 300, max: 300, over: 0 }]
  out.budgetWords = budgets.flatMap((budget) => [[], [M[0]], [M[1]], [M[0], M[2]]].map((mentions) => ({ budget, mentions, result: C.budgetWords(budget, mentions) })))
  out.overWords = budgets.flatMap((budget) => [[], [M[0]], [M[1]]].map((mentions) => ({ budget, mentions, result: C.overWords(budget, mentions) })))

  const DIDS = [undefined, null, '', 'did:web:a.test', 'did:plc:nobody7fixturez1', '0123456789abcdef', '0123456789abcdefg', 'did:plc:😀😀😀😀😀😀', 'did:plc:ab😀cdefg']
  out.shortDid = DIDS.map((did) => row({ did, ...answer(C.shortDid(did)) }))
  out.mentionName = [null, ...M].map((m) => ({ m, ...answer(C.mentionName(m)) }))
  out.mentionWords = [null, ...M].map((m) => ({ m, ...answer(C.mentionWords(m)) }))

  const CB_PAYLOADS = [undefined, null, { kind: 'log', message: 'Hi' }, { subject: `${SPACE}/${DID}/${NS}.number/p1` }, { trackerUri: `${SPACE}/${DID}/${NS}.number/p1` }, { subject: `at://${DID}/${NS}.number/run` }]
  const cb = []
  const CB_MESSAGES = [undefined, '', '   ', 'Hi', 'x'.repeat(301), 'x'.repeat(290)]
  const CB_STATES = [[undefined, undefined], [false, undefined], [undefined, false], [false, false], [true, true]]
  // Each payload with each message once (online, signed in), each state once, then drawn rows.
  for (const payload of CB_PAYLOADS) for (const message of CB_MESSAGES) cb.push(row({ payload, message, mentions: [] }))
  for (const payload of CB_PAYLOADS) for (const [online, signedIn] of CB_STATES) cb.push(row({ payload, message: 'Hi', mentions: [M[0]], online, signedIn }))
  for (let i = 0; i < 80 * times; i++) {
    const [online, signedIn] = r.pick(CB_STATES)
    cb.push(row({ payload: r.pick(CB_PAYLOADS), message: r.pick(CB_MESSAGES), mentions: r.pick([[], [M[0]], [M[1]], [M[0], M[2]]]), online, signedIn }))
  }
  out.composeBlocker = cb.map((args) => ({ args, result: C.composeBlocker(args) }))
  const blockers = [null, { kind: 'over', text: 'Too long by 5.' }, { kind: 'offline', text: 'You\u2019re offline. Posting needs a connection.' }, { kind: 'empty', text: 'Write something to post.' },
    { kind: 'space', text: 'x' }, { kind: 'signed-out', text: 'y' }, { kind: 'offline' }, { kind: 'over' }]
  out.blockerAnnouncement = blockers.map((blocker) => ({ blocker, result: C.blockerAnnouncement(blocker) }))

  const TR = (visibility, extra = {}) => ({ uri: `at://${DID}/${NS}.number/run`, rkey: 'run', value: { name: 'Run', ...(visibility === undefined ? {} : { visibility }) }, ...extra })
  const OFF = [null, TR('public'), TR('unlisted'), TR(undefined), TR('bogus'), TR('Public'), { uri: TR().uri, rkey: 'run', value: { visibility: 'unlisted' } },
    { uri: TR().uri, rkey: 'run', value: { name: '  ', visibility: 'unlisted' } }, { uri: TR().uri, rkey: 'run', value: { name: 7, visibility: 'unlisted' } },
    TR('unlisted', { space: SPACE }), { uri: `${SPACE}/${DID}/${NS}.number/p1`, rkey: 'p1', value: { name: 'P', visibility: 'unlisted' } },
    { uri: TR().uri, rkey: 'run', value: { name: ' R\u00fcn ', visibility: 'unlisted' } }]
  out.offProfileName = OFF.flatMap((tracker) => [undefined, 'public', 'unlisted', 'bogus', '', 'Public'].map((visibility) => row({ tracker, visibility, ...answer(C.offProfileName(tracker, { visibility })) })))

  const CP = [null, {}, { omittedAll: true }, { omittedAll: false, omitted: ['Mood'] }, { omitted: ['Mood', 'Resting pulse'] }, { omitted: ['A', 'B', 'C'] },
    { omitted: ['A', 'B', 'C', 'D'] }, { omitted: ['', 'A', ''] }, { omitted: [] }, { omitted: ['', '', '', '', 'X'] }, { message: 'x', visibility: 'unlisted' }]
  const cp = []
  const CP_MENTIONS = [[], [M[0]], [M[0], M[2]], [M[1]], [{ did: 'x', handle: '@at' }]]
  const CP_OFF = [undefined, null, '', 'Mood', '  ', ' Run ']
  for (const payload of CP) for (const offProfile of CP_OFF) cp.push(row({ payload, mentions: [], offProfile }))
  for (const mentions of CP_MENTIONS) for (const offProfile of CP_OFF) cp.push(row({ payload: {}, mentions, offProfile }))
  for (let i = 0; i < 60 * times; i++) cp.push(row({ payload: r.pick(CP), mentions: r.pick(CP_MENTIONS), offProfile: r.pick(CP_OFF) }))
  out.composerPrivacy = cp.map((args) => ({ args, result: C.composerPrivacy(args) }))

  const NAMES = [undefined, null, '', '  ', 'Run', ' Run ', '😀', 'e\u0301']
  out.firstRunLine = NAMES.map((name) => row({ name, ...answer(C.firstRunLine(name)) }))
  out.notNowWords = NAMES.map((name) => row({ name, ...answer(C.notNowWords(name)) }))
  out.autoShareWords = [{}, ...[true, false].flatMap((enabled) => [true, false, undefined].map((offProfile) => row({ enabled, offProfile })))].map((args) => ({ args, result: C.autoShareWords(args) }))
  out.copiedWords = [null, {}, { kind: 'challenge' }, { kind: 'invite' }, { kind: 'log' }, { kind: 'bogus' }].map((payload) => ({ payload, result: C.copiedWords(payload) }))

  const DP = [null, { message: 'Hi', mentions: [{ did: MIRA, handle: 'mira.test' }] }, { message: 'Hi' }, { message: '', mentions: [] }, {},
    { message: 'e\u0301', mentions: [{ did: MIRA, handle: 'a' }, { did: '', handle: 'b' }] }, { message: 'Hi', mentions: [{ did: MIRA, handle: 'a' }, { did: 'did:plc:j', handle: 'j' }] }]
  const dc = []
  const DC_MESSAGES = [undefined, null, '', 'Hi', 'Hi there', '\u00e9', 'e\u0301']
  const DC_MENTIONS = [[], [{ did: MIRA, handle: 'mira.test', status: 'ok' }], [{ did: MIRA }, { did: 'did:plc:j' }], [{ did: 'did:plc:j' }, { did: MIRA }], [{ handle: 'x' }, { did: MIRA }], [{ did: '' }]]
  for (const payload of DP) for (const message of DC_MESSAGES) dc.push(row({ payload, message, mentions: [] }))
  for (const payload of DP) for (const mentions of DC_MENTIONS) dc.push(row({ payload, message: 'Hi', mentions }))
  for (let i = 0; i < 60 * times; i++) dc.push(row({ payload: r.pick(DP), message: r.pick(DC_MESSAGES), mentions: r.pick(DC_MENTIONS) }))
  out.draftChanged = dc.map((args) => ({ args, result: C.draftChanged(args.payload, args.message, args.mentions) }))
  return out
}

/* ---- shareTriggers ---------------------------------------------------------------- */

function triggerRows(S, { times = 1, seed = 0 } = {}) {
  const out = { TRIGGERS: S.TRIGGERS, STREAK_MILESTONES_NOTE: S.STREAK_MILESTONES_NOTE }
  const GOALS = [undefined, null, {}, { type: null }, { type: 'streak' }, { type: 'reach' }, { type: 'range' }, { type: 'limit' }, { type: 'Streak' }, 'streak', { type: 5 }]
  const SHARE = [undefined, null, {}, { trigger: 'cadence' }, { trigger: 'goal' }, { trigger: 'record' }, { trigger: 'streak' }, { trigger: 'bogus' }, { trigger: '' }, { trigger: 5 }, 'streak']
  // A tracker is written `{ substrate, value }`; the Swift side makes the
  // record (its URI and collection named for the substrate).
  const SUBSTRATES = ['number', 'time', 'list', 'dataset', 'game', 'project', 'habit']
  const tracker = (substrate, value) => ({ substrate, uri: `at://${DID}/${NS}.${substrate}/x`, rkey: 'x', value: { $type: `${NS}.${substrate}`, ...value } })
  const short = (t) => (t ? { substrate: t.substrate, value: Object.fromEntries(Object.entries(t.value).filter(([k]) => k !== '$type')) } : null)
  const goals = [null, ...SUBSTRATES.flatMap((s) => GOALS.map((goal) => tracker(s, row({ goal }))))]
  out.triggersFor = goals.map((t) => ({ tracker: short(t), result: S.triggersFor(t).map((x) => x.value) }))
  const r = random(30 + seed)
  const shares = [null, ...SUBSTRATES.flatMap((s) => SHARE.map((share) => tracker(s, row({ goal: s === 'time' ? { type: 'streak' } : { type: 'reach' }, share }))))]
  for (let i = 0; i < 120 * times; i++) shares.push(tracker(r.pick(SUBSTRATES), row({ goal: r.pick(GOALS), share: r.pick(SHARE) })))
  out.triggerFor = shares.map((t) => ({ tracker: short(t), result: S.triggerFor(t) }))
  const NS_ = [0, -5, 1.9, '12', 400, NaN, undefined, 'x', 365, 1, 2, 364.999, 365.5, -0, Infinity, -Infinity, '', ' 7 ', '0x10', '1e2', null, true, 2 ** 60, 1e-300, -1e-300, '365.9', '-3']
  out.clampEvery = NS_.map((n) => ({
    n: n === undefined ? {} : n === null ? { null: true } : typeof n === 'string' ? { text: n } : typeof n === 'boolean' ? { bool: n } : { number: num(n) },
    result: S.clampEvery(n),
  }))
  out.shareUnitWords = [undefined, 'list', 'project', 'time', 'number', 'dataset', 'game', 'List', ''].map((substrate) => row({ substrate, result: S.shareUnitWords(substrate) }))
  out.everyText = [0, 1, 2, 3, 12, -1].flatMap((n) => [undefined, 'list', 'project', 'time', 'number'].map((substrate) => row({ n, substrate, result: S.everyText(n, substrate) })))
  return out
}

const FIXTURES = {
  'js-sharing-text': async (load, fail, more) => {
    const T_ = await load('src/utils/shareText.js')
    const { APP_NAME, APP_TAGLINE } = await load('src/constants/app.js')
    readsAll(fail, 'shareText.js', T_, [
      'APP_NAME', 'logPostText', 'logCardEmbed', 'accountabilityPost', 'challengeInviteText', 'challengeCardEmbed', 'referralInviteText', 'inviteCardEmbed',
      'widgetPostText', 'widgetCardEmbed', 'GROUPS_PATH', 'BOARD_PATH', 'recordSharePath', 'challengeSharePath', 'profileSharePath', 'inSpace', 'shareableTracker',
      'cleanMentions', 'challengeInvitePayload', 'reportSharePayload', 'widgetSharePayload', 'SUMMARY_ANSWER_MAX', 'shareableAnswer', 'fitPostLines',
      'checkinSummaryPayload', 'referralInvitePayload',
    ])
    if (T_.APP_NAME !== APP_NAME) fail('shareText.js re-exports an APP_NAME that is not constants/app.js\'s')
    return {
      about:
        'shareText.js. Each list is named for its function; `args` is the object the function was handed (keys left out where the JS was given undefined), `result` its answer (null for null), `lone` that the JS answer held half a surrogate pair, left out of `result`. A payload row has `origin`, the page origin the link was built on ("" for none); a challenge row with `bare` handed the JS the challenge\'s value, not a record; one with `emptyPairs` had a `title=` or `subtitle=` with nothing after it in its link and OG image, left out of `result` as the port leaves it out, and `jsLink` is the JS\'s link as it was. A record is `{ "$ref": key }` into `records`, or written in place; it always has `uri` ("" for none) and `rkey`.',
      constants: { APP_NAME, APP_TAGLINE, GROUPS_PATH: T_.GROUPS_PATH, BOARD_PATH: T_.BOARD_PATH, SUMMARY_ANSWER_MAX: T_.SUMMARY_ANSWER_MAX },
      ...textRows(T_, fail, more),
    }
  },
  'js-sharing-compose': async (load, fail, more) => {
    const C = await load('src/utils/shareCompose.js')
    readsAll(fail, 'shareCompose.js', C, [
      'bskyPostUrl', 'isComposable', 'namesSpace', 'postableMentions', 'draftBudget', 'budgetWords', 'shortDid', 'mentionName', 'mentionWords', 'overWords',
      'composeBlocker', 'blockerAnnouncement', 'offProfileName', 'composerPrivacy', 'firstRunLine', 'notNowWords', 'autoShareWords', 'copiedWords', 'draftChanged',
    ])
    return {
      about:
        'shareCompose.js. Each list is named for its function; `args` is what it was handed (keys left out where the JS was given undefined), `result` its answer (null for null), `lone` that the JS answer held half a surrogate pair, left out of `result`. postableMentions answers the indexes of the mentions it kept. Records always have `uri` and `rkey`.',
      ...composeRows(C, fail, more),
    }
  },
  'js-sharing-triggers': async (load, fail, more) => {
    const S = await load('src/utils/shareTriggers.js')
    readsAll(fail, 'shareTriggers.js', S, ['TRIGGERS', 'triggersFor', 'triggerFor', 'STREAK_MILESTONES_NOTE', 'clampEvery', 'shareUnitWords', 'everyText'])
    return {
      about:
        'shareTriggers.js. TRIGGERS verbatim; a tracker is `{ substrate, value }`; triggersFor answers the values of the list it offered. clampEvery\'s `n` is `{ number }` (whole, else its bits in hex), `{ text }`, `{ bool }`, `{ null: true }` or `{}` for undefined.',
      ...triggerRows(S, more),
    }
  },
}

export default function register({ fixture, load, fail }) {
  for (const [name, run] of Object.entries(FIXTURES)) fixture(name, () => run(load, fail, {}), { depth: 2 })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many draws from seeds moved on by `seed`. Nothing here writes a file.
 * A script outside the repo imports this, writes each answer as
 * `<name>.json` into a scratch folder, and runs the Swift suites with
 * TRACKERKIT_SHARING_FIXTURES naming that folder (JSSharingFixture.swift):
 *
 *   for (const name of names) fs.writeFileSync(`${dir}/${name}.json`, JSON.stringify(await build(name, { load, fail, times: 20, seed: 1000 })))
 *
 * Run it in Europe/London and en_US, as the tool runs this module. `load`
 * is import() of a path from the repo root and `fail` throws.
 */
export const names = Object.keys(FIXTURES)
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name](load, fail, { times, seed })
}
