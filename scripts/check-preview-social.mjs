#!/usr/bin/env node
/**
 * check-preview-social — the harness's --social fakes (scripts/preview/):
 * the social fixture's artboard figures (D1, D11, DD5, D12, D13, D15), the
 * fake AppView's PostgREST answers through the real supabase-js query
 * builder (@supabase/postgrest-js, the client src/services/supabase.js
 * wraps), the SQL views it works out (levels, the challenge board,
 * discovery, referrals), its strictness about columns, the other hosts
 * (Bluesky AppView, PLC, PDS), the target shortcuts, the run-wide flags
 * (--first-load, --cold and --preload's lazy screens among them; --pds, the
 * people's PDS failing or held), --goto's wait for the new screen and a
 * step's settle (in a bare browser page; skipped without one), --absent's
 * names and --expect-path's decoded compare, the P6.18 fixture variants
 * (no-trackers, all-archived, reminders-off), the friends' check-in
 * occurrences, nothing dated after `now`, and determinism; and signed out
 * (P6.19, --logged-out): the names (two addresses never one file), the
 * screen keys and the addresses a public page stays at, the BFF's 401s, the
 * fake /oauth/login's round trip with the sign-in's nonce, and the network a
 * visitor reads with the AppView dark.
 *
 * --spaces (spaces.mjs, fixture.mjs#buildSpaceFixture): the fakes speak the
 * October 29 alpha and the Open Social group host as the backend and the
 * data layer call them. The app's own BackendOAuthClient (its agent,
 * readSpace and groupHost), spaceService and spaceStore run against the
 * fake BFF: the probe, the three filtered listings and the unfiltered one
 * refused, a group's members (the owner's list and the published records),
 * the group host's five groups and each one's state, adding the app (added,
 * stuck, forbidden), a board read across members, Join, the refusals, Delete
 * what I wrote, every simplespace call refused and recorded, /spaces/read's
 * one-record form and the failure codes a read names a writer with (a
 * timeout, the call budget, a writer list cut short), and the --spaces
 * words, --groups, the space-entry: shortcut and their file names.
 *
 * The accessibility checks (a11y.mjs, a11y-report.mjs; P7.3): --axe and
 * --focus-walk's optional words, a shot's axe report (WCAG A/AA apart from
 * best practice, the nodes kept, the problem and note lines), the focus
 * walk's lines, and the aggregator on synthetic files (by rule, by screen,
 * the CLI's file); in a bare browser page, the focus walk on a page with
 * every kind of ring and none, a stop under a fixed footer, one off-screen
 * and a focus trap, and axe's colour contrast in both themes with the
 * harness's overlay left out (skipped without a browser or axe-core).
 *
 * The records that must stay hidden (an unlisted tracker, both directions
 * of a block, a closed reply gate) are checked by driving the app's OWN
 * services (src/services/feedService.js, notificationService.js, bundled
 * with esbuild against the fake AppView), so a regression in a read rule
 * fails here, not only in a shot. So is what a stranger (no viewer) reads,
 * and sql/025's reads: the feeds paged on (indexed_at, uri) through a tie,
 * a tracker switched off the profile taking its earlier entries with it,
 * Following read in parts, standings leaders first, a profile's lean week
 * read, and the supporters table's two client columns.
 *
 * `gap` checks set what the app works out, through its own pure code and
 * the queries its hooks send to this fixture (D15's Sleep tile, the
 * Autumn kilometres rank on Friends and Home, D14's head count, DD5's
 * featured card, the Friends cards' check-in heads in D11 and DD5, read off
 * the people's PDS as useFriendsOccurrences reads them, D12's "Start any
 * day"), beside what the artboard draws:
 * `ok` when they agree, else a `gap` line, reported, not failed, since the
 * fix belongs to that screen's owner (or, for D12, to the lexicon).
 * README.md "Known gaps" lists the ones still open.
 *
 * Runs at the artboards' moment in Europe/London, like check-you.
 *
 *   node scripts/check-preview-social.mjs   → exits 0, prints a line per check
 */
import { spawnSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'

if (process.env.CHECK_PREVIEW_SOCIAL_CHILD !== '1') {
  const r = spawnSync(process.execPath, [fileURLToPath(import.meta.url), ...process.argv.slice(2)], {
    stdio: 'inherit',
    env: { ...process.env, CHECK_PREVIEW_SOCIAL_CHILD: '1', TZ: 'Europe/London' },
  })
  process.exit(r.status ?? 1)
}

const { ARTBOARD_NOW, BLOCKED, PREVIEW_DID, buildFixture } = await import('./preview/fixture.mjs')
const S = await import('./preview/socialFixture.mjs')
const A = await import('./preview/appview.mjs')
const { makeSocialNet } = await import('./preview/socialNet.mjs')
const F = await import('./preview/flags.mjs')
const { deriveLeveling, levelingFromXp } = await import('../src/utils/leveling.js')
const { joinedCount, rankRows, standingFor, fmtFor, eyebrowFor, whenWords } = await import('../src/utils/groups.js')
const { PostgrestClient } = await import('@supabase/postgrest-js')
const { canEngage } = await import('../src/utils/engagement.js')
const { remoteReadFailure } = await import('../src/utils/trackerPage.js')
const { trackerTile } = await import('../src/utils/friendsProfile.js')
const { challengeEntries, featuredChallenge, featuredFromDiscovery, featuredKicker, featuredLine, firstName } = await import('../src/utils/friendsGroups.js')
const { CHALLENGE_SUBSTRATES } = await import('../src/utils/challenge.js')
const { rankLine } = await import('../src/utils/homeModel.js')
const { fromStored } = await import('../src/utils/scale.js')
const { occurrenceIndex } = await import('../src/utils/friendsFeed.js')
const { checkinIds, occurrenceCursor, pageFor } = await import('../src/utils/friendsOccurrences.js')
const { existsSync, readFileSync, statSync } = await import('node:fs')

let failed = 0
let passed = 0
let gaps = 0
async function check(name, fn) {
  try {
    await fn()
    passed++
    console.log(`ok    ${name}`)
  } catch (e) {
    failed++
    console.log(`FAIL  ${name}\n      ${e?.message || e}`)
  }
}
function eq(a, b, what = '') {
  const x = JSON.stringify(a)
  const y = JSON.stringify(b)
  if (x !== y) throw new Error(`${what} ${x} !== ${y}`)
}
function ok(cond, what) {
  if (!cond) throw new Error(what)
}
// What the app renders against what the artboard draws: `ok` when they agree,
// else a `gap` line (not a failure; see the header).
async function gap(name, fn) {
  try {
    const { got, want } = await fn()
    if (JSON.stringify(got) === JSON.stringify(want)) {
      passed++
      console.log(`ok    ${name}`)
    } else {
      gaps++
      console.log(`gap   ${name}\n      renders ${JSON.stringify(got)}, the artboard draws ${JSON.stringify(want)}`)
    }
  } catch (e) {
    failed++
    console.log(`FAIL  ${name}\n      ${e?.message || e}`)
  }
}

const now = new Date(ARTBOARD_NOW)
const base = buildFixture(PREVIEW_DID, now)
const social = S.buildSocialFixture(base, now)
const warnings = []
const av = A.buildAppView(social, { warn: (m) => warnings.push(m) })
const did = (key) => social.byKey.get(key).did
const MIRA = did('mira')
const BLOCKED_DIDS = BLOCKED.map((b) => b.did)
const BLOCKER = S.crowdPerson(1299).did // blocked Alex
const ENTRY = 'to.atpota.tracker.entry'
const trackerOf = (person, name) => Object.values(social.repos[did(person)]).flat().find((r) => r.value?.name === name && !r.value?.source)
const miraLead = () => social.repos[MIRA][ENTRY].find((e) => e.value.date === '2026-10-18' && e.value.value === 84)

// The real query builder, its fetch answered by the fake AppView.
const client = new PostgrestClient('http://preview.test/__appview/rest/v1', {
  schema: 'trackerapp',
  fetch: async (url, init = {}) => {
    const headers = {}
    new Headers(init.headers || {}).forEach((v, k) => (headers[k] = v))
    const res = av.handle({ method: init.method || 'GET', url: new URL(url), headers })
    const body = res.status === 204 || (init.method || 'GET') === 'HEAD' ? null : res.body
    return new Response(body, { status: res.status, headers: { 'content-type': res.contentType, ...res.headers } })
  },
})
const from = (t) => client.from(t)

// The app's own services, bundled for Node with the AppView pointed at the
// fake one; their fetches are answered by it and by the other hosts.
const SERVICE_ORIGIN = 'http://preview.test'
const net = makeSocialNet({ directory: social.directory, repos: social.repos, did: PREVIEW_DID, counts: av.followCounts })
const realFetch = globalThis.fetch
// Which fake AppView the app's services read (withAppView swaps in another
// for one check), and every AppView URL they asked for.
let serviceAv = av
const appViewUrls = []
async function withAppView(other, fn) {
  const was = serviceAv
  serviceAv = other
  appViewUrls.length = 0
  try {
    return await fn()
  } finally {
    serviceAv = was
  }
}
globalThis.fetch = async (u, init = {}) => {
  const url = new URL(String(u))
  let res
  if (url.origin === SERVICE_ORIGIN && url.pathname.startsWith(A.APPVIEW_PATH)) {
    const headers = {}
    new Headers(init.headers || {}).forEach((v, k) => (headers[k] = v))
    appViewUrls.push(String(u))
    res = serviceAv.handle({ method: init.method || 'GET', url, headers })
  } else res = net.handle(url, 'fetch')
  if (!res) return realFetch ? new Response('{}', { status: 200, headers: { 'content-type': 'application/json' } }) : null
  const body = res.status === 204 || (init.method || 'GET') === 'HEAD' ? null : res.body
  return new Response(body, { status: res.status, headers: { 'content-type': res.contentType, ...res.headers } })
}
async function bundled(rel) {
  const { build } = await import('esbuild')
  const out = await build({
    entryPoints: [fileURLToPath(new URL(`../${rel}`, import.meta.url))],
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
    jsx: 'automatic',
    logLevel: 'silent',
    define: {
      'import.meta.env': JSON.stringify({ VITE_SUPABASE_URL: `${SERVICE_ORIGIN}${A.APPVIEW_PATH}`, VITE_SUPABASE_ANON_KEY: A.APPVIEW_ANON_KEY }),
      'process.env.NODE_ENV': '"production"',
    },
  })
  return import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
}
const feed = await bundled('src/services/feedService.js')
const notifications = await bundled('src/services/notificationService.js')
const challenges = await bundled('src/services/challengeService.js')

// ------------------------------------------------------------- the fixture

await check("Alex: the AppView level is D16's (4160, Level 9 Committed, 340 to 10); the --social like is left out of it, the local derivation counts it", () => {
  const row = av.views.trackerapp_levels.find((r) => r.did === PREVIEW_DID)
  eq(row.xp, deriveLeveling(base.snapshot).xp, 'the default fixture derivation')
  eq(row.xp, 4160, 'xp')
  const lv = levelingFromXp(row.xp)
  eq([lv.level, lv.title], [9, 'Committed'], 'level')
  eq(row.referrals, 0, 'referrals (no XP the artboard does not show)')
  eq(row.likes, 0, 'likes counted in the view')
  // The trade-off (README): this device's own count has the like (4162), and
  // You shows the higher of the two (useLeveling#levelShown), online too.
  eq(deriveLeveling(social.snapshot).xp, 4162, 'local derivation with the like')
  eq(social.own.map((o) => o.collection).sort(), ['app.bsky.graph.follow', 'app.bsky.graph.follow', 'to.atpota.tracker.like'], 'own records')
  eq((base.records['to.atpota.tracker.like'] || []).length, 0, 'base.records untouched')
  eq(base.snapshot.likes, [], 'base snapshot untouched')
})

await check('parity holds on the variants too (each the SQL sum over the indexed rows)', () => {
  for (const variant of ['evening:done', 'journal', 'depth,legacy-extra', 'connected', 'dashboards']) {
    const b = buildFixture(PREVIEW_DID, now, { variant })
    const v = A.buildAppView(S.buildSocialFixture(b, now))
    eq(v.views.trackerapp_levels.find((r) => r.did === PREVIEW_DID).xp, deriveLeveling(b.snapshot).xp, variant)
  }
})

await check('Autumn kilometres board (D13): Jonas 58.3, Mira 52.0, Alex 47.6, Ana 31.0, Sam 22.4, Tomas 9.8', async () => {
  const autumn = base.snapshot.challenges.find((c) => c.value.name === 'Autumn kilometres')
  const { data, error } = await from('trackerapp_challenge_leaderboard').select('participant_did,participant_handle,total,days_logged,rank_by').eq('challenge_uri', autumn.uri).limit(200)
  eq(error, null, 'error')
  const rows = [...data].sort((a, b) => b.total - a.total).map((r) => [r.participant_handle.split('.')[0], r.total, r.rank_by])
  eq(rows, [['jonasberg', 583, 'total'], ['miraokafor', 520, 'total'], ['alexrivera', 476, 'total'], ['anaruiz', 310, 'total'], ['samlee', 224, 'total'], ['tomaskral', 98, 'total']])
})

await check('time boards (sql/022): Read every day has rows for Mira, Sam and Alex, days logged ranked', () => {
  const read = base.snapshot.challenges.find((c) => c.value.name === 'Read every day')
  const rows = av.views.trackerapp_challenge_leaderboard.filter((r) => r.challenge_uri === read.uri)
  eq(rows.map((r) => r.participant_handle.split('.')[0]).sort(), ['alexrivera', 'miraokafor', 'samlee'])
  ok(rows.every((r) => r.days_logged > 0 && r.total > 0), 'days and seconds')
  eq([...new Set(rows.map((r) => r.rank_by))], [read.value.goal?.type === 'streak' ? 'days_logged' : 'total'], 'rank_by')
  ok(A.BOARD_SUBSTRATES.includes('time'), 'time is summed')
})

await check('an invite-only board counts only its list (sql/020): Sunday long runs', () => {
  const sundays = social.challenges.find((c) => c.value.name === 'Sunday long runs')
  const rows = av.views.trackerapp_challenge_leaderboard.filter((r) => r.challenge_uri === sundays.uri)
  ok(rows.length >= 2 && rows.every((r) => sundays.value.allowlist.includes(r.participant_did)), `rows ${rows.length}`)
  ok(!av.views.trackerapp_tracker_discovery.some((r) => r.uri === sundays.uri), 'not in discovery')
})

await check('Mira (D15): 212 followers, 180 following, Level 14 Dedicated, no supporter chip (Priya has it), her own bio', async () => {
  const followers = await from('trackerapp_follow_records').select('*', { count: 'exact', head: true }).eq('subject_did', MIRA)
  const following = await from('trackerapp_follow_records').select('*', { count: 'exact', head: true }).eq('did', MIRA)
  eq([followers.count, following.count, followers.data], [212, 180, null])
  const { data } = await from('trackerapp_levels').select('did,handle,xp,equipped_badge').eq('did', MIRA).maybeSingle()
  const lv = levelingFromXp(data.xp)
  eq([lv.level, lv.title, data.equipped_badge], [14, 'Dedicated', 'onFire'])
  const sup = await from('trackerapp_supporters').select('did').eq('status', 'active').in('did', [MIRA, did('jonas'), did('priya'), PREVIEW_DID])
  eq(sup.data.map((r) => r.did), [did('priya')], 'active supporters (Jonas cancelled)')
  eq([...(await feed.loadSupporterSet([MIRA, did('priya')]))], [did('priya')], "the app's supporter read")
  const profile = social.repos[MIRA]['to.atpota.tracker.profile'][0].value
  eq(profile.description, 'Runner, slow gardener, reads on the bus.')
})

await check("Mira this week, the fixture's side of D15: Run 32.1 km, Reading 5h 05m, the chard note last, five nights of Sleep averaging 7h 20m", () => {
  const mon = '2026-10-12'
  const entries = social.repos[MIRA]['to.atpota.tracker.entry'].map((e) => e.value)
  const tracker = (name) => Object.values(social.repos[MIRA]).flat().find((r) => r.value?.name === name).uri
  const week = (name) => entries.filter((e) => e.tracker === tracker(name) && e.date >= mon)
  eq(week('Run').reduce((a, e) => a + e.value, 0), 321, 'run')
  eq(week('Reading').reduce((a, e) => a + e.value, 0) / 60, 305, 'reading minutes')
  const notes = entries.filter((e) => e.tracker === tracker('Garden log')).sort((a, b) => a.createdAt.localeCompare(b.createdAt))
  eq(notes.at(-1).note, 'Picked chard. Last of the tomatoes are on the sill.')
  const sleep = week('Sleep')
  eq(sleep.reduce((a, e) => a + e.value, 0) / sleep.length / 60, 440, 'sleep minutes a night')
})

await gap("D15 Mira's Sleep tile: '7h 20m · average this week' (a mean goal; friendsProfile.trackerTile)", () => {
  const row = av.views.trackerapp_tracker_discovery.find((r) => r.did === MIRA && r.name === 'Sleep')
  const entries = social.repos[MIRA][ENTRY].filter((e) => e.value.tracker === row.uri).map((e) => ({ uri: e.uri, value: e.value }))
  const tile = trackerTile(row, entries, now)
  return { got: [tile.value, tile.note], want: ['7h 20m', 'average this week'] }
})

// The board every surface reads (hooks/useChallengeBoard over
// useChallengeStandings' query), ranked and worded by the app's own utils.
const autumn = base.snapshot.challenges.find((c) => c.value.name === 'Autumn kilometres')
const personOf = (d) => [...social.directory.values()].find((p) => p.did === d) || null
async function publicBoard(challenge) {
  const v = challenge.value
  const { data } = await from('trackerapp_challenge_leaderboard').select('participant_did,participant_handle,total,days_logged,rank_by').eq('challenge_uri', challenge.uri).limit(200)
  const rows = data.map((r) => ({ id: r.participant_did, did: r.participant_did, current: fromStored(Number(r.total) || 0, v.template?.scale || 0), you: r.participant_did === PREVIEW_DID }))
  return rankRows(rows, v)
}

await gap("D11, DD5: Autumn kilometres card and rail row '3rd of 6'; DD1's rail top three and '4.4 km to 2nd.' (GroupsStrip, HomeChallenge, via useChallengeBoard)", async () => {
  const v = autumn.value
  const ranked = await publicBoard(autumn)
  const st = standingFor({ v, board: ranked.length > 1 ? ranked : null })
  const top = ranked.slice(0, 3).map((r) => [r.rank, r.you ? 'You' : personOf(r.did)?.displayName, fmtFor(v, 'reach')(r.current)])
  const gapLine = rankLine(ranked, v, fmtFor(v, 'reach'), 'km')
  return {
    got: [`${st.strong} ${st.rest}`, top, gapLine],
    want: ['3rd of 6', [[1, 'Jonas Berg', '58.3'], [2, 'Mira Okafor', '52.0'], [3, 'You', '47.6']], '4.4 km to 2nd.'],
  }
})

await gap("D14: '100 km in November' reads 'Public challenge · 214 people' from the participant count; its board is empty before 1 November (Challenge.jsx, useChallengePeople)", async () => {
  const nov = social.challenges.find((c) => c.value.name === '100 km in November')
  const people = await from('trackerapp_challenge_participant_records').select('challenge_uri', { count: 'exact', head: true }).eq('challenge_uri', nov.uri)
  const board = await from('trackerapp_challenge_leaderboard').select('participant_did').eq('challenge_uri', nov.uri)
  return { got: [eyebrowFor({ visibility: nov.value.visibility, count: people.count }), board.data.length], want: ['Public challenge · 214 people', 0] }
})

await gap("DD5's featured rail card: 'Public challenge · starts Sunday 1 November', '100 km in November', '214 people in, including Jonas' (useFeaturedChallenge)", async () => {
  // As the hook reads it: none of Alex's own is upcoming, so the AppView's
  // open challenges (useChallengeDiscovery's queries and filter), the first
  // still to start, its count, and the first person Alex follows who is in.
  const entries = challengeEntries({ challenges: base.snapshot.challenges, participations: base.snapshot.participations, now })
  ok(!featuredChallenge(entries), "none of Alex's own")
  const mine = new Set(entries.map((e) => e.uri))
  const blocked = new Set([...BLOCKED_DIDS, BLOCKER])
  const up = await from('trackerapp_challenge_records').select('uri,did,handle,name,start_date,end_date,visibility,record').eq('visibility', 'public').gt('start_date', now.toISOString()).order('start_date', { ascending: true }).limit(24)
  const open = up.data.filter((r) => {
    const v = r.record || {}
    const allow = Array.isArray(v.allowlist) ? v.allowlist : []
    return !mine.has(r.uri) && !blocked.has(r.did) && CHALLENGE_SUBSTRATES.includes(v.substrate) && (!allow.length || allow.includes(PREVIEW_DID))
  })
  const items = await Promise.all(
    open.slice(0, 3).map(async (r) => ({ uri: r.uri, did: r.did, value: r.record, joined: (await from('trackerapp_challenge_participant_records').select('challenge_uri', { count: 'exact', head: true }).eq('challenge_uri', r.uri)).count })),
  )
  const found = featuredFromDiscovery(items, now)
  const follows = base.snapshot.follows.map((f) => f.value.subject)
  const inIt = await from('trackerapp_challenge_participant_records').select('did,created_at').eq('challenge_uri', found.uri).in('did', follows).order('created_at', { ascending: true }).limit(1)
  const entry = { ...found, including: firstName(personOf(inIt.data[0]?.did)) }
  return {
    got: [featuredKicker(entry, 'en-GB'), entry.name, featuredLine(entry)],
    want: ['Public challenge · starts Sunday 1 November', '100 km in November', '214 people in, including Jonas'],
  }
})

await check("the featured card's words and pick: one person, no count (the description), a first name or a handle; only a challenge still to start", () => {
  const entry = (people, including = '') => ({ challenge: { value: { description: 'Reach 100 km.' } }, people, including })
  eq([featuredLine(entry(1)), featuredLine(entry(1204, 'Jonas')), featuredLine(entry(0)), featuredLine(null)], ['1 person in', '1,204 people in, including Jonas', 'Reach 100 km.', ''])
  eq([firstName({ displayName: 'Jonas Berg' }), firstName({ handle: 'tk.bsky.social' }), firstName({})], ['Jonas', '@tk.bsky.social', ''])
  const glasses = social.challenges.find((c) => c.value.name === '8 glasses, 30 days')
  eq(featuredFromDiscovery([{ uri: glasses.uri, value: glasses.value, joined: 1204 }], now), null, 'a running one is not featured')
})

// A data-model gap, not a screen's: the challenge lexicon requires a start
// and an end, so D12's rolling "Start any day" has no record to say it; the
// fixture runs 8 glasses, 30 days to 31 December instead.
await gap("D12: 8 glasses, 30 days 'Start any day' (the lexicon has no rolling window; Groups' whenWords)", () => {
  const glasses = social.challenges.find((c) => c.value.name === '8 glasses, 30 days')
  return { got: whenWords(glasses.value, now), want: 'Start any day' }
})

await check('today (D1, D11, DD5): Mira 20:06 to 20:12, Sam 19:10 to 19:15, Jonas 07:30 to 07:40, nobody else followed', async () => {
  const followees = base.snapshot.follows.map((f) => f.value.subject)
  const { data } = await from('trackerapp_entry_records')
    .select('*')
    .eq('visibility', 'public')
    .or('backfill.is.null,backfill.eq.false')
    .in('did', followees)
    .gte('entry_date', '2026-10-17')
    .order('indexed_at', { ascending: false })
    .limit(40)
  const today = data.filter((e) => e.created_at.startsWith('2026-10-18'))
  const hhmm = (iso) => new Date(iso).toLocaleTimeString('en-GB', { hour: '2-digit', minute: '2-digit' })
  const by = (k) => today.filter((e) => e.did === did(k)).map((e) => hhmm(e.created_at))
  eq(by('mira'), ['20:12', '20:10', '20:08', '20:06'], 'mira')
  eq(by('sam'), ['19:15', '19:10'], 'sam')
  eq(by('jonas'), ['07:40', '07:35', '07:30'], 'jonas')
  const run = today.find((e) => e.did === MIRA && e.tracker_kind === 'number' && e.value === 84)
  eq(run.note, 'Canal loop, finally dry.')
  const jonasSleep = today.find((e) => e.did === did('jonas') && e.tracker_kind === 'time')
  eq([jonasSleep.value, jonasSleep.entry_date], [410 * 60, '2026-10-17'], 'sleep 6h 50m, its day the night it started')
})

await check("Mira's lead (D11, DD5): 3 likes, Alex's among them (the filled heart), Sam's reply; blocked-one's like and reply hidden", async () => {
  const lead = miraLead()
  const likes = await from('trackerapp_like_records').select('did').eq('subject', lead.uri)
  eq(likes.data.map((l) => l.did).sort(), [did('jonas'), did('sam'), PREVIEW_DID, BLOCKED_DIDS[0]].sort(), 'indexed likes')
  const e = await feed.loadEngagement(lead.uri, PREVIEW_DID, BLOCKED_DIDS)
  eq([e.likeCount, e.likedByMe], [3, true], 'the thread (loadEngagement)')
  eq(e.comments.map((c) => [c.handle, c.text]), [['samlee.bsky.social', 'Dry at last. Same loop tomorrow?']], 'replies')
  // Alex's like is in the live repo and the cold paint too.
  eq(social.snapshot.likes.map((l) => l.value.subject), [lead.uri], 'snapshot likes')
  ok(social.repos[PREVIEW_DID]['to.atpota.tracker.like'].some((l) => l.value.subject === lead.uri), "Alex's repo")
})

await check('Starting soon (D12, D14): 100 km in November, 214 joined (Jonas too); 8 glasses, 30 days, 1.2k', async () => {
  const nowIso = now.toISOString()
  const up = await from('trackerapp_challenge_records').select('uri,did,handle,name,start_date,end_date,visibility,record').eq('visibility', 'public').gt('start_date', nowIso).order('start_date', { ascending: true }).limit(24)
  const running = await from('trackerapp_challenge_records').select('uri,name').eq('visibility', 'public').lte('start_date', nowIso).gte('end_date', nowIso).order('start_date', { ascending: false }).limit(24)
  eq(up.data.map((r) => r.name), ['100 km in November'])
  ok(running.data.some((r) => r.name === '8 glasses, 30 days'), 'running: 8 glasses')
  const count = async (name) => (await from('trackerapp_challenge_participant_records').select('challenge_uri', { count: 'exact', head: true }).eq('challenge_uri', social.challenges.find((c) => c.value.name === name).uri)).count
  eq([await count('100 km in November'), joinedCount(await count('8 glasses, 30 days'))], [214, '1.2k'])
  const nov = social.challenges.find((c) => c.value.name === '100 km in November')
  ok(av.tables.get('trackerapp_challenge_participant_records').some((p) => p.challenge_uri === nov.uri && p.did === did('jonas')), 'Jonas is in')
})

await check("Alex's notifications (the app's read): a like, a reply, a follow, an invite, joins; 5 new since last night, none from a blocked account", async () => {
  const { ok: read, items } = await notifications.loadNotificationsResult(PREVIEW_DID, 50, BLOCKED_DIDS)
  ok(read, 'read ok')
  const types = new Set(items.map((n) => n.type))
  for (const t of ['like', 'comment', 'follow', 'challenge_invite', 'challenge_join']) ok(types.has(t), `has ${t}`)
  const fresh = items.filter((n) => Date.parse(n.indexed_at) > social.notifSeen)
  eq(fresh.length, 5, 'new')
  ok(items.length > fresh.length, 'some read')
  ok(new Set(items.map((n) => n.indexed_at.slice(0, 10))).size >= 4, 'several days')
  ok(items.every((n) => n.actor_did !== PREVIEW_DID), 'no self-notifications')
  ok(items.every((n) => !BLOCKED_DIDS.includes(n.actor_did) && n.actor_did !== BLOCKER), 'no blocked actor')
  eq(items.find((n) => n.type === 'challenge_invite').record, { name: 'Sunday long runs' })
  // The table itself holds blocked-one's follow: the read rule is what hides it.
  const { data } = await from('trackerapp_notifications').select('actor_did,type').eq('recipient_did', PREVIEW_DID)
  ok(data.some((n) => n.actor_did === BLOCKED_DIDS[0] && n.type === 'follow'), "blocked-one's follow is indexed")
})

await check('blocks both ways: Alex blocked two, one crowd account blocked Alex; the exclusion set has all three', async () => {
  const { data } = await from('trackerapp_block_records').select('did,subject_did').or(`did.eq.${PREVIEW_DID},subject_did.eq.${PREVIEW_DID}`)
  eq(data.length, 3)
  eq([...(await feed.loadBlockExclusion(PREVIEW_DID, []))].sort(), [...BLOCKED_DIDS, BLOCKER].sort())
})

await check("HIDDEN: All, Following and Mira's profile never show her unlisted Mood, blocked-one or the account that blocked Alex", async () => {
  const mood = trackerOf('mira', 'Mood')
  ok(mood && mood.value.visibility === 'unlisted', 'Mira has an unlisted Mood')
  const tonight = social.repos[MIRA][ENTRY].find((e) => e.value.tracker === mood.uri && e.value.date === '2026-10-18')
  eq(tonight.value.createdAt.slice(11, 16), '19:11', "rated inside her card's window (20:11 local)")
  const hidden = (items) => items.filter((i) => i.trackerUri === mood.uri || i.actorDid === BLOCKED_DIDS[0] || i.actorDid === BLOCKER)
  const all = await feed.loadGlobalFeed({ viewerDid: PREVIEW_DID, blockedDids: BLOCKED_DIDS, limit: 60 })
  ok(all.some((i) => i.uri === miraLead().uri), "All has Mira's lead")
  eq(hidden(all).map((i) => `${i.actorHandle} ${i.name}`), [], 'All')
  const following = await feed.loadFollowingFeed({ did: PREVIEW_DID, blockedDids: BLOCKED_DIDS, limit: 60 })
  ok(following.items.length > 0, 'Following has rows')
  eq(hidden(following.items).map((i) => i.name), [], 'Following')
  const hers = await feed.loadUserFeed({ did: MIRA, viewerDid: PREVIEW_DID, blockedDids: BLOCKED_DIDS, limit: 60 })
  eq(hidden(hers).map((i) => i.name), [], "Mira's activity")
  eq((await feed.loadPublicTrackers(MIRA)).filter((t) => t.name === 'Mood'), [], "Mira's trackers")
  eq(await feed.loadUserFeed({ did: BLOCKER, viewerDid: PREVIEW_DID, blockedDids: BLOCKED_DIDS }), [], "the blocker's profile")
  // …and they are there to hide: the table holds every one of them.
  const { data } = await from('trackerapp_entry_records').select('did,tracker_uri,visibility').or(`tracker_uri.eq.${mood.uri},did.eq.${BLOCKED_DIDS[0]},did.eq.${BLOCKER}`)
  eq([...new Set(data.map((e) => `${e.did === MIRA ? 'mira' : e.did === BLOCKER ? 'blocker' : 'blocked-one'} ${e.visibility}`))].sort(), ['blocked-one public', 'blocker public', 'mira unlisted'])
})

// The review's AppView fixes (sql/025 and the reads over it).
await check('feeds page on (indexed_at, uri): a page boundary inside a tie loses nothing, Show older to the end sees every row once', async () => {
  // A backfill or a fast catch-up stamps a whole batch in one transaction:
  // give every public entry one of three instants.
  const tied = A.buildAppView(S.buildSocialFixture(base, now), { warn: (m) => warnings.push(m) })
  const stamps = ['2026-10-18T10:00:00.000Z', '2026-10-17T10:00:00.000Z', '2026-10-16T10:00:00.000Z']
  tied.tables.get('trackerapp_entry_records').forEach((e, i) => (e.indexed_at = stamps[i % 3]))
  await withAppView(tied, async () => {
    const all = await feed.loadGlobalFeed({ viewerDid: PREVIEW_DID, blockedDids: BLOCKED_DIDS, limit: 1000 })
    ok(all.length > 60, `rows ${all.length}`)
    const seen = []
    let before = null
    for (let i = 0; i < 200; i++) {
      const page = await feed.loadGlobalFeed({ viewerDid: PREVIEW_DID, blockedDids: BLOCKED_DIDS, limit: 7, before })
      seen.push(...page.map((x) => x.id))
      if (page.length < 7) break
      before = page[page.length - 1].cursor
      ok(typeof before === 'string' && before.includes('|'), `a cursor: ${before}`)
    }
    eq(seen.length, new Set(seen).size, 'no row twice')
    eq([...seen].sort(), all.map((x) => x.id).sort(), 'every row')
    // A bare indexed_at (an older caller) still pages, strictly older.
    const older = await feed.loadGlobalFeed({ viewerDid: PREVIEW_DID, blockedDids: BLOCKED_DIDS, limit: 1000, before: stamps[0] })
    ok(older.length > 0 && older.every((x) => x.indexedAt !== stamps[0]), 'bare timestamp')
    // The profile feed pages the same way.
    const hers = await feed.loadUserFeed({ did: MIRA, viewerDid: PREVIEW_DID, blockedDids: BLOCKED_DIDS, limit: 1000 })
    const paged = []
    before = null
    for (let i = 0; i < 200; i++) {
      const page = await feed.loadUserFeed({ did: MIRA, viewerDid: PREVIEW_DID, blockedDids: BLOCKED_DIDS, limit: 5, before })
      paged.push(...page.map((x) => x.id))
      if (page.length < 5) break
      before = page[page.length - 1].cursor
    }
    eq(paged, hers.map((x) => x.id), "Mira's, in order")
  })
})

await check("a tracker switched to Off your profile takes its earlier public entries off All, Following and the profile", async () => {
  const sf = S.buildSocialFixture(base, now)
  const run = Object.values(sf.repos[MIRA]).flat().find((r) => r.value?.name === 'Run' && !r.value?.source)
  ok(run && run.value.visibility === 'public', 'Mira has a public Run')
  const entries = sf.repos[MIRA][ENTRY].filter((e) => e.value.tracker === run.uri)
  ok(entries.length > 0 && entries.every((e) => e.value.visibility === 'public'), 'its entries were stamped public')
  run.value = { ...run.value, visibility: 'unlisted' }
  const flipped = A.buildAppView(sf, { warn: (m) => warnings.push(m) })
  await withAppView(flipped, async () => {
    const runs = (items) => items.filter((i) => i.trackerUri === run.uri)
    eq(runs(await feed.loadGlobalFeed({ viewerDid: PREVIEW_DID, blockedDids: BLOCKED_DIDS, limit: 1000 })).length, 0, 'All')
    eq(runs((await feed.loadFollowingFeed({ did: PREVIEW_DID, blockedDids: BLOCKED_DIDS, limit: 1000 })).items).length, 0, 'Following')
    eq(runs(await feed.loadUserFeed({ did: MIRA, viewerDid: null, blockedDids: [], limit: 1000 })).length, 0, 'her profile')
    eq(Object.keys((await feed.loadUserWeek({ did: MIRA, from: '2026-10-12' })).items.reduce((m, i) => ({ ...m, [i.trackerUri]: 1 }), {})).includes(run.uri), false, 'her week')
  })
  // …and before the switch they are there.
  ok((await feed.loadUserFeed({ did: MIRA, viewerDid: null, blockedDids: [], limit: 1000 })).some((i) => i.trackerUri === run.uri), 'shown while public')
})

await check('Following reads a long follow list in parts of 100 (every URL under 8 KB), the same rows as one read', async () => {
  const followees = [...new Set([...(social.repos[PREVIEW_DID]?.['to.atpota.tracker.follow'] || []).map((f) => f.value.subject), ...Array.from({ length: 420 }, (_, i) => S.crowdPerson(i).did)])]
  ok(followees.length > 300, `followees ${followees.length}`)
  const long = await withAppView(av, async () => {
    const r = await feed.loadFollowingFeed({ did: PREVIEW_DID, followees, blockedDids: BLOCKED_DIDS, limit: 40 })
    const reads = appViewUrls.filter((u) => u.includes('/trackerapp_feed_entries?'))
    const parts = Math.ceil(r.followingCount / feed.FOLLOW_CHUNK)
    if (feed.URI_CHUNK) {
      // Each part answers its newest keys only; then the page's own rows
      // are read whole by URI (feedService#followingRows: two passes at most).
      const keyReads = reads.filter((u) => /select=uri%2Cindexed_at|select=uri,indexed_at/.test(u))
      const rowReads = reads.filter((u) => /[?&]uri=in\./.test(u))
      eq(keyReads.length, parts, 'one key read per part')
      ok(rowReads.length >= Math.ceil(40 / feed.URI_CHUNK) && rowReads.length <= 2 * Math.ceil(40 / feed.URI_CHUNK), `the page's rows read whole by URI: ${rowReads.length}`)
      eq(keyReads.length + rowReads.length, reads.length, 'nothing else')
    } else eq(reads.length, parts, 'reads')
    ok(reads.every((u) => u.length < 8192), `longest ${Math.max(...reads.map((u) => u.length))}`)
    return r
  })
  eq(long.items.length, 40, 'a full page')
  // The same newest 40 as filtering one big read by hand.
  const blocked = await feed.loadBlockExclusion(PREVIEW_DID, BLOCKED_DIDS)
  const want = av.views.trackerapp_feed_entries
    .filter((e) => e.backfill === false && followees.includes(e.did) && !blocked.has(e.did))
    .sort((a, b) => Date.parse(b.indexed_at) - Date.parse(a.indexed_at) || (a.uri < b.uri ? 1 : -1))
    .slice(0, 40)
    .map((e) => e.uri)
  eq(long.items.map((i) => i.id), want, 'newest first, merged')
  // And the next page carries on from the cursor.
  const next = await feed.loadFollowingFeed({ did: PREVIEW_DID, followees, blockedDids: BLOCKED_DIDS, limit: 40, before: long.items.at(-1).cursor })
  ok(next.items.length > 0 && !next.items.some((i) => want.includes(i.id)), 'page two')
})

await check('challenge standings come leaders first by the board measure (score), so a cut-off board keeps its top', async () => {
  const autumn = base.snapshot.challenges.find((c) => c.value.name === 'Autumn kilometres')
  const top = await challenges.loadChallengeStandings(autumn.uri, { limit: 2 })
  eq(top.rows.map((r) => [r.participant_handle.split('.')[0], r.total]), [['jonasberg', 583], ['miraokafor', 520]])
  const read = base.snapshot.challenges.find((c) => c.value.name === 'Read every day')
  const rows = (await challenges.loadChallengeStandings(read.uri)).rows
  const measure = rows[0]?.rank_by === 'days_logged' ? 'days_logged' : 'total'
  ok(rows.length > 1, 'rows')
  ok(rows.every((r, i) => i === 0 || Number(rows[i - 1][measure]) >= Number(r[measure])), `ordered by ${measure}`)
})

await check("a profile's week is one lean read (blocks, then the entries dated Monday on), the same figures as paging the feed", async () => {
  const mon = '2026-10-12'
  const lean = await withAppView(av, async () => {
    const r = await feed.loadUserWeek({ did: MIRA, from: mon, viewerDid: PREVIEW_DID, blockedDids: BLOCKED_DIDS })
    eq(appViewUrls.map((u) => new URL(u).pathname.split('/').pop()), ['trackerapp_block_records', 'trackerapp_feed_entries'], 'requests')
    return r
  })
  eq(lean.partial, false, 'whole')
  const paged = (await feed.loadUserFeed({ did: MIRA, viewerDid: PREVIEW_DID, blockedDids: BLOCKED_DIDS, limit: 1000 })).filter((i) => i.date >= mon)
  const key = (i) => `${i.trackerUri}|${i.date}|${i.value}|${i.note}`
  eq(lean.items.map(key).sort(), paged.map(key).sort(), 'the same entries')
  const run = trackerOf('mira', 'Run')
  eq(lean.items.filter((i) => i.trackerUri === run.uri).reduce((a, i) => a + i.value, 0), 321, 'Run 32.1 km')
  eq((await feed.loadUserWeek({ did: MIRA, from: mon, limit: 3 })).partial, true, 'a capped read says partial')
  eq((await feed.loadUserWeek({ did: BLOCKER, from: mon, viewerDid: PREVIEW_DID, blockedDids: BLOCKED_DIDS })).items, [], 'a blocked pair')
})

await check('supporters: a client reads did and status of the active rows only (sql/025); `*` and the Stripe ids are refused', async () => {
  const badge = await from('trackerapp_supporters').select('did,status')
  ok(badge.data.length > 0 && badge.data.every((r) => r.status === 'active' && Object.keys(r).sort().join() === 'did,status'), JSON.stringify(badge.data))
  // The app's own read (supporterService, feedService), as it sends it.
  const mine = await feed.loadSupporterSet(badge.data.map((r) => r.did))
  eq(mine.size, badge.data.length, 'loadSupporterSet')
  // Column privileges: naming anything else, `*` too, is permission denied.
  for (const cols of ['*', 'did,stripe_customer', 'handle']) {
    const res = await from('trackerapp_supporters').select(cols)
    eq([res.status, res.error?.code], [401, '42501'], cols)
  }
})

// A stranger (signed out, P6.19): no viewer, so nobody's blocks are theirs.
// What a public page reads, through the app's own services: Mira's
// check-ins without her unlisted Mood, and her lead's every like and reply
// (blocked-one's among them: Alex's blocks are not the stranger's), none of
// them the viewer's.
await check("a stranger (no viewer): Mira's check-ins without Mood; her lead's 4 likes and 2 replies, none liked by them; no blocks, no follow edges", async () => {
  const mood = trackerOf('mira', 'Mood')
  const hers = await feed.loadUserFeed({ did: MIRA, viewerDid: null, blockedDids: [], limit: 60 })
  ok(hers.some((i) => i.uri === miraLead().uri), "her lead is there")
  eq(hers.filter((i) => i.trackerUri === mood.uri).map((i) => i.name), [], 'no Mood')
  const e = await feed.loadEngagement(miraLead().uri, null, [])
  eq([e.likeCount, e.likedByMe], [4, false], 'likes')
  eq(e.comments.map((c) => c.text).sort(), ['Dry at last. Same loop tomorrow?', 'Saw you on the canal.'], 'replies')
  eq([...(await feed.loadBlockExclusion(null, []))], [], 'block exclusion')
  eq(await feed.loadRelationship(null, MIRA), { viewerFollowsOwner: null, ownerFollowsViewer: null }, 'relationship')
  eq((await feed.loadPublicTrackers(MIRA)).filter((t) => t.name === 'Mood'), [], 'her trackers')
})

await check("HIDDEN rule, other way: Sam's unlisted Run still counts on Autumn kilometres (enrolment is the grant)", async () => {
  const run = trackerOf('sam', 'Run')
  eq(run.value.visibility, 'unlisted', 'unlisted')
  const autumn = base.snapshot.challenges.find((c) => c.value.name === 'Autumn kilometres')
  const { data } = await from('trackerapp_challenge_leaderboard').select('participant_did,total').eq('challenge_uri', autumn.uri).eq('participant_did', did('sam'))
  eq(data, [{ participant_did: did('sam'), total: 224 }])
  eq((await feed.loadPublicTrackers(did('sam'))).filter((t) => t.name === 'Run'), [], 'off his profile')
})

await check("reply gates: Ben takes replies only from people he follows and doesn't follow Alex; Ana does, Tomas only from his followers", async () => {
  const gate = async (who, name) => {
    const t = trackerOf(who, name)
    const rel = await feed.loadRelationship(PREVIEW_DID, did(who))
    return canEngage({ ownerDid: did(who), viewerDid: PREVIEW_DID, mode: t.value.engagement, rel })
  }
  eq([await gate('ben', 'Guitar practice'), await gate('ana', 'Run'), await gate('tomas', 'Run')], [false, true, false])
})

await check("Mira's people pages, newest first: the named people before the crowd; crowd neighbours never share a surname", async () => {
  const followers = await feed.loadFollowerDids(MIRA, 300)
  eq(followers.length, 212, 'followers')
  const first = followers.slice(0, 6)
  for (const k of ['jonas', 'sam', 'ana', 'priya']) ok(first.includes(did(k)), `${k} on the first screen`)
  const crowd = Array.from({ length: S.CROWD_SIZE }, (_, i) => S.crowdPerson(i))
  eq(new Set(crowd.map((p) => p.handle)).size, S.CROWD_SIZE, 'unique handles')
  ok(crowd.every((p, i) => i === 0 || p.displayName.split(' ')[1] !== crowd[i - 1].displayName.split(' ')[1]), 'neighbours differ')
})

await check('discovery: public, not archived, save counts, nobody’s unlisted copies', async () => {
  const { data } = await from('trackerapp_tracker_discovery').select('uri,did,handle,kind,name,description,icon,unit,save_count,created_at,record').order('save_count', { ascending: false }).order('created_at', { ascending: false }).limit(60)
  ok(data.every((r) => r.record.visibility === 'public'), 'all public')
  eq([data[0].handle, data[0].name, data[0].save_count], ['jonasberg.bsky.social', 'Run', 31])
  const time = await from('trackerapp_tracker_discovery').select('name').eq('kind', 'time').ilike('name', '%read%')
  eq(time.data.map((r) => r.name).sort(), ['Reading', 'Reading', 'Reading'])
  ok(!data.some((r) => r.did === did('sam') && r.name === 'Run'), "Sam's unlisted Run")
  const mine = await from('trackerapp_tracker_discovery').select('uri,did,handle,kind,name,description,icon,unit,save_count,created_at,record').eq('did', MIRA).order('created_at', { ascending: false }).limit(30)
  eq(mine.data.map((r) => r.name).slice(0, 4), ['Run', 'Garden log', 'Sleep', 'Reading'], "D15's tile order")
})

await check('referrals: Mira 5, Jonas 2, Alex none', async () => {
  const { data } = await from('trackerapp_referrals').select('referrer_did,handle,referrals').order('referrals', { ascending: false }).limit(25)
  eq(data.map((r) => [r.handle, r.referrals]), [['miraokafor.bsky.social', 5], ['jonasberg.bsky.social', 2]])
  const mineRow = await from('trackerapp_referrals').select('referrals').eq('referrer_did', PREVIEW_DID).maybeSingle()
  eq([mineRow.data, mineRow.error], [null, null])
})

await check('leaderboard order: Jonas, Mira, Priya, Ana, then Alex', async () => {
  const { data } = await from('trackerapp_levels').select('did,handle,xp,equipped_badge').order('xp', { ascending: false }).limit(50)
  eq(data.slice(0, 5).map((r) => r.handle.split('.')[0]), ['jonasberg', 'miraokafor', 'priyanair', 'anaruiz', 'alexrivera'])
  eq(data.length, 50)
})

// --------------------------------------------------------------- PostgREST

await check('PostgREST: not.in, nested or/and, is, ilike, order with nulls, offset and Range, count, the object Accept', async () => {
  const rows = [
    { id: 1, a: 'x', n: 3, b: null, t: '2026-10-01T10:00:00.000Z', j: { k: 'v' } },
    { id: 2, a: 'y', n: 1, b: true, t: '2026-10-02T10:00:00.000Z', j: { k: 'w' } },
    { id: 3, a: 'x,y', n: 2, b: false, t: '2026-10-03T10:00:00.000Z', j: null },
  ]
  const q = (qs, headers = {}) => A.runQuery(rows, new URLSearchParams(qs), headers).rows.map((r) => r.id)
  eq(q('id=not.in.(1,2)'), [3])
  eq(q('a=in.("x,y",x)'), [1, 3])
  eq(q('or=(n.gte.3,and(b.is.false,a.like.x*))'), [1, 3])
  eq(q('not.or=(n.eq.1,n.eq.2)'), [1])
  eq(q('b=is.null'), [1])
  eq(q('b=not.is.null'), [2, 3])
  eq(q('b=neq.true'), [3], 'NULL never compares')
  eq(q('a=ilike.X'), [1])
  eq(q('t=lt.2026-10-02T12:00:00%2B00:00&order=t.desc'), [2, 1])
  eq(q('order=b.asc'), [3, 2, 1], 'nulls last ascending')
  eq(q('order=b.desc'), [1, 2, 3], 'nulls first descending')
  eq(q('order=b.desc.nullslast,id.asc'), [2, 3, 1])
  eq(q('j->>k=eq.w'), [2])
  eq(q('order=id.asc&offset=1&limit=1'), [2])
  eq(q('order=id.asc', { range: '1-2' }), [2, 3])
  eq(A.runQuery(rows, new URLSearchParams('select=id,kk:j->>k,x(*)')).rows[0], { id: 1, kk: 'v', x: null })
  const one = await from('trackerapp_levels').select('did').eq('did', MIRA).single()
  eq(one.data, { did: MIRA })
  const none = await from('trackerapp_levels').select('did').eq('did', 'did:plc:nobody').single()
  eq(none.status, 406)
  const unknown = await from('trackerapp_no_such_view').select('*')
  eq([unknown.data, unknown.error], [[], null])
  const rpc = await client.rpc('trackerapp_anything', {})
  eq(rpc.data, [])
})

await check('PostgREST is strict about columns: an unknown one in a select, filter or order is 400 42703, reported; the SQL-only ones (unit, scale) answer', async () => {
  warnings.length = 0
  const sel = await from('trackerapp_tracker_records').select('uri,nmae').limit(1)
  eq([sel.status, sel.error?.code, sel.error?.message], [400, '42703', 'column trackerapp_tracker_records.nmae does not exist'], 'select')
  const fil = await from('trackerapp_tracker_records').select('uri').eq('visibilty', 'public')
  eq([fil.status, fil.error?.code], [400, '42703'], 'filter')
  const lg = await from('trackerapp_entry_records').select('uri').or('backfil.is.null,backfill.eq.false')
  eq(lg.status, 400, 'or tree')
  const ord = await from('trackerapp_levels').select('did').order('xpp', { ascending: false })
  eq([ord.status, ord.error?.message], [400, 'column trackerapp_levels.xpp does not exist'], 'order on a view')
  eq(warnings.length, 4, 'each reported')
  // What the app selects from the tracker table (feedService#enrichEntries): unit, scale and fields are
  // SQL columns the consumer no longer fills.
  const real = await from('trackerapp_tracker_records').select('uri,name,icon,kind,input_method,unit,scale,color,fields,engagement,record').eq('did', MIRA).limit(2)
  eq([real.status, real.data.length, real.data[0].unit, real.data[0].scale], [200, 2, null, null], 'SQL-only columns')
  const json = await from('trackerapp_entry_records').select('uri,r:record->>note').eq('did', MIRA).limit(1)
  eq(json.status, 200, 'json arrow on a real column')
  const empty = await from('trackerapp_reports').select('id').limit(1)
  eq([empty.status, empty.data], [200, []], 'a table the SQL has and nothing reached')
})

await check('the fake AppView never throws, and stands in for a sick one: a bad pattern is 500; --appview error, empty', async () => {
  warnings.length = 0
  const res = av.handle({ method: 'GET', url: new URL(`http://preview.test${A.APPVIEW_PATH}/rest/v1/trackerapp_tracker_records?select=uri&name=imatch.(abc`), headers: {} })
  eq([res.status, JSON.parse(res.body).code], [500, 'XX000'], 'bad regex')
  const res2 = av.handle({ method: 'GET', url: new URL(`http://preview.test${A.APPVIEW_PATH}/rest/v1/%E0%A4%A`), headers: {} })
  eq(res2.status, 500, 'a malformed name')
  eq(warnings.length, 2, 'both reported')
  const url = new URL(`http://preview.test${A.APPVIEW_PATH}/rest/v1/trackerapp_levels?select=did`)
  const sick = A.buildAppView(social, { mode: 'error', warn: () => {} })
  eq(sick.handle({ method: 'GET', url, headers: {} }).status, 500, 'error')
  const fresh = A.buildAppView(social, { mode: 'empty', warn: () => {} })
  const e = fresh.handle({ method: 'GET', url, headers: { prefer: 'count=exact' } })
  eq([e.status, e.body, e.headers['content-range']], [200, '[]', '*/0'], 'empty')
  eq(A.APPVIEW_MODES, ['hold', 'error', 'empty'])
})

// ---------------------------------------------------------- the other hosts

await check('the other hosts: profiles, handles, typeahead, DID documents, PDS reads newest first with a cursor', async () => {
  const net = makeSocialNet({ directory: social.directory, repos: social.repos, did: PREVIEW_DID, counts: av.followCounts })
  const get = (u) => {
    const r = net.handle(new URL(u), 'fetch')
    return r ? { status: r.status, body: JSON.parse(r.body) } : null
  }
  const profiles = get(`https://public.api.bsky.app/xrpc/app.bsky.actor.getProfiles?actors=${MIRA}&actors=did:plc:nobody`)
  eq(profiles.body.profiles.map((p) => [p.handle, p.displayName, p.followersCount]), [['miraokafor.bsky.social', 'Mira Okafor', 212]])
  eq(get('https://public.api.bsky.app/xrpc/com.atproto.identity.resolveHandle?handle=miraokafor.bsky.social').body.did, MIRA)
  eq(get('https://public.api.bsky.app/xrpc/com.atproto.identity.resolveHandle?handle=nobody.test').status, 400)
  eq(get('https://public.api.bsky.app/xrpc/app.bsky.actor.searchActorsTypeahead?q=mi&limit=3').body.actors[0].handle, 'miraokafor.bsky.social')
  const doc = get(`https://plc.directory/${encodeURIComponent(MIRA)}`).body
  eq(doc.service[0].serviceEndpoint, S.SOCIAL_PDS)
  eq(get('https://plc.directory/did%3Aplc%3Anobody').status, 404)
  const pds = `${S.SOCIAL_PDS}/xrpc`
  eq(get(`${pds}/com.atproto.repo.getRecord?repo=${MIRA}&collection=to.atpota.tracker.profile&rkey=self`).body.value.displayName, 'Mira Okafor')
  eq(get(`${pds}/com.atproto.repo.getRecord?repo=${MIRA}&collection=to.atpota.tracker.preferences&rkey=self`).status, 400)
  const jonas = did('jonas')
  const p1 = get(`${pds}/com.atproto.repo.listRecords?repo=${jonas}&collection=to.atpota.tracker.checkin&limit=10`).body
  const p2 = get(`${pds}/com.atproto.repo.listRecords?repo=${jonas}&collection=to.atpota.tracker.checkin&limit=10&cursor=${p1.cursor}`).body
  ok(p1.records.length === 10 && p1.cursor && p2.records.length === 10, 'two pages')
  ok(p1.records[0].uri > p1.records[9].uri && p1.records[9].uri > p2.records[0].uri, 'newest first, no overlap')
  ok(net.handle(new URL('https://cdn.bsky.app/img.jpg'), 'image') === null, 'images fall through to the GIF stub')
  const many = Array.from({ length: 26 }, (_, i) => `actors=${S.crowdPerson(i).did}`).join('&')
  eq(get(`https://public.api.bsky.app/xrpc/app.bsky.actor.getProfiles?${many}`).status, 400, 'more than 25 actors')
  const follows = get(`https://public.api.bsky.app/xrpc/app.bsky.graph.getFollows?actor=${PREVIEW_DID}`).body
  eq(follows.follows.map((f) => f.displayName), ['Ben Ortiz', 'Priya Nair'], "DD5's 'You follow them on Bluesky'")
  // --referral alone: who people are, but no PDS or DID documents.
  const idOnly = makeSocialNet({ directory: S.buildDirectory(base), repos: null, did: PREVIEW_DID })
  ok(idOnly.handle(new URL(`https://plc.directory/${MIRA}`), 'fetch') === null, 'identity only')
  ok(idOnly.handle(new URL('https://public.api.bsky.app/xrpc/com.atproto.identity.resolveHandle?handle=miraokafor.bsky.social'), 'fetch'), 'resolves')
})

// ---------------------------------------------------- shortcuts and flags

await check("targets: activity:Mira is her newest card's lead (Run), detail:Mira/Run, challenge:100 km in November", () => {
  const lead = social.repos[MIRA]['to.atpota.tracker.entry'].find((e) => e.value.date === '2026-10-18' && e.value.value === 84)
  eq(S.socialPath('activity', 'Mira', social), `/activity/${MIRA}/${lead.uri.split('/').pop()}`)
  ok(/^\/profile\/did:plc:preview7friend7mira\/to\.atpota\.tracker\.number\/\w+$/.test(S.socialPath('detail', 'Mira/Run', social)), 'detail')
  ok(S.socialPath('challenge', '100 km in November', social).startsWith(`/challenge/${did('ana')}/`), 'challenge')
  eq(S.socialPath('challenge', 'Autumn kilometres', social), null, "Alex's own resolve the usual way")
  eq(S.socialPath('detail', 'Run', social), null, 'a tracker name is not a person')
  eq(S.socialPath('person', 'rowan/following', social), `/profile/${did('rowan')}/following`)
  eq(S.referrerRef('mira', base), 'miraokafor.bsky.social')
  eq(S.referrerRef(MIRA, base), MIRA)
})

await check('targets, signed out too: challenge-link, activity-link, history:/log:/settings: on someone else’s tracker', () => {
  const nov = social.challenges.find((c) => c.value.name === '100 km in November')
  eq(S.socialPath('challenge-link', '100 km in November', social), `/profile/${did('ana')}/to.atpota.tracker.challenge/${nov.rkey}`, 'challenge-link')
  eq(S.socialPath('activity-link', 'Mira', social), `/profile/${MIRA}/${ENTRY}/${miraLead().uri.split('/').pop()}`, 'activity-link')
  const run = S.socialPath('detail', 'Mira/Run', social)
  eq([S.socialPath('history', 'Mira/Run', social), S.socialPath('log', 'Mira/Run', social), S.socialPath('settings', 'Mira/Run/goal', social)], [`${run}/history`, `${run}/log`, `${run}/edit/goal`])
  eq([S.socialPath('history', 'Run', social), S.socialPath('settings', 'Run/goal', social), S.socialPath('toString', 'Mira/Run', social)], [null, null, null], "Alex's own and unknown heads resolve the usual way")
})

await check('signed out (P6.19): names, screens, the addresses a page stays at, the 401s, the login round trip', () => {
  // Names: the landing, the two auth pages, public-<name> on a public page, sign-in-<name> elsewhere.
  const n = (path, name = 'x', explicit = false) => F.signedOutName(name, path, { explicit })
  eq([n('/'), n('/sign-in'), n('/create-account'), n('/?ref=a', 'ref-a'), n(`/profile/${MIRA}`, 'profile-mira'), n(`/profile/${MIRA}/followers`), n('/friends', 'friends'), n('/profile', 'profile'), n(`/profile/${MIRA}`, 'mine', true)], ['landing', 'sign-in', 'create-account', 'landing-ref-a', 'public-profile-mira', 'public-x', 'sign-in-friends', 'sign-in-profile', 'mine'])
  const run = S.socialPath('detail', 'Mira/Run', social)
  const lead = S.socialPath('activity', 'Mira', social)
  const autumn = base.snapshot.challenges.find((c) => c.value.name === 'Autumn kilometres')
  eq(
    [`/profile/${MIRA}`, `/profile/miraokafor.bsky.social/check-ins?ref=x`, run, `${run}/history`, `${run}/log`, `${run}/edit`, lead, `/challenge/${PREVIEW_DID}/${autumn.rkey}`, `/profile/${PREVIEW_DID}/to.atpota.tracker.challenge/${autumn.rkey}`, '/', '/create-account', '/friends', '/profile/edit'].map(F.signedOutScreen),
    ['profile', 'profile', 'tracker', 'tracker', 'sign-in', 'sign-in', 'activity', 'challenge', 'challenge', 'landing', 'create-account', 'sign-in', 'sign-in'],
  )
  eq([F.landingAddress('/profile/x?ref=mira&tab=1'), F.landingAddress('/profile/x?ref=mira'), F.landingAddress('/profile/did%3Aplc%3Ax'), F.landingAddress('/?error=access_denied')], ['/profile/x?tab=1', '/profile/x', '/profile/did%3Aplc%3Ax', '/'], 'less what the app takes off at boot')
  // H2: a path that starts '//' is a path, not a host; the sign-in's nonce and a link's stray session come off too.
  eq([F.landingAddress(`//profile/${MIRA}`), F.landingAddress(`/profile//${MIRA}?ref=a`), F.landingAddress('/x?signin=n1&tab=2'), F.landingAddress('/x?session=t&did=d'), F.landingAddress('/x?ref='), F.landingAddress('/x?signin=n1?error=e')], [`//profile/${MIRA}`, `/profile//${MIRA}`, '/x?tab=2', '/x', '/x?ref=', '/x'], "'//', the nonce, a stray session, an empty ref (kept, as the app keeps it), the backend's second '?'")
  eq(F.TRIP_PARAMS, ['ref', 'session', 'did', 'signin', 'error'], 'the trip params follow oauth-client-backend.js#CALLBACK_PARAMS')
  eq([F.bearerOf({ authorization: 'Bearer abc' }), F.bearerOf({}), F.bearerOf({ authorization: 'Basic abc' })], ['abc', null, null])
  eq(['GET', 'HEAD', 'OPTIONS', 'POST', 'PATCH', 'DELETE'].map(F.isWriteMethod), [false, false, false, true, true, true])
  // The routes that need a session: 401 as the real backend says it; the rest are left to the fake BFF.
  const refusal = (route, http = 'GET') => F.signedOutRefusal(route, { http, xrpc: 'com.atproto.repo.listRecords' })
  for (const [route, http] of [['/oauth/proxy', 'GET'], ['/oauth/proxy', 'POST'], ['/oauth/upload-blob', 'POST'], ['/moderation/report', 'POST'], ['/spaces/read', 'POST'], ['/groups/host', 'POST'], ['/api/stripe/status', 'GET'], ['/api/stripe/create-checkout-session', 'POST'], ['/push/subscription', 'PUT'], ['/push/config', 'POST']]) {
    const r = refusal(route, http)
    ok(r && r.response.status === 401 && r.what.includes(route), `${http} ${route} is refused`)
  }
  eq(JSON.parse(refusal('/oauth/proxy').response.body), { success: false, error: 'Missing or invalid authorization header' }, "the proxy's words")
  eq([refusal('/push/config'), refusal('/oauth/login'), refusal('/oauth/session'), refusal('/oauth/logout')], [null, null, null, null], 'the public routes')
  // The fake /oauth/login: 302 straight back with the session; another origin, no handle or the trip's params are problems.
  const origin = 'http://127.0.0.1:3000'
  const login = (q) => F.loginAnswer(new URLSearchParams(q), { origin, token: 'tok', did: PREVIEW_DID })
  // The redirect_uri carries the sign-in's nonce (oauth-client-backend.js#signIn); the fake keeps the query, as the callback does.
  const back = login({ handle: 'alexrivera.bsky.social', redirect_uri: `${origin}/profile/${MIRA}?tab=badges&signin=n1` })
  eq([back.response.status, back.response.headers.location, back.redirect, back.problem], [302, `${origin}/profile/${MIRA}?tab=badges&signin=n1&session=tok&did=${encodeURIComponent(PREVIEW_DID)}`, `/profile/${MIRA}?tab=badges&signin=n1`, null])
  eq([login({ handle: 'a', redirect_uri: 'https://elsewhere.test/x' }).response.status, login({ redirect_uri: `${origin}/` }).response.status], [400, 400], 'refused')
  ok(login({ handle: 'a', redirect_uri: `${origin}/x?signin=n1&ref=mira` }).problem.includes('carries ref'), 'a ref on the way back is a problem')
  ok(login({ handle: 'a', redirect_uri: `${origin}/x` }).problem.includes('no signin nonce'), 'no nonce on the way back is a problem (the app would refuse the token)')
  eq([F.addressProblem('/x', { want: '/x' }), F.addressProblem('/x?session=t', { want: '/x?session=t', roundTrip: true }) !== null, F.addressProblem('/x?signin=n1', { roundTrip: true }) !== null, F.addressProblem('/y', { want: '/x' }) !== null, F.addressProblem('/y', {})], [null, true, true, true, null])
})

await check('--expect-path (F5, R8): the path compared segment by segment decoded, the query as it is', () => {
  eq(F.addressProblem(`/profile/${encodeURIComponent(MIRA)}`, { want: `/profile/${MIRA}` }), null, "profilePath's escaped DID is the shortcut's")
  eq(F.addressProblem(`/profile/${MIRA}`, { want: `/profile/${encodeURIComponent(MIRA)}` }), null, 'either way round')
  ok(F.addressProblem('/profile/a%2Fb', { want: '/profile/a/b' }) !== null, 'an escaped / stays inside its segment')
  eq(F.addressProblem('/profile/%E0%A4%A', { want: '/profile/%E0%A4%A' }), null, 'a malformed escape is compared as it is, not thrown')
  ok(F.addressProblem('/x?a=%20', { want: '/x?a=+' }) !== null, 'the query literally')
  ok(F.addressProblem(`/profile/${MIRA}/`, { want: `/profile/${MIRA}` }) !== null, 'a trailing slash is another address')
})

await check('--absent (F3): exact, ~ for a part of the name, re: for a pattern; the README and --help examples match the real names', () => {
  eq([F.absentName('Join'), F.absentName('~Like')], [{ name: 'Join', exact: true, what: 'named "Join"' }, { name: 'Like', exact: false, what: 'whose name has "Like"' }])
  const follow = F.absentName('re:^Follow\\b').name
  // The accessible names the app gives (ui/FollowButton, ui/FeedCard, the profile's counts).
  eq(['Follow Mira Okafor', 'Following Mira Okafor. Unfollow', '212 followers', 'Followers', 'Follow'].map((n) => follow.test(n)), [true, false, false, false, true], 're:^Follow\\b')
  eq(F.absentName('re:/^follow\\b/i').name.flags, 'i', 're:/…/flags')
  for (const bad of ['re:(', 're:']) {
    let threw = false
    try {
      F.absentName(bad)
    } catch {
      threw = true
    }
    ok(threw, `${bad} is refused`)
  }
  // The examples recommend checks that can fail: no bare "--absent Follow" or "--absent Like", which match no real control.
  const readme = readFileSync(fileURLToPath(new URL('./preview/README.md', import.meta.url)), 'utf8')
  const shoot = readFileSync(fileURLToPath(new URL('./preview/shoot.mjs', import.meta.url)), 'utf8')
  for (const [file, text] of [['README.md', readme], ['shoot.mjs', shoot]]) {
    eq(text.match(/--absent "?(?:Follow|Like)\b/g), null, `${file} has no exact --absent Follow or Like`)
    ok(text.includes('--absent "~Unfollow"') && text.includes('--absent "~Like"') && text.includes('re:^Follow'), `${file} shows ~Unfollow, ~Like and the re: form`)
  }
})

await check('--pds (the people\u2019s PDS failing): error answers 502 (read as failed), hold is held; for one person or everyone; PLC, Bluesky and the BFF untouched', () => {
  eq([F.parsePds('error'), F.parsePds('hold:mira')], [{ mode: 'error', who: null }, { mode: 'hold', who: 'mira' }])
  let threw = false
  try {
    F.parsePds('fail')
  } catch {
    threw = true
  }
  ok(threw, 'an unknown mode is refused')
  eq([F.flagSuffix({ social: true, appview: 'error', pds: { mode: 'error', who: 'mira' } }), F.flagSuffix({ pds: { mode: 'hold', who: null } })], ['-social-appview-error-pds-error-mira', '-pds-hold'])
  const live = { list: (c) => base.records[c] || [], collections: () => Object.keys(base.records) }
  const run = trackerOf('mira', 'Run').uri.split('/').pop()
  const net = (pds) => makeSocialNet({ directory: social.directory, repos: social.repos, liveRepo: live, did: PREVIEW_DID, pds })
  const get = (n, repo, q = `com.atproto.repo.getRecord?repo=${repo}&collection=to.atpota.tracker.number&rkey=${run}`) => n.handle(new URL(`${S.SOCIAL_PDS}/xrpc/${q}`), 'fetch')
  const everyone = net({ mode: 'error', did: null })
  eq([get(everyone, MIRA).status, get(everyone, did('ben')).status, get(everyone, 'nobody.bsky.social').status, get(everyone, PREVIEW_DID, `com.atproto.repo.listRecords?repo=${PREVIEW_DID}&collection=to.atpota.tracker.number`).status], [502, 502, 502, 502], 'everyone, Alex and an unknown repo too')
  eq(JSON.parse(get(everyone, MIRA).body).error, 'InternalServerError')
  const one = net({ mode: 'error', did: MIRA })
  eq([get(one, MIRA).status, get(one, 'miraokafor.bsky.social').status, get(one, did('ben'), `com.atproto.repo.listRecords?repo=${did('ben')}&collection=to.atpota.tracker.number`).status], [502, 502, 200], 'Mira by DID or handle; Ben answers')
  eq([one.handle(new URL(`https://plc.directory/${MIRA}`), 'fetch').status, one.handle(new URL(`https://public.api.bsky.app/xrpc/app.bsky.actor.getProfiles?actors=${MIRA}`), 'fetch').status], [200, 200], 'her DID document and Bluesky profile still answer')
  // The app reads a 502 as a server that didn't answer, not a record that is gone.
  ok(remoteReadFailure({ status: 502 }) === 'failed' && remoteReadFailure({ status: 400 }) === 'missing', 'utils/trackerPage.js#remoteReadFailure: 502 is failed')
  const hold = net({ mode: 'hold', did: MIRA })
  const url = (repo) => new URL(`${S.SOCIAL_PDS}/xrpc/com.atproto.repo.getRecord?repo=${repo}&collection=to.atpota.tracker.number&rkey=${run}`)
  eq([hold.held(url(MIRA), 'fetch'), hold.held(url(did('ben')), 'fetch'), hold.held(url(MIRA), 'image'), hold.held(new URL(`https://plc.directory/${MIRA}`), 'fetch'), everyone.held(url(MIRA), 'fetch')], [true, false, false, false, false], 'held: her reads only, never an image, PLC or error mode')
  eq(get(hold, MIRA).status, 200, 'answered as usual once let go')
  eq(net(null).held(url(MIRA), 'fetch'), false, 'off: nothing held')
})

await check('names (R9): addresses under one rkey in different collections get different files; two addresses one file is refused', () => {
  const R = trackerOf('mira', 'Run').uri.split('/').pop()
  const list = (...args) => spawnSync(process.execPath, [fileURLToPath(new URL('./preview/shoot.mjs', import.meta.url)), '--list', ...args], { encoding: 'utf8' })
  const r = list('--logged-out', ...['number', 'challenge', 'entry'].map((c) => `/profile/nobody.bsky.social/to.atpota.tracker.${c}/${R}`))
  eq(r.status, 0, r.stderr)
  const names = r.stdout.trim().split('\n').map((l) => l.split('\t')[0])
  eq(names, ['public-nobody-bsky-social-tracker-run', `public-nobody-bsky-social-challenge-${R}`, `public-nobody-bsky-social-entry-${R}`])
  const dup = list(`/profile/${MIRA}`, '/profile/miraokafor.bsky.social', '--social')
  ok(dup.status === 1 && dup.stderr.includes('would both be shot as profile-mira-social'), `refused: ${dup.stderr.trim()}`)
  eq(list('person:Mira', 'person:Mira').status, 0, 'the same address twice is one shot')
})

await check('signed out, the network as shoot.mjs builds it: DID documents and the people’s repos answer with no AppView; Alex’s repo is the live one', () => {
  const live = { list: (c) => base.records[c] || [], collections: () => Object.keys(base.records) }
  const net = makeSocialNet({ directory: social.directory, repos: social.repos, liveRepo: live, did: PREVIEW_DID })
  const get = (u) => JSON.parse(net.handle(new URL(u), 'fetch').body)
  eq(get(`https://plc.directory/${MIRA}`).service[0].serviceEndpoint, S.SOCIAL_PDS, "Mira's PDS")
  const run = trackerOf('mira', 'Run')
  eq(get(`${S.SOCIAL_PDS}/xrpc/com.atproto.repo.getRecord?repo=${MIRA}&collection=to.atpota.tracker.number&rkey=${run.uri.split('/').pop()}`).value.name, 'Run', 'her Run')
  eq(get(`https://public.api.bsky.app/xrpc/app.bsky.actor.getProfiles?actors=${MIRA}`).profiles[0].followersCount, 0, 'no graph to count')
  const likes = get(`${S.SOCIAL_PDS}/xrpc/com.atproto.repo.listRecords?repo=${PREVIEW_DID}&collection=to.atpota.tracker.like`).records
  eq(likes.length, 0, "Alex's live repo, without --social's like")
})

await check('flags: file suffixes, the Stripe answers, unique blob refs, the write log', () => {
  eq(F.flagSuffix({}), '')
  eq(F.flagSuffix({ social: true, stripe: 'supporter', offline: true }), '-social-stripe-supporter-offline')
  const status = (mode) => JSON.parse(F.bffExtra('/api/stripe/status', { http: 'GET', stripe: mode, state: { blobs: 0 } }).body)
  eq([status('off').stripeConfigured, status('configured').supporter, status('supporter').supporter.active], [false, null, true])
  eq(F.bffExtra('/api/stripe/status', { http: 'GET', stripe: null, state: { blobs: 0 } }), null, 'without --stripe: the old answer')
  eq(F.bffExtra('/api/stripe/create-checkout-session', { http: 'POST', postData: 'plan=yearly', state: { blobs: 0 } }).status, 204)
  const st = { blobs: 0 }
  const blob = () => JSON.parse(F.bffExtra('/oauth/upload-blob', { http: 'POST', postData: JSON.stringify({ blob: 'AAAA', encoding: 'image/jpeg' }), state: st }).body).data.blob
  ok(blob().ref.$link !== blob().ref.$link, 'two uploads, two CIDs')
  ok(/^com\.atproto\.repo\.putRecord to\.atpota\.tracker\.like\/abc /.test(F.describeWrite('/oauth/proxy', { http: 'POST', xrpc: 'com.atproto.repo.putRecord', postData: JSON.stringify({ collection: 'to.atpota.tracker.like', rkey: 'abc', record: {} }) })), 'write line')
  eq(F.describeWrite('/oauth/proxy', { http: 'GET', xrpc: 'com.atproto.repo.listRecords', postData: '' }), null, 'reads are not writes')
  // A long copy still shows who sees it and where it came from, whole.
  const copy = { $type: 'to.atpota.tracker.number', name: 'Run', notes: 'x'.repeat(2000), visibility: 'unlisted', source: { uri: 'at://did:plc:mira/to.atpota.tracker.number/3abc', did: 'did:plc:mira' } }
  const line = F.describeWrite('/oauth/proxy', { http: 'POST', xrpc: 'com.atproto.repo.putRecord', postData: JSON.stringify({ collection: 'to.atpota.tracker.number', rkey: 'r1', record: copy }) })
  ok(line.includes('[visibility=unlisted source={"uri":"at://did:plc:mira/to.atpota.tracker.number/3abc","did":"did:plc:mira"}]'), 'privacy fields first, whole')
  ok(line.length < 900, 'the rest clipped')
  // The space writes: a group's Join, the spaces themselves, a group's members, adding the app to an Open Social group.
  const w = (xrpc, body, route = '/oauth/proxy') => F.describeWrite(route, { http: 'POST', xrpc, postData: JSON.stringify(body) })
  const G = 'at://did:plc:x/space/to.atpota.tracker.group/3abc'
  ok(w('com.atproto.space.putRecord', { space: G, collection: 'to.atpota.tracker.membership', rkey: 'self', record: { $type: 'to.atpota.tracker.membership', createdAt: 'x' } }).includes(`${G} to.atpota.tracker.membership/self (joins the group)`), 'Join')
  eq(w('com.atproto.space.createSpace', { spaceType: 'to.atpota.tracker.group', skey: '3abc', policy: { $type: 'com.atproto.memberspace.policy', publishMembers: true } }), 'com.atproto.space.createSpace to.atpota.tracker.group/3abc policy=com.atproto.memberspace.policy publishMembers')
  eq([w('com.atproto.space.deleteSpace', { space: G }), w('com.atproto.space.clearRecords', { space: G, repo: 'did:plc:me' }), w('com.atproto.space.updateSpace', { space: G, policy: { $type: 'com.atproto.memberspace.policy' } })], [`com.atproto.space.deleteSpace ${G}`, `com.atproto.space.clearRecords ${G} repo=did:plc:me`, `com.atproto.space.updateSpace ${G} policy=com.atproto.memberspace.policy`])
  eq([w('com.atproto.memberspace.putMember', { space: G, did: 'did:plc:a', read: true, write: true }), w('com.atproto.memberspace.removeMember', { space: G, did: 'did:plc:a' })], [`com.atproto.memberspace.putMember ${G} did=did:plc:a read write`, `com.atproto.memberspace.removeMember ${G} did=did:plc:a`])
  eq(F.describeWrite('/oauth/proxy', { http: 'GET', xrpc: 'com.atproto.memberspace.listMembers', postData: '' }), null, 'listMembers is a read')
  ok(w('com.atproto.simplespace.createSpace', { type: 'x' }).includes('not in the October 29 alpha'), 'a simplespace call is named')
  eq([w(null, { method: 'createSpace', params: { group: 'did:plc:g' } }, '/groups/host'), w(null, { method: 'getGroup', params: { group: 'did:plc:g' } }, '/groups/host')], ['groupHost createSpace group=did:plc:g (adds the app to the group)', null])
})

await check('--fail-writes: 5xx keeps an op queued, 4xx drops it; a collection narrows it; reads and other collections pass', () => {
  const put = (collection, failWrites) => F.bffExtra('/oauth/proxy', { http: 'POST', xrpc: 'com.atproto.repo.putRecord', postData: JSON.stringify({ collection, rkey: 'x', record: {} }), failWrites, state: { blobs: 0 } })
  const five = F.parseFailWrites('5xx')
  const fourPost = F.parseFailWrites('4xx:app.bsky.feed.post')
  eq([put('to.atpota.tracker.like', five).status, JSON.parse(put('to.atpota.tracker.like', five).body).success], [503, false], '5xx')
  eq(put('app.bsky.feed.post', fourPost).status, 400, '4xx on the post')
  eq(put('to.atpota.tracker.like', fourPost), null, 'another collection passes')
  eq(F.bffExtra('/oauth/proxy', { http: 'GET', xrpc: 'com.atproto.repo.listRecords', postData: '', failWrites: five, state: { blobs: 0 } }), null, 'reads pass')
  // A change to a space or a group's members fails too (New group, Add people); a collection names only record writes.
  const spaceWrite = (xrpc, failWrites) => F.bffExtra('/oauth/proxy', { http: 'POST', xrpc, postData: JSON.stringify({ spaceType: 'to.atpota.tracker.group', space: 'at://did:plc:x/space/to.atpota.tracker.group/3abc', did: 'did:plc:y' }), failWrites, state: { blobs: 0 } })
  eq(['com.atproto.space.createSpace', 'com.atproto.memberspace.putMember', 'com.atproto.space.clearRecords'].map((x) => spaceWrite(x, five)?.status), [503, 503, 503])
  eq([spaceWrite('com.atproto.space.createSpace', fourPost), spaceWrite('com.atproto.space.listSpaces', five)], [null, null])
  let threw = false
  try {
    F.parseFailWrites('500')
  } catch {
    threw = true
  }
  ok(threw, 'a bad spec is refused')
  eq(F.flagSuffix({ social: true, appview: 'hold', failWrites: fourPost }), '-social-appview-hold-fail-writes-4xx-app-bsky-feed-post')
  eq(F.flagSuffix({ social: true, unread: true }), '-social-unread')
})

// ------------------------------------------------- friends' check-ins (D11, DD5)

// Each person's card head as the app works it out: their check-ins and
// occurrences read off their PDS the way hooks/useFriendsOccurrences reads
// them (the singleton, then a page per check-in from the day after their
// newest entry), matched to their newest public entry by
// utils/friendsFeed.js#occurrenceIndex. "<check-in> · HH:MM", or null.
const pad2 = (n) => String(n).padStart(2, '0')
function cardHead(sf, key, at = now) {
  const net = makeSocialNet({ directory: sf.directory, repos: sf.repos, did: PREVIEW_DID })
  const who = sf.byKey.get(key).did
  const list = (collection, q = '') => JSON.parse(net.handle(new URL(`${S.SOCIAL_PDS}/xrpc/com.atproto.repo.listRecords?repo=${who}&collection=${collection}${q}`), 'fetch').body).records
  const entries = (sf.repos[who][ENTRY] || []).filter((e) => e.value.visibility === 'public' && Date.parse(e.value.createdAt) <= at.getTime())
  const lead = entries.sort((a, b) => a.value.createdAt.localeCompare(b.value.createdAt)).at(-1)
  if (!lead) return null
  const config = list('to.atpota.tracker.checkins', '&limit=1').find((r) => r.uri.endsWith('/self')) || null
  const records = checkinIds(config).flatMap((id) => pageFor(id, list('to.atpota.tracker.checkin', `&limit=40&cursor=${occurrenceCursor(id, lead.value.date)}`)))
  const substrate = Object.entries(sf.repos[who]).find(([, rows]) => rows.some((r) => r.uri === lead.value.tracker))?.[0].split('.').pop()
  const occ = occurrenceIndex(records, config)({ uri: lead.uri, trackerUri: lead.value.tracker, substrate, createdAt: lead.value.createdAt, date: lead.value.date, startedAt: lead.value.startedAt, endedAt: lead.value.endedAt })
  if (!occ) return null
  const d = new Date(occ.at)
  return `${occ.name} · ${pad2(d.getHours())}:${pad2(d.getMinutes())}`
}

await gap("D11, DD5: the Friends cards read 'Evening check-in · 20:12' (Mira), 'Evening check-in · 19:15' (Sam), 'Morning check-in · 07:40' (Jonas) (useFriendsOccurrences, friendsFeed.occurrenceIndex)", () => ({
  got: ['mira', 'sam', 'jonas'].map((k) => cardHead(social, k)),
  want: ['Evening check-in · 20:12', 'Evening check-in · 19:15', 'Morning check-in · 07:40'],
}))

await check("friends' evening check-ins: what each one asked, skipped and listed; Mira's Mood stays out; in progress at 20:10; none of today's at noon", () => {
  const occ = (sf, key, date) => (sf.repos[did(key)]['to.atpota.tracker.checkin'] || []).find((r) => r.uri.endsWith(`/evening-${date}-1`))?.value || null
  const mira = occ(social, 'mira', '2026-10-18')
  eq([mira.startedAt.slice(11, 16), mira.finishedAt.slice(11, 16), mira.answered.length, mira.skipped.length, mira.entries.length], [new Date('2026-10-18T20:05').toISOString().slice(11, 16), new Date('2026-10-18T20:12').toISOString().slice(11, 16), 4, 1, 1], 'Mira tonight: four answered, Garden log skipped, the session listed')
  const asked = social.repos[MIRA]['to.atpota.tracker.checkins'][0].value.checkins[0].trackers
  ok(!asked.includes(trackerOf('mira', 'Mood').uri), 'Mood (unlisted) is not in her check-in')
  ok(!JSON.stringify(social.repos[MIRA]['to.atpota.tracker.checkin']).includes(trackerOf('mira', 'Mood').uri), 'nor in any occurrence')
  const sam = occ(social, 'sam', '2026-10-18')
  eq([sam.answered.length, sam.entries.length, !!sam.skipped], [2, 1, false], 'Sam tonight: Reading and Water')
  const at = (t) => new Date(`2026-10-18T${t}`)
  const ten = S.buildSocialFixture(base, at('20:10'))
  const open = occ(ten, 'mira', '2026-10-18')
  eq([open.answered.length, 'finishedAt' in open, 'skipped' in open, Date.parse(open.updatedAt) <= at('20:10').getTime()], [3, false, false, true], 'Mira at 20:10: three in, still going')
  eq(cardHead(ten, 'mira', at('20:10')), `Evening check-in · 20:05`, 'an open check-in reads its start')
  const noon = S.buildSocialFixture(base, at('12:00'))
  eq([occ(noon, 'mira', '2026-10-18'), occ(noon, 'sam', '2026-10-18')], [null, null], 'nothing of tonight at noon')
  ok(occ(noon, 'mira', '2026-10-17'), "last night's is there")
})

// ------------------------------------------------ the P6.18 variants and flags

await check('fixture variants: no-trackers, all-archived and reminders-off, and the ones they refuse', () => {
  const v = (variant) => buildFixture(PREVIEW_DID, now, { variant })
  const empty = v('no-trackers')
  eq([empty.snapshot.trackers.length, empty.records[ENTRY].length, empty.snapshot.checkinRecords.length, empty.snapshot.folders.length, empty.snapshot.challenges.length], [0, 0, 0, 0, 0], 'nothing to track')
  ok(empty.snapshot.preferences.value.onboardedAt, 'onboarded: first run does not open')
  eq(empty.snapshot.checkins.value.checkins.map((c) => [c.id, c.trackers.length]), [['morning', 0], ['evening', 0], ['mood-sample', 0]], 'the check-ins name no trackers')
  eq(JSON.parse(empty.storage[`tracker-checkin-device-${PREVIEW_DID}`]).evening.times, ['20:30'], 'this device keeps its times')
  eq([empty.snapshot.follows.length, empty.snapshot.blocks.length], [3, 2], 'follows and blocks stay')
  const archived = v('all-archived')
  ok(archived.snapshot.trackers.length === 10 && archived.snapshot.trackers.every((t) => t.value.archivedAt && t.value.archivedAt === t.value.updatedAt), 'every tracker archived')
  const firstArchive = Math.min(...archived.snapshot.trackers.map((t) => Date.parse(t.value.archivedAt)))
  ok(firstArchive <= now.getTime() && archived.records[ENTRY].every((e) => Date.parse(e.value.createdAt) < firstArchive), 'archived after the last entry, before now')
  const quiet = v('reminders-off')
  const device = JSON.parse(quiet.storage[`tracker-checkin-device-${PREVIEW_DID}`])
  ok(Object.values(device).every((s) => s.remind === false), 'no check-in reminds')
  eq(JSON.stringify(quiet.records), JSON.stringify(base.records), 'the records are the default ones')
  const plain = buildFixture(PREVIEW_DID, now)
  ok(!plain.snapshot.trackers.some((t) => t.value.archivedAt) && JSON.parse(plain.storage[`tracker-checkin-device-${PREVIEW_DID}`]).evening.remind === true, 'the default is untouched')
  for (const bad of ['no-trackers,first-run', 'no-trackers,evening:2', 'no-trackers,depth', 'all-archived,evening:done', 'all-archived,no-trackers']) {
    let threw = false
    try {
      v(bad)
    } catch {
      threw = true
    }
    ok(threw, `${bad} is refused`)
  }
  ok(v('no-trackers,connected').records['app.bsky.feed.post'].length > 0 && v('no-trackers,reminders-off,no-checkins').snapshot.checkins === null, 'and combines with the rest')
})

await check('--first-load, --cold, --preload: each collection’s first read fails once, hold holds them all, only the own repo; file suffixes; the lazy screens', () => {
  const read = (collection, repo = PREVIEW_DID) => new URLSearchParams({ repo, collection, limit: '100' })
  const seen = new Set()
  const act = (params, mode, xrpc = 'com.atproto.repo.listRecords', route = '/oauth/proxy') => F.firstLoadAction(route, { xrpc, params, did: PREVIEW_DID, mode, seen })
  eq([act(read(ENTRY), 'fail'), act(read(ENTRY), 'fail'), act(read('to.atpota.tracker.number'), 'fail')], ['fail', null, 'fail'], 'once per collection')
  eq(act(read(ENTRY, MIRA), 'fail'), null, "someone else's repo")
  eq(act(read(ENTRY), 'fail', 'com.atproto.repo.getRecord'), null, 'only listRecords')
  eq([act(read(ENTRY), 'hold'), act(read(ENTRY), 'hold')], ['hold', 'hold'], 'hold holds every read')
  eq(act(read(ENTRY), null), null, 'off')
  eq([F.firstLoadFailure().status, JSON.parse(F.firstLoadFailure().body).success], [503, false])
  eq(F.parseFirstLoad('hold'), 'hold')
  let threw = false
  try {
    F.parseFirstLoad('slow')
  } catch {
    threw = true
  }
  ok(threw, 'a bad mode is refused')
  eq([F.flagSuffix({ cold: true }), F.flagSuffix({ cold: true, firstLoad: 'fail' }), F.flagSuffix({ cold: false, firstLoad: 'hold' })], ['-cold', '-first-load-fail', '-first-load-hold-warm'])
  eq(F.flagSuffix({ social: true, offline: true, cold: true, firstLoad: 'fail', failWrites: F.parseFailWrites('5xx') }), '-social-offline-first-load-fail-fail-writes-5xx')
  const root = fileURLToPath(new URL('..', import.meta.url))
  const urls = F.lazyModuleUrls(root)
  const loaders = (readFileSync(`${root}/src/app/screens.jsx`, 'utf8').match(/import\('\.\.\/screens\//g) || []).length
  ok(loaders > 20 && urls.length === loaders + 3, `every LOADERS screen and the three other lazies (${urls.length} of ${loaders} + 3)`)
  ok(['/src/screens/create/NewTracker.jsx', '/src/screens/log/LogSheet.jsx', '/src/screens/landing/Landing.jsx'].every((u) => urls.includes(u)), 'NewTracker, the log sheet, the landing')
  ok(urls.every((u) => existsSync(`${root}${u}`)), 'each one exists')
})

// The README's --first-load section says two things about the screens rather
// than the harness: which failed-load cards hold LoadErrorPrompt's toast back
// (each calls state/loadErrorStore.js#useLoadErrorCard, itself or through a
// hook it imports: hooks/useLoadRetry), and that under -warm only a screen
// that reads an absence differs from the default run: a link to a record the
// snapshot lacks (utils/trackerPage.js#missingState), and not being in a
// challenge or not following someone (utils/ownRecords.js#ownRecordsState,
// through hooks/useOwnRecords). Both are read off the code here, so the
// README is told when a screen moves.
await check("README's --first-load notes fit the screens: the cards that hold the toast back, -warm's absences", () => {
  const root = fileURLToPath(new URL('..', import.meta.url))
  const readme = readFileSync(`${root}/scripts/preview/README.md`, 'utf8')
  const from = readme.indexOf('## `--cold` and `--first-load')
  const to = readme.indexOf('\n## ', from + 1)
  ok(from >= 0 && to > from, 'the README has its --first-load section')
  // One line, so words that wrap still match.
  const section = readme.slice(from, to).replace(/\s+/g, ' ')
  const src = (rel) => readFileSync(`${root}/src/${rel}`, 'utf8')
  // Does `rel` call `fn(`, itself or through one hook or module it imports
  // that does (and that it calls)? One import level, relative imports only.
  const calls = (rel, fn) => {
    const code = src(rel)
    if (new RegExp(`\\b${fn}\\(`).test(code)) return true
    const dir = rel.split('/').slice(0, -1)
    for (const m of code.matchAll(/import\s+([\w$]+)?\s*,?\s*(?:\{([^}]*)\})?\s*from\s*'(\.[^']+)'/g)) {
      const names = [m[1], ...(m[2] || '').split(',').map((n) => n.trim().split(/\s+as\s+/).pop())].filter(Boolean)
      const parts = [...dir]
      for (const seg of m[3].split('/')) {
        if (seg === '..') parts.pop()
        else if (seg !== '.') parts.push(seg)
      }
      const base = parts.join('/')
      const dep = [base, `${base}.js`, `${base}.jsx`, `${base}/index.js`].find((f) => existsSync(`${root}/src/${f}`) && statSync(`${root}/src/${f}`).isFile())
      if (!dep || !new RegExp(`\\b${fn}\\(`).test(src(dep))) continue
      if (names.some((n) => new RegExp(`\\b${n.replace(/\$/g, '\\$')}\\(`).test(code))) return true
    }
    return false
  }
  // The cards the `fail` bullet names, each by the words it uses.
  const cards = [
    ["Home's card", 'screens/home/Home.jsx'],
    ["the check-in's", 'screens/checkin/Checkin.jsx'],
    ["the summary's", 'screens/checkin/CheckinDone.jsx'],
    ["the check-ins list's", 'screens/checkins/Checkins.jsx'],
    ["setup's", 'screens/checkins/CheckinSetup.jsx'],
    ["the log sheet's picker", 'screens/log/LogSheet.jsx'],
    ["Trackers list's", 'screens/trackers/Trackers.jsx'],
    ["board's error", 'screens/trackers/Board.jsx'],
    ['You and Achievements', 'screens/you/You.jsx'],
    ['You and Achievements', 'screens/achievements/Achievements.jsx'],
    ['screens/groups/OwnUnknown.jsx', 'screens/groups/OwnUnknown.jsx'],
  ]
  for (const [words, file] of cards) {
    ok(calls(file, 'useLoadErrorCard'), `${file} holds the toast back (useLoadErrorCard, itself or through a hook it imports)`)
    ok(section.includes(words), `the README's \`fail\` bullet names it ("${words}")`)
  }
  ok(!/doesn't yet|doesn’t yet/.test(section), "the README doesn't say a card still lets the toast through")
  const absent = ['screens/tracker/Tracker.jsx', 'screens/tracker/TrackerSettings.jsx', 'hooks/useDashboardBoard.js', 'utils/ownRecords.js']
  eq(absent.filter((f) => existsSync(`${root}/src/${f}`) && /missingState\(/.test(src(f))), absent, "what reads an absent record through missingState (the README's -warm paragraph)")
  const own = [
    ['screens/challenge/Challenge.jsx', 'Join'],
    ['screens/groups/Groups.jsx', 'Starting soon'],
    ['screens/profile/FollowButton.jsx', 'Follow'],
  ]
  for (const [file, words] of own) {
    ok(calls(file, 'ownRecordsState'), `${file} reads ownRecordsState (through hooks/useOwnRecords)`)
    ok(section.includes(words), `the README's -warm paragraph names it ("${words}")`)
  }
  ok(
    section.includes('utils/trackerPage.js#missingState') && section.includes('utils/ownRecords.js#ownRecordsState') && section.includes('`-warm` shows only where a screen reads an absence'),
    "the README's -warm paragraph names missingState and ownRecordsState",
  )
})

// --goto (flags.mjs#gotoPath) against a page that does what the app's router
// does under v7_startTransition: it keeps the old <main> up while the next
// screen's module loads (slowly here), so a plain selector would pass on the
// old screen. Also a route that keeps its <main> (same screen), and one that
// redirects. No dev server: a bare page, whose /src/app/nav.js is a 404, so
// the pushState-and-popstate fallback runs. And a --click step's settle
// (flags.mjs#watchScripts, settleScreen; H1): a button that moves to a slow
// lazy screen the same way. Skipped without a browser.
async function loadChromium() {
  const { createRequire } = await import('node:module')
  const roots = [fileURLToPath(new URL('../node_modules/', import.meta.url))]
  const g = spawnSync('npm', ['root', '-g'], { encoding: 'utf8' })
  if (g.status === 0 && g.stdout.trim()) roots.push(`${g.stdout.trim()}/`)
  for (const root of roots) {
    for (const pkg of ['playwright', 'playwright-core']) {
      try {
        const mod = createRequire(root)(pkg)
        if (mod?.chromium) return mod.chromium
      } catch {}
    }
  }
  return null
}
{
  const chromium = await loadChromium()
  let browser = null
  try {
    browser = chromium && (await chromium.launch())
  } catch (e) {
    console.log(`skip  --goto waits for the new screen (no browser: ${String(e?.message || e).split('\n')[0]})`)
  }
  if (!chromium) console.log('skip  --goto waits for the new screen (playwright not found)')
  if (browser) {
    const http = await import('node:http')
    const html = `<!doctype html><main id="main" data-screen="home"><h1>Home</h1></main><button id="go">Go</button><button id="stay">Stay</button><script type="module">
document.getElementById('go').addEventListener('click', async () => {
  history.pushState(null, '', '/clicked')
  const m = await import('/slow-click.js')
  document.querySelector('main').replaceWith(m.make())
})
addEventListener('popstate', async () => {
  const p = location.pathname
  if (p === '/slow') {
    const m = await import('/slow-screen.js')
    document.querySelector('main').replaceWith(m.make())
  } else if (p === '/same') document.querySelector('main h1').textContent = 'Home again'
  else if (p === '/old') {
    history.replaceState(history.state, '', '/new')
    const m = document.createElement('main'); m.id = 'main'; m.dataset.screen = 'new'
    document.querySelector('main').replaceWith(m)
  }
})
</script>`
    const server = http.createServer((req, res) => {
      if (req.url === '/slow-screen.js' || req.url === '/slow-click.js') {
        setTimeout(() => {
          res.writeHead(200, { 'content-type': 'text/javascript' })
          res.end(`export function make() { const m = document.createElement('main'); m.id = 'main'; m.dataset.screen = 'slow'; return m }`)
        }, 1500)
      } else if (req.url.startsWith('/src/')) {
        res.writeHead(404)
        res.end()
      } else {
        res.writeHead(200, { 'content-type': 'text/html' })
        res.end(html)
      }
    })
    await new Promise((r) => server.listen(0, '127.0.0.1', r))
    const origin = `http://127.0.0.1:${server.address().port}`
    try {
      await check('--goto waits for the new screen: past a slow module (the old <main> stays up meanwhile), a same-screen route, a redirect', async () => {
        const page = await browser.newPage()
        const go = async (path) => {
          await page.goto(`${origin}/`)
          const t = Date.now()
          const g = await F.gotoPath(page, path, { sameAfter: 400 })
          return { ...g, ms: Date.now() - t }
        }
        const slow = await go('/slow')
        eq([slow.how, slow.from, slow.to, slow.same], ['popstate', { at: '/', screen: 'home' }, { at: '/slow', screen: 'slow' }, false], 'slow')
        ok(slow.ms >= 1400, `it waited for the module (${slow.ms} ms)`)
        const same = await go('/same')
        eq([same.to, same.same], [{ at: '/same', screen: 'home' }, true], 'same')
        const moved = await go('/old')
        eq([moved.to, moved.same], [{ at: '/new', screen: 'new' }, false], 'redirect')
        await page.close()
      })
      await check('a step settles (H1): a click to a slow lazy screen is waited for (the old <main> up meanwhile); a click that moves nothing settles at once', async () => {
        const page = await browser.newPage()
        await page.goto(`${origin}/`)
        const scripts = F.watchScripts(page, origin)
        try {
          const t = Date.now()
          await page.click('#go')
          await page.waitForTimeout(350) // runStep's own pause after a click
          const before = await page.evaluate(() => [location.pathname, document.querySelector('main').dataset.screen])
          const r = await F.settleScreen(page, scripts)
          eq(before, ['/clicked', 'home'], 'at the pause: the new address, the old screen')
          eq([r.settled, r.at, r.screen], [true, '/clicked', 'slow'], 'settled on the new screen')
          ok(Date.now() - t >= 1400, `it waited for the module (${Date.now() - t} ms)`)
          const u = Date.now()
          await page.click('#stay')
          const still = await F.settleScreen(page, scripts)
          eq([still.settled, still.screen], [true, 'slow'], 'nothing moved')
          ok(Date.now() - u < 1500, `and settled at once (${Date.now() - u} ms)`)
        } finally {
          scripts.stop()
          await page.close()
        }
      })
      // --focus-walk (a11y.mjs#focusWalk) on a page with every kind of ring
      // and none: an outline, no ring at all, a box-shadow, a background
      // alone (weak), a label ringed through :has() for its hidden radio, a
      // ::after ring, a button under a fixed footer, the footer's own link,
      // and a fixed button no scroll can bring into view.
      const RINGS = `<!doctype html><html><head><style>
body{margin:0;font:16px sans-serif} :focus{outline:none}
.ring:focus-visible{outline:3px solid #111;outline-offset:2px}
.shadow:focus-visible{box-shadow:0 0 0 3px #111}
.bg:focus-visible{background:#ddd}
.sr{position:absolute;width:1px;height:1px;overflow:hidden;clip:rect(0 0 0 0);white-space:nowrap}
label.chip{display:inline-block;padding:10px;border:1px solid #999}
label.chip:has(input:focus-visible){outline:3px solid #111}
.after{position:relative}.after:focus-visible::after{content:'';position:absolute;inset:-4px;border:2px solid #111}
footer{position:fixed;bottom:0;left:0;right:0;height:80px;background:#eee}
</style></head><body><main id="main" tabindex="-1"><h1>Rings</h1>
<button class="ring">Ring</button> <button class="none">No ring</button> <button class="shadow">Shadow</button>
<button class="bg">Background only</button> <label class="chip"><input type="radio" name="r" class="sr"> Chip</label>
<a href="#x" class="after">After</a><div style="height:410px"></div><button class="ring">Under footer</button><div style="height:300px"></div>
</main><footer><a href="#f" class="ring">Foot link</a></footer><button class="ring" style="position:fixed;top:-200px">Gone</button></body></html>`
      await check('--focus-walk (P7.3): rings of every kind found, none is a problem, a background alone a note, under a fixed footer and off-screen are problems; it starts at the top', async () => {
        const page = await browser.newPage({ viewport: { width: 400, height: 600 } })
        try {
          await page.setContent(RINGS)
          await page.getByRole('link', { name: 'After' }).focus() // focus mid-page: the walk still starts at the top
          const A11Y = await import('./preview/a11y.mjs')
          const w = await A11Y.focusWalk(page, 30)
          eq(w.stops.map((x) => x.name), ['Ring', 'No ring', 'Shadow', 'Background only', 'Chip', 'After', 'Under footer', 'Foot link', 'Gone'], 'names (the accessibility tree)')
          eq(w.stops.map((x) => x.role), ['button', 'button', 'button', 'button', 'radio', 'link', 'button', 'link', 'button'], 'roles')
          eq(w.stops.map((x) => x.ring.drawn), ['yes', 'no', 'yes', 'weak', 'yes', 'yes', 'yes', 'yes', 'yes'], 'rings')
          ok(/^outline 3px solid/.test(w.stops[0].ring.how[0]) && /^box-shadow/.test(w.stops[2].ring.how[0]), 'outline, box-shadow')
          ok(/^ancestor 1 outline/.test(w.stops[4].ring.how[0]) && /^::after border/.test(w.stops[5].ring.how[0]), "the label's :has ring, the ::after")
          eq([w.stops[6].covered?.by, w.stops[6].covered?.position, w.stops[7].covered, w.stops[8].viewport], ['footer', 'fixed', null, 'out'], 'under the footer; its own link is not; Gone is off-screen')
          eq(w.problems.map((p) => [p.stop, p.what]), [[1, 'no visible focus indicator'], [6, 'covered by a fixed element (footer)'], [8, 'off-screen after scrolling']], 'problems')
          eq(w.notes.map((n) => n.stop), [3], 'the background alone is a note')
          eq(w.ended, 'focus left the document')
          const lines = A11Y.focusLines(w, 'x.focus.json')
          ok(lines.problems.length === 1 && lines.problems[0].includes('no visible focus indicator: 2 button "No ring"') && lines.problems[0].includes('covered by a fixed element: 7 button "Under footer"'), lines.problems.join(' | '))
          eq(A11Y.focusLines(w, 'x.focus.json', { notes: true }).problems, [], '--focus-walk … notes')
          eq(await page.evaluate(() => document.querySelectorAll('[data-preview-a11y-start]').length), 0, 'its start point is gone')
        } finally {
          await page.close()
        }
      })
      await check('--focus-walk: a focus trap ends the walk at the first stop again; the limit stops it; a date field is one stop; a field that keeps Tab is a keyboard trap', async () => {
        const page = await browser.newPage()
        try {
          await page.setContent(`<!doctype html><style>:focus-visible{outline:3px solid #000}</style><div role="dialog" aria-label="Trap"><button id="a">A</button><button id="b">B</button></div>
<script>document.getElementById('b').addEventListener('keydown', (e) => { if (e.key === 'Tab' && !e.shiftKey) { e.preventDefault(); document.getElementById('a').focus() } })</script>`)
          const A11Y = await import('./preview/a11y.mjs')
          const w = await A11Y.focusWalk(page, 10)
          eq([w.stops.map((x) => x.name), w.ended, w.problems], [['A', 'B'], 'back at the first stop', []])
          const one = await A11Y.focusWalk(page, 1)
          eq([one.stops.length, one.ended], [1, 'the limit (1 stops)'])
          // A date field takes a Tab per part: one stop, and the walk goes on;
          // a field that keeps every Tab is a keyboard trap.
          await page.setContent(`<!doctype html><style>:focus-visible{outline:3px solid #000}</style><label>Day <input type="date" value="2026-10-18"></label><button>After</button><input aria-label="Sticky" id="t"><button>Never</button>
<script>document.getElementById('t').addEventListener('keydown', (e) => { if (e.key === 'Tab') e.preventDefault() })</script>`)
          const t = await A11Y.focusWalk(page, 10)
          eq([t.stops.map((x) => x.name.trim()), t.ended], [['Day', 'After', 'Sticky'], 'focus stayed on input#t[aria-label="Sticky"]'], 'the date field once; the trap ends it')
          eq(t.problems.map((p) => [p.stop, p.what]), [[2, `Tab does not leave it (${A11Y.SAME_MAX} presses): a keyboard trap`]])
        } finally {
          await page.close()
        }
      })
      // --axe on a bare page: colour contrast in both themes (axe reads the
      // computed colours), the harness's overlay left out.
      {
        let axe = null
        try {
          axe = (await import('./preview/a11y.mjs')).loadAxe(fileURLToPath(new URL('..', import.meta.url)))
        } catch {}
        if (!axe) console.log('skip  --axe on a bare page (axe-core not found: npm i --no-save --no-package-lock axe-core)')
        else {
          await check('--axe (P7.3): colour contrast fails in light and in dark from the computed colours; best practice is a note; the overlay is left out', async () => {
            const A11Y = await import('./preview/a11y.mjs')
            for (const scheme of ['light', 'dark']) {
              const ctx = await browser.newContext({ colorScheme: scheme })
              const page = await ctx.newPage()
              try {
                await page.setContent(`<!doctype html><html lang="en"><head><title>T</title><style>
:root{--ink:#111;--paper:#fff;--dim:#777}@media (prefers-color-scheme: dark){:root{--ink:#eee;--paper:#1a1a1a;--dim:#4a4a4a}}
body{background:var(--paper);color:var(--ink)} .dim{color:var(--dim)}</style></head><body>
<main><h1>Contrast</h1><p class="dim">Faint words</p><p>Ink words</p></main><div>Outside a landmark</div>
<div data-preview-overlay style="color:#ddd;background:#fff">Overlay words</div></body></html>`)
                const r = A11Y.axeReport(await A11Y.runAxe(page, axe), { shot: `bare-${scheme}`, name: 'bare' })
                const cc = r.violations.find((v) => v.id === 'color-contrast')
                ok(cc && cc.nodeCount === 1 && cc.nodes[0].html.includes('Faint words'), `${scheme}: color-contrast on the faint words alone: ${JSON.stringify(r.violations.map((v) => [v.id, v.nodes.map((n) => n.html)]))}`)
                ok(r.bestPractice.some((v) => v.id === 'region'), `${scheme}: region (content outside a landmark) is best practice: ${r.bestPractice.map((v) => v.id)}`)
                eq(r.missing, [], `${scheme}: color-contrast ran`)
                const lines = A11Y.axeLines(r, `bare-${scheme}.axe.json`)
                ok(lines.problems.some((l) => l.startsWith('axe: 1 WCAG A/AA rule(s) fail: color-contrast (serious) x1')) && lines.notes.some((l) => l.startsWith('axe best practice: region')), JSON.stringify(lines))
              } finally {
                await ctx.close()
              }
            }
          })
        }
      }
    } finally {
      server.close()
      await browser.close()
    }
  }
}

// ------------------------------------------- accessibility (--axe, --aria, --focus-walk)

{
  const A11Y = await import('./preview/a11y.mjs')
  const R = await import('./preview/a11y-report.mjs')
  const { mkdtempSync, mkdirSync, writeFileSync, rmSync } = await import('node:fs')
  const { tmpdir } = await import('node:os')
  const { join } = await import('node:path')

  await check('--axe [notes], --focus-walk [<n>] [notes] (P7.3): the optional words; a target is never taken for one; a bad count is refused', () => {
    const p = (...argv) => A11Y.parseA11yFlag(argv, 0)
    eq([p('--axe'), p('--axe', 'notes', '/'), p('--axe', '/friends')], [{ value: { notes: false }, next: 0 }, { value: { notes: true }, next: 1 }, { value: { notes: false }, next: 0 }])
    eq([p('--focus-walk'), p('--focus-walk', '25', 'notes'), p('--focus-walk', 'notes'), p('--focus-walk', 'detail:Run')], [{ value: { n: 60, notes: false }, next: 0 }, { value: { n: 25, notes: true }, next: 2 }, { value: { n: 60, notes: true }, next: 1 }, { value: { n: 60, notes: false }, next: 0 }])
    for (const bad of ['0', '501']) {
      let threw = false
      try {
        p('--focus-walk', bad)
      } catch {
        threw = true
      }
      ok(threw, `--focus-walk ${bad} is refused`)
    }
    // Through shoot.mjs itself: the words are taken, and --list shoots nothing (no axe-core needed).
    const r = spawnSync(process.execPath, [fileURLToPath(new URL('./preview/shoot.mjs', import.meta.url)), '--list', '--axe', 'notes', '--aria', '--focus-walk', '40', 'notes', '/', '/friends'], { encoding: 'utf8' })
    eq([r.status, r.stdout.trim().split('\n').map((l) => l.split('\t')[0])], [0, ['home', 'friends']], r.stderr)
  })

  await check("--axe: a shot's report keeps WCAG A/AA apart from best practice, every node counted (50 kept), the criteria; the lines it adds", () => {
    const node = (i) => ({ target: [`.c${i}`], html: `<span class="c${i}">x</span>`, failureSummary: 'Fix any of the following:\n  Element has insufficient color contrast of 2.8', impact: 'serious' })
    const raw = {
      engine: '4.14.0',
      url: 'http://preview.test/',
      violations: [
        { id: 'region', impact: 'moderate', tags: ['cat.keyboard', 'best-practice'], help: 'All page content should be contained by landmarks', helpUrl: 'u2', nodes: [node(0)] },
        { id: 'color-contrast', impact: 'serious', tags: ['cat.color', 'wcag2aa', 'wcag143'], help: 'Elements must meet minimum color contrast ratio thresholds', helpUrl: 'u1', nodes: Array.from({ length: 60 }, (_, i) => node(i)) },
        { id: 'button-name', impact: 'critical', tags: ['cat.name-role-value', 'wcag2a', 'wcag412'], help: 'Buttons must have discernible text', helpUrl: 'u3', nodes: [node(1)] },
      ],
      incomplete: [{ id: 'th-has-data-cells', impact: 'serious', tags: ['wcag2a', 'wcag131'], help: 'Table headers', helpUrl: 'u4', nodes: [node(2)] }],
      passes: ['list', 'document-title'],
      inapplicable: ['video-caption'],
    }
    const r = A11Y.axeReport(raw, { shot: 'home-phone-dark', name: 'home', path: '/', screen: 'home', size: 'phone', theme: 'dark' })
    eq([r.tool, r.shot, r.mode, r.violations.map((v) => v.id), r.bestPractice.map((v) => v.id), r.incomplete.map((v) => v.id)], ['axe-core 4.14.0', 'home-phone-dark', 'problems', ['button-name', 'color-contrast'], ['region'], ['th-has-data-cells']], 'by impact: critical first')
    const cc = r.violations[1]
    eq([cc.nodeCount, cc.nodes.length, cc.wcag, cc.nodes[0].target, cc.nodes[0].summary.startsWith('Fix any')], [60, A11Y.AXE_NODES_KEPT, ['1.4.3'], ['.c0'], true])
    eq([r.missing, r.passes], [[], ['document-title', 'list']], 'color-contrast ran (it failed)')
    const lines = A11Y.axeLines(r, 'home-phone-dark.axe.json')
    eq(lines.problems, ['axe: 2 WCAG A/AA rule(s) fail: button-name (critical) x1, color-contrast (serious) x60 (home-phone-dark.axe.json)'])
    eq(lines.notes, ['axe best practice: region (moderate) x1 (home-phone-dark.axe.json)', 'axe needs review: th-has-data-cells (serious) x1 (home-phone-dark.axe.json)'])
    const asNotes = A11Y.axeLines(A11Y.axeReport(raw, { shot: 's' }, { notes: true }), 's.axe.json')
    eq([asNotes.problems.length, asNotes.notes.length], [0, 3], '--axe notes')
    const none = A11Y.axeReport({ ...raw, violations: [], incomplete: [], passes: ['list'] }, { shot: 's' })
    eq(A11Y.axeLines(none, 's.axe.json').problems, ['axe: color-contrast did not run (s.axe.json)'], 'a shot whose colours were never checked is a problem')
  })

  await check('a11y-report.mjs (P7.3): synthetic shots gathered by rule (counts, impact, a sample target and its html, the shots) and by screen; the CLI writes <dir>/a11y-report.md', () => {
    const dir = mkdtempSync(join(tmpdir(), 'a11y-report-'))
    try {
      const meta = (name, size, theme, extra = {}) => ({ shot: `${name}-${size}-${theme}`, name, png: `${name}-${size}-${theme}.png`, path: name === 'home' ? '/' : '/friends', screen: name, size, theme, ...extra })
      const cc = (n, target) => ({ id: 'color-contrast', impact: 'serious', help: 'Elements must meet minimum color contrast ratio thresholds', helpUrl: 'https://dequeuniversity.com/rules/axe/4.14/color-contrast', wcag: ['1.4.3'], tags: ['wcag2aa', 'wcag143'], nodeCount: n, nodes: Array.from({ length: n }, () => ({ target: [target], html: '<span class="dim">6 to go</span>', summary: 'Fix any of the following:\n  Element has insufficient color contrast of 3.1' })) })
      const axe = (m, violations, bestPractice = [], incomplete = []) => ({ tool: 'axe-core 4.14.0', ...m, mode: 'problems', missing: [], violations, bestPractice, incomplete, passes: [], inapplicable: [] })
      mkdirSync(join(dir, 'dark'))
      writeFileSync(join(dir, 'home-phone-light.axe.json'), JSON.stringify(axe(meta('home', 'phone', 'light'), [])))
      writeFileSync(join(dir, 'dark', 'home-phone-dark.axe.json'), JSON.stringify(axe(meta('home', 'phone', 'dark'), [cc(3, '._dim_1')])))
      writeFileSync(join(dir, 'friends-desktop-dark.axe.json'), JSON.stringify(axe(meta('friends', 'desktop', 'dark'), [cc(1, '._dim_1')], [{ id: 'region', impact: 'moderate', help: 'All page content should be contained by landmarks', wcag: [], nodeCount: 2, nodes: [{ target: ['div.toast'], html: '<div class="toast">', summary: 'Fix' }] }])))
      const stop = (i, role, name, extra = {}) => ({ i, tag: 'a', role, name, selector: `nav > a.s${i}`, box: { x: 0, y: 0, w: 44, h: 44 }, viewport: 'in', ring: { drawn: 'yes', how: [] }, covered: null, problems: [], notes: [], ...extra })
      writeFileSync(
        join(dir, 'home-phone-light.focus.json'),
        JSON.stringify({
          ...meta('home', 'phone', 'light'),
          mode: 'problems',
          limit: 60,
          ended: 'focus left the document',
          stops: [stop(0, 'link', 'Skip to content'), stop(1, 'button', 'Mute', { ring: { drawn: 'no', how: [] } }), stop(2, 'link', 'Blocked accounts', { covered: { by: 'nav._bar[aria-label="Main"]', position: 'fixed' } })],
          problems: [
            { stop: 1, what: 'no visible focus indicator' },
            { stop: 2, what: 'covered by a fixed element (nav._bar[aria-label="Main"])' },
          ],
          notes: [{ stop: 0, what: 'partly covered: 1 of 4 points under a fixed element (nav._bar)' }],
        }),
      )
      writeFileSync(join(dir, 'broken.axe.json'), '{ not json')
      const files = R.collectA11yFiles(dir)
      eq([files.axe.map((e) => e.file), files.focus.length, files.bad.map((b) => b.file)], [['dark/home-phone-dark.axe.json', 'friends-desktop-dark.axe.json', 'home-phone-light.axe.json'], 1, ['broken.axe.json']])
      const md = R.buildA11yReport(files, { dir: 'shots' })
      for (const want of [
        '# Accessibility report',
        '`shots`: 3 shots; 3 axe runs (axe-core 4.14.0: WCAG 2.0, 2.1 and 2.2 A and AA, best practice as notes), 1 focus walk.',
        '| WCAG A/AA violations | 1 | 4 | 2 of 3 |',
        '| Best practice (notes) | 1 | 2 | 1 of 3 |',
        'Focus walk: 3 stops in 1 shot; 2 problems in 1 shot (no visible focus indicator 1, covered by a fixed or sticky element 1, off-screen 0, keyboard trap 0).',
        '**Unreadable:** `broken.axe.json`',
        '### `color-contrast` · serious · 4 nodes in 2 shots (2 screens)',
        'Elements must meet minimum color contrast ratio thresholds (WCAG 1.4.3) · <https://dequeuniversity.com/rules/axe/4.14/color-contrast>',
        '- `._dim_1`: 2 shots',
        'Sample, from `friends-desktop-dark`: `._dim_1`',
        '<span class="dim">6 to go</span>',
        '> Element has insufficient color contrast of 3.1',
        'Shots: `friends-desktop-dark` (1), `home-phone-dark` (3)',
        '### `region` · moderate · 2 nodes in 1 shot (1 screen)',
        '### no visible focus indicator: 1 stop in 1 shot',
        '| `home-phone-light` | 2 | button | "Mute" | `nav > a.s1` |',
        '### covered by a fixed element: 1 stop in 1 shot',
        '| `home-phone-light` | 3 | link | "Blocked accounts" | `nav._bar[aria-label="Main"]` |',
        '| partly covered | 1 | 1 | `home-phone-light` stop 1 "Skip to content" |',
        '### `home` · `/` · data-screen `home`',
        '| `home-phone-dark` | color-contrast (3) | 0 | 0 | – | – | – |',
        '| `home-phone-light` | 0 | 0 | 0 | 3 | no visible focus indicator (stop 2), covered by a fixed element (stop 3) | focus left the document |',
        '### `friends` · `/friends` · data-screen `friends`',
      ])
        ok(md.includes(want), `the report has: ${want}\n---\n${md}`)
      ok(md.indexOf('### `friends`') < md.indexOf('### `home` ·'), 'screens in order')
      eq(R.buildA11yReport(R.collectA11yFiles(dir), { dir: 'shots' }), md, 'deterministic')
      const cli = spawnSync(process.execPath, [fileURLToPath(new URL('./preview/a11y-report.mjs', import.meta.url)), dir], { encoding: 'utf8' })
      eq(cli.status, 0, cli.stderr)
      ok(cli.stdout.includes('3 axe file(s), 2 with WCAG A/AA violations (2 rule hit(s)); 1 focus walk(s), 2 problem stop(s); 1 unreadable'), cli.stdout)
      eq(readFileSync(join(dir, 'a11y-report.md'), 'utf8'), R.buildA11yReport(files, { dir }), 'the file it wrote')
      const empty = mkdtempSync(join(tmpdir(), 'a11y-empty-'))
      const none = spawnSync(process.execPath, [fileURLToPath(new URL('./preview/a11y-report.mjs', import.meta.url)), empty], { encoding: 'utf8' })
      rmSync(empty, { recursive: true, force: true })
      ok(none.status === 1 && none.stderr.includes('no *.axe.json or *.focus.json'), 'a folder with nothing to gather')
    } finally {
      rmSync(dir, { recursive: true, force: true })
    }
  })

  await check('--axe, --aria, --focus-walk and a11y-report.mjs are in --help and the README', () => {
    const readme = readFileSync(fileURLToPath(new URL('./preview/README.md', import.meta.url)), 'utf8')
    const help = spawnSync(process.execPath, [fileURLToPath(new URL('./preview/shoot.mjs', import.meta.url)), '--help'], { encoding: 'utf8' }).stdout
    for (const [file, text] of [['README.md', readme], ['--help', help]]) for (const w of ['--axe [notes]', '--aria', '--focus-walk [n] [notes]', 'a11y-report.mjs', 'AXE_CORE', 'npm i --no-save']) ok(text.includes(w), `${file} mentions ${w}`)
  })
}

await check('PREVIEW_URL: a reused server is refused when its VITE_* settings do not fit the run', () => {
  const o = { origin: 'http://127.0.0.1:3000', bffPath: '/__bff', appviewPath: A.APPVIEW_PATH }
  const lit = { VITE_BACKEND_URL: 'http://127.0.0.1:3000/__bff', VITE_SUPABASE_URL: `http://127.0.0.1:3000${A.APPVIEW_PATH}`, VITE_SUPABASE_ANON_KEY: 'k' }
  const dark = { VITE_BACKEND_URL: 'http://127.0.0.1:3000/__bff' }
  eq([F.serverEnvProblems(lit, { ...o, social: true }).length, F.serverEnvProblems(dark, { ...o, social: false }).length], [0, 0], 'fits')
  eq([F.serverEnvProblems(dark, { ...o, social: true }).length, F.serverEnvProblems(lit, { ...o, social: false }).length], [1, 1], 'mismatches')
  eq(F.serverEnvProblems({ VITE_BACKEND_URL: 'http://elsewhere/__bff' }, { ...o, social: false }).length, 1, 'the BFF')
  eq(F.serverEnvProblems(null, { ...o, social: true }), [], 'unreadable: not checked')
})

await check('nothing after now: at 12:00 nobody else has a record, a row or a notification dated later, and nothing hangs off a missing record', async () => {
  const noon = new Date('2026-10-18T12:00')
  const b = buildFixture(PREVIEW_DID, noon)
  const sf = S.buildSocialFixture(b, noon)
  const v = A.buildAppView(sf, { warn: () => {} })
  const later = (t) => t && Date.parse(t) > noon.getTime()
  const others = Object.entries(sf.repos).filter(([d]) => d !== PREVIEW_DID)
  const late = others.flatMap(([, cols]) => Object.values(cols).flat()).filter((r) => ['createdAt', 'endedAt', 'finishedAt', 'updatedAt'].some((k) => later(r.value?.[k])))
  eq(late.map((r) => r.uri), [], 'records')
  eq(sf.own.filter((o) => later(o.value.createdAt)), [], "Alex's own")
  for (const [t, rows] of v.tables) {
    if (t === 'trackerapp_supporters') continue
    eq(rows.filter((r) => r.did !== PREVIEW_DID && later(r.indexed_at)).map((r) => r.uri || r.id), [], t)
  }
  eq(v.tables.get('trackerapp_notifications').filter((n) => later(n.indexed_at) || later(n.created_at)).length, 0, 'notifications')
  // Every like, reply and join points at something that exists.
  const uris = new Set(Object.values(sf.repos).flatMap((cols) => Object.values(cols).flat().map((r) => r.uri)))
  for (const r of others.flatMap(([, cols]) => [...(cols['to.atpota.tracker.like'] || []), ...(cols['to.atpota.tracker.comment'] || [])])) ok(uris.has(r.value.subject), `${r.uri} -> ${r.value.subject}`)
  for (const r of others.flatMap(([, cols]) => cols['to.atpota.tracker.challengeParticipant'] || [])) ok(uris.has(r.value.tracker), `${r.uri} -> ${r.value.tracker}`)
  // Mira's evening and Tomas's 09:15 follow haven't happened; Jonas's morning has.
  const mira = (sf.repos[MIRA][ENTRY] || []).filter((e) => e.value.date === '2026-10-18')
  eq(mira.length, 0, "Mira's evening")
  ok(sf.repos[did('jonas')][ENTRY].some((e) => e.value.date === '2026-10-18'), "Jonas's morning")
  ok((sf.repos[did('tomas')]['to.atpota.tracker.follow'] || []).some((f) => f.value.subject === PREVIEW_DID), "Tomas's follow (09:15) is there by noon")
  const early = S.buildSocialFixture(buildFixture(PREVIEW_DID, new Date('2026-10-18T09:00')), new Date('2026-10-18T09:00'))
  ok(!(early.repos[did('tomas')]['to.atpota.tracker.follow'] || []).some((f) => f.value.subject === PREVIEW_DID), '… and not at 09:00')
})

await check('deterministic: the same moment gives the same fixture and the same tables', () => {
  const again = S.buildSocialFixture(buildFixture(PREVIEW_DID, now), now)
  eq(JSON.stringify(again.repos) === JSON.stringify(social.repos), true, 'repos')
  const av2 = A.buildAppView(again)
  eq(JSON.stringify([...av2.tables]) === JSON.stringify([...av.tables]), true, 'tables')
  eq(JSON.stringify(av2.views) === JSON.stringify(av.views), true, 'views')
})

// ------------------------------------------------------------------ --spaces
//
// The fakes against the app's own code: BackendOAuthClient (its agent's
// space and memberspace methods, readSpace, groupHost; the constructor reads
// import.meta.env, so the instance is made from its prototype),
// services/spaceService.js and state/spaceStore.js, with the global fetch
// answered by one spaces.mjs world.
const PF = await import('./preview/fixture.mjs')
const SP = await import('./preview/spaces.mjs')
const { BackendOAuthClient, normalizeCapabilities } = await import('../oauth-client-backend.js')
const svc = await import('../src/services/spaceService.js')
const store = await import('../src/state/spaceStore.js')
const SELF = { did: PREVIEW_DID, handle: PF.PREVIEW_HANDLE, displayName: PF.PREVIEW_DISPLAY_NAME }
const T = PF.SPACE_NS

function spacesWorld(variant = '', { groups = null } = {}) {
  const sf = PF.buildSpaceFixture(PREVIEW_DID, now, { variant })
  const problems = []
  const world = SP.makeSpacesWorld(sf, { self: SELF, groups, onProblem: (m) => problems.push(m) })
  // shoot.mjs#handleBff's routes, as the browser's fetch reaches them.
  const fetch = async (url, init = {}) => {
    const u = new URL(url)
    const route = u.pathname.slice('/__bff'.length)
    let r
    if (route === '/oauth/proxy') {
      let body = {}
      try {
        body = JSON.parse(init.body || '{}')
      } catch {}
      r = world.proxy((init.headers || {})['X-XRPC-Method'], { http: init.method || 'GET', params: Object.fromEntries(u.searchParams.entries()), body }) || { status: 200, body: JSON.stringify({ success: true, data: {} }) }
    } else if (route === '/spaces/read') r = world.read(init.body)
    else if (route === '/groups/host') r = await world.groupHost(init.body)
    else throw new Error(`the check's fetch has no ${route}`)
    return new Response(r.body, { status: r.status, headers: { 'content-type': 'application/json' } })
  }
  const client = Object.assign(Object.create(BackendOAuthClient.prototype), {
    backendUrl: 'http://preview.test/__bff',
    sessionToken: 'preview-check',
    userDid: PREVIEW_DID,
    session: { did: PREVIEW_DID },
    capabilities: normalizeCapabilities(SP.sessionCapabilities(PREVIEW_DID, { spaces: true })),
    offline: false,
    needsSignIn: false,
    signInReason: null,
    _listeners: new Set(),
  })
  client.agent = client._buildAgent()
  const group = (key) => sf.groups.find((g) => g.key === key)
  return { sf, world, client, problems, fetch, group }
}
async function withFetch(w, fn) {
  const saved = globalThis.fetch
  globalThis.fetch = w.fetch
  try {
    return await fn()
  } finally {
    globalThis.fetch = saved
  }
}
async function caught(p) {
  try {
    await p
  } catch (e) {
    return e
  }
  return null
}
const listNames = (...args) => {
  const r = spawnSync(process.execPath, [fileURLToPath(new URL('./preview/shoot.mjs', import.meta.url)), '--list', ...args], { encoding: 'utf8' })
  return { status: r.status, names: r.stdout.trim().split('\n').filter(Boolean).map((l) => l.split('\t')[0]), stderr: r.stderr }
}

await check('--spaces [words] (read ahead, as --clock), --groups error|hold|truncated, the file names and the group: and space: shortcuts', () => {
  eq([undefined, '/friends/groups', 'group:Rainshadow riders', '--social', 'lookup-off,invitee'].map(SP.parseSpacesArg), [
    { value: 'on', take: false },
    { value: 'on', take: false },
    { value: 'on', take: false },
    { value: 'on', take: false },
    { value: 'invitee,lookup-off', take: true },
  ])
  for (const bad of ['invitees', 'refused,nope']) {
    let threw = false
    try {
      SP.parseSpacesArg(bad)
    } catch {
      threw = true
    }
    ok(threw, `--spaces ${bad} is refused`)
  }
  eq(SP.parseGroups('hold'), 'hold')
  eq(SP.parseGroups('truncated'), 'truncated')
  eq(F.flagSuffix({ groups: 'error' }), '-groups-error')
  const base = listNames('--spaces', '/settings', '/settings/spaces', 'group:Rainshadow riders', 'group:crew', 'space:Ridge 200 km', 'space:Resting pulse')
  eq(base.status, 0, base.stderr)
  eq(base.names, ['settings-with-spaces', 'settings-spaces-with-spaces', 'group-rainshadow-riders-with-spaces', 'group-morning-run-crew-with-spaces', 'space-permalink-wren-challenge-ridge-200-km', 'space-tracker-resting-pulse'])
  const words = listNames('--spaces', 'refused,lookup-off', '/friends/groups', 'group:Harbour rowers', 'space:Rowing')
  eq(words.names, ['friends-groups-with-spaces-refused-lookup-off', 'group-harbour-rowers-with-spaces-refused-lookup-off', 'space-tracker-rowing-refused-lookup-off'])
  eq(listNames('--spaces', '--groups', 'hold', '/friends/groups').names, ['friends-groups-with-spaces-groups-hold'])
  eq(listNames('--spaces', 'wildcard', '/settings/spaces').names, ['settings-spaces-with-spaces-wildcard'])
  ok(listNames('--spaces', 'pds-off,scope', '/settings/spaces').stderr.includes('one gate at most'), 'two gates are refused')
  const missing = listNames('--spaces', 'group:Sunday swim')
  ok(missing.status === 1 && missing.stderr.includes('invitee adds Sunday swim'), `a variant's group without its word: ${missing.stderr.trim()}`)
  const lone = listNames('--groups', 'error', '/friends/groups')
  ok(lone.status === 1 && lone.stderr.includes('--groups needs --spaces'), lone.stderr.trim())
  // Every group the fixture names has a state, a page and a space URI of its kind.
  const all = PF.buildSpaceFixture(PREVIEW_DID, now, { variant: 'invitee,refused' }).groups
  eq(all.map((g) => `${g.key}:${g.state}`), ['crew:yours', 'rainshadow:added-private', 'tidepool:not-added-can-add', 'lantern:not-added-cannot-add', 'quarry:stuck', 'commons:open', 'sunday:invitee', 'hill:removed', 'harbour:left', 'track:deleted', 'dune:deactivated', 'orchard:closed-to-members'])
  for (const g of all) eq(g.uri.split('/')[4], g.kind === 'own' ? T.group : T.hostedGroup, g.name)
})

await check('the session and the probe: the typed grants as issued cover all three types and a group host; listSpaces filtered, the unfiltered call refused; simplespace refused and recorded', async () => {
  const caps = normalizeCapabilities(SP.sessionCapabilities(PREVIEW_DID, { spaces: true }))
  eq([caps.spaces, caps.spaceTypes, caps.spacesEnv, caps.spacesRefused, caps.groups, caps.spacesWildcard, caps.groupHosts], [true, { personal: true, group: true, hostedGroup: true }, true, false, true, false, ['opensocial.fyi']])
  eq(svc.capabilityReason(normalizeCapabilities(SP.sessionCapabilities(PREVIEW_DID))), 'env-off', 'spaces off on the server')
  ok(SP.grantedScope(PREVIEW_DID).includes(`space:${T.group}?authority=*&`) && SP.grantedScope(PREVIEW_DID).includes(`collection=${PF.NS}.membership`), 'the group grant comes back with its collections, membership among them')
  const w = spacesWorld()
  await withFetch(w, async () => {
    eq(await svc.probeSupport(w.client, { force: true, did: PREVIEW_DID }), { supported: true, reason: null })
    eq(await svc.listSpaces(w.client.agent, { spaceType: T.personal, did: PREVIEW_DID }), [w.sf.personalUri])
    eq(await svc.listSpaces(w.client.agent, { spaceType: T.group }), [w.sf.groupUri])
    eq(await svc.listSpaces(w.client.agent, { spaceType: T.hostedGroup }), [w.group('rainshadow').uri], 'the hosted group you wrote into')
    eq(w.problems, [], 'nothing refused so far')
    const unfiltered = await caught(w.client.agent.com.atproto.space.listSpaces({ limit: 1 }))
    eq([unfiltered?.status, unfiltered?.code], [400, 'InvalidRequest'], "the real proxy's refusal")
    const personal = await caught(w.client.agent.com.atproto.space.listSpaces({ spaceType: T.personal }))
    eq([personal?.status, personal?.code, svc.looksScopeMissing(personal)], [403, 'ScopeMissingError', true], "the alpha's, for the personal type without did")
    const simple = await caught(w.client.proxyCall('POST', 'com.atproto.simplespace.createSpace', {}, { type: T.group }))
    eq([simple?.status, simple?.code], [400, 'MethodNotSupported'], "what the real proxy answers: it isn't on its list")
    const credential = await caught(w.client.proxyCall('GET', 'com.atproto.space.getDelegationToken', { space: w.sf.groupUri }))
    eq([credential?.status, credential?.code], [400, 'MethodNotSupported'], 'the credential methods never pass the proxy')
    eq(w.problems.length, 4, `each one is a problem of the run: ${w.problems.join(' | ')}`)
  })
  // The gates: what the sign-in or the PDS says, as the probe reads it (utils/spacesView.js#spaceGate words each).
  const reason = (gate) => svc.capabilityReason(normalizeCapabilities(SP.sessionCapabilities(PREVIEW_DID, { spaces: gate })))
  eq(['not-granted', 'signin-refused', 'wildcard', 'pds-off', 'scope'].map(reason), ['not-granted', 'refused', null, null, null])
  eq(normalizeCapabilities(SP.sessionCapabilities(PREVIEW_DID, { spaces: 'wildcard' })).spacesWildcard, true, 'the space:* grant')
  for (const [gate, want] of [
    ['pds-off', 'pds'],
    ['scope', 'scope'],
  ]) {
    const g = spacesWorld(gate)
    await withFetch(g, async () => eq((await svc.probeSupport(g.client, { force: true, did: PREVIEW_DID })).reason, want, gate))
    eq(g.problems, [], `${gate}: the PDS's answer, not a failure`)
    eq(SP.spacesDeviceStorage(g.sf).remove, [`tracker-spaces-${PREVIEW_DID}`], `${gate}: no spaces cache (they never worked here)`)
  }
  // Spaces off on the server: every space method 501 (held, not a failure), the two reads 404.
  const offProblems = []
  const off = SP.makeSpacesWorld(null, { self: SELF, onProblem: (m) => offProblems.push(m) })
  eq(off.proxy('com.atproto.space.putRecord', { http: 'POST', body: { space: w.sf.personalUri, repo: PREVIEW_DID, collection: `${PF.NS}.number`, rkey: 'x', record: {} } }).status, 501)
  eq([off.read('{}').status, (await off.groupHost('{}')).status], [404, 404])
  eq(off.proxy('com.atproto.repo.listRecords', { http: 'GET', params: { repo: PREVIEW_DID, collection: `${PF.NS}.number` } }), null, "the account's own PDS answers the rest")
  eq(offProblems, [])
})

await check('a group made in the app: created with its policy, named, members published as records, the owner-only calls; who joined; Join; a refusal; Delete what I wrote; a deleted group', async () => {
  const w = spacesWorld('invitee,refused')
  const MEMBER = PF.MEMBER_NSID
  const [rowan, imani] = PF.SPACE_MEMBERS
  await withFetch(w, async () => {
    const agent = w.client.agent
    eq(await svc.ensurePersonalSpace(agent, PREVIEW_DID), w.sf.personalUri, 'SpaceAlreadyExists is success')
    const made = await svc.createGroupSpace(agent, PREVIEW_DID, { skey: '3zzpreviewgrp' })
    eq(made, `at://${PREVIEW_DID}/space/${T.group}/3zzpreviewgrp`)
    eq((await svc.getSpace(agent, made)).policy, { $type: 'com.atproto.memberspace.policy', publishMembers: true })
    await svc.writeSpaceDescriptor(agent, PREVIEW_DID, made, { name: 'Test group' })
    await svc.putMember(agent, made, rowan.did, { me: PREVIEW_DID })
    eq(w.world.inspect.rows(made, PREVIEW_DID, MEMBER).map((r) => r.rkey), [rowan.did], 'published')
    eq((await svc.listMembers(agent, made)).map((m) => m.did), [rowan.did])
    await svc.removeMember(agent, made, rowan.did, { me: PREVIEW_DID })
    eq([w.world.inspect.rows(made, PREVIEW_DID, MEMBER).length, (await svc.listMembers(agent, made)).length], [0, 0])
    eq(await svc.loadSpaceLabel(w.client, made), 'Test group')
    // The owner's list (listMembers), and who has joined (the writer set).
    const crew = await svc.loadGroupMembers(w.client, w.sf.groupUri, { me: PREVIEW_DID })
    eq(crew.members.map((m) => [m.did.split('7').pop(), m.joined, m.owner]), [['fixturez', true, true], ['rowan', true, false], ['imani', true, false], ['sol', false, false]])
    // Someone else's group: their list is theirs alone; you read the published records.
    const sunday = w.group('sunday').uri
    const notMine = await caught(agent.com.atproto.memberspace.listMembers({ space: sunday }))
    eq([notMine?.status, notMine?.code], [400, 'NotSpaceOwner'])
    ok(w.problems.at(-1).includes('NotSpaceOwner'), 'an owner-only call on a group someone else made is a problem of the run')
    eq(await svc.loadSpaceLabel(w.client, sunday), 'Sunday swim')
    eq((await svc.loadGroupMembers(w.client, sunday, { me: PREVIEW_DID })).members.map((m) => m.did), [imani.did, rowan.did], 'you were added, and only the joined show to a member')
    ok(!(await svc.listSpaces(agent, { spaceType: T.group })).includes(sunday), "not listed: you haven't written into it")
    await svc.putSpaceRecord(agent, sunday, PREVIEW_DID, `${PF.NS}.membership`, 'self', { $type: `${PF.NS}.membership`, createdAt: now.toISOString() })
    ok((await svc.listSpaces(agent, { spaceType: T.group })).includes(sunday), 'Join: listed from now on')
    eq((await svc.loadGroupMembers(w.client, sunday, { me: PREVIEW_DID })).members.map((m) => m.did), [imani.did, PREVIEW_DID, rowan.did], 'and joined')
    const board = await svc.loadSpaceChallengeField(w.client, sunday, 'number')
    eq([board.participants.length, board.trackers.length, board.writers.length], [2, 2, 3])
    // Imani took you off Hill repeats: refused, yours still there, then deleted.
    const hill = w.group('hill').uri
    const refused = await caught(svc.readAcrossMembers(w.client, hill, [`${PF.NS}.folder`]))
    eq([refused?.code, refused?.refused], ['SpaceRefused', 'not-member'])
    ok((await svc.listSpaces(agent, { spaceType: T.group })).includes(hill), 'your PDS still lists it')
    eq([(await svc.listSpaceRecords(agent, hill, PREVIEW_DID, `${PF.NS}.number`)).length, (await svc.listSpaceRecords(agent, hill, PREVIEW_DID, `${PF.NS}.entry`)).length], [1, 3])
    await svc.clearMySpaceRecords(agent, hill, PREVIEW_DID)
    eq([(await svc.listSpaceRecords(agent, hill, PREVIEW_DID, `${PF.NS}.number`)).length, (await svc.listSpaceRecords(agent, hill, PREVIEW_DID, `${PF.NS}.entry`)).length], [0, 0])
    ok((await svc.listSpaces(agent, { spaceType: T.group })).includes(hill), 'and lists it after, for good')
    // A deleted group: gone from your list, and a read says so.
    await svc.deleteSpace(agent, made)
    ok(!(await svc.listSpaces(agent, { spaceType: T.group })).includes(made), 'deleted')
    eq((await caught(svc.readAcrossMembers(w.client, made, [`${PF.NS}.folder`])))?.refused, 'deleted')
    // The member records are the PDS's to write; the app's write of one is refused (by the proxy first).
    const direct = await caught(svc.putSpaceRecord(agent, w.sf.groupUri, PREVIEW_DID, MEMBER, rowan.did, { $type: MEMBER, read: true, write: true }))
    eq(direct?.status, 400)
    eq(w.problems.length, 2, w.problems.join(' | '))
  })
})

await check('Open Social groups as the data layer reads them: the five states, adding the app (added, stuck, forbidden), the roster, a board across members, a group you left, --groups error', async () => {
  const w = spacesWorld('refused')
  const did = (key) => w.group(key).did
  await withFetch(w, async () => {
    const { rows, truncated, partial } = await svc.loadHostedGroups(w.client, { also: [did('harbour')] })
    eq([truncated, partial], [false, false])
    const state = Object.fromEntries(rows.map((r) => [r.handle.split('.')[0], [r.listed, r.added, r.private, r.open, r.canAdd, r.vouched]]))
    // The host lists them by DID; the one you left comes last (`also`).
    eq(state, {
      'commons-garden': [true, true, false, true, false, true],
      'lantern-hikers': [true, false, false, false, false, true],
      // Readable by its admins only: the host shows a member nothing of who reads it.
      'orchard-walkers': [true, true, false, false, false, true],
      quarry: [true, false, false, false, true, true],
      'rainshadow-riders': [true, true, true, false, false, true],
      tidepool: [true, false, false, false, true, true],
      'harbour-rowers': [false, false, false, false, false, false],
    }, '[listed, added, private, open, canAdd, vouched]')
    const rain = rows.find((r) => r.did === did('rainshadow'))
    eq([rain.name, rain.url, rain.host, rain.memberCount], ['Rainshadow riders', 'https://rainshadow-riders.opensocial.fyi', 'opensocial.fyi', 3])
    eq(rain.roster.map((m) => [m.handle, m.roles.join()]), [['alexrivera.bsky.social', 'member'], ['wren.tracker.test', 'admin,member'], ['dara.tracker.test', 'member']])
    eq(rows.find((r) => r.did === did('tidepool')).url, 'https://tidepool.example/', "the group's own site")
    // Its challenge, read across the three members.
    const field = await svc.loadSpaceChallengeField(w.client, w.group('rainshadow').uri, 'number')
    eq([field.participants.length, field.trackers.length, field.writers.length, Object.keys(field.entriesByTracker).length], [3, 3, 3, 3])
    // Adding the app: Tidepool turns added; Quarry is stuck; Lantern isn't yours to add.
    eq(await svc.addAppToGroup(w.client, did('tidepool')), { uri: w.group('tidepool').uri })
    eq((await svc.loadHostedGroup(w.client, did('tidepool'))).added, true, 'listed in its index now')
    const again = await caught(svc.addAppToGroup(w.client, did('tidepool')))
    eq(again, null, 'adding it twice is success')
    const stuck = await caught(svc.addAppToGroup(w.client, did('quarry')))
    eq([stuck?.code, stuck?.refused], ['GroupRefused', 'stuck'])
    const forbidden = await caught(svc.addAppToGroup(w.client, did('lantern')))
    eq([forbidden?.code, forbidden?.refused], ['GroupRefused', 'forbidden'])
    // Harbour rowers, left on its site: not listed, no roster, its read refused; your records still there.
    ok(!(await w.client.groupHost('getActorGroups', {})).groups.some((g) => g.did === did('harbour')), 'not listed')
    eq((await caught(svc.readAcrossMembers(w.client, w.group('harbour').uri, [`${PF.NS}.challenge`])))?.refused, 'not-member')
    eq((await svc.listSpaceRecords(w.client.agent, w.group('harbour').uri, PREVIEW_DID, `${PF.NS}.entry`)).length, 3)
    // A group no configured host has, and a request the backend refuses.
    eq((await caught(svc.loadHostedGroup(w.client, 'did:plc:nobody')))?.refused, 'unknown-host')
    eq((await caught(w.client.groupHost('getGroup', { group: did('rainshadow'), extra: 1 })))?.status, 400)
    eq(w.problems.length, 1, w.problems.join(' | '))
  })
  const down = spacesWorld('', { groups: 'error' })
  await withFetch(down, async () => {
    const e = await caught(svc.loadHostedGroups(down.client))
    eq([e?.status, e?.code], [502, 'host-unreachable'])
    eq((await caught(svc.readAcrossMembers(down.client, down.group('rainshadow').uri, [`${PF.NS}.challenge`])))?.code, 'host-unreachable', 'a roster it can’t read is never everyone')
    eq((await svc.readAcrossMembers(down.client, down.sf.groupUri, [`${PF.NS}.challenge`])).records.length, 1, 'your own groups still read')
  })
  // --groups truncated: the list says there are more than it read; each group still reads.
  const many = spacesWorld('', { groups: 'truncated' })
  await withFetch(many, async () => {
    const { rows, truncated } = await svc.loadHostedGroups(many.client)
    eq([truncated, rows.length], [true, 5])
    // With the cursor the backend gives then, which its own client reads back.
    const first = await many.client.groupHost('getActorGroups', {})
    const next = await many.client.groupHost('getActorGroups', { cursor: first.cursor })
    eq([typeof first.cursor, next.groups.length, next.truncated], ['string', 0, false])
    eq((await svc.loadHostedGroup(many.client, many.group('rainshadow').did)).added, true)
    eq(many.problems.length, 0, many.problems.join(' | '))
  })
})

await check('spaceStore over the fakes: the rows of both kinds, writable groups, adding the app, the stuck one this device remembers, invitee and Join, refused and Delete what I wrote, lookup off then on', async () => {
  const mem = new Map()
  const hadStorage = 'localStorage' in globalThis
  globalThis.localStorage = { getItem: (k) => (mem.has(k) ? mem.get(k) : null), setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k), clear: () => mem.clear() }
  const boot = async (variant) => {
    store.resetSpaces({ forgetCache: true })
    mem.clear()
    const w = spacesWorld(variant)
    const device = SP.spacesDeviceStorage(w.sf)
    for (const [k, v] of Object.entries(device.set)) mem.set(k, v)
    globalThis.fetch = w.fetch
    await store.initSpaces(w.client, PREVIEW_DID)
    await store.refreshHosted()
    return w
  }
  const keyOf = (w, uri) => w.sf.groups.find((g) => g.uri === uri)?.key
  const saved = globalThis.fetch
  try {
    let w = await boot('')
    let s = store.getSpaceState()
    eq([s.status, s.supported, s.reason, s.lookup, s.hosted.status], ['ready', true, null, true, 'ready'])
    eq(s.groups.map((g) => `${keyOf(w, g.uri)}:${g.kind}`), ['crew:own', 'rainshadow:hosted', 'commons:hosted', 'lantern:hosted', 'quarry:hosted', 'tidepool:hosted'])
    const row = (key) => store.groupRowFor(w.group(key).uri)
    eq([row('crew').mine, row('rainshadow').joined, row('rainshadow').added, row('commons').open, row('quarry').stuck, row('tidepool').canAdd, row('lantern').canAdd], [true, true, true, true, true, true, false])
    eq(store.writableGroups().map((g) => keyOf(w, g.uri)), ['crew', 'rainshadow'], 'yours, and the added members-only one')
    eq(store.allSpaceUris(), [w.sf.personalUri, w.sf.groupUri, w.group('rainshadow').uri])
    eq((await store.addAppToGroup(w.group('tidepool').did)).ok, true)
    eq(store.writableGroups().map((g) => keyOf(w, g.uri)), ['crew', 'rainshadow', 'tidepool'], 'added, so a place for private data')
    eq((await store.addAppToGroup(w.group('quarry').did)).stuck, true)
    eq(w.problems, [])

    w = await boot('invitee')
    const sunday = w.group('sunday').uri
    eq(store.groupRowFor(sunday), null, 'not in your list')
    eq((await store.openGroup(sunday)).status, 'invitee')
    eq((await store.joinGroup(sunday)).ok, true)
    ok(store.allSpaceUris().includes(sunday), 'read from now on')
    eq(w.world.inspect.rows(sunday, PREVIEW_DID).map((r) => r.collection), [`${PF.NS}.membership`])

    w = await boot('refused')
    const hill = w.group('hill').uri
    const harbour = w.group('harbour').uri
    s = store.getSpaceState()
    ok(store.allSpaceUris().includes(hill) && store.allSpaceUris().includes(harbour), 'your records there are still read')
    eq([store.isGroupClosed(harbour), store.groupRowFor(harbour).vouched], [true, false], 'the host no longer lists you')
    await caught(svc.readAcrossMembers(w.client, hill, [`${PF.NS}.folder`]))
    eq([store.getSpaceState().refusedBySpace[hill], store.isGroupClosed(hill)], ['not-member', true])
    // The other three closed ones, as their first read finds them.
    for (const [key, code] of [
      ['track', 'deleted'],
      ['dune', 'deactivated'],
      ['orchard', 'not-member'],
    ]) {
      const uri = w.group(key).uri
      ok(store.allSpaceUris().includes(uri), `${key}: your records there are still read`)
      eq((await caught(svc.readAcrossMembers(w.client, uri, [`${PF.NS}.challenge`])))?.refused, code, key)
      eq(store.getSpaceState().refusedBySpace[uri], code, `${key}: noted`)
    }
    eq([store.groupRowFor(w.group('orchard').uri).vouched, store.groupRowFor(w.group('dune').uri).deactivated], [true, true], "Orchard's host vouches for you (so its page says closed-to-members); Dune's is switched off")
    eq(store.writableGroups().map((g) => keyOf(w, g.uri)), ['crew', 'rainshadow'])
    eq(await store.deleteMyData(hill), true)
    eq(w.world.inspect.rows(hill, PREVIEW_DID).length, 0)

    w = await boot('lookup-off')
    s = store.getSpaceState()
    eq([s.lookup, s.hosted.status], [false, 'ready'])
    eq(s.groups.map((g) => keyOf(w, g.uri)), ['crew', 'rainshadow'], 'only the group you hold data in is asked about')
    await store.lookUpHostedGroups()
    eq(store.getSpaceState().groups.length, 6, 'then all of them')
    eq(mem.get(`tracker-hosted-lookup-${PREVIEW_DID}`), 'on', 'remembered on this device')
  } finally {
    globalThis.fetch = saved
    store.resetSpaces({ forgetCache: true })
    if (!hadStorage) delete globalThis.localStorage
  }
})

await check('--spaces on this device: the lookup and the spaces cache seeded (a returning device, from the app’s own store), none with --cold; README names every flag, word and group', async () => {
  const sf = PF.buildSpaceFixture(PREVIEW_DID, now)
  const d = SP.spacesDeviceStorage(sf)
  eq(d.set[`tracker-hosted-lookup-${PREVIEW_DID}`], 'on')
  const cache = JSON.parse(d.set[`tracker-spaces-${PREVIEW_DID}`])
  eq([cache.v, cache.supported, cache.personal, cache.listed.group, cache.listed.hostedGroup, cache.stuck], [2, true, sf.personalUri, [sf.groupUri], [sf.groups.find((g) => g.key === 'rainshadow').uri], [sf.groups.find((g) => g.key === 'quarry').uri]])
  eq(SP.spacesDeviceStorage(PF.buildSpaceFixture(PREVIEW_DID, now, { variant: 'lookup-off' }), { cold: true }), { set: {}, remove: [`tracker-hosted-lookup-${PREVIEW_DID}`, `tracker-spaces-${PREVIEW_DID}`] })
  // What a device that last saw everything answer keeps: the app's own store writes it.
  const seeded = await SP.returningDeviceCache(sf, SELF)
  ok(globalThis.localStorage === undefined || typeof globalThis.localStorage.getItem === 'function', 'the borrowed localStorage is given back')
  const hostedNames = Object.values(seeded.hostedByDid).map((h) => [h.name, h.added, h.detail])
  eq(hostedNames.find((h) => h[0] === 'Rainshadow riders'), ['Rainshadow riders', true, 'ready'])
  eq(Object.keys(seeded.hostedByDid).length, 5, 'the five groups the host lists')
  eq(seeded.labelsBySpace[sf.groupUri], 'Morning run crew', "an app-made group's name, read from inside it")
  const withSeed = JSON.parse(SP.spacesDeviceStorage(sf, { cache: seeded }).set[`tracker-spaces-${PREVIEW_DID}`])
  eq([withSeed.hostedByDid, withSeed.labelsBySpace, withSeed.stuck], [seeded.hostedByDid, seeded.labelsBySpace, [sf.groups.find((g) => g.key === 'quarry').uri]])
  eq(SP.spacesDeviceStorage(null), { set: {}, remove: [] })
  const readme = readFileSync(fileURLToPath(new URL('./preview/README.md', import.meta.url)), 'utf8')
  for (const w of [...PF.SPACES_VARIANTS, ...PF.SPACES_GATES, '--groups error', '--groups hold', 'group:<Name>', 'space:<Tracker|Challenge>']) ok(readme.includes(w), `README: ${w}`)
  for (const g of PF.buildSpaceFixture(PREVIEW_DID, now, { variant: 'invitee,refused' }).groups) ok(readme.includes(g.name), `README: ${g.name}`)
  // Final sweep S9: --help names every word too, and its lines fit the help's width.
  const help = spawnSync(process.execPath, [fileURLToPath(new URL('./preview/shoot.mjs', import.meta.url)), '--help'], { encoding: 'utf8' }).stdout || ''
  const block = help.slice(help.indexOf('--spaces [words]'), help.indexOf('--groups <mode>'))
  ok(block.length > 0, '--help has its --spaces paragraph')
  for (const w of [...PF.SPACES_VARIANTS, ...PF.SPACES_GATES]) ok(new RegExp(`(^|[^\\w-])${w.replace(/-/g, '\\-')}([^\\w-]|$)`).test(block), `--help: ${w}`)
  for (const line of block.split('\n')) ok(line.length <= 104, `--help line within its width (${line.length}): ${line.trim().slice(0, 40)}…`)
  // The fixture's own-challenge note says what its page does in a closed group (Challenge.jsx: no Join, no Invite).
  const fixture = readFileSync(fileURLToPath(new URL('./preview/fixture.mjs', import.meta.url)), 'utf8')
  ok(!/its page offers Join/.test(fixture) && /--spaces own-challenge: a challenge you made there[\s\S]{0,200}offers no Join and no Invite/.test(fixture), 'own-challenge: its note says the page offers no Join')
})

await check('unopenable: Ferry crew (its server refuses every read, version) and Pier anglers (on no host this app knows, unknown-host) still hold a tracker of yours: each row sorts with the closed ones, says it can’t be opened here, and its page offers Delete what I wrote (wave 6e L16)', async () => {
  const SVq = await import('../src/utils/spacesView.js')
  const GQ = await import('../src/utils/groups.js')
  const NS = PF.NS
  const w = spacesWorld('unopenable')
  const ferry = w.group('ferry')
  const pier = w.group('pier')
  ok(!!ferry && !!pier, 'the word adds both groups')
  eq([ferry.kind, pier.kind], ['own', 'hosted'])
  eq(JSON.parse(w.world.read(JSON.stringify({ space: ferry.uri, collections: [`${NS}.folder`] })).body).data, { space: ferry.uri, refused: 'version' }, 'Ferry crew: every read is refused version')
  eq(JSON.parse(w.world.read(JSON.stringify({ space: pier.uri, collections: [`${NS}.folder`] })).body).data, { space: pier.uri, refused: 'unknown-host' }, 'Pier anglers: and unknown-host')
  ok(w.world.inspect.rows(ferry.uri, PREVIEW_DID).length > 0 && w.world.inspect.rows(pier.uri, PREVIEW_DID).length > 0, 'your records are still in both')
  eq(PF.buildSpaceFixture(PREVIEW_DID, now).groups.some((g) => g.key === 'ferry' || g.key === 'pier'), false, 'only with the word')
  const readme = readFileSync(fileURLToPath(new URL('./preview/README.md', import.meta.url)), 'utf8')
  ok(readme.includes('- `unopenable`:') && readme.includes('Ferry crew') && readme.includes('Pier anglers') && readme.includes('--spaces unopenable'), 'README says what the word does, and how to shoot it')
  // The app's own spaceStore over it, booted as the browser boots it.
  const mem = new Map()
  const hadStorage = 'localStorage' in globalThis
  globalThis.localStorage = { getItem: (k) => (mem.has(k) ? mem.get(k) : null), setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k), clear: () => mem.clear() }
  const saved = globalThis.fetch
  try {
    store.resetSpaces({ forgetCache: true })
    mem.clear()
    for (const [k, v] of Object.entries(SP.spacesDeviceStorage(w.sf).set)) mem.set(k, v)
    globalThis.fetch = w.fetch
    await store.initSpaces(w.client, PREVIEW_DID)
    await store.refreshHosted()
    ok(store.allSpaceUris().includes(ferry.uri) && store.allSpaceUris().includes(pier.uri), 'your PDS lists both, so your records there are read')
    // Ferry crew's first read (confirmSpace) says version; the host's answer says unknown-host of Pier anglers.
    eq(await store.confirmSpace(ferry.uri), 'version', 'Ferry crew’s confirm read is refused')
    eq([store.isSpaceClosed(ferry.uri), store.isSpaceClosed(pier.uri)], ['version', 'unknown-host'], 'both closed to you, as the store refuses writes there')
    const rows = store.getSpaceState().groups
    const fr = rows.find((g) => g.uri === ferry.uri)
    const pr = rows.find((g) => g.uri === pier.uri)
    eq(pr?.hostRefused, 'unknown-host', 'the host’s refusal on the row')
    // As useGroupRows gives the row its last read's refusal.
    const ferryRow = { ...fr, refused: store.getSpaceState().refusedBySpace[ferry.uri] }
    eq([SVq.groupListLine(ferryRow, { members: 2 }), SVq.groupListLine(pr, { members: 2 }), SVq.spacesGroupLine(ferryRow), SVq.spacesGroupLine(pr)], ['Can’t be opened here', 'Can’t be opened here', 'Can’t be opened here', 'Can’t be opened here'], 'each row says it can’t be opened here')
    const sorted = GQ.sortGroupRows(rows.map((g) => (g.uri === ferry.uri ? ferryRow : g))).map((g) => g.uri)
    ok(sorted.indexOf(ferry.uri) > sorted.indexOf(w.sf.groupUri) && sorted.indexOf(pier.uri) > sorted.indexOf(w.group('rainshadow').uri), 'both sort after the open ones')
    ok(GQ.isClosedCode('version') && GQ.isClosedCode('unknown-host'), 'and their pages offer Delete what I wrote (isClosedCode)')
    ok(!store.writableGroups().some((g) => g.uri === ferry.uri || g.uri === pier.uri), 'neither is offered as a place for new data')
    eq(w.problems, [], 'nothing the app did there was a failure')
  } finally {
    globalThis.fetch = saved
    store.resetSpaces({ forgetCache: true })
    if (!hadStorage) delete globalThis.localStorage
  }
})

const SV = await import('../src/utils/spacesView.js')
await check('unlisted: the listing of your groups answers 502 on a device with no spaces cache, so spaceStore’s ownListing is error: your tracker in a group didn’t load (Try again), and with the lookup off Groups couldn’t load your groups (wave 6b E10)', async () => {
  const NS = PF.NS
  const w = spacesWorld('unlisted')
  const list = (spaceType, did = PREVIEW_DID) => w.world.proxy('com.atproto.space.listSpaces', { http: 'GET', params: { spaceType, ...(did ? { did } : {}) } })
  eq([list(T.group).status, JSON.parse(list(T.group).body).code, list(T.hostedGroup, null).status, list(T.personal).status], [502, 'UpstreamFailure', 502, 200], 'your groups don’t list; your private space does')
  eq(SP.spacesDeviceStorage(w.sf).remove, [`tracker-spaces-${PREVIEW_DID}`], 'no spaces cache: nothing else on this device says which groups are yours')
  ok(!!SP.spacesDeviceStorage(spacesWorld('').sf).set[`tracker-spaces-${PREVIEW_DID}`], 'a plain run keeps a returning device’s cache')
  // verify:fe-ui6b (E10): a read word, so a returning device (`returning`, or
  // a word that needs it) keeps what it last saw, as it does under a gate:
  // its records and the cache that names their groups, only this launch's
  // listing failing. Never records painted with no cache to say whose they are.
  for (const v of ['returning,unlisted', 'clock,unlisted']) {
    const rs = spacesWorld(v).sf
    const dev = SP.spacesDeviceStorage(rs, { cache: await SP.returningDeviceCache(rs, SELF) })
    const kept = JSON.parse(dev.set[`tracker-spaces-${PREVIEW_DID}`] || 'null')
    ok(!!kept && kept.listed.group.includes(rs.groupUri) && !dev.remove.includes(`tracker-spaces-${PREVIEW_DID}`), `${v}: the cache stays, naming Morning run crew`)
    eq(JSON.parse(spacesWorld(v).world.proxy('com.atproto.space.listSpaces', { http: 'GET', params: { spaceType: T.group, did: PREVIEW_DID } }).body).code, 'UpstreamFailure', `${v}: this launch’s listing still fails`)
  }
  eq(PF.seedWords('unlisted,refused'), ['refused'], 'a read word: what this launch meets')
  const readme = readFileSync(fileURLToPath(new URL('./preview/README.md', import.meta.url)), 'utf8')
  ok(readme.includes('- `unlisted`: your PDS answers 502') && readme.includes('--spaces unlisted "space:Crew km"') && readme.includes('--spaces unlisted,lookup-off /friends/groups'), 'README says what the word does, and how to shoot both states')
  // The app's own spaceStore over it, booted as the browser boots it.
  const mem = new Map()
  const hadStorage = 'localStorage' in globalThis
  globalThis.localStorage = { getItem: (k) => (mem.has(k) ? mem.get(k) : null), setItem: (k, v) => mem.set(k, String(v)), removeItem: (k) => mem.delete(k), clear: () => mem.clear() }
  const saved = globalThis.fetch
  const boot = async (variant) => {
    store.resetSpaces({ forgetCache: true })
    mem.clear()
    const b = spacesWorld(variant)
    for (const [k, v] of Object.entries(SP.spacesDeviceStorage(b.sf).set)) mem.set(k, v)
    globalThis.fetch = b.fetch
    await store.initSpaces(b.client, PREVIEW_DID)
    await store.refreshHosted()
    return b
  }
  try {
    const b = await boot('unlisted')
    let s = store.getSpaceState()
    eq([s.status, s.supported, s.ownListing], ['ready', true, 'error'], 'spaces work, and your groups’ listing didn’t come back')
    ok(store.allSpaceUris().includes(b.sf.personalUri) && !store.allSpaceUris().includes(b.sf.groupUri), 'your private space is read, Morning run crew isn’t')
    // U1: Crew km's page (space:"Crew km") says it didn't load, with Try again (it lists them again), never gone.
    const crew = b.world.inspect.rows(b.sf.groupUri, PREVIEW_DID, `${NS}.number`).find((r) => r.value.name === 'Crew km')
    const words = SV.ownSpaceRecordState(`${b.sf.groupUri}/${PREVIEW_DID}/${NS}.number/${crew.rkey}`, s, { listed: store.allSpaceUris().includes(b.sf.groupUri) })
    eq([words.why, words.title, words.retry], ['failed', 'This tracker didn’t load', true])
    eq(b.problems, [], 'a listing that doesn’t answer is no failure of the app')
    // Groups with the lookup on: the group host's groups are rows, so the
    // list shows (yours missing from it: see the README).
    ok(s.groups.length > 0 && s.groups.every((g) => g.kind === 'hosted'), `the host’s groups only: ${s.groups.map((g) => g.name).join(', ')}`)
    // With the lookup off nothing is known: Groups says it couldn't load your groups.
    await boot('unlisted,lookup-off')
    s = store.getSpaceState()
    eq([s.ownListing, s.groups.length, SV.groupsListState({ count: s.groups.length, listing: s.ownListing })], ['error', 0, 'failed'], 'Couldn’t load your groups, with Try again')
  } finally {
    globalThis.fetch = saved
    store.resetSpaces({ forgetCache: true })
    if (!hadStorage) delete globalThis.localStorage
  }
})

await check('the fakes as the alpha and the backend answer: the grants a session holds, the reads under each gate, a writer whose server is down, what a host shows of a space you can’t read, a read or a delete making nobody a writer', async () => {
  const NS = PF.NS
  // No space: grant (not-granted, signin-refused): the PDS refuses every space call on scope, the read says scope, and neither fails the run (the store may drain a held write).
  for (const gate of ['not-granted', 'signin-refused']) {
    const g = spacesWorld(gate)
    const list = g.world.proxy('com.atproto.space.listSpaces', { http: 'GET', params: { spaceType: T.group } })
    const put = g.world.proxy('com.atproto.space.putRecord', { http: 'POST', body: { space: g.sf.groupUri, repo: PREVIEW_DID, collection: `${NS}.entry`, rkey: 'x', record: { $type: `${NS}.entry` } } })
    eq([list.status, JSON.parse(list.body).code, put.status], [403, 'ScopeMissingError', 403], gate)
    eq(JSON.parse(g.world.read(JSON.stringify({ space: g.sf.groupUri, collections: [`${NS}.challenge`] })).body).data, { space: g.sf.groupUri, refused: 'scope' }, `${gate}: getDelegationToken needs a read grant`)
    eq(g.problems, [], gate)
  }
  // The PDS gates: the delegation token is the first thing a read asks for.
  for (const [gate, code] of [
    ['pds-off', 'unsupported'],
    ['scope', 'scope'],
  ]) {
    const g = spacesWorld(gate)
    eq(JSON.parse(g.world.read(JSON.stringify({ space: g.sf.groupUri, collections: [`${NS}.challenge`] })).body).data.refused, code, gate)
    // A hosted group's roster is asked first: a host that has no such group says so before any token.
    eq(JSON.parse(g.world.read(JSON.stringify({ space: 'at://did:plc:nosuchgroup/space/to.atpota.tracker.hostedGroup/self', collections: [`${NS}.challenge`] })).body).data.refused, 'unknown-host', `${gate}: the roster first`)
  }
  // --groups hold holds a hosted group's read too (the backend asks its host first), never another's.
  const base = spacesWorld('')
  eq([base.group('rainshadow').uri, base.sf.groupUri, base.sf.personalUri].map((space) => SP.readsHostedGroup(JSON.stringify({ space, collections: [] }))).concat(SP.readsHostedGroup('not json')), [true, false, false, false])
  // --groups error: the host fails before it can say "no such group".
  const down = spacesWorld('', { groups: 'error' })
  const unknown = down.world.read(JSON.stringify({ space: 'at://did:plc:nosuchgroup/space/to.atpota.tracker.hostedGroup/self', collections: [`${NS}.challenge`] }))
  eq([unknown.status, JSON.parse(unknown.body).code], [502, 'host-unreachable'])
  // --spaces partial: Rowan's and Dara's own servers don't answer; their records are left out and named, never read as none.
  const part = spacesWorld('partial')
  const [rowan] = PF.SPACE_MEMBERS
  const dara = PF.SPACE_PEOPLE.find((p) => p.displayName === 'Dara')
  for (const [space, gone] of [
    [part.sf.groupUri, rowan.did],
    [part.group('rainshadow').uri, dara.did],
  ]) {
    const d = JSON.parse(part.world.read(JSON.stringify({ space, collections: [`${NS}.entry`] })).body).data
    eq([d.partial, d.truncated, d.writersTruncated, d.failures], [true, false, false, [{ did: gone, code: 'unreachable', collections: [`${NS}.entry`] }]], space)
    ok(d.writers.includes(gone) && !d.records.some((r) => r.did === gone), 'still a writer, none of their records')
  }
  eq(JSON.parse(part.world.read(JSON.stringify({ space: part.sf.personalUri, collections: [`${NS}.entry`] })).body).data.partial, false, 'your own space reads whole')
  await withFetch(part, async () => {
    const field = await svc.loadSpaceChallengeField(part.client, part.group('rainshadow').uri, 'number')
    eq(field.writers.length, 3, 'the board knows Dara wrote')
  })
  // A space whose access the host won't show you: added, neither private nor open (so never offered for data), and its read refused.
  const ref = spacesWorld('refused')
  const orchard = ref.group('orchard')
  await withFetch(ref, async () => {
    const view = await ref.client.groupHost('getGroup', { group: orchard.did })
    eq([view.group.viewer.member, view.spaces.length, view.spaces[0].readableBy], [true, 1, undefined])
    eq((await caught(svc.readAcrossMembers(ref.client, orchard.uri, [`${NS}.challenge`])))?.refused, 'not-member')
    eq((await svc.loadHostedGroup(ref.client, ref.group('dune').did)).deactivated, true, 'switched off')
  })
  // Deleting your own group, then making it again: a deleted space has no policy left.
  const own = spacesWorld('')
  await withFetch(own, async () => {
    const made = await svc.createGroupSpace(own.client.agent, PREVIEW_DID, { skey: '3zzpreviewagn' })
    await svc.deleteSpace(own.client.agent, made)
    eq(await svc.createGroupSpace(own.client.agent, PREVIEW_DID, { skey: '3zzpreviewagn' }), made, 'made again')
  })
  // A read or an idempotent delete of your own repo in a group never makes you one of its writers.
  const inv = spacesWorld('invitee')
  const sunday = inv.group('sunday').uri
  const before = inv.world.inspect.writers(sunday)
  inv.world.proxy('com.atproto.space.listRecords', { http: 'GET', params: { space: sunday, repo: PREVIEW_DID, collection: `${NS}.entry` } })
  inv.world.proxy('com.atproto.space.getRecord', { http: 'GET', params: { space: sunday, repo: PREVIEW_DID, collection: `${NS}.membership`, rkey: 'self' } })
  inv.world.proxy('com.atproto.space.deleteRecord', { http: 'POST', body: { space: sunday, repo: PREVIEW_DID, collection: `${NS}.entry`, rkey: 'x' } })
  eq(inv.world.inspect.writers(sunday), before)
  ok(!before.includes(PREVIEW_DID), "you haven't written there")
  eq(inv.problems, [])
})

await check('what the app must never do on the wire, each a problem of the run: a public record naming a space, one space naming another, private data in an open group, an owner-only call on someone else’s group, a Join into your own group, a write into a group closed to you', () => {
  const NS = PF.NS
  const w = spacesWorld('invitee,refused')
  const pub = (record, collection = `${NS}.folder`) => w.world.proxy('com.atproto.repo.putRecord', { http: 'POST', body: { repo: PREVIEW_DID, collection, rkey: 'x', record } })
  const into = (space, collection, record, rkey = 'x') => w.world.proxy('com.atproto.space.putRecord', { http: 'POST', body: { space, repo: PREVIEW_DID, collection, rkey, record: { $type: collection, ...record } } })
  const problems = () => w.problems.splice(0)
  const pulse = `${w.sf.personalUri}/${PREVIEW_DID}/${NS}.number/3abcabcabcabc`
  // Fine: a public folder of public trackers, an entry in your group, Join as an invitee, a Bluesky post with no group in it.
  pub({ $type: `${NS}.folder`, name: 'Mine', members: [`at://${PREVIEW_DID}/${NS}.number/3abc`] })
  into(w.sf.groupUri, `${NS}.entry`, { tracker: `${w.sf.groupUri}/${PREVIEW_DID}/${NS}.number/3abc`, value: 1 })
  into(w.group('sunday').uri, `${NS}.membership`, { createdAt: now.toISOString() }, 'self')
  pub({ $type: 'app.bsky.feed.post', text: 'Ran today', facets: [] }, 'app.bsky.feed.post')
  eq(problems(), [], 'none of those')
  // The leak rule: as a record's own field, as a group link in a post, as a space record's permalink.
  pub({ $type: `${NS}.folder`, name: 'Leak', members: [pulse] })
  pub({ $type: 'app.bsky.feed.post', text: 'Join us', embed: { $type: 'app.bsky.embed.external', external: { uri: `https://app.test/friends/groups?group=${encodeURIComponent(w.sf.groupUri)}` } } }, 'app.bsky.feed.post')
  pub({ $type: 'app.bsky.feed.post', text: 'My pulse', facets: [{ features: [{ $type: 'app.bsky.richtext.facet#link', uri: `https://app.test/space/${PREVIEW_DID}/${T.personal}/self/${PREVIEW_DID}/${NS}.number/3abc` }] }] }, 'app.bsky.feed.post')
  let p = problems()
  eq(p.length, 3, p.join(' | '))
  ok(p.every((m) => m.includes('a public record must never name a space')), p[0])
  // Between spaces: a group record naming your personal space.
  into(w.sf.groupUri, `${NS}.number`, { name: 'Copy', source: { uri: pulse } })
  p = problems()
  ok(p.length === 1 && p[0].includes('must never name one in another'), p.join(' | '))
  // An open group: never a place for private data.
  into(w.group('commons').uri, `${NS}.number`, { name: 'Plot 4' })
  p = problems()
  ok(p.length === 1 && p[0].includes('opened that group to anyone'), p.join(' | '))
  // Roles: someone else's group (owner-only calls), a Join into your own.
  w.world.proxy('com.atproto.memberspace.putMember', { http: 'POST', body: { space: w.group('sunday').uri, did: 'did:plc:preview7member7sol', read: true, write: true } })
  w.world.proxy('com.atproto.space.deleteSpace', { http: 'POST', body: { space: w.group('sunday').uri } })
  into(w.sf.groupUri, `${NS}.membership`, { createdAt: now.toISOString() }, 'self')
  p = problems()
  eq(p.length, 3, p.join(' | '))
  ok(p[0].includes('NotSpaceOwner') && p[1].includes('NotSpaceOwner') && p[2].includes('a Join into a group you made'), p.join(' | '))
  // Closed to you: taken off (Hill repeats), deleted (Track club), switched off (Dune runners), left on its site (Harbour rowers), not added (Lantern hikers).
  for (const key of ['hill', 'track', 'dune', 'harbour', 'lantern']) into(w.group(key).uri, `${NS}.entry`, { value: 1 })
  p = problems()
  eq(p.length, 5, p.join(' | '))
  ok(p.every((m) => m.includes('drops the write and nobody sees it')), p.join(' | '))
  // Clearing what you wrote there is always fine.
  w.world.proxy('com.atproto.space.clearRecords', { http: 'POST', body: { space: w.group('hill').uri, repo: PREVIEW_DID } })
  eq(problems(), [])
})

// ------------------------------------------------- the wave 5 --spaces words
//
// The states wave 4 could prove only on patched scratch copies, and the ones
// wave 5's store reads (interface I1 to I3), each served by the fakes:
// unheard, clock, empty, returning, unreachable, unreachable-entries, capped,
// unconfirmed, queued; --groups slow; --variant uncounted.
const { opKey } = await import('../src/state/outbox.js')
const { deterministicEntryRkey: appEntryRkey } = await import('../src/utils/tid.js')
const { isSpaceUri, parseSpaceUri: parseAppSpaceUri } = await import('../src/utils/spaceUri.js')

await check('opened: logging to, editing or deleting what you keep in a group opened to anyone is no failure (the host takes a member’s write whoever may read it); making a tracker or a challenge there still is (wave 6b E9)', async () => {
  const NS = PF.NS
  const w = spacesWorld('opened')
  const commons = w.group('commons').uri
  const swaps = w.world.inspect.rows(commons, PREVIEW_DID, `${NS}.number`).find((r) => r.value.name === 'Seed swaps')
  ok(!!swaps, 'Seed swaps is in Commons gardeners')
  const tracker = `${commons}/${PREVIEW_DID}/${NS}.number/${swaps.rkey}`
  const put = (collection, rkey, record) => w.world.proxy('com.atproto.space.putRecord', { http: 'POST', body: { space: commons, repo: PREVIEW_DID, collection, rkey, record: { $type: collection, ...record } } })
  const problems = () => w.problems.splice(0)
  // The tracker page's +1 and Log: today's day; an edit of the tracker; a day deleted.
  const today = await appEntryRkey(tracker, '2026-10-18')
  eq(put(`${NS}.entry`, today, { tracker, trackerKind: 'number', date: '2026-10-18', value: 1, createdAt: now.toISOString() }).status, 200)
  eq(put(`${NS}.number`, swaps.rkey, { ...swaps.value, unit: 'packets', updatedAt: now.toISOString() }).status, 200)
  w.world.proxy('com.atproto.space.deleteRecord', { http: 'POST', body: { space: commons, repo: PREVIEW_DID, collection: `${NS}.entry`, rkey: today } })
  eq(problems(), [], 'what you already keep there: the host lets a member write in their own name (writableBy, not readableBy), and the page says anyone can read it')
  // Something new there: never offered (spaceStore#writableGroups leaves an open group out).
  put(`${NS}.number`, '3newplotfour2', { name: 'Plot 4' })
  put(`${NS}.challenge`, '3newpacketsx2', { name: 'Most packets' })
  const p = problems()
  ok(p.length === 2 && p.every((m) => m.includes("opened that group to anyone, so it's never offered as a place for new data")), p.join(' | '))
})

await check('the wave 5 words: read ahead and named, the ones that need refused, the seeds made without what this launch meets, --groups slow', () => {
  eq(SP.parseSpacesArg('queued,refused,clock,empty'), { value: 'refused,clock,empty,queued', take: true }, 'in the fixture’s order')
  for (const [bad, says] of [
    ['empty', 'add refused'],
    ['queued', 'add refused'],
  ]) {
    let msg = ''
    try {
      PF.spacesWords(bad)
    } catch (e) {
      msg = e.message
    }
    ok(msg.includes(says), `--spaces ${bad} alone is refused: ${msg}`)
  }
  eq(PF.seedWords('refused,unconfirmed,capped,unreachable,pds-off,queued'), ['refused', 'queued'], 'a seed is what the device last saw: no read word, no gate that shuts spaces')
  eq(PF.seedWords('wildcard,clock'), ['clock', 'wildcard'], 'the development grant still works, so it stays')
  eq(PF.SPACES_RETURNING.every((w) => PF.buildSpaceFixture(PREVIEW_DID, now, { variant: w === 'queued' ? 'refused,queued' : w }).device.returning), true, 'each returning word makes a returning device')
  eq(PF.buildSpaceFixture(PREVIEW_DID, now, { variant: 'refused,unheard,unconfirmed' }).device.returning, false)
  eq(SP.parseGroups('slow,error'), 'error,slow', 'in GROUPS_MODES order')
  for (const bad of ['hold,slow', 'late', '']) {
    let threw = false
    try {
      SP.parseGroups(bad)
    } catch {
      threw = true
    }
    ok(threw, `--groups ${bad || '(nothing)'} is refused`)
  }
  eq(F.flagSuffix({ groups: 'error,slow' }), '-groups-error-slow')
  const rain = JSON.stringify({ space: PF.hostedUriOf('did:plc:preview7group7rainshadow'), collections: [] })
  const crew = JSON.stringify({ space: PF.buildSpaceFixture(PREVIEW_DID, now).groupUri, collections: [] })
  eq([SP.groupsDelayMs('error,slow', '/groups/host', '{}'), SP.groupsDelayMs('slow', '/spaces/read', rain), SP.groupsDelayMs('slow', '/spaces/read', crew), SP.groupsDelayMs('error', '/groups/host', '{}'), SP.groupsDelayMs(null, '/groups/host', '{}')], [SP.GROUPS_SLOW_MS, SP.GROUPS_SLOW_MS, 0, 0, 0], 'late: the host, and a hosted group’s read (it asks the host first); never your own group')
  eq(listNames('--spaces', 'clock', 'space:Stretching').names, ['space-tracker-stretching-clock'])
  eq(listNames('--spaces', 'refused,clock,empty', 'space:Lap clock', 'space:Relay splits').names, ['space-tracker-lap-clock-refused-clock-empty', 'space-tracker-relay-splits-refused-clock-empty'])
  eq(listNames('--spaces', '--groups', 'error,slow', '/friends/groups').names, ['friends-groups-with-spaces-groups-error-slow'])
  const lone = listNames('--spaces', 'queued', '/friends/groups')
  ok(lone.status === 1 && lone.stderr.includes('add refused'), lone.stderr.trim())
})

await check('clock, empty, unheard: a clock running here on a space tracker (open or closed), an empty tracker in a closed group, a group board nobody in it is heard from', async () => {
  const NS = PF.NS
  // In your private space: Stretching, two sessions, the clock 42 minutes in.
  const w = spacesWorld('clock')
  const c = w.sf.device.clock
  ok(isSpaceUri(c.trackerUri) && parseAppSpaceUri(c.trackerUri).spaceUri === w.sf.personalUri, 'the clock is on a tracker in your private space (trackerStore#isLocalClock: it stays on this device)')
  eq([c.category, c.note, Date.parse(now) - Date.parse(c.startedAt)], ['Hips', null, 42 * 60_000])
  const time = w.world.inspect.rows(w.sf.personalUri, PREVIEW_DID, `${NS}.time`)
  eq(time.map((r) => [r.value.name, r.value.inputMethod, r.value.categories.join()]), [['Stretching', 'clock', 'Hips,Shoulders']])
  eq(`${w.sf.personalUri}/${PREVIEW_DID}/${NS}.time/${time[0].rkey}`, c.trackerUri)
  const sessions = w.world.inspect.rows(w.sf.personalUri, PREVIEW_DID, `${NS}.entry`).filter((r) => r.value.tracker === c.trackerUri)
  eq(sessions.map((r) => [r.value.trackerKind, r.value.value, r.value.choice]), [['time', 1080, 'Hips'], ['time', 1440, 'Shoulders']])
  ok(sessions.every((r) => Date.parse(r.value.endedAt) - Date.parse(r.value.startedAt) === r.value.value * 1000), 'each session’s value is its length in seconds')
  // The snapshot carries it as the store keeps a clock (the one clock: it replaces the fixture’s).
  eq(SP.spacesSnapshot({ trackers: [], runningTimer: { trackerUri: 'at://x/y/z', startedAt: 'a' } }, w.sf).runningTimer, c)
  const plain = { trackers: [] }
  eq(SP.spacesSnapshot(plain, spacesWorld('').sf), plain, 'nothing to add: the snapshot as it was')
  // With refused: Lap clock in Track club, which Rowan deleted; and Relay splits, nothing logged.
  const r = spacesWorld('refused,clock,empty')
  const track = r.group('track').uri
  const rc = r.sf.device.clock
  eq([parseAppSpaceUri(rc.trackerUri).spaceUri, rc.category], [track, 'Laps'])
  eq(r.world.inspect.rows(track, PREVIEW_DID, `${NS}.time`).map((x) => x.value.name), ['Lap clock'])
  const numbers = r.world.inspect.rows(track, PREVIEW_DID, `${NS}.number`)
  eq(numbers.map((x) => x.value.name).sort(), ['Relay splits', 'Track laps'])
  const relay = `${track}/${PREVIEW_DID}/${NS}.number/${numbers.find((x) => x.value.name === 'Relay splits').rkey}`
  eq(r.world.inspect.rows(track, PREVIEW_DID, `${NS}.entry`).filter((x) => x.value.tracker === relay).length, 0, 'nothing logged on Relay splits')
  eq((await withFetch(r, () => caught(svc.readAcrossMembers(r.client, track, [`${NS}.folder`]))))?.refused, 'deleted', 'and its group is closed to you')
  eq(r.problems, [])
  // unheard: Rowan's, Dara's and Imani's servers don't answer, and you hold no track in Crew 400 km.
  const u = spacesWorld('unheard')
  const [rowan, imani] = PF.SPACE_MEMBERS
  eq(u.world.inspect.rows(u.sf.groupUri, PREVIEW_DID, `${NS}.challengeParticipant`).length, 0, 'you never joined your own league')
  await withFetch(u, async () => {
    const field = await svc.loadSpaceChallengeField(u.client, u.sf.groupUri, 'number')
    eq([field.participants.length, field.trackers.length, field.partial], [0, 0, true], 'nobody heard from, and it says it is partial')
    ok([rowan.did, imani.did].every((d) => field.writers.includes(d)), 'Rowan and Imani are still writers there: they joined, their servers are down')
    const out = await svc.readAcrossMembers(u.client, u.sf.groupUri, [`${NS}.challengeParticipant`])
    eq(out.failures.map((f) => [f.did, f.code, f.collections]).sort(), [[imani.did, 'unreachable', [`${NS}.challengeParticipant`]], [rowan.did, 'unreachable', [`${NS}.challengeParticipant`]]], 'each named, in the backend’s shape')
    eq(out.writersTruncated, false)
  })
  eq(u.problems, [])
})

await check('returning: the snapshot holds your space records as the app reads them, and the spaces cache stays under a gate; the cache keeps each closed group’s refusal', async () => {
  const NS = PF.NS
  const sf = PF.buildSpaceFixture(PREVIEW_DID, now, { variant: 'returning,not-granted' })
  const cache = await SP.returningDeviceCache(sf, SELF)
  const records = await SP.returningDeviceRecords(sf, SELF)
  ok(records && records.trackers.every((t) => isSpaceUri(t.uri) && t.space && ['number', 'time', 'list', 'dataset', 'game', 'project'].includes(t.substrate)), 'every tracker is a space record, as spaceService#loadSpaceBundle returns it')
  eq(records.trackers.map((t) => t.value.name).sort(), ['Crew km', 'Cycling', 'Resting pulse'])
  const pulse = records.trackers.find((t) => t.value.name === 'Resting pulse')
  eq((records.entriesByTracker[pulse.uri] || []).map((e) => e.value.value), [58, 57, 59, 56], 'its four days')
  eq([records.folders.length, records.challenges.length, records.participations.length], [1, 1, 2], 'the group’s descriptor, your league, your two joins')
  const set = SP.spacesDeviceStorage(sf, { cache }).set[`tracker-spaces-${PREVIEW_DID}`]
  ok(!!set, 'the spaces cache is kept under the gate: this device had spaces working')
  eq(JSON.parse(set).supported, true)
  eq(SP.spacesDeviceStorage(PF.buildSpaceFixture(PREVIEW_DID, now, { variant: 'not-granted' })).remove, [`tracker-spaces-${PREVIEW_DID}`], 'without returning, none (they never worked here)')
  // Folded into a snapshot: newest first, as the store's merge sorts them.
  const fx = buildFixture(PREVIEW_DID, now)
  const snap = SP.spacesSnapshot(fx.snapshot, sf, records)
  eq(snap.trackers.length, fx.snapshot.trackers.length + 3)
  const stamps = snap.trackers.map((t) => t.value.updatedAt || t.value.createdAt)
  eq(stamps, [...stamps].sort().reverse(), 'newest first')
  eq(Object.keys(snap.entriesByTracker).filter(isSpaceUri).length, 3)
  eq(fx.snapshot.trackers.length, buildFixture(PREVIEW_DID, now).snapshot.trackers.length, 'the fixture’s own snapshot is left as it was')
  eq(await SP.returningDeviceRecords(PF.buildSpaceFixture(PREVIEW_DID, now), SELF), null, 'not a returning device: nothing')
  // A device that last saw the groups closed to you kept each refusal (spaceStore#cachedRefusals).
  const rf = PF.buildSpaceFixture(PREVIEW_DID, now, { variant: 'refused' })
  const refused = JSON.parse(SP.spacesDeviceStorage(rf, { cache: await SP.returningDeviceCache(rf, SELF) }).set[`tracker-spaces-${PREVIEW_DID}`]).refusedBySpace
  const g = (key) => rf.groups.find((x) => x.key === key).uri
  eq([refused[g('hill')], refused[g('track')], refused[g('harbour')], refused[g('dune')], refused[g('orchard')]], ['not-member', 'deleted', 'not-member', 'deactivated', 'not-member'])
  eq(Object.keys(refused).length, 5, 'only the closed ones')
  // A seed is made without what this launch meets: the same cache with or without unconfirmed.
  const cold = PF.buildSpaceFixture(PREVIEW_DID, now, { variant: 'refused,unconfirmed' })
  eq((await SP.returningDeviceCache(cold, SELF)).refusedBySpace, (await SP.returningDeviceCache(rf, SELF)).refusedBySpace)
  void NS
})

await check('unreachable, unreachable-entries, capped: your own reads of your private space fail for now (a 503), for one collection or all, or never end', async () => {
  const NS = PF.NS
  const list = (w, space, collection, cursor) => w.world.proxy('com.atproto.space.listRecords', { http: 'GET', params: { space, repo: PREVIEW_DID, collection, limit: '1000', ...(cursor ? { cursor } : {}) } })
  const all = spacesWorld('unreachable')
  for (const c of [`${NS}.number`, `${NS}.entry`, `${NS}.folder`]) {
    const r = list(all, all.sf.personalUri, c)
    eq([r.status, JSON.parse(r.body).code], [503, 'UpstreamFailure'], `unreachable: ${c}`)
  }
  eq(list(all, all.sf.groupUri, `${NS}.number`).status, 200, 'your groups still read')
  await withFetch(all, async () => {
    const b = await svc.loadSpaceBundle(all.client.agent, PREVIEW_DID, all.sf.personalUri)
    ok(b.failed.includes(`${NS}.entry`) && b.failed.includes(`${NS}.number`) && b.failed.includes(`${NS}.folder`), `every collection failed: ${b.failed.join(' ')}`)
    if (b.failedWhy) eq([...new Set(Object.values(b.failedWhy))], ['transient'], 'and each for now (I1: a 5xx is transient)')
    eq(b.trackers.length, 0)
  })
  const ent = spacesWorld('unreachable-entries')
  eq([list(ent, ent.sf.personalUri, `${NS}.entry`).status, list(ent, ent.sf.personalUri, `${NS}.number`).status], [503, 200])
  await withFetch(ent, async () => {
    const b = await svc.loadSpaceBundle(ent.client.agent, PREVIEW_DID, ent.sf.personalUri)
    eq([b.failed, b.trackers.map((t) => t.value.name)], [[`${NS}.entry`], ['Resting pulse']], 'only the entries')
    if (b.failedWhy) eq(b.failedWhy, { [`${NS}.entry`]: 'transient' })
  })
  eq([all.problems, ent.problems], [[], []], 'a PDS that doesn’t answer is no failure of the app')
  // capped: every page hands back a fresh cursor, past the records too.
  const cap = spacesWorld('capped')
  const first = JSON.parse(list(cap, cap.sf.personalUri, `${NS}.entry`).body).data
  const past = JSON.parse(list(cap, cap.sf.personalUri, `${NS}.entry`, first.cursor).body).data
  eq([first.records.length, typeof first.cursor, past.records.length, Number(past.cursor) > Number(first.cursor)], [4, 'string', 0, true])
  eq(JSON.parse(list(cap, cap.sf.personalUri, `${NS}.number`).body).data.cursor, undefined, 'only the entry listing')
  await withFetch(cap, async () => {
    const rows = await svc.listSpaceRecords(cap.client.agent, cap.sf.personalUri, PREVIEW_DID, `${NS}.entry`)
    eq(rows.length, 4, 'what it holds is what was read')
    if ('SPACE_LIST_MAX_PAGES' in svc) {
      eq([rows.truncated, cap.world.inspect.endlessPages(`${NS}.entry`)], [true, svc.SPACE_LIST_MAX_PAGES + 2], 'it stopped at its page cap and says so (I1), after the two pages above')
      const b = await svc.loadSpaceBundle(cap.client.agent, PREVIEW_DID, cap.sf.personalUri)
      eq([b.truncated, b.failed], [[`${NS}.entry`], []], 'the bundle names the collection it cut short')
    }
  })
  eq(cap.problems, [])
})

await check('unconfirmed and queued: the reads that confirm a group someone else runs (held until the shot), and the two Hill repeats entries this device still has queued', async () => {
  const NS = PF.NS
  const w = spacesWorld('refused,queued')
  const body = (space) => JSON.stringify({ space, collections: [`${NS}.folder`], dids: [PREVIEW_DID] })
  eq(
    [w.group('hill').uri, w.group('track').uri, w.group('rainshadow').uri, w.group('dune').uri, w.sf.groupUri, w.sf.personalUri].map((u) => SP.readsOthersGroup(body(u), PREVIEW_DID)).concat(SP.readsOthersGroup('not json', PREVIEW_DID)),
    [true, true, true, true, false, false, false],
    'Imani’s, Rowan’s and the Open Social groups; never yours, never your private space',
  )
  eq(PF.buildSpaceFixture(PREVIEW_DID, now, { variant: 'unconfirmed' }).holdOthersReads, true)
  const hill = w.group('hill').uri
  const ops = w.sf.device.outbox
  const reps = w.world.inspect.rows(hill, PREVIEW_DID, `${NS}.number`)[0]
  const repsUri = `${hill}/${PREVIEW_DID}/${NS}.number/${reps.rkey}`
  eq(ops.map((o) => [o.type, o.collection, o.space, o.record.tracker, o.record.value]), [
    ['put', `${NS}.entry`, hill, repsUri, 7],
    ['put', `${NS}.entry`, hill, repsUri, 5],
  ])
  for (const o of ops) {
    eq(o.key, opKey(PREVIEW_DID, o.collection, o.rkey, o.space), 'keyed as outbox.js keys an op into a space')
    eq(o.rkey, await appEntryRkey(repsUri, o.record.date), 'the day’s own rkey (utils/tid.js)')
    ok(o.ts <= now.getTime() && o.id && o.did === PREVIEW_DID, 'queued before now, with an id, for the account')
  }
  eq(ops.map((o) => o.record.date), [PF.dateKey(PF.dayOf(now, 1)), PF.dateKey(PF.dayOf(now, 0))], 'yesterday and today')
  // They must stay held: draining one into the group that closed is a problem of the run.
  const o = ops[0]
  w.world.proxy('com.atproto.space.putRecord', { http: 'POST', body: { space: o.space, repo: PREVIEW_DID, collection: o.collection, rkey: o.rkey, record: o.record } })
  ok(w.problems.length === 1 && w.problems[0].includes('drops the write and nobody sees it'), w.problems.join(' | '))
  eq(spacesWorld('refused').sf.device.outbox, [], 'refused alone queues nothing')
})

// ---------------------------------------------------------- wave 6 (H1-H3)

await check('the wave 6 words: read ahead and named, own-challenge needs refused, the seeds made without timeout, budget and cut; the space-entry: shortcut and its file names', () => {
  eq(SP.parseSpacesArg('cut,timeout,idle'), { value: 'timeout,cut,idle', take: true }, 'in the fixture’s order')
  let msg = ''
  try {
    PF.spacesWords('own-challenge')
  } catch (e) {
    msg = e.message
  }
  ok(msg.includes('add refused'), `--spaces own-challenge alone is refused: ${msg}`)
  eq(PF.seedWords('timeout,budget,cut,gone,idle,opened'), ['gone', 'idle', 'opened'], 'a seed is what the device last saw: timeout, budget and cut are this launch’s reads')
  eq(PF.READ_FAILURE_CODES, [...SP.loadBackend().READ_FAILURE_CODES], 'the fixture’s codes are the backend’s')
  eq(listNames('--spaces', 'cut', 'space-entry:Rowan/Crew km').names, ['space-permalink-rowan-activity-crew-km-2026-10-17-cut'])
  eq(listNames('--spaces', 'space-entry:Dara/Cycling', 'space-entry:Alex/Crew km').names, ['space-permalink-dara-activity-cycling-2026-10-16', 'space-permalink-activity-crew-km-2026-10-16'])
  eq(listNames('--spaces', 'gone', 'space-entry:Rowan/Crew km').names, ['space-permalink-rowan-activity-crew-km-2026-10-17-gone'], 'the one he deleted keeps its address')
  eq(listNames('--spaces', 'refused,own-challenge', 'space:Lap ladder').names, ['space-permalink-challenge-lap-ladder-refused-own-challenge'])
  eq(listNames('--spaces', 'opened', 'space:Seed swaps').names, ['space-tracker-seed-swaps-opened'])
  eq(listNames('--spaces', 'idle', 'space:Steady 10').names, ['space-permalink-challenge-steady-10-idle'])
  for (const [args, says] of [
    [['--spaces', 'space-entry:Nobody/Crew km'], 'not one of the space fixture'],
    [['--spaces', 'space-entry:Rowan/Cycling'], 'Rowan has no entries on a tracker by that name'],
    [['--spaces', 'space-entry:Rowan'], 'name the tracker too'],
    [['space-entry:Rowan/Crew km'], 'needs --spaces'],
  ]) {
    const r = listNames(...args)
    ok(r.status === 1 && r.stderr.includes(says), `${args.join(' ')}: ${r.stderr.trim()}`)
  }
  const readme = readFileSync(fileURLToPath(new URL('./preview/README.md', import.meta.url)), 'utf8')
  const help = spawnSync(process.execPath, [fileURLToPath(new URL('./preview/shoot.mjs', import.meta.url)), '--help'], { encoding: 'utf8' }).stdout
  for (const w of ['space-entry:<Person>/<Tracker>', 'writersTruncated', 'READ_FAILURE_CODES', 'Steady 10', 'Seed swaps', 'Lap ladder']) ok(readme.includes(w), `README: ${w}`)
  for (const w of ['timeout', 'budget', 'cut', 'gone', 'idle', 'opened', 'own-challenge', 'space-entry:<Person>/<Tracker>', 'undated']) ok(help.includes(w), `--help: ${w}`)
})

await check('/spaces/read as the backend answers it (FE4, B11): one record, none, or its writer named; the codes timeout, budget and truncated; a writer list cut short', async () => {
  const NS = PF.NS
  const ENTRY = `${NS}.entry`
  const [rowan, imani] = PF.SPACE_MEMBERS
  const dara = PF.SPACE_PEOPLE.find((p) => p.displayName === 'Dara')
  const sol = PF.SPACE_PEOPLE.find((p) => p.displayName === 'Sol')
  const read = (w, body) => JSON.parse(w.world.read(JSON.stringify(body)).body).data
  const one = (w, space, d, rkey, collection = ENTRY) => read(w, { space, collections: [collection], dids: [d], record: { did: d, collection, rkey } })
  const latest = (w, space, d) => w.world.inspect.rows(space, d, ENTRY).at(-1)
  const shape = (d) => [d.records.map((r) => r.uri), d.partial, d.truncated, d.writersTruncated, d.failures]

  // The plain fixture: that one record, in the list read's shape; not there, or not a writer: none, and no failure (a definite no).
  const w = spacesWorld('')
  const crew = w.sf.groupUri
  const his = latest(w, crew, rowan.did)
  eq(shape(one(w, crew, rowan.did, his.rkey)), [[`${crew}/${rowan.did}/${ENTRY}/${his.rkey}`], false, false, false, []], 'his record alone (was every entry of his)')
  eq(one(w, crew, rowan.did, his.rkey).records[0].value, his.value)
  eq(shape(one(w, crew, rowan.did, '3zzznotthere22')), [[], false, false, false, []], 'not there: none, no failure')
  eq(shape(one(w, crew, sol.did, his.rkey)), [[], false, false, false, []], 'Sol never wrote there: none, no failure')
  eq(read(w, { space: crew, collections: [ENTRY] }).records.length, 11, 'a list read still brings every writer’s')

  // partial and timeout: Rowan named, nothing of his, for the record too.
  for (const [word, code] of [
    ['partial', 'unreachable'],
    ['timeout', 'timeout'],
  ]) {
    const x = spacesWorld(word)
    const list = read(x, { space: x.sf.groupUri, collections: [ENTRY] })
    eq([list.partial, list.truncated, list.writersTruncated, list.failures], [true, false, false, [{ did: rowan.did, code, collections: [ENTRY] }]], `${word}: the board read`)
    ok(list.writers.includes(rowan.did) && !list.records.some((r) => r.did === rowan.did), `${word}: still a writer, none of his`)
    eq(shape(one(x, x.sf.groupUri, rowan.did, latest(x, x.sf.groupUri, rowan.did).rkey)), [[], true, false, false, [{ did: rowan.did, code, collections: [ENTRY] }]], `${word}: his record`)
    eq(x.problems, [])
  }

  // budget: no room for Dara, which cuts the read short.
  const b = spacesWorld('budget')
  const rain = b.group('rainshadow').uri
  const ridge = read(b, { space: rain, collections: [ENTRY, `${NS}.number`] })
  eq([ridge.partial, ridge.truncated, ridge.writersTruncated, ridge.failures], [true, true, false, [{ did: dara.did, code: 'budget', collections: [ENTRY, `${NS}.number`] }]], 'budget: the board read')
  eq(shape(one(b, rain, dara.did, latest(b, rain, dara.did).rkey)), [[], true, true, false, [{ did: dara.did, code: 'budget', collections: [ENTRY] }]], 'budget: her record')
  eq(read(b, { space: crew, collections: [ENTRY] }).partial, false, 'Morning run crew reads whole (Dara isn’t in it)')

  // cut: the writer list stops before Rowan: left out unnamed, his record 'truncated'.
  const c = spacesWorld('cut')
  const cl = read(c, { space: c.sf.groupUri, collections: [ENTRY] })
  eq([cl.partial, cl.truncated, cl.writersTruncated, cl.failures, cl.writers.includes(rowan.did), cl.records.some((r) => r.did === rowan.did)], [true, true, true, [], false, false], 'cut: the list read')
  eq(shape(one(c, c.sf.groupUri, rowan.did, latest(c, c.sf.groupUri, rowan.did).rkey)), [[], true, true, true, [{ did: rowan.did, code: 'truncated', collections: [ENTRY] }]], 'cut: his record can’t be told')
  const hers = latest(c, c.sf.groupUri, imani.did)
  eq(one(c, c.sf.groupUri, imani.did, hers.rkey).records.map((r) => r.rkey), [hers.rkey], 'cut: Imani is listed, her record reads')
  eq(read(c, { space: rain, collections: [ENTRY] }).writersTruncated, false, 'only Morning run crew’s list is cut')
  // The app's own reader over it: the check-in page's `cut`, the board and the members read in part.
  await withFetch(c, async () => {
    const out = await svc.readAcrossMembers(c.client, c.sf.groupUri, [ENTRY], { dids: [rowan.did], record: { did: rowan.did, collection: ENTRY, rkey: latest(c, c.sf.groupUri, rowan.did).rkey } })
    eq([out.partial, svc.readCutShort(out, rowan.did, ENTRY)], [true, true], 'useActivityItem reads it as cut (the same again next time)')
    const field = await svc.loadSpaceChallengeField(c.client, c.sf.groupUri, 'number')
    ok(field.partial || field.truncated, 'Crew 400 km’s board is partial')
    ok(!field.participants.some((p) => p.did === rowan.did), 'and missing Rowan')
    eq((await svc.loadGroupMembers(c.client, c.sf.groupUri, { me: PREVIEW_DID })).partial, true, 'the members read comes back in part')
  })
  const t = spacesWorld('timeout')
  await withFetch(t, async () => {
    const out = await svc.readAcrossMembers(t.client, t.sf.groupUri, [ENTRY], { dids: [rowan.did], record: { did: rowan.did, collection: ENTRY, rkey: latest(t, t.sf.groupUri, rowan.did).rkey } })
    eq([out.partial, svc.readCutShort(out, rowan.did, ENTRY)], [true, false], 'a timeout is no answer: Try again, never cut')
  })
  eq(c.problems, [])

  // gone: the day he deleted is out of his repo; a link still names it, and finds nothing.
  const g = spacesWorld('gone')
  eq(g.sf.removed.map((r) => [r.uri.split('/')[6], r.value.date, r.value.value]), [[rowan.did, '2026-10-17', 96]])
  eq(shape(one(g, g.sf.groupUri, rowan.did, g.sf.removed[0].uri.split('/').pop())), [[], false, false, false, []], 'gone: none, no failure (the page says it is gone)')
  eq(g.world.inspect.rows(g.sf.groupUri, rowan.did, ENTRY).length, 3, 'three days left')
  eq(g.problems, [])
})

await check('idle, opened, own-challenge (H3): a board member with nothing logged (a real 0 for a sum, no figure for an average), your tracker in a group opened to anyone, a challenge of yours in a group closed to you', async () => {
  const NS = PF.NS
  const [rowan, imani] = PF.SPACE_MEMBERS
  const G = await import('../src/utils/goals.js')
  const i = spacesWorld('idle')
  const crew = i.sf.groupUri
  const challenges = i.world.inspect.rows(crew, PREVIEW_DID, `${NS}.challenge`)
  eq(challenges.map((r) => [r.value.name, r.value.goal.aggregation]).sort(), [['Crew 400 km', 'sum'], ['Steady 10', 'mean']])
  const steady = `${crew}/${PREVIEW_DID}/${NS}.challenge/${challenges.find((r) => r.value.name === 'Steady 10').rkey}`
  const binds = [PREVIEW_DID, rowan.did, imani.did].map((d) => i.world.inspect.rows(crew, d, `${NS}.challengeParticipant`).find((p) => p.value.challenge === steady))
  ok(binds.every((p) => p && p.value.joinedVia === 'bind'), 'each of you counts your Crew km for it')
  const herTrack = i.world.inspect.rows(crew, imani.did, `${NS}.number`)[0]
  eq(i.world.inspect.rows(crew, imani.did, `${NS}.entry`).length, 0, 'Imani logged nothing')
  ok(binds[2].value.tracker.endsWith(`/${herTrack.rkey}`), 'with her Crew km')
  const tracker = (goal) => ({ uri: binds[2].value.tracker, substrate: 'number', value: { ...herTrack.value, goal } })
  eq(G.deriveGoalStatus(tracker(challenges.find((r) => r.value.name === 'Crew 400 km').value.goal), []).current, 0, 'a sum of nothing is a real 0')
  eq(G.deriveGoalStatus(tracker(challenges.find((r) => r.value.name === 'Steady 10').value.goal), []).current, null, 'an average of nothing is no figure (the board shows none: F4-n1)')
  eq(i.problems, [])

  const o = spacesWorld('opened')
  const commons = o.group('commons').uri
  const swaps = o.world.inspect.rows(commons, PREVIEW_DID, `${NS}.number`)
  eq([swaps.map((r) => r.value.name), o.world.inspect.rows(commons, PREVIEW_DID, `${NS}.entry`).length], [['Seed swaps'], 2])
  ok(o.world.inspect.held().includes(commons), 'your PDS lists the space you wrote into')
  eq(o.world.inspect.hostGroup(o.group('commons').did).spaces[0].readableBy, ['member', 'public'], 'opened to anyone')
  // A day logged on Seed swaps lands (the host takes a member's write
  // whoever may read it); a new tracker there is a problem of the run
  // (wave 6b E9: an open group is never offered as a place for new data).
  o.world.proxy('com.atproto.space.putRecord', { http: 'POST', body: { space: commons, repo: PREVIEW_DID, collection: `${NS}.entry`, rkey: 'x', record: { $type: `${NS}.entry`, tracker: `${commons}/${PREVIEW_DID}/${NS}.number/${swaps[0].rkey}`, value: 1 } } })
  eq(o.problems, [], 'a log on what you keep there is no failure')
  o.world.proxy('com.atproto.space.putRecord', { http: 'POST', body: { space: commons, repo: PREVIEW_DID, collection: `${NS}.number`, rkey: 'y', record: { $type: `${NS}.number`, name: 'Plot 4' } } })
  ok(o.problems.length === 1 && o.problems[0].includes('opened that group to anyone'), 'a new tracker there is a problem of the run')

  const r = spacesWorld('refused,own-challenge')
  const track = r.group('track').uri
  const ladder = r.world.inspect.rows(track, PREVIEW_DID, `${NS}.challenge`)
  eq(ladder.map((x) => x.value.name), ['Lap ladder'])
  ok(Date.parse(ladder[0].value.startDate) < now.getTime() && Date.parse(ladder[0].value.endDate) > now.getTime(), 'running at now')
  eq(r.world.inspect.rows(track, PREVIEW_DID, `${NS}.challengeParticipant`).length, 0, 'never joined')
  await withFetch(r, async () => {
    const bundle = await svc.loadSpaceBundle(r.client.agent, PREVIEW_DID, track)
    eq(bundle.challenges.map((x) => x.value.name), ['Lap ladder'], 'the store reads it from your own repo there')
    eq((await caught(svc.readAcrossMembers(r.client, track, [`${NS}.challengeParticipant`])))?.refused, 'deleted', 'and its group is closed to you')
  })
  eq(r.problems, [])
})

await check('--variant undated (H3): a count dated by another field over more records than one sync reads, so the sync can’t count it', async () => {
  const f = buildFixture(PREVIEW_DID, now, { variant: 'undated' })
  const walks = f.records['run.strides.walk']
  eq(walks.length, 4100)
  ok(walks.every((r) => Date.parse(r.value.createdAt) < now.getTime() && Date.parse(r.value.startedAt) < Date.parse(r.value.createdAt)), 'every walk before now, written after it began')
  const t = f.snapshot.trackers.find((x) => x.value.name === 'Night walks')
  eq([t.substrate, t.value.connection.metric, t.value.connection.dateField, t.value.connection.collection], ['number', 'count', 'startedAt', 'run.strides.walk'])
  const { datedByKey } = await import('../src/utils/connection.js')
  eq(datedByKey(t.value.connection), false, 'its day comes from another field: the forward read can’t stop at the connected day')
  eq((f.snapshot.entriesByTracker[t.uri] || []).length, 0, 'nothing logged')
  const { listForeignRecords } = await import('../src/services/connectionService.js')
  const agent = { com: { atproto: { repo: { listRecords: async ({ collection, limit, cursor }) => {
    const rows = f.records[collection] || []
    const n = Math.max(1, Math.min(100, Number(limit) || 50))
    const start = cursor ? Number(cursor) || 0 : 0
    return { data: { records: rows.slice(start, start + n), cursor: start + n < rows.length ? String(start + n) : undefined } }
  } } } } }
  const read = await listForeignRecords(agent, PREVIEW_DID, 'run.strides.walk')
  eq([read.capped, read.records.length], [true, 4000], 'the page cap stops it with more left: trackerStore#syncConnectedTracker notes undated')
  let clash = ''
  try {
    buildFixture(PREVIEW_DID, now, { variant: 'no-trackers,undated' })
  } catch (e) {
    clash = e.message
  }
  ok(clash.includes("doesn't go with"), clash)
  eq(listNames('--variant', 'undated', 'detail:Night walks').status, 0)
})

await check('verify:ui6: the connected variants combine: each tracker keeps its own rkey (connected, uncounted and undated made the same minute shared one)', () => {
  for (const variant of ['uncounted,undated', 'connected,uncounted', 'connected,undated', 'connected,uncounted,undated']) {
    const f = buildFixture(PREVIEW_DID, now, { variant })
    for (const [collection, rows] of Object.entries(f.records)) {
      if (!collection.startsWith('to.atpota.tracker.') || collection.endsWith('.entry')) continue
      const seen = new Map()
      for (const r of rows) seen.set(r.uri, (seen.get(r.uri) || 0) + 1)
      const twice = [...seen].filter(([, n]) => n > 1).map(([u]) => u)
      eq(twice, [], `${variant}: ${collection} holds no record twice`)
    }
    const names = f.snapshot.trackers.map((t) => t.value.name)
    for (const want of variant.split(',').map((v) => ({ connected: 'Posts', uncounted: 'Artists heard', undated: 'Night walks' })[v])) ok(names.includes(want), `${variant}: ${want} is there`)
  }
})

await check('the level the --social You shows (F2): the higher of the view’s 4160 and this device’s 4162, online too; the README says so, and that a held AppView read fails at the app’s deadline', async () => {
  const { levelShown } = await bundled('src/hooks/useLeveling.js')
  const shown = levelShown(deriveLeveling(social.snapshot), av.views.trackerapp_levels.find((r) => r.did === PREVIEW_DID).xp)
  eq([shown.xp, shown.level, shown.progress.toNext, shown.source], [4162, 9, 338, 'local'], 'You and Achievements read 4,162 XP, 338 to 10, the AppView answering')
  eq(levelShown(deriveLeveling(base.snapshot), 4160).progress.toNext, 340, 'without --social, D16’s 340')
  const readme = readFileSync(fileURLToPath(new URL('./preview/README.md', import.meta.url)), 'utf8')
  ok(!/only shows offline before the\s+AppView has ever answered/.test(readme), 'README: the old trade-off is gone')
  ok(/4,162 XP, 338 XP to 10, online as offline/.test(readme) && /\| D16 \| Level 9, "340 XP to 10" \| Level 9, "338 XP to 10"/.test(readme), 'README: the trade-off, and the Known gaps row')
  const src = readFileSync(fileURLToPath(new URL('../src/services/supabase.js', import.meta.url)), 'utf8')
  const ms = Number(/APPVIEW_TIMEOUT_MS = ([\d_]+)/.exec(src)?.[1].replace(/_/g, ''))
  ok(ms > 0 && readme.includes(`gives a read ${ms / 1000} s\n  (\`src/services/supabase.js#APPVIEW_TIMEOUT_MS\`)`), `README: --appview hold ends at ${ms / 1000} s as a failed read`)
  const sf = readFileSync(fileURLToPath(new URL('./preview/socialFixture.mjs', import.meta.url)), 'utf8')
  ok(!/local\s*\/\/ derivation \(shown offline\)/.test(sf) && sf.includes('levelShown'), 'socialFixture.mjs says the same')
})

await check('a page that runs off the side fails the shot, on a phone too, where the overflow widens the layout viewport (innerWidth) with it', () => {
  eq(F.overflowProblem({ scrollWidth: 390, width: 390, screenWidth: 390 }), null)
  eq(F.overflowProblem({ scrollWidth: 1280, width: 1280, screenWidth: 1280 }), null)
  ok(/wider than the 390px viewport/.test(F.overflowProblem({ scrollWidth: 420, width: 390, screenWidth: 390 }) || ''), 'scrollWidth past the viewport')
  ok(/587px wide on a 390px screen/.test(F.overflowProblem({ scrollWidth: 587, width: 587, screenWidth: 390 }) || ''), 'a phone whose layout viewport grew to fit the overflow')
  eq(F.overflowProblem({ scrollWidth: 390, width: 390, screenWidth: null }), null, 'no screen width read: only the old test')
})

await check('--variant uncounted: a distinct connection over more records than one sync reads, so the sync can’t count it', async () => {
  const f = buildFixture(PREVIEW_DID, now, { variant: 'uncounted' })
  const plays = f.records['fm.teal.alpha.feed.play']
  eq(plays.length, 4100)
  ok(plays.every((r) => Date.parse(r.value.createdAt) < now.getTime()), 'every play before now')
  const t = f.snapshot.trackers.find((x) => x.value.name === 'Artists heard')
  eq([t.substrate, t.value.connection.metric, t.value.connection.field, t.value.connection.collection], ['number', 'distinct', 'artistName', 'fm.teal.alpha.feed.play'])
  eq((f.snapshot.entriesByTracker[t.uri] || []).length, 0, 'nothing logged')
  // The app's own reader, paged as the fake PDS pages (100 a page at most).
  const { listForeignRecords } = await import('../src/services/connectionService.js')
  const agent = { com: { atproto: { repo: { listRecords: async ({ collection, limit, cursor }) => {
    const rows = f.records[collection] || []
    const n = Math.max(1, Math.min(100, Number(limit) || 50))
    const start = cursor ? Number(cursor) || 0 : 0
    return { data: { records: rows.slice(start, start + n), cursor: start + n < rows.length ? String(start + n) : undefined } }
  } } } } }
  const read = await listForeignRecords(agent, PREVIEW_DID, 'fm.teal.alpha.feed.play')
  eq([read.capped, read.records.length], [true, 4000], 'the page cap stops it with more left: trackerStore#syncConnectedTracker notes uncounted')
  let clash = ''
  try {
    buildFixture(PREVIEW_DID, now, { variant: 'no-trackers,uncounted' })
  } catch (e) {
    clash = e.message
  }
  ok(clash.includes("doesn't go with"), clash)
})

await check('the account’s own host answers its repo head, and the head moves with every write (D11: the store’s head gate runs in a shoot)', async () => {
  const pds = S.SOCIAL_PDS
  const doc = F.accountDidDoc({ did: PREVIEW_DID, handle: 'alex.tracker.test' }, pds)
  const { extractPdsEndpoint } = await import('../src/utils/didResolver.js')
  eq(extractPdsEndpoint(doc), pds, 'the store finds the host in describeRepo’s DID document')
  let n = 0
  const head = () => ({ cid: `bafy${n}`, rev: `rev${n}` })
  const at = (did) => new URL(`${pds}/xrpc/com.atproto.sync.getLatestCommit?did=${encodeURIComponent(did)}`)
  const a = F.ownHeadAnswer(at(PREVIEW_DID), { pds, did: PREVIEW_DID, head })
  ok(a?.status === 200 && a.headers['access-control-allow-origin'] === '*', 'answered, readable from the app’s origin')
  n++
  const b = F.ownHeadAnswer(at(PREVIEW_DID), { pds, did: PREVIEW_DID, head })
  ok(JSON.parse(a.body).rev !== JSON.parse(b.body).rev, 'a write moves the rev')
  eq(F.ownHeadAnswer(at('did:plc:someone'), { pds, did: PREVIEW_DID, head })?.status, 400, 'someone else’s repo isn’t this account’s')
  eq(F.ownHeadAnswer(new URL(`${pds}/xrpc/com.atproto.repo.listRecords`), { pds, did: PREVIEW_DID, head }), null, 'anything else goes on to the people’s hosts')
  const shoot = readFileSync(new URL('./preview/shoot.mjs', import.meta.url), 'utf8')
  ok(/didDoc: accountDidDoc\(fixture, SOCIAL_PDS\)/.test(shoot) && /ownHeadAnswer\(u, \{ pds: SOCIAL_PDS/.test(shoot), 'the fake BFF’s describeRepo and the external route use them')
})

// Wave 6c G5: a full-page shot (--full, the wide size) without Playwright's
// fullPage, whose capture resizes the page for a moment and fires a
// (max-width: 999px) change even at 1440 wide, so a screen that follows the
// breakpoint remounted mid-shot ("A member" for Rowan and Imani on a wide
// group page). shoot.mjs#fullShot makes the viewport as tall as the page at
// its own width, settles, shoots the viewport and puts it back: in a bare
// page, no breakpoint change, the whole height in the PNG, the viewport
// restored, and a page that grows as it lengthens shot whole.
{
  const shoot = readFileSync(fileURLToPath(new URL('./preview/shoot.mjs', import.meta.url)), 'utf8')
  await check('wave 6c G5: no shot uses Playwright’s fullPage; both go through fullShot', () => {
    ok(!/page\.screenshot\(\{[^}]*fullPage/.test(shoot), 'page.screenshot is never asked for fullPage')
    eq((shoot.match(/await fullShot\(page, file, \{/g) || []).length, 2, 'the shot and the failed shot')
    ok(/settle: async \(\) => \{\s*await waitQuiet\(activity\)/.test(shoot), 'the shot settles again at its new height')
    // verify:g: fullShot measures the page with page.evaluate, which a page
    // mid navigation can't answer; Playwright's fullPage didn't need the
    // page's script, so the failed shot falls back to the viewport as it is.
    ok(/await fullShot\(page, file, \{ full: opts\.full \|\| !!size\.fullPage, viewport: size\.viewport \}\)\.catch\(\(\) => page\.screenshot\(\{ path: file \}\)\.catch\(\(\) => \{\}\)\)/.test(shoot), 'a failed shot the page can’t be measured for is still a viewport shot')
  })
  const m = /async function fullShot\([\s\S]*?\n\}\n(?=\/\/ FULL_SHOT_END)/.exec(shoot)
  const chromium = m ? await loadChromium() : null
  let browser = null
  try {
    browser = chromium && (await chromium.launch())
  } catch (e) {
    console.log(`skip  wave 6c G5 in a browser (no browser: ${String(e?.message || e).split('\n')[0]})`)
  }
  if (!m) {
    await check('wave 6c G5: shoot.mjs#fullShot shoots a tall page at the viewport’s width', () => {
      throw new Error('shoot.mjs has no fullShot (between its function and // FULL_SHOT_END)')
    })
  } else if (!chromium) console.log('skip  wave 6c G5 in a browser (playwright not found)')
  if (browser && m) {
    const fullShot = new Function(`return (${m[0]})`)()
    const { mkdtempSync, rmSync } = await import('node:fs')
    const { tmpdir } = await import('node:os')
    const { join } = await import('node:path')
    const dir = mkdtempSync(join(tmpdir(), 'full-shot-'))
    // A PNG's own size, from its IHDR.
    const pngSize = (file) => {
      const b = readFileSync(file)
      return { width: b.readUInt32BE(16), height: b.readUInt32BE(20) }
    }
    const viewport = { width: 1440, height: 960 }
    const page = async (body) => {
      const p = await browser.newPage({ viewport, deviceScaleFactor: 1 })
      await p.setContent(`<!doctype html><style>html,body{margin:0}</style><body>${body}<script>
window.__media = 0; window.__resizes = 0
matchMedia('(max-width: 999px)').addEventListener('change', () => window.__media++)
addEventListener('resize', () => window.__resizes++)
</script></body>`)
      return p
    }
    try {
      await check('wave 6c G5: fullShot shoots a tall page whole with no breakpoint change, then puts the viewport back', async () => {
        const p = await page('<div style="height:3000px;background:linear-gradient(#fff,#000)"></div>')
        let settled = 0
        const file = join(dir, 'tall.png')
        await fullShot(p, file, { full: true, viewport, settle: async () => settled++ })
        eq(await p.evaluate(() => window.__media), 0, 'no (max-width: 999px) change')
        eq(pngSize(file), { width: 1440, height: 3000 }, 'the whole height, at the viewport’s width')
        eq(p.viewportSize(), viewport, 'the viewport is back')
        ok(settled >= 1, 'it settled at the new height')
        await p.close()
      })
      await check('wave 6c G5: a page that grows as the viewport lengthens is measured again; a short page or full off is the viewport', async () => {
        // min-height in vh plus a footer: each taller viewport makes it taller still, once more is enough to hold the footer.
        const p = await page('<div style="min-height:150vh"></div><footer style="height:200px"></footer>')
        const file = join(dir, 'grows.png')
        await fullShot(p, file, { full: true, viewport })
        ok(pngSize(file).height > 960 * 1.5 + 200, `measured again after the first pass (${pngSize(file).height}px)`)
        eq(p.viewportSize(), viewport, 'the viewport is back')
        await p.close()
        const q = await page('<div style="height:400px"></div>')
        await fullShot(q, join(dir, 'short.png'), { full: true, viewport })
        eq(pngSize(join(dir, 'short.png')), { width: 1440, height: 960 }, 'a short page: the viewport')
        await fullShot(q, join(dir, 'plain.png'), { full: false, viewport })
        eq(await q.evaluate(() => window.__resizes), 0, 'and nothing resized')
        await q.close()
      })
    } finally {
      rmSync(dir, { recursive: true, force: true })
      await browser.close()
    }
  }
}

console.log(`\ncheck-preview-social: ${passed} passed${gaps ? `, ${gaps} known gap(s) against the artboards (README "Known gaps")` : ''}${failed ? `, ${failed} failed` : ''}`)
process.exit(failed ? 1 : 0)
