#!/usr/bin/env node
// Asserts the Friends and profile models (plan P5.1, P5.2):
// src/utils/friendsFeed.js (one card per person per check-in session, the
// chip and note words, the engagement gate, your own items merged in),
// src/utils/friendsProfile.js (the tabs, the head's words, the tiles, the
// streak only when shown) and src/utils/friendsGroups.js (the challenge
// list's order and figures), src/utils/friendsOccurrences.js (reading other
// people's check-ins off their PDS, so their cards name them),
// src/utils/friendsBluesky.js (DD5's "You follow them on Bluesky"; D-56: who
// of them is here, Follow all's words, a profile that isn't here yet), the
// profile tabs utils/permalinks.js routes, and the notification titles'
// names. Uses the preview fixture
// (scripts/preview/fixture.mjs) at the artboards' moment, Sunday 18 October
// 2026, 20:20, for your own check-ins, and hand-made AppView rows for other
// people's. Units (D-24, D-25, P8.1): a measured amount or column reads in
// the viewer's system, a pin only for its owner, through src/utils/feed.js,
// feedItem.js, friendsFeed.js, friendsProfile.js and friendsGroups.js; free
// text prints exactly as before. Private fields (D-26, P8.3): a form's
// column off your profile or in a private space never reaches a card,
// Activity or a profile (feedItem.js#broadcastItemFields over AppView and PDS
// records, myFeedItems over your own joined rows, friendsFeed.js#rowWords as
// the chokepoint), a column made public after rows were written prints
// nothing from their parts, and a schema with no column visibility prints
// exactly as before. Routes (D-28, P8.6): an item and a card carry a route
// only for a workout whose routes are Public in effect, outside any space,
// from the public entry's own trimmed route (fieldPrivacy.js#broadcastRoute),
// never a part's; a tracker whose routes went private or off draws no old
// one; every other item and card is exactly as before. Your own rows off
// the index yield to the store (feedItem.js#ownRowGone over
// state/deletedHere.js#noteWrites: one you deleted here, or took off your
// profile, is gone whatever the index still answers, and an Undo puts it
// back), and utils/listPresence.js says which rows of a list close up, open
// or simply stand (the feed's cards, ui/Presence). Pure Node:
// `node scripts/check-friends.mjs`.
import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import { buildFixture, PREVIEW_DID, FRIENDS } from './preview/fixture.mjs'
import * as F from '../src/utils/friendsFeed.js'
import * as P from '../src/utils/friendsProfile.js'
import * as G from '../src/utils/friendsGroups.js'
import { entryOnProfile, ownRowGone, myFeedItems, feedEntryText, feedItemFor, feedItemFromRecords, broadcastItemFields, entriesFromItems } from '../src/utils/feedItem.js'
import { presentRows, settleRow, rowsMoving } from '../src/utils/listPresence.js'
import { noteWrites, deletedHere, resetDeletedHere } from '../src/state/deletedHere.js'
import { joinPart, partRecordUri, publicValueOf } from '../src/utils/fieldPrivacy.js'
import { buildSpaceUri } from '../src/utils/spaceUri.js'
import { SPACE_TYPES, PERSONAL_SKEY } from '../src/constants/spaces.js'
import { buildFeed } from '../src/utils/feed.js'
import * as U from '../src/utils/units.js'
import { TRACKER_COLLECTIONS, buildAtUri } from '../src/services/trackerService.js'
import * as O from '../src/utils/friendsOccurrences.js'
import { dayIso, phaseOf, whenWords } from '../src/utils/groups.js'
import * as B from '../src/utils/friendsBluesky.js'
import { PROFILE_TABS as ROUTED_TABS, parseRecordRoute } from '../src/utils/permalinks.js'
import { notificationTitle } from '../src/utils/youNotifications.js'
import * as W from '../src/utils/workout.js'
import * as R from '../src/utils/route.js'
import { emojiFor } from '../src/utils/trackerGlyph.js'
import { itemReading } from '../src/utils/readings.js'
import { setTimeFormatViewer } from '../src/utils/timeOfDay.js'
import { seeAllLabel } from '../src/utils/format.js'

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
const ok = (v, msg) => assert.ok(v, msg)

const NOW = new Date('2026-10-18T20:20:00')
const fx = buildFixture(PREVIEW_DID, NOW)
const S = fx.snapshot
const byName = (n) => S.trackers.find((t) => t.value?.name === n)
const mira = FRIENDS.find((f) => f.key === 'mira')
const jonas = FRIENDS.find((f) => f.key === 'jonas')

// Your own items as the hook builds them (URIs filled in, decorated).
function ownItems() {
  const byUri = new Map(S.trackers.map((t) => [t.uri, t]))
  return myFeedItems(S.trackers, S.entriesByTracker, { did: PREVIEW_DID, handle: 'alexrivera.bsky.social', now: NOW })
    .filter((it) => it.type === 'entry')
    .map((it) => {
      const uri = it.entry?.uri || buildAtUri(PREVIEW_DID, TRACKER_COLLECTIONS.entry, it.rkey)
      return F.decorateOwnItem({ ...it, uri, id: uri, actorName: 'Alex Rivera' }, byUri.get(it.trackerUri), 'everyone')
    })
}

// An AppView row, as feedService.enrichEntries shapes it.
let seq = 0
function row(person, { name, color, substrate = 'number', inputMethod = 'value', value, unit = '', scale = 0, note = '', at, engagement = null, choice = '', title = '', fields = null, fieldSchema = null, trackerUri }) {
  seq++
  const uri = `at://${person.did}/${TRACKER_COLLECTIONS.entry}/3k${String(seq).padStart(11, '0')}`
  return {
    id: uri,
    uri,
    actorDid: person.did,
    actorHandle: person.handle,
    actorName: person.displayName,
    actorAvatar: '',
    trackerUri: trackerUri || `at://${person.did}/${TRACKER_COLLECTIONS[substrate]}/${name.toLowerCase().replace(/\W+/g, '')}`,
    engagement,
    substrate,
    inputMethod,
    fieldSchema,
    fields,
    name,
    color,
    unit,
    scale,
    date: at.slice(0, 10),
    value,
    title,
    note,
    choice,
    createdAt: at,
    indexedAt: at,
    likeCount: 0,
    likedByMe: false,
    commentCount: 0,
  }
}

/* ---- words ---- */

check('when words: today, yesterday, this week, older', () => {
  eq(F.whenWords(new Date('2026-10-18T20:12').getTime(), NOW), '20:12')
  eq(F.whenWords(new Date('2026-10-17T21:02').getTime(), NOW), 'Yesterday 21:02')
  eq(F.whenWords(new Date('2026-10-15T07:40').getTime(), NOW), 'Thu 07:40')
  eq(F.whenWords(new Date('2026-10-02T09:05').getTime(), NOW), '2 Oct 09:05')
  eq(F.whenWords(new Date('2025-12-30T09:05').getTime(), NOW), '30 Dec 2025 09:05')
  eq(F.whenWords(NaN, NOW), '')
})

check('check-in words', () => {
  eq(F.checkinWords('Evening'), 'Evening check-in')
  eq(F.checkinWords('Sunday check-in'), 'Sunday check-in')
  eq(F.checkinWords(''), 'Check-in')
})

check('amounts keep the tracker precision (D11 "Run 12.0 km")', () => {
  eq(F.amountText(120, 1, 'km'), '12.0 km')
  eq(F.amountText(84, 1, 'km'), '8.4 km')
  eq(F.amountText(8, 0, 'glasses'), '8 glasses')
  eq(F.amountText(715, 1, ''), '71.5')
})

check('readings per kind', () => {
  const base = { name: 'X', scale: 0 }
  eq(F.itemReading({ ...base, substrate: 'number', inputMethod: 'value', value: 84, scale: 1, unit: 'km' }), '8.4 km')
  eq(F.itemReading({ ...base, substrate: 'number', inputMethod: 'counter', value: 8, target: 8 }), '8 of 8')
  eq(F.itemReading({ ...base, substrate: 'number', inputMethod: 'counter', value: 6, unit: 'glasses' }), '6 glasses')
  eq(F.itemReading({ ...base, substrate: 'number', inputMethod: 'toggle', value: 1 }), '')
  eq(F.itemReading({ ...base, substrate: 'number', inputMethod: 'toggle', value: 0 }), null, 'a recorded miss is not shown')
  eq(F.itemReading({ ...base, substrate: 'number', inputMethod: 'rating', value: 4 }), 'Good')
  eq(F.itemReading({ ...base, substrate: 'number', inputMethod: 'rating', value: 2, ratingLabels: ['Bad', 'Fine', 'Grand'], ratingMin: 1 }), 'Fine')
  eq(F.itemReading({ ...base, substrate: 'number', inputMethod: 'rating', value: 0, ratingLabels: ['Zero', 'One'], ratingMin: 0 }), 'Zero')
  eq(F.itemReading({ ...base, substrate: 'time', value: 2400 }), '40m')
  eq(F.itemReading({ ...base, substrate: 'time', value: 4200 }), '1h 10m')
  eq(F.itemReading({ ...base, substrate: 'list', value: 1, note: 'Picked chard' }), '')
  eq(F.itemReading({ ...base, substrate: 'list', value: 1, choice: 'Weeded' }), 'Weeded')
  eq(F.itemReading({ ...base, substrate: 'dataset' }), '')
  eq(F.itemReading({ ...base, substrate: 'game', result: 'win' }), 'Won')
})

check('notes: number, list, dataset rows with the schema', () => {
  eq(F.itemNote({ substrate: 'number', note: '  Canal loop, finally dry. ' }), 'Canal loop, finally dry.')
  eq(F.itemNote({ substrate: 'list', title: 'Bed three', note: 'Garlic in.' }), 'Bed three · Garlic in.')
  const schema = [
    { key: 'exercise', label: 'Exercise', type: 'text' },
    { key: 'sets', label: 'Sets', type: 'number' },
    { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 },
  ]
  eq(F.itemNote({ substrate: 'dataset', fieldSchema: schema, fields: [{ key: 'exercise', text: 'Squat' }, { key: 'sets', value: 5 }, { key: 'weight', value: 800 }] }), 'Squat · 5 · 80 kg')
  const lift = [...schema.slice(0, 2), { key: 'reps', label: 'Reps', type: 'number' }, schema[2]]
  eq(F.rowWords(lift, [{ key: 'exercise', text: 'Bench' }, { key: 'sets', value: 5 }, { key: 'reps', value: 5 }, { key: 'weight', value: 525 }]), 'Bench · 5 × 5 · 52.5 kg')
  eq(F.itemNote({ substrate: 'dataset', fields: [{ key: 'exercise', text: 'Squat' }] }), '', 'no schema, no guessed words')
})

check('daily target: a reach on the day, never a weekly sum', () => {
  eq(F.dailyTarget(byName('Water')), 8)
  eq(F.dailyTarget(byName('Run')), null)
  eq(F.dailyTarget(byName('Mood')), null)
})

/* ---- your own check-ins ---- */

const idx = F.occurrenceIndex(S.checkinRecords, S.checkins)
const own = ownItems()

check('your own items: public trackers only, no off-profile Mood', () => {
  ok(own.length > 0)
  ok(own.every((i) => i.uri && i.uri.startsWith(`at://${PREVIEW_DID}/`)))
  ok(!own.some((i) => i.name === 'Mood'), 'Mood is off your profile')
  const water = own.find((i) => i.name === 'Water' && i.date === '2026-10-18')
  eq(water.target, 8)
  eq(water.color, 'slate')
})

check('an entry the morning check-in asked for names it', () => {
  const meditate = own.find((i) => i.name === 'Meditate' && i.date === '2026-10-18')
  const occ = idx(meditate)
  ok(occ, 'Meditate today belongs to the morning check-in')
  eq(occ.name, 'Morning check-in')
  const weight = own.find((i) => i.name === 'Weight' && i.date === '2026-10-18')
  eq(idx(weight)?.key, occ.key)
})

check('Water logged outside the check-in today has no occurrence', () => {
  const water = own.find((i) => i.name === 'Water' && i.date === '2026-10-18')
  eq(idx(water), null)
})

check('yesterday evening: Run belongs to the evening check-in', () => {
  const run = own.find((i) => i.name === 'Run' && i.date === '2026-10-17')
  eq(idx(run)?.name, 'Evening check-in')
})

check('a list answer the occurrence lists by URI belongs to it', () => {
  const garden = own.filter((i) => i.name === 'Garden log' && i.date === '2026-10-15')
  ok(garden.length >= 1)
  ok(garden.some((g) => idx(g)?.name === 'Evening check-in'))
})

const occurrenceOf = (i) => (i.actorDid === PREVIEW_DID ? idx(i) : null)
const ownCards = F.clusterItems(own, { occurrenceOf })

check('one card per check-in occurrence: this morning holds Weight and Meditate', () => {
  const morning = ownCards.find((c) => c.occ?.name === 'Morning check-in' && c.items.some((i) => i.date === '2026-10-18'))
  ok(morning)
  const names = morning.items.map((i) => i.name).sort()
  eq(names, ['Meditate', 'Weight'])
  const w = F.cardWords(morning, NOW)
  eq(w.meta, 'Morning check-in · 07:12')
  eq(w.chips.map((c) => c.text).sort(), ['Meditate', 'Weight 71.4 kg'])
  eq(w.chips.find((c) => c.text === 'Meditate').color, 'moss')
})

check('cards are newest first and never mix people', () => {
  for (let i = 1; i < ownCards.length; i++) ok(ownCards[i - 1].newest >= ownCards[i].newest)
  ok(ownCards.every((c) => c.items.every((i) => i.actorDid === PREVIEW_DID)))
})

check('the lead is the earliest item, so it stays put as answers join', () => {
  for (const c of ownCards) {
    const t = c.items.map((i) => F.itemTime(i))
    eq(F.itemTime(c.lead), Math.min(...t))
  }
})

check('cards come in the order they print (a check-in by its finish)', () => {
  for (let i = 1; i < ownCards.length; i++) ok(ownCards[i - 1].at >= ownCards[i].at, `${ownCards[i - 1].id} before ${ownCards[i].id}`)
  const morning = ownCards.find((c) => c.occ?.name === 'Morning check-in' && c.items.some((x) => x.date === '2026-10-18'))
  eq(morning.at, Date.parse(morning.occ.at))
})

check('a number re-logged later in the day is no longer the check-in answer', () => {
  const water = own.find((i) => i.name === 'Water' && i.date === '2026-10-17')
  const occ = idx(water)
  ok(occ, 'yesterday evening asked for Water')
  // The one entry a day, rewritten at 23:10 by a one-tap from Trackers.
  const relogged = { ...water, createdAt: '2026-10-17T23:10:00' }
  eq(idx(relogged), null)
  const cards2 = F.clusterItems([relogged], { occurrenceOf })
  eq(F.cardWords(cards2[0], NOW).meta, 'Water · Yesterday 23:10')
  // An entry with no stamp at all still files under the day's answer.
  eq(idx({ ...water, createdAt: undefined })?.key, occ.key)
})

/* ---- other people (AppView rows) ---- */

const miraEvening = [
  row(mira, { name: 'Run', color: 'brick', value: 84, scale: 1, unit: 'km', note: 'Canal loop, finally dry.', at: '2026-10-18T20:05:00' }),
  row(mira, { name: 'Water', color: 'slate', inputMethod: 'counter', value: 8, unit: 'glasses', at: '2026-10-18T20:08:00' }),
  row(mira, { name: 'Meditate', color: 'moss', inputMethod: 'toggle', value: 1, at: '2026-10-18T20:10:00' }),
  row(mira, { name: 'Reading', color: 'plum', substrate: 'time', inputMethod: 'clock', value: 2400, at: '2026-10-18T20:12:00' }),
]
const miraMorning = [row(mira, { name: 'Stretch', color: 'moss', inputMethod: 'toggle', value: 1, at: '2026-10-18T07:40:00' })]
const jonasMorning = [
  row(jonas, { name: 'Run', color: 'brick', value: 120, scale: 1, unit: 'km', at: '2026-10-18T07:30:00' }),
  row(jonas, { name: 'Sleep', color: '', substrate: 'time', inputMethod: 'clock', value: 6 * 3600 + 50 * 60, at: '2026-10-18T07:35:00' }),
  row(jonas, { name: 'Stretch', color: 'moss', inputMethod: 'toggle', value: 1, at: '2026-10-18T07:40:00' }),
  row(jonas, { name: 'Pushups', color: 'kraft', inputMethod: 'toggle', value: 0, at: '2026-10-18T07:41:00' }),
]
const cards = F.clusterItems([...miraEvening, ...jonasMorning, ...miraMorning])

check('a person’s sitting is one card (D11 Mira, 20:12)', () => {
  eq(cards.length, 3)
  const m = cards[0]
  eq(m.actorDid, mira.did)
  const w = F.cardWords(m, NOW)
  eq(w.meta, '20:12')
  eq(w.chips.map((c) => c.text), ['Run 8.4 km', 'Water 8 glasses', 'Meditate', 'Reading 40m'])
  eq(w.chips.map((c) => c.color), ['brick', 'slate', 'moss', 'plum'])
  eq(w.notes, [{ id: `${miraEvening[0].id}-note`, tracker: 'Run', color: 'brick', text: 'Canal loop, finally dry.' }])
  eq(m.lead.uri, miraEvening[0].uri, 'the earliest entry')
})

// Written at their day's noon in UTC, with no time of their own. `heard`: when
// the index last got one (local).
const auto = (person, name, date, heard, extra = {}) => ({
  ...row(person, { name, color: 'plum', inputMethod: 'counter', value: 3, at: `${date}T12:00:00.000Z` }),
  date,
  indexedAt: heard ? new Date(heard).toISOString() : undefined,
  ...extra,
})

check('automatic figures the index never gave say their day, never a clock', () => {
  const songs = (date, extra = {}) => auto(mira, 'Songs', date, null, extra)
  const meta = (...items) => F.cardWords(F.clusterItems(items)[0], NOW).meta
  eq(meta(songs('2026-10-18')), 'Songs · Today')
  eq(meta(songs('2026-10-17')), 'Songs · Yesterday')
  eq(meta(songs('2026-10-15')), 'Songs · Thu')
  eq(meta(songs('2026-10-02')), 'Songs · 2 Oct')
  eq(meta(songs('2025-12-30')), 'Songs · 30 Dec 2025')
  eq(meta(songs('2026-10-18', { createdAt: '2026-10-18T12:00:00+00:00' })), 'Songs · Today', 'as the AppView writes the stamp')
  const noon = new Date('2026-10-18T12:00:00.000Z')
  eq(meta(songs('2026-10-18', { startedAt: noon.toISOString() })), `Songs · ${F.whenWords(noon.getTime(), NOW)}`, 'what started then did')
})

check('an automatic figure is when it was counted, in its words and its place', () => {
  const said = (items, opts) => F.clusterItems(items, opts).map((c) => `${c.actorDid === mira.did ? 'Mira' : 'Jonas'}: ${F.cardWords(c, NOW).meta}`)
  const coffee = row(mira, { name: 'Coffee', color: 'kraft', inputMethod: 'counter', value: 1, at: new Date('2026-10-18T16:39').toISOString() })
  const water = row(jonas, { name: 'Water', color: 'slate', inputMethod: 'counter', value: 3, at: new Date('2026-10-18T07:23').toISOString() })
  // Counted at 16:57 and 13:29: over and under what was logged by hand, never all at noon in UTC.
  eq(said([auto(mira, 'Songs', '2026-10-18', '2026-10-18T16:57'), coffee, auto(jonas, 'Posts', '2026-10-18', '2026-10-18T13:29'), water]), [
    'Mira: Songs · 16:57',
    'Mira: Coffee · 16:39',
    'Jonas: Posts · 13:29',
    'Jonas: Water · 07:23',
  ])
  eq(said([auto(mira, 'Songs', '2026-10-17', '2026-10-17T21:10')]), ['Mira: Songs · Yesterday 21:10'])
  // Yesterday counted to its end this morning: yesterday's, at the top of it, and no time.
  const late = row(jonas, { name: 'Water', color: 'slate', inputMethod: 'counter', value: 3, at: new Date('2026-10-17T22:00').toISOString() })
  eq(said([late, auto(mira, 'Songs', '2026-10-17', '2026-10-18T08:02'), water]), ['Jonas: Water · 07:23', 'Mira: Songs · Yesterday', 'Jonas: Water · Yesterday 22:00'])
  const last = new Date('2026-10-18T00:00').getTime() - 1
  eq(F.itemTime(auto(mira, 'Songs', '2026-10-17', last)), last, 'the day’s last moment is still its own')
  eq(said([auto(mira, 'Songs', '2026-10-17', last)]), ['Mira: Songs · Yesterday 23:59'])
})

check('what was counted in a day is one card, apart from what was logged by hand', () => {
  const journal = row(mira, { name: 'Journal', color: 'kraft', substrate: 'list', value: 1, note: 'Rain.', at: new Date('2026-10-18T15:48').toISOString() })
  const reading = row(mira, { name: 'Reading', color: 'plum', substrate: 'time', inputMethod: 'clock', value: 600, at: new Date('2026-10-18T15:36').toISOString() })
  const songs = auto(mira, 'Songs', '2026-10-18')
  const posts = auto(mira, 'Posts', '2026-10-18', '2026-10-18T11:02')
  const cardsAt = (at) => F.clusterItems([{ ...songs, indexedAt: new Date(at).toISOString() }, journal, posts, reading])
  const names = (c) => c.items.map((i) => i.name)
  const threads = new Set()
  // Counted a minute before the journal, and again an hour after it: her own card, its lead and its time stay.
  for (const at of ['2026-10-18T15:47', '2026-10-18T16:20']) {
    const cards = cardsAt(at)
    eq(cards.length, 2)
    const hers = cards.find((c) => c.items.includes(journal))
    eq([names(hers), hers.lead.uri, F.cardWords(hers, NOW).meta], [['Reading', 'Journal'], reading.uri, '15:48'])
    const counts = cards.find((c) => c !== hers)
    threads.add(`${counts.id} ${counts.lead.uri}`)
    eq([names(counts), F.cardWords(counts, NOW).meta], [['Posts', 'Songs'], at.slice(11)])
  }
  const early = cardsAt('2026-10-18T09:00').find((c) => !c.items.includes(journal))
  threads.add(`${early.id} ${early.lead.uri}`)
  eq(threads.size, 1, 'its likes and replies hang off the same entry, whichever was counted last')
  eq(F.clusterItems([auto(mira, 'Songs', '2026-10-18', '2026-10-18T00:10'), auto(mira, 'Songs', '2026-10-17', '2026-10-17T23:55')]).length, 2, 'a day each')
})

// As enrichEntries hands one on: the tracker's public record whole, its connection with it.
check('one of what a source counts reads singular, wherever someone else’s is shown', () => {
  const posts = { name: 'Bluesky posts', inputMethod: 'value', unit: 'posts', visibility: 'public', connection: { collection: 'app.bsky.feed.post', metric: 'count' } }
  const item = (value, rec = posts) => ({
    ...auto(mira, rec.name, '2026-10-18', '2026-10-18T16:57', { inputMethod: rec.inputMethod, unit: rec.unit, value }),
    trackerRecord: rec,
  })
  const chip = (it) => F.cardWords(F.clusterItems([it])[0], NOW).chips[0].text
  eq([chip(item(1)), chip(item(2)), chip(item(0))], ['Bluesky posts 1 post', 'Bluesky posts 2 posts', 'Bluesky posts 0 posts'])
  const card = F.clusterItems([item(1)])[0]
  eq(F.cardLog(card, F.cardWords(card, NOW).chips[0].id, NOW).figure, '1 post', 'the sheet its chip opens')
  eq(feedEntryText(item(1)), '1 post')
  eq(itemReading(item(1)), '1 post')
  // Read cold off their host, and your own.
  const did = mira.did
  const uri = `at://${did}/${TRACKER_COLLECTIONS.number}/posts`
  const entry = { uri: `at://${did}/${TRACKER_COLLECTIONS.entry}/p1`, rkey: 'p1', value: { tracker: uri, trackerKind: 'number', date: '2026-10-18', value: 1, auto: true, createdAt: '2026-10-18T12:00:00.000Z' } }
  eq(F.itemReading(feedItemFromRecords(entry, { uri, value: posts }, null)), '1 post')
  const own = myFeedItems([{ uri, substrate: 'number', value: posts }], { [uri]: [entry] }, { did, now: NOW })
  eq(own.map((i) => F.itemReading(i)), ['1 post'])
  // Their profile's tile, their tracker's head, and its goal on a link's card.
  const tr = { uri, kind: 'number', name: posts.name, record: { ...posts, goal: { type: 'reach', aggregation: 'sum', targetValue: 1, period: 'day' } } }
  const tile = P.trackerTile(tr, [entry], NOW)
  eq([tile.value, tile.unit], ['1', 'post'])
  eq(P.trackerHead(tr, [entry, { ...entry, rkey: 'p2', value: { ...entry.value, date: '2026-10-17' } }], NOW).unit, 'posts', 'two in the week')
  const mean = { ...tr, record: { ...posts, goal: { type: 'reach', aggregation: 'mean', targetValue: 3 } } }
  const days = [1, 1, 1, 2].map((value, i) => ({ rkey: `m${i}`, value: { ...entry.value, value, date: `2026-10-${15 + i}` } }))
  eq([P.trackerTile(mean, days, NOW)].map((t) => `${t.value} ${t.unit}`), ['1 post'], 'an average of 1.25, as it prints')
  eq(P.goalPhrase(tr), '1 post a day')
  // A unit its owner typed is theirs, as on their own screens.
  const { connection: _c, ...typed } = posts
  eq(chip(item(1, typed)), 'Bluesky posts 1 posts')
  eq(chip(item(1, { ...posts, unit: 'km' })), 'Bluesky posts 1 km')
  eq(F.itemReading({ ...item(1), trackerRecord: null }), '1 posts', 'with no record to say what is counted')
})

check('Show older pulling an older entry into a card keeps its id and lead', () => {
  // Page 1 ends inside Mira's evening: only her last two entries are loaded.
  const page1 = F.clusterItems(miraEvening.slice(2))
  const leads = new Set(page1.map((c) => c.lead.uri))
  const both = F.clusterItems(miraEvening, { leads })
  eq(both[0].id, page1[0].id)
  eq(both[0].lead.uri, page1[0].lead.uri)
  eq(both[0].items.length, 4, 'the older entries joined the same card')
  eq(F.clusterItems(miraEvening)[0].lead.uri, miraEvening[0].uri, 'a fresh visit takes the earliest')
})

check('the like a card shows counts every entry on it', () => {
  const [m] = F.clusterItems(miraEvening.map((r, i) => ({ ...r, likeCount: i === 0 ? 3 : i === 3 ? 1 : 0, likedByMe: i === 0 })))
  const mine = [{ value: { subject: miraEvening[0].uri } }]
  eq(F.cardLikes(m, mine), { liked: true, count: 4, likedUris: [miraEvening[0].uri] }, 'a like on the old lead still reads as given')
  eq(F.cardLikes(m, []), { liked: false, count: 3, likedUris: [] }, 'an unlike counts at once')
  const fresh = F.cardLikes(m, [...mine, { value: { subject: miraEvening[3].uri } }])
  eq([fresh.liked, fresh.count, fresh.likedUris.length], [true, 5, 2])
})

check('a figure prints only where the app knows it', () => {
  const rows = miraEvening.map((r, i) => ({ ...r, likeCount: i === 0 ? 3 : i === 3 ? 1 : 0, likedByMe: i === 0, commentCount: i === 0 ? 2 : 0 }))
  const [m] = F.clusterItems(rows)
  const mine = [{ value: { subject: miraEvening[0].uri } }]
  eq(F.cardFigures(m, mine, { known: false }), { liked: true, likedUris: [miraEvening[0].uri], likes: null, replies: null }, 'the AppView has not answered: no figure, the like still pressed')
  eq(F.cardFigures(m, mine), { liked: true, likedUris: [miraEvening[0].uri], likes: 4, replies: 2 }, 'a feed card: every entry, the lead\'s replies')
  eq(F.cardFigures(m, mine, { threadCount: 3 }).replies, 3, 'a closed thread that showed more')
  // The open thread reads the lead afresh: 5 likes now, 4 replies.
  const open = F.cardFigures(m, mine, { thread: { loaded: true, likeCount: 5, replies: 4 } })
  eq([open.likes, open.replies], [6, 4], 'the lead\'s from the thread, the rest from the rows')
  eq(F.cardFigures(m, mine, { thread: { loaded: false, likeCount: 0, replies: 0 } }).likes, 4, 'a thread still loading leaves the card\'s own')
})

check('until the store has read your likes, the AppView\'s word on yours stands', () => {
  const rows = miraEvening.map((r, i) => ({ ...r, likeCount: i === 0 ? 3 : 0, likedByMe: i === 0 }))
  const [m] = F.clusterItems(rows)
  // A failed first load holds no likes: that is not an unlike.
  eq(F.cardLikes(m, [], { known: false }), { liked: true, count: 3, likedUris: [miraEvening[0].uri] }, 'the AppView\'s like is yours, counted once')
  eq(F.cardLikes(m, [], { known: true }), { liked: false, count: 2, likedUris: [] }, 'once the store has read them, none is an unlike')
  eq(F.cardLikes(m, [], { known: false, unliked: new Set([miraEvening[0].uri]) }), { liked: false, count: 2, likedUris: [] }, 'an unlike this session lets go of the AppView\'s like')
  const cold = F.clusterItems(miraEvening.map(({ likeCount, likedByMe, ...r }) => r))[0]
  const open = F.cardFigures(cold, [], { likesKnown: false, thread: { loaded: true, liked: true, likeCount: 3, replies: 1 } })
  eq([open.liked, open.likedUris, open.likes], [true, [cold.lead.uri], 3], 'the open thread presses the like it read')
})

check('the activity page adds up the same likes as the feed card', () => {
  // The feed's card: AppView rows, every entry with its counts.
  const counted = miraEvening.map((r, i) => ({ ...r, likeCount: [2, 1, 0, 3][i], likedByMe: false, commentCount: i === 0 ? 1 : 0 }))
  const [feedCard] = F.clusterItems(counted)
  const feed = F.cardFigures(feedCard, [])
  // The same check-in read cold (from the store, or the lead off its PDS): no counts.
  const [cold] = F.clusterItems(miraEvening.map(({ likeCount, likedByMe, commentCount, ...r }) => r))
  ok(!F.hasCounts(cold.lead))
  const thread = { loaded: true, likeCount: 2, replies: 1 }
  eq(F.cardFigures(cold, [], { needThread: true }).likes, null, 'nothing before the thread lands')
  eq(F.cardFigures(cold, [], { needThread: true, thread, countsReady: false }), { liked: false, likedUris: [], likes: null, replies: 1 }, 'the like waits for the other entries')
  const others = new Map(counted.slice(1).map((r) => [r.uri, { likeCount: r.likeCount, likedByMe: false, commentCount: r.commentCount }]))
  const items = F.withCounts(cold.items, others)
  const page = F.cardFigures({ ...cold, items, lead: items.find((i) => i.uri === cold.lead.uri) }, [], { needThread: true, thread, countsReady: true })
  eq([page.likes, page.replies], [feed.likes, feed.replies], 'the page and the card agree')
  eq(page.likes, 6)
  // Your own tap on Water counts at once on both.
  const tap = [{ value: { subject: miraEvening[1].uri } }]
  eq(F.cardFigures({ ...cold, items, lead: items[0] }, tap, { thread, countsReady: true }).likes, F.cardFigures(feedCard, tap).likes)
})

check('withCounts fills only what came without', () => {
  const a = { uri: 'at://x/e/1', likeCount: 4, likedByMe: true }
  const b = { uri: 'at://x/e/2' }
  const counts = new Map([['at://x/e/1', { likeCount: 9 }], ['at://x/e/2', { likeCount: 2, likedByMe: true, commentCount: 1 }]])
  const out = F.withCounts([a, b], counts)
  eq(out[0], a, 'its own counts stand')
  eq(out[1], { uri: 'at://x/e/2', likeCount: 2, likedByMe: true, commentCount: 1 })
  const same = [a]
  ok(F.withCounts(same, counts) === same, 'nothing to fill: the same array')
  ok(F.withCounts(same, new Map()) === same)
})

check('your own entries are told apart in the menu', () => {
  const own = ownItems()
  const thu = own.filter((i) => i.name === 'Strength' && i.date === '2026-10-15')
  eq(F.entryNames(thu).map((n) => n.short).sort(), ['Strength: Bench', 'Strength: Squat'], 'two rows of one workout by their exercise')
  const run = own.find((i) => i.name === 'Run' && i.date === '2026-10-15')
  const water = own.find((i) => i.name === 'Water' && i.date === '2026-10-15')
  eq(F.entryNames([run, water]), [
    { short: 'Run', long: `Run ${F.itemReading(run)}` },
    { short: 'Water', long: `Water ${F.itemReading(water)}` },
  ])
  const twice = F.entryNames([{ name: 'Stretch', inputMethod: 'toggle', value: 1 }, { name: 'Stretch', inputMethod: 'toggle', value: 1 }])
  eq(twice.map((n) => n.long), ['Stretch (1)', 'Stretch (2)'], 'nothing else to go on: a count')
})

check('the privacy sentence names what is off your profile', () => {
  eq(F.offProfileWords([], 3), undefined)
  eq(F.offProfileWords(['Mood'], 1), 'This check-in is off your profile. Replies are public.')
  eq(F.offProfileWords(['Mood'], 3), 'Mood is off your profile. The rest, and replies, are public.')
  eq(F.offProfileWords(['Mood', 'Weight'], 3), 'Mood and Weight are off your profile. The rest, and replies, are public.')
  eq(F.listWords(['Run', 'Water', 'Stretch']), 'Run, Water and Stretch')
  for (const w of [F.offProfileWords(['Mood'], 2), F.listWords(['a', 'b'])]) ok(!/\u2014/.test(w), 'no em dash')
})

check('another person\'s counter reads against its daily target (D11 "Water 8 of 8")', () => {
  const water = F.decorateAppItem({ ...miraEvening[1], goal: { type: 'reach', targetValue: 8, aggregation: 'latest' } })
  eq(F.itemReading(water), '8 of 8')
  eq(F.decorateAppItem(miraEvening[1]), miraEvening[1], 'nothing to add, the same item')
  const mood = F.decorateAppItem({ ...miraEvening[0], inputMethod: 'rating', value: 3, scale: 0, unit: '', rating: { min: 1, max: 5, labels: ['Low', 'Meh', 'Fine', 'Good', 'Great'] } })
  eq(F.itemReading(mood), 'Fine')
})

check('the same person hours apart is two cards', () => {
  const mines = cards.filter((c) => c.actorDid === mira.did)
  eq(mines.length, 2)
  eq(F.cardWords(mines[1], NOW).meta, 'Stretch · 07:40', 'one tracker names itself')
})

check('a recorded miss is left off the card (no scores on people)', () => {
  const j = cards.find((c) => c.actorDid === jonas.did)
  const w = F.cardWords(j, NOW)
  eq(w.chips.map((c) => c.text), ['Run 12.0 km', 'Sleep 6h 50m', 'Stretch'])
  eq(w.chips[1].color, 'grey', 'no colour is grey')
})

check('a card of only misses shows nothing', () => {
  const only = F.clusterItems([row(jonas, { name: 'Pushups', color: 'kraft', inputMethod: 'toggle', value: 0, at: '2026-10-18T09:00:00' })])
  eq(F.cardWords(only[0], NOW).shown, false)
})

check('across midnight is two cards', () => {
  const late = [
    row(jonas, { name: 'Reading', substrate: 'time', inputMethod: 'clock', value: 600, at: '2026-10-17T23:50:00' }),
    row(jonas, { name: 'Water', inputMethod: 'counter', value: 2, at: '2026-10-18T00:10:00' }),
  ]
  eq(F.clusterItems(late).length, 2)
})

/* ---- a sitting, and what is on it (D-59) ---- */

const at18 = (hm) => `2026-10-18T${hm}:00`
const guitar = (hm, minutes, extra = {}) => row(jonas, { name: 'Guitar', color: 'plum', substrate: 'time', inputMethod: 'clock', value: minutes * 60, at: at18(hm), trackerUri: 'at://j/time/g', ...extra })
const reads = (hm, extra = {}) => row(jonas, { name: 'Reading', color: 'mustard', inputMethod: 'toggle', value: 1, note: 'Light Bringer', at: at18(hm), trackerUri: 'at://j/number/r', ...extra })
const lines = (card) => F.cardWords(card, NOW).notes.map((n) => `On ${n.tracker} ${n.text}`)
const chipsOf = (card) => F.cardWords(card, NOW).chips.map((c) => c.text)

check('a sitting ends after 15 quiet minutes', () => {
  const water = (hm) => row(jonas, { name: 'Water', color: 'slate', inputMethod: 'counter', value: 2, at: at18(hm), trackerUri: `at://j/number/w${hm}` })
  const names = (items) => F.clusterItems(items).map((c) => c.items.map((i) => i.createdAt.slice(11, 16)))
  eq(names([water('10:00'), water('10:15')]), [['10:00', '10:15']], 'at 15 minutes it is the same one')
  eq(names([water('10:00'), water('10:16')]), [['10:16'], ['10:00']], 'past it, a card of its own')
  eq(names([water('10:00'), water('10:12'), water('10:24'), water('10:36')]), [['10:00', '10:12', '10:24', '10:36']], 'each from the one before, however long it goes on')
  // Something newer never takes an older card apart.
  const two = [water('10:00'), water('10:14')]
  const before = F.clusterItems(two)
  const after = F.clusterItems([...two, water('10:40')])
  eq(after.length, 2)
  eq([after[1].id, after[1].items.length], [before[0].id, 2])
  // A card's own entries, handed to its page: one card, whenever they were logged.
  eq(F.clusterItems([water('10:00'), water('13:00'), { ...water('10:00'), createdAt: '2026-10-19T00:05:00' }], { gapMin: Infinity }).length, 1)
})

check('a tracker logged more than once in a sitting: a line for each, with its time', () => {
  const [two] = F.clusterItems([guitar('18:00', 20, { note: 'Scales' }), guitar('18:12', 25)])
  eq(chipsOf(two), ['Guitar 45m'], 'one chip, and sessions add up')
  eq(lines(two), ['On Guitar 18:00 · 20m · Scales', 'On Guitar 18:12 · 25m'], 'one with nothing written on it too')
  // Beside something logged once, which keeps the line it had, in the order they came.
  const walk = row(jonas, { name: 'Walk', color: 'moss', inputMethod: 'toggle', value: 1, note: 'Round the park', at: at18('18:05') })
  const [both] = F.clusterItems([guitar('18:00', 20), guitar('18:12', 25), walk])
  eq(chipsOf(both), ['Guitar 45m', 'Walk'])
  eq(lines(both), ['On Guitar 18:00 · 20m', 'On Walk Round the park', 'On Guitar 18:12 · 25m'])
  eq(lines(F.clusterItems([guitar('18:00', 20)])[0]), [], 'logged once with no note: the chip alone')
  // Nothing to add up: the chip is the name, and each line its own reading.
  const bed = (hm, choice, note = '') => row(jonas, { name: 'Garden', color: 'moss', substrate: 'list', value: 1, choice, note, at: at18(hm), trackerUri: 'at://j/list/b' })
  const [garden] = F.clusterItems([bed('09:00', 'Weeded'), bed('09:10', 'Watered', 'Beans')])
  eq(chipsOf(garden), ['Garden'])
  eq(lines(garden), ['On Garden 09:00 · Weeded', 'On Garden 09:10 · Watered · Beans'])
  eq(chipsOf(F.clusterItems([bed('09:00', 'Weeded')])[0]), ['Garden Weeded'])
  // Rows answered together: the same minute on every line would say nothing.
  const schema = [{ key: 'exercise', label: 'Exercise', type: 'text' }, { key: 'sets', label: 'Sets', type: 'number' }]
  const lift = (sec, exercise) => row(jonas, { name: 'Strength', color: 'plum', substrate: 'dataset', fieldSchema: schema, fields: [{ key: 'exercise', text: exercise }, { key: 'sets', value: 5 }], at: `2026-10-18T19:00:${sec}`, trackerUri: 'at://j/dataset/s' })
  eq(lines(F.clusterItems([lift('01', 'Squat'), lift('02', 'Bench')])[0]), ['On Strength Squat · 5', 'On Strength Bench · 5'])
  eq(lines(F.clusterItems([lift('01', 'Squat'), { ...lift('02', 'Bench'), createdAt: at18('19:08') }])[0]), ['On Strength 19:00 · Squat · 5', 'On Strength 19:08 · Bench · 5'])
})

check('a yes or no said twice shows once, at its first time', () => {
  // The case it came from: ticked here, then again by another app 18 minutes later.
  const first = reads('13:43')
  const [card, ...more] = F.clusterItems([reads('14:01'), first])
  eq(more.length, 0)
  eq(card.items.map((i) => i.uri), [first.uri])
  eq(F.cardWords(card, NOW), { meta: 'Reading · 13:43', chips: [{ id: first.id, text: 'Reading', color: 'mustard' }], notes: [{ id: `${first.id}-note`, tracker: 'Reading', color: 'mustard', text: 'Light Bringer' }], shown: true })
  // Anything that says more stands: other words, another day, another tracker, another person.
  eq(lines(F.clusterItems([first, reads('13:50', { note: 'Dark Age' })])[0]), ['On Reading 13:43 · Light Bringer', 'On Reading 13:50 · Dark Age'])
  eq(F.clusterItems([first, { ...reads('00:10'), date: '2026-10-17' }]).length, 2)
  eq(F.clusterItems([first, reads('13:44', { trackerUri: 'at://j/number/other' })])[0].items.length, 2)
  eq(F.clusterItems([first, { ...reads('13:44'), actorDid: mira.did }]).length, 2)
  // Only a yes: a miss is not a tick said again, and a count or a session may be two.
  eq(F.cardWords(F.clusterItems([reads('13:40', { value: 0 }), first])[0], NOW).meta, 'Reading · 13:43')
  eq(F.clusterItems([guitar('18:00', 20), guitar('18:10', 20)])[0].items.length, 2)
  const glass = (hm) => reads(hm, { name: 'Water', inputMethod: 'counter', note: '' })
  eq(F.clusterItems([glass('13:40'), glass('13:42')])[0].items.length, 2)
})

check('of a yes said twice, the one a check-in asked for stands, then the one already shown', () => {
  const script = reads('07:00')
  const answer = reads('07:40')
  const morning = { key: 'morning-2026-10-18-1', name: 'Morning check-in', at: at18('07:42') }
  const occ = (i) => (i.uri === answer.uri ? morning : null)
  const [card, ...more] = F.clusterItems([script, answer], { occurrenceOf: occ })
  eq(more.length, 0)
  eq([F.cardWords(card, NOW).meta, card.lead.uri], ['Morning check-in · 07:42', answer.uri])
  // Show older brings the first one under a card already up: it stays as it was.
  const up = F.clusterItems([answer])[0]
  const still = F.clusterItems([answer, script], { leads: new Set([up.lead.uri]) })
  eq([still.length, still[0].id, still[0].at], [1, up.id, up.at])
})

/* ---- the gate ---- */

check('the gate: everyone, your own, followers, following, nobody, a space', () => {
  const mk = (engagement, actor = mira) => F.clusterItems([row(actor, { name: 'Run', value: 10, engagement, at: '2026-10-18T10:00:00' })])[0]
  eq(F.cardGate(mk(null), { viewerDid: PREVIEW_DID }).allowed, true)
  eq(F.cardGate(mk('nobody'), { viewerDid: PREVIEW_DID }).allowed, false)
  eq(F.cardGate(mk('nobody'), { viewerDid: PREVIEW_DID }).reason, 'Responses are turned off here.')
  eq(F.cardGate(mk('followers'), { viewerDid: PREVIEW_DID, follows: () => true }).allowed, true)
  eq(F.cardGate(mk('followers'), { viewerDid: PREVIEW_DID, follows: () => false }).allowed, false)
  const following = F.cardGate(mk('following'), { viewerDid: PREVIEW_DID, edge: null })
  eq([following.allowed, following.needsEdge], [false, true], 'an unknown edge denies')
  eq(F.cardGate(mk('following'), { viewerDid: PREVIEW_DID, edge: true }).allowed, true)
  eq(F.cardGate(mk('mutuals'), { viewerDid: PREVIEW_DID, edge: true, follows: () => true }).allowed, true)
  const me = { did: PREVIEW_DID, handle: 'a', displayName: 'Alex' }
  eq(F.cardGate(mk('nobody', me), { viewerDid: PREVIEW_DID }).allowed, true, 'your own is always open to you')
  const space = { ...mk(null), lead: { ...mk(null).lead, uri: `at:space/${mira.did}/app.ethogram.group/3abc/${mira.did}/${TRACKER_COLLECTIONS.entry}/3x` } }
  eq(F.cardGate(space, { viewerDid: PREVIEW_DID }).allowed, false)
})

check('the gate before the store has read your follows: it says why it waits, never that you don\'t follow them', () => {
  const mk = (engagement) => F.clusterItems([row(mira, { name: 'Run', value: 10, engagement, at: '2026-10-18T10:00:00' })])[0]
  const failed = F.cardGate(mk('followers'), { viewerDid: PREVIEW_DID, own: 'failed' })
  eq([failed.allowed, failed.reason], [false, 'Likes and replies wait for who you follow, which couldn’t be loaded.'])
  eq(F.cardGate(mk('followers'), { viewerDid: PREVIEW_DID, own: 'offline' }).reason, 'Likes and replies wait for who you follow, which loads when you’re back online.')
  eq(F.cardGate(mk('followers'), { viewerDid: PREVIEW_DID, own: 'wait' }), { allowed: false, reason: '', needsEdge: false }, 'loading: no words yet')
  eq(F.cardGate(mk('followers'), { viewerDid: PREVIEW_DID, own: 'failed', follows: () => true }).allowed, true, 'a follow the store holds is yours')
  eq(F.cardGate(mk('mutuals'), { viewerDid: PREVIEW_DID, own: 'failed', edge: false }).reason, 'Only mutuals can respond here.', 'they don\'t follow you: that settles it')
  eq(F.cardGate(mk('following'), { viewerDid: PREVIEW_DID, own: 'failed', edge: false }).reason, 'Only people the owner follows can respond here.', 'your follow plays no part')
})

check('the gate with no viewer (signed out, a public page: P6.19): refused, with no sentence, for every mode and a space', () => {
  const mk = (engagement) => F.clusterItems([row(mira, { name: 'Run', value: 10, engagement, at: '2026-10-18T10:00:00' })])[0]
  const none = { allowed: false, reason: '', needsEdge: false }
  for (const mode of [null, 'everyone', 'followers', 'following', 'mutuals', 'nobody']) {
    eq(F.cardGate(mk(mode), { viewerDid: null }), none, `mode ${mode}`)
    eq(F.cardGate(mk(mode), { viewerDid: null, follows: () => true, edge: true }), none, `mode ${mode}, with every edge`)
  }
  eq(F.cardGate(mk(null)), none, 'no options at all')
  const space = { ...mk(null), lead: { ...mk(null).lead, uri: `at:space/${mira.did}/app.ethogram.group/3abc/${mira.did}/${TRACKER_COLLECTIONS.entry}/3x` } }
  eq(F.cardGate(space, { viewerDid: null }), none, 'a lead in a space: no sentence either')
})

/* ---- merging your own ---- */

check('merge: your store words, the AppView counts, no duplicates', () => {
  const mine = own.slice(0, 3)
  const app = [{ ...mine[0], actorName: 'Alex (AppView)', likeCount: 3, commentCount: 1, engagement: null }, miraEvening[0]]
  const merged = F.mergeOwnItems(app, mine)
  eq(merged.length, 4)
  const m0 = merged.find((i) => i.uri === mine[0].uri)
  eq([m0.likeCount, m0.commentCount, m0.actorName], [3, 1, 'Alex Rivera'])
  eq(merged.filter((i) => i.uri === mine[0].uri).length, 1)
})

/* ---- the profile ---- */

check('tabs: default, the D15 three, the lists, legacy names, unknown', () => {
  eq(P.profileTab(undefined), 'trackers')
  eq(P.profileTab('check-ins'), 'check-ins')
  eq(P.profileTab('badges'), 'badges')
  eq(P.profileTab('followers'), 'followers')
  eq(P.profileTab('following'), 'following')
  eq(P.profileTab('activity'), 'check-ins')
  eq(P.profileTab('people'), 'followers')
  eq(P.profileTab('nonsense'), null)
  eq(P.PROFILE_TABS.map((t) => t.label), ['Trackers', 'Check-ins', 'Badges'])
  eq([P.isPeopleTab('followers'), P.isPeopleTab('badges')], [true, false])
})

check('count words: a figure when known, a plain word when dark', () => {
  eq(P.countWords(212, true, 'followers'), { figure: '212', noun: 'followers' })
  eq(P.countWords(1, true, 'followers'), { figure: '1', noun: 'follower' })
  eq(P.countWords(180, true, 'following'), { figure: '180', noun: 'following' })
  eq(P.countWords(0, false, 'followers'), { figure: '', noun: 'Followers' })
})

check('level chip (D15 "Level 14 · Dedicated") and streak words', () => {
  ok(/^Level \d+ · \w+/.test(P.levelChip({ xp: 9000 })))
  eq(P.levelChip({ xp: 0 }), '')
  eq(P.levelChip(null), '')
  eq(P.streakWords({ length: 23, unit: 'day' }), '23-day streak')
  eq(P.streakWords({ length: 6, unit: 'week' }), '6-week streak')
  eq(P.streakWords(null), '')
})

check('the streak shows only when its owner chose to (D-10, D-16)', () => {
  const config = S.checkins.value
  eq(P.bestStreak(false, config, S.checkinRecords, NOW), null)
  eq(P.bestStreak(undefined, config, S.checkinRecords, NOW), null)
  const st = P.bestStreak(true, config, S.checkinRecords, NOW)
  ok(st && st.length >= 23, `the evening's 23 days (got ${st?.length})`)
  eq(st.unit, 'day')
})

const rowOf = (t) => ({ uri: t.uri, did: PREVIEW_DID, handle: 'alexrivera.bsky.social', kind: t.substrate, name: t.value.name, record: t.value })

check('tiles: a weekly sum, a time total, a list quote, a yes/no, a project', () => {
  const run = P.trackerTile(rowOf(byName('Run')), S.entriesByTracker[byName('Run').uri], NOW)
  eq([run.title, run.value, run.unit, run.note, run.color], ['Run', '14.1', 'km', 'this week', 'brick'])
  const reading = P.trackerTile(rowOf(byName('Reading')), S.entriesByTracker[byName('Reading').uri], NOW)
  eq([reading.value, reading.note], ['4h 31m', 'this week'])
  const garden = P.trackerTile(rowOf(byName('Garden log')), S.entriesByTracker[byName('Garden log').uri], NOW)
  ok(garden.quote && /Garlic in/.test(garden.quote.text))
  const stretch = P.trackerTile(rowOf(byName('Stretch')), S.entriesByTracker[byName('Stretch').uri], NOW)
  eq([stretch.value, stretch.unit], ['5', 'days'])
  const reno = P.trackerTile(rowOf(byName('Kitchen reno')), [], NOW)
  eq([reno.value, reno.unit], ['5', 'of 9 steps'])
  const weight = P.trackerTile(rowOf(byName('Weight')), S.entriesByTracker[byName('Weight').uri], NOW)
  eq([weight.value, weight.unit, weight.note, weight.color], ['71.4', 'kg', 'today', 'grey'])
  const water = P.trackerTile(rowOf(byName('Water')), S.entriesByTracker[byName('Water').uri].filter((e) => e.value.date < '2026-10-18'), NOW)
  eq([water.value, water.note], ['8', 'last logged'])
})

check('a list quotes its latest note in either order (store oldest first, AppView newest first)', () => {
  const garden = S.entriesByTracker[byName('Garden log').uri]
  const oldestFirst = P.trackerTile(rowOf(byName('Garden log')), garden, NOW)
  const newestFirst = P.trackerTile(rowOf(byName('Garden log')), [...garden].reverse(), NOW)
  ok(/Garlic in/.test(oldestFirst.quote.text))
  eq(newestFirst.quote, oldestFirst.quote)
  const sameDay = [
    { rkey: 'a', value: { date: '2026-10-18', createdAt: '2026-10-18T09:00:00', note: 'Morning' } },
    { rkey: 'b', value: { date: '2026-10-18', createdAt: '2026-10-18T18:00:00', note: 'Evening' } },
  ]
  eq(P.latestEntry(sameDay).rkey, 'b')
  eq(P.latestEntry([...sameDay].reverse()).rkey, 'b')
})

check('a week that may not reach Monday says "lately", never "this week"', () => {
  const run = P.trackerTile(rowOf(byName('Run')), S.entriesByTracker[byName('Run').uri], NOW, { partial: true })
  eq([run.value, run.note], ['14.1', 'lately'])
  const stretch = P.trackerTile(rowOf(byName('Stretch')), S.entriesByTracker[byName('Stretch').uri], NOW, { partial: true })
  eq(stretch.note, 'lately')
})

check("someone else's tracker's page leads with what its tile says, or with nothing", () => {
  const head = (name, entries, opts) => P.trackerHead(rowOf(byName(name)), entries ?? S.entriesByTracker[byName(name).uri], NOW, opts)
  // The tile's note as the figure's heading, its value and unit unchanged.
  eq(head('Run'), { label: 'This week', value: '14.1', unit: 'km', quote: null })
  eq(head('Run', undefined, { partial: true }).label, 'Lately')
  eq([head('Weight').label, head('Weight').value, head('Weight').unit], ['Today', '71.4', 'kg'])
  eq([head('Reading').label, head('Reading').value], ['This week', '4h 31m'])
  // A project needs no entries, and its unit says what the figure is.
  eq(head('Kitchen reno', []), { label: '', value: '5', unit: 'of 9 steps', quote: null })
  // A notes tracker quotes its latest note and has no figure.
  const garden = head('Garden log')
  ok(garden.value === null && /Garlic in/.test(garden.quote.text) && garden.quote.date)
  // Nothing public to read (off their profile, a space, an AppView that is
  // dark): no head at all, never the description standing in for a figure.
  eq(head('Run', []), null)
  eq(head('Garden log', []), null)
})

check('Discover: what kind of tracker it is, in plain words, and its kind filter', () => {
  const kind = (name) => P.discoverTile(rowOf(byName(name))).note
  eq(kind('Run'), 'An amount')
  eq(kind('Water'), 'A count')
  eq(kind('Meditate'), 'Yes or no')
  eq(kind('Mood'), 'A rating')
  eq(kind('Reading'), 'Time spent')
  eq(kind('Garden log'), 'Notes')
  eq(kind('Kitchen reno'), 'A project')
  eq(kind('Strength'), 'A form')
  // Only the kind: no goal, no description, no figure and no note quoted,
  // whatever the record holds. It wears what a profile's tile wears.
  for (const t of S.trackers) {
    const tile = P.discoverTile(rowOf(t))
    eq(tile.note, P.kindWords(rowOf(t)), t.value.name)
    eq([tile.value, tile.unit, tile.quote], [null, '', null], t.value.name)
    const worn = P.trackerTile(rowOf(t), [], NOW)
    eq([tile.uri, tile.color, tile.emoji, tile.title], [worn.uri, worn.color, worn.emoji, worn.title], t.value.name)
  }
  const said = { ...rowOf(byName('Run')), description: 'Easy miles, most days' }
  said.record = { ...said.record, description: 'Easy miles, most days' }
  eq(P.trackerTile(said, [], NOW).note, 'Easy miles, most days', 'a profile’s tile with nothing to read says it')
  eq(P.discoverTile(said).note, 'An amount', 'Discover’s never does')
  ok(!JSON.stringify(P.discoverTile(rowOf(byName('Kitchen reno')))).includes('steps'), 'nor a project’s steps')
  eq(P.matchesKind(rowOf(byName('Water')), 'counter'), true)
  eq(P.matchesKind(rowOf(byName('Water')), 'value'), false)
  eq(P.matchesKind(rowOf(byName('Run')), 'value'), true)
  eq(P.matchesKind(rowOf(byName('Reading')), 'time'), true)
  eq(P.matchesKind(rowOf(byName('Reading')), 'all'), true)
  for (const k of P.DISCOVER_KINDS) ok(!/number|dataset|substrate|toggle|counter/i.test(k.label), `${k.label} is plain words`)
})

check('Discover: a tile’s sheet says what a copy would take, from the public record alone', () => {
  const row = (kind, record, extra = {}) => ({ uri: `at://did:plc:mira/app.ethogram.${kind}/3k`, did: 'did:plc:mira', handle: 'mira.test', kind, name: record.name, record, ...extra })
  const sheet = (r) => P.discoverDetails(r, { now: NOW })
  const rows = (r) => sheet(r).rows.map((x) => [x.key, x.label, x.value, !!x.wide])
  const weekly = { type: 'reach', targetValue: 200, aggregation: 'sum', cadence: { frequency: 'weekly' } }
  // An amount: its kind as the tile says it, its goal as its page says it, its description trimmed.
  const run = row('number', { name: 'Run', description: '  Easy miles, most days ', inputMethod: 'value', unit: 'km', scale: 1, goal: weekly })
  eq(rows(run), [['kind', 'Kind', 'An amount', false], ['goal', 'Goal', '20 km a week', false]])
  eq(sheet(run).description, 'Easy miles, most days')
  eq([sheet(run).title, sheet(run).emoji, sheet(run).color], [P.discoverTile(run).title, P.discoverTile(run).emoji, P.discoverTile(run).color])
  eq(rows(row('number', { name: 'Meditate', inputMethod: 'toggle', goal: { type: 'streak', cadence: { frequency: 'daily' } } }))[1], ['goal', 'Goal', 'Every day', false])
  eq(rows(row('number', { name: 'Mood', inputMethod: 'rating' })), [['kind', 'Kind', 'A rating', false], ['goal', 'Goal', 'No goal', false]])
  // A form's columns by name: a label as written and trimmed, else its key;
  // one with neither, and what is no column, left out. A private column is
  // named: its name is in the public record and comes with the copy.
  const fields = [
    { key: 'route', label: 'Route', type: 'text' },
    { key: 'grade', label: ' Grade ', type: 'choice' },
    { key: 'attempts', type: 'number' },
    { key: 'sent', label: '', type: 'toggle' },
    { label: '', key: '' },
    'x',
    { key: 'weight', label: 'Weight', type: 'number', visibility: 'private' },
  ]
  const form = row('dataset', { name: 'Climbing', description: 'Routes at the wall.', fields })
  eq(rows(form), [['kind', 'Kind', 'A form', false], ['goal', 'Goal', 'No goal', false], ['columns', 'Columns', 'Route, Grade, attempts, sent, Weight', true]])
  const workout = row('dataset', { name: 'Running', entryMode: 'workout', sport: 'run', fields: [{ key: 'distance', label: 'Distance', type: 'number' }, { key: 'moving', label: 'Moving time', type: 'duration' }] })
  eq(rows(workout), [['kind', 'Kind', 'A workout', false], ['goal', 'Goal', 'No goal', false], ['columns', 'Columns', 'Distance, Moving time', true]])
  // What a clock's time is filed under, and what a notes tracker picks from.
  const clock = row('time', { name: 'Reading', inputMethod: 'clock', categories: ['Fiction', ' ', 'Non-fiction'], goal: { type: 'reach', targetValue: 1800, aggregation: 'sum', cadence: { frequency: 'daily' } } })
  eq(rows(clock), [['kind', 'Kind', 'Time spent', false], ['goal', 'Goal', '30m a day', false], ['categories', 'Categories', 'Fiction, Non-fiction', true]])
  eq(rows(row('list', { name: 'Weather', inputMethod: 'choice', vocabulary: ['Sun', 'Rain'] }))[2], ['choices', 'Choices', 'Sun, Rain', true])
  // Plain notes have nothing to list; the AppView's description stands in for a record without one.
  const notes = row('list', { name: 'Garden log', inputMethod: 'note' }, { description: 'Two beds and a lot of hope.' })
  eq(rows(notes), [['kind', 'Kind', 'Notes', false], ['goal', 'Goal', 'No goal', false]])
  eq(sheet(notes).description, 'Two beds and a lot of hope.')
  // A project has steps, not a goal: how many, and no row with none.
  const steps = [{ id: 'a', title: 'Strip' }, { id: 'b', title: 'Tile' }, { id: 'c', title: 'Paint' }]
  eq(rows(row('project', { name: 'Kitchen reno', milestones: steps })), [['kind', 'Kind', 'A project', false], ['steps', 'Steps', '3', false]])
  eq(rows(row('project', { name: 'Shed' })), [['kind', 'Kind', 'A project', false]])
  eq(rows(row('game', { name: 'Darts', roundFields: [{ key: 'points', label: 'Points', type: 'number' }] })), [['kind', 'Kind', 'A game', false], ['goal', 'Goal', 'No goal', false]])
  // Every fixture tracker's sheet starts with the kind its tile says, and says nothing of entries.
  for (const t of S.trackers) {
    const d = sheet(rowOf(t))
    eq([d.rows[0].key, d.rows[0].value], ['kind', P.discoverTile(rowOf(t)).note], t.value.name)
    eq([d.value, d.unit, d.quote], [null, '', null], t.value.name)
  }
})

check('a tile with nothing public this week shows its description', () => {
  const t = { uri: 'at://x/number/y', kind: 'number', name: 'Steps', record: { name: 'Steps', description: 'Ten thousand a day.', inputMethod: 'counter', color: 'moss' } }
  const tile = P.trackerTile(t, [], NOW)
  eq([tile.value, tile.note, tile.color], [null, 'Ten thousand a day.', 'moss'])
  eq(P.tileLabel({ title: 'Run', value: '32.1', unit: 'km', note: 'this week' }), 'Run, 32.1 km this week')
})

check('a tile wears the emoji its tracker wears everywhere (D-37): its own, else its stand-in', () => {
  const row = (record, extra = {}) => ({ uri: 'at://x/number/y', kind: 'number', name: record.name, record, ...extra })
  // Its own, as picked (a skin tone and a ZWJ sequence kept whole).
  eq(P.trackerTile(row({ name: 'Steps', icon: '🥾', inputMethod: 'counter' }), [], NOW).emoji, '🥾')
  eq(P.trackerTile(row({ name: 'Morning', icon: '🏃🏽‍♀️', inputMethod: 'value' }), [], NOW).emoji, '🏃🏽‍♀️')
  // None of its own: a word in its name, else how it is logged, else what it is.
  eq(P.trackerTile(row({ name: 'Evening jog', inputMethod: 'value' }), [], NOW).emoji, '🏃')
  eq(P.trackerTile(row({ name: 'Pages', inputMethod: 'counter' }), [], NOW).emoji, '🔢')
  eq(P.trackerTile({ uri: 'at://x/list/y', kind: 'list', name: 'Ideas', record: { name: 'Ideas' } }, [], NOW).emoji, '📝')
  // The discovery row's name stands in for a record without one.
  eq(P.trackerTile({ uri: 'at://x/number/y', kind: 'number', name: 'Sleep', record: {} }, [], NOW).emoji, '😴')
  // The same answer the owner's own screens give (utils/trackerGlyph.js#emojiFor).
  for (const t of S.trackers) eq(P.trackerTile(rowOf(t), [], NOW).emoji, emojiFor(t), t.value.name)
})

/* ---- groups and challenges ---- */

check('challenges: running ones first, ending soonest, words per card', () => {
  const list = G.challengeEntries({ challenges: S.challenges, participations: S.participations, now: NOW })
  eq(list.map((e) => e.name).sort(), ['Autumn kilometres', 'Read every day'])
  ok(list.every((e) => e.joined && e.lifecycle === 'active'))
  eq(list[0].when, '13 days left')
  eq(list[0].kind, 'Challenge')
})

check('upcoming and ended challenges, and the featured one', () => {
  const mk = (name, start, end, extra = {}) => ({ uri: `at://x/${TRACKER_COLLECTIONS.challenge}/${name}`, value: { name, startDate: start, endDate: end, visibility: 'public', ...extra } })
  const list = G.challengeEntries({
    challenges: [mk('Old', '2026-08-01', '2026-08-31'), mk('Just ended', '2026-10-01', '2026-10-15'), mk('November', '2026-11-01', '2026-11-30'), mk('Soon', '2026-10-25', '2026-11-25')],
    participations: [],
    now: NOW,
  })
  eq(list.map((e) => e.name), ['Soon', 'November', 'Just ended'], 'a long-ended one drops off')
  eq(G.featuredChallenge(list).name, 'Soon')
  eq(G.featuredKicker(G.featuredChallenge(list), 'en-GB'), 'Public challenge · starts Sunday 25 October')
})

check('the strip counts a challenge’s days as Groups does, all day', () => {
  // As stored: noon UTC on each of its days (groups.js#dayIso).
  const c = { uri: `at://x/${TRACKER_COLLECTIONS.challenge}/edge`, value: { name: 'Edge', startDate: dayIso('2026-10-10'), endDate: dayIso('2026-10-20') } }
  const at = (day, h) => {
    const [y, m, d] = day.split('-').map(Number)
    const now = new Date(y, m - 1, d, h, 30)
    const [e] = G.challengeEntries({ challenges: [c], now })
    eq([e.lifecycle, e.when], [phaseOf(c.value, now), whenWords(c.value, now)], `${day} at ${h}`)
    return e.when
  }
  const allDay = (day) => [...new Set(Array.from({ length: 24 }, (_, h) => at(day, h)))]
  eq(allDay('2026-10-08'), ['Starts in 2 days'])
  eq(allDay('2026-10-09'), ['Starts tomorrow'])
  eq(allDay('2026-10-10'), ['10 days left'])
  eq(allDay('2026-10-20'), ['Ends today'])
  eq(allDay('2026-10-21'), ['Ended'])
})

check('figures: a rank, your own reading, a streak, nothing yet', () => {
  eq(G.challengeFigure({}, null, { at: 3, of: 6 }), { big: '3rd', small: 'of 6' })
  eq(G.challengeFigure({ challenge: { value: { substrate: 'number' } } }, { type: 'reach', current: 47.6, unit: 'km' }), { big: '47.6', small: 'km' })
  eq(G.challengeFigure({ challenge: { value: { substrate: 'number' } } }, { type: 'reach', current: 268, target: 400, unit: 'km' }), { big: '268', small: 'of 400 km' })
  eq(G.challengeFigure({ challenge: { value: { substrate: 'time', goal: { cadence: { frequency: 'daily' } } } } }, { type: 'streak', current: 2 }), { big: '2', small: 'days in a row', compact: 'in a row' })
  eq(G.challengeFigure({ challenge: { value: { substrate: 'time' } } }, { type: 'reach', current: 3960, unit: '' }), { big: '1h 06m', small: '' })
  eq(G.challengeFigure({}, null), null)
  eq(G.challengeFigure({}, { indeterminate: true, current: 2 }), null)
  eq(G.figureText({ big: '3rd', small: 'of 6' }), '3rd of 6')
})

check('ordinals, members, your rank', () => {
  eq([1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 101].map(G.ordinal), ['1st', '2nd', '3rd', '4th', '11th', '12th', '13th', '21st', '22nd', '23rd', '101st'])
  eq([G.membersText(5), G.membersText(1), G.membersText(null)], ['5 members', '1 member', ''])
  eq(G.rankOf([{ you: false }, { you: false }, { you: true }, {}]), { at: 3, of: 4 })
  eq(G.rankOf([{}, {}]), null)
})


// ---------------------------------------------------------------- others' check-ins

check('occurrence reads: the cursor starts the day after the newest card, one id at a time', () => {
  eq(O.dayAfter('2026-10-18'), '2026-10-19')
  eq(O.dayAfter('2026-10-31'), '2026-11-01')
  eq(O.dayAfter('2026-12-31'), '2027-01-01')
  eq(O.dayAfter('nope'), '')
  eq(O.occurrenceCursor('morning', '2026-10-18'), 'morning-2026-10-19')
  // The cursor sorts above that day's own occurrences; listing down from it
  // reaches every earlier day of that id before any other id's (pageFor
  // drops those).
  ok('morning-2026-10-19' > 'morning-2026-10-18-1')
  ok('morning-2026-10-01-1' > 'evening-2026-10-18-1')
  eq(O.isOccurrenceOf('morning-2026-10-18-1', 'morning'), true)
  eq(O.isOccurrenceOf('mood-sample-2026-10-18-1', 'mood'), false, 'another id that starts the same')
  eq(O.isOccurrenceOf('evening-2026-10-18-1', 'morning'), false)
  eq(O.checkinIds({ value: { checkins: [{ id: 'morning' }, { id: 'Bad id' }, { id: 'morning' }, { id: 'evening' }] } }), ['morning', 'evening'])
  const page = [
    { uri: 'at://x/app.ethogram.checkin/morning-2026-10-18-1' },
    { uri: 'at://x/app.ethogram.checkin/morning-2026-10-17-1' },
    { uri: 'at://x/app.ethogram.checkin/evening-2026-10-18-1' },
  ]
  eq(O.pageFor('morning', page).length, 2)
})

check('who needs reading: everyone but you, up to their newest day', () => {
  const items = [
    { actorDid: 'did:a', date: '2026-10-17' },
    { actorDid: 'did:a', date: '2026-10-18' },
    { actorDid: 'did:me', date: '2026-10-18' },
    { actorDid: 'did:b', createdAt: '2026-10-16T07:40:00' },
    { actorDid: '', date: '2026-10-18' },
  ]
  const m = O.authorsToRead(items, { viewerDid: 'did:me' })
  eq([...m.entries()], [['did:a', '2026-10-18'], ['did:b', '2026-10-16']])
})

check('someone else\'s card names their check-in (D11 "Morning check-in · 07:40")', () => {
  const config = { uri: `at://${jonas.did}/app.ethogram.checkins/self`, value: { checkins: [{ id: 'morning', name: 'Morning', trackers: [] }] } }
  const run = `at://${jonas.did}/app.ethogram.number/run`
  const stretch = `at://${jonas.did}/app.ethogram.number/stretch`
  const occ = {
    uri: `at://${jonas.did}/app.ethogram.checkin/morning-2026-10-18-1`,
    value: { checkin: 'morning', date: '2026-10-18', n: 1, answered: [run, stretch], startedAt: new Date('2026-10-18T07:29:00').toISOString(), finishedAt: new Date('2026-10-18T07:40:00').toISOString() },
  }
  const idx = F.occurrenceIndex([occ], config)
  const items = [
    row(jonas, { name: 'Run', color: 'brick', value: 120, unit: 'km', scale: 1, at: '2026-10-18T07:30:00', trackerUri: run }),
    row(jonas, { name: 'Stretch', color: 'moss', inputMethod: 'toggle', value: 1, at: '2026-10-18T07:40:00', trackerUri: stretch }),
  ]
  const cards = F.clusterItems(items, { occurrenceOf: idx })
  eq(cards.length, 1)
  eq(F.cardWords(cards[0], NOW).meta, 'Morning check-in · 07:40')
})

// ---------------------------------------------------------------- DD5: on Bluesky

check('"You follow them on Bluesky": app users you don\'t follow here, the most tracked first', () => {
  eq(B.midSentence('Sleep'), 'sleep')
  eq(B.midSentence('Guitar practice'), 'guitar practice')
  eq(B.midSentence('BJJ rolls'), 'BJJ rolls')
  eq(B.midSentence('MyFitnessPal steps'), 'MyFitnessPal steps')
  eq(B.tracksLine([{ name: 'Climbing' }, { name: 'Sleep' }, { name: '8 glasses, 30 days' }]), 'Tracks climbing, sleep')
  eq(B.tracksLine([{ name: 'Sleep' }, { name: 'sleep' }]), 'Tracks sleep', 'a name once')
  eq(B.tracksLine([]), '')
  const follows = [
    { did: 'did:ben', handle: 'ben.bsky.social', displayName: 'Ben Ortiz' },
    { did: 'did:priya', handle: 'priya.bsky.social', displayName: 'Priya Nair' },
    { did: 'did:mira', handle: 'mira.bsky.social', displayName: 'Mira Okafor' },
    { did: 'did:nobody', handle: 'nobody.bsky.social' },
    { did: 'did:blocked', handle: 'blocked.bsky.social' },
    { did: 'did:me' },
  ]
  const trackersByDid = new Map([
    ['did:ben', [{ name: 'Guitar practice' }]],
    ['did:priya', [{ name: 'Climbing' }, { name: 'Sleep' }, { name: '8 glasses, 30 days' }]],
    ['did:mira', [{ name: 'Run' }]],
    ['did:blocked', [{ name: 'Cold plunges' }]],
    ['did:me', [{ name: 'Run' }]],
  ])
  const list = B.blueskySuggestions({ follows, trackersByDid, viewerDid: 'did:me', following: new Set(['did:mira']), blocked: new Set(['did:blocked']) })
  eq(list.map((p) => [p.displayName, p.line]), [
    ['Priya Nair', 'Tracks climbing, sleep'],
    ['Ben Ortiz', 'Tracks guitar practice'],
  ])
  eq(B.blueskySuggestions({ follows, trackersByDid: new Map(), viewerDid: 'did:me' }), [], 'nobody shown to use the app: no card')
})

check('Friends and Bluesky (D-56): who is here and who is left to follow, never a guess', () => {
  const read = { follows: ['did:a', 'did:b', 'did:c', 'did:a', 'did:me', 'did:blocked', 'did:gone'], blocks: [], here: ['did:a', 'did:b', 'did:blocked', 'did:me'] }
  const ask = (over = {}) => B.blueskyHere({ read, settings: { follows: false }, following: new Set(['did:b']), blocked: new Set(['did:blocked']), viewerDid: 'did:me', ...over })
  // Five followed there (once each, never you), two of them here and not
  // blocked, one of those not followed here yet.
  eq(ask(), { total: 5, here: 2, dids: ['did:a'], on: false })
  eq(ask({ settings: { follows: true } }).on, true, 'your Bluesky follows count here')
  eq(ask({ following: new Set() }).dids, ['did:a', 'did:b'], 'in your follow order')
  eq(ask({ read: { follows: ['did:x', 'did:y'], here: [] } }), { total: 2, here: 0, dids: [], on: false }, 'nobody here: said, with how many')
  // Nothing can be said: the lists unread, who is here unknown, nobody followed.
  eq([ask({ read: null }), ask({ read: { follows: ['did:a'], here: null } }), ask({ read: { follows: [], here: [] } }), ask({ read: { follows: ['did:me'], here: ['did:me'] } })], [null, null, null, null])

  // Someone the AppView says is here is listed even with no public tracker, after those with some.
  const follows = [
    { did: 'did:quiet', handle: 'quiet.bsky.social', displayName: 'Quiet One' },
    { did: 'did:ben', handle: 'ben.bsky.social', displayName: 'Ben Ortiz' },
    { did: 'did:away', handle: 'away.bsky.social' },
  ]
  const trackersByDid = new Map([['did:ben', [{ name: 'Guitar practice' }]]])
  eq(
    B.blueskySuggestions({ follows, trackersByDid, here: new Set(['did:quiet', 'did:ben']), max: B.LIST_MAX }).map((p) => [p.did, p.line]),
    [
      ['did:ben', 'Tracks guitar practice'],
      ['did:quiet', ''],
    ],
  )
  eq(B.blueskySuggestions({ follows, trackersByDid }).map((p) => p.did), ['did:ben'], 'without it, only by a public tracker, as before')
  ok(B.SUGGEST_MAX === 3 && B.LIST_MAX === 100)
})

check('Friends and Bluesky (D-56): the words', () => {
  const priya = { displayName: 'Priya Nair' }
  const ben = { displayName: 'Ben Ortiz', handle: 'ben.bsky.social' }
  eq(B.namesLine([priya]), 'Priya Nair')
  eq(B.namesLine([priya, ben]), 'Priya Nair and Ben Ortiz')
  eq(B.namesLine([priya, ben, { displayName: 'Ana Ruiz' }], 7), 'Priya Nair, Ben Ortiz and 5 more')
  eq(B.namesLine([priya], 4), 'Priya Nair and 3 more')
  eq(B.namesLine([{ handle: 'quiet.bsky.social' }, priya]), '@quiet.bsky.social and Priya Nair', 'a handle where there is no name')
  eq([B.namesLine([]), B.namesLine([{}], 3)], ['', ''], 'nothing until a name is known')
  eq([seeAllLabel(7), B.moreLine(23), B.moreLine(0)], ['See all 7', 'And 23 more.', ''])
  eq([B.noneHereLine(1), B.noneHereLine(42)], ['The account you follow on Bluesky isn’t here yet.', 'None of the 42 accounts you follow on Bluesky are here yet.'])
  // The switch as a button: four states, each read out beginning with what is seen.
  const states = [B.followAllWords(), B.followAllWords({ on: true }), B.followAllWords({ none: true }), B.followAllWords({ on: true, none: true })]
  eq(states.map((w) => w.label), ['Follow all', 'Following all', 'Follow them as they join', 'Following as they join'])
  for (const w of states) ok(w.name.startsWith(w.label), `"${w.name}" begins with its label`)
  eq(B.BLUESKY_TITLE, 'You follow them on Bluesky')

  // Someone who isn't here: only on their own host's word, and only with nothing of theirs found.
  eq(B.notHere({ here: false }), true)
  eq([B.notHere({ here: null }), B.notHere({ here: true }), B.notHere({}), B.notHere()], [false, false, false, false], 'no answer is never a no')
  eq([B.notHere({ here: false, trackers: 1 }), B.notHere({ here: false, checkins: 2 }), B.notHere({ here: false, custom: true })], [false, false, false], 'anything of theirs found: here')
  eq(B.notHereWords({ who: 'Greta', app: 'Ethogram' }), { title: 'Greta isn’t on Ethogram yet', text: 'Follow them now, and their check-ins show in Following once they start.', invite: 'Invite them' })
  eq(B.notHereWords({ who: '@greta.test', app: 'Ethogram', signedOut: true }).title, '@greta.test isn’t on Ethogram yet')
  eq(B.notHereWords({ app: 'Ethogram', signedOut: true }), { title: 'This account isn’t on Ethogram yet', text: 'What they track in public shows here once they start.', invite: 'Invite them' }, 'a visitor is told nothing about following')

  // Spec §7: plain words, no dash, the network never by its protocol's name.
  const said = [
    B.BLUESKY_TITLE,
    B.FOLLOW_ALL_NOTE,
    B.FOLLOWING_ALL,
    B.STOPPED_ALL,
    B.noneHereLine(1),
    B.noneHereLine(9),
    B.moreLine(4),
    ...states.flatMap((w) => [w.label, w.name]),
    ...Object.values(B.notHereWords({ who: 'Greta', app: 'Ethogram' })),
    ...Object.values(B.notHereWords({ app: 'Ethogram', signedOut: true })),
  ]
  for (const w of said) ok(!/[—–]|atproto|AT Protocol|\bPDS\b|'/.test(w), `plain words: ${w}`)
})

check('Friends and Bluesky (D-56): Follow all is the setting, never a write of a follow', () => {
  const src = (rel) => readFileSync(new URL(`../${rel}`, import.meta.url), 'utf8')
  const followAll = src('src/screens/friends/followAll.js')
  ok(/setBskyGraph\(\{ follows: !!on, blocks \}/.test(followAll), 'it saves the setting, your blocks as they were')
  ok(!/followUser|app\.bsky|putRecord|createRecord/.test(followAll), 'and writes no follow, here or on Bluesky')
  // A profile says "isn't here yet" only through the model, on their host's word.
  ok(/notHere\(\{ here: p\.here,/.test(src('src/screens/profile/Profile.jsx')), 'the profile asks the model')
  ok(/loadAccountHere\(did\)/.test(src('src/hooks/useUserProfile.js')), 'and the hook their own host')
})

// ---------------------------------------------------------------- names and tabs

check('Discover names each tile apart (four people\'s Run)', () => {
  const rows = [
    { record: { name: 'Run' }, handle: 'jonas.bsky.social' },
    { record: { name: 'Run' }, handle: 'ana.bsky.social' },
    { record: { name: 'Reading' }, handle: 'sam.bsky.social' },
    { record: { name: 'Run' }, handle: 'jonas.bsky.social' },
  ]
  const names = P.tileNames(rows, { ownerOf: (r) => `@${r.handle}` })
  eq(names, ['Run by @jonas.bsky.social', 'Run by @ana.bsky.social', 'Reading by @sam.bsky.social', 'Run by @jonas.bsky.social (2)'])
  eq(new Set(names).size, names.length, 'no two alike')
  eq(P.tileNames([{ record: { name: 'Run' } }, { record: { name: 'Run' } }, { name: 'Sleep' }]), ['Run', 'Run (2)', 'Sleep'])
})

check('the routes know every profile tab the profile draws', () => {
  for (const t of [...P.PROFILE_TABS.map((x) => x.value), ...P.PEOPLE_TABS]) {
    ok(ROUTED_TABS.has(t), `${t} is routed`)
    eq(parseRecordRoute(`/profile/${mira.did}/${t}`), { kind: 'profile', actor: mira.did, tab: t })
  }
  // Older links still land on a profile, and the profile maps them.
  for (const t of ['activity', 'people', 'checkins']) {
    eq(parseRecordRoute(`/profile/${mira.did}/${t}`).kind, 'profile')
    ok(P.profileTab(t), `${t} maps to a tab`)
  }
})

check('notifications name people as every other screen does', () => {
  const n = { type: 'comment', actor_handle: 'miraokafor.bsky.social' }
  eq(notificationTitle(n, 'Mira Okafor'), 'Mira Okafor replied')
  eq(notificationTitle(n), '@miraokafor.bsky.social replied', 'no name: the handle')
  eq(notificationTitle({ type: 'challenge_invite', actor_handle: 'jonas.bsky.social', record: { name: 'Sunday long runs' } }, 'Jonas Berg'), 'Jonas Berg invited you to “Sunday long runs”')
  eq(notificationTitle({ type: 'follow' }, ''), 'Someone followed you')
})

// ---------------------------------------------------------------- units (D-24, D-25)

// Who is reading, pinned per check and reset after, as the store keeps it.
function asViewer(system, did, fn) {
  U.setUnitsViewer({ system, did })
  try {
    fn()
  } finally {
    U.setUnitsViewer({ system: null, did: null })
  }
}
const ME = PREVIEW_DID
const miraRun = `at://${mira.did}/${TRACKER_COLLECTIONS.number}/run`
// Mira's 5.23 km run: metres at scale 3, as every measured distance is stored.
const miraRunItem = (extra = {}) => ({
  ...row(mira, { name: 'Run', color: 'brick', value: 5230000, unit: 'm', scale: 3, at: '2026-10-18T19:10:00', trackerUri: miraRun }),
  dimension: 'distance',
  ...extra,
})
const LIFT = [
  { key: 'exercise', label: 'Exercise', type: 'text' },
  { key: 'sets', label: 'Sets', type: 'number' },
  { key: 'reps', label: 'Reps', type: 'number' },
  { key: 'weight', label: 'Weight', type: 'number', unit: 'g', scale: 1, dimension: 'mass' },
]
const LIFT_ROW = [{ key: 'exercise', text: 'Squat' }, { key: 'sets', value: 5 }, { key: 'reps', value: 5 }, { key: 'weight', value: 800000 }]

check('units: free text reads the same in either system', () => {
  for (const system of ['metric', 'imperial']) {
    asViewer(system, ME, () => {
      eq(F.amountText(84, 1, 'km'), '8.4 km')
      eq(F.itemReading({ substrate: 'number', inputMethod: 'value', value: 84, scale: 1, unit: 'km' }), '8.4 km', 'a free-text "km" never converts')
      eq(F.itemReading({ substrate: 'number', inputMethod: 'value', value: 714, scale: 1, unit: 'kg' }), '71.4 kg')
      eq(F.itemReading({ substrate: 'number', inputMethod: 'counter', value: 8, target: 8 }), '8 of 8')
      const schema = [
        { key: 'exercise', label: 'Exercise', type: 'text' },
        { key: 'sets', label: 'Sets', type: 'number' },
        { key: 'reps', label: 'Reps', type: 'number' },
        { key: 'weight', label: 'Weight', type: 'number', unit: 'kg', scale: 1 },
      ]
      const fields = [{ key: 'exercise', text: 'Bench' }, { key: 'sets', value: 5 }, { key: 'reps', value: 5 }, { key: 'weight', value: 525 }]
      eq(F.rowWords(schema, fields), 'Bench · 5 × 5 · 52.5 kg')
      eq(F.itemNote({ substrate: 'dataset', fieldSchema: schema, fields }), 'Bench · 5 × 5 · 52.5 kg')
      eq(feedEntryText({ substrate: 'number', inputMethod: 'value', value: 84, scale: 1, unit: 'km' }), '8.4 km')
    })
  }
  // Your own fixture items (all free text) gain no unit keys.
  for (const it of ownItems()) ok(!('dimension' in it) && !('unitOverride' in it), `${it.name}: no dimension key on a free-text item`)
})

check('units: someone else\'s run reads in the viewer\'s system (D-25)', () => {
  asViewer('imperial', ME, () => {
    eq(F.itemReading(miraRunItem()), '3.25 mi')
    eq(feedEntryText(miraRunItem()), '3.25 mi')
    const [card] = F.clusterItems([miraRunItem()])
    eq(F.cardWords(card, NOW).chips.map((c) => c.text), ['Run 3.25 mi'])
    eq(F.entryNames([miraRunItem()]), [{ short: 'Run', long: 'Run 3.25 mi' }])
  })
  asViewer('metric', ME, () => {
    eq(F.itemReading(miraRunItem()), '5.23 km')
    eq(feedEntryText(miraRunItem()), '5.23 km')
  })
  // A counter or a rating never measures, whatever it carries.
  asViewer('imperial', ME, () => {
    eq(F.itemReading({ ...miraRunItem(), inputMethod: 'counter', value: 6, scale: 0, unit: 'laps' }), '6 laps')
  })
})

check('units: a pin is its owner\'s; everyone else reads their own system', () => {
  const pinned = miraRunItem({ unitOverride: 'mi' })
  asViewer('metric', mira.did, () => eq(F.itemReading(pinned), '3.25 mi', 'Mira pinned miles: she reads miles on metric'))
  asViewer('metric', ME, () => eq(F.itemReading(pinned), '5.23 km', 'a friend on metric reads km'))
  asViewer('imperial', ME, () => eq(F.itemReading(pinned), '3.25 mi'))
  const pool = miraRunItem({ unitOverride: 'yd', value: 1500000 })
  asViewer('metric', mira.did, () => eq(F.itemReading(pool), '1,640 yd', 'the swimmer reads yards'))
  asViewer('metric', ME, () => eq(F.itemReading(pool), '1,500 m', 'yards read as metres on metric, never km'))
  // The holder is the tracker's uri, never the entry's: a pinned item with no
  // tracker uri falls back to the entry uri, whose DID is the same owner.
  asViewer('metric', mira.did, () => eq(F.itemReading({ ...pinned, trackerUri: null }), '3.25 mi'))
})

check('units: a measured weight column on a card', () => {
  const lift = { ...row(mira, { name: 'Strength', color: 'slate', substrate: 'dataset', inputMethod: 'form', at: '2026-10-18T18:00:00', fields: LIFT_ROW, fieldSchema: LIFT }) }
  asViewer('metric', ME, () => {
    eq(F.itemNote(lift), 'Squat · 5 × 5 · 80.0 kg')
    eq(F.rowWords(LIFT, LIFT_ROW, { uri: lift.trackerUri, value: { fields: LIFT } }), 'Squat · 5 × 5 · 80.0 kg')
  })
  asViewer('imperial', ME, () => {
    eq(F.itemNote(lift), 'Squat · 5 × 5 · 176.4 lb')
  })
  // A pinned column reads pinned only for its owner.
  const pinnedLift = { ...lift, fieldSchema: LIFT.map((f) => (f.key === 'weight' ? { ...f, unitOverride: 'lb' } : f)) }
  asViewer('metric', mira.did, () => eq(F.itemNote(pinnedLift), 'Squat · 5 × 5 · 176.4 lb'))
  asViewer('metric', ME, () => eq(F.itemNote(pinnedLift), 'Squat · 5 × 5 · 80.0 kg'))
})

check('units: feed items carry dimension and a pin only when the tracker has them', () => {
  const tracker = { uri: `at://${ME}/${TRACKER_COLLECTIONS.number}/run`, substrate: 'number', value: { name: 'Run', inputMethod: 'value', unit: 'm', scale: 3, dimension: 'distance', unitOverride: 'mi', visibility: 'public' } }
  const entry = { uri: `at://${ME}/${TRACKER_COLLECTIONS.entry}/3kaaa`, rkey: '3kaaa', value: { date: '2026-10-18', value: 5230000, tracker: tracker.uri, trackerKind: 'number', createdAt: '2026-10-18T19:00:00' } }
  const a = feedItemFor(tracker, entry)
  eq([a.dimension, a.unitOverride], ['distance', 'mi'])
  const b = feedItemFromRecords(entry, tracker, null)
  eq([b.dimension, b.unitOverride], ['distance', 'mi'])
  const [g] = buildFeed([tracker], { [tracker.uri]: [entry] })
  eq([g.items[0].dimension, g.items[0].unitOverride], ['distance', 'mi'])
  const [mine] = myFeedItems([tracker], { [tracker.uri]: [entry] }, { did: ME })
  eq([mine.dimension, mine.unitOverride], ['distance', 'mi'])
  asViewer('metric', ME, () => eq(F.itemReading(mine), '3.25 mi', 'your own pinned run reads your pin'))
  const plain = { ...tracker, value: { name: 'Run', inputMethod: 'value', unit: 'km', scale: 1, visibility: 'public' } }
  const c = feedItemFor(plain, { ...entry, value: { ...entry.value, value: 52 } })
  ok(!('dimension' in c) && !('unitOverride' in c), 'free text: no keys')
  ok(!('dimension' in feedItemFromRecords(entry, plain, null)), 'free text: no keys off the PDS')
  // decorateOwnItem fills them from your tracker when the AppView row lacks them.
  const d = F.decorateOwnItem({ id: 'x', uri: entry.uri, trackerUri: tracker.uri, substrate: 'number', inputMethod: 'value', unit: 'm', scale: 3, value: 5230000 }, tracker)
  eq([d.dimension, d.unitOverride], ['distance', 'mi'])
  ok(!('dimension' in F.decorateOwnItem({ id: 'y' }, plain)), 'nothing added for free text')
  // A connected tracker never measures (its figures are the source's), even with a stale dimension.
  const linked = { ...tracker, value: { ...tracker.value, connection: { collection: 'app.bsky.feed.post', metric: 'count' } } }
  ok(!('dimension' in feedItemFor(linked, entry)) && !('dimension' in feedItemFromRecords(entry, linked, null)), 'connected: no keys')
  ok(!('dimension' in buildFeed([linked], { [linked.uri]: [entry] })[0].items[0]), 'connected: no keys in the timeline')
  ok(!('dimension' in F.decorateOwnItem({ id: 'z' }, linked)), 'connected: nothing copied')
})

// Mira's public Run, as the discovery view returns it, with two runs this week (14.10 km).
const miraRow = (extra = {}, goal = { type: 'reach', aggregation: 'sum', period: 'week', scope: 'current', targetValue: 20000000 }) => ({
  uri: miraRun,
  did: mira.did,
  kind: 'number',
  name: 'Run',
  record: { name: 'Run', color: 'brick', inputMethod: 'value', unit: 'm', scale: 3, dimension: 'distance', goal, ...extra },
})
const miraWeek = [
  { rkey: 'a', value: { date: '2026-10-13', value: 5230000 } },
  { rkey: 'b', value: { date: '2026-10-16', value: 8870000 } },
]

check('units: a measured public tile reads in the viewer\'s system', () => {
  asViewer('metric', ME, () => {
    const t = P.trackerTile(miraRow(), miraWeek, NOW)
    eq([t.value, t.unit, t.note], ['14.10', 'km', 'this week'])
    eq(P.tileLabel(t), 'Run, 14.10 km this week')
    // The goal as a link preview says it (pagePreview.js), in the reader's units.
    eq(P.goalPhrase(miraRow()), '20 km a week')
  })
  asViewer('imperial', ME, () => {
    const t = P.trackerTile(miraRow(), miraWeek, NOW)
    eq([t.value, t.unit, t.note], ['8.76', 'mi', 'this week'])
    eq(P.goalPhrase(miraRow()), '12.43 mi a week')
    const latest = P.trackerTile(miraRow({}, null), miraWeek, NOW)
    eq([latest.value, latest.unit, latest.note], ['5.51', 'mi', 'last logged'], 'no goal: the latest, 8.87 km')
    const mean = P.trackerTile(miraRow({}, { type: 'reach', aggregation: 'mean', targetValue: 7000000 }), miraWeek, NOW)
    eq([mean.value, mean.unit, mean.note], ['4.38', 'mi', 'average this week'])
    eq(P.goalPhrase(miraRow({}, { type: 'range', min: 5000000, max: 10000000 })), '3.11 mi to 6.21 mi')
    eq(P.goalPhrase(miraRow({}, { type: 'limit', targetValue: 3000000, cadence: { frequency: 'daily' } })), 'under 1.86 mi a day')
    eq(P.goalPhrase(miraRow({}, { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } })), '3 times a week', 'a streak has no figure')
  })
  // Mira pinned miles: she reads miles; a friend on metric reads km.
  asViewer('metric', mira.did, () => {
    eq(P.trackerTile(miraRow({ unitOverride: 'mi' }), miraWeek, NOW).unit, 'mi')
    eq(P.goalPhrase(miraRow({ unitOverride: 'mi' })), '12.43 mi a week')
  })
  asViewer('metric', ME, () => {
    eq(P.trackerTile(miraRow({ unitOverride: 'mi' }), miraWeek, NOW).unit, 'km')
    eq(P.goalPhrase(miraRow({ unitOverride: 'mi' })), '20 km a week')
  })
  // The fixture's free-text Run is untouched in either system.
  asViewer('imperial', ME, () => {
    const run = P.trackerTile(rowOf(byName('Run')), S.entriesByTracker[byName('Run').uri], NOW)
    eq([run.value, run.unit], ['14.1', 'km'])
  })
})

check('units: a measured challenge reads through its template, never a pin', () => {
  const challenge = (template, goal = { type: 'reach', aggregation: 'sum', targetValue: 100000000 }) => ({ challenge: { uri: 'at://did:plc:x/app.ethogram.challenge/c', value: { substrate: 'number', template, goal } } })
  const tpl = { inputMethod: 'value', unit: 'm', scale: 3, dimension: 'distance' }
  const status = { type: 'reach', current: 14100, target: 100000, unit: 'm' }
  asViewer('metric', ME, () => {
    eq(G.challengeFigure(challenge(tpl), status), { big: '14.10', small: 'of 100 km' })
    eq(G.challengeFigure(challenge(tpl, { type: 'reach', aggregation: 'sum' }), { ...status, target: null }), { big: '14.10', small: 'km' })
    eq(G.challengeFigure(challenge({ ...tpl, unitOverride: 'mi' }), status), { big: '14.10', small: 'of 100 km' }, 'a template has no owner: no pin')
  })
  asViewer('imperial', ME, () => {
    eq(G.challengeFigure(challenge(tpl), status), { big: '8.76', small: 'of 62.14 mi' })
    eq(G.figureText(G.challengeFigure(challenge(tpl), status)), '8.76 of 62.14 mi')
    // A streak and a free-text template are unchanged.
    eq(G.challengeFigure(challenge(tpl, { type: 'streak', cadence: { frequency: 'daily' } }), { type: 'streak', current: 2 }), { big: '2', small: 'days in a row', compact: 'in a row' })
    eq(G.challengeFigure(challenge({ inputMethod: 'value', unit: 'km', scale: 1 }), { type: 'reach', current: 47.6, target: 100, unit: 'km' }), { big: '47.6', small: 'of 100 km' })
  })
})

// ---------------------------------------------------------------- private fields (D-26, P8.3)

// Your Ride, a public form: a public Route and Distance, a private Heart rate
// (its values in each row's part in your personal space) and an
// off-your-profile Calories (its values in the public entry, off every
// broadcast surface). Heart rates are 15x and calories 6xx, so a stray figure
// shows up in a search of the words.
const RIDE_URI = `at://${ME}/${TRACKER_COLLECTIONS.dataset}/ride`
const RIDE_COLS = [
  { key: 'route', label: 'Route', type: 'text' },
  { key: 'distance', label: 'Distance', type: 'number', unit: 'km', scale: 1 },
  { key: 'hr', label: 'Heart rate', type: 'number', unit: 'bpm', visibility: 'private' },
  { key: 'kcal', label: 'Calories', type: 'number', unit: 'kcal', visibility: 'unlisted' },
]
const rideOf = (fields = RIDE_COLS, extra = {}) => ({ uri: RIDE_URI, substrate: 'dataset', value: { name: 'Ride', inputMethod: 'form', color: 'slate', visibility: 'public', fields, ...extra } })
const RIDE = rideOf()
const PERSONAL = buildSpaceUri(ME, SPACE_TYPES.personal, PERSONAL_SKEY)
// One stored row: the public entry, and its part when it has private values.
function rideRow(rkey, { route, distance, hr = null, kcal = null, at = '2026-10-18T19:30:00', partHr = true, tracker = RIDE } = {}) {
  const pub = [{ key: 'route', text: route }, { key: 'distance', value: distance }]
  if (kcal != null) pub.push({ key: 'kcal', value: kcal })
  if (hr != null && !partHr) pub.push({ key: 'hr', value: hr })
  const uri = buildAtUri(ME, TRACKER_COLLECTIONS.entry, rkey)
  const entry = { uri, rkey, value: { $type: TRACKER_COLLECTIONS.entry, tracker: RIDE_URI, trackerKind: 'dataset', date: at.slice(0, 10), fields: pub, visibility: 'public', createdAt: at } }
  if (hr == null || !partHr) return entry
  const part = { uri: partRecordUri(PERSONAL, ME, rkey), rkey, space: PERSONAL, value: { $type: TRACKER_COLLECTIONS.entryPart, entry: uri, tracker: RIDE_URI, fields: [{ key: 'hr', value: hr }], createdAt: at } }
  return joinPart(entry, part, tracker)
}
const PRIVATE_FIGURES = /\b15\d\b|\b6\d\d\b|bpm|kcal|Heart rate|Calories/
const wordsOfCard = (card) => {
  const w = F.cardWords(card, NOW)
  return [w.meta, ...w.chips.map((c) => c.text), ...w.notes.map((n) => n.text)].join('\n')
}

check('broadcastItemFields: an unlisted Calories and a private Heart rate are dropped; no visibility, the same array', () => {
  const fields = [{ key: 'route', text: 'Canal loop' }, { key: 'distance', value: 184 }, { key: 'hr', value: 152 }, { key: 'kcal', value: 612 }]
  eq(broadcastItemFields(RIDE_COLS, fields), [{ key: 'route', text: 'Canal loop' }, { key: 'distance', value: 184 }])
  ok(broadcastItemFields(LIFT, LIFT_ROW) === LIFT_ROW, 'a schema with no visibility: the same array')
  ok(broadcastItemFields(null, LIFT_ROW) === LIFT_ROW, 'no schema: the same array')
  eq([broadcastItemFields(RIDE_COLS, null), broadcastItemFields(RIDE_COLS, undefined)], [null, undefined], 'no row values: as they came')
  const own = fields.slice(0, 2)
  ok(broadcastItemFields(RIDE_COLS, own) === own, 'nothing to drop: the same array')
})

check('your own items over joined rows: no heart rate, no calories; the entry kept for Edit, Delete and Undo', () => {
  const rows = [rideRow('3kride00000a1', { route: 'Canal loop', distance: 184, hr: 152, kcal: 612 })]
  ok(rows[0].part && rows[0].value.fields.some((f) => f.key === 'hr'), 'the store row is joined (the owner reads it whole)')
  for (const includeUnlisted of [false, true]) {
    const [it] = myFeedItems([RIDE], { [RIDE_URI]: rows }, { did: ME, now: NOW, includeUnlisted })
    eq(it.fields, [{ key: 'route', text: 'Canal loop' }, { key: 'distance', value: 184 }], `the public columns' values only (includeUnlisted ${includeUnlisted})`)
    ok(it.entry === rows[0], 'the store row stays for Edit, Delete and Undo')
    const item = F.decorateOwnItem({ ...it, uri: rows[0].uri, id: rows[0].uri, actorName: 'Alex Rivera' }, RIDE, 'everyone')
    const [card] = F.clusterItems([item])
    const w = wordsOfCard(card)
    ok(/Canal loop · 18\.4 km/.test(w), `the public row reads (${w})`)
    ok(!PRIVATE_FIGURES.test(w), `no heart rate or calories on the card (${w})`)
    eq(F.entryNames([item]), [{ short: 'Ride', long: 'Ride' }])
    ok(!PRIVATE_FIGURES.test(JSON.stringify(entriesFromItems([item]))), 'nor in the entries a profile tile reads')
  }
  // An unlisted ENTRY on your own page (includeUnlisted) still drops an unlisted COLUMN.
  const off = rideRow('3kride00000a2', { route: 'Hill reps', distance: 92, hr: 158, kcal: 655 })
  off.value = { ...off.value, visibility: 'unlisted' }
  eq(myFeedItems([RIDE], { [RIDE_URI]: [off] }, { did: ME, now: NOW }).length, 0, 'an entry off your profile stays out of the feed')
  const [mine] = myFeedItems([RIDE], { [RIDE_URI]: [off] }, { did: ME, now: NOW, includeUnlisted: true })
  eq(mine.fields.map((f) => f.key), ['route', 'distance'], 'and on your own page it keeps its columns off your profile out')
})

check('a check-in shows only while its tracker is public too (D-38)', () => {
  const at = (visibility) => ({ ...RIDE, value: { ...RIDE.value, visibility } })
  const row = (rkey, visibility) => {
    const r = rideRow(rkey, { route: 'Canal loop', distance: 92 })
    r.value = { ...r.value, visibility }
    return r
  }
  const rows = [row('3kride0000v1', 'public'), row('3kride0000v2', 'unlisted'), row('3kride0000v3', undefined)]
  const shows = (t) => rows.map((e) => entryOnProfile(t, e))
  eq(shows(at('public')), [true, false, true], 'a public tracker: each entry says, else the tracker')
  eq(shows(at('unlisted')), [false, false, false], 'off your profile: its old public ones go with it')
  eq(shows(at(undefined)), [false, false, false], 'no visibility saved reads as off your profile')
  eq(entryOnProfile({ ...at('public'), space: 'ats://x' }, rows[0]), false, 'in a space: never')
  eq(entryOnProfile(null, rows[0]), false, 'no tracker')
  const mine = (t) => myFeedItems([t], { [RIDE_URI]: rows }, { did: ME, now: NOW }).length
  eq([mine(at('public')), mine(at('unlisted'))], [2, 0], 'your own items say the same')
})

check('the index\'s row of your own entry yields to the store (D-38): deleted here, off your profile, put back', () => {
  const at = (visibility) => ({ ...RIDE, value: { ...RIDE.value, visibility } })
  const entry = (rkey, visibility) => {
    const r = rideRow(rkey, { route: 'Canal loop', distance: 92 })
    r.value = { ...r.value, visibility }
    return r
  }
  const uriOf = (rkey) => buildAtUri(ME, TRACKER_COLLECTIONS.entry, rkey)
  // The index's row, as feedService.enrichEntries shapes it.
  const indexed = (rkey, who = ME, trackerUri = RIDE_URI) => ({ id: uriOf(rkey).replace(ME, who), uri: uriOf(rkey).replace(ME, who), actorDid: who, trackerUri })
  const held = entry('3kride0000g1', undefined)
  const none = new Set()
  const own = (over = {}) => ({ did: ME, trackers: new Map([[RIDE_URI, at('public')]]), entriesByTracker: { [RIDE_URI]: [held] }, gone: none, ...over })

  eq(ownRowGone(indexed('3kride0000g1'), own()), false, 'the store holds it, public: it stays')
  eq(ownRowGone(indexed('3kride0000g1'), own({ gone: new Set([uriOf('3kride0000g1')]) })), false, 'held again after a delete (an Undo): the store says, not the delete')
  eq(ownRowGone(indexed('3kride0000g1'), own({ entriesByTracker: { [RIDE_URI]: [entry('3kride0000g1', 'unlisted')] } })), true, 'the store holds it off your profile: gone')
  eq(ownRowGone(indexed('3kride0000g1'), own({ trackers: new Map([[RIDE_URI, at('unlisted')]]) })), true, 'its tracker off your profile: gone with it')
  // The store doesn't hold it.
  eq(ownRowGone(indexed('3kride0000g2'), own()), false, 'not held and not deleted here (logged on another device since): it stays')
  eq(ownRowGone(indexed('3kride0000g2'), own({ gone: new Set([uriOf('3kride0000g2')]) })), true, 'deleted here: gone, whatever the index answers')
  eq(ownRowGone(indexed('3kride0000g2'), own({ trackers: new Map([[RIDE_URI, at('unlisted')]]) })), true, 'not held, its tracker off your profile: gone')
  eq(ownRowGone(indexed('3kride0000g2'), own({ trackers: new Map([[RIDE_URI, { ...at('public'), space: 'ats://x' }]]) })), true, 'nor one whose tracker is in a space')
  // A tracker deleted here takes its entries' rows with it; one the store never had leaves them.
  eq(ownRowGone(indexed('3kride0000g3'), own({ trackers: new Map(), entriesByTracker: {}, gone: new Set([RIDE_URI]) })), true, 'its tracker deleted here: gone')
  eq(ownRowGone(indexed('3kride0000g3'), own({ trackers: new Map(), entriesByTracker: {} })), false, 'a tracker the store has yet to read: it stays')
  // The trackers as a list read the same.
  eq(ownRowGone(indexed('3kride0000g1'), own({ trackers: [at('unlisted')] })), true, 'the trackers as a list')
  eq(ownRowGone(indexed('3kride0000g1'), own({ trackers: [at('public')] })), false)
  // Never someone else's, never with nobody signed in, never a row with no address.
  const everything = new Set([uriOf('3kride0000g4').replace(ME, mira.did), RIDE_URI])
  eq(ownRowGone(indexed('3kride0000g4', mira.did), own({ gone: everything })), false, 'someone else\'s row is never yours to drop')
  eq(ownRowGone(indexed('3kride0000g2'), own({ did: null, gone: new Set([uriOf('3kride0000g2')]) })), false, 'nobody signed in')
  eq(ownRowGone({ actorDid: ME, trackerUri: RIDE_URI }, own({ gone: new Set([RIDE_URI]) })), false, 'no address')
  eq(ownRowGone(null, own()), false)
  eq(ownRowGone(indexed('3kride0000g2')), false, 'nothing known')

  // What the feed does with it: the index's row is left out before your own
  // items are merged in, so nothing of the entry is left.
  const app = [indexed('3kride0000g2'), indexed('3kride0000g1'), indexed('3kride0000g5', mira.did, `at://${mira.did}/x/y`)]
  const after = own({ gone: new Set([uriOf('3kride0000g2')]) })
  eq(F.mergeOwnItems(app.filter((i) => !ownRowGone(i, after)), []).map((i) => i.uri), [uriOf('3kride0000g1'), app[2].uri])
  eq(F.mergeOwnItems(app, []).map((i) => i.uri).includes(uriOf('3kride0000g2')), true, 'without the rule the index\'s copy stood on (the fault)')
})

check('your own check-ins on You go by how many there are, never by how long ago, and never cut a day in two', () => {
  const uri = (n) => `at://${ME}/${TRACKER_COLLECTIONS.entry}/w${n}`
  // Noon, so a day is a day in whatever zone this runs; 30 days apart.
  const item = (n, daysAgo, over = {}) => ({ uri: uri(n), actorDid: ME, createdAt: new Date(NOW.getFullYear(), NOW.getMonth(), NOW.getDate() - daysAgo, 12, 0, n % 60).toISOString(), ...over })
  const uris = (r) => r.items.map((i) => i.uri).sort()

  const sparse = [0, 1, 2, 3, 4].map((n) => item(n, n * 30))
  let r = F.ownWindow([], sparse, 3)
  eq([uris(r), r.older], [[uri(0), uri(1), uri(2)], true], 'someone who logs once a month sees their last three, months apart')
  r = F.ownWindow([], sparse, 5)
  eq([uris(r).length, r.older], [5, false], 'all of them: nothing older')
  eq(F.ownWindow([], [...sparse].reverse(), 3).items.map((i) => i.uri).sort(), uris(F.ownWindow([], sparse, 3)), 'whatever order the store gave them in')

  // Two on each of three days: three asked for brings the whole of the second day.
  const paired = [item(0, 0), item(1, 0), item(2, 1), item(3, 1), item(4, 2), item(5, 2)]
  r = F.ownWindow([], paired, 3)
  eq([uris(r), r.older], [[uri(0), uri(1), uri(2), uri(3)], true], 'the last day shown is whole')
  r = F.ownWindow([], paired, 5)
  eq([r.items.length, r.older], [6, false], 'and when that is the rest, nothing is older')

  // The index adds its likes, and a row logged on another device; one from before the window waits.
  const app = [item(1, 0, { likeCount: 4 }), item(9, 1), item(8, 2), item(4, 2, { likeCount: 2 })]
  r = F.ownWindow(app, paired, 3)
  eq(uris(r), [uri(0), uri(1), uri(2), uri(3), uri(9)], 'another device\u2019s row joins its day')
  eq(r.items.find((i) => i.uri === uri(1)).likeCount, 4, 'with the index\u2019s likes')
  eq([F.ownWindow([], [], 3), F.ownWindow(undefined, undefined)], [{ items: [], older: false }, { items: [], older: false }], 'nothing logged')
  eq(F.ownWindow([item(9, 400)], [item(0, 0)], 3).items.length, 2, 'the whole store is shown, so whatever the index has is too')
  ok(F.OWN_PAGE >= 20, 'a page is a screenful at least')
})

check('your own trackers on You are the ones others see, and the line says how many are not (D-63)', () => {
  const t = (n, over = {}, extra = {}) => ({ uri: `at://${ME}/${TRACKER_COLLECTIONS.number}/p${n}`, substrate: 'number', value: { name: `T${n}`, unit: 'km', visibility: 'public', createdAt: `2026-0${n}-01T12:00:00Z`, ...over }, ...extra })
  const inSpace = t(5, {}, { uri: `${PERSONAL}/${ME}/${TRACKER_COLLECTIONS.number}/p5`, space: PERSONAL })
  const own = P.ownPublicTrackers([t(1), t(3), t(2, { visibility: 'unlisted' }), t(4, { archivedAt: '2026-09-01T00:00:00Z' }), inSpace, null, {}])
  eq(own.rows.map((r) => r.name), ['T3', 'T1'], 'public, outside a space, not archived, newest first')
  eq([own.offProfile, own.inSpaces], [1, 1], 'an archived one is not counted as kept off')
  eq([own.rows[0].kind, own.rows[0].unit, own.rows[0].record.name], ['number', 'km', 'T3'], 'a row is a discovery row, which a profile\u2019s tile reads')
  eq(P.notShownWords(own), 'Not shown here: 1 off your profile and 1 in a private space.')
  eq([P.notShownWords({ offProfile: 2 }), P.notShownWords({ inSpaces: 3 })], ['Not shown here: 2 off your profile.', 'Not shown here: 3 in a private space.'])
  eq([P.notShownWords({}), P.notShownWords()], ['', ''], 'nothing kept off, nothing said')
  eq(P.ownPublicTrackers(), { rows: [], offProfile: 0, inSpaces: 0 })
})

check('what was deleted here: a delete adds its record, a put takes it away (state/deletedHere.js)', () => {
  resetDeletedHere()
  const E = TRACKER_COLLECTIONS.entry
  const uri = (rkey, c = E) => `at://${ME}/${c}/${rkey}`
  const first = deletedHere()
  eq(first.size, 0)
  noteWrites([{ type: 'delete', did: ME, collection: E, rkey: 'a' }])
  ok(deletedHere().has(uri('a')), 'a delete is noted')
  ok(deletedHere() !== first && first.size === 0, 'the set is replaced, never edited')
  const one = deletedHere()
  noteWrites([{ type: 'delete', did: ME, collection: E, rkey: 'a' }])
  ok(deletedHere() === one, 'the same delete again changes nothing')
  noteWrites([{ type: 'put', did: ME, collection: E, rkey: 'b', record: {} }])
  ok(deletedHere() === one, 'nor a put of something never deleted')
  noteWrites([{ type: 'put', did: ME, collection: E, rkey: 'a', record: {} }])
  ok(!deletedHere().has(uri('a')), 'a put of the same record (an Undo, the day logged again) takes it away')
  // A batch, in order: a row and its tracker.
  noteWrites([
    { type: 'delete', did: ME, collection: E, rkey: 'c' },
    { type: 'delete', did: ME, collection: TRACKER_COLLECTIONS.number, rkey: 'water' },
    { type: 'delete', did: ME, collection: E, rkey: 'd' },
    { type: 'put', did: ME, collection: E, rkey: 'd', record: {} },
  ])
  eq([...deletedHere()].sort(), [uri('c'), uri('water', TRACKER_COLLECTIONS.number)].sort(), 'a batch is read in order')
  // Nothing in a space: the index never had it.
  const before = deletedHere()
  noteWrites([{ type: 'delete', did: ME, collection: E, rkey: 'e', space: PERSONAL }, null, { type: 'delete', did: ME, collection: E }, { type: 'delete', collection: E, rkey: 'f' }])
  ok(deletedHere() === before, 'a space\'s records, and an op that names no record, are left alone')
  // It is a fixed size: the oldest go.
  noteWrites(Array.from({ length: 2100 }, (_, i) => ({ type: 'delete', did: ME, collection: E, rkey: `n${i}` })))
  eq(deletedHere().size, 2000)
  ok(!deletedHere().has(uri('c')) && deletedHere().has(uri('n2099')), 'the newest are kept')
  resetDeletedHere()
  eq(deletedHere().size, 0, 'a sign-out forgets them')
})

check('a list\'s rows arrive and leave in view: which close, which open, which stand (utils/listPresence.js)', () => {
  const L = (...keys) => keys.map((k) => ({ key: k, item: { id: k, parts: [k] } }))
  const look = (rows) => rows.map((r) => `${r.key}${r.phase === 'in' ? '' : r.phase === 'leaving' ? '-' : '+'}`).join(' ')
  const partsOf = (item) => item.parts

  // The first draw is simply there.
  const first = presentRows(null, L('a', 'b', 'c'))
  eq(look(first), 'a b c')
  eq(rowsMoving(first), false)
  eq(presentRows(null, null), [])
  eq(look(presentRows([], L('a', 'b'))), 'a b', 'rows into a list drawn empty: nothing was shown, so nothing is among them')

  // One that goes is kept where it was, closing, with the item it had.
  const gone = presentRows(first, L('a', 'c'))
  eq(look(gone), 'a b- c')
  ok(gone[1].item === first[1].item, 'the item it had')
  eq(rowsMoving(gone), true)
  eq(look(presentRows(first, L('b', 'c'))), 'a- b c', 'the first row')
  eq(look(presentRows(first, L('a', 'b'))), 'a b c-', 'the last')
  eq(look(presentRows(first, [])), 'a- b- c-', 'all of them: the list stays until they have closed')
  eq(look(presentRows(first, L('b'))), 'a- b c-')
  // Still closing at the next draw, whatever else changed.
  eq(look(presentRows(gone, L('a', 'c'))), 'a b- c')
  eq(look(presentRows(gone, L('a'))), 'a b- c-', 'two in a row keep their order')
  // Let go of once it has closed.
  const closed = settleRow(gone, 'b')
  eq(look(closed), 'a c')
  ok(settleRow(closed, 'b') === closed && settleRow(closed, 'a') === closed, 'nothing moving under that key: the same rows')
  eq(look(presentRows(closed, L('a', 'c'))), 'a c')

  // Back while it was still closing (an Undo): it opens again where the list has it.
  const back = presentRows(gone, L('a', 'b', 'c'))
  eq(look(back), 'a b+ c')
  eq(look(settleRow(back, 'b')), 'a b c')
  eq(look(presentRows(back, L('a', 'b', 'c'))), 'a b+ c', 'still opening at the next draw')
  // Back after it had closed: among rows shown it opens; after the last it needs to be known as returning.
  eq(look(presentRows(closed, L('a', 'b', 'c'))), 'a b+ c')
  const tail = settleRow(presentRows(first, L('a', 'b')), 'c')
  eq(look(presentRows(tail, L('a', 'b', 'c'))), 'a b c', 'after the last row shown, a row nobody has seen is an older page')
  eq(look(presentRows(tail, L('a', 'b', 'c'), { returning: new Set(['c']) })), 'a b c+', 'one that left this list opens wherever it comes back')

  // New rows: among the rows shown they open; after the last shown they are a page of older ones.
  eq(look(presentRows(first, L('n', 'a', 'b', 'c'))), 'n+ a b c', 'a new row at the top (a refresh)')
  eq(look(presentRows(first, L('a', 'n', 'b', 'c'))), 'a n+ b c')
  eq(look(presentRows(first, L('a', 'b', 'c', 'd', 'e'))), 'a b c d e', 'an older page stands')
  eq(look(presentRows(first, L('n', 'a', 'c', 'd'))), 'n+ a b- c d', 'all three at once')
  eq(look(presentRows(gone, L('a', 'c', 'd'))), 'a b- c d', 'a row closing isn\'t one that is shown: what follows the last that is stands')

  // A row re-keyed over the same things is the same row: nothing moves, and
  // it is drawn under the name it had (React's key), so it is never made again.
  const card = (key, ...parts) => ({ key, item: { id: key, parts } })
  const ids = (rows) => rows.map((r) => r.id).join(' ')
  const unique = (rows) => eq(new Set(rows.map((r) => r.id)).size, rows.length, `no two rows drawn under one name (${ids(rows)})`)
  const cards = presentRows(null, [card('x|1', '1', '2'), card('y|3', '3'), card('z|4', '4')])
  eq(ids(cards), 'x|1 y|3 z|4', 'a row is drawn under its key')
  eq(ids(gone), 'a b c', 'closing too')
  const rekeyed = presentRows(cards, [card('x|2', '2'), card('y|3', '3'), card('z|4', '4')], { partsOf })
  eq(look(rekeyed), 'x|2 y|3 z|4', 'a card that lost its first entry')
  eq(ids(rekeyed), 'x|1 y|3 z|4', 'is still the card on the page')
  eq(ids(presentRows(rekeyed, [card('x|2', '2'), card('y|3', '3'), card('z|4', '4')], { partsOf })), 'x|1 y|3 z|4', 'and at every draw after')
  eq(ids(settleRow(presentRows(rekeyed, [card('n', 'n'), card('x|2', '2'), card('y|3', '3'), card('z|4', '4')], { partsOf }), 'n')), 'n x|1 y|3 z|4', 'a row that settles keeps its name')
  // The entry comes back (an Undo): the card takes its first key again, and is the same card still.
  const undone = presentRows(rekeyed, [card('x|1', '1', '2'), card('y|3', '3'), card('z|4', '4')], { partsOf })
  eq([look(undone), ids(undone)], ['x|1 y|3 z|4', 'x|1 y|3 z|4'])
  // Or comes back as a card of its own, beside the one drawn under its key: a name of its own.
  const beside = presentRows(rekeyed, [card('x|1', '1'), card('x|2', '2'), card('y|3', '3'), card('z|4', '4')], { partsOf })
  eq([look(beside), ids(beside)], ['x|1+ x|2 y|3 z|4', 'x|1~2 x|1 y|3 z|4'])
  unique(beside)
  eq(ids(presentRows(beside, [card('x|1', '1'), card('y|3', '3'), card('z|4', '4')], { partsOf })), 'x|1~2 x|1 y|3 z|4', 'which it keeps while the other closes')
  const strangers = presentRows(cards, [card('x|2', '2'), card('y|3', '3'), card('z|4', '4')])
  eq([look(strangers), ids(strangers)], ['x|1- x|2+ y|3 z|4', 'x|1 x|2 y|3 z|4'], 'without partsOf the two are strangers')
  const merged = presentRows(cards, [card('m', '1', '2', '3'), card('z|4', '4')], { partsOf })
  eq([look(merged), ids(merged)], ['m z|4', 'x|1 z|4'], 'two cards that became one: the first of them')
  const shed = presentRows(cards, [card('x|1', '1'), card('x|2', '2'), card('y|3', '3'), card('z|4', '4')], { partsOf })
  eq([look(shed), ids(shed)], ['x|1 x|2+ y|3 z|4', 'x|1 x|2 y|3 z|4'], 'one that stays and sheds an entry into a new card: the new one opens')
  const split = presentRows(cards, [card('p', '1'), card('q', '2'), card('y|3', '3'), card('z|4', '4')], { partsOf })
  eq([look(split), ids(split)], ['p q y|3 z|4', 'x|1 q y|3 z|4'], 'one card split in two: the first half is the card that was there')
  for (const rows of [rekeyed, undone, strangers, merged, shed, split]) unique(rows)
  const emptied = presentRows(cards, [card('y|3', '3'), card('z|4', '4')], { partsOf })
  eq(look(emptied), 'x|1- y|3 z|4', 'a card whose every entry went closes')
  // One of its entries comes back while it closes, under another key: the same card, opening again.
  const reopened = presentRows(emptied, [card('x|2', '2'), card('y|3', '3'), card('z|4', '4')], { partsOf })
  eq([look(reopened), ids(reopened)], ['x|2+ y|3 z|4', 'x|1 y|3 z|4'])
  // A part that is null is no part.
  eq(look(presentRows(presentRows(null, [card('a', null), card('b', 'b')]), [card('c', null), card('b', 'b')], { partsOf })), 'a- c+ b')

  // Pure: the rows handed in are never edited.
  const frozen = Object.freeze(first.map((r) => Object.freeze(r)))
  presentRows(frozen, L('a'))
  settleRow(Object.freeze(gone.map((r) => Object.freeze(r))), 'b')
})

check('a column made public after rows were written prints nothing from their parts', () => {
  // Heart rate was private when this row was written (its value is in the
  // part); it is public now. The card reads the public entry, which never had it.
  const flipped = rideOf(RIDE_COLS.map((f) => (f.key === 'hr' ? { key: 'hr', label: 'Heart rate', type: 'number', unit: 'bpm' } : f)))
  const row = rideRow('3kride00000b1', { route: 'Canal loop', distance: 184, hr: 149, tracker: flipped })
  ok(row.value.fields.some((f) => f.key === 'hr' && f.value === 149), 'the owner reads the part')
  const [it] = myFeedItems([flipped], { [RIDE_URI]: [row] }, { did: ME, now: NOW })
  ok(!it.fields.some((f) => f.key === 'hr'), 'not from the part')
  const [card] = F.clusterItems([F.decorateOwnItem({ ...it, uri: row.uri, id: row.uri }, flipped, 'everyone')])
  ok(!/149/.test(wordsOfCard(card)), `no 149 on the card (${wordsOfCard(card)})`)
  // A column made private after rows were written: its old public values drop too.
  const old = rideRow('3kride00000b2', { route: 'Old loop', distance: 120, hr: 151, kcal: 640, partHr: false })
  ok(old.value.fields.some((f) => f.key === 'hr') && !old.part, 'an old row with the heart rate in the public entry')
  const [o] = myFeedItems([RIDE], { [RIDE_URI]: [old] }, { did: ME, now: NOW })
  eq(o.fields.map((f) => f.key), ['route', 'distance'])
  const cold = feedItemFromRecords(old, RIDE, { handle: 'alexrivera.bsky.social' })
  eq(cold.fields.map((f) => f.key), ['route', 'distance'], 'Activity read cold off the PDS drops it as well')
  ok(!PRIVATE_FIGURES.test(wordsOfCard(F.clusterItems([F.decorateAppItem(cold)])[0])), 'and its card')
})

check('rowWords, itemNote and cardWords skip every column that isn\'t public', () => {
  const all = [{ key: 'route', text: 'Canal loop' }, { key: 'distance', value: 184 }, { key: 'hr', value: 152 }, { key: 'kcal', value: 612 }]
  eq(F.rowWords(RIDE_COLS, all), 'Canal loop · 18.4 km', 'no holder')
  eq(F.rowWords(RIDE_COLS, all, RIDE), 'Canal loop · 18.4 km', 'your Ride')
  eq(F.rowWords(RIDE_COLS, all, { uri: `${PERSONAL}/${ME}/${TRACKER_COLLECTIONS.dataset}/ride`, value: { fields: RIDE_COLS } }), '', 'a tracker in a space prints nothing on a broadcast surface')
  const theirs = row(mira, { name: 'Ride', color: 'slate', substrate: 'dataset', inputMethod: 'form', at: '2026-10-18T19:00:00', fields: all, fieldSchema: RIDE_COLS })
  eq(F.itemNote(theirs), 'Canal loop · 18.4 km')
  const w = wordsOfCard(F.clusterItems([theirs])[0])
  ok(!PRIVATE_FIGURES.test(w) && /Canal loop/.test(w), `Mira's card (${w})`)
  eq(F.entryNames([theirs, { ...theirs, id: 'x', uri: 'at://x/e/2', fields: [{ key: 'route', text: 'Hill reps' }, { key: 'hr', value: 158 }] }]).map((n) => n.short), ['Ride: Canal loop', 'Ride: Hill reps'], 'told apart by public words only')
  // Today's rows (no visibility) read as before.
  asViewer('metric', ME, () => eq(F.rowWords(LIFT, LIFT_ROW, { uri: 'at://x/d/l', value: { fields: LIFT } }), 'Squat · 5 × 5 · 80.0 kg', 'unchanged'))
  for (const it of own.filter((i) => i.substrate === 'dataset')) ok(F.itemNote(it), `${it.name}: the fixture's rows still read`)
})

check('feedEntryText reads only the schema\'s public columns', () => {
  const cols = [{ key: 'note', label: 'How it felt', type: 'text', visibility: 'unlisted' }, ...RIDE_COLS]
  const fields = [{ key: 'note', text: 'Rough legs' }, { key: 'route', text: 'Canal loop' }, { key: 'distance', value: 184 }, { key: 'hr', value: 152 }, { key: 'kcal', value: 612 }]
  const item = row(mira, { name: 'Ride', substrate: 'dataset', inputMethod: 'form', at: '2026-10-18T19:00:00', fields, fieldSchema: cols })
  eq(feedEntryText(item), 'Canal loop', 'the first public words')
  const own = { substrate: 'dataset', fields, tracker: rideOf(cols) }
  eq(feedEntryText(own), 'Canal loop', 'your own item, read by its tracker')
  eq(feedEntryText({ ...item, fieldSchema: null }), 'Rough legs', 'no schema: as before (an item with no schema is printed as it came)')
  eq(feedEntryText({ ...item, fieldSchema: LIFT, fields: LIFT_ROW }), 'Squat', 'no visibility: as before')
})

check('the AppView\'s rows carry only the public columns (feedService#enrichEntries)', () => {
  const src = readFileSync(new URL('../src/services/feedService.js', import.meta.url), 'utf8')
  ok(/fields:\s*broadcastItemFields\(t\.fields \|\| tr\.fields,\s*e\.fields\)/.test(src), 'enrichEntries filters a row by its tracker\'s #field[]')
  ok(!/fields:\s*e\.(fields|record)/.test(src), 'and never passes a row through whole')
  // publicValueOf, never the joined value, for anything built off your rows.
  const r = rideRow('3kride00000c1', { route: 'Canal loop', distance: 184, hr: 152 })
  ok(!publicValueOf(r).fields.some((f) => f.key === 'hr'), 'the public value has no heart rate')
})

/* ---- a workout (P8.5, D-28): its row in its sport's words, public columns only ---- */

const workoutOf = (owner, sport, name, vis = {}, extra = {}) => ({
  uri: `at://${owner}/${TRACKER_COLLECTIONS.dataset}/${sport}`,
  substrate: 'dataset',
  value: { name, inputMethod: 'form', entryMode: 'workout', sport, color: 'brick', visibility: 'public', fields: W.workoutColumns(sport).map((f) => (vis[f.key] ? { ...f, visibility: vis[f.key] } : f)), ...extra },
})
const workoutEntry = (t, rkey, fields, at = '2026-10-18T07:40:00') => ({
  uri: buildAtUri(didOfUri(t.uri), TRACKER_COLLECTIONS.entry, rkey),
  rkey,
  value: { $type: TRACKER_COLLECTIONS.entry, tracker: t.uri, trackerKind: 'dataset', date: at.slice(0, 10), fields, visibility: 'public', createdAt: at },
})
function didOfUri(uri) {
  return String(uri).slice(5).split('/')[0]
}
const RUN_FIELDS = [{ key: 'distance', value: 10200000 }, { key: 'moving', value: 3130 }, { key: 'hr', value: 148 }]

check('workouts: enrichEntries and feedItemFromRecords carry entryMode and sport for a workout only', () => {
  const src = readFileSync(new URL('../src/services/feedService.js', import.meta.url), 'utf8')
  ok(/\.\.\.\(tr\.entryMode === 'workout' \? \{ entryMode: 'workout', \.\.\.\(tr\.sport \? \{ sport: tr\.sport \} : \{\}\) \} : \{\}\)/.test(src), 'enrichEntries: off the record, only a workout’s')
  ok(!/entry_mode|\.select\([^)]*sport/.test(src), 'no column of its own (no SQL)')
  const run = workoutOf(mira.did, 'run', 'Running')
  const it = feedItemFromRecords(workoutEntry(run, '3kwrun0000001', RUN_FIELDS), run, { handle: mira.handle })
  eq([it.entryMode, it.sport], ['workout', 'run'])
  const noSport = workoutOf(mira.did, 'run', 'Running')
  delete noSport.value.sport
  const it2 = feedItemFromRecords(workoutEntry(noSport, '3kwrun0000002', RUN_FIELDS), noSport, null)
  ok(it2.entryMode === 'workout' && !('sport' in it2), 'no sport: no key')
  // Anything else: not a key more than before.
  const strength = byName('Strength')
  const e = (S.entriesByTracker[strength.uri] || [])[0]
  for (const t of [strength, { ...strength, value: { ...strength.value, entryMode: 'generic' } }, RIDE]) {
    const plain = feedItemFromRecords({ ...e, uri: buildAtUri(ME, TRACKER_COLLECTIONS.entry, e.rkey) }, t, null)
    ok(!('entryMode' in plain) && !('sport' in plain), `${t.value.name} (${t.value.entryMode || 'no mode'}): no entryMode or sport`)
  }
})

check('workouts: itemNote is the row in its sport’s words, from public columns only', () => {
  asViewer('metric', ME, () => {
    const run = workoutOf(mira.did, 'run', 'Running')
    const item = (t) => feedItemFromRecords(workoutEntry(t, '3kwrun0000010', RUN_FIELDS), t, { handle: mira.handle })
    eq(F.itemNote(item(run)), '10.2 km · 52:10 · 5:07 /km')
    eq(F.itemNote({ ...item(run), note: 'Canal loop' }), '10.2 km · 52:10 · 5:07 /km · Canal loop', 'then the note')
    eq(F.itemNote(item(workoutOf(mira.did, 'run', 'Running', { moving: 'unlisted' }))), '10.2 km', 'moving time off their profile: no time, no pace')
    eq(F.itemNote(item(workoutOf(mira.did, 'run', 'Running', { distance: 'private' }))), '52:10', 'a private distance: no distance, no pace')
    eq(F.itemNote(item(workoutOf(mira.did, 'run', 'Running', { distance: 'private', moving: 'unlisted' }))), 'Average heart rate 148 bpm', 'neither: its public columns')
    eq(F.itemNote(item(workoutOf(mira.did, 'run', 'Running', { distance: 'private', moving: 'unlisted', hr: 'private' }))), '', 'nothing public to read')
    // Defence in depth: an item that still holds a value its schema keeps off a broadcast.
    const raw = { ...item(run), fieldSchema: workoutOf(mira.did, 'run', 'Running', { moving: 'private' }).value.fields, fields: RUN_FIELDS }
    eq(F.itemNote(raw), '10.2 km', 'whatever the item holds')
    const [card] = F.clusterItems([item(run)])
    const w = F.cardWords(card, NOW)
    eq(w.chips.map((c) => c.text), ['Running'], 'the chip stays the name')
    eq(w.notes.map((n) => n.text), ['10.2 km · 52:10 · 5:07 /km'])
    eq(feedEntryText(item(run)), '10.2 km · 52:10 · 5:07 /km')
    eq(feedEntryText(item(workoutOf(mira.did, 'run', 'Running', { distance: 'private', moving: 'unlisted', hr: 'unlisted' }))), 'A run', 'nothing public: A run')
    // Your own workout over a joined row (its private distance in its part): the public value only.
    const mine = workoutOf(ME, 'run', 'Running', { distance: 'private' })
    const pubFields = RUN_FIELDS.filter((f) => f.key !== 'distance')
    const entry = workoutEntry(mine, '3kwrun0000020', pubFields)
    const part = { uri: partRecordUri(PERSONAL, ME, entry.rkey), rkey: entry.rkey, space: PERSONAL, value: { $type: TRACKER_COLLECTIONS.entryPart, entry: entry.uri, tracker: mine.uri, fields: [RUN_FIELDS[0]], createdAt: entry.value.createdAt } }
    const joined = joinPart(entry, part, mine)
    ok(joined.value.fields.some((f) => f.key === 'distance'), 'the owner reads the distance')
    const [own] = myFeedItems([mine], { [mine.uri]: [joined] }, { did: ME, now: NOW })
    eq(F.itemNote(F.decorateOwnItem({ ...own, id: entry.uri }, mine, 'everyone')), '52:10', 'your card: no private distance, no pace')
  })
})

check('workouts: decorateOwnItem keeps the sport; a friend’s swim reads in your metres or yards', () => {
  const swim = workoutOf(ME, 'swim', 'Pool swims')
  const bare = { id: 'x', uri: 'at://x/e/1', substrate: 'dataset', trackerUri: swim.uri, fields: [{ key: 'distance', value: 1500000 }, { key: 'moving', value: 1680 }] }
  const d = F.decorateOwnItem(bare, swim)
  eq([d.entryMode, d.sport], ['workout', 'swim'])
  eq(F.decorateOwnItem({ ...bare, entryMode: 'workout', sport: 'swim' }, swim).sport, 'swim', 'a carried sport stays')
  ok(!('entryMode' in F.decorateOwnItem({ id: 'y' }, RIDE)) && !('sport' in F.decorateOwnItem({ id: 'y' }, RIDE)), 'any other form: nothing added')
  const theirs = workoutOf(mira.did, 'swim', 'Pool swims')
  const it = feedItemFromRecords(workoutEntry(theirs, '3kwswim000001', bare.fields), theirs, { handle: mira.handle })
  asViewer('metric', ME, () => eq(F.itemNote(it), '1,500 m · 28:00 · 1:52 /100 m'))
  asViewer('imperial', ME, () => eq(F.itemNote(it), '1,640 yd · 28:00 · 1:42 /100 yd'))
  // Off the AppView (feedService's shape: the tracker's #field[] as fieldSchema, the mode and sport off the record).
  const app = { ...row(mira, { name: 'Pool swims', substrate: 'dataset', inputMethod: 'form', at: '2026-10-18T08:00:00', fields: bare.fields, fieldSchema: theirs.value.fields }), entryMode: 'workout', sport: 'swim' }
  asViewer('imperial', ME, () => eq(F.itemNote(app), '1,640 yd · 28:00 · 1:42 /100 yd'))
  const ride = workoutOf(mira.did, 'ride', 'Cycling')
  const rideItem = feedItemFromRecords(workoutEntry(ride, '3kwride000001', [{ key: 'distance', value: 24300000 }, { key: 'moving', value: 3600 }]), ride, null)
  asViewer('metric', ME, () => eq(F.itemNote(rideItem), '24.3 km · 1:00:00 · 24.3 km/h', 'a ride reads a speed'))
})

check('workouts: a profile tile reads the week’s public distance, else its count in nouns', () => {
  const run = workoutOf(mira.did, 'run', 'Running')
  const rowOfT = (t) => ({ uri: t.uri, kind: 'dataset', name: t.value.name, record: t.value })
  const week = [workoutEntry(run, '3kwp1', RUN_FIELDS, '2026-10-13T07:40:00'), workoutEntry(run, '3kwp2', [{ key: 'distance', value: 7100000 }, { key: 'moving', value: 2220 }], '2026-10-15T07:40:00'), workoutEntry(run, '3kwp3', RUN_FIELDS, '2026-10-17T07:40:00')]
  asViewer('metric', ME, () => {
    const tile = P.trackerTile(rowOfT(run), week, NOW)
    eq([tile.value, tile.unit, tile.note], ['27.5', 'km', 'this week'])
    eq(P.tileLabel(tile), 'Running, 27.5 km this week')
    eq(P.trackerTile(rowOfT(run), week, NOW, { partial: true }).note, 'lately')
    for (const vis of ['unlisted', 'private']) {
      const t = workoutOf(mira.did, 'run', 'Running', { distance: vis })
      const x = P.trackerTile(rowOfT(t), week, NOW)
      eq([x.value, x.unit, x.note], ['3', 'runs', 'this week'], `a distance ${vis}: the count, whatever the entries hold`)
    }
    const off = workoutOf(mira.did, 'ride', 'Cycling')
    off.value.fields = off.value.fields.filter((f) => f.key !== 'distance')
    eq(P.trackerTile(rowOfT(off), week.slice(0, 1), NOW).unit, 'ride', 'one ride, distance off')
    const noDistance = week.map((e) => ({ ...e, value: { ...e.value, fields: e.value.fields.filter((f) => f.key !== 'distance') } }))
    eq(P.trackerTile(rowOfT(run), noDistance, NOW).unit, 'runs', 'no row says how far: the count')
  })
  asViewer('imperial', ME, () => eq(P.trackerTile(rowOfT(run), week, NOW).unit, 'mi'))
  eq(P.kindWords(rowOfT(run)), 'A workout')
  eq(P.discoverTile(rowOfT(run)).note, 'A workout')
  eq(P.kindWords({ kind: 'dataset', record: { fields: [] } }), 'A form', 'a form is still a form')
  eq(P.kindWords({ kind: 'dataset', record: { entryMode: 'generic' } }), 'A form')
  ok(!P.matchesKind(rowOfT(run), 'dataset'), 'A form leaves a workout out: it is its own kind')
  ok(P.matchesKind(rowOfT(run), 'workout'), 'Discover finds a workout under A workout')
  ok(!P.matchesKind({ kind: 'dataset', record: { fields: [] } }, 'workout'), 'A workout leaves a form out')
  ok(P.matchesKind({ kind: 'dataset', record: { entryMode: 'generic' } }, 'dataset'), 'a generic form is A form')
  eq(P.DISCOVER_KINDS.map((k) => k.label).slice(7, 9), ['A form', 'A workout'], 'A workout follows A form, as in New tracker')
})

/* ---- routes (P8.6, D-28): public routes only ---- */

// An 8 km loop as a watch records it, then stored as the app stores it: the
// public route trimmed (500 m cut from each end), the private one whole.
const LOOP = (() => {
  const pts = []
  const n = 600
  for (let i = 0; i <= n; i++) {
    const a = (i / n) * 2 * Math.PI
    pts.push({ lat: 51.52 + 0.0105 * Math.sin(a), lon: -0.105 + 0.0168 * (Math.cos(a) - 1) })
  }
  return pts
})()
const PUBLIC_ROUTE = R.storedRoute(LOOP, 'public')
const PRIVATE_ROUTE = R.storedRoute(LOOP, 'private')
const routed = (vis, owner = ME, extra = {}) => workoutOf(owner, 'run', 'Running', {}, { ...(vis ? { routes: { visibility: vis } } : {}), ...extra })
const withRoute = (e, route) => ({ ...e, value: { ...e.value, route } })
// The owner's row whose route is in its part (a private route: the entry has none).
function privateRouteRow(t, rkey, at = '2026-10-18T07:40:00') {
  const entry = workoutEntry(t, rkey, RUN_FIELDS, at)
  const part = { uri: partRecordUri(PERSONAL, ME, rkey), rkey, space: PERSONAL, value: { $type: TRACKER_COLLECTIONS.entryPart, entry: entry.uri, tracker: t.uri, fields: [], route: PRIVATE_ROUTE, createdAt: at } }
  return joinPart(entry, part, t)
}
const SPACE_RUN = { uri: `${PERSONAL}/${ME}/${TRACKER_COLLECTIONS.dataset}/run`, space: PERSONAL, substrate: 'dataset', value: { ...routed('public').value } }

check('routes: the fixture route is stored as the app stores it (trimmed public, whole private)', () => {
  ok(R.isPublicRoute(PUBLIC_ROUTE), 'the public route says it was trimmed')
  ok(!R.isPublicRoute(PRIVATE_ROUTE) && R.isRouteShape(PRIVATE_ROUTE), 'the private one does not')
  eq(W.routesOf(routed('public')), 'public')
  eq(W.routesOf(routed(null)), null)
})

check('routes: feedItemFromRecords (Activity cold) carries a public route only', () => {
  const pub = routed('public', mira.did)
  const e = withRoute(workoutEntry(pub, '3kwrr00000001', RUN_FIELDS), PUBLIC_ROUTE)
  const it = feedItemFromRecords(e, pub, { handle: mira.handle })
  eq(it.route, PUBLIC_ROUTE.polyline, 'routes public: the stored polyline')
  for (const [why, t] of [
    ['routes off', routed(null, mira.did)],
    ['routes switched to private since', routed('private', mira.did)],
    ['not a workout any more', { ...pub, value: { ...pub.value, entryMode: 'generic' } }],
  ]) {
    ok(!('route' in feedItemFromRecords(e, t, null)), `${why}: no route key`)
  }
  ok(!('route' in feedItemFromRecords(withRoute(workoutEntry(pub, '3kwrr00000002', RUN_FIELDS), PRIVATE_ROUTE), pub, null)), 'an untrimmed route in a public entry: never drawn')
  ok(!('route' in feedItemFromRecords(e, null, null)), 'no tracker record: no route')
  const spaced = { ...e, uri: `${PERSONAL}/${mira.did}/${TRACKER_COLLECTIONS.entry}/3kwrr00000001` }
  ok(!('route' in feedItemFromRecords(spaced, { uri: SPACE_RUN.uri, value: pub.value }, null)), 'an entry in a space: no route')
  // A plain form, a workout without a route: exactly the keys they had.
  const strength = byName('Strength')
  const se = (S.entriesByTracker[strength.uri] || [])[0]
  ok(!('route' in feedItemFromRecords({ ...se, uri: buildAtUri(ME, TRACKER_COLLECTIONS.entry, se.rkey) }, strength, null)), 'a plain form')
  // (trackerRecord is the tracker as it is, its routes setting with it.)
  const bareOf = (t) => {
    const { trackerRecord, ...rest } = feedItemFromRecords(workoutEntry(t, '3kwrr00000003', RUN_FIELDS), t, null)
    eq(trackerRecord, t.value, 'the tracker\'s own record comes with it')
    return rest
  }
  eq(bareOf(pub), bareOf(routed(null, mira.did)), 'a workout row with no route reads the same, routes on or off')
})

check('routes: your own items (All, Activity) carry a public route only, never a part\'s', () => {
  const pub = routed('public')
  const rows = [withRoute(workoutEntry(pub, '3kwrr00000010', RUN_FIELDS), PUBLIC_ROUTE)]
  for (const includeUnlisted of [false, true]) {
    const [it] = myFeedItems([pub], { [pub.uri]: rows }, { did: ME, now: NOW, includeUnlisted })
    eq(it.route, PUBLIC_ROUTE.polyline, `routes public (includeUnlisted ${includeUnlisted})`)
    ok(it.entry === rows[0], 'the store row stays for Edit, Delete and Undo')
  }
  // Switched to private or off after the public route was written: the old one draws no more.
  for (const vis of ['private', null]) {
    const t = routed(vis)
    for (const includeUnlisted of [false, true]) {
      const [it] = myFeedItems([t], { [t.uri]: rows }, { did: ME, now: NOW, includeUnlisted })
      ok(!('route' in it), `routes ${vis || 'off'} now: no old route (includeUnlisted ${includeUnlisted})`)
    }
  }
  // A private route lives in the part: the joined row never gives it to a broadcast surface.
  for (const vis of ['private', 'public']) {
    const t = routed(vis)
    const row = privateRouteRow(t, '3kwrr00000011')
    ok(row.part?.value?.route?.polyline === PRIVATE_ROUTE.polyline && row.value.route === undefined, 'the part holds the route, the row\'s value none')
    for (const includeUnlisted of [false, true]) {
      const [it] = myFeedItems([t], { [t.uri]: [row] }, { did: ME, now: NOW, includeUnlisted })
      ok(!('route' in it), `a part's route never (routes ${vis}, includeUnlisted ${includeUnlisted})`)
      ok(!JSON.stringify({ ...it, entry: null, tracker: null }).includes(PRIVATE_ROUTE.polyline), 'nowhere in the item')
    }
  }
  // A tracker in a space: never on All, and no route on your own page either.
  const sRows = [withRoute(workoutEntry(SPACE_RUN, '3kwrr00000012', RUN_FIELDS), PUBLIC_ROUTE)]
  eq(myFeedItems([SPACE_RUN], { [SPACE_RUN.uri]: sRows }, { did: ME, now: NOW }).length, 0, 'a space tracker is never on All')
  const [sp] = myFeedItems([SPACE_RUN], { [SPACE_RUN.uri]: sRows }, { did: ME, now: NOW, includeUnlisted: true })
  ok(!('route' in sp), 'and draws no route on your own page')
  // The fixture's own items: not one gains a key.
  for (const it of myFeedItems(S.trackers, S.entriesByTracker, { did: ME, now: NOW, includeUnlisted: true })) ok(!('route' in it), `${it.name}: no route key`)
})

check('routes: a card draws the first routed item (the lead first, then the newest), named with public figures only', () => {
  asViewer('metric', ME, () => {
    const pub = routed('public')
    const own = (rkey, at, route = PUBLIC_ROUTE, t = pub) => {
      const [it] = myFeedItems([t], { [t.uri]: [route ? withRoute(workoutEntry(t, rkey, RUN_FIELDS, at), route) : workoutEntry(t, rkey, RUN_FIELDS, at)] }, { did: ME, now: NOW })
      return F.decorateOwnItem({ ...it, uri: it.entry.uri, id: it.entry.uri, actorName: 'Alex Rivera' }, t, 'everyone')
    }
    const [card] = F.clusterItems([own('3kwrr00000020', '2026-10-18T07:40:00')])
    const w = F.cardWords(card, NOW)
    eq(w.route, { polyline: PUBLIC_ROUTE.polyline, color: 'brick', label: 'Route of the run today, 10.2 km' })
    eq(F.cardWords(F.clusterItems([own('3kwrr00000021', '2026-10-17T07:40:00')])[0], NOW).route.label, 'Route of the run yesterday, 10.2 km')
    eq(F.cardWords(F.clusterItems([own('3kwrr00000022', '2026-10-15T07:40:00')])[0], NOW).route.label, 'Route of the run on Thursday, 10.2 km')
    eq(F.cardWords(F.clusterItems([own('3kwrr00000023', '2026-10-02T07:40:00')])[0], NOW).route.label, 'Route of the run on 2 Oct, 10.2 km')
    // The lead first, then the newest.
    const other = { ...routed('public'), uri: `at://${ME}/${TRACKER_COLLECTIONS.dataset}/run2`, value: { ...routed('public').value, name: 'Trail runs', color: 'moss' } }
    const lead = own('3kwrr00000030', '2026-10-18T07:00:00')
    const later = own('3kwrr00000031', '2026-10-18T07:12:00', PUBLIC_ROUTE, other)
    const [two] = F.clusterItems([lead, later])
    ok(two.lead === lead, 'the earliest is the lead')
    eq(F.cardWords(two, NOW).route.color, 'brick', 'the lead\'s route')
    const plainLead = own('3kwrr00000032', '2026-10-18T07:00:00', null)
    const mid = own('3kwrr00000033', '2026-10-18T07:10:00', PUBLIC_ROUTE, other)
    const newest = { ...own('3kwrr00000034', '2026-10-18T07:20:00'), color: 'plum' }
    const [three] = F.clusterItems([plainLead, mid, newest])
    eq(F.cardWords(three, NOW).route.color, 'plum', 'no route on the lead: the newest that has one')
    // Someone else's row off the AppView: its distance only when public.
    const theirs = (vis) => ({
      ...row(mira, { name: 'Running', color: 'slate', substrate: 'dataset', inputMethod: 'form', at: '2026-10-18T19:00:00', fields: RUN_FIELDS, fieldSchema: routed('public', mira.did, { fields: W.workoutColumns('run').map((f) => (f.key === 'distance' && vis ? { ...f, visibility: vis } : f)) }).value.fields }),
      entryMode: 'workout',
      sport: 'run',
      route: PUBLIC_ROUTE.polyline,
    })
    eq(F.cardWords(F.clusterItems([theirs(null)])[0], NOW).route, { polyline: PUBLIC_ROUTE.polyline, color: 'slate', label: 'Route of the run today, 10.2 km' })
    for (const vis of ['unlisted', 'private']) eq(F.cardWords(F.clusterItems([theirs(vis)])[0], NOW).route.label, 'Route of the run today', `a distance ${vis}: no distance in its name`)
    // An item in a space never draws one, whatever it carries.
    const spaced = { ...theirs(null), uri: `${PERSONAL}/${mira.did}/${TRACKER_COLLECTIONS.entry}/3kx`, trackerUri: SPACE_RUN.uri }
    ok(!('route' in F.cardWords(F.clusterItems([spaced])[0], NOW)), 'in a space: no route')
  })
  // Cards with no routed item: exactly the four keys they had.
  for (const card of F.clusterItems(ownItems())) eq(Object.keys(F.cardWords(card, NOW)), ['meta', 'chips', 'notes', 'shown'])
  eq(F.routeDayWords('', NOW), '')
})

check('routes: the AppView\'s rows carry a public route off the record, and no query names the column', () => {
  const src = readFileSync(new URL('../src/services/feedService.js', import.meta.url), 'utf8')
  ok(/broadcastRoute\(\{ uri: t\.uri, value: tr \}, \{ value: \{ route: e\.recordRoute \} \}\)/.test(src), 'enrichEntries reads broadcastRoute over the tracker record and the entry record')
  ok(/\.\.\.routeOfRow\(t, tr, e\)/.test(src), 'and spreads it only when there is one')
  for (const m of src.matchAll(/\.(select|eq|neq|or|order|in|not|is|lt|gt)\(([^)]*)\)/g)) ok(!/\broute\b/.test(m[2]), `no query names route: .${m[1]}(${m[2]})`)
  const cols = src.match(/ENTRY_COLS =\s*'([^']*)'/)[1].split(',')
  eq(cols.filter((c) => /route/i.test(c)), ['recordRoute:record->route'], 'a feed asks for the record’s')
  ok(!/e\.route\b/.test(src), 'never the row\'s route column (its polyline has no trimmed beside it)')
})

/* ---- what a press on a card opens (D-62) ---- */

check('a chip\'s sheet: the log in full, one tracker of the card\'s', () => {
  const at = (t) => `2026-10-18T${t}:00`
  const run = row(mira, { name: 'Run', color: 'brick', substrate: 'number', inputMethod: 'value', at: at('20:06'), value: 84, scale: 1, unit: 'km', note: ' Canal loop, finally dry. ' })
  const yes = row(mira, { name: 'Meditate', color: 'moss', substrate: 'number', inputMethod: 'toggle', at: at('20:07'), value: 1 })
  const miss = row(mira, { name: 'Stretch', color: 'moss', substrate: 'number', inputMethod: 'toggle', at: at('20:08'), value: 0 })
  const reading = row(mira, { name: 'Reading', color: 'plum', substrate: 'time', at: at('20:09'), value: 2400, choice: 'Fiction' })
  const log = row(mira, { name: 'Garden log', color: 'moss', substrate: 'list', at: at('20:10'), value: 1, title: 'Bed three', note: 'Garlic in.\nThen rain.', choice: 'Weeded' })
  const card = F.clusterItems([run, yes, miss, reading, log])[0]
  eq(card.items.length, 5, 'one card')
  const w = F.cardWords(card, NOW)
  const open = (text) => F.cardLog(card, w.chips.find((c) => c.text.startsWith(text)).id, NOW)

  const r = open('Run')
  eq([r.name, r.color, r.figure, r.lines.map((l) => [l.head, l.text]), r.others, r.trackerUri], ['Run', 'brick', '8.4 km', [['', 'Canal loop, finally dry.']], true, run.trackerUri])
  eq([open('Meditate').figure, open('Meditate').lines], ['Done', []], 'a yes reads Done')
  eq([open('Reading').figure, open('Reading').lines.map((l) => l.head)], ['40m', ['Fiction']])
  eq([open('Garden').figure, open('Garden').lines.map((l) => [l.head, l.text])], ['', [['Weeded · Bed three', 'Garlic in.\nThen rain.']]], 'a note as it was written')
  eq(F.cardLog(card, F.clusterItems([miss])[0].id, NOW), null)
  eq(F.chipIdOf(card, miss.uri), null, 'a recorded miss has no chip and no sheet')
  eq(F.cardLog(card, 'gone', NOW), null, 'a log the card holds no more')

  // Every chip and every note of a card opens its own tracker's.
  for (const c of [card, ...ownCards]) {
    const words = F.cardWords(c, NOW)
    for (const chip of words.chips) {
      eq(F.chipIdOf(c, chip.id), chip.id)
      const l = F.cardLog(c, chip.id, NOW)
      ok(l && chip.text.startsWith(l.name), `${chip.text} opens ${l?.name}`)
      eq(l.color, chip.color)
    }
    for (const n of words.notes) eq(F.cardLog(c, F.chipIdOf(c, n.id), NOW)?.name, n.tracker, `the note on ${n.tracker}`)
    ok(words.chips.length === 1 || words.chips.every((x) => F.cardLog(c, x.id, NOW).others), 'others: the card holds more than this')
  }
})

check('a chip\'s sheet: several logs of one tracker, a line each, and sessions\' total', () => {
  const at = (t) => `2026-10-18T${t}:00`
  const guitar = (t, value, more) => row(mira, { name: 'Guitar', color: 'kraft', substrate: 'time', at: at(t), value, ...more })
  const two = F.clusterItems([guitar('19:00', 1500, { choice: 'Scales' }), guitar('19:05', 1200, { note: 'The bridge, slowly.' })])[0]
  const g = F.cardLog(two, F.cardWords(two, NOW).chips[0].id, NOW)
  eq(g.figure, '45m')
  eq(g.lines.map((l) => l.head).sort(), ['19:00 · 25m · Scales', '19:05 · 20m'])
  eq(g.lines.find((l) => l.head.startsWith('19:05')).text, 'The bridge, slowly.')
  eq(g.others, false, 'the card is this tracker\'s alone')
  // A form's rows answered in one go share a minute, so no line says it.
  const schema = [{ key: 'exercise', label: 'Exercise', type: 'text' }, { key: 'rpe', label: 'RPE', type: 'number', visibility: 'private' }]
  const lift = (x) => row(mira, { name: 'Strength', color: 'slate', substrate: 'dataset', inputMethod: 'form', at: at('20:00'), fieldSchema: schema, fields: [{ key: 'exercise', text: x }, { key: 'rpe', value: 9 }] })
  const rows = F.clusterItems([{ ...lift('Squat'), uri: 'at://a/b/1', id: 'at://a/b/1' }, { ...lift('Press'), uri: 'at://a/b/2', id: 'at://a/b/2' }])[0]
  const f = F.cardLog(rows, F.cardWords(rows, NOW).chips[0].id, NOW)
  eq([f.figure, f.lines.map((l) => l.head).sort()], ['', ['Press', 'Squat']], 'and a private column is never said')
})

check('a chip\'s sheet: its tracker\'s record, its own route, and where its week says more', () => {
  const rec = { name: 'Run', substrate: 'number', inputMethod: 'value', visibility: 'public' }
  const it = row(mira, { name: 'Run', color: 'brick', substrate: 'number', inputMethod: 'value', at: '2026-10-18T20:06:00', value: 84, scale: 1, unit: 'km' })
  const chipOf = (i) => { const c = F.clusterItems([i])[0]; return F.cardLog(c, F.cardWords(c, NOW).chips[0].id, NOW) }
  eq(chipOf(it).record, null)
  eq(chipOf({ ...it, trackerRecord: rec }).record, rec, 'the index\'s row')
  eq(chipOf({ ...it, tracker: { uri: it.trackerUri, value: rec } }).record, rec, 'your own')
  ok(/trackerRecord: t\.record \|\| null/.test(readFileSync(new URL('../src/services/feedService.js', import.meta.url), 'utf8')), 'enrichEntries carries it')

  const line = PUBLIC_ROUTE.polyline
  const other = row(mira, { name: 'Water', color: 'slate', substrate: 'number', inputMethod: 'counter', at: '2026-10-18T19:05:00', value: 8, target: 8 })
  const ran = { ...row(mira, { name: 'Running', color: 'kraft', substrate: 'dataset', inputMethod: 'form', at: '2026-10-18T19:00:00', fields: RUN_FIELDS, fieldSchema: W.workoutColumns('run') }), entryMode: 'workout', sport: 'run', route: line }
  const card = F.clusterItems([ran, other])[0]
  const w = F.cardWords(card, NOW)
  const chip = (t) => w.chips.find((c) => c.text.startsWith(t)).id
  eq(F.routeChipOf(card, NOW), chip('Running'), 'a press on the route is a press on its tracker')
  eq(F.cardLog(card, chip('Running'), NOW).route?.polyline, line)
  ok(!('route' in F.cardLog(card, chip('Water'), NOW)), 'never another tracker\'s')
  eq(F.routeChipOf(F.clusterItems([other])[0], NOW), null)

  const adds = (kind, record = {}) => P.weekAddsUp({ kind, record })
  for (const k of ['time', 'dataset', 'game']) ok(adds(k), k)
  for (const k of ['list', 'project']) ok(!adds(k), k)
  ok(adds('number', { inputMethod: 'toggle' }) && adds('number', { inputMethod: 'rating' }))
  ok(!adds('number', { inputMethod: 'value' }), 'the latest reading again')
  ok(!adds('number', { inputMethod: 'value', goal: { type: 'reach', aggregation: 'latest' } }))
  ok(adds('number', { inputMethod: 'value', goal: { type: 'reach', aggregation: 'sum' } }))
})

// ---------------------------------------------------------------- what Friends opens on (D-65)

check('All stands in for Following when nobody you follow has logged in three days, or you follow nobody', () => {
  const ago = (h) => +NOW - h * 3600000
  const why = (following, newest) => F.quietFollowing({ following, newest, now: NOW })
  eq(why(0, null), 'nobody')
  eq(why(0, ago(1)), 'nobody', 'whatever a page held')
  eq(why(3, null), 'quiet', 'they have shared nothing at all')
  eq(why(3, ago(1)), null)
  eq(why(3, ago(72)), null, 'three days to the minute is not yet quiet')
  eq(why(3, ago(73)), 'quiet')
  eq(F.QUIET_DAYS, 3)
  const items = [{ createdAt: '2026-10-14T09:00:00Z' }, { createdAt: '2026-10-17T09:00:00Z' }, { createdAt: 'x' }]
  eq(F.newestTime(items), Date.parse('2026-10-17T09:00:00Z'), 'by when it was logged, in any order')
  eq([F.newestTime([]), F.newestTime(null), F.newestTime([{ createdAt: 'x' }])], [null, null, null])
  eq(F.standInWords('quiet'), 'Nothing new in Following, so this is everyone.')
  eq(F.standInWords('nobody'), 'You don’t follow anyone yet, so this is everyone.')
  eq(F.standInWords(null), '')
})

check('a stand-in is never kept, and only a press is', () => {
  const src = readFileSync(new URL('../src/hooks/useFriendsScope.js', import.meta.url), 'utf8')
  eq(src.match(/writeScope\(/g).length, 2, 'its definition, and pick')
  ok(/const pick = useCallback\(\(scope\) => \{\s+pressed = true\s+writeScope\(scope\)/.test(src))
  const page = readFileSync(new URL('../src/screens/friends/Friends.jsx', import.meta.url), 'utf8')
  ok(/const read = feed\.configured && feed\.online && feed\.settled && !feed\.refreshing && !feed\.failed/.test(page), 'a read that failed, or was made offline, tells nothing (rule 9)')
})

console.log(`check-friends: ${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
