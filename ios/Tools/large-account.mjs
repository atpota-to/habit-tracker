/**
 * ios/Tools/large-account.mjs: a sample account of any size, to measure the
 * app with (README F7.4). Nothing it writes is committed.
 *
 *   node ios/Tools/large-account.mjs <folder> [trackers] [entries] [check-ins]
 *
 * writes `<folder>/fixture-default.json`: the default fixture's account (so
 * `detail:Run` and the rest still name something) with 300 trackers, 20,000
 * entries and 1,500 answered check-ins unless other numbers are given. The app
 * reads it in place of its own:
 *
 *   xcrun simctl launch <udid> to.atpota.tracker -fixture default -fixtures <folder> -route /trackers
 *
 * The trackers are the app's own presets, over and over, so every kind, goal,
 * unit and metric is there; the entries are shared out as a person's are: a
 * few trackers logged every day for years, most for a while. The same
 * arguments give the same bytes.
 */

import { createHash } from 'node:crypto'
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { join, resolve } from 'node:path'
import { PRESETS, buildPresetFields } from '../../src/constants/onboardingPresets.js'
import { tidFrom } from '../../src/utils/tid.js'

const NS = 'to.atpota.tracker'
const DAY = 864e5
const COLORS = ['brick', 'slate', 'mustard', 'moss', 'plum', 'kraft', undefined]
const WORDS = 'beans slugs rain early late quiet second hill bread letters kettle north ferry orchard piano ladder window'.split(' ')

const [folder, ...sizes] = process.argv.slice(2)
if (!folder || sizes.some((n) => !(Number(n) >= 0))) {
  console.error('node ios/Tools/large-account.mjs <folder> [trackers] [entries] [check-ins]')
  process.exit(2)
}
const [trackerCount = 300, entryCount = 20000, occurrenceCount = 1500] = sizes.map(Number)

// mulberry32: the same account every time.
let seed = 74
const random = () => {
  seed = (seed + 0x6d2b79f5) | 0
  let t = Math.imul(seed ^ (seed >>> 15), 1 | seed)
  t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
  return ((t ^ (t >>> 14)) >>> 0) / 4294967296
}
const below = (n) => Math.floor(random() * n)
const some = (list) => list[below(list.length)]
const words = (n) => Array.from({ length: n }, () => some(WORDS)).join(' ')

const base = JSON.parse(readFileSync(new URL('../Tracker/Resources/Preview/fixture-default.json', import.meta.url), 'utf8'))
const did = base.account.did
const today = Date.parse(`${base.built.slice(0, 10)}T00:00:00Z`)
const dayOf = (ago) => new Date(today - ago * DAY).toISOString().slice(0, 10)
const at = (ago, minutes) => new Date(today - ago * DAY + minutes * 6e4).toISOString()

let made = 0
const tid = (iso) => tidFrom(Date.parse(iso) * 1000 + made++, 7)
const daily = (tracker, day) => {
  // tid.js#deterministicEntryRkey, without its promise.
  const digits = 'abcdefghijklmnopqrstuvwxyz234567'
  let bits = 0, value = 0, out = ''
  for (const byte of createHash('sha256').update(`${tracker}|${day}`).digest()) {
    value = ((value << 8) | byte) & 0xffff
    for (bits += 8; bits >= 5; bits -= 5) out += digits[(value >>> (bits - 5)) & 31]
  }
  return out.slice(0, 13)
}

// ---------------------------------------------------------------- the trackers

const presets = Object.values(PRESETS)
const trackers = Array.from({ length: Math.max(0, trackerCount) }, (_, i) => {
  const preset = presets[i % presets.length], round = Math.floor(i / presets.length)
  const createdAt = at(1500 - (i % 40), 540)
  const fields = buildPresetFields(preset, { system: 'metric' })
  const nsid = `${NS}.${preset.substrate}`, rkey = tid(createdAt)
  const value = { $type: nsid, ...fields, name: round ? `${fields.name} ${round + 1}` : fields.name, color: some(COLORS), visibility: some(['public', 'public', 'unlisted']), createdAt, updatedAt: createdAt }
  if (random() < 0.4) value.description = words(9)
  if (random() < 0.05) value.archivedAt = at(20, 600)
  if (preset.substrate === 'number' && fields.inputMethod === 'value' && random() < 0.5) {
    value.metrics = [
      { key: 'week', label: 'This week', basis: 'value', aggregation: 'sum', period: 'week' },
      { key: 'best', label: 'Best', basis: 'value', aggregation: 'max', period: 'all' },
    ]
  }
  return { nsid, rkey, substrate: preset.substrate, uri: `at://${did}/${nsid}/${rkey}`, value }
})

// ---------------------------------------------------------------- their entries

/** A column's value as a form writes it. */
function cell(f) {
  if (f.type === 'text') return { key: f.key, text: words(2) }
  if (f.type === 'choice') return { key: f.key, choice: some(f.vocabulary?.length ? f.vocabulary : WORDS) }
  if (f.type === 'toggle') return { key: f.key, value: below(2) }
  if (f.type === 'rating') return { key: f.key, value: 1 + below(5) }
  if (f.key === 'distance') return { key: f.key, value: 2e6 + below(12e6) }
  if (f.key === 'moving') return { key: f.key, value: 900 + below(5400) }
  return { key: f.key, value: 1 + below(120) }
}

function entry(t, ago) {
  const day = dayOf(ago), createdAt = at(ago, 400 + below(700))
  const value = { $type: `${NS}.entry`, tracker: t.uri, trackerKind: t.substrate, date: day }
  let rkey
  if (t.substrate === 'number') {
    rkey = daily(t.uri, day)
    value.value = { toggle: () => 1, counter: () => 1 + below(9), rating: () => 1 + below(5) }[t.value.inputMethod]?.() ?? 1000 + below(9000)
  } else if (t.substrate === 'time') {
    value.value = 300 + below(6000)
    value.startedAt = createdAt
    value.endedAt = new Date(Date.parse(createdAt) + value.value * 1000).toISOString()
    if (t.value.categories?.length) value.choice = some(t.value.categories)
  } else if (t.substrate === 'list') {
    value.value = 1
    value.note = words(6 + below(30))
  } else if (t.substrate === 'dataset') {
    value.fields = (t.value.fields ?? []).map(cell)
  } else {
    value.rounds = Array.from({ length: 1 + below(4) }, () => ({ at: createdAt, fields: (t.value.roundFields ?? []).map(cell) }))
    value.startedAt = createdAt
    value.endedAt = new Date(Date.parse(createdAt) + 36e5).toISOString()
  }
  if (random() < 0.1 && !value.note) value.note = words(5)
  return [rkey ?? tid(createdAt), { ...value, visibility: t.value.visibility, createdAt }]
}

// The k-th is logged about 1/k as often as the first, none more than daily.
const logged = trackers.filter((t) => t.substrate !== 'project').map((t) => ({ t, order: random() })).sort((a, b) => a.order - b.order).map(({ t }) => t)
const entries = []
let left = entryCount
for (let k = 0; k < logged.length && left > 0; k++) {
  const share = logged.slice(k).reduce((sum, _, i) => sum + 1 / (k + i + 1) ** 0.9, 0)
  const n = Math.min(left, 1500, Math.max(1, Math.round(left / (k + 1) ** 0.9 / share)))
  left -= n
  // From today back, the everyday ones without a gap.
  let ago = k % 3 ? below(3) : 0
  for (let i = 0; i < n; i++) {
    entries.push(entry(logged[k], ago))
    ago += n > 400 ? 1 : 1 + below(4)
  }
}

// ---------------------------------------------------------------- the rest

const uris = trackers.filter((t) => !t.value.archivedAt).map((t) => t.uri)
const repo = base.repos.find((r) => r.did === did && !r.space)
const rows = (name) => {
  const nsid = `${NS}.${name}`
  let held = repo.collections.find((c) => c.nsid === nsid)
  if (!held) repo.collections.push((held = { nsid, rows: [] }))
  return held.rows
}
for (const t of trackers) rows(t.substrate).push([t.rkey, t.value])
rows('entry').push(...entries)

for (let i = 0; i < Math.ceil(trackerCount / 15); i++) {
  const createdAt = at(900 - i, 540)
  rows('folder').push([tid(createdAt), { $type: `${NS}.folder`, name: `Area ${i + 1}`, members: uris.slice(i * 12, i * 12 + 14), visibility: 'unlisted', createdAt, updatedAt: createdAt }])
}

// The two everyday check-ins ask more, and have been answered for years.
const setup = rows('checkins')[0]?.[1]
const asked = setup ? setup.checkins.filter((c) => ['morning', 'evening'].includes(c.id)) : []
asked.forEach((c, i) => c.trackers.push(...uris.slice(i * 8, i * 8 + 8)))
const held = new Set(rows('checkin').map(([rkey]) => rkey))
for (let k = 0; k < occurrenceCount && asked.length; k++) {
  const c = asked[k % asked.length], ago = 1 + Math.floor(k / asked.length), date = dayOf(ago), rkey = `${c.id}-${date}-1`
  if (held.has(rkey)) continue
  const startedAt = at(ago, c.id === 'morning' ? 400 : 1190), finishedAt = at(ago, c.id === 'morning' ? 405 : 1197)
  rows('checkin').push([rkey, { $type: `${NS}.checkin`, checkin: c.id, date, n: 1, answered: c.trackers.slice(0, 5), skipped: c.trackers.slice(5, 6), startedAt, finishedAt, createdAt: startedAt, updatedAt: finishedAt }])
}

for (let b = 0; b < Math.min(3, trackerCount); b++) {
  const createdAt = at(300 - b, 540), rkey = tid(createdAt), dashboard = `at://${did}/${NS}.dashboard/${rkey}`
  const widgets = Array.from({ length: 12 }, (_, i) => {
    const key = tid(createdAt)
    rows('dashboard.widget').push([key, { $type: `${NS}.dashboard.widget`, dashboard, tracker: some(uris), type: ['heatmap', 'line', 'area', 'bar', 'stat'][i % 5], config: { rangeDays: 90 }, createdAt }])
    return `at://${did}/${NS}.dashboard.widget/${key}`
  })
  rows('dashboard').push([rkey, { $type: `${NS}.dashboard`, title: `Board ${b + 1}`, widgets, createdAt, updatedAt: createdAt }])
}

mkdirSync(folder, { recursive: true })
const out = join(resolve(folder), 'fixture-default.json')
writeFileSync(out, JSON.stringify({ ...base, generator: 'ios/Tools/large-account.mjs', variants: [] }))
console.log(`${out}: ${trackers.length} trackers, ${entries.length} entries, ${rows('checkin').length} check-ins`)
