// Delete account, the pure half (docs/design/account-deletion.md): the order
// records are deleted in, the table of what this device keeps, the flag and
// the done page's note as they are stored, what follows each failure, and
// every word the feature says. The runner over it is
// services/accountDeletionRunner.js, the flag's storage
// state/deletionStore.js, the pages screens/settings/DeleteAccount.jsx and
// DeletingAccount.jsx. No store, no network, no DOM; asserted by
// scripts/check-account-deletion.mjs, and copied word for word by the iOS
// app's AccountDeletion.swift.
//
// The rules everything here keeps: it never says done when it isn't (`left`
// in the note), what is left is asked of the host and never remembered, and
// nothing of the person's outside app.ethogram.* is ever named.

import { APP_NAME, CONTACT_EMAIL } from '../constants/app.js'
import { formatNum } from './format.js'
import { clockTime } from './timeOfDay.js'
import { isNameless } from './unclearAnswer.js'
import { NAMELESS_CIRCLE, spaceKind } from './groupKind.js'
import { isSpaceUri } from './spaceUri.js'

/* ==========================================================================
   What is deleted, and in which order (§3.1)
   ========================================================================== */

export const OUR_PREFIX = 'app.ethogram.'
const ours = (...names) => names.map((n) => OUR_PREFIX + n)

/**
 * The steps, in order. Entries go before the trackers they name, so a stop
 * never leaves entries whose tracker is gone; a block holds until the end;
 * `preferences` is last, so a stop never opens first run.
 */
export const DELETION_STEPS = [
  ours('checkin', 'entry'),
  ours('comment', 'like', 'challengeParticipant', 'follow', 'referral'),
  ours('dashboard.widget', 'dashboard', 'folder', 'timer', 'checkins'),
  ours('number', 'time', 'list', 'dataset', 'game', 'project', 'challenge'),
  ours('block', 'progress', 'profile', 'preferences'),
]
// A name of ours the app doesn't know goes after step 4, before the last.
const UNKNOWN_AFTER = 4

/** The 23 collections our sign-in may delete, in the order they go. */
export const OUR_COLLECTIONS = DELETION_STEPS.flat()

/** The three kept only in the personal space, which goes whole. */
export const SPACE_ONLY = ours('entryPart', 'folderPart', 'privateSettings')

/** What a deletion does to each kind of space (§6): the group's differ by who made it. */
export const SPACE_RULES = {
  [`${OUR_PREFIX}personal`]: { mine: 'space', theirs: 'refuse' },
  [`${OUR_PREFIX}group`]: { mine: 'space', theirs: 'records' },
}

const RANK = new Map(
  DELETION_STEPS.flatMap((step, i) => step.map((c, j) => [c, (i < UNKNOWN_AFTER ? i : i + 1) * 100 + j])),
)
const rankOf = (c) => RANK.get(c) ?? UNKNOWN_AFTER * 100

export const isOurs = (c) => typeof c === 'string' && c.startsWith(OUR_PREFIX) && c.length > OUR_PREFIX.length

/** Those of `collections` that are ours, once each, in the order they are deleted. */
export function inDeletionOrder(collections) {
  const list = [...new Set((Array.isArray(collections) ? collections : []).filter(isOurs))]
  return list.sort((a, b) => rankOf(a) - rankOf(b) || (a < b ? -1 : a > b ? 1 : 0))
}

/** One `applyWrites` never carries more than the host takes. */
export const BATCH = 200
export const PAGE = 100

/** The writes that delete `rkeys` of one collection. */
export function deleteWrites(collection, rkeys) {
  if (!isOurs(collection)) throw new Error('Not one of this app’s collections')
  return rkeys.map((rkey) => ({ $type: 'com.atproto.repo.applyWrites#delete', collection, rkey }))
}

/* ==========================================================================
   What this device keeps (§8.1)
   ========================================================================== */

/**
 * Every key the app keeps on a device. `per`:
 *   'account'  one per account, `key` + its DID
 *   'entry'    one for the device, holding an entry per DID
 *   'prefix'   anything that starts with it (session storage)
 *   'device'   no account in it: it stays
 *   'database' IndexedDB: the account's rows
 *   'shared'   Cache Storage: one for every account here, and it goes whole
 * `last`: only after everything else has gone, in this order.
 */
export const DEVICE_KEYS = [
  { key: 'tracker-cache-v2-', store: 'local', per: 'account' },
  { key: 'tracker-only-here-', store: 'local', per: 'account' },
  { key: 'tracker-bsky-graph-', store: 'local', per: 'account' },
  { key: 'tracker-counted-', store: 'local', per: 'account' },
  { key: 'tracker-checkin-device-', store: 'local', per: 'account' },
  { key: 'tracker-checkin-later-', store: 'local', per: 'account' },
  { key: 'tracker-home-letgo-', store: 'local', per: 'account' },
  { key: 'tracker-support-', store: 'local', per: 'account' },
  { key: 'tracker-spaces-support-', store: 'local', per: 'account' },
  { key: 'tracker-spaces-', store: 'local', per: 'account' },
  { key: 'tracker-groups-', store: 'local', per: 'account' },
  { key: 'tracker-push-sent-', store: 'local', per: 'account' },
  { key: 'tracker-challenge-notes-', store: 'local', per: 'account' },
  { key: 'tracker-challenges-read-', store: 'local', per: 'account' },
  { key: 'tracker-notif-seen-', store: 'local', per: 'account' },
  { key: 'tracker-share-', store: 'local', per: 'account' },
  { key: 'tracker-last-clock', store: 'local', per: 'entry' },
  { key: 'report-draft:', store: 'session', per: 'prefix' },
  { key: 'tracker-outbox-v2', store: 'indexed', per: 'database' },
  { key: 'tracker-snapshot-v1', store: 'indexed', per: 'database' },
  { key: 'tracker-pictures-v1', store: 'cache', per: 'shared' },
  { key: 'tracker-backend-profile-', store: 'local', per: 'account', last: 1 },
  { key: 'tracker-backend-session-', store: 'local', per: 'account', last: 1 },
  { key: 'tracker-backend-did', store: 'local', per: 'entry', last: 1 },
  { key: 'tracker-accounts', store: 'local', per: 'entry', last: 1 },
  { key: 'tracker-deleting-', store: 'local', per: 'account', last: 2 },
  { key: 'tracker-deleted', store: 'local', per: 'device' },
  { key: 'tracker-erased', store: 'session', per: 'device' },
  { key: 'tracker-backend-signin', store: 'both', per: 'device' },
  { key: 'tracker-had-session', store: 'local', per: 'device' },
  { key: 'tracker-push-config', store: 'local', per: 'device' },
  { key: 'tracker-pending-ref', store: 'local', per: 'device' },
  { key: 'tracker-keyboard-shortcuts', store: 'local', per: 'device' },
  { key: 'tracker-friends-scope', store: 'local', per: 'device' },
  // The news about the app, the same for everyone here, and an update being written (D-68).
  { key: 'tracker-news-v1', store: 'local', per: 'device' },
  { key: 'tracker-news-draft', store: 'local', per: 'device' },
  // The community challenges, the same for everyone here (D-81).
  { key: 'tracker-community-v1', store: 'local', per: 'device' },
  { key: 'tracker-appview-url', store: 'local', per: 'device' },
  { key: 'tracker-plc-directory-url', store: 'local', per: 'device' },
  // From before what is known of spaces was kept per account: read by no
  // one, and removed whenever a sign-out finds it.
  { key: 'tracker-spaces-support', store: 'local', per: 'device' },
  { key: 'ui-theme', store: 'local', per: 'device' },
  { key: 'tracker-update-', store: 'session', per: 'device' },
  { key: 'screen-error-reload', store: 'session', per: 'device' },
  // Names the group whose sign-in was asked for, not the account.
  { key: 'tracker-group-setup:', store: 'session', per: 'device' },
]

/** The keys of one account that go before its token does. */
export const accountKeys = (did) =>
  DEVICE_KEYS.filter((k) => k.store === 'local' && k.per === 'account' && !k.last).map((k) => k.key + did)

/* ==========================================================================
   The flag and the note (§4.1)
   ========================================================================== */

const str = (v) => (typeof v === 'string' && v ? v : null)
const isDid = (v) => typeof v === 'string' && /^did:[a-z]+:[A-Za-z0-9._:%-]+$/.test(v)
const count = (v) => (Number.isFinite(v) && v > 0 ? Math.floor(v) : 0)
const parse = (raw) => {
  try {
    const v = JSON.parse(raw)
    return v && typeof v === 'object' && !Array.isArray(v) ? v : null
  } catch {
    return null
  }
}

const PROVIDERS = ['stripe', 'apple', 'patreon']
/** A support status's `billing` (§9.2), or null for one that couldn't be read. */
export function cleanBilling(list) {
  if (!Array.isArray(list)) return null
  return list
    .filter((b) => b && PROVIDERS.includes(b.provider))
    .map((b) => ({ provider: b.provider, renews: typeof b.renews === 'boolean' ? b.renews : null, until: str(b.until) }))
}

const LEFT_RECORDS = ['refused', 'deactivated', 'barred', 'silent', 'signin', 'busy']
const nothingLeft = () => ({ records: null, count: 0, spaces: null, other: [] })
export function cleanLeft(l) {
  return {
    records: LEFT_RECORDS.includes(l?.records) ? l.records : null,
    count: count(l?.count),
    spaces: ['known', 'perhaps'].includes(l?.spaces) ? l.spaces : null,
    other: (Array.isArray(l?.other) ? l.other : []).filter((x) => typeof x === 'string' && x),
  }
}

/** The done page's note, its fields read strictly; null for one that isn't. */
export function cleanNote(n) {
  if (!n || typeof n !== 'object' || Array.isArray(n)) return null
  return {
    v: 1,
    handle: str(n.handle),
    host: str(n.host),
    billing: cleanBilling(n.billing) || [],
    stripe: ['cancelled', 'pending'].includes(n.stripe) ? n.stripe : null,
    spacesOff: n.spacesOff === true,
    left: cleanLeft(n.left),
  }
}
export const parseNote = (raw) => (raw == null ? null : cleanNote(parse(raw)))

/**
 * A stored flag: null for none. One that can't be read is still a flag
 * (`unreadable`): deleting had begun, and the question is asked again.
 *
 * `plan` is what the one call to the server was made with (what would be
 * left, §4.1), or null while it hasn't been made: a lost answer must never
 * read as everything gone when the person had left records behind.
 */
export function parseFlag(raw) {
  if (raw == null) return null
  const f = parse(raw)
  if (!f) return { v: 1, handle: null, deleted: 0, total: null, spaces: [], billing: null, plan: null, device: null, unreadable: true }
  return {
    v: 1,
    handle: str(f.handle),
    deleted: count(f.deleted),
    total: Number.isFinite(f.total) && f.total >= 0 ? Math.floor(f.total) : null,
    spaces: (Array.isArray(f.spaces) ? f.spaces : []).filter(isSpaceUri),
    billing: cleanBilling(f.billing),
    plan: f.plan && typeof f.plan === 'object' ? { host: str(f.plan.host), spacesOff: f.plan.spacesOff === true, left: cleanLeft(f.plan.left) } : null,
    device: f.device == null ? null : cleanNote(f.device),
  }
}

export function newFlag({ handle = null, total = null, spaces = [], billing = null } = {}) {
  return parseFlag(JSON.stringify({ v: 1, handle, deleted: 0, total, spaces: [...new Set(spaces)], billing, plan: null, device: null }))
}

/**
 * The note for what the server answered (§9.1's 200), or for an answer that
 * was lost (`answer` null: the session says the data is gone). `plan` is what
 * the call was made with.
 */
export function noteFrom({ flag = null, plan = null, answer = null } = {}) {
  const left = cleanLeft(plan?.left)
  if (!left.records && Array.isArray(answer?.recordsLeft) && answer.recordsLeft.length) left.records = 'busy'
  const known = answer?.support && typeof answer.support === 'object' ? answer.support : null
  const before = cleanBilling(flag?.billing) || []
  const billing = (known && cleanBilling(known.billing)) || before
  const stripe = known ? (['cancelled', 'pending'].includes(known.stripe) ? known.stripe : null) : before.some((b) => b.provider === 'stripe') ? 'pending' : null
  return cleanNote({ handle: flag?.handle, host: plan?.host, billing, stripe, spacesOff: plan?.spacesOff, left })
}

export const isAllGone = (note) => {
  const l = cleanLeft(note?.left)
  return !l.records && !l.spaces && !l.other.length
}

/* ==========================================================================
   Counting (§5.3)
   ========================================================================== */

/**
 * What the store holds of the account, as a whole load left it:
 *   trackers, entries  the sheet's figures, the private ones too
 *   total              the public records the host will be asked to delete,
 *                      for the bar; null with no whole load
 *   nothing            a whole load that found nothing but settings
 */
export function accountCounts(state = {}) {
  const whole = !!state?.loadedAt
  const list = (v) => (Array.isArray(v) ? v : [])
  const pub = (v) => list(v).filter((r) => r && !r.space).length
  const one = (v) => (v ? 1 : 0)
  const trackers = list(state.trackers).length
  let entries = 0
  let publicEntries = 0
  for (const rows of Object.values(state.entriesByTracker || {})) {
    entries += list(rows).length
    publicEntries += pub(rows)
  }
  const settings = one(state.preferences) + one(state.progress)
  const things =
    pub(state.trackers) +
    publicEntries +
    pub(state.folders) +
    pub(state.challenges) +
    pub(state.participations) +
    list(state.follows).length +
    list(state.likes).length +
    list(state.blocks).length +
    pub(state.dashboards) +
    pub(state.widgets) +
    pub(state.checkinRecords) +
    one(state.referral) +
    one(state.profile) +
    one(state.checkinSetup) +
    one(state.runningTimer && !state.runningTimer.space)
  return { whole, trackers, entries, total: whole ? things + settings : null, nothing: whole && things === 0 && trackers === 0 && entries === 0 }
}

/** The space URIs the snapshot names: a space of theirs the spaces cache lost. */
export function spacesNamedBy(state = {}) {
  const out = new Set()
  const look = (rows) => (Array.isArray(rows) ? rows : []).forEach((r) => typeof r?.space === 'string' && r.space && out.add(r.space))
  look(state.trackers)
  Object.values(state.entriesByTracker || {}).forEach(look)
  look(state.entryParts)
  look(state.folderParts)
  look(state.folders)
  look(state.challenges)
  look(state.participations)
  look(state.dashboards)
  look(state.widgets)
  look(state.checkinRecords)
  look([state.privateCheckins, state.privateSettings])
  return [...out]
}

/**
 * The account's spaces as the words need them, from the spaces store's state:
 * `{ any, theirs, mine: [{ name, people, read }] }`. `theirs`: they are in
 * someone else's circle (`kindOf`, hooks/useSpaceKind.js; an Atmosphere Group
 * they can leave, so `staysLines` has those). A circle's `people` count the owner, and are null when they couldn't be read; `read` is false while
 * nobody has looked yet.
 */
export function spacesForWords({ personal = null, groups = [], membersBySpace = {}, membersRead = {}, labelsBySpace = {} } = {}, { did, named = [], kindOf = spaceKind } = {}) {
  return {
    any: !!personal || groups.length > 0 || named.length > 0,
    theirs: groups.some((g) => !g.mine && kindOf(g.uri) !== 'group'),
    mine: groups
      .filter((g) => g.mine)
      .map((g) => ({
        name: labelsBySpace[g.uri] || '',
        read: membersRead[g.uri] !== undefined,
        people: membersRead[g.uri] ? new Set([did, ...(membersBySpace[g.uri] || []).map((m) => m.did)]).size : null,
      })),
  }
}

/* ==========================================================================
   When it can't go on (§5.2, §5.4)
   ========================================================================== */

export const RETRY_SECONDS = [2, 8, 30]
/** Rounds in a row that end with new records before it says something else is writing. */
export const BUSY_ROUNDS = 3
const LIMIT_WAIT_MAX = 15 * 60
const DAY = 24 * 60 * 60

/** The host's own words for an account no app can change now. */
const HOST_SAYS = {
  RepoDeactivated: 'deactivated',
  AccountDeactivated: 'deactivated',
  RepoSuspended: 'barred',
  RepoTakendown: 'barred',
  RepoNotFound: 'barred',
  AccountTakedown: 'barred',
}

/** What a server in front says, with no name of its own: `XRPCNotSupported` is the backend's SDK's for a bare 404 (trackerStore.js#isUnclear). */
const isBare = (error) => isNameless(error) || (error?.status === 404 && error.code === 'XRPCNotSupported')

/**
 * Whether the host itself said no: any 4xx but a lost one. A server in front of
 * it said `HOST_UNCLEAR` (backend/lib/unclear-answer.js) or gave no name, which
 * refuses nothing.
 */
export const isHostsNo = (error) => error?.status >= 400 && error.status < 500 && error.status !== 408 && error.code !== 'HOST_UNCLEAR' && !isBare(error)

/**
 * Whether a refusal says there is no such space, of one the host never listed
 * (§6): it names why, and not the sign-in, its limit or the account itself.
 */
export const saysGone = (error) =>
  isHostsNo(error) && !!error.code && ![401, 429].includes(error.status) && error.code !== 'SCOPE_MISSING' && !HOST_SAYS[error.code]

/**
 * Seconds to wait before the next batch, 0 for none: the app leaves a tenth
 * of the host's limit to the person's other apps (§5.2).
 */
export function waitForLimit(limit) {
  const all = Number(limit?.limit)
  const left = Number(limit?.remaining)
  if (!(all > 0) || !Number.isFinite(left) || left >= all / 10) return 0
  const reset = Number(limit?.resetIn)
  return Math.min(Math.max(Number.isFinite(reset) ? reset : 60, 1), DAY)
}

/** After the nth 429 in a row: what the host asked for, doubling to 15 minutes at most. */
export function waitAfter429(retryAfter, times = 1) {
  const asked = Number(retryAfter)
  const base = Number.isFinite(asked) && asked > 0 ? Math.min(asked, DAY) : 60
  if (times <= 1) return base
  return Math.max(base, Math.min(base * 2 ** Math.min(times - 1, 10), LIMIT_WAIT_MAX))
}

/**
 * What follows a failed call to the host. `tries` counts this failure and
 * those before it in a row; `limits` the 429s in a row; `batch` says the call
 * was an `applyWrites`, which has one more way on: a record at a time.
 *
 *   { next: 'offline' }           wait for a connection, then a new round
 *   { next: 'wait', seconds }     the host's limit
 *   { next: 'retry', seconds }    list and try again
 *   { next: 'singles' }           that page one record at a time
 *   { next: 'skip' }              go on without that collection
 *   { next: 'stop', kind, leave } say so (§13.4); `leave` offers Leave the rest
 */
export function afterFailure(error, { tries = 1, limits = 1, online = true, batch = false } = {}) {
  const status = Number(error?.status) || 0
  const code = error?.code || ''
  if (!status && online === false) return { next: 'offline' }
  if (status === 429) return { next: 'wait', seconds: waitAfter429(error?.retryAfter, limits) }
  if (code === 'FRONTEND_SESSION_INVALID') return { next: 'stop', kind: 'signin', leave: false }
  if (code === 'OAUTH_SESSION_MISSING') return { next: 'stop', kind: 'signin', leave: true }
  if (code === 'SCOPE_MISSING') return error?.base ? { next: 'stop', kind: 'scope', leave: false } : { next: 'skip' }
  if (HOST_SAYS[code]) return { next: 'stop', kind: HOST_SAYS[code], leave: true }
  if (batch && (isHostsNo(error) || tries >= 3)) return { next: 'singles' }
  if (tries <= RETRY_SECONDS.length) return { next: 'retry', seconds: RETRY_SECONDS[tries - 1] }
  return { next: 'stop', kind: 'silent', leave: true }
}

/** What follows a failed call to our own server (§9.1's table). */
export function afterServerFailure(error, { tries = 1, online = true } = {}) {
  const status = Number(error?.status) || 0
  const code = error?.code || ''
  if (!status && online === false) return { next: 'offline' }
  if (code === 'FRONTEND_SESSION_INVALID') return { next: 'stop', kind: 'signin', leave: false }
  if (code === 'WRONG_ACCOUNT') return { next: 'reload' }
  if (code === 'RECORDS_LEFT') return { next: 'records', collections: inDeletionOrder(error?.collections) }
  if (code === 'HOST_REFUSES') return { next: 'stop', kind: error?.reason === 'deactivated' ? 'deactivated' : 'barred', leave: true }
  if (status === 400 || status === 405 || status === 415) return { next: 'stop', kind: 'server', leave: false }
  if (tries <= RETRY_SECONDS.length) return { next: 'retry', seconds: RETRY_SECONDS[tries - 1] }
  return code === 'HOST_UNREACHABLE' ? { next: 'stop', kind: 'silent', leave: true } : { next: 'stop', kind: 'server', leave: false }
}

/**
 * What the runner does about spaces, from what `refreshSpaces` found (§6):
 * 'delete' | 'none' | 'off' (nothing to do, and the done page says why) |
 * 'unread'.
 */
export function spacesPlan({ answered = false, listed = false, reason = null, known = false } = {}) {
  if (listed) return 'delete'
  if (!known && answered && reason === 'pds') return 'none'
  if (!known && answered && reason === 'backend') return 'off'
  return 'unread'
}

/** What a space of a deletion is to `did`: 'space' (delete it), 'records' (delete theirs in it) or null (leave it alone). */
export function spaceRule(parsed, did) {
  const rule = SPACE_RULES[parsed?.type]
  if (!rule || !did) return null
  const what = parsed.authority === did ? rule.mine : rule.theirs
  return what === 'refuse' ? null : what
}

/* ==========================================================================
   Words (§13)
   ========================================================================== */

const n = (x, one, many = `${one}s`) => `${formatNum(x)} ${x === 1 ? one : many}`
/** The host by name, "bsky.social", or "your host" while it isn't known which it is. */
const hostName = (host) => str(host) || 'your host'
const HostStart = (host) => str(host) || 'Your host'
const at = (handle) => (str(handle) ? `@${handle}` : 'your handle')

/** "3 March", with the year when it isn't this one; '' for no date. */
export function dayWords(iso, now = new Date()) {
  const d = iso ? new Date(iso) : null
  if (!d || Number.isNaN(d.getTime())) return ''
  return d.toLocaleDateString(undefined, { day: 'numeric', month: 'long', ...(d.getFullYear() === now.getFullYear() ? {} : { year: 'numeric' }) })
}

/** "at about 3:40 PM", "tomorrow at about 9:10 AM": when a wait ends. */
export function whenWords(ms, now = Date.now()) {
  const d = new Date(ms)
  const time = clockTime(d)
  const day = (x) => new Date(x.getFullYear(), x.getMonth(), x.getDate()).getTime()
  const days = Math.round((day(d) - day(new Date(now))) / 86400000)
  if (days <= 0) return `at about ${time}`
  if (days === 1) return `tomorrow at about ${time}`
  return `on ${d.toLocaleDateString(undefined, { weekday: 'long' })} at about ${time}`
}

export const MANAGE_APPLE_URL = 'https://apps.apple.com/account/subscriptions'

const has = (billing, provider) => (billing || []).find((b) => b.provider === provider) || null

/** What goes on billing whichever way they choose: `[{ id, text, manage }]`. `billing` null: it couldn't be read. */
export function billingLines(billing, now = new Date()) {
  if (!billing) return [{ id: 'unknown', text: 'If you pay for support through the App Store or Patreon, it goes on billing until you cancel it there.' }]
  const out = []
  const apple = has(billing, 'apple')
  if (apple && apple.renews !== false) out.push({ id: 'apple', text: 'Apple goes on billing your support until you cancel it.', manage: true })
  if (apple && apple.renews === false) {
    const day = dayWords(apple.until, now)
    out.push({ id: 'apple', text: `Your App Store support ${day ? `ends on ${day}` : 'is ending'}. Apple won’t bill it again.` })
  }
  const patreon = has(billing, 'patreon')
  if (patreon && patreon.renews !== false) out.push({ id: 'patreon', text: 'Patreon goes on billing until you cancel there.' })
  return out
}

/** "Crew km (4 people)"; `people` null when the members weren't read. */
export const groupWords = (g) => `${str(g?.name) || NAMELESS_CIRCLE} (${g?.people == null ? 'we couldn’t see who’s in it' : n(g.people, 'person', 'people')})`

/** The circles they made that a deletion ends for someone else: all but one read to hold the owner alone. */
export const groupsToName = (groups) => (groups || []).filter((g) => g.people == null || g.people > 1)

/** "2 circles you made, for everyone in them: Crew km (4 people), Sunday swims (…)."; '' with none. */
export function groupsLine(groups) {
  const named = groupsToName(groups)
  if (!named.length) return ''
  return `${n(named.length, 'circle')} you made, for everyone in ${named.length === 1 ? 'it' : 'them'}: ${named.map(groupWords).join(', ')}.`
}

const HOURLY = 4500
const DAILY = 31500
/** How long the host's limit makes it, for a very large account; '' for the rest. */
export function longLine(total, host = null) {
  if (!(total > HOURLY)) return ''
  const time = total > DAILY ? `about ${n(Math.ceil(total / DAILY), 'day')}` : `about ${n(Math.ceil(total / HOURLY), 'hour')}`
  return `${HostStart(host)} may only let an app delete about 5,000 records an hour, so this can take ${time}. It isn’t finished until this page says so: keep ${APP_NAME} on this device until then.`
}

export const DELETE_WORDS = {
  row: 'Delete account',
  title: 'Delete account',
  dataTitle: `Delete my ${APP_NAME} data`,
  dataLead: 'Your Atmosphere account stays, with everything other apps keep in it. This goes:',
  dataEnd: 'Every other device is signed out when it finishes, and what it hasn’t sent is lost. This can’t be undone.',
  staysTitle: 'This stays',
  manage: 'Manage subscription',
  policy: 'Privacy policy',
  download: 'Download your data',
  downloadNote: 'Your photos and replies aren’t in the file. Save the ones you want first.',
  button: 'Delete my data',
  offline: 'You’re offline.',
  accountTitle: 'Delete my whole account',
  accountStripe: `Your support through Stripe goes on billing unless you delete your ${APP_NAME} data first.`,
  accountStripePerhaps: `If you pay for support through Stripe, it goes on billing unless you delete your ${APP_NAME} data first.`,
  noHost: 'Your host didn’t answer. Try again.',
  tryAgain: 'Try again',
  keep: 'Keep it',
  confirm: 'Delete it all',
  checking: 'Checking',
  cantKeep: `This browser won’t let ${APP_NAME} save anything, so it couldn’t go on after a stop. Try another browser.`,
  notYet: 'Our server isn’t answering, so nothing is deleted yet.',
  device: 'This device wouldn’t let go of everything. Close other tabs and try again.',
  goOn: 'Go on deleting',
  stop: 'Stop',
  accounts: 'Accounts',
  leaveRest: 'Delete what our server keeps and leave the rest',
  withoutSpaces: 'Go on without them',
  signIn: 'Sign in',
  notNow: 'Not now',
  done: 'Done',
  stopTitle: 'Stop deleting?',
  stopText: 'What’s gone stays gone. The rest stays in your account, and you can start again from Settings.',
  accountsNote: 'Deleting waits while you use another account.',
}

/** What "Delete my data" takes: the page's lines. `billing` null: it couldn't be read; undefined: not yet. */
export function goesLines({ counts = {}, spaces = {}, madeChallenge = false, billing } = {}) {
  const { whole, trackers = 0, entries = 0 } = counts
  const counted = [trackers ? n(trackers, 'tracker') : '', entries ? n(entries, 'entry', 'entries') : ''].filter(Boolean)
  const out = [
    whole && counted.length
      ? `${counted.join(', ')}, your photos, and your check-ins, areas, boards and challenges`
      : 'Your trackers, entries and photos, check-ins, areas, boards and challenges',
    `Your follows, likes, replies and blocks, your ${APP_NAME} profile and your settings`,
  ]
  if (spaces.any) out.push('Your private space, and what you added to groups and circles')
  out.push('What our server keeps under your account: sign-ins, reminders, reports you sent and supporter status', 'What’s on this device')
  const groups = groupsLine(spaces.mine)
  if (groups) out.push(groups)
  if (madeChallenge) out.push('Challenges you made end for everyone. The trackers people joined with stay theirs.')
  if (spaces.theirs) out.push('You stay on the member list of circles you’re in until their owners remove you.')
  if (has(billing, 'stripe')) out.push('Your support through Stripe ends. The days left aren’t refunded.')
  if (billing === null) out.push('Support through Stripe, if you pay that way, ends. The days left aren’t refunded.')
  return out
}

/**
 * What stays: the list's rows. `paid`: any support is or was theirs, or it
 * couldn't be read. Feedback (D-61) is another app's records in the account,
 * as a Bluesky post is, and each piece can be deleted from its own page.
 * `groups`: they are in an Atmosphere Group, or nobody could say; a deletion
 * leaves those standing (docs/GROUPS.md), and they can leave one first.
 */
export function staysLines({ library = false, coffee = false, groups = false, paid = false } = {}) {
  return [
    'Posts you shared to Bluesky',
    ...(library ? ['Books in Bookhive and films in Popfeed'] : []),
    ...(coffee ? ['Brews, beans and gear in Arabica'] : []),
    'Feedback you sent, and your votes and replies there',
    ...(groups ? ['Atmosphere Groups you started or joined, and your place in them. Leave or delete a group on its page first.'] : []),
    'Copies others already made',
    'What others wrote to you, and reports others sent about you, so they can be looked into',
    ...(paid ? ['A record of past payments, without your account, so a late notice from Stripe or Apple can’t bring your support back'] : []),
    'Server logs and backups, until they run out',
  ]
}

/** Under "Delete my whole account". */
export const wholeAccountWords = (host, handle) =>
  `This deletes the account itself: your Bluesky, and what every other Atmosphere app keeps in it. It’s done on ${str(host) ? `${host}’s` : 'your host’s'} own page, with your password and a code by email. Make sure it says ${at(handle)} there, then choose Delete account. Once it’s gone, we delete what our server keeps.`

/** Under it, for a host whose page is somewhere else. */
export const noPageWords = (host) => `No such page? Ask ${hostName(host)}.`

export const openHostWords = (host) => `Open ${hostName(host)}`

/** The confirmation: `{ title, text, groups }`. */
export function confirmWords({ counts = {}, spaces = {} } = {}) {
  const { whole, trackers = 0, entries = 0, nothing } = counts
  const counted = [trackers ? n(trackers, 'tracker') : '', entries ? n(entries, 'entry', 'entries') : ''].filter(Boolean)
  const end = 'This can’t be undone.'
  let text = `Everything ${APP_NAME} keeps in this account. ${end}`
  if (whole && nothing && !spaces.any) text = `This account has nothing in it yet. What our server and this device keep goes too. ${end}`
  else if (whole && counted.length) text = `${counted.join(' and ')}, and everything else ${APP_NAME} keeps in this account. ${end}`
  return { title: `Delete your ${APP_NAME} data?`, text, groups: groupsLine(spaces.mine) }
}

/** "640 of 1,316 deleted"; past the total, or with none, "1,340 deleted". */
export function progressWords(deleted, total) {
  return total != null && deleted <= total ? `${formatNum(deleted)} of ${formatNum(total)} deleted` : `${formatNum(deleted)} deleted`
}

/** The toast after a Stop. */
export const stoppedWords = (deleted) => `Stopped. ${deleted ? n(deleted, 'record') : 'No records'} ${deleted === 1 ? 'was' : 'were'} deleted.`

const writeTo = `If it keeps failing, write to ${CONTACT_EMAIL}.`

/** The buttons a deletion shows, beside its Stop and Accounts. */
const button = (id, label, primary = false) => ({ id, label, ...(primary ? { primary: true } : {}) })
const again = button('again', DELETE_WORDS.tryAgain, true)
const leaveRest = button('leave', DELETE_WORDS.leaveRest)

/** §13.4's rows: `{ line, more, actions }` for what stopped it. */
export function problemWords(problem = {}, host = null) {
  const { kind, count: refused = 0, tries = 1, leave = false } = problem
  const rest = leave ? [leaveRest] : []
  const openHost = button('host', openHostWords(host))
  const more = tries >= 3 ? writeTo : ''
  switch (kind) {
    case 'silent':
      return { line: `${HostStart(host)} isn’t answering.`, more, actions: [again, ...rest] }
    case 'refused':
      return { line: `${HostStart(host)} refused to delete ${n(refused, 'record')}.`, more, actions: [again, ...rest] }
    case 'deactivated':
      return {
        line: `Your account is deactivated at ${hostName(host)}, so its records can’t be deleted now. Reactivate it and come back, or delete the whole account there.`,
        more,
        actions: [openHost, { ...again, primary: false }, ...rest],
      }
    case 'barred':
      return { line: `${HostStart(host)} doesn’t let any app change this account now.`, more, actions: [openHost, { ...again, primary: false }, ...rest] }
    case 'scope':
      return { line: `Sign in again first, so ${APP_NAME} may delete everything it saved.`, more: '', actions: [button('signin', DELETE_WORDS.signIn, true)] }
    case 'signin':
      return { line: 'Sign in again to go on.', more: '', actions: [button('signin', DELETE_WORDS.signIn, true), ...rest] }
    case 'busy':
      return {
        line: `Something else is still saving ${APP_NAME} records in this account, such as another device or an agent. Close it there, then try again.`,
        more: '',
        actions: [again, ...rest],
      }
    case 'spaces':
      return {
        line: 'Your private spaces didn’t load, so they aren’t deleted yet.',
        more,
        actions: [again, ...(tries >= 3 ? [button('without', DELETE_WORDS.withoutSpaces)] : [])],
      }
    case 'device':
      return {
        line: DELETE_WORDS.device,
        more: '',
        actions: [again, button('notnow', DELETE_WORDS.notNow)],
      }
    default:
      return { line: 'Our server isn’t answering, so what it keeps isn’t deleted yet.', more, actions: [again] }
  }
}

/**
 * The deleting page for a runner's state: `{ title, line, more, hold,
 * progress, actions, stop, accounts, awake, status }`. `state` is
 * { step, deleted, total, wait, problem, host, stopping }, `step` one of
 * 'question' | 'records' | 'spaces' | 'server' | 'device' | 'elsewhere',
 * `wait` null | 'offline' | { until } (ms on this device's clock, only
 * printed). `status` is what a screen reader hears when the state changes;
 * it never holds the figure.
 */
export function deletingView(state = {}, now = Date.now()) {
  const { step = 'question', deleted = 0, total = null, wait = null, problem = null, host = null } = state
  const out = { title: 'Deleting your data', line: '', more: '', hold: '', progress: null, actions: [], stop: true, accounts: true, awake: false, status: '' }
  if (step === 'question') {
    const gone = deleted > 0 ? ` ${n(deleted, 'record')} ${deleted === 1 ? 'is' : 'are'} gone.` : ''
    out.title = 'Go on deleting?'
    out.line = `You started deleting this account’s ${APP_NAME} data.${gone}`
    out.more = `Everything ${APP_NAME} keeps in this account now goes too, also what you saved since.`
    out.actions = [button('go', DELETE_WORDS.goOn, true)]
    return out
  }
  if (step === 'elsewhere') {
    out.line = 'It’s going on in another tab.'
    out.stop = false
    out.status = out.line
    return out
  }
  if (problem) {
    const w = problemWords(problem, host)
    out.line = w.line
    out.more = w.more
    out.actions = w.actions
    out.status = [w.line, w.more].filter(Boolean).join(' ')
    if (problem.kind === 'device') {
      out.stop = false
      out.accounts = false
    }
    return out
  }
  if (step === 'device') {
    out.line = 'Clearing this device.'
    out.stop = false
    out.accounts = false
    out.status = out.line
    return out
  }
  if (wait) {
    out.line =
      wait === 'offline'
        ? 'You’re offline. It goes on when you’re back.'
        : `${HostStart(host)} limits how much can be deleted at a time. It goes on ${whenWords(wait.until, now)} if this page is still open.`
    out.status = out.line
    if (step === 'records') out.more = progressWords(deleted, total)
    return out
  }
  if (step === 'server') {
    out.line = 'Deleting what our server keeps. This takes about half a minute.'
    out.stop = false
    out.accounts = false
    out.awake = true
    out.status = out.line
    return out
  }
  out.awake = true
  out.hold = 'Keep this page open.'
  if (step === 'spaces') {
    out.line = 'Deleting your private spaces.'
    out.status = out.line
    return out
  }
  out.line = progressWords(deleted, total)
  out.progress = total != null && deleted <= total ? { value: deleted, max: Math.max(total, 1) } : null
  out.status = 'Deleting your records.'
  return out
}

/**
 * Should the figure be said aloud again? At most every 30 seconds, and only
 * once another tenth has gone (with no total, only the seconds count).
 */
export function sayFigure({ deleted = 0, total = null, saidAt = 0, saidDeleted = 0, now = 0 } = {}) {
  if (now - saidAt < 30000 || deleted <= saidDeleted) return false
  return total == null || deleted > total || deleted - saidDeleted >= total / 10
}

/** The done page: `{ title, lead, left, notes }`. `next` is the account they carry on as (utils/accounts.js#carryOnWords). */
export function doneWords(note, { carryOn = '', now = new Date() } = {}) {
  const x = cleanNote(note) || cleanNote({})
  const host = hostName(x.host)
  const l = x.left
  const all = isAllGone(x)
  const left = []
  if (l.records === 'refused') left.push(`${l.count ? n(l.count, 'record') : 'Some records'} ${host} refused to delete. ${l.count === 1 ? 'It’s' : 'They’re'} still in your account.`)
  else if (l.records === 'deactivated') left.push(`Your records, because your account is deactivated at ${host}. Reactivate it, sign in here and choose Delete account again, or delete the whole account there.`)
  else if (l.records === 'barred') left.push(`Your records, because ${host} doesn’t let any app change this account now. Only ${host} can delete them.`)
  else if (l.records === 'silent') left.push(`Perhaps your records: ${host} didn’t answer. When it does, sign in here and choose Delete account again.`)
  else if (l.records) left.push('Some records in your account. Sign in here and choose Delete account again.')
  if (l.spaces) left.push(`${l.spaces === 'known' ? 'Your private spaces' : 'Any private spaces you have'}: they couldn’t be reached. Sign in here later and choose Delete account again.`)
  if (l.other.length) left.push(`Records from an early version, which this app can’t delete: ${l.other.join(', ')}.`)
  const notes = []
  if (x.stripe === 'cancelled') notes.push({ id: 'stripe', text: 'Your support through Stripe is cancelled.' })
  if (x.stripe === 'pending') notes.push({ id: 'stripe', text: `Your support through Stripe isn’t cancelled yet. We keep trying until it is. If you’re charged again, write to ${CONTACT_EMAIL}.` })
  notes.push(...billingLines(x.billing, now))
  if (x.spacesOff) notes.push({ id: 'spaces', text: 'Private spaces are switched off here at the moment, so none was looked for.' })
  notes.push({ id: 'connected', text: `If ${host} still lists ${APP_NAME} as a connected app, you can remove it there.` })
  if (carryOn) notes.push({ id: 'next', text: carryOn })
  return {
    title: all ? 'Your data is deleted' : 'Most of your data is deleted',
    lead: all
      ? `Your ${APP_NAME} records, what our server kept under your account and what was on this device are gone. Your Atmosphere account is still yours.`
      : 'What our server kept under your account and what was on this device are gone. This is left:',
    left,
    notes,
  }
}

/** A device that hears the account's data was deleted elsewhere (a toast). */
export function erasedWords(handle, unsent = 0) {
  const who = str(handle) ? `@${handle}’s` : 'This account’s'
  const lost = unsent ? ` ${n(unsent, 'change')} that ${unsent === 1 ? 'was' : 'were'} never sent ${unsent === 1 ? 'is' : 'are'} gone.` : ''
  return `${who} ${APP_NAME} data was deleted, so it’s signed out and cleared here.${lost}`
}

/** The first drain after a sign-in found the account emptied. */
export const emptiedWords = (waiting) =>
  `This account’s ${APP_NAME} data was deleted, so ${n(waiting, 'change')} waiting here ${waiting === 1 ? 'wasn’t' : 'weren’t'} sent.`

export const UNFINISHED = 'Deleting isn’t finished'
export const UNFINISHED_SIGNED_OUT = 'Deleting isn’t finished. Sign in to go on.'

/** Forget's first press in Accounts: what it would lose ('' when nothing). `who` as accountLabel names them. */
export function forgetWarning(who, { unsent = 0, flagged = false } = {}) {
  if (flagged) return `Deleting ${who} isn’t finished. Forget it again to leave the rest in the account.`
  if (!unsent) return ''
  return `${who} has ${n(unsent, 'change')} that ${unsent === 1 ? 'was' : 'were'} never sent. Forget it again to lose ${unsent === 1 ? 'it' : 'them'}.`
}

/** The host's own account page (§12): `path` a host's `accountPath`, `<did>` filled in. */
export function accountPageUrl(host, { did = '', path = null } = {}) {
  if (!str(host)) return null
  try {
    const u = new URL(`https://${host}`)
    if (u.host !== host.toLowerCase() || u.username || u.password) return null
    u.pathname = str(path) && isDid(did) ? path.replaceAll('<did>', did) : '/account'
    return u.toString()
  } catch {
    return null
  }
}
