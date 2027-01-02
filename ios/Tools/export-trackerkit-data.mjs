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
 *   P/Sources/TrackerKit/Resources/tracker-words.json  (D-77: constants/trackerWords.js and emojiColours.js)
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
 *   P/Tests/TrackerKitTests/Fixtures/ideas.json
 *       D-60: what a goal for the year comes to (src/utils/yearGoal.js), the
 *       yearly presets' built goals on four days, each idea's note
 *       (presetNotes.js), first run's chips and groups (firstRunIdeas.js),
 *       New tracker's idea lines and each kind's ideas (trackerForm.js), the
 *       area templates and what each ticks (areas.js). Europe/London, en-US.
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
 *   P/Tests/TrackerKitTests/Fixtures/landing-play-london.json
 *       src/utils/landingPlay.js (web P7.6) over landingModel at the same
 *       MOMENTS: the board as it opens and after each press of a script,
 *       with what was said. The expected output of LandingPlayRules.
 *   P/Tests/TrackerKitTests/Fixtures/landing-features.json
 *       src/utils/landingFeatures.js (web P7.7) and DataLevels.jsx's three
 *       words: what the landing says under its board.
 *   P/Tests/TrackerKitTests/Fixtures/splash.json
 *       src/ui/brandMark.js and src/ui/splash.css (web P7.8): the mark's
 *       drawing and how it moves while the app loads.
 *   P/Tests/TrackerKitTests/Fixtures/limits.json
 *       src/utils/limits.js (D-43): what the app lets you use without
 *       supporting it, as rules and as words.
 *   P/Tests/TrackerKitTests/Fixtures/terms.json
 *       src/utils/terms.js (D-40) and the two email sheets' words in
 *       src/utils/youSettings.js (D-41), with constants/legal.js's version and
 *       date, which the app carries a copy of.
 *   P/Tests/TrackerKitTests/Fixtures/trackers-grouping.json
 *       src/utils/boardGroups.js (D-53): how Trackers is grouped until you
 *       choose, what an address's `group` asks for, and the select's words.
 *   P/Tests/TrackerKitTests/Fixtures/add-sheet.json
 *       src/utils/addSheet.js (D-76): the sheet behind the tab bar's plus:
 *       what a press on each kind of tracker does, the tiles' order, the
 *       words, what Undo writes. UTC, the global Date pinned, en-US.
 *   P/Tests/TrackerKitTests/Fixtures/moderator.json
 *       src/utils/moderator.js (D-66): what a moderator may do to what, the
 *       words of every control, and the queue as the Moderation page lists it.
 *   P/Tests/TrackerKitTests/Fixtures/README.md
 *       the list of fixtures above, naming this generator.
 *   ios/Tracker/Resources/Preview/fixture-snapshot.json
 *       buildFixture(PREVIEW_DID, new Date(ARTBOARD_NOW)).snapshot under
 *       Europe/London: exactly the store snapshot (the JS persist() keys), for
 *       the app's DEBUG previews (00 §3.15).
 *
 * The routes part (09 §5, C-149, C-178), Europe/London as check-routes and
 * check-workout-import pin it:
 *
 *   P/Tests/TrackerKitTests/Fixtures/WorkoutFiles/samples/
 *       scripts/preview/fixtures/{run-morning.gpx, run-archive.gpx, rides.fit,
 *       broken.gpx}, copied byte for byte once `build.mjs --check` says all
 *       four are the same as it builds them.
 *   P/Tests/TrackerKitTests/Fixtures/WorkoutFiles/encoded/
 *       the FIT files 09 §5.2's vectors read: its own spec in six layouts and
 *       its corrupt, chained, short and session-order cases (from
 *       routeParse.js#encodeFitForTest), the adversarial passes' hand-built
 *       files (written by ROUTE_RAW below), and check-routes' own (its
 *       fitSpec, through the verbatim copy ios/Tools/routes-fixture.mjs, in
 *       the layouts and cuts the bench reads), with the bench's paused-run
 *       GPX texts (its gpxText and pausedRun).
 *   P/Tests/TrackerKitTests/Fixtures/WorkoutFiles/import/
 *       check-workout-import's run.gpx, rides.fit, broken.gpx and plan.gpx,
 *       through the verbatim copy ios/Tools/workout-import-fixture.mjs.
 *   P/Tests/TrackerKitTests/Fixtures/workout-files.json
 *       for every file in samples/ and encoded/: its size, SHA-256,
 *       sniffFormat, the parse head (routeParse.js's reader before
 *       parseWorkoutFile's `empty` check: format, name, time, fileId,
 *       activity, and each workout with its point count, first and last three
 *       points, totals and laps) and readWorkoutFiles' answer for routes off,
 *       public and private (polylines whole; the tracker's sport is run for
 *       the GPX samples, ride for rides.fit and none for encoded/, so those
 *       read as summarise's own), with the OG card's coarse line of each
 *       public route.
 *   P/Tests/TrackerKitTests/Fixtures/route-tracks.json
 *       09 §5.1.12's 45 tracks (the five workouts of the samples and the 40
 *       seeded walks of ios/Tools/route-walks.mjs), every coordinate a string
 *       (String(x)), with pathDistance (a string too) and storedRoute public
 *       and private and coarseRoute.
 *   P/Tests/TrackerKitTests/Fixtures/workout-import.json
 *       each import file's answer (the bench's `read`: previewFile) for the
 *       sports run and ride and routes off, public and private, the first
 *       three as the bench's filesFor gives them to importCandidates; and the
 *       bench's seven-file readWorkoutFiles run.
 *
 * The preview parts (A4.3; ios/Tools/preview-fixtures.mjs, whose header has
 * the shapes): what the web's harness, scripts/preview/shoot.mjs, answers the
 * app from, for the app's `-fixture` launch argument.
 *
 *   ios/Tracker/Resources/Preview/fixture-default.json, fixture-<variant>.json
 *       buildFixture and buildSpaceFixture at ARTBOARD_NOW, Europe/London:
 *       the default account whole, and for each variant what differs from it.
 *   ios/Tracker/Resources/Preview/fixture-people.json
 *       scripts/preview/socialFixture.mjs#buildSocialFixture: everyone else.
 *   ios/Tracker/Resources/Preview/fixture-catalogues.json
 *       shoot.mjs's books, films and image, and appview.mjs's columns.
 *   ios/Tracker/Resources/Preview/fixture-groups.json
 *       scripts/preview/groups.mjs: the Atmosphere Groups and their host.
 *   P/Tests/TrackerKitTests/Fixtures/preview-worlds-{london,new-york}.json
 *       what the web's own build, AppView and hosts say at a list of variants
 *       and moments, as hashes, in each of the two zones.
 *
 * The preview and check-script fixtures keep only what the Swift tests read
 * of a buildFixture() result: did, handle, displayName, now, variant,
 * snapshot, storage and device (not `records`, the fake PDS repo, which
 * repeats the snapshot as repo rows, nor `trackerNames`). Each variant also
 * records the `opts` it was built with.
 *
 * How: the parent process starts this file again once per part (`--part
 * london`, `--part utc`, …: PARTS), with TZ and the locale set in the
 * environment, as the benches pin them; each part returns its files on stdout
 * (JSON as its text, a workout file's bytes as base64) and the parent writes
 * them. Every module it imports is pure (no React, no browser API; the routes
 * part reads files through Node's own File, and routeFiles.js finds no Worker
 * in Node, so it parses on its main-thread path), so it needs no `npm
 * install`. A stale *.json at the top of Fixtures/ or in the app's
 * Resources/Preview/, or any file under Fixtures/WorkoutFiles/ it no longer
 * writes, is removed.
 */

import { spawn, spawnSync } from 'node:child_process'
import { createHash } from 'node:crypto'
import { existsSync, lstatSync, mkdirSync, readdirSync, readFileSync, rmdirSync, rmSync, writeFileSync } from 'node:fs'
import { dirname, join, relative, resolve } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

import { previewChecks, previewPart } from './preview-fixtures.mjs'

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
  routes: { TZ: 'Europe/London' },
  preview: { TZ: 'Europe/London' },
  'preview-west': { TZ: 'America/New_York' },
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
/** The code points a one-character regex matches, as [first, last] ranges. */
function codePointRanges(re) {
  const ranges = []
  let start = -1
  for (let cp = 0; cp <= 0x110000; cp++) {
    const is = cp <= 0x10ffff && !(cp >= 0xd800 && cp <= 0xdfff) && re.test(String.fromCodePoint(cp))
    if (is && start < 0) start = cp
    if (!is && start >= 0) {
      ranges.push([start, cp - 1])
      start = -1
    }
  }
  return ranges
}

/**
 * This Node's emoji code points, unless the committed table is from a newer
 * Unicode: then that one stays, so an export on an older Node never takes
 * emoji away.
 */
function pictographicTable() {
  const path = join(ROOT, RESOURCES, 'emojis.json')
  const held = existsSync(path) ? JSON.parse(readFileSync(path, 'utf8')) : null
  if (Number(held?.unicode) > Number(process.versions.unicode)) {
    // stderr: this part's stdout is its JSON
    console.error(`  kept       emojis.json's Unicode ${held.unicode} table: this Node has ${process.versions.unicode}`)
    return { unicode: held.unicode, pictographic: held.pictographic, regionalIndicators: held.regionalIndicators }
  }
  return {
    unicode: process.versions.unicode,
    pictographic: codePointRanges(/^\p{Extended_Pictographic}$/u),
    regionalIndicators: codePointRanges(/^\p{Regional_Indicator}$/u),
  }
}

async function londonPart() {
  const out = {}

  // ---- Resources/emojis.json
  const E = await mod('src/constants/emojis.js')
  out[`${RESOURCES}/emojis.json`] = {
    generator: GENERATOR,
    source: 'src/constants/emojis.js',
    categories: E.EMOJI_CATEGORIES,
    suggested: E.SUGGESTED_EMOJIS,
    // What trackerGlyph.js#emojiOf's regex takes as an emoji's first code
    // point (D-37): Swift has no public Extended_Pictographic, so the running
    // Node's table goes along, as [first, last] ranges.
    ...pictographicTable(),
  }

  // ---- Resources/tracker-words.json (D-77)
  const TW = await mod('src/constants/trackerWords.js')
  const TM = await mod('src/utils/trackerMark.js')
  const labels = { b: 'brick', s: 'slate', m: 'mustard', o: 'moss', p: 'plum', k: 'kraft' }
  const letterOf = Object.fromEntries(Object.entries(labels).map(([letter, label]) => [label, letter]))
  const wordRows = (text) => text.trim().split('\n').map((line) => line.split(' '))
  out[`${RESOURCES}/tracker-words.json`] = {
    generator: GENERATOR,
    source: 'src/constants/trackerWords.js, src/constants/emojiColours.js',
    words: wordRows(TW.TRACKER_WORDS),
    light: wordRows(TW.LIGHT_WORDS),
    labels,
    // A letter for each emoji of emojis.json's categories, in their order, the ones picked by hand in place.
    colours: Object.fromEntries(E.EMOJI_CATEGORIES.map((c) => [c.id, c.emojis.map(([e]) => letterOf[TM.colourForEmoji(e)]).join('')])),
  }

  // ---- Resources/onboarding-presets.json
  const P = await presetsHere()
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

  // ---- Fixtures/tracker-marks.json (D-37: the emoji a tracker wears)
  out[`${FIXTURES}/tracker-marks.json`] = await trackerMarks({ G, M, P, presetFields, presetNow })

  // ---- Fixtures/limits.json (D-43: what can be used without supporting the app)
  out[`${FIXTURES}/limits.json`] = await freeLimits()

  // ---- Fixtures/terms.json (D-40, D-41: the terms step and the email rows)
  out[`${FIXTURES}/terms.json`] = await termsStep()

  // ---- Fixtures/trackers-grouping.json (D-53: grouped by area until you choose)
  out[`${FIXTURES}/trackers-grouping.json`] = await trackersGrouping()

  // ---- Fixtures/first-run.json (D-45, and a private space on its last step)
  out[`${FIXTURES}/first-run.json`] = await firstRunPicks()

  // ---- Fixtures/ideas.json (D-60: the catalogue's goals for the year, and its words)
  out[`${FIXTURES}/ideas.json`] = await ideasCatalogue()

  // ---- Fixtures/landing-features.json (web P7.7: the landing under its board)
  out[`${FIXTURES}/landing-features.json`] = await landingFeatures()

  // ---- Fixtures/splash.json (web P7.8: the mark in motion)
  out[`${FIXTURES}/splash.json`] = await splash()

  // ---- Fixtures/moderator.json (D-66: the moderator's controls)
  out[`${FIXTURES}/moderator.json`] = await moderatorModel()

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

  // ---- Fixtures/landing-play-london.json (check-welcome's "landing play" groups)
  {
    const LM = await mod('src/utils/landingModel.js')
    const PL = await mod('src/utils/landingPlay.js')
    // check-welcome's T0: the visitor's own clock, which only the reading clock reads.
    const T0 = 1_800_000_000_000
    const chartOf = (m) => {
      const c = m.chart
      if (!c) return null
      switch (m.kind) {
        case 'bars':
          return { values: c.values, todayIndex: c.todayIndex ?? null, pending: c.pending === true ? 'half' : Number(c.pending) || 0, label: c.label }
        case 'ring':
          return { value: c.value, max: c.max, label: c.label }
        case 'boxes':
          return { days: c.days }
        case 'steps':
          return { days: c.days, columns: c.columns }
        case 'line':
          return { values: c.values, min: c.min, max: c.max, pending: !!c.pending, baseline: c.baseline ?? null, label: c.label }
        case 'split':
          return { segments: c.segments.map((x) => ({ title: x.label, value: x.value, display: x.display ?? null })), label: c.label }
        case 'trend':
          return { values: c.values, label: c.label }
        case 'quote':
          return { text: c.text, when: c.when }
        default:
          throw new Error(`landing play: a chart of kind ${m.kind} has no place in the fixture`)
      }
    }
    const tileOf = (t) => ({
      rkey: t.tracker.rkey,
      name: t.tracker.value.name,
      kind: t.model.kind,
      value: t.model.value || '',
      unit: t.model.unit || '',
      meta: t.model.meta || '',
      metaShort: t.model.metaShort || '',
      note: t.model.note || '',
      deskNote: t.model.deskNote ?? null,
      caption: t.model.caption || '',
      summary: t.model.summary || '',
      chart: chartOf(t.model),
      action: t.model.action ? { step: t.model.action.step, label: t.model.action.label } : null,
      press: t.press ? { key: t.press.key, label: t.press.label, pressed: t.press.pressed ?? null } : null,
      clock: t.clock ? { running: t.clock.running, text: t.clock.text, spoken: t.clock.spoken ?? null } : null,
    })
    const challengeOf = (c) => ({
      name: c.name,
      meta: c.meta,
      unit: c.unit,
      color: c.color,
      rows: c.rows.map((r) => ({ id: r.id, rank: r.rank, name: r.name, initials: r.initials ?? null, value: r.value, fraction: r.fraction, you: !!r.you })),
      line: c.line,
    })
    const boardOf = (b) => ({ tiles: b.tiles.map(tileOf), challenge: challengeOf(b.challenge) })
    const playOf = (p) => ({ run: p.run, stretch: p.stretch, mood: p.mood, water: p.water, steps: p.steps, clock: { since: p.clock.since, sessions: p.clock.sessions } })
    const MIN = 60_000
    // The bench's script, in its order: [key, ms after T0].
    const SCRIPT = [
      ['run', 0], ['run', 0],
      ['water', 0], ['water', 0], ['water', 0], ['water', 0],
      ['stretch', 0], ['stretch', 0],
      ['mood', 0], ['mood', 0], ['mood', 0],
      ['kitchen', 0], ['kitchen', 0], ['kitchen', 0], ['kitchen', 0], ['kitchen', 0],
      ['reading', 7 * MIN], ['reading', 8 * MIN], ['reading', 8 * MIN],
      ['weight', 0], ['garden', 0],
      // And several at once, which the bench never holds together.
      ['run', 9 * MIN], ['water', 9 * MIN], ['stretch', 9 * MIN], ['mood', 9 * MIN], ['kitchen', 9 * MIN], ['reading', 9 * MIN + 61_000], ['reading', 10 * MIN],
    ]
    const opens = MOMENTS.map(([label, local]) => {
      const m = LM.landingModel(new Date(local))
      const play = PL.startPlay(T0)
      return {
        label,
        visit: local,
        moment: m.moment.toISOString(),
        room: PL.playRoom(m),
        start: playOf(play),
        still: boardOf(PL.playedLanding(m, { ...play, clock: { since: null, sessions: [] } }, T0)),
        open: boardOf(PL.playedLanding(m, play, T0)),
        later: boardOf(PL.playedLanding(m, play, T0 + 64_000)),
      }
    })
    const m0 = LM.landingModel(new Date(MOMENTS[0][1]))
    let play = PL.startPlay(T0)
    const steps = SCRIPT.map(([key, after]) => {
      const r = PL.pressLanding(m0, play, key, T0 + after)
      const same = r.play === play
      play = r.play
      return { key, after, same, said: r.said, play: playOf(play), board: boardOf(PL.playedLanding(m0, play, T0 + after)) }
    })
    out[`${FIXTURES}/landing-play-london.json`] = {
      generator: GENERATOR,
      source: 'src/utils/landingPlay.js over landingModel(new Date(visit)) at scripts/check-welcome.mjs MOMENTS; the script of presses is its "each press logs" group\'s, then several held at once',
      zone: 'Europe/London',
      t0: T0,
      keys: PL.PLAY_KEYS,
      clockHeadStart: PL.CLOCK_HEAD_START,
      opens,
      steps,
      emptyRoom: PL.playRoom({ tiles: [] }),
      challenges: [0.1, 20, 5.9, 0].map((run) => ({ run, challenge: challengeOf(PL.playedChallenge({ run: true }, { run })) })),
    }
  }

  // ---- ios/Tracker/Resources/Preview/fixture-snapshot.json (exactly the snapshot)
  out[`${APP_PREVIEW}/fixture-snapshot.json`] = F.buildFixture(F.PREVIEW_DID, artboardAt).snapshot

  return out
}

// UTC, the global Date pinned to 2026-10-18T20:20:00Z: check-trackers' fixture.
/**
 * Fixtures/trackers-grouping.json: what src/utils/boardGroups.js says of how
 * Trackers is grouped (D-53), for TrackersViewStateTests: the default, the
 * select's choices in order with their words, what each `group` value on an
 * address asks for (null is no value at all) and the query each grouping
 * travels in.
 */
async function trackersGrouping() {
  const B = await mod('src/utils/boardGroups.js')
  const asked = [null, '', 'folder', 'checkin', 'Checkin', 'CHECKIN', 'checkin ', 'check-in', 'area', 'x', 'folder,checkin']
  return {
    generator: GENERATOR,
    source: 'src/utils/boardGroups.js#DEFAULT_GROUP, GROUP_CHOICES, groupFrom, groupQuery',
    default: B.DEFAULT_GROUP,
    choices: B.GROUP_CHOICES.map((c) => ({ value: c.value, label: c.label, phrase: c.phrase })),
    from: asked.map((value) => ({ value, group: B.groupFrom(value) })),
    query: B.GROUP_CHOICES.map((c) => ({ group: c.value, query: B.groupQuery(c.value) })),
  }
}

/**
 * Fixtures/terms.json: what src/utils/terms.js and youSettings.js's email
 * words say, for TermsTests.
 */
async function termsStep() {
  const T = await mod('src/utils/terms.js')
  const LG = await mod('src/constants/legal.js')
  const Y = await mod('src/utils/youSettings.js')
  const words = []
  for (const accepted of [null, 0, 1, 3]) {
    for (const [email, held] of [[false, false], [false, true], [true, false], [true, true]]) {
      words.push({ accepted, email, held, words: T.termsWords({ accepted: accepted ?? 0, email, held }) })
    }
  }
  return {
    generator: GENERATOR,
    source: 'src/utils/terms.js, src/utils/youSettings.js, src/constants/legal.js',
    version: LG.TERMS_VERSION,
    policyDate: LG.POLICY_DATE,
    links: T.TERMS_LINKS.map((l) => ({ id: l.id, label: l.label })),
    due: [null, -1, 0, 1, 2, 3].flatMap((accepted) => [1, 2, 3].map((version) => ({ accepted, version, due: T.termsDue(accepted, version), changed: T.termsChanged(accepted) }))),
    words,
    failures: { offline: T.termsFailure('offline'), failed: T.termsFailure('failed') },
    news: Y.emailNewsChoices(),
    notifications: Y.emailNotificationChoices(),
    sheet: [null, '', 'alex@example.com'].map((email) => ({ email, words: Y.emailSheetWords(email) })),
  }
}

/**
 * Fixtures/landing-features.json: the landing's words under its board. How
 * your data works is in a component, which Node can't import, so its three
 * are read out of the source.
 */
async function landingFeatures() {
  const L = await mod('src/utils/landingFeatures.js')
  const { SPACE_COPY } = await mod('src/constants/spaces.js')
  const jsx = readFileSync(join(ROOT, 'src/screens/landing/DataLevels.jsx'), 'utf8')
  const data = [...jsx.matchAll(/id: '(\w+)',\s*icon: [^\n]+,\s*word: '([^']+)',\s*text: '([^']+)',(\s*more: SPACE_COPY\.notEncrypted,)?/g)]
    .map(([, id, word, text, more]) => ({ id, word, text, ...(more && { more: SPACE_COPY.notEncrypted }) }))
  if (data.length !== 3) throw new Error(`landing-features: ${data.length} of DataLevels.jsx's three words were read`)
  return {
    generator: GENERATOR,
    source: 'src/utils/landingFeatures.js, src/screens/landing/DataLevels.jsx#DATA_WORDS',
    heroLines: L.HERO_SUB_LINES,
    title: L.FEATURES_TITLE,
    cards: L.FEATURE_CARDS,
    // The web's says coffee too, which isn't kept in Arabica here (I-184).
    notes: L.FEATURE_NOTES.map((n) => (n.id === 'library' ? { ...n, word: 'Books and films', text: 'Kept in Bookhive and Popfeed, so your shelf and your diary are there too.' } : n)),
    data,
  }
}

/**
 * Fixtures/splash.json: the mark's drawing, and the splash's times and
 * keyframes read out of its stylesheet.
 */
async function splash() {
  const B = await mod('src/ui/brandMark.js')
  const css = readFileSync(join(ROOT, 'src/ui/splash.css'), 'utf8').replace(/\/\*[\s\S]*?\*\//g, '')
  const head = css.slice(css.indexOf('.splash {'), css.indexOf('}'))
  const times = Object.fromEntries([...head.matchAll(/--([a-z-]+):\s*(\d+)ms;/g)].map(([, name, ms]) => [name, Number(ms)]))
  const keyframes = Object.fromEntries(
    [...css.matchAll(/@keyframes ([a-z-]+) \{([\s\S]*?)\n\}/g)].map(([, name, body]) => [
      name,
      [...body.matchAll(/([^{}]+)\{([^{}]*)\}/g)].map(([, at, rule]) => ({
        at: at.trim().split(/,\s*/),
        opacity: rule.match(/opacity:\s*([\d.]+)/)?.[1] ?? null,
        scale: rule.match(/scale\(([\d.]+)\)/)?.[1] ?? null,
        turn: rule.match(/var\(--turn\) \* ([\d.]+)/)?.[1] ?? null,
      })),
    ]),
  )
  return {
    generator: GENERATOR,
    source: 'src/ui/brandMark.js, src/ui/splash.css',
    mark: {
      size: B.MARK_SIZE, cornerShare: B.MARK_RADIUS_SHARE, sheet: B.MARK_SHEET, pivot: B.MARK_PIVOT, sheets: B.MARK_SHEETS,
      cell: B.MARK_CELL, cells: B.MARK_CELLS, shadow: B.MARK_SHADOW, stack: B.stackTransform(),
    },
    times,
    spring: head.match(/--spring:\s*cubic-bezier\(([^)]+)\)/)[1].split(',').map(Number),
    in: css.match(/animation: splash-in (\d+)ms var\(--ease-out\)/)[1],
    tile: css.match(/animation: splash-tile (\d+)ms var\(--ease-settle\)/)[1],
    keyframes,
  }
}

/**
 * Fixtures/ideas.json (D-60): the ideas catalogue by the web's own code, for
 * IdeasCatalogueTests: an oracle, each row the JS's own answer. What a goal
 * for the year comes to on a run of days (yearGoal.js), every yearly preset's
 * built goal on four of them in both systems (trackerDraft.js#presetFields,
 * whose goal is presetGoal.js's), each idea's note for its chip
 * (presetNotes.js), first run's chips and groups (firstRunIdeas.js), an
 * idea's line and a kind's ideas in New tracker (trackerForm.js), and the
 * area templates with what each ticks (areaTemplates.js, areas.js). Words
 * are in the exporter's locale (en-US), dates in Europe/London.
 */
async function ideasCatalogue() {
  const Y = await mod('src/utils/yearGoal.js')
  const P = await presetsHere()
  const N = await mod('src/utils/presetNotes.js')
  const I = await mod('src/utils/firstRunIdeas.js')
  const F = await mod('src/utils/trackerForm.js')
  const D = await mod('src/utils/trackerDraft.js')
  const A = await mod('src/utils/areas.js')
  const T = await mod('src/constants/areaTemplates.js')
  const U = await mod('src/utils/units.js')
  const R = await mod('src/utils/firstRun.js')
  const SYSTEMS = ['metric', 'imperial']
  const inSystem = (system, fn) => {
    U.setUnitsViewer({ system })
    try {
      return fn()
    } finally {
      U.setUnitsViewer({ system: null })
    }
  }
  const both = (fn) => Object.fromEntries(SYSTEMS.map((system) => [system, inSystem(system, () => fn(system))]))
  const local = (y, m, d, h = 12, mi = 0) => new Date(y, m - 1, d, h, mi)
  const pad = (n) => String(n).padStart(2, '0')
  const wall = (x) => `${x.getFullYear()}-${pad(x.getMonth() + 1)}-${pad(x.getDate())}T${pad(x.getHours())}:${pad(x.getMinutes())}`

  // A run of days: New Year's Day, the clock changes, the last of November,
  // December (next year's plan), a leap day, a century that isn't one.
  const days = [
    local(2026, 1, 1, 0, 30), local(2026, 1, 31), local(2026, 3, 29, 0, 30), local(2026, 3, 29, 12), local(2026, 6, 30, 23, 59),
    local(2026, 10, 18, 20, 20), local(2026, 10, 25, 1, 30), local(2026, 11, 30), local(2026, 12, 1, 0, 0), local(2026, 12, 15, 9),
    local(2026, 12, 31, 23, 59), local(2027, 1, 1, 0, 30), local(2028, 2, 29, 23, 50), local(2028, 12, 31), local(2100, 3, 1),
  ].map((now) => {
    const plan = Y.yearPlan(now)
    return { now: now.toISOString(), nowLocal: wall(now), plan, stamps: Y.yearStamps(plan), figures: [1, 4, 12, 24, 52, 150, 500, 1000, 50000].map((n) => [n, Y.yearFigure(n, plan)]) }
  })
  const round = [0, 0.4, 0.5, 1, 1.49, 1.5, 4.93, 20.5, 99.4, 99.5, 100, 102.7, 104.5, 105, 205.5, 999, 1000, 1049, 1050, 10274, 123456, 1e9].map((x) => [x, Y.roundFigure(x)])

  // Every preset with a goal for the year, built on four days.
  const built = [local(2026, 10, 18, 20, 20), local(2026, 12, 15, 9), local(2027, 1, 1, 0, 30), local(2028, 2, 29, 23, 50)]
  const yearly = Object.values(P.PRESETS).filter((p) => p.goal?.perYear != null)
  const goals = yearly.map((p) => ({
    id: p.id,
    perYear: p.goal.perYear,
    on: built.map((now) => ({ now: now.toISOString(), ...Object.fromEntries(SYSTEMS.map((system) => [system, D.presetFields(p, { now, system }).goal])) })),
  }))

  const notes = Object.fromEntries(Object.values(P.PRESETS).map((p) => [p.id, both((system) => N.presetNote(p, { system }))]))
  const chips = I.IDEAS.map((i) => ({
    id: i.id,
    label: i.label,
    presetId: i.presetId,
    prompt: i.prompt ?? null,
    slot: i.slot,
    asked: i.asked,
    preset: i.preset,
    note: both((system) => N.presetNote(i.preset, { system })),
  }))
  const ours = I.ideaGroups().filter((g) => g.id !== CARE)
  const groups = ours.map((g) => ({
    id: g.id,
    label: g.label,
    emoji: g.emoji,
    ideas: g.ideas.filter((i) => !onWebOnly(i.preset)).map((i) => ({ id: i.id, label: i.label, presetId: i.presetId, slot: i.slot, asked: i.asked })),
  }))
  // What first run makes of each chip, whoever makes it. A quick pick's and a
  // step's id is new each time, so it is left out.
  const noRowIds = (fields) => {
    const out = { ...fields }
    for (const key of ['presets', 'milestones']) if (Array.isArray(out[key])) out[key] = out[key].map(({ id: _, ...row }) => row)
    return out
  }
  const seeded = both(() => R.seedItemsFor(I.IDEAS, {}, { now: built[0] }).map((x) => ({ id: x.id, substrate: x.substrate, fields: noRowIds(x.fields) })))
  const picked = ['idea:running', 'preset:fit-ride', 'preset:health-vitamins', 'idea:books', 'custom:knitting']
  const counts = Object.fromEntries(ours.map((g) => [g.id, I.pickedCount(g, picked)]))

  // An idea's line in New tracker, with its kind and under a heading that names it.
  const lineDays = [built[0], built[2]]
  const lines = Object.fromEntries(
    P.SEARCH_PRESETS.map((p) => [
      p.id,
      lineDays.map((now) => ({ now: now.toISOString(), ...both(() => [F.ideaLine(p, { now }), F.ideaLine(p, { now, kind: false })]) })),
    ])
  )
  const chipLines = Object.fromEntries(I.IDEAS.map((i) => [i.id, both(() => F.ideaLine(i.preset, { now: built[0], kind: false }))]))
  // Coffee is the web's alone (I-184).
  const kinds = [...F.KINDS.map((k) => k.id).filter((id) => id !== 'coffee'), 'auto'].map((id) => ({
    id,
    // The web's names new followers, which aren't counted here (I-172).
    sub: id === 'auto' ? 'Logs itself from Bluesky posts or teal.fm plays' : F.kindById(id).sub,
    title: F.kindIdeasTitle(id),
    ideas: F.ideasForKind(id, P.SEARCH_PRESETS).map((p) => p.id),
  }))

  // The area templates, what each ticks to begin with, and first run's areas.
  const templates = T.AREA_TEMPLATES.filter((t) => t.id !== CARE).map((t) => ({
    id: t.id,
    name: t.name,
    blurb: t.blurb,
    presetIds: t.presetIds.filter((id) => P.PRESETS[id]),
    starter: t.starter,
    persona: t.persona,
    ticked: A.templateDraft(t).filter((r) => r.checked).map((r) => r.presetId),
  }))
  const kept = [
    ['idea:running', 'idea:strength', 'idea:water'],
    ['idea:books', 'idea:reading', 'idea:films', 'preset:tv-log', 'idea:sleep', 'idea:mood'],
    ['idea:water', 'idea:sleep', 'idea:mood', 'idea:steps'],
    ['idea:guitar', 'preset:musician-songs', 'custom:knitting', 'idea:bluesky', 'preset:online-likes'],
    I.IDEAS.map((i) => i.id),
  ].map((ids) => {
    const areas = A.firstRunAreas(ids)
    return { kept: ids, areas, line: A.firstRunAreasLine(areas, { kept: ids }) }
  })

  return {
    generator: GENERATOR,
    source:
      'src/utils/yearGoal.js (yearPlan, yearStamps, yearFigure, roundFigure); src/utils/trackerDraft.js#presetFields(preset, { now, system }).goal; src/utils/presetNotes.js#presetNote; src/utils/firstRunIdeas.js (IDEAS, ideaGroups, pickedCount); src/utils/firstRun.js#seedItemsFor(IDEAS) on 18 October 2026 at 20:20 (`seeded`, the ids of quick picks and steps left out); src/utils/trackerForm.js (ideaLine, ideasForKind, kindIdeasTitle, moreIdeasWords, IDEAS_SHOWN, KINDS); src/constants/areaTemplates.js#AREA_TEMPLATES; src/utils/areas.js (templateDraft, presetIdOfIdea, firstRunAreas, firstRunAreasLine)',
    zone: 'Europe/London',
    locale: 'en-US',
    days,
    round,
    goals,
    notes,
    countsItself: N.COUNTS_ITSELF,
    chips,
    seeded,
    ideaPresets: Object.fromEntries(I.IDEAS.map((i) => [i.id, A.presetIdOfIdea(i.id)])),
    groups,
    picked,
    counts,
    lines,
    chipLines,
    kinds,
    shown: F.IDEAS_SHOWN,
    more: [1, 6, 12].map(F.moreIdeasWords),
    templates,
    kept,
  }
}

// The ideas the app can make: not the ones that count records naming you
// (D-69, a connection with a `linkPath`), which only the web counts (00, I-172),
// nor Coffee, which only the web keeps in Arabica (D-82; 00, I-184), nor
// Personal care, a group only the web has yet (00, I-190).
const inArabica = (preset) => String(preset?.connection?.collection || '').startsWith('social.arabica.')
const CARE = 'care'
const isCare = (preset) => String(preset?.id || '').startsWith(`${CARE}-`)
const onWebOnly = (preset) => !!preset?.connection?.linkPath || inArabica(preset) || isCare(preset)
async function presetsHere() {
  const P = await mod('src/constants/onboardingPresets.js')
  const PRESETS = Object.fromEntries(Object.entries(P.PRESETS).filter(([, p]) => !onWebOnly(p)))
  const PERSONAS = P.PERSONAS.filter((g) => g.id !== CARE).map((g) => ({ ...g, presetIds: g.presetIds.filter((id) => PRESETS[id]) }))
  return { ...P, PRESETS, PERSONAS, SEARCH_PRESETS: P.SEARCH_PRESETS.filter((p) => PRESETS[p.id]) }
}

/**
 * Fixtures/first-run.json: what src/utils/appSuggestions.js and firstRun.js
 * answer over what an account's other apps hold, and over picks kept in a
 * private space, for AppSuggestionsTests: an oracle, each row the JS's own
 * answer. New Year's Eve, early evening in London (check-app-suggestions').
 */
async function firstRunPicks() {
  const A = await mod('src/utils/appSuggestions.js')
  const F = await mod('src/utils/firstRun.js')
  const I = await mod('src/utils/firstRunIdeas.js')
  const C = await mod('src/utils/connectionForm.js')
  const now = new Date('2026-12-31T18:00:00Z')
  const ago = (days) => new Date(now.getTime() - days * 86400000).toISOString()
  const [TEAL, OLD, ROCKSKY, BOOKS, POPFEED, SEMBLE, DOCS] = [
    'fm.teal.feed.play',
    'fm.teal.alpha.feed.play',
    'app.rocksky.scrobble',
    'buzz.bookhive.book',
    'social.popfeed.feed.log',
    'network.cosmik.card',
    'site.standard.document',
  ]
  const every = (field) => (n, first = 0, gap = 0.02) => Array.from({ length: n }, (_, i) => ({ [field]: ago(first + i * gap) }))
  const plays = every('playedTime')
  const scrobbles = every('createdAt')
  const book = (status, finished, written) => ({ status: `buzz.bookhive.defs#${status}`, ...(finished == null ? {} : { finishedAt: ago(finished) }), createdAt: ago(written) })
  const logged = (type, on) => ({ creativeWorkType: type, experiencedOn: on })
  const card = (type, days) => ({ type, createdAt: ago(days) })
  const read = (records, capped = false) => ({ records, capped })
  const full = {
    [TEAL]: read(plays(300), true),
    [BOOKS]: read([book('finished', 20, 20), book('reading', null, 3), book('finished', 500, 500)]),
    [POPFEED]: read([logged('tv_episode', '2026-12-30'), logged('tv_episode', '2026-12-12'), logged('movie', '2026-11-02')]),
    [SEMBLE]: read([card('URL', 2), card('NOTE', 1)]),
    [DOCS]: read([{ publishedAt: ago(40) }]),
  }
  const scenarios = [
    ['everything in use', full],
    ['nothing read', {}],
    ['old plays imported today', { [TEAL]: read(plays(60, 400, 2), true) }],
    ['a shelf of old books added this week', { [BOOKS]: read([book('finished', 900, 2), book('finished', 700, 2), book('reading', null, 2)]) }],
    ['notes alone', { [SEMBLE]: read([card('NOTE', 1), card('NOTE', 3)]) }],
    ['a diary of other things', { [POPFEED]: read([logged('book', '2026-12-30'), logged('tv_season', '2026-12-29')]) }],
    ['an article from more than a year ago', { [DOCS]: read([{ publishedAt: ago(420) }]) }],
    ['a collection with nothing in it', { [TEAL]: read([]) }],
    ['a day that hasn\u2019t come', { [POPFEED]: read([logged('movie', '2027-01-02'), logged('movie', '2026-12-31')]) }],
    ['nothing this week', { [TEAL]: read(plays(12, 10, 1)) }],
    ['a quiet month', { [SEMBLE]: read([card('URL', 60), card('URL', 100)]) }],
    ['capped inside the week', { [TEAL]: read(plays(300, 0, 0.01), true) }],
    ['capped past the week', { [TEAL]: read(plays(120, 0, 0.1), true) }],
    ['capped, the last one undated', { [SEMBLE]: read([card('URL', 2), { type: 'URL' }], true) }],
    ['read whole', { [TEAL]: read(plays(300, 0, 0.01)) }],
    ['a big figure', { [BOOKS]: read(Array.from({ length: 1200 }, () => book('finished', 30, 30))) }],
    ['all three of music\u2019s', { [TEAL]: read(plays(50)), [OLD]: read(plays(80)), [ROCKSKY]: read(scrobbles(90)) }],
    ['the older collection and Rocksky', { [OLD]: read(plays(80)), [ROCKSKY]: read(scrobbles(90)) }],
    ['Rocksky alone', { [ROCKSKY]: read(scrobbles(90)) }],
    ['moved to the new collection', { [OLD]: read(plays(60, 12, 0.2)), [TEAL]: read(plays(40)) }],
    ['still writing the older one', { [TEAL]: read(plays(5, 20, 1)), [OLD]: read(plays(40)) }],
    ['Rocksky this week over teal.fm last month', { [TEAL]: read(plays(30, 15, 0.3)), [ROCKSKY]: read(scrobbles(25)) }],
    ['what is no record', { [TEAL]: read([null, 'x', 3, { playedTime: 'soon' }, { playedTime: ago(1) }]) }],
  ]
  const list = A.suggestionsFrom(full, { now })
  const by = Object.fromEntries(list.map((s) => [s.key, s]))
  const tracker = (uri, connection, rest = {}) => ({ uri, value: { name: 'x', connection, ...rest } })
  const counting = [
    ['the older collection', tracker('a', { collection: OLD, metric: 'count', dateField: 'playedTime' })],
    ['no metric given', tracker('a', { collection: ROCKSKY })],
    ['new artists', tracker('a', { collection: TEAL, metric: 'distinct', field: 'artistName' })],
    ['archived', tracker('a', { collection: TEAL }, { archivedAt: ago(1) })],
    ['only some of them', tracker('a', { collection: TEAL, filters: [{ path: 'trackName', op: 'contains', equals: 'live' }] })],
    ['Films', tracker('f', by.films.preset.connection)],
    ['Books', tracker('b', by.books.preset.connection)],
    ['episodes, the operator left out', tracker('e', { collection: POPFEED, filters: [{ path: 'creativeWorkType', equals: 'tv_episode' }] })],
    ['links', tracker('l', by.links.preset.connection)],
    ['none', tracker('n', undefined)],
  ]
  const [water] = I.IDEAS
  const ids = (ideas) => ideas.map((i) => i.id)
  const picks = [[], [water], [by.music], [by.music, by.links, water], [by.books], [by.books, by.films], [by.music, by.books, by.links], list]
  const empty = { substrate: 'number', inputMethod: 'value', name: '', icon: '', config: { scale: 0 }, connection: C.editableConnection(null) }
  const filled = (draft, s, before) => {
    const d = A.draftWithSuggestion(draft, s, before)
    return d && { name: d.name, icon: d.icon, unit: d.config.unit, connection: { ...d.connection, filters: d.connection.filters.map(({ id, ...f }) => f) } }
  }
  const mine = { ...empty, name: 'Listening', icon: '\ud83c\udfa7', config: { scale: 0, unit: 'songs' } }
  const d1 = A.draftWithSuggestion(empty, by.music)

  // A private space on the last step.
  const personal = 'at:space/did:plc:me/app.ethogram.personal/self'
  const named = Object.fromEntries(I.IDEAS.map((i) => [i.id, i]))
  const some = ['idea:water', 'idea:mood', 'idea:sleep', 'idea:read'].filter((id) => named[id]).map((id) => named[id])
  const on = (evening, morning) => ({ evening: { on: evening, time: '21:00' }, morning: { on: morning, time: '08:00' } })
  const groups = [[water], some.slice(0, 2), some, [...I.IDEAS.slice(0, 7)], [by.music, water], [by.music, by.books], list.slice(0, 5), [by.links, ...some]]
  const joins = []
  for (const ideas of groups) {
    for (const times of [on(true, true), on(true, false), on(false, true), on(false, false)]) {
      for (const apart of [[], ids(ideas).slice(0, 1), ids(ideas).slice(0, 2), ids(ideas).slice(0, 4), ids(ideas)]) {
        const plan = F.planCheckins(ideas, times, { inSpace: (i) => apart.includes(i.id) })
        joins.push({
          ideas: ids(ideas),
          times: { evening: times.evening.on, morning: times.morning.on },
          inSpace: apart,
          checkins: plan.checkins.map((c) => ({ id: c.id, ideas: ids(c.ideas) })),
          left: ids(plan.left),
          apart: ids(plan.apart),
          sentence: F.joinSentence(plan),
          line: F.checkinsLine(plan),
        })
      }
    }
  }
  // Why Books and Films have no private space among their choices.
  const locks = []
  for (const ideas of [[], [water], [by.books], [by.films], [by.books, water], [by.books, by.films], [by.music, by.books, by.films, ...some], list]) {
    for (const spaces of [false, true]) locks.push({ ideas: ids(ideas), spaces, line: F.libraryLockLine(ideas, { spaces }) })
  }
  const all = [...I.IDEAS, ...list]
  const who = []
  for (const idea of all) {
    for (const spaces of [false, true]) {
      for (const start of ['public', 'unlisted']) {
        who.push({
          idea: idea.id,
          spaces,
          default: start,
          choices: F.whoChoices(idea, { spaces }),
          visibility: Object.fromEntries(['', 'public', 'unlisted', 'space'].map((c) => [c || 'none', F.visibilityFor(idea, c || undefined, start, { spaces }) ?? null])),
        })
      }
    }
  }
  const everySpace = Object.fromEntries(all.map((i) => [i.id, 'space']))
  const seeded = (space) =>
    F.seedItemsFor(all, everySpace, { now, space }).map((it) => ({ id: it.id, space: it.space ?? null, visibility: it.fields.visibility ?? null, past: it.past ?? null }))

  return {
    generator: GENERATOR,
    source: 'src/utils/appSuggestions.js, firstRun.js, firstRunIdeas.js#ideaIndex, connectionForm.js#pastFromOf',
    zone: 'Europe/London',
    now: now.toISOString(),
    words: { title: A.SUGGESTIONS_TITLE, note: A.SUGGESTIONS_NOTE, shown: A.SUGGESTIONS_SHOWN, pastDays: A.PAST_DAYS, more: [1, 2, 3].map((n) => A.moreSuggestionsWords(n)), spaceMeans: F.SPACE_MEANS },
    collections: [[], ['app.bsky.feed.post', 'app.bsky.actor.profile'], ['app.bsky.feed.post', POPFEED, OLD], [DOCS, SEMBLE, POPFEED, BOOKS, ROCKSKY, OLD, TEAL]].map((has) => ({ has, reads: A.suggestionReads(has) })),
    scenarios: scenarios.map(([name, reads]) => ({ name, reads, suggestions: A.suggestionsFrom(reads, { now }) })),
    tracked: counting.map(([name, t]) => ({ name, tracker: t, counts: list.filter((s) => A.trackedSuggestion(s, [t])).map((s) => s.key) })),
    shown: [{}, { picked: ['app:links'] }, { all: true }].map((opts) => {
      const { shown, hidden } = A.shownSuggestions(list, opts)
      return { ...opts, shown: shown.map((s) => s.key), hidden }
    }),
    pastLines: picks.map((ideas) => ({ ideas: ids(ideas), line: A.pastLine(ideas) })),
    past: [...list, water].map((i) => ({ idea: i.id, past: A.pastFor(i, now) })),
    index: { order: [...I.ideaIndex([], list).keys()].slice(0, 8), named: ['songs played', 'Books', ' films ', 'water'].map((text) => [text, I.findIdea(text, I.ideaIndex([], list))?.id ?? null, I.findIdea(text, I.ideaIndex())?.id ?? null]) },
    drafts: {
      empty: list.map((s) => ({ key: s.key, draft: filled(empty, s) })),
      mine: filled(mine, by.music),
      then: filled(d1, by.links, by.music),
      renamed: filled({ ...d1, name: 'My plays' }, by.links, by.music),
    },
    joins,
    locks,
    who,
    seeded: { personal: seeded(personal), none: seeded(null), group: seeded('at:space/did:plc:me/app.ethogram.group/3k') },
  }
}

/**
 * Fixtures/limits.json: what src/utils/limits.js answers (D-43), for
 * LimitsTests: an oracle, each row the JS's own answer.
 */
async function freeLimits() {
  const L = await mod('src/utils/limits.js')
  const DAY = 86400000
  const me = 'did:plc:me'
  const mira = 'did:plc:mira'
  const at = (rkey, coll = 'number', did = me) => `at://${did}/app.ethogram.${coll}/${rkey}`
  const day = (n) => new Date(Date.UTC(2026, 0, 1) + n * DAY).toISOString()
  const both = { trackers: 10, boards: 1 }

  const answers = [both, { trackers: 10 }, { boards: 3 }, { trackers: 0, boards: 0 }, { trackers: 1, boards: 0 }, null, {}, 'x', { trackers: '10' }, { trackers: 1.5 }, { trackers: -1, boards: -1 }]

  const now = Date.UTC(2026, 5, 1, 12)
  const ended = (days) => new Date(now - days * DAY).toISOString()
  const readings = [
    null,
    'x',
    {},
    { limits: both, active: 'yes', endedAt: 'soon' },
    { limits: both, active: false, endedAt: null },
    { limits: both, active: true, endedAt: null },
    { limits: null, active: false, endedAt: ended(3) },
    ...[0, 3, 29.9, 30, 31, 400].map((n) => ({ limits: both, active: false, endedAt: ended(n) })),
    { limits: both, active: true, endedAt: ended(3) },
    { limits: { trackers: 1, boards: 0 }, active: false, endedAt: null },
    { limits: { trackers: 5, boards: null }, active: false, endedAt: ended(1) },
    { limits: { trackers: null, boards: 2 }, active: false, endedAt: null },
    ...['anisota', 'grant', 'invites', 'stripe', 7].map((via) => ({ limits: both, active: false, endedAt: ended(3), via })),
    { limits: both, active: true, endedAt: null, via: 'anisota' },
  ].map((raw) => {
    const reading = L.cleanReading(raw)
    return { raw, reading, limits: L.limitsFor(reading, now), without: L.withoutSupportWords(reading, now) }
  })

  const theirs = at('c1', 'challenge', mira)
  const mine = at('c1', 'challenge')
  const group = `at:space/${mira}/app.ethogram.group/3k`
  const owners = [theirs, mine, `${group}/${mira}/app.ethogram.challenge/c`, `${group}/${me}/app.ethogram.challenge/c`, 'x', ''].map((uri) => [uri, L.challengeOwner(uri)])

  const rkey = (i) => `t${String(i).padStart(2, '0')}`
  const made = (key, n, more = {}) => ({ uri: at(key), value: { name: key, ...(n === null ? {} : { createdAt: day(n) }), ...more } })
  const twelve = Array.from({ length: 12 }, (_, i) => made(rkey(i), i))
  const part = (challenge, tracker, joinedVia = 'clone') => ({ uri: at(`p-${tracker.slice(-3)}`, 'challengeParticipant'), value: { challenge, tracker: at(tracker), joinedVia } })
  const board = (key, n) => ({ uri: at(key, 'dashboard'), value: { title: key, createdAt: day(n) } })
  const boards = [board('late', 9), board('first', 1), board('middle', 5)]
  const cases = [
    ['ten in use', { trackers: twelve.slice(0, 10) }],
    ['twelve, listed in another order', { trackers: [...twelve.slice(6), ...twelve.slice(0, 6)] }],
    ['one of them archived', { trackers: twelve.map((t, i) => (i === 3 ? made(rkey(3), 3, { archivedAt: day(100) }) : t)) }],
    ['one with no date', { trackers: [made('a', null), ...twelve.slice(0, 10)] }],
    ['the same moment', { trackers: Array.from({ length: 12 }, (_, i) => made(rkey(i), 5)).reverse() }],
    ['one that joined another\u2019s challenge', { trackers: twelve, participations: [part(theirs, 't00')] }],
    ['the newest did', { trackers: twelve, participations: [part(theirs, 't11')] }],
    ['one made for your own challenge', { trackers: twelve, participations: [part(mine, 't00')] }],
    ['one of yours counted with', { trackers: twelve, participations: [part(theirs, 't00', 'link')] }],
    ['its challenge is over', { trackers: twelve, participations: [part(theirs, 't00')], over: [theirs] }],
    ['a member\u2019s challenge in a group', { trackers: twelve, participations: [part(`${group}/${mira}/app.ethogram.challenge/c`, 't00'), part(`${group}/${me}/app.ethogram.challenge/c`, 't01')] }],
    ['three boards', { dashboards: boards }],
    ['no boards allowed', { dashboards: boards, limits: { trackers: null, boards: 0 } }],
    ['trackers limited alone', { trackers: twelve, dashboards: boards, limits: { trackers: 3, boards: null } }],
    ['no limits', { trackers: twelve, dashboards: boards, limits: null }],
    ['some room', { trackers: twelve.slice(0, 8), dashboards: [] }],
  ].map(([name, { trackers = [], dashboards = [], participations = [], limits = both, over = [] }]) => {
    const state = { trackers, dashboards, participations }
    const how = { limits, did: me, over: new Set(over) }
    const marked = L.applyLimits(state, how)
    const past = (list) => list.filter((r) => r.overLimit).map((r) => r.uri)
    const room = L.roomOf(state, how)
    return { name, trackers, dashboards, participations, limits, over, past: { trackers: past(marked.trackers), dashboards: past(marked.dashboards) }, room }
  })

  const lefts = [0, 1, 2, 3, 4, 10]
  return {
    generator: GENERATOR,
    source: 'src/utils/limits.js',
    did: me,
    now: new Date(now).toISOString(),
    graceDays: L.SUPPORT_GRACE_DAYS,
    answers: answers.map((raw) => ({ raw, limits: L.cleanLimits(raw) })),
    readings,
    owners,
    cases,
    words: {
      readOnly: [[10, ''], [1, ''], [10, 'Run'], [5, '  Run  '], [5, '   ']].map(([n, name]) => ({ n, name, words: L.readOnlyWords(n, name) })),
      trackersFull: [[10, 0], [1, 0], [10, 2], [5, 1]].map(([n, past]) => ({ n, past, words: L.trackersFullWords({ limits: { trackers: n, boards: 1 }, past }) })),
      pastLimit: [[10, 1], [10, 3], [1, 2], [5, 0]].map(([n, past]) => ({ n, past, words: L.pastLimitWords({ limits: { trackers: n, boards: 1 }, past }) })),
      room: lefts.map((n) => ({ n, words: L.roomWords(n) })),
      roomNote: [null, ...lefts].map((n) => ({ n, words: L.roomNote(n) })),
      tooMany: [[1, 0], [4, 1], [4, 3]].map(([picked, left]) => ({ picked, left, words: L.tooManyWords(picked, left) })),
      boards: [0, 1, 3].map((n) => ({ n, full: L.boardsFullWords(n), readOnly: L.boardReadOnlyWords(n) })),
      support: [null, both, { trackers: 5, boards: null }, { trackers: null, boards: 0 }].map((limits) => ({ limits, words: L.supportWords(limits) })),
    },
  }
}

/**
 * Fixtures/moderator.json: what src/utils/moderator.js answers (D-66), for
 * ModeratorTests: an oracle, each row the JS's own answer. Nothing here is a
 * real account or a real report.
 */
async function moderatorModel() {
  const M = await mod('src/utils/moderator.js')
  const me = 'did:plc:me'
  const ben = 'did:plc:ben'
  const mira = 'did:plc:mira'
  const web = 'did:web:example.com'
  const at = (did, coll, rkey) => `at://${did}/app.ethogram.${coll}/${rkey}`
  const e1 = at(ben, 'entry', '3kaaa')
  const e2 = at(ben, 'entry', '3kbbb')
  const t1 = at(ben, 'number', '3kttt')
  const c1 = at(mira, 'comment', '3kccc')
  const ch1 = at(web, 'challenge', '3khhh')
  const inSpace = `at:space/${ben}/app.ethogram.personal/self/${ben}/app.ethogram.number/3kttt`

  const people = [
    null,
    {},
    { name: 'Ben Okafor', handle: 'ben.example' },
    { handle: 'ben.example' },
    { handle: '@ben.example' },
    { name: 'Someone', handle: 'mira.example' },
    { name: '@odd', handle: '' },
    { name: '  Mira   Okafor ' },
    { name: 'Someone' },
    { name: 'éva', handle: 'eva.example' },
  ]

  // ---- a public record's address
  const addresses = [
    e1,
    ch1,
    'at://did:plc:ben/app.ethogram.entry/3k.a_b:c~d-e',
    `at://did:plc:ben/app.ethogram.entry/${'a'.repeat(512)}`,
    `at://did:plc:ben/app.ethogram.entry/${'a'.repeat(513)}`,
    'at://did:plc:ben/app.ethogram.entry/',
    'at://did:plc:ben/app.ethogram.entry',
    'at://did:plc:ben/entry/3kaaa',
    'at://did:plc:ben/app..entry/3kaaa',
    'at://did:plc:ben/1app.ethogram/3kaaa',
    'at://did:plc:ben/app.ethogram-x.en-try9/3kaaa',
    'at://did:plc:ben/app.ethogram.entry/3kaaa/more',
    'at://did:plc:ben/app.ethogram.entry/3k aaa',
    'at://did:plc:ben/app.ethogram.entry/3kaaa\n',
    'at://did:PLC:ben/app.ethogram.entry/3kaaa',
    'at://did:plc:/app.ethogram.entry/3kaaa',
    'at://did::ben/app.ethogram.entry/3kaaa',
    'at://did:web:example.com%3A8080/app.ethogram.entry/3kaaa',
    'at://ben.example/app.ethogram.entry/3kaaa',
    'at://did:plc:bén/app.ethogram.entry/3kaaa',
    ' at://did:plc:ben/app.ethogram.entry/3kaaa',
    'AT://did:plc:ben/app.ethogram.entry/3kaaa',
    inSpace,
    'https://example.com/a/b/c',
    '',
    null,
  ].map((uri) => ({ uri, record: M.recordOf(uri) }))

  // ---- what may be done to what
  const targets = [
    null,
    {},
    { type: 'account', did: ben, handle: 'ben.example', name: 'Ben Okafor' },
    { type: 'account', did: ben },
    { type: 'account', did: ben, uri: e1 },
    { type: 'account', did: '' },
    { type: 'account' },
    { type: 'entry', did: ben, uri: e1, collection: 'app.ethogram.entry', handle: 'ben.example', name: 'Ben Okafor', label: 'Run 8.4 km' },
    { type: 'entry', did: ben, uri: e2 },
    { type: 'entry', did: mira, uri: e1 },
    { type: 'entry', did: ben },
    { type: 'entry', did: ben, uri: inSpace },
    { type: 'tracker', did: ben, uri: t1, handle: '@ben.example' },
    { type: 'comment', did: mira, uri: c1, name: 'Someone', handle: 'mira.example' },
    { type: 'challenge', did: web, uri: ch1, name: 'Éva' },
    { type: 'folder', did: ben, uri: at(ben, 'folder', '3kfff') },
    { type: 'entry', did: me, uri: at(me, 'entry', '3kmmm') },
    { type: 'account', did: me },
  ]
  const viewers = [
    [me, true],
    [me, false],
    [ben, true],
    ['', true],
    [null, true],
  ]
  // Another app's record, which the index never holds: feedback (web D-61)
  // is userinput.app's and is reported through the same sheet.
  const fb = `at://${ben}/app.userinput.discussion/3kfff`
  const fbReply = `at://${ben}/app.userinput.reply/3kggg`
  const foreign = [
    { type: 'comment', did: ben, uri: fb, collection: 'app.userinput.discussion', name: 'Ben Okafor' },
    { type: 'comment', did: ben, uri: fbReply },
    { type: 'entry', did: ben, uri: `at://${ben}/app.bsky.feed.post/3kppp` },
  ]
  const may = [...targets, ...foreign].flatMap((target) => viewers.map(([viewerDid, moderator]) => ({ target, viewerDid, moderator, can: M.canModerateTarget(target, viewerDid, moderator) })))
  const feedback = [...foreign, { type: 'account', did: ben, uri: fb }, { type: 'comment', did: mira, uri: c1 }, { type: 'comment', did: ben, uri: `${fb}/more` }, { type: 'comment', did: ben }, null].map((subject) => ({ subject, on: M.feedbackSubject(subject) }))
  const subjects = targets.map((target) => ({ target, subject: M.moderationSubject(target) }))

  // ---- what can be hidden, and what a page may ask the index about
  const canHide = [...targets, { type: 'entry', did: null, uri: e1 }, { type: 'entry', did: ben, uri: 'at://ben.example/app.ethogram.entry/3kaaa' }, { type: 'comment', did: mira, uri: c1 }, { type: 'challenge', did: ben, uri: ch1 }, ...foreign].map((subject) => ({ subject, can: M.canHide(subject) }))
  const byHandle = 'at://ben.example/app.ethogram.entry/3kaaa'
  const probes = [
    {},
    { viewerDid: me },
    { viewerDid: me, did: ben },
    { viewerDid: me, did: ben, uris: [e1, t1] },
    { viewerDid: me, did: ben, uris: [e1, e1, ben, t1] },
    { viewerDid: me, did: me, uris: [e1] },
    { viewerDid: me, did: ben, uris: [at(me, 'entry', '3kmmm'), e1] },
    { viewerDid: me, uris: [at(me, 'entry', '3kmmm')] },
    { viewerDid: me, did: ben, uris: [inSpace, e1] },
    { viewerDid: me, uris: [inSpace] },
    { viewerDid: me, did: 'ben.example' },
    { viewerDid: me, did: 'ben.example', uris: [e1] },
    { viewerDid: me, did: ben, uris: [byHandle] },
    { viewerDid: me, uris: [byHandle, e1] },
    { viewerDid: me, did: ben, uris: ['https://example.com/a'] },
    { viewerDid: me, did: ben, uris: ['', null, e1] },
    { viewerDid: null, did: ben, uris: [e1] },
    { viewerDid: '', did: ben, uris: [e1] },
    { did: ben, uris: [e1, c1, ch1] },
    { viewerDid: ben, did: mira, uris: [e1, c1] },
    { viewerDid: me, did: '', uris: [e1] },
    { viewerDid: me, did: web, uris: [ch1] },
    { viewerDid: web, did: ben, uris: [ch1, e1] },
    { viewerDid: me, did: 'did:plc:other', uris: ['at://did:plc:ben'] },
  ].map((ask) => ({ ask, ...M.probeKeys(ask) }))
  const owners = [ben, web, e1, c1, ch1, 'at://did:plc:ben', 'at://did:web:example.com%3A8080/app.ethogram.entry/3kaaa', 'did:plc:ben/odd'].map((key) => ({ key, owner: M.probeOwner(key) }))

  // ---- what stands
  const day = (n, time = '10:00:00+00:00') => `2026-12-${String(n).padStart(2, '0')}T${time}`
  const act = (id, action, more = {}) => ({ id, action, type: 'account', did: ben, uri: null, collection: null, by: me, note: null, reports: {}, at: day(20 + (id % 9)), liftedAt: null, liftedBy: null, ...more })
  const hideE1 = act(1, 'hide', { type: 'entry', uri: e1, collection: 'app.ethogram.entry', reports: { spam: 2, harassment: 1 } })
  const hideT1 = act(2, 'hide', { type: 'tracker', uri: t1, collection: 'app.ethogram.number', note: '  Ads in the name.  ' })
  const hideC1 = act(3, 'hide', { type: 'comment', did: mira, uri: c1, collection: 'app.ethogram.comment', by: 'deleted' })
  const limitBen = act(4, 'limit', { reports: { misleading: 1 } })
  const stopBen = act(5, 'stop')
  const stopMira = act(6, 'stop', { did: mira, at: day(28, '10:00:00.5+00:00') })
  const liftedLimit = act(7, 'limit', { liftedAt: day(29), liftedBy: mira, note: 'A mistake.' })
  const liftedHide = act(8, 'hide', { type: 'entry', uri: e2, collection: 'app.ethogram.entry', liftedAt: day(30), liftedBy: me })
  const dismissBen = act(9, 'dismiss', { reports: { spam: 1, other: 2 } })
  const dismissE2 = act(10, 'dismiss', { type: 'entry', uri: e2, collection: 'app.ethogram.entry', reports: { spam: 1 } })
  const hideE1Again = act(11, 'hide', { type: 'entry', uri: e1, collection: 'app.ethogram.entry' })
  const odd = act(12, 'merge', { type: 'challenge', did: web, uri: ch1 })
  const stopNoDid = act(13, 'stop', { did: '' })
  const hideNoUri = act(14, 'hide', { type: 'entry' })
  const sets = {
    none: [],
    'a hide': [hideE1],
    limited: [limitBen, hideT1],
    stopped: [stopBen, hideE1, hideC1],
    'lifted alone': [liftedLimit, liftedHide],
    'two on one': [hideE1, hideE1Again, limitBen, stopBen],
    'a stop, then a limit listed after': [stopBen, limitBen],
    'others': [stopMira, dismissBen, odd, stopNoDid, hideNoUri, null],
    everything: [hideE1, hideT1, hideC1, limitBen, stopMira, liftedLimit, liftedHide, dismissBen, dismissE2, odd],
  }
  const actions = [hideE1, hideT1, hideC1, limitBen, stopBen, stopMira, liftedLimit, liftedHide, dismissBen, dismissE2, hideE1Again, odd, stopNoDid, hideNoUri]
  const idOf = (a) => (a ? a.id : null)
  const standing = Object.entries(sets).map(([name, list]) => {
    const index = M.standingIndex(list)
    const lists = M.standingLists(list)
    return {
      name,
      ids: list.map(idOf),
      hidden: [...index.hidden].map(([uri, a]) => [uri, a.id]),
      accounts: [...index.accounts].map(([did, a]) => [did, a.id]),
      lists: { accounts: lists.accounts.map(idOf), records: lists.records.map(idOf) },
    }
  })

  // ---- a menu's choices
  const options = [{}, { account: false }, { named: true }, { label: 'Run 8.4 km' }, { account: false, named: true, label: 'Run' }]
  const choices = []
  for (const [name, list] of Object.entries(sets)) {
    const index = M.standingIndex(list)
    for (const target of targets) {
      const state = M.targetState(index, target)
      for (const opts of options) {
        choices.push({ standing: name, target, options: opts, state: { hidden: idOf(state.hidden), level: idOf(state.level) }, choices: M.moderatorChoices(target, index, opts) })
      }
    }
  }
  const unindexed = targets.map((target) => ({ target, choices: M.moderatorChoices(target) }))

  // ---- a moderator's own actions, laid over a list
  const items = [
    { uri: e1, trackerUri: t1, actorDid: ben },
    { uri: e2, trackerUri: t1, actorDid: ben },
    { uri: at(ben, 'entry', '3kzzz'), trackerUri: at(ben, 'list', '3klll'), actorDid: ben },
    { uri: at(mira, 'entry', '3kmir'), trackerUri: at(mira, 'number', '3kmtt'), actorDid: mira },
    { uri: at(me, 'entry', '3kmmm'), trackerUri: at(me, 'number', '3kmet'), actorDid: me },
    { uri: at(web, 'entry', '3kweb'), actorDid: web },
  ]
  const rowsOf = [
    { uri: t1, did: ben },
    { uri: at(ben, 'list', '3klll'), did: ben },
    { uri: at(mira, 'number', '3kmtt'), did: mira },
    { uri: at(web, 'time', '3kwtt'), did: web },
  ]
  const shown = []
  for (const [name, list] of Object.entries(sets)) {
    const index = M.standingIndex(list)
    for (const feed of [true, false]) {
      for (const viewerDid of [null, ben, me]) {
        shown.push({ standing: name, feed, viewerDid, items: M.itemsShown(items, index, { feed, viewerDid }).map((it) => it.uri), trackers: M.trackersShown(rowsOf, index, { feed }).map((r) => r.uri) })
      }
    }
  }
  const shownWithout = { items: M.itemsShown(items, null).map((it) => it.uri), trackers: M.trackersShown(rowsOf, null).map((r) => r.uri) }

  // ---- the words
  const confirms = ['limit', 'stop', 'hide', null].flatMap((action) => people.map((person) => ({ action, person, words: M.confirmWords(action, person) })))
  const done = ['hide', 'show', 'limit', 'unlimit', 'stop', 'unstop', 'dismiss', 'reopen', '', null].flatMap((key) => people.map((person) => ({ key, person, words: M.doneWords(key, person) })))
  // Done already: a limit asked where a stop stands says the stop.
  const already = ['hide', 'show', 'limit', 'unlimit', 'stop', 'unstop', 'dismiss', 'reopen', null].flatMap((key) =>
    [null, stopBen, limitBen, hideE1, { action: 'stop' }, {}].flatMap((action) => people.slice(0, 6).map((person) => ({ key, action: action ? (action.action ?? null) : null, person, words: M.alreadyWords(key, action, person) }))),
  )
  const standingWords = ['hide', 'limit', 'stop', 'dismiss', 'merge', '', null].map((action) => ({ action, words: M.standingWords(action), ofAction: M.standingWords(action ? { action } : null), lift: M.liftWords(action ? { action } : null) }))
  const failures = [
    [null, null, true],
    [null, null, false],
    [503, 'not_configured', true],
    [503, 'not_configured', false],
    [400, 'protected', true],
    [403, 'not_moderator', true],
    [403, null, true],
    [200, 'not_moderator', true],
    [401, null, true],
    [401, 'protected', true],
    [404, 'not_found', true],
    [400, 'invalid', true],
    [400, 'not_indexed', true],
    [500, null, true],
    [503, null, true],
  ].map(([status, code, online]) => ({ status, code, online, words: M.moderationFailure(status == null && code == null ? null : { status: status ?? undefined, code }, { online }) }))
  const counts = [0, 1, 2, 11, 100].map((n) => ({ n, words: M.reportsCount(n) }))

  // ---- the queue
  const report = (id, more) => ({ id, type: 'entry', did: ben, uri: e1, collection: 'app.ethogram.entry', reason: 'spam', details: null, reporter: mira, reporterHandle: 'mira.example', at: day(10 + (id % 9)), ...more })
  const reports = [
    report(41, { details: '  The same link in every check-in.  ' }),
    report(42, { reason: 'harassment', reporter: web, reporterHandle: null }),
    report(43, { at: day(11, '10:00:00.5+00:00') }),
    report(44, { type: 'account', uri: null, collection: null, reason: 'misleading', details: 'Says he is a coach I know.' }),
    report(45, { type: 'account', uri: e2, reason: 'other' }),
    report(46, { type: 'comment', did: null, uri: c1, collection: null, reason: 'weird' }),
    report(47, { type: 'comment', did: null, uri: c1, collection: 'app.ethogram.comment', reason: 'odd', at: day(15) }),
    report(48, { type: 'tracker', uri: t1, collection: null, reason: 'inappropriate', at: day(13) }),
    report(49, { type: 'tracker', did: null, uri: 'not an address', reason: 'spam' }),
    report(50, { type: 'challenge', did: web, uri: ch1, collection: 'app.ethogram.challenge', reason: 'spam', at: '' }),
    report(51, { type: 'challenge', did: web, uri: ch1, collection: 'app.ethogram.challenge', reason: 'other', at: null }),
    report(52, { type: 'entry', uri: e2, reason: 'harassment', at: day(13) }),
    report(53, { type: 'account', did: mira, uri: null, collection: null, reason: 'spam', at: day(13) }),
    report(54, { reason: 'harassment', at: day(11, '10:00:00+00:00') }),
    null,
  ]
  const groups = M.reportGroups(reports)
  const excerpts = [
    null,
    {},
    { title: 'Run', text: 'Deal', day: '2026-12-30', handle: 'ben.example' },
    { title: '  Run  ', text: '' },
    { title: '', text: '  well   run  ' },
    { title: 'Reading', text: 'A very long note about a book that goes on and on, far past what one line of a row can hold before it must be cut somewhere sensible, on a word.' },
    { title: null, text: null },
  ]
  const groupRows = groups.flatMap((g, i) => [
    { key: g.key, person: null, excerpt: null, row: M.groupRow(g) },
    { key: g.key, person: people[2 + (i % 4)], excerpt: excerpts[2 + (i % 4)], row: M.groupRow(g, { person: people[2 + (i % 4)], excerpt: excerpts[2 + (i % 4)] }) },
  ])
  const titles = [null, { type: 'account', did: ben }, { type: 'account', did: ben, uri: e1 }, { type: 'entry', did: ben, uri: e1 }, { type: 'entry', did: ben }, { type: 'comment', did: mira, uri: c1 }, { type: 'tracker', did: ben, uri: t1 }, { type: 'challenge', did: web, uri: ch1 }, { type: 'folder', did: ben, uri: e1 }, { did: ben, uri: e1 }, ...foreign, { type: 'comment', did: mira, uri: c1, collection: 'app.userinput.discussion' }].flatMap((subject) =>
    people.slice(0, 6).map((person) => ({ subject, person, title: M.subjectTitle(subject, person) })),
  )
  const excerptLines = excerpts.flatMap((excerpt) => [undefined, 280, 20].map((max) => ({ excerpt, max: max ?? null, line: max === undefined ? M.excerptLine(excerpt) : M.excerptLine(excerpt, max) })))
  const reportLines = reports.filter(Boolean).slice(0, 6).flatMap((r, i) => [
    { id: r.id, reporter: null, day: '', line: M.reportLine(r, null) },
    { id: r.id, reporter: people[2 + (i % 5)], day: '30 Dec', line: M.reportLine(r, people[2 + (i % 5)], '30 Dec') },
  ])
  const logRows = actions.flatMap((a, i) => [
    { id: a.id, person: null, by: null, day: '', liftedDay: '', row: M.logRow(a) },
    { id: a.id, person: people[2 + (i % 5)], by: people[(i + 3) % people.length], day: '30 Dec', liftedDay: i % 2 ? '31 Dec' : '', row: M.logRow(a, { person: people[2 + (i % 5)], by: people[(i + 3) % people.length], day: '30 Dec', liftedDay: i % 2 ? '31 Dec' : '' }) },
  ])

  return {
    generator: GENERATOR,
    source: 'src/utils/moderator.js',
    constants: {
      actions: M.MOD_ACTIONS,
      recordTypes: M.MOD_RECORD_TYPES,
      row: M.MOD_ROW,
      words: M.MOD_WORDS,
      undoOf: M.UNDO_OF,
      views: M.MOD_VIEWS,
      reasons: M.REASON_WORDS,
      empty: M.MOD_EMPTY,
      note: M.MOD_NOTE,
      indexedPrefix: M.INDEXED_PREFIX,
      feedbackElsewhere: M.FEEDBACK_ELSEWHERE,
    },
    people,
    addresses,
    may,
    subjects,
    canHide,
    feedback,
    probes,
    owners,
    actions,
    standing,
    choices,
    unindexed,
    items,
    trackers: rowsOf,
    shown,
    shownWithout,
    confirms,
    done,
    already,
    standingWords,
    failures,
    counts,
    reports: reports.filter(Boolean),
    groups: groups.map((g) => ({ key: g.key, subject: g.subject, count: g.count, reasons: g.reasons, reports: g.reports.map((r) => r.id), latest: g.latest, reasonsLine: M.reasonsLine(g) })),
    noGroup: { reasonsLine: M.reasonsLine(null), groups: M.reportGroups() },
    groupRows,
    titles,
    excerptLines,
    reportLines,
    logRows,
  }
}

/**
 * What trackerGlyph.js, emojiSearch.js, trackerForm.js, firstRun.js and
 * groups.js say of a tracker's emoji (D-37), for TrackerGlyphTests and the
 * form and first-run suites: an oracle, each row the JS's own answer.
 */
async function trackerMarks({ G, M, P, presetFields, presetNow }) {
  const ES = await mod('src/utils/emojiSearch.js')
  const L = await mod('src/utils/library.js')
  const TF = await mod('src/utils/trackerForm.js')
  const FR = await mod('src/utils/firstRun.js')
  const FI = await mod('src/utils/firstRunIdeas.js')
  const GR = await mod('src/utils/groups.js')
  const K = await mod('src/constants/kinds.js')

  const row = (substrate, value, kind) => {
    const t = { substrate, value }
    return { substrate: substrate ?? null, value, kind: kind ?? null, glyph: G.glyphNameFor(t, { kind }), emoji: G.emojiFor(t, { kind }) }
  }

  // The two pickers' words and small rules (src/utils/pickers.js).
  const PK = await mod('src/utils/pickers.js')
  const noteOf = (query, limit) => {
    const found = limit === undefined ? ES.searchEmojis(query) : ES.searchEmojis(query, limit)
    return { query, limit: limit ?? null, total: found.total, shown: found.emojis.length, first: found.emojis.slice(0, 3), note: PK.searchNote(query, found) }
  }
  const pickerNames = ['Guitar', '  Morning run ', '', '   ', 'Water', 'Read 20 pages', 'Zzzq', 'Sleep · how long I slept']
  const pickers = {
    suggestions: PK.EMOJI_SUGGESTIONS,
    notes: [
      ...['', '   ', 'guitar', ' qqzz ', 'face', 'a', 'run', '🎸', 'heart red', "don't", 'ZZZ', 'e'].map((q) => noteOf(q)),
      ...[20, 5, 1].map((limit) => noteOf('face', limit)),
    ],
    groups: ['', 'PenLine', '🎸', '🏃', '🥦', '⏰', '🐕', '🇯🇵', '❤️', '😀', '✈️', '🏃🏽‍♀️', '🔣', '🎬', '📚'].map((e) => [e, PK.emojiGroupOf(e)]),
    headings: pickerNames.map((n) => [n, PK.suggestedHeading(n)]),
    suggested: pickerNames.map((n) => [n, ES.suggestEmojis(n, PK.EMOJI_SUGGESTIONS)]),
    use: ['🎸', '', '🏃🏽‍♀️'].map((e) => [e, PK.useEmojiWords(e)]),
    presets: PK.PRESET_COLOURS,
    hexError: PK.HEX_ERROR,
    adjusted: ['#C2267A', '#FFFFFF', '#000000', '#FF0000', '#808080', '#909090', '#D98A00', '#d98a00', 'd98a00', '#4B8F3A', '#0096F0', 'brick', '', '#12'].map((c) => [c, PK.adjustedNote(c)]),
  }

  // Every substrate by every input method by every card kind, under a name
  // no rule reads: the order after the name (the plug aside).
  const substrates = [null, 'number', 'time', 'list', 'dataset', 'game', 'project']
  const inputs = [null, 'toggle', 'counter', 'value', 'timer', 'rating', 'clock', 'note', 'composer', 'choice', 'form', 'scorecard', 'other']
  const kinds = [null, 'yesno', 'count', 'amount', 'rating', 'note', 'choice', 'workout', 'time', 'game', 'project', 'other']
  const gridName = 'Thing'
  if (G.glyphForName(gridName)) throw new Error(`"${gridName}" picks a glyph: the grid needs a name no rule reads`)
  const grid = { substrates, inputs, kinds, name: gridName, glyphs: [], emojis: [] }
  for (const substrate of substrates)
    for (const input of inputs)
      for (const kind of kinds) {
        const r = row(substrate ?? undefined, input ? { name: gridName, inputMethod: input } : { name: gridName }, kind ?? undefined)
        grid.glyphs.push(r.glyph)
        grid.emojis.push(r.emoji)
      }

  // What an `icon` field may hold.
  const icons = [
    '🎸', ' 🎸 ', '🎸🎹', '🎸 guitar', 'guitar 🎸', 'x🎸', 'PenLine', 'run', '', '   ', '🏃🏽‍♀️', '🏃‍♀️', '👨‍👩‍👧‍👦', '🏋️', '🏋', '⚖️', '⚖', '⏱️',
    '🇯🇵', '🇯', '🇯🇵🇫🇷', '1️⃣', '1⃣', '#️⃣', '*️⃣', '1', '#', '*', '12', '❤️', '❤', '☮️', '©', '©️', '™', '🫠', '🧑🏿‍🚀', '🏴‍☠️', '🏴󠁧󠁢󠁳󠁣󠁴󠁿',
    '\uFE0F🏃', '\u200D🏃', '🏃\u200D', '🏃\uFE0F\uFE0F', 'é', '😀😀😀😀', '🎸'.repeat(40), '🏃' + '\u0301'.repeat(40), '♀', '♀️', '🔢', '🅰️', 'Ⓜ️', '〰️', '0️⃣9',
  ]

  const subjects = []
  // Every preset as the tracker it makes.
  for (const [id, p] of Object.entries(presetFields)) subjects.push({ from: `preset:${id}`, ...row(p.substrate, p.metric) })
  // check-tracker-models' sixteen.
  for (const t of M.trackers) subjects.push({ from: `models:${t.value?.name}`, ...row(K.substrateOf(t), t.value) })
  // Its own emoji, whatever else it says.
  for (const icon of icons) subjects.push({ from: 'icon', ...row('number', { name: 'Evening jog', inputMethod: 'toggle', icon }) })
  for (const icon of ['🎸', 'PenLine', ''])
    for (const substrate of ['time', 'dataset', undefined]) subjects.push({ from: 'icon', ...row(substrate, { name: gridName, icon }) })
  // A word in its name.
  const names = [
    'Evening jog', 'Run', 'Water', 'Mood', 'Morning stretch', 'Lift weights', 'Garden', 'Read', 'Reading list', 'Meditate', 'Weight',
    'Sleep', 'Chess club', 'Movie night', 'Films', 'Books', 'Guitar practice', 'Cycling', 'Swim', 'Steps', 'Coffee', '', '  ',
  ]
  for (const name of names)
    for (const [substrate, inputMethod] of [['number', 'value'], ['list', 'note'], ['time', undefined]])
      subjects.push({ from: 'name', ...row(substrate, inputMethod ? { name, inputMethod } : { name }) })
  // A workout, by its sport.
  for (const sport of ['run', 'ride', 'swim', 'walk', 'hike', 'row', 'ski', undefined])
    for (const substrate of ['dataset', undefined, 'number'])
      for (const name of [gridName, 'Evening jog', 'Water'])
        for (const icon of [undefined, '🎸']) {
          const value = { name, entryMode: 'workout', inputMethod: 'form' }
          if (sport) value.sport = sport
          if (icon) value.icon = icon
          subjects.push({ from: 'workout', ...row(substrate, value) })
          subjects.push({ from: 'workout', ...row(substrate, value, 'workout') })
        }
  // Books and Films, and anything else that logs itself. Coffee is the web's alone (I-184).
  for (const id of L.LIBRARY_IDS.filter((x) => x !== 'coffee'))
    for (const name of [L.libraryById(id).name, gridName, 'Evening jog'])
      for (const icon of [undefined, '🎸']) {
        const value = { name, inputMethod: 'value', connection: L.libraryConnection(id) }
        if (icon) value.icon = icon
        subjects.push({ from: `library:${id}`, ...row('number', value) })
      }
  for (const substrate of ['number', 'list', 'time'])
    for (const inputMethod of ['value', 'counter', undefined]) {
      const value = { name: gridName, connection: { collection: 'app.bsky.feed.post', metric: 'count' } }
      if (inputMethod) value.inputMethod = inputMethod
      subjects.push({ from: 'connected', ...row(substrate, value) })
      subjects.push({ from: 'connected', ...row(substrate, value, 'amount') })
    }
  subjects.push({ from: 'nothing', ...row(undefined, {}) })

  // What a name's own words name.
  const texts = [
    'Guitar practice', 'Guitar', 'Water', 'Morning run', 'Read a book', 'Coffee', 'Thing', '', 'the of and', 'Work', 'Workout', 'Sleep well',
    'Walk the dog', 'Piano and violin', 'Call mum', 'Bluesky posts', 'Yoga', 'Vitamins', 'Floss', 'No sugar', 'Screen time', 'Chess',
  ]

  // New tracker: what stops it, and the emoji a template brings.
  const blank = TF.pickKind(null, 'yesno')
  const draft = (over) => ({ ...blank, name: 'Guitar', ...over })
  const blocker = [
    { name: 'no name, no emoji', draft: draft({ name: '' }) },
    { name: 'a name, no emoji', draft: draft({}) },
    { name: 'a name and an emoji', draft: draft({ icon: '🎸' }) },
    { name: 'a legacy icon name', draft: draft({ icon: 'PenLine' }) },
    { name: 'spaces around the emoji', draft: draft({ icon: ' 🎸 ' }) },
    { name: 'words before the emoji', draft: draft({ icon: 'x🎸' }) },
  ].map(({ name, draft: d }) => ({
    name,
    icon: d.icon ?? '',
    draftName: d.name,
    create: TF.createBlocker(d),
    createWithoutEmoji: TF.createBlocker(d, { emoji: false }),
    settings: TF.settingsBlocker(d),
  }))

  // The picks, in order, each from the draft the last one left: [step, the draft's icon after it].
  const walk = (steps, start = null) => {
    let d = start
    return steps.map(([what, arg]) => {
      if (what === 'kind') d = TF.pickKind(d, arg)
      else if (what === 'sport') d = TF.pickSport(d, arg, { system: 'metric' })
      else if (what === 'icon') d = { ...d, icon: arg }
      else if (what === 'name') d = { ...d, name: arg }
      else throw new Error(`unknown step ${what}`)
      return { step: [what, arg], icon: d.icon ?? '', name: d.name ?? '', kind: TF.kindOf(d) ?? null }
    })
  }
  const seeds = [
    [['kind', 'workout'], ['sport', 'run'], ['sport', 'ride'], ['kind', 'yesno']],
    [['kind', 'workout'], ['sport', 'swim'], ['icon', '🎸'], ['sport', 'hike'], ['kind', 'books'], ['kind', 'amount']],
    [['kind', 'books'], ['kind', 'films'], ['kind', 'workout'], ['sport', 'row'], ['kind', 'auto']],
    [['kind', 'films'], ['icon', '🍿'], ['kind', 'books'], ['kind', 'workout'], ['sport', 'walk']],
    [['icon', '🎸'], ['kind', 'workout'], ['sport', 'run'], ['kind', 'books'], ['kind', 'yesno']],
    [['kind', 'workout'], ['sport', 'run'], ['icon', '🚴'], ['sport', 'swim'], ['icon', 'PenLine'], ['sport', 'walk']],
    [['kind', 'books'], ['icon', '📚'], ['kind', 'films'], ['icon', ' 🎬 '], ['kind', 'books']],
    [['kind', 'amount'], ['icon', '🏃'], ['kind', 'workout'], ['sport', 'ride'], ['kind', 'time']],
  ].map((steps) => walk(steps, blank))

  // First run: the emoji every idea's tracker starts with.
  const index = FI.ideaIndex()
  const ideaRows = [...index.values()].filter((idea) => !onWebOnly(idea.preset)).map((idea) => {
    const [item] = FR.seedItemsFor([idea], {}, { now: presetNow })
    return { id: idea.id, label: idea.label, presetIcon: idea.preset?.icon ?? null, icon: item?.fields?.icon ?? null }
  })
  const typed = ['guitar practice', 'Call mum', 'thing', 'floss', 'Walk the dog', 'no sugar', '  yoga  ', 'café', 'x', '🎸 band', 'Read']
  const typedRows = typed.map((text) => {
    const idea = FI.customIdea(text)
    const [item] = idea ? FR.seedItemsFor([idea], {}, { now: presetNow }) : []
    return { text, id: idea?.id ?? null, label: idea?.label ?? null, icon: item?.fields?.icon ?? null, color: item?.fields?.color ?? null }
  })

  // The mark a name's own words ask for (D-77), and the colour that goes with an emoji.
  const TM = await mod('src/utils/trackerMark.js')
  const ON = await mod('src/constants/onboardingPresets.js')
  const named = [
    ...Object.values(ON.PRESETS).map((p) => p.name),
    ...texts, ...typed, ...names,
    'Morning run', 'Running', 'Runs', 'Couch to 5k', 'Walk the dog', 'Dog walks', 'Water the plants', 'Water the garden', 'WATER!!', 'Blood pressure',
    'Café visits', 'CAFÉ', 'Mum’s phone call', "Mum's phone call", 'Push-ups', 'Pushups', 'push ups', 'No phone in bed', 'To-do list', 'Lie-in', 'One-on-one',
    'Photos', 'Tomatoes', 'Babies', 'Planes', 'Trains', 'Training', 'Dishes', 'Swimming', 'Jogged', 'Scarf', 'Team', 'Catering', 'Begin',
    'Morning', 'Time', 'Work', 'The', '日本語', '12', '!?', 'Zorbing',
  ]
  const marks = [...new Set(named)].map((name) => [name, TM.wordMark(name)?.emoji ?? null, TM.wordMark(name)?.color ?? null])
  const everyEmoji = (await mod('src/constants/emojis.js')).ALL_EMOJIS.map(([e]) => e)
  const markColours = [...everyEmoji.filter((_, i) => i % 9 === 0), '', 'x', '❤'].map((e) => [e, TM.colourForEmoji(e)])

  // A challenge's row.
  const challenge = []
  for (const type of ['streak', 'reach', 'range', 'limit', undefined])
    for (const trackerEmoji of ['🎸', '', null]) challenge.push({ type: type ?? null, trackerEmoji, emoji: GR.challengeEmoji(type ? { goal: { type } } : {}, trackerEmoji) })
  challenge.push({ type: null, trackerEmoji: '🎸', emoji: GR.challengeEmoji(null, '🎸'), noChallenge: true })

  return {
    generator: GENERATOR,
    source:
      'src/utils/trackerGlyph.js (GLYPH_EMOJI, SPORT_EMOJI, TROPHY_EMOJI, emojiOf, emojiFor, glyphNameFor), emojiSearch.js (suggestEmojis), ' +
      'trackerForm.js (EMOJI_BLOCKER, createBlocker, settingsBlocker, pickKind, pickSport), firstRun.js#seedItemsFor over firstRunIdeas.js, ' +
      'trackerMark.js (wordMark, colourForEmoji), groups.js#challengeEmoji',
    // The cup is Coffee's (I-184).
    glyphEmoji: Object.fromEntries(Object.entries(G.GLYPH_EMOJI).filter(([glyph]) => glyph !== 'cup')),
    sportEmoji: G.SPORT_EMOJI,
    trophyEmoji: G.TROPHY_EMOJI,
    emojiOf: icons.map((icon) => [icon, G.emojiOf(icon)]),
    grid,
    subjects,
    words: texts.map((text) => ({ text, suggested: ES.suggestEmojis(text, 12) })),
    emojiBlocker: TF.EMOJI_BLOCKER,
    pickers,
    blocker,
    seeds,
    ideas: ideaRows,
    typed: typedRows,
    marks,
    markColours,
    challenge,
  }
}

/**
 * Fixtures/add-sheet.json: what src/utils/addSheet.js answers (D-76), for
 * AddSheetTests. In the utc part, since oneTap.js reads the clock.
 */
async function addSheet(now, variants) {
  const A = await mod('src/utils/addSheet.js')
  const { libraryConnection } = await mod('src/utils/library.js')
  const today = '2026-10-18'
  const t = (substrate, name, value = {}, more = {}) => ({ substrate, value: { ...(name === null ? {} : { name }), ...value }, ...more })
  const trackers = {
    water: t('number', 'Water', { inputMethod: 'counter', unit: 'glasses' }),
    millilitres: t('number', 'Water, ml', { inputMethod: 'counter', unit: 'ml', entry: { step: 250 } }),
    halves: t('number', 'Coffee', { inputMethod: 'counter', scale: 1, entry: { step: 0.5 } }),
    stretch: t('number', 'Stretch', { inputMethod: 'toggle' }),
    unnamed: t('number', null, { inputMethod: 'toggle' }),
    emptyName: t('number', '', { inputMethod: 'counter' }),
    run: t('number', 'Run', { inputMethod: 'value', unit: 'km', scale: 1 }),
    mood: t('number', 'Mood', { inputMethod: 'rating' }),
    reading: t('time', 'Reading', { inputMethod: 'clock' }),
    readingPast: t('time', 'Reading', { inputMethod: 'clock' }, { overLimit: 10 }),
    garden: t('list', 'Garden log', { inputMethod: 'note' }),
    lunch: t('list', 'Lunch', { inputMethod: 'choice', vocabulary: ['Out', 'In'] }),
    lifts: t('dataset', 'Strength', { inputMethod: 'form', fields: [{ key: 'reps', label: 'Reps', type: 'number' }] }),
    darts: t('game', 'Darts', { inputMethod: 'scorecard' }),
    shed: t('project', 'Shed', { milestones: [] }),
    songs: t('number', 'Songs', { inputMethod: 'value', connection: { collection: 'fm.teal.feed.play', metric: 'count' } }),
    books: t('number', 'Books', { inputMethod: 'value', connection: libraryConnection('books') }),
    films: t('number', 'Films', { inputMethod: 'value', connection: libraryConnection('films') }),
    old: t('number', 'Old', { inputMethod: 'toggle', archivedAt: '2026-01-01T00:00:00.000Z' }),
    past: t('number', 'Past', { inputMethod: 'toggle' }, { overLimit: 10 }),
  }
  for (const [key, one] of Object.entries(trackers)) Object.assign(one, { uri: `at://did:plc:me/app.ethogram.${one.substrate}/${key}`, rkey: key })
  const e = (key, date, value) => ({
    uri: `at://did:plc:me/app.ethogram.entry/${key}-${date}`,
    rkey: `${key}-${date}`,
    value: { tracker: trackers[key].uri, date, ...(value === undefined ? {} : { value }) },
  })
  const clock = (key) => (key ? { trackerUri: trackers[key].uri, startedAt: '2026-10-18T19:00:00.000Z' } : null)

  // One tracker at a time: with nothing, a 0, a 1 and a 7 today, with
  // yesterday's alone, and with a clock running here or elsewhere.
  const presses = []
  for (const key of Object.keys(trackers)) {
    const hasValue = !['garden', 'lunch', 'lifts', 'darts', 'shed'].includes(key)
    const days = [null, ...(hasValue ? [[today, 0], [today, 1], [today, 7]] : [[today]]), ['2026-10-17', 1]]
    const runs = trackers[key].substrate === 'time' ? [null, key, key === 'reading' ? 'readingPast' : 'reading'] : [null]
    for (const day of days) {
      for (const running of runs) {
        const entries = day ? [e(key, ...day)] : []
        const [tile = null] = A.addTiles({ trackers: [trackers[key]], entriesByTracker: { [trackers[key].uri]: entries }, running: clock(running), now })
        presses.push({ tracker: key, entries, running, tile, atOnce: A.logsAtOnce(tile) })
      }
    }
  }

  const list = ['run', 'mood', 'water', 'stretch', 'reading', 'garden', 'shed', 'songs', 'books', 'darts', 'lifts']
  const config = { checkins: [{ id: 'evening', trackers: ['stretch', 'garden', 'water', 'stretch'].map((k) => trackers[k].uri) }, { id: 'late', trackers: [trackers.water.uri, trackers.mood.uri, 'at://gone'] }] }
  const logged = ['stretch:1', 'water:5', 'run:30', 'reading:1200', 'darts'].map((w) => w.split(':'))
  const entriesByTracker = Object.fromEntries(logged.map(([k, v]) => [trackers[k].uri, [e(k, today, v === undefined ? undefined : Number(v))]]))
  const keyOf = (uri) => Object.keys(trackers).find((k) => trackers[k].uri === uri)
  const drawn = (input) => {
    const tiles = A.addTiles({ trackers: list.map((k) => trackers[k]), now, ...input })
    return { tiles: tiles.map((x) => keyOf(x.uri)), withMore: A.shownTiles(tiles, true).length, without: A.shownTiles(tiles, false).length }
  }
  const order = ['stretch', 'garden', 'water', 'run']
  const orders = [
    { checkins: false, logged: false, order: [], ...drawn({}) },
    { checkins: true, logged: false, order: [], ...drawn({ config: { value: config } }) },
    { checkins: true, logged: true, order: [], ...drawn({ config: { value: config }, entriesByTracker }) },
    { checkins: false, logged: true, order: [], ...drawn({ entriesByTracker }) },
    { checkins: true, logged: true, order, ...drawn({ config: { value: config }, entriesByTracker, order: order.map((k) => trackers[k].uri) }) },
  ]

  const tileOf = (key) => A.addTiles({ trackers: [trackers[key]], now })[0]
  const words = [
    ...['water', 'millilitres', 'halves'].flatMap((key) => [0, 1, 5, 10, 15, 1250].map((total) => [key, total])),
    ['emptyName', 3],
    ['stretch', null],
    ['unnamed', null],
  ].map(([key, total]) => ({ tracker: key, total, words: A.loggedWords(tileOf(key), trackers[key], total) }))

  const undo = []
  for (const key of ['water', 'millilitres', 'stretch', 'run', 'reading']) {
    for (const before of [null, 0, 1, 250]) for (const at of [null, 0, 1, 2, 250, 251, 500]) undo.push({ tracker: key, before, now: at, undo: A.undoFor(tileOf(key), { before, now: at }) })
  }

  const starts = (at) => A.startItems(at).filter(({ id }) => id !== 'feedback').map(({ id, label }) => [id, label])
  const accounts = {}
  for (const [key, { snapshot: s }] of Object.entries(variants)) {
    accounts[key] = A.addTiles({ trackers: s.trackers, entriesByTracker: s.entriesByTracker, config: s.checkins, running: s.runningTimer || null, now })
  }
  return {
    generator: GENERATOR,
    source: 'src/utils/addSheet.js#addTiles, shownTiles, logsAtOnce, loggedWords, undoFor, startItems, ADD_WORDS',
    zone: 'UTC',
    now: now.toISOString(),
    words: A.ADD_WORDS,
    // Send feedback is left out: the app has no feedback board (00, I-161, I-191).
    starts: { own: starts({ groups: true, own: true }), groups: starts({ groups: true }), none: starts() },
    trackers,
    presses,
    orders: { trackers: list, config, entriesByTracker, rows: orders },
    logged: words,
    undo,
    accounts,
  }
}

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
    // D-76: the tab bar's plus, over made-up trackers and these accounts.
    [`${FIXTURES}/add-sheet.json`]: await addSheet(now, variants),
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

// ---------------------------------------------------------------- the routes part

// 09 §5 (C-149, C-178): the workout files the Swift route and file suites
// read, and what the JS makes of them. Runs under TZ=Europe/London, as
// check-routes and check-workout-import pin it.

const WORKOUT_FILES = `${FIXTURES}/WorkoutFiles`
const SAMPLE_DIR = 'scripts/preview/fixtures'
const SAMPLES = ['run-morning.gpx', 'run-archive.gpx', 'rides.fit', 'broken.gpx']
// The tracker's routes setting each answer is read for: [key, routes].
const ROUTE_SETTINGS = [
  ['off', null],
  ['public', 'public'],
  ['private', 'private'],
]

// The verbatim copies of the benches' builders (C-149). Each block is the
// script's lines from the one starting `first` (found once) up to the first
// line after it starting `next`, less the blank lines before that one, and
// must equal the copy's lines between its nth BEGIN and END markers.
const VERBATIM = {
  'ios/Tools/routes-fixture.mjs': [
    { script: 'scripts/check-routes.mjs', first: 'const EARTH = 6371008.8', next: '// ---- the record ' },
    { script: 'scripts/check-routes.mjs', first: '// The FIT file: a run then a ride', next: "group('parseFit:" },
  ],
  'ios/Tools/workout-import-fixture.mjs': [{ script: 'scripts/check-workout-import.mjs', first: 'const EARTH = 6371008.8', next: '// Every time a point carried' }],
}

function verbatimBlocks(copyPath) {
  const blocks = VERBATIM[copyPath]
  const copy = readFileSync(join(ROOT, copyPath), 'utf8').split('\n')
  const pairs = []
  for (let i = 0; i < copy.length; i++) {
    if (!copy[i].startsWith('// ---- BEGIN verbatim')) continue
    const end = copy.findIndex((l, j) => j > i && l.startsWith('// ---- END verbatim'))
    if (end < 0) throw new Error(`${copyPath}: a BEGIN verbatim line with no END`)
    pairs.push(copy.slice(i + 1, end).join('\n'))
    i = end
  }
  if (pairs.length !== blocks.length) throw new Error(`${copyPath} holds ${pairs.length} verbatim blocks, not ${blocks.length}`)
  return blocks.map((b, k) => {
    const script = readFileSync(join(ROOT, b.script), 'utf8').split('\n')
    const starts = script.flatMap((l, i) => (l.startsWith(b.first) ? [i] : []))
    const next = starts.length === 1 ? script.findIndex((l, i) => i > starts[0] && l.startsWith(b.next)) : -1
    if (next < 0) throw new Error(`${b.script}: the block from \`${b.first}\` to the line before \`${b.next}\` was not found (once); re-copy it into ${copyPath}`)
    let last = next - 1
    while (last > starts[0] && !script[last].trim()) last--
    const text = script.slice(starts[0], last + 1).join('\n')
    if (text !== pairs[k]) throw new Error(`${copyPath} is no longer a verbatim copy of ${b.script} lines ${starts[0] + 1}–${last + 1}: re-copy the block and its line range`)
    return { script: b.script, from: starts[0] + 1, to: last + 1, text }
  })
}

// An expression a bench writes inside a group (not a module-level builder),
// evaluated as it stands: the script must still hold its exact text.
function benchExpr(scriptPath, expr, scope) {
  const text = readFileSync(join(ROOT, scriptPath), 'utf8')
  if (!text.includes(expr)) throw new Error(`${scriptPath} no longer holds \`${expr}\`: update the routes part of ${GENERATOR}`)
  return new Function(...Object.keys(scope), `return (${expr})`)(...Object.values(scope))
}

// 09 §5.2.3's spec (the spec pass's v3c.mjs): a run of 6 records 10 s apart
// from 2026-10-20T07:00:00Z, then a ride of 4 from 07:10, two laps, two
// sessions and the activity.
const T09 = (s) => new Date(Date.parse('2026-10-20T07:00:00Z') + s * 1000).toISOString()
const SPEC09 = {
  fileId: { type: 4, manufacturer: 1, product: 3121, serialNumber: 3141592653, timeCreated: T09(-60) },
  records: [
    ...Array.from({ length: 6 }, (_, i) => ({ time: T09(i * 10), lat: 51.5 + i * 0.0003, lon: -0.1, ele: 12 + i, hr: 140 + i, cad: 84, frac: 0.5, dist: i * 33.4, speed: 3.34 })),
    ...Array.from({ length: 4 }, (_, i) => ({ time: T09(600 + i * 10), lat: 51.6 + i * 0.001, lon: -0.2, ele: 30, hr: 120, cad: 88, dist: i * 111.2, speed: 11.12 })),
  ],
  laps: [
    { start: T09(0), time: T09(50), elapsed: 50, timer: 50, distance: 167 },
    { start: T09(600), time: T09(630), elapsed: 30, timer: 30, distance: 333.6 },
  ],
  sessions: [
    { start: T09(0), time: T09(50), sport: 1, elapsed: 50, timer: 49.5, distance: 167, calories: 12, hr: 142, hrMax: 145, cadence: 84, frac: 0.5, ascent: 5 },
    { start: T09(600), time: T09(630), sport: 2, elapsed: 30, timer: 30, distance: 333.6, calories: 9, hr: 120, hrMax: 121, cadence: 88, ascent: 0 },
  ],
  activity: { time: T09(640), sessions: 2 },
}

// 09 §5.2.4's hand-built files (the adversarial passes' fitraw.mjs): FIT
// messages written byte by byte, a 14-byte header and both CRCs.
const ROUTE_RAW = (() => {
  const CRC_TABLE = [0x0000, 0xcc01, 0xd801, 0x1400, 0xf001, 0x3c00, 0x2800, 0xe401, 0xa001, 0x6c00, 0x7800, 0xb401, 0x5000, 0x9c01, 0x8801, 0x4400]
  const crc = (u8, from = 0, to = u8.length) => {
    let c = 0
    for (let i = from; i < to; i++) {
      const b = u8[i]
      let t = CRC_TABLE[c & 0xf]
      c = (c >> 4) & 0x0fff
      c = c ^ t ^ CRC_TABLE[b & 0xf]
      t = CRC_TABLE[c & 0xf]
      c = (c >> 4) & 0x0fff
      c = c ^ t ^ CRC_TABLE[(b >> 4) & 0xf]
    }
    return c
  }
  const bytesOf = (size, set) => {
    const v = new DataView(new ArrayBuffer(size))
    set(v)
    return [...new Uint8Array(v.buffer)]
  }
  // A definition message: local, global, little endian, [[field, size, base type]].
  const def = (local, global, fields) => {
    const out = [0x40 | local, 0, 0, global & 0xff, global >> 8, fields.length]
    for (const [n, s, b] of fields) out.push(n, s, b)
    return out
  }
  const u32 = (v) => bytesOf(4, (d) => d.setUint32(0, v >>> 0, true))
  const s32 = (v) => bytesOf(4, (d) => d.setInt32(0, v, true))
  const f64 = (v) => bytesOf(8, (d) => d.setFloat64(0, v, true))
  const f32 = (v) => bytesOf(4, (d) => d.setFloat32(0, v, true))
  const file = (data) => {
    const hs = 14
    const out = new Uint8Array(hs + data.length + 2)
    const v = new DataView(out.buffer)
    out[0] = hs
    out[1] = 0x20
    v.setUint16(2, 2132, true)
    v.setUint32(4, data.length, true)
    out.set([0x2e, 0x46, 0x49, 0x54], 8)
    v.setUint16(12, crc(out, 0, 12), true)
    out.set(data, hs)
    v.setUint16(hs + data.length, crc(out, 0, hs + data.length), true)
    return out
  }
  const SEMI = 180 / 2 ** 31
  const pos = (lat, lon) => [...s32(Math.round(lat / SEMI)), ...s32(Math.round(lon / SEMI))]
  // FIT seconds of 2026-10-20T07:00:00Z (1161414000; t0 % 32 = 16).
  const t0 = Math.round(Date.parse('2026-10-20T07:00:00Z') / 1000) - 631065600
  const recDef = def(1, 20, [
    [253, 4, 0x86],
    [0, 4, 0x85],
    [1, 4, 0x85],
  ])
  const rec = (t, lat, lon) => [1, ...u32(t), ...pos(lat, lon)]
  const two = [...recDef, ...rec(t0, 51.5, -0.1), ...rec(t0 + 10, 51.501, -0.1)]
  const compressed = (a, b) => [
    ...def(0, 20, [
      [253, 8, 9],
      [0, 4, 0x85],
      [1, 4, 0x85],
    ]),
    0,
    ...f64(t0 + 0.25),
    ...pos(51.5, -0.1),
    ...def(1, 20, [
      [0, 4, 0x85],
      [1, 4, 0x85],
    ]),
    0x80 | (1 << 5) | a,
    ...pos(51.501, -0.1),
    0x80 | (1 << 5) | b,
    ...pos(51.502, -0.1),
  ]
  const ses = (fields, values) => [...def(5, 18, fields), 5, ...values]
  return {
    crc,
    files: [
      ['raw-session-start-1e300.fit', file([...two, ...ses([[2, 8, 9], [7, 4, 0x86], [5, 1, 0]], [...f64(1e300), ...u32(20000), 1])]), 'two records, then a session whose float64 start_time is 1e300 (f3.mjs)'],
      ['raw-session-elapsed-1e13.fit', file([...two, ...ses([[2, 8, 9], [7, 8, 9], [5, 1, 0]], [...f64(t0), ...f64(1e13 * 1000), 1])]), 'two records, then a session starting t0 with a float64 total_elapsed_time of 1e13 s (f4.mjs)'],
      ['raw-fileid-created-1e300.fit', file([...def(0, 0, [[4, 8, 9]]), 0, ...f64(1e300)]), 'a file_id alone whose float64 time_created is 1e300 (f3.mjs)'],
      ['raw-activity-3e38.fit', file([...two, ...def(6, 34, [[253, 4, 8]]), 6, ...f32(3e38)]), 'two records, then an activity whose float32 timestamp is 3e38 (f3.mjs)'],
      ['raw-session-start-3e11.fit', file([...two, ...ses([[2, 8, 9], [7, 8, 9], [5, 1, 0]], [...f64(3e11), ...f64(1000 * 1000), 1])]), 'two records, then a session (run) whose float64 start_time is 3e11 with a float64 elapsed of 1000 s (f4.mjs)'],
      ['raw-session-elapsed-minus-1e11.fit', file([...two, ...ses([[2, 4, 0x86], [7, 8, 9], [5, 1, 0], [9, 4, 0x86]], [...u32(t0), ...f64(-1e11 * 1000), 1, ...u32(500000)])]), 'two records, then a session (run, start t0, 5000 m) whose float64 elapsed is -1e11 s (f6.mjs)'],
      ['raw-compressed-5-12.fit', file(compressed(5, 12)), 'a record with a float64 timestamp t0 + 0.25, then two compressed records, offsets 5 and 12 (c5.mjs)'],
      ['raw-compressed-0-7.fit', file(compressed(0, 7)), 'the same, offsets 0 and 7 (c5.mjs)'],
      ['raw-compressed-16-23.fit', file(compressed(16, 23)), 'the same, offsets 16 and 23 (c5.mjs)'],
      ['raw-untimed-session-ts-1e300.fit', file([...two, ...ses([[253, 8, 9], [5, 1, 0]], [...f64(1e300), 1])]), 'two records, then an untimed session (run) whose float64 timestamp is 1e300 (e2.mjs)'],
      ['raw-untimed-session-ts-3e11.fit', file([...two, ...ses([[253, 8, 9], [5, 1, 0]], [...f64(3e11), 1])]), 'two records, then an untimed session (run) whose float64 timestamp is 3e11 (e2.mjs, c5.mjs)'],
      ['raw-lap-1e300.fit', file([...two, ...def(4, 19, [[2, 8, 9], [253, 8, 9]]), 4, ...f64(1e300), ...f64(1e300), ...ses([[2, 4, 0x86], [7, 4, 0x86], [5, 1, 0]], [...u32(t0), ...u32(10000), 1])]), 'two records, a lap whose float64 start_time and timestamp are 1e300, then a timed session (start t0, 10 s) (c5.mjs)'],
      ['raw-session-ts-1e300.fit', file([...two, ...ses([[2, 4, 0x86], [7, 4, 0x86], [253, 8, 9], [5, 1, 0]], [...u32(t0), ...u32(10000), ...f64(1e300), 1])]), 'two records, then a timed session (start t0, 10 s) whose float64 timestamp is 1e300 (c5.mjs)'],
    ],
  }
})()

// The encoded files: 09 §5.2's own (its spec, its cuts and its hand-built
// files) and check-routes' (its fitSpec in the layouts and cuts it reads).
// [name, bytes, how it is made].
function encodedFiles(R, B) {
  const E = R.encodeFitForTest
  const cat = (...parts) => {
    const out = new Uint8Array(parts.reduce((n, p) => n + p.length, 0))
    let at = 0
    for (const p of parts) {
      out.set(p, at)
      at += p.length
    }
    return out
  }
  const edit = (bytes, change) => {
    const b = bytes.slice()
    change(b)
    return b
  }
  const files = []
  const put = (name, bytes, made) => files.push([name, bytes instanceof Uint8Array ? bytes : new TextEncoder().encode(bytes), made])

  // ---- 09 §5.2.3 to §5.2.6 and §5.2.9 (the spec pass's v3c, v3d, v3f, v3g)
  const plain = E(SPEC09)
  put('spec-plain.fit', plain, "09 §5.2.3's spec: encodeFitForTest(spec)")
  put('spec-big-endian.fit', E(SPEC09, { bigEndian: true }), '… { bigEndian: true }')
  put('spec-compressed.fit', E(SPEC09, { compressed: true }), '… { compressed: true }')
  put('spec-developer.fit', E(SPEC09, { developer: true }), '… { developer: true }')
  put('spec-header12.fit', E(SPEC09, { headerSize: 12 }), '… { headerSize: 12 }')
  put('spec-all.fit', E(SPEC09, { bigEndian: true, compressed: true, developer: true, headerSize: 12 }), '… all four')
  put('spec-bad-crc.fit', E(SPEC09, { badCrc: true }), '… { badCrc: true }')
  put('spec-header-crc-flipped.fit', edit(plain, (b) => (b[12] ^= 0xff)), 'spec-plain.fit, byte 12 (the header CRC) ^ 0xff')
  put('spec-header-crc-zero.fit', edit(plain, (b) => (b[12] = b[13] = 0)), 'spec-plain.fit, the header CRC set to 0, the file CRC left as it was')
  put('spec-less-3.fit', plain.slice(0, plain.length - 3), 'spec-plain.fit less its last 3 bytes')
  put('spec-less-20.fit', plain.slice(0, plain.length - 20), 'spec-plain.fit less its last 20 bytes')
  put('spec-first-11.fit', plain.slice(0, 11), 'spec-plain.fit, its first 11 bytes')
  put('spec-first-4.fit', plain.slice(0, 4), 'spec-plain.fit, its first 4 bytes')
  put('spec-first-12.fit', plain.slice(0, 12), 'spec-plain.fit, its first 12 bytes')
  put('spec-first-14.fit', plain.slice(0, 14), 'spec-plain.fit, its first 14 bytes')
  put('forty-sevens.fit', new Uint8Array(40).fill(7), '40 bytes of 7')
  put('spec-byte-8-slash.fit', edit(plain, (b) => (b[8] = 0x2f)), "spec-plain.fit, byte 8 changed to '/'")
  put('spec-trailing-junk.fit', cat(plain, [1, 2, 3]), 'spec-plain.fit then 01 02 03')
  put('spec-local-9.fit', edit(plain, (b) => (b[14] = 0x09)), "spec-plain.fit, the first definition's header byte changed to a data header for local 9")
  put('spec-chained-serial-7.fit', cat(plain, E({ ...SPEC09, fileId: { ...SPEC09.fileId, serialNumber: 7 } })), 'spec-plain.fit then the spec with serial 7, chained')
  put('spec-twice.fit', cat(plain, plain), 'spec-plain.fit twice')
  put('spec-relative-time.fit', E({ ...SPEC09, fileId: { ...SPEC09.fileId, timeCreated: '1990-01-01T00:00:00Z' } }), 'the spec with time_created 1990-01-01 (a relative time)')
  put('spec-records-only.fit', E({ fileId: SPEC09.fileId, records: SPEC09.records.slice(0, 6) }), "the spec's file_id and its six run records, nothing else")
  put('spec-no-serial.fit', E({ ...SPEC09, fileId: { type: 4, manufacturer: 255, timeCreated: T09(-60) } }), 'the spec with a file_id of type 4, manufacturer 255 and no serial')
  put('spec-untimed-sessions.fit', E({ ...SPEC09, sessions: SPEC09.sessions.map((s) => ({ ...s, start: null })), laps: [] }), 'the spec, both sessions without a start, no laps')
  put('spec-fileid-only.fit', E({ fileId: SPEC09.fileId }), "the spec's file_id alone")
  {
    const two = { fileId: { type: 4, manufacturer: 1, serialNumber: 9, timeCreated: '2026-10-20T06:59:00Z' }, records: [{ time: '2026-10-20T07:00:00Z', lat: 51.5, lon: -0.1 }, { time: '2026-10-20T07:00:10Z', lat: 51.501, lon: -0.1 }] }
    const b = E(two)
    put('two-records.fit', b, 'two records (v3d.mjs): a file_id (serial 9) and two records 10 s apart')
    const zeroed = edit(b, (x) => {
      x[12] = x[13] = 0
      const end = x.length - 2
      const c = ROUTE_RAW.crc(x, 0, end)
      x[end] = c & 0xff
      x[end + 1] = c >> 8
    })
    put('two-records-header-crc-zero.fit', zeroed, 'two-records.fit, its header CRC set to 0 and its file CRC recomputed')
    put('two-records-file-crc-zero.fit', edit(b, (x) => (x[x.length - 2] = x[x.length - 1] = 0)), 'two-records.fit, its file CRC set to 0')
  }
  {
    const rec = (s) => ({ time: T09(s), lat: 51.5 + s * 1e-5, lon: -0.1 })
    const records = [0, 10, 20, 100, 110, 300, 310].map(rec)
    const ses = (start, time, sport) => ({ start: start == null ? null : T09(start), time: T09(time), sport, elapsed: 20, timer: 20, distance: 100 })
    const order = (sessions) => E({ fileId: { type: 4, manufacturer: 1, serialNumber: 5, timeCreated: T09(0) }, records, sessions })
    put('order-1.fit', order([ses(300, 320, 1), ses(null, 330, 2), ses(100, 120, 5)]), 'records at 0, 10, 20, 100, 110, 300 and 310 s; sessions run (start 300), ride (no start), swim (start 100) (v3f.mjs)')
    put('order-2.fit', order([ses(300, 320, 1), ses(100, 120, 2), ses(null, 330, 5)]), 'the same records; sessions run (300), ride (100), swim (no start)')
    put('order-3.fit', order([ses(null, 50, 1), ses(100, 120, 2), ses(0, 20, 5)]), 'the same records; sessions run (no start), ride (100), swim (0)')
  }
  for (const [name, bytes, made] of ROUTE_RAW.files) put(name, bytes, `hand-built: ${made}`)

  // ---- check-routes' own (its fitSpec and gpxText through routes-fixture.mjs)
  const S = 'scripts/check-routes.mjs'
  const scope = { R, spec: B.fitSpec(), fitSpec: B.fitSpec, at: B.at, gpxText: B.gpxText, pausedRun: B.pausedRun, dest: B.dest }
  const ex = (expr) => benchExpr(S, expr, scope)
  const benchPlain = ex('R.encodeFitForTest(spec)')
  put('bench-plain.fit', benchPlain, 'check-routes: R.encodeFitForTest(spec), spec = fitSpec()')
  for (const [name, expr] of [
    ['bench-fancy.fit', 'R.encodeFitForTest(spec, { bigEndian: true, compressed: true, developer: true })'],
    ['bench-short.fit', 'R.encodeFitForTest(spec, { headerSize: 12, compressed: true })'],
    ['bench-big-endian-compressed.fit', 'R.encodeFitForTest(fitSpec(), { bigEndian: true, compressed: true })'],
    ['bench-serial-3912345679.fit', 'R.encodeFitForTest(fitSpec({ serialNumber: 3912345679 }))'],
    ['bench-created-5701.fit', 'R.encodeFitForTest(fitSpec({ timeCreated: at(5701) }))'],
    ['bench-relative-time.fit', "R.encodeFitForTest(fitSpec({ timeCreated: '1995-06-01T00:00:00Z' }))"],
    ['bench-records-only.fit', 'R.encodeFitForTest({ fileId: spec.fileId, records: spec.records.slice(0, 361) })'],
    ['bench-bad-crc.fit', 'R.encodeFitForTest(spec, { badCrc: true })'],
    ['bench-fileid-only.fit', 'R.encodeFitForTest({ fileId: { manufacturer: 1 } })'],
  ]) put(name, ex(expr), `check-routes: ${expr}`)
  put(
    'bench-chained.fit',
    cat(ex('R.encodeFitForTest({ ...spec, sessions: [spec.sessions[0]], records: spec.records.slice(0, 361) })'), ex('R.encodeFitForTest({ ...spec, sessions: [spec.sessions[1]], records: spec.records.slice(361) })')),
    'check-routes: the run alone then the ride alone, chained (its a and b)',
  )
  // The cuts are statements in the bench, not expressions: checked by text.
  for (const [name, text, change] of [
    ['bench-header-crc-flipped.fit', 'badHeader[12] ^= 0xff', (b) => (b[12] ^= 0xff)],
    ['bench-byte-200-flipped.fit', 'corrupt[200] ^= 0x01', (b) => (b[200] ^= 0x01)],
  ]) {
    benchText(S, text)
    put(name, edit(benchPlain, change), `check-routes: bench-plain.fit, ${text}`)
  }
  benchText(S, 'plain.slice(0, plain.length - 20)')
  put('bench-less-20.fit', benchPlain.slice(0, benchPlain.length - 20), 'check-routes: plain.slice(0, plain.length - 20)')
  put('bench-paused-seg1.gpx', ex("gpxText({ tracks: [{ type: 'running', segs: [pausedRun().seg1] }] })"), "check-routes: gpxText({ tracks: [{ type: 'running', segs: [pausedRun().seg1] }] })")
  benchText(S, PAUSED_GPX_SOURCE)
  put('bench-paused.gpx', new Function('dest', 'gpxText', 'pausedRun', `const run = pausedRun()\n${PAUSED_GPX_SOURCE}\nreturn text`)(B.dest, B.gpxText, B.pausedRun), "check-routes' parseGpx group: the paused run, a ride and a coded track")
  return files
}

// Text a bench must still hold verbatim (a statement the routes part repeats).
function benchText(scriptPath, text) {
  if (!readFileSync(join(ROOT, scriptPath), 'utf8').includes(text)) throw new Error(`${scriptPath} no longer holds \`${text.split('\n')[0]}\`: update the routes part of ${GENERATOR}`)
}

// check-routes' parseGpx group builds this text from its paused run (`run`).
const PAUSED_GPX_SOURCE = `  const ride = Array.from({ length: 50 }, (_, i) => ({ ...dest({ lat: 51.6, lon: -0.3 }, 0, i * 70), t: Date.parse('2026-10-18T09:00:00Z') + i * 10000, ele: null, hr: null, cad: null }))
  const text = gpxText({
    name: 'Saturday &amp; Sunday',
    time: Date.parse('2026-10-18T12:00:00Z'),
    tracks: [
      { name: 'Morning run &amp; coffee &#8217;n&#x27;', type: 'running', segs: [run.seg1, run.seg2] },
      { name: 'Ride', type: 'cycling', segs: [ride] },
      { name: 'Coded', type: '9', segs: [ride.slice(0, 5)] },
    ],
  })`

// The check-workout-import group that reads seven files at once.
const READER_FILES_SOURCE = `[mk(RUN_GPX, 'run.gpx', 'application/gpx+xml'), mk(FIT, 'rides.fit', ''), mk(FIT, 'renamed.gpx', 'text/xml'), mk('not a workout', 'notes.txt', 'application/gpx+xml'), mk('', 'empty.gpx'), mk('<?xml version="1.0"?><gpx><trk><trkseg><trkpt lat="5', 'broken.gpx'), mk(PLAN_GPX, 'plan.gpx')]`
const READER_OPTS_SOURCE = `{ sport: 'run', routes: 'public' }`

// A value every JSON reader gets back whole: no undefined (JSON.stringify
// drops it), no NaN or Infinity (null), no -0 (0).
function jsonSafe(value, where) {
  const walk = (v, path) => {
    if (v === undefined) throw new Error(`${where}: undefined at ${path}`)
    if (typeof v === 'number' && (!Number.isFinite(v) || Object.is(v, -0))) throw new Error(`${where}: ${Object.is(v, -0) ? '-0' : v} at ${path} would not survive JSON`)
    if (v && typeof v === 'object') for (const [k, x] of Object.entries(v)) walk(x, `${path}.${k}`)
  }
  walk(value, '$')
  return value
}

const sha256 = (bytes) => createHash('sha256').update(bytes).digest('hex')
const sameJSON = (a, b) => JSON.stringify(a) === JSON.stringify(b)

async function routesPart() {
  const out = {}
  const RG = await mod('src/utils/route.js')
  const RP = await mod('src/utils/routeParse.js')
  const RF = await mod('src/services/routeFiles.js')
  const R = { ...RG, ...RP }

  // ---- the harness's samples, once build.mjs --check says they are its own
  const check = spawnSync(process.execPath, [`${SAMPLE_DIR}/build.mjs`, '--check'], { cwd: ROOT, env: process.env, encoding: 'utf8' })
  const said = (check.stdout || '').trim().split('\n')
  if (check.status !== 0 || said.length !== SAMPLES.length || !SAMPLES.every((n) => said.some((l) => l.startsWith('same ') && l.includes(` ${n} (`)))) {
    throw new Error(`${SAMPLE_DIR}/build.mjs --check did not say all four samples are the same:\n${check.stdout}${check.stderr}`)
  }
  const fileList = SAMPLES.map((name) => ({
    path: `samples/${name}`,
    bytes: new Uint8Array(readFileSync(join(ROOT, SAMPLE_DIR, name))),
    made: `${SAMPLE_DIR}/${name}, byte for byte (build.mjs --check: same)`,
    sport: name.endsWith('.fit') ? 'ride' : 'run',
  }))

  // ---- the encoded files
  const routeBlocks = verbatimBlocks('ios/Tools/routes-fixture.mjs')
  const B = await mod('ios/Tools/routes-fixture.mjs')
  // No tracker sport: summarise's own reading, as 09 §5.2.5's table.
  for (const [name, bytes, made] of encodedFiles(R, B)) fileList.push({ path: `encoded/${name}`, bytes, made, sport: null })

  // ---- workout-files.json
  const isFit = (b) => b.length >= 12 && b[8] === 0x2e && b[9] === 0x46 && b[10] === 0x49 && b[11] === 0x54
  const headOf = (parsed) => {
    const head = {}
    for (const [k, v] of Object.entries(parsed)) {
      if (k !== 'workouts') head[k] = v
      else
        head.workouts = v.map((w) => {
          const x = {}
          for (const [wk, wv] of Object.entries(w)) {
            if (wk !== 'points') x[wk] = wv
            else Object.assign(x, { pointCount: wv.length, firstPoints: wv.slice(0, 3), lastPoints: wv.slice(-3) })
          }
          return x
        })
    }
    return head
  }
  const problemOf = (e) => (e?.code ? { problem: e.code } : { error: `${e?.name}: ${e?.message}` })
  const readOne = async (name, bytes, sport, routes) => (await RF.readWorkoutFiles([new File([bytes], name)], { sport, routes }))[0]
  const filesJson = {}
  for (const f of fileList) {
    const name = f.path.split('/').pop()
    let parse
    try {
      parse = headOf(isFit(f.bytes) ? RP.parseFit(f.bytes) : RP.parseGpx(new TextDecoder('utf-8').decode(f.bytes)))
    } catch (e) {
      parse = problemOf(e)
    }
    const results = {}
    for (const [key, routes] of ROUTE_SETTINGS) results[key] = await readOne(name, f.bytes, f.sport, routes)
    const pub = results.public.workouts
    filesJson[f.path] = {
      made: f.made,
      bytes: f.bytes.length,
      sha256: sha256(f.bytes),
      sniff: RF.sniffFormat(f.bytes.subarray(0, 64), name),
      sport: f.sport,
      parse,
      results,
      coarse: pub ? pub.map((w) => (w.route ? RG.coarseRoute(w.route.polyline) : null)) : null,
    }
    out[`${WORKOUT_FILES}/${f.path}`] = f.bytes
  }
  out[`${FIXTURES}/workout-files.json`] = jsonSafe(
    {
      generator: GENERATOR,
      source: `scripts/preview/fixtures/build.mjs (the samples); src/utils/routeParse.js#encodeFitForTest over 09 §5.2's specs and ${routeBlocks.map((b) => `${b.script} lines ${b.from}–${b.to}`).join(' and ')} (copied verbatim to ios/Tools/routes-fixture.mjs); the parse head from routeParse.js#parseFit or #parseGpx (as parseWorkoutFile picks, before its empty check); results from src/services/routeFiles.js#readWorkoutFiles (one file, its main-thread path) for routes off, public and private; coarse from route.js#coarseRoute of each public route`,
      zone: 'Europe/London',
      order: Object.keys(filesJson),
      files: filesJson,
    },
    'workout-files.json',
  )

  // ---- route-tracks.json (09 §5.1.12)
  const W = await mod('ios/Tools/route-walks.mjs')
  const numText = (x) => (typeof x === 'number' ? String(x) : null)
  const tracks = []
  const addTrack = (name, from, points) => {
    const pub = RG.storedRoute(points, 'public')
    const priv = RG.storedRoute(points, 'private')
    const slim = points.map((p) => ({ lat: p.lat, lon: p.lon, t: p.t }))
    // Only lat, lon and t are read: the slim points give the same.
    if (!sameJSON(RG.storedRoute(slim, 'public'), pub) || !sameJSON(RG.storedRoute(slim, 'private'), priv) || RG.pathDistance(slim) !== RG.pathDistance(points)) throw new Error(`route-tracks: ${name} reads differently from its lat, lon and t alone`)
    tracks.push({ name, from, points: slim.map((p) => [numText(p.lat), numText(p.lon), p.t ?? null]), pathDistance: String(RG.pathDistance(points)), public: pub, private: priv, coarse: RG.coarseRoute(pub?.polyline ?? '') })
  }
  for (const name of ['run-morning.gpx', 'run-archive.gpx', 'rides.fit']) {
    const bytes = fileList.find((f) => f.path === `samples/${name}`).bytes
    const parsed = RP.parseWorkoutFile(name.endsWith('.fit') ? bytes : new TextDecoder('utf-8').decode(bytes))
    parsed.workouts.forEach((w, i) => addTrack(`${name}#${i}`, `samples/${name}, workout ${i}`, w.points))
  }
  for (const walk of W.routeWalks()) addTrack(walk.name, `ios/Tools/route-walks.mjs, seed ${W.WALK_SEED}`, walk.points)
  out[`${FIXTURES}/route-tracks.json`] = jsonSafe(
    {
      generator: GENERATOR,
      source: `src/utils/route.js#pathDistance, #storedRoute (public, private) and #coarseRoute (of the public polyline) over the workouts of the samples (routeParse.js#parseWorkoutFile) and ios/Tools/route-walks.mjs#routeWalks (seed ${W.WALK_SEED})`,
      zone: 'Europe/London',
      point: ['lat (String(x))', 'lon (String(x))', 't (ms)'],
      count: tracks.length,
      tracks,
    },
    'route-tracks.json',
  )

  // ---- the import bench's files and workout-import.json (09 §5.6.1)
  const [importBlock] = verbatimBlocks('ios/Tools/workout-import-fixture.mjs')
  const I = await mod('ios/Tools/workout-import-fixture.mjs')
  const brokenText = /\{ name: 'broken\.gpx', \.\.\.read\('([^']*)', routes, sport\) \}/.exec(importBlock.text)?.[1]
  if (brokenText == null) throw new Error("check-workout-import's filesFor no longer reads broken.gpx from a literal: update the routes part")
  const utf8 = (s) => new TextEncoder().encode(s)
  const importFiles = [
    ['run.gpx', I.RUN_GPX],
    ['rides.fit', I.FIT],
    ['broken.gpx', brokenText],
    ['plan.gpx', I.PLAN_GPX],
  ]
  const importJsonFiles = {}
  for (const [name, input] of importFiles) {
    const bytes = typeof input === 'string' ? utf8(input) : input
    out[`${WORKOUT_FILES}/import/${name}`] = bytes
    importJsonFiles[name] = { path: `import/${name}`, bytes: bytes.length, sha256: sha256(bytes) }
  }
  const results = {}
  for (const sport of ['run', 'ride']) {
    results[sport] = {}
    for (const [key, routes] of ROUTE_SETTINGS) {
      const answers = importFiles.map(([name, input]) => ({ name, ...I.read(input, routes, sport) }))
      if (!sameJSON(answers.slice(0, 3), I.filesFor(routes, sport))) throw new Error(`workout-import: ${sport}/${key} is not what the bench's filesFor gives`)
      const fromDisk = await RF.readWorkoutFiles(
        importFiles.map(([name, input]) => new File([typeof input === 'string' ? utf8(input) : input], name)),
        { sport, routes },
      )
      if (!sameJSON(fromDisk, answers)) throw new Error(`workout-import: ${sport}/${key}: readWorkoutFiles over the written files differs from the bench's read`)
      results[sport][key] = answers
    }
  }
  const S = 'scripts/check-workout-import.mjs'
  benchText(S, `readWorkoutFiles(\n    ${READER_FILES_SOURCE},\n    ${READER_OPTS_SOURCE},\n  )`)
  const mk = (bytes, name, type = '') => ({ bytes, name, type })
  const readerList = new Function('mk', 'RUN_GPX', 'FIT', 'PLAN_GPX', `return ${READER_FILES_SOURCE}`)(mk, I.RUN_GPX, I.FIT, I.PLAN_GPX)
  const readerOpts = new Function(`return ${READER_OPTS_SOURCE}`)()
  const fromOf = (bytes) => (bytes === I.RUN_GPX ? 'import/run.gpx' : bytes === I.FIT ? 'import/rides.fit' : bytes === I.PLAN_GPX ? 'import/plan.gpx' : null)
  const reader = {
    source: `${S}, the group "readWorkoutFiles (the main-thread path)": readWorkoutFiles(${READER_FILES_SOURCE}, ${READER_OPTS_SOURCE})`,
    sport: readerOpts.sport,
    routes: readerOpts.routes,
    files: readerList.map((f) => ({ name: f.name, type: f.type, ...(fromOf(f.bytes) ? { from: fromOf(f.bytes) } : { text: f.bytes }) })),
    result: await RF.readWorkoutFiles(
      readerList.map((f) => new File([f.bytes], f.name, { type: f.type })),
      readerOpts,
    ),
  }
  out[`${FIXTURES}/workout-import.json`] = jsonSafe(
    {
      generator: GENERATOR,
      source: `${importBlock.script} lines ${importBlock.from}–${importBlock.to} (copied verbatim to ios/Tools/workout-import-fixture.mjs): its files, and its read (routeParse.worker.js#previewFile) for each sport and routes setting; filesFor is the first three of each`,
      zone: 'Europe/London',
      now: I.NOW.toISOString(),
      files: importJsonFiles,
      results,
      reader,
    },
    'workout-import.json',
  )
  return out
}

// ---------------------------------------------------------------- the preview parts

// Each variant at the artboard's moment, and with spaces on and off where that
// changes it; then other moments: earlier and later the same day, each other
// weekday, across the clocks' change and the year's.
const londonRows = (variants) => [
  ...['artboard', ...variants].map((v) => [v, '2026-10-18T20:20', v.includes('private-fields') ? 'on' : 'none']),
  ...['areas', 'routes'].map((v) => [v, '2026-10-18T20:20', 'on']),
  ...['private-fields', 'areas', 'routes', 'evening:6,private-fields'].map((v) => [v, '2026-10-18T20:20', 'off']),
  ...['2026-10-12T09:00', '2026-10-18T06:30', '2026-10-18T14:00', '2026-10-18T20:09', '2026-10-18T21:14', '2026-10-19T08:00', '2026-10-25T09:00', '2026-11-03T19:12', '2026-12-31T23:30'].map((now) => ['artboard', now, 'none']),
  ...['2026-10-18T06:30', '2026-10-19T14:00', '2026-10-20T14:00', '2026-10-21T14:00', '2026-10-22T14:00', '2026-10-23T14:00', '2026-10-24T06:00'].flatMap((now) => [
    ['metrics', now, 'none'],
    ['private-fields', now, 'on'],
  ]),
  ...['evening:3', 'legacy-extra', 'double-stop', 'all-archived', 'measured', 'workouts', 'library', 'pace', 'journal'].map((v) => [v, '2026-10-21T14:00', 'none']),
  ...['routes', 'areas'].map((v) => [v, '2026-10-21T14:00', 'on']),
]
const westRows = () => [
  ...['artboard', 'metrics', 'double-stop', 'library'].flatMap((v) => ['2026-10-18T20:20', '2026-11-10T09:00'].map((now) => [v, now, 'none'])),
  ...['private-fields', 'areas', 'routes'].map((v) => [v, '2026-10-18T20:20', 'on']),
]

const previewFiles = async () => ({
  ...(await previewPart({ root: ROOT, mod, generator: GENERATOR, dir: APP_PREVIEW })),
  [`${FIXTURES}/preview-worlds-london.json`]: await previewChecks({ root: ROOT, mod, generator: GENERATOR, zone: 'Europe/London', rows: londonRows, withAnswers: true }),
})
const previewWestFiles = async () => ({
  [`${FIXTURES}/preview-worlds-new-york.json`]: await previewChecks({ root: ROOT, mod, generator: GENERATOR, zone: 'America/New_York', rows: westRows }),
})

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
  'preview-worlds-london.json': 'A4.3: what the web\'s harness says of its own build at a list of variants and moments, Europe/London, as [rows, the hash of their hashes]: the snapshot slice by slice, the AppView\'s tables and views (appview.mjs), and its answers to a list of requests, socialNet.mjs\'s and the catalogues\' (ios/Tools/preview-fixtures.mjs). PreviewWorldTests holds the app\'s own fixtures to it.',
  'preview-worlds-new-york.json': 'The same built in America/New_York, where the same wall clock is another instant.',
  'tracker-marks.json': 'D-37: the emoji a tracker wears, by the web\'s own code: GLYPH_EMOJI, SPORT_EMOJI and TROPHY_EMOJI, emojiOf over what an icon field may hold, glyphNameFor and emojiFor over a grid of substrate by input method by card kind and over a list of trackers (every preset, check-tracker-models\' sixteen, names, workouts, Books and Films, connected ones), suggestEmojis, what a name\'s words ask for and the colour that goes with an emoji (D-77: trackerMark.js), New tracker\'s emoji blocker and the emoji a template brings (pickKind, pickSport), every first-run idea\'s emoji and a typed one\'s colour (seedItemsFor), a challenge row\'s (challengeEmoji), and the two pickers\' words (src/utils/pickers.js: the search\'s note, the group an emoji is in, the heading, the seven, a colour drawn a shade off).',
  'landing-features.json': 'The landing\'s words under its board: the headline\'s second line, What else it does (three cards with their sample rows, four shorter items; src/utils/landingFeatures.js) and How your data works\' three words (read out of src/screens/landing/DataLevels.jsx), for LandingFeatures, LandingNote and DataLevel.',
  'splash.json': 'The mark\'s drawing (src/ui/brandMark.js: the tile\'s corner, the sheets and their turns, the cells, the shadow, where the stack is set) and the splash\'s motion as src/ui/splash.css declares it (its times, its spring, each animation\'s keyframes), for SplashMark and SplashMotion.',
  'ideas.json': 'D-60: the ideas catalogue by the web\'s own code: what a goal for the year comes to on a run of days (src/utils/yearGoal.js: the plan, its stamps, a figure\'s share, roundFigure), every yearly preset\'s built goal on four days in both systems (trackerDraft.js#presetFields), each idea\'s note for its chip (presetNotes.js), first run\'s chips and groups (firstRunIdeas.js) and what it makes of each chip (firstRun.js#seedItemsFor), an idea\'s line and each kind\'s ideas in New tracker (trackerForm.js#ideaLine, ideasForKind, kindIdeasTitle), and the area templates with what each ticks and the areas first run makes (areaTemplates.js, areas.js). Europe/London, words in en-US.',
  'first-run.json': 'Trackers suggested from the account\'s other apps and a private space on first run\'s last step, by the web\'s own code: what appSuggestions.js reads, suggests, folds away, words and fills in over made-up reads (check-app-suggestions\' moment, 31 December 2026 in London), which tracker already counts one, the idea index with the suggestions first, and firstRun.js\'s planCheckins, joinSentence, checkinsLine, libraryLockLine, whoChoices, visibilityFor and seedItemsFor with picks kept in a space.',
  'terms.json': 'D-40 and D-41: the terms step and the email rows, by the web\'s own code (src/utils/terms.js, src/utils/youSettings.js): the version and date of src/constants/legal.js, when the terms are due, every sentence of the step for each account and server, and the two sheets\' words.',
  'trackers-grouping.json': 'D-53: how Trackers is grouped until you choose, by the web\'s own code (src/utils/boardGroups.js): DEFAULT_GROUP, GROUP_CHOICES in the select\'s order with both sets of words, groupFrom over what an address\'s `group` may say, and groupQuery for each grouping.',
  'add-sheet.json': 'D-76: the sheet behind the tab bar\'s plus, by the web\'s own code (src/utils/addSheet.js), at 2026-10-18 20:20 UTC, words in en-US: what a press on each kind of tracker does and says with nothing, something or yesterday\'s logged and a clock running here or elsewhere, the tiles\' order with and without check-ins and while the sheet is up, how many there is room for, what a log at once says, what its Undo writes, what can be started, and every tile of preview-utc\'s accounts.',
  'limits.json': 'D-43: what the app lets you use without supporting it, by the web\'s own code (src/utils/limits.js): cleanLimits and cleanReading over what a server may answer, the limits in force on either side of the 30 days with the Support sheet\'s line for each, whose a challenge is, applyLimits and roomOf over lists of trackers, boards and challenges joined (check-limits\' cases), and every sentence.',
  'moderator.json': 'D-66: the moderator\'s controls, by the web\'s own code (src/utils/moderator.js): recordOf over addresses, who may moderate what, what can be hidden (canHide) and what the backend is sent, what a page may ask the index (probeKeys, probeOwner), standingIndex, targetState and standingLists over lists of standing actions, moderatorChoices for every target under each, the confirm, toast (doneWords, and alreadyWords where it had been done already), standing and failure words, and the Moderation page\'s queue: reportGroups, the rows, the report lines, the excerpts and the log. No real account and no real report.',
  'custom-colours.json': 'D-37: src/utils/customColor.js#customRoles over the colours scripts/design/check-tokens.mjs sweeps (every colour, one line in twenty written out, one digest over all), and what normalizeHex, isCustomColor and labelOf read. Written by ios/Tools/export-tokens.mjs, not by this tool.',
  'landing-weeks-london.json': 'src/utils/landingSample.js#buildLandingWeek(landingMoment(visit)) at check-welcome\'s MOMENTS, Europe/London: the expected output of LandingSample\'s port (an oracle, not an input).',
  'landing-play-london.json': 'Web P7.6: src/utils/landingPlay.js over the landing\'s sample week, Europe/London: at check-welcome\'s MOMENTS what each press has to work with and the board as it opens (the clock stopped, running, and 64 s on); then, at the first, a script of presses (check-welcome\'s, then several held at once) with, after each, the presses, what was said, every tile and the standings; playedChallenge at four runs. The expected output of LandingPlayRules, not an input.',
  'route-tracks.json': '09 §5.1.12: the five workouts of the samples and the 40 seeded walks of ios/Tools/route-walks.mjs (seed 42), each point [String(lat), String(lon), t], with route.js#pathDistance (a string), #storedRoute public and private and #coarseRoute of the public line, Europe/London.',
  'workout-files.json': '09 §5.2 to §5.4: for each file in WorkoutFiles/samples/ and encoded/, its size, SHA-256 and sniffFormat, the parse head (parseFit or parseGpx: each workout\'s point count, first and last three points, totals and laps) and routeFiles.js#readWorkoutFiles\' answer for routes off, public and private (the tracker\'s sport: run for the GPX samples, ride for rides.fit, none for encoded/), with coarseRoute of each public route.',
  'workout-import.json': '09 §5.6.1: check-workout-import\'s files (WorkoutFiles/import/) read by its `read` (routeParse.worker.js#previewFile) for run and ride and routes off, public and private (the first three of each are its filesFor), and its seven-file readWorkoutFiles run, through ios/Tools/workout-import-fixture.mjs, NOW 2026-10-17T18:00:00Z.',
  'WorkoutFiles/samples/': 'scripts/preview/fixtures/\'s four samples byte for byte (run-morning.gpx, run-archive.gpx, rides.fit, broken.gpx), once build.mjs --check says each is the same.',
  'WorkoutFiles/encoded/': '09 §5.2\'s FIT files: its spec in six layouts, its cuts, chains and session orders (routeParse.js#encodeFitForTest), the hand-built raw-*.fit, and check-routes\' bench-* files (its fitSpec, gpxText and pausedRun through ios/Tools/routes-fixture.mjs).',
  'WorkoutFiles/import/': 'check-workout-import\'s run.gpx, rides.fit, broken.gpx and plan.gpx, through ios/Tools/workout-import-fixture.mjs.',
}

// A fixture another tool writes: listed in the README, never swept as stale.
const OTHER_TOOLS = { 'custom-colours.json': 'ios/Tools/export-tokens.mjs' }

// A file under WorkoutFiles/ is listed by its folder (one line a folder).
const WORKOUT_DIR = 'WorkoutFiles/'
const fixtureEntry = (name) => (name.startsWith(WORKOUT_DIR) ? name.slice(0, name.indexOf('/', WORKOUT_DIR.length) + 1) : name)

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
    ...Object.entries(OTHER_TOOLS).flatMap(([name, tool]) => ['', `\`${name}\` is written by \`${tool}\` (run it the same way).`]),
    '',
    'Each `preview-*` file holds, per variant, what the Swift tests read of a',
    '`buildFixture()` result: `opts`, `did`, `handle`, `displayName`, `now`,',
    '`variant`, `snapshot` (the store snapshot, the JS `persist()` keys),',
    '`storage` (the device keys the harness seeds) and `device` (the same,',
    'parsed). Dated values are ISO strings; local moments are named with their',
    'zone in the file.',
    '',
    '`WorkoutFiles/` holds the GPX and FIT files the route and file suites read',
    '(09 §5), each kept as bytes; `workout-files.json`, `route-tracks.json` and',
    '`workout-import.json` say, by their paths under `WorkoutFiles/`, what the',
    'JS makes of them. Read a file with `Fixtures.data("WorkoutFiles/…")`, its',
    'JSON with `TrackerJSON` (never `JSONSerialization`, 00 pitfall 43).',
    '',
    '| File | Contents |',
    '|---|---|',
    ...[...new Set(names.map(fixtureEntry))].map((n) => {
      const count = n.endsWith('/') ? names.filter((x) => x.startsWith(n)).length : 0
      return `| \`${n}\`${count ? ` (${count} files)` : ''} | ${FIXTURE_NOTES[n] || ''} |`
    }),
    '',
  ]
  return lines.join('\n')
}

// ---------------------------------------------------------------- run

async function child(part) {
  const make = { london: londonPart, utc: utcPart, routes: routesPart, preview: previewFiles, 'preview-west': previewWestFiles }[part]
  const files = make ? await make() : null
  if (!files) throw new Error(`unknown part ${part}`)
  // A workout file's bytes go as base64 (stdout carries JSON text).
  const texts = Object.fromEntries(Object.entries(files).map(([path, value]) => [path, value instanceof Uint8Array ? { base64: Buffer.from(value).toString('base64') } : jsonText(value)]))
  process.stdout.write(JSON.stringify(texts))
}

/** One part in a process of its own, in its time zone: what it wrote to stdout. */
function runPart(part, env) {
  return new Promise((resolve, reject) => {
    const made = spawn(process.execPath, [SELF, '--part', part], { cwd: ROOT, env: { ...process.env, ...LOCALE_ENV, ...env }, stdio: ['ignore', 'pipe', 'pipe'] })
    const out = []
    const err = []
    made.stdout.on('data', (chunk) => out.push(chunk))
    made.stderr.on('data', (chunk) => err.push(chunk))
    made.on('error', reject)
    made.on('close', (code) => {
      if (code === 0) return resolve(Buffer.concat(out).toString('utf8'))
      process.stderr.write(Buffer.concat(err))
      reject(new Error(`the ${part} part failed (exit ${code})`))
    })
  })
}

async function parent() {
  const files = {}
  // Side by side, and taken in PARTS' order, so a file two parts make is the same one's each time.
  for (const text of await Promise.all(Object.entries(PARTS).map(([part, env]) => runPart(part, env)))) {
    for (const [path, value] of Object.entries(JSON.parse(text))) files[path] = typeof value === 'string' ? Buffer.from(value, 'utf8') : Buffer.from(value.base64, 'base64')
  }

  const fixtureNames = Object.keys(files)
    .filter((p) => p.startsWith(`${FIXTURES}/`))
    .map((p) => p.slice(FIXTURES.length + 1))
    .concat(Object.keys(OTHER_TOOLS))
    .sort()
  for (const n of fixtureNames) if (!FIXTURE_NOTES[fixtureEntry(n)]) throw new Error(`Fixtures/${fixtureEntry(n)} has no line in FIXTURE_NOTES`)
  files[`${FIXTURES}/README.md`] = Buffer.from(fixturesReadme(fixtureNames), 'utf8')

  let wrote = 0
  let same = 0
  for (const [path, bytes] of Object.entries(files)) {
    const abs = join(ROOT, path)
    if (existsSync(abs) && readFileSync(abs).equals(bytes)) {
      same++
      if (!path.startsWith(`${FIXTURES}/${WORKOUT_DIR}`)) console.log(`  unchanged  ${path}`)
      continue
    }
    mkdirSync(dirname(abs), { recursive: true })
    writeFileSync(abs, bytes)
    wrote++
    console.log(`  wrote      ${path} (${bytes.length} bytes)`)
  }
  if (same) console.log(`  (${same} files unchanged, the workout files among them)`)
  // A fixture this tool no longer writes is stale: a *.json at the top of
  // Fixtures/ or in the app's Resources/Preview/, or any file under
  // Fixtures/WorkoutFiles/ (then its empty folders).
  const dir = join(ROOT, FIXTURES)
  for (const from of [FIXTURES, APP_PREVIEW]) {
    for (const name of readdirSync(join(ROOT, from))) {
      if (!name.endsWith('.json') || files[`${from}/${name}`] || (from === FIXTURES && OTHER_TOOLS[name])) continue
      rmSync(join(ROOT, from, name))
      console.log(`  removed    ${from}/${name}`)
    }
  }
  // lstat, so a symbolic link is removed as itself, never followed out of
  // the folder.
  const sweep = (abs) => {
    for (const name of readdirSync(abs)) {
      const child = join(abs, name)
      if (lstatSync(child).isDirectory()) {
        sweep(child)
        if (!readdirSync(child).length) {
          rmdirSync(child)
          console.log(`  removed    ${relative(ROOT, child)}/`)
        }
      } else if (!files[relative(ROOT, child)]) {
        rmSync(child)
        console.log(`  removed    ${relative(ROOT, child)}`)
      }
    }
  }
  if (existsSync(join(dir, WORKOUT_DIR))) sweep(join(dir, WORKOUT_DIR))
  console.log(`export-trackerkit-data: ${Object.keys(files).length} files, ${wrote} written`)
}

if (process.argv[2] === '--part') await child(process.argv[3])
else await parent()
