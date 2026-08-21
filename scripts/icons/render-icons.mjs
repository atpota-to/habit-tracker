// Render the PWA raster icons from the SVG masters in this directory.
//
//   node scripts/icons/render-icons.mjs
//
// Needs `playwright` importable (npm i --no-save playwright) plus a Chromium —
// its own download, or an existing binary via PW_CHROMIUM=/path/to/chromium.
// Outputs into public/: pwa-192.png, pwa-512.png, pwa-maskable-512.png,
// apple-touch-icon.png (180, from the maskable art — iOS rounds the corners
// itself, and the safe-zone inset keeps cells clear of its superellipse).
//
// The SVGs are the source of truth (day-paper tokens from public/theme.css);
// edit those, re-run this, commit both.

import { chromium } from 'playwright'
import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import path from 'node:path'

const here = path.dirname(fileURLToPath(import.meta.url))
const pub = path.resolve(here, '../../public')

const JOBS = [
  { svg: 'icon.svg', out: 'pwa-512.png', size: 512 },
  { svg: 'icon.svg', out: 'pwa-192.png', size: 192 },
  { svg: 'icon-maskable.svg', out: 'pwa-maskable-512.png', size: 512 },
  { svg: 'icon-maskable.svg', out: 'apple-touch-icon.png', size: 180 },
]

const browser = await chromium.launch(
  process.env.PW_CHROMIUM ? { executablePath: process.env.PW_CHROMIUM } : {},
)
const page = await browser.newPage({ deviceScaleFactor: 1 })

for (const { svg, out, size } of JOBS) {
  const markup = readFileSync(path.join(here, svg), 'utf8')
  await page.setViewportSize({ width: size, height: size })
  await page.setContent(
    `<!doctype html><style>html,body{margin:0;padding:0}svg{display:block;width:${size}px;height:${size}px}</style>${markup}`,
  )
  await page.screenshot({ path: path.join(pub, out) })
  console.log(`render-icons: wrote public/${out} (${size}×${size} from ${svg})`)
}

await browser.close()
