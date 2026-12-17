#!/usr/bin/env node
/**
 * ios/Tools/export-trackerkit-data.mjs: the native app's generated data and
 * test fixtures, written from the web's own JS so nothing is hand-typed
 * (docs/ios/port/05-utils-trackers.md §4.2 step 0; C-57 in
 * docs/ios/port/00-conventions.md §7).
 *
 *   node ios/Tools/export-trackerkit-data.mjs      (from the repo root, Node 22)
 *
 * Run it after changing any JS module it reads, and commit what it writes with
 * that change. It is deterministic (the same JS gives byte-identical files: a
 * pinned zone and moment for everything dated, a pinned locale, JSON in the
 * JS's own key order, a trailing newline) and idempotent (a file whose bytes
 * would not change is left alone; a stale *.json in Fixtures/ is removed).
 *
 * What it writes, and from where (paths from the repo root; P = the TrackerKit
 * package, ios/Packages/TrackerKit):
 *
 *   P/Sources/TrackerKit/Resources/emojis.json
 *       src/constants/emojis.js: EMOJI_CATEGORIES as the module holds it (9
 *       categories, in order, each { id, label, icon, emojis: [[emoji,
 *       keywords]] }) and SUGGESTED_EMOJIS. ALL_EMOJIS is derived at load.
 *   P/Sources/TrackerKit/Resources/onboarding-presets.json
 *       src/constants/onboardingPresets.js: { order, presets (PRESETS: id →
 *       preset, colour baked in), personas (PERSONAS), essentials
 *       (ESSENTIALS), searchOrder (SEARCH_PRESETS' ids) }. The presetFields
 *       outputs are not in it: they are the test fixture below.
 *   P/Tests/TrackerKitTests/Fixtures/models-fixture.json
 *       scripts/check-tracker-models.mjs' fixture (F-models), through the
 *       verbatim copy in ios/Tools/models-fixture.mjs (checked against the
 *       script on every run), Europe/London.
 *   P/Tests/TrackerKitTests/Fixtures/preset-fields-london-2026-10-18T2020.json
 *       src/utils/trackerDraft.js#presetFields for every preset, metric and
 *       imperial, at 2026-10-18 20:20 Europe/London (05 §2.33.4), with each
 *       preset's shape (presetShape.js) and glyph (trackerGlyph.js);
 *       milestone ids (random editor-row ids) stripped.
 *   P/Tests/TrackerKitTests/Fixtures/preview-utc-2026-10-18T2020.json
 *       scripts/preview/fixture.mjs#buildFixture(undefined, new
 *       Date('2026-10-18T20:20:00'), opts) under TZ=UTC with the global Date
 *       pinned to that moment, as check-trackers.mjs builds it (F-preview-utc).
 *   P/Tests/TrackerKitTests/Fixtures/preview-london-<built>.json
 *       buildFixture(PREVIEW_DID, new Date(<built>), opts) under
 *       Europe/London: check-home's stateOf moments and variants, check-you's
 *       (F-preview-london), and the artboard fixture of 06 §5.0 and 02 §5.21.
 *   P/Tests/TrackerKitTests/Fixtures/preview-space-london-2026-10-18T2020.json
 *       scripts/preview/fixture.mjs#buildSpaceFixture(PREVIEW_DID,
 *       ARTBOARD_NOW, opts), Europe/London (06 §5.0, check-spaces).
 *   P/Tests/TrackerKitTests/Fixtures/landing-weeks-london.json
 *       src/utils/landingSample.js#buildLandingWeek(landingMoment(visit)) at
 *       check-welcome.mjs' four MOMENTS, Europe/London: the expected output
 *       of LandingSample's port, not an input.
 *   P/Tests/TrackerKitTests/Fixtures/README.md
 *       the list of fixtures above, naming this generator.
 *   ios/Tracker/Resources/Preview/fixture-snapshot.json
 *       buildFixture(PREVIEW_DID, new Date(ARTBOARD_NOW)).snapshot under
 *       Europe/London: exactly the store snapshot (the JS persist() keys), for
 *       the app's DEBUG previews (00 §3.15).
 *
 * The preview and check-script fixtures keep only what the Swift tests read
 * of a buildFixture() result: did, handle, displayName, now, variant,
 * snapshot, storage and device (not `records`, the fake PDS repo, which
 * repeats the snapshot as repo rows, nor `trackerNames`). Each variant also
 * records the `opts` it was built with.
 *
 * How: the parent process starts this file again once per zone (`--part
 * london`, `--part utc`), with TZ and the locale set in the environment, as the
 * benches pin them; each part returns its files' text on stdout and the parent
 * writes them. Every module it imports is pure (no React, no browser API), so
 * it needs no `npm install`.
 */

import { spawnSync } from 'node:child_process'
import { existsSync, mkdirSync, readdirSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { dirname, join, relative, resolve } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const SELF = fileURLToPath(import.meta.url)
const ROOT = resolve(dirname(SELF), '../..')
const PKG = 'ios/Packages/TrackerKit'
const RESOURCES = `${PKG}/Sources/TrackerKit/Resources`
const FIXTURES = `${PKG}/Tests/TrackerKitTests/Fixtures`
const APP_PREVIEW = 'ios/Tracker/Resources/Preview'
const GENERATOR = 'ios/Tools/export-trackerkit-data.mjs'

// The zones the parts run in, and the locale every part pins (no output
// depends on it today; pinned so none ever drifts with the machine).
const PARTS = {
  london: { TZ: 'Europe/London' },
  utc: { TZ: 'UTC' },
}
const LOCALE_ENV = { LC_ALL: 'en_US.UTF-8', LANG: 'en_US.UTF-8' }

const mod = (path) => import(pathToFileURL(join(ROOT, path)).href)

// ---------------------------------------------------------------- JSON text

// The JSON every file is written as: an object or array whose one-line form is
// short stays on one line; otherwise an object puts each key on its own line
// and an array each element (one line when it fits ROW, expanded the same way
// when it doesn't), indented by two spaces. Keys keep the JS insertion order,
// so the same JS gives the same bytes. Ends with a newline.
const LINE = 100
const ROW = 4000

function jsonText(value) {
  return `${layout(JSON.parse(JSON.stringify(value)), '')}\n`
}

function layout(value, indent) {
  const flat = JSON.stringify(value)
  if (value === null || typeof value !== 'object' || flat.length <= LINE) return flat
  const inner = `${indent}  `
  if (Array.isArray(value)) {
    const items = value.map((v) => {
      const one = JSON.stringify(v)
      return inner + (one.length <= ROW ? one : layout(v, inner))
    })
    return `[\n${items.join(',\n')}\n${indent}]`
  }
  const items = Object.entries(value).map(([k, v]) => `${inner}${JSON.stringify(k)}: ${layout(v, inner)}`)
  return `{\n${items.join(',\n')}\n${indent}}`
}

// ---------------------------------------------------------------- the parts

// What the Swift tests read of a buildFixture() result (see the header).
function fixtureSlice(f, opts) {
  return {
    opts,
    did: f.did,
    handle: f.handle,
    displayName: f.displayName,
    now: f.now,
    variant: f.variant,
    snapshot: f.snapshot,
    storage: f.storage,
    device: f.device,
  }
}

// Europe/London: the resources, the models fixture, the preset fields, the
// London preview fixtures, the space fixture, the landing weeks, the app's
// preview snapshot.
async function londonPart() {
  const out = {}

  // ---- Resources/emojis.json
  const E = await mod('src/constants/emojis.js')
  out[`${RESOURCES}/emojis.json`] = {
    generator: GENERATOR,
    source: 'src/constants/emojis.js',
    categories: E.EMOJI_CATEGORIES,
    suggested: E.SUGGESTED_EMOJIS,
  }

  // ---- Resources/onboarding-presets.json
  const P = await mod('src/constants/onboardingPresets.js')
  out[`${RESOURCES}/onboarding-presets.json`] = {
    generator: GENERATOR,
    source: 'src/constants/onboardingPresets.js',
    order: Object.keys(P.PRESETS),
    presets: P.PRESETS,
    personas: P.PERSONAS,
    essentials: P.ESSENTIALS,
    searchOrder: P.SEARCH_PRESETS.map((p) => p.id),
  }

  // ---- Fixtures/models-fixture.json (F-models)
  const block = modelsFixtureBlock()
  const M = await mod('ios/Tools/models-fixture.mjs')
  out[`${FIXTURES}/models-fixture.json`] = {
    generator: GENERATOR,
    source: `scripts/check-tracker-models.mjs lines ${block.from}–${block.to} (copied verbatim to ios/Tools/models-fixture.mjs)`,
    zone: 'Europe/London',
    now: M.NOW.toISOString(),
    nowLocal: '2026-09-19T14:32',
    trackers: M.trackers,
    entriesByTracker: M.entriesByTracker,
    runningTimer: M.runningTimer,
    week: M.WEEK,
  }

  // ---- Fixtures/preset-fields-london-2026-10-18T2020.json (05 §2.33.4)
  const D = await mod('src/utils/trackerDraft.js')
  const S = await mod('src/utils/presetShape.js')
  const G = await mod('src/utils/trackerGlyph.js')
  const presetNow = new Date(2026, 9, 18, 20, 20)
  const fieldsOf = (p, system) => {
    const fields = D.presetFields(p, { now: presetNow, system })
    if (Array.isArray(fields?.milestones)) fields.milestones = fields.milestones.map(({ id, ...m }) => m)
    return fields
  }
  const presetFields = {}
  for (const p of Object.values(P.PRESETS)) {
    const metric = fieldsOf(p, 'metric')
    const imperial = fieldsOf(p, 'imperial')
    // The ids stripped, nothing else may differ from one call to the next.
    if (JSON.stringify(metric) !== JSON.stringify(fieldsOf(p, 'metric'))) throw new Error(`presetFields(${p.id}) is not deterministic beyond its milestone ids`)
    presetFields[p.id] = {
      substrate: p.substrate,
      shape: S.shapeOf(p),
      glyph: G.glyphNameFor({ substrate: p.substrate, value: metric }),
      metric,
      imperial,
    }
  }
  out[`${FIXTURES}/preset-fields-london-2026-10-18T2020.json`] = {
    generator: GENERATOR,
    source: 'src/utils/trackerDraft.js#presetFields(preset, { now, system }); src/utils/presetShape.js#shapeOf; src/utils/trackerGlyph.js#glyphNameFor({ substrate, value: metric })',
    zone: 'Europe/London',
    now: presetNow.toISOString(),
    nowLocal: '2026-10-18T20:20',
    stripped: ['milestones[].id'],
    order: Object.keys(presetFields),
    presets: presetFields,
  }

  // ---- Fixtures/preview-london-<built>.json (F-preview-london and friends)
  const F = await mod('scripts/preview/fixture.mjs')
  const deviceKeys = {
    settings: F.CHECKIN_DEVICE_KEYS.settings(F.PREVIEW_DID),
    later: F.CHECKIN_DEVICE_KEYS.later(F.PREVIEW_DID),
    shortcuts: F.CHECKIN_DEVICE_KEYS.shortcuts,
  }
  // [built (local wall clock), [[key, opts, read by], ...]]
  const LONDON = [
    [
      '2026-10-18T20:20',
      [
        ['artboard', { variant: 'artboard' }, 'check-home (stateOf), check-you, check-groups; 02 §5.21, 06 §5.0'],
        ['count', { variant: 'count' }, 'check-home (stateOf)'],
        ['evening:2', { variant: 'evening:2' }, 'check-home (stateOf)'],
        ['no-checkins', { variant: 'no-checkins' }, 'check-home (stateOf)'],
        ['random-due', { variant: 'random-due' }, 'check-home (stateOf)'],
        ['dashboards', { variant: 'dashboards' }, 'check-sharing; 06 §5.0'],
        ['metrics,private-fields', { variant: 'metrics,private-fields' }, 'check-you'],
        ['workouts', { variant: 'workouts' }, 'check-you'],
        ['areas', { variant: 'areas', spacesMode: 'on' }, 'check-you'],
      ],
    ],
    ['2026-10-18T20:40', [['evening:2', { variant: 'evening:2' }, 'check-home (stateOf)'], ['evening:3', { variant: 'evening:3' }, 'check-home (stateOf)']]],
    ['2026-10-18T21:14', [['evening:done', { variant: 'evening:done' }, 'check-home (stateOf)']]],
    ['2026-10-18T09:00', [['random-due', { variant: 'random-due' }, 'check-home (stateOf)']]],
    ['2026-10-18T14:00', [['artboard', { variant: 'artboard' }, 'check-home (stateOf)']]],
  ]
  for (const [built, rows] of LONDON) {
    const at = new Date(built)
    const variants = {}
    const readBy = {}
    for (const [key, opts, by] of rows) {
      variants[key] = fixtureSlice(F.buildFixture(F.PREVIEW_DID, at, opts), opts)
      readBy[key] = by
    }
    out[`${FIXTURES}/preview-london-${stamp(built)}.json`] = {
      generator: GENERATOR,
      source: `scripts/preview/fixture.mjs#buildFixture(PREVIEW_DID, new Date('${built}'), opts)`,
      zone: 'Europe/London',
      built,
      builtAt: at.toISOString(),
      deviceKeys,
      readBy,
      variants,
    }
  }

  // ---- Fixtures/preview-space-london-2026-10-18T2020.json
  const artboardAt = new Date(F.ARTBOARD_NOW)
  out[`${FIXTURES}/preview-space-london-${stamp(F.ARTBOARD_NOW)}.json`] = {
    generator: GENERATOR,
    source: `scripts/preview/fixture.mjs#buildSpaceFixture(PREVIEW_DID, new Date(ARTBOARD_NOW = '${F.ARTBOARD_NOW}'), opts)`,
    zone: 'Europe/London',
    built: F.ARTBOARD_NOW,
    builtAt: artboardAt.toISOString(),
    variants: {
      default: { opts: {}, ...F.buildSpaceFixture(F.PREVIEW_DID, artboardAt, {}) },
      measured: { opts: { variant: 'measured' }, ...F.buildSpaceFixture(F.PREVIEW_DID, artboardAt, { variant: 'measured' }) },
    },
  }

  // ---- Fixtures/landing-weeks-london.json (check-welcome's MOMENTS)
  const L = await mod('src/utils/landingSample.js')
  const MOMENTS = [
    ['Sun 20:20', '2026-10-18T20:20'],
    ['Mon 06:30', '2026-10-19T06:30'],
    ['Wed 13:00', '2026-10-21T13:00'],
    ['Sat 23:59', '2026-10-24T23:59'],
  ]
  const visits = []
  const weeks = {}
  for (const [label, local] of MOMENTS) {
    const moment = L.landingMoment(new Date(local))
    const key = moment.toISOString()
    visits.push({ label, visit: local, visitAt: new Date(local).toISOString(), moment: key })
    if (!weeks[key]) weeks[key] = L.buildLandingWeek(moment)
  }
  out[`${FIXTURES}/landing-weeks-london.json`] = {
    generator: GENERATOR,
    source: 'src/utils/landingSample.js#buildLandingWeek(landingMoment(new Date(visit))), at scripts/check-welcome.mjs MOMENTS',
    zone: 'Europe/London',
    visits,
    weeks,
  }

  // ---- ios/Tracker/Resources/Preview/fixture-snapshot.json (exactly the snapshot)
  out[`${APP_PREVIEW}/fixture-snapshot.json`] = F.buildFixture(F.PREVIEW_DID, artboardAt).snapshot

  return out
}

// UTC, the global Date pinned to 2026-10-18T20:20:00Z: check-trackers' fixture.
async function utcPart() {
  const NOW_ISO = '2026-10-18T20:20:00'
  {
    const Real = Date
    const fixed = new Real(NOW_ISO).getTime()
    class Pinned extends Real {
      constructor(...a) {
        super(...(a.length ? a : [fixed]))
      }
      static now() {
        return fixed
      }
    }
    globalThis.Date = Pinned
  }
  const F = await mod('scripts/preview/fixture.mjs')
  const now = new Date(NOW_ISO)
  const rows = [
    ['default', {}],
    ['connected', { variant: 'connected' }],
    ['journal', { variant: 'journal' }],
    ['measured', { variant: 'measured' }],
    ['metrics', { variant: 'metrics' }],
    ['metrics,measured', { variant: 'metrics,measured' }],
  ]
  const variants = {}
  for (const [key, opts] of rows) variants[key] = fixtureSlice(F.buildFixture(undefined, now, opts), opts)
  return {
    [`${FIXTURES}/preview-utc-${stamp(NOW_ISO)}.json`]: {
      generator: GENERATOR,
      source: `scripts/preview/fixture.mjs#buildFixture(undefined, new Date('${NOW_ISO}'), opts), the global Date pinned (scripts/check-trackers.mjs)`,
      zone: 'UTC',
      built: NOW_ISO,
      builtAt: now.toISOString(),
      readBy: 'check-trackers',
      variants,
    },
  }
}

// '2026-10-18T20:20' or '2026-10-18T20:20:00' → '2026-10-18T2020'
function stamp(local) {
  const [date, time] = local.split('T')
  return `${date}T${time.slice(0, 5).replace(':', '')}`
}

// The verbatim block of check-tracker-models, found by its first and last
// lines, compared with the copy between the markers in models-fixture.mjs.
function modelsFixtureBlock() {
  const script = readFileSync(join(ROOT, 'scripts/check-tracker-models.mjs'), 'utf8').split('\n')
  const first = script.findIndex((l) => l.startsWith('const NOW = new Date('))
  const last = script.findIndex((l, i) => i > first && l.startsWith('const eOf = '))
  if (first < 0 || last < 0) throw new Error('scripts/check-tracker-models.mjs: its fixture block (const NOW … const eOf) was not found; re-copy it into ios/Tools/models-fixture.mjs')
  const copy = readFileSync(join(ROOT, 'ios/Tools/models-fixture.mjs'), 'utf8').split('\n')
  const begin = copy.findIndex((l) => l.startsWith('// ---- BEGIN verbatim'))
  const end = copy.findIndex((l) => l.startsWith('// ---- END verbatim'))
  const want = script.slice(first, last + 1).join('\n')
  const have = copy.slice(begin + 1, end).join('\n')
  if (begin < 0 || end < 0 || want !== have) {
    throw new Error(`ios/Tools/models-fixture.mjs is no longer a verbatim copy of scripts/check-tracker-models.mjs lines ${first + 1}–${last + 1}: re-copy the block and its line range`)
  }
  return { from: first + 1, to: last + 1 }
}

// ---------------------------------------------------------------- the README

const FIXTURE_NOTES = {
  'models-fixture.json': 'F-models: scripts/check-tracker-models.mjs\' module-local fixture (NOW = 2026-09-19 14:32 Europe/London; the 16 trackers, entriesByTracker, runningTimer, WEEK), through the verbatim copy ios/Tools/models-fixture.mjs.',
  'preset-fields-london-2026-10-18T2020.json': 'src/utils/trackerDraft.js#presetFields for every preset, metric and imperial, at 2026-10-18 20:20 Europe/London (05 §2.33.4), with shapeOf and glyphNameFor; milestone ids stripped.',
  'preview-utc-2026-10-18T2020.json': 'F-preview-utc: scripts/preview/fixture.mjs#buildFixture at 2026-10-18 20:20 UTC, the global Date pinned (check-trackers), variants default, connected, journal, measured, metrics, metrics+measured.',
  'preview-london-2026-10-18T2020.json': 'F-preview-london: buildFixture(PREVIEW_DID, 2026-10-18 20:20 Europe/London) for check-home\'s stateOf (artboard, count, evening:2, no-checkins, random-due), check-you (artboard, metrics+private-fields, workouts, areas with spaces on), check-sharing and 06 §5.0 (dashboards).',
  'preview-london-2026-10-18T2040.json': 'buildFixture at 2026-10-18 20:40 Europe/London: evening:2, evening:3 (check-home).',
  'preview-london-2026-10-18T2114.json': 'buildFixture at 2026-10-18 21:14 Europe/London: evening:done (check-home).',
  'preview-london-2026-10-18T0900.json': 'buildFixture at 2026-10-18 09:00 Europe/London: random-due (check-home).',
  'preview-london-2026-10-18T1400.json': 'buildFixture at 2026-10-18 14:00 Europe/London: artboard (check-home).',
  'preview-space-london-2026-10-18T2020.json': 'scripts/preview/fixture.mjs#buildSpaceFixture(PREVIEW_DID, ARTBOARD_NOW) Europe/London, default and measured (06 §5.0, check-spaces).',
  'landing-weeks-london.json': 'src/utils/landingSample.js#buildLandingWeek(landingMoment(visit)) at check-welcome\'s MOMENTS, Europe/London: the expected output of LandingSample\'s port (an oracle, not an input).',
}

function fixturesReadme(names) {
  const lines = [
    '# TrackerKitTests fixtures',
    '',
    'Generated by `ios/Tools/export-trackerkit-data.mjs` from the web\'s JS (05 §4.2',
    'step 0; C-57). Never edit these files by hand: change the JS, run',
    '',
    '```',
    'node ios/Tools/export-trackerkit-data.mjs',
    '```',
    '',
    'from the repo root (Node 22), and commit what it writes. This README is',
    'written by the same tool.',
    '',
    'Each `preview-*` file holds, per variant, what the Swift tests read of a',
    '`buildFixture()` result: `opts`, `did`, `handle`, `displayName`, `now`,',
    '`variant`, `snapshot` (the store snapshot, the JS `persist()` keys),',
    '`storage` (the device keys the harness seeds) and `device` (the same,',
    'parsed). Dated values are ISO strings; local moments are named with their',
    'zone in the file.',
    '',
    '| File | Contents |',
    '|---|---|',
    ...names.map((n) => `| \`${n}\` | ${FIXTURE_NOTES[n] || ''} |`),
    '',
  ]
  return lines.join('\n')
}

// ---------------------------------------------------------------- run

async function child(part) {
  const files = part === 'london' ? await londonPart() : part === 'utc' ? await utcPart() : null
  if (!files) throw new Error(`unknown part ${part}`)
  const texts = Object.fromEntries(Object.entries(files).map(([path, value]) => [path, jsonText(value)]))
  process.stdout.write(JSON.stringify(texts))
}

function parent() {
  const files = {}
  for (const [part, env] of Object.entries(PARTS)) {
    const r = spawnSync(process.execPath, [SELF, '--part', part], {
      cwd: ROOT,
      env: { ...process.env, ...LOCALE_ENV, ...env },
      encoding: 'utf8',
      maxBuffer: 512 * 1024 * 1024,
    })
    if (r.status !== 0) {
      process.stderr.write(r.stderr || '')
      throw new Error(`the ${part} part failed (exit ${r.status})`)
    }
    Object.assign(files, JSON.parse(r.stdout))
  }

  const fixtureNames = Object.keys(files)
    .filter((p) => p.startsWith(`${FIXTURES}/`))
    .map((p) => p.slice(FIXTURES.length + 1))
    .sort()
  for (const n of fixtureNames) if (!FIXTURE_NOTES[n]) throw new Error(`Fixtures/${n} has no line in FIXTURE_NOTES`)
  files[`${FIXTURES}/README.md`] = fixturesReadme(fixtureNames)

  let wrote = 0
  for (const [path, text] of Object.entries(files)) {
    const abs = join(ROOT, path)
    if (existsSync(abs) && readFileSync(abs, 'utf8') === text) {
      console.log(`  unchanged  ${path}`)
      continue
    }
    mkdirSync(dirname(abs), { recursive: true })
    writeFileSync(abs, text)
    wrote++
    console.log(`  wrote      ${path} (${Buffer.byteLength(text)} bytes)`)
  }
  // A fixture this tool no longer writes is stale.
  const dir = join(ROOT, FIXTURES)
  for (const name of readdirSync(dir)) {
    const path = `${FIXTURES}/${name}`
    if (name.endsWith('.json') && !files[path]) {
      rmSync(join(dir, name))
      console.log(`  removed    ${relative(ROOT, join(dir, name))}`)
    }
  }
  console.log(`export-trackerkit-data: ${Object.keys(files).length} files, ${wrote} written`)
}

if (process.argv[2] === '--part') await child(process.argv[3])
else parent()
