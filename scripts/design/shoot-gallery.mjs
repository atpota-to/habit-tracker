#!/usr/bin/env node
// Screenshot the Concept D UI gallery (ui-gallery.html) section by section.
//
//   node scripts/design/shoot-gallery.mjs                 every section
//   node scripts/design/shoot-gallery.mjs '^00|Button'    sections matching a regex
//   node scripts/design/shoot-gallery.mjs Tokens --size phone --theme dark
//   GALLERY_URL=http://localhost:3000/ui-gallery.html node scripts/design/shoot-gallery.mjs
//
// Each section is shot full page at phone (390 wide, 2x, touch) and desktop
// (1280 wide, 1x), in light and dark, to
// scripts/design/out/gallery/<section>-<size>-<theme>.png (git-ignored).
// Without GALLERY_URL it starts its own Vite dev server on a free port.
//
// A shot fails, and the script exits 1, on any console error, console warning
// or page error (React warnings included: the gallery runs in StrictMode; the
// primitives' dev warnings too, such as a colour that is not a label id), a failed or
// external request, the web fonts not loading, or a page wider than the
// viewport. Read the PNGs and compare them with docs/design/artboards/png/.
import { createRequire } from 'node:module'
import { execSync } from 'node:child_process'
import { mkdirSync, readdirSync, writeFileSync } from 'node:fs'
import { createServer as createNetServer } from 'node:net'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const HERE = dirname(fileURLToPath(import.meta.url))
const ROOT = resolve(HERE, '../..')
const OUT = join(ROOT, 'scripts/design/out/gallery')

const args = process.argv.slice(2)
const flag = (name, fallback) => {
  const i = args.indexOf(name)
  return i >= 0 ? args[i + 1] : fallback
}
const positional = args.filter((a, i) => !a.startsWith('--') && !['--size', '--theme'].includes(args[i - 1]))
const pattern = new RegExp(positional[0] || '.', 'i')
const SIZES = {
  phone: { width: 390, height: 844, deviceScaleFactor: 2, isMobile: true, hasTouch: true },
  desktop: { width: 1280, height: 900, deviceScaleFactor: 1, isMobile: false, hasTouch: false },
}
const pick = (value, all) => (value && value !== 'both' ? value.split(',') : all)
const sizes = pick(flag('--size'), Object.keys(SIZES))
const themes = pick(flag('--theme'), ['light', 'dark'])
for (const s of sizes) if (!SIZES[s]) throw new Error(`Unknown --size ${s} (phone, desktop or both)`)
for (const t of themes) if (!['light', 'dark'].includes(t)) throw new Error(`Unknown --theme ${t} (light, dark or both)`)

// Same lookup as scripts/design/shoot-artboards.mjs and scripts/preview/shoot.mjs.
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

function freePort() {
  return new Promise((res, rej) => {
    const srv = createNetServer()
    srv.unref()
    srv.on('error', rej)
    srv.listen(0, '127.0.0.1', () => {
      const { port } = srv.address()
      srv.close(() => res(port))
    })
  })
}

const sections = readdirSync(join(ROOT, 'src/ui/gallery/sections'))
  .filter((f) => f.endsWith('.jsx'))
  .map((f) => f.replace(/\.jsx$/, ''))
  .sort()
  .filter((name) => pattern.test(name))
if (!sections.length) {
  console.error('No gallery sections match', pattern)
  process.exit(1)
}

let vite = null
let base = process.env.GALLERY_URL
if (!base) {
  const { createServer } = await import('vite')
  const port = await freePort()
  vite = await createServer({
    root: ROOT,
    configFile: join(ROOT, 'vite.config.js'),
    logLevel: 'warn',
    clearScreen: false,
    // Its own dep cache, so it never fights a running `npm run dev`.
    cacheDir: join(ROOT, 'node_modules/.vite-gallery'),
    optimizeDeps: {
      entries: ['ui-gallery.html'],
      include: ['react', 'react/jsx-dev-runtime', 'react-dom', 'react-dom/client'],
    },
    server: { host: '127.0.0.1', port, strictPort: true, hmr: false, open: false },
  })
  await vite.listen()
  base = `http://127.0.0.1:${port}/ui-gallery.html`
}
const origin = new URL(base).origin

mkdirSync(OUT, { recursive: true })
const { chromium } = loadPlaywright()
const browser = await chromium.launch()
let failed = 0

// Playwright's fullPage capture drops touch emulation while it captures, so
// (hover: none) and (pointer: coarse) stop matching and [data-kbd] hints
// reappear. For touch sizes, grow a mobile viewport to the page height over
// CDP instead and capture that viewport.
async function touchFullPage(ctx, tab, size, file) {
  const { width, deviceScaleFactor } = SIZES[size]
  const cdp = await ctx.newCDPSession(tab)
  let height = 0
  for (let i = 0; i < 4; i++) {
    const next = await tab.evaluate(() => document.documentElement.scrollHeight)
    if (next === height) break
    height = next
    await cdp.send('Emulation.setDeviceMetricsOverride', { width, height, deviceScaleFactor, mobile: true })
    await cdp.send('Emulation.setTouchEmulationEnabled', { enabled: true, maxTouchPoints: 5 })
    await tab.waitForTimeout(50)
  }
  const { data } = await cdp.send('Page.captureScreenshot', { format: 'png' })
  writeFileSync(file, Buffer.from(data, 'base64'))
}

async function shoot(section, size, theme) {
  const ctx = await browser.newContext({
    viewport: { width: SIZES[size].width, height: SIZES[size].height },
    deviceScaleFactor: SIZES[size].deviceScaleFactor,
    isMobile: SIZES[size].isMobile,
    hasTouch: SIZES[size].hasTouch,
    colorScheme: theme,
    reducedMotion: 'reduce',
  })
  const tab = await ctx.newPage()
  const problems = []
  tab.on('console', (m) => {
    if (m.type() === 'error' || m.type() === 'warning') problems.push(`console ${m.type()}: ${m.text()}`)
  })
  tab.on('pageerror', (e) => problems.push(`page error: ${e.message}`))
  tab.on('requestfailed', (r) => problems.push(`request failed: ${r.url()} (${r.failure()?.errorText})`))
  tab.on('response', (r) => {
    if (r.status() >= 400) problems.push(`HTTP ${r.status()}: ${r.url()}`)
  })
  // The new UI self-hosts everything; any external request is a bug.
  await tab.route(
    (url) => url.origin !== origin && url.protocol !== 'data:',
    (route) => {
      problems.push(`external request: ${route.request().url()}`)
      return route.abort()
    },
  )

  const url = `${base}?section=${encodeURIComponent(section)}&theme=${theme}`
  await tab.goto(url, { waitUntil: 'load', timeout: 60000 })
  await tab
    .waitForFunction(() => document.documentElement.dataset.galleryReady === '1', null, { timeout: 30000 })
    .catch(() => problems.push('the gallery never signalled ready'))
  await tab.evaluate(() => document.fonts.ready)
  await tab.waitForTimeout(150)

  const facts = await tab.evaluate(() => ({
    theme: document.documentElement.getAttribute('data-theme'),
    width: document.documentElement.scrollWidth,
    fonts: [...document.fonts].filter((f) => f.status === 'loaded').map((f) => f.family.replace(/["']/g, '')),
  }))
  if (facts.theme !== theme) problems.push(`data-theme is ${facts.theme}, expected ${theme}`)
  for (const family of ['Gabarito', 'Rethink Sans'])
    if (!facts.fonts.includes(family)) problems.push(`web font ${family} did not load`)
  if (facts.width > SIZES[size].width)
    problems.push(`page is ${facts.width}px wide, wider than the ${SIZES[size].width}px viewport`)

  const file = join(OUT, `${section}-${size}-${theme}.png`)
  if (SIZES[size].hasTouch) await touchFullPage(ctx, tab, size, file)
  else await tab.screenshot({ path: file, fullPage: true })
  await ctx.close()

  const label = `${section}-${size}-${theme}`
  if (problems.length) {
    failed++
    console.log(`${label} FAIL`)
    for (const p of [...new Set(problems)]) console.log(`  ${p}`)
  } else {
    console.log(`${label} ok`)
  }
}

try {
  // Warm the dev server (first compile, dep optimisation) before timing shots.
  if (vite) {
    const warm = await browser.newPage()
    await warm.goto(`${base}?section=${encodeURIComponent(sections[0])}`, { waitUntil: 'load', timeout: 120000 }).catch(() => {})
    await warm.waitForFunction(() => document.documentElement.dataset.galleryReady === '1', null, { timeout: 60000 }).catch(() => {})
    await warm.close()
  }
  for (const section of sections) for (const size of sizes) for (const theme of themes) await shoot(section, size, theme)
} finally {
  await browser.close()
  if (vite) await vite.close()
}
console.log(`wrote ${OUT}`)
process.exit(failed ? 1 : 0)
