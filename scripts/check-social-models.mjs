#!/usr/bin/env node
/**
 * check-social-models — the test bench for the social and sharing models
 * salvaged out of the legacy UI before the Concept D swap deleted it
 * (data-map §7.1, §7.2).
 *
 * There is no test runner in this repo, so this is one. It covers:
 *
 *   - the pure modules: utils/challengeView, utils/challenge (template,
 *     metric, compatibleTrackers), utils/feedItem, utils/levelText,
 *     utils/notifications, utils/shareTriggers, utils/shareText (payloads),
 *     utils/richtext (budget, hostOf), utils/engagement (likeCountWithLocal),
 *     utils/connection (preview), utils/onboarding (suggestions),
 *     utils/presetShape and services/reportService#SUBJECT_LABEL;
 *     The expectations are pinned: until the swap these groups also ran
 *     the legacy copies side by side, and what they agreed on is written
 *     down here, with the spec §7 rewrites (challenge for league, no em
 *     dashes) and the named fixes;
 *   - the import rules (data-map §7): the pure modules reach only src/utils
 *     and src/constants, and nothing salvaged reaches src/ui or src/app;
 *   - the AppView reads and what hangs on them: services/supabase (one
 *     attempt per read, and a deadline that covers the body), feedService's
 *     Following feed (a follow list that didn't come back is unknown, never
 *     nobody; a long list reads whole only the page's own rows),
 *     hooks/useLeveling#levelShown and sharedLevelRead (an AppView total
 *     behind your writes never lowers the level), hooks/usePeopleStreak
 *     #loadPeopleStreak (only answers are kept) and utils/images
 *     #gifWithoutMetadata (a GIF goes up without its metadata blocks);
 *   - a server render of every salvaged hook against a stubbed store, which
 *     pins what each one returns for the stubbed state (the build only proves
 *     they bundle), and of useThread with no viewer (signed out: nothing
 *     allowed, nothing said, no write and no toast).
 *
 *   node scripts/check-social-models.mjs     → exits 0, prints a line per group
 */

// A PINNED zone and moment (Sunday 18 October 2026, 20:12 in London), so a run
// reads the same on every machine.
process.env.TZ = 'Europe/London'

import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

import {
  clamp01,
  fmtDate,
  windowText,
  challengeWindow,
  heroReading,
  readingText,
  paceLine,
  valueFormatter,
  challengeCount,
  whenText,
} from '../src/utils/challengeView.js'
import {
  TEMPLATE_KEYS,
  CHALLENGE_SUBSTRATES,
  templateFromTracker,
  buildTemplate,
  templateFromDraft,
  metricFor,
  goalAggregation,
  compatibleTrackers,
  rankDescriptor,
} from '../src/utils/challenge.js'
import {
  isTextPayload,
  isNotes,
  feedEntryText,
  feedDetailText,
  whoOf,
  trackOf,
  clockOf,
  stampOf,
  engagementWord,
  feedItemFor,
  feedItemFromRecords,
  myFeedItems,
  runningItem,
  entriesFromItems,
  trackerFromRow,
} from '../src/utils/feedItem.js'
import { levelWords } from '../src/utils/levelText.js'
import { TYPE_WORD, notificationTime, textFor, targetFor, clockFor, groupByDay } from '../src/utils/notifications.js'
import {
  TRIGGERS,
  triggersFor,
  triggerFor,
  clampEvery,
  shareUnitWords,
  everyText,
} from '../src/utils/shareTriggers.js'
import {
  challengeInviteText,
  challengeCardEmbed,
  widgetPostText,
  widgetCardEmbed,
  challengeInvitePayload,
  reportSharePayload,
  widgetSharePayload,
  challengeSharePath,
} from '../src/utils/shareText.js'
import { postBudget, hostOf, POST_MAX_GRAPHEMES } from '../src/utils/richtext.js'
import { likeCountWithLocal } from '../src/utils/engagement.js'
import { looksLikeNsid, previewWindowStart, summarizePreview } from '../src/utils/connection.js'
import {
  needsOnboarding,
  buildGroups,
  groupPresetIds,
  defaultFolderIds,
  folderDefsFor,
  seedItemsFor,
} from '../src/utils/onboarding.js'
import { shapeOf, personaShape } from '../src/utils/presetShape.js'
import { PERSONAS, PRESETS, ESSENTIALS, getPreset, buildPresetFields } from '../src/constants/onboardingPresets.js'
import { ogImageUrl, shareUrl } from '../src/utils/og.js'
import { pluralize } from '../src/utils/format.js'
import { formatDuration, formatDurationPadded } from '../src/utils/duration.js'
import { formatNum } from '../src/utils/format.js'
import { ownRecordsState } from '../src/utils/ownRecords.js'
import * as IMG from '../src/utils/images.js'
import { cumulativeXpForLevel, levelingFromXp } from '../src/utils/leveling.js'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')

let failures = 0
let checks = 0
let skipped = 0

function ok(cond, what) {
  checks++
  if (!cond) {
    failures++
    console.error(`  ✗ ${what}`)
  }
}

function group(name, fn) {
  console.log(name)
  return fn()
}

function skip(name, why) {
  skipped++
  console.log(`${name}  (skipped: ${why})`)
}

// Deep equality by canonical JSON (keys sorted; undefined members dropped, as
// a record write would drop them).
function canon(v) {
  if (Array.isArray(v)) return v.map(canon)
  if (v && typeof v === 'object' && !(v instanceof Date)) {
    const out = {}
    for (const k of Object.keys(v).sort()) if (v[k] !== undefined) out[k] = canon(v[k])
    return out
  }
  return v
}
const same = (a, b) => JSON.stringify(canon(a)) === JSON.stringify(canon(b))
const show = (v) => JSON.stringify(v)

/* ==========================================================================
   Loading a kept module whose state and services the check doesn't need
   ========================================================================== */

let esbuild = null
try {
  esbuild = await import('esbuild')
} catch {
  esbuild = null
}

// A stub module for everything the module needs but the check doesn't:
// any property is the stub again, calling it returns it, and it turns into ''
// when a template literal or a string join needs a primitive. CommonJS, so a
// named import of any name resolves (esbuild reads it off the prototype).
const STUB = `
const S = new Proxy(function () {}, {
  get(t, k) {
    if (k === Symbol.toPrimitive) return () => ''
    if (k === Symbol.iterator) return function* () {}
    if (typeof k === 'symbol' || k === 'then') return undefined
    if (k === 'toString' || k === 'valueOf') return () => ''
    return S
  },
  apply() { return S },
  construct() { return S },
})
module.exports = Object.create(new Proxy({}, { get: (t, k) => (typeof k === 'symbol' || k === 'then' ? undefined : S) }))
`

/**
 * Bundle `rel` with esbuild and import it. Modules under src/utils,
 * src/constants and node_modules load for real; everything else (state,
 * services, the router) is a stub. Returns the module, or null when esbuild
 * is not installed.
 */
async function loadModule(rel) {
  const file = path.join(ROOT, rel)
  if (!esbuild) return null
  const src = fs.readFileSync(file, 'utf8')
  const keepDirs = ['src/utils', 'src/constants'].map((d) => path.join(ROOT, d) + path.sep)
  const nm = `${path.sep}node_modules${path.sep}`
  const plugin = {
    name: 'stubs',
    setup(build) {
      build.onResolve({ filter: /.*/ }, async (args) => {
        if (args.pluginData?.skip || args.kind === 'entry-point') return undefined
        if (/^react-router/.test(args.path)) return { path: args.path, namespace: 'stub' }
        if (!args.path.startsWith('.') && !args.path.startsWith('/')) return undefined
        const r = await build.resolve(args.path, {
          resolveDir: args.resolveDir,
          kind: args.kind,
          importer: args.importer,
          pluginData: { skip: true },
        })
        if (r.errors.length) return { path: args.path, namespace: 'stub' }
        if (r.path.includes(nm) || keepDirs.some((d) => r.path.startsWith(d))) return { path: r.path }
        return { path: r.path, namespace: 'stub' }
      })
      build.onLoad({ filter: /.*/, namespace: 'stub' }, () => ({ contents: STUB, loader: 'js' }))
    },
  }
  const out = await esbuild.build({
    stdin: { contents: src, loader: file.endsWith('.jsx') ? 'jsx' : 'js', resolveDir: path.dirname(file), sourcefile: file },
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
    jsx: 'automatic',
    logLevel: 'silent',
    define: { 'import.meta.env': '{}', 'process.env.NODE_ENV': '"production"' },
    plugins: [plugin],
  })
  return import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
}

async function bundled(rel) {
  try {
    return await loadModule(rel)
  } catch (e) {
    ok(false, `${rel} loads (${String(e?.message || e).replace(/data:text\S+/g, '<bundle>').slice(0, 200)})`)
    return null
  }
}

const reportService = await bundled('src/services/reportService.js')

/* ==========================================================================
   Fixtures, in the stored shapes
   ========================================================================== */

const NOW = new Date(2026, 9, 18, 20, 12, 0, 0) // Sunday 18 October 2026, 20:12
const NS = 'to.atpota.tracker'
const DID = 'did:plc:alex'
const MIRA = 'did:plc:mira'
const SPACE = `at://${DID}/space/${NS}.personal/self`
const GROUP = `at://${DID}/space/${NS}.group/3kgroup`

const T = (substrate, rkey, value, { did = DID, space = null } = {}) => ({
  substrate,
  uri: space ? `${space}/${did}/${NS}.${substrate}/${rkey}` : `at://${did}/${NS}.${substrate}/${rkey}`,
  rkey,
  ...(space ? { space } : {}),
  value: { $type: `${NS}.${substrate}`, visibility: 'public', createdAt: '2026-09-01T08:00:00.000Z', ...value },
})
const E = (t, rkey, value) => ({
  uri: t.space ? `${t.space}/${DID}/${NS}.entry/${rkey}` : `at://${DID}/${NS}.entry/${rkey}`,
  rkey,
  value: { $type: `${NS}.entry`, tracker: t.uri, trackerKind: t.substrate, visibility: t.value.visibility, ...value },
})
const at = (day, hh, mm) => new Date(2026, 9, day, hh, mm).toISOString()

const run = T('number', 'run', {
  name: 'Run',
  inputMethod: 'value',
  unit: 'km',
  scale: 1,
  color: 'brick',
  goal: { type: 'reach', aggregation: 'sum', targetValue: 2000, period: 'week' },
})
const water = T('number', 'water', { name: 'Water', inputMethod: 'counter', unit: 'glasses', scale: 0, color: 'slate' })
const stretch = T('number', 'stretch', { name: 'Stretch', inputMethod: 'toggle', scale: 0 })
const mood = T('number', 'mood', { name: 'Mood', inputMethod: 'rating', scale: 0, rating: { min: 1, max: 5 }, visibility: 'unlisted' })
const read = T('time', 'read', { name: 'Reading', inputMethod: 'clock', categories: ['Papers', 'Novel'], color: 'plum' })
const garden = T('list', 'garden', { name: 'Garden log', inputMethod: 'note' })
const lifts = T('dataset', 'lifts', {
  name: 'Lifts',
  inputMethod: 'form',
  fields: [
    { key: 'exercise', label: 'Exercise', type: 'text' },
    { key: 'reps', label: 'Reps', type: 'number', scale: 0 },
  ],
  rollups: [{ key: 'volume', label: 'Volume', expr: 'reps * 2' }],
})
const shed = T('project', 'shed', {
  name: 'Shed',
  milestones: [
    { id: 'm1', title: 'Pour the base', done: true, doneAt: at(17, 15, 0), order: 0 },
    { id: 'm2', title: 'Walls', order: 1 },
  ],
})
const secret = T('number', 'secret', { name: 'Secret', inputMethod: 'value', unit: 'mg', scale: 0 }, { space: SPACE })

const entriesByTracker = {
  [run.uri]: [
    E(run, 'r1', { date: '2026-10-17', value: 84, createdAt: at(17, 7, 40) }),
    E(run, 'r2', { date: '2026-10-18', value: 59, createdAt: at(18, 7, 40), note: 'Canal loop' }),
    E(run, 'r3', { date: '2026-10-16', value: 50, createdAt: at(16, 7, 40), visibility: 'unlisted' }),
    E(run, 'r4', { date: '2026-10-10', value: 30, createdAt: at(10, 7, 40), backfill: true }),
  ],
  [water.uri]: [E(water, 'w1', { date: '2026-10-18', value: 6, createdAt: at(18, 12, 0) })],
  [stretch.uri]: [
    E(stretch, 's1', { date: '2026-10-18', value: 1, createdAt: at(18, 8, 0) }),
    E(stretch, 's2', { date: '2026-10-17', value: 0, createdAt: at(17, 8, 0) }),
  ],
  [mood.uri]: [E(mood, 'm1', { date: '2026-10-18', value: 4, createdAt: at(18, 20, 0) })],
  [read.uri]: [
    E(read, 't1', { date: '2026-10-18', value: 3960, startedAt: at(18, 18, 0), endedAt: at(18, 19, 6), choice: 'Papers', createdAt: at(18, 19, 6) }),
    E(read, 't2', { date: '2026-10-17', value: 2520, startedAt: at(17, 21, 0), endedAt: at(17, 21, 42), choice: 'Novel', createdAt: at(17, 21, 42) }),
  ],
  [garden.uri]: [
    E(garden, 'g1', { date: '2026-10-18', value: 1, title: 'Beds', note: 'Canal loop, finally dry', createdAt: at(18, 16, 0) }),
    E(garden, 'g2', { date: '2026-10-15', value: 1, note: 'Mulched', createdAt: at(15, 16, 0) }),
    E(garden, 'g3', { date: '2026-10-14', value: 1, createdAt: at(14, 16, 0) }),
  ],
  [lifts.uri]: [
    E(lifts, 'l1', {
      date: '2026-10-17',
      fields: [{ key: 'exercise', text: 'Squat' }, { key: 'reps', value: 5 }],
      note: 'Felt good',
      createdAt: at(17, 18, 0),
    }),
  ],
  [secret.uri]: [E(secret, 'x1', { date: '2026-10-18', value: 3, createdAt: at(18, 9, 0) })],
}
const trackers = [run, water, stretch, mood, read, garden, lifts, shed, secret]

/* ==========================================================================
   challengeView
   ========================================================================== */

const statuses = [
  null,
  { type: 'reach', direction: 'increase', current: 268, target: 400, unit: 'km', met: false, progress: 0.67 },
  { type: 'reach', direction: 'decrease', current: 80, target: 75, unit: 'kg', met: false },
  { type: 'reach', direction: 'increase', current: 420, target: 400, unit: 'km', met: true, progress: 1 },
  { type: 'project', current: 2, target: 5, unit: 'milestones', met: false },
  { type: 'streak', current: 6, target: null, met: false },
  { type: 'limit', current: 3600, target: 7200, unit: '', met: false },
  { type: 'reach', current: 42750, target: 0, unit: 'ml' },
  { type: 'reach', indeterminate: true },
  { type: 'reach', current: 'x', target: 4 },
]
const windows = [
  { startDate: '2026-10-01', endDate: '2026-10-31' },
  { startDate: '2026-11-01T00:00:00.000Z', endDate: '2026-11-30' },
  { startDate: '2026-09-01', endDate: '2026-09-30' },
  { startDate: '2026-10-31', endDate: '2026-10-01' },
  { startDate: '2026-10-18' },
  {},
  null,
]
group('challengeView · pinned', () => {
  ok(clamp01(1.4) === 1 && clamp01(-2) === 0 && clamp01(NaN) === 0 && clamp01(0.25) === 0.25, 'clamp01')
  const w = challengeWindow(windows[0], NOW)
  ok(w.totalDays === 31 && w.daysElapsed === 18 && w.daysLeft === 13 && w.startsInDays === null, `the October window ${show(w)}`)
  const up = challengeWindow(windows[1], NOW)
  ok(up.startsInDays === 14 && up.totalDays === 30, `a window two weeks out ${show(up)}`)
  ok(challengeWindow(windows[3], NOW).totalDays === null, 'an inverted window has no days')
  ok(readingText(statuses[1]) === '268 of 400 km', 'a paired reading')
  ok(readingText(statuses[7]) === '42,750 ml', 'a 0 target is not a target')
  ok(heroReading(null).big === null && readingText(null) === '', 'no status reads nothing')
  ok(paceLine(statuses[1], 'active', w) === `On pace for ${formatNum(461.56)} · 10.15/day to stay ahead`, `the pace line ${paceLine(statuses[1], 'active', w)}`)
  ok(paceLine(statuses[3], 'active', w) === 'Goal met', 'a met goal')
  ok(paceLine(statuses[1], 'ended', w) === 'Ended, final 268', 'an ended one')
  ok(paceLine(statuses[1], 'upcoming', w) === null, 'nothing to project before the start')
  ok(paceLine(statuses[5], 'active', w) === null, 'a streak has no projection')
  ok(valueFormatter('time', statuses[6]) === formatDurationPadded && valueFormatter('time', statuses[5]) === formatNum, 'time formats as a duration, in the spec voice')
  ok(readingText(statuses[6], valueFormatter('time', statuses[6])) === '1h of 2h' && formatDurationPadded(3960) === '1h 06m', 'a time reading')
  ok(challengeCount(1, 0, 0) === '1 challenge', 'one challenge')
  ok(challengeCount(3, 2, 1) === '3 challenges · 2 running · 1 joined', 'the count line')
  ok(whenText('active', w) === '13 days left', 'days left')
  ok(whenText('upcoming', up) === 'Starts in 14 days', 'starts in')
  ok(whenText('upcoming', { startsInDays: 1 }) === 'Starts in 1 day', 'one day')
  ok(whenText('active', { daysLeft: 0 }) === 'Ends today', 'the last day')
  ok(whenText('ended', w) === null && whenText('active', { daysLeft: null }) === null, 'nothing to say')
  ok(windowText(null) === '' && windowText({}) === '', 'no window, no text')
  ok(!/—/.test(windowText(windows[0])) && windowText(windows[0]).includes(' – '), 'a range is an en dash, never an em dash')
})

/* ==========================================================================
   challenge: templates, the metric, compatible trackers (D-3)
   ========================================================================== */

group('challenge · templates and the metric', () => {
  ok(same(TEMPLATE_KEYS, ['inputMethod', 'unit', 'scale', 'rating', 'vocabulary', 'categories', 'fields', 'rollups', 'milestones']), 'the template keys')
  ok(same(CHALLENGE_SUBSTRATES, ['number', 'time', 'list', 'dataset', 'project']), `no game challenges ${show(CHALLENGE_SUBSTRATES)}`)
  ok(same(templateFromTracker(run), { inputMethod: 'value', unit: 'km', scale: 1 }), 'a tracker template keeps the metric only')
  ok(same(templateFromTracker(lifts), { inputMethod: 'form', fields: lifts.value.fields, rollups: lifts.value.rollups }), 'a dataset template')
  ok(same(templateFromTracker(null), {}), 'no tracker, no template')
  let threw = false
  try {
    templateFromDraft({ substrate: 'number' })
  } catch {
    threw = true
  }
  ok(threw, 'templateFromDraft needs its serializer')
  ok(same(templateFromDraft({ substrate: 'number' }, (d) => ({ ...d, unit: 'km', scale: 2, junk: 1 })), { unit: 'km', scale: 2 }), 'templateFromDraft keeps the template keys of what buildFields returns')
  const m = metricFor({ tracker: { ...run, value: { ...run.value, scale: 9 } } })
  ok(same(m, { substrate: 'number', inputMethod: 'value', scale: 6, unit: 'km', rating: null, fields: [], rollups: [] }), `scale clamps to 6 ${show(m)}`)
  const c = { uri: 'at://did:plc:mira/to.atpota.tracker.challenge/c1', value: { substrate: 'time', template: { inputMethod: 'clock', scale: -3 } } }
  ok(same(metricFor({ challenge: c }), { substrate: 'time', inputMethod: 'clock', scale: 0, unit: '', rating: null, fields: [], rollups: [] }), 'a stored template, scale clamped to 0')
  ok(metricFor({ tracker: run, challenge: c }).substrate === 'number', 'a tracker wins over a challenge')
  const draft = { substrate: 'dataset', inputMethod: 'form', config: { scale: '3', unit: 'kg', fields: [{ label: 'Reps', type: 'number' }], rollups: [{ label: 'X', expr: 'reps' }] } }
  const raw = metricFor({ draft })
  ok(raw.scale === 3 && raw.unit === 'kg' && raw.fields === draft.config.fields && raw.rollups === draft.config.rollups, 'a draft without serializers keeps its rows')
  const seen = []
  const ser = metricFor({ draft }, { serializeFields: (f) => f.map((x) => ({ key: 'reps', ...x })), serializeRollups: (r, keys) => (seen.push(keys), undefined) })
  ok(same(seen, [['reps']]) && same(ser.rollups, []), 'rollups see the numeric keys, and none is an empty list')
  ok(same(metricFor(), { substrate: undefined, inputMethod: undefined, scale: 0, unit: '', rating: null, fields: [], rollups: [] }), 'nothing chosen yet')
  // buildTemplate: the create flow's rule, with the tracker's icon kept (the
  // store's joinChallengeByClone reads template.icon after the challenge's).
  const glyph = { ...run, value: { ...run.value, icon: '🏃' } }
  ok(same(buildTemplate({ tracker: glyph }), { icon: '🏃', inputMethod: 'value', unit: 'km', scale: 1 }), 'a tracker template carries its icon')
  ok(same(buildTemplate({ tracker: run }), { inputMethod: 'value', unit: 'km', scale: 1 }), 'no icon, no icon key')
  const stored = { value: { template: { inputMethod: 'clock' } } }
  ok(buildTemplate({ challenge: stored }) === stored.value.template, 'editing keeps the stored template')
  const seenDraft = []
  const fromDraft = buildTemplate({ draft: { substrate: 'number', inputMethod: 'value' }, icon: '🏃' }, (d) => (seenDraft.push(d), { ...d, unit: 'km' }))
  ok(same(fromDraft, { inputMethod: 'value', unit: 'km' }) && seenDraft[0].icon === '🏃', `a draft template: the icon reaches buildFields but not the template ${show(fromDraft)}`)
})

group('challenge · compatibleTrackers (D-3)', () => {
  const ch = (value, uri = `at://${MIRA}/${NS}.challenge/c1`, space = null) => ({ uri, ...(space ? { space } : {}), value: { name: 'Autumn kilometres', startDate: '2026-10-01', endDate: '2026-10-31', visibility: 'public', ...value } })
  const km = ch({ substrate: 'number', goal: { type: 'reach', aggregation: 'sum', targetValue: 4000 }, template: { inputMethod: 'value', unit: 'km', scale: 1 } })
  const ids = (list) => list.map((t) => t.rkey)
  ok(same(ids(compatibleTrackers(km, trackers)), ['run']), `only Run fits a km sum ${show(ids(compatibleTrackers(km, trackers)))}`)
  const variants = [
    ['archived', { ...run, value: { ...run.value, archivedAt: '2026-10-01T00:00:00Z' } }, false],
    ['unlisted', { ...run, value: { ...run.value, visibility: 'unlisted' } }, false],
    ['no visibility', { ...run, value: { ...run.value, visibility: undefined } }, false],
    ['other unit', { ...run, value: { ...run.value, unit: 'mi' } }, false],
    ['unit case and spaces', { ...run, value: { ...run.value, unit: ' KM ' } }, true],
    ['other scale', { ...run, value: { ...run.value, scale: 2 } }, false],
    ['latest goal', { ...run, value: { ...run.value, goal: { type: 'reach', aggregation: 'latest', targetValue: 50 } } }, false],
    ['default (latest) goal', { ...run, value: { ...run.value, goal: { type: 'reach', targetValue: 50 } } }, false],
    ['streak goal', { ...run, value: { ...run.value, goal: { type: 'streak', cadence: { frequency: 'daily' } } } }, true],
    ['no goal', { ...run, value: { ...run.value, goal: undefined } }, true],
    ['in a space', T('number', 'run2', { ...run.value }, { space: SPACE }), false],
    ['someone else’s substrate', T('time', 'clock', { unit: 'km', scale: 1 }), false],
  ]
  for (const [what, t, want] of variants) ok(compatibleTrackers(km, [t]).length === (want ? 1 : 0), `${what} → ${want ? 'fits' : 'doesn’t fit'}`)
  const streak = ch({ substrate: 'number', goal: { type: 'streak' }, template: { inputMethod: 'toggle', scale: 0 } })
  ok(same(ids(compatibleTrackers(streak, trackers)), ['stretch']), `a yes/no streak takes the unitless scale-0 public trackers ${show(ids(compatibleTrackers(streak, trackers)))}`)
  // water has a unit, mood is unlisted, secret is in a space.
  const list = ch({ substrate: 'list', goal: { type: 'reach', targetValue: 30 }, template: { inputMethod: 'note' } })
  ok(same(ids(compatibleTrackers(list, trackers)), ['garden']), 'a list challenge')
  const listOwnGoal = { ...garden, value: { ...garden.value, goal: { type: 'reach', aggregation: 'mean', targetValue: 2 } } }
  ok(compatibleTrackers(list, [listOwnGoal]).length === 1, 'a list goal always sums, whatever aggregation it names')
  const vol = ch({ substrate: 'dataset', goal: { type: 'reach', basis: 'rollup', key: 'volume', aggregation: 'sum' }, template: { inputMethod: 'form' } })
  ok(compatibleTrackers(vol, [lifts]).length === 1, 'a dataset tracker with the bound rollup')
  ok(compatibleTrackers({ ...vol, value: { ...vol.value, goal: { ...vol.value.goal, key: 'tonnage' } } }, [lifts]).length === 0, 'a dataset tracker without the bound rollup')
  ok(compatibleTrackers({ ...vol, value: { ...vol.value, goal: { type: 'reach', basis: 'field', key: 'reps', aggregation: 'sum' } } }, [lifts]).length === 1, 'a bound field')
  ok(compatibleTrackers({ ...vol, value: { ...vol.value, goal: { type: 'reach', basis: 'count' } } }, [lifts]).length === 1, 'a row count')
  // A challenge inside a group space takes trackers in that same space only.
  const inGroup = ch({ substrate: 'number', visibility: 'unlisted', goal: { type: 'reach', aggregation: 'sum' }, template: { unit: 'km', scale: 1 } }, `${GROUP}/${MIRA}/${NS}.challenge/c2`, GROUP)
  const groupRun = T('number', 'grun', { ...run.value, visibility: 'unlisted' }, { space: GROUP })
  const personalRun = T('number', 'prun', { ...run.value }, { space: SPACE })
  ok(same(ids(compatibleTrackers(inGroup, [run, groupRun, personalRun])), ['grun']), 'a group challenge takes its own space’s tracker, unlisted or not')
  ok(compatibleTrackers(inGroup, [run, groupRun], (r) => r?.space || null).length === 1, 'a caller’s spaceOf')
  ok(same(compatibleTrackers(null, trackers), []) && same(compatibleTrackers({ value: {} }, trackers), []), 'no challenge, nothing fits')
  ok(goalAggregation({ type: 'reach' }, 'number') === 'latest' && goalAggregation({ type: 'reach', aggregation: 'mean' }, 'time') === 'mean', 'reach aggregations')
  ok(goalAggregation({ type: 'reach', aggregation: 'mean' }, 'game') === 'sum' && goalAggregation({ type: 'limit' }, 'number') === null && goalAggregation(null, 'number') === null, 'count reaches sum; other goals have none')
  ok(rankDescriptor(km.value) === 'Most km', 'the kept rankDescriptor is untouched')
})

group('challenge · compatibleTrackers compares the input', () => {
  const ch = (value) => ({ uri: `at://${MIRA}/${NS}.challenge/c9`, value: { name: 'X', visibility: 'public', ...value } })
  const ids = (list) => list.map((t) => t.rkey)
  const pub = (t) => ({ ...t, value: { ...t.value, visibility: 'public' } })
  const water0 = { ...water, value: { ...water.value, unit: undefined } }
  // The probe: a unitless, scale-0 yes/no streak. A counter and a rating are
  // unitless and scale 0 too, but they do not write a yes or a no.
  const streak = ch({ substrate: 'number', goal: { type: 'streak', cadence: { frequency: 'daily' } }, template: { inputMethod: 'toggle', scale: 0 } })
  const pool = [water0, pub(mood), stretch]
  ok(same(ids(compatibleTrackers(streak, pool)), ['stretch']), `a yes/no streak takes only yes/no trackers ${show(ids(compatibleTrackers(streak, pool)))}`)
  const count = ch({ substrate: 'number', goal: { type: 'reach', aggregation: 'sum', targetValue: 40 }, template: { inputMethod: 'counter', unit: 'glasses', scale: 0 } })
  const waterAsValue = { ...water, rkey: 'water2', value: { ...water.value, inputMethod: 'value' } }
  const waterNoInput = { ...water, rkey: 'water3', value: { ...water.value, inputMethod: undefined } }
  const waterTimer = { ...water, rkey: 'water4', value: { ...water.value, inputMethod: 'timer' } }
  ok(same(ids(compatibleTrackers(count, [water, waterAsValue, waterNoInput, waterTimer])), ['water', 'water2', 'water3', 'water4']), 'a counter and a value both write an amount (no input reads as value)')
  ok(compatibleTrackers({ ...count, value: { ...count.value, template: { unit: 'glasses', scale: 0 } } }, [water]).length === 1, 'a template without an input reads as value')
  ok(compatibleTrackers({ ...count, value: { ...count.value, template: { inputMethod: 'toggle', unit: 'glasses', scale: 0 } } }, [water]).length === 0, 'a counter does not fit a yes/no')
  // Ratings: the same span, labels aside.
  const rate = ch({ substrate: 'number', goal: { type: 'reach', aggregation: 'mean', targetValue: 4 }, template: { inputMethod: 'rating', scale: 0, rating: { min: 1, max: 5 } } })
  const mood5 = pub(mood)
  const mood10 = { ...mood5, rkey: 'mood10', value: { ...mood5.value, rating: { min: 1, max: 10 } } }
  const moodNo = { ...mood5, rkey: 'moodNo', value: { ...mood5.value, rating: undefined } }
  const moodWords = { ...mood5, rkey: 'moodW', value: { ...mood5.value, rating: { min: 1, max: 5, labels: ['Bad', 'Meh', 'OK', 'Good', 'Great'] } } }
  ok(same(ids(compatibleTrackers(rate, [mood5, mood10, moodNo, moodWords])), ['mood', 'moodNo', 'moodW']), `a rating needs the same min to max (1 to 5 by default) ${show(ids(compatibleTrackers(rate, [mood5, mood10, moodNo, moodWords])))}`)
  // Lists: every list input writes one entry.
  const notes = ch({ substrate: 'list', goal: { type: 'reach', targetValue: 30 }, template: { inputMethod: 'note' } })
  const composer = { ...garden, rkey: 'g2', value: { ...garden.value, inputMethod: 'composer' } }
  const choice = { ...garden, rkey: 'g3', value: { ...garden.value, inputMethod: 'choice', vocabulary: ['A'] } }
  ok(same(ids(compatibleTrackers(notes, [garden, composer, choice])), ['garden', 'g2', 'g3']), 'note, composer and choice all count entries')
  // Datasets: the bound field must mean the same thing.
  const tplFields = [
    { key: 'exercise', label: 'Exercise', type: 'text' },
    { key: 'reps', label: 'Reps', type: 'number', scale: 0 },
    { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 },
  ]
  const field = (key) => ch({ substrate: 'dataset', goal: { type: 'reach', basis: 'field', key, aggregation: 'sum' }, template: { inputMethod: 'form', fields: tplFields, rollups: [{ key: 'volume', label: 'Volume', expr: 'reps * weight' }] } })
  const ds = (rkey, fields, rollups = []) => T('dataset', rkey, { name: rkey, inputMethod: 'form', fields, rollups })
  const same3 = ds('same', tplFields, [{ key: 'volume', label: 'Vol', expr: 'reps*weight' }])
  const lbs = ds('lbs', [tplFields[0], tplFields[1], { ...tplFields[2], unit: 'lb' }], [{ key: 'volume', expr: 'reps * weight' }])
  const fine = ds('fine', [tplFields[0], tplFields[1], { ...tplFields[2], scale: 2 }], [{ key: 'volume', expr: 'reps * weight' }])
  const text = ds('text', [tplFields[0], { ...tplFields[1], type: 'text' }, tplFields[2]], [{ key: 'volume', expr: 'reps * weight' }])
  const other = ds('other', tplFields, [{ key: 'volume', expr: 'reps + weight' }])
  const all = [same3, lbs, fine, text, other]
  ok(same(ids(compatibleTrackers(field('weight'), all)), ['same', 'text', 'other']), `a bound field: same type, unit and scale ${show(ids(compatibleTrackers(field('weight'), all)))}`)
  ok(same(ids(compatibleTrackers(field('reps'), all)), ['same', 'lbs', 'fine', 'other']), `the reps field does not care about weight ${show(ids(compatibleTrackers(field('reps'), all)))}`)
  const roll = { ...field('weight'), value: { ...field('weight').value, goal: { type: 'reach', basis: 'rollup', key: 'volume', aggregation: 'sum' } } }
  ok(same(ids(compatibleTrackers(roll, all)), ['same']), `a bound rollup: the same expression over the same fields ${show(ids(compatibleTrackers(roll, all)))}`)
  const rate1 = ds('r5', [{ key: 'feel', type: 'rating', rating: { min: 1, max: 5 } }])
  const rate2 = ds('r10', [{ key: 'feel', type: 'rating', rating: { min: 1, max: 10 } }])
  const feel = ch({ substrate: 'dataset', goal: { type: 'reach', basis: 'field', key: 'feel', aggregation: 'mean' }, template: { inputMethod: 'form', fields: [{ key: 'feel', type: 'rating' }] } })
  ok(same(ids(compatibleTrackers(feel, [rate1, rate2])), ['r5']), 'a rating field: the same span')
  const oldTpl = ch({ substrate: 'dataset', goal: { type: 'reach', basis: 'field', key: 'weight', aggregation: 'sum' }, template: { inputMethod: 'form' } })
  ok(compatibleTrackers(oldTpl, all).length === all.length, 'a template that does not define the field can only check the key')
  ok(compatibleTrackers(ch({ substrate: 'project', template: {} }), [shed]).length === 1, 'a project takes no input to compare')
})

/* ==========================================================================
   feedItem
   ========================================================================== */

group('feedItem · readings, pinned', () => {
  const byId = Object.fromEntries(myFeedItems(trackers, entriesByTracker, { did: DID, handle: 'alex.test', now: NOW, includeUnlisted: true }).map((it) => [it.rkey || it.id, it]))
  ok(feedEntryText(byId.r2) === '5.9 km', `a figure with its unit (${feedEntryText(byId.r2)})`)
  ok(feedEntryText(byId.w1) === '6 glasses', 'a count')
  ok(feedEntryText(byId.s1) === 'Done' && feedEntryText(byId.s2) === 'Not done', 'a yes/no reads Done or Not done, as everywhere else')
  ok(feedEntryText({ substrate: 'game', result: 'win' }) === 'Won' && feedEntryText({ substrate: 'game', result: 'loss' }) === 'Lost' && feedEntryText({ substrate: 'game', result: 'draw' }) === 'Drew', 'a match result in words, not the lexicon enum')
  ok(feedEntryText({ substrate: 'dataset', fields: [{ key: 'reps', value: 5 }] }) === 'A row', 'a row with no words reads "A row"')
  ok(feedEntryText(byId.t1) === '1h 06m' && feedEntryText(byId.t2) === '42m', `a session in the spec's duration voice (${feedEntryText(byId.t1)})`)
  ok(feedEntryText(byId.g1) === 'Beds' && feedEntryText(byId.g2) === 'Mulched' && feedEntryText(byId.g3) === 'A note', 'a note: its title, else its words, else "A note"')
  ok(feedEntryText(byId.l1) === 'Squat', 'a row: its first words')
  const ms = Object.values(byId).find((it) => it.type === 'milestone')
  ok(ms && feedEntryText(ms) === 'Pour the base', 'a finished step')
  ok(feedEntryText({ type: 'milestone' }) === 'Step done' && feedEntryText({ substrate: 'game' }) === 'A match' && feedEntryText({ substrate: 'project' }) === 'A step', 'the fallbacks are sentence case')
  ok(feedEntryText({ substrate: 'list', note: 'x'.repeat(40) }).length === 26 && feedEntryText({ substrate: 'list', note: 'x'.repeat(40) }).endsWith('…'), 'long words are cut with an ellipsis')
  ok(feedDetailText(byId.g1) === 'Beds · Canal loop, finally dry', `a note's title and words, no em dash (${feedDetailText(byId.g1)})`)
  ok(feedDetailText(byId.l1) === 'Felt good · Squat · 5', 'a row')
  ok(feedDetailText(byId.t1) === 'Papers' && feedDetailText(byId.r2) === 'Canal loop', 'a category; a note')
  ok(whoOf({ actorDid: DID }, DID) === 'you' && whoOf({ actorHandle: 'mira.test' }) === '@mira.test' && whoOf({ actorName: 'Mira' }) === 'Mira' && whoOf({}) === 'someone', 'whoOf')
  ok(trackOf(byId.t1) === 'Reading · Papers' && trackOf(byId.g1) === 'Garden log' && trackOf({}) === 'a tracker', 'trackOf')
  ok(clockOf(byId.t1) === '18:00' && clockOf(byId.r2) === '07:40' && clockOf({}) === '', 'clockOf: the start of a session, else when it was written')
  ok(stampOf(at(17, 7, 40)) === 'Sat 07:40' && stampOf('nope') === '', 'stampOf')
  ok(engagementWord({ likeCount: 2, commentCount: 1 }) === '2 likes · 1 reply' && engagementWord({ likeCount: 1, commentCount: 3 }) === '1 like · 3 replies' && engagementWord({}) === '', 'engagementWord says likes')
  ok(isTextPayload(byId.g1) && isTextPayload(byId.l1) && !isTextPayload(byId.r2), 'isTextPayload')
  ok(isNotes(byId.g1) && isNotes(ms) && isNotes({ substrate: 'game' }) && !isNotes(byId.t1) && !isNotes(byId.r2), 'isNotes')
})

group('feedItem · myFeedItems leaves out what the feed would never show', () => {
  const total = (t, e, d) => `${e.length} for ${t.value.name} on ${d}`
  const all = myFeedItems(trackers, entriesByTracker, { did: DID, handle: 'alex.test', now: NOW, includeUnlisted: true, totalOf: total })
  const pub = myFeedItems(trackers, entriesByTracker, { did: DID, handle: 'alex.test', now: NOW, totalOf: total })
  const keys = (list) => list.map((it) => it.rkey || it.id)
  ok(!keys(all).includes('r4'), 'imports never appear')
  ok(keys(all).includes('r3') && keys(all).includes('m1') && keys(all).includes('x1'), 'includeUnlisted keeps everything else')
  ok(!keys(pub).includes('r3'), 'an unlisted entry of a public tracker is left out')
  ok(!keys(pub).includes('m1'), 'an unlisted tracker is left out')
  ok(!keys(pub).includes('x1'), 'a tracker in a space is left out, even marked public')
  ok(same(keys(pub), keys(all).filter((k) => !['r3', 'm1', 'x1'].includes(k))), 'and nothing else is')
  ok(pub.every((it) => it.mine && it.actorDid === DID && it.actorHandle === 'alex.test'), 'every item is yours')
  ok(pub.find((it) => it.rkey === 'r2').total === '4 for Run on 2026-10-18', 'totalOf writes the total')
  ok(myFeedItems([run], entriesByTracker, { now: NOW }).every((it) => it.total === ''), 'no totalOf, no total')
  ok(keys(myFeedItems(trackers, entriesByTracker, { now: NOW, from: '2026-10-17', to: '2026-10-17' })).every((k) => ['r1', 's2', 't2', 'l1'].includes(k) || k.includes('-ms-')), 'from/to bound the days')
  const live = runningItem({ trackerUri: read.uri, startedAt: at(18, 19, 30), category: 'Novel' }, trackers, NOW, DID)
  ok(live && live.live && live.value === 2520 && live.total === '42m today' && live.date === '2026-10-18' && live.id === `${read.uri}:live`, `the running clock ${show(live?.total)}`)
  ok(runningItem(null, trackers, NOW) === null && runningItem({ trackerUri: 'at://x/y/z', startedAt: at(18, 19, 0) }, trackers, NOW) === null, 'no clock, no item')
})

group('feedItem · records into items, and back', () => {
  const entry = { uri: `at://${MIRA}/${NS}.entry/3kabc`, value: { tracker: `at://${MIRA}/${NS}.number/run`, trackerKind: 'number', date: '2026-10-18', value: 84, note: 'Canal loop', createdAt: at(18, 20, 12) } }
  const track = { value: { name: 'Run', inputMethod: 'value', unit: 'km', scale: 1, color: 'moss', engagement: 'followers' } }
  const it = feedItemFromRecords(entry, track, { handle: 'mira.test', displayName: 'Mira Okafor', avatar: 'https://x/a.jpg' })
  ok(it.actorDid === MIRA && it.rkey === '3kabc' && it.id === entry.uri && it.uri === entry.uri, 'the owner and rkey come off the URI')
  ok(it.actorName === 'Mira Okafor' && it.actorHandle === 'mira.test' && it.actorAvatar === 'https://x/a.jpg', 'the profile')
  ok(it.name === 'Run' && it.unit === 'km' && it.scale === 1 && it.color === 'moss' && it.engagement === 'followers' && it.inputMethod === 'value', 'the tracker')
  ok(feedEntryText(it) === '8.4 km' && it.type === 'entry' && it.substrate === 'number', 'reads like any item')
  const bare = feedItemFromRecords(entry, null, null, { did: 'did:plc:other', rkey: 'r' })
  ok(bare.name === 'a tracker' && bare.actorHandle === null && bare.actorName === null && bare.inputMethod === null && bare.actorDid === 'did:plc:other' && bare.rkey === 'r', 'without the tracker or the profile')
  ok(feedItemFromRecords(null) === null, 'no entry, no item')
  const items = [
    { ...it, fields: null },
    { id: `at://${MIRA}/${NS}.entry/3kdef`, uri: `at://${MIRA}/${NS}.entry/3kdef`, trackerUri: track.uri, date: '2026-10-17', value: 50, createdAt: at(17, 8, 0) },
    { id: 'x', uri: 'at://x/y/z' },
  ]
  const back = entriesFromItems(items)
  ok(Object.keys(back).length === 1 && back[`at://${MIRA}/${NS}.number/run`]?.length === 1, 'grouped by tracker; items without one dropped')
  ok(same(back[`at://${MIRA}/${NS}.number/run`][0], { rkey: '3kabc', value: { date: '2026-10-18', value: 84, createdAt: at(18, 20, 12), note: 'Canal loop', title: '', choice: '' } }), 'the store entry shape')
  ok(same(trackerFromRow({ uri: 'at://a/b/c', kind: 'time', record: { name: 'R' } }), { uri: 'at://a/b/c', substrate: 'time', value: { name: 'R' } }) && trackerFromRow({}) === null, 'trackerFromRow')
})

/* ==========================================================================
   levelText
   ========================================================================== */

const levels = [
  { level: 7, title: 'Sapling', progress: { into: 240, span: 700 } },
  { level: 9, title: 'Committed', progress: { into: 560, span: 900 } },
  { level: 1, title: '', progress: { into: 0, span: 100 } },
  { level: 30, title: 'Legendary', progress: { into: 0, span: 0 } },
  { level: 12, title: 'Grove', progress: { into: 12500, span: 1200 } },
  { level: 2, title: 'Sprout' },
]
group('levelText · pinned', () => {
  const w = levelWords(levels[1])
  ok(w.head === '9 · Committed' && w.toNext === '340 XP to 10' && w.left === 340 && w.pct === 62, `D16's "340 XP to 10" ${show(w)}`)
  ok(levelWords(levels[0]).xp === '240 of 700 XP to level 8', 'the long form')
  ok(levelWords(levels[2]).head === '1', 'no title')
  ok(levelWords(levels[3]).xp === '' && levelWords(levels[3]).toNext === '' && levelWords(levels[3]).pct === 0, 'no next level')
  ok(levelWords(levels[4]).pct === 100 && levelWords(levels[4]).left === 0, 'over-full clamps')
  ok(levelWords(levels[5]).span === 0 && levelWords().head === 'undefined', 'no progress reads 0')
})

/* ==========================================================================
   notifications
   ========================================================================== */

const CH = `at://${MIRA}/${NS}.challenge/c1`
const ENTRY = `at://${DID}/${NS}.entry/r2`
const rowsN = [
  { id: 1, type: 'challenge_invite', actor_did: MIRA, actor_handle: 'mira.test', subject_uri: CH, record: { name: 'Autumn kilometres' }, indexed_at: at(18, 9, 0) },
  { id: 2, type: 'challenge_join', actor_did: MIRA, subject_uri: CH, subject_collection: `${NS}.challenge`, indexed_at: at(18, 8, 30) },
  { id: 3, type: 'follow', actor_did: MIRA, actor_handle: 'mira.test', indexed_at: at(17, 22, 0) },
  { id: 4, type: 'like', actor_did: MIRA, actor_handle: 'mira.test', subject_uri: ENTRY, indexed_at: at(17, 21, 0) },
  { id: 5, type: 'comment', actor_did: MIRA, actor_handle: 'mira.test', subject_uri: ENTRY, subject_collection: `${NS}.entry`, record: { text: 'Dry at last' }, created_at: at(15, 10, 0) },
  { id: 6, type: 'referral', actor_did: 'did:plc:sam', indexed_at: at(15, 9, 0) },
  { id: 7, type: 'mystery', actor_handle: 'sam.test', subject_uri: run.uri, subject_collection: `${NS}.number`, indexed_at: at(12, 9, 0) },
  { id: 8, type: 'like', actor_handle: 'sam.test', indexed_at: at(12, 8, 0) },
  { id: 9, type: 'challenge_invite', record: {} },
  { id: 10, type: 'follow', indexed_at: at(18, 7, 0) },
]
group('notifications · pinned', () => {
  ok(textFor(rowsN[0]) === '@mira.test invited you to “Autumn kilometres”', 'an invite')
  ok(textFor(rowsN[8]) === 'Someone invited you to “a challenge”', 'an invite with no name says challenge')
  ok(textFor(rowsN[1]) === 'Someone joined your challenge' && textFor(rowsN[3]) === '@mira.test liked your entry', 'join and like say challenge and entry')
  ok(textFor(rowsN[4]) === '@mira.test replied: Dry at last' && textFor(rowsN[6]) === '@sam.test sent you a notification', 'a reply; an unknown type')
  ok(TYPE_WORD.like === 'Like' && TYPE_WORD.comment === 'Reply', 'the type words')
  ok(same(targetFor(rowsN[2]), { kind: 'profile', did: MIRA, handle: 'mira.test' }) && targetFor(rowsN[9]) === null, 'a follow leads to the person')
  ok(same(targetFor(rowsN[0]), { kind: 'challenge', uri: CH }) && same(targetFor(rowsN[3]), { kind: 'activity', uri: ENTRY }) && same(targetFor(rowsN[6]), { kind: 'record', uri: run.uri }), 'records lead to their pages')
  ok(targetFor(rowsN[7]) === null && targetFor(null) === null, 'a row without a subject leads nowhere')
  ok(clockFor(rowsN[0]) === '09:00' && clockFor(rowsN[8]) === '', 'clockFor')
  ok(notificationTime(rowsN[4]) === Date.parse(at(15, 10, 0)), 'created_at when not indexed')
  const days = groupByDay(rowsN, NOW)
  ok(same(days.map((d) => d.key), ['2026-10-18', '2026-10-17', '2026-10-15', '2026-10-12', 'unknown']), `newest day first, the unreadable last ${show(days.map((d) => d.key))}`)
  ok(days[0].label === 'Today' && days[0].today && days[1].label === 'Yesterday' && days[4].label === 'Earlier', 'Today, Yesterday, Earlier')
  ok(days[2].label === new Date(2026, 9, 15).toLocaleDateString(undefined, { weekday: 'long', day: 'numeric', month: 'long' }), `an older day in the locale's words (${days[2].label})`)
  ok(days[0].count === 3 && days[0].countText === '3 notifications' && days[4].countText === '1 notification', 'the counts')
  ok(same(days[0].rows.map((r) => r.n.id), [1, 2, 10]), 'rows keep their order inside a day')
})

/* ==========================================================================
   shareTriggers
   ========================================================================== */

const goalTypes = [null, 'streak', 'reach', 'range', 'limit']
const triggerTrackers = []
for (const s of ['number', 'time', 'list', 'dataset', 'game', 'project']) {
  for (const g of goalTypes) triggerTrackers.push({ substrate: s, uri: `at://${DID}/${NS}.${s}/${g}`, value: { goal: g ? { type: g } : undefined } })
}
group('shareTriggers · pinned', () => {
  ok(same(triggersFor({ substrate: 'number', value: { goal: { type: 'reach' } } }).map((t) => t.value), ['cadence', 'goal', 'record']), 'a reach goal posts on a new record')
  ok(same(triggersFor({ substrate: 'time', value: { goal: { type: 'reach' } } }).map((t) => t.value), ['cadence', 'goal']), 'a time reach never offers record')
  ok(same(triggersFor({ substrate: 'dataset' }).map((t) => t.label), ['As you write']), 'a dataset writes')
  ok(triggerFor({ substrate: 'number', value: { goal: { type: 'streak' }, share: { trigger: 'streak' } } }) === 'streak', 'a stored trigger it still offers')
  ok(triggerFor({ substrate: 'number', value: { goal: { type: 'limit' }, share: { trigger: 'streak' } } }) === 'cadence', 'a trigger the goal no longer offers falls back')
  ok(triggerFor(null) === 'cadence', 'no tracker')
  for (const [n, want] of [[0, 1], [-5, 1], [1.9, 1], ['12', 12], [400, 365], [NaN, 1], [undefined, 1], ['x', 1], [365, 365]]) ok(clampEvery(n) === want, `clampEvery ${n} → ${want}`)
  ok(same(shareUnitWords('list'), { one: 'entry', many: 'entries' }) && same(shareUnitWords('dataset'), { one: 'log', many: 'logs' }) && same(shareUnitWords('time'), { one: 'session', many: 'sessions' }), 'the unit words')
  ok(everyText(1, 'project') === '1 milestone' && everyText(3, 'number') === '3 logs', 'everyText')
  const labels = Object.values(TRIGGERS).flat().map((t) => t.label)
  ok(labels.every((l) => /^[A-Z][a-z ]+$/.test(l)), 'every label is sentence case')
})

/* ==========================================================================
   shareText payloads, richtext, engagement, connection
   ========================================================================== */

group('shareText · compose payloads', () => {
  const session = { did: DID, handle: 'alex.test' }
  const value = { name: 'Autumn kilometres', description: 'Most km in October.', substrate: 'number', goal: { type: 'reach' }, template: { unit: 'km' } }
  const mentions = [{ did: MIRA, handle: 'mira.test', avatar: 'x' }, { did: 'did:plc:nohandle', handle: '' }, null]
  const p = challengeInvitePayload({ challenge: { uri: CH, value }, mentions, session })
  ok(p.kind === 'challenge' && p.message === 'I started a challenge on [App name]: “Autumn kilometres”. Come compete for the most km.', `the invite says challenge (${p.message})`)
  ok(same(p.mentions, [{ did: MIRA, handle: 'mira.test' }]), 'mentions without a handle are dropped')
  ok(p.embed.external.title === 'Autumn kilometres · [App name]' && p.embed.external.description === 'Most km in October.' && p.embed.external.uri === p.link, 'the link card')
  ok(p.link === shareUrl({ kind: 'challenge', title: 'Autumn kilometres', subtitle: 'Most km in October.', handle: 'alex.test', ref: 'alex.test', to: `/profile/${MIRA}/${NS}.challenge/c1` }), 'the share link carries the referral and lands on the challenge itself')
  ok(challengeSharePath({ uri: CH }) === `/profile/${MIRA}/${NS}.challenge/c1` && challengeSharePath({ value }) === '/friends/groups' && challengeSharePath({ uri: `${GROUP}/${MIRA}/${NS}.challenge/c2` }) === '/friends/groups', 'a challenge lands on its permalink, else Groups')
  ok(challengeInvitePayload({ challenge: { uri: CH, value }, to: '/challenges' }).link.includes(encodeURIComponent('/challenges')) || challengeInvitePayload({ challenge: { uri: CH, value }, to: '/challenges' }).link.includes('to=%2Fchallenges'), 'a legacy screen can keep its own target')
  ok(!/to=%2Fchallenges|to=%2Finsights/.test(p.link), `no legacy route in a new link: ${p.link}`)
  ok(p.ogImageUrl === ogImageUrl({ kind: 'challenge', title: 'Autumn kilometres', subtitle: 'Most km in October.', handle: 'alex.test' }), 'the OG image')
  const bare = challengeInvitePayload({ challenge: { substrate: 'number', goal: { type: 'streak' } } })
  ok(bare.message.includes('“a challenge”') && bare.message.includes('the longest streak') && bare.embed.external.title === 'Challenge · [App name]' && bare.embed.external.description === 'Join this challenge and track together on the AT Protocol.', 'a bare value, with no session')
  ok(!/league/i.test(JSON.stringify([p, bare])), 'no "league" anywhere')
  // Same link, card and image the legacy invite built; only the noun moved.
  const legacyMessage = challengeInviteText({ challengeName: value.name, unit: value.template.unit, goalType: value.goal.type })
  ok(p.message === legacyMessage.replace('a league', 'a challenge'), 'the legacy message with challenge for league')
  const legacyCard = challengeCardEmbed({ link: p.link, challengeName: value.name, description: value.description })
  ok(same(p.embed, legacyCard), 'the legacy card when there is a description')
  ok(challengeInviteText({}).includes('league'), 'the kept challengeInviteText is untouched')
  const r = reportSharePayload({ title: 'Autumn', widgetCount: 3, session })
  const og = { kind: 'log', title: 'Autumn', subtitle: pluralize(3, 'chart'), handle: 'alex.test' }
  // A shared link is opened by someone else, so it lands on your public profile, never your own Board (P6.14).
  const link = shareUrl({ ...og, ref: 'alex.test', to: '/profile/alex.test' })
  ok(same(r, { kind: 'log', message: widgetPostText({ title: 'Autumn', sublabel: '3 charts' }), embed: widgetCardEmbed({ link, title: 'Autumn', valueText: '3 charts' }), link, ogImageUrl: ogImageUrl(og) }), 'a board, as InsightsView built it, landing on your profile')
  ok(reportSharePayload({}).message === 'Untitled board (0 charts)', 'an untitled board is a board')
  const w = widgetSharePayload({ heading: 'Run', headline: { value: '22.6', unit: 'km', sublabel: 'this week' }, session: { did: DID } })
  const wog = { kind: 'log', title: 'Run', value: '22.6 km', subtitle: 'this week', handle: undefined }
  // No tracker given: it lands on your profile (with one, its public permalink: check-sharing.mjs).
  const wlink = shareUrl({ ...wog, ref: DID, to: `/profile/${DID}` })
  ok(same(w, { kind: 'log', message: 'Run: 22.6 km (this week)', embed: widgetCardEmbed({ link: wlink, title: 'Run', valueText: '22.6 km' }), link: wlink, ogImageUrl: ogImageUrl(wog) }), 'a chart, as DashboardWidget built it, landing on your profile (the DID refers when there is no handle)')
  ok(widgetSharePayload({ heading: 'Run' }) === null, 'no headline, nothing to share')
})

group('richtext · the budget and the host', () => {
  ok(POST_MAX_GRAPHEMES === 300, 'the limit')
  ok(same(postBudget('Hello', []), { used: 5, left: 295, max: 300 }), 'no mentions')
  ok(same(postBudget('Hello', [{ did: MIRA, handle: 'mira.bsky.social' }]), { used: 25, left: 275, max: 300 }), 'a mention line: the handle, "@", a space and the line break')
  ok(postBudget('👍🏽', []).used === 2, 'graphemes are counted in code points, as clampPostText does')
  ok(postBudget('x'.repeat(320), []).left === 0, 'never below 0')
  ok(postBudget(null, null).used === 0, 'nothing')
  ok(hostOf('https://bsky.app/profile/x?ref=1') === 'bsky.app' && hostOf('not a url') === 'not a url', 'hostOf')
})

group('engagement · likeCountWithLocal', () => {
  const likes = [{ value: { subject: ENTRY } }]
  ok(same(likeCountWithLocal({ uri: ENTRY, likeCount: 2, likedByMe: false }, likes), { liked: true, count: 3 }), 'a fresh like counts at once')
  ok(same(likeCountWithLocal({ uri: ENTRY, likeCount: 3, likedByMe: true }, likes), { liked: true, count: 3 }), 'an indexed like counts once')
  ok(same(likeCountWithLocal({ uri: ENTRY, likeCount: 3, likedByMe: true }, []), { liked: false, count: 2 }), 'a fresh unlike takes it back')
  ok(same(likeCountWithLocal({ uri: ENTRY, likeCount: 0, likedByMe: true }, []), { liked: false, count: 0 }), 'never below 0')
  ok(same(likeCountWithLocal({ likeCount: 1 }, likes, ENTRY), { liked: true, count: 2 }), 'a separate subject URI (the thread)')
  ok(same(likeCountWithLocal(null, null), { liked: false, count: 0 }), 'nothing')
  // Before the store has read your likes the AppView's stands, until you take it back.
  const indexed = { uri: ENTRY, likeCount: 3, likedByMe: true }
  ok(same(likeCountWithLocal(indexed, [], ENTRY, { known: false }), { liked: true, count: 3 }), 'not known: the AppView\'s like is yours')
  ok(same(likeCountWithLocal(indexed, [], ENTRY, { known: false, unliked: new Set([ENTRY]) }), { liked: false, count: 2 }), 'not known: an unlike this session lets go')
  ok(same(likeCountWithLocal(indexed, likes, ENTRY, { known: false, unliked: new Set([ENTRY]) }), { liked: true, count: 3 }), 'not known: liked again after it')
})

group('connection · the preview', () => {
  ok(looksLikeNsid('app.bsky.feed.post') && looksLikeNsid(' fm.teal.alpha.feed.play ') && !looksLikeNsid('app.bsky') && !looksLikeNsid('1app.bsky.x') && !looksLikeNsid(''), 'looksLikeNsid')
  ok(previewWindowStart({ connectedAt: at(10, 12, 0) }, NOW) === '2026-10-10' && previewWindowStart({}, NOW) === '2026-10-18' && previewWindowStart(null, NOW) === '2026-10-18', 'the past ends at connectedAt, else today')
  const res = { records: 9, capped: false, entries: [{ value: { date: '2026-10-09', value: 25 } }, { value: { date: '2026-10-10', value: 15 } }, { value: { date: '2026-10-18', value: 10 } }] }
  const s = summarizePreview(res, { metric: 'sum', connectedAt: at(10, 12, 0) }, 1, NOW)
  ok(s.days === 3 && s.total === 5 && s.past === 1 && s.records === 9 && s.capped === false, `the figures, unscaled ${show({ days: s.days, total: s.total, past: s.past })}`)
  ok(summarizePreview(res, {}, 0, NOW).past === 2, 'a new connection counts the past from today')
  ok(summarizePreview(null, {}, 0, NOW) === null && summarizePreview({}, {}, 0, NOW).days === 0, 'no result')
})

/* ==========================================================================
   onboarding and preset shapes
   ========================================================================== */

// What the legacy Onboarding.jsx#buildGroups made of each pick (compared
// with it pick by pick until the swap): each chooser and how many presets it
// suggests, in order.
const selections = [
  [[], false, []],
  [[], true, ['essentials:5']],
  [['athlete'], false, ['athlete:7']],
  [['athlete', 'reader'], true, ['essentials:5', 'athlete:6', 'reader:6']],
  [['reader', 'athlete'], true, ['essentials:5', 'athlete:6', 'reader:6']],
  [['musiclover', 'cinephile', 'gamer'], false, ['cinephile:4', 'musiclover:3', 'gamer:3']],
  [
    PERSONAS.map((p) => p.id),
    true,
    ['essentials:5', 'athlete:6', 'writer:5', 'artist:4', 'engineer:5', 'parent:4', 'student:4', 'gardener:5', 'farmer:4', 'cook:4', 'musician:4', 'reader:6', 'cinephile:3', 'musiclover:3', 'taster:3', 'gamer:3'],
  ],
  [['nobody'], false, []],
]
group('onboarding · the suggestions', () => {
  for (const [sel, ess, want] of selections) {
    const got = buildGroups(sel, ess).map((x) => `${x.persona.id}:${x.presets.length}`)
    ok(same(got, want), `buildGroups(${sel.length > 3 ? 'every persona' : sel.join(', ') || 'none'}${ess ? ' + essentials' : ''}): ${show(got)}`)
  }
  const g = buildGroups(['reader', 'athlete'], true)
  ok(same(g.map((x) => x.persona.id), ['essentials', 'athlete', 'reader']), 'essentials first, then catalogue order, never pick order')
  const ids = groupPresetIds(g)
  ok(new Set(ids).size === ids.length, 'every suggestion appears once')
  ok(g[0].presets.some((p) => p.id === 'gen-sleep') && !g[1].presets.some((p) => p.id === 'gen-sleep'), 'Sleep goes to the first chooser that suggests it')
  ok(same(buildGroups([], false), []) && same(buildGroups(['nobody'], false), []), 'nothing chosen, nothing suggested')
  const folders = defaultFolderIds(g)
  ok(folders instanceof Set && same([...folders], g.filter((x) => x.presets.length >= 2).map((x) => x.persona.id)), 'groups of two or more start as folders')
  const enabled = new Set(ids.filter((id) => id !== 'reader-daily' && id !== 'reader-shelf'))
  const defs = folderDefsFor(g, folders, enabled)
  ok(defs.every((d) => d.ids.length >= 2 && d.ids.every((id) => enabled.has(id))) && defs.every((d) => !('icon' in d)), 'a folder holds two or more enabled trackers, and no icon')
  ok(same(folderDefsFor(g, ['athlete'], ids).map((d) => d.name), ['Athlete']), 'arrays work as well as sets')
  const one = new Set([g[1].presets[0].id])
  ok(same(folderDefsFor(g, folders, one), []), 'a folder with one tracker left is dropped')
  const { items, picked } = seedItemsFor(g, enabled)
  ok(items.length === enabled.size && same(items.map((i) => i.id), ids.filter((id) => enabled.has(id))) && same(picked.map((p) => p.id), items.map((i) => i.id)), 'the seed list: every enabled tracker once, in review order')
  ok(items.every((i) => i.substrate === getPreset(i.id).substrate && i.fields && typeof i.fields.name === 'string'), 'each with its substrate and its fields')
  // The fields come from the one producer (trackerDraft.buildFields), and say
  // what the legacy buildPresetFields said, two defaults written out.
  const strip = (f) => JSON.parse(JSON.stringify(f, (k, v) => (k === 'id' || k === 'connectedAt' || k === 'startDate' || k === 'deadline' ? undefined : v)))
  const canon = (o) => (Array.isArray(o) ? o.map(canon) : o && typeof o === 'object' ? Object.fromEntries(Object.keys(o).sort().map((k) => [k, canon(o[k])])) : o)
  const legacyFields = (p) => {
    const o = strip(buildPresetFields(p))
    if (p.substrate === 'number' && p.inputMethod === 'toggle') o.scale = 0
    if (p.substrate === 'project') o.milestones = o.milestones.map((m) => ({ done: false, ...m }))
    return canon(o)
  }
  for (const i of items) ok(same(canon(strip(i.fields)), legacyFields(getPreset(i.id))), `the fields for ${i.id} are buildPresetFields' through buildFields`)
  ok(same(seedItemsFor(g, []), { items: [], picked: [] }), 'nothing enabled')
  ok(needsOnboarding({ status: 'ready', loadedAt: 1, trackers: [], folders: [] }, { online: true }) === true && needsOnboarding({ status: 'ready', loadedAt: 1, trackers: [run] }, {}) === false, 'needsOnboarding is untouched')
})

group('presetShape · pinned', () => {
  ok(shapeOf(null) === 'bars' && shapeOf({ substrate: 'number', inputMethod: 'toggle' }) === 'yesno' && shapeOf({ substrate: 'list', inputMethod: 'choice' }) === 'choice', 'shapes')
  ok(personaShape({ presetIds: [] }) === 'bars' && personaShape(null) === 'bars', 'an empty persona')
  ok(personaShape({ presetIds: ['a', 'b'] }, (id) => (id === 'a' ? { substrate: 'number', inputMethod: 'toggle' } : { substrate: 'time' })) === 'clips', 'the first shape that isn’t yes/no')
  ok(personaShape({ presetIds: ['a'] }, () => ({ substrate: 'number', inputMethod: 'toggle' })) === 'yesno', 'all yes/no reads yes/no')
})

group('ownRecords · an empty list is none only once the store has read it', () => {
  ok(ownRecordsState({ status: 'ready', loadedAt: 1, settledAt: 1 }, true) === 'known', 'a load this session came back complete')
  ok(ownRecordsState({ status: 'error', settledAt: 1 }, true) === 'failed' && ownRecordsState({ status: 'error', settledAt: 1 }, false) === 'offline', 'a failed first load: failed, or offline')
  ok(ownRecordsState({ status: 'loading' }, true) === 'wait' && ownRecordsState({ status: 'idle' }, true) === 'wait', 'still loading')
  ok(ownRecordsState({ status: 'ready', loadedAt: null, settledAt: null }, true) === 'wait', 'a snapshot whose load is on its way')
  ok(ownRecordsState({ status: 'ready', loadedAt: null, settledAt: null }, false) === 'known', 'a snapshot offline with no load yet stands (offline first)')
  ok(ownRecordsState({ status: 'ready', loadedAt: null, settledAt: 5 }, true) === 'failed' && ownRecordsState({ status: 'ready', loadedAt: null, settledAt: 5 }, false) === 'offline', 'a partial load proves nothing')
  ok(ownRecordsState({ status: 'ready', loadedAt: 3, settledAt: 5 }, false) === 'known', 'a later partial load keeps a complete one')
  // Final sweep S6: a space set the last whole load didn't merge (trackerStore's spacesBehind).
  const behind = (b) => ({ status: 'ready', loadedAt: 3, settledAt: 5, spacesBehind: b })
  ok(ownRecordsState(behind('wait'), true, { spaces: true }) === 'wait', 'the lists that hold space records wait for the load merging a new set')
  ok(ownRecordsState(behind('failed'), true, { spaces: true }) === 'failed', 'and say they didn’t load once no load is left to merge it')
  ok(ownRecordsState(behind('wait'), false, { spaces: true }) === 'offline', 'offline meanwhile')
  ok(ownRecordsState(behind('wait'), true) === 'known' && ownRecordsState(behind('failed'), true) === 'known', 'follows and blocks, never in a space, stay known')
  ok(ownRecordsState(behind(null), true, { spaces: true }) === 'known', 'nothing behind: known')
  ok(ownRecordsState({ status: 'ready', loadedAt: null, settledAt: null, spacesBehind: 'wait' }, true, { spaces: true }) === 'wait', 'no whole load yet: as before')
  {
    const read = (f) => fs.readFileSync(new URL(`../${f}`, import.meta.url), 'utf8')
    ok(/const own = useOwnRecords\(\{ spaces: true \}\)/.test(read('src/screens/groups/Groups.jsx')), 'Your challenges asks with spaces')
    ok(/const own = useOwnRecords\(\{ spaces: true \}\)/.test(read('src/screens/challenge/Challenge.jsx')), 'a challenge’s Join asks with spaces')
    ok(/const ownState = useOwnRecords\(\{ spaces: true \}\)/.test(read('src/hooks/useFriendsGroups.js')), 'the Friends groups strip asks with spaces')
  }
})

/* ==========================================================================
   reportService.SUBJECT_LABEL
   ========================================================================== */

if (reportService) {
  group('reportService · SUBJECT_LABEL', () => {
    ok(same(reportService.SUBJECT_LABEL, { account: 'account', tracker: 'tracker', entry: 'entry', challenge: 'challenge' }), 'tracker, entry and challenge (were track, mark and league)')
    ok(reportService.subjectLabel('entry') === 'entry' && reportService.subjectLabel('nope') === 'content' && reportService.subjectLabel() === 'content', 'subjectLabel')
    ok(typeof reportService.submitReport === 'function' && Array.isArray(reportService.REPORT_REASONS), 'the kept exports are still there')
  })
} else skip('reportService · SUBJECT_LABEL', 'esbuild is not installed')

/* ==========================================================================
   AppView reads, the level, someone's streak and a GIF's metadata (wave 5b)
   ========================================================================== */

// Bundle `rel` for Node: the module itself, src/utils, src/constants,
// node_modules and `real` load for real; `fakes` (repo path → source) stand
// in for those modules; everything else is the stub. `env` is import.meta.env.
async function loadWith(rel, { real = [], fakes = {}, env = {} } = {}) {
  if (!esbuild) return null
  const realAbs = new Set([rel, ...real].map((r) => path.join(ROOT, r)))
  const fakeAbs = Object.fromEntries(Object.entries(fakes).map(([k, v]) => [path.join(ROOT, k), v]))
  const keepDirs = ['src/utils', 'src/constants'].map((d) => path.join(ROOT, d) + path.sep)
  const nm = `${path.sep}node_modules${path.sep}`
  const out = await esbuild.build({
    entryPoints: [path.join(ROOT, rel)],
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
    jsx: 'automatic',
    logLevel: 'silent',
    define: { 'import.meta.env': JSON.stringify(env), 'process.env.NODE_ENV': '"production"' },
    plugins: [
      {
        name: 'fakes',
        setup(build) {
          build.onResolve({ filter: /.*/ }, async (args) => {
            if (args.pluginData?.skip || args.kind === 'entry-point') return undefined
            if (!args.path.startsWith('.') && !args.path.startsWith('/')) return undefined
            const r = await build.resolve(args.path, { resolveDir: args.resolveDir, kind: args.kind, importer: args.importer, pluginData: { skip: true } })
            if (r.errors.length) return { path: args.path, namespace: 'stub' }
            if (fakeAbs[r.path] != null) return { path: r.path, namespace: 'fake' }
            if (r.path.includes(nm) || realAbs.has(r.path) || keepDirs.some((d) => r.path.startsWith(d))) return { path: r.path }
            return { path: r.path, namespace: 'stub' }
          })
          build.onLoad({ filter: /.*/, namespace: 'stub' }, () => ({ contents: STUB, loader: 'js' }))
          build.onLoad({ filter: /.*/, namespace: 'fake' }, (a) => ({ contents: fakeAbs[a.path], loader: 'js' }))
        },
      },
    ],
  })
  return import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
}
async function loadedWith(rel, opts) {
  try {
    return await loadWith(rel, opts)
  } catch (e) {
    ok(false, `${rel} loads (${String(e?.message || e).replace(/data:text\S+/g, '<bundle>').slice(0, 200)})`)
    return null
  }
}

const AV_ENV = { VITE_SUPABASE_URL: 'https://appview.test', VITE_SUPABASE_ANON_KEY: 'anon' }
const json = (body, status = 200) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json' } })
// The answer `p` gives, or 'waiting' if none comes within `ms`.
const within = (p, ms) => Promise.race([p.then((v) => ({ v }), (e) => ({ e })), new Promise((r) => setTimeout(() => r('waiting'), ms))])
const realFetch = globalThis.fetch
const realSetTimeout = globalThis.setTimeout
// Every fetch in this part goes through `avAnswer` (set per check). It is
// in place before the bundles load, since a client may keep the fetch it
// found then; it is put back at the end of the part.
let avAnswer = null
globalThis.fetch = (u, init) => (avAnswer ? avAnswer(u, init) : realFetch(u, init))

// ---- F4-3: one attempt per AppView read, with a deadline -------------------

const SB = await loadedWith('src/services/supabase.js', { env: AV_ENV })
if (SB?.supabase) {
  await group('supabase · one attempt per AppView read, and a deadline (F4-3)', async () => {
    let calls = 0
    try {
      avAnswer = async () => {
        calls++
        throw new TypeError('Failed to fetch')
      }
      let t0 = Date.now()
      let r = await SB.supabase.from('trackerapp_levels').select('did')
      ok(!!r.error && r.data == null, 'a read that cannot reach the AppView answers an error')
      ok(calls === 1 && Date.now() - t0 < 900, `and is asked once and says so at once (${calls} fetches in ${Date.now() - t0} ms; was 4 over about 7 s)`)

      calls = 0
      avAnswer = async () => {
        calls++
        return json({ code: 'PGRST002', message: 'schema cache' }, 503)
      }
      t0 = Date.now()
      r = await SB.supabase.from('trackerapp_levels').select('did')
      ok(r.status === 503 && !!r.error && calls === 1 && Date.now() - t0 < 900, `a 503 is one fetch too (${calls} in ${Date.now() - t0} ms)`)

      // A connection that never answers, and one that stalls after the
      // headers: the deadline (APPVIEW_TIMEOUT_MS, shrunk here) ends both.
      ok(SB.APPVIEW_TIMEOUT_MS >= 5000 && SB.APPVIEW_TIMEOUT_MS <= 30000, `a deadline of 5 to 30 s (${SB.APPVIEW_TIMEOUT_MS})`)
      globalThis.setTimeout = (fn, ms, ...a) => realSetTimeout(fn, ms === SB.APPVIEW_TIMEOUT_MS && ms ? 20 : ms, ...a)
      const aborted = () => new DOMException('The operation was aborted.', 'AbortError')
      avAnswer = (u, init = {}) => new Promise((_, no) => init.signal?.addEventListener('abort', () => no(aborted())))
      let got = await within(SB.supabase.from('trackerapp_levels').select('did'), 1500)
      ok(got !== 'waiting' && !!got.v?.error, `a fetch that never answers ends in an error (${got === 'waiting' ? 'still waiting after 1.5 s' : show(got.v?.error?.message)})`)
      // The deadline doesn't lean on the fetch hearing its signal.
      avAnswer = () => new Promise(() => {})
      got = await within(SB.supabase.from('trackerapp_levels').select('did'), 1500)
      ok(got !== 'waiting' && /AbortError/.test(got.v?.error?.message || ''), `a fetch that never answers and ignores its signal ends in an error too (${got === 'waiting' ? 'still waiting after 1.5 s' : show(got.v?.error?.message)})`)
      avAnswer = async () => ({ status: 200, statusText: 'OK', headers: new Headers(), arrayBuffer: () => new Promise(() => {}) })
      got = await within(SB.supabase.from('trackerapp_levels').select('did'), 1500)
      ok(got !== 'waiting' && !!got.v?.error, `and so does a body that never ends and ignores it (${got === 'waiting' ? 'still waiting after 1.5 s' : show(got.v?.error?.message)})`)
      avAnswer = async (u, init = {}) =>
        new Response(
          new ReadableStream({
            start(c) {
              c.enqueue(new TextEncoder().encode('[{"did":'))
              init.signal?.addEventListener('abort', () => c.error(aborted()))
            },
          }),
          { status: 200, headers: { 'content-type': 'application/json' } },
        )
      got = await within(SB.supabase.from('trackerapp_levels').select('did'), 1500)
      ok(got !== 'waiting' && !!got.v?.error, `a body that stalls after the headers ends in an error too (${got === 'waiting' ? 'still waiting after 1.5 s' : show(got.v?.error?.message)})`)
    } finally {
      avAnswer = null
      globalThis.setTimeout = realSetTimeout
    }
    // timeoutFetch hands an answer on whole, and a caller's signal still stops it.
    const tf = SB.timeoutFetch
    ok(typeof tf === 'function', 'timeoutFetch is exported')
    if (typeof tf === 'function') {
      const a = await tf(async () => new Response('{"a":1}', { status: 201, statusText: 'Created', headers: { 'content-range': '0-0/1' } }), 1000)('https://x.test/')
      ok(a.status === 201 && a.statusText === 'Created' && a.headers.get('content-range') === '0-0/1' && (await a.text()) === '{"a":1}', 'an answer passes through: status, headers and body')
      const empty = await tf(async () => new Response(null, { status: 204 }), 1000)('https://x.test/')
      ok(empty.status === 204, 'a 204 with no body')
      const ac = new AbortController()
      const p = tf((u, init) => new Promise((_, no) => init.signal.addEventListener('abort', () => no(new DOMException('aborted', 'AbortError')))), 60_000)('https://x.test/', { signal: ac.signal })
      ac.abort()
      const said = await within(p, 500)
      ok(said !== 'waiting' && said.e?.name === 'AbortError', `the caller's own signal still stops it (${said === 'waiting' ? 'waiting' : said.e?.name})`)
    }
  })
} else skip('supabase · one attempt per AppView read', esbuild ? 'supabase.js did not load' : 'esbuild is not installed')

// ---- F4-4, F4-6: the Following feed -----------------------------------------

const { runQuery } = await import('./preview/appview.mjs')
const FEED_FAKES = {
  'src/services/bskyService.js': 'export const getProfiles = async () => new Map()',
  'src/services/levelingService.js': 'export const loadLevels = async () => new Map(); export const loadLevel = async () => null',
  'src/hooks/useUserLevel.js': 'export const primeUserLevels = () => {}',
  'src/services/trackerService.js': `export const TRACKER_COLLECTIONS = { entry: '${NS}.entry' }`,
}
const FEED = await loadedWith('src/services/feedService.js', { real: ['src/services/supabase.js'], fakes: FEED_FAKES, env: AV_ENV })

// A small AppView: `tables` by name, answered through the harness's own
// PostgREST (scripts/preview/appview.mjs#runQuery); `fail` names a table
// that answers `status`; `seen` keeps each read of the feed view.
function fakeAppView(tables, { fail = {}, before = null } = {}) {
  const seen = []
  avAnswer = async (u) => {
    const url = new URL(String(u))
    const name = decodeURIComponent(url.pathname.split('/').pop())
    if (fail[name]) return json({ code: 'XX000', message: 'upstream' }, fail[name])
    before?.(name, url, seen)
    const { rows } = runQuery(tables[name] || [], url.searchParams)
    if (name === 'trackerapp_feed_entries') seen.push({ url: String(u), select: url.searchParams.get('select'), rows: rows.length })
    return json(rows)
  }
  return seen
}

if (FEED) {
  await group('feedService · a failed follow-list read is not following nobody (F4-4)', async () => {
    try {
      let heard = null
      fakeAppView({}, { fail: { trackerapp_follow_records: 503 } })
      let r = await FEED.loadFollowingFeed({ did: DID, followees: [], onError: (e) => (heard = e) })
      ok(heard != null, 'onError hears the follow list that did not come back')
      ok(r.followingCount === null && same(r.items, []), `and the count is unknown, not 0 (${show(r)})`)

      heard = null
      fakeAppView({}, { fail: { trackerapp_block_records: 500 } })
      r = await FEED.loadFollowingFeed({ did: DID, followees: [], onError: (e) => (heard = e) })
      ok(heard != null && r.followingCount === null, `a failed block read with no local follows: unknown too (${show(r.followingCount)})`)
      r = await FEED.loadFollowingFeed({ did: DID, followees: [MIRA], onError: () => {} })
      ok(r.followingCount === 1, 'with local follows the count is still theirs')

      heard = null
      fakeAppView({ trackerapp_follow_records: [] })
      r = await FEED.loadFollowingFeed({ did: DID, followees: [], onError: (e) => (heard = e) })
      ok(heard == null && r.followingCount === 0, 'a follow list that came back empty is nobody (an answer)')
      fakeAppView({ trackerapp_follow_records: [{ did: DID, subject_did: MIRA }] })
      r = await FEED.loadFollowingFeed({ did: DID, followees: [], onError: (e) => (heard = e) })
      ok(heard == null && r.followingCount === 1, 'and one that came back with Mira is one')
    } finally {
      avAnswer = null
    }
  })

  await group('feedService · Following reads whole only the rows its page shows (F4-6)', async () => {
    const pad = 'x'.repeat(1500) // a record's weight
    const row = (did, n, t) => ({
      uri: `at://${did}/${NS}.entry/${String(n).padStart(4, '0')}`,
      did,
      tracker_uri: `at://${did}/${NS}.number/run`,
      tracker_kind: 'number',
      entry_date: '2026-10-18',
      value: n,
      backfill: false,
      indexed_at: new Date(Date.UTC(2026, 9, 18, 0, 0, 0) + t * 1000).toISOString(),
      created_at: new Date(Date.UTC(2026, 9, 18, 0, 0, 0) + t * 1000).toISOString(),
      record: { note: pad },
    })
    const follow = Array.from({ length: 250 }, (_, i) => `did:plc:f${String(i).padStart(3, '0')}`)
    // Two entries each, interleaved in time, with ties on indexed_at.
    const rows = follow.flatMap((d, i) => [row(d, i * 2, Math.floor((i * 7) % 500)), row(d, i * 2 + 1, Math.floor((i * 13 + 3) % 500))])
    const byNewest = (a, b) => (a.indexed_at === b.indexed_at ? (a.uri < b.uri ? 1 : a.uri > b.uri ? -1 : 0) : a.indexed_at < b.indexed_at ? 1 : -1)
    const want = [...rows].sort(byNewest).map((r) => r.uri)
    try {
      let seen = fakeAppView({ trackerapp_feed_entries: rows })
      const page = await FEED.loadFollowingFeed({ did: DID, followees: follow, limit: 40, onError: () => ok(false, 'no read fails') })
      ok(same(page.items.map((i) => i.id), want.slice(0, 40)), 'the newest 40 of all 250 accounts, newest first, ties by uri')
      const whole = seen.filter((s) => s.select !== 'uri,indexed_at')
      const keys = seen.filter((s) => s.select === 'uri,indexed_at')
      const wholeRows = whole.reduce((n, s) => n + s.rows, 0)
      ok(wholeRows === 40, `40 rows read whole, not every part's 40 (${wholeRows} in ${whole.length} reads; was 120)`)
      ok(keys.length === Math.ceil(follow.length / FEED.FOLLOW_CHUNK), `one read of keys per part of ${FEED.FOLLOW_CHUNK} (${keys.length})`)
      ok(seen.every((s) => s.url.length < 8192), `every URL under 8 KB (longest ${Math.max(...seen.map((s) => s.url.length))})`)
      ok(page.followingCount === 250, 'the count is the list read')

      seen = fakeAppView({ trackerapp_feed_entries: rows })
      const next = page.items.length ? await FEED.loadFollowingFeed({ did: DID, followees: follow, limit: 40, before: page.items.at(-1).cursor }) : { items: [] }
      ok(same(next.items.map((i) => i.id), want.slice(40, 80)), 'page two carries on from the cursor')

      // A short list is one read, as it was.
      seen = fakeAppView({ trackerapp_feed_entries: rows })
      const few = await FEED.loadFollowingFeed({ did: DID, followees: follow.slice(0, 30), limit: 10 })
      const wantFew = rows.filter((r) => follow.slice(0, 30).includes(r.did)).sort(byNewest).slice(0, 10).map((r) => r.uri)
      ok(seen.length === 1 && seen[0].select === '*' && same(few.items.map((i) => i.id), wantFew), `30 accounts: one read of whole rows (${seen.length})`)

      // A row that leaves the feed between the two reads (deleted, its
      // tracker taken off the profile): the page fills from keys the merge
      // vouches for.
      const gone = want[4]
      const left = rows.filter((r) => r.uri !== gone)
      seen = fakeAppView({ trackerapp_feed_entries: rows }, { before: (name, url) => name === 'trackerapp_feed_entries' && url.searchParams.get('select') === '*' && rows.length !== left.length && rows.splice(0, rows.length, ...left) })
      const filled = await FEED.loadFollowingFeed({ did: DID, followees: follow, limit: 40 })
      ok(same(filled.items.map((i) => i.id), want.filter((u) => u !== gone).slice(0, 40)), 'a row gone between the reads: the page is still the newest 40 there are')
      ok(page.hasMore === true && filled.hasMore === true, `a full page says an older one may follow (${show([page.hasMore, filled.hasMore])})`)

      // …but never from past what a part that was cut off may still hold:
      // part one's accounts logged lately, part two's long ago.
      const recent = follow.slice(0, 100).map((d, i) => row(d, 9000 + i, 1000 + i))
      const old = follow.slice(100, 130).map((d, i) => row(d, 8000 + i, i))
      const both = [...recent, ...old]
      const order = [...both].sort(byNewest).map((r) => r.uri)
      const lost = order[4]
      const kept = both.filter((r) => r.uri !== lost)
      seen = fakeAppView({ trackerapp_feed_entries: both }, { before: (name, url) => name === 'trackerapp_feed_entries' && url.searchParams.get('select') === '*' && both.length !== kept.length && both.splice(0, both.length, ...kept) })
      const short = await FEED.loadFollowingFeed({ did: DID, followees: follow.slice(0, 130), limit: 40 })
      const keptOrder = order.filter((u) => u !== lost)
      const n = short.items.length
      ok(n >= 39 && same(short.items.map((i) => i.id), keptOrder.slice(0, n)), `the page is the newest there are, never a row from past the cut (${n} items${short.items.some((i) => old.some((o) => o.uri === i.id)) ? ', one of them from part two' : ''})`)
      // F4 (wave 6): a page one short because a row left between the reads
      // is not the last: the feed says so, and Show older stays.
      ok(short.hasMore === true, `a page one short after a vanished row still has more (${n} items, hasMore ${show(short.hasMore)})`)
      const after = n ? await FEED.loadFollowingFeed({ did: DID, followees: follow.slice(0, 130), limit: 40, before: short.items.at(-1).cursor }) : { items: [] }
      ok(after.items[0]?.id === keptOrder[n], 'and the next page starts where it stopped, skipping nothing')

      // The last page says so: in parts (every part sent less than asked,
      // every key taken) and in one read.
      seen = fakeAppView({ trackerapp_feed_entries: kept })
      const end = await FEED.loadFollowingFeed({ did: DID, followees: follow.slice(0, 130), limit: 400 })
      ok(end.items.length === kept.length && end.hasMore === false, `in parts, everything on one page: no older one (${end.items.length} items, hasMore ${show(end.hasMore)})`)
      seen = fakeAppView({ trackerapp_feed_entries: rows })
      const tail = await FEED.loadFollowingFeed({ did: DID, followees: follow.slice(0, 3), limit: 10 })
      ok(tail.items.length === 6 && tail.hasMore === false, `in one read, a page under the limit is the last (${tail.items.length} items, hasMore ${show(tail.hasMore)})`)
      fakeAppView({}, { fail: { trackerapp_feed_entries: 503 } })
      const failed = await FEED.loadFollowingFeed({ did: DID, followees: follow.slice(0, 3), limit: 10, onError: () => {} })
      ok(failed.hasMore === false, 'a page that failed offers no older one')
    } finally {
      avAnswer = null
    }
  })
} else skip('feedService · the Following feed', esbuild ? 'feedService.js did not load' : 'esbuild is not installed')

// ---- F4 (wave 6): useFeed takes the Following feed's own hasMore -----------

const USE_FEED = await loadedWith('src/hooks/useFeed.js', {
  fakes: {
    'src/hooks/useAuth.js': 'export const useAuth = () => ({ session: null })',
    'src/state/trackerStore.js': 'export const useTrackers = () => ({ follows: [], blocks: [] })',
    'src/state/syncStore.js': 'export const useSync = () => ({ online: true })',
    'src/services/feedService.js': 'export const loadGlobalFeed = async () => []; export const loadFollowingFeed = async () => ({ items: [], followingCount: 0, hasMore: false })',
    'src/hooks/useOwnRecords.js': "export const ownRecordsNow = () => 'known'",
  },
})
if (USE_FEED) {
  await group('useFeed · Show older follows the feed\'s word, not the page\'s length (F4)', async () => {
    const P = USE_FEED.FEED_PAGE
    const page = (n) => Array.from({ length: n }, (_, i) => ({ id: String(i) }))
    ok(USE_FEED.pageHasMore(page(P - 1), true, P) === true, 'a page one short that the Following feed says has more keeps Show older')
    ok(USE_FEED.pageHasMore(page(P), false, P) === false, 'a full page the feed says is the last has none')
    ok(USE_FEED.pageHasMore(page(P), undefined, P) === true && USE_FEED.pageHasMore(page(P - 1), undefined, P) === false, 'with no word (the Global feed), a full page')
    const src = fs.readFileSync(new URL('../src/hooks/useFeed.js', import.meta.url), 'utf8')
    ok(/hasMore: more \} = await loadFollowingFeed/.test(src) && (src.match(/pageHasMore\(page, more, pageSize\)/g) || []).length === 2, 'both the first page and Show older read it')
  })
} else skip('useFeed · Show older', esbuild ? 'useFeed.js did not load' : 'esbuild is not installed')

// ---- F4-2: the level shown --------------------------------------------------

const LV = await loadedWith('src/hooks/useLeveling.js', {
  fakes: { 'src/services/levelingService.js': 'export const loadLevel = (...a) => globalThis.__loadLevel(...a)' },
})
if (LV) {
  await group('useLeveling · an AppView answer behind your writes never lowers your level (F4-2)', async () => {
    const shown = LV.levelShown
    ok(typeof shown === 'function', 'levelShown is exported')
    if (typeof shown !== 'function') return
    const eight = cumulativeXpForLevel(8)
    const local = levelingFromXp(eight + 5) // a write just crossed into level 8
    let s = shown(local, eight - 10) // the AppView has not indexed it yet
    ok(s.level === 8 && s.xp === eight + 5 && s.source === 'local', `a read made at the write: level 8 from this device (${show({ level: s.level, xp: s.xp, source: s.source })})`)
    s = shown(local, eight + 40)
    ok(s.level === 8 && s.xp === eight + 40 && s.source === 'appview', 'a higher total (a referral this device cannot see) wins')
    s = shown(local, eight + 5)
    ok(s.xp === eight + 5 && s.source === 'appview', 'the same total: the AppView')
    s = shown(local, null)
    ok(s.xp === eight + 5 && s.source === 'local', 'no answer yet: this device')
    ok(shown(local, 'nope').source === 'local', 'a total that is not a number: this device')
    ok(same(Object.keys(shown(local, null)).sort(), ['level', 'progress', 'source', 'title', 'xp']), 'the fields it sets')

    // Every mounted useLeveling asks once per change, together.
    const share = LV.sharedLevelRead
    ok(typeof share === 'function', 'sharedLevelRead is exported')
    if (typeof share !== 'function') return
    const asked = []
    let answer = null
    globalThis.__loadLevel = (did) => {
      asked.push(did)
      return new Promise((r) => (answer = r))
    }
    const a = share(DID, 100)
    const b = share(DID, 100)
    ok(asked.length === 1, `two screens at one change: one read (${asked.length})`)
    answer({ did: DID, xp: 90 })
    ok((await a) === 90 && (await b) === 90, 'both hear its answer')
    share(DID, 100)
    ok(asked.length === 2, 'a later read asks again (only a read in flight is shared)')
    answer(null)
    share(DID, 120)
    share(MIRA, 120)
    ok(asked.length === 4, 'a new count, or another account, is its own read')
    globalThis.__loadLevel = () => Promise.reject(new Error('offline'))
    ok((await share('did:plc:x', 1)) === null, 'a read that throws is no answer')
  })
} else skip('useLeveling · the level shown', esbuild ? 'useLeveling.js did not load' : 'esbuild is not installed')

// ---- F4-8: someone's streak, cached only when it is an answer -------------

const PS = await loadedWith('src/hooks/usePeopleStreak.js', {
  fakes: {
    'src/utils/didResolver.js': `
export const getRecordFromPds = (...a) => globalThis.__pds.get(...a)
export const listRecordsFromPds = async () => ({ records: [] })
export const resolvePdsEndpoint = async (did) => ({ did, pdsEndpoint: 'https://pds.test' })`,
    'src/services/trackerService.js': `export const TRACKER_COLLECTIONS = { preferences: '${NS}.preferences', checkins: '${NS}.checkins', checkin: '${NS}.checkin' }`,
  },
})
if (PS) {
  await group('usePeopleStreak · a failed read is asked again, an answer is kept (F4-8)', async () => {
    const load = PS.loadPeopleStreak
    ok(typeof load === 'function', 'loadPeopleStreak is exported')
    if (typeof load !== 'function') return
    const fail = (status) => Object.assign(new Error(`getRecord ${status}`), { status })
    const asked = []
    let checkins = () => Promise.reject(fail(503))
    let prefs = () => Promise.resolve({ value: { showStreak: true } })
    globalThis.__pds = {
      get: (did, coll) => {
        asked.push(`${did} ${coll.split('.').pop()}`)
        return coll.endsWith('.checkins') ? checkins() : prefs()
      },
    }
    const said = await within(load('did:plc:blip'), 500)
    ok(said !== 'waiting' && said.e?.status === 503, `a 503 on their check-ins is a failed read, not no streak (${said === 'waiting' ? 'waiting' : said.e ? `rejected ${said.e.status}` : `answered ${show(said.v)}`})`)
    checkins = () => Promise.resolve({ value: { checkins: [] } })
    asked.length = 0
    const again = await within(load('did:plc:blip'), 500)
    ok(again !== 'waiting' && !again.e && asked.includes('did:plc:blip checkins'), `and the next visit asks again (${show(asked)})`)
    asked.length = 0
    await load('did:plc:blip')
    ok(asked.length === 0, 'the answer it got is kept for the session')

    checkins = () => Promise.reject(fail(400))
    ok((await load('did:plc:none')) === null, 'no check-ins record (400 RecordNotFound) is an answer: no streak')
    asked.length = 0
    ok((await load('did:plc:none')) === null && asked.length === 0, 'and is kept')
    prefs = () => Promise.reject(fail(404))
    ok((await load('did:plc:noprefs')) === null, 'no preferences record (404) is an answer: no streak')
    prefs = () => Promise.reject(fail(502))
    const p = await within(load('did:plc:prefsdown'), 500)
    ok(p !== 'waiting' && p.e?.status === 502, 'a 502 on their preferences is a failed read')
    prefs = () => Promise.resolve({ value: { showStreak: false } })
    ok((await load('did:plc:prefsdown')) === null, 'asked again, they keep it to themselves')
  })
} else skip('usePeopleStreak · the cache', esbuild ? 'usePeopleStreak.js did not load' : 'esbuild is not installed')

// ---- F4-7: a GIF goes up without its metadata blocks ------------------------

{
  const bytes = (...parts) => Uint8Array.from(parts.flatMap((p) => (typeof p === 'string' ? [...p].map((c) => c.charCodeAt(0)) : p)))
  const ascii = (b) => String.fromCharCode(...b)
  // The 43-byte GIF89a: a 2-colour table, a graphic control block, one
  // 1×1 image and the trailer.
  const HEAD = bytes('GIF89a', [1, 0, 1, 0, 0x80, 0, 0], [0, 0, 0, 255, 255, 255])
  const GCE = bytes([0x21, 0xf9, 4, 1, 0, 0, 0, 0])
  const IMAGE = bytes([0x2c, 0, 0, 0, 0, 1, 0, 1, 0, 0], [2, 2, 0x44, 1, 0])
  const END = bytes([0x3b])
  const LOOP = bytes([0x21, 0xff, 11], 'NETSCAPE2.0', [3, 1, 0, 0, 0])
  const sub = (s) => [s.length, ...[...s].map((c) => c.charCodeAt(0))]
  const COMMENT = bytes([0x21, 0xfe], sub('Shot at 51.5072N 0.1276W by Alex'), [0])
  const XMP = bytes([0x21, 0xff, 11], 'XMP DataXMP', sub('<x:xmpmeta><exif:GPSLatitude>51,30.43N</exif:GPSLatitude></x:xmpmeta>'), [0])
  const ICC = bytes([0x21, 0xff, 11], 'ICCRGBG1012', sub('Apple Display P3 Alex MacBook'), [0])
  const TEXT = bytes([0x21, 0x01, 12, 0, 0, 0, 0, 1, 0, 1, 0, 8, 8, 0, 1], sub('hidden words'), [0])
  const LOOP_STUFFED = bytes([0x21, 0xff, 11], 'NETSCAPE2.0', [3, 1, 5, 0], sub('serial 0042'), [0])
  const cat = (...p) => {
    const out = new Uint8Array(p.reduce((n, x) => n + x.length, 0))
    let i = 0
    for (const x of p) {
      out.set(x, i)
      i += x.length
    }
    return out
  }
  const plain = cat(HEAD, GCE, IMAGE, END)
  const tagged = cat(HEAD, COMMENT, LOOP, XMP, ICC, GCE, IMAGE, END, bytes('junk after the trailer'))
  group('images · a GIF keeps its frames and loses its metadata (F4-7)', () => {
    const cut = IMG.gifWithoutMetadata
    ok(typeof cut === 'function', 'gifWithoutMetadata is exported')
    if (typeof cut !== 'function') return
    ok(cut(plain) === plain, 'a GIF with nothing to cut is the same bytes')
    const clean = cut(tagged)
    ok(clean && same([...clean], [...cat(HEAD, LOOP, GCE, IMAGE, END)]), 'the comment, XMP, colour profile and bytes after the trailer are cut; the loop, timing and image kept byte for byte')
    ok(clean && !/GPS|Alex|XMP|ICC|junk/.test(ascii(clean)), 'nothing of them is left')
    ok(same([...(cut(cat(HEAD, LOOP_STUFFED, GCE, IMAGE, END)) || [])], [...cat(HEAD, bytes([0x21, 0xff, 11], 'NETSCAPE2.0', [3, 1, 5, 0, 0]), GCE, IMAGE, END)]), 'a loop block keeps its count and nothing tucked in after it')
    ok(same([...(cut(cat(HEAD, GCE, TEXT, GCE, IMAGE, END)) || [])], [...plain]), 'a plain-text block goes with the timing block that was for it')
    ok(cut(cat(HEAD, GCE, IMAGE)) === null, 'a GIF cut off before its trailer is not vouched for')
    ok(cut(cat(HEAD, bytes([0x99]), IMAGE, END)) === null, 'nor one with a block that is not a GIF block')
    ok(cut(bytes('GIF89a')) === null && cut(bytes([0x89, 0x50, 0x4e, 0x47])) === null && cut(null) === null, 'nor bytes that are not a GIF')
    ok(IMG.keepsOriginal('image/gif', null) === true && IMG.keepsOriginal('image/gif', plain) === true, 'a GIF keeps its format')
    ok(IMG.keepsOriginal('image/gif', bytes('GIF89a')) === false, 'one that does not read as a GIF is redrawn')
  })
  await group('images · prepareImage sends the cut GIF (F4-7)', async () => {
    const file = new File([tagged], 'loop.gif', { type: 'image/gif' })
    const up = await IMG.prepareImage(file)
    const sent = new Uint8Array(await up.arrayBuffer())
    ok(up.type === 'image/gif' && !/GPS|XMP|Alex/.test(ascii(sent)), `a small GIF with a comment and XMP goes up without them (${up === file ? 'the original file' : `${sent.length} bytes`})`)
    ok(same([...sent], [...cat(HEAD, LOOP, GCE, IMAGE, END)]), 'as the cut bytes')
    const tidy = new File([plain], 'dot.gif', { type: 'image/gif' })
    ok((await IMG.prepareImage(tidy)) === tidy, 'one with nothing to cut goes up as it is')
  })
}

globalThis.fetch = realFetch

/* ==========================================================================
   Import rules
   ========================================================================== */

const PURE = [
  'src/utils/challengeView.js',
  'src/utils/challenge.js',
  'src/utils/feedItem.js',
  'src/utils/levelText.js',
  'src/utils/notifications.js',
  'src/utils/shareTriggers.js',
  'src/utils/shareText.js',
  'src/utils/richtext.js',
  'src/utils/engagement.js',
  'src/utils/connection.js',
  'src/utils/onboarding.js',
  'src/utils/presetShape.js',
  'src/utils/ownRecords.js',
]
const HOOKS = [
  'useActorSearch',
  'useFeed',
  'useThread',
  'useActivityItem',
  'useUserProfile',
  'useProfiles',
  'useProfileDraft',
  'useSupportReturn',
  'useSupportInfo',
  'useRemoteRecord',
  'useChallengeRecord',
  'useLeaderboard',
  'useBskyCompose',
].map((h) => `src/hooks/${h}.js`)
// Kept modules nothing in the app imports (data-map §7.4 says why each is
// kept). The build never sees them, so bundling them here is what shows a
// broken import; they get the same import rule, not a run. Take a module off
// this list once something in src/ imports it, or delete it with its entry.
const SALVAGE = [
  'src/constants/features.js',
  'src/hooks/useEscapeClose.js',
  'src/hooks/useKeyboardInset.js',
]
// The UI layers the salvaged code never reaches: the primitives and the
// shell. This is this script's rule for the code salvaged at the swap
// (data-map §7), not an architecture rule: a new hook may import src/app.
const forbidden = (p) => p.startsWith('src/ui/') || p.startsWith('src/app/')

if (esbuild) {
  await group('import rules · the salvaged code reaches no UI layer', async () => {
    for (const rel of [...PURE, ...HOOKS, ...SALVAGE, 'src/services/reportService.js']) {
      let inputs = []
      let graph = {}
      try {
        const out = await esbuild.build({
          entryPoints: [path.join(ROOT, rel)],
          bundle: true,
          write: false,
          format: 'esm',
          platform: 'browser',
          packages: 'external',
          metafile: true,
          logLevel: 'silent',
          absWorkingDir: ROOT,
        })
        graph = out.metafile.inputs
        inputs = Object.keys(graph)
      } catch (e) {
        ok(false, `${rel} bundles: every import resolves (${String(e?.message || e).slice(0, 300)})`)
        continue
      }
      // Walk the whole graph, the kept data layer (src/state) included: the
      // swap cut the store's couplings to the legacy UI (data-map §8).
      const seen = new Set([rel])
      const queue = [rel]
      while (queue.length) {
        const at = queue.shift()
        for (const imp of graph[at]?.imports || []) {
          if (imp.external || seen.has(imp.path)) continue
          seen.add(imp.path)
          queue.push(imp.path)
        }
      }
      const bad = [...seen].filter(forbidden)
      ok(bad.length === 0, `${rel} reaches nothing in src/ui or src/app${bad.length ? ` (${bad.join(', ')})` : ''}`)
      if (PURE.includes(rel)) {
        const impure = inputs.filter((p) => !p.startsWith('src/utils/') && !p.startsWith('src/constants/'))
        ok(impure.length === 0, `${rel} is pure: only src/utils and src/constants${impure.length ? ` (${impure.join(', ')})` : ''}`)
      }
    }
  })
} else skip('import rules', 'esbuild is not installed')

/* ==========================================================================
   The hooks, rendered once against a stubbed store
   ========================================================================== */

// The writes a hook could make are counted (globalThis.__storeCalls), so a
// render can show it made none.
const STORE_STUB = `
const S = () => globalThis.__store
const called = (name, args) => (globalThis.__storeCalls ||= []).push([name, args])
export const useTrackers = () => S().state
export const likeSubject = (...a) => { called('likeSubject', a) }
export const unlikeSubject = (...a) => { called('unlikeSubject', a) }
export const postComment = async (...a) => { called('postComment', a); return null }
export const isFollowing = (did) => (S().state.follows || []).some((f) => f.value?.subject === did)
export const blockedDids = () => []
export const getTrackerState = () => S().state
export const unblockUser = async () => {}
export const markTrackerShared = () => {}
export const saveProfile = async () => {}
export const importBskyProfile = async () => ({ ok: false })
export const getBskyProfileRecord = async () => null
`
const AUTH_STUB = 'export const useAuth = () => globalThis.__auth'
const SUPABASE_STUB = 'export const supabase = null'

if (esbuild) {
  const entry = `
import * as React from 'react'
import { renderToString } from 'react-dom/server.browser'
${HOOKS.map((h) => `export * from './${path.basename(h)}'`).join('\n')}
export { toastShowing } from '../state/toastStore.js'
export { React, renderToString }
`
  let H = null
  try {
    const keep = ['src/utils', 'src/constants', 'src/hooks']
    const file = path.join(ROOT, 'src/hooks/__check_entry__.js')
    const custom = {
      'src/state/trackerStore.js': STORE_STUB,
      'src/hooks/useAuth.js': AUTH_STUB,
      'src/services/supabase.js': SUPABASE_STUB,
    }
    const customAbs = Object.fromEntries(Object.entries(custom).map(([k, v]) => [path.join(ROOT, k), v]))
    const realAbs = new Set(['src/state/toastStore.js', 'src/services/trackerService.js'].map((r) => path.join(ROOT, r)))
    const keepDirs = keep.map((d) => path.join(ROOT, d) + path.sep)
    const nm = `${path.sep}node_modules${path.sep}`
    const out = await esbuild.build({
      stdin: { contents: entry, loader: 'js', resolveDir: path.dirname(file), sourcefile: file },
      bundle: true,
      write: false,
      format: 'esm',
      platform: 'node',
      logLevel: 'silent',
      define: { 'import.meta.env': '{}', 'process.env.NODE_ENV': '"production"' },
      plugins: [
        {
          name: 'hook-stubs',
          setup(build) {
            build.onResolve({ filter: /.*/ }, async (args) => {
              if (args.pluginData?.skip || args.kind === 'entry-point') return undefined
              if (!args.path.startsWith('.') && !args.path.startsWith('/')) return undefined
              const r = await build.resolve(args.path, { resolveDir: args.resolveDir, kind: args.kind, importer: args.importer, pluginData: { skip: true } })
              if (r.errors.length) return { path: args.path, namespace: 'stub' }
              if (customAbs[r.path] != null) return { path: r.path, namespace: 'custom' }
              if (r.path.includes(nm) || realAbs.has(r.path) || keepDirs.some((d) => r.path.startsWith(d))) return { path: r.path }
              return { path: r.path, namespace: 'stub' }
            })
            build.onLoad({ filter: /.*/, namespace: 'stub' }, () => ({ contents: STUB, loader: 'js' }))
            build.onLoad({ filter: /.*/, namespace: 'custom' }, (a) => ({ contents: customAbs[a.path], loader: 'js' }))
          },
        },
      ],
    })
    H = await import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
  } catch (e) {
    ok(false, `the hooks bundle for a render (${String(e?.message || e).replace(/data:text\S+/g, '<bundle>').slice(0, 300)})`)
  }

  if (H) {
    const challenge = { uri: CH, value: { name: 'Autumn kilometres', substrate: 'number' } }
    globalThis.__store = {
      state: {
        status: 'ready',
        trackers,
        entriesByTracker,
        follows: [{ value: { subject: MIRA } }],
        blocks: [{ value: { subject: 'did:plc:blocked' } }],
        likes: [{ value: { subject: `at://${MIRA}/${NS}.entry/3kabc` } }],
        challenges: [challenge],
        profile: { value: { displayName: 'Alex R', description: 'Runs slowly.' } },
      },
    }
    globalThis.__auth = { session: { did: DID, handle: 'alex.test', displayName: 'Alex Rivera', avatar: 'https://x/me.jpg' }, oauthClient: { agent: {} }, isAuthenticated: true }

    const got = {}
    const miraItem = { actorDid: MIRA, uri: `at://${MIRA}/${NS}.entry/3kabc`, likeCount: 2, likedByMe: false }
    function Probe() {
      got.search0 = H.useActorSearch('')
      got.search1 = H.useActorSearch('@mira', { exclude: [{ did: MIRA }] })
      got.feed = H.useFeed('global')
      got.discover = H.useFeed('discover')
      got.threadMine = H.useThread(ENTRY, { actorDid: DID })
      got.threadOpen = H.useThread(miraItem.uri, miraItem)
      got.threadNobody = H.useThread(miraItem.uri, { ...miraItem, engagement: 'nobody' })
      got.threadFollowing = H.useThread(miraItem.uri, { ...miraItem, engagement: 'following' })
      got.threadFollowers = H.useThread(miraItem.uri, { ...miraItem, engagement: 'followers' })
      got.threadSpace = H.useThread(`${GROUP}/${MIRA}/${NS}.entry/e1`, miraItem)
      got.threadPersonal = H.useThread(`at://${MIRA}/space/${NS}.personal/self/${MIRA}/${NS}.entry/e2`, miraItem)
      got.threadLive = H.useThread(read.uri, { actorDid: DID, live: true })
      got.threadCold = H.useThread(miraItem.uri, null)
      got.threadNoOwner = H.useThread(miraItem.uri, { engagement: 'everyone' })
      got.activityMine = H.useActivityItem(DID, 'r2')
      got.activityUnlisted = H.useActivityItem(DID, 'r3')
      got.activityOther = H.useActivityItem(MIRA, '3kabc')
      got.activityGiven = H.useActivityItem(MIRA, '3kabc', { given: miraItem })
      got.me = H.useUserProfile(DID)
      got.them = H.useUserProfile(MIRA, { actor: { handle: 'mira.test', displayName: 'Mira' } })
      got.blocked = H.useUserProfile('did:plc:blocked')
      got.profiles = H.useProfiles([])
      got.draft = H.useProfileDraft()
      got.supportReturn = H.useSupportReturn()
      got.support = H.useSupportInfo()
      got.remoteIdle = H.useRemoteRecord(MIRA, `${NS}.number`, 'run', { enabled: false })
      got.remoteSpace = H.useRemoteRecord(MIRA, `${NS}.number`, 'run', { space: GROUP })
      got.challengeLocal = H.useChallengeRecord(CH)
      got.challengeGiven = H.useChallengeRecord(`at://${MIRA}/${NS}.challenge/c9`, { initial: { name: 'Given' } })
      got.board = H.useLeaderboard()
      got.compose = H.useBskyCompose({ kind: 'challenge', message: 'Hello', mentions: [{ did: MIRA, handle: 'mira.bsky.social' }], link: 'https://example.test/s?ref=alex', embed: { external: { uri: 'https://example.test/s', title: 'T' } } })
      got.composeEmpty = H.useBskyCompose({ kind: 'log', message: '  ' })
      got.composeNone = H.useBskyCompose(null)
      return H.React.createElement('p', null, 'ok')
    }
    let html = ''
    try {
      html = H.renderToString(H.React.createElement(Probe))
    } catch (e) {
      ok(false, `the hooks render (${String(e?.stack || e).replace(/data:text\S+/g, '<bundle>').slice(0, 500)})`)
    }
    if (html) {
      group('hooks · one render against a stubbed store', () => {
        ok(html.includes('ok'), 'every hook renders')
        for (const h of HOOKS.map((x) => path.basename(x, '.js'))) ok(typeof H[h] === 'function', `${h} is exported`)
        ok(typeof H.useImageDraft === 'function' && typeof H.blobForDraft === 'function' && typeof H.commitOnboardingProfile === 'function' && H.FEED_PAGE === 40 && H.PROFILE_FEED_PAGE === 30, 'the helpers beside them')
        ok(same(got.search0, { results: [], loading: false, settled: false, failed: false }) && got.search1.settled === false && typeof got.search0.retry === 'function', 'useActorSearch starts empty and unsettled')
        ok(got.feed.loading === true && same(got.feed.items, []) && got.feed.hasMore === false && typeof got.feed.loadMore === 'function', 'useFeed starts loading')
        ok(got.discover.loading === false, 'useFeed loads nothing for another scope')
        ok(got.threadMine.isMine && got.threadMine.allowed && got.threadMine.reason === '', 'your own entry is open to you')
        ok(got.threadOpen.allowed && got.threadOpen.liked && got.threadOpen.likeCount === 1, 'an open entry, with your local like counted')
        ok(!got.threadNobody.allowed && got.threadNobody.reason === 'Responses are turned off here.', 'a closed entry says so')
        ok(!got.threadFollowing.allowed && got.threadFollowing.reason === 'Only people the owner follows can respond here.', 'an unknown owner edge denies')
        ok(got.threadFollowers.allowed, 'followers: you follow them in the store')
        ok(!got.threadSpace.allowed && got.threadSpace.reason === 'Likes and replies aren’t available in a private group yet.', `nothing in a group takes a like or a reply, and it is called a group (E2: ${got.threadSpace.reason})`)
        ok(!got.threadPersonal.allowed && got.threadPersonal.reason === 'Likes and replies aren’t available in a private space yet.', `nor anything in someone’s private space, called a space (${got.threadPersonal.reason})`)
        ok(!got.threadLive.allowed && got.threadLive.reason === 'Still running. It files when you stop the clock.', 'a running clock takes neither')
        ok(!got.threadCold.allowed && !got.threadCold.ready && got.threadCold.reason === '', 'a cold item that has not landed opens nothing yet, and says nothing')
        ok(!got.threadNoOwner.allowed && !got.threadNoOwner.ready, 'an item without an owner takes no like or reply (no subjectDid)')
        ok(got.threadOpen.ready && got.threadMine.ready && got.threadLive.ready, 'a known item is ready')
        ok(!got.threadFollowing.ready, 'a mode that needs the owner edge waits for it')
        ok(got.activityMine.uri === ENTRY && got.activityMine.item?.rkey === 'r2' && got.activityMine.item?.mine && feedEntryText(got.activityMine.item) === '5.9 km', 'your entry comes from the store')
        ok(got.activityUnlisted.item?.rkey === 'r3', 'your unlisted entry too (it is your thread)')
        ok(got.activityOther.item === null && got.activityOther.uri === `at://${MIRA}/${NS}.entry/3kabc`, 'someone else’s waits for the cold read')
        ok(got.activityGiven.item === miraItem, 'a given row is used as it is')
        ok(got.me.isMe && got.me.handle === 'alex.test' && got.me.followingCount === 1 && same(got.me.countsKnown, { followers: false, following: true }), 'your profile: your follows count, and only that is known while the AppView is dark')
        ok(got.me.name === 'Alex R' && got.me.effective.description === 'Runs slowly.', 'your custom profile wins')
        ok(!got.them.isMe && got.them.handle === 'mira.test' && got.them.name === `${MIRA.slice(0, 18)}…` && same(got.them.feed, []), 'someone else’s, before the reads land')
        ok(got.blocked.blocked && !got.me.blocked, 'blocked')
        ok(same(got.profiles, []), 'useProfiles with nobody')
        ok(got.draft.displayName === 'Alex R' && got.draft.description === 'Runs slowly.' && got.draft.dirty === false && got.draft.avatar.url === 'https://x/me.jpg' && got.draft.banner.url === null && got.draft.hasBsky === false, 'useProfileDraft seeds from the record')
        ok(got.supportReturn === null && got.support.isSupporter === false && typeof got.support.support === 'function', 'the support hooks')
        ok(got.remoteIdle.status === 'idle' && got.remoteSpace.status === 'idle' && got.remoteIdle.record === null, 'useRemoteRecord never reads a held or in-space record')
        ok(got.challengeLocal.local && got.challengeLocal.challenge === challenge && !got.challengeLocal.missing, 'your challenge comes from the store')
        ok(got.challengeGiven.challenge?.value?.name === 'Given' && !got.challengeGiven.missing && !got.challengeGiven.local, 'a given challenge value')
        ok(same(got.board.rows, []) && got.board.loading && got.board.configured === false && got.board.hasMore === false, 'useLeaderboard starts empty, AppView not configured')
        ok(got.compose.message === 'Hello' && got.compose.used === 25 && got.compose.left === 275 && got.compose.canPost && got.compose.linkHost === 'example.test' && got.compose.external?.title === 'T', 'useBskyCompose: the draft and its budget')
        ok(!got.composeEmpty.canPost && !got.composeNone.canPost && got.composeNone.left === 300, 'nothing to post')
      })
    }

    // Signed out (no viewer: a public page, P6.19). The same store, which
    // holds your follow of Mira and your like of her entry, so only the
    // missing viewer is what shuts each gate.
    const out = {}
    function SignedOutProbe() {
      out.open = H.useThread(miraItem.uri, miraItem)
      out.everyone = H.useThread(miraItem.uri, { ...miraItem, engagement: 'everyone' })
      out.nobody = H.useThread(miraItem.uri, { ...miraItem, engagement: 'nobody' })
      out.following = H.useThread(miraItem.uri, { ...miraItem, engagement: 'following' })
      out.followers = H.useThread(miraItem.uri, { ...miraItem, engagement: 'followers' })
      out.mutuals = H.useThread(miraItem.uri, { ...miraItem, engagement: 'mutuals' })
      out.space = H.useThread(`${GROUP}/${MIRA}/${NS}.entry/e1`, miraItem)
      out.live = H.useThread(read.uri, { actorDid: MIRA, live: true })
      out.cold = H.useThread(miraItem.uri, null)
      return H.React.createElement('p', null, 'ok')
    }
    const signedIn = globalThis.__auth
    globalThis.__auth = { session: null, oauthClient: null, isAuthenticated: false }
    let outHtml = ''
    try {
      outHtml = H.renderToString(H.React.createElement(SignedOutProbe))
    } catch (e) {
      ok(false, `the signed-out render (${String(e?.stack || e).replace(/data:text\S+/g, '<bundle>').slice(0, 500)})`)
    } finally {
      globalThis.__auth = signedIn
    }
    if (outHtml) {
      await group('hooks · useThread signed out (no viewer)', async () => {
        const all = Object.entries(out)
        for (const [k, th] of all) ok(th.allowed === false && th.reason === '', `${k}: not allowed, and no sentence (${show({ allowed: th.allowed, reason: th.reason })})`)
        for (const k of ['open', 'everyone', 'nobody', 'following', 'followers', 'mutuals']) ok(out[k].ready, `${k}: ready, with no owner edge to wait for`)
        ok(!out.cold.ready, 'a cold item that has not landed is not ready')
        ok(!out.open.isMine, 'nothing is yours')
        globalThis.__storeCalls = []
        let replied = []
        for (const [, th] of all) {
          th.toggleLike()
          replied.push(await th.reply('Nice run'))
        }
        ok(replied.every((r) => r === false), 'every reply resolves false')
        ok(same(globalThis.__storeCalls, []), `toggleLike and reply make no store call (${show(globalThis.__storeCalls)})`)
        ok(![...Array(200).keys()].some((id) => H.toastShowing(id)), 'and push no toast')
      })
    }
  }
} else skip('hooks', 'esbuild is not installed')

// wave 6e L11: why an entry in a space takes no like or reply, by where it
// is (spec §7): a group this app made "a private group", an Open Social
// group "a group", your own space "your private space" (the viewer is its
// owner), someone else's "a private space".
{
  const FF = await import('../src/utils/friendsFeed.js')
  const HOSTED = `at://did:plc:club/space/${NS}.hostedGroup/self`
  const MIRA_SPACE = `at://${MIRA}/space/${NS}.personal/self`
  const entry = (space, who) => `${space}/${who}/${NS}.entry/e1`
  const said = (uri, viewer) => FF.spaceEngageWords(uri, viewer)
  await group('friendsFeed · a space’s like and reply words name the place (wave 6e L11)', () => {
    ok(said(entry(GROUP, MIRA), DID) === 'Likes and replies aren’t available in a private group yet.', `a group this app made (${said(entry(GROUP, MIRA), DID)})`)
    ok(said(entry(HOSTED, MIRA), DID) === 'Likes and replies aren’t available in a group yet.', `an Open Social group is a group (${said(entry(HOSTED, MIRA), DID)})`)
    ok(said(entry(SPACE, DID), DID) === 'Likes and replies aren’t available in your private space yet.', `your own space, you viewing (${said(entry(SPACE, DID), DID)})`)
    ok(said(entry(MIRA_SPACE, MIRA), DID) === 'Likes and replies aren’t available in a private space yet.', 'someone else’s space')
    ok(said(entry(SPACE, DID)) === 'Likes and replies aren’t available in a private space yet.', 'no viewer given: a private space, never yours')
    const card = (uri, actorDid) => ({ actorDid, lead: { uri } })
    const gate = (uri, actorDid) => FF.cardGate(card(uri, actorDid), { viewerDid: DID })
    ok(!gate(entry(SPACE, DID), DID).allowed && gate(entry(SPACE, DID), DID).reason === 'Likes and replies aren’t available in your private space yet.', `cardGate passes the viewer: your own entry (${gate(entry(SPACE, DID), DID).reason})`)
    ok(gate(entry(HOSTED, MIRA), MIRA).reason === 'Likes and replies aren’t available in a group yet.', 'and an Open Social group’s')
  })
}

console.log('')
if (failures) {
  console.error(`check-social-models: ${failures} of ${checks} checks FAILED${skipped ? ` (${skipped} groups skipped)` : ''}`)
  process.exit(1)
}
console.log(`check-social-models: ${checks} checks passed${skipped ? ` (${skipped} groups skipped)` : ''}`)
