// You and settings (spec §6 "You" and "Settings", artboard D16; plan P5.5, P6.13, P6.17):
// the words each settings row prints, the choices its sheet offers, the level
// card's figures and note, the badges' look, and the XP breakdown.
//
// PURE. Nothing here reads a store, a service or the DOM; the screens in
// src/screens/you and src/screens/settings pass the store's records in.
// Copy follows spec §7: sentence case, the three visibility words exactly,
// no em dashes, ranks not names.

import { streak as checkinStreak, isValidCheckinId } from './checkin.js'
import { ENGAGEMENT_OPTIONS, engagementLabel } from './engagement.js'
import { BADGES, TITLES, XP, XP_CAPS } from './leveling.js'
import { levelWords } from './levelText.js'
import { VISIBILITY } from './trackerForm.js'
import { SYSTEM_WORDS, systemFromPreference } from './units.js'
import { DEFAULT_TIME_FORMAT, TIME_FORMATS, clockTime } from './timeOfDay.js'
import { carryOnWords, pendingWords } from './accounts.js'

const pad = (n) => String(n).padStart(2, '0')
const validDate = (d) => d instanceof Date && !Number.isNaN(d.getTime())
const dayKeyOf = (d) => `${d.getFullYear()}-${pad(d.getMonth() + 1)}-${pad(d.getDate())}`
const plural = (n, one, many = `${one}s`) => `${n} ${n === 1 ? one : many}`

/* ==========================================================================
   Row values (D16: "Off your profile", "People you follow", "2", "Download")
   ========================================================================== */

/** "Check-ins · 3" (spec §10.9); 'None' with none; '' while the record is unknown. */
export function checkinsWord(count, known = true) {
  if (!known) return ''
  const n = Math.max(0, Number(count) || 0)
  return n ? String(n) : 'None'
}

export function visibilityWord(visibility) {
  return VISIBILITY[visibility === 'public' ? 'public' : 'unlisted'].title
}

/** The two choices for "New trackers start as" (D-6), in the words D10 uses; Public is the app's default. */
export function visibilityChoices() {
  return ['public', 'unlisted'].map((v) => ({
    value: v,
    title: VISIBILITY[v].title,
    description: VISIBILITY[v].description,
    badge: v === 'public' ? 'Default' : undefined,
  }))
}

/** Who can like and reply (preferences.defaultEngagement; absent is Everyone). */
export function engagementOf(preferences) {
  const m = preferences?.defaultEngagement
  return ENGAGEMENT_OPTIONS.some((o) => o.value === m) ? m : 'everyone'
}
export const engagementWord = (mode) => engagementLabel(mode)

/** The engagement choices, each with its line in plain words. */
export function engagementChoices() {
  const lines = {
    everyone: 'Anyone can like and reply.',
    followers: 'Only people who follow you.',
    following: 'Only people you follow.',
    mutuals: 'Only people you follow who follow you back.',
    nobody: 'No new likes or replies.',
  }
  return ENGAGEMENT_OPTIONS.map((o) => ({ value: o.value, title: o.label, description: lines[o.value] || o.help }))
}

/**
 * The account default for who can like and reply is only what a NEW tracker
 * is stamped with (docs/MODERATION.md §2): a viewer reads each tracker's own
 * mode, never this preference, and "Use it for all" stamps every tracker
 * explicitly. The row is D16's one line, so its sheet says what the choice
 * reaches, first, before the options.
 */
export const ENGAGEMENT_SHEET_WORDS = 'New trackers start with this. Each tracker can change it in its own settings.'

/**
 * The toast after "Use it for all": one sentence per mode, so each reads as
 * a sentence ("Anyone can like and reply on all 10 trackers now."), never
 * the option's label dropped into a frame. `n` is how many trackers it
 * stamped.
 */
export function engagementAppliedWords(mode, n) {
  const c = Math.max(0, Math.floor(Number(n) || 0))
  const all = c === 1 ? 'your tracker' : `all ${c} trackers`
  const who = {
    everyone: 'Anyone',
    followers: 'Only people who follow you',
    following: 'Only people you follow',
    mutuals: 'Only people you follow who follow you back',
  }
  if (mode === 'nobody') return `No one can like or reply on ${c === 1 ? 'your tracker' : `any of your ${c} trackers`} now.`
  return `${who[mode] || who.everyone} can like and reply on ${all} now.`
}

/** Show my streak on my profile (D-10, D-16): absent is off. */
export const showStreakOf = (preferences) => preferences?.showStreak === true
export const onOffWord = (on) => (on ? 'On' : 'Off')

/**
 * D-10's one line with the streak setting: the records stay public either
 * way. The row is D16's one line, so its sheet says it, under the choice.
 */
export const STREAK_HONESTY_FULL = 'Check-in records are public, so anyone can still work out your streak.'

/**
 * Settings → Email (backend/api/account/email.js): the newsletter and email
 * notifications, each off until chosen (the newsletter also by its tick on
 * the terms step, utils/terms.js). The sheet names the address, which comes
 * from the account's host at sign-in.
 */
export function emailNewsChoices() {
  return [
    { value: 'on', title: 'On', description: 'Get our newsletter: tips and what’s new in the app, now and then.' },
    { value: 'off', title: 'Off', description: 'No newsletter. We’ll still email you about your account if we need to.' },
  ]
}
export function emailNotificationChoices() {
  return [
    { value: 'on', title: 'On', description: 'Get notifications by email as well as in the app.' },
    { value: 'off', title: 'Off', description: 'Notifications stay in the app.' },
  ]
}
export function emailSheetWords(email) {
  return email ? `Sent to ${email}, the address your account host shares with us. Change it with your account host.` : ''
}

/** Show my streak on my profile: On or Off, each with what it does here. */
export function streakChoices() {
  return [
    { value: 'on', title: 'On', description: 'Your check-in streak shows on your profile in this app.' },
    { value: 'off', title: 'Off', description: 'This app keeps it off your profile.' },
  ]
}

/** The theme row (D-5): System, Light or Dark. */
export const THEME_WORDS = { system: 'System', light: 'Light', dark: 'Dark' }
export function themeWord(choice) {
  return THEME_WORDS[choice] || THEME_WORDS.system
}
export function themeChoices() {
  return [
    { value: 'system', title: 'System', description: 'Follows this device’s light or dark setting.' },
    { value: 'light', title: 'Light', description: 'Always light.' },
    { value: 'dark', title: 'Dark', description: 'Always dark.' },
  ]
}

/**
 * Units (D-24): Metric or Imperial, synced (preferences.units). Until the
 * account chooses, the device's region decides, and that is what shows
 * selected; nothing is written until a choice is made.
 */
export const unitsOf = (preferences) => systemFromPreference(preferences?.units)
export const unitsWord = (system) => SYSTEM_WORDS[system] || SYSTEM_WORDS.metric
export function unitsChoices() {
  return [
    { value: 'metric', title: 'Metric', description: 'km, kg, °C' },
    { value: 'imperial', title: 'Imperial', description: 'mi, lb, °F' },
  ]
}

/**
 * Time format (D-64): 12-hour until the account picks, synced (`timeFormat`).
 * Each choice shows one time of day, written its way.
 */
export const timeFormatOf = (preferences) => (TIME_FORMATS.includes(preferences?.timeFormat) ? preferences.timeFormat : DEFAULT_TIME_FORMAT)
export const TIME_FORMAT_WORDS = { '12h': '12-hour', '24h': '24-hour' }
export const timeFormatWord = (format) => TIME_FORMAT_WORDS[format] || TIME_FORMAT_WORDS[DEFAULT_TIME_FORMAT]
export function timeFormatChoices() {
  return TIME_FORMATS.map((f) => ({ value: f, title: TIME_FORMAT_WORDS[f], description: clockTime('20:30', f) }))
}

/** Keyboard shortcuts (spec §8, D-17, D-49), on this device only: the single keys. The whole list is the shortcuts sheet's (utils/shortcuts.js). */
export function shortcutChoices() {
  return [
    { value: 'on', title: 'On', description: 'N makes a tracker, L logs, / searches, G then a letter goes to a place, and ? lists every key.' },
    { value: 'off', title: 'Off', description: 'No single-key shortcuts. Search and commands, Tab and Enter still reach everything.' },
  ]
}

/** Posting to Bluesky as you log, for every tracker at once (preferences.autoShareEnabled). */
export function autoShareChoices() {
  return [
    { value: 'on', title: 'On', description: 'Trackers set to post to Bluesky do, on your own account.' },
    { value: 'off', title: 'Paused', description: 'Nothing posts, whatever each tracker is set to.' },
  ]
}

/** "2 new" for the unread count, '' with none. */
export function notificationsWord(unread) {
  const n = Math.max(0, Number(unread) || 0)
  return n ? `${n} new` : ''
}

/** "2" blocked accounts, 'None' with none. */
export function blockedWord(count) {
  const n = Math.max(0, Number(count) || 0)
  return n ? String(n) : 'None'
}

/* ==========================================================================
   Pause check-ins (D-1 pausedUntil; the store keeps paused days out of streaks)
   ========================================================================== */

/** The day `n` days after `now`, as a key ('YYYY-MM-DD'), or ''. */
export function dayAfterKey(now, n = 1) {
  if (!validDate(now)) return ''
  return dayKeyOf(new Date(now.getFullYear(), now.getMonth(), now.getDate() + n))
}

/** Local midnight that starts a day key, or null. */
export function startOfDayKey(key) {
  const m = /^(\d{4})-(\d{2})-(\d{2})$/.exec(String(key || ''))
  if (!m) return null
  const d = new Date(Number(m[1]), Number(m[2]) - 1, Number(m[3]))
  return d.getMonth() === Number(m[2]) - 1 && d.getDate() === Number(m[3]) ? d : null
}

/** "Monday 19 October" (the year too when it isn't now's), in the locale. */
export function longDay(d, now, locale) {
  if (!validDate(d)) return ''
  const otherYear = validDate(now) && now.getFullYear() !== d.getFullYear()
  return d.toLocaleDateString(locale, { weekday: 'long', day: 'numeric', month: 'long', ...(otherYear ? { year: 'numeric' } : {}) })
}

/** "Mon 26 Oct": the short day a row has room for. */
export function shortDay(d, now, locale) {
  if (!validDate(d)) return ''
  const otherYear = validDate(now) && now.getFullYear() !== d.getFullYear()
  return d.toLocaleDateString(locale, { weekday: 'short', day: 'numeric', month: 'short', ...(otherYear ? { year: 'numeric' } : {}) })
}

/** Is "Pause check-ins" on at `now`? `{ paused, until: Date | null }`. */
export function pauseOf(checkinsValue, now) {
  const t = Date.parse(checkinsValue?.pausedUntil || '')
  if (!Number.isFinite(t) || !validDate(now) || t <= now.getTime()) return { paused: false, until: null }
  return { paused: true, until: new Date(t) }
}

/** The row's value: 'Off', or "Until Mon 26 Oct" (they come back that day). */
export function pauseWord(pause, now, locale) {
  if (!pause?.paused || !validDate(pause.until)) return 'Off'
  const tomorrow = dayAfterKey(now, 1)
  if (dayKeyOf(pause.until) === tomorrow && !pause.until.getHours() && !pause.until.getMinutes()) return 'Until tomorrow'
  return `Until ${shortDay(pause.until, now, locale)}`
}

/**
 * The "Until" choices (they come back on that day, at midnight):
 * `[{ value, title, description, day }]`, plus 'pick' (a day you choose).
 */
export function pauseChoices(now, locale) {
  const at = (n) => {
    const day = dayAfterKey(now, n)
    return { day, description: `Back on ${longDay(startOfDayKey(day), now, locale)}` }
  }
  return [
    { value: 'tomorrow', title: 'Tomorrow', ...at(1) },
    { value: 'week', title: 'A week from now', ...at(7) },
    { value: 'fortnight', title: 'Two weeks from now', ...at(14) },
    { value: 'pick', title: 'A day you pick', day: '', description: 'Check-ins come back that day.' },
  ]
}

/**
 * When a pause chosen in the sheet ends: the chosen day's local midnight, or
 * `{ error }` when the picked day is missing, not after today, or more than a
 * year out.
 */
export function pauseEnd(choice, pickedDay, now, locale) {
  const opt = pauseChoices(now, locale).find((c) => c.value === choice)
  if (!opt) return { error: 'Choose how long.' }
  const day = choice === 'pick' ? pickedDay : opt.day
  const d = startOfDayKey(day)
  if (!d) return { error: 'Pick a day.' }
  if (day < dayAfterKey(now, 1)) return { error: 'Pick a day after today.' }
  if (day > dayAfterKey(now, 366)) return { error: 'Pick a day within a year.' }
  return { until: d, words: longDay(d, now, locale) }
}

/* ==========================================================================
   The level card (D16) and its streak note
   ========================================================================== */

/**
 * Your current check-in streak: the longest current one across your
 * check-ins (as a profile shows it, D-10), `{ length, unit: 'day' | 'week' }`,
 * or null with none. `deviceFor(id)` is this device's settings for a
 * check-in (its times close yesterday's occurrence; optional).
 */
export function yourStreak(checkinsValue, records = [], now, deviceFor = () => null) {
  if (!validDate(now)) return null
  const list = Array.isArray(checkinsValue?.checkins) ? checkinsValue.checkins : []
  let best = null
  for (const c of list) {
    if (!c || !isValidCheckinId(c.id)) continue
    let st
    try {
      st = checkinStreak(c, records, now, { device: deviceFor(c.id) || undefined, pausedUntil: checkinsValue.pausedUntil, pauses: checkinsValue.pauses })
    } catch {
      continue
    }
    if (st && st.length > 0 && (!best || st.length > best.length)) best = { length: st.length, unit: st.unit === 'week' ? 'week' : 'day' }
  }
  return best
}

/**
 * The level card's note (D16 "23 days checked in · only you see this"): the
 * streak alone. D16's "only you see this" is gone: the records are public
 * (D-10, spec §7), and who sees the streak is the "Show my streak on my
 * profile" row's value, with D-10's line under it, so the note doesn't say
 * it a second time (one fact, one place; one privacy sentence per screen).
 * '' with no streak.
 */
export function streakNote(st) {
  const n = Number(st?.length)
  if (!Number.isFinite(n) || n <= 0) return ''
  const what = st.unit === 'week' ? plural(n, 'week') : plural(n, 'day')
  return `${what} checked in`
}

/**
 * The LevelCard's props from a leveling summary (`useLeveling()`):
 * `{ level, title, xpToNext, nextLevel, progress, label }`. `xpToNext` is the
 * number (the card prints it in the locale's digits); the label is the
 * card's words in the order it prints them, "Level 9, Committed. 340 XP to
 * 10." (WCAG 2.5.3), the XP in the same digits ("1,140").
 */
export function levelCardProps(leveling) {
  const level = Math.max(1, Number(leveling?.level) || 1)
  const w = levelWords({ level, title: leveling?.title, progress: leveling?.progress })
  const has = w.span > 0
  return {
    level,
    title: leveling?.title || '',
    xpToNext: has ? w.left : null,
    nextLevel: level + 1,
    progress: has ? w.into / w.span : 0,
    label: `Level ${level}${leveling?.title ? `, ${leveling.title}` : ''}.${has ? ` ${w.left.toLocaleString()} XP to ${level + 1}.` : ''}`,
  }
}

/** The next title up and the level it comes at, or null at the top: { title, level }. */
export function nextTitle(level) {
  const l = Math.max(1, Number(level) || 1)
  const t = TITLES.find((x) => x.minLevel > l)
  return t ? { title: t.name, level: t.minLevel } : null
}

/** Achievements' level note: "4,160 XP in all · Dedicated at level 10". */
export function levelNote(leveling) {
  const xp = Math.max(0, Number(leveling?.xp) || 0)
  const next = nextTitle(leveling?.level)
  return [`${xp.toLocaleString()} XP in all`, next ? `${next.title} at level ${next.level}` : ''].filter(Boolean).join(' · ')
}

/* ==========================================================================
   Badges (D16's "12 badges"; the achievements gallery, P6.13)
   ========================================================================== */

// Each badge as the new UI draws it: an icon from ui/icons.jsx (its name;
// the screen looks it up) on a label's tint, a sentence-case name, and how
// it is earned in plain words. The legacy emoji in utils/leveling.js#BADGES
// stay in the lexicon-side catalog; the ids are the contract.
const look = (icon, color, name, how) => ({ icon, color, name, how })
const LOOK = {
  firstSteps: look('garden', 'moss', 'First steps', 'Log your first entry.'),
  onFire: look('run', 'brick', 'On fire', 'Keep a streak for 7 days.'),
  unstoppable: look('star', 'plum', 'A month straight', 'Keep a streak for 30 days.'),
  streak100: look('star', 'brick', '100 days straight', 'Keep a streak for 100 days.'),
  streak365: look('star', 'mustard', 'A year straight', 'Keep a streak for 365 days.'),
  centurion: look('count', 'slate', 'Centurion', 'Log 100 entries.'),
  collector: look('form', 'kraft', 'Collector', 'Keep 5 trackers.'),
  finisher: look('flag', 'mustard', 'Finisher', 'Finish a step of a project.'),
  project1: look('project', 'mustard', 'All done', 'Finish every step of a project.'),
  days10: look('calendar', 'moss', '10 days in', 'Log something on 10 different days.'),
  dedicated: look('calendar', 'slate', '30 days in', 'Log something on 30 different days.'),
  days100: look('calendar', 'plum', '100 days in', 'Log something on 100 different days.'),
  days200: look('calendar', 'brick', '200 days in', 'Log something on 200 different days.'),
  days365: look('calendar', 'mustard', '365 days in', 'Log something on 365 different days.'),
  comeback: look('play', 'moss', 'Back at it', 'Log on 7 days in a month, after two weeks away.'),
  goal1: look('check', 'moss', 'First goal', 'Reach a goal that builds up, such as 100 km or 12 books.'),
  goal5: look('check', 'plum', 'Five goals', 'Reach 5 goals that build up.'),
  workouts10: look('strength', 'moss', '10 workouts', 'Log a workout on 10 different days.'),
  workouts50: look('strength', 'slate', '50 workouts', 'Log a workout on 50 different days.'),
  workouts150: look('strength', 'plum', '150 workouts', 'Log a workout on 150 different days.'),
  journal10: look('pencil', 'moss', '10 pages', 'Write in a journal on 10 different days.'),
  journal50: look('pencil', 'slate', '50 pages', 'Write in a journal on 50 different days.'),
  journal150: look('pencil', 'plum', '150 pages', 'Write in a journal on 150 different days.'),
  hours10: look('time', 'moss', '10 hours', 'Track 10 hours on the clock.'),
  hours100: look('time', 'slate', '100 hours', 'Track 100 hours on the clock.'),
  hours500: look('time', 'plum', '500 hours', 'Track 500 hours on the clock.'),
  books1: look('book', 'moss', 'First book', 'Finish a book, kept in Bookhive.'),
  books12: look('book', 'slate', '12 books', 'Finish 12 books, kept in Bookhive.'),
  books24: look('book', 'plum', '24 books', 'Finish 24 books, kept in Bookhive.'),
  films1: look('film', 'moss', 'First film', 'Log a film, kept in Popfeed.'),
  films12: look('film', 'slate', '12 films', 'Log 12 films, kept in Popfeed.'),
  films24: look('film', 'plum', '24 films', 'Log 24 films, kept in Popfeed.'),
  competitor: look('trophy', 'mustard', 'Competitor', 'Join a challenge.'),
  connected: look('people', 'moss', 'Connected', 'Follow 5 people.'),
  analyst: look('amount', 'plum', 'Analyst', 'Make a board of your own.'),
  recruiter: look('invite', 'brick', 'Recruiter', 'Bring one friend to the app.'),
  evangelist: look('share', 'kraft', 'Evangelist', 'Bring 3 friends to the app.'),
  ambassador: look('globe', 'plum', 'Ambassador', 'Bring 10 friends to the app.'),
}

/** `{ id, icon, color, name, how }` for a badge id (an unknown id reads plainly). */
export function badgeLook(id) {
  const b = BADGES.find((x) => x.id === id)
  if (b && LOOK[id]) return { id, ...LOOK[id] }
  return { id, icon: 'star', color: 'grey', name: b?.name || 'A badge', how: b?.desc ? `${b.desc}.` : '' }
}

/** The badge someone else wears, as You and Achievements have it; null for none, or an id the app doesn't know. */
export const wornBadge = (id) => (BADGES.some((b) => b.id === id) ? badgeLook(id) : null)

// What says how far along a badge is, where that isn't its own count: a streak
// is the one going now, however long the last was; coming back has no such count.
const ALONG = { bestStreak: 'streakNow', comebackDays: null }
function alongOf(b, stats) {
  const n = Math.min(Math.floor(Number(stats?.[b.stat in ALONG ? ALONG[b.stat] : b.stat]) || 0), b.at)
  return n > 0 && b.at > 1 ? { n, at: b.at, share: n / b.at, words: `${n.toLocaleString()} of ${b.at.toLocaleString()}` } : null
}

/**
 * The gallery: `{ earned, wear, locked, total, wearing, lost }`, each badge with
 * its look. `earned` is every one earned and `wear` the ones to choose from,
 * both in the catalog's order: of a family (7, 30 and 100 days straight) only
 * the furthest, and the one worn. `locked` is what is still to earn, only the
 * next of each family, the nearest first by `stats` (leveling.js#deriveStats);
 * one begun has `along: { n, at, share, words }` ("24 of 30"). `wearing` is the
 * equipped badge's look when it is
 * still earned, else null (a badge no longer earned is never shown as worn).
 * `lost` is the equipped badge's look when the record still names it but it
 * is no longer earned (its trackers deleted, the people unfollowed; a streak
 * that ended takes nothing back), so the screen can offer to take it off; null
 * otherwise.
 */
export function badgeGallery(earnedIds = [], equipped = '', stats = null) {
  const have = new Set(earnedIds || [])
  const got = BADGES.filter((b) => have.has(b.id))
  const furthest = new Map(got.map((b) => [b.family || b.id, b.id]))
  const next = new Map()
  for (const b of BADGES) if (!have.has(b.id) && !next.has(b.family || b.id)) next.set(b.family || b.id, b)
  const locked = [...next.values()].map((b) => ({ ...badgeLook(b.id), along: alongOf(b, stats) }))
  return {
    earned: got.map((b) => badgeLook(b.id)),
    wear: got.filter((b) => b.id === equipped || furthest.get(b.family || b.id) === b.id).map((b) => badgeLook(b.id)),
    locked: locked.sort((a, b) => (b.along?.share || 0) - (a.along?.share || 0)),
    total: BADGES.length,
    wearing: equipped && have.has(equipped) ? badgeLook(equipped) : null,
    lost: equipped && !have.has(equipped) ? badgeLook(equipped) : null,
  }
}

/** Earned badge ids with the worn one first (You's stack shows the first three). */
export function stackOrder(earned = [], wearing = null) {
  const ids = (earned || []).map((b) => b.id)
  if (!wearing?.id || !ids.includes(wearing.id)) return ids
  return [wearing.id, ...ids.filter((id) => id !== wearing.id)]
}

/** "12 badges", "1 badge", "No badges yet". */
export function badgesWord(n) {
  const c = Math.max(0, Number(n) || 0)
  return c ? plural(c, 'badge') : 'No badges yet'
}

/* ==========================================================================
   How XP was earned (achievements, P6.13)
   ========================================================================== */

const SOURCE_NOUNS = {
  day: ['day', 'days'],
  auto: ['day logged for you', 'days logged for you'],
  week: ['week with 4 days logged', 'weeks with 4 days logged'],
  milestone: ['step finished', 'steps finished'],
  goal: ['goal', 'goals'],
  project: ['project', 'projects'],
  checkpoint: ['checkpoint', 'checkpoints'],
  tracker: ['tracker', 'trackers'],
  folder: ['area', 'areas'],
  groupFolder: ['circle named', 'circles named'],
  challengeCreated: ['challenge started', 'challenges started'],
  challengeJoined: ['challenge joined', 'challenges joined'],
  follow: ['person followed', 'people followed'],
  like: ['like given', 'likes given'],
  referral: ['friend brought in', 'friends brought in'],
}
const SOURCE_TITLES = {
  day: 'Logging',
  auto: 'From other apps',
  week: 'Full weeks',
  milestone: 'Project steps',
  goal: 'Goals reached',
  project: 'Projects finished',
  checkpoint: 'Checkpoints reached',
  tracker: 'Trackers',
  folder: 'Areas',
  groupFolder: 'Circles you named',
  challengeCreated: 'Challenges you started',
  challengeJoined: 'Challenges you joined',
  follow: 'Following',
  like: 'Likes',
  referral: 'Invites',
}

/** Under the breakdown: what a day comes to, which no row can show as a sum. */
export const XP_DAY_NOTE = `The first tracker you log in a day earns ${XP.day[0]} XP, and the next three ${XP.day.slice(1, -1).join(', ')} and ${XP.day.at(-1)}.`

/** Under the breakdown, when a month held more goals, checkpoints and finished projects than earn. */
export const XP_REACHED_NOTE = `Goals, checkpoints and finished projects earn for one a month on each tracker, and ${XP_CAPS.reached} a month in all.`
const REACHED_KEYS = ['goal', 'project', 'checkpoint']
export const reachedCut = (sources = []) => (sources || []).some((r) => REACHED_KEYS.includes(r?.key) && r.of > r.count)

/**
 * What a check-in earned, for its summary: `{ value: '36 XP', rule: '140 to
 * level 8' }`, or null when it earned nothing (its trackers had scored already).
 */
export function earnedWords(xp, leveling) {
  const n = Math.max(0, Math.round(Number(xp) || 0))
  if (!n) return null
  const card = levelCardProps(leveling)
  return { value: `${n.toLocaleString()} XP`, rule: card.xpToNext == null ? '' : `${card.xpToNext.toLocaleString()} to level ${card.nextLevel}` }
}

const DAY_MOST = XP.day.reduce((a, b) => a + b, 0)
// The two rows whose days aren't all worth the same.
const DAY_TAILS = { day: `, up to ${DAY_MOST} XP each`, auto: ', at half XP' }

/**
 * The XP breakdown (`computeXp().sources`) as rows: `[{ key, title, detail,
 * xp, xpText }]`, biggest first: "Logging", "142 days, up to 40 XP each",
 * "4,704 XP"; "Projects", "4 steps finished × 30 XP". Where only the first few
 * of something earn, it says how many: "The first 5 of 12 trackers × 20 XP".
 */
export function xpRows(sources = []) {
  return (sources || [])
    .filter((r) => r && r.count > 0)
    .map((r) => {
      const [one, many] = SOURCE_NOUNS[r.key] || ['time', 'times']
      const n = r.count.toLocaleString()
      // Steps are cut by the day and what was reached by the month, not to the first ones.
      const counted = r.of > r.count ? `${r.key === 'milestone' || REACHED_KEYS.includes(r.key) ? '' : 'The first '}${n} of ${r.of.toLocaleString()} ${many}` : `${n} ${r.count === 1 ? one : many}`
      return {
        key: r.key,
        title: SOURCE_TITLES[r.key] || r.label || 'Other',
        detail: `${counted}${DAY_TAILS[r.key] || (r.each ? ` × ${r.each} XP` : '')}`,
        xp: r.xp,
        xpText: `${Number(r.xp || 0).toLocaleString()} XP`,
      }
    })
    .sort((a, b) => b.xp - a.xp || a.title.localeCompare(b.title))
}

/** The sum of the breakdown, to tell the AppView's total from this device's. */
export const xpRowsTotal = (rows) => (rows || []).reduce((n, r) => n + (Number(r.xp) || 0), 0)

/**
 * Achievements' note when the server's total is over this device's count: it
 * also sees what other people's records add (invites). '' otherwise: a server
 * that is behind isn't counted (leveling.js#ownLeveling).
 */
export function xpDifferenceWords(counted, xp) {
  const here = Math.max(0, Number(counted) || 0)
  const total = Math.max(0, Number(xp) || 0)
  if (total <= here) return ''
  return `This device counts ${here.toLocaleString()} XP. Your total, ${total.toLocaleString()} XP, comes from the server, which also sees what other people’s records add.`
}

/** Where your own XP includes what private spaces earned (`privateXp`): what other people's view leaves out. */
export const PRIVATE_XP_NOTE = 'What you keep in private spaces counts here, but not in the level other people see.'
/** The same on the leaderboard, whose figures are the public ones. */
export const PRIVATE_XP_BOARD_NOTE = 'What you keep in private spaces doesn’t count here.'

/* ==========================================================================
   Sign out
   ========================================================================== */

/**
 * What signing out does to changes still queued on this device (they stay
 * in its outbox, keyed by account, and sync the next time you sign in here;
 * the `unkept` of them it couldn't store are lost), or '' with none queued.
 */
export function signOutWarning(pending, unkept = 0) {
  return pendingWords(pending, unkept, { when: 'the next time you sign in here', back: 'signing back in' })
}

/**
 * Does this device keep check-in settings for the account that signing out
 * deletes (state/checkinDevice.js snapshot: times, windows, reminders,
 * Later)? Signing back in can't bring them back, but for the times where they
 * are kept in the private space (`synced`, D-50): those aren't lost.
 */
export function hasDeviceCheckinSettings(device, synced = false) {
  const has = (o) => !!o && typeof o === 'object' && Object.values(o).some((v) => v && (typeof v !== 'object' || Object.keys(v).length > 0))
  return (synced ? Object.values(device?.checkins || {}).some((c) => c?.remind) : has(device?.checkins)) || has(device?.later)
}

/** The lines that say what signing out forgets on this device: with its check-in times, or where those are synced. */
export const SIGN_OUT_DEVICE_LINE = 'This device forgets your check-in times and anything saved for later. Signing back in won’t bring them back.'
export const SIGN_OUT_SYNCED_LINE = 'This device forgets its reminders and anything saved for later. Signing back in won’t bring them back.'

/**
 * What the sign-out question says: the queued-changes sentence and the
 * device line, each when it applies, and who you carry on as when another
 * account is signed in on this device (`next`, utils/accounts.js), or ''
 * when signing out loses nothing and leaves no one (it then happens at once).
 */
export function signOutMessage(pending, hasDevice, next = null, unkept = 0, synced = false) {
  return [signOutWarning(pending, unkept), hasDevice ? (synced ? SIGN_OUT_SYNCED_LINE : SIGN_OUT_DEVICE_LINE) : '', carryOnWords(next)].filter(Boolean).join(' ')
}

/* ==========================================================================
   Your name (You's head) and someone you blocked
   ========================================================================== */

/**
 * You's head: `{ name, showHandle }`. The name is your app profile's display
 * name, else Bluesky's; with neither it is "@handle" and the handle line
 * under it goes, so the handle isn't said twice.
 */
export function youName(profileValue, session) {
  const dn = String(profileValue?.displayName || session?.displayName || '').trim()
  const handle = session?.handle || ''
  if (dn) return { name: dn, showHandle: !!handle }
  return { name: handle ? `@${handle}` : 'You', showHandle: false }
}

/** "did:plc:preview7…ed7two": a DID short enough for a row. */
export function shortDid(did) {
  const d = String(did || '')
  return d.length > 24 ? `${d.slice(0, 16)}…${d.slice(-6)}` : d
}

/**
 * A blocked account as its row names it: `{ name, sub, who, initials }`.
 * `who` names the account in the Unblock button and the toast, so two rows
 * are never "that account" twice: the display name, else @handle, else the
 * short DID. `initials` stands in on the avatar when there is no name to
 * draw from (two letters of the DID's own part).
 */
export function blockedAccountWords(did, p) {
  const handle = p?.handle || ''
  const dn = p?.displayName || ''
  const who = dn || (handle ? `@${handle}` : shortDid(did))
  const own = String(did || '').split(':').pop() || ''
  return {
    name: who,
    sub: dn && handle ? `@${handle}` : undefined,
    who,
    initials: dn || handle ? undefined : own.slice(0, 2).toUpperCase() || '?',
  }
}

/* ==========================================================================
   Your data (P6.17) and checking for a new version
   ========================================================================== */

/** What "Your data" saves, in plain words (exportData.js#exportDocument holds exactly these). */
export const YOUR_DATA_WORDS =
  'Your trackers and entries, check-ins, areas, challenges, boards, follows, likes, blocks, profile and settings as one file, saved to this device. Your replies aren’t in it yet. Your account keeps it all; this is a copy.'

/** What "Agent access" hands over (utils/agentInstructions.js), in plain words. */
export const AGENT_ACCESS_WORDS = 'Instructions for an AI agent, like Claude, to read your trackers and log to them in your own account. The app isn’t in between.'

/** The sheet's reading: how many trackers the instructions name, or ''. */
export function agentTrackersWords(n) {
  const c = Math.max(0, Math.floor(Number(n) || 0))
  if (!c) return ''
  return c === 1 ? 'They name the one tracker you log by hand.' : `They name the ${c} trackers you log by hand.`
}

/** The sheet's line for the trackers left out because they are in a space, or '' (none). */
export function agentSpaceWords(n) {
  const c = Math.max(0, Math.floor(Number(n) || 0))
  if (!c) return ''
  const which = c === 1 ? 'Your tracker in a space isn’t' : `Your ${c} trackers in a space aren’t`
  return `${which} in them, because what an agent logs is public.`
}

/** The toast after "Check for a new version": true found, false none, null couldn't check. */
export function updateCheckWords(found) {
  if (found === true) return 'A new version is ready. It opens the next time you come back to the app.'
  if (found === false) return 'You have the latest version.'
  return 'Couldn’t check for a new version. Try again later.'
}

/* ==========================================================================
   Who can like and reply, for every tracker at once
   ========================================================================== */

/**
 * The trackers "Use it for all" stamps: those in your public repo. A tracker
 * in a space can't be liked or replied to (its records are off the
 * firehose), so it isn't counted or rewritten. `inSpace(t)` says which.
 */
export function engagementTargets(trackers = [], inSpace = () => false) {
  return (trackers || []).filter((t) => t && !inSpace(t))
}

/* ---- Admin (D-71): the app's own side, for its moderators and admins ---- */

/** The row in Settings and the page's title. */
export const ADMIN_ROW = 'Admin'
/** What anyone else who types one of its addresses is told. */
export const ADMIN_ONLY = Object.freeze({ title: 'This page is for the app’s admins', body: 'Your account isn’t one of them.' })
