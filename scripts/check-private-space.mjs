#!/usr/bin/env node
// Asserts what the personal space keeps since D-48, as pure rules:
// src/utils/privateSettings.js (which settings move, the two records read as
// one, what a sign-in's scope lets the app write, the times set for each
// check-in between this device and the record) and src/utils/privateCheckins.js
// (the public and the private setup as one list, what may ask about what,
// which occurrences are anyone's). The store over a fake host, both repos at
// once, is in check-sync.
//
//   node scripts/check-private-space.mjs
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import * as P from '../src/utils/privateSettings.js'
import * as C from '../src/utils/privateCheckins.js'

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
const lexicon = (id) => JSON.parse(readFileSync(new URL(`../lexicons/${id}.json`, import.meta.url), 'utf8')).defs.main
const T1 = '2026-10-01T10:00:00.000Z'
const T2 = '2026-10-02T10:00:00.000Z'
const T3 = '2026-10-03T10:00:00.000Z'

// ---------------------------------------------------------------- settings
check('the lexicons declare what moves, and the public one still takes it', () => {
  const mine = lexicon('app.ethogram.privateSettings').record.properties
  const open = lexicon('app.ethogram.preferences').record.properties
  for (const k of P.PRIVATE_KEYS) assert.ok(mine[k], `privateSettings has no ${k}`)
  for (const k of ['units', 'showStreak', 'bskyGraph', 'onboardedAt']) assert.ok(open[k] && !mine[k] && !P.PRIVATE_KEYS.includes(k), `${k} is read by others, or before a space is`)
  eq(open[P.KEPT_PRIVATE].type, 'boolean')
})
check('the two records read as one', () => {
  eq(P.joinSettings(null, null), null)
  eq(P.joinSettings({ units: 'metric', updatedAt: T1 }, { theme: 'dark', units: 'imperial', updatedAt: T2 }), { units: 'metric', updatedAt: T1, theme: 'dark' }, 'only what moves is read from the private one')
  eq(P.joinSettings({ theme: 'light', updatedAt: T1 }, { theme: 'dark', updatedAt: T2 }).theme, 'dark')
  eq(P.joinSettings({ theme: 'light', updatedAt: T3 }, { theme: 'dark', haptics: false, updatedAt: T2 }), { theme: 'light', updatedAt: T3, haptics: false }, 'a later public one is a build that can’t write there')
  eq([P.joinSettings({ inPrivateSpace: true }, { theme: 'dark' }).inPrivateSpace, P.joinSettings({ inPrivateSpace: true }, null).inPrivateSpace], [undefined, true], 'the mark stands only while the private one isn’t held')
})
check('a save is cut in two', () => {
  eq(P.splitSettings({ theme: 'dark', units: 'metric', autoShareEnabled: false }), { private: { theme: 'dark', autoShareEnabled: false }, public: { units: 'metric' } })
  eq([P.movedFieldsIn({ units: 'metric' }), P.movedFieldsIn(null), P.movedFieldsIn({ haptics: false, units: 'metric' })], [null, null, { haptics: false }])
})
check('only what a sign-in names may be written', () => {
  const me = 'did:plc:me'
  const may = (scope, c = 'app.ethogram.timer') => P.spaceGrantCovers(scope, 'app.ethogram.personal', c, me)
  assert.ok(may('atproto space:app.ethogram.personal?collection=app.ethogram.number&collection=app.ethogram.timer'))
  assert.ok(may('space:app.ethogram.personal?collection=*') && may('space:*?collection=*&authority=*') && may(`space:app.ethogram.personal?authority=${me}&collection=*`))
  assert.ok(may('space:app.ethogram.personal?collection=*&action=create&action=update&action=delete'))
  assert.ok(!may('space:app.ethogram.personal'), 'a word that lists none says nothing')
  assert.ok(!may('space:app.ethogram.personal?collection=app.ethogram.number'), 'one from before')
  assert.ok(!may('space:app.ethogram.group?collection=*') && !may('space:app.ethogram.personal?authority=did:plc:you&collection=*'))
  assert.ok(!may('space:app.ethogram.personal?collection=*&action=create'), 'not all it takes')
  assert.ok(!may('repo:app.ethogram.timer') && !may('') && !may(null))
})

// ---------------------------------------------------------------- times
const item = (checkin, times, updatedAt) => ({ checkin, times, updatedAt })
check('a record’s times are read strictly', () => {
  const m = P.timesIn({ checkinTimes: [item('a', ['20:30', '07:00', '7:00', '25:00', '07:00'], T1), item('a', ['09:00'], T3), item('a', ['10:00'], T2), { checkin: 'b', from: '10:00', to: '20:00', updatedAt: T1 }, { checkin: 'c', from: '10:00', to: '10:00', updatedAt: T1 }, item('d', ['08:00']), item('', ['08:00'], T1), null, 7] })
  eq([...m], [['a', { times: ['09:00'], window: null, at: T3 }], ['b', { times: [], window: { from: '10:00', to: '20:00' }, at: T1 }], ['c', { times: [], window: null, at: T1 }]])
  eq(P.timesIn(null).size, 0)
  eq(P.timesIn({ checkinTimes: [item('a', ['20:30', '07:00', '7:00', '07:00'], T1)] }).get('a').times, ['07:00', '20:30'])
})
check('the later times win, either way', () => {
  const value = { checkinTimes: [item('a', ['08:00'], T2)] }
  eq(P.reconcileTimes({ device: { a: { times: ['09:00'], at: T1 } }, value, ids: ['a'] }), { toDevice: { a: { times: ['08:00'], window: null, at: T2 } }, items: null })
  eq(P.reconcileTimes({ device: { a: { times: ['09:00'], at: T3 } }, value, ids: ['a'] }), { toDevice: {}, items: [item('a', ['09:00'], T3)] })
  eq(P.reconcileTimes({ device: { a: { times: ['09:00'] } }, value, ids: ['a'] }).toDevice.a.times, ['08:00'], 'set before times had a stamp')
  eq(P.reconcileTimes({ device: { a: { times: ['08:00'], at: T2 } }, value, ids: ['a'] }), { toDevice: {}, items: null }, 'the same: nothing to do')
  eq(P.reconcileTimes({ device: { a: { times: ['09:00'] } }, ids: ['a'], now: T3 }).items, [item('a', ['09:00'], T3)], 'none there yet')
  eq(P.reconcileTimes({ device: { a: { times: [] } }, ids: ['a'] }), { toDevice: {}, items: null }, 'none anywhere')
  eq(P.reconcileTimes({ device: { a: { times: [], at: T3 } }, value, ids: ['a'] }).items, [{ checkin: 'a', updatedAt: T3 }], 'cleared is a change too')
})
check('a deleted check-in’s times go, one not known here stays a month', () => {
  const value = { checkinTimes: [item('a', ['08:00'], T1), item('b', ['09:00'], T2)] }
  eq(P.reconcileTimes({ value, ids: ['b'], gone: ['a'], now: T3 }).items, [item('b', ['09:00'], T2)])
  eq(P.reconcileTimes({ value, ids: ['b'], now: T3, device: { b: { times: ['09:00'], at: T2 } } }), { toDevice: {}, items: null })
  eq(P.reconcileTimes({ value, ids: ['b'], now: '2026-11-15T10:00:00.000Z' }).items, [item('b', ['09:00'], T2)])
  eq(P.reconcileTimes({ value, ids: null, now: '2027-11-15T10:00:00.000Z' }).items, null, 'not while the check-ins aren’t known whole')
})

// ---------------------------------------------------------------- check-ins
const PULSE = 'at:space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.number/p'
const CREW = 'at:space/did:plc:me/app.ethogram.group/3k/did:plc:me/app.ethogram.number/c'
const RUN = 'at://did:plc:me/app.ethogram.number/run'
check('the leak rule: what may ask about what', () => {
  eq([RUN, PULSE, CREW].map((u) => C.mayAskAbout({}, u)), [true, false, false])
  eq([RUN, PULSE, CREW].map((u) => C.mayAskAbout({ private: true }, u)), [true, true, false])
  eq(C.publicOccurrences([{ rkey: 'a' }, { rkey: 'b', space: 'x' }, null]).map((r) => r.rkey), ['a'])
})
check('the two setups are one list', () => {
  const pub = { uri: 'at://me/c/self', cid: 'x', value: { checkins: [{ id: 'morning' }, { id: 'evening' }], pausedUntil: T2, pauses: [{ start: T1, end: T2 }], updatedAt: T1, createdAt: T1 } }
  const priv = { uri: 'at:space/me', value: { checkins: [{ id: 'night' }, { id: 'evening', name: 'Mine' }], order: ['night', 'morning'], updatedAt: T2 } }
  eq([C.joinCheckins(pub, null), C.joinCheckins(null, null), C.joinCheckins(pub, { value: { checkins: [] } })], [pub, null, pub])
  const both = C.joinCheckins(pub, priv)
  eq(both.value.checkins, [{ id: 'night', private: true }, { id: 'morning' }, { id: 'evening', name: 'Mine', private: true }], 'its order, an id in both the private one')
  eq([both.uri, both.value.pausedUntil, both.value.pauses.length], [pub.uri, undefined, 1], 'the later record’s pause')
  eq(C.joinCheckins(null, priv).value.checkins.length, 2)
  eq(C.joinKept([{ rkey: 'a' }, { rkey: 'a', space: 'x' }, { rkey: 'b' }]).map((r) => [r.rkey, !!r.space]), [['a', true], ['b', false]])
})

console.log(`${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
