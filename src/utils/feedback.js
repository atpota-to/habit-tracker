// Feedback (D-60), the pure model: the records a person's feedback, replies
// and votes are written as, who may moderate, what the board and a thread
// show once everything read is joined, and every word the screens say.
//
// The records are userinput.app's (`app.userinput.*`), kept in the repo of
// whoever wrote them. Architecture rule 25: they are built only here and
// written only through services/feedbackService.js, over the network.
//
//   Who decides what. The board belongs to one account (its owner). A
//   `member` record counts only in the owner's repo; a status, a pin, a hide
//   or a lock counts only in the repo of the owner or of someone a member
//   record names. Anyone can write such a record in their own repo, so the
//   service reads them from those repos alone and `moderationOf` checks the
//   author again.
//
//   What is yours is read from your own repo, never from the index, which
//   runs a few seconds behind: `feedbackItems` and `threadView` leave the
//   index's copies of your records out and take `own` in their place, so
//   what you just sent is there and what you just deleted is not.
//
// Nothing here imports state, hooks or ui.
import { FEEDBACK_LIMITS, FEEDBACK_SPACE_DEFAULTS, USERINPUT } from '../constants/feedback.js'

// ---- addresses and small things ------------------------------------------

/** `at://did/collection/rkey` as its parts, or null. */
export function uriParts(uri) {
  const m = /^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/.exec(String(uri || ''))
  return m ? { did: m[1], collection: m[2], rkey: m[3] } : null
}

export const feedbackUri = (did, rkey) => `at://${did}/${USERINPUT.discussion}/${rkey}`

/** What a record names another by: its address and the version it was. */
export const strongRef = (r) => ({ uri: r.uri, cid: r.cid })

const iso = (now) => (now instanceof Date ? now : new Date(now ?? Date.now())).toISOString()
const ms = (at) => {
  const t = Date.parse(at)
  return Number.isFinite(t) ? t : 0
}
const text = (v) => (typeof v === 'string' ? v : '')

const segmenter = typeof Intl !== 'undefined' && Intl.Segmenter ? new Intl.Segmenter(undefined, { granularity: 'grapheme' }) : null
/** Characters as a person counts them, the lexicon's `maxGraphemes`. */
export function graphemes(value) {
  const s = text(value)
  if (!segmenter) return Array.from(s).length
  let n = 0
  for (const _ of segmenter.segment(s)) n += 1
  return n
}

const encoder = typeof TextEncoder !== 'undefined' ? new TextEncoder() : null
const bytes = (value) => (encoder ? encoder.encode(text(value)).length : text(value).length * 3)
/**
 * Whether `value` is past a limit of `max` characters: the lexicons allow so
 * many graphemes and twice as many bytes (`maxGraphemes`, `maxLength`), so a
 * text in a script of three bytes a character is long sooner.
 */
export const tooLong = (value, max) => graphemes(value) > max || bytes(value) > max * 2

// ---- statuses --------------------------------------------------------------

// The lexicon's nine states, in the order a piece of feedback moves through
// them. `resolved`: nothing more is going to happen to it, so the board's
// default view leaves it out. `said`: the toast after a moderator sets it.
export const FEEDBACK_STATES = Object.freeze([
  Object.freeze({ value: 'open', label: 'Open', said: 'Marked open.' }),
  Object.freeze({ value: 'under-review', label: 'Under review', said: 'Marked under review.' }),
  Object.freeze({ value: 'backlog', label: 'Backlog', said: 'Moved to the backlog.' }),
  Object.freeze({ value: 'planned', label: 'Planned', said: 'Marked planned.' }),
  Object.freeze({ value: 'in-progress', label: 'In progress', said: 'Marked in progress.' }),
  Object.freeze({ value: 'implemented', label: 'Done', said: 'Marked done.', resolved: true }),
  Object.freeze({ value: 'declined', label: 'Declined', said: 'Marked declined.', resolved: true }),
  Object.freeze({ value: 'duplicate', label: 'Duplicate', said: 'Marked a duplicate.', resolved: true }),
  Object.freeze({ value: 'closed', label: 'Closed', said: 'Closed.', resolved: true }),
])
const STATE_BY_VALUE = new Map(FEEDBACK_STATES.map((s) => [s.value, s]))
export const DEFAULT_STATE = 'open'

/** A state the lexicon knows, else null (a record from a newer version of it). */
export const stateOf = (value) => STATE_BY_VALUE.get(value) || null
export const stateLabel = (value) => stateOf(value)?.label || 'Open'
export const isResolved = (value) => !!stateOf(value)?.resolved

// ---- kinds -------------------------------------------------------------------

/**
 * The board's kinds: the space record's own tags, `[{ value, label }]`, each
 * once. A space with none (or not read) has the defaults, so the form always
 * has something to offer.
 */
export function kindsOf(space) {
  const seen = new Set()
  const out = []
  for (const t of Array.isArray(space?.value?.tags) ? space.value.tags : []) {
    const value = text(t?.value).trim()
    if (!value || seen.has(value)) continue
    seen.add(value)
    out.push({ value, label: text(t?.label).trim() || value })
  }
  return out.length ? out : FEEDBACK_SPACE_DEFAULTS.tags.map((t) => ({ ...t }))
}

// A discussion's kind: the first of its tags the board knows, else its first.
function kindOf(tags, kinds) {
  const list = (Array.isArray(tags) ? tags : []).map(text).filter(Boolean)
  const known = list.find((t) => kinds.some((k) => k.value === t))
  const value = known || list[0] || null
  if (!value) return { kind: null, kindLabel: '' }
  return { kind: value, kindLabel: kinds.find((k) => k.value === value)?.label || value }
}

// ---- records ---------------------------------------------------------------

/** The board itself, written once by its owner. */
export function spaceRecord({ name, description, tags } = FEEDBACK_SPACE_DEFAULTS, { now } = {}) {
  return {
    $type: USERINPUT.space,
    name,
    ...(description ? { description } : {}),
    tags: (tags || []).map((t) => ({ value: t.value, label: t.label })),
    createdAt: iso(now),
  }
}

/** A draft as it is saved: trimmed, and no kind the board doesn't have. */
export function cleanDraft(draft, { kinds = [] } = {}) {
  const kind = kinds.some((k) => k.value === draft?.kind) ? draft.kind : null
  return { kind, title: text(draft?.title).trim().replace(/\s+/g, ' '), body: text(draft?.body).trim() }
}

/**
 * Why a draft can't be sent, or null: 'kind', 'title', 'titleLong',
 * 'bodyLong'. The Send button says it (`sendWords`).
 */
export function draftProblem(draft, { kinds = [] } = {}) {
  const d = cleanDraft(draft, { kinds })
  if (!d.kind) return 'kind'
  if (!d.title) return 'title'
  if (tooLong(d.title, FEEDBACK_LIMITS.title)) return 'titleLong'
  if (tooLong(d.body, FEEDBACK_LIMITS.body)) return 'bodyLong'
  return null
}

export function sendWords(problem, { editing = false } = {}) {
  if (problem === 'kind') return 'Pick a kind'
  if (problem === 'title') return 'Add a title'
  if (problem === 'titleLong') return 'Shorten the title'
  if (problem === 'bodyLong') return 'Shorten the details'
  return editing ? 'Save' : 'Send'
}

/** New feedback. `space` is the board's record, `{ uri, cid }`. */
export function discussionRecord(draft, { space, kinds = [], now } = {}) {
  const d = cleanDraft(draft, { kinds })
  return {
    $type: USERINPUT.discussion,
    space: strongRef(space),
    title: d.title,
    ...(d.body ? { body: d.body } : {}),
    ...(d.kind ? { tags: [d.kind] } : {}),
    createdAt: iso(now),
  }
}

/**
 * An edit, laid over the record as the host has it: every field this app
 * doesn't show is kept (pictures added in another app, a tag that is no
 * kind of ours), and so is when it was first sent.
 */
export function editedDiscussion(held, draft, { kinds = [] } = {}) {
  const d = cleanDraft(draft, { kinds })
  const others = (Array.isArray(held?.tags) ? held.tags : []).filter((t) => !kinds.some((k) => k.value === t))
  const tags = [...(d.kind ? [d.kind] : []), ...others].slice(0, 8)
  const out = { ...held, $type: USERINPUT.discussion, title: d.title }
  if (d.body) out.body = d.body
  else delete out.body
  if (tags.length) out.tags = tags
  else delete out.tags
  return out
}

/** A draft from a piece of feedback, for its edit. */
export const draftOf = (item) => ({ kind: item?.kind || null, title: item?.title || '', body: item?.body || '' })

export function replyRecord({ subject, body }, { now } = {}) {
  return { $type: USERINPUT.reply, subject: strongRef(subject), body: text(body).trim(), createdAt: iso(now) }
}

/** Why a reply can't be sent, or null. */
export function replyProblem(body) {
  const b = text(body).trim()
  if (!b) return 'empty'
  return tooLong(b, FEEDBACK_LIMITS.body) ? 'long' : null
}

/** A vote. Written under the subject's own record key, so one person has one. */
export function voteRecord(subject, { now } = {}) {
  return { $type: USERINPUT.upvote, subject: strongRef(subject), createdAt: iso(now) }
}

export function statusRecord({ subject, state, note }, { now } = {}) {
  const words = text(note).trim()
  return {
    $type: USERINPUT.status,
    subject: strongRef(subject),
    state: stateOf(state) ? state : DEFAULT_STATE,
    ...(words ? { note: words } : {}),
    createdAt: iso(now),
  }
}

export const noteProblem = (note) => (tooLong(text(note).trim(), FEEDBACK_LIMITS.note) ? 'long' : null)

export function memberRecord({ space, did, role = 'moderator' }, { now } = {}) {
  return { $type: USERINPUT.member, space: strongRef(space), subject: did, role, createdAt: iso(now) }
}

/** A pin or a hide: `kind` is 'pin' or 'hide'. Deleting the record takes it back. */
export function markRecord(kind, { space, subject }, { now } = {}) {
  return { $type: kind === 'pin' ? USERINPUT.pin : USERINPUT.hide, space: strongRef(space), subject: strongRef(subject), createdAt: iso(now) }
}

/** Replies closed from now. Deleting the record opens them again. */
export function lockRecord({ subject }, { now } = {}) {
  const at = iso(now)
  return { $type: USERINPUT.lock, subject: strongRef(subject), lockedAt: at, createdAt: at }
}

// ---- who moderates -------------------------------------------------------------

/**
 * The people a board's owner named, from the member records in the OWNER'S
 * repo: `[{ did, role, uri }]`, each person once (their newest record).
 */
export function memberRows(members = [], spaceUri) {
  const byDid = new Map()
  for (const r of members || []) {
    const v = r?.value
    if (!v || v.space?.uri !== spaceUri) continue
    const did = text(v.subject)
    if (!/^did:[a-z]+:.+/.test(did)) continue
    if (v.role !== 'moderator' && v.role !== 'admin') continue
    const held = byDid.get(did)
    if (!held || ms(v.createdAt) >= held.at) byDid.set(did, { did, role: v.role, uri: r.uri, at: ms(v.createdAt) })
  }
  return [...byDid.values()].sort((a, b) => a.at - b.at || a.did.localeCompare(b.did)).map(({ at: _at, ...row }) => row)
}

/** Everyone whose status, pin, hide or lock counts: the owner, then the members. */
export function moderatorsOf(ownerDid, members = [], spaceUri) {
  return [...new Set([ownerDid, ...memberRows(members, spaceUri).map((m) => m.did)])].filter(Boolean)
}

/** What someone is to the board: 'owner', 'moderator' or null. */
export function roleOf(did, { ownerDid, moderators = [] } = {}) {
  if (!did) return null
  if (did === ownerDid) return 'owner'
  return moderators.includes(did) ? 'moderator' : null
}

// Whose repo a record was read from is its author: the service tags each with
// `did`, and the address says the same.
const authorOf = (r) => r?.did || uriParts(r?.uri)?.did || null

/**
 * The moderators' records as what they decide. Only a record in a
 * moderator's own repo counts; a pin or a hide only for this board.
 *
 *   status  Map(subject uri → { state, note, by, at, uri })   the newest
 *   pins    Map(subject uri → [{ by, uri }])
 *   hides   Map(subject uri → [{ by, uri }])
 *   locks   Map(subject uri → [{ by, uri, lockedAt }])
 */
export function moderationOf({ statuses = [], pins = [], hides = [], locks = [] } = {}, { spaceUri, moderators = [] } = {}) {
  const may = new Set(moderators)
  const status = new Map()
  for (const r of statuses || []) {
    const by = authorOf(r)
    const v = r?.value
    const subject = v?.subject?.uri
    if (!by || !may.has(by) || !subject || !stateOf(v.state)) continue
    const at = ms(v.createdAt)
    const held = status.get(subject)
    if (held && (held.at > at || (held.at === at && String(held.uri) > String(r.uri)))) continue
    status.set(subject, { state: v.state, note: text(v.note).trim(), by, at, uri: r.uri })
  }
  const marks = (records, forBoard) => {
    const out = new Map()
    for (const r of records || []) {
      const by = authorOf(r)
      const v = r?.value
      const subject = v?.subject?.uri
      if (!by || !may.has(by) || !subject) continue
      if (forBoard && v.space?.uri !== spaceUri) continue
      const row = { by, uri: r.uri, ...(v.lockedAt ? { lockedAt: ms(v.lockedAt) } : {}) }
      out.set(subject, [...(out.get(subject) || []), row])
    }
    return out
  }
  return { status, pins: marks(pins, true), hides: marks(hides, true), locks: marks(locks, false) }
}

export const NO_MODERATION = Object.freeze({ status: new Map(), pins: new Map(), hides: new Map(), locks: new Map() })

/** When replies closed (the earliest lock), or null while they are open. */
export function lockedAtOf(moderation, uri) {
  const locks = moderation?.locks?.get(uri) || []
  if (!locks.length) return null
  return Math.min(...locks.map((l) => l.lockedAt || 0))
}

/**
 * What a moderator can do about one mark on one thing: 'add' (nobody has),
 * 'remove' (theirs is the only one, or one of them) or 'theirs' (only
 * another moderator's record holds it, and only they can delete it).
 */
export function markChoice(rows = [], me) {
  if (!rows.length) return 'add'
  return rows.some((r) => r.by === me) ? 'remove' : 'theirs'
}

// ---- counts ------------------------------------------------------------------

/** How long what this device did stands over the index's count of it. */
export const COUNT_GRACE_MS = 2 * 60 * 1000

/**
 * A count to show: the index's, under what this device did while the index
 * may not have heard of it yet (`over`: `{ votes?, replies?, until }`).
 */
export function shownCounts(indexed, over, now = Date.now()) {
  const base = { votes: Math.max(0, Number(indexed?.votes) || 0), replies: Math.max(0, Number(indexed?.replies) || 0) }
  if (!over || !(now < over.until)) return base
  return {
    votes: over.votes != null ? Math.max(0, over.votes) : base.votes,
    replies: over.replies != null ? Math.max(0, over.replies) : base.replies,
  }
}

// ---- the board -----------------------------------------------------------------

// One discussion record as an item, or null when it isn't one of this board's.
function itemOf(record, { spaceUri, kinds, me }) {
  const at = uriParts(record?.uri)
  const v = record?.value
  if (!at || at.collection !== USERINPUT.discussion || !v) return null
  if (v.space?.uri !== spaceUri) return null
  const title = text(v.title).trim()
  if (!title) return null
  return {
    uri: record.uri,
    cid: record.cid || null,
    did: at.did,
    rkey: at.rkey,
    title,
    body: text(v.body).trim(),
    ...kindOf(v.tags, kinds),
    createdAt: text(v.createdAt),
    at: ms(v.createdAt),
    mine: !!me && at.did === me,
    value: v,
  }
}

/**
 * The board's items, joined: others' discussions as the index listed them,
 * yours from your own repo, each with its counts, whether you voted, and what
 * the moderators decided. In no order (`boardView` sorts).
 *
 *   indexed     [{ uri, cid, value }]  the index's listing, hydrated
 *   own         [{ uri, cid, value }]  your own discussions (any board's)
 *   counts      { [uri]: { votes, replies } }
 *   overlay     { [uri]: { votes?, replies?, until } }
 *   voted       Set of subject uris you upvoted, or null when not read
 *   moderation  moderationOf's answer
 */
export function feedbackItems({ space, indexed = [], own = [], me = null, counts = {}, overlay = {}, voted = null, moderation = NO_MODERATION, now = Date.now() } = {}) {
  const spaceUri = space?.uri
  if (!spaceUri) return []
  const kinds = kindsOf(space)
  const seen = new Set()
  const out = []
  const add = (record) => {
    const item = itemOf(record, { spaceUri, kinds, me })
    if (!item || seen.has(item.uri)) return
    seen.add(item.uri)
    const status = moderation.status.get(item.uri) || null
    const lockedAt = lockedAtOf(moderation, item.uri)
    out.push({
      ...item,
      ...shownCounts(counts[item.uri], overlay[item.uri], now),
      voted: voted ? voted.has(item.uri) : null,
      state: status?.state || DEFAULT_STATE,
      status,
      pinned: (moderation.pins.get(item.uri) || []).length > 0,
      hidden: (moderation.hides.get(item.uri) || []).length > 0,
      locked: lockedAt != null,
      lockedAt,
    })
  }
  for (const r of own || []) add(r)
  // The index's copy of one of yours is behind your repo's: left out.
  for (const r of indexed || []) if (!me || uriParts(r?.uri)?.did !== me) add(r)
  return out
}

export const BOARD_TABS = Object.freeze([
  Object.freeze({ value: 'top', label: 'Top' }),
  Object.freeze({ value: 'new', label: 'New' }),
  Object.freeze({ value: 'yours', label: 'Yours' }),
])

const newest = (a, b) => b.at - a.at || String(b.rkey).localeCompare(String(a.rkey))
const top = (a, b) => b.votes - a.votes || newest(a, b)
const pinnedFirst = (order) => (a, b) => Number(b.pinned) - Number(a.pinned) || order(a, b)

/** Whether `viewer` is shown an item: a hidden one only to its author and the moderators. */
export const canSee = (item, { isModerator = false } = {}) => !item.hidden || isModerator || item.mine

/**
 * The list a tab shows. Top and New: what the two filters leave, pinned
 * first. Yours: everything you sent, whatever became of it, newest first.
 */
export function boardView(items = [], { tab = 'top', kind = 'all', show = 'active', isModerator = false } = {}) {
  const seen = items.filter((i) => canSee(i, { isModerator }))
  if (tab === 'yours') return seen.filter((i) => i.mine).sort(newest)
  return seen
    .filter((i) => kind === 'all' || i.kind === kind)
    .filter((i) => (show === 'all' ? true : show === 'active' ? !isResolved(i.state) : i.state === show))
    .sort(pinnedFirst(tab === 'new' ? newest : top))
}

/** The Show select: Active, each state something on the board is in, Everything. */
export function showOptions(items = [], { isModerator = false } = {}) {
  const has = new Set(items.filter((i) => canSee(i, { isModerator })).map((i) => i.state))
  return [
    { value: 'active', label: 'Active' },
    ...FEEDBACK_STATES.filter((s) => has.has(s.value)).map((s) => ({ value: s.value, label: s.label })),
    { value: 'all', label: 'Everything' },
  ]
}

export const kindOptions = (kinds = []) => [{ value: 'all', label: 'Every kind' }, ...kinds.map((k) => ({ value: k.value, label: k.label }))]

/** A filter still on offer, else its default: a state nothing is in any more. */
export const heldChoice = (value, options, fallback) => (options.some((o) => o.value === value) ? value : fallback)

// ---- a thread --------------------------------------------------------------------

/**
 * A discussion's replies, joined as the board's items are: others' from the
 * index, yours from your repo, oldest first. One written after replies were
 * closed is left out for everyone; a hidden one is shown only to its author
 * and the moderators, marked.
 *
 *   → [{ uri, cid, did, rkey, body, createdAt, at, mine, team, hidden }]
 */
export function threadView({ subjectUri, indexed = [], own = [], me = null, moderation = NO_MODERATION, moderators = [], isModerator = false } = {}) {
  const lockedAt = lockedAtOf(moderation, subjectUri)
  const team = new Set(moderators)
  const seen = new Set()
  const out = []
  const add = (record) => {
    const at = uriParts(record?.uri)
    const v = record?.value
    if (!at || at.collection !== USERINPUT.reply || !v || v.subject?.uri !== subjectUri) return
    const body = text(v.body).trim()
    if (!body || seen.has(record.uri)) return
    seen.add(record.uri)
    const when = ms(v.createdAt)
    if (lockedAt != null && when > lockedAt) return
    const mine = !!me && at.did === me
    const hidden = (moderation.hides.get(record.uri) || []).length > 0
    if (hidden && !mine && !isModerator) return
    out.push({ uri: record.uri, cid: record.cid || null, did: at.did, rkey: at.rkey, body, createdAt: text(v.createdAt), at: when, mine, team: team.has(at.did), hidden })
  }
  for (const r of own || []) add(r)
  for (const r of indexed || []) if (!me || uriParts(r?.uri)?.did !== me) add(r)
  return out.sort((a, b) => a.at - b.at || String(a.rkey).localeCompare(String(b.rkey)))
}

// ---- words -----------------------------------------------------------------------

// ---- the store's reads, joined for a screen ----------------------------------------

/**
 * The board as a screen reads it, from the store's entry for the account
 * (state/feedbackStore.js#EMPTY's shape): `{ space, kinds, items, moderation,
 * moderators, members, role }`. `me` is the account's DID, `ownerDid` the
 * board's owner's.
 */
export function boardOf(entry, { me = null, ownerDid, now = Date.now() } = {}) {
  const space = entry?.space || null
  const moderators = entry?.mod?.moderators || [ownerDid]
  const moderation = entry?.mod && space ? moderationOf(entry.mod, { spaceUri: space.uri, moderators }) : NO_MODERATION
  const voted = entry?.own ? new Set(entry.own.votes.map((r) => r.value?.subject?.uri).filter(Boolean)) : null
  const extra = Object.values(entry?.extra || {})
    .map((e) => e?.record)
    .filter(Boolean)
  const items = feedbackItems({
    space,
    indexed: [...(entry?.indexed || []), ...extra],
    own: entry?.own?.discussions || [],
    me,
    counts: entry?.counts || {},
    overlay: entry?.overlay || {},
    voted,
    moderation,
    now,
  })
  return {
    space,
    kinds: kindsOf(space),
    items,
    moderation,
    moderators,
    members: space ? memberRows(entry?.mod?.members || [], space.uri) : [],
    role: roleOf(me, { ownerDid, moderators }),
  }
}

/** One discussion's replies as its page draws them, from the same entry and `boardOf`'s answer. */
export function threadOf(entry, board, uri, { me = null } = {}) {
  return threadView({
    subjectUri: uri,
    indexed: entry?.threads?.[uri]?.records || [],
    own: entry?.own?.replies || [],
    me,
    moderation: board.moderation,
    moderators: board.moderators,
    isModerator: !!board.role,
  })
}

/** Who wrote something: "You", their name, their handle, else "Someone". */
export function authorWords(item, profile = null) {
  if (item?.mine) return 'You'
  if (profile?.displayName) return profile.displayName
  if (profile?.handle) return `@${String(profile.handle).replace(/^@/, '')}`
  return 'Someone'
}

/** "12 votes", "1 vote". */
export const voteWords = (n) => `${n} ${n === 1 ? 'vote' : 'votes'}`
/** "3 replies", "1 reply", '' for none. */
export const replyWords = (n) => (n > 0 ? `${n} ${n === 1 ? 'reply' : 'replies'}` : '')

/** The vote button's name: what a press does, and the count. */
export const voteLabel = (item) => `${item.voted ? 'Take back your vote' : 'Vote for this'}, ${voteWords(item.votes)}`

export const FEEDBACK_COPY = Object.freeze({
  title: 'Feedback',
  send: 'Send feedback',
  // The one public-record sentence on each screen (spec §7).
  public: 'Feedback is public. It is saved in your account, and anyone can read it, here and in other apps.',
  empty: Object.freeze({
    title: 'No feedback yet',
    line: 'Found a bug, or want something the app doesn’t do? Say so here.',
  }),
  emptyFilter: Object.freeze({ title: 'Nothing matches', line: 'Try another kind, or show everything.' }),
  emptyYours: Object.freeze({ title: 'You haven’t sent any', line: 'What you send shows here, with what became of it.' }),
  closed: Object.freeze({ title: 'Feedback isn’t open yet', line: 'Until it is, you can write to us.', action: 'Contact' }),
  setup: Object.freeze({
    title: 'Set up the feedback board',
    line: 'This saves the board to this account. What people send then shows here.',
    action: 'Set up feedback',
    done: 'The board is set up.',
    failed: 'That didn’t save. Try again.',
  }),
  failed: Object.freeze({
    title: 'Feedback didn’t load',
    line: 'Check the connection and try again.',
    offline: 'It loads when you’re back online.',
  }),
  partial: 'Some feedback didn’t load.',
  missing: Object.freeze({ title: 'This feedback isn’t here', line: 'It may have been deleted.' }),
  more: 'Show more',
  allow: Object.freeze({
    title: 'Allow feedback',
    line: 'Feedback is saved in your account as public records, so your account’s server asks you first. You come back here afterwards.',
    action: 'Continue',
  }),
  form: Object.freeze({
    newTitle: 'Send feedback',
    editTitle: 'Edit feedback',
    kind: 'Kind',
    title: 'Title',
    body: 'Details',
    bodyNote: 'Optional',
    bugHint: 'What happened, and what you expected.',
    sent: 'Sent. Thank you.',
    saved: 'Saved.',
    failed: 'That didn’t send. Try again.',
    offline: 'You’re offline. Send it when you’re back online.',
  }),
  remove: Object.freeze({
    item: 'Delete',
    title: 'Delete this feedback?',
    line: 'Replies and votes stay in the accounts of the people who left them, and stop showing here.',
    done: 'Deleted.',
    failed: 'That didn’t delete. Try again.',
    reply: 'Delete reply',
    replyDone: 'Reply deleted.',
  }),
  thread: Object.freeze({
    heading: 'Replies',
    field: 'Add a reply',
    send: 'Reply',
    closed: 'Replies are closed.',
    failed: 'The replies didn’t load.',
    replyFailed: 'That didn’t send. Try again.',
    team: 'Team',
  }),
  hidden: Object.freeze({
    mine: 'A moderator hid this. Only you and the moderators see it.',
    moderator: 'Hidden. Only its author and the moderators see it.',
    reply: 'Hidden',
  }),
  pinned: 'Pinned',
  status: Object.freeze({
    item: 'Set status',
    title: 'Set status',
    legend: 'Status',
    note: 'Note',
    noteNote: 'Optional',
    noteHint: 'Shown under the status.',
    save: 'Save',
    rowLabel: 'Status',
    failed: 'The status didn’t save. Try again.',
  }),
  marks: Object.freeze({
    pin: Object.freeze({ add: 'Pin to the top', remove: 'Unpin', theirs: 'Pinned by another moderator', added: 'Pinned.', removed: 'Unpinned.' }),
    hide: Object.freeze({ add: 'Hide', remove: 'Show again', theirs: 'Hidden by another moderator', added: 'Hidden.', removed: 'Showing again.' }),
    lock: Object.freeze({ add: 'Close replies', remove: 'Open replies', theirs: 'Closed by another moderator', added: 'Replies closed.', removed: 'Replies open.' }),
    failed: 'That didn’t save. Try again.',
  }),
  moderators: Object.freeze({
    item: 'Moderators',
    title: 'Moderators',
    line: 'A moderator can set a status, pin, hide and close replies. Who moderates is public.',
    field: 'Handle',
    add: 'Add',
    remove: 'Remove',
    none: 'Only this account moderates.',
    unknown: 'No account has that handle.',
    already: 'They already moderate.',
    self: 'This account already moderates.',
    added: 'Added.',
    removed: 'Removed.',
    failed: 'That didn’t save. Try again.',
  }),
})

/** The item page's status line: "Planned · Ethogram · 2 Jan" is built by the screen from these. */
export function statusWords(item) {
  if (!item?.status) return null
  return { label: stateLabel(item.status.state), note: item.status.note || '', by: item.status.by, at: item.status.at }
}

/** What a failed write says: the session's own words where it is about the session. */
export function writeWords(error, fallback) {
  if (error?.code === 'OFFLINE') return 'You’re offline. Try that again when you’re back online.'
  if (error?.code === 'SCOPE_MISSING') return 'Allow feedback first, then try once more.'
  if (error?.code === 'FRONTEND_SESSION_INVALID' || error?.code === 'OAUTH_SESSION_MISSING') return 'Sign in again first, then try once more.'
  return fallback
}
