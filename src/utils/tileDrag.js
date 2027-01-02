// Where a tile being dragged would go (pure; D-79; spec §3.5, §10.91). The
// hook that moves it is hooks/useTileDrag.js.
//
// A board's tiles differ in width and height and its grid fills its holes, so
// the tile under the finger says little about where the held one would land,
// and swapping with it can go back and forth for ever. Instead every place in
// the order is laid out once, as the grid would (`slotsFor`), and the one
// whose tile would be drawn nearest the held one is where it goes
// (`nearestPlace`): the answer depends on where the finger is, never on how it
// got there.
//
//   placeTiles(spans, columns)   CSS Grid's `row dense`, or `row`: each tile's cell
//   slotsFor(layout)             the held tile's box at each place in the order
//   nearestPlace(slots, x, y, from)
//   edgeScroll(y, top, bottom)   how fast the page goes by itself near an edge
//
// scripts/check-tile-order.mjs.

/** How near the top or the foot of the page's free part a held tile makes it scroll, in px. */
export const EDGE = 72
/** The fastest it scrolls, in px a second. */
export const EDGE_SPEED = 900

/** The cell each tile takes, `[{ row, col }]`, as CSS Grid places them in rows. */
export function placeTiles(spans, columns, { dense = true } = {}) {
  const taken = new Set()
  const free = (row, col, span) => {
    for (let c = col; c < col + span; c++) if (taken.has(row * columns + c)) return false
    return true
  }
  let row = 0
  let col = 0
  return spans.map((want) => {
    const span = Math.min(want || 1, columns)
    if (dense) {
      row = 0
      col = 0
    }
    while (col + span > columns || !free(row, col, span)) {
      col++
      if (col + span > columns) {
        col = 0
        row++
      }
    }
    for (let c = col; c < col + span; c++) taken.add(row * columns + c)
    return { row, col }
  })
}

/**
 * The held tile's box at each place it could have, `[{ x, y, w, h }]` by
 * place, in the grid's own px.
 *
 * @param {{ tiles: Array<{ span: number, height: number }>, from: number,
 *   columns: number, columnWidth: number, gapX?: number, gapY?: number,
 *   dense?: boolean }} layout
 *   `tiles` in their order now, each with the height its own words need (a row
 *   is as tall as its tallest); `from` the held one's place among them
 */
export function slotsFor({ tiles, from, columns, columnWidth, gapX = 0, gapY = 0, dense = true }) {
  const held = tiles[from]
  const others = tiles.filter((_, i) => i !== from)
  return tiles.map((_, to) => {
    const order = [...others.slice(0, to), held, ...others.slice(to)]
    const cells = placeTiles(
      order.map((t) => t.span),
      columns,
      { dense },
    )
    const heights = []
    cells.forEach((c, i) => {
      heights[c.row] = Math.max(heights[c.row] || 0, order[i].height)
    })
    const cell = cells[to]
    const span = Math.min(held.span || 1, columns)
    let y = 0
    for (let r = 0; r < cell.row; r++) y += (heights[r] || 0) + gapY
    return { x: cell.col * (columnWidth + gapX), y, w: span * columnWidth + (span - 1) * gapX, h: heights[cell.row] }
  })
}

/**
 * The place whose box has its middle nearest (x, y), the held tile's own
 * middle. Where two are as near (a hole filled either way draws it in one
 * spot), the one nearest `from`, where it was lifted.
 */
export function nearestPlace(slots, x, y, from) {
  let best = from
  let least = Infinity
  slots.forEach((s, i) => {
    const d = Math.hypot(s.x + s.w / 2 - x, s.y + s.h / 2 - y)
    const closer = d < least - 0.5
    const asNear = Math.abs(d - least) <= 0.5 && Math.abs(i - from) < Math.abs(best - from)
    if (closer || asNear) {
      best = i
      least = Math.min(d, least)
    }
  })
  return best
}

/**
 * How fast the page scrolls under a held tile, in px a second: none in the
 * middle, faster the nearer the finger is to the top (negative) or the foot of
 * the part of the window nothing covers.
 */
export function edgeScroll(y, top, bottom) {
  const edge = Math.min(EDGE, (bottom - top) / 3)
  if (!(edge > 0)) return 0
  const into = y < top + edge ? y - (top + edge) : y > bottom - edge ? y - (bottom - edge) : 0
  return Math.max(-1, Math.min(1, into / edge)) * EDGE_SPEED
}
