// First run's plan (pure; plan P6.2, artboards D0a, D0b, data-map §6.13):
// from what was picked and answered to what gets written.
//
//   alreadyTracking(idea, trackers)   the tracker a replay already has for an idea
//   startVisibility(idea, def)        'public' | 'unlisted' an idea starts on, or
//                                     null: a health one is picked (D-35)
//   spaceOffered(idea)                may it be kept in a private space? (never
//                                     Books, Films or Coffee, D-31)
//   visibilityFor(idea, choice, def, { spaces })
//                                     who sees it: what was chosen ('public',
//                                     'unlisted' or 'space'), else its start
//   whoChoices(idea, { spaces })      the menu's values, in order
//   libraryLockLine(ideas, { spaces }) why Books, Films or Coffee has no private space
//   stillToPick(ideas, visOf, have)   the picks nobody has said who can see
//   planCheckins(ideas, times, opts)  which check-in asks which idea (D-11: the
//                                     Morning and Evening `times` check-ins),
//                                     and who can see each new one (D-50)
//   joinSentence(plan)                D0b's line under the times
//   checkinsLine(plan)                what anyone can see of the check-ins it
//                                     makes or adds to; '' with none
//   checkinRows(plan)                 the check-ins whose Who can see it is asked
//   checkinsToPick(plan)              the ones Finish waits for
//   spaceMeans({ trackers, checkins }) the lock line over the menus
//   seedItemsFor(ideas, vis, opts)    seedOnboarding's items (createTracker
//                                     fields, and the space one goes to)
//   checkinWrites(plan, uris, cfg)    create or extend each check-in, never twice
//   firstCheckin(plan, now)           what "First check-in" opens, and its words
//   pickedWords(n)                    "4 picked"
//   existingCheckin(cfg, planId)      the account's Evening or Morning, if any
//   startTimes(cfg, deviceFor)        D0b's boxes on a replay: what exists, at its time
//   deviceTimesWrite(w, have, cur)    this device's times to write for a check-in, or null
//   areaWrites(areas, uris, opts)     make or extend each area (D-27), never twice
//
// Which areas first run makes, and its line about them, are utils/areas.js's
// (firstRunAreas, firstRunAreasLine): this only turns them into writes.
//
// No React, no store: scripts/check-welcome.mjs covers it.

import { buildFields, draftFromPreset } from './trackerDraft.js'
import { emojiFor } from './trackerGlyph.js'
import { colourForEmoji, wordMark } from './trackerMark.js'
import { SECONDS_PER_CARD } from './checkin.js'
import { listWords, timeWords } from './homeModel.js'
import { areaFolders, canJoinArea } from './areas.js'
import { isHealthRecord } from './healthData.js'
import { isAtUri } from './spaceUri.js'
import { pastFor, trackedSuggestion } from './appSuggestions.js'
import { libraryById, libraryOfConnection } from './library.js'
import { isPersonalSpaceUri } from './fieldPrivacy.js'
import { isPrivateCheckin, mayAskAbout } from './privateCheckins.js'
import { listPrivacyLine } from './checkinSetup.js'

export const CHECKIN_TIMES = {
  evening: { id: 'evening', name: 'Evening', label: 'Evenings', time: '20:30' },
  morning: { id: 'morning', name: 'Morning', label: 'Mornings', time: '07:00' },
}

const NUMBER_WORDS = ['no', 'one', 'two', 'three', 'four', 'five', 'six', 'seven', 'eight', 'nine', 'ten']
/** "four" up to ten, then the digits. */
export const numberWord = (n) => NUMBER_WORDS[n] || String(n)
const cap = (s) => (s ? s[0].toUpperCase() + s.slice(1) : s)
const norm = (s) => String(s || '').trim().toLowerCase().replace(/\s+/g, ' ')
const live = (t) => t && !t.value?.archivedAt

/** "4 picked", "Nothing picked yet". */
export function pickedWords(n) {
  return n > 0 ? `${n} picked` : 'Nothing picked yet'
}

/**
 * A replay (Settings, data-map §6.13) must not seed a second Water: the live
 * tracker with the idea's name and kind, or null.
 */
export function alreadyTracking(idea, trackers) {
  // One suggested from another app (D-45) is already tracked by whatever
  // counts the same records, under any name.
  const counting = trackedSuggestion(idea, trackers)
  if (counting) return counting
  const name = norm(idea?.label)
  const substrate = idea?.preset?.substrate
  if (!name) return null
  return (trackers || []).find((t) => live(t) && norm(t.value?.name) === name && (t.substrate || null) === substrate) || null
}

/**
 * Who sees an idea at first (D0b): the account's default (`accountDefault`,
 * trackerStore.getDefaultVisibility), and for a health one (Sleep, Mood,
 * Weight, a typed "Migraines") nobody has said yet, null (D-35).
 */
export function startVisibility(idea, accountDefault) {
  if (isHealthRecord({ ...idea?.preset, name: idea?.label })) return null
  return accountDefault === 'public' ? 'public' : 'unlisted'
}

/**
 * May an idea be kept in a private space? Anything but Books, Films and
 * Coffee (D-31, D-82): their records are another app's, public there whatever
 * the tracker says, and a space tracker could never name them.
 */
export function spaceOffered(idea) {
  return !!idea && !libraryOfConnection(idea.preset?.connection)
}

/**
 * What the third choice means, said once over the list beside
 * trackerForm.js#VISIBILITY_MEANS, which says the first two. The step adds
 * SPACE_COPY.notEncrypted after it, so this never says "encrypted". Here a
 * private space is always your own (New tracker's card says "Only you. It
 * can't be moved out later." of the same one).
 */
export const SPACE_MEANS = 'A private space keeps it to only you, and it can’t be moved out later.'

/**
 * The same line by what the menus under it are: SPACE_MEANS over trackers
 * alone. A check-in can be made public again later (D-50), so where one has
 * the choice too the line says only a tracker stays. '' where no menu offers
 * a space.
 */
export function spaceMeans({ trackers = false, checkins = false } = {}) {
  if (trackers && checkins) return 'A private space keeps it to only you. A tracker can’t be moved out of one later.'
  if (checkins) return 'A private space keeps it to only you.'
  return trackers ? SPACE_MEANS : ''
}

/**
 * The values of an idea's Who can see it, in order: 'public', 'unlisted',
 * and 'space' where spaces work here (`spaces`) and it may go in one.
 */
export function whoChoices(idea, { spaces = false } = {}) {
  return spaces && spaceOffered(idea) ? ['public', 'unlisted', 'space'] : ['public', 'unlisted']
}

/**
 * Why a pick's menu has no third word where the others do (a lock and its
 * reason, spec 7): "Books can’t go in a private space: it’s kept in
 * Bookhive, where anyone can see it." Only where spaces work here (`spaces`):
 * elsewhere no menu has the word, and there is nothing to explain. '' with
 * none kept in another app among `ideas`.
 */
export function libraryLockLine(ideas, { spaces = false } = {}) {
  if (!spaces) return ''
  const list = (ideas || []).filter((i) => i && !spaceOffered(i))
  if (!list.length) return ''
  const apps = [...new Set(list.map((i) => libraryById(libraryOfConnection(i.preset?.connection))?.app).filter(Boolean))]
  const one = list.length === 1
  return `${listWords(list.map((i) => i.label))} can’t go in a private space: ${one ? 'it’s' : 'they’re'} kept in ${listWords(apps)}, where anyone can see ${one ? 'it' : 'them'}.`
}

/**
 * Who sees an idea: what was chosen on D0b (`choice`), else where it starts
 * (startVisibility; null for a health one nobody has answered). A private
 * space chosen where it isn't offered any more (spaces stopped working
 * between the press and Finish) is null too, for any idea: it is asked
 * again, never made Public because that is where it would have started.
 */
export function visibilityFor(idea, choice, accountDefault, { spaces = false } = {}) {
  if (choice === 'space') return whoChoices(idea, { spaces }).includes('space') ? 'space' : null
  if (choice === 'public' || choice === 'unlisted') return choice
  return startVisibility(idea, accountDefault)
}

/**
 * The ideas first run can't finish without an answer for, in pick order:
 * `visibilityOf(idea)` is null. One a replay already tracks (`have`) makes
 * nothing, so it isn't asked.
 */
export function stillToPick(ideas, visibilityOf, have = () => false) {
  return (ideas || []).filter((i) => i && !have(i) && !visibilityOf(i))
}

/**
 * Which check-in asks which idea. `times` is { evening: { on, time },
 * morning: { on, time } }. With both on, an idea goes to its own `slot`
 * (Sleep, Meditation, Weight in the morning), and if that leaves one empty
 * everything goes to the other; with one on, it asks everything; with none,
 * nothing (D-15: Trackers logs every one directly). Ideas no check-in can ask
 * (it counts itself, a project) are `left`.
 *
 * Who can see a check-in (D-50). One this step makes is Public, or kept in
 * your private space where that can be kept (`privateOk`): by its own choice
 * (`chosen`: { evening: 'space' }), or because a pick kept in a private space
 * (`inSpace(idea)`) joins it, which decides it. One the account already has
 * (`config`, on a replay) stays as it is: a private pick joins it only when
 * it is private. A private pick no check-in can take is `apart`, asked by
 * none, as one in a group's space (`inSpace` says 'group') always is.
 *
 * Returns { checkins: [{ id, name, time, ideas, who, choices, private?,
 * because? }], left, askable, apart } with the evening first. `who` is
 * 'public' or 'space', or null for one chosen private where that can't be
 * kept any more: it is asked again, never made Public instead. `choices` are
 * its menu's values: none for a check-in the account already has or where a
 * private one can't be kept, 'space' alone where a private pick decides it
 * (`because`: those picks).
 */
export function planCheckins(ideas, times = {}, { inSpace = () => false, privateOk = false, config = null, chosen = null } = {}) {
  const list = (ideas || []).filter(Boolean)
  const had = { evening: existingCheckin(config, 'evening'), morning: existingCheckin(config, 'morning') }
  const both = !!(times.evening?.on && times.morning?.on)
  const slotOf = (i) => (both ? i.slot === 'morning' : times.morning?.on) ? 'morning' : 'evening'
  const takes = (k) => privateOk && (!had[k] || isPrivateCheckin(had[k]))
  const apart = list.filter((i) => inSpace(i) && (inSpace(i) === 'group' || !takes(slotOf(i))))
  const open = list.filter((i) => !apart.includes(i))
  const askable = open.filter((i) => i.asked !== false)
  const left = open.filter((i) => i.asked === false)
  const on = ['evening', 'morning'].filter((k) => times[k]?.on)
  const groups = { evening: [], morning: [] }
  if (on.length === 2) {
    for (const i of askable) groups[i.slot === 'morning' ? 'morning' : 'evening'].push(i)
    if (!groups.morning.length) groups.evening = askable
    else if (!groups.evening.length) groups.morning = askable
  } else if (on.length === 1) {
    groups[on[0]] = askable
  }
  const checkins = on
    .map((k) => ({ id: CHECKIN_TIMES[k].id, name: CHECKIN_TIMES[k].name, time: times[k]?.time || CHECKIN_TIMES[k].time, ideas: groups[k] }))
    .filter((c) => c.ideas.length)
    .map((c) => {
      const have = had[c.id]
      const because = c.ideas.filter((i) => inSpace(i))
      const said = !have && chosen?.[c.id] === 'space'
      // Said private where it can't be kept (spaces stopped working since): nobody's answer yet.
      const who = have ? (isPrivateCheckin(have) ? 'space' : 'public') : because.length ? 'space' : said ? (privateOk ? 'space' : null) : 'public'
      const choices = have ? [] : because.length ? ['space'] : privateOk ? ['public', 'space'] : said ? ['public'] : []
      return { ...c, who, choices, ...(who === 'space' ? { private: true } : {}), ...(because.length ? { because } : {}) }
    })
  return { checkins, left, askable, apart }
}

// "Sleep and Weight", or "Four" past three names.
const who = (ideas) => (ideas.length <= 3 ? listWords(ideas.map((i) => i.label)) : cap(numberWord(ideas.length)))
const joins = (n) => (n === 1 ? 'joins' : 'join')

/**
 * D0b's line under the times: who joins which check-in, then what stays on
 * Trackers. "All four join the evening check-in. You can move any of them
 * later." With only what no check-in can ask: "Songs played and Books stay
 * on Trackers, with nothing for a check-in to ask." One kept in a private
 * space is said last: "Mood is private, so the evening check-in is too.", or
 * "Mood stays on Trackers: a public check-in can’t ask about a private
 * tracker." '' with nothing picked.
 */
export function joinSentence(plan) {
  const cs = plan?.checkins || []
  const left = plan?.left || []
  const apart = plan?.apart || []
  const parts = []
  if (cs.length === 1) {
    const [c] = cs
    const n = c.ideas.length
    const subject = n === 1 ? c.ideas[0].label : n === 2 ? 'Both' : `All ${numberWord(n)}`
    parts.push(`${subject} ${joins(n)} the ${c.name.toLowerCase()} check-in.`)
  } else if (cs.length === 2) {
    const morning = cs.find((c) => c.id === 'morning') || cs[1]
    const evening = cs.find((c) => c !== morning)
    const m = morning.ideas
    const e = evening.ideas
    parts.push(`${who(m)} ${joins(m.length)} the ${morning.name.toLowerCase()} check-in.`)
    parts.push(`${e.length <= 3 ? who(e) : `The other ${numberWord(e.length)}`} ${joins(e.length)} the ${evening.name.toLowerCase()} one.`)
  } else if ((plan?.askable || []).length) {
    parts.push('No check-in for now. Each one logs in one tap from Trackers.')
  } else if (left.length) {
    // Only what no check-in can ask (it counts itself, a project): the times
    // above make no check-in, and the line says so. Common once suggestions
    // from other apps are picked alone (D-45).
    const n = left.length
    parts.push(`${n <= 3 ? who(left) : `All ${numberWord(n)}`} ${n === 1 ? 'stays' : 'stay'} on Trackers, with nothing for a check-in to ask.`)
  }
  if (left.length && cs.length) parts.push(`${who(left)} ${left.length === 1 ? 'stays' : 'stay'} on Trackers.`)
  if (cs.length) parts.push(cs.reduce((n, c) => n + c.ideas.length, 0) === 1 ? 'You can move it later.' : 'You can move any of them later.')
  const secret = cs.filter((c) => c.because?.length)
  if (secret.length) {
    const names = [...new Set(secret.flatMap((c) => c.because))]
    const which = secret.length > 1 ? 'both check-ins are' : `the ${secret[0].name.toLowerCase()} check-in is`
    parts.push(`${names.length <= 3 ? who(names) : `${cap(numberWord(names.length))} of them`} ${names.length === 1 ? 'is' : 'are'} private, so ${which} too.`)
  }
  // Last, after "You can move it later": that is about the check-ins, and
  // one in a private space can't be moved out of it. Not after "No check-in
  // for now", which already says each one is logged from Trackers.
  if (apart.length && (cs.length || !(plan?.askable || []).length)) {
    const n = apart.length
    parts.push(`${n <= 3 ? who(apart) : `${cap(numberWord(n))} of them`} ${n === 1 ? 'stays' : 'stay'} on Trackers: a public check-in can’t ask about a private tracker.`)
  }
  return parts.join(' ')
}

/**
 * What anyone can see of the check-ins this plan makes or adds to: the
 * check-in records' own sentence (checkinSetup.js#listPrivacyLine: about the
 * public ones alone where some are private, '' where all are). '' with no
 * check-in at all: ticked times that ask nothing make no record to see.
 */
export function checkinsLine(plan) {
  const cs = plan?.checkins || []
  return cs.length ? listPrivacyLine(cs) : ''
}

/**
 * The check-ins whose Who can see it the step asks, before the picks: `[{ id,
 * label: 'Evening check-in', who, choices, locked }]`. `locked`: a private
 * pick decides it, and joinSentence says which.
 */
export function checkinRows(plan) {
  return (plan?.checkins || []).filter((c) => c.choices?.length).map((c) => ({ id: c.id, label: `${c.name} check-in`, who: c.who, choices: c.choices, locked: c.choices.length === 1 && c.who === c.choices[0] }))
}

/** The check-ins Finish waits for (`who` is null), as pickEachWords names them: "the evening check-in". */
export function checkinsToPick(plan) {
  return (plan?.checkins || []).filter((c) => c.who === null).map((c) => ({ id: c.id, label: `the ${c.name.toLowerCase()} check-in` }))
}

/**
 * The emoji and colour an idea's tracker will wear (D-37, D-77), for the last
 * step's rows: its own, else what its words ask for (utils/trackerMark.js, as
 * New tracker does while a name is typed), else its kind's emoji and the
 * colour that goes with it. seedItemsFor writes the same.
 */
export function ideaMark(idea) {
  const preset = idea?.preset || {}
  const icon = preset.icon || wordMark(idea?.label)?.emoji || emojiFor({ substrate: preset.substrate, value: preset })
  return { icon, color: preset.color || colourForEmoji(icon) }
}

/**
 * seedOnboarding's items, in pick order: `[{ id, substrate, fields, past?,
 * space? }]`. The fields come from the same producer as New tracker
 * (trackerDraft draftFromPreset + buildFields), each with an emoji (the
 * idea's own, else the one its name points at), with the check-in question
 * as `prompt` and the visibility chosen on D0b (`visibility`: a Map or object
 * of idea id to 'public' | 'unlisted' | 'space'). `skip` (a Set of idea ids)
 * leaves out what a replay already has. `now` dates goal deadlines and
 * connections. `past` is how far back one suggested from another app starts
 * (appSuggestions.js#pastFor).
 *
 * One chosen for a private space is made in `space` (the account's personal
 * space, its URI), which its item carries; its fields are built as New
 * tracker builds them for a space. With no `space` to go to, or for an idea
 * that can't be in one, it is left out: chosen private, it is never made in
 * the public repo. The screen makes the space first and doesn't get here
 * without it.
 */
export function seedItemsFor(ideas, visibility = {}, { now = new Date(), skip = new Set(), space = null } = {}) {
  const visOf = (id) => (visibility instanceof Map ? visibility.get(id) : visibility?.[id])
  const out = []
  for (const idea of ideas || []) {
    if (!idea || skip.has(idea.id) || out.some((x) => x.id === idea.id)) continue
    const draft = draftFromPreset(idea.preset, { now })
    if (!draft) continue
    draft.name = idea.label
    if (idea.prompt) draft.prompt = idea.prompt
    const v = visOf(idea.id)
    const apart = v === 'space'
    if (apart && (!isPersonalSpaceUri(space) || !spaceOffered(idea))) continue
    if (v === 'public' || v === 'unlisted') draft.visibility = v
    if (apart) {
      draft.space = space
      // createTracker says this of anything in a space; said here too, so
      // fields that lost their space on the way are never stamped Public.
      draft.visibility = 'unlisted'
    }
    // Every tracker starts with an emoji and a colour. Nobody picks them here,
    // so an idea without its own takes the ones its words ask for.
    Object.assign(draft, ideaMark(idea))
    const fields = buildFields(draft, { now })
    const item = { id: idea.id, substrate: draft.substrate, fields }
    if (apart) item.space = space
    // One suggested from another app starts with some of its past (D-45).
    const past = pastFor(idea, now)
    if (past && fields.connection) item.past = past
    out.push(item)
  }
  return out
}

const checkinList = (config) => {
  const v = config?.value && typeof config.value === 'object' ? config.value : config
  return Array.isArray(v?.checkins) ? v.checkins.filter((c) => c && typeof c.id === 'string') : []
}
const findExisting = (list, id, name) => list.find((x) => x.id === id) || list.find((x) => norm(x.name) === norm(name))

/**
 * The check-in the account already has for D0b's 'evening' or 'morning'
 * (the same id, else the same name, as checkinWrites matches), or null.
 */
export function existingCheckin(config, planId) {
  const def = CHECKIN_TIMES[planId]
  if (!def) return null
  return findExisting(checkinList(config), def.id, def.name) || null
}

/**
 * D0b's boxes when first run opens: `{ evening: { on, time }, morning: { on,
 * time } }`. A first run has Evenings on at 20:30 and Mornings off at 07:00.
 * A replay starts each box ticked when the account already has that
 * check-in, at this device's first time for it (`deviceFor(id)` is
 * checkinDevice#deviceSettingsFor), so morning ideas go to the Morning it
 * has; with neither, it starts as a first run does.
 */
export function startTimes(config, deviceFor = () => ({})) {
  const slot = (k) => {
    const have = existingCheckin(config, k)
    const times = have && have.schedule?.kind !== 'times' ? [] : deviceFor(have?.id || CHECKIN_TIMES[k].id)?.times || []
    return { have: !!have, time: times[0] || CHECKIN_TIMES[k].time }
  }
  const e = slot('evening')
  const m = slot('morning')
  const any = e.have || m.have
  return { evening: { on: any ? e.have : true, time: e.time }, morning: { on: m.have, time: m.time } }
}

/**
 * This device's times to write for one of checkinWrites' writes, or null for
 * none. A new check-in gets its time. An existing one keeps what it has
 * unless the time was changed: then only its first time is replaced (a
 * twice-a-day check-in keeps its second). A check-in whose schedule isn't
 * `times` (random, anytime, a count) never gets times it can't use.
 * `existing` is the account's check-in (existingCheckin), `current` this
 * device's times for it.
 */
export function deviceTimesWrite(write, existing, current = []) {
  if (!write?.time) return null
  if (write.op === 'create') return [write.time]
  if (!existing || existing.schedule?.kind !== 'times') return null
  const cur = Array.isArray(current) ? current : []
  if (cur[0] === write.time) return null
  return [write.time, ...cur.slice(1)]
}

/**
 * What to write for each planned check-in: `[{ op: 'create' | 'update',
 * planId, id, name, time, trackers, added? }]` (`planId` is the plan's
 * 'evening' or 'morning', `id` the check-in to create or extend). `uris`
 * maps an idea id to its tracker's URI (the new one, or what a replay already
 * had). A check-in the account already has (same id, or the same name) is
 * extended with the trackers it doesn't ask yet, so a replay never makes a
 * second Evening; one with nothing new to ask stays in with `added: 0`,
 * since its time may have changed (deviceTimesWrite). A planned private one
 * is made `private`; a public one never names a tracker in a space.
 */
export function checkinWrites(plan, uris, config) {
  const uriOf = (id) => (uris instanceof Map ? uris.get(id) : uris?.[id])
  const existing = checkinList(config)
  const out = []
  for (const c of plan?.checkins || []) {
    const have = findExisting(existing, c.id, c.name)
    const trackers = [...new Set(c.ideas.map((i) => uriOf(i.id)).filter((u) => isAtUri(u) && mayAskAbout(have || c, u)))]
    if (!trackers.length) continue
    if (have) {
      const cur = Array.isArray(have.trackers) ? have.trackers : []
      const add = trackers.filter((u) => !cur.includes(u))
      out.push({ op: 'update', planId: c.id, id: have.id, name: have.name, time: c.time, trackers: [...cur, ...add], added: add.length })
    } else {
      out.push({ op: 'create', planId: c.id, id: c.id, name: c.name, time: c.time, trackers, ...(c.private ? { private: true } : {}) })
    }
  }
  return out
}

/**
 * What "First check-in" opens (D0b): with both check-ins, the morning one
 * before noon and the evening one after; else the one there is. Returns
 * { id, count, sub: "4 questions, about a minute" } or null with none.
 * `counts` ({ evening: 7 }) is how many a check-in will ask when a replay
 * adds to one the account already has (checkinWrites' trackers).
 */
export function firstCheckin(plan, now = new Date(), { counts = {} } = {}) {
  const cs = plan?.checkins || []
  if (!cs.length) return null
  const morning = cs.find((c) => c.id === 'morning')
  const evening = cs.find((c) => c.id === 'evening')
  const pick = (now.getHours() < 12 ? morning || evening : evening || morning) || cs[0]
  const n = Math.max(pick.ideas.length, Number(counts[pick.id]) || 0)
  const time = timeWords(n * SECONDS_PER_CARD)
  return { id: pick.id, count: n, sub: `${n === 1 ? 'One question' : `${n} questions`}, ${time[0].toLowerCase()}${time.slice(1)}` }
}

/** checkinWrites' sizes before anything exists: { evening: 7 } (each idea stands in for its tracker). */
export function plannedCounts(plan, uris, config) {
  const uriOf = (id) => (uris instanceof Map ? uris.get(id) : uris?.[id])
  const stand = new Map()
  for (const c of plan?.checkins || []) for (const i of c.ideas) stand.set(i.id, uriOf(i.id) || `at://planned/${encodeURIComponent(i.id)}`)
  return Object.fromEntries(checkinWrites(plan, stand, config).map((w) => [w.planId, w.trackers.length]))
}

/**
 * What to write for each area first run makes (D-27): `[{ templateId, name,
 * members, into }]` for utils/areas.js#firstRunAreas' `areas`. `members` are
 * each area's ideas' trackers (`uris` maps an idea id to its URI, as
 * checkinWrites takes it) in the template's order, a missing one dropped,
 * and one no area may hold dropped silently: a tracker in a group's space,
 * or one in the personal space unless `partSpace` (the store's
 * privatePartSpace()) is that space (alreadyTracking matches space trackers
 * too). An area left with fewer than two is left out. `into` is the area
 * `folders` already has under the same name (case and spacing aside), which
 * a replay extends rather than making a second Training, as checkinWrites
 * never makes a second Evening; else null.
 */
export function areaWrites(areas, uris, { folders = [], partSpace = null } = {}) {
  const uriOf = (id) => (uris instanceof Map ? uris.get(id) : uris?.[id])
  const have = areaFolders(folders)
  const out = []
  for (const a of areas || []) {
    if (!norm(a?.name)) continue
    const members = []
    for (const id of a.ideaIds || []) {
      const u = uriOf(id)
      if (!isAtUri(u) || members.includes(u)) continue
      if (canJoinArea({ uri: u }, { partSpace })) members.push(u)
    }
    if (members.length < 2) continue
    const into = have.find((f) => norm(f.value?.name) === norm(a.name)) || null
    out.push({ templateId: a.templateId, name: a.name, members, into })
  }
  return out
}
