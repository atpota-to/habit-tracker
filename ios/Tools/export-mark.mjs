#!/usr/bin/env node
/**
 * The app's mark for the iOS app (D-40; docs/ios/port/10-design-system.md
 * §3.6), from the web's one drawing of it.
 *
 *   node ios/Tools/export-mark.mjs
 *
 * What it reads: src/ui/brandMark.js (the drawing, which holds no colour)
 * and, through scripts/icons/lib.mjs, the --brand-* tokens and --checkin in
 * src/ui/tokens.css. Nothing about the mark is typed here.
 *
 * What it writes, under ios/Tracker/Resources/Assets.xcassets/:
 *
 *   AppIcon.appiconset/AppIcon.png   1024: the full-bleed tile with the stack
 *                                    at its full size, opaque, with no alpha
 *                                    channel (the App Store refuses an icon
 *                                    that has one). iOS rounds the corners.
 *   AppMark.imageset/                the stack alone on a clear ground at 34
 *                                    points (1x, 2x, 3x), drawn over the tile
 *                                    `AppMark` fills in SwiftUI
 *                                    (Tracker/Screens/Auth/BrandMark.swift),
 *                                    so the tile lifts with its ring in dark.
 *
 * PNGs, not an SVG: the sheets' shadows are an SVG filter, and an asset
 * catalogue's own SVG rendering was never checked to draw one.
 *
 * It needs Playwright and a Chromium, found as scripts/icons/render-icons.mjs
 * finds them. A file that already holds the same bytes is left alone.
 * Re-run it after a change to the drawing or a --brand-* token, with
 * render-icons.mjs and scripts/brand/render-brand.mjs.
 */

import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { markSvg } from '../../src/ui/brandMark.js'
import { drawSvg, launch, markPaints, root } from '../../scripts/icons/lib.mjs'

const WHO = 'export-mark'
const OUT = 'ios/Tracker/Resources/Assets.xcassets'
const ICON = `${OUT}/AppIcon.appiconset/AppIcon.png`
const SET = `${OUT}/AppMark.imageset`
const POINTS = 34
const SCALES = [1, 2, 3]

function fail(message) {
  console.error(`${WHO}: ${message}`)
  process.exit(1)
}

// Xcode's own JSON: two spaces, a space before each colon.
const json = (value) => `${JSON.stringify(value, null, 2).replace(/^(\s*"[^"]*"):/gm, '$1 :')}\n`
const fileFor = (scale) => (scale === 1 ? 'AppMark.png' : `AppMark@${scale}x.png`)

// A PNG's colour type is the byte after its bit depth: 2 is RGB, 6 is RGBA.
const colourType = (png) => png[25]

const { paints } = markPaints()
const browser = await launch(WHO)
const page = await browser.newPage({ deviceScaleFactor: 1 })

async function draw(svg, size, { transparent, name }) {
  await drawSvg(page, svg, size, null, { who: WHO, name })
  return page.screenshot({ omitBackground: transparent })
}

const files = {}
try {
  const icon = await draw(markSvg(paints, { tile: 'square' }), 1024, { transparent: false, name: 'AppIcon.png' })
  if (colourType(icon) !== 2) fail(`AppIcon.png came out with colour type ${colourType(icon)}, not 2 (RGB): an app icon may hold no alpha channel`)
  files[ICON] = icon

  const stack = markSvg(paints, { tile: 'none' })
  for (const scale of SCALES) {
    const name = fileFor(scale)
    const png = await draw(stack, POINTS * scale, { transparent: true, name })
    if (colourType(png) !== 6) fail(`${name} came out with colour type ${colourType(png)}, not 6 (RGBA): the stack is drawn on a clear ground`)
    files[`${SET}/${name}`] = png
  }
} finally {
  await browser.close()
}

files[`${SET}/Contents.json`] = Buffer.from(json({
  images: SCALES.map((scale) => ({ filename: fileFor(scale), idiom: 'universal', scale: `${scale}x` })),
  info: { author: 'xcode', version: 1 },
}))

let wrote = 0
for (const [path, bytes] of Object.entries(files)) {
  const abs = join(root, path)
  if (existsSync(abs) && readFileSync(abs).equals(bytes)) continue
  mkdirSync(dirname(abs), { recursive: true })
  writeFileSync(abs, bytes)
  wrote++
  console.log(`  wrote      ${path} (${bytes.length} bytes)`)
}
console.log(`${WHO}: the app icon and the mark at ${POINTS} points, ${Object.keys(files).length} files, ${wrote} written`)
