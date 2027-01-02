#!/usr/bin/env node
/**
 * check-areas — the areas model's test bench (src/utils/areas.js and
 * src/constants/areaTemplates.js; D-27, P8.4): which folders are areas (a
 * group's descriptor never is), an area's page, the private part (its
 * shape, where it lives, which folder it names), the join (the part's order
 * wins, gone trackers dropped, the folder's other public members appended,
 * no part = the folder's order, a challenge never dropped), what Add
 * offers, the split of an edit into the folder's members and the part's (a
 * space URI never in the folder), the gate on writing a part, the readings
 * and lock lines, the templates (every persona, named for what it holds;
 * the checklist matching a tracker you already have), and first run's
 * areas and its line.
 *
 *   node scripts/check-areas.mjs     → exits 0, prints a line per group
 */
import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import * as A from '../src/utils/areas.js'
import { AREA_TEMPLATES, getAreaTemplate } from '../src/constants/areaTemplates.js'
import { PERSONAS, ESSENTIALS, PRESETS, getPreset } from '../src/constants/onboardingPresets.js'
import { IDEAS, ideaGroups, ideaIndex, customIdea } from '../src/utils/firstRunIdeas.js'
import { presetFields } from '../src/utils/trackerDraft.js'
import { SPACE_TYPES, SPACE_COLLECTIONS, PERSONAL_SKEY, spaceAcceptsCollection } from '../src/constants/spaces.js'
import { TRACKER_COLLECTIONS as C } from '../src/services/trackerService.js'
import { buildSpaceUri, buildSpaceRecordUri, isSpaceUri } from '../src/utils/spaceUri.js'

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
const THEIR_PERSONAL = buildSpaceUri(THEM, SPACE_TYPES.personal, PERSONAL_SKEY)
const GROUP = buildSpaceUri(ME, SPACE_TYPES.group, '3kgroup')
const NOW = new Date('2026-11-03T09:30:00Z')
const LATER = new Date('2026-11-04T18:00:00Z')

const pub = (coll, rkey, did = ME) => `at://${did}/${coll}/${rkey}`
const tracker = (substrate, rkey, name, extra = {}) => ({ uri: pub(C[substrate], rkey), rkey, substrate, space: null, value: { name, ...extra } })
const spaced = (space, substrate, rkey, name, extra = {}) => ({ uri: buildSpaceRecordUri(space, ME, C[substrate], rkey), rkey, substrate, space, value: { name, ...extra } })

const run = tracker('number', '3krun', 'Run', { description: 'Morning miles' })
const water = tracker('number', '3kwater', 'Water')
const plan = tracker('project', '3kplan', 'Race plan')
const old = tracker('number', '3kold', 'Old shoes', { archivedAt: '2026-10-01T00:00:00Z' })
const gone = pub(C.number, '3kgone')
const pulse = spaced(PERSONAL, 'number', '3kpulse', 'Resting pulse')
const vo2 = spaced(PERSONAL, 'number', '3kvo2', 'VO2 max')
const crew = spaced(GROUP, 'number', '3kcrew', 'Crew km')
const TRACKERS = [run, water, plan, old, pulse, vo2, crew]
const CH = pub(C.challenge, '3kch')
const JOINED = pub(C.challenge, '3kx', THEM)
const GROUP_CH = buildSpaceRecordUri(GROUP, ME, C.challenge, '3kgch')
const CHALLENGES = [{ uri: CH, value: { name: 'Easy rides' } }]

const FOLDER_URI = pub(C.folder, '3kfold')
const folder = (members, extra = {}) => ({ uri: FOLDER_URI, rkey: '3kfold', cid: null, value: { $type: C.folder, name: 'Running', visibility: 'unlisted', members, createdAt: NOW.toISOString(), ...extra } })
const partRow = (members, { folderUri = FOLDER_URI, rkey = '3kfold', space = PERSONAL, did = ME } = {}) => ({
  uri: buildSpaceRecordUri(space, did, C.folderPart, rkey),
  cid: null,
  rkey,
  space,
  value: { $type: C.folderPart, folder: folderUri, members, createdAt: NOW.toISOString(), updatedAt: NOW.toISOString() },
})
const descriptor = { uri: buildSpaceRecordUri(GROUP, ME, C.folder, '3kdesc'), rkey: '3kdesc', space: GROUP, value: { name: 'Crew', members: [] } }

// ---- the collection and the declarations -------------------------------------------------

group('the part collection: personal only, in the declarations', () => {
  eq(C.folderPart, 'app.ethogram.folderPart', 'TRACKER_COLLECTIONS.folderPart')
  ok(spaceAcceptsCollection(SPACE_TYPES.personal, C.folderPart), 'the personal space takes area parts')
  ok(!spaceAcceptsCollection(SPACE_TYPES.group, C.folderPart), 'a group space never does')
  const lex = (n) => JSON.parse(readFileSync(`${root}lexicons/app.ethogram.${n}.json`, 'utf8'))
  eq(lex('personal').defs.main.collections, SPACE_COLLECTIONS[SPACE_TYPES.personal], 'the personal declaration and SPACE_COLLECTIONS agree, in order')
  eq(lex('group').defs.main.collections, SPACE_COLLECTIONS[SPACE_TYPES.group], 'the group declaration and SPACE_COLLECTIONS agree, in order')
  const part = lex('folderPart').defs.main
  eq(part.record.required, ['folder', 'members', 'createdAt'], 'the part requires folder, members, createdAt')
  eq(part.record.properties.members.maxLength, lex('folder').defs.main.record.properties.members.maxLength, 'members holds as many as a folder')
  ok(!Object.keys(lex('folder').defs.main.record.properties).some((k) => /part/i.test(k)), 'the folder has no field that names a part')
})

// ---- which folders are areas ----------------------------------------------------------------

group('areas: public folders only, never a descriptor', () => {
  const f = folder([run.uri])
  ok(A.isAreaFolder(f), 'a public folder is an area')
  ok(A.isAreaFolder(f, { did: ME }), "and the owner's")
  ok(!A.isAreaFolder(f, { did: THEM }), "someone else's folder is not your area")
  ok(!A.isAreaFolder(descriptor), "a group's descriptor is never an area")
  ok(!A.isAreaFolder({ ...f, space: GROUP }), 'a folder marked as in a space is not')
  ok(!A.isAreaFolder({ uri: buildSpaceRecordUri(PERSONAL, ME, C.folder, '3kp'), value: { name: 'P', members: [] } }), 'nor a folder in the personal space')
  ok(!A.isAreaFolder({ uri: run.uri, value: { name: 'Run' } }), 'nor a record of another collection')
  ok(!A.isAreaFolder(null) && !A.isAreaFolder({}), 'nor nothing')
  eq(A.areaFolders([f, descriptor, { uri: pub(C.folder, '3kt', THEM), value: {} }], { did: ME }).map((x) => x.uri), [FOLDER_URI], 'areaFolders keeps your public folders')
  eq(A.areaPath(f), `/profile/${ME}/${C.folder}/3kfold`, "an area's page is its permalink")
  eq(A.areaPath(FOLDER_URI), `/profile/${ME}/${C.folder}/3kfold`, 'from its URI too')
  eq(A.areaPath(descriptor), null, 'a descriptor has no area page')
  eq(A.areaPath(descriptor.uri), null, 'nor a space-form folder URI')
  eq(A.areaPath({ ...f, space: GROUP }), null, 'nor a folder marked as in a space')
  eq(A.areaPath(run.uri), null, 'nor a tracker')
})

// ---- the part ---------------------------------------------------------------------------------

group('the part row: in the owner’s personal space, naming its folder', () => {
  const p = partRow([pulse.uri, run.uri])
  ok(A.isFolderPartRow(p), 'a well-formed part')
  ok(A.isFolderPartRow(p, { did: ME }), "the owner's")
  ok(!A.isFolderPartRow(p, { did: THEM }), "not someone else's")
  ok(!A.isFolderPartRow({ ...p, space: GROUP, uri: buildSpaceRecordUri(GROUP, ME, C.folderPart, '3kfold') }), 'never one in a group space')
  ok(!A.isFolderPartRow(partRow([], { space: THEIR_PERSONAL })), "never one in another account's personal space")
  ok(!A.isFolderPartRow({ ...p, rkey: '3kother', uri: buildSpaceRecordUri(PERSONAL, ME, C.folderPart, '3kother') }), 'its rkey is its folder’s')
  ok(!A.isFolderPartRow({ ...p, uri: pub(C.folderPart, '3kfold'), space: null }), 'never one in the public repo')
  ok(!A.isFolderPartRow({ ...p, uri: buildSpaceRecordUri(PERSONAL, ME, C.entryPart, '3kfold') }), 'never another collection')
  ok(!A.isFolderPartRow(partRow([], { folderUri: descriptor.uri, rkey: '3kdesc' })), 'it names a public folder')
  ok(!A.isFolderPartRow({ ...p, value: { ...p.value, members: 'x' } }), 'members is a list')
  ok(A.isFolderPartRow({ rkey: '3kfold', space: PERSONAL, value: p.value }), 'an optimistic row without its uri')
  const other = partRow([vo2.uri], { folderUri: pub(C.folder, '3kelse'), rkey: '3kelse' })
  eq(A.folderPartOf([other, p], folder([])), p, 'folderPartOf finds the folder’s')
  eq(A.folderPartOf([other], folder([])), null, 'or none')
  eq(A.folderPartOf([p], descriptor), null, 'a descriptor has none')
  eq(A.folderPartUri(PERSONAL, folder([])), buildSpaceRecordUri(PERSONAL, ME, C.folderPart, '3kfold'), "the part's own URI")
  eq(A.folderPartUri(GROUP, folder([])), null, 'never in a group space')
  eq(A.folderPartUri(THEIR_PERSONAL, folder([])), null, "never in someone else's personal space")
  eq(A.folderPartUri(PERSONAL, descriptor), null, 'never for a descriptor')
})

// ---- the join -----------------------------------------------------------------------------------

group('the join: the part’s order wins', () => {
  const f = folder([run.uri, water.uri, CH, plan.uri])
  const p = partRow([pulse.uri, water.uri, run.uri, CH])
  eq(A.joinedOrder(f, p), [pulse.uri, water.uri, run.uri, CH, plan.uri], "the part's order, then the folder's other members in its order")
  eq(A.joinedOrder(f, null), [run.uri, water.uri, CH, plan.uri], "no part: the folder's order")
  eq(A.joinedOrder(f, partRow([pulse.uri, gone], { folderUri: pub(C.folder, '3kelse'), rkey: '3kelse' })), [run.uri, water.uri, CH, plan.uri], "another folder's part is no part")
  // A public member removed where the part couldn't be read stays removed.
  eq(A.joinedOrder(folder([water.uri]), partRow([run.uri, pulse.uri, water.uri])), [pulse.uri, water.uri], 'a public URI in the part counts only while the folder lists it')
  eq(A.joinedOrder(folder([run.uri]), partRow([crew.uri, pulse.uri, GROUP_CH, run.uri])), [pulse.uri, run.uri], 'never a URI in a group space')
  eq(A.joinedOrder(folder([run.uri, run.uri]), partRow([pulse.uri, pulse.uri])), [pulse.uri, run.uri], 'each once')
  eq(A.joinedOrder(folder([run.uri, buildSpaceRecordUri(THEIR_PERSONAL, THEM, C.number, '3kz')]), null), [run.uri], "never someone else's personal space")
})

group('the join: members drawn and set aside', () => {
  const f = folder([run.uri, gone, JOINED, old.uri, CH, plan.uri, water.uri])
  const p = partRow([vo2.uri, run.uri, pulse.uri, gone, JOINED])
  const m = A.areaMembers(f, p, { trackers: TRACKERS, challenges: CHALLENGES, privateRead: true })
  eq(
    m.members.map((x) => [x.uri, x.kind, x.private]),
    [
      [vo2.uri, 'tracker', true],
      [run.uri, 'tracker', false],
      [pulse.uri, 'tracker', true],
      [JOINED, 'challenge', false],
      [old.uri, 'tracker', false],
      [CH, 'challenge', false],
      [plan.uri, 'project', false],
      [water.uri, 'tracker', false],
    ],
    'in the order: an archived tracker kept, a project, both challenges',
  )
  eq(m.missing, [gone], 'a gone tracker is missing')
  eq(m.order, m.members.map((x) => x.uri), 'and dropped from the order an edit saves')
  eq(m.members.find((x) => x.uri === CH).record, CHALLENGES[0], 'a known challenge carries its record')
  eq(m.members.find((x) => x.uri === JOINED).record, null, 'one joined (read on its own) carries none, and is never dropped')
  eq(m.members.find((x) => x.uri === run.uri).record, run, 'a tracker carries its record')
  ok(m.hasPart && !m.partUnavailable && !m.unavailable.length, 'joined, nothing set aside')

  const gonePrivate = A.areaMembers(folder([run.uri]), partRow([buildSpaceRecordUri(PERSONAL, ME, C.number, '3kdel'), run.uri]), { trackers: TRACKERS, privateRead: true })
  eq(gonePrivate.missing, [buildSpaceRecordUri(PERSONAL, ME, C.number, '3kdel')], 'a private tracker gone once the space is read is missing')

  // Spaces don't work here (or aren't read yet): the part held from before still lists them.
  const blind = A.areaMembers(folder([run.uri]), partRow([pulse.uri, run.uri, vo2.uri]), { trackers: [run], challenges: [] })
  eq(blind.members.map((x) => x.uri), [run.uri], 'only the public member is drawn')
  eq(blind.unavailable, [pulse.uri, vo2.uri], 'the private ones are set aside, not gone')
  eq(blind.order, [pulse.uri, run.uri, vo2.uri], 'and kept in their slots')
  ok(blind.partUnavailable && !blind.missing.length, 'partUnavailable, nothing missing (rule 9)')
  const held = A.areaMembers(folder([run.uri]), partRow([pulse.uri, run.uri]), { trackers: [run, pulse] })
  eq(held.members.map((x) => [x.uri, x.private]), [[pulse.uri, true], [run.uri, false]], 'a private tracker the store holds is drawn, read or not')

  const plain = A.areaMembers(folder([water.uri, run.uri]), null, { trackers: TRACKERS })
  eq(plain.members.map((x) => x.uri), [water.uri, run.uri], "no part: the folder's order")
  ok(!plain.hasPart && !plain.partUnavailable, 'no part')
  eq(A.areaMembers(folder([]), null, { trackers: TRACKERS }).members, [], 'an empty area')
})

group('which areas hold a tracker', () => {
  const a = folder([run.uri])
  const b = { ...folder([water.uri]), uri: pub(C.folder, '3kb'), rkey: '3kb' }
  const parts = [partRow([pulse.uri, run.uri])]
  eq(A.areasWith(run.uri, [a, b, descriptor], parts).map((f) => f.uri), [a.uri], 'a public tracker through its folder')
  eq(A.areasWith(pulse.uri, [a, b], parts).map((f) => f.uri), [a.uri], 'a private one through the part')
  eq(A.areasWith(pulse.uri, [a, b], []).map((f) => f.uri), [], 'not without it')
  eq(A.areasWith(crew.uri, [a, b, descriptor], parts), [], 'never a descriptor')
})

// ---- adding ---------------------------------------------------------------------------------------

group('what Add offers', () => {
  ok(A.canJoinArea(run) && A.canJoinArea(run, { partSpace: PERSONAL }), 'a public tracker may join')
  ok(!A.canJoinArea(pulse), 'a private one may not where its part can’t be written')
  ok(A.canJoinArea(pulse, { partSpace: PERSONAL }), 'and may where it can')
  ok(!A.canJoinArea(crew, { partSpace: PERSONAL }) && !A.canJoinArea(crew, { partSpace: GROUP }), "a group space's tracker never may")
  const opts = { trackers: TRACKERS, challenges: [...CHALLENGES, { uri: GROUP_CH, value: { name: 'Crew ride' } }, { uri: JOINED, value: { name: 'Hill month' } }] }
  eq(A.areaCandidates([water.uri], opts).map((x) => x.uri), [run.uri, plan.uri, CH, JOINED], 'live public trackers, then public challenges, not already in it')
  eq(A.areaCandidates([water.uri], { ...opts, partSpace: PERSONAL }).map((x) => x.uri), [run.uri, plan.uri, pulse.uri, vo2.uri, CH, JOINED], 'with the part writable, the private ones too')
  eq(A.areaCandidates([water.uri], { ...opts, partSpace: GROUP }).map((x) => x.uri), [run.uri, plan.uri, CH, JOINED], 'a group space is never a part space')
  eq(A.areaCandidates([], { ...opts, query: 'miles' }).map((x) => x.uri), [run.uri], "search reads the name and description, as Trackers' does")
  eq(A.areaCandidates([], { ...opts, query: 'rides' }).map((x) => x.uri), [CH], 'challenges too')
  eq(A.areaCandidates([], { ...opts, partSpace: PERSONAL, query: 'pulse' }).map((x) => [x.kind, x.private]), [['tracker', true]], 'a candidate says it is private')
  ok(!A.areaCandidates([], { ...opts, partSpace: PERSONAL }).some((x) => x.uri === old.uri), 'never an archived tracker')
})

// ---- writing ----------------------------------------------------------------------------------------

group('the split: a space URI never in the folder', () => {
  const order = [pulse.uri, run.uri, CH, vo2.uri, water.uri]
  const s = A.splitMembers(order, { partSpace: PERSONAL })
  eq(s.folderMembers, [run.uri, CH, water.uri], "the folder gets the public members, in order")
  eq(s.partMembers, order, 'the part the whole order')
  eq(s.part, 'put', 'and is written')
  const none = A.splitMembers([run.uri, CH], { partSpace: PERSONAL })
  eq([none.partMembers, none.part], [null, 'delete'], 'no private member: no part (delete the one held)')
  const blind = A.splitMembers(order, {})
  eq([blind.folderMembers, blind.partMembers, blind.part], [[run.uri, CH, water.uri], null, 'keep'], 'no part space: the folder only, the part left as it is')
  eq(blind.dropped, [pulse.uri, vo2.uri], 'the private ones are not the folder’s')
  const grouped = A.splitMembers([crew.uri, run.uri, GROUP_CH], { partSpace: PERSONAL })
  eq([grouped.folderMembers, grouped.partMembers, grouped.part, grouped.dropped], [[run.uri], null, 'delete', [crew.uri, GROUP_CH]], "a group space's records go in neither")
  eq(A.splitMembers(order, { partSpace: GROUP }).part, 'keep', 'a group space is taken as no part space')
  eq(A.splitMembers([run.uri, run.uri, null, '', pulse.uri], { partSpace: PERSONAL }).partMembers, [run.uri, pulse.uri], 'each once, nothing empty')
  // Every mix: the folder never names a space, the part never another space.
  const pool = [run.uri, pulse.uri, crew.uri, CH, GROUP_CH, water.uri, vo2.uri]
  for (let mask = 0; mask < 1 << pool.length; mask++) {
    const list = pool.filter((_, i) => mask & (1 << i))
    for (const partSpace of [null, PERSONAL, GROUP]) {
      const x = A.splitMembers(list, { partSpace })
      if (x.folderMembers.some(isSpaceUri)) ok(false, `the folder names a space for ${list.join(',')}`)
      if ((x.partMembers || []).some((u) => isSpaceUri(u) && !u.startsWith(PERSONAL))) ok(false, `the part names another space for ${list.join(',')}`)
      if ((x.partMembers === null) !== !list.some((u) => u.startsWith(PERSONAL) && partSpace === PERSONAL)) ok(false, `partMembers null iff none private for ${list.join(',')}`)
    }
  }
  ok(true, 'every mix')
})

group('the gate on writing a part', () => {
  eq(A.areaPartGate({ partSpace: PERSONAL, held: true }), 'ready', 'a part held for the area')
  eq(A.areaPartGate({ partSpace: PERSONAL, read: true }), 'ready', 'or the parts read whole this session')
  eq(A.areaPartGate({ partSpace: PERSONAL }), 'loading', "neither: a part written from what's known could clobber another device's")
  eq(A.areaPartGate({ held: true, read: true }), 'unavailable', 'no part space')
  eq(A.areaPartGate({ partSpace: GROUP, read: true }), 'unavailable', 'a group space is none')
})

group('the part record', () => {
  const f = folder([run.uri])
  const rec = A.folderPartFor(f, [pulse.uri, run.uri, crew.uri, CH, pulse.uri], { now: NOW })
  eq(rec, { $type: C.folderPart, folder: FOLDER_URI, members: [pulse.uri, run.uri, CH], createdAt: NOW.toISOString(), updatedAt: NOW.toISOString() }, 'its shape and key order; never another space; each once')
  const edit = A.folderPartFor(f, [run.uri, pulse.uri], { now: LATER, prior: rec })
  eq([edit.createdAt, edit.updatedAt], [NOW.toISOString(), LATER.toISOString()], 'an edit keeps createdAt and stamps updatedAt')
  eq(A.folderPartFor(f, [run.uri, CH], { now: NOW }), null, 'no private member: no part')
  eq(A.folderPartFor(descriptor, [pulse.uri], { now: NOW }), null, 'never for a descriptor')
  eq(A.folderPartFor(f, [buildSpaceRecordUri(THEIR_PERSONAL, THEM, C.number, '3kz')], { now: NOW }), null, "never naming someone else's space")
  eq(A.folderPartFor(f, [pulse.uri], { now: NOW.toISOString() }).updatedAt, NOW.toISOString(), 'now as a string')
  const a = folder([])
  const b = { ...folder([]), uri: pub(C.folder, '3kb'), rkey: '3kb' }
  const parts = [partRow([pulse.uri]), partRow([vo2.uri], { folderUri: b.uri, rkey: '3kb' }), partRow([vo2.uri], { folderUri: pub(C.folder, '3kgonef'), rkey: '3kgonef' })]
  eq(A.partsOfGoneFolders(parts, [a, b], { did: ME }).map((p) => p.rkey), ['3kgonef'], "the sweep finds the part whose folder is gone")
  eq(A.partsOfGoneFolders([{ rkey: 'x', value: { folder: 'junk', members: [] } }], [a]), [], 'never a malformed one')
})

// ---- words ---------------------------------------------------------------------------------------------

group('readings and lines', () => {
  const m = (kinds) => ({ members: kinds.map((kind, i) => ({ uri: `u${i}`, kind })) })
  eq(A.areaReading(m(['tracker', 'tracker', 'project', 'tracker', 'tracker', 'challenge'])), '5 trackers and 1 challenge', 'a project is a tracker')
  eq(A.areaReading(m(['tracker'])), '1 tracker', 'one')
  eq(A.areaReading(m(['challenge', 'challenge'])), '2 challenges', 'challenges only')
  eq(A.areaReading(m([])), 'No trackers yet', 'empty')
  eq(A.areaReading({ members: [], unavailable: ['x'] }), '', 'nothing drawn but private ones set aside: the lock line says it')
  eq(A.privateMembersLine(['Resting pulse']), 'Resting pulse is kept in your private space. The area’s name is in the public record.', 'one')
  eq(A.privateMembersLine(['Resting pulse', 'VO2 max']), 'Resting pulse and VO2 max are kept in your private space. The area’s name is in the public record.', 'two')
  eq(A.privateMembersLine(['A', 'B', 'C', 'D', 'E']), 'A, B, C and 2 more are kept in your private space. The area’s name is in the public record.', 'many')
  eq(A.privateMembersLine(['Resting pulse'], { description: true }), 'Resting pulse is kept in your private space. The area’s name and description are in the public record.', 'with a description')
  eq(A.privateMembersLine([]), '', 'none')
  eq(A.privateUnsavedWords(['Resting pulse'], 'loading'), 'Resting pulse wasn’t saved in the area: it’s kept in your private space, which hasn’t loaded yet.', 'unsaved, loading')
  eq(A.privateUnsavedWords(['A', 'B']), 'A and B weren’t saved in the area: they’re kept in your private space, which isn’t available here.', 'unsaved, unavailable')
  eq(A.AREA_WORDS.one, 'Area', 'Area')
  eq(A.AREA_WORDS.many, 'Areas', 'Areas')
  eq(A.AREA_WORDS.an, 'an area', 'an area')
  eq(A.AREA_WORDS.none, 'In no area', 'In no area')
  eq(A.AREA_WORDS.newArea, 'New area', 'New area')
  eq(A.areaPrivateWords(0), '', 'counted private words: none')
  eq(A.areaPrivateWords(1), '1 private tracker isn’t available here.', 'counted: one, unavailable')
  eq(A.areaPrivateWords(2), '2 private trackers aren’t available here.', 'counted: two, unavailable')
  eq(A.areaPrivateWords(1, 'loading'), '1 private tracker hasn’t loaded yet.', 'counted: one, loading')
  eq(A.areaPrivateWords(3, 'loading'), '3 private trackers haven’t loaded yet.', 'counted: three, loading')
  ok(Object.isFrozen(A.AREA_WORDS) && Object.isFrozen(A.AREA_PRIVATE_WORDS), 'frozen')
  const counted = [1, 2].flatMap((n) => [A.areaPrivateWords(n), A.areaPrivateWords(n, 'loading')])
  const all = [...Object.values(A.AREA_WORDS), ...Object.values(A.AREA_PRIVATE_WORDS), ...counted]
  ok(all.every((w) => !/—|!/.test(w)), 'no em dashes, no exclamation marks')
})

// ---- templates ------------------------------------------------------------------------------------------

group('area templates: every persona, named for what it holds', () => {
  // One per group of the ideas catalogue (D-60: 23 of them), in its order.
  const NAMES = {
    athlete: 'Training', health: 'Health', care: 'Personal care', mind: 'Mind', reader: 'Reading', cinephile: 'Film and TV', musiclover: 'Listening', writer: 'Writing',
    artist: 'Art', musician: 'Music', student: 'Study', engineer: 'Work', money: 'Money', home: 'Home', parent: 'Family', gardener: 'Garden',
    farmer: 'Farm', cook: 'Kitchen', taster: 'Tasting', outdoors: 'Outdoors', pets: 'Pets', gamer: 'Games', online: 'Online', less: 'Cutting back',
  }
  const fromPersonas = AREA_TEMPLATES.filter((t) => t.persona)
  eq(fromPersonas.map((t) => t.id), PERSONAS.map((p) => p.id), 'one per persona, in their order')
  eq(Object.fromEntries(fromPersonas.map((t) => [t.id, t.name])), NAMES, 'each named for what it holds')
  for (const t of fromPersonas) {
    eq(t.presetIds, getPreset && PERSONAS.find((p) => p.id === t.id).presetIds, `${t.id}: the persona's presets in its order`)
    eq(t.persona, t.id, `${t.id}: from its persona`)
    ok(t.presetIds.every((id) => PRESETS[id]), `${t.id}: every preset exists`)
    // What its checklist starts ticked (D-60): the group's first few, never
    // the whole list of one that runs to ten, the free limit (D-43).
    eq(t.starter, PERSONAS.find((p) => p.id === t.id).starter, `${t.id}: the group's starter count`)
    ok(Number.isInteger(t.starter) && t.starter >= 2 && t.starter <= 4 && t.starter < t.presetIds.length, `${t.id}: two to four of its ${t.presetIds.length} start ticked (${t.starter})`)
    ok(typeof t.blurb === 'string' && t.blurb && !/&|—/.test(t.blurb), `${t.id}: a plain blurb (${t.blurb})`)
    // Spec §7: a row is never restated, so a blurb never repeats a word of its name.
    const nameWords = t.name.toLowerCase().split(/[^a-z]+/).filter((w) => w.length > 2 && w !== 'and')
    const blurbWords = new Set(t.blurb.toLowerCase().split(/[^a-z]+/))
    ok(!nameWords.some((w) => blurbWords.has(w)), `${t.id}: its blurb doesn't repeat its name (${t.name}: ${t.blurb})`)
    const keys = t.presetIds.map((id) => `${PRESETS[id].substrate}:${PRESETS[id].name.toLowerCase()}`)
    ok(new Set(keys).size === keys.length, `${t.id}: no two presets share a kind and a name`)
  }
  ok(!AREA_TEMPLATES.some((t) => t.id === ESSENTIALS.id), 'Essentials is not a template')
  eq(new Set(AREA_TEMPLATES.map((t) => t.name)).size, AREA_TEMPLATES.length, 'names are unique')
  ok(Object.isFrozen(AREA_TEMPLATES) && AREA_TEMPLATES.every((t) => Object.isFrozen(t) && Object.isFrozen(t.presetIds)), 'frozen')
  eq(getAreaTemplate('reader')?.name, 'Reading', 'getAreaTemplate')
  eq(getAreaTemplate('essentials'), null, 'none for Essentials')
  eq(getAreaTemplate('nope'), null, 'none for an unknown id')
  ok(!/from 'react'|\/state\/|\/hooks\//.test(readFileSync(`${root}src/constants/areaTemplates.js`, 'utf8')), 'no React, no store')
})

group('area templates from no persona (P8.7): Running and Cycling, after the persona ones', () => {
  const extra = AREA_TEMPLATES.filter((t) => !t.persona)
  eq(extra.map((t) => t.id), ['running', 'cycling'], 'Running and Cycling')
  const firstExtra = AREA_TEMPLATES.findIndex((t) => !t.persona)
  ok(firstExtra === PERSONAS.length && AREA_TEMPLATES.slice(firstExtra).every((t) => !t.persona), 'after every persona template, in that order')
  eq(extra.map((t) => t.persona), [null, null], 'from no persona')
  eq(getAreaTemplate('running')?.presetIds, ['workout-run', 'athlete-rhr', 'gen-sleep', 'athlete-race'], 'Running: the Running workout, resting heart rate, sleep and a race plan')
  eq(getAreaTemplate('cycling')?.presetIds, ['workout-ride', 'athlete-rhr', 'gen-sleep', 'cycling-maintenance'], 'Cycling: the Cycling workout, resting heart rate, sleep and bike maintenance')
  ok(!PERSONAS.some((p) => p.id === 'running' || p.id === 'cycling'), 'no persona id is taken')
  for (const t of extra) {
    ok(t.presetIds.every((id) => PRESETS[id]), `${t.id}: every preset exists`)
    ok(typeof t.blurb === 'string' && t.blurb && !/&|—/.test(t.blurb), `${t.id}: a plain blurb (${t.blurb})`)
    const nameWords = t.name.toLowerCase().split(/[^a-z]+/).filter((w) => w.length > 2 && w !== 'and')
    const blurbWords = new Set(t.blurb.toLowerCase().split(/[^a-z]+/))
    ok(!nameWords.some((w) => blurbWords.has(w)), `${t.id}: its blurb doesn't repeat its name (${t.name}: ${t.blurb})`)
    const keys = t.presetIds.map((id) => `${PRESETS[id].substrate}:${PRESETS[id].name.toLowerCase()}`)
    ok(new Set(keys).size === keys.length, `${t.id}: no two presets share a kind and a name`)
    ok(Object.isFrozen(t) && Object.isFrozen(t.presetIds), `${t.id}: frozen`)
  }
  eq([PRESETS['workout-run'].entryMode, PRESETS['workout-run'].sport, PRESETS['workout-ride'].sport], ['workout', 'run', 'ride'], 'each starts from its workout')
  eq([PRESETS['cycling-maintenance'].substrate, PRESETS['cycling-maintenance'].inputMethod, PRESETS['cycling-maintenance'].name], ['list', 'composer', 'Bike maintenance'], 'Bike maintenance is a journal')
  // First run never makes them, whatever is kept: they come from no persona.
  const everything = Object.keys(PRESETS).map((id) => `preset:${id}`)
  ok(!A.firstRunAreas(everything).some((a) => a.templateId === 'running' || a.templateId === 'cycling'), 'first run never makes Running or Cycling')
  eq(A.presetIdOfIdea('idea:running'), 'fit-run', 'its Running chip stands for Fitness’s run, never this template’s workout')
  eq(extra.map((t) => [t.starter, t.presetIds.length]), [[4, 4], [4, 4]], 'each ticks all four of its own')
  // You have Running: a workout named Running joins; a number Run never does.
  const mine = [tracker('dataset', '3krun', 'Running'), tracker('number', '3kr2', 'Run')]
  const rows = A.templateDraft('running', { trackers: mine })
  eq(rows.map((r) => r.presetId), getAreaTemplate('running').presetIds, "the template's order")
  eq(rows[0].existing?.uri, mine[0].uri, 'your Running (a form of that name) joins')
  eq(rows[0].description, 'You have Running: it joins the area.', 'and says so')
  ok(rows.slice(1).every((r) => r.existing === null), 'nothing else matches (a number Run is another tracker)')
  const items = A.templateSeedItems(A.templateDraft('cycling'), { now: NOW })
  eq(items.map((x) => x.id), getAreaTemplate('cycling').presetIds, 'Cycling makes all four')
  // Its heart rate is Off your profile until Public is picked (D-35).
  const heartOff = (f) => ({ ...f, fields: f.fields.map((c) => (c.key === 'hr' ? { ...c, visibility: 'unlisted' } : c)) })
  for (const x of items) {
    const built = presetFields(PRESETS[x.id], { now: NOW })
    eq(x.fields, x.id === 'workout-ride' ? heartOff(built) : built, `${x.id}: the fields New tracker writes`)
  }
  // What has to be said first: the health ones, and the workout's heart rate.
  const draft = A.templateDraft('cycling')
  const asks = (d) => A.templatePicks(d).map((p) => p.name)
  eq(asks(draft), ['Cycling’s heart rate', 'Resting heart rate', 'Sleep'], 'who can see these is asked')
  eq(asks(A.templateDraft('cycling', { starts: 'unlisted' })), ['Resting heart rate', 'Sleep'], 'heart rate only where the workout would be Public')
  eq(asks(draft.map((r) => ({ ...r, checked: r.presetId !== 'gen-sleep' }))), ['Cycling’s heart rate', 'Resting heart rate'], 'never about one left out')
  eq(asks(A.templateDraft('running', { trackers: mine })), ['Resting heart rate', 'Sleep'], 'nor one you already have')
  const answered = draft.map((r) => ({ ...r, visibility: r.asks.tracker ? 'unlisted' : null, heart: r.asks.heart ? 'public' : null }))
  ok(A.templatePicks(answered).every((p) => p.value), 'every answer is read back')
  const made = Object.fromEntries(A.templateSeedItems(answered, { now: NOW }).map((x) => [x.id, x.fields]))
  eq([made['gen-sleep'].visibility, made['athlete-rhr'].visibility, made['workout-ride'].visibility], ['unlisted', 'unlisted', undefined], 'the answers are written; the rest follow the default')
  ok(!made['workout-ride'].fields.some((c) => 'visibility' in c), 'heart rate Public once picked')
  const ride = items[0].fields
  eq([ride.entryMode, ride.sport, ride.inputMethod, ride.metrics.length], ['workout', 'ride', 'form', 4], 'the Cycling workout is a ride, with its metrics')
})

group('a template’s checklist: a tracker you already have joins', () => {
  const mine = [
    tracker('number', '3ke', 'eggs'), // the farm's Eggs, by name, case aside
    tracker('list', '3kh', 'Crop yield'), // a different kind: no match
    tracker('number', '3kc', 'Livestock check', { archivedAt: '2026-10-01T00:00:00Z' }), // archived: no match
    spaced(PERSONAL, 'number', '3kr', 'Rainfall'), // in a space: never matched by name
  ]
  const farm = getAreaTemplate('farmer')
  const rows = A.templateDraft(farm, { trackers: mine })
  eq(rows.map((r) => r.presetId), farm.presetIds, "the template's order")
  eq(farm.presetIds, ['farmer-chores', 'farmer-rain', 'farmer-harvest', 'farmer-eggs', 'farmer-notes', 'farmer-planting'], 'the fixture names the presets (a guard), 0')
  // D-60: the first three (its starter set) start ticked, and the one you
  // already have, which only joins.
  eq(rows.map((r) => r.checked), [true, true, true, true, false, false], 'its starter rows start ticked, and a tracker you have')
  eq(A.templateDraft(farm).map((r) => r.checked), [true, true, true, false, false, false], 'with none of your own: the starter rows alone')
  eq(A.templateDraft('athlete').filter((r) => r.checked).map((r) => r.presetId), ['fit-run', 'athlete-strength', 'athlete-timer', 'gen-steps'], 'Training: four of its ten')
  eq(A.templateDraft({ id: 'x', name: 'X', presetIds: ['farmer-eggs', 'farmer-rain'] }).map((r) => r.checked), [true, true], 'a template that names no starter ticks every row')
  const by = Object.fromEntries(rows.map((r) => [r.presetId, r]))
  eq(by['farmer-eggs'].existing?.uri, mine[0].uri, 'same kind and name, case aside')
  eq(by['farmer-eggs'].description, 'You have eggs: it joins the area.', 'and says so, in your own name for it')
  eq([PRESETS['farmer-harvest'].name, PRESETS['farmer-harvest'].substrate], ['Crop yield', 'number'], 'the fixture names the presets (a guard)')
  eq([PRESETS['farmer-chores'].name, PRESETS['farmer-rain'].name], ['Livestock check', 'Rainfall'], 'the fixture names the presets (a guard), 2')
  eq(by['farmer-harvest'].existing, null, 'a different kind never matches')
  eq(by['farmer-chores'].existing, null, 'an archived tracker never matches')
  eq(by['farmer-rain'].existing, null, 'a tracker in a space never matches')
  ok(rows.filter((r) => !r.existing).every((r) => r.description === null), 'a new one has no line')
  eq(A.templateDraft('farmer', { trackers: mine }).length, rows.length, 'by id too')
  eq(A.templateDraft(null), [], 'no template, no rows')
  eq(A.existingForPreset({ name: '  EGGS ', substrate: 'number' }, mine)?.uri, mine[0].uri, 'spacing aside')
  eq(A.existingForPreset({ name: 'Eggs', substrate: 'time' }, mine), null, 'the kind must match')

  // As it opens it makes the starter rows it doesn't already have.
  eq(A.templateSeedItems(rows, { now: NOW }).map((x) => x.id), ['farmer-chores', 'farmer-rain', 'farmer-harvest'], 'untouched, it makes its starter rows')
  // Everything ticked but the planting project.
  const draft = rows.map((r) => ({ ...r, checked: r.presetId !== 'farmer-planting' }))
  const items = A.templateSeedItems(draft, { now: NOW })
  eq(items.map((x) => x.id), farm.presetIds.filter((id) => id !== 'farmer-eggs' && id !== 'farmer-planting'), 'it makes the checked new ones, in order')
  for (const x of items) eq(x.fields, presetFields(PRESETS[x.id], { now: NOW }), `${x.id}: the fields New tracker and first run write`)
  ok(items.every((x) => x.substrate === PRESETS[x.id].substrate), 'with each one’s kind')
  const created = new Map(items.map((x) => [x.id, pub(C[x.substrate], `3k${x.id}`)]))
  eq(
    A.templateFolderMembers(draft, created),
    farm.presetIds.filter((id) => id !== 'farmer-planting').map((id) => (id === 'farmer-eggs' ? mine[0].uri : created.get(id))),
    "the area's order is the template's, your Eggs in its place",
  )
  eq(A.templateFolderMembers(draft, Object.fromEntries(created)).length, farm.presetIds.length - 1, 'created as an object too')
  eq(A.templateFolderMembers(draft, {}), [mine[0].uri], 'a row with nothing made is left out')
})

// ---- first run ------------------------------------------------------------------------------------------------

group('first run: the presets the chips stand for', () => {
  // Every chip is a catalogue preset under the chip's own name (D-60).
  for (const idea of IDEAS) eq(A.presetIdOfIdea(idea), idea.preset.id, `${idea.id} stands for its preset`)
  eq(IDEAS.map((i) => A.presetIdOfIdea(i.id)), IDEAS.map((i) => i.presetId), 'by its id alone too')
  eq(A.presetIdOfIdea('idea:mood'), 'gen-mood', 'Mood stands for gen-mood')
  eq(A.presetIdOfIdea('idea:running'), 'fit-run', 'Running for Fitness’s run')
  eq(A.presetIdOfIdea('preset:fit-ride'), 'fit-ride', 'a More ideas preset')
  eq(A.presetIdOfIdea('preset:athlete-run'), 'athlete-run', 'and one New tracker alone offers')
  eq(A.presetIdOfIdea('preset:nope'), null, 'an unknown preset')
  eq(A.presetIdOfIdea(customIdea('Knitting')), null, 'a typed idea')
  // More ideas shows a group whole, so a chip's preset is there as the chip
  // itself: one idea, one pick, wherever it is pressed.
  const groups = ideaGroups()
  for (const idea of IDEAS) {
    const found = groups.flatMap((g) => g.ideas.filter((i) => A.presetIdOfIdea(i) === idea.presetId))
    ok(found.length > 0 && found.every((i) => i === idea), `${idea.presetId}: More ideas offers it as the ${idea.label} chip itself`)
  }
  ok(ideaIndex().has('idea:coffee') && A.presetIdOfIdea('idea:coffee') === 'coffee-cups', "Coffee stands for taster's own preset")
})

group('first run: the areas it makes', () => {
  const ids = (...xs) => xs
  eq(A.firstRunAreas([]), [], 'nothing kept, no area')
  eq(A.firstRunAreas(ids('preset:fit-ride')), [], "one of a template's own: no area")
  eq(
    A.firstRunAreas(ids('preset:fit-swim', 'idea:water', 'preset:fit-ride')),
    [{ templateId: 'athlete', name: 'Training', presetIds: ['fit-ride', 'fit-swim'], ideaIds: ['preset:fit-ride', 'preset:fit-swim'] }],
    "two of its own: an area in the template's order (Water is no Training preset)",
  )
  const both = A.firstRunAreas(ids('idea:steps', 'preset:parent-read', 'preset:fit-swim', 'preset:parent-dinner', 'preset:fit-ride', 'idea:running', 'custom:knitting'))
  eq(both.map((a) => a.name), ['Training', 'Family'], 'one per template, in their order')
  eq(both[0].presetIds, ['fit-run', 'gen-steps', 'fit-ride', 'fit-swim'], 'a kept shared preset joins Training, which lists it…')
  eq(both[1].presetIds, ['parent-read', 'parent-dinner'], '…and not Family, which doesn’t')
  eq(both[0].ideaIds, ['idea:running', 'idea:steps', 'preset:fit-ride', 'preset:fit-swim'], 'with the ideas behind them, the Running chip among them')
  ok(!both.some((a) => a.ideaIds.includes('custom:knitting')), 'a typed idea joins none')
  eq(A.firstRunAreas(ids('idea:running', 'idea:strength')).map((a) => [a.name, a.presetIds]), [['Training', ['fit-run', 'athlete-strength']]], 'two chips of one group make its area')
  eq(A.firstRunAreas(ids('preset:health-energy', 'idea:sleep', 'idea:water')), [], 'a shared preset never counts toward two')
  eq(A.firstRunAreas(ESSENTIALS.presetIds.map((p) => IDEAS.find((i) => A.presetIdOfIdea(i) === p)?.id).filter(Boolean)), [], 'Essentials alone make no area')
  eq(A.firstRunAreas(ids('idea:coffee', 'preset:wine-journal')).map((a) => [a.name, a.presetIds]), [['Tasting', ['coffee-cups', 'wine-journal']]], "the Coffee chip counts toward Tasting (taster's own preset)")
  eq(A.firstRunAreas(ids('preset:fit-ride', 'preset:fit-ride')), [], 'the same idea twice is one')
  const objs = A.firstRunAreas([{ id: 'preset:reader-daily' }, { id: 'preset:reader-pages' }, { id: 'idea:mood' }])
  eq(objs.map((a) => [a.name, a.presetIds]), [['Reading', ['reader-daily', 'reader-pages']]], 'ideas as objects; Mood is no Reading preset')
  eq(A.firstRunAreas(ids('preset:mind-gratitude', 'preset:mind-dreams', 'idea:mood'))[0].presetIds, ['gen-mood', 'mind-gratitude', 'mind-dreams'], 'Mood joins Mind, which lists it')
  // A preset two groups list counts in each.
  eq(A.firstRunAreas(ids('preset:money-nospend', 'preset:less-sweets', 'preset:money-savings')).map((a) => a.name), ['Money', 'Cutting back'], 'No-spend day is Money’s and Cutting back’s')
})

group('first run: its one line', () => {
  eq(A.firstRunAreasLine([]), '', 'no area, no line')
  const training = { name: 'Training', ideaIds: ['a', 'b'] }
  const reading = { name: 'Reading', ideaIds: ['c', 'd'] }
  eq(A.firstRunAreasLine([training, reading]), 'They go in two areas: Training and Reading.', 'two')
  eq(A.firstRunAreasLine([training]), 'They go in one area: Training.', 'one')
  eq(A.firstRunAreasLine([training, reading], { kept: ['a', 'b', 'c', 'd'] }), 'They go in two areas: Training and Reading.', 'every kept idea is in one')
  eq(A.firstRunAreasLine([training], { kept: ['a', 'b', 'x', 'y'] }), 'Two of them go in one area: Training.', 'some are not')
  eq(A.firstRunAreasLine([training], { kept: 5 }), 'Two of them go in one area: Training.', 'kept as a count')
  eq(A.firstRunAreasLine([{ name: 'Training', ideaIds: ['a', 's'] }, { name: 'Family', ideaIds: ['b', 'c', 's'] }], { kept: 4 }), 'They go in two areas: Training and Family.', 'a shared idea counted once')
})

group('pure (architecture rule 10)', () => {
  for (const file of ['src/utils/areas.js', 'src/constants/areaTemplates.js']) {
    const src = readFileSync(`${root}${file}`, 'utf8')
    const imports = [...src.matchAll(/^import .* from '([^']+)'/gm)].map((m) => m[1])
    ok(imports.every((p) => !/\/(state|hooks|ui|app|screens)\//.test(p) && !/^react/.test(p)), `${file} imports only utils, constants and the collection names: ${imports.join(', ')}`)
    ok(!/Date\.now\(\)|Math\.random\(\)|localStorage|fetch\(/.test(src), `${file}: no clock reads, randomness, storage or network`)
    ok(!/\.split\('\/'\)/.test(src), `${file} never splits a URI by hand (utils/spaceUri.js parses)`)
  }
  const strings = [...readFileSync(`${root}src/utils/areas.js`, 'utf8').matchAll(/`([^`]*)`|'([^'\n]*)'/g)].map((m) => m[1] ?? m[2])
  ok(!strings.some((s) => /—/.test(s)), 'no em dash in any string')
})

console.log(`\n${checks - failures} passed, ${failures} failed`)
process.exit(failures ? 1 : 0)
