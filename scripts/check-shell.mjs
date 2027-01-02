#!/usr/bin/env node
// Checks the new shell's pure parts (plan P2.8 to P2.11):
//   app/nav.js        recordKind, the path builders, recordTarget (the
//                     record permalink dispatch: a folder is an area's page,
//                     P8.4), openArea, tabForPath, publicPageOf
//                     (the addresses a visitor reads signed out, P6.19, and
//                     the crafted ones that aren't), isPushed / canGoBack /
//                     goBack (a cold Back's parent is still the visit's first
//                     page; hooks/useYouBack.js#backParent reads the same)
//   app/gate.js       gatePhase, flowBootShape, bootChrome, signedOutView,
//                     signedOutScreen, screensAhead (what loads once the
//                     first screen is here), drawnPhase (the boot screen held
//                     for its reveal)
//   app/screens.jsx   preloadScreens over made-up screens: a few at a time and
//                     nearest first, nothing offline, a chunk that doesn't
//                     come; and which moves app/viewTransitions.js draws for a
//                     visitor (the landing is at /, not Home)
//   app/pageTransition.js  transitionFor: which way a route change moves (a
//                     push, back, another place, into or out of a flow, a
//                     step), and the routes that are one screen
//   app/overlays.js   the overlay store and holdsCompose (the composer never
//                     interrupts a check-in); Accounts (openAccounts, P9.1,
//                     needs an account); the import sheet's overlay
//                     (openImportSheet, P8.6: it holds an app update while
//                     busy, needs an account, and is found by kind and
//                     tracker, findOverlay)
//   app/keyboard.js   keyName, isTextTarget, the layer stack (newest wins,
//                     `false` passes down, character keys off with the setting);
//                     chords (chordName: ⌘K or Ctrl K, from a text field too,
//                     never over a modal) and sequences (G then H: the wait,
//                     what ends it, the setting), D-49
//   app/syncWords.js  the sync status words, and when a page draws them
//   state/syncStore.js  busySince (when changes began waiting to sync); the
//                     online flag follows the browser's events, signed in or out
//   app/useRouteFocus.js  describeControl / findControl (Back puts focus on
//                     the control that opened the page)
//   state/celebrationStore.js  a celebration taken back (retractCelebration)
//   utils/mobileAutofocus.js  autoFocusedField over fake elements: what a
//                     touch device blurs (a field that mounted focused) and
//                     keeps (data-tap-focus, a time or date picker, a radio);
//                     sheetFocus: what a sheet gives focus to as it opens,
//                     never a keyboard field on touch, and who may opt out
//   utils/keyboardFill.js  what covers the page under a bottom sheet on an
//                     iPhone while the keyboard is up: when the keyboard is
//                     up (not a toolbar, not a pinch), where the fill goes
//                     and how far the sheet's colour reaches behind the
//                     sheet, and its height (a screen past the page's end at
//                     the most, and not past it while the keyboard is only
//                     expected)
//   state/toastStore.js  holdToast (a held toast waits, let go it runs on),
//                     ACTION_TTL (a toast with an action lives at least 8s)
//   utils/toastSwipe.js  a toast pushed away with a touch: when a touch is a
//                     drag (8px on its words, 16px where it went down on the
//                     action or the close button, so a finger that shifts as
//                     it presses Open still presses it), where the toast is
//                     drawn, and when letting go sends it away; and that
//                     app/effects/Toaster.jsx goes by them
//   hooks/useDocumentTitle.js  headingWords and titleFor: the tab reads
//                     "<the screen's h1> · <app>"
//   screens/auth/authWords.js  plain words for OAuth errors, the return path
//   state/uiStore.js  the composer registry (queue, drain in order, cap)
//   utils/permalinks  isFlowPath for the new flows; a malformed escape
//                     parses as no record instead of throwing
//   oauth-client-backend.js  the sign-in trip's nonce (readCallbackQuery,
//                     addPendingSignIn, claimPendingSignIn; isSignInReturn,
//                     which only looks), and initialize()
//                     against a fake window and backend: a `?session=&did=`
//                     is taken only back from a sign-in this browser started
//                     Several accounts (P9.1): accounts(), switchTo(),
//                     checkAccounts(), signOutAccount(), forgetAccount(),
//                     updateProfiles() and signOut() carrying on as the next
//                     one, against a fake backend; never a token in the list
//                     A launch on the saved session: what it waits for, that
//                     nothing with the token leaves before the check is
//                     answered, and what each answer then does
//   utils/signInIdentity.js  what a typed handle is, the host a PDS signs in
//                     at, an identity from a profile, and their words
//                     ("Continue at bsky.social", "Is this you?")
//   utils/accounts.js  the accounts on this device: the list (newest first,
//                     public fields only, twelve kept), who is current,
//                     signed in or out, and their words
//   api/share.js      /s never forwards the OAuth trip's params
//   utils/updateGate.js  the launch update gate over a fake service worker:
//                     when it stands down at once, holds while it asks and
//                     while a new build installs, reloads when that build
//                     takes control, fails open on every budget (a download
//                     it gave up on waits for a calm moment), and never
//                     holds once sealed; index.html's copy of its check,
//                     that script over the same fakes and the gate going on
//                     from it; the reload's mark for the build it
//                     loads (the words carried over, the reveal wanted, both
//                     ending when the app is drawn); isUpdateSealed, and
//                     the seal said to subscribers every time, once
//   app/splash.js, ui/splash.js  the splash (the animated mark while the app
//                     loads or updates for nobody known): its markup from
//                     the mark's one drawing (every cell, the E's days in
//                     order, no colour of its own, hidden until styled);
//                     index.html carries SPLASH_PREPAINT_SCRIPT verbatim and
//                     the slot vite.config.js fills; the script over fake
//                     storage (a session hint or a sign-in's return: none;
//                     an update's mark with its words up: carried; anything
//                     else, storage that throws too: on; the mark only
//                     read); its two keys and its age held to their owners;
//                     the switch over a fake page (a hold, a release and a
//                     hold in one task keeping it, the pre-paint hold, the
//                     words, splashShowing)
//   utils/chunkFiles.js  a lazy chunk's file that didn't come: a stylesheet the
//                     browser kept a failure for is fetched past it and linked
//                     again, one the server no longer has rejects as before,
//                     and a screen loaded ahead is never taken with a
//                     stylesheet missing, over the build's own loader
//                     imitated; a module named in the failure; that screens
//                     and app-wide sheets load through it
//   utils/versionService.js  deferNextUpdate: that update waits like a busy
//                     one (pending, applied by applyPendingReload), and a new
//                     worker installed and left waiting is asked to take over
//                     once the page's requests have stopped, over a fake
//                     window and service worker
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
import { readFileSync, readdirSync } from 'node:fs'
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
const groups = await load('src/utils/boardGroups.js')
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
const signInId = await load('src/utils/signInIdentity.js')
const accountsModel = await load('src/utils/accounts.js')
const share = await load('api/share.js')
const updateGate = await load('src/utils/updateGate.js')
const splash = await load('src/app/splash.js')
const splashUi = await load('src/ui/splash.js')
const brandMark = await load('src/ui/brandMark.js')
const { APP_NAME } = await load('src/constants/app.js')
const { UPDATING_WORDS } = await load('src/app/syncWords.js')
const { TERMS_VERSION } = await load('src/constants/legal.js')

const ME = 'did:plc:me'
const NS = 'app.ethogram'
const RUN = `at://${ME}/${NS}.number/run1`
const SPACE_RUN = `at:space/${ME}/${NS}.personal/self/${ME}/${NS}.number/r2`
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
  ok(nav.trackerPath('nonsense') === nav.TRACKERS_PATH, 'a bad uri falls back to Trackers')
  // Trackers opens on its board (D-39): both views keep their addresses.
  ok(nav.TRACKERS_PATH === '/trackers/board' && nav.BOARD_PATH === nav.TRACKERS_PATH, 'the Trackers place is its board')
  ok(nav.LIST_PATH === '/trackers', 'the list keeps /trackers')
  // Insights, the place's third view (D-51), and the links that open it narrowed.
  ok(nav.INSIGHTS_PATH === '/trackers/insights', 'Insights is /trackers/insights')
  ok(nav.insightsPath() === nav.INSIGHTS_PATH, 'with nothing picked, the bare address')
  ok(nav.insightsPath({ scope: 'area:3kb', period: 'week' }) === '/trackers/insights?scope=area%3A3kb&period=week', 'narrowed to an area, over a week')
  ok(nav.boardPath('3kb') === '/trackers/board?board=3kb' && nav.boardPath() === nav.BOARD_PATH, 'one custom board')
  // ui/ imports nothing from app/, so the place's link is a copy.
  const tab = /id: 'trackers'[^}]*href: '([^']+)'/.exec(readFileSync(path.join(ROOT, 'src/ui/shell/navIcons.jsx'), 'utf8'))?.[1]
  ok(tab === nav.TRACKERS_PATH, 'the tab bar and the sidebar go there (ui/shell/navIcons.jsx#DESTINATIONS)')
  ok(nav.trackerHistoryPath(RUN).endsWith('/run1/history'), 'history')
  ok(nav.trackerSettingsPath(RUN).endsWith('/run1/edit'), 'settings')
  ok(nav.trackerSettingsPath(RUN, 'goal').endsWith('/run1/edit/goal'), 'a settings section')
  ok(nav.checkinPath('evening') === '/check-in/evening', 'a check-in')
  ok(nav.checkinDonePath('evening') === '/check-in/evening/done', 'its summary')
  ok(nav.checkinSetupPath('new') === '/check-ins/new', 'a check-in setup')
  ok(nav.profilePath('did:plc:mira') === '/profile/did%3Aplc%3Amira', 'a profile (encoded)')
  ok(nav.profilePath('mira.bsky.social', 'people') === '/profile/mira.bsky.social/people', 'a profile tab')
  ok(nav.profilePath(null) === '/profile', 'no actor is You')
  // You is your profile (D-63), its tabs a query: /profile/<word> is somebody's.
  ok(nav.youPath() === '/profile' && nav.youPath('trackers') === '/profile', 'You, and its first tab, have one address')
  ok(nav.youPath('check-ins') === '/profile?tab=check-ins' && nav.youPath('badges') === '/profile?tab=badges', 'You on a tab')
  ok(/<Navigate to=\{youPath\(tab\)\} replace \/>/.test(readFileSync(path.join(ROOT, 'src/screens/profile/Profile.jsx'), 'utf8')), 'your own DID or handle goes to You on the same tab')
  ok(nav.activityPath('did:plc:mira', 'e1') === '/activity/did%3Aplc%3Amira/e1', 'activity from did and rkey')
  ok(nav.activityPath(ENTRY) === '/activity/did%3Aplc%3Amira/e1', 'activity from the entry uri')
  ok(nav.activityPath(null) === '/friends', 'no entry falls back to Friends')
  ok(nav.challengePath(CH) === '/challenge/did%3Aplc%3Ajonas/c1', 'a challenge')
  ok(nav.challengePath('x') === '/friends/groups', 'a bad challenge uri falls back to Groups')
  ok(nav.AREAS_PATH === '/trackers?group=folder', 'AREAS_PATH is Trackers grouped by area')
  ok(nav.AREAS_PATH.startsWith(`${nav.LIST_PATH}?`), 'which is the list: only it makes areas and links their pages')
  // D-53: by area is the grouping a plain address gets, and AREAS_PATH still says it.
  const groupOf = (p) => groups.groupFrom(new URL(p, 'https://x.test').searchParams.get('group'))
  ok(groupOf(nav.AREAS_PATH) === 'folder', 'AREAS_PATH reads as by area')
  ok([nav.TRACKERS_PATH, nav.LIST_PATH, nav.BOARD_PATH].every((p) => groupOf(p) === 'folder' && groups.DEFAULT_GROUP === 'folder'), 'Trackers, its list and its board open grouped by area (D-53)')
  ok(groupOf(`${nav.LIST_PATH}?${groups.groupQuery('checkin')}`) === 'checkin', 'by check-in is a word on the address')
})

await group('nav · openArea (an area’s page, P8.4)', () => {
  const calls = []
  routerBridge.setNavigator((to, o) => calls.push([to, o]))
  try {
    const F = `at://${ME}/${NS}.folder/f1`
    ok(nav.openArea(F) === true && eq(calls.pop(), [`/profile/${ME}/${NS}.folder/f1`, { replace: false, state: undefined }]), 'from the at-uri: its permalink')
    nav.openArea({ uri: F, rkey: 'f1', value: { name: 'Body', members: [] } }, { replace: true })
    ok(eq(calls.pop(), [`/profile/${ME}/${NS}.folder/f1`, { replace: true, state: undefined }]), 'from the folder, replacing the page')
    nav.openArea(`at:space/${ME}/${NS}.group/g1/${ME}/${NS}.folder/f2`)
    ok(eq(calls.pop(), ['/trackers?group=folder', { replace: false, state: undefined }]), 'a folder in a space is no area: Trackers grouped by area')
    nav.openArea(RUN)
    ok(eq(calls.pop(), ['/trackers?group=folder', { replace: false, state: undefined }]), 'a tracker is no area: Trackers grouped by area')
    nav.openArea(null)
    ok(eq(calls.pop(), ['/trackers?group=folder', { replace: false, state: undefined }]), 'nothing: Trackers grouped by area')
  } finally {
    routerBridge.setNavigator(null)
  }
  routerBridge.setNavigator(null)
  ok(nav.openArea(`at://${ME}/${NS}.folder/f1`) === false, 'before the router is up: false')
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
  ok(eq(nav.recordTarget(`/profile/${ME}/${NS}.folder/f1`), { screen: 'Area' }), 'a folder is an area’s page (D-27)')
  ok(eq(nav.recordTarget(`/profile/alice.bsky.social/${NS}.folder/f1`), { screen: 'Area' }), 'an area with a handle in the link (the screen sends someone else’s to their profile)')
  for (const suffix of ['edit', 'edit/details', 'history', 'log', 'bogus'])
    ok(eq(nav.recordTarget(`/profile/${ME}/${NS}.folder/f1/${suffix}`), { screen: 'NotFound' }), `a folder’s /${suffix} is not found`)
  ok(eq(nav.recordTarget(`/space/${ME}/${NS}.group/g1/${ME}/${NS}.folder/f2`), { screen: 'NotFound' }), 'a folder in a group space (its descriptor) is never an area')
  ok(eq(nav.recordTarget(`/space/${ME}/${NS}.personal/self/${ME}/${NS}.folder/f3`), { screen: 'NotFound' }), 'a folder kept in the personal space is never an area')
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
    // The legal pages, as the router matches them (any case, escaped, a trailing slash); nothing under them.
    ['/privacy', 'legal'],
    ['/terms', 'legal'],
    ['/contact', 'legal'],
    ['/privacy/', 'legal'],
    ['/terms?ref=miraokafor.bsky.social', 'legal'],
    ['/Privacy', 'legal'],
    ['/%70rivacy', 'legal'],
    ['/privacy/x', null],
    ['//privacy', null],
    ['/privacy-policy', null],
    // The news about the app (D-68): the page and each update, never what writes one.
    ['/updates', 'updates'],
    ['/updates/', 'updates'],
    ['/Updates?ref=miraokafor.bsky.social', 'updates'],
    ['/updates/3my3pe4rh2223', 'update'],
    ['/updates/new', null],
    ['/updates/NEW/', null],
    ['/updates/3my3pe4rh2223/edit', null],
    ['//updates', null],
    ['/community', 'community'],
    ['/community/', 'community'],
    ['/community/outside', null],
    ['//community', null],
    ['/updates/%E0%A4%A', null],
    // Every other route.
    ...['/', '/friends', '/friends/groups', '/friends/groups/new', '/trackers', '/trackers/board', '/trackers/insights', '/trackers/new', '/check-ins', '/check-in/evening']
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
    ['/trackers/insights', 'trackers'],
    ['/trackers/new', null],
    ['/check-in/evening', null],
    ['/check-in/evening/done', null],
    ['/check-ins', 'you'],
    ['/check-ins/evening', 'you'],
    ['/friends', 'friends'],
    ['/friends/groups', 'friends'],
    ['/friends/groups/members', 'friends'],
    ['/friends/groups/requests', 'friends'],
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
    ['/settings/moderation', 'you'],
    ['/settings/groups', 'you'],
    [nav.ADMIN_PATH, 'you'],
    [nav.usagePath('logs', 'day'), 'you'],
    ['/settings/spaces', 'you'],
    ['/settings/invites', 'you'],
    [nav.DELETE_ACCOUNT_PATH, 'you'],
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

// A page under You stays in the place whose page opened it (owner,
// 2027-01-01: Home's bell opened Notifications in You, and Back went there).
await group('nav · placeOf, openerOf, fromHere', () => {
  const at = (pathname, state, key = 'k1') => ({ pathname, key, state: state || null })
  ok(eq(Object.keys(nav.YOU_PARENTS), ['home', 'you', 'settings', 'admin']), 'the pages a page under You can name')
  ok(eq(nav.YOU_PARENTS.admin, { href: '/settings/admin', label: 'Admin' }) && nav.placeOf(at('/settings/access', { from: 'admin' }), ME) === 'you', 'Admin is one, for its own pages (D-71)')
  ok(eq(nav.YOU_PARENTS.home, { href: '/', label: 'Home' }), 'Home is one of them')
  ok(nav.openerOf(at('/notifications', { from: 'home' })) === 'home', 'the link said Home, and the app pushed the page')
  ok(nav.openerOf(at('/notifications', { from: 'home' }, 'default')) === null, 'a visit’s first page was opened by nothing')
  ok(nav.openerOf(at('/notifications', { from: 'home', firstOfVisit: true })) === null, 'nor was the parent a cold Back put in place')
  ok(nav.openerOf(at('/notifications', { from: 'friends' })) === null && nav.openerOf(at('/notifications', { from: 'toString' })) === null, 'only the known parents count')
  ok(nav.openerOf(at('/notifications', { from: '/notifications' })) === null, 'the sign-in’s `from`, an address, names no parent')
  ok(nav.openerOf(at('/notifications')) === null && nav.openerOf(null) === null, 'nothing said')

  ok(nav.placeOf(at('/notifications', { from: 'home' }), ME) === 'home', 'Notifications from Home’s bell stays in Home')
  ok(nav.placeOf(at('/check-ins', { from: 'home' }), ME) === 'home', 'so does Check-ins from Home’s row')
  ok(nav.placeOf(at('/achievements', { from: 'home' }), ME) === 'home', 'and Achievements from the level toast on Home')
  ok(nav.placeOf(at('/notifications', { from: 'you' }), ME) === 'you' && nav.placeOf(at('/notifications', { from: 'settings' }), ME) === 'you', 'from You or Settings it is You’s')
  ok(nav.placeOf(at('/notifications'), ME) === 'you', 'from anywhere that didn’t say, You’s')
  ok(nav.placeOf(at('/notifications', { from: 'home' }, 'default'), ME) === 'you', 'opened cold, You’s')
  ok(nav.placeOf(at('/notifications', { from: 'home', firstOfVisit: true }), ME) === 'you', 'a parent put in place is You’s')
  // Only a page under You moves: the word does nothing anywhere else.
  ok(nav.placeOf(at('/friends', { from: 'home' }), ME) === 'friends', 'Friends is Friends')
  ok(nav.placeOf(at('/trackers/board', { from: 'home' }), ME) === 'trackers', 'Trackers is Trackers')
  ok(nav.placeOf(at('/check-in/evening', { from: 'home' }), ME) === null, 'a flow is nowhere')
  ok(nav.placeOf(at(`/profile/did:plc:mira`, { from: 'home' }), ME) === 'friends', 'someone’s profile is in Friends')
  for (const p of ['/', '/trackers', '/friends', '/profile', '/settings/blocked', '/nowhere'])
    ok(nav.placeOf(at(p), ME) === nav.tabForPath(p, ME), `${p}: with nothing said, its address’s place`)
  ok(nav.placeOf(null, ME) === nav.tabForPath(undefined, ME) && nav.placeOf({}, ME) === nav.tabForPath(undefined, ME), 'no location: as tabForPath reads no address')

  ok(eq(nav.fromHere({ pathname: '/' }), { from: 'home' }), 'code opening a page from Home says Home')
  ok(eq(nav.fromHere({ pathname: '/profile' }), { from: 'you' }), 'from You')
  ok(eq(nav.fromHere({ pathname: '/settings/' }), { from: 'settings' }), 'from Settings, a trailing slash or not')
  ok(nav.fromHere({ pathname: '/friends' }) === undefined && nav.fromHere({ pathname: '/settings/spaces' }) === undefined && nav.fromHere(null) === undefined, 'from any other page: nothing, and Back says only Back')
  ok(nav.NOTIFICATIONS_PATH === '/notifications' && nav.ACHIEVEMENTS_PATH === '/achievements', 'their addresses')
  // The movers of pages under You say where they are opened from.
  const calls = []
  routerBridge.setNavigator((to, opts) => calls.push([to, opts]))
  try {
    routerBridge.setLocation({ pathname: '/', key: 'k2', state: null })
    nav.openAchievements()
    nav.openNotifications()
    routerBridge.setLocation({ pathname: `/profile/${ME}/${NS}.number/run1`, key: 'k3', state: null })
    nav.openAchievements()
    ok(
      eq(calls, [
        ['/achievements', { replace: false, state: { from: 'home' } }],
        ['/notifications', { replace: false, state: { from: 'home' } }],
        ['/achievements', { replace: false }],
      ]),
      'the level toast’s See it, on Home and on a tracker’s page',
    )
  } finally {
    routerBridge.setNavigator(null)
    routerBridge.setLocation(null)
  }
  // The shell lights the place the page is shown in, and a transition knows it.
  const shell = readFileSync(path.join(ROOT, 'src/app/Shell.jsx'), 'utf8')
  ok(/const current = placeOf\(location, \{ did: session\?\.did, handle: session\?\.handle \}\)/.test(shell) && !/tabForPath/.test(shell), 'Shell asks placeOf, never the address alone')
  const vt = readFileSync(path.join(ROOT, 'src/app/viewTransitions.js'), 'utf8')
  ok((vt.match(/place: placeOf\(router\.state\.location, me\)/g) || []).length === 2, 'both navigations tell transitionFor the place being left')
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
    ['/friends/groups/members', null],
    ['/friends/groups/requests', null],
    ['/profile/edit', null],
  ]
  for (const [p, want] of cases) ok(nav.flowOf(p) === want, `${p} → ${want}`)
})

await group('pageTransition · which way a route change moves', async () => {
  const { transitionFor, sameScreen, NEW_TRACKER_STEPS } = await load('src/app/pageTransition.js')
  const run = nav.trackerPath(RUN)
  const mira = `/profile/did:plc:mira/${NS}.number/m1`
  const area = `/profile/${ME}/${NS}.folder/f1`
  const cases = [
    // Another place: a crossfade, from its own page or from deep in another.
    // Trackers' own page is its board (D-39); its list is reached the same way.
    ['/', '/trackers/board', 'PUSH', 'tab'],
    ['/trackers/board', '/friends', 'PUSH', 'tab'],
    ['/', '/trackers', 'PUSH', 'tab'],
    ['/trackers', '/friends', 'PUSH', 'tab'],
    [run, '/profile', 'PUSH', 'tab'],
    ['/feed', '/friends', 'REPLACE', 'tab'],
    // Further in, and back out: by the history, or up to a page above.
    ['/trackers', run, 'PUSH', 'forward'],
    ['/trackers/board', run, 'PUSH', 'forward'],
    [run, `${run}/history`, 'PUSH', 'forward'],
    ['/profile', '/settings', 'PUSH', 'forward'],
    ['/settings', '/settings/blocked', 'PUSH', 'forward'],
    ['/settings', '/settings/moderation', 'PUSH', 'forward'],
    ['/settings/admin', '/settings/admin/usage/logs', 'PUSH', 'forward'],
    ['/friends', mira, 'PUSH', 'forward'],
    ['/settings', nav.DELETE_ACCOUNT_PATH, 'PUSH', 'forward'],
    ['/profile/did:plc:mira', '/profile/did:plc:mira/followers', 'PUSH', 'forward'],
    [`${run}/history`, run, 'PUSH', 'back'],
    ['/settings', '/profile', 'POP', 'back'],
    [run, '/trackers', 'POP', 'back'],
    // A place's own page from deeper in it: back up (a tab tapped twice).
    [run, '/trackers', 'PUSH', 'back'],
    [run, '/trackers/board', 'PUSH', 'back'],
    [run, '/trackers/board', 'POP', 'back'],
    ['/friends/groups', '/friends', 'PUSH', 'back'],
    ['/friends/groups', '/friends/groups/members', 'PUSH', 'forward'],
    ['/friends/groups/members', '/friends/groups', 'POP', 'back'],
    ['/friends/groups', '/friends/groups/requests', 'PUSH', 'forward'],
    ['/friends/groups/requests', '/friends/groups', 'POP', 'back'],
    // Flows rise and fall; one flow to another is further in.
    ['/', '/check-in/evening', 'PUSH', 'present'],
    ['/trackers', '/trackers/new', 'PUSH', 'present'],
    ['/trackers/board', '/trackers/new', 'PUSH', 'present'],
    ['/trackers/new', '/trackers/board', 'REPLACE', 'dismiss'],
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
    // The same path: nothing moves.
    ['/trackers', '/trackers', 'PUSH', null],
    ['/trackers?group=folder', '/trackers', 'REPLACE', null],
    // One screen's other view: a crossfade in place, never a slide.
    ['/trackers', '/trackers/board', 'PUSH', 'swap'],
    ['/trackers/board', '/trackers', 'POP', 'swap'],
    ['/trackers/board', '/trackers/insights', 'PUSH', 'swap'],
    ['/trackers/insights', '/trackers', 'PUSH', 'swap'],
    ['/trackers/insights?period=week', '/trackers/insights', 'REPLACE', null],
    ['/profile/did:plc:mira', '/profile/did:plc:mira/badges', 'PUSH', 'swap'],
    ['/profile/did:plc:mira/check-ins', '/profile/did:plc:mira', 'POP', 'swap'],
    [`${run}/edit`, `${run}/edit/goal`, 'REPLACE', 'swap'],
    // An area's page is a page further in from Trackers grouped by area (P8.4).
    ['/trackers?group=folder', area, 'PUSH', 'forward'],
    [area, '/trackers?group=folder', 'POP', 'back'],
    [area, run, 'PUSH', 'forward'],
    // Nothing to go on.
    ['/trackers', null, 'PUSH', null],
  ]
  for (const [from, to, action, want] of cases) ok(transitionFor(from, to, { action, me: ME }) === want, `${from} → ${to} (${action}): ${want}`)
  ok(transitionFor(`/profile/${ME}`, '/trackers', { action: 'PUSH', me: ME }) === 'tab', 'your own profile is You: Trackers is another place')
  ok(transitionFor(`/profile/${ME}`, nav.TRACKERS_PATH, { action: 'PUSH', me: ME }) === 'tab', 'and so is its board, where the tab goes')
  ok(transitionFor('/profile/did:plc:mira', '/friends', { action: 'PUSH', me: ME }) === 'back', 'someone else’s profile is in Friends: Friends is up')
  // A page under You shown in Home (nav.js#placeOf): Home is up, You is another place.
  ok(transitionFor('/', '/notifications', { action: 'PUSH', me: ME }) === 'forward', 'Home’s bell: Notifications slides in')
  ok(transitionFor('/notifications', '/', { action: 'POP', me: ME, place: 'home' }) === 'back', 'and Back slides it away')
  ok(transitionFor('/notifications', '/', { action: 'PUSH', me: ME, place: 'home' }) === 'back', 'the lit Home tab pressed there goes back up')
  ok(transitionFor('/notifications', '/profile', { action: 'PUSH', me: ME, place: 'home' }) === 'tab', 'the You tab pressed there is another place')
  ok(transitionFor('/notifications', '/', { action: 'PUSH', me: ME }) === 'tab' && transitionFor('/notifications', '/profile', { action: 'PUSH', me: ME }) === 'back', 'opened in You, as before')
  ok(sameScreen(`${run}/edit`, `${run}/edit/details`) && !sameScreen(`${run}/edit`, `${nav.trackerPath(`at://${ME}/${NS}.number/run2`)}/edit`), 'one tracker’s settings sections are one screen, another tracker’s are not')
  const form = await load('src/utils/trackerForm.js')
  ok(eq(NEW_TRACKER_STEPS, [...form.STEPS.map((s) => s.path), form.ONE_PAGE]), 'New tracker’s steps in order agree with utils/trackerForm.js')
})

await group('nav · isPushed, canGoBack and goBack (a cold Back, F1)', async () => {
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
    // A write that takes a while moves on only from the page it was pressed on.
    const here = nav.pageHere()
    ok(here() && here(), 'pageHere: nothing moved')
    routerBridge.setLocation({ key: 'k5', state: null })
    ok(!here(), 'pageHere: somewhere else by the time it answered')
    routerBridge.setLocation({ key: 'k6', state: null })
    ok(!here(), 'pageHere: the same address opened again is another page')
  } finally {
    routerBridge.setNavigator(null)
    routerBridge.setLocation(null)
  }
  // A deleted tracker's page and a deleted area's: Back never opens one of its pages again.
  const T = `at://${ME}/${NS}.number/run`
  const page = nav.trackerPath(T)
  const visit = (...paths) => {
    globalThis.window = { history: { state: null } }
    paths.forEach((pathname, idx) => {
      window.history.state = { idx, ...(idx ? { key: `k${idx}` } : {}) }
      routerBridge.setLocation({ pathname, key: idx ? `k${idx}` : 'default', state: null })
    })
  }
  routerBridge.setNavigator((to, o) => calls.push([to, o]))
  try {
    for (const [paths, back] of [
      [['/trackers', page], -1],
      [['/', '/trackers', page, `${page}/edit`, `${page}/edit/more`], -3],
      [['/', nav.trackerPath(`at://${ME}/${NS}.number/walk`), `${page}/edit`], -1],
      [[page, '/friends', page, `${page}/history`, `${page}/edit`], -3],
    ]) {
      visit(...paths)
      ok(nav.leaveRecord(T, '/trackers') === null && eq(calls.splice(0), [[back, undefined]]), `leaveRecord: ${paths.join(' ')} goes ${back}`)
    }
    const place = ['/trackers', { replace: true, state: { firstOfVisit: true } }]
    visit(page)
    ok(nav.leaveRecord(T, '/trackers') === null && eq(calls.splice(0), [place]), 'leaveRecord: opened cold, the fallback in its place')
    visit(page, `${page}/edit`)
    const rest = nav.leaveRecord(T, '/trackers')
    ok(eq(calls.splice(0), [[-1, undefined]]), 'leaveRecord: its settings, opened cold: to its first page')
    rest()
    ok(eq(calls.splice(0), [place]), 'and the fallback in that one’s place')
    // A page reloaded further in knows of nothing before it.
    window.history.state = { idx: 9, key: 'k9' }
    routerBridge.setLocation({ pathname: page, key: 'k9', state: null })
    ok(nav.leaveRecord(T, '/trackers') === null && eq(calls.splice(0), [['/trackers', { replace: true }]]), 'leaveRecord: after a reload, the fallback in its place')
  } finally {
    delete globalThis.window
    routerBridge.setNavigator(null)
    routerBridge.setLocation(null)
  }
  // A deleted challenge's page and a deleted group's go back the same way: put
  // in their place, Groups would be there twice.
  const { readFileSync } = await import('node:fs')
  for (const f of ['challenge/Challenge.jsx', 'groups/GroupPage.jsx']) {
    const text = readFileSync(path.join(ROOT, 'src/screens', f), 'utf8')
    ok(/useGoBack\(GROUPS_PATH\)/.test(text) && !/navigate\(GROUPS_PATH, \{ replace/.test(text), `${f}: gone, it goes back`)
  }
  // Asked before the write is waited for, and what it answers is what opens the page.
  const made = readFileSync(path.join(ROOT, 'src/screens/groups/NewGroup.jsx'), 'utf8')
  for (const w of ['create', 'finish'])
    ok(new RegExp(`const here = pageHere\\(\\)\\s+go\\(await maker\\.${w}\\(\\), here\\)`).test(made), `New group, ${w}: only from the page it was pressed on`)
  ok(/if \(!here\(\)\) return[^}]*navigate\(groupPagePath/.test(made), 'New group: one left while it was made is not opened over where you went')
  ok(/const here = pageHere\(\)\s+if \(await deleteGroup\(uri\)\) \{[\s\S]{0,120}?if \(here\(\)\) leave\(\)/.test(readFileSync(path.join(ROOT, 'src/screens/groups/GroupPage.jsx'), 'utf8')), 'a deleted group’s page is left only while it is up')
  // A page under You reads the same rule (hooks/useYouBack.js).
  ok(youBack.backParent({ key: 'k5', state: { from: 'you' } }, 'settings').pushed, 'opened from You: pushed')
  ok(!youBack.backParent({ key: 'k6', state: { from: 'you', firstOfVisit: true } }, 'settings').pushed, 'a first page is not pushed under You either')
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
  ok(gate.GATE_PHASES.length === 7, 'seven phases')

  // Accepting the terms (D-40): on what this launch's session check said.
  const T = (termsAccepted, o = {}) => G({ ...o, auth: { ...signedIn, termsAccepted, ...o.auth } })
  ok(T(0) === 'terms', 'never accepted: the terms')
  ok(T(TERMS_VERSION - 1) === 'terms' && T(TERMS_VERSION) === 'ready' && T(TERMS_VERSION + 1) === 'ready', 'an older version asks again; this one or a later one doesn’t')
  for (const unknown of [null, undefined, '0', 0.5, -1, NaN]) ok(T(unknown) === 'ready', `unknown (${String(unknown)}) never asks`)
  for (const store of [{ status: 'idle' }, { status: 'loading' }, empty, { ...empty, loadedAt: null }]) ok(T(0, { store }) === 'terms', 'before the store loads, and before first run')
  ok(T(0, { onboardingOpen: true }) === 'terms' && T(0, { sync: { online: false } }) === 'terms', 'before a replay; and offline, once this launch was told')
  ok(T(0, { auth: { isAuthenticated: false } }) === 'signed-out' && T(0, { auth: { isReady: false } }) === 'booting', 'never signed out, never before the session is known')
  ok(T(TERMS_VERSION, { store: empty }) === 'onboarding', 'accepted: first run next')
  ok(gate.GATE_PHASES.indexOf('terms') === gate.GATE_PHASES.indexOf('onboarding') - 1 && gate.GATE_PHASES.indexOf('terms') > gate.GATE_PHASES.indexOf('deleting'), 'after a deletion, before first run')

  // Delete account (docs/design/account-deletion.md §4.2).
  const D = (deletion, o) => G({ deletion: { note: null, clearing: null, flag: null, ...deletion }, ...o })
  const out = { isReady: true, isAuthenticated: false }
  ok(D({}) === 'ready' && D({}, { auth: out }) === 'signed-out', 'nothing deleted: as before')
  ok(D({ flag: {} }) === 'deleting', 'a deletion begun: its page')
  for (const store of [{ status: 'idle' }, { status: 'loading' }, empty, { ...empty, loadedAt: null }]) ok(D({ flag: {} }, { store }) === 'deleting', 'before the store loads, and never first run')
  ok(D({ flag: {} }, { onboardingOpen: true, sync: { online: false } }) === 'deleting', 'offline, or with a replay asked for')
  ok(D({ flag: {} }, { auth: { ...signedIn, needsSignIn: true, offline: true } }) === 'deleting', 'with the sign-in ended, or our server unreachable')
  ok(D({ flag: {} }, { auth: { ...signedIn, termsAccepted: 0 } }) === 'deleting' && D({ note: {} }, { auth: { ...signedIn, termsAccepted: 0 } }) === 'deleted', 'a deletion comes before the terms')
  ok(D({ flag: {} }, { auth: out }) === 'signed-out', 'signed out it waits: the sign-in says so')
  ok(D({ clearing: ME }) === 'deleting' && D({ clearing: ME }, { auth: out }) === 'deleting', 'a device that hasn’t let go of everything, whoever is in')
  for (const o of [{}, { auth: out }, { store: empty }, { store: { status: 'idle' } }]) ok(D({ note: {}, flag: {}, clearing: ME }, o) === 'deleted', 'Done until it is read, whoever is in')
  ok(D({ note: {}, flag: {}, clearing: ME }, { auth: { isReady: false } }) === 'booting', 'and nothing before the session is known')
  for (const p of gate.GATE_PHASES) ok(gate.phaseHolds(p) === (p === 'deleting' || p === 'deleted'), `${p}: the app ${p.startsWith('delet') ? 'holds still' : 'goes on'}`)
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
    [nav.DELETE_ACCOUNT_PATH, 'sign-in'],
    ['/profile/Edit', 'sign-in'],
    ['/profile/%45dit', 'sign-in'],
    ['//profile/did:plc:mira', 'sign-in'],
    ['/profile//did:plc:mira', 'sign-in'],
    ['/profile/%E0%A4%A', 'sign-in'],
    ['/friends', 'sign-in'],
    ['/friends/groups', 'sign-in'],
    ['/friends/groups/members', 'sign-in'],
    ['/friends/groups/requests', 'sign-in'],
    ['/trackers/board', 'sign-in'],
    ['/trackers/insights', 'sign-in'],
    ['/check-in/evening', 'sign-in'],
  ]
  for (const [p, want] of cases) ok(gate.signedOutView(p) === want, `${p} → ${want}`)
  // The phase is the same at every one of them (html[data-app="signed-out"]).
  const out = { isReady: true, isAuthenticated: false }
  ok(gate.gatePhase({ auth: out, store: { status: 'idle' }, sync: { online: true }, onboardingOpen: false }) === 'signed-out', 'signed out, the store never started: signed-out')
  ok(gate.gatePhase({ auth: out, store: { status: 'idle' }, sync: { online: false }, onboardingOpen: true }) === 'signed-out', 'offline or with a replay asked for: still signed-out')
  ok(!gate.GATE_PHASES.includes('public') && gate.GATE_PHASES.includes('signed-out'), 'no phase of its own for a public page')
})

const SCREENS = [...readFileSync(path.join(ROOT, 'src/app/screens.jsx'), 'utf8').matchAll(/^ {2}(\w+): \(\) => import\('\.\.\/screens\//gm)].map((m) => m[1])

await group('gate · signedOutScreen, screensAhead (what loads once the first screen is here)', () => {
  const out = (p) => gate.screensAhead('signed-out', p)
  for (const [p, want] of [['/', 'Landing'], ['/create-account', 'CreateAccount'], ['/sign-in', 'SignIn'], ['/trackers/board', 'SignIn'], ['/privacy', null], ['/profile/did:plc:mira', null]]) ok(gate.signedOutScreen(p) === want, `${p} → ${want}`)
  const ways = ['SignIn', 'CreateAccount', 'Landing', 'Privacy', 'Terms', 'Contact']
  for (const p of ['/', '/sign-in', '/create-account', '/terms', '/trackers']) ok(eq([...out(p).names].sort(), [...ways].sort()) && out(p).rest === false, `a visitor at ${p}: the ways in, the landing and the legal pages, and no screen of the app's`)
  for (const p of ['/profile/did:plc:mira', `/profile/did:plc:mira/${NS}.number/run9`, nav.challengePath(CH), nav.activityPath(ENTRY)]) ok(eq([...out(p).names].sort(), [...ways, 'Profile', 'Tracker', 'Challenge', 'Activity'].sort()) && out(p).rest === false, `at ${p}: what it leads to besides`)
  for (const p of ['/updates', '/updates/3my3pe4rh2223']) ok(eq([...out(p).names].sort(), [...ways, 'News', 'NewsItem'].sort()), `at ${p}: the updates and one of them (D-68), never what writes them`)
  for (const phase of gate.GATE_PHASES.filter((x) => x !== 'booting' && x !== 'signed-out')) {
    const { names, rest } = gate.screensAhead(phase, '/')
    ok(rest === true, `${phase}: every screen of the app's`)
    ok(names[0] === (phase === 'terms' ? 'FirstRun' : 'Home') && eq(names.filter((n) => n !== 'FirstRun').slice(0, 4), ['Home', 'Board', 'Friends', 'You']), `${phase}: the places first`)
    ok(new Set(names).size === names.length, `${phase}: none twice`)
  }
  const named = [...out('/profile/did:plc:mira').names, ...gate.screensAhead('terms', '/').names]
  ok(SCREENS.length > 30 && named.every((n) => SCREENS.includes(n)), `each is a screen: ${named.filter((n) => !SCREENS.includes(n))}`)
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
  const B = (o) => gate.bootChrome({ auth: inn, store: { status: 'loading', preferences: null }, offline: false, hadSession: false, signingIn: false, ...o })
  ok(B({ auth: { isReady: false } }) === 'bare', 'the session resolving, none on this device: bare (a visitor)')
  ok(B({ auth: { isReady: false }, hadSession: true }) === 'shell', 'the session resolving on a device that had one: the shell')
  // The sidebar without the tab bar: someone is in, or about to be, and first
  // run may be next (owner, 2026-12-31: it was bare, which jumped on desktop).
  ok(B({ auth: { isReady: false }, signingIn: true }) === 'side', 'the session resolving, back from a sign-in: the sidebar, no tabs')
  ok(B({ auth: { isReady: false }, signingIn: true, hadSession: true }) === 'shell', 'back from one on a device that had a session (more access asked for): the shell')
  ok(B({}) === 'side', 'signed in, the first load out, nothing known: the sidebar, no tabs (first run may be next)')
  ok(B({ store: { status: 'loading', preferences: { value: { theme: 'dark' } } } }) === 'side', 'preferences without onboardedAt: the same')
  ok(B({ store: setUp }) === 'shell', 'preferences say set up: the shell (first run never opens)')
  ok(B({ store: setUp, offline: true }) === 'bare', 'offline: bare, the loading screen says why')
  ok(B({ offline: true }) === 'bare', 'offline with nothing known: bare too')
  ok(B({ store: { status: 'ready', preferences: null, trackers: [] } }) === 'side', 'an empty snapshot waiting on its first load: the sidebar, no tabs')
  // The render between the session's answer and the store starting: what the
  // session's wait drew stays, so the chrome doesn't change for one frame.
  const idle = { status: 'idle', preferences: null }
  ok(B({ store: idle, hadSession: true }) === 'shell', 'signed in, the store not started, a session before: still the shell')
  ok(B({ store: idle, hadSession: true, offline: true }) === 'shell', 'offline too: the snapshot is about to paint')
  ok(B({ store: idle, signingIn: true }) === 'side' && B({ store: idle }) === 'side', 'a new sign-in: still the sidebar alone')
  for (const o of [{}, { auth: { isReady: false } }, { store: setUp }, { store: idle }, { offline: true }, { hadSession: true }, { signingIn: true }]) {
    ok(['shell', 'side', 'bare'].includes(B(o)), `one of the three (${JSON.stringify(o)})`)
  }
  // The rule bootChrome stands on: onboardedAt means first run never opens.
  const ready = { ...setUp, status: 'ready', trackers: [], folders: [], loadedAt: 1, settledAt: 1 }
  ok(gate.gatePhase({ auth: inn, store: ready, sync: { online: true }, onboardingOpen: false }) === 'ready', 'set up with no trackers: ready, not onboarding')
})

await group('gate · drawnPhase', () => {
  ok(gate.drawnPhase('ready', true) === 'booting', 'a reveal wanted: the boot screen stays past the gate')
  ok(gate.drawnPhase('signed-out', true) === 'booting' && gate.drawnPhase('onboarding', true) === 'booting', 'whatever comes next')
  ok(gate.drawnPhase('booting', true) === 'booting', 'still booting: booting')
  for (const p of gate.GATE_PHASES) ok(gate.drawnPhase(p, false) === p, `no reveal: the gate's own (${p})`)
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

await group('overlays · a moderator’s confirm (D-66)', async () => {
  overlays.closeAllOverlays()
  const target = { type: 'account', did: 'did:plc:them', handle: 'them.example.com' }
  const choice = { key: 'stop', action: 'stop', confirm: true }
  const a = overlays.openModerate(target, choice)
  const o = overlays.getOverlays().open.find((x) => x.id === a)
  ok(o?.kind === 'moderate' && eq(o.payload, { target, choice }), 'openModerate opens a moderate overlay with whose it is and what to do')
  ok(!overlays.overlaysBusy(), 'it holds no draft: an app update needn’t wait')
  overlays.closeAllOverlays()
})

await group('overlays · the import sheet (P8.6)', async () => {
  overlays.closeAllOverlays()
  const RUNS = `at://${ME}/${NS}.dataset/running`
  const RIDES = `at://${ME}/${NS}.dataset/cycling`
  const a = overlays.openImportSheet(RUNS)
  const o = overlays.getOverlays().open.find((x) => x.id === a)
  ok(o?.kind === 'import' && eq(o.payload, { trackerUri: RUNS }), 'openImportSheet opens an import overlay for the tracker')
  ok(!overlays.overlaysBusy(), 'not busy while it holds nothing')
  overlays.setOverlayBusy(a, true)
  ok(overlays.overlaysBusy(), 'busy once it holds workouts read from files, so an app update waits')
  ok(isFlowPath('/profile/did:plc:me/app.ethogram.dataset/running', { busy: overlays.overlaysBusy() }), 'the updater reads it as a flow (isFlowPath with busy)')
  overlays.setOverlayBusy(a, false)
  ok(!overlays.overlaysBusy(), 'and lets it go')
  ok(
    eq([...overlays.OVERLAY_NEEDS_ACCOUNT].sort(), ['accounts', 'add', 'compose', 'feedback', 'import', 'invite', 'library', 'log', 'moderate', 'newArea', 'newBoard', 'palette', 'referral', 'report', 'support', 'who']),
    'every kind drawn needs an account but the list of keys: the import sheet, Accounts, the library sheet, who can see a copy, supporting the app, the plus’s sheet, a moderator’s confirm, Search and commands and what it makes, the feedback form (D-61), Invite friends and who invited you (D-78) too',
  )
  // An invite is to something a link can open, or to the app.
  const inv = overlays.openInvite({ kind: 'challenge', id: null })
  ok(overlays.getOverlays().open.find((x) => x.id === inv)?.payload.to === null, 'Invite friends never opens on something in a space')
  overlays.closeOverlay(inv)
  const by = overlays.openReferral({ did: 'did:plc:mira', ref: 'mira.test' })
  ok(overlays.openReferral({ did: 'did:plc:mira', ref: 'mira.test' }) === by, 'who invited you is asked by one sheet')
  overlays.closeOverlay(by)
  // The feedback form (D-61): an overlay, so an app update waits for a draft.
  const fbk = overlays.openFeedbackForm()
  ok(overlays.findOverlay('feedback', (p) => p.uri === null) === fbk, 'Send feedback opens as an overlay, with nothing to edit')
  overlays.setOverlayBusy(fbk, true)
  ok(overlays.overlaysBusy(), 'busy while it holds a draft')
  overlays.closeOverlay(fbk)
  ok(!overlays.overlaysBusy(), 'and not once it is closed')
  const edit = overlays.openFeedbackForm({ uri: 'at://did:plc:me/app.userinput.discussion/3abc' })
  ok(overlays.getOverlays().open.find((x) => x.id === edit)?.payload.uri === 'at://did:plc:me/app.userinput.discussion/3abc', 'or with the feedback to edit')
  overlays.closeOverlay(edit)
  const acc = overlays.openAccounts('add')
  ok(overlays.findOverlay('accounts', (p) => p.intent === 'add') === acc, 'Accounts opens as an overlay, with its intent (Add an account)')
  overlays.closeOverlay(acc)
  // Who can see a health tracker about to be copied (D-35).
  ok(eq(await overlays.askWhoCanSee({ name: 'Water' }, { name: 'Water', starts: 'public', action: 'Track this too' }), { visibility: 'public' }) && !overlays.getOverlays().open.some((x) => x.kind === 'who'), 'an ordinary tracker is copied with the default, unasked')
  const asked = overlays.askWhoCanSee({ name: 'Sleep' }, { name: 'Sleep', starts: 'public', action: 'Track this too' })
  const who = overlays.getOverlays().open.at(-1)
  ok(who?.kind === 'who' && eq(who.payload.asks, { tracker: true, heart: false }) && who.payload.name === 'Sleep', 'a health tracker asks first')
  who.payload.answer({ visibility: 'unlisted' })
  overlays.closeOverlay(who.id)
  ok(eq(await asked, { visibility: 'unlisted' }), 'and copies with the answer')
  const lib = overlays.openLibrarySheet(RUNS, { uri: 'at://did:plc:me/buzz.bookhive.book/3k' })
  ok(eq(overlays.findOverlay('library', (p) => p.trackerUri === RUNS) && overlays.getOverlays().open.find((o) => o.id === lib)?.payload, { trackerUri: RUNS, uri: 'at://did:plc:me/buzz.bookhive.book/3k', film: null }), 'openLibrarySheet opens the library sheet for the tracker and the record (D-31)')
  overlays.closeOverlay(lib)
  ok(Object.isFrozen(overlays.OVERLAY_NEEDS_ACCOUNT), 'the list is frozen')
  // Found by kind and tracker (the sheet is drawn without its id), newest first, skipping claimed ones.
  const b = overlays.openImportSheet(RIDES)
  const c = overlays.openImportSheet(RUNS)
  overlays.openLogSheet(RUNS)
  const same = (uri) => (p) => p.trackerUri === uri
  ok(overlays.findOverlay('import', same(RUNS)) === c, 'the newest for the tracker')
  ok(overlays.findOverlay('import', same(RUNS), { taken: new Set([c]) }) === a, 'one already claimed is skipped')
  ok(overlays.findOverlay('import', same(RIDES)) === b, 'another tracker’s')
  ok(overlays.findOverlay('import', same('at://nope')) === null, 'none for a tracker with no sheet')
  ok(overlays.findOverlay('log', same(RUNS)) !== c && overlays.findOverlay('log', same(RUNS)) !== null, 'a log sheet is never an import sheet')
  ok(!overlays.holdsCompose('/', { open: [], held: [] }) && overlays.holdsCompose('/'), 'an open import sheet holds the composer, as any overlay does')
  overlays.closeAllOverlays()
  const { readFileSync } = await import('node:fs')
  const host = readFileSync(path.join(ROOT, 'src/app/OverlayHost.jsx'), 'utf8')
  ok(/lazy\(\(\) => loadChunk\(\(\) => import\('\.\.\/screens\/tracker\/workout\/ImportSheet\.jsx'\)\)\)/.test(host), 'OverlayHost draws it lazily')
  ok(/new Set\(OVERLAY_NEEDS_ACCOUNT\)/.test(host), 'and closes it signed out (OVERLAY_NEEDS_ACCOUNT)')
  ok(/lazy\(\(\) => loadChunk\(\(\) => import\('\.\.\/screens\/library\/LibrarySheet\.jsx'\)\)\)/.test(host), 'and draws the library sheet lazily')
})

await group('overlays · the plus’s sheet (D-76)', async () => {
  overlays.closeAllOverlays()
  const a = overlays.openAddSheet()
  ok(overlays.getOverlays().open.find((x) => x.id === a)?.kind === 'add', 'openAddSheet opens the sheet')
  ok(overlays.openAddSheet() === a && overlays.getOverlays().open.length === 1, 'one at a time: two fast presses open one')
  ok(!overlays.overlaysBusy(), 'it holds no draft: an app update needn’t wait')
  overlays.closeAllOverlays()
  const ahead = gate.screensAhead('ready', '/').names
  ok(ahead[4] === 'AddSheet' && SCREENS.includes('AddSheet'), 'its code comes right after the places’')
  for (const p of ['/', '/profile/did:plc:mira']) ok(!gate.screensAhead('signed-out', p).names.includes('AddSheet'), `and never for a visitor at ${p}`)
})

await group('overlays · Search and commands (D-49)', async () => {
  overlays.closeAllOverlays()
  const a = overlays.openPalette()
  ok(overlays.getOverlays().open.find((x) => x.id === a)?.kind === 'palette', 'openPalette opens the palette')
  ok(overlays.openPalette() === a && overlays.getOverlays().open.filter((x) => x.kind === 'palette').length === 1, 'one at a time: a second call returns the one open')
  ok(eq(overlays.getOverlays().open.find((x) => x.id === a).payload, { query: '' }), 'searching for nothing yet')
  overlays.closeOverlay(a)
  const q = overlays.openPalette({ query: '@mira' })
  ok(overlays.getOverlays().open.find((x) => x.id === q)?.payload.query === '@mira', 'or for what it was opened with')
  overlays.closeOverlay(q)
  const k = overlays.openShortcuts()
  ok(overlays.getOverlays().open.find((x) => x.id === k)?.kind === 'shortcuts' && overlays.openShortcuts() === k, 'the keys are one sheet too')
  ok(!overlays.OVERLAY_NEEDS_ACCOUNT.includes('shortcuts'), 'which reads only this device’s setting')
  overlays.closeOverlay(k)
  const area = overlays.openNewArea()
  const board = overlays.openNewBoard()
  ok(eq(overlays.getOverlays().open.map((x) => x.kind), ['newArea', 'newBoard']), 'New area and New board open from anywhere')
  ok(!overlays.overlaysBusy(), 'none of them holds an app update')
  ok(overlays.holdsCompose('/'), 'and the composer waits behind them, as behind any sheet')
  overlays.closeOverlay(area)
  overlays.closeOverlay(board)
})

await group('nav · the places the keys and the palette go to (D-49)', async () => {
  const { GO_KEYS } = await import('../src/utils/shortcuts.js')
  const go = nav.goBindings()
  ok(eq(Object.keys(go).sort(), GO_KEYS.map((g) => g.key).sort()), 'G then a letter: one binding per key')
  ok(Object.values(go).every((fn) => typeof fn === 'function'), 'each a function the key layer can run')
  ok(GO_KEYS.every((g) => typeof nav.PLACE_PATHS[g.place] === 'string' && nav.PLACE_PATHS[g.place].startsWith('/')), 'each to a place with a path')
  ok(nav.PLACE_PATHS.home === nav.HOME_PATH && nav.PLACE_PATHS.trackers === nav.TRACKERS_PATH && nav.PLACE_PATHS.list === nav.LIST_PATH, 'Home, Trackers (the board, D-39) and the list')
  ok(nav.boardPath('abc') === `${nav.BOARD_PATH}?board=abc` && nav.boardPath('') === nav.BOARD_PATH, 'a board by its rkey, on Trackers')
  ok(nav.newTrackerKindPath('count') === `${nav.NEW_TRACKER_PATH}/details?kind=count`, 'New tracker on a kind: its details')
  ok(nav.newTrackerKindPath('workout') === `${nav.NEW_TRACKER_PATH}?kind=workout`, 'a workout stays on the first step, which asks its sport')
  ok(nav.newTrackerKindPath('') === nav.NEW_TRACKER_PATH, 'no kind: the flow from its start')
  // A key or the palette goes as the movers do: a page under You is told
  // where it was opened from, and no other page is (You itself would light
  // Home's tab).
  const calls = []
  routerBridge.setNavigator((to, opts) => calls.push([to, opts]))
  try {
    routerBridge.setLocation({ pathname: '/', key: 'k4', state: null })
    go.n()
    go.c()
    go.s()
    go.y()
    go.t()
    nav.goPlace(nav.ACHIEVEMENTS_PATH)
    routerBridge.setLocation({ pathname: '/friends', key: 'k5', state: null })
    go.n()
    ok(
      eq(calls, [
        ['/notifications', { replace: false, state: { from: 'home' } }],
        ['/check-ins', { replace: false, state: { from: 'home' } }],
        ['/settings', { replace: false }],
        ['/profile', { replace: false }],
        [nav.TRACKERS_PATH, { replace: false }],
        ['/achievements', { replace: false, state: { from: 'home' } }],
        ['/notifications', { replace: false }],
      ]),
      'G then N from Home says Home; Settings, You and Trackers say nothing; from Friends, nothing',
    )
  } finally {
    routerBridge.setNavigator(null)
    routerBridge.setLocation(null)
  }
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

await group('keyboard · chords and sequences (D-49)', () => {
  const handlers = []
  let modal = false
  globalThis.document = {
    addEventListener: (t, fn) => t === 'keydown' && handlers.push(fn),
    removeEventListener: (t, fn) => {
      const i = handlers.indexOf(fn)
      if (i >= 0) handlers.splice(i, 1)
    },
    querySelector: (sel) => (modal && sel === '[aria-modal="true"]' ? {} : null),
  }
  const uninstall = keyboard.installKeyboard()
  const body = { nodeType: 1, tagName: 'BODY', isContentEditable: false, getAttribute: () => null, closest: () => null }
  const input = { nodeType: 1, tagName: 'INPUT', isContentEditable: false, getAttribute: () => 'text', closest: () => null }
  let clock = 1000
  // A press `ms` after the last one; `mods` are the keys held with it.
  const press = (key, { target = body, ms = 100, ...mods } = {}) => {
    clock += ms
    const e = {
      key,
      target,
      timeStamp: clock,
      defaultPrevented: false,
      prevented: false,
      ...mods,
      preventDefault() {
        this.prevented = true
      },
    }
    handlers[0](e)
    return e
  }

  /* the chord's name */
  const ev = (key, mods = {}) => ({ key, ...mods })
  ok(keyboard.chordName(ev('k', { ctrlKey: true }), false) === 'Mod+k', 'Ctrl+K is Mod+k off Apple devices')
  ok(keyboard.chordName(ev('K', { metaKey: true }), true) === 'Mod+k', '⌘K is Mod+k on them')
  ok(keyboard.chordName(ev('k', { metaKey: true }), false) === '', 'the Windows key is not Mod')
  ok(keyboard.chordName(ev('k', { ctrlKey: true }), true) === '', 'Ctrl+K on a Mac is the text field’s own (it cuts a line)')
  ok(keyboard.chordName(ev('k', { ctrlKey: true, altKey: true }), false) === '', 'never with Alt (AltGr is Ctrl+Alt)')
  ok(keyboard.chordName(ev('k', { ctrlKey: true, shiftKey: true }), false) === '', 'nor with Shift')
  ok(keyboard.chordName(ev('k', { ctrlKey: true, metaKey: true }), false) === '', 'nor with both modifiers')
  ok(keyboard.chordName(ev('Enter', { ctrlKey: true }), false) === '', 'only with a single character')
  ok(keyboard.chordName(ev('k'), false) === '', 'a bare key is no chord')

  /* a chord */
  const log = []
  const offShell = keyboard.registerShortcuts({
    'Mod+k': () => log.push('palette'),
    n: () => log.push('new'),
    '?': () => log.push('help'),
    g: { h: () => log.push('home'), n: () => log.push('notifications'), x: () => false },
  })
  ok(press('k', { ctrlKey: true }).prevented && eq(log, ['palette']), 'Ctrl+K opens the palette')
  ok(press('k', { ctrlKey: true, target: input }).prevented && log.length === 2, 'from inside a text field too')
  device.setKeyboardShortcuts(false)
  ok(press('k', { ctrlKey: true }).prevented && log.length === 3, 'and with single-key shortcuts off: a chord is not a single key')
  device.setKeyboardShortcuts(true)
  modal = true
  ok(!press('k', { ctrlKey: true }).prevented && log.length === 3, 'never over a modal, which owns its keys')
  modal = false
  ok(!press('k', { ctrlKey: true, isComposing: true }).prevented && log.length === 3, 'never during IME composition')
  ok(!press('k', { metaKey: true }).prevented && log.length === 3, 'the other modifier does nothing')
  ok(!press('j', { ctrlKey: true }).prevented, 'a chord nothing binds is left to the browser')
  ok(!press('n', { ctrlKey: true }).prevented && log.length === 3, 'Ctrl+N is never N')
  ok(press('?', { shiftKey: true }).prevented && log.at(-1) === 'help', '? (Shift with /) is a key of its own')
  log.length = 0

  /* a sequence */
  ok(press('g').prevented && log.length === 0, 'G alone does nothing yet')
  ok(keyboard.sequencePending(), 'and waits for the second key')
  ok(press('h').prevented && eq(log, ['home']), 'G then H goes home')
  ok(!keyboard.sequencePending(), 'the wait is over')
  press('h')
  ok(eq(log, ['home']), 'H alone does nothing')
  press('g')
  press('n')
  ok(eq(log, ['home', 'notifications']), 'G then N is Notifications, not New tracker')
  press('n')
  ok(eq(log, ['home', 'notifications', 'new']), 'N alone is still New tracker')
  press('g')
  press('Shift')
  ok(keyboard.sequencePending(), 'a modifier pressed on its own doesn’t end the wait')
  press('h')
  ok(log.at(-1) === 'home' && log.length === 4, 'so G, Shift, H still goes home')
  press('g')
  press('h', { ms: 1499 })
  ok(log.length === 5, 'the second key has a second and a half')
  press('g')
  press('h', { ms: 1501 })
  ok(log.length === 5 && !keyboard.sequencePending(), 'after that the wait has ended')
  press('g')
  ok(press('z').prevented === false && !keyboard.sequencePending(), 'a key the sequence doesn’t name ends it')
  press('h')
  ok(log.length === 5, 'and the next key is an ordinary press')
  press('g')
  press('n', { ms: 50 })
  ok(log.at(-1) === 'notifications', 'sanity: sequences still work')
  log.length = 0
  press('g')
  press('x')
  ok(log.length === 0, 'a second key whose handler passes is an ordinary press (nothing binds x)')
  press('g')
  press('h', { target: input })
  ok(log.length === 0 && !keyboard.sequencePending(), 'a text field ends the wait')
  press('g')
  modal = true
  press('h')
  modal = false
  ok(log.length === 0 && !keyboard.sequencePending(), 'so does a modal')
  press('g')
  press('k', { ctrlKey: true })
  ok(eq(log, ['palette']) && !keyboard.sequencePending(), 'and a chord, which runs as itself')
  log.length = 0
  device.setKeyboardShortcuts(false)
  ok(!press('g').prevented && !keyboard.sequencePending(), 'with the setting off, G starts nothing')
  press('h')
  ok(log.length === 0, 'so no sequence fires')
  device.setKeyboardShortcuts(true)

  /* layers */
  const offScreen = keyboard.registerShortcuts({ g: () => log.push('screen g'), h: () => log.push('screen h') })
  press('g')
  ok(eq(log, ['screen g']) && !keyboard.sequencePending(), 'a newer layer’s G shadows the sequence')
  offScreen()
  const offPage = keyboard.registerShortcuts({ h: () => log.push('page h') })
  log.length = 0
  press('g')
  press('h')
  ok(eq(log, ['home']), 'the second key goes to the sequence before any layer')
  press('h')
  ok(eq(log, ['home', 'page h']), 'and to the page when no sequence waits')
  offPage()
  offShell()
  uninstall()
  delete globalThis.document
})

await group('syncWords', () => {
  ok(syncWords({ updating: true }) === 'Updating the app', 'a new build installing behind the boot screen')
  ok(syncWords({ updating: true, online: false, pending: 3, syncing: true }) === 'Updating the app', 'updating wins: the page reloads after it')
  ok(syncShown({ updating: true }), 'updating is drawn at once (it is only set once the hold has lasted)')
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
  const was = syncStore.getSync()
  syncStore.setSync({ online: true, pending: 0, syncing: false })
  ok(syncStore.getSync() === was, 'said again with nothing moved: the same state, so nobody redraws')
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
    '/updates/new',
    '/updates/3my3pe4rh2223/edit',
  ]) {
    ok(isFlowPath(p), `${p} is a flow`)
  }
  for (const p of ['/', '/trackers', '/check-ins', '/friends', `/profile/${ME}/${NS}.number/run1`, '/settings', '/updates', '/updates/3my3pe4rh2223'])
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
  ok(authWords.APP_NAME === 'Ethogram', 'the name (Brand.jsx draws the same)')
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
  const { autoFocusedField, opensKeyboard, sheetFocus } = await load('src/utils/mobileAutofocus.js')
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
  const change = el('div', { 'data-tap-focus': '' })
  ok(!blurred(el('textarea', {}, change)), 'a field inside a data-tap-focus wrapper (what each tap adds) keeps focus')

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

  // A sheet opens, and changes its step, with no keyboard over it (spec §8).
  const panel = el('div', { role: 'dialog' })
  const name = el('input', { type: 'text' }, panel)
  ok(sheetFocus(name, panel, true) === panel, 'sheetFocus: on touch a text field gives its turn to the sheet')
  ok(sheetFocus(el('textarea', {}, panel), panel, true) === panel, '…a note\'s words too')
  ok(sheetFocus(name, panel, false) === name, '…and with a mouse the field takes it')
  for (const type of ['radio', 'date']) {
    const choice = el('input', { type }, panel)
    ok(sheetFocus(choice, panel, true) === choice, `…type="${type}" opens no keyboard, so it takes it on touch`)
  }
  const button = el('button', {}, panel)
  ok(sheetFocus(button, panel, true) === button, '…and so does a button')
  const search = el('input', { 'data-tap-focus': '' }, panel)
  ok(sheetFocus(search, panel, true) === search, '…and a field marked data-tap-focus (Search and commands)')
  ok(sheetFocus(null, panel, true) === panel && sheetFocus(undefined, panel, false) === panel, '…no field: the sheet')
  ok(sheetFocus(null) === null, '…nothing at all: nothing')

  // Who may mark a field: a sheet that did would open with the keyboard over it.
  const src = path.join(ROOT, 'src')
  const marked = readdirSync(src, { recursive: true })
    .filter((f) => f.endsWith('.jsx') && readFileSync(path.join(src, f), 'utf8').includes('data-tap-focus='))
    .map((f) => f.split(path.sep).join('/'))
    .sort()
  const may = [
    'screens/friends/PeopleSearch.jsx', // Find people, in Friends' header
    'screens/palette/Palette.jsx', // pinned to the top; the one sheet
    'screens/tracker/settings/ConnectionFields.jsx', // a condition just added
    'screens/tracker/settings/InputFields.jsx', // Change, what each tap adds
    'ui/AmountInput.jsx', // the big number, tapped to type it
  ]
  ok(eq(marked, may), `data-tap-focus is on fields a tap opens in the page, and in no sheet but Search and commands (${marked.join(', ')})`)
})

await group('keyboardFill · what covers the page under a sheet while the keyboard is up', async () => {
  const { keyboardUp, fillBox, fillHeight, KEYBOARD_MIN, FILL_OVERLAP } = await load('src/utils/keyboardFill.js')
  // An iPhone 17 Pro Max in Safari: an 874px layout viewport, 440px left above the keyboard.
  ok(keyboardUp(874, { height: 440, scale: 1 }), 'the visual viewport a keyboard short of the layout one: up')
  ok(!keyboardUp(874, { height: 874, scale: 1 }) && !keyboardUp(874, { height: 880, scale: 1 }), 'as tall, or taller (a toolbar gone): down')
  ok(!keyboardUp(874, { height: 850, scale: 1 }), 'iOS 26 leaves 24px out after a keyboard: not a keyboard')
  ok(!keyboardUp(874, { height: 874 - KEYBOARD_MIN, scale: 1 }) && keyboardUp(874, { height: 874 - KEYBOARD_MIN - 1, scale: 1 }), `the line is ${KEYBOARD_MIN}px`)
  ok(!keyboardUp(874, { height: 437, scale: 2 }), 'a pinch halves the height and nothing else: down')
  ok(keyboardUp(874, { height: 220, scale: 2 }), 'a pinch with the keyboard up: up')
  ok(keyboardUp(874, { height: 440 }), 'no scale reads as 1')
  ok(!keyboardUp(874, null) && !keyboardUp(0, { height: 440, scale: 1 }) && !keyboardUp(874, { height: 0, scale: 1 }), 'no viewport, or a layer not on the page yet: down')

  // The layer pushed up by the keyboard: it ends at 501 on the screen.
  const layer = { top: -373, bottom: 501, left: 0, width: 440, height: 874 }
  const landed = { top: 206, bottom: 501, left: 0, width: 440, height: 295 }
  const box = fillBox(layer, landed, { top: 0, left: 0 }, 32)
  ok(box.dy === 501, 'a fill at the top of the page moves to where the layer ends')
  ok(fillBox(layer, landed, { top: 501, left: 0 }, 32).dy === 0, 'one already there stays')
  ok(fillBox(layer, landed, { top: 321, left: 0 }, 32).dy === 180, 'the page moved up 180px under the layer: it follows')
  ok(box.overlap === FILL_OVERLAP, `under a sheet that has landed the surface reaches up ${FILL_OVERLAP}px`)
  ok(fillBox(layer, { ...landed, top: 501 }, { top: 501, left: 0 }, 32).overlap === 0, 'a sheet still below the edge: none')
  ok(fillBox(layer, { ...landed, top: 481 }, { top: 501, left: 0 }, 32).overlap === 0, 'only its round corners up: none')
  ok(fillBox(layer, { ...landed, top: 449 }, { top: 501, left: 0 }, 32).overlap === 20, 'rising: as far as its square part')
  const wide = fillBox({ ...layer, width: 820 }, { ...landed, left: 130, width: 560 }, { top: 501, left: 0 }, 32)
  ok(wide.x === 130 && wide.width === 560, 'on a wide screen the surface spans the sheet, not the page')

  ok(fillHeight(2000, 5000, 956) === 956, 'mid-page: a screen tall')
  ok(fillHeight(5000, 5000, 956) === 956, 'at the page\'s end: a screen past it')
  ok(fillHeight(5300, 5000, 956) === 656, 'dragged 300px past the end: it ends where it did')
  ok(fillHeight(5956, 5000, 956) === 0 && fillHeight(7000, 5000, 956) === 0, 'a screen past the end: nothing more')
  ok(fillHeight(2000, 5000, 0) === 0, 'no screen height: nothing')
  ok(fillHeight(2000, 5000, 956, 0) === 956, 'the keyboard only expected, mid-page: a screen tall')
  ok(fillHeight(4700, 5000, 956, 0) === 300, 'expected, 300px of page left below the sheet: those, and no more')
  ok(fillHeight(5000, 5000, 956, 0) === 0, 'expected, at the page\'s end: the page gets no longer')
  ok(fillHeight(5000, 5000, 956, 2000) === 956, 'never more than a screen past the end')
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
  ok(toasts.useToasts && toasts.LEAVE_MS > 0 && toasts.LEAVE_MS <= 300, `it fades out for a moment first (${toasts.LEAVE_MS}ms)`)
  dismissToast(b)
  await sleep(toasts.LEAVE_MS + 40)
  ok(!toastShowing(b), 'dismissed twice, it still goes once, then is taken out')
  holdToast(b, true)
  holdToast(b, false)
  ok(!toastShowing(b), 'holding a toast that has gone does nothing')
  const c = pushToast('Signed out', 'info', 0)
  holdToast(c, true)
  holdToast(c, false)
  await sleep(20)
  ok(toastShowing(c), 'ttl 0 (a toast that stands for a state) has no timer to run')
  // One confirmation at a time: a new toast takes the place of an earlier
  // one that only confirmed. What asks something of you stays.
  const d = pushToast('Logged 2 glasses of Water', 'success', 2500)
  const undo = pushToast('Deleted the entry', 'info', 2500, { label: 'Undo', onAction() {} })
  const err = pushToast('Couldn’t save', 'error', 2500)
  const stays = pushToast('Offline', 'info', 2500, null, { dismissible: false })
  const e = pushToast('Logged 3 glasses of Water', 'success', 2500)
  ok(!toastShowing(d) && toastShowing(e), 'a second confirmation replaces the first')
  ok(toastShowing(undo) && toastShowing(err) && toastShowing(stays) && toastShowing(c), 'an Undo, an error, one that can’t be closed and one with no timer all stay')
  const g = pushToast('Goal reached · Water', 'success', 4000)
  ok(!toastShowing(e) && toastShowing(g), 'and so on: only the newest confirmation shows')
  for (const id of [c, undo, err, stays, g]) dismissToast(id)
})

await group('toastSwipe · a press on a toast’s action is a press, a swipe takes the toast away', async () => {
  const { dragAxis, dragOffset, dragFar, sendsAway, SWIPE_SLOP, PRESS_SLOP, SWIPE_AWAY, FLICK, FLICK_FROM, RESIST } = await load('src/utils/toastSwipe.js')
  // On the toast's words a touch is a drag once it has travelled SWIPE_SLOP.
  ok(dragAxis(0, 0) === null && dragAxis(5, 5) === null, 'on its words, a touch that hardly moves is no drag')
  ok(dragAxis(SWIPE_SLOP, 0) === 'x' && dragAxis(-SWIPE_SLOP, 0) === 'x', `${SWIPE_SLOP}px sideways, either way: a drag along x`)
  ok(dragAxis(0, SWIPE_SLOP) === 'y' && dragAxis(3, -12) === 'y', 'up or down: a drag along y')
  ok(dragAxis(7, 6) === 'x' && dragAxis(6, 7) === 'y', 'the axis is the way it moved most')
  ok(dragAxis(SWIPE_SLOP - 0.1, 0) === null, 'just short of it: still no drag')
  // The fault (seen in the harness, 2027-01-01): a finger pressing Open
  // shifted 9px, the touch was taken for a drag and the press was lost.
  ok(dragAxis(7, 6, true) === null, 'on Open, a finger that shifts 9px as it presses is still pressing')
  ok(dragAxis(10, 8, true) === null && dragAxis(3, 12, true) === null && dragAxis(-9, 4, true) === null, 'and 13px, any way')
  ok(dragAxis(PRESS_SLOP - 0.1, 0, true) === null && dragAxis(PRESS_SLOP, 0, true) === 'x' && dragAxis(0, PRESS_SLOP, true) === 'y', `on a control it is a drag from ${PRESS_SLOP}px`)
  ok(PRESS_SLOP >= 2 * SWIPE_SLOP, `a control gives a press twice the room the words give (${PRESS_SLOP}px, ${SWIPE_SLOP}px)`)
  ok(PRESS_SLOP < SWIPE_AWAY && PRESS_SLOP <= FLICK_FROM, 'a touch that is still a press has gone too short a way to send the toast off, flicked or not')

  // Where it is drawn: along its axis only, and toward its edge.
  ok(eq(dragOffset('x', 30, 9), { dx: 30, dy: 0 }) && eq(dragOffset('x', -30, 9, true), { dx: -30, dy: 0 }), 'sideways it follows the finger, and only sideways')
  ok(eq(dragOffset('y', 4, 30), { dx: 0, dy: 30 }), 'at the foot of the window it follows a finger going down')
  ok(eq(dragOffset('y', 4, -30), { dx: 0, dy: -30 * RESIST }), 'and resists one going up')
  ok(eq(dragOffset('y', 4, -30, true), { dx: 0, dy: -30 }) && eq(dragOffset('y', 4, 30, true), { dx: 0, dy: 30 * RESIST }), 'at the top it is the other way round')
  ok(dragFar('x', { dx: -30, dy: 0 }) === 30 && dragFar('y', { dx: 0, dy: 30 }) === 30 && dragFar('y', { dx: 0, dy: -30 }, true) === 30, 'how far it has gone the way it leaves')
  ok(dragFar('y', { dx: 0, dy: -6 }) < 0, 'against its edge: less than nowhere')

  // Letting go.
  const slow = 2000
  ok(sendsAway('x', { dx: SWIPE_AWAY + 1, dy: 0 }, false, slow) && sendsAway('x', { dx: -SWIPE_AWAY - 1, dy: 0 }, false, slow), `past ${SWIPE_AWAY}px sideways it goes, however slowly`)
  ok(sendsAway('y', { dx: 0, dy: SWIPE_AWAY + 1 }, false, slow) && sendsAway('y', { dx: 0, dy: -SWIPE_AWAY - 1 }, true, slow), 'and toward its edge')
  ok(!sendsAway('x', { dx: SWIPE_AWAY, dy: 0 }, false, slow) && !sendsAway('x', { dx: 30, dy: 0 }, false, slow), 'short of that, slowly: it settles back')
  ok(sendsAway('x', { dx: 30, dy: 0 }, false, 30 / FLICK - 10), 'a quick flick of 30px goes')
  ok(!sendsAway('x', { dx: FLICK_FROM, dy: 0 }, false, 5), `a flick of ${FLICK_FROM}px or less never does`)
  ok(!sendsAway('y', { dx: 0, dy: -6 }, false, 5) && !sendsAway('y', { dx: 0, dy: 6 }, true, 5), 'nor one against its edge, however quick')
  ok(sendsAway('x', { dx: 30, dy: 0 }, false, 0), 'a touch with no time to it divides by nothing')

  // The Toaster goes by these, and reads one clock for the click a drag's release brings.
  const toaster = readFileSync(path.join(ROOT, 'src/app/effects/Toaster.jsx'), 'utf8')
  ok(/import \{[^}]*\bdragAxis\b[^}]*\} from '\.\.\/\.\.\/utils\/toastSwipe\.js'/.test(toaster), 'Toaster.jsx takes the rules from utils/toastSwipe.js')
  ok(!/\bSWIPE_SLOP\s*=|\bSWIPE_AWAY\s*=|\bFLICK\s*=/.test(toaster), 'and keeps no distances of its own')
  ok(/dragAxis\(dx, dy, drag\.onControl\)/.test(toaster) && /closest\?\.\('button, a'\)/.test(toaster), 'it says whether the touch went down on a control')
  ok(!/timeStamp\s*[<>]=?\s*noClickUntil|noClickUntil\s*=\s*e\.timeStamp/.test(toaster) && /performance\.now\(\) > noClickUntil/.test(toaster), 'the click after a drag is timed on performance.now(), not on two events’ timeStamps')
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
export const isStored = () => true
export const letGo = () => {}
export const store = async () => true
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
    // What the area actions (P8.4, the store's) hand back for a refusal.
    const AREA_REFUSED = { setAreaMembers: { ok: false, refused: [] }, createArea: null, seedArea: { folder: null, created: [] }, restoreArea: null }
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
      ['toggleArchive', () => store.toggleArchive(run), { ok: false }],
      ['arrangeTrackers', () => store.arrangeTrackers([reading.uri, run.uri], run.uri), undefined],
      ['deleteTracker', () => store.deleteTracker(run), undefined],
      ['createChallenge', () => store.createChallenge({ name: 'Autumn', substrate: 'number' }), null],
      ['updateChallenge', () => store.updateChallenge(challenge, { name: 'Winter' }), undefined],
      ['deleteChallenge', () => store.deleteChallenge(challenge), undefined],
      ['createFolder', () => store.createFolder({ name: 'Body' }), null],
      ['updateFolder', () => store.updateFolder(folder, { name: 'Legs' }), undefined],
      ['deleteFolder', () => store.deleteFolder(folder), undefined],
      // An area's own actions (P8.4): its members, a new one, a template's, an Undo.
      ['setAreaMembers', () => store.setAreaMembers(folder, [run.uri, reading.uri]), AREA_REFUSED.setAreaMembers],
      ['createArea', () => store.createArea({ name: 'Body', members: [run.uri] }), AREA_REFUSED.createArea],
      ['seedArea', () => store.seedArea({ name: 'Training', draft: [{ presetId: 'athlete-run', name: 'Run', substrate: 'number', existing: null, checked: true, description: null }] }), AREA_REFUSED.seedArea],
      ['restoreArea', () => store.restoreArea({ folder, part: null }), AREA_REFUSED.restoreArea],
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
      ['clearDay', () => store.clearDay(run, '2026-10-20'), []],
      ['tapToggle', () => store.tapToggle(stretch, []), OK_NO],
      ['untapToggle', () => store.untapToggle(stretch, []), []],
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
      ['setUnits', () => store.setUnits('imperial'), undefined],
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

await group('auth · who a sign-in handle names (P9.1)', () => {
  const N = signInId.normalizeSignInInput
  ok(N('@Alex.bsky.social ') === 'alex.bsky.social', 'an @, spaces and capitals come off')
  ok(N('\u200Balex.bsky.social\u202E') === 'alex.bsky.social', 'invisible characters from a paste come off')
  ok(N('https://bsky.app/profile/alex.bsky.social/post/3k') === 'alex.bsky.social', 'a pasted profile link reads as its handle')
  ok(N('https://bsky.app/profile/did%3Aplc%3Aabc') === 'did:plc:abc', 'a profile link by DID, decoded')
  ok(N('https://pds.example.com') === 'https://pds.example.com', 'a host’s address passes as it is')
  ok(N(null) === '' && N('  ') === '', 'nothing is empty')
  const C = signInId.classifySignInInput
  ok(C('') === 'empty' && C('https://x.test') === 'url' && C('did:web:x.test') === 'did' && C('alex.bsky.social') === 'handle', 'empty, url, did, handle')
  ok(signInId.hostLabelForPds('https://morel.us-east.host.bsky.network') === 'bsky.social', 'a Bluesky PDS signs in at bsky.social')
  ok(signInId.hostLabelForPds('https://pds.example.com:8443/x') === 'pds.example.com' && signInId.hostLabelForPds('nope') === null, 'another host is its hostname; no URL, none')
  ok(signInId.hostFromResourceMeta({ authorization_servers: ['junk', 'https://bsky.social'] }) === 'bsky.social', 'the first authorization server that is a URL')
  ok(signInId.hostFromResourceMeta({}) === null && signInId.hostFromResourceMeta(null) === null, 'metadata naming none: null')
  const P = signInId.identityFromProfile
  ok(eq(P({ did: 'did:plc:a', handle: 'a.test', displayName: ' A ', avatar: 'https://cdn/a' }, 'a.test'), { did: 'did:plc:a', handle: 'a.test', displayName: 'A', avatar: 'https://cdn/a' }), 'a profile’s public fields')
  ok(P({ did: 'did:plc:a', handle: 'handle.invalid' }, 'typed.test').handle === 'typed.test', 'an invalid handle stands in as what was typed')
  ok(P({ did: 'did:plc:a', handle: 'handle.invalid' }, 'did:plc:a').handle === null, 'not when what was typed is the DID')
  ok(P({ handle: 'x' }, 'x') === null && P(null, 'x') === null, 'no DID, no account')
  ok(signInId.identityName({ did: 'did:plc:a', handle: 'a.test' }) === 'a.test' && signInId.identityName({ did: 'did:plc:a' }) === 'did:plc:a', 'a name falls back to the handle, then the DID')
  ok(signInId.identityHandle({ did: 'did:plc:a', handle: 'a.test' }) === '@a.test' && signInId.identityHandle({ did: 'did:plc:a', handle: 'did:plc:a' }) === 'did:plc:a', '@handle, else the DID')
  ok(signInId.signInIdOf({ did: 'did:plc:a', handle: 'a.test' }) === 'did:plc:a' && signInId.signInIdOf({ handle: 'a.test' }) === 'a.test' && signInId.signInIdOf({}) === null, 'signs in by the DID first (a saved handle can be stale)')
  ok(signInId.continueWords('bsky.social') === 'Continue at bsky.social' && signInId.continueWords(null) === 'Continue to your host', 'Continue at the host')
  ok(signInId.openingWords('bsky.social') === 'Opening bsky.social', 'its busy words')
  ok(signInId.hostPageWords('bsky.social') === 'You sign in on bsky.social’s own page, then come straight back.', 'the line under it')
  ok(signInId.notFoundWords('@nope.test').startsWith('No account has the handle @nope.test.'), 'no such handle')
  ok(signInId.lookupFailedWords('a.test') === 'Couldn’t look up @a.test just now.', 'a lookup that failed')
  for (const w of [signInId.hostPageWords('x'), signInId.notFoundWords('x'), signInId.lookupFailedWords('x')]) ok(!/['—]/.test(w), `curly apostrophes, no dashes: ${w}`)
})

await group('auth · the accounts on this device, pure (P9.1)', () => {
  const A = accountsModel
  const t0 = new Date(2026, 9, 18, 20, 0).getTime()
  const DAY = 86400000
  const a = { did: 'did:plc:a', handle: 'a.test', displayName: 'Alex', avatar: 'https://cdn/a', lastUsed: t0 }
  const b = { did: 'did:plc:b', handle: 'b.test', lastUsed: t0 - DAY }
  const c = { did: 'did:plc:c', handle: 'c.test', lastUsed: t0 - 9 * DAY, signedOut: true }
  ok(eq(A.sortAccounts([c, a, b, { did: 'x' }, null, { ...a, lastUsed: 1 }]).map((e) => e.did), ['did:plc:a', 'did:plc:b', 'did:plc:c']), 'newest first, one per DID, the malformed dropped')
  ok(A.sortAccounts([{ did: 'did:plc:z', handle: 'handle.invalid', token: 'SECRET' }])[0].handle === null && !('token' in A.sortAccounts([{ did: 'did:plc:z', token: 'S' }])[0]), 'only public fields are kept')
  const m = new Map()
  const st = { getItem: (k) => m.get(k) ?? null, setItem: (k, v) => m.set(k, v), removeItem: (k) => m.delete(k) }
  A.writeAccounts(st, [b, a])
  ok(eq(A.readAccounts(st).map((e) => e.did), ['did:plc:a', 'did:plc:b']), 'written and read back')
  A.writeAccounts(st, [])
  ok(!m.has(A.ACCOUNTS_KEY), 'an empty list removes the key')
  m.set(A.ACCOUNTS_KEY, '{nope')
  ok(eq(A.readAccounts(st), []), 'a broken list reads as none')
  let list = A.rememberAccount([b, c], { did: 'did:plc:c', handle: 'c2.test' }, t0 + 1)
  ok(list[0].did === 'did:plc:c' && list[0].handle === 'c2.test' && !list[0].signedOut && list[0].lastUsed === t0 + 1, 'signing in again: first, refreshed, no longer signed out')
  list = A.rememberAccount([a], { did: 'did:plc:a', handle: null, displayName: '' }, t0 + 2)
  ok(list[0].handle === 'a.test' && list[0].displayName === 'Alex' && list[0].avatar === 'https://cdn/a', 'a field the session lacks keeps what was saved')
  const crowd = Array.from({ length: 12 }, (_, i) => ({ did: `did:plc:n${i}`, lastUsed: t0 - i * DAY, ...(i === 3 ? { signedOut: true } : {}) }))
  list = A.rememberAccount(crowd, { did: 'did:plc:new' }, t0 + 5)
  ok(list.length === 12 && !list.some((e) => e.did === 'did:plc:n3'), 'past twelve, the oldest signed-out one goes first')
  ok(A.markSignedOut([a, b], 'did:plc:b').find((e) => e.did === 'did:plc:b').signedOut === true, 'signed out, still listed')
  const over = A.markSignedOut([a, b], 'did:plc:b', { ended: true })
  const ofB = (list) => list.find((e) => e.did === 'did:plc:b')
  ok(ofB(over).signedOut === true && ofB(over).ended === true, 'a session that ended by itself is signed out, and says so')
  ok(ofB(A.markSignedOut(over, 'did:plc:b')).ended === undefined, '…until someone signs out of it')
  ok(ofB(A.rememberAccount(over, { did: 'did:plc:b' }, t0)).ended === undefined, '…or back in')
  ok(eq(A.forgetAccountEntry([a, b], 'did:plc:b').map((e) => e.did), ['did:plc:a']), 'forgotten')
  list = A.refreshAccounts([b, c], { 'did:plc:c': { handle: 'c3.test', avatar: 'https://cdn/c' } })
  const c3 = list.find((e) => e.did === 'did:plc:c')
  ok(c3.handle === 'c3.test' && c3.avatar === 'https://cdn/c' && c3.signedOut && c3.lastUsed === c.lastUsed, 'a fresher face, keeping when it was used and that it is signed out')
  ok(A.needsRefresh(b) && !A.needsRefresh(a), 'one with no face is worth a read')
  const parts = A.partitionAccounts([a, b, c], { activeDid: 'did:plc:a', tokens: new Set(['did:plc:a', 'did:plc:b', 'did:plc:c']) })
  ok(parts.current?.did === 'did:plc:a' && eq(parts.others.map((e) => e.did), ['did:plc:b']) && eq(parts.signedOut.map((e) => e.did), ['did:plc:c']), 'current, the others signed in, the signed out (a flag beats a token)')
  ok(A.partitionAccounts([a, b], { activeDid: 'did:plc:a', tokens: new Set(['did:plc:b']), refused: new Set(['did:plc:b']) }).signedOut.length === 1, 'a refused token is signed out')
  ok(A.nextAccountAfter([a, b, c], 'did:plc:a', new Set(['did:plc:b', 'did:plc:c']))?.did === 'did:plc:b' && A.nextAccountAfter([a, c], 'did:plc:a', new Set(['did:plc:c'])) === null, 'who you carry on as: the newest other signed in')
  ok(A.lastHereWords(t0, t0) === 'here today' && A.lastHereWords(t0 - DAY, t0) === 'here yesterday' && A.lastHereWords(t0 - 3 * DAY, t0) === 'here 3 days ago', 'today, yesterday, days')
  ok(A.lastHereWords(t0 - 8 * DAY, t0) === 'here a week ago' && A.lastHereWords(t0 - 40 * DAY, t0) === 'here a month ago' && A.lastHereWords(0, t0) === '', 'a week, a month; unknown says nothing')
  ok(A.accountMeta(b, t0) === '@b.test · here yesterday' && A.accountMeta({ did: 'did:plc:z' }, t0) === 'did:plc:z', 'a row’s line')
  ok(A.accountLabel(a) === '@a.test' && A.accountLabel({ did: 'did:plc:z', displayName: 'Zed' }) === 'Zed', 'a sentence names the handle, else the name')
  ok(A.accountsRowValue(1) === '' && A.accountsRowValue(2) === '2 signed in', 'the Accounts row counts only when there is more than one')
  ok(A.switchPendingWords(0, a) === '' && A.switchPendingWords(1, a) === 'One change hasn’t synced yet. It stays on this device and syncs when you’re back as @a.test.', 'one change left behind')
  ok(A.switchPendingWords(3, a) === '3 changes haven’t synced yet. They stay on this device and sync when you’re back as @a.test.', 'several')
  ok(A.switchPendingWords(1, a, 1) === 'One change hasn’t synced yet. This device can’t keep it, and coming back as @a.test won’t bring it back.', 'one the browser wouldn’t store')
  ok(A.switchPendingWords(3, a, 1) === '2 changes haven’t synced yet. They stay on this device and sync when you’re back as @a.test. This device can’t keep one more, and coming back as @a.test won’t bring it back.', 'and one of several')
  ok(A.pendingWords(2, 2, { back: 'reloading' }) === '2 changes haven’t synced yet. This device can’t keep them, and reloading won’t bring them back.', 'a page that has to be opened again')
  ok(A.carryOnWords(b) === 'You’ll carry on as @b.test.' && A.carryOnWords(null) === '', 'signing out with another here')
})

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
async function bundleOAuthClient(file = 'oauth-client-backend.js') {
  const out = await esbuild.build({
    entryPoints: [path.join(ROOT, file)],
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
    const { BackendOAuthClient, isSignInReturn } = await bundleOAuthClient()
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
      ok(isSignInReturn('?session=EVIL&did=did:plc:evil&x=1') === false && isSignInReturn('?session=EVIL&did=did:plc:evil&signin=made-up') === false, 'nor is it a sign-in on its way back (the boot screen stays a visitor’s)')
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
      // What the boot screen asks as the page loads (hooks/useAuth.js#signingIn): it only looks.
      ok(isSignInReturn(back.search) === true, 'isSignInReturn: back from a sign-in this browser started, with its session')
      ok(String(local.getItem('tracker-backend-signin')).includes(nonce), 'and the nonce is still there for initialize() to spend')
      ok(isSignInReturn(`?signin=${nonce}`) === false && isSignInReturn(`?signin=${nonce}&error=access_denied`) === false, 'not one that came back with no session')
      ok(isSignInReturn('') === false && isSignInReturn('?tab=1') === false, 'nor any other address')
      r = await new BackendOAuthClient().initialize()
      ok(r.authenticated && r.session.did === 'did:plc:alice' && asked[0]?.bearer === 'T1', 'back with its nonce: signed in')
      ok(isSignInReturn(back.search) === false, 'isSignInReturn: not once the nonce is spent')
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

  await group('auth · several accounts on one device (P9.1)', async () => {
    const { BackendOAuthClient } = await bundleOAuthClient()
    // A storage that walks like localStorage: _tokenDids reads key(i) and length.
    const m = new Map()
    const local = {
      getItem: (k) => (m.has(k) ? m.get(k) : null),
      setItem: (k, v) => m.set(k, String(v)),
      removeItem: (k) => m.delete(k),
      key: (i) => [...m.keys()][i] ?? null,
      get length() {
        return m.size
      },
    }
    const saved = {}
    for (const k of ['window', 'localStorage', 'sessionStorage', 'fetch']) saved[k] = Object.getOwnPropertyDescriptor(globalThis, k)
    const put = (k, v) => Object.defineProperty(globalThis, k, { value: v, configurable: true, writable: true })
    put('window', { location: { origin: 'https://app.test', href: 'https://app.test/settings', pathname: '/settings' }, history: { replaceState: () => {} } })
    put('localStorage', local)
    put('sessionStorage', { getItem: () => null, setItem: () => {}, removeItem: () => {} })
    // The backend's answer per token; a function throws (no network).
    const people = { TA: 'did:plc:a', TB: 'did:plc:b', TD: 'did:plc:d', TR: 'did:plc:r' }
    let answer = (token) => {
      const did = people[token]
      if (token === 'TR') return { status: 200, body: { authenticated: true, oauthSessionMissing: true, user: { did, handle: 'r.test' } } }
      return did && token !== 'TD' ? { status: 200, body: { authenticated: true, user: { did, handle: `${did.slice(8)}.test`, displayName: did.slice(8).toUpperCase() } } } : { status: 401, body: { authenticated: false } }
    }
    const asked = []
    put('fetch', async (url, init) => {
      const bearer = String(init?.headers?.Authorization || '').replace(/^Bearer /, '')
      asked.push({ path: new URL(String(url)).pathname, bearer, method: init?.method || 'GET' })
      const a = answer(bearer)
      if (a instanceof Error) throw a
      return { ok: a.status < 400, status: a.status, json: async () => a.body }
    })
    const ACCOUNTS = 'tracker-accounts'
    const list = () => JSON.parse(local.getItem(ACCOUNTS) || '[]')
    const entry = (did) => list().find((e) => e.did === did)
    const tok = (did, t) => local.setItem(`tracker-backend-session-${did}`, t)
    const has = (did) => local.getItem(`tracker-backend-session-${did}`) != null
    const active = () => local.getItem('tracker-backend-did')
    const day = 86400000
    const reset = () => {
      m.clear()
      asked.length = 0
      // A, signed in and the app's; B, signed in here too; C, signed out.
      local.setItem('tracker-backend-did', 'did:plc:a')
      tok('did:plc:a', 'TA')
      tok('did:plc:b', 'TB')
      local.setItem(ACCOUNTS, JSON.stringify([
        { did: 'did:plc:a', handle: 'a.test', lastUsed: Date.now() - day },
        { did: 'did:plc:b', handle: 'b.test', lastUsed: Date.now() - 2 * day },
        { did: 'did:plc:c', handle: 'c.test', lastUsed: Date.now() - 9 * day, signedOut: true },
      ]))
    }
    const boot = async () => {
      const c = new BackendOAuthClient()
      await c.initialize()
      asked.length = 0
      return c
    }
    try {
      reset()
      let c = await boot()
      ok(c.isAuthenticated?.() !== false && c.userDid === 'did:plc:a', 'the app is in A')
      ok(entry('did:plc:a').lastUsed > Date.now() - 5000 && entry('did:plc:a').displayName === 'A', 'signing in remembers it, now, with its name')
      let accs = c.accounts()
      const flags = Object.fromEntries(accs.map((e) => [e.did.slice(8), `${e.active ? 'active' : ''}${e.signedIn ? 'in' : 'out'}`]))
      ok(eq(flags, { a: 'activein', b: 'in', c: 'out' }), `A the app’s, B signed in here, C signed out (${JSON.stringify(flags)})`)
      ok(accs.every((e) => !('token' in e)) && !local.getItem(ACCOUNTS).includes('TB'), 'the list never holds a token')
      ok(c.nextAccount()?.did === 'did:plc:b', 'signing out of A would carry on as B')

      // A token from before the list (a second sign-in used to leave it): listed.
      tok('did:plc:old', 'TOLD')
      local.setItem('tracker-backend-profile-did:plc:old', JSON.stringify({ session: { did: 'did:plc:old', handle: 'old.test' } }))
      const old = c.accounts().find((e) => e.did === 'did:plc:old')
      ok(old?.signedIn && old.handle === 'old.test', 'a token with no entry is listed, from its cached profile')
      local.removeItem('tracker-backend-session-did:plc:old')
      local.removeItem('tracker-backend-profile-did:plc:old')

      // Switching asks the backend about that token, then moves the pointer.
      let seen = 0
      const off = c.onAccountsChange(() => seen++)
      let r = await c.switchTo('did:plc:b')
      ok(r.ok && !r.offline && active() === 'did:plc:b' && asked[0]?.bearer === 'TB', 'a switch asks about B’s token and moves the pointer')
      ok(entry('did:plc:b').lastUsed > Date.now() - 5000 && seen > 0, 'B is used now, and the list says so')
      off()
      local.setItem('tracker-backend-did', 'did:plc:a')

      // No answer: it moves anyway, to launch offline on B's snapshot.
      const real = answer
      answer = () => new Error('offline')
      r = await c.switchTo('did:plc:b')
      ok(r.ok && r.offline && active() === 'did:plc:b' && has('did:plc:b'), 'no network: it moves, offline, the token kept')
      local.setItem('tracker-backend-did', 'did:plc:a')
      answer = () => ({ status: 503, body: {} })
      r = await c.switchTo('did:plc:b')
      ok(r.ok && r.offline && active() === 'did:plc:b', 'a backend that is down reads as no answer')
      local.setItem('tracker-backend-did', 'did:plc:a')
      answer = (t) => (t === 'TB' ? { status: 401, body: { authenticated: false } } : { status: 200, body: { authenticated: true, user: { did: 'did:plc:a' } } })
      r = await c.switchTo('did:plc:b')
      ok(!r.ok && r.reason === 'signed-out' && active() === 'did:plc:a' && !has('did:plc:b') && entry('did:plc:b').signedOut, 'a session that ended: it stays, the token goes, B is signed out')

      // The grant behind a good token is gone: sign in at its host.
      reset()
      c = await boot()
      tok('did:plc:r', 'TR')
      answer = (t) => (t === 'TR' ? { status: 200, body: { authenticated: true, oauthSessionMissing: true, user: { did: 'did:plc:r', handle: 'r.test' } } } : { status: 200, body: { authenticated: true, user: { did: people[t] } } })
      r = await c.switchTo('did:plc:r')
      ok(!r.ok && r.reason === 'reauth' && active() === 'did:plc:a' && has('did:plc:r'), 'a grant that’s gone: reauth, the pointer stays')
      r = await c.switchTo('did:plc:nobody')
      ok(!r.ok && r.reason === 'signed-out', 'no token for it: signed out')

      // checkAccounts asks about every other token.
      reset()
      answer = real
      c = await boot()
      tok('did:plc:d', 'TD')
      local.setItem(ACCOUNTS, JSON.stringify([...list(), { did: 'did:plc:d', handle: 'd.test', lastUsed: 5 }]))
      const bUsed = entry('did:plc:b').lastUsed
      accs = await c.checkAccounts()
      ok(eq(asked.map((x) => x.bearer).sort(), ['TB', 'TD']), `it asks about B and D, never A’s own (${asked.map((x) => x.bearer)})`)
      ok(!has('did:plc:d') && entry('did:plc:d')?.signedOut && accs.find((e) => e.did === 'did:plc:d').signedIn === false, 'D, refused: its token goes, it stays listed signed out')
      ok(has('did:plc:b') && entry('did:plc:b').displayName === 'B' && entry('did:plc:b').lastUsed === bUsed, 'B, still good: a fresher name, its last use unchanged')

      // Signing out of another account: its token, not the pointer.
      asked.length = 0
      await c.signOutAccount('did:plc:b')
      ok(asked[0]?.path === '/oauth/logout' && asked[0].bearer === 'TB', 'B’s session ends on the backend with B’s own token')
      ok(!has('did:plc:b') && entry('did:plc:b').signedOut && active() === 'did:plc:a' && has('did:plc:a'), 'B is signed out and listed; the app stays in A')
      await c.signOutAccount('did:plc:a')
      ok(has('did:plc:a') && active() === 'did:plc:a', 'the account you’re in never signs out here')

      // Forget: only one that is signed out.
      ok(c.forgetAccount('did:plc:b') === true && !entry('did:plc:b'), 'a signed-out one is forgotten')
      ok(c.forgetAccount('did:plc:a') === false && entry('did:plc:a'), 'the account you’re in is kept')
      tok('did:plc:e', 'TE')
      local.setItem(ACCOUNTS, JSON.stringify([...list(), { did: 'did:plc:e', lastUsed: 1 }]))
      ok(c.forgetAccount('did:plc:e') === false && entry('did:plc:e'), 'one still signed in is kept')
      local.removeItem('tracker-backend-session-did:plc:e')

      // updateProfiles: fresher faces, kept signed out.
      c.updateProfiles({ 'did:plc:c': { handle: 'c2.test', avatar: 'https://cdn/c' } })
      ok(entry('did:plc:c').handle === 'c2.test' && entry('did:plc:c').avatar === 'https://cdn/c' && entry('did:plc:c').signedOut, 'a signed-out face refreshed')

      // Signing out of the app's account carries on as another signed in here.
      reset()
      c = await boot()
      r = await c.signOut()
      ok(r.next === 'did:plc:b' && active() === 'did:plc:b' && !has('did:plc:a') && has('did:plc:b'), 'sign out of A: the pointer moves to B, A’s token goes')
      ok(entry('did:plc:a')?.signedOut === true, 'A stays listed, signed out, a press from signing back in')
      c = await boot()
      ok(c.userDid === 'did:plc:b', 'the reload is in B')
      r = await c.signOut()
      ok(r.next === null && active() === null && entry('did:plc:b')?.signedOut, 'the last one out: no pointer, still listed')
      ok(c.accounts().every((e) => !e.signedIn), 'nobody is signed in here')

      // A launch whose token the backend refuses: listed as signed out.
      reset()
      answer = (t) => (t === 'TA' ? { status: 401, body: { authenticated: false } } : real(t))
      c = new BackendOAuthClient()
      r = await c.initialize()
      ok(!r.authenticated && entry('did:plc:a')?.signedOut && !has('did:plc:a'), 'a refused session at launch stays listed, signed out')
      ok(c.accounts().find((e) => e.did === 'did:plc:a')?.active === false, 'and is not the account you’re in (the client keeps its DID, not its session)')
      ok(c.forgetAccount('did:plc:a') === true && !entry('did:plc:a'), 'so Welcome back can forget it')
    } finally {
      for (const [k, d] of Object.entries(saved)) {
        if (d) Object.defineProperty(globalThis, k, d)
        else delete globalThis[k]
      }
    }
  })

  await group('auth · a launch on the saved session, its check still out', async () => {
    const { BackendOAuthClient } = await bundleOAuthClient()
    const m = new Map()
    const local = { getItem: (k) => (m.has(k) ? m.get(k) : null), setItem: (k, v) => m.set(k, String(v)), removeItem: (k) => m.delete(k), key: (i) => [...m.keys()][i] ?? null, get length() { return m.size } }
    const saved = {}
    for (const k of ['window', 'document', 'localStorage', 'sessionStorage', 'fetch', 'navigator']) saved[k] = Object.getOwnPropertyDescriptor(globalThis, k)
    const put = (k, v) => Object.defineProperty(globalThis, k, { value: v, configurable: true, writable: true })
    const at = (search = '') => put('window', { location: { origin: 'https://app.test', href: `https://app.test/trackers${search}`, pathname: '/trackers' }, history: { replaceState: () => {} } })
    put('localStorage', local)
    put('sessionStorage', { getItem: () => null, setItem: () => {}, removeItem: () => {} })
    const A = 'did:plc:a'
    const HOST = 'https://pds.test'
    const PROFILE = `tracker-backend-profile-${A}`
    const TOKEN = `tracker-backend-session-${A}`
    const good = { authenticated: true, user: { did: A, handle: 'a.test', displayName: 'A', avatar: null }, pds: HOST, capabilities: { terms: true, spaces: true }, terms: { accepted: 3 }, grants: null, email: null }
    const refused = (code = 'FRONTEND_SESSION_INVALID') => ({ status: 401, body: { success: false, authenticated: false, code } })
    // Every request, in order; the session's are answered by hand.
    let asked = []
    let out = []
    put('fetch', (url, init) => {
      const u = new URL(String(url))
      asked.push(`${u.host === 'pds.test' ? 'host ' : ''}${u.pathname.split('/').pop()}${init?.headers?.Authorization ? ` ${init.headers.Authorization.slice(7)}` : ''}`)
      const res = (status, body) => ({ ok: status < 400, status, headers: { get: () => 'application/json' }, json: async () => body, text: async () => JSON.stringify(body) })
      if (u.pathname === '/oauth/session') return new Promise((yes, no) => out.push((a) => (a instanceof Error ? no(a) : yes(res(a.status || 200, a.status ? a.body : a)))))
      if (u.host === 'pds.test') return Promise.resolve(res(200, { records: [] }))
      return Promise.resolve(res(200, { success: true, data: { records: [] } }))
    })
    const tick = async (n = 12) => {
      for (let i = 0; i < n; i++) await new Promise((r) => setImmediate(r))
    }
    let confirmed = {} // the profile as the client itself keeps it
    const keep = (over = {}) => local.setItem(PROFILE, JSON.stringify({ ...confirmed, ...over }))
    const fresh = (over) => {
      m.clear()
      asked = []
      out = []
      at()
      local.setItem('tracker-backend-did', A)
      local.setItem(TOKEN, 'T1')
      keep(over)
      const c = new BackendOAuthClient()
      c.told = 0
      c.onChange(() => c.told++)
      return c
    }
    const open = async (over) => {
      const c = fresh(over)
      const r = await c.initialize({ ahead: async () => true })
      return { c, r }
    }
    const list = (c, collection = 'app.ethogram.number') => c.agent.com.atproto.repo.listRecords({ repo: A, collection })
    const end = (p) => p.then((v) => ({ v }), (e) => ({ e }))
    try {
      let c = fresh()
      const first = c.initialize()
      out.shift()(good)
      await first
      confirmed = JSON.parse(local.getItem(PROFILE))
      // A good answer: nothing was sent before it, and nothing is said of it.
      let given = null
      c = fresh()
      const went = await c.initialize({ ahead: async (did, prof) => ((given = [did, prof.terms.accepted]), true) })
      ok(went.authenticated && !went.offline && eq(given, [A, 3]), 'open before the answer, as the one it says')
      ok(c.session.handle === 'a.test' && c.capabilities.spaces === true && c.termsAtLaunch === 3 && c.pds === null && !c.offline && !c.needsSignIn, 'on what the last answer said, but for the host')
      ok(eq(asked, ['session T1']) && c.settled() instanceof Promise, 'asked once, and not settled')
      const { session } = c
      const calls = [list(c), c.agent.ownReads().com.atproto.repo.listRecords({ repo: A, collection: 'app.ethogram.list' }), c.readSpace('at:space/x', []), c.askSession(), c.agent.com.atproto.repo.putRecord({ repo: A, collection: 'app.ethogram.number', rkey: 'x', record: {} }), c.agent.uploadBlob(new Uint8Array(1), { encoding: 'image/png' })].map(end)
      const again = c.revalidate()
      await tick()
      ok(eq(asked, ['session T1']), `nothing with the token leaves before it, and a second question joins the first (${asked})`)
      out.shift()(good)
      await c.settled()
      ok(c.settled() === null && c.pds === HOST && c.session === session, 'answered: the host is known, and the session is the same object')
      ok(c.told === 0, 'and nobody is told of anything')
      await tick()
      out.splice(0).forEach((f) => f(good)) // askSession's own
      await Promise.all([...calls, again])
      ok(asked.includes('host com.atproto.repo.listRecords') && asked.filter((x) => x.startsWith('proxy')).length === 2, `then they go, an own read to the host (${asked})`)

      // Support's two forms, which the page leaves for.
      const support = await bundleOAuthClient('src/services/supporterService.js')
      const posted = []
      put('document', { createElement: () => ({ inputs: {}, appendChild(i) { this.inputs[i.name] = i.value }, submit() { posted.push(`${new URL(this.action).pathname.split('/').pop()} ${this.inputs.session_token}`) } }), body: { appendChild: () => {} } }) // prettier-ignore
      for (const [a, sent] of [[good, ['create-checkout-session T1', 'create-portal-session T1']], [refused(), []]]) {
        ;({ c } = await open())
        posted.length = 0
        const forms = [() => support.startCheckout(c, 'monthly'), () => support.openBillingPortal(c)].map((f) => end(Promise.resolve().then(f)))
        await tick()
        ok(!posted.length, 'neither leaves before the answer')
        out.shift()(a)
        const errors = (await Promise.all(forms)).filter((f) => f.e).length
        ok(eq(posted, sent) && errors === 2 - sent.length, `${sent.length ? 'then both do' : 'nor ever, for a session that is over'} (${posted})`)
        if (!sent.length) ok((await end(support.startCheckout(c, 'monthly'))).e && !posted.length, 'pressed again, either')
      }

      // One that says something new lands as it does on a running page.
      ;({ c } = await open())
      out.shift()({ ...good, user: { ...good.user, handle: 'new.test' }, capabilities: { terms: true, spaces: false }, terms: { accepted: 1 } })
      ok((await c.settled()) === true && c.session.handle === 'new.test' && c.capabilities.spaces === false && c.told === 1, 'a new name, or what this server offers: said once')
      ok(c.termsAtLaunch === 3 && JSON.parse(local.getItem(PROFILE)).terms.accepted === 1, 'terms due after all aren’t asked for now, and are in the profile for the next launch')

      // Waiting as before, when it must.
      const waits = async (c2, opts) => {
        let back = null
        const p = c2.initialize(opts).then((r) => (back = r))
        await tick()
        const waited = back === null
        out.shift()(good)
        await p
        return waited && back.authenticated && c2.settled() === null && c2.pds === HOST
      }
      ok(await waits(fresh(), undefined), 'nobody to say it may: it waits')
      ok(await waits(fresh(), { ahead: async () => false }), 'told it may not: it waits')
      ok(await waits(fresh(), { ahead: () => Promise.reject(new Error('x')) }), 'no telling: it waits')
      ok(await waits(fresh(), { ahead: () => new Promise(() => {}) }), 'the answer first: taken as it always was')
      const never = async () => ok(false, 'never asked')
      ok(await waits(fresh({ ended: true }), { ahead: never }), 'a session known to be over waits')
      ok(await waits(fresh({ session: { did: 'did:plc:b' } }), { ahead: never }), 'and a profile of someone else’s')
      c = fresh()
      local.removeItem(PROFILE)
      ok(await waits(c, { ahead: never }), 'and none at all')
      c = fresh()
      at('?session=Z&did=did:plc:z')
      ok(await waits(c, { ahead: never }), 'and anything of a sign-in on the address')
      c = fresh()
      put('navigator', { onLine: false })
      const off = await c.initialize({ ahead: never })
      ok(off.offline && c.settled() === null && !asked.length, 'offline is offline')
      Object.defineProperty(globalThis, 'navigator', saved.navigator)

      // Over.
      ;({ c } = await open())
      let waiting = [end(list(c)), end(c.agent.ownReads().com.atproto.repo.getRecord({ repo: A, collection: 'x.y', rkey: 'self' }))]
      out.shift()(refused())
      ok((await c.settled()) === false && c.needsSignIn && c.signInReason === 'expired' && !c.offline && c.told === 1 && c.session.did === A, 'a session that is over: the page keeps its account, and asks to sign in')
      const [x, y] = await Promise.all(waiting)
      ok(x.e?.code === 'FRONTEND_SESSION_INVALID' && x.e.status === 401 && y.e?.code === 'FRONTEND_SESSION_INVALID' && eq(asked, ['session T1']), 'what waited is refused without being sent')
      ok(JSON.parse(local.getItem(PROFILE)).ended === true && local.getItem(TOKEN) === 'T1', 'the next launch is told to wait for its answer')
      const next = new BackendOAuthClient()
      const p2 = next.initialize({ ahead: never })
      out.shift()(refused())
      const shown = await p2
      ok(!shown.authenticated && !local.getItem(TOKEN), 'and shows the sign-in, as it always did')
      ;({ c } = await open())
      out.shift()({ ...good, user: { did: 'did:plc:b', handle: 'b.test' } })
      ok((await c.settled()) === false && c.session.did === A && c.signInReason === 'expired' && JSON.parse(local.getItem(PROFILE)).session.did === A, 'a token that turns out to be someone else’s is no session of this account')

      // No answer.
      for (const [what, a] of [['a 503', { status: 503, body: {} }], ['no network', new TypeError('Failed to fetch')], ['a page that isn’t the answer', { status: 200, body: {} }]]) {
        ;({ c } = await open())
        waiting = end(list(c))
        await tick()
        ok(!c.offline && c.told === 0, `${what}: nothing is said while it is out`)
        out.shift()(a)
        ok((await c.settled()) === true && c.offline && !c.needsSignIn && c.told === 1, `${what}: as a launch with no answer`)
        ok(!(await waiting).e && !JSON.parse(local.getItem(PROFILE)).ended, `${what}: and calls go`)
        out.splice(0).forEach((f) => f(good))
        await tick()
      }

      // Another tab signed in to this account again meanwhile.
      ;({ c } = await open())
      waiting = end(list(c))
      local.setItem(TOKEN, 'T2')
      out.shift()(refused())
      await tick()
      ok(c.settled() && eq(asked, ['session T1', 'session T2']), 'a token another tab put there is asked about')
      out.shift()(good)
      ok((await c.settled()) === true && !c.needsSignIn && c.pds === HOST, 'and is the session')
      await waiting
      ok(asked.at(-1) === 'proxy T2', 'what waited goes with it')

      // Deleted on another device, and signed out here, in the gap.
      ;({ c } = await open())
      const told = []
      c.onDataDeleted(async (did) => (told.push(did), c.eraseAccount(did)))
      waiting = end(list(c))
      out.shift()(refused('DATA_DELETED'))
      ok((await c.settled()) === false && eq(told, [A]) && /Not authenticated/.test((await waiting).e?.message) && !c.needsSignIn && eq(asked, ['session T1']), 'deleted elsewhere: this device hears it, and what waited never goes')
      ok(local.getItem(PROFILE) === null, 'nothing of it is put back')
      for (const a of [good, refused(), new Error('down')]) {
        ;({ c } = await open())
        waiting = end(list(c))
        const gone = c.settled()
        c.eraseAccount(A)
        out.shift()(a)
        ok((await gone) === false && c.settled() === null && /Not authenticated/.test((await waiting).e?.message) && !c.session && local.getItem(PROFILE) === null && !c.offline && !c.needsSignIn, 'gone from here before the answer: it changes nothing')
      }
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

{
  // A fake ServiceWorkerContainer, registration and worker: just the events
  // and fields the gate reads.
  class Target {
    constructor() {
      this.l = {}
    }
    addEventListener(t, f) {
      ;(this.l[t] ||= new Set()).add(f)
    }
    removeEventListener(t, f) {
      this.l[t]?.delete(f)
    }
    emit(t) {
      for (const f of [...(this.l[t] || [])]) f()
    }
    count(t) {
      return this.l[t]?.size || 0
    }
  }
  class Worker extends Target {
    constructor(state = 'installing') {
      super()
      this.state = state
    }
    to(state) {
      this.state = state
      this.emit('statechange')
    }
  }
  class Reg extends Target {
    constructor() {
      super()
      this.installing = null
      this.waiting = null
      this.updates = 0
      this.onUpdate = async () => {}
    }
    update() {
      this.updates++
      return this.onUpdate()
    }
    arrive(w = new Worker()) {
      this.installing = w
      this.emit('updatefound')
      return w
    }
  }
  class Container extends Target {
    constructor() {
      super()
      this.controller = {}
      this.reg = new Reg()
      this.asked = 0
    }
    getRegistration() {
      this.asked++
      return Promise.resolve(this.reg)
    }
  }
  const T = updateGate.UPDATE_GATE_TIMINGS
  const real = { ...T }
  Object.assign(T, { CHECK_MS: 40, FOUND_GRACE_MS: 10, INSTALL_MS: 120, FINISH_MS: 60, ANNOUNCE_MS: 40 })
  const wait = (ms) => new Promise((r) => setTimeout(r, ms))
  const memory = () => {
    const m = new Map()
    return { getItem: (k) => (m.has(k) ? m.get(k) : null), setItem: (k, v) => m.set(k, String(v)), removeItem: (k) => m.delete(k), m }
  }
  // A fresh gate over `sw`; `reloads` counts its reloads.
  const begin = (over = {}) => {
    updateGate.__resetUpdateGate()
    const run = { reloads: 0, defers: 0, changes: 0, storage: over.storage || memory() }
    updateGate.subscribeUpdateGate(() => run.changes++)
    updateGate.startUpdateGate({ search: '', online: true, storage: run.storage, reload: () => run.reloads++, defer: () => run.defers++, ...over })
    return run
  }
  const held = () => updateGate.isUpdateHeld()
  const st = () => updateGate.updateGateState()

  await group('updateGate · stands down at once', async () => {
    begin({ sw: null })
    ok(!held() && st() === 'clear', 'no service worker: clear, never held')
    let sw = new Container()
    sw.controller = null
    begin({ sw })
    ok(!held() && sw.asked === 0, 'an uncontrolled page (a first visit, a hard reload) is already the newest: clear, nothing asked')
    sw = new Container()
    begin({ sw, online: false })
    ok(!held() && sw.asked === 0, 'offline: clear')
    for (const q of ['?signin=n1&session=t&did=did:plc:me', '?error=access_denied', '?tab=1&signin=n1'])
      begin({ sw, search: q }), ok(!held() && sw.asked === 0, `the OAuth trip’s way back stands down (${q})`)
    const storage = memory()
    storage.setItem('tracker-update-reload', String(Date.now() - 10_000))
    begin({ sw, storage })
    ok(!held() && sw.asked === 0, 'within a minute of a reload it made: clear (the loop guard)')
    storage.setItem('tracker-update-reload', String(Date.now() - 120_000))
    begin({ sw, storage })
    ok(held() && st() === 'checking', 'a stale mark doesn’t stop it')
    await wait(T.CHECK_MS + T.FOUND_GRACE_MS + 30)
  })

  await group('updateGate · no update', async () => {
    let sw = new Container()
    const r = begin({ sw })
    ok(held() && st() === 'checking', 'holds the boot screen while it asks')
    await wait(T.FOUND_GRACE_MS + 30)
    ok(!held() && st() === 'clear' && sw.reg.updates === 1 && r.reloads === 0, 'clear once the check finds nothing, one forced check, no reload')
    ok(r.changes >= 2, 'subscribers hear checking and clear')

    sw = new Container()
    sw.reg.onUpdate = () => Promise.reject(new TypeError('Failed to fetch'))
    begin({ sw })
    await wait(T.FOUND_GRACE_MS + 30)
    ok(!held() && st() === 'clear', 'a check that fails (offline after all) clears')

    sw = new Container()
    sw.reg.onUpdate = () => new Promise(() => {})
    begin({ sw })
    await wait(T.CHECK_MS / 2)
    ok(held(), 'a check still out holds')
    await wait(T.CHECK_MS / 2 + T.FOUND_GRACE_MS + 30)
    ok(!held() && st() === 'clear', 'a check that never answers clears at CHECK_MS')

    sw = new Container()
    const r2 = begin({ sw })
    updateGate.startUpdateGate({ sw, search: '', online: true, reload: () => r2.reloads++ })
    await wait(T.FOUND_GRACE_MS + 30)
    updateGate.startUpdateGate({ sw, search: '', online: true, reload: () => r2.reloads++ })
    ok(sw.reg.updates === 1 && st() === 'clear', 'starts once: later calls change nothing')
  })

  await group('updateGate · index.html’s check, and the gate going on from it', async () => {
    const html = readFileSync(path.join(ROOT, 'index.html'), 'utf8')
    const head = html.slice(0, html.indexOf('</head>'))
    ok(head.includes(`<script>${updateGate.UPDATE_CHECK_SCRIPT}</script>`), 'index.html carries UPDATE_CHECK_SCRIPT verbatim, in its head')
    ok(head.indexOf(updateGate.UPDATE_CHECK_SCRIPT) < head.indexOf('ui-theme'), 'before the other scripts there')
    // What the script leaves on a page, over the same fakes.
    const early = (sw, { search = '', online = true, storage = memory() } = {}) => {
      const window = {}
      new Function('navigator', 'location', 'sessionStorage', 'window', updateGate.UPDATE_CHECK_SCRIPT)({ ...(sw ? { serviceWorker: sw } : {}), onLine: online }, { search }, storage, window)
      return window[updateGate.UPDATE_CHECK_KEY] || null
    }
    let sw = new Container()
    sw.controller = null
    ok(early(sw) === null && early(null) === null, 'no worker, or a page it didn’t answer: asks nothing')
    sw = new Container()
    ok(early(sw, { online: false }) === null, 'nor offline')
    for (const q of ['?signin=n1&session=t&did=did:plc:me', '?error=access_denied', '?tab=1&signin=n1', '?error'])
      ok(early(sw, { search: q }) === null, `nor on the OAuth trip’s way back (${q})`)
    const guarded = memory()
    guarded.setItem('tracker-update-reload', String(Date.now() - 10_000))
    ok(early(sw, { storage: guarded }) === null, 'nor within a minute of a reload the gate made')
    ok(early(sw, { storage: { getItem: () => { throw new Error('denied') } } }) === null && sw.asked === 0, 'nor where the mark can’t be read') // prettier-ignore
    guarded.setItem('tracker-update-reload', String(Date.now() - 120_000))
    ok(early(sw, { storage: guarded }) && early(sw, { search: '?ref=error&tab=session' }), 'an old mark, or those words in another param, don’t stop it')

    sw = new Container()
    let answer
    sw.reg.onUpdate = () => new Promise((r) => (answer = r))
    let e = early(sw)
    await wait(5)
    ok(sw.reg.updates === 1 && !e.done && !e.worker, 'asks at once')
    begin({ sw, early: e })
    await wait(5)
    ok(held() && sw.reg.updates === 1, 'the gate holds for that check, and asks no second one')
    answer()
    await wait(T.FOUND_GRACE_MS + 20)
    ok(st() === 'clear' && e.done > 0, 'and clears once it found nothing')

    sw = new Container()
    e = early(sw)
    await wait(T.FOUND_GRACE_MS + 15)
    begin({ sw, early: e })
    await wait(4)
    ok(st() === 'clear' && sw.reg.updates === 1, 'over, and the beat after it gone by: no more waiting')

    sw = new Container()
    sw.reg.onUpdate = () => new Promise(() => {})
    e = early(sw)
    const { CHECK_MS } = T
    T.CHECK_MS = 300 // room either way: 60 ms after the gate starts, or 310
    await wait(250)
    begin({ sw, early: e })
    await wait(180)
    ok(st() === 'clear', 'one that never answers is given CHECK_MS from when it was asked')
    T.CHECK_MS = CHECK_MS

    sw = new Container()
    sw.reg.onUpdate = () => Promise.reject(new TypeError('Failed to fetch'))
    e = early(sw)
    await wait(5)
    ok(e.done > 0, 'one that fails is over')
    begin({ sw, early: e })
    await wait(T.FOUND_GRACE_MS + 15)
    ok(st() === 'clear', 'and clears')

    // A new build found before the app's code ran: still installing, waiting,
    // between the two and in charge, in charge, or dead.
    const found = async (upTo) => {
      const sw = new Container()
      sw.reg.onUpdate = async () => void sw.reg.arrive()
      const e = early(sw)
      await wait(5)
      const w = e.worker
      upTo(w, sw)
      const r = begin({ sw, early: e })
      await wait(5)
      return { sw, w, r }
    }
    const take = (w, sw) => {
      sw.reg.installing = sw.reg.waiting = null
      w.to('activating')
      sw.controller = w
      sw.emit('controllerchange')
    }
    for (const [what, upTo] of [
      ['installing', () => {}],
      ['installed and waiting', (w, sw) => ((sw.reg.installing = null), (sw.reg.waiting = w), w.to('installed'))],
      ['activating', (w, sw) => ((sw.reg.installing = null), w.to('activating'))],
    ]) {
      const { sw, w, r } = await found(upTo)
      ok(st() === 'holding' && r.reloads === 0, `${what}: held`)
      take(w, sw)
      ok(r.reloads === 1 && st() === 'reloading' && held(), `${what}: and reloads when it takes control`)
    }
    const quick = await found(take)
    ok(quick.r.reloads === 1 && st() === 'reloading' && held() && updateGate.wantsUpdateReveal(), 'already in charge: reloads at once, the boot screen still up')
    ok(quick.r.storage.getItem('tracker-update-reload') != null && quick.r.storage.getItem('tracker-update-reveal') != null, 'with both of the reload’s marks')
    ok(quick.sw.reg.count('updatefound') === 1 && quick.w.count('statechange') === 0, 'and nothing of the gate’s left listening')
    const dead = await found((w, sw) => ((sw.reg.installing = null), w.to('redundant')))
    await wait(T.FOUND_GRACE_MS + 10)
    ok(st() === 'clear' && dead.r.reloads === 0, 'its install failed: clear, and the old build is drawn')
    updateGate.__resetUpdateGate()
  })

  await group('updateGate · a new build installs behind the boot screen', async () => {
    const sw = new Container()
    let worker = null
    sw.reg.onUpdate = async () => {
      worker = sw.reg.arrive()
    }
    const r = begin({ sw })
    await wait(5)
    ok(held() && st() === 'holding', `holds while it installs (${st()})`)
    ok(r.storage.getItem('tracker-update-reload') != null, 'the loop guard is stamped before any reload')
    worker.to('installed')
    worker.to('activating')
    ok(held() && r.reloads === 0, 'still holding while it activates')
    sw.emit('controllerchange')
    ok(r.reloads === 1 && st() === 'reloading' && held(), 'reloads when it takes control, the boot screen still up')
    sw.emit('controllerchange')
    ok(r.reloads === 1, 'once')
    ok(sw.count('controllerchange') === 0 && sw.reg.count('updatefound') === 0 && worker.count('statechange') === 0, 'its listeners are gone')
  })

  await group('updateGate · the words, once a hold has lasted', async () => {
    const said = () => updateGate.isUpdateAnnounced()
    let sw = new Container()
    sw.reg.onUpdate = () => new Promise(() => {})
    const check = T.CHECK_MS
    T.CHECK_MS = T.ANNOUNCE_MS * 4
    begin({ sw })
    await wait(T.ANNOUNCE_MS + 20)
    ok(updateGate.isUpdateHeld() && !said(), 'never while it only asks')
    await wait(T.CHECK_MS)
    T.CHECK_MS = check

    sw = new Container()
    let w = null
    sw.reg.onUpdate = async () => void (w = sw.reg.arrive())
    let r = begin({ sw })
    await wait(5)
    ok(st() === 'holding' && !said(), 'a hold starts without words (a quick update says nothing)')
    const before = r.changes
    await wait(T.ANNOUNCE_MS + 10)
    ok(said() && r.changes > before, 'after ANNOUNCE_MS it says so, and subscribers hear it')
    w.to('activated')
    sw.emit('controllerchange')
    ok(said() && r.reloads === 1, 'it keeps saying so through the reload')

    sw = new Container()
    sw.reg.onUpdate = async () => void (w = sw.reg.arrive())
    r = begin({ sw })
    await wait(5)
    w.to('installed')
    w.to('activated')
    sw.emit('controllerchange')
    ok(r.reloads === 1 && !said(), 'a quick reload has no words yet')
    await wait(T.ANNOUNCE_MS + 10)
    ok(said(), 'but one still on its way when the clock runs out says so (the reload waits on the worker activating)')

    sw = new Container()
    sw.reg.onUpdate = async () => void (w = sw.reg.arrive())
    r = begin({ sw })
    await wait(5)
    w.to('redundant')
    await wait(T.ANNOUNCE_MS + 10)
    ok(r.reloads === 0 && !said(), 'a hold that gives up first never says it')

    sw = new Container()
    sw.reg.onUpdate = async () => void (w = sw.reg.arrive())
    r = begin({ sw })
    await wait(T.ANNOUNCE_MS + 10)
    ok(said(), 'saying so')
    w.to('redundant')
    ok(!said() && st() === 'clear', 'a hold that gives up (the old build is drawn) stops saying so')
  })

  await group('updateGate · its update() queued behind the browser’s own check', async () => {
    // update() resolves only once the browser's install has finished; the
    // hold (and its words' clock) starts when the worker arrives.
    const sw = new Container()
    const check = T.CHECK_MS
    T.CHECK_MS = 400
    sw.reg.onUpdate = () => new Promise((r) => setTimeout(r, 300))
    begin({ sw })
    setTimeout(() => sw.reg.arrive(), 10)
    await wait(40)
    ok(st() === 'holding', `holding as soon as the worker arrives, not when update() answers (${st()})`)
    await wait(T.ANNOUNCE_MS + 10)
    ok(updateGate.isUpdateAnnounced(), 'and its words come ANNOUNCE_MS after that')
    T.CHECK_MS = check
    updateGate.__resetUpdateGate()
    await wait(300)
  })

  await group('updateGate · a worker the browser was already installing', async () => {
    const sw = new Container()
    const worker = new Worker('installing')
    sw.reg.installing = worker
    const r = begin({ sw })
    await wait(5)
    ok(st() === 'holding' && sw.reg.updates === 0, 'holds without asking again')
    worker.to('activated')
    sw.emit('controllerchange')
    ok(r.reloads === 1, 'and reloads when it takes control')
  })

  await group('updateGate · fails open', async () => {
    let sw = new Container()
    sw.reg.onUpdate = async () => void sw.reg.arrive()
    let r = begin({ sw })
    await wait(T.INSTALL_MS + 30)
    ok(!held() && st() === 'clear' && r.reloads === 0, 'a download past INSTALL_MS: clear, the old build is drawn')
    ok(r.storage.getItem('tracker-update-reload') == null, 'and the loop guard is taken back, so the next launch gates it')
    ok(r.defers === 1, 'and that update, still downloading, is left to wait for a calm moment')

    sw = new Container()
    let w = null
    sw.reg.onUpdate = async () => void (w = sw.reg.arrive())
    r = begin({ sw })
    await wait(5)
    w.to('redundant')
    ok(!held() && r.reloads === 0, 'an install that fails (redundant): clear at once')
    ok(r.defers === 0, 'nothing left to defer')

    sw = new Container()
    sw.reg.onUpdate = async () => void (w = sw.reg.arrive())
    r = begin({ sw })
    await wait(T.INSTALL_MS - 30)
    w.to('installed')
    await wait(50)
    ok(held(), 'once downloaded, the install budget no longer applies')
    w.to('activated')
    await wait(T.FINISH_MS)
    ok(r.reloads === 1 && r.defers === 0, 'activated without claiming the page: reload anyway at FINISH_MS')

    sw = new Container()
    sw.reg.onUpdate = async () => void (w = sw.reg.arrive())
    r = begin({ sw })
    await wait(5)
    w.to('installed')
    await wait(T.FINISH_MS + 20)
    ok(!held() && r.reloads === 0 && r.defers === 1, 'installed but never activating: clear at FINISH_MS, the update deferred')
  })

  await group('updateGate · a late worker, and the seal', async () => {
    let sw = new Container()
    let r = begin({ sw })
    await wait(T.FOUND_GRACE_MS + 30)
    ok(st() === 'clear' && sw.reg.count('updatefound') === 1, 'after an empty check it keeps watching')
    const w = sw.reg.arrive()
    ok(st() === 'holding' && held(), 'a worker arriving before the app is drawn holds the boot screen again')
    w.to('activated')
    sw.emit('controllerchange')
    ok(r.reloads === 1, 'and reloads behind it')

    sw = new Container()
    r = begin({ sw })
    await wait(T.FOUND_GRACE_MS + 30)
    updateGate.sealUpdateGate()
    ok(sw.reg.count('updatefound') === 0, 'sealed: the watcher is gone')
    sw.reg.arrive()
    ok(st() === 'clear' && !held() && r.reloads === 0, 'a worker after the app is drawn never brings the boot screen back')

    sw = new Container()
    sw.reg.onUpdate = async () => {
      sw.reg.installing = new Worker()
    }
    r = begin({ sw })
    await wait(5)
    ok(st() === 'holding', 'a worker found without updatefound still holds')
  })

  await group('updateGate · the reload’s mark, and the build it loads', async () => {
    const said = () => updateGate.isUpdateAnnounced()
    const reveal = () => updateGate.wantsUpdateReveal()
    const mark = (storage) => JSON.parse(storage.getItem('tracker-update-reveal') || 'null')
    // A quick update: reloads before the words.
    let sw = new Container()
    let w = null
    sw.reg.onUpdate = async () => void (w = sw.reg.arrive())
    let r = begin({ sw })
    await wait(5)
    ok(reveal(), 'held for an update: the boot screen wants its reveal')
    w.to('activated')
    sw.emit('controllerchange')
    ok(r.reloads === 1 && mark(r.storage)?.words === false && Number.isFinite(mark(r.storage)?.at), 'the reload leaves its mark, no words yet')
    await wait(T.ANNOUNCE_MS + 10)
    ok(said() && mark(r.storage)?.words === true, 'words that come while it waits on the worker are marked too')

    // The build that reload loads, words and all.
    const storage = r.storage
    storage.setItem('tracker-update-reload', String(Date.now()))
    sw = new Container()
    r = begin({ sw, storage })
    ok(!held() && st() === 'clear' && sw.asked === 0, 'the new build stands down (the loop guard)')
    ok(said() && reveal(), 'its boot screen says "Updating the app" from the start, and wants its reveal')
    ok(storage.getItem('tracker-update-reveal') == null, 'the mark is taken: read once')
    const before = r.changes
    updateGate.sealUpdateGate()
    ok(!said() && !reveal() && r.changes > before, 'the app drawn (sealed): the words and the reveal end, and subscribers hear it')

    // A mark without words: the reveal, no words.
    storage.setItem('tracker-update-reveal', JSON.stringify({ at: Date.now(), words: false }))
    begin({ sw: new Container(), storage })
    ok(!said() && reveal(), 'a reload before the words: no words, still the reveal')

    // The carried words last CARRY_MS at most.
    const carry = T.CARRY_MS
    T.CARRY_MS = 30
    storage.setItem('tracker-update-reveal', JSON.stringify({ at: Date.now(), words: true }))
    r = begin({ sw: new Container(), storage })
    ok(said(), 'carried')
    await wait(T.CARRY_MS + 20)
    ok(!said() && reveal(), 'a boot that runs on past CARRY_MS stops saying so; the reveal stays')
    T.CARRY_MS = carry

    // Marks that don't count.
    for (const [raw, why] of [
      [JSON.stringify({ at: Date.now() - 120_000, words: true }), 'a stale mark'],
      [JSON.stringify({ at: Date.now() + 120_000, words: true }), 'one from the future'],
      ['not json', 'a garbled one'],
      [String(Date.now()), 'a bare time'],
    ]) {
      storage.setItem('tracker-update-reveal', raw)
      begin({ sw: new Container(), storage })
      ok(!said() && !reveal(), `${why}: no words, no reveal`)
    }
    ok(storage.getItem('tracker-update-reveal') == null, 'and each is taken anyway')

    // No update: nothing to reveal.
    sw = new Container()
    begin({ sw })
    await wait(T.FOUND_GRACE_MS + 30)
    ok(st() === 'clear' && !reveal(), 'a check that finds nothing wants no reveal')

    // A hold that gives up draws the old build: its reveal, without the words.
    sw = new Container()
    sw.reg.onUpdate = async () => void (w = sw.reg.arrive())
    r = begin({ sw })
    await wait(T.ANNOUNCE_MS + 10)
    w.to('redundant')
    ok(st() === 'clear' && !said() && reveal(), 'a hold that gives up: the words go, the reveal stays for the old build')
    ok(r.storage.getItem('tracker-update-reveal') == null, 'and leaves no mark')
    updateGate.sealUpdateGate()
    ok(!reveal(), 'until the app is drawn')

    // The seal is always said: the splash's own reveal ends on it.
    r = begin({ sw: new Container() })
    await wait(T.FOUND_GRACE_MS + 30)
    ok(st() === 'clear' && !updateGate.isUpdateSealed(), 'no update, the app not drawn yet: not sealed')
    let heard = r.changes
    updateGate.sealUpdateGate()
    ok(updateGate.isUpdateSealed() && r.changes === heard + 1, 'sealed with nothing to say: subscribers hear it all the same')
    heard = r.changes
    updateGate.sealUpdateGate()
    ok(r.changes === heard, 'and only once')
    updateGate.__resetUpdateGate()
    ok(!updateGate.isUpdateSealed(), 'a fresh gate is unsealed')
  })

  updateGate.__resetUpdateGate()
  Object.assign(T, real)

  await group('splash · the markup, from the mark’s one drawing', () => {
    const html = splashUi.splashHtml({ name: 'A <b> & "c"' })
    const count = (re, t = html) => (t.match(re) || []).length
    ok(html.startsWith(`<div id="${splashUi.SPLASH_ID}" class="splash" aria-hidden="true" hidden>`), 'one node, decorative, hidden until the stylesheet shows it')
    ok(html.includes('A &lt;b&gt; &amp; &quot;c&quot;') && !html.includes('<b>'), 'the name is escaped')
    ok(count(/class="splash__cell"/g) === brandMark.MARK_CELLS.length, 'every cell of the sheet is there')
    const days = brandMark.MARK_CELLS.filter((c) => c.paint !== 'cell')
    ok(splashUi.SPLASH_DAYS === days.length && count(/class="splash__day /g) === days.length, `a day for each filled cell (${days.length})`)
    const order = [...html.matchAll(/class="splash__day splash__(\w+)"[^>]*style="--n:(\d+)"/g)]
    ok(eq(order.map((m) => Number(m[2])), days.map((_, i) => i)), 'numbered in reading order, from 0')
    ok(eq(order.map((m) => m[1]), days.map((c) => c.paint)), 'each in its own paint')
    ok(html.includes(`--px:${brandMark.MARK_PIVOT[0]}px;--py:${brandMark.MARK_PIVOT[1]}px`), 'the sheets turn about the drawing’s pivot')
    ok(eq([...html.matchAll(/class="splash__sheet" style="--turn:(-?[\d.]+)deg;--k:(\d)"/g)].map((m) => [Number(m[1]), Number(m[2])]), brandMark.MARK_SHEETS.map((sh, i) => [sh.turn, i])), 'each sheet by the drawing’s turn, back to front')
    ok(html.includes(`transform="${brandMark.stackTransform()}"`), 'set on the tile as every form of the mark is')
    ok(!/#[0-9a-f]{3,8}\b/i.test(html.replace(/url\(#[\w-]+\)/g, '')) && !/\bfill=|\bstroke=|rgb\(/.test(html), 'no colour of its own: the stylesheet paints it from the tokens')
    ok(!html.includes('data-carried') && count(/<p class="splash__words" id="boot-splash-words"><\/p>/g) === 1, 'the words’ line is empty, and carries nothing unless asked')
    const markup = splash.splashMarkup()
    ok(markup.includes(`<p class="splash__name">${APP_NAME}</p>`), 'the app’s markup names the app')
    ok(markup.includes(`data-carried="${UPDATING_WORDS}"`) && UPDATING_WORDS === 'Updating the app', 'and carries the update’s words for a page that took over from one saying them')
    const two = splashUi.splashMarkSvg({ id: 'other' })
    ok(two.includes('id="other-shadow"') && two.includes('url(#other-shadow)') && !two.includes('boot-splash'), 'a second mark on a page names its own shadow')
  })

  await group('splash · index.html and the pre-paint script', () => {
    const html = readFileSync(path.join(ROOT, 'index.html'), 'utf8')
    const head = html.slice(0, html.indexOf('</head>'))
    ok(head.includes(`<script>${splash.SPLASH_PREPAINT_SCRIPT}</script>`), 'index.html carries SPLASH_PREPAINT_SCRIPT verbatim, in its head')
    const slot = '<!--BOOT_SPLASH-->'
    ok(html.split(slot).length === 2, 'and the slot, once')
    ok(html.indexOf('<div id="root"></div>') < html.indexOf(slot) && html.indexOf(slot) < html.indexOf('<script type="module"'), 'outside the root, before the app’s code')
    ok(readFileSync(path.join(ROOT, 'vite.config.js'), 'utf8').includes(`'${slot}'`), 'vite.config.js fills that slot')
    // Its copies of other modules' keys.
    const named = (file, name) => new RegExp(`const ${name} = '([^']+)'`).exec(readFileSync(path.join(ROOT, file), 'utf8'))?.[1]
    ok(named('src/hooks/useAuth.js', 'SESSION_HINT') === splash.SPLASH_HINT_KEY, 'the session hint is useAuth’s')
    ok(named('src/utils/updateGate.js', 'REVEAL_KEY') === splash.SPLASH_MARK_KEY, 'the mark is the update gate’s')
    ok(splash.SPLASH_CARRY_MS === updateGate.UPDATE_GATE_TIMINGS.LOOP_MS, 'and counts for as long as the gate’s does')

    const NOW = 1_800_000_000_000
    const store = (values, { throws = false } = {}) => {
      const m = new Map(Object.entries(values))
      return {
        m,
        getItem(k) {
          if (throws) throw new Error('denied')
          return m.has(k) ? m.get(k) : null
        },
      }
    }
    const run = ({ local = {}, session = {}, search = '', throws = false } = {}) => {
      const attrs = new Map()
      const l = store(local, { throws })
      const ss = store(session)
      const doc = { documentElement: { setAttribute: (k, v) => attrs.set(k, v) } }
      new Function('localStorage', 'sessionStorage', 'document', 'location', 'Date', splash.SPLASH_PREPAINT_SCRIPT)(l, ss, doc, { search }, { now: () => NOW })
      return { value: attrs.has(splash.SPLASH_ATTR) ? attrs.get(splash.SPLASH_ATTR) : null, attrs, session: ss }
    }
    const mark = (age, words) => ({ [splash.SPLASH_MARK_KEY]: JSON.stringify({ at: NOW - age, words }) })
    ok(run().value === 'on' && run().attrs.size === 1, 'nobody known, no update: the splash, and nothing else set')
    ok(run({ local: { [splash.SPLASH_HINT_KEY]: '1' } }).value === null, 'somebody was signed in here: none (the page’s own shape is next)')
    ok(run({ local: { [splash.SPLASH_HINT_KEY]: '1' }, session: mark(1000, true) }).value === null, 'even after an update’s reload')
    ok(run({ local: { [splash.SPLASH_HINT_KEY]: '0' } }).value === 'on', 'a hint that isn’t 1 is no hint')
    ok(run({ search: '?session=s&did=did:plc:me&signin=n' }).value === null && run({ search: '?signin=n' }).value === null, 'the way back from a sign-in: none (the app’s frame is next)')
    ok(run({ search: '?ref=signin=' }).value === 'on' && run({ search: '?resignin=1' }).value === 'on', 'only a param of that name')
    const fresh = run({ session: mark(1200, true) })
    ok(fresh.value === 'carried', 'the build an update reloaded into, the words up before: carried')
    ok(fresh.session.m.has(splash.SPLASH_MARK_KEY), 'the mark is only read: the gate takes it')
    ok(run({ session: mark(1200, false) }).value === 'on', 'a reload before the words: the splash from its start')
    ok(run({ session: mark(splash.SPLASH_CARRY_MS + 1, true) }).value === 'on' && run({ session: mark(splash.SPLASH_CARRY_MS - 1, true) }).value === 'carried', 'a mark counts for SPLASH_CARRY_MS')
    ok(run({ session: mark(-5000, true) }).value === 'on', 'one from the future doesn’t')
    ok(run({ session: mark(1200, 'yes') }).value === 'on', 'nor words that aren’t true')
    ok(run({ session: { [splash.SPLASH_MARK_KEY]: 'not json' } }).value === 'on', 'a garbled mark: the splash from its start')
    ok(run({ throws: true }).value === 'on', 'storage that throws: the splash all the same')
  })

  await group('splash · the switch', async () => {
    const saved = Object.fromEntries(['document', 'getComputedStyle'].map((k) => [k, Object.getOwnPropertyDescriptor(globalThis, k)]))
    const page = ({ present = true } = {}) => {
      const attrs = new Map()
      const words = { textContent: '', carried: true, removeAttribute: (k) => k === 'data-carried' && (words.carried = false) }
      const inner = { opacity: '1' }
      const el = { firstElementChild: inner, querySelector: () => words }
      const p = { attrs, words, inner, made: [], present }
      p.document = {
        documentElement: { hasAttribute: (k) => attrs.has(k), setAttribute: (k, v) => attrs.set(k, String(v)), removeAttribute: (k) => attrs.delete(k) },
        body: { insertAdjacentHTML: (where, html) => (p.made.push([where, html]), (p.present = true)) },
        getElementById: (id) => (!p.present ? null : id === splashUi.SPLASH_ID ? el : id === splashUi.SPLASH_WORDS_ID ? words : null),
      }
      Object.defineProperty(globalThis, 'document', { value: p.document, configurable: true, writable: true })
      Object.defineProperty(globalThis, 'getComputedStyle', { value: (node) => ({ opacity: node.opacity }), configurable: true, writable: true })
      return p
    }
    const on = (p) => p.attrs.get(splash.SPLASH_ATTR) ?? null
    const tick = () => new Promise((r) => setTimeout(r, 0))
    try {
      // A hold, and its release.
      let p = page()
      splash.__resetSplash(false)
      ok(on(p) === null && !splash.splashShowing(), 'nothing held: off')
      let release = splash.holdSplash()
      ok(on(p) === 'on' && p.made.length === 0, 'held: on, in the node the page came with')
      ok(splash.splashShowing(), 'on the page and faded in: showing')
      p.inner.opacity = '0.2'
      ok(!splash.splashShowing(), 'still inside its delay or its fade: not showing')
      p.inner.opacity = '1'
      splash.setSplashWords(UPDATING_WORDS)
      ok(p.words.textContent === UPDATING_WORDS && p.words.carried === false, 'its words written, and what the page carried dropped')
      release()
      ok(on(p) === 'on' && !splash.splashShowing(), 'released: still drawn for this task, but no longer showing')
      await tick()
      ok(on(p) === null && p.words.textContent === '', 'then off, its words cleared')
      release()
      await tick()
      ok(on(p) === null, 'a second release does nothing')

      // The boot screen giving way to a screen's fallback: one commit.
      release = splash.holdSplash()
      const next = (release(), splash.holdSplash())
      await tick()
      ok(on(p) === 'on' && splash.splashShowing(), 'a release and a hold in one task: it never left')
      const other = splash.holdSplash()
      next()
      next()
      await tick()
      ok(on(p) === 'on', 'two holders, one released twice: the other still holds')
      other()
      await tick()
      ok(on(p) === null, 'the last one out turns it off')

      // A page that came without the node.
      p = page({ present: false })
      splash.__resetSplash(false)
      release = splash.holdSplash()
      ok(p.made.length === 1 && p.made[0][0] === 'beforeend' && p.made[0][1] === splash.splashMarkup() && on(p) === 'on', 'no node on the page: made once, from the same markup')
      splash.setSplashWords('')
      ok(p.made.length === 1, 'and never twice')
      release()
      await tick()

      // The pre-paint script's hold.
      p = page()
      p.attrs.set(splash.SPLASH_ATTR, 'carried')
      splash.__resetSplash(true)
      release = splash.holdSplash()
      ok(on(p) === 'carried', 'the app’s hold over the script’s: carried stays carried')
      splash.endPrepaint()
      await tick()
      ok(on(p) === 'carried', 'the first frame drawn, the boot screen holding: still on')
      release()
      await tick()
      ok(on(p) === null, 'and off with the boot screen')

      p = page()
      p.attrs.set(splash.SPLASH_ATTR, 'on')
      splash.__resetSplash(true)
      await tick()
      ok(on(p) === 'on', 'shown by the script, the app not drawn yet: on')
      splash.endPrepaint()
      ok(on(p) === 'on', 'the first frame drew something else: off, but not inside that commit')
      await tick()
      ok(on(p) === null, 'off once it ends')
      splash.endPrepaint()
      await tick()
      ok(on(p) === null, 'ending it twice does nothing')
    } finally {
      splash.__resetSplash(false)
      for (const [k, d] of Object.entries(saved)) {
        if (d) Object.defineProperty(globalThis, k, d)
        else delete globalThis[k]
      }
    }
  })

  await group('versionService · a new worker left waiting is let in, and an update the gate gave up on waits', async () => {
    const version = await load('src/utils/versionService.js')
    const names = ['window', 'document', 'navigator', 'caches', 'setInterval', 'PerformanceObserver']
    const saved = Object.fromEntries(names.map((k) => [k, Object.getOwnPropertyDescriptor(globalThis, k)]))
    const sw = new Container()
    let reloads = 0
    const define = (k, v) => Object.defineProperty(globalThis, k, { value: v, configurable: true, writable: true })
    try {
      define('navigator', { serviceWorker: Object.assign(sw, { ready: Promise.resolve(sw.reg) }) })
      define('document', new Target())
      define('window', Object.assign(new Target(), { location: { reload: () => reloads++ } }))
      define('setInterval', () => 0)
      // What the page's requests look like to it: answered every 2 ms until stopped.
      const watching = new Set()
      define('PerformanceObserver', class {
        constructor(fn) {
          this.fn = fn
        }
        observe({ type }) {
          if (type === 'resource') watching.add(this)
        }
        disconnect() {
          watching.delete(this)
        }
      })
      const requests = () => {
        let on = true
        const answer = () => {
          if (!on) return
          watching.forEach((o) => o.fn())
          setTimeout(answer, 2)
        }
        answer()
        return () => (on = false)
      }
      const L = version.LET_IN_TIMINGS
      const L0 = { ...L }
      Object.assign(L, { LOOK_MS: 10, QUIET: 5, LOOKS: 100 })
      const asked = []
      const worker = (state) => Object.assign(new Worker(state), { postMessage: (m) => asked.push(m.type) })
      version.init()
      await wait(0)
      // One that gets in by itself is asked nothing.
      let w = sw.reg.arrive(worker())
      await wait(100)
      ok(asked.length === 0, 'a new worker still installing is asked nothing')
      w.to('installed')
      w.to('activating')
      await wait(100)
      ok(asked.length === 0 && !watching.size, 'nor one that takes over by itself')
      // One left waiting is asked once, when the page's requests have stopped: an
      // ask at half a second comes while a launch is still reading.
      w = sw.reg.arrive(worker())
      let stop = requests()
      w.to('installed')
      await wait(700)
      ok(asked.length === 0, 'one left waiting is not asked while requests come back')
      stop()
      for (let i = 0; i < 50 && !asked.length; i++) await wait(20)
      ok(asked.length === 1 && asked[0] === 'SKIP_WAITING', 'and is asked to take over once they have stopped for a moment')
      await wait(700)
      ok(asked.length === 1 && !watching.size, 'once: another ask would do nothing')
      // Requests that never stop, and a browser that can't say.
      w = sw.reg.arrive(worker())
      stop = requests()
      w.to('installed')
      for (let i = 0; i < 200 && asked.length < 2; i++) await wait(20)
      ok(asked.length === 2, 'a page that never stops asks all the same, later')
      stop()
      define('PerformanceObserver', undefined)
      w = sw.reg.arrive(worker())
      w.to('installed')
      for (let i = 0; i < 50 && asked.length < 3; i++) await wait(20)
      ok(asked.length === 3, 'and so does one in a browser that can’t watch them')
      // One that failed: the kept pictures make way where it was for want of room.
      let pictures = true
      let full = false
      define('caches', {
        has: async () => pictures,
        open: async () => ({ keys: async () => [], delete: async () => true, put: async () => { if (full) throw new DOMException('no room', 'QuotaExceededError') } }), // prettier-ignore
        delete: async () => ((pictures = false), true),
      })
      w = sw.reg.arrive(worker())
      w.to('redundant')
      await wait(20)
      ok(pictures, 'an install that failed with room to spare leaves the kept pictures')
      full = true
      w = sw.reg.arrive(worker())
      w.to('installed')
      w.to('redundant')
      await wait(20)
      ok(pictures, 'and so does one in place, as the next takes over from it')
      w = sw.reg.arrive(worker())
      w.to('redundant')
      await wait(20)
      ok(!pictures, 'one with no room has them go, for the next try')
      asked.length = 3
      // One an earlier page left waiting.
      const next = new Container()
      next.reg.waiting = worker('installed')
      define('navigator', { serviceWorker: Object.assign(next, { ready: Promise.resolve(next.reg) }) })
      const found = await import(pathToFileURL(path.join(ROOT, 'src/utils/versionService.js')).href + '?next')
      found.LET_IN_TIMINGS.LOOK_MS = 10
      found.init()
      for (let i = 0; i < 50 && asked.length < 4; i++) await wait(20)
      ok(asked.length === 4, 'one found waiting at launch is asked too')
      Object.assign(L, L0)
      const heard = {}
      let skipped = 0
      new Function('self', readFileSync(path.join(ROOT, 'public/sw-push.js'), 'utf8'))({ addEventListener: (t, fn) => (heard[t] = fn), skipWaiting: () => skipped++, location: { origin: 'https://x' } })
      heard.message?.({ data: { type: 'SKIP_WAITING' } })
      heard.message?.({ data: null })
      heard.message?.({ data: { type: 'other' } })
      ok(skipped === 1, 'the worker takes over when asked that, and at no other message')
      version.deferNextUpdate()
      sw.emit('controllerchange')
      ok(reloads === 0 && version.hasPendingReload(), 'the new build taking control waits, pending')
      version.applyPendingReload()
      ok(reloads === 1, 'and goes at the next calm moment (a page change, the app put away or reopened)')
    } finally {
      for (const [k, d] of Object.entries(saved)) {
        if (d) Object.defineProperty(globalThis, k, d)
        else delete globalThis[k]
      }
    }
  })
}

// The screens loaded ahead, each import one this check answers: what is asked
// for, when, and what happens when it doesn't come.
if (!esbuild) console.log('skip  the screens loaded ahead  (esbuild is not installed)')
else {
  const out = await esbuild.build({
    stdin: { contents: "export * from './src/app/screens.jsx'; export { withPageTransitions, setTransitionIdentity } from './src/app/viewTransitions.js'; export { screensAhead } from './src/app/gate.js'", loader: 'js', resolveDir: ROOT },
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
    jsx: 'automatic',
    logLevel: 'silent',
    define: { 'import.meta.env': '{}', 'process.env.NODE_ENV': '"production"' },
    banner: { js: `import { createRequire as __cr } from 'node:module'; const require = __cr(${JSON.stringify(fileURLToPath(import.meta.url))});` },
    plugins: [
      {
        name: 'made-up-screens',
        setup(build) {
          build.onLoad({ filter: /src\/app\/screens\.jsx$/ }, (a) => ({ contents: readFileSync(a.path, 'utf8').replace(/import\('\.\.\/screens\/[^']*?(\w+)\.jsx'\)/g, "globalThis.__ask('$1')"), loader: 'jsx' }))
          build.onLoad({ filter: /BootScreen\.jsx$/ }, () => ({ contents: 'export default () => null', loader: 'js' }))
        },
      },
    ],
  })
  const source = out.outputFiles[0].text
  let copies = 0
  const was = { window: globalThis.window, document: globalThis.document, navigator: Object.getOwnPropertyDescriptor(globalThis, 'navigator') }
  const settle = () => new Promise((r) => setTimeout(r, 0))
  // A page of its own: fresh modules, a line that answers when told to.
  const page = async () => {
    const asked = []
    const idle = []
    const heard = {}
    const net = { onLine: true }
    const open = new Set()
    let most = 0
    globalThis.__ask = (name) =>
      new Promise((resolve, reject) => {
        const ask = { name, land: () => (open.delete(ask), resolve({ default: name })), fail: () => (open.delete(ask), reject(new TypeError('Failed to fetch dynamically imported module'))) }
        asked.push(ask)
        open.add(ask)
        most = Math.max(most, open.size)
      })
    globalThis.window = { requestIdleCallback: (cb) => idle.push(cb), addEventListener: (type, fn) => ((heard[type] ||= new Set()).add(fn)), matchMedia: () => ({ matches: false }) }
    globalThis.document = { startViewTransition() {}, documentElement: { setAttribute() {}, removeAttribute() {}, hasAttribute: () => false } }
    Object.defineProperty(globalThis, 'navigator', { value: net, configurable: true, writable: true })
    const m = await import(`data:text/javascript;base64,${Buffer.from(`${source}\n// ${(copies += 1)}`).toString('base64')}`)
    return {
      ...m,
      asked,
      names: () => asked.map((a) => a.name),
      most: () => most,
      idle: async () => {
        for (const cb of idle.splice(0)) cb()
        await settle()
      },
      waits: () => idle.length,
      online: async (on) => {
        net.onLine = on
        if (on) for (const fn of [...(heard.online || [])].splice(0)) (heard.online.delete(fn), fn())
        await settle()
      },
      land: async (...which) => {
        for (const a of which) a.land()
        await settle()
      },
    }
  }

  await group('screens · preloadScreens, signed in: a few at a time, nearest first, each once', async () => {
    const p = await page()
    const { names, rest } = p.screensAhead('ready', '/')
    p.preloadScreens(names, { rest })
    ok(p.asked.length === 0 && p.waits() === 3, 'nothing until the browser is idle')
    await p.idle()
    ok(eq(p.names(), ['Home', 'Board', 'Friends']), `three, the nearest: ${p.names()}`)
    await p.idle()
    ok(p.asked.length === 3, 'and no more while they come')
    await p.land(p.asked[1])
    await p.idle()
    ok(eq(p.names().slice(3), ['You']), 'one more as one lands')
    p.preloadScreens(names, { rest })
    await p.idle()
    ok(p.asked.length === 4, 'asked again at another address, nothing twice')
    p.asked[0].fail()
    await settle()
    await p.idle()
    ok(p.asked.length === 5, 'one that doesn’t come holds nothing up')
    for (let i = 2; i < p.asked.length; i++) {
      await p.land(p.asked[i])
      await p.idle()
    }
    ok(p.most() === 3, `never more than three at once: ${p.most()}`)
    ok(eq([...p.names()].sort(), SCREENS.filter((n) => n !== 'Landing').sort()), `every screen but the landing, each once (${p.asked.length} of ${SCREENS.length})`)
    ok(p.screenReady(p.S.You) && !p.screenReady(p.S.Home), 'the one that failed is left for the screen to meet')
  })

  await group('screens · preloadScreens offline', async () => {
    const p = await page()
    await p.online(false)
    p.preloadScreens(['SignIn', 'Terms', 'Contact', 'Privacy'])
    await p.idle()
    ok(p.asked.length === 0, 'asks for nothing')
    await p.online(true)
    await p.idle()
    ok(p.asked.length === 3, 'goes on once the device is back')
    const late = await page()
    late.preloadScreens(['SignIn', 'Terms', 'Contact', 'Privacy'])
    await late.online(false)
    await late.idle()
    ok(late.asked.length === 0, 'nor when the line goes before the browser is idle')
    await late.online(true)
    await late.idle()
    for (const a of [...late.asked]) await late.land(a)
    await late.idle()
    ok(eq([...late.names()].sort(), ['Contact', 'Privacy', 'SignIn', 'Terms']), `and loses none: ${late.names()}`)
  })

  await group('screens · whenScreenReady', async () => {
    const p = await page()
    const landing = p.whenScreenReady(p.S.Landing)
    p.asked[0].fail()
    ok((await landing.then(() => 'on', () => 'rejected')) === 'on', 'a landing that doesn’t come (offline) never rejects')
  })

  await group('viewTransitions · a visitor’s moves are drawn', async () => {
    const p = await page()
    // A move's own clean-up, a second on, would find this page's document gone.
    const timer = globalThis.setTimeout
    globalThis.setTimeout = (fn, ms, ...rest) => (ms >= 1000 ? undefined : timer(fn, ms, ...rest))
    const went = []
    const routes = [{ path: '/', children: [{ index: true, element: { props: { screen: p.S.Home } } }, { path: 'privacy', element: { props: { screen: p.S.Privacy } } }, { path: 'sign-in', element: {} }] }]
    const router = p.withPageTransitions(() => ({ state: { location: { pathname: '/privacy' } }, routes, navigate: (to, opts) => went.push(!!opts?.viewTransition) }))
    router.navigate('/')
    ok(went[0] === false, 'not to a landing that isn’t here: its loading frame would be')
    const landing = p.whenScreenReady(p.S.Landing)
    await p.land(p.asked.at(-1))
    await landing
    router.navigate('/')
    ok(went[1] === true, 'to the landing once it is, Home never having been loaded')
    p.setTransitionIdentity({ did: ME })
    router.navigate('/')
    ok(went[2] === false, 'signed in, / is Home')
    globalThis.setTimeout = timer
  })
  globalThis.window = was.window
  globalThis.document = was.document
  if (was.window === undefined) delete globalThis.window
  if (was.document === undefined) delete globalThis.document
  Object.defineProperty(globalThis, 'navigator', was.navigator)
  delete globalThis.__ask
}

// A lazy chunk's files that didn't come the first time (utils/chunkFiles.js),
// over a pretend page: the build's own loader as it is in /app.js (it
// remembers every file it asked for, and reports the first stylesheet that
// failed), a head of links, and a server behind what the browser kept.
{
  const cf = await load('src/utils/chunkFiles.js')
  const tick = () => new Promise((r) => setTimeout(r, 0))
  // `gone`: files the server doesn't have. `kept`: files it has, for which the
  // browser kept a failure, until something asks past it. `stubborn`: a
  // browser that answers a link from what it kept even after that.
  // `page`: the stylesheets the page itself came with, in and drawn from.
  const pretend = ({ gone = [], kept = [], stubborn = false, chrome = true, page = [] } = {}) => {
    const server = { gone: new Set(gone) }
    const keeps = new Set(kept)
    const asked = []
    const head = []
    const fire = (el, type) => (el.heard[type] || []).forEach((fn) => fn())
    const settle = (el) =>
      queueMicrotask(() => {
        if (!head.includes(el)) return
        const file = el.href.split('?')[0]
        const fine = !server.gone.has(file) && !keeps.has(el.href)
        asked.push(`link ${el.href} ${fine ? 200 : 404}`)
        el.sheet = fine ? { cssRules: [{}] } : chrome ? { cssRules: [] } : null
        fire(el, fine ? 'load' : 'error')
      })
    const put = (el, at) => {
      head.splice(at, 0, el)
      settle(el)
    }
    const doc = {
      head: { appendChild: (el) => put(el, head.length) },
      createElement: () => {
        const el = { heard: {}, sheet: null, rel: '', href: '' }
        el.getAttribute = (k) => el[k]
        el.addEventListener = (type, fn) => (el.heard[type] ||= []).push(fn)
        el.remove = () => head.splice(head.indexOf(el), 1)
        el.after = (other) => put(other, head.indexOf(el) + 1)
        return el
      },
      querySelectorAll: () => head.filter((l) => l.rel === 'stylesheet'),
    }
    for (const href of page) head.push(Object.assign(doc.createElement(), { rel: 'stylesheet', href, sheet: { cssRules: [{}] } }))
    const fetch = async (url, init) => {
      const there = !server.gone.has(url)
      asked.push(`fetch ${url} ${init?.cache} ${there ? 200 : 404}`)
      if (there && !stubborn) keeps.delete(url)
      return { ok: there, headers: { get: () => (there ? (url.endsWith('.css') ? 'text/css; charset=utf-8' : 'application/javascript') : 'text/plain') }, arrayBuffer: async () => new ArrayBuffer(0) }
    }
    // Vite's preload helper, as the build has it: each file once per page,
    // every stylesheet awaited, the first that failed thrown, then the module.
    const seen = {}
    const heardOf = []
    const chunk = (name, deps, { fails = null } = {}) => {
      const importer = () => {
        importer.calls += 1
        const waits = deps.map((dep) => {
          if (dep in seen) return null
          seen[dep] = true
          if (!dep.endsWith('.css')) return null
          const el = doc.createElement()
          el.rel = 'stylesheet'
          el.href = dep
          const done = new Promise((resolve) => {
            el.addEventListener('load', () => resolve(null))
            el.addEventListener('error', () => resolve(new Error(`Unable to preload CSS for ${dep}`)))
          })
          doc.head.appendChild(el)
          return done
        })
        return Promise.all(waits).then((results) => {
          const failed = results.find(Boolean)
          if (failed) {
            heardOf.push(failed)
            throw failed
          }
          if (fails) throw fails
          return { default: name }
        })
      }
      importer.calls = 0
      return importer
    }
    let at = 0
    const files = cf.chunkFiles({ fetch, doc: () => doc, now: () => at })
    return { files, chunk, asked, head, server, heardOf, styled: (href) => head.some((l) => l.href.split('?')[0] === href && l.sheet?.cssRules.length > 0), later: (ms) => (at += ms) }
  }
  const outcome = (p) => p.then((m) => m.default, (e) => `rejected: ${e.message}`)
  const CSS = '/assets/NewArea-f7hIxD-U.css'
  const BOARD = ['assets/Board-DK8h0dUf.js', CSS, '/assets/Board-B4Me8J_9.css']

  await group('chunkFiles · what a failed import names', () => {
    ok(cf.styleOf(new Error(`Unable to preload CSS for ${CSS}`)) === CSS, 'the stylesheet, as the build asked for it')
    ok(cf.styleOf(new TypeError('Importing a module script failed.')) === null && cf.styleOf(null) === null, 'none in a module’s failure')
    ok(cf.moduleOf(new TypeError('Failed to fetch dynamically imported module: https://ethogram.app/assets/Home-Cwy5oINi.js')) === 'https://ethogram.app/assets/Home-Cwy5oINi.js', 'Chrome names the module')
    ok(cf.moduleOf(new TypeError('error loading dynamically imported module: https://ethogram.app/assets/Home-Cwy5oINi.js')) === 'https://ethogram.app/assets/Home-Cwy5oINi.js', 'Firefox too')
    ok(cf.moduleOf(new TypeError('Importing a module script failed.')) === null, 'Safari names none')
  })

  await group('chunkFiles · a stylesheet the browser kept a failure for', async () => {
    const p = pretend({ kept: [CSS] })
    const board = p.chunk('Board', BOARD)
    ok((await outcome(p.files.load(board))) === 'Board', 'the screen loads')
    ok(p.styled(CSS), 'with its stylesheet in the page')
    ok(eq(p.asked, [`link ${CSS} 404`, `link /assets/Board-B4Me8J_9.css 200`, `fetch ${CSS} reload 200`, `link ${CSS} 200`]), `asked for again past what was kept, then linked: ${p.asked.join(' | ')}`)
    ok(board.calls === 2, 'the import made once more, no more')
    ok(p.head.map((l) => l.href).join(' ') === `${CSS} ${CSS} /assets/Board-B4Me8J_9.css`, 'the new link beside the failed one, which stays')
    ok(p.files.missing().length === 0, 'and nothing is missing after')
    const safari = pretend({ kept: [CSS], chrome: false })
    ok((await outcome(safari.files.load(safari.chunk('Board', BOARD)))) === 'Board' && safari.styled(CSS), 'the same where a failed link has no sheet at all')
  })

  await group('chunkFiles · a stylesheet the server no longer has', async () => {
    const p = pretend({ gone: [CSS] })
    const board = p.chunk('Board', BOARD)
    const got = await outcome(p.files.load(board))
    ok(got === `rejected: Unable to preload CSS for ${CSS}`, `rejects with the build’s own words: ${got}`)
    ok(board.calls === 1 && !p.styled(CSS), 'the import is not made again')
    ok(eq(p.files.missing(), [CSS]), 'and the stylesheet is remembered as missing')
    const page = pretend()
    page.server.gone.add(CSS)
    const html = cf.chunkFiles({ fetch: async () => ({ ok: true, headers: { get: () => 'text/html; charset=utf-8' }, arrayBuffer: async () => new ArrayBuffer(0) }), doc: () => ({ head: page.head, querySelectorAll: () => [] }) })
    const words = await outcome(html.load(() => Promise.reject(new Error(`Unable to preload CSS for ${CSS}`))))
    ok(words.startsWith('rejected'), 'nor is a page answered in its place taken for it')
  })

  await group('chunkFiles · a screen loaded ahead whose stylesheet failed is never drawn without it', async () => {
    // The fault as it was: the failure swallowed, the next import resolving
    // with the module alone because the build won't ask twice.
    const bare = pretend({ gone: [CSS] })
    const ahead = bare.chunk('Board', BOARD)
    await ahead().catch(() => {})
    ok((await outcome(ahead())) === 'Board' && !bare.styled(CSS), 'the build’s own loader gives the module with no stylesheet the second time')

    const p = pretend({ gone: [CSS] })
    const board = p.chunk('Board', BOARD)
    const insights = p.chunk('Insights', ['assets/Insights-BRdlwTpu.js', CSS])
    const friends = p.chunk('Friends', ['assets/Friends-BgajyHMr.js'])
    await p.files.load(board).catch(() => {})
    const before = p.asked.length
    ok((await outcome(p.files.load(insights))).startsWith('rejected: Unable to preload CSS') && insights.calls === 0, 'another screen that shares it is not taken either')
    ok((await outcome(p.files.load(friends))).startsWith('rejected') && friends.calls === 0, 'nor one that may not need it: which screens it belongs to isn’t known')
    ok(p.asked.length === before, 'and the server is not asked again for each of them')
    p.later(cf.RETRY_AFTER_MS)
    p.server.gone.delete(CSS)
    ok((await outcome(p.files.load(board))) === 'Board' && p.styled(CSS), 'opened once the file can be had: loaded, with its stylesheet')
    ok((await outcome(p.files.load(insights))) === 'Insights' && (await outcome(p.files.load(friends))) === 'Friends', 'and the others after it')
    ok(p.asked.filter((a) => a.startsWith('fetch')).length === 2, 'one fetch when it failed, one when it was had')
  })

  await group('chunkFiles · a failure heard of, not met', async () => {
    const p = pretend({ kept: [CSS] })
    const sheet = p.chunk('ReportSheet', ['assets/ReportSheet.js', CSS])
    await sheet().catch(() => {})
    ok(p.files.note(p.heardOf[0]) === CSS && eq(p.files.missing(), [CSS]), 'the build’s event names the stylesheet')
    ok(p.files.note(new TypeError('Importing a module script failed.')) === null, 'a module’s failure names none')
    const board = p.chunk('Board', BOARD)
    ok((await outcome(p.files.load(board))) === 'Board' && p.styled(CSS) && board.calls === 1, 'the next chunk has it put back first')
  })

  await group('chunkFiles · two stylesheets fail, the build names one', async () => {
    const OTHER = '/assets/Board-B4Me8J_9.css'
    const p = pretend({ kept: [CSS, OTHER] })
    ok((await outcome(p.files.load(p.chunk('Board', BOARD)))) === 'Board', 'the screen loads')
    ok(p.styled(CSS) && p.styled(OTHER), 'with both')
  })

  await group('chunkFiles · two chunks meet one failure', async () => {
    const p = pretend({ kept: [CSS] })
    const board = p.chunk('Board', BOARD)
    const started = p.files.load(board)
    await tick()
    const insights = p.files.load(p.chunk('Insights', ['assets/Insights.js', CSS]))
    ok((await outcome(started)) === 'Board' && (await outcome(insights)) === 'Insights', 'both load')
    ok(p.asked.filter((a) => a.startsWith('fetch')).length === 1, 'on one fetch')
  })

  await group('chunkFiles · a browser that still answers the link from what it kept', async () => {
    const p = pretend({ kept: [CSS], stubborn: true })
    ok((await outcome(p.files.load(p.chunk('Board', BOARD)))) === 'Board' && p.styled(CSS), 'the stylesheet is linked at a second address')
    ok(p.head.filter((l) => l.href.startsWith(CSS)).map((l) => l.href).join(' ') === `${CSS} ${CSS}?again=1`, 'and the link that failed again is taken out')
  })

  await group('chunkFiles · a module that didn’t come', async () => {
    const URL_ = 'https://ethogram.app/assets/Board-DK8h0dUf.js'
    const p = pretend()
    let calls = 0
    const flaky = () => ((calls += 1) === 1 ? Promise.reject(new TypeError(`Failed to fetch dynamically imported module: ${URL_}`)) : Promise.resolve({ default: 'Board' }))
    ok((await outcome(p.files.load(flaky))) === 'Board' && calls === 2, 'one named in the failure is fetched again and the import made once more')
    ok(eq(p.asked, [`fetch ${URL_} reload 200`]), 'past what the browser kept')
    const gone = pretend({ gone: [URL_] })
    let tries = 0
    ok((await outcome(gone.files.load(() => ((tries += 1), Promise.reject(new TypeError(`Failed to fetch dynamically imported module: ${URL_}`)))))).startsWith('rejected') && tries === 1, 'one the server no longer has rejects as before')
    const safari = pretend()
    let once = 0
    ok((await outcome(safari.files.load(() => ((once += 1), Promise.reject(new TypeError('Importing a module script failed.')))))).startsWith('rejected') && once === 1 && safari.asked.length === 0, 'and one no file is named for')
    const bug = pretend()
    ok((await outcome(bug.files.load(() => Promise.reject(new TypeError("Cannot read properties of undefined (reading 'uri')"))))) === "rejected: Cannot read properties of undefined (reading 'uri')", 'a screen that broke is not asked for again')
  })

  await group('chunkFiles · nothing wrong, nothing added', async () => {
    const p = pretend()
    const board = p.chunk('Board', BOARD)
    const loading = p.files.load(board)
    ok(board.calls === 1, 'the import is made at once')
    ok((await outcome(loading)) === 'Board' && p.asked.every((a) => a.startsWith('link')), 'and nothing is fetched')
  })

  // The new code under the old page (data-map §5.5): each stylesheet named by its hash.
  await group('chunkFiles · a page that came with another build’s stylesheet', async () => {
    const [OLD, OWN, ADDON] = ['/assets/index-Cj9HaVYU.css', '/assets/index-CftRWARi.css', 'chrome-extension://abc/dark.css']
    const hrefs = (p) => p.head.map((l) => l.href).join(' ')
    const whole = pretend({ page: [OWN] })
    ok(whole.files.page(OWN) === null && !whole.asked.length && hrefs(whole) === OWN, 'one that has this build’s waits for nothing, and nothing is asked')
    ok(pretend({ page: [OLD] }).files.page('') === null, 'nor does the dev server’s, whose code names none')

    const mixed = pretend({ page: [OLD, ADDON] })
    const coming = mixed.files.page(OWN)
    ok(hrefs(mixed) === `${OLD} ${ADDON}`, 'the other’s stays while this build’s is on its way')
    ok((await coming) === true && hrefs(mixed) === `${OWN} ${ADDON}` && mixed.styled(OWN), `then this build’s has its place, and what an extension put there is left: ${hrefs(mixed)}`)
    ok(mixed.files.page(OWN) === null, 'once')
    ok((await outcome(mixed.files.load(mixed.chunk('Board', BOARD)))) === 'Board' && mixed.head[0].href === OWN, 'and a screen’s own styles come after it')

    const late = pretend({ page: [OLD] })
    const slow = late.files.page(OWN)
    const board = late.files.load(late.chunk('Board', BOARD))
    ok((await slow) && (await outcome(board)) === 'Board' && late.head[0].href === OWN, 'as they do when the two are asked for at once')

    const kept = pretend({ page: [OLD], kept: [OWN] })
    ok((await kept.files.page(OWN)) === true && hrefs(kept) === OWN, 'one the browser kept a failure for is had past it')
    const gone = pretend({ page: [OLD], gone: [OWN] })
    ok((await gone.files.page(OWN)) === false && hrefs(gone) === OLD, 'and where the server hasn’t got it the page keeps what it came with')
    ok((await outcome(gone.files.load(gone.chunk('Home', ['assets/Home.js'])))) === 'Home', 'and its screens still load')

    const main = readFileSync(path.join(ROOT, 'src/main.jsx'), 'utf8')
    ok(/const first = \[[^\n]*pageStyles\(\)\]\.filter\(Boolean\)\nif \(first\.length\) Promise\.all\(first\)\.then\(draw\)\nelse draw\(\)/.test(main), 'main.jsx draws nothing before it, and at once where there is nothing to wait for')
  })

  await group('chunkFiles · every lazy chunk goes through it', () => {
    const screens = readFileSync(path.join(ROOT, 'src/app/screens.jsx'), 'utf8')
    ok(/function loadScreen\(name\) \{\s*return loadChunk\(LOADERS\[name\]\)/.test(screens), 'a screen')
    const host = readFileSync(path.join(ROOT, 'src/app/OverlayHost.jsx'), 'utf8')
    const lazies = host.match(/lazy\(\(\) => [^\n]*/g) || []
    ok(lazies.length > 0 && lazies.every((l) => l.startsWith('lazy(() => loadChunk(() => import(')), `an app-wide sheet (${lazies.length})`)
  })
}

// The boot screen's shape by the address, rendered: an area's is the Trackers
// list's (760px, from the left), not the 680px column other sub-pages share.
// And which errors are a screen's code gone after a deploy (RouteError.jsx).
if (!esbuild) console.log('skip  the boot screen’s shapes  (esbuild is not installed)')
else {
  const out = await esbuild.build({
    stdin: {
      // A server render asks each store for its server snapshot: its own does.
      contents: "import React, { createElement as h } from 'react'; const live = React.useSyncExternalStore; React.useSyncExternalStore = (sub, get, server) => live(sub, get, server || get); import { renderToStaticMarkup } from 'react-dom/server'; import { MemoryRouter } from 'react-router-dom'; import BootScreen from './src/app/BootScreen.jsx'; export const boot = (path) => renderToStaticMarkup(h(MemoryRouter, { initialEntries: [path] }, h(BootScreen))); export { isChunkError } from './src/app/RouteError.jsx';",
      loader: 'jsx',
      resolveDir: ROOT,
    },
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
    jsx: 'automatic',
    logLevel: 'silent',
    define: { 'import.meta.env': '{}', 'process.env.NODE_ENV': '"production"' },
    banner: { js: `import { createRequire as __cr } from 'node:module'; const require = __cr(${JSON.stringify(fileURLToPath(import.meta.url))});` },
    plugins: [
      {
        name: 'css',
        setup(build) {
          build.onResolve({ filter: /\.css$/ }, (args) => ({ path: args.path, namespace: 'css' }))
          build.onLoad({ filter: /.*/, namespace: 'css' }, () => ({ contents: 'export default new Proxy({}, { get: (_, k) => String(k) })', loader: 'js' }))
        },
      },
    ],
  })
  const { boot, isChunkError } = await import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
  await group('a screen whose code is gone after a deploy reloads the page', () => {
    for (const [by, words] of [
      ['Chrome', 'Failed to fetch dynamically imported module: https://ethogram.app/assets/Home-Cwy5oINi.js'],
      ['Firefox', 'error loading dynamically imported module: https://ethogram.app/assets/Home-Cwy5oINi.js'],
      ['Safari', 'Importing a module script failed.'],
      ['Vite, its stylesheet gone with it', 'Unable to preload CSS for /assets/Home-DsoGMzkj.css'],
    ])
      ok(isChunkError(new Error(words)), `${by}: ${words}`)
    ok(!isChunkError(new TypeError("Cannot read properties of undefined (reading 'uri')")) && !isChunkError(null), 'a screen that broke does not')
  })
  await group('the boot screen takes the shape of the page at its address', () => {
    const shape = (path) => ['listCol', 'subColumn', 'recordPanel', 'homeBody'].filter((c) => new RegExp(`class="[^"]*\\b${c}\\b`).test(boot(path))).join(' ')
    const record = (kind) => `/profile/did:plc:me/app.ethogram.${kind}/3mtgvcvay22k2`
    ok(shape(record('folder')) === 'listCol', `an area: ${shape(record('folder'))}`)
    ok(shape(`${record('folder')}/`) === 'listCol', 'with a slash after it')
    ok(shape('/trackers') === 'listCol' && shape('/settings') === 'subColumn' && shape(`${record('number')}/history`) === 'subColumn', 'Trackers, Settings, a history')
    ok(shape(record('number')) === 'recordPanel', `a tracker: ${shape(record('number'))}`)
  })
}

if (failures.length) {
  console.error(failures.map((f) => `FAIL ${f}`).join('\n'))
  console.error(`\ncheck-shell: ${failures.length} failed, ${passed} passed`)
  process.exit(1)
}
console.log(`check-shell: ${passed} checks passed`)
