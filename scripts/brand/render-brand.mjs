// Render the brand kit in brand/: the mark as icons and profile pictures at
// the sizes sites ask for, and the banners. For use outside the app; the
// app's own icons are public/, from scripts/icons/render-icons.mjs.
//
//   node scripts/brand/render-brand.mjs            everything
//   node scripts/brand/render-brand.mjs banners    only the banners
//   node scripts/brand/render-brand.mjs mark       only the icons and pictures
//
// Needs playwright and a Chromium, found as render-icons.mjs finds them, and
// the installed fonts (node_modules/@fontsource, as the app's own).
//
// The mark is src/ui/brandMark.js with the --brand-* tokens; the banners are
// banners.mjs with the tokens. So a change to the drawing, a token or a
// banner is: edit it, re-run this, commit what it writes. A PNG's bytes can
// differ between Chromium versions without the picture changing.
//
// Writes brand/:
//   icon/svg/icon-square.svg       the full square, for a store or a site
//                                  that rounds the icon itself
//   icon/svg/icon-rounded.svg      corners already rounded, transparent
//                                  outside them
//   icon/svg/icon-maskable.svg     the stack smaller, for Android's masks
//   icon/png/icon-<kind>-<n>.png   those three at the sizes below
//   avatar/avatar.svg              the stack sized to stay inside the
//                                  circle a site cuts from a square picture
//   avatar/avatar-<n>.png          that, square
//   avatar/avatar-circle-<n>.png   that, already cut, transparent outside
//   banners/banner-<i>-<name>-3000x1000.png and -1500x500.png
// brand/README.md says which file goes where; it is written by hand.

import { mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import path from 'node:path'
import { APP_NAME } from '../../src/constants/app.js'
import { MARK_SCALE_CIRCLE, MARK_SCALE_MASKABLE, markSvg } from '../../src/ui/brandMark.js'
import { drawSvg, launch, markPaints, readTokens, root } from '../icons/lib.mjs'
import { BANNER_HEIGHT, BANNER_WIDTH, buildBanners } from './banners.mjs'

const WHO = 'render-brand'
const out = path.join(root, 'brand')
const only = process.argv[2] || ''
if (only && only !== 'banners' && only !== 'mark') throw new Error(`${WHO}: "${only}" is not banners or mark`)

const tokens = readTokens()
const { paints } = markPaints(tokens)

const MARKS = [
  { dir: 'icon', name: 'icon-square', svg: markSvg(paints, { tile: 'square', title: APP_NAME }), sizes: [1024, 512, 256, 192, 180, 167, 152, 120, 64, 48, 32, 16] },
  { dir: 'icon', name: 'icon-rounded', svg: markSvg(paints, { tile: 'rounded', title: APP_NAME }), sizes: [1024, 512, 192, 64, 32], transparent: true },
  { dir: 'icon', name: 'icon-maskable', svg: markSvg(paints, { tile: 'square', scale: MARK_SCALE_MASKABLE, title: APP_NAME }), sizes: [512, 192] },
  { dir: 'avatar', name: 'avatar', svg: markSvg(paints, { tile: 'square', scale: MARK_SCALE_CIRCLE, title: APP_NAME }), sizes: [1024, 800, 512, 400], circles: [1024, 512] },
]

// The app's own faces, as data so a page with no address can load them.
const FACES = [
  ['Gabarito', 800, 'gabarito/files/gabarito-latin-800-normal.woff2'],
  ...[400, 500, 600, 700, 800].map((w) => ['Rethink Sans', w, `rethink-sans/files/rethink-sans-latin-${w}-normal.woff2`]),
]
const fontCss = () =>
  FACES.map(([family, weight, file]) => {
    const data = readFileSync(path.join(root, 'node_modules/@fontsource', file)).toString('base64')
    return `@font-face{font-family:'${family}';font-style:normal;font-weight:${weight};src:url(data:font/woff2;base64,${data}) format('woff2')}`
  }).join('\n')

const browser = await launch(WHO)

if (only !== 'banners') {
  const page = await browser.newPage({ deviceScaleFactor: 1 })
  for (const { dir, name, svg, sizes, circles = [], transparent = false } of MARKS) {
    const svgDir = dir === 'icon' ? path.join(out, 'icon/svg') : path.join(out, dir)
    const pngDir = dir === 'icon' ? path.join(out, 'icon/png') : path.join(out, dir)
    mkdirSync(svgDir, { recursive: true })
    mkdirSync(pngDir, { recursive: true })
    writeFileSync(path.join(svgDir, `${name}.svg`), svg)
    for (const size of sizes) await drawSvg(page, svg, size, path.join(pngDir, `${name}-${size}.png`), { transparent, who: WHO })
    for (const size of circles) await drawSvg(page, svg, size, path.join(pngDir, `${name}-circle-${size}.png`), { circle: true, who: WHO })
    console.log(`${WHO}: wrote brand/${dir} ${name}.svg and ${sizes.length + circles.length} PNGs`)
  }
  await page.close()
}

if (only !== 'mark') {
  const { css, banners } = buildBanners(tokens, paints)
  const doc = (html) => `<!doctype html><meta charset="utf-8"><style>${fontCss()}\nhtml,body{margin:0}${css}</style>${html}`
  mkdirSync(path.join(out, 'banners'), { recursive: true })
  for (const scale of [2, 1]) {
    const page = await browser.newPage({ viewport: { width: BANNER_WIDTH, height: BANNER_HEIGHT }, deviceScaleFactor: scale })
    for (const [i, banner] of banners.entries()) {
      await page.setContent(doc(banner.html), { waitUntil: 'load' })
      const loaded = await page.evaluate(async (faces) => {
        await Promise.all(faces.map(([family, weight]) => document.fonts.load(`${weight} 20px "${family}"`)))
        await document.fonts.ready
        return faces.every(([family, weight]) => document.fonts.check(`${weight} 20px "${family}"`))
      }, FACES)
      if (!loaded) throw new Error(`${WHO}: the fonts did not load for ${banner.key}`)
      // Nothing may run out of its box: a tile, a card, the ledger.
      const spill = await page.evaluate(() =>
        [...document.querySelectorAll('.eb-tile, .eb-ck, .eb-lg')].filter((el) => el.scrollWidth > el.clientWidth + 1 || el.scrollHeight > el.clientHeight + 1).length,
      )
      if (spill) throw new Error(`${WHO}: ${spill} box(es) overflow in ${banner.key}`)
      const file = `banner-${i + 1}-${banner.key}-${BANNER_WIDTH * scale}x${BANNER_HEIGHT * scale}.png`
      await page.screenshot({ path: path.join(out, 'banners', file) })
      console.log(`${WHO}: wrote brand/banners/${file}`)
    }
    await page.close()
  }
}

await browser.close()
