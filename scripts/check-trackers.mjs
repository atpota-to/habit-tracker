#!/usr/bin/env node
/**
 * check-trackers — the Trackers screens' pure models against the preview
 * fixture (plan P3.8, P4.1 to P4.3): the list's groups and row readings
 * (utils/boardGroups.js, utils/boardTiles.js#rowReading), the board's tiles
 * (tileModel), a tracker page's head, month, rows and foot
 * (utils/trackerPage.js) and the log sheet's day, picks, write and words
 * (utils/trackerPageLog.js). The figures are the artboards' (D4, D5, D6,
 * D4b, DD3) at their moment, Sunday 18 October 2026, 20:20.
 *
 *   node scripts/check-trackers.mjs     → exits 0, prints a line per group
 */

// The fixture's zone and moment, with the global clock pinned to it: a few
// kept metrics read `new Date()` themselves (data-map §4.4).
process.env.TZ = 'UTC'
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

const { buildFixture } = await import('./preview/fixture.mjs')
const tp = await import('../src/utils/trackerPage.js')
const G = await import('../src/utils/trackerGlyph.js')
const bt = await import('../src/utils/boardTiles.js')
const bg = await import('../src/utils/boardGroups.js')
const dashes = await import('../src/ui/dashes.js')
const lg = await import('../src/utils/trackerPageLog.js')
const { SPACE_COPY, SPACE_TYPES, PERSONAL_SKEY } = await import('../src/constants/spaces.js')
const { areaPrivateWords } = await import('../src/utils/areas.js')
const { buildSpaceUri, buildSpaceRecordUri } = await import('../src/utils/spaceUri.js')
const { TRACKER_COLLECTIONS: COLL } = await import('../src/services/trackerService.js')
const { deriveGoalStatus } = await import('../src/utils/goals.js')
const { sheetWord } = await import('../src/utils/oneTap.js')
const { setTimeFormatViewer } = await import('../src/utils/timeOfDay.js')

// The times below are written as the artboards write them (20:30); how each reads
// by default, 8:30 PM, is check-time-format's (D-64).
setTimeFormatViewer('24h')

let failures = 0
let checks = 0
function ok(cond, what) {
  checks++
  if (!cond) {
    failures++
    console.error(`  ✗ ${what}`)
  }
}
const eq = (a, b, what) => ok(a === b, `${what}: expected ${JSON.stringify(b)}, got ${JSON.stringify(a)}`)
async function group(name, fn) {
  const before = failures
  await fn()
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
}

const now = new Date(NOW_ISO)
const f = await buildFixture(undefined, now)
const S = f.snapshot
const ctx = { trackers: S.trackers, entriesByTracker: S.entriesByTracker }
const T = (name) => S.trackers.find((t) => t.value.name === name)
const E = (name) => S.entriesByTracker[T(name).uri] || []

await group("a row's sheet action, worded once for every list", () => {
  eq(sheetWord(T('Mood')).text, 'Rate', 'a rating says Rate')
  eq(sheetWord(T('Mood')).ariaLabel, 'Rate Mood', 'and its whole name')
  eq(sheetWord(T('Garden log')).text, 'Note', 'a journal says Note')
  eq(sheetWord(T('Garden log')).ariaLabel, 'Add a note to Garden log', 'and its whole name')
  eq(sheetWord(T('Run')).text, 'Log', 'an amount says Log')
  eq(sheetWord(T('Strength')).ariaLabel, 'Log Strength', 'a form says Log')
  eq(sheetWord({ substrate: 'list', value: { name: 'Lunch', inputMethod: 'choice' } }).text, 'Pick', 'a choice list says Pick')
  eq(sheetWord({ substrate: 'list', value: { name: 'Lunch', inputMethod: 'choice' } }).ariaLabel, 'Pick one for Lunch', 'and its whole name')
  eq(sheetWord({ substrate: 'number', value: {} }).ariaLabel, 'Log this tracker', 'a tracker with no name')
})

await group('icons and visibility words', () => {
  eq(G.glyphNameFor(T('Run')), 'run', 'Run wears the run glyph (its emoji)')
  eq(G.glyphNameFor(T('Reading')), 'book', 'Reading wears the book')
  eq(G.glyphNameFor({ substrate: 'number', value: { name: 'Coffee', inputMethod: 'counter' } }), 'count', 'no emoji, no word: the kind (a count)')
  eq(G.glyphNameFor({ substrate: 'number', value: { name: 'Evening jog' } }), 'run', 'a word in the name')
  eq(tp.visibilityOf(T('Run')).word, 'Public', 'public')
  eq(tp.visibilityOf(T('Mood')).word, 'Off your profile', 'unlisted reads off your profile')
  eq(tp.visibilityOf({ uri: 'at:space/did:plc:x/app.ethogram.personal/self/did:plc:x/app.ethogram.number/1', value: {} }).kind, 'space', 'a space URI')
  eq(tp.visibilityOf({ value: {} }).word, 'Off your profile', 'absent visibility is off your profile')
})

await group('list rows (D4)', () => {
  const row = (n) => bt.rowReading(T(n), E(n), { now, ctx })
  eq(row('Water'), '5 of 8 glasses', 'Water')
  eq(row('Stretch'), '5-day streak', 'Stretch')
  eq(row('Mood'), 'Not rated yet · off your profile', 'Mood')
  eq(row('Run'), '14.1 of 20 km this week', 'Run')
  eq(row('Strength'), '2 of 3 sessions this week', 'Strength')
  eq(row('Garden log'), 'Last note Thursday', 'Garden log')
  eq(row('Reading'), '1h 06m today', 'Reading')
  eq(row('Kitchen reno'), '5 of 9 steps', 'Kitchen reno')
  eq(row('Meditate'), '13-day streak', 'Meditate')
  eq(row('Weight'), '71.4 kg today', 'Weight')
  const running = { trackerUri: T('Reading').uri, startedAt: new Date(now.getTime() - 42 * 60000).toISOString() }
  eq(bt.rowReading(T('Reading'), E('Reading'), { now, ctx, running, liveSeconds: 42 * 60 }), 'Running · 42m', 'a running clock')
  ok(bt.rowReading({ ...T('Run'), value: { ...T('Run').value, archivedAt: '2026-10-10T10:00:00Z' } }, E('Run'), { now }).startsWith('Archived'), 'archived')
})

await group('groups by check-in and by folder', () => {
  const groups = bg.checkinGroups({
    trackers: S.trackers,
    checkins: S.checkins,
    records: S.checkinRecords,
    entriesByTracker: S.entriesByTracker,
    now,
    device: (id) => f.device.settings[id],
    later: () => [],
  })
  eq(groups.map((g) => g.title).join(' | '), 'Evening check-in | Morning check-in | Not in a check-in', 'the order: due, done, none')
  eq(groups[0].meta, '20:30 · 6 to go', 'the evening reads its time and what is left (D4)')
  eq(groups[0].state, 'active', 'the evening is active')
  eq(groups[1].meta, 'Done 07:12 · 2', 'the morning is done, with its count (D4)')
  eq(groups[1].doneAt, '07:12', 'finished at')
  eq(groups[0].trackers.map((t) => t.value.name).join(','), 'Water,Stretch,Mood,Run,Strength,Garden log', 'the evening holds its six in order')
  eq(groups[2].trackers.map((t) => t.value.name).join(','), 'Reading,Kitchen reno', 'the rest')
  eq(bg.countTrackers(groups), 10, 'ten trackers, each once (Mood is in two check-ins)')
  // "Not in a check-in" heads the rest only under another group: alone, it is
  // a heading over everything.
  const empty = { ...S.checkins, value: { ...S.checkins.value, checkins: S.checkins.value.checkins.map((c) => ({ ...c, trackers: [] })) } }
  const alone = bg.checkinGroups({ trackers: S.trackers, checkins: empty, records: S.checkinRecords, entriesByTracker: S.entriesByTracker, now })
  eq(alone.length, 1, 'check-ins that ask nothing: one group')
  ok(alone[0].title === null && alone[0].key === 'none' && alone[0].trackers.length === 10, 'with no heading, as with no check-ins at all')
  const archivedOnly = { ...S.checkins, value: { ...S.checkins.value, checkins: [{ id: 'old', name: 'Old', trackers: ['at://did:plc:me/app.ethogram.number/gone'], schedule: { kind: 'anytime' } }] } }
  ok(bg.checkinGroups({ trackers: S.trackers, checkins: archivedOnly, now })[0].title === null, 'nor when the only check-in asks trackers that are gone')
  const oneAsked = { ...S.checkins, value: { ...S.checkins.value, checkins: [{ id: 'one', name: 'Morning', trackers: [S.trackers[0].uri], schedule: { kind: 'anytime' } }] } }
  eq(bg.checkinGroups({ trackers: S.trackers, checkins: oneAsked, now }).map((g) => g.title).join(' | '), 'Morning check-in | Not in a check-in', 'under a check-in’s group it keeps its heading')
  const none = bg.checkinGroups({ trackers: S.trackers, checkins: null, now })
  ok(none.length === 1 && none[0].title === null && none[0].trackers.length === 10, 'no check-ins: one untitled group')
  const searched = bg.filterGroups(groups, 'garlic')
  eq(bg.countTrackers(searched), 0, 'search reads names and descriptions, not entries')
  eq(bg.countTrackers(bg.filterGroups(groups, 'slugs')), 1, 'a description matches (Garden log)')
  const folders = bg.folderGroups(S.trackers, S.folders)
  eq(folders.map((g) => `${g.title}:${g.trackers.length}`).join(','), 'Body:7,Home:3', 'the two folders')
  const desc = bg.folderGroups(S.trackers, [...S.folders, { uri: 'at:space/did:plc:x/app.ethogram.group/abc/did:plc:x/app.ethogram.folder/1', space: 'x', value: { name: 'Crew', members: [T('Run').uri] } }])
  ok(!desc.some((g) => g.title === 'Crew'), 'a group space descriptor is never a folder')
})

// D-53: Trackers is grouped by area until you choose, on the list and the
// board. What an address asks for, and what a grouping's address says.
await group('which grouping an address names (D-53)', () => {
  eq(bg.DEFAULT_GROUP, 'folder', 'by area is what you get without asking')
  eq(bg.groupFrom(null), 'folder', 'a plain address: by area')
  eq(bg.groupFrom(undefined), 'folder', 'no value: by area')
  eq(bg.groupFrom(''), 'folder', 'an empty value: by area')
  eq(bg.groupFrom('folder'), 'folder', '?group=folder, as AREAS_PATH and older links say: by area')
  eq(bg.groupFrom('checkin'), 'checkin', '?group=checkin: by check-in')
  eq(bg.groupFrom('Checkin'), 'folder', 'the word exactly')
  eq(bg.groupFrom('area'), 'folder', 'a word nobody knows: by area')
  eq(bg.groupFrom(['checkin']), 'folder', 'only a string')
  eq(bg.groupQuery('folder'), '', 'by area travels as no word, so the switch keeps a plain address')
  eq(bg.groupQuery('checkin'), 'group=checkin', 'by check-in says so')
  eq(bg.groupQuery(undefined), '', 'nothing: no word')
  eq(bg.groupQuery('x'), '', 'a word nobody knows never reaches an address')
  for (const c of bg.GROUP_CHOICES) eq(bg.groupFrom(new URLSearchParams(bg.groupQuery(c.value)).get('group')), c.value, `${c.value} comes back from its own address`)
  eq(bg.GROUP_CHOICES.map((c) => c.value).join(','), 'folder,checkin', 'the select offers both, the default first')
  eq(bg.GROUP_CHOICES[0].value, bg.DEFAULT_GROUP, 'and its first choice is the default')
  eq(bg.GROUP_CHOICES.map((c) => c.label).join(' | '), 'Area | Check-in', 'on desktop, under Group by')
  eq(bg.GROUP_CHOICES.map((c) => c.phrase).join(' | '), 'Grouped by area | Grouped by check-in', 'on a phone, whole phrases')
  ok(Object.isFrozen(bg.GROUP_CHOICES) && bg.GROUP_CHOICES.every(Object.isFrozen), 'shared, so frozen')
  // The default fixture, as a plain /trackers now draws it: its two areas,
  // then the two trackers in neither.
  const byDefault = bg.folderGroups(S.trackers, S.folders, { withEmpty: true })
  ok(byDefault.length > 0 && byDefault.every((g) => g.kind !== 'checkin'), 'the default grouping draws no check-in')
  eq(byDefault.filter((g) => g.kind === 'folder').map((g) => g.title).join(','), 'Body,Home', 'the fixture’s areas lead')
  const none = bg.folderGroups(S.trackers, [], { withEmpty: true })
  ok(none.length === 1 && none[0].title === null && none[0].trackers.length === 10, 'with no areas: one plain list, no heading')
})

await group('board tiles (D5, DD3)', () => {
  const tile = (n) => bt.tileModel(T(n), E(n), { now, ctx })
  const run = tile('Run')
  eq(run.kind, 'bars', 'Run is bars')
  eq(`${run.value} ${run.unit}`, '14.1 of 20 km', 'Run 14.1 of 20 km')
  eq(run.chart.pending, 5.9, "today's dashed bar is what is left")
  eq(run.chart.values.filter((v) => v != null).join(','), '8,6.1', 'Thursday and Saturday')
  eq(tile('Water').kind, 'ring', 'Water is a ring')
  eq(`${tile('Water').chart.value}/${tile('Water').chart.max}`, '5/8', '5 of 8')
  ok(tile('Water').action?.kind === 'step', 'Water has its plus')
  eq(tile('Stretch').kind, 'boxes', 'Stretch is day boxes')
  eq(`${tile('Stretch').value} ${tile('Stretch').unit}`, '5 day streak', "its streak, in no word that reads as the sport")
  // A streak of days is a run of days, on the tile, in its name and in the row.
  const every = (frequency) => ({ ...T('Stretch'), value: { ...T('Stretch').value, goal: { type: 'streak', cadence: { frequency } } } })
  const none = bt.tileModel(every('daily'), [], { now, ctx })
  eq(`${none.value} ${none.unit}`, '0 day streak', 'daily, nothing logged: 0 day streak')
  ok(none.summary.startsWith('Stretch, 0-day streak, '), "daily: and so its link's name")
  eq(bt.rowReading(every('daily'), E('Stretch'), { now, ctx }), '5-day streak', 'daily: and its row')
  // By the week or the month it is this period that is read, never 0 weeks (D-72; check-tile-views).
  for (const [frequency, word] of [['weekly', 'week'], ['monthly', 'month']]) {
    const t = every(frequency)
    const empty = bt.tileModel(t, [], { now, ctx })
    eq(`${empty.value} ${empty.unit}`, `Not yet this ${word}`, `${frequency}, nothing logged: not yet this ${word}`)
    eq(empty.summary, `Stretch, not done yet this ${word}`, `${frequency}: and so its link's name`)
    eq(bt.rowReading(t, E('Stretch'), { now, ctx }), `Done this ${word}`, `${frequency}: and its row`)
  }
  eq(tile('Stretch').chart.days.join(','), 'missed,done,done,done,done,done,pending', "this week's boxes")
  eq(tile('Mood').kind, 'line', 'Mood is a line')
  eq(tile('Mood').meta, 'Average 3.3 · not rated today', 'Mood meta (D5)')
  eq(tile('Mood').metaShort, 'Average 3.3', 'Mood meta on desktop (DD3)')
  eq(tile('Strength').kind, 'session', 'Strength is its last session')
  eq(tile('Strength').chart.rows.join(' | '), 'Squat 5×5 · 80 kg | Bench 5×5 · 55 kg', "Thursday's rows (DD3)")
  eq(tile('Strength').meta, '2 of 3 this week', 'Strength meta')
  eq(tile('Garden log').kind, 'quote', 'Garden log is its last note')
  eq(tile('Garden log').chart.when, 'Thursday', 'written Thursday')
  eq(tile('Weight').kind, 'trend', 'Weight is a trend')
  eq(tile('Weight').meta, '−0.6 kg this month', 'Weight moved this month (DD3)')
  eq(tile('Reading').kind, 'split', 'Reading is time by category')
  eq(tile('Reading').value, '4h 31m', 'Reading this week')
  eq(tile('Kitchen reno').kind, 'steps', 'a project is steps')
  eq(tile('Kitchen reno').caption, 'Next: Splashback', 'next step (D5)')
  const last = bt.tileModel(T('Run'), E('Run'), { now, weekOffset: -1, ctx })
  ok(last.chart.pending === false && last.value === '19.8', `last week has no pending bar and its own total: ${last.value}`)
})

await group("a still-to-come outline's dashes (ui/dashes.js)", () => {
  const near = (a, b) => Math.abs(a - b) < 0.02
  const count = (w, h, r) => dashes.roundBox(w, h, r) / dashes.dashesFor(w, h, r).split(' ').reduce((n, x) => n + Number(x), 0)
  // Inside the line: a phone's day box (18 by 13), a desktop's, a bar, a cell, a rating's circle.
  const BOXES = [[16.5, 11.5, 3.25, 11], [22.5, 14.5, 4.25, 15], [14.6, 33.9, 5.25, 19], [30.5, 30.5, 9.25, 23], [11.5, 11.5, 6.25, 8]]
  for (const [w, h, r, n] of BOXES) ok(near(count(w, h, r), n), `${w} by ${h}: ${n} dashes, and a whole one where the line meets itself`)
  ok(near(dashes.roundBox(11.5, 11.5, 99), Math.PI * 11.5), 'a corner past half a side is a circle')
  for (let w = 8; w <= 60; w += 1.3) {
    const [dash, gap] = dashes.dashesFor(w, 11.5, 3.25).split(' ').map(Number)
    if (!(dash > 2.3 && dash < 3.1 && gap > 1.6 && gap < 2.3)) ok(false, `${w} wide: a fine dash still (${dash}, ${gap})`)
  }
  eq([dashes.dashesFor(0, 10, 2), dashes.dashesFor(NaN, 10, 2)].join('|'), '|', 'no size yet: nothing to draw by')
})

await group('areas: the private parts on the list and the board (D-27)', () => {
  const did = S.folders[0].uri.split('/')[2]
  const PERSONAL = buildSpaceUri(did, SPACE_TYPES.personal, PERSONAL_SKEY)
  const THEIRS = buildSpaceUri('did:plc:someoneelse', SPACE_TYPES.personal, PERSONAL_SKEY)
  const GROUP = buildSpaceUri(did, SPACE_TYPES.group, '3kgroup')
  const pulse = { uri: buildSpaceRecordUri(PERSONAL, did, COLL.number, '3kpulse'), rkey: '3kpulse', substrate: 'number', space: PERSONAL, value: { name: 'Resting pulse', inputMethod: 'value' } }
  const partFor = (folder, members, { space = PERSONAL, owner = did } = {}) => ({
    uri: buildSpaceRecordUri(space, owner, COLL.folderPart, folder.rkey || folder.uri.split('/').pop()),
    cid: null,
    rkey: folder.rkey || folder.uri.split('/').pop(),
    space,
    value: { $type: COLL.folderPart, folder: folder.uri, members, createdAt: NOW_ISO, updatedAt: NOW_ISO },
  })
  const words = (groups) => groups.map((g) => `${g.title}:${g.trackers.length}`).join(',')
  const body = S.folders[0]
  const bodyPart = partFor(body, [body.value.members[0], pulse.uri, ...body.value.members.slice(1)])
  const withPulse = [...S.trackers, pulse]

  // Without parts (or with none) the groups are a folder's, byte for byte.
  const plain = bg.folderGroups(S.trackers, S.folders, { withEmpty: true })
  eq(JSON.stringify(bg.folderGroups(S.trackers, S.folders, { withEmpty: true, parts: [] })), JSON.stringify(plain), 'parts: [] changes nothing')
  eq(JSON.stringify(bg.folderGroups(S.trackers, S.folders, { withEmpty: true, parts: null })), JSON.stringify(plain), 'parts: null changes nothing')
  eq(words(bg.folderGroups(S.trackers, S.folders, { parts: [] })), 'Body:7,Home:3', 'the default fixture reads as it did')
  const elsewhere = { uri: `at://${did}/${COLL.folder}/3kvitals`, rkey: '3kvitals', value: { name: 'Vitals', members: [] } }
  eq(JSON.stringify(bg.folderGroups(S.trackers, S.folders, { withEmpty: true, parts: [partFor(elsewhere, [pulse.uri])] })), JSON.stringify(plain), 'a part for an area not here changes nothing')

  // A private member draws under its area, in the part's order, not in "In no area".
  eq(words(bg.folderGroups(withPulse, S.folders, { withEmpty: true })), 'Body:7,Home:3,In no area:1', 'without its part, Resting pulse is in no area')
  const joined = bg.folderGroups(withPulse, S.folders, { withEmpty: true, parts: [bodyPart] })
  eq(words(joined), 'Body:8,Home:3', 'with it, under Body, and nothing is in no area')
  eq(joined[0].trackers[1]?.uri, pulse.uri, 'in the part’s order (second)')
  eq(joined[0].meta, '8 trackers', 'and counted')
  eq(words(bg.folderGroups(withPulse, S.folders, { parts: [bodyPart] })), 'Body:8,Home:3', 'the board draws it under Body too')
  eq(bg.countTrackers(joined), 11, 'every tracker once')

  // An area holding only private trackers is drawn like any other: neither dropped nor called empty.
  const vitals = { ...elsewhere }
  const vitalsPart = partFor(vitals, [pulse.uri])
  const only = bg.folderGroups(withPulse, [...S.folders, vitals], { withEmpty: true, parts: [vitalsPart] })
  const v = only.find((g) => g.title === 'Vitals')
  ok(v && v.trackers.length === 1 && !v.empty && v.meta === '1 tracker', `a part-only area keeps its tracker: ${JSON.stringify(v && { n: v.trackers.length, empty: v.empty, meta: v.meta })}`)
  ok(bg.folderGroups(withPulse, [...S.folders, vitals], { parts: [vitalsPart] }).some((g) => g.title === 'Vitals'), 'and the board keeps it (it has a live tracker)')
  ok(!only.some((g) => g.kind === 'none'), 'nothing left in no area')

  // Its only members set aside (this device can't draw them): said, never "Nothing in it yet." nor "Empty".
  const away = bg.folderGroups(S.trackers, [...S.folders, vitals], { withEmpty: true, parts: [vitalsPart] }).find((g) => g.title === 'Vitals')
  ok(away && away.trackers.length === 0 && away.empty === '1 private tracker isn’t available here.' && away.empty === areaPrivateWords(1) && away.meta === '', `unavailable: ${JSON.stringify(away && { empty: away.empty, meta: away.meta })}`)
  eq(bg.folderGroups(S.trackers, [...S.folders, vitals], { withEmpty: true, parts: [vitalsPart], partsLoading: true }).find((g) => g.title === 'Vitals')?.empty, '1 private tracker hasn’t loaded yet.', 'still loading where the parts can be read')
  const read = bg.folderGroups(S.trackers, [...S.folders, vitals], { withEmpty: true, parts: [vitalsPart], privateRead: true }).find((g) => g.title === 'Vitals')
  ok(read && read.empty === 'Nothing in it yet.' && read.meta === '', `read whole and not there: it is gone, so the area is empty: ${JSON.stringify(read && { empty: read.empty, meta: read.meta })}`)
  ok(!bg.folderGroups(S.trackers, [...S.folders, vitals], { parts: [vitalsPart] }).some((g) => g.title === 'Vitals'), 'the board leaves it out (nothing to draw)')
  const oldPulse = { ...pulse, value: { ...pulse.value, archivedAt: '2026-10-01T00:00:00Z' } }
  eq(bg.folderGroups([...S.trackers, oldPulse], [...S.folders, vitals], { withEmpty: true, parts: [vitalsPart] }).find((g) => g.title === 'Vitals')?.empty, 'Its trackers are archived.', 'an archived private member reads archived')

  // Only a well-formed part of yours is joined.
  eq(words(bg.folderGroups(withPulse, S.folders, { withEmpty: true, parts: [partFor(body, [pulse.uri], { space: THEIRS, owner: 'did:plc:someoneelse' })] })), 'Body:7,Home:3,In no area:1', 'a part in another account’s space is no part')
  eq(words(bg.folderGroups(withPulse, S.folders, { withEmpty: true, parts: [partFor(body, [pulse.uri], { space: GROUP })] })), 'Body:7,Home:3,In no area:1', 'nor one in a group’s space')

  // A group's descriptor is never an area, part or no part.
  const descriptor = { uri: buildSpaceRecordUri(GROUP, did, COLL.folder, '3kdesc'), rkey: '3kdesc', space: GROUP, value: { name: 'Crew', members: [T('Run').uri, pulse.uri] } }
  for (const parts of [[], [bodyPart], [partFor(descriptor, [pulse.uri])]]) {
    const g = bg.folderGroups(withPulse, [...S.folders, descriptor], { withEmpty: true, parts })
    ok(!g.some((x) => x.title === 'Crew' || x.key === descriptor.uri), `a descriptor never shows (${parts.length} part)`)
  }

  // New area and a tracker's settings offer public trackers only; a private one joins an area on its page.
  ok(!bg.folderPickList(withPulse).includes(pulse), 'folderPickList stays public only')
})

await group("a tracker's page (D6)", () => {
  const h = tp.heroModel(T('Run'), E('Run'), { now, ctx })
  eq(`${h.label}|${h.value}|${h.unit}|${h.note}`, 'This week|14.1|of 20 km|5.9 km to go this week.', 'the head')
  ok(h.progress && h.progress.value === 14.1 && h.progress.max === 20, 'the bar')
  const m = tp.monthModel(T('Run'), E('Run'), now, now)
  eq(m.done.join(','), '2,4,7,9,11,15,17', 'October runs')
  eq(m.meta, '47.6 km · 7 days', 'the month total')
  eq(m.startWeekday, 3, 'October 2026 starts on a Thursday')
  eq(m.today, 18, 'today')
  ok(m.hasPrev && !m.hasNext, 'September is there, November is not yet')
  eq(tp.goalRowWords(T('Run')), '20 km a week', 'the goal row')
  eq(tp.goalRowWords(T('Water')), '8 glasses a day', 'a latest target reads per day')
  eq(tp.goalRowWords(T('Mood')), 'No goal', 'an open tracker')
  eq(tp.goalRowWords(T('Kitchen reno')), null, 'a project has steps, not a goal')
  eq(tp.askedIn(T('Run'), S.checkins.value.checkins).words, 'Evening check-in', 'asked in')
  eq(tp.askedIn(T('Reading'), S.checkins.value.checkins).words, 'Not in a check-in', 'not asked')
  eq(tp.askedIn(T('Mood'), S.checkins.value.checkins).list.length, 2, 'Mood is in two')
  const hw = tp.heroModel(T('Water'), E('Water'), { now, ctx })
  eq(`${hw.label} ${hw.value} ${hw.unit} · ${hw.note}`, 'Today 5 of 8 glasses · 3 glasses to go today.', 'Water head')
  const hk = tp.heroModel(T('Kitchen reno'), [], { now, ctx })
  eq(`${hk.value} · ${hk.note.split(',')[0]}`, '5 of 9 · Next: Splashback', 'project head')
  const foot = tp.mainAction(T('Run'), E('Run'), null, { ctx, now })
  eq(`${foot.quick.label} | ${foot.main.label}`, '5 km | Log Run', "the foot: the first preset and the main action")
  eq(tp.mainAction(T('Reading'), E('Reading'), null, { now }).main.kind, 'start', 'a clock starts')
  eq(tp.mainAction(T('Reading'), E('Reading'), { trackerUri: T('Reading').uri }, { now }).main.kind, 'stop', 'and stops')
  eq(tp.mainAction(T('Kitchen reno'), [], null, { ctx, now }).main.label, 'Mark Splashback done', 'the next manual step')
  const conn = { ...T('Weight'), value: { ...T('Weight').value, connection: { collection: 'app.bsky.feed.post' } } }
  ok(!tp.mainAction(conn, [], null, { now }).main && /logs itself/.test(tp.mainAction(conn, [], null, { now }).reason), 'connected: no action, a reason')
  const hist = tp.historyItems(T('Run'), E('Run'), { now, limit: 2 })
  eq(hist.map((x) => `${x.day} ${x.reading}${x.text ? ` ${x.text}` : ''}`).join(' | '), 'Yesterday 6.1 km | Thu 15 8.0 km Hill repeats. Legs gone.', 'history, newest first with notes')
  eq(tp.historyItems(T('Strength'), E('Strength'), { now, limit: 1 })[0].reading, 'Bench 5×5 · 55 kg', 'a dataset row reads as words')
  // History draws the newest few and counts the rest (History.jsx#useHistory): the lines it asks for are the whole list's first ones, and the count is the whole list's.
  for (const t of S.trackers) {
    const es = S.entriesByTracker[t.uri] || []
    const all = tp.historyItems(t, es, { now })
    for (const limit of [1, 3, 10, 50]) eq(JSON.stringify(tp.historyItems(t, es, { now, limit })), JSON.stringify(all.slice(0, limit)), `${t.value.name}: the newest ${limit} are the first ${limit} of them all`)
    eq(es.filter((e) => e?.value?.date).length, all.length, `${t.value.name}: every entry with a date is a line`)
  }
  eq(tp.weekStats(T('Weight'), E('Weight'), now)[0].label, 'Average', 'a measurement averages, never totals')
})

await group('the log sheet (D4b)', () => {
  eq(lg.logDateFor('today', null, now), '2026-10-18', 'today')
  eq(lg.logDateFor('yesterday', null, now), '2026-10-17', 'yesterday')
  eq(lg.logDateFor('pick', '2026-10-14', now), '2026-10-14', 'a picked day')
  eq(lg.logDateFor('pick', '2026-10-19', now), null, 'never a future day')
  eq(lg.dayChoiceFor('2026-10-17', now), 'yesterday', 'a date back to its chip')
  const like = (got, want, what) => eq(JSON.stringify(got), JSON.stringify(want), what)
  const turned = (h, d = 19) => new Date(2026, 9, d, h, 1)
  like(lg.keptDay({ day: 'today', date: '2026-10-18' }, now), null, 'the same day: nothing to keep')
  like(lg.keptDay({ day: 'today', date: '2026-10-18' }, turned(0)), { day: 'yesterday', picked: null, date: '2026-10-18' }, 'typed for today, past midnight it is Yesterday')
  like(lg.keptDay({ day: 'yesterday', picked: null, date: '2026-10-17' }, turned(0)), { day: 'pick', picked: '2026-10-17', date: '2026-10-17' }, 'and Yesterday is a picked day')
  like(lg.keptDay({ day: 'pick', picked: '2026-10-14', date: '2026-10-14' }, turned(0)), null, 'a picked day stays itself')
  like(lg.keptDay({ day: 'today', date: '2026-10-18' }, turned(23, 17)), { day: 'today', picked: null, date: '2026-10-17' }, 'the clock went back: no entry for a day to come')
  like(lg.keptDay({ day: 'pick', picked: null, date: null }, turned(0)), null, 'no date, nothing kept')
  const p = lg.amountPlan(T('Run'), E('Run'), '2026-10-18', { now })
  eq(p.mode, 'add', 'a summing goal adds')
  eq(p.initial, 5.9, 'it starts at what reaches the goal')
  eq(p.picks.map((x) => `${x.label}${x.sub ? ` (${x.sub})` : ''}`).join(', '), '5 km, 5.9 km (reaches 20), 10 km', 'the picks (D4b)')
  eq(lg.logLabel('amount', { value: 5.9, unit: 'km', scale: 1, plan: p }), 'Log 5.9 km', 'Log 5.9 km')
  like([lg.numberSavedWords('amount', 'Log 5.9 km', 'Run'), lg.numberSavedWords('amount', 'Set to 6 glasses', 'Water'), lg.numberSavedWords('rating', 'Save Good', 'Mood', { edit: true }), lg.numberSavedWords('yesno', 'Log done', 'Floss', { yes: true }), lg.numberSavedWords('yesno', 'Log not done', 'Floss')], ['Logged 5.9 km of Run', 'Logged 6 glasses of Water', 'Saved Good for Mood', 'Floss done', 'Floss logged as not done'], 'the toast says it back')
  like([lg.numberSavedWords('rating', lg.logLabel('rating', { word: '' }), 'Mood'), lg.numberSavedWords('rating', lg.logLabel('rating', { word: '', edit: true }), 'Mood', { edit: true })], ['Logged Mood', 'Saved Mood'], 'a rating outside the range has no word to say')
  const w = lg.numberWrite(T('Run'), p, '2026-10-18', 5.9, '')
  ok(w.call === 'logNumber' && w.value === 59 && w.opts.op === 'add' && w.opts.date === '2026-10-18', `adds 59 (scaled) today: ${JSON.stringify(w)}`)
  const past = lg.amountPlan(T('Run'), E('Run'), '2026-10-17', { now })
  ok(past.hint.includes('6.1 km already') && !past.picks.some((x) => x.sub), 'a past day says what it has and offers no reaching pick')
  const pw = lg.amountPlan(T('Weight'), E('Weight'), '2026-10-18', { now })
  ok(pw.mode === 'set' && pw.initial === 71.4 && /Saving changes it/.test(pw.hint), 'a measurement sets the day')
  eq(lg.logLabel('amount', { value: 71.2, unit: 'kg', scale: 1, plan: pw }), 'Set to 71.2 kg', 'and says so')
  ok(lg.numberWrite(T('Weight'), pw, '2026-10-18', 71.2, '').call === 'editDay', 'an existing day is edited')
  const edit = lg.amountPlan(T('Run'), E('Run'), '2026-10-17', { now, edit: true })
  ok(edit.mode === 'set' && edit.initial === 6.1, 'History edit sets the day it opened')
  const pc = lg.amountPlan(T('Water'), E('Water'), '2026-10-18', { now })
  ok(pc.initial === 6 && pc.step === 1, 'a count starts one past today')
  eq(lg.logKindOf(T('Mood')), 'rating', 'Mood rates')
  eq(lg.logKindOf(T('Garden log')), 'note', 'Garden log notes')
  eq(lg.logKindOf(T('Strength')), 'form', 'Strength is a form')
  eq(lg.logKindOf(T('Reading')), 'session', 'Reading is a session')
  eq(lg.privacyFor(T('Run')).text, 'Run is public, so this entry and its note will be too.', 'the public sentence (D4b)')
  ok(/off your profile.*looked up/.test(lg.privacyFor(T('Mood')).text), 'off your profile, honestly')
  {
    // A form's own column visibility (P8.3) is named after the tracker's sentence.
    const NE = SPACE_COPY.notEncrypted
    const ride = (vis = 'public', cols = { hr: 'private', kcal: 'unlisted' }, extra = {}) => ({
      uri: 'at://did:plc:t/app.ethogram.dataset/ride',
      substrate: 'dataset',
      value: {
        name: 'Ride',
        inputMethod: 'form',
        visibility: vis,
        fields: [
          { key: 'km', label: 'Distance', type: 'number', ...(cols.km ? { visibility: cols.km } : {}) },
          { key: 'hr', label: 'Heart rate', type: 'number', ...(cols.hr ? { visibility: cols.hr } : {}) },
          { key: 'kcal', label: 'Calories', type: 'number', ...(cols.kcal ? { visibility: cols.kcal } : {}) },
        ],
        ...extra,
      },
    })
    const pub = lg.privacyFor(ride())
    eq(pub.text, `Calories is off your profile but can still be looked up, and Heart rate is kept in your private space. The rest of this entry and its note will be public. ${NE}`, 'a public form names its off-your-profile and private columns')
    eq(pub.kind, 'public', '…and stays public')
    const unl = lg.privacyFor(ride('unlisted'))
    eq(unl.text, `Heart rate is kept in your private space. The rest of this entry is off your profile and can still be looked up. ${NE}`, 'an unlisted form names only the private columns')
    eq(unl.kind, 'off-profile', '…and stays off your profile')
    eq(lg.privacyFor(ride('unlisted', { kcal: 'unlisted' })).text, 'Ride is off your profile, so this entry is too. It can still be looked up.', 'an unlisted form whose only column choice is unlisted: the old sentence')
    eq(lg.privacyFor(ride('public', { kcal: 'unlisted' })).text, 'Calories is off your profile but can still be looked up. The rest of this entry and its note will be public.', 'only an off-your-profile column: no not-encrypted sentence')
    const four = {
      ...ride('public', {}),
      value: { ...ride().value, fields: ['a', 'b', 'c', 'd'].map((k) => ({ key: k, label: k.toUpperCase(), type: 'number', visibility: 'private' })) },
    }
    ok(lg.privacyFor(four).text.startsWith('Four columns are kept in your private space.'), `more than three are counted (${lg.privacyFor(four).text})`)
    eq(JSON.stringify(lg.privacyFor(ride('public', {}))), JSON.stringify({ kind: 'public', text: 'Ride is public, so this entry and its note will be too.' }), 'a form with no column visibility: as before')
    const inSpace = { ...ride(), uri: 'at:space/did:plc:t/app.ethogram.personal/self/did:plc:t/app.ethogram.dataset/ride', space: 'at:space/did:plc:t/app.ethogram.personal/self' }
    eq(lg.privacyFor(inSpace).kind, 'space', 'a tracker in a space: the space sentence')
    ok(!lg.privacyFor(inSpace).text.includes('Heart rate'), '…naming no column')
    const game = { uri: 'at://did:plc:t/app.ethogram.game/g', substrate: 'game', value: { name: 'Darts', visibility: 'public', roundFields: [{ key: 's', label: 'Score', type: 'number', visibility: 'private' }] } }
    eq(lg.privacyFor(game).text, 'Darts is public, so this entry and its note will be too.', 'a game’s round column never reads a visibility')
    // The page's one line under Who can see it (columnPrivacyNote).
    eq(JSON.stringify(lg.columnPrivacyNote(ride())), JSON.stringify({ kind: 'space', text: 'Calories is off your profile but can still be looked up, and Heart rate is kept in your private space.' }), 'the page names both, under a lock')
    eq(JSON.stringify(lg.columnPrivacyNote(ride('public', { kcal: 'unlisted' }))), JSON.stringify({ kind: 'off-profile', text: 'Calories is off your profile but can still be looked up.' }), 'only off your profile: the eye')
    eq(lg.columnPrivacyNote(ride('unlisted', { kcal: 'unlisted' })), null, 'an unlisted form whose columns read as it does: nothing')
    eq(lg.columnPrivacyNote(ride('public', {})), null, 'no column visibility: nothing (the page draws what it did)')
    eq(lg.columnPrivacyNote(inSpace), null, 'in a space: the space note only')
    eq(lg.columnPrivacyNote(game), null, 'a game: nothing')
    ok(S.trackers.every((t) => lg.columnPrivacyNote(t) === null), 'none of the default fixture’s trackers draws it')
    // History's line while the private values aren't in the rows (privateHistoryNote).
    eq(tp.privateHistoryNote(ride(), 'unavailable'), 'Heart rate is kept in your private space, which isn’t available here.', 'History says where Heart rate is')
    eq(tp.privateHistoryNote(ride(), 'loading'), 'Heart rate is kept in your private space, which hasn’t loaded yet.', '…and while it loads')
    eq(tp.privateHistoryNote(ride('public', { hr: 'private', km: 'private' }), 'loading'), 'Distance and Heart rate are kept in your private space, which hasn’t loaded yet.', 'two private columns')
    eq(tp.privateHistoryNote(ride(), null), null, 'nothing waits: no line')
    eq(tp.privateHistoryNote(ride(), 'later'), null, 'an unknown hold: no line')
    eq(tp.privateHistoryNote(ride('public', { kcal: 'unlisted' }), 'loading'), null, 'no private column: no line')
  }
  eq(lg.sheetHeading(T('Run'), E('Run'), { now, ctx }).description, 'This week: 14.1 of 20 km', 'the line under the title')
  ok(/project/.test(lg.refusalFor(T('Kitchen reno'))), 'a project is ticked on its page')
  eq(lg.loggableTrackers(S.trackers).length, 9, 'the picker leaves the project out')
  ok(!lg.refusalFor(T('Run')), 'Run takes entries')
})

await group('one figure everywhere (review fixes)', () => {
  // A summed goal that is not weekly: the tile, the row and the head all read the goal engine.
  const days = ['2026-10-05', '2026-10-06', '2026-10-12', '2026-10-13', '2026-10-14', '2026-10-15', '2026-10-16', '2026-10-17', '2026-10-18']
  const drink = (period) => ({
    uri: `at://did:plc:t/app.ethogram.number/${period}`,
    substrate: 'number',
    value: {
      name: 'Juice',
      inputMethod: 'value',
      unit: 'L',
      scale: 1,
      goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: period === 'day' ? 20 : 1000, ...(period === 'all' ? {} : { period, scope: 'current' }) },
    },
  })
  const es = days.map((d) => ({ rkey: d, value: { date: d, value: 15 } }))
  for (const period of ['day', 'month', 'all']) {
    const t = drink(period)
    const tile = bt.tileModel(t, es, { now, ctx })
    const hero = tp.heroModel(t, es, { now, ctx })
    const row = bt.rowReading(t, es, { now, ctx })
    eq(tile.value, hero.value, `${period}: the tile's figure is the head's`)
    ok(row.startsWith(`${hero.value} of`), `${period}: the row reads the head's figure: ${row} vs ${hero.value}`)
  }
  eq(bt.tileModel(drink('day'), es, { now, ctx }).note, '0.5 L to go today', 'a daily sum says today')
  eq(bt.tileModel(drink('all'), es, { now, ctx }).note, '86.5 L to go', 'an all-time sum has no scope')
  eq(bt.tileModel(T('Run'), E('Run'), { now, ctx }).value, '14.1', 'a weekly sum still adds the week')

  // A latest target that is not per day reads the last reading, never a false 0.
  const scale = {
    uri: 'at://did:plc:t/app.ethogram.number/scale',
    substrate: 'number',
    value: { name: 'Scale', visibility: 'public', inputMethod: 'value', unit: 'kg', scale: 1, goal: { type: 'reach', basis: 'value', aggregation: 'latest', direction: 'decrease', targetValue: 700 } },
  }
  const morning = new Date('2026-10-18T07:00:00')
  const weigh = [{ rkey: 'a', value: { date: '2026-10-17', value: 718 } }]
  const hs = tp.heroModel(scale, weigh, { now: morning })
  eq(`${hs.label}|${hs.value}|${hs.unit}|${hs.note}`, 'Latest|71.8|of 70 kg|1.8 kg to lose.', 'the head reads the last weigh-in')
  eq(bt.rowReading(scale, weigh, { now: morning }), '71.8 of 70 kg', 'and so does the row')
  eq(bt.tileModel(scale, weigh, { now: morning }).value, '71.8', 'and the tile')
  eq(tp.heroModel(scale, [], { now: morning }).value, null, 'nothing logged prints nothing')
  eq(tp.heroModel(T('Water'), E('Water'), { now, ctx }).value, '5', 'a per-day target still reads today')

  // The same target as another client writes it, with a daily cadence or a
  // day period: a weight to come down to is still a reading, never today's
  // 0 read as met before the weigh-in (deriveGoalStatus says 71.8, not met).
  for (const extra of [{ cadence: { frequency: 'daily' } }, { period: 'day', scope: 'current' }, { cadence: { frequency: 'daily' }, period: 'day' }]) {
    const tag = JSON.stringify(extra)
    const daily = { ...scale, value: { ...scale.value, goal: { ...scale.value.goal, ...extra } } }
    const st = deriveGoalStatus(daily, weigh, { now: morning })
    eq(`${st.current}|${st.met}`, '71.8|false', `${tag}: the engine reads the last weigh-in`)
    eq(tp.latestPerDay(daily.value.goal), false, `${tag}: a decrease is not a per-day benchmark`)
    eq(tp.goalScopeOf(daily.value.goal), null, `${tag}: so it has no day scope`)
    const hd = tp.heroModel(daily, weigh, { now: morning })
    eq(`${hd.label}|${hd.value}|${hd.unit}|${hd.note}`, 'Latest|71.8|of 70 kg|1.8 kg to lose.', `${tag}: the head reads the last weigh-in`)
    eq(bt.rowReading(daily, weigh, { now: morning }), '71.8 of 70 kg', `${tag}: and so does the row`)
    const tl = bt.tileModel(daily, weigh, { now: morning })
    eq(`${tl.value}|${tl.unit}`, '71.8|kg', `${tag}: and the tile`)
    eq(tp.goalRowWords(daily), '70 kg', `${tag}: the goal row has no "a day"`)
    eq(tp.heroModel(daily, [], { now: morning }).value, null, `${tag}: nothing logged prints nothing`)
    // Once today is weighed, every surface reads today's figure.
    const today = [...weigh, { rkey: 'b', value: { date: '2026-10-18', value: 699 } }]
    const ht = tp.heroModel(daily, today, { now: morning })
    eq(`${ht.value}|${ht.note}`, '69.9|At or under 70 kg.', `${tag}: today's weigh-in under the target`)
    eq(deriveGoalStatus(daily, today, { now: morning }).met, true, `${tag}: and the engine agrees`)
    eq(bt.rowReading(daily, today, { now: morning }), '69.9 of 70 kg', `${tag}: the row too`)
  }
  // A climbing per-day target keeps its day, whatever writes it.
  const glasses = { ...T('Water'), value: { ...T('Water').value, goal: { ...T('Water').value.goal, direction: undefined } } }
  eq(tp.latestPerDay(glasses.value.goal), true, 'no direction climbs, so it is per day')
  eq(tp.goalRowWords(glasses), '8 glasses a day', 'and says so')

  // History's Edit can clear a note; a fresh log over a logged day keeps it.
  const pe = { mode: 'set', existing: 8 }
  eq(lg.numberWrite(T('Run'), pe, '2026-10-15', 8, '', { seededNote: true }).opts.note, '', 'an emptied note clears')
  eq(lg.numberWrite(T('Run'), pe, '2026-10-15', 8, '').opts.note, undefined, 'an unseen note is kept')

  // Asked in: paused check-ins do not ask; names never double "check-in".
  eq(tp.askedIn(T('Mood'), S.checkins.value.checkins).words, 'Evening check-in', 'the paused Mood check-in is left out')
  eq(tp.askedIn(T('Mood'), [{ id: 'm', name: 'Mood', trackers: [T('Mood').uri], paused: true }]).words, 'Mood check-in, paused', 'only a paused one says so')
  eq(tp.askedIn(T('Run'), [{ id: 'x', name: 'Morning check-in', trackers: [T('Run').uri] }]).words, 'Morning check-in', 'no "check-in check-in"')
  eq(tp.askedIn(T('Run'), [{ id: 'x', name: 'Morning', trackers: [T('Run').uri] }, { id: 'y', name: 'Evening', trackers: [T('Run').uri] }]).words, 'Morning and Evening', 'two by name')

  // Words.
  eq(tp.visibilityOf({ uri: 'at:space/did:plc:x/app.ethogram.personal/self/did:plc:x/app.ethogram.number/1', value: {} }).word, 'A private space', 'the space word (spec §7)')
  ok(/Sep/.test(tp.historyItems(T('Run'), E('Run'), { now }).find((x) => x.date < '2026-10-01')?.day || ''), 'an earlier month carries its month')
  eq(tp.historyItems(T('Run'), E('Run'), { now }).find((x) => x.date === '2026-10-15')?.day, 'Thu 15', 'this month does not')
  eq(lg.sheetHeading(T('Garden log'), E('Garden log'), { now, ctx }).title, 'Add a note to Garden log', 'a note sheet says so')
  eq(lg.sheetHeading(T('Mood'), E('Mood'), { now, ctx }).title, 'Rate Mood', 'a rating sheet rates')
  eq(lg.sheetHeading(T('Run'), E('Run'), { now, ctx }).title, 'Log Run', 'an amount logs')
  eq(tp.mainAction(T('Mood'), E('Mood'), null, { now }).main.label, 'Rate Mood', 'the foot rates too')
  const st = tp.mainAction(T('Stretch'), [], null, { now }).quick
  ok(st.label === 'Mark done' && st.pressed === false, `an undone yes/no offers Mark done: ${st.label}`)
  // A foot's name starts with the words it shows (WCAG 2.5.3, P7.3).
  eq(st.ariaLabel, 'Mark done: Stretch today', 'Mark done is named by its words first')
  const stDone = tp.mainAction(T('Stretch'), [{ rkey: 'd', value: { date: NOW_ISO.slice(0, 10), value: 1 } }], null, { now }).quick
  ok(stDone.label === 'Done' && stDone.ariaLabel === 'Done: Stretch today. Undo', `done says Done first: ${stDone.ariaLabel}`)
  eq(tp.mainAction(T('Reading'), E('Reading'), null, { now }).quick.ariaLabel, 'Add past session for Reading', 'Add past')
  eq(tp.mainAction(T('Strength'), E('Strength'), null, { now }).quick.ariaLabel, 'Same again: Thursday’s session', 'Same again')
  for (const n of ['Reading', 'Strength']) {
    // Two entries of a day differ by their time in a control's name ("Thu 15, 20:41").
    const names = tp.historyItems(T(n), E(n), { now }).map((x) => [x.day, x.at].filter(Boolean).join(', '))
    ok(new Set(names).size === names.length && names.every((x) => /, \d\d:\d\d$/.test(x)), `${n}'s entries have names of their own: ${names.slice(0, 4).join(' | ')}`)
  }
  eq(tp.historyItems(T('Run'), E('Run'), { now })[0].at, '', 'a number has one entry a day: no time')
  const conn = { ...T('Weight'), value: { ...T('Weight').value, connection: { collection: 'com.example.scale.reading' } } }
  ok(!/com\.example/.test(tp.mainAction(conn, [], null, { now }).reason + lg.refusalFor(conn)), 'a connected source is never an NSID')
  ok(/Bluesky posts/.test(lg.refusalFor({ ...conn, value: { ...conn.value, connection: { collection: 'app.bsky.feed.post' } } })), 'a known source by name')
  eq(lg.longDay('2026-10-17', 'en-GB'), 'Saturday 17 October', 'a long day in a locale')

  // The foot's quick pick follows the sum-goal rule: Run's "5 km" adds.
  const runPick = tp.mainAction(T('Run'), E('Run'), null, { ctx, now }).quick
  const pw2 = lg.presetWrite(T('Run'), runPick.preset)
  ok(pw2.opts.op === 'add' && pw2.value === 50 && /^Add 5 km to Run/.test(runPick.ariaLabel), `a summed goal's pick adds: ${JSON.stringify(pw2)} ${runPick.ariaLabel}`)
  eq(lg.presetWrite(T('Weight'), { value: 714, op: 'set' }).opts.op, 'set', 'a measurement pick sets')

  // Track this too drops what acts for the owner.
  const foreign = tp.foreignCopy({ name: 'X', share: { enabled: true, every: 1 }, engagement: 'mutuals', milestones: [{ id: 'a', title: 'Step', trackerUri: 'at://did:plc:o/app.ethogram.number/1', done: true }] })
  ok(!('share' in foreign) && !('engagement' in foreign) && !foreign.milestones[0].trackerUri && foreign.milestones[0].done === false && foreign.milestones[0].title === 'Step', `a foreign copy: ${JSON.stringify(foreign)}`)
})

await group('states and loose ends (P6.18)', async () => {
  // A connected count reads as a count: totals, never a measurement's average
  // (data-map §2.13), and one record is singular.
  const fc = await buildFixture(undefined, now, { variant: 'connected' })
  const C = fc.snapshot
  const posts = C.trackers.find((t) => t.value.name === 'Posts')
  const pe = C.entriesByTracker[posts.uri] || []
  const ws = tp.weekStats(posts, pe, now)
  eq(ws.map((r) => r.label).join(','), 'Total,Best day,Days logged', 'a connected count totals its week')
  eq(ws[0].value, '12 posts', 'its week, in posts')
  eq(tp.monthModel(posts, pe, now, now).meta, '20 posts · 11 days', 'its month adds up too')
  const one = [{ value: { date: '2026-10-18', value: 1, auto: true } }]
  eq(tp.weekStats(posts, one, now)[0].value, '1 post', 'one post, singular (week)')
  eq(tp.weekStats(posts, one, now)[1].value, '1 post', 'one post, singular (best day)')
  eq(tp.monthModel(posts, one, now, now).meta, '1 post · 1 day', 'one post, singular (month)')
  eq(tp.historyItems(posts, one, { now })[0].reading, '1 post', 'one post, singular (history)')
  const h = tp.heroModel(posts, one, { now, ctx })
  eq(`${h.value} ${h.unit} · ${h.note}`, '1 post · 1 post this week.', 'one post, singular (the head)')
  // A tracker that can never be asked has no "Asked in" row.
  ok(tp.askedIn(posts, C.checkins?.value?.checkins || []).never === true, 'one that logs itself is never asked')
  ok(tp.askedIn({ uri: 'at:space/did:plc:x/app.ethogram.personal/self/did:plc:x/app.ethogram.number/1', substrate: 'number', value: {} }, []).never === true, 'nor one in a space')
  ok(tp.askedIn(T('Reading'), S.checkins.value.checkins).never === false, 'one that could be is')

  // A list's entries by how it is logged: notes, a journal's entries, picks.
  const fj = await buildFixture(undefined, now, { variant: 'journal' })
  const J = fj.snapshot
  const sky = J.trackers.find((t) => t.value.name === 'Sky')
  const se = J.entriesByTracker[sky.uri] || []
  const hs = tp.heroModel(sky, se, { now })
  ok(hs.unit === 'picks' && /^Last pick /.test(hs.note), `a pick-a-word list says picks: ${hs.unit} · ${hs.note}`)
  ok(/picks$/.test(tp.monthModel(sky, se, now, now).meta), 'and so does its month')
  ok(/^Last pick /.test(bt.rowReading(sky, se, { now })), 'and its row')
  ok(/picks this week$/.test(bt.tileModel(sky, se, { now }).meta), 'and its tile')
  eq(tp.heroModel(T('Garden log'), E('Garden log'), { now }).unit, 'notes', 'a note list still says notes')
  const journal = { ...T('Garden log'), value: { ...T('Garden log').value, inputMethod: 'composer' } }
  eq(tp.heroModel(journal, [], { now }).note, 'No entries yet.', 'a journal says entries')
  eq(tp.listWords({ substrate: 'list', value: { inputMethod: 'choice' } }).none, 'Nothing picked yet.', 'nothing picked')

  // Folders: an empty folder keeps its heading on the list (where it is edited), never on the board.
  const folders = [
    ...S.folders,
    { uri: 'at://did:plc:x/app.ethogram.folder/empty', value: { name: 'Later', members: [] } },
    { uri: 'at://did:plc:x/app.ethogram.folder/old', value: { name: 'Old', members: [`${T('Run').uri}-archived`] } },
  ]
  const withArchived = [...S.trackers.filter((t) => t.value.name !== 'Weight'), { uri: `${T('Run').uri}-archived`, substrate: 'number', value: { name: 'Old run', archivedAt: '2026-10-01T00:00:00Z' } }]
  const board = bg.folderGroups(withArchived, folders)
  ok(!board.some((g) => g.title === 'Later' || g.title === 'Old'), 'the board leaves empty folders out')
  const list = bg.folderGroups(withArchived, folders, { withEmpty: true })
  const later = list.find((g) => g.title === 'Later')
  ok(later && later.trackers.length === 0 && later.empty === 'Nothing in it yet.', `an empty folder keeps its place: ${JSON.stringify(later)}`)
  eq(list.find((g) => g.title === 'Old')?.empty, 'Its trackers are archived.', 'one holding only archived trackers says so')
  eq(list.map((g) => g.title).join(','), 'Body,Home,Later,Old', 'in folder order')
  eq(later?.meta, '', 'an empty folder carries no meta (no "Empty")')
  // An area holding only challenges (D-27) counts them and says it has no trackers yet.
  const chal = (k) => `at://did/app.ethogram.challenge/${k}`
  const chalArea = (members) => ({ uri: 'at://did:plc:x/app.ethogram.folder/chal', value: { name: 'Together', members } })
  const oneChal = bg.folderGroups(S.trackers, [...S.folders, chalArea([chal('x')])], { withEmpty: true }).find((g) => g.title === 'Together')
  ok(oneChal && oneChal.meta === '1 challenge' && oneChal.empty === 'No trackers in it yet.' && oneChal.trackers.length === 0, `a challenge-only area: ${JSON.stringify(oneChal && { meta: oneChal.meta, empty: oneChal.empty, n: oneChal.trackers.length })}`)
  eq(bg.folderGroups(S.trackers, [...S.folders, chalArea([chal('x'), chal('y')])], { withEmpty: true }).find((g) => g.title === 'Together')?.meta, '2 challenges', 'two challenges counted')
  const chalOld = bg.folderGroups(withArchived, [...S.folders, chalArea([chal('x'), `${T('Run').uri}-archived`])], { withEmpty: true }).find((g) => g.title === 'Together')
  ok(chalOld && chalOld.meta === '1 challenge' && chalOld.empty === 'Its trackers are archived.', `a challenge and an archived tracker: ${JSON.stringify(chalOld && { meta: chalOld.meta, empty: chalOld.empty })}`)
  ok(!bg.folderGroups(S.trackers, [...S.folders, chalArea([chal('x')])]).some((g) => g.title === 'Together'), 'the board leaves a challenge-only area out')
  const loose = bg.folderGroups([...S.trackers, { uri: 'at://did:plc:x/app.ethogram.number/loose', substrate: 'number', value: { name: 'Loose' } }], folders, { withEmpty: true })
  ok(loose[loose.length - 1].kind === 'none' && loose[loose.length - 1].title === 'In no area', 'In no area stays last')
  eq(bg.folderGroups(S.trackers, [], { withEmpty: true })[0].title, null, 'no folders: one untitled group')
  const twice = [...S.folders, { uri: 'at://did:plc:x/app.ethogram.folder/mind', value: { name: 'Mind', members: [T('Meditate').uri, T('Mood').uri] } }]
  eq(bg.countTrackers(bg.folderGroups(S.trackers, twice)), S.trackers.filter((t) => !t.value.archivedAt).length, 'a tracker in two folders counts once')
  // The folder sheet keeps what it didn't offer, and moves one place at a time.
  const pickList = bg.folderPickList([...S.trackers, { uri: 'at:space/did:plc:x/app.ethogram.personal/self/did:plc:x/app.ethogram.number/9', space: 's', value: { name: 'Pulse' } }])
  ok(!pickList.some((t) => t.value.name === 'Pulse') && !pickList.some((t) => t.value.archivedAt), 'a folder offers public, live trackers only')
  eq(bg.folderMembersToSave(['c1', 'a', 'chal', 'b'], ['b', 'a', 'n'], ['a', 'b', 'n']).join(','), 'b,a,n,c1,chal', 'chosen first in order, then what it held unlisted')
  eq(bg.folderMembersToSave([], ['a', 'a', ''], ['a']).join(','), 'a', 'no repeats, no blanks')
  eq(bg.moveMember(['a', 'b', 'c'], 'c', -1).join(','), 'a,c,b', 'up one')
  const same = ['a', 'b']
  ok(bg.moveMember(same, 'a', -1) === same, 'at an end it stays')
  // Areas (D-27): the list's and the board's words, and a nameless one.
  eq(bg.folderGroups(S.trackers, [{ uri: 'at://did:plc:x/app.ethogram.folder/anon', value: { members: [T('Run').uri] } }])[0].title, 'Area', 'a nameless area reads Area')
  // A record of yours the store doesn't hold: an absence proves something only after a whole load.
  const ms = tp.missingState
  eq(ms({ status: 'loading' }), 'wait', 'the first load in flight: wait')
  eq(ms({ status: 'error' }, true), 'failed', 'a failed first load with nothing kept: Try again')
  eq(ms({ status: 'error' }, false), 'offline', 'and offline it waits for the connection')
  eq(ms({ status: 'ready', loadedAt: null, settledAt: null }, true), 'wait', 'a snapshot, its load still out: wait')
  eq(ms({ status: 'ready', loadedAt: null, settledAt: 5 }, true), 'failed', 'a snapshot whose load failed: not gone, Try again')
  eq(ms({ status: 'ready', loadedAt: null, settledAt: null }, false), 'offline', 'a snapshot, offline: needs a connection')
  eq(ms({ status: 'ready', loadedAt: 4, settledAt: 5 }, false), 'gone', 'a whole load came back without it: gone')
  // Someone else's record whose read threw: an answer of no is missing, no answer is a retry.
  const rf = tp.remoteReadFailure
  const httpErr = (status) => Object.assign(new Error(`getRecord ${status}`), { status })
  eq(rf(httpErr(400)), 'missing', 'the PDS has no such record (400)')
  eq(rf(Object.assign(httpErr(404), { code: 'RecordNotFound' })), 'missing', 'or a 404 that says so')
  eq(rf(httpErr(404)), 'failed', 'a 404 that doesn’t is a server in front of it: Try again')
  eq(rf(httpErr(502)), 'failed', 'its PDS erring: Try again')
  eq(rf(new Error('PLC directory lookup failed: HTTP 404')), 'missing', 'no such account in the PLC directory')
  eq(rf(new Error('PLC directory lookup failed: HTTP 410')), 'missing', 'a tombstoned account')
  eq(rf(new Error('PLC directory lookup failed: HTTP 503')), 'failed', 'the PLC directory down: Try again')
  eq(rf(new Error('Failed to resolve handle old.example.com: HTTP 400')), 'missing', 'a handle that no longer resolves')
  eq(rf(new Error('Unsupported DID method: did:key:z6Mk')), 'missing', 'a DID this app can’t resolve')
  eq(rf(new Error('No PDS endpoint found for did:plc:x (did:plc:x)')), 'missing', 'a DID with no PDS')
  eq(rf(new TypeError('Failed to fetch')), 'failed', 'a network error: Try again')
  eq(rf(new SyntaxError('Unexpected token <')), 'failed', 'an answer that isn’t JSON: Try again')
  // A tracker with nothing logged: the month says nothing (the head and the history do).
  eq(tp.monthModel(T('Run'), [], now, now).meta, '', 'nothing ever logged: no month words')
  eq(tp.monthModel(T('Run'), [{ value: { date: '2026-09-02', value: 50 } }], now, now).meta, 'Nothing yet', 'an empty month of a tracker with history still says so')
})

/* ===================================================================== units (P8.1) */

// Units (D-24, D-25): the shared helpers over utils/figures.js, then a
// measured Run read through every figure its page prints. Each block pins
// the viewer (the Node default is the machine's region) and clears it after.
const U = await import('../src/utils/units.js')
const FG = await import('../src/utils/figures.js')
const H = await import('../src/utils/figureHelpers.js')
const R = await import('../src/utils/readings.js')
const GT = await import('../src/utils/goalText.js')
const EA = await import('../src/utils/entryActions.js')
const DS = await import('../src/utils/dataset.js')
const ME = 'did:plc:me'
const THEM = 'did:plc:them'
function viewing(system, did, fn) {
  U.setUnitsViewer({ system, did })
  try {
    return fn()
  } finally {
    U.setUnitsViewer({ system: null, did: null })
  }
}
const RUN_GOAL = { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 20000000, period: 'week', scope: 'current', cadence: { frequency: 'weekly' } }
const mRun = (extra = {}, did = ME) => ({
  uri: `at://${did}/app.ethogram.number/run`,
  substrate: 'number',
  value: { name: 'Run', inputMethod: 'value', dimension: 'distance', unit: 'm', scale: 3, goal: RUN_GOAL, ...extra },
})
// The fixture's km entries (scale 1) in metres at scale 3: 6.1 km is 6,100,000.
const runEntries = E('Run').map((e) => ({ ...e, value: { ...e.value, value: e.value.value * 100000 } }))
const mass = (extra = {}) => ({ uri: `at://${ME}/app.ethogram.number/w`, substrate: 'number', value: { inputMethod: 'value', dimension: 'mass', unit: 'g', scale: 1, ...extra } })
const temp = { uri: `at://${ME}/app.ethogram.number/t`, substrate: 'number', value: { inputMethod: 'value', dimension: 'temperature', unit: '°C', scale: 2 } }
const lifts = {
  uri: `at://${ME}/app.ethogram.dataset/lifts`,
  substrate: 'dataset',
  value: {
    name: 'Lifts',
    inputMethod: 'form',
    fields: [
      { key: 'sets', label: 'Sets', type: 'number', scale: 0 },
      { key: 'reps', label: 'Reps', type: 'number', scale: 0 },
      { key: 'weight', label: 'Weight', type: 'number', dimension: 'mass', unit: 'g', scale: 1 },
    ],
    rollups: [{ key: 'volume', label: 'Volume', expr: 'sets * reps * weight', dimension: 'mass', unit: 'g', scale: 0 }],
  },
}
const glasses = { uri: `at://${ME}/app.ethogram.number/g`, substrate: 'number', value: { inputMethod: 'value', unit: 'glasses', scale: 0, goal: { type: 'reach', targetValue: 8 } } }

await group('figureHelpers: measuredOf and measuredChange', () => {
  viewing('metric', ME, () => {
    eq(H.measuredOf(mRun(), 14100, 20000), '14.10 of 20 km', 'metric: a running figure of a trimmed target')
    eq(H.measuredOf(glasses, 5, 8), null, 'free text: null, the caller keeps its own words')
    const c = H.measuredChange(mRun(), 14100, 20000)
    ok(c && c.zero === false && c.sign === '+' && c.text === '5.90 km' && Math.abs(c.display - 5.9) < 1e-9, `a change up: ${JSON.stringify(c)}`)
    const down = H.measuredChange(mRun(), 20000, 14100)
    ok(down.sign === '−' && down.text === '5.90 km', `a change down signs with U+2212: ${JSON.stringify(down)}`)
    ok(H.measuredChange(mass(), 82400, 82420).zero === true, 'a 20 g change reads 0.0 kg: zero')
    ok(H.measuredChange(mass(), 82400, 82400).zero === true, 'no change: zero')
    eq(H.measuredChange(glasses, 1, 2), null, 'free text: null')
    eq(H.measuredChange(temp, 20, 21).text, '1.0 °C', 'a degree up in °C')
  })
  viewing('imperial', ME, () => {
    eq(H.measuredOf(mRun(), 14100, 20000), '8.76 of 12.43 mi', 'imperial: miles')
    // A °F change is a difference of display numbers (1 °C is 1.8 °F, never 33.8 °F).
    const f = H.measuredChange(temp, 20, 21)
    ok(f.text === '1.8 °F' && f.sign === '+' && !f.zero, `a degree up in °F: ${JSON.stringify(f)}`)
    eq(H.measuredChange(temp, 21, 20).sign, '−', 'and down')
  })
  // Whose units (D-25): the owner reads their pin, everyone else its counterpart.
  const pinned = mRun({ unitOverride: 'mi' })
  viewing('metric', ME, () => eq(H.measuredOf(pinned, 14100, 20000), '8.76 of 12.43 mi', 'the owner reads their pin on metric'))
  viewing('metric', THEM, () => eq(H.measuredOf(pinned, 14100, 20000), '14.10 of 20 km', 'someone else on metric reads its counterpart'))
  viewing('imperial', THEM, () => eq(H.measuredOf(pinned, 14100, 20000), '8.76 of 12.43 mi', 'someone else on imperial reads miles'))
  viewing('imperial', ME, () => eq(H.measuredOf(mRun({ unitOverride: 'km' }), 14100, 20000), '14.10 of 20 km', 'a km pin on imperial, for its owner'))
  eq(H.measuredOf(mRun(), 14100, 20000, { system: 'metric', owner: false }), '14.10 of 20 km', 'opts override the viewer')
})

await group('figureHelpers: feed items, goal figures, typed figures', () => {
  // A feed item: its tracker record when it has one, else a spec under the tracker's uri.
  const rec = mRun()
  ok(H.itemTracker({ tracker: rec, value: 5 }) === rec, 'an item with its tracker record reads the record')
  const spec = H.itemTracker({ trackerUri: rec.uri, uri: 'at://x/entry/1', value: 6100000, inputMethod: 'value', unit: 'm', scale: 3, dimension: 'distance', unitOverride: 'mi' })
  ok(spec.uri === rec.uri && spec.value.dimension === 'distance' && spec.value.unitOverride === 'mi' && spec.value.scale === 3, `a spec under the tracker's uri: ${JSON.stringify(spec)}`)
  viewing('metric', THEM, () => eq(FG.measuredFigureStored(spec, 6100000), '6.10 km', "someone else's pinned item reads its counterpart"))
  viewing('metric', ME, () => eq(FG.measuredFigureStored(spec, 6100000), '3.79 mi', 'its owner reads the pin'))
  const free = H.itemTracker({ trackerUri: 'at://x/n/1', value: 3, unit: 'glasses' })
  ok(free.value.unit === 'glasses' && free.value.scale === 0 && !FG.isMeasured(free), 'a free-text item is not measured')

  // Which goal figures convert.
  ok(H.goalFigureOpts(mRun()) && Object.keys(H.goalFigureOpts(mRun())).length === 0, 'a reach on a measured amount: {}')
  eq(H.goalFigureOpts(mRun({ goal: { type: 'streak', cadence: { frequency: 'daily' } } })), null, 'a streak: null')
  eq(H.goalFigureOpts(glasses), null, 'free text: null')
  eq(H.goalFigureOpts(lifts, { type: 'reach', basis: 'count', targetValue: 3 }), null, 'a count of rows: null')
  eq(JSON.stringify(H.goalFigureOpts(lifts, { type: 'reach', basis: 'field', key: 'weight' })), '{"field":"weight"}', 'a measured column')
  eq(H.goalFigureOpts(lifts, { type: 'reach', basis: 'field', key: 'reps' }), null, 'an unmeasured column: null')
  eq(JSON.stringify(H.goalFigureOpts(lifts, { type: 'limit', basis: 'rollup', key: 'volume' })), '{"field":{"rollup":"volume"}}', 'a measured rollup')
  eq(H.goalFigureOpts(mRun({ goal: undefined })), null, 'no goal: null')
  eq(JSON.stringify(H.statusFigureOpts(mRun(), { type: 'reach', unit: 'm' })), '{}', 'a reach status converts')
  eq(H.statusFigureOpts(mRun(), { type: 'streak' }), null, 'a streak status: null')
  eq(H.statusFigureOpts(mRun({ goal: { type: 'limit', targetValue: 0 } }), { type: 'limit', unit: 'days' }), null, 'days clean: null')
  eq(H.statusFigureOpts(mRun(), { type: 'reach', unit: '%' }), null, 'a percentage: null')
  eq(H.statusFigureOpts(mRun(), null), null, 'no status: null')

  // The scale a goal is stored at (trackerSettings.js#goalScaleOf's rule).
  eq(H.goalStoredScale(mRun(), RUN_GOAL), 3, "the tracker's scale")
  eq(H.goalStoredScale(lifts, { basis: 'field', key: 'weight' }), 1, "a column's")
  eq(H.goalStoredScale(lifts, { basis: 'rollup', key: 'volume' }), 0, 'a rollup at 0')
  eq(H.goalStoredScale(lifts, { basis: 'count' }), 0, 'a count at 0')

  // A rollup goal is stored at scale 0 (grams), whatever the dimension's scale.
  const vol = { type: 'reach', basis: 'rollup', key: 'volume', aggregation: 'sum', targetValue: 10000000 }
  viewing('metric', ME, () => {
    eq(H.goalFigure(mRun(), RUN_GOAL, 20000000, { trim: true }), '20 km', 'a goal figure, trimmed')
    eq(H.goalFigure(glasses, glasses.value.goal, 8), null, 'free text: null')
    eq(H.goalFigure(lifts, vol, 10000000, { trim: true }), '10,000 kg', 'a rollup goal at scale 0: 10,000,000 g is 10,000 kg')
    eq(H.goalFigure(lifts, { type: 'reach', basis: 'field', key: 'weight', targetValue: 1000000 }, 1000000), '100.0 kg', 'a column goal at its scale (100,000 g at scale 1)')
    eq(H.goalTyped(mRun(), RUN_GOAL, 20), 20000000, '20 km typed stores 20,000,000')
    eq(H.goalTyped(lifts, vol, 10000), 10000000, '10,000 kg on a rollup stores grams at scale 0')
    eq(H.goalTyped(mRun(), RUN_GOAL, ''), null, 'nothing typed: null')
    eq(H.goalTyped(glasses, glasses.value.goal, 8), null, 'free text: null')
  })
  viewing('imperial', ME, () => {
    eq(H.goalFigure(mRun(), RUN_GOAL, 20000000, { trim: true }), '12.43 mi', 'imperial: miles')
    eq(H.goalFigure(lifts, vol, 10000000, { trim: true }), '22,046.2 lb', 'a rollup goal in pounds')
    ok(Math.abs(H.goalTyped(mRun(), RUN_GOAL, 12.4274238447) - 20000000) <= 1, '12.43 mi typed stores 20 km in metres')
  })

  // Typed figures.
  viewing('metric', ME, () => {
    eq(H.inputText(mRun(), 1650.123), '1650.12', 'ungrouped, at the unit places')
    eq(H.inputText(mRun(), 3.1), '3.1', 'no trailing zeros')
    eq(H.inputText(mRun(), ''), '', 'nothing: empty')
    eq(H.inputText(mRun(), null), '', 'null: empty')
    eq(H.typedToStored(mRun(), 5.23, { seeds: [{ stored: 5230400 }] }), 5230400, 'a seed read and saved unchanged keeps its stored figure')
    eq(H.typedToStored(mRun(), 5.24, { seeds: [{ stored: 5230400 }] }), 5240000, 'a changed figure stores what was typed')
    eq(H.typedToStored(mRun(), 5.24), 5240000, 'no seeds')
    eq(H.typedToStored(mRun(), ''), null, 'nothing typed: null')
    eq(H.typedToStored(mRun(), 2, { seeds: [{ stored: 'x' }, { stored: 1999000, display: 2 }] }), 1999000, 'a seed with its own display')
    eq(H.storedDelta(mRun(), 0.5), 500000, 'an add of 0.5 km')
  })
  viewing('imperial', ME, () => {
    eq(H.typedToStored(mRun(), 3.25, { seeds: [{ stored: 5230000 }] }), 5230000, '5230 m read as 3.25 mi and saved unchanged stays 5230 m')
    eq(H.typedToStored(mRun(), 3.25), 5230368, 'typed fresh, 3.25 mi is 5230.368 m')
    eq(H.storedDelta(temp, 1.8), 100, 'an add of 1.8 °F is 1 °C, not an absolute 1.8 °F')
    eq(H.typedToStored(temp, 68), 2000, '68 °F typed stores 20 °C')
    // Picks: "+1 °F" (0.56 °C more) adds a degree, "68 °F" sets one.
    const bath = (goal) => ({ ...temp, value: { ...temp.value, name: 'Bath', goal, presets: [{ id: 'a', value: 56, op: 'add' }, { id: 'b', value: 2000, op: 'set' }] } })
    const picks = (t) => lg.amountPlan(t, [], '2026-10-18', { now }).picks.map((p) => [p.value, p.label, p.stored])
    const foot = (t, i) => lg.presetWrite(t, t.value.presets[i])
    const same = (a, b, what) => eq(JSON.stringify(a), JSON.stringify(b), what)
    same([foot(bath(), 0), foot(bath(), 1)].map((w) => [w.opts.op, w.value]), [['add', 56], ['set', 2000]], 'the foot writes each as it is kept')
    same(picks(bath()), [[1, '1 °F', -1722], [68, '68 °F', 2000]], 'the sheet that sets the day reads them, and sets 1 °F or 68 °F')
    const sum = bath({ type: 'reach', aggregation: 'sum', targetValue: 100000, period: 'week' })
    same(picks(sum).slice(0, 2), [[1, '1 °F', 56], [68, '68 °F', 3778]], 'the sheet that adds to the day adds a difference for both')
    same([foot(sum, 0).value, foot(sum, 1).value], [56, 3778], 'and the foot does as the sheet')
    const adding = lg.amountPlan(sum, [], '2026-10-18', { now })
    eq(lg.numberWrite(sum, adding, '2026-10-18', 1).value, 56, 'a degree picked is a degree added')
    eq(lg.amountPlan(sum, [{ rkey: 'd', value: { date: '2026-10-16', value: 2000 } }], '2026-10-17', { now }).initialStored, 3778, 'so is the last figure it starts on')
    const far = mRun({ presets: [{ id: 'a', value: 1609344, op: 'add' }, { id: 'b', value: 8046720, op: 'set' }] })
    same([foot(far, 0).value, foot(far, 1).value, picks(far).slice(0, 2)], [1609344, 8046720, [[1, '1 mi', 1609344], [5, '5 mi', 8046720]]], 'miles start at 0 as kilometres do: as they were')
  })
  eq(H.storedDelta(glasses, 2), 2, 'free text: the plain difference')
  eq(H.typedToStored(glasses, 3, { seeds: [{ stored: 3 }] }), 3, 'free text: as typed')
})

await group('a measured Run: readings, the page, goals and words', () => {
  const run = mRun()
  const es = runEntries
  viewing('metric', ME, () => {
    eq(R.trackerReading(run, es, now), '14.10 of 20 km', 'the reading (km at two places)')
    const h = tp.heroModel(run, es, { now, ctx })
    eq(`${h.label}|${h.value}|${h.unit}|${h.note}`, 'This week|14.10|of 20 km|5.90 km to go this week.', 'the head')
    ok(h.progress && h.progress.value === 14100 && h.progress.max === 20000, `the bar stays in record numbers: ${JSON.stringify(h.progress)}`)
    eq(tp.monthModel(run, es, now, now).meta, '47.60 km · 7 days', 'the month total')
    eq(tp.weekStats(run, es, now).map((r) => r.value).join(' | '), '14.10 km | 8.00 km | 2 of 7', 'the week: total, best day, days logged')
    eq(
      tp.historyItems(run, es, { now, limit: 2 }).map((x) => `${x.day} ${x.reading}`).join(' | '),
      'Yesterday 6.10 km | Thu 15 8.00 km',
      'history',
    )
    eq(EA.readingOf(run, es[es.length - 1]), '6.10 km', 'an entry read up close')
    eq(R.figureFor(run, es[es.length - 1]), '6.10 km', 'one entry figure')
    const st = deriveGoalStatus(run, es, { now })
    ok(st.label === '14.10 / 20 km' && st.unit === 'm' && st.current === 14100 && st.target === 20000, `the goal: a measured label, record numbers and unit: ${JSON.stringify(st)}`)
    eq(GT.goalClause(run), 'goal 20 km a week', 'the goal clause')
    eq(tp.goalRowWords(run), '20 km a week', 'the goal row')
    eq(GT.goalWords(run), 'Reach 20 km · in total · every week', 'the goal in a settings row')
    const posts = { uri: 'at://did:plc:me/app.ethogram.number/p', substrate: 'number', value: { name: 'Posts', inputMethod: 'value', unit: 'posts', scale: 0, connection: { collection: 'app.bsky.feed.post', metric: 'count' } } }
    eq(GT.goalWords(posts, { type: 'reach', aggregation: 'sum', period: 'week', targetValue: 1 }), 'Reach 1 post · in total · every week', 'one post')
    eq(GT.goalWords(posts, { type: 'range', min: 1, max: 1000 }), `Between 1 post and ${(1000).toLocaleString()} posts`, 'from one post')
    eq(GT.specLine(run, { goal: false }), 'Number · an amount · km', 'the spec line names the reader’s unit')
    const sum = R.runningTotal(run, es, '2026-10-17', now)
    eq(sum.text, '14.10 of 20 this week', 'a running total keeps its unitless shape')
    const solo = R.soloFigure(run, es, now)
    eq(`${solo.fig} ${solo.sub}`, '14.10 of 20 km this week', 'a solo head')
    // The foot: an unlabelled pick reads in the reader's units, a written label never changes.
    const picks = [{ id: 'a', value: 5000000, op: 'set' }]
    eq(tp.mainAction(mRun({ presets: picks }), es, null, { now }).quick.label, '5 km', 'an unlabelled pick')
    eq(tp.mainAction(mRun({ presets: [{ id: 'b', value: 500000, op: 'add' }] }), es, null, { now }).quick.label, '+0.5 km', 'an add pick')
    eq(tp.mainAction(mRun({ presets: [{ id: 'c', label: '5 km loop', value: 5000000, op: 'set' }] }), es, null, { now }).quick.label, '5 km loop', 'a written label stays')
    // Open: a latest reading and its month, a limit and a range.
    const w = mass({ name: 'Weight' })
    const we = E('Weight').map((e) => ({ ...e, value: { ...e.value, value: e.value.value * 1000 } }))
    const hw = tp.heroModel(w, we, { now })
    eq(`${hw.label}|${hw.value}|${hw.unit}`, 'Latest|71.4|kg', 'a reading: the latest, bare, the unit beside it')
    eq(hw.note, '−0.6 kg this month.', 'its month (as the free-text Weight reads)')
    eq(tp.weekStats(w, we, now)[1].value, '71.4 to 71.9 kg', 'lowest to highest')
    eq(tp.monthModel(w, we, now, now).meta, 'Average 71.9 kg · 18 days', 'the month’s average')
    eq(R.trackerReading(w, we, now), '71.4 kg today', 'its reading')
    eq(tp.weekStats(w, we, now)[0].value, R.weekNumberFigures(w, we, weekWindowOf(now), now).mean, 'the week’s average is the figures’ mean')
    const lim = mRun({ goal: { type: 'limit', targetValue: 10000000, cadence: { frequency: 'weekly' } } })
    const hl = tp.heroModel(lim, es, { now })
    eq(`${hl.value}|${hl.unit}|${hl.note}`, '14.10|of 10 km|Over by 4.10 km this week.', 'a limit over')
    const rng = mRun({ goal: { type: 'range', min: 5000000, max: 7000000 } })
    const hr = tp.heroModel(rng, es, { now })
    eq(`${hr.value}|${hr.unit}`, '6.10|km', 'a range: the latest and the unit')
    eq(deriveGoalStatus(rng, es, { now }).label, '6.10 km (5–7)', 'a range label')
    const down = mRun({ goal: { type: 'reach', aggregation: 'latest', direction: 'decrease', targetValue: 5000000 } })
    eq(tp.heroModel(down, es, { now }).note, '1.10 km to lose.', 'a reading to come down to')
    eq(tp.heroModel(mRun({ goal: { type: 'streak', cadence: { frequency: 'daily' } } }), [...es, { value: { date: '2026-10-18', value: 3000000 } }], { now }).note, '3.00 km today.', 'a streak notes today')
  })
  viewing('imperial', ME, () => {
    eq(R.trackerReading(run, es, now), '8.76 of 12.43 mi', 'the reading in miles')
    const h = tp.heroModel(run, es, { now, ctx })
    eq(`${h.value}|${h.unit}|${h.note}`, '8.76|of 12.43 mi|3.67 mi to go this week.', 'the head in miles')
    eq(tp.monthModel(run, es, now, now).meta, '29.58 mi · 7 days', 'the month in miles')
    eq(tp.historyItems(run, es, { now, limit: 1 })[0].reading, '3.79 mi', 'history in miles')
    eq(GT.goalClause(run), 'goal 12.43 mi a week', 'the goal clause in miles')
    eq(deriveGoalStatus(run, es, { now }).label, '8.76 / 12.43 mi', 'the goal label in miles')
    eq(tp.mainAction(mRun({ presets: [{ id: 'a', value: 5000000, op: 'set' }] }), es, null, { now }).quick.label, '3.11 mi', 'a pick in miles')
    eq(GT.specLine(run, { goal: false }), 'Number · an amount · mi', 'the spec line in miles')
    const w = mass({ name: 'Weight' })
    const we = E('Weight').map((e) => ({ ...e, value: { ...e.value, value: e.value.value * 1000 } }))
    const hw = tp.heroModel(w, we, { now })
    eq(`${hw.value}|${hw.unit}|${hw.note}`, '157.4|lb|−1.3 lb this month.', 'a reading in pounds, its change a difference of pounds')
  })
  // The owner's pin: the owner reads it, someone else its counterpart.
  const pinned = mRun({ unitOverride: 'mi' })
  viewing('metric', ME, () => {
    eq(tp.heroModel(pinned, es, { now, ctx }).unit, 'of 12.43 mi', 'the owner reads their pin')
    eq(GT.goalClause(pinned), 'goal 12.43 mi a week', 'and their goal in it')
  })
  viewing('metric', THEM, () => {
    const theirs = { ...pinned }
    eq(tp.heroModel(theirs, es, { now, ctx }).unit, 'of 20 km', 'someone else on metric reads kilometres')
    eq(R.trackerReading(theirs, es, now), '14.10 of 20 km', 'and its reading')
  })
  // Track this too drops the owner's pins; Duplicate (copyTracker) keeps them.
  const copy = tp.foreignCopy({ ...pinned.value, fields: [{ key: 'w', dimension: 'mass', unitOverride: 'oz', unit: 'g', scale: 1 }, { key: 'n', type: 'text' }] })
  ok(!('unitOverride' in copy) && copy.dimension === 'distance' && copy.unit === 'm' && copy.scale === 3, `a foreign copy drops the pin, keeps the measure: ${JSON.stringify(copy)}`)
  ok(!('unitOverride' in copy.fields[0]) && copy.fields[0].dimension === 'mass' && copy.fields[1].key === 'n', 'and every column’s pin')
  const plain = tp.foreignCopy({ name: 'X', fields: [{ key: 'a' }] })
  ok(plain.fields[0].key === 'a' && Object.keys(plain).join(',') === 'name,fields', 'a copy with no pins is untouched')
  // P8.3: Track this too drops each column's own visibility (the copy starts
  // at the copier's defaults, as the tracker's visibility does, D-20);
  // Duplicate (copyTracker of your own) keeps it.
  const cols = [
    { key: 'distance', label: 'Distance', type: 'number', unit: 'km', scale: 1 },
    { key: 'hr', label: 'Heart rate', type: 'number', scale: 0, visibility: 'private' },
    { key: 'cal', label: 'Calories', type: 'number', scale: 0, visibility: 'unlisted', unitOverride: 'kcal' },
  ]
  const rideRec = { name: 'Ride', inputMethod: 'form', visibility: 'public', fields: cols, rollups: [{ key: 'effort', label: 'Effort', expr: 'hr * 2' }], metrics: [{ key: 'hr', basis: 'field', field: 'hr', aggregation: 'mean', period: 'week' }] }
  const rc = tp.foreignCopy(rideRec)
  ok(rc.fields.every((x) => !('visibility' in x)), `a foreign copy drops column visibility: ${JSON.stringify(rc.fields)}`)
  ok(JSON.stringify(rc.fields) === JSON.stringify([cols[0], { key: 'hr', label: 'Heart rate', type: 'number', scale: 0 }, { key: 'cal', label: 'Calories', type: 'number', scale: 0 }]), '…and keeps every other key of each column (the pin goes as before)')
  ok(rc.fields[0] === cols[0], 'a column with neither is the same column')
  ok(rc.rollups === rideRec.rollups && rc.metrics === rideRec.metrics && rc.visibility === 'public' && rc.name === 'Ride', 'everything else as today')
  ok(cols[1].visibility === 'private' && cols[2].visibility === 'unlisted', 'the record copied from is untouched')
  const unmarked = { name: 'Lifts', fields: [{ key: 'reps' }, { key: 'kg' }] }
  ok(tp.foreignCopy(unmarked).fields === unmarked.fields, 'a form with no column visibility keeps its columns as they are')
  ok(!('fields' in tp.foreignCopy({ name: 'Run', unit: 'km' })), 'a record with no columns gains none')
})

await group('a measured column and free text untouched', () => {
  viewing('metric', ME, () => {
    // Free text still prints exactly as before.
    eq(R.trackerReading(T('Run'), E('Run'), now), '14.1 of 20 km', 'a free-text Run reads as before')
    eq(GT.goalClause(T('Run')), 'goal 20 km a week', 'and its goal')
    eq(EA.readingOf(T('Weight'), E('Weight').at(-1)), '71.4 kg', 'a free-text reading up close')
  })
  viewing('imperial', ME, () => {
    eq(R.trackerReading(T('Run'), E('Run'), now), '14.1 of 20 km', 'free text never converts, on imperial too')
    eq(tp.historyItems(T('Strength'), E('Strength'), { now, limit: 1 })[0].reading, 'Bench 5×5 · 55 kg', 'a free-text column too')
  })
  // A feed item read through itemTracker.
  viewing('imperial', THEM, () => {
    eq(R.itemReading({ substrate: 'number', inputMethod: 'value', value: 6100000, unit: 'm', scale: 3, dimension: 'distance', trackerUri: mRun().uri }), '3.79 mi', "someone else's feed item in the viewer's units")
    eq(R.itemReading({ substrate: 'number', inputMethod: 'value', value: 61, unit: 'km', scale: 1 }), '6.1 km', 'a free-text feed item as before')
  })
})

// What the metrics read at the fixture's moment: `label: figure|unit|note|reading|subNote|bar`.
const METRIC_PINS = {
  byHand: {
    run: 'This month: 47.6|km||47.6 km||- / Longest day: 10.0|km|All time · at least 10 km|10.0 km|All time · at least 10 km|1',
    strength: 'This week’s volume: 6,625|kg||6,625 kg||- / Heaviest: 107.5|kg|All time|107.5 kg|All time|-',
    reading: 'Fiction this week: 2h 37m|||2h 37m||-',
    ride: [
      'This week’s distance: 55.00|km|At least 60 km|55.00 km|At least 60 km|0.917',
      'Longest ride: 52.40|km|All time|52.40 km|All time|-',
      'Speed: 24.2|km/h|All time · at least 25 km/h|24.2 km/h|All time · at least 25 km/h|0.968',
      'Pace: 2:27|/km|This month · at most 2:30 /km|2:27 /km|This month · at most 2:30 /km|-',
    ].join(' / '),
    rideImperial: [
      'This week’s distance: 34.18|mi|At least 37.28 mi|34.18 mi|At least 37.28 mi|0.917',
      'Longest ride: 32.56|mi|All time|32.56 mi|All time|-',
      'Speed: 15.0|mph|All time · at least 15.5 mph|15.0 mph|All time · at least 15.5 mph|0.968',
      'Pace: 3:56|/mi|This month · at most 4:01 /mi|3:56 /mi|This month · at most 4:01 /mi|-',
    ].join(' / '),
    runLines: 'This month: 47.6 km | Longest day: 10.0 km · at least 10 km',
    rideLines: 'This week’s distance: 55.00 km · at least 60 km | Longest ride: 52.40 km | Speed: 24.2 km/h · at least 25 km/h',
    rideLinesImperial: 'This week’s distance: 34.18 mi · at least 37.28 mi | Longest ride: 32.56 mi | Speed: 15.0 mph · at least 15.5 mph',
  },
  fixture: {
    run: 'This month: 47.6|km||47.6 km||- / Longest day: 10.0|km|All time · at least 10 km|10.0 km|All time · at least 10 km|1',
    strength: 'This week’s volume: 6,625|kg||6,625 kg||- / Heaviest: 107.5|kg|All time|107.5 kg|All time|-',
    reading: 'Fiction this week: 2h 37m|||2h 37m||-',
    ride: [
      'This week’s distance: 57.50|km|At least 60 km|57.50 km|At least 60 km|0.958',
      'Longest ride: 44.30|km|All time|44.30 km|All time|-',
      'Speed: 22.5|km/h|All time · at least 25 km/h|22.5 km/h|All time · at least 25 km/h|0.901',
      'Pace: 2:35|/km|This month · at most 2:30 /km|2:35 /km|This month · at most 2:30 /km|-',
    ].join(' / '),
    rideImperial: [
      'This week’s distance: 35.73|mi|At least 37.28 mi|35.73 mi|At least 37.28 mi|0.958',
      'Longest ride: 27.53|mi|All time|27.53 mi|All time|-',
      'Speed: 14.0|mph|All time · at least 15.5 mph|14.0 mph|All time · at least 15.5 mph|0.901',
      'Pace: 4:10|/mi|This month · at most 4:01 /mi|4:10 /mi|This month · at most 4:01 /mi|-',
    ].join(' / '),
    runLines: 'This month: 47.6 km | Longest day: 10.0 km · at least 10 km',
    rideLines: 'This week’s distance: 57.50 km · at least 60 km | Longest ride: 44.30 km | Speed: 22.5 km/h · at least 25 km/h',
    rideLinesImperial: 'This week’s distance: 35.73 mi · at least 37.28 mi | Longest ride: 27.53 mi | Speed: 14.0 mph · at least 15.5 mph',
    rideBest: '["Moving time 128 min"]',
  },
}

await group('metrics on a page and in the list (P8.2)', async () => {
  // D-26: a tracker's metrics as tiles on its page (trackerPage.js#metricTiles)
  // and as read-only lines under its list row (boardTiles.js#metricLines),
  // neither repeating the figure the head or the row already prints
  // (figureSpec, repeatsFigure: one fact, one place).
  const json = (x) => JSON.stringify(x)
  const fs = (aggregation, period) => json({ basis: 'value', aggregation, period, choice: null })
  const spec = (t, es, where, extra = {}) => json(tp.figureSpec(t, es, { now, where, ...extra }))
  const withValue = (t, extra) => ({ ...t, value: { ...t.value, ...extra } })

  // ---- figureSpec: the head's and the row's figure, per tracker (mirrors heroModel and rowFigure)
  for (const where of ['head', 'row']) {
    eq(spec(T('Run'), E('Run'), where), fs('sum', 'week'), `Run's ${where}: the week's total`)
    eq(spec(T('Water'), E('Water'), where), fs('*', 'day'), `Water's ${where}: today (a counter, a per-day benchmark)`)
    eq(spec(T('Weight'), E('Weight'), where), fs('latest', 'all'), `Weight's ${where}: the latest reading`)
    for (const n of ['Strength', 'Garden log', 'Mood', 'Meditate', 'Stretch', 'Kitchen reno']) eq(spec(T(n), E(n), where), 'null', `${n}'s ${where}: no amount`)
  }
  eq(spec(T('Reading'), E('Reading'), 'head'), fs('sum', 'week'), "Reading's head: the week's time")
  eq(spec(T('Reading'), E('Reading'), 'row'), fs('sum', 'day'), "Reading's row reads today's time (1h 06m today)")
  const today = NOW_ISO.slice(0, 10)
  const readingPast = E('Reading').filter((e) => e.value.date !== today)
  eq(bt.rowReading(T('Reading'), readingPast, { now }).replace(/ ·.*/, '').endsWith('this week'), true, 'without today the row reads the week')
  eq(spec(T('Reading'), readingPast, 'row'), fs('sum', 'week'), '…and its figure is the week’s')
  const clock = { trackerUri: T('Reading').uri, category: 'Fiction', startedAt: new Date(now.getTime() - 42 * 60000).toISOString() }
  eq(spec(T('Reading'), E('Reading'), 'row', { running: clock, liveSeconds: 42 * 60 }), 'null', 'its own clock running: the row reads "Running", no figure')
  eq(spec(T('Reading'), E('Reading'), 'row', { running: { ...clock, trackerUri: T('Run').uri } }), fs('sum', 'day'), 'another clock leaves it be')
  eq(spec(T('Reading'), E('Reading'), 'head', { running: clock, liveSeconds: 42 * 60 }), fs('sum', 'week'), 'the head reads the week, clock or not')
  // Hand-made shapes, branch by branch.
  const counter = { uri: 'at://did:plc:x/app.ethogram.number/c', substrate: 'number', value: { name: 'Coffee', inputMethod: 'counter', unit: 'cups', scale: 0 } }
  eq(spec(counter, [], 'head') + spec(counter, [], 'row'), fs('*', 'day') + fs('*', 'day'), 'a counter reads today, head and row')
  const weeklyCounter = withValue(counter, { goal: { type: 'reach', aggregation: 'sum', targetValue: 20, period: 'week', scope: 'current', cadence: { frequency: 'weekly' } } })
  eq(spec(weeklyCounter, [], 'head'), fs('sum', 'week'), "a counter's summed goal: the head reads the goal first (heroModel)")
  eq(spec(weeklyCounter, [], 'row'), fs('*', 'day'), '…the row reads today first (rowFigure)')
  const amount = { uri: 'at://did:plc:x/app.ethogram.number/a', substrate: 'number', value: { name: 'Pages', inputMethod: 'value', unit: 'pages', scale: 0 } }
  const goal = (g) => withValue(amount, { goal: g })
  eq(spec(goal({ type: 'reach', aggregation: 'mean', targetValue: 30, period: 'week', scope: 'current' }), [], 'head'), fs('mean', 'week'), 'an average this week')
  eq(spec(goal({ type: 'reach', aggregation: 'sum', targetValue: 3000 }), [], 'row'), fs('sum', 'all'), 'a running total with no period: all time')
  eq(spec(goal({ type: 'reach', aggregation: 'latest', direction: 'decrease', targetValue: 70, cadence: { frequency: 'daily' } }), [], 'head'), fs('latest', 'all'), 'a reading to come down to: the last one')
  eq(spec(goal({ type: 'reach', aggregation: 'latest', targetValue: 8, cadence: { frequency: 'daily' } }), [], 'row'), fs('*', 'day'), 'a per-day benchmark: today')
  eq(spec(goal({ type: 'streak', cadence: { frequency: 'daily' } }), [], 'head'), 'null', "a streak's head counts days")
  eq(spec(goal({ type: 'streak', cadence: { frequency: 'daily' } }), [], 'row'), fs('latest', 'all'), "…its row reads the latest (rowFigure has no amount's streak)")
  eq(spec(goal({ type: 'limit', targetValue: 10, cadence: { frequency: 'weekly' } }), [], 'head'), fs('sum', 'week'), "a limit's head: its cadence's total")
  eq(spec(goal({ type: 'limit', targetValue: 10, cadence: { frequency: 'weekly' } }), [], 'row'), fs('latest', 'all'), '…its row: the latest')
  eq(spec(goal({ type: 'limit', targetValue: 0, cadence: { frequency: 'daily' } }), [], 'head'), 'null', 'a limit of 0 reads "Clean for" days')
  eq(spec(goal({ type: 'range', min: 5, max: 7 }), [], 'head'), fs('latest', 'all'), 'a range: the latest')
  const fc = await buildFixture(undefined, now, { variant: 'connected' })
  const posts = fc.snapshot.trackers.find((t) => t.value.name === 'Posts')
  eq(spec(posts, [], 'head') + spec(posts, [], 'row'), fs('*', 'day') + fs('*', 'day'), 'counting records from another app reads today')

  // ---- repeatsFigure and the nothing words
  const runSpec = tp.figureSpec(T('Run'), E('Run'), { now })
  const m = (basis, aggregation, period, extra = {}) => ({ key: `${basis}-${aggregation}-${period}`, label: 'A metric', basis, aggregation, period, ...extra })
  ok(tp.repeatsFigure(runSpec, m('value', 'sum', 'week')), "Run's week total repeats its head")
  ok(!tp.repeatsFigure(runSpec, m('value', 'sum', 'month')), 'the month does not')
  ok(!tp.repeatsFigure(runSpec, m('value', 'max', 'week')), 'nor the week’s best day')
  ok(!tp.repeatsFigure(runSpec, m('count', 'count', 'week')), 'nor a count')
  ok(!tp.repeatsFigure(tp.figureSpec(T('Reading'), E('Reading'), { now }), m('value', 'sum', 'week', { choice: 'Fiction' })), 'a category never repeats the whole')
  ok(tp.repeatsFigure(tp.figureSpec(T('Reading'), E('Reading'), { now }), m('value', 'sum', 'week')), "Reading's week repeats its head")
  const day = tp.figureSpec(T('Water'), E('Water'), { now })
  ok(['sum', 'max', 'min', 'mean', 'latest'].every((a) => tp.repeatsFigure(day, m('value', a, 'day'))), 'one value a day: every aggregation of today repeats it')
  ok(!tp.repeatsFigure(day, m('value', 'count', 'day')), '…but not a count of today’s entries')
  ok(!tp.repeatsFigure(null, m('value', 'sum', 'week')), 'no figure, nothing repeats')
  eq(tp.metricNothingWords('This month', 'month'), 'Nothing yet', 'a name saying its period')
  eq(tp.metricNothingWords('This week’s volume', 'week'), 'Nothing yet', '…in any case')
  eq(tp.metricNothingWords('Volume', 'week'), 'Nothing this week', 'a name that does not')
  eq(tp.metricNothingWords('Steps', 'day'), 'Nothing today', 'today')
  eq(tp.metricNothingWords('Longest day', 'all'), 'Nothing yet', 'all time')

  // ---- tiles and yields on hand-made metrics over the default fixture
  const runWith = (metrics) => withValue(T('Run'), { metrics })
  const longest = m('value', 'max', 'all', { key: 'longest', label: 'Longest day', goal: { type: 'reach', targetValue: 100, direction: 'increase' } })
  const monthM = m('value', 'sum', 'month', { key: 'month', label: 'This month' })
  const weekM = m('value', 'sum', 'week', { key: 'week', label: 'This week' })
  const run3 = runWith([monthM, weekM, longest])
  const shown = tp.metricTiles(run3, E('Run'), { now, skip: tp.figureSpec(run3, E('Run'), { now }) })
  eq(shown.map((t) => t.key).join(','), 'month,longest', "the head's own figure (the week's total) is left out")
  eq(tp.metricTiles(run3, E('Run'), { now }).length, 3, 'without skip it shows')
  eq(json(tp.metricYields(run3, shown)), json({ monthTotal: true, weekRows: [] }), "Run's yields: the month heading's total")
  eq(tp.monthModel(run3, E('Run'), now, now, { withoutTotal: true }).meta, '7 days', 'the month heading without its total')
  eq(tp.monthModel(run3, E('Run'), now, now).meta, '47.6 km · 7 days', 'and with it, as before')
  eq(tp.monthModel(run3, E('Run'), '2026-09-10', now, { withoutTotal: true }).meta, tp.monthModel(run3, E('Run'), '2026-09-10', now).meta, 'a past month keeps its total (the tile reads this month)')
  ok(/^\d+h \d\dm · \d+ days?$/.test(tp.monthModel(T('Reading'), E('Reading'), now, now).meta), 'a time month: its time and its days')
  ok(/^\d+ days?$/.test(tp.monthModel(T('Reading'), E('Reading'), now, now, { withoutTotal: true }).meta), '…and without its total')
  const weekly = tp.metricTiles(runWith([weekM, m('value', 'max', 'week'), m('count', 'count', 'week')]), E('Run'), { now })
  eq(json(tp.metricYields(T('Run'), weekly).weekRows), json(['Total', 'Best day', 'Days logged']), "a summing week's rows yield to tiles saying them")
  const weightTiles = tp.metricTiles(withValue(T('Weight'), { metrics: [m('value', 'mean', 'week'), m('value', 'sum', 'month')] }), E('Weight'), { now })
  eq(json(tp.metricYields(T('Weight'), weightTiles)), json({ monthTotal: false, weekRows: ['Average'] }), 'a measurement: its Average yields; its month heading averages, so it keeps it')
  const fiction = tp.metricTiles(withValue(T('Reading'), { metrics: [m('value', 'sum', 'month', { choice: 'Fiction' })] }), E('Reading'), { now })
  eq(json(tp.metricYields(T('Reading'), fiction)), json({ monthTotal: false, weekRows: [] }), 'a category is a breakdown: nothing yields')
  eq(tp.metricYields(T('Reading'), tp.metricTiles(withValue(T('Reading'), { metrics: [m('value', 'sum', 'month')] }), E('Reading'), { now })).monthTotal, true, "time's month total yields")
  eq(json(tp.metricYields(T('Run'), [])), json({ monthTotal: false, weekRows: [] }), 'no tiles, no yields')
  // A broken metric (a column that is gone) computes nothing and shows nowhere.
  const strengthGone = withValue(T('Strength'), { metrics: [m('field', 'max', 'all', { key: 'gone', label: 'Heaviest', field: 'gone' }), m('count', 'count', 'week', { key: 'rows', label: 'Rows this week' })] })
  eq(tp.metricTiles(strengthGone, E('Strength'), { now }).map((t) => t.key).join(','), 'rows', 'a broken metric is left out of the tiles')
  eq(bt.metricLines(strengthGone, E('Strength'), { now }).lines.map((l) => l.key).join(','), 'rows', '…and out of the lines')
  // Not loaded yet: nothing to read, no bar, no "nothing" words.
  const pending = tp.metricTiles(run3, null, { now })
  ok(pending.length === 3 && pending.every((t) => t.pending && t.reading === '' && t.bar === null && t.figure === ''), `pending tiles: ${json(pending.map((t) => [t.note, t.reading, t.bar]))}`)
  eq(pending.map((t) => t.note).join('|'), '||All time · at least 10 km', 'a pending tile notes its period, when its name does not say it, and its target (from the record)')
  eq(bt.metricLines(run3, null, { now }), null, 'no lines before the entries load')

  // ---- hide and wait (P8.3): asked per record metric, inside the one pass,
  // so each tile keeps its own metric's derivation.
  const all3 = tp.metricTiles(run3, E('Run'), { now })
  const hid = tp.metricTiles(run3, E('Run'), { now, hide: (x) => x.key === 'week' })
  eq(hid.map((t) => t.key).join(','), 'month,longest', 'hide leaves the 2nd of 3 out')
  ok(hid[1].metric === run3.value.metrics[2] && hid[1].text === all3[2].text && hid[1].figure === all3[2].figure && hid[1].note === all3[2].note, `the 3rd tile still carries the 3rd metric's figure (${hid[1].text})`)
  ok(hid[0].text === all3[0].text, '…and the 1st its own')
  const waited = tp.metricTiles(run3, E('Run'), { now, wait: (x) => x.key === 'week' })
  eq(waited.map((t) => `${t.key}:${t.pending}`).join(','), 'month:false,week:true,longest:false', 'wait makes only its metric pending')
  ok(waited[1].reading === '' && waited[1].figure === '' && waited[1].bar === null && waited[1].note === pending[1].note && waited[1].valueSize === pending[1].valueSize, `a waiting tile reads as an unloaded one: ${json([waited[1].note, waited[1].reading])}`)
  ok(waited[0].text === all3[0].text && waited[2].text === all3[2].text && waited[2].bar?.value === all3[2].bar?.value, 'the others read their figures')
  const both = tp.metricTiles(run3, E('Run'), { now, hide: (x) => x.key === 'month', wait: (x) => x.key === 'longest' })
  eq(both.map((t) => `${t.key}:${t.pending}`).join(','), 'week:false,longest:true', 'hide and wait together')
  ok(both[0].text === all3[1].text, '…the week its own figure')
  eq(json(tp.metricTiles(run3, E('Run'), { now, hide: null, wait: null })), json(all3), 'null hide and wait are no options')
  eq(json(tp.metricTiles(run3, E('Run'), { now, hide: () => false, wait: () => false })), json(all3), 'hide and wait saying no change nothing')
  eq(tp.metricTiles(run3, E('Run'), { now, hide: () => true }), tp.metricTiles(T('Run'), E('Run'), { now }), 'every tile hidden: the one shared empty list')
  ok(tp.metricTiles(run3, null, { now, wait: () => true }).every((t, i) => t.note === pending[i].note && t.pending), 'wait over unloaded entries: pending as before')
  const asked = []
  tp.metricTiles(run3, E('Run'), { now, skip: tp.figureSpec(run3, E('Run'), { now }), hide: (x) => (asked.push(x.key), false) })
  eq(asked.join(','), 'month,longest', 'hide is asked only of a metric that would show (not a repeat of the head)')

  // ---- unavailable (P8.3): where the private parts can't be read on this
  // device, the tile says so in the input lock's words, never a wait.
  const off = tp.metricTiles(run3, E('Run'), { now, unavailable: (x) => x.key === 'week' })
  eq(off.map((t) => `${t.key}:${t.pending}:${!!t.unavailable}`).join(','), 'month:false:false,week:false:true,longest:false:false', 'unavailable marks only its metric, and never as pending')
  ok(off[1].figure === '' && off[1].unit === '' && off[1].text === '' && off[1].reading === '' && off[1].bar === null, 'no figure, unit, reading or bar')
  eq(json([off[1].note, off[1].subNote]), json(['Kept in your private space, which isn’t available here.', 'Kept in your private space, which isn’t available here.']), 'the lock’s words as its note and its row’s subtitle')
  ok(off[0].text === all3[0].text && off[2].text === all3[2].text, 'the others read their figures')
  eq(json(tp.metricTiles(run3, E('Run'), { now, unavailable: () => false })), json(all3), 'unavailable saying no changes nothing')
  ok(!('unavailable' in all3[1]), 'a tile with no options carries no unavailable key')
  eq(tp.metricTiles(run3, E('Run'), { now, wait: () => true, unavailable: () => true }).map((t) => `${t.pending}:${!!t.unavailable}`).join(','), 'true:false,true:false,true:false', 'wait wins over unavailable')
  ok(tp.metricTiles(run3, null, { now, unavailable: () => true }).every((t) => t.pending && !t.unavailable), 'unloaded entries: pending, as before')
  const linesAll = bt.metricLines(run3, E('Run'), { now })
  const linesWait = bt.metricLines(run3, E('Run'), { now, wait: (x) => x.key === 'week' })
  eq(linesWait.lines.map((l) => l.key).join(','), linesAll.lines.map((l) => l.key).filter((k) => k !== 'week').join(','), 'metricLines: a waiting line is left out')
  eq(json(bt.metricLines(run3, E('Run'), { now, wait: () => false })), json(linesAll), 'metricLines: wait saying no changes nothing')
  eq(bt.metricLines(run3, E('Run'), { now, wait: () => true }), null, 'metricLines: every line waiting reads as no lines')

  // ---- the list's lines
  const lines = bt.metricLines(run3, E('Run'), { now })
  eq(lines.lines.map((l) => `${l.label}: ${l.text}${l.target ? ` (${l.target})` : ''}`).join(' | '), 'This month: 47.6 km | Longest day: 10.0 km (at least 10 km)', "Run's lines leave out its row's figure")
  eq(lines.more, '', 'nothing folded')
  eq(bt.metricLines(withValue(run3, { archivedAt: '2026-10-10T10:00:00Z' }), E('Run'), { now }), null, 'an archived tracker shows none')
  eq(bt.metricLines(runWith([weekM]), E('Run'), { now }), null, 'only the row’s own figure: no lines')
  const nine = runWith(Array.from({ length: 9 }, (_, i) => m('value', 'sum', 'month', { key: `k${i}`, label: `Metric ${i + 1}` })))
  const nl = bt.metricLines(nine, E('Run'), { now })
  // A record holds at most 8 (the lexicon's maxLength, trackerMetrics.metricsOf): 3 shown, 5 folded.
  eq(`${nl.lines.length} ${nl.more}`, '3 and 5 more', 'nine metrics read as eight: three lines and five more')
  eq(`${bt.metricLines(nine, E('Run'), { now, max: 8 }).lines.length}`, '8', 'max widens it')
  eq(bt.metricLines(runWith([m('value', 'sum', 'day', { key: 'today', label: 'Distance' })]), E('Run'), { now }).lines[0].text, 'nothing today', 'an empty window in words, lowered')
  const readingWeek = withValue(T('Reading'), { metrics: [m('value', 'sum', 'week', { key: 'wk', label: 'This week' }), m('count', 'count', 'week', { key: 'n', label: 'Sessions this week' })] })
  eq(bt.metricLines(readingWeek, E('Reading'), { now }).lines.map((l) => l.key).join(','), 'wk,n', 'the row reads today, so the week’s time is a line')
  eq(bt.metricLines(readingWeek, readingPast, { now }).lines.map((l) => l.key).join(','), 'n', 'the row reads the week: its time is not repeated')
  const run1 = bt.metricLines(readingWeek, E('Reading'), { now, running: clock, liveSeconds: 42 * 60 })
  const base1 = bt.metricLines(readingWeek, E('Reading'), { now })
  ok(run1.lines[0].text !== base1.lines[0].text, `a running clock counts toward the week's time: ${base1.lines[0].text} → ${run1.lines[0].text}`)

  // ---- RULE 1: a tracker with no metrics is untouched
  for (const variant of [undefined, 'measured']) {
    const fx = await buildFixture(undefined, now, variant ? { variant } : {})
    for (const t of fx.snapshot.trackers) {
      const es = fx.snapshot.entriesByTracker[t.uri] || []
      ok(tp.metricTiles(t, es, { now }).length === 0 && Object.isFrozen(tp.metricTiles(t, es, { now })), `${variant || 'default'} ${t.value.name}: no tiles`)
      ok(bt.metricLines(t, es, { now }) === null, `${variant || 'default'} ${t.value.name}: no lines`)
      eq(tp.monthModel(t, es, now, now, { withoutTotal: false }).meta, tp.monthModel(t, es, now, now).meta, `${variant || 'default'} ${t.value.name}: the month as before`)
    }
  }
  eq(tp.metricTiles(T('Run'), E('Run'), { now }), tp.metricTiles(T('Weight'), E('Weight'), { now }), 'one shared empty list')

  // ---- the fixture's metrics (scripts/preview/fixture.mjs's 'metrics' variant)
  const MX = await metricsFixture()
  const MT_ = (n) => MX.trackers.find((t) => t.value.name === n)
  const ME_ = (n) => MX.entriesByTracker[MT_(n).uri] || []
  const tilesOf = (n) => tp.metricTiles(MT_(n), ME_(n), { now, skip: tp.figureSpec(MT_(n), ME_(n), { now }) })
  const said = (t) => `${t.label}: ${t.figure}|${t.unit}|${t.note}|${t.reading}|${t.subNote}|${t.bar ? Math.round(t.bar.value * 1000) / 1000 : '-'}`
  const linesOf = (n, extra = {}) => bt.metricLines(MT_(n), ME_(n), { now, ...extra })
  const lineSaid = (l) => `${l.label}: ${l.text}${l.target ? ` · ${l.target}` : ''}`
  const PIN = MX.pins
  // The exact figures where the data is pinned (PIN), and always what the
  // plan fixes whatever the entries: each tile's note, its bar, its unit.
  const pinned = (key, got, what) => (PIN[key] == null ? ok(true, what) : eq(got, PIN[key], what))
  const tile = (n, label) => tilesOf(n).find((t) => t.label === label) || {}
  const shape = (n, label) => {
    const t = tile(n, label)
    return `${t.unit}|${t.note}|${t.bar ? 'bar' : 'no bar'}`
  }
  viewing('metric', ME, () => {
    eq(tilesOf('Run').map((t) => t.label).join(','), 'This month,Longest day', "Run's tiles, in the record's order")
    eq(shape('Run', 'This month'), 'km||no bar', "Run's This month: the name says the period, no target")
    eq(shape('Run', 'Longest day'), 'km|All time · at least 10 km|bar', "Run's Longest day: all time, its target, a bar")
    eq(shape('Strength', 'This week’s volume'), 'kg||no bar', "Strength's week's volume")
    eq(shape('Strength', 'Heaviest'), 'kg|All time|no bar', "Strength's Heaviest")
    eq(shape('Reading', 'Fiction this week'), '||no bar', "Reading's Fiction this week")
    eq(tilesOf('Ride').map((t) => t.label).join(','), 'This week’s distance,Longest ride,Speed,Pace', "Ride's four tiles")
    eq(shape('Ride', 'This week’s distance'), 'km|At least 60 km|bar', "Ride's week's distance: an at-least bar")
    eq(shape('Ride', 'Longest ride'), 'km|All time|no bar', "Ride's longest ride")
    eq(shape('Ride', 'Speed'), 'km/h|All time · at least 25 km/h|bar', "Ride's speed")
    eq(shape('Ride', 'Pace'), '/km|This month · at most 2:30 /km|no bar', "Ride's pace: at most draws no bar")
    pinned('run', tilesOf('Run').map(said).join(' / '), "Run's tiles")
    pinned('strength', tilesOf('Strength').map(said).join(' / '), "Strength's tiles")
    pinned('reading', tilesOf('Reading').map(said).join(' / '), "Reading's tile, beside its category row")
    pinned('ride', tilesOf('Ride').map(said).join(' / '), "Ride's tiles")
    eq(json(tp.metricYields(MT_('Run'), tilesOf('Run'))), json({ monthTotal: true, weekRows: [] }), "Run's yields")
    eq(tp.monthModel(MT_('Run'), ME_('Run'), now, now, { withoutTotal: true }).meta, '7 days', "Run's month heading without its total")
    eq(tp.monthModel(MT_('Run'), ME_('Run'), now, now).meta, '47.6 km · 7 days', '…and with it, unchanged')
    eq(json(tp.metricYields(MT_('Reading'), tilesOf('Reading'))), json({ monthTotal: false, weekRows: [] }), "a category doesn't yield")
    eq(json(tp.metricYields(MT_('Ride'), tilesOf('Ride'))), json({ monthTotal: false, weekRows: [] }), "a dataset's month and week parts: nothing yields (its Best is formBests')")
    // A form's Best (trackerPage#formBests): a column's line yields to a "most, all time" tile on it.
    const rideBest = tp.formBests(MT_('Ride'), ME_('Ride'), tilesOf('Ride'))
    ok(!rideBest.some((l) => l.startsWith('Distance ')), `Ride's Best: Distance yields to Longest ride (one fact, one place): ${json(rideBest)}`)
    ok(rideBest.some((l) => l.startsWith('Moving time ')), '…its other column stays')
    eq(json(tp.formBests(MT_('Ride'), ME_('Ride'), [])), json(DS.bestPerField(MT_('Ride').value.fields, ME_('Ride'), MT_('Ride'))), 'no tiles: Best as before')
    eq(json(tp.formBests(MT_('Strength'), ME_('Strength'), tilesOf('Strength'))), json(DS.bestByName(MT_('Strength').value.fields, ME_('Strength'), { tracker: MT_('Strength') })), "Strength's Best by exercise stays whole beside Heaviest")
    const rideWith = (metrics) => ({ ...MT_('Ride'), value: { ...MT_('Ride').value, metrics } })
    for (const [aggregation, period] of [['max', 'week'], ['min', 'all']]) {
      const t = rideWith([{ key: 'w', label: 'Week best', basis: 'field', field: 'distance', aggregation, period }])
      const ts = tp.metricTiles(t, ME_('Ride'), { now, skip: tp.figureSpec(t, ME_('Ride'), { now }) })
      ok(ts.length === 1 && tp.formBests(t, ME_('Ride'), ts).some((l) => l.startsWith('Distance ')), `a ${aggregation} ${period} tile on distance leaves Distance's Best`)
    }
    pinned('rideBest', json(rideBest), "Ride's Best")
    eq(linesOf('Run').lines.map((l) => l.label).join(','), 'This month,Longest day', "Run's two lines")
    eq(linesOf('Run').lines[1].target, 'at least 10 km', "Longest day's target on its line")
    pinned('runLines', linesOf('Run').lines.map(lineSaid).join(' | '), "Run's lines")
    eq(linesOf('Run').more, '', 'nothing folded')
    eq(linesOf('Strength').lines.length, 2, "Strength's two lines")
    eq(linesOf('Reading').lines.length, 1, "Reading's one line")
    const ride = linesOf('Ride')
    eq(`${ride.lines.length} ${ride.more}`, '3 and 1 more', 'Ride: three lines and one more')
    eq(ride.lines.map((l) => l.target).join(','), 'at least 60 km,,at least 25 km/h', "Ride's lines' targets")
    pinned('rideLines', ride.lines.map(lineSaid).join(' | '), "Ride's lines")
    for (const n of MX.plain) eq(linesOf(n), null, `${n}: no metrics, no lines`)
    for (const t of MX.trackers.filter((x) => x.value.archivedAt)) eq(bt.metricLines(t, MX.entriesByTracker[t.uri] || [], { now }), null, `${t.value.name}: archived, no lines`)
    // A line never repeats the row's own figure.
    for (const t of MX.trackers) {
      const ls = bt.metricLines(t, MX.entriesByTracker[t.uri] || [], { now })
      const sub = bt.rowReading(t, MX.entriesByTracker[t.uri] || [], { now })
      for (const l of ls?.lines || []) ok(!sub.includes(l.text), `${t.value.name}: "${l.text}" isn't the row's "${sub}"`)
    }
    // A running clock on Reading: its Fiction line counts the live session.
    const clockOn = { trackerUri: MT_('Reading').uri, category: 'Fiction', startedAt: new Date(now.getTime() - 42 * 60000).toISOString() }
    const live = linesOf('Reading', { running: clockOn, liveSeconds: 42 * 60 })
    ok(live.lines[0].text !== linesOf('Reading').lines[0].text, `a running Fiction clock counts: ${linesOf('Reading').lines[0].text} → ${live.lines[0].text}`)
    eq(linesOf('Reading', { running: { ...clockOn, category: 'Non-fiction' }, liveSeconds: 42 * 60 }).lines[0].text, linesOf('Reading').lines[0].text, 'another category does not')
  })
  viewing('imperial', ME, () => {
    eq(shape('Ride', 'This week’s distance'), 'mi|At least 37.28 mi|bar', 'imperial: the week’s distance in miles')
    eq(shape('Ride', 'Longest ride'), 'mi|All time|no bar', 'imperial: the longest ride in miles')
    eq(shape('Ride', 'Speed'), 'mph|All time · at least 15.5 mph|bar', 'imperial: speed in mph')
    eq(shape('Ride', 'Pace'), '/mi|This month · at most 4:01 /mi|no bar', 'imperial: pace per mile')
    pinned('rideImperial', tilesOf('Ride').map(said).join(' / '), "Ride's tiles on imperial")
    pinned('rideLinesImperial', linesOf('Ride').lines.map(lineSaid).join(' | '), "Ride's lines on imperial")
    eq(shape('Strength', 'Heaviest'), 'kg|All time|no bar', 'a free-text column never converts')
    eq(shape('Run', 'Longest day'), 'km|All time · at least 10 km|bar', 'nor a free-text amount')
    // A measured Run (the 'measured' variant's shape): its tiles and lines in miles.
    const mr = mRun({ metrics: [{ key: 'longest-day', label: 'Longest day', basis: 'value', aggregation: 'max', period: 'all', goal: { type: 'reach', targetValue: 10000000, direction: 'increase' } }] })
    const mt = tp.metricTiles(mr, runEntries, { now, skip: tp.figureSpec(mr, runEntries, { now }) })
    eq(`${mt[0].figure} ${mt[0].unit}|${mt[0].note}`, '6.21 mi|All time · at least 6.21 mi', 'a measured Run’s Longest day in miles')
    eq(lineSaid(bt.metricLines(mr, runEntries, { now }).lines[0]), 'Longest day: 6.21 mi · at least 6.21 mi', '…and its line')
  })
  if (MX.measured) {
    const mx = MX.measured
    const run = mx.trackers.find((t) => t.value.name === 'Run')
    viewing('imperial', ME, () => {
      const lines = bt.metricLines(run, mx.entriesByTracker[run.uri] || [], { now })
      eq(lines?.lines.find((l) => l.label === 'Longest day')?.target, 'at least 6.21 mi', "the fixture's metrics,measured Run on imperial")
    })
  }
})

/* ===================================================================== workouts (P8.5) */

// D-28: a workout (a form with entryMode 'workout' and a sport) on its page:
// its week (workoutWeek, which the list row, the board tile and Home read
// too), the head, the tiles that yield to it, the month, Best, History, the
// foot and the sheet's words. Hand-made run, ride and swim workouts at the
// fixture's moment (Sunday 18 October 2026, 20:20; the week is Monday 12 to
// Sunday 18). Every plain form keeps its words (Strength, Ride above).
const WO = await import('../src/utils/workout.js')
const FP = await import('../src/utils/fieldPrivacy.js')
await group('workouts: the page, the week and the sheet (P8.5)', () => {
  const json = (x) => JSON.stringify(x)
  const wo = (sport, name, extra = {}, cols = null) => ({
    uri: `at://${ME}/app.ethogram.dataset/${sport}`,
    substrate: 'dataset',
    value: { name, inputMethod: 'form', entryMode: 'workout', sport, visibility: 'public', fields: WO.workoutColumns(sport, cols), metrics: WO.defaultMetrics(sport), ...extra },
  })
  let n = 0
  const row = (date, km, secs, more = {}) => ({
    rkey: `w${String(++n).padStart(3, '0')}`,
    value: {
      tracker: 'x',
      trackerKind: 'dataset',
      date,
      createdAt: `${date}T07:${String(n % 60).padStart(2, '0')}:00.000Z`,
      fields: [...(km == null ? [] : [{ key: 'distance', value: Math.round(km * 1e6) }]), ...(secs == null ? [] : [{ key: 'moving', value: secs }]), ...Object.entries(more).map(([key, value]) => ({ key, value }))],
    },
  })
  const run = wo('run', 'Running')
  // October: 9 runs, 63.2 km (27.5 this week over 3, two on the 10th);
  // the longest in September (21.1 km), the fastest on the 3rd (4:52 /km).
  const runs = [
    row('2026-09-20', 8, 2600),
    row('2026-09-27', 21.1, 6600, { hr: 151 }),
    row('2026-10-01', 4, 1320),
    row('2026-10-03', 5, 1460),
    row('2026-10-05', 12, 3720),
    row('2026-10-10', 4.6, 1500),
    row('2026-10-10', 3, 1000),
    row('2026-10-11', 7.1, 2300),
    row('2026-10-13', 10.2, 3130, { hr: 148 }),
    row('2026-10-15', 7.3, 2190),
    row('2026-10-17', 10, 3000, { elevation: 84000 }),
  ]
  const ctxRead = { partsState: { read: true, reachable: true } }

  viewing('metric', ME, () => {
    // ---- workoutWeek: the one reading of a workout's week
    const w = tp.workoutWeek(run, runs, { now })
    eq(json(w.distance), json({ value: '27.5', unit: 'km', text: '27.5 km' }), "this week's distance, trimmed")
    ok(w.hasDistance === true && w.held === false && w.count === 3 && w.countText === '3 runs', `the week's count: ${json(w)}`)
    ok(w.goal === null && w.streak === null && w.lastDate === '2026-10-17', 'no goal, no streak, the last run Saturday')
    const lw = tp.workoutWeek(run, runs, { now, weekOffset: -1 })
    eq(`${lw.distance.text} · ${lw.countText}`, '26.7 km · 4 runs', 'weekOffset -1 reads last week (two runs on the 10th)')
    eq(lw.lastDate, '2026-10-17', '…its lastDate is still the latest of any week')
    eq(tp.workoutWeek(T('Strength'), E('Strength'), { now }), null, 'a plain form: null')
    eq(tp.workoutWeek(T('Run'), E('Run'), { now }), null, 'a number tracker: null')
    const empty = tp.workoutWeek(run, [], { now })
    ok(empty.distance.text === '0 km' && empty.distance.value === '0' && empty.count === 0 && empty.countText === '0 runs' && empty.lastDate === null, `nothing yet: ${json(empty)}`)

    // ---- the head
    const head = (t, es, at = now, ctx) => tp.heroModel(t, es, { now: at, ctx })
    const said = (h) => [h.label, h.value, h.unit, h.note].join('|')
    eq(said(head(run, runs)), 'This week|27.5|km|3 runs.', "the week's distance and its runs")
    eq(head(run, runs).progress, null, 'no goal: no bar')
    const monday = new Date('2026-10-19T09:00:00')
    eq(said(head(run, runs.filter((e) => e.value.date <= '2026-10-13'), monday)), 'This week|0|km|Last run Tuesday.', 'none this week: 0 and the last run')
    eq(said(head(run, [])), 'This week|||No runs yet.', 'none ever: no figure')
    eq(head(run, []).value, null, '…never a false 0')

    // a weekly distance reach (weeklyDistanceGoal's shape, 40 km)
    const reach = wo('run', 'Running', { goal: { ...WO.weeklyDistanceGoal('run', 'metric'), targetValue: 40000000 } })
    const half = [row('2026-10-13', 10, 3000), row('2026-10-15', 7.3, 2190)]
    const rw = tp.workoutWeek(reach, half, { now })
    eq(json(rw.goal), json({ current: '17.3', target: '40 km', progress: 17.3 / 40, left: '22.7 km', met: false }), "the goal's figures")
    const rh = head(reach, half)
    eq(said(rh), 'This week|17.3|of 40 km|22.7 km to go this week.', 'a weekly reach: of 40 km, and what is left')
    ok(rh.progress && Math.abs(rh.progress.value - 0.4325) < 1e-9 && rh.progress.max === 1, `its bar: ${json(rh.progress)}`)
    const over = [...half, row('2026-10-17', 25, 7000)]
    eq(head(reach, over).note, 'Goal reached this week.', 'met')
    ok(tp.workoutWeek(reach, over, { now }).goal.met === true && tp.workoutWeek(reach, over, { now }).goal.left === '', 'met: nothing left')
    eq(lg.sheetHeading(reach, half, { now }).description, 'This week: 17.3 of 40 km', "the sheet's line under a reach")

    // a weekly streak (3 times a week), as the form's shape in the sport's nouns
    const three = wo('run', 'Running', { goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } } })
    eq(said(head(three, runs.filter((e) => e.value.date !== '2026-10-17'))), 'This week|2|of 3 runs|1 run to go this week.', 'a weekly streak: 2 of 3 runs')
    eq(said(head(three, runs)), 'This week|3|of 3 runs|Done for this week.', '…done')
    eq(json(tp.workoutWeek(three, runs, { now }).streak), json({ done: 3, of: 3 }), "workoutWeek's streak")
    eq(lg.sheetHeading(three, runs.slice(0, -1), { now }).description, 'This week: 2 of 3 runs', "the sheet's line under a streak")

    // the distance column off: the count is the figure
    const timed = wo('run', 'Running', {}, ['moving', 'hr'])
    const timedRuns = runs.map((e) => ({ ...e, value: { ...e.value, fields: e.value.fields.filter((f) => f.key !== 'distance') } }))
    const tw = tp.workoutWeek(timed, timedRuns, { now })
    ok(tw.hasDistance === false && tw.distance === null && tw.count === 3, `distance off: ${json(tw)}`)
    eq(said(head(timed, timedRuns)), 'This week|3|runs|Last run yesterday.', 'distance off: the count and the last run')
    eq(lg.sheetHeading(timed, timedRuns, { now }).description, 'This week: 3 runs', "the sheet's line, count only")

    // a private distance (P8.3) whose parts aren't read: no figure (rule 9)
    const priv = wo('run', 'Running', { fields: WO.workoutColumns('run').map((f) => (f.key === 'distance' ? { ...f, visibility: 'private' } : f)) })
    const pub = runs.map((e) => ({ ...e, value: { ...e.value, fields: e.value.fields.filter((f) => f.key !== 'distance') } }))
    const pw = tp.workoutWeek(priv, pub, { now })
    ok(pw.held === true && pw.distance === null && pw.goal === null && pw.count === 3, `held: ${json(pw)}`)
    ok(tp.workoutWeek(priv, pub, { now, ctx: { partsState: { read: false, reachable: false } } }).held === true, 'held where the parts can’t be read here too')
    eq(said(head(priv, pub)), 'This week|||3 runs.', 'held: no figure, the count only')
    const joined = runs.map((e) => ({ ...e, part: { fields: e.value.fields.filter((f) => f.key === 'distance') } }))
    eq(tp.workoutWeek(priv, joined, { now }).distance?.text, '27.5 km', 'rows carrying their parts: not held')
    eq(tp.workoutWeek(priv, pub, { now, ctx: ctxRead }).held, false, 'the parts read this session: not held')
    eq(tp.workoutWeek(priv, pub, { now, ctx: ctxRead }).distance?.text, '0 km', '…and the public rows (none have a distance) read as they are')

    // ---- the inspector's figure and the sheet read the head
    eq(json(lg.sheetHeading(run, runs, { now })), json({ title: 'Log a run', description: 'This week: 27.5 km' }), "the sheet's title and line")
    eq(lg.sheetHeading(run, runs, { now, edit: true }).title, 'Edit Running', 'edit keeps its words')
    eq(lg.sheetHeading(T('Strength'), E('Strength'), { now }).title, 'Log Strength', 'a plain form keeps Log Strength')

    // ---- figureSpec and repeatsFigure: the head's two figures
    const DIST = { basis: 'field', field: 'distance', aggregation: 'sum', period: 'week', choice: null }
    const COUNT = { basis: 'count', aggregation: 'count', period: 'week', choice: null }
    const spec = (t, es, where, ctx) => json(tp.figureSpec(t, es, { now, where, ctx }))
    eq(spec(run, runs, 'head'), json([DIST, COUNT]), "the head: the week's distance and its count")
    eq(spec(run, runs, 'row'), json(DIST), "the row: the week's distance")
    eq(spec(timed, timedRuns, 'head'), json([COUNT]), 'distance off: the count')
    eq(spec(timed, timedRuns, 'row'), json(COUNT), "distance off: the row's count")
    eq(spec(reach, half, 'head'), json([DIST]), 'under a weekly reach: the distance (its note says what is left)')
    eq(spec(three, runs, 'head'), json([COUNT]), 'under a weekly streak: the count')
    eq(spec(three, runs, 'row'), json(COUNT), "under a weekly streak: the row's count (workoutRowWords)")
    eq(spec(priv, pub, 'head'), json([COUNT]), 'held: the count (the distance tile says why)')
    eq(spec(priv, pub, 'head', ctxRead), json([DIST, COUNT]), 'read: both')
    eq(spec(T('Strength'), E('Strength'), 'head'), 'null', 'Strength stays null')
    const metric = (key) => run.value.metrics.find((m) => m.key === key)
    const headSpec = tp.figureSpec(run, runs, { now, where: 'head' })
    ok(tp.repeatsFigure(headSpec, metric('this-weeks-distance')), "this week's distance repeats the head")
    ok(tp.repeatsFigure(headSpec, metric('runs-this-week')), 'runs this week repeats it')
    ok(!tp.repeatsFigure(headSpec, metric('pace-this-month')), 'pace this month does not')
    ok(!tp.repeatsFigure(headSpec, metric('longest-run')), 'the longest does not')
    ok(!tp.repeatsFigure(headSpec, { basis: 'field', field: 'moving', aggregation: 'sum', period: 'week' }), "a week's moving time is another column's figure")
    ok(!tp.repeatsFigure(DIST, { basis: 'field', field: 'elevation', aggregation: 'sum', period: 'week' }), "a field spec needs the same field")
    ok(!tp.repeatsFigure([DIST], { basis: 'field', field: 'distance', aggregation: 'max', period: 'week' }), 'or the same aggregation')
    ok(!tp.repeatsFigure([], metric('this-weeks-distance')) && !tp.repeatsFigure(null, metric('this-weeks-distance')), 'an empty spec repeats nothing')
    ok(tp.repeatsFigure({ basis: 'value', aggregation: '*', period: 'day', choice: null }, { basis: 'value', aggregation: 'sum', period: 'day' }), "a value spec reads as it did ('*')")
    ok(!tp.repeatsFigure({ basis: 'value', aggregation: '*', period: 'day', choice: null }, { basis: 'value', aggregation: 'count', period: 'day' }), "…and a count isn't one ('*')")

    // ---- the tiles: the two the head prints yield (one fact, one place)
    const tilesFor = (t, es, ctx) => tp.metricTiles(t, es, { now, skip: tp.figureSpec(t, es, { now, where: 'head', ctx }) })
    const tiles = tilesFor(run, runs)
    eq(tiles.map((x) => x.key).join(','), 'pace-this-month,longest-run', 'the tiles: pace this month and the longest run')
    eq(tiles.map((x) => x.text).join(' / '), `${tiles[0].derived.text} / 21.1 km`, 'the longest is the 21.1')
    eq(tilesFor(reach, half).map((x) => x.key).join(','), 'pace-this-month,longest-run,runs-this-week', 'under a weekly reach the count tile shows')
    eq(tilesFor(three, runs).map((x) => x.key).join(','), 'this-weeks-distance,pace-this-month,longest-run', 'under a streak the distance tile shows')
    eq(tp.metricTiles(run, runs, { now }).length, 4, "someone else's view (no head): all four")

    // ---- metricYields: the month's distance tile takes the heading's total
    eq(json(tp.metricYields(run, tiles)), json({ monthTotal: false, weekRows: [] }), 'the defaults leave the heading whole')
    const monthly = wo('run', 'Running', { metrics: [...WO.defaultMetrics('run'), { key: 'this-months-distance', label: 'This month’s distance', basis: 'field', field: 'distance', aggregation: 'sum', period: 'month' }] })
    eq(tp.metricYields(monthly, tilesFor(monthly, runs)).monthTotal, true, "a shown month's distance tile takes the total")
    const moving = wo('run', 'Running', { metrics: [{ key: 'm', label: 'Moving this month', basis: 'field', field: 'moving', aggregation: 'sum', period: 'month' }] })
    eq(tp.metricYields(moving, tilesFor(moving, runs)).monthTotal, false, "another column's month does not")

    // ---- the month heading
    const month = (t, es, opts) => tp.monthModel(t, es, now, now, opts).meta
    eq(month(run, runs), '63.2 km · 9 runs', "October: the distance and the runs")
    eq(month(run, runs, { withoutTotal: true }), '9 runs', 'withoutTotal: the count')
    eq(tp.monthModel(run, runs, new Date('2026-09-15T12:00:00'), now, { withoutTotal: true }).meta, '29.1 km · 2 runs', 'a past month keeps its total')
    eq(tp.monthModel(run, runs, new Date('2026-08-15T12:00:00'), now).meta, 'No runs yet', 'an empty month')
    eq(month(run, []), '', 'nothing ever: no month words')
    eq(month(priv, pub), '9 runs', 'held: the count')
    eq(month(timed, timedRuns), '9 runs', 'distance off: the count')
    eq(tp.monthModel(T('Strength'), E('Strength'), now, now).meta, '7 sessions', 'a plain form keeps its sessions')

    // ---- Best: the longest and the fastest, less what a tile prints
    const best = (t, es, ts, ctx) => tp.workoutBestRows(t, es, { tiles: ts, ctx }).map((b) => `${b.label} ${b.value} (${b.meta})`).join(' / ')
    eq(best(run, runs, tiles), 'Fastest 4:52 /km (Oct 3)', 'the Longest run tile takes the longest; Fastest stays')
    eq(best(run, runs, []), 'Longest 21.1 km (Sep 27) / Fastest 4:52 /km (Oct 3)', 'no tiles: both')
    const twin = [{ metric: { basis: 'ratio', field: 'moving', over: 'distance', aggregation: 'sum', period: 'all' }, text: '4:52 /km' }]
    eq(best(run, runs, twin), 'Longest 21.1 km (Sep 27)', 'a pace tile printing the same figure takes the fastest')
    eq(best(run, [], []), '', 'nothing logged: no Best')
    eq(best(priv, pub, []), '', 'held: no best over a private distance')
    eq(json(tp.workoutBestRows(T('Strength'), E('Strength'))), '[]', 'a plain form: none (formBests is its)')
    eq(json(tp.formBests(run, runs, [])), '[]', "a workout never reads formBests' per-column maxima")
    ok(tp.formBests(T('Strength'), E('Strength'), []).length > 0, "a plain form keeps formBests")

    // ---- History: each row its one line
    const items = tp.historyItems(run, runs, { now })
    eq(items[0].reading, '10 km · 50:00 · 5:00 /km', "Saturday's run")
    eq(items.find((i) => i.date === '2026-10-13').reading, '10.2 km · 52:10 · 5:07 /km', "Tuesday's run")
    eq(items[0].time, '07:11', 'the time stays the start’s (createdAt here)')
    const started = { ...runs[10], value: { ...runs[10].value, startedAt: '2026-10-17T06:30:00.000Z' } }
    eq(tp.historyItems(run, [started], { now })[0].time, '06:30', '…or startedAt, for an import (P8.6)')
    eq(tp.historyItems(run, [row('2026-10-16', null, null, { hr: 140 })], { now })[0].reading, 'Average heart rate 140 bpm', 'a row with no distance or time reads its other columns')
    eq(tp.historyItems(T('Strength'), E('Strength'), { now, limit: 1 })[0].reading, 'Bench 5×5 · 55 kg', 'a plain form keeps its words')

    // ---- the foot and the sheet's button
    const act = tp.mainAction(run, runs, null, { now })
    eq(act.main.label, 'Log a run', "the foot: Log a run")
    ok(act.quick?.kind === 'repeat' && act.quick.label === 'Same again' && act.quick.ariaLabel === 'Same again: Saturday’s run', `Same again: ${json(act.quick)}`)
    eq(tp.mainAction(run, [], null, { now }).quick, null, 'nothing logged: no Same again')
    eq(tp.mainAction(T('Strength'), E('Strength'), null, { now }).main.label, 'Log Strength', 'a plain form: Log Strength')
    eq(tp.mainAction(T('Strength'), E('Strength'), null, { now }).quick.ariaLabel, 'Same again: Thursday’s session', '…and its session')
    eq(lg.logKindOf(run), 'form', 'a workout logs as a form')
    eq(lg.logLabel('form', { tracker: run }), 'Log the run', 'Log the run')
    eq(lg.logLabel('form', { tracker: run, edit: true }), 'Save the run', 'Save the run')
    eq(lg.logLabel('form', { tracker: T('Strength') }), 'Log the row', 'a plain form: Log the row')
    eq(lg.logLabel('form', {}), 'Log the row', 'no tracker: Log the row')
    eq(lg.logLabel('form', { edit: true, tracker: T('Strength') }), 'Save the row', '…and Save the row')

    // ---- Track this too keeps what makes it a workout
    const copy = tp.foreignCopy({ ...run.value, share: { enabled: true }, engagement: 'followers' })
    ok(copy.entryMode === 'workout' && copy.sport === 'run' && json(copy.metrics) === json(run.value.metrics) && !copy.share && !copy.engagement, `foreignCopy keeps entryMode, sport and metrics: ${json(copy)}`)
    const privCopy = tp.foreignCopy(priv.value)
    ok(privCopy.entryMode === 'workout' && privCopy.fields.every((f) => f.visibility === undefined), "…and drops a column's visibility (P8.3)")

    // ---- a ride: speed, and its nouns
    const ride = wo('ride', 'Cycling')
    const rides = [row('2026-10-13', 31.2, 3600, { cadence: 88 }), row('2026-10-16', 40, 6000)]
    eq(said(head(ride, rides)), 'This week|71.2|km|2 rides.', "a ride's week")
    eq(tp.mainAction(ride, rides, null, { now }).main.label, 'Log a ride', 'Log a ride')
    eq(best(ride, rides, []), 'Longest 40 km (Oct 16) / Fastest 31.2 km/h (Oct 13)', "a ride's fastest is a speed")
    eq(tp.historyItems(ride, rides, { now })[1].reading, '31.2 km · 1:00:00 · 31.2 km/h', "a ride's row")
    eq(lg.logLabel('form', { tracker: ride }), 'Log the ride', 'Log the ride')
    eq(tp.monthModel(ride, rides, now, now).meta, '71.2 km · 2 rides', "a ride's month")

    // ---- a swim: metres for every viewer
    const swim = wo('swim', 'Pool swims')
    const swims = [row('2026-10-14', 1.5, 1680), row('2026-10-16', 1, 1200)]
    eq(said(head(swim, swims)), 'This week|2,500|m|2 swims.', "a swim's week in metres")
    eq(tp.historyItems(swim, swims, { now })[1].reading, '1,500 m · 28:00 · 1:52 /100 m', "a swim's row, per 100 m")
    eq(best(swim, swims, []), 'Longest 1,500 m (Oct 14) / Fastest 1:52 /100 m (Oct 14)', "a swim's bests")
    eq(json(lg.sheetHeading(swim, swims, { now })), json({ title: 'Log a swim', description: 'This week: 2,500 m' }), "a swim's sheet")
  })

  // ---- imperial: miles, a swim's yards
  viewing('imperial', ME, () => {
    const head = (t, es) => tp.heroModel(t, es, { now })
    eq(json(tp.workoutWeek(run, runs, { now }).distance), json({ value: '17.09', unit: 'mi', text: '17.09 mi' }), "this week's distance in miles")
    eq([head(run, runs).value, head(run, runs).unit, head(run, runs).note].join('|'), '17.09|mi|3 runs.', 'the head in miles')
    eq(tp.monthModel(run, runs, now, now).meta, '39.27 mi · 9 runs', 'the month in miles')
    eq(tp.historyItems(run, runs, { now })[0].reading, '6.21 mi · 50:00 · 8:03 /mi', 'a row in miles, per mi')
    const reach = wo('run', 'Running', { goal: { ...WO.weeklyDistanceGoal('run', 'metric'), targetValue: 40000000 } })
    const half = [row('2026-10-13', 10, 3000), row('2026-10-15', 7.3, 2190)]
    eq([head(reach, half).value, head(reach, half).unit, head(reach, half).note].join('|'), '10.75|of 24.85 mi|14.11 mi to go this week.', 'a reach in miles')
    const swim = wo('swim', 'Pool swims')
    const swims = [row('2026-10-14', 1.5, 1680)]
    eq([head(swim, swims).value, head(swim, swims).unit].join(' '), '1,640 yd', "a swim's week in yards")
    eq(tp.historyItems(swim, swims, { now })[0].reading, '1,640 yd · 28:00 · 1:42 /100 yd', "a swim's row, per 100 yd")
    const ride = wo('ride', 'Cycling')
    eq(tp.historyItems(ride, [row('2026-10-13', 31.2, 3600)], { now })[0].reading, '19.39 mi · 1:00:00 · 19.4 mph', "a ride's row in mph")
  })

  // ---- someone else's: the sport's plural, and the owner's pin read only by the owner
  const pinned = wo('run', 'Running', { fields: WO.workoutColumns('run').map((f) => (f.key === 'distance' ? { ...f, unitOverride: 'mi' } : f)) })
  viewing('metric', ME, () => eq(tp.workoutWeek(pinned, runs, { now }).distance.text, '17.09 mi', 'the owner reads their pin'))
  viewing('metric', THEM, () => eq(tp.workoutWeek(pinned, runs, { now }).distance.text, '27.5 km', 'everyone else reads their own system'))
  void FP
})

// A workout with nothing logged yet: the head and the row say "No runs
// yet", so no metric tile and no line under the row repeats it
// (trackerPage.js#noWorkoutsYet); entries not loaded are not none, and a
// plain form's empty metrics read as P8.2 has them.
await group('workouts: nothing logged yet shows no tiles and no lines (P8.5)', async () => {
  const { PRESETS, buildPresetFields } = await import('../src/constants/onboardingPresets.js')
  const fields = buildPresetFields(PRESETS['workout-run'])
  const workout = { uri: `at://${ME}/app.ethogram.dataset/wnew`, substrate: 'dataset', value: { ...fields, visibility: 'public' } }
  const { entryMode, sport, ...plainValue } = workout.value
  void entryMode
  void sport
  const plainForm = { uri: `at://${ME}/app.ethogram.dataset/fnew`, substrate: 'dataset', value: plainValue }
  const oneRow = [{ rkey: 'w1', value: { tracker: workout.uri, trackerKind: 'dataset', date: '2026-10-17', createdAt: '2026-10-17T07:00:00.000Z', fields: [{ key: 'distance', value: 10000000 }, { key: 'moving', value: 3000 }] } }]
  ok(workout.value.metrics?.length === 4, 'the made workout carries its four metrics')
  eq(tp.noWorkoutsYet(workout, []), true, 'a workout, its entries loaded and none: nothing yet')
  eq(tp.noWorkoutsYet(workout, null), false, 'entries not loaded are not none')
  eq(tp.noWorkoutsYet(workout, oneRow), false, 'one row: something logged')
  eq(tp.noWorkoutsYet(plainForm, []), false, 'a plain form is never a workout')
  const none = tp.metricTiles(workout, [], { now })
  ok(Array.isArray(none) && none.length === 0 && Object.isFrozen(none), 'no tiles: the shared frozen empty list')
  ok(tp.metricTiles(workout, [], { now, skip: workout.value.metrics[0] }) === none, '…with a skip too')
  const pending = tp.metricTiles(workout, null, { now })
  ok(pending.length > 0 && pending.every((t) => t.pending), `entries not loaded: every tile pending (${pending.map((t) => t.pending).join(',')})`)
  eq(bt.metricLines(workout, [], { now }), null, 'no lines under its row')
  ok(tp.metricTiles(workout, oneRow, { now }).length > 0, 'the first run brings its tiles')
  const formTiles = tp.metricTiles(plainForm, [], { now })
  ok(formTiles.length > 0 && formTiles.every((t) => t.empty), `a plain form with metrics and no rows keeps its empty tiles (${formTiles.length})`)
  ok(bt.metricLines(plainForm, [], { now })?.lines?.length > 0, '…and its lines')
})

/* ===================================================================== routes (P8.6) */

// D-28 decisions 2 and 3: a workout's route on its own page. History's lines
// gain `route` only on a row that carries one (the owner's reading: a
// private route from its part first), every other line keeps its shape; an
// imported row reads "Imported"; the head draws the newest route while
// routes are on (latestRoute); Track this too starts with routes off; Same
// again carries no route. Routes from utils/route.js#storedRoute, the only
// producer, over a made-up 10 km loop.
const RT = await import('../src/utils/route.js')
await group("routes on a workout's page (P8.6)", () => {
  const json = (x) => JSON.stringify(x)
  const loop = (km, n = 400) =>
    Array.from({ length: n }, (_, i) => {
      const a = (2 * Math.PI * i) / (n - 1)
      const r = (km * 1000) / (2 * Math.PI)
      return { lat: 10 + (r * Math.sin(a)) / 111320, lon: 20 + (r * (1 - Math.cos(a))) / (111320 * Math.cos((10 * Math.PI) / 180)) }
    })
  const pub = RT.storedRoute(loop(10), 'public')
  const priv = RT.storedRoute(loop(24), 'private')
  ok(RT.isPublicRoute(pub) && RT.isRouteShape(priv) && !RT.isPublicRoute(priv), 'the routes are a trimmed public one and a whole private one')
  const wo = (sport, name, extra = {}) => ({
    uri: `at://${ME}/app.ethogram.dataset/${sport}r`,
    substrate: 'dataset',
    value: { name, inputMethod: 'form', entryMode: 'workout', sport, visibility: 'public', fields: WO.workoutColumns(sport), metrics: WO.defaultMetrics(sport), ...extra },
  })
  const run = wo('run', 'Running', { routes: { visibility: 'public' } })
  const off = wo('run', 'Running')
  const ride = wo('ride', 'Cycling', { routes: { visibility: 'private' } })
  const row = (rkey, date, km, secs, more = {}) => ({
    rkey,
    value: {
      tracker: run.uri,
      trackerKind: 'dataset',
      date,
      startedAt: `${date}T07:00:00.000Z`,
      fields: [{ key: 'distance', value: Math.round(km * 1e6) }, { key: 'moving', value: secs }],
      ...more,
      createdAt: `${date}T07:00:00.000Z`,
    },
  })
  const rows = [
    row('3m6aaaaaaaa22', '2026-10-13', 10.2, 3130, { route: pub, auto: true, backfill: true }),
    row('3m6aaaaaaab22', '2026-10-15', 7.3, 2190),
    row('3m6aaaaaaac22', '2026-10-17', 10, 3000, { route: pub, auto: true }),
    row('3m6aaaaaaad22', '2026-10-18', 5, 1500),
  ]
  const stripped = rows.map((e) => {
    const { route: _r, ...value } = e.value
    return { ...e, value }
  })
  const shape = (it) => {
    const { entry: _e, route: _r, ...rest } = it
    return json(rest)
  }

  viewing('metric', ME, () => {
    // ---- History: a route only on a routed row
    const items = tp.historyItems(run, rows, { now })
    const plain = tp.historyItems(run, stripped, { now })
    eq(items.length, 4, 'four lines')
    eq(items.map((it) => ('route' in it ? 'R' : '-')).join(''), '-R-R', 'a route on the routed rows only, newest first')
    ok(items.every((it, i) => shape(it) === shape(plain[i])), 'every line otherwise as it was without routes')
    ok([0, 2].every((i) => json(Object.keys(items[i])) === json(Object.keys(plain[i]))), "a line with no route keeps its keys: no route key")
    eq(json(items[1].route), json({ polyline: pub.polyline, label: 'Route of the run yesterday, 10 km', private: false }), "yesterday's route, its words")
    eq(items[3].route.label, 'Route of the run on Tuesday, 10.2 km', "an older day's route: on its weekday, as every route's name says it")
    eq(items[3].route.polyline, pub.polyline, '…its own line')
    eq(tp.historyItems(run, [row('3m69aaaaaaa22', '2026-10-09', 10.2, 3130, { route: pub, auto: true, backfill: true })], { now })[0].route.label, 'Route of the run on 9 Oct, 10.2 km', 'a week or more back: its date')
    // ---- the flag: an import reads Imported, a hand log none
    eq(items.map((it) => it.flag).join('|'), '|Imported||Imported', 'imported rows read Imported (auto on a workout, or backfill)')
    eq(tp.historyItems(off, rows, { now }).map((it) => ('route' in it ? 'R' : '-')).join(''), '-R-R', 'routes turned off later: the rows already written still draw theirs')
    const formAuto = { rkey: 'f1', value: { date: '2026-10-17', trackerKind: 'dataset', fields: [{ key: 'reps', value: 5 }], auto: true, createdAt: '2026-10-17T07:00:00.000Z' } }
    eq(tp.historyItems(T('Strength'), [formAuto], { now })[0].flag, 'Automatic', "a plain form's auto row: still Automatic")
    eq(tp.historyItems(T('Strength'), [{ ...formAuto, value: { ...formAuto.value, route: pub } }], { now })[0].route, undefined, 'a plain form never gains a route')
    const numAuto = { rkey: '2026-10-17', value: { date: '2026-10-17', trackerKind: 'number', value: 3, auto: true, createdAt: '2026-10-17T07:00:00.000Z' } }
    eq(tp.historyItems(T('Water'), [numAuto], { now })[0].flag, 'Automatic', 'a connected number: Automatic')
    eq(tp.historyItems(T('Water'), [{ ...numAuto, value: { ...numAuto.value, backfill: true } }], { now })[0].flag, 'Imported', '…its backfilled days: Imported')

    // ---- latestRoute: the newest routed row, routes on
    const latest = tp.latestRoute(run, rows, { now })
    eq(latest?.entry?.rkey, '3m6aaaaaaac22', 'the newest routed row (the newest row has none)')
    eq(json({ polyline: latest.polyline, label: latest.label, private: latest.private }), json({ polyline: pub.polyline, label: 'Route of the run yesterday, 10 km', private: false }), "…its line and words")
    eq(tp.latestRoute(off, rows, { now }), null, 'routes off: none at the head')
    eq(tp.latestRoute(run, stripped, { now }), null, 'no routed row: none')
    eq(tp.latestRoute(run, [], { now }), null, 'no rows: none')
    eq(tp.latestRoute(T('Strength'), rows, { now }), null, 'a plain form: none')
    eq(tp.latestRoute(T('Run'), E('Run'), { now }), null, 'a number tracker: none')

    // ---- a private route: the owner's, from the part
    const part = (rkey, route) => ({ uri: `at:space/${ME}/app.ethogram.personal/self/${ME}/app.ethogram.entryPart/${rkey}`, value: { entry: `at://${ME}/app.ethogram.entry/${rkey}`, tracker: ride.uri, fields: [], route, createdAt: '2026-10-16T17:00:00.000Z' } })
    const rideRows = [
      { ...row('3m6bbbbbbbb22', '2026-10-16', 24.3, 3600, { auto: true }), part: part('3m6bbbbbbbb22', priv) },
      row('3m6bbbbbbbc22', '2026-10-11', 30, 4300, { auto: true }),
    ]
    const rl = tp.latestRoute(ride, rideRows, { now })
    eq(json({ rkey: rl?.entry?.rkey, polyline: rl?.polyline, private: rl?.private }), json({ rkey: '3m6bbbbbbbb22', polyline: priv.polyline, private: true }), "a private route: the part's, marked private")
    eq(rl.label, 'Route of the ride on Friday, 24.3 km', "…a ride's words")
    const rideItems = tp.historyItems(ride, rideRows, { now })
    eq(json(rideItems[0].route), json({ polyline: priv.polyline, label: 'Route of the ride on Friday, 24.3 km', private: true }), "History: the part's route, private")
    ok(!('route' in rideItems[1]), '…the row without a part: no route')
    ok(rideItems[0].entry.value.route === undefined, "the joined row's public value carries no route")
    eq(tp.latestRoute(ride, rideRows.map(({ part: _p, ...e }) => e), { now }), null, 'the parts not read: no private route to draw')
    // A part whose route was dropped, its entry still carrying an old public route: the public one.
    const mixed = [{ ...row('3m6ccccccccc2', '2026-10-17', 10, 3000, { route: pub, auto: true }), part: { value: { fields: [{ key: 'hr', value: 150 }] } } }]
    eq(tp.latestRoute(run, mixed, { now })?.private, false, "a part without a route: the entry's own")
  })

  // ---- Track this too: routes off for the copier
  const copy = tp.foreignCopy(run.value)
  ok(!('routes' in copy), `foreignCopy drops routes: ${json(Object.keys(copy))}`)
  ok(copy.entryMode === 'workout' && copy.sport === 'run', '…and keeps what makes it a workout')
  eq(json(tp.foreignCopy(off.value)), json(copy), 'a record without routes copies as the same record less routes would')
  eq(json(tp.foreignCopy(T('Strength').value)), json(tp.foreignCopy({ ...T('Strength').value })), 'a plain form copies as before')
  ok(!('routes' in tp.foreignCopy({ ...T('Strength').value, routes: undefined })), 'an undefined routes key is dropped too')

  // ---- Same again: the repeat carries the columns, never a route
  viewing('metric', ME, () => {
    const routedLast = [row('3m6dddddddd22', '2026-10-18', 10, 3000, { route: pub, auto: true })]
    const m = tp.mainAction(run, routedLast, null, { ctx, now })
    eq(m.quick?.kind, 'repeat', 'a routed last session still offers Same again')
    ok(!json(m).includes('polyline') && !('route' in (m.quick || {})), `…which names no route: ${json(m.quick)}`)
    const { lastSession } = DS
    const repeated = lastSession(routedLast).rows.map((r) => r.value.fields)
    ok(repeated.every((fs) => fs.every((fv) => !('route' in fv) && !('polyline' in fv))), 'the fields Same again writes hold no route')
  })
})

/* ===================================================================== pace (D-30, P9.2) */

// A goal with a date or checkpoints says its pace after a row's figure and on
// this week's tile (boardTiles.js over trackerPage.js#paceClause), and a total
// counting from its start reads "since" its day, never "so far". Pinned to
// Thursday 17 December 2026 (passed in: the global clock is the artboards');
// a goal's dates as day stamps (noon UTC). A date's words are
// goalPace.js#dayText's, the lines' own call.
const GP = await import('../src/utils/goalPace.js')
const { dayStamp } = await import('../src/utils/dates.js')
await group('pace on the rows and the tiles, and a total counting from its start (D-30)', () => {
  const NOW_P = new Date('2026-12-17T12:00:00Z')
  const LATER_P = new Date('2027-01-05T12:00:00Z')
  const day = (date, value) => ({ uri: `at://${ME}/app.ethogram.entry/${date}`, value: { date, value } })
  // Books: 3 before the plan, then 2 a month to August and 1 a month after: 23 by 10 Dec.
  const BOOKS = [day('2025-09-01', 3)]
  for (let m = 1; m <= 12; m++) BOOKS.push(day(`2026-${String(m).padStart(2, '0')}-10`, m <= 8 ? 2 : 1))
  const booksGoal = (over = {}) => ({
    type: 'reach',
    aggregation: 'sum',
    direction: 'increase',
    targetValue: 24,
    deadline: dayStamp('2026-12-31'),
    startDate: dayStamp('2026-01-01'),
    checkpoints: [{ value: 10, date: dayStamp('2026-06-30') }, { value: 20, name: 'Almost there' }],
    ...over,
  })
  const num = (name, unit, goal, over = {}) => ({
    uri: `at://${ME}/app.ethogram.number/${name.toLowerCase()}`,
    substrate: 'number',
    value: { name, inputMethod: 'value', unit, scale: 0, visibility: 'public', createdAt: '2025-06-01T10:00:00Z', goal, ...over },
  })
  const books = num('Books', 'books', booksGoal())
  // This file's eq compares with ===: arrays by their JSON.
  const eqj = (a, b, what) => eq(JSON.stringify(a), JSON.stringify(b), what)
  const row = (t, entries, at = NOW_P, extra = {}) => bt.rowReading(t, entries, { now: at, ...extra })
  const tile = (t, entries, at = NOW_P, extra = {}) => bt.tileModel(t, entries, { now: at, ...extra })

  // ---- a row: the figure, then the pace
  eq(row(books, BOOKS), '23 of 24 books · on pace', 'a row on pace')
  eq(row(books, BOOKS.slice(0, 9)), '19 of 24 books · 3 books behind the pace', 'a row behind, by a whole count')
  eq(row(books, BOOKS, LATER_P), `23 of 24 books · past ${GP.dayText('2026-12-31', LATER_P)}`, 'past its date: the date alone, the row prints the figure')
  eq(row(books, [...BOOKS, day('2026-12-14', 2)]), '25 of 24 books', 'met: no pace')
  eq(row(num('Books', 'books', booksGoal({ deadline: undefined, checkpoints: undefined })), BOOKS), '23 of 24 books', 'no plan: as before')
  eq(row(num('Books', 'books', booksGoal(), { visibility: 'unlisted' }), BOOKS), '23 of 24 books · on pace · off your profile', 'the pace before who can see it')
  const weight = num('Weight', 'kg', { type: 'reach', aggregation: 'latest', direction: 'decrease', targetValue: 750, deadline: dayStamp('2026-12-31'), startDate: dayStamp('2026-10-01') }, { scale: 1 })
  const reads = [day('2026-09-28', 820), day('2026-10-15', 800), day('2026-11-15', 790), day('2026-12-15', 780)]
  eq(row(weight, reads), '78.0 of 75 kg · 1.9 kg behind the pace', 'a reading coming down: behind by its figure')
  // Past its date, a row that doesn't print the goal's figure keeps how far off it is.
  const total = (n) => ({ type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: n, deadline: dayStamp('2026-12-10'), startDate: dayStamp('2026-06-01') })
  const med = num('Meditate', '', total(100), { inputMethod: 'toggle' })
  const sat = []
  for (let i = 1; i <= 28; i++) sat.push(day(`2026-06-${String(i).padStart(2, '0')}`, 1))
  eq(row(med, sat), `Not done yet · 72 days to go, past ${GP.dayText('2026-12-10', NOW_P)}`, 'a toggle past its date: how far off, as its row prints no goal figure')
  eq(tile(med, sat).note, `72 days to go, past ${GP.dayText('2026-12-10', NOW_P)}`, 'and its tile, whose "of 4 days" is the week’s, not the goal’s')
  const pushups = num('Push-ups', 'push-ups', total(3000), { inputMethod: 'counter' })
  eq(row(pushups, [day('2026-07-01', 500), day('2026-12-17', 37)]), `37 push-ups today · 2,463 push-ups to go, past ${GP.dayText('2026-12-10', NOW_P)}`, 'a counter past its date: the same')
  // A journal's row is its last note; the pace follows in its own nouns.
  const notes = []
  for (let i = 1; i <= 8; i++) notes.push({ uri: `at://${ME}/app.ethogram.entry/n${i}`, value: { date: `2026-11-${String(i * 3).padStart(2, '0')}`, value: 1, note: 'A note' } })
  for (const d of ['2026-12-02', '2026-12-04', '2026-12-08', '2026-12-16']) notes.push({ uri: `at://${ME}/app.ethogram.entry/${d}`, value: { date: d, value: 1, note: 'A note' } })
  const fewer = notes.filter((n) => n.value.date !== '2026-12-16')
  const sketches = {
    uri: `at://${ME}/app.ethogram.list/sketches`,
    substrate: 'list',
    value: {
      name: 'Sketches',
      inputMethod: 'note',
      visibility: 'public',
      createdAt: '2026-10-20T10:00:00Z',
      goal: { type: 'reach', basis: 'count', targetValue: 30, deadline: dayStamp('2026-12-31'), startDate: dayStamp('2026-11-01'), checkpoints: [{ value: 25 }, { value: 20, date: dayStamp('2026-12-15') }, { value: 10, date: dayStamp('2026-11-30') }] },
    },
  }
  ok(/^Last note .+ · on pace$/.test(row(sketches, notes)), `a journal: its last note, then on pace (${row(sketches, notes)})`)
  ok(/^Last note .+ · 1 note behind the pace$/.test(row(sketches, fewer)), `one note behind, in the singular (${row(sketches, fewer)})`)
  const piano = {
    uri: `at://${ME}/app.ethogram.time/piano`,
    substrate: 'time',
    value: { name: 'Piano', inputMethod: 'clock', visibility: 'public', createdAt: '2026-01-01T10:00:00Z', categories: [], goal: { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 360000, deadline: dayStamp('2026-12-31'), startDate: dayStamp('2026-01-01') } },
  }
  const sessions = []
  for (let m = 1; m <= 12; m++) {
    const d = `2026-${String(m).padStart(2, '0')}-05`
    sessions.push({ uri: `at://${ME}/app.ethogram.entry/s${m}`, value: { date: d, value: 7 * 3600, trackerKind: 'time', startedAt: `${d}T10:00:00Z`, endedAt: `${d}T17:00:00Z` } })
  }
  eq(row(piano, sessions), 'Nothing this week · 11h 53m behind the pace', 'a time tracker’s hours in all: behind as a duration')
  // A goal over a private column waits for the parts.
  const form = {
    uri: `at://${ME}/app.ethogram.dataset/pushups`,
    substrate: 'dataset',
    value: {
      name: 'Push-ups',
      inputMethod: 'form',
      visibility: 'public',
      createdAt: '2026-01-01T10:00:00Z',
      fields: [{ key: 'reps', label: 'Reps', type: 'number', scale: 0, unit: 'reps', visibility: 'private' }],
      goal: { type: 'reach', basis: 'field', key: 'reps', aggregation: 'sum', targetValue: 3000, deadline: dayStamp('2026-12-31'), startDate: dayStamp('2026-01-01') },
    },
  }
  const rows = []
  for (let m = 1; m <= 12; m++) rows.push({ uri: `at://${ME}/app.ethogram.entry/r${m}`, rkey: `r${m}`, value: { date: `2026-${String(m).padStart(2, '0')}-05`, trackerKind: 'dataset', fields: [{ key: 'reps', value: 200 }] } })
  const READ = { partsState: { read: true, reachable: true } }
  eq(row(form, rows), '0 sessions this week', 'a private column not read: no pace')
  eq(row(form, rows, NOW_P, { ctx: READ }), '0 sessions this week · 476 reps behind the pace', 'read whole: the pace')

  // ---- this week's tile: after what is left, as the note, or as the caption
  const t = tile(books, BOOKS)
  eq(t.note, '1 books to go, on pace', 'the tile: after what is left')
  eq(t.summary, 'Books, 23 of 24 books so far, 1 books to go, on pace', 'and its summary for a screen reader')
  eq(tile(books, BOOKS.slice(0, 9)).note, '5 books to go, 3 books behind the pace', 'behind on the tile')
  eq(tile(books, BOOKS, LATER_P).note, `1 books to go, past ${GP.dayText('2026-12-31', LATER_P)}`, 'past: the date after what is left')
  const lastWeek = tile(books, BOOKS, NOW_P, { weekOffset: -1 })
  eqj([lastWeek.note, lastWeek.summary], ['', 'Books, 1 books last week'], 'last week’s tile: its own total (the 10th), no pace')
  const archived = num('Books', 'books', booksGoal(), { archivedAt: '2026-12-01T00:00:00Z' })
  ok(!/pace/.test(JSON.stringify(tile(archived, BOOKS))), 'an archived tracker’s tile: no pace')
  const wt = tile(weight, reads)
  eqj([wt.kind, wt.note, wt.summary], ['text', '1.9 kg behind the pace', 'Weight, 78.0 kg, 1.9 kg behind the pace'], 'a reading’s tile: the pace as its note')
  const jt = tile(sketches, fewer)
  eqj([jt.kind, jt.note, jt.caption], ['quote', '', '1 note behind the pace'], 'a journal’s tile: the pace as its caption')
  eq(tile(sketches, notes).caption, 'On pace', 'capitalised as a caption')
  ok(/, on pace$/.test(tile(sketches, notes).summary), `its summary ends with it (${tile(sketches, notes).summary})`)
  const pt = tile(piano, sessions)
  eqj([pt.kind, pt.note], ['progress', '16h to go, 11h 53m behind the pace'], 'a time tracker’s tile draws its goal (D-58): after what is left')
  ok(!/pace/.test(JSON.stringify(tile(form, rows))), 'a private column not read: no pace on the tile')
  eq(tile(form, rows, NOW_P, { ctx: READ }).caption, '476 reps behind the pace', 'read whole: a form’s tile says it as its caption')

  // ---- a total counting from its start: "since" its day (countFrom: 'start')
  const filmsGoal = (over = {}) => ({ type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 12, countFrom: 'start', startDate: dayStamp('2026-11-01'), deadline: dayStamp('2027-01-31'), ...over })
  const FILMS = [day('2026-09-01', 4), day('2026-11-05', 1), day('2026-11-20', 2), day('2026-12-10', 1)]
  const films = num('Films', 'films', filmsGoal())
  const since = GP.dayText('2026-11-01', NOW_P)
  const ft = tile(films, FILMS)
  eqj([ft.value, ft.unit], ['4', 'of 12 films'], 'only the films since its start count (4 before it don’t)')
  eq(ft.summary, `Films, 4 of 12 films since ${since}, 8 films to go, 2 films behind the pace`, 'its summary says since when, then the pace')
  eq(row(films, FILMS), '4 of 12 films · 2 films behind the pace', 'its row: the figure since the start, the pace from nothing')
  const noPlan = num('Films', 'films', { type: 'reach', aggregation: 'sum', targetValue: 12, countFrom: 'start', startDate: dayStamp('2026-11-01') })
  eq(tile(noPlan, FILMS).summary, `Films, 4 of 12 films since ${since}, 8 films to go`, 'no date: since its start, no pace')
  eq(row(noPlan, FILMS), '4 of 12 films', 'its row with no plan')
  const counted = tile(num('Films', 'films', filmsGoal({ countFrom: undefined })), FILMS)
  eqj([counted.value, counted.summary], ['8', 'Films, 8 of 12 films so far, 4 films to go, on pace'], 'counting everything: so far, as before')
  const created = num('Films', 'films', { type: 'reach', aggregation: 'sum', targetValue: 12, countFrom: 'start' }, { createdAt: '2026-11-15T10:00:00Z' })
  const ct = tile(created, FILMS)
  eqj([ct.value, ct.summary], ['3', `Films, 3 of 12 films since ${GP.dayText('2026-11-15', NOW_P)}, 9 films to go`], 'no startDate: since the tracker’s own start')
  const weekly = num('Films', 'films', { type: 'reach', aggregation: 'sum', targetValue: 3, period: 'week', scope: 'current', countFrom: 'start', startDate: dayStamp('2026-11-01') })
  ok(!/since/.test(tile(weekly, [...FILMS, day('2026-12-15', 1)]).summary), `a weekly total counts its week, never since (${tile(weekly, [...FILMS, day('2026-12-15', 1)]).summary})`)
  // The head says it too (trackerPage.js#heroModel).
  const h = tp.heroModel(films, FILMS, { now: NOW_P })
  eqj([h.label, h.value, h.unit], [`Since ${since}`, '4', 'of 12 films'], 'the head: Since its day, not So far')
  eq(tp.heroModel(num('Films', 'films', filmsGoal({ countFrom: undefined })), FILMS, { now: NOW_P }).label, 'So far', 'counting everything: So far')
})

// The 'metrics' variant's records (scripts/preview/fixture.mjs), or the same
// metrics made by hand over the default fixture until the variant lands,
// with the strings each pins.
async function metricsFixture() {
  const { FIXTURE_VARIANTS } = await import('./preview/fixture.mjs')
  if (FIXTURE_VARIANTS.includes('metrics')) {
    const fx = await buildFixture(undefined, now, { variant: 'metrics' })
    const measured = (await buildFixture(undefined, now, { variant: 'metrics,measured' })).snapshot
    return { ...fx.snapshot, measured, pins: METRIC_PINS.fixture, plain: ['Water', 'Weight', 'Garden log', 'Mood', 'Meditate', 'Stretch', 'Kitchen reno'] }
  }
  const fx = await buildFixture(undefined, now)
  const snap = fx.snapshot
  const goal = (targetValue, direction = 'increase') => ({ type: 'reach', targetValue, direction })
  const add = (name, metrics) => {
    const t = snap.trackers.find((x) => x.value.name === name)
    return { ...t, value: { ...t.value, metrics } }
  }
  const run = add('Run', [
    { key: 'this-month', label: 'This month', basis: 'value', aggregation: 'sum', period: 'month' },
    { key: 'longest-day', label: 'Longest day', basis: 'value', aggregation: 'max', period: 'all', goal: goal(100) },
  ])
  const strength = add('Strength', [
    { key: 'this-weeks-volume', label: 'This week’s volume', basis: 'rollup', field: 'volume', aggregation: 'sum', period: 'week' },
    { key: 'heaviest', label: 'Heaviest', basis: 'field', field: 'weight', aggregation: 'max', period: 'all' },
  ])
  const reading = add('Reading', [{ key: 'fiction-this-week', label: 'Fiction this week', basis: 'value', choice: 'Fiction', aggregation: 'sum', period: 'week' }])
  const rideUri = `at://${snap.trackers[0].uri.split('/')[2]}/app.ethogram.dataset/ride`
  const ride = {
    uri: rideUri,
    substrate: 'dataset',
    value: {
      name: 'Ride',
      inputMethod: 'form',
      visibility: 'public',
      fields: [
        { key: 'distance', label: 'Distance', type: 'number', dimension: 'distance', unit: 'm', scale: 3 },
        { key: 'moving', label: 'Moving time', type: 'duration', unit: 'min', scale: 0 },
      ],
      metrics: [
        { key: 'this-weeks-distance', label: 'This week’s distance', basis: 'field', field: 'distance', aggregation: 'sum', period: 'week', goal: goal(60000000) },
        { key: 'longest-ride', label: 'Longest ride', basis: 'field', field: 'distance', aggregation: 'max', period: 'all' },
        { key: 'speed', label: 'Speed', basis: 'ratio', field: 'distance', over: 'moving', aggregation: 'sum', period: 'all', goal: goal(6944444) },
        { key: 'pace', label: 'Pace', basis: 'ratio', field: 'moving', over: 'distance', aggregation: 'sum', period: 'month', goal: goal(150000, 'decrease') },
      ],
    },
  }
  const row = (date, km, min) => ({ rkey: `r${date}`, value: { tracker: rideUri, trackerKind: 'dataset', date, createdAt: `${date}T18:00:00.000Z`, fields: [{ key: 'distance', value: Math.round(km * 1e6) }, { key: 'moving', value: min }] } })
  const rideEntries = [row('2026-09-20', 35, 90), row('2026-09-26', 52.4, 130), row('2026-10-06', 40, 100), row('2026-10-13', 30, 72), row('2026-10-17', 25, 60)]
  const swap = { [run.uri]: run, [strength.uri]: strength, [reading.uri]: reading }
  return {
    trackers: [...snap.trackers.map((t) => swap[t.uri] || t), ride],
    entriesByTracker: { ...snap.entriesByTracker, [rideUri]: rideEntries },
    pins: METRIC_PINS.byHand,
    plain: ['Water', 'Weight', 'Garden log', 'Mood', 'Meditate', 'Stretch', 'Kitchen reno'],
  }
}

function weekWindowOf(d) {
  const day = (d.getDay() + 6) % 7
  const cols = []
  for (let i = 0; i < 7; i++) {
    const x = new Date(d.getFullYear(), d.getMonth(), d.getDate() - day + i)
    cols.push({ key: `${x.getFullYear()}-${String(x.getMonth() + 1).padStart(2, '0')}-${String(x.getDate()).padStart(2, '0')}` })
  }
  return { cols }
}

console.log(`\n${checks - failures} of ${checks} checks passed`)
process.exit(failures ? 1 : 0)
