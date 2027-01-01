/**
 * check-whole-numbers: nothing this app writes holds a number atproto can't.
 * Its data model has integers and no float, and a host takes only the safe
 * ones, so a decimal is `round(real × 10^scale)` with the scale beside it
 * (utils/scale.js).
 *
 *   node scripts/check-whole-numbers.mjs     → exits 0, prints a line per check
 *
 *   the rule     utils/scale.js#numberFault finds one wherever it is in a
 *                record, and says it in words
 *   the forms    fractions typed into everything that builds a record
 *   the schemas  scripts/validate-lexicons.js refuses a field of a type
 *                atproto hasn't got, at any depth (run over altered copies)
 *
 * That the store refuses such a write, before the screen shows it and never
 * queued, is check-sync's ("numbers").
 */
process.env.TZ = 'Europe/London'

import { spawnSync } from 'node:child_process'
import { cpSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from 'node:fs'
import { tmpdir } from 'node:os'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const { numberFault, numberFaultWords, toStored, typedNumber } = await import('../src/utils/scale.js')
const { buildFields } = await import('../src/utils/trackerDraft.js')
const { draftToFields } = await import('../src/utils/dataset.js')
const { goalContext, goalFormFrom, goalFromForm } = await import('../src/utils/goalForm.js')
const { goalForWin } = await import('../src/utils/groups.js')
const { targetToStored } = await import('../src/utils/challengeEdit.js')
const { DIMENSIONS, UNITS, displayToStored, isUnitOf, measureOfSpec } = await import('../src/utils/units.js')
const { amountPlan, numberWrite } = await import('../src/utils/trackerPageLog.js')
const { roundFromDraft } = await import('../src/utils/gameScorecard.js')
const { importFields } = await import('../src/utils/workout.js')
const { deriveEntries } = await import('../src/utils/connection.js')
const { PRESETS, buildPresetFields } = await import('../src/constants/onboardingPresets.js')

let passed = 0
let failed = 0
function check(name, fn) {
  try {
    fn()
    passed++
    console.log(`ok    ${name}`)
  } catch (e) {
    failed++
    console.log(`FAIL  ${name}\n      ${e.message}`)
  }
}
const eq = (a, b, msg = '') => {
  if (JSON.stringify(a) !== JSON.stringify(b)) throw new Error(`${msg ? `${msg}: ` : ''}expected ${JSON.stringify(b)}, got ${JSON.stringify(a)}`)
}

// ---- the rule ------------------------------------------------------------------
check('a record of whole numbers has no fault', () => {
  for (const r of [{ value: 75, scale: 1 }, { value: 0 }, { value: -3 }, { value: 7.0 }, { value: Number.MAX_SAFE_INTEGER }, { note: '7.5', tags: ['1.5'] }, { a: null, b: undefined, c: true }, [], null, undefined, 'x']) eq(numberFault(r), null, JSON.stringify(r))
})
check('one that isn’t is found wherever it is', () => {
  eq(numberFault({ value: 7.5 }), { path: 'value', value: 7.5 })
  eq(numberFault({ goal: { checkpoints: [{ value: 1 }, { value: 2.5 }] } }).path, 'goal.checkpoints.1.value')
  for (const bad of [NaN, Infinity, -Infinity, 1e16, -1e16, 2 ** 53, 0.1 + 0.2]) eq(numberFault({ fields: [{ key: 'a', value: bad }] })?.path, 'fields.0.value', String(bad))
})
check('a photo’s bytes aren’t read through, nor a record that holds itself', () => {
  eq(numberFault({ ref: new Float32Array([1.5]) }), null)
  const loop = { value: 1 }
  loop.self = loop
  eq(numberFault(loop), null)
})
check('too large is said as that, the rest as a fault', () => {
  eq([1e16, -1e16, Infinity].map((value) => numberFaultWords({ value })), Array(3).fill('That number is too large to save.'))
  eq([7.5, NaN].map((value) => numberFaultWords({ value })), Array(2).fill('That wasn’t saved: one of its numbers can’t be kept.'))
})

// ---- the forms -----------------------------------------------------------------
// Each is given figures no place count holds, and has to answer with numbers,
// all of them whole. `least` is how many, so a form that drops what is typed
// into it doesn't pass for one that rounds.
const TYPED = ['1.5', '0.1', '7.35', '1234.56789', '0.333333333', '2.675', '99.995']
const METRIC = { system: 'metric', now: new Date('2026-12-08T12:00:00Z') }
const count = (v) => (typeof v === 'number' ? 1 : v && typeof v === 'object' ? Object.values(v).reduce((n, x) => n + count(x), 0) : 0)
function whole(name, least, build) {
  check(name, () => {
    let seen = 0
    build((label, record) => {
      const fault = numberFault(record)
      if (fault) throw new Error(`${label}: ${fault.path || 'it'} is ${fault.value}`)
      seen += count(record)
    })
    if (seen < least) throw new Error(`only ${seen} numbers came back, expected ${least} or more`)
  })
}
const number = (config, inputMethod = 'value') => buildFields({ name: 'x', substrate: 'number', inputMethod, config }, METRIC)

whole('an amount’s places, quick picks and steps', 140, (is) => {
  for (const x of TYPED) {
    for (const scale of [0, 1, 2, 3, 6]) is(`${x} at ${scale}`, number({ unit: 'z', scale, presets: [{ id: 'a', value: x, op: 'add' }, { id: 'b', value: x, op: 'set' }] }))
    is(`a counter stepping by ${x}`, number({ step: x, presets: [{ id: 'a', value: x, op: 'add' }] }, 'counter'))
    is(`a rating from ${x}`, number({ rating: { min: x, max: '100.7' } }, 'rating'))
  }
})
check('a fractional place count is a whole one, the one its figures are kept at', () => {
  for (const [typed, want] of [['1.5', 1], [2.675, 2], [0.333, 0], [6.9, 6], ['x', 0], [-1, 0], [9, 6]]) {
    const built = number({ unit: 'z', scale: typed, presets: [{ id: 'a', value: '7.35', op: 'set' }] })
    eq(built.scale ?? 0, want, `scale ${typed}`)
    eq(built.presets[0].value, toStored(7.35, want), `7.35 at ${typed}`)
  }
})
whole('a day’s amount, as the log sheet writes it', 140, (is) => {
  const specs = [0, 1, 3].map((scale) => ({ unit: 'z', scale })).concat(Object.entries(DIMENSIONS).map(([dimension, d]) => ({ dimension, unit: d.base, scale: d.scale })))
  for (const x of TYPED) for (const spec of specs) for (const goal of [undefined, { type: 'reach', aggregation: 'sum', targetValue: 1000 }]) {
    const t = { uri: 'at://did:plc:me/app.ethogram.number/a', substrate: 'number', value: { name: 'x', inputMethod: 'value', ...spec, ...(goal ? { goal } : {}) } }
    is(`${x} ${spec.dimension || spec.scale}`, { value: numberWrite(t, amountPlan(t, [], '2026-12-08'), '2026-12-08', Number(x)).value })
  }
})
whole('a measured figure, in every unit', 100, (is) => {
  for (const x of TYPED) for (const dimension of Object.keys(DIMENSIONS)) for (const unit of Object.keys(UNITS).filter((u) => isUnitOf(u, dimension))) is(`${x} ${unit}`, { value: displayToStored(Number(x), measureOfSpec({ dimension }), { unit }) })
})
whole('a form’s and a game’s columns, and their rows', 119, (is) => {
  const cols = (x) => [
    { id: '1', key: 'a', label: 'A', type: 'number', scale: x, min: x, max: x },
    { id: '2', key: 'b', label: 'B', type: 'rating', rating: { min: x, max: '100.5' } },
    { id: '3', key: 'c', label: 'C', type: 'duration', unit: 'min', scale: x },
  ]
  for (const x of TYPED) {
    is(`a form’s, ${x}`, buildFields({ name: 'x', substrate: 'dataset', inputMethod: 'form', config: { fields: cols(x), rollups: [{ id: 'r', key: 'r', label: 'R', expr: 'a * b', scale: x }] } }, METRIC))
    is(`a game’s, ${x}`, buildFields({ name: 'x', substrate: 'game', config: { roundFields: cols(x) } }, METRIC))
    const defs = [{ key: 'a', type: 'number', scale: 1 }, { key: 'b', type: 'rating' }, { key: 'c', type: 'duration', unit: 'min' }, { key: 'd', type: 'number' }]
    is(`a row, ${x}`, draftToFields(defs, { a: x, b: x, c: x, d: x }))
    is(`a round, ${x}`, roundFromDraft([defs[0], defs[3]], { mine: { a: x, d: x }, opp: { a: x, d: x } }))
  }
})
whole('a goal’s figures', 300, (is) => {
  const kinds = [['number', 'value', 2], ['number', 'counter', 0], ['number', 'rating', 0], ['time', 'clock', 0], ['list', 'note', 0], ['dataset', 'form', 0], ['game', 'scorecard', 0]]
  for (const x of TYPED) for (const [substrate, inputMethod, scale] of kinds) for (const type of ['streak', 'reach', 'range', 'limit']) {
    const ctx = goalContext({ type, substrate, inputMethod, scale, unit: 'z', rating: { min: 1, max: 5 } })
    const typed = { targetValue: x, min: x, max: '100.99', startValue: x, rollingWindowDays: x, timesPerPeriod: x, rate: x, targetHours: x, targetMinutes: x, minHours: x, checkpoints: [{ id: 'c', text: x, value: x, date: '' }], deadline: '2027-12-31' }
    is(`${substrate} ${type} ${x}`, goalFromForm({ ...goalFormFrom({ type }, ctx), ...typed }, ctx))
  }
})
whole('a challenge’s target', 60, (is) => {
  const metrics = [{ substrate: 'number', inputMethod: 'value', unit: 'z', scale: 1 }, { substrate: 'number', inputMethod: 'counter', scale: 0 }, { substrate: 'time' }, { substrate: 'list' }, { substrate: 'number', inputMethod: 'value', dimension: 'distance', unit: 'm', scale: 3 }]
  for (const x of TYPED) for (const m of metrics) {
    is(`${m.substrate} ${x}`, goalForWin('reach', m, x))
    is(`${m.substrate} ${x}, edited`, { targetValue: targetToStored({ substrate: m.substrate, goal: { type: 'reach' }, template: m }, x) })
  }
})
whole('every preset, in both systems', 200, (is) => {
  for (const p of Object.values(PRESETS)) for (const system of ['metric', 'imperial']) is(`${p.id} ${system}`, buildPresetFields(p, { system }))
})
whole('an imported workout, and what another app’s records add up to', 50, (is) => {
  const run = { substrate: 'dataset', value: { ...buildPresetFields(PRESETS['workout-run'], { system: 'metric' }), entryMode: 'workout', sport: 'run' } }
  for (const x of TYPED) {
    const n = Number(x)
    is(`a run, ${x}`, importFields(run, { distance: 1000 + n, moving: 600 + n, elevation: n, hr: 120 + n, hrMax: 150 + n, cadence: 160 + n, cadenceUnit: 'spm', calories: 300 + n }))
    const records = [1, 2, 3].map((d) => ({ n: n * d, createdAt: `2026-12-0${d}T12:00:00Z` }))
    for (const scale of [0, 2]) is(`a sum of ${x}`, deriveEntries(records, { collection: 'com.example.a', metric: 'sum', field: 'n' }, scale))
  }
})
check('a figure typed with more places than it keeps is rounded to them', () => {
  eq(TYPED.map((x) => toStored(typedNumber(x), 1)), [15, 1, 74, 12346, 3, 27, 1000])
})

// ---- the schemas ---------------------------------------------------------------
const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
const tmp = mkdtempSync(path.join(tmpdir(), 'lexicons-'))
/** The lint over a copy of lexicons/ with `edit` made to one: `{ code, said }`. */
function lint(name, edit) {
  const dir = path.join(tmp, String(Math.random()).slice(2))
  cpSync(path.join(ROOT, 'lexicons'), dir, { recursive: true })
  if (name) {
    const file = path.join(dir, `app.ethogram.${name}.json`)
    const doc = JSON.parse(readFileSync(file, 'utf8'))
    edit(doc.defs)
    writeFileSync(file, JSON.stringify(doc))
  }
  const run = spawnSync(process.execPath, [path.join(ROOT, 'scripts/validate-lexicons.js'), dir], { encoding: 'utf8' })
  return { code: run.status, said: run.stderr }
}
try {
  check('the lexicons as they are pass the lint', () => eq(lint(), { code: 0, said: '' }))
  for (const [what, name, edit, words] of [
    ['a record’s field', 'entry', (d) => (d.main.record.properties.value.type = 'float'), 'record.value: "float" is not a lexicon type (atproto has no floats'],
    ['a list’s items', 'checkins', (d) => (d.main.record.properties.odd = { type: 'array', items: { type: 'number' } }), 'record.odd[]: "number" is not a lexicon type (atproto has no floats'],
    ['a shared definition’s', 'entry', (d) => (d.fieldValue.properties.value.type = 'double'), '#fieldValue.value: "double" is not a lexicon type (atproto has no floats'],
    ['a type misspelt', 'folder', (d) => (d.main.record.properties.name.type = 'sting'), 'record.name: "sting" is not a lexicon type'],
    ['a type left out', 'folder', (d) => delete d.main.record.properties.name.type, 'record.name: has no type'],
    ['an integer’s own limits', 'entry', (d) => (d.main.record.properties.value.maximum = 1.5), 'record.value: maximum must be a whole number'],
  ]) {
    check(`the lint refuses ${what}`, () => {
      const { code, said } = lint(name, edit)
      eq(code, 1, 'exit code')
      if (!said.includes(words)) throw new Error(`it said ${JSON.stringify(said)}, not ${JSON.stringify(words)}`)
    })
  }
} finally {
  rmSync(tmp, { recursive: true, force: true })
}

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
