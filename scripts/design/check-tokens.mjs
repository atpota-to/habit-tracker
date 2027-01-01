#!/usr/bin/env node
// Checks the Concept D tokens (plan P2.1, architecture.md "Verification").
//
//   node scripts/design/check-tokens.mjs            failures and a summary
//   node scripts/design/check-tokens.mjs --verbose  every pair with its ratio
//
// 1. Contrast. Parses src/ui/tokens.css for both themes (light on :root, dark
//    on :root[data-theme="dark"]) and every label scope ([data-label="…"]),
//    resolves var() chains, composites translucent layers, and asserts AA for
//    a declared list of pairs: 4.5:1 for text, 3:1 for non-text roles (field
//    outlines, icons, focus rings, marks, swatches). Add a pair below when you
//    add a role or allow a text token on a new surface.
// 2. Completeness. Every --l-* role resolves to a colour for every label in
//    both themes; every var(--x) used in src/ui is defined somewhere.
// 3. No hex outside tokens.css. Any hex colour in src/**/*.{css,jsx,js} fails,
//    except in tokens.css itself and the words NOT_COLOURS lists (a mailbox
//    number in an address). In src/ui, rgb()/hsl() literals fail too.
// 4. Rule 1. Nothing in src/ui imports from src/state, src/services or src/app
//    (the dev-only gallery may import src/app/theme.js); nothing in src/app,
//    src/screens or src/main.jsx brings back a path of the legacy UI the swap
//    deleted (P2.11); every var(--x) those use is defined too.
// 5. src/app/theme.js PAGE_COLORS (the pre-paint theme-color) match --page,
//    and index.html carries its PREPAINT_SCRIPT and two theme-color metas.
// 6. Any colour (D-37). A tracker's colour may be a hex, whose roles
//    src/utils/customColor.js works out. Every pair asserted for a label is
//    asserted again for a sweep of the whole colour space (a 16-step grid,
//    the labels' own solids and a few thousand seeded picks), in both
//    themes, with the roles that file derives; and the token values it
//    copies (TOKEN_MIRROR) must still be the tokens'.
import { readdirSync, readFileSync, statSync } from 'node:fs'
import { dirname, join, relative, resolve } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const HERE = dirname(fileURLToPath(import.meta.url))
const ROOT = resolve(HERE, '../..')
const TOKENS = join(ROOT, 'src/ui/tokens.css')
const VERBOSE = process.argv.includes('--verbose')

const LABELS = ['brick', 'slate', 'mustard', 'moss', 'plum', 'kraft', 'grey']
const THEMES = ['light', 'dark']
const L_ROLES = [
  'solid', 'on-solid', 'on-solid-dim', 'on-solid-line', 'on-white', 'glass', 'tint', 'ink',
  'ink-deep', 'mark', 'soft', 'mid', 'dot', 'bright', 'ring',
]

// Files allowed to hold hex colours, with the reason. Paths are repo-relative;
// a trailing slash means the whole folder.
const IGNORE = {
  'src/ui/tokens.css': 'the tokens file: the one place hex lives',
}

// Words that only look like a hex colour, by file, with the reason. Each is blanked
// from its line before the hex rule reads it, so the rest of the line is still
// checked; one no longer in its file fails, so the list never goes stale.
const NOT_COLOURS = {
  'src/constants/legal.js': [
    ['Suite 400 #747', 'the mailing address: a mailbox number, not a colour'],
  ],
}

// ---------------------------------------------------------------- parsing

function stripComments(css) {
  return css.replace(/\/\*[\s\S]*?\*\//g, '')
}

// Top-level rules only; @media blocks are skipped (tokens.css uses one for
// reduced motion, which holds no colours).
function parseRules(css) {
  const rules = []
  let i = 0
  while (i < css.length) {
    const open = css.indexOf('{', i)
    if (open < 0) break
    const selector = css.slice(i, open).trim()
    let depth = 1
    let j = open + 1
    while (j < css.length && depth) {
      if (css[j] === '{') depth++
      else if (css[j] === '}') depth--
      j++
    }
    const body = css.slice(open + 1, j - 1)
    if (!selector.startsWith('@')) {
      const decls = {}
      for (const m of body.matchAll(/(--[\w-]+)\s*:\s*([^;]+);/g)) decls[m[1]] = m[2].trim()
      rules.push({ selectors: selector.split(',').map((s) => s.trim().replace(/\s+/g, ' ')), decls })
    }
    i = j
  }
  return rules
}

const css = stripComments(readFileSync(TOKENS, 'utf8'))
const rules = parseRules(css)

function declsFor(selector) {
  const out = {}
  for (const r of rules) if (r.selectors.includes(selector)) Object.assign(out, r.decls)
  return out
}

const rootLight = declsFor(':root')
const rootDark = { ...rootLight, ...declsFor(':root[data-theme="dark"]') }
const anyLabel = declsFor('[data-label]')

// A scope is what an element sees: the root's tokens, plus a label's roles.
// A label is an id, or a custom colour: { name, roles: { light, dark } } as
// src/utils/customColor.js#customRoles derives them (its scope is built once).
function scope(theme, label) {
  const base = theme === 'dark' ? rootDark : rootLight
  if (!label) return base
  if (typeof label === 'object') {
    label.scopes ||= {}
    label.scopes[theme] ||= { ...base, ...anyLabel, ...Object.fromEntries(Object.entries(label.roles[theme]).map(([k, v]) => [`--l-${k}`, v])) }
    return label.scopes[theme]
  }
  const own = label === 'grey' ? {} : declsFor(`[data-label="${label}"]`)
  return { ...base, ...anyLabel, ...own }
}

function resolveValue(value, sc, seen = new Set()) {
  return value.replace(/var\(\s*(--[\w-]+)\s*(?:,\s*([^)]*))?\)/g, (_, name, fallback) => {
    if (seen.has(name)) throw new Error(`var() cycle at ${name}`)
    if (!(name in sc)) {
      if (fallback !== undefined) return resolveValue(fallback, sc, seen)
      throw new Error(`undefined token ${name}`)
    }
    return resolveValue(sc[name], sc, new Set([...seen, name]))
  })
}

function tokenValue(name, theme, label) {
  const sc = scope(theme, label)
  if (!(name in sc)) throw new Error(`undefined token ${name}`)
  return resolveValue(sc[name], sc)
}

// ---------------------------------------------------------------- colour

function parseColor(str) {
  const s = str.trim().toLowerCase()
  if (s === 'transparent') return { r: 0, g: 0, b: 0, a: 0 }
  let m = s.match(/^#([0-9a-f]{3,8})$/)
  if (m) {
    let h = m[1]
    if (h.length === 3 || h.length === 4) h = [...h].map((c) => c + c).join('')
    const n = (k) => parseInt(h.slice(k, k + 2), 16)
    return { r: n(0), g: n(2), b: n(4), a: h.length === 8 ? n(6) / 255 : 1 }
  }
  m = s.match(/^rgba?\(([^)]+)\)$/)
  if (m) {
    const parts = m[1].split(/[\s,/]+/).filter(Boolean)
    const [r, g, b] = parts.slice(0, 3).map(Number)
    const a = parts[3] === undefined ? 1 : parts[3].endsWith('%') ? parseFloat(parts[3]) / 100 : Number(parts[3])
    return { r, g, b, a }
  }
  return null
}

function over(top, bottom) {
  const a = top.a + bottom.a * (1 - top.a)
  if (!a) return { r: 0, g: 0, b: 0, a: 0 }
  const ch = (k) => (top[k] * top.a + bottom[k] * bottom.a * (1 - top.a)) / a
  return { r: ch('r'), g: ch('g'), b: ch('b'), a }
}

function luminance({ r, g, b }) {
  const f = (c) => {
    c /= 255
    return c <= 0.04045 ? c / 12.92 : ((c + 0.055) / 1.055) ** 2.4
  }
  return 0.2126 * f(r) + 0.7152 * f(g) + 0.0722 * f(b)
}

function ratio(a, b) {
  const [x, y] = [luminance(a), luminance(b)].sort((p, q) => q - p)
  return (x + 0.05) / (y + 0.05)
}

const hex = ({ r, g, b, a }) =>
  '#' + [r, g, b].map((v) => Math.round(v).toString(16).padStart(2, '0')).join('').toUpperCase() + (a < 1 ? `@${+a.toFixed(2)}` : '')

// A stack is [top, …, bottom]; the bottom layer must be opaque.
function colorOf(stack, theme, label) {
  const layers = [].concat(stack).map((name) => {
    const c = parseColor(tokenValue(name, theme, label))
    if (!c) throw new Error(`${name} is not a colour: ${tokenValue(name, theme, label)}`)
    return c
  })
  let acc = layers[layers.length - 1]
  if (acc.a < 1) throw new Error(`bottom layer ${[].concat(stack).at(-1)} is translucent`)
  for (let k = layers.length - 2; k >= 0; k--) acc = over(layers[k], acc)
  return acc
}

// ---------------------------------------------------------------- the pairs

const TEXT = 4.5
const UI = 3

const NEUTRAL_SURFACES = ['--page', '--canvas', '--surface', '--sunken', '--fill', '--fill-2', '--fill-3', '--fill-on', '--raised', '--chip-fill']
const QUIET_SURFACES = ['--page', '--canvas', '--surface', '--sunken'] // where --faint and --icon-dim may sit
const CHECKIN_SURFACES = ['--checkin', '--checkin-page', '--checkin-chip', '--checkin-raised', '--checkin-strip', '--checkin-sidebar']

const pairs = []
const add = (fg, bg, min, opts = {}) => pairs.push({ fg, bg, min, ...opts })

// Text on the neutral surfaces.
for (const t of ['--ink', '--ink-2', '--ink-3', '--dim']) for (const s of NEUTRAL_SURFACES) add(t, s, TEXT)
add('--ink-2', '--avatar', TEXT, { note: 'avatar initials' })
for (const t of ['--faint', '--placeholder']) for (const s of QUIET_SURFACES) add(t, s, TEXT)
add('--on-ink', '--ink', TEXT, { note: 'text on an ink button' })
add('--kbd-ink', '--kbd-bg', TEXT, { note: 'kbd' })

// Label roles (each label, both themes).
for (const t of ['--ink', '--ink-2', '--dim', '--l-ink', '--l-ink-deep']) add(t, '--l-tint', TEXT, { labels: true })
add('--l-on-solid', '--l-solid', TEXT, { labels: true })
add('--l-on-solid', ['--on-solid-wash', '--l-solid'], TEXT, { labels: true, note: 'chip or pick on a card' })
add('--l-on-solid', ['--on-solid-wash-2', '--l-solid'], TEXT, { labels: true, note: 'pill on a card' })
add('--l-on-solid', ['--l-glass', '--l-solid'], TEXT, { labels: true, note: 'unselected answer' })
add('--l-on-solid-dim', '--l-solid', TEXT, { labels: true, note: 'hint on a card' })
add('--l-on-white', '--white', TEXT, { labels: true, note: 'selected pick, Log button' })

// The check-in surface.
for (const t of ['--checkin-ink', '--checkin-ink-2', '--checkin-dim', '--checkin-faint'])
  for (const s of CHECKIN_SURFACES) add(t, s, TEXT)
add('--checkin-kbd-ink', '--checkin-key', TEXT, { note: 'kbd on dark' })
add('--checkin-on-ink', '--checkin-on', TEXT, { note: 'the white Start button' })
add('--checkin-sidebar-go-ink', ['--checkin-sidebar-go', '--checkin-sidebar'], TEXT, { note: "the sidebar check-in's Start" })

// Non-text roles, 3:1.
for (const s of QUIET_SURFACES) add('--line-field', s, UI, { note: 'field outline (spec 10.1)' })
for (const s of QUIET_SURFACES) add('--icon-dim', s, UI, { note: 'chevron, inactive icon' })
for (const s of ['--page', '--canvas', '--surface', '--sunken', '--fill', '--fill-2', '--fill-on']) add('--focus', s, UI, { note: 'focus ring' })
for (const s of ['--checkin', '--checkin-page', '--checkin-chip', '--checkin-raised']) add('--checkin-focus', s, UI, { note: 'focus ring on dark' })
add('--l-on-solid', '--l-solid', UI, { labels: true, note: 'focus ring on a card' })
add(['--l-on-solid-line', '--l-solid'], '--l-solid', UI, { labels: true, note: 'outline button on a card' })
add('--checkin-track', '--checkin-page', UI, { note: 'progress still to come' })
add('--white', '--checkin-page', UI, { note: 'progress done' })
add('--l-bright', '--checkin-page', UI, { labels: true, note: 'progress current' })
add('--l-dot', '--checkin-chip', UI, { labels: true, note: 'queue chip dot' })
add('--l-mark', '--l-tint', UI, { labels: true, note: 'bars, lines, rings on a tile' })
for (const s of ['--page', '--surface', '--canvas'])
  add('--l-mark', s, UI, { labels: true, note: 'a line or bar on a page or panel (TrendLine, HBar rows)' })
add('--ink', '--l-tint', UI, { labels: true, note: 'focus ring on a tile' })
for (const s of ['--page', '--surface', '--canvas']) add('swatch', s, UI, { labels: true, swatch: true, note: 'solid plus its ring' })

// Decorative: printed with --verbose, never asserted.
const decorative = [
  ['--rule', '--surface'], ['--line', '--surface'], ['--line-strong', '--sunken'], ['--line-dash', '--surface'],
  ['--grabber', '--surface'], ['--fill', '--page'], ['--sunken', '--surface'],
]

// ---------------------------------------------------------------- run

const failures = []
let checked = 0
const lines = []

function evalPair(p, theme, label, sink = null) {
  const bg = colorOf(p.bg, theme, label)
  let r
  let fgHex
  if (p.swatch) {
    const solid = colorOf('--l-solid', theme, label)
    const ring = over(parseColor(tokenValue('--l-ring', theme, label)), solid)
    r = Math.max(ratio(solid, bg), ratio(ring, bg))
    fgHex = `${hex(solid)} ring ${hex(ring)}`
  } else {
    // A single translucent foreground is composited over the background.
    const stack = [].concat(p.fg)
    const fg = stack.length > 1 ? colorOf(stack, theme, label) : over(parseColor(tokenValue(stack[0], theme, label)), bg)
    r = ratio(fg, bg)
    fgHex = hex(fg)
  }
  const name = `${[].concat(p.fg)[0]} on ${[].concat(p.bg).join(' over ')}`
  const where = `${theme}${label ? ' ' + (label.name || label) : ''}`
  const ok = r >= p.min
  const line = `${ok ? 'ok  ' : 'FAIL'} ${r.toFixed(2).padStart(5)}:1 (min ${p.min}) ${where.padEnd(14)} ${name}  ${fgHex} / ${hex(bg)}${p.note ? '  · ' + p.note : ''}`
  if (sink) return sink(ok, line)
  checked++
  if (!ok) failures.push(line)
  if (VERBOSE || !ok) lines.push(line)
}

for (const theme of THEMES) {
  for (const p of pairs) {
    if (p.labels) for (const label of LABELS) evalPair(p, theme, label)
    else evalPair(p, theme)
  }
}

// Completeness: every role for every label, both themes, is a colour.
for (const theme of THEMES)
  for (const label of LABELS)
    for (const role of L_ROLES) {
      let v
      try {
        v = tokenValue(`--l-${role}`, theme, label)
      } catch (e) {
        failures.push(`MISSING --l-${role} for ${label} (${theme}): ${e.message}`)
        continue
      }
      if (!parseColor(v)) failures.push(`NOT A COLOUR --l-${role} for ${label} (${theme}): ${v}`)
    }
for (const theme of THEMES) tokenValue('--l-ring-shadow', theme, 'mustard')

// ---------------------------------------------------------------- any colour (D-37)

const custom = await import(pathToFileURL(join(ROOT, 'src/utils/customColor.js')).href)

// The numbers customColor.js copies are still the tokens'.
{
  const same = (a, b) => a && b && ['r', 'g', 'b'].every((k) => Math.round(a[k]) === Math.round(b[k])) && Math.abs(a.a - b.a) < 0.005
  const asColor = ([r, g, b, a = 1]) => ({ r, g, b, a })
  for (const [group, list] of Object.entries(custom.TOKEN_MIRROR))
    for (const theme of group === 'both' ? THEMES : [group])
      for (const [token, value] of list) {
        const want = parseColor(tokenValue(token, theme))
        if (!same(want, asColor(value)))
          failures.push(`MIRROR src/utils/customColor.js copies ${token} (${theme}) as ${value.join(', ')}, but tokens.css has ${tokenValue(token, theme)}`)
      }
}

// The colours swept: a grid over the whole space, the labels' own solids,
// and seeded picks between the grid's steps.
const sweep = new Set()
{
  const h2 = (n) => n.toString(16).padStart(2, '0')
  for (let r = 0; r < 256; r += 17) for (let g = 0; g < 256; g += 17) for (let b = 0; b < 256; b += 17) sweep.add(`#${h2(r)}${h2(g)}${h2(b)}`.toUpperCase())
  for (const label of LABELS) sweep.add(hex(colorOf('--l-solid', 'light', label)))
  let seed = 20261227
  const next = () => ((seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0) >>> 8) & 255
  for (let i = 0; i < 3000; i++) sweep.add(`#${h2(next())}${h2(next())}${h2(next())}`.toUpperCase())
}
// The words of a colour held off the page are no stronger than the grey
// label's own on its tint.
for (const theme of THEMES) {
  const own = ratio(colorOf('--l-ink', theme, 'grey'), colorOf('--l-tint', theme, 'grey'))
  if (own < custom.HELD_WORDS) failures.push(`CUSTOM HELD_WORDS (${custom.HELD_WORDS}) is above the grey label's own words on its tint, ${own.toFixed(2)}:1 (${theme})`)
}
// The floor a custom tint is held to is one every label's own tint clears.
for (const theme of THEMES)
  for (const label of LABELS) {
    const off = ratio(colorOf('--l-tint', theme, label), colorOf('--page', theme, label))
    if (off < custom.TINT_SHOWS[theme]) failures.push(`CUSTOM TINT_SHOWS.${theme} (${custom.TINT_SHOWS[theme]}) is above ${label}'s own tint, ${off.toFixed(2)}:1 on the page`)
  }
let sweptChecks = 0
let sweptFails = 0
let nudged = 0
for (const colour of sweep) {
  const roles = custom.customRoles(colour)
  if (!roles) {
    failures.push(`CUSTOM ${colour}: customRoles answered nothing`)
    continue
  }
  if (roles.nudged) nudged++
  const label = { name: colour, roles }
  for (const theme of THEMES) {
    for (const role of L_ROLES)
      if (!parseColor(String(roles[theme][role] ?? ''))) failures.push(`CUSTOM ${colour} (${theme}): --l-${role} is not a colour: ${roles[theme][role]}`)
    // A tile of its tint shows on the page, as far off it as the faintest label's.
    {
      const tint = parseColor(String(roles[theme].tint))
      const page = colorOf('--page', theme, 'grey')
      const off = tint && page ? ratio(tint, page) : 0
      sweptChecks++
      if (off < custom.TINT_SHOWS[theme]) {
        sweptFails++
        if (sweptFails <= 15) failures.push(`CUSTOM ${colour} (${theme}): its tint ${roles[theme].tint} is ${off.toFixed(2)}:1 on the page, under ${custom.TINT_SHOWS[theme]}`)
      }
    }
    // Its solid is a fill on the page, the surface and the canvas: off each by
    // lightness or by hue (customColor.js, rule 6). And the words of one held
    // off the page are as strong on its tint as the grey label's own.
    {
      const solid = parseColor(String(roles[theme].solid))
      for (const ground of ['--page', '--surface', '--canvas']) {
        const bg = colorOf(ground, theme, 'grey')
        const off = solid && bg ? ratio(solid, bg) : 0
        const hue = solid && bg ? Math.max(Math.abs(solid.r - bg.r), Math.abs(solid.g - bg.g), Math.abs(solid.b - bg.b)) : 0
        sweptChecks++
        if (off < custom.SOLID_SHOWS[theme] && hue < custom.SOLID_HUE) {
          sweptFails++
          if (sweptFails <= 15) failures.push(`CUSTOM ${colour} (${theme}): its solid ${roles[theme].solid} is ${off.toFixed(2)}:1 on ${ground} and ${hue} of 255 off it: neither a lighter nor a different colour`)
        }
      }
      if (roles.held[theme]) {
        const words = ratio(parseColor(String(roles[theme].ink)), parseColor(String(roles[theme].tint)))
        sweptChecks++
        if (words < custom.HELD_WORDS) {
          sweptFails++
          if (sweptFails <= 15) failures.push(`CUSTOM ${colour} (${theme}): held off the page, and its words are ${words.toFixed(2)}:1 on its tint, under ${custom.HELD_WORDS}`)
        }
      }
    }
    for (const p of pairs) {
      if (!p.labels) continue
      evalPair(p, theme, label, (ok, line) => {
        sweptChecks++
        if (ok) return
        sweptFails++
        if (sweptFails <= 15) failures.push(`CUSTOM ${line}`)
      })
    }
  }
}
if (sweptFails > 15) failures.push(`CUSTOM … and ${sweptFails - 15} more failing pairs among the swept colours`)
// The CSS it writes names every role, for both themes.
{
  const css = custom.customCss('#c2267a')
  for (const role of L_ROLES) if (css.split(`--l-${role}:`).length !== 3) failures.push(`CUSTOM customCss does not set --l-${role} in both themes`)
  if (!css.includes('[data-label="#C2267A"]') || !css.includes(':root[data-theme="dark"] [data-label="#C2267A"]')) failures.push('CUSTOM customCss does not address [data-label="#C2267A"] in both themes')
}

if (VERBOSE) {
  lines.push('', 'decorative (not asserted):')
  for (const theme of THEMES)
    for (const [fg, bg] of decorative)
      lines.push(`     ${ratio(colorOf(fg, theme), colorOf(bg, theme)).toFixed(2).padStart(5)}:1 ${theme.padEnd(14)} ${fg} on ${bg}`)
}

// ---------------------------------------------------------------- source scans

function walk(dir, out = []) {
  for (const name of readdirSync(dir)) {
    if (name === 'node_modules' || name.startsWith('.')) continue
    const p = join(dir, name)
    const st = statSync(p)
    if (st.isDirectory()) walk(p, out)
    else out.push(p)
  }
  return out
}

const rel = (p) => relative(ROOT, p).split('\\').join('/')
const ignored = (r) => Object.keys(IGNORE).some((k) => (k.endsWith('/') ? r.startsWith(k) : r === k))
const HEX = /(?<![\w&#])#(?:[0-9a-fA-F]{8}|[0-9a-fA-F]{6}|[0-9a-fA-F]{3,4})(?![\w-])/g
const FUNC_COLOR = /\b(?:rgba?|hsla?)\(/g

const srcFiles = walk(join(ROOT, 'src')).filter((p) => /\.(css|jsx|js|mjs|ts|tsx)$/.test(p))
const hexHits = []
for (const file of srcFiles) {
  const r = rel(file)
  if (ignored(r)) continue
  const text = readFileSync(file, 'utf8')
  const words = (NOT_COLOURS[r] || []).map(([w]) => w)
  for (const w of words) if (!text.includes(w)) hexHits.push(`${r}  "${w}" is listed in NOT_COLOURS but no longer in the file: remove it`)
  text.split('\n').forEach((line, n) => {
    const read = words.reduce((l, w) => l.split(w).join(' '.repeat(w.length)), line)
    for (const m of read.matchAll(HEX)) hexHits.push(`${r}:${n + 1}  ${m[0]}`)
    if (r.startsWith('src/ui/')) for (const m of line.matchAll(FUNC_COLOR)) hexHits.push(`${r}:${n + 1}  ${m[0]}…  (colour literal: use a token)`)
  })
}
for (const r of Object.keys(NOT_COLOURS)) if (!srcFiles.some((p) => rel(p) === r)) hexHits.push(`${r} is listed in NOT_COLOURS but isn't a source file: remove it`)
for (const h of hexHits) failures.push(`HEX ${h}`)

// Rule 1 for src/ui (and no way back to the deleted legacy UI).
const BANNED = ['src/state/', 'src/services/', 'src/app/', 'src/components/', 'src/styles/', 'src/hooks/useChrome', 'public/theme.css']
const IMPORT = /(?:\bfrom\s*|\bimport\s*\(\s*|\bimport\s+|@import\s+(?:url\()?)['"]([^'"]+)['"]/g
for (const file of srcFiles.filter((p) => rel(p).startsWith('src/ui/'))) {
  const r = rel(file)
  const inGallery = r.startsWith('src/ui/gallery/')
  for (const m of readFileSync(file, 'utf8').matchAll(IMPORT)) {
    const spec = m[1]
    if (!spec.startsWith('.') && !spec.startsWith('/')) continue
    const target = rel(spec.startsWith('/') ? join(ROOT, spec) : resolve(dirname(file), spec))
    const hit = BANNED.find((b) => target.startsWith(b))
    if (!hit) continue
    if (inGallery && target === 'src/app/theme.js') continue // the dev gallery's theme switch
    failures.push(`IMPORT ${r} imports ${spec} (${hit} is off limits to src/ui, architecture rule 1)`)
  }
}

// The new UI (src/app, src/screens and the entry, src/main.jsx) never brings
// back a path of the legacy UI, which the swap deleted (P2.11, architecture.md).
const LEGACY = [
  'src/components/', 'src/styles/', 'public/theme.css', 'public/main.css', 'src/App.jsx',
  'src/hooks/useChrome', 'src/hooks/useClosePage', 'src/state/chromeStore', 'src/state/timelineStore',
  'src/state/screenStore', 'src/state/clockStore', 'src/utils/sheetRoutes', 'src/utils/timeline.js',
  'src/utils/navDirection', 'src/utils/navConfig', 'src/utils/hand.js', 'src/utils/theme.js',
]
const isNewUi = (r) => r.startsWith('src/app/') || r.startsWith('src/screens/') || r === 'src/main.jsx'
for (const file of srcFiles.filter((p) => isNewUi(rel(p)))) {
  const r = rel(file)
  for (const m of readFileSync(file, 'utf8').matchAll(IMPORT)) {
    const spec = m[1]
    if (!spec.startsWith('.') && !spec.startsWith('/')) continue
    const target = rel(spec.startsWith('/') ? join(ROOT, spec) : resolve(dirname(file), spec))
    const hit = LEGACY.find((b) => target.startsWith(b))
    if (hit) failures.push(`IMPORT ${r} imports ${spec} (${hit} is the legacy UI, which the new UI never imports)`)
  }
}

// Every var(--x) used in src/ui is defined (catches typos in modules).
const defined = new Set([...Object.keys(rootDark), ...Object.keys(anyLabel)])
for (const r of rules) for (const k of Object.keys(r.decls)) defined.add(k)
const uiFiles = srcFiles.filter((p) => rel(p).startsWith('src/ui/') || isNewUi(rel(p)))
for (const file of uiFiles) {
  const text = readFileSync(file, 'utf8')
  for (const m of text.matchAll(/(--[a-zA-Z][\w-]*)\s*:/g)) defined.add(m[1])
  for (const m of text.matchAll(/['"](--[a-zA-Z][\w-]*)['"]\s*:/g)) defined.add(m[1])
  // Published from JS on an element (Toaster's --toast-room on <html>).
  for (const m of text.matchAll(/setProperty\(\s*['"`](--[a-zA-Z][\w-]*)['"`]/g)) defined.add(m[1])
}
for (const file of uiFiles) {
  const text = stripComments(readFileSync(file, 'utf8'))
  for (const m of text.matchAll(/var\(\s*(--[a-zA-Z][\w-]*)/g)) {
    if (text[m.index + m[0].length] === '$') continue // a name built in a template literal
    if (!defined.has(m[1])) failures.push(`UNDEFINED ${rel(file)} uses var(${m[1]}), which no file defines`)
  }
}

// The pre-paint colours in src/app/theme.js match --page.
const theme = await import(pathToFileURL(join(ROOT, 'src/app/theme.js')).href)
for (const t of THEMES) {
  const want = colorOf('--page', t)
  const got = parseColor(theme.PAGE_COLORS[t] || '')
  if (!got || ratio(want, got) !== 1 || hex(want) !== hex(got))
    failures.push(`THEME src/app/theme.js PAGE_COLORS.${t} is ${theme.PAGE_COLORS[t]}, but --page is ${hex(want)}`)
}

// index.html carries theme.js's PREPAINT_SCRIPT verbatim, and its two
// theme-color metas start at the two page colours.
{
  const html = readFileSync(join(ROOT, 'index.html'), 'utf8')
  const scripts = [...html.matchAll(/<script>([\s\S]*?)<\/script>/g)].map((m) => m[1].trim())
  if (!scripts.includes(theme.PREPAINT_SCRIPT.trim())) failures.push('THEME index.html does not carry src/app/theme.js PREPAINT_SCRIPT verbatim')
  for (const t of THEMES) {
    const re = new RegExp(`<meta name="theme-color" media="\\(prefers-color-scheme: ${t}\\)" content="([^"]+)"`)
    const m = re.exec(html)
    if (!m) failures.push(`THEME index.html has no theme-color meta for prefers-color-scheme: ${t}`)
    else if (m[1] !== theme.PAGE_COLORS[t]) failures.push(`THEME index.html's ${t} theme-color is ${m[1]}, not PAGE_COLORS.${t} (${theme.PAGE_COLORS[t]})`)
  }
}

// ---------------------------------------------------------------- report

if (lines.length) console.log(lines.join('\n'))
for (const f of failures.filter((f) => !f.startsWith('ok') && !/^FAIL/.test(f))) console.log(f)
console.log(
  `\n${checked} contrast checks in ${THEMES.length} themes x ${LABELS.length} labels, ` +
    `${sweptChecks} more over ${sweep.size} custom colours (${nudged} drawn a little lighter or darker than picked), ` +
    `${srcFiles.length} source files scanned (hex allowed only in ${Object.keys(IGNORE).join(', ')}). ` +
    (failures.length ? `${failures.length} failure(s).` : 'All passed.'),
)
process.exit(failures.length ? 1 : 0)
