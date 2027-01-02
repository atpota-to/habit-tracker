// The fake AppView for `shoot.mjs --social`: what Supabase would hold once
// the jetstream consumer had indexed every repo in the social fixture, and a
// small PostgREST that answers the app's client's queries against it.
//
// Indexing uses the consumer's OWN registry and row mapper
// (jetstream-consumer/src/collections.js, mapper.js), so the tables have
// exactly the columns and jsonb the real consumer writes: the base columns
// (did, collection, type, created_at, cid, uri, indexed_at, handle), each
// collection's promoted fields, `record`, and the notifications its notify()
// hooks derive (self-notifications skipped, as index.js does). Only
// `indexed_at` is pinned (the record's own time plus a few seconds, unique
// per row) so a run is deterministic, and someone else's row whose
// `indexed_at` would be after the fixture's `now` isn't indexed yet, so it
// isn't there (Alex's own rows are indexed as the store holds them). The views
// are worked out the way the SQL defines them (sql/014 discovery, sql/033
// the feeds' entries, sql/018 referrals, sql/032 follow and block edges, where an account that counts its
// Bluesky follows and blocks here has them; those people get no follow
// notification for it, which production's trackerapp_settle_graph would write;
// sql/036 challenge leaderboard, a tracker of another dimension left out;
// sql/035 levels);
// the named people's XP is their artboard level (their history
// reaches back further than the fixture), everyone else's is the SQL's sum
// over their indexed rows, Alex's included, which is the parity the app's
// utils/leveling.js keeps. The one exception: `social.levelsExempt` (the like
// --social adds to Alex's repo) is left out of the levels sum, so Alex's
// AppView level stays D16's (socialFixture.mjs says why).
//
// The PostgREST half understands what the app sends (every `.from(…)` under
// src/): select lists (columns, `alias:col`, `col::cast`, json arrows;
// embedded resources answer null), the filters eq neq gt gte lt lte like
// ilike match imatch is in cs cd ov, `not.` on any of them, or=(…) and
// and=(…) trees, order (several keys, nullsfirst/nullslast), limit, offset
// and a Range header, Prefer count=exact (Content-Range total, HEAD for a
// count alone) and the single-object Accept. It is as strict as PostgREST
// about columns: every table's columns are the SQL's (sql/*.sql, CREATE
// TABLE and ADD COLUMN) plus whatever the consumer writes, every view's are
// its SELECT list, and a select, filter or order naming any other column
// answers 400 (42703, "column … does not exist"), as production would. A bad
// pattern or anything else that throws answers 500. Both are always reported
// (`warn`), not only with --verbose. An unknown table or view answers [] and
// an rpc too (logged once with --verbose), but for trackerapp_accounts_here
// (sql/032), which answers from the tables, and trackerapp_challenge_together
// (sql/043), which sums the board. The other way round too: a column
// the consumer writes that no migration adds would fail every upsert of that
// table in production (PGRST204), so it is reported (missingColumns), and
// sql/026_routes.sql's `route` on trackerapp_entry_records (P8.6: a
// workout's PUBLIC route's polyline, promoted from every entry; null for
// every entry without one, a private route never in an entry at all) is
// checked outright: buildAppView refuses to start without it.
//
// `moderation` (shoot.mjs --moderator, --moderated; moderation.mjs) is what
// moderators have done (D-66, sql/038): the rows a stopped account or a
// hidden record reaches are left out of every table and view, an account
// kept off the feeds out of the feeds' views, and rpc trackerapp_moderated
// answers what it is asked about. Without it nothing is taken down, and the
// five views sql/038 adds answer as the ones they stand beside.
//
// `mode` stands in for an AppView that isn't answering well (shoot.mjs
// --appview): 'error' answers every read 500, 'empty' answers [] (count 0)
// as a freshly deployed AppView would; 'quiet' answers as ever but for the
// last five days of whoever the account follows, as if none of them had logged
// a thing (D-65); 'hold' is shoot.mjs's (it never lets the answer go before the
// shot).
//
//   const av = buildAppView(social, { log, warn, mode })
//   av.handle({ method, url, headers, postData }) -> { status, contentType, headers, body }

import { readFileSync, readdirSync } from 'node:fs'
import { MODERATED_CLOSED, moderatedRows } from './moderation.mjs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'

import { COLLECTIONS } from '../../jetstream-consumer/src/collections.js'
import { buildRow } from '../../jetstream-consumer/src/mapper.js'

/** What --appview accepts (shoot.mjs). */
export const APPVIEW_MODES = ['hold', 'error', 'empty', 'quiet']

/** The same-origin path the harness points VITE_SUPABASE_URL at. */
export const APPVIEW_PATH = '/__appview'
/** What the client is made with (any non-empty string works). */
export const APPVIEW_ANON_KEY = 'preview-harness-anon-key'

const BY_NSID = new Map(COLLECTIONS.map((d) => [d.nsid, d]))
/** What sql/039's challenge leaderboard scores a challenge row by, or null for one it can't. */
function boardMeasureOf(c) {
  const g = c.goal || {}
  if (c.substrate === 'project') return 'steps'
  if (!['number', 'time', 'list', 'dataset'].includes(c.substrate)) return null
  if (g.type === 'streak') return c.record?.winBy === 'periods' ? 'periods' : 'run'
  if (c.substrate === 'dataset') return g.type !== 'reach' ? null : g.basis === 'count' ? 'rows' : g.basis === 'field' && g.aggregation === 'sum' ? 'column' : null
  return g.type === 'reach' && g.aggregation === 'mean' && c.substrate === 'number' ? 'average' : 'total'
}
const WON_ON_DAYS = new Set(['run', 'periods'])
/**
 * The longest run of periods that count, or how many do: sql/039's `done`,
 * `met`, `runs` and `streaks`, written out again. `days` are day keys.
 */
function streakScore(measure, goal, days) {
  const every = goal?.cadence?.frequency
  const most = { weekly: 7, monthly: 28, yearly: 365 }[every] || 1
  const times = goal?.cadence?.timesPerPeriod
  const need = typeof times === 'number' ? Math.max(1, Math.min(Math.trunc(times), most)) : 1
  const periodOf = (day) => {
    const [y, m, d] = day.split('-').map(Number)
    const n = Date.UTC(y, m - 1, d) / 864e5
    return every === 'weekly' ? Math.floor((n - 4) / 7) : every === 'monthly' ? y * 12 + m : every === 'yearly' ? y : n
  }
  const held = groupCount([...days], periodOf)
  const met = [...held].filter(([, n]) => n >= need).map(([p]) => p).sort((a, b) => a - b)
  if (measure === 'periods') return met.length
  let best = 0
  let run = 0
  met.forEach((p, i) => {
    run = i && met[i - 1] === p - 1 ? run + 1 : 1
    best = Math.max(best, run)
  })
  return best
}
const NOTIFICATIONS = 'trackerapp_notifications'
const INDEX_LAG_MS = 3000
const MAX_ROWS = 1000 // Supabase's default db-max-rows

// ------------------------------------------------------------------ indexing

/**
 * Index every repo of a social fixture into tables, as the consumer would:
 * `Map<table, row[]>`, notifications included.
 */
export function indexRepos(social) {
  const tables = new Map()
  const rowsOf = (t) => {
    if (!tables.has(t)) tables.set(t, [])
    return tables.get(t)
  }
  const singletons = new Map() // `${table}|${did}` -> index, for conflictKey 'did'
  let seq = 0
  let settingsSeq = 0 // counted apart, so sql/032's table moves no other row's moment
  let notifId = 0
  const nowMs = Date.parse(social.now)
  for (const [did, collections] of Object.entries(social.repos)) {
    const handle = social.directory.get(did)?.handle || social.names?.[did] || 'unknown'
    for (const [nsid, rows] of Object.entries(collections)) {
      const def = BY_NSID.get(nsid)
      if (!def) continue // consumer-ignored (profile, check-ins, boards …)
      for (const r of rows) {
        const rkey = r.uri.split('/').pop()
        const record = r.value
        if (def.filter && !def.filter(record)) continue
        const at = Date.parse(record?.updatedAt || record?.createdAt || social.now)
        const indexed = at + INDEX_LAG_MS + (def.table === 'trackerapp_graph_settings' ? settingsSeq++ : seq++)
        // Someone else's record the consumer hasn't reached by the fixture's
        // moment isn't there yet. Alex's own rows are the base fixture's,
        // which keeps the artboard day whole at any --now; they are indexed
        // as the store holds them, so the AppView's level and the local
        // derivation still agree.
        if (did !== social.did && indexed > nowMs) continue
        const indexedAt = new Date(indexed).toISOString()
        const built = buildRow(def, { did, commit: { rkey, record, cid: r.cid } }, handle)
        built.row.indexed_at = indexedAt
        const list = rowsOf(built.table)
        if (built.conflictKey === 'did') {
          const k = `${built.table}|${did}`
          if (singletons.has(k)) list[singletons.get(k)] = built.row
          else {
            singletons.set(k, list.length)
            list.push(built.row)
          }
        } else list.push(built.row)
        if (def.notify) {
          for (const n of def.notify({ record, did, handle, uri: built.uri })) {
            if (!n || !n.recipient_did || n.recipient_did === did) continue
            rowsOf(NOTIFICATIONS).push({ id: ++notifId, ...n, indexed_at: indexedAt })
          }
        }
      }
    }
  }
  // The consumer's index of the Bluesky lists of those who count them here
  // (graph.js; sql/032).
  for (const s of tables.get('trackerapp_graph_settings') || []) {
    for (const [on, nsid, table] of [
      [s.follows, 'app.bsky.graph.follow', 'trackerapp_bsky_follow_records'],
      [s.blocks, 'app.bsky.graph.block', 'trackerapp_bsky_block_records'],
    ]) {
      if (!on) continue
      for (const r of social.repos[s.did]?.[nsid] || []) {
        const at = new Date(Date.parse(r.value.createdAt) + INDEX_LAG_MS + seq++).toISOString()
        rowsOf(table).push({ uri: r.uri, did: s.did, subject_did: r.value.subject, seen_at: at, indexed_at: at })
      }
    }
  }
  return tables
}

/** trackerapp_accounts_here(p_dids): who is here, or null before the consumer wrote a settings row. */
export function accountsHere(tables, dids) {
  const settings = tables.get('trackerapp_graph_settings') || []
  if (!settings.length) return null
  const here = new Set([...settings, ...(tables.get('trackerapp_tracker_records') || [])].map((r) => r.did))
  return [...new Set((dids || []).slice(0, 1000))].filter((d) => here.has(d)).sort()
}

/** sql/032's trackerapp_follow_edges and trackerapp_block_edges. */
function computeEdges(T, tables) {
  const settings = new Map(T('trackerapp_graph_settings').map((s) => [s.did, s]))
  const pair = (r) => `${r.did} ${r.subject_did}`
  const edge = ({ did, subject_did, indexed_at }) => ({ did, subject_did, indexed_at })
  const both = (native, bsky, counts) => {
    const seen = new Set(native.map(pair))
    const more = bsky.filter((r) => r.did !== r.subject_did && counts(r, settings.get(r.did)) && !seen.has(pair(r)) && seen.add(pair(r)))
    return [...native, ...more].map(edge)
  }
  const blocks = both(T('trackerapp_block_records'), T('trackerapp_bsky_block_records'), (r, s) => s.blocks && !s.unblocked.includes(r.subject_did))
  const blocked = new Set(blocks.map(pair))
  const bsky = T('trackerapp_bsky_follow_records')
  const here = new Set(accountsHere(tables, [...new Set(bsky.map((r) => r.subject_did))]))
  const follows = both(T('trackerapp_follow_records'), bsky, (r, s) => s.follows && !s.unfollowed.includes(r.subject_did) && here.has(r.subject_did))
  return { trackerapp_follow_edges: follows.filter((r) => !blocked.has(pair(r))), trackerapp_block_edges: blocks }
}

// --------------------------------------------------------------------- views

const groupCount = (rows, keyOf) => {
  const m = new Map()
  for (const r of rows) {
    const k = keyOf(r)
    if (k != null) m.set(k, (m.get(k) || 0) + 1)
  }
  return m
}
const dateOnly = (ts) => (ts ? new Date(ts).toISOString().slice(0, 10) : null) // timestamptz::date, UTC session

/** The views the app reads, from the tables (and the named people's XP). */
export function computeViews(tables, social) {
  const T = (name) => tables.get(name) || []
  const trackers = T('trackerapp_tracker_records')
  const entries = T('trackerapp_entry_records')
  const follows = T('trackerapp_follow_records')
  const progress = new Map(T('trackerapp_progress_records').map((r) => [r.did, r]))

  // handles: the referrer's/author's own handle from any table they wrote to
  const handles = new Map()
  for (const r of [...trackers, ...entries, ...follows]) {
    if (!r.handle || r.handle === 'unknown') continue
    if (!handles.has(r.did) || r.handle > handles.get(r.did)) handles.set(r.did, r.handle) // MAX(handle)
  }

  // ---- trackerapp_tracker_discovery (sql/014)
  const saves = groupCount(trackers, (r) => r.source_uri)
  const discovery = trackers
    .filter((t) => t.visibility === 'public' && t.archived_at == null)
    .map((t) => ({
      uri: t.uri,
      did: t.did,
      handle: t.handle,
      kind: t.kind,
      name: t.name,
      description: t.description,
      icon: t.icon,
      unit: t.unit ?? null,
      visibility: t.visibility,
      created_at: t.created_at,
      record: t.record,
      save_count: saves.get(t.uri) || 0,
    }))

  // ---- trackerapp_feed_entries (sql/033): a public entry whose tracker is
  // public now, or isn't indexed
  const trackerVis = new Map(trackers.map((t) => [t.uri, t.visibility]))
  const feedEntries = entries.filter((e) => e.visibility === 'public' && (!trackerVis.has(e.tracker_uri) || trackerVis.get(e.tracker_uri) === 'public'))

  // ---- trackerapp_referrals (sql/018)
  const refCounts = groupCount(T('trackerapp_referral_records'), (r) => r.referrer_did)
  const referrals = [...refCounts].map(([did, n]) => ({ referrer_did: did, handle: handles.get(did) ?? null, referrals: n }))

  // ---- trackerapp_challenge_leaderboard (sql/039, over 036 and 025): number,
  // time (seconds sum like a number) and list added up, an average, a form's
  // rows or one of its columns, a project's steps done, and, for one won on
  // days, the longest run or how many weeks or months count (any tracker may
  // say which days were done); one participant per (challenge, DID); entries count regardless
  // of the tracker's visibility (enrolment is the grant). sql/025's one change
  // (D-25): a participant counts only when their tracker measures what the
  // challenge measures, `t.dimension IS NOT DISTINCT FROM c.dimension` over
  // the consumer's promoted columns (NULL on both sides for free text, time
  // and list; an unindexed tracker reads NULL, so it passes a free-text
  // challenge and waits on a measured one).
  const challengeByUri = new Map(T('trackerapp_challenge_records').map((c) => [c.uri, c]))
  const trackerDim = new Map(trackers.map((t) => [t.uri, t.dimension ?? null]))
  const entriesByTracker = new Map()
  for (const e of entries) {
    if (!entriesByTracker.has(e.tracker_uri)) entriesByTracker.set(e.tracker_uri, [])
    entriesByTracker.get(e.tracker_uri).push(e)
  }
  // One participant per (challenge, DID), the newest record (sql/025's
  // DISTINCT ON: created_at, then the later row).
  const newest = new Map()
  for (const p of T('trackerapp_challenge_participant_records')) {
    if (!p.challenge_uri || !p.tracker_uri) continue
    const key = `${p.challenge_uri}|${p.did}`
    const was = newest.get(key)
    if (!was || (p.created_at ?? '') >= (was.created_at ?? '')) newest.set(key, p)
  }
  const leaderboard = []
  const trackerByUri = new Map(trackers.map((t) => [t.uri, t]))
  for (const p of newest.values()) {
    const c = challengeByUri.get(p.challenge_uri)
    const measure = c ? boardMeasureOf(c) : null
    if (!measure) continue
    const allow = Array.isArray(c.allowlist) ? c.allowlist : null
    if (allow && allow.length && !allow.includes(p.did)) continue
    // sql/025: another dimension (or a measured tracker on a free-text
    // challenge, or the reverse) is left out.
    if (!WON_ON_DAYS.has(measure) && (trackerDim.get(p.tracker_uri) ?? null) !== (c.dimension ?? null)) continue
    const tracker = trackerByUri.get(p.tracker_uri)
    const put = (total, days) =>
      leaderboard.push({
        challenge_uri: p.challenge_uri,
        participant_did: p.did,
        participant_handle: p.handle,
        total,
        rank_by: 'total',
        days_logged: days,
        score: total,
        measure,
      })
    if (measure === 'steps') {
      if (!tracker || tracker.did !== p.did) continue
      put((tracker.record?.milestones || []).filter((m) => m?.done === true && !m.trackerUri).length, 0)
      continue
    }
    // One column added up: the tracker's own has to be there, public still, and mean the same.
    if (measure === 'column') {
      const key = c.goal.key
      const mine = (tracker?.record?.fields || []).find((f) => f?.key === key)
      const theirs = (c.template?.fields || []).find((f) => f?.key === key)
      const same = (k, d = '') => String(mine[k] ?? d).trim().toLowerCase() === String(theirs[k] ?? d).trim().toLowerCase()
      if (!mine || mine.visibility === 'private') continue
      if (theirs && !(same('type', 'number') && same('dimension') && same('unit') && same('scale', '0'))) continue
    }
    const from = dateOnly(c.start_date)
    const to = dateOnly(c.end_date)
    const es = (entriesByTracker.get(p.tracker_uri) || []).filter((e) => e.did === p.did && (!from || e.entry_date >= from) && (!to || e.entry_date <= to))
    if (!es.length) continue // an inner join: no entries, no row
    if (WON_ON_DAYS.has(measure)) {
      const done = new Set(es.filter((e) => e.value == null || Number(e.value) > 0).map((e) => e.entry_date))
      put(streakScore(measure, c.goal, done), new Set(es.map((e) => e.entry_date)).size)
      continue
    }
    const figure = measure === 'column' ? (e) => (Array.isArray(e.fields) ? e.fields : []).find((f) => f?.key === c.goal.key)?.value : (e) => e.value
    const figures = es.map(figure).filter((n) => n != null).map(Number)
    const sum = figures.length ? figures.reduce((n, x) => n + x, 0) : null
    put(measure === 'rows' ? es.length : measure === 'average' && sum != null ? sum / figures.length : sum, new Set(es.map((e) => e.entry_date)).size)
  }

  // ---- trackerapp_levels (sql/035: a day's first four trackers 20, 10, 6 and 4,
  // an app's worth half; a week with four days; the first three steps of a day;
  // the caps; the weights of leveling.js, written out again as the SQL has them)
  const DAY_XP = [0, 20, 30, 36, 40]
  const dayNumber = (at) => Math.floor(Date.parse(at) / 864e5)
  const logged = new Map() // did -> day -> tracker -> by hand
  for (const e of entries) {
    if (e.backfill === true || !e.entry_date) continue
    const late = e.created_at ? dayNumber(e.created_at) - dayNumber(e.entry_date) : 0
    if (late < -1 || late > 7) continue
    if (!logged.has(e.did)) logged.set(e.did, new Map())
    const byDay = logged.get(e.did)
    if (!byDay.has(e.entry_date)) byDay.set(e.entry_date, new Map())
    const on = byDay.get(e.entry_date)
    on.set(e.tracker_uri, on.get(e.tracker_uri) || e.auto !== true)
  }
  const entryRows = new Map() // did -> { manual, auto, days, xp, weeks }
  for (const [did, byDay] of logged) {
    const r = { manual: 0, auto: 0, days: byDay.size, xp: 0, weeks: 0 }
    const weeks = new Map()
    for (const [date, on] of byDay) {
      const hand = [...on.values()].filter(Boolean).length
      r.manual += hand
      r.auto += on.size - hand
      r.xp += (DAY_XP[Math.min(hand, 4)] + DAY_XP[Math.min(on.size, 4)]) / 2
      const monday = dayNumber(date) - ((dayNumber(date) + 3) % 7)
      weeks.set(monday, (weeks.get(monday) || 0) + 1)
    }
    r.weeks = [...weeks.values()].filter((n) => n >= 4).length
    entryRows.set(did, r)
  }
  const trackerCounts = groupCount(trackers, (r) => r.did)
  const steps = new Map() // did -> the day ticked -> how many
  for (const t of trackers) {
    for (const m of t.kind === 'project' && Array.isArray(t.milestones) ? t.milestones : []) {
      if (m?.done !== true || m.trackerUri) continue
      const on = steps.get(t.did) || steps.set(t.did, new Map()).get(t.did)
      const day = String(m.doneAt || '').slice(0, 10)
      on.set(day, (on.get(day) || 0) + 1)
    }
  }
  // What each tracker says it reached: its best a month, and the month's best three.
  const reachedXp = new Map()
  const reachedCounts = new Map()
  const months = new Map() // 'did month' -> each tracker's best
  for (const t of trackers) {
    const best = new Map()
    for (const r of Array.isArray(t.record?.reached) ? t.record.reached : []) {
      if (!['goal', 'project', 'checkpoint'].includes(r?.kind)) continue
      reachedCounts.set(t.did, (reachedCounts.get(t.did) || 0) + 1)
      const month = typeof r.at === 'string' ? r.at.slice(0, 7) : ''
      best.set(month, Math.max(best.get(month) || 0, r.kind === 'checkpoint' ? 25 : 100))
    }
    for (const [month, xp] of best) months.set(`${t.did} ${month}`, [...(months.get(`${t.did} ${month}`) || []), xp])
  }
  for (const [key, list] of months) {
    const did = key.split(' ')[0]
    reachedXp.set(did, (reachedXp.get(did) || 0) + list.sort((a, b) => b - a).slice(0, 3).reduce((a, b) => a + b, 0))
  }
  const folders = groupCount(T('trackerapp_folder_records'), (r) => r.did)
  const created = groupCount(T('trackerapp_challenge_records'), (r) => r.did)
  const joined = groupCount(T('trackerapp_challenge_participant_records'), (r) => r.did)
  const followCounts = groupCount(follows, (r) => r.did)
  const exempt = social.levelsExempt || new Set()
  const likes = groupCount(
    T('trackerapp_like_records').filter((r) => !exempt.has(r.uri)),
    (r) => r.did,
  )
  const universe = new Set([...entryRows.keys(), ...trackerCounts.keys(), ...folders.keys(), ...created.keys(), ...joined.keys(), ...followCounts.keys(), ...likes.keys(), ...refCounts.keys()])
  const levels = [...universe].map((did) => {
    const e = entryRows.get(did) || { manual: 0, auto: 0, days: 0, xp: 0, weeks: 0 }
    const n = (m) => m.get(did) || 0
    const ticked = [...(steps.get(did)?.values() || [])]
    const row = {
      did,
      handle: progress.get(did)?.handle ?? handles.get(did) ?? null,
      manual_entries: e.manual,
      auto_entries: e.auto,
      active_days: e.days,
      milestones: ticked.reduce((a, b) => a + b, 0),
      trackers: n(trackerCounts),
      folders: n(folders),
      challenges_created: n(created),
      challenges_joined: n(joined),
      follows: n(followCounts),
      likes: n(likes),
      equipped_badge: progress.get(did)?.equipped_badge ?? null,
    }
    row.xp =
      e.xp +
      e.weeks * 30 +
      ticked.reduce((a, b) => a + Math.min(b, 3), 0) * 30 +
      n(reachedXp) +
      Math.min(row.trackers, 5) * 20 +
      Math.min(row.folders, 5) * 8 +
      Math.min(row.challenges_created, 5) * 50 +
      Math.min(row.challenges_joined, 10) * 30 +
      Math.min(row.follows, 20) * 6 +
      Math.min(row.likes, 100) * 2 +
      n(refCounts) * 100
    row.full_weeks = e.weeks
    row.reached = n(reachedCounts)
    row.referrals = n(refCounts)
    // A named person's level is the artboards' (their history is older than the fixture's).
    const fixed = social.directory.get(did)?.xp
    if (Number.isFinite(fixed)) row.xp = fixed
    return row
  })

  return {
    trackerapp_tracker_discovery: discovery,
    trackerapp_feed_entries: feedEntries,
    trackerapp_referrals: referrals,
    trackerapp_challenge_leaderboard: leaderboard,
    trackerapp_levels: levels,
    // sql/038 (D-66): the views beside those, which differ from them only by
    // who a moderator keeps off the feeds or took down. With nobody
    // moderated each is the one it stands beside; buildAppView's
    // `moderation` filters both at read time (moderation.mjs#moderatedRows).
    trackerapp_profile_entries: feedEntries,
    trackerapp_profile_trackers: discovery,
    trackerapp_xp_leaderboard: levels,
    trackerapp_challenge_discovery: T('trackerapp_challenge_records').filter((c) => c.visibility === 'public'),
    trackerapp_challenge_standings: leaderboard,
    ...computeEdges(T, tables),
  }
}

// ------------------------------------------------------------- the columns

const SQL_DIR = join(dirname(fileURLToPath(import.meta.url)), '../../sql')

/**
 * Every table's columns as the migrations leave them (sql/*.sql in order:
 * CREATE TABLE, then ALTER TABLE … ADD COLUMN / DROP COLUMN):
 * `Map<table, Set<column>>`.
 */
export function sqlColumns(dir = SQL_DIR) {
  const tables = new Map()
  const cols = (t) => {
    if (!tables.has(t)) tables.set(t, new Set())
    return tables.get(t)
  }
  for (const f of readdirSync(dir).filter((x) => x.endsWith('.sql')).sort()) {
    const sql = readFileSync(join(dir, f), 'utf8').replace(/--[^\n]*/g, '')
    for (const m of sql.matchAll(/CREATE\s+TABLE\s+(?:IF\s+NOT\s+EXISTS\s+)?(?:\w+\.)?(\w+)\s*\(([\s\S]*?)\n\s*\)\s*;/gi)) {
      const set = cols(m[1])
      for (const part of splitTop(m[2])) {
        const word = part.trim().split(/\s+/)[0]?.replace(/"/g, '')
        if (!word || /^(PRIMARY|UNIQUE|CONSTRAINT|CHECK|FOREIGN|EXCLUDE|LIKE)$/i.test(word)) continue
        set.add(word.toLowerCase())
      }
    }
    for (const m of sql.matchAll(/ALTER\s+TABLE\s+(?:IF\s+EXISTS\s+)?(?:ONLY\s+)?(?:\w+\.)?(\w+)([^;]*);/gi)) {
      for (const a of m[2].matchAll(/ADD\s+COLUMN\s+(?:IF\s+NOT\s+EXISTS\s+)?"?(\w+)"?/gi)) cols(m[1]).add(a[1].toLowerCase())
      for (const d of m[2].matchAll(/DROP\s+COLUMN\s+(?:IF\s+EXISTS\s+)?"?(\w+)"?/gi)) cols(m[1]).delete(d[1].toLowerCase())
    }
  }
  return tables
}

/** The views' SELECT lists, as the SQL defines them. */
export const VIEW_COLUMNS = {
  // sql/014_tracker_discovery.sql
  trackerapp_tracker_discovery: ['uri', 'did', 'handle', 'kind', 'name', 'description', 'icon', 'unit', 'visibility', 'created_at', 'record', 'save_count'],
  // sql/018_referrals.sql
  trackerapp_referrals: ['referrer_did', 'handle', 'referrals'],
  // sql/022_time_substrate.sql (a materialized view; sql/025_units.sql
  // re-creates it with `score`, the measure it ranks by)
  trackerapp_challenge_leaderboard: ['challenge_uri', 'participant_did', 'participant_handle', 'total', 'days_logged', 'rank_by', 'score', 'measure'],
  // sql/023_game_substrate.sql
  trackerapp_levels: ['did', 'handle', 'manual_entries', 'auto_entries', 'active_days', 'milestones', 'trackers', 'folders', 'challenges_created', 'challenges_joined', 'follows', 'likes', 'equipped_badge', 'xp', 'referrals', 'full_weeks', 'reached'],
  // sql/032_bluesky_graph.sql
  trackerapp_follow_edges: ['did', 'subject_did', 'indexed_at'],
  trackerapp_block_edges: ['did', 'subject_did', 'indexed_at'],
}

/** Every column one query names (select, filters, order), with where it was named. */
function namedColumns(params) {
  const out = []
  const walk = (node, where) => {
    if (node.kind === 'filter') out.push({ name: node.col.name, where })
    else for (const n of node.items) walk(n, where)
  }
  for (const [key, value] of params.entries()) {
    if (key === 'select') {
      for (const it of parseSelect(value)) if (it.kind === 'col') out.push({ name: it.col.name, where: 'select' })
    } else if (key === 'order') {
      for (const o of parseOrder(value)) out.push({ name: o.col.name, where: 'order' })
    } else if (RESERVED.has(key) || (key.includes('.') && !/^not\.(or|and)$/.test(key))) continue
    else if (key === 'or' || key === 'and' || key === 'not.or' || key === 'not.and') walk(parseLogic(key, value), 'filter')
    else out.push({ name: parseColumn(key).name, where: 'filter' })
  }
  return out
}

/**
 * PostgREST's answer to a column `table` doesn't have (`{ body, where }`, the
 * body as PostgREST words it), or null when every column the query names is
 * one of `columns`.
 */
export function columnError(table, columns, params) {
  if (!columns) return null
  const bad = namedColumns(params).find((c) => c.name !== '*' && !columns.has(c.name))
  if (!bad) return null
  return { body: { code: '42703', details: null, hint: null, message: `column ${table}.${bad.name} does not exist` }, where: bad.where }
}

// ------------------------------------------------------------- PostgREST

/** Split on top-level commas, keeping parentheses and double-quoted runs whole. */
export function splitTop(s) {
  const out = []
  let depth = 0
  let cur = ''
  let quoted = false
  for (let i = 0; i < s.length; i++) {
    const ch = s[i]
    if (quoted) {
      cur += ch
      if (ch === '\\' && i + 1 < s.length) cur += s[++i]
      else if (ch === '"') quoted = false
      continue
    }
    if (ch === '"') quoted = true
    else if (ch === '(') depth++
    else if (ch === ')') depth--
    else if (ch === ',' && depth === 0) {
      out.push(cur)
      cur = ''
      continue
    }
    cur += ch
  }
  if (cur !== '') out.push(cur)
  return out
}

const unquote = (v) => (v.length >= 2 && v.startsWith('"') && v.endsWith('"') ? v.slice(1, -1).replace(/\\(.)/g, '$1') : v)
const parseList = (v) => splitTop(String(v).replace(/^\(/, '').replace(/\)$/, '')).map((x) => unquote(x.trim()))

/** `a->b->>c::text` -> { name, path: ['b','c'], text, key } (`key` is what a select names it). */
export function parseColumn(raw) {
  const col = String(raw).replace(/::\w+$/, '').trim()
  const parts = col.split(/(->>|->)/)
  const name = unquote(parts[0])
  const path = []
  let text = false
  for (let i = 1; i < parts.length; i += 2) {
    path.push(unquote(String(parts[i + 1] || '').replace(/^'|'$/g, '')))
    text = parts[i] === '->>'
  }
  return { name, path, text, key: path.length ? path[path.length - 1] : name }
}

function readColumn(row, col) {
  let v = row?.[col.name]
  for (const k of col.path) {
    if (v == null || typeof v !== 'object') return null
    v = Array.isArray(v) && /^\d+$/.test(k) ? v[Number(k)] : v[k]
  }
  if (v === undefined) return null
  if (col.text && v !== null && typeof v === 'object') return JSON.stringify(v)
  if (col.text && v !== null) return String(v)
  return v
}

/** `op.value` / `not.op.value` -> a filter on `column`. */
export function parseFilter(column, raw) {
  let s = String(raw)
  let negate = false
  if (s.startsWith('not.')) {
    negate = true
    s = s.slice(4)
  }
  const i = s.indexOf('.')
  let op = i < 0 ? s : s.slice(0, i)
  const value = i < 0 ? '' : s.slice(i + 1)
  let mod = null
  const m = /^(\w+)\((any|all)\)$/.exec(op)
  if (m) {
    op = m[1]
    mod = m[2]
  }
  return { kind: 'filter', col: parseColumn(column), op, value, mod, negate }
}

/** `or=(…)`, `and=(…)`, `not.or=(…)` -> a logic node. */
export function parseLogic(key, value) {
  const negate = key.startsWith('not.')
  const op = negate ? key.slice(4) : key
  const inner = String(value).replace(/^\(/, '').replace(/\)$/, '')
  return { kind: op, negate, items: splitTop(inner).map(parseLogicItem) }
}
function parseLogicItem(s) {
  const t = s.trim()
  const m = /^(not\.)?(and|or)\((.*)\)$/s.exec(t)
  if (m) return { kind: m[2], negate: !!m[1], items: splitTop(m[3]).map(parseLogicItem) }
  // col.op.value; a column holds no dots (json arrows have none either)
  const dot = t.indexOf('.')
  const f = parseFilter(t.slice(0, dot), t.slice(dot + 1))
  // In here a value may be in quotes, which are not part of it (a filter of its own has none).
  return { ...f, value: unquote(f.value) }
}

const ISOISH = /^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}/
/** A stored value against a query string: -1, 0, 1. */
function cmp(v, s) {
  if (typeof v === 'number') {
    const n = Number(s)
    return v < n ? -1 : v > n ? 1 : 0
  }
  if (typeof v === 'boolean') {
    const b = String(s).toLowerCase() === 'true'
    return v === b ? 0 : v ? 1 : -1
  }
  const a = typeof v === 'object' ? JSON.stringify(v) : String(v)
  if (ISOISH.test(a) && ISOISH.test(s)) {
    const x = Date.parse(a)
    const y = Date.parse(s)
    if (Number.isFinite(x) && Number.isFinite(y)) return x < y ? -1 : x > y ? 1 : 0
  }
  return a < s ? -1 : a > s ? 1 : 0
}
function likeRe(pattern, ci) {
  const body = String(pattern)
    .replace(/[.+?^${}()|[\]\\]/g, '\\$&')
    .replace(/[%*]/g, '.*')
    .replace(/_/g, '.')
  return new RegExp(`^${body}$`, ci ? 'is' : 's')
}
const asArray = (v) => (Array.isArray(v) ? v : v == null ? [] : [v])
function containsJson(a, b) {
  if (Array.isArray(b)) return Array.isArray(a) && b.every((x) => a.some((y) => containsJson(y, x)))
  if (b && typeof b === 'object') return !!a && typeof a === 'object' && Object.entries(b).every(([k, x]) => containsJson(a[k], x))
  return a === b || String(a) === String(b)
}
const parseLiteral = (v) => {
  try {
    return JSON.parse(v)
  } catch {
    return v.startsWith('{') && v.endsWith('}') ? parseList(v.replace(/^\{/, '(').replace(/\}$/, ')')) : v
  }
}

/** true | false | null (SQL's unknown) for one filter on one row. */
function testFilter(row, f, unknownOp) {
  const v = readColumn(row, f.col)
  let r
  switch (f.op) {
    case 'is': {
      const w = f.value.toLowerCase()
      r = w === 'null' || w === 'unknown' ? v == null : w === 'not_null' ? v != null : w === 'true' ? v === true : w === 'false' ? v === false : null
      break
    }
    case 'eq':
    case 'neq':
    case 'gt':
    case 'gte':
    case 'lt':
    case 'lte': {
      if (v == null) {
        r = null
        break
      }
      const vals = f.mod ? parseList(f.value) : [f.value]
      const one = (x) => {
        const c = cmp(v, x)
        return f.op === 'eq' ? c === 0 : f.op === 'neq' ? c !== 0 : f.op === 'gt' ? c > 0 : f.op === 'gte' ? c >= 0 : f.op === 'lt' ? c < 0 : c <= 0
      }
      r = f.mod === 'all' ? vals.every(one) : vals.some(one)
      break
    }
    case 'like':
    case 'ilike':
    case 'match':
    case 'imatch': {
      if (v == null) {
        r = null
        break
      }
      const ci = f.op === 'ilike' || f.op === 'imatch'
      const pats = f.mod ? parseList(f.value) : [f.value]
      const one = (p) => (f.op.endsWith('match') ? new RegExp(p, ci ? 'i' : '') : likeRe(p, ci)).test(String(v))
      r = f.mod === 'all' ? pats.every(one) : pats.some(one)
      break
    }
    case 'in':
      r = v == null ? null : parseList(f.value).some((x) => cmp(v, x) === 0)
      break
    case 'cs':
      r = v == null ? null : containsJson(v, parseLiteral(f.value))
      break
    case 'cd':
      r = v == null ? null : containsJson(parseLiteral(f.value), v)
      break
    case 'ov': {
      if (v == null) {
        r = null
        break
      }
      const want = asArray(parseLiteral(f.value)).map(String)
      r = asArray(v).some((x) => want.includes(String(x)))
      break
    }
    default:
      unknownOp(f.op)
      r = true
  }
  if (r === null) return null
  return f.negate ? !r : r
}

function testNode(row, node, unknownOp) {
  if (node.kind === 'filter') return testFilter(row, node, unknownOp)
  const results = node.items.map((n) => testNode(row, n, unknownOp))
  let r
  if (node.kind === 'and') r = results.includes(false) ? false : results.includes(null) ? null : true
  else r = results.includes(true) ? true : results.includes(null) ? null : false
  if (r === null) return null
  return node.negate ? !r : r
}

/** A select list -> [{ kind: 'star' } | { kind: 'col', col, alias } | { kind: 'embed', alias }]. */
export function parseSelect(s) {
  const text = String(s || '*').trim() || '*'
  return splitTop(text).map((raw) => {
    let t = raw.trim()
    if (t === '*') return { kind: 'star' }
    let alias = null
    const a = /^([A-Za-z_][\w]*):(?!:)(.*)$/s.exec(t)
    if (a) {
      alias = a[1]
      t = a[2]
    }
    const e = /^(\.\.\.)?([\w]+)(![\w]+)?\((.*)\)$/s.exec(t)
    if (e) return { kind: 'embed', alias: alias || e[2], spread: !!e[1] }
    return { kind: 'col', col: parseColumn(t), alias }
  })
}

function project(row, items) {
  const out = {}
  for (const it of items) {
    if (it.kind === 'star') Object.assign(out, row)
    else if (it.kind === 'embed') {
      if (!it.spread) out[it.alias] = null
    } else out[it.alias || it.col.key] = readColumn(row, it.col)
  }
  return out
}

/** `order=a.desc,b.asc.nullslast` -> [{ col, desc, nullsFirst }]. */
export function parseOrder(s) {
  return splitTop(String(s || ''))
    .map((x) => x.trim())
    .filter(Boolean)
    .map((term) => {
      const bits = term.split('.')
      let desc = false
      let nulls = null
      while (bits.length > 1 && ['asc', 'desc', 'nullsfirst', 'nullslast'].includes(bits[bits.length - 1])) {
        const b = bits.pop()
        if (b === 'desc') desc = true
        else if (b === 'asc') desc = false
        else nulls = b
      }
      // PostgreSQL: NULLS LAST for ascending, NULLS FIRST for descending.
      return { col: parseColumn(bits.join('.')), desc, nullsFirst: nulls ? nulls === 'nullsfirst' : desc }
    })
}

function compareValues(a, b) {
  if (typeof a === 'number' && typeof b === 'number') return a - b
  if (typeof a === 'boolean' && typeof b === 'boolean') return a === b ? 0 : a ? 1 : -1
  const x = typeof a === 'object' ? JSON.stringify(a) : String(a)
  const y = typeof b === 'object' ? JSON.stringify(b) : String(b)
  if (ISOISH.test(x) && ISOISH.test(y)) {
    const p = Date.parse(x)
    const q = Date.parse(y)
    if (Number.isFinite(p) && Number.isFinite(q) && p !== q) return p - q
  }
  return x < y ? -1 : x > y ? 1 : 0
}

const RESERVED = new Set(['select', 'order', 'limit', 'offset', 'columns', 'on_conflict'])

/**
 * Run one PostgREST read over `rows`: `{ rows, total }` (`total` before
 * limit and offset). `params` is a URLSearchParams; `headers` lower-cased.
 * `note(msg)` hears about anything it doesn't understand.
 */
export function runQuery(rows, params, headers = {}, note = () => {}) {
  const nodes = []
  for (const [key, value] of params.entries()) {
    if (RESERVED.has(key)) continue
    if (key === 'or' || key === 'and' || key === 'not.or' || key === 'not.and') nodes.push(parseLogic(key, value))
    else if (key.includes('.')) note(`embedded filter ${key} ignored`)
    else nodes.push(parseFilter(key, value))
  }
  const unknownOp = (op) => note(`operator ${op} not understood (treated as true)`)
  let out = rows.filter((r) => nodes.every((n) => testNode(r, n, unknownOp) === true))
  const order = parseOrder(params.get('order'))
  if (order.length) {
    out = out
      .map((r, i) => ({ r, i }))
      .sort((A, B) => {
        for (const o of order) {
          const a = readColumn(A.r, o.col)
          const b = readColumn(B.r, o.col)
          if (a == null || b == null) {
            if (a == null && b == null) continue
            return (a == null) === o.nullsFirst ? -1 : 1
          }
          const c = compareValues(a, b)
          if (c) return o.desc ? -c : c
        }
        return A.i - B.i
      })
      .map((x) => x.r)
  }
  const total = out.length
  let offset = Math.max(0, Number(params.get('offset')) || 0)
  let limit = params.has('limit') ? Math.max(0, Number(params.get('limit')) || 0) : null
  const range = /^(\d+)-(\d*)$/.exec(String(headers.range || ''))
  if (range) {
    offset = Number(range[1])
    if (range[2] !== '') limit = Math.min(limit ?? Infinity, Number(range[2]) - offset + 1)
  }
  limit = Math.min(limit ?? MAX_ROWS, MAX_ROWS)
  out = out.slice(offset, offset + limit)
  const items = parseSelect(params.get('select'))
  if (items.some((i) => i.kind === 'embed')) note(`embedded resources in "${params.get('select')}" answer null`)
  return { rows: out.map((r) => project(r, items)), total, offset }
}

/**
 * The columns the consumer's rows carry that no migration adds, as
 * `[{ table, column }]`: in production each would fail every upsert of its
 * table (PGRST204), so the table would stay empty.
 */
export function missingColumns(tables, sql = sqlColumns()) {
  const out = []
  for (const [table, rows] of tables) {
    const set = sql.get(table)
    if (!set) continue // a table the SQL lacks: db.js skips it (logged once)
    const seen = new Set()
    for (const r of rows) for (const k of Object.keys(r)) if (!set.has(k) && !seen.has(k)) seen.add(k)
    for (const column of seen) out.push({ table, column })
  }
  return out
}

/**
 * sql/026_routes.sql's column (P8.6): the consumer promotes `route` (a
 * public route's polyline, else null) onto every entry row, so without it
 * no entry would index. Throws when the migrations lack it.
 */
export function assertRouteColumn(sql = sqlColumns()) {
  if (!sql.get('trackerapp_entry_records')?.has('route')) {
    throw new Error('the fake AppView: trackerapp_entry_records has no route column (sql/026_routes.sql); the consumer promotes one onto every entry, so production would index none')
  }
}

// --------------------------------------------------------------- the server

/**
 * The fake AppView for one browser context. `log(msg)` (optional) hears each
 * thing it couldn't answer, once.
 */
export function buildAppView(social, { log = null, warn = null, mode = null, moderation = null } = {}) {
  const tables = indexRepos(social)
  tables.set('trackerapp_supporters', social.supporters.map((s) => ({ ...s })))
  const views = computeViews(tables, social)
  const sources = new Map([...tables, ...Object.entries(views)])
  // Each table's columns: the SQL's plus whatever the consumer wrote; each
  // view's its SELECT list. A table the SQL has but no row reached is there
  // (and empty), as it would be in production.
  const columns = new Map()
  const sql = sqlColumns()
  assertRouteColumn(sql)
  for (const [t, set] of sql) columns.set(t, new Set(set))
  for (const [t, rows] of tables) {
    const set = columns.get(t) || new Set()
    for (const r of rows) for (const k of Object.keys(r)) set.add(k)
    columns.set(t, set)
  }
  for (const [v, list] of Object.entries(VIEW_COLUMNS)) columns.set(v, new Set(list))
  columns.set('trackerapp_feed_entries', new Set(columns.get('trackerapp_entry_records'))) // sql/033: `e.*`
  // sql/038's views, each `x.*` of what it reads, or the list of the view beside it.
  columns.set('trackerapp_profile_entries', new Set(columns.get('trackerapp_entry_records')))
  columns.set('trackerapp_profile_trackers', new Set(VIEW_COLUMNS.trackerapp_tracker_discovery))
  columns.set('trackerapp_xp_leaderboard', new Set(VIEW_COLUMNS.trackerapp_levels))
  columns.set('trackerapp_challenge_discovery', new Set(columns.get('trackerapp_challenge_records')))
  columns.set('trackerapp_challenge_standings', new Set(VIEW_COLUMNS.trackerapp_challenge_leaderboard))
  // 'quiet': what whoever the account follows logged in the last five days isn't there yet.
  if (mode === 'quiet') {
    const followed = new Set((tables.get('trackerapp_follow_records') || []).filter((r) => r.did === social.did).map((r) => r.subject_did))
    const since = new Date(social.now).getTime() - 5 * 86400000
    for (const name of ['trackerapp_feed_entries', 'trackerapp_entry_records']) {
      if (sources.has(name)) sources.set(name, sources.get(name).filter((r) => !followed.has(r.did) || Date.parse(r.created_at || r.indexed_at) < since))
    }
  }
  const said = new Set()
  const note = (msg) => {
    if (!log || said.has(msg)) return
    said.add(msg)
    log(msg)
  }
  // What production would answer differently: always reported, once each.
  const warned = new Set()
  const shout = (msg) => {
    if (warned.has(msg)) return
    warned.add(msg)
    ;(warn || ((m) => console.warn(`[appview] ${m}`)))(msg)
  }
  // A column the consumer writes that no migration adds: production's
  // upserts of that table would all fail.
  for (const { table, column } of missingColumns(tables, sql)) shout(`${table}.${column}: the consumer writes it but no sql/ migration adds it, so production's upserts of ${table} would fail (PGRST204)`)
  const reply = (status, body, headers = {}) => ({
    status,
    contentType: 'application/json; charset=utf-8',
    headers: { 'cache-control': 'no-store', ...headers },
    body: body === undefined ? '' : JSON.stringify(body),
  })

  // What the app's key reads of a table or a view.
  const readable = (name) => (mode === 'empty' ? [] : moderatedRows(name, sources.get(name) || [], moderation?.lists(), { participants: sources.get('trackerapp_challenge_participant_records') || [] }))

  function answer({ method, url, headers = {}, postData = null }) {
    const h = Object.fromEntries(Object.entries(headers).map(([k, v]) => [k.toLowerCase(), v]))
    const path = url.pathname.slice(APPVIEW_PATH.length)
    if (!path.startsWith('/rest/v1/')) {
      // auth/v1, storage/v1, functions/v1: nothing the app calls.
      note(`${method} ${path} answered {}`)
      return reply(200, {})
    }
    const name = decodeURIComponent(path.slice('/rest/v1/'.length))
    if (mode === 'error') {
      note(`${method} ${name} answered 500 (--appview error)`)
      return reply(500, { code: 'XX000', details: null, hint: null, message: 'The AppView is not answering (preview --appview error)' })
    }
    if (name === 'rpc/trackerapp_accounts_here') return reply(200, mode === 'empty' ? null : accountsHere(tables, JSON.parse(postData || '{}').p_dids))
    // sql/038: is this hidden? Asked in the address by the app's client and
    // by a link preview (a body only for a long list). With nobody moderated,
    // nothing is.
    if (name === 'rpc/trackerapp_moderated') {
      const args = method === 'GET' ? Object.fromEntries(url.searchParams) : JSON.parse(postData || '{}')
      return reply(200, moderation && mode !== 'empty' ? moderation.probe(args) : { dids: [], uris: [] })
    }
    // sql/043: what everyone in a challenge has added up, off its board.
    if (name === 'rpc/trackerapp_challenge_together') {
      const args = method === 'GET' ? Object.fromEntries(url.searchParams) : JSON.parse(postData || '{}')
      const uris = new Set(Array.isArray(args.p_uris) ? args.p_uris : String(args.p_uris || '').replace(/^\{|\}$/g, '').split(',').map((x) => x.replace(/^"|"$/g, '')))
      const sums = new Map()
      for (const r of readable('trackerapp_challenge_standings')) {
        if (uris.has(r.challenge_uri) && ['total', 'rows', 'column'].includes(r.measure)) sums.set(r.challenge_uri, (sums.get(r.challenge_uri) || 0) + Number(r.total))
      }
      return reply(200, [...sums].map(([challenge_uri, total]) => ({ challenge_uri, total })))
    }
    if (name.startsWith('rpc/')) {
      note(`rpc ${name.slice(4)} answered []`)
      return reply(200, [])
    }
    if (method !== 'GET' && method !== 'HEAD') {
      note(`${method} ${name} (a write) ignored`)
      return reply(method === 'DELETE' ? 204 : 201, method === 'DELETE' ? undefined : [])
    }
    const known = sources.get(name) || (columns.has(name) ? [] : null)
    if (!known) note(`unknown table or view ${name} answered []`)
    const bad = columnError(name, columns.get(name) || null, url.searchParams)
    if (bad) {
      shout(`400 for ${method} ${name}: ${bad.body.message} (in the ${bad.where}; ${url.search.slice(0, 300)})`)
      return reply(400, bad.body)
    }
    // What a moderator took down or keeps off the feeds isn't in what the
    // public key reads (sql/038 §4 and §5), from the moment it is done.
    // The board itself is closed to that key once sql/038 is in (§5): a
    // run with the moderation fakes answers as such an index does, so a read
    // that still goes by the old name fails here as it would there.
    if (moderation && MODERATED_CLOSED.includes(name)) {
      shout(`401 for ${method} ${name}: sql/038 closes it to the app's key; read trackerapp_challenge_standings`)
      return reply(401, { code: '42501', details: null, hint: null, message: `permission denied for materialized view ${name}` })
    }
    const rows = readable(name)
    const { rows: out, total, offset } = runQuery(rows, url.searchParams, h, (m) => note(`${name}: ${m}`))
    const wantsCount = /count=(exact|planned|estimated)/.test(String(h.prefer || ''))
    const range = out.length ? `${offset}-${offset + out.length - 1}/${wantsCount ? total : '*'}` : `*/${wantsCount ? total : '*'}`
    if (/application\/vnd\.pgrst\.object\+json/.test(String(h.accept || ''))) {
      if (out.length !== 1) {
        return reply(406, { code: 'PGRST116', details: `The result contains ${out.length} rows`, hint: null, message: 'JSON object requested, multiple (or no) rows returned' })
      }
      return reply(200, method === 'HEAD' ? undefined : out[0], { 'content-range': range })
    }
    return reply(200, method === 'HEAD' ? undefined : out, { 'content-range': range })
  }

  // Never throws: a request this can't answer (a bad match pattern, a
  // malformed name) gets a 500 in PostgREST's shape, and is reported, so the
  // page never waits on an answer that isn't coming.
  function handle(req) {
    try {
      return answer(req)
    } catch (e) {
      shout(`500 for ${req?.method} ${req?.url?.pathname || ''}${req?.url?.search || ''}: ${e?.message || e}`)
      return reply(500, { code: 'XX000', details: null, hint: null, message: String(e?.message || e) })
    }
  }

  // A Bluesky profile view's counts, the same graph (socialNet.mjs).
  const follows = tables.get('trackerapp_follow_records') || []
  const followers = groupCount(follows, (r) => r.subject_did)
  const following = groupCount(follows, (r) => r.did)
  const followCounts = (did) => ({ followers: followers.get(did) || 0, follows: following.get(did) || 0 })

  return { tables, views, handle, followCounts }
}
