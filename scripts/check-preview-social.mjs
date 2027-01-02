#!/usr/bin/env node
/**
 * check-preview-social — the harness's --social fakes (scripts/preview/):
 * the social fixture's artboard figures (D1, D11, DD5, D12, D13, D15), the
 * fake AppView's PostgREST answers through the real query builder
 * (@supabase/postgrest-js, the client src/services/supabase.js makes) and
 * what that client asks with, the SQL views it works out (levels, the challenge board,
 * discovery, referrals), its strictness about columns, the other hosts
 * (Bluesky AppView, PLC, PDS), the target shortcuts, the run-wide flags
 * (--first-load, --cold and --preload's lazy screens among them; --pds, the
 * people's PDS failing or held), --goto's wait for the new screen and a
 * step's settle (in a bare browser page; skipped without one), --absent's
 * names and --expect-path's decoded compare, the P6.18 fixture variants
 * (no-trackers, all-archived, reminders-off), the P8.1 `measured` variant
 * (every km and kg in base units, in the social and space fixtures too; its
 * table against src/utils/units.js; the board's sql/025 dimension rule) and
 * --units (preferences.units, parseUnits, the suffix), the P8.3
 * `private-fields` variant (Ride's heart rates only ever in the personal
 * space's parts, one per Ride entry by rkey, the snapshot joined in the
 * store's own shape, --spaces off's none, Mira's Swim; no private value and
 * no part URI in any public record, PDS or AppView row) with the default
 * fakes exactly as they were, the P8.4 `areas` variant (Body's private part
 * in the personal space at Body's rkey, Resting pulse after Weight, the
 * snapshot holding it with --spaces or --spaces off and nothing without
 * either; no public record changing; area:, the --all rows, README and
 * --help), the P8.5 `workouts` variant (Running, Cycling and Pool swims:
 * the sport's own columns and metrics from src/utils/workout.js, form rows
 * in base units, Running last in the evening check-in and evening:done's
 * run at 21:14, New area's Running and Cycling templates finding them, the
 * shot names, the clashes, README and --help; nothing else changing), the
 * P8.6 `routes` variant (it brings workouts; Running's five newest rows and
 * Cycling's three imports, keyed by route.js's own importRkey from the
 * synthetic GPX each was read from, in the store's key order, no backfill;
 * every other record the workouts variant's; each public route at most 500
 * points, trimmed 500, every stored point at least 500 m from the ORIGINAL
 * track's start and end along it and as the crow flies; Cycling's private
 * routes only parts in the personal space with --spaces, the snapshot the
 * core's join byte for byte, never a private polyline or a space URI in a
 * public repo, an AppView row or a feed item; the AppView's sql/026 route
 * column, null on every other entry; Mira's public Running; the shot names,
 * README and --help), --upload and the sample files (fixtures/build.mjs:
 * deterministic, each parsing to its workouts, broken.gpx refused), the
 * friends' check-in
 * occurrences, nothing dated after `now`, and determinism; and signed out
 * (P6.19, --logged-out): the names (two addresses never one file), the
 * screen keys and the addresses a public page stays at, the BFF's 401s, the
 * fake /oauth/login's round trip with the sign-in's nonce, and the network a
 * visitor reads with the AppView dark.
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
 * fails here, not only in a shot. So is what a stranger (no viewer) reads.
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

const { ARTBOARD_NOW, BLOCKED, C: FC, FIXTURE_VARIANTS, MEASURED, PREVIEW_DID, areaParts, at, buildFixture, buildSpaceFixture, dateKey, dayOf, pulseUri, rideParts, rideUri, variantFlags } = await import('./preview/fixture.mjs')
const FP = await import('../src/utils/fieldPrivacy.js')
const AR = await import('../src/utils/areas.js')
const W = await import('../src/utils/workout.js')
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
const { entriesFromItems } = await import('../src/utils/feedItem.js')
const { challengeEntries, featuredChallenge, featuredFromDiscovery, featuredKicker, featuredLine, firstName } = await import('../src/utils/friendsGroups.js')
const { CHALLENGE_SUBSTRATES } = await import('../src/utils/challenge.js')
const { rankLine } = await import('../src/utils/homeModel.js')
const { fromStored } = await import('../src/utils/scale.js')
const U = await import('../src/utils/units.js')
const { occurrenceIndex } = await import('../src/utils/friendsFeed.js')
const { checkinIds, occurrenceCursor, pageFor } = await import('../src/utils/friendsOccurrences.js')
const { existsSync, readFileSync, readdirSync, statSync } = await import('node:fs')
const nodeCrypto = await import('node:crypto')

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
const ENTRY = 'app.ethogram.entry'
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
// A check that drives the services over another fixture (a variant's) sets
// this to { av, net } for its duration.
let fakesOverride = null
const realFetch = globalThis.fetch
globalThis.fetch = async (u, init = {}) => {
  const url = new URL(String(u))
  let res
  if (url.origin === SERVICE_ORIGIN && url.pathname.startsWith(A.APPVIEW_PATH)) {
    const headers = {}
    new Headers(init.headers || {}).forEach((v, k) => (headers[k] = v))
    res = (fakesOverride?.av || av).handle({ method: init.method || 'GET', url, headers })
  } else res = (fakesOverride?.net || net).handle(url, 'fetch')
  if (!res) return realFetch ? new Response('{}', { status: 200, headers: { 'content-type': 'application/json' } }) : null
  const body = res.status === 204 || (init.method || 'GET') === 'HEAD' ? null : res.body
  return new Response(body, { status: res.status, headers: { 'content-type': res.contentType, ...res.headers } })
}
const APPVIEW_ENV = { VITE_SUPABASE_URL: `${SERVICE_ORIGIN}${A.APPVIEW_PATH}`, VITE_SUPABASE_ANON_KEY: A.APPVIEW_ANON_KEY }
async function bundled(rel, env = APPVIEW_ENV) {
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
      'import.meta.env': JSON.stringify(env),
      'process.env.NODE_ENV': '"production"',
    },
  })
  return import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
}
const feed = await bundled('src/services/feedService.js')
const notifications = await bundled('src/services/notificationService.js')

await check('the client (src/services/supabase.js): where it asks, with the key, in the trackerapp schema; null where it is not configured', async () => {
  const sent = async (env) => {
    const { supabase } = await bundled('src/services/supabase.js', env)
    if (!supabase) return supabase
    const was = globalThis.fetch
    const asked = []
    globalThis.fetch = async (url, init) => {
      asked.push([init.method, String(url), Object.fromEntries(new Headers(init.headers))])
      return new Response('[]', { status: 200, headers: { 'content-type': 'application/json' } })
    }
    try {
      await supabase.from('trackerapp_levels').select('did')
      await supabase.rpc('trackerapp_accounts_here', { dids: [] })
    } finally {
      globalThis.fetch = was
    }
    return asked
  }
  const key = { apikey: 'a.key', authorization: 'Bearer a.key' }
  // The address as Supabase gives it, and as people paste it.
  for (const url of ['https://index.test', 'https://index.test/', ' https://index.test ']) {
    eq(await sent({ VITE_SUPABASE_URL: url, VITE_SUPABASE_ANON_KEY: 'a.key' }), [
      ['GET', 'https://index.test/rest/v1/trackerapp_levels?select=did', { 'accept-profile': 'trackerapp', ...key }],
      ['POST', 'https://index.test/rest/v1/rpc/trackerapp_accounts_here', { ...key, 'content-profile': 'trackerapp', 'content-type': 'application/json' }],
    ], `"${url}"`)
  }
  for (const env of [{}, { VITE_SUPABASE_URL: 'https://index.test' }, { VITE_SUPABASE_ANON_KEY: 'a.key' }, { VITE_SUPABASE_URL: '', VITE_SUPABASE_ANON_KEY: '' }]) eq(await sent(env), null, JSON.stringify(env))
})

// ------------------------------------------------------------- the fixture

await check("Alex: the AppView level is the app's (2870, Level 8 Committed, 280 to 9); the --social like is left out of it, the local derivation counts it", () => {
  const row = av.views.trackerapp_levels.find((r) => r.did === PREVIEW_DID)
  eq(row.xp, deriveLeveling(base.snapshot).xp, 'the default fixture derivation')
  eq(row.xp, 2870, 'xp')
  const lv = levelingFromXp(row.xp)
  eq([lv.level, lv.title], [8, 'Committed'], 'level')
  eq(row.referrals, 0, 'referrals (no XP the artboard does not show)')
  eq(row.likes, 0, 'likes counted in the view')
  // The trade-off (README): offline, before the AppView answers, You reads 2872.
  eq(deriveLeveling(social.snapshot).xp, 2872, 'local derivation with the like')
  eq(social.own.map((o) => o.collection).sort(), ['app.bsky.graph.follow', 'app.bsky.graph.follow', 'app.ethogram.like'], 'own records')
  eq((base.records['app.ethogram.like'] || []).length, 0, 'base.records untouched')
  eq(base.snapshot.likes, [], 'base snapshot untouched')
})

await check('parity holds on the variants too (each the SQL sum over the indexed rows)', () => {
  for (const variant of ['evening:done', 'journal', 'depth,legacy-extra', 'connected', 'dashboards', 'measured', 'metrics', 'metrics,measured', 'workouts', 'workouts,evening:done', 'workouts,measured', 'workouts,private-fields', 'routes', 'routes,private-fields', 'routes,measured']) {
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

await check('a board won on days (sql/039): Read every day has rows for Mira, Sam and Alex, ranked by the longest run', () => {
  const read = base.snapshot.challenges.find((c) => c.value.name === 'Read every day')
  const rows = av.views.trackerapp_challenge_leaderboard.filter((r) => r.challenge_uri === read.uri)
  eq(rows.map((r) => r.participant_handle.split('.')[0]).sort(), ['alexrivera', 'miraokafor', 'samlee'])
  eq([read.value.goal?.type, read.value.winBy], ['streak', undefined], 'an old one: a streak, with no winBy')
  ok(rows.every((r) => r.total > 0 && r.days_logged >= r.total), 'a run is never longer than the days logged')
  eq([...new Set(rows.map((r) => `${r.rank_by} ${r.measure}`))], ['total run'], 'what it ranks by')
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
  const profile = social.repos[MIRA]['app.ethogram.profile'][0].value
  eq(profile.description, 'Runner, slow gardener, reads on the bus.')
})

await check("Mira this week, the fixture's side of D15: Run 32.1 km, Reading 5h 05m, the chard note last, five nights of Sleep averaging 7h 20m", () => {
  const mon = '2026-10-12'
  const entries = social.repos[MIRA]['app.ethogram.entry'].map((e) => e.value)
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
// A measured template's totals are base units at its dimension's scale
// (D-24, sql/025): read through the template's measure, a record number
// (metres); a free-text one's at the template's own scale, as before.
async function publicBoard(challenge, query = from) {
  const v = challenge.value
  const { data } = await query('trackerapp_challenge_leaderboard').select('participant_did,participant_handle,total,days_logged,rank_by').eq('challenge_uri', challenge.uri).limit(200)
  const measure = U.measureOfSpec(v.template)
  const current = (total) => (measure ? U.storedToBase(Number(total) || 0, measure) : fromStored(Number(total) || 0, v.template?.scale || 0))
  const rows = data.map((r) => ({ id: r.participant_did, did: r.participant_did, current: current(r.total), you: r.participant_did === PREVIEW_DID }))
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
    .eq('backfill', false)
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
  ok(social.repos[PREVIEW_DID]['app.ethogram.like'].some((l) => l.value.subject === lead.uri), "Alex's repo")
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

// The cursor in PostgREST's own words, through the real client: what follows
// an entry in the feeds' order, its address in quotes.
await check('All, seven at a time, is All: every check-in once and in order', async () => {
  const load = (limit, before) => feed.loadGlobalFeed({ viewerDid: PREVIEW_DID, blockedDids: BLOCKED_DIDS, limit, before })
  const whole = (await load(500)).map((i) => i.uri)
  ok(whole.length > 60, `${whole.length} check-ins`)
  const paged = []
  let before = null
  do {
    const page = await load(7, before)
    paged.push(...page.map((i) => i.uri))
    before = page.length === 7 ? page[6] : null
  } while (before)
  eq(paged, whole)
})

await check('a profile’s tiles say from their own light read what the cards’ entries say', async () => {
  const monday = new Date(now.getFullYear(), now.getMonth(), now.getDate() - ((now.getDay() + 6) % 7))
  let tiles = 0
  for (const who of Object.keys(social.repos)) {
    const from = { did: who, viewerDid: PREVIEW_DID, blockedDids: BLOCKED_DIDS }
    const cards = entriesFromItems(await feed.loadUserFeed({ ...from, limit: 500 }))
    const light = await feed.loadRecentEntries({ ...from, since: +monday })
    const recent = entriesFromItems(light.items)
    for (const row of await feed.loadPublicTrackers(who)) {
      // A note quoted may be older than the week; a figure is this week's.
      const of = (by) => (by[row.uri] || []).filter((e) => (row.kind === 'list' && !light.partial) || e.value.date >= dateKey(monday))
      if (row.kind === 'list' && !recent[row.uri]) continue
      eq(trackerTile(row, of(recent), now), trackerTile(row, of(cards), now), `${who} ${row.name}`)
      tiles++
    }
  }
  ok(tiles > 30, `${tiles} tiles`)
})

// D-38 (sql/033): Mira takes Run off her profile. Its public check-ins are
// still in the index as they were written, and none shows anywhere.
await check("a tracker taken off its owner's profile takes its old check-ins out of the feeds and the profile; put back, they return", async () => {
  const run = trackerOf('mira', 'Run')
  const row = av.tables.get('trackerapp_tracker_records').find((r) => r.uri === run.uri)
  ok(row && row.visibility === 'public', 'Run is public in the fixture')
  const seen = async () => {
    const got = [
      await feed.loadGlobalFeed({ viewerDid: PREVIEW_DID, blockedDids: BLOCKED_DIDS, limit: 60 }),
      (await feed.loadFollowingFeed({ did: PREVIEW_DID, blockedDids: BLOCKED_DIDS, limit: 60 })).items,
      await feed.loadUserFeed({ did: MIRA, viewerDid: PREVIEW_DID, blockedDids: BLOCKED_DIDS, limit: 60 }),
      (await feed.loadRecentEntries({ did: MIRA, since: 0, viewerDid: PREVIEW_DID, blockedDids: BLOCKED_DIDS })).items.map((i) => ({ ...i, actorDid: MIRA })),
    ]
    return got.map((items) => [items.filter((i) => i.trackerUri === run.uri).length > 0, items.some((i) => i.actorDid === MIRA)])
  }
  eq(await seen(), [[true, true], [true, true], [true, true], [true, true]], 'before')
  const off = { ...social, repos: { ...social.repos, [MIRA]: Object.fromEntries(Object.entries(social.repos[MIRA]).map(([nsid, rows]) => [nsid, rows.map((r) => (r.uri === run.uri ? { ...r, value: { ...r.value, visibility: 'unlisted' } } : r))])) } }
  const offAv = A.buildAppView(off, { warn: (m) => warnings.push(m) })
  ok(offAv.tables.get('trackerapp_entry_records').some((e) => e.tracker_uri === run.uri && e.visibility === 'public'), 'its check-ins still say public')
  fakesOverride = { av: offAv, net }
  try {
    eq(await seen(), [[false, true], [false, true], [false, true], [false, true]], 'off her profile: Run is gone, the rest of hers stays')
  } finally {
    fakesOverride = null
  }
  eq(await seen(), [[true, true], [true, true], [true, true], [true, true]], 'and back')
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
  // quiet: everyone else's check-ins are there, the last days of who Alex follows aren't.
  const feedOf = (mode) => JSON.parse(A.buildAppView(social, { mode, warn: () => {} }).handle({ method: 'GET', url: new URL(`http://preview.test${A.APPVIEW_PATH}/rest/v1/trackerapp_feed_entries?select=did,created_at`), headers: {} }).body)
  const late = (rows, did) => rows.filter((r) => (r.did === did) && Date.parse(r.created_at) > +now - 5 * 86400000).length
  const [as, quiet] = [feedOf(null), feedOf('quiet')]
  ok(late(as, MIRA) > 0 && late(quiet, MIRA) === 0 && quiet.some((r) => r.did === MIRA), 'quiet: only her older ones')
  eq(late(quiet, social.byKey.get('tomas').did), late(as, social.byKey.get('tomas').did), 'quiet: whom he doesn’t follow are as they were')
  eq(A.APPVIEW_MODES, ['hold', 'error', 'empty', 'quiet'])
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
  eq(get('https://typeahead.waow.tech/xrpc/app.bsky.actor.searchActorsTypeahead?q=mi&limit=3').body.actors[0].handle, 'miraokafor.bsky.social', 'the index asked first')
  const doc = get(`https://plc.directory/${encodeURIComponent(MIRA)}`).body
  eq(doc.service[0].serviceEndpoint, S.SOCIAL_PDS)
  eq(get('https://plc.directory/did%3Aplc%3Anobody').status, 404)
  const pds = `${S.SOCIAL_PDS}/xrpc`
  eq(get(`${pds}/com.atproto.repo.getRecord?repo=${MIRA}&collection=app.ethogram.profile&rkey=self`).body.value.displayName, 'Mira Okafor')
  eq(get(`${pds}/com.atproto.repo.getRecord?repo=${MIRA}&collection=app.ethogram.preferences&rkey=self`).status, 400)
  const jonas = did('jonas')
  const p1 = get(`${pds}/com.atproto.repo.listRecords?repo=${jonas}&collection=app.ethogram.checkin&limit=10`).body
  const p2 = get(`${pds}/com.atproto.repo.listRecords?repo=${jonas}&collection=app.ethogram.checkin&limit=10&cursor=${p1.cursor}`).body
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
  const lead = social.repos[MIRA]['app.ethogram.entry'].find((e) => e.value.date === '2026-10-18' && e.value.value === 84)
  eq(S.socialPath('activity', 'Mira', social), `/activity/${MIRA}/${lead.uri.split('/').pop()}`)
  ok(/^\/profile\/did:plc:preview7friend7mira\/app\.ethogram\.number\/\w+$/.test(S.socialPath('detail', 'Mira/Run', social)), 'detail')
  ok(S.socialPath('challenge', '100 km in November', social).startsWith(`/challenge/${did('ana')}/`), 'challenge')
  eq(S.socialPath('challenge', 'Autumn kilometres', social), null, "Alex's own resolve the usual way")
  eq(S.socialPath('detail', 'Run', social), null, 'a tracker name is not a person')
  eq(S.socialPath('person', 'rowan/following', social), `/profile/${did('rowan')}/following`)
  eq(S.referrerRef('mira', base), 'miraokafor.bsky.social')
  eq(S.referrerRef(MIRA, base), MIRA)
})

await check('targets, signed out too: challenge-link, activity-link, history:/log:/settings: on someone else’s tracker', () => {
  const nov = social.challenges.find((c) => c.value.name === '100 km in November')
  eq(S.socialPath('challenge-link', '100 km in November', social), `/profile/${did('ana')}/app.ethogram.challenge/${nov.rkey}`, 'challenge-link')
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
    [`/profile/${MIRA}`, `/profile/miraokafor.bsky.social/check-ins?ref=x`, run, `${run}/history`, `${run}/log`, `${run}/edit`, lead, `/challenge/${PREVIEW_DID}/${autumn.rkey}`, `/profile/${PREVIEW_DID}/app.ethogram.challenge/${autumn.rkey}`, '/', '/create-account', '/friends', '/profile/edit'].map(F.signedOutScreen),
    ['profile', 'profile', 'tracker', 'tracker', 'sign-in', 'sign-in', 'activity', 'challenge', 'challenge', 'landing', 'create-account', 'sign-in', 'sign-in'],
  )
  eq(['/privacy', '/terms/', '/Contact?x=1'].map(F.signedOutScreen), ['privacy', 'terms', 'contact'], 'the legal pages are three screens')
  eq([F.landingAddress('/profile/x?ref=mira&tab=1'), F.landingAddress('/profile/x?ref=mira'), F.landingAddress('/profile/did%3Aplc%3Ax'), F.landingAddress('/?error=access_denied')], ['/profile/x?tab=1', '/profile/x', '/profile/did%3Aplc%3Ax', '/'], 'less what the app takes off at boot')
  // H2: a path that starts '//' is a path, not a host; the sign-in's nonce and a link's stray session come off too.
  eq([F.landingAddress(`//profile/${MIRA}`), F.landingAddress(`/profile//${MIRA}?ref=a`), F.landingAddress('/x?signin=n1&tab=2'), F.landingAddress('/x?session=t&did=d'), F.landingAddress('/x?ref='), F.landingAddress('/x?signin=n1?error=e')], [`//profile/${MIRA}`, `/profile//${MIRA}`, '/x?tab=2', '/x', '/x?ref=', '/x'], "'//', the nonce, a stray session, an empty ref (kept, as the app keeps it), the backend's second '?'")
  eq(F.TRIP_PARAMS, ['ref', 'session', 'did', 'signin', 'error'], 'the trip params follow oauth-client-backend.js#CALLBACK_PARAMS')
  eq([F.bearerOf({ authorization: 'Bearer abc' }), F.bearerOf({}), F.bearerOf({ authorization: 'Basic abc' })], ['abc', null, null])
  eq(['GET', 'HEAD', 'OPTIONS', 'POST', 'PATCH', 'DELETE'].map(F.isWriteMethod), [false, false, false, true, true, true])
  // The routes that need a session: 401 as the real backend says it; the rest are left to the fake BFF.
  const refusal = (route, http = 'GET') => F.signedOutRefusal(route, { http, xrpc: 'com.atproto.repo.listRecords' })
  for (const [route, http] of [['/oauth/proxy', 'GET'], ['/oauth/proxy', 'POST'], ['/oauth/upload-blob', 'POST'], ['/moderation/report', 'POST'], ['/spaces/read', 'POST'], ['/api/stripe/status', 'GET'], ['/api/stripe/create-checkout-session', 'POST'], ['/push/subscription', 'PUT'], ['/push/config', 'POST']]) {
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
  const get = (n, repo, q = `com.atproto.repo.getRecord?repo=${repo}&collection=app.ethogram.number&rkey=${run}`) => n.handle(new URL(`${S.SOCIAL_PDS}/xrpc/${q}`), 'fetch')
  const everyone = net({ mode: 'error', did: null })
  eq([get(everyone, MIRA).status, get(everyone, did('ben')).status, get(everyone, 'nobody.bsky.social').status, get(everyone, PREVIEW_DID, `com.atproto.repo.listRecords?repo=${PREVIEW_DID}&collection=app.ethogram.number`).status], [502, 502, 502, 502], 'everyone, Alex and an unknown repo too')
  eq(JSON.parse(get(everyone, MIRA).body).error, 'InternalServerError')
  const one = net({ mode: 'error', did: MIRA })
  eq([get(one, MIRA).status, get(one, 'miraokafor.bsky.social').status, get(one, did('ben'), `com.atproto.repo.listRecords?repo=${did('ben')}&collection=app.ethogram.number`).status], [502, 502, 200], 'Mira by DID or handle; Ben answers')
  eq([one.handle(new URL(`https://plc.directory/${MIRA}`), 'fetch').status, one.handle(new URL(`https://public.api.bsky.app/xrpc/app.bsky.actor.getProfiles?actors=${MIRA}`), 'fetch').status], [200, 200], 'her DID document and Bluesky profile still answer')
  // The app reads a 502 as a server that didn't answer, not a record that is gone.
  ok(remoteReadFailure({ status: 502 }) === 'failed' && remoteReadFailure({ status: 400 }) === 'missing', 'utils/trackerPage.js#remoteReadFailure: 502 is failed')
  const hold = net({ mode: 'hold', did: MIRA })
  const url = (repo) => new URL(`${S.SOCIAL_PDS}/xrpc/com.atproto.repo.getRecord?repo=${repo}&collection=app.ethogram.number&rkey=${run}`)
  eq([hold.held(url(MIRA), 'fetch'), hold.held(url(did('ben')), 'fetch'), hold.held(url(MIRA), 'image'), hold.held(new URL(`https://plc.directory/${MIRA}`), 'fetch'), everyone.held(url(MIRA), 'fetch')], [true, false, false, false, false], 'held: her reads only, never an image, PLC or error mode')
  eq(get(hold, MIRA).status, 200, 'answered as usual once let go')
  eq(net(null).held(url(MIRA), 'fetch'), false, 'off: nothing held')
})

await check('--pds :<method> (P8.2): one read fails or waits (a tracker page’s entries) while its record answers; a public listRecords of …entry pages on its cursor', () => {
  const live = { list: (c) => base.records[c] || [], collections: () => Object.keys(base.records) }
  const net = (pds) => makeSocialNet({ directory: social.directory, repos: social.repos, liveRepo: live, did: PREVIEW_DID, pds })
  const LIST = 'com.atproto.repo.listRecords'
  const run = trackerOf('mira', 'Run').uri.split('/').pop()
  const rec = (repo) => new URL(`${S.SOCIAL_PDS}/xrpc/com.atproto.repo.getRecord?repo=${repo}&collection=app.ethogram.number&rkey=${run}`)
  const list = (repo, extra = '') => new URL(`${S.SOCIAL_PDS}/xrpc/${LIST}?repo=${repo}&collection=app.ethogram.entry&limit=100${extra}`)
  const err = net({ mode: 'error', did: null, method: LIST })
  eq([err.handle(list(MIRA), 'fetch').status, err.handle(list(PREVIEW_DID), 'fetch').status, err.handle(rec(MIRA), 'fetch').status], [502, 502, 200], 'error:listRecords: every listRecords, never getRecord')
  const hold = net({ mode: 'hold', did: PREVIEW_DID, method: LIST })
  eq([hold.held(list(PREVIEW_DID), 'fetch'), hold.held(list(MIRA), 'fetch'), hold.held(rec(PREVIEW_DID), 'fetch')], [true, false, false], "hold:alex/listRecords: Alex's listRecords only")
  // Every page of a public repo's entries, as hooks/useRemoteEntries.js reads them.
  const pages = (n, repo) => {
    const out = []
    let cursor = ''
    for (let i = 0; i < 50; i++) {
      const r = n.handle(list(repo, cursor ? `&cursor=${cursor}` : ''), 'fetch')
      eq(r.status, 200, `page ${i}`)
      const body = JSON.parse(r.body)
      out.push(...body.records)
      ok(body.records.length <= 100, 'limit honoured')
      if (!body.cursor) return out
      cursor = body.cursor
    }
    throw new Error('no last page')
  }
  const plain = net(null)
  eq(pages(plain, PREVIEW_DID).length, base.records['app.ethogram.entry'].length, "Alex's every entry, signed out")
  eq(pages(plain, MIRA).length, social.repos[MIRA]['app.ethogram.entry'].length, "Mira's every entry")
  // shoot.mjs names a method in --pds, and a member's space record.
  const names = (...args) => {
    const r = spawnSync(process.execPath, [fileURLToPath(new URL('./preview/shoot.mjs', import.meta.url)), '--list', ...args], { encoding: 'utf8' })
    eq(r.status, 0, r.stderr)
    return r.stdout.trim().split('\n').map((l) => l.split('\t')[0])
  }
  eq(names('--logged-out', 'detail:Run', '--variant', 'metrics', '--pds', 'hold:alex/listRecords'), ['public-tracker-run-pds-hold-alex-listrecords'])
  eq(names('--social', 'detail:Mira/Run', '--pds', 'error:com.atproto.repo.listRecords'), ['mira-tracker-run-social-pds-error-listrecords'])
  eq(names('--spaces', 'space:Rowan/Crew km', 'space:Crew km/edit'), ['space-rowan-tracker-crew-km', 'space-tracker-crew-km-edit'])
  eq(names('settings:Run/metrics', '--variant', 'metrics'), ['tracker-run-edit-metrics-metrics'])
  eq(names('settings:Run/metrics'), ['tracker-run-edit-metrics'])
  // A tracker only a variant has is named, not left as its rkey.
  eq(names('detail:Ride', 'settings:Ride/metrics', '--variant', 'metrics'), ['tracker-ride-metrics', 'tracker-ride-edit-metrics-metrics'])
})

await check('--variant metrics (P8.2): Mira’s Run carries two, its target converted with measured; Rowan’s and Alex’s Crew km one each; nothing without it', () => {
  const mm = (variant) => {
    const b = buildFixture(PREVIEW_DID, now, { variant })
    const sf = S.buildSocialFixture(b, now)
    return Object.values(sf.repos[MIRA]).flat().find((r) => r.value?.name === 'Run' && !r.value?.source).value.metrics
  }
  eq(mm('artboard'), undefined, 'none without the variant')
  eq(mm('metrics').map((m) => [m.key, m.goal?.targetValue ?? null]), [['longest-run', 100], ['this-month', null]])
  eq(mm('metrics,measured').map((m) => [m.key, m.goal?.targetValue ?? null]), [['longest-run', 10000000], ['this-month', null]], 'metres at scale 3')
  const crew = (variant) => {
    const sf = buildSpaceFixture(PREVIEW_DID, now, { variant })
    const group = Object.values(sf.repos).find((byRepo) => Object.keys(byRepo).length > 1)
    return Object.fromEntries(Object.entries(group).map(([d, cols]) => [d.split(':').pop(), (cols['app.ethogram.number'] || [])[0]?.value.metrics?.map((m) => m.key) || null]))
  }
  eq(crew('metrics'), { preview7harness7fixturez: ['longest-run'], preview7member7rowan: ['this-month'], preview7member7imani: null })
  eq(crew('measured'), { preview7harness7fixturez: null, preview7member7rowan: null, preview7member7imani: null })
})

await check('names (R9): addresses under one rkey in different collections get different files; two addresses one file is refused', () => {
  const R = trackerOf('mira', 'Run').uri.split('/').pop()
  const list = (...args) => spawnSync(process.execPath, [fileURLToPath(new URL('./preview/shoot.mjs', import.meta.url)), '--list', ...args], { encoding: 'utf8' })
  const r = list('--logged-out', ...['number', 'challenge', 'entry'].map((c) => `/profile/nobody.bsky.social/app.ethogram.${c}/${R}`))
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
  eq(get(`${S.SOCIAL_PDS}/xrpc/com.atproto.repo.getRecord?repo=${MIRA}&collection=app.ethogram.number&rkey=${run.uri.split('/').pop()}`).value.name, 'Run', 'her Run')
  eq(get(`https://public.api.bsky.app/xrpc/app.bsky.actor.getProfiles?actors=${MIRA}`).profiles[0].followersCount, 0, 'no graph to count')
  const likes = get(`${S.SOCIAL_PDS}/xrpc/com.atproto.repo.listRecords?repo=${PREVIEW_DID}&collection=app.ethogram.like`).records
  eq(likes.length, 0, "Alex's live repo, without --social's like")
})

await check('flags: file suffixes, the Stripe answers, unique blob refs, the write log', () => {
  eq(F.flagSuffix({}), '')
  eq(F.flagSuffix({ social: true, stripe: 'supporter', offline: true }), '-social-stripe-supporter-offline')
  const status = (mode) => JSON.parse(F.bffExtra('/api/stripe/status', { http: 'GET', stripe: mode, state: { blobs: 0 } }).body)
  eq([status('off').stripeConfigured, status('configured').supporter, status('supporter').supporter.active], [false, null, true])
  eq([status('appstore').supporter.sources, status('appstore').appStoreConfigured, status('supporter').supporter.sources], [['apple'], true, ['stripe']], '--stripe appstore: an App Store supporter')
  eq(['off', 'supporter', 'appstore-ending', 'patreon'].map((m) => status(m).billing.map((b) => [b.provider, b.renews])), [[], [['stripe', true]], [['apple', false]], [['patreon', null]]], '--stripe: what goes on billing them')
  eq(F.bffExtra('/api/stripe/status', { http: 'GET', stripe: null, state: { blobs: 0 } }), null, 'without --stripe: the old answer')
  eq(F.bffExtra('/api/stripe/create-checkout-session', { http: 'POST', postData: 'plan=yearly', state: { blobs: 0 } }).status, 204)
  const st = { blobs: 0 }
  const blob = () => JSON.parse(F.bffExtra('/oauth/upload-blob', { http: 'POST', postData: JSON.stringify({ blob: 'AAAA', encoding: 'image/jpeg' }), state: st }).body).data.blob
  ok(blob().ref.$link !== blob().ref.$link, 'two uploads, two CIDs')
  ok(/^com\.atproto\.repo\.putRecord app\.ethogram\.like\/abc /.test(F.describeWrite('/oauth/proxy', { http: 'POST', xrpc: 'com.atproto.repo.putRecord', postData: JSON.stringify({ collection: 'app.ethogram.like', rkey: 'abc', record: {} }) })), 'write line')
  eq(F.describeWrite('/oauth/proxy', { http: 'GET', xrpc: 'com.atproto.repo.listRecords', postData: '' }), null, 'reads are not writes')
  // Your own PDS holds your repo and no one else's.
  const me = { did: PREVIEW_DID, handle: 'alexrivera.bsky.social' }
  const asked = (repo, method = 'listRecords') => F.foreignRepo(`com.atproto.repo.${method}`, { repo, collection: 'app.ethogram.number' }, me)
  eq([asked(PREVIEW_DID), asked('AlexRivera.bsky.social'), asked(undefined), asked(MIRA, 'putRecord')], [null, null, null, null], 'yours, by DID or handle')
  eq(['getRecord', 'listRecords', 'describeRepo'].map((m) => asked(MIRA, m)?.code), ['InvalidRequest', 'InvalidRequest', 'InvalidRequest'], 'someone else’s is not in it')
  // A long copy still shows who sees it and where it came from, whole.
  const copy = { $type: 'app.ethogram.number', name: 'Run', notes: 'x'.repeat(2000), visibility: 'unlisted', source: { uri: 'at://did:plc:mira/app.ethogram.number/3abc', did: 'did:plc:mira' } }
  const line = F.describeWrite('/oauth/proxy', { http: 'POST', xrpc: 'com.atproto.repo.putRecord', postData: JSON.stringify({ collection: 'app.ethogram.number', rkey: 'r1', record: copy }) })
  ok(line.includes('[visibility=unlisted source={"uri":"at://did:plc:mira/app.ethogram.number/3abc","did":"did:plc:mira"}]'), 'privacy fields first, whole')
  ok(line.length < 900, 'the rest clipped')
})

await check('--fail-writes: 5xx keeps an op queued, 4xx drops it; a collection narrows it; reads and other collections pass', () => {
  const put = (collection, failWrites) => F.bffExtra('/oauth/proxy', { http: 'POST', xrpc: 'com.atproto.repo.putRecord', postData: JSON.stringify({ collection, rkey: 'x', record: {} }), failWrites, state: { blobs: 0 } })
  const five = F.parseFailWrites('5xx')
  const fourPost = F.parseFailWrites('4xx:app.bsky.feed.post')
  eq([put('app.ethogram.like', five).status, JSON.parse(put('app.ethogram.like', five).body).success], [503, false], '5xx')
  eq(put('app.bsky.feed.post', fourPost).status, 400, '4xx on the post')
  eq(put('app.ethogram.like', fourPost), null, 'another collection passes')
  eq(F.bffExtra('/oauth/proxy', { http: 'GET', xrpc: 'com.atproto.repo.listRecords', postData: '', failWrites: five, state: { blobs: 0 } }), null, 'reads pass')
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
  const config = list('app.ethogram.checkins', '&limit=1').find((r) => r.uri.endsWith('/self')) || null
  const records = checkinIds(config).flatMap((id) => pageFor(id, list('app.ethogram.checkin', `&limit=40&cursor=${occurrenceCursor(id, lead.value.date)}`)))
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
  const occ = (sf, key, date) => (sf.repos[did(key)]['app.ethogram.checkin'] || []).find((r) => r.uri.endsWith(`/evening-${date}-1`))?.value || null
  const mira = occ(social, 'mira', '2026-10-18')
  eq([mira.startedAt.slice(11, 16), mira.finishedAt.slice(11, 16), mira.answered.length, mira.skipped.length, mira.entries.length], [new Date('2026-10-18T20:05').toISOString().slice(11, 16), new Date('2026-10-18T20:12').toISOString().slice(11, 16), 4, 1, 1], 'Mira tonight: four answered, Garden log skipped, the session listed')
  const asked = social.repos[MIRA]['app.ethogram.checkins'][0].value.checkins[0].trackers
  ok(!asked.includes(trackerOf('mira', 'Mood').uri), 'Mood (unlisted) is not in her check-in')
  ok(!JSON.stringify(social.repos[MIRA]['app.ethogram.checkin']).includes(trackerOf('mira', 'Mood').uri), 'nor in any occurrence')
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

// ------------------------------------------- units (P8.1): measured, --units

const measuredBase = buildFixture(PREVIEW_DID, now, { variant: 'measured' })
const trackerNamed = (f, name) => f.snapshot.trackers.find((t) => t.value.name === name)
const challengeNamed = (f, name) => f.snapshot.challenges.find((c) => c.value.name === name)

await check("the measured variant's table is units.js's: distance in metres at scale 3, mass in grams at scale 1, a km 1000 m, a kg 1000 g", () => {
  eq(MEASURED.dimensions, { distance: { base: 'm', scale: 3 }, mass: { base: 'g', scale: 1 } }, 'the table')
  for (const [dim, d] of Object.entries(MEASURED.dimensions)) eq([d.base, d.scale], [U.DIMENSIONS[dim].base, U.DIMENSIONS[dim].scale], dim)
  for (const [id, u] of Object.entries(MEASURED.units)) {
    eq([u.factor, U.isUnitOf(id, u.dimension), U.UNITS[id].system], [U.UNITS[id].toBase(1), true, 'metric'], id)
    eq(U.recogniseUnit(id), { dimension: u.dimension, unit: id }, `${id} is what the app offers to measure`)
  }
  eq(MEASURED.units, { km: { dimension: 'distance', factor: 1000 }, kg: { dimension: 'mass', factor: 1000 } }, 'the units')
})

await check("measured (P8.1): Run in metres (6.1 km is 6100000, 20 km 20000000, the picks 5000000 and 10000000), Weight in grams, Strength's weight and volume mass; labels and notes as written", () => {
  const run = trackerNamed(measuredBase, 'Run')
  const { createdAt, updatedAt, $type, ...fields } = run.value // eslint-disable-line no-unused-vars
  eq(fields, {
    name: 'Run',
    description: 'Road and trail. Distance only.',
    prompt: 'How far did you run?',
    inputMethod: 'value',
    dimension: 'distance',
    unit: 'm',
    scale: 3,
    color: 'brick',
    icon: '🏃',
    presets: [
      { id: 'easy', label: '5 km', value: 5000000, op: 'set' },
      { id: 'long', label: '10 km', value: 10000000, op: 'set' },
    ],
    goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 20000000, period: 'week', scope: 'current', cadence: { frequency: 'weekly' } },
    visibility: 'public',
  }, "Run's record")
  eq({ ...U.measureFields('distance', null, 'metric') }, { dimension: fields.dimension, unit: fields.unit, scale: fields.scale }, 'what a metric owner saving it writes')
  const runs = measuredBase.snapshot.entriesByTracker[run.uri]
  const plain = base.snapshot.entriesByTracker[trackerNamed(base, 'Run').uri]
  eq(runs.find((e) => e.value.date === '2026-10-17').value.value, 6100000, "Saturday's 6.1 km")
  eq(runs.map((e) => e.value.value), plain.map((e) => e.value.value * 100000), 'every run, the default × 100000')
  eq(runs.find((e) => e.value.date === '2026-10-15').value.note, 'Hill repeats. Legs gone.', 'the note as written')
  const rec = measuredBase.records['app.ethogram.number'].find((r) => r.uri === run.uri)
  ok(rec.value === run.value, 'the fake PDS and the cold paint share the record')

  const weight = trackerNamed(measuredBase, 'Weight')
  eq([weight.value.dimension, weight.value.unit, weight.value.scale, 'unitOverride' in weight.value], ['mass', 'g', 1, false], 'Weight')
  eq(measuredBase.snapshot.entriesByTracker[weight.uri].find((e) => e.value.date === '2026-10-18').value.value, 714000, "today's 71.4 kg")

  const strength = trackerNamed(measuredBase, 'Strength')
  eq(strength.value.fields.find((f) => f.key === 'weight'), { key: 'weight', label: 'Weight', type: 'number', dimension: 'mass', unit: 'g', scale: 1 }, 'the weight column')
  eq(strength.value.fields.filter((f) => f.key !== 'weight'), trackerNamed(base, 'Strength').value.fields.filter((f) => f.key !== 'weight'), 'the other columns')
  eq(strength.value.rollups, [{ key: 'volume', label: 'Volume', expr: 'sets * reps * weight', dimension: 'mass', unit: 'g' }], 'the volume rollup: mass, no scale of its own')
  const squat = measuredBase.snapshot.entriesByTracker[strength.uri].find((e) => e.value.date === '2026-10-15' && e.value.fields[0].text === 'Squat')
  eq(squat.value.fields, [{ key: 'exercise', text: 'Squat' }, { key: 'sets', value: 5 }, { key: 'reps', value: 5 }, { key: 'weight', value: 800000 }], "Thursday's 80 kg squat")
})

await check("measured: Autumn kilometres' template measures distance (no pin), its words as written; every other tracker, entry and record the default's; XP 2870", () => {
  const autumnM = challengeNamed(measuredBase, 'Autumn kilometres')
  eq(autumnM.value.template, { inputMethod: 'value', dimension: 'distance', unit: 'm', scale: 3 }, 'the template')
  eq([autumnM.value.description, autumnM.value.goal], ['Most km in October.', challengeNamed(base, 'Autumn kilometres').value.goal], 'the words, and a goal with no figure')
  eq(JSON.stringify(challengeNamed(measuredBase, 'Read every day')), JSON.stringify(challengeNamed(base, 'Read every day')), 'Read every day')
  const turned = new Set(['Run', 'Weight', 'Strength'])
  const others = (f) => f.snapshot.trackers.filter((t) => !turned.has(t.value.name))
  eq(JSON.stringify(others(measuredBase)), JSON.stringify(others(base)), 'every other tracker')
  const turnedUris = new Set(measuredBase.snapshot.trackers.filter((t) => turned.has(t.value.name)).map((t) => t.uri))
  const otherEntries = (f) => f.records[ENTRY].filter((e) => !turnedUris.has(e.value.tracker))
  eq(JSON.stringify(otherEntries(measuredBase)), JSON.stringify(otherEntries(base)), 'their entries')
  for (const nsid of Object.keys(base.records)) {
    if (['app.ethogram.number', 'app.ethogram.dataset', 'app.ethogram.challenge', ENTRY].includes(nsid)) continue
    eq(JSON.stringify(measuredBase.records[nsid]), JSON.stringify(base.records[nsid]), nsid)
  }
  eq(deriveLeveling(measuredBase.snapshot).xp, 2870, 'XP')
  // Tonight's answers and the variants' trackers convert too; the take-aways still take away.
  const done = buildFixture(PREVIEW_DID, now, { variant: 'measured,evening:done' })
  eq(done.snapshot.entriesByTracker[trackerNamed(done, 'Run').uri].find((e) => e.value.date === '2026-10-18').value.value, 5900000, "tonight's 5.9 km")
  eq([buildFixture(PREVIEW_DID, now, { variant: 'measured,first-run' }).snapshot.trackers.length, buildFixture(PREVIEW_DID, now, { variant: 'measured,no-trackers' }).snapshot.trackers.length], [0, 0], 'first-run, no-trackers')
})

await check('measured with the social fixture: everyone’s km in metres, the Autumn board’s ranks unchanged, its totals × 100000 (Jonas 58300000), and the km challenges measured', async () => {
  const sm = S.buildSocialFixture(measuredBase, now)
  const avm = A.buildAppView(sm, { warn: (m) => warnings.push(m) })
  const autumnM = challengeNamed(measuredBase, 'Autumn kilometres')
  const board = (view, uri) => view.views.trackerapp_challenge_leaderboard.filter((r) => r.challenge_uri === uri).sort((a, b) => b.total - a.total).map((r) => [r.participant_handle.split('.')[0], r.total])
  eq(board(avm, autumnM.uri), board(av, autumn.uri).map(([h, t]) => [h, t * 100000]), 'the board')
  eq(board(avm, autumnM.uri)[0], ['jonasberg', 58300000], 'Jonas')
  // Read the way the app reads it: through the template's measure, metres.
  const qm = new PostgrestClient('http://preview.test/__appview/rest/v1', {
    schema: 'trackerapp',
    fetch: async (url, init = {}) => {
      const headers = {}
      new Headers(init.headers || {}).forEach((v, k) => (headers[k] = v))
      const res = avm.handle({ method: init.method || 'GET', url: new URL(url), headers })
      return new Response(res.status === 204 ? null : res.body, { status: res.status, headers: { 'content-type': res.contentType, ...res.headers } })
    },
  })
  const ranked = await publicBoard(autumnM, (t) => qm.from(t))
  const plainRanked = await publicBoard(autumn)
  eq(ranked.map((r) => [r.rank, r.did, r.current]), plainRanked.map((r) => [r.rank, r.did, Math.round(r.current * 1000)]), 'ranked in metres')
  // The people's runs, Rowan's Cycling, Night walks, the crowd's copies: all measured; nothing else is.
  const numbers = Object.entries(sm.repos).filter(([d]) => d !== PREVIEW_DID).flatMap(([, cols]) => cols['app.ethogram.number'] || [])
  const km = Object.entries(social.repos).filter(([d]) => d !== PREVIEW_DID).flatMap(([, cols]) => cols['app.ethogram.number'] || []).filter((r) => r.value.unit === 'km')
  ok(km.length > 200, `the default's km trackers (${km.length})`)
  eq(numbers.filter((r) => r.value.dimension).length, km.length, 'every km tracker measured')
  ok(numbers.filter((r) => r.value.dimension).every((r) => r.value.dimension === 'distance' && r.value.unit === 'm' && r.value.scale === 3 && !('unitOverride' in r.value)), 'in metres, no pin')
  eq(numbers.filter((r) => r.value.unit === 'km').length, 0, 'no km left')
  const miraRun = trackerOf('mira', 'Run')
  const miraRunM = sm.repos[MIRA]['app.ethogram.number'].find((r) => r.uri === miraRun.uri)
  eq(miraRunM.value.goal.targetValue, miraRun.value.goal.targetValue * 100000, "Mira's weekly 25 km")
  const lead = sm.repos[MIRA][ENTRY].find((e) => e.value.tracker === miraRun.uri && e.value.date === '2026-10-18')
  eq([lead.value.value, lead.value.note], [8400000, 'Canal loop, finally dry.'], "her lead's 8.4 km, the note as written")
  const mine = (name) => sm.challenges.find((c) => c.value.name === name).value
  eq([mine('100 km in November').template, mine('100 km in November').goal.targetValue, mine('100 km in November').description], [{ inputMethod: 'value', dimension: 'distance', unit: 'm', scale: 3, color: 'brick' }, 100000000, 'Reach 100 km between 1 and 30 November.'], 'November')
  eq(mine('Sunday long runs').template.dimension, 'distance', 'Sundays')
  eq(mine('8 glasses, 30 days'), social.challenges.find((c) => c.value.name === '8 glasses, 30 days').value, '8 glasses stays free text')
  // The other boards are as they were.
  const read = challengeNamed(measuredBase, 'Read every day')
  eq(board(avm, read.uri), board(av, read.uri), 'Read every day')
  eq(deriveLeveling(sm.snapshot).xp, deriveLeveling(social.snapshot).xp, "Alex's local XP")
  eq(avm.views.trackerapp_levels.find((r) => r.did === PREVIEW_DID).xp, 2870, "Alex's AppView XP")
})

await check("the fake board leaves out another dimension, as sql/025 does: a free-text run on a measured challenge, a measured one on a free-text challenge; an unindexed tracker passes a free-text one only", () => {
  const sm = S.buildSocialFixture(measuredBase, now)
  const avm = A.buildAppView(sm, { warn: () => {} })
  const autumnM = challengeNamed(measuredBase, 'Autumn kilometres')
  const jonasRun = trackerOf('jonas', 'Run').uri
  const handles = (views, uri) => views.trackerapp_challenge_leaderboard.filter((r) => r.challenge_uri === uri).map((r) => r.participant_handle.split('.')[0]).sort()
  const everyone = ['alexrivera', 'anaruiz', 'jonasberg', 'miraokafor', 'samlee', 'tomaskral']
  eq([handles(av.views, autumn.uri), handles(avm.views, autumnM.uri)], [everyone, everyone], 'every runner on both boards')
  eq(avm.tables.get('trackerapp_challenge_records').find((c) => c.uri === autumnM.uri).dimension, 'distance', "the consumer's challenge row")
  eq(avm.tables.get('trackerapp_tracker_records').find((t) => t.uri === jonasRun).dimension, 'distance', "the consumer's tracker row")
  const withRow = (tables, fn) => {
    const copy = new Map([...tables].map(([k, rows]) => [k, rows.map((r) => ({ ...r }))]))
    fn(copy.get('trackerapp_tracker_records'))
    return A.computeViews(copy, sm)
  }
  const without = everyone.filter((h) => h !== 'jonasberg')
  eq(handles(withRow(avm.tables, (rows) => (rows.find((t) => t.uri === jonasRun).dimension = null)), autumnM.uri), without, 'a free-text run on the measured board')
  eq(handles(withRow(av.tables, (rows) => (rows.find((t) => t.uri === jonasRun).dimension = 'distance')), autumn.uri), without, 'a measured run on the free-text board')
  eq(handles(withRow(avm.tables, (rows) => rows.find((t) => t.uri === jonasRun).dimension = 'mass'), autumnM.uri), without, 'a weight on the distance board')
  const unindexed = (rows) => rows.splice(rows.findIndex((t) => t.uri === jonasRun), 1)
  eq([handles(withRow(av.tables, unindexed), autumn.uri), handles(withRow(avm.tables, unindexed), autumnM.uri)], [everyone, without], 'unindexed: passes free text, waits on measured')
})

await check("measured spaces: every member's Crew km and the league in metres (4000 is 400000000, 121 is 12100000); without the variant the space fixture is what it was", () => {
  const plain = buildSpaceFixture(PREVIEW_DID, now)
  eq(JSON.stringify(buildSpaceFixture(PREVIEW_DID, now, {})), JSON.stringify(plain), 'no variant, no change')
  const sm = buildSpaceFixture(PREVIEW_DID, now, { variant: 'measured' })
  const group = (sf) => Object.values(sf.repos[sf.groupUri])
  const crews = group(sm).flatMap((cols) => cols['app.ethogram.number'] || [])
  eq(crews.map((r) => [r.value.name, r.value.dimension, r.value.unit, r.value.scale, r.value.goal.targetValue]), Array(3).fill(['Crew km', 'distance', 'm', 3, 400000000]), 'the three Crew km')
  eq(group(sm).flatMap((cols) => cols[ENTRY] || []).map((r) => r.value.value), group(plain).flatMap((cols) => cols[ENTRY] || []).map((r) => r.value.value * 100000), 'every entry')
  ok(group(sm).flatMap((cols) => cols[ENTRY] || []).some((r) => r.value.value === 12100000), '121 is 12100000')
  const league = group(sm).flatMap((cols) => cols['app.ethogram.challenge'] || [])[0].value
  eq([league.template, league.goal.targetValue, league.name], [{ inputMethod: 'value', dimension: 'distance', unit: 'm', scale: 3, color: 'moss' }, 400000000, 'Crew 400 km'], 'the league')
  eq(JSON.stringify(sm.repos[sm.personalUri]), JSON.stringify(plain.repos[plain.personalUri]), 'Resting pulse (bpm) stays free text')
})

await check('--units: the account’s choice on preferences (and the cold paint), nothing by default; parseUnits; the file name ends -units-<s>', () => {
  const imperial = buildFixture(PREVIEW_DID, now, { units: 'imperial' })
  eq([imperial.snapshot.preferences.value.units, imperial.records['app.ethogram.preferences'][0].value.units], ['imperial', 'imperial'], 'imperial')
  eq(buildFixture(PREVIEW_DID, now, { units: 'metric' }).snapshot.preferences.value.units, 'metric', 'metric')
  ok(!('units' in base.snapshot.preferences.value) && !('units' in buildFixture(PREVIEW_DID, now, { units: 'yards' }).snapshot.preferences.value), 'the default (and a word it does not know) writes no key')
  const { units, ...rest } = imperial.snapshot.preferences.value // eslint-disable-line no-unused-vars
  eq(JSON.stringify(rest), JSON.stringify(base.snapshot.preferences.value), 'nothing else moves')
  eq(JSON.stringify(imperial.records[ENTRY]), JSON.stringify(base.records[ENTRY]), 'the entries are the default ones')
  eq([F.parseUnits('metric'), F.parseUnits('imperial'), F.parseUnits('device:imperial')], [{ system: 'metric', device: false }, { system: 'imperial', device: false }, { system: 'imperial', device: true }])
  eq(F.UNITS_MODES, ['metric', 'imperial', 'device:metric', 'device:imperial'])
  for (const bad of ['', 'yards', 'Imperial', 'device:', 'device:yards', 'us']) {
    let threw = false
    try {
      F.parseUnits(bad)
    } catch (e) {
      threw = /want metric \| imperial \| device:metric \| device:imperial/.test(e.message)
    }
    ok(threw, `${JSON.stringify(bad)} is refused`)
  }
  eq([F.flagSuffix({ units: { system: 'imperial' } }), F.flagSuffix({ units: F.parseUnits('device:imperial') }), F.flagSuffix({ units: F.parseUnits('metric') })], ['-units-imperial', '-units-device-imperial', '-units-metric'])
  eq(F.flagSuffix({ social: true, offline: true, share: { name: 'Run', trigger: 'cadence' }, units: { system: 'imperial' } }), '-social-offline-share-run-units-imperial', 'last, so every other suffix reads as it did')
  eq(F.flagSuffix({ units: { system: 'metric' }, timeFormat: '24h' }), '-units-metric-24h', '--time-format after it')
  const readme = readFileSync(fileURLToPath(new URL('./preview/README.md', import.meta.url)), 'utf8')
  const shoot = readFileSync(fileURLToPath(new URL('./preview/shoot.mjs', import.meta.url)), 'utf8')
  ok(readme.includes('## `--units') && readme.includes('| `measured` |'), 'the README has --units and the measured row')
  ok(shoot.includes('--units <s>') && /measured \(Run, Weight/.test(shoot), '--help has --units and measured')
})

// ------------------------------------------ private fields (P8.3): private-fields

const PF = 'metrics,private-fields'
const PART = 'app.ethogram.entryPart'
const DATASET = 'app.ethogram.dataset'
// Every public record a run serves: each repo the PDS and the AppView read
// (Alex's own, the base fixture's, among them), as { did, collection, row }.
const publicRows = (sf) => Object.entries(sf.repos).flatMap(([d, cols]) => Object.entries(cols).flatMap(([collection, rows]) => rows.map((row) => ({ did: d, collection, row }))))
// The private columns' keys of every public form, by its URI.
const privateKeysByTracker = (rows) => new Map(rows.filter((x) => x.collection === DATASET && FP.hasPrivateColumns({ substrate: 'dataset', value: x.row.value })).map((x) => [x.row.uri, new Set(FP.privateFieldKeys({ substrate: 'dataset', value: x.row.value }))]))
const pfBase = buildFixture(PREVIEW_DID, now, { variant: PF })
const pfSocial = S.buildSocialFixture(pfBase, now)
const pfSpaces = buildSpaceFixture(PREVIEW_DID, now, { variant: PF })
const pfRide = pfBase.snapshot.trackers.find((t) => t.value.name === 'Ride')
const pfRideEntries = pfBase.records[ENTRY].filter((e) => e.value.tracker === pfRide.uri)

await check('private-fields (P8.3): a variant that brings metrics, refused with no-trackers and all-archived; --spaces off and the need for --spaces', () => {
  ok(FIXTURE_VARIANTS.includes('private-fields'), 'listed')
  eq([...variantFlags('private-fields')].sort(), ['metrics', 'private-fields'], 'brings metrics')
  eq([...variantFlags('metrics,private-fields')].sort(), ['metrics', 'private-fields'], 'and composes with it')
  eq(JSON.stringify(buildFixture(PREVIEW_DID, now, { variant: 'private-fields' }).records), JSON.stringify(pfBase.records), 'private-fields alone is metrics,private-fields')
  for (const bad of ['no-trackers,private-fields', 'all-archived,private-fields']) {
    let threw = ''
    try {
      buildFixture(PREVIEW_DID, now, { variant: bad })
    } catch (e) {
      threw = e.message
    }
    ok(/doesn't go with .*private-fields/.test(threw), `${bad} is refused (${threw})`)
  }
  ok(buildFixture(PREVIEW_DID, now, { variant: 'private-fields,measured,evening:done,journal' }).snapshot.entryParts.length > 0, 'and combines with the rest')
  // --spaces [off]: the word is the flag's only when it is on or off.
  eq([F.parseSpaces(['--spaces', 'off'], 0), F.parseSpaces(['--spaces', 'on'], 0), F.parseSpaces(['--spaces', '/friends'], 0), F.parseSpaces(['--spaces'], 0)], [{ mode: 'off', next: 1 }, { mode: 'on', next: 1 }, { mode: 'on', next: 0 }, { mode: 'on', next: 0 }])
  eq(F.parseSpaces(['--spaces', 'early'], 0), { mode: 'early', next: 1 }, 'a sign-in from before D-50')
  const problem = (o) => F.privateFieldsProblem({ variantFlags, ...o })
  ok(/needs --spaces .* or --spaces off/.test(problem({ variant: 'private-fields' }) || ''), 'private-fields alone is refused')
  eq([problem({ variant: 'private-fields', spaces: true }), problem({ variant: 'private-fields', spacesOff: true }), problem({ variant: 'metrics' }), problem({ variant: null }), problem({ variant: 'nonsense' })], [null, null, null, null, null], 'served, off, or not the variant (an unknown one is buildFixture’s to refuse)')
  const shoot = (...args) => spawnSync(process.execPath, [fileURLToPath(new URL('./preview/shoot.mjs', import.meta.url)), ...args], { encoding: 'utf8' })
  const refused = shoot('--variant', 'private-fields', 'detail:Ride')
  ok(refused.status === 1 && refused.stderr.includes('--variant private-fields needs --spaces'), `refused: ${refused.stderr.trim()}`)
  const on = shoot('--list', '--spaces', '--variant', PF, 'detail:Ride', 'settings:Ride/input', 'log:Ride', 'checkin:evening', 'challenge:Easy rides', 'detail:Strength')
  eq(on.status, 0, on.stderr)
  eq(on.stdout.trim().split('\n').map((l) => l.split('\t')[0]), ['tracker-ride-metrics-private-fields-with-spaces', 'tracker-ride-edit-input-metrics-private-fields-with-spaces', 'tracker-ride-log-metrics-private-fields-with-spaces', 'check-in-evening-metrics-private-fields-with-spaces', 'challenge-easy-rides-metrics-private-fields-with-spaces', 'tracker-strength-metrics-private-fields-with-spaces'])
  const off = shoot('--list', '--spaces', 'off', '--variant', 'private-fields', 'detail:Ride', '/friends', '--social')
  eq(off.status, 0, off.stderr)
  eq(off.stdout.trim().split('\n').map((l) => l.split('\t')[0]), ['tracker-ride-private-fields-spaces-off-social', 'friends-private-fields-spaces-off-social'], 'the file name says -spaces-off')
  const swim = shoot('--list', '--spaces', '--variant', PF, '--social', 'detail:Mira/Swim')
  ok(swim.status === 0 && swim.stdout.startsWith('mira-tracker-swim-metrics-private-fields-with-spaces-social\t'), `detail:Mira/Swim: ${swim.stdout}${swim.stderr}`)
  // --all --spaces [off] (P8.6): every row with the space fakes on, or said
  // off, the space's own rows keeping them on; --all alone as it was.
  const allRows = (...args) => {
    const r = shoot('--list', '--all', ...args)
    eq(r.status, 0, r.stderr)
    return r.stdout.trim().split('\n').map((l) => l.split('\t'))
  }
  const plainRows = allRows()
  for (const [word, suffix] of [[[], '-with-spaces'], [['off'], '-spaces-off']]) {
    const got = allRows('--spaces', ...word)
    eq(got.map(([, p, k]) => [p, k]), plainRows.map(([, p, k]) => [p, k]), `--all --spaces ${word.join('')}: the same rows, landing on the same screens`)
    ok(got.some(([n]) => n === `home${suffix}`) && got.some(([n]) => n === `tracker-run${suffix}`), `--all --spaces ${word.join('')}: named ${suffix}`)
  }
  ok(allRows('--spaces', 'off').some(([n]) => n === 'space-tracker-resting-pulse'), '--spaces off: the space’s own rows keep it on')
  ok(allRows('--spaces').some(([n]) => n === 'first-run') && allRows('--spaces', 'off').some(([n]) => n === 'first-run'), 'the first-run row as it is (a new account)')
  const readme = readFileSync(fileURLToPath(new URL('./preview/README.md', import.meta.url)), 'utf8')
  const help = shoot('--help').stdout
  ok(readme.includes('| `private-fields` |') && readme.includes('**`--spaces off`**') && readme.includes('--writes') && readme.includes('challenge:"Easy rides"') && readme.includes('detail:Mira/Swim'), 'the README has the variant, --spaces off, --writes and the shortcuts')
  ok(help.includes('--spaces [off|early]') && help.includes('--writes') && help.includes('private-fields (brings metrics'), '--help has them too')
})

await check("private-fields: Ride's Heart rate private and Calories off its profile, Strength's RPE off its profile on every row; the entries never carry a heart rate", () => {
  const cols = (t) => t.value.fields.map((f) => [f.key, f.visibility || 'public'])
  eq(cols(pfRide), [['distance', 'public'], ['moving', 'public'], ['hr', 'private'], ['calories', 'unlisted']])
  eq(pfRide.value.metrics.map((m) => [m.key, FP.metricVisibility(pfRide, m).visibility]), [['this-weeks-distance', 'public'], ['longest-ride', 'public'], ['speed', 'public'], ['pace', 'public'], ['average-heart-rate', 'private'], ['calories-this-week', 'unlisted']], "a metric on each, read as the core reads them")
  eq(FP.metricVisibilityWords(pfRide, pfRide.value.metrics[4]), 'Average heart rate uses Heart rate, which is private')
  const strength = pfBase.snapshot.trackers.find((t) => t.value.name === 'Strength')
  eq(cols(strength).at(-1), ['rpe', 'unlisted'])
  const lifts = pfBase.records[ENTRY].filter((e) => e.value.tracker === strength.uri)
  ok(lifts.length > 40 && lifts.every((e) => e.value.fields.at(-1).key === 'rpe' && Number.isInteger(e.value.fields.at(-1).value)), 'an RPE on every row')
  ok(pfRideEntries.length >= 10 && pfRideEntries.every((e) => !e.value.fields.some((f) => f.key === 'hr') && e.value.fields.some((f) => f.key === 'calories')), 'calories in every entry, a heart rate in none')
  eq(pfRideEntries.filter((e) => e.value.date === '2026-10-18').length, 0, 'nothing logged on Ride today: the evening check-in asks it')
  // The metrics variant's rows are the same rides, without the new columns.
  const mRide = buildFixture(PREVIEW_DID, now, { variant: 'metrics' })
  const mRows = mRide.records[ENTRY].filter((e) => e.value.tracker === pfRide.uri)
  eq(pfRideEntries.map((e) => [e.uri, e.value.fields.slice(0, 2)]), mRows.filter((e) => e.value.date !== '2026-10-18').map((e) => [e.uri, e.value.fields]), 'the same rides as metrics, today’s left out')
  ok(!mRide.snapshot.trackers.find((t) => t.value.name === 'Ride').value.fields.some((f) => f.visibility), 'metrics alone: no column visibility')
  // The evening check-in asks Ride last; evening:done answers it at 21:14.
  const evening = pfBase.snapshot.checkins.value.checkins.find((c) => c.id === 'evening')
  eq([evening.trackers.length, evening.trackers.at(-1)], [7, pfRide.uri], 'Ride, last')
  const done = buildFixture(PREVIEW_DID, now, { variant: `${PF},evening:done` })
  const tonight = done.records[ENTRY].filter((e) => e.value.tracker === pfRide.uri && e.value.date === '2026-10-18')
  const occ = done.snapshot.checkinRecords.find((o) => o.value.checkin === 'evening' && o.value.date === '2026-10-18')
  eq([tonight.length, tonight[0]?.value.createdAt.slice(11, 16), occ.value.answered.at(-1), occ.value.entries.at(-1)], [1, '20:14', pfRide.uri, tonight[0]?.uri], 'tonight’s answer, in the occurrence (21:14 BST)')
  ok(!tonight[0].value.fields.some((f) => f.key === 'hr'), 'and its heart rate is a part too')
  ok(buildSpaceFixture(PREVIEW_DID, now, { variant: `${PF},evening:done` }).repos[pfSpaces.personalUri][PREVIEW_DID][PART].some((r) => r.rkey === tonight[0].uri.split('/').pop()), 'its part')
})

await check('private-fields: Easy rides reads Heart rate, which is private, so Ride has stopped counting there; its template carries no visibility', () => {
  const easy = pfBase.snapshot.challenges.find((c) => c.value.name === 'Easy rides')
  ok(easy && easy.value.visibility === 'public' && easy.value.substrate === 'dataset', 'a public form challenge of Alex’s')
  eq([easy.value.goal.basis, easy.value.goal.key, easy.value.goal.aggregation, easy.value.goal.direction, easy.value.goal.targetValue], ['field', 'hr', 'mean', 'decrease', 140])
  ok(easy.value.template.fields.every((f) => !('visibility' in f)) && easy.value.template.fields.map((f) => f.key).join() === 'distance,moving,hr,calories', 'the template: Ride’s columns, no visibility')
  ok(pfBase.snapshot.participations.some((p) => p.value.challenge === easy.uri && p.value.tracker === pfRide.uri), 'Ride joined it')
  eq(FP.challengeCountProblem(pfRide, easy.value.goal), { code: 'private', key: 'hr', label: 'Heart rate' }, 'stopped')
  ok(!buildFixture(PREVIEW_DID, now, { variant: 'metrics' }).snapshot.challenges.some((c) => c.value.name === 'Easy rides'), 'only with the variant')
})

await check('private-fields: the parts live only in the personal space, one per Ride entry (its rkey, naming the entry and Ride); never in a group space or a public repo', () => {
  const where = []
  for (const [space, byRepo] of Object.entries(pfSpaces.repos)) for (const [repo, cols] of Object.entries(byRepo)) if (cols[PART]?.length) where.push([space, repo])
  eq(where, [[pfSpaces.personalUri, PREVIEW_DID]], 'only Alex’s repo in the personal space')
  const parts = pfSpaces.repos[pfSpaces.personalUri][PREVIEW_DID][PART]
  eq(parts.map((p) => p.rkey).sort(), pfRideEntries.map((e) => e.uri.split('/').pop()).sort(), 'one per Ride entry, by rkey')
  for (const p of parts) {
    const e = pfRideEntries.find((x) => x.uri.endsWith(`/${p.rkey}`))
    eq([p.value.$type, p.value.entry, p.value.tracker, p.value.fields.map((f) => f.key), p.value.createdAt], [PART, e.uri, pfRide.uri, ['hr'], e.value.createdAt], p.rkey)
    ok(Number.isInteger(p.value.fields[0].value) && p.value.fields[0].value >= 124 && p.value.fields[0].value <= 154, `${p.rkey}: a heart rate`)
    ok(FP.isPartRow({ rkey: p.rkey, space: pfSpaces.personalUri, uri: `${pfSpaces.personalUri}/${PREVIEW_DID}/${PART}/${p.rkey}`, value: p.value }, { did: PREVIEW_DID }), `${p.rkey}: a well-formed part (the core's isPartRow)`)
  }
  eq(rideUri(PREVIEW_DID, now), pfRide.uri, 'the shared helper names Ride as buildFixture does')
  ok(!(PART in pfBase.records) && !(PART in base.records), 'the public repo has no part collection')
  for (const [d, cols] of Object.entries(pfSocial.repos)) ok(!(PART in cols), `${d}: no parts in a public repo`)
  eq(buildSpaceFixture(PREVIEW_DID, now, { variant: 'metrics' }).repos[pfSpaces.personalUri][PREVIEW_DID][PART], undefined, 'none without the variant')
})

await check('private-fields: no public record (Alex’s PDS, Mira’s PDS, the fake AppView) holds a private column’s value, a part or a space URI', async () => {
  const rows = publicRows(pfSocial)
  const priv = privateKeysByTracker(rows)
  eq([...priv.keys()].map((u) => u.split('/')[2].split(':').pop()).sort(), ['preview7friend7mira', 'preview7harness7fixturez'], 'Ride and Swim')
  const leaks = rows.filter((x) => x.collection === ENTRY && priv.has(x.row.value?.tracker) && (x.row.value.fields || []).some((f) => priv.get(x.row.value.tracker).has(f.key)))
  eq(leaks.map((x) => x.row.uri), [], 'entries')
  const text = JSON.stringify(rows.map((x) => x.row))
  ok(!text.includes('space/did:') && !text.includes(PART), 'no space URI and no part anywhere public')
  // The fake AppView, indexed from those repos: its entry rows and records.
  const pav = A.buildAppView(pfSocial, { warn: () => {} })
  const avEntries = pav.tables.get('trackerapp_entry_records')
  const avLeaks = avEntries.filter((r) => priv.has(r.tracker_uri) && [...(r.fields || []), ...(r.record?.fields || [])].some((f) => priv.get(r.tracker_uri).has(f.key)))
  eq(avLeaks.map((r) => r.uri), [], 'the AppView’s entry rows')
  ok(!JSON.stringify([...pav.tables]).includes('space/did:') && !JSON.stringify([...pav.tables]).includes(PART), 'no space URI and no part in any table')
  // The AppView's tracker rows carry every column with its visibility.
  const swimRow = pav.tables.get('trackerapp_tracker_records').find((r) => r.name === 'Swim')
  eq(swimRow.fields.map((f) => [f.key, f.visibility || 'public']), [['distance', 'public'], ['time', 'public'], ['hr', 'private'], ['calories', 'unlisted']], 'Swim’s tracker row')
  // Mira's PDS as socialNet serves it, page by page.
  const pnet = makeSocialNet({ directory: pfSocial.directory, repos: pfSocial.repos, did: PREVIEW_DID })
  const swimUri = rows.find((x) => x.row.value?.name === 'Swim').row.uri
  let cursor = null
  const served = []
  do {
    const page = JSON.parse(pnet.handle(new URL(`${S.SOCIAL_PDS}/xrpc/com.atproto.repo.listRecords?repo=${MIRA}&collection=${ENTRY}&limit=100${cursor ? `&cursor=${cursor}` : ''}`), 'fetch').body)
    served.push(...page.records)
    cursor = page.cursor
  } while (cursor)
  const swims = served.filter((r) => r.value.tracker === swimUri)
  eq(swims.map((r) => [r.value.date, r.value.fields.map((f) => f.key).join()]), [['2026-10-18', 'distance,time,calories'], ['2026-10-15', 'distance,time,calories'], ['2026-10-13', 'distance,time,calories']], "Mira's swims off her PDS: public and off her profile, never a heart rate")
  // The app's own feed read (the AppView's entry rows) carries the same.
  fakesOverride = { av: pav, net: pnet }
  try {
    const items = await feed.loadUserFeed({ did: MIRA, viewerDid: PREVIEW_DID, limit: 50 })
    const list = Array.isArray(items) ? items : items?.items || []
    const swimItems = list.filter((it) => JSON.stringify(it).includes(swimUri))
    ok(swimItems.length > 0, `her swims are in her feed (${list.length} items)`)
    // A column's definition ({ key, label, type }) is public; a value
    // ({ key, value }) of a private column must be nowhere.
    const values = []
    const walk = (x) => {
      if (Array.isArray(x)) x.forEach(walk)
      else if (x && typeof x === 'object') {
        if (x.key === 'hr' && 'value' in x && !('label' in x)) values.push(x)
        Object.values(x).forEach(walk)
      }
    }
    walk(list)
    eq(values, [], 'her feed, as the app reads it, has no heart rate')
  } finally {
    fakesOverride = null
  }
  ok(!S.buildSocialFixture(base, now).repos[MIRA][DATASET], 'no Swim without the variant')
})

await check('private-fields: the snapshot holds the parts and Ride’s rows joined in the store’s own shape (fieldPrivacy#joinEntryParts); --spaces off holds none', () => {
  const sf = pfSpaces
  // What the store reads off the fake listRecords: { uri, cid, rkey, space, value }.
  const read = sf.repos[sf.personalUri][PREVIEW_DID][PART].map((r) => ({ uri: `${sf.personalUri}/${PREVIEW_DID}/${PART}/${r.rkey}`, cid: r.cid, rkey: r.rkey, space: sf.personalUri, value: r.value }))
  eq(JSON.stringify(pfBase.snapshot.entryParts), JSON.stringify(read), 'the parts, as the store reads them')
  eq(JSON.stringify(rideParts(PREVIEW_DID, now, PF)), JSON.stringify(read), 'rideParts is what the space serves')
  const off = buildFixture(PREVIEW_DID, now, { variant: PF, spaces: false })
  eq(off.snapshot.entryParts, [], '--spaces off: none')
  ok(off.snapshot.entriesByTracker[pfRide.uri].every((r) => !('part' in r) && !r.value.fields.some((f) => f.key === 'hr')), '--spaces off: the public entries alone')
  eq(JSON.stringify(off.records), JSON.stringify(pfBase.records), 'the records are the same either way')
  const joined = FP.joinEntryParts(off.snapshot.entriesByTracker, read, { did: PREVIEW_DID, trackers: off.snapshot.trackers })
  eq(JSON.stringify(pfBase.snapshot.entriesByTracker), JSON.stringify(joined), 'the snapshot’s rows are the core’s join, byte for byte')
  const rows = pfBase.snapshot.entriesByTracker[pfRide.uri]
  ok(rows.every((r) => r.part && r.value.fields.map((f) => f.key).join() === 'distance,moving,hr,calories'), 'every Ride row joined, in column order')
  for (const r of rows) eq(JSON.stringify(FP.publicValueOf(r)), JSON.stringify(pfRideEntries.find((e) => e.uri === r.uri).value), `${r.rkey}: its public value is the entry as stored`)
  ok(Object.entries(pfBase.snapshot.entriesByTracker).every(([u, l]) => u === pfRide.uri || l.every((r) => !('part' in r))), 'no other row has a part')
  // --social seeds its own snapshot: the same parts and rows.
  eq(JSON.stringify([pfSocial.snapshot.entryParts, pfSocial.snapshot.entriesByTracker]), JSON.stringify([pfBase.snapshot.entryParts, pfBase.snapshot.entriesByTracker]), 'the --social snapshot too')
})

await check('private-fields: a part’s write line names its space and collection (--verbose)', () => {
  const sp = pfSpaces.personalUri
  const line = F.describeWrite('/oauth/proxy', { http: 'POST', xrpc: 'com.atproto.space.putRecord', postData: JSON.stringify({ space: sp, repo: PREVIEW_DID, collection: PART, rkey: 'abc', record: { $type: PART, entry: `at://${PREVIEW_DID}/${ENTRY}/abc`, fields: [{ key: 'hr', value: 140 }] } }) })
  ok(line.startsWith(`com.atproto.space.putRecord ${sp} ${PART}/abc `), line)
  const del = F.describeWrite('/oauth/proxy', { http: 'POST', xrpc: 'com.atproto.space.deleteRecord', postData: JSON.stringify({ space: sp, repo: PREVIEW_DID, collection: PART, rkey: 'abc' }) })
  eq(del, `com.atproto.space.deleteRecord ${sp} ${PART}/abc`)
  // --writes keeps them whole, a public write apart from a private one.
  const long = { $type: ENTRY, note: 'x'.repeat(2000), fields: [{ key: 'calories', value: 410 }] }
  eq(F.writeRow('/oauth/proxy', { xrpc: 'com.atproto.repo.putRecord', postData: JSON.stringify({ repo: PREVIEW_DID, collection: ENTRY, rkey: 'r1', record: long }) }), { xrpc: 'com.atproto.repo.putRecord', public: true, collection: ENTRY, rkey: 'r1', record: long }, 'a public write, never clipped')
  eq(F.writeRow('/oauth/proxy', { xrpc: 'com.atproto.space.deleteRecord', postData: JSON.stringify({ space: sp, repo: PREVIEW_DID, collection: PART, rkey: 'abc' }) }), { xrpc: 'com.atproto.space.deleteRecord', public: false, space: sp, collection: PART, rkey: 'abc' }, 'a part’s delete, with its space')
  eq([F.writeRow('/oauth/proxy', { xrpc: 'com.atproto.repo.listRecords', postData: '' }), F.writeRow('/oauth/upload-blob', { xrpc: null, postData: '{}' })], [null, null], 'reads and uploads are not writes')
  // As a group (/groups/act), the method and its input come in the body.
  const asGroup = (method, input) => F.writeRow('/groups/act', { postData: JSON.stringify({ group: 'did:plc:crew', method, input }) })
  const rule = { collection: 'org.atgrp.rule', rkey: 'r1', record: { $type: 'org.atgrp.rule', title: 'Be kind', text: '', order: 0 } }
  eq(asGroup('com.atproto.space.putRecord', { space: sp, repo: 'did:plc:crew', ...rule }), { xrpc: 'com.atproto.space.putRecord', group: 'did:plc:crew', public: false, space: sp, ...rule }, 'a write made as a group, with whose it is')
  eq([asGroup('org.atgrp.listJoinRequests'), F.writeRow('/groups/rpc', { postData: JSON.stringify({ method: 'org.atgrp.requestJoin' }) })], [null, null], 'a group’s reads and what a person asks of its host are not')
})

// ------------------------------------------------------- areas (P8.4): areas

const FOLDER_PART = 'app.ethogram.folderPart'
const NUMBER = 'app.ethogram.number'
const plainSpaces = buildSpaceFixture(PREVIEW_DID, now)
const arSpaces = buildSpaceFixture(PREVIEW_DID, now, { variant: 'areas' })
const arOn = buildFixture(PREVIEW_DID, now, { variant: 'areas', spacesMode: 'on' })
const arOff = buildFixture(PREVIEW_DID, now, { variant: 'areas', spaces: false, spacesMode: 'off' })
const arBody = base.snapshot.folders.find((f) => f.value.name === 'Body')
const arWeight = base.snapshot.trackers.find((t) => t.value.name === 'Weight')
const arPulseRow = plainSpaces.repos[plainSpaces.personalUri][PREVIEW_DID][NUMBER].find((r) => r.value.name === 'Resting pulse')
const arPulse = `${plainSpaces.personalUri}/${PREVIEW_DID}/${NUMBER}/${arPulseRow.rkey}`
// Body's members with Resting pulse after Weight: the area's whole order.
const arOrder = (() => {
  const m = [...arBody.value.members]
  m.splice(m.indexOf(arWeight.uri) + 1, 0, arPulse)
  return m
})()
// What the store reads off the fake listRecords: { uri, cid, rkey, space, value }.
const arRead = (sf) => (sf.repos[sf.personalUri][PREVIEW_DID][FOLDER_PART] || []).map((r) => ({ uri: `${sf.personalUri}/${PREVIEW_DID}/${FOLDER_PART}/${r.rkey}`, cid: r.cid, rkey: r.rkey, space: sf.personalUri, value: r.value }))
const shootList = (...args) => spawnSync(process.execPath, [fileURLToPath(new URL('./preview/shoot.mjs', import.meta.url)), '--list', ...args], { encoding: 'utf8' })
const listNames = (...args) => {
  const r = shootList(...args)
  eq(r.status, 0, r.stderr)
  return r.stdout.trim().split('\n').map((l) => l.split('\t')[0])
}

await check('areas (P8.4): listed and never refused; without --spaces or --spaces off, or with no Body (first-run, no-trackers), it changes nothing', () => {
  ok(FIXTURE_VARIANTS.includes('areas'), 'listed')
  eq([...variantFlags('areas')], ['areas'], 'brings nothing')
  eq([...variantFlags('areas,private-fields')].sort(), ['areas', 'metrics', 'private-fields'], 'combines with private-fields')
  ok(!('folderParts' in base.snapshot), 'the default snapshot has no folderParts key')
  const h = (f) => JSON.stringify([f.records, f.snapshot, f.storage, f.device])
  // shoot.mjs passes spaces: true on a run without --spaces: the variant must not key on it.
  for (const opts of [{}, { spaces: true }, { spaces: true, spacesMode: undefined }]) eq(h(buildFixture(PREVIEW_DID, now, { variant: 'areas', ...opts })), h(base), `areas ${JSON.stringify(opts)} is the default`)
  for (const v of ['first-run', 'no-trackers']) {
    for (const spacesMode of ['on', 'off']) eq(h(buildFixture(PREVIEW_DID, now, { variant: `${v},areas`, spacesMode })), h(buildFixture(PREVIEW_DID, now, { variant: v, spacesMode })), `${v},areas with --spaces ${spacesMode}: no Body, no part`)
    eq(JSON.stringify(buildSpaceFixture(PREVIEW_DID, now, { variant: `${v},areas` })), JSON.stringify(buildSpaceFixture(PREVIEW_DID, now, { variant: v })), `${v},areas: the space fixture unchanged`)
    eq(areaParts(PREVIEW_DID, now, `${v},areas`), [], `${v}: areaParts is none`)
  }
  eq(areaParts(PREVIEW_DID, now, 'artboard'), [], 'none without the variant')
  eq(F.privateFieldsProblem({ variant: 'areas', variantFlags }), null, 'areas alone needs no --spaces')
  eq(listNames('--variant', 'areas', 'area:Body'), ['folder-body-areas'], 'a run without --spaces shoots it')
})

await check('areas with --spaces: exactly one part, in the personal space at Body’s rkey, naming Body’s public URI, its members Body’s with Resting pulse after Weight; nothing public changes', () => {
  const where = []
  for (const [space, byRepo] of Object.entries(arSpaces.repos)) for (const [repo, cols] of Object.entries(byRepo)) if (cols[FOLDER_PART]?.length) where.push([space, repo])
  eq(where, [[arSpaces.personalUri, PREVIEW_DID]], 'only Alex’s repo in the personal space')
  const parts = arSpaces.repos[arSpaces.personalUri][PREVIEW_DID][FOLDER_PART]
  eq(parts.length, 1, 'one part')
  const [p] = parts
  eq([p.rkey, p.value.$type, p.value.folder, p.value.members], [arBody.rkey, FOLDER_PART, arBody.uri, arOrder], 'Body’s rkey, Body’s URI, Body’s members and Resting pulse after Weight')
  ok(p.value.createdAt && p.value.updatedAt && Date.parse(p.value.createdAt) > Date.parse(arPulseRow.value.createdAt) && Date.parse(p.value.updatedAt) <= now.getTime(), 'dated after Resting pulse was made, before now')
  eq(pulseUri(PREVIEW_DID, now), arPulse, 'the shared helper names Resting pulse as buildSpaceFixture does')
  const [row] = arRead(arSpaces)
  ok(AR.isFolderPartRow(row, { did: PREVIEW_DID }), 'a well-formed part (the core’s isFolderPartRow)')
  eq(AR.folderPartOf([row], arBody), row, 'Body’s part (folderPartOf)')
  eq(AR.joinedOrder(arBody, row), arOrder, 'the join rule gives the part’s order')
  const pulseTracker = { uri: arPulse, rkey: arPulseRow.rkey, substrate: 'number', space: arSpaces.personalUri, value: arPulseRow.value }
  const whole = AR.areaMembers(arBody, row, { trackers: [...arOn.snapshot.trackers, pulseTracker], privateRead: true })
  eq([whole.members.map((m) => m.uri), whole.members.filter((m) => m.private).map((m) => m.uri), whole.missing, whole.unavailable, whole.hasPart], [arOrder, [arPulse], [], [], true], 'read whole: every member, Resting pulse private')
  const held = AR.areaMembers(arBody, row, { trackers: arOn.snapshot.trackers })
  eq([held.order, held.unavailable], [arOrder, [arPulse]], 'Resting pulse not loaded: unavailable, its slot kept')
  // The rest of the space fixture is what it was.
  const rest = JSON.parse(JSON.stringify(arSpaces))
  delete rest.repos[rest.personalUri][PREVIEW_DID][FOLDER_PART]
  eq(JSON.stringify(rest), JSON.stringify(plainSpaces), 'nothing else in the spaces changes')
  ok(!Object.values(arSpaces.repos[arSpaces.groupUri]).some((cols) => FOLDER_PART in cols), 'no part in the group space')
  // Nothing public changes: Alex's records, Mira's PDS, the AppView.
  for (const f of [arOn, arOff]) eq(JSON.stringify(f.records), JSON.stringify(base.records), 'the public records are the default’s')
  ok(!(FOLDER_PART in arOn.records) && !(FOLDER_PART in base.records), 'the public repo has no part collection')
  const arSocial = S.buildSocialFixture(arOn, now)
  eq(JSON.stringify(arSocial.repos), JSON.stringify(social.repos), 'the social repos are the default’s')
  const text = JSON.stringify(Object.values(arSocial.repos))
  ok(!text.includes(FOLDER_PART) && !text.includes(arPulse), 'no part and no Resting pulse in any public repo')
  ok(!JSON.stringify(arBody.value).includes('space/did:'), 'Body names no space URI')
  const arAv = A.buildAppView(arSocial, { warn: () => {} })
  ok(!JSON.stringify([...arAv.tables]).includes(FOLDER_PART) && !JSON.stringify([...arAv.tables]).includes(arPulse), 'no part and no Resting pulse in any AppView table')
  eq(plainSpaces.repos[plainSpaces.personalUri][PREVIEW_DID][FOLDER_PART], undefined, 'without the variant the personal space has none (its listRecords answers [])')
})

await check('areas: the snapshot holds the part in the store’s shape (what the space serves) with --spaces and with --spaces off; --spaces off serves no space', () => {
  const read = arRead(arSpaces)
  eq(JSON.stringify(arOn.snapshot.folderParts), JSON.stringify(read), '--spaces: the part, as the store reads it')
  eq(JSON.stringify(areaParts(PREVIEW_DID, now, 'areas')), JSON.stringify(read), 'areaParts is what the space serves')
  eq(JSON.stringify(arOff.snapshot.folderParts), JSON.stringify(read), '--spaces off: the part held from an earlier session')
  const keys = Object.keys(arOn.snapshot)
  eq(keys.indexOf('folderParts'), keys.indexOf('entryParts') + 1, 'after entryParts, as trackerStore.persist() writes it')
  for (const f of [arOn, arOff]) {
    const { folderParts: _p, ...snap } = f.snapshot
    eq(JSON.stringify(snap), JSON.stringify(base.snapshot), 'the rest of the snapshot is the default’s')
  }
  eq(JSON.stringify(S.buildSocialFixture(arOn, now).snapshot.folderParts), JSON.stringify(read), 'the --social snapshot too')
  // With private-fields: both kinds of part, each as it is alone.
  const both = buildFixture(PREVIEW_DID, now, { variant: 'areas,private-fields', spacesMode: 'on' })
  const bothSpaces = buildSpaceFixture(PREVIEW_DID, now, { variant: 'areas,private-fields' })
  eq(JSON.stringify(both.snapshot.folderParts), JSON.stringify(read), 'areas,private-fields: the same area part')
  eq(JSON.stringify(both.snapshot.entryParts), JSON.stringify(pfBase.snapshot.entryParts), 'and Ride’s entry parts')
  eq(JSON.stringify(bothSpaces.repos[bothSpaces.personalUri][PREVIEW_DID][FOLDER_PART]), JSON.stringify(arSpaces.repos[arSpaces.personalUri][PREVIEW_DID][FOLDER_PART]), 'served the same')
  ok(bothSpaces.repos[bothSpaces.personalUri][PREVIEW_DID][PART].length > 0, 'beside the entry parts')
  eq(listNames('--spaces', 'off', '--variant', 'areas', 'area:Body'), ['folder-body-areas-spaces-off'], '--spaces off: the file name says so')
  eq(listNames('--spaces', '--variant', 'areas,private-fields', 'area:Body', 'detail:Ride'), ['folder-body-areas-private-fields-with-spaces', 'tracker-ride-areas-private-fields-with-spaces'], 'combined')
})

await check('areas: a part’s write is a space write (--writes public:false); area:<Name> and folder:<Name>; the --all rows; README and --help', () => {
  const sp = arSpaces.personalUri
  const record = { $type: FOLDER_PART, folder: arBody.uri, members: arOrder, createdAt: now.toISOString() }
  eq(F.writeRow('/oauth/proxy', { xrpc: 'com.atproto.space.putRecord', postData: JSON.stringify({ space: sp, repo: PREVIEW_DID, collection: FOLDER_PART, rkey: arBody.rkey, record }) }), { xrpc: 'com.atproto.space.putRecord', public: false, space: sp, collection: FOLDER_PART, rkey: arBody.rkey, record }, 'a part’s put, with its space, whole')
  eq(F.writeRow('/oauth/proxy', { xrpc: 'com.atproto.space.deleteRecord', postData: JSON.stringify({ space: sp, repo: PREVIEW_DID, collection: FOLDER_PART, rkey: arBody.rkey }) }), { xrpc: 'com.atproto.space.deleteRecord', public: false, space: sp, collection: FOLDER_PART, rkey: arBody.rkey }, 'a part’s delete')
  ok(F.describeWrite('/oauth/proxy', { http: 'POST', xrpc: 'com.atproto.space.putRecord', postData: JSON.stringify({ space: sp, repo: PREVIEW_DID, collection: FOLDER_PART, rkey: arBody.rkey, record }) }).startsWith(`com.atproto.space.putRecord ${sp} ${FOLDER_PART}/${arBody.rkey} `), 'its --verbose line names the space')
  eq(listNames('area:Body', 'folder:Body', 'area:home'), ['folder-body', 'folder-body', 'folder-home'], 'area: and its folder: alias name the same address; the names keep folder')
  eq(listNames('--spaces', '--variant', 'areas', 'area:Body'), ['folder-body-areas-with-spaces'])
  const nope = shootList('area:Nope')
  ok(nope.status === 1 && nope.stderr.includes('No area named "Nope"') && nope.stderr.includes('Body, Home'), `an unknown area is refused, naming the areas: ${nope.stderr.trim()}`)
  const all = shootList('--all')
  eq(all.status, 0, all.stderr)
  const rows = new Map(all.stdout.trim().split('\n').map((l) => l.split('\t')).map(([n, path, key]) => [n, [path, key]]))
  const bodyPath = `/profile/${PREVIEW_DID}/app.ethogram.folder/${arBody.rkey}`
  const descriptorRkey = arSpaces.repos[arSpaces.groupUri][PREVIEW_DID]['app.ethogram.folder'][0].rkey
  eq(
    ['folder-body', 'folder-body-areas-with-spaces', 'mira-folder', 'space-folder-group-descriptor', 'sign-in-folder-body', 'folder-new'].map((n) => rows.get(n)),
    [
      [bodyPath, 'area'],
      [bodyPath, 'area'],
      [`/profile/${MIRA}/app.ethogram.folder/${arBody.rkey}`, 'profile'],
      [`/space/${PREVIEW_DID}/app.ethogram.group/${arSpaces.groupUri.split('/').pop()}/${PREVIEW_DID}/app.ethogram.folder/${descriptorRkey}`, 'not-found'],
      [bodyPath, 'sign-in'],
      ['/folder/new', 'trackers'],
    ],
    'the folder permalink is the area page; with the part; someone else’s is their profile; a group’s descriptor is never an area; signed out the sign-in; /folder/new still Trackers',
  )
  // D-53: a plain /trackers and its board are grouped by area, so --all also
  // shoots both by check-in, the grouping that now needs a word.
  eq(
    ['trackers', 'trackers-board', 'trackers-group-checkin', 'trackers-board-group-checkin'].map((n) => rows.get(n)),
    [
      ['/trackers', 'trackers'],
      ['/trackers/board', 'trackers-board'],
      ['/trackers?group=checkin', 'trackers'],
      ['/trackers/board?group=checkin', 'trackers-board'],
    ],
    '--all shoots the list and the board as they open (by area) and by check-in',
  )
  const readme = readFileSync(fileURLToPath(new URL('./preview/README.md', import.meta.url)), 'utf8')
  ok(readme.includes('`/trackers?group=checkin` and `/trackers/board?group=checkin` (by check-in)'), 'the README’s --all row names them')
  const flat = (t) => t.replace(/\s+/g, ' ')
  const help = flat(shootList('--help').stdout)
  ok(readme.includes('| `areas` |') && readme.includes('area:Body (folder:Body too): the area page') && readme.includes('node scripts/preview/shoot.mjs area:Body --spaces --variant areas --size both --theme both --out <dir>'), 'the README has the variant, the shortcut and the example')
  ok(/\| record permalinks \|[^\n]*\| [^\n]*`area`[^\n]*\|$/m.test(readme) && !readme.includes('`trackers` (at `/trackers?group=folder`)'), 'the README’s --all row expects area')
  ok(readme.includes('`app.ethogram.folderPart`') && readme.includes('Body\'s area part'), 'the README’s personal space names the part')
  ok(help.includes('area:<Name> (folder:<Name> too) an area’s page') && help.includes('areas (with --spaces Body’s private part lists Resting pulse; with --spaces off it is only in the snapshot)'), '--help has the shortcut and the variant')
})

// ------------------------------------------------- workouts (P8.5): workouts

const WK = [
  ['Running', 'run', 'brick'],
  ['Cycling', 'ride', 'mustard'],
  ['Pool swims', 'swim', 'slate'],
]
const WK_NAMES = new Set(WK.map(([n]) => n))
const wkBase = buildFixture(PREVIEW_DID, now, { variant: 'workouts' })
const wkNamed = (f, name) => f.snapshot.trackers.find((t) => t.value.name === name)
const wkUris = (f) => new Set(f.snapshot.trackers.filter((t) => WK_NAMES.has(t.value.name)).map((t) => t.uri))
const wkRows = (f, name) => f.records[ENTRY].filter((e) => e.value.tracker === wkNamed(f, name).uri)
const wkToday = dateKey(dayOf(now, 0))
const wkMonday = dateKey(dayOf(now, (now.getDay() + 6) % 7))
const wkVal = (e, key) => e.value.fields.find((fv) => fv.key === key)?.value ?? null
const eveningOf = (f) => f.snapshot.checkins.value.checkins.find((c) => c.id === 'evening')
const tonightOf = (f) => f.snapshot.checkinRecords.find((o) => o.value.checkin === 'evening' && o.value.date === wkToday) || null
const refusal = (variant) => {
  try {
    buildFixture(PREVIEW_DID, now, { variant })
  } catch (e) {
    return e.message
  }
  return ''
}

await check('only:<names>: the account keeps the trackers named and their entries, and what it refuses', () => {
  const v = (variant) => buildFixture(PREVIEW_DID, now, { variant })
  ok(FIXTURE_VARIANTS.includes('only:<names>'), 'listed')
  const one = v('library,only:Books')
  const books = one.snapshot.trackers
  eq(books.map((t) => t.value.name), ['Books'], 'one tracker')
  ok(books[0].value.connection, 'the library variant’s Books, its connection with it')
  const entries = one.records[ENTRY]
  ok(entries.length > 0 && entries.every((e) => e.value.tracker === books[0].uri), 'only its entries, in the repo')
  eq(Object.keys(one.snapshot.entriesByTracker), [books[0].uri], 'and in the snapshot')
  eq([one.snapshot.folders.length, one.snapshot.challenges.length, one.snapshot.participations.length, one.snapshot.checkinRecords.length, one.snapshot.dashboards.length], [0, 0, 0, 0, 0], 'nothing else that hangs off a tracker')
  eq(one.snapshot.checkins.value.checkins.map((c) => [c.id, c.trackers.length]), [['morning', 0], ['evening', 0], ['mood-sample', 0]], 'the check-ins are there and ask nothing')
  ok(one.records['buzz.bookhive.book'].length > 0 && one.snapshot.preferences.value.onboardedAt, 'the shelf and the singletons stay')
  // Several names, and a check-in keeps the ones it asked that are left.
  const two = v('connected,only:Posts+Water')
  eq(two.snapshot.trackers.map((t) => t.value.name).sort(), ['Posts', 'Water'])
  const water = two.snapshot.trackers.find((t) => t.value.name === 'Water')
  ok(two.snapshot.checkins.value.checkins.some((c) => c.trackers.length === 1 && c.trackers[0] === water.uri), 'Water is still asked')
  ok(v('library,only:Books,no-checkins').snapshot.checkins === null, 'and it goes with no-checkins')
  eq([...variantFlags('library,only:Books')].sort(), ['library', 'only:Books'], 'the flag is kept whole')
  // A name the account doesn't have, and the variants that leave none to keep.
  ok(/no tracker named "Books"/.test(refusal('only:Books')) && /Have: Water,/.test(refusal('only:Books')), 'Books needs the library variant, and the refusal lists the names')
  for (const bad of ['only:Water,first-run', 'no-trackers,only:Water', 'only:Water,evening:2']) ok(/doesn't go with/.test(refusal(bad)), `${bad} is refused (${refusal(bad)})`)
  // --all can't open its rows over it.
  const all = shootList('--all', '--variant', 'library,only:Books')
  ok(all.status !== 0 && /takes away what the route table opens/.test(all.stderr), '--all refuses it')
  eq(listNames('--variant', 'library,only:Books', '/'), ['home-library-only-books'], 'the shot’s name')
})

await check('workouts (P8.5): listed, brings nothing, refused with no-trackers and all-archived; everything but the three and the evening check-in is the default’s', () => {
  ok(FIXTURE_VARIANTS.includes('workouts'), 'listed')
  eq([...variantFlags('workouts')], ['workouts'], 'brings nothing')
  for (const bad of ['no-trackers,workouts', 'all-archived,workouts']) ok(/doesn't go with .*workouts/.test(refusal(bad)), `${bad} is refused (${refusal(bad)})`)
  eq(refusal('workouts,private-fields,evening:done,measured,areas'), '', 'and combines with the rest')
  // The records: the three trackers and their rows added, the check-ins singleton changed, nothing else.
  const mine = wkUris(wkBase)
  const strip = (records) => Object.fromEntries(Object.entries(records).map(([c, rows]) => [c, c === FC.checkins ? [] : rows.filter((r) => !mine.has(r.uri) && !mine.has(r.value?.tracker))]))
  eq(JSON.stringify(strip(wkBase.records)), JSON.stringify(strip(base.records)), 'every other record is the default’s')
  eq([wkBase.records[FC.dataset].length - base.records[FC.dataset].length, wkBase.records[ENTRY].length - base.records[ENTRY].length], [3, 26], 'three datasets and their 26 rows')
  const { snapshot: s } = wkBase
  eq(JSON.stringify(s.trackers.filter((t) => !mine.has(t.uri))), JSON.stringify(base.snapshot.trackers), 'the other trackers, in the store’s order')
  eq(JSON.stringify(Object.fromEntries(Object.entries(s.entriesByTracker).filter(([u]) => !mine.has(u)))), JSON.stringify(base.snapshot.entriesByTracker), 'their entries')
  for (const k of ['folders', 'challenges', 'participations', 'follows', 'blocks', 'dashboards', 'widgets', 'entryParts', 'checkinRecords', 'preferences', 'progress', 'profile', 'runningTimer']) eq(JSON.stringify(s[k]), JSON.stringify(base.snapshot[k]), k)
  eq(wkBase.storage, base.storage, 'this device’s keys')
  eq(JSON.stringify(buildSpaceFixture(PREVIEW_DID, now, { variant: 'workouts' })), JSON.stringify(plainSpaces), 'nothing in the spaces')
  eq(JSON.stringify(buildFixture(PREVIEW_DID, now, { variant: 'workouts,measured' }).snapshot.trackers.filter((t) => WK_NAMES.has(t.value.name))), JSON.stringify(s.trackers.filter((t) => mine.has(t.uri))), 'measured leaves them as they are: in base units already')
  eq([deriveLeveling(s).xp, deriveLeveling(s).xp - deriveLeveling(base.snapshot).xp], [2900, 30], 'XP 2900: 30 more, since ten trackers already fill the first five and most days their first four')
})

await check('workouts: three public datasets, entryMode workout and their sport, the sport’s own columns and metrics (workout.js), no pin, no prompt, in no folder, board or challenge', () => {
  for (const [name, sport, color] of WK) {
    const t = wkNamed(wkBase, name)
    ok(t && t.substrate === 'dataset' && t.uri.includes(`/${FC.dataset}/`), `${name} is a dataset`)
    eq([t.value.inputMethod, t.value.entryMode, t.value.sport, t.value.color, t.value.visibility], ['form', 'workout', sport, color, 'public'], name)
    ok(W.isWorkout(t) && W.sportOf(t).id === sport, `${name}: workout.js reads a ${sport}`)
    eq(t.value.fields, W.workoutColumns(sport), `${name}: the sport’s default columns`)
    eq(t.value.metrics, W.defaultMetrics(sport), `${name}: the sport’s default metrics`)
    ok(!('prompt' in t.value) && !('goal' in t.value) && !('rollups' in t.value), `${name}: no prompt (the sport’s question asks), no goal, no totals`)
  }
  eq(wkNamed(wkBase, 'Cycling').value.fields.find((f) => f.key === 'cadence').unit, 'rpm', 'a ride’s cadence in rpm')
  eq(wkNamed(wkBase, 'Pool swims').value.fields.map((f) => f.key), ['distance', 'moving'], 'a swim’s two')
  ok(!JSON.stringify(wkBase.records).includes('unitOverride'), 'no pin anywhere')
  const mine = wkUris(wkBase)
  const named = JSON.stringify([wkBase.snapshot.folders, wkBase.snapshot.widgets, wkBase.snapshot.participations, wkBase.snapshot.challenges])
  ok([...mine].every((u) => !named.includes(u)), 'in no folder, board or challenge')
  const inCheckins = wkBase.snapshot.checkins.value.checkins.flatMap((c) => c.trackers).filter((u) => mine.has(u))
  eq(inCheckins, [wkNamed(wkBase, 'Running').uri], 'only Running is asked, in one check-in')
})

await check('workouts: their rows, form rows in base units: Running twelve over the last month (two on Thursday, none today, 27.5 km over four this week), Cycling eight, Pool swims six', () => {
  const rkeys = new Set()
  for (const [name] of WK) {
    const t = wkNamed(wkBase, name)
    const keys = t.value.fields.map((f) => f.key)
    for (const e of wkRows(wkBase, name)) {
      const v = e.value
      eq([v.trackerKind, v.visibility, 'value' in v, 'startedAt' in v, 'endedAt' in v], ['dataset', 'public', false, false, false], `${name} ${v.date}: a form row, no value, no clock (a manual log)`)
      eq(v.fields.map((fv) => fv.key), keys, `${name} ${v.date}: every column, in column order`)
      ok(v.fields.every((fv) => Number.isInteger(fv.value) && fv.value > 0), `${name} ${v.date}: whole stored numbers`)
      ok(Date.parse(v.createdAt) <= now.getTime() && dateKey(new Date(v.createdAt)) === v.date, `${name} ${v.date}: logged before now, on its day`)
      ok(!rkeys.has(e.uri.split('/').pop()), `${name} ${v.date}: its own rkey`)
      rkeys.add(e.uri.split('/').pop())
    }
  }
  const run = wkRows(wkBase, 'Running')
  const days = run.map((e) => e.value.date)
  eq([run.length, new Set(days).size, days.includes(wkToday), days.filter((d) => d === dateKey(dayOf(now, 3))).length], [12, 11, false, 2], 'Running: twelve runs on eleven days, none today, two on Thursday')
  ok(days.every((d) => d >= dateKey(dayOf(now, 31))), 'all over the last month')
  const week = run.filter((e) => e.value.date >= wkMonday)
  eq([week.length, week.reduce((n, e) => n + wkVal(e, 'distance'), 0)], [4, 27500000], 'this week: four runs, 27.5 km (metres at scale 3)')
  for (const e of run) {
    const km = wkVal(e, 'distance') / 1e6
    const pace = wkVal(e, 'moving') / km
    ok(km >= 5 && km <= 21.1 && pace >= 285 && pace <= 370, `${e.value.date}: ${km} km at ${pace.toFixed(0)} s/km (5 to 21.1 km, 4:45 to 6:10 /km)`)
    ok(wkVal(e, 'elevation') >= 20000 && wkVal(e, 'elevation') <= 250000 && wkVal(e, 'hr') >= 140 && wkVal(e, 'hr') <= 170, `${e.value.date}: 20 to 250 m up, 140 to 170 bpm`)
  }
  const tue = run.find((e) => e.value.date === dateKey(dayOf(now, 5)))
  eq(W.rowFigure(wkNamed(wkBase, 'Running'), tue, { system: 'metric' }), '10.2 km · 52:10 · 5:07 /km', 'Tuesday’s run, as workout.js reads it')
  eq(W.rowFigure(wkNamed(wkBase, 'Running'), tue, { system: 'imperial' }), '6.34 mi · 52:10 · 8:14 /mi', 'and on imperial')
  const rides = wkRows(wkBase, 'Cycling')
  eq(rides.length, 8, 'Cycling: eight rides')
  for (const e of rides) {
    const km = wkVal(e, 'distance') / 1e6
    const kmh = km / (wkVal(e, 'moving') / 3600)
    ok(km >= 20 && km <= 80.5 && kmh >= 22 && kmh <= 30 && wkVal(e, 'cadence') >= 75 && wkVal(e, 'cadence') <= 95, `${e.value.date}: ${km} km at ${kmh.toFixed(1)} km/h`)
  }
  const swims = wkRows(wkBase, 'Pool swims')
  eq(swims.length, 6, 'Pool swims: six')
  for (const e of swims) {
    const m = wkVal(e, 'distance') / 1000
    const per100 = wkVal(e, 'moving') / (m / 100)
    ok(m >= 1000 && m <= 2500 && per100 >= 105 && per100 <= 130, `${e.value.date}: ${m} m at ${per100.toFixed(0)} s/100 m (1:45 to 2:10)`)
  }
  const lastSwim = swims.find((e) => e.value.date === dateKey(dayOf(now, 4)))
  eq(['metric', 'imperial'].map((system) => W.rowFigure(wkNamed(wkBase, 'Pool swims'), lastSwim, { system })), ['2,200 m · 38:30 · 1:45 /100 m', '2,406 yd · 38:30 · 1:36 /100 yd'], 'a swim reads metres or yards, per 100')
  const lastRide = rides.find((e) => e.value.date === dateKey(dayOf(now, 2)))
  eq(['metric', 'imperial'].map((system) => W.rowFigure(wkNamed(wkBase, 'Cycling'), lastRide, { system })), ['55.6 km · 2:03:33 · 27.0 km/h', '34.55 mi · 2:03:33 · 16.8 mph'], 'a ride reads a speed')
  // With every variant that adds a form row: no two rows share an rkey.
  const all = buildFixture(PREVIEW_DID, now, { variant: 'workouts,private-fields,evening:done,journal' }).records[ENTRY].map((e) => e.uri)
  eq(new Set(all).size, all.length, 'every entry its own rkey beside Strength’s and Ride’s')
})

await check('workouts: Running joins the evening check-in last (after Ride with private-fields); evening:6 leaves its card to do, evening:done answers it with today’s only run, at 21:14', () => {
  const running = wkNamed(wkBase, 'Running')
  eq(eveningOf(wkBase).trackers, [...eveningOf(base).trackers, running.uri], 'Running last')
  eq(wkBase.snapshot.checkins.value.updatedAt, at(now, 0, 18).toISOString(), 'added this evening, before it asks (as Ride is)')
  eq(tonightOf(wkBase), null, 'tonight not started')
  const pf = buildFixture(PREVIEW_DID, now, { variant: 'workouts,private-fields' })
  eq(eveningOf(pf).trackers, [...eveningOf(base).trackers, wkNamed(pf, 'Ride').uri, wkNamed(pf, 'Running').uri], 'with private-fields: Ride, then Running')
  const six = buildFixture(PREVIEW_DID, now, { variant: 'workouts,evening:6' })
  eq(tonightOf(six).value.answered, eveningOf(base).trackers, 'evening:6: the six answered, Running to do')
  ok(!wkRows(six, 'Running').some((e) => e.value.date === wkToday), 'evening:6: no run today')
  const done = buildFixture(PREVIEW_DID, now, { variant: 'workouts,evening:done' })
  const occ = tonightOf(done).value
  const today = wkRows(done, 'Running').filter((e) => e.value.date === wkToday)
  eq(today.length, 1, 'evening:done: one run today')
  eq([occ.answered.at(-1), occ.entries.at(-1), today[0].value.createdAt, occ.finishedAt], [running.uri, today[0].uri, at(now, 0, 21, 14).toISOString(), at(now, 0, 21, 14).toISOString()], 'answered at 21:14, inside the occurrence')
  eq(W.rowFigure(wkNamed(done, 'Running'), today[0], { system: 'metric' }), '5 km · 26:15 · 5:15 /km', 'tonight’s run')
  const both = buildFixture(PREVIEW_DID, now, { variant: 'workouts,private-fields,evening:done' })
  eq(tonightOf(both).value.answered.slice(-2), [wkNamed(both, 'Ride').uri, wkNamed(both, 'Running').uri], 'with private-fields: Ride, then Running, both at 21:14')
})

await check('workouts: New area’s Running template finds Running ("You have Running: it joins the area.") and Cycling Cycling; the default fixture has neither', () => {
  const words = (id, f) => AR.templateDraft(id, { trackers: f.snapshot.trackers }).map((r) => [r.name, r.description])
  eq(words('running', wkBase), [['Running', 'You have Running: it joins the area.'], ['Resting heart rate', null], ['Sleep', null], ['Race training plan', null]])
  eq(words('cycling', wkBase), [['Cycling', 'You have Cycling: it joins the area.'], ['Resting heart rate', null], ['Sleep', null], ['Bike maintenance', null]])
  ok(words('running', base).every(([, d]) => d === null) && words('cycling', base).every(([, d]) => d === null), 'the default: nothing to join')
})

await check('workouts: the shot names (tracker-running-workouts…), names found exactly (detail:Run is still Run), the clashes refused; README and --help', () => {
  const args = ['detail:Running', 'detail:Cycling', 'detail:Pool swims', 'history:Running', 'log:Running', 'settings:Running/details', 'detail:Run', 'checkin:evening']
  eq(listNames('--variant', 'workouts', ...args), ['tracker-running-workouts', 'tracker-cycling-workouts', 'tracker-pool-swims-workouts', 'tracker-running-history-workouts', 'tracker-running-log-workouts', 'tracker-running-edit-details-workouts', 'tracker-run-workouts', 'check-in-evening-workouts'])
  const paths = shootList('--variant', 'workouts', 'detail:Running', 'detail:Run').stdout.trim().split('\n').map((l) => l.split('\t')[1])
  eq(paths, [`/profile/${PREVIEW_DID}/${FC.dataset}/${wkNamed(wkBase, 'Running').rkey}`, `/profile/${PREVIEW_DID}/${FC.number}/${base.snapshot.trackers.find((t) => t.value.name === 'Run').rkey}`], 'Running and Run are two trackers')
  const plain = shootList('detail:Running')
  ok(plain.status === 1 && plain.stderr.includes('No tracker named "Running"'), 'only with the variant')
  for (const bad of ['workouts,no-trackers', 'all-archived,workouts']) {
    const r = shootList('--variant', bad, '/')
    ok(r.status === 1 && r.stderr.includes("doesn't go with workouts"), `${bad} is refused: ${r.stderr.trim()}`)
  }
  eq(listNames('--variant', 'workouts,evening:done', 'done:evening', '--units', 'imperial'), ['check-in-evening-done-workouts-evening-done-units-imperial'])
  // --all --variant workouts: every row of --all's, each with the variant (the
  // areas row's with its own, first-run's as it is); --all alone as it was.
  const rows = (...args) => {
    const r = shootList('--all', ...args)
    eq(r.status, 0, r.stderr)
    return r.stdout.trim().split('\n').map((l) => l.split('\t'))
  }
  const withW = rows('--variant', 'workouts')
  const plainAll = rows()
  eq(withW.map(([, p, k]) => [p, k]), plainAll.map(([, p, k]) => [p, k]), '--all --variant: the same rows, landing on the same screens')
  const named = new Set(withW.map(([n]) => n))
  ok(['home-workouts', 'tracker-run-workouts', 'trackers-new-workouts', 'folder-body-areas-workouts-with-spaces', 'first-run', 'public-profile-alex', 'booting'].every((n) => named.has(n)), 'named with the variant; first-run’s, the signed-out and the boot screen’s as they were')
  ok(plainAll.every(([n]) => !n.includes('workouts')), '--all alone names no variant')
  for (const v of ['no-trackers', 'first-run', 'workouts,no-checkins']) {
    const r = shootList('--all', '--variant', v)
    ok(r.status === 1 && r.stderr.includes('takes away what the route table opens'), `--all --variant ${v} is refused: ${r.stderr.trim()}`)
  }
  const pfAll = shootList('--all', '--variant', 'private-fields')
  ok(pfAll.status === 1 && pfAll.stderr.includes('needs --spaces'), '--all --variant private-fields: it needs --spaces (or --spaces off), which --all takes since P8.6')
  eq(shootList('--all', '--variant', 'private-fields', '--spaces').status, 0, '--all --variant private-fields --spaces')
  const readme = readFileSync(fileURLToPath(new URL('./preview/README.md', import.meta.url)), 'utf8')
  const help = shootList('--help').stdout.replace(/\s+/g, ' ')
  ok(readme.includes('| `workouts` |') && readme.includes('`detail:Running`') && readme.includes('`"detail:Pool swims"`') && readme.includes('You have Running: it joins the area.') && readme.includes('XP 2900'), 'the README’s variant row')
  ok(readme.includes('--click "A workout" --click Run --click Next') && readme.includes('--click "Lifts, meals" --click Next') && !readme.includes('Workouts, meals'), 'the README’s New tracker recipes: the workout, and the form by its new words')
  ok(readme.includes('`private-fields`, `workouts`, `routes`, `pace`, `library` and `coffee` (which add or answer') && readme.includes('`private-fields`, `workouts`, `routes`, `pace`, `library`, `coffee` and `evening:*`'), 'the README’s clashes (routes, P8.6, beside workouts; pace, P9.2; library, P10)')
  ok(help.includes('workouts (three workouts in base units: detail:Running, detail:Cycling, "detail:Pool swims"'), '--help has the variant')
  ok(readme.includes('`--all --variant <v>` shoots every row with the variant too') && help.includes('with --variant, every row with the variant too'), 'README and --help: --all takes an adding variant')
  ok(readme.includes('a press by the card\'s own name') && help.includes('a choice card\'s hidden radio through its label'), 'README and --help: a choice card pressed by its own name')
})

// ------------------------------------------------------ routes (P8.6): routes

const R = await import('../src/utils/route.js')
const RP = await import('../src/utils/routeParse.js')
const FX = await import('./preview/fixture.mjs')
const SB = await import('./preview/fixtures/build.mjs')
const PART_C = 'app.ethogram.entryPart'
const DATASET_C = 'app.ethogram.dataset'
const CHECKIN_C = 'app.ethogram.checkin'
const rtOn = buildFixture(PREVIEW_DID, now, { variant: 'routes', spacesMode: 'on' })
const rtOff = buildFixture(PREVIEW_DID, now, { variant: 'routes', spaces: false, spacesMode: 'off' })
const rtPlain = buildFixture(PREVIEW_DID, now, { variant: 'routes' })
const rtSpaces = buildSpaceFixture(PREVIEW_DID, now, { variant: 'routes' })
const rtRunning = wkNamed(rtOn, 'Running')
const rtCycling = wkNamed(rtOn, 'Cycling')
const rtRows = (f, name) => f.records[ENTRY].filter((e) => e.value.tracker === wkNamed(f, name).uri)
const rtImports = (f, name) => rtRows(f, name).filter((e) => e.value.auto === true)
const rtRead = (sf) => (sf.repos[sf.personalUri][PREVIEW_DID][PART_C] || []).map((r) => ({ uri: `${sf.personalUri}/${PREVIEW_DID}/${PART_C}/${r.rkey}`, cid: r.cid, rkey: r.rkey, space: sf.personalUri, value: r.value }))
// The ORIGINAL track of one of Alex's routed rows, as the fixture made it.
const rtLoop = (sport, row, i) => {
  const [off, h, m, km, moving, elevation, hr, cadence] = row
  return FX.routeLoop((sport === 'run' ? 1100 : 2100) + i, km * 1000, { ...FX.ROUTE_HOME, startMs: at(now, off, h, m).getTime(), movingS: moving, gain: elevation, hr, cad: sport === 'run' ? 84 : cadence })
}
// That track as Import from a file reads it: written as its GPX and parsed
// back (routeParse.js#parseGpx), the points storedRoute is given.
const rtRead1 = (sport, row, i) => RP.parseGpx(FX.gpxText({ name: 'x', time: at(now, row[0], row[1], row[2]).toISOString(), type: sport === 'run' ? 'running' : 'cycling', points: rtLoop(sport, row, i) })).workouts[0].points
// How near a stored line comes to the track's ends: along the path (the
// least, over every segment of the track within `tol` m of the point, of
// the distance along the track to the point's projection there, from either
// end) and as the crow flies (from the track's first and last points).
function endDistances(line, track, tol = 4) {
  const cum = [0]
  for (let i = 1; i < track.length; i++) cum.push(cum[i - 1] + R.haversine(track[i - 1], track[i]))
  const total = cum[cum.length - 1]
  const lat0 = track[0].lat * (Math.PI / 180)
  const xy = (p) => [((p.lon - track[0].lon) * Math.PI) / 180 * 6371008.8 * Math.cos(lat0), ((p.lat - track[0].lat) * Math.PI) / 180 * 6371008.8]
  const T = track.map(xy)
  let along = Infinity
  let crow = Infinity
  for (const p of line) {
    crow = Math.min(crow, R.haversine(p, track[0]), R.haversine(p, track[track.length - 1]))
    const [px, py] = xy(p)
    let near = Infinity
    let best = Infinity
    for (let i = 1; i < T.length; i++) {
      const [ax, ay] = T[i - 1]
      const [bx, by] = T[i]
      const dx = bx - ax
      const dy = by - ay
      const len2 = dx * dx + dy * dy
      const f = len2 > 0 ? Math.max(0, Math.min(1, ((px - ax) * dx + (py - ay) * dy) / len2)) : 0
      const d = Math.hypot(px - (ax + f * dx), py - (ay + f * dy))
      near = Math.min(near, d)
      if (d <= tol) {
        const a = cum[i - 1] + f * (cum[i] - cum[i - 1])
        best = Math.min(best, a, total - a)
      }
    }
    if (!(near <= tol)) throw new Error(`a stored point ${near.toFixed(1)} m off its track`)
    along = Math.min(along, best)
  }
  return { along, crow }
}

await check('routes (P8.6): listed, brings workouts, refused with no-trackers and all-archived (and by shoot.mjs); ROUTE_TRIM is route.js’s', () => {
  ok(FIXTURE_VARIANTS.includes('routes'), 'listed')
  eq([...variantFlags('routes')], ['routes', 'workouts'], 'brings workouts')
  for (const bad of ['no-trackers,routes', 'all-archived,routes']) ok(/doesn't go with .*routes/.test(refusal(bad)), `${bad} is refused (${refusal(bad)})`)
  for (const bad of ['routes,no-trackers', 'all-archived,routes']) {
    const r = shootList('--variant', bad, '/')
    ok(r.status === 1 && r.stderr.includes("doesn't go with routes"), `shoot.mjs refuses ${bad}: ${r.stderr.trim()}`)
  }
  eq(refusal('routes,private-fields,evening:done,measured,areas'), '', 'and combines with the rest')
  for (const v of FIXTURE_VARIANTS.filter((x) => !x.startsWith('evening:'))) ok(!/Unknown fixture variant/.test(refusal(v)), `${v} is a known flag (parseVariant reads FIXTURE_VARIANTS)`)
  eq([FX.ROUTE_TRIM, R.ROUTE_TRIM_METRES], [500, 500], 'the trim')
  eq(F.privateFieldsProblem({ variant: 'routes', variantFlags }), null, 'routes needs no --spaces')
})

await check('routes: every record but the routed rows and the two trackers’ routes is the workouts variant’s own; the rows keep their figures (27.5 km, 4 runs, 83.6 km); --spaces or not, the records are the same', () => {
  const mine = new Set([...FX.RUN_ROUTES.map(() => 'run'), ...FX.RIDE_ROUTES.map(() => 'ride')])
  ok(mine.size === 2 && FX.RUN_ROUTES.length === 5 && FX.RIDE_ROUTES.length === 3, 'five runs, three rides')
  // Yesterday's evening occurrence also answers Running with that day's
  // routed run (the summary's route and its post's card): the strip takes
  // the import back out of it, and Running with it.
  const runningUri = wkNamed(rtOn, 'Running').uri
  const strip = (f) => {
    const imports = new Set([...rtImports(f, 'Running'), ...rtImports(f, 'Cycling')].map((e) => e.uri))
    return Object.fromEntries(
      Object.entries(f.records).map(([c, rows]) => [
        c,
        rows
          .filter((r) => !imports.has(r.uri))
          .map((r) => {
            if (c === CHECKIN_C && (r.value.entries || []).some((u) => imports.has(u))) {
              const { entries = [], answered = [], ...rest } = r.value
              const left = entries.filter((u) => !imports.has(u))
              const value = { ...rest }
              const keys = Object.keys(r.value)
              const out = {}
              for (const k of keys) {
                if (k === 'entries') {
                  if (left.length) out.entries = left
                } else if (k === 'answered') out.answered = answered.filter((u) => u !== runningUri)
                else out[k] = value[k]
              }
              return { ...r, value: out }
            }
            if (c !== DATASET_C || !('routes' in r.value)) return r
            const { routes: _r, ...value } = r.value
            return { ...r, value }
          }),
      ]),
    )
  }
  const wkStrip = (f) => {
    const routed = new Set()
    for (const [name, rows] of [['Running', FX.RUN_ROUTES], ['Cycling', FX.RIDE_ROUTES]]) {
      const t = wkNamed(f, name)
      for (const [off, h, m, , moving] of rows) {
        const when = new Date(at(now, off, h, m).getTime() + Math.round(moving / 60) * 60000).toISOString()
        for (const e of rtRows(f, name)) if (e.value.createdAt === when && e.value.tracker === t.uri) routed.add(e.uri)
      }
    }
    eq(routed.size, 8, 'the workouts variant has the eight rows routes converts')
    return Object.fromEntries(Object.entries(f.records).map(([c, rows]) => [c, rows.filter((r) => !routed.has(r.uri))]))
  }
  eq(JSON.stringify(strip(rtOn)), JSON.stringify(wkStrip(wkBase)), 'everything else is the workouts variant’s, byte for byte')
  eq([rtOn.records[ENTRY].length, rtImports(rtOn, 'Running').length, rtImports(rtOn, 'Cycling').length, rtImports(rtOn, 'Pool swims').length], [wkBase.records[ENTRY].length, 5, 3, 0], 'as many entries; five runs and three rides imported')
  eq([rtRunning.value.routes, rtCycling.value.routes, 'routes' in wkNamed(rtOn, 'Pool swims').value], [{ visibility: 'public' }, { visibility: 'private' }, false], 'Running Public, Cycling private, Pool swims none')
  eq([rtRunning.value.updatedAt, rtCycling.value.updatedAt], [wkNamed(wkBase, 'Running').value.updatedAt, wkNamed(wkBase, 'Cycling').value.updatedAt], 'updatedAt unchanged')
  const keys = Object.keys(rtRunning.value)
  eq(keys.indexOf('routes'), keys.indexOf('metrics') + 1, 'routes after metrics')
  ok(W.routesOf(rtRunning) === 'public' && W.routesOf(rtCycling) === 'private' && FP.routeVisibility(rtRunning) === 'public' && FP.routeVisibility(rtCycling) === 'private', 'workout.js and fieldPrivacy.js read them so')
  const week = (f, name) => rtRows(f, name).filter((e) => e.value.date >= wkMonday)
  eq([week(rtOn, 'Running').length, week(rtOn, 'Running').reduce((n, e) => n + wkVal(e, 'distance'), 0), week(rtOn, 'Cycling').reduce((n, e) => n + wkVal(e, 'distance'), 0)], [4, 27500000, 83600000], 'this week: 4 runs, 27.5 km; 83.6 km of rides')
  for (const f of [rtOff, rtPlain]) eq(JSON.stringify(f.records), JSON.stringify(rtOn.records), 'the records are the same with --spaces off and without the flag')
  // evening:done's 21:14 run stays a manual log.
  const done = buildFixture(PREVIEW_DID, now, { variant: 'routes,evening:done' })
  const tonight = rtRows(done, 'Running').filter((e) => e.value.date === wkToday)
  eq([tonight.length, 'auto' in tonight[0].value, tonight[0].value.createdAt], [1, false, at(now, 0, 21, 14).toISOString()], 'evening:done: tonight’s run is a manual log at 21:14')
  eq(tonightOf(done).value.entries.at(-1), tonight[0].uri, 'inside the occurrence')
  // One occurrence names an import: yesterday's evening, Running's routed run of that day (done:evening's route).
  const yesterday = dateKey(dayOf(now, 1))
  for (const f of [done, rtOn]) {
    const imports = new Set([...rtImports(f, 'Running'), ...rtImports(f, 'Cycling')].map((e) => e.uri))
    const naming = f.snapshot.checkinRecords.filter((o) => (o.value.entries || []).some((u) => imports.has(u)))
    eq(naming.map((o) => o.rkey), [`evening-${yesterday}-1`], 'only yesterday’s evening occurrence names an import')
    const named = naming.flatMap((o) => o.value.entries.filter((u) => imports.has(u)))
    const run = rtImports(f, 'Running').find((e) => e.uri === named[0])
    eq([named.length, run?.value.date, !!run?.value.route, naming[0].value.answered.at(-1)], [1, yesterday, true, runningUri], 'Running’s routed run of that day, answered last')
    const rec = (f.records[CHECKIN_C] || []).find((r) => r.uri === naming[0].uri)
    eq(JSON.stringify(rec?.value), JSON.stringify(naming[0].value), 'the record and the snapshot agree')
  }
})

await check('routes: each import is keyed, dated and written as the store’s importWorkouts writes one (importRkey TID, auto, startedAt < endedAt, no backfill, createdAt the start, the store’s key order)', () => {
  const ORDER = ['$type', 'tracker', 'trackerKind', 'date', 'startedAt', 'endedAt', 'fields', 'route', 'visibility', 'auto', 'createdAt']
  const TID = /^[234567abcdefghij][234567abcdefghijklmnopqrstuvwxyz]{12}$/
  const B32 = '234567abcdefghijklmnopqrstuvwxyz'
  const decodeTid = (t) => [...t].reduce((n, c) => n * 32n + BigInt(B32.indexOf(c)), 0n)
  for (const [name, sport, rows] of [['Running', 'run', FX.RUN_ROUTES], ['Cycling', 'ride', FX.RIDE_ROUTES]]) {
    const t = wkNamed(rtOn, name)
    rows.forEach((row, i) => {
      const [off, h, m, km, moving] = row
      const start = at(now, off, h, m)
      const e = rtImports(rtOn, name).find((x) => x.value.startedAt === start.toISOString())
      ok(e, `${name} ${km} km: imported`)
      const v = e.value
      eq(Object.keys(v), ORDER.filter((k) => k !== 'route' || sport === 'run'), `${name} ${km} km: the store’s keys, in its order`)
      eq([v.$type, v.tracker, v.trackerKind, v.visibility, v.auto, 'backfill' in v, v.createdAt, v.date], [ENTRY, t.uri, 'dataset', 'public', true, false, v.startedAt, dateKey(start)], `${name} ${km} km`)
      eq(Date.parse(v.endedAt) - Date.parse(v.startedAt), moving * 1000, `${name} ${km} km: ended its moving time after it started`)
      ok(Date.parse(v.endedAt) <= now.getTime() && now.getTime() - Date.parse(v.startedAt) > 0, 'before now')
      eq(v.fields, wkRows(wkBase, name).find((x) => x.value.createdAt === new Date(start.getTime() + Math.round(moving / 60) * 60000).toISOString()).value.fields, `${name} ${km} km: the row’s own figures`)
      const rkey = e.uri.split('/').pop()
      ok(TID.test(rkey), `${rkey}: a TID`)
      const n = decodeTid(rkey)
      eq(Number(n >> 10n), start.getTime() * 1000, `${rkey}: its microseconds are the start’s`)
      // The same file, written and read again, keys the same: the rkey is route.js's own.
      const parsed = RP.parseGpx(FX.gpxText({ name: 'x', time: start.toISOString(), type: sport === 'run' ? 'running' : 'cycling', points: rtLoop(sport, row, i) }))
      const sid = RP.sourceIdOf(parsed)
      eq(rkey, R.importRkey(sid, start.toISOString()), `${rkey}: importRkey(sourceIdOf(parseGpx(…)), startedAt)`)
      eq(Number(n & 0x3ffn), R.hash32(sid) & 0x3ff, `${rkey}: its clock id the source’s hash`)
    })
  }
  const all = buildFixture(PREVIEW_DID, now, { variant: 'routes,private-fields,evening:done,journal' }).records[ENTRY].map((e) => e.uri)
  eq(new Set(all).size, all.length, 'every entry its own rkey beside the rest')
})

await check('routes: each public route is storedRoute’s, at most 500 points, trimmed 500, every stored point at least 500 m from the ORIGINAL track’s start and end, along it and as the crow flies; the track itself is nowhere', () => {
  FX.RUN_ROUTES.forEach((row, i) => {
    const track = rtLoop('run', row, i)
    const km = row[3]
    ok(Math.abs(R.pathDistance(track) / (km * 1000) - 1) < 0.01, `${km} km: the loop is the row’s distance within 1 % (${(R.pathDistance(track) / 1000).toFixed(3)} km)`)
    ok(R.haversine(track[0], track[track.length - 1]) < 1e-6, `${km} km: a closed loop`)
    const steps = track.slice(1).map((p, k) => R.haversine(track[k], p))
    ok(steps.slice(0, -1).every((d) => d >= 4.9 && d <= 10.1), `${km} km: a point every 5 to 10 m`)
    ok(track.every((p) => p.lat > 40 && p.lat < 50 && p.lon < -25 && p.lon > -40), `${km} km: out at sea (no address)`)
    const e = rtImports(rtOn, 'Running').find((x) => x.value.startedAt === at(now, row[0], row[1], row[2]).toISOString())
    const route = e.value.route
    eq(Object.keys(route), ['polyline', 'trimmed'], 'exactly { polyline, trimmed }')
    eq(route.trimmed, 500, 'trimmed 500')
    ok(R.isPublicRoute(route), 'route.js reads it as a public route')
    const line = R.decodePolyline(route.polyline)
    ok(line.length >= 2 && line.length <= 500 && route.polyline.length <= R.ROUTE_MAX_CHARS, `${line.length} points, ${route.polyline.length} chars`)
    const { along, crow } = endDistances(line, track)
    ok(along >= 500 && crow >= 500, `${km} km: ${along.toFixed(0)} m along, ${crow.toFixed(0)} m as the crow flies`)
    eq(route, R.storedRoute(rtRead1('run', row, i), 'public'), `${km} km: storedRoute's own, of the track as its GPX reads`)
  })
  // Neither the track nor a time from it is in a record or the snapshot.
  const text = JSON.stringify([rtOn.records, rtOn.snapshot, rtOn.storage])
  const track = rtLoop('run', FX.RUN_ROUTES[0], 0)
  ok(!text.includes(track[0].lat.toFixed(7)) && !text.includes(track[1].time), 'no point of the track, no point’s time')
  ok(!text.includes('<gpx') && !text.includes('trkpt'), 'no GPX')
})

await check('routes: Cycling’s routes are parts only (fields: [], the route storedRoute’s private one), in the personal space with --spaces, after Ride’s; never in a public record, an AppView row or a feed item', async () => {
  const parts = rtSpaces.repos[rtSpaces.personalUri][PREVIEW_DID][PART_C]
  eq(parts.length, 3, 'three')
  const rides = rtImports(rtOn, 'Cycling')
  eq(parts.map((p) => p.rkey).sort(), rides.map((e) => e.uri.split('/').pop()).sort(), 'one per imported ride, by rkey')
  FX.RIDE_ROUTES.forEach((row, i) => {
    const e = rides.find((x) => x.value.startedAt === at(now, row[0], row[1], row[2]).toISOString())
    const p = parts.find((x) => x.rkey === e.uri.split('/').pop())
    eq(Object.keys(p.value), ['$type', 'entry', 'tracker', 'fields', 'route', 'createdAt'], 'partFor’s keys, in its order')
    eq([p.value.$type, p.value.entry, p.value.tracker, p.value.fields, p.value.createdAt], [PART_C, e.uri, rtCycling.uri, [], e.value.createdAt], `${row[3]} km`)
    eq(p.value.route, R.storedRoute(rtRead1('ride', row, i), 'private'), `${row[3]} km: storedRoute's own private one, of the track as its GPX reads`)
    ok(R.decodePolyline(p.value.route.polyline).length <= 500, `${row[3]} km: at most 500 points`)
    eq(Object.keys(p.value.route), ['polyline'], 'no trim on a private route')
    ok(!('route' in e.value), `${row[3]} km: its public entry has no route`)
    ok(FP.isPartRow({ rkey: p.rkey, space: rtSpaces.personalUri, uri: `${rtSpaces.personalUri}/${PREVIEW_DID}/${PART_C}/${p.rkey}`, value: p.value }, { did: PREVIEW_DID }), 'a well-formed part (the core’s isPartRow)')
  })
  eq(FX.cyclingUri(PREVIEW_DID, now), rtCycling.uri, 'the shared helper names Cycling as buildFixture does')
  eq(JSON.stringify(FX.cyclingRouteParts(PREVIEW_DID, now, 'routes')), JSON.stringify(rtRead(rtSpaces)), 'cyclingRouteParts is what the space serves')
  ok(!Object.values(rtSpaces.repos[rtSpaces.groupUri]).some((cols) => PART_C in cols), 'no part in the group space')
  // With private-fields: Ride's first, then Cycling's.
  const both = buildSpaceFixture(PREVIEW_DID, now, { variant: 'routes,private-fields' }).repos[rtSpaces.personalUri][PREVIEW_DID][PART_C]
  eq(both.map((p) => p.value.tracker), [...rideParts(PREVIEW_DID, now, 'private-fields').map(() => rideUri(PREVIEW_DID, now)), ...parts.map(() => rtCycling.uri)], 'after Ride’s')
  // The rest of the space fixture is the workouts variant's.
  const rest = JSON.parse(JSON.stringify(rtSpaces))
  delete rest.repos[rest.personalUri][PREVIEW_DID][PART_C]
  eq(JSON.stringify(rest), JSON.stringify(buildSpaceFixture(PREVIEW_DID, now, { variant: 'workouts' })), 'nothing else in the spaces changes')
  // Nowhere public: Alex's PDS, the people's, the AppView's tables, the feeds.
  const polylines = parts.map((p) => p.value.route.polyline)
  // A polyline searched for as JSON writes it (a backslash in it doubled).
  const holds = (text, pl) => text.includes(JSON.stringify(pl).slice(1, -1))
  const rtSocial = S.buildSocialFixture(rtOn, now)
  const pubText = JSON.stringify(rtSocial.repos)
  ok(polylines.every((pl) => !holds(pubText, pl)) && !pubText.includes(PART_C) && !pubText.includes('space/did:'), 'no private route, no part and no space URI in any public repo')
  const rav = A.buildAppView(rtSocial, { warn: () => {} })
  const avText = JSON.stringify([...rav.tables, rav.views])
  ok(polylines.every((pl) => !holds(avText, pl)) && !avText.includes('space/did:'), 'none in any AppView table or view')
  const rnet = makeSocialNet({ directory: rtSocial.directory, repos: rtSocial.repos, did: PREVIEW_DID })
  fakesOverride = { av: rav, net: rnet }
  try {
    const lists = [await feed.loadUserFeed({ did: PREVIEW_DID, viewerDid: MIRA, limit: 100 }), await feed.loadGlobalFeed({ viewerDid: MIRA, limit: 100 }), await feed.loadUserFeed({ did: MIRA, viewerDid: PREVIEW_DID, limit: 100 })]
    const items = lists.flatMap((l) => (Array.isArray(l) ? l : l?.items || []))
    ok(items.length > 0, `the feeds answer (${items.length} items)`)
    const itemText = JSON.stringify(items)
    ok(polylines.every((pl) => !holds(itemText, pl)) && !itemText.includes('space/did:'), 'no private route and no space URI in a feed item')
    ok(rtImports(rtOn, 'Running').every((e) => holds(itemText, e.value.route.polyline)), 'Running’s public routes are in Alex’s feed items (the search finds what is there)')
  } finally {
    fakesOverride = null
  }
})

await check('routes: the snapshot holds Cycling’s parts and its rows joined (fieldPrivacy#joinEntryParts, byte for byte) only with --spaces; --spaces off or without it, none', () => {
  const read = rtRead(rtSpaces)
  eq(JSON.stringify(rtOn.snapshot.entryParts), JSON.stringify(read), '--spaces: the parts as the store reads them')
  eq([rtOff.snapshot.entryParts, rtPlain.snapshot.entryParts], [[], []], '--spaces off, and without the flag: none')
  const joined = FP.joinEntryParts(rtOff.snapshot.entriesByTracker, read, { did: PREVIEW_DID, trackers: rtOff.snapshot.trackers })
  eq(JSON.stringify(rtOn.snapshot.entriesByTracker), JSON.stringify(joined), 'the snapshot’s rows are the core’s join, byte for byte')
  const rows = rtOn.snapshot.entriesByTracker[rtCycling.uri].filter((r) => r.part)
  eq(rows.length, 3, 'the three rides joined')
  for (const r of rows) {
    eq(JSON.stringify(r.value), JSON.stringify(rtOff.snapshot.entriesByTracker[rtCycling.uri].find((x) => x.uri === r.uri).value), `${r.rkey}: its value as stored (a route-only part merges nothing)`)
    eq(FP.routeOf(r), r.part.value.route, `${r.rkey}: routeOf reads the part’s route`)
    ok(FP.routeIsPrivate(r) && FP.broadcastRoute(rtCycling, r) == null, `${r.rkey}: private, never broadcast`)
  }
  ok(Object.entries(rtOn.snapshot.entriesByTracker).every(([u, l]) => u === rtCycling.uri || l.every((r) => !('part' in r))), 'no other row has a part')
  const pf = buildFixture(PREVIEW_DID, now, { variant: 'routes,private-fields', spacesMode: 'on' })
  const pfRead = rtRead(buildSpaceFixture(PREVIEW_DID, now, { variant: 'routes,private-fields' }))
  eq(JSON.stringify(pf.snapshot.entryParts), JSON.stringify(pfRead), 'routes,private-fields: Ride’s parts then Cycling’s, as served')
  const pfOff = buildFixture(PREVIEW_DID, now, { variant: 'routes,private-fields', spaces: false, spacesMode: 'off' })
  eq(JSON.stringify(pf.snapshot.entriesByTracker), JSON.stringify(FP.joinEntryParts(pfOff.snapshot.entriesByTracker, pfRead, { did: PREVIEW_DID, trackers: pfOff.snapshot.trackers })), 'and joined so')
  eq(JSON.stringify(S.buildSocialFixture(rtOn, now).snapshot.entryParts), JSON.stringify(read), 'the --social snapshot too')
})

await check('routes: the AppView’s entry rows carry route (sql/026) for each public route, null on every other entry; the default’s rows differ from before only by route: null', () => {
  ok(A.sqlColumns().get('trackerapp_entry_records').has('route'), 'sql/026 adds the column')
  A.assertRouteColumn()
  let threw = ''
  try {
    A.assertRouteColumn(new Map([['trackerapp_entry_records', new Set(['uri'])]]))
  } catch (e) {
    threw = e.message
  }
  ok(threw.includes('sql/026_routes.sql'), 'without it the fake AppView refuses to start')
  eq(A.missingColumns(A.indexRepos(social)), [], 'the consumer writes no column a migration lacks')
  eq(A.missingColumns(new Map([['trackerapp_entry_records', [{ uri: 'x', nope: 1 }]]])), [{ table: 'trackerapp_entry_records', column: 'nope' }], 'one it would lack is reported')
  const rtSocial = S.buildSocialFixture(rtOn, now)
  const rows = A.buildAppView(rtSocial, { warn: () => {} }).tables.get('trackerapp_entry_records')
  const runs = rtImports(rtOn, 'Running')
  const miraRunning = rtSocial.repos[MIRA][DATASET_C].find((t) => t.value.name === 'Running')
  const miraRuns = rtSocial.repos[MIRA][ENTRY].filter((e) => e.value.tracker === miraRunning.uri)
  for (const e of [...runs, ...miraRuns]) eq(rows.find((r) => r.uri === e.uri)?.route, e.value.route.polyline, `${e.uri.split('/').pop()}: its polyline`)
  const routed = new Set([...runs, ...miraRuns].map((e) => e.uri))
  ok(rows.filter((r) => !routed.has(r.uri)).every((r) => r.route === null), 'every other entry row null (Cycling’s rides too)')
  ok(rows.filter((r) => r.route != null).every((r) => routed.has(r.uri)), 'only those')
  const defaultRows = av.tables.get('trackerapp_entry_records')
  ok(defaultRows.length > 0 && defaultRows.every((r) => 'route' in r && r.route === null), 'the default fixture’s rows: route null')
})

await check('routes with --social: Mira’s Running (a public workout, routes Public, its own lane), three imported runs, each route trimmed, the newest 17:30 today, nothing after now; every other record of hers as it was', () => {
  const rtSocial = S.buildSocialFixture(rtOn, now)
  const repo = rtSocial.repos[MIRA]
  const t = repo[DATASET_C].find((x) => x.value.name === 'Running')
  eq([t.value.entryMode, t.value.sport, t.value.routes, t.value.visibility, t.value.fields, t.value.metrics], ['workout', 'run', { visibility: 'public' }, 'public', W.workoutColumns('run'), W.defaultMetrics('run')], 'her Running')
  ok(t.value.color !== 'brick' && W.isWorkout(t), `a colour other than her Run’s brick (${t.value.color})`)
  eq(t.uri.split('/').pop(), FX.tidAt(at(now, 21, 9).getTime(), 91), 'its own lane (91)')
  const runs = repo[ENTRY].filter((e) => e.value.tracker === t.uri).sort((a, b) => a.value.startedAt.localeCompare(b.value.startedAt))
  eq(runs.length, 3, 'three runs')
  eq(runs.at(-1).value.startedAt, at(now, 0, 17, 30).toISOString(), 'the newest at 17:30 today')
  ok(Date.parse(runs.at(-1).value.endedAt) <= at(now, 0, 19, 12).getTime(), 'over an hour before her 20:12 card')
  for (const e of runs) {
    eq(Object.keys(e.value), ['$type', 'tracker', 'trackerKind', 'date', 'startedAt', 'endedAt', 'fields', 'route', 'visibility', 'auto', 'createdAt'], 'the store’s keys')
    ok(e.value.auto === true && !('backfill' in e.value) && e.value.route.trimmed === 500 && R.isPublicRoute(e.value.route), 'auto, no backfill, trimmed')
    ok(Date.parse(e.value.endedAt) <= now.getTime(), 'nothing after now')
    const rkey = e.uri.split('/').pop()
    ok(/^[234567abcdefghij][234567abcdefghijklmnopqrstuvwxyz]{12}$/.test(rkey), `${rkey}: a TID`)
    eq(Number([...rkey].reduce((n, c) => n * 32n + BigInt('234567abcdefghijklmnopqrstuvwxyz'.indexOf(c)), 0n) >> 10n), Date.parse(e.value.startedAt) * 1000, `${rkey}: keyed by its start (importRkey)`)
    const line = R.decodePolyline(e.value.route.polyline)
    ok(line.length >= 2 && line.length <= 500 && line.every((p) => p.lat > 40 && p.lat < 50 && p.lon < -25 && p.lon > -40), `${rkey}: a stored line out at sea`)
  }
  // Everything else of hers (and everyone's) is the workouts variant's.
  const wkSocial = S.buildSocialFixture(wkBase, now)
  const strip = (repos) =>
    Object.fromEntries(
      Object.entries(repos)
        .filter(([d]) => d !== PREVIEW_DID)
        .map(([d, cols]) => [d, Object.fromEntries(Object.entries(cols).map(([c, rows]) => [c, rows.filter((r) => r.uri !== t.uri && r.value?.tracker !== t.uri)]).filter(([, rows]) => rows.length))]),
    )
  eq(JSON.stringify(strip(rtSocial.repos)), JSON.stringify(strip(wkSocial.repos)), 'the people’s other records are as they were')
  const noon = new Date(at(now, 0, 12).getTime())
  const early = S.buildSocialFixture(buildFixture(PREVIEW_DID, noon, { variant: 'routes' }), noon).repos[MIRA][ENTRY].filter((e) => e.value.tracker === t.uri)
  eq(early.length, 2, 'at noon today’s run hasn’t happened')
  eq(listNames('--social', '--variant', 'routes', 'detail:Mira/Running'), ['mira-tracker-running-routes-social'], 'detail:Mira/Running')
})

await check('routes: the shot names (tracker-running-routes…), detail:Run is still Run, --all --variant routes lands as --all does', () => {
  eq(listNames('--variant', 'routes', 'detail:Running', 'detail:Cycling', 'history:Running', 'settings:Running/input', '/trackers/board', 'detail:Run'), ['tracker-running-routes', 'tracker-cycling-routes', 'tracker-running-history-routes', 'tracker-running-edit-input-routes', 'trackers-board-routes', 'tracker-run-routes'])
  eq(listNames('--spaces', '--variant', 'routes', 'detail:Cycling'), ['tracker-cycling-routes-with-spaces'])
  eq(listNames('--spaces', 'off', '--variant', 'routes', 'detail:Cycling'), ['tracker-cycling-routes-spaces-off'])
  const paths = shootList('--variant', 'routes', 'detail:Running', 'detail:Run').stdout.trim().split('\n').map((l) => l.split('\t')[1])
  eq(paths, [`/profile/${PREVIEW_DID}/${FC.dataset}/${rtRunning.rkey}`, `/profile/${PREVIEW_DID}/${FC.number}/${base.snapshot.trackers.find((x) => x.value.name === 'Run').rkey}`], 'Running and Run are two trackers')
  const rows = (...args) => {
    const r = shootList('--all', ...args)
    eq(r.status, 0, r.stderr)
    return r.stdout.trim().split('\n').map((l) => l.split('\t'))
  }
  const withR = rows('--variant', 'routes')
  eq(withR.map(([, p, k]) => [p, k]), rows().map(([, p, k]) => [p, k]), 'the same rows, landing on the same screens')
  ok(withR.some(([n]) => n === 'tracker-run-routes') && withR.some(([n]) => n === 'home-routes'), 'named with the variant')
})

await check('--upload (P8.6): parseUpload checks each file before the run (a missing path refused, fixture:<name> one of the samples); shoot.mjs refuses a missing file and --all with --upload; uploadFiles’s 50 MB buffer ceiling; the write line’s route words', async () => {
  const one = F.parseUpload('scripts/preview/fixtures/run-morning.gpx')
  eq(one.map((f) => [f.name, existsSync(f.path)]), [['run-morning.gpx', true]], 'a path from the cwd')
  eq(F.parseUpload('fixture:rides.fit, scripts/preview/fixtures/broken.gpx').map((f) => f.fixture || f.name), ['rides.fit', 'broken.gpx'], 'several, comma-separated, a sample by name')
  const refused = (spec) => {
    try {
      F.parseUpload(spec)
    } catch (e) {
      return e.message
    }
    return ''
  }
  eq(refused('nope.gpx'), '--upload nope.gpx: no such file')
  eq(refused('scripts/preview/fixtures'), '--upload scripts/preview/fixtures: no such file', 'a folder is not a file')
  ok(refused('fixture:nope.gpx').startsWith('--upload fixture:nope.gpx: no such sample (have fixture:run-morning.gpx'), refused('fixture:nope.gpx'))
  ok(refused('').startsWith('--upload needs a file'), 'empty')
  const missing = spawnSync(process.execPath, [fileURLToPath(new URL('./preview/shoot.mjs', import.meta.url)), '--upload', 'nope.gpx', '/'], { encoding: 'utf8' })
  ok(missing.status === 1 && missing.stderr.includes('--upload nope.gpx: no such file') && !missing.stdout.includes('Shooting'), `refused before the run: ${missing.stderr.trim()}`)
  const all = shootList('--all', '--upload', 'scripts/preview/fixtures/run-morning.gpx')
  ok(all.status === 1 && all.stderr.includes('--click/--type/--press/--swipe/--drag/--goto/--absent/--upload'), `--all refuses it: ${all.stderr.trim()}`)
  const res = F.resolveUploads(F.parseUpload('fixture:run-morning.gpx,scripts/preview/fixtures/rides.fit'), new Date(SB.SAMPLE_NOW))
  ok(Buffer.isBuffer(res[0].buffer) && res[0].mimeType === 'application/gpx+xml' && res[1].path, 'a sample built as a buffer, a path kept as a path')
  eq(Buffer.compare(res[0].buffer, readFileSync(fileURLToPath(new URL('./preview/fixtures/run-morning.gpx', import.meta.url)))), 0, 'fixture:<name> at the samples’ moment is the committed file')
  let big = ''
  try {
    await F.uploadFiles(null, [{ name: 'big.gpx', buffer: { length: F.UPLOAD_BUFFER_MAX + 1 } }])
  } catch (e) {
    big = e.message
  }
  ok(big.includes('over the 50 MB'), big)
  const put = (record) => F.describeWrite('/oauth/proxy', { http: 'POST', xrpc: 'com.atproto.repo.putRecord', postData: JSON.stringify({ repo: PREVIEW_DID, collection: ENTRY, rkey: 'r1', record }) })
  ok(put({ visibility: 'public', route: { polyline: 'abcdef', trimmed: 500 } }).includes('[visibility=public route=6 chars/trimmed=500]'), 'a public route’s length and trim')
  ok(put({ visibility: 'public' }).includes('[visibility=public] '), 'a record without one reads as it did')
  const whole = { $type: ENTRY, route: { polyline: 'x'.repeat(7000), trimmed: 500 } }
  eq(F.writeRow('/oauth/proxy', { xrpc: 'com.atproto.repo.putRecord', postData: JSON.stringify({ repo: PREVIEW_DID, collection: ENTRY, rkey: 'r1', record: whole }) }).record, whole, '--writes keeps the route whole')
})

await check('the sample files (fixtures/build.mjs): deterministic, the committed copies built for the samples’ moment, each parsing to its workouts (sports, starts, distances, backfill), broken.gpx refused as damaged', () => {
  const dir = fileURLToPath(new URL('./preview/fixtures/', import.meta.url))
  const built = SB.sampleFiles(SB.SAMPLE_NOW)
  eq([...built.keys()], Object.keys(SB.SAMPLE_FILES), 'the four, in order')
  for (const f of built.values()) eq(Buffer.compare(readFileSync(`${dir}${f.name}`), f.buffer), 0, `${f.name}: the committed copy is what build.mjs makes`)
  eq(Buffer.compare(SB.sampleFiles(SB.SAMPLE_NOW).get('rides.fit').buffer, built.get('rides.fit').buffer), 0, 'deterministic')
  eq(SB.SAMPLE_NOW, Date.parse('2026-10-18T20:20:00Z'), 'the artboards’ moment read as UTC')
  const nowMs = SB.SAMPLE_NOW
  const read = (name) => {
    const buf = readFileSync(`${dir}${name}`)
    const parsed = RP.parseWorkoutFile(name.endsWith('.fit') ? new Uint8Array(buf) : buf.toString('utf8'))
    return parsed.workouts.map((w) => {
      const s = RP.summarise(w, {})
      return [s.sport, s.startedAt, Math.round(s.distance / 100) / 10, R.importTimes(s, { now: nowMs }).backfill, R.storedRoute(w.points, 'public') != null]
    })
  }
  eq(read('run-morning.gpx'), [['run', '2026-10-17T08:20:00.000Z', 8.4, false, true]], 'run-morning: one run, 36 hours before, no backfill')
  eq(read('run-archive.gpx'), [['run', '2026-09-18T07:30:00.000Z', 6.4, true, true], ['run', '2026-09-25T07:30:00.000Z', 9, true, true]], 'run-archive: two runs, weeks before, backfill')
  eq(read('rides.fit'), [['ride', '2026-10-17T14:00:00.000Z', 24.6, false, true], ['run', '2026-10-17T15:00:00.000Z', 5.1, false, true]], 'rides.fit: a ride, then a run')
  const fit = RP.parseFit(new Uint8Array(readFileSync(`${dir}rides.fit`)))
  eq([fit.format, fit.workouts.length, fit.fileId.manufacturer, fit.workouts.map((w) => W.importSportLine({ value: { entryMode: 'workout', sport: 'run', inputMethod: 'form' } }, RP.summarise(w)))], ['fit', 2, 255, ['This is a ride.', null]], 'on a run tracker the ride says so, the run doesn’t')
  let code = null
  try {
    RP.parseWorkoutFile(readFileSync(`${dir}broken.gpx`, 'utf8'))
  } catch (e) {
    code = e.code
  }
  eq(code, 'damaged', 'broken.gpx: damaged')
  // Every point out at sea, as the fixture's loops are.
  const pts = RP.parseGpx(readFileSync(`${dir}run-morning.gpx`, 'utf8')).workouts[0].points
  ok(pts.every((p) => p.lat > 40 && p.lat < 50 && p.lon < -25 && p.lon > -40), 'synthetic: no address')
  // fixture:<name> at another moment: the same shapes, slid with it.
  const later = SB.sampleFiles(SB.SAMPLE_NOW + 86400000)
  eq(RP.summarise(RP.parseGpx(later.get('run-morning.gpx').buffer.toString('utf8')).workouts[0]).startedAt, '2026-10-18T08:20:00.000Z', 'built for a day later: a day later')
  const check = spawnSync(process.execPath, [`${dir}build.mjs`, '--check'], { encoding: 'utf8' })
  eq(check.status, 0, `build.mjs --check: ${check.stdout}${check.stderr}`)
})

await check('routes: README and --help', () => {
  const readme = readFileSync(fileURLToPath(new URL('./preview/README.md', import.meta.url)), 'utf8')
  const help = shootList('--help').stdout.replace(/\s+/g, ' ')
  ok(readme.includes('| `routes` |') && readme.includes('XP 2900, as `workouts`') && readme.includes('"Imported"') && readme.includes('`fixture.mjs#RUN_ROUTES`'), 'the README’s variant row: the imports, the XP, History')
  ok(readme.includes('`private-fields`, `workouts`, `routes`, `pace`, `library` and `coffee` (which add or answer') && readme.includes('`private-fields`, `workouts`, `routes`, `pace`, `library`, `coffee` and `evening:*`'), 'the README’s clashes')
  ok(readme.includes('--upload <file>[,<file>…]') && readme.includes('| `fixtures/` |') && readme.includes('fixture:<name>'), 'the README’s --upload and fixtures/')
  ok(['node scripts/preview/shoot.mjs --variant routes detail:Running history:Running settings:Running/input /trackers/board', 'node scripts/preview/shoot.mjs --spaces --variant routes detail:Cycling', 'node scripts/preview/shoot.mjs --spaces off --variant routes detail:Cycling', '--click "Import 3 runs" --writes', '--tag again   # the two-pass: "Already here."', 'node scripts/preview/shoot.mjs --social --variant routes /friends'].every((x) => readme.includes(x)), 'the README’s examples')
  ok(readme.includes('Cycling\'s private routes, three entry parts each holding only a route') && readme.includes('detail:Mira/Running'), 'the README’s personal space and Mira’s route')
  ok(help.includes('routes (brings workouts: Running\'s routes Public') && help.includes('--upload <file>[,<file>…] a step: put the files on the file input in the open dialog'), '--help has the variant and --upload')
  ok(help.includes('with --spaces or --spaces off, every row with the space fakes on or said off') && readme.includes('`--all --spaces` and `--all --spaces off` (P8.6)'), 'README and --help: --all takes --spaces [off]')
})

// P9.2 and P9.3 (D-30): the pace variant's three trackers are named, it clashes with
// no-trackers and all-archived, and the README and --help say it.
await check('pace: the shot names (tracker-books-pace…), the clashes refused; README and --help', () => {
  eq(listNames('--variant', 'pace', 'detail:Books', 'detail:Sketchbook', 'detail:Films', 'settings:Books/goal', 'detail:Run'), ['tracker-books-pace', 'tracker-sketchbook-pace', 'tracker-films-pace', 'tracker-books-edit-goal-pace', 'tracker-run-pace'])
  for (const v of ['pace,no-trackers', 'pace,all-archived']) ok(shootList('--variant', v, '/').status !== 0, `${v} is refused`)
  const readme = readFileSync(fileURLToPath(new URL('./preview/README.md', import.meta.url)), 'utf8')
  const help = shootList('--help').stdout.replace(/\s+/g, ' ')
  ok(readme.includes('| `pace` |') && readme.includes('"9 books to go, on pace for 27 Dec."') && readme.includes('"Behind the pace, 3.7 km a day reaches 100 km."'), 'the README’s variant row')
  ok(help.includes('pace (Books and Sketchbook, goals with a date and checkpoints, asked last in the evening check-in: detail:Books, settings:Books/goal; Films, counting from its start'), '--help has the variant')
})

// D-36: with the account counting its Bluesky follows and blocks, both edge
// views carry them, and the rpc says who is here.
await check('bluesky: the edge views over both sources, who is here, an AppView that has indexed nobody', async () => {
  const f = buildFixture(PREVIEW_DID, now, { variant: 'bluesky' })
  const sf = S.buildSocialFixture(f, now)
  const { tables, views } = A.buildAppView(sf, { warn: () => {} })
  const mine = (rows) => rows.filter((r) => r.did === PREVIEW_DID).map((r) => r.subject_did).sort()
  const [own, bsky, all] = ['trackerapp_follow_records', 'trackerapp_bsky_follow_records', null].map((t) => mine(t ? tables.get(t) : views.trackerapp_follow_edges))
  const blocks = mine(views.trackerapp_block_edges)
  ok(bsky.length > 0 && bsky.some((d) => !own.includes(d)), 'Bluesky has you following someone you don’t follow here')
  const asked = [...new Set([...bsky, ...blocks])]
  const here = A.accountsHere(tables, asked)
  eq(all, [...new Set([...own, ...bsky.filter((d) => here.includes(d))])].filter((d) => !blocks.includes(d)).sort(), 'follows: your own, and Bluesky’s who are here, less whom you block')
  ok(blocks.length > mine(tables.get('trackerapp_block_records')).length, 'blocks: both')
  ok(here.length > 0 && here.length < asked.length, 'some are here, some aren’t')
  ok(!here.some((d) => d.includes('elsewhere')), 'nobody made up as elsewhere is')
  eq(A.accountsHere(new Map(), asked), null, 'no settings row yet: it can’t say')
})

await check('someone on Bluesky who isn’t here, and an account that follows nobody (D-56)', async () => {
  const BSKY_FOLLOW = 'app.bsky.graph.follow'
  const bskyFollows = (sf) => sf.own.filter((r) => r.collection === BSKY_FOLLOW).map((r) => r.value.subject)
  // Greta: in the directory by name, a Bluesky profile, a repo with nothing of the app's.
  const greta = S.findPerson(social.directory, 'Greta')
  eq([greta?.did, greta?.handle, greta?.displayName], [S.ELSEWHERE.did, S.ELSEWHERE.handle, 'Greta Lindqvist'])
  eq(Object.values(social.repos[greta.did] || {}).flat().length, 0, 'her repo holds nothing')
  const get = (u) => net.handle(new URL(u), 'fetch')
  eq(JSON.parse(get(`${S.SOCIAL_PDS}/xrpc/com.atproto.repo.describeRepo?repo=${greta.did}`).body).collections, [], 'her host lists no collection')
  ok(JSON.parse(get(`${S.SOCIAL_PDS}/xrpc/com.atproto.repo.describeRepo?repo=${MIRA}`).body).collections.some((c) => c.startsWith('app.ethogram.')), 'Mira’s lists ours')
  eq(JSON.parse(get(`https://public.api.bsky.app/xrpc/app.bsky.actor.getProfile?actor=${greta.did}`).body).displayName, 'Greta Lindqvist', 'Bluesky knows her')
  eq(A.accountsHere(av.tables, [greta.did, MIRA]), [MIRA], 'the index has never seen her')
  // The default account doesn't follow her; `bluesky` does, and `no-follows` follows only her, and nobody here.
  ok(!bskyFollows(social).includes(greta.did), 'not followed by default')
  const lonely = buildFixture(PREVIEW_DID, now, { variant: 'no-follows' })
  eq((lonely.records[FC.follow] || []).length, 0, 'no-follows: no follow here')
  const lonelySocial = S.buildSocialFixture(lonely, now)
  eq(bskyFollows(lonelySocial), [greta.did], 'no-follows: on Bluesky, only someone who isn’t here')
  const both = S.buildSocialFixture(buildFixture(PREVIEW_DID, now, { variant: 'no-follows,bluesky' }), now)
  eq(bskyFollows(both).filter((d) => d === greta.did).length, 1, 'with bluesky too, she is followed once')
})

// The default fakes as they were before P8.3 (the digests of their JSON, at
// the artboards' moment in Europe/London): the snapshot gained only
// `entryParts: []`, (P8.6) every AppView entry row `route: null`, and each
// leaderboard row its `score` (sql/025), which the digests leave out. Taken
// again when the lexicons became app.ethogram.*: only the names, the hashes of
// an address (rkeys, cids) and the order those sort in had changed, and
// `spaces` again for the at:space/ form (only the addresses and their hashes). A
// deliberate change to the default fixture updates these.
await check('the default fakes are unchanged by P8.3 and P8.6: records, snapshot (but its empty entryParts), storage, spaces, the social repos, the AppView tables (but each entry row’s null route) and views (but each leaderboard row’s score)', async () => {
  const { createHash } = await import('node:crypto')
  const h = (x) => createHash('sha256').update(JSON.stringify(x)).digest('hex').slice(0, 16)
  const WANT = {
    artboard: { records: 'f1f7a95396d47220', snapshot: '95ad4b8bfb432289', storage: 'fd75489b21ebe083', spaces: '0af36d7a3f32c12a', social: '1f24e0afa75ce196', socialSnap: '32c8a7b51ad25974', tables: '71129c5829a73600', views: 'ab73465e0e7c1ede' },
    metrics: { records: '6e07e8e162178358', snapshot: '533197fbc26c348c', storage: 'fd75489b21ebe083', spaces: 'a227176180a1a46f', social: 'cac9e1302d875423', socialSnap: '190f6b4d979367dd', tables: '8207829e77618c9d', views: 'e6752378600063ec' },
  }
  for (const [v, want] of Object.entries(WANT)) {
    const f = buildFixture(PREVIEW_DID, now, { variant: v })
    const { entryParts, ...snap } = f.snapshot
    eq(entryParts, [], `${v}: entryParts`)
    const sf = S.buildSocialFixture(f, now)
    const { entryParts: _e, ...ssnap } = sf.snapshot
    const av2 = A.buildAppView(sf, { warn: () => {} })
    // sql/026 (P8.6) gave every entry row a `route` column, null on each of
    // these: the tables are digested without it, and it is checked null.
    const entryRows = av2.tables.get('trackerapp_entry_records')
    ok(entryRows.length > 0 && entryRows.every((r) => 'route' in r && r.route === null), `${v}: every entry row's route is null`)
    // sql/032 (D-36) added three tables, for accounts that count their Bluesky
    // follows and blocks here, and a view of each over both sources: nobody
    // does by default, so each view is this app's own records, and all five
    // are left out of the digests.
    const GRAPH_TABLES = ['trackerapp_graph_settings', 'trackerapp_bsky_follow_records', 'trackerapp_bsky_block_records']
    ok(av2.tables.get(GRAPH_TABLES[0]).every((r) => !r.follows && !r.blocks), `${v}: nobody counts Bluesky's`)
    for (const t of GRAPH_TABLES.slice(1)) eq(av2.tables.get(t) || [], [], `${v}: ${t}`)
    for (const [edges, own] of [['trackerapp_follow_edges', 'trackerapp_follow_records'], ['trackerapp_block_edges', 'trackerapp_block_records']]) {
      const pairs = (rows) => rows.map((r) => `${r.did} ${r.subject_did}`).sort()
      eq(pairs(av2.views[edges]), pairs(av2.tables.get(own)), `${v}: ${edges}`)
    }
    const tables = [...av2.tables].filter(([t]) => !GRAPH_TABLES.includes(t)).map(([t, rows]) => [t, t === 'trackerapp_entry_records' ? rows.map(({ route: _r, ...rest }) => rest) : rows])
    // sql/025 gave each leaderboard row `score`, the measure it ranks by: the
    // views are digested without it, and it is checked to be that measure. So is
    // sql/036's `measure`, what its total is.
    const board = av2.views.trackerapp_challenge_leaderboard
    ok(board.length > 0 && board.every((r) => r.score === (r.rank_by === 'days_logged' ? r.days_logged : r.total)), `${v}: every leaderboard row's score is its rank_by measure`)
    // sql/033 (D-38) gave the feeds a view: the public entries, whose trackers
    // are all public here, so it is digested as nothing but checked to be those.
    eq(av2.views.trackerapp_feed_entries.map((r) => r.uri), entryRows.filter((r) => r.visibility === 'public').map((r) => r.uri), `${v}: the feeds' entries`)
    const { trackerapp_follow_edges: _fe, trackerapp_block_edges: _be, trackerapp_feed_entries: _en, trackerapp_profile_entries: pe, trackerapp_profile_trackers: pt, trackerapp_xp_leaderboard: xl, trackerapp_challenge_discovery: cd, trackerapp_challenge_standings: cs, ...olderViews } = av2.views
    // sql/038's five (D-66), left out of the digest: with nobody moderated each is the view it stands beside.
    ok(pe === av2.views.trackerapp_feed_entries && pt === av2.views.trackerapp_tracker_discovery && xl === av2.views.trackerapp_levels && cs === board, `${v}: sql/038's views are the ones they stand beside`)
    eq(cd.map((r) => r.uri), (av2.tables.get('trackerapp_challenge_records') || []).filter((r) => r.visibility === 'public').map((r) => r.uri), `${v}: Starting soon's challenges`)
    const views = { ...olderViews, trackerapp_challenge_leaderboard: board.map(({ score: _s, measure: _m, ...rest }) => rest) }
    const got = { records: h(f.records), snapshot: h(snap), storage: h(f.storage), spaces: h(buildSpaceFixture(PREVIEW_DID, now, { variant: v })), social: h(sf.repos), socialSnap: h(ssnap), tables: h(tables), views: h(views) }
    eq(got, want, `${v} (if the change to the default fixture is deliberate, update these digests)`)
  }
  ok(!base.snapshot.trackers.some((t) => (t.value.fields || []).some((f) => 'visibility' in f)), 'no column visibility in the default fixture')
})

await check('--first-load, --cold, --preload: each collection’s first read fails once, hold holds them all, only the own repo; file suffixes; the lazy screens', () => {
  const read = (collection, repo = PREVIEW_DID) => new URLSearchParams({ repo, collection, limit: '100' })
  const seen = new Set()
  const act = (params, mode, xrpc = 'com.atproto.repo.listRecords', route = '/oauth/proxy') => F.firstLoadAction(route, { xrpc, params, did: PREVIEW_DID, mode, seen })
  eq([act(read(ENTRY), 'fail'), act(read(ENTRY), 'fail'), act(read('app.ethogram.number'), 'fail')], ['fail', null, 'fail'], 'once per collection')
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
  ok(loaders > 20 && urls.length === loaders + 17, `every LOADERS screen and the seventeen other lazies (${urls.length} of ${loaders} + 17)`)
  ok(['/src/screens/create/NewTracker.jsx', '/src/screens/log/LogSheet.jsx', '/src/screens/moderation/ReportSheet.jsx', '/src/screens/tracker/workout/ImportSheet.jsx', '/src/screens/accounts/AccountsSheet.jsx', '/src/screens/library/LibrarySheet.jsx', '/src/screens/shared/WhoCanSeeSheet.jsx', '/src/screens/settings/SupportSheet.jsx', '/src/screens/you/SupporterSheet.jsx', '/src/screens/palette/Palette.jsx', '/src/screens/palette/ShortcutsSheet.jsx', '/src/screens/trackers/NewArea.jsx', '/src/screens/boards/BoardSheets.jsx', '/src/screens/moderation/ModerateSheet.jsx', '/src/screens/feedback/FeedbackSheet.jsx', '/src/screens/landing/Landing.jsx'].every((u) => urls.includes(u)), 'NewTracker, the log sheet, the report sheet, the import sheet (P8.6), Accounts (P9.1), the library sheet (P10), who can see a copy (D-35), supporting the app (D-43), a supporter badge’s sheet (D-47), the palette, the shortcuts sheet and the palette’s New area and New board (D-49), a moderator’s confirm (D-66), the feedback form (D-61), the landing')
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
      await check('a run with steps holds the other screens’ code off (holdPreloading): a toast a click raises is still up once the step settles; only the preloading and the visit counter ask for idle time', async () => {
        const page = await browser.newPage()
        await page.addInitScript(F.holdPreloading)
        await page.goto(`${origin}/`)
        const scripts = F.watchScripts(page, origin)
        try {
          await page.evaluate(() => {
            window.requestIdleCallback(() => import('/slow-screen.js'), { timeout: 100 })
            document.getElementById('stay').addEventListener('click', () => {
              const toast = document.createElement('p')
              toast.id = 'toast'
              document.body.append(toast)
              setTimeout(() => toast.remove(), 1200)
            })
          })
          await page.waitForTimeout(150)
          await page.click('#stay')
          const r = await F.settleScreen(page, scripts)
          eq([r.settled, r.screen], [true, 'home'], 'settled')
          ok(await page.evaluate(() => !!document.getElementById('toast')), 'the toast is still there')
        } finally {
          scripts.stop()
          await page.close()
        }
        const root = fileURLToPath(new URL('..', import.meta.url))
        const files = readdirSync(`${root}/src`, { recursive: true }).filter((f) => /\.jsx?$/.test(f))
        // app/visits.js asks too (D-52), only at the app's own address, which a harness run never is.
        eq(files.filter((f) => readFileSync(`${root}/src/${f}`, 'utf8').includes('requestIdleCallback(')).sort(), ['app/screens.jsx', 'app/visits.js'], 'who asks for idle time')
        ok(/if \(opts\.steps\.length && !opts\.motion && !opts\.ahead\) await context\.addInitScript\(holdPreloading\)/.test(readFileSync(`${root}/scripts/preview/shoot.mjs`, 'utf8')), 'shoot.mjs holds it for steps, unless --ahead asks for the screens')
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
  for (const r of others.flatMap(([, cols]) => [...(cols['app.ethogram.like'] || []), ...(cols['app.ethogram.comment'] || [])])) ok(uris.has(r.value.subject), `${r.uri} -> ${r.value.subject}`)
  for (const r of others.flatMap(([, cols]) => cols['app.ethogram.challengeParticipant'] || [])) ok(uris.has(r.value.tracker), `${r.uri} -> ${r.value.tracker}`)
  // Mira's evening and Tomas's 09:15 follow haven't happened; Jonas's morning has.
  const mira = (sf.repos[MIRA][ENTRY] || []).filter((e) => e.value.date === '2026-10-18')
  eq(mira.length, 0, "Mira's evening")
  ok(sf.repos[did('jonas')][ENTRY].some((e) => e.value.date === '2026-10-18'), "Jonas's morning")
  ok((sf.repos[did('tomas')]['app.ethogram.follow'] || []).some((f) => f.value.subject === PREVIEW_DID), "Tomas's follow (09:15) is there by noon")
  const early = S.buildSocialFixture(buildFixture(PREVIEW_DID, new Date('2026-10-18T09:00')), new Date('2026-10-18T09:00'))
  ok(!(early.repos[did('tomas')]['app.ethogram.follow'] || []).some((f) => f.value.subject === PREVIEW_DID), '… and not at 09:00')
})

await check('deterministic: the same moment gives the same fixture and the same tables', () => {
  const again = S.buildSocialFixture(buildFixture(PREVIEW_DID, now), now)
  eq(JSON.stringify(again.repos) === JSON.stringify(social.repos), true, 'repos')
  const av2 = A.buildAppView(again)
  eq(JSON.stringify([...av2.tables]) === JSON.stringify([...av.tables]), true, 'tables')
  eq(JSON.stringify(av2.views) === JSON.stringify(av.views), true, 'views')
  // routes (P8.6) works its tracks out once per process (a cache): a fresh
  // process builds the same records, snapshot, spaces and people.
  const digest = `const F = await import(${JSON.stringify(new URL('./preview/fixture.mjs', import.meta.url).href)}); const S = await import(${JSON.stringify(new URL('./preview/socialFixture.mjs', import.meta.url).href)}); const { createHash } = await import('node:crypto'); const now = new Date(F.ARTBOARD_NOW); const f = F.buildFixture(F.PREVIEW_DID, now, { variant: 'routes', spacesMode: 'on' }); process.stdout.write(createHash('sha256').update(JSON.stringify([f.records, f.snapshot, F.buildSpaceFixture(F.PREVIEW_DID, now, { variant: 'routes' }), S.buildSocialFixture(f, now).repos])).digest('hex'))`
  const fresh = spawnSync(process.execPath, ['--input-type=module', '-e', digest], { encoding: 'utf8' })
  const { createHash } = nodeCrypto
  const f = buildFixture(PREVIEW_DID, now, { variant: 'routes', spacesMode: 'on' })
  eq(fresh.stdout, createHash('sha256').update(JSON.stringify([f.records, f.snapshot, buildSpaceFixture(PREVIEW_DID, now, { variant: 'routes' }), S.buildSocialFixture(f, now).repos])).digest('hex'), `routes, in a fresh process ${fresh.stderr}`)
})

await check('the two searches run by themselves, as the iOS app’s exporter runs them', () => {
  const text = readFileSync(new URL('./preview/shoot.mjs', import.meta.url), 'utf8')
  const block = (from, to) => text.slice(text.indexOf(from), text.indexOf(to))
  const { books, films } = new Function(`${block('const FAKE_BOOKS = [', '// Wikidata\'s films as the harness')}${block('const FAKE_FILMS = [', '// A believable empty answer')}return { books: fakeBookSearch, films: fakeFilmSearch }`)()
  eq([books('clarke').books.map((b) => b.title), films('mwapi:search "arrival"').results.bindings.length], [['Piranesi', 'Jonathan Strange & Mr Norrell', 'The Ladies of Grace Adieu'], 3])
})

await check('--pictures: each picture at the addresses its server knows, flat and the same at any size, and nowhere else', async () => {
  const P = await import('./preview/pictures.mjs')
  const { OWN_BSKY_PDS, makeSocialNet: netOf } = await import('./preview/socialNet.mjs')
  const f = buildFixture(PREVIEW_DID, now, { variant: 'library' })
  const people = S.buildSocialFixture(f, now)
  P.addPictures(f, people)
  const miraDid = [...people.directory.values()].find((p) => p.key === 'mira').did
  const answer = P.makePictures({ faces: true, did: f.did, recordsOf: (did) => Object.values(people.repos[did] || {}) })
  const at = (url) => answer(new URL(url))?.status ?? null
  const book = f.records['buzz.bookhive.book'].find((r) => r.value.title === 'Piranesi').value
  const own = people.repos[miraDid]['app.ethogram.profile'][0].value.avatar.ref.$link
  const cover = book.cover.ref.$link
  const face = P.faceOf(f.did)
  eq(f.snapshot.profile.value.avatar.ref.$link, face.split('/').pop(), 'Alex’s own is the one imported from Bluesky')
  eq([face, face.replace('/avatar/', '/avatar_thumbnail/'), `https://cdn.bsky.app/img/feed_thumbnail/plain/${f.did}/${cover}`].map(at), [200, 200, 200])
  eq([`${OWN_BSKY_PDS}/xrpc/com.atproto.sync.getBlob?did=${f.did}&cid=${cover}`, `${S.SOCIAL_PDS}/xrpc/com.atproto.sync.getBlob?did=${miraDid}&cid=${own}`].map(at), [200, 200], 'the whole file, on its owner’s host')
  eq(
    [face.replace('/avatar/', '/avatar_small/'), face.replace(f.did, miraDid), `https://cdn.bsky.app/img/feed_thumbnail/plain/${miraDid}/${cover}`, `${S.SOCIAL_PDS}/xrpc/com.atproto.sync.getBlob?did=${f.did}&cid=${cover}`, 'https://i.gr-assets.com/nobody.jpg'].map(at),
    [400, 400, 400, 400, 404],
    'a size it hasn’t, another’s picture, another host: wrong',
  )
  const { thumbnail, cover: whole } = P.coverOf(3)
  eq([thumbnail, whole, thumbnail.replace('_SY75_', '_SY800_'), thumbnail.replace('_SY75_', '_SY90_')].map(at), [200, 200, 200, 404], 'the catalogue’s own')
  const colour = (url) => answer(new URL(url)).body.toString('latin1').split('PLTE')[1].slice(0, 3)
  ok(colour(face) === colour(face.replace('/avatar/', '/avatar_thumbnail/')), 'a shot is the same whichever size drew it')
  eq(P.makePictures()(new URL(face)), null, 'off, nothing but the catalogue is answered')
  const view = async (faceOf) => JSON.parse(netOf({ directory: people.directory, repos: people.repos, did: f.did, faceOf }).handle(new URL(`https://public.api.bsky.app/xrpc/app.bsky.actor.getProfile?actor=${miraDid}`), 'fetch').body).avatar
  eq([await view(P.faceOf), await view(null)], [P.faceOf(miraDid), undefined])
})

console.log(`\ncheck-preview-social: ${passed} passed${gaps ? `, ${gaps} known gap(s) against the artboards (README "Known gaps")` : ''}${failed ? `, ${failed} failed` : ''}`)
process.exit(failed ? 1 : 0)
