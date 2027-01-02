// What inviting friends earns (D-73; docs/SUPPORTERS.md "Earned by inviting
// friends"). Pure: the Invite sheet, the Invite card, the invites page, the
// Support sheet and scripts/check-invites.mjs all go by it. What an invite can
// be to is utils/inviteTargets.js.
//
// The numbers are the server's (backend/lib/invites.js: how many friends, how
// many months, how many days of logging make a friend count) and so is who
// counts (sql/041_invite_rewards.sql). They come with the supporter status; an
// older backend, or a database without the table, sends none, and then nothing
// here promises anything: an invite is only an invite.
//
// `kept` below is for someone who is a supporter another way (paid, or given):
// what they earn waits until that ends, and the words say so.
import { APP_NAME } from '../constants/app.js'
import { dateInWords } from './format.js'

const whole = (v, least = 0) => (Number.isInteger(v) && v >= least ? v : null)
const many = (n, one, more = `${one}s`) => `${n} ${n === 1 ? one : more}`
const STATES = ['counted', 'started', 'before']

/**
 * The status's `invites` as the app reads it, or null for none:
 *   { steps: [{ friends, months }], days, joined, counted, given, waiting,
 *     until (ms) | null, friends: [{ did, state }] }
 * `given` is the highest step already given, `waiting` one kept until the
 * support they have now ends. A step that makes no sense is dropped, and with
 * no step left there is nothing to say.
 */
export function cleanInvites(raw) {
  if (!raw || typeof raw !== 'object') return null
  const steps = (Array.isArray(raw.steps) ? raw.steps : [])
    .filter((s) => whole(s?.friends, 1) !== null && whole(s?.months, 1) !== null)
    .map(({ friends, months }) => ({ friends, months }))
    .sort((a, b) => a.friends - b.friends)
  const counted = whole(raw.counted)
  const days = whole(raw.days, 1)
  if (!steps.length || counted === null || days === null) return null
  const until = typeof raw.until === 'number' ? raw.until : Date.parse(raw.until || '')
  return {
    steps,
    days,
    joined: Math.max(counted, whole(raw.joined) ?? 0),
    counted,
    given: whole(raw.given, 1),
    waiting: whole(raw.waiting, 1),
    granted: raw.granted === true,
    until: Number.isFinite(until) ? until : null,
    friends: (Array.isArray(raw.friends) ? raw.friends : []).filter((f) => typeof f?.did === 'string' && STATES.includes(f.state)).map(({ did, state }) => ({ did, state })),
  }
}

/* ---- the words ---- */

/** "3 months", "a year", "18 months". */
export function lengthWords(months) {
  if (months % 12 === 0) return months === 12 ? 'a year' : `${months / 12} years`
  return months === 1 ? 'a month' : `${months} months`
}
export const friendsWords = (n) => many(n, 'friend')

const stepAt = (inv, friends) => inv?.steps.find((s) => s.friends === friends) || null

/** The next step still to earn, `{ friends, months, left }`, or null once all are. */
export function nextInviteStep(inv) {
  if (!inv) return null
  const had = Math.max(inv.counted, inv.given || 0, inv.waiting || 0)
  const step = inv.steps.find((s) => s.friends > had)
  return step ? { ...step, left: step.friends - inv.counted } : null
}

/** "2 more and you’re a supporter for 3 months.", "7 more and it’s a year."; '' once there is nothing left to earn. */
export function nextWords(inv, { kept = false } = {}) {
  const next = nextInviteStep(inv)
  if (!next) return ''
  const first = next.friends === inv.steps[0].friends
  const who = inv.counted ? `${next.left} more` : `Bring ${friendsWords(next.friends)}`
  const what = !first ? 'it’s' : kept ? 'you earn' : 'you’re a supporter for'
  return `${who} and ${what} ${lengthWords(next.months)}${first && kept ? ' as a supporter' : ''}${kept ? ', kept for when your support ends' : ''}.`
}

/** What is beyond the next step: "Bring 10 and it’s a year."; '' where nothing is. */
export function laterWords(inv) {
  const next = nextInviteStep(inv)
  const later = next ? inv.steps.filter((s) => s.friends > next.friends) : []
  return later.map((s) => `Bring ${s.friends} and it’s ${lengthWords(s.months)}.`).join(' ')
}

/** "1 of 3 friends", or '' while nobody counts yet. */
export function progressWords(inv) {
  const next = nextInviteStep(inv)
  return next && inv.counted ? `${inv.counted} of ${friendsWords(next.friends)}` : ''
}

/** Who counts, said where the numbers are: the rule as a person meets it. */
export const ruleWords = (inv) => (inv ? `A friend counts once they’ve said you invited them, made a tracker and logged on ${many(inv.days, 'day')}. They have to be new to ${APP_NAME}, and what they keep in a private space can’t be counted.` : '')

/** What has been earned, for the invites page: '' before anything is. */
export function earnedWords(inv, locale) {
  if (!inv) return ''
  const kept = stepAt(inv, inv.waiting)
  if (kept) return `You’ve earned ${lengthWords(kept.months)} as a supporter. It starts when the support you have now ends.`
  if (inv.until) return `You’re a supporter until ${dateInWords(new Date(inv.until), { day: 'numeric', month: 'long', year: 'numeric' }, locale)}, for bringing ${friendsWords(inv.given)}.`
  return ''
}

/** One friend's state, as their row on the invites page says it. */
export function friendStateWords(state, inv) {
  if (state === 'counted') return 'Counts'
  if (state === 'before') return 'Was already here'
  return inv ? `Not yet: ${many(inv.days, 'day')} of logging` : ''
}

/**
 * The Invite card (You, Friends) as a model, or null where there is nothing
 * more to earn: `{ line, count, slots }`. `line` is the next step in words;
 * `count` "1 of 3 friends" once anyone counts; `slots` the places on the way
 * to that step, the friends who count first, then who has joined and doesn't
 * yet, then the empty ones. With no reading from the server it is a plain
 * invitation.
 */
export function inviteCard(inv, { kept = false } = {}) {
  if (!inv) return { line: 'Send a link to the app, a challenge or a group.', count: '', slots: [] }
  const next = nextInviteStep(inv)
  if (!next) return null
  const on = (state) => inv.friends.filter((f) => f.state === state)
  const counted = on('counted')
  const slots = [
    // One who has since deleted their data still counts, and is nobody.
    ...Array.from({ length: Math.min(inv.counted, next.friends) }, (_, i) => ({ state: 'counted', did: counted[i]?.did || null })),
    ...on('started').map(({ did }) => ({ state: 'started', did })),
  ].slice(0, next.friends)
  while (slots.length < next.friends) slots.push({ state: 'open', did: null })
  return { line: nextWords(inv, { kept }), count: progressWords(inv), slots }
}

/** Settings' Invite friends row: "1 of 3 friends", or how many joined once every step is earned. */
export const inviteRowWord = (inv) => (inv ? progressWords(inv) || (nextInviteStep(inv) || !inv.counted ? '' : `${friendsWords(inv.counted)} here`) : '')

/** The Support sheet's other way in: "Or bring 3 friends for 3 months free". '' with nothing to earn, or while it waits. */
export function supportInviteWords(inv) {
  const next = nextInviteStep(inv)
  return next ? `Or bring ${friendsWords(next.friends)} for ${next.months === 12 ? 'a free year' : `${lengthWords(next.months)} free`}` : ''
}

/* ---- what to say as it moves ---- */

/** What this device keeps of the last answer, to tell when it moves. */
export const inviteMark = (inv) => (inv ? { counted: inv.counted, given: inv.given || 0 } : null)

/**
 * What to say of an answer, against the last one this device heard (`before`,
 * null for none): a step given, else another friend who counts, else ''. With
 * none heard before, only a step this very answer gave is news: a new phone
 * doesn't announce what happened in the spring.
 */
export function inviteNews(before, inv) {
  if (!inv) return ''
  const given = stepAt(inv, inv.given)
  if (given && (before ? inv.given > before.given : inv.granted)) return `You’ve brought ${friendsWords(given.friends)}. You’re a supporter for ${lengthWords(given.months)}.`
  if (!before || inv.counted <= before.counted) return ''
  const more = nextWords(inv)
  return `${inv.counted - before.counted === 1 ? 'A friend you invited counts now' : `${inv.counted - before.counted} friends you invited count now`}.${more ? ` ${more}` : ''}`
}
