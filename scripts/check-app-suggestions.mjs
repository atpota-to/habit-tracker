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
 * tracking" over them; New artists and New albums, which count the names in
 * the same plays the first time each shows up; a connected tracker's "The
 * days before" row after a past brought in only in part; the privacy
 * policy's line.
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
const { PRESETS } = await import('../src/constants/onboardingPresets.js')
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
const plays = (n, { first = 0, gap = 0.02 } = {}) => Array.from({ length: n }, (_, i) => ({ $type: TEAL, trackName: `t${i}`, artists: [{ artistName: `a${i % 9}` }], releaseName: `r${i % 4}`, playedTime: ago(first + i * gap) }))
const scrobbles = (n, { first = 0, gap = 0.02 } = {}) => Array.from({ length: n }, (_, i) => ({ $type: ROCKSKY, title: `t${i}`, artist: i % 2 ? 'A' : 'B', albumArtist: 'A', album: 'Al', createdAt: ago(first + i * gap) }))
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
  eq(keys, ['music', 'books', 'films', 'coffee', 'episodes', 'links', 'articles', 'artists', 'albums'], 'what can be suggested, in the order rows show')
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
  // What counts new values names the field each source keeps them in; what counts records names none.
  for (const e of A.APP_SUGGESTIONS) {
    if (e.metric === 'distinct') ok(e.sources.every((s) => typeof s.field === 'string' && s.field), `${e.key}: each source names the field it reads`)
    else ok(e.metric === undefined && e.sources.every((s) => !('field' in s)), `${e.key}: counts records, and reads no field`)
  }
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
  eq(list.map((s) => s.id), ['app:music', 'app:books', 'app:films', 'app:coffee', 'app:episodes', 'app:links', 'app:articles', 'app:artists', 'app:albums'], 'in the catalogue’s order')
  for (const s of list) {
    ok(A.isSuggestion(s) && s.asked === false && s.slot === 'evening' && s.note === 'counts itself', `${s.key}: an idea that counts itself, in no check-in`)
    const names = s.key === 'artists' || s.key === 'albums'
    ok(s.preset.substrate === 'number' && s.preset.inputMethod === 'value' && s.preset.name === s.label && s.preset.connection.metric === (names ? 'distinct' : 'count'), `${s.key}: an amount counting ${names ? 'new names' : 'records'}`)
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
    '9+ played in the last 7 days · teal.fm',
    '4+ played in the last 7 days · teal.fm',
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
  eq(both.map((s) => [s.key, s.collection, s.app]), [['music', TEAL, 'teal.fm'], ['artists', TEAL, 'teal.fm'], ['albums', TEAL, 'teal.fm']], 'all three in use: teal.fm’s current collection, each way of counting once')
  ok(both[0].count === 50, 'and its plays alone')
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
  eq(items.map((it) => L.libraryOf({ substrate: it.substrate, value: it.fields })), [null, 'books', 'films', 'coffee', null, null, null, null, null], 'a Books, Films or Coffee suggestion makes that tracker')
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
  eq([first.shown.map((s) => s.key), first.hidden], [['music', 'books', 'films'], 6], 'the first three')
  const picked = A.shownSuggestions(list, { picked: ['app:links'] })
  eq([picked.shown.map((s) => s.key), picked.hidden], [['music', 'books', 'films', 'links'], 5], 'a pick is never folded away')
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
  eq(list.map((s) => A.pastFor(s, now)), ['2026-12-01', 'all', 'all', 'all', '2026-12-01', '2026-12-01', '2026-12-01', '2026-12-01', '2026-12-01'], 'Books, Films and Coffee everything, the rest the day thirty days back')
  eq(A.pastFor(I.IDEAS[0], now), null, 'an ordinary idea has no past to bring in')
  const items = F.seedItemsFor([...list, I.IDEAS[0]], { 'app:music': 'unlisted' }, { now })
  eq(items.map((it) => it.past ?? null), ['2026-12-01', 'all', 'all', 'all', '2026-12-01', '2026-12-01', '2026-12-01', '2026-12-01', '2026-12-01', null], 'first run’s writes carry it')
  ok(items.slice(0, 7).every((it) => it.fields.connection?.connectedAt && it.fields.connection.metric === 'count' && !it.fields.connection.backfilledAt), 'each connected from now, its past not yet marked brought in')
  ok(items.slice(7, 9).every((it) => it.fields.connection?.connectedAt && it.fields.connection.metric === 'distinct' && !it.fields.connection.backfilledAt), 'the two that count new names too')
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

group('New artists and New albums', () => {
  const list = from(FULL)
  const artists = one(FULL, 'artists')
  const albums = one(FULL, 'albums')
  const music = one(FULL, 'music')
  // The same plays, counted another way: the names in them, each the first time it shows up.
  eq(artists.preset.connection, { collection: TEAL, metric: 'distinct', field: 'artists.artistName', dateField: 'playedTime' }, 'artists: each name in a play’s list of artists')
  eq(albums.preset.connection, { collection: TEAL, metric: 'distinct', field: 'releaseName', dateField: 'playedTime' }, 'albums: the release’s name')
  eq([artists.label, artists.preset.unit, artists.preset.icon, albums.label, albums.preset.unit, albums.preset.icon], ['New artists', 'artists', '🎧', 'New albums', 'albums', '💿'], 'their names, units and emoji')
  eq(C.metricTitle(artists.preset.connection), 'How many new ones', 'the form’s own way of counting')
  const old = { [TEAL_OLD]: read(plays(80)) }
  eq([one(old, 'artists').preset.connection.field, one(old, 'albums').preset.connection.field, one(old, 'artists').collection], ['artists.artistName', 'releaseName', TEAL_OLD], 'the older collection keeps them under the same names')
  const rocksky = { [ROCKSKY]: read(scrobbles(90)) }
  eq([one(rocksky, 'artists').preset.connection, one(rocksky, 'albums').preset.connection], [
    { collection: ROCKSKY, metric: 'distinct', field: 'artist', dateField: 'createdAt' },
    { collection: ROCKSKY, metric: 'distinct', field: 'album', dateField: 'createdAt' },
  ], 'Rocksky keeps the artist as one text, and the album beside it')
  eq([one(rocksky, 'artists').description, one(rocksky, 'albums').description], ['2 played in the last 7 days · Rocksky', '1 played in the last 7 days · Rocksky'], 'two artists and one album over ninety scrobbles')
  // The row's figure: the different names played in the window, however many plays.
  eq([music.count, artists.count, albums.count], [300, 9, 4], 'three hundred plays of nine artists and four albums')
  ok(artists.more && albums.more, 'a read that stopped inside the window may have missed some')
  eq(one({ [TEAL]: read(plays(40, { first: 5, gap: 1 })) }, 'artists')?.description, '2 played in the last 7 days · teal.fm', 'only the artists of this week’s two plays')
  eq(one({ [TEAL]: read(plays(12, { first: 10, gap: 1 })) }, 'artists')?.description, '9 played in the last 30 days · teal.fm', 'nothing this week, so the month')
  const duet = { $type: TEAL, trackName: 'd', artists: [{ artistName: 'x' }, { artistName: 'y' }], releaseName: 'R', playedTime: ago(0) }
  eq([one({ [TEAL]: read([duet, { ...duet, playedTime: ago(1) }]) }, 'artists').count, one({ [TEAL]: read([duet, { ...duet, playedTime: ago(1) }]) }, 'albums').count], [2, 1], 'two artists on one play are two, and a second play of them adds none')
  // A play that names no album suggests no albums, and is still a play.
  const bare = Array.from({ length: 5 }, (_, i) => ({ $type: TEAL, trackName: `t${i}`, artists: [{ artistName: 'x' }], playedTime: ago(i) }))
  eq(from({ [TEAL]: read(bare) }).map((s) => s.key), ['music', 'artists'], 'plays with no album name')
  eq(from({ [TEAL]: read(bare.map(({ artists: _, ...r }) => r)) }).map((s) => s.key), ['music'], 'nor artists from plays that name none')
  eq(from({ [TEAL]: read(plays(300, { first: 400, gap: 2 }), true) }), [], 'and old plays imported today still suggest nothing')
  // A music-only account sees all three rows; beside other apps they come last.
  eq(A.shownSuggestions(from({ [TEAL]: read(plays(50)) })), { shown: from({ [TEAL]: read(plays(50)) }), hidden: 0 }, 'three rows, none folded away')
  eq(list.slice(-2).map((s) => s.key), ['artists', 'albums'], 'after what the other apps hold')
  eq(A.pastLine([music, artists, albums]), 'Songs played, New artists and New albums start with your last 30 days.', 'the setup step’s line')

  // What the tracker then counts: a name on the first day it shows up, and never again.
  const heard = [
    { $type: TEAL, artists: [{ artistName: 'x' }], releaseName: 'R1', playedTime: ago(0) },
    { $type: TEAL, artists: [{ artistName: 'x' }, { artistName: 'y' }], releaseName: 'R2', playedTime: ago(1) },
    { $type: TEAL, artists: [{ artistName: 'x' }], releaseName: 'R1', playedTime: ago(2) },
    { $type: TEAL, artists: [{ artistName: 'z' }], releaseName: 'R3', playedTime: ago(45) },
    { $type: TEAL, artists: [{ artistName: 'y' }], releaseName: 'R3', playedTime: ago(50) },
  ]
  const days = (conn, opts) => deriveEntries(heard, cleanConnection(conn), 0, opts).map((d) => [d.value.date, d.value.value])
  eq(days(artists.preset.connection), [['2026-11-11', 1], ['2026-11-16', 1], ['2026-12-29', 1]], 'artists: y, z, then x, each once')
  eq(days(albums.preset.connection), [['2026-11-11', 1], ['2026-12-29', 1], ['2026-12-30', 1]], 'albums: R3, R1, R2')
  // First run brings in thirty days: an artist first heard before them isn't new inside them.
  eq(days(artists.preset.connection, { since: A.pastFor(artists, now) }), [['2026-12-29', 1]], 'y was heard in November, so only x is new this month')

  // What is already counted, each way of counting by itself.
  const t = (uri, connection, rest = {}) => ({ uri, substrate: 'number', value: { name: 'x', connection, ...rest } })
  const songs = t('s', { collection: TEAL, metric: 'count', dateField: 'playedTime' })
  ok(A.trackedSuggestion(music, [songs])?.uri === 's' && A.trackedSuggestion(artists, [songs]) === null && A.trackedSuggestion(albums, [songs]) === null, 'Songs played counts the plays, not the artists or albums in them')
  const mine = t('a', { collection: TEAL_OLD, metric: 'distinct', field: 'artists.artistName', dateField: 'playedTime' })
  ok(A.trackedSuggestion(artists, [mine])?.uri === 'a' && A.trackedSuggestion(albums, [mine]) === null && A.trackedSuggestion(music, [mine]) === null, 'a tracker of new artists, over either of teal.fm’s collections, is New artists alone')
  ok(A.trackedSuggestion(artists, [t('a', { collection: TEAL, metric: 'distinct', field: 'artistName' })])?.uri === 'a', 'one stored with a play’s old artistName too')
  ok(A.trackedSuggestion(artists, [t('a', { collection: ROCKSKY, metric: 'distinct', field: 'artist' })])?.uri === 'a' && A.trackedSuggestion(artists, [t('a', { collection: ROCKSKY, metric: 'distinct', field: 'artists.artistName' })]) === null, 'Rocksky’s by Rocksky’s field')
  ok(A.trackedSuggestion(albums, [t('b', { collection: TEAL, metric: 'distinct', field: 'releaseName' })])?.uri === 'b', 'new albums is New albums')
  ok(A.trackedSuggestion(artists, [t('a', { collection: TEAL, metric: 'distinct', field: 'artists.artistMbId' })]) === null && A.trackedSuggestion(artists, [t('a', { collection: TEAL, metric: 'distinct', field: 'trackName' })]) === null, 'new values of another field are something else')
  ok(A.trackedSuggestion(artists, [t('a', mine.value.connection, { archivedAt: ago(1) })]) === null, 'an archived one doesn’t count')
  // The catalogue's own idea of new artists (More ideas), whatever it is called.
  const idea = { id: 'preset:music-artists', label: PRESETS['music-artists'].name, note: 'counts itself', preset: PRESETS['music-artists'], slot: 'evening', asked: false }
  ok(I.ideaIndex().has(idea.id) && A.trackedSuggestion(artists, [t('a', idea.preset.connection)])?.uri === 'a', 'the tracker that idea makes counts them already')
  // More ideas offers a thing once: the suggestion, which reads the collection the account writes.
  ok(A.sameIdea(artists, idea) && !A.sameIdea(albums, idea) && !A.sameIdea(music, idea), 'it is New artists, under that name or another')
  ok(A.sameIdea(artists, { ...idea, label: 'Discover 100 new artists' }) && !A.sameIdea(artists, { ...idea, label: 'Gigs', preset: { ...idea.preset, connection: undefined } }), 'by what it counts, not only by what it is called')
  ok(A.sameIdea(music, { label: 'songs played' }) && !A.sameIdea(music, I.IDEAS[0]) && !A.sameIdea(I.IDEAS[0], idea) && !A.sameIdea(artists, null), 'a shared name as before, and nothing else')

  // First run's tracker and New tracker's draft.
  const items = F.seedItemsFor([artists, albums], {}, { now })
  eq(items.map((it) => [it.fields.name, it.fields.icon, it.fields.unit, it.fields.color, it.fields.connection.metric, it.fields.connection.field, it.past]), [
    ['New artists', '🎧', 'artists', 'slate', 'distinct', 'artists.artistName', '2026-12-01'],
    ['New albums', '💿', 'albums', 'brick', 'distinct', 'releaseName', '2026-12-01'],
  ], 'first run makes each with its field, starting thirty days back')
  ok(F.alreadyTracking(artists, [mine])?.uri === 'a' && F.alreadyTracking(artists, [songs]) === null, 'first run: already tracked by what counts new artists, not by Songs played')
  const empty = { substrate: 'number', inputMethod: 'value', name: '', icon: '', config: { scale: 0 }, connection: C.editableConnection(null) }
  const d = A.draftWithSuggestion(empty, artists)
  eq([d.name, d.icon, d.config.unit, d.connection.collection, d.connection.metric, d.connection.field, d.connection.dateField], ['New artists', '🎧', 'artists', TEAL, 'distinct', 'artists.artistName', 'playedTime'], 'New tracker’s draft takes the way of counting and the field')
  ok(A.draftMatchesSuggestion(d, artists) && !A.draftMatchesSuggestion(d, music) && !A.draftMatchesSuggestion(d, albums), 'so only its own card reads as picked')
  const d2 = A.draftWithSuggestion(d, albums, artists)
  eq([d2.name, d2.icon, d2.config.unit, d2.connection.field], ['New albums', '💿', 'albums', 'releaseName'], 'another pick replaces it')
  const d3 = A.draftWithSuggestion(d2, music, albums)
  eq([d3.name, d3.config.unit, d3.connection.metric, cleanConnection(d3.connection)], ['Songs played', 'plays', 'count', { collection: TEAL, metric: 'count', dateField: 'playedTime' }], 'and back to plays, the field gone from what is saved')
  eq(cleanConnection(d.connection), cleanConnection(artists.preset.connection), 'saved, it is the connection first run stores')
  ok(!C.connectionBlocker(d.connection), 'and the form has nothing to ask of it')
  ok([artists, albums].every((s) => !EM_DASH.test(JSON.stringify(s))), 'no em dash')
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
