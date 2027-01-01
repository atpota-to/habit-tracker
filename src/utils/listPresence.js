// A list whose rows arrive and leave in view (spec §3.5; ui/Presence.jsx).
//
// PURE. Given the rows as they were last drawn and the list as it is now,
// `presentRows` says what to draw: every row of the list, plus the rows that
// have just gone, kept where they were for as long as they take to close up.
// Each row is `{ key, id, item, phase }`:
//
// - 'in'        there, still.
// - 'entering'  it arrived among rows already shown, or came back after
//               leaving (an Undo): its place opens for it.
// - 'leaving'   it is gone from the list: drawn once more with the item it
//               had, closing up, until the caller lets go of it (`settleRow`).
//
// What doesn't move:
// - The first draw (`held` null): a list that has only now loaded is there.
// - Rows added after the last one already shown (an older page): they are
//   below what was being read, and a page of them opening at once is noise.
// - A row that is the same thing under a new key (`partsOf`: what a row is
//   made of, as a list of strings). A feed card is keyed by its first entry,
//   so deleting that entry re-keys the card: it is the same card, which
//   neither closes nor opens. It also keeps its `id`, the name it is drawn
//   under (React's key), so the card on the page is updated, not made again,
//   and focus inside it stays where it was. An `id` starts as the row's key
//   and is never shared by two rows drawn together.
//
// Nothing here reads the DOM, a store or the clock.

const row = (key, item, phase, id = key) => ({ key, id, item, phase })

/**
 * The rows to draw.
 *
 * @param {Array<{ key, id, item, phase }>|null} held  the rows as last drawn; null before the first draw
 * @param {Array<{ key, item }>} next                  the list now, in order
 * @param {{ partsOf?: (item) => string[], returning?: Set }} [opts]
 *   `returning`: keys that have left this list before, which open wherever they come back
 */
export function presentRows(held, next = [], { partsOf = null, returning = null } = {}) {
  const list = next || []
  if (!held) return list.map((r) => row(r.key, r.item, 'in'))
  const heldBy = new Map(held.map((r) => [r.key, r]))
  const nextKeys = new Set(list.map((r) => r.key))

  // What the rows that are going were made of, for a row that carries on as another.
  const going = new Map()
  if (partsOf) {
    for (const h of held) {
      if (nextKeys.has(h.key)) continue
      for (const p of partsOf(h.item) || []) if (p != null && !going.has(p)) going.set(p, h)
    }
  }

  // The last row of the list that was already shown: what comes after it is an older page.
  let lastShown = -1
  list.forEach((r, i) => {
    const h = heldBy.get(r.key)
    if (h && h.phase !== 'leaving') lastShown = i
  })

  // The names rows are drawn under: a new row takes its key, unless a row on
  // the page has it (one re-keyed before, still drawn under its first key).
  const ids = new Set(held.map((r) => r.id))
  const idFor = (key) => {
    let id = key
    for (let n = 2; ids.has(id); n++) id = `${key}~${n}`
    ids.add(id)
    return id
  }

  const replaced = new Set()
  const handedOn = new Set()
  const drawn = list.map((r, i) => {
    const h = heldBy.get(r.key)
    // Back while it was still closing: it opens again.
    if (h) return row(r.key, r.item, h.phase === 'leaving' ? 'entering' : h.phase, h.id)
    // Made of what a row that is going was made of (two of them, where they
    // merged): it is that row, carried on, drawn under the name it had (the
    // first of them not yet handed on, where one row became two).
    const from = partsOf ? [...new Set((partsOf(r.item) || []).map((p) => going.get(p)).filter(Boolean))] : []
    if (from.length) {
      for (const g of from) replaced.add(g.key)
      const was = from.find((g) => !handedOn.has(g.id))
      if (was) handedOn.add(was.id)
      // One that was already closing opens again; any other simply stands.
      return row(r.key, r.item, from.every((g) => g.phase === 'leaving') ? 'entering' : 'in', was ? was.id : idFor(r.key))
    }
    return row(r.key, r.item, i < lastShown || returning?.has(r.key) ? 'entering' : 'in', idFor(r.key))
  })

  // The rows that have gone, each after the row it used to follow.
  const after = new Map()
  let anchor = null
  for (const h of held) {
    if (nextKeys.has(h.key)) {
      anchor = h.key
      continue
    }
    if (replaced.has(h.key)) continue
    const tail = after.get(anchor) || []
    tail.push(row(h.key, h.item, 'leaving', h.id))
    after.set(anchor, tail)
  }
  if (!after.size) return drawn
  const out = [...(after.get(null) || [])]
  for (const r of drawn) {
    out.push(r)
    const tail = after.get(r.key)
    if (tail) out.push(...tail)
  }
  return out
}

/**
 * The rows once one of them has finished moving: a row that was leaving is
 * let go of, one that was entering is simply there. The same array when the
 * key names no row that was moving.
 */
export function settleRow(rows, key) {
  const at = (rows || []).findIndex((r) => r.key === key)
  if (at < 0 || rows[at].phase === 'in') return rows
  if (rows[at].phase === 'leaving') return rows.filter((_, i) => i !== at)
  return rows.map((r, i) => (i === at ? row(r.key, r.item, 'in', r.id) : r))
}

/** Is any row of these arriving or leaving? */
export const rowsMoving = (rows) => (rows || []).some((r) => r.phase !== 'in')
