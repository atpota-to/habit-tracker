#!/usr/bin/env node
/**
 * check-you — asserts utils/youSettings.js (the words and choices behind You,
 * settings and achievements: D16, plan P5.5, P6.13),
 * utils/youNotifications.js (how a notification row reads, P6.11) and
 * utils/exportData.js (Download my data and one tracker's CSV, P6.17),
 * utils/agentInstructions.js#loggableTrackers (which trackers Agent access
 * names) and hooks/useYouBack.js#backParent (where a page under You says
 * Back goes). Delete account: its row and the policy's lines. Units (D-24, D-25, P8.1): the Units row's words and choices,
 * utils/measureRecord.js#cleanMeasure (a measure only where it measures),
 * a measured guardrail's message, a measured tracker's CSV and its Agent
 * access guidance, and the store's units actions (setUnits, a create, a
 * connect, a challenge clone), each with the units viewer pinned. Metrics
 * (D-26, P8.2): a tracker's metrics ride every rewrite of it (Duplicate,
 * Track this too, an edit, connecting) and never a challenge's clone.
 * Private fields (D-26, P8.3): Agent access leaves a form's private column
 * out and says so (and reads byte for byte as before without one), the MCP
 * server's mcp/src/privacy.js and its TrackerRepo refusing a private value
 * before anything is written, a joined row's CSV with every column, and the
 * JSON exports keeping a row's private part apart from its public entry.
 * Areas (D-27, P8.4): the XP line and Your data say area, never folder, and
 * the file carries the areas' private parts; XP never counts a part.
 *
 * Runs against the preview fixture (scripts/preview/fixture.mjs, Alex
 * Rivera's account) at the artboards' moment, Sunday 18 October 2026, 20:20,
 * in en-GB and Europe/London, so the words are the ones D16 prints: "Level 9
 * Committed", "340 XP to 10", "Off your profile", "People you follow", "2".
 *
 *   node scripts/check-you.mjs     → exits 0, prints a line per check
 */
import { spawnSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { setTimeFormatViewer } from '../src/utils/timeOfDay.js'

// The times below are written as the artboards write them (20:30); how each reads
// by default, 8:30 PM, is check-time-format's (D-64).
setTimeFormatViewer('24h')

if (process.env.CHECK_YOU_CHILD !== '1') {
  const r = spawnSync(process.execPath, [fileURLToPath(import.meta.url), ...process.argv.slice(2)], {
    stdio: 'inherit',
    env: { ...process.env, CHECK_YOU_CHILD: '1', TZ: 'Europe/London', LC_ALL: 'en_GB.UTF-8', LANG: 'en_GB.UTF-8' },
  })
  process.exit(r.status ?? 1)
}

// The clock is pinned to the artboards' moment, as the preview harness pins
// the browser's: kept utils that read the real clock then read the fixture's
// week, on any day this runs (utils/leveling.js reads streaks at the \`now\`
// it is given, which is passed below, and at the real clock without one).
// The moment is checked against the fixture's own below.
const PINNED_AT = '2026-10-18T20:20'
{
  const RealDate = Date
  const pinned = new RealDate(PINNED_AT).getTime()
  class PinnedDate extends RealDate {
    constructor(...args) {
      super(...(args.length ? args : [pinned]))
    }
    static now() {
      return pinned
    }
  }
  globalThis.Date = PinnedDate
}

const { buildFixture, ARTBOARD_NOW, PREVIEW_DID } = await import('./preview/fixture.mjs')
if (ARTBOARD_NOW !== PINNED_AT) throw new Error(`check-you pins the clock at ${PINNED_AT}, but the fixture's moment is ${ARTBOARD_NOW}: update PINNED_AT`)
const Y = await import('../src/utils/youSettings.js')
const { deriveLeveling, deriveStats, levelingFromXp, BADGES, TITLES } = await import('../src/utils/leveling.js')
const { accountExportNote, accountPartsHold, exportDocument, trackerCsv, trackerJsonDocument } = await import('../src/utils/exportData.js')
const N = await import('../src/utils/youNotifications.js')
const NT = await import('../src/utils/notifications.js')
const B = await import('../src/hooks/useYouBack.js')
const AI = await import('../src/utils/agentInstructions.js')
const U = await import('../src/utils/units.js')
const M = await import('../src/utils/measureRecord.js')
const G = await import('../src/utils/guardrails.js')
const { starWords } = await import('../src/utils/format.js')
const { copyName } = await import('../src/utils/trackerForm.js')
const FP = await import('../src/utils/fieldPrivacy.js')
const MP = await import('../mcp/src/privacy.js')
const { FIXTURE_VARIANTS } = await import('./preview/fixture.mjs')
const { foreignCopy } = await import('../src/utils/trackerPage.js')
const W = await import('../src/utils/workout.js')
const AD = await import('../src/utils/accountDeletion.js')
const AD_NAV = await import('../src/app/nav.js')
const LG = await import('../src/constants/legal.js')
const { startsAs } = await import('../src/utils/healthData.js')
const APP = await import('../src/constants/app.js')

let failed = 0
let passed = 0
function check(name, fn) {
  try {
    fn()
    passed++
    console.log(`ok    ${name}`)
  } catch (e) {
    failed++
    console.log(`FAIL  ${name}\n      ${e.message}`)
  }
}
function eq(a, b, msg = '') {
  const A = JSON.stringify(a)
  const B = JSON.stringify(b)
  if (A !== B) throw new Error(`${msg ? `${msg}: ` : ''}expected ${B}, got ${A}`)
}
function ok(v, msg) {
  if (!v) throw new Error(msg || 'expected truthy')
}

const L = 'en-GB'
const now = new Date(ARTBOARD_NOW)
const fx = buildFixture(PREVIEW_DID, now)
const state = fx.snapshot
const prefs = state.preferences.value
const leveling = deriveLeveling({ ...state, now })

// ---------------------------------------------------------------- D16 rows
check('D16 rows read the fixture as the artboard prints them', () => {
  eq(Y.visibilityWord(startsAs(prefs)), 'Off your profile')
  eq(Y.engagementWord(Y.engagementOf(prefs)), 'People you follow')
  eq(Y.blockedWord(state.blocks.length), '2')
  eq(Y.checkinsWord(state.checkins.value.checkins.length), '3')
  eq(Y.onOffWord(Y.showStreakOf(prefs)), 'Off')
  eq(Y.pauseWord(Y.pauseOf(state.checkins.value, now), now, L), 'Off')
})

check('row values: the defaults and edge cases', () => {
  eq(Y.visibilityWord('public'), 'Public')
  eq(Y.engagementOf({}), 'everyone')
  eq(Y.engagementOf({ defaultEngagement: 'nope' }), 'everyone')
  eq(Y.engagementWord('nobody'), 'No one')
  eq(Y.showStreakOf({ showStreak: 'yes' }), false, 'only true shows it (D-16)')
  eq(Y.checkinsWord(0), 'None')
  eq(Y.checkinsWord(4, false), '', 'unknown reads nothing, never None')
  eq(Y.blockedWord(0), 'None')
  eq(Y.notificationsWord(0), '')
  eq(Y.notificationsWord(3), '3 new')
  eq(Y.themeWord('dark'), 'Dark')
  eq(Y.themeWord('nonsense'), 'System')
})

check('the choices use the three visibility words and plain engagement lines', () => {
  eq(Y.visibilityChoices().map((c) => c.title), ['Public', 'Off your profile'])
  eq(Y.visibilityChoices().map((c) => c.badge), ['Default', undefined], 'Public is the app default (D-35)')
  ok(Y.visibilityChoices()[1].description.includes('Still public data'), 'Off your profile says the record can still be looked up')
  eq(Y.engagementChoices().map((c) => c.value), ['everyone', 'followers', 'following', 'mutuals', 'nobody'])
  eq(Y.themeChoices().map((c) => c.title), ['System', 'Light', 'Dark'])
  eq(Y.shortcutChoices().map((c) => c.value), ['on', 'off'])
})

check('no em dashes and no exclamation marks in any copy', () => {
  const texts = [
    ...Y.visibilityChoices().flatMap((c) => [c.title, c.description]),
    ...Y.engagementChoices().flatMap((c) => [c.title, c.description]),
    ...Y.themeChoices().flatMap((c) => [c.title, c.description]),
    ...Y.shortcutChoices().flatMap((c) => [c.title, c.description]),
    ...Y.autoShareChoices().flatMap((c) => [c.title, c.description]),
    ...Y.streakChoices().flatMap((c) => [c.title, c.description]),
    ...Y.pauseChoices(now, L).flatMap((c) => [c.title, c.description]),
    ...BADGES.flatMap((b) => [Y.badgeLook(b.id).name, Y.badgeLook(b.id).how]),
    Y.STREAK_HONESTY_FULL,
    Y.ENGAGEMENT_SHEET_WORDS,
    Y.signOutWarning(1),
    Y.signOutWarning(3),
    Y.signOutWarning(1, 1),
    Y.signOutWarning(3, 2),
    Y.signOutMessage(2, true),
    Y.YOUR_DATA_WORDS,
    Y.updateCheckWords(true),
    Y.updateCheckWords(false),
    Y.updateCheckWords(null),
    ...['everyone', 'followers', 'following', 'mutuals', 'nobody'].flatMap((m) => [Y.engagementAppliedWords(m, 1), Y.engagementAppliedWords(m, 10)]),
    Y.xpDifferenceWords(4000, 4160),
    Y.xpDifferenceWords(4160, 4000),
    Y.AGENT_ACCESS_WORDS,
    Y.agentTrackersWords(7),
    Y.agentSpaceWords(1),
    Y.agentSpaceWords(2),
    ...Y.unitsChoices().flatMap((c) => [c.title, c.description]),
    Y.unitsWord('metric'),
    Y.unitsWord('imperial'),
  ]
  for (const t of texts) {
    ok(!/[—!]/.test(t), `"${t}"`)
    ok(!/\bprivate\b|\bencrypt/i.test(t), `never private or encrypted outside a space: "${t}"`)
  }
})

// ---------------------------------------------------------------- pause
check('pause choices come back on a day, at midnight', () => {
  const c = Y.pauseChoices(now, L)
  eq(c.map((x) => x.value), ['tomorrow', 'week', 'fortnight', 'pick'])
  eq(c[0].day, '2026-10-19')
  eq(c[0].description, 'Back on Monday 19 October')
  eq(c[1].day, '2026-10-25')
  eq(c[2].description, 'Back on Sunday 1 November')
  const end = Y.pauseEnd('week', '', now, L)
  eq(end.until.getTime(), new Date(2026, 9, 25).getTime())
  eq(end.words, 'Sunday 25 October')
})

check('a picked day must be after today and within a year', () => {
  eq(Y.pauseEnd('pick', '', now, L), { error: 'Pick a day.' })
  eq(Y.pauseEnd('pick', '2026-10-18', now, L), { error: 'Pick a day after today.' })
  eq(Y.pauseEnd('pick', '2027-12-01', now, L), { error: 'Pick a day within a year.' })
  eq(Y.pauseEnd('pick', '2026-02-30', now, L), { error: 'Pick a day.' }, 'an impossible date')
  eq(Y.pauseEnd('nope', '', now, L), { error: 'Choose how long.' })
  eq(Y.pauseEnd('pick', '2026-10-30', now, L).words, 'Friday 30 October')
})

check('the pause row reads Off, Until tomorrow, or a short day', () => {
  eq(Y.pauseWord(Y.pauseOf({ pausedUntil: new Date(2026, 9, 19).toISOString() }, now), now, L), 'Until tomorrow')
  eq(Y.pauseWord(Y.pauseOf({ pausedUntil: new Date(2026, 9, 26).toISOString() }, now), now, L), 'Until Mon 26 Oct')
  eq(Y.pauseWord(Y.pauseOf({ pausedUntil: new Date(2026, 9, 1).toISOString() }, now), now, L), 'Off', 'a pause in the past is off')
  eq(Y.pauseWord(Y.pauseOf({ pausedUntil: 'garbage' }, now), now, L), 'Off')
  eq(Y.pauseWord(Y.pauseOf({ pausedUntil: new Date(2027, 0, 4).toISOString() }, now), now, L), 'Until Mon, 4 Jan 2027', 'another year says so (the locale puts the comma)')
})

// ---------------------------------------------------------------- level card
check('D16’s level card, under D-46’s scoring: Level 8 Committed, 280 XP to 9', () => {
  eq(leveling.xp, 2870, 'the fixture derives 2870 XP')
  const p = Y.levelCardProps(leveling)
  eq([p.level, p.title, p.xpToNext, p.nextLevel], [8, 'Committed', 280, 9], 'the XP is a number; the card prints it')
  eq(Math.round(p.progress * 100), 51, 'the bar: 295 of level 8’s 575 XP')
  eq(p.label, 'Level 8, Committed. 280 XP to 9.', 'the words the card prints, in order (WCAG 2.5.3)')
})

check('level card from XP alone, and at zero', () => {
  const p = Y.levelCardProps(levelingFromXp(0))
  eq([p.level, p.title, p.xpToNext, p.progress], [1, 'Sprout', 100, 0])
  const q = Y.levelCardProps(levelingFromXp(12345))
  eq(q.xpToNext, levelingFromXp(12345).progress.toNext)
  eq(q.label, `Level ${q.level}, ${q.title}. ${q.xpToNext.toLocaleString()} XP to ${q.nextLevel}.`, 'the label prints the XP as the card does')
})

// The card itself, rendered from levelCardProps: 1,000 XP or more to go is
// where a formatted string once came back as "NaN XP to 18" (Number("1,140")).
{
  let esbuild = null
  try {
    esbuild = await import('esbuild')
  } catch {
    esbuild = null
  }
  if (!esbuild) {
    console.log('skip  the level card renders the XP it is given  (esbuild is not installed)')
  } else {
    // CSS modules come back as their own class names; nothing here reads them.
    const css = {
      name: 'css',
      setup(build) {
        build.onResolve({ filter: /\.css$/ }, (args) => ({ path: args.path, namespace: 'css' }))
        build.onLoad({ filter: /.*/, namespace: 'css' }, () => ({ contents: 'export default new Proxy({}, { get: (_, k) => String(k) })', loader: 'js' }))
      },
    }
    const entry = "import { createElement as h } from 'react'; import { renderToStaticMarkup } from 'react-dom/server'; import LevelCard from './src/ui/LevelCard.jsx'; import HBar from './src/ui/charts/HBar.jsx'; import { starText } from './src/ui/StarRating.jsx'; export const render = (p) => renderToStaticMarkup(h(LevelCard, p)); export const renderBar = (p) => renderToStaticMarkup(h(HBar, p)); export { starText };"
    const out = await esbuild.build({
      stdin: { contents: entry, resolveDir: fileURLToPath(new URL('..', import.meta.url)), loader: 'jsx' },
      bundle: true,
      write: false,
      format: 'esm',
      platform: 'node',
      jsx: 'automatic',
      logLevel: 'silent',
      define: { 'process.env.NODE_ENV': '"production"' },
      // React's server build require()s Node's own modules; a data: URL has no require.
      banner: { js: `import { createRequire as __cr } from 'node:module'; const require = __cr(${JSON.stringify(fileURLToPath(import.meta.url))});` },
      plugins: [css],
    })
    const { render, renderBar, starText } = await import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
    const words = (html) => html.replace(/<[^>]+>/g, ' ').replace(/\s+/g, ' ').trim()
    check('the level card prints the XP it is given, at 1,000 and more to go', () => {
      const big = levelingFromXp(21000)
      const p = Y.levelCardProps(big)
      ok(p.xpToNext >= 1000, `the row needs 1,000 XP or more to go, got ${p.xpToNext}`)
      const linked = render({ ...p, href: '/achievements', note: '24 days checked in' })
      const shown = `${p.xpToNext.toLocaleString()} XP to ${p.nextLevel}`
      ok(!/NaN/.test(linked), `no NaN on the card: ${words(linked)}`)
      ok(words(linked).includes(shown), `the card prints "${shown}": ${words(linked)}`)
      ok(linked.includes(`aria-label="${p.label} 24 days checked in."`), 'the name says the same XP the card prints')
      const plain = render({ level: 9, title: 'Committed', xpToNext: 340, nextLevel: 10 })
      eq(words(plain), 'Level 9 Committed 340 XP to 10', 'a static card from numbers')
      eq(words(render({ level: 14, title: 'Dedicated', xpToNext: '1,240', nextLevel: 15 })), 'Level 14 Dedicated 1,240 XP to 15', 'words a caller formatted are printed as given')
    })
    check('a split bar is full however small its values', () => {
      // A row whose flex-grow adds up to less than 1 leaves the rest empty.
      const grows = (values) => [...renderBar({ segments: values.map((value, i) => ({ label: `${i}`, value })) }).matchAll(/flex-grow:([\d.]+)/g)].map((m) => Number(m[1]))
      eq(grows([0.2, 0.3]).map(Math.round), [40, 60], '0.2 and 0.3')
      eq(grows([3, 1, 0]).map(Math.round), [75, 25, 0], '3, 1 and none')
      eq(grows([0, 0]), [0, 0], 'nothing yet')
    })
    check('the stars read the same from the primitive and the shelf', () => {
      for (let v = 1; v <= 10; v++) eq(starText(v), starWords(v))
      eq([starText(9), starText(null), starWords(null)], ['4½ stars', 'No stars', ''])
    })
  }
}

check('the next title and the achievements note', () => {
  eq(Y.nextTitle(9), { title: 'Dedicated', level: 10 })
  eq(Y.nextTitle(1), { title: 'Habitual', level: 3 })
  eq(Y.nextTitle(30), null, 'Legendary is the top')
  eq(Y.levelNote(leveling), '2,870 XP in all · Dedicated at level 10')
  eq(Y.levelNote(levelingFromXp(999999)), '999,999 XP in all')
})

check('your streak is the longest current one across your check-ins', () => {
  const st = Y.yourStreak(state.checkins.value, state.checkinRecords, now)
  eq(st, { length: 24, unit: 'day' }, 'Morning has run 24 days by Sunday evening; Evening 23 with tonight to come')
  eq(Y.yourStreak({ checkins: [] }, [], now), null)
  eq(Y.yourStreak(null, [], now), null)
  eq(Y.yourStreak(state.checkins.value, [], now), null, 'no records, no streak')
})

check('your streak turns over at the minute yesterday closes, not at the hour', () => {
  // Friday 16 October: Tuesday was the week's rest day, and Thursday closes at Friday's 08:15.
  const day = (d) => `2026-10-${String(d).padStart(2, '0')}`
  const records = [5, 6, 7, 8, 9, 10, 11, 12, 14].map((d) => ({ rkey: `morning-${day(d)}-1`, value: { checkin: 'morning', date: day(d), n: 1, startedAt: `${day(d)}T07:20:00.000Z`, finishedAt: `${day(d)}T07:24:00.000Z` } }))
  const setup = { checkins: [{ id: 'morning', name: 'Morning', trackers: [], schedule: { kind: 'times', count: 1 } }] }
  const at = (hhmm) => Y.yourStreak(setup, records, new Date(`2026-10-16T${hhmm}:00`), () => ({ times: ['08:15'] }))?.length
  eq([at('08:10'), at('08:20')], [9, 1])
  // So the hook works it out again each minute (a load that brings the same records moves nothing else in it).
  const hook = readFileSync(new URL('../src/hooks/useYouStreak.js', import.meta.url), 'utf8')
  ok(/\[config, records, device, now\]/.test(hook), 'hooks/useYouStreak.js is keyed on the minute')
})

check('the streak note is the streak alone: who sees it is the setting\'s (one privacy sentence)', () => {
  eq(Y.streakNote({ length: 23, unit: 'day' }), '23 days checked in')
  eq(Y.streakNote({ length: 1, unit: 'day' }), '1 day checked in')
  eq(Y.streakNote({ length: 6, unit: 'week' }), '6 weeks checked in', 'a weekly count says weeks (spec §10.11)')
  eq(Y.streakNote(null), '')
  eq(Y.streakNote({ length: 0, unit: 'day' }), '')
  ok(!/profile|only you/i.test(Y.streakNote({ length: 3, unit: 'day' })), 'no visibility words in the note')
  ok(/public/.test(Y.STREAK_HONESTY_FULL), 'the setting\'s sheet says the records are public (D-10)')
})

check('a settings row is one line: its title and its value, nothing under them', () => {
  // Owner, 2027-01-01: what a choice reaches, or leaves public, is said in the sheet the row opens.
  const rows = readFileSync(new URL('../src/screens/settings/SettingsRows.jsx', import.meta.url), 'utf8')
  ok(!/\bsubtitle\s*[=:]/.test(rows), 'SettingsRows.jsx gives no row a subtitle')
  ok(!('STREAK_HONESTY' in Y) && !('ENGAGEMENT_SCOPE' in Y), 'the two lines that sat under a row are gone')
  ok(/description=\{ENGAGEMENT_SHEET_WORDS\}/.test(rows), 'Who can like and reply\'s sheet says what the default reaches')
  ok(/note=\{STREAK_HONESTY_FULL\}/.test(rows), 'Show my streak\'s sheet says the records stay public')
})

check('who can like and reply says it reaches new trackers only (docs/MODERATION.md §2)', () => {
  ok(/^New trackers start with this\./.test(Y.ENGAGEMENT_SHEET_WORDS) && /its own settings/.test(Y.ENGAGEMENT_SHEET_WORDS), 'the sheet says what the default reaches and where each tracker changes it')
  ok(!/\b(all|every) (your )?trackers\b/i.test(Y.ENGAGEMENT_SHEET_WORDS), 'it never claims to reach every tracker')
})

check('a page under You goes back to where it was opened, and says where that is (hooks/useYouBack)', () => {
  const at = (from, key = 'k1') => B.backParent({ key, state: from ? { from } : null }, 'settings')
  eq(at('you'), { parent: { href: '/profile', label: 'You' }, pushed: true, named: true }, 'opened from You: back to You, by history')
  eq(at('settings'), { parent: { href: '/settings', label: 'Settings' }, pushed: true, named: true }, 'opened from Settings: back to Settings')
  eq(at('home'), { parent: { href: '/', label: 'Home' }, pushed: true, named: true }, 'opened from Home (the bell): back to Home, by history')
  eq(at(null), { parent: { href: '/settings', label: 'Settings' }, pushed: true, named: false }, 'pushed from a page it can’t name: it still goes back, and says only Back')
  eq(at(null, 'default'), { parent: { href: '/settings', label: 'Settings' }, pushed: false, named: true }, 'opened cold: its parent’s words, and the parent in its place')
  eq(at('you', 'default'), { parent: { href: '/profile', label: 'You' }, pushed: false, named: true }, 'a reload of a visit’s first page keeps the words but goes up instead of popping')
  eq(B.backParent({ key: 'k', state: { from: 'toString' } }, 'you'), { parent: { href: '/profile', label: 'You' }, pushed: true, named: false }, 'only the known parents count')
  eq(B.backParent({ key: 'k', state: { from: 'friends' } }, 'you'), { parent: { href: '/profile', label: 'You' }, pushed: true, named: false }, 'Achievements from a toast on Friends goes back to Friends, never to You')
  eq(B.backParent({ key: 'k', state: { from: 'home', firstOfVisit: true } }, 'you').pushed, false, 'the parent a cold Back put in place is not pushed')
  eq(B.BACK_WORD, 'Back')
  // Notifications' three ways in each say where they are: Home's bell, You's, Settings' row.
  const src = (f) => readFileSync(new URL(`../src/${f}`, import.meta.url), 'utf8')
  ok(/href=\{NOTIFICATIONS_PATH\}\s+linkAs=\{FromHomeLink\}/.test(src('screens/home/Home.jsx')), 'Home’s bell opens Notifications from Home')
  ok(/href=\{CHECKINS_PATH\}\s+linkAs=\{FromHomeLink\}/.test(src('screens/home/HomeCheckins.jsx')), 'Home’s paused check-ins row opens Check-ins from Home')
  ok(/linkAs=\{r\.href \? FromSettingsLink : undefined\}/.test(src('screens/settings/SettingsRows.jsx')), 'Settings’ rows say Settings')
  const you = src('screens/you/You.jsx')
  for (const to of ['NOTIFICATIONS_PATH', 'ACHIEVEMENTS_PATH']) ok(new RegExp(`href=\\{${to}\\}[^>]*linkAs=\\{FromYouLink\\}`).test(you), `You opens ${to} from You`)
  // Each asks the hook, with the page that leads to it for an address opened cold.
  for (const [f, parent] of [['notifications/Notifications.jsx', 'you'], ['achievements/Achievements.jsx', 'you'], ['checkins/Checkins.jsx', 'settings']])
    ok(new RegExp(`useYouBack\\('${parent}'\\)`).test(src(`screens/${f}`)), `${f} asks the hook`)
})

// ---------------------------------------------------------------- badges
check('every badge has a look: an icon, a label colour, a name and how to earn it', () => {
  const ids = new Set(['brick', 'slate', 'mustard', 'moss', 'plum', 'kraft', 'grey'])
  for (const b of BADGES) {
    const l = Y.badgeLook(b.id)
    ok(l.icon && ids.has(l.color) && l.name && l.how.endsWith('.'), b.id)
    ok(l.name[0] === l.name[0].toUpperCase() && l.name.slice(1) === l.name.slice(1).toLowerCase(), `sentence case: ${l.name}`)
  }
  eq(Y.badgeLook('nope').color, 'grey')
  eq(Y.wornBadge('firstSteps'), Y.badgeLook('firstSteps'), 'someone else’s reads as yours does')
  eq([Y.wornBadge('nope'), Y.wornBadge('toString'), Y.wornBadge(''), Y.wornBadge(null)], [null, null, null, null], 'an id the app doesn’t know is no badge')
})

check('the gallery splits earned and locked, and wears only an earned badge', () => {
  const g = Y.badgeGallery(leveling.earnedIds, 'onFire', leveling.stats)
  eq(g.earned.map((b) => b.id), ['firstSteps', 'onFire', 'unstoppable', 'centurion', 'collector', 'finisher', 'days10', 'dedicated', 'journal10', 'hours10', 'competitor'])
  eq(g.total, BADGES.length)
  eq(g.wearing?.id, 'onFire')
  eq(Y.badgeGallery(leveling.earnedIds, 'ambassador').wearing, null, 'a badge not earned is not worn')
  eq(Y.badgeGallery(leveling.earnedIds, 'ambassador').lost?.id, 'ambassador', 'but the record still names it: lost, so it can be taken off')
  eq(Y.badgeGallery(leveling.earnedIds, 'onFire').lost, null)
  eq(Y.badgeGallery([], '').wearing, null)
  eq(Y.badgeGallery([], '').lost, null)
  eq(Y.stackOrder(g.earned, g.wearing).slice(0, 3), ['onFire', 'firstSteps', 'unstoppable'], 'the worn badge leads the stack')
  eq(Y.stackOrder(g.earned, null).slice(0, 2), ['firstSteps', 'onFire'])
  eq(Y.stackOrder(g.earned, Y.badgeLook('ambassador')).slice(0, 1), ['firstSteps'], 'a badge not held never jumps the stack')
  eq(Y.badgesWord(7), '7 badges')
  eq(Y.badgesWord(1), '1 badge')
  eq(Y.badgesWord(0), 'No badges yet')
})

check('of a family, the furthest earned to wear and the next to earn, the nearest first', () => {
  const of = (stats, equipped = '') => Y.badgeGallery(deriveLeveling({}).earnedIds.concat(BADGES.filter((b) => b.test(stats)).map((b) => b.id)), equipped, stats)
  const g = of({ entries: 40, activeDays: 34, bestStreak: 31, streakNow: 5, trackers: 4, journalDays: 49, comebackDays: 6 })
  eq(g.wear.map((b) => b.id), ['firstSteps', 'unstoppable', 'dedicated', 'journal10'])
  eq(of({ entries: 40, bestStreak: 31 }, 'onFire').wear.map((b) => b.id), ['firstSteps', 'onFire', 'unstoppable'], 'the one worn stays there')
  eq(g.locked.slice(0, 5).map((b) => [b.id, b.along?.words]), [['journal50', '49 of 50'], ['collector', '4 of 5'], ['centurion', '40 of 100'], ['days100', '34 of 100'], ['streak100', '5 of 100']])
  eq(g.locked.find((b) => b.id === 'comeback').along, null, 'coming back has no count to show')
  eq(g.locked.find((b) => b.id === 'goal1').along, null, 'nor one not begun')
  eq(new Set(g.locked.map((b) => BADGES.find((x) => x.id === b.id).family || b.id)).size, g.locked.length, 'one of each')
  eq(Y.badgeGallery(BADGES.map((b) => b.id)).locked, [], 'none left')
  for (const f of new Set(BADGES.map((b) => b.family).filter(Boolean))) {
    const steps = BADGES.filter((b) => b.family === f && f !== 'project')
    ok(steps.every((b, i) => !i || (b.at > steps[i - 1].at && b.stat === steps[0].stat)), `${f} goes up`)
  }
  const names = BADGES.map((b) => Y.badgeLook(b.id).name)
  eq(new Set(names).size, names.length, 'no two badges share a name')
  eq(names.filter((n) => TITLES.some((t) => t.name === n)), [], 'nor with a level’s title')
})

check('what a check-in earned, in words', () => {
  eq(Y.earnedWords(36, { level: 7, title: 'Sapling', progress: { into: 385, span: 525 } }), { value: '36 XP', rule: '140 to level 8' })
  eq([Y.earnedWords(0, leveling), Y.earnedWords(undefined, leveling)], [null, null], 'nothing earned, nothing said')
})

// ---------------------------------------------------------------- XP
check('streak badges are for the longest streak there has been, so time takes none back', () => {
  eq(leveling.stats.bestStreak, 42, 'the fixture’s longest: a weekly goal’s six weeks')
  const later = deriveLeveling({ ...state, now: new Date(2027, 2, 1, 12) })
  eq(later.stats.bestStreak, 42, 'months later, with nothing logged since')
  eq(later.earnedIds, leveling.earnedIds)
  eq(later.xp, leveling.xp, 'XP never depends on the clock (streaks feed badges only)')
})

check('the XP breakdown adds up to the total, biggest first', () => {
  const rows = Y.xpRows(leveling.sources)
  eq(Y.xpRowsTotal(rows), leveling.xp)
  eq(rows[0], { key: 'day', title: 'Logging', detail: '58 days, up to 40 XP each', xp: 2186, xpText: '2,186 XP' })
  eq(rows.find((r) => r.key === 'week').detail, '8 weeks with 4 days logged × 30 XP')
  eq(rows.find((r) => r.key === 'tracker').detail, 'The first 5 of 10 trackers × 20 XP', 'only the first five earn')
  eq(rows.find((r) => r.key === 'follow').detail, '3 people followed × 6 XP')
  ok(rows.every((r, i) => i === 0 || rows[i - 1].xp >= r.xp), 'sorted')
  eq(Y.xpRows([{ key: 'like', label: 'Likes given', count: 1, xp: 2, each: 2 }])[0].detail, '1 like given × 2 XP')
  eq(Y.xpRows([{ key: 'auto', count: 1, xp: 10 }])[0], { key: 'auto', title: 'From other apps', detail: '1 day logged for you, at half XP', xp: 10, xpText: '10 XP' })
  eq(Y.xpRows([{ key: 'milestone', count: 3, of: 7, xp: 90, each: 30 }])[0].detail, '3 of 7 steps finished × 30 XP', 'a day’s first three, whichever they were')
  eq(Y.xpRows([{ key: 'goal', count: 1, xp: 100, each: 100 }, { key: 'checkpoint', count: 2, of: 5, xp: 50, each: 25 }]).map((r) => [r.title, r.detail]), [['Goals reached', '1 goal × 100 XP'], ['Checkpoints reached', '2 of 5 checkpoints × 25 XP']])
  eq([Y.reachedCut([{ key: 'goal', count: 1 }, { key: 'like', count: 1, of: 3 }]), Y.reachedCut([{ key: 'checkpoint', count: 2, of: 5 }])], [false, true])
  eq(Y.XP_REACHED_NOTE, 'Goals, checkpoints and finished projects earn for one a month on each tracker, and 3 a month in all.')
  eq(Y.XP_DAY_NOTE, 'The first tracker you log in a day earns 20 XP, and the next three 10, 6 and 4.')
  eq(Y.xpRows([]), [])
})

check('the XP line for areas says area, never folder (D-27); the key stays folder', () => {
  const folders = (state.folders || []).length
  ok(folders === 2, `the fixture has two folders, Body and Home (${folders})`)
  const row = Y.xpRows(leveling.sources).find((r) => r.key === 'folder')
  eq(row, { key: 'folder', title: 'Areas', detail: '2 areas × 8 XP', xp: 16, xpText: '16 XP' })
  eq(leveling.sources.find((r) => r.key === 'folder').label, 'Areas', 'computeXp’s own label')
  eq(Y.xpRows([{ key: 'folder', label: 'Areas', count: 1, xp: 8, each: 8 }])[0].detail, '1 area × 8 XP')
  ok(!/folder/i.test(JSON.stringify(Y.xpRows(leveling.sources).map((r) => [r.title, r.detail]))), 'no XP line says folder')
})

check('XP never counts an area’s private part (space activity earns none)', () => {
  const PERSONAL = `at:space/${PREVIEW_DID}/app.ethogram.personal/self`
  const folder = state.folders[0]
  const part = {
    uri: `${PERSONAL}/${PREVIEW_DID}/app.ethogram.folderPart/${folder.rkey}`,
    rkey: folder.rkey,
    space: PERSONAL,
    value: { $type: 'app.ethogram.folderPart', folder: folder.uri, members: [...(folder.value?.members || []), `${PERSONAL}/${PREVIEW_DID}/app.ethogram.number/3pulse`], createdAt: '2026-10-01T09:00:00.000Z' },
  }
  const withPart = { ...state, folderParts: [part], now }
  eq(deriveStats(withPart).folders, deriveStats({ ...state, now }).folders, 'the folders count is the folders alone')
  eq(deriveStats(withPart).folders, state.folders.length)
  eq(deriveLeveling(withPart).xp, leveling.xp, 'the same XP with a part held')
  // A group owner's descriptor folder still counts, as it always did.
  const descriptor = { uri: `at:space/${PREVIEW_DID}/app.ethogram.group/3crew/${PREVIEW_DID}/app.ethogram.folder/3crew`, rkey: '3crew', space: `at:space/${PREVIEW_DID}/app.ethogram.group/3crew`, value: { name: 'Crew', members: [] } }
  eq(deriveStats({ ...state, folders: [...state.folders, descriptor], now }).folders, state.folders.length + 1, 'every folder record counts, a descriptor too')
  // With the descriptor: its own line, "Groups you named", and the Areas line counts only areas.
  const withDescriptor = { ...state, folders: [...state.folders, descriptor], now }
  const dStats = deriveStats(withDescriptor)
  eq(dStats.groupNames, 1, 'one group named')
  eq(dStats.folders, state.folders.length + 1, 'and the folders count holds it')
  const dLeveling = deriveLeveling(withDescriptor)
  eq(dLeveling.xp, leveling.xp + 8, 'a descriptor scores XP.folder, as it always did')
  const dRows = Y.xpRows(dLeveling.sources)
  eq(dRows.find((r) => r.key === 'folder')?.detail, '2 areas × 8 XP', 'the Areas line counts the areas alone')
  const g = dRows.find((r) => r.key === 'groupFolder')
  eq(g && { title: g.title, detail: g.detail, xp: g.xp }, { title: 'Groups you named', detail: '1 group named × 8 XP', xp: 8 }, 'the descriptor’s own line')
  eq(Y.xpRowsTotal(dRows), dLeveling.xp, 'the rows add up')
})

// ---------------------------------------------------------------- sign out
check('sign-out warns about changes still to sync', () => {
  eq(Y.signOutWarning(0), '')
  eq(Y.signOutWarning(1), 'One change hasn’t synced yet. It stays on this device and syncs the next time you sign in here.')
  eq(Y.signOutWarning(3), '3 changes haven’t synced yet. They stay on this device and sync the next time you sign in here.')
})

check('…and says which of them this device can’t keep', () => {
  eq(Y.signOutWarning(1, 1), 'One change hasn’t synced yet. This device can’t keep it, and signing back in won’t bring it back.')
  eq(Y.signOutWarning(3, 3), '3 changes haven’t synced yet. This device can’t keep them, and signing back in won’t bring them back.')
  eq(Y.signOutWarning(3, 1), '2 changes haven’t synced yet. They stay on this device and sync the next time you sign in here. This device can’t keep one more, and signing back in won’t bring it back.')
  eq(Y.signOutWarning(3, 2), 'One change hasn’t synced yet. It stays on this device and syncs the next time you sign in here. This device can’t keep 2 more, and signing back in won’t bring them back.')
  eq(Y.signOutWarning(0, 2), '', 'synced since')
  eq(Y.signOutWarning(1, 2), Y.signOutWarning(1, 1))
  eq(Y.signOutMessage(1, true, null, 1), `${Y.signOutWarning(1, 1)} ${Y.SIGN_OUT_DEVICE_LINE}`)
})

check('sign-out asks when it would lose this device\'s check-in settings', () => {
  ok(Y.hasDeviceCheckinSettings({ checkins: fx.device?.checkins || { evening: { times: ['20:30'] } }, later: {} }))
  ok(!Y.hasDeviceCheckinSettings({ checkins: {}, later: {} }))
  ok(!Y.hasDeviceCheckinSettings({ checkins: { evening: {} }, later: { evening: {} } }), 'empty entries are nothing to lose')
  ok(Y.hasDeviceCheckinSettings({ checkins: {}, later: { evening: { '2026-10-18': ['at://x'] } } }), 'Later alone counts')
  eq(Y.signOutMessage(0, false), '', 'nothing to lose: no question')
  eq(Y.signOutMessage(0, true), Y.SIGN_OUT_DEVICE_LINE)
  const timed = { checkins: { evening: { times: ['20:30'] } }, later: {} }
  ok(!Y.hasDeviceCheckinSettings(timed, true), 'times kept in the private space aren’t lost (D-50)')
  ok(Y.hasDeviceCheckinSettings({ ...timed, checkins: { evening: { times: ['20:30'], remind: true } } }, true), 'its reminders are this device’s')
  eq(Y.signOutMessage(0, true, null, 0, true), Y.SIGN_OUT_SYNCED_LINE)
  eq(Y.signOutMessage(1, true), `${Y.signOutWarning(1)} ${Y.SIGN_OUT_DEVICE_LINE}`)
  eq(Y.signOutMessage(2, false), Y.signOutWarning(2))
  eq(Y.signOutMessage(0, false, { did: 'did:plc:b', handle: 'mira.test' }), 'You’ll carry on as @mira.test.', 'another account signed in here: you carry on as it (P9.1)')
  eq(Y.signOutMessage(1, true, { did: 'did:plc:b', handle: 'mira.test' }), `${Y.signOutWarning(1)} ${Y.SIGN_OUT_DEVICE_LINE} You’ll carry on as @mira.test.`, 'after the rest')
})

// ---------------------------------------------------------------- names
check('You\'s head says each fact once', () => {
  eq(Y.youName({ displayName: 'Alex Rivera' }, { handle: 'alex.bsky.social' }), { name: 'Alex Rivera', showHandle: true })
  eq(Y.youName({}, { handle: 'alex.bsky.social', displayName: 'Alex B' }), { name: 'Alex B', showHandle: true }, 'the Bluesky name')
  eq(Y.youName(null, { handle: 'alex.bsky.social' }), { name: '@alex.bsky.social', showHandle: false }, 'no name: the handle once')
  eq(Y.youName(null, null), { name: 'You', showHandle: false })
})

check('a blocked account is named by what resolves, never "that account"', () => {
  const did = 'did:plc:preview7harness7blocked7two'
  eq(Y.blockedAccountWords(did, { displayName: 'Mira', handle: 'mira.bsky.social' }), { name: 'Mira', sub: '@mira.bsky.social', who: 'Mira', initials: undefined })
  eq(Y.blockedAccountWords(did, { handle: 'mira.bsky.social' }).who, '@mira.bsky.social')
  const bare = Y.blockedAccountWords(did, { did, handle: '', displayName: '' })
  eq(bare.who, Y.shortDid(did))
  eq(bare.name, bare.who)
  eq(bare.initials, 'PR', 'initials from the DID')
  ok(Y.blockedAccountWords('did:plc:aaaaaaaaaaaaaaaaaaaaaaaaone', null).who !== Y.blockedAccountWords('did:plc:aaaaaaaaaaaaaaaaaaaaaaaatwo', null).who, 'two unknown accounts read differently')
})

check('"Use it for all" says a sentence for every mode, never the label dropped in', () => {
  eq(Y.engagementAppliedWords('everyone', 10), 'Anyone can like and reply on all 10 trackers now.')
  eq(Y.engagementAppliedWords('following', 1), 'Only people you follow can like and reply on your tracker now.')
  eq(Y.engagementAppliedWords('nobody', 10), 'No one can like or reply on any of your 10 trackers now.')
  eq(Y.engagementAppliedWords('nobody', 1), 'No one can like or reply on your tracker now.')
  eq(Y.engagementAppliedWords('weird', 3), 'Anyone can like and reply on all 3 trackers now.', 'an unknown mode reads as the default')
  for (const m of ['everyone', 'followers', 'following', 'mutuals', 'nobody']) ok(!/\b(use|uses)\b/.test(Y.engagementAppliedWords(m, 2)), `no "now use ${m}": ${Y.engagementAppliedWords(m, 2)}`)
})

check('the XP note speaks only when the server has seen more (check-leveling has the totals)', () => {
  eq(Y.xpDifferenceWords(4160, 4160), '', 'agreeing totals say nothing')
  eq(Y.xpDifferenceWords(4172, 4160), '', 'a server that is behind isn’t counted')
  eq(Y.xpDifferenceWords(4160, 4260), 'This device counts 4,160 XP. Your total, 4,260 XP, comes from the server, which also sees what other people’s records add.')
})

check('agent access names how many trackers the instructions cover', () => {
  eq(Y.agentTrackersWords(7), 'They name the 7 trackers you log by hand.')
  eq(Y.agentTrackersWords(1), 'They name the one tracker you log by hand.')
  eq(Y.agentTrackersWords(0), '', 'none: no reading')
  eq(Y.agentSpaceWords(2), 'Your 2 trackers in a space aren’t in them, because what an agent logs is public.')
  eq(Y.agentSpaceWords(1), 'Your tracker in a space isn’t in them, because what an agent logs is public.')
  eq(Y.agentSpaceWords(0), '', 'none in a space: no line')
})

check('agent access never names a tracker in a space (its recipe writes public entries)', () => {
  const space = 'at:space/did:plc:x/app.ethogram.personal/self'
  const ts = [
    { substrate: 'number', uri: 'at://did:plc:x/app.ethogram.number/a', value: { name: 'Water' } },
    { substrate: 'number', uri: `${space}/did:plc:x/app.ethogram.number/b`, value: { name: 'Resting pulse' } },
    { substrate: 'list', uri: 'at://did:plc:x/app.ethogram.list/c', space, value: { name: 'Group notes' } },
  ]
  eq(AI.loggableTrackers(ts).map((t) => t.value.name).join(','), 'Water', 'only the public repo’s tracker')
  eq(AI.spaceTrackersLeftOut(ts).map((t) => t.value.name).join(','), 'Resting pulse,Group notes', 'the two left out for their space, so the sheet can say so')
  eq(AI.spaceTrackersLeftOut([{ ...ts[1], value: { ...ts[1].value, archivedAt: '2026-10-01' } }]).length, 0, 'an archived one would be left out anyway')
  const doc = AI.buildSkillFile({ handle: 'x.test', did: 'did:plc:x', trackers: ts })
  ok(doc.includes('Water') && !doc.includes('Resting pulse') && !doc.includes('Group notes') && !doc.includes('at:space/'), 'the file names neither of them nor any space URI')
})

check('"Use it for all" leaves trackers in a space out', () => {
  const ts = [{ uri: 'at://did:plc:x/app.ethogram.number/a' }, { uri: 'at:space/did:plc:x/app.ethogram.personal/self/did:plc:x/app.ethogram.number/b' }]
  eq(Y.engagementTargets(ts, (t) => t.uri.startsWith('at:space/')).length, 1)
  eq(Y.engagementTargets(null).length, 0)
})

check('a failed version check never says "latest"', () => {
  ok(/ready/.test(Y.updateCheckWords(true)))
  ok(/latest/.test(Y.updateCheckWords(false)))
  ok(/Couldn’t check/.test(Y.updateCheckWords(null)) && !/latest/.test(Y.updateCheckWords(null)))
  ok(!/everything/i.test(Y.YOUR_DATA_WORDS) && /replies/i.test(Y.YOUR_DATA_WORDS), 'Your data says what the file holds, and what it doesn\'t')
  ok(/check-ins, areas, challenges/.test(Y.YOUR_DATA_WORDS) && !/folder/i.test(Y.YOUR_DATA_WORDS), 'Your data says areas, never folders (D-27)')
})

// ---------------------------------------------------------------- units (D-24, D-25, P8.1)
// Each block pins whose units it reads in (utils/units.js#setUnitsViewer) and
// resets it after, as check-units does: unpinned, Node's own locale decides.
const pinUnits = (system, did = PREVIEW_DID) => U.setUnitsViewer({ system, did })
const unpinUnits = () => U.setUnitsViewer({ system: null, did: null })
const NUM = `at://${PREVIEW_DID}/app.ethogram.number`
const measuredRun = (extra = {}) => ({ substrate: 'number', uri: `${NUM}/run`, value: { name: 'Run', inputMethod: 'value', dimension: 'distance', unit: 'm', scale: 3, ...extra } })

check('the Units row: Metric or Imperial, the device’s region until the account chooses (D-24)', () => {
  eq(Y.unitsOf({ units: 'imperial' }), 'imperial')
  eq(Y.unitsOf({ units: 'metric' }), 'metric')
  eq(Y.unitsOf({}), U.systemFromPreference(undefined), 'not chosen: the device’s region')
  eq(Y.unitsOf(null), U.systemFromPreference(undefined), 'no record yet: the device’s region')
  eq(Y.unitsOf({ units: 'furlongs' }), U.systemFromPreference(undefined), 'a word it doesn’t know: the device’s region')
  ok(U.SYSTEMS.includes(Y.unitsOf(prefs)), `the fixture reads a system (${Y.unitsOf(prefs)})`)
  eq(Y.unitsWord('metric'), 'Metric')
  eq(Y.unitsWord('imperial'), 'Imperial')
  eq(Y.unitsWord('nonsense'), 'Metric')
  eq(Y.unitsChoices(), [
    { value: 'metric', title: 'Metric', description: 'km, kg, °C' },
    { value: 'imperial', title: 'Imperial', description: 'mi, lb, °F' },
  ])
  eq(Y.unitsChoices().map((c) => c.value), U.SYSTEMS, 'one choice per system, in its order')
  for (const c of Y.unitsChoices()) {
    const sys = c.value
    const shown = c.description.split(', ')
    eq(shown, [U.DIMENSIONS.distance[sys], U.DIMENSIONS.mass[sys], U.DIMENSIONS.temperature[sys]], `${c.title} names the units it reads in`)
  }
})

check('the Units row sits after Theme on You and Settings; its sheet writes through setUnits, and until chosen a press on the shown default writes it', () => {
  const src = readFileSync(new URL('../src/screens/settings/SettingsRows.jsx', import.meta.url), 'utf8')
  const at = (id) => src.indexOf(`{ id: '${id}', group:`)
  ok(at('theme') > 0 && at('theme') < at('units') && at('units') < at('keys'), 'between Theme and Keyboard shortcuts, in the same group')
  ok(/\{ id: 'units', group: 'device', title: 'Units', value: when\(unitsWord\(unitsOf\(p\)\)\), \.\.\.opens\('units'\) \}/.test(src), 'its value is blank until the first load, then Metric or Imperial')
  ok(/<UnitsSheet open=\{sheet === 'units'\} onClose=\{close\} preferences=\{p\} \/>/.test(src), 'the Units row opens its sheet')
  ok(/function UnitsSheet\(/.test(src) && /title="Units"\s+footer=/.test(src) && /<ChoiceGroup legend="Units" hideLegend value=\{shown\} onChange=\{\(v\) => setUnits\(v\)\}>/.test(src), 'the sheet: no description, no note; a choice writes')
  ok(/const chosen = options\.some\(\(o\) => o\.value === preferences\?\.units\)/.test(src) && /const pick = !chosen && o\.value === shown \? \(\) => setUnits\(o\.value\) : undefined/.test(src) && /onKeyUp=\{pick && \(\(e\) => e\.key === ' ' && pick\(\)\)\}/.test(src), 'until chosen, a press (a click or Space) on the shown default writes it; nothing else does')
})

check('Delete account is the last row of Your account, and on Settings alone', () => {
  const src = readFileSync(new URL('../src/screens/settings/SettingsRows.jsx', import.meta.url), 'utf8')
  const rows = [...src.matchAll(/^    (.*?)\{ id: '(\w+)', group: 'account', title: ([^,]+),(.*)$/gm)].map(([, before, id, title, rest]) => ({ before, id, title, rest }))
  eq(rows.map((r) => r.id), ['accounts', 'notifications', 'emailNews', 'emailNotify', 'blocked', 'moderation', 'hostedGroups', 'bskyGraph', 'data', 'agent', 'deleteAccount'], 'Your account')
  // Moderation (D-66): for a moderator alone. Settings' rows are on Settings alone (D-63).
  ok(/\n    staff\.moderator\n      \? \{ id: 'moderation', group: 'account', title: MOD_ROW,[^\n]*href: MODERATION_PATH \}\n      : null,/.test(src), 'the Moderation row is drawn for a moderator alone')
  const row = rows.at(-1)
  eq([row.before, row.title], ['', 'DELETE_WORDS.row'], 'always there')
  ok(/href: DELETE_ACCOUNT_PATH \},/.test(row.rest) && !/value|dialog/.test(row.rest), 'it opens its page, and says nothing more')
  const file = (p) => readFileSync(new URL(`../src/${p}`, import.meta.url), 'utf8')
  // You is your profile (D-63): it draws no settings row, and leads to Settings.
  const you = file('screens/you/You.jsx')
  ok(!/SettingsRows|settings\//.test(you.replace(/^\s*(\/\/|\*).*$/gm, '')), 'You draws no settings rows')
  ok(/href=\{SETTINGS_PATH\}/.test(you) && /<SettingsRows \/>/.test(file('screens/settings/Settings.jsx')), 'You leads to Settings, which has them all')
  const { DELETE_ACCOUNT_PATH } = AD_NAV
  eq([AD.DELETE_WORDS.row, DELETE_ACCOUNT_PATH, B.backParent('settings', '/settings')?.path ?? '/settings'], ['Delete account', '/settings/delete-account', '/settings'], 'its name, its address, and the way back')
})

check('the app says it is a beta beside its name and in About, never in the name (spec §7)', () => {
  if (APP.APP_STAGE) {
    eq(APP.APP_STAGE_LINE, `${APP.APP_NAME} is in beta, and parts of it may change.`, 'About’s line')
    for (const words of [APP.APP_NAME, APP.APP_SHORT_NAME, APP.APP_TAGLINE, APP.APP_DESCRIPTION]) eq(/beta/i.test(words), false, `not in "${words}"`)
  } else {
    eq(APP.APP_STAGE_LINE, '', 'no stage, no line')
  }
})

check('the policy says what deleting does (account-deletion.md §15.1), and links the page', () => {
  const all = (doc) => doc.flatMap(([, x]) => x).join('\n')
  const privacy = all(LG.PRIVACY)
  const terms = all(LG.TERMS)
  eq(LG.CONTACT_EMAIL, APP.CONTACT_EMAIL, 'one address')
  // What the app, the backend and sql/028 do: live since 2026-12-27.
  const kept = [
    'you can delete a tracker, an entry, or your {app} data as a whole (Settings, under [[Delete account|/settings/delete-account]]). Copies other services already made may remain.',
    'Deleting your {app} data deletes the reports you sent, but not those others sent about you.',
    'Deleting your {app} data clears that account from the device you do it on, and from your other devices the next time they connect while signed in. On a device you’ve signed out of, forget the account in Accounts.',
    'Delete your {app} data in Settings, under [[Delete account|/settings/delete-account]]: your records, what our server keeps under your account, and the copy on your device. The same page opens your account host’s own, where you can delete the whole account.',
    'Ask us what we hold about you, or to delete any one thing we keep, through the [[Contact page|/contact]].',
    'When you delete your {app} data we take your account ID off them, and keep a mark that they ended for a year, so your other devices can clear themselves.',
    'Those you sent go when you delete your {app} data.',
  ]
  // What only the consumer does, at its longest (account-deletion.md §15.1):
  // these go out with it, so all of them are there or none is.
  const consumers = [
    // a step's hour, then the day's sweep (trackerapp_sweep_sessions)
    'Sign-in steps in progress are deleted within about a day.',
    'or the account itself is deleted, deactivated, suspended or taken down, we remove our copy once the network tells us, or within about six weeks if your account host stops answering us and the network has nothing new from your account.',
    'When you delete a record or your account, we remove our copy once the network tells us.',
    'we delete what our server keeps under it, within about two weeks.',
    'and delete the rest after 90 days.',
  ]
  const said = /within about a day|six weeks|two weeks|90 days|taken down|a record or your account/.test(privacy)
  for (const line of said ? [...kept, ...consumers] : kept)
    ok(privacy.includes(line), `the policy lost “${line.slice(0, 60)}…”`)
  ok(terms.includes('sign out, or delete your data in Settings under Delete account. Support bought through the App Store or Patreon goes on until you cancel it there.'), 'the terms')
  eq((privacy.match(/\/settings\/delete-account/g) || []).length, 2, 'the page is linked twice')
  ok(!/you can ask us to delete one you sent/.test(privacy), 'nothing it does itself is still by asking')
})

check('cleanMeasure: a measure only where it measures (P8.1 rule 3)', () => {
  const water = { name: 'Water', inputMethod: 'counter', unit: 'glasses', scale: 0 }
  ok(M.cleanMeasure('number', water) === water, 'a free-text counter: the same object')
  const sleep = { name: 'Sleep', inputMethod: 'value', unit: 'hrs', scale: 1 }
  ok(M.cleanMeasure('number', sleep) === sleep, 'a free-text amount: the same object')
  const run = measuredRun().value
  ok(M.cleanMeasure('number', run) === run, 'a clean measure: the same object')
  const pool = { ...run, unitOverride: 'yd' }
  ok(M.cleanMeasure('number', pool) === pool, 'a pin of its own dimension stays')
  ok(M.cleanMeasure('number', { dimension: 'distance', unit: 'm', scale: 3 }).dimension === 'distance', 'no input method (a seed, a paste) still measures')
  eq(M.cleanMeasure('number', { ...run, unit: 'km', scale: 2 }), run, 'the base unit and scale are forced')
  const bad = { ...run, unitOverride: 'kg' }
  eq(M.cleanMeasure('number', bad), run, 'a pin from another dimension is dropped')
  ok(bad.unitOverride === 'kg', 'the input is never changed')
  eq(M.cleanMeasure('number', { ...run, inputMethod: 'counter', unitOverride: 'mi' }), { name: 'Run', inputMethod: 'counter', unit: 'm', scale: 3 }, 'a counter drops both keys')
  for (const input of ['toggle', 'rating']) ok(!('dimension' in M.cleanMeasure('number', { ...run, inputMethod: input })), `a ${input} never measures`)
  const connected = M.cleanMeasure('number', { ...run, unitOverride: 'mi', connection: { collection: 'app.bsky.feed.post', metric: 'count' } })
  ok(!('dimension' in connected) && !('unitOverride' in connected) && connected.connection.collection === 'app.bsky.feed.post', 'a connection drops both and keeps the connection')
  eq(M.cleanMeasure('number', { inputMethod: 'value', dimension: 'parsecs', unitOverride: 'pc', unit: 'pc', scale: 0 }), { inputMethod: 'value', unit: 'pc', scale: 0 }, 'an unknown dimension drops both')

  // How precise (D-54): a measured figure's, for a unit of what it measures.
  const whole = { ...run, precision: { unit: 'mi', places: 0 } }
  ok(M.cleanMeasure('number', whole) === whole, 'how precise it is read stays')
  for (const precision of [{ unit: 'fl oz', places: 0 }, { unit: 'mi', places: 9 }, { unit: 'mi', places: 0.5 }, 0]) eq(M.cleanMeasure('number', { ...run, precision }), run, `${JSON.stringify(precision)} says nothing about a distance`)
  for (const v of [{ ...whole, inputMethod: 'counter' }, { ...whole, connection: { collection: 'app.bsky.feed.post', metric: 'count' } }, { ...sleep, precision: whole.precision }]) ok(!('precision' in M.cleanMeasure('number', v)), 'nor anything about what measures nothing')
  const col = M.cleanMeasure('dataset', { inputMethod: 'form', fields: [{ key: 'w', type: 'number', dimension: 'mass', unit: 'g', scale: 1, precision: { unit: 'kg', places: 0 } }, { key: 'n', type: 'number', precision: { unit: 'kg', places: 0 } }], rollups: [{ key: 'v', expr: 'w * n', dimension: 'mass', precision: { unit: 'kg', places: 0 } }] })
  eq([col.fields[0].precision, 'precision' in col.fields[1], 'precision' in col.rollups[0]], [{ unit: 'kg', places: 0 }, false, false], 'a measured column keeps it; a plain one and a total have none')

  const lift = {
    name: 'Lift',
    inputMethod: 'form',
    fields: [
      { key: 'exercise', type: 'text' },
      { key: 'weight', type: 'number', dimension: 'mass', unit: 'kg', scale: 2, unitOverride: 'lb' },
      { key: 'reps', type: 'number', unit: 'reps', scale: 0 },
      { key: 'time', type: 'duration', dimension: 'distance', unitOverride: 'km' },
      { key: 'load', dimension: 'mass', unit: 'g', scale: 1 },
    ],
    rollups: [
      { key: 'volume', expr: 'reps * weight', dimension: 'mass', unitOverride: 'lb' },
      { key: 'odd', expr: 'reps', dimension: 'parsecs' },
      { key: 'sets', expr: 'reps' },
    ],
  }
  const c = M.cleanMeasure('dataset', lift)
  eq(c.fields[1], { key: 'weight', type: 'number', dimension: 'mass', unit: 'g', scale: 1, unitOverride: 'lb' }, 'a number column: base unit and scale, its pin kept')
  ok(c.fields[0] === lift.fields[0] && c.fields[2] === lift.fields[2], 'free-text columns untouched')
  eq(c.fields[3], { key: 'time', type: 'duration' }, 'a duration column never measures')
  ok(c.fields[4] === lift.fields[4], 'a column with no type is a number column')
  eq(c.rollups, [{ key: 'volume', expr: 'reps * weight', dimension: 'mass' }, { key: 'odd', expr: 'reps' }, { key: 'sets', expr: 'reps' }], 'a rollup never pins, and only a known dimension stays')
  ok(c.rollups[2] === lift.rollups[2], 'an untouched rollup is the same object')
  const plain = { name: 'Lift', inputMethod: 'form', fields: [{ key: 'reps', type: 'number', unit: 'reps', scale: 0 }], rollups: [{ key: 'sets', expr: 'reps' }] }
  ok(M.cleanMeasure('dataset', plain) === plain, 'a free-text form: the same object')
  eq(M.cleanMeasure('dataset', { ...plain, dimension: 'mass' }), plain, 'a form measures by its columns, never at the top')

  const darts = { name: 'Darts', roundFields: [{ key: 'points', type: 'number', dimension: 'mass', unitOverride: 'lb' }, { key: 'darts', type: 'number' }] }
  const g = M.cleanMeasure('game', darts)
  eq(g.roundFields, [{ key: 'points', type: 'number' }, { key: 'darts', type: 'number' }], 'a game’s round columns never measure')
  ok(g.roundFields[1] === darts.roundFields[1], '…and the untouched one is the same object')
  for (const sub of ['time', 'list', 'project']) {
    const v = { name: 'X', unit: 'min' }
    ok(M.cleanMeasure(sub, v) === v, `${sub}: nothing to drop, the same object`)
    eq(M.cleanMeasure(sub, { ...v, dimension: 'distance', unitOverride: 'mi' }), v, `${sub}: never measures`)
  }
  ok(M.cleanMeasure(undefined, run) === run && M.cleanMeasure('number', null) === null, 'no substrate or no record: as given')
})

check('a guardrail says a measured bound in the reader’s unit; the bound stays a stored base integer', () => {
  const run = measuredRun({ entry: { min: 2000000, max: 50000000 } })
  const e = run.value.entry
  try {
    pinUnits('metric')
    eq(G.checkGuardrail(e, 1000000, 3, 'm', run), { ok: false, message: 'Below the minimum of 2 km' })
    eq(G.checkGuardrail(e, 60000000, 3, 'm', run), { ok: false, message: 'Over the daily cap of 50 km' })
    eq(G.checkGuardrail(e, 2000000, 3, 'm', run), { ok: true }, 'exactly the minimum passes: compared on stored integers')
    eq(G.checkGuardrail(e, 50000000, 3, 'm', run), { ok: true }, 'exactly the cap passes')
    pinUnits('imperial')
    eq(G.checkGuardrail(e, 1000000, 3, 'm', run), { ok: false, message: 'Below the minimum of 1.24 mi' })
    eq(G.checkGuardrail(e, 60000000, 3, 'm', run), { ok: false, message: 'Over the daily cap of 31.07 mi' })
    const pool = measuredRun({ unitOverride: 'yd', entry: { max: 1508760 } })
    eq(G.checkGuardrail(pool.value.entry, 2000000, 3, 'm', pool), { ok: false, message: 'Over the daily cap of 1,650 yd' }, 'the owner reads their pin')
    // Free text is word for word what it was, with or without the tracker.
    const sleep = { uri: `${NUM}/sleep`, value: { name: 'Sleep', inputMethod: 'value', unit: 'hrs', scale: 1, entry: { min: 40, max: 120 } } }
    for (const t of [undefined, null, sleep]) {
      eq(G.checkGuardrail(sleep.value.entry, 130, 1, 'hrs', t), { ok: false, message: 'Over the daily cap of 12 hrs' })
      eq(G.checkGuardrail(sleep.value.entry, 30, 1, 'hrs', t), { ok: false, message: 'Below the minimum of 4 hrs' })
      eq(G.checkGuardrail({ max: 5 }, 6, 0, '', t), { ok: false, message: 'Over the daily cap of 5' }, 'no unit, no trailing space')
    }
    eq(G.checkGuardrail(null, 99, 0, '', run), { ok: true })
  } finally {
    unpinUnits()
  }
})

check('a measured tracker’s CSV is in the exporter’s units, the unit in each head (D-25)', () => {
  const entries = [
    { value: { date: '2026-10-15', value: 5230000, note: 'easy, 5k' } },
    { value: { date: '2026-10-16', value: 10000000, auto: false } },
  ]
  try {
    pinUnits('metric')
    let lines = trackerCsv(measuredRun(), entries).split('\n')
    eq(lines[0], 'date,value (km),unit,note,auto,backfill')
    eq(lines[1], '2026-10-15,5.23,km,"easy, 5k",,', 'metres become km, the note as written')
    eq(lines[2], '2026-10-16,10,km,,,', 'no padding to the screen’s places')
    pinUnits('imperial')
    lines = trackerCsv(measuredRun(), entries).split('\n')
    eq(lines[0], 'date,value (mi),unit,note,auto,backfill')
    eq(lines[1], '2026-10-15,3.2497713354,mi,"easy, 5k",,', 'miles, at full precision less float noise')
    pinUnits('metric')
    lines = trackerCsv(measuredRun({ unitOverride: 'yd' }), entries).split('\n')
    eq(lines[0], 'date,value (yd),unit,note,auto,backfill', 'the exporter owns it: their pin')
    eq(lines[1], '2026-10-15,5719.59755031,yd,"easy, 5k",,')
    // Free text: as stored, the head as it was.
    eq(trackerCsv({ substrate: 'number', uri: `${NUM}/w`, value: { name: 'Run', scale: 1, unit: 'km' } }, [{ value: { date: '2026-10-15', value: 80 } }]), 'date,value,unit,note,auto,backfill\n2026-10-15,8,km,,,')
    // A note stays text: nothing a spreadsheet would run, no row cut short.
    const cell = (note, value = 1) => trackerCsv({ substrate: 'number', uri: `${NUM}/w`, value: { name: 'Mood', scale: 0 } }, [{ value: { date: '2026-10-15', value, note } }]).slice('date,value,unit,note,auto,backfill\n2026-10-15,'.length)
    eq(cell('=1+1'), "1,,'=1+1,,", 'a formula is made text')
    eq(['+1 to that', '-ish', '@home', '\ttab', '＝1'].map((s) => cell(s)), ["1,,'+1 to that,,", "1,,'-ish,,", "1,,'@home,,", "1,,'\ttab,,", "1,,'＝1,,"], 'whatever would open one')
    eq(cell('=HYPERLINK("http://x","y")'), `1,,"'=HYPERLINK(""http://x"",""y"")",,`, 'and quoted as any cell is')
    eq([cell('-5'), cell('+4.5'), cell('fine', -3)], ['1,,-5,,', '1,,+4.5,,', '-3,,fine,,'], 'a number is left alone')
    eq(cell('one\rtwo'), '1,,"one\rtwo",,', 'a lone carriage return is quoted')

    const lift = {
      substrate: 'dataset',
      uri: `at://${PREVIEW_DID}/app.ethogram.dataset/lift`,
      value: {
        name: 'Lift',
        inputMethod: 'form',
        fields: [
          { key: 'exercise', type: 'text' },
          { key: 'reps', type: 'number', unit: 'reps', scale: 0 },
          { key: 'weight', type: 'number', dimension: 'mass', unit: 'g', scale: 1 },
        ],
      },
    }
    const rows = [{ value: { date: '2026-10-17', createdAt: '2026-10-17T07:30:00.000Z', fields: [{ key: 'exercise', text: 'Squat' }, { key: 'reps', value: 5 }, { key: 'weight', value: 1005000 }] } }]
    pinUnits('metric')
    lines = trackerCsv(lift, rows).split('\n')
    eq(lines[0], 'date,time,exercise,reps,weight (kg),note', 'a measured column names its unit')
    eq(lines[1], '2026-10-17,08:30:00,Squat,5,100.5,')
    pinUnits('imperial')
    lines = trackerCsv(lift, rows).split('\n')
    eq(lines[0], 'date,time,exercise,reps,weight (lb),note')
    eq(lines[1], '2026-10-17,08:30:00,Squat,5,221.564573496,')
  } finally {
    unpinUnits()
  }
})

check('agent access says what a measured tracker or column stores, from utils/units.js', () => {
  const did = 'did:plc:x'
  const T = (substrate, rkey, value) => ({ substrate, uri: `at://${did}/app.ethogram.${substrate}/${rkey}`, value })
  const ts = [
    T('number', 'run', { name: 'Run', inputMethod: 'value', dimension: 'distance', unit: 'm', scale: 3 }),
    T('number', 'swim', { name: 'Swim', inputMethod: 'value', dimension: 'distance', unit: 'm', scale: 3, unitOverride: 'yd' }),
    T('number', 'temp', { name: 'Temperature', inputMethod: 'value', dimension: 'temperature', unit: '°C', scale: 2 }),
    T('number', 'water', { name: 'Water', inputMethod: 'value', unit: 'glasses', scale: 1 }),
    T('number', 'cups', { name: 'Cups', inputMethod: 'counter', unit: 'cups' }),
    T('dataset', 'lift', { name: 'Lift', inputMethod: 'form', fields: [{ key: 'exercise', type: 'text' }, { key: 'weight', type: 'number', dimension: 'mass', unit: 'g', scale: 1 }, { key: 'reps', type: 'number' }] }),
    T('dataset', 'notes', { name: 'Notes', inputMethod: 'form', fields: [{ key: 'reps', type: 'number' }] }),
  ]
  const row = (doc, name) => doc.split('\n').find((l) => l.startsWith(`| ${name} |`)) || ''
  try {
    pinUnits('imperial', did)
    const doc = AI.buildAgentInstructions({ handle: 'x.test', did, trackers: ts })
    const run = row(doc, 'Run')
    ok(/measures distance: `value` = round\(m × 1000\), metres \(`m`\) at scale 3/.test(run), `Run says what it stores: ${run}`)
    ok(run.includes('1 km = 1000 m, 1 mi = 1609.344 m, 1 yd = 0.9144 m'), 'each unit it takes, with its factor')
    ok(run.includes('e.g. 2.5 mi → 4023360'), 'an example in the unit the owner reads')
    ok(/ask which/.test(run) && !/unitOverride/.test(run), 'ask for a missing unit; no pin to mention')
    const swim = row(doc, 'Swim')
    ok(swim.includes('e.g. 2.5 yd → 2286') && swim.includes('`unitOverride` (yd) is only how I read it, never what is stored'), `a pin is how I read it, never what is stored: ${swim}`)
    ok(row(doc, 'Temperature').includes('°C = (°F − 32) ÷ 1.8'), 'temperature is affine')
    eq(row(doc, 'Water'), '| Water | number | value | `at://did:plc:x/app.ethogram.number/water` | scaled integer = round(value × 10) (scale 1, unit glasses; e.g. 2.5 glasses → 25) |', 'a free-text amount keeps today’s sentence')
    eq(row(doc, 'Cups').split(' | ').at(-1), "the day's count — a non-negative integer (e.g. 1, 2, 3…); `0` clears it (scale 0) |", 'a counter keeps today’s sentence')
    const lift = row(doc, 'Lift')
    ok(lift.includes('`weight` measures weight: grams (`g`) at scale 1, e.g. 2.5 lb → 11340') && !lift.includes('`reps` measures'), `the measured column is named: ${lift}`)
    eq(row(doc, 'Notes').split(' | ').at(-1), 'append a row (TID rkey); **omit `value`** — the data goes in `fields[]`; see the dataset section |', 'a free-text form keeps today’s sentence')
    ok(doc.includes('### Measured trackers and columns'), 'the measured paragraph')
    ok(doc.includes('`distance` and `elevation`: `m` at scale 3') && doc.includes('`length`: `m` at scale 4') && doc.includes('`mass`: `g` at scale 1') && doc.includes('`temperature`: `°C` at scale 2') && doc.includes('`speed`: `m/s` at scale 3'), 'every base and scale')
    for (const id of U.DIMENSION_ORDER) for (const u of U.DIMENSIONS[id].units) if (u !== U.DIMENSIONS[id].base) ok(doc.includes(`${u} `), `the paragraph converts ${u}`)
    ok(doc.includes('"value": 1005 }') && !doc.includes('1005000'), 'the example row stays a free-text one: nothing there claims a column measures')
    ok(doc.includes('(the example above has none). On Lift, `weight` measures weight: grams (`g`) at scale 1, e.g. 2.5 lb → 11340'), 'the dataset section names the account’s own measured column')
    // How precise (D-54): an agent rounds as the app's own fields do, and hears of it only where it was chosen.
    ok(!doc.includes('Round what I say'), 'nothing about rounding where nobody chose')
    const sips = T('number', 'sips', { name: 'Sips', inputMethod: 'value', dimension: 'volume', unit: 'ml', scale: 1, precision: { unit: 'fl oz', places: 0 } })
    const bar = T('dataset', 'bar', { name: 'Bar', inputMethod: 'form', fields: [{ key: 'weight', type: 'number', dimension: 'mass', unit: 'g', scale: 1, precision: { unit: 'lb', places: 1 } }] })
    const kept = AI.buildAgentInstructions({ did, trackers: [sips, bar] })
    ok(row(kept, 'Sips').includes('Round what I say to a whole fl oz first. If a figure') && row(kept, 'Bar').includes('Round what I say to one decimal of a lb first'), `to a whole fl oz, to a tenth of a lb: ${row(kept, 'Sips')}`)
    const free = AI.buildAgentInstructions({ did, trackers: ts.filter((t) => ['Water', 'Notes'].includes(t.value.name)) })
    ok(free.includes('  toggle is 1/0).\n- `text` columns') && !free.includes('the example above has none'), 'with no measured column the dataset section reads as before')
    pinUnits('metric', did)
    ok(row(AI.buildAgentInstructions({ did, trackers: ts }), 'Run').includes('e.g. 2.5 km → 2500000'), 'on metric the example is in km')
    ok(row(AI.buildAgentInstructions({ did, trackers: ts }), 'Swim').includes('e.g. 2.5 yd → 2286'), 'the owner’s pin wins on any system')
  } finally {
    unpinUnits()
  }
})

check('agent access: a day written again keeps its note, and a photo goes up without its place', () => {
  const doc = AI.buildAgentInstructions({ did: 'did:plc:x', trackers: [] }).replace(/\s+/g, ' ')
  ok(doc.includes('Writing a day again replaces its **whole record**: `getRecord` it first, and keep its `note` unless I give you a new one. Pass the `cid` you read as `swapRecord`: a write refused with `InvalidSwap` met a change made since, so read the day again.'), 'the day’s note')
  ok(doc.includes('Before you upload a picture, here or on a dataset row, take out of the file where it was taken (its EXIF location): anyone can download it.'), 'where a picture was taken')
})

// ---------------------------------------------------------------- private fields (D-26, P8.3)
// Ride, a public form with a private Heart rate (its values in the personal
// space's part) and an off-your-profile Calories (still in the public entry).
const PDID = 'did:plc:x'
const PERSONAL = `at:space/${PDID}/app.ethogram.personal/self`
const rideOf = (vis = true) => ({
  substrate: 'dataset',
  uri: `at://${PDID}/app.ethogram.dataset/ride`,
  value: {
    $type: 'app.ethogram.dataset',
    name: 'Ride',
    inputMethod: 'form',
    visibility: 'public',
    fields: [
      { key: 'distance', label: 'Distance', type: 'number', dimension: 'distance', unit: 'm', scale: 3 },
      { key: 'moving', label: 'Moving time', type: 'duration', unit: 'min', scale: 0 },
      { key: 'hr', label: 'Heart rate', type: 'number', unit: 'bpm', scale: 0, ...(vis ? { visibility: 'private' } : {}) },
      { key: 'calories', label: 'Calories', type: 'number', unit: 'kcal', scale: 0, ...(vis ? { visibility: 'unlisted' } : {}) },
    ],
  },
})
// One ride as the store holds it: the public entry, its part, and the two joined.
const RIDE_RKEY = '3m4ridexample'
const rideEntry = {
  uri: `at://${PDID}/app.ethogram.entry/${RIDE_RKEY}`,
  rkey: RIDE_RKEY,
  value: {
    $type: 'app.ethogram.entry',
    tracker: rideOf().uri,
    trackerKind: 'dataset',
    date: '2026-10-17',
    fields: [
      { key: 'distance', value: 24300000 },
      { key: 'moving', value: 62 },
      { key: 'calories', value: 610 },
    ],
    visibility: 'public',
    createdAt: '2026-10-17T07:30:00.000Z',
  },
}
const ridePartValue = FP.partFor(rideEntry, [{ key: 'hr', value: 148 }], { did: PDID, trackerUri: rideOf().uri, now: new Date('2026-10-17T07:30:00.000Z') })
const ridePart = { uri: FP.partRecordUri(PERSONAL, PDID, RIDE_RKEY), rkey: RIDE_RKEY, space: PERSONAL, value: ridePartValue }
const rideJoined = FP.joinPart(rideEntry, ridePart, rideOf())

check('Your data waits for the private parts, or says what it leaves out (D-26)', () => {
  const st = (entries) => ({ trackers: [rideOf()], entriesByTracker: { [rideOf().uri]: entries } })
  const loading = accountPartsHold(st([rideEntry]), { read: false, reachable: true })
  eq(loading, { hold: 'loading', names: ['Ride’s Heart rate'] }, 'parts not read: the file waits')
  eq(accountExportNote(loading), 'The file waits for Ride’s Heart rate: it’s kept in your private space, which hasn’t loaded yet.')
  const off = accountPartsHold(st([rideEntry]), { read: false, reachable: false })
  eq(accountExportNote(off), 'The file won’t have Ride’s Heart rate: it’s kept in your private space, which isn’t available here.', 'can’t be read here: downloads without it')
  eq(accountPartsHold(st([rideEntry]), { read: true, reachable: true }), null, 'read whole this session: nothing waits')
  eq(accountPartsHold(st([rideJoined]), { read: false, reachable: true }), null, 'a row joined with its part (the snapshot’s): nothing waits')
  eq(accountPartsHold(st([]), { read: false, reachable: true }), null, 'nothing logged: nothing waits')
  eq(accountPartsHold({ trackers: [rideOf(false)], entriesByTracker: { [rideOf().uri]: [rideEntry] } }, { read: false, reachable: true }), null, 'no private column: nothing waits')
  eq(accountPartsHold({ trackers: [{ ...rideOf(), space: PERSONAL }], entriesByTracker: { [rideOf().uri]: [rideEntry] } }, { read: false, reachable: true }), null, 'a tracker in a space: whole already')
  eq(accountPartsHold(state, { read: false, reachable: true }), null, 'the default fixture: nothing waits')
  const many = { hold: 'loading', names: ['A’s a', 'B’s b', 'C’s c', 'D’s d'] }
  eq(accountExportNote(many), 'The file waits for four columns: they’re kept in your private space, which hasn’t loaded yet.', 'more than three: counted')
  eq(accountExportNote(null), '')
  for (const t of [accountExportNote(loading), accountExportNote(off)]) ok(!/—/.test(t) && !/encrypt/i.test(t), 'no em dash, never "encrypted"')
})

check('agent access leaves a private column out, and says so (D-26)', () => {
  const T = (substrate, rkey, value) => ({ substrate, uri: `at://${PDID}/app.ethogram.${substrate}/${rkey}`, value })
  const lift = T('dataset', 'lift', { name: 'Lift', inputMethod: 'form', fields: [{ key: 'exercise', type: 'text' }, { key: 'reps', type: 'number' }] })
  const water = T('number', 'water', { name: 'Water', inputMethod: 'value', unit: 'glasses', scale: 1 })
  const row = (doc, name) => doc.split('\n').find((l) => l.startsWith(`| ${name} |`)) || ''
  const ts = [rideOf(), lift, water]
  const plain = [rideOf(false), lift, water]
  eq(AI.privateColumns(rideOf()), ['hr'], 'Ride’s private column')
  eq(AI.privateColumns(rideOf(false)), [], 'no visibility: none')
  eq(AI.privateColumns(water), [], 'a number tracker has no columns to hide')
  eq(AI.privateColumns({ ...rideOf(), space: PERSONAL }), [], 'a tracker in a space has no per-column privacy (and is never named)')
  try {
    pinUnits('metric', PDID)
    const doc = AI.buildAgentInstructions({ handle: 'x.test', did: PDID, trackers: ts })
    const ride = row(doc, 'Ride')
    ok(ride.endsWith('; `hr` is private: leave it out (the app keeps its values in my private space) |'), `Ride’s row names hr as private: ${ride}`)
    ok(ride.includes('`distance` measures distance'), 'beside its measured column')
    ok(!ride.includes('calories'), 'an off-your-profile column is logged as usual: the row doesn’t name it')
    eq(row(doc, 'Lift').split(' | ').at(-1), 'append a row (TID rkey); **omit `value`** — the data goes in `fields[]`; see the dataset section |', 'a form with no private column keeps today’s sentence')
    ok(doc.includes('- `choice` columns → `choice` (one of the field\'s `vocabulary`).\n- A column whose `visibility` is `private` keeps its values in my private\n  space, apart from the entry: **never write it into an entry** (entries are\n  public). Leave it out of `fields`. On Ride, `hr` is private.\n  An `unlisted` column is written as usual (its values are still public data).\n'), 'the dataset section names Ride’s hr, and an unlisted column is written as usual')
    ok(doc.includes('- **A private column** (one whose `visibility` is `private`, like\n  `hr` on Ride): its values aren\'t in `value.fields`. The app\n  keeps them in my private space'), 'Reading my data says its values aren’t in the entry')
    const skill = AI.buildSkillFile({ handle: 'x.test', did: PDID, trackers: ts })
    for (const d of [doc, skill]) ok(!d.includes('space/did:') && !d.includes('entryPart') && !d.includes('app.ethogram.personal'), 'no space URI, no part, no part collection: an agent never writes one')
    // An account with no private column: today's document, byte for byte.
    const before = AI.buildAgentInstructions({ handle: 'x.test', did: PDID, trackers: plain })
    ok(!/private/i.test(before), 'without a private column the document never says private')
    const unlistedOnly = { ...rideOf(), value: { ...rideOf().value, fields: rideOf().value.fields.map((f) => (f.visibility === 'private' ? { ...f, visibility: 'unlisted' } : f)) } }
    eq(AI.buildAgentInstructions({ handle: 'x.test', did: PDID, trackers: [unlistedOnly, lift, water] }), before, 'off-your-profile columns alone change nothing')
    const stripped = doc
      .replace('; `hr` is private: leave it out (the app keeps its values in my private space)', '')
      .replace(/\n- A column whose `visibility` is `private`[\s\S]*?\(its values are still public data\)\./, '')
      .replace(/\n- \*\*A private column\*\*[\s\S]*?which these reads don't reach\./, '')
    eq(stripped, before, 'the three gated lines are the only difference')
    // Two private columns read in the plural; the section names the first.
    const two = { ...rideOf(), value: { ...rideOf().value, fields: [...rideOf().value.fields, { key: 'spo2', label: 'SpO2', type: 'number', visibility: 'private' }] } }
    const doc2 = AI.buildAgentInstructions({ did: PDID, trackers: [two] })
    ok(row(doc2, 'Ride').endsWith('; `hr` and `spo2` are private: leave them out (the app keeps their values in my private space) |'), 'two private columns, in the plural')
    ok(doc2.includes('On Ride, `hr` is private.'), 'the section’s example is the first')
  } finally {
    unpinUnits()
  }
  // The harness's private-fields variant, once it exists: its Ride row names its private columns.
  if (FIXTURE_VARIANTS.includes('private-fields')) {
    const fx2 = buildFixture(PREVIEW_DID, now, { variant: 'metrics,private-fields' })
    const doc = AI.buildSkillFile({ handle: 'alex.test', did: PREVIEW_DID, trackers: fx2.snapshot.trackers })
    const forms = AI.loggableTrackers(fx2.snapshot.trackers).filter((t) => AI.privateColumns(t).length)
    ok(forms.length > 0, 'the variant has a form with a private column')
    for (const t of forms) ok(row(doc, t.value.name).includes(`\`${AI.privateColumns(t)[0]}\``) && row(doc, t.value.name).includes('private: leave'), `${t.value.name}’s row names its private column`)
    ok(!doc.includes('space/did:'), 'the fixture’s document has no space URI')
  }
})

// Workouts (D-28, P8.5): a form with entryMode workout and a sport, its
// columns the known workout fields.
const workoutOf = (rkey, sport, extra = {}) => ({
  substrate: 'dataset',
  uri: `at://${PDID}/app.ethogram.dataset/${rkey}`,
  value: { name: W.getSport(sport)?.name || 'Workout', inputMethod: 'form', entryMode: 'workout', ...(sport ? { sport } : {}), fields: W.workoutColumns(sport || 'run'), metrics: W.defaultMetrics(sport), visibility: 'public', ...extra },
})
// The same tracker as a plain form: no mode, no sport.
const asForm = (t) => {
  const { entryMode: _m, sport: _s, ...value } = t.value
  return { ...t, value }
}

check('agent access names a workout’s sport and its moving seconds, only for a workout (D-28)', () => {
  const lift = { substrate: 'dataset', uri: `at://${PDID}/app.ethogram.dataset/lift`, value: { name: 'Lift', inputMethod: 'form', fields: [{ key: 'exercise', type: 'text' }, { key: 'reps', type: 'number' }] } }
  const water = { substrate: 'number', uri: `at://${PDID}/app.ethogram.number/water`, value: { name: 'Water', inputMethod: 'value', unit: 'glasses', scale: 1 } }
  const row = (doc, name) => doc.split('\n').find((l) => l.startsWith(`| ${name} |`)) || ''
  const clause = (sport) => `; a ${sport} workout (\`entryMode\` workout, \`sport\` ${sport}): \`moving\` is moving time in whole seconds (scale 0)`
  const running = workoutOf('run', 'run')
  const swim = workoutOf('swim', 'swim', { name: 'Pool swims' })
  try {
    pinUnits('metric', PDID)
    const doc = AI.buildAgentInstructions({ handle: 'x.test', did: PDID, trackers: [running, swim, lift, water] })
    const r = row(doc, 'Running')
    ok(r.endsWith(`${clause('run')} |`), `Running's row names a run workout and its moving seconds: ${r}`)
    ok(r.includes('| Running | dataset | form |') && r.includes('`distance` measures distance: metres (`m`) at scale 3, e.g. 2.5 km → 2500000') && r.includes('`elevation` measures elevation'), 'its measured columns as a form’s')
    const sw = row(doc, 'Pool swims')
    ok(sw.endsWith(`${clause('swim')} |`) && sw.includes('e.g. 2.5 m → 2500'), `a swim's distance example in its sport's unit: ${sw}`)
    pinUnits('imperial', PDID)
    ok(row(AI.buildAgentInstructions({ did: PDID, trackers: [swim] }), 'Pool swims').includes('e.g. 2.5 yd → 2286'), 'imperial: in yards')
    pinUnits('metric', PDID)
    // Gated: the same trackers as plain forms read as they always did, and the clause is the only difference.
    // (A swim's distance reads in metres only as a swim, so the comparison is a run's.)
    const plain = AI.buildAgentInstructions({ handle: 'x.test', did: PDID, trackers: [asForm(running), lift, water] })
    ok(!/workout|entryMode|sport/.test(plain), 'without a workout the document never says workout, entryMode or sport')
    eq(AI.buildAgentInstructions({ handle: 'x.test', did: PDID, trackers: [running, lift, water] }).replace(clause('run'), ''), plain, 'the workout clause is the only difference')
    eq(row(doc, 'Lift').split(' | ').at(-1), 'append a row (TID rkey); **omit `value`** — the data goes in `fields[]`; see the dataset section |', 'a plain form keeps today’s sentence')
    ok(!AI.buildSkillFile({ handle: 'x.test', did: PDID, trackers: [asForm(running), lift, water] }).includes('workout'), 'nor the skill file')
    // A private moving time, or none: the mode and sport alone; a private column is named as P8.3 names it.
    const hrPriv = workoutOf('run2', 'run', { name: 'Runs', fields: W.workoutColumns('run').map((f) => (f.key === 'hr' ? { ...f, visibility: 'private' } : f)) })
    ok(row(AI.buildAgentInstructions({ did: PDID, trackers: [hrPriv] }), 'Runs').endsWith(`; \`hr\` is private: leave it out (the app keeps its values in my private space)${clause('run')} |`), 'a private heart rate is left out, the workout named after it')
    const movPriv = workoutOf('run3', 'run', { name: 'Runs', fields: W.workoutColumns('run').map((f) => (f.key === 'moving' ? { ...f, visibility: 'private' } : f)) })
    ok(row(AI.buildAgentInstructions({ did: PDID, trackers: [movPriv] }), 'Runs').endsWith('; `moving` is private: leave it out (the app keeps its values in my private space); a run workout (`entryMode` workout, `sport` run) |'), 'a private moving time: never told how to write it')
    const noMoving = workoutOf('walk', 'walk', { fields: W.workoutColumns('walk', ['distance']) })
    ok(row(AI.buildAgentInstructions({ did: PDID, trackers: [noMoving] }), 'Walking').endsWith('; a walk workout (`entryMode` workout, `sport` walk) |'), 'no moving column: nothing about it')
    ok(row(AI.buildAgentInstructions({ did: PDID, trackers: [workoutOf('none', null, { name: 'Sessions' })] }), 'Sessions').endsWith('; a workout (`entryMode` workout): `moving` is moving time in whole seconds (scale 0) |'), 'no sport: a workout')
    ok(row(AI.buildAgentInstructions({ did: PDID, trackers: [workoutOf('k', 'kayak', { name: 'Paddles' })] }), 'Paddles').includes('a kayak workout (`entryMode` workout, `sport` kayak)'), 'another client’s sport, by its id')
    ok(row(AI.buildAgentInstructions({ did: PDID, trackers: [workoutOf('bad', 'Not | a sport', { name: 'Odd' })] }), 'Odd').includes('; a workout (`entryMode` workout)'), 'one that isn’t a sport’s id is never printed')
    // In a space it is never named at all.
    ok(!AI.buildAgentInstructions({ did: PDID, trackers: [{ ...running, space: PERSONAL }] }).includes('workout'), 'a workout in a space is never named')
  } finally {
    unpinUnits()
  }
  // The default fixture has no workout: its document says nothing of one.
  const base = AI.buildSkillFile({ handle: 'alex.test', did: PREVIEW_DID, trackers: state.trackers })
  ok(!/workout|entryMode/.test(base), 'the default fixture’s document names no workout')
  // The harness's workouts variant, once it exists: Running's row names a run workout.
  if (FIXTURE_VARIANTS.includes('workouts')) {
    const fx3 = buildFixture(PREVIEW_DID, now, { variant: 'workouts' })
    const doc = AI.buildSkillFile({ handle: 'alex.test', did: PREVIEW_DID, trackers: fx3.snapshot.trackers })
    for (const [name, sport] of [['Running', 'run'], ['Cycling', 'ride'], ['Pool swims', 'swim']]) ok(row(doc, name).includes(`a ${sport} workout (\`entryMode\` workout, \`sport\` ${sport})`), `the workouts variant: ${name} is a ${sport} workout`)
  }
})

check('a workout’s CSV: moving time in seconds, a swim’s distance in m or yd (D-28)', () => {
  const running = workoutOf('run', 'run')
  const swim = workoutOf('swim', 'swim', { name: 'Pool swims' })
  const rows = [{ value: { date: '2026-10-17', createdAt: '2026-10-17T07:30:00.000Z', fields: [{ key: 'distance', value: 10200000 }, { key: 'moving', value: 3130 }, { key: 'hr', value: 148 }] } }]
  const swims = [{ value: { date: '2026-10-17', createdAt: '2026-10-17T07:30:00.000Z', fields: [{ key: 'distance', value: 1500000 }, { key: 'moving', value: 1680 }] } }]
  try {
    pinUnits('metric', PDID)
    let lines = trackerCsv(running, rows).split('\n')
    eq(lines[0], 'date,time,distance (km),moving (seconds),elevation (m),hr,note', 'the moving head says seconds')
    eq(lines[1], '2026-10-17,08:30:00,10.2,3130,,148,', 'whole seconds as stored')
    lines = trackerCsv(swim, swims).split('\n')
    eq(lines[0], 'date,time,distance (m),moving (seconds),note', 'a swim’s distance in metres')
    eq(lines[1], '2026-10-17,08:30:00,1500,1680,')
    pinUnits('imperial', PDID)
    eq(trackerCsv(running, rows).split('\n')[0], 'date,time,distance (mi),moving (seconds),elevation (ft),hr,note')
    lines = trackerCsv(swim, swims).split('\n')
    eq(lines[0], 'date,time,distance (yd),moving (seconds),note', 'in yards on imperial')
    eq(lines[1], '2026-10-17,08:30:00,1640.41994751,1680,')
    pinUnits('metric', PDID)
    // Gated: the same columns on a plain form read as they always did.
    eq(trackerCsv(asForm(running), rows).split('\n')[0], 'date,time,distance (km),moving,elevation (m),hr,note', 'a plain form’s duration column keeps its head')
    eq(trackerCsv(asForm(swim), swims).split('\n')[0], 'date,time,distance (km),moving,note', 'and its distance its km')
    eq(trackerCsv(asForm(running), rows).split('\n').slice(1), trackerCsv(running, rows).split('\n').slice(1), 'the cells are the same')
    // The JSON is the raw records, a workout's as any form's.
    const doc = trackerJsonDocument(running, rows, new Date('2026-10-18T20:20:00Z'))
    eq(doc.tracker.value, running.value)
    eq(doc.entries.map((e) => e.value), rows.map((r) => r.value))
  } finally {
    unpinUnits()
  }
})

// ---- routes (D-28, P8.6): Your data, the CSV and the MCP server ----------------
const R = await import('../src/utils/route.js')
// A synthetic loop of `km` round a start, every point carrying a time, a
// height and a heart rate (the full track, as a file holds it).
function routeLoop(km, { lat0 = 51.5, lon0 = -0.12, n = 400 } = {}) {
  const r = (km * 1000) / (2 * Math.PI)
  const t0 = Date.parse('2026-10-17T07:30:00Z')
  return Array.from({ length: n + 1 }, (_, i) => {
    const a = (2 * Math.PI * i) / n
    return {
      lat: lat0 + (r * Math.sin(a)) / 111320,
      lon: lon0 + (r * (1 - Math.cos(a))) / (111320 * Math.cos((lat0 * Math.PI) / 180)),
      time: new Date(t0 + i * 8000).toISOString(),
      ele: 20 + 5 * Math.sin(a * 3),
      hr: 140 + (i % 9),
    }
  })
}
const PUBLIC_ROUTE = R.storedRoute(routeLoop(10.2), 'public')
const PRIVATE_ROUTE = R.storedRoute(routeLoop(24.3, { lat0: 51.6 }), 'private')
const routedRun = workoutOf('running', 'run', { name: 'Running', routes: { visibility: 'public' } })
const routedRide = workoutOf('cycling', 'ride', { name: 'Cycling', routes: { visibility: 'private' } })
const RUN_RKEY = R.importRkey('gpx:run', '2026-10-17T07:30:00.000Z')
const RIDE_IMPORT_RKEY = R.importRkey('fit:ride', '2026-10-16T07:30:00.000Z')
const runEntry = {
  uri: `at://${PDID}/app.ethogram.entry/${RUN_RKEY}`,
  rkey: RUN_RKEY,
  value: { $type: 'app.ethogram.entry', tracker: routedRun.uri, trackerKind: 'dataset', date: '2026-10-17', startedAt: '2026-10-17T07:30:00.000Z', endedAt: '2026-10-17T08:22:10.000Z', fields: [{ key: 'distance', value: 10200000 }, { key: 'moving', value: 3130 }], route: PUBLIC_ROUTE, visibility: 'public', auto: true, createdAt: '2026-10-17T07:30:00.000Z' },
}
const runManual = { uri: `at://${PDID}/app.ethogram.entry/3m4runmanual2`, rkey: '3m4runmanual2', value: { $type: 'app.ethogram.entry', tracker: routedRun.uri, trackerKind: 'dataset', date: '2026-10-15', fields: [{ key: 'distance', value: 5000000 }], visibility: 'public', createdAt: '2026-10-15T07:30:00.000Z' } }
const rideImport = {
  uri: `at://${PDID}/app.ethogram.entry/${RIDE_IMPORT_RKEY}`,
  rkey: RIDE_IMPORT_RKEY,
  value: { $type: 'app.ethogram.entry', tracker: routedRide.uri, trackerKind: 'dataset', date: '2026-10-16', startedAt: '2026-10-16T07:30:00.000Z', fields: [{ key: 'distance', value: 24300000 }, { key: 'moving', value: 3720 }], visibility: 'public', auto: true, backfill: true, createdAt: '2026-10-16T07:30:00.000Z' },
}
const rideRoutePart = { uri: FP.partRecordUri(PERSONAL, PDID, RIDE_IMPORT_RKEY), rkey: RIDE_IMPORT_RKEY, space: PERSONAL, value: FP.partFor(rideImport, [], { did: PDID, trackerUri: routedRide.uri, now: new Date(rideImport.value.createdAt), route: PRIVATE_ROUTE }) }
const rideRouteJoined = FP.joinPart(rideImport, rideRoutePart, routedRide)

check('routes: the fixtures are a trimmed public route and a whole private one (D-28)', () => {
  ok(R.isPublicRoute(PUBLIC_ROUTE), 'public: trimmed')
  ok(R.isRouteShape(PRIVATE_ROUTE) && PRIVATE_ROUTE.trimmed === undefined, 'private: a route, untrimmed')
  ok(PUBLIC_ROUTE.polyline !== PRIVATE_ROUTE.polyline, 'two different lines')
  eq(rideRoutePart.value.fields, [], 'a part holding only a route has fields: []')
  eq(rideRoutePart.value.route, PRIVATE_ROUTE)
  eq(rideRouteJoined.value, rideImport.value, 'the join leaves the route out of the value')
  eq(FP.routeOf(rideRouteJoined), PRIVATE_ROUTE, 'the owner reads it through the part')
})

check('Your data: public routes in the entries, private ones only in entryParts (D-28)', () => {
  const st = {
    trackers: [routedRun, routedRide],
    entriesByTracker: { [routedRun.uri]: [runManual, runEntry], [routedRide.uri]: [rideRouteJoined] },
    entryParts: [rideRoutePart],
  }
  const doc = exportDocument(st, new Date('2026-10-18T20:20:00Z'))
  const entries = JSON.stringify(doc.entriesByTracker)
  eq(doc.entriesByTracker[routedRun.uri].map((e) => e.value.route ?? null), [null, PUBLIC_ROUTE], 'each entry’s own public route, as stored')
  eq(doc.entriesByTracker[routedRide.uri].map((e) => e.value), [rideImport.value], 'the ride’s entry is its public record: no route')
  ok(!entries.includes(PRIVATE_ROUTE.polyline), 'the private route is in no entry')
  ok(!('part' in doc.entriesByTracker[routedRide.uri][0]), 'no joined part rides in an entry')
  eq(doc.entryParts.map((p) => p.value.route), [PRIVATE_ROUTE], 'the private route is in its part')
  const all = JSON.stringify(doc)
  for (const k of ['"time"', '"ele"', '"hr":14', '"points"']) ok(!all.includes(k), `nothing of the full track (${k})`)
  // The one-tracker file, the same way.
  const run = trackerJsonDocument(routedRun, [runManual, runEntry], new Date('2026-10-18T20:20:00Z'))
  eq(run.entries.map((e) => e.value.route ?? null), [null, PUBLIC_ROUTE])
  ok(!('parts' in run), 'a public route needs no parts')
  const ride = trackerJsonDocument(routedRide, [rideRouteJoined], new Date('2026-10-18T20:20:00Z'))
  eq(ride.entries.map((e) => e.value), [rideImport.value], 'the entry alone')
  eq(ride.parts, [{ rkey: RIDE_IMPORT_RKEY, value: rideRoutePart.value }], 'the part beside it, with its route')
})

check('a workout’s CSV is the same with routes and without (D-28)', () => {
  const strip = (rows) => rows.map((r) => {
    const { route: _r, ...value } = r.value
    return { ...r, value }
  })
  try {
    pinUnits('metric', PDID)
    const rows = [runManual, runEntry]
    eq(trackerCsv(routedRun, rows), trackerCsv(routedRun, strip(rows)), 'a public route changes nothing')
    const { routes: _routes, ...plain } = routedRun.value
    eq(trackerCsv(routedRun, rows), trackerCsv({ ...routedRun, value: plain }, strip(rows)), 'nor does the routes setting')
    eq(trackerCsv(routedRide, [rideRouteJoined]), trackerCsv(routedRide, [rideImport]), 'nor a private route in the part')
    ok(!trackerCsv(routedRun, rows).includes(PUBLIC_ROUTE.polyline), 'no polyline in the CSV')
    eq(trackerCsv(routedRun, rows).split('\n')[0], 'date,time,distance (km),moving (seconds),elevation (m),hr,note', 'the heads as before')
  } finally {
    unpinUnits()
  }
})

check('Your data waits for a workout’s private routes, naming them (D-28)', () => {
  const st = (entries, t = routedRide) => ({ trackers: [t], entriesByTracker: { [t.uri]: entries } })
  const loading = accountPartsHold(st([rideImport]), { read: false, reachable: true })
  eq(loading, { hold: 'loading', names: ['Cycling’s routes'] }, 'imported rows, parts not read: the file waits')
  eq(accountExportNote(loading), 'The file waits for Cycling’s routes: they’re kept in your private space, which hasn’t loaded yet.')
  const off = accountPartsHold(st([rideImport]), { read: false, reachable: false })
  eq(accountExportNote(off), 'The file won’t have Cycling’s routes: they’re kept in your private space, which isn’t available here.')
  eq(accountPartsHold(st([rideImport]), { read: true, reachable: true }), null, 'read whole this session')
  eq(accountPartsHold(st([rideRouteJoined]), { read: false, reachable: true }), null, 'a row carrying its part')
  const manual = { ...rideImport, value: { ...rideImport.value, auto: undefined } }
  eq(accountPartsHold(st([manual]), { read: false, reachable: true }), null, 'no imported row: no route to wait for')
  eq(accountPartsHold(st([rideImport], routedRun), { read: false, reachable: true }), null, 'public routes: nothing waits')
  const off2 = { ...routedRide, value: { ...routedRide.value, routes: undefined } }
  eq(accountPartsHold(st([rideImport], off2), { read: false, reachable: true }), null, 'routes off: nothing waits')
  eq(accountPartsHold(st([rideImport], { ...routedRide, space: PERSONAL }), { read: false, reachable: true }), null, 'a tracker in a space: no routes')
  // Beside a private column, both named.
  const both = { ...routedRide, value: { ...routedRide.value, fields: routedRide.value.fields.map((f) => (f.key === 'hr' ? { ...f, visibility: 'private' } : f)) } }
  eq(accountPartsHold(st([rideImport], both), { read: false, reachable: true }), { hold: 'loading', names: ['Cycling’s Average heart rate', 'Cycling’s routes'] })
  // More than three names: only the columns are counted, the routes named apart.
  const cols3 = ['Ride’s Heart rate', 'Ride’s Calories', 'Strength’s RPE']
  eq(accountExportNote({ hold: 'unavailable', names: [...cols3, 'Cycling’s routes'] }), 'The file won’t have three columns and Cycling’s routes: they’re kept in your private space, which isn’t available here.', 'three columns and a workout’s routes: the routes never counted as a column')
  eq(accountExportNote({ hold: 'loading', names: ['Ride’s Heart rate', 'A’s routes', 'B’s routes', 'C’s routes'] }), 'The file waits for Ride’s Heart rate and the routes of three workouts: they’re kept in your private space, which hasn’t loaded yet.', 'one column and three workouts’ routes')
  eq(accountExportNote({ hold: 'loading', names: [...cols3, 'Ride’s Power'] }), 'The file waits for four columns: they’re kept in your private space, which hasn’t loaded yet.', 'columns alone: counted as before')
  for (const t of [accountExportNote(loading), accountExportNote(off)]) ok(!/—/.test(t) && !/encrypt/i.test(t), 'no em dash, never "encrypted"')
})

check('mcp/src/privacy.js: a private column is marked, and log_row refuses it with its key', () => {
  eq(MP.columnPrivacy({ key: 'hr', visibility: 'private' }), { visibility: 'private', loggable: false })
  eq(MP.columnPrivacy({ key: 'calories', visibility: 'unlisted' }), { visibility: 'unlisted' })
  eq(MP.columnPrivacy({ key: 'distance' }), {}, 'absent: public, nothing added (list_trackers reads as before)')
  eq(MP.columnPrivacy({ key: 'x', visibility: 'public' }), {})
  eq(MP.columnPrivacy({ key: 'x', visibility: 'secret' }), {}, 'an unknown value reads public, as the app reads it')
  eq(MP.columnPrivacy(null), {})
  eq(MP.privateColumnKeys(rideOf().value.fields), ['hr'])
  eq(MP.privateColumnKeys(rideOf(false).value.fields), [])
  eq(MP.privateColumnKeys(undefined), [])
  let msg = ''
  try {
    MP.refusePrivateColumn(rideOf().value.fields[2], 'hr', 'Ride')
  } catch (e) {
    msg = e.message
  }
  eq(msg, 'Field "hr" on "Ride" is private: its values are kept in the user\'s private space, which this server can\'t write. Leave it out; it can be logged in the app.')
  MP.refusePrivateColumn(rideOf().value.fields[3], 'calories', 'Ride')
  MP.refusePrivateColumn(rideOf().value.fields[0], 'distance', 'Ride')
  // The server's reading is the app's (utils/fieldPrivacy.js#ownFieldVisibility).
  for (const visibility of [undefined, 'public', 'unlisted', 'private', 'space', 'secret']) {
    const f = { key: 'k', visibility }
    eq(MP.isPrivateColumn(f), FP.ownFieldVisibility(f) === 'private', `private reads alike (${visibility})`)
    eq(MP.columnPrivacy(f).visibility || 'public', FP.ownFieldVisibility(f), `the mark reads alike (${visibility})`)
  }
})

{
  // The MCP server's TrackerRepo against an agent that holds Ride and its
  // public entry, recording every write (mcp/node_modules isn't installed:
  // @atproto/api resolves from the app's own).
  let TrackerRepo = null
  let deterministicEntryRkey = null
  try {
    ;({ TrackerRepo } = await import('../mcp/src/atproto.js'))
    ;({ deterministicEntryRkey } = await import('../mcp/src/rkey.js'))
  } catch (e) {
    console.log(`skip  the MCP server's TrackerRepo (${e.message.split('\n')[0]})`)
  }
  if (TrackerRepo) {
    const results = []
    const run = async (name, fn) => {
      try {
        await fn()
        results.push([name, null])
      } catch (e) {
        results.push([name, e])
      }
    }
    const puts = []
    const records = {
      'app.ethogram.dataset': [{ uri: rideOf().uri, cid: 'c', value: rideOf().value }],
      'app.ethogram.entry': [{ uri: rideEntry.uri, cid: 'c', value: rideEntry.value }],
    }
    const agent = {
      com: {
        atproto: {
          repo: {
            listRecords: async ({ collection }) => ({ data: { records: records[collection] || [] } }),
            putRecord: async (a) => {
              puts.push(a)
              return { data: { uri: `at://${PDID}/${a.collection}/${a.rkey}` } }
            },
          },
        },
      },
    }
    const repo = new TrackerRepo(agent, PDID, { timezone: 'Europe/London' })
    await run('log_row refuses a private field before anything is written', async () => {
      let msg = ''
      try {
        await repo.logRow({ tracker: 'Ride', fields: [{ key: 'distance', value: 20, unit: 'km' }, { key: 'hr', value: 150 }], date: '2026-10-18' })
      } catch (e) {
        msg = e.message
      }
      ok(msg.startsWith('Field "hr" on "Ride" is private'), `refused: ${msg}`)
      eq(puts.length, 0, 'no putRecord')
    })
    await run('log_row writes the public and off-your-profile fields as before', async () => {
      const r = await repo.logRow({ tracker: 'Ride', fields: [{ key: 'distance', value: 20, unit: 'km' }, { key: 'calories', value: 500 }], date: '2026-10-18' })
      eq(puts.length, 1)
      eq(puts[0].record.fields, [{ key: 'distance', value: 20000000 }, { key: 'calories', value: 500 }], 'the calories are in the public entry, as an unlisted column’s are')
      ok(!JSON.stringify(puts[0]).includes('"hr"'), 'nothing of hr')
      eq(r.fields.map((f) => f.key), ['distance', 'calories'])
    })
    await run('get_entries returns only what the public entry holds, and names the private fields', async () => {
      const r = await repo.getEntries({ tracker: 'Ride' })
      eq(r.privateFields, ['hr'])
      eq(r.entries[0].fields.map((f) => f.key), ['distance', 'moving', 'calories'])
      const plainRepo = new TrackerRepo({ com: { atproto: { repo: { ...agent.com.atproto.repo, listRecords: async ({ collection }) => ({ data: { records: collection === 'app.ethogram.dataset' ? [{ uri: rideOf().uri, value: rideOf(false).value }] : records[collection] || [] } }) } } } }, PDID)
      ok(!('privateFields' in (await plainRepo.getEntries({ tracker: 'Ride' }))), 'no private column: no privateFields key')
    })
    await run('clear_day deletes every record the tracker has for the day, whichever app wrote it (D-59)', async () => {
      const reading = { uri: `at://${PDID}/app.ethogram.number/reading`, cid: 'c', value: { name: 'Reading', inputMethod: 'toggle', visibility: 'public' } }
      const entry = (rkey, tracker, date) => ({ uri: `at://${PDID}/app.ethogram.entry/${rkey}`, cid: 'c', value: { tracker, trackerKind: 'number', date, value: 1 } })
      const own = deterministicEntryRkey(reading.uri, '2026-10-18')
      const held = { 'app.ethogram.number': [reading], 'app.ethogram.entry': [entry(own, reading.uri, '2026-10-18'), entry('3kother', reading.uri, '2026-10-18'), entry('3kbefore', reading.uri, '2026-10-17'), entry('3kelse', `at://${PDID}/app.ethogram.number/else`, '2026-10-18')] }
      const gone = []
      let down = false
      const listRecords = async ({ collection }) => {
        if (down && collection === 'app.ethogram.entry') throw new Error('down')
        return { data: { records: held[collection] || [] } }
      }
      const cleared = new TrackerRepo({ com: { atproto: { repo: { listRecords, deleteRecord: async (a) => gone.push(a.rkey) } } } }, PDID, { timezone: 'Europe/London' })
      eq(await cleared.clearDay({ tracker: 'Reading', date: '2026-10-18' }), { tracker: 'Reading', date: '2026-10-18', cleared: true })
      eq(gone, [own, '3kother'])
      // A list that can't be read deletes nothing.
      down = true
      let msg = ''
      await cleared.clearDay({ tracker: 'Reading', date: '2026-10-18' }).catch((e) => (msg = e.message))
      eq([msg, gone.length], ['down', 2])
    })
    await run('get_entries returns a public route as stored, only where the entry has one, never a part’s (D-28)', async () => {
      const partUri = FP.partRecordUri(PERSONAL, PDID, RIDE_IMPORT_RKEY)
      const routed = {
        'app.ethogram.dataset': [{ uri: routedRun.uri, cid: 'c', value: routedRun.value }, { uri: routedRide.uri, cid: 'c', value: routedRide.value }],
        'app.ethogram.entry': [runManual, runEntry, rideImport].map((e) => ({ uri: e.uri, cid: 'c', value: e.value })),
        // A part is never in the public repo; were one listed there, it is never read.
        'app.ethogram.entryPart': [{ uri: partUri, cid: 'c', value: rideRoutePart.value }],
      }
      const asked = []
      const rr = new TrackerRepo({ com: { atproto: { repo: { listRecords: async ({ collection }) => (asked.push(collection), { data: { records: routed[collection] || [] } }) } } } }, PDID, { timezone: 'Europe/London' })
      const run = await rr.getEntries({ tracker: 'Running' })
      eq(run.entries.map((e) => e.route ?? null), [PUBLIC_ROUTE.polyline, null], 'the newest carries its polyline; the manual one has no route key')
      ok(!('route' in run.entries[1]), 'no route key where the entry has none')
      eq(typeof run.entries[0].route, 'string', 'the polyline alone, as stored')
      const ride = await rr.getEntries({ tracker: 'Cycling' })
      ok(!('route' in ride.entries[0]), 'a private route (in the part) is never returned')
      ok(!JSON.stringify([run, ride]).includes(PRIVATE_ROUTE.polyline), 'nothing of the private route anywhere')
      ok(!asked.includes('app.ethogram.entryPart'), 'the part collection is never read')
      // A malformed route (no polyline string) returns nothing.
      const bad = new TrackerRepo({ com: { atproto: { repo: { listRecords: async ({ collection }) => ({ data: { records: collection === 'app.ethogram.entry' ? [{ uri: runEntry.uri, value: { ...runEntry.value, route: { polyline: 7 } } }] : routed[collection] || [] } }) } } } }, PDID, { timezone: 'Europe/London' })
      ok(!('route' in (await bad.getEntries({ tracker: 'Running' })).entries[0]), 'a route without a polyline string: none')
      // The tool's words say what it returns.
      const server = readFileSync(new URL('../mcp/src/server.js', import.meta.url), 'utf8')
      const readme = readFileSync(new URL('../mcp/README.md', import.meta.url), 'utf8')
      ok(server.includes('A workout row with a public route carries it as route: Google’s encoded polyline (precision 5) with its first and last 500 m already cut off; a route kept in the user’s private space is never returned.'), 'get_entries’ description')
      ok(/\| `get_entries` \|[^\n]*public route carries it as `route`[^\n]*never returned\./.test(readme), 'the README’s get_entries row')
    })
    const cups = { uri: `at://${PDID}/app.ethogram.number/cups`, value: { name: 'Cups', inputMethod: 'counter', visibility: 'public' } }
    // The day log writes, held already (`held`) or read as `getRecord` answers.
    const logging = (getRecord, entries = []) => {
      const wrote = []
      const own = { listRecords: async ({ collection }) => ({ data: { records: collection === 'app.ethogram.number' ? [cups] : collection === 'app.ethogram.entry' ? entries : [] } }), getRecord, putRecord: async (a) => (wrote.push(a), { data: { uri: `at://${PDID}/${a.collection}/${a.rkey}` } }) }
      return { wrote, repo: new TrackerRepo({ com: { atproto: { repo: own } } }, PDID, { timezone: 'Europe/London' }) }
    }
    const says = (status, error, message) => async () => {
      throw Object.assign(new Error(message), { status, error })
    }
    await run('log keeps the day’s note unless it is given one, as the app does', async () => {
      const held = { tracker: cups.uri, value: 2, note: 'Two before the run', createdAt: '2026-10-18T07:00:00.000Z' }
      const asked = []
      const again = logging(async (a) => (asked.push(a), { data: { value: held } }))
      const r = await again.repo.log({ tracker: 'Cups', value: 3, date: '2026-10-18' })
      eq([again.wrote[0].record.value, again.wrote[0].record.note], [3, held.note], 'the value is new, the note is the day’s')
      eq([asked.length, asked[0].rkey], [1, again.wrote[0].rkey], 'the record read is the one written')
      eq(r.note, held.note, 'and the agent is told what the day says')
      await again.repo.log({ tracker: 'Cups', value: 4, date: '2026-10-18', note: 'Four' })
      eq([again.wrote[1].record.note, asked.length], ['Four', 1], 'one given replaces it, with nothing to read')
      const fresh = logging(says(400, 'RecordNotFound', 'Could not locate record: at://x'))
      await fresh.repo.log({ tracker: 'Cups', value: 1, date: '2026-10-18' })
      ok(fresh.wrote.length === 1 && !('note' in fresh.wrote[0].record), 'a day with nothing on it is written without one')
    })
    await run('log writes nothing over a day it couldn’t read', async () => {
      for (const [what, getRecord] of Object.entries({ 'an error': says(502, 'UpstreamFailure', 'Upstream Failure'), 'no answer': says(1, undefined, 'fetch failed'), 'an answer with no record': async () => ({ data: {} }) })) {
        const { repo: away, wrote } = logging(getRecord)
        let msg = ''
        await away.log({ tracker: 'Cups', value: 3, date: '2026-10-18' }).catch((e) => (msg = e.message))
        ok(msg.startsWith('Couldn\'t read what "Cups" has for 2026-10-18, so nothing was logged'), `${what}: ${msg}`)
        eq(wrote.length, 0, what)
      }
    })
    // A host that holds the day and refuses a write over another version of it (`meanwhile` changes it between the read and the write).
    const holding = (entry, meanwhile) => {
      const host = { entry, version: 1, puts: 0 }
      const repo = logging(async () => {
        if (!host.entry) return says(400, 'RecordNotFound', 'Could not locate record: at://x')()
        return { data: { value: host.entry, cid: `v${host.version}` } }
      })
      const own = repo.repo.agent.com.atproto.repo
      own.putRecord = async (a) => {
        host.puts++
        meanwhile(host)
        const held = host.entry ? `v${host.version}` : null
        if ('swapRecord' in a && a.swapRecord !== held) await says(400, 'InvalidSwap', `Record was at ${held}`)()
        host.entry = a.record
        host.version++
        return { data: { uri: `at://${PDID}/${a.collection}/${a.rkey}` } }
      }
      return { host, log: () => repo.repo.log({ tracker: 'Cups', value: 3, date: '2026-10-18' }) }
    }
    await run('log keeps a note written between its read and its write', async () => {
      const noted = (note) => ({ tracker: cups.uri, value: 2, ...(note ? { note } : {}) })
      const once = (change) => (host) => host.puts === 1 && change(host)
      for (const [what, before, after] of [
        ['a day that had none', null, 'Two before the run'],
        ['a note changed', 'Two', 'Two before the run'],
        ['a note taken off', 'Two', null],
      ]) {
        const { host, log } = holding(before && noted(before), once((h) => ((h.entry = noted(after)), h.version++)))
        const r = await log()
        eq([host.entry.value, host.entry.note ?? null, host.puts, r.note ?? null], [3, after, 2, after], what)
      }
      const cleared = holding(noted('Two'), once((h) => (h.entry = null)))
      await cleared.log()
      eq([cleared.host.entry.value, 'note' in cleared.host.entry], [3, false], 'a day cleared')
      const busy = holding(noted('Two'), (h) => h.version++)
      let msg = ''
      await busy.log().catch((e) => (msg = e.message))
      eq([msg, busy.host.puts, busy.host.entry.value], ['What "Cups" has for 2026-10-18 kept changing, so nothing was logged. Try again.', 3, 2], 'one that goes on changing')
    })
    await run('a kind of tracker that didn’t load is never one you have none of', async () => {
      const times = { uri: `at://${PDID}/app.ethogram.time/focus`, value: { name: 'Focus', inputMethod: 'clock' } }
      const { repo: one, wrote } = logging(says(400, 'RecordNotFound', 'Could not locate record: at://x'))
      const own = one.agent.com.atproto.repo
      const list = own.listRecords
      own.listRecords = async (a) => (a.collection === 'app.ethogram.time' ? says(502, 'UpstreamFailure', 'Upstream Failure')() : list(a))
      for (const ask of [() => one.listTrackers(), () => one.logSession({ tracker: 'Focus', minutes: 25 }), () => one.log({ tracker: 'Cups', value: 1 })]) {
        let msg = ''
        await ask().catch((e) => (msg = e.message))
        eq(msg, 'Couldn\'t read your time trackers. Try again: Upstream Failure')
      }
      eq(wrote.length, 0, 'nothing written')
      // Its address says which kind it is: the others needn't have loaded.
      await one.log({ tracker: cups.uri, value: 1 })
      eq(wrote.length, 1, 'logged by its AT-URI')
      own.listRecords = async (a) => (a.collection === 'app.ethogram.time' ? { data: { records: [times] } } : list(a))
      eq((await one.listTrackers()).map((t) => t.name), ['Cups', 'Focus'])
    })
    await run('log: a 404 that names no record is settled by the list', async () => {
      const bare = says(404, undefined, 'Not Found')
      const first = logging(bare)
      await first.repo.log({ tracker: 'Cups', value: 3, date: '2026-10-18' })
      ok(!('note' in first.wrote[0].record), 'not in the list: the day is new')
      const uri = `at://${PDID}/app.ethogram.entry/${first.wrote[0].rkey}`
      const listed = logging(bare, [{ uri, value: { tracker: cups.uri, value: 2, note: 'Kept' } }])
      await listed.repo.log({ tracker: 'Cups', value: 3, date: '2026-10-18' })
      eq(listed.wrote[0].record.note, 'Kept', 'in the list: its note is kept')
    })
    await run('a list whose cursors go in a circle fails instead of going on for ever', async () => {
      // An object is a new one in every answer: they are told apart by their words.
      for (const cursors of [['a', 'b'], [{ at: 1 }, { at: 1 }]]) {
        let n = 0
        const round = new TrackerRepo({ com: { atproto: { repo: { listRecords: async ({ collection }) => {
          if (collection !== 'app.ethogram.entry') return { data: { records: collection === 'app.ethogram.number' ? [cups] : [] } }
          if (++n > 50) throw new Error('still asking')
          return { data: { records: [], cursor: structuredClone(cursors[n % 2]) } }
        } } } } }, PDID)
        let msg = ''
        await round.getEntries({ tracker: 'Cups' }).catch((e) => (msg = e.message))
        ok(msg.endsWith('goes in a circle'), `it says so: ${msg}`)
      }
    })
    for (const [name, err] of results)
      check(`mcp · ${name}`, () => {
        if (err) throw err
      })
  }
}

// The store's units actions, run for real: bundled (esbuild, as check-shell
// does) with its outbox in memory and its toasts recorded, signed in as the
// fixture's account against an agent that answers every read empty.
{
  let esbuild = null
  try {
    esbuild = await import('esbuild')
  } catch {
    esbuild = null
  }
  if (!esbuild) console.log('skip  the store’s units actions  (esbuild is not installed)')
  else {
    const ROOT = fileURLToPath(new URL('..', import.meta.url))
    const stubs = {
      'src/state/outbox.js': `
const ops = (globalThis.__youOps = new Map())
export const opKey = (did, collection, rkey, space = null) => (space ? did + '::' + space + '::' + collection + '::' + rkey : did + '::' + collection + '::' + rkey)
export async function addOp(op) { ops.set(op.key, op) }
export async function addOps(list) { for (const op of list) ops.set(op.key, op) }
export const isStored = () => true
export const letGo = () => {}
export const store = async () => true
export async function deleteOpIf(key, op) { if (ops.get(key)?.id === op.id) ops.delete(key) }
export async function getOps(did) { return [...ops.values()].filter((o) => o.did === did).sort((a, b) => a.ts - b.ts) }
export async function getOp(key) { return ops.get(key) }
export async function countOps(did) { return (await getOps(did)).length }`,
      'src/state/toastStore.js': `
const T = (globalThis.__youToasts = [])
let n = 0
export function pushToast(message, type = 'info') { const id = ++n; T.push({ id, message, type }); return id }
export function dismissToast(id) { const i = T.findIndex((t) => t.id === id); if (i >= 0) T.splice(i, 1) }
export function toastShowing(id) { return T.some((t) => t.id === id) }
export const useToasts = () => T`,
    }
    const custom = Object.fromEntries(Object.entries(stubs).map(([k, v]) => [path.join(ROOT, k), v]))
    let store = null
    try {
      const out = await esbuild.build({
        stdin: { contents: "export * from './trackerStore.js'\nexport { clockTime } from '../utils/timeOfDay.js'", loader: 'js', resolveDir: path.join(ROOT, 'src/state'), sourcefile: 'check-you-store.js' },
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
                return custom[r.path] != null ? { path: r.path, namespace: 'custom' } : r
              })
              build.onLoad({ filter: /.*/, namespace: 'custom' }, (a) => ({ contents: custom[a.path], loader: 'js' }))
            },
          },
        ],
      })
      store = await import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
    } catch (e) {
      check('the store bundles', () => {
        throw e
      })
    }
    if (store) {
      const ops = globalThis.__youOps
      const toasts = globalThis.__youToasts
      const nav0 = Object.getOwnPropertyDescriptor(globalThis, 'navigator')
      Object.defineProperty(globalThis, 'navigator', { value: { onLine: true, language: 'en-GB' }, configurable: true, writable: true })
      const settle = () => new Promise((r) => setTimeout(r, 30))
      const empty = async () => ({ data: { records: [], collections: [] } })
      // A first run: every singleton reads as absent (the PDS's own words).
      const none = async () => {
        throw Object.assign(new Error('Could not locate record'), { status: 400, error: 'RecordNotFound' })
      }
      const ok200 = async () => ({ data: {} })
      // What reached the PDS, last write wins: a record as the drain sent it.
      const written = new Map()
      const putRecord = async (a) => {
        written.set(`${a.collection}::${a.rkey}`, a.record)
        return { data: {} }
      }
      const repo = { listRecords: empty, describeRepo: empty, getRecord: none, putRecord, deleteRecord: ok200, createRecord: putRecord }
      const agent = { com: { atproto: { repo, space: { putRecord, deleteRecord: ok200 } } } }
      // A write still queued is newer than the last one the PDS took.
      const put = (collection, rkey) => ops.get(`${PREVIEW_DID}::app.ethogram.${collection}::${rkey}`)?.record || written.get(`app.ethogram.${collection}::${rkey}`)
      try {
        store.initTrackers(agent, PREVIEW_DID, 'alex.test')
        await settle()
        const results = []
        const step = async (name, fn) => {
          try {
            await fn()
            results.push([name, null])
          } catch (e) {
            results.push([name, e])
          }
        }

        await step('setUnits writes preferences.units, and only a system it knows', async () => {
          await store.setUnits('furlongs')
          eq(store.getTrackerState().preferences?.value?.units, undefined, 'an unknown system writes nothing')
          await store.setUnits('imperial')
          eq(store.getTrackerState().preferences.value.units, 'imperial')
          await store.flush()
          eq(put('preferences', 'self')?.units, 'imperial', 'it reaches the PDS through the outbox')
        })

        await step('setTimeFormat writes timeFormat, only a format it knows, and every time then reads so (D-64)', async () => {
          eq(store.clockTime('16:47'), '4:47\u00a0PM', '12-hour until the account picks')
          await store.setTimeFormat('military')
          eq(store.getTrackerState().settings?.value?.timeFormat, undefined, 'an unknown format writes nothing')
          await store.setTimeFormat('24h')
          eq(store.clockTime('16:47'), '16:47', 'the store says it before it redraws')
          await store.flush()
          eq(put('preferences', 'self')?.timeFormat, '24h', 'it reaches the PDS through the outbox')
          eq(put('preferences', 'self')?.units, 'imperial', 'beside what was there')
          await store.setTimeFormat('12h')
          eq(store.clockTime('16:47'), '4:47\u00a0PM', 'and back')
        })

        await step('setBskyApp writes bskyApp, only an app on the list or ask (D-72)', async () => {
          await store.setBskyApp('impro')
          eq(store.getTrackerState().settings?.value?.bskyApp, undefined, 'an app that isn’t on the list writes nothing')
          await store.setBskyApp('anisota')
          await store.flush()
          eq(put('preferences', 'self')?.bskyApp, 'anisota', 'it reaches the PDS through the outbox')
          eq(put('preferences', 'self')?.units, 'imperial', 'beside what was there')
          await store.setBskyApp('ask')
          await store.flush()
          eq(put('preferences', 'self')?.bskyApp, 'ask', 'and back to asking')
        })

        let run = null
        await step('a created tracker keeps a measure only where it measures', async () => {
          run = await store.createTracker('number', { name: 'Run', inputMethod: 'value', dimension: 'distance', unit: 'km', scale: 2, unitOverride: 'yd', entry: { max: 50000000 } })
          const v = put('number', run.rkey)
          eq([v.dimension, v.unit, v.scale, v.unitOverride], ['distance', 'm', 3, 'yd'], 'the base unit and scale; the owner’s pin kept')
          const cups = await store.createTracker('number', { name: 'Cups', inputMethod: 'counter', unit: 'cups', dimension: 'volume' })
          ok(!('dimension' in put('number', cups.rkey)), 'a counter never measures')
          const water = await store.createTracker('number', { name: 'Water', inputMethod: 'value', unit: 'glasses', scale: 0 })
          eq(Object.keys(put('number', water.rkey)).sort(), ['$type', 'createdAt', 'inputMethod', 'name', 'scale', 'unit', 'updatedAt', 'visibility'], 'a free-text tracker: no new key')
        })

        await step('a guardrail toast reads the owner’s pin, then the bound stays in metres', async () => {
          toasts.length = 0
          const res = await store.logNumber(run, 60000000)
          eq(res, { ok: false })
          eq(toasts.map((t) => t.message), ['Over the daily cap of 54,681 yd'], 'the owner reads their pin (50 km in yards)')
          await store.updateTracker(run, { unitOverride: undefined })
          toasts.length = 0
          await store.editDay(store.getTrackerState().trackers.find((t) => t.uri === run.uri), '2026-10-17', 60000000)
          eq(toasts.map((t) => t.message), ['Over the daily cap of 31.07 mi'], 'unpinned, the account’s Imperial')
        })

        await step('connecting a tracker, or making it a counter, drops its measure', async () => {
          await store.updateTracker(run, { unitOverride: 'yd' })
          eq(put('number', run.rkey).unitOverride, 'yd')
          await store.updateTracker(run, { name: 'Long run' })
          eq([put('number', run.rkey).dimension, put('number', run.rkey).unitOverride], ['distance', 'yd'], 'an unrelated edit keeps it')
          await store.updateTracker(run, { connection: { collection: 'app.bsky.feed.post', metric: 'count' } })
          let v = put('number', run.rkey)
          ok(!('dimension' in v) && !('unitOverride' in v) && v.connection, 'connected: no dimension, no pin')
          const sips = await store.createTracker('number', { name: 'Sips', inputMethod: 'value', dimension: 'volume', unit: 'ml', scale: 1, precision: { unit: 'fl oz', places: 0 } })
          eq(put('number', sips.rkey).precision, { unit: 'fl oz', places: 0 }, 'how precise it is read is written (D-54)')
          const copy = await store.copyTracker('number', { ...put('number', sips.rkey), name: 'Sips copy' })
          eq(put('number', copy.rkey).precision, { unit: 'fl oz', places: 0 }, 'Duplicate keeps it')
          await store.updateTracker(sips, { precision: undefined })
          ok(put('number', sips.rkey).precision === undefined && put('number', sips.rkey).dimension === 'volume', 'taken off, the measure stays')
          const ride = await store.createTracker('number', { name: 'Ride', inputMethod: 'value', dimension: 'distance', unit: 'm', scale: 3 })
          await store.updateTracker(ride, { inputMethod: 'counter' })
          v = put('number', ride.rkey)
          ok(!('dimension' in v) && v.inputMethod === 'counter', 'a counter: no dimension')
          const water = store.getTrackerState().trackers.find((t) => t.value.name === 'Water')
          const before = JSON.stringify({ ...put('number', water.rkey), updatedAt: 0 })
          await store.updateTracker(water, { name: 'Water' })
          eq(JSON.stringify({ ...put('number', water.rkey), updatedAt: 0 }), before, 'a free-text tracker writes what it wrote')
        })

        await step('joining by a clone copies the dimension, never a pin', async () => {
          const ch = (template, substrate = 'number') => ({
            uri: `at://did:plc:mira/app.ethogram.challenge/${substrate}${Object.keys(template).length}`,
            rkey: 'c',
            value: { name: '100 km in November', substrate, goal: { type: 'reach', targetValue: 100000000, aggregation: 'sum' }, template },
          })
          const t = await store.joinChallengeByClone(ch({ inputMethod: 'value', dimension: 'distance', unit: 'km', scale: 1, unitOverride: 'mi' }), 'Alex')
          const v = put('number', t.rkey)
          eq([v.dimension, v.unit, v.scale, v.unitOverride, v.goal.targetValue], ['distance', 'm', 3, undefined, 100000000], 'base unit and scale, no pin, the target already in base')
          const counted = await store.joinChallengeByClone(ch({ inputMethod: 'counter', dimension: 'distance', unit: 'laps', scale: 0 }), 'Alex')
          const k = put('number', counted.rkey)
          eq([k.unit, k.scale, 'dimension' in k], ['laps', 0, false], 'a counter template never measures, its unit as written')
          const free = await store.joinChallengeByClone(ch({ inputMethod: 'value', unit: 'km', scale: 1 }), 'Alex')
          const f = put('number', free.rkey)
          eq([f.unit, f.scale, 'dimension' in f], ['km', 1, false], 'a free-text template as today')
          const form = await store.joinChallengeByClone(ch({ inputMethod: 'form', dimension: 'mass', fields: [{ key: 'weight', type: 'number', dimension: 'mass', unit: 'g', scale: 1, unitOverride: 'lb', precision: { unit: 'lb', places: 0 } }] }, 'dataset'), 'Alex')
          const d = put('dataset', form.rkey)
          ok(!('precision' in d.fields[0]), 'nor how precise its owner read it')
          eq([d.dimension, d.fields[0].dimension, d.fields[0].unitOverride], [undefined, 'mass', undefined], 'a form’s columns keep their dimension and lose any pin')
        })

        await step('metrics ride Duplicate and Track this too, never a challenge’s clone', async () => {
          // Two metrics on a measured Run (metres at scale 3), one with a target in base units.
          const metrics = [
            { key: 'this-month', label: 'This month', basis: 'value', aggregation: 'sum', period: 'month' },
            { key: 'longest-day', label: 'Longest day', basis: 'value', aggregation: 'max', period: 'all', goal: { type: 'reach', targetValue: 10000000, direction: 'increase' } },
          ]
          const runFields = { name: 'Metric run', inputMethod: 'value', dimension: 'distance', unit: 'm', scale: 3, metrics }
          const made = await store.createTracker('number', runFields)
          const v = put('number', made.rkey)
          eq(v.metrics, metrics, 'a create writes them as given')
          const mine = () => store.getTrackerState().trackers.find((t) => t.uri === made.uri)

          // Duplicate (settings' More): your own record, a copy's name.
          const dup = await store.copyTracker('number', { ...mine().value, name: copyName(mine().value.name) }, undefined, { space: null })
          eq([put('number', dup.rkey).name, put('number', dup.rkey).metrics], ['Metric run copy', metrics], 'Duplicate keeps them')

          // Track this too: someone's record through foreignCopy.
          const too = await store.copyTracker('number', foreignCopy(mine().value), { uri: made.uri, did: PREVIEW_DID, handle: 'alex.test' }, { visibility: 'public' })
          eq(put('number', too.rkey).metrics, metrics, 'Track this too keeps them')
          // Mira's Run is pinned to miles: the copy reads in the copier's own
          // units (the pin goes), and its targets stay in metres.
          const miras = { $type: 'app.ethogram.number', ...runFields, name: 'Run', unitOverride: 'mi', engagement: 'followers', share: { enabled: true, every: 1 }, visibility: 'public', createdAt: '2026-09-01T08:00:00.000Z' }
          const theirs = await store.copyTracker('number', foreignCopy(miras), { uri: 'at://did:plc:mira/app.ethogram.number/run', did: 'did:plc:mira', handle: 'mira.test' }, { visibility: 'public' })
          const c = put('number', theirs.rkey)
          eq([c.unitOverride, c.dimension, c.unit, c.scale, c.metrics], [undefined, 'distance', 'm', 3, metrics], 'the pin goes, the base-unit targets stay')

          // A challenge's template never carries them, even one that (wrongly) does.
          const challenge = {
            uri: 'at://did:plc:mira/app.ethogram.challenge/metrics',
            rkey: 'metrics',
            value: { name: 'Run together', substrate: 'number', goal: { type: 'reach', targetValue: 100000000, aggregation: 'sum' }, template: { inputMethod: 'value', dimension: 'distance', unit: 'm', scale: 3, metrics } },
          }
          const joined = await store.joinChallengeByClone(challenge, 'Alex')
          ok(joined && !('metrics' in put('number', joined.rkey)), 'joining by a clone writes no metrics key')

          // An edit keeps them; removing them drops the key.
          await store.updateTracker(mine(), { name: 'Metric run' })
          eq(put('number', made.rkey).metrics, metrics, 'an unrelated edit keeps them')
          await store.connectTracker(mine(), { collection: 'app.bsky.feed.post', metric: 'count' })
          const connected = put('number', made.rkey)
          ok(connected.connection && !('dimension' in connected), 'connected (it stops measuring)')
          eq(connected.metrics, metrics, 'connecting keeps them (the settings re-write a target on the amount: hooks/useConnectionEditor)')
          await store.updateTracker(mine(), { metrics: undefined })
          ok(!('metrics' in JSON.parse(JSON.stringify(put('number', made.rkey)))), 'metrics: undefined removes the key')

          // A form's ratio (Speed: distance over moving time) rides a Duplicate too.
          const speed = [{ key: 'speed', label: 'Speed', basis: 'ratio', field: 'distance', over: 'moving', aggregation: 'sum', period: 'all', goal: { type: 'reach', targetValue: 6944444, direction: 'increase' } }]
          const ride = await store.createTracker('dataset', {
            name: 'Ride',
            inputMethod: 'form',
            fields: [
              { key: 'distance', label: 'Distance', type: 'number', dimension: 'distance', unit: 'm', scale: 3 },
              { key: 'moving', label: 'Moving time', type: 'duration', unit: 'min', scale: 0 },
            ],
            metrics: speed,
          })
          const rv = store.getTrackerState().trackers.find((t) => t.uri === ride.uri).value
          const rideCopy = await store.copyTracker('dataset', { ...rv, name: copyName(rv.name) }, undefined, { space: null })
          eq(put('dataset', rideCopy.rkey).metrics, speed, 'a dataset Duplicate keeps a ratio metric')
        })

        for (const [name, err] of results)
          check(`store · ${name}`, () => {
            if (err) throw err
          })
      } finally {
        store.resetTrackers?.()
        if (nav0) Object.defineProperty(globalThis, 'navigator', nav0)
        else delete globalThis.navigator
      }
    }
  }
}

// ---------------------------------------------------------------- notifications
check('a notification row: short title, the reply\'s words under it, then when', () => {
  const at = new Date(2026, 9, 18, 18, 50).toISOString()
  const reply = { type: 'comment', actor_handle: 'sam.bsky.social', actor_did: 'did:plc:sam', record: { text: '  Nice hill repeats,\n how long was the climb?  ' }, indexed_at: at }
  eq(N.notificationTitle(reply), '@sam.bsky.social replied')
  eq(N.notificationQuote(reply), 'Nice hill repeats, how long was the climb?')
  eq(N.notificationMeta(reply, true), 'New · 18:50')
  eq(N.notificationMeta(reply, false), '18:50')
  eq(N.notificationTitle({ type: 'challenge_invite', actor_handle: 'mira', record: { name: 'Autumn kilometres' } }), '@mira invited you to “Autumn kilometres”')
  eq(N.notificationTitle({ type: 'follow' }), 'Someone followed you')
  eq(N.notificationQuote({ type: 'like', record: { text: 'x' } }), '', 'only a reply quotes')
  eq(N.actorInitials({ actor_handle: 'sam.bsky.social' }), 'SA')
  eq(N.actorInitials({ actor_did: 'did:plc:zq3abc' }), 'ZQ')
  eq(N.actorInitials({}), '?')
})

check('a group’s notification row: named by the group, an invite quoting its message, leading to the group', () => {
  const invite = { type: 'group_invite', actor_did: 'did:plc:walk', actor_handle: 'walk.groups.test', group_name: 'Riverside Walkers', record: { message: ' We walk\n at noon. ' } }
  eq(N.notificationTitle(invite, 'Someone Else'), 'Riverside Walkers invited you to join', 'the group, not a person’s name')
  eq(N.notificationQuote(invite), 'We walk at noon.')
  eq(N.notificationTitle({ type: 'group_admitted', group_name: 'Crew' }), 'You’re in Crew')
  eq(N.notificationTitle({ type: 'group_requests', group_name: 'Crew', record: { count: 1 } }), 'One person is waiting to join Crew')
  eq(N.notificationTitle({ type: 'group_requests', group_name: 'Crew', record: { count: 3 } }), '3 people are waiting to join Crew')
  eq(NT.textFor({ type: 'group_requests', group_name: 'Crew', record: { count: 2 } }), '2 people are waiting to join Crew')
  eq(NT.targetFor(invite), { kind: 'group', ref: 'walk.groups.test' })
  eq(NT.targetFor({ type: 'group_admitted', actor_did: 'did:plc:crew' }), { kind: 'group', ref: 'did:plc:crew' })
})

// ---------------------------------------------------------------- export
check('Download my data holds every record kind the store loads', () => {
  const doc = exportDocument(state, now)
  for (const k of Object.keys(state)) ok(k in doc, `the export keeps ${k}`)
  const split = exportDocument({ checkins: { value: 'joined' }, checkinSetup: { value: 'public' }, privateCheckins: { value: 'kept' }, privateSettings: { value: 'times' } }, now)
  eq([split.checkins, split.privateCheckins, split.privateSettings], [{ value: 'public' }, { value: 'kept' }, { value: 'times' }], 'each record as it is kept (D-50), never the joined one')
  eq(doc.exportedAt, now.toISOString())
  eq(doc.blocks.length, 2)
  eq(doc.profile.value.displayName, 'Alex Rivera')
  ok(doc.checkinRecords.length > 0)
  const empty = exportDocument({}, now)
  eq([empty.trackers, empty.entriesByTracker, empty.preferences, empty.runningTimer], [[], {}, null, null])
  // Nothing device-local leaks in: the check-in times live in storage only.
  ok(!/"(times|window|remind|later)":/.test(JSON.stringify(doc)), 'no device times, windows or Later in the export (D-1)')
})

check('a joined form row’s CSV has every column, a private one included (D-26)', () => {
  ok(ridePartValue && ridePartValue.entry === rideEntry.uri && !JSON.stringify(ridePartValue).includes('space/did:'), 'the part names its public entry, and no space record')
  ok(rideJoined.part && rideJoined.value.fields.some((f) => f.key === 'hr'), 'the joined row holds hr')
  try {
    pinUnits('metric', PDID)
    const lines = trackerCsv(rideOf(), [rideJoined]).split('\n')
    eq(lines[0], 'date,time,distance (km),moving,hr,calories,note')
    eq(lines[1], '2026-10-17,08:30:00,24.3,62,148,610,', 'Heart rate in its own column, in the schema’s order')
    eq(trackerCsv(rideOf(), [rideEntry]).split('\n')[1], '2026-10-17,08:30:00,24.3,62,,610,', 'an entry with no part leaves it blank')
  } finally {
    unpinUnits()
  }
})

check('a tracker’s JSON lists the public entries without hr, and the parts apart (D-26)', () => {
  const at = new Date('2026-10-18T19:20:00.000Z')
  const plainRow = { uri: `at://${PDID}/app.ethogram.entry/3m4ridexampl2`, rkey: '3m4ridexampl2', value: { ...rideEntry.value, date: '2026-10-16' } }
  const doc = trackerJsonDocument(rideOf(), [rideJoined, plainRow], at)
  eq(Object.keys(doc), ['exportedAt', 'tracker', 'entries', 'parts'])
  eq(doc.entries[0], { rkey: RIDE_RKEY, value: rideEntry.value }, 'the entry exactly as it lives in the PDS')
  eq(doc.entries[1], { rkey: plainRow.rkey, value: plainRow.value })
  ok(!JSON.stringify(doc.entries).includes('"hr"'), 'no hr among the entries')
  eq(doc.parts, [{ rkey: RIDE_RKEY, value: ridePartValue }], 'the part, by the same rkey')
  eq(doc.parts[0].value.fields, [{ key: 'hr', value: 148 }])
  ok(!JSON.stringify(doc).includes('space/did:'), 'neither names a space record')
  // Any other tracker's file is as it was: no parts key.
  const plain = trackerJsonDocument(rideOf(false), [rideEntry], at)
  eq(plain, { exportedAt: at.toISOString(), tracker: { uri: rideOf().uri, value: rideOf(false).value }, entries: [{ rkey: RIDE_RKEY, value: rideEntry.value }] })
})

check('Your data holds the private parts beside the public entries (D-26)', () => {
  const run = state.trackers[0]?.uri
  const withParts = {
    ...state,
    trackers: [...state.trackers, rideOf()],
    entriesByTracker: { ...state.entriesByTracker, [rideOf().uri]: [rideJoined] },
    entryParts: [ridePart],
  }
  const doc = exportDocument(withParts, now)
  eq(doc.entryParts, [ridePart], 'the parts, as the store read them')
  eq(doc.entriesByTracker[rideOf().uri], [FP.publicRow(rideJoined)], 'each entry its public record: no part, no merged hr')
  eq(doc.entriesByTracker[rideOf().uri][0].value, rideEntry.value)
  ok(run && doc.entriesByTracker[run] === state.entriesByTracker[run], 'every other list as the store holds it')
  eq(exportDocument({}, now).entryParts, [], 'none: an empty list')
  // An area's private part (D-27) rides the file the same way, from the store's folderParts.
  const areaPart = { uri: `at:space/${PREVIEW_DID}/app.ethogram.personal/self/${PREVIEW_DID}/app.ethogram.folderPart/${state.folders[0].rkey}`, rkey: state.folders[0].rkey, space: `at:space/${PREVIEW_DID}/app.ethogram.personal/self`, value: { $type: 'app.ethogram.folderPart', folder: state.folders[0].uri, members: state.folders[0].value.members, createdAt: '2026-10-01T09:00:00.000Z' } }
  eq(exportDocument({ ...state, folderParts: [areaPart] }, now).folderParts, [areaPart], 'an area’s parts, as the store read them')
  eq(exportDocument({}, now).folderParts, [], 'no area part: an empty list')
  // The harness's areas variant, once it exists: whatever parts its snapshot
  // holds are in the file, and its folders' XP is its folders alone.
  if (FIXTURE_VARIANTS.includes('areas')) {
    const snap = buildFixture(PREVIEW_DID, now, { variant: 'areas', spacesMode: 'on' }).snapshot
    const d = exportDocument(snap, now)
    ok(Array.isArray(snap.folderParts) && snap.folderParts.length > 0, 'the variant’s snapshot holds an area part (with --spaces)')
    ok(d.folderParts === snap.folderParts, 'the variant’s area parts are in the file')
    eq(deriveStats({ ...snap, now }).folders, (snap.folders || []).length, 'the variant’s folders count is its folders alone')
  }
  ok(exportDocument(state, now).entriesByTracker === state.entriesByTracker, 'no part anywhere: the store’s own map')
  // The harness's private-fields variant, once it exists: its parts are in the
  // file, and no entry there holds a value its part keeps.
  if (FIXTURE_VARIANTS.includes('private-fields')) {
    const snap = buildFixture(PREVIEW_DID, now, { variant: 'metrics,private-fields' }).snapshot
    const d = exportDocument(snap, now)
    for (const k of Object.keys(snap)) ok(k in d, `the export keeps ${k}`)
    ok((snap.entryParts || []).length > 0 && d.entryParts === snap.entryParts, 'the variant’s parts are in the file')
    for (const p of snap.entryParts) {
      const keys = new Set((p.value?.fields || []).map((f) => f.key))
      const e = (d.entriesByTracker[p.value?.tracker] || []).find((r) => r.rkey === p.rkey)
      ok(!e || !(e.value?.fields || []).some((f) => keys.has(f.key)), `entry ${p.rkey} holds none of its part’s values`)
    }
  }
})

check('one tracker\'s CSV: a game is one row per match, its scores at the scoring field\'s scale', () => {
  const game = {
    substrate: 'game',
    uri: 'at://did:plc:x/app.ethogram.game/g',
    value: {
      $type: 'app.ethogram.game',
      name: 'Game night',
      format: 'versus',
      scoring: { key: 'points', aggregation: 'sum', direction: 'high' },
      roundFields: [{ key: 'points', label: 'Points', type: 'number', scale: 1 }],
    },
  }
  const entries = [
    {
      rkey: 'm1',
      value: {
        date: '2026-10-17',
        startedAt: '2026-10-17T19:00:00.000Z',
        endedAt: '2026-10-17T20:10:00.000Z',
        opponent: 'Sam',
        result: 'win',
        value: 215,
        rounds: [
          { index: 0, fields: [{ key: 'points', value: 120 }], oppFields: [{ key: 'points', value: 95 }] },
          { index: 1, fields: [{ key: 'points', value: 95 }], oppFields: [{ key: 'points', value: 80 }] },
        ],
      },
    },
  ]
  const lines = trackerCsv(game, entries).split('\n')
  eq(lines[0], 'date,startedAt,endedAt,opponent,result,score,opponentScore,rounds,note')
  eq(lines[1], '2026-10-17,2026-10-17T19:00:00.000Z,2026-10-17T20:10:00.000Z,Sam,win,21.5,17.5,2,', 'scale 1: 215 stored is 21.5, never the raw 215')
  const cricket = { substrate: 'game', uri: 'at://x', value: { name: 'Darts', entryMode: 'cricket', format: 'versus' } }
  const c = trackerCsv(cricket, [{ rkey: 'c', value: { date: '2026-10-18', rounds: [{ index: 0, fields: [{ key: 'n20', value: 3 }] }, { index: 1, fields: [{ key: 'n20', value: 2 }] }] } }]).split('\n')
  eq(c[1].split(',').slice(5, 8), ['40', '0', '2'], 'cricket: my points after closing 20 and scoring two more')
  const number = trackerCsv({ substrate: 'number', value: { name: 'Run', scale: 1, unit: 'km' } }, [{ value: { date: '2026-10-15', value: 80 } }]).split('\n')
  eq(number[1], '2026-10-15,8,km,,,', 'number keeps its own scale')
})

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
