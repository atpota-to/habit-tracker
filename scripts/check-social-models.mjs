#!/usr/bin/env node
/**
 * check-social-models — the test bench for the social and sharing models
 * salvaged out of the legacy UI before the Concept D swap deleted it
 * (data-map §7.1, §7.2).
 *
 * There is no test runner in this repo, so this is one. It covers:
 *
 *   - the pure modules: utils/challengeView, utils/challenge (template,
 *     metric, compatibleTrackers, private columns), utils/feedItem, utils/levelText,
 *     utils/notifications, utils/shareTriggers, utils/shareText (payloads),
 *     utils/richtext (budget, hostOf), utils/engagement (likeCountWithLocal),
 *     utils/connection (preview), utils/onboarding (suggestions),
 *     utils/presetShape and services/reportService#SUBJECT_LABEL;
 *     The expectations are pinned: until the swap these groups also ran
 *     the legacy copies side by side, and what they agreed on is written
 *     down here, with the spec §7 rewrites (challenge for league, no em
 *     dashes) and the named fixes;
 *   - what someone else wrote, held to what a record can say (utils/foreign,
 *     C-240), and each read that passes it;
 *   - the import rules (data-map §7): the pure modules reach only src/utils
 *     and src/constants (and services/trackerService.js, the collections'
 *     home, as a leaf with the ownRepo.js it reads through), and nothing salvaged reaches src/ui or src/app;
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
  heroReading,
  readingText,
  paceLine,
  valueFormatter,
  readingFormat,
  challengeCount,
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
  dayTrackers,
  rankDescriptor,
  challengeProgressFor,
  challengeStoppedWords,
} from '../src/utils/challenge.js'
import { deriveGoalStatus } from '../src/utils/goals.js'
import { substrateOf } from '../src/constants/kinds.js'
import {
  isTextPayload,
  isNotes,
  feedEntryText,
  whoOf,
  trackOf,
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
import { foreign, foreignFetch } from '../src/utils/foreign.js'
import { getRecordFromPds, listRecordsFromPds } from '../src/utils/didResolver.js'
import { getProfiles } from '../src/services/bskyService.js'
import { readAcrossMembers } from '../src/services/spaceService.js'
import * as U from '../src/utils/units.js'
import { graphOf } from '../src/utils/bskyGraph.js'
import { figureUnit } from '../src/utils/figures.js'
import { defaultMetrics, workoutColumns } from '../src/utils/workout.js'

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
const NS = 'app.ethogram'
const DID = 'did:plc:alex'
const MIRA = 'did:plc:mira'
const SPACE = `at:space/${DID}/${NS}.personal/self`
const GROUP = `at:space/${DID}/${NS}.group/3kgroup`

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
group('challengeView · pinned', () => {
  ok(clamp01(1.4) === 1 && clamp01(-2) === 0 && clamp01(NaN) === 0 && clamp01(0.25) === 0.25, 'clamp01')
  ok(readingText(statuses[1]) === '268 of 400 km', 'a paired reading')
  ok(readingText(statuses[7]) === '42,750 ml', 'a 0 target is not a target')
  ok(heroReading(null).big === null && readingText(null) === '', 'no status reads nothing')
  ok(readingText({ type: 'range', current: null, target: null, unit: 'km' }) === '' && readingText({ type: 'reach', current: null, target: 20, unit: 'km' }) === '', 'nothing to read is no figure, not a 0')
  ok(readingText({ type: 'reach', current: 0, target: 20, unit: 'km' }) === '0 of 20 km', 'a read 0 is a 0')
  // The pace (D-30 §6): from nothing on the first day to the target at the end of the last.
  const km = { startDate: '2026-10-01', endDate: '2026-10-31', substrate: 'number', goal: { type: 'reach', aggregation: 'sum', targetValue: 400 }, template: { name: 'Autumn km', unit: 'km', scale: 1 } }
  ok(paceLine(km, statuses[1], 'active', NOW) === 'On pace, 462 km at this rate.', `the pace line ${paceLine(km, statuses[1], 'active', NOW)}`)
  const slow = { ...statuses[1], current: 150 }
  ok(paceLine(km, slow, 'active', NOW) === 'Behind the pace, 17.9 km a day gets you there.', `behind ${paceLine(km, slow, 'active', NOW)}`)
  ok(paceLine(km, slow, 'active', NOW, { withTarget: true }) === 'Behind the pace, 17.9 km a day reaches 400 km.', `Home's card names the target ${paceLine(km, slow, 'active', NOW, { withTarget: true })}`)
  ok(paceLine(km, statuses[3], 'active', NOW) === '', 'a met goal says nothing')
  ok(paceLine(km, statuses[1], 'ended', NOW) === '' && paceLine(km, statuses[1], 'upcoming', NOW) === '', 'nothing before the start or after the end')
  ok(paceLine(km, statuses[5], 'active', NOW) === '' && paceLine(km, statuses[2], 'active', NOW) === '', 'a streak or a goal coming down has no pace')
  ok(paceLine({ ...km, goal: { type: 'reach', aggregation: 'mean', targetValue: 7 } }, statuses[1], 'active', NOW) === '', 'an average has none')
  ok(paceLine({ ...km, startDate: '2026-10-17' }, statuses[1], 'active', NOW) === '', 'too soon for a projection, on pace says nothing')
  ok(valueFormatter('time', statuses[6]) === formatDurationPadded && valueFormatter('time', statuses[5]) === formatNum, 'time formats as a duration, in the spec voice')
  ok(readingText(statuses[6], valueFormatter('time', statuses[6])) === '1h of 2h' && formatDurationPadded(3960) === '1h 06m', 'a time reading')
  ok(challengeCount(1, 0, 0) === '1 challenge', 'one challenge')
  ok(challengeCount(3, 2, 1) === '3 challenges · 2 running · 1 joined', 'the count line')
})

/* ==========================================================================
   challenge: templates, the metric, compatible trackers (D-3)
   ========================================================================== */

group('challenge · templates and the metric', () => {
  ok(same(TEMPLATE_KEYS, ['inputMethod', 'unit', 'scale', 'dimension', 'rating', 'vocabulary', 'categories', 'fields', 'rollups', 'milestones']), 'the template keys')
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
  const c = { uri: 'at://did:plc:mira/app.ethogram.challenge/c1', value: { substrate: 'time', template: { inputMethod: 'clock', scale: -3 } } }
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
  const others = ids(dayTrackers(streak, trackers))
  ok(['run', 'water', 'garden'].every((k) => others.includes(k)) && !['stretch', 'mood', 'secret'].some((k) => others.includes(k)), `any other public tracker can say which days were done (D-65) ${show(others)}`)
  ok(dayTrackers(km, trackers).length === 0, 'never for a total')
  ok(trackers.filter((t) => ['project', 'game'].includes(t.substrate)).every((t) => !others.includes(t.rkey)), 'nor a project or a game')
  const list = ch({ substrate: 'list', goal: { type: 'reach', targetValue: 30 }, template: { inputMethod: 'note' } })
  ok(same(ids(compatibleTrackers(list, trackers)), ['garden']), 'a list challenge')
  const listOwnGoal = { ...garden, value: { ...garden.value, goal: { type: 'reach', aggregation: 'mean', targetValue: 2 } } }
  ok(compatibleTrackers(list, [listOwnGoal]).length === 1, 'a list goal always sums, whatever aggregation it names')
  const vol = ch({ substrate: 'dataset', goal: { type: 'reach', basis: 'rollup', key: 'volume', aggregation: 'sum' }, template: { inputMethod: 'form' } })
  ok(compatibleTrackers(vol, [lifts]).length === 1, 'a dataset tracker with the bound rollup')
  ok(compatibleTrackers({ ...vol, value: { ...vol.value, goal: { ...vol.value.goal, key: 'tonnage' } } }, [lifts]).length === 0, 'a dataset tracker without the bound rollup')
  ok(compatibleTrackers({ ...vol, value: { ...vol.value, goal: { type: 'reach', basis: 'field', key: 'reps', aggregation: 'sum' } } }, [lifts]).length === 1, 'a bound field')
  ok(compatibleTrackers({ ...vol, value: { ...vol.value, goal: { type: 'reach', basis: 'count' } } }, [lifts]).length === 1, 'a row count')
  // A challenge inside a group's space takes trackers in that same space, then
  // those in your public repo (D-57); never one in another space.
  const inGroup = ch({ substrate: 'number', visibility: 'unlisted', goal: { type: 'reach', aggregation: 'sum' }, template: { unit: 'km', scale: 1 } }, `${GROUP}/${MIRA}/${NS}.challenge/c2`, GROUP)
  const groupRun = T('number', 'grun', { ...run.value, visibility: 'unlisted' }, { space: GROUP })
  const personalRun = T('number', 'prun', { ...run.value }, { space: SPACE })
  ok(same(ids(compatibleTrackers(inGroup, [run, groupRun, personalRun])), ['grun', run.rkey]), 'a group challenge takes its own space’s tracker, unlisted or not, then a public one')
  ok(same(ids(compatibleTrackers(inGroup, [run, groupRun], (r) => r?.space || null)), ['grun', run.rkey]), 'a caller’s spaceOf')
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

group('challenge · measured templates (D-24, D-25)', () => {
  // Pinned per block: the viewer's system decides the words.
  U.setUnitsViewer({ system: 'metric', did: DID })
  try {
    const ch = (value) => ({ uri: `at://${MIRA}/${NS}.challenge/m1`, value: { name: 'Autumn kilometres', visibility: 'public', ...value } })
    const ids = (list) => list.map((t) => t.rkey)
    const measured = (rkey, extra = {}) => T('number', rkey, { name: rkey, inputMethod: 'value', dimension: 'distance', unit: 'm', scale: 3, ...extra })
    const mrun = measured('mrun')
    const pinned = measured('yards', { unitOverride: 'yd' })
    const miles = measured('miles', { unitOverride: 'mi' })
    const kms = measured('kms', { unit: 'km', scale: 1 }) // a hand-made record: the dimension's base decides
    const lift = measured('lift', { dimension: 'mass', unit: 'g', scale: 1 })
    // Templates: the dimension with the base unit and scale, never a pin.
    const base = { inputMethod: 'value', dimension: 'distance', unit: 'm', scale: 3 }
    ok(same(templateFromTracker(mrun), base), `a measured tracker's template ${show(templateFromTracker(mrun))}`)
    ok(same(templateFromTracker(pinned), base), 'a pinned tracker’s template carries no pin')
    ok(same(templateFromTracker(T('number', 'conn', { ...mrun.value, connection: { collection: 'app.bsky.feed.post', metric: 'count' } })), { inputMethod: 'value', unit: 'm', scale: 3, connection: { collection: 'app.bsky.feed.post', metric: 'count' } }), 'a connected tracker never measures, so no dimension; what it counts is everyone’s (D-57)')
    ok(same(templateFromTracker(T('number', 'odd', { ...mrun.value, dimension: 'furlongs' })), { inputMethod: 'value', unit: 'm', scale: 3 }), 'an unknown dimension is left off')
    const pinnedCols = T('dataset', 'pc', {
      inputMethod: 'form',
      fields: [{ key: 'weight', label: 'Weight', type: 'number', dimension: 'mass', unit: 'g', scale: 1, unitOverride: 'lb' }],
      rollups: [{ key: 'vol', label: 'Volume', expr: 'weight * 2', dimension: 'mass', unit: 'g' }],
    })
    const pcTpl = templateFromTracker(pinnedCols)
    ok(same(pcTpl.fields, [{ key: 'weight', label: 'Weight', type: 'number', dimension: 'mass', unit: 'g', scale: 1 }]) && pcTpl.rollups === pinnedCols.value.rollups, `a column's pin stays the owner's ${show(pcTpl)}`)
    const fromDraft = templateFromDraft({ substrate: 'number', inputMethod: 'value' }, () => ({ inputMethod: 'value', ...U.measureFields('distance', 'yd', 'metric') }))
    ok(same(fromDraft, base), `a measured draft's template names the dimension, not the pin ${show(fromDraft)}`)
    // The metric.
    const m = metricFor({ tracker: kms })
    ok(m.dimension === 'distance' && m.unit === 'm' && m.scale === 3, `a measured tracker's metric is the base ${show(m)}`)
    ok(metricFor({ tracker: run }).dimension === undefined, 'a free-text metric has no dimension key')
    ok(metricFor({ challenge: ch({ substrate: 'number', template: base }) }).dimension === 'distance', 'a stored measured template')
    const dm = metricFor({ draft: { substrate: 'number', inputMethod: 'value', config: { dimension: 'mass', unit: 'kg', scale: 1 } } })
    ok(dm.dimension === 'mass' && dm.unit === 'g' && dm.scale === 1, `a measured draft ${show(dm)}`)
    ok(metricFor({ draft: { substrate: 'number', inputMethod: 'counter', config: { dimension: 'mass' } } }).dimension === undefined, 'a counter never measures')
    // Compatible: the same dimension, whatever unit each owner reads or pins.
    const km = ch({ substrate: 'number', goal: { type: 'reach', aggregation: 'sum', targetValue: 100000000 }, template: base })
    ok(same(ids(compatibleTrackers(km, [mrun, pinned, miles, kms, lift, run])), ['mrun', 'yards', 'miles', 'kms']), `measured fits measured, pins aside ${show(ids(compatibleTrackers(km, [mrun, pinned, miles, kms, lift, run])))}`)
    const freeKm = ch({ substrate: 'number', goal: { type: 'reach', aggregation: 'sum', targetValue: 4000 }, template: { inputMethod: 'value', unit: 'km', scale: 1 } })
    ok(same(ids(compatibleTrackers(freeKm, [mrun, kms, run])), ['run']), 'a free-text km template never takes a measured tracker')
    ok(same(ids(compatibleTrackers(km, [run])), []), 'a measured template never takes a free-text km tracker')
    // Dataset columns: two measured columns match on what they measure.
    const col = (extra) => ({ key: 'weight', label: 'Weight', type: 'number', ...extra })
    const fieldCh = ch({ substrate: 'dataset', goal: { type: 'reach', basis: 'field', key: 'weight', aggregation: 'sum' }, template: { inputMethod: 'form', fields: [col({ dimension: 'mass', unit: 'g', scale: 1 })] } })
    const dsT = (rkey, c) => T('dataset', rkey, { name: rkey, inputMethod: 'form', fields: [c] })
    const pool = [dsT('kg', col({ dimension: 'mass', unit: 'g', scale: 1 })), dsT('lbpin', col({ dimension: 'mass', unit: 'g', scale: 1, unitOverride: 'lb' })), dsT('free', col({ unit: 'g', scale: 1 })), dsT('dist', col({ dimension: 'distance', unit: 'm', scale: 3 }))]
    ok(same(ids(compatibleTrackers(fieldCh, pool)), ['kg', 'lbpin']), `a measured column: the same dimension ${show(ids(compatibleTrackers(fieldCh, pool)))}`)
    // The reading (challengeView): figures convert, the status stays the record's.
    const st = { type: 'reach', current: 14100, target: 100000, unit: 'm' }
    const f = readingFormat(km.value, st)
    ok(readingText(st, f.fmt, f) === '14.10 of 100 km', `the reading in km (${readingText(st, f.fmt, f)})`)
    ok(same(heroReading(st, f.fmt, f), { big: '14.10 of 100', unit: 'km', paired: true }), 'the hero: the target trimmed, the unit the reader’s')
    ok(valueFormatter('number', st, km.value.template)(14100) === '14.10', 'valueFormatter given the template')
    const free = { type: 'reach', current: 14.1, target: 400, unit: 'km' }
    const ff = readingFormat(freeKm.value, free)
    ok(ff.unit === undefined && ff.target === ff.fmt && readingText(free, ff.fmt, ff) === readingText(free, valueFormatter('number', free)), 'free text reads exactly as before')
    ok(readingFormat(km.value, { type: 'streak', current: 5, unit: 'days' }).unit === undefined, 'a streak never converts')
    ok(readingFormat({ ...km.value, goal: { type: 'limit', targetValue: 0 } }, { type: 'limit', current: 12, target: 0, unit: 'days' }).unit === undefined, 'nor days clean')
    // The words: each reader's own system.
    ok(rankDescriptor(km.value) === 'Most km' && rankDescriptor(freeKm.value) === 'Most km', 'Most km on metric')
    U.setUnitsViewer({ system: 'imperial' })
    ok(rankDescriptor(km.value) === 'Most mi', `Most mi on imperial (${rankDescriptor(km.value)})`)
    ok(rankDescriptor(freeKm.value) === 'Most km', 'a free-text unit is never converted')
    const fi = readingFormat(km.value, st)
    ok(readingText(st, fi.fmt, fi) === '8.76 of 62.14 mi', `the reading in miles (${readingText(st, fi.fmt, fi)})`)
    const p = challengeInvitePayload({ challenge: { uri: km.uri, value: { ...km.value, name: '100 mile November' } }, session: { did: DID, handle: 'alex.test' } })
    ok(p.message === 'I started a challenge on Ethogram: “100 mile November”. Come compete for the most mi.', `the invite is in the inviter's units, its name as written (${p.message})`)
  } finally {
    U.setUnitsViewer({ system: null, did: null })
  }
})

group('challenge · private columns (P8.3, D-26)', () => {
  // A form column's visibility is its owner's: a template never carries it,
  // a challenge can't count a private column (or a total reading one), and a
  // tracker whose counted column went private stops counting, with no figure.
  const ch = (value, uri = `at://${MIRA}/${NS}.challenge/p1`, space = null) => ({ uri, ...(space ? { space } : {}), value: { name: 'Autumn rides', startDate: '2026-10-01', endDate: '2026-10-31', visibility: 'public', ...value } })
  const ids = (list) => list.map((t) => t.rkey)
  const cols = (hr = null, cal = null) => [
    { key: 'distance', label: 'Distance', type: 'number', unit: 'km', scale: 1 },
    { key: 'hr', label: 'Heart rate', type: 'number', scale: 0, ...(hr ? { visibility: hr } : {}) },
    { key: 'cal', label: 'Calories', type: 'number', scale: 0, ...(cal ? { visibility: cal } : {}) },
  ]
  const rollups = [
    { key: 'effort', label: 'Effort', expr: 'hr * 2' },
    { key: 'burn', label: 'Burn', expr: 'cal + distance' },
  ]
  const ride = (rkey, hr = null, cal = null, extra = {}, opts) => T('dataset', rkey, { name: 'Ride', inputMethod: 'form', fields: cols(hr, cal), rollups, ...extra }, opts)
  const noVis = (fields) => Array.isArray(fields) && fields.every((f) => !('visibility' in f))

  // ---- templates
  const priv = ride('priv', 'private', 'unlisted')
  const tpl = templateFromTracker(priv)
  ok(noVis(tpl.fields) && same(tpl.fields, cols()), `templateFromTracker carries no visibility ${show(tpl.fields)}`)
  ok(priv.value.fields[1].visibility === 'private' && priv.value.fields[2].visibility === 'unlisted', 'the tracker keeps its own')
  const plain = ride('plain')
  ok(templateFromTracker(plain).fields === plain.value.fields, 'a form with no column visibility: the same columns')
  const fromDraft = templateFromDraft({ substrate: 'dataset', inputMethod: 'form' }, () => ({ inputMethod: 'form', fields: cols('private', 'unlisted'), rollups }))
  ok(noVis(fromDraft.fields) && same(fromDraft.fields, cols()), `templateFromDraft carries no visibility ${show(fromDraft.fields)}`)
  ok(noVis(buildTemplate({ tracker: priv }).fields), 'buildTemplate from a tracker carries none')
  const older = { value: { template: { inputMethod: 'form', fields: cols('private') } } }
  const kept = buildTemplate({ challenge: older })
  ok(noVis(kept.fields) && older.value.template.fields[1].visibility === 'private', 'an older stored template comes back without it (the record untouched)')
  ok(buildTemplate({ challenge: { value: { template: { inputMethod: 'form', fields: cols() } } } }).fields.length === 3, '…and one without it as it is')

  // ---- compatibleTrackers: a private bound column or total can't count; off your profile can
  const goal = (basis, key) => ({ type: 'reach', basis, ...(key ? { key } : {}), aggregation: 'sum' })
  const by = (g) => ch({ substrate: 'dataset', goal: g, template: { inputMethod: 'form', fields: cols(), rollups } })
  const pool = [ride('pub'), ride('hrPriv', 'private'), ride('hrOff', 'unlisted'), ride('calPriv', null, 'private')]
  ok(same(ids(compatibleTrackers(by(goal('field', 'hr')), pool)), ['pub', 'hrOff', 'calPriv']), `a private bound column doesn't count, an off-your-profile one does ${show(ids(compatibleTrackers(by(goal('field', 'hr')), pool)))}`)
  ok(same(ids(compatibleTrackers(by(goal('rollup', 'effort')), pool)), ['pub', 'hrOff', 'calPriv']), 'a total reading a private column is as private')
  ok(same(ids(compatibleTrackers(by(goal('rollup', 'burn')), pool)), ['pub', 'hrPriv', 'hrOff']), '…and a total reading only public ones counts')
  ok(same(ids(compatibleTrackers(by(goal('field', 'distance')), pool)), ids(pool)), 'a public column counts whatever else is private')
  ok(same(ids(compatibleTrackers(by({ type: 'reach', basis: 'count' }), pool)), ids(pool)), 'a row count reads no column')
  // A group's space: its trackers have no private column of their own.
  const inGroup = ch({ substrate: 'dataset', visibility: 'unlisted', goal: goal('field', 'hr'), template: { inputMethod: 'form', fields: cols(), rollups } }, `${GROUP}/${MIRA}/${NS}.challenge/p2`, GROUP)
  const groupRide = ride('gride', 'private', null, { visibility: 'unlisted' }, { space: GROUP })
  ok(same(ids(compatibleTrackers(inGroup, [groupRide])), ['gride']), 'a group challenge is unaffected')

  // ---- challengeProgressFor: stopped, with no figure
  const deps = { substrateOf, deriveGoalStatus }
  const row = (t, rkey, date, hr) => E(t, rkey, { date, fields: [{ key: 'distance', value: 300 }, { key: 'hr', value: hr }, { key: 'cal', value: 400 }] })
  const hrCh = by(goal('field', 'hr'))
  const stopped = challengeProgressFor(hrCh.value, pool[1], [row(pool[1], 'e1', '2026-10-05', 150), row(pool[1], 'e2', '2026-10-06', 140)], deps)
  ok(same(stopped.stopped, { code: 'private', key: 'hr', label: 'Heart rate' }), `the stopped status names the column ${show(stopped)}`)
  ok(stopped.indeterminate === true && stopped.current === null && stopped.progress === null && stopped.met === null && stopped.target === null && stopped.label === '', 'no figure, no progress, nothing met')
  ok(!JSON.stringify(stopped).includes('150') && !JSON.stringify(stopped).includes('290'), 'no private value is scored')
  ok(readingText(stopped) === '' && heroReading(stopped).big === null && paceLine(hrCh.value, stopped, 'active', NOW) === '', 'challengeView reads nothing from it')
  const eff = challengeProgressFor(by(goal('rollup', 'effort')).value, pool[1], [row(pool[1], 'e1', '2026-10-05', 150)], deps)
  ok(same(eff.stopped, { code: 'private', key: 'effort', label: 'Effort' }), 'a total reading one stops by its own name')
  const off = challengeProgressFor(hrCh.value, pool[2], [row(pool[2], 'e1', '2026-10-05', 150), row(pool[2], 'e2', '2026-10-06', 140)], deps)
  ok(!off.stopped && off.current === 290 && off.indeterminate === false, `an off-your-profile column keeps counting ${show(off)}`)
  const pubSt = challengeProgressFor(hrCh.value, pool[0], [row(pool[0], 'e1', '2026-10-05', 150)], deps)
  ok(!pubSt.stopped && pubSt.current === 150, 'a public one counts')
  ok(!challengeProgressFor(by(goal('field', 'distance')).value, pool[1], [row(pool[1], 'e1', '2026-10-05', 150)], deps).stopped, 'a public column on a tracker with a private one counts')
  const gst = challengeProgressFor(inGroup.value, groupRide, [row(groupRide, 'e1', '2026-10-05', 150)], deps)
  ok(!gst.stopped && gst.current === 150, 'a group-space tracker is scored as before')

  // ---- the words
  ok(challengeStoppedWords(stopped, 'Ride') === 'Heart rate is private now, so Ride doesn’t count here.', `the stopped words: ${challengeStoppedWords(stopped, 'Ride')}`)
  ok(challengeStoppedWords(stopped, '') === 'Heart rate is private now, so your tracker doesn’t count here.', 'without a name')
  ok(challengeStoppedWords(off, 'Ride') === '' && challengeStoppedWords(null, 'Ride') === '', 'any other status has none')
  ok(!/—/.test(challengeStoppedWords(eff, 'Ride')), 'no em dash')
})

group('challenge · workouts (P8.5, D-28)', () => {
  // A workout is a form with entryMode workout and a sport: a challenge made
  // from one clones a workout, so its template carries both (after the input
  // method, as the lexicon's #template declares them), and nothing else of
  // the owner's: no column visibility (P8.3), no pin (D-25), no metrics
  // (D-26). Nothing else's template changes, and TEMPLATE_KEYS stays as it is.
  const ch = (value, uri = `at://${MIRA}/${NS}.challenge/w1`) => ({ uri, value: { name: 'Autumn miles', startDate: '2026-10-01', endDate: '2026-10-31', visibility: 'public', ...value } })
  const ids = (list) => list.map((t) => t.rkey)
  const noVis = (fields) => Array.isArray(fields) && fields.every((f) => !('visibility' in f))
  const wk = (rkey, sport, extra = {}) => T('dataset', rkey, { name: 'Running', inputMethod: 'form', entryMode: 'workout', ...(sport ? { sport } : {}), fields: workoutColumns(sport || 'run'), metrics: defaultMetrics(sport), ...extra })
  const owned = workoutColumns('run').map((f) => (f.key === 'hr' ? { ...f, visibility: 'private' } : f.key === 'distance' ? { ...f, unitOverride: 'mi' } : f))
  const running = wk('running', 'run', { icon: '🏃', fields: owned })

  // ---- the template
  ok(same(TEMPLATE_KEYS, ['inputMethod', 'unit', 'scale', 'dimension', 'rating', 'vocabulary', 'categories', 'fields', 'rollups', 'milestones']) && !TEMPLATE_KEYS.includes('entryMode') && !TEMPLATE_KEYS.includes('sport'), 'TEMPLATE_KEYS unchanged: the mode and sport ride only on a workout')
  const tpl = templateFromTracker(running)
  ok(JSON.stringify(Object.keys(tpl)) === JSON.stringify(['inputMethod', 'entryMode', 'sport', 'fields']), `a workout's template: input, mode, sport, columns ${show(Object.keys(tpl))}`)
  ok(tpl.inputMethod === 'form' && tpl.entryMode === 'workout' && tpl.sport === 'run', 'a run workout clones a run workout')
  ok(!('metrics' in tpl) && !('visibility' in tpl) && !('icon' in tpl), 'no metrics, no visibility, no icon from templateFromTracker')
  ok(noVis(tpl.fields) && tpl.fields.every((f) => !('unitOverride' in f)) && same(tpl.fields, workoutColumns('run')), `its columns without visibility or a pin ${show(tpl.fields)}`)
  ok(running.value.fields[3].visibility === 'private' && running.value.fields[0].unitOverride === 'mi', 'the tracker keeps its own')
  const built = buildTemplate({ tracker: running })
  ok(JSON.stringify(Object.keys(built)) === JSON.stringify(['icon', 'inputMethod', 'entryMode', 'sport', 'fields']), `buildTemplate keeps the icon first ${show(Object.keys(built))}`)
  ok(templateFromTracker(wk('kayak', 'kayak')).sport === 'kayak', 'another client’s sport rides as it is')
  const noSport = templateFromTracker(wk('bare', null))
  ok(noSport.entryMode === 'workout' && !('sport' in noSport), 'a workout without a sport: the mode alone')
  const kept = { value: { template: tpl } }
  ok(buildTemplate({ challenge: kept }) === tpl, 'editing keeps a stored workout template as it is')
  const fromDraft = templateFromDraft({ substrate: 'dataset' }, () => ({ name: 'Swimming', inputMethod: 'form', entryMode: 'workout', sport: 'swim', fields: workoutColumns('swim'), metrics: defaultMetrics('swim') }))
  ok(JSON.stringify(Object.keys(fromDraft)) === JSON.stringify(['inputMethod', 'entryMode', 'sport', 'fields']) && fromDraft.sport === 'swim', `templateFromDraft of a workout ${show(fromDraft)}`)
  // Nothing else's template changes.
  const form = T('dataset', 'lift', { name: 'Lift', inputMethod: 'form', fields: [{ key: 'reps', label: 'Reps', type: 'number' }] })
  ok(same(templateFromTracker(form), { inputMethod: 'form', fields: form.value.fields }) && !('entryMode' in templateFromTracker(form)), 'a plain form: no mode, no sport')
  ok(!('entryMode' in templateFromTracker(T('dataset', 'gen', { ...form.value, entryMode: 'generic', sport: 'run' }))), 'a generic form’s mode and a stray sport never ride')
  const darts = T('game', 'darts', { name: 'Darts', inputMethod: 'scorecard', entryMode: 'cricket', format: 'versus', roundFields: [{ key: 'marks', label: 'Marks', type: 'number' }] })
  const dartsTpl = templateFromTracker(darts)
  ok(same(dartsTpl, { inputMethod: 'scorecard' }) && JSON.stringify(Object.keys(dartsTpl)) === JSON.stringify(['inputMethod']), `a cricket game's template unchanged ${show(dartsTpl)}`)

  // ---- the metric: a swim reads its distance in metres or yards
  const swim = wk('swim', 'swim', { name: 'Pool swims' })
  const ms = metricFor({ tracker: swim })
  ok(JSON.stringify(Object.keys(ms)) === JSON.stringify(['substrate', 'inputMethod', 'entryMode', 'sport', 'scale', 'unit', 'rating', 'fields', 'rollups']) && ms.entryMode === 'workout' && ms.sport === 'swim', `a workout's metric names its mode and sport ${show(Object.keys(ms))}`)
  const fromTpl = metricFor({ challenge: ch({ substrate: 'dataset', template: templateFromTracker(swim) }) })
  const fromWkDraft = metricFor({ draft: { substrate: 'dataset', inputMethod: 'form', config: { entryMode: 'workout', sport: 'swim', fields: workoutColumns('swim') } } })
  ok(fromTpl.entryMode === 'workout' && fromTpl.sport === 'swim' && fromWkDraft.entryMode === 'workout' && fromWkDraft.sport === 'swim', 'from a stored template and a draft too')
  const ride = wk('ride', 'ride', { name: 'Cycling' })
  try {
    U.setUnitsViewer({ system: 'metric' })
    ok(figureUnit(ms, { field: 'distance' }) === 'm' && figureUnit(fromTpl, { field: 'distance' }) === 'm' && figureUnit(metricFor({ tracker: ride }), { field: 'distance' }) === 'km', 'metric: a swim in m, a ride in km')
    U.setUnitsViewer({ system: 'imperial' })
    ok(figureUnit(ms, { field: 'distance' }) === 'yd' && figureUnit(fromWkDraft, { field: 'distance' }) === 'yd' && figureUnit(metricFor({ tracker: ride }), { field: 'distance' }) === 'mi', 'imperial: a swim in yd, a ride in mi')
  } finally {
    U.setUnitsViewer({ system: null, did: null })
  }
  const formMetric = metricFor({ tracker: form })
  ok(!('entryMode' in formMetric) && !('sport' in formMetric), 'a plain form’s metric has neither key')
  ok(!('entryMode' in metricFor({ tracker: darts })) && !('entryMode' in metricFor({ challenge: ch({ substrate: 'number', template: { inputMethod: 'value', entryMode: 'workout' } }) })), 'nor a game’s, nor anything that isn’t a form')

  // ---- compatibleTrackers: a workout of the template's sport, then a form's rules
  const distGoal = { type: 'reach', basis: 'field', key: 'distance', aggregation: 'sum', targetValue: 100000000 }
  const runCh = ch({ substrate: 'dataset', goal: distGoal, template: templateFromTracker(running) })
  const freeKm = T('dataset', 'freeKm', { name: 'Log', inputMethod: 'form', fields: [{ key: 'distance', label: 'Distance', type: 'number', unit: 'km', scale: 1 }] })
  const pool = [wk('mine', 'run'), ride, swim, freeKm, wk('pinned', 'run', { fields: owned.map((f) => (f.key === 'hr' ? { ...f, visibility: undefined } : f)) })]
  ok(same(ids(compatibleTrackers(runCh, pool)), ['mine', 'pinned']), `a run's challenge takes the runs carrying a measured distance: no ride, no swim, no plain form ${show(ids(compatibleTrackers(runCh, pool)))}`)
  ok(same(ids(compatibleTrackers(ch({ substrate: 'dataset', goal: { type: 'reach', basis: 'count' }, template: templateFromTracker(running) }), pool)), ['mine', 'pinned']), 'a count of runs reads no column, and counts only runs')
  ok(same(ids(compatibleTrackers(ch({ substrate: 'dataset', goal: { type: 'reach', basis: 'count' }, template: { ...templateFromTracker(running), sport: undefined } }), pool)), ['mine', 'ride', 'swim', 'pinned']), 'a workout template naming no sport takes any workout')
  ok(same(ids(compatibleTrackers(ch({ substrate: 'dataset', goal: { type: 'reach', basis: 'count' }, template: templateFromTracker(freeKm) }), pool)), ids(pool)), 'a plain form’s count takes every form, a workout too')
  ok(same(ids(compatibleTrackers(ch({ substrate: 'dataset', goal: { type: 'reach', basis: 'field', key: 'cadence', aggregation: 'sum' }, template: templateFromTracker(ride) }), pool)), ['ride']), 'a bound column the tracker lacks never counts')

  // ---- scoring: a workout's rows as a form's
  const deps = { substrateOf, deriveGoalStatus }
  const mine = pool[0]
  const rows = [E(mine, 'a', { date: '2026-10-05', fields: [{ key: 'distance', value: 10200000 }, { key: 'moving', value: 3130 }] }), E(mine, 'b', { date: '2026-10-05', fields: [{ key: 'distance', value: 5000000 }] }), E(mine, 'c', { date: '2026-09-30', fields: [{ key: 'distance', value: 8000000 }] })]
  const st = challengeProgressFor(runCh.value, mine, rows, deps)
  ok(!st.stopped && st.current === 15200 && st.target === 100000, `the window's distance summed, in metres ${show({ current: st.current, target: st.target })}`)
  ok(challengeProgressFor(runCh.value, wk('hrPriv', 'run', { fields: owned }), rows, deps).stopped === undefined, 'a private heart rate stops nothing bound to distance')
})

/* ==========================================================================
   challenge: the pace in its own nouns and units (D-30)
   ========================================================================== */

const { challengeFigure, dayIso, dayOf } = await import('../src/utils/groups.js')

group('challenge · its figures as the pace says them (groups.challengeFigure)', () => {
  const tplRun = { name: 'Running', inputMethod: 'form', entryMode: 'workout', sport: 'run', fields: workoutColumns('run') }
  const runs = challengeFigure({ substrate: 'dataset', goal: { type: 'reach', basis: 'count', targetValue: 20 }, template: tplRun })
  ok(same([runs(12), runs(1), runs(0), runs(2.6), runs(-2)], ['12 runs', '1 run', '0 runs', '3 runs', '2 runs']), `a count of runs in its sport’s nouns, whole ${show([runs(12), runs(1), runs(0), runs(2.6), runs(-2)])}`)
  ok(runs.amount(3) === 3 && runs.amount(-3) === 3, 'its amount is the count')
  ok(same([runs(15 / 14, { places: 1 }), runs(1.04, { places: 1 })], ['1.1 runs', '1 run']), `a rate keeps the place it asks for, whole when it reads whole ${show([runs(15 / 14, { places: 1 }), runs(1.04, { places: 1 })])}`)
  const rows = challengeFigure({ substrate: 'dataset', goal: { type: 'reach', basis: 'count', targetValue: 20 }, template: { name: 'Lifts', inputMethod: 'form', fields: [{ key: 'reps', label: 'Reps', type: 'number' }] } })
  ok(rows(3) === '3 rows' && rows(1) === '1 row', `a plain form counts rows ${show([rows(3), rows(1)])}`)
  const notes = challengeFigure({ substrate: 'list', goal: { type: 'reach', basis: 'count', targetValue: 20 }, template: { name: 'Notes', inputMethod: 'note' } })
  ok(notes(1) === '1 entry' && notes(3) === '3 entries', 'a journal’s count: entries, as its rule says')
  const games = challengeFigure({ substrate: 'game', goal: { type: 'reach', basis: 'count', targetValue: 20 }, template: { name: 'Chess' } })
  ok(games(1) === '1 match' && games(3) === '3 matches', 'a game’s: matches')
  const time = challengeFigure({ substrate: 'time', goal: { type: 'reach', aggregation: 'sum', targetValue: 36000 }, template: { name: 'Reading' } })
  ok(time(12000) === '3h 20m' && time(3600) === '1h' && time.amount(7200) === 2, `a time challenge: a duration, its amount in hours ${show([time(12000), time(3600), time.amount(7200)])}`)
  const moving = challengeFigure({ substrate: 'dataset', goal: { type: 'reach', basis: 'field', key: 'moving', aggregation: 'sum', targetValue: 18000 }, template: tplRun })
  ok(moving(12000) === '3h 20m' && moving.amount(5400) === 1.5, `a workout’s moving time: a duration, in hours ${show([moving(12000), moving.amount(5400)])}`)
  const distV = { substrate: 'number', goal: { type: 'reach', aggregation: 'sum', targetValue: 100000000 }, template: { name: 'Autumn km', inputMethod: 'value', unit: 'm', scale: 3, dimension: 'distance' } }
  try {
    U.setUnitsViewer({ system: 'metric', did: DID })
    const km = challengeFigure(distV)
    ok(km(42500) === '42.5 km' && km(150000) === '150 km' && km(1234.5, { places: 2 }) === '1.23 km', `a measured distance in km: one place, whole past 100, places when asked ${show([km(42500), km(150000), km(1234.5, { places: 2 })])}`)
    ok(km.amount(42500) === 42.5, 'its amount in km')
    U.setUnitsViewer({ system: 'imperial', did: DID })
    const mi = challengeFigure(distV)
    ok(mi(42500) === '26.4 mi' && mi(160934.4) === '100 mi' && Math.abs(mi.amount(42500) - 26.408) < 0.001, `in miles for an imperial reader ${show([mi(42500), mi(160934.4), mi.amount(42500)])}`)
  } finally {
    U.setUnitsViewer({ system: null, did: null })
  }
  const pages = challengeFigure({ substrate: 'number', goal: { type: 'reach', aggregation: 'sum', targetValue: 400 }, template: { name: 'Pages', unit: 'pages', scale: 0 } })
  ok(pages(12.34) === '12.3 pages' && pages(250) === '250 pages', `free text in its own unit ${show([pages(12.34), pages(250)])}`)
  const reps = challengeFigure({ substrate: 'dataset', goal: { type: 'reach', basis: 'field', key: 'reps', aggregation: 'sum', targetValue: 400 }, template: { name: 'Lifts', fields: [{ key: 'reps', label: 'Reps', type: 'number', unit: 'reps' }] } })
  ok(reps(150) === '150 reps', 'a bound column in its unit, not a count of rows')
  ok(dayOf('2026-10-31T12:00:00.000Z') === '2026-10-31' && dayOf('2026-10-31') === '2026-10-31' && dayOf(dayIso('2026-10-31')) === '2026-10-31', 'a stored day reads as its date')
})

group('challenge · the pace in its own words (challengeView.paceLine, withTarget)', () => {
  // October: today (the 18th) is day 18 of 31, with 14 days left.
  const oct = { startDate: '2026-10-01', endDate: '2026-10-31' }
  const st = (current, target) => ({ type: 'reach', direction: 'increase', current, target, met: current >= target })
  const tplRun = { name: 'Running', inputMethod: 'form', entryMode: 'workout', sport: 'run', fields: workoutColumns('run') }
  const runs = { ...oct, substrate: 'dataset', goal: { type: 'reach', basis: 'count', targetValue: 20 }, template: tplRun }
  ok(paceLine(runs, st(6, 20), 'active', NOW) === 'Behind the pace, 1 run a day gets you there.', `the page: behind, in runs ${paceLine(runs, st(6, 20), 'active', NOW)}`)
  ok(paceLine(runs, st(6, 20), 'active', NOW, { withTarget: true }) === 'Behind the pace, 1 run a day reaches 20 runs.', `Home’s card names the target in runs ${paceLine(runs, st(6, 20), 'active', NOW, { withTarget: true })}`)
  ok(paceLine(runs, st(5, 20), 'active', NOW, { withTarget: true }) === 'Behind the pace, 1.1 runs a day reaches 20 runs.', `15 runs in 14 days: 1.1 a day, never a whole 1 that falls short ${paceLine(runs, st(5, 20), 'active', NOW, { withTarget: true })}`)
  ok(paceLine(runs, st(14, 20), 'active', NOW, { withTarget: true }) === 'On pace, 24 runs at this rate.', `on pace: the projection, floored to whole runs ${paceLine(runs, st(14, 20), 'active', NOW, { withTarget: true })}`)
  const stamped = { ...runs, startDate: dayIso('2026-10-01'), endDate: dayIso('2026-10-31') }
  ok(paceLine(stamped, st(6, 20), 'active', NOW, { withTarget: true }) === paceLine(runs, st(6, 20), 'active', NOW, { withTarget: true }), 'dates stored as noon read as their days')
  const last = new Date(2026, 9, 31, 12)
  ok(paceLine(runs, st(18, 20), 'active', last, { withTarget: true }) === 'Behind the pace, 2 runs today reaches 20 runs.', `its last day: what is left today ${paceLine(runs, st(18, 20), 'active', last, { withTarget: true })}`)
  ok(paceLine(runs, st(18, 20), 'active', last) === 'Behind the pace, 2 runs today gets you there.', 'and on the page')
  const notes = { ...oct, substrate: 'list', goal: { type: 'reach', basis: 'count', targetValue: 20 }, template: { name: 'Notes', inputMethod: 'note' } }
  ok(paceLine(notes, st(6, 20), 'active', NOW, { withTarget: true }) === 'Behind the pace, 1 entry a day reaches 20 entries.', `a journal’s count in entries ${paceLine(notes, st(6, 20), 'active', NOW, { withTarget: true })}`)
  const reading = { ...oct, substrate: 'time', goal: { type: 'reach', aggregation: 'sum', targetValue: 36000 }, template: { name: 'Reading' } }
  ok(paceLine(reading, st(10800, 36000), 'active', NOW, { withTarget: true }) === 'Behind the pace, 3h 30m a week reaches 10h.', `a time challenge: by the week in hours, the target a duration ${paceLine(reading, st(10800, 36000), 'active', NOW, { withTarget: true })}`)
  ok(paceLine(reading, st(30000, 36000), 'active', NOW) === 'On pace, 14h 21m at this rate.', `on pace, a duration ${paceLine(reading, st(30000, 36000), 'active', NOW)}`)
  const movingCh = { ...oct, substrate: 'dataset', goal: { type: 'reach', basis: 'field', key: 'moving', aggregation: 'sum', targetValue: 18000 }, template: tplRun }
  ok(paceLine(movingCh, st(3600, 18000), 'active', NOW, { withTarget: true }) === 'Behind the pace, 2h a week reaches 5h.', `a workout’s moving time as a duration, by the week ${paceLine(movingCh, st(3600, 18000), 'active', NOW, { withTarget: true })}`)
  const dist = { ...oct, substrate: 'number', goal: { type: 'reach', aggregation: 'sum', targetValue: 100000000 }, template: { name: 'Autumn km', inputMethod: 'value', unit: 'm', scale: 3, dimension: 'distance' } }
  try {
    U.setUnitsViewer({ system: 'metric', did: DID })
    ok(paceLine(dist, st(20000, 100000), 'active', NOW, { withTarget: true }) === 'Behind the pace, 5.7 km a day reaches 100 km.', `a measured distance in km ${paceLine(dist, st(20000, 100000), 'active', NOW, { withTarget: true })}`)
    U.setUnitsViewer({ system: 'imperial', did: DID })
    ok(paceLine(dist, st(20000, 100000), 'active', NOW, { withTarget: true }) === 'Behind the pace, 3.6 mi a day reaches 62.1 mi.', `in miles, the target too ${paceLine(dist, st(20000, 100000), 'active', NOW, { withTarget: true })}`)
  } finally {
    U.setUnitsViewer({ system: null, did: null })
  }
  ok(paceLine(runs, st(20, 20), 'active', NOW, { withTarget: true }) === '' && paceLine(runs, st(6, 20), 'ended', NOW, { withTarget: true }) === '', 'met, or not running: nothing, with the target or without')
})

group('challenge · a tracker’s own goal counts over the challenge’s days, never from its start (challengeProgressFor)', () => {
  const deps = { substrateOf, deriveGoalStatus }
  const own = { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 100, countFrom: 'start', startDate: dayIso('2026-10-15') }
  const books = T('number', 'books', { name: 'Books', inputMethod: 'value', unit: 'books', scale: 0, goal: own })
  const rows = [E(books, 'b1', { date: '2026-10-05', value: 3 }), E(books, 'b2', { date: '2026-10-20', value: 2 }), E(books, 'b3', { date: '2026-09-20', value: 7 })]
  const oct = { startDate: '2026-10-01', endDate: '2026-10-31' }
  ok(deriveGoalStatus(books, rows).current === 2, 'its own goal counts from the 15th')
  const s = challengeProgressFor(oct, books, rows, deps)
  ok(s.current === 5 && s.target === 100, `a challenge with no goal of its own counts its whole window ${show({ current: s.current, target: s.target })}`)
  const plain = T('number', 'books2', { name: 'Books', inputMethod: 'value', unit: 'books', scale: 0, goal: { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 100 } })
  ok(challengeProgressFor(oct, plain, rows, deps).current === 5, 'the same as a goal counting everything')
  const withGoal = challengeProgressFor({ ...oct, goal: { type: 'reach', aggregation: 'sum', targetValue: 4 } }, books, rows, deps)
  ok(withGoal.current === 5 && withGoal.target === 4 && withGoal.met === true, 'the challenge’s own goal wins, as before')
  ok(books.value.goal.countFrom === 'start' && books.value.goal.startDate === own.startDate, 'the tracker’s goal is left as it was')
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
  ok(whoOf({ actorDid: DID }, DID) === 'you' && whoOf({ actorHandle: 'mira.test' }) === '@mira.test' && whoOf({ actorName: 'Mira' }) === 'Mira' && whoOf({}) === 'someone', 'whoOf')
  ok(trackOf(byId.t1) === 'Reading · Papers' && trackOf(byId.g1) === 'Garden log' && trackOf({}) === 'a tracker', 'trackOf')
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
  ok(clockFor(rowsN[0]) === '9:00\u00a0AM' && clockFor(rowsN[8]) === '', 'clockFor')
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
  ok(p.kind === 'challenge' && p.message === 'I started a challenge on Ethogram: “Autumn kilometres”. Come compete for the most km.', `the invite says challenge (${p.message})`)
  ok(same(p.mentions, [{ did: MIRA, handle: 'mira.test' }]), 'mentions without a handle are dropped')
  ok(p.embed.external.title === 'Autumn kilometres · Ethogram' && p.embed.external.description === 'Most km in October.' && p.embed.external.uri === p.link, 'the link card')
  ok(p.link === shareUrl({ kind: 'challenge', title: 'Autumn kilometres', subtitle: 'Most km in October.', handle: 'alex.test', ref: 'alex.test', to: `/profile/${MIRA}/${NS}.challenge/c1` }), 'the share link carries the referral and lands on the challenge itself')
  ok(challengeSharePath({ uri: CH }) === `/profile/${MIRA}/${NS}.challenge/c1` && challengeSharePath({ value }) === '/friends/groups' && challengeSharePath({ uri: `${GROUP}/${MIRA}/${NS}.challenge/c2` }) === '/friends/groups', 'a challenge lands on its permalink, else Groups')
  ok(challengeInvitePayload({ challenge: { uri: CH, value }, to: '/challenges' }).link.includes(encodeURIComponent('/challenges')) || challengeInvitePayload({ challenge: { uri: CH, value }, to: '/challenges' }).link.includes('to=%2Fchallenges'), 'a legacy screen can keep its own target')
  ok(!/to=%2Fchallenges|to=%2Finsights/.test(p.link), `no legacy route in a new link: ${p.link}`)
  ok(p.ogImageUrl === ogImageUrl({ kind: 'challenge', title: 'Autumn kilometres', subtitle: 'Most km in October.', handle: 'alex.test' }), 'the OG image')
  const bare = challengeInvitePayload({ challenge: { substrate: 'number', goal: { type: 'streak' } } })
  ok(bare.message.includes('“a challenge”') && bare.message.includes('the longest streak') && bare.embed.external.title === 'Challenge · Ethogram' && bare.embed.external.description === 'Join this challenge and track together in the Atmosphere.', 'a bare value, with no session')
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
  // Your likes are gone through once, however many entries ask.
  let looked = 0
  const many = Array.from({ length: 300 }, (_, i) => ({ get value() { looked++; return { subject: `${ENTRY}${i}` } } }))
  const counts = Array.from({ length: 200 }, (_, i) => likeCountWithLocal({ uri: `${ENTRY}${i * 2}`, likeCount: 0, likedByMe: false }, many).count)
  ok(counts.filter(Boolean).length === 150 && looked <= many.length, `300 likes and 200 entries: every like looked at once (${looked})`)
  ok(likeCountWithLocal({ uri: ENTRY, likeCount: 0 }, [...likes, { value: { subject: 'at://x/y/z' } }], 'at://x/y/z').liked, 'a new list of likes is looked through afresh')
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
// suggests, in order. The counts are the catalogue's since D-60, each group
// less what an earlier chooser already suggested: Fitness's ten less Steps
// (Essentials'), Health and body's ten less Sleep and Water, Mind's seven
// less Mood and Meditation, Outdoors' six less Time outside (Mind's),
// Online's seven less Songs played (Listening's), Cutting back's seven less
// No-spend day (Money's).
const selections = [
  [[], false, []],
  [[], true, ['essentials:5']],
  [['athlete'], false, ['athlete:10']],
  [['athlete', 'reader'], true, ['essentials:5', 'athlete:9', 'reader:7']],
  [['reader', 'athlete'], true, ['essentials:5', 'athlete:9', 'reader:7']],
  [['musiclover', 'cinephile', 'gamer'], false, ['cinephile:4', 'musiclover:5', 'gamer:8']],
  [
    PERSONAS.map((p) => p.id),
    true,
    [
      'essentials:5', 'athlete:9', 'health:8', 'mind:5', 'reader:7', 'cinephile:4', 'musiclover:5', 'writer:6', 'artist:7', 'musician:5', 'student:7', 'engineer:6',
      'money:5', 'home:6', 'parent:7', 'gardener:6', 'farmer:6', 'cook:7', 'taster:5', 'outdoors:5', 'pets:4', 'gamer:8', 'online:6', 'less:6',
    ],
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
  ok(g[0].presets.some((p) => p.id === 'gen-steps') && !g[1].presets.some((p) => p.id === 'gen-steps') && PERSONAS.find((p) => p.id === 'athlete').presetIds.includes('gen-steps'), 'Steps goes to the first chooser that suggests it')
  ok(same(buildGroups([], false), []) && same(buildGroups(['nobody'], false), []), 'nothing chosen, nothing suggested')
  const folders = defaultFolderIds(g)
  ok(folders instanceof Set && same([...folders], g.filter((x) => x.presets.length >= 2).map((x) => x.persona.id)), 'groups of two or more start as folders')
  const enabled = new Set(ids.filter((id) => id !== 'reader-daily' && id !== 'reader-quotes'))
  const defs = folderDefsFor(g, folders, enabled)
  ok(defs.every((d) => d.ids.length >= 2 && d.ids.every((id) => enabled.has(id))) && defs.every((d) => !('icon' in d)), 'a folder holds two or more enabled trackers, and no icon')
  ok(same(folderDefsFor(g, ['athlete'], ids).map((d) => d.name), ['Fitness']), 'arrays work as well as sets')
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

await group('foreign · what someone else wrote is held to what a record can say (C-240)', async () => {
  const held = (key, text) => foreign({ [key]: text })[key]
  // Within the limits a record comes back as it was, the same object.
  const record = {
    name: 'Läufe um 6 — früh 🏃🏽‍♀️', description: 'Two lines.\n\nAnd a third.', unit: 'km', targetValue: 5, title: 'مرحبا بالعالم',
    note: 'é'.repeat(3000), polyline: '_p~iF~ps|U'.repeat(720), allowlist: Array.from({ length: 500 }, (_, i) => `did:plc:p${i}`),
    avatar: 'https://cdn.example.com/a?x=1&y=2', goal: { type: 'reach', met: null, pinned: true },
  }
  ok(foreign(record) === record, 'a record within the limits is not touched')
  for (const v of [null, undefined, '', 0, 1.5, false]) ok(foreign(v) === v, `${show(v)} stays`)
  const long = 'lorem ipsum '.repeat(90000)
  ok(held('name', long).length === 200 && held('name', `http://${long}`).length === 200, 'a name: 200 characters')
  ok(held('note', long).length === 3000 && held('description', long).length === 3000 && held('text', long).length === 3000, 'a note, a description, a reply: 3,000')
  ok(held('expr', 'a + '.repeat(128)).length === 512 && held('handle', 'a.'.repeat(126)).length === 252, 'a total’s sum and a handle keep their own length')
  ok(held('polyline', '_p'.repeat(90000)).length === 7200 && held('uri', `at://${'a'.repeat(90000)}`).length === 3000, 'a route, an address')
  ok(held('uri', `at:space/did:web:${'a'.repeat(400)}/x/y`).length === 421, 'an address in a private space is one too')
  const allows = `space:x?${'collection=app.ethogram.number&'.repeat(12)}action=read`
  ok(foreign({ permissions: [allows] }).permissions[0] === allows, 'what a role allows comes whole: cut, it would allow more')
  ok([...held('name', `a${'\u0301'.repeat(400000)}`)].length === 9, '8 marks on a letter')
  ok(foreign({ allowlist: Array.from({ length: 10000 }, (_, i) => `did:plc:p${i}`) }).allowlist.length === 500, 'a list: 500, so an allowlist asks Bluesky 20 times at most')
  ok(foreign(Array.from({ length: 2000 }, () => ({ a: 1 }))).length === 2000, 'an answer’s rows are not a record’s list')
  let deep = 'in here'
  for (let i = 0; i < 400; i++) deep = [deep]
  let levels = 0
  for (let at = foreign({ goal: deep }).goal; Array.isArray(at); at = at[0]) levels++
  ok(levels > 0 && levels < 32, `32 levels (${levels})`)
  ok(held('name', 'Tom\n\n\n\n Vega\t ') === 'Tom Vega ' && held('vocabulary', ['One\r\nword'])[0] === 'One word', 'a name is one line')
  ok(held('note', 'Dry.\n\n\n\n\n\n\nAt last.\n\nYes.') === 'Dry.\n\n\nAt last.\n\nYes.', 'two blank lines in a row at most')
  for (const n of ['\u200B', '\u202E\u2060', ' \u3164\n', '\u2800\u2800', '   ']) ok(held('name', n) === '', 'a name with nothing to see is none')
  ok(held('name', 'Mira \u202E') === 'Mira \u202E\u202C' && held('name', '\u2067a\u202Eb') === '\u2067a\u202Eb\u202C\u2069', 'a turned direction ends with its name')
  ok(held('name', '\u2067a\u202Eb\u2069c') === '\u2067a\u202Eb\u2069c', 'one already closed is left')

  // The index keeps `unknown` for an account whose handle it can't confirm.
  for (const key of ['handle', 'actor_handle', 'participant_handle']) ok(held(key, 'unknown') === '' && held(key, 'unknown.test') === 'unknown.test', `${key}: unknown is none`)
  ok(held('name', 'unknown') === 'unknown', 'a name of it stays')

  // Every read of someone else's passes it; your own record comes whole.
  const name = 'W'.repeat(900000)
  const answers = (body) => async () => new Response(JSON.stringify(body), { status: 200, headers: { 'content-type': 'application/json; charset=utf-8' } })
  const real = globalThis.fetch
  const doc = { id: 'did:plc:x', service: [{ id: '#atproto_pds', serviceEndpoint: 'https://pds.test' }] }
  try {
    globalThis.fetch = async (url) => (String(url).includes('/xrpc/') ? answers({ uri: 'at://did:plc:x/n/r', value: { name } })() : answers(doc)())
    ok((await getRecordFromPds('did:plc:x', 'n', 'r')).value.name.length === 200, 'one record off someone’s host')
    ok((await getRecordFromPds('did:plc:x', 'n', 'r', { own: true })).value.name.length === 900000, 'your own is never cut')
    globalThis.fetch = answers({ records: [{ uri: 'at://did:plc:x/n/r', value: { name } }], cursor: 'c' })
    const page = await listRecordsFromPds('https://pds.test', 'did:plc:x', 'n')
    ok(page.records[0].value.name.length === 200 && page.cursor === 'c', 'a page of them')
    globalThis.fetch = answers([{ name, extra: 1 }])
    const res = await foreignFetch('https://appview.test/rest/v1/x')
    const rows = await res.json()
    ok(res.status === 200 && rows[0].name.length === 200 && rows[0].extra === 1, 'the AppView’s rows')
    globalThis.fetch = answers({ profiles: [{ did: 'did:plc:x', handle: 'x.test', displayName: name }] })
    ok((await getProfiles(['did:plc:x'])).get('did:plc:x').displayName.length === 200, 'Bluesky’s profiles')
  } finally {
    globalThis.fetch = real
  }
  const group = { session: { did: 'did:plc:me' }, readSpace: async () => ({ partial: false, records: ['did:plc:me', 'did:plc:x'].map((did) => ({ did, value: { name } })) }) }
  const read = await readAcrossMembers(group, 'at:space/did:plc:me/x/y', ['n'])
  ok(read.records[0].value.name.length === 900000 && read.records[1].value.name.length === 200 && read.partial === false, 'a group’s records: the others’ held, yours whole')
})

group('ownRecords · an empty list is none only once the store has read it', () => {
  ok(ownRecordsState({ status: 'ready', loadedAt: 1, settledAt: 1 }, true) === 'known', 'a load this session came back complete')
  ok(ownRecordsState({ status: 'error', settledAt: 1 }, true) === 'failed' && ownRecordsState({ status: 'error', settledAt: 1 }, false) === 'offline', 'a failed first load: failed, or offline')
  ok(ownRecordsState({ status: 'loading' }, true) === 'wait' && ownRecordsState({ status: 'idle' }, true) === 'wait', 'still loading')
  ok(ownRecordsState({ status: 'ready', loadedAt: null, settledAt: null }, true) === 'wait', 'a snapshot whose load is on its way')
  ok(ownRecordsState({ status: 'ready', loadedAt: null, settledAt: null }, false) === 'known', 'a snapshot offline with no load yet stands (offline first)')
  ok(ownRecordsState({ status: 'ready', loadedAt: null, settledAt: 5 }, true) === 'failed' && ownRecordsState({ status: 'ready', loadedAt: null, settledAt: 5 }, false) === 'offline', 'a partial load proves nothing')
  ok(ownRecordsState({ status: 'ready', loadedAt: 3, settledAt: 5 }, false) === 'known', 'a later partial load keeps a complete one')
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
        // services/trackerService.js is the collections' home (TRACKER_COLLECTIONS,
        // buildAtUri), which utils/fieldPrivacy.js (P8.3) names; it is a leaf
        // here with services/ownRepo.js, which it reads through: everything
        // the two import must itself be in src/utils or src/constants, which
        // this same filter checks.
        const leaf = (p) => p === 'src/services/trackerService.js' || p === 'src/services/ownRepo.js'
        const impure = inputs.filter((p) => !p.startsWith('src/utils/') && !p.startsWith('src/constants/') && !leaf(p))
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
export const isFollowing = (did) => S().state.graph.allFollows.has(did)
export const blockedDids = () => []
export const blueskyHas = () => false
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
    const realAbs = new Set(['src/state/toastStore.js', 'src/state/challengeDevice.js', 'src/services/trackerService.js'].map((r) => path.join(ROOT, r)))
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
    const people = { follows: [{ value: { subject: MIRA } }], blocks: [{ value: { subject: 'did:plc:blocked' } }] }
    globalThis.__store = {
      state: {
        status: 'ready',
        graph: graphOf(people),
        ...people,
        trackers,
        entriesByTracker,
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
        ok(!got.threadSpace.allowed && got.threadSpace.reason === 'Likes and replies aren’t available in a private space yet.', 'nothing in a space takes a like or a reply')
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
        ok(!got.them.isMe && got.them.handle === 'mira.test' && got.them.name === 'Mira' && same(got.them.feed, []) && Object.values(got.them.waiting).every(Boolean), 'someone else’s, before the reads land: what the opener knew, and every part waiting')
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

console.log('')
if (failures) {
  console.error(`check-social-models: ${failures} of ${checks} checks FAILED${skipped ? ` (${skipped} groups skipped)` : ''}`)
  process.exit(1)
}
console.log(`check-social-models: ${checks} checks passed${skipped ? ` (${skipped} groups skipped)` : ''}`)
