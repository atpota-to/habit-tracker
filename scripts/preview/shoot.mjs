#!/usr/bin/env node
// Headless preview harness for the Concept D UI: screenshot any route of the
// app with the fixture account's data and no AT Protocol sign-in.
//
//   node scripts/preview/shoot.mjs / /trackers detail:Run
//   node scripts/preview/shoot.mjs --size both --theme both /friends
//   node scripts/preview/shoot.mjs --all --out /tmp/shots
//   node scripts/preview/shoot.mjs / --logged-out --theme both
//
// What it does (README.md has the detail):
//   1. starts `npm run dev` (plain vite) on a free port, or reuses
//      $PREVIEW_URL, with VITE_BACKEND_URL on a same-origin fake BFF path
//      (<origin>/__bff), so there is no CORS to satisfy;
//   2. answers that path from ./fixture.mjs: /oauth/session signs the fixture
//      account in, /oauth/proxy is an in-memory PDS (reads, and writes that
//      land and read back), /spaces/read and com.atproto.space.* serve the
//      permissioned side under --spaces; every other host gets a harmless
//      empty answer, unless --social lights the AppView up (appview.mjs, a
//      fake PostgREST on <origin>/__appview over socialFixture.mjs, and
//      socialNet.mjs for the people's profiles, DIDs and PDS repos);
//   3. seeds localStorage before any page script runs: the session, the
//      store snapshot, the theme choice ('ui-theme', src/app/theme.js) and
//      this device's check-in times (fixture.storage);
//   4. pins the browser clock to the fixture's moment (the artboards'
//      Sunday 18 October 2026, 20:20 unless --now or --clock say otherwise),
//      so a run is deterministic;
//   5. waits for <html data-app="ready"> (or the phase the scenario expects:
//      signed-out, onboarding, booting) and the screen's
//      <main id="main" data-screen>, lets the fake PDS go quiet, then writes
//      <out>/<name>-<size>-<theme>.png.
//
// Exits 1 on any console.error (React's StrictMode warnings print there),
// page error, Vite error overlay, empty #root, failed step, or a broken DOM
// contract: the data-app phase, exactly one main#main[data-screen] with
// tabindex -1, exactly one h1, the data-theme asked for, the screen key
// expected (--expect, and every --all route), no horizontal scroll.

import { spawn, execSync } from 'node:child_process'
import { createRequire } from 'node:module'
import { createServer } from 'node:net'
import { mkdirSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

import {
  ARTBOARD_NOW,
  BLOCKED,
  CHECKIN_DEVICE_KEYS,
  FRIENDS,
  NS,
  PREVIEW_DID,
  SPACE_MEMBERS,
  buildFixture,
  buildSpaceFixture,
} from './fixture.mjs'
// Framework-free and importable from Node (check-tokens.mjs does the same):
// the harness seeds exactly the key the app reads.
import { THEME_KEY } from '../../src/app/theme.js'
// --social and the other run-wide flags (README.md): the fake AppView, the
// social fixture, the other hosts, and the BFF answers and steps they add.
import { APPVIEW_ANON_KEY, APPVIEW_MODES, APPVIEW_PATH, buildAppView } from './appview.mjs'
import { buildDirectory, buildSocialFixture, referrerRef, socialNames, socialPath } from './socialFixture.mjs'
import { makeSocialNet } from './socialNet.mjs'
import { BSKY_BIO, REPORT_MODES, STRIPE_MODES, applyShare, bffExtra, bskyProfileRecord, chooseOption, describeWrite, firstLoadAction, firstLoadFailure, flagSuffix, gotoPath, lazyModuleUrls, parseFailWrites, parseFirstLoad, parseReferrals, parseShare, preloadModules, serverEnv, serverEnvProblems } from './flags.mjs'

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
  challenge:<Name>  person:<Name>[/<tab>]  folder:<Name>  space:<Tracker> (with --spaces)
  board:<Title> (a dashboard, --variant dashboards)
  With --social: activity:<Person>[/<Tracker>]  detail:<Person>/<Tracker>  challenge:<their challenge>
  (detail:, settings: and the rest look names up in the --variant fixture)

Flags
  --all                every route in the route table (shell, flows, record permalinks,
                       redirects, not-found, landing, sign-in, create account, first run, booting),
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
                       device); comma-separate to combine. first-run expects data-app="onboarding"
  --now <iso>          the fixture's moment AND the browser clock (default: the artboards'
                       ${ARTBOARD_NOW}; \`now\` is the real time; a bare date means local noon)
  --clock <iso|live>   the browser clock only (default: pinned to --now). \`live\` lets it run
  --tz <IANA>          the time zone for the fixture and the browser (default this machine's)
  --expect <key>       fail unless every target lands on main[data-screen="<key>"]
  --click <text>       after load, click the button/link/tab/radio/checkbox/switch/option/
                       menuitem with that accessible name (else the first visible text
                       match); repeatable, in order. sel:<css> clicks a selector,
                       nth:<n>:<text> the n-th match (0-based), choose:<label>=<option>
                       picks an option in the native <select> with that label
  --type <text>        type into the focused element
  --press <key>        press a key (Enter, Escape, Space, n, /)
  --goto <path>        a step: move the loaded app to <path> (or a shortcut, checkin:evening)
                       without a reload, through the app's router (app/nav.js#go, else pushState
                       and popstate); in order with --click/--type/--press
  --tag <suffix>       appended to the name: <name>-<tag>-<size>-<theme>.png
  --wait <ms>          extra settle time before the shot
  --full               full-page screenshot
  --safe-area [t,b]    stand in for a notch phone: sets --safe-top/--safe-bottom (default 59,34)
                       and tints the two bands iOS would cover
  --logged-out         nobody signed in: / shows the landing, any other path the sign-in
                       (create-account its own)
  --booting            hold /oauth/session open and shoot the boot screen in the shell
  --spaces             serve atproto Spaces (the space: grant, two spaces, /spaces/read)
  --social             light the AppView up: a fake PostgREST with the social fixture (friends'
                       check-ins, likes, replies, follows, notifications, levels, standings,
                       discovery, supporters, referrals) and their profiles, DIDs and PDS repos
  --appview <mode>     the AppView misbehaving (implies --social): hold (no answer before the
                       shot: loading states) | error (every read 500) | empty (every read [])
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
  --stripe <mode>      the fake BFF's /api/stripe/status: off | configured | supporter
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
  --jobs <n>           browser contexts in parallel (default 4)
  --out <dir>          default scripts/preview/out
  --keep               keep the dev server running on exit (prints the URL)
  --verbose            echo every console message, page error and failed request, every write,
                       and where each --goto landed

Env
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
    spaces: false,
    social: false,
    appview: null,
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
    all: false,
    jobs: 4,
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
    else if (a === '--wait') o.wait = Number(val()) || 0
    else if (a === '--full') o.full = true
    else if (a === '--out') o.outDir = resolve(val())
    else if (a === '--click') o.steps.push({ kind: 'click', arg: val() })
    else if (a === '--type') o.steps.push({ kind: 'type', arg: val() })
    else if (a === '--press') o.steps.push({ kind: 'press', arg: val() })
    else if (a === '--goto') o.steps.push({ kind: 'goto', arg: val() })
    else if (a === '--tag') o.tag = val().replace(/[^A-Za-z0-9_-]+/g, '-')
    else if (a === '--safe-area') {
      // A notch phone's insets: iPhone 15 Pro is 59pt above, 34pt below.
      const m = /^(\d+),(\d+)$/.exec(String(argv[i + 1] || ''))
      if (m) {
        i++
        o.safeArea = { top: Number(m[1]), bottom: Number(m[2]) }
      } else o.safeArea = { top: 59, bottom: 34 }
    } else if (a === '--spaces') o.spaces = true
    else if (a === '--social') o.social = true
    else if (a === '--appview') {
      o.appview = val()
      if (!APPVIEW_MODES.includes(o.appview)) throw new Error(`--appview must be ${APPVIEW_MODES.join(' | ')}`)
      o.social = true // the AppView only answers with the fake one lit
    } else if (a === '--fail-writes') o.failWrites = parseFailWrites(val())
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
    else if (a === '--jobs') o.jobs = Math.max(1, Math.min(8, Number(val()) || 1))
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
  // --first-load implies --cold (no snapshot to paint) unless --no-cold;
  // --offline implies --preload (the screens' chunks fetched while online)
  // unless --no-preload.
  if (o.cold == null) o.cold = !!o.firstLoad
  if (o.preload == null) o.preload = o.offline
  if (o.all && o.firstLoad) throw new Error('--all checks every route lands on its screen; --first-load keeps them from loading (shoot the routes you want instead)')
  if (o.all) {
    const clash = [
      o.targets.length && 'targets',
      o.steps.length && '--click/--type/--press/--goto',
      o.variant && '--variant',
      o.loggedOut && '--logged-out',
      o.booting && '--booting',
      o.spaces && '--spaces',
      o.expect && '--expect',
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
// plus the space list and each space's members. Exactly the three things
// com.atproto.space.* / com.atproto.simplespace.* are asked for. Null unless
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
  const spaces = new Map(sf.spaces.map((x) => [x.uri, { ...x }]))
  const members = new Map(Object.entries(sf.members).map(([u, l]) => [u, l.map((m) => ({ ...m }))]))
  const col = (s, d, c) => {
    const k = K(s, d, c)
    if (!data.has(k)) data.set(k, new Map())
    return data.get(k)
  }
  let seq = 0
  return {
    spaceList: () => [...spaces.values()],
    addSpace(uri, type, skey) {
      spaces.set(uri, { uri, type, skey })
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
    list: (s, d, c) => [...col(s, d, c).values()],
    get: (s, d, c, rkey) => col(s, d, c).get(rkey) || null,
    put(s, d, c, rkey, value) {
      const row = { rkey, cid: `bafyreipreviewspace${(++seq).toString(36)}`, collection: c, value }
      col(s, d, c).set(rkey, row)
      return row
    },
    del: (s, d, c, rkey) => col(s, d, c).delete(rkey),
    // Every member repo's records in one space — what the backend's credential
    // dance returns from POST /spaces/read (there is no firehose for this).
    across(s, collections) {
      const want = collections && collections.length ? new Set(collections) : null
      const out = []
      const dids = new Set()
      for (const [k, m] of data) {
        const [sp, repoDid, c] = k.split('\u0000')
        if (sp !== s) continue
        dids.add(repoDid)
        if (want && !want.has(c)) continue
        for (const r of m.values()) {
          out.push({ uri: `${sp}/${repoDid}/${c}/${r.rkey}`, cid: r.cid, rkey: r.rkey, did: repoDid, space: sp, collection: c, value: r.value })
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
  if (spaces && (method.startsWith('com.atproto.space.') || method.startsWith('com.atproto.simplespace.'))) {
    switch (method) {
      case 'com.atproto.space.listSpaces':
        return ok({ spaces: spaces.spaceList() })
      case 'com.atproto.space.listRecords': {
        const rows = spaces.list(params.space, params.repo, params.collection)
        return ok({
          records: rows.map((r) => ({
            uri: `${params.space}/${params.repo}/${params.collection}/${r.rkey}`,
            cid: r.cid,
            rkey: r.rkey,
            collection: r.collection || params.collection,
            value: r.value,
          })),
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
      case 'com.atproto.simplespace.createSpace': {
        const skey = body.skey || `preview${Math.random().toString(36).slice(2, 10)}`
        const uri = `at://${fixture.did}/space/${body.type}/${skey}`
        spaces.addSpace(uri, body.type, skey)
        return ok({ uri })
      }
      case 'com.atproto.simplespace.getSpace':
        return ok({
          uri: params.space,
          readPolicy: { $type: 'com.atproto.simplespace.defs#memberListPolicy' },
          writePolicy: { $type: 'com.atproto.simplespace.defs#memberListPolicy' },
          appAccess: { $type: 'com.atproto.simplespace.defs#open' },
        })
      case 'com.atproto.simplespace.updateSpace':
        return ok({})
      case 'com.atproto.simplespace.deleteSpace':
        spaces.delSpace(body.space)
        return ok({})
      case 'com.atproto.simplespace.putMember':
        spaces.putMember(body.space, body.did, body.read !== false, body.write !== false)
        return ok({})
      case 'com.atproto.simplespace.removeMember':
        spaces.removeMember(body.space, body.did)
        return ok({})
      case 'com.atproto.simplespace.listMembers':
        return ok({ members: spaces.members(params.space) })
      default:
        return ok({})
    }
  }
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

function handleBff(repo, fixture, pathname, searchParams, method, postData, spaces, loggedOut = false, extra = null) {
  const route = pathname.slice(BFF_PATH.length) || '/'
  // Stripe (--stripe, and the checkout hand-off), blob uploads: flags.mjs.
  const own = extra && bffExtra(route, { http: method.http, xrpc: method.header, postData, stripe: extra.stripe, failWrites: extra.failWrites, report: extra.report, state: extra.state })
  if (own) return own
  if (route === '/oauth/session') {
    // --logged-out: what the real BFF says to a browser with no session, so
    // the gate goes to signed-out: / renders the landing, any other path the sign-in.
    if (loggedOut) return json({ authenticated: false })
    return json({
      authenticated: true,
      user: { did: fixture.did, handle: fixture.handle, displayName: fixture.displayName, avatar: null },
      // Gate 1 of two (docs/SPACES.md "Turning it on"): the backend has to have
      // asked for the `space:` OAuth grants. spaceService.probeSupport reads
      // exactly this before it will even try listSpaces.
      capabilities: { spaces: !!spaces },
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
    const out = spaces.across(b.space, b.collections || [])
    return ok({ records: out.records, members: out.members, partial: false, failures: [] })
  }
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
    return handleXrpc(repo, fixture, xrpc, params, body, spaces)
  }
  if (route.startsWith('/stripe/')) return json({ success: true, data: { configured: false } })
  if (route.startsWith('/moderation/')) return json({ success: true, report: { id: 'preview-report' } })
  return ok({})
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

function spaceTrackers(spaceFixture) {
  const out = []
  for (const [space, byRepo] of Object.entries(spaceFixture?.repos || {})) {
    const mine = byRepo[spaceFixture.did] || {}
    for (const [collection, rows] of Object.entries(mine)) {
      if (collection === `${NS}.entry` || collection === `${NS}.folder` || collection.endsWith('challengeParticipant')) continue
      for (const r of rows) {
        if (r.value?.name) out.push({ uri: `${space}/${spaceFixture.did}/${collection}/${r.rkey}`, value: r.value })
      }
    }
  }
  return out
}

// rkey -> { kind, name } for every named record, so a file name says "run",
// not "3m2k7a…". Entries read as "<tracker>-<date>".
function recordNames(fixture, spaceFixture) {
  const names = new Map()
  const s = fixture.snapshot
  for (const t of s.trackers) names.set(t.rkey || splitUri(t.uri)?.rkey, { kind: 'tracker', name: t.value.name })
  for (const c of s.challenges) names.set(c.rkey, { kind: 'challenge', name: c.value.name })
  for (const f of s.folders) names.set(f.rkey, { kind: 'folder', name: f.value.name })
  for (const t of s.trackers) {
    for (const e of s.entriesByTracker[t.uri] || []) {
      names.set(e.rkey || splitUri(e.uri)?.rkey, { kind: 'entry', name: `${t.value.name} ${e.value.date}` })
    }
  }
  for (const t of spaceTrackers(spaceFixture)) names.set(t.uri.split('/').pop(), { kind: 'tracker', name: t.value.name })
  return names
}

function slug(s) {
  return String(s)
    .replace(/[^a-z0-9]+/gi, '-')
    .replace(/^-+|-+$/g, '')
    .toLowerCase()
}

const who = (did) =>
  did === PREVIEW_DID
    ? ''
    : FRIENDS.find((f) => f.did === did)?.key ||
      lower(SPACE_MEMBERS.find((m) => m.did === did)?.displayName) ||
      // The two accounts Alex blocked: profile-blocked-one, as the target names them.
      BLOCKED.find((b) => b.did === did)?.handle.split('.')[0] ||
      did

// A readable file name for a path: '/' -> home, '/trackers/board' ->
// trackers-board, a tracker permalink -> tracker-run[-history|-log|-edit-goal],
// '/profile/<mira>/people' -> profile-mira-people, a space record ->
// space-tracker-resting-pulse.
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
    const rec = names.get(rkey)
    const kind = rec ? (rec.kind === 'entry' ? 'activity' : rec.kind) : nsid.replace(`${NS}.`, '')
    // A challenge or an entry also has a short route (/challenge/…,
    // /activity/…) that renders the same screen; keep the two shots apart.
    const permalink = rec && (rec.kind === 'challenge' || rec.kind === 'entry') && 'permalink'
    words = [isSpace && 'space', permalink, who(actor), kind, rec?.name || rkey, ...suffix]
  } else {
    words = segs.map((x) => names.get(x)?.name || (x.startsWith('did:') ? who(x) : x.replace(`${NS}.`, '')))
  }
  if (q) words.push(q)
  return slug(words.filter(Boolean).join('-')) || 'home'
}

// A target string -> its path. A path is itself; a fixture shortcut looks the
// generated rkey up. The legacy sheet: targets are gone (every flow is a path).
function resolvePath(raw, fixture, spaceFixture, social = null) {
  if (raw.startsWith('/')) return raw
  const i = raw.indexOf(':')
  if (i < 0) throw new Error(`Target "${raw}" must be a path starting with "/" or a shortcut like detail:Run (see --help)`)
  const head = raw.slice(0, i)
  const arg = raw.slice(i + 1)
  // --social: a shortcut that names someone else (activity:Mira, detail:Mira/Run).
  const theirs = socialPath(head, arg, social)
  if (theirs) return theirs
  const [label, ...rest] = arg.split('/')
  const tail = rest.join('/')
  const tracker = () => byName(fixture.snapshot.trackers, label, 'tracker')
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
    case 'person': {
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
      if (!spaceFixture) throw new Error('space:<Tracker> needs --spaces')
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

const scenarioKey = (sc) => JSON.stringify([!!sc.loggedOut, !!sc.booting, sc.variant || 'artboard', !!sc.spaces])

// A target's file name under a scenario, so shots of the same path in
// different states never overwrite each other.
function scenarioName(name, path, sc) {
  // The run-wide flags (--social, --offline, …) add their own suffix.
  return baseScenarioName(name, path, sc) + flagSuffix(sc)
}
function baseScenarioName(name, path, sc) {
  // Signed out, / is the landing; /sign-in and /create-account are their own pages.
  if (sc.loggedOut) return path === '/' ? 'landing' : path === '/sign-in' || path === '/create-account' ? path.slice(1) : `sign-in-${name}`
  if (sc.booting) return path === '/' ? 'booting' : `booting-${name}`
  let n = name
  if (sc.variant && sc.variant !== 'artboard' && !n.includes(slug(sc.variant))) n += `-${slug(sc.variant)}`
  // Not a bare '-spaces': '/settings' under --spaces would then be
  // settings-spaces, the name '/settings/spaces' has without it.
  if (sc.spaces && !n.startsWith('space-')) n += '-with-spaces'
  return n
}

// --all: every row of the route table (docs/design/spec.md §6, src/app/routes.jsx),
// each with the screen key it must land on and, for a redirect, the address.
function allJobs(fixture, spaceFixture) {
  const me = fixture.did
  const s = fixture.snapshot
  const run = byName(s.trackers, 'Run', 'tracker')
  const autumn = byName(s.challenges, 'Autumn kilometres', 'challenge')
  const body = byName(s.folders, 'Body', 'folder')
  const runEntry = latestEntry(fixture, run)
  const entryRkey = runEntry.rkey || splitUri(runEntry.uri).rkey
  const mira = FRIENDS.find((f) => f.key === 'mira')
  const pulse = byName(spaceTrackers(spaceFixture), 'Resting pulse', 'space tracker')
  const IN = { variant: 'artboard' }
  const job = (path, screen, extra = {}) => ({ path, screen, scenario: IN, ...extra })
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
    job(recordPath(pulse.uri), 'tracker', { scenario: { ...IN, spaces: true } }),
    job(recordPath(pulse.uri, 'edit'), 'tracker-settings', { scenario: { ...IN, spaces: true } }),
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
    job('/', 'landing', { scenario: { loggedOut: true } }),
    job('/trackers/board', 'sign-in', { scenario: { loggedOut: true } }),
    job('/create-account', 'create-account', { scenario: { loggedOut: true } }),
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
  mkdirSync(outDir, { recursive: true })

  // The artboard fixture names the targets (rkeys come from `now`, so every
  // theme and variant built at the same moment shares them).
  const baseFixture = buildFixture(PREVIEW_DID, now)
  const baseSpaces = buildSpaceFixture(PREVIEW_DID, now)
  const names = recordNames(baseFixture, baseSpaces)
  // Shortcuts look names up in the fixture the targets are shot against
  // (--variant), and with --social in the people's records too.
  const targetFixture = opts.variant ? buildFixture(PREVIEW_DID, now, { variant: opts.variant }) : baseFixture
  const baseSocial = opts.social ? buildSocialFixture(targetFixture, now, { stripe: opts.stripe, referrals: opts.referrals }) : null
  if (baseSocial) for (const [k, v] of socialNames(baseSocial)) if (!names.has(k)) names.set(k, v)
  const referrer = opts.referral ? referrerRef(opts.referral, baseFixture) : null
  // --share names a tracker: say so now if the fixture has none by that name.
  if (opts.share) applyShare(buildFixture(PREVIEW_DID, now, { variant: opts.variant || 'artboard' }), opts.share)
  const runFlags = { social: opts.social, appview: opts.appview, unread: opts.social && opts.unread, referral: !!referrer, referrals: opts.referrals, stripe: opts.stripe, bskyProfile: opts.bskyProfile, offline: opts.offline, cold: opts.cold, firstLoad: opts.firstLoad, failWrites: opts.failWrites, report: opts.report, share: opts.share }
  // --goto: a path or a shortcut (checkin:evening), looked up as a target is.
  for (const step of opts.steps) if (step.kind === 'goto') step.path = resolvePath(step.arg, targetFixture, opts.spaces ? baseSpaces : null, baseSocial)
  // --preload: the lazy screens' module URLs, read off the route table.
  const lazyUrls = opts.preload ? lazyModuleUrls(ROOT) : []

  const cliScenario = { loggedOut: opts.loggedOut, booting: opts.booting, variant: opts.variant || 'artboard', spaces: opts.spaces }
  const jobs = opts.all
    ? allJobs(baseFixture, baseSpaces)
    : opts.targets.map((raw) => ({ path: resolvePath(raw, targetFixture, opts.spaces ? baseSpaces : null, baseSocial), screen: opts.expect, scenario: cliScenario }))
  for (const j of jobs) {
    j.scenario = { loggedOut: false, booting: false, variant: 'artboard', spaces: false, ...j.scenario, ...runFlags }
    j.name = scenarioName(j.name || nameForPath(j.path, names), j.path, j.scenario) + (opts.tag ? `-${opts.tag}` : '')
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
    // The permissioned side, only when asked for. Off, the app sees a backend
    // with no `space:` grant, which is every deployment today.
    const spaceFixture = scenario.spaces ? buildSpaceFixture(PREVIEW_DID, now) : null
    // The signed-in account is in its own group, so it has to resolve too.
    const spaceProfiles = scenario.spaces ? [{ did: fixture.did, handle: fixture.handle, displayName: fixture.displayName }, ...SPACE_MEMBERS] : null
    const repo = makeRepo(fixture)
    const spaces = makeSpaceRepo(spaceFixture)
    // --bsky-profile: the account's own Bluesky profile record (first run's Use Bluesky).
    if (opts.bskyProfile) repo.put('app.bsky.actor.profile', 'self', bskyProfileRecord(fixture))
    // --social: the people, their repos and the AppView over them, built from
    // this context's own fixture; --referral alone answers who they are.
    const bskyBio = opts.bskyProfile ? BSKY_BIO : ''
    const social = opts.social ? buildSocialFixture(fixture, now, { stripe: opts.stripe, bskyBio, referrals: opts.referrals }) : null
    // --social adds Alex's own few (the like on Mira's Run, two Bluesky follows).
    if (social) for (const o of social.own) repo.put(o.collection, o.rkey, o.value)
    const appview = social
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
        ? makeSocialNet({ directory: social ? social.directory : buildDirectory(fixture, { bskyBio }), repos: social?.repos || null, liveRepo: repo, did: fixture.did, counts: appview?.followCounts })
        : null
    const bffState = { blobs: 0 }

    const context = await browser.newContext({
      viewport: size.viewport,
      deviceScaleFactor: size.deviceScaleFactor,
      isMobile: size.isMobile,
      hasTouch: size.hasTouch,
      colorScheme: os,
      locale: 'en-GB',
      timezoneId,
      reducedMotion: 'reduce', // no transition mid-shot
    })
    // Date.now() and new Date() return this instant for the whole run; timers
    // still fire, so effects and toasts behave.
    if (clock) await context.clock.setFixedTime(clock)

    // Seed storage before ANY page script runs, so index.html's pre-paint
    // theme script, useAuth's hadSession() and the store's cache read all see
    // it. Signed out, only the device keys a stranger's browser could hold
    // land: the theme choice and the shortcuts setting.
    await context.addInitScript(
      ({ did, token, snapshot, storage, themeKey, theme, signedIn, seen, seenNotifications, unread, shortcutsKey, shortcutsOff, always }) => {
        try {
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
          }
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
    // the shot is taken, and --report hold a report's POST.
    const activity = { inflight: 0, last: 0 }
    let hold = null
    // --first-load fail: the collections whose first read has failed, per target.
    const firstLoadSeen = new Set()
    await context.route(`**${BFF_PATH}/**`, async (route) => {
      const req = route.request()
      const url = new URL(req.url())
      const xrpc = req.headers()['x-xrpc-method']
      // --first-load: the account's own reads fail (each collection's first)
      // or are held until the shot (all of them).
      const firstLoad = firstLoadAction(url.pathname.slice(BFF_PATH.length), { xrpc, params: url.searchParams, did: fixture.did, mode: opts.firstLoad, seen: firstLoadSeen })
      const held =
        (scenario.booting && url.pathname === `${BFF_PATH}/oauth/session`) || (opts.report === 'hold' && url.pathname === `${BFF_PATH}/moderation/report`) || firstLoad === 'hold' ? hold : null
      if (!held) activity.inflight++
      activity.last = Date.now()
      try {
        if (held) await held.promise
        if (firstLoad === 'fail' && opts.verbose) console.log(`    ${label} ${currentPath} --first-load fail: ${url.searchParams.get('collection')} answered 503`)
        const res =
          firstLoad === 'fail'
            ? firstLoadFailure()
            : handleBff(repo, fixture, url.pathname, url.searchParams, { http: req.method(), header: xrpc }, req.postData(), spaces, scenario.loggedOut, { stripe: opts.stripe, failWrites: opts.failWrites, report: opts.report, state: bffState })
        // Every write the app makes lands in the fake PDS (and is echoed with --verbose).
        const wrote = opts.verbose && describeWrite(url.pathname.slice(BFF_PATH.length), { http: req.method(), xrpc, postData: req.postData() })
        const refusedBy = url.pathname.endsWith('/moderation/report') ? '--report' : '--fail-writes'
        if (wrote) console.log(`    ${label} ${currentPath} ${res.status >= 400 ? `was refused (${res.status}, ${refusedBy})` : 'wrote'} ${wrote}`)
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
    // DIDs and PDS repos first, with --social or --referral).
    await context.route(
      (u) => u.host !== originHost,
      async (route) => {
        const req = route.request()
        const u = new URL(req.url())
        const theirs = net && net.handle(u, req.resourceType())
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

    try {
      for (const job of unit.jobs) {
        currentPath = job.path
        if (scenario.booting || opts.appview === 'hold' || opts.report === 'hold' || opts.firstLoad === 'hold') hold = deferred()
        // Every target's first load is a first load.
        firstLoadSeen.clear()
        const file = join(outDir, `${job.name}-${sizeName}-${themeLabel}.png`)
        try {
          if (opts.offline) await context.setOffline(false)
          await page.goto(origin + job.path, { waitUntil: 'domcontentloaded' })
          await waitForApp(page, phase, activity, { quiet: !scenario.booting })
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
          for (const step of opts.steps) {
            try {
              await runStep(page, step, opts.verbose ? (m) => console.log(`    ${tag(m)}`) : null)
            } catch (e) {
              problems.push(tag(`step ${step.kind} "${step.arg}" failed: ${String(e.message || e).split('\n')[0]}`))
              break
            }
          }
          if (opts.steps.length) await waitQuiet(activity)
          if (opts.wait) await page.waitForTimeout(opts.wait)
          const f = await pageFacts(page)
          for (const p of contractProblems(f, { phase, screen: job.screen, theme: os, expectPath: job.expectPath, steps: opts.steps.length })) {
            problems.push(tag(p))
          }
          if (f.busy) notes.push(tag('a region is still aria-busy at the shot'))
          if (opts.safeArea) await tintSafeArea(page, opts.safeArea)
          await page.screenshot({ path: file, fullPage: opts.full || !!size.fullPage })
          written.push(file)
          console.log(`  ${label} ${job.path}  ->  ${file}  (${f.app} · ${f.screen})`)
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
  if (problems.length) {
    console.error(`\n${problems.length} problem(s):`)
    for (const p of problems) console.error(`  - ${p}`)
    return 1
  }
  console.log(`\n${written.length} screenshot(s) in ${outDir}`)
  return 0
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
async function waitForApp(page, phase, activity, { quiet = true } = {}) {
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
  await page.waitForFunction(() => !document.querySelector('main [aria-busy="true"]'), null, { timeout: 3_000 }).catch(() => {})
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
      busy: !!document.querySelector('main [aria-busy="true"]'),
      scrollWidth: html.scrollWidth,
      width: window.innerWidth,
      path: location.pathname + location.search,
      overlay: document.querySelector('vite-error-overlay') ? (document.querySelector('vite-error-overlay').shadowRoot?.textContent || '(overlay)').slice(0, 400) : null,
      rootEmpty: !document.getElementById('root')?.firstElementChild,
      fonts: [...document.fonts].filter((x) => x.status === 'loaded').map((x) => x.family.replace(/["']/g, '')),
    }
  })
}

// The DOM contract (src/app/Screen.jsx, src/app/AppRoot.jsx, src/app/theme.js).
function contractProblems(f, { phase, screen, theme, expectPath, steps }) {
  const out = []
  if (f.overlay) out.push(`vite error overlay: ${f.overlay}`)
  if (f.rootEmpty) out.push('#root rendered nothing')
  if (!phaseOk(f.app, phase)) out.push(`html[data-app] is "${f.app}", wanted "${phaseWords(phase)}"`)
  if (!PHASES.includes(f.app)) out.push(`html[data-app] "${f.app}" is not one of ${PHASES.join(', ')}`)
  if (phase !== 'signed-out' && f.signin) out.push('the sign-in page is showing while signed in')
  if (!f.mainIsMain) out.push('no <main id="main">')
  if (f.mains !== 1) out.push(`${f.mains} <main> elements, wanted 1`)
  if (!f.screen) out.push('main#main has no data-screen')
  if (f.tabindex !== '-1') out.push(`main#main tabindex is ${f.tabindex}, wanted -1`)
  if (f.screen === 'error' && screen !== 'error') out.push('the route error screen rendered (data-screen="error")')
  if (screen && f.screen !== screen) out.push(`landed on data-screen="${f.screen}", wanted "${screen}"${steps ? ' (after the steps)' : ''}`)
  if (f.h1 !== 1 || f.h1InMain !== 1) out.push(`${f.h1} h1 on the page (${f.h1InMain} inside main), wanted exactly 1`)
  if (f.theme !== theme) out.push(`html[data-theme] is "${f.theme}", wanted "${theme}"`)
  if (f.scrollWidth > f.width) out.push(`the page is ${f.scrollWidth}px wide, wider than the ${f.width}px viewport (horizontal scroll)`)
  if (expectPath && f.path !== expectPath) out.push(`ended at ${f.path}, wanted ${expectPath}`)
  // The type is self-hosted (src/ui/fonts.css); a page in the fallback sans
  // means the @fontsource imports broke.
  if (!WEB_FONTS.some((family) => f.fonts.includes(family))) out.push(`neither web font loaded (${WEB_FONTS.join(', ')}); the page is in the fallback sans`)
  return out
}

// Scripted steps (--click / --type / --press), applied to every target in
// order. A click finds a control by its accessible name first (exact, then
// substring, across the roles a control can have), then any visible text;
// `sel:` prefixes a CSS selector; `nth:<n>:<text>` picks the n-th match.
async function runStep(page, step, log = null) {
  // --goto: the app moves on to another path, no reload (flags.mjs#gotoPath);
  // --verbose says how and where it landed.
  if (step.kind === 'goto') {
    const g = await gotoPath(page, step.path || step.arg)
    log?.(`--goto ${step.arg}: ${g.how === 'router' ? 'through the router' : 'pushState and popstate (app/nav.js could not be had)'}, ${g.from.at} (${g.from.screen}) -> ${g.to.at} (${g.to.screen})${g.same ? ', the same <main> in place' : ''}`)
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
