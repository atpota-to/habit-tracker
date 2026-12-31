// The mark's drawing (D-40): a sheet set down at a tilt, its filled cells an
// E in five tracker colours, on two sheets of paper, each casting a soft
// shadow. This file is the one place it is drawn, on a 1024 grid, and it
// holds no colour: the app reads the --brand-* tokens (src/ui/tokens.css)
// through BrandMark.jsx, and a file outside src/ passes its own copy of them
// to markSvg() with the token named beside each.
//
// Read by BrandMark.jsx (the app), api/og.js (the share card),
// scripts/icons/render-icons.mjs (the PWA icons and the favicon) and
// scripts/brand/render-brand.mjs (the kit in brand/). Pure: no imports.

export const MARK_SIZE = 1024

// The rounded tile's corner, 22.37% of the side: about the corner iOS gives
// an icon, so the mark looks the same where it rounds itself.
export const MARK_RADIUS = 229
export const MARK_RADIUS_SHARE = MARK_RADIUS / MARK_SIZE

// One sheet, before it is turned.
export const MARK_SHEET = { x: 244, y: 112, width: 536, height: 800, rx: 100 }

// Every sheet turns about one point under the stack, so they fan from the foot.
export const MARK_PIVOT = [512, 940]

// Back to front: the paint each takes and how far it is turned (degrees,
// clockwise). The last is the sheet that carries the cells.
export const MARK_SHEETS = [
  { paint: 'paperFar', turn: 12 },
  { paint: 'paper', turn: 2 },
  { paint: 'sheet', turn: -8 },
]

// The front sheet's cells: five rows of three, a row a tracker, the filled
// ones an E. A cell not filled takes the paint 'cell'.
const ROWS = [
  ['brick', [1, 1, 1]],
  ['mustard', [1, 0, 0]],
  ['moss', [1, 1, 0]],
  ['slate', [1, 0, 0]],
  ['plum', [1, 1, 1]],
]
export const MARK_CELL = { size: 108, rx: 30 }
const CELL_STEP = 132
export const MARK_CELLS = ROWS.flatMap(([paint, filled], row) =>
  filled.map((on, col) => ({ x: 326 + col * CELL_STEP, y: 194 + row * CELL_STEP, paint: on ? paint : 'cell' })),
)

// The paints a caller gives markSvg(), each a colour.
export const MARK_PAINTS = ['tile', 'sheet', 'paper', 'paperFar', 'cell', 'brick', 'mustard', 'moss', 'slate', 'plum', 'shadow']

// The fit that leaves the stack clear of the tile's edge.
const STACK_FIT = 0.99

// The fan leans right of the tile's middle, so the stack is set by its own
// middle: the middle of the box round its sheets as turned (a turned sheet's
// reach is its four corner circles').
export function stackMiddle(sheets = MARK_SHEETS) {
  const { x, y, width, height, rx } = MARK_SHEET
  const [px, py] = MARK_PIVOT
  const corners = [[x + rx, y + rx], [x + width - rx, y + rx], [x + rx, y + height - rx], [x + width - rx, y + height - rx]]
  let left = Infinity
  let top = Infinity
  let right = -Infinity
  let bottom = -Infinity
  for (const { turn } of sheets) {
    const t = (turn * Math.PI) / 180
    for (const [cx, cy] of corners) {
      const X = px + (cx - px) * Math.cos(t) - (cy - py) * Math.sin(t)
      const Y = py + (cx - px) * Math.sin(t) + (cy - py) * Math.cos(t)
      left = Math.min(left, X - rx)
      top = Math.min(top, Y - rx)
      right = Math.max(right, X + rx)
      bottom = Math.max(bottom, Y + rx)
    }
  }
  return [(left + right) / 2, (top + bottom) / 2].map((v) => Math.round(v * 100) / 100)
}

// The shadow under each sheet: black at half strength, the light from above
// left whatever way the sheet is turned.
export const MARK_SHADOW = { dx: 6, dy: 16, blur: 16, opacity: 0.5 }
// The filter's region: wide enough that no shadow is cut at a sheet's edge.
export const MARK_SHADOW_REGION = { x: -256, y: -256, width: 1536, height: 1536 }

// The stack's place on the tile. `scale` shrinks it about the tile's middle:
// 1 for the icon, less where a mask cuts the tile (a circle, Android's).
export function stackTransform(scale = 1, sheets = MARK_SHEETS) {
  const k = Math.round(STACK_FIT * scale * 10000) / 10000
  const [mx, my] = stackMiddle(sheets)
  return `translate(512 512) scale(${k}) translate(${-mx} ${-my})`
}

export function sheetTurn(turn) {
  return `rotate(${turn} ${MARK_PIVOT[0]} ${MARK_PIVOT[1]})`
}

// The stack scaled so it stays inside a circle (a profile picture) and inside
// Android's maskable safe zone (the middle 80%).
export const MARK_SCALE_CIRCLE = 0.87
export const MARK_SCALE_MASKABLE = 0.81

/**
 * The mark as an SVG document.
 *
 *   paints    { tile, sheet, paper, paperFar, cell, brick, mustard, moss,
 *             slate, plum, shadow }, each a colour
 *   tile      'square' (full bleed), 'rounded' (MARK_RADIUS) or 'none' (the
 *             stack alone, transparent)
 *   scale     the stack's size on the tile (stackTransform)
 *   margin    clear space round the tile, in grid units: the whole drawing
 *             is fitted inside it
 *   sheets    the sheets to draw, back to front (MARK_SHEETS); the last
 *             carries the cells
 *   dark      { tile, ring } for a file that follows the device's scheme
 *             (the favicon): the tile's colour in dark and the ring it gets
 *   id        the shadow filter's id (unique where two marks share a page)
 *   title     an accessible name; none makes a picture with no name
 */
export function markSvg(paints, { tile = 'square', scale = 1, margin = 0, sheets = MARK_SHEETS, dark = null, id = 'brand-shadow', title = '' } = {}) {
  const S = MARK_SIZE
  const { x, y, width, height, rx } = MARK_SHEET
  const rect = (fill, extra = '') => `<rect x="${x}" y="${y}" width="${width}" height="${height}" rx="${rx}" fill="${fill}"${extra}/>`
  const front = sheets[sheets.length - 1]
  const lines = [`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${S} ${S}">`]
  if (title) lines.push(`  <title>${title}</title>`)
  if (dark) {
    lines.push(
      '  <style>',
      `    .tile { fill: ${paints.tile}; }`,
      '    .ring { display: none; }',
      '    @media (prefers-color-scheme: dark) {',
      `      .tile { fill: ${dark.tile}; }`,
      '      .ring { display: inline; }',
      '    }',
      '  </style>',
    )
  }
  const r = MARK_SHADOW_REGION
  lines.push(
    '  <defs>',
    `    <filter id="${id}" x="${r.x}" y="${r.y}" width="${r.width}" height="${r.height}" filterUnits="userSpaceOnUse"><feDropShadow dx="${MARK_SHADOW.dx}" dy="${MARK_SHADOW.dy}" stdDeviation="${MARK_SHADOW.blur}" flood-color="${paints.shadow}" flood-opacity="${MARK_SHADOW.opacity}"/></filter>`,
  )
  if (tile === 'rounded') lines.push(`    <clipPath id="${id}-tile"><rect width="${S}" height="${S}" rx="${MARK_RADIUS}"/></clipPath>`)
  lines.push('  </defs>')
  const fitted = margin > 0
  if (fitted) lines.push(`  <g transform="translate(${margin} ${margin}) scale(${Math.round(((S - 2 * margin) / S) * 100000) / 100000})">`)
  if (tile === 'rounded') lines.push(`  <g clip-path="url(#${id}-tile)">`)
  if (tile !== 'none') {
    const tileRx = tile === 'rounded' ? ` rx="${MARK_RADIUS}"` : ''
    lines.push(`  <rect${dark ? ' class="tile"' : ` fill="${paints.tile}"`} width="${S}" height="${S}"${tileRx}/>`)
    // A 1px ring at 32px, inside the tile's edge.
    if (dark) lines.push(`  <rect class="ring" x="16" y="16" width="${S - 32}" height="${S - 32}"${tile === 'rounded' ? ` rx="${MARK_RADIUS - 16}"` : ''} fill="none" stroke="${dark.ring}" stroke-width="32"/>`)
  }
  lines.push(`  <g transform="${stackTransform(scale, sheets)}">`)
  for (const { paint, turn } of sheets) {
    const turned = rect(paints[paint], ` transform="${sheetTurn(turn)}"`)
    // The filter sits on a group that isn't turned, so every shadow falls the
    // same way; the sheet is drawn again over it, which keeps its edge crisp.
    lines.push(`    <g filter="url(#${id})">${turned}</g>`, `    ${turned}`)
  }
  lines.push(`    <g transform="${sheetTurn(front.turn)}">`)
  for (const cell of MARK_CELLS) {
    lines.push(`      <rect x="${cell.x}" y="${cell.y}" width="${MARK_CELL.size}" height="${MARK_CELL.size}" rx="${MARK_CELL.rx}" fill="${paints[cell.paint]}"/>`)
  }
  lines.push('    </g>', '  </g>')
  if (tile === 'rounded') lines.push('  </g>')
  if (fitted) lines.push('  </g>')
  lines.push('</svg>', '')
  return lines.join('\n')
}
