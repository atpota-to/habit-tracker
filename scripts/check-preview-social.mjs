#!/usr/bin/env node
/**
 * check-preview-social — the harness's --social fakes (scripts/preview/):
 * the social fixture's artboard figures (D1, D11, DD5, D12, D13, D15), the
 * fake AppView's PostgREST answers through the real supabase-js query
 * builder (@supabase/postgrest-js, the client src/services/supabase.js
 * wraps), the SQL views it works out (levels, the challenge board,
 * discovery, referrals), the other hosts (Bluesky AppView, PLC, PDS), the
 * target shortcuts, the run-wide flags, and determinism.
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

const { ARTBOARD_NOW, PREVIEW_DID, buildFixture } = await import('./preview/fixture.mjs')
const S = await import('./preview/socialFixture.mjs')
const A = await import('./preview/appview.mjs')
const { makeSocialNet } = await import('./preview/socialNet.mjs')
const F = await import('./preview/flags.mjs')
const { deriveLeveling, levelingFromXp } = await import('../src/utils/leveling.js')
const { joinedCount } = await import('../src/utils/groups.js')
const { PostgrestClient } = await import('@supabase/postgrest-js')

let failed = 0
let passed = 0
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

const now = new Date(ARTBOARD_NOW)
const base = buildFixture(PREVIEW_DID, now)
const social = S.buildSocialFixture(base, now)
const av = A.buildAppView(social)
const did = (key) => social.byKey.get(key).did
const MIRA = did('mira')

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

// ------------------------------------------------------------- the fixture

await check('Alex: the AppView level is the local derivation (4160, Level 9 Committed, D16)', () => {
  const row = av.views.trackerapp_levels.find((r) => r.did === PREVIEW_DID)
  const local = deriveLeveling(base.snapshot).xp
  eq(row.xp, local, 'xp')
  eq(local, 4160, 'local xp')
  eq(levelingFromXp(row.xp).level, 9, 'level')
  eq(row.referrals, 0, 'referrals (no XP the artboard does not show)')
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

await check('an invite-only board counts only its list (sql/020): Sunday long runs', () => {
  const sundays = social.challenges.find((c) => c.value.name === 'Sunday long runs')
  const rows = av.views.trackerapp_challenge_leaderboard.filter((r) => r.challenge_uri === sundays.uri)
  ok(rows.length >= 2 && rows.every((r) => sundays.value.allowlist.includes(r.participant_did)), `rows ${rows.length}`)
  ok(!av.views.trackerapp_tracker_discovery.some((r) => r.uri === sundays.uri), 'not in discovery')
})

await check('Mira (D15): 212 followers, 180 following, Level 14 Dedicated, a supporter, her own bio', async () => {
  const followers = await from('trackerapp_follow_records').select('*', { count: 'exact', head: true }).eq('subject_did', MIRA)
  const following = await from('trackerapp_follow_records').select('*', { count: 'exact', head: true }).eq('did', MIRA)
  eq([followers.count, following.count, followers.data], [212, 180, null])
  const { data } = await from('trackerapp_levels').select('did,handle,xp,equipped_badge').eq('did', MIRA).maybeSingle()
  const lv = levelingFromXp(data.xp)
  eq([lv.level, lv.title, data.equipped_badge], [14, 'Dedicated', 'onFire'])
  const sup = await from('trackerapp_supporters').select('did').eq('status', 'active').in('did', [MIRA, did('jonas'), PREVIEW_DID])
  eq(sup.data.map((r) => r.did), [MIRA], 'active supporters (Jonas cancelled)')
  const profile = social.repos[MIRA]['to.atpota.tracker.profile'][0].value
  eq(profile.description, 'Runner, slow gardener, reads on the bus.')
})

await check('Mira this week (D15): Run 32.1 km, Reading 5h 05m, the chard note last, Sleep averaging 7h 20m', () => {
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

await check("Mira's lead: 3 likes, Sam's reply (D11, DD5)", async () => {
  const lead = social.repos[MIRA]['to.atpota.tracker.entry'].find((e) => e.value.date === '2026-10-18' && e.value.value === 84)
  const likes = await from('trackerapp_like_records').select('did').eq('subject', lead.uri)
  const replies = await from('trackerapp_comment_records').select('uri,did,handle,text,created_at,indexed_at').eq('visibility', 'public').eq('subject', lead.uri).order('indexed_at', { ascending: true })
  eq(likes.data.length, 3, 'likes')
  eq(replies.data.map((c) => [c.handle, c.text]), [['samlee.bsky.social', 'Dry at last. Same loop tomorrow?']])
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

await check("Alex's notifications: a like, a reply, a follow, an invite, joins; 5 new since last night, over several days", async () => {
  const { data } = await from('trackerapp_notifications').select('*').eq('recipient_did', PREVIEW_DID).order('indexed_at', { ascending: false }).limit(50)
  const types = new Set(data.map((n) => n.type))
  for (const t of ['like', 'comment', 'follow', 'challenge_invite', 'challenge_join']) ok(types.has(t), `has ${t}`)
  const fresh = data.filter((n) => Date.parse(n.indexed_at) > social.notifSeen)
  eq(fresh.length, 5, 'new')
  ok(data.length > fresh.length, 'some read')
  ok(new Set(data.map((n) => n.indexed_at.slice(0, 10))).size >= 4, 'several days')
  ok(data.every((n) => n.actor_did !== PREVIEW_DID), 'no self-notifications')
  eq(data.find((n) => n.type === 'challenge_invite').record, { name: 'Sunday long runs' })
})

await check('a block-free graph (only Alex’s own two blocks are indexed)', async () => {
  const { data } = await from('trackerapp_block_records').select('did,subject_did').or(`did.eq.${PREVIEW_DID},subject_did.eq.${PREVIEW_DID}`)
  eq(data.length, 2)
  eq(av.tables.get('trackerapp_block_records').length, 2)
})

await check('discovery: public, not archived, save counts, nobody’s unlisted copies', async () => {
  const { data } = await from('trackerapp_tracker_discovery').select('uri,did,handle,kind,name,description,icon,unit,save_count,created_at,record').order('save_count', { ascending: false }).order('created_at', { ascending: false }).limit(60)
  ok(data.every((r) => r.record.visibility === 'public'), 'all public')
  eq([data[0].handle, data[0].name, data[0].save_count], ['jonasberg.bsky.social', 'Run', 31])
  const time = await from('trackerapp_tracker_discovery').select('name').eq('kind', 'time').ilike('name', '%read%')
  eq(time.data.map((r) => r.name).sort(), ['Reading', 'Reading', 'Reading'])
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
})

await check('deterministic: the same moment gives the same fixture and the same tables', () => {
  const again = S.buildSocialFixture(buildFixture(PREVIEW_DID, now), now)
  eq(JSON.stringify(again.repos) === JSON.stringify(social.repos), true, 'repos')
  const av2 = A.buildAppView(again)
  eq(JSON.stringify([...av2.tables]) === JSON.stringify([...av.tables]), true, 'tables')
  eq(JSON.stringify(av2.views) === JSON.stringify(av.views), true, 'views')
})

console.log(`\ncheck-preview-social: ${passed} passed${failed ? `, ${failed} failed` : ''}`)
process.exit(failed ? 1 : 0)
