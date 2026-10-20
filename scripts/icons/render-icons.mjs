// Render the PWA raster icons from the SVG masters in this directory.
//
//   node scripts/icons/render-icons.mjs
//
// Needs playwright (a local dev dependency or a global install; found the way
// scripts/preview/shoot.mjs finds it) and a Chromium: its own download, or an
// existing binary via PW_CHROMIUM=/path/to/chrome.
//
// Outputs into public/:
//   pwa-512.png, pwa-192.png   icon.svg, purpose 'any': the rounded tile on a
//                              transparent ground (RGBA)
//   pwa-maskable-512.png       icon-maskable.svg: the full-bleed tile, the
//                              dot sized for Android's crop
//   apple-touch-icon.png       180, from icon-apple.svg: the opaque
//                              full-bleed tile (iOS rounds the corners itself
//                              and fills transparency with black) with the
//                              dot sized for the whole square, which iOS shows
//   pwa-badge-96.png           badge.svg: the white silhouette on transparent
//                              that public/sw-push.js shows as BADGE
//
// The SVGs are the source of truth (colours from src/ui/tokens.css, named in
// each file); edit those, re-run this, commit both.

import { readFileSync } from 'node:fs'
import { execSync } from 'node:child_process'
import { createRequire } from 'node:module'
import { fileURLToPath } from 'node:url'
import path from 'node:path'

const here = path.dirname(fileURLToPath(import.meta.url))
const root = path.resolve(here, '../..')
const pub = path.join(root, 'public')

const JOBS = [
  { svg: 'icon.svg', out: 'pwa-512.png', size: 512, transparent: true },
  { svg: 'icon.svg', out: 'pwa-192.png', size: 192, transparent: true },
  { svg: 'icon-maskable.svg', out: 'pwa-maskable-512.png', size: 512 },
  { svg: 'icon-apple.svg', out: 'apple-touch-icon.png', size: 180 },
  { svg: 'badge.svg', out: 'pwa-badge-96.png', size: 96, transparent: true },
]

// Playwright may be a local dependency or only installed globally.
function loadPlaywright() {
  const roots = [path.join(root, 'node_modules/')]
  try {
    roots.push(path.join(execSync('npm root -g', { encoding: 'utf8' }).trim(), '/'))
  } catch {}
  roots.push('/opt/node22/lib/node_modules/', '/usr/lib/node_modules/', '/usr/local/lib/node_modules/')
  for (const dir of roots) {
    for (const pkg of ['playwright', 'playwright-core']) {
      try {
        const mod = createRequire(dir)(pkg)
        if (mod?.chromium) return mod
      } catch {}
    }
  }
  throw new Error('render-icons: could not find playwright (npm i -D playwright-core, or npm i -g playwright)')
}

const { chromium } = loadPlaywright()
const browser = await chromium.launch(
  process.env.PW_CHROMIUM ? { executablePath: process.env.PW_CHROMIUM } : {},
)
const page = await browser.newPage({ deviceScaleFactor: 1 })

for (const { svg, out, size, transparent = false } of JOBS) {
  // Drawn as an <img>, as a browser draws an .svg file: the XML parser is
  // strict there (an inline <svg> in HTML forgives what a file can't, such as
  // a double hyphen in a comment), so a broken master fails here.
  const src = `data:image/svg+xml;base64,${readFileSync(path.join(here, svg)).toString('base64')}`
  await page.setViewportSize({ width: size, height: size })
  await page.setContent(
    `<!doctype html><style>html,body{margin:0;padding:0;background:transparent}img{display:block;width:${size}px;height:${size}px}</style><img src="${src}" alt="">`,
  )
  const ok = await page.$eval('img', (img) => img.decode().then(() => img.naturalWidth > 0, () => false))
  if (!ok) throw new Error(`render-icons: ${svg} did not load as an image (is it well-formed XML?)`)
  await page.screenshot({ path: path.join(pub, out), omitBackground: transparent })
  console.log(`render-icons: wrote public/${out} (${size}×${size} from ${svg}${transparent ? ', transparent' : ''})`)
}

await browser.close()
