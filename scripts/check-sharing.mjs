#!/usr/bin/env node
/**
 * check-sharing — asserts the Bluesky sharing models (plan P6.14):
 *
 *   utils/shareText.js     the payload builders (each link a page's own address
 *                          and the ?ref code, no more): the check-in summary (public
 *                          answers only, the budget, the streak), the plain
 *                          invite (the ?ref link), challenge invites (never in
 *                          a space; mentions cleaned), boards and charts
 *   utils/shareCompose.js  the composer's rules: what blocks Post and why, the
 *                          budget's words, the privacy sentence (a settings
 *                          preview reads the visibility on screen, saved or
 *                          not), the first-run line, Copy link's words, the
 *                          post's bsky.app address
 *   utils/shareBoard.js    a board's and a chart's post, from the fixture's boards
 *   utils/shareLog.js      an auto-share's figure: a summed goal in its own
 *                          window ("Run this week: 14.1 of 20 km"), and
 *                          shareText#accountabilityPost with the figure off
 *                          (no figure in the text, the card or the OG image);
 *                          a measured amount (D-24) in the composer's units,
 *                          their pin honoured (D-25), free text unchanged
 *   private fields (P8.3)  a form's column off your profile or in a private
 *                          space never reaches a post: the summary names rows
 *                          only from a public naming column, else counts them
 *                          (shareText#datasetShareLine); a chart whose figure
 *                          reads such a column, a total over one, a goal that
 *                          does, or a column kept in a row's part is held back
 *                          and named (shareBoard#chartHeldBack); a form with
 *                          no column visibility posts exactly as before
 *   workouts (P8.5)        the summary's workout line says how far in the
 *                          sport's past ("Ran 10.2 km in 52:10", "Ran 15.2
 *                          km across 2 runs"), from public columns only: a
 *                          moving time not public drops "in 52:10", a
 *                          distance not public (or in a space) posts the
 *                          count ("2 runs"); an auto-share posts no figure
 *   routes (P8.6)          the summary's OG card carries `route` (the
 *                          stored public route made coarse: og.js
 *                          #ogRouteParam, clear of the original ends by the
 *                          trim) and `color` only when exactly one shared
 *                          answer has a PUBLIC route; private, space and
 *                          unlisted never; no route, the payload as before;
 *                          api/share.js forwards both, api/og.js draws the
 *                          line in Node and ignores a route it won't take
 *   app/Composer.jsx       only a post says yes to a first-run preview (no
 *                          markTrackerShared on any other way out)
 *   services/postService   a composed post: mentions become facets at the right
 *                          UTF-8 byte offsets, and a message the composer's
 *                          budget accepts is never cut
 *
 * Runs against the preview fixture (scripts/preview/fixture.mjs, Alex
 * Rivera's week) at the artboards' moment.
 *
 *   node scripts/check-sharing.mjs     → exits 0, prints a line per check
 */
import { spawnSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'

// A pinned zone and the artboards' locale, so the fixture reads the same days everywhere.
if (process.env.CHECK_SHARING_CHILD !== '1') {
  const r = spawnSync(process.execPath, [fileURLToPath(import.meta.url), ...process.argv.slice(2)], {
    stdio: 'inherit',
    env: { ...process.env, CHECK_SHARING_CHILD: '1', TZ: 'Europe/London', LC_ALL: 'en_GB.UTF-8', LANG: 'en_GB.UTF-8' },
  })
  process.exit(r.status ?? 1)
}

const { buildFixture, ARTBOARD_NOW, PREVIEW_DID } = await import('./preview/fixture.mjs')
const T = await import('../src/utils/shareText.js')
const C = await import('../src/utils/shareCompose.js')
const B = await import('../src/utils/shareBoard.js')
const L = await import('../src/utils/shareLog.js')
const U = await import('../src/utils/units.js')
const { readFileSync } = await import('node:fs')
const { postBudget, utf8Len, POST_MAX_GRAPHEMES } = await import('../src/utils/richtext.js')
const { ogImageUrl } = await import('../src/utils/og.js')
const { buildAppLink } = await import('../src/utils/appLink.js')
const { entryLink, inviteLink, trackerLink } = await import('../src/screens/friends/share.js')
const RS = await import('../src/utils/recordShare.js')
const { feedItemFromRecords } = await import('../src/utils/feedItem.js')
const { previewTarget } = await import('../src/utils/pagePreview.js')
const { sendComposedPost } = await import('../src/services/postService.js')
const { widgetTile } = await import('../src/utils/dashboard.js')
const { sessionRows } = await import('../src/utils/checkinFlow.js')
const { joinPart, partRecordUri } = await import('../src/utils/fieldPrivacy.js')
const { buildSpaceUri } = await import('../src/utils/spaceUri.js')
const { SPACE_TYPES, PERSONAL_SKEY } = await import('../src/constants/spaces.js')
const { TRACKER_COLLECTIONS, buildAtUri } = await import('../src/services/trackerService.js')
const Wk = await import('../src/utils/workout.js')
const R = await import('../src/utils/route.js')
const { broadcastRoute } = await import('../src/utils/fieldPrivacy.js')
const { ogRouteParam } = await import('../src/utils/og.js')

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
  const A = JSON.stringify(a)
  const B2 = JSON.stringify(b)
  if (A !== B2) throw new Error(`${msg ? `${msg}: ` : ''}expected ${B2}, got ${A}`)
}
function ok(cond, msg) {
  if (!cond) throw new Error(msg)
}
const points = (s) => Array.from(String(s || '')).length
const params = (link) => new URL(link, 'https://app.test').searchParams
const pathOf = (link) => new URL(link, 'https://app.test').pathname
// A link is a page's address and who shared it, and nothing else: no /s, no title, no figure (P19.3).
const plainLink = (link, path, ref) => {
  eq(pathOf(link), path, 'the link is the page’s own address')
  eq([...params(link)], ref ? [['ref', ref]] : [], 'and carries the referral code alone')
}

const now = new Date(ARTBOARD_NOW)
const fx = buildFixture(PREVIEW_DID, now, { variant: 'dashboards' })
const st = fx.snapshot
const tracker = (name) => st.trackers.find((t) => t.value.name === name)
const run = tracker('Run')
const mood = tracker('Mood')
const water = tracker('Water')
const stretch = tracker('Stretch')
const session = { did: PREVIEW_DID, handle: 'alexrivera.bsky.social' }
const SPACE = `at:space/${PREVIEW_DID}/app.ethogram.personal/self`
const pulse = { uri: `${SPACE}/${PREVIEW_DID}/app.ethogram.number/p1`, space: SPACE, value: { name: 'Resting pulse', visibility: 'public' } }
const MIRA = 'did:plc:mira7okafor7fixturez'

// Every string a payload carries into a post or a card.
const words = (p) => [p?.message, p?.embed?.external?.title, p?.embed?.external?.description].filter(Boolean).join('\n')

/* ---------------------------------------------------------------- trackers */

await check('shareableTracker: public and in your repo only', () => {
  ok(run.value.visibility === 'public' && mood.value.visibility === 'unlisted', 'the fixture: Run public, Mood off your profile')
  ok(T.shareableTracker(run), 'a public tracker')
  ok(!T.shareableTracker(mood), 'off your profile: never')
  ok(!T.shareableTracker(pulse), 'in a space, even marked public: never')
  ok(!T.shareableTracker({ uri: pulse.uri, value: { visibility: 'public' } }), 'a space-form uri alone is enough')
  ok(!T.shareableTracker(null) && !T.shareableTracker({ value: {} }), 'nothing, or no visibility')
})

/* ------------------------------------------------------ the check-in summary */

const answers = [
  { tracker: water, text: '8 of 8' },
  { tracker: stretch, text: 'Done' },
  { tracker: mood, text: 'Good' },
  { tracker: run, text: '5.9 km' },
  { tracker: pulse, text: '52 bpm' },
]

await check('checkinSummaryPayload: only the public answers, the rest named as left out', () => {
  const p = T.checkinSummaryPayload({ name: 'Evening check-in', answers, session })
  eq(p.message, 'Evening check-in done.\nWater: 8 of 8\nStretch: Done\nRun: 5.9 km', 'the message')
  ok(!/Mood|Good|pulse|52 bpm/.test(words(p)), 'nothing of Mood or the space tracker in the post or the card')
  eq(p.omitted, ['Mood', 'Resting pulse'], 'what was left out')
  ok(p.kind === 'log' && p.embed.external.uri === p.link, 'a log post with its card')
  eq(p.embed.external.title, 'Evening check-in · Ethogram', 'the card title')
  ok(p.embed.external.description.startsWith('Water, Stretch, Run. '), `the card names the public trackers (${p.embed.external.description})`)
  ok(!('mentions' in p) || !p.mentions?.length, 'no mentions')
})

await check('checkinSummaryPayload: the link carries your referral and lands on your profile', () => {
  const p = T.checkinSummaryPayload({ name: 'Evening check-in', answers, session })
  eq(p.link, '/profile/alexrivera.bsky.social?ref=alexrivera.bsky.social', 'the link as it is copied')
  plainLink(p.link, '/profile/alexrivera.bsky.social', 'alexrivera.bsky.social')
  eq(p.ogImageUrl, ogImageUrl({ kind: 'log', title: 'Evening check-in', subtitle: 'Water · Stretch · Run', handle: session.handle }), 'the OG image')
  const byDid = T.checkinSummaryPayload({ name: 'Evening check-in', answers, session: { did: PREVIEW_DID } })
  plainLink(byDid.link, `/profile/${PREVIEW_DID}`, PREVIEW_DID)
})

await check('checkinSummaryPayload: nothing public, the check-in alone; nothing answered, nothing offered', () => {
  const p = T.checkinSummaryPayload({ name: 'Evening check-in', answers: [{ tracker: mood, text: 'Good' }], streak: '24 days', session })
  eq(p.message, 'Evening check-in done.\nCheck-in streak: 24 days.', 'only Mood: the check-in and the streak, no answer')
  ok(p.omittedAll === true && !/Mood|Good/.test(words(p)), 'nothing of Mood, and it says the answers are left out')
  eq(params(p.ogImageUrl).get('subtitle'), null, 'no tracker names on the OG card')
  eq(C.composerPrivacy({ payload: p }), 'Bluesky posts are public, so your answers are left out.', 'the composer says why')
  const space = T.checkinSummaryPayload({ name: 'Evening check-in', answers: [{ tracker: pulse, text: '52' }], session })
  ok(space.omittedAll && !/pulse|52/i.test(words(space)), 'only a space tracker: the check-in alone')
  ok(T.checkinSummaryPayload({ answers: [], session }) === null, 'no answers: null')
  ok(T.checkinSummaryPayload({ answers: [{ tracker: run, text: '  ' }], session }) === null, 'an answer with no reading: null')
  ok(!T.checkinSummaryPayload({ name: 'Evening check-in', answers, session }).omittedAll, 'some public: not omittedAll')
})

await check('checkinSummaryPayload: an entry moved off your profile on its own stays out', () => {
  const offEntry = [{ rkey: 'x', value: { visibility: 'unlisted' } }]
  const p = T.checkinSummaryPayload({ name: 'Evening check-in', answers: [{ tracker: run, text: '5.9 km', entries: offEntry }, { tracker: water, text: '8 of 8', entries: [{ value: { visibility: 'public' } }] }], session })
  eq(p.message, 'Evening check-in done.\nWater: 8 of 8', 'Run’s entry is off your profile')
  eq(p.omitted, ['Run'], 'and named')
  ok(!T.shareableAnswer({ tracker: run, text: '5.9 km', entries: offEntry }) && T.shareableAnswer({ tracker: run, text: '5.9 km', entries: [] }), 'shareableAnswer')
})

await check('checkinSummaryPayload: an earlier day, and the streak only when given', () => {
  const p = T.checkinSummaryPayload({ name: 'Evening check-in', dateLabel: 'Saturday 17 October', answers: [{ tracker: run, text: '6.1 km' }], streak: '24 days', session })
  eq(p.message, 'Evening check-in, Saturday 17 October.\nRun: 6.1 km\nCheck-in streak: 24 days.', 'the message')
  ok(!/streak/i.test(T.checkinSummaryPayload({ name: 'Evening check-in', answers: [{ tracker: run, text: '6.1 km' }], session }).message), 'no streak unless the caller passes it (D-10)')
})

await check('checkinSummaryPayload: fits a post; what doesn’t fit is counted', () => {
  const many = Array.from({ length: 12 }, (_, i) => ({ tracker: { uri: `at://${PREVIEW_DID}/app.ethogram.number/t${i}`, value: { name: `Tracker number ${i + 1}`, visibility: 'public' } }, text: 'x'.repeat(80) }))
  const p = T.checkinSummaryPayload({ name: 'Evening check-in', answers: many, streak: '24 days', session })
  ok(points(p.message) <= POST_MAX_GRAPHEMES, `within the limit (${points(p.message)})`)
  ok(postBudget(p.message, []).used <= POST_MAX_GRAPHEMES, 'and within the composer’s budget')
  const m = /And (\d+) more\./.exec(p.message)
  ok(m, `the rest is counted: ${p.message}`)
  const lines = p.message.split('\n').filter((l) => l.startsWith('Tracker number'))
  eq(lines.length + Number(m[1]), 12, 'every answer is a line or counted')
  ok(lines.every((l) => points(l.split(': ')[1]) <= T.SUMMARY_ANSWER_MAX), 'a long reading is clipped')
  ok(p.message.endsWith('Check-in streak: 24 days.'), 'the streak survives the cut')
})

/* ------------------------------------------------------------- the invite */

await check('referralInvitePayload: the invite, the card and the ?ref link', () => {
  const p = T.referralInvitePayload({ session })
  eq(p.kind, 'invite', 'kind')
  eq(p.message, T.referralInviteText(), 'referralInviteText')
  ok(!/—/.test(p.message), 'no em dash')
  eq(p.link, '/invite/alexrivera.bsky.social', 'an address of its own that says who is inviting (D-78)')
  eq(inviteLink(session), p.link, 'the same link Share gives')
  eq(inviteLink({ did: PREVIEW_DID }), `/invite/${PREVIEW_DID}`, 'by DID where there is no handle')
  eq(inviteLink(null), '/', 'signed out it is the app’s address')
  eq(p.ogImageUrl, ogImageUrl({ path: p.link }), 'the picture is that address’s own card')
  ok(JSON.stringify(p.embed) === JSON.stringify(T.inviteCardEmbed({ link: p.link, handle: 'alexrivera.bsky.social' })), 'inviteCardEmbed')
  eq(p.embed.external.title, 'Join @alexrivera.bsky.social on Ethogram', 'the card title')
  eq(T.referralInvitePayload({ session: { did: PREVIEW_DID } }).embed.external.title, 'Join on Ethogram', 'no handle: no stray space')
  eq(T.referralInvitePayload({ session: { did: PREVIEW_DID } }).link, `/invite/${PREVIEW_DID}`, 'the DID refers when there is no handle')
  eq(T.referralInvitePayload({ session: { did: PREVIEW_DID, handle: '@alex.test' } }).link, '/invite/alex.test', 'the "@" is dropped')
  ok(T.referralInvitePayload({}) === null && T.referralInvitePayload({ session: null }) === null, 'no session, no code, nothing')
})

/* ------------------------------------------------------------ challenges */

const autumn = st.challenges.find((c) => c.value.name === 'Autumn kilometres')

await check('challengeInvitePayload: mentions cleaned; never for a challenge in a space', () => {
  const p = T.challengeInvitePayload({
    challenge: autumn,
    mentions: [{ did: MIRA, handle: '@mira.test' }, { did: MIRA, handle: 'mira.test' }, { did: 'did:plc:x', handle: '' }, null],
    session,
  })
  eq(p.mentions, [{ did: MIRA, handle: 'mira.test' }], 'one per DID, no "@", none without a handle')
  eq(p.subject, autumn.uri, 'names the challenge')
  ok(T.challengeInvitePayload({ challenge: { uri: `${SPACE.replace('personal/self', 'group/g1')}/${PREVIEW_DID}/app.ethogram.challenge/c1`, value: autumn.value }, session }) === null, 'a space-form uri: null')
  ok(T.challengeInvitePayload({ challenge: { ...autumn, space: SPACE }, session }) === null, 'a record with a space: null')
  eq(p.link, `/invite/alexrivera.bsky.social/challenge/${PREVIEW_DID}/${autumn.uri.split('/').at(-1)}`, 'an invite to it, naming who asks (D-78)')
  eq(p.ogImageUrl, ogImageUrl({ path: p.link }), 'with that address’s card')
  ok(p.message.startsWith('I started a challenge on Ethogram'), 'made by the one inviting')
  ok(T.challengeInvitePayload({ challenge: { ...autumn, uri: autumn.uri.replace(PREVIEW_DID, MIRA) }, session }).message.startsWith('I’m in a challenge on Ethogram'), 'or only joined')
  eq(T.challengeInvitePayload({ challenge: autumn }).link, `/challenge/${PREVIEW_DID}/${autumn.uri.split('/').at(-1)}`, 'with nobody to credit, its page')
  // One won on days says how (D-67).
  const weeks = { ...autumn, value: { ...autumn.value, winBy: 'periods', goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } } } }
  ok(T.challengeInvitePayload({ challenge: weeks, session }).message.includes('the most 3-day weeks'), 'what wins, in words')
})

await check('groupInvitePayload: the group’s own invite, or nothing', () => {
  const p = T.groupInvitePayload({ session, group: { did: MIRA, handle: 'longrun.ethogram.app', name: 'Long Run Club' } })
  eq(p.link, '/invite/alexrivera.bsky.social/group/longrun.ethogram.app')
  eq(inviteLink(session, { kind: 'group', actor: 'longrun.ethogram.app' }), p.link, 'the link Share gives')
  eq(p.ogImageUrl, ogImageUrl({ path: p.link }))
  ok(p.message.includes('Long Run Club') && p.embed.external.title === 'Join Long Run Club on Ethogram', 'its name')
  eq(T.groupInvitePayload({ session, group: { did: MIRA, name: 'X' } }).link, `/invite/alexrivera.bsky.social/group/${MIRA}`, 'by DID where its handle isn’t known')
  for (const bad of [{ session }, { session: null, group: { did: MIRA } }, { session, group: { handle: 'nope' } }, { session, group: { handle: SPACE } }]) ok(T.groupInvitePayload(bad) === null, 'nothing to link')
})

/* ---------------------------------------------------------- boards, charts */

await check('widgetSharePayload: never for a tracker off your profile or in a space', () => {
  const headline = { value: '3.3', sublabel: 'average, last 30 days' }
  ok(T.widgetSharePayload({ heading: 'Mood', headline, session, tracker: mood }) === null, 'Mood: null')
  ok(T.widgetSharePayload({ heading: 'Pulse', headline, session, tracker: pulse }) === null, 'a space tracker: null')
  const p = T.widgetSharePayload({ heading: 'Run', headline: { value: '14.1', unit: 'km' }, session, tracker: run })
  eq(p.message, 'Run: 14.1 km', 'a public one')
  eq(p.subject, run.uri, 'names its tracker')
})

await check('shareBoard: a chart’s post is its tile’s figure, linking to its tracker; a board’s lists the public charts', () => {
  const weekly = st.dashboards.find((d) => d.value.title === 'Weekly review')
  ok(weekly, 'the fixture board')
  const chart = (t) => st.widgets.find((w) => w.value.dashboard === weekly.uri && w.value.tracker === t.uri)
  const runChart = chart(run)
  const moodChart = chart(mood)
  const entries = (t) => st.entriesByTracker[t.uri] || []
  const m = widgetTile(runChart, run, entries(run))
  const p = B.chartSharePayload({ widget: runChart, tracker: run, entries: entries(run), session })
  ok(p && p.message.startsWith(`${m.heading}: ${m.value}`), `the tile's figure (${p?.message})`)
  const [, did, nsid, rkey] = /^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/.exec(run.uri)
  plainLink(p.link, `/profile/${did}/${nsid}/${rkey}`, 'alexrivera.bsky.social') // its tracker's public page, not your Board
  ok(B.chartShareable(runChart, run, entries(run)), 'Run’s chart can be posted')
  ok(B.chartSharePayload({ widget: moodChart, tracker: mood, entries: entries(mood), session }) === null && !B.chartShareable(moodChart, mood, entries(mood)), 'Mood’s never')
  ok(B.chartSharePayload({ widget: runChart, tracker: null, session }) === null, 'a chart whose tracker is gone: null')
  const b = B.boardSharePayload({ dashboard: weekly, widgets: st.widgets, trackers: st.trackers, entriesByTracker: st.entriesByTracker, session })
  const lines = b.message.split('\n')
  eq(lines[0], 'Weekly review:', 'the board’s name heads it')
  ok(lines.includes(B.chartLine(runChart, run, entries(run))), `Run’s figure as its tile shows it (${b.message})`)
  ok(!/Mood/.test(words(b)), 'nothing of Mood in the post or the card')
  ok(b.embed.external.description.endsWith('. Track anything in your life, alone or with friends.'), `the card ends on the app’s one line (${b.embed.external.description})`)
  eq(b.omitted, ['Mood'], 'Mood named as left out')
  eq(C.composerPrivacy({ payload: b }), 'Bluesky posts are public, so Mood is left out.', 'and the composer says so')
  eq(b.subject, weekly.uri, 'names the board')
  plainLink(b.link, '/profile/alexrivera.bsky.social', 'alexrivera.bsky.social') // your profile, never /trackers/board
  ok(points(b.message) <= POST_MAX_GRAPHEMES, 'fits a post')
  ok(B.boardSharePayload({ session }) === null, 'no board, nothing')
  ok(B.boardSharePayload({ dashboard: weekly, widgets: [moodChart], trackers: st.trackers, entriesByTracker: st.entriesByTracker, session }) === null, 'a board of off-profile charts only: nothing to share')
  const kept = B.boardSharePayload({ dashboard: { ...weekly, space: SPACE }, widgets: st.widgets, trackers: st.trackers, entriesByTracker: st.entriesByTracker, session })
  ok(kept.message === b.message && kept.subject === undefined && !JSON.stringify(kept).includes('at:space'), 'a board in your private space: its public charts alone, the board not named')
})

await check('shareBoard: Share is offered exactly where there is a post to compose, and asking stops at the first chart that may go', () => {
  const weekly = st.dashboards.find((d) => d.value.title === 'Weekly review')
  const on = (t) => st.widgets.find((w) => w.value.dashboard === weekly.uri && w.value.tracker === t.uri)
  const gone = { ...on(run), value: { ...on(run).value, tracker: `${run.uri}x` } }
  const all = { dashboard: weekly, widgets: st.widgets, trackers: st.trackers, entriesByTracker: st.entriesByTracker }
  const boards = {
    'the board': [all, true],
    'no board': [{}, false],
    'one in a space, its public charts': [{ ...all, dashboard: { ...weekly, space: SPACE } }, true],
    'one with no charts': [{ ...all, widgets: [] }, false],
    'off your profile only': [{ ...all, widgets: [on(mood)] }, false],
    'off your profile, then public': [{ ...all, widgets: [on(mood), on(run)] }, true],
    'a tracker that is gone': [{ ...all, widgets: [gone] }, false],
  }
  for (const [name, [args, want]] of Object.entries(boards)) {
    eq(B.canShareBoard(args), want, name)
    eq(!!B.boardSharePayload({ ...args, session }), want, `${name}: and the post says the same`)
  }
  // One public chart, then a hundred more: nothing of their entries is read.
  let read = 0
  const seen = new Proxy(st.entriesByTracker[run.uri], { get: (rows, k) => (read++, rows[k]) })
  const rest = Array.from({ length: 100 }, (_, i) => ({ ...on(run), uri: `${on(run).uri}${i}`, value: { ...on(run).value, tracker: `${run.uri}${i}` } }))
  const more = rest.map((w) => ({ ...run, uri: w.value.tracker }))
  const entriesByTracker = { ...st.entriesByTracker, ...Object.fromEntries(more.map((t) => [t.uri, seen])) }
  ok(B.canShareBoard({ dashboard: weekly, widgets: [on(run), ...rest], trackers: [...st.trackers, ...more], entriesByTracker }), 'a board of a hundred and one')
  eq(read, 0, 'the others are left alone')
})

/* ------------------------------------------------- auto-share: the figure */

await check('shareLog: a weekly summed goal posts its week, never the all-time total', () => {
  const entries = st.entriesByTracker[run.uri] || []
  const f = L.logShareFigure(run, entries, { now })
  eq(f, { valueText: '14.1 of 20 km', period: 'this week', total: false, streak: 0 }, 'Run: the week against 20 km')
  const post = T.accountabilityPost({ name: 'Run', substrate: 'number', figure: f, share: run.value.share || null, handle: session.handle, ref: session.handle })
  eq(post.message, 'Run this week: 14.1 of 20 km', 'worded as a total')
  ok(!/163/.test(words(post)), 'the all-time sum appears nowhere')
  eq(post.embed.external.description, '14.1 of 20 km this week · Track anything in your life, alone or with friends.', 'the card')
  eq(params(post.ogImageUrl).get('value'), '14.1 of 20 km this week', 'the OG value')
  eq([...params(post.link).keys()].filter((k) => k !== 'ref'), [], 'no figure in the link')
  const goal = T.accountabilityPost({ name: 'Run', substrate: 'number', event: 'goal', figure: { ...f, valueText: '20.3 of 20 km' } })
  eq(goal.message, 'Hit my goal on Run this week: 20.3 of 20 km.', 'a goal reached, in its week')
  const unscoped = { ...run, value: { ...run.value, goal: { ...run.value.goal, scope: undefined, period: undefined } } }
  const u = L.logShareFigure(unscoped, entries, { now })
  ok(u.total && !u.period, 'no window: a running total')
  ok(/^Run so far: [\d.,]+ of 20 km$/.test(T.accountabilityPost({ name: 'Run', substrate: 'number', figure: u }).message), 'worded "so far"')
  eq(L.goalPeriodWords({ scope: 'current', period: 'month' }), 'this month', 'a month')
  eq(L.goalPeriodWords({ scope: 'current', period: 'rolling', rollingWindowDays: 14 }), 'in the last 14 days', 'a rolling window')
  eq(L.goalPeriodWords({ period: 'week' }), '', 'no scope, no window')
})

await check('shareLog: the other figures', () => {
  const sf = L.logShareFigure(stretch, st.entriesByTracker[stretch.uri] || [], { now })
  ok(sf.streak > 0 && !sf.valueText, `a streak goal carries the streak (${sf.streak})`)
  eq(T.accountabilityPost({ name: 'Stretch', substrate: 'number', figure: sf }).message, `Logged Stretch · ${sf.streak}-day streak`, 'the streak post')
  const weight = tracker('Weight')
  const wf = L.logShareFigure(weight, st.entriesByTracker[weight.uri] || [], { now })
  eq(wf.valueText, '71.4 kg', 'an open reading: the latest')
  eq(T.accountabilityPost({ name: 'Weight', substrate: 'number', figure: wf }).message, 'Logged Weight: 71.4 kg', 'a reading post')
  eq(L.logShareFigure(run, [], { valueScaled: 102 }).valueText, '10.2 km', 'a record: that one value')
  eq(L.logShareFigure(tracker('Garden log'), [], { now }), { valueText: '', period: '', total: false, streak: 0 }, 'a list: no figure')
})

await check('shareLog: a measured Run posts in the composer\'s units (D-24, D-25)', () => {
  // The fixture's Run, measured: km at scale 1 becomes metres at scale 3 (×100000).
  const base = (n) => n * 100000
  const mrun = { ...run, value: { ...run.value, dimension: 'distance', unit: 'm', scale: 3, goal: { ...run.value.goal, targetValue: base(run.value.goal.targetValue) } } }
  const entries = (st.entriesByTracker[run.uri] || []).map((e) => ({ ...e, value: { ...e.value, value: base(e.value.value) } }))
  const as = (system, did, fn) => {
    U.setUnitsViewer({ system, did })
    try {
      fn()
    } finally {
      U.setUnitsViewer({ system: null, did: null })
    }
  }
  as('metric', PREVIEW_DID, () => {
    eq(L.logShareFigure(mrun, entries, { now }), { valueText: '14.10 of 20 km', period: 'this week', total: false, streak: 0 }, 'metric: km at two places, the target trimmed')
    eq(L.logShareFigure(mrun, [], { valueScaled: base(102) }).valueText, '10.20 km', 'a record: that one value')
    const post = T.accountabilityPost({ name: 'Run', substrate: 'number', figure: L.logShareFigure(mrun, entries, { now }), handle: session.handle, ref: session.handle })
    eq(post.message, 'Run this week: 14.10 of 20 km')
    eq(params(post.ogImageUrl).get('value'), '14.10 of 20 km this week', 'the OG value is the same words')
  })
  as('imperial', PREVIEW_DID, () => {
    eq(L.logShareFigure(mrun, entries, { now }).valueText, '8.76 of 12.43 mi', 'imperial: miles')
    eq(L.logShareFigure(mrun, [], { valueScaled: base(102) }).valueText, '6.34 mi')
    const mean = { ...mrun, value: { ...mrun.value, goal: { ...mrun.value.goal, aggregation: 'mean' } } }
    ok(/^[\d.]+ mi avg$/.test(L.logShareFigure(mean, entries, { now }).valueText), 'a mean reads in miles')
    const open = { ...mrun, value: { ...mrun.value, goal: undefined } }
    ok(/^[\d.]+ mi$/.test(L.logShareFigure(open, entries, { now }).valueText), 'no goal: the latest in miles')
    const unscoped = { ...mrun, value: { ...mrun.value, goal: { ...mrun.value.goal, targetValue: 0, scope: undefined, period: undefined } } }
    ok(/^[\d.,]+ mi$/.test(L.logShareFigure(unscoped, entries, { now }).valueText), 'a sum with no target: the total in miles')
    const clean = { ...mrun, value: { ...mrun.value, goal: { type: 'limit', targetValue: 0, cadence: { frequency: 'daily' } } } }
    ok(/^\d+ days$/.test(L.logShareFigure(clean, entries, { now }).valueText), 'a limit of 0 counts clean days, never an amount')
  })
  // The composer pinned miles on a metric account: the post is in miles.
  const pinned = { ...mrun, value: { ...mrun.value, unitOverride: 'mi' } }
  as('metric', PREVIEW_DID, () => eq(L.logShareFigure(pinned, entries, { now }).valueText, '8.76 of 12.43 mi', 'the owner\'s pin'))
  // Free text is untouched in either system.
  for (const system of ['metric', 'imperial']) {
    as(system, PREVIEW_DID, () => {
      eq(L.logShareFigure(run, st.entriesByTracker[run.uri] || [], { now }).valueText, '14.1 of 20 km', `${system}: a free-text km`)
      eq(L.logShareFigure(tracker('Weight'), st.entriesByTracker[tracker('Weight').uri] || [], { now }).valueText, '71.4 kg', `${system}: a free-text kg`)
      eq(L.logShareFigure(run, [], { valueScaled: 102 }).valueText, '10.2 km')
    })
  }
})

await check('accountabilityPost: "Include the figure" off leaves every figure out', () => {
  const nameOnly = { includeStreak: false }
  const cases = [
    [{ name: 'Weight', substrate: 'number', figure: { valueText: '82.4 kg' } }, 'Logged Weight'],
    [{ name: 'Weight', substrate: 'number', event: 'record', figure: { valueText: '82.4 kg' } }, 'New best on Weight.'],
    [{ name: 'Run', substrate: 'number', event: 'goal', figure: { valueText: '20.3 of 20 km', period: 'this week' } }, 'Hit my goal on Run.'],
    [{ name: 'Stretch', substrate: 'number', figure: { streak: 6 } }, 'Logged Stretch'],
    [{ name: 'Stretch', substrate: 'number', event: 'streak', figure: { streak: 30 } }, 'Kept my streak going on Stretch.'],
    [{ name: 'Reading', substrate: 'time', figure: { valueText: '1h 30m', streak: 4 } }, 'Logged time on Reading today'],
    [{ name: 'Kitchen reno', substrate: 'project', figure: { valueText: '50% complete' } }, 'Milestone done on Kitchen reno.'],
  ]
  for (const [args, message] of cases) {
    const p = T.accountabilityPost({ ...args, share: nameOnly, handle: session.handle, ref: session.handle })
    eq(p.message, message, `${args.name} ${args.event || 'log'}`)
    ok(!/\d/.test(p.embed.external.title + p.embed.external.description), `no figure on the card (${p.embed.external.title} | ${p.embed.external.description})`)
    eq(params(p.ogImageUrl).get('value'), null, 'no OG value')
    ok(!/[?&]value=/.test(p.ogImageUrl), 'no value on the OG image')
  }
  const withMsg = T.accountabilityPost({ name: 'Weight', substrate: 'number', figure: { valueText: '82.4 kg' }, share: { includeStreak: false, message: 'Keeping myself honest.' } })
  eq(withMsg.message, 'Keeping myself honest.\nLogged Weight', 'the message heads it')
  eq(T.logPostText({ trackerName: 'Weight', kind: 'number', valueText: '82.4 kg', includeStreak: false }), 'Logged Weight', 'logPostText alone')
  eq(T.logPostText({ trackerName: 'Weight', kind: 'number', valueText: '82.4 kg' }), 'Logged Weight: 82.4 kg', 'figure on, as before')
})

await check('Composer: only a post says yes to a first-run preview', () => {
  const src = readFileSync(new URL('../src/app/Composer.jsx', import.meta.url), 'utf8')
  const code = src.replace(/\/\/.*$/gm, '').replace(/\/\*[\s\S]*?\*\//g, '')
  ok(!/markTrackerShared\s*\(/.test(code) && !/import[^;]*markTrackerShared/.test(code), 'the composer never marks a tracker shared itself (Not now, Esc, the scrim, close: nothing recorded)')
  const hook = readFileSync(new URL('../src/hooks/useBskyCompose.js', import.meta.url), 'utf8')
  const post = hook.slice(hook.indexOf('const post = useCallback'), hook.indexOf('const copyLink'))
  ok(/await sendComposedPost[\s\S]*markTrackerShared\(p\.trackerUri\)/.test(post), 'the hook marks it after sendComposedPost resolves')
})

/* ------------------------------------------- private fields (D-26, P8.3) */

const strength = tracker('Strength')
const PERSONAL = buildSpaceUri(PREVIEW_DID, SPACE_TYPES.personal, PERSONAL_SKEY)
const withCols = (t, vis = {}, extra = {}) => ({ ...t, value: { ...t.value, ...extra, fields: t.value.fields.map((f) => (vis[f.key] ? { ...f, visibility: vis[f.key] } : f)) } })
// The fixture's Strength rows as the owner's store holds them once `keys`
// went private: each row's values for those columns in its part (joined).
function partRows(t, keys) {
  return (st.entriesByTracker[strength.uri] || []).map((e) => {
    const held = (e.value.fields || []).filter((f) => keys.includes(f.key))
    if (!held.length) return e
    const entry = { ...e, value: { ...e.value, fields: e.value.fields.filter((f) => !keys.includes(f.key)) } }
    const uri = e.uri || buildAtUri(PREVIEW_DID, TRACKER_COLLECTIONS.entry, e.rkey)
    const part = { uri: partRecordUri(PERSONAL, PREVIEW_DID, e.rkey), rkey: e.rkey, space: PERSONAL, value: { $type: TRACKER_COLLECTIONS.entryPart, entry: uri, tracker: t.uri, fields: held, createdAt: e.value.createdAt } }
    return joinPart({ ...entry, uri }, part, t)
  })
}
const lastDay = (rows) => {
  const day = rows.map((e) => e.value.date).sort().pop()
  return rows.filter((e) => e.value.date === day)
}

await check('datasetShareLine: a public naming column names the rows, exactly as before', () => {
  const rows = lastDay(st.entriesByTracker[strength.uri] || [])
  ok(rows.length >= 2, 'the fixture\'s last session')
  const before = [...new Set(sessionRows(strength, rows).map((r) => r.name))].join(', ')
  eq(T.datasetShareLine(strength, rows), before, 'the old line')
  ok(/Squat|Bench|Deadlift|Press|Row/.test(before), `names (${before})`)
  // A public naming column beside columns off your profile: still the names.
  const rpe = withCols(strength, { weight: 'unlisted', reps: 'private' })
  const keep = new Set(rows.map((r) => r.rkey))
  eq(T.datasetShareLine(rpe, partRows(rpe, ['reps']).filter((e) => keep.has(e.rkey))), before, 'other columns never change the line')
  const unnamed = { ...strength, value: { ...strength.value, fields: strength.value.fields.filter((f) => f.type !== 'text') } }
  eq(T.datasetShareLine(unnamed, rows.slice(0, 2)), 'Row 1, Row 2', 'no naming column: as before')
  eq(T.datasetShareLine(strength, []), '', 'no rows')
})

await check('datasetShareLine: a naming column off your profile or private counts the rows, and never reaches the post', () => {
  const rows = lastDay(st.entriesByTracker[strength.uri] || [])
  const names = [...new Set(rows.map((e) => e.value.fields.find((f) => f.key === 'exercise')?.text).filter(Boolean))]
  const named = new RegExp(names.join('|'))
  for (const vis of ['unlisted', 'private']) {
    const t = withCols(strength, { exercise: vis })
    const mine = vis === 'private' ? partRows(t, ['exercise']).filter((e) => rows.some((r) => r.rkey === e.rkey)) : rows
    ok(vis !== 'private' || mine.every((e) => e.part), 'the owner\'s rows are joined')
    const line = T.datasetShareLine(t, mine)
    eq(line, `${rows.length} rows`, `${vis}: the count`)
    const p = T.checkinSummaryPayload({ name: 'Evening check-in', answers: [{ tracker: t, text: line, entries: mine }, { tracker: run, text: '5.9 km' }], session })
    eq(p.message, `Evening check-in done.\nStrength: ${rows.length} rows\nRun: 5.9 km`, `${vis}: the message`)
    ok(!named.test(words(p)) && !named.test(decodeURIComponent(p.link)) && !named.test(decodeURIComponent(p.ogImageUrl)), `${vis}: no exercise in the post, the card, the link or the OG image`)
    ok(!/\/space\//.test(JSON.stringify(p)), `${vis}: no part uri anywhere`)
  }
  eq(T.datasetShareLine(withCols(strength, { exercise: 'private' }), rows.slice(0, 1)), '1 row', 'one row')
  // A naming column made public after its rows were written: the names are in
  // the parts, so the line names none of them.
  const flipped = partRows(strength, ['exercise']).filter((e) => rows.some((r) => r.rkey === e.rkey))
  ok(flipped.every((e) => e.value.fields.some((f) => f.key === 'exercise')), 'the owner reads the names from the parts')
  const line = T.datasetShareLine(strength, flipped)
  ok(!named.test(line), `nothing from a part (${line})`)
  eq(line, rows.map((_, i) => `Row ${i + 1}`).join(', '), 'the rows unnamed')
})

await check('charts: a column or a total that isn\'t public, a goal that reads one, or a column kept in a part is held back', () => {
  const W = (type, config) => ({ uri: `at://${PREVIEW_DID}/${TRACKER_COLLECTIONS.dashboardWidget}/w-${type}-${config.fieldKey || config.stat || 'x'}`, value: { $type: TRACKER_COLLECTIONS.dashboardWidget, dashboard: 'at://x/d/1', tracker: strength.uri, type, config } })
  const reps = W('bar', { basis: 'field', fieldKey: 'reps', period: 'week', aggregation: 'sum' })
  const weight = W('stat', { basis: 'field', fieldKey: 'weight', stat: 'total' })
  const volume = W('stat', { basis: 'rollup', fieldKey: 'volume', stat: 'total' })
  const rows = W('bar', { basis: 'count', period: 'week', aggregation: 'sum' })
  const all = st.entriesByTracker[strength.uri] || []
  // Today: every chart of Strength posts.
  for (const w of [reps, weight, volume, rows]) {
    ok(!B.chartHeldBack(w, strength, all) && B.chartShareable(w, strength, all), `${w.uri}: shareable today`)
    eq(B.chartSharePayload({ widget: w, tracker: strength, entries: all, session })?.message, `${widgetTile(w, strength, all).heading}: ${B.chartLine(w, strength, all).split(': ').slice(1).join(': ')}`, `${w.uri}: the tile's figure`)
  }
  for (const vis of ['unlisted', 'private']) {
    const t = withCols(strength, { weight: vis })
    const e = vis === 'private' ? partRows(t, ['weight']) : all
    ok(B.chartHeldBack(weight, t, e) && !B.chartShareable(weight, t, e) && B.chartSharePayload({ widget: weight, tracker: t, entries: e, session }) === null, `${vis} column: refused`)
    ok(B.chartHeldBack(volume, t, e) && B.chartSharePayload({ widget: volume, tracker: t, entries: e, session }) === null, `${vis}: a total over it is refused`)
    ok(!B.chartHeldBack(reps, t, e) && B.chartSharePayload({ widget: reps, tracker: t, entries: e, session }), `${vis}: a public column still posts`)
    ok(!B.chartHeldBack(rows, t, e) && B.chartShareable(rows, t, e), `${vis}: a count of rows still posts`)
    eq(B.chartLine(reps, t, e), B.chartLine(reps, strength, all), `${vis}: the same figure as before`)
    // A goal that reads it: a rate or a goal line is refused, even on a public column.
    const g = withCols(strength, { weight: vis }, { goal: { type: 'reach', basis: 'field', key: 'weight', aggregation: 'max', period: 'day', scope: 'current', targetValue: 1000 } })
    const rate = W('stat', { basis: 'count', stat: 'rate' })
    const line = W('line', { basis: 'field', fieldKey: 'reps', showGoal: true, rangeDays: 30 })
    ok(B.chartHeldBack(rate, g, e) && !B.chartShareable(rate, g, e), `${vis}: a rate on a goal over it`)
    ok(B.chartHeldBack(line, g, e) && B.chartSharePayload({ widget: line, tracker: g, entries: e, session }) === null, `${vis}: a goal line over it`)
    ok(!B.chartHeldBack({ ...line, value: { ...line.value, config: { ...line.value.config, showGoal: undefined } } }, g, e), `${vis}: the same line without its goal posts`)
    const pub = withCols(strength, {}, { goal: g.value.goal })
    ok(!B.chartHeldBack(rate, pub, all) && !B.chartHeldBack(line, pub, all), 'a goal over a public column: not held back')
  }
  // Weight made public after its rows were written: the values are in the parts.
  const held = partRows(strength, ['weight'])
  ok(held.some((e) => e.part), 'rows with a part')
  ok(B.chartHeldBack(weight, strength, held) && B.chartSharePayload({ widget: weight, tracker: strength, entries: held, session }) === null, 'a column kept in a part: refused')
  ok(B.chartHeldBack(volume, strength, held), 'and a total that reads it')
  ok(!B.chartHeldBack(reps, strength, held) && B.chartSharePayload({ widget: reps, tracker: strength, entries: held, session }), 'a column no part holds still posts')
  const gw = withCols(strength, {}, { goal: { type: 'reach', basis: 'field', key: 'weight', aggregation: 'max', period: 'day', scope: 'current', targetValue: 1000 } })
  ok(B.chartHeldBack(W('stat', { basis: 'count', stat: 'rate' }), gw, held), 'a rate on a goal whose column a part holds')
  // A board names Strength as left out, and posts nothing of it but what is public.
  const t = withCols(strength, { weight: 'private' })
  const e = partRows(t, ['weight'])
  const weekly = st.dashboards.find((d) => d.value.title === 'Weekly review')
  const board = { ...weekly, value: { ...weekly.value, widgets: [...(weekly.value.widgets || []), weight.uri, volume.uri] } }
  const widgets = [...st.widgets, { ...weight, value: { ...weight.value, dashboard: weekly.uri } }, { ...volume, value: { ...volume.value, dashboard: weekly.uri } }]
  const trackers = st.trackers.map((x) => (x.uri === strength.uri ? t : x))
  const b = B.boardSharePayload({ dashboard: board, widgets, trackers, entriesByTracker: { ...st.entriesByTracker, [strength.uri]: e }, session })
  ok(b, 'the board still posts its public charts')
  eq(b.omitted, ['Mood', 'Strength'], 'Strength named as left out')
  eq(C.composerPrivacy({ payload: b }), 'Bluesky posts are public, so Mood and Strength are left out.', 'and the composer says so')
  const today = B.boardSharePayload({ dashboard: board, widgets, trackers: st.trackers, entriesByTracker: st.entriesByTracker, session })
  ok(today.message.split('\n').length > b.message.split('\n').length || /And \d+ more/.test(today.message), 'today the same board posts those charts')
  ok(!/\/space\//.test(JSON.stringify(b)), 'no part uri anywhere')
  const only = { ...board, uri: 'at://x/d/only', value: { ...board.value, widgets: [weight.uri, volume.uri] } }
  ok(B.boardSharePayload({ dashboard: only, widgets: [weight, volume], trackers, entriesByTracker: { ...st.entriesByTracker, [strength.uri]: e }, session }) === null, 'a board of held-back charts only: nothing to share')
})

await check('private fields: every fixture chart and summary posts exactly as before', () => {
  for (const w of st.widgets) {
    const t = st.trackers.find((x) => x.uri === w.value.tracker)
    if (t) ok(!B.chartHeldBack(w, t, st.entriesByTracker[t.uri] || []), `${t.value.name}'s ${w.value.type}: not held back`)
  }
  eq(T.datasetShareLine(strength, []), '', 'nothing')
})

/* ------------------------------------------------- workouts (D-28, P8.5) */

const workoutOf = (sport, name, vis = {}, extra = {}) => ({
  uri: `at://${PREVIEW_DID}/${TRACKER_COLLECTIONS.dataset}/${sport}`,
  substrate: 'dataset',
  value: { name, inputMethod: 'form', entryMode: 'workout', sport, visibility: 'public', fields: Wk.workoutColumns(sport).map((f) => (vis[f.key] ? { ...f, visibility: vis[f.key] } : f)), ...extra },
  ...(extra.space ? { space: extra.space } : {}),
})
const wEntry = (t, rkey, fields, at = '2026-10-18T07:40:00') => ({
  uri: buildAtUri(PREVIEW_DID, TRACKER_COLLECTIONS.entry, rkey),
  rkey,
  value: { $type: TRACKER_COLLECTIONS.entry, tracker: t.uri, trackerKind: 'dataset', date: at.slice(0, 10), fields, visibility: 'public', createdAt: at },
})
// The owner's row once `keys` are private: those values in its part, joined.
const wJoined = (t, e, keys) => {
  const held = e.value.fields.filter((f) => keys.includes(f.key))
  const entry = { ...e, value: { ...e.value, fields: e.value.fields.filter((f) => !keys.includes(f.key)) } }
  const part = { uri: partRecordUri(PERSONAL, PREVIEW_DID, e.rkey), rkey: e.rkey, space: PERSONAL, value: { $type: TRACKER_COLLECTIONS.entryPart, entry: e.uri, tracker: t.uri, fields: held, createdAt: e.value.createdAt } }
  return joinPart(entry, part, t)
}
const TEN = [{ key: 'distance', value: 10200000 }, { key: 'moving', value: 3130 }, { key: 'hr', value: 148 }]
const FIVE = [{ key: 'distance', value: 5000000 }, { key: 'moving', value: 1500 }, { key: 'hr', value: 151 }]
const asOwner = (system, fn) => {
  U.setUnitsViewer({ system, did: PREVIEW_DID })
  try {
    fn()
  } finally {
    U.setUnitsViewer({ system: null, did: null })
  }
}

await check('datasetShareLine: a workout says how far, in its sport\'s past', () => {
  asOwner('metric', () => {
    const r = workoutOf('run', 'Running')
    eq(T.datasetShareLine(r, [wEntry(r, '3kw1', TEN)]), 'Ran 10.2 km in 52:10')
    eq(T.datasetShareLine(r, [wEntry(r, '3kw1', TEN), wEntry(r, '3kw2', FIVE)]), 'Ran 15.2 km across 2 runs', 'several: the summed distance')
    eq(T.datasetShareLine(r, [wEntry(r, '3kw1', TEN), wEntry(r, '3kw2', FIVE.slice(1))]), 'Ran 10.2 km across 2 runs', 'a row with no distance still counts')
    eq(T.datasetShareLine(r, [wEntry(r, '3kw1', TEN.slice(1))]), '1 run', 'no row says how far')
    eq(T.datasetShareLine(r, [wEntry(r, '3kw1', TEN.slice(0, 1))]), 'Ran 10.2 km', 'no moving time')
    eq(T.datasetShareLine(r, []), '', 'no rows')
    const swim = workoutOf('swim', 'Pool swims')
    eq(T.datasetShareLine(swim, [wEntry(swim, '3kw3', [{ key: 'distance', value: 1500000 }, { key: 'moving', value: 1680 }])]), 'Swam 1,500 m in 28:00')
    const ride = workoutOf('ride', 'Cycling')
    eq(T.datasetShareLine(ride, [wEntry(ride, '3kw4', [{ key: 'distance', value: 24300000 }, { key: 'moving', value: 3600 }])]), 'Rode 24.3 km in 1:00:00')
    const other = workoutOf('kayak', 'Kayaking')
    eq(T.datasetShareLine(other, [wEntry(other, '3kw5', TEN)]), '10.2 km · 52:10 · 5:07 /km', 'a sport this app doesn\'t know: its row')
    eq(T.datasetShareLine(other, [wEntry(other, '3kw5', TEN), wEntry(other, '3kw6', FIVE)]), '15.2 km across 2 workouts')
  })
  asOwner('imperial', () => {
    const r = workoutOf('run', 'Running')
    eq(T.datasetShareLine(r, [wEntry(r, '3kw1', TEN)]), 'Ran 6.34 mi in 52:10', 'in the composer\'s units')
  })
})

await check('datasetShareLine: a workout posts only what is public', () => {
  asOwner('metric', () => {
    const two = (t) => [wEntry(t, '3kw1', TEN), wEntry(t, '3kw2', FIVE)]
    const unlisted = workoutOf('run', 'Running', { moving: 'unlisted' })
    eq(T.datasetShareLine(unlisted, two(unlisted).slice(0, 1)), 'Ran 10.2 km', 'moving time off your profile: no time')
    const pm = workoutOf('run', 'Running', { moving: 'private' })
    eq(T.datasetShareLine(pm, two(pm).slice(0, 1).map((e) => wJoined(pm, e, ['moving']))), 'Ran 10.2 km', 'a private moving time in the part: no time')
    for (const vis of ['unlisted', 'private']) {
      const t = workoutOf('run', 'Running', { distance: vis })
      const rows = vis === 'private' ? two(t).map((e) => wJoined(t, e, ['distance'])) : two(t)
      ok(vis !== 'private' || rows.every((e) => e.part && e.value.fields.some((f) => f.key === 'distance')), 'the owner\'s rows are joined')
      eq(T.datasetShareLine(t, rows), '2 runs', `a distance ${vis}: the count`)
      eq(T.datasetShareLine(t, rows.slice(0, 1)), '1 run')
    }
    const spaced = workoutOf('run', 'Running', {}, { space: PERSONAL })
    eq(T.datasetShareLine(spaced, [wEntry(spaced, '3kw1', TEN), wEntry(spaced, '3kw2', FIVE)]), '2 runs', 'in a space: the count')
    // Distance made public after rows were written: their distances are in the parts.
    const flipped = workoutOf('run', 'Running')
    eq(T.datasetShareLine(flipped, two(flipped).map((e) => wJoined(flipped, e, ['distance']))), '2 runs', 'nothing from a part')
    // Through the summary's payload: nothing private in the post, the card, the link or the OG image.
    const t = workoutOf('run', 'Running', { moving: 'private' })
    const mine = two(t).map((e) => wJoined(t, e, ['moving']))
    const line = T.datasetShareLine(t, mine)
    const p = T.checkinSummaryPayload({ name: 'Evening check-in', answers: [{ tracker: t, text: line, entries: mine }], session })
    eq(p.message, 'Evening check-in done.\nRunning: Ran 15.2 km across 2 runs')
    const everything = `${words(p)}\n${decodeURIComponent(p.link)}\n${decodeURIComponent(p.ogImageUrl)}`
    ok(!/52:10|25:00|148|151|bpm/.test(everything), `no moving time or heart rate anywhere (${everything})`)
    ok(!/\/space\//.test(JSON.stringify(p)), 'no part uri anywhere')
  })
})

await check('shareLog: a workout posts no figure (auto-share stays "Logged Running")', () => {
  asOwner('metric', () => {
    const r = workoutOf('run', 'Running', {}, { goal: Wk.weeklyDistanceGoal('run', 'metric') })
    const fig = L.logShareFigure(r, [wEntry(r, '3kw1', TEN)], { now })
    eq(fig, { valueText: '', period: '', total: false, streak: 0 })
    eq(T.accountabilityPost({ name: 'Running', substrate: 'dataset', figure: fig }).message, 'Logged Running')
  })
})

/* --------------------------------------------- routes on the OG card (P8.6) */

// A 10 km loop as a watch records it; the public route stored as the app
// stores it (route.js#storedRoute: 500 m cut from each end), the private one whole.
const LOOP = (() => {
  const pts = []
  const n = 800
  for (let i = 0; i <= n; i++) {
    const a = (i / n) * 2 * Math.PI
    const r = 0.0135 + 0.003 * Math.sin(3 * a)
    pts.push({ lat: 51.5 + r * Math.sin(a), lon: -0.12 + 1.6 * r * (Math.cos(a) - 1) })
  }
  return pts
})()
const STORED = R.storedRoute(LOOP, 'public')
const STORED_PRIVATE = R.storedRoute(LOOP, 'private')
// Along the ORIGINAL track: the least distance from either end of the
// closest place on it to `p`, over every segment within `tol` metres of `p`.
const CUM = LOOP.reduce((acc, q, i) => (acc.push(i ? acc[i - 1] + R.haversine(LOOP[i - 1], q) : 0), acc), [])
function alongFromEnds(p, tol = 30) {
  let best = Infinity
  const total = CUM[CUM.length - 1]
  for (let i = 1; i < LOOP.length; i++) {
    const a = LOOP[i - 1]
    const b = LOOP[i]
    const seg = R.haversine(a, b)
    // The closest point on the segment, by steps (the segments are ~13 m).
    for (let k = 0; k <= 10; k++) {
      const q = { lat: a.lat + ((b.lat - a.lat) * k) / 10, lon: a.lon + ((b.lon - a.lon) * k) / 10 }
      if (R.haversine(p, q) > tol) continue
      const at = CUM[i - 1] + (seg * k) / 10
      best = Math.min(best, at, total - at)
    }
  }
  return best
}
const routedRun = (vis, extra = {}) => workoutOf('run', 'Running', {}, { color: 'brick', ...(vis ? { routes: { visibility: vis } } : {}), ...extra })
const withRoute = (e, route) => ({ ...e, value: { ...e.value, route } })
// One answer as CheckinDone's summarySharePayload builds it: the route only
// when exactly one of its rows carries a PUBLIC one (broadcastRoute).
function workoutAnswer(t, rows) {
  const routes = rows.map((e) => broadcastRoute(t, e)?.polyline).filter(Boolean)
  return { tracker: t, text: T.datasetShareLine(t, rows), entries: rows, ...(routes.length === 1 ? { route: routes[0] } : {}) }
}
const waterAnswer = { tracker: water, text: '8 of 8' }

await check('routes: one public routed answer puts the coarse stored route and its colour on the card, never in the link', () => {
  ok(R.isPublicRoute(STORED) && !R.isPublicRoute(STORED_PRIVATE), 'the stored routes')
  asOwner('metric', () => {
    const run = routedRun('public')
    const row = withRoute(wEntry(run, '3kwr1', TEN), STORED)
    const p = T.checkinSummaryPayload({ name: 'Evening check-in', answers: [waterAnswer, workoutAnswer(run, [row])], session })
    const want = ogRouteParam(STORED.polyline)
    ok(typeof want === 'string' && want.length <= R.OG_ROUTE_MAX_CHARS, `a coarse param (${want?.length} characters)`)
    eq(params(p.ogImageUrl).get('route'), want, 'ogImageUrl: route= is ogRouteParam(stored)')
    eq(params(p.ogImageUrl).get('color'), 'brick', 'ogImageUrl: color= the tracker\'s label')
    plainLink(p.link, '/profile/alexrivera.bsky.social', 'alexrivera.bsky.social')
    eq(p.message, 'Evening check-in done.\nWater: 8 of 8\nRunning: Ran 10.2 km in 52:10', 'the post\'s words carry no route')
    ok(!words(p).includes(want) && !words(p).includes(STORED.polyline), 'nor its embed')
    // The coarse line: at most 80 points at precision 4, clear of the ORIGINAL ends.
    const pts = R.decodePolyline(want, 4)
    ok(pts.length >= 2 && pts.length <= 80, `2 to 80 points (${pts.length})`)
    eq(R.encodePolyline(pts, 4), want, 'it decodes at precision 4 and re-encodes the same')
    const [start, end] = [LOOP[0], LOOP[LOOP.length - 1]]
    for (const q of pts) {
      ok(R.haversine(q, start) >= R.ROUTE_TRIM_METRES && R.haversine(q, end) >= R.ROUTE_TRIM_METRES, `as the crow flies: ${Math.round(Math.min(R.haversine(q, start), R.haversine(q, end)))} m from an end`)
      ok(alongFromEnds(q) >= R.ROUTE_TRIM_METRES, `along the path: ${Math.round(alongFromEnds(q))} m from an end`)
    }
    // The measure itself flags a line that wasn't trimmed.
    ok(alongFromEnds(LOOP[3]) < R.ROUTE_TRIM_METRES && R.haversine(LOOP[3], start) < R.ROUTE_TRIM_METRES, 'the self-check: an untrimmed point fails both')
  })
})

await check('routes: private, in a space, off your profile, or more than one: no route= anywhere', () => {
  asOwner('metric', () => {
    const noRoute = (p, why) => {
      for (const url of [p.ogImageUrl, p.link]) ok(!params(url).has('route') && !params(url).has('color'), `${why}: no route= or color= (${url})`)
      for (const r of [STORED.polyline, STORED_PRIVATE.polyline]) ok(!JSON.stringify(p).includes(r), `${why}: no polyline anywhere`)
    }
    // A private route lives in the part: the owner's joined row gives none to the payload.
    const priv = routedRun('private')
    const entry = wEntry(priv, '3kwr2', TEN)
    const part = { uri: partRecordUri(PERSONAL, PREVIEW_DID, '3kwr2'), rkey: '3kwr2', space: PERSONAL, value: { $type: TRACKER_COLLECTIONS.entryPart, entry: entry.uri, tracker: priv.uri, fields: [], route: STORED_PRIVATE, createdAt: entry.value.createdAt } }
    const joined = joinPart(entry, part, priv)
    ok(joined.part.value.route && !('route' in workoutAnswer(priv, [joined])), 'routes private: the answer carries none')
    noRoute(T.checkinSummaryPayload({ name: 'Evening check-in', answers: [workoutAnswer(priv, [joined])], session }), 'a private route')
    // Even a caller handing it a route, on a tracker whose routes aren't Public now.
    noRoute(T.checkinSummaryPayload({ name: 'Evening check-in', answers: [{ ...workoutAnswer(priv, [joined]), route: STORED.polyline }], session }), 'routes private, a route passed anyway')
    noRoute(T.checkinSummaryPayload({ name: 'Evening check-in', answers: [{ ...workoutAnswer(routedRun(null), [wEntry(routedRun(null), '3kwr3', TEN)]), route: STORED.polyline }], session }), 'routes off, a route passed anyway')
    // An old public route on a tracker switched to private: broadcastRoute drops it.
    const was = withRoute(wEntry(priv, '3kwr4', TEN), STORED)
    ok(!('route' in workoutAnswer(priv, [was])), 'an old public route under routes private now: none')
    // A tracker in a space, or off your profile, or an entry moved off it: not shared at all.
    const spaced = routedRun('public', { space: PERSONAL })
    spaced.uri = `${PERSONAL}/${PREVIEW_DID}/${TRACKER_COLLECTIONS.dataset}/run`
    noRoute(T.checkinSummaryPayload({ name: 'Evening check-in', answers: [{ ...workoutAnswer(spaced, [wEntry(spaced, '3kwr5', TEN)]), route: STORED.polyline }], session }), 'a tracker in a space')
    const unlisted = routedRun('public', { visibility: 'unlisted' })
    noRoute(T.checkinSummaryPayload({ name: 'Evening check-in', answers: [workoutAnswer(unlisted, [withRoute(wEntry(unlisted, '3kwr6', TEN), STORED)])], session }), 'a tracker off your profile')
    const pub = routedRun('public')
    const moved = withRoute(wEntry(pub, '3kwr7', TEN), STORED)
    moved.value.visibility = 'unlisted'
    noRoute(T.checkinSummaryPayload({ name: 'Evening check-in', answers: [workoutAnswer(pub, [moved])], session }), 'an entry moved off your profile')
    // Two shared answers with routes: which one would the card show? Neither.
    const ride = { ...routedRun('public'), uri: `at://${PREVIEW_DID}/${TRACKER_COLLECTIONS.dataset}/ride`, value: { ...routedRun('public').value, name: 'Cycling', sport: 'ride', color: 'slate' } }
    noRoute(T.checkinSummaryPayload({ name: 'Evening check-in', answers: [workoutAnswer(pub, [withRoute(wEntry(pub, '3kwr8', TEN), STORED)]), workoutAnswer(ride, [withRoute(wEntry(ride, '3kwr9', TEN), STORED)])], session }), 'two routed answers')
    // Two routed rows in one answer: neither.
    ok(!('route' in workoutAnswer(pub, [withRoute(wEntry(pub, '3kwra', TEN), STORED), withRoute(wEntry(pub, '3kwrb', FIVE), STORED)])), 'two routed rows: none')
    // An untrimmed route in a public entry is never read as public.
    ok(!('route' in workoutAnswer(pub, [withRoute(wEntry(pub, '3kwrc', TEN), STORED_PRIVATE)])), 'an untrimmed route: none')
  })
})

await check('routes: a summary with no route is exactly as before; nothing else carries one', () => {
  const before = T.checkinSummaryPayload({ name: 'Evening check-in', answers, session })
  const og = { kind: 'log', title: 'Evening check-in', subtitle: 'Water · Stretch · Run', handle: session.handle }
  eq(before.ogImageUrl, ogImageUrl(og), 'the summary\'s exact ogImageUrl')
  eq(before.link, buildAppLink({ ref: session.handle, path: '/profile/alexrivera.bsky.social' }), 'and its link')
  asOwner('metric', () => {
    const plain = workoutOf('run', 'Running', {}, { color: 'brick' })
    const a = T.checkinSummaryPayload({ name: 'Evening check-in', answers: [waterAnswer, workoutAnswer(plain, [wEntry(plain, '3kwrd', TEN)])], session })
    const on = routedRun('public')
    const b = T.checkinSummaryPayload({ name: 'Evening check-in', answers: [waterAnswer, workoutAnswer(on, [wEntry(on, '3kwrd', TEN)])], session })
    eq(b, a, 'routes on but no route on the row: the same payload as a workout with routes off')
    ok(!params(a.ogImageUrl).has('route'), 'no route=')
  })
  eq(ogRouteParam('not a polyline!'), undefined, 'ogRouteParam: malformed, none')
  eq(ogRouteParam(''), undefined)
  const post = T.accountabilityPost({ name: 'Running', substrate: 'dataset', figure: { valueText: '', period: '', total: false, streak: 0 } })
  ok(!params(post.ogImageUrl).has('route') && !params(post.link).has('route'), 'an accountability post (auto-share) carries none')
})

await check('routes: /s forwards route and color into its og:image', async () => {
  const { default: share } = await import('../api/share.js')
  const want = ogRouteParam(STORED.polyline)
  const res = share(new Request(`https://app.test/s?${new URLSearchParams({ kind: 'log', title: 'Evening check-in', handle: 'alexrivera.bsky.social', route: want, color: 'brick', ref: 'alexrivera.bsky.social', to: '/profile/alexrivera.bsky.social' })}`))
  const html = await res.text()
  const img = /<meta property="og:image" content="([^"]+)">/.exec(html)?.[1]?.replace(/&amp;/g, '&')
  ok(img, 'an og:image')
  const q = new URL(img).searchParams
  eq([q.get('route'), q.get('color'), q.get('title')], [want, 'brick', 'Evening check-in'])
  ok(!q.has('ref') && !q.has('to'), 'nothing but the card\'s params')
  const plain = share(new Request('https://app.test/s?kind=log&title=Evening+check-in'))
  ok(!/route=|color=/.test(await plain.text()), 'no route given: none forwarded')
})

await check('routes: api/og.js draws a route in Node (docs/OG.md), and a route it won\'t take changes nothing', async () => {
  const realFetch = globalThis.fetch
  globalThis.fetch = async (u, o) => {
    const href = String(u?.url ?? u)
    if (href.startsWith('file:')) return new Response(readFileSync(new URL(href)))
    return realFetch(u, o)
  }
  try {
    const { default: og } = await import('../api/og.js')
    const render = async (q) => {
      const res = await og(new Request(`https://app.test/api/og?${new URLSearchParams(q)}`))
      eq([res.status, res.headers.get('content-type'), res.headers.get('cache-control')], [200, 'image/png', 'public, max-age=86400, s-maxage=86400'], 'a PNG, cached a day')
      const buf = Buffer.from(await res.arrayBuffer())
      eq([...buf.subarray(0, 8)], [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a], 'the PNG signature')
      return buf
    }
    const base = { kind: 'log', title: 'Evening check-in', subtitle: 'Water · Running', handle: 'alexrivera.bsky.social' }
    const want = ogRouteParam(STORED.polyline)
    const without = await render(base)
    const withRoute = await render({ ...base, route: want, color: 'brick' })
    ok(!withRoute.equals(without), 'a route draws')
    const grey = await render({ ...base, route: want, color: 'constructor' })
    ok(!grey.equals(withRoute) && !grey.equals(without), 'an unknown colour draws grey')
    for (const [why, route] of [
      ['too long', want.repeat(Math.ceil(1201 / want.length)).slice(0, 1201)],
      ['a character outside a polyline\'s', `${want.slice(0, 20)} ${want.slice(20)}`],
      ['one point', R.encodePolyline([{ lat: 51.5, lon: -0.12 }], 4)],
      ['every point in one place', R.encodePolyline([{ lat: 51.5, lon: -0.12 }, { lat: 51.5, lon: -0.12 }], 4)],
    ]) {
      ok((await render({ ...base, route, color: 'brick' })).equals(without), `${why}: the card without a route, byte for byte`)
    }
    ok((await render({ ...base, color: 'brick' })).equals(without), 'a colour alone draws nothing')
  } finally {
    globalThis.fetch = realFetch
  }
})

/* ------------------------------------------------------------ the composer */

await check('shareCompose: the budget and its words', () => {
  const people = [{ did: MIRA, handle: 'mira.test' }]
  const b = C.draftBudget('Hello', people)
  eq(b, { used: 18, left: 282, max: 300, over: 0 }, 'postBudget (the message, the handle, "@", a space, the line break), plus over')
  eq(C.budgetWords(b), '282 left', 'the hint')
  eq(C.budgetWords(b, people), '282 left, mentions included', 'with mentions the field doesn’t show')
  eq(C.budgetWords(b, [{ did: MIRA, handle: '' }]), '282 left', 'a mention that won’t post isn’t counted')
  const long = C.draftBudget('x'.repeat(295), people)
  eq(long.over, 8, 'over by the message and the mention line')
  eq(C.budgetWords(long), null, 'no "left" once over')
  eq(C.overWords(long, people), 'Too long by 8. A Bluesky post holds 300 characters, mentions included.', 'the error')
  eq(C.overWords(C.draftBudget('x'.repeat(305)), []), 'Too long by 5. A Bluesky post holds 300 characters.', 'without mentions')
  eq(C.overWords(b, people), null, 'not over: no error')
  eq(C.draftBudget('Hi', [{ did: MIRA, handle: '' }]).used, 2, 'a mention without a handle won’t post, so it isn’t counted')
})

await check('shareCompose: what blocks Post, in order', () => {
  const p = { kind: 'log', message: 'Hi' }
  eq(C.composeBlocker({ payload: p, message: 'Hi' }), null, 'ready')
  eq(C.composeBlocker({ payload: { ...p, subject: pulse.uri }, message: 'Hi', online: false })?.kind, 'space', 'a space first, whatever else')
  eq(C.composeBlocker({ payload: { ...p, trackerUri: pulse.uri }, message: 'Hi' })?.kind, 'space', 'a first-run preview of a space tracker')
  eq(C.composeBlocker({ payload: p, message: 'Hi', signedIn: false, online: false })?.kind, 'signed-out', 'then signed out')
  const off = C.composeBlocker({ payload: p, message: 'Hi', online: false })
  eq(off, { kind: 'offline', text: 'You’re offline. Posting needs a connection.' }, 'then offline, with the reason')
  eq(C.composeBlocker({ payload: p, message: '   ' })?.kind, 'empty', 'then nothing to post')
  eq(C.composeBlocker({ payload: p, message: ' ', mentions: [{ did: MIRA, handle: 'mira.test' }] }), null, 'a mention alone is a post')
  eq(C.composeBlocker({ payload: p, message: 'x'.repeat(301) })?.kind, 'over', 'then too long')
})

await check('shareCompose: a mention says who, found or not', () => {
  eq(C.mentionWords({ did: MIRA, handle: 'mira.test', status: 'ok' }), { text: '@mira.test', remove: 'Remove @mira.test' }, 'found')
  eq(C.mentionWords({ did: 'did:plc:nobody7fixturez1', status: 'missing' }), { text: 'Couldn’t find did:plc:nobody7…, so they aren’t mentioned', remove: 'Remove did:plc:nobody7…' }, 'not found: a shortened DID')
  eq(C.mentionWords({ did: 'did:plc:nobody7fixturez1', displayName: 'Nobody', status: 'missing' }).text, 'Couldn’t find Nobody, so they aren’t mentioned', 'not found: their name when the payload has it')
  eq(C.mentionWords({ did: 'did:plc:nobody7fixturez1', status: 'finding' }).text, 'Looking up did:plc:nobody7…', 'still looking')
  eq(C.shortDid('did:web:a.test'), 'did:web:a.test', 'a short DID stays whole')
})

await check('shareCompose: why Post waits, announced once', () => {
  eq(C.blockerAnnouncement({ kind: 'over', text: 'Too long by 5.' }), 'Too long for a Bluesky post.', 'over: the same words at every key')
  eq(C.blockerAnnouncement({ kind: 'offline', text: 'You’re offline. Posting needs a connection.' }), 'You’re offline. Posting needs a connection.', 'offline')
  eq(C.blockerAnnouncement({ kind: 'empty', text: 'Write something to post.' }), '', 'empty: the line by Post says it')
  eq(C.blockerAnnouncement(null), '', 'ready')
  eq(C.composeBlocker({ payload: { message: '' }, message: '' })?.text, 'Write something to post.', 'empty has a reason')
})

await check('shareCompose: the one privacy sentence', () => {
  eq(C.composerPrivacy({ payload: { message: 'x' }, offProfile: 'Mood' }), 'Mood is off your profile, but this post is public on Bluesky.', 'a tracker off your profile')
  eq(C.composerPrivacy({ payload: { message: 'x' }, offProfile: '' }), 'This tracker is off your profile, but this post is public on Bluesky.', 'unnamed')
  eq(C.composerPrivacy({ payload: { omitted: ['Mood'] }, offProfile: 'Mood' }), 'Bluesky posts are public, so Mood is left out.', 'what was left out comes first')
  eq(C.autoShareWords({ enabled: false }), 'Public, on your own Bluesky account.', 'the opt-in, off')
  eq(C.autoShareWords({ enabled: true }), 'Public, on your Bluesky account. Until you post the first one, each opens for you to check.', 'on')
  eq(C.autoShareWords({ enabled: false, offProfile: true }), 'Public on Bluesky, though this tracker is off your profile.', 'off your profile')
  eq(C.autoShareWords({ enabled: true, offProfile: true }), 'Public on Bluesky, though this tracker is off your profile. Until you post the first one, each opens for you to check.', 'off your profile, on')
  eq(C.composerPrivacy({ payload: { message: 'x' } }), 'Bluesky posts are public: anyone can see this one.', 'plain')
  eq(C.composerPrivacy({ payload: { omitted: ['Mood'] } }), 'Bluesky posts are public, so Mood is left out.', 'one left out')
  eq(C.composerPrivacy({ payload: { omitted: ['Mood', 'Resting pulse'] } }), 'Bluesky posts are public, so Mood and Resting pulse are left out.', 'two')
  eq(C.composerPrivacy({ payload: { omitted: ['A', 'B', 'C', 'D'] } }), 'Bluesky posts are public, so 4 trackers that aren’t public are left out.', 'many')
  eq(C.composerPrivacy({ payload: {}, mentions: [{ did: MIRA, handle: 'mira.test' }] }), 'Bluesky posts are public, and @mira.test is told.', 'one mention')
  eq(C.composerPrivacy({ payload: {}, mentions: [{ did: MIRA, handle: 'mira.test' }, { did: 'did:plc:j', handle: 'jonas.test' }] }), 'Bluesky posts are public, and the people you mention are told.', 'mentions')
})

await check('shareCompose: a settings preview reads the visibility on screen', () => {
  const run = (visibility) => ({ uri: `at://${PREVIEW_DID}/app.ethogram.number/run`, value: { name: 'Run', visibility } })
  eq(C.offProfileName(run('public')), null, 'a public tracker: the plain sentence')
  eq(C.offProfileName(run('unlisted')), 'Run', 'saved off your profile')
  eq(C.offProfileName(run('public'), { visibility: 'unlisted' }), 'Run', 'Off your profile chosen, not saved: already off')
  eq(C.offProfileName(run('unlisted'), { visibility: 'public' }), null, 'On your profile chosen, not saved: already public')
  eq(C.offProfileName(run('public'), { visibility: 'bogus' }), null, 'an unknown word falls back to the saved one')
  eq(C.offProfileName(run(undefined)), 'Run', 'no visibility saved reads as off your profile (the store’s default)')
  eq(C.offProfileName({ uri: run().uri, value: { visibility: 'unlisted' } }), '', 'unnamed: the sentence says This tracker')
  eq(C.offProfileName({ ...run('unlisted'), space: 'at:space/did:plc:x/app.ethogram.personal/self' }), null, 'in a space: refused outright, not this sentence')
  eq(C.offProfileName(null), null, 'nothing named')
  eq(
    C.composerPrivacy({ payload: { message: 'x', visibility: 'unlisted' }, offProfile: C.offProfileName(run('public'), { visibility: 'unlisted' }) }),
    'Run is off your profile, but this post is public on Bluesky.',
    'the composer’s line, from the draft'
  )
  const strip = (f) => readFileSync(new URL(f, import.meta.url), 'utf8').replace(/\/\/.*$/gm, '').replace(/\/\*[\s\S]*?\*\//g, '').replace(/\{\/\*[\s\S]*?\*\/\}/g, '')
  ok(/previewTrackerShare\(tracker,\s*\{\s*share,\s*visibility:\s*draft\.visibility/.test(strip('../src/screens/tracker/settings/SharingSection.jsx')), 'Preview a post passes the draft’s visibility')
  const store = strip('../src/state/trackerStore.js')
  const prev = store.slice(store.indexOf('export function previewTrackerShare'), store.indexOf('export function previewTrackerShare') + 600)
  ok(/payload\.visibility = visibility/.test(prev), 'the store puts it in the payload')
  ok(/offProfileName\(tracker,\s*\{\s*visibility:\s*p\.visibility\s*\}\)/.test(strip('../src/app/Composer.jsx')), 'the composer reads it')
})

await check('shareCompose: the first run, Not now, Copy link', () => {
  eq(C.firstRunLine('Run'), 'Post this one, and Run’s later posts go out without asking.', 'first run: posting is the yes')
  eq(C.firstRunLine(''), 'Post this one, and this tracker’s later posts go out without asking.', 'first run, unnamed')
  eq(C.notNowWords('Run'), 'Not posted. You’ll see Run’s next post before it goes out.', 'Not now: skips this one, asks again')
  eq(C.copiedWords({ kind: 'challenge' }), 'Challenge link copied', 'a challenge')
  eq(C.copiedWords({ kind: 'invite' }), 'Invite link copied', 'an invite')
  eq(C.copiedWords({ kind: 'log' }), 'Link copied', 'anything else')
})

await check('shareCompose: a draft that moved, a payload worth drawing', () => {
  const p = { message: 'Hi', mentions: [{ did: MIRA, handle: 'mira.test' }] }
  ok(!C.draftChanged(p, 'Hi', [{ did: MIRA, handle: 'mira.test', status: 'ok' }]), 'as opened')
  ok(C.draftChanged(p, 'Hi there', p.mentions), 'the message moved')
  ok(C.draftChanged(p, 'Hi', []), 'a mention removed')
  ok(!C.draftChanged(null, 'x'), 'no payload')
  ok(C.isComposable({ message: 'x' }) && C.isComposable({ link: 'https://x' }) && C.isComposable({ mentions: [{ did: MIRA }] }), 'words, a link or a mention')
  ok(!C.isComposable({}) && !C.isComposable(null) && !C.isComposable({ message: '  ' }), 'nothing')
  ok(C.namesSpace({ subject: pulse.uri }) && !C.namesSpace({ subject: run.uri }), 'namesSpace')
})

/* ------------------------------------------------------- the composed post */

function fakeAgent() {
  const calls = { put: [], blobs: 0 }
  return {
    calls,
    uploadBlob: async () => {
      calls.blobs++
      return { data: { blob: { $type: 'blob', ref: { $link: 'b' }, mimeType: 'image/png', size: 1 } } }
    },
    com: { atproto: { repo: { putRecord: async (args) => {
      calls.put.push(args)
      return { data: { uri: `at://${args.repo}/${args.collection}/${args.rkey}`, cid: 'c' } }
    } } } },
  }
}

await check('postService: mentions become facets over "@handle", at UTF-8 byte offsets', async () => {
  const realFetch = globalThis.fetch
  globalThis.fetch = async () => new Response('<html></html>', { status: 200, headers: { 'content-type': 'text/html' } })
  try {
    const p = T.challengeInvitePayload({ challenge: autumn, mentions: [{ did: MIRA, handle: 'mira.test' }, { did: 'did:plc:jonas', handle: 'jonas.test' }], session })
    const message = `${p.message} 🏃🏽‍♀️ go`
    const agent = fakeAgent()
    const res = await sendComposedPost(agent, PREVIEW_DID, { message, mentions: p.mentions, embed: p.embed, ogImageUrl: p.ogImageUrl })
    const rec = agent.calls.put[0].record
    eq(agent.calls.put[0].collection, 'app.bsky.feed.post', 'a post')
    ok(rec.text.startsWith(message) && rec.text.endsWith('\n\n@mira.test @jonas.test'), `the mention line after the message (${JSON.stringify(rec.text.slice(-40))})`)
    eq(rec.facets.length, 2, 'one facet per mention')
    const bytes = new TextEncoder().encode(rec.text)
    const dec = new TextDecoder()
    const spans = rec.facets.map((f) => dec.decode(bytes.slice(f.index.byteStart, f.index.byteEnd)))
    eq(spans, ['@mira.test', '@jonas.test'], 'each facet spans exactly its "@handle"')
    eq(rec.facets.map((f) => f.features[0]), [{ $type: 'app.bsky.richtext.facet#mention', did: MIRA }, { $type: 'app.bsky.richtext.facet#mention', did: 'did:plc:jonas' }], 'mention features with the DIDs')
    eq(rec.facets[0].index.byteStart, utf8Len(`${message}\n\n`), 'the first offset counts bytes, not code units')
    ok(rec.embed?.external?.uri === p.link && !rec.embed.external.thumb && agent.calls.blobs === 0, 'the card, with no thumb when the OG image isn’t an image')
    ok(res.uri.endsWith(`/app.bsky.feed.post/${agent.calls.put[0].rkey}`), 'the post’s uri comes back')
  } finally {
    globalThis.fetch = realFetch
  }
})

await check('postService: a message the composer’s budget accepts is posted whole', async () => {
  const people = [{ did: MIRA, handle: 'mira.test' }]
  // As long as the budget allows: 300 minus the mention line.
  const message = 'y'.repeat(POST_MAX_GRAPHEMES - (people[0].handle.length + 2) - 2)
  eq(postBudget(message, people).left, 0, 'exactly at the limit')
  const agent = fakeAgent()
  await sendComposedPost(agent, PREVIEW_DID, { message, mentions: people })
  const text = agent.calls.put[0].record.text
  ok(text.startsWith(message) && !text.includes('…'), 'not cut')
  ok(points(text) <= POST_MAX_GRAPHEMES, `and within Bluesky’s limit (${points(text)})`)
  const agent2 = fakeAgent()
  await sendComposedPost(agent2, PREVIEW_DID, { message: 'z'.repeat(400) })
  ok(points(agent2.calls.put[0].record.text) <= POST_MAX_GRAPHEMES, 'an over-long message is still clamped by the service')
})

/* --------------------------------------------------------- where /s lands */

await check('/s lands on a path of this site, whatever `to` says', async () => {
  const { default: share } = await import('../api/share.js')
  const lands = async (to) => {
    const res = share(new Request(`https://app.test/s?${new URLSearchParams({ title: 'Run', ref: 'mira.test', to })}`))
    return [res.status, /<a href="([^"]*)">/.exec(await res.text())?.[1]]
  }
  for (const to of ['//', '///', '//a b/x', '/\\', '//evil.test/x', '/\\evil.test', 'https://evil.test', '']) eq(await lands(to), [200, '/?ref=mira.test'], `to=${to}`)
  eq(await lands('/profile/mira.test'), [200, '/profile/mira.test?ref=mira.test'])
  eq(await lands('/x/..//evil.test'), [200, '/evil.test?ref=mira.test'], 'never another site')
})

await check('/s is its address and nothing else, so the edge may keep it', async () => {
  const { default: share } = await import('../api/share.js')
  const at = `https://app.test/s?${new URLSearchParams({ title: 'Run', ref: 'mira.test', to: '/profile/mira.test' })}`
  const plain = share(new Request(at))
  const other = share(new Request(at, { headers: { cookie: 'a=b', 'user-agent': 'Slackbot', 'accept-language': 'ja', referer: 'https://x.test/' } }))
  eq(await other.text(), await plain.text(), 'whoever asks')
  eq(plain.headers.get('cache-control'), 'public, max-age=300, s-maxage=86400, stale-while-revalidate=604800')
  eq([...plain.headers.keys()].sort(), ['cache-control', 'content-type'], 'and nothing set for one person')
})

/* ------------------------------------------ one tracker's link, one log's */

const firstOf = (t) => (st.entriesByTracker[t.uri] || [])[0]

await check('a tracker’s and a log’s link: the page’s own address, by DID, and who shared it', () => {
  const entry = firstOf(run)
  const t = trackerLink(run.uri, session)
  const e = entryLink(entry.uri, session)
  plainLink(t, `/profile/${PREVIEW_DID}/app.ethogram.number/${run.uri.split('/').pop()}`, session.handle)
  plainLink(e, `/activity/${PREVIEW_DID}/${entry.uri.split('/').pop()}`, session.handle)
  ok(!/%3A/i.test(t) && !/%3A/i.test(e), 'a DID keeps its colons')
  ok(previewTarget(pathOf(t))?.kind === 'tracker', `the tracker’s address is a tracker’s card: ${JSON.stringify(previewTarget(pathOf(t)))}`)
  ok(previewTarget(pathOf(e))?.kind === 'entry', `a log’s is a log’s: ${JSON.stringify(previewTarget(pathOf(e)))}`)
  plainLink(trackerLink(run.uri, null), `/profile/${PREVIEW_DID}/app.ethogram.number/${run.uri.split('/').pop()}`)
  eq(params(trackerLink(run.uri, { did: PREVIEW_DID })).get('ref'), PREVIEW_DID, 'with no handle, the DID')
})

await check('Share is offered only where the link has a card: never off a profile or in a space', () => {
  ok(RS.trackerHasCard(run), 'a public tracker')
  ok(!RS.trackerHasCard(mood), 'one off your profile')
  ok(!RS.trackerHasCard(pulse), 'one in a space')
  ok(!RS.trackerHasCard(null) && !RS.trackerHasCard({ value: {} }), 'nothing there')
  const entry = firstOf(run)
  ok(RS.entryHasCard(run, entry), 'its entry')
  ok(!RS.entryHasCard(run, { ...entry, value: { ...entry.value, visibility: 'unlisted' } }), 'an entry moved off it')
  ok(!RS.entryHasCard(mood, firstOf(mood)), 'an entry of one off your profile')
  ok(!RS.entryHasCard(pulse, { uri: `${SPACE}/${PREVIEW_DID}/app.ethogram.entry/e1`, value: {} }), 'an entry in a space')
  const cold = (t, e) => feedItemFromRecords(e, t, null, { did: PREVIEW_DID })
  ok(RS.itemHasCard(cold(run, entry)), 'an item read from its owner’s host')
  ok(!('offProfile' in cold(run, entry)), 'which carries no mark when it is public')
  ok(!RS.itemHasCard(cold(mood, firstOf(mood))), 'off the profile')
  ok(!RS.itemHasCard({ type: 'milestone', uri: run.uri }) && !RS.itemHasCard({ uri: entry.uri, live: true }), 'a step or a running clock')
})

await check('what the share sheet is told: as a friend’s feed names it, never a private column', () => {
  const entry = { uri: 'at://x/app.ethogram.entry/1', rkey: '1', value: { date: '2026-12-18', value: 1, title: 'Garlic in' } }
  const list = { uri: 'at://x/app.ethogram.list/1', substrate: 'list', value: { name: 'Garden log', inputMethod: 'note' } }
  eq(RS.entryShareName(list, entry), 'Garden log: Garlic in')
  const toggle = { uri: 'at://x/app.ethogram.number/1', substrate: 'number', value: { name: 'Stretch', inputMethod: 'toggle' } }
  eq(RS.entryShareName(toggle, { ...entry, value: { date: '2026-12-18', value: 1 } }), 'Stretch')
  ok(/^Run [\d.]+ (km|mi)$/.test(RS.entryShareName(run, firstOf(run))), RS.entryShareName(run, firstOf(run)))
  const form = { uri: 'at://x/app.ethogram.dataset/1', substrate: 'dataset', value: { name: 'Doctor', inputMethod: 'form', fields: [{ key: 'why', label: 'Why', type: 'text', visibility: 'private' }] } }
  const joined = { ...entry, value: { date: '2026-12-18', fields: [{ key: 'why', text: 'SECRET' }] } }
  eq(RS.entryShareName(form, joined), 'Doctor', 'a joined row by its tracker alone')
  eq(RS.shareTitle('Run 8.4 km', 'Mira Okafor'), 'Run 8.4 km · Mira Okafor')
  eq(RS.shareTitle('Run 8.4 km'), 'Run 8.4 km')
  eq([RS.shareWords(true, 'this tracker'), RS.shareWords(false, 'this tracker'), RS.shareWords(true), RS.shareOneWords(true), RS.shareOneWords(false)], ['Share this tracker', 'Copy link', 'Share', 'Share a link', 'Copy a link'])
})

/* ----------------------------------------------------------------- copy */

await check('copy: no em dashes, no "league", in anything a builder writes', () => {
  const all = [
    T.checkinSummaryPayload({ name: 'Evening check-in', answers, session }),
    T.referralInvitePayload({ session }),
    T.challengeInvitePayload({ challenge: autumn, session }),
    T.groupInvitePayload({ session, group: { did: MIRA, handle: 'longrun.ethogram.app', name: 'Long Run Club' } }),
    T.widgetSharePayload({ heading: 'Run', headline: { value: '14.1', unit: 'km' }, session, tracker: run }),
    T.reportSharePayload({ title: 'Weekly review', widgetCount: 5, session }),
    B.boardSharePayload({ dashboard: st.dashboards.find((d) => d.value.title === 'Weekly review'), widgets: st.widgets, trackers: st.trackers, entriesByTracker: st.entriesByTracker, session }),
    T.accountabilityPost({ name: 'Run', substrate: 'number', figure: L.logShareFigure(run, st.entriesByTracker[run.uri] || [], { now }) }),
  ]
  for (const p of all) {
    ok(!/—/.test(words(p)), `no em dash: ${words(p)}`)
    ok(!/league/i.test(words(p)), `no league: ${words(p)}`)
  }
  ok(!/—/.test(T.logPostText({ trackerName: 'Garden log', kind: 'list', note: 'Garlic in' })), 'the auto-share list post')
  eq(T.logPostText({ trackerName: 'Garden log', kind: 'list', note: 'Garlic in' }), 'New entry in Garden log: “Garlic in”', 'a list post')
})

console.log('')
if (failed) {
  console.error(`check-sharing: ${failed} of ${failed + passed} checks FAILED`)
  process.exit(1)
}
console.log(`check-sharing: ${passed} checks passed`)
