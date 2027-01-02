#!/usr/bin/env node
/**
 * Records that name you (D-68): a tracker that counts who follows you, or
 * what mentions you, out of the public index of links. The pure model
 * (src/utils/linkSources.js, and what connection.js and connectionForm.js say
 * of such a source), the reading (services/linkIndex.js and
 * connectionService.js over a fake index: a page short or empty with more to
 * come, a link filed two ways, where a read may stop, an answer that isn't
 * one), and the two lexicons. The store counting one end to end is in
 * check-sync.
 *
 *   node scripts/check-links.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'Europe/London'

import { readFileSync } from 'node:fs'
import { LINK_INDEX_URL } from '../src/constants/links.js'
import { PRESETS } from '../src/constants/onboardingPresets.js'
import { previewConnection, listLinkedRecords, listOtherLinks, readMark, sourceMark } from '../src/services/connectionService.js'
import { templateConnection, templateFromTracker } from '../src/utils/challenge.js'
import { cleanConnection, connectionDefinition, countsRecords, deriveEntries, knownSource, unitFor, wordsOfCount } from '../src/utils/connection.js'
import { changesSource, chooseMetric, chooseSource, connectionBlocker, linkChoices, metricOptions, metricTitle, namePlaceholderFor, previewFacts, previewWords, sourceOf, summaryRows, withMetric, withSource } from '../src/utils/connectionForm.js'
import { countsFrom } from '../src/utils/groups.js'
import { libraryOf } from '../src/utils/library.js'
import { LINK_SOURCES, isLinkPath, isLinked, linkRecord, otherLinks, pathsOf, sourceFromKey, sourceKey, stopsAtADay } from '../src/utils/linkSources.js'
import { generateTid, tidFrom, tidMillis } from '../src/utils/tid.js'
import { presetFields } from '../src/utils/trackerDraft.js'
import { sourceName } from '../src/utils/trackerPage.js'

let failures = 0
let checks = 0
function eq(got, want, what) {
  checks++
  const [a, b] = [JSON.stringify(got), JSON.stringify(want)]
  if (a === b) return
  failures++
  console.error(`    ✗ ${what}\n        got  ${a}\n        want ${b}`)
}
const ok = (cond, what) => eq(!!cond, true, what)
async function group(name, fn) {
  const before = failures
  await fn()
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
}
const fails = async (p) => p.then(() => false, () => true)

const ME = 'did:plc:me'
const NOW = Date.parse('2026-10-18T19:20:00Z')
const DAY = 24 * 60 * 60 * 1000
const keyAt = (ms, n = 1) => tidFrom(ms * 1000, n)
const [FOLLOWERS, MENTIONS] = LINK_SOURCES
const followers = { collection: FOLLOWERS.collection, linkPath: FOLLOWERS.linkPath, metric: 'distinct', field: 'did' }
const mentions = { collection: MENTIONS.collection, linkPath: MENTIONS.linkPath, metric: 'count' }
const ownFollows = { collection: 'app.bsky.graph.follow', metric: 'count' }
const unknown = { collection: 'sh.tangled.graph.follow', linkPath: '.subject', metric: 'count' }

// ---- the index ---------------------------------------------------------------
// `places`: { "<collection> <path>": pages }, each page a list of rows.
let asked = []
function index(places, { total = null, answer = null } = {}) {
  asked = []
  globalThis.fetch = async (url) => {
    const u = new URL(url)
    const q = u.searchParams
    asked.push(u)
    if (answer) return answer(u)
    const pages = places[`${q.get('collection')} ${q.get('path')}`] || []
    const at = Number(q.get('cursor')) || 0
    return Response.json({ total: total ?? pages.flat().length, linking_records: pages[at] || [], cursor: at + 1 < pages.length ? String(at + 1) : null })
  }
}
const row = (who, ms, collection = FOLLOWERS.collection) => ({ did: `did:plc:${who}`, collection, rkey: keyAt(ms) })
const AT = `${FOLLOWERS.collection} ${FOLLOWERS.linkPath}`

await group('a key says when its record was made', () => {
  eq(tidMillis(tidFrom(NOW * 1000, 5)), NOW, 'there and back')
  ok(Math.abs(tidMillis(generateTid()) - Date.now()) < 1000, 'one made now')
  // Follows on the network (2027-01-02), whose own createdAt are 21:03:14.342 and 22:12:16.496.
  eq(['3n5ylh2zvxl2q', '3n5w6tltmop2z'].map((k) => new Date(tidMillis(k)).toISOString().slice(0, 19)), ['2026-12-31T21:03:14', '2026-12-30T22:12:16'], 'real ones')
  eq([null, '', 'self', '3JUI7KD54ZH2Y', '3jui7kd54zh2', 7, undefined].map(tidMillis), Array(7).fill(null), 'not one')
})

await group('which of the index’s rows count, and on which day', () => {
  const r = (did, rkey) => linkRecord({ did, rkey }, { me: ME, now: NOW })
  eq(r('did:plc:a', keyAt(NOW - DAY)), { did: 'did:plc:a', rkey: keyAt(NOW - DAY), createdAt: new Date(NOW - DAY).toISOString() }, 'someone’s, a day ago')
  eq([r(ME, keyAt(NOW)), r('', keyAt(NOW)), linkRecord(null)], [null, null, null], 'your own, and nobody’s')
  eq([r('did:plc:a', 'self'), r('did:plc:a', keyAt(Date.UTC(2009, 1, 1))), r('did:plc:a', keyAt(NOW + DAY))], [null, null, null], 'no moment in it, one from before there were any, one that hasn’t come')
  eq(r('did:plc:a', keyAt(NOW + 60 * 1000)).createdAt, new Date(NOW).toISOString(), 'a clock a minute ahead: now')
  const day = (iso, metric) => deriveEntries([linkRecord({ did: 'did:plc:a', rkey: keyAt(Date.parse(iso)) }, { now: NOW })], { ...followers, metric }).map((e) => [e.value.date, e.value.value])
  eq([day('2026-10-12T22:30:00Z', 'distinct'), day('2026-10-12T23:30:00Z', 'count')], [[['2026-10-12', 1]], [['2026-10-13', 1]]], 'the local day')
  const twice = [NOW, NOW - DAY].map((ms) => linkRecord({ did: 'did:plc:a', rkey: keyAt(ms) }, { now: NOW }))
  eq([deriveEntries(twice, followers).map((e) => e.value.date), deriveEntries(twice, mentions).length], [['2026-10-17'], 2], 'a person once, the first time; a record each time')
})

await group('a source that names you is another source than that collection of your own', () => {
  eq([sourceKey(followers), sourceKey(ownFollows)], ['app.bsky.graph.follow#.subject', 'app.bsky.graph.follow'], 'two keys')
  for (const c of [followers, mentions, unknown]) eq(sourceFromKey(sourceKey(c)), { collection: c.collection, linkPath: c.linkPath }, `${c.collection} back from its key`)
  eq([isLinked(followers), isLinked(ownFollows), isLinked({ collection: 'a.b.c', linkPath: '' }), isLinked(null)], [true, false, true, false], 'which is which; a place that can’t be read is still one')
  eq([knownSource(followers).name, knownSource(ownFollows).name, knownSource(ownFollows.collection).name, knownSource(unknown)], ['Bluesky followers', 'Bluesky follows', 'Bluesky follows', null], 'their names')
  eq([sourceName(followers), sourceName(unknown), sourceName(ownFollows), sourceName({ collection: 'a.b.c' })], ['your Bluesky followers', 'records that name you', 'your Bluesky follows', 'another app'], 'on a tracker’s page')
  eq([countsFrom(followers), countsFrom(unknown)], ['your Bluesky followers', 'records that name you'], 'in a challenge')
  eq(changesSource(ownFollows, followers), true, 'one for the other is another source')
  eq(connectionDefinition(followers) === connectionDefinition(ownFollows), false, 'and another count')
  eq(libraryOf({ substrate: 'number', connection: { collection: 'buzz.bookhive.book', metric: 'count', linkPath: '.x', filters: [{ path: 'status', op: 'eq', equals: 'buzz.bookhive.defs#finished' }] } }), null, 'never taken for Books')
})

await group('what is stored', () => {
  eq(cleanConnection({ ...followers, dateField: 'createdAt', filters: [{ path: 'a', op: 'exists' }] }), { collection: followers.collection, metric: 'distinct', linkPath: '.subject', field: 'did' }, 'no condition and no date: there is no record to read them from')
  eq(cleanConnection({ ...unknown, metric: 'sum', field: 'n' }), { collection: unknown.collection, metric: 'count', linkPath: '.subject' }, 'nothing to add up')
  eq([cleanConnection({ ...followers, linkPath: '' }), cleanConnection({ ...followers, linkPath: 7 })], [null, null], 'a place that can’t be read is no source, never your own records')
  eq(['.subject', MENTIONS.linkPath, 'subject', '', '. x', `.${'a'.repeat(512)}`, null].map(isLinkPath), [true, true, false, false, false, false, false], 'a place')
  const defs = ['number', 'challenge'].map((f) => JSON.parse(readFileSync(new URL(`../lexicons/app.ethogram.${f}.json`, import.meta.url), 'utf8')).defs.connection)
  eq(defs[0], defs[1], 'the two lexicons’ connection is one')
  eq([defs[0].properties.linkPath.type, defs[0].properties.linkPath.maxLength, defs[0].required.includes('linkPath')], ['string', 512, false], 'the field')
  const tracker = { uri: `at://${ME}/app.ethogram.number/3a`, substrate: 'number', value: { name: 'New followers', inputMethod: 'value', unit: 'followers', scale: 0, connection: { ...followers, connectedAt: '2026-10-10T08:00:00.000Z' } } }
  const template = templateFromTracker(tracker)
  eq(templateConnection({ substrate: 'number', template }), cleanConnection(followers), 'a challenge’s template says what, and never whose')
  ok(!JSON.stringify(template).includes(ME), 'nor its owner')
})

await group('in words', () => {
  const t = (connection, unit) => ({ value: { unit, connection } })
  eq([unitFor(t(followers, 'followers'), 1), unitFor(t(followers, 'followers'), 2), unitFor(t(followers, 'fans'), 1)], ['follower', 'followers', 'fans'], '1 follower, 2 followers, and a word of your own')
  eq([unitFor(t(mentions, 'mentions'), 1), unitFor(t({ ...mentions, metric: 'distinct' }, 'people'), 1)], ['mention', 'person'], '1 mention, 1 person')
  eq([followers, mentions, { ...mentions, metric: 'distinct' }, unknown, { ...unknown, metric: 'distinct' }, ownFollows].map((c) => wordsOfCount(c).many), ['followers', 'mentions', 'people', 'records', 'people', 'follows'], 'what is counted')
  ok(countsRecords(t(followers)) && countsRecords(t(mentions)), 'whole ones')
  const facts = (c, n) => previewFacts({ records: n, entries: deriveEntries(Array.from({ length: n }, (_, i) => linkRecord(row(`p${i}`, NOW - i * DAY), { now: NOW })), c), capped: false }, { now: new Date(NOW) })
  const words = (c, n) => previewWords(facts(c, n), { connection: c, unit: 'x' })
  eq([words(followers, 3).headline, words(followers, 1).headline, words(unknown, 2).headline], ['3 followers on 3 days', '1 follower on 1 day', '2 records on 2 days'], 'the preview')
  eq([words(followers, 0).headline, words(unknown, 0).headline], ['No followers yet', 'No records yet'], 'nobody yet')
  const undated = previewWords(previewFacts({ records: 3, entries: [], capped: false }, { now: new Date(NOW) }), { connection: unknown })
  eq([undated.headline, undated.empty], ['None of the 3 records can be counted', true], 'none with a moment in its key')
  eq(summaryRows({ ...followers, connectedAt: '2026-10-10T08:00:00.000Z' }).map((r) => r.id).includes('metric'), false, 'one way to count followers, so none is said')
  eq([metricTitle(mentions), metricTitle({ ...mentions, metric: 'distinct' })], ['How many mentions', 'How many people'], 'the two ways to count mentions')
  for (const s of LINK_SOURCES) for (const w of [s.about, s.gone, s.name, s.suggested]) ok(w && !/[—']/.test(w), `${s.name}: “${w}”`)
})

await group('the form: picking one, and going back', () => {
  const draft = { name: '', config: { unit: '' }, connection: {} }
  const picked = withSource(draft, sourceKey(followers))
  eq([picked.name, picked.config.unit, cleanConnection(picked.connection)], ['New followers', 'followers', { collection: followers.collection, metric: 'distinct', linkPath: '.subject', field: 'did' }], 'named, and counted by person')
  eq([connectionBlocker(picked.connection), metricOptions(sourceOf(picked.connection)).length], ['', 0], 'nothing more to choose')
  const own = withSource(picked, 'app.bsky.graph.follow')
  eq([own.connection.linkPath, own.connection.metric, own.connection.field, own.name, own.config.unit], [undefined, 'count', undefined, 'Bluesky follows', 'follows'], 'the accounts you follow instead')
  eq([withSource({ ...picked, name: 'Fans' }, sourceKey(mentions)).name, withSource(picked, sourceKey(mentions)).connection.metric], ['Fans', 'count'], 'a name you typed stays')
  const people = withMetric(withSource(draft, sourceKey(mentions)), 'distinct')
  eq([people.connection.field, people.config.unit, connectionBlocker(people.connection)], ['did', 'people', ''], 'by person: no field to ask for')
  eq(chooseMetric(people.connection, 'sum').metric, 'count', 'never a total')
  const filtered = { ...ownFollows, filters: [{ path: 'a', op: 'exists' }], dateField: 'when' }
  eq(chooseSource(filtered, sourceKey(followers)).filters, [], 'another record’s conditions go')
  eq([namePlaceholderFor(followers), namePlaceholderFor(mentions)], ['New followers', 'Mentions'], 'the name suggested')
})

await group('what else names you', async () => {
  const n = (records, distinct_dids = records) => ({ records, distinct_dids })
  const links = {
    'app.bsky.graph.follow': { '.subject': n(900) },
    'app.bsky.graph.block': { '.subject': n(12) },
    'app.bsky.graph.listblock': { '.subject': n(1) },
    'app.bsky.graph.listitem': { '.subject': n(40) },
    'app.ethogram.follow': { '.subject': n(8) },
    'sh.tangled.graph.follow': { '.subject': n(12) },
    'a.b.note': { '.to': n(30, 4), '.cc[].did': n(2) },
    'app.bsky.feed.post': { [MENTIONS.paths[1]]: n(3) },
    'not a name': { '.subject': n(5) },
    'x.y.z': { subject: n(5), '.ok': { records: 'many' } },
  }
  const others = otherLinks(links)
  eq(others.map((x) => `${sourceKey(x)} ${x.records}/${x.people}`), ['a.b.note#.to 30/4', 'sh.tangled.graph.follow#.subject 12/12', 'a.b.note#.cc[].did 2/2'], 'never who blocked or listed you, this app’s own, one we name already, or what isn’t a link')
  const shown = linkChoices(others)
  eq(shown.map((c) => c.title), ['Bluesky followers', 'Bluesky mentions', 'a.b.note', 'sh.tangled.graph.follow', 'a.b.note'], 'after the ones we name')
  eq(shown.slice(2).map((c) => c.description), ['30 records from 4 people, named in to', '12 records from 12 people', '2 records from 2 people, named in cc[].did'], 'how many, and where when there are two')
  eq(linkChoices(null, { query: 'mention' }).map((c) => c.title), ['Bluesky mentions'], 'searched')
  eq([otherLinks(null), otherLinks('x'), otherLinks({ 'a.b.c': null })], [[], [], []], 'nothing in it')
  index({}, { answer: () => Response.json({ links }) })
  eq([(await listOtherLinks(ME)).length, `${asked[0].origin}${asked[0].pathname}`, [...asked[0].searchParams]], [3, `${LINK_INDEX_URL}/links/all`, [['target', ME]]], 'asked of the index, with who you are and nothing else')
  index({}, { answer: () => Response.json({}) })
  ok(await fails(listOtherLinks(ME)), 'an answer with no links in it is a failure')
})

await group('reading: every page, whatever a page holds', async () => {
  index({ [AT]: [[row('a', NOW)], [], [row('b', NOW - DAY), row('c', NOW - 2 * DAY)]] })
  const all = await listLinkedRecords(ME, followers, { now: NOW })
  eq([all.records.map((r) => r.did.slice(8)), all.pages, all.capped, all.rows, all.empty], [['a', 'b', 'c'], 3, false, 3, false], 'an empty page with more to come isn’t the end')
  eq(Object.fromEntries(asked[0].searchParams), { target: ME, collection: FOLLOWERS.collection, path: '.subject', limit: '100' }, 'what is asked')
  index({ [AT]: [[row('a', NOW), { did: 'did:plc:b', collection: 'other.thing.x', rkey: keyAt(NOW) }, { did: 'nobody', collection: FOLLOWERS.collection, rkey: keyAt(NOW) }, null]] })
  eq((await listLinkedRecords(ME, followers, { now: NOW })).records.length, 1, 'what isn’t a row of it is left')
  index({ [AT]: [[{ did: 'did:plc:a', collection: FOLLOWERS.collection, rkey: 'self' }, { ...row('me', NOW), did: ME }]] })
  const odd = await listLinkedRecords(ME, followers, { now: NOW })
  eq([odd.records.length, odd.rows, odd.empty], [0, 1, false], 'somebody’s, on no day; and your own')
  index({})
  eq((await listLinkedRecords(ME, followers, { now: NOW })).empty, true, 'nothing at all')
  for (const [what, answer] of Object.entries({ 'a 502': () => Response.json({}, { status: 502 }), 'no records in it': () => Response.json({ total: 0 }), 'a page of HTML': () => new Response('<html>') })) {
    index({}, { answer })
    ok(await fails(listLinkedRecords(ME, followers, { now: NOW })), `${what} is a failure, never nobody`)
  }
  let n = 0
  index({}, { answer: () => (n++ ? Response.json({}, { status: 500 }) : Response.json({ total: 9, linking_records: [row('a', NOW)], cursor: '1' })) })
  ok(await fails(listLinkedRecords(ME, followers, { now: NOW })), 'and so is half of it')
})

await group('reading: no further back than the days wanted', async () => {
  const days = (from, to) => Array.from({ length: (to - from) * 10 }, (_, i) => row(`d${from * 10 + i}`, NOW - Math.floor(from + i / 10) * DAY))
  const pages = { [AT]: Array.from({ length: 12 }, (_, p) => days(p * 10, p * 10 + 10)) }
  index(pages)
  const some = await listLinkedRecords(ME, followers, { since: '2026-10-05', now: NOW })
  eq([asked.length, some.capped, deriveEntries(some.records, followers, 0, { since: '2026-10-05' }).length], [2, false, 14], 'two pages for two weeks')
  index(pages)
  const capped = await listLinkedRecords(ME, followers, { maxPages: 3, now: NOW })
  eq([asked.length, capped.capped, capped.records.length], [3, true, 300], 'and never past its limit')
  // One heard of late, long after it was made, doesn't end it.
  index({ [AT]: [[row('old', NOW - 90 * DAY), row('a', NOW)], [row('b', NOW - DAY)]] })
  eq((await listLinkedRecords(ME, followers, { since: '2026-10-10', now: NOW })).records.length, 3, 'an old one among the new')
  eq([stopsAtADay(followers), stopsAtADay(mentions), stopsAtADay({ ...mentions, metric: 'distinct' }), stopsAtADay({ ...unknown, metric: 'distinct' })], [true, true, false, false], 'not where a person is new only if they weren’t there before')
})

await group('a mention is filed two ways, and counted once', async () => {
  const post = (who, ms) => row(who, ms, MENTIONS.collection)
  const [one, other] = pathsOf(mentions).map((p) => `${MENTIONS.collection} ${p}`)
  ok(one !== other && pathsOf(followers).length === 1, 'two places, and one')
  const both = post('a', NOW)
  index({ [one]: [[both, post('b', NOW - DAY)]], [other]: [[both, post('c', NOW - 2 * DAY)]] })
  eq((await listLinkedRecords(ME, mentions, { now: NOW })).records.map((r) => r.did.slice(8)), ['a', 'b', 'c'], 'together, the newest first')
  // One place's read stopped at its limit, 24 days back: what the other has from before is no whole day.
  const aDay = (from) => Array.from({ length: 12 }, (_, i) => post(`p${from + i}`, NOW - (from + i) * DAY))
  index({ [one]: [aDay(0), aDay(12), aDay(24)], [other]: [[post('near', NOW - 3 * DAY), post('far', NOW - 90 * DAY)]] })
  const cut = await listLinkedRecords(ME, mentions, { maxPages: 2, now: NOW })
  const who = cut.records.map((r) => r.did.slice(8))
  eq([cut.capped, who.includes('near'), who.includes('far'), who.includes('p0')], [true, true, false, true], 'no further back than the shorter')
})

await group('whether anything has changed, asked without reading it', async () => {
  const mark = async (pages, total) => {
    index({ [AT]: pages }, { total })
    return (await sourceMark(null, ME, followers))?.mark
  }
  const a = await mark([[row('a', NOW)]], 400)
  eq([await mark([[row('a', NOW)]], 400), asked.length], [a, 1], 'the same, for one question')
  ok(a && a !== (await mark([[row('a', NOW)]], 399)) && a !== (await mark([[row('b', NOW)]], 400)), 'someone gone, or someone else')
  index({}, { answer: () => Response.json({}, { status: 500 }) })
  eq(await sourceMark(null, ME, followers), null, 'no answer is no mark')
  index({ [AT]: [[row('a', NOW)]] })
  const r = await listLinkedRecords(ME, followers, { now: NOW })
  index({ [AT]: [[row('b', NOW)]] })
  ok((await readMark(r)) !== (await readMark(await listLinkedRecords(ME, followers, { now: NOW }))), 'two reads that gave other records')
  index({ [AT]: [[row('a', NOW - DAY), { did: 'did:plc:z', collection: FOLLOWERS.collection, rkey: 'self' }]] })
  const p = await previewConnection(null, ME, followers)
  eq([p.records, p.entries.length, p.capped], [2, 1, false], 'a preview: how many there are, and the days of those that say')
})

await group('the ideas', () => {
  const now = new Date('2026-10-18T20:20')
  const f = presetFields(PRESETS['online-followers'], { now })
  eq([cleanConnection(f.connection), f.unit, f.goal.countFrom, f.goal.aggregation], [cleanConnection(followers), 'followers', 'start', 'sum'], 'New followers, toward a figure for the year')
  const m = presetFields(PRESETS['online-mentions'], { now })
  eq([cleanConnection(m.connection), m.unit, m.goal ?? null], [cleanConnection(mentions), 'mentions', null], 'Mentions, with none')
  eq(Object.values(PRESETS).filter((p) => isLinked(p.connection)).map((p) => p.id), ['online-followers', 'online-mentions'], 'and no other')
})

console.log(`\ncheck-links: ${checks - failures} of ${checks} checks passed`)
process.exit(failures ? 1 : 0)
