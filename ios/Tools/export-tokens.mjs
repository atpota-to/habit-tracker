#!/usr/bin/env node
/**
 * export-tokens: writes the colour tokens the Swift package holds, from the
 * web's own token file (10 §3.2 to §3.5, 00 §1.1), so no colour in the app is
 * typed by hand. The outputs are committed. Run it from the repo root after
 * changing src/ui/tokens.css (or a module CSS line listed under COMPOSITES),
 * and commit what changes.
 *
 *   node ios/Tools/export-tokens.mjs            write every output
 *   node ios/Tools/export-tokens.mjs --check    write nothing; exit 1 if an output is missing or stale
 *   node ios/Tools/export-tokens.mjs --list     print every token and what it resolved to
 *   node ios/Tools/export-tokens.mjs --browser  write nothing; compare what the tool resolved with what
 *                                               Chromium computes and draws (needs Playwright)
 *
 * READS
 *   src/ui/tokens.css          light on :root, dark on :root[data-theme="dark"],
 *                              the label roles on [data-label] and [data-label="…"]
 *   src/ui/**\/*.module.css    only to see that each color-mix() line a composite
 *                              follows is still there, word for word
 *
 * WRITES
 *   ios/Packages/TrackerKit/Sources/TrackerKit/DesignTokens/NeutralTokens.swift
 *       NeutralTokens: every colour token that is not a label's (10 §3.2), and
 *       the four shadow colours (10 §3.5). NeutralToken: the same by CSS name.
 *   ios/Packages/TrackerKit/Sources/TrackerKit/DesignTokens/LabelTokens.swift
 *       LabelRole, LabelColors, LabelTokens: label × role × theme (10 §3.3) and
 *       the ring's width.
 *   ios/Packages/TrackerKit/Tests/TrackerKitTests/Fixtures/design-tokens.json
 *       the same values again, and the composites of 10 §3.4, for the Swift
 *       tests to compare with. That folder belongs to export-trackerkit-data
 *       (00 C-57), so this tool has it written by that tool's own exporter,
 *       trackerkit-data/design-tokens.mjs, which calls fixtureValue() below.
 *
 * HOW. The cascade is read the way scripts/design/check-tokens.mjs reads it:
 * a scope is the root's declarations for a theme plus a label's roles, and
 * var() is resolved inside it. A colour is a hex, rgb()/rgba(), transparent
 * or color-mix(in srgb, …), which is mixed as a browser mixes it
 * (premultiplied, percentages normalised). All of it is exact: a channel is a
 * fraction of whole numbers, never a float, so a mix that lands on .5 is a
 * tie and rounds half up (black at 30% on a channel of 45 is 31.5 and draws
 * as 32; in doubles 45 × (1 − 0.3) is 31.499999999999996, which would round
 * to 31). A token has to come out as whole channels and a short decimal
 * alpha, or the tool stops.
 *
 * A second run changes nothing: nothing here reads the clock, the zone or
 * the locale, and tokens keep the order tokens.css gives them.
 */

import fs from 'node:fs'
import path from 'node:path'
import zlib from 'node:zlib'
import { execSync, spawnSync } from 'node:child_process'
import { createRequire } from 'node:module'
import { fileURLToPath } from 'node:url'

const SELF = fileURLToPath(import.meta.url)
const ROOT = path.resolve(path.dirname(SELF), '../..')

const TOKENS_CSS = 'src/ui/tokens.css'
const SWIFT_DIR = 'ios/Packages/TrackerKit/Sources/TrackerKit/DesignTokens'
const NEUTRAL_SWIFT = `${SWIFT_DIR}/NeutralTokens.swift`
const LABEL_SWIFT = `${SWIFT_DIR}/LabelTokens.swift`
const DATA_TOOL = 'ios/Tools/export-trackerkit-data.mjs'
const FIXTURE_NAME = 'design-tokens'
const FIXTURE = `ios/Packages/TrackerKit/Tests/TrackerKitTests/Fixtures/${FIXTURE_NAME}.json`

const THEMES = ['light', 'dark']
const DARK_ROOT = ':root[data-theme="dark"]'

// TrackerLabel's cases, in its order (Util/Labels.swift, 00 C-23). The Swift
// enum is written by hand, so a label tokens.css adds or drops stops the tool.
const SWIFT_LABELS = ['brick', 'slate', 'mustard', 'moss', 'plum', 'kraft', 'grey']

// A role that is not a colour: the ring as a ready box-shadow.
const NOT_A_COLOUR_ROLE = new Set(['--l-ring-shadow'])

// The shadow colours 10 §3.5 names. Each is the one colour literal inside a
// box-shadow token; --shadow-page has no Swift token (a native push draws its
// own edge).
const SHADOWS = [
  { css: '--shadow-raised', swift: 'raisedShadow', doc: 'the raised segment’s drop shadow (its 1pt ring is `line`)' },
  { css: '--shadow-card', swift: 'cardShadow', doc: 'the check-in card on dark' },
  { css: '--shadow-sheet', swift: 'sheetShadow', doc: 'a custom panel rising like a sheet' },
  { css: '--shadow-dialog', swift: 'dialogShadow', doc: 'toasts, menus, a custom dialog' },
]

// The composites of 10 §3.4, in the table's order. `layers` is what the web
// stacks, top first, as CSS; the bottom layer is opaque. `from` is the module
// CSS file a color-mix() is copied from: the tool stops if that file no
// longer has it, because the Swift function of the same name
// (LabelTokens.composite, Contrast.swift) and the spec's table follow it.
const COMPOSITES = [
  { kind: 'washOnSolid', layers: ['var(--on-solid-wash)', 'var(--l-solid)'], use: 'icon circle, nudges, a pick on a card, the RepeatForm panel' },
  { kind: 'wash2OnSolid', layers: ['var(--on-solid-wash-2)', 'var(--l-solid)'], use: 'the Off your profile pill' },
  { kind: 'glassOnSolid', layers: ['var(--l-glass)', 'var(--l-solid)'], use: 'an unselected answer or pick on a card' },
  { kind: 'onSolidLineOnSolid', layers: ['var(--l-on-solid-line)', 'var(--l-solid)'], use: 'an outline button on a card' },
  { kind: 'onSolid16OnSolid', layers: ['color-mix(in srgb, var(--l-on-solid) 16%, transparent)', 'var(--l-solid)'], from: 'src/ui/SolidHero.module.css', use: 'the SolidHero icon circle' },
  { kind: 'onSolid25OnSolid', layers: ['color-mix(in srgb, var(--l-on-solid) 25%, transparent)', 'var(--l-solid)'], from: 'src/ui/ProgressBar.module.css', use: 'the ProgressBar track on a solid' },
  { kind: 'onSolid12OverWashOnSolid', layers: ['color-mix(in srgb, var(--l-on-solid) 12%, transparent)', 'var(--on-solid-wash)', 'var(--l-solid)'], from: 'src/ui/RepeatForm.module.css', use: 'a RepeatForm row' },
  { kind: 'missLine', layers: ['color-mix(in srgb, var(--l-mark) 78%, var(--l-tint))'], from: 'src/ui/charts/DayBoxes.module.css', use: 'the DayBoxes missed outline' },
  { kind: 'tint85Mark', layers: ['color-mix(in srgb, var(--l-tint) 85%, var(--l-mark))'], from: 'src/ui/TrackerRow.module.css', use: 'a TrackerRow tint action, hovered or pressed' },
  { kind: 'tint92Mark', layers: ['color-mix(in srgb, var(--l-tint) 92%, var(--l-mark))'], from: 'src/ui/Tile.module.css', use: 'a Tile, hovered or pressed' },
  { kind: 'tint90Ink', layers: ['color-mix(in srgb, var(--l-tint), var(--l-ink) 10%)'], from: 'src/ui/RatingInput.module.css', use: 'the RatingInput cursor on a page' },
  { kind: 'surface65OnTint', layers: ['color-mix(in srgb, var(--surface) 65%, transparent)', 'var(--l-tint)'], from: 'src/ui/Tile.module.css', use: 'a TileSession row' },
]

// Words Swift keeps for itself; a token named one of these would not compile.
const SWIFT_KEYWORDS = new Set(
  ('associatedtype class deinit enum extension fileprivate func import init inout internal let open operator private ' +
    'precedencegroup protocol public rethrows static struct subscript typealias var break case catch continue default defer ' +
    'do else fallthrough for guard if in repeat return throw switch where while Any as await false is nil self Self super ' +
    'throws true try').split(' '),
)

// An error the tool words itself; it is printed without a stack trace.
class ExportError extends Error {}
const fail = (message) => {
  throw new ExportError(message)
}
const told = (err) => (err instanceof ExportError ? err.message : String(err?.stack || err))

/* ---- exact numbers ---------------------------------------------------------- */

// A fraction of two whole numbers, in lowest terms, the denominator above zero.
const gcd = (a, b) => {
  while (b) [a, b] = [b, a % b]
  return a < 0n ? -a : a
}
const Q = (n, d = 1n) => {
  if (d === 0n) fail('division by zero in a colour')
  if (d < 0n) [n, d] = [-n, -d]
  const g = gcd(n, d) || 1n
  return { n: n / g, d: d / g }
}
const ZERO = Q(0n)
const ONE = Q(1n)
const add = (x, y) => Q(x.n * y.d + y.n * x.d, x.d * y.d)
const sub = (x, y) => Q(x.n * y.d - y.n * x.d, x.d * y.d)
const mul = (x, y) => Q(x.n * y.n, x.d * y.d)
const div = (x, y) => Q(x.n * y.d, x.d * y.n)
const same = (x, y) => x.n === y.n && x.d === y.d
const isWhole = (x) => x.d === 1n
const toNumber = (x) => Number(x.n) / Number(x.d)
// Half up, as JS Math.round and the table of 10 §3.4 round. Never negative here.
const roundHalfUp = (x) => (2n * x.n + x.d) / (2n * x.d)

// "0.18", ".7", "22", "60" as the fraction the text spells.
function decimal(text, where) {
  const m = /^([0-9]*)(?:\.([0-9]+))?$/.exec(text)
  if (!m || (!m[1] && !m[2])) fail(`${where}: "${text}" is not a number this tool reads`)
  const frac = m[2] || ''
  return Q(BigInt((m[1] || '0') + frac), 10n ** BigInt(frac.length))
}

// The fraction as the shortest decimal text, or null when it has none (1/3).
function decimalText(x) {
  let d = x.d
  let places = 0
  while (d % 10n === 0n) [d, places] = [d / 10n, places + 1]
  let twos = 0
  let fives = 0
  while (d % 2n === 0n) [d, twos] = [d / 2n, twos + 1]
  while (d % 5n === 0n) [d, fives] = [d / 5n, fives + 1]
  if (d !== 1n) return null
  places += Math.max(twos, fives)
  const scaled = (x.n * 10n ** BigInt(places)) / x.d
  const digits = scaled.toString().padStart(places + 1, '0')
  return places ? `${digits.slice(0, -places)}.${digits.slice(-places)}` : digits
}

/* ---- reading tokens.css ----------------------------------------------------- */

const stripComments = (css) => css.replace(/\/\*[\s\S]*?\*\//g, '')

// Top-level rules only; an @media block is passed over (tokens.css has one,
// for reduced motion, and it holds no colour).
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
    if (depth) fail(`${TOKENS_CSS}: a block that opens at "${selector}" never closes`)
    if (!selector.startsWith('@')) {
      const decls = {}
      for (const m of css.slice(open + 1, j - 1).matchAll(/(--[\w-]+)\s*:\s*([^;]+);/g)) decls[m[1]] = m[2].trim()
      rules.push({ selectors: selector.split(',').map((s) => s.trim().replace(/\s+/g, ' ')), decls })
    }
    i = j
  }
  return rules
}

// What the file says beside its tokens: the comment that ends a declaration's
// line, the `@group` each token sits under, and the roles' list above the
// [data-label] rule. Words for the Swift doc comments, nothing more.
function readWords(raw) {
  const firstRoot = raw.indexOf('\n:root {')
  const end = raw.indexOf('\n}', firstRoot)
  if (firstRoot < 0 || end < 0) fail(`${TOKENS_CSS}: no ":root {" block to read`)
  const notes = {}
  const groups = {}
  let group = ''
  for (const line of raw.slice(firstRoot, end).split('\n')) {
    const g = /\/\*\s*@group\s+(.+?)\s*\*\//.exec(line)
    if (g) group = g[1]
    const names = [...line.matchAll(/(--[\w-]+)\s*:/g)].map((m) => m[1])
    for (const name of names) groups[name] ??= group
    const note = /;\s*\/\*\s*(.+?)\s*\*\/\s*$/.exec(line)
    if (names.length === 1 && note) notes[names[0]] = note[1]
  }
  const roles = {}
  let role = null
  for (const line of raw.split('\n')) {
    const m = /^ \*\s{3}(--l-[\w-]+)\s{2,}(\S.*)$/.exec(line)
    const more = /^ \*\s{10,}(\S.*)$/.exec(line)
    if (m) {
      role = m[1]
      roles[role] = m[2].trim()
    } else if (more && role) roles[role] += ` ${more[1].trim()}`
    else role = null
  }
  return { notes, groups, roles }
}

function readTokens() {
  const raw = fs.readFileSync(path.join(ROOT, TOKENS_CSS), 'utf8')
  const rules = parseRules(stripComments(raw))
  const declsFor = (selector) => {
    const out = {}
    for (const r of rules) if (r.selectors.includes(selector)) Object.assign(out, r.decls)
    return out
  }
  const light = declsFor(':root')
  const darkOwn = declsFor(DARK_ROOT)
  if (!Object.keys(light).length) fail(`${TOKENS_CSS} has no :root rule`)
  if (!Object.keys(darkOwn).length) fail(`${TOKENS_CSS} has no ${DARK_ROOT} rule`)
  const anyLabel = declsFor('[data-label]')

  // The labels: each [data-label="…"] rule in file order, then the one the
  // bare [data-label] rule points every role at (grey).
  const named = rules.flatMap((r) => r.selectors.map((s) => /^\[data-label="([\w-]+)"\]$/.exec(s)?.[1]).filter(Boolean))
  const fallback = /^var\(--([\w-]+)-solid\)$/.exec(anyLabel['--l-solid'] || '')?.[1]
  if (!fallback) fail(`${TOKENS_CSS}: the [data-label] rule does not point --l-solid at a label's --<label>-solid`)
  const labels = [...named.filter((l) => l !== fallback), fallback]
  if (labels.join() !== SWIFT_LABELS.join())
    fail(
      `${TOKENS_CSS} has the labels ${labels.join(', ')}; TrackerLabel has ${SWIFT_LABELS.join(', ')}.\n` +
        'Change the enum in Util/Labels.swift and SWIFT_LABELS here together.',
    )

  // What an element sees: the root's tokens for the theme, plus a label's roles.
  const scope = (theme, label) => {
    const base = theme === 'dark' ? { ...light, ...darkOwn } : light
    if (!label) return base
    return { ...base, ...anyLabel, ...(label === fallback ? {} : declsFor(`[data-label="${label}"]`)) }
  }
  return { raw, light, darkOwn, anyLabel, labels, fallback, scope, words: readWords(raw) }
}

function resolveVars(value, sc, seen = []) {
  return value.replace(/var\(\s*(--[\w-]+)\s*(?:,\s*([^)]*))?\)/g, (_, name, fallback) => {
    if (seen.includes(name)) fail(`var() cycle: ${[...seen, name].join(' → ')}`)
    if (!(name in sc)) {
      if (fallback !== undefined) return resolveVars(fallback, sc, seen)
      fail(`${name} is used and never defined`)
    }
    return resolveVars(sc[name], sc, [...seen, name])
  })
}

/* ---- colours ---------------------------------------------------------------- */

// Splits at the commas (or the spaces) that are not inside brackets.
function splitTop(text, sep) {
  const out = []
  let depth = 0
  let from = 0
  for (let i = 0; i < text.length; i++) {
    const c = text[i]
    if (c === '(') depth++
    else if (c === ')') depth--
    else if (!depth && (sep === ' ' ? /\s/.test(c) : c === sep)) {
      out.push(text.slice(from, i))
      from = i + 1
    }
  }
  out.push(text.slice(from))
  return out.map((s) => s.trim()).filter(Boolean)
}

// Source-over: `top` drawn on `bottom`.
function over(top, bottom) {
  const rest = mul(bottom.a, sub(ONE, top.a))
  const a = add(top.a, rest)
  if (same(a, ZERO)) return { r: ZERO, g: ZERO, b: ZERO, a: ZERO }
  const ch = (k) => div(add(mul(top[k], top.a), mul(bottom[k], rest)), a)
  return { r: ch('r'), g: ch('g'), b: ch('b'), a }
}

// color-mix(in srgb, c1 p1, c2 p2), CSS Color 5: the shares are normalised,
// the channels are mixed premultiplied, and shares that add up to less than
// the whole thin the result.
function colorMix(c1, p1, c2, p2, where) {
  if (p1 === null && p2 === null) [p1, p2] = [Q(1n, 2n), Q(1n, 2n)]
  else if (p1 === null) p1 = sub(ONE, p2)
  else if (p2 === null) p2 = sub(ONE, p1)
  const sum = add(p1, p2)
  if (p1.n < 0n || p2.n < 0n || same(sum, ZERO)) fail(`${where}: a color-mix() whose shares add up to nothing`)
  const w1 = div(p1, sum)
  const w2 = div(p2, sum)
  const a = add(mul(c1.a, w1), mul(c2.a, w2))
  const ch = (k) => (same(a, ZERO) ? ZERO : div(add(mul(mul(c1[k], c1.a), w1), mul(mul(c2[k], c2.a), w2)), a))
  const thin = sum.n < sum.d ? sum : ONE
  return { r: ch('r'), g: ch('g'), b: ch('b'), a: mul(a, thin) }
}

// A resolved CSS colour as exact channels (0 to 255) and alpha (0 to 1), or
// null when the text is not a colour this tool reads.
function parseColor(text, where) {
  const s = text.trim().toLowerCase()
  if (s === 'transparent') return { r: ZERO, g: ZERO, b: ZERO, a: ZERO }
  let m = /^#([0-9a-f]{3,8})$/.exec(s)
  if (m && [3, 4, 6, 8].includes(m[1].length)) {
    let h = m[1]
    if (h.length < 6) h = [...h].map((c) => c + c).join('')
    const n = (k) => Q(BigInt(parseInt(h.slice(k, k + 2), 16)))
    return { r: n(0), g: n(2), b: n(4), a: h.length === 8 ? div(n(6), Q(255n)) : ONE }
  }
  m = /^rgba?\((.*)\)$/.exec(s)
  if (m && !m[1].includes('(')) {
    const parts = m[1].split(/[\s,/]+/).filter(Boolean)
    if (parts.length !== 3 && parts.length !== 4) return null
    const [r, g, b] = parts.slice(0, 3).map((p) => decimal(p, where))
    const alpha = parts[3]
    const a = alpha === undefined ? ONE : alpha.endsWith('%') ? div(decimal(alpha.slice(0, -1), where), Q(100n)) : decimal(alpha, where)
    return { r, g, b, a }
  }
  m = /^color-mix\((.*)\)$/.exec(s)
  if (m) {
    const args = splitTop(m[1], ',')
    if (args.length !== 3 || args[0] !== 'in srgb') fail(`${where}: this tool mixes "in srgb" only, with two colours: ${text}`)
    const part = (arg) => {
      const words = splitTop(arg, ' ')
      const pct = words.filter((w) => /^[0-9.]+%$/.test(w))
      const rest = words.filter((w) => !/^[0-9.]+%$/.test(w))
      if (pct.length > 1 || rest.length !== 1) fail(`${where}: cannot read "${arg}" in ${text}`)
      const colour = parseColor(rest[0], where)
      if (!colour) fail(`${where}: "${rest[0]}" in ${text} is not a colour`)
      return [colour, pct.length ? div(decimal(pct[0].slice(0, -1), where), Q(100n)) : null]
    }
    const [c1, p1] = part(args[1])
    const [c2, p2] = part(args[2])
    return colorMix(c1, p1, c2, p2, where)
  }
  return null
}

// The colour as the plain numbers a token is written with, or a stop.
function plainColor(c, where) {
  const whole = (x, k) => (isWhole(x) && x.n >= 0n && x.n <= 255n ? Number(x.n) : fail(`${where}: ${k} is ${toNumber(x)}, not a whole channel. Decide how to spell it.`))
  const alpha = decimalText(c.a)
  if (alpha === null || c.a.n < 0n || c.a.n > c.a.d) fail(`${where}: alpha ${toNumber(c.a)} is not a short decimal from 0 to 1. Decide how to spell it.`)
  // No alpha, no colour: the browser computes rgba(0, 0, 0, 0) for all of them.
  if (same(c.a, ZERO)) return { r: 0, g: 0, b: 0, a: 0, alpha: '0' }
  return { r: whole(c.r, 'red'), g: whole(c.g, 'green'), b: whole(c.b, 'blue'), a: Number(alpha), alpha }
}

const hex2 = (n) => n.toString(16).toUpperCase().padStart(2, '0')
const hexOf = (c) => `#${hex2(c.r)}${hex2(c.g)}${hex2(c.b)}`
// As 10 §3.2 writes a value: #17161D, #17161D @ 18%, clear.
function spell(c) {
  if (c.a === 0) return 'clear'
  if (c.a === 1) return hexOf(c)
  const pct = decimalText(mul(decimal(c.alpha, 'alpha'), Q(100n)))
  return `${hexOf(c)} @ ${pct}%`
}

/* ---- the token table -------------------------------------------------------- */

// --fill-2 → fill2, on-solid-dim → onSolidDim.
function swiftName(css) {
  const words = css.replace(/^--/, '').split('-')
  const name = words.map((w, i) => (i ? w[0].toUpperCase() + w.slice(1) : w)).join('')
  if (!/^[a-z][A-Za-z0-9]*$/.test(name)) fail(`${css} does not make a Swift name ("${name}")`)
  if (SWIFT_KEYWORDS.has(name)) fail(`${css} would be the Swift name "${name}", which Swift keeps for itself`)
  return name
}

/**
 * Everything the tool resolves, as plain data:
 *   neutral    [{ css, swift, group, note, alias, light, dark }]   10 §3.2, tokens.css order
 *   shadows    [{ css, swift, doc, light, dark }]                  10 §3.5
 *   labels     the seven ids, TrackerLabel's order
 *   roles      [{ css, role, swift, note }]                        the fifteen, tokens.css order
 *   label      { <label>: { <role>: { light, dark } } }            10 §3.3
 *   ringWidth  { light, dark }                                     --solid-ring-w, in px
 *   composites [{ kind, layers, from, use, light: { <label>: colour }, dark }]   10 §3.4
 * A colour is { r, g, b, a, alpha } (alpha: a's own text).
 */
export function resolveTokens() {
  const css = readTokens()
  const { light, labels, scope, words } = css
  const colourOf = (name, theme, label) => {
    const sc = scope(theme, label)
    if (!(name in sc)) fail(`${name} is not defined${label ? ` for ${label}` : ''} (${theme})`)
    return parseColor(resolveVars(sc[name], sc), `${name} (${theme}${label ? `, ${label}` : ''})`)
  }

  // Neutral colour tokens: every :root declaration that is a colour in both
  // themes and is not a label's (--l-<role>, --<label>-<role>).
  const labelToken = new RegExp(`^--(?:l|${labels.join('|')})-`)
  const neutral = []
  for (const name of Object.keys(light)) {
    if (labelToken.test(name)) continue
    const [lightC, darkC] = THEMES.map((t) => colourOf(name, t))
    if (!lightC && !darkC) continue
    if (!lightC || !darkC) fail(`${name} is a colour in one theme and not in the other`)
    // An alias names one other token in both themes (--paper: var(--page)).
    const targets = THEMES.map((t) => /^var\(\s*(--[\w-]+)\s*\)$/.exec(scope(t)[name])?.[1])
    const alias = targets[0] && targets[0] === targets[1] ? targets[0] : null
    neutral.push({
      css: name,
      swift: swiftName(name),
      group: words.groups[name] || '',
      note: words.notes[name] || '',
      alias,
      from: targets.map((t) => t || null),
      light: plainColor(lightC, `${name} (light)`),
      dark: plainColor(darkC, `${name} (dark)`),
    })
  }
  if (!neutral.length) fail(`${TOKENS_CSS}: no colour tokens found on :root`)
  for (const t of neutral) {
    if (t.alias && !neutral.some((o) => o.css === t.alias)) fail(`${t.css} is an alias of ${t.alias}, which is not a colour token`)
  }
  const twice = neutral.map((t) => t.swift).filter((n, i, all) => all.indexOf(n) !== i)
  if (twice.length) fail(`Two tokens make the Swift name ${twice.join(', ')}`)

  // The one colour inside each shadow token.
  const shadows = SHADOWS.map(({ css: name, swift, doc }) => {
    const [l, d] = THEMES.map((theme) => {
      const sc = scope(theme)
      if (!(name in sc)) fail(`${name} is not in ${TOKENS_CSS}; 10 §3.5 names its colour`)
      const literals = sc[name].match(/rgba?\([^)]*\)|#[0-9a-fA-F]{3,8}\b/g) || []
      if (literals.length !== 1) fail(`${name} (${theme}) holds ${literals.length} colour literals, not one: ${sc[name]}`)
      return plainColor(parseColor(literals[0], name), `${name} (${theme})`)
    })
    if (neutral.some((t) => t.swift === swift)) fail(`${name}: a token is already called ${swift}`)
    return { css: name, swift, doc, light: l, dark: d }
  })

  // The roles: every --l-* the [data-label] rule declares, in its order.
  const roles = Object.keys(css.anyLabel)
    .filter((k) => k.startsWith('--l-') && !NOT_A_COLOUR_ROLE.has(k))
    .map((k) => ({ css: k, role: k.slice(4), swift: swiftName(k.slice(4)), note: words.roles[k] || '' }))
  if (!roles.length) fail(`${TOKENS_CSS}: the [data-label] rule declares no --l-* role`)
  const label = {}
  for (const id of labels) {
    label[id] = {}
    for (const r of roles) {
      const pair = THEMES.map((theme) => {
        const c = colourOf(r.css, theme, id)
        if (!c) fail(`${r.css} for ${id} (${theme}) is not a colour: ${resolveVars(scope(theme, id)[r.css], scope(theme, id))}`)
        return plainColor(c, `${r.css} for ${id} (${theme})`)
      })
      label[id][r.role] = { light: pair[0], dark: pair[1] }
    }
  }

  // --solid-ring-w: the ring's width, the one value that is not a colour and
  // still depends on the theme (10 §3.3).
  const ringWidth = Object.fromEntries(
    THEMES.map((theme) => {
      const m = /^([0-9.]+)px$/.exec(scope(theme)['--solid-ring-w'] || '')
      if (!m) fail(`--solid-ring-w (${theme}) is not a length in px`)
      return [theme, Number(decimalText(decimal(m[1], '--solid-ring-w')))]
    }),
  )

  // The composites: each stack resolved in the label's scope, drawn bottom
  // up, and put on the 8-bit grid half up.
  const composites = COMPOSITES.map(({ kind, layers, from, use }) => {
    if (from) {
      const text = fs.readFileSync(path.join(ROOT, from), 'utf8')
      for (const layer of layers.filter((l) => l.startsWith('color-mix('))) {
        if (!text.includes(layer)) fail(`${from} no longer has\n    ${layer}\nThe composite "${kind}" follows that line (10 §3.4). Bring COMPOSITES, LabelTokens.composite and the spec's table up to date.`)
      }
    }
    const byTheme = {}
    for (const theme of THEMES) {
      byTheme[theme] = {}
      for (const id of labels) {
        const where = `composite ${kind} for ${id} (${theme})`
        const sc = scope(theme, id)
        const stack = layers.map((l) => parseColor(resolveVars(l, sc), where) || fail(`${where}: ${l} is not a colour`))
        let acc = stack.at(-1)
        if (!same(acc.a, ONE)) fail(`${where}: the bottom layer ${layers.at(-1)} is translucent`)
        for (let k = stack.length - 2; k >= 0; k--) acc = over(stack[k], acc)
        const ch = (x) => Number(roundHalfUp(x))
        byTheme[theme][id] = { r: ch(acc.r), g: ch(acc.g), b: ch(acc.b), a: 1, alpha: '1', exact: acc }
      }
    }
    return { kind, layers, from: from || TOKENS_CSS, use, ...byTheme }
  })

  return { css, neutral, shadows, labels, roles, label, ringWidth, composites }
}

/* ---- the fixture ------------------------------------------------------------ */

const rgba = (c) => ({ r: c.r, g: c.g, b: c.b, a: c.a })

/**
 * Fixtures/design-tokens.json: what the tool resolved, for the Swift tests to
 * hold the generated constants and the composite function against.
 * trackerkit-data/design-tokens.mjs returns this, so the file is written (and
 * checked) by export-trackerkit-data like every other fixture.
 */
export function fixtureValue() {
  const t = resolveTokens()
  return {
    source: TOKENS_CSS,
    tool: 'ios/Tools/export-tokens.mjs',
    themes: THEMES,
    neutral: t.neutral.map((n) => ({ token: n.css, swift: n.swift, light: rgba(n.light), dark: rgba(n.dark) })),
    shadows: t.shadows.map((s) => ({ token: s.css, swift: s.swift, light: rgba(s.light), dark: rgba(s.dark) })),
    labels: t.labels,
    roles: t.roles.map((r) => r.role),
    labelRoles: t.labels.flatMap((id) =>
      t.roles.map((r) => ({ label: id, role: r.role, swift: r.swift, light: rgba(t.label[id][r.role].light), dark: rgba(t.label[id][r.role].dark) })),
    ),
    solidRingWidth: t.ringWidth,
    composites: t.composites.map((c) => ({
      kind: c.kind,
      layers: c.layers,
      light: Object.fromEntries(t.labels.map((id) => [id, hexOf(c.light[id])])),
      dark: Object.fromEntries(t.labels.map((id) => [id, hexOf(c.dark[id])])),
    })),
  }
}

/* ---- the Swift files -------------------------------------------------------- */

const HEADER = (what) =>
  [
    `// Generated from ${TOKENS_CSS} by ios/Tools/export-tokens.mjs (${what}).`,
    '// Never edit it: change the CSS, run the tool, commit both.',
    '',
  ].join('\n')

const swiftRGBA = (c) => `RGBA(r: ${c.r}, g: ${c.g}, b: ${c.b}${c.a === 1 ? '' : `, a: ${c.alpha}`})`
const sameColour = (x, y) => x.r === y.r && x.g === y.g && x.b === y.b && x.alpha === y.alpha
// One value for both themes where they agree.
const swiftThemed = (l, d) => (sameColour(l, d) ? `ThemedColor(${swiftRGBA(l)})` : `ThemedColor(light: ${swiftRGBA(l)}, dark: ${swiftRGBA(d)})`)
const spellBoth = (l, d) => (sameColour(l, d) ? spell(l) : `${spell(l)} / ${spell(d)}`)
// A CSS comment as a line of a Swift doc comment.
const docText = (s) => s.replace(/\s+/g, ' ').trim()

function neutralSwift(t) {
  const out = [HEADER('10 §3.2, §3.5')]
  out.push(
    '/// Every colour token that is not a label’s, in light and in dark, as raw sRGB',
    '/// values (10 §3.2). The app makes a dynamic colour of each (`Palette`); a view',
    '/// reads those and never these. Each line ends with the value as the spec',
    '/// writes it, light then dark.',
    'public enum NeutralTokens {',
  )
  let group = null
  for (const n of t.neutral) {
    if (n.group !== group) {
      if (group !== null) out.push('')
      group = n.group
      out.push(`    // MARK: ${group || 'Tokens'}`, '')
    }
    const note = n.note ? `: ${docText(n.note)}` : ''
    if (n.alias) {
      out.push(`    /// \`${n.css}\`, another name for \`${n.alias}\`${note}`)
      out.push(`    public static var ${n.swift}: ThemedColor { ${swiftName(n.alias)} }`)
    } else {
      const from = n.from.some(Boolean) ? ` (light: ${n.from[0] ? `\`${n.from[0]}\`` : 'its own'}, dark: ${n.from[1] ? `\`${n.from[1]}\`` : 'its own'})` : ''
      out.push(`    /// \`${n.css}\`${note}${from}`)
      out.push(`    public static let ${n.swift} = ${swiftThemed(n.light, n.dark)} // ${spellBoth(n.light, n.dark)}`)
    }
  }
  out.push('', '    // MARK: Shadow colours (10 §3.5)', '')
  for (const s of t.shadows) {
    out.push(`    /// The colour in \`${s.css}\`: ${s.doc}`)
    out.push(`    public static let ${s.swift} = ${swiftThemed(s.light, s.dark)} // ${spellBoth(s.light, s.dark)}`)
  }
  out.push('}', '')
  out.push(
    `/// The ${t.neutral.length} tokens of \`NeutralTokens\` by name, in the order \`tokens.css\` declares`,
    '/// them, for code that walks them: the contrast pairs, the gallery’s token',
    '/// page. The raw value is the CSS custom property.',
    'public enum NeutralToken: String, CaseIterable, Sendable {',
  )
  for (const n of t.neutral) out.push(`    case ${n.swift} = "${n.css}"`)
  out.push('', '    public var color: ThemedColor {', '        switch self {')
  for (const n of t.neutral) out.push(`        case .${n.swift}: NeutralTokens.${n.swift}`)
  out.push('        }', '    }', '}', '')
  return out.join('\n')
}

function labelSwift(t) {
  const out = [HEADER('10 §3.3')]
  out.push(
    `/// The ${t.roles.length} roles a label paints with (\`--l-*\`), in the order \`tokens.css\``,
    '/// declares them. The raw value is the role’s CSS name (`--l-<raw value>`).',
    'public enum LabelRole: String, CaseIterable, Sendable {',
  )
  for (const r of t.roles) {
    out.push(`    /// \`${r.css}\`${r.note ? `: ${docText(r.note)}` : ''}`)
    out.push(`    case ${r.swift}${r.swift === r.role ? '' : ` = "${r.role}"`}`)
  }
  out.push('}', '')
  out.push(
    '/// One label’s colours, a `ThemedColor` for each role (10 §3.3).',
    'public struct LabelColors: Sendable, Hashable {',
  )
  for (const r of t.roles) out.push(`    public let ${r.swift}: ThemedColor`)
  out.push('', '    public subscript(role: LabelRole) -> ThemedColor {', '        switch role {')
  for (const r of t.roles) out.push(`        case .${r.swift}: ${r.swift}`)
  out.push('        }', '    }', '}', '')
  out.push(
    '/// The label palette: seven labels, each role in light and in dark, as raw',
    '/// sRGB values (10 §3.3). The app builds its `LabelPalette` from',
    '/// `colors(for:)`; a view reads that through the environment’s label and',
    '/// never these. Each line ends with the value as the spec writes it, light',
    '/// then dark.',
    'public enum LabelTokens {',
  )
  for (const id of t.labels) {
    out.push(`    public static let ${id} = LabelColors(`)
    t.roles.forEach((r, i) => {
      const { light, dark } = t.label[id][r.role]
      out.push(`        ${r.swift}: ${swiftThemed(light, dark)}${i < t.roles.length - 1 ? ',' : ''} // ${spellBoth(light, dark)}`)
    })
    out.push('    )', '')
  }
  out.push('    public static func colors(for label: TrackerLabel) -> LabelColors {', '        switch label {')
  for (const id of t.labels) out.push(`        case .${id}: ${id}`)
  out.push('        }', '    }', '')
  out.push(
    '    /// `--solid-ring-w`: how wide the `ring` role is drawn, in points. It is the',
    '    /// one value that is not a colour and still depends on the theme: the',
    '    /// mustard outline in light, the ring every solid gets in dark.',
    '    public static func ringWidth(_ theme: TokenTheme) -> Double {',
    '        switch theme {',
    `        case .light: ${t.ringWidth.light}`,
    `        case .dark: ${t.ringWidth.dark}`,
    '        }',
    '    }',
    '}',
    '',
  )
  return out.join('\n')
}

/* ---- comparing with a browser (--browser) ----------------------------------- */

// Same lookup as scripts/design/shoot-gallery.mjs.
function loadPlaywright() {
  const roots = [path.join(ROOT, 'node_modules/')]
  try {
    roots.push(path.join(execSync('npm root -g', { encoding: 'utf8' }).trim(), '/'))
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
  return fail('Could not find playwright. Install it locally (`npm i --no-save playwright-core`) or globally.')
}

// The pixels of a screenshot: an 8-bit RGB or RGBA png, not interlaced.
function decodePNG(buf) {
  if (buf.readUInt32BE(0) !== 0x89504e47) fail('The screenshot is not a png')
  let at = 8
  let head = null
  const data = []
  while (at < buf.length) {
    const len = buf.readUInt32BE(at)
    const type = buf.toString('latin1', at + 4, at + 8)
    const body = buf.subarray(at + 8, at + 8 + len)
    if (type === 'IHDR') head = { width: body.readUInt32BE(0), height: body.readUInt32BE(4), depth: body[8], colour: body[9], interlace: body[12] }
    if (type === 'IDAT') data.push(body)
    at += 12 + len
  }
  if (!head || head.depth !== 8 || ![2, 6].includes(head.colour) || head.interlace) fail('The screenshot is not an 8-bit RGB png this tool reads')
  const bpp = head.colour === 6 ? 4 : 3
  const stride = head.width * bpp
  const raw = zlib.inflateSync(Buffer.concat(data))
  const px = Buffer.alloc(stride * head.height)
  for (let y = 0; y < head.height; y++) {
    const filter = raw[y * (stride + 1)]
    for (let x = 0; x < stride; x++) {
      const v = raw[y * (stride + 1) + 1 + x]
      const a = x >= bpp ? px[y * stride + x - bpp] : 0
      const b = y ? px[(y - 1) * stride + x] : 0
      const c = x >= bpp && y ? px[(y - 1) * stride + x - bpp] : 0
      const p = a + b - c
      const paeth = Math.abs(p - a) <= Math.abs(p - b) && Math.abs(p - a) <= Math.abs(p - c) ? a : Math.abs(p - b) <= Math.abs(p - c) ? b : c
      px[y * stride + x] = (v + [0, a, b, (a + b) >> 1, paeth][filter]) & 255
    }
  }
  return { ...head, at: (x, y) => ({ r: px[y * stride + x * bpp], g: px[y * stride + x * bpp + 1], b: px[y * stride + x * bpp + 2] }) }
}

// Three questions for Chromium, in the order the tool leans on them.
//   1. What does the cascade compute for each token? Asked of
//      getComputedStyle and held to the tool's value exactly.
//   2. What does color-mix() compute for each mixed layer of a composite?
//      Asked the same way (Chromium answers in floats, to six places) and
//      held to the tool's exact mix within what six places can say.
//   3. What does it draw for each composite's stack? Read back from a
//      screenshot. This one is looser by nature: the raster blends each
//      translucent layer in 8 bits, so a drawn pixel may sit one step off
//      the exact colour for every translucent layer in the stack (10 §3.4).
//      An opaque mix has to be drawn exactly.
async function compareWithBrowser(t) {
  const { chromium } = loadPlaywright()
  const browser = await chromium.launch()
  let bad = 0
  try {
    const CELL = 8
    const page = await browser.newPage({ viewport: { width: CELL * t.labels.length, height: CELL * t.composites.length }, deviceScaleFactor: 1 })
    await page.setContent(`<!doctype html><html><head><style>${t.css.raw}</style><style>html, body { margin: 0 } .c, .c * { position: absolute } .c * { inset: 0 }</style></head><body></body></html>`)
    // The computed background of a probe, for each { css, label } asked, in a theme.
    const computed = (theme, asked) =>
      page.evaluate(
        ({ theme, asked }) => {
          if (theme === 'dark') document.documentElement.dataset.theme = 'dark'
          else delete document.documentElement.dataset.theme
          const probe = document.body.appendChild(document.createElement('div'))
          const out = asked.map(({ css, label }) => {
            if (label) probe.dataset.label = label
            else delete probe.dataset.label
            probe.style.backgroundColor = ''
            probe.style.backgroundColor = css
            return getComputedStyle(probe).backgroundColor
          })
          probe.remove()
          return out
        },
        { theme, asked },
      )

    // 1. The tokens.
    const tokens = [
      ...t.neutral.map((n) => ({ name: n.css, css: `var(${n.css})`, label: null, want: { light: n.light, dark: n.dark } })),
      ...t.labels.flatMap((id) => t.roles.map((r) => ({ name: r.css, css: `var(${r.css})`, label: id, want: t.label[id][r.role] }))),
    ]
    let differ = 0
    for (const theme of THEMES) {
      const got = await computed(theme, tokens.map(({ css, label }) => ({ css, label })))
      tokens.forEach((a, i) => {
        const where = `${a.name}${a.label ? ` for ${a.label}` : ''} (${theme})`
        const theirs = parseColor(got[i], where)
        if (!theirs || !sameColour(plainColor(theirs, where), a.want[theme])) {
          differ++
          console.error(`DIFFERS   ${where}: the tool resolved ${spell(a.want[theme])}, Chromium computes ${got[i]}`)
        }
      })
    }
    bad += differ
    console.log(`${tokens.length * THEMES.length} token values (${tokens.length} tokens and roles, ${THEMES.length} themes): ${differ ? `${differ} differ from` : 'all equal'} Chromium's computed style.`)

    // 2. The mixed layers.
    const mixes = [...new Set(t.composites.flatMap((c) => c.layers.filter((l) => l.startsWith('color-mix('))))]
    const asked = mixes.flatMap((css) => t.labels.map((label) => ({ css, label })))
    const SIX_PLACES = 1e-5
    differ = 0
    for (const theme of THEMES) {
      const got = await computed(theme, asked)
      asked.forEach(({ css, label }, i) => {
        const where = `${css} for ${label} (${theme})`
        const sc = t.css.scope(theme, label)
        const mine = parseColor(resolveVars(css, sc), where)
        const m = /^color\(srgb ([0-9.e-]+) ([0-9.e-]+) ([0-9.e-]+)(?: \/ ([0-9.e-]+))?\)$/.exec(got[i])
        const theirs = m ? { r: m[1] * 255, g: m[2] * 255, b: m[3] * 255, a: m[4] === undefined ? 1 : Number(m[4]) } : null
        const apart = theirs && Math.max(...['r', 'g', 'b'].map((k) => Math.abs(theirs[k] - toNumber(mine[k])) / 255), Math.abs(theirs.a - toNumber(mine.a)))
        if (!theirs || !(apart <= SIX_PLACES)) {
          differ++
          console.error(`DIFFERS   ${where}: the tool mixed ${['r', 'g', 'b', 'a'].map((k) => toNumber(mine[k])).join(' ')}, Chromium computes ${got[i]}`)
        }
      })
    }
    bad += differ
    console.log(`${asked.length * THEMES.length} mixed layers (${mixes.length} color-mix() lines, ${t.labels.length} labels, ${THEMES.length} themes): ${differ ? `${differ} differ from` : 'all equal'} Chromium's computed style, to six places.`)

    // 3. The composites, as drawn: one cell for each kind and label.
    const steps = []
    let off = 0
    for (const theme of THEMES) {
      await page.evaluate(
        ({ theme, labels, composites, CELL }) => {
          if (theme === 'dark') document.documentElement.dataset.theme = 'dark'
          else delete document.documentElement.dataset.theme
          document.body.replaceChildren()
          composites.forEach((layers, row) =>
            labels.forEach((label, col) => {
              const cell = document.body.appendChild(document.createElement('div'))
              cell.className = 'c'
              cell.dataset.label = label
              cell.style.cssText = `left: ${col * CELL}px; top: ${row * CELL}px; width: ${CELL}px; height: ${CELL}px`
              // Bottom first, so each layer is drawn on the ones before it.
              for (const css of [...layers].reverse()) cell.appendChild(document.createElement('div')).style.background = css
            }),
          )
        },
        { theme, labels: t.labels, composites: t.composites.map((c) => c.layers), CELL },
      )
      const shot = decodePNG(await page.screenshot())
      t.composites.forEach((c, row) =>
        t.labels.forEach((id, col) => {
          const drawn = shot.at(col * CELL + CELL / 2, row * CELL + CELL / 2)
          const mine = c[theme][id]
          const step = Math.max(Math.abs(drawn.r - mine.r), Math.abs(drawn.g - mine.g), Math.abs(drawn.b - mine.b))
          steps[step] = (steps[step] || 0) + 1
          // One step for each layer that is drawn over another.
          if (step > c.layers.length - 1) {
            off++
            console.error(`DIFFERS   ${c.kind} for ${id} (${theme}): the tool has ${hexOf(mine)}, Chromium draws ${hexOf(drawn)}, ${step} steps away with ${c.layers.length - 1} translucent layers`)
          }
        }),
      )
    }
    bad += off
    const tally = [...steps.keys()].filter((k) => steps[k]).map((k) => `${steps[k]} ${['equal', 'one step away', 'two steps away'][k] ?? `${k} steps away`}`)
    console.log(`${t.composites.length * t.labels.length * THEMES.length} composites drawn (${t.composites.length} kinds, ${t.labels.length} labels, ${THEMES.length} themes): ${tally.join(', ')}; ${off ? `${off} are further off than their translucent layers allow` : 'none further off than its translucent layers allow (one step each)'}.`)
  } finally {
    await browser.close()
  }
  return bad
}

/* ---- running ---------------------------------------------------------------- */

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

async function main() {
  const args = process.argv.slice(2)
  const known = ['--check', '--list', '--browser']
  const unknown = args.filter((a) => !known.includes(a))
  if (unknown.length) fail(`Unknown argument ${unknown.join(' ')}. Have: ${known.join(', ')}`)
  const check = args.includes('--check')

  const t = resolveTokens()

  if (args.includes('--list')) {
    const rows = [
      ...t.neutral.map((n) => [n.css, spell(n.light), spell(n.dark)]),
      ...t.shadows.map((s) => [`${s.css} (its colour)`, spell(s.light), spell(s.dark)]),
      ...t.labels.flatMap((id) => t.roles.map((r) => [`${r.css} [${id}]`, spell(t.label[id][r.role].light), spell(t.label[id][r.role].dark)])),
      ...t.composites.flatMap((c) => t.labels.map((id) => [`${c.kind} [${id}]`, hexOf(c.light[id]), hexOf(c.dark[id])])),
    ]
    const wide = [0, 1].map((k) => Math.max(...rows.map((r) => r[k].length)))
    for (const r of rows) console.log(`${r[0].padEnd(wide[0])}  ${r[1].padEnd(wide[1])}  ${r[2]}`)
    return
  }

  if (args.includes('--browser')) {
    if (await compareWithBrowser(t)) process.exitCode = 1
    return
  }

  let bad = 0
  for (const [file, text] of [
    [NEUTRAL_SWIFT, neutralSwift(t)],
    [LABEL_SWIFT, labelSwift(t)],
  ]) {
    const status = put(file, text, check)
    if (status === 'MISSING' || status === 'STALE') bad++
    console.log(`${status.padEnd(9)} ${file}`)
  }
  // The fixture, by the tool that owns Fixtures/. It prints the file's line,
  // and says so itself when a check finds the file stale.
  const data = spawnSync(process.execPath, [path.join(ROOT, DATA_TOOL), ...(check ? ['--check'] : []), '--only', FIXTURE_NAME], { cwd: ROOT, stdio: 'inherit' })
  if (data.status !== 0) {
    process.exitCode = 1
    if (!check) console.error(`${FIXTURE} was not written: ${DATA_TOOL} --only ${FIXTURE_NAME} failed.`)
  } else if (bad) {
    console.error('Outputs are not current. Run the tool without --check and commit what changes.')
  }
  if (bad) process.exitCode = 1
}

// Run only as a command: trackerkit-data/design-tokens.mjs imports this file.
if (process.argv[1] && path.resolve(process.argv[1]) === SELF) {
  main().catch((err) => {
    console.error(told(err))
    process.exitCode = 1
  })
}
