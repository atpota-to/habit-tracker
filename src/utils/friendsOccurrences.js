// Someone else's check-in occurrences, for their Friends cards (D11, DD5:
// "Evening check-in · 20:12"; spec §5 FeedCard; data-map §3.15).
//
// PURE. The AppView doesn't index check-in occurrences (D-2: the consumer
// ignores them), so the card's check-in comes from the author's own PDS:
// their check-ins singleton (`to.atpota.tracker.checkins`, the names) and
// their occurrence records (`to.atpota.tracker.checkin`, rkey
// `<checkinId>-<YYYY-MM-DD>-<n>`), both public records (D-1, D-2). This file
// plans those reads and reads their answers; hooks/useFriendsOccurrences does
// the fetching and utils/friendsFeed.js#occurrenceIndex the matching.
//
// A PDS lists a collection by rkey, newest (highest) first, and its cursor is
// an rkey: a page that starts at `<id>-<day after the newest card>` and runs
// down holds that check-in's latest occurrences, one id at a time (a plain
// listing would page through one check-in's whole history before reaching the
// next id).

import { isValidCheckinId, parseOccurrenceRkey } from './checkin.js'

const pad2 = (n) => String(n).padStart(2, '0')
const DAY_RE = /^\d{4}-\d{2}-\d{2}$/

/** A local 'YYYY-MM-DD' for an ms time. */
export function localDay(ms) {
  const d = new Date(ms)
  return `${d.getFullYear()}-${pad2(d.getMonth() + 1)}-${pad2(d.getDate())}`
}

/** The day after 'YYYY-MM-DD' (calendar arithmetic, no time zone drift). */
export function dayAfter(day) {
  if (!DAY_RE.test(String(day || ''))) return ''
  const [y, m, d] = day.split('-').map(Number)
  const next = new Date(Date.UTC(y, m - 1, d + 1))
  return `${next.getUTCFullYear()}-${pad2(next.getUTCMonth() + 1)}-${pad2(next.getUTCDate())}`
}

/** The listing cursor that starts a check-in's occurrences at `latest` and runs back. */
export function occurrenceCursor(id, latest) {
  const after = dayAfter(latest)
  return id && after ? `${id}-${after}` : ''
}

/** Is `rkey` one of check-in `id`'s occurrences (not another id that starts the same, "mood-sample")? */
export function isOccurrenceOf(rkey, id) {
  return !!id && parseOccurrenceRkey(rkey)?.id === id
}

/** The check-in ids a check-ins singleton names (at most `max`, valid ids only). */
export function checkinIds(config, max = 8) {
  const list = config?.value?.checkins || config?.checkins || []
  const ids = []
  for (const c of Array.isArray(list) ? list : []) {
    const id = typeof c?.id === 'string' ? c.id.trim() : ''
    if (isValidCheckinId(id) && !ids.includes(id)) ids.push(id)
    if (ids.length >= max) break
  }
  return ids
}

/**
 * Which authors need their occurrences read, and up to which day: a Map of
 * DID → the newest local day among their items (`items` are feed items;
 * the viewer's own come from the store, so they're left out, as are items
 * without an author or a time).
 */
export function authorsToRead(items = [], { viewerDid = null, timeOf = null } = {}) {
  const out = new Map()
  for (const it of items || []) {
    const did = it?.actorDid
    if (!did || did === viewerDid) continue
    const t = timeOf ? timeOf(it) : Date.parse(it?.createdAt || '')
    const day = DAY_RE.test(String(it?.date || '')) ? it.date : Number.isFinite(t) ? localDay(t) : ''
    if (!day) continue
    const prev = out.get(did)
    if (!prev || day > prev) out.set(did, day)
  }
  return out
}

/** A listing page's records that belong to check-in `id` (the page can run on into the next id down). */
export function pageFor(id, records = []) {
  return (records || []).filter((r) => isOccurrenceOf(String(r?.uri || '').split('/').pop(), id))
}
