#!/usr/bin/env node
/**
 * export-trackerkit-data: writes the JSON the Swift package reads from the web
 * app's own modules, so nothing in it is typed by hand (05 §4.2 step 0,
 * 00 C-57): TrackerKit's two resources, the test fixtures and the app's
 * preview snapshot. The outputs are committed. Run it from the repo root
 * after changing a JS module an exporter reads, and commit what changes.
 *
 *   node ios/Tools/export-trackerkit-data.mjs            write every output
 *   node ios/Tools/export-trackerkit-data.mjs --check    write nothing; exit 1 if an output is missing, stale or stray
 *   node ios/Tools/export-trackerkit-data.mjs --list     print every output, its zone and its module
 *   node ios/Tools/export-trackerkit-data.mjs --only a,b only the outputs or modules with these names
 *
 * THE EXPORTERS live in ios/Tools/trackerkit-data/, one module per area, each
 * loaded here in name order. To add a fixture, add a call to the module for
 * its area, or add a module (so two items never edit one file), and a line
 * for it to Fixtures/README.md:
 *
 *   // ios/Tools/trackerkit-data/scale.mjs
 *   export default function register({ fixture, load, LONDON }) {
 *     fixture('scale-to-stored', async () => {
 *       const { toStored } = await load('src/utils/scale.js')
 *       const inputs = [[14.1, 1], [0.005, 2], ['', 0]]
 *       return { cases: inputs.map((args) => ({ args, result: toStored(...args) })) }
 *     }, { zone: LONDON, depth: 2 })
 *   }
 *
 * What register() is handed:
 *   fixture(name, build, opts)     → Tests/TrackerKitTests/Fixtures/<name>.json
 *   resource(name, build, opts)    → Sources/TrackerKit/Resources/<name>.json
 *   appPreview(name, build, opts)  → ios/Tracker/Resources/Preview/<name>.json; `name` starts
 *                                    with "fixture-", because the app's Release build leaves
 *                                    out fixture-*.json and nothing else in that folder
 *   load(path)                     → import() of a file by its path from the repo root
 *   atClock(moment, fn)            → fn's answer, with the global clock pinned for as long as it runs
 *   fail(message)                  → stop this output with a message (no stack trace)
 *   LONDON, UTC                    → the two zones the specs' vectors use
 * `build` returns the value to write (it may be async). `opts`:
 *   zone    the TZ the build runs in (default LONDON, the tests' default zone)
 *   locale  the process locale, as LC_ALL spells it (default 'en_US')
 *   depth   how many levels are spread over lines before a value is written
 *           on one line (default 2). Choose it so one record is one line.
 *
 * Rules an exporter keeps:
 * - Import app modules inside `build`, through `load`. Each zone and locale
 *   runs in its own Node process with TZ and LC_ALL set before anything
 *   loads, the way the check scripts pin theirs. A module here is also loaded
 *   by the parent process, in whatever zone the machine has.
 * - Where a JS module imports React or a browser global, load the pure
 *   module underneath it instead, as the check scripts do.
 * - Pass every moment in. An output never reads the real clock, so a second
 *   run changes nothing. For JS that reads `new Date()` itself, build inside
 *   `atClock('2026-10-18T20:20', () => ...)`, as check-trackers pins its own.
 * - Return plain JSON. A Date is written as its ISO string and a key whose
 *   value is undefined is left out, as JSON.stringify would. Anything JSON
 *   would change silently (NaN, an infinity, -0, undefined in an array, a
 *   Map, a Set, a function) stops that output: decide how to spell it.
 * - Keys keep the order the JS gave them (it is the source's order, and
 *   stable); nothing is sorted.
 */

import fs from 'node:fs'
import path from 'node:path'
import { spawnSync } from 'node:child_process'
import { fileURLToPath, pathToFileURL } from 'node:url'

const SELF = fileURLToPath(import.meta.url)
const ROOT = path.resolve(path.dirname(SELF), '../..')
const MODULES = path.join(path.dirname(SELF), 'trackerkit-data')

const LONDON = 'Europe/London'
const UTC = 'UTC'

const DESTS = {
  resource: 'ios/Packages/TrackerKit/Sources/TrackerKit/Resources',
  fixture: 'ios/Packages/TrackerKit/Tests/TrackerKitTests/Fixtures',
  appPreview: 'ios/Tracker/Resources/Preview',
}

/* ---- the registry ---------------------------------------------------------- */

const exporters = []
const broken = [] // modules that did not load: [file, error]

// An error the tool words itself; it is printed without a stack trace.
class ExportError extends Error {}
const fail = (message) => {
  throw new ExportError(message)
}

function register(entry) {
  const { module, dest, name, build, zone = LONDON, locale = 'en_US', depth = 2 } = entry
  if (!/^[a-z0-9][A-Za-z0-9.-]*$/.test(String(name))) fail(`"${name}" is not a file name (letters, digits, dots and dashes)`)
  // ios/Tracker is a synchronized folder, so every file under it is bundled.
  // Release leaves out fixture-*.json by name (ios/project.yml, 00 §1.3
  // edit 8); a preview file with any other name would ship.
  if (dest === 'appPreview' && !name.startsWith('fixture-')) fail(`appPreview "${name}" would ship in Release: start its name with "fixture-" (ios/project.yml leaves out fixture-*.json)`)
  if (typeof build !== 'function') fail(`${name} has no build function`)
  if (!/^[a-z]{2}_[A-Z]{2}$/.test(locale)) fail(`${name}: locale "${locale}" should read like en_US`)
  if (!Number.isInteger(depth) || depth < 0) fail(`${name}: depth should be a whole number`)
  const file = `${DESTS[dest]}/${name}.json`
  const clash = exporters.find((e) => e.file === file)
  if (clash) fail(`${file} is already written by trackerkit-data/${clash.module}.mjs`)
  exporters.push({ module, name, file, build, zone, locale, depth, key: `${zone}|${locale}` })
}

const load = (repoPath) => import(pathToFileURL(path.join(ROOT, repoPath)).href)

// Runs `fn` with the global clock pinned to `moment` (a Date, or a local
// 'YYYY-MM-DDTHH:mm'), the way check-trackers and check-you pin theirs:
// `new Date()` and `Date.now()` answer that moment. The real clock is back
// when `fn` has finished, so the next output is not touched.
async function atClock(moment, fn) {
  const Real = Date
  const fixed = new Real(moment).getTime()
  if (Number.isNaN(fixed)) fail(`atClock: ${JSON.stringify(moment)} is not a moment`)
  class Pinned extends Real {
    constructor(...a) {
      super(...(a.length ? a : [fixed]))
    }
    static now() {
      return fixed
    }
  }
  globalThis.Date = Pinned
  try {
    return await fn()
  } finally {
    globalThis.Date = Real
  }
}

async function loadModules() {
  const files = fs
    .readdirSync(MODULES)
    .filter((f) => f.endsWith('.mjs'))
    .sort()
  for (const f of files) {
    const module = f.replace(/\.mjs$/, '')
    const before = exporters.length
    try {
      const m = await import(pathToFileURL(path.join(MODULES, f)).href)
      if (typeof m.default !== 'function') fail('it has no default export (register)')
      const add = (dest) => (name, build, opts = {}) => register({ ...opts, module, dest, name, build })
      m.default({ fixture: add('fixture'), resource: add('resource'), appPreview: add('appPreview'), load, atClock, fail, LONDON, UTC })
    } catch (err) {
      // One module that does not load (someone is half way through writing
      // it) takes only its own outputs with it.
      exporters.length = before
      broken.push([f, err])
    }
  }
}

const told = (err) => (err instanceof ExportError ? err.message : String(err?.stack || err))

/* ---- JSON out --------------------------------------------------------------- */

// The value as JSON would hold it, or an error naming where it could not.
function plain(v, where) {
  if (v === null || typeof v === 'string' || typeof v === 'boolean') return v
  if (typeof v === 'number') {
    if (!Number.isFinite(v) || Object.is(v, -0)) fail(`${where} is ${Object.is(v, -0) ? '-0' : v}, which JSON cannot hold`)
    return v
  }
  if (v instanceof Date) {
    if (Number.isNaN(v.getTime())) fail(`${where} is an invalid Date`)
    return v.toISOString()
  }
  if (Array.isArray(v)) return v.map((x, i) => plain(x, `${where}[${i}]`))
  if (typeof v === 'object') {
    const proto = Object.getPrototypeOf(v)
    if (proto !== Object.prototype && proto !== null) fail(`${where} is a ${v.constructor?.name || 'class instance'}, not plain data`)
    const out = {}
    for (const k of Object.keys(v)) if (v[k] !== undefined) out[k] = plain(v[k], `${where}.${k}`)
    return out
  }
  return fail(`${where} is ${v === undefined ? 'undefined' : `a ${typeof v}`}, which JSON cannot hold`)
}

// Containers nearer the root than `depth` are spread over lines, two spaces a
// level; everything deeper is written on one line. Ends with a newline.
function stringify(value, depth) {
  const walk = (v, level, indent) => {
    if (level >= depth || v === null || typeof v !== 'object') return JSON.stringify(v)
    const pad = `${indent}  `
    if (Array.isArray(v)) {
      if (!v.length) return '[]'
      return `[\n${v.map((x) => pad + walk(x, level + 1, pad)).join(',\n')}\n${indent}]`
    }
    const keys = Object.keys(v)
    if (!keys.length) return '{}'
    return `{\n${keys.map((k) => `${pad}${JSON.stringify(k)}: ${walk(v[k], level + 1, pad)}`).join(',\n')}\n${indent}}`
  }
  return `${walk(value, 0, '')}\n`
}

// Writes `text` when it differs from the file (or, checking, says how it differs).
function put(file, text, check) {
  const abs = path.join(ROOT, file)
  const had = fs.existsSync(abs) ? fs.readFileSync(abs, 'utf8') : null
  if (had === text) return 'unchanged'
  if (check) return had === null ? 'MISSING' : 'STALE'
  fs.mkdirSync(path.dirname(abs), { recursive: true })
  fs.writeFileSync(abs, text)
  return had === null ? 'created' : 'updated'
}

/* ---- running ---------------------------------------------------------------- */

const size = (n) => (n < 1024 ? `${n} B` : n < 1024 * 1024 ? `${(n / 1024).toFixed(1)} KB` : `${(n / 1024 / 1024).toFixed(2)} MB`)

// One zone and locale: runs in a child whose TZ and LC_ALL were set at launch.
async function runWorker(key, list, check) {
  const [zone, locale] = key.split('|')
  const got = Intl.DateTimeFormat().resolvedOptions()
  if (got.timeZone !== zone) fail(`This process is in ${got.timeZone}, not ${zone}: TZ was not applied.`)
  if (got.locale.replace('-', '_') !== locale) fail(`This process reads ${got.locale}, not ${locale}: LC_ALL was not applied.`)
  let bad = 0
  for (const e of list) {
    try {
      const text = stringify(plain(await e.build(), e.name), e.depth)
      const status = put(e.file, text, check)
      if (status === 'MISSING' || status === 'STALE') bad++
      console.log(`${status.padEnd(9)} ${e.file}  (${size(Buffer.byteLength(text))})`)
    } catch (err) {
      bad++
      console.error(`FAILED    ${e.file}\n          ${told(err).split('\n').join('\n          ')}`)
    }
  }
  return bad
}

// JSON in an output folder that no exporter writes: a leftover, or hand-made.
function strays() {
  const owned = new Set(exporters.map((e) => e.file))
  const out = []
  for (const dir of Object.values(DESTS)) {
    const abs = path.join(ROOT, dir)
    if (!fs.existsSync(abs)) continue
    for (const f of fs.readdirSync(abs).sort()) {
      if (f.endsWith('.json') && !owned.has(`${dir}/${f}`)) out.push(`${dir}/${f}`)
    }
  }
  return out
}

async function main() {
  const args = process.argv.slice(2)
  const flag = (name) => args.includes(name)
  const valueOf = (name) => {
    if (!args.includes(name)) return null
    const v = args[args.indexOf(name) + 1]
    return v && !v.startsWith('-') ? v : fail(`${name} needs a value.`)
  }
  const known = ['--check', '--list', '--only', '--worker']
  const unknown = args.filter((a, i) => (a.startsWith('-') ? !known.includes(a) : !['--only', '--worker'].includes(args[i - 1])))
  if (unknown.length) fail(`Unknown argument ${unknown.join(' ')}. Have: --check, --list, --only <names>`)
  const check = flag('--check')
  const worker = valueOf('--worker')
  const only = valueOf('--only')
    ?.split(',')
    .map((s) => s.trim())
    .filter(Boolean)

  await loadModules()

  // A module that does not load fails a whole run. With --only it is passed
  // over, unless a name asked for is missing (it may be that module's).
  const names = new Set(exporters.flatMap((e) => [e.name, e.module]))
  const missing = (only || []).filter((n) => !names.has(n))
  const blocking = !only || missing.length ? broken : []
  if (!worker) {
    for (const [f, err] of broken) {
      if (blocking.length) console.error(`FAILED    trackerkit-data/${f} did not load\n          ${told(err).split('\n').join('\n          ')}`)
      else console.warn(`Note: trackerkit-data/${f} did not load and is left out.`)
    }
    if (missing.length) fail(`--only names nothing called ${missing.join(', ')}. See --list.`)
  }
  const chosen = only ? exporters.filter((e) => only.includes(e.name) || only.includes(e.module)) : exporters

  if (worker) {
    if (await runWorker(worker, chosen.filter((e) => e.key === worker), check)) process.exitCode = 1
    return
  }

  if (flag('--list')) {
    for (const e of chosen) console.log(`${e.file}\n    ${e.zone}, ${e.locale}, from trackerkit-data/${e.module}.mjs`)
    if (blocking.length) process.exitCode = 1
    return
  }

  const major = Number(process.versions.node.split('.')[0])
  if (major !== 22) console.warn(`Note: this is Node ${process.versions.node}. The committed outputs were written with Node 22; read the diff before committing.`)

  let failed = blocking.length > 0
  for (const key of [...new Set(chosen.map((e) => e.key))]) {
    const [zone, locale] = key.split('|')
    const r = spawnSync(process.execPath, [SELF, ...args, '--worker', key], {
      stdio: 'inherit',
      env: { ...process.env, TZ: zone, LC_ALL: `${locale}.UTF-8`, LANG: `${locale}.UTF-8` },
    })
    if (r.status !== 0) failed = true
  }

  if (!only && !broken.length) {
    for (const f of strays()) {
      console.error(`${check ? 'STRAY    ' : 'Note:'} ${f} is not written by this tool. Delete it, or add its exporter.`)
      if (check) failed = true
    }
  }
  if (failed) {
    console.error(check ? 'Outputs are not current. Run the tool without --check and commit what changes.' : 'Some outputs were not written.')
    process.exitCode = 1
  }
}

main().catch((err) => {
  console.error(told(err))
  process.exitCode = 1
})
