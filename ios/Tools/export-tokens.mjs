#!/usr/bin/env node
/**
 * ios/Tools/export-tokens.mjs: Concept D's colour tokens as Swift, written
 * from the web's own tokens so nothing is hand-typed
 * (docs/ios/port/10-design-system.md §3.2–3.3 "Generated from tokens.css",
 * §3.7, §13; 00-conventions §1.1).
 *
 *   node ios/Tools/export-tokens.mjs      (from the repo root, Node 22)
 *
 * Run it after changing src/ui/tokens.css or the pairs in
 * scripts/design/check-tokens.mjs, and commit what it writes with that
 * change. It is deterministic and idempotent: a file whose bytes would not
 * change is left alone, so a second run writes nothing.
 *
 * It reads tokens.css through check-tokens.mjs's own code: the script's
 * constants, parser, colour maths and pair list (from `const LABELS` up to its
 * "run" section) are evaluated as they stand, so every value and ratio here is
 * the one the web's check computes. Each pair is then evaluated as the
 * script's `evalPair` does, and the tool runs `check-tokens.mjs --verbose`
 * itself and stops unless every printed contrast line (and every decorative
 * line) matches its own, character for character.
 *
 * What it writes (P = the TrackerKit package, ios/Packages/TrackerKit):
 *
 *   P/Sources/TrackerKit/DesignTokens/NeutralTokens.swift
 *       every non-label colour token (10 §3.2): each `--x` on `:root` whose
 *       value resolves to a colour in both themes, in tokens.css's order,
 *       grouped by its "@group" and carrying its comment; a token that is
 *       the same `var(--y)` in both themes is an alias of `y`; the four
 *       shadow colours of 10 §3.5 (each shadow token's first colour); and
 *       `byCSSName`, every colour token by its CSS name.
 *   P/Sources/TrackerKit/DesignTokens/LabelTokens.swift
 *       `LabelRole` (the fifteen `--l-*` roles, in check-tokens' L_ROLES
 *       order, each with tokens.css's comment), `LabelColors` (one label's
 *       roles), `LabelTokens` (the seven labels' roles in both themes, each
 *       `--l-<role>` resolved in the label's `[data-label]` scope, grey for
 *       grey; 10 §3.3) and `ringWidth` (`--solid-ring-w`).
 *   P/Tests/TrackerKitTests/Design/TokenOracle.swift
 *       what ContrastTests checks the Swift port against: every contrast
 *       check check-tokens.mjs makes (520 at web ddecb23), in its order, with
 *       its exact ratio and printed colours; the decorative pairs; the
 *       iOS-only `--l-mark` on `--sunken` pair (10 §3.7, C-191); the
 *       composites of 10 §3.4 (from the CSS modules' `color-mix` and
 *       layering, ported in COMPOSITES below); and src/app/theme.js
 *       PAGE_COLORS.
 */

import { spawnSync } from 'node:child_process'
import { existsSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'
import vm from 'node:vm'

const SELF = fileURLToPath(import.meta.url)
const ROOT = resolve(dirname(SELF), '../..')
const PKG = 'ios/Packages/TrackerKit'
const TOKENS_CSS = 'src/ui/tokens.css'
const CHECK = 'scripts/design/check-tokens.mjs'
const THEME_JS = 'src/app/theme.js'
const OUT = {
  neutral: `${PKG}/Sources/TrackerKit/DesignTokens/NeutralTokens.swift`,
  label: `${PKG}/Sources/TrackerKit/DesignTokens/LabelTokens.swift`,
  oracle: `${PKG}/Tests/TrackerKitTests/Design/TokenOracle.swift`,
  custom: `${PKG}/Tests/TrackerKitTests/Fixtures/custom-colours.json`,
}
const RUN_MARKER = '// ---------------------------------------------------------------- run'

function fail(message) {
  console.error(`export-tokens: ${message}`)
  process.exit(1)
}

// ------------------------------------------------------------ check-tokens

/** check-tokens.mjs's constants, parser, maths and pairs, evaluated as they stand. */
function loadCheckTokens() {
  const src = readFileSync(join(ROOT, CHECK), 'utf8')
  const from = src.indexOf('const LABELS = [')
  const to = src.indexOf(RUN_MARKER)
  if (from < 0 || to < 0 || to < from) fail(`${CHECK} no longer has "const LABELS = [" before its "run" section; update this tool`)
  const code =
    src.slice(from, to) +
    '\n;({ LABELS, THEMES, L_ROLES, rootLight, rootDark, anyLabel, tokenValue, parseColor, over, luminance, ratio, hex, colorOf, pairs, decorative })'
  const T = vm.runInNewContext(code, { readFileSync, TOKENS: join(ROOT, TOKENS_CSS) }, { filename: CHECK })
  for (const k of ['LABELS', 'THEMES', 'L_ROLES', 'pairs', 'decorative']) if (!Array.isArray(T[k])) fail(`${CHECK}: ${k} is not an array`)
  return T
}

/** check-tokens' evalPair, returning what it prints and the exact ratio. */
function evaluate(T, p, theme, label) {
  const bg = T.colorOf(p.bg, theme, label)
  let r
  let fgHex
  if (p.swatch) {
    const solid = T.colorOf('--l-solid', theme, label)
    const ring = T.over(T.parseColor(T.tokenValue('--l-ring', theme, label)), solid)
    r = Math.max(T.ratio(solid, bg), T.ratio(ring, bg))
    fgHex = `${T.hex(solid)} ring ${T.hex(ring)}`
  } else {
    const stack = [].concat(p.fg)
    const fg = stack.length > 1 ? T.colorOf(stack, theme, label) : T.over(T.parseColor(T.tokenValue(stack[0], theme, label)), bg)
    r = T.ratio(fg, bg)
    fgHex = T.hex(fg)
  }
  const name = `${[].concat(p.fg)[0]} on ${[].concat(p.bg).join(' over ')}`
  const where = `${theme}${label ? ' ' + label : ''}`
  const ok = r >= p.min
  const line = `${ok ? 'ok  ' : 'FAIL'} ${r.toFixed(2).padStart(5)}:1 (min ${p.min}) ${where.padEnd(14)} ${name}  ${fgHex} / ${T.hex(bg)}${p.note ? '  · ' + p.note : ''}`
  return { fg: [].concat(p.fg), bg: [].concat(p.bg), theme, label: label ?? null, min: p.min, note: p.note ?? null, ratio: r, fgHex, bgHex: T.hex(bg), line }
}

/** Every check in the script's order: theme, then pair, then label. */
function expand(T, pairs) {
  const out = []
  for (const theme of T.THEMES)
    for (const p of pairs) {
      if (p.labels) for (const label of T.LABELS) out.push(evaluate(T, p, theme, label))
      else out.push(evaluate(T, p, theme))
    }
  return out
}

function decorativeRows(T) {
  const out = []
  for (const theme of T.THEMES)
    for (const [fg, bg] of T.decorative) {
      const r = T.ratio(T.colorOf(fg, theme), T.colorOf(bg, theme))
      out.push({ fg, bg, theme, ratio: r, line: `     ${r.toFixed(2).padStart(5)}:1 ${theme.padEnd(14)} ${fg} on ${bg}` })
    }
  return out
}

/** Runs the real script and compares its printed lines with ours. */
function crossCheck(checks, decorative) {
  const run = spawnSync(process.execPath, [join(ROOT, CHECK), '--verbose'], { cwd: ROOT, encoding: 'utf8', maxBuffer: 64 * 1024 * 1024 })
  const out = (run.stdout || '').split('\n')
  const printed = out.filter((l) => l.startsWith('ok   ') || l.startsWith('FAIL '))
  const ours = checks.map((c) => c.line)
  if (printed.length !== ours.length) fail(`${CHECK} printed ${printed.length} contrast lines; this tool evaluates ${ours.length}`)
  for (let i = 0; i < ours.length; i++)
    if (printed[i] !== ours[i]) fail(`contrast line ${i + 1} differs from ${CHECK}:\n  script: ${printed[i]}\n  tool:   ${ours[i]}`)
  const at = out.indexOf('decorative (not asserted):')
  const printedDecorative = at < 0 ? [] : out.slice(at + 1, at + 1 + decorative.length)
  for (let i = 0; i < decorative.length; i++)
    if (printedDecorative[i] !== decorative[i].line)
      fail(`decorative line ${i + 1} differs from ${CHECK}:\n  script: ${printedDecorative[i]}\n  tool:   ${decorative[i].line}`)
  const summary = out.find((l) => /^\d+ contrast checks in /.test(l))
  if (!summary || Number(summary.split(' ')[0]) !== checks.length) fail(`${CHECK}'s summary (${summary}) does not count ${checks.length} checks`)
  return summary
}

// ------------------------------------------------------------ composites (10 §3.4)

const CLEAR = { r: 0, g: 0, b: 0, a: 0 }

/** color-mix(in srgb, x p, y): premultiplied, as RGBA.mix in Swift. */
function mix(x, y, fraction) {
  const rest = 1 - fraction
  const a = x.a * fraction + y.a * rest
  if (a === 0) return { ...CLEAR }
  const ch = (k) => (x[k] * x.a * fraction + y[k] * y.a * rest) / a
  return { r: ch('r'), g: ch('g'), b: ch('b'), a }
}

// Each from the CSS module that draws it (case names are Swift's LabelComposite).
const COMPOSITES = [
  ['washOnSolid', 'RepeatForm panel, nudges, a pick on a card: --on-solid-wash over --l-solid', (c, o) => o(c('--on-solid-wash'), c('--l-solid'))],
  ['wash2OnSolid', 'the Off your profile pill: --on-solid-wash-2 over --l-solid', (c, o) => o(c('--on-solid-wash-2'), c('--l-solid'))],
  ['glassOnSolid', 'an unselected answer or pick on a card: --l-glass over --l-solid', (c, o) => o(c('--l-glass'), c('--l-solid'))],
  ['onSolidLineOnSolid', 'an outline button on a card: --l-on-solid-line over --l-solid', (c, o) => o(c('--l-on-solid-line'), c('--l-solid'))],
  ['onSolid16OnSolid', 'SolidHero.module.css .icon: color-mix(--l-on-solid 16%, transparent) over --l-solid', (c, o) => o(mix(c('--l-on-solid'), CLEAR, 0.16), c('--l-solid'))],
  ['onSolid25OnSolid', "ProgressBar.module.css on-solid --track: color-mix(--l-on-solid 25%, transparent) over --l-solid", (c, o) => o(mix(c('--l-on-solid'), CLEAR, 0.25), c('--l-solid'))],
  ['onSolid12OverWashOnSolid', 'RepeatForm.module.css .row on its panel: color-mix(--l-on-solid 12%, transparent) over the wash over --l-solid', (c, o) => o(mix(c('--l-on-solid'), CLEAR, 0.12), o(c('--on-solid-wash'), c('--l-solid')))],
  ['missLine', 'DayBoxes.module.css --miss-line: color-mix(--l-mark 78%, --l-tint)', (c) => mix(c('--l-mark'), c('--l-tint'), 0.78)],
  ['tint85Mark', 'TrackerRow.module.css tint action hover: color-mix(--l-tint 85%, --l-mark)', (c) => mix(c('--l-tint'), c('--l-mark'), 0.85)],
  ['tint92Mark', 'Tile.module.css hover: color-mix(--l-tint 92%, --l-mark)', (c) => mix(c('--l-tint'), c('--l-mark'), 0.92)],
  ['tint90Ink', 'RatingInput.module.css cursor on a page: color-mix(--l-tint, --l-ink 10%)', (c) => mix(c('--l-tint'), c('--l-ink'), 0.9)],
  ['surface65OnTint', 'Tile.module.css .sessionRow: color-mix(--surface 65%, transparent) over --l-tint', (c, o) => o(mix(c('--surface'), CLEAR, 0.65), c('--l-tint'))],
]

function compositeRows(T) {
  const out = []
  for (const theme of T.THEMES)
    for (const [kind, , f] of COMPOSITES)
      for (const label of T.LABELS) {
        const c = (name) => T.parseColor(T.tokenValue(name, theme, label))
        const v = f(c, T.over)
        out.push({ kind, theme, label, ...v, hex: T.hex(v) })
      }
  return out
}

// ------------------------------------------------------------ tokens.css

const camel = (cssName) => cssName.replace(/^--/, '').replace(/-([a-z0-9])/g, (_, ch) => ch.toUpperCase())

/** The first `:root {` block of tokens.css, line by line, with its groups and comments. */
function rootDeclarations(css) {
  const start = css.search(/^:root \{/m)
  if (start < 0) fail(`${TOKENS_CSS} has no ":root {" block`)
  let depth = 0
  let end = start
  for (let i = css.indexOf('{', start); i < css.length; i++) {
    if (css[i] === '{') depth++
    else if (css[i] === '}' && --depth === 0) {
      end = i
      break
    }
  }
  const out = []
  let group = null
  let inComment = false
  for (const line of css.slice(start, end).split('\n')) {
    const g = line.match(/\/\*\s*@group\s+(.*?)\s*\*\//)
    if (g) group = g[1]
    // Skip text inside a multi-line comment.
    let text = line
    if (inComment) {
      const close = text.indexOf('*/')
      if (close < 0) continue
      text = text.slice(close + 2)
      inComment = false
    }
    const decls = [...text.matchAll(/(--[\w-]+)\s*:\s*([^;]+);/g)]
    const tail = text.slice(decls.length ? decls.at(-1).index + decls.at(-1)[0].length : 0)
    const comment = decls.length === 1 ? tail.match(/\/\*\s*(.*?)\s*\*\//)?.[1] ?? null : null
    for (const d of decls) out.push({ name: d[1], group, comment })
    const lastOpen = text.lastIndexOf('/*')
    if (lastOpen >= 0 && text.indexOf('*/', lastOpen) < 0) inComment = true
  }
  return out
}

/** The `--l-*` role comments in tokens.css's "Label roles" block. */
function roleComments(css) {
  const at = css.indexOf(' * Label roles.')
  if (at < 0) return {}
  const block = css.slice(at, css.indexOf('*/', at))
  const out = {}
  let current = null
  for (const line of block.split('\n')) {
    const start = line.match(/^\s*\*\s+(--l-[\w-]+)\s+(.*)$/)
    if (start) {
      current = start[1]
      out[current] = start[2].trim()
      continue
    }
    const more = line.match(/^\s*\*\s{10,}(.*)$/)
    if (more && current) out[current] += ' ' + more[1].trim()
    else current = null
  }
  return out
}

// ------------------------------------------------------------ Swift text

function swiftDouble(x) {
  if (!Number.isFinite(x)) fail(`not a finite number: ${x}`)
  return String(x)
}

function swiftString(s) {
  if (s == null) return 'nil'
  const text = JSON.stringify(s)
  if (/\\u/.test(text)) fail(`a string Swift cannot read as written: ${text}`)
  return text
}

function rgbaLiteral(c) {
  if (c.r === 0 && c.g === 0 && c.b === 0 && c.a === 0) return '.clear'
  for (const v of [c.r, c.g, c.b]) if (!Number.isInteger(v) || v < 0 || v > 255) fail(`a channel is not a byte: ${JSON.stringify(c)}`)
  const hex = '0x' + [c.r, c.g, c.b].map((v) => v.toString(16).padStart(2, '0')).join('').toUpperCase()
  return c.a === 1 ? `RGBA(${hex})` : `RGBA(${hex}, a: ${swiftDouble(c.a)})`
}

function themedLiteral(light, dark) {
  const l = rgbaLiteral(light)
  const d = rgbaLiteral(dark)
  return l === d ? `ThemedColor(${l === '.clear' ? 'RGBA.clear' : l})` : `ThemedColor(light: ${l}, dark: ${d})`
}

const GENERATED = (what) =>
  [
    `// Generated by ios/Tools/export-tokens.mjs from ${what}.`,
    '// Do not edit: change the source and run the tool (ios/Tools/README.md).',
  ].join('\n')

function neutralSwift(T, css) {
  const labelPrefixes = T.LABELS.map((l) => `--${l}-`)
  const colourOf = (name, theme) => {
    try {
      return T.parseColor(T.tokenValue(name, theme))
    } catch {
      return null
    }
  }
  const seen = new Set()
  const tokens = []
  for (const d of rootDeclarations(css)) {
    if (seen.has(d.name)) continue
    seen.add(d.name)
    if (d.name.startsWith('--l-') || labelPrefixes.some((p) => d.name.startsWith(p))) continue
    const light = colourOf(d.name, 'light')
    const dark = colourOf(d.name, 'dark')
    if (!light || !dark) continue
    tokens.push({ ...d, light, dark })
  }
  for (const name of Object.keys(T.rootDark)) {
    if (seen.has(name) || name.startsWith('--l-') || labelPrefixes.some((p) => name.startsWith(p))) continue
    const light = colourOf(name, 'light')
    const dark = colourOf(name, 'dark')
    if (light && dark) tokens.push({ name, group: null, comment: null, light, dark })
  }
  const names = new Set(tokens.map((t) => t.name))
  const aliasOf = (name) => {
    const raw = T.rootLight[name]
    const m = /^var\(\s*(--[\w-]+)\s*\)$/.exec(raw ?? '')
    return m && raw === T.rootDark[name] && names.has(m[1]) ? m[1] : null
  }

  const shadows = [
    ['raisedShadow', '--shadow-raised'],
    ['sheetShadow', '--shadow-sheet'],
    ['dialogShadow', '--shadow-dialog'],
    ['cardShadow', '--shadow-card'],
  ].map(([swift, css]) => {
    const pick = (theme) => {
      const m = T.tokenValue(css, theme).match(/rgba?\([^)]*\)|#[0-9a-fA-F]{3,8}\b/)
      const c = m && T.parseColor(m[0])
      if (!c) fail(`${css} holds no colour in ${theme}`)
      return c
    }
    return { swift, css, light: pick('light'), dark: pick('dark') }
  })

  // The spectrum that rings Any colour (D-37): a conic gradient's stops, in
  // order. A gradient is no colour, so it is read here by itself.
  const spectrum = (() => {
    const raw = T.tokenValue('--spectrum', 'light')
    if (raw !== T.tokenValue('--spectrum', 'dark')) fail('--spectrum differs between the themes')
    const stops = [...raw.matchAll(/#[0-9a-fA-F]{6}\b/g)].map((m) => T.parseColor(m[0]))
    const inner = raw.replace(/^conic-gradient\(from 0deg,/, '').replace(/\)$/, '')
    if (inner === raw || stops.length < 3 || inner.split(',').length !== stops.length) {
      fail('--spectrum is not a conic gradient from 0deg of hex stops alone')
    }
    return stops
  })()

  const lines = [
    GENERATED(`${TOKENS_CSS} (light \`:root\`, dark \`:root[data-theme="dark"]\`)`),
    '// docs/ios/port/10-design-system.md §3.2 (the neutral, line, text, check-in',
    '// and depth colours) and §3.5 (the shadow colours). The app wraps each in',
    '// `Palette` (10 §3.1); nothing else reads these.',
    '',
    'import Foundation',
    '',
    '/// Every colour token of Concept D that is not a label role, light and dark.',
    'public enum NeutralTokens {',
  ]
  let group
  for (const t of tokens) {
    if (t.group !== group) {
      group = t.group
      if (group) lines.push(`    // MARK: ${group}`, '')
    }
    const alias = aliasOf(t.name)
    lines.push(`    /// \`${t.name}\`${t.comment ? `: ${t.comment}` : alias ? `, the same as \`${alias}\`` : ''}`)
    if (alias) lines.push(`    public static var ${camel(t.name)}: ThemedColor { ${camel(alias)} }`, '')
    else lines.push(`    public static let ${camel(t.name)} = ${themedLiteral(t.light, t.dark)}`, '')
  }
  lines.push('    // MARK: Shadow colours (10 §3.5)', '')
  for (const s of shadows) {
    lines.push(`    /// The colour of \`${s.css}\`'s first shadow.`)
    lines.push(`    public static let ${s.swift} = ${themedLiteral(s.light, s.dark)}`, '')
  }
  lines.push('    // MARK: The spectrum (web D-37)', '')
  lines.push("    /// `--spectrum`'s stops, in order: a conic gradient from the top, clockwise,")
  lines.push('    /// the ring of Any colour. The same in both themes; paint, not a role.')
  lines.push('    public static let spectrum: [RGBA] = [')
  for (const c of spectrum) lines.push(`        ${rgbaLiteral(c)},`)
  lines.push('    ]', '')
  lines.push('    /// Every colour token above by its CSS name (`"--fill-2"`), aliases included.')
  lines.push('    public static let byCSSName: [String: ThemedColor] = [')
  for (const t of tokens) lines.push(`        ${swiftString(t.name)}: ${camel(t.name)},`)
  lines.push('    ]', '}', '')
  return { text: lines.join('\n'), tokens, shadows }
}

function labelSwift(T, css) {
  const declared = Object.keys(T.anyLabel)
    .filter((k) => k.startsWith('--l-') && k !== '--l-ring-shadow')
    .map((k) => k.slice(4))
  if (declared.join() !== T.L_ROLES.join())
    fail(`tokens.css's [data-label] roles (${declared}) are not check-tokens.mjs's L_ROLES (${T.L_ROLES})`)
  const comments = roleComments(css)
  const roles = T.L_ROLES.map((role) => ({ role, swift: camel(role), comment: comments[`--l-${role}`] ?? null }))
  const value = (role, theme, label) => {
    const c = T.parseColor(T.tokenValue(`--l-${role}`, theme, label))
    if (!c) fail(`--l-${role} for ${label} (${theme}) is not a colour`)
    return c
  }
  const width = (theme) => {
    const v = T.tokenValue('--solid-ring-w', theme)
    const m = /^(\d+(?:\.\d+)?)px$/.exec(v)
    if (!m) fail(`--solid-ring-w is ${v} in ${theme}`)
    return Number(m[1])
  }

  const lines = [
    GENERATED(`${TOKENS_CSS} (each \`--l-<role>\` resolved in its \`[data-label]\` scope, both themes)`),
    '// docs/ios/port/10-design-system.md §3.3: seven labels × fifteen roles × two',
    '// themes. The app builds `LabelPalette` from these (10 §3.1).',
    '',
    'import Foundation',
    '',
    '/// The fifteen roles a tracker label paints with (`--l-<role>`); the raw',
    '/// value is the CSS role name.',
    'public enum LabelRole: String, CaseIterable, Sendable {',
  ]
  for (const r of roles) {
    if (r.comment) lines.push(`    /// \`--l-${r.role}\`: ${r.comment}`)
    lines.push(`    case ${r.swift} = ${swiftString(r.role)}`)
  }
  lines.push('}', '')
  lines.push('/// One label\'s fifteen roles, each in both themes.')
  lines.push('public struct LabelColors: Sendable, Hashable {')
  for (const r of roles) lines.push(`    public let ${r.swift}: ThemedColor`)
  lines.push('')
  lines.push(`    public init(${roles.map((r) => `${r.swift}: ThemedColor`).join(', ')}) {`)
  for (const r of roles) lines.push(`        self.${r.swift} = ${r.swift}`)
  lines.push('    }', '')
  lines.push('    /// The colour of one role.')
  lines.push('    public subscript(_ role: LabelRole) -> ThemedColor {')
  lines.push('        switch role {')
  for (const r of roles) lines.push(`        case .${r.swift}: ${r.swift}`)
  lines.push('        }', '    }', '}', '')
  lines.push('/// Each label\'s roles (grey is `[data-label]`\'s default, the roles an')
  lines.push('/// absent or unknown label reads).')
  lines.push('public enum LabelTokens {')
  for (const label of T.LABELS) {
    lines.push(`    public static let ${label} = LabelColors(`)
    roles.forEach((r, i) =>
      lines.push(`        ${r.swift}: ${themedLiteral(value(r.role, 'light', label), value(r.role, 'dark', label))}${i < roles.length - 1 ? ',' : ''}`),
    )
    lines.push('    )', '')
  }
  lines.push('    /// The roles of a label: written out above for the seven named ones, worked')
  lines.push('    /// out by `CustomColor` for a colour of the owner\'s own (web D-37).')
  lines.push('    public static func colors(_ label: TrackerLabel) -> LabelColors {')
  lines.push('        switch label {')
  for (const label of T.LABELS) lines.push(`        case .${label}: ${label}`)
  lines.push('        default: CustomColor.roles(label.rawValue)?.colors ?? grey')
  lines.push('        }', '    }', '')
  lines.push('    /// One role of a label.')
  lines.push('    public static func color(_ role: LabelRole, _ label: TrackerLabel) -> ThemedColor {')
  lines.push('        colors(label)[role]')
  lines.push('    }', '')
  lines.push('    /// `--solid-ring-w`: the width of `ring`, the inner ring a solid gets on a')
  lines.push('    /// surface (the one value, not a colour, that depends on the theme; 10 §3.3).')
  lines.push('    public static func ringWidth(_ theme: ThemedColor.Theme) -> Double {')
  lines.push('        switch theme {')
  lines.push(`        case .light: ${swiftDouble(width('light'))}`)
  lines.push(`        case .dark: ${swiftDouble(width('dark'))}`)
  lines.push('        }', '    }', '}', '')
  return lines.join('\n')
}

function oracleSwift(T, checks, decorative, sunken, composites, pageColors, summary) {
  const list = (xs) => `[${xs.map(swiftString).join(', ')}]`
  const check = (c) =>
    `        Check(fg: ${list(c.fg)}, bg: ${list(c.bg)}, theme: ${swiftString(c.theme)}, label: ${swiftString(c.label)}, ` +
    `min: ${swiftDouble(c.min)}, note: ${swiftString(c.note)}, ratio: ${swiftDouble(c.ratio)}, fgHex: ${swiftString(c.fgHex)}, bgHex: ${swiftString(c.bgHex)}),`
  const lines = [
    GENERATED(`${CHECK} (its pairs and maths on ${TOKENS_CSS}), ${THEME_JS} and the composites of 10 §3.4`),
    '// What ContrastTests checks the Swift port against (docs/ios/port/10-design-system.md',
    `// §3.4, §3.7, §13). ${CHECK} at generation printed:`,
    `// "${summary.split(',')[0]}".`,
    '// A helper, not a suite.',
    '',
    'enum TokenOracle {',
    '    struct Check {',
    '        let fg: [String]',
    '        let bg: [String]',
    '        let theme: String',
    '        let label: String?',
    '        let min: Double',
    '        let note: String?',
    '        let ratio: Double',
    '        let fgHex: String',
    '        let bgHex: String',
    '    }',
    '',
    '    struct Decorative {',
    '        let fg: String',
    '        let bg: String',
    '        let theme: String',
    '        let ratio: Double',
    '    }',
    '',
    '    struct Composite {',
    '        let kind: String',
    '        let theme: String',
    '        let label: String',
    '        let r: Double',
    '        let g: Double',
    '        let b: Double',
    '        let a: Double',
    '        let hex: String',
    '    }',
    '',
    `    /// check-tokens.mjs's LABELS, in its order.`,
    `    static let labels: [String] = ${list(T.LABELS)}`,
    '',
    `    /// check-tokens.mjs's L_ROLES, in its order.`,
    `    static let roles: [String] = ${list(T.L_ROLES)}`,
    '',
    `    /// src/app/theme.js PAGE_COLORS (the pre-paint page colour), as check-tokens' hex().`,
    `    static let pageColors: [String: String] = [${T.THEMES.map((t) => `${swiftString(t)}: ${swiftString(pageColors[t])}`).join(', ')}]`,
    '',
    `    /// Every check check-tokens.mjs makes, in its order (theme, pair, label).`,
    '    static let checks: [Check] = [',
    ...checks.map(check),
    '    ]',
    '',
    '    /// The decorative pairs (printed with --verbose, never asserted).',
    '    static let decorative: [Decorative] = [',
    ...decorative.map(
      (d) => `        Decorative(fg: ${swiftString(d.fg)}, bg: ${swiftString(d.bg)}, theme: ${swiftString(d.theme)}, ratio: ${swiftDouble(d.ratio)}),`,
    ),
    '    ]',
    '',
    '    /// The iOS-only pair: --l-mark on --sunken, 3:1, each label (10 §3.7, C-191).',
    '    static let markOnSunken: [Check] = [',
    ...sunken.map(check),
    '    ]',
    '',
    '    /// The composites of 10 §3.4, exact and as hex().',
    '    static let composites: [Composite] = [',
    ...composites.map(
      (c) =>
        `        Composite(kind: ${swiftString(c.kind)}, theme: ${swiftString(c.theme)}, label: ${swiftString(c.label)}, ` +
        `r: ${swiftDouble(c.r)}, g: ${swiftDouble(c.g)}, b: ${swiftDouble(c.b)}, a: ${swiftDouble(c.a)}, hex: ${swiftString(c.hex)}),`,
    ),
    '    ]',
    '}',
    '',
  ]
  return lines.join('\n')
}

// ------------------------------------------------------------ main

const T = loadCheckTokens()
const css = readFileSync(join(ROOT, TOKENS_CSS), 'utf8')
const checks = expand(T, T.pairs)
const decorative = decorativeRows(T)
const summary = crossCheck(checks, decorative)
const sunken = expand(T, [{ fg: '--l-mark', bg: '--sunken', min: 3, labels: true, note: "a route in the import sheet's rows" }])
const composites = compositeRows(T)
const theme = await import(pathToFileURL(join(ROOT, THEME_JS)).href)
const pageColors = Object.fromEntries(
  T.THEMES.map((t) => {
    const c = T.parseColor(theme.PAGE_COLORS[t] || '')
    if (!c) fail(`${THEME_JS} PAGE_COLORS.${t} is not a colour`)
    return [t, T.hex(c)]
  }),
)

// ---------------------------------------------------- a colour of your own

/**
 * What src/utils/customColor.js#customRoles answers for the colours
 * check-tokens.mjs sweeps (web D-37), for CustomColorTests: every colour in
 * the sweep, one in twenty of them with all its roles written out, and one
 * digest over all of them. A colour is one line:
 *
 *   <hex>|<solid>|<nudged 0 or 1>|<white words 0 or 1>|<light's 15 roles>|<dark's 15 roles>
 *
 * with each role as check-tokens' `hex()` writes a colour (`#RRGGBB`, then
 * `@` and the alpha when it is under 1; `transparent` is `#000000@0`), in
 * ROLE_NAMES' order. The sweep is check-tokens' own, copied (it is in the
 * script's run section, which this tool does not evaluate); its size is held
 * to the count the script prints.
 */
async function customFixture(T, summary) {
  const custom = await import(pathToFileURL(join(ROOT, 'src/utils/customColor.js')).href)
  const h2 = (n) => n.toString(16).padStart(2, '0')
  const sweep = new Set()
  for (let r = 0; r < 256; r += 17) for (let g = 0; g < 256; g += 17) for (let b = 0; b < 256; b += 17) sweep.add(`#${h2(r)}${h2(g)}${h2(b)}`.toUpperCase())
  for (const label of T.LABELS) sweep.add(T.hex(T.colorOf('--l-solid', 'light', label)))
  let seed = 20261227
  const next = () => ((seed = (Math.imul(seed, 1664525) + 1013904223) >>> 0) >>> 8) & 255
  for (let i = 0; i < 3000; i++) sweep.add(`#${h2(next())}${h2(next())}${h2(next())}`.toUpperCase())
  const said = /over (\d+) custom colours \((\d+) drawn/.exec(summary)
  if (!said || Number(said[1]) !== sweep.size) fail(`${CHECK} sweeps ${said?.[1]} custom colours, this tool's copy of its sweep ${sweep.size}: update customFixture`)

  const written = (css) => {
    const c = T.parseColor(String(css))
    if (!c) fail(`customRoles wrote a role that is not a colour: ${css}`)
    return T.hex(c)
  }
  const colours = [...sweep]
  let nudged = 0
  // How many of them each theme draws a shade off its page (rule 6).
  const held = { light: 0, dark: 0 }
  const lines = colours.map((colour) => {
    const r = custom.customRoles(colour)
    if (!r) fail(`customRoles answered nothing for ${colour}`)
    if (r.nudged) nudged++
    if (r.held.light) held.light++
    if (r.held.dark) held.dark++
    const roles = (theme) => custom.ROLE_NAMES.map((n) => written(r[theme][n])).join(',')
    return [r.hex, r.solid, r.nudged ? 1 : 0, r.onDark ? 1 : 0, roles('light'), roles('dark')].join('|')
  })
  if (nudged !== Number(said[2])) fail(`${CHECK} counts ${said[2]} nudged colours, customRoles ${nudged}`)
  // What normalizeHex and labelOf read, for LabelsTests: [input, the hex or null].
  const read = ['#C2267A', '#c2267a', ' #c2267a ', '#abc', 'C2267A', 'abc', '#C2267A80', '#12345', '#GGGGGG', '', '#', 'brick', 'Brick', 'grey', 'none', '#fff', '#000000']
  const { labelOf } = await import(pathToFileURL(join(ROOT, 'src/utils/labels.js')).href)
  const { createHash } = await import('node:crypto')
  return (
    JSON.stringify({
      generator: 'ios/Tools/export-tokens.mjs',
      source: 'src/utils/customColor.js#customRoles over the sweep of scripts/design/check-tokens.mjs; src/utils/labels.js#labelOf',
      roles: custom.ROLE_NAMES,
      tintShows: custom.TINT_SHOWS,
      solidShows: custom.SOLID_SHOWS,
      solidHue: custom.SOLID_HUE,
      heldWords: custom.HELD_WORDS,
      held: { light: held.light, dark: held.dark },
      colours,
      nudged,
      digest: createHash('sha256').update(lines.join('\n')).digest('hex'),
      sample: lines.filter((_, i) => i % 20 === 0),
      read: read.map((v) => ({ value: v, hex: custom.normalizeHex(v), isCustom: custom.isCustomColor(v), label: labelOf(v) })),
    }) + '\n'
  )
}

const neutral = neutralSwift(T, css)
const files = {
  [OUT.neutral]: neutral.text,
  [OUT.label]: labelSwift(T, css),
  [OUT.oracle]: oracleSwift(T, checks, decorative, sunken, composites, pageColors, summary),
  [OUT.custom]: await customFixture(T, summary),
}

let wrote = 0
for (const [path, text] of Object.entries(files)) {
  const abs = join(ROOT, path)
  if (existsSync(abs) && readFileSync(abs, 'utf8') === text) {
    console.log(`  unchanged  ${path}`)
    continue
  }
  mkdirSync(dirname(abs), { recursive: true })
  writeFileSync(abs, text)
  wrote++
  console.log(`  wrote      ${path} (${Buffer.byteLength(text)} bytes)`)
}
console.log(
  `export-tokens: ${neutral.tokens.length} neutral tokens and ${neutral.shadows.length} shadow colours, ` +
    `${T.LABELS.length} labels × ${T.L_ROLES.length} roles, ${checks.length} contrast checks (matching ${CHECK}), ` +
    `${Object.keys(files).length} files, ${wrote} written`,
)
