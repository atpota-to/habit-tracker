// The order an owner puts their own trackers in (pure; D-80; spec §6
// "Trackers, board", §10.92).
//
// An area keeps its trackers in its members' order, and a check-in in the
// order it asks them. The trackers in neither had none of their own, only the
// last one edited first, so each may carry a `position`: a whole number, the
// lower the earlier. It is kept on the tracker, as its picture is (D-58), so
// every device has it, and a private tracker's is never written anywhere but
// where the tracker is.
//
//   positionOf(t)                 its number, or null
//   byPosition(trackers)          the ones with no position first, in the order
//                                 given (a new tracker goes to the top), then
//                                 the others by theirs
//   movedTo(list, from, to)       a list with one item taken to another place
//   positionsFor(trackers, uri)   what to write for an order just made: as few
//                                 as will hold it, one once every tracker has
//                                 a position
//
// scripts/check-tile-order.mjs.

/** How far apart two new positions are: room to go between two of them sixteen times over. */
export const POSITION_GAP = 65536

/** Where its owner put a tracker, or null. */
export function positionOf(tracker) {
  const p = tracker?.value?.position
  return Number.isSafeInteger(p) ? p : null
}

/** Trackers in their owner's order: those never placed first, as they came, then the placed. */
export function byPosition(trackers) {
  const list = trackers || []
  if (!list.some((t) => positionOf(t) !== null)) return list
  const placed = list.filter((t) => positionOf(t) !== null)
  placed.sort((a, b) => positionOf(a) - positionOf(b))
  return [...list.filter((t) => positionOf(t) === null), ...placed]
}

/** `list` with the item at `from` taken to `to`; the same list for a move that isn't one. */
export function movedTo(list, from, to) {
  if (from === to || !(from in list) || !(to in list)) return list
  const next = [...list]
  next.splice(to, 0, ...next.splice(from, 1))
  return next
}

const spread = (n) => Array.from({ length: n }, (_, i) => (i + 1) * POSITION_GAP)

/**
 * The positions that hold `trackers` in the order given, after `moved` was
 * taken to its place: `[{ uri, position }]`, only what has to be written.
 * Those already in order keep theirs, and the rest go between their
 * neighbours. All of them are numbered again where the order held is not one
 * (two with the same number) or there is no whole number left between two.
 */
export function positionsFor(trackers, moved) {
  const held = trackers.map((t) => (t.uri === moved ? null : positionOf(t)))
  const kept = held.filter((p) => p !== null)
  const inOrder = kept.every((p, i) => !i || kept[i - 1] < p)
  const next = (inOrder && filled(held)) || spread(trackers.length)
  return trackers.map((t, i) => ({ uri: t.uri, position: next[i] })).filter((x, i) => x.position !== positionOf(trackers[i]))
}

// The gaps (null) filled in from their neighbours, or null when one has no room.
function filled(held) {
  const out = [...held]
  for (let i = 0; i < out.length; i++) {
    if (out[i] !== null) continue
    let end = i
    while (end < out.length && out[end] === null) end++
    const n = end - i
    const before = i ? out[i - 1] : null
    const after = end < out.length ? out[end] : null
    let step = POSITION_GAP
    let start = before
    if (before === null) start = after === null ? 0 : after - POSITION_GAP * (n + 1)
    else if (after !== null) step = Math.floor((after - before) / (n + 1))
    if (step < 1) return null
    for (let k = 0; k < n; k++) out[i + k] = start + step * (k + 1)
    i = end - 1
  }
  return out.every(Number.isSafeInteger) ? out : null
}
