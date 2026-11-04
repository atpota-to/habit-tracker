#!/usr/bin/env node
/**
 * check-private-fields — the private-fields model's test bench
 * (src/utils/fieldPrivacy.js, D-26, P8.3): a form column's effective
 * visibility (never more visible than its tracker), what the column control
 * offers, the split of a row into its public entry and its private part (a
 * private value never in the entry), the part record, the owner's join and
 * its exact undo, an edit's re-split with and without somewhere to write the
 * part, what a broadcast surface and someone else read, a total's and a
 * metric's most private input and the editor's reading line, challenges,
 * templates, cleaning a record, the input locks, and rule 1 (a tracker with
 * no column visibility comes back untouched, the same objects). Then a
 * workout's routes (P8.6, D-28): where they go in effect, a new row's route
 * placed by the split (public in the entry, trimmed; private in the part;
 * none where the part can't be written, with a flag), the part that holds
 * one, the join that never puts it in the row's value, an edit that never
 * moves it, what a broadcast surface and someone else read, the enqueue
 * backstop, the hold, and rule 1 for a workout without routes.
 *
 *   node scripts/check-private-fields.mjs     → exits 0, prints a line per group
 */
import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import * as P from '../src/utils/fieldPrivacy.js'
import { SPACE_TYPES, SPACE_COLLECTIONS, PERSONAL_SKEY, spaceAcceptsCollection } from '../src/constants/spaces.js'
import { TRACKER_COLLECTIONS } from '../src/services/trackerService.js'
import { buildSpaceUri, buildSpaceRecordUri, isSpaceUri } from '../src/utils/spaceUri.js'
import * as R from '../src/utils/route.js'
import { ROUTE_VISIBILITIES } from '../src/utils/workout.js'

let failures = 0
let checks = 0
function ok(cond, what) {
  checks++
  if (!cond) {
    failures++
    console.error(`  ✗ ${what}`)
  }
}
function eq(a, b, what) {
  const same = JSON.stringify(a) === JSON.stringify(b)
  ok(same, `${what}: got ${JSON.stringify(a)}, want ${JSON.stringify(b)}`)
}
function group(name, fn) {
  const before = failures
  try {
    fn()
  } catch (e) {
    failures++
    console.error(`  ✗ ${name} threw: ${e.stack || e}`)
  }
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
}

const root = fileURLToPath(new URL('..', import.meta.url))
const ME = 'did:plc:me'
const THEM = 'did:plc:them'
const PERSONAL = buildSpaceUri(ME, SPACE_TYPES.personal, PERSONAL_SKEY)
const GROUP = buildSpaceUri(ME, SPACE_TYPES.group, '3kgroup')
const ENTRY = TRACKER_COLLECTIONS.entry
const NOW = new Date('2026-11-03T09:30:00Z')
const LATER = new Date('2026-11-04T18:00:00Z')

// Does a record name a space anywhere (the store's drain backstop, namesSpace)?
const namesSpace = (v) => (typeof v === 'string' ? isSpaceUri(v) : v && typeof v === 'object' ? Object.values(v).some(namesSpace) : false)

// ---- trackers ---------------------------------------------------------------------------

const COLS = [
  { key: 'distance', label: 'Distance', type: 'number', unit: 'm', scale: 3, dimension: 'distance' },
  { key: 'moving', label: 'Moving time', type: 'duration', unit: 'min', scale: 0 },
  { key: 'hr', label: 'Heart rate', type: 'number', unit: 'bpm', scale: 0, visibility: 'private' },
  { key: 'kcal', label: 'Calories', type: 'number', unit: 'kcal', scale: 0, visibility: 'unlisted' },
  { key: 'note', label: 'Note', type: 'text' },
]
const ROLLUPS = [
  { key: 'beats', label: 'Beats', expr: 'hr * moving' },
  { key: 'pacepart', label: 'Moving per km', expr: 'moving / distance' },
  { key: 'burn', label: 'Burn', expr: 'kcal * 1' },
]
const tracker = (over = {}, valueOver = {}) => ({
  substrate: 'dataset',
  uri: `at://${ME}/to.atpota.tracker.dataset/3kride`,
  ...over,
  value: { $type: 'to.atpota.tracker.dataset', name: 'Ride', inputMethod: 'form', visibility: 'public', fields: COLS, rollups: ROLLUPS, createdAt: '2026-10-01T08:00:00Z', ...valueOver },
})
// A public Ride: Heart rate private, Calories off your profile.
const ride = tracker()
// The same Ride, off your profile (and with no visibility at all, which reads the same).
const unlistedRide = tracker({}, { visibility: 'unlisted' })
const bareRide = tracker({}, { visibility: undefined })
// The same columns on a tracker kept in a space (every column private already).
const spaceRide = tracker({ uri: buildSpaceRecordUri(GROUP, ME, 'to.atpota.tracker.dataset', '3ksride'), space: GROUP })
// A form with no column visibility anywhere (the default fixture's Strength): rule 1.
const strength = tracker(
  { uri: `at://${ME}/to.atpota.tracker.dataset/3kstr` },
  {
    name: 'Strength',
    fields: [
      { key: 'exercise', label: 'Exercise', type: 'text' },
      { key: 'reps', label: 'Reps', type: 'number' },
      { key: 'weight', label: 'Weight', type: 'number', unit: 'g', scale: 1, dimension: 'mass' },
    ],
    rollups: [{ key: 'volume', label: 'Volume', expr: 'reps * weight' }],
  },
)
const run = { substrate: 'number', uri: `at://${ME}/to.atpota.tracker.number/3krun`, value: { name: 'Run', visibility: 'public', inputMethod: 'value', unit: 'km', scale: 1 } }

// ---- rows -----------------------------------------------------------------------------------

const rideFields = (n = 1) => [
  { key: 'distance', value: 20000 * n },
  { key: 'moving', value: 60 * n },
  { key: 'hr', value: 140 + n },
  { key: 'kcal', value: 500 * n },
  { key: 'note', text: `Ride ${n}` },
]
const entryRecord = (t, rkey, fields, extra = {}) => ({
  $type: ENTRY,
  tracker: t.uri,
  trackerKind: 'dataset',
  date: '2026-11-02',
  fields,
  visibility: t.value.visibility || 'unlisted',
  createdAt: '2026-11-02T18:00:00.000Z',
  ...extra,
})
const entryRow = (t, rkey, fields, extra) => ({ uri: `at://${ME}/${ENTRY}/${rkey}`, cid: `cid-${rkey}`, rkey, value: entryRecord(t, rkey, fields, extra) })
const partRow = (t, rkey, fields, over = {}) => ({
  uri: buildSpaceRecordUri(PERSONAL, ME, P.PART_COLLECTION, rkey),
  cid: `pcid-${rkey}`,
  rkey,
  space: PERSONAL,
  value: { $type: P.PART_COLLECTION, entry: `at://${ME}/${ENTRY}/${rkey}`, tracker: t.uri, fields, createdAt: '2026-11-02T18:00:00.000Z' },
  ...over,
})
// A row as the store would write it today: split by the current visibility.
function written(t, rkey, fields) {
  const { entryFields, partFields } = P.splitRow(t, fields)
  const entry = entryRow(t, rkey, entryFields)
  const part = partFields.length ? partRow(t, rkey, partFields) : null
  return { entry, part }
}

// ---- the vocabulary and the lexicons ---------------------------------------------------------

group('the vocabulary, the lexicons and the personal space', () => {
  eq(P.FIELD_VISIBILITIES, ['public', 'unlisted', 'private'], 'three visibilities, least private first')
  eq(P.FIELD_VISIBILITY_WORDS, { public: 'Public', unlisted: 'Off your profile', private: 'A private space' }, 'the tracker’s three words (spec §7)')
  eq(P.FIELD_VISIBILITY_READING, { public: 'public', unlisted: 'off your profile', private: 'private' }, 'the words inside a sentence')
  eq(P.FIELD_PRIVACY_NOTES.private, 'Its name and goal stay in the public record.', 'the line beside a private column')
  ok(/public record/.test(P.FIELD_PRIVACY_NOTES.unlisted), 'off your profile says the values are still in the public record')
  for (const s of [...Object.values(P.FIELD_VISIBILITY_WORDS), ...Object.values(P.FIELD_PRIVACY_NOTES), ...Object.values(P.PRIVATE_LOCK_WORDS)]) {
    ok(!/—/.test(s), `no em dash in UI copy: ${s}`)
    ok(!/encrypt/i.test(s), `never says encrypted: ${s}`)
  }
  eq(P.PART_COLLECTION, 'to.atpota.tracker.entryPart', 'the part’s collection')
  eq(TRACKER_COLLECTIONS.entryPart, P.PART_COLLECTION, 'TRACKER_COLLECTIONS.entryPart')
  ok(spaceAcceptsCollection(SPACE_TYPES.personal, P.PART_COLLECTION), 'the personal space takes parts')
  ok(!spaceAcceptsCollection(SPACE_TYPES.group, P.PART_COLLECTION), 'a group space never does')
  const lex = (n) => JSON.parse(readFileSync(`${root}lexicons/to.atpota.tracker.${n}.json`, 'utf8'))
  eq(lex('personal').defs.main.collections, SPACE_COLLECTIONS[SPACE_TYPES.personal], 'the personal declaration and SPACE_COLLECTIONS agree, in order')
  eq(lex('group').defs.main.collections, SPACE_COLLECTIONS[SPACE_TYPES.group], 'the group declaration and SPACE_COLLECTIONS agree, in order')
  const vis = lex('dataset').defs.field.properties.visibility
  eq(vis.knownValues, P.FIELD_VISIBILITIES, 'the dataset #field.visibility knownValues are the model’s')
  ok(vis.default === undefined, 'no default: absent means public')
  const part = lex('entryPart').defs.main
  eq(part.key, lex('entry').defs.main.key, 'the part’s key type is the entry’s (same rkey)')
  eq(part.record.properties.fields.items.ref, 'to.atpota.tracker.entry#fieldValue', 'the part’s fields are the entry’s #fieldValue')
  for (const n of ['challenge', 'game']) {
    const defs = lex(n).defs
    ok(!Object.values(defs).some((d) => d?.properties?.visibility && d?.properties?.label && d?.properties?.key), `${n}’s #field copy carries no visibility`)
  }
})

// ---- a column's visibility ----------------------------------------------------------------------

group('a column is never more visible than its tracker', () => {
  eq(P.trackerVisibility(ride), 'public', 'a public tracker')
  eq(P.trackerVisibility(unlistedRide), 'unlisted', 'an unlisted tracker')
  eq(P.trackerVisibility(bareRide), 'unlisted', 'a tracker’s absent visibility reads off your profile')
  eq(P.trackerVisibility(spaceRide), 'private', 'a tracker in a space')
  eq(P.trackerVisibility({ substrate: 'dataset', space: null, value: { visibility: 'space' } }), 'private', 'a draft headed for a space')
  eq(P.trackerVisibility({ substrate: 'dataset', space: PERSONAL, value: { visibility: 'public' } }), 'private', 'a draft whose space is set')

  eq(P.ownFieldVisibility({ key: 'x' }), 'public', 'a column’s absent visibility is public')
  eq(P.ownFieldVisibility({ key: 'x', visibility: 'public' }), 'public', 'public')
  eq(P.ownFieldVisibility({ key: 'x', visibility: 'unlisted' }), 'unlisted', 'unlisted')
  eq(P.ownFieldVisibility({ key: 'x', visibility: 'private' }), 'private', 'private')
  eq(P.ownFieldVisibility({ key: 'x', visibility: 'secret' }), 'public', 'an unknown value reads as absent')
  eq(P.ownFieldVisibility(null), 'public', 'no column')

  const read = (t) => Object.fromEntries(COLS.map((f) => [f.key, P.fieldVisibility(t, f)]))
  eq(read(ride), { distance: 'public', moving: 'public', hr: 'private', kcal: 'unlisted', note: 'public' }, 'on a public tracker each column reads its own')
  eq(read(unlistedRide), { distance: 'unlisted', moving: 'unlisted', hr: 'private', kcal: 'unlisted', note: 'unlisted' }, 'on an unlisted tracker a public column reads off your profile')
  eq(read(bareRide), read(unlistedRide), 'an absent tracker visibility caps the same way')
  eq(read(spaceRide), { distance: 'private', moving: 'private', hr: 'private', kcal: 'private', note: 'private' }, 'a space tracker’s columns are all private')
  eq(P.fieldVisibility(ride, 'hr'), 'private', 'a key looks the column up')
  eq(P.fieldVisibility(ride, 'gone'), 'public', 'a key with no column reads as the tracker (public)')
  eq(P.fieldVisibility(unlistedRide, 'gone'), 'unlisted', 'a key with no column reads as the tracker (unlisted)')
  eq(P.fieldVisibility(ride, { key: 'draft', visibility: 'unlisted' }), 'unlisted', 'an editor row is read as it stands')

  ok(P.hasFieldVisibility(ride), 'Ride has columns with their own visibility')
  ok(!P.hasFieldVisibility(strength), 'Strength has none')
  ok(!P.hasFieldVisibility(spaceRide), 'a space tracker never has any (the control isn’t offered there)')
  ok(!P.hasFieldVisibility(run), 'a number tracker has no columns')
  eq(P.privateFieldKeys(ride), ['hr'], 'Ride’s private columns')
  eq(P.privateFieldKeys(unlistedRide), ['hr'], 'the same on an unlisted Ride')
  eq(P.privateFieldKeys(spaceRide), [], 'nothing splits in a space')
  eq(P.privateFieldKeys(strength), [], 'Strength has no private column')
  ok(P.hasPrivateColumns(ride) && !P.hasPrivateColumns(strength) && !P.hasPrivateColumns(spaceRide), 'hasPrivateColumns')
  const game = { substrate: 'game', value: { fields: [{ key: 'x', label: 'X', visibility: 'private' }] } }
  ok(!P.hasPrivateColumns(game) && P.privateFieldKeys(game).length === 0, 'only a form’s columns take a visibility')
})

group('what the column control offers', () => {
  const ids = (xs) => xs.map((x) => (x.unavailable ? `${x.id}!` : x.id))
  eq(ids(P.visibilityChoicesFor(ride, { spacesWork: true })), ['public', 'unlisted', 'private'], 'a public tracker where spaces work: all three')
  eq(ids(P.visibilityChoicesFor(ride, { spacesWork: false })), ['public', 'unlisted'], 'where spaces don’t work, A private space isn’t offered')
  eq(ids(P.visibilityChoicesFor(unlistedRide, { spacesWork: true })), ['unlisted', 'private'], 'an unlisted tracker: Off your profile and A private space')
  eq(ids(P.visibilityChoicesFor(unlistedRide, { spacesWork: false })), [], 'an unlisted tracker where spaces don’t work: one choice, so no control')
  eq(ids(P.visibilityChoicesFor(spaceRide, { spacesWork: true })), [], 'a tracker in a space: no control')
  eq(ids(P.visibilityChoicesFor({ substrate: 'dataset', value: { visibility: 'space' } }, { spacesWork: true })), [], 'a draft headed for a space: no control')
  eq(ids(P.visibilityChoicesFor(ride, { spacesWork: false, field: COLS[2] })), ['public', 'unlisted', 'private!'], 'a private column where spaces stopped working keeps its choice, unavailable')
  eq(ids(P.visibilityChoicesFor(unlistedRide, { spacesWork: false, field: 'hr' })), ['unlisted', 'private!'], 'the same on an unlisted tracker (two choices, so the control shows)')
  eq(P.visibilityChoicesFor(ride, { spacesWork: true }).map((x) => x.word), ['Public', 'Off your profile', 'A private space'], 'with the tracker’s words')
  eq(P.fieldVisibility(unlistedRide, COLS[0]), 'unlisted', 'the value an unlisted tracker’s public column shows')
})

// ---- splitting ------------------------------------------------------------------------------------

group('a split never puts a private value in the entry', () => {
  const fields = rideFields(1)
  const { entryFields, partFields } = P.splitRow(ride, fields)
  eq(entryFields.map((f) => f.key), ['distance', 'moving', 'kcal', 'note'], 'the entry: public and off-your-profile values, in order')
  eq(partFields, [{ key: 'hr', value: 141 }], 'the part: the private value')
  ok(!entryFields.some((f) => f.key === 'hr'), 'no private key in the entry')
  // Every subset of columns, in every rotation, on public and unlisted trackers.
  for (const t of [ride, unlistedRide, bareRide]) {
    for (let mask = 0; mask < 32; mask++) {
      for (let rot = 0; rot < 5; rot++) {
        const row = rideFields(mask + 2).filter((_, i) => mask & (1 << i))
        const turned = [...row.slice(rot % (row.length || 1)), ...row.slice(0, rot % (row.length || 1))]
        const s = P.splitRow(t, turned)
        ok(!s.entryFields.some((f) => P.fieldVisibility(t, f.key) === 'private' && P.ownFieldVisibility(COLS.find((c) => c.key === f.key)) === 'private'), `mask ${mask}/${rot}: no private value in the entry`)
        ok(s.entryFields.length + s.partFields.length === turned.length, `mask ${mask}/${rot}: nothing lost`)
        ok(s.partFields.every((f) => f.key === 'hr'), `mask ${mask}/${rot}: only private values in the part`)
        const rec = entryRecord(t, '3kx', s.entryFields)
        ok(!JSON.stringify(rec).includes(`"hr"`), `mask ${mask}/${rot}: the entry record names no private key`)
        ok(!namesSpace(rec), `mask ${mask}/${rot}: the entry names no space`)
      }
    }
  }
  const same = rideFields(1)
  eq(P.splitRow(strength, same).entryFields === same, true, 'a form with no private column gives back the same array')
  eq(P.splitRow(strength, same).partFields, [], 'and no part')
  ok(P.splitRow(spaceRide, same).entryFields === same && P.splitRow(spaceRide, same).partFields.length === 0, 'a tracker in a space never splits')
  const noPriv = tracker({}, { fields: COLS.map((f) => (f.visibility === 'private' ? { ...f, visibility: 'unlisted' } : f)) })
  ok(P.splitRow(noPriv, same).entryFields === same, 'an unlisted-only form writes everything to the entry (still public data)')
  eq(P.splitRow(ride, undefined), { entryFields: [], partFields: [] }, 'no fields')
  // A private column deleted from the schema while a part holds its value: it stays in the part.
  const gone = tracker({}, { fields: COLS.filter((f) => f.key !== 'hr') })
  eq(P.splitRow(gone, [{ key: 'hr', value: 150 }, { key: 'distance', value: 1 }], { partKeys: ['hr'] }), { entryFields: [{ key: 'distance', value: 1 }], partFields: [{ key: 'hr', value: 150 }] }, 'a gone column the part held stays private')
  eq(P.splitRow(gone, [{ key: 'hr', value: 150 }]).entryFields, [{ key: 'hr', value: 150 }], 'a key no column names and no part held is public (absent = public)')
})

group('the part record', () => {
  const row = entryRow(ride, '3kaaa', [])
  const rec = P.partFor(row, [{ key: 'hr', value: 141 }], { now: NOW })
  eq(rec, { $type: P.PART_COLLECTION, entry: `at://${ME}/${ENTRY}/3kaaa`, tracker: ride.uri, fields: [{ key: 'hr', value: 141 }], createdAt: NOW.toISOString() }, 'names its public entry and tracker')
  ok(!namesSpace(rec), 'a part names only public records')
  const local = { rkey: '3kbbb', value: { tracker: ride.uri } }
  eq(P.partFor(local, [{ key: 'hr', value: 1 }], { did: ME, now: NOW })?.entry, `at://${ME}/${ENTRY}/3kbbb`, 'a fresh row’s entry URI is built from the DID and its rkey')
  eq(P.partFor(local, [{ key: 'hr', value: 1 }], { now: NOW }), null, 'without a URI or a DID it can’t name its entry')
  eq(P.partFor(row, [], { now: NOW }), null, 'no private value, no part')
  eq(P.partFor(row, [{ value: 3 }], { now: NOW }), null, 'values without a key are not kept')
  eq(P.partFor(row, [{ key: 'hr', value: 1 }], { trackerUri: spaceRide.uri, now: NOW }), null, 'never names a space tracker')
  eq(P.partFor({ ...row, uri: buildSpaceRecordUri(GROUP, ME, ENTRY, '3kaaa') }, [{ key: 'hr', value: 1 }], { now: NOW }), null, 'never names a space entry')
  const edit = P.partFor(row, [{ key: 'hr', value: 150 }], { now: LATER, prior: rec })
  eq([edit.createdAt, edit.updatedAt], [NOW.toISOString(), LATER.toISOString()], 'an edit keeps createdAt and stamps updatedAt')
  eq(P.partFor(row, [{ key: 'hr', value: 1 }], { trackerUri: ride.uri, now: '2026-11-03T09:30:00Z' })?.createdAt, NOW.toISOString(), '`now` may be an ISO string')
  eq(P.partRecordUri(PERSONAL, ME, '3kaaa'), `${PERSONAL}/${ME}/${P.PART_COLLECTION}/3kaaa`, 'its own URI is in the personal space')
  eq(P.partRecordUri(GROUP, ME, '3kaaa'), null, 'never in a group space')
  eq(P.partRecordUri(buildSpaceUri(THEM, SPACE_TYPES.personal, 'self'), ME, '3kaaa'), null, 'never in someone else’s')
  eq(P.partRecordUri(PERSONAL, ME, ''), null, 'needs an rkey')
  ok(P.isPersonalSpaceUri(PERSONAL, ME) && P.isPersonalSpaceUri(PERSONAL) && P.isPersonalSpaceUri(P.partRecordUri(PERSONAL, ME, 'x'), ME), 'isPersonalSpaceUri: the space and a record in it')
  ok(!P.isPersonalSpaceUri(GROUP) && !P.isPersonalSpaceUri(`at://${ME}/${ENTRY}/x`) && !P.isPersonalSpaceUri(PERSONAL, THEM), 'not a group, a public URI or another account’s')
  ok(!P.isPersonalSpaceUri(buildSpaceUri(ME, SPACE_TYPES.personal, 'other')), 'the personal space’s skey is self')
})

// ---- joining ---------------------------------------------------------------------------------------

group('joinPart round-trips a split, and its undo is exact', () => {
  const fields = rideFields(3)
  const { entry, part } = written(ride, '3kaaa', fields)
  const joined = P.joinPart(entry, part, ride)
  eq(joined.value.fields, fields, 'the joined row holds the whole row, in column order')
  eq(P.publicValueOf(joined), entry.value, 'publicValueOf gives back the stored public record exactly')
  eq(JSON.stringify(P.publicValueOf(joined)), JSON.stringify(entry.value), 'byte for byte, key order included')
  eq(P.unjoinRow(joined), { entry: entry.value, part: part.value }, 'unjoinRow: both records as stored')
  eq(P.publicRow(joined), entry, 'publicRow: the entry’s own row')
  ok(!('part' in P.publicRow(joined)), 'no part on the public row')
  eq(Object.keys(joined.value), Object.keys(entry.value), 'the record is marked with nothing (the same keys)')
  eq(joined.part.uri, part.uri, 'the part rides the row, beside the value')
  ok(!namesSpace(joined.value), 'the joined value names no space (the part’s URI is off `value`)')
  eq(P.joinPart(joined, part, ride), joined, 'joining again starts from the public value')
  eq(P.partKeysOf(joined), ['hr'], 'partKeysOf')
  eq(P.partKeysOf(entry), [], 'no part, no keys')
  // Without a schema the part's values come after the entry's.
  eq(P.joinPart(entry, part).value.fields.map((f) => f.key), ['distance', 'moving', 'kcal', 'note', 'hr'], 'without the tracker, the part’s values follow')
  // The part wins for a key in both (a column made private after the row: an old public value).
  const both = entryRow(ride, '3kbbb', [{ key: 'distance', value: 1 }, { key: 'hr', value: 120 }])
  const bothJoined = P.joinPart(both, partRow(ride, '3kbbb', [{ key: 'hr', value: 150 }]), ride)
  eq(bothJoined.value.fields, [{ key: 'distance', value: 1 }, { key: 'hr', value: 150 }], 'the part’s value wins')
  eq(P.publicValueOf(bothJoined).fields, [{ key: 'distance', value: 1 }, { key: 'hr', value: 120 }], 'and the undo keeps the entry’s own')
  // An entry with no `fields` key at all.
  const bare = { rkey: '3kccc', value: { tracker: ride.uri, date: '2026-11-02', createdAt: 'x' } }
  const bareJoined = P.joinPart(bare, partRow(ride, '3kccc', [{ key: 'hr', value: 99 }]), ride)
  eq(bareJoined.value.fields, [{ key: 'hr', value: 99 }], 'an entry without fields takes the part’s')
  eq(P.publicValueOf(bareJoined), bare.value, 'and its undo has no fields key')
  eq(P.joinPart(entry, { value: { fields: 'nope' } }, ride), entry, 'a malformed part gives back the entry')
  eq(P.joinPart(entry, null, ride), entry, 'no part gives back the entry')
  ok(P.publicValueOf(entry) === entry.value && P.publicRow(entry) === entry, 'a row without a part is its own public row (the same objects)')
  eq(P.unjoinRow(entry), { entry: entry.value, part: null }, 'unjoinRow of a row without a part')
  eq(P.unjoinRow(null), { entry: undefined, part: null }, 'unjoinRow of nothing')
})

group('the owner’s join of every entry and part', () => {
  const a = written(ride, '3kaaa', rideFields(1))
  const b = written(ride, '3kbbb', rideFields(2))
  const s = written(strength, '3ksss', [{ key: 'exercise', text: 'Squat' }, { key: 'reps', value: 5 }])
  const ebt = { [ride.uri]: [a.entry, b.entry], [strength.uri]: [s.entry] }
  const parts = [a.part, b.part]
  const out = P.joinEntryParts(ebt, parts, { did: ME, trackers: [ride, strength] })
  eq(out[ride.uri].map((r) => r.value.fields), [rideFields(1), rideFields(2)], 'each row joined by tracker and rkey')
  ok(out[strength.uri] === ebt[strength.uri], 'a list with no part comes back as the same array')
  ok(out !== ebt, 'a new map when something joined')
  ok(P.joinEntryParts(ebt, [], { did: ME }) === ebt, 'no parts: the same map')
  ok(P.joinEntryParts(ebt, undefined, { did: ME }) === ebt, 'no list: the same map')
  ok(P.joinEntryParts(out, parts, { did: ME, trackers: [ride, strength] })[ride.uri][0].value.fields.length === 5, 'joining a joined map again is stable')
  // A stale join (the part is gone) goes back to the public row.
  const stale = P.joinEntryParts(out, [b.part], { did: ME, trackers: [ride, strength] })
  eq(stale[ride.uri][0], a.entry, 'a row whose part is gone reads its public entry again')
  eq(stale[ride.uri][1].value.fields, rideFields(2), 'the other stays joined')
  // Orphans and malformed parts are ignored.
  const orphan = partRow(ride, '3kzzz', [{ key: 'hr', value: 1 }])
  const otherTracker = partRow({ uri: `at://${ME}/to.atpota.tracker.dataset/3kother` }, '3kaaa', [{ key: 'hr', value: 2 }])
  const wrongRkey = partRow(ride, '3kaaa', [{ key: 'hr', value: 3 }], {})
  wrongRkey.value = { ...wrongRkey.value, entry: `at://${ME}/${ENTRY}/3kbbb` }
  const theirs = partRow(ride, '3kaaa', [{ key: 'hr', value: 4 }])
  theirs.value = { ...theirs.value, entry: `at://${THEM}/${ENTRY}/3kaaa` }
  const inGroup = { ...partRow(ride, '3kaaa', [{ key: 'hr', value: 5 }]), uri: buildSpaceRecordUri(GROUP, ME, P.PART_COLLECTION, '3kaaa'), space: GROUP }
  const inPublic = { ...partRow(ride, '3kaaa', [{ key: 'hr', value: 6 }]), uri: `at://${ME}/${P.PART_COLLECTION}/3kaaa`, space: undefined }
  const wrongColl = { ...partRow(ride, '3kaaa', [{ key: 'hr', value: 7 }]), uri: buildSpaceRecordUri(PERSONAL, ME, ENTRY, '3kaaa') }
  const noFields = partRow(ride, '3kaaa', 'x')
  const spaceNamed = partRow(ride, '3kaaa', [{ key: 'hr', value: 8 }])
  spaceNamed.value = { ...spaceNamed.value, tracker: spaceRide.uri }
  for (const [what, p] of [
    ['an orphan', orphan],
    ['a part of another tracker', otherTracker],
    ['a part naming another rkey', wrongRkey],
    ['a part naming someone else’s entry', theirs],
    ['a part in a group space', inGroup],
    ['a part in the public repo', inPublic],
    ['a record of another collection', wrongColl],
    ['a part without fields', noFields],
    ['a part naming a space tracker', spaceNamed],
  ]) {
    ok(!P.isPartRow(p, { did: ME }) || what === 'an orphan' || what === 'a part of another tracker', `${what} is not a well-formed part`)
    const j = P.joinEntryParts({ [ride.uri]: [a.entry] }, [p], { did: ME, trackers: [ride] })
    eq(j[ride.uri][0], a.entry, `${what} joins nothing`)
  }
  ok(P.isPartRow(a.part, { did: ME }) && P.isPartRow(a.part), 'a well-formed part')
  // A tracker in a space never joins, even if a part names its list key.
  const spaceList = { [spaceRide.uri]: [entryRow(spaceRide, '3kaaa', rideFields(1))] }
  const sp = partRow({ uri: spaceRide.uri }, '3kaaa', [{ key: 'hr', value: 9 }])
  ok(P.joinEntryParts(spaceList, [sp], { did: ME, trackers: [spaceRide] }) === spaceList, 'a space tracker’s rows never join')
  // Even one whose list key reads public: the tracker's own `space` decides.
  const spaced = { ...ride, space: GROUP }
  const pubKey = { [ride.uri]: [a.entry] }
  ok(P.joinEntryParts(pubKey, [a.part], { did: ME, trackers: [spaced] }) === pubKey, 'a tracker that names a space never joins, whatever its key')
  // Without the trackers, rows still join (part values after the entry's).
  eq(P.joinEntryParts({ [ride.uri]: [a.entry] }, [a.part], { did: ME })[ride.uri][0].value.fields.map((f) => f.key), ['distance', 'moving', 'kcal', 'note', 'hr'], 'without trackers, no reordering')
})

// ---- editing ------------------------------------------------------------------------------------------

group('an edit re-splits by the current visibility, where the part can be written', () => {
  const { entry, part } = written(ride, '3kaaa', rideFields(1))
  const joined = P.joinPart(entry, part, ride)
  const edited = rideFields(1).map((f) => (f.key === 'hr' ? { ...f, value: 160 } : f.key === 'distance' ? { ...f, value: 21000 } : f))
  const r = P.resplitRow(ride, edited, joined, { writable: true })
  eq(r.part, 'put', 'a private value: put the part')
  eq(r.partFields, [{ key: 'hr', value: 160 }], 'the part holds the new private value')
  ok(!r.entryFields.some((f) => f.key === 'hr'), 'never in the entry')
  eq(r.entryFields.find((f) => f.key === 'distance').value, 21000, 'the public edit lands in the entry')
  const cleared = P.resplitRow(ride, edited.filter((f) => f.key !== 'hr'), joined, { writable: true })
  eq([cleared.part, cleared.partFields], ['delete', []], 'an edit that leaves no private value deletes the part')
  eq(P.resplitRow(ride, rideFields(1).filter((f) => f.key !== 'hr'), entry, { writable: true }).part, 'none', 'no part before and none now')
  eq(P.resplitRow(ride, undefined, joined, { writable: true }), { entryFields: entry.value.fields, partFields: part.value.fields, part: 'keep' }, 'a note-only edit keeps both as stored')
  // Heart rate made public after the row: the edit moves its value to the entry and deletes the part.
  const madePublic = tracker({}, { fields: COLS.map((f) => (f.key === 'hr' ? { ...f, visibility: undefined } : f)) })
  const moved = P.resplitRow(madePublic, joined.value.fields, joined, { writable: true })
  eq([moved.part, moved.entryFields.some((f) => f.key === 'hr')], ['delete', true], 'a column made public moves to the entry on the next edit')
  // Distance made private after the row: the edit moves its value into the part.
  const madePrivate = tracker({}, { fields: COLS.map((f) => (f.key === 'distance' ? { ...f, visibility: 'private' } : f)) })
  const into = P.resplitRow(madePrivate, joined.value.fields, joined, { writable: true })
  eq([into.part, into.partFields.map((f) => f.key), into.entryFields.some((f) => f.key === 'distance')], ['put', ['distance', 'hr'], false], 'a column made private moves to the part on the next edit')
})

group('an edit with nowhere to write the part keeps every private value where it was', () => {
  const { entry, part } = written(ride, '3kaaa', rideFields(1))
  const joined = P.joinPart(entry, part, ride)
  const edited = rideFields(1).map((f) => (f.key === 'hr' ? { ...f, value: 190 } : f.key === 'kcal' ? { ...f, value: 1 } : f))
  const r = P.resplitRow(ride, edited, joined, { writable: false })
  eq(r.part, 'keep', 'the part is left as it is')
  eq(r.partFields, part.value.fields, 'its values unchanged')
  ok(!r.entryFields.some((f) => f.key === 'hr'), 'the new private value never reaches the entry')
  eq(r.entryFields.find((f) => f.key === 'kcal').value, 1, 'the other columns take the edit')
  // A row written before Heart rate went private: its old public value stays in the entry.
  const old = entryRow(ride, '3kold', rideFields(4))
  const o = P.resplitRow(ride, rideFields(4).map((f) => (f.key === 'hr' ? { ...f, value: 1 } : f)), old, { writable: false })
  eq([o.part, o.entryFields.find((f) => f.key === 'hr')?.value], ['none', 144], 'an old public value stays in the entry, unchanged')
  eq(o.entryFields.map((f) => f.key), ['distance', 'moving', 'hr', 'kcal', 'note'], 'in column order')
  const removed = P.resplitRow(ride, rideFields(4).filter((f) => f.key !== 'hr'), old, { writable: false })
  eq(removed.entryFields.find((f) => f.key === 'hr')?.value, 144, 'clearing a locked private input changes nothing')
  // A key the part holds whose column went public: still frozen, the part can't be rewritten.
  const madePublic = tracker({}, { fields: COLS.map((f) => (f.key === 'hr' ? { ...f, visibility: undefined } : f)) })
  const f = P.resplitRow(madePublic, edited, joined, { writable: false })
  eq([f.part, f.entryFields.some((x) => x.key === 'hr')], ['keep', false], 'a key the part holds stays in the part')
  // A new row on a form with no private column: as it came.
  const fields = [{ key: 'exercise', text: 'Squat' }]
  ok(P.resplitRow(strength, fields, entryRow(strength, '3k', []), { writable: false }).entryFields === fields, 'no private column: the same array')
})

// ---- audiences ------------------------------------------------------------------------------------------

group('broadcast surfaces drop unlisted and private values', () => {
  const fields = rideFields(1)
  eq(P.broadcastFields(ride, fields).map((f) => f.key), ['distance', 'moving', 'note'], 'only the public columns')
  eq(P.broadcastFields(unlistedRide, fields).map((f) => f.key), ['distance', 'moving', 'note'], 'by the column’s own visibility (the surface filters the entry)')
  ok(P.broadcastFields(strength, fields) === fields, 'a form with no column visibility: the same array')
  eq(P.broadcastFields(spaceRide, fields), [], 'nothing of a tracker in a space')
  eq(P.broadcastFields(ride, [{ key: 'gone', value: 1 }]), [{ key: 'gone', value: 1 }], 'a key no column names stays (absent = public)')
  ok(P.fieldOnBroadcast(ride, 'distance') && !P.fieldOnBroadcast(ride, 'kcal') && !P.fieldOnBroadcast(ride, 'hr') && !P.fieldOnBroadcast(spaceRide, 'distance'), 'fieldOnBroadcast')
  const { entry, part } = written(ride, '3kaaa', fields)
  const joined = P.joinPart(entry, part, ride)
  const bv = P.broadcastValue(ride, joined)
  eq(bv.fields.map((f) => f.key), ['distance', 'moving', 'note'], 'a joined row’s broadcast value')
  ok(!JSON.stringify(bv).includes('"hr"') && !JSON.stringify(bv).includes('"kcal"'), 'no private and no unlisted value')
  // Heart rate made public after the row: the old value is only in the part, and stays off.
  const madePublic = tracker({}, { fields: COLS.map((f) => (f.key === 'hr' ? { ...f, visibility: undefined } : f)) })
  ok(!P.broadcastValue(madePublic, joined).fields.some((f) => f.key === 'hr'), 'a part’s value never reaches a broadcast surface, whatever the column says now')
  // Calories made unlisted after the row: the public entry holds it, but the surface drops it.
  ok(!P.broadcastValue(ride, entryRow(ride, '3kold', fields)).fields.some((f) => f.key === 'kcal'), 'the current visibility is applied to old rows')
  const rows = [joined, entryRow(ride, '3kbbb', P.splitRow(ride, rideFields(2)).entryFields)]
  const out = P.broadcastRows(ride, rows)
  ok(out.every((r) => !('part' in r)) && out.every((r) => !r.value.fields.some((f) => f.key === 'hr' || f.key === 'kcal')), 'broadcastRows: no part and no hidden value')
  const plain = [entryRow(strength, '3ks', [{ key: 'reps', value: 5 }])]
  ok(P.broadcastRows(strength, plain) === plain, 'rows of a form with no column visibility: the same list')
  ok(P.broadcastValue(strength, plain[0]) === plain[0].value, 'and the same value')
})

group('someone else reads public and off-your-profile values, never private ones', () => {
  const fields = rideFields(1)
  ok(P.viewerFields(ride, fields, { owner: true }) === fields, 'the owner reads everything')
  eq(P.viewerFields(ride, fields).map((f) => f.key), ['distance', 'moving', 'kcal', 'note'], 'anyone else: no private column')
  ok(P.viewerFields(strength, fields) === fields, 'a form with no private column: the same array')
  ok(P.viewerFields(spaceRide, fields) === fields, 'a tracker in a space: its members read every column')
  ok(P.fieldShownToOthers(ride, 'kcal') && !P.fieldShownToOthers(ride, 'hr') && P.fieldShownToOthers(spaceRide, 'hr'), 'fieldShownToOthers')
  const { entry, part } = written(ride, '3kaaa', fields)
  const joined = P.joinPart(entry, part, ride)
  const seen = P.viewerRows(ride, [joined, entryRow(ride, '3kold', fields)])
  ok(seen.every((r) => !('part' in r) && !r.value.fields.some((f) => f.key === 'hr')), 'viewerRows: no part, no private value (an old one in the entry included)')
  const own = [joined]
  ok(P.viewerRows(ride, own, { owner: true }) === own, 'the owner’s rows as they are')
  const plain = [entryRow(strength, '3ks', [{ key: 'reps', value: 5 }])]
  ok(P.viewerRows(strength, plain) === plain, 'rows of a form with no private column: the same list')
})

// ---- totals, metrics and goals ------------------------------------------------------------------------------

const metric = (over = {}) => ({ key: 'm', label: '', basis: 'field', field: 'distance', aggregation: 'sum', period: 'week', ...over })
const pace = metric({ key: 'pace', label: 'Pace', basis: 'ratio', field: 'moving', over: 'distance' })
const ahr = metric({ key: 'ahr', label: 'Average heart rate', field: 'hr', aggregation: 'mean' })
const kcalWeek = metric({ key: 'kcal', label: 'Calories this week', field: 'kcal' })
const rows = metric({ key: 'rows', label: 'Rides', basis: 'count', aggregation: 'count' })

group('a total and a metric are as private as their most private input', () => {
  eq(P.rollupInputs(ride, 'beats').map((f) => f.key), ['hr', 'moving'], 'a total reads its expression’s columns')
  eq(P.rollupInputs(ride, ROLLUPS[0]).map((f) => f.key), ['hr', 'moving'], 'given the total itself')
  eq(P.rollupInputs(ride, 'gone'), [], 'a total that is gone reads nothing')
  eq(P.rollupInputs(ride, { key: 'bad', expr: 'hr +' }), [], 'one that doesn’t parse reads nothing')
  eq(P.rollupVisibility(ride, 'beats'), { visibility: 'private', inputs: [{ key: 'hr', label: 'Heart rate', visibility: 'private' }, { key: 'moving', label: 'Moving time', visibility: 'public' }] }, 'Beats is private (Heart rate)')
  eq(P.rollupVisibility(ride, 'pacepart').visibility, 'public', 'a total of public columns is public')
  eq(P.rollupVisibility(ride, 'burn').visibility, 'unlisted', 'a total of an unlisted column is off your profile')
  eq(P.rollupVisibility(unlistedRide, 'pacepart').visibility, 'unlisted', 'capped by an unlisted tracker')
  eq(P.rollupVisibility(spaceRide, 'pacepart').visibility, 'private', 'everything in a space is private')

  eq(P.metricInputs(ride, pace).map((f) => f.key), ['distance', 'moving'], 'a ratio reads its two columns, in column order')
  eq(P.metricInputs(ride, ahr).map((f) => f.key), ['hr'], 'a column metric reads its column')
  eq(P.metricInputs(ride, metric({ basis: 'rollup', field: 'beats' })).map((f) => f.key), ['moving', 'hr'], 'a total metric reads the total’s columns')
  eq(P.metricInputs(ride, rows), [], 'a count reads no column')
  eq(P.metricInputs(ride, metric({ basis: 'ratio', field: 'moving', over: 'moving' })).map((f) => f.key), ['moving'], 'each column once')
  eq(P.metricInputs(ride, null), [], 'no metric')
  eq(P.metricVisibility(ride, pace).visibility, 'public', 'Pace is public')
  eq(P.metricVisibility(ride, ahr).visibility, 'private', 'Average heart rate is private')
  eq(P.metricVisibility(ride, metric({ basis: 'ratio', field: 'kcal', over: 'distance' })).visibility, 'unlisted', 'the most private input wins (unlisted over public)')
  eq(P.metricVisibility(ride, metric({ basis: 'ratio', field: 'hr', over: 'kcal' })).visibility, 'private', 'the most private input wins (private over unlisted)')
  eq(P.metricVisibility(ride, rows).visibility, 'public', 'a count reads as its tracker (public)')
  eq(P.metricVisibility(unlistedRide, rows).visibility, 'unlisted', 'a count reads as its tracker (unlisted)')
  eq(P.metricVisibility(unlistedRide, pace).visibility, 'unlisted', 'an unlisted tracker’s Pace is off your profile')

  ok(P.metricReadsPrivate(ride, ahr) && !P.metricReadsPrivate(ride, pace) && !P.metricReadsPrivate(ride, kcalWeek), 'metricReadsPrivate')
  ok(!P.metricReadsPrivate(spaceRide, ahr), 'a tracker in a space has no personal part')
  ok(P.metricShownToOthers(ride, pace) && P.metricShownToOthers(ride, kcalWeek) && !P.metricShownToOthers(ride, ahr), 'someone else sees a metric unless it reads a private input')
  ok(P.metricShownToOthers(spaceRide, ahr), 'a group space’s members see every metric')
  ok(P.metricOnBroadcast(ride, pace) && !P.metricOnBroadcast(ride, kcalWeek) && !P.metricOnBroadcast(ride, ahr), 'a broadcast surface prints only metrics of public columns')
  ok(P.metricOnBroadcast(ride, rows) && !P.metricOnBroadcast(spaceRide, pace), 'a count is broadcastable; nothing in a space is')

  eq(P.goalInputs(ride, { type: 'reach', basis: 'field', key: 'hr' }).map((f) => f.key), ['hr'], 'a goal on a column')
  eq(P.goalInputs(ride, { type: 'reach', basis: 'rollup', key: 'beats' }).map((f) => f.key), ['moving', 'hr'], 'a goal on a total')
  eq(P.goalInputs(ride, { type: 'streak', basis: 'count' }), [], 'a count goal')
  eq(P.goalInputs(tracker({}, { goal: { type: 'reach', basis: 'field', key: 'kcal' } })).map((f) => f.key), ['kcal'], 'the tracker’s own goal by default')
  eq(P.goalVisibility(ride, { type: 'reach', basis: 'field', key: 'distance' }).visibility, 'public', 'goalVisibility')
  ok(P.goalReadsPrivate(ride, { basis: 'rollup', key: 'beats' }) && !P.goalReadsPrivate(ride, { basis: 'field', key: 'kcal' }), 'goalReadsPrivate')
  ok(P.goalOnBroadcast(ride, { basis: 'field', key: 'distance' }) && !P.goalOnBroadcast(ride, { basis: 'field', key: 'kcal' }) && P.goalOnBroadcast(ride, { basis: 'count' }), 'goalOnBroadcast')
  ok(P.goalOnBroadcast(strength) && P.goalOnBroadcast(ride, null), 'no goal reads nothing')
})

group('the metric editor’s reading line', () => {
  eq(P.metricVisibilityWords(ride, pace), 'Pace uses Distance and Moving time, and both are public', 'two public inputs')
  eq(P.metricVisibilityWords(ride, ahr), 'Average heart rate uses Heart rate, which is private', 'one private input')
  eq(P.metricVisibilityWords(ride, kcalWeek), 'Calories this week uses Calories, which is off your profile', 'one off-your-profile input')
  eq(P.metricVisibilityWords(ride, metric({ label: 'Beats', basis: 'rollup', field: 'beats' })), 'Beats uses Moving time and Heart rate, and Heart rate is private, so it is too', 'mixed: the most private one named')
  eq(P.metricVisibilityWords(ride, metric({ label: 'Mix', basis: 'ratio', field: 'hr', over: 'kcal' })), 'Mix uses Heart rate and Calories, and Heart rate is private, so it is too', 'private over unlisted')
  eq(P.metricVisibilityWords(ride, rows), 'Rides counts rows, which are public', 'a count')
  eq(P.metricVisibilityWords(unlistedRide, pace), 'Pace uses Distance and Moving time, and both are off your profile', 'an unlisted tracker’s public columns read off your profile')
  eq(P.metricVisibilityWords(unlistedRide, rows), 'Rides counts rows, which are off your profile', 'a count on an unlisted tracker')
  const three = tracker({}, { rollups: [{ key: 'all3', label: 'All', expr: 'distance + moving + note2' }], fields: [...COLS, { key: 'note2', label: 'Cadence', type: 'number' }] })
  eq(P.metricVisibilityWords(three, metric({ label: 'All', basis: 'rollup', field: 'all3' })), 'All uses Distance, Moving time and Cadence, and all three are public', 'three inputs')
  eq(P.metricVisibilityWords(ride, pace, 'My pace'), 'My pace uses Distance and Moving time, and both are public', 'a name passed in')
  ok(/^This week’s distance uses Distance, which is public$/.test(P.metricVisibilityWords(ride, metric())), 'an unnamed metric reads its suggested label')
  eq(P.metricVisibilityWords(ride, metric({ field: 'gone' })), '', 'a broken metric says nothing here')
  eq(P.metricVisibilityWords(spaceRide, pace), '', 'a tracker in a space: no line')
  eq(P.metricVisibilityWords(run, { key: 'w', label: 'Week', basis: 'value', aggregation: 'sum', period: 'week' }), '', 'not a form: no line')
  eq(P.metricVisibilityWords(ride, null), '', 'no metric')
  for (const m of [pace, ahr, kcalWeek, rows]) ok(!/—/.test(P.metricVisibilityWords(ride, m)), 'no em dash')
})

// ---- challenges, templates, records ----------------------------------------------------------------------------

group('a challenge can’t count a private column', () => {
  eq(P.challengeCountProblem(ride, { type: 'reach', basis: 'field', key: 'hr' }), { code: 'private', key: 'hr', label: 'Heart rate' }, 'a private column')
  eq(P.challengeCountProblem(ride, { type: 'reach', basis: 'rollup', key: 'beats' }), { code: 'private', key: 'beats', label: 'Beats' }, 'a total reading one')
  eq(P.challengeCountProblem(ride, { type: 'reach', basis: 'field', key: 'distance' }), null, 'a public column counts')
  eq(P.challengeCountProblem(ride, { type: 'reach', basis: 'field', key: 'kcal' }), null, 'an off-your-profile column counts (still public data; the owner’s open question)')
  eq(P.challengeCountProblem(ride, { type: 'reach', basis: 'rollup', key: 'pacepart' }), null, 'a total of public columns counts')
  eq(P.challengeCountProblem(ride, { type: 'streak', basis: 'count' }), null, 'a count counts')
  eq(P.challengeCountProblem(spaceRide, { type: 'reach', basis: 'field', key: 'hr' }), null, 'a tracker in a space has no per-column privacy')
  eq(P.challengeCountProblem(ride, null), null, 'no goal')
  ok(!P.canCountForChallenge(ride, { basis: 'field', key: 'hr' }) && P.canCountForChallenge(ride, { basis: 'field', key: 'distance' }), 'canCountForChallenge')
})

group('templates and records', () => {
  const stripped = P.stripForTemplate(COLS)
  ok(stripped.every((f) => !('visibility' in f)), 'a template’s columns carry no visibility')
  eq(stripped.map((f) => f.key), COLS.map((f) => f.key), 'and keep every column')
  ok(stripped[0] === COLS[0], 'a column without one is the same object')
  const plain = strength.value.fields
  ok(P.stripForTemplate(plain) === plain, 'columns with none: the same array')
  eq(P.stripForTemplate(undefined), undefined, 'no columns')

  const rec = { name: 'Ride', fields: [...COLS, { key: 'x', label: 'X', type: 'number', visibility: 'public' }, { key: 'y', label: 'Y', type: 'number', visibility: 'secret' }] }
  const clean = P.cleanFieldPrivacy('dataset', rec)
  eq(clean.fields.map((f) => f.visibility ?? null), [null, null, 'private', 'unlisted', null, null, null], 'a form keeps unlisted and private and drops public and unknown values')
  ok(!('visibility' in clean.fields[5]), 'a public column is written without the key')
  eq(P.cleanFieldPrivacy('dataset', rec, { inSpace: true }).fields.map((f) => f.visibility ?? null), [null, null, null, null, null, null, null], 'in a space every column’s is dropped')
  const game = { roundFields: [{ key: 'pts', label: 'Points', visibility: 'private' }] }
  ok(!('visibility' in P.cleanFieldPrivacy('game', game).roundFields[0]), 'another substrate never carries one')
  const fine = { name: 'Ride', fields: COLS }
  ok(P.cleanFieldPrivacy('dataset', fine) === fine, 'nothing to drop: the same record')
  ok(P.cleanFieldPrivacy('dataset', strength.value) === strength.value, 'a form with none: the same record')
  ok(P.cleanFieldPrivacy('number', run.value) === run.value, 'a number tracker: the same record')
  eq(P.cleanFieldPrivacy('dataset', null), null, 'no record')
})

group('the private inputs’ locks and their reasons', () => {
  const { entry, part } = written(ride, '3kaaa', rideFields(1))
  const joined = P.joinPart(entry, part, ride)
  eq(P.privateInputLocks(ride, { writable: false }), { hr: P.PRIVATE_LOCK_WORDS.unavailable }, 'where the part can’t be written, the private column is locked')
  eq(P.privateInputLocks(ride, { writable: true }), {}, 'a new row needs only somewhere to write')
  eq(P.privateInputLocks(ride, { writable: true, loaded: false }), {}, 'a new row doesn’t wait for the parts')
  eq(P.privateInputLocks(ride, { writable: true, loaded: false, row: entry }), { hr: P.PRIVATE_LOCK_WORDS.loading }, 'an edit waits until the parts are read')
  eq(P.privateInputLocks(ride, { writable: true, loaded: true, row: joined }), {}, 'once read, nothing is locked')
  const madePublic = tracker({}, { fields: COLS.map((f) => (f.key === 'hr' ? { ...f, visibility: undefined } : f)) })
  eq(P.privateInputLocks(madePublic, { writable: false, row: joined }), { hr: P.PRIVATE_LOCK_WORDS.unavailable }, 'a key the row’s part holds is locked too')
  ok(P.privateInputLocks(strength, { writable: false }) === P.privateInputLocks(spaceRide, { writable: false }), 'no private column, or a space: the one empty set')
  eq(Object.keys(P.privateInputLocks(spaceRide, { writable: false })), [], 'a tracker in a space locks nothing')
})

group('the owner’s figures over private columns: read, waiting or unavailable here', () => {
  const { entry, part } = written(ride, '3kaaa', rideFields(1))
  const joined = P.joinPart(entry, part, ride)
  eq(P.privatePartsHold(ride, [entry]), 'loading', 'not read yet: wait')
  eq(P.privatePartsHold(ride, null), 'loading', 'no entries yet: wait')
  eq(P.privatePartsHold(ride, [entry], { read: true }), null, 'read whole this session: nothing to wait for')
  eq(P.privatePartsHold(ride, [entry, joined]), null, 'a row already carries its part (the snapshot’s)')
  eq(P.privatePartsHold(ride, [entry], { reachable: false }), 'unavailable', 'spaces don’t work here: unavailable, never a wait for ever')
  eq(P.privatePartsHold(ride, [entry], { read: true, reachable: false }), null, 'read is read')
  eq(P.privatePartsHold(strength, [entryRow(strength, '3ks', [])], { reachable: false }), null, 'no private column: nothing')
  eq(P.privatePartsHold(spaceRide, [], { reachable: false }), null, 'a tracker in a space: nothing')
  eq(P.privatePartsHold(null, null, { reachable: false }), null, 'no tracker yet: nothing')
})

// ---- routes (P8.6, D-28) ----------------------------------------------------------------------------------------------

const WCOLS = [
  { key: 'distance', label: 'Distance', type: 'number', dimension: 'distance', unit: 'm', scale: 3 },
  { key: 'moving', label: 'Moving time', type: 'duration', unit: 's', scale: 0 },
  { key: 'hr', label: 'Average heart rate', type: 'number', unit: 'bpm', scale: 0 },
]
const HR_PRIVATE = WCOLS.map((f) => (f.key === 'hr' ? { ...f, visibility: 'private' } : f))
// A Running workout whose routes are `routes` ('public', 'private', or null: off).
const workout = (routes, over = {}, valueOver = {}) => ({
  substrate: 'dataset',
  uri: `at://${ME}/to.atpota.tracker.dataset/3kwrun`,
  ...over,
  value: {
    $type: 'to.atpota.tracker.dataset',
    name: 'Running',
    inputMethod: 'form',
    entryMode: 'workout',
    sport: 'run',
    ...(routes ? { routes: { visibility: routes } } : {}),
    visibility: 'public',
    fields: WCOLS,
    createdAt: '2026-10-01T08:00:00Z',
    ...valueOver,
  },
})
const dsUri = (rkey) => `at://${ME}/to.atpota.tracker.dataset/${rkey}`
const pubRun = workout('public', { uri: dsUri('3kwpub') })
const privRun = workout('private')
const offRun = workout(null, { uri: dsUri('3kwoff') })
const unknownRun = workout(null, { uri: dsUri('3kwunk') }, { routes: { visibility: 'friends' } })
// Private routes and a private column (heart rate); public routes and one.
const privHrRun = workout('private', { uri: `at://${ME}/to.atpota.tracker.dataset/3kwhr` }, { fields: HR_PRIVATE })
const pubHrRun = workout('public', { uri: `at://${ME}/to.atpota.tracker.dataset/3kwph` }, { fields: HR_PRIVATE })
const spaceRun = workout('public', { uri: buildSpaceRecordUri(GROUP, ME, 'to.atpota.tracker.dataset', '3kswrun'), space: GROUP })
// A plain form that says it keeps routes: never (routes are a workout's).
const routedRide = tracker({}, { routes: { visibility: 'public' } })

// An 8.5 km loop, every point with its time, height and heart rate (what a
// parsed file holds in memory, and nothing here may store).
const TRACK = Array.from({ length: 401 }, (_, i) => {
  const a = (i / 400) * 2 * Math.PI
  return { lat: 51.5 + 0.012 * Math.sin(a), lon: -0.12 + 0.02 * (1 - Math.cos(a)), ele: 20 + (i % 7), hr: 140 + (i % 11), time: new Date(Date.UTC(2026, 10, 2, 7, 0, i * 7)).toISOString() }
})
const PUB = R.storedRoute(TRACK, 'public')
const PRIV = R.storedRoute(TRACK, 'private')
const runFields = (n = 1) => [
  { key: 'distance', value: 8541000 + n },
  { key: 'moving', value: 2700 + n },
  { key: 'hr', value: 150 + n },
]
const publicRunFields = (n = 1) => runFields(n).filter((fv) => fv.key !== 'hr')
// A part as the store writes it, through partFor (a route-only one has fields: []).
const routePartRow = (t, rkey, fields, route) => ({
  uri: buildSpaceRecordUri(PERSONAL, ME, P.PART_COLLECTION, rkey),
  cid: `pcid-${rkey}`,
  rkey,
  space: PERSONAL,
  value: P.partFor({ rkey }, fields, { did: ME, trackerUri: t.uri, now: '2026-11-02T18:00:00.000Z', route }),
})
const isObj = (x) => !!x && typeof x === 'object' && !Array.isArray(x)
const holds = (x, route) => JSON.stringify(x ?? null).includes(route.polyline)
const withoutRoute = (v) => {
  const { route: _r, ...rest } = v
  return rest
}

group('routes: where a workout’s go, in effect (P8.6)', () => {
  const lex = (n) => JSON.parse(readFileSync(`${root}lexicons/to.atpota.tracker.${n}.json`, 'utf8'))
  eq(ROUTE_VISIBILITIES, ['public', 'private'], 'two places a route may go')
  eq(lex('dataset').defs.routeSettings.properties.visibility.knownValues, ROUTE_VISIBILITIES, 'the dataset #routeSettings knownValues are the model’s')
  eq(lex('entryPart').defs.main.record.properties.route.ref, 'to.atpota.tracker.entry#route', 'the part’s route is the entry’s #route')
  ok(lex('entryPart').defs.main.record.required.includes('fields'), 'a part still requires fields (one holding only a route writes [])')
  eq(Object.keys(lex('entry').defs.route.properties), ['polyline', 'trimmed'], 'the #route def takes only the line and what was cut')

  eq(P.routeVisibility(pubRun), 'public', 'public routes')
  eq(P.routeVisibility(privRun), 'private', 'private routes')
  eq(P.routeVisibility(offRun), null, 'absent: off')
  eq(P.routeVisibility(unknownRun), null, 'a setting the app doesn’t know reads off')
  eq(P.routeVisibility(routedRide), null, 'a plain form never keeps routes')
  eq(P.routeVisibility(run), null, 'a number tracker')
  eq(P.routeVisibility(spaceRun), null, 'a tracker in a space: routes aren’t offered there')
  eq(P.routeVisibility({ substrate: 'dataset', space: null, value: { ...pubRun.value, visibility: 'space' } }), null, 'a draft headed for a space')
  eq(P.routeVisibility({ ...pubRun, value: { ...pubRun.value, visibility: 'unlisted' } }), 'public', 'an unlisted workout’s public routes still ride the public entry')
  eq(P.routeVisibility(null), null, 'no tracker')

  ok(P.hasPrivateRoutes(privRun) && P.hasPrivateRoutes(privHrRun), 'private routes')
  ok(![pubRun, offRun, unknownRun, spaceRun, routedRide, strength, null].some(P.hasPrivateRoutes), 'nothing else keeps routes in the parts')
  ok(!P.hasPrivateColumns(privRun), 'private routes are not a private column (History, metric tiles and exports read that)')
  ok([privRun, privHrRun, pubHrRun, ride].every(P.writesParts), 'a private column or private routes: rows may have parts')
  ok(![pubRun, offRun, spaceRun, strength, run].some(P.writesParts), 'routes off or public and no private column: no part, never a blind part delete')

  eq(Object.keys(P.ROUTE_HOLD_WORDS), ['unavailable', 'loading'], 'the two reasons a private route isn’t there')
  ok(/no route is saved/.test(P.ROUTE_HOLD_WORDS.unavailable), 'where the part can’t be written, it says no route is saved')
  for (const s of Object.values(P.ROUTE_HOLD_WORDS)) {
    ok(!/—/.test(s) && !/encrypt/i.test(s), `no em dash, never encrypted: ${s}`)
    ok(/^[A-Z]/.test(s) && /\.$/.test(s) && s.slice(1) === s.slice(1).toLowerCase(), `a sentence, sentence case: ${s}`)
  }
})

group('a split places a new row’s route by its tracker’s routes', () => {
  ok(isObj(PUB) && isObj(PRIV), 'the loop keeps a route both ways')
  eq(Object.keys(PUB), ['polyline', 'trimmed'], 'a public route: the line and what was cut, nothing else')
  eq(Object.keys(PRIV), ['polyline'], 'a private route: the line alone')
  const f = runFields(1)
  for (const t of [pubRun, privRun, offRun, privHrRun, spaceRun]) {
    eq(Object.keys(P.splitRow(t, f)), ['entryFields', 'partFields'], `no route given: P8.3’s two keys (${t.uri})`)
    eq(Object.keys(P.splitRow(t, f, { route: null })), ['entryFields', 'partFields'], `route null: the same (${t.uri})`)
    eq(Object.keys(P.splitRow(t, f, { route: undefined, partWritable: false })), ['entryFields', 'partFields'], `route undefined: the same (${t.uri})`)
  }

  const pub = P.splitRow(pubRun, f, { route: PUB })
  eq(pub, { entryFields: f, partFields: [], entryRoute: PUB }, 'public: the trimmed route rides the entry')
  ok(pub.entryFields === f, 'no private column: the fields as they came')
  ok(pub.entryRoute !== PUB, 'the route is copied, never the caller’s object')
  eq(P.splitRow(pubRun, f, { route: PRIV }), { entryFields: f, partFields: [], routeDropped: 'untrimmed' }, 'public and a route that isn’t trimmed: never written public')
  eq(P.splitRow(pubRun, f, { route: { polyline: PUB.polyline, trimmed: 100 } }).routeDropped, 'untrimmed', 'cut less than 500 m: never written public')
  eq(P.splitRow(privRun, f, { route: PRIV }), { entryFields: f, partFields: [], partRoute: PRIV }, 'private: the part gets it, the entry none')
  eq(P.splitRow(privRun, f, { route: PRIV, partWritable: false }), { entryFields: f, partFields: [], routeDropped: 'unavailable' }, 'private where the part can’t be written: no route anywhere, and a flag to word')
  eq(P.splitRow(privRun, f, { route: PUB, partWritable: false }).routeDropped, 'unavailable', 'never falls back to the public entry, even with a trimmed route')
  eq(P.splitRow(offRun, f, { route: PUB }).routeDropped, 'off', 'off: no route')
  eq(P.splitRow(unknownRun, f, { route: PUB }).routeDropped, 'off', 'a setting the app doesn’t know: no route')
  eq(P.splitRow(routedRide, rideFields(1), { route: PUB }).routeDropped, 'off', 'a plain form: no route')
  eq(P.splitRow(spaceRun, f, { route: PUB }).routeDropped, 'space', 'a tracker in a space: no route')
  eq(P.splitRow({ ...pubRun, value: { ...pubRun.value, visibility: 'space' } }, f, { route: PUB }).routeDropped, 'space', 'a draft headed for a space: no route')

  const bad = [
    ['a full track’s points', { ...PUB, points: TRACK }],
    ['its times', { polyline: PRIV.polyline, times: TRACK.map((p) => p.time) }],
    ['a point count', { polyline: PRIV.polyline, count: 401 }],
    ['a malformed line', { polyline: 'x', trimmed: 500 }],
    ['a line that isn’t a string', { polyline: 42 }],
    ['a negative trim', { polyline: PUB.polyline, trimmed: -1 }],
    ['a fractional trim', { polyline: PUB.polyline, trimmed: 500.5 }],
    ['a line too long for the lexicon', { polyline: '_p~iF~ps|U'.repeat(800) }],
    ['a string', PUB.polyline],
  ]
  for (const [why, route] of bad) {
    const s = P.splitRow(pubRun, f, { route })
    eq(s.routeDropped, 'invalid', `not a route’s shape, ${why}: dropped`)
    ok(!('entryRoute' in s) && !('partRoute' in s), `nor placed anywhere (${why})`)
    eq(P.splitRow(privRun, f, { route }).routeDropped, 'invalid', `nor in the part (${why})`)
  }

  const both = P.splitRow(privHrRun, f, { route: PRIV })
  eq(both.entryFields.map((x) => x.key), ['distance', 'moving'], 'private routes and a private column: the entry’s values')
  eq(both.partFields.map((x) => x.key), ['hr'], 'the part’s values')
  eq(both.partRoute, PRIV, 'and the part’s route')
  ok(!('entryRoute' in both) && !holds(both.entryFields, PRIV), 'the entry gets none of it')
  const pubHr = P.splitRow(pubHrRun, f, { route: PUB })
  eq([pubHr.entryFields.map((x) => x.key), pubHr.partFields.map((x) => x.key), pubHr.entryRoute], [['distance', 'moving'], ['hr'], PUB], 'public routes and a private column: the route in the entry, the value in the part')

  for (const s of [pub, both, pubHr, P.splitRow(privRun, f, { route: PRIV, partWritable: false }), P.splitRow(offRun, f, { route: PUB })]) {
    ok(Object.values(s).every((v) => v != null), `never a null-valued key: ${Object.keys(s).join(', ')}`)
  }

  // The trim, measured on the DECODED stored line against the original track.
  const dec = R.decodePolyline(pub.entryRoute.polyline)
  const start = TRACK[0]
  const end = TRACK[TRACK.length - 1]
  ok(dec.length >= 2 && dec.every((p) => R.haversine(p, start) >= R.ROUTE_TRIM_METRES && R.haversine(p, end) >= R.ROUTE_TRIM_METRES), 'no stored point of the public route is within 500 m of the track’s start or end')
  ok(!holds(pub, { polyline: PRIV.polyline }), 'the public route is not the whole line')
  ok(!JSON.stringify([pub, both, pubHr]).includes(TRACK[0].time), 'no time of the track is in any split')
})

group('the part record carries a private route', () => {
  const rkey = '3kwr1'
  const entry = entryRow(privRun, rkey, publicRunFields(1))
  const at = { did: ME, trackerUri: privRun.uri, now: NOW }
  const only = P.partFor({ rkey, value: entry.value }, [], { ...at, route: PRIV })
  eq(Object.keys(only), ['$type', 'entry', 'tracker', 'fields', 'route', 'createdAt'], 'fields, then the route, then createdAt')
  eq(only.fields, [], 'a part holding only a route writes fields: [] (the lexicon requires the key)')
  eq(only.route, PRIV, 'the private route, whole')
  ok(only.route !== PRIV, 'copied, never the caller’s object')
  eq([only.entry, only.tracker, only.createdAt], [`at://${ME}/${ENTRY}/${rkey}`, privRun.uri, NOW.toISOString()], 'it names its public entry and tracker')
  ok(!namesSpace(only), 'and no space')
  const asRow = { uri: buildSpaceRecordUri(PERSONAL, ME, P.PART_COLLECTION, rkey), rkey, space: PERSONAL, value: only }
  ok(P.isPartRow(asRow, { did: ME }), 'a route-only part is a well-formed part')
  eq(Object.keys(P.partFor({ rkey, value: entry.value }, [{ key: 'hr', value: 151 }], { ...at, route: PRIV })), ['$type', 'entry', 'tracker', 'fields', 'route', 'createdAt'], 'values and a route: the same order')
  eq(Object.keys(P.partFor({ rkey, value: entry.value }, [{ key: 'hr', value: 151 }], at)), ['$type', 'entry', 'tracker', 'fields', 'createdAt'], 'no route: P8.3’s part, key for key')
  eq(P.partFor({ rkey, value: entry.value }, [], at), null, 'no values and no route: no part')
  eq(P.partFor({ rkey, value: entry.value }, [], { ...at, route: null }), null, 'route null and no values: no part')
  eq(P.partFor({ rkey, value: entry.value }, [], { ...at, route: { ...PRIV, times: [TRACK[0].time] } }), null, 'a route carrying the track’s times is never written')
  eq(P.partFor({ rkey, value: entry.value }, [], { ...at, trackerUri: spaceRun.uri, route: PRIV }), null, 'a part never names a space tracker')

  const edited = P.partFor({ rkey, value: entry.value }, [], { ...at, now: LATER, prior: only })
  eq(edited.route, PRIV, 'an edit keeps the prior part’s route (it never moves)')
  eq([edited.createdAt, edited.updatedAt], [only.createdAt, LATER.toISOString()], 'keeping createdAt and stamping updatedAt')
  eq(Object.keys(edited), ['$type', 'entry', 'tracker', 'fields', 'route', 'createdAt', 'updatedAt'], 'in the record’s order')
  eq(P.partFor({ rkey, value: entry.value }, [{ key: 'hr', value: 152 }], { ...at, prior: only }).route, PRIV, 'an edit with values keeps it too')
  eq(P.partFor({ rkey, value: entry.value }, [], { ...at, prior: only, route: null }), null, 'route null drops it: with no values, no part')
  ok(!('route' in P.partFor({ rkey, value: entry.value }, [{ key: 'hr', value: 152 }], { ...at, prior: only, route: null })), 'route null with values: the part without it')
  eq(P.partFor({ rkey, value: entry.value }, [], { ...at, prior: { ...only, route: { polyline: 'x' } } }), null, 'a malformed prior route is never carried')
})

group('joining: a private route stays on the part, never in the row’s value', () => {
  const rkey = '3kwr1'
  const entry = entryRow(privRun, rkey, publicRunFields(1))
  const part = routePartRow(privRun, rkey, [], PRIV)
  const joined = P.joinPart(entry, part, privRun)
  ok(joined.value === entry.value, 'a part with no values: the value is the entry’s own, the same object')
  ok(!('route' in joined.value), 'the private route never enters the row’s value')
  eq(joined.part.entryFields, entry.value.fields, 'the part carries the entry’s own fields')
  eq(P.routeOf(joined), PRIV, 'the owner reads it through routeOf')
  ok(P.routeIsPrivate(joined), 'and knows it is the private one')
  eq(P.publicValueOf(joined), entry.value, 'publicValueOf: the stored public record')
  eq(P.unjoinRow(joined), { entry: entry.value, part: part.value }, 'unjoinRow: both records, the route in the part')
  eq(P.publicRow(joined), entry, 'publicRow: the entry alone')
  ok(!holds(P.publicRow(joined), PRIV) && !holds(P.publicValueOf(joined), PRIV), 'no point of it in the public row')

  const hrEntry = entryRow(privHrRun, '3kwr2', publicRunFields(2))
  const hrPart = routePartRow(privHrRun, '3kwr2', [{ key: 'hr', value: 152 }], PRIV)
  const hrJoined = P.joinPart(hrEntry, hrPart, privHrRun)
  eq(hrJoined.value.fields.map((x) => x.key), ['distance', 'moving', 'hr'], 'a private value is merged as before')
  ok(!('route' in hrJoined.value), 'its route still isn’t')
  eq(P.routeOf(hrJoined), PRIV, 'routeOf')
  eq(P.publicValueOf(hrJoined), hrEntry.value, 'publicValueOf')

  const pubEntry = entryRow(pubRun, '3kwr3', runFields(3), { route: PUB })
  eq(P.routeOf(pubEntry), PUB, 'a public route is the entry’s own')
  ok(!P.routeIsPrivate(pubEntry), 'and not the private one')
  ok(P.publicValueOf(pubEntry) === pubEntry.value, 'a row with no part: its value as it is')
  eq(P.routeOf(entryRow(offRun, '3kwr4', runFields(4))), null, 'no route: null')
  eq(P.routeOf({ value: { route: { polyline: 'x' } } }), null, 'a malformed route: null')
  eq(P.routeOf(null), null, 'no row')

  const plain = entryRow(strength, '3ks', [])
  const ebt = { [privRun.uri]: [entry], [pubRun.uri]: [pubEntry], [strength.uri]: [plain] }
  const trackers = [privRun, pubRun, strength]
  const out = P.joinEntryParts(ebt, [part], { did: ME, trackers })
  eq(out[privRun.uri][0], joined, 'joinEntryParts joins a route-only part')
  ok(out[pubRun.uri] === ebt[pubRun.uri] && out[strength.uri] === ebt[strength.uri], 'lists no part touches: the same objects')
  eq(P.joinEntryParts(out, [part], { did: ME, trackers }), out, 'joining again: the same rows')
  eq(P.joinEntryParts(out, [], { did: ME, trackers })[privRun.uri][0], entry, 'a part no longer held: back to the public row')
  ok(Object.values(out).flat().every((r) => !holds(P.publicValueOf(r), PRIV)), 'no public value holds the private route')
  const spaced = { [spaceRun.uri]: [entryRow(spaceRun, rkey, runFields(1))] }
  ok(P.joinEntryParts(spaced, [routePartRow(privRun, rkey, [], PRIV)], { did: ME, trackers: [spaceRun] }) === spaced, 'a tracker in a space never joins')
})

group('an edit never moves a route', () => {
  const entry = entryRow(privRun, '3kwr1', publicRunFields(1))
  const part = routePartRow(privRun, '3kwr1', [], PRIV)
  const joined = P.joinPart(entry, part, privRun)
  const edited = publicRunFields(2)
  eq(P.resplitRow(privRun, edited, joined, { writable: true }), { entryFields: edited, partFields: [], part: 'keep' }, 'a route-only part is kept, never deleted')
  eq(P.resplitRow(privRun, edited, joined, { writable: false }), { entryFields: edited, partFields: [], part: 'keep' }, 'nor where it can’t be written')
  eq(P.resplitRow(privRun, undefined, joined, { writable: true }).part, 'keep', 'a note edit keeps it')
  for (const t of [pubRun, offRun]) eq(P.resplitRow(t, edited, joined, { writable: true }).part, 'keep', `routes ${P.routeVisibility(t) || 'off'} since: the route stays in the part`)

  // A private value and a private route; the column made public since.
  const hrEntry = entryRow(privHrRun, '3kwr2', publicRunFields(2))
  const hrPart = routePartRow(privHrRun, '3kwr2', [{ key: 'hr', value: 152 }], PRIV)
  const hrJoined = P.joinPart(hrEntry, hrPart, privHrRun)
  const madePublic = workout('private', { uri: privHrRun.uri })
  const re = P.resplitRow(madePublic, runFields(2), hrJoined, { writable: true })
  eq(re, { entryFields: runFields(2), partFields: [], part: 'put' }, 'the value moves public; the part is put with fields [] (it holds a route)')
  const put = P.partFor({ rkey: '3kwr2', value: P.publicValueOf(hrJoined) }, re.partFields, { did: ME, trackerUri: privHrRun.uri, prior: hrPart.value, now: LATER })
  eq([put.fields, put.route], [[], PRIV], 'and partFor keeps its route')
  eq(P.resplitRow(privHrRun, runFields(3), hrJoined, { writable: true }).part, 'put', 'still private: put with its value')
  const p83 = P.joinPart(hrEntry, partRow(privHrRun, '3kwr2', [{ key: 'hr', value: 152 }]), privHrRun)
  eq(P.resplitRow(madePublic, runFields(2), p83, { writable: true }).part, 'delete', 'a part with no route whose last value goes public: deleted, as before')

  // The entry re-put starts from publicValueOf.
  const rePut = { ...P.publicValueOf(joined), fields: edited }
  ok(!('route' in rePut) && !holds(rePut, PRIV), 'the entry re-put never holds the private route')
  ok(!P.refusesEntryRoute(privRun, rePut), 'and the backstop has nothing to refuse')
  const old = entryRow(privRun, '3kwr5', runFields(5), { route: PUB })
  const oldPut = { ...P.publicValueOf(old), fields: runFields(6) }
  eq(oldPut.route, PUB, 'an old public route stays where it was (routes private since)')
  ok(!P.refusesEntryRoute(privRun, oldPut, { prior: old.value.route }), 'the backstop lets it pass with its prior')
  ok(P.refusesEntryRoute(privRun, oldPut), 'never without it')
})

group('broadcast surfaces and someone else read a route only while routes are public', () => {
  const pubEntry = entryRow(pubRun, '3kwr3', runFields(3), { route: PUB })
  ok(P.broadcastValue(pubRun, pubEntry) === pubEntry.value, 'public routes: the entry as it is')
  eq(P.broadcastRoute(pubRun, pubEntry), PUB, 'broadcastRoute: the public route')
  for (const [t, why] of [[privRun, 'private since'], [offRun, 'off since'], [unknownRun, 'a setting the app doesn’t know'], [spaceRun, 'in a space'], [routedRide, 'not a workout'], [null, 'no tracker']]) {
    const v = P.broadcastValue(t, pubEntry)
    ok(!('route' in v) && !holds(v, PUB), `${why}: an old public route stays off the broadcast surfaces`)
    eq(P.broadcastRoute(t, pubEntry), null, `${why}: broadcastRoute null`)
  }
  eq(P.broadcastValue(privRun, pubEntry), withoutRoute(pubEntry.value), 'the rest of the record as it was')
  eq(pubEntry.value.route, PUB, 'the row itself untouched')
  const untrimmed = entryRow(pubRun, '3kwr6', runFields(6), { route: PRIV })
  ok(!('route' in P.broadcastValue(pubRun, untrimmed)), 'a route that isn’t trimmed never broadcasts, whatever the setting')
  eq(P.broadcastRoute(pubRun, untrimmed), null, 'nor through broadcastRoute')

  const joined = P.joinPart(entryRow(privRun, '3kwr1', publicRunFields(1)), routePartRow(privRun, '3kwr1', [], PRIV), privRun)
  for (const t of [privRun, pubRun]) {
    ok(!holds(P.broadcastValue(t, joined), PRIV), 'the owner’s joined row: nothing of its part on a broadcast surface')
    eq(P.broadcastRoute(t, joined), null, 'broadcastRoute never reads the part')
  }
  // A part whose line happens to be trimmed, its tracker’s routes public since: still the part’s, never broadcast.
  const trimmedPart = P.joinPart(entryRow(pubRun, '3kwr8', publicRunFields(8)), routePartRow(pubRun, '3kwr8', [], PUB), pubRun)
  eq(P.routeOf(trimmedPart), PUB, 'the owner reads the part’s line')
  eq([P.broadcastRoute(pubRun, trimmedPart), P.viewerRoute(pubRun, trimmedPart)], [null, null], 'a broadcast surface and someone else never do, even trimmed and public now')
  ok(!holds(P.broadcastValue(pubRun, trimmedPart), PUB) && !holds(P.viewerRows(pubRun, [trimmedPart]), PUB), 'nor any value they read')

  const rows = [pubEntry]
  ok(P.broadcastRows(pubRun, rows) === rows, 'broadcastRows, public routes: the same list')
  ok(!('route' in P.broadcastRows(privRun, rows)[0].value), 'broadcastRows, private since: no route')
  const bj = P.broadcastRows(privRun, [joined])[0]
  ok(!('part' in bj) && !holds(bj, PRIV), 'broadcastRows of a joined row: no part, no private route')

  const both = entryRow(pubHrRun, '3kwr7', runFields(7), { route: PUB })
  const bv = P.broadcastValue(pubHrRun, both)
  eq([bv.fields.map((x) => x.key), bv.route], [['distance', 'moving'], PUB], 'a private column drops, the public route stays')
  ok(P.broadcastFields(pubRun, pubEntry.value.fields) === pubEntry.value.fields, 'broadcastFields is about columns alone')

  ok(P.viewerRows(pubRun, rows) === rows, 'someone else, public routes: the same list')
  eq(P.viewerRows(privRun, rows)[0].value, withoutRoute(pubEntry.value), 'someone else, private since: no route')
  ok(P.viewerRows(privRun, rows, { owner: true }) === rows, 'the owner reads every row as it is')
  const vb = P.viewerRows(pubHrRun, [both])[0].value
  eq([vb.fields.map((x) => x.key), vb.route], [['distance', 'moving'], PUB], 'someone else: no private value, the public route')
  const vj = P.viewerRows(privRun, [joined])[0]
  ok(!('part' in vj) && !holds(vj, PRIV), 'someone else never reads a part’s route')
  const hrEntry = entryRow(privHrRun, '3kwr2', publicRunFields(2))
  const hrJoined = P.joinPart(hrEntry, routePartRow(privHrRun, '3kwr2', [{ key: 'hr', value: 152 }], PRIV), privHrRun)
  eq(P.viewerRows(workout('private', { uri: privHrRun.uri }), [hrJoined])[0].value, hrEntry.value, 'a joined row, its column public since: someone else reads only the stored public record')
  eq(P.viewerRoute(privRun, joined, { owner: true }), PRIV, 'the owner’s page draws the private route')
  eq(P.viewerRoute(privRun, joined), null, 'nobody else ever does')
  eq([P.viewerRoute(pubRun, pubEntry), P.viewerRoute(privRun, pubEntry), P.viewerRoute(privRun, pubEntry, { owner: true })], [PUB, null, PUB], 'a public route: everyone while public, the owner always')
})

group('the backstop: a public entry never gains a route it may not carry', () => {
  const rec = (route) => entryRecord(pubRun, 'x', runFields(1), route === undefined ? {} : { route })
  ok(!P.refusesEntryRoute(pubRun, rec(PUB)), 'a trimmed route on a public-routes workout passes')
  ok(!P.refusesEntryRoute(privRun, rec()), 'no route: nothing to refuse')
  ok(!P.refusesEntryRoute(strength, entryRecord(strength, 'x', [])), 'a plain form’s entry')
  ok(!P.refusesEntryRoute(privRun, null), 'no record')
  for (const [t, why] of [[privRun, 'private routes'], [offRun, 'routes off'], [unknownRun, 'a setting the app doesn’t know'], [routedRide, 'not a workout'], [spaceRun, 'in a space'], [null, 'the tracker unknown']]) {
    ok(P.refusesEntryRoute(t, rec(PUB)), `refused: ${why}`)
  }
  for (const [route, why] of [[PRIV, 'not trimmed'], [{ ...PUB, trimmed: 100 }, 'cut less than 500 m'], [{ ...PUB, points: [] }, 'a full track’s keys'], [{ polyline: 'x', trimmed: 500 }, 'malformed'], [null, 'null']]) {
    ok(P.refusesEntryRoute(pubRun, rec(route)), `refused: ${why}`)
  }
  ok(!P.refusesEntryRoute(privRun, rec(PUB), { prior: { ...PUB } }), 'the route its stored entry already carried passes (kept where it was)')
  ok(P.refusesEntryRoute(privRun, rec(PUB), { prior: { polyline: PRIV.polyline, trimmed: 500 } }), 'a different one doesn’t')
  ok(P.refusesEntryRoute(privRun, rec(PRIV), { prior: PUB }), 'a private route never replaces a public one')
})

group('the owner’s private routes: read, waiting or unavailable here', () => {
  const entry = entryRow(privRun, '3kwr1', publicRunFields(1))
  const joined = P.joinPart(entry, routePartRow(privRun, '3kwr1', [], PRIV), privRun)
  eq(P.routeHold(privRun, [entry]), 'loading', 'not read yet: wait')
  eq(P.routeHold(privRun, null), 'loading', 'no entries yet: wait')
  eq(P.routeHold(privRun, [entry], { read: true }), null, 'read whole this session')
  eq(P.routeHold(privRun, [entry, joined]), null, 'a row already carries its part')
  eq(P.routeHold(privRun, [entry], { reachable: false }), 'unavailable', 'spaces don’t work here: unavailable')
  for (const t of [pubRun, offRun, spaceRun, strength, ride, null]) eq(P.routeHold(t, [entry], { reachable: false }), null, `nothing to wait for (${t?.uri || 'no tracker'})`)
  eq(P.privatePartsHold(privRun, [entry], { reachable: false }), null, 'privatePartsHold stays the columns’: a metric tile never waits on a route')
  eq(P.privatePartsHold(privHrRun, [entry]), 'loading', 'a private column still waits')
})

group('rule 1: a workout with routes off, and a public route, come back untouched', () => {
  const f = runFields(1)
  const off = entryRow(offRun, '3kwo', f)
  const pubEntry = entryRow(pubRun, '3kwp', f, { route: PUB })
  for (const [t, row] of [[offRun, off], [pubRun, pubEntry]]) {
    const ebt = { [t.uri]: [row] }
    const what = P.routeVisibility(t) || 'off'
    ok(P.splitRow(t, f).entryFields === f, `splitRow (${what})`)
    ok(P.joinEntryParts(ebt, [], { did: ME, trackers: [t] }) === ebt, `joinEntryParts (${what})`)
    ok(P.broadcastRows(t, ebt[t.uri]) === ebt[t.uri], `broadcastRows (${what})`)
    ok(P.viewerRows(t, ebt[t.uri]) === ebt[t.uri], `viewerRows (${what})`)
    ok(P.publicValueOf(row) === row.value && P.publicRow(row) === row, `publicValueOf and publicRow (${what})`)
    const re = P.resplitRow(t, f, row, { writable: true })
    ok(re.entryFields === f && re.part === 'none', `resplitRow (${what})`)
    ok(!P.refusesEntryRoute(t, row.value, { prior: row.value.route ?? null }), `the backstop (${what})`)
  }
})

// ---- rule 1 -------------------------------------------------------------------------------------------------------------

group('rule 1: a tracker with no column visibility comes back untouched', () => {
  const fields = [{ key: 'exercise', text: 'Squat' }, { key: 'reps', value: 5 }, { key: 'weight', value: 1000000 }]
  const row = entryRow(strength, '3ks', fields)
  const ebt = { [strength.uri]: [row] }
  const split = P.splitRow(strength, fields)
  ok(split.entryFields === fields && split.partFields.length === 0, 'splitRow')
  ok(P.joinEntryParts(ebt, [], { did: ME, trackers: [strength] }) === ebt, 'joinEntryParts')
  const re = P.resplitRow(strength, fields, row, { writable: true })
  ok(re.entryFields === fields && re.part === 'none', 'resplitRow, writable')
  ok(P.resplitRow(strength, fields, row, { writable: false }).entryFields === fields, 'resplitRow, not writable')
  ok(P.broadcastRows(strength, ebt[strength.uri]) === ebt[strength.uri], 'broadcastRows')
  ok(P.viewerRows(strength, ebt[strength.uri]) === ebt[strength.uri], 'viewerRows')
  ok(P.publicValueOf(row) === row.value, 'publicValueOf')
  ok(P.cleanFieldPrivacy('dataset', strength.value) === strength.value, 'cleanFieldPrivacy')
  ok(P.stripForTemplate(strength.value.fields) === strength.value.fields, 'stripForTemplate')
  eq(P.visibilityChoicesFor(strength, { spacesWork: false }).map((x) => x.id), ['public', 'unlisted'], 'the control is offered on a public form (added on purpose)')
  eq(Object.keys(P.privateInputLocks(strength)), [], 'no locks')
  ok(!P.hasFieldVisibility(strength), 'nothing of its own')
})

group('pure (architecture rule 10)', () => {
  const src = readFileSync(`${root}src/utils/fieldPrivacy.js`, 'utf8')
  const imports = [...src.matchAll(/^import .* from '([^']+)'/gm)].map((m) => m[1])
  ok(imports.every((p) => !/\/(state|hooks|ui|app|screens)\//.test(p) && !/^react/.test(p)), `imports only utils, constants and the collection names: ${imports.join(', ')}`)
  ok(!/Date\.now\(\)|Math\.random\(\)|localStorage|fetch\(/.test(src), 'no clock reads, randomness, storage or network')
  ok(!/\.split\('\/'\)/.test(src), 'never splits a URI by hand (utils/spaceUri.js parses)')
})

console.log(`\n${checks - failures} passed, ${failures} failed`)
process.exit(failures ? 1 : 0)
