#!/usr/bin/env node
/**
 * check-connection — auto-tracking's form model (src/utils/connectionForm.js,
 * plan P6.9): where it counts from, what it counts, conditions, what stops a
 * save, the preview's figures and words, and the connected summary; which
 * publications an article's source counts (src/utils/publications.js, D-79);
 * and how a
 * source that hasn't changed is told from the repo's tree
 * (src/utils/repoRange.js), with a mark of the code that counts one, which
 * `COUNTED_AS` (src/state/countedSources.js) goes with.
 *
 *   node scripts/check-connection.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'Europe/London'

import { createHash } from 'node:crypto'
import { readFileSync } from 'node:fs'
import { transformSync } from 'esbuild'
import * as C from '../src/utils/connectionForm.js'
import { APP_SUGGESTIONS, draftMatchesSuggestion, trackedSuggestion } from '../src/utils/appSuggestions.js'
import { KNOWN_SOURCES, cleanConnection, connectionDefinition, countsRecords, deriveEntries, fieldPath, flattenPaths, getByPath, knownSource, matchesFilters, recordLocalDate, unitFor, usualDateField } from '../src/utils/connection.js'
import * as P from '../src/utils/publications.js'
import { templateConnection, templateFromTracker } from '../src/utils/challenge.js'
import { PRESETS, buildPresetFields } from '../src/constants/onboardingPresets.js'
import { createBlocker, kindOf, pickKind } from '../src/utils/trackerForm.js'
import { EMPTY_DRAFT, buildFields, withConnection } from '../src/utils/trackerDraft.js'
import { EDGES, repoRange } from '../src/utils/repoRange.js'
import { COUNTED_AS, newNote, noteStands } from '../src/state/countedSources.js'
import { repoTree } from './repo-tree.mjs'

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
    'app.ethogram.number',
    'app.ethogram.entry',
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
  ok(C.isHiddenSource('app.ethogram.entry') && C.isHiddenSource('app.ethogram') && C.isHiddenSource('app.bsky.actor.profile'), 'our records and singletons are hidden')
  ok(!C.isHiddenSource('app.bsky.feed.post'), 'posts are not hidden')
  ok(same(C.sourceChoices(repo, { query: 'teal' }).map((c) => c.value), ['fm.teal.alpha.feed.play']), 'search by name')
  // teal.fm's plays are in two collections (the one it writes now, and the
  // older alpha one): both by the same name, the newer first, and the older
  // one's line says which it is, since an account can hold both.
  const stable = C.sourceOf('fm.teal.feed.play')
  ok(stable.known && stable.name === 'teal.fm plays' && stable.one === 'play' && stable.many === 'plays' && stable.about === 'Each song you play' && stable.dateField === 'playedTime', `the collection teal.fm writes now is known: ${JSON.stringify(stable)}`)
  const alpha = C.sourceOf('fm.teal.alpha.feed.play')
  ok(alpha.known && alpha.name === 'teal.fm plays' && alpha.one === 'play' && alpha.many === 'plays' && alpha.dateField === 'playedTime', 'the older one reads as it did')
  ok(alpha.about === 'Each song you play, in the older collection' && alpha.about !== stable.about, `and its line tells the two apart: ${alpha.about}`)
  const both = C.sourceChoices([...repo, 'fm.teal.feed.play'])
  ok(
    same(
      both.map((c) => c.value),
      ['app.bsky.feed.post', 'fm.teal.feed.play', 'fm.teal.alpha.feed.play', 'app.bsky.feed.like', 'app.bsky.graph.follow', 'xyz.statusphere.status'],
    ),
    `an account with both: the newer first: ${both.map((c) => c.value)}`,
  )
  ok(both[1].title === 'teal.fm plays' && both[2].title === 'teal.fm plays' && both[1].description !== both[2].description, 'two cards by one name, never by the same line')
  ok(same(C.sourceChoices([...repo, 'fm.teal.feed.play'], { query: 'teal' }).map((c) => c.value), ['fm.teal.feed.play', 'fm.teal.alpha.feed.play']), 'a search for teal finds both')
  ok(same(C.sourceChoices([...repo, 'fm.teal.feed.play'], { query: 'older' }).map((c) => c.value), ['fm.teal.alpha.feed.play']), 'and for older, the older one')
  ok(C.namePlaceholderFor({ collection: 'fm.teal.feed.play' }) === 'teal.fm plays' && C.recordsWords(1, stable) === '1 play' && C.recordsWords(3, stable) === '3 plays', 'its name and its records in words')
  ok(!C.isHiddenSource('fm.teal.feed.play') && C.typedError('fm.teal.feed.play') === '', 'typed by its NSID, it is taken')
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
  ok(/this app's own records/.test(C.typedError('app.ethogram.entry')), `our own records: ${C.typedError('app.ethogram.entry')}`)
  ok(/one of those per account/.test(C.typedError('app.bsky.actor.profile')), 'a one-per-account record')
  ok(C.connectionBlocker({ collection: 'app.ethogram.entry', metric: 'count' }) === 'Pick records from another app', 'the blocker says so too')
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
  ok(same(C.metricOptions(C.sourceOf('fm.teal.feed.play')), plays), 'the same words on the collection teal.fm writes now')
  const other = C.metricOptions(C.sourceOf('xyz.statusphere.status'))
  ok(other[1].description === 'A value counts the first time it shows up.' && other[2].description === 'Adds up a number in each record.', 'an unknown app gets no example')
  ok(C.metricTitle({ collection: 'app.bsky.feed.post', metric: 'count' }) === 'How many posts', 'the chosen card names it')
  ok(C.metricTitle({ collection: 'fm.teal.alpha.feed.play', metric: 'distinct' }) === 'How many new ones' && C.metricTitle({ metric: 'nonsense' }) === 'How many records', 'new ones; unknown is a count')
  ok(C.metricTitle({ collection: 'fm.teal.feed.play', metric: 'count' }) === 'How many plays', 'a count of plays names them')
  for (const m of [...posts, ...plays]) ok(!EM_DASH.test(m.title + m.description), `no em dash in ${m.value}`)
})

group('fields a sample offers', () => {
  const fields = [
    { path: '$type', preview: 'fm.teal.alpha.feed.play' },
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
  ok(same(distinct.map((f) => f.value), ['artists.artistName', 'duration', 'trackName']), `new ones skip lists, type tags, dates and blanks: ${distinct.map((f) => f.value)}`)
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
  ok(usualDateField('fm.teal.feed.play') === 'playedTime' && usualDateField(' fm.teal.feed.play ') === 'playedTime', 'the collection teal.fm writes now is dated by playedTime too')
  ok(C.editableConnection({ collection: 'fm.teal.feed.play', metric: 'count' }).dateField === 'playedTime', 'and a stored one spells it out')
  ok(same(cleanConnection({ collection: 'fm.teal.feed.play', metric: 'count', dateField: ' ' }), { collection: 'fm.teal.feed.play', metric: 'count', dateField: 'playedTime' }), 'and a blank one is stored as playedTime')
  ok(same(cleanConnection({ collection: 'fm.teal.alpha.feed.play', metric: 'count', dateField: ' ' }), { collection: 'fm.teal.alpha.feed.play', metric: 'count', dateField: 'playedTime' }), 'blank on teal.fm is playedTime')
  ok(same(cleanConnection({ collection: 'app.bsky.feed.post', metric: 'count', dateField: '' }), { collection: 'app.bsky.feed.post', metric: 'count' }), 'blank on posts is createdAt (not stored)')
  const stored = { collection: 'app.bsky.feed.post', metric: 'count', filters: [{ path: 'embed.$type', op: 'eq', equals: 'app.bsky.embed.external' }], connectedAt: '2026-10-06T09:00:00.000Z' }
  const ed = C.editableConnection(stored)
  ok(ed.filters[0].id && ed.filters[0].path === 'embed.$type' && ed.connectedAt === stored.connectedAt && stored.filters[0].id === undefined, 'conditions get row ids, the stored one is untouched')
  ok(same(cleanConnection(ed), cleanConnection(stored)), 'row ids never reach the record')

  const now = C.chooseSource(null, 'fm.teal.feed.play')
  ok(now.collection === 'fm.teal.feed.play' && now.dateField === 'playedTime', 'teal.fm plays date by playedTime')
  // From the older collection to the newer (and back) is another source:
  // the date stays playedTime, the field and conditions start over.
  const moved = C.chooseSource({ ...C.chooseMetric(now, 'distinct'), field: 'artists.artistName', filters: [{ id: 'a', path: 'trackName', op: 'contains', equals: 'Live' }] }, 'fm.teal.alpha.feed.play')
  ok(moved.collection === 'fm.teal.alpha.feed.play' && moved.dateField === 'playedTime' && moved.field === undefined && moved.filters.length === 0, 'the older collection is another source, by the same date')
  let c = C.chooseSource(null, 'fm.teal.alpha.feed.play')
  ok(c.collection === 'fm.teal.alpha.feed.play' && c.dateField === 'playedTime', 'the older collection too')
  c = C.chooseMetric(c, 'distinct')
  c = { ...c, field: 'artists.artistName' }
  c = C.addCondition(c)
  c = C.updateCondition(c, c.filters[0].id, { path: 'trackName', op: 'contains', equals: 'Live' })
  ok(c.filters.length === 1 && c.filters[0].equals === 'Live', 'a condition edits in place')
  const back = C.chooseSource(c, 'app.bsky.feed.post')
  ok(back.dateField === 'createdAt' && back.field === undefined && back.filters.length === 0 && back.metric === 'distinct', 'another source drops the field and conditions, and takes its date')
  const custom = C.chooseSource({ ...c, dateField: 'endedAt' }, 'app.bsky.feed.post')
  ok(custom.dateField === 'endedAt', 'a date field changed by hand stays')
  ok(C.chooseSource(c, 'fm.teal.alpha.feed.play').field === 'artists.artistName', 'the same source changes nothing')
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
  ok(createBlocker({ ...auto, connection: { collection: 'app.ethogram.entry', metric: 'count' } }) === 'Pick records from another app to continue', 'never our own records')
  const teal = { ...auto, connection: { collection: 'fm.teal.alpha.feed.play', metric: 'distinct' } }
  ok(createBlocker(teal) === 'Choose the field it reads to continue', `create needs the field too: ${createBlocker(teal)}`)
  const ready = { ...teal, connection: { ...teal.connection, field: 'artists.artistName' } }
  ok(createBlocker(ready) === 'Pick an emoji to continue', `then its emoji (D-37): ${createBlocker(ready)}`)
  ok(createBlocker({ ...ready, icon: '🎧' }) === '', 'and then it can be made')
})

// Units (P8.1, rule 3): a connected tracker never measures (its figures are
// the source's own units), so connecting a measured amount draft drops its
// dimension and its pick, and a free-text draft comes back untouched.
group('connecting drops a measure', () => {
  const measured = {
    ...EMPTY_DRAFT,
    substrate: 'number',
    inputMethod: 'value',
    presetId: 'measurement',
    name: 'Run',
    config: { dimension: 'distance', unitPick: 'mi', scale: 2, presets: [{ id: 'a', label: 'Easy', value: '3.1', op: 'set' }] },
  }
  const c = withConnection(measured)
  ok(!('dimension' in c.config) && !('unitPick' in c.config), `withConnection drops dimension and unitPick: ${JSON.stringify(c.config)}`)
  ok(c.config.scale === 2 && c.config.presets.length === 1 && c.name === 'Run' && c.connection?.metric === 'count', 'and keeps the rest')
  ok(measured.config.dimension === 'distance', 'without touching the draft it was given')
  const auto = pickKind(measured, 'auto')
  ok(kindOf(auto) === 'auto' && !('dimension' in auto.config) && !('unitPick' in auto.config), `From another app reaches it too: ${JSON.stringify(auto.config)}`)
  const rec = buildFields({ ...measured, connection: { collection: 'app.bsky.feed.post', metric: 'count' } }, { now: new Date(2026, 9, 1), system: 'metric' })
  ok(!('dimension' in rec) && !('unitOverride' in rec) && rec.connection?.collection === 'app.bsky.feed.post', `a connected draft never writes a measure: ${JSON.stringify(rec)}`)
  const plain = { ...EMPTY_DRAFT, substrate: 'number', inputMethod: 'value', presetId: 'measurement', name: 'Pages', config: { unit: 'pages', scale: 0 } }
  const p2 = withConnection(plain)
  ok(p2.config === plain.config && same(Object.keys(p2.config), ['unit', 'scale']), 'a free-text draft keeps its config as it was')
})

group('conditions and the disclosure meta in words', () => {
  ok(C.conditionWords({ path: 'embed.$type', op: 'eq', equals: 'app.bsky.embed.external' }) === 'embed.$type is app.bsky.embed.external', 'is')
  ok(C.conditionWords({ path: 'reply', op: 'absent' }) === 'reply is empty', 'is empty')
  ok(C.conditionWords({ path: '', op: 'eq', equals: 'x' }) === '', 'no field, no words')
  ok(C.refineMeta({ collection: 'app.bsky.feed.post', filters: [] }) === 'None', 'none')
  ok(C.refineMeta({ collection: 'app.bsky.feed.post', filters: [{ path: 'langs' }, { path: '' }] }) === '1 condition', 'one, blank rows not counted')
  ok(C.refineMeta({ collection: 'app.bsky.feed.post', dateField: 'indexedAt', filters: [{ path: 'a' }, { path: 'b' }] }) === '2 conditions · indexedAt', 'a changed date shows')
  ok(C.refineMeta({ collection: 'fm.teal.alpha.feed.play', dateField: 'playedTime' }) === 'None', "a source's own date is not a change")
  ok(C.refineMeta({ collection: 'fm.teal.feed.play', dateField: 'playedTime' }) === 'None' && C.refineMeta({ collection: 'fm.teal.feed.play', dateField: 'createdAt' }) === 'createdAt', 'on either teal.fm collection')
})

group('a tracker draft: name and unit follow the source until typed', () => {
  const auto = pickKind(EMPTY_DRAFT, 'auto')
  let d = C.withSource(auto, 'app.bsky.feed.post')
  ok(d.name === 'Bluesky posts' && d.config.unit === 'posts' && d.connection.collection === 'app.bsky.feed.post', `filled in: ${d.name} / ${d.config.unit}`)
  d = C.withSource(d, 'fm.teal.alpha.feed.play')
  ok(d.name === 'teal.fm plays' && d.config.unit === 'plays' && d.connection.dateField === 'playedTime', 'another known source replaces what it filled in')
  const newer = C.withSource(C.withSource(auto, 'app.bsky.feed.post'), 'fm.teal.feed.play')
  ok(newer.name === 'teal.fm plays' && newer.config.unit === 'plays' && newer.connection.collection === 'fm.teal.feed.play' && newer.connection.dateField === 'playedTime', `the collection teal.fm writes now fills in the same: ${newer.name} / ${newer.config.unit}`)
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
  w = C.previewWords({ ...facts, total: 57 }, { connection: { collection: 'fm.teal.alpha.feed.play', metric: 'distinct', field: 'artists.artistName' }, unit: 'artists' })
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
    field: 'artists.artistName',
    dateField: 'playedTime',
    filters: [{ path: 'trackName', op: 'contains', equals: 'Live' }],
    connectedAt: '2026-10-06T09:00:00.000Z',
  })
  ok(same(rows.map((r) => r.id), ['source', 'metric', 'field', 'filters', 'since', 'past']), `rows (playedTime is teal.fm's own date): ${rows.map((r) => r.id)}`)
  ok(rows[0].value === 'teal.fm plays' && rows[1].value === 'How many new ones' && rows[2].value === 'artists.artistName' && rows[3].value === 'trackName contains Live', `in words: ${rows.map((r) => r.value)}`)
  ok(rows[5].value === 'Not brought in', 'not imported yet')
  // The collection teal.fm writes now reads the same: by name, playedTime its own date.
  const newer = C.summaryRows({ collection: 'fm.teal.feed.play', metric: 'count', dateField: 'playedTime', connectedAt: '2026-10-06T09:00:00.000Z' })
  ok(same(newer.map((r) => r.id), ['source', 'metric', 'since', 'past']) && newer[0].value === 'teal.fm plays' && newer[1].value === 'How many plays', `on the collection teal.fm writes now: ${newer.map((r) => r.value)}`)
  const odd = C.summaryRows({ collection: 'app.bsky.feed.post', metric: 'count', dateField: 'indexedAt', connectedAt: '2026-10-06T09:00:00.000Z' })
  ok(odd.find((r) => r.id === 'date')?.value === 'indexedAt' && odd[1].value === 'How many posts', 'a date of its own shows')
  const plain = C.summaryRows({ collection: 'app.bsky.feed.post', metric: 'count', connectedAt: '2026-10-06T09:00:00.000Z', backfilledAt: '2026-10-07T09:00:00.000Z' })
  ok(same(plain.map((r) => r.id), ['source', 'metric', 'since', 'past']) && /^Brought in /.test(plain[3].value), 'a plain count on createdAt, imported')
  ok(C.summaryRows(null).length === 0, 'no connection, no rows')
  ok(C.changesSource({ collection: 'a.b.c' }, { collection: 'a.b.d' }) && !C.changesSource({ collection: 'a.b.c' }, { collection: ' a.b.c ' }) && !C.changesSource(null, { collection: 'a.b.c' }), 'a new source is a change')
  ok(C.connectedDay({ connectedAt: new Date(2026, 9, 6, 9).toISOString() }) === '2026-10-06' && C.connectedDay(null) === '', 'the connected day')
})

group('new ones are new across the whole collection, before or after connecting', () => {
  // A play as teal.fm writes it: its artists are a list of objects, and
  // nothing else in it names an artist.
  const conn = { collection: 'fm.teal.alpha.feed.play', metric: 'distinct', field: 'artists.artistName', dateField: 'playedTime' }
  const play = (artistName, y, m, d) => ({ trackName: 'A song', artists: [{ artistName }], playedTime: new Date(y, m, d, 12).toISOString() })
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

// A dot path reads through a list: a part that is not the list's own (an
// index, `length`) is read from each thing the list holds. It is what makes
// `artists.artistName` every artist of a play, and what Suggest fields has
// always offered (flattenPaths names a list's parts with no index).
group('a path through a list reads each thing in it', () => {
  const rec = {
    a: { b: { c: 5 } },
    langs: ['en', 'fr'],
    text: 'héy🙂',
    n: null,
    artists: [{ artistName: 'Blood Orange', artistMbId: 'mbid:1' }, { artistName: 'Samantha Urbani' }],
    facets: [{ index: { byteStart: 0, byteEnd: 5 }, features: [{ $type: 'x' }, { $type: 'y' }] }, { later: 1 }, { features: [{ $type: 'z' }] }],
    pairs: [[{ a: 1 }], [{ a: 2 }], [3]],
    mixed: [{ v: null }, { v: '' }, { w: 1 }, 'text', null, { v: 0 }],
    empty: [],
  }
  const at = (path) => getByPath(rec, path)
  // What it read before, it reads still.
  ok(at('a.b.c') === 5 && same(at('a.b'), { c: 5 }) && at('a.z.c') === undefined && at('a.b.c.d') === undefined, 'an object, hop by hop')
  ok(at('langs.0') === 'en' && at('langs.1') === 'fr' && at('langs.length') === 2 && at('text.length') === 5, "a list's own: an index, its length")
  ok(at('langs.2') === undefined && at('langs.01') === undefined && at('langs.-1') === undefined && at('langs.x') === undefined, 'no such index, and a text in a list has no parts')
  ok(at('n') === null && at('n.x') === undefined && at('') === undefined && getByPath(null, 'a') === undefined, 'null, nothing, no path')
  // Through a list.
  ok(same(at('artists.artistName'), ['Blood Orange', 'Samantha Urbani']), `each artist's name: ${JSON.stringify(at('artists.artistName'))}`)
  ok(same(at('artists.artistMbId'), ['mbid:1']), 'only those that have it')
  ok(at('artists.0.artistName') === 'Blood Orange' && at('artists.1.artistMbId') === undefined && at('artists.length') === 2, 'an index still names one of them')
  ok(at('artists.missing') === undefined && at('artists.5.artistName') === undefined && at('empty.x') === undefined && at('empty.length') === 0, 'a list that gives nothing is a missing hop')
  ok(same(at('facets.index.byteStart'), [0]) && same(at('facets.later'), [1]), 'from the ones that have the part')
  ok(same(at('facets.features'), [{ $type: 'x' }, { $type: 'y' }, { $type: 'z' }]) && same(at('facets.features.$type'), ['x', 'y', 'z']), 'a list inside a list joins the answer, not nests in it')
  ok(same(at('pairs.a'), [1, 2]) && same(at('pairs.0'), [{ a: 1 }]) && same(at('pairs.0.a'), [1]), 'a list of lists')
  ok(same(at('mixed.v'), ['', 0]) && same(at('mixed.w'), [1]), 'nothing missing or null is kept; a blank and a zero are')
  // Every path Suggest fields offers from a sample can be read.
  const sample = { $type: 'fm.teal.feed.play', trackName: 'Norupo', artists: [{ artistName: 'Heilung', artistMbId: 'mbid:2' }], duration: 307, playedTime: '2026-12-31T20:45:18Z' }
  const offered = flattenPaths(sample).map((f) => f.path)
  ok(same(offered, ['$type', 'trackName', 'artists', 'artists.artistName', 'artists.artistMbId', 'duration', 'playedTime']), `what a play's sample offers: ${offered}`)
  ok(offered.every((path) => getByPath(sample, path) !== undefined), 'and each of them reads')
  const post = { text: 'x', langs: ['en'], facets: rec.facets, embed: { images: [{ alt: 'A hill', aspectRatio: { width: 4, height: 3 } }, { alt: '' }] } }
  ok(flattenPaths(post).every((f) => getByPath(post, f.path) !== undefined), "a post's too, its facets and images included")
  // A condition passes on any of them, as it does on a list.
  const passes = (path, op, equals) => matchesFilters(rec, [{ path, op, equals }])
  ok(passes('artists.artistName', 'eq', 'Samantha Urbani') && !passes('artists.artistName', 'eq', 'Heilung'), 'is: any of them')
  ok(passes('artists.artistName', 'neq', 'Heilung') && !passes('artists.artistName', 'neq', 'Blood Orange'), 'is not: none of them')
  ok(passes('artists.artistName', 'contains', 'Orange') && passes('facets.features.$type', 'eq', 'z'), 'contains, and two lists deep')
  ok(passes('artists.artistMbId', 'exists') && !passes('artists.artistMbId', 'absent') && passes('artists.isrc', 'absent') && !passes('artists.isrc', 'exists'), 'exists when any has it, is empty when none does')
  // A total and a date read one value: a list of one is it, of several is neither.
  const day = (d) => new Date(2026, 9, d, 12).toISOString()
  const sets = [
    { parts: [{ secs: 100 }], createdAt: day(1) },
    { parts: [{ secs: 100 }, { secs: 50 }], createdAt: day(2) },
    { parts: [], createdAt: day(3) },
  ]
  const total = deriveEntries(sets, { collection: 'a.b.c', metric: 'sum', field: 'parts.secs' }, 0).map((e) => [e.value.date, e.value.value])
  ok(same(total, [['2026-10-01', 100]]), `a total through a list: ${JSON.stringify(total)}`)
  ok(recordLocalDate({ items: [{ at: '2026-10-18T12:00:00Z' }] }, 'items.at') === '2026-10-18' && recordLocalDate({ items: [{ at: '2026-10-18T12:00:00Z' }, { at: '2026-10-19T12:00:00Z' }] }, 'items.at') === null, 'a date through a list')
})

// New artists, on plays as teal.fm writes them.
group('new artists on real plays', () => {
  const at = (d) => new Date(2026, 9, d, 12).toISOString()
  const conn = { collection: 'fm.teal.feed.play', metric: 'distinct', field: 'artists.artistName', dateField: 'playedTime' }
  const plays = [
    // Two artists on one play: each is new once.
    { trackName: 'It is What It Is', artists: [{ artistMbId: 'mbid:3d254f1e', artistName: 'Blood Orange' }, { artistMbId: 'mbid:258a0a6a', artistName: 'Samantha Urbani' }], playedTime: at(1) },
    // The same artist, named once with an id and once without.
    { trackName: 'Norupo', artists: [{ artistName: 'Heilung' }], playedTime: at(2) },
    { trackName: 'Galgaldr', artists: [{ artistName: 'Heilung', artistMbId: 'mbid:6d5a0a5b' }], playedTime: at(3) },
    { trackName: 'Champagne Coast', artists: [{ artistName: 'Blood Orange' }], playedTime: at(3) },
    // No artists at all: the lexicon requires only the track's name.
    { trackName: 'River Man', playedTime: at(4) },
    { trackName: 'Pink Moon', artists: [], playedTime: at(4) },
    { trackName: 'Hazey Jane', artists: [{ artistName: 'Nick Drake' }, { artistName: '' }], playedTime: at(5) },
  ]
  const days = (c, opts) => deriveEntries(plays, c, 0, opts).map((e) => [e.value.date, e.value.value])
  ok(same(days(conn), [['2026-10-01', 2], ['2026-10-02', 1], ['2026-10-05', 1]]), `each artist the first time: ${JSON.stringify(days(conn))}`)
  ok(same(days(conn, { since: '2026-10-03' }), [['2026-10-05', 1]]), 'heard before connecting, not new after')
  ok(same(days({ ...conn, collection: 'fm.teal.alpha.feed.play' }), days(conn)), 'the same on the older collection')
  // By the list itself, one artist with an id and without is two: by name, one.
  ok(same(days({ ...conn, field: 'artists' }), [['2026-10-01', 2], ['2026-10-02', 1], ['2026-10-03', 2], ['2026-10-05', 2]]), `by the whole entry, an id makes another: ${JSON.stringify(days({ ...conn, field: 'artists' }))}`)
  ok(same(days({ ...conn, field: 'artists.0.artistName' }), [['2026-10-01', 1], ['2026-10-02', 1], ['2026-10-05', 1]]), 'by an index, the first artist only')
  // A play carries no artistName of its own. A tracker stored with it, before
  // the list was read through, is read as the path it meant, on either
  // collection; on any other collection it is the part it names.
  const old = { ...conn, field: 'artistName' }
  ok(same(days(old), days(conn)) && same(days({ ...old, collection: 'fm.teal.alpha.feed.play' }), days(conn)), `a tracker stored with artistName counts the artists: ${JSON.stringify(days(old))}`)
  ok(same(days(old, { since: '2026-10-03' }), [['2026-10-05', 1]]), 'and what was heard before connecting is not new')
  ok(days({ ...old, collection: 'com.example.feed.play' }).length === 0, 'on another collection, a part a record does not carry counts nothing')
  const named = [{ artistName: 'Solo', artists: [{ artistName: 'Heilung' }], playedTime: at(1) }]
  ok(same(deriveEntries(named, old, 0).map((e) => e.value.value), [1]) && same(deriveEntries(named, { ...old, collection: 'com.example.feed.play' }, 0).map((e) => e.value.value), [1]), 'one value either way')
  // The idea counts them, and only where an artist is named.
  const idea = buildPresetFields(PRESETS['music-artists']).connection
  ok(idea.field === 'artists.artistName' && same(days(idea), days(conn)), `Discover 100 new artists reads ${idea.field}`)
  const only = { ...conn, metric: 'count', filters: [{ path: 'artists.artistName', op: 'eq', equals: 'Heilung' }] }
  ok(same(days(only), [['2026-10-02', 1], ['2026-10-03', 1]]), 'plays by one artist, by a condition')
})

// A tracker made before 2026-12-31 from "Discover 100 new artists", or by the
// field's old placeholder, is stored with `artistName`. It is read, shown and
// (the next time its connection is saved) stored as `artists.artistName`.
group("a play's old field is the path it meant", () => {
  const NEW = 'fm.teal.feed.play'
  const OLD = 'fm.teal.alpha.feed.play'
  ok(fieldPath(NEW, 'artistName') === 'artists.artistName' && fieldPath(OLD, 'artistName') === 'artists.artistName' && fieldPath(` ${NEW} `, 'artistName') === 'artists.artistName', "on either of teal.fm's collections")
  ok(fieldPath('app.bsky.feed.post', 'artistName') === 'artistName' && fieldPath('', 'artistName') === 'artistName' && fieldPath(undefined, 'artistName') === 'artistName', 'on no other')
  ok(fieldPath(NEW, 'artists.artistName') === 'artists.artistName' && fieldPath(NEW, 'trackName') === 'trackName' && fieldPath(NEW, 'artistname') === 'artistname' && fieldPath(NEW, ' artistName ') === ' artistName ', 'only that field, as written')
  ok(fieldPath(NEW, '') === '' && fieldPath(NEW, undefined) === undefined && fieldPath(NEW, null) === null && fieldPath(NEW, 'constructor') === 'constructor' && fieldPath(NEW, 'toString') === 'toString', 'nothing, and a name every object answers to')
  // What a save stores.
  const stored = { collection: OLD, metric: 'distinct', field: 'artistName', dateField: 'playedTime', connectedAt: '2026-10-06T09:00:00.000Z' }
  ok(same(cleanConnection(stored), { collection: OLD, metric: 'distinct', field: 'artists.artistName', dateField: 'playedTime' }), `a save stores the path it reads: ${JSON.stringify(cleanConnection(stored))}`)
  ok(cleanConnection({ ...stored, field: ' artistName ' }).field === 'artists.artistName' && cleanConnection({ ...stored, metric: 'sum' }).field === 'artists.artistName' && cleanConnection({ ...stored, metric: 'count' }).field === undefined, 'trimmed first; a count stores no field')
  ok(cleanConnection({ ...stored, collection: 'app.bsky.feed.post' }).field === 'artistName', 'another collection keeps what was typed')
  ok(connectionDefinition(stored) === connectionDefinition({ ...stored, field: 'artists.artistName' }) && connectionDefinition(stored) !== connectionDefinition({ ...stored, field: 'trackName' }), 'so it is the same connection either way, and the store counts nothing again for it')
  // What the form opens with, and whether opening it is a change.
  const draft = C.editableConnection(stored)
  ok(draft.field === 'artists.artistName' && draft.collection === OLD && draft.connectedAt === stored.connectedAt, `the form opens on the path it reads: ${draft.field}`)
  ok(!C.definitionChanged(stored, draft) && C.definitionChanged(stored, { ...draft, field: 'trackName' }), 'opening it changes nothing')
  ok(C.editableConnection({ ...stored, collection: 'app.bsky.feed.post' }).field === 'artistName' && !('field' in C.editableConnection({ collection: NEW, metric: 'count' })), 'another collection as typed; no field, none made')
  ok(C.chooseMetric({ ...C.chooseSource(null, NEW), field: 'artistName' }, 'distinct').field === 'artists.artistName', 'typed by hand, it is the path too')
  // What the settings say it reads.
  const rows = C.summaryRows(stored)
  ok(rows[2].id === 'field' && rows[2].value === 'artists.artistName', `Reads: ${rows[2].value}`)
  ok(C.summaryRows({ ...stored, collection: 'app.bsky.feed.post' })[2].value === 'artistName', 'and as stored anywhere else')
  // An idea made before and one made now count the same.
  const before = { collection: OLD, metric: 'distinct', field: 'artistName', dateField: 'playedTime' }
  const now = buildPresetFields(PRESETS['music-artists']).connection
  ok(now.field === 'artists.artistName' && connectionDefinition({ ...before, collection: NEW }) === connectionDefinition(now), 'the idea, then and now')
})

// teal.fm keeps plays in two collections. A play carries no createdAt in
// either: it is dated by playedTime alone, so a source that isn't known (which
// reads createdAt) counts none of them. These records are as the network
// holds them (the published fm.teal.feed.play schema, and plays read from
// both collections on 2026-12-31).
group("teal.fm plays, in both collections: on the day they played", () => {
  const STABLE = 'fm.teal.feed.play'
  const ALPHA = 'fm.teal.alpha.feed.play'
  ok(same(KNOWN_SOURCES.filter((k) => k.name === 'teal.fm plays').map((k) => k.collection), [STABLE, ALPHA]), 'both collections are known, the newer first')
  ok(knownSource(STABLE)?.dateField === 'playedTime' && knownSource(ALPHA)?.dateField === 'playedTime' && knownSource('fm.teal.feed') === null, 'each by its own NSID')
  const plays = [
    // piper, as it plays: no fraction on the time, two artists.
    { $type: STABLE, trackName: 'It is What It Is (feat. Samantha Urbani)', artists: [{ artistMbId: 'mbid:3d254f1e-7d18-431b-baeb-68e57695dfdb', artistName: 'Blood Orange' }, { artistMbId: 'mbid:258a0a6a-0a7a-4963-a1dc-46e76686797c', artistName: 'Samantha Urbani' }], duration: 307, isrc: 'GBCEL1300471', musicServiceUri: 'https://music.apple.com', playedTime: '2026-12-31T20:45:18Z', releaseName: 'Cupid Deluxe', submissionClientAgent: 'piper/v0.3.0' },
    // An import of old listens, written today and played years ago.
    { $type: STABLE, trackName: 'Norupo', artists: [{ artistName: 'Heilung' }], musicServiceUri: 'https://www.last.fm/', originUri: 'https://www.last.fm/music/Heilung/_/Norupo', playedTime: '2019-12-12T14:04:45.000Z', releaseName: 'Futha', submissionClientAgent: 'malachite/v0.29.3' },
    { $type: STABLE, trackName: 'Galgaldr', artists: [{ artistName: 'Heilung' }], playedTime: '2019-12-12T13:23:58.000Z', submissionClientAgent: 'malachite/v0.29.3' },
    // Half past eleven at night in UTC is the next morning in London's summer.
    { $type: STABLE, trackName: 'Pink Moon', artists: [{ artistName: 'Nick Drake' }], playedTime: '2026-07-04T23:30:00Z' },
    // The lexicon requires only the track's name: a play with no time has no day.
    { $type: STABLE, trackName: 'River Man' },
  ]
  ok(plays.every((p) => !('createdAt' in p)), 'a play carries no createdAt')
  ok(recordLocalDate(plays[0], usualDateField(STABLE)) === '2026-12-31' && recordLocalDate(plays[3], usualDateField(STABLE)) === '2026-07-05', 'a play is on the local day it played')
  ok(recordLocalDate(plays[0], 'createdAt') === null && recordLocalDate(plays[4], 'playedTime') === null, 'and on none by createdAt, or with no time at all')
  // What New tracker and a tracker's settings store for it, then what it counts.
  const stored = cleanConnection(C.chooseSource(null, STABLE))
  ok(same(stored, { collection: STABLE, metric: 'count', dateField: 'playedTime' }), `the stored connection: ${JSON.stringify(stored)}`)
  const days = deriveEntries(plays, stored, 0).map((e) => [e.value.date, e.value.value])
  ok(same(days, [['2019-12-12', 2], ['2026-07-05', 1], ['2026-12-31', 1]]), `plays a day, by when they played: ${JSON.stringify(days)}`)
  ok(deriveEntries(plays, { collection: STABLE, metric: 'count' }, 0).length === 0, 'read by createdAt, as a source that is not known is, none of them count')
  const since = deriveEntries(plays, stored, 0, { since: '2026-07-05' }).map((e) => [e.value.date, e.value.value])
  ok(same(since, [['2026-07-05', 1], ['2026-12-31', 1]]), 'an import written today but played before it was connected stays in the past')
  const seconds = deriveEntries(plays, { ...stored, metric: 'sum', field: 'duration' }, 0).map((e) => [e.value.date, e.value.value])
  ok(same(seconds, [['2026-12-31', 307]]), `the seconds played: ${JSON.stringify(seconds)}`)
  // The older collection, unchanged: the same name, the same date, the same count.
  const old = [{ $type: ALPHA, trackName: 'Cellophane', artists: [{ artistName: 'bootleg gizzard' }], duration: 325, isrc: 'AU2ZC2402016', musicServiceBaseDomain: 'music.apple.com', playedTime: '2026-12-31T18:17:02.409Z', submissionClientAgent: 'multi-scrobbler/0.16.4' }]
  const before = cleanConnection(C.chooseSource(null, ALPHA))
  ok(same(before, { collection: ALPHA, metric: 'count', dateField: 'playedTime' }) && same(deriveEntries(old, before, 0).map((e) => [e.value.date, e.value.value]), [['2026-12-31', 1]]), 'the older collection counts as it did')
  const tracker = (collection, n) => unitFor({ value: { unit: 'plays', connection: { collection, metric: 'count' } } }, n)
  ok(tracker(STABLE, 1) === 'play' && tracker(STABLE, 2) === 'plays' && tracker(ALPHA, 1) === 'play', 'one play, two plays, on either')
  // The Music lover ideas count the collection teal.fm writes now.
  const songs = buildPresetFields(PRESETS['music-scrobbles'])
  const { connectedAt, ...songsConnection } = songs.connection
  ok(same(songsConnection, { collection: STABLE, metric: 'count', dateField: 'playedTime' }) && !!connectedAt && songs.unit === 'plays', `Songs played: ${JSON.stringify(songs.connection)}`)
  const artists = buildPresetFields(PRESETS['music-artists'])
  ok(artists.connection.collection === STABLE && artists.connection.metric === 'distinct' && artists.connection.dateField === 'playedTime', `Discover 100 new artists: ${JSON.stringify(artists.connection)}`)
})

group('settings: where it can be connected, and what a save does', () => {
  const tracker = (inputMethod, extra = {}) => ({ uri: 'at://did:plc:x/app.ethogram.number/t', value: { name: 'X', inputMethod, ...extra } })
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
  const films = { value: { unit: 'films', connection: { collection: 'social.popfeed.feed.log', metric: 'count' } } }
  const books = { value: { unit: 'books', connection: { collection: 'buzz.bookhive.book', metric: 'count' } } }
  ok(unitFor(films, 1) === 'film' && unitFor(films, 2) === 'films', '1 film, 2 films')
  ok(unitFor(books, 1) === 'book' && unitFor({ value: { ...films.value, unit: 'entries' } }, 1) === 'entry', '1 book, 1 entry')
  ok(unitFor({ value: { ...films.value, unit: 'shows' } }, 1) === 'shows' && unitFor({ value: { ...films.value, unit: 'constructor' } }, 1) === 'constructor', 'a unit of your own is your word')
  ok(unitFor({ value: { unit: 'kg' } }, 1) === 'kg' && unitFor({ value: { unit: 'songs', connection: { collection: 'fm.teal.alpha.feed.play', metric: 'distinct' } } }, 1) === 'songs', 'anything else as stored')
  // Every tracker the app itself makes that counts records: none reads "1 articles".
  const made = [
    ...APP_SUGGESTIONS.flatMap((s) => s.sources.map((c) => [s.label, s.unit, c.collection, s.metric || 'count'])),
    ...Object.values(PRESETS).filter((p) => ['count', 'distinct'].includes(p.connection?.metric)).map((p) => [p.name, p.unit, p.connection.collection, p.connection.metric, p.connection.linkPath]),
  ]
  ok(made.length >= 15, `the suggestions and the ideas that count records (${made.length})`)
  for (const [name, unit, collection, metric, linkPath] of made) {
    const t = { value: { unit, connection: { collection, metric, ...(linkPath ? { linkPath } : {}) } } }
    ok(unitFor(t, 1) !== unit && unit.startsWith(unitFor(t, 1).slice(0, 3)) && unitFor(t, 2) === unit, `${name}: 1 ${unitFor(t, 1)}, 2 ${unit}`)
  }
  ok(unitFor({ value: { unit: 'shows', connection: { collection: 'site.standard.document', metric: 'count' } } }, 1) === 'shows' && unitFor({ value: { unit: 'articles', connection: { collection: 'a.b.c', metric: 'count' } } }, 1) === 'articles', 'and only where the app wrote it')
  ok(countsRecords(posts) && countsRecords({ value: { connection: { collection: 'a.b.c', metric: 'distinct' } } }) && !countsRecords({ value: { connection: { collection: 'a.b.c', metric: 'sum' } } }) && !countsRecords({ value: {} }), 'counts records: how many and new ones, not a total')
})

group('a condition with more than one value', () => {
  const posts = [{ langs: ['en'] }, { langs: ['nl', 'de'] }, { langs: ['fr'] }, {}]
  const hits = (f) => posts.map((r) => (matchesFilters(r, [{ path: 'langs', ...f }]) ? 1 : 0)).join('')
  ok(hits({ op: 'eq', equals: 'en' }) === '1000' && hits({ op: 'eq', equals: 'en', orEquals: ['de', 'es'] }) === '1100', 'is: any of them')
  ok(hits({ op: 'neq', equals: 'en' }) === '0111' && hits({ op: 'neq', equals: 'en', orEquals: ['de'] }) === '0011', 'is not: none of them')
  ok(hits({ op: 'contains', equals: 'e' }) === '1100' && hits({ op: 'contains', equals: 'x', orEquals: ['r'] }) === '0010', 'contains: any of them')
  ok(hits({ op: 'exists', orEquals: ['x'] }) === '1110' && hits({ op: 'absent', orEquals: ['en'] }) === '0001', 'a test with no value takes none')
  ok(hits({ op: 'eq', equals: 'en', orEquals: ['', null] }) === '1000' && hits({ op: 'contains', equals: 'x', orEquals: [''] }) === '0000' && hits({ op: 'eq', equals: 'en', orEquals: 'nl' }) === '1000', 'an empty one matches nothing, and only a list is one')
  const stored = (f) => cleanConnection({ collection: 'app.bsky.feed.post', filters: [{ id: 'c1', path: 'langs', ...f }] }).filters?.[0]
  ok(same(stored({ op: 'eq', equals: 'en', orEquals: ['nl', 'en', '', 'nl', 7] }), { path: 'langs', op: 'eq', equals: 'en', orEquals: ['nl', '7'] }), 'stored once each, never empty')
  ok(same(stored({ op: 'eq', equals: 'en', orEquals: [] }), { path: 'langs', op: 'eq', equals: 'en' }) && same(stored({ op: 'exists', equals: 'en', orEquals: ['nl'] }), { path: 'langs', op: 'exists' }), 'and not at all where it says nothing')
  ok(stored({ op: 'eq', equals: '', orEquals: ['nl'] }) === undefined, 'nothing stands beside no value')
  ok(stored({ op: 'eq', equals: 'a', orEquals: Array.from({ length: 300 }, (_, i) => `v${i}`) }).orEquals.length === 100, 'as many as the lexicon takes')
  const ed = C.editableConnection({ collection: 'app.bsky.feed.post', filters: [{ path: 'langs', op: 'eq', equals: 'en', orEquals: ['nl'] }] })
  ok(same(ed.filters[0].orEquals, ['nl']) && same(cleanConnection(C.updateCondition(ed, ed.filters[0].id, { equals: 'de' })).filters, [{ path: 'langs', op: 'eq', equals: 'de', orEquals: ['nl'] }]), 'an edit of the first keeps the others')
  ok(C.moreValuesWords(ed.filters[0]) === 'Or nl.' && C.moreValuesWords({ op: 'exists', orEquals: ['nl'] }) === '' && C.moreValuesWords({ op: 'eq', equals: 'en' }) === '', 'and the form says they are there')
  ok(C.conditionWords(ed.filters[0]) === 'langs is en or nl', C.conditionWords(ed.filters[0]))
  const lex = (n) => JSON.parse(readFileSync(new URL(`../lexicons/app.ethogram.${n}.json`, import.meta.url), 'utf8')).defs.connectionFilter
  ok(same(lex('number'), lex('challenge')) && lex('number').properties.orEquals.maxLength === 100 && lex('number').properties.orEquals.items.maxLength === 256, 'the two lexicons say it in the same words')
})

const DOC = 'site.standard.document'
const PUB = (key) => `at://did:plc:me/site.standard.publication/${key}`
const SHARED = 'at://did:plc:jonas/site.standard.publication/allot'
const ZINE = 'https://zine.example.org'

group('which publications: the condition a pick is stored as', () => {
  ok(P.publicationSource({ collection: DOC }).path === 'site' && P.publicationSource({ collection: 'pub.leaflet.document' }).path === 'publication', 'the two whose articles name one')
  ok([{ collection: 'app.bsky.feed.post' }, { collection: 'app.offprint.document.article' }, { collection: DOC, linkPath: '.site' }, { collection: 'toString' }, {}, null].every((c) => P.publicationSource(c) === null), 'and no other, nor one that counts records naming you')
  const every = C.chooseSource(null, DOC)
  ok(P.pickedPublications(every) === null && same(cleanConnection(every), { collection: DOC, metric: 'count' }), 'every one is no condition')
  const none = C.pickPublications(every, [])
  ok(same(P.pickedPublications(none), []) && C.connectionBlocker(none) === 'Pick a publication' && same(cleanConnection(none), cleanConnection(every)), 'none picked yet stops a save')
  const one = C.pickPublications(every, [PUB('a')])
  ok(C.connectionBlocker(one) === '' && same(cleanConnection(one).filters, [{ path: 'site', op: 'eq', equals: PUB('a') }]), 'one')
  const two = C.pickPublications(one, [SHARED, PUB('a'), PUB('a')])
  ok(same(cleanConnection(two).filters, [{ path: 'site', op: 'eq', equals: SHARED, orEquals: [PUB('a')] }]), 'two, in one order')
  ok(connectionDefinition(two) === connectionDefinition(C.pickPublications(every, [PUB('a'), SHARED])) && !C.definitionChanged(cleanConnection(two), C.editableConnection(cleanConnection(two))), 'picked either way round they are the same, and opening the form changes nothing')
  ok(connectionDefinition(C.pickPublications(two, null)) === connectionDefinition(every), 'and back to every one')
  const docs = [PUB('a'), PUB('b'), SHARED, ZINE, PUB('a')].map((site, i) => ({ site, publishedAt: `2026-10-0${i + 1}T09:00:00Z` }))
  const days = (c) => deriveEntries(docs, { ...cleanConnection(c), dateField: 'publishedAt' }).map((e) => e.value.date.slice(-2)).join()
  ok(days(every) === '01,02,03,04,05' && days(one) === '01,05' && days(two) === '01,03,05', 'and those are what is counted')

  // Beside other conditions, and told from one typed by hand.
  const both = C.addCondition(one)
  ok(both.filters.length === 2 && P.otherConditions(both).length === 1 && both.filters[0].id === P.PUBLICATION_ROW, 'a row of its own')
  const typed = (() => {
    const c = C.addCondition(every)
    return C.updateCondition(c, c.filters[0].id, { path: 'site', equals: PUB('b') })
  })()
  ok(P.pickedPublications(typed) === null && P.otherConditions(typed).length === 1, 'one typed stays where it is typed')
  ok(same(P.pickedPublications(cleanConnection(typed)), [PUB('b')]) && C.editableConnection(cleanConnection(typed)).filters[0].id === P.PUBLICATION_ROW, 'and once saved it is the pick')
  ok(P.pickedPublications({ collection: DOC, filters: [{ path: 'site', op: 'neq', equals: PUB('b') }, { path: 'title', op: 'exists' }] }) === null, 'a test for anything else is a condition')
  ok(P.pickedPublications({ collection: 'app.bsky.feed.post', filters: [{ path: 'site', op: 'eq', equals: 'x' }] }) === null, 'as it is on any other source')
  const keep = cleanConnection({ ...two, filters: [...two.filters, { path: 'title', op: 'exists' }] })
  ok(same(P.withoutPublications(keep), { collection: DOC, metric: 'count', filters: [{ path: 'title', op: 'exists' }] }) && same(P.withoutPublications(cleanConnection(two)), { collection: DOC, metric: 'count' }) && P.withoutPublications(every) === every, 'taken away it leaves the others')
  const inPlace = C.pickPublications({ collection: DOC, filters: [{ path: 'title', op: 'exists' }, { path: 'site', op: 'eq', equals: PUB('a') }] }, [PUB('b')])
  ok(same(inPlace.filters.map((f) => f.equals), ['', PUB('b')]), 'changed, it keeps its place')
})

group('which publications: the ones to pick from', () => {
  const own = [
    { uri: PUB('a'), value: { name: ' Field  notes ', url: 'https://notes.example.com/' } },
    { uri: PUB('b'), value: { name: 'Slow kitchen', url: 'https://Kitchen.example.com' } },
    { uri: PUB('c'), value: { name: 'Long runs', url: 'https://runs.example.com/log/' } },
  ]
  const seen = { [PUB('b')]: 1, [PUB('a')]: 9, [SHARED]: 3, [`${ZINE}/`]: 1, [ZINE]: 1, 'https://kitchen.example.com/': 4, [PUB('gone')]: 2, ['x'.repeat(300)]: 5 }
  const list = P.publicationChoices({ own, seen, named: { [SHARED]: { name: 'The allotment' }, [PUB('gone')]: null } })
  const line = (c) => `${c.name} ${c.records} ${c.site} ${c.values.length}`
  const want = ['Field notes 9 notes.example.com 1', 'Slow kitchen 5 kitchen.example.com 2', 'The allotment 3  1', 'Unnamed publication 2 gone 1', 'zine.example.org 2 zine.example.org 2', 'Long runs 0 runs.example.com/log 1']
  ok(same(list.map(line), want), list.map(line).join(' | '))
  const src = C.sourceOf(DOC)
  ok(same(list.map((c) => P.choiceLine(c, src)), ['9 records · notes.example.com', '5 records · kitchen.example.com', '3 records', '2 records · gone', '2 records', 'No records yet · runs.example.com/log']), list.map((c) => P.choiceLine(c, src)).join(' | '))
  ok(P.choiceLine(list[0], src, { capped: true }) === 'notes.example.com' && P.choiceLine({ ...list[0], records: 1 }, src) === '1 record · notes.example.com', 'no figure from a read that stopped early')
  // A publication named both ways is one choice, and ticking it takes both.
  const kitchen = list[1]
  const on = P.withPublication([PUB('a')], kitchen, true)
  ok(on.length === 3 && P.isPicked(kitchen, on) && P.isPicked(list[0], on) && !P.isPicked(list[2], on) && same(P.withPublication(on, kitchen, false), [PUB('a')]), 'ticked and unticked whole')
  const half = P.publicationChoices({ own, seen, picked: [PUB('b')] })
  ok(half.filter((c) => c.site === 'kitchen.example.com').length === 2, 'two while only one of its names is counted')
  const all = P.publicationChoices({ own, seen, picked: [PUB('b'), 'https://kitchen.example.com/'] })
  ok(all.filter((c) => c.site === 'kitchen.example.com').length === 1, 'and one when both are')
  const old = P.publicationChoices({ own, picked: [PUB('z')] })
  ok(old.some((c) => c.key === PUB('z') && c.name === P.UNNAMED && c.records === 0), 'one counted before is there to take away, whatever has become of it')
  ok(same(P.publicationChoices(), []) && P.publicationChoices({ own: [{ uri: PUB('a'), value: null }, { uri: PUB('a'), value: {} }] }).length === 1, 'nothing, and a record that says nothing')
  ok(P.publicationChoices({ own: [{ uri: 'at://did:plc:me/pub.leaflet.publication/x', value: { name: 'Leaves', base_path: 'me.leaflet.pub' } }] })[0].site === 'me.leaflet.pub', 'Leaflet’s say their address another way')
})

group('which publications: in words, in the settings and for someone else', () => {
  const two = [PUB('a'), SHARED]
  const named = { [PUB('a')]: { name: 'Field notes' }, [SHARED]: { name: 'The allotment' } }
  ok(P.publicationsValue(two, named) === 'Field notes, The allotment' && P.publicationsValue([ZINE], {}) === 'zine.example.org', 'by name')
  ok(P.publicationsValue(two) === '2 publications' && P.publicationsValue([PUB('a')], { [PUB('a')]: null }) === '1 publication', 'how many, until every name is known')
  ok(P.publicationsValue([PUB('a'), 'https://notes.example.com'], { [PUB('a')]: { url: 'https://notes.example.com/' } }) === 'notes.example.com', 'one named both ways is said once')
  const c = { collection: DOC, metric: 'count', dateField: 'publishedAt', filters: [{ path: 'site', op: 'eq', equals: PUB('a'), orEquals: [SHARED] }, { path: 'title', op: 'exists' }], connectedAt: '2026-09-08T08:30:00Z' }
  const row = (rows, id) => rows.find((r) => r.id === id)
  const rows = C.summaryRows(c, { named })
  ok(same(rows.map((r) => r.id), ['source', 'metric', 'publications', 'filters', 'date', 'since', 'past']) && same(row(rows, 'publications'), { id: 'publications', title: 'Only in', value: 'Field notes, The allotment' }) && row(rows, 'filters').value === 'title exists', 'a row of its own, apart from the conditions')
  ok(!C.summaryRows({ ...c, filters: [] }).some((r) => r.id === 'publications'), 'and none when every one counts')
  const facts = { records: 12, days: 0, total: 0, last7: [], dates: [] }
  ok(C.previewWords(facts, { connection: { ...c, filters: c.filters.slice(0, 1) } }).today === 'None are in the publications you picked.' && /^Check the conditions/.test(C.previewWords(facts, { connection: c }).today), 'why none count')

  const tracker = { uri: 'at://did:plc:me/app.ethogram.number/t', value: { inputMethod: 'value', unit: 'articles', connection: c } }
  const template = templateFromTracker(tracker)
  ok(same(template.connection.filters, [{ path: 'title', op: 'exists' }]), 'a challenge built from it leaves yours out')
  ok(templateFromTracker({ value: tracker.value }).connection.filters.length === 2 && templateConnection({ substrate: 'number', template: templateFromTracker({ value: tracker.value }) }).filters[0].orEquals.length === 1, 'and keeps what was typed for the challenge')
  const idea = { id: 'app:articles', key: 'articles', suggestion: true, preset: { connection: { collection: DOC, metric: 'count', dateField: 'publishedAt' } } }
  const draft = { connection: C.pickPublications({ ...idea.preset.connection }, [PUB('a')]) }
  ok(draftMatchesSuggestion(draft, idea) && !draftMatchesSuggestion({ connection: c }, idea), 'its suggestion stays chosen while you pick')
  ok(trackedSuggestion(idea, [tracker]) === null && trackedSuggestion(idea, [{ value: { connection: idea.preset.connection } }]) !== null, 'one that counts some of them doesn’t stand for all')
  for (const words of Object.values(P.PUBLICATION_COPY)) ok(!EM_DASH.test(words) && !/'/.test(words), words)
})

group('whether a collection has changed, told from the repo’s tree', () => {
  const me = 'did:plc:me'
  const POSTS = 'app.bsky.feed.post'
  const heldOf = (records, collection = POSTS, did = me) => {
    const tree = repoTree(did, '3rev', [...records])
    return repoRange(EDGES.map((rkey) => tree.proof(`${collection}/${rkey}`)), did, collection).held.join('\n')
  }
  // Everything that happens to a repo, a step at a time, its collections
  // beside each other in name: what is told of one is the same when nothing
  // in it has changed (nearly always: a doubt only costs a read), and is never
  // what was told of it when it held anything else.
  const near = [POSTS, 'app.bsky.feed.postgate', 'app.bsky.feed.like', 'app.bsky.feed.repost', 'a.b.c', 'zz.y.x']
  let seed = 7
  const any = (n) => (seed = (seed * 48271) % 2147483647) % n
  const rkey = () => (any(8) ? `3k${any(1e9).toString(36)}` : ['-', '~', '~a', 'self', 'Zed', '0', ':x', '_y'][any(8)])
  const records = new Map()
  const told = new Map() // what was told -> what the collection held
  let [stood, missed] = [0, 0]
  let last = null
  for (let step = 0; step < 400; step++) {
    const keys = [...records.keys()]
    for (let n = step < 20 ? 30 : 1 + any(2); n > 0; n--) {
      if (step > 20 && keys.length && any(2)) records[any(2) ? 'delete' : 'set'](keys[any(keys.length)], step)
      else records.set(`${near[any(near.length)]}/${rkey()}`, step)
    }
    const held = JSON.stringify([...records].filter(([k]) => k.startsWith(`${POSTS}/`)).sort())
    const now = heldOf(records)
    if (told.has(now) && told.get(now) !== held) ok(false, `step ${step}: the same was told of something else`)
    told.set(now, held)
    if (last?.held === held) {
      stood++
      if (last.now !== now) missed++
    }
    last = { held, now }
  }
  ok(stood > 150 && missed < stood / 20, `it stood still ${stood} times, and ${missed} of them weren’t told`)

  const few = new Map([[`${POSTS}/3a`, 1], [`${POSTS}/3b`, 1], ['a.b.c/self', 1]])
  ok(heldOf(few) !== heldOf(new Map([...few, [`${POSTS}/3b`, 2]])), 'an edit, the keys the same')
  ok(heldOf(new Map()) === '' && heldOf(new Map([['a.b.c/self', 1]])) === '' && heldOf(few) !== '', 'a collection with nothing in it')
  const tree = (did, rev, list = few) => EDGES.map((e) => repoTree(did, rev, [...list]).proof(`${POSTS}/${e}`))
  ok(repoRange(tree(me, '3a'), me, POSTS).rev === '3a', 'the commit’s revision')
  ok(repoRange([tree(me, '3a')[0], tree(me, '3b')[1]], me, POSTS) === null, 'written to between the two answers')
  const throws = (fn) => {
    try {
      fn()
      return false
    } catch {
      return true
    }
  }
  ok(throws(() => repoRange(tree('did:plc:other', '3a'), me, POSTS)), 'another repo’s')
  const whole = tree(me, '3a')
  for (const [what, bytes] of Object.entries({ nothing: new Uint8Array(), 'a page of HTML': Buffer.from('<html><body>Bad gateway</body></html>'), 'half of it': whole[0].subarray(0, 90), 'the end cut off': whole[0].subarray(0, whole[0].length - 5) })) {
    ok(throws(() => repoRange([bytes, bytes], me, POSTS)), what)
  }
})

group('a note of what was counted, and when it goes for something', () => {
  const at = (rev, mark) => ({ rev, mark })
  const now = 1e12
  const note = (x) => newNote({ read: 'r', days: {}, now, ...x })
  ok(note({ before: at('1', 'm'), after: at('1', 'm') }).sure, 'the repo stood still')
  ok(!note({ before: at('1', 'm'), after: at('2', 'm') }).sure && !note({ before: null, after: at('2', 'm') }).sure, 'it was written to, or nobody knows')
  ok(note({ before: at('1', 'm'), after: at('2', 'm'), last: { mark: 'm', read: 'r' } }).sure, 'the same records twice under the same mark')
  ok(!note({ before: at('1', 'm'), after: at('2', 'm'), last: { mark: 'm', read: 'q' } }).sure && !note({ after: at('2', 'm'), last: { mark: 'l', read: 'r' } }).sure, 'other records, or another mark')
  ok(note({ before: at('1', 'm'), after: null }) === null, 'a host that doesn’t say')
  const sure = note({ before: at('1', 'm'), after: at('1', 'm') })
  ok(noteStands(sure, at('9', 'm'), now + 1) && !noteStands(sure, at('1', 'n'), now + 1) && !noteStands(sure, null, now + 1) && !noteStands(null, at('1', 'm'), now), 'it goes by the mark alone')
  ok(!noteStands(sure, at('1', 'm'), now + 24 * 36e5) && !noteStands(sure, at('1', 'm'), now - 1) && !noteStands({ ...sure, at: undefined }, at('1', 'm'), now), 'for a day, by a clock that hasn’t gone back')
})

group('the code that counts a source is the one COUNTED_AS is of', () => {
  // A declaration at the left margin, to the line that closes it.
  const from = (file, ...names) => {
    const lines = readFileSync(new URL(`../src/${file}`, import.meta.url), 'utf8').split('\n')
    return names.map((name) => {
      const start = lines.findIndex((l) => new RegExp(`^(export )?((async )?function ${name}\\(|const ${name} = )`).test(l))
      const open = /[{[(]$/.test(lines[start] || '')
      return start < 0 ? `no ${name}` : lines.slice(start, open ? lines.findIndex((l, i) => i > start && /^[}\])]/.test(l)) + 1 : start + 1).join('\n')
    })
  }
  const code = [
    ...from('utils/connection.js', 'OLD_FIELDS', 'fieldPath', 'hop', 'getByPath', 'BARE_DATE', 'recordLocalDate', 'localDateOf', 'valuesOf', 'testFilter', 'matchesFilters', 'toEntries', 'deriveEntries', 'LAST_FEW', 'reachedDay'),
    ...from('utils/scale.js', 'toStored'),
    ...from('utils/tid.js', 'tidMillis'),
    ...from('utils/linkSources.js', 'MENTION', 'pathsOf', 'stopsAtADay', 'FIRST_MOMENT', 'AHEAD_MS', 'linkRecord'),
    ...from('services/connectionService.js', 'PAGE', 'DEFAULT_MAX_PAGES', 'listForeignRecords', 'ENOUGH_OLDER', 'listLinkedRecords'),
    ...from('state/trackerStore.js', 'readFor', 'connectedDayOf', 'firstDayWanted', 'toWrite', 'countIn'),
  ]
  ok(!code.some((c) => c.startsWith('no ')), code.filter((c) => c.startsWith('no ')).join(', '))
  const mark = createHash('sha256')
  for (const c of code) mark.update(transformSync(c.replace(/^export /, ''), { minifyWhitespace: true }).code)
  const got = mark.digest('hex').slice(0, 12)
  ok(COUNTED_AS === 2 && got === 'c74e8a2b4f74', `it has changed: where the same records now count as anything else, raise COUNTED_AS in src/state/countedSources.js; then this is ${got}`)
})

console.log(`\n${checks - failures}/${checks} checks passed`)
process.exit(failures ? 1 : 0)
