// The fake AppView for `shoot.mjs --social`: what Supabase would hold once
// the jetstream consumer had indexed every repo in the social fixture, and a
// small PostgREST that answers the supabase-js client's queries against it.
//
// Indexing uses the consumer's OWN registry and row mapper
// (jetstream-consumer/src/collections.js, mapper.js), so the tables have
// exactly the columns and jsonb the real consumer writes: the base columns
// (did, collection, type, created_at, cid, uri, indexed_at, handle), each
// collection's promoted fields, `record`, and the notifications its notify()
// hooks derive (self-notifications skipped, as index.js does). Only
// `indexed_at` is pinned (the record's own time plus a few seconds, unique
// per row) so a run is deterministic. The views are worked out the way the
// SQL defines them (sql/014 discovery, sql/018 referrals, sql/020 challenge
// leaderboard, sql/023 levels); the named people's XP is their artboard
// level (their history reaches back further than the fixture), everyone
// else's is the SQL's sum over their indexed rows, Alex's included, which is
// the parity the app's utils/leveling.js keeps.
//
// The PostgREST half understands what the app sends (every `.from(…)` under
// src/): select lists (columns, `alias:col`, `col::cast`, json arrows;
// embedded resources answer null), the filters eq neq gt gte lt lte like
// ilike match imatch is in cs cd ov, `not.` on any of them, or=(…) and
// and=(…) trees, order (several keys, nullsfirst/nullslast), limit, offset
// and a Range header, Prefer count=exact (Content-Range total, HEAD for a
// count alone) and the single-object Accept. An unknown table or view
// answers [] (logged once with --verbose), so does an rpc.
//
//   const av = buildAppView(social, { log })
//   av.handle({ method, url, headers }) -> { status, contentType, headers, body }

import { COLLECTIONS } from '../../jetstream-consumer/src/collections.js'
import { buildRow } from '../../jetstream-consumer/src/mapper.js'

/** The same-origin path the harness points VITE_SUPABASE_URL at. */
export const APPVIEW_PATH = '/__appview'
/** What the supabase-js client is constructed with (any non-empty string works). */
export const APPVIEW_ANON_KEY = 'preview-harness-anon-key'

const BY_NSID = new Map(COLLECTIONS.map((d) => [d.nsid, d]))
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
  let notifId = 0
  for (const [did, collections] of Object.entries(social.repos)) {
    const handle = social.directory.get(did)?.handle || 'unknown'
    for (const [nsid, rows] of Object.entries(collections)) {
      const def = BY_NSID.get(nsid)
      if (!def) continue // consumer-ignored (preferences, profile, check-ins, boards …)
      for (const r of rows) {
        const rkey = r.uri.split('/').pop()
        const record = r.value
        if (def.filter && !def.filter(record)) continue
        const at = Date.parse(record?.updatedAt || record?.createdAt || social.now)
        const indexedAt = new Date(at + INDEX_LAG_MS + seq++).toISOString()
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
  return tables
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

/** The four views the app reads, from the tables (and the named people's XP). */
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

  // ---- trackerapp_referrals (sql/018)
  const refCounts = groupCount(T('trackerapp_referral_records'), (r) => r.referrer_did)
  const referrals = [...refCounts].map(([did, n]) => ({ referrer_did: did, handle: handles.get(did) ?? null, referrals: n }))

  // ---- trackerapp_challenge_leaderboard (sql/020)
  const challengeByUri = new Map(T('trackerapp_challenge_records').map((c) => [c.uri, c]))
  const entriesByTracker = new Map()
  for (const e of entries) {
    if (!entriesByTracker.has(e.tracker_uri)) entriesByTracker.set(e.tracker_uri, [])
    entriesByTracker.get(e.tracker_uri).push(e)
  }
  const board = new Map()
  for (const p of T('trackerapp_challenge_participant_records')) {
    const c = challengeByUri.get(p.challenge_uri)
    if (!c || !['number', 'list'].includes(c.substrate)) continue
    const allow = Array.isArray(c.allowlist) ? c.allowlist : null
    if (allow && allow.length && !allow.includes(p.did)) continue
    const from = dateOnly(c.start_date)
    const to = dateOnly(c.end_date)
    const es = (entriesByTracker.get(p.tracker_uri) || []).filter((e) => e.did === p.did && (!from || e.entry_date >= from) && (!to || e.entry_date <= to))
    if (!es.length) continue // an inner join: no entries, no row
    const key = `${p.challenge_uri}|${p.did}`
    const row = board.get(key) || {
      challenge_uri: p.challenge_uri,
      participant_did: p.did,
      participant_handle: p.handle,
      total: null,
      days: new Set(),
      rank_by: c.goal?.type === 'streak' ? 'days_logged' : 'total',
    }
    for (const e of es) {
      if (e.value != null) row.total = (row.total || 0) + Number(e.value)
      row.days.add(e.entry_date)
    }
    board.set(key, row)
  }
  const leaderboard = [...board.values()].map(({ days, ...r }) => ({ ...r, days_logged: days.size }))

  // ---- trackerapp_levels (sql/023: entries de-duped per active day for the
  // many-per-day kinds, milestones manual only, the weights of leveling.js)
  const MANY = new Set(['time', 'list', 'dataset', 'game'])
  const entryRows = new Map() // did -> { manual, auto, days:Set }
  const seen = new Set()
  for (const e of entries) {
    if (e.backfill === true) continue
    if (MANY.has(e.tracker_kind)) {
      const k = `${e.did}|${e.tracker_uri}|${e.entry_date}|${e.auto}`
      if (seen.has(k)) continue
      seen.add(k)
    }
    const s = entryRows.get(e.did) || { manual: 0, auto: 0, days: new Set() }
    if (e.auto === true) s.auto++
    else s.manual++
    s.days.add(e.entry_date)
    entryRows.set(e.did, s)
  }
  const trackerCounts = groupCount(trackers, (r) => r.did)
  const milestones = new Map()
  for (const t of trackers) {
    const done = (Array.isArray(t.milestones) ? t.milestones : []).filter((m) => m && m.done === true && m.trackerUri == null).length
    milestones.set(t.did, (milestones.get(t.did) || 0) + done)
  }
  const folders = groupCount(T('trackerapp_folder_records'), (r) => r.did)
  const created = groupCount(T('trackerapp_challenge_records'), (r) => r.did)
  const joined = groupCount(T('trackerapp_challenge_participant_records'), (r) => r.did)
  const followCounts = groupCount(follows, (r) => r.did)
  const likes = groupCount(T('trackerapp_like_records'), (r) => r.did)
  const universe = new Set([...entryRows.keys(), ...trackerCounts.keys(), ...folders.keys(), ...created.keys(), ...joined.keys(), ...followCounts.keys(), ...likes.keys(), ...refCounts.keys()])
  const levels = [...universe].map((did) => {
    const e = entryRows.get(did) || { manual: 0, auto: 0, days: new Set() }
    const n = (m) => m.get(did) || 0
    const row = {
      did,
      handle: progress.get(did)?.handle ?? handles.get(did) ?? null,
      manual_entries: e.manual,
      auto_entries: e.auto,
      active_days: e.days.size,
      milestones: n(milestones),
      trackers: n(trackerCounts),
      folders: n(folders),
      challenges_created: n(created),
      challenges_joined: n(joined),
      follows: n(followCounts),
      likes: n(likes),
      equipped_badge: progress.get(did)?.equipped_badge ?? null,
    }
    row.xp =
      row.manual_entries * 12 +
      row.auto_entries * 3 +
      row.active_days * 4 +
      row.milestones * 30 +
      row.trackers * 20 +
      row.folders * 8 +
      row.challenges_created * 50 +
      row.challenges_joined * 30 +
      row.follows * 6 +
      row.likes * 2 +
      n(refCounts) * 100
    row.referrals = n(refCounts)
    // A named person's level is the artboards' (their history is older than the fixture's).
    const fixed = social.directory.get(did)?.xp
    if (Number.isFinite(fixed)) row.xp = fixed
    return row
  })

  return {
    trackerapp_tracker_discovery: discovery,
    trackerapp_referrals: referrals,
    trackerapp_challenge_leaderboard: leaderboard,
    trackerapp_levels: levels,
  }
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
  return parseFilter(t.slice(0, dot), t.slice(dot + 1))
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

// --------------------------------------------------------------- the server

/**
 * The fake AppView for one browser context. `log(msg)` (optional) hears each
 * thing it couldn't answer, once.
 */
export function buildAppView(social, { log = null } = {}) {
  const tables = indexRepos(social)
  tables.set('trackerapp_supporters', social.supporters.map((s) => ({ ...s })))
  const views = computeViews(tables, social)
  const sources = new Map([...tables, ...Object.entries(views)])
  const said = new Set()
  const note = (msg) => {
    if (!log || said.has(msg)) return
    said.add(msg)
    log(msg)
  }
  const reply = (status, body, headers = {}) => ({
    status,
    contentType: 'application/json; charset=utf-8',
    headers: { 'cache-control': 'no-store', ...headers },
    body: body === undefined ? '' : JSON.stringify(body),
  })

  function handle({ method, url, headers = {} }) {
    const h = Object.fromEntries(Object.entries(headers).map(([k, v]) => [k.toLowerCase(), v]))
    const path = url.pathname.slice(APPVIEW_PATH.length)
    if (!path.startsWith('/rest/v1/')) {
      // auth/v1, storage/v1, functions/v1: nothing the app calls.
      note(`${method} ${path} answered {}`)
      return reply(200, {})
    }
    const name = decodeURIComponent(path.slice('/rest/v1/'.length))
    if (name.startsWith('rpc/')) {
      note(`rpc ${name.slice(4)} answered []`)
      return reply(200, [])
    }
    if (method !== 'GET' && method !== 'HEAD') {
      note(`${method} ${name} (a write) ignored`)
      return reply(method === 'DELETE' ? 204 : 201, method === 'DELETE' ? undefined : [])
    }
    const rows = sources.get(name)
    if (!rows) note(`unknown table or view ${name} answered []`)
    const { rows: out, total, offset } = runQuery(rows || [], url.searchParams, h, (m) => note(`${name}: ${m}`))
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

  // A Bluesky profile view's counts, the same graph (socialNet.mjs).
  const follows = tables.get('trackerapp_follow_records') || []
  const followers = groupCount(follows, (r) => r.subject_did)
  const following = groupCount(follows, (r) => r.did)
  const followCounts = (did) => ({ followers: followers.get(did) || 0, follows: following.get(did) || 0 })

  return { tables, views, handle, followCounts }
}
