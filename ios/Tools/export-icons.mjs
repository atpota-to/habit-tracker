#!/usr/bin/env node
/**
 * ios/Tools/export-icons.mjs: Concept D's tracker glyphs as the app's image
 * sets, drawn from the web's own icons so no path is copied by hand
 * (docs/ios/port/10-design-system.md §7; 00-conventions §1.1).
 *
 *   node ios/Tools/export-icons.mjs       (from the repo root, Node 22)
 *
 * Run it after changing src/ui/icons.jsx or src/utils/trackerGlyph.js'
 * TRACKER_GLYPHS, and commit what it writes with that change. It is
 * deterministic and idempotent: a file whose bytes would not change is left
 * alone, so a second run writes nothing.
 *
 * It bundles icons.jsx with React's own server renderer (esbuild and
 * react-dom, both already in the web's node_modules), renders
 * `<Icons.<name> size={24} />` for each of TRACKER_GLYPHS and takes the markup
 * as it stands: the glyph's own stroke width, caps, joins and any stroke
 * width of a part's own (the mood's eyes). Only what a template image can't
 * use changes: `currentColor` becomes #000 (the app tints it), React's
 * accessibility attributes go, and the root gains its xmlns.
 *
 * What it writes, under ios/Tracker/Resources/Icons.xcassets/, a catalogue
 * of its own that the app and its widgets both compile:
 *
 *   Contents.json                         the catalogue
 *   Icon-<name>.imageset/Icon-<name>.svg  the glyph on its 24-point grid
 *   Icon-<name>.imageset/Contents.json    "Preserve Vector Data" and "Render
 *                                         As: Template Image"
 *
 * It owns the `Icon-` sets there: one whose glyph is gone is removed. The UI
 * glyphs (check, plus, bell, …) are SF Symbols on iOS and are not exported;
 * the app's ConceptIcon names both, and ConceptIconTests asserts that every
 * GlyphName has an image set.
 */

import { existsSync, mkdirSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs'
import { createRequire } from 'node:module'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { build } from 'esbuild'

const SELF = fileURLToPath(import.meta.url)
const ROOT = resolve(dirname(SELF), '../..')
const ICONS_JSX = 'src/ui/icons.jsx'
const GLYPHS_JS = 'src/utils/trackerGlyph.js'
const OUT = 'ios/Tracker/Resources/Icons.xcassets'
const PREFIX = 'Icon-'
const SIZE = 24

function fail(message) {
  console.error(`export-icons: ${message}`)
  process.exit(1)
}

/** icons.jsx and React's renderer, compiled together and evaluated. */
async function loadIcons() {
  const bundle = await build({
    stdin: {
      contents: [
        `export { Icons } from './${ICONS_JSX}'`,
        `export { createElement } from 'react'`,
        `export { renderToStaticMarkup } from 'react-dom/server'`,
      ].join('\n'),
      resolveDir: ROOT,
      loader: 'js',
    },
    bundle: true,
    write: false,
    format: 'cjs',
    platform: 'node',
    jsx: 'automatic',
    logLevel: 'error',
    define: { 'process.env.NODE_ENV': '"production"' },
  })
  const module = { exports: {} }
  new Function('module', 'exports', 'require', bundle.outputFiles[0].text)(
    module,
    module.exports,
    createRequire(import.meta.url),
  )
  return module.exports
}

/** The rendered glyph as a standalone SVG file a template image set can hold. */
function svgFile(name, markup) {
  if (!markup.startsWith('<svg ') || (markup.match(/<svg/g) || []).length !== 1) fail(`Icons.${name} didn't render as one svg`)
  const svg = markup
    .replace(/ aria-hidden="true"/, '')
    .replace(/ focusable="false"/, '')
    .replaceAll('currentColor', '#000')
    .replace('<svg ', '<svg xmlns="http://www.w3.org/2000/svg" ')
  if (!svg.includes(`width="${SIZE}" height="${SIZE}" viewBox="0 0 ${SIZE} ${SIZE}"`)) fail(`Icons.${name} isn't on the ${SIZE}px grid`)
  // Anything a catalog's SVG reader might drop without a word stops the tool.
  const allowed = new Set(['svg', 'path', 'circle', 'rect'])
  for (const [, tag] of svg.matchAll(/<([a-zA-Z]+)/g)) if (!allowed.has(tag)) fail(`Icons.${name} draws a <${tag}>; check that Xcode reads it, then allow it here`)
  if (/ (class|style)=/.test(svg)) fail(`Icons.${name} is styled by CSS, which the image set can't carry`)
  return `${svg}\n`
}

const json = (value) => `${JSON.stringify(value, null, 2).replace(/^(\s*"[^"]*"):/gm, '$1 :')}\n`
const INFO = { author: 'xcode', version: 1 }

const { Icons, createElement, renderToStaticMarkup } = await loadIcons()
const { TRACKER_GLYPHS } = await import(pathToFileURL(join(ROOT, GLYPHS_JS)).href)
if (!Array.isArray(TRACKER_GLYPHS) || !TRACKER_GLYPHS.length) fail(`${GLYPHS_JS} no longer exports TRACKER_GLYPHS`)

const files = { [`${OUT}/Contents.json`]: json({ info: INFO }) }
for (const name of TRACKER_GLYPHS) {
  if (!Icons[name]) fail(`${ICONS_JSX} has no "${name}", which ${GLYPHS_JS} names`)
  const set = `${OUT}/${PREFIX}${name}.imageset`
  const file = `${PREFIX}${name}.svg`
  files[`${set}/${file}`] = svgFile(name, renderToStaticMarkup(createElement(Icons[name], { size: SIZE })))
  files[`${set}/Contents.json`] = json({
    images: [{ filename: file, idiom: 'universal' }],
    info: INFO,
    properties: { 'preserves-vector-representation': true, 'template-rendering-intent': 'template' },
  })
}

let wrote = 0
for (const [path, text] of Object.entries(files)) {
  const abs = join(ROOT, path)
  if (existsSync(abs) && readFileSync(abs, 'utf8') === text) continue
  mkdirSync(dirname(abs), { recursive: true })
  writeFileSync(abs, text)
  wrote++
  console.log(`  wrote      ${path} (${Buffer.byteLength(text)} bytes)`)
}

let removed = 0
const kept = new Set(TRACKER_GLYPHS.map((name) => `${PREFIX}${name}.imageset`))
for (const entry of readdirSync(join(ROOT, OUT))) {
  if (!entry.startsWith(PREFIX) || !entry.endsWith('.imageset') || kept.has(entry)) continue
  rmSync(join(ROOT, OUT, entry), { recursive: true })
  removed++
  console.log(`  removed    ${OUT}/${entry}`)
}
console.log(`export-icons: ${TRACKER_GLYPHS.length} tracker glyphs, ${Object.keys(files).length} files, ${wrote} written, ${removed} removed`)
