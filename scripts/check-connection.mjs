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
import { cleanConnection, deriveEntries } from '../src/utils/connection.js'
import { createBlocker, kindOf, pickKind } from '../src/utils/trackerForm.js'
import { EMPTY_DRAFT } from '../src/utils/trackerDraft.js'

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
})

group('what it counts: three ways, in words', () => {
  const posts = C.metricOptions(C.sourceOf('app.bsky.feed.post'))
  ok(same(posts.map((m) => m.value), ['count', 'distinct', 'sum']), 'count, new ones, a total')
  ok(posts[0].title === 'How many posts' && /Each post counts once/.test(posts[0].description), 'count names the record')
  ok(C.needsField('distinct') && C.needsField('sum') && !C.needsField('count'), 'only new ones and a total read a field')
  ok(C.metricWords({ metric: 'count' }) === 'How many a day', 'count words')
  ok(C.metricWords({ metric: 'distinct', field: 'artistName' }) === 'New artistName values', 'distinct words')
  ok(C.metricWords({ metric: 'sum', field: 'duration' }) === 'The total of duration', 'sum words')
  for (const m of posts) ok(!EM_DASH.test(m.title + m.description), `no em dash in ${m.value}`)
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
  ok(C.last7Label({ dates: ['2026-10-17', '2026-10-18'], last7: [null, 2] }) === 'Last 7 days: 2026-10-17 none, 2026-10-18 2', 'the bars have words')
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
  ok(same(rows.map((r) => r.id), ['source', 'metric', 'filters', 'date', 'since', 'past']), `rows: ${rows.map((r) => r.id)}`)
  ok(rows[0].value === 'teal.fm plays' && rows[1].value === 'New artistName values' && rows[2].value === 'trackName contains Live', 'in words')
  ok(rows[5].value === 'Not brought in', 'not imported yet')
  const plain = C.summaryRows({ collection: 'app.bsky.feed.post', metric: 'count', connectedAt: '2026-10-06T09:00:00.000Z', backfilledAt: '2026-10-07T09:00:00.000Z' })
  ok(same(plain.map((r) => r.id), ['source', 'metric', 'since', 'past']) && /^Brought in /.test(plain[3].value), 'a plain count on createdAt, imported')
  ok(C.summaryRows(null).length === 0, 'no connection, no rows')
  ok(C.changesSource({ collection: 'a.b.c' }, { collection: 'a.b.d' }) && !C.changesSource({ collection: 'a.b.c' }, { collection: ' a.b.c ' }) && !C.changesSource(null, { collection: 'a.b.c' }), 'a new source is a change')
  ok(C.connectedDay({ connectedAt: new Date(2026, 9, 6, 9).toISOString() }) === '2026-10-06' && C.connectedDay(null) === '', 'the connected day')
})

console.log(`\n${checks - failures}/${checks} checks passed`)
process.exit(failures ? 1 : 0)
