#!/usr/bin/env node
// Asserts src/utils/checkinSetup.js (the check-in setup screens' model, plan
// P3.9): the schedule in words, the list rows against the preview fixture,
// the draft round trip (record shape out, device times out, never a clock
// time in the record), a `times` count kept as the record's shape across
// devices (a slot with no time here, more times here than the count, and
// moved only by the slot added or taken out, never to the slots shown),
// validation (the 64 trackers, duplicate times), only the questions edited
// here written back, the tracker choices (space and auto-tracked trackers
// blocked and never counted as asked, archived ones only while included),
// the accessible move, the name suggestion, the privacy line and the
// account-wide pause words. Pure Node: `node scripts/check-checkin-setup.mjs`.
import assert from 'node:assert/strict'
import { buildFixture, PREVIEW_DID, CHECKIN_DEVICE_KEYS } from './preview/fixture.mjs'
import * as S from '../src/utils/checkinSetup.js'
import { setTimeFormatViewer } from '../src/utils/timeOfDay.js'

// The times below are written as the artboards write them (20:30); how each reads
// by default, 8:30 PM, is check-time-format's (D-64).
setTimeFormatViewer('24h')

let passed = 0
let failed = 0
function check(name, fn) {
  try {
    fn()
    passed++
  } catch (e) {
    failed++
    console.error(`FAIL ${name}\n  ${e.message.split('\n').join('\n  ')}`)
  }
}
const eq = (a, b, msg) => assert.deepEqual(a, b, msg)

const NOW = new Date(2026, 9, 18, 20, 20) // Sunday 18 October 2026, 20:20 (the artboards' moment)

// ---------------------------------------------------------------- words
check('howMany', () => {
  eq(S.howMany(1), 'Once')
  eq(S.howMany(2), 'Twice')
  eq(S.howMany(3), '3 times')
  eq(S.howMany(0), 'Once', 'clamped to 1')
  eq(S.howMany(99), '24 times', 'clamped to 24')
})
check('joinWords', () => {
  eq(S.joinWords([]), '')
  eq(S.joinWords(['a']), 'a')
  eq(S.joinWords(['a', 'b']), 'a and b')
  eq(S.joinWords(['a', 'b', 'c']), 'a, b and c')
})
check('daysPhrase', () => {
  eq(S.daysPhrase(undefined).lead, 'Every day')
  eq(S.daysPhrase([]).lead, 'Every day')
  eq(S.daysPhrase([7, 6, 5, 4, 3, 2, 1]).lead, 'Every day')
  eq(S.daysPhrase([1, 2, 3, 4, 5]).lead, 'Weekdays')
  eq(S.daysPhrase([7, 6]).tail, 'on weekends')
  eq(S.daysPhrase([5, 1, 3]).lead, 'Mon, Wed and Fri', 'Monday first, sorted')
  eq(S.daysPhrase([0, 8, 2]).lead, 'Tue', 'invalid days dropped')
})
check('cleanTimes', () => {
  eq(S.cleanTimes(['20:30', '7:00', '20:30', '', 'nope', '25:00']), ['07:00', '20:30'])
})
check('scheduleWords: the four kinds', () => {
  const times = { schedule: { kind: 'times', count: 1 } }
  eq(S.scheduleWords(times, { times: ['20:30'] }), 'Every day at 20:30')
  eq(S.scheduleWords({ schedule: { kind: 'times', count: 2, days: [1, 2, 3, 4, 5] } }, { times: ['12:30', '07:00'] }), 'Weekdays at 07:00 and 12:30')
  eq(S.scheduleWords(times, {}), 'Every day · no time on this device yet', 'a second device')
  eq(S.scheduleWords({ schedule: { kind: 'times', count: 2 } }, {}), 'Every day · no times on this device yet')
  eq(S.scheduleWords({ schedule: { kind: 'times', count: 1 } }, { times: ['07:00', '20:30'] }), 'Every day at 07:00', 'only `count` times')
  eq(S.scheduleWords({ schedule: { kind: 'times', count: 2 } }, { times: ['20:30'] }), 'Every day at 20:30 · one more with no time on this device yet', 'a slot with no time here is still said')
  eq(S.scheduleWords({ schedule: { kind: 'times', count: 3 } }, { times: ['20:30'] }), 'Every day at 20:30 · 2 more with no time on this device yet')
  eq(S.scheduleWords({ schedule: { kind: 'random', count: 3 } }, { window: { from: '10:00', to: '20:00' } }), '3 times between 10:00 and 20:00')
  eq(S.scheduleWords({ schedule: { kind: 'random', count: 3 } }, {}), '3 times between 10:00 and 20:00', 'the default window')
  eq(S.scheduleWords({ schedule: { kind: 'random', count: 2, days: [6, 7] } }, { window: { start: '09:00', end: '17:00' } }), 'Twice between 09:00 and 17:00 on weekends')
  eq(S.scheduleWords({ schedule: { kind: 'count', count: 2, period: 'week' } }), 'Twice a week')
  eq(S.scheduleWords({ schedule: { kind: 'count', count: 1 } }), 'Once a day')
  eq(S.scheduleWords({ schedule: { kind: 'anytime' } }), 'When you start it')
  eq(S.scheduleWords({ schedule: { kind: 'hourly' } }), 'When you start it', 'an unknown kind reads as anytime')
  eq(S.scheduleWords({}), 'When you start it')
})
check('no schedule words promise a reminder', () => {
  const all = [
    S.scheduleWords({ schedule: { kind: 'times', count: 1 } }, { times: ['20:30'] }),
    S.scheduleWords({ schedule: { kind: 'random', count: 3 } }, {}),
  ].join(' ')
  assert.ok(!/remind|notif|we.ll ask/i.test(all), all)
})
check('trackerCount', () => {
  eq(S.trackerCount(0), 'No trackers')
  eq(S.trackerCount(1), '1 tracker')
  eq(S.trackerCount(6), '6 trackers')
})

// ---------------------------------------------------------------- the fixture's rows
function fixture(variant) {
  const f = buildFixture(PREVIEW_DID, NOW, { variant })
  const dev = JSON.parse(f.storage[CHECKIN_DEVICE_KEYS.settings(PREVIEW_DID)] || '{}')
  const byUri = new Map(f.snapshot.trackers.map((t) => [t.uri, t]))
  return { f, dev, byUri, list: f.snapshot.checkins?.value?.checkins || [], trackers: f.snapshot.trackers }
}
check('fixture rows (D16 Check-ins list)', () => {
  const { dev, byUri, list } = fixture('count')
  const rows = list.map((c) => S.checkinRow(c, dev[c.id] || {}, byUri))
  eq(
    rows.map((r) => [r.title, r.subtitle, r.paused]),
    [
      ['Morning', 'Every day at 07:00 · 2 trackers', false],
      ['Evening', 'Every day at 20:30 · 6 trackers', false],
      ['Mood', '3 times between 10:00 and 20:00 · 1 tracker', true],
      ['Weigh in', 'Twice a week · 1 tracker', false],
    ],
  )
})
check('askedTrackers skips missing, archived and space trackers', () => {
  const { byUri, trackers } = fixture()
  const run = trackers.find((t) => t.value.name === 'Run')
  const archived = { ...trackers[1], uri: 'at://x/app.ethogram.number/arch', value: { ...trackers[1].value, archivedAt: NOW.toISOString() } }
  const space = { uri: 'at:space/did:plc:a/app.ethogram.personal/self/did:plc:a/app.ethogram.number/p', space: 'at:space/did:plc:a/app.ethogram.personal/self', value: { name: 'Pulse' } }
  const m = new Map(byUri)
  m.set(archived.uri, archived)
  m.set(space.uri, space)
  const got = S.askedTrackers({ trackers: [run.uri, 'at://gone/x/y', archived.uri, space.uri, run.uri] }, m)
  eq(got.map((t) => t.value.name), ['Run'])
})

// ---------------------------------------------------------------- pause words
check('pauseState and untilWords', () => {
  eq(S.pauseState(null, NOW), { paused: false, until: null })
  eq(S.pauseState({ value: { pausedUntil: '2020-01-01T00:00:00Z' } }, NOW).paused, false, 'past')
  const until = S.pauseEndFor('2026-10-26')
  eq(until.getHours(), 0)
  const st = S.pauseState({ value: { pausedUntil: until.toISOString() } }, NOW)
  eq(st.paused, true)
  eq(S.untilWords(st.until, NOW, 'en-GB'), 'Monday 26 October')
  eq(S.untilWords(st.until, NOW, 'en-US'), 'Monday, October 26', 'the locale orders the date')
  assert.match(S.untilWords(new Date(2027, 0, 4), NOW, 'en-GB'), /^Monday,? 4 January 2027$/, 'another year says it')
  eq(S.untilWords(new Date(2026, 9, 20, 14, 0), NOW, 'en-GB'), 'Tuesday 20 October, 14:00', 'not at midnight')
  eq(S.pauseEndFor('2026-02-30'), null)
  eq(S.dayAfter(NOW, 1), '2026-10-19')
  eq(S.dayAfter(NOW, 7), '2026-10-25')
})

// ---------------------------------------------------------------- drafts
check('draftFrom an existing times check-in, round trip', () => {
  const { dev, list, trackers } = fixture()
  const evening = list.find((c) => c.id === 'evening')
  const d = S.draftFrom(evening, dev.evening, { trackers })
  eq(d.name, 'Evening')
  eq(d.kind, 'times')
  eq(d.times, ['20:30'])
  eq(d.timesCount, 1)
  eq(d.days, S.ALL_DAYS)
  eq(d.trackers, evening.trackers)
  eq(d.paused, false)
  eq(S.scheduleFromDraft(d), { kind: 'times', count: 1 })
  eq(S.deviceFromDraft(d), { times: ['20:30'], window: null })
  eq(d.prompts, {}, 'no question is held until it is edited here')
  eq(S.validateDraft(d), {})
  eq(S.timesNote(d), '')
  eq(S.draftKey(d), S.draftKey(S.draftFrom(evening, dev.evening, { trackers })), 'stable')
})
check('a second device: a stored times check-in with no time here saves as it is', () => {
  const { list } = fixture()
  const evening = list.find((c) => c.id === 'evening')
  const d = S.draftFrom(evening, {}, {})
  eq(d.times, [''])
  eq(S.validateDraft(d).times, undefined, 'pausing or renaming needs no time here')
  const renamed = { ...d, name: 'Night', paused: true }
  eq(S.scheduleFromDraft(renamed), { kind: 'times', count: 1 }, 'the count stays')
  eq(S.deviceFromDraft(renamed), { times: [], window: null })
  eq(S.timesNote(d), 'A time left empty isn’t set on this device, so that one shows up when you open the app.')
})
check('count 2 with one time on this device: two slots, the count kept', () => {
  const c = { id: 'evening', name: 'Evening', trackers: [], schedule: { kind: 'times', count: 2 } }
  const d = S.draftFrom(c, { times: ['20:30'] }, {})
  eq(d.times, ['20:30', ''])
  eq(d.timesCount, 2)
  const renamed = { ...d, name: 'Night' }
  eq(S.scheduleFromDraft(renamed), { kind: 'times', count: 2 }, 'a rename never rewrites the count')
  eq(S.deviceFromDraft(renamed), { times: ['20:30'], window: null })
  eq(S.validateDraft(renamed, { asked: 1 }), {})
  eq(S.draftKey(d), S.draftKey(S.draftFrom(c, { times: ['20:30'] }, {})), 'nothing unsaved')
  const fewer = { ...d, ...S.removeTimeSlot(d, 1) }
  eq([fewer.times, S.scheduleFromDraft(fewer).count], [['20:30'], 1], 'taking a slot out lowers it')
  const more = { ...d, ...S.addTimeSlot(d) }
  eq([more.times, S.scheduleFromDraft(more).count], [['20:30', '', ''], 3], 'adding one raises it')
})
check('two times on this device with count 1: both kept, the count kept', () => {
  const c = { id: 'evening', name: 'Evening', trackers: [], schedule: { kind: 'times', count: 1 } }
  const d = S.draftFrom(c, { times: ['20:30', '07:30'] }, {})
  eq(d.times, ['07:30', '20:30'], 'every time this device has')
  const renamed = { ...d, name: 'Night' }
  eq(S.scheduleFromDraft(renamed), { kind: 'times', count: 1 })
  eq(S.deviceFromDraft(renamed), { times: ['07:30', '20:30'], window: null }, 'never cut to the count')
  eq(S.timesNote(d), 'It asks once a day, so this device uses the earliest one.')
  const two = { ...c, schedule: { kind: 'times', count: 2 } }
  eq(S.timesNote(S.draftFrom(two, { times: ['07:30', '12:00', '20:30'] }, {})), 'It asks twice a day, so this device uses the earliest 2.')
})
check('more times here than the count: a slot added or taken out moves the count by that slot only', () => {
  // The review's case: /check-ins/evening is count 1, and this device has 07:30, 12:30 and 20:30.
  const c = { id: 'evening', name: 'Evening', trackers: [], schedule: { kind: 'times', count: 1 } }
  const dev = { times: ['07:30', '12:30', '20:30'] }
  const d = S.draftFrom(c, dev, {})
  eq([d.times, d.spare, d.timesCount], [['07:30', '12:30', '20:30'], [false, true, true], 1], 'the latest two are spare')
  eq(S.timesNote(d), 'It asks once a day, so this device uses the earliest one.')

  const lessHere = { ...d, ...S.removeTimeSlot(d, 2) }
  eq(S.scheduleFromDraft(lessHere), { kind: 'times', count: 1 }, 'taking 20:30 out keeps the count for every device')
  eq(S.deviceFromDraft(lessHere), { times: ['07:30', '12:30'], window: null })
  eq(S.scheduleWords({ schedule: S.scheduleFromDraft(lessHere) }, S.deviceFromDraft(lessHere)), 'Every day at 07:30')
  eq(S.scheduleWords({ schedule: S.scheduleFromDraft(lessHere) }, { times: ['20:30'] }), 'Every day at 20:30', 'and another device still asks once')

  const more = { ...d, ...S.addTimeSlot(d) }
  eq([more.times, more.timesCount], [['07:30', '12:30', '20:30', ''], 2], 'adding a slot asks once more, not 4 times')
  eq(S.timesNote(more), 'It asks twice a day, so this device uses the earliest 2.')
  const back = { ...more, ...S.removeTimeSlot(more, 3) }
  eq(S.draftKey(back), S.draftKey(d), 'adding a slot and taking it out again leaves nothing unsaved')
  eq(back.spare, d.spare)
  const typed = { ...more, times: ['07:30', '12:30', '20:30', '22:00'] }
  eq(S.scheduleFromDraft({ ...typed, ...S.removeTimeSlot(typed, 3) }).count, 1, 'also once a time was typed in it')

  const firstOut = { ...d, ...S.removeTimeSlot(d, 0) }
  eq([firstOut.times, firstOut.spare, firstOut.timesCount], [['12:30', '20:30'], [false, true], 1], 'never fewer than once; a spare one takes its place')
  const cleared = { ...d, times: ['07:30', '12:30', ''] }
  eq(S.scheduleFromDraft({ ...cleared, ...S.removeTimeSlot(cleared, 2) }).count, 1, 'a spare one emptied, then taken out')
  const two = S.draftFrom({ ...c, schedule: { kind: 'times', count: 2 } }, dev, {})
  const twoCleared = { ...two, times: ['07:30', '12:30', ''] }
  eq(S.timesNote(twoCleared), '', 'with exactly `count` times an empty slot asks nothing, so no line says it shows up')
  eq(S.scheduleFromDraft({ ...twoCleared, ...S.removeTimeSlot(twoCleared, 2) }).count, 2, 'taking out the emptied spare one keeps twice')
  eq(S.removeTimeSlot(d, 3), null, 'no such slot')
  eq(S.removeTimeSlot(d, -1), null)

  let one = S.draftFrom(c, { times: ['07:30'] }, {})
  one = { ...one, ...S.removeTimeSlot(one, 0) }
  eq([one.times, one.spare, one.timesCount], [[''], [false], 1], 'the last slot out leaves an empty one, once a day')
})
check('no sequence of slot changes asks more often for taking a time out, or jumps for adding one', () => {
  // A seeded walk over add, take out and type from every starting shape.
  let seed = 7
  const rand = (n) => {
    seed = (seed * 1103515245 + 12345) % 2147483648
    return seed % n
  }
  const pool = ['06:00', '07:30', '09:15', '12:30', '15:00', '18:45', '20:30', '22:00', '']
  let steps = 0
  for (let count = 1; count <= 5; count++) {
    for (let have = 0; have <= 6; have++) {
      const c = { id: 'x', name: 'X', trackers: [], schedule: { kind: 'times', count } }
      let d = S.draftFrom(c, { times: pool.slice(0, have) }, {})
      const start = d
      for (let n = 0; n < 40; n++) {
        const before = d.timesCount
        const r = rand(3)
        if (r === 0) {
          const p = S.addTimeSlot(d)
          if (p) {
            d = { ...d, ...p }
            assert.equal(d.timesCount, before + 1, `add moves ${before} by one`)
          } else assert.equal(d.times.length, S.MAX_TIMES)
        } else if (r === 1) {
          const i = rand(d.times.length)
          const wasSpare = d.spare[i]
          d = { ...d, ...S.removeTimeSlot(d, i) }
          assert.ok(d.timesCount <= before, `taking out never raises ${before} to ${d.timesCount}`)
          if (wasSpare) assert.equal(d.timesCount, before, 'a spare one never changes it')
          else assert.equal(d.timesCount, Math.max(1, before - 1))
        } else {
          const i = rand(d.times.length)
          d = { ...d, times: d.times.map((t, j) => (j === i ? pool[rand(pool.length)] : t)) }
          assert.equal(d.timesCount, before, 'typing a time never changes it')
        }
        assert.equal(d.spare.length, d.times.length, 'a flag per slot')
        assert.equal(d.spare.filter((x) => !x).length, d.timesCount, 'the count is the slots that are not spare')
        assert.ok(d.timesCount >= 1 && d.times.length >= d.timesCount)
        assert.equal(S.scheduleFromDraft(d).count, d.timesCount)
        steps++
      }
      // Undo every add with its own slot, from the starting shape.
      let u = start
      for (let k = 0; k < 3; k++) u = { ...u, ...(S.addTimeSlot(u) || {}) }
      for (let k = 0; k < 3; k++) u = { ...u, ...S.removeTimeSlot(u, u.times.length - 1) }
      eq(S.draftKey(u), S.draftKey(start), `three slots added and taken out (count ${count}, ${have} here)`)
    }
  }
  assert.ok(steps > 1000)
})
check('turned into times here, it needs a time; new slots count when filled', () => {
  const c = { id: 'mood', name: 'Mood', trackers: [], schedule: { kind: 'random', count: 3 } }
  const d = { ...S.draftFrom(c, {}, { suggest: '' }), kind: 'times' }
  eq(d.timesCount, null)
  eq(S.validateDraft({ ...d, times: [''] }).times, 'Add a time, like 20:30.')
  eq(S.scheduleFromDraft({ ...d, times: ['07:00', '', '12:00'] }), { kind: 'times', count: 2 })
  const fresh = S.draftFrom(null, {}, { suggest: '20:30' })
  const added = { ...fresh, ...S.addTimeSlot(fresh) }
  eq([added.times, added.timesCount], [['20:30', ''], null], 'a new check-in counts its filled times')
  eq(S.scheduleFromDraft(added).count, 1)
})
check('the same time twice is an error', () => {
  const base = { ...S.draftFrom(null, {}, {}), name: 'Evening', trackers: ['at://a/b/c'] }
  eq(S.validateDraft({ ...base, times: ['20:30', '20:30'] }).times, 'Two of the times are the same. Change one or take it out.')
  eq(S.validateDraft({ ...base, times: ['7:00', '07:00'] }).times, 'Two of the times are the same. Change one or take it out.')
  eq(S.validateDraft({ ...base, times: ['07:00', '20:30'] }).times, undefined)
})
check('64 trackers at most, deleted ones counted', () => {
  const uris = Array.from({ length: 66 }, (_, i) => `at://did:plc:a/app.ethogram.number/t${i}`)
  const d = { ...S.draftFrom(null, {}, {}), name: 'Big', trackers: uris }
  eq(S.validateDraft(d, { asked: 64, missing: 0 }).trackers, 'A check-in can ask up to 64 trackers. Take 2 out.')
  eq(S.validateDraft(d, { asked: 63, missing: 3 }).trackers, 'A check-in can ask up to 64 trackers, counting 3 deleted ones it still lists. Take 2 out.')
  eq(S.validateDraft({ ...d, trackers: uris.slice(0, 64) }, { asked: 64 }).trackers, undefined)
  eq(S.savedTrackerUris([uris[0], uris[0], 'nope', uris[1]]), [uris[0], uris[1]])
})
check('suggestName', () => {
  eq(S.suggestName([], '20:30'), 'Evening')
  eq(S.suggestName(['Morning', 'Evening'], '12:00'), 'Midday')
  eq(S.suggestName(['evening'], '20:30'), 'Morning', 'case does not matter')
  eq(S.suggestName(['Evening', 'Morning', 'Midday', 'Night', 'Weekend review'], ''), '')
  eq(S.validateDraft({ name: '' }, { nameHint: 'Midday' }).name, 'Give it a name, like Midday.')
  eq(S.validateDraft({ name: '' }, { nameHint: '' }).name, 'Give it a name.')
})
check('a new check-in', () => {
  const d = S.draftFrom(null, {}, { suggest: S.suggestTime(['20:30']) })
  eq(d.kind, 'times')
  eq(d.times, ['07:00'])
  eq(d.name, '')
  eq(d.original, null)
  eq(d.timesCount, null)
  eq(S.validateDraft(d), { name: 'Give it a name, like Evening.', trackers: 'Pick at least one tracker to ask about.' })
  eq(S.validateDraft({ ...d, times: [''] }).times, 'Add a time, like 20:30.')
  eq(S.suggestTime([]), '20:30')
  eq(S.suggestTime(['20:30', '07:00', '12:00']), '')
})
check('scheduleFromDraft: every kind, never a clock time in the record', () => {
  const base = S.draftFrom(null, {}, {})
  const times = { ...base, kind: 'times', times: ['20:30', '', '07:00', '07:00'], days: [1, 2, 3, 4, 5] }
  eq(S.scheduleFromDraft(times), { kind: 'times', count: 2, days: [1, 2, 3, 4, 5] })
  eq(S.deviceFromDraft(times), { times: ['07:00', '20:30'], window: null })
  const random = { ...base, kind: 'random', draws: 3, window: { from: '10:00', to: '20:00' }, days: S.ALL_DAYS }
  eq(S.scheduleFromDraft(random), { kind: 'random', count: 3 })
  eq(S.deviceFromDraft(random), { times: null, window: { from: '10:00', to: '20:00' } })
  const count = { ...base, kind: 'count', perPeriod: 2, period: 'week', days: [1] }
  eq(S.scheduleFromDraft(count), { kind: 'count', count: 2, period: 'week' }, 'count ignores days')
  eq(S.deviceFromDraft(count), { times: null, window: null })
  eq(S.scheduleFromDraft({ ...base, kind: 'anytime' }), { kind: 'anytime' })
  for (const d of [times, random, count]) {
    const sc = S.scheduleFromDraft(d)
    const json = JSON.stringify(sc)
    assert.ok(!/\d\d:\d\d/.test(json) && !('times' in sc) && !('window' in sc) && !('remind' in sc), `no device field in ${json}`)
  }
})
check('an unknown kind is kept whole', () => {
  const c = { id: 'x', name: 'X', trackers: [], schedule: { kind: 'hourly', every: 2 } }
  const d = S.draftFrom(c, {}, {})
  eq(d.kind, 'hourly')
  eq(S.scheduleFromDraft(d), { kind: 'hourly', every: 2 })
  eq(S.deviceFromDraft(d), {})
})
check('draft from random and count check-ins', () => {
  const { dev, list } = fixture('count')
  const mood = S.draftFrom(list.find((c) => c.id === 'mood-sample'), dev['mood-sample'], {})
  eq([mood.kind, mood.draws, mood.window, mood.paused], ['random', 3, { from: '10:00', to: '20:00' }, true])
  const weigh = S.draftFrom(list.find((c) => c.id === 'weigh-in'), {}, {})
  eq([weigh.kind, weigh.perPeriod, weigh.period], ['count', 2, 'week'])
})
check('validateDraft', () => {
  const base = { ...S.draftFrom(null, {}, {}), name: 'Evening', trackers: ['at://a/b/c'] }
  eq(S.validateDraft(base), {})
  eq(S.validateDraft({ ...base, name: '   ' }).name, 'Give it a name, like Evening.')
  eq(S.validateDraft(base, { asked: 0 }).trackers, 'Pick at least one tracker to ask about.', 'only missing trackers')
  eq(S.validateDraft({ ...base, days: [] }).days, 'Pick at least one day.')
  eq(S.validateDraft({ ...base, kind: 'count', days: [] }).days, undefined, 'count has no days')
  eq(S.validateDraft({ ...base, kind: 'random', window: { from: '10:00', to: '10:00' } }).window, 'The window needs to end at a different time.')
  eq(S.validateDraft({ ...base, kind: 'random', window: { from: '', to: '10:00' } }).window, 'Give the window a start and an end.')
  eq(S.validateDraft({ ...base, kind: 'random', window: { from: '22:00', to: '02:00' } }).window, undefined, 'past midnight is fine')
  assert.ok(S.windowCrossesMidnight({ from: '22:00', to: '02:00' }))
  assert.ok(!S.windowCrossesMidnight({ from: '10:00', to: '20:00' }))
})
check('promptChanges, draftKey and isDirty', () => {
  const { dev, list, trackers, byUri } = fixture()
  const evening = list.find((c) => c.id === 'evening')
  const d = S.draftFrom(evening, dev.evening, {})
  const run = trackers.find((t) => t.value.name === 'Run')
  const edited = { ...d, prompts: { [run.uri]: '  How far today?  ' } }
  assert.ok(S.isDirty(edited, d, byUri))
  assert.ok(!S.isDirty(d, d, byUri))
  eq(S.promptChanges(edited, byUri).map((c) => [c.tracker.value.name, c.prompt]), [['Run', 'How far today?']])
  eq(S.promptChanges(d, byUri), [])
  const same = { ...d, prompts: { [run.uri]: 'How far did you run? ' } }
  assert.ok(!S.isDirty(same, d, byUri), 'typed back to what it was: nothing unsaved')
  const morningOnly = trackers.find((t) => t.value.name === 'Meditate')
  const notIn = { ...d, prompts: { [morningOnly.uri]: 'Sat today?' } }
  eq(S.promptChanges(notIn, byUri), [], 'a prompt for a tracker not in this check-in is not written')
  assert.ok(!S.isDirty(notIn, d, byUri), 'nor counted as a change')
  // Another device changes Stretch's question while this page edits the name:
  // saving writes only what this page touched.
  const stretch = trackers.find((t) => t.value.name === 'Stretch')
  const remote = new Map(byUri)
  remote.set(stretch.uri, { ...stretch, value: { ...stretch.value, prompt: 'Stretched?' } })
  eq(S.promptChanges({ ...d, name: 'Night' }, remote), [], 'an untouched question is never written back')
})

// ---------------------------------------------------------------- trackers
check('trackerChoices', () => {
  const { trackers } = fixture()
  const run = trackers.find((t) => t.value.name === 'Run')
  const archived = { uri: 'at://x/app.ethogram.number/old', value: { name: 'Old', archivedAt: NOW.toISOString() } }
  const space = { uri: 'at:space/did:plc:a/app.ethogram.personal/self/did:plc:a/app.ethogram.number/p', space: 'at:space/did:plc:a/app.ethogram.personal/self', value: { name: 'Aardvark', color: 'plum' } }
  const rows = S.trackerChoices([...trackers, archived, space], [run.uri])
  eq(rows[rows.length - 1].name, 'Aardvark', 'space trackers last')
  eq(rows[rows.length - 1].blocked, 'space')
  assert.ok(!rows.some((r) => r.name === 'Old'), 'archived and not included: left out')
  const names = rows.filter((r) => !r.blocked).map((r) => r.name)
  eq(names, [...names].sort((a, b) => a.localeCompare(b, 'en', { sensitivity: 'base' })), 'by name')
  eq(rows.find((r) => r.name === 'Run').included, true)
  eq(rows.find((r) => r.name === 'Run').color, 'brick')
  eq(rows.find((r) => r.name === 'Weight').color, 'grey')
  eq(rows[rows.length - 1].why, 'Private, so only a private check-in can ask about it')
  const withOld = S.trackerChoices([archived], [archived.uri])
  eq(withOld.map((r) => [r.name, r.archived, r.included, r.why]), [['Old', true, true, 'Archived, so it isn’t asked']], 'archived but included: shown')
})
const PULSE = 'at:space/did:plc:a/app.ethogram.personal/self/did:plc:a/app.ethogram.number/p'
const CREW = 'at:space/did:plc:a/app.ethogram.group/3k/did:plc:a/app.ethogram.number/c'
const inSpace = (uri, name) => ({ uri, space: uri.split('/').slice(0, 4).join('/'), value: { name } })
check('a private check-in asks about your private space’s trackers, never a group’s', () => {
  const { trackers, byUri } = fixture()
  const run = trackers.find((t) => t.value.name === 'Run')
  const all = [...trackers, inSpace(PULSE, 'Pulse'), inSpace(CREW, 'Crew km')]
  const m = new Map(all.map((t) => [t.uri, t]))
  const of = (rows, uri) => rows.find((r) => r.uri === uri)
  const mine = S.trackerChoices(all, [PULSE], true)
  eq([of(mine, PULSE).blocked, of(mine, PULSE).included, of(mine, PULSE).why], [null, true, ''])
  eq([of(mine, CREW).blocked, of(mine, CREW).why], ['space', 'In a group or circle, so a check-in can’t ask about it'])
  const open = S.trackerChoices(all, [PULSE], false)
  eq([of(open, PULSE).blocked, of(open, PULSE).included], ['space', false])
  eq([S.toggleIn([], PULSE, true, m, true), S.toggleIn([], PULSE, true, m, false), S.toggleIn([], CREW, true, m, true)], [[PULSE], [], []])
  eq([S.orderRows([PULSE, run.uri], m, true).length, S.orderRows([PULSE, run.uri], m, false).length], [2, 1])
  eq([S.trackerCounts([PULSE, run.uri, CREW], m, true).asked, S.trackerCounts([PULSE, run.uri], m).asked], [2, 1])
  eq([S.savedTrackerUris([PULSE, run.uri, CREW], true), S.savedTrackerUris([PULSE, run.uri])], [[PULSE, run.uri], [run.uri]], 'a public one never saves a space’s address')
  const night = { id: 'night', name: 'Night', private: true, trackers: [PULSE], schedule: { kind: 'times' } }
  eq(S.askedTrackers(night, m).length, 1)
  eq(S.askedTrackers({ ...night, private: false }, m).length, 0)
  eq(S.checkinRow(night, { times: ['22:00'] }, m).subtitle, 'Every day at 22:00 · 1 tracker · private space')
  eq(S.canAsk(m.get(PULSE), true) && !S.canAsk(m.get(PULSE)) && !S.canAsk(m.get(CREW), true), true)
  eq(byUri.has(PULSE), false)
})
check('what moving a check-in in or out of the private space says', () => {
  const m = new Map([inSpace(PULSE, 'Pulse')].map((t) => [t.uri, t]))
  const night = { id: 'n', private: true, trackers: [PULSE] }
  eq(S.privateMoveNote({ private: false, trackers: [PULSE] }, night, m, true), 'Pulse leaves this check-in. Past check-ins stay private.')
  eq(S.privateMoveNote({ private: true, trackers: [] }, { id: 'e' }, m, true), 'Past check-ins stay public.')
  eq([S.privateMoveNote({ private: true, trackers: [PULSE] }, night, m, true), S.privateMoveNote({ private: true, trackers: [] }, null, m, false)], ['', ''])
})
check('which check-ins a tracker can join', () => {
  const list = [{ id: 'a' }, { id: 'b', private: true }]
  eq(S.checkinsOpenTo(null, list).list.length, 2)
  eq(S.checkinsOpenTo('personal', list), { list: [list[1]], why: '' })
  eq(S.checkinsOpenTo('personal', [list[0]]), { list: [], why: 'Only a private check-in can ask about a private tracker, and you have none yet.' })
  eq(S.checkinsOpenTo('at:space/did:plc:a/app.ethogram.group/3k', list).list, [])
})
check('the line under the list is about the public ones', () => {
  eq([S.listPrivacyLine([]), S.listPrivacyLine([{ id: 'a' }]), S.listPrivacyLine([{ id: 'b', private: true }])], [S.PRIVACY_LINE, S.PRIVACY_LINE, ''])
  assert.match(S.listPrivacyLine([{ id: 'a' }, { id: 'b', private: true }]), /^Anyone can see when you do a public check-in/)
})
check('auto-tracked trackers: never added, never counted as asked', () => {
  const { trackers, byUri, list } = fixture()
  const run = trackers.find((t) => t.value.name === 'Run')
  const auto = { ...run, value: { ...run.value, connection: { collection: 'app.bsky.feed.post', metric: 'count' } } }
  const m = new Map(byUri)
  m.set(run.uri, auto)
  const all = trackers.map((t) => (t.uri === run.uri ? auto : t))
  assert.ok(!S.canAsk(auto))
  const off = S.trackerChoices(all, []).find((r) => r.uri === run.uri)
  eq([off.blocked, off.connected, off.why], ['connected', true, 'Logs itself from your Bluesky posts, so a check-in doesn’t ask it'])
  const on = S.trackerChoices(all, [run.uri]).find((r) => r.uri === run.uri)
  eq(on.blocked, null, 'one already in it can be taken out')
  eq(S.toggleIn([], run.uri, true, m), [], 'refused')
  eq(S.toggleIn([run.uri], run.uri, false, m), [], 'taken out')
  const evening = list.find((c) => c.id === 'evening')
  eq(S.trackerCounts(evening.trackers, m), { asked: 5, missing: 0 })
  eq(S.askedTrackers(evening, m).length, 5)
  eq(S.checkinRow(evening, { times: ['20:30'] }, m).subtitle, 'Every day at 20:30 · 5 trackers')
  const row = S.orderRows(evening.trackers, m).find((r) => r.uri === run.uri)
  eq([row.asked, row.connected], [false, true])
  const onlyAuto = { ...S.draftFrom(evening, {}, {}), trackers: [run.uri] }
  eq(S.validateDraft(onlyAuto, S.trackerCounts(onlyAuto.trackers, m)).trackers, 'Pick at least one tracker to ask about.', 'a check-in of only auto-tracked trackers has nothing to ask')
  eq(S.trackerCounts([run.uri, 'at://gone/x/y'], m), { asked: 0, missing: 1 })
})
check('toggleIn refuses space trackers and appends', () => {
  const space = { uri: 'at:space/did:plc:a/app.ethogram.personal/self/did:plc:a/app.ethogram.number/p', space: 's', value: {} }
  const m = new Map([[space.uri, space]])
  eq(S.toggleIn(['a', 'b'], 'c', true, m), ['a', 'b', 'c'])
  eq(S.toggleIn(['a', 'b', 'c'], 'b', false, m), ['a', 'c'])
  eq(S.toggleIn(['a'], space.uri, true, m), ['a'])
  eq(S.toggleIn(['a', 'b'], 'a', true, m), ['b', 'a'], 'already in: moves to the end')
})
check('moveIn swaps with the next shown row and keeps hidden slots', () => {
  const shown = (u) => u !== 'gone'
  eq(S.moveIn(['a', 'b', 'c'], 'b', -1), { list: ['b', 'a', 'c'], index: 0, total: 3 })
  eq(S.moveIn(['a', 'b', 'c'], 'b', 1), { list: ['a', 'c', 'b'], index: 2, total: 3 })
  eq(S.moveIn(['a', 'b', 'c'], 'a', -1), null, 'top cannot go up')
  eq(S.moveIn(['a', 'b', 'c'], 'c', 1), null, 'bottom cannot go down')
  eq(S.moveIn(['a', 'gone', 'b'], 'b', -1, shown), { list: ['b', 'gone', 'a'], index: 0, total: 2 }, 'hidden one stays in its slot')
  eq(S.moveIn(['a'], 'x', 1), null)
  eq(S.movedWords('Run', -1, 1, 6), 'Run moved up, 2 of 6.')
  eq(S.movedWords('Run', 1, 5, 6), 'Run moved down, 6 of 6.')
})
check('orderRows', () => {
  const { byUri, list } = fixture()
  const evening = list.find((c) => c.id === 'evening')
  eq(S.orderRows([...evening.trackers, 'at://gone/x/y'], byUri).map((r) => r.name), ['Water', 'Stretch', 'Mood', 'Run', 'Strength', 'Garden log'])
})
check('copy: no em dashes, no exclamation marks, sentence case kinds', () => {
  const words = [...S.SETUP_KINDS.flatMap((k) => [k.title, k.description]), S.validateDraft({}).name, S.validateDraft({}).trackers]
  for (const w of words) {
    assert.ok(!/[—!]/.test(w), w)
    assert.ok(/^[A-Z]/.test(w) && !/\s[A-Z][a-z]/.test(w.slice(1).replace(/Evening/g, 'evening')), `sentence case: ${w}`)
  }
})

check('the privacy line: two short sentences, what is public and that the times aren’t', () => {
  const l = S.PRIVACY_LINE
  eq(l, 'Anyone can see when you check in and what you skip. The times you set aren’t public.')
  assert.ok(l.split(' ').length <= 18, 'short')
  assert.ok(!/[—!]|private|encrypt|remind|on this device|off your profile/i.test(l), 'no word it does not earn: ' + l)
})

console.log(`${passed} passed, ${failed} failed`)
if (failed) process.exit(1)
