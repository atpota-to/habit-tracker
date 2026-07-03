// Thin wrapper over an authenticated AtpAgent that speaks the tracker data
// model. Every write goes to the user's own repo via com.atproto.repo.*, using
// the same deterministic rkeys / scaling as the web app.

import { AtpAgent } from '@atproto/api'
import {
  COLLECTIONS,
  LOGGABLE,
  deterministicEntryRkey,
  generateTid,
  toStored,
  fromStored,
  todayInTz,
  isValidDate,
} from './rkey.js'

const DEFAULT_SERVICE = 'https://bsky.social'

export class TrackerRepo {
  constructor(agent, did, { timezone = 'UTC' } = {}) {
    this.agent = agent
    this.did = did
    this.timezone = timezone
  }

  // Authenticate with an app password (never the account's main password).
  static async login({ service, identifier, password, timezone } = {}) {
    if (!identifier || !password) {
      throw new Error('Missing credentials: identifier and app password are required')
    }
    const agent = new AtpAgent({ service: service || DEFAULT_SERVICE })
    await agent.login({ identifier, password })
    const did = agent.session?.did
    if (!did) throw new Error('Login succeeded but no DID was returned')
    return new TrackerRepo(agent, did, { timezone })
  }

  whoami() {
    return { did: this.did, handle: this.agent.session?.handle || null }
  }

  today() {
    return todayInTz(this.timezone)
  }

  // Read every record of a collection from the user's repo (paginated).
  async #listAll(collection) {
    const out = []
    let cursor
    do {
      const res = await this.agent.com.atproto.repo.listRecords({
        repo: this.did,
        collection,
        limit: 100,
        cursor,
      })
      for (const r of res?.data?.records || []) {
        out.push({ uri: r.uri, cid: r.cid, rkey: r.uri.split('/').pop(), value: r.value })
      }
      cursor = res?.data?.cursor
    } while (cursor)
    return out
  }

  // All loggable trackers (number/list/dataset), normalized. `includeArchived`
  // off by default.
  async listTrackers({ includeArchived = false } = {}) {
    const lists = await Promise.all(
      LOGGABLE.map((substrate) =>
        this.#listAll(COLLECTIONS[substrate])
          .then((recs) => recs.map((r) => normalizeTracker(substrate, r)))
          .catch(() => []),
      ),
    )
    let trackers = lists.flat()
    if (!includeArchived) trackers = trackers.filter((t) => !t.archived)
    return trackers.sort((a, b) => a.name.localeCompare(b.name))
  }

  // Resolve a tracker by AT-URI or by (case-insensitive) name.
  async resolveTracker(ref) {
    if (!ref || typeof ref !== 'string') throw new Error('A tracker (name or AT-URI) is required')
    const trackers = await this.listTrackers({ includeArchived: true })
    if (ref.startsWith('at://')) {
      const hit = trackers.find((t) => t.uri === ref)
      if (!hit) throw new Error(`No tracker found with URI ${ref}`)
      return hit
    }
    const norm = ref.trim().toLowerCase()
    const matches = trackers.filter((t) => t.name.toLowerCase() === norm)
    if (matches.length === 1) return matches[0]
    if (matches.length > 1) {
      throw new Error(
        `"${ref}" matches ${matches.length} trackers — pass the exact AT-URI instead: ` +
          matches.map((m) => m.uri).join(', '),
      )
    }
    // Fall back to a fuzzy contains match for convenience.
    const fuzzy = trackers.filter((t) => t.name.toLowerCase().includes(norm))
    if (fuzzy.length === 1) return fuzzy[0]
    if (fuzzy.length > 1) {
      throw new Error(
        `"${ref}" is ambiguous — did you mean: ${fuzzy.map((m) => `${m.name} (${m.uri})`).join('; ')}?`,
      )
    }
    throw new Error(`No tracker named "${ref}". Use list_trackers to see available trackers.`)
  }

  // Upsert one number datapoint (deterministic per-day rkey; re-logging a day
  // overwrites it). Number substrate only — list appends via log_note and
  // dataset via log_row (both TID rkeys, no upsert).
  async log({ tracker: ref, value, date, note }) {
    const t = await this.resolveTracker(ref)
    if (t.kind !== 'number') {
      const how = t.kind === 'list' ? 'log_note' : 'log_row'
      throw new Error(`"${t.name}" is a ${t.kind} tracker — use ${how} to append an entry; log is for number trackers.`)
    }
    if (t.archived) throw new Error(`"${t.name}" is archived; unarchive it in the app before logging.`)
    if (t.connected) {
      throw new Error(
        `"${t.name}" auto-tracks from ${t.connection?.collection}; its entries are managed by the app and can't be logged manually.`,
      )
    }
    const day = date ?? this.today()
    if (!isValidDate(day)) throw new Error(`Invalid date "${day}" — expected YYYY-MM-DD.`)

    let stored
    if (t.inputMethod === 'toggle') {
      // Yes/no for the day; default to 1 ("mark done"), strictly 1/0-ish.
      const count = value === undefined || value === null ? 1 : Number(value)
      if (!Number.isFinite(count)) throw new Error('Toggle value must be a number (1 = done, 0 = clear).')
      stored = Math.round(count)
    } else {
      if (value === undefined || value === null) throw new Error(`"${t.name}" needs a numeric value to log.`)
      const num = Number(value)
      if (!Number.isFinite(num)) throw new Error('Value must be a number.')
      stored = toStored(num, t.scale)
    }

    const rkey = deterministicEntryRkey(t.uri, day)
    const record = {
      $type: COLLECTIONS.entry,
      tracker: t.uri,
      trackerKind: 'number',
      date: day,
      value: stored,
      visibility: t.visibility || 'unlisted',
      createdAt: new Date().toISOString(),
    }
    if (note) record.note = String(note).slice(0, 3000)

    const res = await this.agent.com.atproto.repo.putRecord({
      repo: this.did,
      collection: COLLECTIONS.entry,
      rkey,
      record,
    })
    return {
      tracker: t.name,
      trackerUri: t.uri,
      kind: 'number',
      inputMethod: t.inputMethod || null,
      date: day,
      value: t.inputMethod === 'toggle' ? stored : fromStored(stored, t.scale),
      unit: t.unit || null,
      uri: res?.data?.uri || `at://${this.did}/${COLLECTIONS.entry}/${rkey}`,
    }
  }

  // Append one list entry (a text "page"). List trackers use a TID rkey
  // (time-sortable; many entries per day are expected) — NEVER the
  // deterministic per-day rkey — so every note creates a new record instead of
  // upserting. `value` is always 1 (count/streak aggregation stays uniform);
  // the payload lives in `note`.
  async logNote({ tracker: ref, text, title, date }) {
    const t = await this.resolveTracker(ref)
    if (t.kind !== 'list') {
      throw new Error(`"${t.name}" is a ${t.kind} tracker — log_note appends text entries to list trackers.`)
    }
    if (t.archived) throw new Error(`"${t.name}" is archived; unarchive it in the app before logging.`)
    const body = typeof text === 'string' ? text.trim() : ''
    if (!body) throw new Error('A list entry needs text.')
    const day = date ?? this.today()
    if (!isValidDate(day)) throw new Error(`Invalid date "${day}" — expected YYYY-MM-DD.`)

    const rkey = generateTid()
    const record = {
      $type: COLLECTIONS.entry,
      tracker: t.uri,
      trackerKind: 'list',
      date: day,
      value: 1,
      note: body.slice(0, 3000),
      visibility: t.visibility || 'unlisted',
      createdAt: new Date().toISOString(),
    }
    if (title) record.title = String(title).slice(0, 200)

    const res = await this.agent.com.atproto.repo.putRecord({
      repo: this.did,
      collection: COLLECTIONS.entry,
      rkey,
      record,
    })
    return {
      tracker: t.name,
      trackerUri: t.uri,
      kind: 'list',
      date: day,
      ...(record.title ? { title: record.title } : {}),
      note: record.note,
      uri: res?.data?.uri || `at://${this.did}/${COLLECTIONS.entry}/${rkey}`,
    }
  }

  // Append one structured (dataset) row. Dataset entries use a TID rkey (many
  // rows per day) and carry per-field values in `fields`; `value` is OMITTED
  // (there is no single value — a dataset value:1 would corrupt SUM-based
  // leaderboards/leveling). Each field's numeric value is scaled by that
  // #field's own `scale`.
  async logRow({ tracker: ref, fields, date, note }) {
    const t = await this.resolveTracker(ref)
    if (t.kind !== 'dataset') {
      const how = t.kind === 'list' ? 'log_note' : 'log'
      throw new Error(`"${t.name}" is a ${t.kind} tracker — use ${how}; log_row appends a structured row to dataset trackers.`)
    }
    if (t.archived) throw new Error(`"${t.name}" is archived; unarchive it in the app before logging.`)
    if (!Array.isArray(fields) || fields.length === 0) {
      throw new Error('A dataset row needs at least one field value.')
    }
    const day = date ?? this.today()
    if (!isValidDate(day)) throw new Error(`Invalid date "${day}" — expected YYYY-MM-DD.`)

    const schema = new Map((t.fields || []).map((f) => [f.key, f]))
    const rowFields = []
    for (const fv of fields) {
      if (!fv || typeof fv.key !== 'string') throw new Error('Each field value needs a string `key`.')
      const def = schema.get(fv.key)
      if (!def) {
        const known = [...schema.keys()].join(', ') || '(none)'
        throw new Error(`Unknown field "${fv.key}" — dataset "${t.name}" has fields: ${known}.`)
      }
      const out = { key: fv.key }
      if (def.type === 'text') {
        if (fv.text === undefined || fv.text === null) throw new Error(`Field "${fv.key}" is text — provide \`text\`.`)
        out.text = String(fv.text).slice(0, 30000)
      } else if (def.type === 'choice') {
        if (fv.choice === undefined || fv.choice === null) throw new Error(`Field "${fv.key}" is choice — provide \`choice\`.`)
        out.choice = String(fv.choice).slice(0, 200)
      } else {
        // number | rating | duration | toggle -> scaled integer value.
        if (fv.value === undefined || fv.value === null) {
          throw new Error(`Field "${fv.key}" (${def.type}) needs a numeric \`value\`.`)
        }
        const num = Number(fv.value)
        if (!Number.isFinite(num)) throw new Error(`Field "${fv.key}" value must be a number.`)
        out.value = def.type === 'toggle' ? (num ? 1 : 0) : toStored(num, def.scale)
      }
      rowFields.push(out)
    }

    const rkey = generateTid()
    const record = {
      $type: COLLECTIONS.entry,
      tracker: t.uri,
      trackerKind: 'dataset',
      date: day,
      fields: rowFields,
      visibility: t.visibility || 'unlisted',
      createdAt: new Date().toISOString(),
    }
    // NOTE: `value` intentionally omitted for dataset rows (R15).
    if (note) record.note = String(note).slice(0, 3000)

    const res = await this.agent.com.atproto.repo.putRecord({
      repo: this.did,
      collection: COLLECTIONS.entry,
      rkey,
      record,
    })
    return {
      tracker: t.name,
      trackerUri: t.uri,
      kind: 'dataset',
      date: day,
      fields: rowFields.map((fv) => unscaleFieldValue(fv, schema)),
      ...(record.note ? { note: record.note } : {}),
      uri: res?.data?.uri || `at://${this.did}/${COLLECTIONS.entry}/${rkey}`,
    }
  }

  // Recent datapoints for one tracker, unscaled, newest first. Value semantics
  // vary by substrate: number → unscaled numeric value; list → 1 (payload is
  // note/title/choice); dataset → per-field row values (unscaled per field).
  async getEntries({ tracker: ref, limit = 30, since }) {
    const t = await this.resolveTracker(ref)
    const all = await this.#listAll(COLLECTIONS.entry)
    const schema = t.kind === 'dataset' ? new Map((t.fields || []).map((f) => [f.key, f])) : null
    let rows = all
      .filter((r) => r.value?.tracker === t.uri)
      .map((r) => {
        const v = r.value || {}
        const row = {
          date: v.date,
          title: v.title || undefined,
          note: v.note || undefined,
          auto: v.auto || undefined,
        }
        if (t.kind === 'number') {
          row.value = fromStored(v.value ?? 0, t.scale)
        } else if (t.kind === 'list') {
          row.value = v.value ?? 1
          if (v.choice) row.choice = v.choice
        } else if (t.kind === 'dataset') {
          row.fields = Array.isArray(v.fields) ? v.fields.map((fv) => unscaleFieldValue(fv, schema)) : []
        }
        return row
      })
    if (since && isValidDate(since)) rows = rows.filter((r) => r.date >= since)
    rows.sort((a, b) => String(b.date).localeCompare(String(a.date)))
    return {
      tracker: t.name,
      trackerUri: t.uri,
      kind: t.kind,
      inputMethod: t.inputMethod || null,
      unit: t.unit || null,
      count: rows.length,
      entries: rows.slice(0, Math.max(1, Math.min(365, limit))),
    }
  }

  // Remove a logged day (recomputes the deterministic rkey). Number substrate
  // only — list/dataset entries are TID-keyed, so there's no per-day record to
  // clear.
  async clearDay({ tracker: ref, date }) {
    const t = await this.resolveTracker(ref)
    if (t.kind !== 'number') {
      throw new Error(`"${t.name}" is a ${t.kind} tracker — clear_day only applies to number trackers (list/dataset entries are TID-keyed; delete individual entries in the app).`)
    }
    const day = date ?? this.today()
    if (!isValidDate(day)) throw new Error(`Invalid date "${day}" — expected YYYY-MM-DD.`)
    const rkey = deterministicEntryRkey(t.uri, day)
    await this.agent.com.atproto.repo.deleteRecord({ repo: this.did, collection: COLLECTIONS.entry, rkey })
    return { tracker: t.name, date: day, cleared: true }
  }
}

// Unscale one dataset field value for display, using the tracker's #field
// schema. text/choice pass through; numeric values are divided by the field's
// scale (toggle/rating scale default 0 → unchanged).
function unscaleFieldValue(fv, schema) {
  const out = { key: fv.key }
  if (fv.text !== undefined) out.text = fv.text
  if (fv.choice !== undefined) out.choice = fv.choice
  if (fv.value !== undefined) {
    const def = schema?.get(fv.key)
    out.value = fromStored(fv.value, def?.scale || 0)
  }
  return out
}

// Normalize a raw tracker record into a flat shape used by the tools. `kind`
// carries the substrate ('number' | 'list' | 'dataset').
function normalizeTracker(substrate, r) {
  const v = r.value || {}
  return {
    kind: substrate,
    uri: r.uri,
    rkey: r.rkey,
    name: v.name || '(unnamed)',
    inputMethod: v.inputMethod || (substrate === 'dataset' ? 'form' : null),
    unit: v.unit || null,
    scale: v.scale || 0,
    rating: v.rating || undefined,
    goal: v.goal || undefined,
    fields: v.fields || undefined,
    rollups: v.rollups || undefined,
    vocabulary: v.vocabulary || undefined,
    visibility: v.visibility || 'unlisted',
    archived: Boolean(v.archivedAt),
    connected: Boolean(v.connection),
    connection: v.connection || undefined,
    description: v.description || undefined,
  }
}
