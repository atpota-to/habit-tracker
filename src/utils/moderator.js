// The moderator's side of moderation (D-66; docs/MODERATION.md §4): what a
// moderator may do to what, the words of every control, and the queue as the
// Moderation page lists it. Pure, so scripts/check-moderation.mjs can test
// it; the iOS app's Moderator.swift is held to it by a fixture.
//
// A moderator is an account the backend's MODERATOR_DIDS names. The session
// says so (`useAuth().moderator`), which only decides what is drawn: the
// server checks every action itself.
//
// Three things can be done, each undone the same way:
//
//   hide    one record (a check-in, a reply or a note, a tracker, a challenge)
//           isn't shown to anyone else
//   limit   an account is kept off the feeds (All, Following, Discover,
//           Starting soon, the leaderboard); its pages still open by a link
//   stop    nothing of an account is shown to anyone else
//
// and a report can be dismissed, which hides nothing. The person isn't told,
// by any of them: every confirm says so.
//
// A target is a report's (utils/moderation.js): { type, did, uri?,
// collection?, handle?, name?, label? }. An action is the backend's
// (backend/api/moderation/review.js#actionOut): { id, action, type, did,
// uri, collection, by, note, reports, at, liftedAt, liftedBy }.

import { personWords, snippet } from './moderation.js'

export const MOD_ACTIONS = ['hide', 'limit', 'stop', 'dismiss']
export const MOD_RECORD_TYPES = ['tracker', 'entry', 'comment', 'challenge']

/** The row on Admin, the page's title, and its address's last part. */
export const MOD_ROW = 'Moderation'

// at://<did>/<collection>/<rkey>: a public record. Nothing in a space is in
// the index, so nothing in a space can be hidden there.
const RECORD_URI = /^at:\/\/(did:[a-z]+:[a-zA-Z0-9._:%-]+)\/([a-zA-Z][a-zA-Z0-9-]*(?:\.[a-zA-Z][a-zA-Z0-9-]*)+)\/([A-Za-z0-9._:~-]{1,512})$/

/** `{ did, collection, rkey }` of a public record's address, else null. */
export function recordOf(uri) {
  const m = typeof uri === 'string' ? RECORD_URI.exec(uri) : null
  return m ? { did: m[1], collection: m[2], rkey: m[3] } : null
}

// The index holds this app's own records and no other app's, so only those
// can be hidden in it. A report may be about another app's record: feedback
// (D-61) is userinput.app's, and the feedback board has a Hide of its own.
// A literal, as the lexicons' namespace is everywhere the app never runs the
// services (check-moderation holds it to TRACKER_COLLECTIONS).
export const INDEXED_PREFIX = 'app.ethogram.'
/** Is this the address of a public record the index holds, under this account? */
const indexedRecordOf = (uri, did) => {
  const rec = recordOf(uri)
  return !!rec && rec.did === did && rec.collection.startsWith(INDEXED_PREFIX)
}

/**
 * May this viewer moderate it? Only a moderator, never their own, an account
 * by its DID, a record by a public address that is its owner's and that the
 * index holds (one of this app's own).
 */
export function canModerateTarget(target, viewerDid, moderator) {
  if (moderator !== true || !viewerDid || !target || typeof target.did !== 'string' || !target.did) return false
  if (target.did === viewerDid) return false
  if (target.type === 'account') return true
  if (!MOD_RECORD_TYPES.includes(target.type)) return false
  return indexedRecordOf(target.uri, target.did)
}

/**
 * Can this be hidden? Only a public record of its owner's that the index
 * holds. A report may be about more (a record in a space, or another app's,
 * as feedback is: the index never holds either): its reports can still be
 * dismissed, and its account acted on.
 */
export function canHide(subject) {
  return !!subject && MOD_RECORD_TYPES.includes(subject.type) && !!subject.did && indexedRecordOf(subject.uri, subject.did)
}

// Feedback's two records (constants/feedback.js#USERINPUT, which needs the
// build's env to import; check-moderation holds these to it).
const FEEDBACK_NOUNS = Object.freeze({ 'app.userinput.discussion': 'Feedback', 'app.userinput.reply': 'Feedback reply' })

/**
 * A report's subject on the feedback board, else null: `{ did, rkey, reply }`.
 * A reply doesn't say which feedback it is under, so only a piece of feedback
 * can be opened by its own address.
 */
export function feedbackSubject(subject) {
  const rec = subject?.type === 'account' ? null : recordOf(subject?.uri)
  if (!rec || !FEEDBACK_NOUNS[rec.collection]) return null
  return { did: rec.did, rkey: rec.rkey, reply: rec.collection !== 'app.userinput.discussion' }
}

/** Under a feedback report's choices: why there is no Hide among them. */
export const FEEDBACK_ELSEWHERE = 'To hide it, use the feedback board’s own Hide.'

/** Whose a key is: an account's DID itself, or the account a public record's address is under. */
export const probeOwner = (key) => (String(key).startsWith('did:') ? String(key) : String(key).slice('at://'.length).split('/')[0])

/**
 * What a page may ask the index about, before it shows something it read
 * from someone's own host (hooks/useModerated.js): `{ keys, held }`.
 *
 * `keys` are the account's DID and the public records' addresses, each once.
 * Never the viewer's own account nor a record of theirs (the person isn't
 * told), and never a record in a space (the index doesn't hold one).
 *
 * The index knows an account by its DID and a record by at://<did>/…, so a
 * handle, or an address under one, can't be asked: its answer would always
 * be "not hidden". `held` says one was given, and the page waits for the
 * handle to resolve instead of asking (`keys` is then empty).
 */
export function probeKeys({ viewerDid = null, did = null, uris = [] } = {}) {
  if (did && viewerDid && did === viewerDid) return { keys: [], held: false }
  const given = [did, ...(uris || [])].filter((k) => typeof k === 'string' && k && !k.startsWith('at:space/'))
  if (given.some((k) => !(k.startsWith('did:') || k.startsWith('at://did:')))) return { keys: [], held: true }
  return { keys: [...new Set(given.filter((k) => !viewerDid || probeOwner(k) !== viewerDid))], held: false }
}

/** What the backend is sent: `{ type: 'account', did }` or `{ type, did, uri }`. */
export function moderationSubject(target) {
  if (!target?.did) return null
  if (target.type === 'account' || !target.uri) return { type: 'account', did: target.did }
  return { type: target.type, did: target.did, uri: target.uri }
}

/** What stands, to look up: `{ hidden: Map(uri → action), accounts: Map(did → action) }`. */
export function standingIndex(standing = []) {
  const hidden = new Map()
  const accounts = new Map()
  for (const a of standing || []) {
    if (!a || a.liftedAt) continue
    if (a.action === 'hide' && a.uri) hidden.set(a.uri, a)
    else if ((a.action === 'limit' || a.action === 'stop') && a.did) accounts.set(a.did, a)
  }
  return { hidden, accounts }
}
export const EMPTY_STANDING = Object.freeze(standingIndex([]))

/** `{ hidden, level }`: the standing hide on a record, the standing limit or stop on its account. */
export function targetState(index, target) {
  const at = index || EMPTY_STANDING
  return {
    hidden: (target?.uri && at.hidden.get(target.uri)) || null,
    level: (target?.did && at.accounts.get(target.did)) || null,
  }
}

export const MOD_WORDS = Object.freeze({
  hide: 'Hide for everyone',
  show: 'Show again',
  limit: 'Keep off feeds',
  unlimit: 'Put back in feeds',
  stop: 'Stop showing this account',
  unstop: 'Show this account again',
  dismiss: 'Dismiss',
  open: 'Open',
})

/**
 * A menu's moderator items, as data. Each is `{ key, label }` with either
 * `action` (and `confirm` when a sheet asks first) or `lift`, the id of the
 * standing action it undoes.
 *
 * A record's menu hides it, or shows it again (`label`, the record in words,
 * where a menu holds several: "Hide Run 8.4 km for everyone"), and (with
 * `account`, while the account has no standing level) offers to keep its
 * owner off feeds, named. An account's menu has the two levels: what stands
 * is undone, and a limit can still be raised to a stop; `named` says whose,
 * for a menu that isn't on their own page ("Keep Mira off feeds").
 */
export function moderatorChoices(target, index = EMPTY_STANDING, { account = true, named = false, label = '' } = {}) {
  const { hidden, level } = targetState(index, target)
  const who = personWords(target)
  if (target?.type !== 'account') {
    const out = [
      hidden
        ? { key: 'show', label: label ? `Show ${label} again` : MOD_WORDS.show, lift: hidden.id }
        : { key: 'hide', label: label ? `Hide ${label} for everyone` : MOD_WORDS.hide, action: 'hide' },
    ]
    if (account && !level) out.push({ key: 'limit', label: `Keep ${who} off feeds`, action: 'limit', confirm: true })
    return out
  }
  const words = named
    ? { limit: `Keep ${who} off feeds`, unlimit: `Put ${who} back in feeds`, stop: `Stop showing ${who}`, unstop: `Show ${who} again` }
    : MOD_WORDS
  if (level?.action === 'stop') return [{ key: 'unstop', label: words.unstop, lift: level.id }]
  const stop = { key: 'stop', label: words.stop, action: 'stop', confirm: true }
  if (level?.action === 'limit') return [{ key: 'unlimit', label: words.unlimit, lift: level.id }, stop]
  return [{ key: 'limit', label: words.limit, action: 'limit', confirm: true }, stop]
}

/**
 * The sheet that asks before an account is limited or stopped: what it does,
 * what it leaves, and that they aren't told.
 */
export function confirmWords(action, person) {
  const who = personWords(person)
  if (action === 'stop') {
    return {
      title: `Stop showing ${who}?`,
      description: 'Nothing of theirs is shown to anyone else here, and their pages say they aren’t available. They can still use the app. They aren’t told.',
      confirm: 'Stop showing',
    }
  }
  return {
    title: `Keep ${who} off feeds?`,
    description: 'Their check-ins, trackers and challenges leave All, Following, Discover, Starting soon and the leaderboard. Their profile and links to it still open. They aren’t told.',
    confirm: MOD_WORDS.limit,
  }
}

/** The toast after a choice went through, by its `key`. */
export function doneWords(key, person) {
  const who = personWords(person)
  return (
    {
      hide: 'Hidden for everyone.',
      show: 'Showing again.',
      limit: `${who === 'this account' ? 'This account' : who} is kept off feeds.`,
      unlimit: `${who === 'this account' ? 'This account' : who} is back in feeds.`,
      stop: `${who === 'this account' ? 'This account' : who} is no longer shown.`,
      unstop: `${who === 'this account' ? 'This account' : who} is shown again.`,
      dismiss: 'Dismissed.',
    }[key] || 'Done.'
  )
}

/**
 * The toast when the server says it had been done already (another moderator,
 * another tab). This press did nothing, so there is nothing of it to undo:
 * the toast carries no Undo. A limit asked for where a stop stands says the
 * stop, which is what stands (sql/038 never lowers one).
 */
export function alreadyWords(key, action, person) {
  if (key === 'limit' && action?.action === 'stop') {
    const who = personWords(person)
    return `${who === 'this account' ? 'This account' : who} is already not shown to anyone.`
  }
  return doneWords(key, person)
}

/** The key that undoes a key, for a toast's Undo. */
export const UNDO_OF = Object.freeze({ hide: 'show', limit: 'unlimit', stop: 'unstop', dismiss: 'reopen' })

/** What a moderator sees where something stands: on a page, on a row. */
export function standingWords(action) {
  return { hide: 'Hidden for everyone', limit: 'Kept off feeds', stop: 'Not shown to anyone' }[action?.action || action] || ''
}

/** Why it didn't go through: `err.code` and `err.status` from the service. */
export function moderationFailure(err, { online = true } = {}) {
  if (!online) return 'You’re offline. Try again when you’re back online.'
  if (err?.code === 'not_configured') return 'Moderation isn’t set up on this server yet.'
  if (err?.code === 'protected') return 'A moderator can’t be moderated here.'
  if (err?.code === 'not_indexed') return 'That can’t be hidden here: it isn’t one of this app’s records.'
  if (err?.code === 'not_moderator' || err?.status === 403) return 'This account isn’t a moderator.'
  if (err?.status === 401) return 'Sign in again to do that.'
  if (err?.code === 'not_found') return 'That was already undone.'
  return 'That didn’t go through. Try again.'
}

/**
 * A list of check-ins as the index answers it from its next read: without
 * what a moderator's own actions took down. So a hide leaves the list as it
 * is done, and its Undo puts it back, with no read in between. `feed` is
 * All or Following, which an account kept off feeds leaves too; a profile's
 * own tab keeps it. The viewer's own are never left out (theirs come from
 * their own store, and nobody is shown what stands against them).
 */
export function itemsShown(items, index, { feed = true, viewerDid = null } = {}) {
  if (!index || (!index.hidden.size && !index.accounts.size)) return items
  const out = (items || []).filter((it) => {
    if (viewerDid && it.actorDid === viewerDid) return true
    if (index.hidden.has(it.uri) || index.hidden.has(it.trackerUri)) return false
    const level = index.accounts.get(it.actorDid)?.action
    return !(level === 'stop' || (feed && level === 'limit'))
  })
  return out.length === (items || []).length ? items : out
}

/** The same for a list of trackers (`{ uri, did }`): Discover (`feed`), a profile's tiles. */
export function trackersShown(rows, index, { feed = true } = {}) {
  if (!index || (!index.hidden.size && !index.accounts.size)) return rows
  const out = (rows || []).filter((row) => {
    if (index.hidden.has(row.uri)) return false
    const level = index.accounts.get(row.did)?.action
    return !(level === 'stop' || (feed && level === 'limit'))
  })
  return out.length === (rows || []).length ? rows : out
}

/* ── The Moderation page ─────────────────────────────────────────────────── */

export const MOD_VIEWS = Object.freeze([
  { value: 'reports', label: 'Reports' },
  { value: 'hidden', label: 'Hidden' },
  { value: 'log', label: 'Log' },
])

// Kept in step with services/reportService.js#REPORT_REASONS (check-moderation).
export const REASON_WORDS = Object.freeze({
  spam: 'Spam',
  harassment: 'Harassment',
  inappropriate: 'Inappropriate',
  misleading: 'Misleading',
  other: 'Something else',
})
const reasonWord = (reason) => REASON_WORDS[reason] || 'Something else'

const NOUN = { entry: 'Check-in', comment: 'Reply', tracker: 'Tracker', challenge: 'Challenge' }
const nounOf = (type) => NOUN[type] || 'Record'
/** A subject's noun: what kind of record it is here, or "Feedback" for the feedback board's, by its address's own collection (a report's is its sender's word). */
const subjectNoun = (subject) => FEEDBACK_NOUNS[recordOf(subject.uri)?.collection] || nounOf(subject.type)

export const reportsCount = (n) => `${n} ${n === 1 ? 'report' : 'reports'}`

/** A row's value: how many reports wait, from the moderators' state (state/moderationStore.js); '' until they are read. */
export const reportsWord = (state) => (state?.loadedAt ? (state.reports.length ? reportsCount(state.reports.length) : 'No reports') : '')

/**
 * Open reports grouped by what they are about, the newest group first: a
 * record by its address, an account by its DID. Each group is
 * `{ key, subject, count, reasons: [{ reason, count }], reports, latest }`,
 * its reports newest first, its reasons the most given first.
 */
export function reportGroups(reports = []) {
  const groups = new Map()
  for (const r of reports || []) {
    if (!r) continue
    const did = r.did || recordOf(r.uri)?.did || null
    if (!did) continue
    const record = !!r.uri && r.type !== 'account'
    const key = record ? r.uri : `account:${did}`
    let g = groups.get(key)
    if (!g) {
      g = { key, subject: record ? { type: r.type, did, uri: r.uri, collection: r.collection || recordOf(r.uri)?.collection || null } : { type: 'account', did }, reports: [], latest: '' }
      groups.set(key, g)
    }
    g.reports.push(r)
    if (String(r.at || '') > g.latest) g.latest = String(r.at || '')
  }
  const out = [...groups.values()].map((g) => {
    const counts = new Map()
    for (const r of g.reports) counts.set(r.reason, (counts.get(r.reason) || 0) + 1)
    const reasons = [...counts].map(([reason, count]) => ({ reason, count })).sort((a, b) => b.count - a.count || reasonWord(a.reason).localeCompare(reasonWord(b.reason)))
    const list = [...g.reports].sort((a, b) => String(b.at || '').localeCompare(String(a.at || '')))
    return { ...g, reports: list, count: list.length, reasons }
  })
  return out.sort((a, b) => b.latest.localeCompare(a.latest) || a.key.localeCompare(b.key))
}

/** "Spam, Harassment": a group's reasons, each once. */
export const reasonsLine = (group) => (group?.reasons || []).map((r) => reasonWord(r.reason)).join(', ')

/**
 * What a row is about, in words: "Ben Okafor" for an account, else
 * "Check-in by Ben Okafor", "Reply by …", "Tracker by …", "Challenge by …",
 * and "Feedback by …" or "Feedback reply by …" for the feedback board's.
 */
export function subjectTitle(subject, person) {
  const who = personWords(person)
  if (!subject || subject.type === 'account' || !subject.uri) return who === 'this account' ? 'An account' : who
  return `${subjectNoun(subject)} by ${who}`
}

/** A line of the record itself, from the queue's excerpt: "Run: Deal", "Run", "well run". */
export function excerptLine(excerpt, max = 120) {
  if (!excerpt) return ''
  const title = String(excerpt.title || '').trim()
  const text = String(excerpt.text || '').trim()
  return snippet(title && text ? `${title}: ${text}` : title || text, max)
}

/** A report group's row: `{ title, subtitle, value }`. */
export function groupRow(group, { person, excerpt } = {}) {
  const line = excerptLine(excerpt)
  const reasons = reasonsLine(group)
  return {
    title: subjectTitle(group.subject, person),
    subtitle: [line, reasons].filter(Boolean).join(' · '),
    value: reportsCount(group.count),
  }
}

/** One report inside a group's sheet: `{ title, subtitle }`: its reason and who sent it, then their note. */
export function reportLine(report, reporter, day = '') {
  const who = personWords(reporter)
  return {
    title: [reasonWord(report.reason), day].filter(Boolean).join(' · '),
    subtitle: [`From ${who === 'this account' ? 'an account' : who}`, String(report.details || '').trim()].filter(Boolean).join(': '),
  }
}

/** What stands, as the Hidden view's two lists: accounts, then records, each newest first. */
export function standingLists(standing = []) {
  const live = (standing || []).filter((a) => a && !a.liftedAt)
  const newest = (a, b) => String(b.at || '').localeCompare(String(a.at || ''))
  return {
    accounts: live.filter((a) => a.action === 'limit' || a.action === 'stop').sort(newest),
    records: live.filter((a) => a.action === 'hide').sort(newest),
  }
}

/** The button that undoes a standing action, in the Hidden view. */
export const liftWords = (action) => ({ hide: MOD_WORDS.show, limit: 'Put back', stop: MOD_WORDS.show })[action?.action] || MOD_WORDS.show

const DID_WORDS = { hide: 'Hidden', limit: 'Kept off feeds', stop: 'Stopped showing', dismiss: 'Dismissed' }

/**
 * The log's row for one action: `{ title, subtitle }`. "Hidden: check-in by
 * Ben", "Kept off feeds: Ben", "Dismissed: 2 reports about Ben"; then who did
 * it and when, what it answered, and that it was undone.
 */
export function logRow(action, { person, by, day = '', liftedDay = '' } = {}) {
  const subject = subjectTitle({ type: action.type, uri: action.uri }, person)
  const lower = action.uri ? subject.charAt(0).toLowerCase() + subject.slice(1) : subject
  const answered = Object.values(action.reports || {}).reduce((n, c) => n + (Number(c) || 0), 0)
  const title = action.action === 'dismiss' ? `Dismissed: ${reportsCount(answered)} about ${lower}` : `${DID_WORDS[action.action] || 'Changed'}: ${lower}`
  const whoDid = by ? personWords(by) : ''
  const parts = [whoDid && whoDid !== 'this account' ? `By ${whoDid}` : '', day]
  if (action.action !== 'dismiss' && answered) parts.push(reportsCount(answered))
  if (action.liftedAt) parts.push(liftedDay ? `undone ${liftedDay}` : 'undone')
  const note = String(action.note || '').trim()
  return { title, subtitle: [parts.filter(Boolean).join(' · '), note].filter(Boolean).join(': ') }
}

/** The page's empty states, by view. */
export const MOD_EMPTY = Object.freeze({
  reports: { title: 'No open reports', line: 'A report shows here when someone sends one.' },
  hidden: { title: 'Nothing is hidden', line: 'What you hide, and accounts you keep off feeds, are listed here to undo.' },
  log: { title: 'Nothing yet', line: 'Every moderator’s actions are listed here.' },
})

/** The one line under the page's title: who sees it, and that nobody is told. */
export const MOD_NOTE = 'Only moderators see this page. Nobody is told they were reported, hidden or kept off feeds.'
