#!/usr/bin/env node
// Render the Concept D reference artboards (docs/design/artboards/*.dc.html)
// to PNG, so a session building a screen can read the reference next to its
// own preview-harness shot (scripts/preview/shoot.mjs).
//
// The .dc.html files were authored for a design canvas whose runtime
// (support.js) is not in this repo. This script approximates it: it drops the
// runtime tag, expands the one <sc-for> loop the artboards use (the 1 to 5
// rating scale, left to right) and drops event handlers. Fonts come from Google
// Fonts, so the machine needs network access (HTTPS_PROXY is honoured).
//
//   node scripts/design/shoot-artboards.mjs              all artboards
//   node scripts/design/shoot-artboards.mjs '^D2'        names matching a regex
//   node scripts/design/shoot-artboards.mjs --out docs/design/artboards/png
//
// Phone artboards (D*) are shot at 390x844. Desktop artboards (DD*) are shot
// full-page at 1440 wide, and at 390 wide with touch emulation (-phone) to
// check the narrow layout. Output defaults to scripts/design/out/ (ignored).
import { createRequire } from 'node:module'
import { execSync } from 'node:child_process'
import { mkdirSync, readdirSync, readFileSync, writeFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const HERE = dirname(fileURLToPath(import.meta.url))
const ROOT = resolve(HERE, '../..')
const SRC = join(ROOT, 'docs/design/artboards')

const args = process.argv.slice(2)
const outIdx = args.indexOf('--out')
const OUT = resolve(ROOT, outIdx >= 0 ? args[outIdx + 1] : 'scripts/design/out')
const pattern = new RegExp(args.find((a, i) => !a.startsWith('--') && args[i - 1] !== '--out') || '.')

// Same lookup as scripts/preview/shoot.mjs: a local dep, or a global install.
function loadPlaywright() {
  const roots = [join(ROOT, 'node_modules/')]
  try {
    roots.push(join(execSync('npm root -g', { encoding: 'utf8' }).trim(), '/'))
  } catch {}
  roots.push('/opt/node22/lib/node_modules/', '/usr/lib/node_modules/', '/usr/local/lib/node_modules/')
  for (const root of roots) {
    for (const pkg of ['playwright', 'playwright-core']) {
      try {
        const mod = createRequire(root)(pkg)
        if (mod?.chromium) return mod
      } catch {}
    }
  }
  throw new Error('Could not find playwright. Install it locally (`npm i -D playwright-core`) or globally.')
}

const SCALE = [
  [1, 'Awful'],
  [2, 'Low'],
  [3, 'Okay'],
  [4, 'Good'],
  [5, 'Great'],
]

function prep(html) {
  html = html.replace('<script src="./support.js"></script>', '')
  html = html.replace(/<sc-for[^>]*>([\s\S]*?)<\/sc-for>/g, (_, tpl) =>
    SCALE.map(([v, label]) =>
      tpl.replace(/\{\{\s*o\.(\w+)\s*\}\}/g, (__, k) =>
        ({ v, label, checked: 'false', bg: 'rgba(255,255,255,.14)', fg: '#FFFFFF' })[k] ?? '',
      ),
    ).join(''),
  )
  html = html.replace(/onClick="[^"]*"/g, '')
  html = html.replace('<x-dc>', '<x-dc style="display:contents">').replace('<helmet>', '<helmet style="display:contents">')
  return html
}

const files = readdirSync(SRC).filter((f) => f.endsWith('.dc.html') && pattern.test(f)).sort()
if (!files.length) {
  console.error('No artboards match', pattern)
  process.exit(1)
}
const tmp = join(ROOT, 'scripts/design/out/.html')
mkdirSync(tmp, { recursive: true })

const { chromium } = loadPlaywright()
const proxy = process.env.HTTPS_PROXY ? { server: process.env.HTTPS_PROXY } : undefined
const browser = await chromium.launch({ proxy })
let failed = 0
for (const f of files) {
  const name = f.replace('.dc.html', '')
  const page = join(tmp, `${name}.html`)
  writeFileSync(page, prep(readFileSync(join(SRC, f), 'utf8')))
  const shots = name.startsWith('DD')
    ? [
        { w: 1440, h: 960, scale: 1, full: true, suffix: '' },
        { w: 390, h: 844, scale: 1, full: false, touch: true, suffix: '-phone' },
      ]
    : [{ w: 390, h: 844, scale: 1, full: false, suffix: '' }]
  for (const s of shots) {
    const ctx = await browser.newContext({
      viewport: { width: s.w, height: s.h },
      deviceScaleFactor: s.scale,
      isMobile: !!s.touch,
      hasTouch: !!s.touch,
    })
    const tab = await ctx.newPage()
    await tab.goto('file://' + page, { waitUntil: 'load', timeout: 30000 }).catch(() => {})
    await tab.evaluate(() => document.fonts.ready)
    await tab.waitForTimeout(400)
    const fonts = await tab.evaluate(() => [...document.fonts].filter((x) => x.status === 'loaded').length)
    const width = await tab.evaluate(() => document.documentElement.scrollWidth)
    await tab.screenshot({ path: join(OUT, `${name}${s.suffix}.png`), fullPage: s.full })
    const warn = []
    if (!fonts) warn.push('web fonts did not load')
    if (width > s.w) warn.push(`page is ${width}px wide, wider than the ${s.w}px viewport`)
    if (warn.length) failed++
    console.log(`${name}${s.suffix}`, warn.length ? 'WARN ' + warn.join('; ') : 'ok')
    await ctx.close()
  }
}
await browser.close()
console.log(`wrote ${OUT}`)
process.exit(failed ? 1 : 0)
