// Private check-ins (D-49). A check-in is kept in one of two records of the
// same type: the public app.ethogram.checkins, or the one in the owner's
// personal space, where a check-in and its occurrences are off the public
// network and may ask about trackers kept there. This joins the two into the
// one list every screen reads, a private one marked `private: true` (a mark
// of the app's, never stored: trackerStore#normalizeCheckin). Pure; asserted
// by scripts/check-private-space.mjs.
import { SPACE_TYPES } from '../constants/spaces.js'
import { isSpaceUri, parseSpaceUri } from './spaceUri.js'

const listIn = (rec) => (Array.isArray(rec?.value?.checkins) ? rec.value.checkins : []).filter((c) => c && typeof c.id === 'string')
const at = (v) => {
  const t = Date.parse(typeof v === 'string' ? v : '')
  return Number.isFinite(t) ? t : 0
}

export const isPrivateCheckin = (c) => !!c?.private

/**
 * May this check-in ask about the tracker at `uri`? A public one, always; one
 * in your own private space, only a private check-in (a public record never
 * names a space, the leak rule); one in a group's space, never.
 */
export const mayAskAbout = (checkin, uri) => !isSpaceUri(uri) || (isPrivateCheckin(checkin) && parseSpaceUri(uri)?.type === SPACE_TYPES.personal)

/** The occurrences anyone can read: what a card, a feed or a post may be made of. */
export const publicOccurrences = (rows) => (rows || []).filter((r) => r && !r.space)

/**
 * The public and the private setup as one record: the public one itself where
 * no check-in is private. The private record's `order` is everyone's order; an
 * id it leaves out comes after. An id in both is the private one: it is on its
 * way out of the public record. The pause is the later record's word, since a
 * pause is written to both, and the stretches of both count.
 */
export function joinCheckins(pub, priv) {
  const mine = listIn(priv)
  if (!mine.length) return pub || null
  const ids = new Set(mine.map((c) => c.id))
  const rank = new Map((Array.isArray(priv.value.order) ? priv.value.order : []).map((id, i) => [id, i]))
  const placeOf = (c) => rank.get(c.id) ?? Infinity
  const checkins = [...listIn(pub).filter((c) => !ids.has(c.id)), ...mine.map((c) => ({ ...c, private: true }))]
  checkins.sort((a, b) => (placeOf(a) === placeOf(b) ? 0 : placeOf(a) - placeOf(b)))
  const [older, newer] = at(pub?.value?.updatedAt) > at(priv.value.updatedAt) ? [priv.value, pub.value] : [pub?.value || {}, priv.value]
  const pauses = new Map([...(older.pauses || []), ...(newer.pauses || [])].filter((p) => p?.start).map((p) => [p.start, p]))
  const { pausedUntil: _was, pauses: _had, ...rest } = pub?.value || {}
  return {
    uri: pub?.uri || priv.uri,
    cid: pub?.cid || null,
    rkey: 'self',
    value: {
      ...rest,
      checkins,
      ...(newer.pausedUntil ? { pausedUntil: newer.pausedUntil } : {}),
      ...(pauses.size ? { pauses: [...pauses.values()].sort((a, b) => at(a.start) - at(b.start)) } : {}),
    },
  }
}

/** Rows of both repos, each record once: one on its way into the space is the space's. */
export function joinKept(rows) {
  const list = rows || []
  const mine = new Set(list.filter((r) => r?.space).map((r) => r.rkey))
  return mine.size ? list.filter((r) => r.space || !mine.has(r.rkey)) : list
}
