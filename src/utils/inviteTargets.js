// What an invite can be to (D-77), and being invited. Pure: the Invite sheet
// (screens/invite/InviteSheet.jsx), the strip over a page opened from an
// invite, and scripts/check-invites.mjs. What inviting earns is
// utils/invites.js; the address an invite gives is utils/inviteLink.js.
import { APP_NAME } from '../constants/app.js'

/** How many challenges and groups the sheet lists before Show more. */
export const TARGETS_SHOWN = 4

/** Can people get into this group by a link: it lets anyone in, or takes requests. One by invite only can't be joined from its page. */
export const groupTakesLinks = (policy) => policy === 'open' || policy === 'approval'

/**
 * What you could invite someone to beside the app itself, in the order the
 * sheet lists them: your challenges that haven't ended (running ones first,
 * as they come), then your Atmosphere Groups. Never one in a space, which a
 * link can't open, and never a challenge that counts only the people its maker
 * names, which a link doesn't.
 *
 *   challenges  useChallengeList's items, sorted; `phase(value)` its state now
 *   groups      [{ did, handle, name, policy }]
 * → [{ id, kind, name, actor, rkey?, record?, when?, policy? }]
 */
export function inviteTargets({ challenges = [], groups = [], phase, when } = {}) {
  const out = []
  for (const it of challenges) {
    const t = challengeTarget(it.challenge)
    const v = it.challenge?.value
    if (!t || phase(v) === 'ended') continue
    if (v.allowlist?.length) continue
    out.push({ ...t, when: when(v) })
  }
  for (const g of groups) {
    if (!g?.did || !groupTakesLinks(g.policy)) continue
    out.push(groupTarget(g))
  }
  return out
}

/** A challenge as something to invite to, or null for one in a space (no link opens it). */
export function challengeTarget(challenge) {
  const at = /^at:\/\/(did:[^/]+)\/[^/]+\/([^/]+)$/.exec(String(challenge?.uri || ''))
  if (!at || !challenge.value || challenge.space) return null
  return { id: challenge.uri, kind: 'challenge', name: String(challenge.value.name || '').trim() || 'Challenge', actor: at[1], rkey: at[2], record: challenge }
}

/** A group as something to invite to. */
export const groupTarget = ({ did, handle = null, name = '', policy = null }) => ({ id: did, kind: 'group', name: name || (handle ? `@${handle}` : 'A group'), actor: handle || did, did, handle, policy })

/** Said beside a challenge opened in the sheet that a link alone doesn't let anyone into. */
export const CLOSED_LINE = 'This challenge counts only the people its maker names, whoever opens the link.'

/** The line under a target in the sheet. */
export function targetWords(t) {
  if (t.kind === 'challenge') return ['Challenge', t.when].filter(Boolean).join(' · ')
  return t.policy === 'approval' ? 'Group · An admin lets them in' : 'Group · Anyone can join'
}

/**
 * An invite in words: with a name, as its card says it ("Alex invited you to
 * Autumn kilometres"); without, as you say it, sharing the link ("Join me in
 * Autumn kilometres on Ethogram").
 */
export function inviteWords(t, { name = '' } = {}) {
  if (name) return t ? `${name} invited you to ${t.name}` : `${name} invited you to ${APP_NAME}`
  return t ? `Join me in ${t.name} on ${APP_NAME}` : `Join me on ${APP_NAME}`
}

/* ---- being invited ---- */

/** The strip over a page someone opened from an invite: "Mira Okafor invited you", to what it was to. */
export function invitedWords(name, via) {
  const who = name ? `${name} invited you` : 'You’re invited'
  return via === 'challenge' ? `${who} to a challenge` : via === 'group' ? `${who} to a group` : `${who} to ${APP_NAME}`
}

/** The days a new account is asked who invited them, if first run was skipped past it. */
export const ASK_DAYS = 14

/**
 * Ask who invited this account, out of first run? Once, while the answer could
 * still count (the server takes one given within two weeks of joining), and
 * never an account that was here before the link.
 */
export function shouldAskInviter({ pending, onboardedAt, now, asked = false } = {}) {
  const at = Date.parse(onboardedAt || '')
  if (!pending || asked || !Number.isFinite(at)) return false
  return now - at < ASK_DAYS * 86400000
}

/** Streaks worth asking someone along at, as the check-in's summary does. */
const STREAKS = { day: [3, 7, 14, 30, 60, 100, 200, 365], week: [2, 4, 8, 12, 26, 52] }
/** Is this check-in streak (utils/checkin.js#streak) one to ask a friend along at? */
export const isInviteStreak = (result) => !!result && (STREAKS[result.unit] || []).includes(Number(result.length))
