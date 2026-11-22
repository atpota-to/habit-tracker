#!/usr/bin/env node
/**
 * export-icons: writes the tracker glyphs the app draws as template vector
 * assets, from the web's own icon set (10 §7, 00 §1.1). A tracker wears the
 * same line glyph on iOS as on the web; every other icon is an SF Symbol and
 * has no asset (I-27). The outputs are committed. Run it from the repo root
 * after changing a file it reads, and commit what changes.
 *
 *   node ios/Tools/export-icons.mjs            write every output
 *   node ios/Tools/export-icons.mjs --check    write nothing; exit 1 if an output is missing, stale or stray
 *   node ios/Tools/export-icons.mjs --list     print every glyph, its stroke width and its image set
 *
 * READS
 *   src/utils/trackerGlyph.js   TRACKER_GLYPHS: the names a tracker can wear,
 *                               which are TrackerKit's GlyphName cases. The
 *                               app draws Image("Icon-<name>") for each.
 *   src/ui/icons.jsx            Icons.<name>: how each one is drawn.
 *
 * WRITES, under ios/Tracker/Resources/Assets.xcassets/Icons/
 *   Contents.json                              the folder, a plain group (no
 *                                              namespace, so the asset's name
 *                                              is "Icon-run", not "Icons/…")
 *   Icon-<name>.imageset/Icon-<name>.svg       the glyph on the 24 grid
 *   Icon-<name>.imageset/Contents.json         one universal vector, Preserve
 *                                              Vector Data, Render As Template
 *
 * HOW. icons.jsx is bundled with esbuild (as the check scripts bundle JSX)
 * and each component is rendered by React's own server renderer at size 24
 * with no other prop, so the svg is what the web draws: the glyph's default
 * stroke width, its caps and joins, a part's own stroke-width where it has
 * one. The markup is then made to stand alone: the xmlns is added,
 * currentColor becomes #000 (a template image keeps only the alpha), and the
 * two attributes that are for a browser (aria-hidden, focusable) go.
 *
 * The tool stops rather than write something an asset catalog cannot draw
 * the way a browser does: a glyph off the 24 grid, an element outside the
 * basic shapes, text, a class or a style. A second run changes nothing:
 * nothing here reads the clock, the zone or the locale.
 */

import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const SELF = fileURLToPath(import.meta.url)
const ROOT = path.resolve(path.dirname(SELF), '../..')

const ICONS_JSX = 'src/ui/icons.jsx'
const GLYPHS_JS = 'src/utils/trackerGlyph.js'
const DEST = 'ios/Tracker/Resources/Assets.xcassets/Icons'

const GRID = 24 // icons.jsx draws every glyph on one 24px grid
const INK = '#000'
const SHAPES = new Set(['g', 'path', 'circle', 'ellipse', 'rect', 'line', 'polyline', 'polygon'])
const BROWSER_ONLY = new Set(['aria-hidden', 'focusable'])

// An error the tool words itself; it is printed without a stack trace.
class ExportError extends Error {}
const fail = (message) => {
  throw new ExportError(message)
}
const told = (err) => (err instanceof ExportError ? err.message : String(err?.stack || err))

/* ---- reading the web's icons ------------------------------------------------ */

// icons.jsx with React and its server renderer, bundled and imported: JSX
// does not run under plain Node. server.browser is the build with no Node
// built-ins, so the bundle imports nothing and loads from a data: URL.
async function loadIcons() {
  let esbuild
  try {
    esbuild = await import('esbuild')
  } catch {
    fail('esbuild is not installed. Run npm install in the repo root (Vite brings it).')
  }
  const entry = `
    import { createElement } from 'react'
    import { renderToStaticMarkup } from 'react-dom/server.browser'
    import { Icons } from './${ICONS_JSX}'
    export const names = Object.keys(Icons)
    export const render = (name, props) => renderToStaticMarkup(createElement(Icons[name], props))
  `
  let out
  try {
    out = await esbuild.build({
      stdin: { contents: entry, resolveDir: ROOT, loader: 'js' },
      bundle: true,
      write: false,
      format: 'esm',
      platform: 'node',
      jsx: 'automatic',
      logLevel: 'silent',
      define: { 'process.env.NODE_ENV': '"production"' },
    })
  } catch (err) {
    fail(`${ICONS_JSX} did not bundle:\n${err.message}`)
  }
  return import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
}

/* ---- markup to a tree ------------------------------------------------------- */

const ENTITIES = { '&quot;': '"', '&amp;': '&', '&#x27;': "'", '&lt;': '<', '&gt;': '>' }
const unescape = (s, where) =>
  s.replace(/&[^;&\s]*;?/g, (e) => ENTITIES[e] ?? fail(`${where}: the markup has ${e}, which this tool does not read`))
const escape = (s) => s.replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/"/g, '&quot;')

// React's static markup for an svg: tags and double-quoted attributes, every
// element closed, no text. Anything else stops the glyph.
function parse(markup, where) {
  const tag = /<(\/?)([A-Za-z][A-Za-z0-9]*)((?:\s+[A-Za-z_:][-A-Za-z0-9_:.]*="[^"<]*")*)\s*(\/?)>/y
  const attr = /([A-Za-z_:][-A-Za-z0-9_:.]*)="([^"<]*)"/g
  const stack = []
  let root = null
  let at = 0
  while (at < markup.length) {
    tag.lastIndex = at
    const m = tag.exec(markup)
    if (!m) fail(`${where}: cannot read the markup at "${markup.slice(at, at + 40)}" (text, or something that is not a tag)`)
    at = tag.lastIndex
    const [, closing, name, attrText, selfClosing] = m
    if (closing) {
      const open = stack.pop()
      if (!open || open.name !== name || attrText || selfClosing) fail(`${where}: </${name}> closes nothing`)
      continue
    }
    if (root && !stack.length) fail(`${where}: the markup has more than one root`)
    const node = { name, attrs: [], children: [] }
    for (const a of attrText.matchAll(attr)) node.attrs.push([a[1], unescape(a[2], where)])
    if (stack.length) stack.at(-1).children.push(node)
    else root = node
    if (!selfClosing) stack.push(node)
  }
  if (stack.length || !root) fail(`${where}: the markup ends inside <${stack.at(-1)?.name || 'nothing'}>`)
  return root
}

/* ---- the tree as a standalone svg ------------------------------------------- */

// The svg an asset catalog can hold: no browser attributes, no stylesheet,
// the ink spelled out, basic shapes only.
function standalone(root, where) {
  const get = (node, key) => node.attrs.find(([k]) => k === key)?.[1]
  if (root.name !== 'svg') fail(`${where} renders <${root.name}>, not an svg`)
  if (get(root, 'viewBox') !== `0 0 ${GRID} ${GRID}`) fail(`${where} is drawn on viewBox "${get(root, 'viewBox')}", not the ${GRID} grid`)
  if (get(root, 'width') !== String(GRID) || get(root, 'height') !== String(GRID)) fail(`${where} did not take size ${GRID}`)
  const clean = (node, top) => {
    if (!top && !SHAPES.has(node.name)) fail(`${where} draws <${node.name}>. An asset holds ${[...SHAPES].join(', ')}: decide how to draw it`)
    const attrs = []
    for (const [k, v] of node.attrs) {
      if (BROWSER_ONLY.has(k)) continue
      if (k === 'class' || k === 'style') fail(`${where} has a ${k} on <${node.name}>. A template asset has no stylesheet: spell it as attributes`)
      if (/\bvar\(|url\(/.test(v)) fail(`${where} has ${k}="${v}", which only a page can resolve`)
      attrs.push([k, v === 'currentColor' ? INK : v])
    }
    return { name: node.name, attrs, children: node.children.map((c) => clean(c, false)) }
  }
  const svg = clean(root, true)
  if (!svg.children.length) fail(`${where} draws nothing`)
  svg.attrs.unshift(['xmlns', 'http://www.w3.org/2000/svg'])
  return svg
}

function svgText(svg, name) {
  const open = (n) => `<${n.name}${n.attrs.map(([k, v]) => ` ${k}="${escape(v)}"`).join('')}`
  const walk = (n, pad) =>
    n.children.length ? `${pad}${open(n)}>\n${n.children.map((c) => walk(c, `${pad}  `)).join('')}${pad}</${n.name}>\n` : `${pad}${open(n)}/>\n`
  return [
    '<?xml version="1.0" encoding="UTF-8"?>\n',
    `<!-- Icons.${name} in ${ICONS_JSX}, written by ios/Tools/export-icons.mjs. Never edit it: change the JS and run the tool. -->\n`,
    walk(svg, ''),
  ].join('')
}

/* ---- the asset catalog's JSON ----------------------------------------------- */

// As Xcode writes a Contents.json: keys sorted, " : " between key and value,
// two spaces a level, a newline at the end.
function xcodeJSON(value) {
  const walk = (v, indent) => {
    if (v === null || typeof v !== 'object') return JSON.stringify(v)
    const pad = `${indent}  `
    if (Array.isArray(v)) return `[\n${v.map((x) => pad + walk(x, pad)).join(',\n')}\n${indent}]`
    const keys = Object.keys(v).sort()
    return `{\n${keys.map((k) => `${pad}${JSON.stringify(k)} : ${walk(v[k], pad)}`).join(',\n')}\n${indent}}`
  }
  return `${walk(value, '')}\n`
}

const INFO = { author: 'xcode', version: 1 }
const groupContents = () => xcodeJSON({ info: INFO })
// One vector for every scale ("Single Scale"), kept as a vector in the built
// app ("Preserve Vector Data") and tinted by the view ("Render As: Template").
const imagesetContents = (filename) =>
  xcodeJSON({
    images: [{ filename, idiom: 'universal' }],
    info: INFO,
    properties: { 'preserves-vector-representation': true, 'template-rendering-intent': 'template' },
  })

/* ---- the outputs ------------------------------------------------------------ */

async function outputs() {
  const { TRACKER_GLYPHS } = await import(pathToFileURL(path.join(ROOT, GLYPHS_JS)).href)
  if (!Array.isArray(TRACKER_GLYPHS) || !TRACKER_GLYPHS.length) fail(`${GLYPHS_JS} exports no TRACKER_GLYPHS`)
  const twice = TRACKER_GLYPHS.filter((n, i) => TRACKER_GLYPHS.indexOf(n) !== i)
  if (twice.length) fail(`${GLYPHS_JS}: TRACKER_GLYPHS names ${twice.join(', ')} twice`)
  const icons = await loadIcons()

  const files = [{ file: `${DEST}/Contents.json`, text: groupContents() }]
  const glyphs = []
  for (const name of TRACKER_GLYPHS) {
    // The name is a folder, a file and a Swift raw value.
    if (!/^[a-z][A-Za-z0-9]*$/.test(String(name))) fail(`${GLYPHS_JS}: "${name}" is not a glyph name (letters and digits, lower case first)`)
    if (!icons.names.includes(name)) fail(`${GLYPHS_JS} answers "${name}", which ${ICONS_JSX} does not draw`)
    const where = `Icons.${name}`
    const svg = standalone(parse(icons.render(name, { size: GRID }), where), where)
    const asset = `Icon-${name}`
    const dir = `${DEST}/${asset}.imageset`
    files.push({ file: `${dir}/${asset}.svg`, text: svgText(svg, name) })
    files.push({ file: `${dir}/Contents.json`, text: imagesetContents(`${asset}.svg`) })
    const paint = Object.fromEntries(svg.attrs)
    glyphs.push({ name, asset, dir, stroke: paint.stroke === 'none' || !paint.stroke ? 'filled' : `stroke ${paint['stroke-width'] ?? '1'}` })
  }
  return { files, glyphs }
}

// Writes `text` when it differs from the file (or, checking, says how it differs).
function put(file, text, check) {
  const abs = path.join(ROOT, file)
  const had = fs.existsSync(abs) ? fs.readFileSync(abs, 'utf8') : null
  if (had === text) return 'unchanged'
  if (check) return had === null ? 'MISSING' : 'STALE'
  fs.mkdirSync(path.dirname(abs), { recursive: true })
  fs.writeFileSync(abs, text)
  return had === null ? 'created' : 'updated'
}

// Anything under Icons/ that this tool does not write: a glyph the web
// dropped, or something added by hand. Dot files are the Finder's, not the
// catalog's.
function strays(files) {
  const owned = new Set(files.map((f) => f.file))
  const out = []
  const walk = (dir) => {
    const abs = path.join(ROOT, dir)
    if (!fs.existsSync(abs)) return
    for (const entry of fs.readdirSync(abs, { withFileTypes: true }).sort((a, b) => (a.name < b.name ? -1 : 1))) {
      if (entry.name.startsWith('.')) continue
      const rel = `${dir}/${entry.name}`
      if (entry.isDirectory()) {
        // A whole folder no output is in is named once, not file by file.
        if ([...owned].some((f) => f.startsWith(`${rel}/`))) walk(rel)
        else out.push(`${rel}/`)
      } else if (!owned.has(rel)) out.push(rel)
    }
  }
  walk(DEST)
  return out
}

async function main() {
  const args = process.argv.slice(2)
  const known = ['--check', '--list']
  const unknown = args.filter((a) => !known.includes(a))
  if (unknown.length) fail(`Unknown argument ${unknown.join(' ')}. Have: --check, --list`)
  const check = args.includes('--check')

  const { files, glyphs } = await outputs()

  if (args.includes('--list')) {
    const wide = Math.max(...glyphs.map((g) => g.name.length))
    for (const g of glyphs) console.log(`${g.name.padEnd(wide)}  ${g.stroke.padEnd(10)}  ${g.dir}`)
    return
  }

  let bad = 0
  for (const f of files) {
    const status = put(f.file, f.text, check)
    if (status === 'MISSING' || status === 'STALE') bad++
    console.log(`${status.padEnd(9)} ${f.file}`)
  }
  const stray = strays(files)
  for (const f of stray) {
    console.error(`${check ? 'STRAY    ' : 'Note:'} ${f} is not written by this tool, which writes one image set for each name in TRACKER_GLYPHS. Delete it.`)
  }
  if (check && (bad || stray.length)) {
    console.error(`Outputs are not current. ${bad ? 'Run the tool without --check and commit what changes.' : 'Delete what is stray.'}`)
    process.exitCode = 1
  }
}

main().catch((err) => {
  console.error(told(err))
  process.exitCode = 1
})
