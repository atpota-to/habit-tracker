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
//      land and read back), every call checked against the real BFF's
//      allow-list; under --spaces, spaces.mjs serves the permissioned side
//      (the October 29 alpha's com.atproto.space.* and memberspace.*,
//      /spaces/read, /groups/host and an Open Social group host); every
//      other host gets a harmless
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
  SPACE_PEOPLE,
  buildFixture,
  buildSpaceFixture,
} from './fixture.mjs'
// --spaces: the permissioned side (the alpha PDS's space methods,
// /spaces/read, /groups/host and the group host), and --groups.
import { GROUPS_MODES, groupsDelayMs, makeSpacesWorld, parseGroups, parseSpacesArg, readsHostedGroup, readsOthersGroup, returningDeviceCache, returningDeviceRecords, sessionCapabilities, spacesDeviceStorage, spacesSnapshot } from './spaces.mjs'
// Framework-free and importable from Node (check-tokens.mjs does the same):
// the harness seeds exactly the key the app reads.
import { THEME_KEY } from '../../src/app/theme.js'
// --social and the other run-wide flags (README.md): the fake AppView, the
// social fixture, the other hosts, and the BFF answers and steps they add.
import { APPVIEW_ANON_KEY, APPVIEW_MODES, APPVIEW_PATH, buildAppView } from './appview.mjs'
import { SOCIAL_PDS, buildDirectory, buildSocialFixture, findPerson, referrerRef, socialNames, socialPath } from './socialFixture.mjs'
import { makeSocialNet } from './socialNet.mjs'
import {
  BSKY_BIO,
  REPORT_MODES,
  STRIPE_MODES,
  absentName,
  addressProblem,
  applyShare,
  bearerOf,
  accountDidDoc,
  bffExtra,
  bskyProfileRecord,
  chooseOption,
  describeWrite,
  firstLoadAction,
  firstLoadFailure,
  flagSuffix,
  gotoPath,
  isPublicPath,
  isWriteMethod,
  landingAddress,
  lazyModuleUrls,
  loginAnswer,
  ownHeadAnswer,
  parseFailWrites,
  parseFirstLoad,
  parsePds,
  parseReferrals,
  parseShare,
  preloadModules,
  serverEnv,
  serverEnvProblems,
  overflowProblem,
  settleScreen,
  signedOutName,
  signedOutRefusal,
  signedOutScreen,
  watchScripts,
} from './flags.mjs'
// --axe, --aria, --focus-walk: accessibility checks of the screen as shot.
import { ariaText, axeLines, axeReport, focusLines, focusWalk, loadAxe, parseA11yFlag, runAxe } from './a11y.mjs'

const HERE = dirname(fileURLToPath(import.meta.url))
const ROOT = resolve(HERE, '../..')
const OUT_DIR = process.env.PREVIEW_OUT || join(HERE, 'out')
const BFF_PATH = '/__bff'
const SESSION_TOKEN = 'preview-harness-session-token'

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
const PHASES = ['booting', 'signed-out', 'onboarding', 'ready'] // src/app/gate.js GATE_PHASES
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
  /profile  /profile/edit  /settings  /settings/blocked  /settings/spaces  /settings/invites  /notifications
  /achievements  /leaderboard  /profile/<did>[/<tab>]  /profile/<did>/<nsid>/<rkey>[/history|/log|/edit[/<section>]]
  Fixture shortcuts (the rkeys are generated, so these look the path up):
  detail:<Tracker>  history:<Tracker>  log:<Tracker>  settings:<Tracker>[/<section>]
  activity:<Tracker> (its latest entry)  checkin:<id>  done:<id>  checkins:<id>|new
  challenge:<Name>  challenge-link:<Name> (its record permalink, as a share link opens it)
  activity-link:<Tracker> (its latest entry's record permalink)
  person:<Name>[/<tab>] (person:Alex or person:me: the account's own, by handle)
  folder:<Name>  board:<Title> (a dashboard, --variant dashboards)
  With --spaces: space:<Tracker|Challenge> (a record in a space: Resting pulse, Crew 400 km,
  Ridge 200 km)  group:<Name> (a group's page, /friends/groups?group=<space uri>:
  Morning run crew, Rainshadow riders, Tidepool swimmers, Lantern hikers, Quarry climbers,
  Commons gardeners; with invitee Sunday swim; with refused Hill repeats, Track club, Harbour
  rowers, Dune runners, Orchard walkers)  space-entry:<Person>/<Tracker> (their latest entry
  on that tracker in a space, as its record permalink: space-entry:Rowan/Crew km)
  With --social or --logged-out: activity:<Person>[/<Tracker>]  activity-link:<Person>[/<Tracker>]
  detail:<Person>/<Tracker>  history: log: settings:<Person>/<Tracker>
  challenge:<their challenge>  challenge-link:<their challenge>
  (detail:, settings: and the rest look names up in the --variant fixture)

Flags
  --all                every route in the route table (shell, flows, record permalinks,
                       redirects, not-found, landing, sign-in, create account, the public pages
                       signed out, first run, booting),
                       each checked against the screen key it must land on; both sizes and
                       both themes unless --size / --theme say otherwise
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
                       device), uncounted (Artists heard: a distinct count over more plays than a
                       sync reads), undated (Night walks: a count whose day comes from another field,
                       over more records than a sync reads); comma-separate to combine. first-run
                       expects data-app="onboarding"
  --now <iso>          the fixture's moment AND the browser clock (default: the artboards'
                       ${ARTBOARD_NOW}; \`now\` is the real time; a bare date means local noon)
  --clock <iso|live>   the browser clock only (default: pinned to --now). \`live\` lets it run
  --tz <IANA>          the time zone for the fixture and the browser (default this machine's)
  --expect <key>       fail unless every target lands on main[data-screen="<key>"]
  --expect-path <p>    fail unless every target ends at that address (a path, or a shortcut:
                       person:Mira), its path segments compared decoded (did%3Aplc%3A… is
                       did:plc:…); after a sign-in round trip the default is where the
                       steps started
  --click <text>       after load, click the button/link/tab/radio/checkbox/switch/option/
                       menuitem with that accessible name (else the first visible text
                       match); repeatable, in order. sel:<css> clicks a selector,
                       nth:<n>:<text> the n-th match (0-based), choose:<label>=<option>
                       picks an option in the native <select> with that label
  --type <text>        type into the focused element
  --press <key>        press a key (Enter, Escape, Space, n, /)
  --absent <text>      a step: fail if a button/link/tab/text field/… named exactly <text> shows
                       (~<text>: a name containing it, any case; re:<pattern>: a name matching
                       that regular expression); signed out:
                       --absent "re:^Follow\\b" --absent "~Unfollow" --absent "~Like" --absent ~More:
  --goto <path>        a step: move the loaded app to <path> (or a shortcut, checkin:evening)
                       without a reload, through the app's router (app/nav.js#go, else pushState
                       and popstate); in order with --click/--type/--press
  --resync             a step: the browser's 'online' event, so the store flushes and loads
                       again; a note says how many reads of your public repo it made (none
                       when its head, com.atproto.sync.getLatestCommit on the account's own
                       fake PDS, hadn't moved since the last whole read)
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
  --booting            hold /oauth/session open and shoot the boot screen in the shell
  --spaces [words]     serve atproto Spaces as the October 29 alpha (the typed space: grants, your
                       private space, Morning run crew and five Open Social groups, /spaces/read,
                       /groups/host). Optional comma-separated words: invitee (Imani's Sunday swim
                       lists you and you haven't joined), refused (five groups closed to you that hold
                       records of yours: taken off, deleted, left, switched off, closed to members),
                       lookup-off (this device doesn't look your groups up), partial (Rowan's and
                       Dara's servers don't answer a group read), unheard (Imani's neither, and you
                       hold nothing in Crew 400 km), clock (a clock running here on a space tracker:
                       Stretching, or with refused Track club's Lap clock), empty (with refused:
                       Relay splits, nothing logged, in Track club), returning (the snapshot holds
                       your space records; the spaces cache stays under a gate), unreachable |
                       unreachable-entries (your PDS answers 503 to your private space's reads, or
                       its entries'), capped (its entry listing never ends), unconfirmed (no read of
                       a group someone else runs answers before the shot), queued (with refused:
                       two entries for Hill repeats still in the outbox), timeout (Rowan's server
                       too slow for a group read), budget (no room for Dara in a read's call
                       budget), cut (Morning run crew's writer list stops before Rowan), gone
                       (Rowan deleted his latest Crew km day), idle (Imani logged nothing on Crew
                       400 km), opened (your Seed swaps in Commons gardeners, open to anyone),
                       own-challenge (with refused: Lap ladder, yours, in Track club), unlisted
                       (your groups' listing answers 502, no spaces cache), unopenable (Ferry crew,
                       refused version, and Pier anglers, on no host the app knows, each holding a
                       tracker of yours); and at most one gate: not-granted, signin-refused,
                       wildcard (the space:* grant), pds-off (the PDS doesn't serve spaces), scope
                       (the PDS says the grant doesn't cover it)
  --groups <mode>      the group host misbehaving (with --spaces): error (it answers 503, so a hosted
                       group's read fails too) | hold (no /groups/host answer, nor a hosted group's
                       read, before the shot) | truncated (more of your groups than the backend
                       reads: getActorGroups says truncated) | slow (every answer 1.5 s late);
                       comma-separate to combine (error,slow); hold goes alone
  --social             light the AppView up: a fake PostgREST with the social fixture (friends'
                       check-ins, likes, replies, follows, notifications, levels, standings,
                       discovery, supporters, referrals) and their profiles, DIDs and PDS repos
  --appview <mode>     the AppView misbehaving (implies --social): hold (no answer before the
                       shot: loading states) | error (every read 500) | empty (every read [])
  --pds <mode>[:who]   the people's PDS misbehaving (with --social or --logged-out): error (every
                       read 502: a page's failed state) | hold (no answer before the shot);
                       :<who> (mira, a name, handle or DID; alex) narrows it to that repo. The
                       account's own reads through the fake BFF are untouched
  --unread             with --social: every path opens with the five new notifications (the tab
                       badge, You's "5 new"); without it only /notifications does
  --fail-writes <k>    PDS writes through the fake BFF fail: 5xx (transient: they stay queued)
                       | 4xx (permanent: dropped, then a reload); :<collection> narrows it
                       (4xx:app.bsky.feed.post fails the composer's post alone)
  --referral <who>     a pending referral from one of the fixture people (key, name, handle or
                       DID), as if the app was opened with ?ref=<handle>
  --referrals <n>      n people joined through the account's link (rows in trackerapp_referrals;
                       implies --social), so the invites page's count and ladder can be shot
  --share <T>[:trig]   tracker T posts to Bluesky as you log (its share config on, every log;
                       trig: cadence (default) | goal | record | streak) and preferences.
                       autoShareEnabled is true, so logging it opens the first post's preview
  --stripe <mode>      the fake BFF's /api/stripe/status: off | configured | supporter | error
                       (503: the status didn't load) | hold (no answer before the shot)
  --report <mode>      the fake BFF's /moderation/report: sent (default) | not-set-up | signed-out
                       | rate-limited | error | hold (no answer before the shot: Send stays busy)
  --bsky-profile       an app.bsky.actor.profile record in the account's own repo
  --offline            take the browser offline once the app has booted and loaded (implies
                       --preload)
  --preload            once loaded, import every lazy screen the route table uses (and the log
                       sheet, report sheet, landing), as the PWA precache would have them
  --no-preload         don't, even with --offline (a step to an unloaded screen meets the route error)
  --cold               no store snapshot seeded (tracker-cache-v2-<did>): the app waits for its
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
  --verbose            echo every console message, page error and failed request, every write,
                       and where each --goto landed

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
    expect: null,
    expectPath: null,
    spaces: false, // or the --spaces words: 'on', 'invitee', 'refused,lookup-off', …
    groups: null,
    social: false,
    appview: null,
    pds: null,
    failWrites: null,
    unread: false,
    referral: null,
    referrals: 0,
    share: null,
    stripe: null,
    report: null,
    bskyProfile: false,
    offline: false,
    preload: null, // null: as --offline says
    cold: null, // null: as --first-load says
    firstLoad: null,
    loggedOut: false,
    booting: false,
    shortcuts: true,
    axe: null, // --axe: { notes }
    aria: false,
    focusWalk: null, // --focus-walk: { n, notes }
    all: false,
    jobs: 4,
    list: false,
    keep: false,
    verbose: false,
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
    else if (a === '--goto') o.steps.push({ kind: 'goto', arg: val() })
    else if (a === '--resync') o.steps.push({ kind: 'resync', arg: '' })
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
      // `--spaces` alone is the plain fixture; a word list after it is its
      // variant (read ahead, as --clock is).
      const { value, take } = parseSpacesArg(argv[i + 1])
      if (take) i++
      o.spaces = value
    } else if (a === '--groups') o.groups = parseGroups(val())
    else if (a === '--social') o.social = true
    else if (a === '--appview') {
      o.appview = val()
      if (!APPVIEW_MODES.includes(o.appview)) throw new Error(`--appview must be ${APPVIEW_MODES.join(' | ')}`)
      o.social = true // the AppView only answers with the fake one lit
    } else if (a === '--pds') o.pds = parsePds(val())
    else if (a === '--fail-writes') o.failWrites = parseFailWrites(val())
    else if (a === '--unread') o.unread = true
    else if (a === '--referral') o.referral = val()
    else if (a === '--referrals') {
      o.referrals = parseReferrals(val())
      o.social = true // the count is an AppView read: only the fake one answers it
    } else if (a === '--share') o.share = parseShare(val())
    else if (a === '--stripe') {
      o.stripe = val()
      if (!STRIPE_MODES.includes(o.stripe)) throw new Error(`--stripe must be ${STRIPE_MODES.join(' | ')}`)
    } else if (a === '--report') {
      o.report = val()
      if (!REPORT_MODES.includes(o.report)) throw new Error(`--report must be ${REPORT_MODES.join(' | ')}`)
    } else if (a === '--bsky-profile') o.bskyProfile = true
    else if (a === '--offline') o.offline = true
    else if (a === '--preload') o.preload = true
    else if (a === '--no-preload') o.preload = false
    else if (a === '--cold') o.cold = true
    else if (a === '--no-cold') o.cold = false
    else if (a === '--first-load') o.firstLoad = parseFirstLoad(val())
    else if (a === '--logged-out') o.loggedOut = true
    else if (a === '--booting') o.booting = true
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
    else if (a === '-h' || a === '--help') o.help = true
    else if (a.startsWith('--')) throw new Error(`Unknown flag ${a} (see --help)`)
    else o.targets.push(a)
  }
  if (o.loggedOut && o.booting) throw new Error('--logged-out and --booting do not go together')
  // --first-load is the signed-in account's first load: nothing to load
  // signed out, and --booting never gets that far.
  if (o.firstLoad && (o.loggedOut || o.booting)) throw new Error(`--first-load does not go with ${o.loggedOut ? '--logged-out' : '--booting'}`)
  // --groups is the group host, which only --spaces serves.
  if (o.groups && !o.spaces) throw new Error(`--groups needs --spaces: only then is there a group host (${GROUPS_MODES.join(' | ')})`)
  // --pds is the people's PDS: it answers only with their repos served.
  if (o.pds && !o.social && !o.loggedOut && !o.all) throw new Error("--pds needs --social or --logged-out: only then does the people's PDS answer")
  // --first-load implies --cold (no snapshot to paint) unless --no-cold;
  // --offline implies --preload (the screens' chunks fetched while online)
  // unless --no-preload.
  if (o.cold == null) o.cold = !!o.firstLoad
  if (o.preload == null) o.preload = o.offline
  if (o.all && o.firstLoad) throw new Error('--all checks every route lands on its screen; --first-load keeps them from loading (shoot the routes you want instead)')
  if (o.all) {
    const clash = [
      o.targets.length && 'targets',
      o.steps.length && '--click/--type/--press/--goto/--absent/--resync',
      o.variant && '--variant',
      o.loggedOut && '--logged-out',
      o.booting && '--booting',
      o.spaces && '--spaces',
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

async function startDevServer(port, { keep = false, social = false } = {}) {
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
  // The repo's head: its rev moves on every commit (a put or a delete), as
  // a PDS's does, so the store's head gate (trackerStore#repoHead, asked of
  // com.atproto.sync.getLatestCommit) skips a load only when nothing moved.
  let commits = 0
  const rev = () => `3mpreview${commits.toString(36).padStart(4, '0')}`
  return {
    list: (c) => [...col(c).values()],
    get: (c, rkey) => col(c).get(rkey) || null,
    put(c, rkey, value) {
      const row = { uri: `at://${fixture.did}/${c}/${rkey}`, cid: `bafyreipreview${(++seq).toString(36)}`, value }
      col(c).set(rkey, row)
      commits++
      return row
    },
    del: (c, rkey) => {
      commits++
      return col(c).delete(rkey)
    },
    collections: () => [...repo.entries()].filter(([, m]) => m.size).map(([c]) => c),
    rev,
    head: () => ({ cid: `bafyreipreviewhead${commits.toString(36)}`, rev: rev() }),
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

function handleXrpc(repo, fixture, method, params, body) {
  // The space methods never get here: spaces.mjs answers them (and, with
  // spaces off, the 501 the real proxy gives).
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
        // Its host is the fake PDS (socialFixture.mjs#SOCIAL_PDS), where the
        // store asks for the repo's head (flags.mjs#ownHeadAnswer).
        didDoc: accountDidDoc(fixture, SOCIAL_PDS),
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

// The fake BFF. `world` is spaces.mjs's permissioned side (spaces on or
// off: off, it answers what the real backend does with ENABLE_SPACES unset).
// /groups/host resolves later (a promise): the caller awaits every answer.
function handleBff(repo, fixture, pathname, searchParams, method, postData, world, loggedOut = false, extra = null) {
  const route = pathname.slice(BFF_PATH.length) || '/'
  // Stripe (--stripe, and the checkout hand-off), blob uploads: flags.mjs.
  const own = extra && bffExtra(route, { http: method.http, xrpc: method.header, postData, stripe: extra.stripe, failWrites: extra.failWrites, report: extra.report, state: extra.state })
  if (own) return own
  if (route === '/oauth/session') {
    // --logged-out: nobody has a session until the fake /oauth/login hands
    // its token back (the sign-in round trip); without it, what the real BFF
    // says to a browser with no session (the app never asks before a token).
    if (loggedOut && method.bearer !== SESSION_TOKEN) return json({ success: false, error: 'Missing or invalid authorization header', authenticated: false }, 401)
    return json({
      success: true,
      authenticated: true,
      oauthSessionMissing: false,
      // What this session can do with spaces, as backend/api/oauth/session.js
      // works it out from the granted scope (spaces.mjs#sessionCapabilities):
      // spaceService.probeSupport reads it before it tries listSpaces.
      capabilities: sessionCapabilities(fixture.did, { spaces: world.spaces }),
      user: { did: fixture.did, handle: fixture.handle, displayName: fixture.displayName, avatar: null },
    })
  }
  // The reads that can't go through the XRPC proxy: another member's repo in
  // a space needs a space credential the backend holds, and a group host
  // takes service auth the backend mints.
  if (route === '/spaces/read') return world.read(postData)
  if (route === '/groups/host') return world.groupHost(postData)
  if (route === '/oauth/logout') return json({ success: true })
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
    // The real proxy's allow-list first, then the space methods
    // (spaces.mjs); everything else is the account's own PDS below.
    return world.proxy(xrpc, { http: method.http, params, body }) || handleXrpc(repo, fixture, xrpc, params, body)
  }
  if (route.startsWith('/stripe/')) return json({ success: true, data: { configured: false } })
  if (route.startsWith('/moderation/')) return json({ success: true, report: { id: 'preview-report' } })
  return ok({})
}

// --verbose's line for a space call: what was asked, and what came back.
function spaceCallWords(route, xrpc, params, postData) {
  let b = {}
  try {
    b = JSON.parse(postData || '{}')
  } catch {}
  if (route === '/spaces/read') return `/spaces/read ${b.space} [${(b.collections || []).map((c) => c.split('.').pop()).join(' ')}]${b.dids ? ` dids=${b.dids.length}` : ''}${b.record ? ` record=${b.record.did}/${String(b.record.collection).split('.').pop()}/${b.record.rkey}` : ''}`
  if (route === '/groups/host') return `/groups/host ${b.method} ${b.params?.group || ''}`.trim()
  const q = Object.fromEntries(params.entries())
  return `${xrpc} ${[q.spaceType, q.did, q.space || b.space, q.collection || b.collection].filter(Boolean).join(' ')}`
}
function spaceAnswerWords(res) {
  let b = {}
  try {
    b = JSON.parse(res.body || '{}')
  } catch {}
  const d = b.data || {}
  if (b.success === false) return b.code || b.error || ''
  if (d.refused) return `refused ${d.refused}`
  if (Array.isArray(d.records)) {
    const failed = Array.isArray(d.failures) && d.failures.length ? `, failures ${d.failures.map((f) => `${String(f.did).split(':').pop()} ${f.code}`).join(' ')}` : ''
    return `${d.records.length} records${d.writers ? `, writers ${d.writers.length}` : ''}${d.writersTruncated ? ' (writers truncated)' : ''}${failed}`
  }
  if (Array.isArray(d.spaces) && !d.group) return `${d.spaces.length} spaces`
  if (Array.isArray(d.groups)) return `${d.groups.length} groups${d.truncated ? ', truncated' : ''}`
  if (d.group) return `${d.group.handle}${d.group.viewer ? ` member=${d.group.viewer.member}` : ''}${Array.isArray(d.spaces) ? ` spaces=${d.spaces.length}` : ''}`
  if (Array.isArray(d.members)) return `${d.members.length} members`
  return d.uri || ''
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
  if (url.pathname.includes('/xrpc/')) {
    const m = url.pathname.split('/xrpc/')[1] || ''
    if (m.includes('searchActorsTypeahead')) {
      // Under --spaces the group people can be found (Add people, a group
      // challenge's invite): the fixture's own, by handle or a word of their
      // name, and nobody else. Without it, nobody.
      const term = String(url.searchParams.get('q') || url.searchParams.get('term') || '').trim().toLowerCase()
      const limit = Math.max(1, Math.min(100, Number(url.searchParams.get('limit')) || 10))
      const hit = (p) => String(p.handle || '').toLowerCase().startsWith(term) || String(p.displayName || '').toLowerCase().split(/\s+/).some((w) => w.startsWith(term))
      const actors = spaceMembers && term ? spaceMembers.filter(hit).slice(0, limit).map((p) => ({ did: p.did, handle: p.handle, displayName: p.displayName })) : []
      return json({ actors })
    }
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
// (at://authority/space/type/skey/did/coll/rkey) -> /space/authority/type/skey/did/coll/rkey.
function recordPath(uri, suffix) {
  const rest = String(uri).replace(/^at:\/\//, '')
  const base = rest.includes('/space/') ? `/space/${rest.replace('/space/', '/')}` : `/profile/${rest}`
  return suffix ? `${base}/${suffix}` : base
}

const lower = (s) => String(s || '').trim().toLowerCase()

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

// The account's own trackers in every space of the fixture, and every
// challenge in a group (whoever wrote it), as { uri, value, kind }.
const TRACKER_NSIDS = new Set(['number', 'time', 'list', 'dataset', 'game', 'project'].map((k) => `${NS}.${k}`))
function spaceTrackers(spaceFixture) {
  const out = []
  for (const [space, byRepo] of Object.entries(spaceFixture?.repos || {})) {
    for (const [collection, rows] of Object.entries(byRepo[spaceFixture.did] || {})) {
      if (!TRACKER_NSIDS.has(collection)) continue
      for (const r of rows) if (r.value?.name) out.push({ uri: `${space}/${spaceFixture.did}/${collection}/${r.rkey}`, value: r.value, kind: 'tracker' })
    }
  }
  return out
}
function spaceChallenges(spaceFixture) {
  const out = []
  for (const [space, byRepo] of Object.entries(spaceFixture?.repos || {})) {
    for (const [repoDid, byCol] of Object.entries(byRepo)) {
      for (const r of byCol[`${NS}.challenge`] || []) out.push({ uri: `${space}/${repoDid}/${NS}.challenge/${r.rkey}`, value: r.value, kind: 'challenge' })
    }
  }
  return out
}
// A group's page: the Groups screen with ?group=<space uri> (app/nav.js#groupPagePath).
const groupPagePath = (uri) => `/friends/groups?group=${encodeURIComponent(uri)}`

// Everyone's entries in every space of the fixture, with the tracker each
// names and its name, as { uri, value, did, tracker, trackerName }; and the
// ones a member deleted (--spaces gone: `removed`), which a link still names.
function spaceEntries(spaceFixture) {
  const names = new Map()
  const out = []
  for (const [space, byRepo] of Object.entries(spaceFixture?.repos || {})) {
    for (const [repoDid, byCol] of Object.entries(byRepo)) {
      for (const [collection, rows] of Object.entries(byCol)) {
        if (TRACKER_NSIDS.has(collection)) for (const r of rows) names.set(`${space}/${repoDid}/${collection}/${r.rkey}`, r.value?.name || '')
      }
    }
  }
  for (const [space, byRepo] of Object.entries(spaceFixture?.repos || {})) {
    for (const [repoDid, byCol] of Object.entries(byRepo)) {
      for (const r of byCol[`${NS}.entry`] || []) out.push({ uri: `${space}/${repoDid}/${NS}.entry/${r.rkey}`, value: r.value, did: repoDid, tracker: r.value?.tracker, trackerName: names.get(r.value?.tracker) || '' })
    }
  }
  for (const r of spaceFixture?.removed || []) out.push({ uri: r.uri, value: r.value, did: r.uri.slice(5).split('/')[4], tracker: r.tracker, trackerName: names.get(r.tracker) || '', removed: true })
  return out
}
// space-entry:<Person>/<Tracker>: that person's latest entry (by its day)
// on their tracker of that name in a space, the one --spaces gone deleted
// included. Alex by the words person:Alex takes.
function spaceEntryFor(spaceFixture, person, trackerName) {
  const p = namesAlex(person) ? { did: spaceFixture.did, displayName: 'Alex' } : SPACE_PEOPLE.find((x) => lower(x.displayName) === lower(person) || lower(x.handle) === lower(person))
  if (!p) throw new Error(`space-entry:${person}/…: not one of the space fixture's people (Alex, ${SPACE_PEOPLE.map((x) => x.displayName).join(', ')})`)
  const theirs = spaceEntries(spaceFixture).filter((e) => e.did === p.did)
  const on = theirs.filter((e) => lower(e.trackerName) === lower(trackerName))
  if (!on.length) {
    const have = [...new Set(theirs.map((e) => e.trackerName).filter(Boolean))]
    throw new Error(`space-entry:${person}/${trackerName}: ${p.displayName} has no entries on a tracker by that name in a space${spaceFixture.variant.length ? ` (--spaces ${spaceFixture.variant.join(',')})` : ''}. Have: ${have.join(', ') || 'none'}`)
  }
  return on.sort((a, b) => String(a.value?.date || '').localeCompare(String(b.value?.date || '')) || String(a.value?.createdAt || '').localeCompare(String(b.value?.createdAt || ''))).at(-1)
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
  for (const t of [...spaceTrackers(spaceFixture), ...spaceChallenges(spaceFixture)]) names.set(t.uri.split('/').pop(), { kind: t.kind, name: t.value.name, collection: collectionOf(t.uri) })
  // Everyone's entries in a space (space-entry:), the deleted ones too.
  for (const e of spaceEntries(spaceFixture)) if (e.trackerName && !names.has(e.uri.split('/').pop())) names.set(e.uri.split('/').pop(), { kind: 'entry', name: `${e.trackerName} ${e.value?.date || ''}`.trim(), collection: collectionOf(e.uri) })
  // A group's page names the group (?group=<its space uri>).
  for (const g of spaceFixture?.groups || []) names.set(g.uri, { kind: 'group', name: g.name, collection: null })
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
    lower(SPACE_PEOPLE.find(is)?.displayName) ||
    // The two accounts Alex blocked: profile-blocked-one, as the target names them.
    BLOCKED.find(is)?.handle.split('.')[0] ||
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
  // A group's page (/friends/groups?group=<space uri>) is group-<its name>.
  const group = q && new URLSearchParams(q).get('group')
  if (group && segs.join('/') === 'friends/groups') return slug(`group-${names.get(group)?.name || group}`)
  if (q) words.push(q)
  return slug(words.filter(Boolean).join('-')) || 'home'
}

// person:Alex, person:me: the account's own profile, by handle, as its share
// link names it (utils/shareText.js#profileSharePath).
const ALEX_WORDS = ['me', 'you', 'alex', 'alex rivera']
const namesAlex = (label) => ALEX_WORDS.includes(lower(label)) || isAlex(label)

// --pds <mode>:<who>: `{ did, who }`, the repo that fails and the word for
// the file name ('alex', 'mira'); everyone's (`{ did: null, who: null }`)
// with no <who>. Alex by the words person:Alex takes (namesAlex), anyone
// else by socialFixture.mjs#findPerson (a key, a name, a handle or a DID).
function pdsWho(label, social) {
  if (!label) return { did: null, who: null }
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
function resolvePath(raw, fixture, spaceFixture, social = null) {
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
    // The record permalink a challenge's share link opens
    // (utils/shareText.js#challengeSharePath).
    case 'challenge-link':
      return recordPath(byName(fixture.snapshot.challenges, arg, 'challenge').uri)
    case 'person': {
      if (namesAlex(label)) return `/profile/${fixture.handle}${tail ? `/${tail}` : ''}`
      const f = FRIENDS.find((x) => lower(x.displayName) === lower(label) || lower(x.displayName).split(' ')[0] === lower(label) || x.key === lower(label))
      if (!f) throw new Error(`No friend named "${label}" in the fixture. Have: ${FRIENDS.map((x) => x.displayName).join(', ')}`)
      return `/profile/${f.did}${tail ? `/${tail}` : ''}`
    }
    case 'folder':
      return recordPath(byName(fixture.snapshot.folders, arg, 'folder').uri)
    case 'board': {
      const boards = fixture.snapshot.dashboards || []
      const b = boards.find((x) => lower(x.value?.title) === lower(arg))
      if (!b) throw new Error(`No board titled "${arg}" in the fixture${boards.length ? `. Have: ${boards.map((x) => x.value?.title).join(', ')}` : ' (boards come with --variant dashboards)'}`)
      return `/trackers/board?board=${b.rkey}`
    }
    case 'space': {
      // Your tracker in a space, else a challenge in a group (anyone's).
      if (!spaceFixture) throw new Error('space:<Tracker|Challenge> needs --spaces')
      const records = [...spaceTrackers(spaceFixture), ...spaceChallenges(spaceFixture)]
      return recordPath(byName(records, label, 'record in a space').uri, tail || undefined)
    }
    // A member's check-in in a space, as its record permalink opens it.
    case 'space-entry': {
      if (!spaceFixture) throw new Error('space-entry:<Person>/<Tracker> needs --spaces')
      if (!tail) throw new Error(`${raw}: name the tracker too, space-entry:<Person>/<Tracker> (space-entry:Rowan/Crew km)`)
      return recordPath(spaceEntryFor(spaceFixture, label, tail).uri)
    }
    case 'group': {
      if (!spaceFixture) throw new Error('group:<Name> needs --spaces')
      const g = spaceFixture.groups.find((x) => lower(x.name) === lower(arg) || x.key === lower(arg))
      if (!g) throw new Error(`No group named "${arg}" in the space fixture${spaceFixture.variant.length ? ` (--spaces ${spaceFixture.variant.join(',')})` : ''}. Have: ${spaceFixture.groups.map((x) => x.name).join(', ')} (invitee adds Sunday swim; refused adds Hill repeats, Track club, Harbour rowers, Dune runners and Orchard walkers; unopenable adds Ferry crew and Pier anglers)`)
      return groupPagePath(g.uri)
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
  if (sc.loggedOut) return 'signed-out'
  if (sc.booting) return 'booting'
  if (String(sc.variant || '').split(',').includes('first-run')) return 'onboarding'
  // --first-load hold on a cold device: the gate holds the boot screen while
  // the first load is out (gate.js), or the app draws its own loading shapes.
  if (sc.firstLoad === 'hold' && sc.cold) return ['booting', 'ready']
  return 'ready'
}
const phaseOk = (app, phase) => (Array.isArray(phase) ? phase.includes(app) : app === phase)
const phaseWords = (phase) => (Array.isArray(phase) ? phase.join('" or "') : phase)

const scenarioKey = (sc) => JSON.stringify([!!sc.loggedOut, !!sc.booting, sc.variant || 'artboard', sc.spaces || false])

// A target's file name under a scenario, so shots of the same path in
// different states never overwrite each other. `explicit`: the target named
// itself (an --all row).
function scenarioName(name, path, sc, explicit = false) {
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
  if (sc.variant && sc.variant !== 'artboard' && !n.includes(slug(sc.variant))) n += `-${slug(sc.variant)}`
  // Not a bare '-spaces': '/settings' under --spaces would then be
  // settings-spaces, the name '/settings/spaces' has without it. The
  // --spaces words follow (settings-spaces-with-spaces-refused-lookup-off;
  // a space record's own name already starts space-: space-…-invitee).
  if (sc.spaces) {
    const words = sc.spaces === 'on' || sc.spaces === true ? '' : slug(sc.spaces)
    if (!n.startsWith('space-')) n += '-with-spaces'
    if (words) n += `-${words}`
  }
  return n
}

// --all: every row of the route table (docs/design/spec.md §6, src/app/routes.jsx),
// each with the screen key it must land on and, for a redirect, the address.
// `social`: the social fixture, for the public pages a visitor reads signed
// out (Mira's, off her PDS).
function allJobs(fixture, spaceFixture, social, now) {
  const me = fixture.did
  const s = fixture.snapshot
  const run = byName(s.trackers, 'Run', 'tracker')
  const autumn = byName(s.challenges, 'Autumn kilometres', 'challenge')
  const body = byName(s.folders, 'Body', 'folder')
  const runEntry = latestEntry(fixture, run)
  const entryRkey = runEntry.rkey || splitUri(runEntry.uri).rkey
  const mira = FRIENDS.find((f) => f.key === 'mira')
  const pulse = byName(spaceTrackers(spaceFixture), 'Resting pulse', 'space tracker')
  const rainshadow = spaceFixture.groups.find((g) => g.key === 'rainshadow')
  // The groups closed to you, and a group read missing two people.
  const CLOSED = 'refused,partial'
  const closed = buildSpaceFixture(me, now, { variant: CLOSED }).groups
  const closedGroup = (key) => groupPagePath(closed.find((g) => g.key === key).uri)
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
    job('/friends', 'friends'),
    job('/friends/groups', 'groups'),
    job(`/challenge/${me}/${autumn.rkey}`, 'challenge'),
    job(`/activity/${me}/${entryRkey}`, 'activity'),
    job('/profile', 'you'),
    job('/profile/edit', 'profile-edit'),
    job(`/profile/${mira.did}`, 'profile'),
    job(`/profile/${mira.did}/people`, 'profile'),
    job('/settings', 'settings'),
    job('/settings/blocked', 'blocked'),
    job('/settings/spaces', 'spaces'),
    job('/settings/invites', 'invites'),
    job('/notifications', 'notifications'),
    job('/achievements', 'achievements'),
    job('/leaderboard', 'leaderboard'),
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
    job(recordPath(autumn.uri), 'challenge'),
    job(recordPath(runEntry.uri), 'activity'),
    job(recordPath(body.uri), 'trackers', { expectPath: '/trackers?group=folder' }),
    job(recordPath(run.uri, 'bogus'), 'not-found'),
    job(`/profile/${me}/app.bsky.feed.post/3preview`, 'not-found', { name: 'not-found-unknown-nsid' }),
    job(recordPath(pulse.uri), 'tracker', { scenario: { ...IN, spaces: 'on' } }),
    job(recordPath(pulse.uri, 'edit'), 'tracker-settings', { scenario: { ...IN, spaces: 'on' } }),
    // the groups with the space fakes on: both kinds listed, an Open Social
    // group's page, the Private spaces setting
    job('/friends/groups', 'groups', { scenario: { ...IN, spaces: 'on' } }),
    job(groupPagePath(rainshadow.uri), 'groups', { scenario: { ...IN, spaces: 'on' } }),
    job('/settings/spaces', 'spaces', { scenario: { ...IN, spaces: 'on' } }),
    // closed to you (deleted, closed to members) and a board missing two
    // people: the refusal pages and the wire rules over them
    job('/friends/groups', 'groups', { scenario: { ...IN, spaces: CLOSED } }),
    job(closedGroup('track'), 'groups', { name: 'group-track-club', scenario: { ...IN, spaces: CLOSED } }),
    job(closedGroup('orchard'), 'groups', { name: 'group-orchard-walkers', scenario: { ...IN, spaces: CLOSED } }),
    job(closedGroup('crew'), 'groups', { name: 'group-morning-run-crew', scenario: { ...IN, spaces: CLOSED } }),
    // legacy addresses
    job('/feed', 'friends', { expectPath: '/friends' }),
    job('/challenges', 'groups', { expectPath: '/friends/groups' }),
    job('/challenges/new', 'new-challenge', { expectPath: '/friends/groups/new' }),
    job('/insights', 'trackers-board', { expectPath: '/trackers/board' }),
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
    out(recordPath(pulse.uri), 'sign-in', { scenario: { ...OUT, spaces: 'on' } }),
    out(`/profile/${me}/app.bsky.feed.post/3preview`, 'sign-in', { name: 'sign-in-unknown-nsid' }),
    out('/profile', 'sign-in'),
    out('/profile/edit', 'sign-in'),
    out('/friends', 'sign-in'),
    job('/', 'first-run', { scenario: { variant: 'first-run' }, name: 'first-run' }),
    job('/', 'booting', { scenario: { booting: true } }),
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
  // The space fixture with the --spaces words, so a shortcut finds a group
  // or a record only that variant has (group:Sunday swim with invitee).
  const baseSpaces = buildSpaceFixture(PREVIEW_DID, now, { variant: opts.spaces || '' })
  const names = recordNames(baseFixture, baseSpaces)
  // Shortcuts look names up in the fixture the targets are shot against
  // (--variant), and with --social or --logged-out (whose visitor reads the
  // people's repos) in the people's records too; --all's signed-out rows
  // are Mira's.
  const targetFixture = opts.variant ? buildFixture(PREVIEW_DID, now, { variant: opts.variant }) : baseFixture
  const baseSocial = opts.social || opts.loggedOut || opts.all ? buildSocialFixture(targetFixture, now, { stripe: opts.stripe, referrals: opts.referrals }) : null
  if (baseSocial) for (const [k, v] of socialNames(baseSocial)) if (!names.has(k)) names.set(k, v)
  const referrer = opts.referral ? referrerRef(opts.referral, baseFixture) : null
  // --share names a tracker: say so now if the fixture has none by that name.
  if (opts.share) applyShare(buildFixture(PREVIEW_DID, now, { variant: opts.variant || 'artboard' }), opts.share)
  // --pds <mode>:<who>: whose repo fails, as a DID (and their key, for the
  // file name); said now if the fixtures name nobody so.
  const pds = opts.pds && { ...opts.pds, ...pdsWho(opts.pds.who, baseSocial) }
  const runFlags = { social: opts.social, appview: opts.appview, pds, unread: opts.social && opts.unread, referral: !!referrer, referrals: opts.referrals, stripe: opts.stripe, bskyProfile: opts.bskyProfile, offline: opts.offline, cold: opts.cold, firstLoad: opts.firstLoad, failWrites: opts.failWrites, report: opts.report, share: opts.share, groups: opts.groups }
  // --goto: a path or a shortcut (checkin:evening), looked up as a target is.
  for (const step of opts.steps) if (step.kind === 'goto') step.path = resolvePath(step.arg, targetFixture, opts.spaces ? baseSpaces : null, baseSocial)
  // --preload: the lazy screens' module URLs, read off the route table.
  const lazyUrls = opts.preload ? lazyModuleUrls(ROOT) : []

  const cliScenario = { loggedOut: opts.loggedOut, booting: opts.booting, variant: opts.variant || 'artboard', spaces: opts.spaces }
  // --expect-path: a path or a shortcut, the address every target must end at.
  const expectPath = opts.expectPath ? resolvePath(opts.expectPath, targetFixture, opts.spaces ? baseSpaces : null, baseSocial) : null
  const jobs = opts.all
    ? allJobs(baseFixture, baseSpaces, baseSocial, now)
    : opts.targets.map((raw) => ({ path: resolvePath(raw, targetFixture, opts.spaces ? baseSpaces : null, baseSocial), screen: opts.expect, expectPath, scenario: cliScenario }))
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

  let server = null
  let origin = process.env.PREVIEW_URL
  if (origin) {
    origin = origin.replace(/\/+$/, '')
    if (!(await waitForServer(origin, 10_000))) throw new Error(`PREVIEW_URL ${origin} is not answering`)
    // It has to have been started for this run: the fake BFF on this origin,
    // and the fake AppView exactly when --social is on.
    const env = await serverEnv(origin)
    const wrong = serverEnvProblems(env, { origin, bffPath: BFF_PATH, appviewPath: APPVIEW_PATH, social: opts.social })
    if (wrong.length) throw new Error(`PREVIEW_URL ${origin} was started for another run: ${wrong.join('; ')}`)
    if (!env) console.log(`  note: PREVIEW_URL ${origin}: couldn't read the server's VITE_* settings (not a Vite dev server?), so they weren't checked`)
  } else {
    server = await startDevServer(await freePort(), { keep: opts.keep, social: opts.social })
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
    }${scenario.spaces ? ' spaces' : ''}]`

    const fixture = buildFixture(PREVIEW_DID, now, { theme, variant: scenario.variant })
    // --share: one tracker posts as you log, and posting isn't paused (before
    // the repo, the snapshot and the social fixture read the records). A
    // fixture with no trackers (--all's first-run row) is left as it is; the
    // name was checked against the targets' fixture before the run.
    if (opts.share && fixture.snapshot.trackers.length) applyShare(fixture, opts.share)
    // The permissioned side, only when asked for (--spaces and its words).
    // Off, the app sees a backend with spaces off, which is every deployment
    // today. Either way spaces.mjs checks every proxy call against the real
    // BFF's allow-list; a call it would refuse, or one the alpha doesn't
    // have, is a problem of the run.
    const spaceFixture = scenario.spaces ? buildSpaceFixture(PREVIEW_DID, now, { variant: scenario.spaces }) : null
    const world = makeSpacesWorld(spaceFixture, {
      self: { did: fixture.did, handle: fixture.handle, displayName: fixture.displayName },
      groups: opts.groups,
      onProblem: (m) => once(m),
    })
    // getProfiles answers for the people in the groups (and the account,
    // which is in them too), so a member list reads as people, not DIDs.
    const spaceProfiles = spaceFixture ? world.profiles : null
    // This device: the group host lookup and the spaces cache, as a device
    // that last saw everything answer has it (the app's own store, run once
    // per --spaces value; --cold, none).
    const seedSelf = { did: fixture.did, handle: fixture.handle, displayName: fixture.displayName }
    const seedCache = spaceFixture && !opts.cold ? await returningDeviceCache(spaceFixture, seedSelf) : null
    const spaceDevice = spacesDeviceStorage(spaceFixture, { cold: opts.cold, cache: seedCache })
    // --spaces returning (and the words that need it): the store snapshot
    // holds your records in your spaces, as a load that last read them all
    // wrote it; --spaces clock: the clock running here on a space tracker.
    // --cold: a new device, none of it.
    const seedRecords = spaceFixture && !opts.cold ? await returningDeviceRecords(spaceFixture, seedSelf) : null
    // --spaces queued: the ops this device's outbox still holds
    // (state/outbox.js's IndexedDB, seeded before the app opens it).
    const outboxOps = spaceFixture && !opts.cold && !scenario.loggedOut ? spaceFixture.device.outbox : []
    const repo = makeRepo(fixture)
    // --bsky-profile: the account's own Bluesky profile record (first run's Use Bluesky).
    if (opts.bskyProfile) repo.put('app.bsky.actor.profile', 'self', bskyProfileRecord(fixture))
    // --social: the people, their repos and the AppView over them, built from
    // this context's own fixture; --referral alone answers who they are.
    // Signed out, the people's profiles, DIDs and repos answer too (a visitor
    // reads a public page off the owner's PDS, as in production), and the
    // AppView stays dark unless --social lights it.
    const bskyBio = opts.bskyProfile ? BSKY_BIO : ''
    const social = opts.social || scenario.loggedOut ? buildSocialFixture(fixture, now, { stripe: opts.stripe, bskyBio, referrals: opts.referrals }) : null
    // --social adds Alex's own few (the like on Mira's Run, two Bluesky follows).
    if (social && opts.social) for (const o of social.own) repo.put(o.collection, o.rkey, o.value)
    const appview = opts.social
      ? buildAppView(social, {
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
        ? makeSocialNet({ directory: social ? social.directory : buildDirectory(fixture, { bskyBio }), repos: social?.repos || null, liveRepo: repo, did: fixture.did, counts: appview?.followCounts, pds })
        : null
    // What holds a read on purpose until the shot (--appview hold, --pds
    // hold): a region still busy then is the state being shot.
    // --spaces unconfirmed holds every read of a group someone else runs.
    const holdOthers = !!spaceFixture?.holdOthersReads
    const holding = opts.appview === 'hold' || pds?.mode === 'hold' || opts.groups === 'hold' || holdOthers
    const bffState = { blobs: 0 }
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

    const context = await browser.newContext({
      viewport: size.viewport,
      deviceScaleFactor: size.deviceScaleFactor,
      isMobile: size.isMobile,
      hasTouch: size.hasTouch,
      colorScheme: os,
      locale: 'en-GB',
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
      ({ did, token, snapshot, storage, spaceSet, spaceRemove, outboxOps, themeKey, theme, signedIn, seen, seenNotifications, unread, shortcutsKey, shortcutsOff, always }) => {
        // --spaces queued: the ops this device's outbox still holds, put
        // into state/outbox.js's IndexedDB (its name, version, store and
        // key path) before the app opens it. The write's transaction is made
        // in this open's success, which IndexedDB answers before the app's
        // own open of the same database, so the app's first read waits on it.
        if (signedIn && outboxOps && outboxOps.length) {
          try {
            const req = indexedDB.open('tracker-outbox-v2', 1)
            req.onupgradeneeded = () => {
              if (!req.result.objectStoreNames.contains('ops')) req.result.createObjectStore('ops', { keyPath: 'key' })
            }
            req.onsuccess = () => {
              const db = req.result
              try {
                const tx = db.transaction('ops', 'readwrite')
                for (const op of outboxOps) tx.objectStore('ops').put(op)
                tx.oncomplete = tx.onabort = tx.onerror = () => db.close()
              } catch {
                db.close()
              }
            }
          } catch {}
        }
        try {
          const q = new URLSearchParams(location.search)
          // Device keys any browser could hold (--referral's pending invite).
          for (const [k, v] of Object.entries(always || {})) localStorage.setItem(k, v)
          if (signedIn) {
            localStorage.setItem('tracker-had-session', '1')
            localStorage.setItem('tracker-backend-did', did)
            localStorage.setItem('tracker-backend-session-' + did, token)
            // --cold: no snapshot, and none left by an earlier target's load.
            if (snapshot == null) localStorage.removeItem('tracker-cache-v2-' + did)
            else localStorage.setItem('tracker-cache-v2-' + did, snapshot)
            // --social: the Notifications page opens with last night's and
            // today's still new; everywhere else everything is read.
            const notif = seenNotifications != null && (unread || location.pathname.startsWith('/notifications')) ? seenNotifications : seen
            localStorage.setItem('tracker-notif-seen-' + did, String(notif))
            for (const [k, v] of Object.entries(storage)) localStorage.setItem(k, v)
            // --spaces: the group host lookup, the spaces cache (or, --cold, none).
            for (const [k, v] of Object.entries(spaceSet || {})) localStorage.setItem(k, v)
            for (const k of spaceRemove || []) localStorage.removeItem(k)
          } else if (!(q.has('session') && q.has('signin'))) {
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
          }
          localStorage.setItem(themeKey, theme)
          if (shortcutsOff) localStorage.setItem(shortcutsKey, '0')
        } catch {}
      },
      {
        did: fixture.did,
        token: SESSION_TOKEN,
        snapshot: opts.cold ? null : JSON.stringify(spacesSnapshot(social ? social.snapshot : fixture.snapshot, spaceFixture, seedRecords)),
        storage: fixture.storage,
        spaceSet: spaceDevice.set,
        spaceRemove: spaceDevice.remove,
        outboxOps,
        themeKey: THEME_KEY,
        theme,
        signedIn: !scenario.loggedOut,
        // --social: read up to last night, so the evening's and today's are new.
        seen: (clock || now).getTime(),
        seenNotifications: social ? social.notifSeen : null,
        unread: !!opts.unread,
        shortcutsKey: CHECKIN_DEVICE_KEYS.shortcuts,
        shortcutsOff: !opts.shortcuts,
        always: referrer ? { 'tracker-pending-ref': referrer } : {},
      },
    )

    // The fake BFF, with a count of requests in flight so a shot waits for
    // the store's load to finish. --booting holds /oauth/session open until
    // the shot is taken, --report hold a report's POST and --groups hold
    // every /groups/host call and every read of a hosted group.
    const activity = { inflight: 0, last: 0 }
    // Reads of the account's public repo through the proxy, and the times
    // its head was asked for (a --resync step's note).
    const repoReads = { reads: 0, heads: 0 }
    let hold = null
    // --first-load fail: the collections whose first read has failed, per target.
    const firstLoadSeen = new Set()
    await context.route(`**${BFF_PATH}/**`, async (route) => {
      const req = route.request()
      const url = new URL(req.url())
      const xrpc = req.headers()['x-xrpc-method']
      if ((xrpc === 'com.atproto.repo.listRecords' || xrpc === 'com.atproto.repo.getRecord') && url.searchParams.get('repo') === fixture.did) repoReads.reads++
      // --first-load: the account's own reads fail (each collection's first)
      // or are held until the shot (all of them).
      const firstLoad = firstLoadAction(url.pathname.slice(BFF_PATH.length), { xrpc, params: url.searchParams, did: fixture.did, mode: opts.firstLoad, seen: firstLoadSeen })
      const held =
        (scenario.booting && url.pathname === `${BFF_PATH}/oauth/session`) ||
        (opts.report === 'hold' && url.pathname === `${BFF_PATH}/moderation/report`) ||
        (opts.stripe === 'hold' && url.pathname === `${BFF_PATH}/api/stripe/status`) ||
        // --groups hold: the group host's every answer, the roster a hosted
        // group's read asks for first among them.
        (opts.groups === 'hold' && (url.pathname === `${BFF_PATH}/groups/host` || (url.pathname === `${BFF_PATH}/spaces/read` && readsHostedGroup(req.postData())))) ||
        // --spaces unconfirmed: every read of a group someone else runs
        // (spaceStore#confirmSpace's, a board's), so a launch shows only
        // what this device last knew of them.
        (holdOthers && url.pathname === `${BFF_PATH}/spaces/read` && readsOthersGroup(req.postData(), fixture.did)) ||
        firstLoad === 'hold'
          ? hold
          : null
      if (!held) activity.inflight++
      activity.last = Date.now()
      try {
        if (held) await held.promise
        if (firstLoad === 'fail' && opts.verbose) console.log(`    ${label} ${currentPath} --first-load fail: ${url.searchParams.get('collection')} answered 503`)
        const bffRoute = url.pathname.slice(BFF_PATH.length)
        // --groups slow: the group host's answers (and a hosted group's
        // read, which asks it first) come late; counted as in flight, so the
        // load still waits for them (a step's busy state is a --motion frame).
        const late = held ? 0 : groupsDelayMs(opts.groups, bffRoute, req.postData())
        if (late) await sleep(late)
        const bearer = bearerOf(req.headers())
        // The sign-in round trip: the fake /oauth/login sends the browser
        // straight back to the page it was asked to, with the session (the
        // account's host and its callback left out; flags.mjs#loginAnswer).
        const login = bffRoute === '/oauth/login' ? loginAnswer(url.searchParams, { origin, token: SESSION_TOKEN, did: fixture.did }) : null
        if (login?.problem) once(login.problem)
        if (login?.redirect != null) {
          trip.login = { handle: login.handle, redirect: login.redirect }
          if (opts.verbose) console.log(`    ${label} ${currentPath} signed in as ${login.handle}: back to ${login.redirect}`)
        }
        // Signed out, a route that needs a session gets the real backend's
        // 401, and the call is a failure: a public page reads the owner's
        // PDS and the AppView directly, never through the BFF.
        const refused = !login && scenario.loggedOut && bearer !== SESSION_TOKEN ? signedOutRefusal(bffRoute, { http: req.method(), xrpc }) : null
        if (refused) once(`signed out, the page called the BFF's ${refused.what}, which needs a session (answered 401, as the real backend does)`)
        const res = await (login
          ? login.response
          : refused
            ? refused.response
            : firstLoad === 'fail'
              ? firstLoadFailure()
              : handleBff(repo, fixture, url.pathname, url.searchParams, { http: req.method(), header: xrpc, bearer }, req.postData(), world, scenario.loggedOut, { stripe: opts.stripe, failWrites: opts.failWrites, report: opts.report, state: bffState }))
        // Every write the app makes lands in the fake PDS (and is echoed with --verbose).
        const wrote = opts.verbose && describeWrite(url.pathname.slice(BFF_PATH.length), { http: req.method(), xrpc, postData: req.postData() })
        const refusedBy = refused ? 'signed out' : url.pathname.endsWith('/moderation/report') ? '--report' : opts.failWrites ? '--fail-writes' : 'the fake BFF'
        if (wrote) console.log(`    ${label} ${currentPath} ${res.status >= 400 ? `was refused (${res.status}, ${refusedBy})` : 'wrote'} ${wrote}`)
        // --verbose: every space read and group host call, and what it got.
        if (opts.verbose && !wrote && (bffRoute === '/spaces/read' || bffRoute === '/groups/host' || /^com\.atproto\.(space|memberspace|simplespace)\./.test(xrpc || ''))) {
          console.log(`    ${label} ${currentPath} [spaces] ${spaceCallWords(bffRoute, xrpc, url.searchParams, req.postData())} -> ${res.status} ${spaceAnswerWords(res)}`)
        }
        await route.fulfill(res)
      } catch {
        // The page moved on (or the context closed) while a request was held.
      } finally {
        if (!held) activity.inflight--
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
          const res = appview.handle({ method: req.method(), url: new URL(req.url()), headers: req.headers() })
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
        if (net?.held(u, req.resourceType())) {
          const until = hold
          if (opts.verbose) console.log(`    ${label} ${currentPath} --pds hold: ${u.pathname.slice('/xrpc/'.length)} ${u.searchParams.get('repo') || ''} held until the shot`)
          await until?.promise
        }
        // The account's own head first: its PDS is the people's fake one.
        const head = ownHeadAnswer(u, { pds: SOCIAL_PDS, did: fixture.did, head: repo.head })
        if (head) repoReads.heads++
        const theirs = head || (net && net.handle(u, req.resourceType()))
        if (opts.verbose && pds?.mode === 'error' && theirs?.status === 502) console.log(`    ${label} ${currentPath} --pds error: ${u.pathname.slice('/xrpc/'.length)} ${u.searchParams.get('repo') || ''} answered 502`)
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
        if (scenario.booting || holding || opts.report === 'hold' || opts.stripe === 'hold' || opts.firstLoad === 'hold') hold = deferred()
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
          const loaded = documents
          // A public page signed out reads other hosts: give what is busy
          // longer to settle (not what --appview or --pds hold holds on
          // purpose).
          const busyMs = scenario.loggedOut && isPublicPath(job.path) && !holding ? 6000 : 3000
          try {
            await waitForApp(page, phase, activity, { quiet: !scenario.booting, busyMs })
          } catch (e) {
            // Timed out, but the dev server reloaded the page meanwhile: the
            // new page gets its own wait (below). Otherwise it is a failure.
            if (documents === loaded) throw e
          }
          // The dev server reloaded the page while it loaded (a file changed
          // under a shared tree: Vite's full reload): the app is waited for
          // again on the new page, and the run says so. The page it lands
          // on is checked as any other.
          for (let seen = loaded, n = 0; documents !== seen && n < 3; n++) {
            seen = documents
            // The old document's script requests never settle: forget them.
            scripts.pending.clear()
            notes.push(tag('the dev server reloaded the page while it loaded (a source file changed); waited for the app again'))
            await waitForApp(page, phase, activity, { quiet: !scenario.booting, busyMs })
          }
          // A route that hands on to a lazy screen (a redirect, /log) can
          // still be loading its chunk here on a busy machine: let it settle
          // as a step's screen does, before anything reads the page.
          if (!scenario.booting && (await page.evaluate(() => document.querySelector('main#main')?.getAttribute('data-screen')).catch(() => null)) === 'loading') {
            const settled = await settleScreen(page, scripts)
            if (!settled.settled) notes.push(tag(`the screen was still moving at ${settled.at} (${settled.screen}) 15 s after the app was ready`))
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
          // Where the steps start: a sign-in round trip must come back here.
          const startedAt = opts.steps.length ? await page.evaluate(() => location.pathname + location.search) : null
          if (opts.motion && opts.motionRate !== 1) await slowMotion(page, opts.motionRate)
          for (const [n, step] of opts.steps.entries()) {
            const before = documents
            try {
              // --motion: the frames are shot while the step runs.
              const frames =
                opts.motion && ['click', 'press', 'goto'].includes(step.kind)
                  ? shootFrames(page, opts.motion, (ms) => join(outDir, `${job.name}-step${n + 1}-${ms}ms-${sizeName}-${themeLabel}.png`))
                  : null
              if (step.kind === 'resync') {
                // --resync: what the app does back online (trackerStore's
                // 'online' listener): flush, then load. Its reads of the
                // public repo are counted while it settles.
                const reads0 = repoReads.reads
                const heads0 = repoReads.heads
                const rev0 = repo.rev()
                await page.evaluate(() => window.dispatchEvent(new Event('online')))
                await page.waitForTimeout(250)
                await waitQuiet(activity)
                const reads = repoReads.reads - reads0
                const moved = repo.rev() !== rev0
                notes.push(tag(`--resync: the head asked ${repoReads.heads - heads0} time(s); ${reads} read(s) of your public repo${reads ? '' : ' (its head hadn’t moved since the last whole read)'}${moved ? '; the flush wrote, so the head moved' : ''}`))
              } else await runStep(page, step, opts.verbose ? (m) => console.log(`    ${tag(m)}`) : null)
              for (const f of (await frames) || []) notes.push(tag(`--motion: ${f}`))
              // The step left the document: back from signing in, the gate
              // settles on the account's phase (ready); anything else on the
              // scenario's own. Either way it is a new page: wait for the app.
              if (documents !== before) {
                if (trip.login) jobPhase = phaseFor({ ...scenario, loggedOut: false })
                await waitForApp(page, jobPhase, activity)
              }
              // Where the step led draws before the next step reads the page:
              // a lazy screen's chunk in, the screen key steady
              // (flags.mjs#settleScreen). An --absent or a --type moves nothing.
              if (step.kind !== 'absent' && step.kind !== 'type') {
                const settled = await settleScreen(page, scripts)
                if (!settled.settled) notes.push(tag(`after step ${step.kind} "${step.arg}" the screen was still moving at ${settled.at} (${settled.screen}) after 15 s`))
              }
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
          for (const p of contractProblems(f, { phase: jobPhase, screen, theme: os, want, roundTrip, signedOut, steps: opts.steps.length })) {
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
          // The whole page (--full, the wide size) at the viewport's own
          // width, the page settled again at its new height (fullShot).
          await fullShot(page, file, {
            full: opts.full || !!size.fullPage,
            viewport: size.viewport,
            settle: async () => {
              await waitQuiet(activity)
              await page.waitForFunction(() => !document.querySelector('main [aria-busy="true"]'), null, { timeout: busyMs }).catch(() => {})
            },
          })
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
          // Shoot whatever is there, so the failure can be looked at: when
          // the page can't be measured (fullShot's page.evaluate, say mid
          // navigation), the viewport as it is.
          await fullShot(page, file, { full: opts.full || !!size.fullPage, viewport: size.viewport }).catch(() => page.screenshot({ path: file }).catch(() => {}))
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

// FULL_SHOT: the whole page in one shot (--full, and the wide size) without
// Playwright's fullPage, whose capture resizes the page for a moment: that
// fires 'resize' and a (max-width: 999px) change even at 1440 wide, so a
// screen that follows the breakpoint (hooks/useIsMobile) remounts during the
// shot and its reads start over (a group's page drew "A member" for Rowan
// and Imani, or its boards as skeletons). Instead the viewport is made as
// tall as the page at its own width, so no width query moves; the page
// settles (`settle`: the fake BFF quiet, nothing busy) and is measured
// again, since a taller viewport can bring more in (one more pass at most);
// the viewport is shot, and goes back to its size. A page no taller than
// the viewport, or `full` off, is a plain viewport shot. The height stops
// at what one capture can hold (16384 device pixels).
async function fullShot(page, file, { full = false, viewport = null, settle = null } = {}) {
  if (!full || !viewport) return page.screenshot({ path: file })
  const measure = () =>
    page.evaluate(() => ({
      height: Math.ceil(Math.max(document.documentElement.scrollHeight, document.body ? document.body.scrollHeight : 0)),
      dpr: window.devicePixelRatio || 1,
    }))
  let { height, dpr } = await measure()
  const most = Math.max(viewport.height, Math.floor(16384 / dpr))
  if (height <= viewport.height) return page.screenshot({ path: file })
  try {
    for (let pass = 0; pass < 2; pass++) {
      await page.setViewportSize({ width: viewport.width, height: Math.min(height, most) })
      if (settle) await settle()
      const next = (await measure()).height
      if (next <= height || height >= most) break
      height = next
    }
    return await page.screenshot({ path: file })
  } finally {
    await page.setViewportSize(viewport).catch(() => {})
  }
}
// FULL_SHOT_END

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
  // 60 s, not less: the first page of a context on a loaded machine (other
  // runs, a dev server transforming every module afresh) can take half a
  // minute to boot. A gate that never settles still fails, a little later.
  try {
    await page.waitForFunction(isPhase, phase, { timeout: 60_000 })
  } catch {
    const f = await pageFacts(page).catch(() => ({}))
    if (phase !== 'signed-out' && f.signin) throw new Error('the sign-in page rendered: the fake /oauth/session was not accepted')
    throw new Error(`html[data-app] stayed "${f.app}" (wanted "${phaseWords(phase)}"), main[data-screen="${f.screen}"]`)
  }
  const settledFor = (p) => (p === 'booting' ? '[data-screen="booting"]' : ':not([data-screen="loading"]):not([data-screen="booting"])')
  const settledNow = async () => settledFor(Array.isArray(phase) ? await page.evaluate(() => document.documentElement.getAttribute('data-app')) : phase)
  try {
    await page.waitForSelector(`main#main[data-screen]${await settledNow()}`, { state: 'attached', timeout: 45_000 })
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
      // The screen the page is drawn on. On a phone (isMobile) a page laid
      // out wider than it widens the layout viewport itself, so innerWidth
      // grows with the overflow and scrollWidth alone never shows it.
      screenWidth: window.screen?.width || null,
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
  if (phase !== 'signed-out' && f.signin) out.push('the sign-in page is showing while signed in')
  if (phase !== 'signed-out' && f.publicShells) out.push('the public layout ([data-shell="public"]) is showing while signed in')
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
  const sideways = overflowProblem(f)
  if (sideways) out.push(sideways)
  const address = addressProblem(f.path, { want, roundTrip })
  if (address) out.push(address)
  // The type is self-hosted (src/ui/fonts.css); a page in the fallback sans
  // means the @fontsource imports broke.
  if (!WEB_FONTS.some((family) => f.fonts.includes(family))) out.push(`neither web font loaded (${WEB_FONTS.join(', ')}); the page is in the fallback sans`)
  return out
}

// Scripted steps (--click / --type / --press / --goto / --absent), applied to
// every target in order. A click finds a control by its accessible name first (exact, then
// substring, across the roles a control can have), then any visible text;
// `sel:` prefixes a CSS selector; `nth:<n>:<text>` picks the n-th match.
async function runStep(page, step, log = null) {
  // --goto: the app moves on to another path, no reload (flags.mjs#gotoPath);
  // --verbose says how and where it landed.
  if (step.kind === 'goto') {
    const g = await gotoPath(page, step.path || step.arg)
    log?.(`--goto ${step.arg}: ${g.how === 'router' ? 'through the router' : 'pushState and popstate (app/nav.js could not be had)'}, ${g.from.at} (${g.from.screen}) -> ${g.to.at} (${g.to.screen})${g.same ? ', the same <main> in place' : ''}`)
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
  } else if (step.kind === 'press') await page.keyboard.press(step.arg)
  else if (step.kind === 'type') await page.keyboard.type(step.arg, { delay: 10 })
  else {
    const m = /^nth:(\d+):(.*)$/.exec(step.arg)
    const nth = m ? Number(m[1]) : 0
    const text = m ? m[2] : step.arg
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
    await loc.click({ timeout: 4000, force: marked })
  }
  await page.waitForTimeout(350)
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
