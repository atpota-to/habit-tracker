#!/usr/bin/env node
/**
 * check-sharing — asserts the Bluesky sharing models (plan P6.14):
 *
 *   utils/shareText.js     the payload builders: the check-in summary (public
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
 *                          (no figure in the text, the card or the OG image)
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
const { goalReached } = await import('../src/utils/metrics.js')
const { deriveGoalStatus } = await import('../src/utils/goals.js')
const { readFileSync } = await import('node:fs')
const { postBudget, utf8Len, POST_MAX_GRAPHEMES } = await import('../src/utils/richtext.js')
const { shareUrl, ogImageUrl } = await import('../src/utils/og.js')
const { sendComposedPost } = await import('../src/services/postService.js')
const { widgetTile } = await import('../src/utils/dashboard.js')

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

const now = new Date(ARTBOARD_NOW)
const fx = buildFixture(PREVIEW_DID, now, { variant: 'dashboards' })
const st = fx.snapshot
const tracker = (name) => st.trackers.find((t) => t.value.name === name)
const run = tracker('Run')
const mood = tracker('Mood')
const water = tracker('Water')
const stretch = tracker('Stretch')
const session = { did: PREVIEW_DID, handle: 'alexrivera.bsky.social' }
const SPACE = `at://${PREVIEW_DID}/space/to.atpota.tracker.personal/self`
const pulse = { uri: `${SPACE}/${PREVIEW_DID}/to.atpota.tracker.number/p1`, space: SPACE, value: { name: 'Resting pulse', visibility: 'public' } }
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
  eq(p.embed.external.title, 'Evening check-in · [App name]', 'the card title')
  ok(p.embed.external.description.startsWith('Water, Stretch, Run. '), `the card names the public trackers (${p.embed.external.description})`)
  ok(!('mentions' in p) || !p.mentions?.length, 'no mentions')
})

await check('checkinSummaryPayload: the link carries your referral and lands on your profile', () => {
  const p = T.checkinSummaryPayload({ name: 'Evening check-in', answers, session })
  const q = params(p.link)
  ok(new URL(p.link, 'https://app.test').pathname === '/s', 'through the /s share route')
  eq(q.get('ref'), 'alexrivera.bsky.social', 'the ref')
  eq(q.get('to'), '/profile/alexrivera.bsky.social', 'your public profile')
  eq(q.get('title'), 'Evening check-in', 'the OG title')
  eq(q.get('subtitle'), 'Water · Stretch · Run', 'the OG subtitle names only public trackers')
  eq(p.ogImageUrl, ogImageUrl({ kind: 'log', title: 'Evening check-in', subtitle: 'Water · Stretch · Run', handle: session.handle }), 'the OG image')
  const byDid = T.checkinSummaryPayload({ name: 'Evening check-in', answers, session: { did: PREVIEW_DID } })
  eq(params(byDid.link).get('ref'), PREVIEW_DID, 'the DID refers when there is no handle')
  eq(params(byDid.link).get('to'), `/profile/${PREVIEW_DID}`, 'and names the profile')
})

await check('checkinSummaryPayload: nothing public, the check-in alone; nothing answered, nothing offered', () => {
  const p = T.checkinSummaryPayload({ name: 'Evening check-in', answers: [{ tracker: mood, text: 'Good' }], streak: '24 days', session })
  eq(p.message, 'Evening check-in done.\nCheck-in streak: 24 days.', 'only Mood: the check-in and the streak, no answer')
  ok(p.omittedAll === true && !/Mood|Good/.test(words(p)), 'nothing of Mood, and it says the answers are left out')
  eq(params(p.link).get('subtitle'), null, 'no tracker names on the OG card')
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
  const many = Array.from({ length: 12 }, (_, i) => ({ tracker: { uri: `at://${PREVIEW_DID}/to.atpota.tracker.number/t${i}`, value: { name: `Tracker number ${i + 1}`, visibility: 'public' } }, text: 'x'.repeat(80) }))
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
  const q = params(p.link)
  eq(q.get('ref'), 'alexrivera.bsky.social', 'the referral code')
  eq(q.get('to'), '/', 'lands on Home')
  eq(q.get('kind'), 'referral', 'the referral OG card')
  ok(p.link === shareUrl({ kind: 'referral', title: 'Join @alexrivera.bsky.social on [App name]', subtitle: 'Check in once or twice a day. Track anything.', handle: 'alexrivera.bsky.social', ref: 'alexrivera.bsky.social', to: '/' }), 'shareUrl, built from the session')
  ok(JSON.stringify(p.embed) === JSON.stringify(T.inviteCardEmbed({ link: p.link, handle: 'alexrivera.bsky.social' })), 'inviteCardEmbed')
  eq(p.embed.external.title, 'Join @alexrivera.bsky.social on [App name]', 'the card title')
  eq(T.referralInvitePayload({ session: { did: PREVIEW_DID } }).embed.external.title, 'Join on [App name]', 'no handle: no stray space')
  eq(params(T.referralInvitePayload({ session: { did: PREVIEW_DID } }).link).get('ref'), PREVIEW_DID, 'the DID refers when there is no handle')
  eq(params(T.referralInvitePayload({ session: { did: PREVIEW_DID, handle: '@alex.test' } }).link).get('ref'), 'alex.test', 'the "@" is dropped')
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
  ok(T.challengeInvitePayload({ challenge: { uri: `${SPACE.replace('personal/self', 'group/g1')}/${PREVIEW_DID}/to.atpota.tracker.challenge/c1`, value: autumn.value }, session }) === null, 'a space-form uri: null')
  ok(T.challengeInvitePayload({ challenge: { ...autumn, space: SPACE }, session }) === null, 'a record with a space: null')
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
  eq(params(p.link).get('to'), `/profile/${did}/${nsid}/${rkey}`, 'a chart lands on its tracker’s public page, not your Board')
  ok(B.chartShareable(runChart, run, entries(run)), 'Run’s chart can be posted')
  ok(B.chartSharePayload({ widget: moodChart, tracker: mood, entries: entries(mood), session }) === null && !B.chartShareable(moodChart, mood, entries(mood)), 'Mood’s never')
  ok(B.chartSharePayload({ widget: runChart, tracker: null, session }) === null, 'a chart whose tracker is gone: null')
  const b = B.boardSharePayload({ dashboard: weekly, widgets: st.widgets, trackers: st.trackers, entriesByTracker: st.entriesByTracker, session })
  const lines = b.message.split('\n')
  eq(lines[0], 'Weekly review:', 'the board’s name heads it')
  ok(lines.includes(B.chartLine(runChart, run, entries(run))), `Run’s figure as its tile shows it (${b.message})`)
  ok(!/Mood/.test(words(b)), 'nothing of Mood in the post or the card')
  eq(b.omitted, ['Mood'], 'Mood named as left out')
  eq(C.composerPrivacy({ payload: b }), 'Bluesky posts are public, so Mood is left out.', 'and the composer says so')
  eq(b.subject, weekly.uri, 'names the board')
  eq(params(b.link).get('to'), '/profile/alexrivera.bsky.social', 'a board lands on your profile, never /trackers/board')
  ok(points(b.message) <= POST_MAX_GRAPHEMES, 'fits a post')
  ok(B.boardSharePayload({ session }) === null, 'no board, nothing')
  ok(B.boardSharePayload({ dashboard: weekly, widgets: [moodChart], trackers: st.trackers, entriesByTracker: st.entriesByTracker, session }) === null, 'a board of off-profile charts only: nothing to share')
  ok(B.boardSharePayload({ dashboard: { ...weekly, space: SPACE }, widgets: st.widgets, trackers: st.trackers, entriesByTracker: st.entriesByTracker, session }) === null, 'a board in a space: null')
})

/* ------------------------------------------------- auto-share: the figure */

await check('shareLog: a weekly summed goal posts its week, never the all-time total', () => {
  const entries = st.entriesByTracker[run.uri] || []
  const f = L.logShareFigure(run, entries, { now })
  eq(f, { valueText: '14.1 of 20 km', period: 'this week', total: false, streak: 0 }, 'Run: the week against 20 km')
  const post = T.accountabilityPost({ name: 'Run', substrate: 'number', figure: f, share: run.value.share || null, handle: session.handle, ref: session.handle })
  eq(post.message, 'Run this week: 14.1 of 20 km', 'worded as a total')
  ok(!/163/.test(words(post)), 'the all-time sum appears nowhere')
  eq(post.embed.external.description, '14.1 of 20 km this week · Check in once or twice a day. Track anything.', 'the card')
  eq(params(post.link).get('value'), '14.1 of 20 km this week', 'the OG value')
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

await check('goalReached: "Hit the goal" fires only when the goal engine says met', () => {
  // A week of 3 km a day, Monday 26 Oct to Saturday 31 Oct 2026.
  const at = new Date(2026, 9, 31, 12)
  const key = (d) => `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
  const days = (from, to, value) => {
    const out = []
    for (let d = from; d <= to; d++) out.push({ value: { date: key(new Date(2026, 9, d)), value } })
    return out
  }
  const km = { substrate: 'number', value: { name: 'Run', inputMethod: 'value', scale: 1, unit: 'km', goal: { type: 'reach', aggregation: 'sum', direction: 'increase', targetValue: 200, period: 'week', scope: 'current' } } }
  const fiveDays = [...days(1, 25, 30), ...days(26, 30, 30)]
  eq(deriveGoalStatus(km, fiveDays, { now: at }).label, '15 / 20 km', 'the week so far')
  ok(goalReached(km, fiveDays, { now: at }) === false, '15 of 20 km this week is not the goal, whatever the month adds up to')
  ok(goalReached(km, [...fiveDays, ...days(31, 31, 60)], { now: at }) === true, '21 km this week is')
  const darts = { substrate: 'game', value: { name: 'Darts', goal: { type: 'reach', basis: 'count', targetValue: 10 } } }
  const match = (d) => ({ value: { date: key(new Date(2026, 9, d)), value: 21, endedAt: 'x', result: 'win' } })
  ok(goalReached(darts, [match(30)], { now: at }) === false, 'a game counts matches: one match scoring 21 is not 10 matches')
  ok(goalReached(darts, Array.from({ length: 10 }, (_, i) => match(20 + i)), { now: at }) === true, 'ten matches are')
  const weight = { substrate: 'number', value: { name: 'Weight', inputMethod: 'value', scale: 1, unit: 'kg', goal: { type: 'reach', aggregation: 'latest', direction: 'decrease', targetValue: 700 } } }
  ok(goalReached(weight, [], { now: at }) === false, 'nothing weighed yet is not "down to 70 kg"')
  ok(goalReached({ value: { goal: { type: 'streak', cadence: { frequency: 'daily' } } } }, days(1, 31, 1)) === false, 'a streak never "reaches"')
})

await check('accountabilityPost: a streak names its cadence', () => {
  const week = T.accountabilityPost({ name: 'Gym', substrate: 'number', event: 'streak', figure: { streak: 7, streakUnit: 'week' } })
  eq(week.message, '7-week streak on Gym.', 'the post')
  eq(week.embed.external.title, '7-week streak: Gym', 'the card')
  eq(params(week.link).get('unit'), 'weeks', 'the OG unit')
  eq(T.accountabilityPost({ name: 'Gym', substrate: 'number', figure: { valueText: '1', streak: 4, streakUnit: 'month' } }).message, 'Logged Gym: 1 · 4-month streak', 'a log carrying the streak')
  const day = T.accountabilityPost({ name: 'Stretch', substrate: 'number', event: 'streak', figure: { streak: 30 } })
  eq([day.message, params(day.link).get('unit')], ['30-day streak on Stretch.', 'days'], 'no unit given: days')
})

await check('shareLog: a weekly or monthly streak goal posts its own unit, never "N-day" (F4-1)', () => {
  // Gym: a yes or no, one a week, logged in each of the last three weeks.
  const e = (date) => ({ value: { date, value: 1 } })
  const gym = { uri: 'at://did:me/to.atpota.tracker.number/gym', substrate: 'number', value: { name: 'Gym', inputMethod: 'toggle', goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 1 } } } }
  const f = L.logShareFigure(gym, ['2026-09-29', '2026-10-06', '2026-10-13'].map(e), { now })
  ok(f.streak >= 2, `the weeks count (${f.streak})`)
  eq(f.streakUnit, 'week', 'the figure carries the cadence')
  const post = T.accountabilityPost({ name: 'Gym', substrate: 'number', event: 'streak', figure: f })
  eq(post.message, `${f.streak}-week streak on Gym.`, 'the post')
  eq(post.embed.external.title, `${f.streak}-week streak: Gym`, 'the card')
  eq(params(post.link).get('unit'), 'weeks', 'the OG image')
  eq(T.accountabilityPost({ name: 'Gym', substrate: 'number', figure: f }).message, `Logged Gym · ${f.streak}-week streak`, 'a log carrying it')
  const monthly = { ...gym, value: { ...gym.value, goal: { type: 'streak', cadence: { frequency: 'monthly', timesPerPeriod: 1 } } } }
  eq(L.logShareFigure(monthly, ['2026-08-03', '2026-09-03', '2026-10-03'].map(e), { now }).streakUnit, 'month', 'a monthly one')
  // A time tracker's streak counts sessions per day, in the goal's cadence too.
  const reading = { uri: 'at://did:me/to.atpota.tracker.time/r', substrate: 'time', value: { name: 'Reading', goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 1 } } } }
  const sessions = ['2026-10-06', '2026-10-13'].map((date) => ({ value: { date, value: 600 } }))
  eq(L.logShareFigure(reading, sessions, { now }).streakUnit, 'week', 'a time streak')
  eq(L.logShareFigure(stretch, st.entriesByTracker[stretch.uri] || [], { now }).streakUnit, 'day', 'a daily one stays days')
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
    eq(params(p.link).get('value'), null, 'no OG value')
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
  const run = (visibility) => ({ uri: `at://${PREVIEW_DID}/to.atpota.tracker.number/run`, value: { name: 'Run', visibility } })
  eq(C.offProfileName(run('public')), null, 'a public tracker: the plain sentence')
  eq(C.offProfileName(run('unlisted')), 'Run', 'saved off your profile')
  eq(C.offProfileName(run('public'), { visibility: 'unlisted' }), 'Run', 'Off your profile chosen, not saved: already off')
  eq(C.offProfileName(run('unlisted'), { visibility: 'public' }), null, 'On your profile chosen, not saved: already public')
  eq(C.offProfileName(run('public'), { visibility: 'bogus' }), null, 'an unknown word falls back to the saved one')
  eq(C.offProfileName(run(undefined)), 'Run', 'no visibility saved reads as off your profile (the store’s default)')
  eq(C.offProfileName({ uri: run().uri, value: { visibility: 'unlisted' } }), '', 'unnamed: the sentence says This tracker')
  eq(C.offProfileName({ ...run('unlisted'), space: 'at://did:plc:x/space/to.atpota.tracker.personal/self' }), null, 'in a space: refused outright, not this sentence')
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

await check('shareCompose: the first run, Not now, Copy link, the post’s address', () => {
  eq(C.firstRunLine('Run'), 'Post this one, and Run’s later posts go out without asking.', 'first run: posting is the yes')
  eq(C.firstRunLine(''), 'Post this one, and this tracker’s later posts go out without asking.', 'first run, unnamed')
  eq(C.notNowWords('Run'), 'Not posted. You’ll see Run’s next post before it goes out.', 'Not now: skips this one, asks again')
  eq(C.copiedWords({ kind: 'challenge' }), 'Challenge link copied', 'a challenge')
  eq(C.copiedWords({ kind: 'invite' }), 'Invite link copied', 'an invite')
  eq(C.copiedWords({ kind: 'log' }), 'Link copied', 'anything else')
  eq(C.bskyPostUrl(`at://${PREVIEW_DID}/app.bsky.feed.post/3kpost`, 'alexrivera.bsky.social'), 'https://bsky.app/profile/alexrivera.bsky.social/post/3kpost', 'by handle')
  eq(C.bskyPostUrl(`at://${PREVIEW_DID}/app.bsky.feed.post/3kpost`), `https://bsky.app/profile/${encodeURIComponent(PREVIEW_DID)}/post/3kpost`, 'by DID')
  eq(C.bskyPostUrl(run.uri, 'x'), null, 'not a post')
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

await check('shareCompose: something in a group is in a group, never a space (E2, wave 6e L11)', () => {
  const group = `at://did:plc:rowan/space/to.atpota.tracker.group/3kcrew/did:plc:rowan/to.atpota.tracker.number/c1`
  const hosted = `at://did:plc:club/space/to.atpota.tracker.hostedGroup/self/${PREVIEW_DID}/to.atpota.tracker.number/c2`
  const blocked = (payload) => C.composeBlocker({ payload, message: 'Hi' })?.text
  const told = (payload) => (typeof C.spaceRefusedToast === 'function' ? C.spaceRefusedToast(payload) : 'no spaceRefusedToast')
  eq(blocked({ subject: group }), 'This is in a private group, so it can’t go on Bluesky.', 'a group')
  // An Open Social group, whose admins decide who reads it, is "a group";
  // your own space "your private space" (spec §7).
  eq(blocked({ trackerUri: hosted }), 'This is in a group, so it can’t go on Bluesky.', 'a group host’s group')
  eq(blocked({ subject: pulse.uri }), 'This is in your private space, so it can’t go on Bluesky.', 'your private space')
  eq(told({ subject: group }), 'That’s in a private group, so it isn’t posted to Bluesky.', 'the toast for a group')
  eq(told({ trackerUri: hosted }), 'That’s in a group, so it isn’t posted to Bluesky.', 'and for a group host’s group')
  eq(told({ trackerUri: pulse.uri }), 'That’s in your private space, so it isn’t posted to Bluesky.', 'and for your private space')
  eq(told({ subject: group, trackerUri: hosted }), 'That’s in a group, so it isn’t posted to Bluesky.', 'groups of both kinds: a group')
  eq(told({ subject: pulse.uri, trackerUri: group }), 'That’s in your private space or a private group, so it isn’t posted to Bluesky.', 'both places')
  eq(told({ subject: run.uri }), null, 'nothing private: no toast')
  const src = readFileSync(new URL('../src/app/Composer.jsx', import.meta.url), 'utf8')
  ok(src.includes('spaceRefusedToast(payload)') && !/private space/.test(src.replace(/\/\/.*$/gm, '')), 'the composer’s toast comes from spaceRefusedToast, with no words of its own')
})

// wave 6e L11: the place words payloadPlace (and the store's refusals) read,
// utils/groups.js#placesWords.
await check('groups.js#placesWords: one place, or both, a group never a space', async () => {
  const { placesWords } = await import('../src/utils/groups.js')
  const P = 'at://did:plc:me/space/to.atpota.tracker.personal/self'
  const OTHER = 'at://did:plc:mira/space/to.atpota.tracker.personal/self'
  const G = 'at://did:plc:rowan/space/to.atpota.tracker.group/3kcrew'
  const H = 'at://did:plc:club/space/to.atpota.tracker.hostedGroup/self'
  eq(placesWords([P]), 'your private space')
  eq(placesWords([`${G}/did:plc:rowan/to.atpota.tracker.number/3k`]), 'a private group', 'a record’s URI reads its space')
  eq(placesWords([H]), 'a group', 'an Open Social group')
  eq(placesWords([G, H]), 'a group', 'groups of both kinds')
  eq(placesWords([P, G]), 'your private space or a private group')
  eq(placesWords([P, H]), 'your private space or a group')
  eq(placesWords([OTHER], { me: 'did:plc:me' }), 'a private space', 'someone else’s space, the viewer given')
  eq(placesWords([P], { me: 'did:plc:me' }), 'your private space', 'yours, the viewer given')
  eq(placesWords([OTHER]), 'your private space', 'no viewer: read as yours, as spacePlace does')
  eq(placesWords([]), '')
  eq(placesWords(['at://did:plc:me/to.atpota.tracker.number/3k', null, 7]), '', 'nothing in a space')
  eq(placesWords(G), 'a private group', 'one given bare')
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

/* ----------------------------------------------------------------- copy */

await check('copy: no em dashes, no "league", in anything a builder writes', () => {
  const all = [
    T.checkinSummaryPayload({ name: 'Evening check-in', answers, session }),
    T.referralInvitePayload({ session }),
    T.challengeInvitePayload({ challenge: autumn, session }),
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
