// What a load brought, in the objects the store already holds wherever they
// say the same. Nothing imported.
//
// A load builds every record anew, and a screen's work is keyed on the
// records, the lists and the map it reads: with new objects for the same
// records, each return to the app would work every figure out again.
//
// By value, never by cid: an edit made here keeps the cid of the copy it
// replaces until a load reads the new one, so a row whose edit the host
// refused has the host's cid and not its value.

/** The same data: lists in order, objects key by key, a key set to undefined as if it weren't there (the snapshot drops those). */
export function sameData(a, b) {
  if (a === b) return true
  if (!a || !b || typeof a !== 'object' || typeof b !== 'object' || Array.isArray(a) !== Array.isArray(b)) return false
  if (Array.isArray(a) && a.length !== b.length) return false
  for (const k in a) if (!sameData(a[k], b[k])) return false
  for (const k in b) if (b[k] !== undefined && a[k] === undefined) return false
  return true
}

// A held row may carry the mark of the free limits (utils/limits.js), which
// the store adds and no load brings; it is worked out again after the load.
const unmarked = (row) => {
  if (!row?.overLimit) return row
  const { overLimit, ...rest } = row
  return rest
}

/** One record (a singleton's, or a row with its joined part): the held one when the two say the same. */
export const keepRecord = (held, next) => (held && sameData(unmarked(held), next) ? held : next)

/** A list of records: each held row that says the same, and the held list itself when every row is one, in the same order. */
export function keepList(held, next) {
  if (!Array.isArray(held)) return next
  let byUri = null
  let same = held.length === next.length
  const out = next.map((row, i) => {
    let mine = held[i]
    if (mine?.uri !== row.uri) {
      byUri ||= new Map(held.map((r) => [r.uri, r]))
      mine = byUri.get(row.uri)
    }
    const kept = keepRecord(mine, row)
    if (kept !== held[i]) same = false
    return kept
  })
  return same ? held : out
}

/** Entries by tracker: each held list, and the held map, the same way. */
export function keepLists(held, next) {
  if (!held) return next
  const uris = Object.keys(next)
  let same = uris.length === Object.keys(held).length
  const out = {}
  for (const uri of uris) {
    out[uri] = keepList(held[uri], next[uri])
    if (out[uri] !== held[uri]) same = false
  }
  return same ? held : out
}
