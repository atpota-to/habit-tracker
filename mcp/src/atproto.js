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
  dayInTz,
  todayInTz,
  isValidDate,
  clampText,
  ENTRY_LIMITS,
} from './rkey.js'
import { ServiceNotAllowed } from './netguard.js'

const DEFAULT_SERVICE = 'https://bsky.social'

export class TrackerRepo {
  constructor(agent, did, { timezone = 'UTC' } = {}) {
    this.agent = agent
    this.did = did
    this.timezone = timezone
  }

  // Authenticate with an app password (never the account's main password).
  // `fetch` replaces the agent's fetch; the hosted server passes one that
  // checks every address it is sent to (netguard.js).
  static async login({ service, identifier, password, timezone, fetch } = {}) {
    if (!identifier || !password) {
      throw new Error('Missing credentials: identifier and app password are required')
    }
    const agent = new AtpAgent({ service: service || DEFAULT_SERVICE, ...(fetch ? { fetch } : {}) })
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

  // All loggable trackers (number/time/list/dataset), normalized.
  // `includeArchived` off by default.
  async listTrackers({ includeArchived = false } = {}) {
    const lists = await Promise.all(
      LOGGABLE.map((substrate) =>
        this.#listAll(COLLECTIONS[substrate])
          .then((recs) => recs.map((r) => normalizeTracker(substrate, r)))
          .catch((e) => {
            // A request the hosted server's guard refused is an answer to
            // pass on, not an empty collection.
            if (e instanceof ServiceNotAllowed || e?.cause instanceof ServiceNotAllowed) throw e.cause ?? e
            return []
          }),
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
  // overwrites it). Number substrate only — time appends via log_session, list
  // via log_note and dataset via log_row (all TID rkeys, no upsert).
  async log({ tracker: ref, value, date, note }) {
    const t = await this.resolveTracker(ref)
    if (t.kind !== 'number') {
      const how = t.kind === 'time' ? 'log_session' : t.kind === 'list' ? 'log_note' : 'log_row'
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
    if (note) record.note = clampText(note, ENTRY_LIMITS.note)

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

  // Append one time session (a start/stop clock interval). Time trackers use a
  // TID rkey (many sessions per day) — NEVER the deterministic per-day rkey.
  // `value` is the duration in WHOLE SECONDS (scale 0): derived from
  // endedAt−startedAt when both are given, else minutes×60 (one of the two is
  // required; minutes-only sessions end "now"). `choice` carries the category
  // label, validated against the tracker's `categories` when it defines any. A
  // session crossing midnight belongs wholly to startedAt's local day.
  async logSession({ tracker: ref, minutes, startedAt, endedAt, category, note, date }) {
    const t = await this.resolveTracker(ref)
    if (t.kind !== 'time') {
      const how = t.kind === 'number' ? 'log' : t.kind === 'list' ? 'log_note' : 'log_row'
      throw new Error(`"${t.name}" is a ${t.kind} tracker — use ${how}; log_session appends a timed session to time trackers.`)
    }
    if (t.archived) throw new Error(`"${t.name}" is archived; unarchive it in the app before logging.`)

    let start
    let end
    let seconds
    if (startedAt && endedAt) {
      start = new Date(startedAt)
      end = new Date(endedAt)
      if (Number.isNaN(start.getTime())) throw new Error(`Invalid startedAt "${startedAt}" — expected an ISO-8601 datetime.`)
      if (Number.isNaN(end.getTime())) throw new Error(`Invalid endedAt "${endedAt}" — expected an ISO-8601 datetime.`)
      seconds = Math.round((end.getTime() - start.getTime()) / 1000)
      if (seconds <= 0) throw new Error('endedAt must be after startedAt.')
    } else if (minutes !== undefined && minutes !== null) {
      const num = Number(minutes)
      if (!Number.isFinite(num) || num <= 0) throw new Error('minutes must be a positive number.')
      seconds = Math.round(num * 60)
      if (startedAt) {
        start = new Date(startedAt)
        if (Number.isNaN(start.getTime())) throw new Error(`Invalid startedAt "${startedAt}" — expected an ISO-8601 datetime.`)
        end = new Date(start.getTime() + seconds * 1000)
      } else {
        end = new Date()
        start = new Date(end.getTime() - seconds * 1000)
      }
    } else {
      throw new Error('A session needs a duration — provide either minutes, or both startedAt and endedAt (ISO datetimes).')
    }

    let choice
    if (category !== undefined && category !== null && String(category).trim()) {
      // entry `choice` caps: at most 100 graphemes AND 200 bytes.
      choice = clampText(String(category).trim(), ENTRY_LIMITS.choice)
      const cats = Array.isArray(t.categories) ? t.categories : []
      if (cats.length > 0 && !cats.includes(choice)) {
        throw new Error(`Unknown category "${choice}" — "${t.name}" has categories: ${cats.join(', ')}.`)
      }
    }

    // A session belongs wholly to startedAt's LOCAL day (no midnight splitting).
    const day = date ?? dayInTz(start, this.timezone)
    if (!isValidDate(day)) throw new Error(`Invalid date "${day}" — expected YYYY-MM-DD.`)

    const rkey = generateTid()
    const record = {
      $type: COLLECTIONS.entry,
      tracker: t.uri,
      trackerKind: 'time',
      date: day,
      value: seconds,
      startedAt: start.toISOString(),
      endedAt: end.toISOString(),
      visibility: t.visibility || 'unlisted',
      createdAt: new Date().toISOString(),
    }
    if (choice) record.choice = choice
    if (note) record.note = clampText(note, ENTRY_LIMITS.note)

    const res = await this.agent.com.atproto.repo.putRecord({
      repo: this.did,
      collection: COLLECTIONS.entry,
      rkey,
      record,
    })
    return {
      tracker: t.name,
      trackerUri: t.uri,
      kind: 'time',
      date: day,
      seconds,
      startedAt: record.startedAt,
      endedAt: record.endedAt,
      ...(choice ? { category: choice } : {}),
      ...(record.note ? { note: record.note } : {}),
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
      const how = t.kind === 'number' ? 'log' : t.kind === 'time' ? 'log_session' : 'log_row'
      throw new Error(`"${t.name}" is a ${t.kind} tracker — use ${how}; log_note appends text entries to list trackers.`)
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
      note: clampText(body, ENTRY_LIMITS.note),
      visibility: t.visibility || 'unlisted',
      createdAt: new Date().toISOString(),
    }
    if (title) record.title = clampText(title, ENTRY_LIMITS.title)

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
      const how = t.kind === 'time' ? 'log_session' : t.kind === 'list' ? 'log_note' : 'log'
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
    const seen = new Set()
    for (const fv of fields) {
      if (!fv || typeof fv.key !== 'string') throw new Error('Each field value needs a string `key`.')
      const def = schema.get(fv.key)
      if (!def) {
        const known = [...schema.keys()].join(', ') || '(none)'
        throw new Error(`Unknown field "${fv.key}" — dataset "${t.name}" has fields: ${known}.`)
      }
      if (seen.has(fv.key)) throw new Error(`Field "${fv.key}" is given twice; send one value per field.`)
      seen.add(fv.key)
      const out = { key: fv.key }
      if (def.type === 'text') {
        if (fv.text === undefined || fv.text === null) throw new Error(`Field "${fv.key}" is text — provide \`text\`.`)
        // Like the app's form, blank text is no answer: the field is left out.
        const text = clampText(String(fv.text).trim(), ENTRY_LIMITS.text)
        if (!text) continue
        out.text = text
      } else if (def.type === 'choice') {
        if (fv.choice === undefined || fv.choice === null) throw new Error(`Field "${fv.key}" is choice — provide \`choice\`.`)
        const choice = clampText(String(fv.choice).trim(), ENTRY_LIMITS.choice)
        if (!choice) continue
        const vocab = Array.isArray(def.vocabulary) ? def.vocabulary : []
        if (vocab.length > 0 && !vocab.includes(choice)) {
          throw new Error(`"${choice}" isn't a choice for "${fv.key}"; "${t.name}" offers: ${vocab.join(', ')}.`)
        }
        out.choice = choice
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
    // The app's form refuses a row that leaves a required field empty
    // (src/utils/dataset.js#missingRequired); a yes/no always has an answer.
    const written = new Set(rowFields.map((fv) => fv.key))
    const missing = (t.fields || []).filter((f) => f.required && f.type !== 'toggle' && !written.has(f.key))
    if (missing.length > 0) {
      throw new Error(`"${t.name}" needs ${missing.map((f) => `"${f.key}"`).join(', ')} on every row.`)
    }
    if (rowFields.length === 0) throw new Error('A dataset row needs at least one field value.')
    // The app's form saves every yes/no, 0 when it is left unticked
    // (src/utils/dataset.js#draftToFields), so a row's averages count it the
    // same whichever way it was logged.
    for (const f of t.fields || []) {
      if (f.type === 'toggle' && !written.has(f.key)) rowFields.push({ key: f.key, value: 0 })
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
    if (note) record.note = clampText(note, ENTRY_LIMITS.note)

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
  // vary by substrate: number → unscaled numeric value; time → duration in
  // whole seconds (+ category/startedAt/endedAt); list → 1 (payload is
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
        } else if (t.kind === 'time') {
          // Whole seconds at scale 0 — no unscaling needed.
          row.value = v.value ?? 0
          if (v.choice) row.category = v.choice
          if (v.startedAt) row.startedAt = v.startedAt
          if (v.endedAt) row.endedAt = v.endedAt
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
  // only — time/list/dataset entries are TID-keyed, so there's no per-day
  // record to clear.
  async clearDay({ tracker: ref, date }) {
    const t = await this.resolveTracker(ref)
    if (t.kind !== 'number') {
      throw new Error(`"${t.name}" is a ${t.kind} tracker — clear_day only applies to number trackers (time/list/dataset entries are TID-keyed; delete individual entries in the app).`)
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
// carries the substrate ('number' | 'time' | 'list' | 'dataset').
function normalizeTracker(substrate, r) {
  const v = r.value || {}
  return {
    kind: substrate,
    uri: r.uri,
    rkey: r.rkey,
    name: v.name || '(unnamed)',
    inputMethod: v.inputMethod || (substrate === 'dataset' ? 'form' : substrate === 'time' ? 'clock' : null),
    unit: v.unit || null,
    scale: v.scale || 0,
    rating: v.rating || undefined,
    goal: v.goal || undefined,
    fields: v.fields || undefined,
    rollups: v.rollups || undefined,
    vocabulary: v.vocabulary || undefined,
    categories: v.categories || undefined,
    visibility: v.visibility || 'unlisted',
    archived: Boolean(v.archivedAt),
    connected: Boolean(v.connection),
    connection: v.connection || undefined,
    description: v.description || undefined,
  }
}
