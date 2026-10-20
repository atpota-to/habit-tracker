// "Let it go" (D1b), pure: last night's unfinished occurrences this device
// chose not to catch up on, as keys '<checkinId>|<YYYY-MM-DD>|<n>' (kept in
// state/checkinDevice.js). Home (utils/homeModel.js#homeCheckins), the
// sidebar's next check-in (hooks/useNextCheckin.js) and the check-in route
// (hooks/useCheckinFlow.js, which hands resolveOccurrence `letGoContext`'s
// records and Later) rank occurrences over `withLetGo(records, keys, now)`,
// so a let-go catch-up stops competing everywhere at once: Start opens
// tonight's occurrence, not last night's. Streaks always read the real records.
import { occurrenceRkey, readOccurrence } from './checkin.js'

/** The key for one occurrence: '<id>|<date>|<n>'. */
export const letGoKey = (id, date, n) => `${id}|${date}|${n}`

const validDate = (d) => d instanceof Date && !Number.isNaN(d.getTime())

/**
 * The occurrence records with every let-go occurrence read as finished, for
 * ranking only (never for streaks): a let-go catch-up then stops competing for
 * the hero. A slot that was never started gets a stand-in record.
 */
export function withLetGo(records, letGo, now) {
  const list = Array.isArray(records) ? records : []
  if (!letGo || !letGo.size) return list
  const stamp = validDate(now) ? now.toISOString() : new Date(0).toISOString()
  const out = []
  const seen = new Set()
  for (const r of list) {
    const o = readOccurrence(r)
    const key = o && letGoKey(o.checkin, o.date, o.n)
    if (o && letGo.has(key)) {
      seen.add(key)
      out.push(o.finished ? r : { ...r, value: { ...(r.value || r), finishedAt: stamp } })
    } else out.push(r)
  }
  for (const key of letGo) {
    if (seen.has(key)) continue
    const [id, date, nStr] = key.split('|')
    const n = Number(nStr)
    const rkey = occurrenceRkey(id, date, n)
    if (!rkey) continue
    out.push({ uri: null, rkey, value: { checkin: id, date, n, answered: [], skipped: [], startedAt: stamp, finishedAt: stamp } })
  }
  return out
}

/**
 * A laterFor(id, date) that reads nothing put off on a day with a let-go
 * occurrence of that check-in: an unfinished occurrence let go reads as
 * finished, and its Later cards must not bring it back as a "later" catch-up.
 */
export function laterWithLetGo(laterFor, letGo) {
  const read = typeof laterFor === 'function' ? laterFor : () => []
  if (!letGo || !letGo.size) return read
  const days = new Set()
  for (const key of letGo) {
    const [id, date] = String(key).split('|')
    if (id && date) days.add(`${id}|${date}`)
  }
  return (id, date) => (days.has(`${id}|${date}`) ? [] : read(id, date))
}

/**
 * What the check-in route ranks over (utils/checkinFlow.js#resolveOccurrence's
 * `records` and `laterFor`), with this device's let-go occurrences read as
 * finished, as Home and the sidebar read them.
 */
export function letGoContext({ records, laterFor, letGo, now } = {}) {
  return { records: withLetGo(records, letGo, now), laterFor: laterWithLetGo(laterFor, letGo) }
}
