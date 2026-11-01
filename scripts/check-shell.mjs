#!/usr/bin/env node
// Checks the new shell's pure parts (plan P2.8 to P2.11):
//   app/nav.js        recordKind, the path builders, recordTarget (the
//                     record permalink dispatch), tabForPath, publicPageOf
//                     (the addresses a visitor reads signed out, P6.19, and
//                     the crafted ones that aren't), isPushed / canGoBack /
//                     goBack (a cold Back's parent is still the visit's first
//                     page; hooks/useYouBack.js#backParent reads the same)
//   app/gate.js       gatePhase, flowBootShape, bootChrome, signedOutView
//   app/pageTransition.js  transitionFor: which way a route change moves (a
//                     push, back, another place, into or out of a flow, a
//                     step), and the routes that are one screen
//   app/overlays.js   the overlay store and holdsCompose (the composer never
//                     interrupts a check-in)
//   app/keyboard.js   keyName, isTextTarget, the layer stack (newest wins,
//                     `false` passes down, character keys off with the setting)
//   app/syncWords.js  the sync status words, and when a page draws them
//   state/syncStore.js  busySince (when changes began waiting to sync); the
//                     online flag follows the browser's events, signed in or out
//   app/useRouteFocus.js  describeControl / findControl (Back puts focus on
//                     the control that opened the page)
//   state/celebrationStore.js  a celebration taken back (retractCelebration)
//   utils/mobileAutofocus.js  autoFocusedField over fake elements: what a
//                     touch device blurs (a field that mounted focused) and
//                     keeps (data-tap-focus, a time or date picker, a radio)
//   state/toastStore.js  holdToast (a held toast waits, let go it runs on),
//                     ACTION_TTL (a toast with an action lives at least 8s)
//   hooks/useDocumentTitle.js  headingWords and titleFor: the tab reads
//                     "<the screen's h1> · <app>"
//   screens/auth/authWords.js  plain words for OAuth errors, the return path
//   state/uiStore.js  the composer registry (queue, drain in order, cap)
//   utils/permalinks  isFlowPath for the new flows; a malformed escape
//                     parses as no record instead of throwing
//   oauth-client-backend.js  the sign-in trip's nonce (readCallbackQuery,
//                     addPendingSignIn, claimPendingSignIn), and initialize()
//                     against a fake window and backend: a `?session=&did=`
//                     is taken only back from a sign-in this browser started
//   api/share.js      /s never forwards the OAuth trip's params
//   state/trackerStore.js  signed out, every guarded mutation (the ones a
//                     public page can reach and the rest: folders,
//                     dashboards, widgets) refuses before any optimistic
//                     change; refused
//                     writes (state.refused, wasRefused, claimRefused):
//                     bundled with esbuild, its outbox in memory, run against
//                     a fake agent
//
//   node scripts/check-shell.mjs
//
// Shaped like check-checkin.mjs: ok(cond, what) inside group(name, fn), a
// final count, exit 1 on any failure. Plain Node: the modules are imported as
// they ship (React and React Router load but nothing renders).
import path from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
const load = (rel) => import(pathToFileURL(path.join(ROOT, rel)).href)

let passed = 0
const failures = []
let current = ''
function ok(cond, what) {
  if (cond) passed++
  else failures.push(`${current} · ${what}`)
}
async function group(name, fn) {
  current = name
  try {
    await fn()
  } catch (e) {
    failures.push(`${name} · threw ${e?.stack || e}`)
  }
}
const eq = (a, b) => JSON.stringify(a) === JSON.stringify(b)

const nav = await load('src/app/nav.js')
const gate = await load('src/app/gate.js')
const overlays = await load('src/app/overlays.js')
const keyboard = await load('src/app/keyboard.js')
const { syncWords, syncShown, connectionOf } = await load('src/app/syncWords.js')
const syncStore = await load('src/state/syncStore.js')
const ui = await load('src/state/uiStore.js')
const { isFlowPath, parseRecordRoute } = await load('src/utils/permalinks.js')
const device = await load('src/state/checkinDevice.js')
const authWords = await load('src/screens/auth/authWords.js')
const routeFocus = await load('src/app/useRouteFocus.js')
const celebrations = await load('src/state/celebrationStore.js')
const routerBridge = await load('src/state/router.js')
const youBack = await load('src/hooks/useYouBack.js')
const oauth = await load('oauth-client-backend.js')
const share = await load('api/share.js')

const ME = 'did:plc:me'
const NS = 'to.atpota.tracker'
const RUN = `at://${ME}/${NS}.number/run1`
const SPACE_RUN = `at://${ME}/space/${NS}.personal/self/${ME}/${NS}.number/r2`
const CH = `at://did:plc:jonas/${NS}.challenge/c1`
const ENTRY = `at://did:plc:mira/${NS}.entry/e1`
const enc = encodeURIComponent

await group('nav · recordKind', () => {
  for (const s of ['number', 'time', 'list', 'dataset', 'game', 'project'])
    ok(nav.recordKind(`${NS}.${s}`) === 'tracker', `${s} is a tracker`)
  ok(nav.recordKind(`${NS}.challenge`) === 'challenge', 'challenge')
  ok(nav.recordKind(`${NS}.entry`) === 'entry', 'entry')
  ok(nav.recordKind(`${NS}.folder`) === 'folder', 'folder')
  ok(nav.recordKind(`${NS}.checkins`) === null, 'the check-ins record has no screen')
  ok(nav.recordKind('app.bsky.feed.post') === null, 'another lexicon')
})

await group('nav · paths', () => {
  ok(nav.trackerPath(RUN) === `/profile/${ME}/${NS}.number/run1`, 'a tracker permalink')
  ok(nav.trackerPath(SPACE_RUN) === `/space/${ME}/${NS}.personal/self/${ME}/${NS}.number/r2`, 'a space permalink')
  ok(nav.trackerPath('nonsense') === '/trackers', 'a bad uri falls back to Trackers')
  ok(nav.trackerHistoryPath(RUN).endsWith('/run1/history'), 'history')
  ok(nav.trackerSettingsPath(RUN).endsWith('/run1/edit'), 'settings')
  ok(nav.trackerSettingsPath(RUN, 'goal').endsWith('/run1/edit/goal'), 'a settings section')
  ok(nav.checkinPath('evening') === '/check-in/evening', 'a check-in')
  ok(nav.checkinDonePath('evening') === '/check-in/evening/done', 'its summary')
  ok(nav.checkinSetupPath('new') === '/check-ins/new', 'a check-in setup')
  ok(nav.profilePath('did:plc:mira') === '/profile/did%3Aplc%3Amira', 'a profile (encoded)')
  ok(nav.profilePath('mira.bsky.social', 'people') === '/profile/mira.bsky.social/people', 'a profile tab')
  ok(nav.profilePath(null) === '/profile', 'no actor is You')
  ok(nav.activityPath('did:plc:mira', 'e1') === '/activity/did%3Aplc%3Amira/e1', 'activity from did and rkey')
  ok(nav.activityPath(ENTRY) === '/activity/did%3Aplc%3Amira/e1', 'activity from the entry uri')
  ok(nav.activityPath(null) === '/friends', 'no entry falls back to Friends')
  ok(nav.challengePath(CH) === '/challenge/did%3Aplc%3Ajonas/c1', 'a challenge')
  ok(nav.challengePath('x') === '/friends/groups', 'a bad challenge uri falls back to Groups')
})

await group('nav · recordTarget (the kept permalinks)', () => {
  const p = `/profile/${ME}/${NS}.number/run1`
  ok(eq(nav.recordTarget(p), { screen: 'Tracker', props: { suffix: null } }), 'a tracker')
  ok(eq(nav.recordTarget(`${p}/history`), { screen: 'Tracker', props: { suffix: 'history' } }), 'its history')
  ok(eq(nav.recordTarget(`${p}/log`), { screen: 'Tracker', props: { suffix: 'log' } }), 'the old log suffix')
  ok(eq(nav.recordTarget(`${p}/edit`), { screen: 'TrackerSettings', props: { section: null } }), 'its settings')
  ok(eq(nav.recordTarget(`${p}/edit/goal`), { screen: 'TrackerSettings', props: { section: 'goal' } }), 'a settings section')
  ok(nav.recordTarget(`${p}/bogus`).screen === 'NotFound', 'an unknown suffix')
  ok(nav.recordTarget(`/profile/alice.bsky.social/${NS}.time/t1`).screen === 'Tracker', 'a handle in the link')
  ok(nav.recordTarget(`/space/${ME}/${NS}.personal/self/${ME}/${NS}.list/l1`).screen === 'Tracker', 'the space form')
  ok(nav.recordTarget(`/profile/did:plc:jonas/${NS}.challenge/c1`).screen === 'Challenge', 'an old challenge link')
  ok(nav.recordTarget(`/profile/did:plc:jonas/${NS}.challenge/c1/edit`).screen === 'NotFound', 'a challenge has no settings page')
  ok(nav.recordTarget(`/profile/did:plc:mira/${NS}.entry/e1`).screen === 'Activity', 'an entry')
  ok(nav.recordTarget(`/profile/${ME}/${NS}.folder/f1`).redirect === '/trackers?group=folder', 'a folder goes to Trackers by folder')
  ok(nav.recordTarget(`/profile/${ME}/app.bsky.feed.post/x`).screen === 'NotFound', 'another lexicon')
  ok(nav.recordTarget(`/profile/${ME}`).screen === 'NotFound', 'a profile is not a record')
})

await group('nav · publicPageOf (the public pages signed out, P6.19)', () => {
  const MIRA = 'did:plc:mira'
  const RUN9 = `at://${MIRA}/${NS}.number/run9`
  const cases = [
    // A profile: a DID (as written, encoded as profilePath writes it), a handle, '@'.
    [`/profile/${MIRA}`, 'profile'],
    [nav.profilePath(MIRA), 'profile'],
    ['/profile/miraokafor.bsky.social', 'profile'],
    ['/profile/@miraokafor.bsky.social', 'profile'],
    ['/profile/miraokafor.bsky.social/', 'profile'],
    ['/profile/miraokafor.bsky.social?ref=alexrivera.bsky.social', 'profile'],
    ['/profile/miraokafor.bsky.social#top', 'profile'],
    // Its tabs, today's and the older names; an unknown one is not found.
    ...['trackers', 'check-ins', 'badges', 'followers', 'following', 'activity', 'checkins', 'people'].map((t) => [nav.profilePath(MIRA, t), 'profile']),
    ['/profile/miraokafor.bsky.social/People', 'profile'],
    ['/profile/miraokafor.bsky.social/followers/', 'profile'],
    ['/profile/miraokafor.bsky.social/bogus', null],
    // You and your profile's editor are yours; an actor named "edit" with a tab is a profile (the router draws one).
    ['/profile', null],
    ['/profile/', null],
    ['/profile/edit', null],
    ['/profile/edit/', null],
    ['/profile/edit/followers', 'profile'],
    // A tracker: plain and its history; its log sheet and its settings need an account.
    [nav.trackerPath(RUN9), 'tracker'],
    [`${nav.trackerPath(RUN9)}/`, 'tracker'],
    [nav.trackerHistoryPath(RUN9), 'tracker'],
    [`${nav.trackerPath(RUN9)}?ref=miraokafor.bsky.social`, 'tracker'],
    [`/profile/${enc(MIRA)}/${NS}.number/run9`, 'tracker'],
    [`/profile/miraokafor.bsky.social/${NS}.time/t1`, 'tracker'],
    ...['number', 'time', 'list', 'dataset', 'game', 'project'].map((k) => [`/profile/${MIRA}/${NS}.${k}/r1`, 'tracker']),
    [nav.trackerPath(RUN9, 'log'), null],
    [nav.trackerSettingsPath(RUN9), null],
    [nav.trackerSettingsPath(RUN9, 'goal'), null],
    [`${nav.trackerPath(RUN9)}/bogus`, null],
    // A challenge and a check-in, by their own routes and their record permalinks.
    [nav.challengePath(CH), 'challenge'],
    ['/challenge/did:plc:jonas/c1', 'challenge'],
    ['/challenge/did:plc:jonas/c1/', 'challenge'],
    ['/challenge/did:plc:jonas/c1?ref=jonasberg.bsky.social', 'challenge'],
    [`/profile/did:plc:jonas/${NS}.challenge/c1`, 'challenge'],
    [`/profile/jonasberg.bsky.social/${NS}.challenge/c1`, 'challenge'],
    [`/profile/did:plc:jonas/${NS}.challenge/c1/edit`, null],
    ['/challenge/did:plc:jonas', null],
    ['/challenge/did:plc:jonas/c1/extra', null],
    [nav.activityPath(ENTRY), 'activity'],
    ['/activity/did:plc:mira/e1/', 'activity'],
    [`/profile/${MIRA}/${NS}.entry/e1`, 'activity'],
    [`/profile/${MIRA}/${NS}.entry/e1/history`, null],
    ['/activity/did:plc:mira', null],
    // Not public: a folder, the space form (a space read needs a session), another lexicon.
    [`/profile/${ME}/${NS}.folder/f1`, null],
    [nav.trackerPath(SPACE_RUN), null],
    [`/space/${ME}/${NS}.group/g1/did:plc:jonas/${NS}.challenge/c2`, null],
    [`/space/${ME}/${NS}.group/g1/${MIRA}/${NS}.entry/e2`, null],
    [`/profile/${ME}/app.bsky.feed.post/x`, null],
    [`/profile/${ME}/${NS}.checkins/self`, null],
    [`/profile/edit/${NS}.number/r1`, null],
    [`/profile/%E0%A4%A/${NS}.number/r1`, null],
    // Crafted (A1, A3, A5): the router matches profile/edit in any case and
    // escaped, finds nothing at an empty segment, and a malformed escape
    // names nobody. None is public; trailing slashes still are.
    ['/profile/Edit', null],
    ['/profile/EDIT', null],
    ['/profile/%45dit', null],
    ['/profile/%65dit', null],
    ['/profile/eDiT/', null],
    [`/profile//${MIRA}`, null],
    [`//profile/${MIRA}`, null],
    [`/profile/${MIRA}//followers`, null],
    [`/profile/${MIRA}//${NS}.number/run9`, null],
    [`/activity//${MIRA}/e1`, null],
    ['/challenge//did:plc:jonas/c1', null],
    ['/challenge/did:plc:jonas//c1', null],
    [`/profile/${MIRA}//`, 'profile'],
    [`${nav.trackerPath(RUN9)}//`, 'tracker'],
    ['/profile/%E0%A4%A', null],
    ['/profile/%E0%A4%A/followers', null],
    [`/profile/${MIRA}/%E0%A4%A`, null],
    ['/challenge/did:plc:jonas/%E0%A4%A', null],
    ['/activity/%E0%A4%A/e1', null],
    // Every other route.
    ...['/', '/friends', '/friends/groups', '/friends/groups/new', '/trackers', '/trackers/board', '/trackers/new', '/check-ins', '/check-in/evening']
      .concat(['/settings', '/notifications', '/achievements', '/leaderboard', '/sign-in', '/create-account', '/feed', '/nowhere'])
      .map((p) => [p, null]),
  ]
  for (const [p, want] of cases) ok(nav.publicPageOf(p) === want, `${p} → ${want}`)
  ok(nav.publicPageOf(undefined) === null && nav.publicPageOf('') === null, 'no address')
})

await group('nav · tabForPath', () => {
  const cases = [
    ['/', 'home'],
    ['/trackers', 'trackers'],
    ['/trackers/board', 'trackers'],
    ['/trackers/new', null],
    ['/check-in/evening', null],
    ['/check-in/evening/done', null],
    ['/check-ins', 'you'],
    ['/check-ins/evening', 'you'],
    ['/friends', 'friends'],
    ['/friends/groups', 'friends'],
    ['/challenge/did:plc:jonas/c1', 'friends'],
    ['/activity/did:plc:mira/e1', 'friends'],
    ['/profile', 'you'],
    ['/profile/edit', 'you'],
    [`/profile/${ME}`, 'you'],
    ['/profile/did:plc:mira', 'friends'],
    ['/profile/did:plc:mira/people', 'friends'],
    [`/profile/${ME}/${NS}.number/run1`, 'trackers'],
    [`/profile/did:plc:mira/${NS}.number/run9`, 'friends'],
    [`/profile/did:plc:jonas/${NS}.challenge/c1`, 'friends'],
    [`/profile/did:plc:mira/${NS}.entry/e1`, 'friends'],
    [`/space/${ME}/${NS}.personal/self/${ME}/${NS}.number/r2`, 'trackers'],
    ['/settings', 'you'],
    ['/settings/blocked', 'you'],
    ['/settings/spaces', 'you'],
    ['/settings/invites', 'you'],
    ['/friends/groups/new-group', 'friends'],
    ['/notifications', 'you'],
    ['/achievements', 'you'],
    ['/leaderboard', 'you'],
    ['/nowhere', null],
  ]
  for (const [p, want] of cases) ok(nav.tabForPath(p, ME) === want, `${p} → ${want}`)
  ok(nav.tabForPath('/trackers/', ME) === 'trackers', 'a trailing slash')
  const me = { did: ME, handle: 'alexrivera.bsky.social' }
  ok(nav.tabForPath('/profile/alexrivera.bsky.social', me) === 'you', 'your own profile by handle is You')
  ok(nav.tabForPath('/profile/@AlexRivera.bsky.social', me) === 'you', 'by handle, case and @ ignored')
  ok(nav.tabForPath(`/profile/alexrivera.bsky.social/${NS}.number/run1`, me) === 'trackers', 'your own tracker by handle is Trackers')
  ok(nav.tabForPath(`/profile/mira.bsky.social/${NS}.number/run9`, me) === 'friends', 'someone else by handle is Friends')
  ok(nav.tabForPath(`/profile/${ME}`, me) === 'you', 'by DID with the object form')
  ok(nav.isMe('alexrivera.bsky.social', me) && !nav.isMe('mira.bsky.social', me) && !nav.isMe('x', null), 'isMe')
})

await group('nav · flowOf (the boot screen of a flow)', () => {
  const cases = [
    ['/check-in/evening', 'checkin'],
    ['/check-in/evening/', 'checkin'],
    ['/check-in/evening/done', 'summary'],
    ['/trackers/new', 'form'],
    ['/trackers/new/details', 'form'],
    ['/friends/groups/new', 'form'],
    ['/friends/groups/new-group', 'form'],
    ['/', null],
    ['/check-ins/evening', null],
    ['/check-in', null],
    ['/trackers', null],
    ['/trackers/newer', null],
    ['/friends/groups', null],
    ['/profile/edit', null],
  ]
  for (const [p, want] of cases) ok(nav.flowOf(p) === want, `${p} → ${want}`)
})

await group('pageTransition · which way a route change moves', async () => {
  const { transitionFor, sameScreen, NEW_TRACKER_STEPS } = await load('src/app/pageTransition.js')
  const run = nav.trackerPath(RUN)
  const mira = `/profile/did:plc:mira/${NS}.number/m1`
  const cases = [
    // Another place: a crossfade, from its own page or from deep in another.
    ['/', '/trackers', 'PUSH', 'tab'],
    ['/trackers', '/friends', 'PUSH', 'tab'],
    [run, '/profile', 'PUSH', 'tab'],
    ['/feed', '/friends', 'REPLACE', 'tab'],
    // Further in, and back out: by the history, or up to a page above.
    ['/trackers', run, 'PUSH', 'forward'],
    [run, `${run}/history`, 'PUSH', 'forward'],
    ['/profile', '/settings', 'PUSH', 'forward'],
    ['/settings', '/settings/blocked', 'PUSH', 'forward'],
    ['/friends', mira, 'PUSH', 'forward'],
    ['/profile/did:plc:mira', '/profile/did:plc:mira/followers', 'PUSH', 'forward'],
    [`${run}/history`, run, 'PUSH', 'back'],
    ['/settings', '/profile', 'POP', 'back'],
    [run, '/trackers', 'POP', 'back'],
    // A place's own page from deeper in it: back up (a tab tapped twice).
    [run, '/trackers', 'PUSH', 'back'],
    ['/friends/groups', '/friends', 'PUSH', 'back'],
    // Flows rise and fall; one flow to another is further in.
    ['/', '/check-in/evening', 'PUSH', 'present'],
    ['/trackers', '/trackers/new', 'PUSH', 'present'],
    ['/friends/groups', '/friends/groups/new', 'PUSH', 'present'],
    ['/check-in/evening', '/check-in/evening/done', 'REPLACE', 'forward'],
    ['/check-in/evening/done', '/', 'PUSH', 'dismiss'],
    ['/trackers/new/who', run, 'REPLACE', 'dismiss'],
    ['/trackers/new', '/trackers', 'POP', 'dismiss'],
    // New tracker's steps, by their order; one page counts as after them.
    ['/trackers/new', '/trackers/new/details', 'REPLACE', 'step-forward'],
    ['/trackers/new/goal', '/trackers/new/details', 'REPLACE', 'step-back'],
    ['/trackers/new/who', '/trackers/new/all', 'REPLACE', 'step-forward'],
    ['/trackers/new/all', '/trackers/new', 'REPLACE', 'step-back'],
    // One screen: nothing moves.
    ['/trackers', '/trackers', 'PUSH', null],
    ['/trackers?group=folder', '/trackers', 'REPLACE', null],
    ['/trackers', '/trackers/board', 'PUSH', null],
    ['/trackers/board', '/trackers', 'POP', null],
    ['/profile/did:plc:mira', '/profile/did:plc:mira/badges', 'PUSH', null],
    ['/profile/did:plc:mira/check-ins', '/profile/did:plc:mira', 'POP', null],
    [`${run}/edit`, `${run}/edit/goal`, 'REPLACE', null],
    // Nothing to go on.
    ['/trackers', null, 'PUSH', null],
  ]
  for (const [from, to, action, want] of cases) ok(transitionFor(from, to, { action, me: ME }) === want, `${from} → ${to} (${action}): ${want}`)
  ok(transitionFor(`/profile/${ME}`, '/trackers', { action: 'PUSH', me: ME }) === 'tab', 'your own profile is You: Trackers is another place')
  ok(transitionFor('/profile/did:plc:mira', '/friends', { action: 'PUSH', me: ME }) === 'back', 'someone else’s profile is in Friends: Friends is up')
  ok(sameScreen(`${run}/edit`, `${run}/edit/details`) && !sameScreen(`${run}/edit`, `${nav.trackerPath(`at://${ME}/${NS}.number/run2`)}/edit`), 'one tracker’s settings sections are one screen, another tracker’s are not')
  const form = await load('src/utils/trackerForm.js')
  ok(eq(NEW_TRACKER_STEPS, [...form.STEPS.map((s) => s.path), form.ONE_PAGE]), 'New tracker’s steps in order agree with utils/trackerForm.js')
})

await group('nav · isPushed, canGoBack and goBack (a cold Back, F1)', () => {
  ok(!nav.isPushed(null) && !nav.isPushed(undefined), 'no location')
  ok(!nav.isPushed({ key: 'default', state: null }), 'the first entry of a visit')
  ok(nav.isPushed({ key: 'k1', state: null }), 'a page the app pushed')
  ok(nav.isPushed({ key: 'k1', state: { from: 'you', hint: { handle: 'x' } } }), 'other state changes nothing')
  ok(!nav.isPushed({ key: 'k2', state: { firstOfVisit: true } }), 'the parent a cold Back put in its place is still the first page')
  ok(eq(nav.FIRST_OF_VISIT, { firstOfVisit: true }) && !nav.isPushed({ key: 'k3', state: nav.FIRST_OF_VISIT }), 'FIRST_OF_VISIT is that state')
  for (const loc of [null, { key: 'default' }, { key: 'k1' }, { key: 'k2', state: nav.FIRST_OF_VISIT }])
    ok(nav.canGoBack(loc) === nav.isPushed(loc), `canGoBack is isPushed (${JSON.stringify(loc)})`)
  // goBack through the router bridge: a fake navigate and location.
  const calls = []
  routerBridge.setNavigator((to, o) => calls.push([to, o]))
  try {
    routerBridge.setLocation({ key: 'default', state: null })
    nav.goBack('/profile/did%3Aplc%3Amira')
    ok(eq(calls.pop(), ['/profile/did%3Aplc%3Amira', { replace: true, state: { firstOfVisit: true } }]), 'cold: replace with the parent, marked the first page')
    routerBridge.setLocation({ key: 'k9', state: { firstOfVisit: true } })
    nav.goBack('/')
    ok(eq(calls.pop(), ['/', { replace: true, state: { firstOfVisit: true } }]), 'on that parent, Back replaces again (never -1 out of the app)')
    routerBridge.setLocation({ key: 'k4', state: null })
    nav.goBack('/')
    ok(eq(calls.pop(), [-1, undefined]), 'pushed: back in history')
  } finally {
    routerBridge.setNavigator(null)
    routerBridge.setLocation(null)
  }
  // A page under You reads the same rule (hooks/useYouBack.js).
  ok(youBack.backParent({ key: 'k5', state: { from: 'you' } }, 'settings').pushed, 'opened from You: pushed')
  ok(!youBack.backParent({ key: 'k6', state: { from: 'you', firstOfVisit: true } }, 'settings').pushed, 'a first page is not pushed under You either')
})

await group('nav · keepVisit (a replace of the visit’s first page keeps it first)', async () => {
  ok(eq(nav.keepVisit({ key: 'default', state: null }), { firstOfVisit: true }), 'the first entry: the replace carries the mark')
  ok(eq(nav.keepVisit({ key: 'k2', state: { firstOfVisit: true } }, { toast: 3 }), { toast: 3, firstOfVisit: true }), 'a parent a cold Back put there: still marked, its own state kept')
  ok(nav.keepVisit({ key: 'k1', state: null }, { toast: 3 })?.toast === 3 && !nav.keepVisit({ key: 'k1', state: null }, { toast: 3 }).firstOfVisit, 'pushed: the state as it is')
  ok(nav.keepVisit({ key: 'k1', state: null }) === undefined, 'pushed with no state: none')
  // A <Navigate replace state={keepVisit(location)}> renders it on every
  // render: nothing to merge hands back the same object, never a new one.
  ok(nav.keepVisit({ key: 'default', state: null }) === nav.FIRST_OF_VISIT && nav.keepVisit({ key: 'default' }, {}) === nav.FIRST_OF_VISIT, 'nothing to merge: FIRST_OF_VISIT itself, the same object each render')
  const marked = { toast: 3, firstOfVisit: true }
  ok(nav.keepVisit({ key: 'default' }, marked) === marked, 'a state that already carries the mark is handed back as it is')
  // Against React Router's own history: a replace gets a fresh key, so only the mark keeps the page the visit's first.
  const { createMemoryHistory, createRouter } = await import('@remix-run/router')
  const history = createMemoryHistory({ initialEntries: ['/profile/x/to.atpota.tracker.number/abc/log'] })
  const router = createRouter({ history, routes: [{ path: '*' }] }).initialize()
  try {
    ok(!nav.isPushed(router.state.location), 'a /log link opened cold is the first page')
    await router.navigate('/profile/x/to.atpota.tracker.number/abc', { replace: true })
    ok(nav.isPushed(router.state.location) && history.index === 0, 'a bare replace reads as pushed with nothing to pop (the bug)')
    await router.navigate('/profile/x/to.atpota.tracker.number/abc/log', { replace: true, state: nav.FIRST_OF_VISIT })
    await router.navigate('/profile/x/to.atpota.tracker.number/abc', { replace: true, state: nav.keepVisit(router.state.location) })
    ok(!nav.isPushed(router.state.location) && history.index === 0, 'keepVisit: still the first page, so Back replaces with the parent')
  } finally {
    router.dispose()
  }
  // New tracker opened cold (a link, or OAuth's return): each step replaces
  // the last, then Create replaces the step with the tracker's page. Every one
  // of those replaces carries the mark, so the made tracker's Back goes to
  // Trackers instead of out of the app; its toast state rides along.
  const flow = createMemoryHistory({ initialEntries: ['/trackers/new'] })
  const r2 = createRouter({ history: flow, routes: [{ path: '*' }] }).initialize()
  try {
    for (const step of ['/trackers/new/details', '/trackers/new/goal', '/trackers/new/who']) {
      await r2.navigate(step, { replace: true, state: nav.keepVisit(r2.state.location) })
    }
    await r2.navigate('/profile/x/to.atpota.tracker.number/made', { replace: true, state: nav.keepVisit(r2.state.location, { madeToast: 7 }) })
    const loc = r2.state.location
    ok(!nav.isPushed(loc) && flow.index === 0 && loc.state?.madeToast === 7, 'a tracker made from a cold New tracker: still the first page, its toast kept')
  } finally {
    r2.dispose()
  }
  // And the screens do that: every replace in New tracker and in a tracker's
  // More (Duplicate) that lands on a page with a Back carries keepVisit. A
  // replace to Trackers (a place, with no Back) needs no mark.
  const { readFileSync } = await import('node:fs')
  for (const rel of ['src/screens/create/NewTracker.jsx', 'src/screens/tracker/settings/MoreSection.jsx']) {
    const src = readFileSync(path.join(ROOT, rel), 'utf8')
    const calls = [...src.matchAll(/navigate\(([^\n]*?replace: true[^\n]*)\)|<Navigate ([^\n]*?\breplace\b[^\n]*)\/>/g)].map((m) => m[1] || m[2])
    const bare = calls.filter((c) => !/^TRACKERS_PATH\b/.test(c) && !/\bkeepVisit\(location/.test(c))
    ok(calls.length > 0 && bare.length === 0, `${rel}: every replace keeps the visit (${bare.length ? bare.join(' | ') : `${calls.length} replaces`})`)
  }
})

await group('AppRoot reads no store (derive-1): a write redraws the gate’s reader, not the root and its effects', async () => {
  // AppRoot holds every app-wide effect; were it to follow the tracker store,
  // each log or tap would redraw all of them. The gate's reader (GateRoot)
  // follows it and hands a memoised Gate only the phase and the boot chrome;
  // reminders, which read the store too, are a leaf of their own.
  const { readFileSync } = await import('node:fs')
  const src = readFileSync(path.join(ROOT, 'src/app/AppRoot.jsx'), 'utf8')
  const from = src.indexOf('export default function AppRoot(')
  const root = from >= 0 ? src.slice(from, src.indexOf('\n}\n', from)) : ''
  ok(root && !/use(Trackers|AppReminders|Sync|Onboarding|Overlays|Auth)\(/.test(root), 'AppRoot calls no store hook')
  ok(/<GateRoot \/>/.test(root) && /<AppReminders \/>/.test(root), 'the gate’s reader and the reminders are its children')
  ok(/const Gate = memo\(function Gate\(\{ phase, chrome, authReady, offline \}\)/.test(src), 'Gate is memoised on the phase, the boot chrome, the session and the connection')
  const gateCode = src.slice(src.indexOf('const Gate = memo('), src.indexOf('function GateRoot(')).split('\n').filter((l) => !/^\s*\/\//.test(l)).join('\n')
  ok(gateCode && !/\bstore\b|useTrackers\(/.test(gateCode), 'Gate reads nothing of the store itself')
})

await group('gate · gatePhase', () => {
  const ready = { status: 'ready', loadedAt: 1, trackers: [{}], folders: [], preferences: { value: { onboardedAt: 'x' } } }
  const empty = { status: 'ready', loadedAt: 1, trackers: [], folders: [], preferences: null }
  const signedIn = { isReady: true, isAuthenticated: true }
  const G = (o) => gate.gatePhase({ auth: signedIn, store: ready, sync: { online: true }, onboardingOpen: false, ...o })
  ok(G({ auth: { isReady: false } }) === 'booting', 'the session resolving')
  ok(G({ auth: { isReady: true, isAuthenticated: false } }) === 'signed-out', 'signed out')
  ok(G({ store: { status: 'idle' } }) === 'booting', 'signed in, the store not started')
  ok(G({ store: { status: 'loading' } }) === 'booting', 'signed in, the first load in flight')
  ok(G({}) === 'ready', 'signed in with data')
  ok(G({ store: { ...ready, status: 'error' } }) === 'ready', 'a failed first load still opens the app (app/effects/LoadErrorPrompt says so, with Try again)')
  ok(G({ store: { ...ready, status: 'error', retrying: true } }) === 'ready', 'a load running again after it keeps the app up (an open flow keeps its draft)')
  ok(G({ store: empty }) === 'onboarding', 'a confirmed empty account')
  ok(G({ store: { ...empty, loadedAt: null } }) === 'booting', 'an empty snapshot waits for the first load (no Home flash before first run)')
  ok(G({ store: { ...empty, loadedAt: null, settledAt: 5 } }) === 'ready', 'empty from a snapshot after a partial load: not first run')
  ok(G({ store: { ...empty, loadedAt: null }, sync: { online: false } }) === 'ready', 'an empty snapshot offline opens (no hold)')
  ok(G({ store: { ...empty, loadedAt: null }, auth: { ...signedIn, offline: true } }) === 'ready', 'an empty snapshot with the backend unreachable opens')
  ok(G({ store: { ...ready, loadedAt: null } }) === 'ready', 'a snapshot with trackers opens at once')
  ok(G({ store: { ...empty, loadedAt: null, preferences: { value: { onboardedAt: 'x' } } } }) === 'ready', 'an onboarded empty snapshot opens at once')
  ok(G({ store: empty, sync: { online: false } }) === 'ready', 'empty while offline: not first run')
  ok(G({ store: { ...empty, preferences: { value: { onboardedAt: 'x' } } } }) === 'ready', 'onboarded already')
  ok(G({ onboardingOpen: true }) === 'onboarding', 'a replay')
  ok(gate.GATE_PHASES.length === 4, 'four phases')
})

await group('gate · signedOutView (what a signed-out address draws)', () => {
  const cases = [
    ['/', 'landing'],
    ['/create-account', 'create-account'],
    ['/create-account/', 'create-account'],
    ['/sign-in', 'sign-in'],
    ['/sign-in/', 'sign-in'],
    ['/profile/did:plc:mira', 'public'],
    [nav.profilePath('did:plc:mira', 'followers'), 'public'],
    [`/profile/did:plc:mira/${NS}.number/run9`, 'public'],
    [`/profile/did:plc:mira/${NS}.number/run9/history`, 'public'],
    [nav.challengePath(CH), 'public'],
    [`/profile/did:plc:jonas/${NS}.challenge/c1`, 'public'],
    [nav.activityPath(ENTRY), 'public'],
    [`/profile/did:plc:mira/${NS}.entry/e1`, 'public'],
    [`/profile/did:plc:mira/${NS}.number/run9/log`, 'sign-in'],
    [`/profile/did:plc:mira/${NS}.number/run9/edit`, 'sign-in'],
    [`/profile/${ME}/${NS}.folder/f1`, 'sign-in'],
    [nav.trackerPath(SPACE_RUN), 'sign-in'],
    ['/profile', 'sign-in'],
    ['/profile/edit', 'sign-in'],
    ['/profile/Edit', 'sign-in'],
    ['/profile/%45dit', 'sign-in'],
    ['//profile/did:plc:mira', 'sign-in'],
    ['/profile//did:plc:mira', 'sign-in'],
    ['/profile/%E0%A4%A', 'sign-in'],
    ['/friends', 'sign-in'],
    ['/friends/groups', 'sign-in'],
    ['/trackers/board', 'sign-in'],
    ['/check-in/evening', 'sign-in'],
  ]
  for (const [p, want] of cases) ok(gate.signedOutView(p) === want, `${p} → ${want}`)
  // The phase is the same at every one of them (html[data-app="signed-out"]).
  const out = { isReady: true, isAuthenticated: false }
  ok(gate.gatePhase({ auth: out, store: { status: 'idle' }, sync: { online: true }, onboardingOpen: false }) === 'signed-out', 'signed out, the store never started: signed-out')
  ok(gate.gatePhase({ auth: out, store: { status: 'idle' }, sync: { online: false }, onboardingOpen: true }) === 'signed-out', 'offline or with a replay asked for: still signed-out')
  ok(gate.GATE_PHASES.length === 4 && gate.GATE_PHASES.includes('signed-out'), 'no phase of its own for a public page')
})

await group('gate · flowBootShape', () => {
  const F = (o) => gate.flowBootShape({ auth: { isReady: false }, isFlow: true, offline: false, hadSession: false, ...o })
  ok(F({}) === 'neutral', 'a flow, nobody known yet: a plain page (the sign-in may be next)')
  ok(F({ hadSession: true }) === 'flow', 'a flow, a session on this device: as the flow')
  ok(F({ auth: { isReady: true, isAuthenticated: true } }) === 'flow', 'a flow, signed in: as the flow')
  ok(F({ isFlow: false }) === null && F({ isFlow: false, hadSession: true }) === null, 'any other address: not a flow boot')
  ok(F({ offline: true, hadSession: true }) === null, 'offline: BootScreen says why')
})

await group('gate · bootChrome', () => {
  const inn = { isReady: true, isAuthenticated: true }
  const setUp = { status: 'loading', preferences: { value: { onboardedAt: '2026-10-01T08:00:00Z' } } }
  const B = (o) => gate.bootChrome({ auth: inn, store: { status: 'loading', preferences: null }, offline: false, hadSession: false, ...o })
  ok(B({ auth: { isReady: false } }) === 'bare', 'the session resolving, none on this device: bare')
  ok(B({ auth: { isReady: false }, hadSession: true }) === 'shell', 'the session resolving on a device that had one: the shell')
  ok(B({}) === 'bare', 'signed in, the first load out, nothing known: bare (first run may be next)')
  ok(B({ store: { status: 'loading', preferences: { value: { theme: 'dark' } } } }) === 'bare', 'preferences without onboardedAt: bare')
  ok(B({ store: setUp }) === 'shell', 'preferences say set up: the shell (first run never opens)')
  ok(B({ store: setUp, offline: true }) === 'bare', 'offline: bare, the loading screen says why')
  ok(B({ store: { status: 'ready', preferences: null, trackers: [] } }) === 'bare', 'an empty snapshot waiting on its first load: bare')
  // The rule bootChrome stands on: onboardedAt means first run never opens.
  const ready = { ...setUp, status: 'ready', trackers: [], folders: [], loadedAt: 1, settledAt: 1 }
  ok(gate.gatePhase({ auth: inn, store: ready, sync: { online: true }, onboardingOpen: false }) === 'ready', 'set up with no trackers: ready, not onboarding')
})

await group('overlays · store and holdsCompose', () => {
  overlays.closeAllOverlays()
  ok(overlays.holdsCompose('/check-in/evening'), 'held during the check-in cards')
  ok(overlays.holdsCompose('/check-in/evening/'), 'a trailing slash too')
  ok(!overlays.holdsCompose('/check-in/evening/done'), 'not on the summary')
  ok(!overlays.holdsCompose('/'), 'not on Home')
  ok(!overlays.holdsCompose('/trackers/new'), 'not in another flow')
  overlays.composeHandler({ message: 'a' })
  overlays.composeHandler({ message: 'b' })
  ok(overlays.getOverlays().held.length === 2 && overlays.getOverlays().open.length === 0, 'requests are queued')
  const id = overlays.releaseHeld()
  ok(id && overlays.getOverlays().open[0].payload.message === 'a', 'released oldest first')
  ok(overlays.holdsCompose('/'), 'another overlay holds the next')
  ok(!overlays.overlaysBusy(), 'not busy')
  overlays.setOverlayBusy(id, true)
  ok(overlays.overlaysBusy(), 'a draft makes it busy')
  overlays.closeOverlay(id)
  ok(!overlays.overlaysBusy() && overlays.getOverlays().open.length === 0, 'closed')
  ok(overlays.releaseHeld() && overlays.getOverlays().open[0].payload.message === 'b', 'the second follows')
  overlays.closeAllOverlays()
  ok(overlays.releaseHeld() === null, 'nothing left')
  const opened = overlays.openOverlay('compose', { message: 'now' })
  ok(
    overlays.getOverlays().open.some((o) => o.id === opened),
    'openOverlay opens at once',
  )
  overlays.closeOverlay('nope')
  ok(overlays.getOverlays().open.length === 1, 'closing an unknown id is a no-op')
  overlays.closeAllOverlays()
})

await group('uiStore · the composer registry', () => {
  ui.setBskyComposeHandler(null)
  for (let i = 0; i < 7; i++) ui.openBskyCompose({ n: i })
  ok(ui.pendingBskyCompose() === 5, 'queued, capped at five')
  const got = []
  ui.setBskyComposeHandler((p) => got.push(p.n))
  ok(eq(got, [2, 3, 4, 5, 6]), 'drained in order on registration, the newest kept')
  ok(ui.pendingBskyCompose() === 0, 'nothing left queued')
  ui.openBskyCompose({ n: 9 })
  ok(eq(got, [2, 3, 4, 5, 6, 9]), 'a request with a handler goes straight through')
  ui.setBskyComposeHandler(null)
  ui.openBskyCompose()
  ok(ui.pendingBskyCompose() === 1, 'an empty payload queues too')
  ui.setBskyComposeHandler(() => {})
})

await group('keyboard · keys and targets', () => {
  ok(keyboard.keyName({ key: 'N' }) === 'n', 'letters are lower case')
  ok(keyboard.keyName({ key: ' ' }) === 'Space', 'Space')
  ok(keyboard.keyName({ key: '/' }) === '/', '/')
  ok(keyboard.keyName({ key: 'Escape' }) === 'Escape', 'Escape')
  ok(keyboard.keyName({ key: '3' }) === '3', 'digits')
  ok(keyboard.keyName({}) === '', 'no key')
  const el = (tagName, attrs = {}, extra = {}) => ({
    nodeType: 1,
    tagName,
    isContentEditable: false,
    getAttribute: (k) => attrs[k] ?? null,
    ...extra,
  })
  ok(keyboard.isTextTarget(el('INPUT')), 'an input with no type')
  ok(keyboard.isTextTarget(el('INPUT', { type: 'search' })), 'a search field')
  ok(keyboard.isTextTarget(el('INPUT', { type: 'TEXT' })), 'type is case-insensitive')
  ok(!keyboard.isTextTarget(el('INPUT', { type: 'checkbox' })), 'a checkbox is not a text field')
  ok(!keyboard.isTextTarget(el('INPUT', { type: 'radio' })), 'nor a radio')
  ok(keyboard.isTextTarget(el('TEXTAREA')), 'a textarea')
  ok(keyboard.isTextTarget(el('SELECT')), 'a select')
  ok(keyboard.isTextTarget(el('DIV', {}, { isContentEditable: true })), 'contenteditable')
  ok(keyboard.isTextTarget(el('DIV', { role: 'spinbutton' })), 'a spinbutton (typed numbers)')
  ok(!keyboard.isTextTarget(el('BUTTON')), 'a button')
  ok(!keyboard.isTextTarget(null), 'nothing')
})

await group('keyboard · layers', () => {
  // A fake document: the layer only needs addEventListener and querySelector.
  const handlers = []
  globalThis.document = {
    addEventListener: (t, fn) => t === 'keydown' && handlers.push(fn),
    removeEventListener: (t, fn) => {
      const i = handlers.indexOf(fn)
      if (i >= 0) handlers.splice(i, 1)
    },
    querySelector: () => null,
  }
  const uninstall = keyboard.installKeyboard()
  const uninstall2 = keyboard.installKeyboard()
  ok(handlers.length === 1, 'one listener however often it is installed')
  const press = (
    key,
    target = { nodeType: 1, tagName: 'BODY', isContentEditable: false, getAttribute: () => null, closest: () => null },
  ) => {
    const e = {
      key,
      target,
      defaultPrevented: false,
      prevented: false,
      preventDefault() {
        this.prevented = true
      },
    }
    handlers[0](e)
    return e
  }
  const log = []
  const off1 = keyboard.registerShortcuts({ n: () => log.push('shell n'), '/': () => false })
  const off2 = keyboard.registerShortcuts({ n: () => log.push('screen n') })
  ok(press('n').prevented && eq(log, ['screen n']), 'the newest layer wins')
  ok(!press('/').prevented, 'a handler returning false passes the key on (nothing below takes it)')
  off2()
  press('N')
  ok(eq(log, ['screen n', 'shell n']), 'after the screen leaves, the shell has N')
  const input = { nodeType: 1, tagName: 'INPUT', isContentEditable: false, getAttribute: () => 'text', closest: () => null }
  press('n', input)
  ok(log.length === 2, 'never in a text field')
  const inMenu = {
    nodeType: 1,
    tagName: 'BUTTON',
    isContentEditable: false,
    getAttribute: () => null,
    closest: (sel) => (sel.includes('menu') ? {} : null),
  }
  press('n', inMenu)
  ok(log.length === 2, 'never inside a menu (its typeahead)')
  const spaceLog = []
  const off3 = keyboard.registerShortcuts({ Space: () => spaceLog.push('start'), Escape: () => spaceLog.push('esc') })
  const onButton = {
    nodeType: 1,
    tagName: 'BUTTON',
    isContentEditable: false,
    getAttribute: () => null,
    closest: (sel) => (sel.startsWith('button') ? {} : null),
  }
  press(' ', onButton)
  ok(spaceLog.length === 0, 'Space leaves a focused button alone')
  press(' ')
  ok(eq(spaceLog, ['start']), 'Space on the page')
  device.setKeyboardShortcuts(false)
  press(' ')
  press('n')
  ok(eq(spaceLog, ['start']) && log.length === 2, 'character keys are off with the setting')
  press('Escape')
  ok(eq(spaceLog, ['start', 'esc']), 'Escape is not a character key and still works')
  device.setKeyboardShortcuts(true)
  press('n')
  ok(log.length === 3, 'back on')
  globalThis.document.querySelector = (sel) => (sel === '[aria-modal="true"]' ? {} : null)
  press('n')
  press('Escape')
  ok(log.length === 3 && spaceLog.length === 2, 'nothing while a modal sheet is open')
  globalThis.document.querySelector = () => null
  const mod = press('n')
  ok(mod.prevented, 'sanity: n still works')
  const withCtrl = {
    key: 'n',
    ctrlKey: true,
    target: null,
    defaultPrevented: false,
    preventDefault() {
      this.prevented = true
    },
  }
  handlers[0](withCtrl)
  ok(!withCtrl.prevented, 'never with Ctrl held')
  off1()
  off3()
  uninstall()
  ok(handlers.length === 1, 'still attached while another install holds it')
  uninstall2()
  uninstall2()
  ok(handlers.length === 0, 'detached once every install is released (and only once)')
  delete globalThis.document
})

await group('syncWords', () => {
  ok(syncWords({ online: true, pending: 0, syncing: false }) === '', 'synced says nothing')
  ok(syncWords({ online: false, pending: 0 }) === 'Offline', 'offline')
  ok(syncWords({ online: false, pending: 3 }) === 'Offline · 3 changes to sync', 'offline with a queue')
  ok(syncWords({ online: false, pending: 1 }) === 'Offline · 1 change to sync', 'one change')
  ok(syncWords({ online: true, syncing: true, pending: 0 }) === 'Syncing', 'syncing')
  ok(syncWords({ online: true, syncing: true, pending: 2 }) === 'Syncing 2 changes', 'syncing a queue')
  ok(syncWords({ online: true, pending: 4 }) === '4 changes to sync', 'queued')
  ok(syncWords() === '', 'no state')
  ok(syncWords({ online: true, unreachable: true }) === 'Can’t reach the server', 'the server unreachable')
  ok(syncWords({ online: true, unreachable: true, pending: 2 }) === 'Can’t reach the server · 2 changes to sync', 'unreachable with a queue')
  ok(syncWords({ online: false, unreachable: true }) === 'Offline', 'offline wins over unreachable')
  ok(connectionOf({ online: true }) === 'online' && connectionOf({ online: false }) === 'offline', 'connectionOf online / offline')
  ok(connectionOf({ online: true, unreachable: true }) === 'unreachable', 'connectionOf unreachable')
})

await group('syncShown · a page draws only what lasts at once', () => {
  ok(syncShown({ online: false }), 'offline at once')
  ok(syncShown({ online: false, pending: 2 }), 'offline with a queue at once')
  ok(syncShown({ online: true, unreachable: true }), 'the server unreachable at once')
  ok(!syncShown({ online: true, pending: 1, syncing: true }), 'a write just made: not yet (it lands in a moment)')
  ok(syncShown({ online: true, pending: 1, waited: true }), 'changes that have waited')
  ok(!syncShown(), 'nothing waiting')
})

await group('the sync words never push a page wider than the screen (item 13)', async () => {
  // A held line ("2 changes can’t be saved: their groups aren’t open to
  // you.") is a sentence: it wraps rather than run on (a phone's back row
  // laid the page out 587px wide on a 390px screen, the sidebar cut it to
  // "…their g"). In a back row the words ride with the back link
  // (Screen.jsx#BackWithSync), which shrinks with the row and lets them take
  // a line of their own under it, never in the row's end, which doesn't.
  const { readFileSync } = await import('node:fs')
  const read = (rel) => readFileSync(path.join(ROOT, rel), 'utf8')
  const rule = (css, sel) => {
    const at = css.indexOf(`${sel} {`)
    return at >= 0 ? css.slice(at, css.indexOf('}', at)) : ''
  }
  const syncCss = read('src/app/SyncStatus.module.css')
  ok(/white-space:\s*normal/.test(rule(syncCss, '.status[data-held] .words')), 'held words wrap (white-space: normal)')
  ok(/max-width:\s*100%/.test(rule(syncCss, '.status[data-held]')), 'a held pill is never wider than its row')
  ok(/border-radius:\s*var\(--r-chip\)/.test(rule(syncCss, '.phone[data-held]')), 'on a phone a held pill takes a shape that holds a second line')
  const screenCss = read('src/app/Screen.module.css')
  const lead = rule(screenCss, '.backLead')
  ok(/flex-wrap:\s*wrap/.test(lead) && /min-width:\s*0/.test(lead) && /flex:\s*1 1 auto/.test(lead), 'the back row’s lead shrinks with the row and wraps the words under the link')
  ok(/max-width:\s*100%/.test(rule(screenCss, '.backSync')), 'the words’ slot is never wider than the lead')
  const screen = read('src/app/Screen.jsx')
  const head = screen.slice(screen.indexOf('export function ScreenHeader('), screen.indexOf('export function ScreenBody('))
  ok(/back=\{lead \? <BackWithSync back=\{back\} \/> : back\}/.test(head), 'ScreenHeader hands a back object to BackWithSync, the words with it')
  ok(/withSync && !lead \?/.test(head), 'and puts them in the row’s end only when the back can’t carry them')
  for (const rel of ['src/screens/tracker/Tracker.jsx', 'src/screens/tracker/RemoteTracker.jsx', 'src/screens/challenge/Challenge.jsx']) {
    const src = read(rel)
    ok(/<BackWithSync back=\{\w+\} surface="solid" \/>/.test(src) && /phone && !carriesSync\(\w+\) && <SyncStatus/.test(src), `${rel}: a hero’s back row carries the words with the back link`)
  }
})

await group('a back row whose words wrap keeps its actions on the first line (wave 6 U5)', async () => {
  // The held words wrap under the back link (above); Edit and More then sat
  // centred between the two lines. They keep to the first line, a target
  // tall, so on one line nothing moves.
  const { readFileSync } = await import('node:fs')
  const read = (rel) => readFileSync(path.join(ROOT, rel), 'utf8')
  const rule = (css, sel) => {
    const at = css.indexOf(`${sel} {`)
    return at >= 0 ? css.slice(at, css.indexOf('}', at)) : ''
  }
  for (const rel of ['src/ui/PageHeader.module.css', 'src/ui/SolidHero.module.css']) {
    const css = read(rel)
    const own = rule(css, '.backRow > .actions')
    ok(/align-self:\s*flex-start/.test(own) && /min-height:\s*var\(--target\)/.test(own), `${rel}: the back row's actions sit on its first line, a target tall`)
    ok(/align-items:\s*center/.test(rule(css, '.backRow')) && /min-height:\s*var\(--target\)/.test(rule(css, '.backRow')), `${rel}: one line is as it was`)
    const actions = rule(css, '\n.actions')
    ok(/display:\s*flex/.test(actions) && /align-items:\s*center/.test(actions), `${rel}: the actions centre in that line`)
  }
})

await group('syncStore · waited', async () => {
  syncStore.setSync({ pending: 0, syncing: false })
  ok(syncStore.getSync().waited === false, 'nothing to sync: not waited')
  syncStore.setSync({ pending: 1 })
  ok(syncStore.getSync().waited === false, 'a change just queued: not waited yet')
  syncStore.setSync({ pending: 0 })
  ok(syncStore.getSync().waited === false, 'synced in a moment: never says so')
  syncStore.setSync({ pending: 1 })
  syncStore.setSync({ syncing: true })
  syncStore.setSync({ online: false })
  await new Promise((r) => setTimeout(r, syncStore.WAIT_MS + 50))
  ok(syncStore.getSync().waited === true, 'still waiting after the wait (a flush, offline between): waited')
  syncStore.setSync({ online: true, pending: 0, syncing: false })
  ok(syncStore.getSync().waited === false, 'synced: cleared')
})

await group('syncStore · the online flag follows the browser, signed in or out', async () => {
  // A fresh copy of the module loaded with a window, as in the app: its
  // listeners attach at load, with no account and no tracker store (a
  // public page signed out).
  const win = new EventTarget()
  globalThis.window = win
  try {
    const fresh = await import(`${pathToFileURL(path.join(ROOT, 'src/state/syncStore.js')).href}?online`)
    fresh.setSync({ online: true })
    win.dispatchEvent(new Event('offline'))
    ok(fresh.getSync().online === false, 'offline: the flag drops')
    win.dispatchEvent(new Event('online'))
    ok(fresh.getSync().online === true, 'back online: the flag rises again')
  } finally {
    delete globalThis.window
  }
})

await group('permalinks · isFlowPath (the new flows)', () => {
  for (const p of [
    '/trackers/new',
    '/trackers/new/',
    '/check-in/evening',
    '/check-in/evening/done',
    '/check-ins/new',
    '/profile/edit',
    '/friends/groups/new',
    '/friends/groups/new-group',
    `/profile/${ME}/${NS}.number/run1/edit`,
    `/profile/${ME}/${NS}.number/run1/edit/goal`,
  ]) {
    ok(isFlowPath(p), `${p} is a flow`)
  }
  for (const p of ['/', '/trackers', '/check-ins', '/friends', `/profile/${ME}/${NS}.number/run1`, '/settings'])
    ok(!isFlowPath(p), `${p} is not`)
  ok(isFlowPath('/', { firstRun: true }), 'first run is busy anywhere')
  ok(isFlowPath('/', { busy: true }), 'an overlay draft is busy anywhere')
  // The router draws the profile editor at /profile/edit in any case.
  ok(isFlowPath('/profile/Edit') && isFlowPath('/profile/EDIT/'), 'your profile’s editor in any case')
  ok(isFlowPath('/profile/%45dit') && isFlowPath('/profile/%65dit'), 'and escaped, as the router decodes it')
  ok(!isFlowPath('/profile/edit/followers'), 'an actor named edit is a profile, not the editor')
  // A malformed escape (A3): no record, and nothing throws before the app draws.
  let threw = null
  try {
    ok(!isFlowPath('/profile/%E0%A4%A'), '/profile/%E0%A4%A is not a flow')
    ok(parseRecordRoute('/profile/%E0%A4%A') === null, 'a malformed actor parses as no record')
    ok(parseRecordRoute(`/profile/%E0%A4%A/${NS}.number/r1/edit`) === null && !isFlowPath(`/profile/%E0%A4%A/${NS}.number/r1/edit`), 'nor its settings')
    ok(parseRecordRoute(`/space/%E0%A4%A/${NS}.personal/self/${ME}/${NS}.number/r2`) === null, 'a malformed space segment parses as no record')
    ok(parseRecordRoute(`/space/${ME}/${NS}.personal/self/${ME}/${NS}.number/r2/%E0%A4%A`) === null, 'a malformed suffix too')
    ok(nav.tabForPath('/profile/%E0%A4%A', ME) === 'friends' && nav.recordTarget('/profile/%E0%A4%A/x/y').screen === 'NotFound', 'tabForPath reads it as someone’s profile, recordTarget as no record')
    ok(parseRecordRoute('/profile/Edit') === null && nav.tabForPath('/profile/Edit', ME) === 'you', '/profile/Edit is your editor, not someone called Edit')
  } catch (e) {
    threw = e
  }
  ok(!threw, `nothing throws on a malformed escape${threw ? ` (${threw.message})` : ''}`)
})

await group('auth · signInErrorWords and returnPathFor', () => {
  const W = authWords.SIGN_IN_WORDS
  ok(authWords.signInErrorWords('access_denied') === W.cancelled, 'access_denied is cancelled')
  ok(authWords.signInErrorWords('The user rejected the request') === W.cancelled, 'a host description of a refusal')
  ok(authWords.signInErrorWords('This sign-in link has expired or was already used. Please sign in again.') === W.expired, 'the backend expired sentence')
  ok(authWords.signInErrorWords('temporarily_unavailable') === W.unavailable, 'temporarily_unavailable')
  ok(authWords.signInErrorWords('VITE_BACKEND_URL is not set.') === W.notSetUp, 'not set up')
  ok(authWords.signInErrorWords('server_error') === W.generic, 'anything else is generic')
  ok(authWords.signInErrorWords('invalid_request') === W.generic, 'no code is shown as it is')
  ok(authWords.signInErrorWords(null) === '' && authWords.signInErrorWords('  ') === '', 'none')
  ok(authWords.returnPathFor('/challenge/did:plc:j/c1') === '/challenge/did:plc:j/c1', 'a deep link is kept')
  ok(authWords.returnPathFor('/sign-in') === '/' && authWords.returnPathFor('/create-account/') === '/', 'the sign-in pages go Home')
  ok(authWords.returnPathFor('//evil.example') === '/' && authWords.returnPathFor('https://x') === '/' && authWords.returnPathFor(undefined) === '/', 'only same-origin paths')
  // A public page's bar (app/PublicBar) hands its address to /sign-in and
  // /create-account as location state `from`; SignIn at /sign-in reads it
  // through returnPathFor again, so it must come out the same.
  const shared = `${nav.profilePath('did:plc:mira')}?ref=alexrivera.bsky.social&tab=x`
  const from = authWords.returnPathFor(shared)
  ok(from === `${nav.profilePath('did:plc:mira')}?tab=x`, `a public page keeps its address and query, without ref (${from})`)
  ok(authWords.returnPathFor(from) === from, 'read again at /sign-in, the same address')
  ok(authWords.returnPathFor(`/challenge/did:plc:jonas/c1?ref=jonas&session=t&did=d&error=e`) === '/challenge/did:plc:jonas/c1', 'the trip’s own params go')
  ok(authWords.returnPathFor('/profile/x?signin=abc&tab=1') === '/profile/x?tab=1', 'the sign-in nonce goes too')
  ok(eq([...oauth.CALLBACK_PARAMS].sort(), ['did', 'error', 'session', 'signin']), 'the OAuth client strips the same four')
  ok(authWords.APP_NAME === '[App name]', 'the placeholder name (Brand.jsx draws the same)')
})

// A tiny stand-in for a page's <main>: elements with a tag, attributes and
// words; `hidden` ones are inside something hidden, `rects: 0` not drawn.
function fakeMain(specs) {
  const els = specs.map(({ tag, href = null, label = null, text = '', hidden = false, rects = 1 }) => ({
    tagName: tag.toUpperCase(),
    textContent: text,
    getAttribute: (n) => (n === 'href' ? href : n === 'aria-label' ? label : null),
    closest: () => (hidden ? {} : null),
    getClientRects: () => ({ length: rects }),
  }))
  return {
    els,
    contains: (el) => els.includes(el),
    querySelectorAll: (tag) => els.filter((e) => e.tagName === tag.toUpperCase()),
  }
}

await group('useRouteFocus · describeControl and findControl', () => {
  const { describeControl: describe, findControl: find } = routeFocus
  const before = fakeMain([
    { tag: 'a', href: '/check-ins', text: 'Check-ins 3' },
    { tag: 'a', href: '/settings/blocked', text: 'Blocked accounts 2' },
    { tag: 'button', text: 'Sign out' },
    { tag: 'button', text: 'Remove' },
    { tag: 'button', text: 'Remove' },
  ])
  const blocked = describe(before.els[1], before)
  ok(eq(blocked, { tag: 'a', href: '/settings/blocked', words: 'Blocked accounts 2', byHref: 0, byWords: 0 }), 'a row link: tag, href, words')
  const after = fakeMain([
    { tag: 'a', href: '/check-ins', text: 'Check-ins 3' },
    { tag: 'a', href: '/settings/blocked', text: 'Blocked accounts 2' },
    { tag: 'button', text: 'Sign out' },
  ])
  ok(find(blocked, after) === after.els[1], 'found again on the remounted page')
  const recount = fakeMain([{ tag: 'a', href: '/settings/blocked', text: 'Blocked accounts 1' }])
  ok(find(blocked, recount) === recount.els[0], 'a link whose count changed is found by its href')
  const second = describe(before.els[4], before)
  ok(second.byWords === 1, 'the second of two buttons with the same words')
  const twice = fakeMain([{ tag: 'button', text: 'Remove' }, { tag: 'button', text: 'Remove' }])
  ok(find(second, twice) === twice.els[1], 'the same one of the two again')
  const one = fakeMain([{ tag: 'button', text: 'Remove' }])
  ok(find(second, one) === one.els[0], 'one fewer: the last of them')
  ok(find(describe(before.els[2], before), fakeMain([{ tag: 'button', text: 'Sign in' }])) === null, 'a button whose words changed is gone (no href to go by)')
  const hidden = fakeMain([
    { tag: 'a', href: '/check-ins', text: 'Check-ins 3', rects: 0 },
    { tag: 'a', href: '/check-ins', text: 'Check-ins 3', hidden: true },
    { tag: 'a', href: '/check-ins', text: 'Check-ins 3' },
  ])
  ok(find(describe(before.els[0], before), hidden) === hidden.els[2], 'only a control that is drawn')
  ok(describe(before.els[0], fakeMain([])) === null && describe(null, before) === null, 'nothing outside the page')
  const labelled = fakeMain([{ tag: 'button', label: 'Close', text: '×' }])
  ok(describe(labelled.els[0], labelled).words === 'Close', 'an aria-label names it')
  ok(find(null, after) === null, 'no description, nothing found')
})

await group('celebrationStore · retractCelebration', () => {
  const { celebrate, retractCelebration, getCelebration, holdCelebrations, clearCelebration } = celebrations
  const a = celebrate({ title: 'Goal reached · Stretch', kind: 'goal' })
  ok(typeof a === 'number', 'celebrate returns its id')
  retractCelebration(a)
  ok(getCelebration().pending === null, 'not said yet: dropped before it is said')
  const b = celebrate({ title: 'Goal reached · Water', kind: 'goal' })
  clearCelebration()
  retractCelebration(b)
  ok(getCelebration().retracted === b, 'already said: Celebration is told to take its toast down')
  const release = holdCelebrations()
  const c = celebrate({ title: 'Project complete', kind: 'project' })
  retractCelebration(c)
  release()
  ok(getCelebration().pending === null && !getCelebration().held, 'held and taken back: never said')
})

await group('mobileAutofocus · autoFocusedField (what a touch device blurs)', async () => {
  const { autoFocusedField, opensKeyboard } = await load('src/utils/mobileAutofocus.js')
  // Fake elements: a tag, attributes and a parent; closest() knows "[attr]" only.
  const el = (tag, attrs = {}, parent = null) => {
    const e = { nodeType: 1, tagName: tag.toUpperCase(), parentElement: parent }
    e.getAttribute = (k) => (k in attrs ? attrs[k] : null)
    e.hasAttribute = (k) => k in attrs
    e.contains = (o) => {
      for (let n = o; n; n = n.parentElement) if (n === e) return true
      return false
    }
    e.closest = (sel) => {
      const m = /^\[([\w-]+)\]$/.exec(sel)
      if (!m) throw new Error(`the fake closest() reads "[attr]" only, not ${sel}`)
      for (let n = e; n; n = n.parentElement) if (n.hasAttribute(m[1])) return n
      return null
    }
    return e
  }
  const blurred = (node, active = node) => autoFocusedField(node, active) === active

  // AmountInput's field opens on a tap, Enter or a digit (home-checkin-1).
  const dial = el('div')
  const amount = el('input', { type: 'text', inputmode: 'decimal', 'data-tap-focus': '' }, dial)
  ok(!blurred(amount), 'the amount field a tap opened keeps focus')
  ok(!blurred(dial, amount), '…also when its wrapper is the node added')
  const sheet = el('div', { 'data-tap-focus': '' })
  ok(!blurred(el('textarea', {}, sheet)), 'a field inside a data-tap-focus wrapper (the note sheet) keeps focus')

  // Add a time focuses the new time: a picker, not the keyboard (home-checkin-2).
  for (const type of ['time', 'date', 'datetime-local', 'month', 'week']) ok(!blurred(el('input', { type })), `type="${type}" opens a picker and keeps focus`)
  for (const type of ['radio', 'checkbox', 'button', 'range']) ok(!blurred(el('input', { type })), `type="${type}" opens no keyboard and keeps focus`)
  ok(!blurred(el('button')) && !blurred(el('div')), 'a button or a plain element is left alone')

  // A field that mounts focused with no tap behind it is blurred.
  ok(blurred(el('input')), 'an input with no type (text) mounted focused is blurred')
  ok(blurred(el('input', { type: 'TEXT' })) && blurred(el('input', { type: 'search' })), 'text and search fields are blurred, the type read in any case')
  ok(blurred(el('textarea', {}, el('section'))), 'a textarea mounted focused is blurred')
  ok(blurred(el('div', { contenteditable: '' })) && !blurred(el('div', { contenteditable: 'false' })), 'contenteditable="" is a keyboard field, "false" is not')
  const wrap = el('div')
  ok(blurred(wrap, el('input', {}, wrap)), 'a focused field inside the node added is blurred')
  ok(autoFocusedField(el('div'), el('input')) === null, 'focus outside the node added: nothing is blurred')
  ok(autoFocusedField(el('div'), null) === null && autoFocusedField({ nodeType: 3 }, el('input')) === null, 'no active element, or a text node added: nothing')
  ok(opensKeyboard(el('input', { type: 'email' })) && !opensKeyboard(el('select')), 'opensKeyboard: an email field yes, a select no')
})

await group('toastStore · a toast waits while held, and an action buys time', async () => {
  const toasts = await load('src/state/toastStore.js')
  const { pushToast, holdToast, dismissToast, toastShowing, ACTION_TTL } = toasts
  const sleep = (ms) => new Promise((r) => setTimeout(r, ms))
  const a = pushToast('Saved', 'info', 40)
  holdToast(a, true)
  await sleep(90)
  ok(toastShowing(a), 'held (focus or the pointer inside), it outlives its ttl')
  holdToast(a, false)
  await sleep(90)
  ok(!toastShowing(a), 'let go, it runs on with what it had left and goes')
  const b = pushToast('Unblocked @sam.', 'info', 40, { label: 'Undo', onAction() {} })
  await sleep(90)
  ok(ACTION_TTL >= 8000 && toastShowing(b), `a toast with an action lives at least ${ACTION_TTL}ms`)
  dismissToast(b)
  ok(!toastShowing(b), 'dismissed, it goes at once')
  holdToast(b, true)
  holdToast(b, false)
  ok(!toastShowing(b), 'holding a toast that has gone does nothing')
  const c = pushToast('Signed out', 'info', 0)
  holdToast(c, true)
  holdToast(c, false)
  await sleep(20)
  ok(toastShowing(c), 'ttl 0 (a toast that stands for a state) has no timer to run')
  dismissToast(c)
})

await group('useDocumentTitle · the tab from the screen’s h1', async () => {
  const { headingWords, titleFor } = await load('src/hooks/useDocumentTitle.js')
  const { APP_NAME } = await load('src/constants/app.js')
  const text = (data) => ({ nodeType: 3, data })
  const el = (attrs, ...childNodes) => ({ nodeType: 1, childNodes, getAttribute: (k) => (k in attrs ? attrs[k] : null) })
  const h1 = el({}, text('History'), el({ class: 'sr' }, text(', Run')))
  ok(headingWords(h1) === 'History, Run', `hidden text is read (${headingWords(h1)})`)
  ok(headingWords(el({}, el({ 'aria-hidden': 'true' }, text('🏃')), text(' Run  \n today'))) === 'Run today', 'aria-hidden parts are left out, spaces collapsed')
  ok(headingWords(el({ 'aria-label': 'Evening check-in' }, text('That’s today.'))) === 'Evening check-in', 'an aria-label names it')
  ok(headingWords(null) === '' && titleFor('') === APP_NAME, 'no h1: the app’s name alone')
  ok(titleFor('Settings') === `Settings · ${APP_NAME}`, '"<h1> · <app>"')
})

// The store reads import.meta.env, so it is bundled (esbuild, as
// check-social-models does) with its outbox in memory and its toasts
// recorded. The fake agent answers every read empty; its writes go through
// `write`, which the cases swap to take or refuse them.
const OUTBOX_STUB = `
const ops = (globalThis.__checkOps = new Map())
export const opKey = (did, collection, rkey, space = null) => (space ? did + '::' + space + '::' + collection + '::' + rkey : did + '::' + collection + '::' + rkey)
export async function addOp(op) { ops.set(op.key, op) }
export async function addOps(list) { for (const op of list) ops.set(op.key, op) }
export async function deleteOp(key) { ops.delete(key) }
export async function deleteOpIf(key, op) { if (ops.get(key)?.id === op.id) ops.delete(key) }
export async function getOps(did) { return [...ops.values()].filter((o) => o.did === did).sort((a, b) => a.ts - b.ts) }
export async function getOp(key) { return ops.get(key) }
export async function countOps(did) { return (await getOps(did)).length }
`
const TOAST_STUB = `
const T = (globalThis.__checkToasts = [])
let n = 0
export function pushToast(message, type = 'info') { const id = ++n; T.push({ id, message, type }); return id }
export function dismissToast(id) { const i = T.findIndex((t) => t.id === id); if (i >= 0) T.splice(i, 1) }
export function toastShowing(id) { return T.some((t) => t.id === id) }
export const useToasts = () => T
`
let esbuild = null
try {
  esbuild = await import('esbuild')
} catch {
  esbuild = null
}
async function bundleStore() {
  const custom = { 'src/state/outbox.js': OUTBOX_STUB, 'src/state/toastStore.js': TOAST_STUB }
  const customAbs = Object.fromEntries(Object.entries(custom).map(([k, v]) => [path.join(ROOT, k), v]))
  const out = await esbuild.build({
    stdin: { contents: "export * from './trackerStore.js'", loader: 'js', resolveDir: path.join(ROOT, 'src/state'), sourcefile: 'check-store.js' },
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
    logLevel: 'silent',
    define: { 'import.meta.env': '{}', 'process.env.NODE_ENV': '"production"' },
    plugins: [
      {
        name: 'store-stubs',
        setup(build) {
          build.onResolve({ filter: /^\./ }, async (args) => {
            if (args.pluginData?.skip) return undefined
            const r = await build.resolve(args.path, { resolveDir: args.resolveDir, kind: args.kind, importer: args.importer, pluginData: { skip: true } })
            return customAbs[r.path] != null ? { path: r.path, namespace: 'custom' } : r
          })
          build.onLoad({ filter: /.*/, namespace: 'custom' }, (a) => ({ contents: customAbs[a.path], loader: 'js' }))
        },
      },
    ],
  })
  return import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
}
let bundled = null
if (esbuild) {
  try {
    bundled = await bundleStore()
  } catch (e) {
    failures.push(`trackerStore · bundle · threw ${e?.stack || e}`)
  }
}

if (!esbuild) console.log('trackerStore · signed out, refused writes  (skipped: esbuild is not installed)')
else if (bundled) {
  // Signed out (a public page): initTrackers never ran, so no account is
  // bound. Every mutation a page can reach refuses before any optimistic
  // change, with what its callers take for a refusal; nothing reaches the
  // outbox, nothing is toasted, nothing reads back.
  await group('trackerStore · signed out, every mutation refuses (P6.19)', async () => {
    const store = bundled
    const ops = globalThis.__checkOps
    const toasts = globalThis.__checkToasts
    store.resetTrackers()
    toasts.length = 0
    const MIRA = 'did:plc:mira'
    const T = (substrate, rkey, value = {}) => ({ substrate, uri: `at://${MIRA}/${NS}.${substrate}/${rkey}`, rkey, cid: null, value: { name: rkey, ...value } })
    const run = T('number', 'run', { inputMethod: 'value' })
    const glasses = T('number', 'glasses', { inputMethod: 'counter' })
    const stretch = T('number', 'stretch', { inputMethod: 'toggle' })
    const garden = T('list', 'garden', { inputMethod: 'note' })
    const lift = T('dataset', 'lift', { inputMethod: 'form', fields: [{ key: 'reps', label: 'Reps', type: 'number' }] })
    const reading = T('time', 'reading', { inputMethod: 'clock' })
    const darts = T('game', 'darts')
    const reno = T('project', 'reno', { milestones: [{ id: 'm1', title: 'Paint', done: false, order: 0 }] })
    const challenge = { uri: CH, rkey: 'c1', cid: null, value: { name: '100 km', substrate: 'number', goal: { type: 'reach', target: 100 } } }
    const entry = { rkey: 'e1', value: { tracker: run.uri, trackerKind: 'number', date: '2026-10-20', value: 5 } }
    const folder = { uri: `at://${MIRA}/${NS}.folder/f1`, rkey: 'f1', cid: null, value: { name: 'Body', members: [run.uri] } }
    const dashboard = { uri: `at://${MIRA}/${NS}.dashboard/d1`, rkey: 'd1', cid: null, value: { title: 'Running', widgets: [`at://${MIRA}/${NS}.dashboard.widget/w1`] } }
    const widget = { uri: `at://${MIRA}/${NS}.dashboard.widget/w1`, rkey: 'w1', cid: null, value: { dashboard: dashboard.uri, tracker: run.uri, type: 'bar' } }
    const from = '2026-10-20T08:00:00.000Z'
    const to = '2026-10-20T08:30:00.000Z'
    const OK_NO = { ok: false }
    const calls = [
      // The social controls a public page shows signed in.
      ['followUser', () => store.followUser(MIRA), undefined],
      ['unfollowUser', () => store.unfollowUser(MIRA), undefined],
      ['likeSubject', () => store.likeSubject({ subjectUri: ENTRY, subjectDid: MIRA, subjectCollection: `${NS}.entry` }), OK_NO],
      ['unlikeSubject', () => store.unlikeSubject(ENTRY), undefined],
      ['blockUser', () => store.blockUser(MIRA), undefined],
      ['unblockUser', () => store.unblockUser(MIRA), undefined],
      ['postComment (a reply)', () => store.postComment({ subjectUri: ENTRY, subjectDid: MIRA, subjectCollection: `${NS}.entry`, text: 'Nice run' }), null],
      ['postComment (a challenge note)', () => store.postComment({ subjectUri: CH, subjectDid: 'did:plc:jonas', subjectCollection: `${NS}.challenge`, text: 'Day one' }), null],
      ['joinChallenge', () => store.joinChallenge({ challengeUri: CH, trackerUri: run.uri, substrate: 'number', joinedVia: 'bind' }), null],
      ['joinChallengeByClone', () => store.joinChallengeByClone(challenge, 'Alex'), null],
      ['leaveChallenge', () => store.leaveChallenge(CH), undefined],
      ['copyTracker (Track this too)', () => store.copyTracker('number', run.value, { uri: run.uri, did: MIRA }, { visibility: 'public' }), null],
      ['createTracker', () => store.createTracker('number', { name: 'Run', inputMethod: 'value' }), null],
      ['updateTracker', () => store.updateTracker(run, { name: 'Run far' }), undefined],
      ['setGoal', () => store.setGoal(run, { type: 'reach', target: 20 }), undefined],
      ['toggleArchive', () => store.toggleArchive(run), undefined],
      ['deleteTracker', () => store.deleteTracker(run), undefined],
      ['createChallenge', () => store.createChallenge({ name: 'Autumn', substrate: 'number' }), null],
      ['updateChallenge', () => store.updateChallenge(challenge, { name: 'Winter' }), undefined],
      ['deleteChallenge', () => store.deleteChallenge(challenge), undefined],
      ['createFolder', () => store.createFolder({ name: 'Body' }), null],
      ['updateFolder', () => store.updateFolder(folder, { name: 'Legs' }), undefined],
      ['deleteFolder', () => store.deleteFolder(folder), undefined],
      ['createDashboard', () => store.createDashboard({ title: 'Running' }), null],
      ['updateDashboard', () => store.updateDashboard(dashboard, { title: 'Runs' }), undefined],
      ['deleteDashboard', () => store.deleteDashboard(dashboard), undefined],
      ['createWidget', () => store.createWidget(dashboard.uri, { tracker: run.uri, type: 'bar' }), null],
      ['updateWidget', () => store.updateWidget(widget, { type: 'line' }), null],
      ['deleteWidget', () => store.deleteWidget(widget), undefined],
      ['seedOnboarding', () => store.seedOnboarding([{ id: 'water', substrate: 'number', fields: { name: 'Water' } }]), []],
      // Every way to log.
      ['logNumber', () => store.logNumber(run, 5), OK_NO],
      ['applyPreset', () => store.applyPreset(run, { value: 5 }), OK_NO],
      ['editDay', () => store.editDay(run, '2026-10-20', 7), OK_NO],
      ['clearDay', () => store.clearDay(run, '2026-10-20'), undefined],
      ['tapToggle', () => store.tapToggle(stretch, []), OK_NO],
      ['untapToggle', () => store.untapToggle(stretch, []), undefined],
      ['stepCounter', () => store.stepCounter(glasses, 1), OK_NO],
      ['addListEntry', () => store.addListEntry(garden, { text: 'Planted garlic' }), OK_NO],
      ['editListEntry', () => store.editListEntry(garden, entry, { text: 'Planted onions' }), OK_NO],
      ['deleteListEntry', () => store.deleteListEntry(garden, entry), undefined],
      ['addRow', () => store.addRow(lift, { fields: [{ key: 'reps', value: 5 }] }), OK_NO],
      ['editRow', () => store.editRow(lift, entry, { fields: [{ key: 'reps', value: 6 }] }), OK_NO],
      ['deleteRow', () => store.deleteRow(lift, entry), undefined],
      ['addTimeEntry', () => store.addTimeEntry(reading, { startedAt: from, endedAt: to }), OK_NO],
      ['editTimeEntry', () => store.editTimeEntry(reading, entry, { endedAt: to }), OK_NO],
      ['deleteTimeEntry', () => store.deleteTimeEntry(reading, entry), undefined],
      ['startClock', () => store.startClock(reading), null],
      ['restoreClock', () => store.restoreClock({ trackerUri: reading.uri, startedAt: from }), OK_NO],
      ['stopClock', () => store.stopClock(), null],
      ['cancelClock', () => store.cancelClock(), undefined],
      ['startGameSession', () => store.startGameSession(darts), OK_NO],
      ['logGameSession', () => store.logGameSession(darts, { rounds: [{ score: 60 }] }), OK_NO],
      ['deleteGameSession', () => store.deleteGameSession(darts, entry), undefined],
      ['restoreEntry', () => store.restoreEntry(run, entry), undefined],
      ['setEntryVisibility', () => store.setEntryVisibility(run, entry, 'public'), OK_NO],
      ['toggleMilestone', () => store.toggleMilestone(reno, 'm1'), OK_NO],
      ['addMilestone', () => store.addMilestone(reno, 'Tile'), OK_NO],
      // The singletons and the check-ins were already refused with no account.
      ['savePreferences', () => store.savePreferences({ theme: 'dark' }), undefined],
      ['saveProfile', () => store.saveProfile({ displayName: 'Alex' }), OK_NO],
      ['recordReferral', () => store.recordReferral(MIRA), { ok: false, reason: 'signedOut' }],
      ['createCheckin', () => store.createCheckin({ name: 'Evening' }), null],
      ['startOccurrence', () => store.startOccurrence('evening'), null],
    ]
    for (const [name, call, want] of calls) {
      // Each against the state just before it, so a failure names its own call.
      const before = store.getTrackerState()
      const got = await call()
      ok(eq(got, want), `${name} refuses with ${JSON.stringify(want)} (got ${JSON.stringify(got)})`)
      ok(store.getTrackerState() === before, `${name} changed nothing in the store`)
    }
    ok(ops.size === 0, `nothing reached the outbox (${ops.size})`)
    ok(toasts.length === 0, `nothing was toasted (${JSON.stringify(toasts.map((t) => t.message))})`)
    ok(!store.isFollowing(MIRA) && !store.isLiked(ENTRY) && !store.isBlocked(MIRA), 'no follow, like or block reads back')
    ok(store.getTrackerState().status === 'idle' && store.getTrackerState().trackers.length === 0, 'the store never started')
  })

  await group('trackerStore · refused writes', async () => {
    const store = bundled
    const toasts = globalThis.__checkToasts
    const nav0 = Object.getOwnPropertyDescriptor(globalThis, 'navigator')
    Object.defineProperty(globalThis, 'navigator', { value: { onLine: true }, configurable: true, writable: true })
    const settle = () => new Promise((r) => setTimeout(r, 30))
    let write = async () => ({ data: {} })
    const refuse = (status) => async () => {
      throw Object.assign(new Error('refused'), { status })
    }
    const empty = async () => ({ data: { records: [], collections: [] } })
    const none = async () => {
      throw Object.assign(new Error('RecordNotFound'), { status: 400, error: 'RecordNotFound' })
    }
    const repo = { listRecords: empty, describeRepo: empty, getRecord: none, putRecord: (a) => write('put', a), deleteRecord: (a) => write('delete', a), createRecord: (a) => write('put', a) }
    const agent = { com: { atproto: { repo, space: { putRecord: (a) => write('put', a), deleteRecord: (a) => write('delete', a) } } } }
    const DROP1 = 'A change couldn’t be saved and was reverted.'
    try {
      store.initTrackers(agent, ME, 'me.test')
      await settle()
      await store.flush()
      toasts.length = 0

      // A new tracker the server refuses: noted, and said once.
      write = refuse(400)
      const run = await store.createTracker('number', { name: 'Run', inputMethod: 'value' })
      await store.flush()
      await settle()
      ok(store.getTrackerState().refused.includes(run.uri), 'state.refused holds the refused tracker')
      ok(store.wasRefused(run.uri) && !store.wasRefused(RUN) && !store.wasRefused(null), 'wasRefused: that tracker only')
      ok(eq(toasts.map((t) => t.message), [DROP1]), `one dropped-write toast (${JSON.stringify(toasts.map((t) => t.message))})`)
      ok(!store.getTrackerState().trackers.some((t) => t.uri === run.uri), 'the reload took it away')

      // Its page claims it: the toast already up goes.
      ok(store.claimRefused(run.uri) === true, 'claimRefused: true for a refused tracker')
      ok(toasts.length === 0, 'the toast that counted only it goes')
      ok(store.claimRefused(RUN) === false, 'claimRefused: false for one that was never refused')

      // Two dropped in one pass, one of them a tracker: the claim leaves one.
      toasts.length = 0
      const walk = await store.createTracker('number', { name: 'Walk', inputMethod: 'value' })
      await store.createFolder({ name: 'Mornings' })
      await store.flush()
      await settle()
      ok(eq(toasts.map((t) => t.message), ['2 changes couldn’t be saved and were reverted.']), `two drops, one toast (${JSON.stringify(toasts.map((t) => t.message))})`)
      ok(!store.getTrackerState().refused.some((u) => u.includes('.folder/')), 'a refused folder is not a refused tracker')
      store.claimRefused(walk.uri)
      ok(eq(toasts.map((t) => t.message), [DROP1]), `claimed: the toast counts the other one (${JSON.stringify(toasts.map((t) => t.message))})`)

      // Claimed while the pass still runs (the screen saw state.refused first): left out.
      toasts.length = 0
      let first = null
      write = async (kind, a) => {
        if (a.collection.endsWith('.number')) throw Object.assign(new Error('refused'), { status: 400 })
        store.claimRefused(first.uri)
        throw Object.assign(new Error('refused'), { status: 400 })
      }
      first = await store.createTracker('number', { name: 'Swim', inputMethod: 'value' })
      await store.createFolder({ name: 'Evenings' })
      await store.flush()
      await settle()
      ok(eq(toasts.map((t) => t.message), [DROP1]), `claimed mid-pass: only the other change is said (${JSON.stringify(toasts.map((t) => t.message))})`)

      // A later put to the same record that lands takes it off.
      write = async () => ({ data: {} })
      await store.updateTracker(first, { name: 'Swim again' })
      await store.flush()
      await settle()
      ok(!store.wasRefused(first.uri), 'a put that lands clears the refusal')
      ok(store.wasRefused(run.uri), 'the others stand')

      // A transient failure is no refusal.
      toasts.length = 0
      write = refuse(503)
      const row = await store.createTracker('number', { name: 'Row', inputMethod: 'value' })
      await store.flush()
      await settle()
      ok(!store.wasRefused(row.uri) && toasts.length === 0, 'a 5xx stays queued, not refused')
      write = async () => ({ data: {} })
      await store.flush()

      // A put still in flight when its tracker is deleted, refused after: nothing stands.
      let release = null
      write = (kind) =>
        kind === 'put' && !release
          ? new Promise((_, reject) => {
              release = () => reject(Object.assign(new Error('refused'), { status: 400 }))
            })
          : Promise.resolve({ data: {} })
      const gone = await store.createTracker('number', { name: 'Gone', inputMethod: 'value' })
      const pass = store.flush()
      await settle()
      ok(typeof release === 'function', 'the put is in flight')
      await store.deleteTracker(gone)
      release?.()
      await pass
      await settle()
      ok(!store.wasRefused(gone.uri), 'a put in flight when its tracker is deleted, refused after, stands for nothing')
      write = async () => ({ data: {} })
      await store.flush()

      // Sign-out forgets them.
      store.resetTrackers()
      ok(eq(store.getTrackerState().refused, []) && !store.wasRefused(run.uri), 'sign-out clears them')
    } finally {
      store.resetTrackers()
      if (nav0) Object.defineProperty(globalThis, 'navigator', nav0)
      else delete globalThis.navigator
    }
  })
}

await group('auth · the sign-in nonce, pure (A4)', () => {
  const R = oauth.readCallbackQuery
  ok(eq(R('?x=1&signin=n1&session=T&did=D'), { found: true, session: 'T', did: 'D', signin: 'n1', error: '', search: '?x=1' }), 'the callback’s params, and the query without them')
  ok(eq(R('?signin=n1?error=access_denied'), { found: true, session: '', did: '', signin: 'n1', error: 'access_denied', search: '' }), 'the backend’s error redirect on a query (?signin=…?error=…)')
  ok(eq(R('?tab=1&signin=n1?error=x'), { found: true, session: '', did: '', signin: 'n1', error: 'x', search: '?tab=1' }), 'the page’s own query kept')
  ok(R('').found === false && R('?group=at%3A%2F%2Fx').found === false && R('?session=').found === true, 'found: any of them there, even empty')
  const W = oauth.SIGN_IN_WINDOW_MS
  const t0 = 1_800_000_000_000
  let p = oauth.addPendingSignIn(null, 'n1', t0)
  p = oauth.addPendingSignIn(p, 'n2', t0 + 1000)
  ok(eq(p.map((x) => x.nonce), ['n1', 'n2']), 'two sign-ins started (two tabs)')
  const c1 = oauth.claimPendingSignIn(p, 'n1', t0 + 60_000)
  ok(c1.ok && eq(c1.pending.map((x) => x.nonce), ['n2']), 'one comes back: good once, the other kept')
  ok(!oauth.claimPendingSignIn(c1.pending, 'n1', t0 + 61_000).ok, 'the same nonce again is refused')
  ok(!oauth.claimPendingSignIn(p, 'n1', t0 + W).ok, `refused once ${W / 60000} minutes have passed`)
  ok(!oauth.claimPendingSignIn(p, 'nope', t0).ok && !oauth.claimPendingSignIn(p, '', t0).ok && !oauth.claimPendingSignIn(p, null, t0).ok, 'an unknown or empty nonce is refused')
  ok(!oauth.claimPendingSignIn([{ nonce: 'n9' }, 'junk', null, { nonce: 'n8', at: 'x' }], 'n9', t0).ok, 'a malformed list names nothing')
  ok(!oauth.claimPendingSignIn([{ nonce: 'n7', at: t0 + 10 * 60_000 }], 'n7', t0).ok, 'nor one dated in the future')
  let many = []
  for (let i = 0; i < 9; i++) many = oauth.addPendingSignIn(many, `m${i}`, t0 + i)
  ok(many.length === 5 && many[4].nonce === 'm8', 'the newest five are kept')
})

// The client itself, bundled with its backend URL set, against a fake
// window, storage and backend: the sign-in fixation of A4.
async function bundleOAuthClient() {
  const out = await esbuild.build({
    entryPoints: [path.join(ROOT, 'oauth-client-backend.js')],
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
    logLevel: 'silent',
    define: { 'import.meta.env': '{"VITE_BACKEND_URL":"https://bff.test"}' },
  })
  return import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
}
if (esbuild) {
  await group('auth · initialize() takes a token only back from its own sign-in (A4)', async () => {
    const { BackendOAuthClient } = await bundleOAuthClient()
    const fakeStorage = () => {
      const m = new Map()
      return { getItem: (k) => (m.has(k) ? m.get(k) : null), setItem: (k, v) => m.set(k, String(v)), removeItem: (k) => m.delete(k), keys: () => [...m.keys()], _m: m }
    }
    const saved = {}
    for (const k of ['window', 'localStorage', 'sessionStorage', 'fetch']) saved[k] = Object.getOwnPropertyDescriptor(globalThis, k)
    const put = (k, v) => Object.defineProperty(globalThis, k, { value: v, configurable: true, writable: true })
    const local = fakeStorage()
    const replaced = []
    const asked = []
    // location.href is where the page is, or (signIn assigns it) where it goes.
    let href = ''
    const win = {
      location: {
        origin: 'https://app.test',
        get href() {
          return href
        },
        set href(v) {
          href = v
        },
        get pathname() {
          return new URL(href).pathname
        },
      },
      history: { replaceState: (_s, _t, url) => replaced.push(url) },
    }
    const at = (to) => {
      href = to
      replaced.length = 0
      asked.length = 0
    }
    put('window', win)
    put('localStorage', local)
    put('sessionStorage', fakeStorage())
    put('fetch', async (url, init) => {
      const bearer = String(init?.headers?.Authorization || '').replace(/^Bearer /, '')
      asked.push({ url: String(url), bearer })
      const known = { MINE: 'did:plc:me', T1: 'did:plc:alice', EVIL: 'did:plc:evil' }
      const did = known[bearer]
      return { ok: !!did, status: did ? 200 : 401, json: async () => (did ? { authenticated: true, user: { did, handle: 'x.test' } } : { authenticated: false }) }
    })
    try {
      // A shared link carrying someone's token, in a browser with no session.
      at('https://app.test/profile/did:plc:mira?session=EVIL&did=did:plc:evil&x=1')
      let r = await new BackendOAuthClient().initialize()
      ok(!r.authenticated && asked.length === 0, 'a stranger’s link signs nobody in, and asks the backend nothing')
      ok(eq(replaced, ['/profile/did:plc:mira?x=1']), `the params come off the address (${replaced.join(', ')})`)
      ok(!local.keys().some((k) => k.startsWith('tracker-backend-session-') || k === 'tracker-backend-did'), 'no token is stored')

      // The same link in a browser already signed in: the session stands.
      local.setItem('tracker-backend-did', 'did:plc:me')
      local.setItem('tracker-backend-session-did:plc:me', 'MINE')
      at('https://app.test/profile/did:plc:mira?session=EVIL&did=did:plc:evil')
      r = await new BackendOAuthClient().initialize()
      ok(r.authenticated && r.session.did === 'did:plc:me' && asked[0]?.bearer === 'MINE', 'signed in already: still you, on your own token')
      ok(local.getItem('tracker-backend-did') === 'did:plc:me' && local.getItem('tracker-backend-session-did:plc:evil') == null, 'the stranger’s token is not stored')
      ok(eq(replaced, ['/profile/did:plc:mira']), 'and comes off the address')
      local.removeItem('tracker-backend-did')
      local.removeItem('tracker-backend-session-did:plc:me')

      // A real round trip: signIn() puts a nonce on the way back.
      at('https://app.test/sign-in')
      new BackendOAuthClient().signIn('alice.test', { redirectPath: '/profile/did:plc:mira/check-ins?tab=1&signin=old&session=S' })
      const login = new URL(win.location.href)
      const back = new URL(login.searchParams.get('redirect_uri'))
      const nonce = back.searchParams.get('signin')
      ok(login.origin === 'https://bff.test' && login.pathname === '/oauth/login' && login.searchParams.get('handle') === 'alice.test', 'to the backend’s /oauth/login')
      ok(back.origin === 'https://app.test' && back.pathname === '/profile/did:plc:mira/check-ins' && back.searchParams.get('tab') === '1', 'back to the page, its query kept')
      ok(/^[0-9a-f]{32}$/.test(nonce || '') && !back.searchParams.has('session') && back.searchParams.getAll('signin').length === 1, 'carrying a fresh nonce and none of the trip’s old params')
      ok(String(local.getItem('tracker-backend-signin')).includes(nonce), 'the nonce is kept in localStorage (another tab may get the return)')
      // The backend keeps that query and adds the session (backend/api/oauth/callback.js).
      back.searchParams.set('session', 'T1')
      back.searchParams.set('did', 'did:plc:alice')
      at(back.toString())
      r = await new BackendOAuthClient().initialize()
      ok(r.authenticated && r.session.did === 'did:plc:alice' && asked[0]?.bearer === 'T1', 'back with its nonce: signed in')
      ok(eq(replaced, ['/profile/did:plc:mira/check-ins?tab=1']), `the trip’s params come off (${replaced.join(', ')})`)
      ok(local.getItem('tracker-backend-signin') == null, 'the nonce is spent')
      // The browser asks for the callback again (a reload): the stored session carries it.
      at(back.toString())
      r = await new BackendOAuthClient().initialize()
      ok(r.authenticated && r.session.did === 'did:plc:alice' && asked[0]?.bearer === 'T1', 'a repeat of the same return still lands signed in, on the stored token')
      local.removeItem('tracker-backend-did')
      local.removeItem('tracker-backend-session-did:plc:alice')

      // Too late: a nonce older than the window is refused.
      at('https://app.test/profile/did:plc:mira')
      const realNow = Date.now
      new BackendOAuthClient().signIn('alice.test')
      const late = new URL(new URL(win.location.href).searchParams.get('redirect_uri'))
      late.searchParams.set('session', 'T1')
      late.searchParams.set('did', 'did:plc:alice')
      Date.now = () => realNow() + oauth.SIGN_IN_WINDOW_MS + 1000
      try {
        at(late.toString())
        r = await new BackendOAuthClient().initialize()
      } finally {
        Date.now = realNow
      }
      ok(!r.authenticated && asked.length === 0 && eq(replaced, ['/profile/did:plc:mira']), 'a return after the window signs nobody in')

      // The host refused: the error is read past the nonce's '?'.
      new BackendOAuthClient().signIn('alice.test', { redirectPath: '/profile/did:plc:mira' })
      const refused = new URL(win.location.href).searchParams.get('redirect_uri')
      at(`${refused}?error=access_denied`)
      const c = new BackendOAuthClient()
      r = await c.initialize()
      ok(!r.authenticated && c.authError === 'access_denied', `the host’s error is still read (${c.authError})`)
      ok(eq(replaced, ['/profile/did:plc:mira']) && local.getItem('tracker-backend-signin') == null, 'its nonce is spent and the address clean')
    } finally {
      for (const [k, d] of Object.entries(saved)) {
        if (d) Object.defineProperty(globalThis, k, d)
        else delete globalThis[k]
      }
    }
  })
}

await group('share · /s never forwards the OAuth trip’s params (A4)', async () => {
  const dest = async (to, extra = '') => {
    const res = share.default(new Request(`https://app.test/s?title=Run&to=${encodeURIComponent(to)}${extra}`))
    const html = await res.text()
    return (html.match(/http-equiv="refresh" content="0; url=([^"]*)"/) || [])[1]?.replace(/&amp;/g, '&')
  }
  const got = await dest('/profile/did:plc:mira?session=TOKEN&did=did:plc:evil&signin=n1&error=e&tab=1', '&ref=jonas')
  ok(got === '/profile/did:plc:mira?tab=1&ref=jonas', `session, did, signin and error dropped, the rest kept (${got})`)
  ok((await dest('/challenge/did:plc:jonas/c1')) === '/challenge/did:plc:jonas/c1', 'a plain address passes')
})

// GoalWatcher (app/effects) works its completion snapshot out per tracker and
// keeps what a write didn't touch. Bundled, as the store is, with the store
// and the celebrations stubbed; each entries array counts its reads, so a
// tracker worked out again shows up.
await group('effects · GoalWatcher’s snapshot reuses what a write didn’t touch', async () => {
  if (!esbuild) return
  const stubs = {
    'src/state/trackerStore.js': 'export const useTrackers = () => ({})',
    'src/state/celebrationStore.js': 'export const celebrate = () => 0; export const retractCelebration = () => {}; export const useCelebrationsHeld = () => false',
  }
  const stubAbs = Object.fromEntries(Object.entries(stubs).map(([k, v]) => [path.join(ROOT, k), v]))
  const out = await esbuild.build({
    entryPoints: [path.join(ROOT, 'src/app/effects/GoalWatcher.jsx')],
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
    logLevel: 'silent',
    jsx: 'automatic',
    define: { 'process.env.NODE_ENV': '"production"' },
    plugins: [
      {
        name: 'watcher-stubs',
        setup(build) {
          build.onResolve({ filter: /^\./ }, async (args) => {
            if (args.pluginData?.skip) return undefined
            const r = await build.resolve(args.path, { resolveDir: args.resolveDir, kind: args.kind, importer: args.importer, pluginData: { skip: true } })
            return stubAbs[r.path] != null ? { path: r.path, namespace: 'stub' } : r
          })
          build.onLoad({ filter: /.*/, namespace: 'stub' }, (a) => ({ contents: stubAbs[a.path], loader: 'js' }))
        },
      },
    ],
  })
  const W = await import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
  const { completionSnapshot } = await load('src/utils/completions.js')
  const { buildFixture } = await load('scripts/preview/fixture.mjs')
  const now = new Date()
  const fx = await buildFixture(undefined, now)
  const reads = new Map()
  const counted = (uri, list) =>
    new Proxy(list, {
      get(t, k, r) {
        reads.set(uri, (reads.get(uri) || 0) + 1)
        return Reflect.get(t, k, r)
      },
    })
  const run = fx.snapshot.trackers.find((t) => t.value?.name === 'Run')
  const water = fx.snapshot.trackers.find((t) => t.value?.name === 'Water')
  const kitchen = fx.snapshot.trackers.find((t) => t.value?.name === 'Kitchen reno')
  // A project step linked to Run, so a project is in the mix.
  const project = { ...kitchen, value: { ...kitchen.value, milestones: [...kitchen.value.milestones, { id: 'linked', title: 'Run it', trackerUri: run.uri, order: 99 }] } }
  const trackers = fx.snapshot.trackers.map((t) => (t === kitchen ? project : t))
  let ebt = Object.fromEntries(Object.entries(fx.snapshot.entriesByTracker).map(([u, l]) => [u, counted(u, l)]))
  const same = (a, b) => eq([...a.met], [...b.met]) && eq([...a.streaks], [...b.streaks])
  ok(same(W.cachedCompletionSnapshot(trackers, ebt, now), completionSnapshot(trackers, ebt)), 'the first snapshot is completionSnapshot’s, in tracker order')
  reads.clear()
  const again = W.cachedCompletionSnapshot(trackers, ebt, now)
  const readNow = [...reads.keys()]
  ok(readNow.every((u) => u === run.uri), `nothing changed: only the project’s linked tracker is read again (${readNow.map((u) => trackers.find((t) => t.uri === u)?.value?.name).join(', ') || 'none'})`)
  ok(same(again, completionSnapshot(trackers, ebt)), 'and the answer is the same')
  // A write to Water: a new array for it, every other tracker's kept.
  const day = fx.snapshot.entriesByTracker[water.uri].at(-1)
  ebt = { ...ebt, [water.uri]: counted(water.uri, [...fx.snapshot.entriesByTracker[water.uri], { ...day, rkey: 'extra', value: { ...day.value, value: 20 } }]) }
  reads.clear()
  const afterWrite = W.cachedCompletionSnapshot(trackers, ebt, now)
  const readWrite = [...reads.keys()]
  ok(readWrite.includes(water.uri) && readWrite.every((u) => u === water.uri || u === run.uri), `a write to Water works out Water again, nothing else (${readWrite.map((u) => trackers.find((t) => t.uri === u)?.value?.name).join(', ')})`)
  ok(same(afterWrite, completionSnapshot(trackers, ebt)), 'and agrees with completionSnapshot after it')
  // Another day: every goal is read again (a day's goal met yesterday isn't met today).
  reads.clear()
  W.cachedCompletionSnapshot(trackers, ebt, new Date(now.getTime() + 86400000))
  ok(reads.has(water.uri) && reads.size > 2, `the next day works each one out again (${reads.size} read)`)
  // A tracker whose record changed (a new goal) is worked out again.
  const water2 = { ...water, value: { ...water.value, goal: { ...water.value.goal, targetValue: 1 } } }
  const t2 = trackers.map((t) => (t === water ? water2 : t))
  reads.clear()
  ok(same(W.cachedCompletionSnapshot(t2, ebt, now), completionSnapshot(t2, ebt)) && reads.has(water.uri), 'a changed record is worked out again')
})

if (failures.length) {
  console.error(failures.map((f) => `FAIL ${f}`).join('\n'))
  console.error(`\ncheck-shell: ${failures.length} failed, ${passed} passed`)
  process.exit(1)
}
console.log(`check-shell: ${passed} checks passed`)
