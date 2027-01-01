// Render the app's own icons from the mark's drawing (D-42).
//
//   node scripts/icons/render-icons.mjs
//
// Needs playwright (a local dev dependency or a global install; found the way
// scripts/preview/shoot.mjs finds it) and a Chromium: its own download, or an
// existing binary via PW_CHROMIUM=/path/to/chrome.
//
// The drawing is src/ui/brandMark.js and its colours are the --brand-* tokens
// (and --checkin, the tile) in src/ui/tokens.css, read here, so nothing about
// the mark is typed twice. There are no SVG masters to edit: change the
// drawing or a token, re-run this, commit what it writes.
//
// Outputs into public/:
//   pwa-512.png, pwa-192.png   purpose 'any': the rounded tile on a
//                              transparent ground (RGBA), 40px clear on each
//                              side at 512, so it sits on a launcher, a
//                              taskbar or an install sheet in either theme
//                              without a square round it
//   pwa-maskable-512.png       the full-bleed tile, the stack smaller so it
//                              stays in the safe zone Android's masks keep
//                              (the middle circle of radius 40%)
//   apple-touch-icon.png       180: the opaque full-bleed tile at the stack's
//                              full size (iOS rounds the corners itself, cuts
//                              nothing else, and fills transparency with
//                              black)
//   pwa-badge-96.png           the notification badge public/sw-push.js shows
//                              as BADGE: Android draws it from its alpha
//                              alone, in the status bar's own colour, so it is
//                              a silhouette (badgeSvg below)
//   favicon.svg                the mark for a tab: one sheet of paper behind
//                              the front sheet and the stack larger, so the E
//                              still reads at 16px; it follows the device's
//                              scheme (the lifted tile and its ring in dark,
//                              so it is not a hole in a dark tab strip)
//   favicon.ico                the same drawing at 16, 32 and 48, for what
//                              can't draw an SVG icon or asks for this address
//                              without reading the page (older Safari, link
//                              and bookmark services); without the file,
//                              vercel.json answers it with the app's page
//
// The kit for use outside the app (profile pictures, banners, other sizes) is
// brand/, written by scripts/brand/render-brand.mjs from the same drawing.

import { writeFileSync } from 'node:fs'
import path from 'node:path'
import { MARK_CELL, MARK_CELLS, MARK_SCALE_MASKABLE, MARK_SHEET, MARK_SHEETS, MARK_SIZE, markSvg, sheetTurn, stackTransform } from '../../src/ui/brandMark.js'
import { drawSvg, launch, markPaints, root } from './lib.mjs'

const pub = path.join(root, 'public')
const { paints, dark } = markPaints()

// The badge: no tile, since the status bar gives it no ground. The front
// sheet is opaque with the E's cells cut out of it, and the paper behind
// shows fainter, sheet by sheet. Drawn as a mask in plain greys (painted back
// to front, so each sheet is one flat level), then filled white.
function badgeSvg() {
  const { x, y, width, height, rx } = MARK_SHEET
  const LEVELS = ['#595959', '#999999', '#FFFFFF']
  const front = MARK_SHEETS[MARK_SHEETS.length - 1]
  const sheets = MARK_SHEETS.map(({ turn }, i) => `      <rect x="${x}" y="${y}" width="${width}" height="${height}" rx="${rx}" fill="${LEVELS[i]}" transform="${sheetTurn(turn)}"/>`)
  const holes = MARK_CELLS.filter((c) => c.paint !== 'cell').map((c) => `        <rect x="${c.x}" y="${c.y}" width="${MARK_CELL.size}" height="${MARK_CELL.size}" rx="${MARK_CELL.rx}" fill="#000000"/>`)
  return [
    `<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 ${MARK_SIZE} ${MARK_SIZE}">`,
    `  <mask id="mark" maskUnits="userSpaceOnUse" x="0" y="0" width="${MARK_SIZE}" height="${MARK_SIZE}">`,
    `    <g transform="${stackTransform()}">`,
    ...sheets,
    `      <g transform="${sheetTurn(front.turn)}">`,
    ...holes,
    '      </g>',
    '    </g>',
    '  </mask>',
    `  <rect width="${MARK_SIZE}" height="${MARK_SIZE}" fill="#FFFFFF" mask="url(#mark)"/>`,
    '</svg>',
    '',
  ].join('\n')
}

const JOBS = [
  { out: 'pwa-512.png', size: 512, transparent: true, svg: markSvg(paints, { tile: 'rounded', margin: 80 }) },
  { out: 'pwa-192.png', size: 192, transparent: true, svg: markSvg(paints, { tile: 'rounded', margin: 80 }) },
  { out: 'pwa-maskable-512.png', size: 512, svg: markSvg(paints, { tile: 'square', scale: MARK_SCALE_MASKABLE }) },
  { out: 'apple-touch-icon.png', size: 180, svg: markSvg(paints, { tile: 'square' }) },
  { out: 'pwa-badge-96.png', size: 96, transparent: true, svg: badgeSvg() },
]

// An .ico holding PNGs: a six-byte header, sixteen bytes a picture, then the
// pictures as they are.
function icoOf(pictures) {
  const head = Buffer.alloc(6 + 16 * pictures.length)
  head.writeUInt16LE(1, 2) // an icon, not a cursor
  head.writeUInt16LE(pictures.length, 4)
  let at = head.length
  pictures.forEach(({ size, png }, i) => {
    const entry = 6 + 16 * i
    head.writeUInt8(size, entry)
    head.writeUInt8(size, entry + 1)
    head.writeUInt16LE(1, entry + 4) // colour planes
    head.writeUInt16LE(32, entry + 6) // bits a pixel
    head.writeUInt32LE(png.length, entry + 8)
    head.writeUInt32LE(at, entry + 12)
    at += png.length
  })
  return Buffer.concat([head, ...pictures.map((p) => p.png)])
}

const browser = await launch('render-icons')
const page = await browser.newPage({ deviceScaleFactor: 1 })
for (const { svg, out, size, transparent = false } of JOBS) {
  await drawSvg(page, svg, size, path.join(pub, out), { transparent })
  console.log(`render-icons: wrote public/${out} (${size}×${size}${transparent ? ', transparent' : ''})`)
}

// The favicon is the SVG itself. An XML comment can't hold a double hyphen,
// so the tokens are named here: the tile is --checkin in light and in dark,
// the ring --solid-ring (dark), the rest the --brand-* tokens.
const FAVICON_NOTE = `  <!-- The favicon: the mark (D-42) for a tab. Written by
       scripts/icons/render-icons.mjs from src/ui/brandMark.js and the
       tokens; edit those, not this file. -->`
const favicon = markSvg(paints, { tile: 'rounded', sheets: MARK_SHEETS.slice(1), scale: 1.08, dark })
writeFileSync(path.join(pub, 'favicon.svg'), favicon.replace('\n', `\n${FAVICON_NOTE}\n`))
// It must still load as a file does.
await drawSvg(page, favicon, 32, null, { name: 'favicon.svg' })
console.log('render-icons: wrote public/favicon.svg')

const pictures = []
for (const size of [16, 32, 48]) {
  await drawSvg(page, favicon, size, null, { name: 'favicon.ico' })
  pictures.push({ size, png: await page.screenshot({ omitBackground: true }) })
}
writeFileSync(path.join(pub, 'favicon.ico'), icoOf(pictures))
console.log('render-icons: wrote public/favicon.ico (16, 32, 48)')

await browser.close()
