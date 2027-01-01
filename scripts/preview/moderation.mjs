// The fakes for moderators' controls (D-65, sql/038, docs/MODERATION.md §4):
// what the backend's /moderation/review and the index's read rules would do,
// over the social fixture.
//
//   --moderator             Alex is a moderator: /oauth/session says so, the
//                           menus gain the moderator's items, and
//                           /settings/moderation has a queue (a few reports
//                           about the named people's things)
//   --moderated <marks>     what a moderator did before the page opened, a
//                           comma list, each naming its subject with the
//                           harness's own shortcuts:
//                             stop:<person>            not shown to anyone
//                             limit:<person>           kept off feeds
//                             hide:detail:<p>/<tracker>  a tracker
//                             hide:activity:<p>[/<t>]    a check-in
//                             hide:challenge:<Name>      a challenge
//
// Both need --social (the index is where it is enforced). Without --moderator
// the account is anyone else: the pages say "isn’t available" and offer
// nothing; /moderation/review answers 403.
//
// One `state` per browser context, so an action taken during a run changes
// what the fake index answers from then on, as production's would:
//
//   const mod = buildModeration(social, { marks, moderator, me, now })
//   mod.review(http, postData)      -> the fake endpoint's answer, { status, body }
//   mod.probe({ p_dids, p_uris })   -> trackerapp_moderated's answer
//   mod.lists()                     -> { stopped, limited, hidden } as Sets
//
// The rules are the SQL's, a copy: sql/038's trackerapp_moderate and
// trackerapp_moderation_lift (what an action replaces, which reports it
// closes, `already`), and section 4's table of which column of which table a
// stopped account or a hidden record reaches (MODERATED_COLUMNS, which the
// fake index applies and scripts/check-moderation.mjs holds to the SQL).

import { NS, TRACKER_COLLECTIONS as C } from '../../src/services/trackerService.js'
import { findPerson, socialPath } from './socialFixture.mjs'

/**
 * sql/038 §4: table -> the columns an account and a record are matched in. A
 * row isn't served when one of its `accounts` is stopped, when one of its
 * `records` is hidden, or when one of its `records` other than its own `uri`
 * is a record OF a stopped account (a reply under their check-in, a place in
 * their challenge).
 */
export const MODERATED_COLUMNS = {
  trackerapp_tracker_records: { accounts: ['did'], records: ['uri'] },
  trackerapp_entry_records: { accounts: ['did'], records: ['uri', 'tracker_uri'] },
  trackerapp_challenge_records: { accounts: ['did'], records: ['uri'] },
  trackerapp_challenge_participant_records: { accounts: ['did'], records: ['challenge_uri', 'tracker_uri'] },
  trackerapp_folder_records: { accounts: ['did'], records: [] },
  trackerapp_comment_records: { accounts: ['did'], records: ['uri', 'subject'] },
  trackerapp_like_records: { accounts: ['did'], records: ['subject'] },
  trackerapp_follow_records: { accounts: ['did', 'subject_did'], records: [] },
  trackerapp_bsky_follow_records: { accounts: ['did', 'subject_did'], records: [] },
  trackerapp_block_records: { accounts: ['did'], records: [] },
  trackerapp_bsky_block_records: { accounts: ['did'], records: [] },
  trackerapp_graph_settings: { accounts: ['did'], records: [] },
  trackerapp_referral_records: { accounts: ['did', 'referrer_did'], records: [] },
  trackerapp_progress_records: { accounts: ['did'], records: [] },
  trackerapp_group_declarations: { accounts: ['did'], records: [] },
  trackerapp_notifications: { accounts: ['actor_did'], records: ['subject_uri', 'reason_uri'] },
}

/** sql/038 §5: what the app's key may no longer read by name once the file is in. */
export const MODERATED_CLOSED = ['trackerapp_challenge_leaderboard']

/** Which table each view reads through (so the rules above reach it), and what it adds. */
export const MODERATED_VIEWS = {
  // The feeds: also less the accounts kept off them.
  trackerapp_feed_entries: { of: 'trackerapp_entry_records', limited: 'did' },
  trackerapp_profile_entries: { of: 'trackerapp_entry_records' },
  trackerapp_tracker_discovery: { of: 'trackerapp_tracker_records', limited: 'did' },
  trackerapp_profile_trackers: { of: 'trackerapp_tracker_records' },
  trackerapp_challenge_discovery: { of: 'trackerapp_challenge_records', limited: 'did' },
  trackerapp_xp_leaderboard: { limited: 'did' },
  // A materialized view no read rule reaches: filtered by the view itself,
  // which also leaves out a stopped account's challenge (`owners`) and the
  // place of anyone counting it with a hidden tracker (`counted`).
  trackerapp_challenge_standings: { stopped: 'participant_did', hidden: 'challenge_uri', owners: 'challenge_uri', counted: true },
  // Read through the referral table's rule (security_invoker).
  trackerapp_referrals: { stopped: 'did' },
  // Worked out from tables a caller reads through their rules.
  trackerapp_levels: { stopped: 'did' },
  trackerapp_follow_edges: { stopped: ['did', 'subject_did'] },
}

const ACTIONS = ['hide', 'limit', 'stop']
const PUBLIC_URI = /^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/

/** `--moderated`'s value as [{ action, head, arg }], or a thrown reason. */
export function parseMarks(value) {
  const out = []
  for (const part of String(value || '').split(',').map((s) => s.trim()).filter(Boolean)) {
    const [action, ...rest] = part.split(':')
    if (!ACTIONS.includes(action) || !rest.length) throw new Error(`--moderated: "${part}" isn't stop:<person>, limit:<person> or hide:<shortcut> (hide:detail:Mira/Run, hide:activity:Mira, hide:challenge:<Name>)`)
    if (action === 'hide') {
      if (rest.length < 2) throw new Error(`--moderated: "${part}" needs what to hide, as hide:detail:Mira/Run, hide:activity:Mira or hide:challenge:<Name>`)
      out.push({ action, head: rest[0], arg: rest.slice(1).join(':') })
    } else out.push({ action, head: 'person', arg: rest.join(':') })
  }
  return out
}

// A shortcut's address as the record it names.
function recordAt(path) {
  const activity = /^\/activity\/([^/]+)\/([^/]+)$/.exec(path)
  if (activity) return { type: 'entry', did: activity[1], uri: `at://${activity[1]}/${C.entry}/${activity[2]}`, collection: C.entry }
  const challenge = /^\/challenge\/([^/]+)\/([^/]+)$/.exec(path)
  if (challenge) return { type: 'challenge', did: challenge[1], uri: `at://${challenge[1]}/${C.challenge}/${challenge[2]}`, collection: C.challenge }
  const record = /^\/profile\/([^/]+)\/([^/]+)\/([^/]+)$/.exec(path)
  if (record) {
    const type = record[2] === C.entry ? 'entry' : record[2] === C.challenge ? 'challenge' : 'tracker'
    return { type, did: record[1], uri: `at://${record[1]}/${record[2]}/${record[3]}`, collection: record[2] }
  }
  return null
}

/** A mark's subject, `{ type, did, uri, collection }`, over the social fixture. */
export function markSubject(mark, social) {
  if (mark.action !== 'hide') {
    const p = findPerson(social.directory, mark.arg)
    if (!p) throw new Error(`--moderated: nobody named "${mark.arg}"`)
    return { type: 'account', did: p.did, uri: null, collection: null }
  }
  const path = socialPath(mark.head, mark.arg, social)
  const subject = path && recordAt(path)
  if (!subject) throw new Error(`--moderated: "${mark.head}:${mark.arg}" names no record (hide:detail:Mira/Run, hide:activity:Mira, hide:challenge:<Name>)`)
  return subject
}

const iso = (now, minutesAgo) => new Date(new Date(now).getTime() - minutesAgo * 60000).toISOString()

/**
 * The reports waiting when a moderator opens the page: two people reporting
 * one check-in of Mira's, a reply, a challenge, and an account. Made only of
 * records the fixture holds, so each opens. With the feedback board's fakes
 * (`--feedback`), one more about a piece of feedback there: another app's
 * record, which the index can't hide.
 */
function sampleReports(social, now, feedback = null) {
  const who = (label) => findPerson(social.directory, label)
  const out = []
  let id = 40
  const add = (subject, reporter, reason, details, minutesAgo) => {
    if (!subject || !reporter) return
    out.push({ id: ++id, status: 'open', action_id: null, subject_type: subject.type, subject_did: subject.did, subject_uri: subject.uri, subject_collection: subject.collection, reason, details: details || null, reporter_did: reporter.did, reporter_handle: reporter.handle, created_at: iso(now, minutesAgo) })
  }
  const attempt = (head, arg) => {
    try {
      const path = socialPath(head, arg, social)
      return path ? recordAt(path) : null
    } catch {
      return null
    }
  }
  const entry = attempt('activity', 'Tomas')
  add(entry, who('Ana'), 'spam', 'The same link in every check-in this week.', 18)
  add(entry, who('Priya'), 'spam', null, 52)
  // A reply someone left, if the fixture's index holds one.
  const reply = (social.repos && Object.entries(social.repos).flatMap(([did, repo]) => (repo[C.comment] || []).map((c) => ({ did, c }))).find(({ did, c }) => c.value?.subjectCollection === C.entry && did !== social.did)) || null
  // Reported by someone who isn't its author.
  const other = (did) => ['Jonas', 'Mira', 'Ana'].map(who).find((p) => p && p.did !== did)
  if (reply) add({ type: 'comment', did: reply.did, uri: reply.c.uri, collection: C.comment }, other(reply.did), 'harassment', 'Keeps replying like this after I asked them to stop.', 190)
  const ben = who('Ben')
  if (ben) add({ type: 'account', did: ben.did, uri: null, collection: null }, who('Sam'), 'misleading', 'Says he is a coach I know. He is not.', 60 * 26)
  const sold = feedback?.items?.spam
  if (sold) add({ type: 'comment', did: sold.did, uri: sold.uri, collection: sold.uri.split('/')[3] }, who('Mira'), 'spam', 'Selling followers on the feedback board.', 35)
  return out
}

/**
 * The fake's state and its three faces (the endpoint, the probe, the lists).
 * `me` is the viewer: `{ did, handle }`.
 */
export function buildModeration(social, { marks = [], moderator = false, me, now = new Date(), feedback = null } = {}) {
  const state = { nextId: 1, actions: [], reports: moderator ? sampleReports(social, now, feedback) : [] }

  // sql/038's trackerapp_moderate, a row as the table holds it.
  function moderate({ actor, action, type, did, uri, collection, note }, at = new Date().toISOString()) {
    const account = action === 'limit' || action === 'stop' || !uri
    const recordUri = action === 'limit' || action === 'stop' ? null : uri
    const standing = (a) => a.lifted_at == null
    if (action === 'hide') {
      const was = state.actions.find((a) => a.action === 'hide' && standing(a) && a.subject_uri === recordUri)
      if (was) return { ...was, already: true }
    } else if (action === 'limit' || action === 'stop') {
      // The same level again, or a limit asked for where a stop stands: a limit never lowers a stop.
      const was = state.actions.find((a) => (a.action === action || a.action === 'stop') && standing(a) && a.subject_did === did)
      if (was) return { ...was, already: true }
      for (const a of state.actions) {
        if ((a.action === 'limit' || a.action === 'stop') && standing(a) && a.subject_did === did) Object.assign(a, { lifted_at: at, lifted_by: actor })
      }
    }
    const row = { id: state.nextId++, action, subject_type: account ? 'account' : type, subject_did: did, subject_uri: recordUri, subject_collection: account ? null : collection, actor_did: actor, note: note || null, reports: {}, created_at: at, lifted_at: null, lifted_by: null }
    state.actions.push(row)
    for (const r of state.reports) {
      if (r.status !== 'open') continue
      const hit = action === 'stop' ? r.subject_did === did : account ? r.subject_type === 'account' && r.subject_did === did : r.subject_uri === recordUri
      if (!hit) continue
      r.status = action === 'dismiss' ? 'dismissed' : 'resolved'
      r.action_id = row.id
      row.reports[r.reason] = (row.reports[r.reason] || 0) + 1
    }
    return row
  }

  // sql/038's trackerapp_moderation_lift.
  function lift({ actor, id, reopen }, at = new Date().toISOString()) {
    const row = state.actions.find((a) => a.id === id)
    if (!row) return null
    if (row.lifted_at != null) return { ...row, already: true }
    Object.assign(row, { lifted_at: at, lifted_by: actor })
    if (reopen) {
      for (const r of state.reports) if (r.action_id === id && (r.status === 'resolved' || r.status === 'dismissed')) Object.assign(r, { status: 'open', action_id: null })
    }
    return row
  }

  // What stood before the page opened: another moderator's, a while ago.
  const earlier = { did: 'did:plc:previewmoderator000000000', handle: 'moderator.ethogram.app' }
  marks.forEach((mark, i) => {
    const s = markSubject(mark, social)
    moderate({ actor: earlier.did, action: mark.action, ...s, note: null }, iso(now, 60 * 24 * (marks.length - i)))
  })

  // A hidden tracker's check-ins are hidden with it (sql/038's moderation_hidden()).
  const entriesUnder = (uri) => {
    const m = PUBLIC_URI.exec(uri || '')
    return m ? (social.repos?.[m[1]]?.[C.entry] || []).filter((e) => e.value?.tracker === uri).map((e) => e.uri) : []
  }
  const lists = () => {
    const live = state.actions.filter((a) => a.lifted_at == null)
    const hides = live.filter((a) => a.action === 'hide' && a.subject_uri).map((a) => a.subject_uri)
    return {
      stopped: new Set(live.filter((a) => a.action === 'stop').map((a) => a.subject_did)),
      limited: new Set(live.filter((a) => a.action === 'stop' || a.action === 'limit').map((a) => a.subject_did)),
      hidden: new Set([...hides, ...hides.flatMap(entriesUnder)]),
    }
  }

  // trackerapp_moderated: only what was asked about, never "limit".
  function probe(args) {
    const { stopped, hidden } = lists()
    const asked = (v) => (Array.isArray(v) ? v : typeof v === 'string' ? v.replace(/^\{|\}$/g, '').split(',').map((x) => x.replace(/^"|"$/g, '')) : []).filter(Boolean).slice(0, 200)
    return { dids: [...new Set(asked(args?.p_dids).filter((d) => stopped.has(d)))], uris: [...new Set(asked(args?.p_uris).filter((u) => hidden.has(u)))] }
  }

  const actionOut = (row) => ({ id: row.id, action: row.action, type: row.subject_type, did: row.subject_did, uri: row.subject_uri || null, collection: row.subject_collection || null, by: row.actor_did, note: row.note || null, reports: row.reports || {}, at: row.created_at, liftedAt: row.lifted_at || null, liftedBy: row.lifted_by || null })
  const reportOut = (row) => ({ id: row.id, type: row.subject_type, did: row.subject_did || null, uri: row.subject_uri || null, collection: row.subject_collection || null, reason: row.reason, details: row.details || null, reporter: row.reporter_did, reporterHandle: row.reporter_handle || null, at: row.created_at })

  // A line of each record the queue names, as the server reads them from the
  // index with its own key (hidden ones too).
  function excerpts(subjects) {
    const out = {}
    const find = (uri) => {
      const m = PUBLIC_URI.exec(uri || '')
      return m ? (social.repos?.[m[1]]?.[m[2]] || []).find((r) => r.uri === uri) || null : null
    }
    const handleOf = (did) => social.directory.get(did)?.handle || null
    for (const s of subjects) {
      if (!s.uri || out[s.uri]) continue
      const rec = find(s.uri)
      if (!rec) continue
      const v = rec.value || {}
      if (s.type === 'entry') out[s.uri] = { title: find(v.tracker)?.value?.name || '', text: [v.title, v.note].filter(Boolean).join(': '), day: v.date || null, handle: handleOf(s.did) }
      else if (s.type === 'tracker') out[s.uri] = { title: v.name || '', text: v.description || '', day: null, handle: handleOf(s.did) }
      else if (s.type === 'comment') out[s.uri] = { title: '', text: v.text || '', day: null, handle: handleOf(s.did) }
      else if (s.type === 'challenge') out[s.uri] = { title: v.name || '', text: '', day: null, handle: handleOf(s.did) }
    }
    return out
  }

  /** backend/api/moderation/review.js, answered over the state. */
  function review(http, postData) {
    if (!moderator) return { status: 403, body: { success: false, code: 'not_moderator', error: 'Not a moderator' } }
    if (http === 'GET') {
      const newest = (a, b) => (a.created_at < b.created_at ? 1 : -1)
      const reports = state.reports.filter((r) => r.status === 'open').sort(newest).map(reportOut)
      const standing = state.actions.filter((a) => a.lifted_at == null && ACTIONS.includes(a.action)).sort(newest).map(actionOut)
      const log = [...state.actions].sort(newest).slice(0, 100).map(actionOut)
      return { status: 200, body: { success: true, reports, standing, log, excerpts: excerpts([...reports, ...standing]) } }
    }
    let b = {}
    try {
      b = JSON.parse(postData || '{}')
    } catch {}
    if (b.action === 'lift') {
      const row = lift({ actor: me.did, id: Number(b.id), reopen: b.reopen === true })
      if (!row) return { status: 404, body: { success: false, code: 'not_found', error: 'No such action' } }
      return { status: 200, body: { success: true, already: row.already === true, action: actionOut(row) } }
    }
    const subject = b.subject || {}
    if (![...ACTIONS, 'dismiss'].includes(b.action) || typeof subject.did !== 'string') return { status: 400, body: { success: false, code: 'invalid', error: 'Unknown action' } }
    if (subject.did === me.did) return { status: 400, body: { success: false, code: 'protected', error: 'A moderator can’t be moderated here' } }
    const m = PUBLIC_URI.exec(subject.uri || '')
    // Only one of this app's own records is in the index (review.js#validateAct).
    if (b.action === 'hide' && m && !m[2].startsWith(`${NS}.`)) return { status: 400, body: { success: false, code: 'not_indexed', error: 'Only one of this app’s records can be hidden here' } }
    const row = moderate({ actor: me.did, action: b.action, type: subject.type, did: subject.did, uri: m ? subject.uri : null, collection: m ? m[2] : null, note: typeof b.note === 'string' ? b.note.trim() || null : null })
    return { status: 200, body: { success: true, already: row.already === true, action: actionOut(row) } }
  }

  return { state, moderator, review, probe, lists, moderate, lift }
}

/**
 * The index's rows as a caller with the public key reads them (sql/038 §4
 * and §5): `name` a table or a view, `rows` what it would answer with no
 * moderation at all. `participants` are the participant table's rows, which
 * the board's view looks a place's tracker up in.
 */
export function moderatedRows(name, rows, lists, { participants = [] } = {}) {
  if (!lists || !rows?.length) return rows
  const { stopped, limited, hidden } = lists
  if (!stopped.size && !limited.size && !hidden.size) return rows
  const view = MODERATED_VIEWS[name]
  const table = MODERATED_COLUMNS[view?.of || name]
  const cols = (v) => (Array.isArray(v) ? v : v ? [v] : [])
  const inAny = (row, columns, set) => columns.some((c) => row[c] != null && set.has(row[c]))
  // split_part(col, '/', 3): whose record an address names.
  const ownerOf = (uri) => String(uri).split('/')[2] || ''
  const ownerIn = (row, columns, set) => columns.some((c) => row[c] != null && set.has(ownerOf(row[c])))
  const counting = view?.counted ? new Set(participants.filter((p) => p.tracker_uri != null && hidden.has(p.tracker_uri)).map((p) => `${p.challenge_uri} ${p.did}`)) : null
  return rows.filter((row) => {
    if (table) {
      if (inAny(row, table.accounts, stopped) || inAny(row, table.records, hidden)) return false
      if (ownerIn(row, table.records.filter((c) => c !== 'uri'), stopped)) return false
    }
    if (view) {
      if (inAny(row, cols(view.stopped), stopped) || inAny(row, cols(view.hidden), hidden) || inAny(row, cols(view.limited), limited)) return false
      if (ownerIn(row, cols(view.owners), stopped)) return false
      if (counting?.has(`${row.challenge_uri} ${row.participant_did}`)) return false
    }
    return true
  })
}
