#!/usr/bin/env node
/**
 * check-link-previews — asserts what a pasted link shows (D-44, docs/OG.md):
 *
 *   utils/pagePreview.js  which card an address gets (a profile, a tracker,
 *                         a challenge, an entry, a group, an invite to the
 *                         app, a challenge or a group, the updates, the
 *                         feedback board and what is on it, the legal pages
 *                         and Create an account; the home card for
 *                         everything else: an editor, a log, a space, an
 *                         address that is none); the cards' words from the
 *                         fixture; that a preview is a broadcast surface (a
 *                         tracker off its owner's profile, an entry moved off
 *                         it, a record in a space, a column that isn't public
 *                         never reach a card); a share link's card
 *   friends/share.js      Share on a profile gives the profile's own address,
 *                         whose card has their trackers
 *   utils/shareText.js    the other links the app gives (a check-in, a chart,
 *                         a board, a challenge) open a page with its own
 *                         card; none goes through /s
 *   og/read.js            the reads over a fake network: only hosts that may
 *                         be asked, no redirect followed (one hop for a
 *                         picture), a size and a time; a failed read is
 *                         never read as none (`settled`); a face only when
 *                         it is a JPEG or a PNG; the feedback board's top
 *                         and one piece of it (D-61), by the word of its
 *                         owner and moderators alone
 *   og/tags.js            the address a rewrite hands over, a page's tags,
 *                         the shell wearing them (a stranger's words escaped)
 *   api/og.js             a page's card as a PNG, how long each is kept, the
 *                         home card byte for byte where nothing is public,
 *                         a card with no emoji when they can't be fetched
 *   api/page.js           the shell with a page's tags; the bare page when
 *                         the shell can't be read
 *   vercel.json           which addresses go to api/page.js, for which
 *                         readers; index.html's default tags
 *
 * Runs against the preview fixture (scripts/preview/fixture.mjs, Alex
 * Rivera's week) and the harness's fake AppView, Bluesky and repos, at the
 * artboards' moment, in the zone and locale an edge function runs in (UTC,
 * en-US): the cards' words must not lean on either.
 *
 *   node scripts/check-link-previews.mjs     → exits 0, prints a line per check
 */
import { spawnSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'

if (process.env.CHECK_PREVIEWS_CHILD !== '1') {
  const r = spawnSync(process.execPath, [fileURLToPath(import.meta.url), ...process.argv.slice(2)], {
    stdio: 'inherit',
    env: { ...process.env, CHECK_PREVIEWS_CHILD: '1', TZ: 'UTC', LC_ALL: 'en_US.UTF-8', LANG: 'en_US.UTF-8' },
  })
  process.exit(r.status ?? 1)
}

const { readFileSync, writeFileSync } = await import('node:fs')
const { buildFixture, ARTBOARD_NOW, PREVIEW_DID } = await import('./preview/fixture.mjs')
const S = await import('./preview/socialFixture.mjs')
const A = await import('./preview/appview.mjs')
const { makeSocialNet } = await import('./preview/socialNet.mjs')
const { buildModeration, parseMarks } = await import('./preview/moderation.mjs')
const FB = await import('./preview/feedback.mjs')
const { FEEDBACK_INDEX_URL, FEEDBACK_OWNER_DID, FEEDBACK_RECORDS_URL, FEEDBACK_SPACE_DEFAULTS, USERINPUT } = await import('../src/constants/feedback.js')
const P = await import('../src/utils/pagePreview.js')
const { cardFor, mayAsk, drawable } = await import('../og/read.js')
const Tags = await import('../og/tags.js')
const L = await import('../src/utils/inviteLink.js')
const { APP_NAME, APP_DESCRIPTION, APP_TAGLINE, APP_ORIGIN } = await import('../src/constants/app.js')

let failed = 0
let passed = 0
async function check(name, fn) {
  try {
    await fn()
    passed++
    console.log(`ok    ${name}`)
  } catch (e) {
    failed++
    console.log(`FAIL  ${name}\n      ${e.message}`)
  }
}
function eq(a, b, msg = '') {
  const x = JSON.stringify(a)
  const y = JSON.stringify(b)
  if (x !== y) throw new Error(`${msg ? `${msg}: ` : ''}expected ${y}, got ${x}`)
}
function ok(cond, msg) {
  if (!cond) throw new Error(msg)
}
const repo = (rel) => readFileSync(new URL(rel, import.meta.url), 'utf8')

/* ------------------------------------------------------------- the fixture */

const NS = 'app.ethogram'
const now = new Date(ARTBOARD_NOW)
const base = buildFixture(PREVIEW_DID, now)
const social = S.buildSocialFixture(base, now)
const mine = (coll, name) => base.records[`${NS}.${coll}`].find((r) => r.value.name === name)
const rkeyOf = (r) => r.uri.split('/').pop()
const H = base.handle
const MIRA = social.byKey.get('mira')
const JONAS = social.byKey.get('jonas')
const SAM = social.byKey.get('sam')
const entryOf = (t) => base.records[`${NS}.entry`].filter((e) => e.value.tracker === t.uri).sort((a, b) => (a.value.date < b.value.date ? 1 : -1))[0]
const pageOf = (coll, name, tail = '') => `/profile/${H}/${NS}.${coll}/${rkeyOf(mine(coll, name))}${tail}`
const activity = (coll, name) => `/activity/${PREVIEW_DID}/${rkeyOf(entryOf(mine(coll, name)))}`
const AUTUMN = base.records[`${NS}.challenge`].find((c) => c.value.name === 'Autumn kilometres')
const SPACE = `at:space/${PREVIEW_DID}/${NS}.personal/self`

// Two groups (one that asked to be found, one that didn't) and an account
// whose DID document names a host that may not be asked.
const GROUP = { did: 'did:plc:preview7group7longrun', handle: 'longrun.groups.sample.org' }
const QUIET = { did: 'did:plc:preview7group7quiet', handle: 'quiet.groups.sample.org' }
const BADHOST = { did: 'did:plc:preview7badhost', handle: 'badhost.sample.org' }
for (const g of [GROUP, QUIET, BADHOST]) social.directory.set(g.did, { key: g.did, did: g.did, handle: g.handle, displayName: '', description: '' })
social.repos[GROUP.did] = { 'org.atgrp.declaration': [{ uri: `at://${GROUP.did}/org.atgrp.declaration/self`, cid: 'bafy', value: { $type: 'org.atgrp.declaration' } }] }
social.repos[QUIET.did] = {}

const APP = 'https://app.test'
const INDEX = 'https://index.sample.org'
const ENV = { VITE_SUPABASE_URL: `${INDEX}${A.APPVIEW_PATH}`, VITE_SUPABASE_ANON_KEY: A.APPVIEW_ANON_KEY }
const FACE = readFileSync(new URL('../brand/avatar/avatar-400.png', import.meta.url))
// The first bytes of a WebP, which no card draws, and where the fixture's own account's face is.
const WEBP = Buffer.concat([Buffer.from('RIFF'), Buffer.from([0x24, 0, 0, 0]), Buffer.from('WEBPVP8 '), Buffer.alloc(24)])
const OWN_FACE = `https://cdn.sample.org/img/avatar/plain/${PREVIEW_DID}/bafkreisampleface`
const EMOJI = '<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 36 36"><circle cx="18" cy="18" r="16"/></svg>'
const SHELL = repo('../index.html')
const json = (body, status = 200, headers = {}) => new Response(JSON.stringify(body), { status, headers: { 'content-type': 'application/json', ...headers } })

/**
 * The network a card is read from. `appview`: null, or 'error' | 'empty'
 * (appview.mjs); `pds`: socialNet.mjs's failing host; `emoji: false` for an
 * emoji host that can't be reached; `first(url, init)` answers before the
 * fakes do; `moderation` what moderators have done (preview/moderation.mjs).
 * `asked` lists every request as `host/path`.
 */
function network({ appview = null, pds = null, emoji = true, shell = true, first = null, moderation = null } = {}) {
  const av = A.buildAppView(social, { warn: () => {}, mode: appview, moderation })
  const net = makeSocialNet({ directory: social.directory, repos: social.repos, did: PREVIEW_DID, counts: av.followCounts, pds })
  const asked = []
  const fetch = async (u, init = {}) => {
    const href = String(u?.url ?? u)
    if (href.startsWith('file:')) return new Response(readFileSync(new URL(href)))
    const url = new URL(href)
    asked.push(`${url.host}${url.pathname}`)
    const early = first ? await first(url, init) : undefined
    if (early) return early
    if (url.host === 'cdn.jsdelivr.net') {
      if (!emoji) throw new TypeError('fetch failed')
      return new Response(EMOJI, { headers: { 'content-type': 'image/svg+xml' } })
    }
    if (href === `${APP}/index.html`) return shell ? new Response(SHELL, { headers: { 'content-type': 'text/html' } }) : new Response('Sign in', { status: 401 })
    if (url.host === 'cdn.sample.org') {
      // As Bluesky's picture host answers: a WebP, whatever is accepted, unless the address ends in a format.
      if (url.pathname.startsWith('/img/avatar/plain/')) {
        return url.pathname.endsWith('@jpeg') ? new Response(FACE, { headers: { 'content-type': 'image/jpeg' } }) : new Response(WEBP, { headers: { 'content-type': 'image/webp' } })
      }
      if (url.pathname.endsWith('.jpg')) return new Response(FACE, { headers: { 'content-type': 'image/jpeg' } })
      if (url.pathname.endsWith('.moved')) return new Response(null, { status: 302, headers: { location: url.searchParams.get('to') } })
      return new Response('<html>not a picture</html>', { headers: { 'content-type': 'image/jpeg' } })
    }
    // An account whose document names a host that may not be asked.
    if (url.host === 'plc.directory' && decodeURIComponent(url.pathname) === `/${BADHOST.did}`) {
      return json({ id: BADHOST.did, alsoKnownAs: [`at://${BADHOST.handle}`], service: [{ id: '#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint: 'https://127.0.0.1' }] })
    }
    let res
    if (url.origin === INDEX) {
      const headers = {}
      new Headers(init.headers || {}).forEach((v, k) => (headers[k] = v))
      res = av.handle({ method: init.method || 'GET', url, headers })
    } else res = net.handle(url, 'fetch')
    // Faces on Bluesky: Mira's a picture, Jonas's not one, Sam's somewhere that may not be asked,
    // and the account's own at the address Bluesky gives a face now, with no format at its end.
    if (res && url.pathname.endsWith('app.bsky.actor.getProfile')) {
      const who = url.searchParams.get('actor')
      const avatar = who === MIRA.did ? 'https://cdn.sample.org/img/mira.jpg' : who === JONAS.did ? 'https://cdn.sample.org/img/jonas.html' : who === SAM.did ? 'http://cdn.sample.org/img/sam.jpg' : who === PREVIEW_DID ? OWN_FACE : null
      if (avatar) res = { ...res, body: JSON.stringify({ ...JSON.parse(res.body), avatar }) }
    }
    if (!res) return json({}, 404)
    return new Response(res.status === 204 ? null : res.body, { status: res.status, headers: { 'content-type': res.contentType, ...res.headers } })
  }
  return { fetch, asked }
}

/**
 * The same network with the feedback board on it (preview/feedback.mjs):
 * `fb` the board's records, which a check may add to, `net` what to read
 * from, `asked` every request as its whole address. `first` answers before
 * the board's fakes do.
 */
function feedbackNetwork(mode = 'open', { first = null, ...rest } = {}) {
  const fb = FB.buildFeedbackFixture(base, now, mode)
  const own = (collection) => fb.own.filter((r) => r.collection === collection).map((r) => ({ uri: `at://${PREVIEW_DID}/${collection}/${r.rkey}`, cid: 'bafy', value: r.value }))
  const fakes = FB.makeFeedbackNet({ fb, liveRepo: { list: own }, did: PREVIEW_DID, under: { handle: () => null, held: () => false } })
  const asked = []
  const net = network({
    ...rest,
    first: async (url, init) => {
      asked.push(url.href)
      const early = first ? await first(url, init) : undefined
      if (early) return early
      const q = url.searchParams
      // The sample account's own feedback, on its own host.
      if (q.get('repo') === PREVIEW_DID && String(q.get('collection')).startsWith('app.userinput.') && url.host !== new URL(FEEDBACK_RECORDS_URL).host) {
        const row = own(q.get('collection')).find((r) => r.uri.endsWith(`/${q.get('rkey')}`))
        return row ? json(row) : json({ error: 'RecordNotFound' }, 400)
      }
      const res = fakes.handle(url, 'fetch')
      return res ? new Response(res.body, { status: res.status, headers: { 'content-type': res.contentType } }) : undefined
    },
  })
  return { fb, net, asked, page: (id) => FB.feedbackPath(fb, id), person: (key) => FB.FEEDBACK_PEOPLE.find((p) => p.key === key) }
}

const read = (address, net = network(), opts = {}) => cardFor(address, { now, fetch: net.fetch, env: ENV, ...opts })
// Every word a card carries.
const wordsOf = (card) => JSON.stringify(card)
const HOME = JSON.stringify(P.homeCard())
const isHome = (got) => JSON.stringify(got.card) === HOME

/* --------------------------------------------------------------- addresses */

await check('previewTarget: the pages a visitor can open get their card', () => {
  const kind = (a) => P.previewTarget(a).kind
  eq(P.previewTarget('/profile/alex.sample.org'), { kind: 'profile', actor: 'alex.sample.org' })
  eq(kind('/profile/alex.sample.org/followers'), 'profile', 'a profile’s tab')
  eq(P.previewTarget(`/profile/${PREVIEW_DID}/${NS}.number/3abc`), { kind: 'tracker', actor: PREVIEW_DID, substrate: 'number', collection: `${NS}.number`, rkey: '3abc' })
  eq(kind(`/profile/alex.sample.org/${NS}.dataset/3abc/history`), 'tracker', 'its history')
  for (const s of ['number', 'time', 'list', 'dataset', 'game', 'project']) eq(kind(`/profile/alex.sample.org/${NS}.${s}/3abc`), 'tracker', s)
  eq(P.previewTarget(`/challenge/${PREVIEW_DID}/3abc`), { kind: 'challenge', actor: PREVIEW_DID, rkey: '3abc' })
  eq(kind(`/profile/alex.sample.org/${NS}.challenge/3abc`), 'challenge', 'a challenge’s permalink')
  eq(P.previewTarget(`/activity/${PREVIEW_DID}/3abc`), { kind: 'entry', actor: PREVIEW_DID, rkey: '3abc' })
  eq(kind(`/profile/alex.sample.org/${NS}.entry/3abc`), 'entry', 'an entry’s permalink')
  eq(P.previewTarget('/friends/groups?group=longrun.sample.org'), { kind: 'group', actor: 'longrun.sample.org' })
  eq(kind(`/friends/groups?group=${encodeURIComponent(GROUP.did)}`), 'group', 'a group by its DID')
  eq(kind(`/profile/alex.sample.org/${NS}.folder/3abc`), 'profile', 'someone’s area opens their profile')
  eq(kind('/profile/alex.sample.org?ref=mira.sample.org'), 'profile', 'a referral code changes nothing')
  eq(kind('profile/alex.sample.org'), 'profile', 'with or without its first slash')
  eq(P.previewTarget('/feedback'), { kind: 'feedback' })
  eq(P.previewTarget('/feedback?tab=new&kind=bug'), { kind: 'feedback' }, 'the board, whatever it is showing')
  eq(P.previewTarget(`/feedback/${encodeURIComponent(PREVIEW_DID)}/3abc`), { kind: 'feedbackItem', actor: PREVIEW_DID, rkey: '3abc' })
  for (const page of ['/privacy', '/terms', '/contact', '/create-account', '/community']) eq(P.previewTarget(page), { kind: 'plain', page })
  const nav = repo('../src/app/nav.js')
  ok(/FEEDBACK_PATH = '\/feedback'/.test(nav), 'the board’s address is the app’s')
})

await check('previewTarget: everything else gets the home card', () => {
  for (const a of [
    '/', '', '/trackers', '/settings', '/settings/delete-account', '/profile', '/profile/edit', '/sign-in', '/notifications', '/friends', '/friends/groups',
    `/profile/alex.sample.org/${NS}.number/3abc/edit`,
    `/profile/alex.sample.org/${NS}.number/3abc/edit/goal`,
    `/profile/alex.sample.org/${NS}.number/3abc/log`,
    `/profile/alex.sample.org/${NS}.preferences/self`,
    `/profile/alex.sample.org/com.example.thing/3abc`,
    `/space/${PREVIEW_DID}/${NS}.personal/self/${PREVIEW_DID}/${NS}.number/3abc`,
    `/friends/groups?group=${encodeURIComponent(`${SPACE}`)}`,
    '/friends/groups/members?group=longrun.sample.org',
    '/friends/groups/requests?group=longrun.sample.org',
    `/friends/groups?group=${encodeURIComponent(`at:space/${PREVIEW_DID}/${NS}.group/3abc`)}`,
    `/feedback/${PREVIEW_DID}`, `/feedback/${PREVIEW_DID}/3abc/edit`, '/privacy/x', '/create-account/x', '/leaderboard', '/achievements',
    '/check-in/evening', '/trackers/new', '//evil.sample.org/profile/x', 'https://evil.sample.org/profile/x',
  ]) {
    eq(P.previewTarget(a).kind, 'home', a)
  }
})

await check('an invite’s address: who invites, and to what (D-78)', () => {
  const challenge = { kind: 'challenge', actor: PREVIEW_DID, rkey: '3abc' }
  const group = { kind: 'group', actor: 'longrun.sample.org' }
  eq(L.invitePath({ ref: '@alex.sample.org' }), '/invite/alex.sample.org')
  eq(L.invitePath({ ref: 'alex.sample.org', to: challenge }), `/invite/alex.sample.org/challenge/${PREVIEW_DID}/3abc`, 'a DID as it reads')
  eq(L.invitePath({ ref: PREVIEW_DID, to: group }), `/invite/${PREVIEW_DID}/group/longrun.sample.org`)
  for (const ref of ['', null, 'nobody', 'a/b.c', 'x y.z', '..', 'did:plc:']) eq(L.invitePath({ ref }), null, `no invite from ${JSON.stringify(ref)}`)
  // A private group and its challenges have no address anyone may be given: the invite is to the app.
  for (const actor of [SPACE, `at:space/${PREVIEW_DID}/${NS}.group/3abc`, 'a/b', '']) eq(L.invitePath({ ref: 'alex.sample.org', to: { kind: 'group', actor } }), '/invite/alex.sample.org', `never ${actor}`)
  for (const [to, opens] of [[null, '/'], [challenge, `/challenge/${encodeURIComponent(PREVIEW_DID)}/3abc`], [group, '/friends/groups?group=longrun.sample.org']]) {
    const address = L.invitePath({ ref: 'alex.sample.org', to })
    eq(L.readInvitePath(address), { ref: 'alex.sample.org', to, path: decodeURIComponent(opens) }, 'read back, and what it opens')
    eq(P.previewTarget(address), { kind: 'invite', actor: 'alex.sample.org', to }, 'and its card')
    if (to) eq({ ...P.previewTarget(opens) }, to, 'which is that page’s own')
  }
  eq(P.previewTarget(`/invite/alex.sample.org/challenge/${PREVIEW_DID}`), { kind: 'invite', actor: 'alex.sample.org', to: null }, 'a part that reads as nothing is left out')
  for (const a of ['/invite', '/invite/', '/invite/nobody', '/invited/alex.sample.org', '/invite/%E0%A4%A/group/x']) {
    eq(L.readInvitePath(a), null, a)
    eq(P.previewTarget(a).kind, 'home', `${a}: the home card`)
  }
  eq(L.readInvitePath('/invite/alex.sample.org/group//evil.sample.org').path, '/', 'nothing but the app’s own pages is opened')
})

await check('canonicalPath: the address less everything but a group', () => {
  eq(P.canonicalPath('/profile/alex.sample.org?ref=mira.sample.org&x=1#top'), '/profile/alex.sample.org')
  eq(P.canonicalPath('/friends/groups?ref=x&group=longrun.sample.org'), '/friends/groups?group=longrun.sample.org')
  eq(P.canonicalPath(`/friends/groups?group=${encodeURIComponent(SPACE)}`), '/friends/groups', 'never a space')
  eq(P.canonicalPath(''), '/')
  eq(['/', '/updates/', '/feedback/', '/feedback'].map((a) => P.canonicalPath(a)), ['/', '/updates', '/feedback', '/feedback'], 'no slash at the end')
})

/* ------------------------------------------------------------------- words */

await check('Share on a profile gives the profile’s own address, so its card is the page’s', async () => {
  const { profileLink } = await import('../src/screens/friends/share.js')
  eq(profileLink({ did: PREVIEW_DID, handle: H }), `/profile/${H}`, 'the handle and nothing after it')
  eq(profileLink({ did: PREVIEW_DID }), `/profile/${encodeURIComponent(PREVIEW_DID)}`, 'the DID where there is no handle')
  for (const link of [profileLink({ did: PREVIEW_DID, handle: H }), profileLink({ did: PREVIEW_DID })]) {
    const got = await read(link)
    eq([got.settled, got.card.kind, got.card.tiles.length], [true, 'profile', 4], `${link}: their trackers are on it`)
  }
})

await check('every other link the app gives is a page’s own address too, with that page’s card', async () => {
  const T = await import('../src/utils/shareText.js')
  const session = { did: PREVIEW_DID, handle: H }
  const run = mine('number', 'Run')
  const links = {
    checkin: [T.checkinSummaryPayload({ name: 'Evening check-in', answers: [{ tracker: run, text: '5.9 km' }], session }).link, 'profile'],
    chart: [T.widgetSharePayload({ heading: 'Run', headline: { value: '14.1', unit: 'km' }, tracker: run, session }).link, 'tracker'],
    board: [T.reportSharePayload({ title: 'Weekly review', widgetCount: 3, session }).link, 'profile'],
  }
  // An invite says who is asking in its address, and has a card of its own (D-78).
  for (const p of [T.challengeInvitePayload({ challenge: AUTUMN, session }), T.referralInvitePayload({ session })]) {
    const url = new URL(p.link, 'https://app.test')
    ok(url.pathname.startsWith(`/invite/${H}`) && !url.search, `${p.link}: who is asking, and nothing else`)
    eq(new URL(p.ogImageUrl, 'https://app.test').searchParams.get('path'), url.pathname, 'the post’s picture is the link’s card')
    eq((await read(p.link)).card.kind, 'invite')
  }
  for (const [what, [link, kind]] of Object.entries(links)) {
    const url = new URL(link, 'https://app.test')
    eq([...url.searchParams], [['ref', H]], `${what}: the referral code and nothing else`)
    ok(url.pathname !== '/s', `${what}: not through /s`)
    const got = await read(link)
    eq([got.settled, got.card.kind], [true, kind], `${what}: ${link}`)
  }
})

await check('a profile: who they are, and their public trackers as tiles', async () => {
  const net = network()
  const got = await read(`/profile/${H}`, net)
  eq([got.settled, got.card.kind, got.card.layout], [true, 'profile', 'tiles'])
  eq(got.card.meta, { title: 'Alex Rivera (@alexrivera.bsky.social)', description: 'Runs before work, lifts after it, gardens badly at weekends.' })
  eq([got.card.panel.title, got.card.panel.sub, got.card.panel.chip], ['Alex Rivera', '@alexrivera.bsky.social', 'Level 8 · Committed'])
  eq(got.card.tiles.length, 4, 'four tiles at most')
  ok(got.card.tiles.every((t) => t.title && t.emoji && t.color), 'each with its name, emoji and colour')
  eq(mine('number', 'Mood').value.visibility, 'unlisted', 'the fixture’s Mood is off the profile')
  const all = await read(`/profile/${H}`, net, { depth: 'words' })
  ok(!wordsOf(got.card).includes('Mood') && !wordsOf(all.card).includes('Mood'), 'a tracker off the profile is on no tile')
  ok(/^data:image\/png;base64,/.test(got.avatar || ''), 'their face, from where Bluesky says it is')
  eq([all.avatar, got.card.panel.person.initials], [null, 'AR'], 'and their initials for where there is none')
})

await check('a tracker: its week as its owner’s profile says it', async () => {
  const got = await read(pageOf('number', 'Run'))
  eq([got.settled, got.card.kind, got.card.layout], [true, 'tracker', 'one'])
  eq(got.card.meta, { title: 'Run · Alex Rivera', description: '14.1 km this week. Goal: 20 km a week.' })
  const [t] = got.card.tiles
  eq([t.title, t.value, t.unit, t.meta, t.caption, t.color, t.emoji], ['Run', '14.1', 'km', 'This week', 'Goal: 20 km a week', 'brick', '🏃'])
  eq([t.chart.kind, t.chart.values.length, t.chart.today], ['bars', 7, 6], 'the week, Sunday today')
  eq((await read(pageOf('number', 'Run', '/history'))).card.meta.title, 'Run · Alex Rivera', 'its history is the same card')
  const steps = await read(pageOf('project', 'Kitchen reno'))
  eq([steps.card.tiles[0].value, steps.card.tiles[0].unit, steps.card.tiles[0].caption], ['5', 'of 9 steps', ''], 'a project’s steps, said once')
  // A measurement's week is its readings between their own low and high, never bars from zero.
  const weight = (await read(pageOf('number', 'Weight'))).card.tiles[0].chart
  const readings = weight.values.filter((x) => x != null)
  eq([weight.kind, readings.length > 1], ['line', true], 'a weight’s week is a line')
  ok(weight.min < Math.min(...readings) && weight.max > Math.max(...readings) && weight.min > 0, `with a margin about its readings (${weight.min} to ${weight.max})`)
  eq((await read(pageOf('number', 'Mood'), network(), { depth: 'words' })).card.kind, 'home', 'and Mood, off the profile, has none')
  // The words alone (api/page.js) read no entries, so they hold no figure a reader would keep.
  const words = await read(pageOf('number', 'Run'), network(), { depth: 'words' })
  eq(words.card.meta, { title: 'Run · Alex Rivera', description: 'Goal: 20 km a week. Road and trail. Distance only.' })
})

await check('a challenge: its rule, who is in and the board', async () => {
  const got = await read(`/challenge/${PREVIEW_DID}/${rkeyOf(AUTUMN)}`)
  eq([got.settled, got.card.kind, got.card.layout], [true, 'challenge', 'standings'])
  eq(got.card.meta, { title: 'Autumn kilometres · a challenge on Ethogram', description: 'Most km. 6 people · 1 to 31 Oct' })
  eq(got.card.panel, { eyebrow: 'Challenge', title: 'Autumn kilometres', sub: 'Most km', sub2: '6 people · 1 to 31 Oct' })
  eq(got.card.standings.map((r) => [r.rank, r.name, r.value]), [[1, 'Jonas Berg', '58.3'], [2, 'Mira Okafor', '52.0'], [3, 'Alex Rivera', '47.6'], [4, 'Ana Ruiz', '31.0']])
  ok(got.card.standings[0].fraction === 1 && got.card.standings[3].fraction < 1, 'bars against the leader')
  const other = base.records[`${NS}.challenge`].find((c) => c !== AUTUMN)
  const plain = await read(`/profile/${H}/${NS}.challenge/${rkeyOf(other)}`)
  eq([plain.card.layout, plain.card.panel.sub, plain.card.panel.sub2, plain.card.standings.length], ['standings', 'Longest streak', '3 people · 1 to 31 Oct', 3], 'a streak of reading time: the longest run each has had')
  const limit = P.challengeCard({ challenge: { ...other, value: { ...other.value, goal: { type: 'limit', targetValue: 3600, cadence: { frequency: 'daily' } } } }, standings: [], people: 3 })
  eq([limit.layout, limit.words.text, limit.words.sub, limit.panel.sub], ['words', 'Under 1h a day', '3 people · 1 to 31 Oct', undefined], 'no board: the rule on the tile, once')
})

await check('dates are said the same in any locale and zone, as dates, never as time left', () => {
  eq(new Intl.DateTimeFormat().resolvedOptions().locale, 'en-US', 'this run reads as an edge function does')
  eq(P.dayWords('2026-10-18'), 'Sunday 18 October')
  eq(P.windowWords({ startDate: '2026-11-01T12:00:00.000Z', endDate: '2026-11-30T12:00:00.000Z' }), '1 to 30 Nov')
  eq(P.windowWords({ startDate: '2026-10-28T12:00:00.000Z', endDate: '2026-11-03T12:00:00.000Z' }), '28 Oct to 3 Nov')
  eq(P.windowWords({ endDate: '2026-11-30T12:00:00.000Z' }), 'Until 30 Nov')
  eq(P.windowWords({ startDate: '2026-11-01T12:00:00.000Z' }), 'From 1 Nov')
  eq(P.windowWords({}), '')
})

await check('an entry: what was logged, in the Friends card’s words', async () => {
  const note = await read(activity('list', 'Garden log'))
  eq([note.card.kind, note.card.tiles[0].title, note.card.tiles[0].value], ['entry', 'Garden log', ''])
  ok(note.card.tiles[0].quote.length > 10 && note.card.meta.description.includes(note.card.tiles[0].quote.slice(0, 20)), 'a note is its own words')
  const row = await read(activity('dataset', 'Strength'))
  ok(/^\S.* · \d+ × \d+ · [\d.]+ kg$/.test(row.card.tiles[0].value), `a form’s row with its figures as they read, never as stored: ${row.card.tiles[0].value}`)
  const run = await read(activity('number', 'Run'))
  ok(/^[\d.]+ km$/.test(run.card.tiles[0].value), `an amount with its unit: ${run.card.tiles[0].value}`)
  eq(run.card.panel.sub, P.dayWords(entryOf(mine('number', 'Run')).value.date), 'its day')
  eq(run.card.meta.title, `Run: ${run.card.tiles[0].value} · Alex Rivera`)
  const same = await read(`/profile/${H}/${NS}.entry/${rkeyOf(entryOf(mine('number', 'Run')))}`)
  eq(same.card.meta, run.card.meta, 'its permalink is the same card')
})

await check('a group: its handle and nothing more, and only one that asked to be found', async () => {
  const net = network()
  const got = await read(`/friends/groups?group=${GROUP.handle}`, net)
  eq([got.settled, got.card.kind, got.card.panel.title, got.card.panel.eyebrow], [true, 'group', `@${GROUP.handle}`, 'Group'])
  eq(got.card.meta, { title: `@${GROUP.handle} · a group on Ethogram`, description: 'Sign in to see this group.' })
  ok(!/member|people/i.test(wordsOf(got.card)), 'no count of members: that isn’t public')
  const byDid = await read(`/friends/groups?group=${encodeURIComponent(GROUP.did)}`)
  eq(byDid.card.panel.title, `@${GROUP.handle}`, 'by its DID: the handle its document claims, once it leads back')
  const quiet = await read(`/friends/groups?group=${QUIET.handle}`)
  ok(isHome(quiet) && quiet.settled, 'a group with no declaration: the home card')
  const space = network()
  ok(isHome(await read(`/friends/groups?group=${encodeURIComponent(`at:space/${PREVIEW_DID}/${NS}.group/3abc`)}`, space)), 'a private group: the home card')
  eq(space.asked, [], 'and nothing asked of anyone')
})

/* ----------------------------------------------------------------- privacy */

await check('off its owner’s profile, in a space or not there: the home card', async () => {
  const mood = mine('number', 'Mood')
  for (const [why, address] of [
    ['a tracker off the profile', pageOf('number', 'Mood')],
    ['its history', pageOf('number', 'Mood', '/history')],
    ['an entry of it', activity('number', 'Mood')],
    ['a tracker that isn’t there', `/profile/${H}/${NS}.number/3nosuchrecord`],
    ['an entry that isn’t there', `/activity/${PREVIEW_DID}/3nosuchrecord`],
    ['a challenge that isn’t there', `/challenge/${PREVIEW_DID}/3nosuchrecord`],
    ['a handle nobody has', '/profile/nobody.sample.org'],
    ['a DID nobody has', '/profile/did:plc:nobody7nobody7nobody7'],
    ['not a handle', '/profile/not_a_handle'],
    ['an editor', pageOf('number', 'Run', '/edit')],
  ]) {
    const got = await read(address)
    ok(isHome(got), `${why}: the home card`)
    ok(got.settled, `${why}: a settled answer`)
  }
  ok(!HOME.includes(mood.uri) && !HOME.includes(PREVIEW_DID) && !HOME.includes(H), 'and the home card is nobody’s')
  const net = network()
  ok(isHome(await read(`/space/${PREVIEW_DID}/${NS}.personal/self/${PREVIEW_DID}/${NS}.number/3abc`, net)), 'a record in a space')
  eq(net.asked, [], 'a space address asks nothing of anyone')
})

await check('an entry moved off the profile, one in a space, and a column that isn’t public never reach a card', () => {
  const person = P.personOf({ profile: { displayName: 'Alex Rivera' }, did: PREVIEW_DID, handle: H })
  const form = {
    uri: `at://${PREVIEW_DID}/${NS}.dataset/3form`,
    value: {
      name: 'Clinic',
      visibility: 'public',
      inputMethod: 'form',
      fields: [
        { key: 'place', label: 'Place', type: 'text' },
        { key: 'pulse', label: 'Pulse', type: 'number', unit: 'bpm', scale: 0, visibility: 'unlisted' },
        { key: 'dose', label: 'Dose', type: 'text', visibility: 'private' },
      ],
    },
  }
  const fields = [{ key: 'place', text: 'Canal loop' }, { key: 'pulse', value: 184 }, { key: 'dose', text: 'SECRETDOSE' }]
  const entry = (extra = {}) => ({ uri: `at://${PREVIEW_DID}/${NS}.entry/3row`, value: { tracker: form.uri, trackerKind: 'dataset', date: '2026-10-18', fields, note: 'felt fine', visibility: 'public', createdAt: '2026-10-18T19:00:00.000Z', ...extra } })
  const card = P.entryCard({ entry: entry(), tracker: form, person })
  eq(card.tiles[0].value, 'Canal loop', 'the public column')
  ok(!/184|SECRETDOSE|bpm/.test(wordsOf(card)), 'no value from a column off the profile or private')
  eq(P.entryCard({ entry: entry({ visibility: 'unlisted' }), tracker: form, person }), null, 'an entry moved off the profile (D-38)')
  eq(P.entryCard({ entry: entry(), tracker: { ...form, value: { ...form.value, visibility: 'unlisted' } }, person }), null, 'an entry of a tracker off the profile')
  const inSpace = { ...form, uri: `${SPACE}/${PREVIEW_DID}/${NS}.dataset/3form`, space: SPACE }
  eq(P.entryCard({ entry: entry({ tracker: inSpace.uri }), tracker: inSpace, person }), null, 'an entry of a tracker in a space')
  // The index's rows for a tracker's and a profile's tiles.
  const rows = [{ uri: entry().uri, tracker_uri: form.uri, entry_date: '2026-10-18', value: null, note: 'felt fine', fields, created_at: '2026-10-18T19:00:00.000Z' }]
  const entries = P.entriesFromRows(rows, () => form.value.fields)
  eq(entries[form.uri][0].value.fields, [{ key: 'place', text: 'Canal loop' }], 'a row’s public columns only')
  const tracker = P.trackerCard({ tracker: form, substrate: 'dataset', person, entries: entries[form.uri], now })
  const profile = P.profileCard({ person, trackers: [{ uri: form.uri, kind: 'dataset', name: 'Clinic', record: form.value }], entriesByTracker: entries, now })
  for (const c of [tracker, profile]) ok(!/184|SECRETDOSE/.test(wordsOf(c)), 'no such value on a tracker’s or a profile’s tile')
})

await check('an invite’s card: who is asking, and the card of what they are asking you to (D-78)', async () => {
  const to = (rel, who = H) => `/invite/${who}${rel}`
  const november = social.challenges.find((c) => c.value.name === '100 km in November')
  const autumn = `/challenge/${PREVIEW_DID}/${rkeyOf(AUTUMN)}`
  const general = await read(to(''))
  eq([general.card.kind, general.settled, general.card.meta.title], ['invite', true, `Alex Rivera invited you to ${APP_NAME}`], 'to the app')
  eq([general.card.panel.title, general.card.panel.sub, general.card.layout], ['Alex Rivera invited you', APP_TAGLINE, 'tiles'], 'beside the sample week')
  ok(general.avatar?.startsWith('data:image/'), 'with their face')
  const own = await read(autumn)
  const made = await read(to(autumn))
  eq([made.card.kind, made.card.panel.eyebrow, made.card.panel.title], ['invite', 'Alex Rivera invited you to', 'Autumn kilometres'], 'to a challenge they made')
  eq([made.card.standings, made.card.meta.description], [own.card.standings, own.card.meta.description], 'the challenge’s own board and words')
  ok(made.avatar && made.card.meta.title === `Alex Rivera invited you to Autumn kilometres on ${APP_NAME}`, `said so: ${made.card.meta.title}`)
  // Anyone can type an address. Someone who isn't in it is never said to have invited you to it.
  const members = new Set(base.records[`${NS}.challengeParticipant`].map((p) => p.value.challenge))
  const notIn = social.challenges.find((c) => c.did !== PREVIEW_DID && !members.has(c.uri))
  const plain = await read(`/challenge/${notIn.did}/${notIn.rkey}`)
  const typed = await read(to(`/challenge/${notIn.did}/${notIn.rkey}`))
  eq([JSON.stringify(typed.card), typed.avatar, typed.settled], [JSON.stringify(plain.card), null, true], 'one they aren’t in: its own card, naming nobody')
  const joined = await read(to(`/challenge/${november.did}/${november.rkey}`, november.did))
  eq(joined.card.panel.eyebrow.endsWith('invited you to'), true, 'its maker, by their DID')
  // An account that isn't here, or that nobody is shown, names nobody either.
  eq(JSON.stringify((await read(to(autumn, QUIET.handle))).card), JSON.stringify(own.card), 'an account with nothing of ours')
  ok(isHome(await read(to('', QUIET.handle))) && isHome(await read(to('', 'nobody.sample.org'))), 'and to the app: the home card')
  const moderation = buildModeration(social, { marks: parseMarks('stop:Jonas'), moderator: false, me: { did: PREVIEW_DID, handle: H }, now })
  ok(!isHome(await read(to('', JONAS.handle))) && isHome(await read(to('', JONAS.handle), network({ moderation }))), 'nor one a moderator stopped')
  const gone = await read(to('/challenge/' + PREVIEW_DID + '/3nothing'))
  ok(isHome(gone) && gone.settled, 'a challenge that isn’t there: the home card')
  const hidden = buildModeration(social, { marks: parseMarks('hide:challenge:100 km in November'), moderator: false, me: { did: PREVIEW_DID, handle: H }, now })
  ok(isHome(await read(to(`/challenge/${november.did}/${november.rkey}`), network({ moderation: hidden }))), 'nor one that was hidden')
  // A group: an invitation, by nobody, since who is in one isn't public.
  const group = await read(to(`/group/${GROUP.handle}`))
  eq([group.card.panel.eyebrow, group.card.panel.title, group.card.meta.title], ['You’re invited to', `@${GROUP.handle}`, `You’re invited to @${GROUP.handle} · a group on ${APP_NAME}`], 'a group')
  ok(!wordsOf(group.card).includes('Alex') && !group.avatar, 'and never says who is in it')
  ok(isHome(await read(to(`/group/${QUIET.handle}`))), 'one that hasn’t asked to be found: the home card')
  // The index not answering is not "they aren't in it" for good: kept briefly, and nobody is named on a guess.
  const dark = (url) => (url.origin === INDEX && url.pathname.endsWith('trackerapp_challenge_participant_records') ? json({ message: 'x' }, 500) : undefined)
  const guess = await read(to(`/challenge/${notIn.did}/${notIn.rkey}`), network({ first: dark }))
  eq([guess.settled, guess.card.panel.person], [false, undefined], 'the index didn’t say: nobody named, asked again in a minute')
  const words = await read(to(autumn), network(), { depth: 'words' })
  eq([words.card.meta.title, words.avatar], [made.card.meta.title, null], 'its page’s title is the same, with no picture read')
  const tags = Tags.tagsFor(general, to(''), APP)
  ok(tags.tags.includes(`content="${APP}/invite/${H}"`) && tags.tags.includes(encodeURIComponent(`/invite/${H}`)), 'the tags are the invite’s own address and picture')
})

/* ------------------------------------------------------------------- reads */

await check('mayAsk: https to a name, and nothing else', () => {
  for (const u of ['https://pds.sample.org', 'https://bsky.social/xrpc/x', 'https://plc.directory/did:plc:abc']) ok(mayAsk(u), u)
  for (const u of [
    'http://pds.sample.org', 'ftp://pds.sample.org', 'https://127.0.0.1', 'https://0x7f.1', 'https://2130706433', 'https://[::1]', 'https://[fd00::1]',
    'https://localhost', 'https://pds', 'https://pds.local', 'https://pds.internal', 'https://db.localdomain', 'https://router.home.arpa',
    'https://pds.sample.org:8443', 'https://user:pass@pds.sample.org', 'https://169.254.169.254/latest/meta-data', 'https://pds.sample.org.', 'not a url', '',
  ]) {
    ok(!mayAsk(u), `never: ${u}`)
  }
})

await check('what a moderator took down gets the home card, byte for byte (D-66)', async () => {
  const SAM = social.byKey.get('sam')
  const JONAS = social.byKey.get('jonas')
  const of = (did, coll) => social.repos[did]?.[`${NS}.${coll}`] || []
  const miraRun = of(MIRA.did, 'number').find((t) => t.value.name === 'Run')
  const miraEntry = of(MIRA.did, 'entry').find((e) => e.value.tracker === miraRun.uri && e.value.visibility === 'public')
  const other = of(MIRA.did, 'number').find((t) => t.value.name !== 'Run' && t.value.visibility === 'public')
  const november = social.challenges.find((c) => c.value.name === '100 km in November')
  const page = (uri, tail = '') => `/profile/${uri.split('/')[2]}/${uri.split('/')[3]}/${uri.split('/')[4]}${tail}`
  const act = (uri) => `/activity/${uri.split('/')[2]}/${uri.split('/')[4]}`
  ok(miraRun && miraEntry && other && november && SAM && JONAS, 'the fixture has what this reads')
  // Before anyone acts, each draws its own card.
  for (const address of [`/profile/${JONAS.handle}`, page(miraRun.uri), act(miraEntry.uri), `/challenge/${november.did}/${november.rkey}`]) {
    const got = await read(address)
    ok(!isHome(got) && got.settled, `${address.slice(0, 40)}: its own card while nothing is hidden`)
  }
  const moderation = buildModeration(social, {
    marks: parseMarks('stop:Jonas,limit:Sam,hide:detail:Mira/Run,hide:challenge:100 km in November'),
    moderator: false,
    me: { did: PREVIEW_DID, handle: H },
    now,
  })
  for (const [why, address] of [
    ['an account that isn’t shown', `/profile/${JONAS.handle}`],
    ['its tab', `/profile/${JONAS.handle}/badges`],
    ['a hidden tracker', page(miraRun.uri)],
    ['its history', page(miraRun.uri, '/history')],
    ['a check-in on a hidden tracker', act(miraEntry.uri)],
    ['a hidden challenge', `/challenge/${november.did}/${november.rkey}`],
  ]) {
    const got = await read(address, network({ moderation }))
    ok(isHome(got) && got.settled, `${why}: the home card, settled`)
    const words = await read(address, network({ moderation }), { depth: 'words' })
    ok(isHome(words), `${why}: its page’s tags are the app’s own too`)
  }
  // Whose tracker was hidden is still there, and so is the rest of theirs.
  const mira = await read(`/profile/${MIRA.handle}`, network({ moderation }))
  ok(mira.card.kind === 'profile' && mira.settled, 'her profile still draws')
  ok(!mira.card.tiles.some((t) => t.title === 'Run') && mira.card.tiles.length > 0, 'without the hidden tracker’s tile')
  const rest = await read(page(other.uri), network({ moderation }))
  eq([rest.card.kind, rest.settled], ['tracker', true], 'and her other tracker draws')
  // Kept off feeds: the profile and links to it still open, so they still preview.
  const sam = await read(`/profile/${SAM.handle}`, network({ moderation }))
  eq([sam.card.kind, sam.settled, sam.card.tiles.length > 0], ['profile', true, true], 'an account kept off feeds keeps its profile’s card and tiles')
  // Undone, it draws again.
  moderation.lift({ actor: PREVIEW_DID, id: moderation.state.actions.find((a) => a.action === 'stop').id })
  ok(!isHome(await read(`/profile/${JONAS.handle}`, network({ moderation }))), 'shown again: the profile’s card is back')
  // An index from before sql/038 has no such question: nothing is hidden, the card draws.
  const older = (url) => {
    if (url.origin !== INDEX) return undefined
    if (url.pathname.endsWith('/rest/v1/rpc/trackerapp_moderated')) return json({ code: 'PGRST202', message: 'Could not find the function' }, 404)
    if (/\/rest\/v1\/trackerapp_(profile_entries|profile_trackers|challenge_standings)$/.test(url.pathname)) return json({ code: 'PGRST205', message: 'Could not find the table' }, 404)
    return undefined
  }
  const before = await read(`/profile/${H}`, network({ first: older }))
  const after = await read(`/profile/${H}`)
  eq([before.settled, JSON.stringify(before.card)], [true, JSON.stringify(after.card)], 'an index without sql/038: the same card, from the views it has')
  const boardBefore = await read(`/challenge/${PREVIEW_DID}/${rkeyOf(AUTUMN)}`, network({ first: older }))
  eq(JSON.stringify(boardBefore.card), JSON.stringify((await read(`/challenge/${PREVIEW_DID}/${rkeyOf(AUTUMN)}`)).card), 'and the same board')
})

await check('a host that may not be asked is never asked', async () => {
  const net = network()
  const got = await read(`/profile/${BADHOST.handle}`, net)
  ok(isHome(got) && got.settled, 'an account whose document names an address: the home card')
  ok(!net.asked.some((a) => a.startsWith('127.0.0.1')), 'and no request to it')
})

await check('a read that fails is never read as none', async () => {
  const down = await read(pageOf('number', 'Run'), network({ pds: { mode: 'error', did: null, method: null } }))
  ok(isHome(down) && !down.settled, 'a host that is down: the home card, to be asked again')
  // The index says whether a moderator took a page down (D-66). One that
  // doesn't answer can't say it didn't, so the card is the app's own, asked
  // again in a minute: never the page's card on a guess.
  for (const [why, address] of [
    ['a tracker', pageOf('number', 'Run')],
    ['a profile', `/profile/${H}`],
    ['a challenge', `/challenge/${PREVIEW_DID}/${rkeyOf(AUTUMN)}`],
    ['an entry', activity('list', 'Garden log')],
  ]) {
    const dark = await read(address, network({ appview: 'error' }))
    ok(isHome(dark) && !dark.settled, `${why} with the index dark: the home card, to be asked again`)
  }
  // The index answers that nothing is hidden, and then one of its views fails:
  // the page's card without what that view would have said, never a week of nothing.
  const failing = (name) => (url) => (url.origin === INDEX && url.pathname.endsWith(`/rest/v1/${name}`) ? json({ code: 'XX000', message: 'down' }, 500) : undefined)
  const dim = await read(pageOf('number', 'Run'), network({ first: failing('trackerapp_profile_entries') }))
  eq([dim.card.kind, dim.settled, dim.card.tiles[0].value, dim.card.tiles[0].chart, dim.card.tiles[0].caption], ['tracker', false, '', null, 'Goal: 20 km a week'], 'a view that fails: the tracker with no figure, never a week of nothing')
  const board = await read(`/challenge/${PREVIEW_DID}/${rkeyOf(AUTUMN)}`, network({ first: (url) => failing('trackerapp_challenge_standings')(url) || failing('trackerapp_challenge_participant_records')(url) }))
  eq([board.card.kind, board.settled, board.card.layout], ['challenge', false, 'words'], 'a challenge whose board fails: its rule, no board')
  ok(!/\b0 people\b|\bNobody\b/i.test(wordsOf(board.card)), 'and never "0 people"')
  // No index set up at all is how things are, not a failure.
  const none = await cardFor(pageOf('number', 'Run'), { now, fetch: network().fetch, env: {} })
  eq([none.card.kind, none.settled, none.card.tiles[0].value], ['tracker', true, ''])
})

await check('each request has a size and the whole lookup a time; no redirect is followed', async () => {
  const big = network({ first: (url) => (url.host === 'plc.directory' ? new Response(`{"x":"${'a'.repeat(700_000)}"}`, { headers: { 'content-type': 'application/json' } }) : undefined) })
  const tooBig = await read(`/profile/${H}`, big)
  ok(isHome(tooBig) && !tooBig.settled, 'an answer too large is no answer')
  const moved = network({ first: (url) => (url.host === 'plc.directory' ? new Response(null, { status: 302, headers: { location: 'https://elsewhere.sample.org/doc' } }) : undefined) })
  const redirected = await read(`/profile/${H}`, moved)
  ok(isHome(redirected) && !redirected.settled, 'a redirect is no answer')
  ok(!moved.asked.some((a) => a.startsWith('elsewhere.sample.org')), 'and is not followed')
  // A host that never answers, held to the budget.
  const held = network({
    first: (url, init) =>
      url.host === 'plc.directory'
        ? new Promise((_, reject) => init.signal?.addEventListener('abort', () => reject(new DOMException('aborted', 'AbortError'))))
        : undefined,
  })
  const began = Date.now()
  const late = await read(`/profile/${H}`, held, { budget: 120 })
  ok(isHome(late) && !late.settled, 'out of time: the home card, to be asked again')
  ok(Date.now() - began < 2000, `and it stopped at its budget (${Date.now() - began} ms)`)
})

await check('a face is drawn only when it is a JPEG or a PNG from a host that may be asked', async () => {
  const net = network()
  const mira = await read(`/profile/${MIRA.handle}`, net)
  ok(/^data:image\/png;base64,/.test(mira.avatar || ''), 'told by its bytes, never by what the host calls it')
  ok(net.asked.includes('cdn.sample.org/img/mira.jpg'), 'asked once')
  eq((await read(`/profile/${JONAS.handle}`)).avatar, null, 'not a picture: initials')
  const sam = network()
  eq((await read(`/profile/${SAM.handle}`, sam)).avatar, null, 'a face over http: initials')
  ok(!sam.asked.some((a) => a.startsWith('cdn.sample.org')), 'and never asked for')
  // Bluesky's picture host answers a WebP unless the address ends in a format: its JPEG is asked for.
  const own = network()
  ok(/^data:image\/png;base64,/.test((await read(`/profile/${H}`, own)).avatar || ''), 'a face at an AppView’s address is drawn')
  eq(own.asked.filter((a) => a.startsWith('cdn.sample.org')), [`cdn.sample.org/img/avatar/plain/${PREVIEW_DID}/bafkreisampleface@jpeg`], 'asked once, for the JPEG')
  eq(
    [OWN_FACE, `${OWN_FACE}@webp`, `${OWN_FACE}@jpeg`, 'https://cdn.sample.org/img/mira.jpg', `${OWN_FACE}?x=1`, null].map(drawable),
    [`${OWN_FACE}@jpeg`, `${OWN_FACE}@jpeg`, `${OWN_FACE}@jpeg`, 'https://cdn.sample.org/img/mira.jpg', `${OWN_FACE}?x=1`, null],
    'only an address of that shape is changed, and only its end',
  )
  const words = network()
  eq((await read(`/profile/${MIRA.handle}`, words, { depth: 'words' })).avatar, null, 'the words alone ask for no picture')
  ok(!words.asked.some((a) => a.startsWith('cdn.sample.org')), 'none asked')
  // One hop, held to the same rule.
  const hop = (to) =>
    network({
      first: (url) => {
        if (url.host === 'cdn.sample.org' && url.pathname === '/img/mira.jpg') return new Response(null, { status: 302, headers: { location: to } })
        return undefined
      },
    })
  const fine = hop('https://cdn.sample.org/img/there.jpg')
  ok((await read(`/profile/${MIRA.handle}`, fine)).avatar, 'a picture one redirect away is drawn')
  const bad = hop('http://169.254.169.254/latest/meta-data')
  eq((await read(`/profile/${MIRA.handle}`, bad)).avatar, null, 'a redirect to an address: initials')
  ok(!bad.asked.some((a) => a.startsWith('169.254.169.254')), 'and never asked')
  const twice = hop('https://cdn.sample.org/img/again.moved?to=https://cdn.sample.org/img/there.jpg')
  eq((await read(`/profile/${MIRA.handle}`, twice)).avatar, null, 'two redirects: initials')
})

/* ------------------------------------------------------------ a share link */

await check('shareCard: a share link’s card, in the same look', () => {
  ok(JSON.stringify(P.shareCard({})) === HOME, 'no kind and no title: the home card')
  const streak = P.shareCard({ kind: 'streak', title: 'Meditate', value: '21', unit: 'days', subtitle: 'Every day since 1 October', handle: 'alexrivera.bsky.social' })
  eq([streak.kind, streak.panel.eyebrow, streak.panel.title, streak.panel.sub], ['share', 'Streak', 'Meditate', '@alexrivera.bsky.social'])
  eq([streak.tiles[0].value, streak.tiles[0].unit, streak.tiles[0].caption, streak.tiles[0].words], ['21', 'days', 'Every day since 1 October', ''])
  eq(['challenge', 'invite', 'log', 'goal', 'record', 'streak', 'referral', 'profile', 'nonsense', 'constructor'].map((kind) => P.shareCard({ kind, title: 'x' }).panel.eyebrow),
    ['Challenge', 'Invitation', 'Progress', 'Goal reached', 'Personal record', 'Streak', 'Invitation', 'Profile', 'Progress', 'Progress'], 'each kind’s label; an unknown one reads as progress')
  const invite = P.shareCard({ kind: 'referral', title: 'Join @alexrivera.bsky.social on Ethogram', handle: 'alexrivera.bsky.social' })
  eq([invite.panel.sub, invite.tiles[0].words], ['', APP_TAGLINE], 'a handle the title already says is said once')
  eq(P.shareCard({ kind: 'log', title: 'Evening check-in', color: 'brick' }).tiles[0].color, 'none', 'a colour alone draws nothing')
  eq(P.shareCard({ kind: 'log', title: 'Evening check-in', color: 'brick' }, { routed: true }).tiles[0].color, 'brick', 'a route wears its tracker’s colour')
  eq(P.shareCard({ kind: 'log', title: 'Evening check-in' }, { routed: true }).tiles[0].color, 'grey')
  const long = P.shareCard({ kind: 'log', title: 'x'.repeat(400), subtitle: 'y'.repeat(400), value: '9'.repeat(400), unit: 'u'.repeat(400), handle: 'h'.repeat(400) })
  ok(long.panel.title.length <= 80 && long.tiles[0].caption.length <= 120 && long.tiles[0].value.length <= 64 && long.tiles[0].unit.length <= 16 && long.panel.sub.length <= 41, 'every word has a length')
})

/* -------------------------------------------------------------------- tags */

await check('addressOf: the address a rewrite hands over', () => {
  const at = (u) => Tags.addressOf(new URL(u, APP))
  eq(at(`/api/page?path=/profile/alex.sample.org/${NS}.number/3abc`), `/profile/alex.sample.org/${NS}.number/3abc`)
  eq(at('/api/page?path=/friends/groups&group=longrun.sample.org'), '/friends/groups?group=longrun.sample.org', 'the address’s own query beside it')
  eq(at('/api/page?path=%2Fprofile%2Fdid%3Aplc%3Aabc&tail=did%3Aplc%3Aabc'), '/profile/did:plc:abc', 'the rewrite’s own name for the rest of the path is dropped')
  eq(at('/profile/alex.sample.org?ref=x'), '/profile/alex.sample.org?ref=x', 'an address handed over as asked is read as it is')
  eq(at('/api/page'), '/')
  eq(at('/api/page?path=profile/x'), '/profile/x')
})

await check('tagsFor and dress: a page’s tags in the app’s shell, a stranger’s words escaped', async () => {
  const own = await read(pageOf('number', 'Run'), network(), { depth: 'words' })
  const address = pageOf('number', 'Run')
  const page = Tags.tagsFor(own, `${address}?ref=mira.sample.org`, APP)
  eq(page.title, 'Run · Alex Rivera · Ethogram')
  ok(page.tags.includes(`<meta property="og:image" content="${APP}/api/og?path=${encodeURIComponent(address)}">`), 'the picture is the page’s card')
  ok(page.tags.includes(`<meta property="og:url" content="${APP}${address}">`) && page.tags.includes(`<link rel="canonical" href="${APP}${address}">`), 'its address, less the referral code')
  ok(page.tags.includes('<meta name="twitter:card" content="summary_large_image">'), 'a large card')
  const html = Tags.dress(SHELL, page)
  for (const tag of ['<title>', 'property="og:title"', 'property="og:image"', 'property="og:description"', 'name="description"', 'name="twitter:card"']) {
    eq(html.split(tag).length - 1, 1, `exactly one ${tag}`)
  }
  ok(!html.includes('%APP_ORIGIN%/api/og'), 'the default picture is gone')
  ok(html.includes('id="root"') && html.split('<script').length === SHELL.split('<script').length, 'the app is still there')
  // No card of its own: the app's words, the home card, no address claimed.
  const home = Tags.tagsFor({ card: P.homeCard(), settled: true }, pageOf('number', 'Mood'), APP)
  eq(home.title, APP_NAME)
  ok(home.tags.includes(`content="${APP}/api/og">`) && !home.tags.includes('og:url') && !home.tags.includes('canonical'), 'the home card, and no address of its own')
  ok(home.tags.includes(`<meta property="og:description" content="${APP_DESCRIPTION}">`), 'the app’s own words')
  // A read that didn't finish: the app's words, the page's picture (which asks again).
  const late = Tags.tagsFor({ card: P.homeCard(), settled: false }, address, APP)
  ok(late.title === APP_NAME && late.tags.includes(`/api/og?path=${encodeURIComponent(address)}`), 'unsettled: the page’s picture, to ask again')
  eq(Tags.tagsFor(null, address, APP).title, APP_NAME, 'no answer at all')
  // A stranger's words.
  const rude = { settled: true, card: { kind: 'tracker', meta: { title: 'Run</title><script>alert(1)</script> $& $1', description: '"><img src=x onerror=alert(1)> $`' } } }
  const dressed = Tags.dress(SHELL, Tags.tagsFor(rude, address, APP))
  ok(!dressed.includes('<script>alert(1)') && !dressed.includes('<img src=x'), 'nothing a stranger wrote is markup')
  ok(dressed.includes('Run&lt;/title&gt;&lt;script&gt;alert(1)&lt;/script&gt; $&amp; $1'), 'their words, as words (a "$&" too)')
  eq(dressed.split('<title>').length - 1, 1, 'one title')
  ok(Tags.tagsFor({ settled: true, card: { kind: 'tracker', meta: { title: 'x'.repeat(900), description: 'y'.repeat(900) } } }, address, APP).tags.length < 2600, 'and they have a length')
})

/* -------------------------------------------------------- the two functions */

// The handlers read the real clock, the global fetch and the environment.
const realFetch = globalThis.fetch
Object.assign(process.env, ENV)
const use = (net) => {
  globalThis.fetch = net.fetch
  return net
}
const { default: og } = await import('../api/og.js')
const { default: page } = await import('../api/page.js')
const png = async (query, cache) => {
  const res = await og(new Request(`${APP}/api/og${query}`))
  eq([res.status, res.headers.get('content-type'), res.headers.get('cache-control')], [200, 'image/png', cache], query)
  const buf = Buffer.from(await res.arrayBuffer())
  eq([...buf.subarray(0, 8)], [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a], 'the PNG signature')
  return buf
}
const DAY = 'public, max-age=86400, s-maxage=86400'
const HOUR = 'public, max-age=3600, s-maxage=3600'
const MINUTE = 'public, max-age=60, s-maxage=60'
const path = (a) => `?${new URLSearchParams({ path: a })}`

// First, before any emoji is fetched: an instance keeps the ones it has.
await check('api/og.js: with no emoji to fetch, the card is drawn without them', async () => {
  try {
    const cut = use(network({ emoji: false }))
    const plain = await png(path(pageOf('number', 'Run')), HOUR)
    ok(cut.asked.some((a) => a.startsWith('cdn.jsdelivr.net')), 'the emoji were asked for')
    const home = await png('', DAY)
    ok(!plain.equals(home), 'and the page’s card drew without them')
    use(network())
    ok(!(await png(path(pageOf('number', 'Run')), HOUR)).equals(plain), 'with them, it draws them')
  } finally {
    globalThis.fetch = realFetch
  }
})

await check('api/og.js: a page’s card, and the home card byte for byte where nothing is public', async () => {
  try {
    use(network())
    const home = await png('', DAY)
    const run = await png(path(pageOf('number', 'Run')), HOUR)
    ok(!run.equals(home), 'a public tracker draws its own card')
    for (const [why, address] of [
      ['a tracker off the profile', pageOf('number', 'Mood')],
      ['an entry of it', activity('number', 'Mood')],
      ['a record in a space', `/space/${PREVIEW_DID}/${NS}.personal/self/${PREVIEW_DID}/${NS}.number/3abc`],
      ['a group that didn’t ask to be found', `/friends/groups?group=${QUIET.handle}`],
      ['settings', '/settings'],
      ['a handle nobody has', '/profile/nobody.sample.org'],
    ]) {
      ok((await png(path(address), HOUR)).equals(home), `${why}: the home card, kept an hour`)
    }
    for (const bad of ['profile/x', 'https://evil.sample.org/profile/x', `/${'x'.repeat(600)}`]) ok((await png(path(bad), HOUR)).equals(home), `not an address of the app: ${bad.slice(0, 30)}`)
    const profile = await png(path(`/profile/${H}`), HOUR)
    const board = await png(path(`/challenge/${PREVIEW_DID}/${rkeyOf(AUTUMN)}`), HOUR)
    const group = await png(path(`/friends/groups?group=${GROUP.handle}`), HOUR)
    const entry = await png(path(activity('list', 'Garden log')), HOUR)
    const all = [home, run, profile, board, group, entry]
    eq(new Set(all.map((b) => b.toString('base64'))).size, all.length, 'each kind of page draws a card of its own')
    ok(!(await png(path(`/profile/${MIRA.handle}`), HOUR)).equals(home), 'a profile with a face draws')
    use(network({ pds: { mode: 'error', did: null, method: null } }))
    ok((await png(path(pageOf('number', 'Run')), MINUTE)).equals(home), 'a host that is down: the home card, kept a minute')
    use(network({ appview: 'error' }))
    ok((await png(path(pageOf('number', 'Run')), MINUTE)).equals(home), 'the index dark: the home card, kept a minute')
  } finally {
    globalThis.fetch = realFetch
  }
})

await check('api/page.js: the shell with the page’s tags, never kept at the edge', async () => {
  try {
    const ask = async (address) => {
      const [pathname, query = ''] = address.split('?')
      const res = await page(new Request(`${APP}/api/page?path=${pathname}${query ? `&${query}` : ''}`, { headers: { 'user-agent': 'Twitterbot/1.0' } }))
      eq([res.status, res.headers.get('content-type'), res.headers.get('cache-control')], [200, 'text/html; charset=utf-8', 'public, max-age=0, must-revalidate'], address)
      return res.text()
    }
    // First, before the shell is read: an instance keeps it.
    use(network({ shell: false }))
    const bare = await ask(`/challenge/${PREVIEW_DID}/${rkeyOf(AUTUMN)}`)
    ok(bare.includes('<title>Autumn kilometres · a challenge on Ethogram</title>') && !bare.includes('id="root"') && bare.includes('<a href="/">'), 'no shell to read: the tags and a way in')
    use(network())
    const run = await ask(pageOf('number', 'Run'))
    ok(run.includes('<title>Run · Alex Rivera · Ethogram</title>') && run.includes('id="root"'), 'the app’s shell, titled for the page')
    ok(run.includes(`<meta property="og:image" content="${APP}/api/og?path=${encodeURIComponent(pageOf('number', 'Run'))}">`), 'its card')
    const group = await ask(`/friends/groups?group=${GROUP.handle}`)
    ok(group.includes(`<meta property="og:title" content="@${GROUP.handle} · a group on Ethogram">`), 'a group, its query carried over')
    const mood = await ask(pageOf('number', 'Mood'))
    ok(mood.includes(`<title>${APP_NAME}</title>`) && mood.includes(`content="${APP}/api/og">`) && !mood.includes('Mood'), 'a tracker off the profile: the app’s own words, and not its name')
    use(network({ pds: { mode: 'error', did: null, method: null } }))
    const down = await ask(pageOf('number', 'Run'))
    ok(down.includes(`<title>${APP_NAME}</title>`) && down.includes(`/api/og?path=${encodeURIComponent(pageOf('number', 'Run'))}`), 'a host that is down: the app’s words, the page’s picture')
  } finally {
    globalThis.fetch = realFetch
  }
})

/* ------------------------------------------------------------------ feedback */

const rowsIn = (got) => (got.card.feedback || []).map((r) => r.title)

await check('the feedback board: the top of it, as its page has it (D-61)', async () => {
  const b = feedbackNetwork()
  const got = await read('/feedback', b.net)
  eq([got.settled, got.card.kind, got.card.layout], [true, 'feedback', 'feedback'])
  eq(got.card.meta, { title: 'Feedback', description: FEEDBACK_SPACE_DEFAULTS.description })
  eq(got.card.feedback, [
    { title: 'Let a week start on Sunday', votes: 6, line: 'Suggestion · Planned · 1 reply' },
    { title: 'An Apple Watch app', votes: 4, line: 'Suggestion · Backlog' },
    { title: 'The running clock stops when the phone locks', votes: 3, line: 'Bug · Under review · 2 replies' },
    { title: 'A photo didn’t upload on a slow connection', votes: 2, line: 'Bug · In progress · 1 reply' },
  ], 'four of them: the kind, the status and the replies, with the votes beside')
  // What is hidden or finished is neither shown nor asked about.
  for (const id of ['spam', 'project', 'schedule']) ok(!b.asked.some((u) => u.includes(b.fb.items[id].rkey)), `${id}: nothing asked about it`)
  // Its tags are its own with no read at all.
  const w = feedbackNetwork()
  const words = await read('/feedback', w.net, { depth: 'words' })
  eq([words.settled, words.card.meta, w.asked], [true, got.card.meta, []], 'the page’s words wait for nobody')
  // Pinned first, whatever its votes, then by votes, as the page sorts them.
  const space = { uri: 'at://did:plc:owner/app.userinput.space/3a', value: {} }
  const uris = ['a', 'b', 'c', 'd'].map((k) => `at://did:plc:${k}/${USERINPUT.discussion}/3${k}`)
  const M = await import('../src/utils/feedback.js')
  const mark = (uri) => ({ uri: `at://did:plc:owner/x/1`, did: 'did:plc:owner', value: { space: { uri: space.uri }, subject: { uri }, createdAt: now.toISOString() } })
  const moderation = M.moderationOf({ statuses: [], pins: [mark(uris[3])], hides: [mark(uris[0])], locks: [] }, { spaceUri: space.uri, moderators: ['did:plc:owner'] })
  eq(P.feedbackLeaders(uris, { space, moderation, counts: { [uris[0]]: { votes: 9 }, [uris[1]]: { votes: 1 }, [uris[2]]: { votes: 5 } } }), [uris[3], uris[2], uris[1]], 'the pinned one, then by votes, never the hidden one')
})

await check('the feedback board goes by its owner and the moderators they named, and nobody else', async () => {
  const b = feedbackNetwork()
  const omar = b.person('omar')
  const watch = b.fb.items.watch
  const at = new Date(now.getTime() - 1000).toISOString()
  const space = b.fb.repos[FEEDBACK_OWNER_DID][USERINPUT.space][0]
  const say = (collection, value) => ((b.fb.repos[omar.did][collection] ??= []).push({ uri: `at://${omar.did}/${collection}/3zzz`, cid: 'bafy', value: { space: { uri: space.uri }, subject: { uri: watch.uri }, createdAt: at, ...value } }))
  say(USERINPUT.hide, {})
  say(USERINPUT.status, { state: 'completed', status: 'completed' })
  say(USERINPUT.member, { did: omar.did, role: 'moderator' })
  const got = await read('/feedback', b.net)
  ok(rowsIn(got).includes('An Apple Watch app'), 'a stranger’s hide and status count for nothing')
  const lists = b.asked.filter((u) => u.includes('listRecords')).map((u) => new URL(u).searchParams.get('repo'))
  eq([...new Set(lists)].sort(), [FEEDBACK_OWNER_DID, b.person('lena').did].sort(), 'only the owner’s and the moderators’ repos are asked')
  ok(!isHome(await read(b.page('watch'), b.net)), 'and its own page has its card')
})

await check('the feedback board, when a read fails or there is nothing: what it is for, never "none"', async () => {
  const bare = P.feedbackCard()
  eq([bare.layout, bare.words.text], ['words', 'Found a bug, or want something the app doesn’t do? Say so here.'])
  const same = (got, settled, why) => eq([got.settled, JSON.stringify(got.card) === JSON.stringify(bare)], [settled, true], why)
  same(await read('/feedback', feedbackNetwork('empty').net), true, 'an empty board')
  same(await read('/feedback', feedbackNetwork('closed').net), true, 'a board that isn’t made')
  same(await read('/feedback', feedbackNetwork('error').net), false, 'the owner’s host down')
  const failing = (test) => ({ first: (url) => (test(url) ? json({ error: 'down' }, 500) : undefined) })
  const index = new URL(FEEDBACK_INDEX_URL).host
  const lena = FB.FEEDBACK_PEOPLE.find((p) => p.key === 'lena').did
  same(await read('/feedback', feedbackNetwork('open', failing((u) => u.searchParams.get('repo') === lena)).net), false, 'a moderator’s host down: what they hid isn’t known')
  same(await read('/feedback', feedbackNetwork('open', failing((u) => u.host === index && u.pathname === '/links')).net), false, 'the index of it down')
  same(await read('/feedback', feedbackNetwork('open', failing((u) => u.pathname.endsWith('/rpc/trackerapp_moderated'))).net), false, 'our index not saying who is taken down')
  // A count alone: the piece is there, its figure isn't.
  const b = feedbackNetwork('open', failing((u) => u.pathname === '/links/all'))
  const uncounted = await read('/feedback', b.net)
  eq([uncounted.settled, uncounted.card.feedback.length, uncounted.card.feedback.every((r) => r.votes === null && !/repl/.test(r.line))], [false, 4, true], 'no count read: the rows with no figure, never 0')
  // One person's records the cache couldn't reach: the others are there.
  const part = await read('/feedback', feedbackNetwork('partial').net)
  eq([part.settled, rowsIn(part)], [false, ['Let a week start on Sunday', 'A photo didn’t upload on a slow connection', 'Save a tracker’s chart as a picture', 'A streak ended after a flight across time zones']])
})

await check('a piece of feedback: what it says, by whom, its status and its votes', async () => {
  const b = feedbackNetwork()
  const got = await read(b.page('sunday'), b.net)
  eq([got.settled, got.card.kind, got.card.panel.title, got.card.panel.sub, got.card.panel.eyebrow], [true, 'feedbackItem', 'Tove Lind', '12 October 2026', 'Feedback'])
  const [tile] = got.card.tiles
  eq([tile.meta, tile.words, tile.foot], ['Suggestion · Planned', 'Let a week start on Sunday', '6 votes · 1 reply'])
  ok(tile.sub.startsWith('My week starts on Sunday'), 'and the start of what they wrote')
  eq(got.card.meta, { title: 'Let a week start on Sunday · Feedback', description: 'My week starts on Sunday, so a weekly goal is a day out for me. A setting for the first day of the week would fix it.' })
  const words = await read(b.page('sunday'), b.net, { depth: 'words' })
  eq([words.settled, words.card.meta], [true, got.card.meta], 'its page’s tags say the same')
  const plain = await read(b.page('picture'), b.net)
  eq([plain.card.meta.description, plain.card.tiles[0].meta, plain.card.tiles[0].foot], ['Suggestion from Ines Duarte.', 'Suggestion', '2 votes'], 'one with no more to it, and no status')
  eq((await read(b.page('project'), b.net)).card.tiles[0].meta, 'Question · Closed', 'one that is closed still has its page')
  eq((await read(b.page('photo'), b.net)).card.panel.title, 'Alex Rivera', 'one from an account of ours')
  const n = feedbackNetwork('open', { first: (u) => (u.pathname === '/links/all' ? json({}, 500) : undefined) })
  const uncounted = await read(n.page('sunday'), n.net)
  eq([uncounted.settled, uncounted.card.tiles[0].foot], [false, ''], 'no count read: none is said')
})

await check('feedback a moderator hid, of another board or taken down gets the home card, byte for byte', async () => {
  const b = feedbackNetwork()
  const tove = b.person('tove')
  const elsewhere = { uri: `at://${tove.did}/${USERINPUT.discussion}/3elsewhere`, cid: 'bafy', value: { $type: USERINPUT.discussion, space: { uri: 'at://did:plc:other/app.userinput.space/3a' }, title: 'Another app’s board', createdAt: now.toISOString() } }
  b.fb.repos[tove.did][USERINPUT.discussion].push(elsewhere)
  for (const [why, address] of [
    ['hidden', b.page('spam')],
    ['on another board', `/feedback/${tove.did}/3elsewhere`],
    ['not there', `/feedback/${tove.did}/3nosuchrecord`],
    ['no key at all', `/feedback/${tove.did}/${encodeURIComponent('a/b')}`],
    ['nobody’s', '/feedback/did:plc:nobody7nobody7nobody7/3abc'],
  ]) {
    for (const depth of ['card', 'words']) {
      const got = await read(address, b.net, { depth })
      ok(isHome(got) && got.settled, `${why} (${depth}): the home card, settled`)
    }
  }
  const down = { first: (u) => (u.pathname.endsWith('/rpc/trackerapp_moderated') ? json({ dids: [tove.did], uris: [] }) : undefined) }
  const t = feedbackNetwork('open', down)
  ok(isHome(await read(t.page('sunday'), t.net)), 'from an account that isn’t shown')
  eq(rowsIn(await read('/feedback', t.net))[0], 'An Apple Watch app', 'nor is theirs on the board’s card')
  // Who hid what must be known: with a moderator's host silent, or more hidden than is read, it isn't.
  const lena = b.person('lena').did
  for (const [why, first] of [
    ['a moderator’s host down', (u) => (u.searchParams.get('repo') === lena && u.searchParams.get('collection') === USERINPUT.hide ? json({}, 502) : undefined)],
    ['a list of hides with no end', (u) => (u.searchParams.get('repo') === lena && u.searchParams.get('collection') === USERINPUT.hide ? json({ records: [{ uri: `at://${lena}/${USERINPUT.hide}/3a`, value: {} }], cursor: 'more' }) : undefined)],
    ['the index dark', (u) => (u.pathname.endsWith('/rpc/trackerapp_moderated') ? json({}, 500) : undefined)],
  ]) {
    const n = feedbackNetwork('open', { first })
    const got = await read(n.page('sunday'), n.net)
    ok(isHome(got) && !got.settled, `${why}: the home card, to be asked again`)
  }
})

await check('the plain public pages: their own heading and a line, with nothing read', async () => {
  const legal = repo('../src/screens/legal/LegalPage.jsx')
  const create = repo('../src/screens/auth/CreateAccount.jsx')
  for (const [page, title, source] of [['/privacy', 'Privacy policy', legal], ['/terms', 'Terms of use', legal], ['/contact', 'Contact', legal], ['/create-account', 'Create an account', create]]) {
    const net = network()
    const got = await read(page, net)
    eq([got.settled, got.card.kind, got.card.meta.title, got.card.words.text, net.asked], [true, 'plain', title, title, []], page)
    ok(got.card.meta.description && got.card.meta.description === got.card.words.sub, `${page}: a line on what is there`)
    ok(source.includes(title), `${page}: the heading is the page’s own`)
  }
})

/* ------------------------------------------------------------- the routing */

await check('vercel.json: link readers, and only they, get api/page.js, on the pages that have a card', () => {
  const { rewrites } = JSON.parse(repo('../vercel.json'))
  eq(rewrites[0], { source: '/s', destination: '/api/share' }, 'the share page first')
  eq(rewrites[rewrites.length - 1].destination, '/index.html', 'the app last')
  const paged = rewrites.filter((r) => r.destination.startsWith('/api/page'))
  eq(paged.map((r) => r.source), ['/profile/:tail*', '/challenge/:tail*', '/activity/:tail*', '/friends/groups', '/invite/:tail*', '/updates/:tail*', '/updates/:tail*', '/feedback/:tail*', '/:tail(privacy|terms|contact|create-account|community)'])
  // The news about the app (D-68) is also asked for by what checks that a
  // page and a record are the same thing, under any name: whatever isn't a
  // browser opening a page (they all say `sec-fetch-dest`) gets its tags.
  eq(paged[6].missing, [{ type: 'header', key: 'sec-fetch-dest' }], 'the updates: and by whoever is no browser')
  eq([paged[6].destination, paged[6].has], ['/api/page?path=/updates/:tail*', undefined])
  for (const r of paged.filter((r) => r.has)) {
    eq(r.destination, `/api/page?path=${r.source.replace(/\(.*\)$/, '')}`, 'the address handed over as `path`')
    eq([r.has.length, r.has[0].type, r.has[0].key], [1, 'header', 'user-agent'], `${r.source}: by its reader`)
    eq(r.has[0].value, paged[0].has[0].value, 'one rule for all of them')
  }
  // Every kind of card has a way in, and nothing else is sent.
  const sent = (address) => paged.some((r) => new RegExp(`^${r.source.replace('/:tail*', '(?:/.*)?').replace(':tail(', '(')}$`).test(address.split('?')[0]))
  for (const [address, kind] of [['/profile/alex.sample.org', 'profile'], [`/profile/alex.sample.org/${NS}.number/3abc`, 'tracker'], [`/challenge/${PREVIEW_DID}/3abc`, 'challenge'], [`/activity/${PREVIEW_DID}/3abc`, 'entry'], ['/friends/groups?group=longrun.sample.org', 'group'], ['/invite/alex.sample.org', 'invite'], ['/invite/alex.sample.org/group/longrun.sample.org', 'invite'], ['/updates', 'news'], ['/updates/3my3pe4rh2223', 'update'], ['/feedback', 'feedback'], [`/feedback/${PREVIEW_DID}/3abc`, 'feedbackItem'], ['/privacy', 'plain'], ['/terms', 'plain'], ['/contact', 'plain'], ['/create-account', 'plain'], ['/community', 'plain']]) {
    eq(P.previewTarget(address).kind, kind)
    ok(sent(address), `${address} is sent`)
  }
  for (const address of ['/', '/sign-in', '/settings', '/feedbacks', '/privacy/x', '/create-accounts', '/community/x', '/friends', '/trackers']) ok(!sent(address), `${address} is the app’s`)
  // Vercel matches the whole header: the rule says so itself.
  const rule = new RegExp(`^${paged[0].has[0].value}$`)
  const readers = [
    'Mozilla/5.0 (compatible; Bluesky Cardyb/1.1; +mailto:support@bsky.app)',
    'Slackbot-LinkExpanding 1.0 (+https://api.slack.com/robots)',
    'Mozilla/5.0 (compatible; Discordbot/2.0; +https://discordapp.com)',
    'Twitterbot/1.0',
    'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_11_1) AppleWebKit/601.2.4 (KHTML, like Gecko) Version/9.0.1 Safari/601.2.4 facebookexternalhit/1.1 Facebot Twitterbot/1.0',
    'facebookexternalhit/1.1 (+http://www.facebook.com/externalhit_uatext.php)',
    'WhatsApp/2.23.20.0 A',
    'TelegramBot (like TwitterBot)',
    'LinkedInBot/1.0 (compatible; Mozilla/5.0; Apache-HttpClient +http://www.linkedin.com)',
    'Mastodon/4.3.2 (http.rb/5.2.0; +https://mastodon.social/)',
    'Mozilla/5.0 (compatible; Googlebot/2.1; +http://www.google.com/bot.html)',
    'Mozilla/5.0 (compatible; bingbot/2.0; +http://www.bing.com/bingbot.htm)',
    'Iframely/1.3.1 (+https://iframely.com/docs/about)',
  ]
  const people = [
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36',
    'Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.1 Mobile/15E148 Safari/604.1',
    'Mozilla/5.0 (X11; Linux x86_64; rv:133.0) Gecko/20100101 Firefox/133.0',
    'Mozilla/5.0 (Linux; Android 14; Pixel 8) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36',
    'Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36 Edg/131.0.0.0',
    'Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 Twitter for iPhone/10.70',
    'Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/22B83 Instagram 359.0.0.27.77',
    'Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 [LinkedInApp]/9.30',
    'Mozilla/5.0 (iPhone; CPU iPhone OS 18_1 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 [FBAN/FBIOS;FBAV/490.0.0.0;FBBV/1;FBDV/iPhone15,2]',
  ]
  for (const ua of readers) ok(rule.test(ua), `a link reader: ${ua.slice(0, 60)}`)
  for (const ua of people) ok(!rule.test(ua), `a person’s browser: ${ua.slice(-50)}`)
})

await check('vercel.json: every address is the app’s but a file of the build’s, which is there or a 404', () => {
  const { rewrites, headers } = JSON.parse(repo('../vercel.json'))
  // Both sources are plain patterns (no :name), matched whole, as Vercel compiles them.
  const whole = (source) => new RegExp(`^${source}$`)
  const app = whole(rewrites[rewrites.length - 1].source)
  for (const a of ['/', '/trackers/board', '/check-in/evening', '/sign-in', '/privacy', '/assets', '/assetsabc', `/profile/alex.sample.org/${NS}.number/3abc/history`, '/profile/alex.sample.org/assets/x', '/some/page.js', '/api/nope']) ok(app.test(a), `${a} is the app’s`)
  for (const a of ['/assets/Home-Cwy5oINi.js', '/assets/index-DalZbzLc.css', '/assets/']) ok(!app.test(a), `${a} is not`)
  eq(headers.map((h) => [h.source, h.headers.map((x) => x.key)]), [['/assets/(.*)', ['Cache-Control']], ['/.well-known/site.standard.publication/(.*)', ['Content-Type']]], 'one header for the files, and plain text for the address that vouches for the updates (D-68)')
  // Vercel sends it with a 404 too, and a device that kept one can't install a
  // build that has the file until it runs out: long enough for the worker to
  // take what the page has just fetched, and no longer.
  const [, seconds] = /^public, max-age=(\d+)$/.exec(headers[0].headers[0].value) || []
  ok(seconds >= 300 && seconds <= 600, `kept for some minutes, a 404 with them: ${headers[0].headers[0].value}`)
  const kept = whole(headers[0].source)
  ok(kept.test('/assets/Home-Cwy5oINi.js'), 'that of a file of the build’s')
  for (const a of ['/', '/index.html', '/app.js', '/sw.js', '/registerSW.js', '/sw-push.js', '/manifest.webmanifest', '/favicon.svg', '/pwa-192.png']) ok(!kept.test(a), `${a} is checked every time`)
})

await check('index.html: the default tags, and the service worker leaves the functions alone', () => {
  for (const tag of ['<meta property="og:title" content="%APP_NAME%" />', '<meta property="og:description" content="%APP_DESCRIPTION%" />', '<meta property="og:image" content="%APP_ORIGIN%/api/og" />', '<meta name="twitter:card" content="summary_large_image" />']) {
    ok(SHELL.includes(tag), tag)
  }
  ok(!SHELL.includes('og:url'), 'no address of its own: the shell answers every address')
  const config = repo('../vite.config.js')
  ok(config.includes('APP_NAME|APP_DESCRIPTION|APP_ORIGIN') && config.includes('process.env.VITE_APP_URL || APP_ORIGIN'), 'vite.config.js fills them in')
  ok(/^https:\/\/[a-z0-9.-]+$/.test(APP_ORIGIN), 'the origin is https, with no trailing slash')
  ok(config.includes('navigateFallbackDenylist: [/^\\/s(?:[?#]|$)/, /^\\/api\\//, /^\\/\\.well-known\\//]'), '/api/ and /.well-known/ never falls back to the shell')
})

await check('og/board.js: every colour is a token’s, the light one, as tokens.css has it', async () => {
  const { readTokens } = await import('./icons/lib.mjs')
  const { light, dark } = readTokens()
  // A token as written, a var() followed.
  const valueOf = (read, name) => {
    let v = read(name)
    for (let i = 0; i < 4 && /^var\(--[\w-]+\)$/.test(v); i++) v = read(v.slice(6, -1))
    return v.toUpperCase()
  }
  const src = repo('../og/board.js')
  let named = 0
  let lines = 0
  for (const line of src.split('\n')) {
    const m = line.match(/'(#[0-9A-Fa-f]{6})',?\s*\/\/ ((?:--[\w-]+(?: \(dark\))?(?:, )?)+)/)
    if (!m) continue
    lines++
    for (const part of m[2].split(', ')) {
      const [, name, inDark] = part.match(/^--([\w-]+)( \(dark\))?$/)
      eq(m[1].toUpperCase(), valueOf(inDark ? dark : light, name), `--${name}${inDark ? ' in dark' : ''}`)
      named++
    }
  }
  ok(named >= 20, `the named colours were found (${named})`)
  const rows = [...src.matchAll(/^  (\w+): \{ tint: '(#\w{6})', ink: '(#\w{6})', mark: '(#\w{6})', soft: '(#\w{6})', mid: '(#\w{6})' \},$/gm)]
  eq(rows.map((r) => r[1]), ['brick', 'slate', 'mustard', 'moss', 'plum', 'kraft', 'grey'], 'the seven labels')
  for (const [, label, ...roles] of rows) {
    ['tint', 'ink', 'mark', 'soft', 'mid'].forEach((role, i) => eq(roles[i].toUpperCase(), valueOf(light, `${label}-${role}`), `--${label}-${role}`))
  }
  // Nothing else is a colour: every hex in the file is one of those.
  const all = src.match(/#[0-9A-Fa-f]{6}\b/g) || []
  eq(all.length, lines + rows.length * 5, 'no colour that names no token')
})

// A PNG's pixels (8 bits a channel, not interlaced: what resvg writes).
const { inflateSync } = await import('node:zlib')
function pixelsOf(buf) {
  let at = 8
  let w = 0
  let h = 0
  let bpp = 0
  const idat = []
  while (at < buf.length) {
    const len = buf.readUInt32BE(at)
    const tag = buf.toString('latin1', at + 4, at + 8)
    const data = buf.subarray(at + 8, at + 8 + len)
    if (tag === 'IHDR') {
      w = data.readUInt32BE(0)
      h = data.readUInt32BE(4)
      eq([data[8], data[12]], [8, 0], '8 bits a channel, not interlaced')
      bpp = data[9] === 6 ? 4 : data[9] === 2 ? 3 : 0
    }
    if (tag === 'IDAT') idat.push(data)
    at += 12 + len
  }
  ok(bpp, 'RGB or RGBA')
  const raw = inflateSync(Buffer.concat(idat))
  const stride = w * bpp
  const out = Buffer.alloc(stride * h)
  for (let y = 0; y < h; y++) {
    const filter = raw[y * (stride + 1)]
    for (let x = 0; x < stride; x++) {
      const a = x >= bpp ? out[y * stride + x - bpp] : 0
      const b = y ? out[(y - 1) * stride + x] : 0
      const c = x >= bpp && y ? out[(y - 1) * stride + x - bpp] : 0
      let p = 0
      if (filter === 1) p = a
      else if (filter === 2) p = b
      else if (filter === 3) p = (a + b) >> 1
      else if (filter === 4) {
        const q = a + b - c
        const [pa, pb, pc] = [Math.abs(q - a), Math.abs(q - b), Math.abs(q - c)]
        p = pa <= pb && pa <= pc ? a : pb <= pc ? b : c
      }
      out[y * stride + x] = (raw[y * (stride + 1) + 1 + x] + p) & 255
    }
  }
  return { w, h, at: (x, y) => out.readUIntBE(y * stride + x * bpp, 3) }
}

// Satori never starts a line with a word led by "@", "#", "-" and a few
// more, so a title or a bio of handles once ran out of its box and off the
// card. Seen in the picture itself: the strip between the panel and the
// tiles, and the one between the tiles and the card's edge, hold only the
// canvas.
await check('api/og.js: a line turns before a handle, a tag or a dash, and nothing is drawn past its box', async () => {
  try {
    use(network())
    const marks = '@alpha.example @beta.example #running #coffee - and @gamma.example :) #more'
    const q = `?${new URLSearchParams({ kind: 'log', title: marks, subtitle: `Brought to you by the team at @bsky.example: ${marks} and then some more of it` })}`
    const card = P.shareCard(Object.fromEntries(new URLSearchParams(q)))
    eq([card.panel.title, card.tiles[0].words.includes('@alpha.example')], [marks, true], 'the title is the panel’s, the subtitle the tile’s words')
    const px = pixelsOf(await png(q, DAY))
    eq([px.w, px.h], [1200, 630], 'the card’s size')
    const canvas = px.at(2, 2)
    const strip = (x0, x1) => {
      for (let y = 0; y < px.h; y++) for (let x = x0; x <= x1; x++) if (px.at(x, y) !== canvas) return `${x},${y}`
      return null
    }
    eq(strip(478, 488), null, 'between the panel and the tiles')
    eq(strip(1166, 1198), null, 'between the tiles and the edge')
    ok(px.at(60, 300) !== canvas && px.at(600, 300) !== canvas, 'and the panel and the tile are where they are taken to be')
  } finally {
    globalThis.fetch = realFetch
  }
})

await check('api/og.js: an invite’s card, its face and its longest words inside the panel', async () => {
  try {
    use(network())
    for (const [name, rel] of [['app', ''], ['challenge', `/challenge/${PREVIEW_DID}/${rkeyOf(AUTUMN)}`], ['group', `/group/${GROUP.handle}`]]) {
      const buf = await png(path(`/invite/${H}${rel}`), HOUR)
      if (process.env.CARDS_OUT) writeFileSync(`${process.env.CARDS_OUT}/invite-${name}.png`, buf)
      const px = pixelsOf(buf)
      const canvas = px.at(2, 2)
      for (let y = 0; y < px.h; y += 3) ok(px.at(483, y) === canvas && px.at(1182, y) === canvas, `${name}: nothing past a box at ${y}`)
    }
    // The longest it can be: a long name, a long challenge, a long rule, over the face.
    const person = P.personOf({ profile: { displayName: 'Wilhelmina Montgomery-Featherstonehaugh of Ashby', handle: 'wilhelmina.sample.org' } })
    const long = P.challengeCard({ challenge: { ...AUTUMN, value: { ...AUTUMN.value, name: 'A hundred and fifty kilometres before the snow comes', startDate: '2026-10-01', endDate: '2026-12-31' } }, standings: null, people: 1234 })
    const card = P.challengeInviteCard({ card: { ...long, panel: { ...long.panel, sub: 'First to run a hundred and fifty kilometres in all', sub2: '1,234 people · 1 Oct to 31 Dec' } }, person })
    const { drawCard } = await import('../og/board.js')
    eq(card.panel.eyebrow, 'Wilhelmina… invited you to', 'the name gives way, never the words')
    const { ImageResponse } = await import('@vercel/og')
    const buf = Buffer.from(await new ImageResponse(drawCard(card, {}), { width: 1200, height: 630 }).arrayBuffer())
    if (process.env.CARDS_OUT) writeFileSync(`${process.env.CARDS_OUT}/invite-long.png`, buf)
    const px = pixelsOf(buf)
    for (let x = 0; x < 478; x += 2) ok(px.at(x, 10) === px.at(2, 2) && px.at(x, 620) === px.at(2, 2), `nothing over or under the panel at ${x}`)
  } finally {
    globalThis.fetch = realFetch
  }
})

await check('api/og.js and api/page.js: feedback and the plain pages draw, and nothing runs past its box', async () => {
  try {
    const b = feedbackNetwork()
    use(b.net)
    const home = await png('', DAY)
    const board = await png(path('/feedback'), HOUR)
    const item = await png(path(b.page('sunday')), HOUR)
    const privacy = await png(path('/privacy'), HOUR)
    const create = await png(path('/create-account'), HOUR)
    const all = [home, board, item, privacy, create]
    eq(new Set(all.map((x) => x.toString('base64'))).size, all.length, 'each draws a card of its own')
    ok((await png(path(b.page('spam')), HOUR)).equals(home), 'a hidden one: the home card')
    const ask = async (address) => (await page(new Request(`${APP}/api/page?path=${address}`, { headers: { 'user-agent': 'Twitterbot/1.0' } }))).text()
    const html = await ask('/feedback/')
    ok(html.includes('<title>Feedback · Ethogram</title>') && html.includes(`content="${APP}/api/og?path=${encodeURIComponent('/feedback')}"`) && html.includes(`<link rel="canonical" href="${APP}/feedback">`), 'the board’s tags')
    const one = await ask(b.page('sunday'))
    ok(one.includes('<meta property="og:title" content="Let a week start on Sunday · Feedback">') && one.includes(`path=${encodeURIComponent(b.page('sunday'))}"`), 'and one piece’s')
    // Long words, handles and dashes in every place a card has for them.
    const tove = b.person('tove')
    const long = 'Say @alpha.example and @beta.example - #running #coffee when a weekly goal is counted :) and Donaudampfschifffahrtsgesellschaftskapitän'
    for (const r of b.fb.repos[tove.did][USERINPUT.discussion]) Object.assign(r.value, { title: long, body: `${long} ${long}` })
    for (const address of ['/feedback', b.page('sunday')]) {
      const px = pixelsOf(await png(path(address), HOUR))
      const canvas = px.at(2, 2)
      for (const [x0, x1] of [[478, 488], [1166, 1198]]) for (let y = 0; y < px.h; y++) for (let x = x0; x <= x1; x++) if (px.at(x, y) !== canvas) throw new Error(`${address}: ink at ${x},${y}`)
    }
  } finally {
    globalThis.fetch = realFetch
  }
})

await check('og/board.js: no text is handed over whole with such a word in it, and a cut text ends in an ellipsis', async () => {
  const B = await import('../og/board.js')
  const bio = 'An open protocol. Brought to you by the team at @bsky.example: @alex.example and @jim.example - #atproto #dev and friends :) (more)'
  const model = (words) => ({ kind: 'profile', panel: { person: { initials: 'JE' }, title: 'Jane - she/her #running @ the lab', sub: '@jane.example - a sub #line' }, layout: 'words', color: 'none', tiles: [], words: { text: words } })
  const strings = []
  const flows = []
  const walk = (node) => {
    if (Array.isArray(node)) return node.forEach(walk)
    if (!node || typeof node !== 'object') return
    const kids = node.props?.children
    if (typeof kids === 'string') strings.push(kids)
    if (node.props?.style?.flexWrap === 'wrap') flows.push(node)
    walk(kids)
  }
  walk(B.drawCard(model(bio)))
  ok(strings.length > 20 && flows.length === 3, `the title, the sub and the bio are flowed (${flows.length})`)
  for (const s of strings) ok(!/\s[,.!?:\-@)>\]}%#]/.test(s), `no block holds a word led by a mark: ${s}`)
  const said = (flow) => flow.props.children.map((k) => k.props.children).join(' ')
  eq(said(flows[2]), bio, 'a text that fits is whole')
  // One that doesn't fit: cut at a word, the ellipsis in place of what the word ended with, its rows within its lines.
  flows.length = 0
  walk(B.drawCard(model(`${bio} ${bio} ${bio}`)))
  const long = flows[2]
  const words = long.props.children.map((k) => k.props.children)
  ok(words.length < bio.split(' ').length * 3 && /[^,.;:!?\-]…$/.test(words[words.length - 1]), `cut, ending “${words[words.length - 1]}”`)
  ok(`${bio} ${bio} ${bio}`.startsWith(said(long).slice(0, -1).replace(/…$/, '')), 'and what is left is the start of it')
  const st = long.props.style
  let rows = 0
  let x = 0
  for (const kid of long.props.children) {
    const outer = Math.min(B.widthOf(kid.props.children, st.fontSize, st.fontFamily, st.letterSpacing), kid.props.style.maxWidth) + kid.props.style.marginRight
    if (!x || x + outer > kid.props.style.maxWidth) rows += 1
    x = !x || x + outer > kid.props.style.maxWidth ? outer : x + outer
  }
  eq([rows, st.maxHeight, st.overflow], [5, Math.ceil(st.fontSize * st.lineHeight * 5), 'hidden'], 'five lines of it, and anything past them clipped')
  // A text with no such word is Satori's own block, with its own ellipsis.
  strings.length = 0
  flows.length = 0
  walk(B.drawCard({ ...model('Runner. Reader. Writes about birds.'), panel: { person: { initials: 'JE' }, title: 'Jane Example', sub: '@jane.example' } }))
  eq(flows.length, 0, 'plain words are not flowed')
  // A flowed text's size is picked by the widths it is drawn with: a handle that fits a line at a smaller size is not broken at a larger one.
  flows.length = 0
  walk(B.drawCard({ ...model('Runner.'), panel: { eyebrow: 'Invitation', title: 'Join @sample.example on Ethogram' } }))
  const name = flows[0]
  eq(said(name), 'Join @sample.example on Ethogram', 'a title with a handle in it is whole')
  const ns = name.props.style
  ok(name.props.children.every((k) => B.widthOf(k.props.children, ns.fontSize, ns.fontFamily, ns.letterSpacing) <= k.props.style.maxWidth), `and no word of it is wider than its line (at ${ns.fontSize}px)`)
})

// The widths a flowed text is cut by are the faces' own: each latin file's
// advances for U+0020 to U+007E, read from its `cmap` and `hmtx`.
await check('og/board.js: the two faces’ widths are their font files’', async () => {
  const B = await import('../og/board.js')
  const advancesIn = (file) => {
    const b = readFileSync(new URL(file, import.meta.url))
    eq(b.toString('latin1', 0, 4), 'wOFF', file)
    const tables = {}
    for (let i = 0; i < b.readUInt16BE(12); i++) {
      const o = 44 + i * 20
      const [from, packed, whole] = [b.readUInt32BE(o + 4), b.readUInt32BE(o + 8), b.readUInt32BE(o + 12)]
      tables[b.toString('latin1', o, o + 4)] = packed < whole ? inflateSync(b.subarray(from, from + packed)) : b.subarray(from, from + packed)
    }
    const { head, hhea, hmtx, cmap } = tables
    const perEm = head.readUInt16BE(18)
    const metrics = hhea.readUInt16BE(34)
    let sub = -1
    for (let i = 0; i < cmap.readUInt16BE(2) && sub < 0; i++) {
      const at = cmap.readUInt32BE(4 + i * 8 + 4)
      if (cmap.readUInt16BE(at) === 4) sub = at
    }
    ok(sub >= 0, `${file}: a format 4 cmap`)
    const segs = cmap.readUInt16BE(sub + 6) / 2
    const [ends, starts, deltas, ranges] = [sub + 14, sub + 16 + segs * 2, sub + 16 + segs * 4, sub + 16 + segs * 6]
    const glyphOf = (c) => {
      for (let i = 0; i < segs; i++) {
        if (cmap.readUInt16BE(ends + i * 2) < c) continue
        const start = cmap.readUInt16BE(starts + i * 2)
        if (start > c) return 0
        const delta = cmap.readUInt16BE(deltas + i * 2)
        const range = cmap.readUInt16BE(ranges + i * 2)
        if (!range) return (c + delta) & 0xffff
        const g = cmap.readUInt16BE(ranges + i * 2 + range + (c - start) * 2)
        return g ? (g + delta) & 0xffff : 0
      }
      return 0
    }
    return Array.from({ length: 95 }, (_, i) => {
      const g = glyphOf(0x20 + i)
      ok(g, `${file}: a glyph for U+${(0x20 + i).toString(16)}`)
      return Math.round((hmtx.readUInt16BE(Math.min(g, metrics - 1) * 4) * 1000) / perEm)
    })
  }
  const loaded = repo('../api/og.js')
  for (const [face, file] of [['display', 'gabarito/files/gabarito-latin-800-normal.woff'], ['text', 'rethink-sans/files/rethink-sans-latin-500-normal.woff']]) {
    ok(loaded.includes(`../node_modules/@fontsource/${file}`), `api/og.js loads ${file}`)
    eq(B.ADVANCES[face], advancesIn(`../node_modules/@fontsource/${file}`), face)
  }
  eq([B.widthOf('Ab c', 100, B.DISPLAY), B.widthOf('Ab c', 100, B.TEXT, 2)].map((n) => Math.round(n * 10)), [651 + 572 + 260 + 511, 679 + 613 + 248 + 557 + 80], 'a word’s width is its characters’, and the spacing after each')
})

await check('copy: no em dashes in anything a card says', async () => {
  const cards = [P.homeCard(), P.groupCard({ handle: GROUP.handle }), P.shareCard({ kind: 'streak', title: 'Meditate', value: '21', unit: 'days' })]
  for (const a of [`/profile/${H}`, pageOf('number', 'Run'), pageOf('time', 'Reading'), pageOf('project', 'Kitchen reno'), `/challenge/${PREVIEW_DID}/${rkeyOf(AUTUMN)}`, activity('number', 'Run'), '/privacy', '/terms', '/contact', '/create-account', '/community']) cards.push((await read(a)).card)
  const b = feedbackNetwork()
  for (const a of ['/feedback', b.page('sunday'), b.page('picture')]) cards.push((await read(a, b.net)).card)
  cards.push(P.feedbackCard())
  for (const c of cards) ok(!/—/.test(wordsOf(c)), `no em dash: ${wordsOf(c).slice(0, 80)}`)
})

console.log('')
if (failed) {
  console.error(`check-link-previews: ${failed} of ${failed + passed} checks FAILED`)
  process.exit(1)
}
console.log(`check-link-previews: ${passed} checks passed`)
