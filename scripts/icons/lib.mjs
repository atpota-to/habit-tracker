// Shared by render-icons.mjs and scripts/brand/render-brand.mjs: finding
// Playwright, the tokens (and the mark's paints) read from tokens.css, and an
// SVG drawn to a PNG the way a browser draws an .svg file.

import { readFileSync } from 'node:fs'
import { execSync } from 'node:child_process'
import { createRequire } from 'node:module'
import { fileURLToPath } from 'node:url'
import path from 'node:path'

export const root = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../..')

// Playwright may be a local dependency or only installed globally.
export function loadPlaywright(who = 'render-icons') {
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
  throw new Error(`${who}: could not find playwright (npm i -D playwright-core, or npm i -g playwright)`)
}

export async function launch(who) {
  const { chromium } = loadPlaywright(who)
  return chromium.launch(process.env.PW_CHROMIUM ? { executablePath: process.env.PW_CHROMIUM } : {})
}

// src/ui/tokens.css as two readers, so a script outside src/ types no colour
// twice: light(name) is --name on :root, dark(name) its value in dark (the
// light one where dark doesn't change it). Values as written; a var() is not
// followed.
export function readTokens() {
  const css = readFileSync(path.join(root, 'src/ui/tokens.css'), 'utf8').replace(/\/\*[\s\S]*?\*\//g, '')
  const split = css.indexOf(':root[data-theme="dark"]')
  if (split < 0) throw new Error('readTokens: no dark block in tokens.css')
  const find = (block, name) => block.match(new RegExp(`(?<![\\w-])--${name}:\\s*([^;]+);`))?.[1].trim() ?? null
  const light = (name) => {
    const v = find(css.slice(0, split), name)
    if (v == null) throw new Error(`readTokens: --${name} is not in tokens.css`)
    return v
  }
  const dark = (name) => find(css.slice(split), name) ?? light(name)
  return { light, dark }
}

// The mark's paints for brandMark.js#markSvg: the --brand-* tokens and the
// tile (--checkin), with the tile in dark and the ring a solid gets there
// (--solid-ring) for a file that follows the device's scheme.
export function markPaints({ light, dark } = readTokens()) {
  return {
    paints: {
      tile: light('checkin'),
      sheet: light('brand-sheet'),
      paper: light('brand-paper'),
      paperFar: light('brand-paper-far'),
      cell: light('brand-cell'),
      brick: light('brand-brick'),
      mustard: light('brand-mustard'),
      moss: light('brand-moss'),
      slate: light('brand-slate'),
      plum: light('brand-plum'),
      shadow: light('brand-shadow'),
    },
    dark: { tile: dark('checkin'), ring: dark('solid-ring') },
  }
}

// Drawn as an <img>, as a browser draws an .svg file: the XML parser is
// strict there (an inline <svg> in HTML forgives what a file can't, such as
// a double hyphen in a comment), so a broken drawing fails here.
// `out` null draws it and keeps nothing: a check that the file loads.
export async function drawSvg(page, svg, size, out, { transparent = false, circle = false, who = 'render-icons', name = out ? path.basename(out) : 'the drawing' } = {}) {
  const src = `data:image/svg+xml;base64,${Buffer.from(svg).toString('base64')}`
  await page.setViewportSize({ width: size, height: size })
  await page.setContent(
    `<!doctype html><style>html,body{margin:0;padding:0;background:transparent}img{display:block;width:${size}px;height:${size}px${circle ? ';border-radius:50%' : ''}}</style><img src="${src}" alt="">`,
  )
  const ok = await page.$eval('img', (img) => img.decode().then(() => img.naturalWidth > 0, () => false))
  if (!ok) throw new Error(`${who}: ${name} did not load as an image (is it well-formed XML?)`)
  if (out) await page.screenshot({ path: out, omitBackground: transparent || circle })
}
