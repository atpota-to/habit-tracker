#!/usr/bin/env node
// Headless preview harness for the Concept D UI: screenshot any route of the
// app with the fixture account's data and no AT Protocol sign-in.
//
//   node scripts/preview/shoot.mjs / /trackers detail:Run
//   node scripts/preview/shoot.mjs --size both --theme both /friends
//   node scripts/preview/shoot.mjs --all --out /tmp/shots
//   node scripts/preview/shoot.mjs / --logged-out --theme both
//   node scripts/preview/shoot.mjs --logged-out person:Mira detail:Mira/Run --size both
//
// What it does (README.md has the detail):
//   1. starts `npm run dev` (plain vite) on a free port, or reuses
//      $PREVIEW_URL, with VITE_BACKEND_URL on a same-origin fake BFF path
//      (<origin>/__bff), so there is no CORS to satisfy;
//   2. answers that path from ./fixture.mjs: /oauth/session signs the fixture
//      account in, /oauth/proxy is an in-memory PDS (reads, and writes that
//      land and read back), /spaces/read and com.atproto.space.* serve the
//      permissioned side under --spaces; the session names the account's own
//      host, where the app reads that same repo straight from (socialNet.mjs,
//      OWN_PDS); every other host gets a harmless
//      empty answer, unless --social lights the AppView up (appview.mjs, a
//      fake PostgREST on <origin>/__appview over socialFixture.mjs, and
//      socialNet.mjs for the people's profiles, DIDs and PDS repos) or
//      --logged-out has a visitor read the public pages (the people's
//      profiles, DIDs and repos answer, the AppView stays dark unless
//      --social; the BFF routes that need a session answer 401, and a call
//      to one is a failure; /oauth/login sends a sign-in straight back
//      signed in, its nonce kept); --pds makes the people's PDS fail or
//      hang;
//   3. seeds localStorage before any page script runs: the session, the
//      store snapshot, the theme choice ('ui-theme', src/app/theme.js) and
//      this device's check-in times (fixture.storage);
//   4. pins the browser clock to the fixture's moment (the artboards'
//      Sunday 18 October 2026, 20:20 unless --now or --clock say otherwise),
//      so a run is deterministic;
//   5. waits for <html data-app="ready"> (or the phase the scenario expects:
//      signed-out, onboarding, booting) and the screen's
//      <main id="main" data-screen>, lets the fake PDS go quiet, runs the
//      steps (each one's screen let settle: its lazy chunk loaded, the
//      screen key steady), then writes <out>/<name>-<size>-<theme>.png.
//      Two different addresses that would get the same file name are
//      refused before anything is shot.
//
// Exits 1 on any console.error (React's StrictMode warnings print there),
// page error, Vite error overlay, empty #root, failed step, or a broken DOM
// contract: the data-app phase, exactly one main#main[data-screen] with
// tabindex -1, exactly one h1, the data-theme asked for, the screen key
// expected (--expect, and every --all route), no horizontal scroll; signed
// out, the frame for the address (the public layout and its bar on a public
// page, the sign-in's elsewhere), its screen key, no redirect, nothing still
// busy on a public page, and nothing that writes.
//
// Accessibility checks of the screen as shot (a11y.mjs; README.md
// "Accessibility"): --axe runs axe-core's WCAG A/AA rules before the shot
// (<shot>.axe.json; a violation is a problem unless `--axe notes`), --aria
// writes the accessibility tree (<shot>.aria.txt), --focus-walk <n> Tabs
// through the page after the shot (<shot>.focus.json; a stop with no
// visible ring, covered by a fixed or sticky element, or off-screen is a
// problem). a11y-report.mjs <dir> gathers them into one markdown report.

import { spawn, execSync } from 'node:child_process'
import { createRequire } from 'node:module'
import { createServer } from 'node:net'
import { mkdirSync, writeFileSync } from 'node:fs'
import { basename, dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

import {
  ARTBOARD_NOW,
  BLOCKED,
  CHECKIN_DEVICE_KEYS,
  FRIENDS,
  NS,
  PREVIEW_DID,
  PREVIEW_HANDLE,
  SPACE_MEMBERS,
  buildFixture,
  buildSpaceFixture,
  variantFlags as fixtureVariantFlags,
} from './fixture.mjs'
// Framework-free and importable from Node (check-tokens.mjs does the same):
// the harness seeds exactly the key the app reads.
import { THEME_KEY } from '../../src/app/theme.js'
import { TIME_FORMATS } from '../../src/utils/timeOfDay.js'
// --social and the other run-wide flags (README.md): the fake AppView, the
// social fixture, the other hosts, and the BFF answers and steps they add.
import { APPVIEW_ANON_KEY, APPVIEW_MODES, APPVIEW_PATH, buildAppView } from './appview.mjs'
import { SOCIAL_PDS, buildDirectory, buildSocialFixture, findPerson, invitedBy, referrerRef, socialNames, socialPath, ELSEWHERE } from './socialFixture.mjs'
import { buildModeration, parseMarks } from './moderation.mjs'
import { OWN_BSKY_PDS, OWN_PDS, makeSocialNet, ownHostAnswer } from './socialNet.mjs'
import { LINK_MODES, makeLinkNet, sampleLinks } from './links.mjs'
import { COMMUNITY_BESIDE_MODES, COMMUNITY_MODES, buildCommunityFixture, communityPath, parseCommunity } from './community.mjs'
import { NEWS_ACCOUNT, NEWS_BESIDE_MODES, NEWS_MODES, NEWS_OWNER_MODES, NEWS_TOKEN, buildNewsFixture, makeNewsNet, newsGrants, newsPath, newsRefusal, parseNews } from './news.mjs'
import { FEEDBACK_OWNER_MODES, buildFeedbackFixture, feedbackGrants, feedbackPath, makeFeedbackNet, parseFeedback, FEEDBACK_MODES } from './feedback.mjs'
import { makeCards } from './cards.mjs'
import { addPictures, coverOf, faceOf, makePictures } from './pictures.mjs'
import { GROUP_PEOPLE, LONGRUN, WALKERS, addCrowd, addGroupDeclarations, addGroupFixture, hostedGroupsAnswer, HOSTED_MODES, makeGroupHost, requestCrowd } from './groups.mjs'
import {
  BSKY_BIO,
  REPORT_MODES,
  ACCESS_MODES,
  USAGE_MODES,
  STRIPE_MODES,
  accessAnswer,
  usageAnswer,
  PRICE_MODES,
  TERMS_MODES,
  EMAIL_MODES,
  contactAnswer,
  contactSession,
  absentName,
  addressProblem,
  applyShare,
  bearerOf,
  bffExtra,
  bskyProfileRecord,
  chooseOption,
  describeWrite,
  firstLoadAction,
  firstLoadFailure,
  flagSuffix,
  foreignRepo,
  gotoPath,
  holdPreloading,
  isPublicPath,
  isWriteMethod,
  landingAddress,
  lazyModuleUrls,
  loginAnswer,
  parseFailWrites,
  parseFirstLoad,
  parseLimits,
  parsePds,
  parseInvites,
  parseReferrals,
  parseShare,
  parseSpaces,
  parseUnits,
  parseUpdating,
  parseUpload,
  privateFieldsProblem,
  preloadModules,
  resolveUploads,
  serverEnv,
  serverEnvProblems,
  settleScreen,
  signedOutName,
  signedOutRefusal,
  signedOutScreen,
  uploadFiles,
  watchScripts,
  writeRow,
} from './flags.mjs'
// --variant deleting:<state> and deleted:<left>: Delete account's pages.
import { deletionAnswer, deletionName, deletionPage, deletionPhase, deletionSession, deletionStorage, parseDeletion, playDeletion, settleDeletion } from './deletion.mjs'
// --axe, --aria, --focus-walk: accessibility checks of the screen as shot.
import { ariaText, axeLines, axeReport, focusLines, focusWalk, loadAxe, parseA11yFlag, runAxe } from './a11y.mjs'

const HERE = dirname(fileURLToPath(import.meta.url))
const ROOT = resolve(HERE, '../..')
const OUT_DIR = process.env.PREVIEW_OUT || join(HERE, 'out')
const BFF_PATH = '/__bff'
const SESSION_TOKEN = 'preview-harness-session-token'
// --accounts: the other accounts this device has signed in with. Mira is
// still signed in here (her own token); Jonas signed out (none).
// --news writer: the app's own account beside them (news.mjs).
const ACCOUNT_TOKENS = { 'preview-account-mira': FRIENDS[0], [NEWS_TOKEN]: NEWS_ACCOUNT }
function deviceAccounts(fixture, now, signedIn, { gone = false, people = true, news = false } = {}) {
  const t = now.getTime()
  const day = 86400000
  const [mira, jonas] = FRIENDS
  const list = [
    { did: fixture.did, handle: fixture.handle, displayName: fixture.displayName, lastUsed: t, ...(signedIn ? {} : { signedOut: true }) },
    ...(news ? [{ ...NEWS_ACCOUNT, lastUsed: t - day / 2 }] : []),
    ...(people
      ? [
          { did: mira.did, handle: mira.handle, displayName: mira.displayName, lastUsed: t - day },
          { did: jonas.did, handle: jonas.handle, displayName: jonas.displayName, lastUsed: t - 9 * day, signedOut: true },
        ]
      : []),
  ]
  const tokens = signedIn ? { ...(people ? { [mira.did]: 'preview-account-mira' } : {}), ...(news ? { [NEWS_ACCOUNT.did]: NEWS_TOKEN } : {}) } : {}
  // Gone: the fixture's own account was deleted here, and Mira is carried on as.
  return { list: JSON.stringify(gone ? list.slice(1) : list), tokens, active: gone ? mira.did : null }
}

const SIZES = {
  phone: { viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true },
  desktop: { viewport: { width: 1280, height: 800 }, deviceScaleFactor: 1, isMobile: false, hasTouch: false },
  // The DD artboard renders: 1440x960 at 1x, the whole page.
  wide: { viewport: { width: 1440, height: 960 }, deviceScaleFactor: 1, isMobile: false, hasTouch: false, fullPage: true },
}
const SIZE_WORDS = {
  both: ['phone', 'desktop'],
  all: ['phone', 'desktop', 'wide'],
  390: ['phone'],
  1280: ['desktop'],
  1440: ['wide'],
}
const THEMES = ['light', 'dark', 'system']
const THEME_WORDS = { both: ['light', 'dark'], all: ['light', 'dark', 'system'] }
const PHASES = ['booting', 'deleted', 'signed-out', 'deleting', 'terms', 'onboarding', 'ready'] // src/app/gate.js GATE_PHASES
const TERMS_VERSION = 1 // src/constants/legal.js TERMS_VERSION
// Where Delete account can leave a page: under way, done, stopped, carried on as another account, or signed out.
const DELETION_PHASES = ['deleting', 'deleted', 'ready', 'onboarding', 'signed-out']
const WEB_FONTS = ['Rethink Sans', 'Gabarito'] // src/ui/fonts.css
const CLICK_ROLES = ['button', 'link', 'tab', 'radio', 'checkbox', 'switch', 'option', 'menuitem', 'menuitemradio', 'menuitemcheckbox']

// ------------------------------------------------------------------ playwright

// Playwright may be a local dep, or only installed globally (the browsers
// themselves live at $PLAYWRIGHT_BROWSERS_PATH either way). The clock pin
// needs 1.45 or later.
function loadPlaywright() {
  const roots = [join(ROOT, 'node_modules/')]
  try {
    roots.push(join(execSync('npm root -g', { encoding: 'utf8' }).trim(), '/'))
  } catch {}
  roots.push('/opt/node22/lib/node_modules/', '/usr/lib/node_modules/', '/usr/local/lib/node_modules/')
  for (const root of roots) {
    for (const pkg of ['playwright', 'playwright-core']) {
      try {
        const mod = createRequire(root)(pkg)
        if (mod?.chromium) return mod
      } catch {}
    }
  }
  throw new Error('Could not find playwright. Install it locally (`npm i -D playwright-core`) or globally (`npm i -g playwright`).')
}

// ------------------------------------------------------------------------ args

const USAGE = `
Usage: node scripts/preview/shoot.mjs [flags] <target> [target…]
       node scripts/preview/shoot.mjs --all [--out <dir>]

Targets (paths; the file is named from the path, e.g. /trackers/board -> trackers-board)
  /  /check-ins  /check-ins/evening  /check-in/evening  /check-in/morning/done
  /trackers  /trackers/board  /trackers/new  /friends  /friends/groups
  /profile  /profile/edit  /settings  /settings/blocked  /settings/spaces  /settings/invites
  /settings/admin  /settings/admin/usage/<measure>  /settings/access  /settings/groups  /settings/moderation  /settings/delete-account  /notifications
  /achievements  /leaderboard  /profile/<did>[/<tab>]  /profile/<did>/<nsid>/<rkey>[/history|/log|/edit[/<section>]]
  Fixture shortcuts (the rkeys are generated, so these look the path up):
  detail:<Tracker>  history:<Tracker>  log:<Tracker>  settings:<Tracker>[/<section>]
    (a section: details, input, goal, metrics, checkins, sharing, connection, more)
  activity:<Tracker> (its latest entry)  checkin:<id>  done:<id>  checkins:<id>|new
  challenge:<Name>  challenge-link:<Name> (its record permalink, as links from before 2027 open it)
  activity-link:<Tracker> (its latest entry's record permalink)
  person:<Name>[/<tab>] (person:Alex or person:me: the account's own, by handle)
  area:<Name> (folder:<Name> too) an area’s page
  space:<Tracker> (with --spaces; space:<Member>/<Tracker> a group member's;
    detail:, history:, log: and settings: find your own space trackers too)
  board:<Title> (a dashboard, --variant dashboards)
  group:longrun | group:walkers (with --groups)
  With --social or --logged-out: activity:<Person>[/<Tracker>]  activity-link:<Person>[/<Tracker>]
  detail:<Person>/<Tracker>  history: log: settings:<Person>/<Tracker>
  challenge:<their challenge>  challenge-link:<their challenge>
  (detail:, settings: and the rest look names up in the --variant fixture)

Flags
  --all                every route in the route table (shell, flows, record permalinks,
                       redirects, not-found, landing, sign-in, create account, the public pages
                       signed out, first run, booting),
                       each checked against the screen key it must land on; both sizes and
                       both themes unless --size / --theme say otherwise; with --variant,
                       every row with the variant too (one that adds: not first-run,
                       no-trackers or no-checkins); with --spaces or --spaces off, every row
                       with the space fakes on or said off (the space's own rows keep them on)
  --size <s>           phone (390x844 @2x, touch) | desktop (1280x800 @1x) |
                       wide or 1440 (1440x960 @1x, full page) | both | all | a width <w>
                       or <w>x<h> (1x, no touch; 800 tall by default: 1000,1100,1180);
                       comma lists work. Default phone
  --theme <t>          light | dark | system | both | all; comma lists work. Default light.
                       Seeds 'ui-theme' and preferences.theme; the file name carries it
  --os light|dark      the device's prefers-color-scheme for --theme system (default light);
                       the file name says system-light or system-dark
  --variant <v>        a fixture variant (fixture.mjs FIXTURE_VARIANTS): evening:<0-6>,
                       evening:done, no-checkins, random-due, count, first-run, legacy-extra,
                       depth, double-stop, journal, dashboards, connected, no-trackers (onboarded,
                       nothing to track), all-archived, reminders-off (no check-in reminds on this
                       device), measured (Run, Weight, Strength's weight and Autumn kilometres in
                       base units; with --social everyone's km, with --spaces Crew km), metrics
                       (metrics on Run, Strength and Reading, plus Ride, a dataset with four:
                       detail:Ride; with --social Mira's Run, with --spaces Crew km),
                       private-fields (brings metrics; needs --spaces or --spaces off: Ride's
                       private Heart rate, its parts in the personal space, and off-your-profile
                       Calories, Strength's off-your-profile RPE, Ride in the evening check-in,
                       challenge:Easy rides, where Ride stopped counting; with --social
                       detail:Mira/Swim, her form with a private and an off-your-profile column),
                       areas (with --spaces Body’s private part lists Resting pulse; with --spaces
                       off it is only in the snapshot), workouts (three workouts in base units:
                       detail:Running, detail:Cycling, "detail:Pool swims"; Running asked last in
                       the evening check-in, evening:done answering it at 21:14), routes (brings
                       workouts: Running's routes Public, its five newest rows imports with a
                       trimmed route; Cycling's in A private space, its three newest imports
                       whose routes are parts in the personal space with --spaces, nowhere with
                       --spaces off or without it; with --social Mira's Running, her public
                       routes on the Friends feed), pace (Books and Sketchbook, goals with a
                       date and checkpoints, asked last in the evening check-in:
                       detail:Books, settings:Books/goal; Films, counting from its start,
                       its date gone by, Start again: detail:Films; Autumn kilometres
                       counting up to 100 km: its pace on the challenge and Home), library
                       (Books and Films, D-31: a Bookhive shelf and a Popfeed diary in the
                       repo, Bookhive's search and Wikidata answered by fakes: detail:Books,
                       detail:Films; --writes shows a save; not with pace), coffee (Coffee,
                       D-82: five weeks of Arabica brews, bags, gear and a recipe in the
                       repo: detail:Coffee), coffee-new (Coffee with nothing in Arabica yet,
                       nor the sign-in's say-so to write there), bluesky (the
                       account counts its Bluesky follows and blocks here, D-36, with
                       --social; with first-run, the profile step offers them),
                       no-follows (with --social: the account follows nobody here, and
                       on Bluesky only someone who isn't here, D-56: Friends' empty
                       Following feed says so),
                       tiles (the board's tiles as the account has picked them, D-58: every
                       picture on a tracker that doesn't start with it; with pace, its Books,
                       Films and Sketchbook too),
                       times (yes or nos to do so many times a week or a month, D-74:
                       "detail:Out without my phone", none of four yet, "detail:Long
                       walk", "detail:Call Mum", "detail:Read before bed"),
                       streaks (challenges won on days, D-67: "challenge:Move three
                       days a week", the most 3-day weeks, counted with Run;
                       "challenge:Three weeks of stretching", which has ended; with
                       --social their boards, and Sam's Ten days a month to join;
                       with --spaces two in Morning run crew, one ended),
                       sittings (with --social: Jonas's yes said twice, one card, and his
                       Guitar used twice, a line each: /friends, person:Jonas/check-ins),
                       only:<names> (the account keeps only the trackers named, joined
                       by "+": library,only:Books is Home with trackers and none logged
                       day by day; refused with first-run, no-trackers and evening:<k>),
                       deleting:<state> (Delete account under way, whatever the address: question,
                       records, spaces, server, device, elsewhere, offline, limit, silent,
                       refused, deactivated, barred, scope, signin, busy, spaces-unread,
                       server-silent, device-stuck, …), deleted:<left> (its done page: nothing,
                       refused, deactivated, silent, spaces, other, stripe-pending, billing, …;
                       scripts/preview/deletion.mjs has them all; either goes with --accounts);
                       comma-separate to combine. first-run expects data-app="onboarding"
  --now <iso>          the fixture's moment AND the browser clock (default: the artboards'
                       ${ARTBOARD_NOW}; \`now\` is the real time; a bare date means local noon)
  --clock <iso|live>   the browser clock only (default: pinned to --now). \`live\` lets it run
  --tz <IANA>          the time zone for the fixture and the browser (default this machine's)
  --locale <tag>       the browser's language, for its figures and dates (default en-GB; de-DE, ar-EG)
  --expect <key>       fail unless every target lands on main[data-screen="<key>"]
  --expect-path <p>    fail unless every target ends at that address (a path, or a shortcut:
                       person:Mira), its path segments compared decoded (did%3Aplc%3A… is
                       did:plc:…); after a sign-in round trip the default is where the
                       steps started
  --click <text>       after load, click the button/link/tab/radio/checkbox/switch/option/
                       menuitem with that accessible name (else the first visible text
                       match; a choice card's hidden radio through its label, after 4s);
                       repeatable, in order. sel:<css> clicks a selector,
                       nth:<n>:<text> the n-th match (0-based), choose:<label>=<option>
                       picks an option in the native <select> with that label;
                       twice:<text> double-clicks, the second half wherever the control was
                       (--verbose says on what)
  --type <text>        type into the focused element
  --press <key>        press a key (Enter, Escape, Space, n, /)
  --swipe <css>=<dx>,<dy>  a step: a finger's drag from the middle of the first element
                       matching the selector, dx,dy px over about 130 ms, then let go (real
                       touch events, so the page sees pointerType "touch"; --size phone):
                       --swipe "[data-toast-region] > div=0,90" pushes a toast away; a few
                       px on a control is a finger's press, which shifts as a mouse's
                       doesn't: --swipe "[data-toast-region] button:has-text('Open')=7,6"
  --drag <css>=<dx>,<dy>   a step: the element held for half a second, carried dx,dy px in
                       about half a second and let go: a finger's with --size phone, a
                       mouse's on desktop. --click Edit --drag "li:has-text('Run')=0,260"
                       moves a tile of the board; --drag "…=0,260,hold" doesn't let go, so
                       the shot has the tile in the air
  --absent <text>      a step: fail if a button/link/tab/text field/… named exactly <text> shows
                       (~<text>: a name containing it, any case; re:<pattern>: a name matching
                       that regular expression); signed out:
                       --absent "re:^Follow\\b" --absent "~Unfollow" --absent "~Like" --absent ~More:
  --goto <path>        a step: move the loaded app to <path> (or a shortcut, checkin:evening)
                       without a reload, through the app's router (app/nav.js#go, else pushState
                       and popstate); in order with --click/--type/--press
  --upload <file>[,<file>…]  a step: put the files on the file input in the open dialog (the
                       import sheet's; else the page's, by its accept when several), then wait
                       while the dialog is aria-busy reading them (up to 15 s). A path from the
                       cwd (refused before the run if it isn't a file), or fixture:<name>, one
                       of scripts/preview/fixtures/'s samples (run-morning.gpx, run-archive.gpx,
                       rides.fit, broken.gpx) built for this run's --now and --tz
  --tag <suffix>       appended to the name: <name>-<tag>-<size>-<theme>.png
  --wait <ms>          extra settle time before the shot
  --motion <ms,...>    let motion run (no reduced motion: page transitions, sheets, a flow's
                       steps) and shoot frames that many ms after each --click, --press and
                       --goto starts: <name>-step<n>-<ms>ms-<size>-<theme>.png, then the shot
  --motion-rate <r>    play the app's motion at r times its speed (0.25: four times slower),
                       so the frames land mid-move: every --dur-* token over r (default 1)
  --full               full-page screenshot
  --safe-area [t,b]    stand in for a notch phone: sets --safe-top/--safe-bottom (default 59,34)
                       and tints the two bands iOS would cover
  --logged-out         nobody signed in: / shows the landing, a public page (a profile, a
                       tracker, a challenge, a check-in) reads in the public layout, any other
                       path the sign-in (create-account its own). The people's profiles, DIDs and
                       repos answer; the AppView stays dark unless --social. Signing in from a
                       step comes straight back signed in (the fake /oauth/login)
  --sign-in fail       it comes back refused instead, as when it is cancelled at the account's
                       host (implies --logged-out)
  --booting            hold /oauth/session open and shoot the boot screen in the shell
  --updating [reload]  a new build installing at launch: a fake service worker controls the page
                       and its update never finishes, so the launch update gate
                       (src/utils/updateGate.js) holds the boot screen; the shot waits until it
                       says "Updating the app". Signed in the shell's shape, with --logged-out the
                       plain page. \`--updating reload\`: once it says so the new build takes
                       control, the gate reloads behind the boot screen, and the build it loads
                       says it from its first frame and dissolves into the app (the shot is the
                       app; <name>-carried-… the reloaded boot screen when the harness catches it;
                       with --motion, <name>-reveal-<ms>ms-… frames from the reveal's start: the
                       words going, then the crossfade)
  --spaces [off|early] serve atproto Spaces (the space: grant, two spaces, /spaces/read);
                       \`--spaces off\` serves none, as plain runs do (no grant, no space XRPC), and
                       says so: a device where spaces don't work (ENABLE_SPACES off, another
                       host) for --variant private-fields, its snapshot without the parts.
                       \`--spaces early\`: a sign-in that may not keep check-ins, settings,
                       clocks or boards there yet (D-50). The file name says -with-spaces,
                       -spaces-off or -early
  --groups             serve Atmosphere Groups too (implies --spaces): a fake group
                       host with two groups, an invite, three groups that aren't yours (Tuesday
                       Track Club asks people in: track.groups.test), /groups/* (scripts/preview/groups.mjs)
  --group-session      with --groups: start signed in as Saturday Long Run
  --group-room <mode>  with --groups: whether you may start one on the app's host (D-73): how
                       many of the 7 days you have logged on (0 to 7), full (your one group) |
                       supporter-full (all 5) | stopped | fail. Without it you may
  --group-members <n>  with --groups: made-up people until Saturday Long Run, and the
                       private Morning run crew, have n members each
  --group-requests <n>  with --groups: n people waiting to join Saturday Long Run (0 to 400;
                       starts signed in as it, as --group-session does)
  --social             light the AppView up: a fake PostgREST with the social fixture (friends'
                       check-ins, likes, replies, follows, notifications, levels, standings,
                       discovery, supporters, referrals) and their profiles, DIDs and PDS repos
  --appview <mode>     the AppView misbehaving (implies --social): hold (no answer before the
                       shot: loading states) | error (every read 500) | empty (every read []) |
                       quiet (whoever the account follows has logged nothing for five days:
                       Friends opens on All, D-65)
  --pds <mode>[:who]   the people's PDS misbehaving (with --social or --logged-out): error (every
                       read 502: a page's failed state) | hold (no answer before the shot);
                       :<who> (mira, a name, handle or DID; alex) narrows it to that repo,
                       :<method> (listRecords, getRecord, describeRepo) to that read and
                       :<who>/<method> to both (hold:alex/listRecords: the record shows, its
                       entries wait). The account's own reads through the fake BFF are untouched
  --unread             with --social: every path opens with the five new notifications (the tab
                       badge, You's "5 new"); without it only /notifications does
  --fail-writes <k>    PDS writes through the fake BFF fail: 5xx (transient: they stay queued)
                       | 4xx (permanent: dropped, then a reload); :<collection> narrows it
                       (4xx:app.bsky.feed.post fails the composer's post alone)
  --accounts           this device has signed in with more accounts (P9.1): Mira Okafor, still
                       signed in here (a switch away), and Jonas Berg, signed out; signed out,
                       the sign-in page opens on Welcome back with all three. The file name
                       says -accounts
  --referral <who>     a pending referral from one of the fixture people (key, name, handle or
                       DID), as if the app was opened with ?ref=<handle>; mira:app, mira:challenge
                       or mira:group as if it was opened by an invite of hers (D-78); nobody, one
                       whose handle leads nowhere
  --referrals <n>      n people joined through the account's link (rows in trackerapp_referrals;
                       implies --social), so the invites page's count and ladder can be shot
  --invites <c>[/<j>]  what bringing friends has earned (D-78): c of the j who joined count, as 1/3 or
                       0 (brings --social and --referrals j; 3 or more, --stripe invites unless given)
  --share <T>[:trig]   tracker T posts to Bluesky as you log (its share config on, every log;
                       trig: cadence (default) | goal | record | streak) and preferences.
                       autoShareEnabled is true, so logging it opens the first post's preview
  --units <s>          the system figures are read in: metric | imperial (the account's
                       preferences.units; signed out the device's language instead) |
                       device:metric | device:imperial (only the device's language, en-GB or en-US,
                       leaving the account's unset). The file name says -units-<s>
  --time-format <f>    how times of day are written: 12h | 24h (the account's timeFormat, D-64;
                       without it 12-hour, the app's default). The file name says -<f>
  --stripe <mode>      the fake BFF's /api/stripe/status: off | configured | supporter | appstore
                       | appstore-ending (cancelled, not over yet) | patreon | ended (ten days ago)
                       | anisota | granted (full access without paying, D-55) | anisota-ended
  --access <mode>      this account keeps the list of people with full access (D-55; brings --stripe
                       granted unless it is given): list | alone (the only admin) | denied | fail.
                       With --social the people have faces and names: /settings/access
  --hosted-groups <mode>  the groups on our own group host (D-70; brings --groups, and --access list
                       unless --moderator is given): list | crowd (159 of them) | stale (last
                       counted five hours ago) | unset (no key: no counts) | nocount (the count
                       didn't come) | none | denied | fail. /settings/groups
  --usage <mode>       how much the app is used, for an admin (D-71; brings --access list): year |
                       new (its first week) | off (no sql/040 yet) | denied | fail. /settings/admin
  --feedback [mode]    the feedback board (D-61) over fake hosts: its records in the owner's, the
                       moderators' and the people's repos, the link index and the record cache
                       (feedback.mjs). Modes: open (the bare flag: a board with nine pieces of
                       feedback, the account one of the people), moderator, owner and setup (the
                       account owns the board; the dev server is started with
                       VITE_FEEDBACK_OWNER_DID), closed, empty, ask (a sign-in that may not
                       write feedback yet), partial, error. Targets: /feedback,
                       feedback:clock (an id or a title). --all lights it (open) by itself.
  --links <mode>       the public index of links (who follows the account, what mentions it; D-69),
                       faked in every run (links.mjs): error (it doesn't answer) | none (it knows
                       of nothing). --variant followers has a tracker that counts it
  --news [mode]        updates about the app (D-68): its own account's host, with a publication and
                       its documents (news.mjs). Modes: open (the bare flag: five updates, the
                       account only reads them), writer (@ethogram.app is signed in on this device
                       too, so the account can write), switch (writer, and @ethogram.app has still to
                       allow it), owner, setup and ask (the account is the one that publishes; the
                       dev server is started with VITE_NEWS_OWNER_DID), empty, error. Targets:
                       /updates, news:challenges (an id or a title), /updates/new,
                       edit-news:challenges. --all lights it (open) by itself.
  --community [mode]   community challenges (D-81): the ones in the app's own account's repo
                       (community.mjs). Modes: open (the bare flag: two running, one coming up,
                       two ended), switch (that account signed in on this device too), host (the
                       account in use hosts them: the dev server is started with
                       VITE_COMMUNITY_OWNER_DID), empty, error. With --social, people are in
                       them. Targets: /community, community:outside (an id or a name). --all
                       lights it (open) by itself.
  --limits <t>[/<b>]   what the app allows without supporting it (D-43): so many active trackers and
                       custom boards, as 5/1, 5 or -/1 (brings --stripe configured unless it is given)
  --prices <set>       what each plan costs in the same answer (D-47): usd (the default with --stripe:
                       $5 a month, $50 a year) | cents | jpy (tax included) | monthly (one plan)
                       | failed (neither price readable) | none (a backend from before prices)
  --report <mode>      the fake BFF's /moderation/report: sent (default) | not-set-up | signed-out
                       | rate-limited | error | hold (no answer before the shot: Send stays busy)
  --moderator          the account is a moderator (D-66; brings --social): the menus that carry
                       Report gain Hide for everyone, Keep off feeds and Stop showing, and
                       /settings/moderation has a queue of reports. An action changes what the
                       fake index answers from then on
  --moderated <marks>  what a moderator did before the page opened (brings --social), a comma
                       list: stop:<person> | limit:<person> | hide:detail:<person>/<tracker> |
                       hide:activity:<person>[/<tracker>] | hide:challenge:<Name>. Without
                       --moderator the viewer is anyone else: "This … isn’t available"
  --terms <mode>       what the fake BFF says about the terms (D-40): accepted | due (the step
                       that asks: data-app="terms", main[data-screen="accept-terms"]; the legal
                       pages still open) | fail (due, and Agree and continue isn't kept). Without
                       it the backend keeps no acceptances and nobody is asked
  --email <mode>       a fake BFF that keeps addresses (D-41) and what /account/email answers:
                       kept | news (the newsletter on) | unconfirmed | none (no address kept) |
                       fail. With an address Settings gets its Email newsletter and Email
                       notifications rows; with --terms due the terms screen says so, and
                       offers the newsletter's tick where an address is kept
  --bsky-profile       an app.bsky.actor.profile record in the account's own repo
  --pictures           everyone has a Bluesky picture, Mira one of her own here, and --variant
                       library's books and films their covers; the account's host is one of
                       Bluesky's. Each a flat colour, the same at any size (pictures.mjs)
  --offline            take the browser offline once the app has booted and loaded (implies
                       --preload)
  --preload            once loaded, import every lazy screen the route table uses (and the log
                       sheet, report sheet, landing), as the PWA precache would have them
  --no-preload         don't, even with --offline (a step to an unloaded screen meets the route error)
  --ahead              with steps: let the app load its other screens ahead in the background, as a
                       launch does (a run with steps holds that back, so a step waits only for
                       what it opened)
  --cold               no store snapshot (tracker-cache-v2-<did> seeded empty): the app waits for its
                       first load
  --first-load <mode>  the account's first load goes wrong: fail (each of its collections' first
                       listRecords answers 503; Try again then loads) | hold (its reads held until
                       the shot). Implies --cold
  --no-cold            keep the snapshot under --first-load (only a link to a record the snapshot
                       lacks shows it: it didn't load, rather than gone)
  --no-shortcuts       turn the device's keyboard shortcuts off (tracker-keyboard-shortcuts)
  --axe [notes]        run axe-core on each shot (after its steps, just before the shot): WCAG
                       2.0/2.1/2.2 A and AA rules (a violation is a problem; \`--axe notes\` makes
                       them notes) and best practice (notes), colour contrast in the theme shot;
                       writes <shot>.axe.json beside the PNG. Needs axe-core: \`npm i --no-save
                       --no-package-lock axe-core\`, or AXE_CORE=<path to axe.min.js>
  --aria               write <shot>.aria.txt (after the shot): the accessibility tree a screen
                       reader is given (Playwright's ariaSnapshot of <body>, inert subtrees left
                       out), for spot checks
  --focus-walk [n] [notes]
                       after the shot, Tab from the top through up to n stops (default 60):
                       each stop's role, name, tag, box, in the viewport or not, its focus ring
                       (computed styles against the page unfocused) and whether a fixed or
                       sticky element covers it; writes <shot>.focus.json. No visible ring, covered,
                       off-screen or a keyboard trap is a problem (\`notes\`: a note). Stops
                       at the first stop again or when focus leaves the page
                       (node scripts/preview/a11y-report.mjs <dir> gathers every .axe.json and
                       .focus.json under <dir> into <dir>/a11y-report.md)
  --jobs <n>           browser contexts in parallel (default 4)
  --list               print each target's file name, path and expected screen, and exit
                       (nothing is shot)
  --out <dir>          default scripts/preview/out
  --keep               keep the dev server running on exit (prints the URL)
  --writes             write <out>/writes.jsonl: every PDS write the app made through the fake
                       BFF, whole, one JSON line each ({ shot, status, xrpc, public, space?,
                       collection, rkey, record }; public false for a write into a space; group
                       the DID on one made as an Atmosphere Group), so a privacy check can grep
                       the public writes and posts
  --verbose            echo every console message, page error and failed request, every write,
                       where each --goto landed, and each page a listRecords on the people's
                       PDS answered

Env
  AXE_CORE      axe.min.js (or the axe-core folder) for --axe, when it isn't in node_modules
  PREVIEW_URL   reuse an already-running dev server instead of spawning one. It MUST have
                been started with VITE_BACKEND_URL=<that origin>/__bff (and, for --social,
                VITE_SUPABASE_URL=<that origin>/__appview and any VITE_SUPABASE_ANON_KEY;
                without --social, not that one). The run reads them back and refuses a
                server that doesn't match.
`.trim()

// --size <w> or <w>x<h> (a width other than the named ones, 320 to 2560):
// a desktop-like context (1x, no touch) at that width, 800 tall unless given.
// The file name says the width (profile-1100-light.png). Registered as the
// flags are read, so splitWords sees it as a size like any other.
function addCustomSizes(value) {
  for (const w of String(value || '').split(',').map((x) => x.trim())) {
    const m = /^(\d{3,4})(?:x(\d{3,4}))?$/.exec(w)
    if (!m || SIZE_WORDS[w] || SIZES[w]) continue
    const width = Number(m[1])
    const height = Number(m[2] || 800)
    if (width < 320 || width > 2560 || height < 320 || height > 2560) throw new Error(`--size ${w}: a width (and height) from 320 to 2560`)
    SIZES[w] = { viewport: { width, height }, deviceScaleFactor: 1, isMobile: false, hasTouch: false }
  }
}

function splitWords(value, words, valid, flag) {
  const out = []
  for (const w of String(value || '').split(',').map((s) => s.trim()).filter(Boolean)) {
    const set = words[w] || [w]
    for (const x of set) {
      if (!valid.includes(x)) throw new Error(`${flag} ${w}: want ${[...valid, ...Object.keys(words)].join(' | ')}`)
      if (!out.includes(x)) out.push(x)
    }
  }
  if (!out.length) throw new Error(`${flag} needs a value`)
  return out
}

function parseArgs(argv) {
  const o = {
    targets: [],
    steps: [],
    wait: 0,
    motion: null, // --motion: [ms, ...]
    motionRate: 1,
    full: false,
    sizes: null,
    themes: null,
    os: 'light',
    tag: '',
    variant: null,
    now: null,
    clock: null,
    tz: null,
    locale: 'en-GB',
    expect: null,
    expectPath: null,
    spaces: false,
    spacesEarly: false, // --spaces early: the sign-in predates D-50's collections
    spacesOff: false, // --spaces off: none served, and said so (private-fields)
    groups: false,
    groupSession: false,
    groupRoom: null,
    groupMembers: 0,
    groupRequests: null,
    social: false,
    appview: null,
    pds: null,
    failWrites: null,
    unread: false,
    referral: null,
    referrals: 0,
    invites: null, // --invites: { counted, joined }
    share: null,
    units: null, // --units: { system, device }
    timeFormat: null, // --time-format
    stripe: null,
    limits: null,
    feedback: null,
    links: null,
    news: null,
    community: null,
    prices: null,
    report: null,
    access: null,
    hostedGroups: null, // --hosted-groups: the groups on our own host (D-70)
    usage: null,
    moderator: false, // --moderator: the account is a moderator (D-66)
    moderated: null, // --moderated: the marks as given, parsed when the fixture is built
    terms: null,
    email: null,
    bskyProfile: false,
    pictures: false,
    accounts: false,
    offline: false,
    preload: null, // null: as --offline says
    cold: null, // null: as --first-load says
    firstLoad: null,
    loggedOut: false,
    signIn: null,
    booting: false,
    updating: false,
    shortcuts: true,
    axe: null, // --axe: { notes }
    aria: false,
    focusWalk: null, // --focus-walk: { n, notes }
    all: false,
    jobs: 4,
    list: false,
    keep: false,
    verbose: false,
    writes: false, // --writes: <out>/writes.jsonl
    help: false,
  }
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i]
    const val = () => {
      const v = argv[++i]
      if (v == null) throw new Error(`${a} needs a value`)
      return String(v)
    }
    if (a === '--all') o.all = true
    else if (a === '--size') {
      const v = val()
      addCustomSizes(v)
      o.sizes = splitWords(v, SIZE_WORDS, Object.keys(SIZES), '--size')
    }
    else if (a === '--theme') o.themes = splitWords(val(), THEME_WORDS, THEMES, '--theme')
    else if (a === '--os') {
      o.os = val()
      if (!['light', 'dark'].includes(o.os)) throw new Error('--os must be light | dark')
    } else if (a === '--variant') o.variant = val()
    else if (a === '--now') o.now = val()
    else if (a === '--clock') {
      // `--clock` alone is the default (pinned to the fixture's moment).
      const next = argv[i + 1]
      o.clock = next && (/^\d{4}-\d{2}-\d{2}/.test(next) || ['live', 'now', 'artboard'].includes(next)) ? argv[++i] : 'fixture'
    } else if (a === '--tz') o.tz = val()
    else if (a === '--locale') o.locale = val()
    else if (a === '--expect') o.expect = val()
    else if (a === '--expect-path') o.expectPath = val()
    else if (a === '--wait') o.wait = Number(val()) || 0
    else if (a === '--motion') {
      o.motion = val().split(',').map((x) => Number(x.trim())).filter((n) => Number.isFinite(n) && n >= 0).sort((x, y) => x - y)
      if (!o.motion.length) throw new Error('--motion needs a list of ms: --motion 0,120,240')
    } else if (a === '--motion-rate') {
      o.motionRate = Number(val())
      if (!(o.motionRate > 0)) throw new Error('--motion-rate must be above 0')
    }
    else if (a === '--full') o.full = true
    else if (a === '--out') o.outDir = resolve(val())
    else if (a === '--click') o.steps.push({ kind: 'click', arg: val() })
    else if (a === '--type') o.steps.push({ kind: 'type', arg: val() })
    else if (a === '--press') o.steps.push({ kind: 'press', arg: val() })
    else if (a === '--swipe') {
      // "<css>=<dx>,<dy>": the selector may hold an "=", so split on the last.
      const v = val()
      const m = /^(.*)=(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)$/.exec(v)
      if (!m || !m[1].trim()) throw new Error('--swipe needs "<css selector>=<dx>,<dy>": --swipe "[data-toast-region] > div=0,90"')
      o.steps.push({ kind: 'swipe', arg: v, sel: m[1].trim(), dx: Number(m[2]), dy: Number(m[3]) })
    }
    else if (a === '--drag') {
      const v = val()
      const m = /^(.*)=(-?\d+(?:\.\d+)?),(-?\d+(?:\.\d+)?)(,hold)?$/.exec(v)
      if (!m || !m[1].trim()) throw new Error('--drag needs "<css selector>=<dx>,<dy>[,hold]": --drag "li:has-text(\'Run\')=0,260"')
      o.steps.push({ kind: 'drag', arg: v, sel: m[1].trim(), dx: Number(m[2]), dy: Number(m[3]), hold: !!m[4] })
    }
    else if (a === '--goto') o.steps.push({ kind: 'goto', arg: val() })
    else if (a === '--upload') {
      // Checked now (a missing file refused before anything starts); a
      // fixture:<name> sample is built once the run's moment is known.
      const v = val()
      o.steps.push({ kind: 'upload', arg: v, files: parseUpload(v) })
    }
    else if (a === '--absent') {
      const v = val()
      absentName(v) // a pattern that isn't one is refused now, not mid-run
      o.steps.push({ kind: 'absent', arg: v })
    }
    else if (a === '--tag') o.tag = val().replace(/[^A-Za-z0-9_-]+/g, '-')
    else if (a === '--safe-area') {
      // A notch phone's insets: iPhone 15 Pro is 59pt above, 34pt below.
      const m = /^(\d+),(\d+)$/.exec(String(argv[i + 1] || ''))
      if (m) {
        i++
        o.safeArea = { top: Number(m[1]), bottom: Number(m[2]) }
      } else o.safeArea = { top: 59, bottom: 34 }
    } else if (a === '--spaces') {
      // `--spaces off` (P8.3): the word is the flag's, never a target.
      const { mode, next } = parseSpaces(argv, i)
      i = next
      o.spaces = mode !== 'off'
      o.spacesOff = mode === 'off'
      o.spacesEarly = mode === 'early'
    } else if (a === '--groups') {
      o.groups = true
      o.spaces = true
    } else if (a === '--group-session') {
      o.groupSession = true
      o.groups = true
      o.spaces = true
    } else if (a === '--group-room') {
      o.groupRoom = val()
      if (!/^([0-7]|full|supporter-full|stopped|fail)$/.test(o.groupRoom)) throw new Error('--group-room takes a number of days from 0 to 7, full, supporter-full, stopped or fail')
      o.groups = true
      o.spaces = true
    } else if (a === '--group-members') {
      o.groupMembers = Number(val())
      if (!Number.isInteger(o.groupMembers) || o.groupMembers < 3 || o.groupMembers > 1000) throw new Error('--group-members takes a whole number from 3 to 1000')
      o.groups = true
      o.spaces = true
    }
    else if (a === '--group-requests') {
      o.groupRequests = Number(val())
      if (!Number.isInteger(o.groupRequests) || o.groupRequests < 0 || o.groupRequests > 400) throw new Error('--group-requests takes a whole number from 0 to 400')
      o.groupSession = true
      o.groups = true
      o.spaces = true
    }
    else if (a === '--social') o.social = true
    else if (a === '--appview') {
      o.appview = val()
      if (!APPVIEW_MODES.includes(o.appview)) throw new Error(`--appview must be ${APPVIEW_MODES.join(' | ')}`)
      o.social = true // the AppView only answers with the fake one lit
    } else if (a === '--pds') o.pds = parsePds(val())
    else if (a === '--fail-writes') o.failWrites = parseFailWrites(val())
    else if (a === '--unread') o.unread = true
    else if (a === '--accounts') o.accounts = true
    else if (a === '--referral') o.referral = val()
    else if (a === '--referrals') {
      o.referrals = parseReferrals(val())
      o.social = true // the count is an AppView read: only the fake one answers it
    } else if (a === '--invites') {
      o.invites = parseInvites(val())
      o.referrals = o.invites.joined
      o.social = true // who they are is the fake people's
    } else if (a === '--share') o.share = parseShare(val())
    else if (a === '--units') o.units = parseUnits(val())
    else if (a === '--time-format') {
      o.timeFormat = val()
      if (!TIME_FORMATS.includes(o.timeFormat)) throw new Error(`--time-format must be ${TIME_FORMATS.join(' | ')}`)
    }
    else if (a === '--stripe') {
      o.stripe = val()
      if (!STRIPE_MODES.includes(o.stripe)) throw new Error(`--stripe must be ${STRIPE_MODES.join(' | ')}`)
    } else if (a === '--limits') o.limits = parseLimits(val())
    else if (a === '--community') {
      // The mode is optional, as --news's.
      const word = COMMUNITY_MODES.includes(argv[i + 1]) ? argv[++i] : null
      o.community = parseCommunity(word)
    } else if (a === '--news') {
      // As --feedback: the word after it is the flag's, never a target.
      const word = NEWS_MODES.includes(argv[i + 1]) ? argv[++i] : null
      o.news = parseNews(word)
    } else if (a === '--feedback') {
      // `--feedback moderator`: the word is the flag's, never a target.
      const word = FEEDBACK_MODES.includes(argv[i + 1]) ? argv[++i] : null
      o.feedback = parseFeedback(word)
    }
    else if (a === '--links') {
      o.links = val()
      if (!LINK_MODES.includes(o.links)) throw new Error(`--links must be ${LINK_MODES.join(' | ')}`)
    }
    else if (a === '--prices') {
      o.prices = val()
      if (!PRICE_MODES.includes(o.prices)) throw new Error(`--prices must be ${PRICE_MODES.join(' | ')}`)
    }
    else if (a === '--report') {
      o.report = val()
      if (!REPORT_MODES.includes(o.report)) throw new Error(`--report must be ${REPORT_MODES.join(' | ')}`)
    } else if (a === '--access') {
      o.access = val()
      if (!ACCESS_MODES.includes(o.access)) throw new Error(`--access must be ${ACCESS_MODES.join(' | ')}`)
    } else if (a === '--hosted-groups') {
      o.hostedGroups = val()
      if (!HOSTED_MODES.includes(o.hostedGroups)) throw new Error(`--hosted-groups must be ${HOSTED_MODES.join(' | ')}`)
      o.groups = true // the host's groups open, and say their names
      o.spaces = true
    } else if (a === '--usage') {
      o.usage = val()
      if (!USAGE_MODES.includes(o.usage)) throw new Error(`--usage must be ${USAGE_MODES.join(' | ')}`)
    } else if (a === '--moderator') {
      o.moderator = true
      o.social = true // the index is where it is enforced
    } else if (a === '--moderated') {
      o.moderated = val()
      parseMarks(o.moderated) // a bad mark is said before anything is launched
      o.social = true
    } else if (a === '--terms') {
      o.terms = val()
      if (!TERMS_MODES.includes(o.terms)) throw new Error(`--terms must be ${TERMS_MODES.join(' | ')}`)
    } else if (a === '--email') {
      o.email = val()
      if (!EMAIL_MODES.includes(o.email)) throw new Error(`--email must be ${EMAIL_MODES.join(' | ')}`)
    } else if (a === '--bsky-profile') o.bskyProfile = true
    else if (a === '--pictures') o.pictures = true
    else if (a === '--offline') o.offline = true
    else if (a === '--preload') o.preload = true
    else if (a === '--no-preload') o.preload = false
    else if (a === '--ahead') o.ahead = true
    else if (a === '--cold') o.cold = true
    else if (a === '--no-cold') o.cold = false
    else if (a === '--first-load') o.firstLoad = parseFirstLoad(val())
    else if (a === '--logged-out') o.loggedOut = true
    else if (a === '--sign-in') {
      if (val() !== 'fail') throw new Error('--sign-in takes fail')
      o.signIn = 'fail'
      o.loggedOut = true
    }
    else if (a === '--booting') o.booting = true
    else if (a === '--updating') {
      // `--updating reload`: the word is the flag's, never a target.
      const { mode, next } = parseUpdating(argv, i)
      i = next
      o.updating = mode
    }
    else if (a === '--no-shortcuts') o.shortcuts = false
    else if (a === '--axe' || a === '--focus-walk') {
      const { value, next } = parseA11yFlag(argv, i)
      i = next
      if (a === '--axe') o.axe = value
      else o.focusWalk = value
    } else if (a === '--aria') o.aria = true
    else if (a === '--jobs') o.jobs = Math.max(1, Math.min(8, Number(val()) || 1))
    else if (a === '--list') o.list = true
    else if (a === '--keep') o.keep = true
    else if (a === '--verbose') o.verbose = true
    else if (a === '--writes') o.writes = true
    else if (a === '-h' || a === '--help') o.help = true
    else if (a.startsWith('--')) throw new Error(`Unknown flag ${a} (see --help)`)
    else o.targets.push(a)
  }
  if (o.loggedOut && o.booting) throw new Error('--logged-out and --booting do not go together')
  // --first-load is the signed-in account's first load: nothing to load
  // signed out, and --booting never gets that far.
  if (o.firstLoad && (o.loggedOut || o.booting)) throw new Error(`--first-load does not go with ${o.loggedOut ? '--logged-out' : '--booting'}`)
  // --pds is the people's PDS: it answers only with their repos served.
  if (o.pds && !o.social && !o.loggedOut && !o.all) throw new Error("--pds needs --social or --logged-out: only then does the people's PDS answer")
  // --first-load implies --cold (no snapshot to paint) unless --no-cold;
  // --offline implies --preload (the screens' chunks fetched while online)
  // unless --no-preload.
  if (o.cold == null) o.cold = !!o.firstLoad
  if (o.preload == null) o.preload = o.offline
  if (o.all && o.firstLoad) throw new Error('--all checks every route lands on its screen; --first-load keeps them from loading (shoot the routes you want instead)')
  // --variant deleting:<state> | deleted:<left>: the harness's own word, not
  // the fixture's (deletion.mjs).
  const del = parseDeletion(o.variant)
  o.deletion = del.deletion
  o.variant = del.rest
  if (o.deletion?.spaces) o.spaces = true
  if (o.all && o.deletion) throw new Error(`--all --variant ${deletionName(o.deletion)}: it is drawn at every address; shoot it at one`)
  // --variant private-fields: its parts live in the personal space, so it
  // needs it served (--spaces) or said not to be (--spaces off).
  const pfProblem = privateFieldsProblem({ variant: o.variant, spaces: o.spaces, spacesOff: o.spacesOff, variantFlags: fixtureVariantFlags })
  if (pfProblem) throw new Error(pfProblem)
  if (o.all) {
    // --all --variant <v>: every row shot with the variant too (allJobs'
    // withVariant). One that takes away what the rows open (the account's
    // trackers, challenges, areas or check-ins) can't be.
    const away = o.variant ? [...fixtureVariantFlags(o.variant)].filter((f) => ALL_TAKES_AWAY.includes(f) || f.startsWith('only:')) : []
    if (away.length) throw new Error(`--all --variant ${o.variant}: ${away.join(', ')} takes away what the route table opens (Run, Autumn kilometres, Body, the check-ins); shoot the routes you want instead`)
    const clash = [
      o.targets.length && 'targets',
      o.steps.length && '--click/--type/--press/--swipe/--drag/--goto/--absent/--upload',
      o.loggedOut && '--logged-out',
      o.booting && '--booting',
      o.updating && '--updating',
      o.expect && '--expect',
      o.expectPath && '--expect-path',
    ].filter(Boolean)
    if (clash.length) throw new Error(`--all brings its own routes and scenarios; drop ${clash.join(', ')}`)
  }
  o.sizes ||= o.all ? SIZE_WORDS.both : ['phone']
  o.themes ||= o.all ? THEME_WORDS.both : ['light']
  if (!o.targets.length) o.targets = ['/']
  return o
}

// A moment from the command line: an ISO date-time read as LOCAL time (no
// zone), `artboard`, or `now`. A bare date is that day's local noon.
function parseMoment(s, flag) {
  if (s === 'now') return new Date()
  const text = s === 'artboard' ? ARTBOARD_NOW : /^\d{4}-\d{2}-\d{2}$/.test(s) ? `${s}T12:00` : s
  const d = new Date(text)
  if (Number.isNaN(d.getTime())) throw new Error(`${flag} ${s}: not a date-time (try 2026-10-18T20:20)`)
  return d
}

// ------------------------------------------------------------------- dev server

function freePort() {
  return new Promise((res, rej) => {
    const s = createServer()
    s.on('error', rej)
    s.listen(0, '127.0.0.1', () => {
      const { port } = s.address()
      s.close(() => res(port))
    })
  })
}

async function waitForServer(url, timeoutMs = 90_000) {
  const deadline = Date.now() + timeoutMs
  while (Date.now() < deadline) {
    try {
      const r = await fetch(url, { redirect: 'manual' })
      if (r.status < 500) return true
    } catch {}
    await sleep(250)
  }
  return false
}

async function startDevServer(port, { keep = false, social = false, feedbackOwner = '', newsOwner = '', communityOwner = '' } = {}) {
  const origin = `http://127.0.0.1:${port}`
  // Vite itself, not `npm run dev`: npm would sit between us and vite, and
  // killing npm leaves vite running (re-parented to init, holding its port).
  // It also gets its own process group, so the teardown can take down
  // anything it spawned with it (stopDevServer).
  const child = spawn(process.execPath, [join(ROOT, 'node_modules', 'vite', 'bin', 'vite.js'), '--port', String(port), '--strictPort', '--host', '127.0.0.1'], {
    cwd: ROOT,
    detached: process.platform !== 'win32',
    env: {
      ...process.env,
      // Auth goes through the fake BFF on this very origin (no CORS, no preflight).
      VITE_USE_BACKEND_OAUTH: 'true',
      VITE_BACKEND_URL: `${origin}${BFF_PATH}`,
      VITE_APP_URL: origin,
      // Supabase stays UNSET on purpose: src/services/supabase.js then exports
      // null and every AppView read degrades to empty, which is exactly the
      // app's real "consumer not deployed yet" state. (Requests to *.supabase.co
      // are stubbed too, in case someone sets these.) --social points it at
      // the fake AppView on this same origin (appview.mjs).
      VITE_SUPABASE_URL: social ? `${origin}${APPVIEW_PATH}` : process.env.VITE_SUPABASE_URL || '',
      VITE_SUPABASE_ANON_KEY: social ? APPVIEW_ANON_KEY : process.env.VITE_SUPABASE_ANON_KEY || '',
      VITE_PATREON_URL: '',
      // --feedback owner | setup: the sample account owns the feedback board.
      VITE_FEEDBACK_OWNER_DID: feedbackOwner,
      // --news owner | setup | ask: the sample account publishes the updates.
      VITE_NEWS_OWNER_DID: newsOwner,
      // --community host: and hosts the community challenges.
      VITE_COMMUNITY_OWNER_DID: communityOwner,
      BROWSER: 'none',
    },
    stdio: ['ignore', 'pipe', 'pipe'],
  })
  let log = ''
  child.stdout.on('data', (b) => (log += b.toString()))
  child.stderr.on('data', (b) => (log += b.toString()))
  child.on('exit', (code) => {
    // Vite answers our own SIGTERM with 143; only an exit we didn't ask for is news.
    if (code && !child.stopping) process.stderr.write(`\n[dev server exited ${code}]\n${log}\n`)
  })
  // A Ctrl-C or a crash of this script must not leave the server behind
  // (unless --keep asked for it).
  if (!keep) {
    const onExit = () => stopDevServer({ child })
    process.once('exit', onExit)
    for (const sig of ['SIGINT', 'SIGTERM']) process.once(sig, () => (onExit(), process.exit(130)))
  }
  const up = await waitForServer(origin)
  if (!up) {
    stopDevServer({ child })
    throw new Error(`Dev server never came up on ${origin}\n${log}`)
  }
  return { origin, child, getLog: () => log }
}

// Stop the dev server and its process group (vite and anything it spawned).
function stopDevServer(server) {
  const child = server?.child
  if (!child || child.exitCode != null || child.killed) return
  child.stopping = true
  try {
    if (process.platform !== 'win32') process.kill(-child.pid, 'SIGTERM')
    else child.kill('SIGTERM')
  } catch {
    try {
      child.kill('SIGTERM')
    } catch {}
  }
}

// --------------------------------------------------------------- the fake PDS

// An in-memory repo keyed collection → rkey → { uri, cid, value }. Writes land
// here, so anything logged during a preview session reads back consistently.
// A new collection needs no change here: add its rows to fixture.records.
function makeRepo(fixture) {
  const repo = new Map()
  for (const [collection, rows] of Object.entries(fixture.records)) {
    const m = new Map()
    for (const r of rows) m.set(r.uri.split('/').pop(), { ...r })
    repo.set(collection, m)
  }
  const col = (c) => {
    if (!repo.has(c)) repo.set(c, new Map())
    return repo.get(c)
  }
  let seq = 0
  return {
    list: (c) => [...col(c).values()],
    get: (c, rkey) => col(c).get(rkey) || null,
    put(c, rkey, value) {
      const row = { uri: `at://${fixture.did}/${c}/${rkey}`, cid: `bafyreipreview${(++seq).toString(36)}`, value }
      col(c).set(rkey, row)
      return row
    },
    del: (c, rkey) => col(c).delete(rkey),
    collections: () => [...repo.entries()].filter(([, m]) => m.size).map(([c]) => c),
  }
}

// An in-memory permissioned side: space -> repo did -> collection -> rows,
// plus the space list, each space's policy and its members. Exactly what
// com.atproto.space.* and com.atproto.memberspace.* are asked for. Null unless
// --spaces was passed, in which case nothing below ever runs.
function makeSpaceRepo(sf) {
  if (!sf) return null
  const K = (s, d, c) => `${s}\u0000${d}\u0000${c}`
  const data = new Map()
  for (const [space, byRepo] of Object.entries(sf.repos)) {
    for (const [repoDid, byCol] of Object.entries(byRepo)) {
      for (const [collection, rows] of Object.entries(byCol)) {
        const m = new Map()
        for (const r of rows) m.set(r.rkey, { ...r })
        data.set(K(space, repoDid, collection), m)
      }
    }
  }
  const spaces = new Map(sf.spaces.map((x) => [x.uri, { policy: { $type: 'com.atproto.memberspace.policy', publishPolicy: true, publishMembers: true }, ...x }]))
  const members = new Map(Object.entries(sf.members).map(([u, l]) => [u, l.map((m) => ({ ...m }))]))
  const col = (s, d, c) => {
    const k = K(s, d, c)
    if (!data.has(k)) data.set(k, new Map())
    return data.get(k)
  }
  let seq = 0
  return {
    spaceList: () => [...spaces.values()],
    policyOf: (uri) => spaces.get(uri)?.policy || null,
    setPolicy(uri, policy) {
      if (spaces.has(uri)) spaces.get(uri).policy = policy
    },
    addSpace(uri, type, skey, policy) {
      spaces.set(uri, { uri, type, skey, policy })
      if (!members.has(uri)) members.set(uri, [])
    },
    delSpace(uri) {
      spaces.delete(uri)
      members.delete(uri)
    },
    members: (u) => members.get(u) || [],
    putMember(u, did, read, write) {
      const l = members.get(u) || []
      const i = l.findIndex((m) => m.did === did)
      if (i >= 0) l[i] = { did, read, write }
      else l.push({ did, read, write })
      members.set(u, l)
    },
    removeMember(u, did) {
      members.set(u, (members.get(u) || []).filter((m) => m.did !== did))
    },
    // With no collection, everything that repo holds in the space.
    list: (s, d, c) => (c ? [c] : [...data.keys()].filter((k) => k.startsWith(K(s, d, ''))).map((k) => k.split('\u0000')[2]).sort()).flatMap((name) => [...col(s, d, name).values()].map((r) => ({ ...r, collection: name }))),
    get: (s, d, c, rkey) => col(s, d, c).get(rkey) || null,
    put(s, d, c, rkey, value) {
      const row = { rkey, cid: `bafyreipreviewspace${(++seq).toString(36)}`, collection: c, value }
      col(s, d, c).set(rkey, row)
      // listSpaces answers the spaces the account holds a repo in: writing
      // into a new one (a confirmation in a group just joined) adds it.
      if (d === sf.did && !spaces.has(s)) {
        const parts = s.slice('at:space/'.length).split('/')
        spaces.set(s, { uri: s, type: parts[1], skey: parts[2] })
      }
      return row
    },
    del: (s, d, c, rkey) => col(s, d, c).delete(rkey),
    // Every record of one collection one repo holds, in any space (the fake
    // group host lists the invites a group has out this way).
    byRepo(d, c) {
      const out = []
      for (const [k, m] of data) {
        const [sp, repoDid, coll] = k.split('\u0000')
        if (repoDid !== d || coll !== c) continue
        for (const r of m.values()) out.push({ space: sp, rkey: r.rkey, value: r.value })
      }
      return out
    },
    // Every member repo's records in one space — what the backend's credential
    // dance returns from POST /spaces/read (there is no firehose for this).
    // A memberspace that publishes its members has them as records in the
    // authority's repo (com.atproto.memberspace.member, keyed by DID); `only`
    // narrows to the repos a caller named (`dids`).
    across(s, collections, only = null) {
      const want = collections && collections.length ? new Set(collections) : null
      const keep = only && only.length ? new Set(only) : null
      const out = []
      const dids = new Set()
      for (const [k, m] of data) {
        const [sp, repoDid, c] = k.split('\u0000')
        if (sp !== s) continue
        if (keep && !keep.has(repoDid)) continue
        dids.add(repoDid)
        if (want && !want.has(c)) continue
        for (const r of m.values()) {
          out.push({ uri: `${sp}/${repoDid}/${c}/${r.rkey}`, cid: r.cid, rkey: r.rkey, did: repoDid, space: sp, collection: c, value: r.value })
        }
      }
      const authority = s.slice('at:space/'.length).split('/')[0]
      const MEMBER = 'com.atproto.memberspace.member'
      if ((!want || want.has(MEMBER)) && (!keep || keep.has(authority)) && spaces.get(s)?.policy?.publishMembers) {
        for (const m of members.get(s) || []) {
          out.push({ uri: `${s}/${authority}/${MEMBER}/${m.did}`, cid: 'bafyreipreviewmember', rkey: m.did, did: authority, space: s, collection: MEMBER, value: { $type: MEMBER, read: m.read, write: m.write } })
        }
      }
      return { records: out, members: [...dids] }
    },
  }
}

const json = (body, status = 200) => ({
  status,
  contentType: 'application/json',
  headers: { 'cache-control': 'no-store' },
  body: JSON.stringify(body),
})
const ok = (data) => json({ success: true, data })
// The BFF signals XRPC failures in the BODY (`success:false`), so a 200 here is
// correct AND keeps the browser from logging "Failed to load resource" for the
// perfectly normal RecordNotFound on an absent singleton.
const fail = (error, code) => json({ success: false, error, code }, 200)

function handleXrpc(repo, fixture, method, params, body, spaces) {
  // --- atproto Spaces (only when --spaces): the permissioned repo the app
  // reaches through the same BFF proxy. Without the flag these fall through to
  // the default empty success, which is what a PDS with no Spaces support
  // effectively is — and probeSupport never even gets here, because
  // /oauth/session reports no `space:` grant.
  if (spaces && (method.startsWith('com.atproto.space.') || method.startsWith('com.atproto.memberspace.'))) {
    switch (method) {
      case 'com.atproto.space.listSpaces':
        return ok({ spaces: spaces.spaceList().filter((x) => !params.spaceType || x.type === params.spaceType).map((x) => ({ space: x.uri })) })
      case 'com.atproto.space.listRecords': {
        const rows = spaces.list(params.space, params.repo, params.collection)
        const limit = Math.max(1, Math.min(1000, Number(params.limit) || 50))
        const start = Number(params.cursor) || 0
        return ok({
          records: rows.slice(start, start + limit).map((r) => ({
            uri: `${params.space}/${params.repo}/${r.collection}/${r.rkey}`,
            cid: r.cid,
            rkey: r.rkey,
            collection: r.collection,
            value: r.value,
          })),
          cursor: start + limit < rows.length ? String(start + limit) : undefined,
        })
      }
      case 'com.atproto.space.getRecord': {
        const row = spaces.get(params.space, params.repo, params.collection, params.rkey)
        if (!row) return fail(`Could not locate record: ${params.collection}/${params.rkey}`, 'RecordNotFound')
        return ok({ uri: `${params.space}/${params.repo}/${params.collection}/${row.rkey}`, cid: row.cid, value: row.value })
      }
      case 'com.atproto.space.putRecord':
      case 'com.atproto.space.createRecord': {
        const rkey = body.rkey || `preview${Math.random().toString(36).slice(2, 12)}`
        const row = spaces.put(body.space, body.repo || fixture.did, body.collection, rkey, body.record)
        return ok({ uri: `${body.space}/${body.repo || fixture.did}/${body.collection}/${rkey}`, cid: row.cid })
      }
      case 'com.atproto.space.deleteRecord':
        spaces.del(body.space, body.repo || fixture.did, body.collection, body.rkey)
        return ok({})
      case 'com.atproto.space.createSpace': {
        if (!body.policy?.$type) return fail('policy is required', 'InvalidRequest')
        const skey = body.skey || `preview${Math.random().toString(36).slice(2, 10)}`
        const space = `at:space/${fixture.did}/${body.spaceType}/${skey}`
        if (spaces.spaceList().some((x) => x.uri === space)) return fail('Space already exists', 'SpaceAlreadyExists')
        spaces.addSpace(space, body.spaceType, skey, body.policy)
        return ok({ space })
      }
      case 'com.atproto.space.getSpace':
        return ok({ space: params.space, policy: spaces.policyOf(params.space) })
      case 'com.atproto.space.updateSpace':
        spaces.setPolicy(body.space, body.policy)
        return ok({})
      case 'com.atproto.space.deleteSpace':
        spaces.delSpace(body.space)
        return ok({})
      case 'com.atproto.memberspace.putMembers':
        for (const m of body.members || []) spaces.putMember(body.space, m.did, m.read !== false, m.write !== false)
        return ok({})
      case 'com.atproto.memberspace.removeMembers':
        for (const d of body.dids || []) spaces.removeMember(body.space, d)
        return ok({})
      case 'com.atproto.memberspace.listMembers':
        return ok({ members: spaces.members(params.space) })
      default:
        return ok({})
    }
  }
  const foreign = foreignRepo(method, params, fixture)
  if (foreign) return fail(foreign.error, foreign.code)
  switch (method) {
    case 'com.atproto.repo.listRecords': {
      const rows = repo.list(params.collection)
      const limit = Math.max(1, Math.min(100, Number(params.limit) || 50))
      // Cursor = the index we got to. One page is usually enough, but the
      // loaders page until `cursor` is absent, so honour it properly.
      const start = params.cursor ? Number(params.cursor) || 0 : 0
      const page = rows.slice(start, start + limit)
      const next = start + limit < rows.length ? String(start + limit) : undefined
      return ok({ records: page.map(({ uri, cid, value }) => ({ uri, cid, value })), cursor: next })
    }
    case 'com.atproto.repo.getRecord': {
      const row = repo.get(params.collection, params.rkey)
      if (!row) return fail(`Could not locate record: ${params.collection}/${params.rkey}`, 'RecordNotFound')
      return ok({ uri: row.uri, cid: row.cid, value: row.value })
    }
    case 'com.atproto.repo.describeRepo':
      return ok({
        did: fixture.did,
        handle: fixture.handle,
        didDoc: {},
        collections: repo.collections(),
        handleIsCorrect: true,
      })
    case 'com.atproto.repo.putRecord':
    case 'com.atproto.repo.createRecord': {
      const collection = body.collection
      const rkey = body.rkey || `preview${Math.random().toString(36).slice(2, 12)}`
      const row = repo.put(collection, rkey, body.record)
      return ok({ uri: row.uri, cid: row.cid, commit: { cid: row.cid, rev: '1' }, validationStatus: 'valid' })
    }
    case 'com.atproto.repo.deleteRecord':
      repo.del(body.collection, body.rkey)
      return ok({ commit: { cid: 'bafyreipreviewdel', rev: '1' } })
    case 'com.atproto.repo.applyWrites': {
      // A new film's records, an import's days and a deleted tracker's entries
      // (Delete account's batches are deletion.mjs's).
      const results = (body.writes || []).map((w) => {
        if (w.$type === 'com.atproto.repo.applyWrites#delete') {
          repo.del(w.collection, w.rkey)
          return { $type: 'com.atproto.repo.applyWrites#deleteResult' }
        }
        if (w.$type !== 'com.atproto.repo.applyWrites#create') throw new Error(`The preview's applyWrites takes creates and deletes, not ${w.$type}`)
        const row = repo.put(w.collection, w.rkey, w.value)
        return { $type: 'com.atproto.repo.applyWrites#createResult', uri: row.uri, cid: row.cid, validationStatus: 'valid' }
      })
      return ok({ commit: { cid: 'bafyreipreviewbatch', rev: '1' }, results })
    }
    case 'com.atproto.repo.uploadBlob':
      return ok({ blob: { $type: 'blob', ref: { $link: 'bafkreipreviewblob' }, mimeType: 'image/jpeg', size: 1 } })
    case 'app.bsky.actor.getProfile':
      return ok({
        did: fixture.did,
        handle: fixture.handle,
        displayName: fixture.displayName,
        description: 'Headless preview harness fixture.',
        followersCount: 0,
        followsCount: 0,
        postsCount: 0,
      })
    default:
      // Anything the app grows later: a harmless empty success rather than a
      // thrown error that would trip the console-error check.
      return ok({})
  }
}

/** A request as the fakes read it: one that sends a picture as itself, as the JSON that endpoint takes too. */
function inJson(req) {
  const encoding = req.headers()['content-type'] || ''
  if (!encoding.startsWith('image/')) return req
  return Object.assign(Object.create(req), { postData: () => JSON.stringify({ blob: req.postDataBuffer()?.toString('base64'), encoding }) })
}

const accountRepo = (other, { state, repos }) => (state.repos[other.did] ??= makeRepo({ did: other.did, records: repos?.[other.did] || {} }))

const PERSONAL = createRequire(import.meta.url)('../../lexicons/app.ethogram.personal.json')
const SINCE_D47 = /\.(checkins?|timer|dashboard(\.widget)?|privateSettings)$/
function personalGrant(early = false) {
  const q = new URLSearchParams()
  for (const c of PERSONAL.defs.main.collections) if (!early || !SINCE_D47.test(c)) q.append('collection', c)
  return `atproto space:${PERSONAL.id}?${q}`
}

function handleBff(repo, fixture, pathname, searchParams, method, postData, spaces, loggedOut = false, extra = null) {
  if (extra?.deleting) return extra.deleting
  const route = pathname.slice(BFF_PATH.length) || '/'
  // Stripe (--stripe, and the checkout hand-off), blob uploads: flags.mjs.
  const own = extra && bffExtra(route, { http: method.http, xrpc: method.header, postData, query: searchParams, stripe: extra.stripe, groups: !!extra.groups, limits: extra.limits, prices: extra.prices, invites: extra.invites, friends: extra.friends, access: extra.access, now: extra.now, failWrites: extra.failWrites, report: extra.report, state: extra.state })
  if (own) return own
  // --groups: the fake group host behind /groups/* (scripts/preview/groups.mjs).
  const grp = extra?.groups ? extra.groups.handle(route, { http: method.http, postData, query: searchParams }) : null
  if (grp) return grp
  // --access: the list of people with full access (flags.mjs).
  const kept = extra?.access ? accessAnswer(route, { http: method.http, postData, access: extra.access, me: fixture.did, people: extra.people, state: extra.state }) : null
  if (kept) return kept
  // --hosted-groups: how many people are in each group on our own host (groups.mjs).
  const hosted = extra?.hostedGroups ? hostedGroupsAnswer(route, { mode: extra.hostedGroups, now: extra.now }) : null
  if (hosted) return hosted
  // --usage: how much the app is used (flags.mjs).
  const used = extra?.usage ? usageAnswer(route, { usage: extra.usage, me: fixture.did, people: extra.people, now: extra.now }) : null
  if (used) return used
  // --terms, --email: the terms' acceptance and the account's address (flags.mjs).
  const contact = extra ? contactAnswer(route, { http: method.http, postData, terms: extra.terms, email: extra.email, state: extra.state }) : null
  if (contact) return contact
  if (route === '/oauth/session') {
    // --logged-out: nobody has a session until the fake /oauth/login hands
    // its token back (the sign-in round trip); without it, what the real BFF
    // says to a browser with no session (the app never asks before a token).
    // --accounts: another account's own token answers as it (a switch, or
    // the Accounts sheet asking which sessions still stand).
    const other = ACCOUNT_TOKENS[method.bearer]
    if (other) return json({ authenticated: true, user: { did: other.did, handle: other.handle, displayName: other.displayName, avatar: null }, pds: OWN_PDS, capabilities: { spaces: !!spaces } })
    if (loggedOut && method.bearer !== SESSION_TOKEN) return json({ success: false, error: 'Missing or invalid authorization header', authenticated: false }, 401)
    const said = extra?.terms || extra?.email ? contactSession({ terms: extra.terms, email: extra.email, state: extra.state, version: TERMS_VERSION }) : { capabilities: {} }
    return json({
      authenticated: true,
      user: { did: fixture.did, handle: fixture.handle, displayName: fixture.displayName, avatar: extra?.pictures ? faceOf(fixture.did) : null },
      // Its own host, which the app reads the account's public repo from.
      pds: extra?.pictures ? OWN_BSKY_PDS : OWN_PDS,
      // Gate 1 of two (docs/SPACES.md "Turning it on"): the backend has to have
      // asked for the `space:` OAuth grants. spaceService.probeSupport reads
      // exactly this before it will even try listSpaces.
      capabilities: { spaces: !!spaces, accountDeletion: true, moderator: !!extra?.moderation?.moderator, ...(extra?.groups ? { groups: true, groupHost: 'groups.test', hostsGroups: !!extra.hostedGroups, groupGrant: true } : {}), ...said.capabilities },
      // What the sign-in may write, the personal space's collections named as
      // its published type declares them (--spaces early: before D-50's).
      ...(spaces ? { grants: { scope: personalGrant(extra?.spacesEarly), anyCollection: true, missingAppCollections: [] } } : {}),
      // --feedback ask: a sign-in that may not write the board's records yet.
      ...(feedbackGrants(extra?.feedback, extra?.state) ? { grants: feedbackGrants(extra.feedback, extra.state) } : {}),
      // --variant coffee-new: one that may not write Arabica's records yet.
      ...(fixture.asks && !extra?.state?.asked ? { grants: { scope: 'atproto', generic: false, anyCollection: false, collections: [], missingAppCollections: [] } } : {}),
      // --news ask: a sign-in that may not publish updates yet.
      ...(newsGrants(extra?.news, extra?.state) ? { grants: newsGrants(extra.news, extra.state) } : {}),
      ...deletionSession(extra?.deletion),
      ...(said.terms ? { terms: said.terms } : {}),
      ...(said.email ? { email: said.email } : {}),
    })
  }
  // The one read that can't go through the XRPC proxy: another member's
  // permissioned repo needs a space credential the confidential backend holds.
  if (route === '/spaces/read') {
    if (!spaces) return ok({ records: [], members: [], partial: false, failures: [] })
    let b = {}
    try {
      b = JSON.parse(postData || '{}')
    } catch {}
    // --groups: a group's members space answers its members only.
    if (extra?.groups?.refuses(b.space)) return json({ success: false, error: 'Not authorized to read this space', code: 'NotAuthorized' }, 403)
    const out = spaces.across(b.space, b.collections || [], b.dids || null)
    return ok({ records: out.records, members: out.members, partial: false, failures: [] })
  }
  if (route === '/oauth/logout') return json({ success: true })
  // --feedback ask: the trip to the account's server, answered in place as
  // one the account had already made (the client then asks the session again).
  if (route === '/oauth/step-up' && extra?.feedback === 'ask') {
    extra.state.feedbackAllowed = true
    return json({ success: true, already: true })
  }
  if (route === '/oauth/step-up' && fixture.asks && extra) {
    extra.state.asked = true
    return json({ success: true, already: true })
  }
  if (route === '/oauth/step-up' && extra?.news === 'ask') {
    extra.state.newsAllowed = true
    return json({ success: true, already: true })
  }
  if (route === '/oauth/upload-blob') {
    return ok({ blob: { $type: 'blob', ref: { $link: 'bafkreipreviewblob' }, mimeType: 'image/jpeg', size: 1 } })
  }
  if (route === '/oauth/proxy') {
    const xrpc = method.header || ''
    const params = Object.fromEntries(searchParams.entries())
    let body = {}
    if (postData) {
      try {
        body = JSON.parse(postData)
      } catch {}
    }
    // --accounts: the account switched to has its own repo, the people's
    // when --social gives it one.
    const other = ACCOUNT_TOKENS[method.bearer]
    // --news switch | ask: a write of an update the sign-in may not make yet.
    const notYet = newsRefusal({ mode: extra?.news, state: extra?.state, xrpc, collection: body.collection, beside: other?.did === NEWS_ACCOUNT.did })
    if (notYet) return json(notYet, 403)
    if (other) {
      return handleXrpc(accountRepo(other, extra), other, xrpc, params, body, spaces)
    }
    // --feedback ask: until the step-up, a write of the board's records is
    // refused as the real proxy refuses one the grant doesn't cover.
    if (extra?.feedback === 'ask' && !extra.state.feedbackAllowed && /^com\.atproto\.repo\.(putRecord|createRecord|deleteRecord)$/.test(xrpc) && String(body.collection || '').startsWith('app.userinput.')) {
      return json({ success: false, error: `This sign-in can't write ${body.collection} records yet.`, code: 'SCOPE_MISSING', collection: body.collection, actions: ['create'], base: false }, 403)
    }
    return handleXrpc(repo, fixture, xrpc, params, body, spaces)
  }
  if (route.startsWith('/stripe/')) return json({ success: true, data: { configured: false } })
  // --moderator, --moderated: the queue, and acting on it (backend/api/moderation/review.js).
  if (route === '/moderation/review') {
    const said = extra?.moderation ? extra.moderation.review(method.http, postData) : { status: 403, body: { success: false, code: 'not_moderator', error: 'Not a moderator' } }
    return json(said.body, said.status)
  }
  if (route.startsWith('/moderation/')) return json({ success: true, report: { id: 'preview-report' } })
  return ok({})
}

// Bookhive's catalogue as the harness answers it: a few books, those whose
// title or author holds the words searched (a hit's shape as
// buzz.bookhive.searchBooks answers). The iOS app's preview has the same two
// searches, and ios/Tools/preview-fixtures.mjs runs these by themselves, so
// they use nothing from outside: the covers' real addresses, which pictures.mjs
// answers, are put in where a search is answered.
const FAKE_BOOKS = [
  ['Piranesi', 'Susanna Clarke', 2020, 272, 1],
  ['Jonathan Strange & Mr Norrell', 'Susanna Clarke', 2004, 1006, 13],
  ['The Ladies of Grace Adieu', 'Susanna Clarke', 2006, 235, 14],
  ['The Left Hand of Darkness', 'Ursula K. Le Guin', 1969, 304, 2],
  ['A Wizard of Earthsea', 'Ursula K. Le Guin', 1968, 183, 15],
  ['Klara and the Sun', 'Kazuo Ishiguro', 2021, 303, 5],
  ['Never Let Me Go', 'Kazuo Ishiguro', 2005, 288, 16],
  ['The Remains of the Day', 'Kazuo Ishiguro', 1989, 245, 9],
]
function fakeBookSearch(q) {
  const words = String(q || '').toLowerCase().split(/\s+/).filter(Boolean)
  const books = FAKE_BOOKS.filter(([title, author]) => words.every((w) => `${title} ${author}`.toLowerCase().includes(w))).map(([title, authors, year, pages, n]) => {
    const id = `bk_preview${String(n).padStart(4, '0')}`
    return { id, title, authors, publicationYear: year, numPages: pages, thumbnail: `https://covers.example/${id}.jpg`, cover: `https://covers.example/${id}-large.jpg`, identifiers: { hiveId: id, isbn13: `97800000${String(n).padStart(5, '0')}` } }
  })
  return { books, offset: books.length }
}
// Wikidata's films as the harness answers searchFilms' SPARQL query: the
// words searched are read back out of its mwapi:search literal.
const FAKE_FILMS = [
  ['Arrival', '329865', 'tt2543164', '2016-09-01', 'Denis Villeneuve'],
  ['Arrival', '12405', 'tt0115571', '1996-05-31', 'David Twohy'],
  ['Arrival of a Train at La Ciotat', '160', 'tt0000012', '1896-01-25', 'Auguste Lumière|Louis Lumière'],
  ['Past Lives', '666277', 'tt13238346', '2023-01-21', 'Celine Song'],
  ['Perfect Days', '976893', 'tt27503384', '2023-05-25', 'Wim Wenders'],
  ['Tokyo Story', '18148', 'tt0046438', '1953-11-03', 'Yasujirō Ozu'],
]
function fakeFilmSearch(query) {
  const m = /mwapi:search "((?:[^"\\]|\\.)*)"/.exec(String(query || ''))
  const words = (m ? m[1] : '').toLowerCase().split(/\s+/).filter(Boolean)
  const bindings = FAKE_FILMS.filter(([title]) => words.every((w) => title.toLowerCase().includes(w))).map(([title, tmdb, imdb, released, directors], i) => ({
    item: { type: 'uri', value: `http://www.wikidata.org/entity/Q${1000 + i}` },
    title: { type: 'literal', value: title },
    tmdb: { type: 'literal', value: tmdb },
    imdb: { type: 'literal', value: imdb },
    released: { type: 'literal', value: `${released}T00:00:00Z` },
    directors: { type: 'literal', value: directors },
  }))
  return { head: { vars: ['item', 'title', 'tmdb', 'imdb', 'released', 'directors', 'rank'] }, results: { bindings } }
}

// A believable empty answer for whatever third-party host the app reaches for.
// The type matters: a stylesheet answered with JSON makes the browser log a
// MIME error we'd then count as a failure. The web fonts are self-hosted
// (src/ui/fonts.css, @fontsource), so they come from the dev server like any
// module and nothing here touches them.
function stubExternal(url, resourceType, spaceMembers) {
  if (resourceType === 'stylesheet') return { status: 200, contentType: 'text/css', body: '/* preview stub */' }
  if (resourceType === 'font') return { status: 200, contentType: 'font/woff2', body: '' }
  if (resourceType === 'image') {
    return {
      status: 200,
      contentType: 'image/gif',
      body: Buffer.from('R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7', 'base64'),
    }
  }
  if (url.hostname.endsWith('supabase.co')) return { status: 200, contentType: 'application/json', body: '[]' }
  // The catalogues Books and Films search (D-31): Bookhive's and Wikidata's.
  if (url.pathname.endsWith('/xrpc/buzz.bookhive.searchBooks')) {
    const found = fakeBookSearch(url.searchParams.get('q'))
    return json({ ...found, books: found.books.map((b) => ({ ...b, ...coverOf(Number(b.id.slice(-4))) })) })
  }
  if (url.hostname === 'query.wikidata.org') return json(fakeFilmSearch(url.searchParams.get('query')))
  if (url.pathname.includes('/xrpc/')) {
    const m = url.pathname.split('/xrpc/')[1] || ''
    if (m.includes('searchActorsTypeahead')) return json({ actors: [] })
    if (m.includes('getProfiles')) {
      // Under --spaces the member list has to read as people, not as truncated
      // DIDs: answer for the fixture's own group members and nobody else.
      if (spaceMembers) {
        const want = url.searchParams.getAll('actors')
        const profiles = want
          .map((d) => spaceMembers.find((m2) => m2.did === d))
          .filter(Boolean)
          .map((m2) => ({ did: m2.did, handle: m2.handle, displayName: m2.displayName, avatar: undefined }))
        if (profiles.length) return json({ profiles })
      }
      return json({ profiles: [] })
    }
    return json({})
  }
  return json({})
}

// ------------------------------------------------------------------ targeting

const splitUri = (uri) => {
  const m = /^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/.exec(uri)
  return m ? { did: m[1], collection: m[2], rkey: m[3] } : null
}

// A record's permalink, the same shape app/nav.js#trackerPath builds:
// at://did/coll/rkey -> /profile/did/coll/rkey, and a record in a space
// (at:space/authority/type/skey/did/coll/rkey) -> /space/authority/type/skey/did/coll/rkey.
function recordPath(uri, suffix) {
  const u = String(uri)
  const base = u.startsWith('at:space/') ? `/space/${u.slice('at:space/'.length)}` : `/profile/${u.replace(/^at:\/\//, '')}`
  return suffix ? `${base}/${suffix}` : base
}

const lower = (s) => String(s || '').trim().toLowerCase()
// The people's PDS (socialNet.mjs answers it), for --verbose's read lines.
const PDS_HOST = new URL(SOCIAL_PDS).host

function byName(list, label, what) {
  const hit = list.find((x) => lower(x.value?.name) === lower(label))
  if (!hit) throw new Error(`No ${what} named "${label}" in the fixture. Have: ${list.map((x) => x.value?.name).join(', ')}`)
  return hit
}

function latestEntry(fixture, tracker) {
  const list = fixture.snapshot.entriesByTracker[tracker.uri] || []
  const e = list[list.length - 1]
  if (!e) throw new Error(`"${tracker.value.name}" has no entries in the fixture`)
  return e
}

// The account's own named records in the spaces (`repo`: another member's
// DID for theirs, `null` for every member's), as { uri, did, value }.
function spaceTrackers(spaceFixture, repo = spaceFixture?.did) {
  const out = []
  for (const [space, byRepo] of Object.entries(spaceFixture?.repos || {})) {
    for (const [did, byCollection] of Object.entries(byRepo)) {
      if (repo && did !== repo) continue
      for (const [collection, rows] of Object.entries(byCollection)) {
        if ([`${NS}.entry`, `${NS}.entryPart`, `${NS}.folder`, `${NS}.folderPart`].includes(collection) || collection.endsWith('challengeParticipant')) continue
        for (const r of rows) {
          if (r.value?.name) out.push({ uri: `${space}/${did}/${collection}/${r.rkey}`, did, value: r.value })
        }
      }
    }
  }
  return out
}

// rkey -> { kind, name, collection } for every named record, so a file name
// says "run", not "3m2k7a…". Entries read as "<tracker>-<date>". The
// collection (an at:// URI's last but one segment, a space record's too)
// keeps an address that names another collection under the same rkey from
// borrowing the name (nameForPath).
const collectionOf = (uri) => String(uri || '').split('/').at(-2) || null
function recordNames(fixture, spaceFixture) {
  const names = new Map()
  const s = fixture.snapshot
  for (const t of s.trackers) names.set(t.rkey || splitUri(t.uri)?.rkey, { kind: 'tracker', name: t.value.name, collection: collectionOf(t.uri) })
  for (const c of s.challenges) names.set(c.rkey, { kind: 'challenge', name: c.value.name, collection: collectionOf(c.uri) })
  for (const f of s.folders) names.set(f.rkey, { kind: 'folder', name: f.value.name, collection: collectionOf(f.uri) })
  for (const t of s.trackers) {
    for (const e of s.entriesByTracker[t.uri] || []) {
      names.set(e.rkey || splitUri(e.uri)?.rkey, { kind: 'entry', name: `${t.value.name} ${e.value.date}`, collection: collectionOf(e.uri) })
    }
  }
  // Every member's, so space:Rowan/Crew km is named space-rowan-tracker-crew-km.
  for (const t of spaceTrackers(spaceFixture, null)) names.set(t.uri.split('/').pop(), { kind: 'tracker', name: t.value.name, collection: collectionOf(t.uri) })
  return names
}

function slug(s) {
  return String(s)
    .replace(/[^a-z0-9]+/gi, '-')
    .replace(/^-+|-+$/g, '')
    .toLowerCase()
}

// The account itself, by DID or handle ('@' optional).
const isAlex = (actor) => actor === PREVIEW_DID || lower(actor).replace(/^@/, '') === PREVIEW_HANDLE
// Someone the fixtures name, by DID or handle: their key (mira), '' for the
// account itself, else the actor as it is.
const who = (actor) => {
  if (isAlex(actor)) return ''
  const h = lower(actor).replace(/^@/, '')
  const is = (p) => p.did === actor || lower(p.handle) === h
  return (
    FRIENDS.find(is)?.key ||
    lower(SPACE_MEMBERS.find(is)?.displayName) ||
    // The two accounts Alex blocked: profile-blocked-one, as the target names them.
    BLOCKED.find(is)?.handle.split('.')[0] ||
    // Someone on Bluesky who isn't here (D-56): profile-greta.
    (is(ELSEWHERE) ? ELSEWHERE.key : '') ||
    actor
  )
}
const knownHandle = (x) => isAlex(x) || who(x) !== x

// A readable file name for a path: '/' -> home, '/trackers/board' ->
// trackers-board, a tracker permalink -> tracker-run[-history|-log|-edit-goal],
// '/profile/<mira>/people' -> profile-mira-people (by DID or handle), the
// account's own profile -> profile-alex (You is '/profile'), a space record
// -> space-tracker-resting-pulse. A permalink whose collection isn't the
// named record's (Run's rkey under the challenge nsid) is named by its nsid
// and rkey, so the two never share a file.
function nameForPath(path, names) {
  const [p, q = ''] = path.split('?')
  const segs = p
    .split('/')
    .filter(Boolean)
    .map((x) => {
      try {
        return decodeURIComponent(x)
      } catch {
        return x
      }
    })
  let words
  const isSpace = segs[0] === 'space' && segs.length >= 7
  if ((segs[0] === 'profile' && segs.length >= 4) || isSpace) {
    const [actor, nsid, rkey, ...suffix] = isSpace ? segs.slice(4) : segs.slice(1)
    const named = names.get(rkey)
    const rec = named && (!named.collection || named.collection === nsid) ? named : null
    const kind = rec ? (rec.kind === 'entry' ? 'activity' : rec.kind) : nsid.replace(`${NS}.`, '')
    // A challenge or an entry also has a short route (/challenge/…,
    // /activity/…) that renders the same screen; keep the two shots apart.
    const permalink = rec && (rec.kind === 'challenge' || rec.kind === 'entry') && 'permalink'
    words = [isSpace && 'space', permalink, who(actor), kind, rec?.name || rkey, ...suffix]
  } else {
    words = segs.map((x, i) => {
      if (segs[0] === 'profile' && i === 1 && isAlex(x)) return 'alex'
      return names.get(x)?.name || (x.startsWith('did:') || knownHandle(x) ? who(x) : x.replace(`${NS}.`, ''))
    })
  }
  if (q) words.push(q)
  return slug(words.filter(Boolean).join('-')) || 'home'
}

// person:Alex, person:me: the account's own profile, by handle, as its share
// link names it (utils/shareText.js#profileSharePath).
const ALEX_WORDS = ['me', 'you', 'alex', 'alex rivera']
const namesAlex = (label) => ALEX_WORDS.includes(lower(label)) || isAlex(label)

// --pds <mode>:<who>: `{ did, who, method }`, the repo that fails, the word
// for the file name ('alex', 'mira') and the one read that fails (null:
// every read); everyone's (`{ did: null, who: null }`) with no <who>. Alex
// by the words person:Alex takes (namesAlex), anyone else by
// socialFixture.mjs#findPerson (a key, a name, a handle or a DID). A read's
// name (listRecords, getRecord, describeRepo, with or without its
// com.atproto.repo. prefix) in place of <who>, or after it and a slash,
// narrows it to that read: hold:alex/listRecords holds a page's entries and
// lets its record answer.
const PDS_METHODS = ['listRecords', 'getRecord', 'describeRepo']
const pdsMethod = (label) => {
  const m = String(label || '').trim().replace(/^com\.atproto\.repo\./i, '').toLowerCase()
  const hit = PDS_METHODS.find((x) => x.toLowerCase() === m)
  return hit ? `com.atproto.repo.${hit}` : null
}
function pdsWho(label, social) {
  if (!label) return { did: null, who: null }
  const slash = String(label).lastIndexOf('/')
  const method = pdsMethod(slash >= 0 ? label.slice(slash + 1) : label)
  if (method) {
    const person = slash >= 0 ? label.slice(0, slash) : ''
    const short = method.split('.').pop()
    if (!person) return { did: null, who: short, method }
    const p = pdsWho(person, social)
    return { did: p.did, who: `${p.who}-${short}`, method }
  }
  if (slash >= 0) throw new Error(`--pds ${label}: after the slash, a read (${PDS_METHODS.join(', ')})`)
  if (namesAlex(label)) return { did: PREVIEW_DID, who: 'alex' }
  const p = social && findPerson(social.directory, label)
  if (!p) {
    const have = social ? [...social.directory.values()].filter((x) => !x.crowd && !x.you && !x.blocked).map((x) => x.key) : []
    throw new Error(`--pds ${label}: not one of the fixture people (alex, ${have.join(', ')}; a name, handle or DID works too)`)
  }
  return { did: p.did, who: p.key }
}

// A target string -> its path. A path is itself; a fixture shortcut looks the
// generated rkey up. The legacy sheet: targets are gone (every flow is a path).
function resolvePath(raw, fixture, spaceFixture, social = null, feedback = null, news = null, community = null) {
  if (raw.startsWith('/')) return raw
  const i = raw.indexOf(':')
  if (i < 0) throw new Error(`Target "${raw}" must be a path starting with "/" or a shortcut like detail:Run (see --help)`)
  const head = raw.slice(0, i)
  const arg = raw.slice(i + 1)
  // --social or --logged-out: a shortcut that names someone else
  // (activity:Mira, detail:Mira/Run, challenge-link:100 km in November).
  const theirs = socialPath(head, arg, social)
  if (theirs) return theirs
  const [label, ...rest] = arg.split('/')
  const tail = rest.join('/')
  const tracker = () => {
    try {
      return byName(fixture.snapshot.trackers, label, 'tracker')
    } catch (e) {
      // --spaces: one of your own space trackers (settings:Resting pulse),
      // the same record space:<Tracker> opens.
      if (spaceFixture) {
        const own = spaceTrackers(spaceFixture).find((t) => lower(t.value?.name) === lower(label))
        if (own) return own
      }
      // detail:Mira/Run on a plain run: the people's repos aren't served.
      if (!social && FRIENDS.some((f) => f.key === lower(label) || lower(f.displayName).split(' ')[0] === lower(label))) {
        throw new Error(`${raw}: someone else's records need --social or --logged-out (their repos are served then)`)
      }
      throw e
    }
  }
  switch (head) {
    case 'detail':
    case 'tracker':
      return recordPath(tracker().uri)
    case 'history':
      return recordPath(tracker().uri, 'history')
    case 'log':
      return recordPath(tracker().uri, 'log')
    case 'settings':
      return recordPath(tracker().uri, tail ? `edit/${tail}` : 'edit')
    case 'activity': {
      const e = latestEntry(fixture, tracker())
      return `/activity/${fixture.did}/${e.rkey || splitUri(e.uri).rkey}`
    }
    // The entry's record permalink, the other address its page has.
    case 'activity-link':
      return recordPath(latestEntry(fixture, tracker()).uri)
    // news:challenges, news:<title>: one update's page (--news), and its editor.
    case 'news':
      return newsPath(news, arg)
    case 'edit-news':
      return `${newsPath(news, arg)}/edit`
    // community:outside, community:<name>: one community challenge's page (--community).
    case 'community':
      return communityPath(community, arg)
    // feedback:clock, feedback:<title>: one piece of feedback's page (--feedback).
    case 'feedback':
      if (!feedback) throw new Error(`${raw}: the feedback board's records need --feedback`)
      return feedbackPath(feedback, arg)
    case 'checkin':
      return `/check-in/${encodeURIComponent(arg)}`
    case 'done':
      return `/check-in/${encodeURIComponent(arg)}/done`
    case 'checkins':
      return `/check-ins/${encodeURIComponent(arg)}`
    case 'challenge': {
      const c = byName(fixture.snapshot.challenges, arg, 'challenge')
      return `/challenge/${fixture.did}/${c.rkey}`
    }
    // The record permalink, which a challenge's share links named until
    // 2027-01-01 (they name /challenge/… since).
    case 'challenge-link':
      return recordPath(byName(fixture.snapshot.challenges, arg, 'challenge').uri)
    case 'person': {
      if (namesAlex(label)) return `/profile/${fixture.handle}${tail ? `/${tail}` : ''}`
      const f = FRIENDS.find((x) => lower(x.displayName) === lower(label) || lower(x.displayName).split(' ')[0] === lower(label) || x.key === lower(label))
      if (!f) throw new Error(`No friend named "${label}" in the fixture. Have: ${FRIENDS.map((x) => x.displayName).join(', ')}`)
      return `/profile/${f.did}${tail ? `/${tail}` : ''}`
    }
    // An area's page (P8.4): its folder's permalink. folder: stays an alias.
    case 'area':
    case 'folder':
      return recordPath(byName(fixture.snapshot.folders, arg, 'area').uri)
    case 'board': {
      const boards = fixture.snapshot.dashboards || []
      const b = boards.find((x) => lower(x.value?.title) === lower(arg))
      if (!b) throw new Error(`No board titled "${arg}" in the fixture${boards.length ? `. Have: ${boards.map((x) => x.value?.title).join(', ')}` : ' (boards come with --variant dashboards)'}`)
      return `/trackers/board?board=${b.rkey}`
    }
    case 'group': {
      const g = { longrun: LONGRUN, walkers: WALKERS }[lower(arg)]
      if (!g) throw new Error('group: takes longrun or walkers (with --groups)')
      return `/friends/groups?group=${g.handle}`
    }
    case 'space': {
      if (!spaceFixture) throw new Error('space:<Tracker> needs --spaces')
      // space:Rowan/Crew km[/<sub-page>]: a group member's own record in the
      // space, the page RemoteTracker reads through /spaces/read.
      const member = rest.length ? SPACE_MEMBERS.find((m) => lower(m.displayName) === lower(label) || lower(m.handle) === lower(label) || m.did === label) : null
      if (member) return recordPath(byName(spaceTrackers(spaceFixture, member.did), rest[0], `space tracker of ${member.displayName}'s`).uri, rest.slice(1).join('/') || undefined)
      return recordPath(byName(spaceTrackers(spaceFixture), label, 'space tracker').uri, tail || undefined)
    }
    case 'sheet':
      throw new Error(`sheet: targets are gone; every flow is a path now (try ${arg || '/trackers/new'})`)
    default:
      throw new Error(`Unknown target shortcut "${head}:" (see --help)`)
  }
}

// ------------------------------------------------------------------ scenarios

// What the gate must settle on for a scenario (src/app/gate.js): a phase, or
// the phases it may settle on.
function phaseFor(sc) {
  if (sc.deletion && !(sc.loggedOut && sc.deletion.kind === 'deleting')) return deletionPhase(sc.deletion)
  // The update gate holds booting whoever is signed in (signed out too);
  // --updating reload settles on the scenario's phase once it has reloaded.
  if (sc.updating && sc.updating !== 'reload') return 'booting'
  if (sc.loggedOut) return 'signed-out'
  if (sc.booting) return 'booting'
  // --terms due: the step that asks comes before first run and the app.
  if (sc.terms === 'due' || sc.terms === 'fail') return 'terms'
  if (String(sc.variant || '').split(',').includes('first-run')) return 'onboarding'
  // --first-load hold on a cold device: the gate holds the boot screen while
  // the first load is out (gate.js), or the app draws its own loading shapes.
  if (sc.firstLoad === 'hold' && sc.cold) return ['booting', 'ready']
  return 'ready'
}
// Does this shot's page go through a deletion?
const deletes = (sc, job) => !sc.loggedOut && (!!sc.deletion || job.path.startsWith('/settings/delete-account'))
const isLegalPath = (path) => /^\/(privacy|terms|contact)\/?$/i.test(String(path).split(/[?#]/)[0])
const phaseOk = (app, phase) => (Array.isArray(phase) ? phase.includes(app) : app === phase)
const phaseWords = (phase) => (Array.isArray(phase) ? phase.join('" or "') : phase)

// --all --variant: the variants that take away what the route table opens
// (only:<names> too, read by its prefix).
const ALL_TAKES_AWAY = ['first-run', 'no-trackers', 'no-checkins']
// A row's own variant with the run's --variant: the two together (the
// areas row's areas, then the run's), the run's alone on a plain row, and
// first-run's row as it is (a new account: nothing for a variant to add to).
function withVariant(own, extra) {
  if (!extra) return own
  if (own === 'first-run') return own
  if (!own || own === 'artboard') return extra
  return [...new Set([...own.split(','), ...extra.split(',')])].join(',')
}

const scenarioKey = (sc) => JSON.stringify([!!sc.loggedOut, !!sc.booting, sc.variant || 'artboard', !!sc.spaces, !!sc.spacesOff, sc.deletion ? deletionName(sc.deletion) : ''])

// A target's file name under a scenario, so shots of the same path in
// different states never overwrite each other. `explicit`: the target named
// itself (an --all row).
function scenarioName(name, path, sc, explicit = false) {
  // Delete account's pages are the same at every address.
  if (sc.deletion && !sc.loggedOut) return (explicit ? name : deletionName(sc.deletion)) + flagSuffix(sc)
  if (sc.deletion) return `${baseScenarioName(name, path, sc, explicit)}-${deletionName(sc.deletion)}${flagSuffix(sc)}`
  // The run-wide flags (--social, --offline, …) add their own suffix.
  return baseScenarioName(name, path, sc, explicit) + flagSuffix(sc)
}
function baseScenarioName(name, path, sc, explicit = false) {
  // Signed out, / is the landing, /sign-in and /create-account are their own
  // pages, a public page is public-<name> and any other path sign-in-<name>
  // (flags.mjs#signedOutName).
  if (sc.loggedOut) return signedOutName(name, path, { explicit })
  if (sc.booting) return path === '/' ? 'booting' : `booting-${name}`
  let n = name
  // A variant already in the name isn't said twice (check-in-evening-done
  // under evening:done), unless all the name has of it is a settings
  // section of the same word: settings:Run/metrics under --variant metrics
  // is tracker-run-edit-metrics-metrics, apart from the plain run's
  // tracker-run-edit-metrics.
  const v = sc.variant && sc.variant !== 'artboard' ? slug(sc.variant) : null
  if (v && (!n.includes(v) || (!explicit && n.endsWith(`-edit-${v}`) && n.indexOf(v) === n.length - v.length))) n += `-${v}`
  // Not a bare '-spaces': '/settings' under --spaces would then be
  // settings-spaces, the name '/settings/spaces' has without it.
  if (sc.spaces && !n.startsWith('space-')) n += '-with-spaces'
  // --spaces off: the same address shot where spaces don't work.
  if (sc.spacesOff) n += '-spaces-off'
  return n
}

// --all: every row of the route table (docs/design/spec.md §6, src/app/routes.jsx),
// each with the screen key it must land on and, for a redirect, the address.
// `social`: the social fixture, for the public pages a visitor reads signed
// out (Mira's, off her PDS).
function allJobs(fixture, spaceFixture, social, feedback, news, community) {
  const me = fixture.did
  const s = fixture.snapshot
  const run = byName(s.trackers, 'Run', 'tracker')
  const autumn = byName(s.challenges, 'Autumn kilometres', 'challenge')
  const body = byName(s.folders, 'Body', 'folder')
  const runEntry = latestEntry(fixture, run)
  const entryRkey = runEntry.rkey || splitUri(runEntry.uri).rkey
  const mira = FRIENDS.find((f) => f.key === 'mira')
  const pulse = byName(spaceTrackers(spaceFixture), 'Resting pulse', 'space tracker')
  // The group space's descriptor (the folder that names the group).
  const [descriptor] = (spaceFixture.repos[spaceFixture.groupUri]?.[me]?.[`${NS}.folder`] || []).map((r) => `${spaceFixture.groupUri}/${me}/${NS}.folder/${r.rkey}`)
  if (!descriptor) throw new Error("the space fixture's group has no descriptor folder")
  const miraRun = socialPath('detail', 'Mira/Run', social)
  const miraLead = socialPath('activity', 'Mira', social)
  const IN = { variant: 'artboard' }
  const OUT = { loggedOut: true }
  const job = (path, screen, extra = {}) => ({ path, screen, scenario: IN, ...extra })
  const out = (path, screen, extra = {}) => job(path, screen, { scenario: OUT, ...extra })
  return [
    // the four places and their sub-pages (Shell)
    job('/', 'home'),
    job('/check-ins', 'checkins'),
    job('/check-ins/evening', 'checkin-setup'),
    job('/check-ins/new', 'checkin-setup'),
    job('/trackers', 'trackers'),
    job('/trackers/board', 'trackers-board'),
    // Both open grouped by area (D-53); by check-in is a word on the address.
    job('/trackers?group=checkin', 'trackers'),
    job('/trackers/board?group=checkin', 'trackers-board'),
    job('/trackers/insights', 'trackers-insights'),
    job('/friends', 'friends'),
    job('/friends/groups', 'groups'),
    job('/community', 'community'),
    job(communityPath(community, 'outside'), 'challenge', { name: 'community-outside' }),
    job(`/challenge/${me}/${autumn.rkey}`, 'challenge'),
    job(`/activity/${me}/${entryRkey}`, 'activity'),
    job('/profile', 'you'),
    job('/profile?tab=check-ins', 'you'),
    job('/profile?tab=badges', 'you'),
    job('/profile/edit', 'profile-edit'),
    job(`/profile/${mira.did}`, 'profile'),
    job(`/profile/${mira.did}/people`, 'profile'),
    job('/settings', 'settings'),
    job('/settings/blocked', 'blocked'),
    job('/settings/spaces', 'spaces'),
    job('/settings/invites', 'invites'),
    // For anyone who isn't a moderator it says so; --moderator has the queue.
    job('/settings/moderation', 'moderation'),
    job('/settings/delete-account', 'delete-account'),
    job('/settings/access', 'access'),
    // The same for a moderator or an admin; --hosted-groups has the list.
    job('/settings/groups', 'hosted-groups'),
    // For anyone who is neither a moderator nor an admin they say so; --usage has the figures.
    job('/settings/admin', 'admin'),
    job('/settings/admin/usage/logs', 'usage'),
    job('/notifications', 'notifications'),
    job('/achievements', 'achievements'),
    job('/leaderboard', 'leaderboard'),
    // the feedback board and one piece of feedback (D-61; --all lights its fakes)
    job('/feedback', 'feedback'),
    job(feedbackPath(feedback, 'clock'), 'feedback-item', { name: 'feedback-clock' }),
    // the updates, one of them, and its editor, which says who can write (D-68; --all lights its fakes)
    job('/updates', 'updates'),
    job(newsPath(news, 'challenges'), 'update', { name: 'update-challenges' }),
    job('/updates/new', 'update-new'),
    // the flows (FocusLayout)
    job('/check-in/evening', 'checkin'),
    job('/check-in/morning/done', 'checkin-done'),
    job('/trackers/new', 'create'),
    job('/friends/groups/new', 'new-challenge'),
    job('/friends/groups/new-group', 'new-group'),
    // the record permalinks (app/RecordRoute.jsx)
    job(recordPath(run.uri), 'tracker'),
    job(recordPath(run.uri, 'log'), 'tracker'),
    job(recordPath(run.uri, 'history'), 'tracker-history'),
    job(recordPath(run.uri, 'edit'), 'tracker-settings'),
    job(recordPath(run.uri, 'edit/goal'), 'tracker-settings'),
    job(recordPath(run.uri, 'edit/metrics'), 'tracker-settings'),
    job(recordPath(autumn.uri), 'challenge'),
    job(recordPath(runEntry.uri), 'activity'),
    // An area's page (P8.4, D-27): your own folder's permalink; with the
    // areas variant and the space fakes on, Body holds Resting pulse through
    // its private part. Someone else's opens their profile (no page for
    // their areas yet), and a group's descriptor is never an area.
    job(recordPath(body.uri), 'area'),
    job(recordPath(body.uri), 'area', { scenario: { ...IN, variant: 'areas', spaces: true } }),
    job(`/profile/${mira.did}/${NS}.folder/${body.rkey}`, 'profile', { expectPath: `/profile/${mira.did}`, name: 'mira-folder' }),
    job(recordPath(descriptor), 'not-found', { scenario: { ...IN, spaces: true }, name: 'space-folder-group-descriptor' }),
    job(recordPath(run.uri, 'bogus'), 'not-found'),
    job(`/profile/${me}/app.bsky.feed.post/3preview`, 'not-found', { name: 'not-found-unknown-nsid' }),
    job(recordPath(pulse.uri), 'tracker', { scenario: { ...IN, spaces: true } }),
    job(recordPath(pulse.uri, 'edit'), 'tracker-settings', { scenario: { ...IN, spaces: true } }),
    // legacy addresses
    job('/feed', 'friends', { expectPath: '/friends' }),
    job('/challenges', 'groups', { expectPath: '/friends/groups' }),
    job('/challenges/new', 'new-challenge', { expectPath: '/friends/groups/new' }),
    job('/insights', 'trackers-insights', { expectPath: '/trackers/insights' }),
    job('/folder/new', 'trackers', { expectPath: '/trackers' }),
    job('/log', 'home', { expectPath: '/' }),
    job('/quick-log', 'home', { expectPath: '/' }),
    job('/record', 'home', { expectPath: '/' }),
    job('/sign-in', 'home', { expectPath: '/', name: 'sign-in-signed-in' }),
    job('/create-account', 'home', { expectPath: '/', name: 'create-account-signed-in' }),
    job('/timer/reconcile', 'not-found'),
    job('/compose', 'not-found'),
    // the gate
    out('/', 'landing'),
    out('/trackers/board', 'sign-in'),
    out('/create-account', 'create-account'),
    // signed out: the public pages, read-only in the public layout (P6.19,
    // D-22), and the addresses next to them that still draw the sign-in
    out(`/profile/${mira.did}`, 'profile'),
    out(`/profile/${mira.did}/followers`, 'profile'),
    out(`/profile/${fixture.handle}`, 'profile'),
    out(miraRun, 'tracker'),
    out(`${miraRun}/history`, 'tracker'),
    out(`${miraRun}/edit`, 'sign-in'),
    out(`${miraRun}/log`, 'sign-in'),
    out(`/challenge/${me}/${autumn.rkey}`, 'challenge'),
    out(recordPath(autumn.uri), 'challenge'),
    out(miraLead, 'activity'),
    out(recordPath(`at://${mira.did}/${NS}.entry/${miraLead.split('/').pop()}`), 'activity'),
    out(recordPath(body.uri), 'sign-in'),
    out(recordPath(pulse.uri), 'sign-in', { scenario: { ...OUT, spaces: true } }),
    out(`/profile/${me}/app.bsky.feed.post/3preview`, 'sign-in', { name: 'sign-in-unknown-nsid' }),
    out('/profile', 'sign-in'),
    out('/profile/edit', 'sign-in'),
    out('/friends', 'sign-in'),
    out('/feedback', 'sign-in'),
    out('/updates', 'updates'),
    out('/community', 'community'),
    out(newsPath(news, 'files'), 'update', { name: 'update-files' }),
    out('/updates/new', 'sign-in'),
    job('/', 'first-run', { scenario: { variant: 'first-run' }, name: 'first-run' }),
    job('/', 'booting', { scenario: { booting: true } }),
    // Delete account under way, and done: at any address but the legal pages'
    job('/trackers', 'deleting', { scenario: { ...IN, ...parseDeletion('deleting:question') } }),
    job('/privacy', 'privacy', { scenario: { ...IN, ...parseDeletion('deleting:question') }, name: 'privacy-deleting' }),
    job('/trackers', 'deleted', { scenario: { ...IN, ...parseDeletion('deleted:refused') } }),
  ]
}

// ----------------------------------------------------------------------- main

const sleep = (ms) => new Promise((r) => setTimeout(r, ms))

async function pool(items, n, fn) {
  let next = 0
  const worker = async () => {
    while (next < items.length) await fn(items[next++])
  }
  await Promise.all(Array.from({ length: Math.min(n, items.length) }, worker))
}

async function main() {
  const opts = parseArgs(process.argv.slice(2))
  if (opts.help) {
    console.log(USAGE)
    return 0
  }

  // The time zone first: every Date below is read in it, and the browser
  // context gets the same one.
  if (opts.tz) {
    try {
      new Intl.DateTimeFormat('en', { timeZone: opts.tz })
    } catch {
      throw new Error(`--tz ${opts.tz}: not an IANA time zone`)
    }
    process.env.TZ = opts.tz
  }
  const timezoneId = opts.tz || Intl.DateTimeFormat().resolvedOptions().timeZone
  const now = parseMoment(opts.now || 'artboard', '--now')
  const clock = opts.clock === 'live' ? null : !opts.clock || opts.clock === 'fixture' ? now : parseMoment(opts.clock, '--clock')

  const outDir = opts.outDir || OUT_DIR
  if (!opts.list) mkdirSync(outDir, { recursive: true })

  // The artboard fixture names the targets (rkeys come from `now`, so every
  // theme and variant built at the same moment shares them).
  const baseFixture = buildFixture(PREVIEW_DID, now)
  const baseSpaces = buildSpaceFixture(PREVIEW_DID, now)
  const names = recordNames(baseFixture, baseSpaces)
  // Shortcuts look names up in the fixture the targets are shot against
  // (--variant), and with --social or --logged-out (whose visitor reads the
  // people's repos) in the people's records too; --all's signed-out rows
  // are Mira's.
  const targetFixture = opts.variant ? buildFixture(PREVIEW_DID, now, { variant: opts.variant }) : baseFixture
  // A tracker the metrics variant adds (Ride) is named too, so its shots
  // read tracker-ride-…, not dataset-<rkey>-…, and so is the challenge
  // private-fields adds (Easy rides: challenge-easy-rides-…), and the
  // workouts variant's three (tracker-running-workouts-…, and under routes,
  // which brings workouts, tracker-running-routes-…). Only those: a tracker
  // an older variant adds (journal's Sky, connected's Posts) keeps its
  // <collection>-<rkey> name, as before P8.2, so shots pair across it.
  // private-fields brings metrics (fixture.mjs#variantFlags). The pace
  // variant's two (Books, Sketchbook) are named too: tracker-books-pace-…,
  // and the library variant's (D-31): tracker-books-library-…, the coffee
  // variant's: tracker-coffee-coffee-…, and the
  // streaks variant's challenges (D-67): challenge-move-three-days-a-week-…
  const NAMED_VARIANTS = ['metrics', 'private-fields', 'workouts', 'routes', 'pace', 'library', 'coffee', 'coffee-new', 'streaks']
  const variantFlags = [...fixtureVariantFlags(opts.variant || 'artboard')]
  if (variantFlags.some((f) => NAMED_VARIANTS.includes(f))) {
    // Without only:<names> too: the tracker it names may be one of theirs.
    const rest = variantFlags.filter((f) => !NAMED_VARIANTS.includes(f) && !f.startsWith('only:')).join(',') || 'artboard'
    const plain = buildFixture(PREVIEW_DID, now, { variant: rest }).snapshot
    const without = new Set([...plain.trackers, ...plain.challenges].map((t) => t.rkey || splitUri(t.uri)?.rkey))
    const nameNew = (list, kind) => {
      for (const t of list) {
        const rkey = t.rkey || splitUri(t.uri)?.rkey
        if (!without.has(rkey) && !names.has(rkey)) names.set(rkey, { kind, name: t.value.name, collection: collectionOf(t.uri) })
      }
    }
    nameNew(targetFixture.snapshot.trackers, 'tracker')
    nameNew(targetFixture.snapshot.challenges, 'challenge')
  }
  // Whoever reads that page is a moderator or an admin: an admin, unless --moderator says which.
  if (opts.hostedGroups && opts.hostedGroups !== 'denied' && !opts.moderator && !opts.access) opts.access = 'list'
  if (opts.usage && !opts.access) opts.access = opts.usage === 'denied' ? 'denied' : 'list' // who reads it keeps the list too
  if (opts.access && !opts.stripe) opts.stripe = 'granted' // whoever keeps the list is on it
  if (opts.limits && !opts.stripe) opts.stripe = 'configured' // limits come only where they can be lifted
  if (opts.prices && !opts.stripe) opts.stripe = 'configured' // and prices only where a payment can be taken
  // What bringing friends earned (D-78) is support too, unless another kind is named.
  if (opts.invites && !opts.stripe) opts.stripe = opts.invites.counted >= 3 ? 'invites' : 'configured'
  const baseSocial = opts.social || opts.loggedOut || opts.all ? buildSocialFixture(targetFixture, now, { stripe: opts.stripe, referrals: opts.referrals }) : null
  if (baseSocial) for (const [k, v] of socialNames(baseSocial)) if (!names.has(k)) names.set(k, v)
  const referrer = opts.referral ? referrerRef(opts.referral, baseFixture) : null
  // --feedback: the board's records (and under --all, whose rows open it).
  const baseFeedback = opts.feedback || opts.all ? buildFeedbackFixture(targetFixture, now, opts.feedback || 'open') : null
  // --news: the updates (and under --all, whose rows open them).
  const newsPeople = { me: PREVIEW_DID, mira: FRIENDS[0].did, now }
  const baseNews = buildNewsFixture({ ...newsPeople, mode: opts.news || (opts.all ? 'open' : null) })
  const baseCommunity = buildCommunityFixture({ now, mode: opts.community || (opts.all ? 'open' : null), ...(opts.community === 'host' ? { owner: PREVIEW_DID } : {}) })
  // --share names a tracker: say so now if the fixture has none by that name.
  if (opts.share) applyShare(buildFixture(PREVIEW_DID, now, { variant: opts.variant || 'artboard' }), opts.share)
  // --pds <mode>:<who>: whose repo fails, as a DID (and their key, for the
  // file name); said now if the fixtures name nobody so.
  const pds = opts.pds && { ...opts.pds, ...pdsWho(opts.pds.who, baseSocial) }
  const runFlags = { accounts: opts.accounts, spacesEarly: opts.spacesEarly, social: opts.social, appview: opts.appview, pds, unread: opts.social && opts.unread, referral: !!referrer, referrals: opts.referrals, stripe: opts.stripe, limits: opts.limits, prices: opts.prices, invites: !!opts.invites, access: opts.access, hostedGroups: opts.hostedGroups, usage: opts.usage, feedback: opts.feedback, news: opts.news, community: opts.community, bskyProfile: opts.bskyProfile, pictures: opts.pictures, offline: opts.offline, updating: opts.updating, cold: opts.cold, firstLoad: opts.firstLoad, failWrites: opts.failWrites, report: opts.report, share: opts.share, units: opts.units, timeFormat: opts.timeFormat, terms: opts.terms, email: opts.email, moderator: opts.moderator, moderated: opts.moderated }
  // --goto: a path or a shortcut (checkin:evening), looked up as a target is.
  for (const step of opts.steps) if (step.kind === 'goto') step.path = resolvePath(step.arg, targetFixture, opts.spaces ? baseSpaces : null, baseSocial, baseFeedback, baseNews, baseCommunity)
  // --upload fixture:<name>: the sample built for this run's moment (and zone).
  for (const step of opts.steps) if (step.kind === 'upload') step.files = resolveUploads(step.files, now)
  // --preload: the lazy screens' module URLs, read off the route table.
  const lazyUrls = opts.preload ? lazyModuleUrls(ROOT) : []

  const cliScenario = { loggedOut: opts.loggedOut, booting: opts.booting, variant: opts.variant || 'artboard', spaces: opts.spaces, spacesOff: opts.spacesOff, groups: opts.groups, deletion: opts.deletion }
  // --expect-path: a path or a shortcut, the address every target must end at.
  const expectPath = opts.expectPath ? resolvePath(opts.expectPath, targetFixture, opts.spaces ? baseSpaces : null, baseSocial, baseFeedback, baseNews, baseCommunity) : null
  const jobs = opts.all
    ? allJobs(baseFixture, baseSpaces, baseSocial, baseFeedback, baseNews, baseCommunity)
    : opts.targets.map((raw) => ({ path: resolvePath(raw, targetFixture, opts.spaces ? baseSpaces : null, baseSocial, baseFeedback, baseNews, baseCommunity), screen: opts.expect, expectPath, scenario: cliScenario }))
  // --all --variant: every row with the variant too.
  if (opts.all && opts.variant) for (const j of jobs) j.scenario = { ...j.scenario, variant: withVariant(j.scenario.variant, opts.variant) }
  // --all --spaces [off] (P8.6: --variant routes with Cycling's parts, or
  // where spaces don't work): every row with the space fakes on, or said
  // off; a row of the space's own (Resting pulse, the group's descriptor,
  // Body's area with its part) keeps them on either way, and the first-run
  // row stays as it is (its first step draws the same with them on; a run of
  // its own, `--variant first-run --spaces` with steps, shows the last
  // step's A private space).
  if (opts.all && (opts.spaces || opts.spacesOff)) for (const j of jobs) if (!j.scenario.spaces && j.scenario.variant !== 'first-run') j.scenario = { ...j.scenario, spaces: opts.spaces, spacesOff: opts.spacesOff }
  for (const j of jobs) {
    j.scenario = { loggedOut: false, booting: false, variant: 'artboard', spaces: false, ...j.scenario, ...runFlags }
    j.name = scenarioName(j.name || nameForPath(j.path, names), j.path, j.scenario, !!j.name) + (opts.tag ? `-${opts.tag}` : '')
  }
  // Two addresses never share a file: the later shot would replace the
  // earlier one without a word. (The same address twice is the same shot.)
  const fileOf = new Map()
  for (const j of jobs) {
    const other = fileOf.get(j.name)
    if (other != null && other !== j.path) throw new Error(`${other} and ${j.path} would both be shot as ${j.name}-<size>-<theme>.png; shoot them in separate runs (with --tag or --out to keep both)`)
    fileOf.set(j.name, j.path)
  }
  // --list: the names, the paths and the screens, nothing shot.
  if (opts.list) {
    for (const j of jobs) console.log(`${j.name}\t${j.path}\t${j.screen || (j.scenario.loggedOut ? signedOutScreen(j.path) : '')}`)
    return 0
  }

  // One browser context per scenario x size x theme: the seeds (session or
  // none, the snapshot, the theme) are per context, and so is the fake PDS,
  // so a click path that writes on one pass never leaks into the next.
  const groups = new Map()
  for (const j of jobs) {
    const k = scenarioKey(j.scenario)
    if (!groups.has(k)) groups.set(k, { scenario: j.scenario, jobs: [] })
    groups.get(k).jobs.push(j)
  }
  const units = []
  for (const g of groups.values()) for (const size of opts.sizes) for (const theme of opts.themes) units.push({ ...g, size, theme })

  const { chromium } = loadPlaywright()
  // --axe: found before anything starts, so a missing axe-core says how to
  // install it rather than failing every shot.
  const axe = opts.axe ? loadAxe(ROOT) : null
  if (axe) console.log(`  --axe: axe-core ${axe.version} (${axe.path})`)

  // --feedback owner | setup: the build has to name the sample account as the board's owner.
  const feedbackOwner = FEEDBACK_OWNER_MODES.includes(opts.feedback) ? PREVIEW_DID : ''
  // --news owner | setup | ask: and as the one that publishes the updates.
  const newsOwner = NEWS_OWNER_MODES.includes(opts.news) ? PREVIEW_DID : ''
  // --community host: and as the one that hosts the community challenges.
  const communityOwner = opts.community === 'host' ? PREVIEW_DID : ''
  let server = null
  let origin = process.env.PREVIEW_URL
  if (origin) {
    origin = origin.replace(/\/+$/, '')
    if (!(await waitForServer(origin, 10_000))) throw new Error(`PREVIEW_URL ${origin} is not answering`)
    // It has to have been started for this run: the fake BFF on this origin,
    // and the fake AppView exactly when --social is on.
    const env = await serverEnv(origin)
    const wrong = serverEnvProblems(env, { origin, bffPath: BFF_PATH, appviewPath: APPVIEW_PATH, social: opts.social, feedbackOwner, newsOwner, communityOwner })
    if (wrong.length) throw new Error(`PREVIEW_URL ${origin} was started for another run: ${wrong.join('; ')}`)
    if (!env) console.log(`  note: PREVIEW_URL ${origin}: couldn't read the server's VITE_* settings (not a Vite dev server?), so they weren't checked`)
  } else {
    server = await startDevServer(await freePort(), { keep: opts.keep, social: opts.social, feedbackOwner, newsOwner, communityOwner })
    origin = server.origin
  }
  const originHost = new URL(origin).host

  console.log(
    `Shooting ${jobs.length} target(s) x ${opts.sizes.join('+')} x ${opts.themes.join('+')} at ${now.toString().slice(0, 21)} (${timezoneId})` +
      (clock ? (clock.getTime() === now.getTime() ? ', clock pinned' : `, clock pinned at ${clock.toString().slice(0, 21)}`) : ', clock live') +
      ` -> ${outDir}`,
  )

  const browser = await chromium.launch({ args: ['--no-sandbox', '--disable-dev-shm-usage'] })
  const problems = []
  const notes = []
  const written = []
  // --writes: every PDS write, whole, for <out>/writes.jsonl.
  const writesLog = []
  // --axe / --aria / --focus-walk: what the run found, for the last line.
  const a11y = { axe: 0, axeFailing: 0, aria: 0, walks: 0, stops: 0, walkFailing: 0 }

  async function runUnit(unit) {
    const { scenario, size: sizeName, theme } = unit
    const size = SIZES[sizeName]
    const os = theme === 'system' ? opts.os : theme // the device's scheme
    const themeLabel = theme === 'system' ? `system-${opts.os}` : theme
    const phase = phaseFor(scenario)
    const label = `[${sizeName} ${themeLabel}${scenario.loggedOut ? ' signed-out' : ''}${scenario.booting ? ' booting' : ''}${
      scenario.variant !== 'artboard' ? ` ${scenario.variant}` : ''
    }${scenario.spaces ? ' spaces' : ''}${scenario.spacesOff ? ' spaces-off' : ''}${scenario.deletion ? ` ${deletionName(scenario.deletion)}` : ''}]`

    // --units metric|imperial: the account's choice, on its preferences
    // record; device:<system> leaves the record without one.
    // --spaces off: the snapshot this device saved holds no private parts
    // (private-fields; nothing else differs). `spacesMode` is the --spaces
    // word itself, for --variant areas: with either, the snapshot holds
    // Body's part; without the flag the variant changes nothing.
    const fixture = buildFixture(PREVIEW_DID, now, { theme, variant: scenario.variant, units: opts.units && !opts.units.device ? opts.units.system : undefined, timeFormat: opts.timeFormat, spaces: !scenario.spacesOff, spacesMode: scenario.spaces ? 'on' : scenario.spacesOff ? 'off' : undefined })
    // --share: one tracker posts as you log, and posting isn't paused (before
    // the repo, the snapshot and the social fixture read the records). A
    // fixture with no trackers (--all's first-run row) is left as it is; the
    // name was checked against the targets' fixture before the run.
    if (opts.share && fixture.snapshot.trackers.length) applyShare(fixture, opts.share)
    // The permissioned side, only when asked for. Off, the app sees a backend
    // with no `space:` grant, which is every deployment today. A new account
    // (first-run) on a host that serves spaces has made none yet: with the
    // sample's own (Resting pulse is a tracker) the account wouldn't be
    // empty and first run would never open. So its last step offers A
    // private space, and Finish makes the personal space (`createSpace`)
    // before the tracker that goes in it. Done here and not in
    // buildSpaceFixture, whose answer per variant ios/Tools reads too.
    const builtSpaces = scenario.spaces ? buildSpaceFixture(PREVIEW_DID, now, { variant: scenario.variant }) : null
    const spaceFixture = builtSpaces && String(scenario.variant || '').split(',').includes('first-run') ? { ...builtSpaces, spaces: [], members: {}, repos: {} } : builtSpaces
    // --groups: two Atmosphere Groups on a fake group host, their spaces in the same store.
    if (spaceFixture && scenario.groups) addGroupFixture(spaceFixture, now)
    const crowd = spaceFixture && scenario.groups && opts.groupMembers ? addCrowd(spaceFixture, opts.groupMembers, now) : []
    const waiting = scenario.groups && opts.groupRequests !== null ? { count: opts.groupRequests, crowd: requestCrowd(opts.groupRequests, now) } : null
    // The signed-in account is in its own group, so it has to resolve too.
    const spaceProfiles = scenario.spaces
      ? [{ did: fixture.did, handle: fixture.handle, displayName: fixture.displayName }, ...SPACE_MEMBERS, ...(scenario.groups ? GROUP_PEOPLE : []), ...crowd, ...(waiting?.crowd || []).map((w) => w.person)]
      : null
    const repo = makeRepo(fixture)
    const spaces = makeSpaceRepo(spaceFixture)
    // --feedback (and --all, whose rows open the board): the feedback board's
    // records, the sample account's own in its live repo. Never for a new
    // account (first run), which has sent none.
    const feedbackMode = scenario.loggedOut ? null : opts.feedback || (opts.all ? 'open' : null)
    const fb = feedbackMode ? buildFeedbackFixture(fixture, now, feedbackMode) : null
    if (fb && !String(scenario.variant || '').split(',').includes('first-run')) for (const o of fb.own) repo.put(o.collection, o.rkey, o.value)
    const groupHost = spaces && scenario.groups ? makeGroupHost({ spaces, me: PREVIEW_DID, signedIn: opts.groupSession, now, waiting, room: opts.groupRoom, admin: ['list', 'alone'].includes(opts.access) }) : null
    // --bsky-profile: the account's own Bluesky profile record (first run's Use Bluesky).
    if (opts.bskyProfile) repo.put('app.bsky.actor.profile', 'self', bskyProfileRecord(fixture))
    // --social: the people, their repos and the AppView over them, built from
    // this context's own fixture; --referral alone answers who they are.
    // Signed out, the people's profiles, DIDs and repos answer too (a visitor
    // reads a public page off the owner's PDS, as in production), and the
    // AppView stays dark unless --social lights it.
    const bskyBio = opts.bskyProfile ? BSKY_BIO : ''
    // --community: what the app's account hosts (community.mjs), and who is in it.
    const community = buildCommunityFixture({ now, mode: opts.community || (opts.all ? 'open' : null), ...(communityOwner ? { owner: communityOwner } : {}) })
    const social = opts.social || scenario.loggedOut ? buildSocialFixture(fixture, now, { stripe: opts.stripe, bskyBio, referrals: opts.referrals, community }) : null
    if (opts.pictures) addPictures(fixture, social)
    const recordsOf = (did) => (did === fixture.did ? repo.collections().flatMap((c) => repo.list(c)) : Object.values(social?.repos[did] || {}))
    const pictureAnswer = makePictures({ faces: opts.pictures, did: fixture.did, recordsOf })
    // --groups with --social: the groups' declarations, for Find a group.
    if (social && scenario.groups) addGroupDeclarations(social, now)
    // --social adds Alex's own few (the like on Mira's Run, two Bluesky follows).
    if (social && opts.social) for (const o of social.own) repo.put(o.collection, o.rkey, o.value)
    // --moderator, --moderated: what moderators have done, and the queue (moderation.mjs).
    const moderation =
      opts.social && (opts.moderator || opts.moderated)
        ? buildModeration(social, { marks: parseMarks(opts.moderated), moderator: opts.moderator, me: { did: fixture.did, handle: fixture.handle }, now, feedback: fb })
        : null
    const appview = opts.social
      ? buildAppView(social, {
          moderation,
          log: opts.verbose ? (m) => console.log(`    ${label} [appview] ${m}`) : null,
          // What production would answer differently (a 400, a 500): always said.
          warn: (m) => {
            console.log(`    ${label} [appview] ${m}`)
            notes.push(`${label} [appview] ${m}`)
          },
          mode: opts.appview,
        })
      : null
    const net =
      social || referrer
        ? makeSocialNet({ directory: social ? social.directory : buildDirectory(fixture, { bskyBio }), repos: social?.repos || null, liveRepo: repo, did: fixture.did, counts: appview?.followCounts, pds, faceOf: opts.pictures ? faceOf : null })
        : null
    // The other hosts' answers: the people's, and over them the feedback board's.
    const bffState = { blobs: 0, repos: {} }
    const people = fb ? makeFeedbackNet({ fb, liveRepo: repo, did: fixture.did, under: net }) : net
    // Over those, the index of links' about the account.
    const links = makeLinkNet({ rows: sampleLinks(now), did: fixture.did, mode: opts.links, under: people })
    // And over those the app's own account, which every launch asks for its
    // updates: in the sample account's own repo where that one publishes.
    const newsMode = opts.news || (opts.all ? 'open' : null)
    const news = buildNewsFixture({ me: fixture.did, mira: FRIENDS[0].did, now, mode: newsMode })
    const appRepo = (bffState.repos[NEWS_ACCOUNT.did] = makeRepo({ did: NEWS_ACCOUNT.did, records: {} }))
    const newsRepo = newsOwner ? repo : appRepo
    for (const o of news.rows) newsRepo.put(o.collection, o.rkey, o.value)
    for (const o of community.rows) (communityOwner ? repo : appRepo).put(o.collection, o.rkey, o.value)
    // The app's own account is there in every run, whoever publishes the updates.
    const appNet = makeNewsNet({ mode: newsOwner ? null : newsMode, repo: appRepo, owner: NEWS_ACCOUNT.did, community: community.mode, under: links })
    const reach = newsOwner ? makeNewsNet({ mode: newsMode, repo: newsRepo, owner: newsOwner, under: appNet }) : appNet
    // What holds a read on purpose until the shot (--appview hold, --pds
    // hold): a region still busy then is the state being shot.
    const holding = opts.appview === 'hold' || pds?.mode === 'hold'
    // The sign-in round trip of the target under way: what the fake
    // /oauth/login was asked (null until a step signs in), and the problems
    // already said for it (once each).
    const trip = { login: null, said: new Set() }
    const once = (message) => {
      if (trip.said.has(message)) return
      trip.said.add(message)
      problems.push(tag(message))
    }
    // Signed out and not yet back from signing in: a write anywhere is a failure.
    const visitor = () => scenario.loggedOut && !trip.login

    // --units device:<system>, and --units signed out (a visitor has no
    // account to read a choice from): the device's language says the system
    // (units.js reads navigator.language for the region). The context's own
    // locale stays --locale's, so dates format as they always do.
    const deviceLanguage = opts.units && (opts.units.device || scenario.loggedOut) ? (opts.units.system === 'imperial' ? 'en-US' : 'en-GB') : null

    const context = await browser.newContext({
      viewport: size.viewport,
      deviceScaleFactor: size.deviceScaleFactor,
      isMobile: size.isMobile,
      hasTouch: size.hasTouch,
      colorScheme: os,
      locale: opts.locale,
      timezoneId,
      // No transition mid-shot, unless --motion asks for the frames of one.
      reducedMotion: opts.motion ? 'no-preference' : 'reduce',
    })
    // Date.now() and new Date() return this instant for the whole run; timers
    // still fire, so effects and toasts behave.
    if (clock) await context.clock.setFixedTime(clock)

    // Seed storage before ANY page script runs, so index.html's pre-paint
    // theme script, useAuth's hadSession() and the store's cache read all see
    // it. Signed out, only the device keys a stranger's browser could hold
    // land: the theme choice and the shortcuts setting.
    await context.addInitScript(
      ({ did, token, snapshot, storage, themeKey, theme, signedIn: here, seen, seenNotifications, unread, shortcutsKey, shortcutsOff, always, deviceLanguage, accounts, once, heard }) => {
        // --units: the device's language, before the app reads it.
        if (deviceLanguage) {
          try {
            Object.defineProperty(Navigator.prototype, 'language', { configurable: true, get: () => deviceLanguage })
            Object.defineProperty(Navigator.prototype, 'languages', { configurable: true, get: () => [deviceLanguage] })
          } catch {}
        }
        try {
          const q = new URLSearchParams(location.search)
          // Once a deletion ended here, this tab's device is as the app left
          // it: nothing is seeded again and nothing wiped. What a
          // deleting:<state> starts with is there once.
          if (here && localStorage.getItem('tracker-deleted')) sessionStorage.setItem('preview-account-gone', '1')
          const gone = !!sessionStorage.getItem('preview-account-gone')
          const signedIn = here && !gone
          if (once && !sessionStorage.getItem('preview-seeded-once')) {
            sessionStorage.setItem('preview-seeded-once', '1')
            if (heard) sessionStorage.setItem('preview-account-gone', '1')
            for (const [k, v] of Object.entries(once)) localStorage.setItem(k, v)
          }
          // Device keys any browser could hold (--referral's pending invite).
          for (const [k, v] of Object.entries(always || {})) localStorage.setItem(k, v)
          // --accounts: a switch moved the pointer to another account's
          // token and reloaded; that document is the other account's, so the
          // fixture account isn't seeded over it.
          const switched = !!accounts && Object.keys(accounts.tokens).includes(localStorage.getItem('tracker-backend-did'))
          if (signedIn && !switched) {
            localStorage.setItem('tracker-had-session', '1')
            localStorage.setItem('tracker-backend-did', did)
            localStorage.setItem('tracker-backend-session-' + did, token)
            // The snapshot, as the value the app moves into its database
            // (state/deviceCopy.js). --cold: none, and the empty value says
            // that one an earlier target's load left there is none either.
            localStorage.setItem('tracker-cache-v2-' + did, snapshot == null ? '' : snapshot)
            // --social: the Notifications page opens with last night's and
            // today's still new; everywhere else everything is read.
            const notif = seenNotifications != null && (unread || location.pathname.startsWith('/notifications')) ? seenNotifications : seen
            localStorage.setItem('tracker-notif-seen-' + did, String(notif))
            for (const [k, v] of Object.entries(storage)) localStorage.setItem(k, v)
          } else if (!signedIn && !gone && !((q.has('session') || q.has('error')) && q.has('signin'))) {
            // Signed out, every target starts as a stranger's browser: a
            // session an earlier target's sign-in round trip left (its token,
            // the hint, the snapshot its load wrote), a sign-in it started
            // (tracker-backend-signin, oauth-client-backend.js#SIGN_IN_KEY)
            // goes, and so does a referral an earlier target's ?ref= left
            // (--referral's stays). The callback's own document,
            // ?signin=…&session=…, keeps what it is about to claim and store;
            // a link carrying ?session= with no nonce is a stranger's too.
            for (const k of Object.keys(localStorage)) {
              if (k === 'tracker-had-session' || k === 'tracker-backend-did' || k === 'tracker-backend-signin' || k.startsWith('tracker-backend-session-') || k.startsWith('tracker-cache-v2-')) localStorage.removeItem(k)
              if (k === 'tracker-pending-ref' && !(always || {})[k]) localStorage.removeItem(k)
            }
            localStorage.setItem('tracker-cache-v2-' + did, '') // and what its database holds (deviceCopy.js)
          }
          // --accounts: the other accounts after the wipe above, so a
          // stranger's browser keeps none from an earlier target.
          if (accounts && !gone) {
            localStorage.setItem('tracker-accounts', accounts.list)
            for (const [d, tok] of Object.entries(accounts.tokens)) localStorage.setItem('tracker-backend-session-' + d, tok)
            if (accounts.active) {
              localStorage.setItem('tracker-backend-did', accounts.active)
              localStorage.setItem('tracker-had-session', '1')
            }
          } else if (!signedIn && !gone && !(q.has('session') && q.has('signin'))) localStorage.removeItem('tracker-accounts')
          localStorage.setItem(themeKey, theme)
          if (shortcutsOff) localStorage.setItem(shortcutsKey, '0')
        } catch {}
      },
      {
        did: fixture.did,
        token: SESSION_TOKEN,
        snapshot: opts.cold ? null : JSON.stringify(social ? social.snapshot : fixture.snapshot),
        storage: fixture.storage,
        themeKey: THEME_KEY,
        theme,
        signedIn: !scenario.loggedOut && (scenario.deletion?.kind !== 'deleted' || !!scenario.deletion.heard),
        // deleted:heard: gone from its first document on.
        heard: !!scenario.deletion?.heard,
        once: scenario.deletion ? deletionStorage(scenario.deletion, fixture) : null,
        // --social: read up to last night, so the evening's and today's are new.
        seen: (clock || now).getTime(),
        seenNotifications: social ? social.notifSeen : null,
        unread: !!opts.unread,
        shortcutsKey: CHECKIN_DEVICE_KEYS.shortcuts,
        shortcutsOff: !opts.shortcuts,
        always: referrer ? { 'tracker-pending-ref': referrer } : {},
        deviceLanguage,
        accounts:
          opts.accounts || NEWS_BESIDE_MODES.includes(opts.news) || COMMUNITY_BESIDE_MODES.includes(opts.community)
            ? deviceAccounts(fixture, clock || now, !scenario.loggedOut, { gone: !!opts.accounts && scenario.deletion?.kind === 'deleted' && !scenario.deletion.heard, people: !!opts.accounts, news: NEWS_BESIDE_MODES.includes(opts.news) || COMMUNITY_BESIDE_MODES.includes(opts.community) })
            : null,
      },
    )
    // Steps, unless --motion or --ahead: no other screen's code loads in the
    // background, so a step waits for what it opened and nothing else.
    if (opts.steps.length && !opts.motion && !opts.ahead) await context.addInitScript(holdPreloading)
    if (scenario.deletion) await context.addInitScript(deletionPage, { page: scenario.deletion.page, fast: scenario.deletion.fast, did: fixture.did })

    // --updating: a service worker that controls the page and whose update
    // starts installing and never finishes, so the real launch update gate
    // holds the boot screen (its 10s install budget is the window for the
    // shot). Its loop guard is cleared per document, or the next target in
    // this tab would skip the hold. Push stays unsubscribed.
    // --updating reload: window.__previewUpdate.takeOver() finishes the
    // install and takes control (the gate reloads); the document that reload
    // loads is controlled by the new worker with nothing to install, and
    // keeps the loop guard and the gate's mark for it.
    if (opts.updating) {
      await context.addInitScript(() => {
        let tookOver = false
        try {
          tookOver = sessionStorage.getItem('preview-update-took-over') === '1'
          sessionStorage.removeItem('preview-update-took-over')
          if (!tookOver) sessionStorage.removeItem('tracker-update-reload')
        } catch {}
        const target = () => {
          const l = {}
          return {
            addEventListener(t, f) {
              ;(l[t] ||= new Set()).add(f)
            },
            removeEventListener(t, f) {
              l[t]?.delete(f)
            },
            dispatch(t) {
              for (const f of [...(l[t] || [])]) f({ type: t })
            },
          }
        }
        const url = location.origin + '/sw.js'
        const worker = Object.assign(target(), { state: 'installing', scriptURL: url, postMessage() {} })
        const reg = Object.assign(target(), {
          scope: location.origin + '/',
          installing: null,
          waiting: null,
          active: { state: 'activated', scriptURL: url, postMessage() {} },
          pushManager: { getSubscription: async () => null, permissionState: async () => 'prompt' },
          update() {
            if (!this.installing && !tookOver) {
              this.installing = worker
              this.dispatch('updatefound')
            }
            return Promise.resolve(this)
          },
          unregister: async () => true,
          getNotifications: async () => [],
        })
        const container = Object.assign(target(), {
          controller: reg.active,
          ready: Promise.resolve(reg),
          getRegistration: async () => reg,
          getRegistrations: async () => [reg],
          register: async () => reg,
          startMessages() {},
        })
        Object.defineProperty(Navigator.prototype, 'serviceWorker', { get: () => container, configurable: true })
        window.__previewUpdate = {
          takeOver() {
            try {
              sessionStorage.setItem('preview-update-took-over', '1')
            } catch {}
            for (const state of ['installed', 'activating', 'activated']) {
              worker.state = state
              worker.dispatch('statechange')
            }
            reg.installing = null
            reg.active = worker
            container.controller = worker
            container.dispatch('controllerchange')
          },
        }
      })
    }

    // The fake BFF, with a count of requests in flight so a shot waits for
    // the store's load to finish. --booting holds /oauth/session open until
    // the shot is taken, and --report hold a report's POST.
    const activity = { inflight: 0, last: 0 }
    let hold = null
    // --first-load fail: the collections whose first read has failed, per target.
    const firstLoadSeen = new Set()
    await context.route(`**${BFF_PATH}/**`, async (route) => {
      const req = inJson(route.request())
      const url = new URL(req.url())
      const xrpc = req.headers()['x-xrpc-method']
      // --first-load: the account's own reads fail (each collection's first)
      // or are held until the shot (all of them).
      const firstLoad = firstLoadAction(url.pathname.slice(BFF_PATH.length), { xrpc, params: url.searchParams, did: fixture.did, mode: opts.firstLoad, seen: firstLoadSeen })
      // Delete account's calls, and what a deletion:<state> answers (deletion.mjs).
      const own = bearerOf(req.headers()) === SESSION_TOKEN
      const deleting = own ? deletionAnswer(scenario.deletion, { route: url.pathname.slice(BFF_PATH.length), http: req.method(), xrpc, postData: req.postData(), did: fixture.did, repo, stripe: opts.stripe }) : null
      const held =
        deleting === 'hold' ||
        (scenario.booting && url.pathname === `${BFF_PATH}/oauth/session`) || (opts.report === 'hold' && url.pathname === `${BFF_PATH}/moderation/report`) || firstLoad === 'hold' ? hold : null
      if (!held) activity.inflight++
      activity.last = Date.now()
      try {
        if (held) await held.promise
        if (firstLoad === 'fail' && opts.verbose) console.log(`    ${label} ${currentPath} --first-load fail: ${url.searchParams.get('collection')} answered 503`)
        const bffRoute = url.pathname.slice(BFF_PATH.length)
        const bearer = bearerOf(req.headers())
        // The sign-in round trip: the fake /oauth/login sends the browser
        // straight back to the page it was asked to, with the session (the
        // account's host and its callback left out; flags.mjs#loginAnswer).
        const login = bffRoute === '/oauth/login' ? loginAnswer(url.searchParams, { origin, token: SESSION_TOKEN, did: fixture.did, fail: opts.signIn === 'fail' }) : null
        if (login?.problem) once(login.problem)
        if (login?.redirect != null && opts.signIn !== 'fail') {
          trip.login = { handle: login.handle, redirect: login.redirect }
          if (opts.verbose) console.log(`    ${label} ${currentPath} signed in as ${login.handle}: back to ${login.redirect}`)
        }
        // Signed out, a route that needs a session gets the real backend's
        // 401, and the call is a failure: a public page reads the owner's
        // PDS and the AppView directly, never through the BFF.
        const refused = !login && scenario.loggedOut && bearer !== SESSION_TOKEN ? signedOutRefusal(bffRoute, { http: req.method(), xrpc }) : null
        if (refused) once(`signed out, the page called the BFF's ${refused.what}, which needs a session (answered 401, as the real backend does)`)
        const res = login
          ? login.response
          : refused
            ? refused.response
            : firstLoad === 'fail'
              ? firstLoadFailure()
              : handleBff(repo, fixture, url.pathname, url.searchParams, { http: req.method(), header: xrpc, bearer }, req.postData(), spaces, scenario.loggedOut, { stripe: opts.stripe, limits: opts.limits, prices: opts.prices, invites: opts.invites, friends: social ? invitedBy(social, fixture.did) : [], access: opts.access, hostedGroups: opts.hostedGroups, usage: opts.usage, people: opts.access ? Object.fromEntries([...buildDirectory(fixture).values()].map((p) => [p.key, p.did])) : null, pictures: opts.pictures, spacesEarly: opts.spacesEarly, now, failWrites: opts.failWrites, report: opts.report, terms: opts.terms, email: opts.email, state: bffState, groups: groupHost, repos: social?.repos, moderation, feedback: feedbackMode, news: newsMode, deletion: scenario.deletion, deleting: deleting === 'hold' ? json({ success: false, error: 'held' }, 503) : deleting })
        // Every write the app makes lands in the fake PDS (and is echoed with
        // --verbose, and kept whole with --writes).
        const wrote = opts.verbose && describeWrite(url.pathname.slice(BFF_PATH.length), { http: req.method(), xrpc, postData: req.postData() })
        const row = opts.writes && writeRow(bffRoute, { xrpc, postData: req.postData() })
        if (row) writesLog.push({ shot: `${label} ${currentPath}`, status: res.status, ...row })
        const refusedBy = refused ? 'signed out' : url.pathname.endsWith('/moderation/report') ? '--report' : '--fail-writes'
        if (wrote) console.log(`    ${label} ${currentPath} ${res.status >= 400 ? `was refused (${res.status}, ${refusedBy})` : 'wrote'} ${wrote}`)
        await route.fulfill(res)
      } catch {
        // The page moved on (or the context closed) while a request was held.
      } finally {
        if (!held) activity.inflight--
        activity.last = Date.now()
      }
    })
    // A page's card (api/og.js), drawn over this run's people.
    const cards = makeCards({ net, appview, now })
    await context.route(`${origin}/api/og**`, async (route) => {
      activity.inflight++
      try {
        await route.fulfill(await cards(new URL(route.request().url())))
      } catch (e) {
        notes.push(`${label} ${currentPath}: the card wasn't drawn (${e.message})`)
        await route.fulfill({ status: 500, contentType: 'text/plain', body: 'og error' }).catch(() => {})
      } finally {
        activity.inflight--
        activity.last = Date.now()
      }
    })
    // --social: the fake AppView (PostgREST) on this same origin, counted
    // like the BFF so a shot waits for its reads too.
    if (appview) {
      await context.route(`**${APPVIEW_PATH}/**`, async (route) => {
        const req = route.request()
        // --appview hold: nothing answers before the shot (and a held read
        // isn't waited for), so the loading states can be shot.
        const held = opts.appview === 'hold' ? hold : null
        if (!held) activity.inflight++
        activity.last = Date.now()
        try {
          // Signed out, the AppView is read and never written.
          if (visitor() && isWriteMethod(req.method())) once(`signed out, a ${req.method()} reached the AppView (${new URL(req.url()).pathname.slice(APPVIEW_PATH.length)}); a public page writes nothing`)
          if (held) await held.promise
          // handle() never throws: anything it can't answer is a 500, reported.
          const res = appview.handle({ method: req.method(), url: new URL(req.url()), headers: req.headers(), postData: req.postData() })
          await route.fulfill(res)
        } catch {
          // The page moved on.
        } finally {
          if (!held) activity.inflight--
          activity.last = Date.now()
        }
      })
    } else {
      // Without --social nothing may reach the fake AppView's path: if a
      // reused server sends it there, say so rather than let Vite answer HTML.
      await context.route(`**${APPVIEW_PATH}/**`, async (route) => {
        problems.push(`${label} ${currentPath}: a request reached ${APPVIEW_PATH} without --social (the dev server's VITE_SUPABASE_URL points there)`)
        await route.fulfill({ status: 200, contentType: 'application/json', body: '[]' }).catch(() => {})
      })
    }
    // … and everything that isn't this dev server (the people's profiles,
    // DIDs and PDS repos first, with --social, --logged-out or --referral).
    // Signed out, nothing is sent anywhere but a read. --pds hold holds a
    // read of the people's PDS until the shot, uncounted (as --appview hold).
    await context.route(
      (u) => u.host !== originHost,
      async (route) => {
        const req = route.request()
        const u = new URL(req.url())
        if (visitor() && isWriteMethod(req.method())) once(`signed out, a ${req.method()} went to ${u.host}${u.pathname}; a public page writes nothing`)
        const pic = pictureAnswer(u)
        if (pic) {
          if (pic.status !== 200) once(`a picture asked for at an address its server doesn't know: ${u.href}`)
          await route.fulfill(pic).catch(() => {})
          return
        }
        // The account's own host: counted, held and failed (--first-load) as
        // the fake BFF's reads are.
        if (u.origin === (opts.pictures ? OWN_BSKY_PDS : OWN_PDS)) {
          const firstLoad = firstLoadAction(null, { xrpc: u.pathname.slice('/xrpc/'.length), params: u.searchParams, did: fixture.did, mode: opts.firstLoad, seen: firstLoadSeen, direct: true })
          const held = firstLoad === 'hold' ? hold : null
          if (!held) activity.inflight++
          activity.last = Date.now()
          try {
            // Under --pictures the account's DID document names this host too, so a visitor's page reads it there.
            if (visitor() && !opts.pictures) once(`signed out, the page read ${u.pathname} off the signed-in account's host`)
            if (held) await held.promise
            const other = Object.values(ACCOUNT_TOKENS).find((p) => p.did === u.searchParams.get('repo'))
            const repoOf = (did) => (did === fixture.did ? repo : other ? accountRepo(other, { state: bffState, repos: social?.repos }) : null)
            await route.fulfill(firstLoad === 'fail' ? firstLoadFailure(true) : ownHostAnswer(u, repoOf))
          } catch {
            // The page moved on, or gave up waiting, while the read was held.
          } finally {
            if (!held) activity.inflight--
            activity.last = Date.now()
          }
          return
        }
        if (reach?.held(u, req.resourceType())) {
          const until = hold
          if (opts.verbose) console.log(`    ${label} ${currentPath} --pds hold: ${u.pathname.slice('/xrpc/'.length)} ${u.searchParams.get('repo') || ''} held until the shot`)
          await until?.promise
        }
        const theirs = reach && reach.handle(u, req.resourceType())
        if (opts.verbose && pds?.mode === 'error' && theirs?.status === 502) console.log(`    ${label} ${currentPath} --pds error: ${u.pathname.slice('/xrpc/'.length)} ${u.searchParams.get('repo') || ''} answered 502`)
        // A page of someone's repo read off their PDS (a public tracker's
        // entries for its metric tiles, P8.2): what it answered.
        if (opts.verbose && theirs?.status === 200 && u.host === PDS_HOST && u.pathname === '/xrpc/com.atproto.repo.listRecords') {
          let page = null
          try {
            page = JSON.parse(theirs.body)
          } catch {}
          const q = u.searchParams
          console.log(`    ${label} ${currentPath} PDS listRecords ${q.get('repo')} ${q.get('collection')}${q.get('cursor') ? ` after ${q.get('cursor')}` : ''} (limit ${q.get('limit') || 50}): ${page?.records?.length ?? '?'} record(s)${page?.cursor ? `, more after ${page.cursor}` : ', the last page'}`)
        }
        if (theirs) activity.inflight++
        await route.fulfill(theirs || stubExternal(u, req.resourceType(), spaceProfiles)).catch(() => {})
        if (theirs) {
          activity.inflight--
          activity.last = Date.now()
        }
      },
    )

    const page = await context.newPage()
    let currentPath = ''
    const tag = (t) => `${label} ${currentPath}: ${t}`
    page.on('console', (m) => {
      if (opts.verbose) console.log(`    ${label} [console.${m.type()}] ${m.text().slice(0, 400)}`)
      if (m.type() !== 'error') return
      const text = m.text()
      // The browser's own line for a stubbed or aborted request isn't an app failure.
      if (/Failed to load resource/.test(text)) return
      problems.push(tag(`console.error: ${text.slice(0, 800)}`))
    })
    page.on('pageerror', (e) => {
      if (opts.verbose) console.log(`    ${label} [pageerror] ${e.stack || e.message}`)
      problems.push(tag(`pageerror: ${e.message}`))
    })
    page.on('requestfailed', (r) => {
      if (opts.verbose) console.log(`    ${label} [requestfailed] ${r.url()} ${r.failure()?.errorText || ''}`)
    })
    // The scripts the dev server serves in flight (a lazy screen's chunk), so
    // a step's screen is let settle before the next step or the shot.
    const scripts = watchScripts(page, origin)
    // A step that leaves the document (a sign-in's trip through the fake
    // /oauth/login, a reload) shows as a navigation request in the main frame.
    let documents = 0
    page.on('request', (r) => {
      try {
        if (r.isNavigationRequest() && r.frame() === page.mainFrame()) documents++
      } catch {
        // A service worker's request has no frame.
      }
    })

    try {
      for (const job of unit.jobs) {
        currentPath = job.path
        if (scenario.booting || scenario.deletion || holding || opts.report === 'hold' || opts.firstLoad === 'hold') hold = deferred()
        // Every target's first load is a first load, and a signed-out one
        // starts signed out.
        firstLoadSeen.clear()
        trip.login = null
        trip.said.clear()
        let jobPhase = phase
        const file = join(outDir, `${job.name}-${sizeName}-${themeLabel}.png`)
        try {
          if (opts.offline) await context.setOffline(false)
          await page.goto(origin + job.path, { waitUntil: 'domcontentloaded' })
          // A public page signed out reads other hosts: give what is busy
          // longer to settle (not what --appview or --pds hold holds on
          // purpose).
          const busyMs = scenario.loggedOut && isPublicPath(job.path) && !holding ? 6000 : 3000
          // --updating reload holds the boot screen first, as --updating does.
          await waitForApp(page, opts.updating === 'reload' ? 'booting' : phase, activity, { quiet: !scenario.booting, busyMs })
          // A record permalink's /log opens the log sheet over the tracker's
          // page, outside <main> and from a lazy chunk, so the screen can
          // settle first under load: wait for the sheet (a tracker that
          // can't be logged opens none, which the timeout lets through).
          if (!scenario.loggedOut && !scenario.booting && /^\/(profile|space)\/.+\/log$/.test(job.path.split('?')[0])) {
            await page.waitForSelector('[role="dialog"]', { state: 'visible', timeout: 10_000 }).catch(() => {})
          }
          // deleting:<state>: "Go on deleting", and the words it comes to.
          if (scenario.deletion && !scenario.loggedOut && !isLegalPath(job.path)) await playDeletion(page, scenario.deletion)
          // --updating: the words come once the hold has lasted (ANNOUNCE_MS).
          if (opts.updating) {
            await page.waitForFunction(() => [...document.querySelectorAll('[role="status"]')].some((e) => e.textContent.includes('Updating the app')), null, {
              timeout: 7000,
            })
            await page.waitForTimeout(150)
          }
          // --updating reload: the new build takes control now.
          if (opts.updating === 'reload') {
            const shotOf = (part) => join(outDir, `${job.name}-${part}-${sizeName}-${themeLabel}.png`)
            for (const n of await updateReload(page, { phase, activity, busyMs, documents: () => documents, motion: opts.motion, motionRate: opts.motionRate, shotOf })) notes.push(tag(n))
          }
          // --social on Notifications: it marks what it read as read 800 ms
          // after the read, so let that land before the shot.
          if (opts.social && job.path.startsWith('/notifications')) {
            await page.waitForTimeout(1000)
            await waitQuiet(activity)
          }
          // --preload (on with --offline): every lazy screen's module, while
          // the dev server can still serve it, so a step can reach any screen.
          if (opts.preload) {
            for (const f of await preloadModules(page, lazyUrls)) notes.push(tag(`--preload: ${f.url} did not load (${f.error})`))
          }
          // --offline: the app has booted and loaded; now the network goes.
          if (opts.offline) {
            await context.setOffline(true)
            await page.waitForTimeout(400)
          }
          if (opts.safeArea) await setSafeArea(page, opts.safeArea)
          // --motion: the app's own loading of the other screens goes on, since
          // a page transition is drawn only to a screen whose code it has; let
          // that end, so the first frames aren't of a change made at once.
          if (opts.motion && opts.steps.length) await settleScreen(page, scripts)
          // Where the steps start: a sign-in round trip must come back here.
          const startedAt = opts.steps.length ? await page.evaluate(() => location.pathname + location.search) : null
          if (opts.motion && opts.motionRate !== 1) await slowMotion(page, opts.motionRate)
          for (const [n, step] of opts.steps.entries()) {
            const before = documents
            try {
              // --motion: the frames are shot while the step runs.
              const frames =
                opts.motion && ['click', 'press', 'goto', 'swipe', 'drag'].includes(step.kind)
                  ? shootFrames(page, opts.motion, (ms) => join(outDir, `${job.name}-step${n + 1}-${ms}ms-${sizeName}-${themeLabel}.png`))
                  : null
              await runStep(page, step, opts.verbose ? (m) => console.log(`    ${tag(m)}`) : null)
              for (const f of (await frames) || []) notes.push(tag(`--motion: ${f}`))
              if (deletes(scenario, job) && step.kind !== 'absent' && step.kind !== 'type') await settleDeletion(page)
              // The step left the document: back from signing in, the gate
              // settles on the account's phase (ready); anything else on the
              // scenario's own. Either way it is a new page: wait for the app.
              if (documents !== before) {
                if (trip.login) jobPhase = phaseFor({ ...scenario, loggedOut: false })
                // Delete account reloads as it ends, stops or lets go of a device.
                if (deletes(scenario, job)) jobPhase = DELETION_PHASES
                await waitForApp(page, jobPhase, activity)
              }
              // Where the step led draws before the next step reads the page:
              // a lazy screen's chunk in, the screen key steady
              // (flags.mjs#settleScreen). An --absent or a --type moves nothing.
              if (step.kind !== 'absent' && step.kind !== 'type') {
                const settled = await settleScreen(page, scripts)
                if (!settled.settled) notes.push(tag(`after step ${step.kind} "${step.arg}" the screen was still moving at ${settled.at} (${settled.screen}) after 15 s`))
              }
              // A --type moves no screen, but what the typing shows (an offer
              // under a field) draws a frame or two later: let it paint.
              if (step.kind === 'type') await page.evaluate(() => new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(() => setTimeout(r, 50)))))
            } catch (e) {
              problems.push(tag(`step ${step.kind} "${step.arg}" failed: ${String(e.message || e).split('\n')[0]}`))
              break
            }
          }
          if (opts.steps.length) {
            // The steps' screen's own reads, then its busy regions (as on load).
            await waitQuiet(activity)
            await page.waitForFunction(() => !document.querySelector('main [aria-busy="true"]'), null, { timeout: busyMs }).catch(() => {})
          }
          if (opts.wait) await page.waitForTimeout(opts.wait)
          const f = await pageFacts(page)
          // Signed out, the address decides the frame and the screen key, and
          // a page loaded with no steps stays at its address (less what the
          // app takes off at boot: ref, session, did, error);
          // back from signing in, the address is where the steps started.
          const roundTrip = !!trip.login
          const signedOut = scenario.loggedOut && !roundTrip
          const screen = job.screen || (signedOut && f.app === 'signed-out' ? signedOutScreen(f.path) : null)
          const want = job.expectPath || (roundTrip ? startedAt : signedOut && !opts.steps.length ? landingAddress(job.path) : null)
          // Steps that finish first run (Not now, Done, Skip) leave the gate
          // ready: a first-run scenario with steps may settle on either.
          // …and one that agrees to the terms leaves them for first run or the app.
          const settledPhase = opts.steps.length && jobPhase === 'onboarding' ? ['onboarding', 'ready'] : opts.steps.length && jobPhase === 'terms' ? ['terms', 'onboarding', 'ready'] : opts.steps.length && deletes(scenario, job) ? DELETION_PHASES : jobPhase
          for (const p of contractProblems(f, { phase: settledPhase, screen, theme: os, want, roundTrip, signedOut, steps: opts.steps.length })) {
            problems.push(tag(p))
          }
          // A public page still busy at the shot is hung on something a
          // visitor never gets (unless --appview or --pds hold holds it on
          // purpose).
          if (f.busy && signedOut && isPublicPath(f.path) && !holding) problems.push(tag(`a region is still aria-busy at the shot (${f.busyWhat}): a public page signed out must settle`))
          else if (f.busy) notes.push(tag('a region is still aria-busy at the shot'))
          // --axe reads the page as it is about to be shot (before the
          // safe-area tint); it changes nothing the PNG shows.
          const shot = `${job.name}-${sizeName}-${themeLabel}`
          const meta = { shot, name: job.name, png: basename(file), path: job.path, at: f.path, screen: f.screen, app: f.app, size: sizeName, theme: themeLabel, scenario: label.slice(1, -1) }
          const a11yWords = []
          if (axe) {
            try {
              const report = axeReport(await runAxe(page, axe), meta, { notes: opts.axe.notes, version: axe.version })
              writeFileSync(join(outDir, `${shot}.axe.json`), `${JSON.stringify(report, null, 2)}\n`)
              const lines = axeLines(report, `${shot}.axe.json`)
              for (const p of lines.problems) problems.push(tag(p))
              for (const n of lines.notes) notes.push(tag(n))
              a11y.axe++
              if (report.violations.length) a11y.axeFailing++
              a11yWords.push(`axe ${report.violations.length} WCAG, ${report.bestPractice.length} best practice, ${report.incomplete.length} to review`)
            } catch (e) {
              problems.push(tag(`--axe failed: ${String(e.message || e).split('\n')[0]}`))
            }
          }
          if (opts.safeArea) await tintSafeArea(page, opts.safeArea)
          await page.screenshot({ path: file, fullPage: opts.full || !!size.fullPage })
          written.push(file)
          // --aria (it marks inert subtrees for the read) and --focus-walk
          // (it moves focus and scrolls): after the shot, so the PNG is the
          // page untouched.
          if (opts.aria) {
            try {
              writeFileSync(join(outDir, `${shot}.aria.txt`), await ariaText(page))
              a11y.aria++
              a11yWords.push('aria')
            } catch (e) {
              problems.push(tag(`--aria failed: ${String(e.message || e).split('\n')[0]}`))
            }
          }
          if (opts.focusWalk) {
            try {
              const walk = await focusWalk(page, opts.focusWalk.n)
              writeFileSync(join(outDir, `${shot}.focus.json`), `${JSON.stringify({ ...meta, mode: opts.focusWalk.notes ? 'notes' : 'problems', ...walk }, null, 2)}\n`)
              const lines = focusLines(walk, `${shot}.focus.json`, { notes: opts.focusWalk.notes })
              for (const p of lines.problems) problems.push(tag(p))
              for (const n of lines.notes) notes.push(tag(n))
              a11y.walks++
              a11y.stops += walk.stops.length
              if (walk.problems.length) a11y.walkFailing++
              a11yWords.push(`focus ${walk.stops.length} stops, ${walk.problems.length} problem(s)`)
            } catch (e) {
              problems.push(tag(`--focus-walk failed: ${String(e.message || e).split('\n')[0]}`))
            }
          }
          // One write, so a parallel unit's line never lands in between.
          console.log(`  ${label} ${job.path}  ->  ${file}  (${f.app} · ${f.screen})${a11yWords.length ? `\n      ${a11yWords.join(' · ')}` : ''}`)
        } catch (e) {
          problems.push(tag(String(e.message || e).split('\n')[0]))
          // Shoot whatever is there, so the failure can be looked at.
          await page.screenshot({ path: file, fullPage: opts.full || !!size.fullPage }).catch(() => {})
          console.log(`  ${label} ${job.path}  ->  ${file}  (FAILED)`)
        } finally {
          hold?.resolve()
        }
      }
    } finally {
      hold?.resolve()
      scripts.stop()
      await context.close().catch(() => {})
    }
  }

  try {
    await pool(units, opts.jobs, runUnit)
  } finally {
    await browser.close()
    if (server && !opts.keep) stopDevServer(server)
  }

  if (opts.keep && server) console.log(`\nDev server left running at ${server.origin} (VITE_BACKEND_URL=${server.origin}${BFF_PATH})`)
  if (opts.writes) {
    writeFileSync(join(outDir, 'writes.jsonl'), writesLog.map((w) => JSON.stringify(w)).join('\n') + (writesLog.length ? '\n' : ''))
    console.log(`  --writes: ${writesLog.length} write(s) (${writesLog.filter((w) => w.public).length} public) in ${join(outDir, 'writes.jsonl')}`)
  }
  for (const n of notes) console.log(`  note: ${n}`)
  const said = a11ySummary(a11y, opts, outDir)
  if (said) console.log(`\n${said}`)
  if (problems.length) {
    console.error(`\n${problems.length} problem(s):`)
    for (const p of problems) console.error(`  - ${p}`)
    return 1
  }
  console.log(`\n${written.length} screenshot(s) in ${outDir}`)
  return 0
}

// The run's last words on --axe / --aria / --focus-walk (nothing without them).
function a11ySummary(a11y, opts, outDir) {
  const parts = []
  if (opts.axe) parts.push(`axe on ${a11y.axe} shot(s), ${a11y.axeFailing} with WCAG A/AA violations${opts.axe.notes ? ' (notes)' : ''}`)
  if (opts.aria) parts.push(`${a11y.aria} accessibility tree(s)`)
  if (opts.focusWalk) parts.push(`focus walk on ${a11y.walks} shot(s), ${a11y.stops} stops, ${a11y.walkFailing} shot(s) with problems${opts.focusWalk.notes ? ' (notes)' : ''}`)
  if (!parts.length) return null
  return `a11y: ${parts.join('; ')}.${opts.axe || opts.focusWalk ? ` One report: node scripts/preview/a11y-report.mjs ${outDir}` : ''}`
}

function deferred() {
  let resolve
  const promise = new Promise((r) => (resolve = r))
  return { promise, resolve }
}

// No request to the fake BFF in flight, and none for `idle` ms (counted from
// the call, so a load that is about to start still gets its chance).
async function waitQuiet(activity, { idle = 350, max = 8000 } = {}) {
  const start = Date.now()
  while (Date.now() - start < max) {
    if (activity.inflight === 0 && Date.now() - Math.max(activity.last, start) >= idle) return true
    await sleep(50)
  }
  return false
}

// Ready means: the gate settled on the phase this scenario expects
// (<html data-app>, src/app/AppRoot.jsx), the route's screen replaced the
// loading screen (a lazy screen's Suspense fallback is
// main[data-screen="loading"]), and the fake PDS went quiet, so the store's
// first load against it has landed.
async function waitForApp(page, phase, activity, { quiet = true, busyMs = 3_000 } = {}) {
  // `phase` may list the phases a scenario can settle on (--first-load hold).
  const isPhase = (p) => {
    const app = document.documentElement.getAttribute('data-app')
    return Array.isArray(p) ? p.includes(app) : app === p
  }
  try {
    await page.waitForFunction(isPhase, phase, { timeout: 30_000 })
  } catch {
    const f = await pageFacts(page).catch(() => ({}))
    if (phase !== 'signed-out' && f.signin) throw new Error('the sign-in page rendered: the fake /oauth/session was not accepted')
    throw new Error(`html[data-app] stayed "${f.app}" (wanted "${phaseWords(phase)}"), main[data-screen="${f.screen}"]`)
  }
  const settledFor = (p) => (p === 'booting' ? '[data-screen="booting"]' : ':not([data-screen="loading"]):not([data-screen="booting"])')
  const settledNow = async () => settledFor(Array.isArray(phase) ? await page.evaluate(() => document.documentElement.getAttribute('data-app')) : phase)
  try {
    await page.waitForSelector(`main#main[data-screen]${await settledNow()}`, { state: 'attached', timeout: 30_000 })
  } catch {
    const f = await pageFacts(page).catch(() => ({}))
    throw new Error(`no settled main#main[data-screen] (saw "${f.screen}", data-app "${f.app}")`)
  }
  if (quiet) await waitQuiet(activity)
  // A load can still move the gate (ready -> onboarding on a first run), so
  // hold out for the phase again, then for the type.
  await page.waitForFunction(isPhase, phase, { timeout: 10_000 }).catch(() => {})
  // Of several phases, the one it is in now may want another screen.
  if (Array.isArray(phase)) await page.waitForSelector(`main#main[data-screen]${await settledNow()}`, { state: 'attached', timeout: 10_000 }).catch(() => {})
  await page.waitForFunction(() => !document.querySelector('main [aria-busy="true"]'), null, { timeout: busyMs }).catch(() => {})
  await page.evaluate(() => document.fonts?.ready).catch(() => {})
  await page.waitForTimeout(200)
}

async function pageFacts(page) {
  return page.evaluate(() => {
    const html = document.documentElement
    const main = document.getElementById('main')
    return {
      app: html.getAttribute('data-app'),
      theme: html.getAttribute('data-theme'),
      mains: document.querySelectorAll('main').length,
      mainIsMain: !!main && main.tagName === 'MAIN',
      screen: main?.getAttribute('data-screen') ?? null,
      tabindex: main?.getAttribute('tabindex') ?? null,
      h1: document.querySelectorAll('h1').length,
      h1InMain: main ? main.querySelectorAll('h1').length : 0,
      signin: !!document.querySelector('[data-shell="signin"]'),
      // P6.19: the public layout, and the links its bar shows (outside main,
      // as drawn: the copy for the other width is display:none).
      publicShells: document.querySelectorAll('[data-shell="public"]').length,
      barLinks: [...document.querySelectorAll('[data-shell="public"] a[href]')]
        .filter((a) => !a.closest('main') && (a.checkVisibility ? a.checkVisibility({ checkVisibilityCSS: true, visibilityProperty: true }) : a.getClientRects().length > 0))
        .map((a) => ({ name: (a.getAttribute('aria-label') || a.textContent || '').replace(/\s+/g, ' ').trim(), href: a.getAttribute('href') })),
      busy: !!document.querySelector('main [aria-busy="true"]'),
      busyWhat: (() => {
        const el = document.querySelector('main [aria-busy="true"]')
        if (!el) return null
        const words = (el.getAttribute('aria-label') || el.innerText || el.textContent || '').replace(/\s+/g, ' ').trim().slice(0, 60)
        return `${el.tagName.toLowerCase()}${words ? ` "${words}"` : ''}`
      })(),
      scrollWidth: html.scrollWidth,
      width: window.innerWidth,
      path: location.pathname + location.search,
      overlay: document.querySelector('vite-error-overlay') ? (document.querySelector('vite-error-overlay').shadowRoot?.textContent || '(overlay)').slice(0, 400) : null,
      rootEmpty: !document.getElementById('root')?.firstElementChild,
      fonts: [...document.fonts].filter((x) => x.status === 'loaded').map((x) => x.family.replace(/["']/g, '')),
    }
  })
}

// The bar on a public page signed out (app/PublicBar.jsx): the two ways in,
// each a link to its page.
const BAR_LINKS = [
  ['Sign in', '/sign-in'],
  ['Create an account', '/create-account'],
]

// The DOM contract (src/app/Screen.jsx, src/app/AppRoot.jsx, src/app/theme.js;
// signed out, app/Shell.jsx's public layout). `want`: the address the page
// must end at; `roundTrip`: back from signing in; `signedOut`: still signed
// out, so the address decides the frame.
function contractProblems(f, { phase, screen, theme, want, roundTrip = false, signedOut = false, steps }) {
  const out = []
  if (f.overlay) out.push(`vite error overlay: ${f.overlay}`)
  if (f.rootEmpty) out.push('#root rendered nothing')
  if (!phaseOk(f.app, phase)) out.push(`html[data-app] is "${f.app}", wanted "${phaseWords(phase)}"`)
  if (!PHASES.includes(f.app)) out.push(`html[data-app] "${f.app}" is not one of ${PHASES.join(', ')}`)
  const mayBeOut = phaseOk('signed-out', phase)
  if (!mayBeOut && f.signin) out.push('the sign-in page is showing while signed in')
  // The legal pages open while an account is being deleted, with no shell of its.
  const legalMeanwhile = (f.app === 'deleting' || f.app === 'deleted' || f.app === 'terms') && isLegalPath(f.path)
  if (!mayBeOut && !legalMeanwhile && f.publicShells) out.push('the public layout ([data-shell="public"]) is showing while signed in')
  // Signed out, a public page reads in the public layout with its bar; every
  // other address is the sign-in's (or the landing's) frame.
  if (signedOut && f.app === 'signed-out') {
    if (isPublicPath(f.path)) {
      if (f.publicShells !== 1) out.push(`${f.publicShells} [data-shell="public"] on a public page signed out, wanted exactly 1`)
      if (f.signin) out.push('[data-shell="signin"] (the sign-in page) on a public page signed out')
      for (const [name, href] of BAR_LINKS) {
        const hits = f.barLinks.filter((l) => l.name === name)
        if (hits.length !== 1) out.push(`the bar shows ${hits.length} "${name}" link(s), wanted 1`)
        else if (hits[0].href !== href) out.push(`the bar's "${name}" goes to ${hits[0].href}, wanted ${href}`)
      }
    } else {
      if (f.publicShells) out.push(`the public layout at ${f.path}, which is not a public page: signed out it is the sign-in's`)
      if (!f.signin) out.push(`no [data-shell="signin"] at ${f.path} signed out`)
    }
  }
  if (!f.mainIsMain) out.push('no <main id="main">')
  if (f.mains !== 1) out.push(`${f.mains} <main> elements, wanted 1`)
  if (!f.screen) out.push('main#main has no data-screen')
  if (f.tabindex !== '-1') out.push(`main#main tabindex is ${f.tabindex}, wanted -1`)
  if (f.screen === 'error' && screen !== 'error') out.push('the route error screen rendered (data-screen="error")')
  if (screen && f.screen !== screen) out.push(`landed on data-screen="${f.screen}", wanted "${screen}"${steps ? ' (after the steps)' : ''}`)
  if (f.h1 !== 1 || f.h1InMain !== 1) out.push(`${f.h1} h1 on the page (${f.h1InMain} inside main), wanted exactly 1`)
  if (f.theme !== theme) out.push(`html[data-theme] is "${f.theme}", wanted "${theme}"`)
  if (f.scrollWidth > f.width) out.push(`the page is ${f.scrollWidth}px wide, wider than the ${f.width}px viewport (horizontal scroll)`)
  const address = addressProblem(f.path, { want, roundTrip })
  if (address) out.push(address)
  // The type is self-hosted (src/ui/fonts.css); a page in the fallback sans
  // means the @fontsource imports broke.
  if (!WEB_FONTS.some((family) => f.fonts.includes(family))) out.push(`neither web font loaded (${WEB_FONTS.join(', ')}); the page is in the fallback sans`)
  return out
}

// Scripted steps (--click / --type / --press / --swipe / --drag / --goto / --absent / --upload),
// applied to every target in order. A click finds a control by its accessible name first (exact, then
// substring, across the roles a control can have), then any visible text;
// `sel:` prefixes a CSS selector; `nth:<n>:<text>` picks the n-th match;
// `twice:` before either is a double click.
async function runStep(page, step, log = null) {
  // --goto: the app moves on to another path, no reload (flags.mjs#gotoPath);
  // --verbose says how and where it landed.
  if (step.kind === 'goto') {
    const g = await gotoPath(page, step.path || step.arg)
    log?.(`--goto ${step.arg}: ${g.how === 'router' ? 'through the router' : 'pushState and popstate (app/nav.js could not be had)'}, ${g.from.at} (${g.from.screen}) -> ${g.to.at} (${g.to.screen})${g.same ? ', the same <main> in place' : ''}`)
  } else if (step.kind === 'upload') {
    // --upload: the files on the dialog's file input (flags.mjs#uploadFiles),
    // then the reading waited out.
    const u = await uploadFiles(page, step.files)
    log?.(`--upload ${step.arg}: ${u.files} file(s), read in ${u.busyMs} ms`)
    await page.waitForTimeout(350)
    return
  } else if (step.kind === 'absent') {
    // --absent: no control by that name shows (a public page's Follow, Like,
    // Join, the reply field): a role --click finds, or a text field, named
    // exactly that; `~<text>` for a name containing it, any case
    // (~More: finds "More: report or block Sam", ~Unfollow "Following Mira
    // Okafor. Unfollow"); `re:<pattern>` for a name matching it (re:^Follow\b
    // finds "Follow Mira Okafor", not the "212 followers" link).
    // flags.mjs#absentName.
    const { name, exact, what } = absentName(step.arg)
    for (const role of [...CLICK_ROLES, 'textbox', 'combobox']) {
      const n = await page.getByRole(role, exact === undefined ? { name } : { name, exact }).count()
      if (n) throw new Error(`${n} ${role}${n > 1 ? 's' : ''} ${what} on the page`)
    }
    return
  } else if (step.kind === 'swipe') {
    // --swipe: a finger's drag through CDP's touch events (Playwright's own
    // touchscreen only taps), so the page's pointer events say "touch".
    const box = await page.locator(step.sel).first().boundingBox()
    if (!box) throw new Error(`--swipe: nothing drawn matches ${step.sel}`)
    const x = box.x + box.width / 2
    const y = box.y + box.height / 2
    const cdp = await page.context().newCDPSession(page)
    const touch = (type, px, py) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: type === 'touchEnd' ? [] : [{ x: px, y: py }] })
    try {
      await touch('touchStart', x, y)
      for (let i = 1; i <= 8; i++) {
        await touch('touchMove', x + (step.dx * i) / 8, y + (step.dy * i) / 8)
        await page.waitForTimeout(16)
      }
      await touch('touchEnd')
    } finally {
      await cdp.detach().catch(() => {})
    }
    log?.(`--swipe ${step.sel}: ${step.dx},${step.dy} from ${Math.round(x)},${Math.round(y)}`)
    await page.waitForTimeout(350)
    return
  } else if (step.kind === 'drag') {
    // --drag: held, carried and let go, by a finger where the page has touch
    // and by the mouse elsewhere. `hold` leaves it in the air for the shot.
    const el = page.locator(step.sel).first()
    await el.scrollIntoViewIfNeeded()
    const box = await el.boundingBox()
    if (!box) throw new Error(`--drag: nothing drawn matches ${step.sel}`)
    const x = box.x + box.width / 2
    const y = box.y + box.height / 2
    const finger = await page.evaluate(() => navigator.maxTouchPoints > 0)
    const cdp = finger ? await page.context().newCDPSession(page) : null
    const touch = (type, px, py) => cdp.send('Input.dispatchTouchEvent', { type, touchPoints: type === 'touchEnd' ? [] : [{ x: px, y: py }] })
    const to = (px, py) => (finger ? touch('touchMove', px, py) : page.mouse.move(px, py))
    if (finger) await touch('touchStart', x, y)
    else {
      await page.mouse.move(x, y)
      await page.mouse.down()
    }
    await page.waitForTimeout(500)
    for (let i = 1; i <= 24; i++) {
      await to(x + (step.dx * i) / 24, y + (step.dy * i) / 24)
      await page.waitForTimeout(16)
    }
    await page.waitForTimeout(300)
    log?.(`--drag ${step.sel}: ${step.dx},${step.dy} from ${Math.round(x)},${Math.round(y)}, a ${finger ? 'finger' : 'mouse'}`)
    if (step.hold) return
    if (finger) {
      await touch('touchEnd')
      await cdp.detach().catch(() => {})
    } else await page.mouse.up()
    await page.waitForTimeout(450)
    return
  } else if (step.kind === 'press') await page.keyboard.press(step.arg)
  else if (step.kind === 'type') await page.keyboard.type(step.arg, { delay: 10 })
  else {
    const twice = step.arg.startsWith('twice:')
    const arg = twice ? step.arg.slice('twice:'.length) : step.arg
    const m = /^nth:(\d+):(.*)$/.exec(arg)
    const nth = m ? Number(m[1]) : 0
    const text = m ? m[2] : arg
    if (text.startsWith('choose:')) {
      await chooseOption(page, text.slice('choose:'.length), nth)
      await page.waitForTimeout(350)
      return
    }
    let loc
    if (text.startsWith('sel:')) loc = page.locator(text.slice(4)).nth(nth)
    else {
      outer: for (const exact of [true, false]) {
        for (const role of CLICK_ROLES) {
          const byRole = page.getByRole(role, { name: text, exact })
          if ((await byRole.count()) > nth) {
            loc = byRole.nth(nth)
            break outer
          }
        }
      }
      if (!loc) {
        const exactText = page.getByText(text, { exact: true })
        loc = (await exactText.count()) > nth ? exactText.nth(nth) : page.getByText(text, { exact: false }).nth(nth)
      }
    }
    // A control marked aria-disabled still takes a press (it stays focusable
    // and says why it can't act, like the report sheet's Send offline), but
    // Playwright waits for it to be enabled: press it as a person would.
    const marked = await loc.evaluate((el) => !!el.closest('[aria-disabled="true"]'), null, { timeout: 4000 })
    if (twice) {
      await loc.scrollIntoViewIfNeeded({ timeout: 4000 })
      const box = await loc.boundingBox()
      const at = [box.x + box.width / 2, box.y + box.height / 2]
      await page.mouse.click(...at)
      await page.waitForTimeout(120)
      const under = await page.evaluate(([x, y]) => (document.elementFromPoint(x, y)?.closest('button, a, [role="dialog"]') || document.elementFromPoint(x, y))?.outerHTML.slice(0, 120), at)
      log?.(`--click ${step.arg}: the second half at ${at.map(Math.round)} fell on ${under}`)
      await page.mouse.click(...at, { clickCount: 2 })
      await page.waitForTimeout(350)
      return
    }
    // An answer that can't be undone (ui/Sheet.jsx, data-final) is read first.
    if (await loc.evaluate((el) => !!el.closest('[data-final]'))) await page.waitForTimeout(600)
    try {
      await loc.click({ timeout: 4000, force: marked })
    } catch (e) {
      // A choice drawn as a card (ui/ChoiceCard: New tracker's kinds and
      // sports, New area's templates) hides its radio under its label, which
      // takes every press, so the radio's own name never clicks: press the
      // label, as a person would. Anything else fails as it did.
      const label = await loc.evaluate((el) => (el.matches?.('input[type="radio"], input[type="checkbox"]') && el.labels?.length ? true : false), null, { timeout: 1000 }).catch(() => false)
      if (!label) throw e
      await loc.locator('xpath=ancestor::label[1]').or(page.locator(`label[for="${await loc.getAttribute('id')}"]`)).first().click({ timeout: 4000 })
    }
  }
  await page.waitForTimeout(350)
}

// --updating reload: the new build takes control (the fake worker's
// takeOver), the launch update gate reloads behind the boot screen, and the
// build that loads says "Updating the app" from its first frame, then
// dissolves into the app (app/useBootReveal.js). Shoots the reloaded boot
// screen when it can catch it (`carried`) and, with --motion, the reveal's
// frames from its start (html[data-reveal]: the words going, then the
// crossfade); waits for the app on the scenario's phase. Returns its notes.
async function updateReload(page, { phase, activity, busyMs, documents, motion, motionRate, shotOf }) {
  const notes = []
  const before = documents()
  // The reloaded document's own DOMContentLoaded (the old one's has fired).
  const loaded = page.waitForEvent('domcontentloaded', { timeout: 10_000 }).catch(() => null)
  await page.evaluate(() => window.__previewUpdate.takeOver())
  for (const end = Date.now() + 5000; documents() === before && Date.now() < end; ) await page.waitForTimeout(10)
  if (documents() === before) throw new Error('--updating reload: the gate did not reload when the new build took control')
  await loaded
  if (motion && motionRate !== 1) await slowMotion(page, motionRate)
  const saying = () => [...document.querySelectorAll('[role="status"]')].some((e) => e.textContent.includes('Updating the app'))
  if (motion) {
    // The reveal's frames, from the moment it starts: the words going
    // (html[data-reveal]), then the crossfade (html[data-vt="reveal"]).
    const started = await page
      .waitForFunction(() => document.documentElement.hasAttribute('data-reveal'), null, { polling: 5, timeout: 15_000 })
      .then(() => true)
      .catch(() => false)
    if (started) notes.push(...(await shootFrames(page, motion, (ms) => shotOf(`reveal-${ms}ms`))).map((f) => `--motion: ${f}`))
    else notes.push('--updating reload: no reveal ran (is motion reduced, or the View Transitions API missing?)')
  } else {
    // The reloaded boot screen, still saying it, before the app is drawn.
    const caught = await page
      .waitForFunction(
        () => !!document.querySelector('main#main[data-screen="booting"]') && [...document.querySelectorAll('[role="status"]')].some((e) => e.textContent.includes('Updating the app')),
        null,
        { polling: 5, timeout: 3000 },
      )
      .then(() => true)
      .catch(() => false)
    if (caught) await page.screenshot({ path: shotOf('carried') }).catch((e) => notes.push(`the carried shot failed: ${String(e.message || e).split('\n')[0]}`))
    else notes.push('--updating reload: the reloaded boot screen was gone before the harness caught it (no carried shot)')
  }
  await waitForApp(page, phase, activity, { busyMs })
  if (await page.evaluate(saying)) throw new Error('--updating reload: the app still says "Updating the app" once drawn')
  return notes
}

// --motion-rate: every --dur-* token (src/ui/tokens.css: the app's motion
// all goes through them, view transitions included, which the DevTools
// protocol's playback rate doesn't reach) divided by the rate, on :root.
async function slowMotion(page, rate) {
  await page.evaluate((rate) => {
    const root = document.documentElement
    const cs = getComputedStyle(root)
    for (let i = 0; i < cs.length; i++) {
      const name = cs[i]
      if (!name.startsWith('--dur-')) continue
      const ms = parseFloat(cs.getPropertyValue(name))
      if (Number.isFinite(ms)) root.style.setProperty(name, `${Math.round(ms / rate)}ms`)
    }
  }, rate)
}

// --motion: shoot the page `ms` after now, for each of `offsets` (ascending),
// while the step that started it runs. Returns the frames it couldn't shoot.
async function shootFrames(page, offsets, fileFor) {
  const t0 = Date.now()
  const missed = []
  for (const ms of offsets) {
    const wait = t0 + ms - Date.now()
    if (wait > 0) await page.waitForTimeout(wait)
    else if (wait < -40) missed.push(`the ${ms}ms frame was shot ${-wait}ms late`)
    await page.screenshot({ path: fileFor(ms) }).catch((e) => missed.push(`the ${ms}ms frame failed: ${String(e.message || e).split('\n')[0]}`))
  }
  return missed
}

// --safe-area: stand in for the status bar and the home indicator. The app
// reads every inset through --safe-top / --safe-bottom (src/ui/tokens.css),
// so overriding the two tokens on :root is what env() would do on the device.
async function setSafeArea(page, { top, bottom }) {
  await page.evaluate(
    ({ top, bottom }) => {
      const r = document.documentElement
      r.style.setProperty('--safe-top', top + 'px')
      r.style.setProperty('--safe-bottom', bottom + 'px')
    },
    { top, bottom },
  )
  await page.waitForTimeout(120)
}

// …and tint the two bands iOS would cover (a harness overlay, not app CSS).
async function tintSafeArea(page, { top, bottom }) {
  await page.evaluate(
    ({ top, bottom }) => {
      document.querySelectorAll('[data-preview-overlay]').forEach((n) => n.remove())
      const band = (css) => {
        const d = document.createElement('div')
        d.setAttribute('data-preview-overlay', '')
        d.setAttribute('style', 'position:fixed;left:0;right:0;z-index:2147483647;pointer-events:none;background:rgba(192,57,43,.28);' + css)
        document.body.appendChild(d)
      }
      band('top:0;height:' + top + 'px')
      band('bottom:0;height:' + bottom + 'px')
    },
    { top, bottom },
  )
}

main()
  .then((code) => process.exit(code))
  .catch((e) => {
    console.error(process.argv.includes('--verbose') ? e?.stack || String(e) : `shoot.mjs: ${e?.message || e}`)
    process.exit(1)
  })
