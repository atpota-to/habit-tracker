#!/usr/bin/env node
/**
 * check-connection — auto-tracking's form model (src/utils/connectionForm.js,
 * plan P6.9): where it counts from, what it counts, conditions, what stops a
 * save, the preview's figures and words, and the connected summary.
 *
 *   node scripts/check-connection.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'Europe/London'

import * as C from '../src/utils/connectionForm.js'
import { cleanConnection, countsRecords, datedByKey, deriveEntries, partialReadFloor, startOfLocalDay, tidTime, unitFor, usualDateField } from '../src/utils/connection.js'
import { listForeignRecords } from '../src/services/connectionService.js'
import { createBlocker, kindOf, pickKind } from '../src/utils/trackerForm.js'
import { EMPTY_DRAFT } from '../src/utils/trackerDraft.js'
import { connectionNoteWords } from '../src/screens/tracker/settings/connectionNote.js'

let failures = 0
let checks = 0
function ok(cond, what) {
  checks++
  if (!cond) {
    failures++
    console.error(`  ✗ ${what}`)
  }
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
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b)
const EM_DASH = /—/
const NOW = new Date(2026, 9, 18, 20, 20) // Sunday 18 October 2026, 20:20 local

group('sources: known apps by name, the rest by NSID, ours and singletons hidden', () => {
  const repo = [
    'to.atpota.tracker.number',
    'to.atpota.tracker.entry',
    'app.bsky.actor.profile',
    'xyz.statusphere.status',
    'app.bsky.feed.like',
    'app.bsky.feed.post',
    'fm.teal.alpha.feed.play',
    'chat.bsky.actor.declaration',
    'app.bsky.graph.follow',
    'app.bsky.feed.post', // a duplicate
    'not-an-nsid',
  ]
  const choices = C.sourceChoices(repo)
  ok(
    same(
      choices.map((c) => c.value),
      ['app.bsky.feed.post', 'fm.teal.alpha.feed.play', 'app.bsky.feed.like', 'app.bsky.graph.follow', 'xyz.statusphere.status'],
    ),
    `known first, then the rest: ${choices.map((c) => c.value)}`,
  )
  ok(choices[0].title === 'Bluesky posts' && choices[0].description === 'Each post you write' && choices[0].known, 'Bluesky posts by name')
  ok(choices[1].title === 'teal.fm plays', 'teal.fm plays by name')
  const other = choices.find((c) => c.value === 'xyz.statusphere.status')
  ok(other.title === 'xyz.statusphere.status' && other.description === 'From statusphere.xyz' && !other.known, 'an unknown app by its NSID and domain')
  ok(C.isHiddenSource('to.atpota.tracker.entry') && C.isHiddenSource('to.atpota.tracker') && C.isHiddenSource('app.bsky.actor.profile'), 'our records and singletons are hidden')
  ok(!C.isHiddenSource('app.bsky.feed.post'), 'posts are not hidden')
  ok(same(C.sourceChoices(repo, { query: 'teal' }).map((c) => c.value), ['fm.teal.alpha.feed.play']), 'search by name')
  ok(same(C.sourceChoices(repo, { query: 'statusphere' }).map((c) => c.value), ['xyz.statusphere.status']), 'search by NSID or domain')
  ok(same(C.sourceChoices(repo, { query: 'like' }).map((c) => c.value), ['app.bsky.feed.like']), 'search by line')
  ok(C.sourceChoices([], {}).length === 0 && C.sourceChoices(null).length === 0, 'nothing in the repo, nothing to choose')
  ok(C.authorityOf('fm.teal.alpha.feed.play') === 'feed.alpha.teal.fm' && C.authorityOf('a.b') === '', 'authority words')
  ok(C.recordsWords(1, C.sourceOf('app.bsky.feed.post')) === '1 post' && C.recordsWords(1200, C.sourceOf('app.bsky.feed.post')) === '1,200 posts', 'records in words')
  ok(C.recordsWords(2, C.sourceOf('xyz.statusphere.status')) === '2 records', 'unknown records are records')
})

group('typing a collection name', () => {
  ok(C.typedError('') === '' && C.typedError('  ') === '', 'nothing typed, no error yet')
  ok(C.typedError('posts') === 'Write it like app.bsky.feed.post', 'a word is not an NSID')
  ok(C.typedError('app.bsky') !== '', 'two parts are not enough')
  ok(C.typedError(' xyz.statusphere.status ') === '', 'a real NSID passes, trimmed')
  // What the list hides on purpose can't be typed in either.
  ok(/this app's own records/.test(C.typedError('to.atpota.tracker.entry')), `our own records: ${C.typedError('to.atpota.tracker.entry')}`)
  ok(/one of those per account/.test(C.typedError('app.bsky.actor.profile')), 'a one-per-account record')
  ok(C.connectionBlocker({ collection: 'to.atpota.tracker.entry', metric: 'count' }) === 'Pick records from another app', 'the blocker says so too')
  ok(C.readyConnection({ collection: 'app.bsky.actor.profile', metric: 'count' }) === null, 'and nothing previews it')
})

group('what it counts: three ways, in words', () => {
  const posts = C.metricOptions(C.sourceOf('app.bsky.feed.post'))
  ok(same(posts.map((m) => m.value), ['count', 'distinct', 'sum']), 'count, new ones, a total')
  ok(posts[0].title === 'How many posts' && /Each post counts once/.test(posts[0].description), 'count names the record')
  ok(C.needsField('distinct') && C.needsField('sum') && !C.needsField('count'), 'only new ones and a total read a field')
  // The examples fit the source: no artists in posts.
  ok(/a new language/.test(posts[1].description) && !/artist|minutes/.test(posts[1].description + posts[2].description), `posts' examples: ${posts[1].description} / ${posts[2].description}`)
  ok(posts[2].description === 'Adds up a number in each post.', `a total of posts: ${posts[2].description}`)
  const plays = C.metricOptions(C.sourceOf('fm.teal.alpha.feed.play'))
  ok(/a new artist/.test(plays[1].description) && /seconds played/.test(plays[2].description), `plays' examples: ${plays[1].description} / ${plays[2].description}`)
  const other = C.metricOptions(C.sourceOf('xyz.statusphere.status'))
  ok(other[1].description === 'A value counts the first time it shows up.' && other[2].description === 'Adds up a number in each record.', 'an unknown app gets no example')
  ok(C.metricTitle({ collection: 'app.bsky.feed.post', metric: 'count' }) === 'How many posts', 'the chosen card names it')
  ok(C.metricTitle({ collection: 'fm.teal.alpha.feed.play', metric: 'distinct' }) === 'How many new ones' && C.metricTitle({ metric: 'nonsense' }) === 'How many records', 'new ones; unknown is a count')
  for (const m of [...posts, ...plays]) ok(!EM_DASH.test(m.title + m.description), `no em dash in ${m.value}`)
})

group('fields a sample offers', () => {
  const fields = [
    { path: '$type', preview: 'fm.teal.alpha.feed.play' },
    { path: 'artistName', preview: 'Nick Drake' },
    { path: 'artists', preview: '[1]', array: true },
    { path: 'artists.artistName', preview: 'Nick Drake' },
    { path: 'duration', preview: '245' },
    { path: 'playedTime', preview: '2026-10-18T19:02:00.000Z' },
    { path: 'createdAt', preview: '2026-10-18T19:02:05.000Z' },
    { path: 'trackName', preview: 'A very long track name that goes on and on' },
    { path: 'empty', preview: '' },
  ]
  const sum = C.fieldChoices(fields, 'sum')
  ok(same(sum.map((f) => f.value), ['duration']), `a total reads numbers only: ${sum.map((f) => f.value)}`)
  const distinct = C.fieldChoices(fields, 'distinct')
  ok(same(distinct.map((f) => f.value), ['artistName', 'artists.artistName', 'duration', 'trackName']), `new ones skip lists, type tags, dates and blanks: ${distinct.map((f) => f.value)}`)
  ok(distinct.find((f) => f.value === 'trackName').sub.endsWith('…') && distinct.find((f) => f.value === 'trackName').sub.length <= 24, 'long previews are cut')
  ok(C.fieldChoices(fields, 'distinct', 2).length === 2, 'capped')
  ok(same(C.dateChoices(fields).map((f) => f.value), ['createdAt', 'playedTime']), 'dates, createdAt first')
  ok(C.isDateLike('2026-10-18T19:02:00Z') && !C.isDateLike('2026-10-18') && !C.isDateLike('245'), 'date-like previews')
})

group('the draft: source, metric, conditions', () => {
  const e = C.editableConnection(null)
  ok(e.metric === 'count' && e.dateField === 'createdAt' && same(e.filters, []), 'a fresh count on createdAt')
  ok(C.editableConnection({ collection: 'fm.teal.alpha.feed.play', metric: 'count' }).dateField === 'playedTime', 'a stored teal.fm one spells out playedTime')
  // A date field left blank is the source's usual one, never createdAt by accident.
  ok(usualDateField('fm.teal.alpha.feed.play') === 'playedTime' && usualDateField('xyz.statusphere.status') === 'createdAt', 'usual date fields')
  ok(same(cleanConnection({ collection: 'fm.teal.alpha.feed.play', metric: 'count', dateField: ' ' }), { collection: 'fm.teal.alpha.feed.play', metric: 'count', dateField: 'playedTime' }), 'blank on teal.fm is playedTime')
  ok(same(cleanConnection({ collection: 'app.bsky.feed.post', metric: 'count', dateField: '' }), { collection: 'app.bsky.feed.post', metric: 'count' }), 'blank on posts is createdAt (not stored)')
  const stored = { collection: 'app.bsky.feed.post', metric: 'count', filters: [{ path: 'embed.$type', op: 'eq', equals: 'app.bsky.embed.external' }], connectedAt: '2026-10-06T09:00:00.000Z' }
  const ed = C.editableConnection(stored)
  ok(ed.filters[0].id && ed.filters[0].path === 'embed.$type' && ed.connectedAt === stored.connectedAt && stored.filters[0].id === undefined, 'conditions get row ids, the stored one is untouched')
  ok(same(cleanConnection(ed), cleanConnection(stored)), 'row ids never reach the record')

  let c = C.chooseSource(null, 'fm.teal.alpha.feed.play')
  ok(c.collection === 'fm.teal.alpha.feed.play' && c.dateField === 'playedTime', 'teal.fm plays date by playedTime')
  c = C.chooseMetric(c, 'distinct')
  c = { ...c, field: 'artistName' }
  c = C.addCondition(c)
  c = C.updateCondition(c, c.filters[0].id, { path: 'trackName', op: 'contains', equals: 'Live' })
  ok(c.filters.length === 1 && c.filters[0].equals === 'Live', 'a condition edits in place')
  const back = C.chooseSource(c, 'app.bsky.feed.post')
  ok(back.dateField === 'createdAt' && back.field === undefined && back.filters.length === 0 && back.metric === 'distinct', 'another source drops the field and conditions, and takes its date')
  const custom = C.chooseSource({ ...c, dateField: 'endedAt' }, 'app.bsky.feed.post')
  ok(custom.dateField === 'endedAt', 'a date field changed by hand stays')
  ok(C.chooseSource(c, 'fm.teal.alpha.feed.play').field === 'artistName', 'the same source changes nothing')
  ok(C.chooseMetric(c, 'count').field === undefined && C.chooseMetric(c, 'nonsense').metric === 'count', 'counting reads no field; unknown is a count')
  const two = C.addCondition(c)
  const gone = C.removeCondition(two, two.filters[0].id)
  ok(gone.filters.length === 1 && gone.filters[0].id === two.filters[1].id, 'remove takes the right row')
})

group('what stops a save', () => {
  ok(C.connectionBlocker(null) === '', 'no connection, nothing to say')
  ok(C.connectionBlocker({ metric: 'count' }) === 'Pick where it counts from', 'a source first')
  ok(C.connectionBlocker({ collection: 'posts' }) === 'Name the records like app.bsky.feed.post', 'a real NSID')
  ok(C.connectionBlocker({ collection: 'app.bsky.feed.post', metric: 'count' }) === '', 'a count needs nothing else')
  ok(C.connectionBlocker({ collection: 'fm.teal.alpha.feed.play', metric: 'distinct' }) === 'Choose the field it reads', 'new ones need a field')
  ok(C.connectionBlocker({ collection: 'fm.teal.alpha.feed.play', metric: 'sum', field: ' ' }) === 'Choose the field it reads', 'a total needs a field')
  ok(C.connectionBlocker({ collection: 'app.bsky.feed.post', filters: [{ path: '', op: 'eq', equals: '' }] }) === '', 'a blank condition row is ignored')
  ok(C.connectionBlocker({ collection: 'app.bsky.feed.post', filters: [{ path: 'langs', op: 'eq', equals: '' }] }) === 'Finish or remove the condition', 'a half condition stops it')
  ok(C.connectionBlocker({ collection: 'app.bsky.feed.post', filters: [{ path: 'reply', op: 'absent' }] }) === '', 'is empty needs no value')
  ok(C.conditionError({ path: '', equals: 'en' }) === 'Name the field this checks', 'a value with no field')
  ok(C.conditionError({ path: 'langs', op: 'contains', equals: '' }) === 'Give it a value to match', 'a field with no value')
  ok(C.readyConnection({ collection: 'app.bsky.feed.post', metric: 'sum' }) === null, 'not ready while blocked')
  ok(same(C.readyConnection({ collection: 'app.bsky.feed.post', metric: 'count', dateField: 'createdAt', filters: [] }), { collection: 'app.bsky.feed.post', metric: 'count' }), 'ready is the clean record')

  // The create flow's blocker follows it.
  const auto = pickKind({ ...EMPTY_DRAFT, name: 'Posts' }, 'auto')
  ok(kindOf(auto) === 'auto', 'From another app is the auto kind')
  ok(/to continue$/.test(createBlocker(auto)), `a fresh auto draft says why: ${createBlocker(auto)}`)
  // Where it counts from comes before the name on its step, and names it.
  const blank = pickKind(EMPTY_DRAFT, 'auto')
  ok(createBlocker(blank) === 'Pick where it counts from to continue', `nothing chosen, nothing named: ${createBlocker(blank)}`)
  ok(/Name/i.test(createBlocker({ ...blank, connection: { collection: 'app.bsky.feed.post', metric: 'count' } })), `then the name: ${createBlocker({ ...blank, connection: { collection: 'app.bsky.feed.post', metric: 'count' } })}`)
  ok(createBlocker({ ...auto, connection: { collection: 'to.atpota.tracker.entry', metric: 'count' } }) === 'Pick records from another app to continue', 'never our own records')
  const teal = { ...auto, connection: { collection: 'fm.teal.alpha.feed.play', metric: 'distinct' } }
  ok(createBlocker(teal) === 'Choose the field it reads to continue', `create needs the field too: ${createBlocker(teal)}`)
  ok(createBlocker({ ...teal, connection: { ...teal.connection, field: 'artistName' } }) === '', 'and then it can be made')
})

group('conditions and the disclosure meta in words', () => {
  ok(C.conditionWords({ path: 'embed.$type', op: 'eq', equals: 'app.bsky.embed.external' }) === 'embed.$type is app.bsky.embed.external', 'is')
  ok(C.conditionWords({ path: 'reply', op: 'absent' }) === 'reply is empty', 'is empty')
  ok(C.conditionWords({ path: '', op: 'eq', equals: 'x' }) === '', 'no field, no words')
  ok(C.refineMeta({ collection: 'app.bsky.feed.post', filters: [] }) === 'None', 'none')
  ok(C.refineMeta({ collection: 'app.bsky.feed.post', filters: [{ path: 'langs' }, { path: '' }] }) === '1 condition', 'one, blank rows not counted')
  ok(C.refineMeta({ collection: 'app.bsky.feed.post', dateField: 'indexedAt', filters: [{ path: 'a' }, { path: 'b' }] }) === '2 conditions · indexedAt', 'a changed date shows')
  ok(C.refineMeta({ collection: 'fm.teal.alpha.feed.play', dateField: 'playedTime' }) === 'None', "a source's own date is not a change")
})

group('a tracker draft: name and unit follow the source until typed', () => {
  const auto = pickKind(EMPTY_DRAFT, 'auto')
  let d = C.withSource(auto, 'app.bsky.feed.post')
  ok(d.name === 'Bluesky posts' && d.config.unit === 'posts' && d.connection.collection === 'app.bsky.feed.post', `filled in: ${d.name} / ${d.config.unit}`)
  d = C.withSource(d, 'fm.teal.alpha.feed.play')
  ok(d.name === 'teal.fm plays' && d.config.unit === 'plays' && d.connection.dateField === 'playedTime', 'another known source replaces what it filled in')
  d = C.withSource({ ...d, name: 'Songs' }, 'app.bsky.feed.like')
  ok(d.name === 'Songs' && d.config.unit === 'likes', 'a typed name stays')
  d = C.withSource(d, 'xyz.statusphere.status')
  ok(d.name === 'Songs' && d.config.unit === '', 'an unknown source fills nothing in and clears its own unit')
  let m = C.withSource(auto, 'fm.teal.alpha.feed.play')
  m = C.withMetric(m, 'distinct')
  ok(m.connection.metric === 'distinct' && m.config.unit === '', 'new ones are not plays')
  m = C.withMetric({ ...m, config: { ...m.config, unit: 'artists' } }, 'sum')
  ok(m.config.unit === 'artists', 'a typed unit stays')
  m = C.withMetric({ ...m, config: { ...m.config, unit: '' } }, 'count')
  ok(m.config.unit === 'plays', 'back to a count, the unit comes back')
})

group('the preview: figures', () => {
  ok(C.previewFacts(null) === null, 'no result, no facts')
  const conn = { collection: 'app.bsky.feed.post', metric: 'count' }
  const day = (off, h = 12) => new Date(2026, 9, 18 - off, h).toISOString()
  const posts = [day(0), day(0, 9), day(0, 8), day(1), day(3), day(3), day(10), day(40)].map((createdAt) => ({ text: 'x', createdAt }))
  const res = { records: posts.length, entries: deriveEntries(posts, conn, 0), capped: false }
  const f = C.previewFacts(res, { scale: 0, now: NOW })
  ok(f.records === 8 && f.days === 5 && f.total === 8 && f.today === 3 && f.past === 4, `days, total, today, past: ${JSON.stringify(f)}`)
  ok(same(f.last7, [null, null, null, 2, null, 1, 3]) && f.dates[6] === '2026-10-18' && f.dates[0] === '2026-10-12', `the last seven days: ${f.last7}`)
  ok(f.firstDate === '2026-09-08', 'the first day')
  const since = C.previewFacts(res, { scale: 0, now: NOW, connectedAt: new Date(2026, 9, 15, 9).toISOString() })
  ok(since.past === 2, `a connected tracker's past ends at connectedAt: ${since.past}`)
  const scaled = C.previewFacts({ records: 1, entries: [{ value: { date: '2026-10-18', value: 25 } }] }, { scale: 1, now: NOW })
  ok(scaled.today === 2.5 && scaled.total === 2.5, 'figures are real numbers, not scaled')
})

group('the preview: words', () => {
  const s = { collection: 'app.bsky.feed.post', metric: 'count' }
  const facts = { records: 8, capped: false, days: 5, total: 8, past: 4, today: 3, last7: [], dates: [] }
  let w = C.previewWords(facts, { connection: s, unit: 'posts' })
  ok(w.headline === '8 posts on 5 days', `count headline: ${w.headline}`)
  ok(w.today === 'Today: 3 posts.', `today: ${w.today}`)
  ok(C.previewWords(facts, { connection: s, unit: 'kg' }).today === 'Today: 3 posts.', 'a count is records, whatever the unit')
  ok(w.past === '4 of those days are before today, so they come in only if you bring in past history.', `past: ${w.past}`)
  ok(w.capped === '' && !w.empty, 'not capped')
  w = C.previewWords({ ...facts, past: 5 }, { connection: s })
  ok(w.past.startsWith('All of those days are before today'), `all past: ${w.past}`)
  w = C.previewWords({ ...facts, days: 1, past: 1 }, { connection: s })
  ok(w.past === 'That day is before today, so it comes in only if you bring in past history.', `one day: ${w.past}`)
  w = C.previewWords({ ...facts, past: 0, today: null }, { connection: s })
  ok(w.past === '' && w.today === 'Today: none yet.', 'nothing past, nothing today')
  w = C.previewWords({ ...facts, past: 2 }, { connection: s, connectedAt: new Date(2026, 9, 6, 9).toISOString() })
  ok(/before it was connected on /.test(w.past), `connected: ${w.past}`)
  w = C.previewWords({ ...facts, capped: true, records: 4000 }, { connection: s })
  ok(w.capped === "It read your latest 4,000 posts. Older ones aren't counted.", `capped: ${w.capped}`)
  w = C.previewWords({ ...facts, total: 57 }, { connection: { collection: 'fm.teal.alpha.feed.play', metric: 'distinct', field: 'artistName' }, unit: 'artists' })
  ok(w.headline === '57 different values over 5 days' && w.today === 'Today: 3 artists.', `distinct: ${w.headline} / ${w.today}`)
  w = C.previewWords({ ...facts, total: 1234.5 }, { connection: { collection: 'fm.teal.alpha.feed.play', metric: 'sum', field: 'duration' }, unit: 'seconds' })
  ok(w.headline === '1,234.5 seconds in all, over 5 days', `sum: ${w.headline}`)
  w = C.previewWords({ ...facts, records: 0, days: 0 }, { connection: s })
  ok(w.empty && w.headline === 'No posts in your account yet' && w.today === 'It starts counting with the next one.', `none at all: ${w.headline}`)
  w = C.previewWords({ ...facts, days: 0 }, { connection: { ...s, filters: [{ path: 'langs', op: 'eq', equals: 'fr' }] } })
  ok(w.empty && w.headline === 'None of your 8 posts count' && /conditions/.test(w.today), `none match: ${w.headline} / ${w.today}`)
  for (const v of Object.values(w)) if (typeof v === 'string') ok(!EM_DASH.test(v), 'no em dash')
  ok(C.last7Label({ dates: ['2026-10-17', '2026-10-18'], last7: [null, 2] }) === 'Last 7 days: 2026-10-17: none, 2026-10-18: 2', 'the bars have words')
  ok(
    C.last7Label({ dates: ['2026-10-17', '2026-10-18'], last7: [1, 2] }, { connection: s }) === 'Last 7 days: 2026-10-17: 1 post, 2026-10-18: 2 posts',
    `the day apart from its figure, in records: ${C.last7Label({ dates: ['2026-10-17', '2026-10-18'], last7: [1, 2] }, { connection: s })}`,
  )
  ok(C.last7Label({ dates: ['2026-10-18'], last7: [245] }, { connection: { collection: 'fm.teal.alpha.feed.play', metric: 'sum', field: 'duration' }, unit: 'seconds' }) === 'Last 7 days: 2026-10-18: 245 seconds', 'a total in its unit')
  // Already brought in: the past words say so, not "only if you bring it in".
  w = C.previewWords({ ...facts, past: 2 }, { connection: s, connectedAt: new Date(2026, 9, 6, 9).toISOString(), backfilledAt: new Date(2026, 9, 7, 9).toISOString() })
  ok(/before it was connected on .+\. They were brought in on /.test(w.past) && !/only if/.test(w.past), `brought in: ${w.past}`)
  // Brought in, then counted another way: those days hold the old count, so
  // the preview claims nothing about them (the checkbox and the note do).
  w = C.previewWords({ ...facts, past: 2 }, { connection: s, connectedAt: new Date(2026, 9, 6, 9).toISOString(), backfilledAt: new Date(2026, 9, 7, 9).toISOString(), changed: true })
  ok(w.past === '' && w.headline === '8 posts on 5 days', `brought in, then changed: '${w.past}'`)
  w = C.previewWords({ ...facts, past: 2 }, { connection: s, connectedAt: new Date(2026, 9, 6, 9).toISOString(), changed: true })
  ok(/only if you bring in past history/.test(w.past), `changed, never brought in: ${w.past}`)
  // Connecting again: some of those days are already counted, so no past line.
  w = C.previewWords({ ...facts, past: 4 }, { connection: s, counted: true })
  ok(w.past === '' && w.today === 'Today: 3 posts.', `connecting again: '${w.past}'`)
})

group('connected: the settings summary', () => {
  const rows = C.summaryRows({
    collection: 'fm.teal.alpha.feed.play',
    metric: 'distinct',
    field: 'artistName',
    dateField: 'playedTime',
    filters: [{ path: 'trackName', op: 'contains', equals: 'Live' }],
    connectedAt: '2026-10-06T09:00:00.000Z',
  })
  ok(same(rows.map((r) => r.id), ['source', 'metric', 'field', 'filters', 'since', 'past']), `rows (playedTime is teal.fm's own date): ${rows.map((r) => r.id)}`)
  ok(rows[0].value === 'teal.fm plays' && rows[1].value === 'How many new ones' && rows[2].value === 'artistName' && rows[3].value === 'trackName contains Live', `in words: ${rows.map((r) => r.value)}`)
  ok(rows[5].value === 'Not brought in', 'not imported yet')
  const odd = C.summaryRows({ collection: 'app.bsky.feed.post', metric: 'count', dateField: 'indexedAt', connectedAt: '2026-10-06T09:00:00.000Z' })
  ok(odd.find((r) => r.id === 'date')?.value === 'indexedAt' && odd[1].value === 'How many posts', 'a date of its own shows')
  const plain = C.summaryRows({ collection: 'app.bsky.feed.post', metric: 'count', connectedAt: '2026-10-06T09:00:00.000Z', backfilledAt: '2026-10-07T09:00:00.000Z' })
  ok(same(plain.map((r) => r.id), ['source', 'metric', 'since', 'past']) && /^Brought in /.test(plain[3].value), 'a plain count on createdAt, imported')
  ok(C.summaryRows(null).length === 0, 'no connection, no rows')
  ok(C.changesSource({ collection: 'a.b.c' }, { collection: 'a.b.d' }) && !C.changesSource({ collection: 'a.b.c' }, { collection: ' a.b.c ' }) && !C.changesSource(null, { collection: 'a.b.c' }), 'a new source is a change')
  ok(C.connectedDay({ connectedAt: new Date(2026, 9, 6, 9).toISOString() }) === '2026-10-06' && C.connectedDay(null) === '', 'the connected day')
})

group('new ones are new across the whole collection, before or after connecting', () => {
  const conn = { collection: 'fm.teal.alpha.feed.play', metric: 'distinct', field: 'artistName', dateField: 'playedTime' }
  const play = (artistName, y, m, d) => ({ artistName, playedTime: new Date(y, m, d, 12).toISOString() })
  const plays = [play('Nick Drake', 2026, 8, 1), play('Bon Iver', 2026, 9, 10), play('Nick Drake', 2026, 9, 12), play('Neil Young', 2026, 9, 12), play('Bon Iver', 2026, 9, 14)]
  const all = deriveEntries(plays, conn, 0)
  ok(same(all.map((e) => [e.value.date, e.value.value]), [['2026-09-01', 1], ['2026-10-10', 1], ['2026-10-12', 1]]), `first seen, all of it: ${JSON.stringify(all.map((e) => e.value))}`)
  // The forward sync's window (since connectedAt) must not call an old artist new.
  const forward = deriveEntries(plays, conn, 0, { since: '2026-10-11' })
  ok(same(forward.map((e) => [e.value.date, e.value.value]), [['2026-10-12', 1]]), `played before connecting, not new after: ${JSON.stringify(forward.map((e) => e.value))}`)
  // A list field (a post's langs) counts its values, not each record's list.
  const post = (langs, d) => ({ text: 'x', langs, createdAt: new Date(2026, 9, d, 12).toISOString() })
  const langs = deriveEntries([post(['en'], 1), post(['en'], 2), post(['en', 'fr'], 3), post(['fr'], 4), post([], 5)], { collection: 'app.bsky.feed.post', metric: 'distinct', field: 'langs' }, 0)
  ok(same(langs.map((e) => [e.value.date, e.value.value]), [['2026-10-01', 1], ['2026-10-03', 1]]), `new languages: ${JSON.stringify(langs.map((e) => e.value))}`)
  const nums = deriveEntries([{ n: 1, createdAt: new Date(2026, 9, 1, 12).toISOString() }, { n: '1', createdAt: new Date(2026, 9, 2, 12).toISOString() }], { collection: 'a.b.c', metric: 'distinct', field: 'n' }, 0)
  ok(nums.length === 1, 'a value is its text')
  // A count or a total still just drops the days before the window.
  const count = deriveEntries(plays, { ...conn, metric: 'count' }, 0, { since: '2026-10-11' })
  ok(same(count.map((e) => [e.value.date, e.value.value]), [['2026-10-12', 2], ['2026-10-14', 1]]), 'a count in the window')
})

group('settings: where it can be connected, and what a save does', () => {
  const tracker = (inputMethod, extra = {}) => ({ uri: 'at://did:plc:x/to.atpota.tracker.number/t', value: { name: 'X', inputMethod, ...extra } })
  ok(same(C.connectOffer(tracker('counter'), 0), { can: true, why: '' }), 'an empty count can be connected')
  ok(same(C.connectOffer(tracker('value'), 7), { can: false, why: 'logged' }), 'one with days logged points to a new tracker')
  ok(same(C.connectOffer(tracker('rating'), 0), { can: false, why: 'rating' }), 'a rating never counts records')
  ok(same(C.connectOffer(tracker('value'), 7, 0), { can: true, why: 'again' }), 'every day counted from another app: it can connect again')
  ok(same(C.connectOffer(tracker('value'), 7, 1), { can: false, why: 'logged' }), 'one day logged by hand: a new tracker')
  ok(same(C.connectOffer(tracker('rating'), 7, 0), { can: false, why: 'rating' }), 'a rating, whatever it has')
  ok(C.sourceLocked(3) && !C.sourceLocked(0), 'the source is fixed once it has counted')
  // The days a save leaves as they are, so the precision it can write.
  const e = (date, auto = true) => ({ value: { date, value: 1, ...(auto ? { auto: true } : {}) } })
  const days = [e('2026-09-30'), e('2026-10-05'), e('2026-10-06'), e('2026-10-18')]
  const at = { collection: 'app.bsky.feed.post', metric: 'count', connectedAt: new Date(2026, 9, 6, 9).toISOString() }
  ok(C.keptDays(days, at, NOW) === 2, `before the connected day: ${C.keptDays(days, at, NOW)}`)
  ok(C.keptDays(days, null, NOW) === 3 && C.keptDays([], at, NOW) === 0 && C.keptDays(null, null, NOW) === 0, 'connecting again keeps the days before today; none, none')
  ok(C.metricChanged(at, { ...at, metric: 'sum', field: 'x' }) && !C.metricChanged(at, { ...at, filters: [] }) && !C.metricChanged(null, { metric: 'sum' }) && !C.metricChanged({ collection: 'a.b.c' }, { collection: 'a.b.c', metric: 'count' }), 'another way of counting')
  ok(C.shapeScale('sum', 2) === 2 && C.shapeScale('count', 2) === 0 && C.shapeScale('distinct', 3) === 0, 'a total takes its precision; counting is whole numbers')
  ok(C.shapeScale('sum', 2, { storedScale: 0, kept: 4 }) === 0 && C.shapeScale('count', 0, { storedScale: 2, kept: 1 }) === 2 && C.shapeScale('sum', 1, { storedScale: 0, kept: 0 }) === 1, 'kept days keep the stored precision')
  const stored = { collection: 'app.bsky.feed.post', metric: 'count', connectedAt: '2026-10-06T09:00:00.000Z' }
  ok(!C.definitionChanged(stored, C.editableConnection(stored)), 'opening it changes nothing')
  ok(!C.definitionChanged(stored, { ...C.editableConnection(stored), filters: [{ id: 'a', path: '', op: 'eq', equals: '' }] }), 'a blank condition row changes nothing')
  ok(C.definitionChanged(stored, { ...C.editableConnection(stored), filters: [{ id: 'a', path: 'embed.$type', op: 'eq', equals: 'app.bsky.embed.external' }] }), 'a condition is a change')
  ok(C.definitionChanged(null, { collection: 'app.bsky.feed.post' }) && !C.definitionChanged(null, { metric: 'count' }), 'a first source is a change, nothing chosen is not')
  const recount = C.recountWords(stored, { ...stored, metric: 'distinct', field: 'langs' })
  ok(/^Saving counts the days since .+ again, the new way\.$/.test(recount), `what a save recounts: ${recount}`)
  const imported = C.recountWords({ ...stored, backfilledAt: '2026-10-07T09:00:00.000Z' }, { ...stored, metric: 'distinct', field: 'langs' })
  ok(/keep the old count unless you bring them in again\.$/.test(imported), `brought in before: ${imported}`)
  ok(C.recountWords(stored, C.editableConnection(stored)) === '' && C.recountWords(stored, { ...stored, collection: 'app.bsky.feed.like' }) === '', 'nothing to say unchanged, or for a new source')
  ok(C.checkinStopWords(['Morning']) === 'The Morning check-in stops asking for it.', 'one check-in')
  ok(C.checkinStopWords(['Morning check-in', 'Evening']) === 'The Morning and Evening check-ins stop asking for it.' && C.checkinStopWords([]) === '', 'two, and none')
})

group('the unit follows the source until typed', () => {
  const post = { collection: 'app.bsky.feed.post', metric: 'count' }
  const play = { collection: 'fm.teal.alpha.feed.play', metric: 'count' }
  ok(C.followUnit('', null, post) === 'posts' && C.followUnit('posts', post, play) === 'plays', 'filled in, then replaced')
  ok(C.followUnit('posts', post, { ...post, metric: 'distinct' }) === '' && C.followUnit('', { ...post, metric: 'distinct' }, post) === 'posts', 'new ones are not posts; back to a count')
  ok(C.followUnit('links', post, play) === 'links', 'a typed unit stays')
  ok(C.namePlaceholderFor(post) === 'Bluesky posts' && C.namePlaceholderFor({ collection: 'xyz.statusphere.status' }) === 'Status' && C.namePlaceholderFor(null) === 'Posts', 'a name to suggest')
})

group('a connected count reads in its own words', () => {
  const posts = { value: { unit: 'posts', connection: { collection: 'app.bsky.feed.post', metric: 'count' } } }
  ok(unitFor(posts, 1) === 'post' && unitFor(posts, 2) === 'posts' && unitFor(posts, 0) === 'posts', '1 post, 2 posts, 0 posts')
  ok(unitFor({ value: { unit: 'kg' } }, 1) === 'kg' && unitFor({ value: { unit: 'artists', connection: { collection: 'fm.teal.alpha.feed.play', metric: 'distinct' } } }, 1) === 'artists', 'anything else as stored')
  ok(countsRecords(posts) && countsRecords({ value: { connection: { collection: 'a.b.c', metric: 'distinct' } } }) && !countsRecords({ value: { connection: { collection: 'a.b.c', metric: 'sum' } } }) && !countsRecords({ value: {} }), 'counts records: how many and new ones, not a total')
})

// A TID for an instant (base32-sortable, clock id 0), as atproto writes them.
const B32 = '234567abcdefghijklmnopqrstuvwxyz'
function tidAt(ms, clock = 0) {
  let n = ((BigInt(ms) * 1000n) << 10n) | BigInt(clock & 0x3ff)
  let out = ''
  for (let i = 0; i < 13; i++) {
    out = B32[Number(n & 31n)] + out
    n >>= 5n
  }
  return out
}

group('U8: a distinct count that couldn’t tell what’s new says so, and what would work', () => {
  const posts = { collection: 'app.bsky.feed.post', metric: 'distinct', field: 'langs' }
  const w = connectionNoteWords('uncounted', posts)
  ok(w && w.row === 'New ones aren’t being counted', `the page's Counts row says it (${w?.row})`)
  ok(w && w.settings === 'There are too many posts to tell which values are new, so nothing new is counted. Counting how many posts there are would work, but it counts every post, not just new values.', `settings say why and what would work (${w?.settings})`)
  ok(/too many records/.test(connectionNoteWords('uncounted', { collection: 'com.example.thing', metric: 'distinct' })?.settings || ''), 'an unknown source names records')
  ok(connectionNoteWords(null, posts) === null && connectionNoteWords('other', posts) === null, 'nothing to say without the note')
  ok(!EM_DASH.test(`${w?.row} ${w?.settings}`) && !/\b(PDS|repo|scope|credential)\b/i.test(`${w?.row} ${w?.settings}`), 'plain words')
})

group('U8b: a capped read dated by another field says nothing new is counted, and what would work (wave 5c item 4)', () => {
  // trackerStore#useConnectionNote's 'undated': the day comes from another
  // field (utils/connection.js#datedByKey false), so no day of a cut read is
  // whole and nothing new is counted.
  const plays = { collection: 'fm.teal.alpha.feed.play', metric: 'count', dateField: 'submittedTime' }
  const w = connectionNoteWords('undated', plays)
  ok(w && w.row === 'New ones aren’t being counted', `the page's Counts row says it (${w?.row})`)
  ok(w && w.settings === 'There are too many plays to read them all, and each one’s day comes from another field, so nothing new is counted. Leaving “The date it counts on” blank would work.', `settings say why and what would work (${w?.settings})`)
  ok(/too many records to read them all/.test(connectionNoteWords('undated', { collection: 'com.example.thing', dateField: 'when' })?.settings || ''), 'an unknown source names records')
  ok(!EM_DASH.test(`${w?.row} ${w?.settings}`) && !/\b(PDS|repo|scope|credential)\b/i.test(`${w?.row} ${w?.settings}`), 'plain words')
})

group('conn-1: a read the page cap cut short is never taken for whole', () => {
  const at = Date.UTC(2026, 5, 19, 10, 0)
  ok(tidTime(tidAt(at)) === at && tidTime(tidAt(at, 513)) === at, 'a TID key reads back its time, whatever its clock id')
  ok(tidTime('self') === null && tidTime('3lbtrk000001') === null && tidTime('zzzzzzzzzzzzz') === null && tidTime(null) === null, 'a key that is not a TID has no time')
  ok(tidTime(tidAt(Date.UTC(2020, 0, 1))) === null && tidTime(tidAt(Date.now() + 3 * 86400000)) === null, 'nor one that decodes to before 2023 or days ahead')
  ok(startOfLocalDay('2026-10-18') === new Date(2026, 9, 18).getTime() && startOfLocalDay('no') === null, 'the local start of a day')
  const conn = { collection: 'app.bsky.feed.post', metric: 'count' }
  ok(partialReadFloor({ at, value: { createdAt: new Date(at).toISOString() } }, conn) === '2026-06-19', 'the last record read: its day may be partial')
  ok(partialReadFloor({ at, value: { createdAt: '2026-06-25T09:00:00.000Z' } }, conn) === '2026-06-25', 'the later of its key\'s day and its own date')
  ok(partialReadFloor({ at: Date.UTC(2026, 9, 1), value: { playedTime: '2020-03-01T09:00:00.000Z' } }, { collection: 'fm.teal.alpha.feed.play', metric: 'count', dateField: 'playedTime' }) === '2026-10-01', 'an imported old date doesn\'t pull the cut back')
  ok(partialReadFloor({ at: null, value: { createdAt: '2026-06-25T09:00:00.000Z' } }, conn) === '9999-12-31', 'keys that aren\'t TIDs say nothing of time: no day is whole')
  ok(partialReadFloor(null, conn) === null, 'nothing read: no cut')
  // F1-1: a "Day from" another field (an event's own start) can put a record
  // not read on any day, so a cut read leaves no day whole.
  const events = { collection: 'community.lexicon.calendar.event', metric: 'count', dateField: 'startsAt' }
  ok(partialReadFloor({ at, value: { startsAt: '2026-06-25T18:00:00.000Z', createdAt: new Date(at).toISOString() } }, events) === '9999-12-31', 'a day from another field: no day is whole')
  ok(partialReadFloor({ at, value: { playedTime: new Date(at).toISOString() } }, { collection: 'app.bsky.feed.post', metric: 'count', dateField: 'playedTime' }) === '9999-12-31', 'nor a field that is not the source\'s usual date')
  ok(datedByKey({ collection: 'app.bsky.feed.post' }) && datedByKey({ collection: 'fm.teal.alpha.feed.play', dateField: 'playedTime' }) && datedByKey({ collection: 'com.example.thing', dateField: 'createdAt' }), 'the usual date is dated by key')
  ok(!datedByKey(events) && !datedByKey({ collection: 'app.bsky.feed.post', dateField: 'indexedAt' }), 'another field is not')
})

await (async () => {
  const name = 'conn-1: a forward read stops at connectedAt, and says when the cap cut it'
  const before = failures
  try {
    // 30 records a day for 152 days from 1 June, newest key first.
    const day0 = Date.UTC(2026, 5, 1, 12)
    const rows = []
    for (let d = 0; d < 152; d++) for (let i = 0; i < 30; i++) rows.push(day0 + d * 86400000 + i * 60000)
    const keys = rows.map((t, i) => [tidAt(t, i % 1024), t]).sort((a, b) => (a[0] < b[0] ? 1 : -1))
    let pages = 0
    const agent = {
      com: {
        atproto: {
          repo: {
            listRecords: async ({ limit, cursor }) => {
              pages++
              const from = cursor ? keys.findIndex(([k]) => k < cursor) : 0
              const page = keys.slice(from, from + limit)
              const next = from + limit < keys.length ? page[page.length - 1][0] : undefined
              return { data: { records: page.map(([k, t]) => ({ uri: `at://did:plc:me/app.bsky.feed.post/${k}`, value: { createdAt: new Date(t).toISOString() } })), cursor: next } }
            },
          },
        },
      },
    }
    const recent = await listForeignRecords(agent, 'did:plc:me', 'app.bsky.feed.post', { stopBefore: Date.UTC(2026, 9, 18) })
    ok(pages <= 5 && !recent.capped && recent.records.length < 600, `stops once a page ends before then (${pages} pages, ${recent.records.length} records)`)
    pages = 0
    const all = await listForeignRecords(agent, 'did:plc:me', 'app.bsky.feed.post', { stopBefore: Date.UTC(2026, 5, 1) })
    ok(pages === 40 && all.capped && all.records.length === 4000, `4560 records since then: capped at 40 pages (${pages}, capped ${all.capped})`)
    ok(all.oldest && partialReadFloor(all.oldest, { collection: 'app.bsky.feed.post' }) === '2026-06-19', `the oldest record read names the day it may have cut (${all.oldest && partialReadFloor(all.oldest, {})})`)
    const none = await listForeignRecords(agent, 'did:plc:me', '')
    ok(none.records.length === 0 && none.capped === false && none.oldest === null, 'no collection: nothing read')
  } catch (e) {
    failures++
    console.error(`  ✗ ${name} threw: ${e.stack || e}`)
  }
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
})()

{
  // Wave 4 verify (V4): a tracker whose group is closed to you can't be
  // connected, changed, backfilled or disconnected (each writes there, and the
  // store refuses it): each action in From another app goes through the lock,
  // so a press says why instead of "Connected" after the store's refusal.
  const { readFileSync } = await import('node:fs')
  const src = readFileSync(new URL('../src/screens/tracker/settings/ConnectionSection.jsx', import.meta.url), 'utf8')
  group('a closed group holds every connection action (V4)', () => {
    ok(/const lock = closedLockOf\(tracker\)/.test(src), 'reads the lock')
    for (const fn of ['save', 'begin', 'ed.backfill', '() => setConfirm(true)']) ok(src.includes(`onClick={held(${fn})}`), `${fn} goes through the lock`)
    ok(!/onClick=\{(save|begin|ed\.backfill)\}/.test(src), 'no action writes past the lock')
  })
}

console.log(`\n${checks - failures}/${checks} checks passed`)
process.exit(failures ? 1 : 0)
