// Which trackers are about someone's health, so nobody's health starts
// Public without them saying so (D-35). Pure, no imports: the store, New
// tracker, first run, New area and Track this too all ask it, and the iOS app
// keeps a copy (TrackerKit's Util/Health/HealthData.swift). Change one, change
// both: scripts/check-health-data.mjs and HealthDataTests.swift hold the same
// cases.
//
// A new tracker starts as the account's "New trackers start as", Public until
// it is changed. A health one has no start at all: it can't be made until who
// can see it is picked. Health is:
//
//   - anything linked to Apple Health (a `health` link on the record; only
//     the iOS app makes one)
//   - one logged by hand whose name says weight, sleep, mood, therapy, heart
//     rate, blood pressure, cycle, symptoms, medication, vitamins, alcohol or
//     smoking, or whose unit is bpm or mmHg (therapy, vitamins and smoking
//     since D-60, whose ideas name them)
//   - a workout's heart rate columns (`isHeartKey`), whatever the workout's
//     own answer
//
// Water, steps and workouts logged by hand are ordinary trackers.
//
// A name is matched by English words, so this misses some ("Fibro", a name in
// another language), which start as any tracker does, and asks about a few
// that aren't health ("Cycle to work"). Asking costs one press and a miss can
// publish something, so a word that could go either way is in the list. A
// form's own columns aren't read: a strength log's Weight is the bar's.

const words = (list) => list.trim().split(/\s+/)

/** One word of a name that makes it a health one, by what it is about. */
export const HEALTH_WORDS = Object.freeze(
  words(`
  weight weigh weighing bodyweight bmi
  sleep sleeps sleeping slept asleep nap naps insomnia
  mood moods anxiety anxious depression depressed
  therapy therapist counselling counseling
  heartrate heartbeat pulse hrv ecg palpitations
  systolic diastolic hypertension
  cycle period periods menstrual menstruation menopause ovulation fertility pregnancy pregnant pms
  symptom symptoms migraine migraines headache headaches pain pains nausea cramps seizure seizures fatigue fever asthma allergy allergies
  medication medications medicine medicines meds pill pills prescription prescriptions insulin glucose inhaler antidepressant antidepressants antibiotic antibiotics dose doses dosage
  vitamin vitamins supplement supplements
  alcohol alcoholic drinks sober sobriety
  smoking smoke cigarette cigarettes vape vaping nicotine tobacco
  `),
)

/** Words that only say it together, in order. */
export const HEALTH_PHRASES = Object.freeze([
  'body fat',
  'body mass',
  'heart rate',
  'blood pressure',
  'blood sugar',
  'blood oxygen',
  'state of mind',
  'mental health',
  'birth control',
  'no drinking',
  'quit drinking',
  'stop drinking',
  'dry january',
])

/** Units nothing but a body is measured in here (a metronome's bpm is asked about too). */
export const HEALTH_UNITS = Object.freeze(['bpm', 'mmhg'])

const WORDS = new Set(HEALTH_WORDS)
const UNITS = new Set(HEALTH_UNITS)

// "Heart-rate, résumé 2" → ['heart', 'rate', 'resume']: runs of a to z, with
// case and accents gone, so nothing else in a name matters.
const tokens = (s) =>
  String(s ?? '')
    .normalize('NFKD')
    .replace(/[\u0300-\u036f]/g, '')
    .toLowerCase()
    .match(/[a-z]+/g) || []

/** Does this name say health? */
export function namesHealth(name) {
  const list = tokens(name)
  if (list.some((w) => WORDS.has(w))) return true
  const said = ` ${list.join(' ')} `
  return HEALTH_PHRASES.some((p) => said.includes(` ${p} `))
}

const unitSaysHealth = (unit) => UNITS.has(tokens(unit).join(''))

/** Is this tracker record (yours, someone else's or a preset) a health one? */
export function isHealthRecord(value) {
  if (!value || typeof value !== 'object') return false
  return !!(value.health && typeof value.health === 'object') || namesHealth(value.name) || unitSaysHealth(value.unit)
}

/** Is the tracker this draft makes a health one? Read as it is typed. */
export function isHealthDraft(draft) {
  if (!draft) return false
  return namesHealth(draft.name) || unitSaysHealth(draft.config?.unit)
}

// ---- a workout's heart rate ---------------------------------------------------------

const HEART_KEYS = Object.freeze(['hr', 'hrMax'])

/** Is this one of a workout's heart rate columns (utils/workout.js's fixed keys)? */
export const isHeartKey = (key) => HEART_KEYS.includes(key)

const isWorkoutValue = (value) => value?.entryMode === 'workout' && Array.isArray(value.fields)

// A heart rate column with no visibility of its own, which reads as public.
const saysNothing = (f) => isHeartKey(f?.key) && f.visibility !== 'unlisted' && f.visibility !== 'private'

/** Does this workout's record have a heart rate column that would be as visible as the workout? */
export function hasOpenHeart(value) {
  return isWorkoutValue(value) && value.fields.some(saysNothing)
}

/**
 * An editor's column rows with each heart rate one waiting for its answer:
 * `undecided` is the row's own mark, never written (dataset.serializeFields
 * writes one still undecided as Off your profile). One that holds a
 * visibility already has an answer.
 */
export function askHeart(rows) {
  return (rows || []).map((r) => (isHeartKey(r?.key) && !r.visibility ? { ...r, undecided: true } : r))
}

/**
 * A workout's record with those columns answered: 'public' leaves them as they
 * are (absent is public), anything else keeps them Off your profile. The same
 * record when there is nothing to change.
 */
export function withHeartVisibility(value, visibility) {
  if (visibility === 'public' || !hasOpenHeart(value)) return value
  return { ...value, fields: value.fields.map((f) => (saysNothing(f) ? { ...f, visibility: 'unlisted' } : f)) }
}

// ---- the account's default ------------------------------------------------------------

/**
 * What a new tracker that isn't a health one starts as: the account's
 * `defaultVisibility`, 'public' when it was never set. `known` false says the
 * preferences record hasn't been read, so what the account chose isn't known:
 * then 'unlisted', and so for a value this app doesn't know, since a tracker
 * can be made Public later and a published one can't be taken back. And so
 * where the record says the choice is kept in the private space
 * (`inPrivateSpace`, D-50) and that couldn't be read.
 */
export function startsAs(preferences, { known = true } = {}) {
  const v = preferences?.defaultVisibility
  if (v === 'public' || v === 'unlisted') return v
  return v == null && !preferences?.inPrivateSpace && (known || !!preferences) ? 'public' : 'unlisted'
}

// ---- asking ----------------------------------------------------------------------------

/**
 * What has to be picked before a tracker is made in the public repo from this
 * record (a copy, a template's preset), when it would start as `starts`:
 * `{ tracker, heart }`. A workout's heart rate is asked only while the tracker
 * would be Public, since it is never more visible than its tracker.
 */
export function healthAsks(value, starts = 'public') {
  const tracker = isHealthRecord(value)
  return { tracker, heart: hasOpenHeart(value) && (tracker || starts === 'public') }
}

/** What stops New tracker while a health one has no answer. */
export const PICK_WHO = 'Pick who can see it to continue'

/**
 * The same over a list of trackers (first run, New area), each by its name:
 * "Pick who can see Sleep to go on." Past two it doesn't name them. '' for none.
 */
export function pickEachWords(names) {
  const list = (names || []).filter(Boolean)
  if (!list.length) return ''
  return `Pick who can see ${list.length > 2 ? 'each one' : list.join(' and ')} to go on.`
}

/** The same for a workout's heart rate columns: "Pick who can see average heart rate to continue". */
export function pickHeartWords(label) {
  const name = String(label || '').trim() || 'heart rate'
  return `Pick who can see ${name.charAt(0).toLowerCase()}${name.slice(1)} to continue`
}
