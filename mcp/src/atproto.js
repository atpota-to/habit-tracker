// Thin wrapper over an authenticated AtpAgent that speaks the tracker data
// model. Every write goes to the user's own repo via com.atproto.repo.*, using
// the same deterministic rkeys / scaling as the web app.

import { AtpAgent } from '@atproto/api'
import {
  COLLECTIONS,
  LOGGABLE_KINDS,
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

  // All loggable trackers, normalized. `includeArchived` off by default.
  async listTrackers({ includeArchived = false } = {}) {
    const lists = await Promise.all(
      LOGGABLE_KINDS.map((kind) =>
        this.#listAll(COLLECTIONS[kind])
          .then((recs) => recs.map((r) => normalizeTracker(kind, r)))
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

  // Upsert one datapoint. `value` is a real number; habits default to 1.
  // Numeric kinds only — logbooks append pages via logNote (TID rkey, no upsert).
  async log({ tracker: ref, value, date, note }) {
    const t = await this.resolveTracker(ref)
    if (t.kind === 'logbook') {
      throw new Error(`"${t.name}" is a logbook — use log_note to append a text entry; log is for numeric trackers.`)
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
    if (t.kind === 'habit') {
      // Completion count for the day; default to 1 ("mark done").
      const count = value === undefined || value === null ? 1 : Number(value)
      if (!Number.isFinite(count)) throw new Error('Habit value must be a number (completion count).')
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
      trackerKind: t.kind,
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
      kind: t.kind,
      date: day,
      value: t.kind === 'habit' ? stored : fromStored(stored, t.scale),
      unit: t.unit || null,
      uri: res?.data?.uri || `at://${this.did}/${COLLECTIONS.entry}/${rkey}`,
    }
  }

  // Append one logbook page. Logbooks use a TID rkey (time-sortable; many
  // entries per day are expected) — NEVER the deterministic per-day rkey — so
  // every note creates a new record instead of upserting. `value` is always 1
  // (count/streak aggregation stays uniform); the payload lives in `note`.
  async logNote({ tracker: ref, text, title, date }) {
    const t = await this.resolveTracker(ref)
    if (t.kind !== 'logbook') {
      throw new Error(`"${t.name}" is a ${t.kind} — use log for numeric datapoints; log_note is for logbooks.`)
    }
    if (t.archived) throw new Error(`"${t.name}" is archived; unarchive it in the app before logging.`)
    const body = typeof text === 'string' ? text.trim() : ''
    if (!body) throw new Error('A logbook entry needs text.')
    const day = date ?? this.today()
    if (!isValidDate(day)) throw new Error(`Invalid date "${day}" — expected YYYY-MM-DD.`)

    const rkey = generateTid()
    const record = {
      $type: COLLECTIONS.entry,
      tracker: t.uri,
      trackerKind: 'logbook',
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
      kind: 'logbook',
      date: day,
      ...(record.title ? { title: record.title } : {}),
      note: record.note,
      uri: res?.data?.uri || `at://${this.did}/${COLLECTIONS.entry}/${rkey}`,
    }
  }

  // Recent datapoints for one tracker, unscaled, newest first.
  async getEntries({ tracker: ref, limit = 30, since }) {
    const t = await this.resolveTracker(ref)
    const all = await this.#listAll(COLLECTIONS.entry)
    let rows = all
      .filter((r) => r.value?.tracker === t.uri)
      .map((r) => ({
        date: r.value?.date,
        value: t.kind === 'habit' || t.kind === 'logbook' ? r.value?.value : fromStored(r.value?.value ?? 0, t.scale),
        title: r.value?.title || undefined,
        note: r.value?.note || undefined,
        auto: r.value?.auto || undefined,
      }))
    if (since && isValidDate(since)) rows = rows.filter((r) => r.date >= since)
    rows.sort((a, b) => String(b.date).localeCompare(String(a.date)))
    return {
      tracker: t.name,
      trackerUri: t.uri,
      kind: t.kind,
      unit: t.unit || null,
      count: rows.length,
      entries: rows.slice(0, Math.max(1, Math.min(365, limit))),
    }
  }

  // Remove a logged day (recomputes the deterministic rkey). Numeric kinds only
  // — logbook entries are TID-keyed, so there's no per-day record to clear.
  async clearDay({ tracker: ref, date }) {
    const t = await this.resolveTracker(ref)
    if (t.kind === 'logbook') {
      throw new Error(`"${t.name}" is a logbook — its entries aren't day-keyed; delete individual pages in the app.`)
    }
    const day = date ?? this.today()
    if (!isValidDate(day)) throw new Error(`Invalid date "${day}" — expected YYYY-MM-DD.`)
    const rkey = deterministicEntryRkey(t.uri, day)
    await this.agent.com.atproto.repo.deleteRecord({ repo: this.did, collection: COLLECTIONS.entry, rkey })
    return { tracker: t.name, date: day, cleared: true }
  }
}

// Normalize a raw tracker record into a flat shape used by the tools.
function normalizeTracker(kind, r) {
  const v = r.value || {}
  return {
    kind,
    uri: r.uri,
    rkey: r.rkey,
    name: v.name || '(unnamed)',
    unit: v.unit || null,
    scale: v.scale || 0,
    visibility: v.visibility || 'unlisted',
    polarity: v.polarity || undefined, // habit
    direction: v.direction || undefined, // target
    aggregation: v.aggregation || undefined, // target
    archived: Boolean(v.archivedAt),
    connected: Boolean(v.connection),
    connection: v.connection || undefined,
    description: v.description || undefined,
  }
}
