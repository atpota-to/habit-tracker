#!/usr/bin/env node
/**
 * check-you — asserts utils/youSettings.js (the words and choices behind You,
 * settings and achievements: D16, plan P5.5, P6.13),
 * utils/youNotifications.js (how a notification row reads, P6.11) and
 * utils/exportData.js (Download my data and one tracker's CSV, P6.17),
 * utils/agentInstructions.js#loggableTrackers (which trackers Agent access
 * names) and hooks/useYouBack.js#backParent (where a page under You says
 * Back goes).
 *
 * Runs against the preview fixture (scripts/preview/fixture.mjs, Alex
 * Rivera's account) at the artboards' moment, Sunday 18 October 2026, 20:20,
 * in en-GB and Europe/London, so the words are the ones D16 prints: "Level 9
 * Committed", "340 XP to 10", "Off your profile", "People you follow", "2".
 *
 *   node scripts/check-you.mjs     → exits 0, prints a line per check
 */
import { spawnSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'
import { readFileSync } from 'node:fs'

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
const { deriveLeveling, cachedDeriveLeveling, levelingFromXp, BADGES } = await import('../src/utils/leveling.js')
const { exportDocument, trackerCsv, exportTrackerCsv } = await import('../src/utils/exportData.js')
const N = await import('../src/utils/youNotifications.js')
const B = await import('../src/hooks/useYouBack.js')
const AI = await import('../src/utils/agentInstructions.js')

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
  eq(Y.visibilityWord(Y.defaultVisibilityOf(prefs)), 'Off your profile')
  eq(Y.engagementWord(Y.engagementOf(prefs)), 'People you follow')
  eq(Y.blockedWord(state.blocks.length), '2')
  eq(Y.checkinsWord(state.checkins.value.checkins.length), '3')
  eq(Y.onOffWord(Y.showStreakOf(prefs)), 'Off')
  eq(Y.pauseWord(Y.pauseOf(state.checkins.value, now), now, L), 'Off')
})

check('row values: the defaults and edge cases', () => {
  eq(Y.defaultVisibilityOf(null), 'unlisted', 'absent means off your profile (D-6)')
  eq(Y.defaultVisibilityOf({ defaultVisibility: 'public' }), 'public')
  eq(Y.defaultVisibilityOf({ defaultVisibility: 'weird' }), 'unlisted')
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
  eq(Y.visibilityChoices().map((c) => c.badge), [undefined, 'Default'], 'D10 marks the app default')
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
    Y.STREAK_HONESTY,
    Y.STREAK_HONESTY_FULL,
    Y.ENGAGEMENT_SCOPE,
    Y.ENGAGEMENT_SHEET_WORDS,
    Y.signOutWarning(1),
    Y.signOutWarning(3),
    Y.signOutMessage(2, true),
    Y.YOUR_DATA_WORDS,
    Y.updateCheckWords(true),
    Y.updateCheckWords(false),
    Y.updateCheckWords(null),
    ...['everyone', 'followers', 'following', 'mutuals', 'nobody'].flatMap((m) => [Y.engagementAppliedWords(m, 1), Y.engagementAppliedWords(m, 10)]),
    Y.xpDifferenceWords(4000, 4160),
    Y.SUPPORT_UNKNOWN_WORDS,
    Y.AGENT_ACCESS_WORDS,
    Y.agentTrackersWords(7),
  ]
  for (const t of texts) {
    ok(!/[—!]/.test(t), `"${t}"`)
    ok(!/\bprivate\b|\bencrypt/i.test(t), `never private or encrypted outside a space: "${t}"`)
  }
  // Agent access's line about trackers in spaces (wave 6e L8): it names where
  // they are, never encrypted, and never calls a group a space.
  const P = 'at://did:plc:me/space/to.atpota.tracker.personal/self'
  const G = 'at://did:plc:rowan/space/to.atpota.tracker.group/3kcrew'
  const H = 'at://did:plc:club/space/to.atpota.tracker.hostedGroup/self'
  const at = (sp, r) => ({ space: sp, uri: `${sp}/did:plc:me/to.atpota.tracker.number/${r}` })
  for (const t of [Y.agentSpaceWords(1), Y.agentSpaceWords(2), Y.agentSpaceWords([at(P, 'a')]), Y.agentSpaceWords([at(G, 'a'), at(H, 'b')]), Y.agentSpaceWords([at(P, 'a'), at(H, 'b')])]) {
    ok(!/[—!']/.test(t) && !/\bencrypt/i.test(t), `"${t}"`)
    ok(!/\bin a space\b|\bspaces\b/.test(t), `never "a space" for where a tracker may be in a group: "${t}"`)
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
check('D16 level card: Level 9 Committed, 340 XP to 10', () => {
  eq(leveling.xp, 4160, 'the fixture derives 4160 XP')
  const p = Y.levelCardProps(leveling)
  eq([p.level, p.title, p.xpToNext, p.nextLevel], [9, 'Committed', 340, 10], 'the XP is a number; the card prints it')
  eq(Math.round(p.progress * 100), 62, 'D16 draws the bar at 62%')
  eq(p.label, 'Level 9, Committed. 340 XP to 10.', 'the words the card prints, in order (WCAG 2.5.3)')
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
    const entry = "import { createElement as h } from 'react'; import { renderToStaticMarkup } from 'react-dom/server'; import LevelCard from './src/ui/LevelCard.jsx'; export const render = (p) => renderToStaticMarkup(h(LevelCard, p));"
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
    const { render } = await import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
    const words = (html) => html.replace(/<[^>]+>/g, ' ').replace(/\s+/g, ' ').trim()
    check('the level card prints the XP it is given, at 1,000 and more to go', () => {
      const big = levelingFromXp(14160)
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
  }
}

check('the next title and the achievements note', () => {
  eq(Y.nextTitle(9), { title: 'Dedicated', level: 10 })
  eq(Y.nextTitle(1), { title: 'Habitual', level: 3 })
  eq(Y.nextTitle(30), null, 'Legendary is the top')
  eq(Y.levelNote(leveling), '4,160 XP in all · Dedicated at level 10')
  eq(Y.levelNote(levelingFromXp(999999)), '999,999 XP in all')
})

check('your streak is the longest current one across your check-ins', () => {
  const st = Y.yourStreak(state.checkins.value, state.checkinRecords, now)
  eq(st, { length: 24, unit: 'day' }, 'Morning has run 24 days by Sunday evening; Evening 23 with tonight to come')
  eq(Y.yourStreak({ checkins: [] }, [], now), null)
  eq(Y.yourStreak(null, [], now), null)
  eq(Y.yourStreak(state.checkins.value, [], now), null, 'no records, no streak')
})

check('the streak note is the streak alone: who sees it is the row\'s (one privacy sentence)', () => {
  eq(Y.streakNote({ length: 23, unit: 'day' }), '23 days checked in')
  eq(Y.streakNote({ length: 1, unit: 'day' }), '1 day checked in')
  eq(Y.streakNote({ length: 6, unit: 'week' }), '6 weeks checked in', 'a weekly count says weeks (spec §10.11)')
  eq(Y.streakNote(null), '')
  eq(Y.streakNote({ length: 0, unit: 'day' }), '')
  ok(!/profile|only you/i.test(Y.streakNote({ length: 3, unit: 'day' })), 'no visibility words in the note')
  ok(Y.STREAK_HONESTY.length <= 32, 'the row line fits one line at phone width')
  ok(/public/.test(Y.STREAK_HONESTY) && /public/.test(Y.STREAK_HONESTY_FULL), 'both forms say the records are public (D-10)')
})

check('who can like and reply says it reaches new trackers only (docs/MODERATION.md §2)', () => {
  ok(/new trackers/i.test(Y.ENGAGEMENT_SCOPE), 'the row names its scope')
  ok(Y.ENGAGEMENT_SCOPE.length <= 32, 'the row line fits one line at phone width')
  ok(/^New trackers start with this\./.test(Y.ENGAGEMENT_SHEET_WORDS) && /its own settings/.test(Y.ENGAGEMENT_SHEET_WORDS), 'the sheet says what the default reaches and where each tracker changes it')
  ok(!/\b(all|every) (your )?trackers\b/i.test(Y.ENGAGEMENT_SCOPE + Y.ENGAGEMENT_SHEET_WORDS), 'neither claims to reach every tracker')
})

check('a page under You names where its way back goes (hooks/useYouBack)', () => {
  const at = (from, key = 'k1') => B.backParent({ key, state: from ? { from } : null }, 'settings')
  eq(at('you'), { parent: { href: '/profile', label: 'You' }, pushed: true }, 'opened from You: back to You, by history')
  eq(at('settings'), { parent: { href: '/settings', label: 'Settings' }, pushed: true }, 'opened from Settings: back to Settings')
  eq(at(null), { parent: { href: '/settings', label: 'Settings' }, pushed: false }, 'opened from anywhere else: a plain link up to its parent')
  eq(at('you', 'default'), { parent: { href: '/profile', label: 'You' }, pushed: false }, 'a reload keeps the words but links up instead of popping')
  eq(B.backParent({ key: 'k', state: { from: 'toString' } }, 'you').parent.label, 'You', 'only the known parents count')
  eq(B.backParent({ key: 'k', state: { from: 'friends' } }, 'you'), { parent: { href: '/profile', label: 'You' }, pushed: false }, 'Achievements from a toast elsewhere reads You and goes there')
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
})

check('the gallery splits earned and locked, and wears only an earned badge', () => {
  const g = Y.badgeGallery(leveling.earnedIds, 'onFire')
  eq(g.earned.map((b) => b.id), ['firstSteps', 'onFire', 'centurion', 'collector', 'finisher', 'dedicated', 'competitor'])
  eq(g.earned.length + g.locked.length, BADGES.length)
  eq(g.wearing?.id, 'onFire')
  eq(Y.badgeGallery(leveling.earnedIds, 'ambassador').wearing, null, 'a badge not earned is not worn')
  eq(Y.badgeGallery(leveling.earnedIds, 'ambassador').lost?.id, 'ambassador', 'but the record still names it: lost, so it can be taken off')
  eq(Y.badgeGallery(leveling.earnedIds, 'onFire').lost, null)
  eq(Y.badgeGallery([], '').wearing, null)
  eq(Y.badgeGallery([], '').lost, null)
  eq(Y.stackOrder(g.earned, g.wearing).slice(0, 3), ['onFire', 'firstSteps', 'centurion'], 'the worn badge leads the stack')
  eq(Y.stackOrder(g.earned, null).slice(0, 2), ['firstSteps', 'onFire'])
  eq(Y.stackOrder(g.earned, Y.badgeLook('ambassador')).slice(0, 1), ['firstSteps'], 'a badge not held never jumps the stack')
  eq(Y.badgesWord(7), '7 badges')
  eq(Y.badgesWord(1), '1 badge')
  eq(Y.badgesWord(0), 'No badges yet')
})

// ---------------------------------------------------------------- XP
check('streak badges are read at the moment given, not the real clock', () => {
  ok(leveling.stats.bestStreak > 0, `the fixture has a streak at its moment (${leveling.stats.bestStreak})`)
  const later = deriveLeveling({ ...state, now: new Date(2027, 2, 1, 12) })
  eq(later.stats.bestStreak, 0, 'months later, with nothing logged since, no streak is current')
  eq(later.xp, leveling.xp, 'XP never depends on the clock (streaks feed badges only)')
})

check('the XP breakdown adds up to the total, biggest first', () => {
  const rows = Y.xpRows(leveling.sources)
  eq(Y.xpRowsTotal(rows), leveling.xp)
  eq(rows[0], { key: 'entry', title: 'Logging', detail: '282 logs × 12 XP', xp: 3384, xpText: '3,384 XP' })
  eq(rows.find((r) => r.key === 'follow').detail, '3 people followed × 6 XP')
  ok(rows.every((r, i) => i === 0 || rows[i - 1].xp >= r.xp), 'sorted')
  eq(Y.xpRows([{ key: 'like', label: 'Likes given', count: 1, xp: 2 }])[0].detail, '1 like given × 2 XP')
  eq(Y.xpRows([]), [])
})

// ---------------------------------------------------------------- sign out
check('sign-out warns about changes still to sync', () => {
  eq(Y.signOutWarning(0), '')
  eq(Y.signOutWarning(1), 'One change hasn’t synced yet. It stays on this device and syncs the next time you sign in here.')
  eq(Y.signOutWarning(3), '3 changes haven’t synced yet. They stay on this device and sync the next time you sign in here.')
})

check('sign-out asks when it would lose this device\'s check-in settings', () => {
  ok(Y.hasDeviceCheckinSettings({ checkins: fx.device?.checkins || { evening: { times: ['20:30'] } }, later: {} }))
  ok(!Y.hasDeviceCheckinSettings({ checkins: {}, later: {} }))
  ok(!Y.hasDeviceCheckinSettings({ checkins: { evening: {} }, later: { evening: {} } }), 'empty entries are nothing to lose')
  ok(Y.hasDeviceCheckinSettings({ checkins: {}, later: { evening: { '2026-10-18': ['at://x'] } } }), 'Later alone counts')
  eq(Y.signOutMessage(0, false), '', 'nothing to lose: no question')
  eq(Y.signOutMessage(0, true), Y.SIGN_OUT_DEVICE_LINE)
  eq(Y.signOutMessage(1, true), `${Y.signOutWarning(1)} ${Y.SIGN_OUT_DEVICE_LINE}`)
  eq(Y.signOutMessage(2, false), Y.signOutWarning(2))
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

check('the support sheet holds Monthly and Yearly back until the status is known, and says when it didn\'t load (wave 6 U11, FE3)', () => {
  const unknown = { known: false, isSupporter: false, showStripe: true }
  eq(Y.supportOfferState({ ...unknown, known: true }), 'offer', 'known: checkout is offered')
  eq(Y.supportOfferState(unknown, { reading: true }), 'checking', 'the read the sheet asked for on opening is out')
  eq(Y.supportOfferState(unknown), 'failed', 'no answer: the status didn’t load')
  eq(Y.supportOfferState(unknown, { reading: true, asked: true }), 'failed', 'Try again pressed: the line stays while it reads')
  eq(Y.supportOfferState({ ...unknown, isSupporter: true }), 'offer', 'a supporter has nothing to sell')
  eq(Y.supportOfferState({ ...unknown, showStripe: false }), 'offer', 'no checkout here: nothing to hold back')
  eq(Y.SUPPORT_UNKNOWN_WORDS, 'Your supporter status didn’t load.')
  const src = readFileSync(new URL('../src/screens/settings/SettingsRows.jsx', import.meta.url), 'utf8')
  ok(/supportOfferState\(support, \{ \.\.\.supportRead, pending: supportOpen && online && supportRead\.done === 0 \}\)/.test(src), 'the sheet asks it')
  // verify:ui6: just opened, before its read goes out, it is checking: never
  // "didn't load" (or a Try again that takes the first focus and then goes).
  eq(Y.supportOfferState(unknown, { pending: true }), 'checking', 'opened, the read not out yet: checking')
  eq(Y.supportOfferState(unknown, { pending: true, asked: true }), 'failed', 'Try again pressed: the line stays')
  // The failure is said by a status region already there, filled just after,
  // once per read that came back (a region mounted with its words isn't read out).
  ok(/<span role="status" className="sr">\s*\{supportSaid\}/.test(src) && /setTimeout\(\(\) => setSupportSaid\(SUPPORT_UNKNOWN_WORDS\), 60\)/.test(src), 'the failure line is announced through a standing status region')
  ok(/\}, \[supportOpen, supportOffer, supportRead\.done\]\)/.test(src), 'again for each read that came back')
  ok(!/className=\{s\.sheetAlert\} role="status"/.test(src), 'not a status mounted with its words in it')
  ok(/support\.showStripe && supportOffer === 'offer' && \(\s*<>\s*<Button ref=\{supportRef\} size="sm" onClick=\{\(\) => support\.support\('monthly'\)\}/.test(src), 'Monthly and Yearly only once it is known')
  ok(/\{SUPPORT_UNKNOWN_WORDS\}/.test(src) && /readSupport\(true\)/.test(src) && /support\.retry\(\)/.test(src), 'the line, and Try again reading the status again')
})

check('the XP note: only a server total over this device\'s count has a reason to give (F3)', () => {
  eq(Y.xpDifferenceWords(4160, 4160), '', 'agreeing totals say nothing')
  ok(/other people’s records/.test(Y.xpDifferenceWords(4160, 4260)), 'the server ahead: what others add (invites)')
  ok(Y.xpDifferenceWords(4160, 4260).startsWith('This device counts 4,160 XP. Your total, 4,260 XP,'), 'both figures, in the locale')
  // useLeveling's max rule shows this device's figure whenever it is the
  // higher, so a count over the total is never on screen with a note: the
  // old "hasn't counted your latest" branch is gone.
  eq(Y.xpDifferenceWords(4172, 4160), '', 'a count over the total says nothing')
  ok(!/hasn’t counted/.test(readFileSync(new URL('../src/utils/youSettings.js', import.meta.url), 'utf8')), 'no words for a total under the count')
})

check('agent access names how many trackers the instructions cover', () => {
  eq(Y.agentTrackersWords(7), 'They name the 7 trackers you log by hand.')
  eq(Y.agentTrackersWords(1), 'They name the one tracker you log by hand.')
  eq(Y.agentTrackersWords(0), '', 'none: no reading')
  eq(Y.agentSpaceWords(0), '', 'none in a space: no line')
  // wave 6e L8: by where they are (utils/groups.js#spacePlace), a group never
  // called a space; a bare count, the places unknown, true of each.
  eq(Y.agentSpaceWords(2), 'Your 2 trackers in your private space or groups aren’t in them, because what an agent logs is public.')
  eq(Y.agentSpaceWords(1), 'Your tracker in your private space or a group isn’t in them, because what an agent logs is public.')
  const P = 'at://did:plc:me/space/to.atpota.tracker.personal/self'
  const G = 'at://did:plc:rowan/space/to.atpota.tracker.group/3kcrew'
  const G2 = 'at://did:plc:imani/space/to.atpota.tracker.group/3kswim'
  const H = 'at://did:plc:club/space/to.atpota.tracker.hostedGroup/self'
  const at = (sp, r) => ({ space: sp, uri: `${sp}/did:plc:me/to.atpota.tracker.number/${r}` })
  const tail = 'in them, because what an agent logs is public.'
  eq(Y.agentSpaceWords([at(P, 'a')]), `Your tracker in your private space isn’t ${tail}`, 'one, in your own')
  eq(Y.agentSpaceWords([at(G, 'a')]), `Your tracker in a private group isn’t ${tail}`, 'one, in a group this app made')
  eq(Y.agentSpaceWords([at(H, 'a')]), `Your tracker in a group isn’t ${tail}`, 'one, in an Open Social group (spec §7)')
  eq(Y.agentSpaceWords([{ uri: `${G}/did:plc:me/to.atpota.tracker.number/x` }]), `Your tracker in a private group isn’t ${tail}`, 'read from its URI')
  eq(Y.agentSpaceWords([at(P, 'a'), at(P, 'b')]), `Your 2 trackers in your private space aren’t ${tail}`, 'several in your own')
  eq(Y.agentSpaceWords([at(G, 'a'), at(G, 'b')]), `Your 2 trackers in a private group aren’t ${tail}`, 'several in one group')
  eq(Y.agentSpaceWords([at(G, 'a'), at(G2, 'b'), at(H, 'c')]), `Your 3 trackers in groups aren’t ${tail}`, 'several in several groups')
  eq(Y.agentSpaceWords([at(P, 'a'), at(H, 'b')]), `Your 2 trackers in your private space and a group aren’t ${tail}`, 'your own and one group')
  eq(Y.agentSpaceWords([at(P, 'a'), at(G, 'b'), at(H, 'c')]), `Your 3 trackers in your private space and groups aren’t ${tail}`, 'your own and groups')
  eq(Y.agentSpaceWords([]), '', 'an empty list: no line')
})

check('agent access never names a tracker in a space (its recipe writes public entries)', () => {
  const space = 'at://did:plc:x/space/to.atpota.tracker.personal/self'
  const ts = [
    { substrate: 'number', uri: 'at://did:plc:x/to.atpota.tracker.number/a', value: { name: 'Water' } },
    { substrate: 'number', uri: `${space}/did:plc:x/to.atpota.tracker.number/b`, value: { name: 'Resting pulse' } },
    { substrate: 'list', uri: 'at://did:plc:x/to.atpota.tracker.list/c', space, value: { name: 'Group notes' } },
  ]
  eq(AI.loggableTrackers(ts).map((t) => t.value.name).join(','), 'Water', 'only the public repo’s tracker')
  eq(AI.spaceTrackersLeftOut(ts).map((t) => t.value.name).join(','), 'Resting pulse,Group notes', 'the two left out for their space, so the sheet can say so')
  eq(AI.spaceTrackersLeftOut([{ ...ts[1], value: { ...ts[1].value, archivedAt: '2026-10-01' } }]).length, 0, 'an archived one would be left out anyway')
  const doc = AI.buildSkillFile({ handle: 'x.test', did: 'did:plc:x', trackers: ts })
  ok(doc.includes('Water') && !doc.includes('Resting pulse') && !doc.includes('Group notes') && !doc.includes('/space/'), 'the file names neither of them nor any space URI')
})

check('"Use it for all" leaves trackers in a space out', () => {
  const ts = [{ uri: 'at://did:plc:x/to.atpota.tracker.number/a' }, { uri: 'at://did:plc:x/space/to.atpota.tracker.personal/self/did:plc:x/to.atpota.tracker.number/b' }]
  eq(Y.engagementTargets(ts, (t) => t.uri.includes('/space/')).length, 1)
  eq(Y.engagementTargets(null).length, 0)
})

check('a failed version check never says "latest"', () => {
  ok(/ready/.test(Y.updateCheckWords(true)))
  ok(/latest/.test(Y.updateCheckWords(false)))
  ok(/Couldn’t check/.test(Y.updateCheckWords(null)) && !/latest/.test(Y.updateCheckWords(null)))
  ok(!/everything/i.test(Y.YOUR_DATA_WORDS) && /replies/i.test(Y.YOUR_DATA_WORDS), 'Your data says what the file holds, and what it doesn\'t')
})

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

// ---------------------------------------------------------------- export
check('Download my data holds every record kind the store loads', () => {
  const doc = exportDocument(state, now)
  for (const k of Object.keys(state)) ok(k in doc, `the export keeps ${k}`)
  eq(doc.exportedAt, now.toISOString())
  eq(doc.blocks.length, 2)
  eq(doc.profile.value.displayName, 'Alex Rivera')
  ok(doc.checkinRecords.length > 0)
  const empty = exportDocument({}, now)
  eq([empty.trackers, empty.entriesByTracker, empty.preferences, empty.runningTimer], [[], {}, null, null])
  // Nothing device-local leaks in: the check-in times live in storage only.
  ok(!/"(times|window|remind|later)":/.test(JSON.stringify(doc)), 'no device times, windows or Later in the export (D-1)')
})

check('one tracker\'s CSV: a game is one row per match, its scores at the scoring field\'s scale', () => {
  const game = {
    substrate: 'game',
    uri: 'at://did:plc:x/to.atpota.tracker.game/g',
    value: {
      $type: 'to.atpota.tracker.game',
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

check('one tracker\'s CSV: text a spreadsheet would run stays text, and the file says it is UTF-8', () => {
  const list = { substrate: 'list', uri: 'at://did:plc:x/to.atpota.tracker.list/l', value: { name: 'Journal' } }
  const lines = trackerCsv(list, [{ value: { date: '2026-10-15', title: 'a\rb', note: '=HYPERLINK("http://x","y")', choice: '@SUM(1)' } }]).split('\n')
  eq(lines[1], `2026-10-15,,"a\rb","'=HYPERLINK(""http://x"",""y"")",'@SUM(1)`, 'a formula gets a leading quote; a lone return is quoted')
  const weight = trackerCsv({ substrate: 'number', value: { name: 'Weight', scale: 1, unit: 'kg' } }, [{ value: { date: '2026-10-15', value: -4, note: '-0.4' } }, { value: { date: '2026-10-16', value: 5, note: '+ a walk' } }]).split('\n')
  eq([weight[1], weight[2]], ['2026-10-15,-0.4,kg,-0.4,,', "2026-10-16,0.5,kg,'+ a walk,,"], 'a number, or text that is only a number, stays as it is')
  const was = { Blob: globalThis.Blob, document: globalThis.document, create: URL.createObjectURL, revoke: URL.revokeObjectURL }
  let saved = ''
  try {
    globalThis.Blob = class {
      constructor(parts) {
        saved = parts.join('')
      }
    }
    globalThis.document = { createElement: () => ({ click() {}, remove() {} }), body: { appendChild() {} } }
    URL.createObjectURL = () => 'blob:x'
    URL.revokeObjectURL = () => {}
    exportTrackerCsv(list, [])
  } finally {
    globalThis.Blob = was.Blob
    globalThis.document = was.document
    URL.createObjectURL = was.create
    URL.revokeObjectURL = was.revoke
  }
  eq([saved.charCodeAt(0), saved.slice(1, 5)], [0xfeff, 'date'], 'the download starts with a byte order mark, then the header')
})

check('a tracker in a space earns no XP and no badge (docs/SPACES.md: the AppView cannot see it)', () => {
  const sp = 'at://did:plc:me/space/to.atpota.tracker.personal/self'
  const t = { uri: `${sp}/did:plc:me/to.atpota.tracker.number/p1`, substrate: 'number', space: sp, value: { name: 'Private', goal: { type: 'streak', cadence: { frequency: 'daily' } } } }
  const days = Array.from({ length: 30 }, (_, i) => {
    const d = new Date(now)
    d.setDate(d.getDate() - i)
    const date = `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
    return { rkey: date, value: { date, value: 1 } }
  })
  const proj = { uri: `${sp}/did:plc:me/to.atpota.tracker.project/p2`, substrate: 'project', space: sp, value: { milestones: [{ id: 'a', done: true }] } }
  const group = 'at://did:plc:me/space/to.atpota.tracker.group/3grp'
  const withSpace = {
    ...state,
    now,
    trackers: [...state.trackers, t, proj],
    entriesByTracker: { ...state.entriesByTracker, [t.uri]: days },
    folders: [...(state.folders || []), { uri: `${sp}/did:plc:me/to.atpota.tracker.folder/f`, value: {} }],
    challenges: [...(state.challenges || []), { uri: `${group}/did:plc:me/to.atpota.tracker.challenge/c`, value: {} }],
    participations: [...(state.participations || []), { uri: `${group}/did:plc:me/to.atpota.tracker.challengeParticipant/p`, value: { challenge: `${group}/did:plc:me/to.atpota.tracker.challenge/c` } }],
  }
  const lv = deriveLeveling(withSpace)
  eq([lv.xp, lv.level], [leveling.xp, leveling.level], 'the same XP and level as without it')
  eq(lv.earnedIds, leveling.earnedIds, 'the same badges')
  eq(lv.stats.trackers, leveling.stats.trackers, 'its trackers are not counted')
})

// ------------------------------------------- parity with sql/025's levels view
// The AppView's trackerapp_levels (sql/025) counts what another client may
// have written to farm XP once: entries one per (tracker, day, auto) for
// every substrate, follows and likes one per subject, `auto`, `backfill` and
// a step's `done` only when exactly true. The local derivation must give the
// same figures, or the level jumps when the AppView answers.
check('leveling counts as sql/025 does: duplicates once, flags only when true', () => {
  const me = 'did:plc:other'
  const num = { uri: `at://${me}/to.atpota.tracker.number/n`, substrate: 'number', value: { name: 'Pushups' } }
  const list = { uri: `at://${me}/to.atpota.tracker.list/l`, substrate: 'list', value: { name: 'Diary' } }
  const proj = { uri: `at://${me}/to.atpota.tracker.project/p`, substrate: 'project', value: { name: 'Shed', milestones: [{ id: 'a', done: true }, { id: 'b', done: 'true' }, { id: 'c', done: true, trackerUri: '' }, { id: 'd', done: true, trackerUri: null }, 'step', null] } }
  const e = (rkey, date, extra = {}) => ({ rkey, value: { date, value: 1, ...extra } })
  const s = deriveLeveling({
    now,
    trackers: [num, list, proj],
    entriesByTracker: {
      [num.uri]: [e('t1', '2026-10-01'), e('t2', '2026-10-01'), e('t3', '2026-10-01'), e('t4', '2026-10-01', { auto: true }), e('t5', '2026-10-02', { auto: 'yes' }), e('t6', '2026-10-03', { backfill: 'yes' }), e('t7', '2026-10-04', { backfill: true })],
      [list.uri]: [e('l1', '2026-10-01'), e('l2', '2026-10-01')],
    },
    follows: [{ value: { subject: 'did:a' } }, { value: { subject: 'did:a' } }, { value: { subject: 'did:b' } }, { value: {} }],
    likes: [{ value: { subject: 'at://x/1' } }, { value: { subject: 'at://x/1' } }, { value: { subject: 'at://x/2' } }],
  }).stats
  eq([s.entries, s.autoEntries], [4, 1], 'three rows on one day are one manual entry; auto: "yes" is manual; backfill: "yes" still counts; backfill: true never does')
  eq(s.activeDays, 3, 'the days with a counted entry')
  eq(s.milestones, 2, 'a step counts when done is exactly true and it names no tracker')
  eq([s.follows, s.likes], [2, 2], 'one per subject, and a follow naming nobody counts nothing')
  // The app's own data already writes one of each, so its figures are unchanged.
  eq(leveling.xp, 4160, 'the fixture still derives 4160 XP')
})

// What the view counts is what the consumer stored (jetstream-consumer's
// mapper.js): a date that isn't a real day is NULL, a subject that isn't
// text is NULL, and every public participant record is a row.
check('leveling reads a record as the consumer stores it', () => {
  const me = 'did:plc:other'
  const num = { uri: `at://${me}/to.atpota.tracker.number/n`, substrate: 'number', value: { name: 'Pushups' } }
  const e = (rkey, date) => ({ rkey, value: { date, value: 1 } })
  const group = 'at://did:plc:owner/space/to.atpota.tracker.group/3grp'
  const s = deriveLeveling({
    now,
    trackers: [num],
    entriesByTracker: { [num.uri]: [e('a', '2026-10-01'), e('b', '2026-10-1'), e('c', '2026-02-30'), e('d', '10/01/2026'), e('e', 20261001)] },
    follows: [{ value: { subject: { did: 'did:a' } } }, { value: { subject: 'did:b' } }, { value: { subject: 7 } }, { value: { subject: '7' } }],
    likes: [{ value: { subject: { uri: 'at://x/1', cid: 'bafy' } } }, { value: { subject: { uri: 'at://x/2', cid: 'bafy' } } }, { value: { subject: 'at://x/3' } }],
    participations: [
      { uri: `at://${me}/to.atpota.tracker.challengeParticipant/p1`, value: { challenge: `${group}/did:plc:owner/to.atpota.tracker.challenge/c` } },
      { uri: `at://${me}/to.atpota.tracker.challengeParticipant/p2`, value: { challenge: 'at://did:plc:owner/to.atpota.tracker.challenge/d' } },
      { uri: `${group}/${me}/to.atpota.tracker.challengeParticipant/p3`, value: { challenge: `${group}/did:plc:owner/to.atpota.tracker.challenge/c` } },
    ],
  }).stats
  eq([s.entries, s.activeDays], [2, 1], 'a date that is not a real YYYY-MM-DD is no date: one dateless row and no active day')
  eq([s.follows, s.likes], [2, 1], 'a strongRef or other object subject counts nothing; 7 and "7" are one subject')
  eq(s.challengesJoined, 2, 'a public join counts even when it names a challenge in a space; one in a space does not')
})

check('a self-referral earns nothing: the count injected is the AppView\'s, which leaves it out', () => {
  // Referrals are other people's records; useLeveling injects
  // trackerapp_referrals' count, which sql/025 counts without a referral
  // naming its own writer. The account's own referral record never scores.
  const own = deriveLeveling({ ...state, now, referral: { value: { referrer: PREVIEW_DID } } })
  eq([own.xp, own.stats.referrals], [leveling.xp, leveling.stats.referrals], 'the account’s own referral record adds nothing')
  eq(deriveLeveling({ ...state, now, referrals: 2 }).xp - deriveLeveling({ ...state, now, referrals: 0 }).xp, 200, 'each counted referral is 100 XP')
})

check('cachedDeriveLeveling gives deriveLeveling\'s answer through writes, a new day and edits', () => {
  let s = { ...state, now, referrals: 1 }
  const sameAnswer = (what) => eq(cachedDeriveLeveling(s), deriveLeveling(s), what)
  sameAnswer('the fixture')
  const first = cachedDeriveLeveling(s)
  ok(cachedDeriveLeveling({ ...s }) === first, 'the same store: the same answer, not worked out again')
  const t = s.trackers.find((x) => (s.entriesByTracker[x.uri] || []).length)
  const write = (value) => {
    s = { ...s, entriesByTracker: { ...s.entriesByTracker, [t.uri]: [...s.entriesByTracker[t.uri], value] } }
  }
  write({ rkey: 'w1', value: { date: '2026-10-18', value: 1 } })
  sameAnswer('after a log')
  write({ rkey: 'w2', value: { date: '2026-10-18', value: 1, auto: true } })
  sameAnswer('after an auto entry')
  s = { ...s, entriesByTracker: { ...s.entriesByTracker, [t.uri]: s.entriesByTracker[t.uri].slice(0, -2) } }
  sameAnswer('after both are deleted')
  eq(cachedDeriveLeveling(s).xp, leveling.xp + 100, 'back to the fixture, with its referral')
  s = { ...s, now: new Date(2026, 9, 25, 9) }
  sameAnswer('a week on (streaks read at the new day)')
  s = { ...s, trackers: s.trackers.map((x) => (x === t ? { ...x, value: { ...x.value, goal: { type: 'streak', cadence: { frequency: 'daily' } } } } : x)) }
  sameAnswer('a tracker given a streak goal')
  s = { ...s, follows: [...(s.follows || []), { value: { subject: 'did:plc:someone' } }], likes: [...(s.likes || []), { value: { subject: 'at://x/1' } }] }
  sameAnswer('a follow and a like')
  s = { ...s, referrals: 3 }
  sameAnswer('more referrals')
})

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
