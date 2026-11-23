// F-records (01 §2, §4.7, §6.13 test 14, K1.2): a whole record for each of
// the 23 record lexicons, and the web's own readings of the keys a record
// lens reads with a default, so the Swift lenses (`Model/Records/`) are
// checked against the lexicon files and the JS and not against a spec.
//
//   js-model-records.json   lexicons/*.json: one record per record lexicon
//                           with every declared key set; utils/quicklog.js,
//                           utils/charts.js, utils/challenge.js: the keys
//                           the web writes that no lexicon declares;
//                           utils/engagement.js, utils/game.js,
//                           utils/checkin.js, utils/youSettings.js,
//                           utils/feedItem.js, app/theme.js: how the web
//                           reads a key that is missing or holds something
//                           else
//
// A whole record is made from its lexicon alone: a value for every
// property, by the property's type, format, enum and bounds. So a property
// added to a lexicon is in the fixture at the next run, and a Swift lens
// with no accessor for it fails. The values are made up and differ from
// key to key (a counter runs through each record), so a getter that reads
// its neighbour's key shows.

import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..')
const NS = 'to.atpota.tracker'

const readLexicons = () =>
  fs
    .readdirSync(path.join(ROOT, 'lexicons'))
    .filter((f) => f.endsWith('.json'))
    .sort()
    .map((f) => JSON.parse(fs.readFileSync(path.join(ROOT, 'lexicons', f), 'utf8')))

// A file's text, checked to hold an expression the exporter repeats: the
// web has these readings inline (in a component, in the store), where no
// module can be asked for them. When the file stops reading that way, this
// stops.
function reads(fail, file, expression) {
  const source = fs.readFileSync(path.join(ROOT, file), 'utf8')
  if (!source.includes(expression)) fail(`${file} no longer holds \`${expression}\`, the reading this exporter repeats`)
}

/* ---- a whole record from its lexicon ---------------------------------------- */

// Words for the keys whose value has a form of its own.
const WORDS = {
  date: '2026-10-20',
  time: '07:30',
  checkin: 'evening',
  color: 'moss',
  icon: '🏃',
  unit: 'km',
  handle: 'alex.example.com',
  expr: 'reps * weight',
  via: 'link',
}

// The first `bytes` UTF-8 bytes and `graphemes` characters of `text`, whole
// characters only.
function cut(text, bytes, graphemes) {
  let out = ''
  let count = 0
  for (const ch of text) {
    if (graphemes != null && count >= graphemes) break
    if (bytes != null && Buffer.byteLength(out + ch) > bytes) break
    out += ch
    count += 1
  }
  return out
}

function wholeRecord(lexicon, fail) {
  let n = 0
  const next = () => (n += 1)

  const string = (key, schema) => {
    const listed = schema.enum || schema.knownValues
    // The last value listed: where there is a default it is the first.
    if (listed) return listed[listed.length - 1]
    switch (schema.format) {
      case 'datetime':
        return new Date(Date.UTC(2026, 9, 20, 8, 0, 0) + next() * 60000).toISOString()
      case 'at-uri':
        return `at://did:plc:abc/${NS}.number/3k${String(next()).padStart(3, '0')}`
      case 'did':
        return `did:plc:abc${next()}`
      case 'nsid':
        return 'app.bsky.feed.post'
      case undefined:
        return cut(WORDS[key] ?? `${key} ${next()}`, schema.maxLength, schema.maxGraphemes)
      default:
        return fail(`${lexicon.id}: a string of format ${schema.format} (${key}) is new to this exporter`)
    }
  }

  const integer = (schema) => {
    const lo = schema.minimum
    const hi = schema.maximum
    const i = next()
    // Counted down from the top where there are two bounds and up from the
    // bottom where there is one, so two neighbours do not land on one value.
    if (lo != null && hi != null) return hi - (i % (hi - lo + 1))
    if (lo != null) return lo + i
    if (hi != null) return hi - i
    return i
  }

  const value = (key, schema) => {
    switch (schema.type) {
      case 'string':
        return string(key, schema)
      case 'integer':
        return integer(schema)
      case 'boolean':
        // What the default would not give; with no default, one or the other.
        return schema.default != null ? !schema.default : next() % 2 === 0
      case 'array': {
        // One of each kind for a union, the last two of a list of allowed
        // values, else two items.
        if (schema.items.type === 'union') return schema.items.refs.map((ref) => object(ref))
        const listed = schema.items.enum || schema.items.knownValues
        if (listed) return listed.slice(-2).reverse()
        return [value(key, schema.items), value(key, schema.items)]
      }
      case 'ref':
        return object(schema.ref)
      case 'blob':
        return { $type: 'blob', ref: { $link: `bafkrei${String(next()).padStart(4, 'a')}` }, mimeType: 'image/jpeg', size: 10000 + next() }
      default:
        return fail(`${lexicon.id}: a property of type ${schema.type} (${key}) is new to this exporter`)
    }
  }

  const properties = (def, name) => {
    if (!def || def.type !== 'object' || !def.properties) fail(`${lexicon.id}: ${name} is not an object with properties`)
    return Object.fromEntries(Object.entries(def.properties).map(([k, schema]) => [k, value(k, schema)]))
  }

  const object = (ref) => {
    if (!ref.startsWith('#')) fail(`${lexicon.id}: a ref to another lexicon (${ref}) is new to this exporter`)
    return properties(lexicon.defs[ref.slice(1)], ref)
  }

  return { $type: lexicon.id, ...properties(lexicon.defs.main.record, 'main.record') }
}

/* ---- values of every kind, where a reading expects one ----------------------- */

// `undefined` is a key left out.
const ANYTHING = [undefined, null, true, false, 0, 1, 5, 1.5, -1, '', ' ', 'x', 'true', 'false', [], ['x'], {}, { a: 1 }]

// A row's object with `key` set to `v`, or left out for undefined.
const withKey = (key, v, base = {}) => (v === undefined ? { ...base } : { ...base, [key]: v })

// Each value once, in the order first met.
const unique = (values) => [...new Set(values)]

const isPlain = (v) => v !== null && typeof v === 'object' && !Array.isArray(v)

export default function register({ fixture, load, fail, LONDON }) {
  fixture('js-model-records', async () => {
    const quicklog = await load('src/utils/quicklog.js')
    const charts = await load('src/utils/charts.js')
    const challenge = await load('src/utils/challenge.js')
    const share = await load('src/utils/shareTriggers.js')
    const engagement = await load('src/utils/engagement.js')
    const game = await load('src/utils/game.js')
    const checkin = await load('src/utils/checkin.js')
    const you = await load('src/utils/youSettings.js')
    const theme = await load('src/app/theme.js')
    const kinds = await load('src/constants/kinds.js')

    /* -- the 23 whole records, and what the web writes beyond the lexicons (01 §2.10) -- */

    const lexicons = readLexicons().filter((l) => l.defs?.main?.type === 'record')
    const whole = new Map(lexicons.map((l) => [l.id.slice(NS.length + 1), wholeRecord(l, fail)]))
    const beyond = new Map([...whole.keys()].map((name) => [name, []]))
    const record = (name) => whole.get(name) ?? fail(`lexicons/ has no ${NS}.${name}.json`)

    // `share.trigger`, on the three trackers that declare `share`; and the
    // whole of `share` on the three that do not (the store's saveShareConfig
    // writes it on any tracker).
    const triggers = unique(Object.values(share.TRIGGERS).flatMap((list) => list.map((t) => t.value)))
    const trigger = triggers[triggers.length - 1]
    for (const name of ['time', 'game', 'project']) {
      if (!isPlain(record(name).share)) fail(`${name} no longer declares share`)
      record(name).share.trigger = trigger
      beyond.get(name).push('share.trigger')
    }
    for (const name of ['number', 'list', 'dataset']) {
      if ('share' in record(name)) fail(`${name} declares share now: it is no longer beyond the lexicon`)
      record(name).share = { ...record('time').share }
      beyond.get(name).push('share', 'share.trigger')
    }

    // `template.icon`: buildTemplate lifts a tracker's template keys and its icon.
    const lifted = challenge.buildTemplate({ tracker: { value: { ...record('challenge').template, icon: WORDS.icon } } })
    for (const key of Object.keys(record('challenge').template)) {
      if (!(key in lifted)) fail(`challenge.js#buildTemplate dropped the template key ${key}`)
    }
    if (lifted.icon !== WORDS.icon) fail('challenge.js#buildTemplate no longer carries a tracker\'s icon')
    record('challenge').template = lifted
    beyond.get('challenge').push('template.icon')

    // `config.basis` and `config.fieldKey`: what widgetConfig writes for a chart of a dataset's rollup.
    const drawn = charts.widgetConfig({ type: 'line', isDataset: true, source: 'rollup:volume' })
    if (drawn.basis !== 'rollup' || drawn.fieldKey !== 'volume') fail('charts.js#widgetConfig no longer writes basis and fieldKey for a dataset source')
    Object.assign(record('dashboard.widget').config, { basis: drawn.basis, fieldKey: drawn.fieldKey })
    beyond.get('dashboard.widget').push('config.basis', 'config.fieldKey')

    // `autoShareEnabled`, and the `type` of each Quick Log item: the layout as normalizeQuickLog writes it.
    record('preferences').autoShareEnabled = false
    const [trackerItem, folderItem] = record('preferences').quickLog.items
    const arranged = quicklog.normalizeQuickLog({
      items: [{ type: 'tracker', ...trackerItem }, { type: 'folder', ...folderItem, items: folderItem.items.map((c) => ({ type: 'tracker', ...c })) }],
      removed: record('preferences').quickLog.removed,
    })
    const kept = (before, after, what) => {
      for (const key of Object.keys(before)) if (!(key in after)) fail(`quicklog.js#normalizeQuickLog dropped ${what}.${key}`)
    }
    if (arranged.items.length !== 2 || arranged.items[0].type !== 'tracker' || arranged.items[1].type !== 'folder') fail('quicklog.js#normalizeQuickLog no longer keeps a tracker and a folder as they are')
    kept(trackerItem, arranged.items[0], '#trackerItem')
    kept(folderItem, arranged.items[1], '#folderItem')
    record('preferences').quickLog = arranged
    beyond.get('preferences').push('autoShareEnabled', 'quickLog.items.type', 'quickLog.items.items.type')

    /* -- the Quick Log as the web reads it -- */

    const URI = `at://did:plc:abc/${NS}.number/3kabc`
    const layouts = [
      // 01 §6.13 test 8
      {
        items: [
          { type: 'folder', id: 'f1', name: 'AM', items: [{ type: 'tracker', uri: 'at://a/b/c', size: 'square' }] },
          { uri: 'at://x/y/z', size: 'full', presetId: 'p1' },
          { type: 'tracker' },
          'junk',
        ],
      },
      { items: [], removed: [] },
      {},
      { items: 'x', removed: 'y' },
      { items: [null, 5, true, [], [{ uri: URI }], {}, { uri: 5 }, { uri: null }, { uri: '' }, { uri: URI }] },
      { removed: [URI, 5, null, '', ['x'], { uri: URI }, 'at://x/y/z'] },
      // a tracker's size
      { items: ['square', 'full', 'SQUARE', 'large', '', null, 5, true].map((size, i) => ({ uri: `${URI}${i}`, size })) },
      // a tracker's tap, and the older presetId
      {
        items: [
          { tap: 'done' }, { tap: 'missed', presetId: 'p1' }, { presetId: 'p1' }, { tap: null, presetId: 'p1' }, { tap: '', presetId: 'p1' },
          { tap: '' }, { presetId: '' }, { tap: null }, { tap: null, presetId: null }, { tap: null, presetId: '' }, { tap: ' ' },
        ].map((item, i) => ({ type: 'tracker', uri: `${URI}${i}`, size: 'square', ...item })),
      },
      // a `type` that is not `folder`
      { items: [{ type: 'Folder', id: 'f', uri: URI }, { type: 'tracker', id: 'f', items: [], uri: URI }, { type: 5, uri: URI }, { type: 'folder ', uri: URI }] },
      // folders
      {
        items: [
          { type: 'folder', id: 'f1', name: 'AM', icon: '☀️', items: [] },
          { type: 'folder', id: 'f2', name: 'PM', items: 'x' },
          { type: 'folder', id: 'f3', name: 'Odd', uri: URI, items: [null, 'junk', {}, { uri: 5 }, { type: 'folder', id: 'in', uri: `${URI}1` }, { uri: `${URI}2`, size: 'square', tap: 'done' }] },
          { type: 'folder', id: 'f4', name: 'Deep', items: [{ uri: `${URI}3`, presetId: 'p9', items: [{ uri: `${URI}4` }] }] },
        ],
        removed: [`${URI}9`],
      },
    ]
    // Rows the Swift side reads otherwise, by design: a tap that is not a
    // string is kept by the JS and names no action.
    const coercedLayouts = [
      { items: [{ uri: URI, tap: 5 }, { uri: `${URI}1`, tap: true, presetId: 'p1' }, { uri: `${URI}2`, tap: ['done'] }, { uri: `${URI}3`, presetId: 7 }] },
    ]
    const layoutRows = (list) => list.map((stored) => ({ stored, ...quicklog.normalizeQuickLog(stored) }))
    const quickLogWholes = [null, 'x', 5, [], [{ uri: URI }]].map((stored) => ({ stored, ...quicklog.normalizeQuickLog(stored) }))

    /* -- a chart's config, as the editor writes it -- */

    const sources = charts.datasetSources({
      value: { fields: [{ key: 'reps', label: 'Reps', type: 'number' }], rollups: [{ key: 'volume', label: 'Volume', expr: 'reps * 2' }] },
    })
    const widgetArgs = []
    for (const type of Object.keys(charts.TYPE_WORD)) {
      widgetArgs.push({ type })
      widgetArgs.push({ type, rangeDays: 30, period: 'month', aggregation: 'mean', stat: 'best', showGoal: true })
      for (const s of sources) widgetArgs.push({ type, rangeDays: 90, showGoal: true, isDataset: true, source: s.id })
    }
    const widgetConfigs = widgetArgs.map((args) => ({ args, config: charts.widgetConfig(args) }))

    /* -- a challenge's template, lifted off a tracker -- */

    const trackers = [
      { name: 'Run', inputMethod: 'value', unit: 'km', scale: 1, icon: '🏃', goal: { type: 'reach' }, visibility: 'public' },
      { name: 'Mood', inputMethod: 'rating', rating: { min: 1, max: 5, labels: ['low', 'high'] }, scale: 0 },
      { name: 'Deep work', inputMethod: 'clock', categories: ['Writing', 'Reading'], icon: '' },
      { name: 'Garden', inputMethod: 'choice', vocabulary: ['Sow', 'Weed'] },
      { name: 'Strength', inputMethod: 'form', fields: [{ key: 'reps', label: 'Reps', type: 'number' }], rollups: [{ key: 'volume', expr: 'reps * 2' }], icon: '🏋️' },
      { name: 'Kitchen', milestones: [{ id: 'm1', title: 'Order the tiles', done: true }], startDate: '2026-10-01T00:00:00.000Z', icon: '🔨' },
      { name: 'Bare' },
    ]
    const templates = trackers.map((value) => ({ value, template: challenge.buildTemplate({ tracker: { value } }) }))

    /* -- readings -- */

    // engagement.js#effectiveEngagement, for a store record ({ value }).
    const engagements = [...engagement.ENGAGEMENT_MODES, 'Everyone', 'hologram', ...ANYTHING].map((v) => {
      const value = withKey('engagement', v, { name: 'Run' })
      return { value, mode: engagement.effectiveEngagement({ value }) }
    })

    // game.js#resultModeOf. Where the JS hands back something that is none
    // of the three modes (an unknown string, a number), the row is in
    // `coerced`.
    const MODES = ['derived', 'manual', 'none']
    const resultModes = []
    const coercedResultModes = []
    for (const format of [undefined, 'solo', 'versus', 'Solo', '', null, 5]) {
      for (const mode of [...MODES, 'Derived', 'hologram', ...ANYTHING]) {
        const value = withKey('resultMode', mode, withKey('format', format))
        const js = game.resultModeOf({ value })
        if (MODES.includes(js)) resultModes.push({ value, mode: js })
        else coercedResultModes.push({ value, js })
      }
    }

    // checkin.js#normalizeSchedule.
    const schedules = [
      undefined, null, 'times', 5, [], {},
      ...[...checkin.SCHEDULE_KINDS, 'Times', 'hourly', ...ANYTHING].map((v) => withKey('kind', v)),
      ...[0, 1, 2, 23, 24, 25, 99, -3, 1.5, 2.0, 1e21, -1e21, '3', null, true, [], {}].map((v) => ({ kind: 'count', count: v })),
      ...['day', 'week', 'Week', 'month', '', null, 5, true].map((v) => ({ kind: 'count', count: 3, period: v })),
      ...[[1, 3, 5], [7, 1, 1, 9, 0, 3], [], ['1', 2], [2.5, 3], 'x', null, { 0: 1 }].map((v) => ({ kind: 'times', days: v })),
      { kind: 'random', count: 2, period: 'week', days: [6, 7], future: true },
    ].map((schedule) => {
      const row = schedule === undefined ? {} : { schedule }
      return { ...row, ...checkin.normalizeSchedule(schedule) }
    })

    // The preferences record, read the web's ways.
    reads(fail, 'src/app/effects/PreferencesSync.jsx', "const theme = THEME_CHOICES.includes(p.theme) ? p.theme : 'system'")
    reads(fail, 'src/app/effects/PreferencesSync.jsx', 'const haptics = p.haptics !== false')
    reads(fail, 'src/state/trackerStore.js', 'return state.preferences?.value?.autoShareEnabled !== false')
    const preferenceValues = [
      {},
      { defaultVisibility: 'public', defaultEngagement: 'followers', showStreak: true, haptics: false, autoShareEnabled: false, theme: 'dark' },
      ...['public', 'unlisted', 'Public', 'private', ...ANYTHING].map((v) => withKey('defaultVisibility', v)),
      ...[...engagement.ENGAGEMENT_MODES, 'Nobody', 'hologram', ...ANYTHING].map((v) => withKey('defaultEngagement', v)),
      ...ANYTHING.map((v) => withKey('showStreak', v)),
      ...ANYTHING.map((v) => withKey('haptics', v)),
      ...ANYTHING.map((v) => withKey('autoShareEnabled', v)),
      ...[...theme.THEME_CHOICES, 'Dark', 'sepia', ...ANYTHING].map((v) => withKey('theme', v)),
    ]
    const preferences = preferenceValues.map((value) => ({
      value,
      defaultVisibility: you.defaultVisibilityOf(value),
      defaultEngagement: you.engagementOf(value),
      showStreak: you.showStreakOf(value),
      haptics: value.haptics !== false,
      autoShare: value.autoShareEnabled !== false,
      theme: theme.THEME_CHOICES.includes(value.theme) ? value.theme : 'system',
    }))

    // An entry's substrate, as a feed item reads it.
    reads(fail, 'src/utils/feedItem.js', "substrate: ev.trackerKind || 'number',")
    const entrySubstrates = []
    const coercedEntrySubstrates = []
    for (const v of [...kinds.SUBSTRATE_ORDER, 'Number', 'habit', ...ANYTHING]) {
      const value = withKey('trackerKind', v, { tracker: URI, date: WORDS.date })
      const js = value.trackerKind || 'number'
      if (kinds.SUBSTRATE_ORDER.includes(js)) entrySubstrates.push({ value, substrate: js })
      else coercedEntrySubstrates.push({ value, js })
    }

    return {
      about:
        'records: for each record lexicon (`id`), a record with every key its lexicon declares set, each value made from the property\'s type, format, enum and bounds (an enum\'s last value, a boolean the default would not give), and the keys the web writes that no lexicon declares, listed in `beyond` as paths: share and share.trigger (shareTriggers.js TRIGGERS), template.icon (challenge.js#buildTemplate), config.basis and config.fieldKey (charts.js#widgetConfig), autoShareEnabled, and the `type` of a Quick Log item (quicklog.js#normalizeQuickLog made that record\'s quickLog). templateKeys: challenge.js TEMPLATE_KEYS. quickLog: quicklog.js#normalizeQuickLog(stored) as `items` and `removed`; quickLogWholes the same for a layout that is not an object; quickLogCoerced the same where a tap is not a string, which the JS keeps as it is. widgetConfigs: charts.js#widgetConfig(args). templates: challenge.js#buildTemplate({ tracker: { value } }). engagement: engagement.js#effectiveEngagement({ value }). resultMode: game.js#resultModeOf({ value }) where it is one of the three modes, and resultModeCoerced where the JS handed back anything else (`js`). schedules: checkin.js#normalizeSchedule(schedule); a row with no `schedule` is the call with undefined. preferences: youSettings.js#defaultVisibilityOf, engagementOf and showStreakOf of `value`, and the three readings the web has inline: haptics (`p.haptics !== false`) and theme (PreferencesSync.jsx), autoShare (`autoShareEnabled !== false`, trackerStore.js#isAutoShareEnabled). entrySubstrate: feedItem.js\'s `ev.trackerKind || \'number\'` where it is a substrate, and entrySubstrateCoerced where it is anything else.',
      records: [...whole.entries()].map(([name, rec]) => ({ id: `${NS}.${name}`, beyond: beyond.get(name), record: rec })),
      templateKeys: challenge.TEMPLATE_KEYS,
      quickLog: layoutRows(layouts),
      quickLogWholes,
      quickLogCoerced: layoutRows(coercedLayouts),
      widgetConfigs,
      templates,
      engagement: engagements,
      resultMode: resultModes,
      resultModeCoerced: coercedResultModes,
      schedules,
      preferences,
      entrySubstrate: entrySubstrates,
      entrySubstrateCoerced: coercedEntrySubstrates,
    }
  }, { zone: LONDON, depth: 2 })
}
