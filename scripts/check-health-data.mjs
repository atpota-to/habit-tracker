// Which trackers are about health, and what a new tracker starts as (D-35):
// src/utils/healthData.js. The names below are HealthDataTests.swift's too:
// change one, change both.
//
//   node scripts/check-health-data.mjs
import * as H from '../src/utils/healthData.js'
import { PRESETS } from '../src/constants/onboardingPresets.js'
import { serializeFields } from '../src/utils/dataset.js'
import { workoutColumns } from '../src/utils/workout.js'

let passed = 0
let failed = 0
const ok = (v, msg) => {
  if (v) passed++
  else {
    failed++
    console.error(`  ✗ ${msg}`)
  }
}
const eq = (a, b, msg) => ok(JSON.stringify(a) === JSON.stringify(b), `${msg}: got ${JSON.stringify(a)}, want ${JSON.stringify(b)}`)

const HEALTH = [
  'Weight', 'Sleep', 'Mood', 'Resting heart rate', 'Blood pressure', 'Cycle', 'Period', 'Migraines', 'Back pain', 'Medication',
  'Alcohol', 'No drinking', 'Dry January', 'Hours slept', 'State of mind', 'Birth control', 'Body fat', 'HRV', 'Weigh-in',
  'SLEEP', 'Sléep', 'Heart-rate', 'heart  rate', 'Sleep 2', 'Weight (kg)', 'My mood today', 'Cycle to work',
  'Therapy notes', 'Cigarettes', 'Quit smoking', 'Vitamins',
]
const ORDINARY = [
  'Water', 'Steps', 'Run', 'Running', 'Cycling', 'Swim', 'Reading', 'Coffee', 'Meditation', 'Stretching', 'Journal', 'Strength log',
  'Drinking water', 'Weightlifting', 'Lift weights', 'Paint', 'Painting', 'Spring planting', 'Moodboard', 'Bicycle', 'Wine journal',
  'Beer log', 'Rate a film', 'Heart of the Sea', 'Fibro', 'Schlaf', '体重', '', null, undefined, 42,
  'Energy', 'Floss', 'Screen time', 'Sweets', 'Gratitude', 'Time outside',
]
for (const n of HEALTH) ok(H.namesHealth(n), `"${n}" is about health`)
for (const n of ORDINARY) ok(!H.namesHealth(n), `"${n}" is not`)

const one = [...H.HEALTH_WORDS, ...H.HEALTH_PHRASES.flatMap((p) => p.split(' ')), ...H.HEALTH_UNITS]
ok(one.every((w) => /^[a-z]+$/.test(w)), 'the lists are plain lower-case words')
ok(new Set(H.HEALTH_WORDS).size === H.HEALTH_WORDS.length, 'no word is there twice')

ok(H.isHealthRecord({ name: 'Drummer', unit: 'BPM' }) && H.isHealthRecord({ name: 'BP', unit: 'mm Hg' }), 'a unit says so too')
ok(H.isHealthRecord({ name: 'Steps', health: { metric: 'steps' } }), 'so does a link to Apple Health')
ok(!H.isHealthRecord({ name: 'Steps', health: true }) && !H.isHealthRecord({ name: 'Water', unit: 'glasses' }) && !H.isHealthRecord(null), 'nothing else does')
ok(!H.isHealthRecord({ name: 'Strength log', fields: [{ key: 'weight', label: 'Weight', type: 'number' }] }), 'a form’s columns aren’t read')
ok(H.isHealthDraft({ name: 'Sleep', config: {} }) && H.isHealthDraft({ name: 'Rest', config: { unit: 'bpm' } }) && !H.isHealthDraft({ name: 'Water' }) && !H.isHealthDraft(null), 'a draft reads the same')
eq(Object.values(PRESETS).filter(H.isHealthRecord).map((p) => p.id).sort(), ['athlete-rhr', 'gen-mood', 'gen-sleep', 'health-medication', 'health-pressure', 'health-symptoms', 'health-vitamins', 'health-weight', 'less-alcohol', 'less-smoking', 'mind-therapy'], 'the catalogue’s health trackers')

// ---- the account's default
eq([H.startsAs(null), H.startsAs({}), H.startsAs({ defaultVisibility: 'public' })], ['public', 'public', 'public'], 'Public until it is changed')
eq([H.startsAs({ defaultVisibility: 'unlisted' }), H.startsAs({ defaultVisibility: 'later' })], ['unlisted', 'unlisted'], 'the account’s choice, and one this app doesn’t know')
eq([H.startsAs({ inPrivateSpace: true }), H.startsAs({ inPrivateSpace: true, defaultVisibility: 'public' })], ['unlisted', 'public'], 'one kept where it can’t be read is never taken for Public')
eq([H.startsAs(null, { known: false }), H.startsAs({}, { known: false })], ['unlisted', 'public'], 'a record that hasn’t been read is never taken for Public')

// ---- a workout's heart rate
const run = { name: 'Running', entryMode: 'workout', sport: 'run', fields: workoutColumns('run') }
const plain = { ...run, entryMode: undefined }
ok(H.hasOpenHeart(run) && !H.hasOpenHeart(plain) && !H.hasOpenHeart(null), 'a workout’s heart rate column, not a form’s')
eq(H.healthAsks(run), { tracker: false, heart: true }, 'a Public workout asks about its heart rate')
eq(H.healthAsks(run, 'unlisted'), { tracker: false, heart: false }, 'one off your profile doesn’t')
eq(H.healthAsks({ ...run, name: 'Cycle to work' }, 'unlisted'), { tracker: true, heart: true }, 'one asked about itself may turn out Public')
eq(H.healthAsks({ name: 'Water' }), { tracker: false, heart: false }, 'an ordinary tracker asks nothing')
ok(H.withHeartVisibility(run, 'public') === run && H.withHeartVisibility(plain) === plain, 'Public leaves the record as it is')
const off = H.withHeartVisibility(run)
eq(off.fields.filter((f) => f.visibility).map((f) => [f.key, f.visibility]), [['hr', 'unlisted']], 'unasked, heart rate alone is off your profile')
ok(!H.hasOpenHeart(off) && H.withHeartVisibility(off) === off, 'and is answered')
const kept = { ...run, fields: run.fields.map((f) => (f.key === 'hr' ? { ...f, visibility: 'private' } : f)) }
ok(H.withHeartVisibility(kept) === kept, 'a private one stays private')
const rows = H.askHeart(run.fields)
eq(rows.filter((r) => r.undecided).map((r) => r.key), ['hr'], 'an editor’s row waits for its answer')
ok(!H.askHeart(kept.fields).some((r) => r.undecided), 'not one that has it')
eq(serializeFields(rows, { withVisibility: true }).filter((f) => f.visibility || f.undecided).map((f) => [f.key, f.visibility, f.undecided]), [['hr', 'unlisted', undefined]], 'left waiting it is never written public, nor is the mark')

// ---- the words
eq([H.pickEachWords([]), H.pickEachWords(['Sleep']), H.pickEachWords(['Sleep', 'Mood']), H.pickEachWords(['Sleep', 'Mood', 'Weight'])], ['', 'Pick who can see Sleep to go on.', 'Pick who can see Sleep and Mood to go on.', 'Pick who can see each one to go on.'], 'what is still to be picked')

console.log(`check-health-data: ${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
