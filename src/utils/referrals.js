// Invites and referrals, the parts that aren't React (plan P6.15; data-map
// §3.6, §6.12, §6.13). Pure: no store, no network.
//
//   referralSteps(badges, tiers)      the ladder: [{ at, badge, tier }] by count
//   invitesModel({ count, state, online, loading, failed })   what the invites page prints
//   nextStep(count, steps)            the next step still to reach, with how many more
//   countWords(...)                   the "joined through your link" reading, honest when dark
//   answerWords(answer, name, opts)   what the invite prompt says once answered
//   OMITTED_REWARDS                   rewards the ladder deliberately leaves out, and why
//
// Honesty about rewards. services/referralService.js still names two rewards
// the app can't give: "all premium color schemes" at 3 (the new UI has only
// System, Light and Dark, so a scheme changes nothing you can see) and
// "supporter perks, free" at 10. Bringing friends does earn time as a
// supporter (D-78), but by the friends who use the app, counted by the server:
// utils/invites.js. This model shows only what is real: the XP each
// person earns you (utils/leveling.js XP.referral, parity with sql/018), the
// three referral badges (utils/leveling.js BADGES: recruiter, evangelist,
// ambassador) and the referral rank (referralService.REFERRAL_TIERS). It
// never calls nextReferralReward, whose words promise the other two.

import { BADGES, XP } from './leveling.js'
import { badgeLook } from './youSettings.js'
import { REFERRAL_TIERS, referralPerks } from '../services/referralService.js'

/** The badges a referral count earns, in the catalog's order. */
export const REFERRAL_BADGE_IDS = ['recruiter', 'evangelist', 'ambassador']

/** Rewards in referralService's ladder that the invites page does not show. */
export const OMITTED_REWARDS = [
  { id: 'premiumSchemes', at: 3, why: 'Colour schemes change nothing visible: the app has System, Light and Dark only.' },
  { id: 'supporter', at: 10, why: 'Time as a supporter goes by who uses the app, not who joined (D-78, utils/invites.js).' },
]

const plural = (n, one, many = `${one}s`) => `${n} ${n === 1 ? one : many}`

/**
 * The lowest count a badge's test passes at, probing 0 to `limit` with a
 * stats object holding only `referrals` (the referral badges read nothing
 * else). null when it never passes, or the test throws.
 */
export function badgeThreshold(badge, limit = 1000) {
  if (!badge || typeof badge.test !== 'function') return null
  for (let n = 0; n <= limit; n++) {
    try {
      if (badge.test({ referrals: n })) return n
    } catch {
      return null
    }
  }
  return null
}

/**
 * The ladder, one step per count where something is earned, lowest first:
 * `[{ at, badge: { id, name } | null, tier: string | null }]`. A badge and a
 * rank at the same count share a step ("Recruiter badge · Friend").
 */
export function referralSteps(badges = BADGES, tiers = REFERRAL_TIERS) {
  const byAt = new Map()
  const step = (at) => {
    if (!byAt.has(at)) byAt.set(at, { at, badge: null, tier: null })
    return byAt.get(at)
  }
  for (const id of REFERRAL_BADGE_IDS) {
    const b = (badges || []).find((x) => x.id === id)
    const at = badgeThreshold(b)
    if (at == null || at < 1) continue
    step(at).badge = { id, name: badgeLook(id).name }
  }
  for (const t of tiers || []) {
    const at = Number(t?.min)
    if (!Number.isFinite(at) || at < 1 || !t.name) continue
    step(at).tier = String(t.name)
  }
  return [...byAt.values()].sort((a, b) => a.at - b.at)
}

/**
 * "Recruiter badge · Friend rank": what one step earns, in words ("Ambassador
 * badge and rank" when the two share a name).
 */
export function stepWords(step) {
  if (!step) return ''
  if (step.badge && step.tier && step.badge.name === step.tier) return `${step.tier} badge and rank`
  return [step.badge ? `${step.badge.name} badge` : '', step.tier ? `${step.tier} rank` : ''].filter(Boolean).join(' · ')
}

/** "1 person", "3 people": who a step needs. */
export const peopleWords = (n) => plural(n, 'person', 'people')

/**
 * The next step still to reach: `{ ...step, left, words }`, or null once
 * every step is reached. `words` is "2 more for the Evangelist badge",
 * naming the badge first, else the rank.
 */
export function nextStep(count = 0, steps = referralSteps()) {
  const c = Math.max(0, Math.floor(Number(count) || 0))
  const s = (steps || []).find((x) => x.at > c)
  if (!s) return null
  const left = s.at - c
  const what = s.badge ? `the ${s.badge.name} badge` : `the ${s.tier} rank`
  const more = c === 0 ? (left === 1 ? 'One person' : `${left} people`) : `${left} more`
  return { ...s, left, words: `${more} for ${what}` }
}

/**
 * The "joined through your link" reading. `state` is the AppView's
 * (hooks/useFriendsAppView: 'dark' not configured, 'unknown' configured but
 * not yet seen answering, 'live'); `online` false means it can't be asked;
 * `failed` means the read itself failed (an error answer), so the count is
 * not known whatever the AppView has shown elsewhere.
 * Returns `{ known, figure, noun, line }`: `known` is false when the count
 * can't be trusted (then no figure prints, and `line` says why), else the
 * figure and its noun ("3", "people"). The section's heading ("Joined
 * through your link") says the rest, so the reading never repeats it.
 */
export function countWords({ count = 0, state = 'dark', online = true, loading = false, failed = false } = {}) {
  const c = failed ? 0 : Math.max(0, Math.floor(Number(count) || 0))
  if (state === 'dark') return { known: false, figure: '', noun: '', line: 'Counting who joined comes online soon. Your link works now.' }
  if (loading) return { known: false, figure: '', noun: '', line: '' }
  if (c > 0) return { known: true, figure: c.toLocaleString(), noun: c === 1 ? 'person' : 'people', line: '' }
  if (online === false) return { known: false, figure: '', noun: '', line: 'You’re offline. Counting who joined needs a connection.' }
  if (failed) return { known: false, figure: '', noun: '', line: 'Couldn’t count who joined just now.' }
  if (state === 'unknown') return { known: false, figure: '', noun: '', line: 'Nobody yet, as far as the app can tell. The count may still be coming online.' }
  return { known: true, figure: '', noun: '', line: 'Nobody yet.' }
}

/**
 * Everything the invites page prints about the ladder and the count.
 *
 *   invitesModel({ count: 3, state: 'live', online: true, failed: false })
 *   → { count, known, reading: countWords(…), xp, xpEach, xpWords, tier, steps: [{ at,
 *       people, words, badge, tier, reached, current }], next, progress }
 *
 * Only a known count reaches anything: while it isn't known no step reads as
 * reached, and there is no `next` (it would claim a count nobody has read);
 * nor at 0, where the ladder's first row already says what one person earns.
 * `current` marks the highest step reached (where you are on the ladder);
 * `progress` is `{ value: count, max: next.at }` toward the next step.
 */
export function invitesModel({ count = 0, state = 'dark', online = true, loading = false, failed = false, badges = BADGES, tiers = REFERRAL_TIERS } = {}) {
  const reading = countWords({ count, state, online, loading, failed })
  const c = reading.known ? Math.max(0, Math.floor(Number(count) || 0)) : 0
  const perks = referralPerks(c)
  const ladder = referralSteps(badges, tiers)
  const top = reading.known ? [...ladder].reverse().find((s) => c >= s.at) || null : null
  const steps = ladder.map((s) => ({ ...s, people: peopleWords(s.at), words: stepWords(s), reached: reading.known && c >= s.at, current: !!top && s.at === top.at }))
  // With nobody in yet the first row already says what one person earns.
  const next = reading.known && c > 0 ? nextStep(c, steps) : null
  return {
    count: c,
    known: reading.known,
    reading,
    xp: perks.xp,
    xpEach: XP.referral,
    xpWords: `Each person who joins also earns you ${XP.referral} XP toward your level.`,
    tier: reading.known ? perks.tier : null,
    steps,
    next,
    progress: next ? { value: c, max: next.at, words: `${c} of ${next.at}` } : null,
  }
}

/**
 * What the invite prompt says once it is answered (data-map §6.13, the
 * settings row): 'yes' (saved; offline, saved to send), 'no' (nothing
 * written), 'none' (the invite was already answered), 'self' (your own
 * link). 'failed' is no answer: a yes that couldn't be saved, said where the
 * question stays (offline, it says when to try again). `name` is the inviter
 * in words, or null.
 */
export function answerWords(answer, name, { offline = false, followed = false } = {}) {
  const who = name || 'They'
  if (answer === 'yes') {
    const base = `Thanks. ${who} ${name ? 'gets' : 'get'} the credit`
    const tail = followed ? ', and you’re following them' : ''
    return offline ? `${base}${tail}. It saves when you’re back online.` : `${base}${tail}.`
  }
  if (answer === 'no') return 'No problem. Nothing was saved.'
  if (answer === 'none') return 'That invite was already answered.'
  if (answer === 'self') return 'That link is your own, so there’s nothing to answer.'
  if (answer === 'failed') return offline ? 'Couldn’t save that while you’re offline. Try again once you’re back online.' : 'Couldn’t save that. Try again.'
  return ''
}

/** The question the prompt asks. */
export function inviteQuestion(name) {
  return name ? `Did ${name} invite you?` : 'Did someone invite you?'
}

/** What a yes does. */
export const CREDIT = 'Say yes and they get the credit for bringing you here.'

/** The one honest line: saying yes is a public record that names the inviter. */
export const INVITE_PUBLIC = 'Saying yes writes a public record that names who invited you.'

/** The invites page's one privacy sentence. */
export const INVITES_PUBLIC = 'Who joined through your link is public: each yes is a record that names you.'
