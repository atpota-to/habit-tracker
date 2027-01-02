#!/usr/bin/env node
/**
 * check-app-suggestions — trackers suggested from the other apps an account
 * already uses (D-45; utils/appSuggestions.js): the catalogue, which
 * collections are read and how deep, a suggestion going by the dates inside
 * the records (never by a record being there, so an import of old plays or
 * an app tried once suggests nothing), the figure's window and its "+",
 * teal.fm's two collections and Rocksky as one suggestion, the conditions,
 * Books and Films being the library trackers, which tracker already counts
 * one, the three rows and "Show n more", the words, how far back each
 * starts, New tracker's draft, and first run's index, seeding and "already
 * tracking" over them; a connected tracker's "The days before" row after a
 * past brought in only in part; the privacy policy's line.
 *
 *   node scripts/check-app-suggestions.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'Europe/London'

const A = await import('../src/utils/appSuggestions.js')
const F = await import('../src/utils/firstRun.js')
const I = await import('../src/utils/firstRunIdeas.js')
const L = await import('../src/utils/library.js')
const C = await import('../src/utils/connectionForm.js')
const { cleanConnection, deriveEntries, knownSource, usualDateField } = await import('../src/utils/connection.js')
const { shortDate } = await import('../src/utils/dates.js')
const { LABELS } = await import('../src/utils/labels.js')
const { emojiOf } = await import('../src/utils/trackerGlyph.js')
const LG = await import('../src/constants/legal.js')

let failed = 0
let passed = 0
let current = ''
function group(name, fn) {
  current = name
  const before = failed
  try {
    fn()
  } catch (e) {
    failed++
    console.error(`  ✗ ${name}: threw ${e?.stack || e}`)
  }
  console.log(`${failed === before ? '✓' : '✗'} ${name}`)
}
function ok(cond, what) {
  if (cond) passed++
  else {
    failed++
    console.error(`  ✗ ${current}: ${what}`)
  }
}
const eq = (a, b, what) => ok(JSON.stringify(a) === JSON.stringify(b), `${what}: got ${JSON.stringify(a)}, want ${JSON.stringify(b)}`)
const EM_DASH = /—/

// New Year's Eve, early evening in London.
const now = new Date('2026-12-31T18:00:00Z')
const ago = (days) => new Date(now.getTime() - days * 86400000).toISOString()
const TEAL = 'fm.teal.feed.play'
const TEAL_OLD = 'fm.teal.alpha.feed.play'
const ROCKSKY = 'app.rocksky.scrobble'
const BOOKS = 'buzz.bookhive.book'
const POPFEED = 'social.popfeed.feed.log'
const ARABICA = 'social.arabica.alpha.brew'
const SEMBLE = 'network.cosmik.card'
const DOCS = 'site.standard.document'

/** `n` plays, newest first, one every `gap` days from `first` days ago. teal.fm's plays carry no createdAt. */
const plays = (n, { first = 0, gap = 0.02 } = {}) => Array.from({ length: n }, (_, i) => ({ $type: TEAL, trackName: `t${i}`, artists: [{ artistName: `a${i % 9}` }], playedTime: ago(first + i * gap) }))
const scrobbles = (n, { first = 0, gap = 0.02 } = {}) => Array.from({ length: n }, (_, i) => ({ $type: ROCKSKY, title: `t${i}`, artist: 'A', createdAt: ago(first + i * gap) }))
const book = (status, finished, written = finished) => ({ $type: BOOKS, title: 'B', status: `buzz.bookhive.defs#${status}`, ...(finished == null ? {} : { finishedAt: ago(finished) }), createdAt: ago(written ?? 0) })
const logged = (type, on) => ({ $type: POPFEED, creativeWorkType: type, experiencedOn: on, title: 'x' })
const brew = (days) => ({ $type: ARABICA, beanRef: 'at://did:plc:me/social.arabica.alpha.bean/b', createdAt: ago(days) })
const card = (type, days) => ({ $type: SEMBLE, type, createdAt: ago(days) })
const read = (records, capped = false) => ({ records, capped })
const from = (reads) => A.suggestionsFrom(reads, { now })
const one = (reads, key) => from(reads).find((s) => s.key === key) || null

const FULL = {
  [TEAL]: read(plays(300), true),
  [BOOKS]: read([book('finished', 20), book('reading', null, 3), book('finished', 500)]),
  [POPFEED]: read([logged('tv_episode', '2026-12-30'), logged('tv_episode', '2026-12-12'), logged('movie', '2026-11-02')]),
  [ARABICA]: read([brew(1), brew(2), brew(90)]),
  [SEMBLE]: read([card('URL', 2), card('NOTE', 1)]),
  [DOCS]: read([{ $type: DOCS, title: 'Post', publishedAt: ago(40) }]),
}

group('the catalogue', () => {
  const keys = A.APP_SUGGESTIONS.map((e) => e.key)
  eq(keys, ['music', 'books', 'films', 'coffee', 'episodes', 'links', 'articles'], 'what can be suggested, in the order rows show')
  ok(new Set(keys).size === keys.length, 'each key once')
  for (const e of A.APP_SUGGESTIONS) {
    ok(e.label && e.unit && emojiOf(e.icon), `${e.key}: a name, a unit and an emoji`)
    ok(LABELS.some((l) => l.id === e.color), `${e.key}: one of the six colours`)
    ok(e.windows.length && e.windows.every((w, i) => w > 0 && (i === 0 || w > e.windows[i - 1])), `${e.key}: its windows, shortest first`)
    ok(e.past === 'all' || e.past === A.PAST_DAYS, `${e.key}: starts with everything, or the last ${A.PAST_DAYS} days`)
    ok(e.sources.length && e.sources.every((s) => /^[a-z0-9-]+(\.[a-zA-Z0-9-]+){2,}$/.test(s.collection) && s.app && s.dateField && s.pages >= 1), `${e.key}: each source a collection, its app, its date field and its depth`)
    ok(!EM_DASH.test(JSON.stringify(e)), `${e.key}: no em dash`)
  }
  const music = A.APP_SUGGESTIONS[0]
  eq(music.sources.map((s) => s.collection), [TEAL, TEAL_OLD, ROCKSKY], 'music: teal.fm as it writes now, its older collection, then Rocksky')
  ok(music.sources.slice(0, 2).every((s) => s.dateField === 'playedTime') && music.sources[2].dateField === 'createdAt', 'a play’s day is when it was played')
  for (const id of L.LIBRARY_IDS) {
    const e = A.APP_SUGGESTIONS.find((x) => x.library === id)
    ok(e && e.label === L.LIBRARIES[id].name && e.unit === L.LIBRARIES[id].many && e.past === 'all', `${id}: the library tracker’s name and unit, starting with everything`)
    ok(e.sources.length === 1 && e.sources[0].collection === L.LIBRARIES[id].collection && e.sources[0].app === L.LIBRARIES[id].app, `${id}: read where its library keeps it`)
    eq([e.sources[0].dateField, e.sources[0].filters], [L.LIBRARIES[id].connection.dateField, L.LIBRARIES[id].connection.filters], `${id}: counted as its tracker counts`)
  }
  ok(A.APP_SUGGESTIONS.filter((e) => e.library).length === L.LIBRARY_IDS.length, 'no other library')
  // The connection form names the same apps, and puts a record on the same day.
  for (const src of A.APP_SUGGESTIONS.flatMap((e) => e.sources)) {
    const known = knownSource(src.collection)
    ok(!known || usualDateField(src.collection) === src.dateField, `${src.collection}: the form’s usual date field is the suggestion’s`)
  }
  eq(['app.rocksky.scrobble', 'network.cosmik.card'].map((c) => knownSource(c)?.name), ['Rocksky scrobbles', 'Semble cards'], 'Rocksky and Semble by name in the form')
  // The landing's sample names standard.site's documents by their NSID, as the one source the form doesn't know (check-welcome).
  ok(!knownSource('site.standard.document'), 'standard.site’s documents stay a source the form names by its NSID')
})

group('which collections are read', () => {
  eq(A.suggestionReads(['app.bsky.feed.post', 'app.bsky.actor.profile']), [], 'an account with only Bluesky reads nothing more')
  eq(A.suggestionReads(null), [], 'a repo that listed nothing')
  eq(A.suggestionReads(['app.bsky.feed.post', POPFEED, TEAL_OLD]), [
    { collection: TEAL_OLD, pages: 3 },
    { collection: POPFEED, pages: 2 },
  ], 'only what the repo holds, and Popfeed’s diary once though Films and Episodes both read it')
  const all = A.suggestionReads([TEAL, TEAL_OLD, ROCKSKY, BOOKS, POPFEED, ARABICA, SEMBLE, DOCS])
  ok(all.length === 8 && all.every((r) => r.pages >= 1 && r.pages <= 3), 'at most three pages of any')
  ok(all.reduce((n, r) => n + r.pages, 0) <= 18, 'eighteen requests at the very most')
})

group('a suggestion and its tracker', () => {
  const list = from(FULL)
  eq(list.map((s) => s.id), ['app:music', 'app:books', 'app:films', 'app:coffee', 'app:episodes', 'app:links', 'app:articles'], 'in the catalogue’s order')
  for (const s of list) {
    ok(A.isSuggestion(s) && s.asked === false && s.slot === 'evening' && s.note === 'counts itself', `${s.key}: an idea that counts itself, in no check-in`)
    ok(s.preset.substrate === 'number' && s.preset.inputMethod === 'value' && s.preset.name === s.label && s.preset.connection.metric === 'count', `${s.key}: an amount counting records`)
    ok(s.description.endsWith(` · ${s.app}`) && !EM_DASH.test(s.description), `${s.key}: its figure, then its app`)
  }
  eq(list.map((s) => s.description), [
    '300+ in the last 7 days · teal.fm',
    '1 finished in the last year · Bookhive',
    '1 watched in the last year · Popfeed',
    '2 in the last 30 days · Arabica',
    '2 in the last 30 days · Popfeed',
    '1 in the last 30 days · Semble',
    '1 in the last 90 days · standard.site',
  ], 'the lines')
  eq(one(FULL, 'music').preset.connection, { collection: TEAL, metric: 'count', dateField: 'playedTime' }, 'music counts plays, on the day each was played')
  eq(one(FULL, 'episodes').preset.connection.filters, [{ path: 'creativeWorkType', op: 'eq', equals: 'tv_episode' }], 'episodes, not films')
  eq(one(FULL, 'links').preset.connection.filters, [{ path: 'type', op: 'eq', equals: 'URL' }], 'links, not the notes on them')
  eq(one(FULL, 'articles').preset.connection.dateField, 'publishedAt', 'an article on the day it was published')
  ok(!A.isSuggestion(I.IDEAS[0]) && !A.isSuggestion(null), 'an ordinary idea isn’t one')
  eq(A.suggestionsFrom(null, { now }), [], 'nothing read, nothing suggested')
  eq(A.suggestionsFrom({}, { now }), [], 'an empty read')
})

group('by the dates inside the records', () => {
  // An import: three years of plays written today. teal.fm's carry no
  // createdAt, Rocksky's is the play time, and neither is recent.
  eq(from({ [TEAL]: read(plays(300, { first: 400, gap: 2 }), true) }), [], 'old plays imported today suggest nothing')
  eq(from({ [ROCKSKY]: read(scrobbles(100, { first: 200, gap: 1 })) }), [], 'nor old scrobbles')
  // A shelf filled in one afternoon: written this week, finished years ago.
  eq(from({ [BOOKS]: read([book('finished', 900, 2), book('finished', 700, 2), book('reading', null, 2)]) }), [], 'a shelf of old books added this week')
  eq(from({ [BOOKS]: read([book('reading', null, 1), book('wantToRead', null, 1)]) }), [], 'a book being read isn’t a book finished')
  eq(from({ [SEMBLE]: read([card('NOTE', 1), card('NOTE', 3)]) }), [], 'notes alone aren’t links saved')
  eq(from({ [POPFEED]: read([logged('book', '2026-12-30'), logged('tv_season', '2026-12-29')]) }), [], 'a Popfeed diary of other things')
  eq(from({ [DOCS]: read([{ $type: DOCS, publishedAt: ago(420) }]) }), [], 'an article from more than a year ago')
  eq(from({ [TEAL]: read([]) }), [], 'a collection with nothing in it')
  eq(from({ [TEAL]: { records: null } }), [], 'a read that came back wrong')
  // Tomorrow's date (a clock set wrong, another timezone's day) isn't counted.
  eq(from({ [POPFEED]: read([logged('movie', '2027-01-02')]) }), [], 'a day that hasn’t come')
  ok(one({ [POPFEED]: read([logged('movie', '2027-01-02'), logged('movie', '2026-12-31')]) }, 'films')?.count === 1, 'today counts')
  // The window: the first holding anything.
  eq(one({ [TEAL]: read(plays(12, { first: 10, gap: 1 })) }, 'music')?.description, '12 in the last 30 days · teal.fm', 'nothing this week, so the month')
  eq(one({ [TEAL]: read(plays(40, { first: 5, gap: 1 })) }, 'music')?.description, '2 in the last 7 days · teal.fm', 'something this week, so the week alone')
  eq(one({ [SEMBLE]: read([card('URL', 60), card('URL', 100)]) }, 'links')?.description, '1 in the last 90 days · Semble', 'a quiet month reads over ninety days')
  // The "+": the read stopped at its limit before leaving the window.
  eq(one({ [TEAL]: read(plays(300, { gap: 0.01 }), true) }, 'music')?.description, '300+ in the last 7 days · teal.fm', 'more than was read')
  // The week is today and the six days before it, from midnight: at six in
  // the evening that is 6.75 days, a play every 2.4 hours.
  eq(one({ [TEAL]: read(plays(300, { gap: 0.1 }), true) }, 'music')?.description, '68 in the last 7 days · teal.fm', 'a read that left the window counted it whole')
  eq(one({ [TEAL]: read(plays(300, { gap: 0.01 })) }, 'music')?.more, false, 'and one that reached the end of the collection is whole')
  ok(one({ [BOOKS]: read(Array.from({ length: 1200 }, () => book('finished', 30)), false) }, 'books')?.description === '1,200 finished in the last year · Bookhive', 'a big figure is grouped')
})

group('teal.fm twice and Rocksky, one suggestion', () => {
  const both = from({ [TEAL]: read(plays(50)), [TEAL_OLD]: read(plays(80)), [ROCKSKY]: read(scrobbles(90)) })
  ok(both.length === 1 && both[0].collection === TEAL && both[0].app === 'teal.fm' && both[0].count === 50, 'all three in use: teal.fm’s current collection, once')
  const old = one({ [TEAL_OLD]: read(plays(80)), [ROCKSKY]: read(scrobbles(90)) }, 'music')
  ok(old.collection === TEAL_OLD && old.preset.connection.dateField === 'playedTime', 'the older collection before Rocksky')
  const rocksky = one({ [ROCKSKY]: read(scrobbles(90)) }, 'music')
  eq([rocksky.collection, rocksky.app, rocksky.preset.connection.dateField ?? 'createdAt'], [ROCKSKY, 'Rocksky', 'createdAt'], 'Rocksky alone')
  // Whichever is in use now wins over one left behind.
  const moved = one({ [TEAL_OLD]: read(plays(60, { first: 12, gap: 0.2 })), [TEAL]: read(plays(40)) }, 'music')
  ok(moved.collection === TEAL, 'an account whose scrobbler moved to the new collection')
  const stayed = one({ [TEAL]: read(plays(5, { first: 20, gap: 1 })), [TEAL_OLD]: read(plays(40)) }, 'music')
  ok(stayed.collection === TEAL_OLD && stayed.window === 7, 'one still writing the older collection, though the new one holds a few')
  const switched = one({ [TEAL]: read(plays(30, { first: 15, gap: 0.3 })), [ROCKSKY]: read(scrobbles(25)) }, 'music')
  ok(switched.collection === ROCKSKY, 'Rocksky this week over teal.fm last month')
  // The new format keeps its artists in a list; counting plays reads none of it.
  const days = deriveEntries(plays(3, { gap: 1 }), cleanConnection(one({ [TEAL]: read(plays(3, { gap: 1 })) }, 'music').preset.connection), 0)
  eq(days.map((d) => [d.value.date, d.value.value]), [['2026-12-29', 1], ['2026-12-30', 1], ['2026-12-31', 1]], 'plays in the current format count, each on its day')
})

group('Books, Films and Coffee are the library trackers', () => {
  const items = F.seedItemsFor(from(FULL), {}, { now })
  eq(items.map((it) => L.libraryOf({ substrate: it.substrate, value: it.fields })), [null, 'books', 'films', 'coffee', null, null, null], 'a Books, Films or Coffee suggestion makes that tracker')
  for (const id of L.LIBRARY_IDS) {
    const s = one(FULL, id)
    eq(s.preset.connection, L.libraryConnection(id), `${id}: the library’s own connection`)
    ok(s.library === id && A.draftWithSuggestion({}, s) === null, `${id}: New tracker turns to its kind rather than a connection form`)
  }
  ok(from(FULL).filter((s) => !s.library).every((s) => L.libraryOfConnection(s.preset.connection) === null), 'and nothing else is taken for one')
})

group('what is already counted', () => {
  const t = (uri, connection, rest = {}) => ({ uri, substrate: 'number', value: { name: 'x', connection, ...rest } })
  const music = one(FULL, 'music')
  const films = one(FULL, 'films')
  const episodes = one(FULL, 'episodes')
  ok(A.trackedSuggestion(music, [t('a', { collection: TEAL_OLD, metric: 'count', dateField: 'playedTime' })])?.uri === 'a', 'a tracker counting teal.fm’s older collection already counts the music')
  ok(A.trackedSuggestion(music, [t('a', { collection: ROCKSKY })])?.uri === 'a', 'or Rocksky’s, the metric left to its default')
  ok(A.trackedSuggestion(music, [t('a', { collection: TEAL, metric: 'distinct', field: 'artistName' })]) === null, 'new artists isn’t songs played')
  ok(A.trackedSuggestion(music, [t('a', { collection: TEAL }, { archivedAt: ago(1) })]) === null, 'an archived one doesn’t count')
  ok(A.trackedSuggestion(music, [t('a', { collection: TEAL, filters: [{ path: 'trackName', op: 'contains', equals: 'live' }] })]) === null, 'nor one counting only some of them')
  const filmsTracker = t('f', L.libraryConnection('films'))
  ok(A.trackedSuggestion(films, [filmsTracker])?.uri === 'f' && A.trackedSuggestion(episodes, [filmsTracker]) === null, 'a Films tracker counts the films, not the episodes in the same diary')
  ok(A.trackedSuggestion(I.IDEAS[0], [filmsTracker]) === null && A.trackedSuggestion(music, null) === null, 'an ordinary idea, or no trackers')
  // First run's "you already track this" goes by it, under any name.
  ok(F.alreadyTracking(music, [t('a', { collection: TEAL_OLD }, { name: 'Listening' })])?.uri === 'a', 'first run: counted already under another name')
  ok(F.alreadyTracking(music, [{ uri: 'n', substrate: 'number', value: { name: 'Songs played' } }])?.uri === 'n', 'first run: or a tracker of the same name and kind')
  ok(F.alreadyTracking(music, []) === null, 'first run: neither')
})

group('three rows, then Show n more', () => {
  const list = from(FULL)
  eq(A.SUGGESTIONS_SHOWN, 3, 'three')
  const first = A.shownSuggestions(list)
  eq([first.shown.map((s) => s.key), first.hidden], [['music', 'books', 'films'], 4], 'the first three')
  const picked = A.shownSuggestions(list, { picked: ['app:links'] })
  eq([picked.shown.map((s) => s.key), picked.hidden], [['music', 'books', 'films', 'links'], 3], 'a pick is never folded away')
  eq(A.shownSuggestions(list, { all: true }), { shown: list, hidden: 0 }, 'all of them once asked')
  eq(A.shownSuggestions(list.slice(0, 3)).hidden, 0, 'three need no more')
  eq(A.shownSuggestions(null), { shown: [], hidden: 0 }, 'none')
  eq(A.moreSuggestionsWords(2), 'Show 2 more', 'the button')
})

group('the words', () => {
  const list = from(FULL)
  const by = Object.fromEntries(list.map((s) => [s.key, s]))
  eq(A.SUGGESTIONS_TITLE, 'From your other apps', 'the heading')
  eq(A.SUGGESTIONS_NOTE, 'Each counts itself, from records already in your account.', 'the one line under it')
  eq(A.pastLine([]), '', 'nothing picked, nothing said')
  eq(A.pastLine([I.IDEAS[0]]), '', 'nor for ordinary ideas')
  eq(A.pastLine([by.music]), 'Songs played starts with your last 30 days.', 'one stream')
  eq(A.pastLine([by.music, by.links, I.IDEAS[0]]), 'Songs played and Links saved start with your last 30 days.', 'two streams')
  eq(A.pastLine([by.books]), 'Books starts with everything already there.', 'Books alone')
  eq(A.pastLine([by.books, by.films]), 'Books and Films start with everything already there.', 'Books and Films')
  eq(A.pastLine([by.music, by.books, by.links]), 'Books starts with everything already there, Songs played and Links saved with your last 30 days.', 'both kinds')
  eq(A.pastLine([by.books, by.films, by.coffee]), 'Books, Films and Coffee start with everything already there.', 'the three kept in their app')
  eq(A.pastLine([by.music, by.books, by.films, by.episodes, by.links]), 'Books and Films start with everything already there, Songs played, Episodes watched and Links saved with your last 30 days.', 'all of them')
  ok([A.SUGGESTIONS_TITLE, A.SUGGESTIONS_NOTE, A.moreSuggestionsWords(3), A.pastLine(list)].every((w) => !EM_DASH.test(w)), 'no em dash')
  ok(A.sameLabel({ label: ' songs  Played ' }, by.music) && !A.sameLabel({ label: 'Songs' }, by.music), 'the same name, whatever its spacing and case')
})

group('how far back each starts', () => {
  const list = from(FULL)
  eq(list.map((s) => A.pastFor(s, now)), ['2026-12-01', 'all', 'all', 'all', '2026-12-01', '2026-12-01', '2026-12-01'], 'Books, Films and Coffee everything, the rest the day thirty days back')
  eq(A.pastFor(I.IDEAS[0], now), null, 'an ordinary idea has no past to bring in')
  const items = F.seedItemsFor([...list, I.IDEAS[0]], { 'app:music': 'unlisted' }, { now })
  eq(items.map((it) => it.past ?? null), ['2026-12-01', 'all', 'all', 'all', '2026-12-01', '2026-12-01', '2026-12-01', null], 'first run’s writes carry it')
  ok(items.slice(0, 7).every((it) => it.fields.connection?.connectedAt && it.fields.connection.metric === 'count' && !it.fields.connection.backfilledAt), 'each connected from now, its past not yet marked brought in')
  eq([items[0].fields.name, items[0].fields.icon, items[0].fields.unit, items[0].fields.color, items[0].fields.visibility], ['Songs played', '🎵', 'plays', 'plum', 'unlisted'], 'the tracker’s name, emoji, unit, colour and who sees it')
  eq(items[4].fields.connection.filters, [{ path: 'creativeWorkType', op: 'eq', equals: 'tv_episode' }], 'its conditions kept')
  ok(items.every((it) => emojiOf(it.fields.icon)), 'every one with an emoji (D-37)')
  // It joins no check-in: there is nothing to ask.
  const times = { evening: { on: true }, morning: { on: true } }
  const plan = F.planCheckins([list[0], list[1], I.IDEAS[0]], times)
  ok(plan.checkins.length && plan.checkins.every((c) => !c.ideas.some((i) => A.isSuggestion(i))), 'never in a check-in')
  eq(plan.left.map((i) => i.id), ['app:music', 'app:books'], 'left on Trackers')
  ok(/Songs played and Books stay on Trackers\./.test(F.joinSentence(plan)), `and the setup step says where they are: ${F.joinSentence(plan)}`)
  // Picked alone, the times above make no check-in, and the line says so.
  eq(F.joinSentence(F.planCheckins([list[0], list[1]], times)), 'Songs played and Books stay on Trackers, with nothing for a check-in to ask.', 'suggestions alone')
  eq(F.joinSentence(F.planCheckins([list[0]], times)), 'Songs played stays on Trackers, with nothing for a check-in to ask.', 'one alone')
  eq(F.joinSentence(F.planCheckins(list.slice(0, 5), { evening: { on: true } })), 'All five stay on Trackers, with nothing for a check-in to ask.', 'past three, a count')
  eq(F.joinSentence(F.planCheckins([list[0]], {})), 'Songs played stays on Trackers, with nothing for a check-in to ask.', 'with no times on either')
})

group('first run’s index', () => {
  const list = from(FULL)
  const typed = I.customIdea('pottery')
  const index = I.ideaIndex([typed], list)
  eq([...index.keys()].slice(0, list.length), list.map((s) => s.id), 'the suggestions first')
  ok(index.get('app:music') === list[0] && index.get(typed.id) === typed && index.get(I.IDEAS[0].id) === I.IDEAS[0], 'beside every other idea')
  ok(I.findIdea('songs played', index)?.id === 'app:music', 'typed words naming one find it rather than a preset of the same name')
  ok(I.findIdea('Books', index)?.id === 'app:books', 'Books typed is the Books that counts itself')
  ok(I.findIdea('songs played', I.ideaIndex())?.id !== 'app:music', 'and with none suggested, the preset as before')
  eq([...I.ideaIndex().keys()], [...I.ideaIndex([], []).keys()], 'no suggestions, the index as it was')
})

group('New tracker’s draft', () => {
  const music = one(FULL, 'music')
  const links = one(FULL, 'links')
  const empty = { substrate: 'number', inputMethod: 'value', name: '', icon: '', config: { scale: 0 }, connection: C.editableConnection(null) }
  const d1 = A.draftWithSuggestion(empty, music)
  eq([d1.name, d1.icon, d1.config.unit, d1.config.scale], ['Songs played', '🎵', 'plays', 0], 'an empty draft takes its name, emoji and unit')
  eq([d1.connection.collection, d1.connection.metric, d1.connection.dateField, d1.connection.filters], [TEAL, 'count', 'playedTime', []], 'and its connection as the form edits it')
  ok(A.draftMatchesSuggestion(d1, music) && !A.draftMatchesSuggestion(d1, links), 'so its card reads as picked')
  const d2 = A.draftWithSuggestion(d1, links, music)
  eq([d2.name, d2.icon, d2.config.unit, d2.connection.collection, d2.connection.filters.map((f) => [f.path, f.op, f.equals])], ['Links saved', '🔖', 'links', SEMBLE, [['type', 'eq', 'URL']]], 'another pick replaces what the last one filled in')
  ok(d2.connection.filters.every((f) => f.id) && A.draftMatchesSuggestion(d2, links), 'its conditions as rows of the form')
  const mine = A.draftWithSuggestion({ ...empty, name: 'Listening', icon: '🎧', config: { scale: 0, unit: 'songs' } }, music)
  eq([mine.name, mine.icon, mine.config.unit, mine.connection.collection], ['Listening', '🎧', 'songs', TEAL], 'what was typed or picked stays')
  const kept = A.draftWithSuggestion({ ...d1, name: 'My plays' }, links, music)
  eq([kept.name, kept.icon, kept.config.unit], ['My plays', '🔖', 'links'], 'a name changed since stays; the rest follows the pick')
  const edited = { ...d2, connection: { ...d2.connection, filters: [] } }
  ok(!A.draftMatchesSuggestion(edited, links), 'a condition taken away, and it is no longer that suggestion')
  ok(!A.draftMatchesSuggestion({ ...empty, connection: null }, music) && !A.draftMatchesSuggestion(d1, I.IDEAS[0]), 'no connection, or no suggestion')
  ok(A.draftWithSuggestion(empty, I.IDEAS[0]) === null, 'an ordinary idea fills nothing')
  // What the form saves is what first run would have made.
  eq(cleanConnection(d2.connection), cleanConnection(links.preset.connection), 'saved, it is the connection first run stores')
})

group('The days before, after a past brought in only in part', () => {
  const conn = { collection: TEAL, metric: 'count', dateField: 'playedTime', connectedAt: '2026-12-31T18:00:00.000Z' }
  const day = (date, extra = {}) => ({ value: { date, value: 3, auto: true, ...extra } })
  const entries = [day('2026-12-31'), day('2026-12-12', { backfill: true }), day('2026-12-01', { backfill: true }), day('2026-12-20', { backfill: true })]
  eq(C.pastFromOf(conn, entries), '2026-12-01', 'the first day it brought in')
  eq(C.pastFromOf(conn, [day('2026-12-31')]), '', 'none before the day it was connected')
  eq(C.pastFromOf(conn, [{ value: { date: '2026-11-02', value: 1, backfill: true } }]), '', 'a day kept from an earlier connection but edited by hand isn’t its doing')
  eq(C.pastFromOf({ ...conn, backfilledAt: '2026-12-31T18:05:00.000Z' }, entries), '', 'the whole past brought in says so itself')
  eq(C.pastFromOf(null, entries), '', 'no connection')
  const past = (rows) => rows.find((r) => r.id === 'past')?.value
  eq(past(C.summaryRows(conn, { pastFrom: C.pastFromOf(conn, entries) })), `From ${shortDate('2026-12-01')}`, 'the row names the day')
  ok(/1/.test(shortDate('2026-12-01')) && /Dec/.test(shortDate('2026-12-01')), 'as a short date')
  eq(past(C.summaryRows(conn)), 'Not brought in', 'with none, as before')
  ok(/^Brought in /.test(past(C.summaryRows({ ...conn, backfilledAt: '2026-12-31T18:05:00.000Z' }, { pastFrom: '2026-12-01' }))), 'and the whole past wins')
})

group('the privacy policy says what is read', () => {
  const privacy = LG.PRIVACY.flatMap(([, x]) => x).join('\n')
  for (const line of [
    '**Suggestions from your other apps:** a tracker can count records another app keeps in your account',
    'the app looks at which kinds of records your account holds and reads the most recent of a few of them, so it can suggest trackers.',
    'The app asks your account host for them, in part through our server, and we keep none of what comes back.',
    'Nothing is made until you pick a suggestion.',
  ])
    ok(privacy.includes(line), `the policy lost “${line.slice(0, 60)}…”`)
})

console.log('')
if (failed) {
  console.error(`check-app-suggestions: ${failed} of ${failed + passed} checks FAILED`)
  process.exit(1)
}
console.log(`check-app-suggestions: ${passed} checks passed`)
