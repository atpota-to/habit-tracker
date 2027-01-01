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
} from './rkey.js'
import { measureOfColumn, measureOfTracker, pinOf, toStoredIn, unitIdFor } from './units.js'
import { privateColumnKeys, refusePrivateColumn } from './privacy.js'

const DEFAULT_SERVICE = 'https://bsky.social'
// How many times log reads a day that changes before it is written.
const LOG_TRIES = 3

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

  // Read every record of a collection from the user's repo (paginated). A
  // cursor that comes round would be followed for ever: it ends the read.
  async #listAll(collection) {
    const out = []
    const seen = new Set()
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
      cursor = res?.data?.cursor || undefined
      // By its words: JSON makes an object cursor a new one in every answer.
      if (cursor && seen.has(String(cursor))) throw new Error(`The list of ${collection} records goes in a circle`)
      if (cursor) seen.add(String(cursor))
    } while (cursor)
    return out
  }

  // The entry a number tracker's day holds now, `{ value, cid }`, or null. A
  // 404 that doesn't say the record isn't there may be a server in front of an
  // absent host, so the whole list settles it. Throws when the day couldn't be
  // read.
  async #entryAt(rkey) {
    try {
      const res = await this.agent.com.atproto.repo.getRecord({ repo: this.did, collection: COLLECTIONS.entry, rkey })
      const value = res?.data?.value
      if (!value || typeof value !== 'object') throw new Error('the answer had no record in it')
      return { value, cid: res.data.cid }
    } catch (e) {
      if (e?.error === 'RecordNotFound' || /could not locate record|record not found/i.test(String(e?.message || ''))) return null
      if (e?.status !== 404) throw e
      return (await this.#listAll(COLLECTIONS.entry)).find((r) => r.rkey === rkey) || null
    }
  }

  // Writes a number tracker's day with the note it has: over the version that
  // was read (null: over none), or not at all. One that changed in between is
  // read again.
  async #putKeepingNote(name, rkey, record) {
    for (let tries = 1; ; tries++) {
      const held = await this.#entryAt(rkey).catch((e) => {
        throw new Error(`Couldn't read what "${name}" has for ${record.date}, so nothing was logged (its note would be lost): ${e?.message || e}`)
      })
      if (held?.value.note) record.note = held.value.note
      else delete record.note
      try {
        return await this.agent.com.atproto.repo.putRecord({ repo: this.did, collection: COLLECTIONS.entry, rkey, record, swapRecord: held ? held.cid : null })
      } catch (e) {
        if (e?.error !== 'InvalidSwap' && !/record was at/i.test(String(e?.message || ''))) throw e
        if (tries === LOG_TRIES) throw new Error(`What "${name}" has for ${record.date} kept changing, so nothing was logged. Try again.`)
      }
    }
  }

  // All loggable trackers (number/time/list/dataset), normalized.
  // `includeArchived` off by default. Throws when one of the kinds couldn't be
  // read: without it the list would say its trackers aren't there, and a name
  // could stand for another tracker.
  async listTrackers({ includeArchived = false, kinds = LOGGABLE } = {}) {
    const lists = await Promise.all(
      kinds.map((substrate) =>
        this.#listAll(COLLECTIONS[substrate])
          .then((recs) => recs.map((r) => normalizeTracker(substrate, r)))
          .catch((e) => {
            throw new Error(`Couldn't read your ${substrate} trackers. Try again: ${e?.message || e}`)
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
    // An address says which kind it is, so the others needn't be read.
    const kinds = ref.startsWith('at://') ? LOGGABLE.filter((k) => ref.split('/')[3] === COLLECTIONS[k]) : LOGGABLE
    const trackers = await this.listTrackers({ includeArchived: true, kinds })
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

  // Upsert one number datapoint (deterministic per-day rkey; logging a day
  // again replaces its value and keeps its note unless one is given, as the app
  // does). Number substrate only — time appends via log_session, list
  // via log_note and dataset via log_row (all TID rkeys, no upsert). A tracker
  // that measures (D-24) takes `unit` (any unit of its dimension) and stores the
  // figure converted to the dimension's base unit at its fixed scale; a
  // free-text tracker never converts, so a different unit is refused.
  async log({ tracker: ref, value, date, note, unit }) {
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
    let unitId = null
    if (t.inputMethod === 'toggle') {
      // Yes/no for the day; default to 1 ("mark done"), strictly 1/0-ish.
      const count = value === undefined || value === null ? 1 : Number(value)
      if (!Number.isFinite(count)) throw new Error('Toggle value must be a number (1 = done, 0 = clear).')
      stored = Math.round(count)
    } else {
      if (value === undefined || value === null) throw new Error(`"${t.name}" needs a numeric value to log.`)
      const num = Number(value)
      if (!Number.isFinite(num)) throw new Error('Value must be a number.')
      if (t.measure) {
        unitId = measuredUnit(t.measure, unit, `"${t.name}"`)
        stored = toStoredIn(t.measure, num, unitId)
      } else {
        refuseOtherUnit(t.unit, unit, `"${t.name}"`)
        stored = toStored(num, t.scale)
      }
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
    let res
    if (note) {
      record.note = String(note).slice(0, 3000)
      res = await this.agent.com.atproto.repo.putRecord({ repo: this.did, collection: COLLECTIONS.entry, rkey, record })
    } else res = await this.#putKeepingNote(t.name, rkey, record)
    const uri = res?.data?.uri || `at://${this.did}/${COLLECTIONS.entry}/${rkey}`
    if (t.measure) {
      return {
        tracker: t.name,
        trackerUri: t.uri,
        kind: 'number',
        inputMethod: t.inputMethod || null,
        date: day,
        dimension: t.measure.dimension,
        value: Number(value),
        unit: unitId,
        stored: { value: fromStored(stored, t.measure.scale), unit: t.measure.base },
        ...(record.note ? { note: record.note } : {}),
        uri,
      }
    }
    return {
      tracker: t.name,
      trackerUri: t.uri,
      kind: 'number',
      inputMethod: t.inputMethod || null,
      date: day,
      value: t.inputMethod === 'toggle' ? stored : fromStored(stored, t.scale),
      unit: t.unit || null,
      ...(record.note ? { note: record.note } : {}),
      uri,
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
      // entry `choice` caps: ≤ 100 graphemes AND ≤ 200 bytes. Clamp by code point
      // then, for heavy multibyte input, trim until the UTF-8 byte length fits.
      choice = Array.from(String(category).trim()).slice(0, 100)
      while (Buffer.byteLength(choice.join(''), 'utf8') > 200) choice.pop()
      choice = choice.join('')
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
  // #field's own `scale`. A number column that measures (D-24) takes `unit` and
  // stores the figure in its dimension's base unit at the dimension's scale. A
  // private column (D-26) is refused before anything is written: the app keeps
  // its values in the user's private space, which this server can't write, and
  // a private value never goes into the public entry.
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
    for (const fv of fields) {
      if (!fv || typeof fv.key !== 'string') throw new Error('Each field value needs a string `key`.')
      const def = schema.get(fv.key)
      if (!def) {
        const known = [...schema.keys()].join(', ') || '(none)'
        throw new Error(`Unknown field "${fv.key}" — dataset "${t.name}" has fields: ${known}.`)
      }
      refusePrivateColumn(def, fv.key, t.name)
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
        const measure = measureOfColumn(def)
        if (measure) {
          out.value = toStoredIn(measure, num, measuredUnit(measure, fv.unit, `Field "${fv.key}"`))
        } else {
          if (def.type !== 'toggle') refuseOtherUnit(def.unit, fv.unit, `Field "${fv.key}"`)
          out.value = def.type === 'toggle' ? (num ? 1 : 0) : toStored(num, def.scale)
        }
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
  // vary by substrate: number → unscaled numeric value; time → duration in
  // whole seconds (+ category/startedAt/endedAt); list → 1 (payload is
  // note/title/choice); dataset → per-field row values (unscaled per field).
  // A measured tracker or column reads in its BASE unit (a true figure, "5230 m"),
  // never converted to anyone's system. Entries hold only what the public
  // entry holds: a dataset's private columns (D-26) keep their values in the
  // user's private space, which this server can't read, so they are named in
  // `privateFields` instead.
  async getEntries({ tracker: ref, limit = 30, since }) {
    const t = await this.resolveTracker(ref)
    const all = await this.#listAll(COLLECTIONS.entry)
    const schema = t.kind === 'dataset' ? new Map((t.fields || []).map((f) => [f.key, f])) : null
    const privateFields = t.kind === 'dataset' ? privateColumnKeys(t.fields) : []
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
          // A workout's public route (D-28, P8.6), the encoded polyline as
          // stored (its first and last 500 m already cut off). Only the public
          // repo is read here: a route kept in a private space never is.
          if (v.route && typeof v.route.polyline === 'string') row.route = v.route.polyline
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
      ...(t.measure ? { dimension: t.measure.dimension } : {}),
      ...(privateFields.length ? { privateFields } : {}),
      count: rows.length,
      entries: rows.slice(0, Math.max(1, Math.min(365, limit))),
    }
  }

  // Remove a logged day: every record the tracker has for it, whichever app
  // wrote it (one that doesn't know the deterministic rkey leaves a second
  // beside the app's own). Number substrate only — time/list/dataset entries
  // are TID-keyed, many a day, so there's no day to clear. A list that can't be
  // read deletes nothing.
  async clearDay({ tracker: ref, date }) {
    const t = await this.resolveTracker(ref)
    if (t.kind !== 'number') {
      throw new Error(`"${t.name}" is a ${t.kind} tracker — clear_day only applies to number trackers (time/list/dataset entries are TID-keyed; delete individual entries in the app).`)
    }
    const day = date ?? this.today()
    if (!isValidDate(day)) throw new Error(`Invalid date "${day}" — expected YYYY-MM-DD.`)
    const held = (await this.#listAll(COLLECTIONS.entry)).filter((r) => r.value?.tracker === t.uri && r.value?.date === day)
    for (const rkey of new Set([deterministicEntryRkey(t.uri, day), ...held.map((r) => r.rkey)])) {
      await this.agent.com.atproto.repo.deleteRecord({ repo: this.did, collection: COLLECTIONS.entry, rkey })
    }
    return { tracker: t.name, date: day, cleared: true }
  }
}

// The unit a measured figure was given in, as one of its measure's unit ids;
// refuses a missing or unknown one (the server never guesses a unit).
function measuredUnit(measure, unit, who) {
  const given = unit == null ? '' : String(unit).trim()
  if (!given) {
    throw new Error(`${who} measures ${measure.dimension}: pass unit, one of ${measure.units.join(', ')} (values are stored in ${measure.base}).`)
  }
  const id = unitIdFor(measure, given)
  if (!id) {
    throw new Error(`${who} measures ${measure.dimension}; "${given}" isn't one of its units: ${measure.units.join(', ')}.`)
  }
  return id
}

// A free-text unit never converts: a unit passed that isn't the tracker's or
// column's own (case-insensitive) is refused rather than stored as if it were.
function refuseOtherUnit(own, unit, who) {
  const given = unit == null ? '' : String(unit).trim()
  if (!given) return
  const mine = own == null ? '' : String(own).trim()
  if (mine && mine.toLowerCase() === given.toLowerCase()) return
  throw new Error(mine ? `${who} takes values in ${mine}; it doesn't convert units.` : `${who} has no unit; it doesn't convert units.`)
}

// Unscale one dataset field value for display, using the tracker's #field
// schema. text/choice pass through; numeric values are divided by the field's
// scale (toggle/rating scale default 0 → unchanged). A measured column's value
// reads in its base unit at the dimension's scale, and names that unit.
function unscaleFieldValue(fv, schema) {
  const out = { key: fv.key }
  if (fv.text !== undefined) out.text = fv.text
  if (fv.choice !== undefined) out.choice = fv.choice
  if (fv.value !== undefined) {
    const def = schema?.get(fv.key)
    const measure = measureOfColumn(def)
    out.value = fromStored(fv.value, measure ? measure.scale : def?.scale || 0)
    if (measure) out.unit = measure.base
  }
  return out
}

// Normalize a raw tracker record into a flat shape used by the tools. `kind`
// carries the substrate ('number' | 'time' | 'list' | 'dataset'). A number
// tracker that measures (D-24) carries its `measure` (null for free text), its
// `dimension` and the owner's pin `unitOverride`; its `unit`/`scale` are the
// dimension's base and scale, whatever the record says (as the app reads it).
// A dataset carries its `entryMode` when the record names one, and a workout
// (D-28: `entryMode` workout) its `sport`; neither key is there otherwise.
function normalizeTracker(substrate, r) {
  const v = r.value || {}
  const measure = substrate === 'number' ? measureOfTracker(v) : null
  return {
    kind: substrate,
    uri: r.uri,
    rkey: r.rkey,
    name: v.name || '(unnamed)',
    inputMethod: v.inputMethod || (substrate === 'dataset' ? 'form' : substrate === 'time' ? 'clock' : null),
    // A dataset's entry mode and a workout's sport (D-28), when the record says.
    entryMode: (substrate === 'dataset' && typeof v.entryMode === 'string' && v.entryMode) || undefined,
    sport: (substrate === 'dataset' && v.entryMode === 'workout' && typeof v.sport === 'string' && v.sport.trim()) || undefined,
    unit: measure ? measure.base : v.unit || null,
    scale: measure ? measure.scale : v.scale || 0,
    measure,
    dimension: measure ? measure.dimension : undefined,
    unitOverride: pinOf(measure, v.unitOverride) || undefined,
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
