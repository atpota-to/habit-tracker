// F-design (10 §13, unit 2p): what the web's own primitives answer for the
// design system's pure half, so the Swift ports in
// Sources/TrackerKit/DesignTokens/ are checked against the JS row by row and
// not against a second reading of the spec.
//
//   js-design-metrics.json   the radii, space, sizes, layers and motion tokens of src/ui/tokens.css
//   js-design-step.json      the rounding, clamping and reading of a typed figure that
//                            Stepper.jsx, AmountInput.jsx and CountInput.jsx share
//   js-design-charts.json    what src/ui/charts/*.jsx and Progress.jsx draw and say for plain numbers
//   js-design-text.json      the words the primitives compose: initials, the clock, counts,
//                            badges, names, ordinals, the ledger's hidden words, the defaults
//
// HOW. A primitive keeps its maths and its words to itself, so they are read
// where they come out: each component is bundled with esbuild (as
// export-icons.mjs bundles icons.jsx), rendered with React's server renderer,
// and its static markup is read back: an aria-label, a hidden span, a bar's
// height, a polyline's points. What is exported is called as it is
// (initialsOf, formatElapsed, countShows, badgeText). What only runs on an
// event (`clamp`, the reading of a typed draft) is taken from the file's own
// text, and the exporter stops if that text is no longer there, or if the
// three inputs no longer agree with each other.
//
// Every case is on a list of awkward inputs or drawn from a seeded generator
// (mulberry32), so a second run writes the same bytes. Nothing reads the
// clock or Math.random.
//
// How values are spelled:
// - a double a function or a component is handed is its 64 bits as 16 hex
//   digits (exact, and it can be NaN, an infinity or -0), so no test asks a
//   JSON reader what a decimal means. That is every number of the step file,
//   and in the charts and text files a chart's values, its scale, a pending
//   amount, a baseline, a ring's value and target, a segment's value, a
//   total and a clock's seconds;
// - a whole number that counts or names something (an index, a day, a level,
//   a length) is a JSON number, and so is a token of js-design-metrics.json,
//   which is the short decimal tokens.css itself writes ("0.32", "220");
// - in js-design-charts.json a number a component drew is the text it wrote
//   into the markup ("43.75" of `height:max(8px, 43.75%)`), which is how JS
//   prints the double: the Swift side prints its own with jsNumberString and
//   compares the two strings.
// The Swift suites that read these are in Tests/TrackerKitTests/Design/ (and
// three lists are read by Util/Core's suites: `mathMaxMin` of the step file
// by JSNumberTests, `lower` and `finalSigma` of the text file by JSTextTests).

import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..')
const read = (rel) => fs.readFileSync(path.join(ROOT, rel), 'utf8')

/* ---- the generator --------------------------------------------------------- */

function mulberry32(seed) {
  let a = seed >>> 0
  return () => {
    a = (a + 0x6d2b79f5) | 0
    let t = Math.imul(a ^ (a >>> 15), 1 | a)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

function random(seed) {
  const next = mulberry32(seed)
  const int = (lo, hi) => lo + Math.floor(next() * (hi - lo + 1))
  const pick = (list) => list[int(0, list.length - 1)]
  return { next, int, pick, chance: (p) => next() < p }
}

const view = new DataView(new ArrayBuffer(8))
const bitsOf = (x) => {
  view.setFloat64(0, x)
  return view.getBigUint64(0).toString(16).padStart(16, '0')
}
// A double a component is handed, as a fixture spells it: its bits. A prop
// left out stays out, and null (no value that day) stays null.
const num = (x) => (x === undefined || x === null ? x : bitsOf(x))
const nums = (list) => list.map(num)

/* ---- the web's primitives, rendered ----------------------------------------- */

// Every primitive a fixture reads, by the name it is rendered under.
const COMPONENTS = {
  MiniBars: ['src/ui/charts/MiniBars.jsx'],
  MiniLine: ['src/ui/charts/MiniLine.jsx'],
  TrendLine: ['src/ui/charts/TrendLine.jsx'],
  Ring: ['src/ui/charts/Ring.jsx'],
  MonthGrid: ['src/ui/charts/MonthGrid.jsx'],
  HBar: ['src/ui/charts/HBar.jsx'],
  DayBoxes: ['src/ui/charts/DayBoxes.jsx'],
  Progress: ['src/ui/Progress.jsx'],
  Stepper: ['src/ui/Stepper.jsx'],
  AmountInput: ['src/ui/AmountInput.jsx'],
  CountInput: ['src/ui/CountInput.jsx'],
  ClockFace: ['src/ui/ClockFace.jsx'],
  CharCount: ['src/ui/TextArea.jsx', 'CharCount'],
  TabBar: ['src/ui/shell/TabBar.jsx'],
  Sidebar: ['src/ui/shell/Sidebar.jsx'],
  FocusBar: ['src/ui/shell/FocusBar.jsx'],
  FeedCard: ['src/ui/FeedCard.jsx'],
  FeedReplies: ['src/ui/FeedCard.jsx', 'FeedReplies'],
  Section: ['src/ui/Section.jsx'],
  LevelCard: ['src/ui/LevelCard.jsx'],
  CheckinHero: ['src/ui/CheckinHero.jsx'],
  CheckinCatchUp: ['src/ui/CheckinHero.jsx', 'CheckinCatchUp'],
  CheckinCard: ['src/ui/CheckinCard.jsx'],
  CheckinQueue: ['src/ui/CheckinQueue.jsx'],
  StepList: ['src/ui/StepList.jsx'],
  Ledger: ['src/ui/Ledger.jsx'],
  Swatches: ['src/ui/Swatches.jsx'],
  DayPicker: ['src/ui/DayPicker.jsx'],
  FieldLabel: ['src/ui/Field.jsx', 'FieldLabel'],
  SearchField: ['src/ui/SearchField.jsx'],
  Chip: ['src/ui/Chip.jsx'],
  BackLink: ['src/ui/BackLink.jsx'],
  Toast: ['src/ui/Toast.jsx'],
  ToastRegion: ['src/ui/Toast.jsx', 'ToastRegion'],
  Tile: ['src/ui/Tile.jsx'],
  Standings: ['src/ui/Standings.jsx'],
  RatingInput: ['src/ui/RatingInput.jsx'],
  RepeatForm: ['src/ui/RepeatForm.jsx'],
  YesNoInput: ['src/ui/YesNoInput.jsx'],
  NoteInput: ['src/ui/NoteInput.jsx'],
  UndoStrip: ['src/ui/UndoStrip.jsx'],
  Inspector: ['src/ui/Inspector.jsx'],
}

// The pure functions the primitives export.
const FUNCTIONS = {
  initialsOf: 'src/ui/Avatar.jsx',
  formatElapsed: 'src/ui/ClockFace.jsx',
  countShows: 'src/ui/TextArea.jsx',
  badgeText: 'src/ui/shell/navIcons.jsx',
  badgeWords: 'src/ui/shell/navIcons.jsx',
  DESTINATIONS: 'src/ui/shell/navIcons.jsx',
}

let bundled = null

// src/ui with React and its server renderer, bundled and imported: JSX and
// CSS modules do not run under plain Node. server.browser is the build with
// no Node built-ins, so the bundle imports nothing and loads from a data: URL.
function ui(fail) {
  bundled ??= (async () => {
    let esbuild
    try {
      esbuild = await import('esbuild')
    } catch {
      fail('esbuild is not installed. Run npm install in the repo root (Vite brings it).')
    }
    const lines = [
      `import { createElement } from 'react'`,
      `import { renderToStaticMarkup } from 'react-dom/server.browser'`,
    ]
    const names = []
    for (const [name, [file, named]] of Object.entries(COMPONENTS)) {
      lines.push(named ? `import { ${named} as C_${name} } from './${file}'` : `import C_${name} from './${file}'`)
      names.push(`${name}: C_${name}`)
    }
    for (const [name, file] of Object.entries(FUNCTIONS)) lines.push(`export { ${name} } from './${file}'`)
    lines.push(`const C = { ${names.join(', ')} }`)
    lines.push(`export const render = (name, props, ...children) => renderToStaticMarkup(createElement(C[name], props, ...children))`)
    let out
    try {
      out = await esbuild.build({
        stdin: { contents: lines.join('\n'), resolveDir: ROOT, loader: 'js' },
        bundle: true,
        write: false,
        outdir: path.join(ROOT, 'out'), // never written: names the css beside the js
        format: 'esm',
        platform: 'node',
        jsx: 'automatic',
        logLevel: 'silent',
        define: { 'process.env.NODE_ENV': '"production"' },
      })
    } catch (err) {
      fail(`src/ui did not bundle:\n${err.message}`)
    }
    const js = out.outputFiles.find((f) => f.path.endsWith('.js'))
    const m = await import(`data:text/javascript;base64,${Buffer.from(js.text).toString('base64')}`)
    return { ...m, dom: (name, props, ...children) => parseMarkup(m.render(name, props, ...children), name, fail) }
  })()
  return bundled
}

/* ---- markup to a tree ------------------------------------------------------- */

const ENTITIES = { '&quot;': '"', '&amp;': '&', '&#x27;': "'", '&lt;': '<', '&gt;': '>' }
const VOID = new Set(['input', 'img', 'br', 'hr', 'col', 'meta', 'link'])

// React's static markup as a tree of { name, attrs, children }, a text node
// being a string. Anything it cannot read stops the output.
function parseMarkup(markup, where, fail) {
  const unescape = (s) => s.replace(/&[^;&\s]*;?/g, (e) => ENTITIES[e] ?? fail(`${where}: the markup has ${e}, which design-pure.mjs does not read`))
  const token = /<!--[\s\S]*?-->|<(\/?)([A-Za-z][A-Za-z0-9]*)((?:\s+[A-Za-z_:][-A-Za-z0-9_:.]*(?:="[^"]*")?)*)\s*(\/?)>|([^<]+)/y
  const attr = /([A-Za-z_:][-A-Za-z0-9_:.]*)(?:="([^"]*)")?/g
  const root = { name: '#root', attrs: {}, children: [] }
  const stack = [root]
  let at = 0
  while (at < markup.length) {
    token.lastIndex = at
    const m = token.exec(markup)
    if (!m) fail(`${where}: cannot read the markup at "${markup.slice(at, at + 40)}"`)
    at = token.lastIndex
    const [whole, closing, name, attrText, selfClosing, text] = m
    if (text !== undefined) {
      stack.at(-1).children.push(unescape(text))
      continue
    }
    if (whole.startsWith('<!--')) continue
    if (closing) {
      const open = stack.pop()
      if (!open || open.name !== name) fail(`${where}: </${name}> closes nothing`)
      continue
    }
    const node = { name, attrs: {}, children: [] }
    for (const a of attrText.matchAll(attr)) node.attrs[a[1]] = unescape(a[2] ?? '')
    stack.at(-1).children.push(node)
    if (!selfClosing && !VOID.has(name)) stack.push(node)
  }
  if (stack.length !== 1) fail(`${where}: <${stack.at(-1).name}> is never closed`)
  return root
}

const isNode = (n) => typeof n === 'object'
const all = (node, test, out = []) => {
  for (const c of node.children) {
    if (!isNode(c)) continue
    if (test(c)) out.push(c)
    all(c, test, out)
  }
  return out
}
const first = (node, test) => all(node, test)[0] ?? null
// The node a row is read from: a primitive that no longer renders it stops the output.
const need = (node, test, what) => {
  const found = first(node, test)
  if (!found) throw new Error(`design-pure.mjs: ${what} is no longer in the rendered markup; read the component and follow it here.`)
  return found
}
const hasClass = (name) => (n) => (n.attrs.class ?? '').split(' ').includes(name)
const byAttr = (key, value) => (n) => (value === undefined ? key in n.attrs : n.attrs[key] === value)
// Every word in the node, drawn or not.
const textOf = (node) => node.children.map((c) => (isNode(c) ? textOf(c) : c)).join('')
// The words a reader hears: an aria-label where there is one, else the text
// that is not aria-hidden.
const spokenOf = (node) =>
  node.children.map((c) => (!isNode(c) ? c : c.attrs['aria-hidden'] === 'true' ? '' : (c.attrs['aria-label'] ?? spokenOf(c)))).join('')
const nameOf = (node) => node.attrs['aria-label'] ?? spokenOf(node)
// A style attribute as { property: value }.
const styleOf = (node) => Object.fromEntries((node.attrs.style ?? '').split(';').filter(Boolean).map((d) => [d.slice(0, d.indexOf(':')), d.slice(d.indexOf(':') + 1)]))

/* ---- tokens.css: the metrics ------------------------------------------------- */

// One declaration's value, as the kind of thing it is.
function metricValue(token, raw, fail) {
  const value = raw.trim()
  const num = '(-?(?:\\d+\\.?\\d*|\\.\\d+))'
  let m
  if ((m = new RegExp(`^${num}px$`).exec(value))) return { token, px: Number(m[1]) }
  if ((m = new RegExp(`^${num}ms$`).exec(value))) return { token, ms: Number(m[1]) }
  if ((m = new RegExp(`^${num}$`).exec(value))) return { token, number: Number(m[1]) }
  if ((m = new RegExp(`^cubic-bezier\\(${num},\\s*${num},\\s*${num},\\s*${num}\\)$`).exec(value))) return { token, bezier: m.slice(1, 5).map(Number) }
  if ((m = new RegExp(`^clamp\\(${num}px,\\s*${num}vw,\\s*${num}px\\)$`).exec(value))) return { token, clamp: m.slice(1, 4).map(Number) }
  if ((m = /^env\(([a-z-]+), 0px\)$/.exec(value))) return { token, env: m[1] }
  if ((m = /^var\((--[a-z0-9-]+)\)$/.exec(value))) return { token, var: m[1] }
  return fail(`src/ui/tokens.css: ${token}: ${value} is written a way design-pure.mjs does not read`)
}

const declarations = (css) => [...css.replace(/\/\*[\s\S]*?\*\//g, '').matchAll(/(--[a-z0-9-]+)\s*:\s*([^;]+);/g)].map((m) => [m[1], m[2]])

function metricsFixture(fail) {
  const css = read('src/ui/tokens.css')
  // The first :root block, cut at each `/* @group Name */` comment.
  const start = css.indexOf(':root {')
  const end = css.indexOf('\n}', start)
  if (start < 0 || end < 0) fail('src/ui/tokens.css has no :root block')
  const rootBlock = css.slice(start, end)
  const group = (name) => {
    const marker = `/* @group ${name} */`
    const from = rootBlock.indexOf(marker)
    if (from < 0) fail(`src/ui/tokens.css has no "${marker}" in :root`)
    const next = rootBlock.indexOf('/* @group ', from + marker.length)
    const list = declarations(rootBlock.slice(from + marker.length, next < 0 ? undefined : next)).map(([token, raw]) => metricValue(token, raw, fail))
    if (!list.length) fail(`src/ui/tokens.css: the ${name} group is empty`)
    return list
  }
  const reduced = /@media \(prefers-reduced-motion: reduce\) \{\s*:root \{([\s\S]*?)\}/.exec(css)
  if (!reduced) fail('src/ui/tokens.css has no prefers-reduced-motion block on :root')
  return {
    about:
      'src/ui/tokens.css, the five groups of :root that are not colour or type, each declaration in its order: px is a length, ms a duration, number a plain number, bezier the four numbers of cubic-bezier(), clamp the three of clamp(px, vw, px), env the inset an env() reads. reducedMotion: what the prefers-reduced-motion block sets on :root (var names another token).',
    source: 'src/ui/tokens.css',
    radius: group('Radius'),
    space: group('Space'),
    sizes: group('Sizes'),
    layers: group('Layers'),
    motion: group('Motion'),
    reducedMotion: declarations(reduced[1]).map(([token, raw]) => metricValue(token, raw, fail)),
  }
}

/* ---- the three number inputs ------------------------------------------------- */

const INPUTS = ['src/ui/Stepper.jsx', 'src/ui/AmountInput.jsx', 'src/ui/CountInput.jsx']

// `decimalsOf`, `clamp`, the reading of a typed draft and the filter on each
// keystroke are private to the three inputs. This takes them out of the
// files' own text, so the rows are still the web's answers.
function inputSources(fail) {
  const stripComments = (s) => s.split('\n').filter((l) => !/^\s*\/\//.test(l)).join('\n')
  const dedent = (s) => s.split('\n').map((l) => l.trim()).join('\n')
  const take = (file, source, re, what) => re.exec(source) ?? fail(`${file} no longer holds ${what} the way design-pure.mjs reads it.`)
  const per = INPUTS.map((file) => {
    const source = read(file)
    const decimalsOf = take(file, source, /^const decimalsOf = \(step\) => \{\n[\s\S]*?\n\}$/m, 'decimalsOf')[0]
    const clamp = dedent(stripComments(take(file, source, /^ {2}const clamp = \(v\) => \{\n[\s\S]*?\n {2}\}$/m, 'clamp')[0]))
    const commit = take(file, source, /const n = Number\((.+)\)\n\s*if \((.+)\) set\(n\)/, 'the reading of a typed draft')
    const filter = /e\.target\.value\.replace\((decimals \? .+ : .+), ''\)/.exec(source)
    return { file, decimalsOf, clamp, parse: { expr: commit[1], test: commit[2] }, filter: filter?.[1] ?? null }
  })
  const [stepper, amount, count] = per
  for (const other of [amount, count]) {
    if (other.decimalsOf !== stepper.decimalsOf) fail(`${other.file} and ${stepper.file} no longer share one decimalsOf: StepValue.decimals(ofStep:) follows one.`)
    if (other.clamp !== stepper.clamp) fail(`${other.file} and ${stepper.file} no longer share one clamp: StepValue.round follows one.`)
  }
  if (count.parse.expr !== stepper.parse.expr || count.parse.test !== stepper.parse.test) {
    fail(`${count.file} and ${stepper.file} no longer read a typed draft the same way: StepValue.parseDecimal follows one.`)
  }
  if (!stepper.filter || stepper.filter !== count.filter) fail(`${count.file} and ${stepper.file} no longer filter a keystroke the same way: StepValue.filterTyped follows one.`)
  if (amount.filter) fail(`${amount.file} filters what is typed now: StepValue.parseAmountDraft assumes it does not.`)

  const stepped = new Function('step', 'min', 'max', `${stepper.decimalsOf}\nconst decimals = decimalsOf(step)\n${stepper.clamp}\nreturn { decimals, clamp }`)
  const reading = (p) => new Function('draft', `const n = Number(${p.expr})\nreturn (${p.test}) ? n : null`)
  return {
    decimalsOf: (step) => stepped(step, 0, undefined).decimals,
    clamp: (v, step, min, max) => stepped(step, min, max).clamp(v),
    parse: reading(stepper.parse),
    parseAmount: reading(amount.parse),
    filter: new Function('value', 'decimals', `return value.replace(${stepper.filter}, '')`),
  }
}

async function stepFixture(fail) {
  const web = inputSources(fail)
  const { dom } = await ui(fail)
  const r = random(41)

  const STEPS = [1, 0.5, 0.25, 0.1, 0.01, 0.001, 0.2, 0.05, 2.5, 5, 10, 3, 0.125, 1e-7, 1.5e-7, 2e-6, 1e-21, 100, 1e21, 1.5e25, 0.30000000000000004, -0.5, -1, 0, -0, NaN, Infinity, -Infinity, 123456789, 1 / 3]
  const decimals = STEPS.map((step) => ({ x: bitsOf(step), d: web.decimalsOf(step) }))

  // The spec's vectors first (10 §13), then both sides of every tie the two
  // toFixed calls are there for, then draws.
  const rounds = []
  const round = (v, step, min = 0, max = null) => rounds.push({ v: bitsOf(v), step: bitsOf(step), min: min === null ? null : bitsOf(min), max: max === null ? null : bitsOf(max), r: bitsOf(web.clamp(v, step, min ?? undefined, max ?? undefined)) })
  for (const [v, step] of [[7.35, 0.1], [7.349999, 0.1], [0.30000000000000004, 0.1], [5.25, 0.5], [2.5, 1], [3.5, 1], [-2, 1], [1e-7, 1e-7]]) round(v, step)
  for (const step of [1, 0.5, 0.25, 0.1, 0.01, 0.2, 2.5, 1e-7]) {
    for (const k of [0, 1, 3, 12, 73, 1234]) {
      const base = k * step
      for (const v of [base, base + step / 2, base - step / 2, base + step / 2 - step * 1e-7, base + step * 0.49999949, base + step * 0.4999995, base + step * 0.5000005, -base - step / 2]) {
        round(v, step, null)
      }
    }
  }
  for (let i = 0; i < 160; i++) {
    const step = r.pick([1, 0.5, 0.25, 0.1, 0.01, 0.2, 0.05, 2.5, 5, 10])
    const v = (r.int(-40, 4000) + r.pick([0, 0.5, 0.25, 0.1, 0.35, 0.349999, 0.05, 0.005, r.next()])) * r.pick([1, step, 0.1])
    const min = r.pick([0, 0, 0, null, 1, step, -10, 0.5])
    const max = r.pick([null, null, 10, 100, 99.5, 1000])
    round(v, step, min, max)
  }
  // Bounds, zeros and what is not a number.
  for (const [v, step, min, max] of [
    [5, 1, 0, 3], [5, 1, 6, 3], [-0, 1, null, null], [-0.2, 1, null, null], [-0.5, 1, null, null], [-1.5, 1, null, null], [-2.5, 1, null, null],
    [0.4, 1, -0, null], [-0.4, 1, 0, null], [-0.4, 1, -0, null], [3, 1, null, -0], [NaN, 1, 0, 10], [Infinity, 1, 0, 10], [-Infinity, 1, 0, 10], [Infinity, 1, 0, null],
    [5, 0, 0, null], [5, NaN, 0, null], [5, Infinity, 0, null], [5, -1, 0, null], [5, -0.5, null, null], [7.35, -0.1, null, null], [1e21, 1, 0, null], [1e22, 0.1, 0, null],
    [123456789.123, 0.001, 0, null], [0.1 + 0.2, 0.1, 0, null], [0.7 + 0.1, 0.1, 0, null], [1.005, 0.01, 0, null], [8.345, 0.01, 0, null], [1.45, 0.1, 0, null], [2.675, 0.01, 0, null],
    [3, 1, NaN, null], [3, 1, 0, NaN], [5e-7, 1e-7, 0, null], [5.5e-7, 1e-7, 0, null], [4.49999995e-7, 1e-7, 0, null], [1e-22, 1e-21, 0, null], [3e-21, 1e-21, 0, null],
  ]) round(v, step, min, max)

  const DRAFTS = [
    '5', '5.', '.5', '1,5', '1,5,3', '1.5,3', '1,5.3', ',5', '5,', ',', '.', '', ' ', '   ', '\t', ' 12 ', '\n7\n', ' 3 ', '﻿4', '​4', '1 5', '-5', '+5', '--5', '1e3', '1E3', '1e', 'e3',
    '1e-2', '0x10', '0X1f', '0b11', '0o17', '010', '08', 'Infinity', '-Infinity', '+Infinity', 'infinity', 'NaN', 'nan', 'inf', '12px', '1_000', '1,000', '1.000,5', '٣', '５', '1٫5', '0', '-0', '0,0', '00', '007',
    '1e400', '-1e400', '1e-400', '9007199254740993', '0.1', '0,1', '7.35', '7,35', '5..', '..5', '5.5.5', '0x', '0x1p3', '1e+3', '1.e3', '.e3', '5 ,5', '5, 5', ' , ', '　 8',
  ]
  const parse = DRAFTS.map((s) => {
    const n = web.parse(s)
    const amount = web.parseAmount(s)
    return { s, n: n === null ? null : bitsOf(n), amount: amount === null ? null : bitsOf(amount) }
  })

  const TYPED = ['12', '1.5', '1,5', '-7', '1e3', ' 4 2 ', 'abc', '12px', '٣4', '1.2.3,4', '', '+5', '0x1F', '５', '9٫5', '1 000', '🙂7']
  const filter = TYPED.map((s) => ({ s, whole: web.filter(s, 0), decimal: web.filter(s, 2) }))

  // The inputs as they print: each rendered with a value, a step and a unit.
  const input = (name, props) => first(dom(name, props), byAttr('role', name === 'AmountInput' ? 'slider' : 'spinbutton'))
  const nudges = (name, props) => all(dom(name, props), (n) => n.name === 'button' && 'aria-label' in n.attrs && n.attrs.type === 'button').map((n) => n.attrs['aria-label'])
  const prints = []
  const printed = (v, step, unit = null, target = null) => {
    const props = { value: v, step, unit: unit ?? undefined, label: 'L' }
    const stepper = input('Stepper', props)
    const amountRoot = dom('AmountInput', { ...props, onLog: () => {} })
    const amount = first(amountRoot, byAttr('role', 'slider'))
    const countRoot = dom('CountInput', { ...props, target: target ?? undefined, onLog: () => {} })
    const count = first(countRoot, byAttr('role', 'spinbutton'))
    const unitLine = first(countRoot, (n) => n.name === 'span' && n.attrs['aria-hidden'] === 'true' && n.children.every((c) => !isNode(c)))
    const logOf = (root) => textOf(all(root, (n) => n.name === 'button' && !('aria-label' in n.attrs)).at(-1))
    const [less, more] = nudges('Stepper', props)
    const [aLess, aMore] = nudges('AmountInput', props)
    const [cLess, cMore] = nudges('CountInput', props)
    if (aLess !== less || aMore !== more) fail(`AmountInput and Stepper name a nudge differently for step ${step}: "${aLess}" and "${less}"`)
    if (amount.attrs['aria-valuetext'] !== stepper.attrs['aria-valuetext'] || textOf(amount) !== stepper.attrs.value) fail(`AmountInput and Stepper print ${v} at step ${step} differently`)
    prints.push({
      v: bitsOf(v), step: bitsOf(step), unit, target,
      fixed: stepper.attrs.value, valueText: stepper.attrs['aria-valuetext'], less, more, log: logOf(amountRoot),
      count: count.attrs.value, countValueText: count.attrs['aria-valuetext'] ?? null, countLess: cLess, countMore: cMore, countLog: logOf(countRoot), unitLine: unitLine ? textOf(unitLine) : null,
    })
  }
  for (const [v, step, unit, target] of [
    [5.9, 0.1, 'km'], [5, 0.1, 'km'], [5, 1, 'km'], [20, 1, 'km'], [5.5, 0.5, 'km'], [6, 1, 'glasses', 'of 8'], [6, 1, null, 'of 8'], [6, 1, 'glasses'], [6, 1], [6.5, 1], [0, 1], [7.35, 0.01, 'kg'],
    [1.005, 0.01], [2.5, 0.5, ''], [0.000001, 1e-7], [1e-7, 1e-7, 'g'], [1234.5, 0.25, 'ml'], [3, 2.5], [-1.5, 0.5], [1e21, 1], [0.1 + 0.2, 0.1], [8, 5, 'min', 'of 30'],
  ]) printed(v, step, unit ?? null, target ?? null)
  for (let i = 0; i < 60; i++) {
    const step = r.pick([1, 0.5, 0.25, 0.1, 0.01, 0.001, 5, 10, 2.5])
    printed((r.int(0, 5000) + r.pick([0, 0.5, 0.05, 0.005, 0.25, r.next()])) * r.pick([1, 0.1, step]), step, r.pick([null, 'km', 'kg', 'glasses', 'min']), r.pick([null, null, 'of 8']))
  }

  // clamp holds a value with Math.max and Math.min, which are not Swift's
  // max and min for a NaN or a zero: the engine's own answers for every pair.
  const EDGES = [0, -0, 1, -1, 2, 0.5, -0.5, 5e-324, -5e-324, Number.MAX_VALUE, Infinity, -Infinity, NaN]
  const mathMaxMin = EDGES.flatMap((a) => EDGES.map((b) => ({ a: bitsOf(a), b: bitsOf(b), max: bitsOf(Math.max(a, b)), min: bitsOf(Math.min(a, b)) })))

  return {
    about:
      'Stepper.jsx, AmountInput.jsx and CountInput.jsx; a double is the 16 hex digits of its bits. decimals: decimalsOf(x). round: clamp(v) with the given step, min and max (null is no bound). parse: the number a typed draft s commits in Stepper and CountInput (n) and in AmountInput (amount), null where the field goes back. filter: what Stepper and CountInput keep of a keystroke for a whole step and for a decimal one. prints: the three rendered with value v, a step, a unit and (CountInput) a target: the figure, the value text, the nudge names and the Log label of Stepper and AmountInput (fixed, valueText, less, more, log) and of CountInput (count, countValueText, countLess, countMore, countLog, unitLine). mathMaxMin: Math.max(a, b) and Math.min(a, b), which clamp holds a value with.',
    decimals,
    round: rounds,
    parse,
    filter,
    prints,
    mathMaxMin,
  }
}

/* ---- charts ------------------------------------------------------------------ */

const DAYS = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday']
const LETTERS = ['M', 'T', 'W', 'T', 'F', 'S', 'S']
const percentOf = (css, fail) => /^(-?[\d.e+-]+|NaN)%$/.exec(css)?.[1] ?? fail(`"${css}" is not a percentage`)

async function chartsFixture(fail) {
  const { dom } = await ui(fail)
  const r = random(43)
  const without = (o) => Object.fromEntries(Object.entries(o).filter(([, v]) => v !== undefined))

  /* MiniBars */
  const barsOf = (props) => {
    const root = dom('MiniBars', props)
    const cols = need(root, hasClass('MiniBars_bars'), "MiniBars' columns").children.map((c) => {
      if (hasClass('MiniBars_empty')(c)) return { k: 'stub' }
      const height = styleOf(c).height
      if (hasClass('MiniBars_pending')(c)) return { k: 'pending', pct: height === '50%' ? null : percentOf(/^max\(10px, (.+)\)$/.exec(height)?.[1] ?? fail(`MiniBars: pending height "${height}"`), fail) }
      if (hasClass('MiniBars_bar')(c)) return { k: 'bar', pct: percentOf(/^max\(8px, (.+)\)$/.exec(height)?.[1] ?? fail(`MiniBars: bar height "${height}"`), fail) }
      return fail('MiniBars drew a column that is no bar, stub or pending outline')
    })
    if (cols.length !== props.values.length) fail('MiniBars did not draw one column per value')
    const letters = first(root, hasClass('MiniBars_labels'))
    const today = letters ? letters.children.findIndex((c) => c.attrs['data-today'] === 'true') : null
    return { alt: root.children[0].attrs['aria-label'], cols, today }
  }
  const bars = []
  const addBars = (p) => bars.push({ ...without({ ...p, values: nums(p.values), pending: p.pending === true ? true : num(p.pending), max: num(p.max) }), ...barsOf(p) })
  addBars({ values: [8, null, 0, 3.5, 2], labels: LETTERS.slice(0, 5) })
  addBars({ values: [6.2, 0, 3.1, 0, 4.8, 0, null], labels: LETTERS, longLabels: DAYS, pending: 5.9, max: 20 })
  addBars({ values: [6.2, 0, 3.1, 0, 4.8, 0, null], labels: LETTERS, longLabels: DAYS, pending: true })
  addBars({ values: [8, 7, 8, 6, 8, 8, 5], longLabels: DAYS })
  addBars({ values: [1, 2, 3], labels: ['a'], longLabels: ['Alpha', 'Beta'] })
  addBars({ values: [] })
  addBars({ values: [], pending: true })
  addBars({ values: [null, null, null], pending: true })
  addBars({ values: [null, null, null], pending: 4 })
  addBars({ values: [null, null, null], pending: 4, todayIndex: 0 })
  addBars({ values: [3, null, 2], pending: 4, todayIndex: 1, max: 2 })
  addBars({ values: [3, null, 2], pending: 40, todayIndex: 7 })
  addBars({ values: [3, null, 2], pending: true, todayIndex: -1 })
  addBars({ values: [3, 1, 2], pending: 9 })
  addBars({ values: [3, 1, 0], pending: 0 })
  addBars({ values: [3, 1, 0], pending: -2 })
  addBars({ values: [-3, -1, 0.0001], labels: ['x', 'y', 'z'] })
  addBars({ values: [0.1, 0.2, 0.30000000000000004], max: 0.3 })
  addBars({ values: [1e-12, 0, 5e-10] })
  addBars({ values: [5], max: 0 })
  addBars({ values: [5], max: -3 })
  // What is no finite number, and -0: a chart is never handed one, and draws something all the same.
  addBars({ values: [3, NaN, 2] })
  addBars({ values: [NaN, NaN], pending: true })
  addBars({ values: [3, Infinity, 2] })
  addBars({ values: [3, -Infinity, -0, 0] })
  addBars({ values: [3, 1], max: NaN })
  addBars({ values: [3, 1], max: Infinity })
  addBars({ values: [3, null], pending: NaN })
  addBars({ values: [3, null], pending: Infinity })
  addBars({ values: [-0, null], pending: -0 })
  for (let i = 0; i < 90; i++) {
    const n = r.pick([1, 2, 3, 5, 7, 7, 7, 14])
    const values = Array.from({ length: n }, () => (r.chance(0.25) ? null : r.chance(0.12) ? 0 : r.pick([r.int(1, 12), r.int(1, 400) / 10, r.int(1, 9999) / 100, r.next() * 30])))
    addBars({
      values,
      labels: r.chance(0.5) ? LETTERS.slice(0, Math.min(7, n)) : undefined,
      longLabels: r.chance(0.3) ? DAYS.slice(0, r.int(0, Math.min(7, n))) : undefined,
      todayIndex: r.chance(0.25) ? r.int(0, n) : undefined,
      pending: r.pick([undefined, undefined, true, r.int(1, 200) / 10, r.int(1, 30)]),
      max: r.chance(0.3) ? r.pick([8, 20, 2.5, 100]) : undefined,
    })
  }

  /* MiniLine */
  const lineOf = (props) => {
    const root = dom('MiniLine', props)
    const plot = need(root, hasClass('MiniLine_plot'), "MiniLine's plot")
    const svg = need(plot, (n) => n.name === 'svg', "MiniLine's svg")
    const baseline = first(svg, (n) => n.name === 'line')
    if (baseline && baseline.attrs.y1 !== baseline.attrs.y2) fail('MiniLine: the baseline is not level')
    const dots = all(plot, hasClass('MiniLine_dot')).map((d) => ({ x: percentOf(styleOf(d).left, fail), y: percentOf(styleOf(d).top, fail), last: d.attrs['data-last'] === 'true' }))
    const pending = first(plot, hasClass('MiniLine_pending'))
    return {
      alt: root.children[0].attrs['aria-label'],
      dots,
      lines: all(svg, (n) => n.name === 'polyline').map((p) => p.attrs.points),
      pendingAt: pending ? { x: percentOf(styleOf(pending).left, fail), y: percentOf(styleOf(pending).top, fail) } : null,
      baselineY: baseline ? baseline.attrs.y1 : null,
    }
  }
  const lines = []
  const addLine = (p) => lines.push({ ...without({ ...p, values: nums(p.values), min: num(p.min), max: num(p.max), baseline: num(p.baseline) }), ...lineOf(p) })
  addLine({ values: [3, null, 4, 5, null], pending: true, baseline: 3.3 })
  addLine({ values: [3, 4, 3, 4, 2, 4, null], labels: LETTERS, longLabels: DAYS, pending: true, baseline: 3.3 })
  addLine({ values: [3, 4, 3, 4, 2, 4, 4], longLabels: DAYS, pending: true })
  addLine({ values: [0, 1, 0], min: 0, max: 1 })
  addLine({ values: [null, null, null], pending: true })
  addLine({ values: [null, null, null] })
  addLine({ values: [2], pending: true, todayIndex: 3 })
  addLine({ values: [2, null], pending: true, todayIndex: -1 })
  addLine({ values: [2, 9, -4, 3], min: 1, max: 5 })
  addLine({ values: [2, 3], min: 4, max: 4, baseline: 4 })
  addLine({ values: [2, 3], min: 5, max: 1 })
  addLine({ values: [1, null, null, 5, 2, null, 3], baseline: 0 })
  addLine({ values: [1, 2, 3, 4, 5, 4, 3, 2, 1, 2, 3, 4, 5, null], pending: true })
  addLine({ values: [] })
  addLine({ values: [3, NaN, 4] })
  addLine({ values: [3, Infinity, -Infinity, 4] })
  addLine({ values: [3, 4], min: NaN })
  addLine({ values: [3, 4], max: Infinity })
  addLine({ values: [3, null], pending: true, baseline: NaN })
  addLine({ values: [-0, 3], min: -0, max: 5 })
  for (let i = 0; i < 90; i++) {
    const n = r.pick([1, 2, 3, 5, 7, 7, 7, 14, 30])
    const [min, max] = r.pick([[1, 5], [1, 5], [1, 5], [0, 10], [0, 100], [-5, 5], [1, 3], [0, 1]])
    const values = Array.from({ length: n }, () => (r.chance(0.3) ? null : r.pick([r.int(min, max), min + r.int(0, (max - min) * 10) / 10, min + r.next() * (max - min), r.int(min - 2, max + 2)])))
    addLine({
      values,
      min: min === 1 && max === 5 && r.chance(0.5) ? undefined : min,
      max: min === 1 && max === 5 && r.chance(0.5) ? undefined : max,
      labels: r.chance(0.4) ? LETTERS.slice(0, Math.min(7, n)) : undefined,
      longLabels: r.chance(0.3) ? DAYS.slice(0, Math.min(7, n)) : undefined,
      todayIndex: r.chance(0.25) ? r.int(0, n) : undefined,
      pending: r.chance(0.5) ? true : undefined,
      baseline: r.chance(0.4) ? min + r.int(0, (max - min) * 10) / 10 : undefined,
    })
  }

  /* TrendLine */
  const trendOf = (props) => {
    const root = dom('TrendLine', props)
    const line = first(root, (n) => n.name === 'polyline')
    return { alt: root.children[0].attrs['aria-label'], points: line ? line.attrs.points : null }
  }
  const trends = []
  const addTrend = (p) => trends.push({ ...without({ ...p, values: nums(p.values), min: num(p.min), max: num(p.max) }), ...trendOf(p) })
  addTrend({ values: [72, 71.8, null, 71.6, 71.4] })
  addTrend({ values: [null, null, 72, 71.8, null] })
  addTrend({ values: [70, 70, 70] })
  addTrend({ values: [70] })
  addTrend({ values: [] })
  addTrend({ values: [null, null] })
  addTrend({ values: [1, 5], min: 0, max: 10 })
  addTrend({ values: [1, 5, 12, -3], min: 0, max: 10 })
  addTrend({ values: [1, 5], min: 5 })
  addTrend({ values: [1, 5], max: 1 })
  addTrend({ values: [3, 3], min: 3, max: 3 })
  addTrend({ values: [0.1, 0.2, 0.30000000000000004] })
  addTrend({ values: [1, NaN, 3] })
  addTrend({ values: [1, Infinity, 3] })
  addTrend({ values: [1, 3], min: NaN })
  addTrend({ values: [1, 2], max: Infinity })
  addTrend({ values: [-0, 0, -0] })
  for (let i = 0; i < 60; i++) {
    const n = r.pick([2, 3, 7, 14, 30, 31])
    const base = r.pick([70, 0, 1000, 8.5])
    addTrend({
      values: Array.from({ length: n }, () => (r.chance(0.3) ? null : base + r.int(-50, 50) / 10)),
      min: r.chance(0.2) ? base - 3 : undefined,
      max: r.chance(0.2) ? base + 3 : undefined,
    })
  }

  /* Ring */
  const ringOf = (props) => {
    const root = dom('Ring', props)
    const arc = first(root, hasClass('Ring_arc'))
    return {
      alt: root.children[0].attrs['aria-label'],
      arc: !arc ? 'none' : (arc.attrs['stroke-dasharray'] ?? 'full'),
      centre: textOf(need(root, hasClass('Ring_centre'), "Ring's centre")),
    }
  }
  const rings = []
  const addRing = (p) => rings.push({ ...without({ ...p, value: num(p.value), max: num(p.max) }), ...ringOf(p) })
  for (const p of [
    { value: 5, max: 8 }, { value: 5, max: 8, unit: 'glasses' }, { value: 0, max: 8 }, { value: 8, max: 8 }, { value: 11, max: 8 }, { value: -2, max: 8 }, { value: 2.5, max: 4 },
    { value: 5, max: 0 }, { value: 5, max: -1 }, { value: 0, max: 0 }, { value: 1, max: 3 }, { value: 0.1, max: 0.3 }, { value: 1e-9, max: 1 }, { value: 7.999999, max: 8, unit: '' }, {},
    { value: NaN, max: 8 }, { value: 5, max: NaN }, { value: Infinity, max: 8 }, { value: 5, max: Infinity }, { value: Infinity, max: Infinity }, { value: -0, max: 8 },
  ]) addRing(p)
  for (let i = 0; i < 50; i++) addRing({ value: r.pick([r.int(0, 12), r.int(0, 120) / 10]), max: r.pick([8, 10, 3, 2.5, 100, r.int(1, 20)]), unit: r.pick([undefined, undefined, 'glasses', 'km']) })

  /* MonthGrid */
  const monthOf = (props) => {
    const root = dom('MonthGrid', props)
    const grid = root.children[0]
    const cells = grid.children.filter((c) => !hasClass('MonthGrid_weekday')(c))
    const days = cells.filter(hasClass('MonthGrid_day'))
    return { alt: grid.attrs['aria-label'], lead: cells.length - days.length, states: days.map((d) => d.attrs['data-state']) }
  }
  const months = []
  const addMonth = (p) => months.push({ ...without(p), ...monthOf(p) })
  for (const p of [
    { monthName: 'October', days: 31, startWeekday: 3, done: [7, 2, 4], today: 18 },
    { days: 30, done: [], today: 0 },
    { monthName: 'October', days: 31, done: [], today: null },
    { monthName: 'September', days: 30, startWeekday: 1, done: [1, 2, 3, 11, 12, 13, 21, 22, 23, 30], today: null },
    { monthName: 'November', days: 30, startWeekday: 6, done: [18, 18, 5], today: 18 },
    { days: 28, startWeekday: 7, done: [28], today: 28 },
    { days: 31, startWeekday: -1, done: [1], today: 1 },
    { days: 31, startWeekday: -8, done: [40, 0, -3], today: 40 },
    { days: 31, startWeekday: 15, done: [3], today: -1 },
    { days: 0, done: [1], today: 1 },
    { monthName: '', days: 3, done: [2], today: 2 },
    {},
  ]) addMonth(p)
  for (let i = 0; i < 50; i++) {
    const days = r.pick([28, 29, 30, 31])
    addMonth({
      monthName: r.pick([undefined, 'October', 'February']),
      days,
      startWeekday: r.int(0, 6),
      done: Array.from({ length: r.int(0, 12) }, () => r.int(1, days)),
      today: r.pick([null, 0, r.int(1, days), r.int(1, days)]),
    })
  }

  /* HBar */
  const hbarOf = (props) => {
    const stacked = dom('HBar', props).children[0]
    const rows = dom('HBar', { ...props, layout: 'rows' }).children[0]
    return {
      alt: stacked.attrs['aria-label'],
      grow: stacked.children.map((c) => styleOf(c)['flex-grow']),
      widths: all(rows, hasClass('HBar_fill')).map((f) => {
        const width = styleOf(f).width
        return width === '0' ? null : percentOf(/^max\(4px, (.+)\)$/.exec(width)?.[1] ?? fail(`HBar: row width "${width}"`), fail)
      }),
    }
  }
  const hbars = []
  const addHBar = (p) => hbars.push({ ...without({ ...p, segments: p.segments.map((x) => ({ ...x, value: num(x.value) })), total: num(p.total) }), ...hbarOf(p) })
  const seg = (...values) => values.map((value, i) => ({ label: ['Fiction', 'Non-fiction', 'Articles', 'Poetry', 'Comics'][i], value }))
  for (const p of [
    { segments: seg(58, 30, 12) }, { segments: seg(145, 75, 30) }, { segments: seg(1, 1, 1) }, { segments: seg(1, 2) }, { segments: seg(0, 0) }, { segments: seg(5, 0, -2) },
    { segments: seg(5) }, { segments: [] }, { segments: seg(1, 2, 3), total: 12 }, { segments: seg(1, 2, 3), total: 0 }, { segments: seg(1, 2, 3), total: -6 }, { segments: seg(0.5, 0.125, 1e-9) },
    { segments: seg(1, 1, 1, 1, 1) }, { segments: seg(2.5, 1.5), total: 8 }, { segments: seg(1, 199) }, { segments: seg(1, 200) }, { segments: seg(3, 5) },
    { segments: seg(NaN, 5) }, { segments: seg(Infinity, 5) }, { segments: seg(-Infinity, 5) }, { segments: seg(-0, 5) }, { segments: seg(1, 2), total: NaN }, { segments: seg(1, 2), total: Infinity }, { segments: seg(1e-200, 1e200) },
  ]) addHBar(p)
  for (let i = 0; i < 60; i++) {
    const values = Array.from({ length: r.int(1, 5) }, () => r.pick([0, r.int(1, 300), r.int(1, 3000) / 10, r.next() * 5]))
    addHBar({ segments: seg(...values), total: r.chance(0.2) ? r.int(1, 600) : undefined })
  }

  /* DayBoxes */
  const boxes = []
  const addBoxes = (p) => boxes.push({ ...without(p), alt: dom('DayBoxes', p).children[0].attrs['aria-label'] })
  const STATES = ['done', 'missed', 'pending', 'future', 'todo']
  for (const p of [
    { days: ['missed', 'done', 'done', 'done', 'done', 'done', 'pending'] }, { days: ['done', 'done', 'missed', 'done', 'done', 'future', 'future'] }, { days: ['done', 'done', 'done', 'todo', 'todo', 'todo', 'todo', 'todo', 'todo'] },
    { days: [] }, { days: ['future', 'future'] }, { days: ['pending'] }, { days: ['done'], noun: 'sessions' }, { days: ['todo', 'pending', 'done'], noun: 'steps' }, { days: ['done', 'todo'], noun: '' },
    { days: ['done', 'done', 'pending', 'pending'] },
  ]) addBoxes(p)
  for (let i = 0; i < 40; i++) addBoxes({ days: Array.from({ length: r.pick([7, 7, 14, 9, 3]) }, () => r.pick(STATES)), noun: r.pick([undefined, undefined, undefined, 'days', 'steps']) })

  /* Progress */
  const progressOf = (props) => {
    const root = dom('Progress', { ...props, showCount: true })
    const bar = need(root, byAttr('role', 'progressbar'), "Progress's bar")
    return {
      valueText: bar.attrs['aria-valuetext'],
      now: Number(bar.attrs['aria-valuenow']),
      of: Number(bar.attrs['aria-valuemax']),
      drawn: bar.children.map((c) => c.attrs['data-state']),
      count: textOf(need(root, hasClass('Progress_count'), "Progress's count")),
    }
  }
  const progress = []
  const addProgress = (p) => progress.push({ ...without(p), ...progressOf(p) })
  for (const p of [
    { total: 6, current: 3 }, { total: 6, current: 1 }, { total: 6, current: 6 }, { total: 6, current: 0 }, { total: 6, current: 9 }, { total: 0, current: 0 }, { total: -4, current: 2 }, { total: 1, current: 1 }, {},
    { total: 6, current: 4, states: ['done', 'todo', 'done', 'done', 'todo', 'todo'] }, { total: 6, current: 2, states: ['done', 'done', 'done', 'todo', 'done', 'todo'] }, { total: 4, current: 3, states: ['todo'] },
    { total: 3, current: 1, states: ['done', 'done', 'done', 'done'] }, { total: 4, current: 4, states: [] }, { total: 5, current: 3, states: ['current', 'done', 'todo', 'current', 'done'] },
  ]) addProgress(p)
  for (let i = 0; i < 40; i++) {
    const total = r.int(1, 9)
    addProgress({ total, current: r.int(0, total + 1), states: r.chance(0.5) ? Array.from({ length: r.int(0, total) }, () => r.pick(['done', 'todo'])) : undefined })
  }

  return {
    about:
      'What src/ui/charts/*.jsx and Progress.jsx render for plain props. Each row is the props a component was given (a key left out was not given) and what it drew. A double it was given (a value, an end of its scale, a pending amount, a baseline, a segment\'s value, a total) is the 16 hex digits of its bits; an index, a day or a count is a number. A number the component wrote is a string, as JS prints it. bars (MiniBars): alt, cols (bar and pending with pct of the plot height, pending pct null for the half outline, stub), today (the column whose letter is marked, null with no labels). pending in the props is true or an amount. line (MiniLine): alt, dots (x and y of 100, last), lines (each polyline\'s points), pendingAt, baselineY. trend (TrendLine): alt, points (null when no line is drawn). ring: alt, arc ("none", "full" or the dash array), centre. month (MonthGrid): alt, lead (blank cells), states. hbar: alt and grow of the stacked bar, widths (pct, null for no fill) of the same segments as rows. boxes (DayBoxes): alt. progress: valueText, now, of, drawn (each segment\'s state), count.',
    bars,
    line: lines,
    trend: trends,
    ring: rings,
    month: months,
    hbar: hbars,
    boxes,
    progress,
  }
}

/* ---- the words --------------------------------------------------------------- */

async function textFixture(fail) {
  const m = await ui(fail)
  const { dom } = m
  const r = random(47)
  const without = (o) => Object.fromEntries(Object.entries(o).filter(([, v]) => v !== undefined))

  /* Avatar */
  const NAMES = [
    'Mira Okafor', 'alexrivera.bsky.social', '@sam', 'Jean-Luc Picard Jr', 'é', '   ', '', '@', '@@sam', ' @sam', '@ sam lee', 'a', 'ab', 'abc def', '  padded   name  ', 'tab\tseparated\nlines',
    'nbsp joined', 'thin space', 'zero​width joined', 'ideographic　space', 'line sep', 'x﻿y', 'next\u0085line', 'mongolian᠎vowel', 'ß', 'ǆemal', 'ﬁona ﬂynn', 'i̇stanbul', 'ǰ k',
    '日本 太郎', '山田', '李', 'Ἀχιλλεύς ὁ Πηλέως', 'élan vital', 'élan vital', 'x é', 'é', 'äb', '👍 Bob', '👍🏽 Bob', 'Bob 👍🏽', '👩‍👩‍👧 family', '🇬🇧 uk', '🙂', '🙂🙃', 'x 🙂🙃',
    'mira okafor', 'MIRA OKAFOR', 'mIRA oKAFOR', '1 2', '42', '- -', 'a b c d e f', 'Dr. Mira', "o'neil", 'ŉ a', 'ά ΰ', 'ᾳ ᾴ', 'ǅ', 'ա և', 'ı i', 'İ I', 'x\u0000y', '\u0000', 'a\rb', 'a\r\nb',
  ]
  const initials = NAMES.map((name) => ({ name, r: m.initialsOf(name) }))

  /* ClockFace */
  const clockOf = (s) => {
    const timer = need(dom('ClockFace', { elapsed: s, timerLabel: 'T' }), byAttr('role', 'timer'), "ClockFace's timer")
    const label = timer.attrs['aria-label']
    if (!label.startsWith('T, ')) fail(`ClockFace names its timer "${label}"`)
    if (textOf(timer) !== m.formatElapsed(s)) fail('ClockFace does not draw formatElapsed')
    return { s: num(s), clock: m.formatElapsed(s), spoken: label.slice(3) }
  }
  const SECONDS = [0, 1, 2, 42, 59, 59.9, 60, 61, 119, 120, 600, 725, 3599, 3599.999, 3600, 3601, 3660, 3661, 3972, 7200, 7260, 7261, 36000, 86399, 86400, 90061, 359999, 360000, 1e7, -5, -0.5, 0.4, null, NaN, -0]
  const elapsed = SECONDS.map(clockOf)
  for (let i = 0; i < 60; i++) elapsed.push(clockOf(r.pick([r.int(0, 59), r.int(0, 3599), r.int(0, 86400), r.int(0, 400000), r.int(0, 86400) + r.next()])))

  /* TextArea */
  const counts = []
  const count = (length, max, always) => {
    const root = dom('CharCount', { length, max: max ?? undefined, always })
    counts.push({ length, max, always, shows: m.countShows(length, max ?? undefined, always), text: root.children.length ? textOf(root) : null })
  }
  for (const [length, max] of [[39, 40], [32, 40], [31, 40], [4, 5], [3, 5], [0, 0], [0, null], [5, null], [40, 40], [41, 40], [45, 40], [0, 1], [1, 1], [0, 2], [1, 2], [0, 4], [0, 5], [0, 6], [7, 9], [6, 9], [240, 300], [239, 300], [2999, 3000], [2400, 3000], [2399, 3000], [14, 15], [11, 15]]) {
    count(length, max, false)
    count(length, max, true)
  }
  for (let i = 0; i < 60; i++) {
    const max = r.pick([5, 10, 40, 64, 100, 300, 640, 3000, r.int(1, 50)])
    count(r.int(0, max + 3), max, r.chance(0.2))
  }

  /* TabBar, Sidebar */
  const badges = []
  for (const n of [0, 1, 2, 3, 5, 9, 10, 98, 99, 100, 101, 1000, -1]) {
    const item = (extra) => first(dom('TabBar', { items: [{ id: 'you', label: 'You', href: '/profile', badge: n, ...extra }] }), (x) => x.name === 'a')
    const side = first(dom('Sidebar', { items: [{ id: 'you', label: 'You', href: '/profile', badge: n }] }), (x) => x.name === 'a')
    const name = spokenOf(item({}))
    if (spokenOf(side) !== name) fail(`TabBar and Sidebar name a place with a badge of ${n} differently`)
    const drawn = first(item({}), hasClass('TabBar_badge'))
    if ((drawn ? textOf(drawn) : null) !== (n > 0 ? m.badgeText(n) : null)) fail(`TabBar does not draw badgeText(${n})`)
    badges.push({ n, text: m.badgeText(n), words: m.badgeWords(n), name, labelled: spokenOf(item({ badgeLabel: n === 1 ? '1 new notification' : `${n} new notifications` })) })
  }
  const sidebar = []
  for (const c of [{ name: 'Evening check-in', text: '6 to go' }, { name: 'Morning check-in', text: 'One is waiting', startLabel: 'Answer now' }, { name: 'Evening check-in', text: 'Next at 20:30', startLabel: 'Start now' }, { name: '', text: '' }]) {
    const link = need(dom('Sidebar', { checkin: { ...c, href: '/check-in/evening' } }), hasClass('Sidebar_start'), "the sidebar's check-in button")
    sidebar.push({ ...c, label: link.attrs['aria-label'] })
  }

  /* FeedCard */
  const act = (props, kind) => first(dom('FeedCard', { name: 'Mira Okafor', ...props }), (n) => kind(n))
  const labelOf = (node, what) => node?.attrs['aria-label'] ?? fail(`FeedCard: ${what} has no name`)
  const likes = [null, 0, 1, 2, 3, 4, 11, 100].map((count) => ({ count, label: labelOf(act({ likes: { count: count ?? undefined } }, byAttr('data-kind', 'like')), 'the like button') }))
  const replies = [null, 0, 1, 2, 4, 30].map((count) => ({ count, label: labelOf(act({ replies: { count: count ?? undefined } }, hasClass('FeedCard_act')), 'the replies button') }))
  const figures = [null, 0, 1, 2, 4, 21].map((count) => {
    const like = act({ likes: { count: count ?? undefined, readOnly: true } }, byAttr('data-kind', 'like'))
    const reply = act({ replies: { count: count ?? undefined, readOnly: true } }, byAttr('data-kind', 'replies'))
    return { count, like: like ? spokenOf(like) : null, reply: reply ? spokenOf(reply) : null }
  })
  const replyFields = [{}, { replyTo: 'Mira' }, { fieldLabel: 'Add a note' }, { replyTo: 'Mira', fieldLabel: 'Add a note' }, { replyTo: '' }, { fieldLabel: '' }].map((p) => {
    const root = dom('FeedReplies', p)
    const field = need(root, (n) => n.name === 'input', "the reply field")
    if (textOf(need(root, (n) => n.name === 'label', "the reply field's label")) !== field.attrs.placeholder) fail('FeedReplies names and prompts its field differently')
    return { ...p, name: field.attrs.placeholder }
  })

  /* Section */
  const sectionName = (label, title) => nameOf(need(dom('Section', { title: title ?? undefined, action: { label, href: '/x' } }), (n) => n.name === 'a', "a Section's action"))
  const sectionPairs = [
    ['See all', 'Groups and challenges'], ['All settings', 'Settings'], ['See all', ''], ['See all', null], ['Edit', 'Settings'], ['SEE SETTINGS', 'settings'], ['Settings', 'All settings'],
    ['settings', 'SETTINGS'], ['See all', 'all'], ['Voir İstanbul', 'i̇stanbul'], ['STRASSE', 'straße'], ['Cafés', 'cafés'], ['éa', 'É'], ['', 'Title'], ['x', ' '], ['Edit goal', 'goal'],
    // toLowerCase() writes a capital sigma that ends a word as the final form (U+03C2), and any other as U+03C3.
    ['ΟΔΟΣ ΑΛΦΑ', 'οδος'], ['ΟΔΟΣ ΑΛΦΑ', 'οδοσ'], ['ΟΔΟΣΑ', 'ΟΔΟΣ'], ['ΟΔΟΣΑ', 'οδοσ'], ['ΑΣ', 'ας'], ['ΑΣ', 'ασ'], ['Edit οδος', 'ΟΔΟΣ'], ['Edit οδοσ', 'ΟΔΟΣ'], ['ΟΔΟΣ', 'ΟΔΟΣ'],
    ['\u038cλες οι ΟΔΟΙ', 'οδοι'], ['Σ', 'σ'], ['Σ', 'ς'], ['ΟΔΟΣ\u2019ΑΛΦΑ', 'οδοσ'], ['ΟΔΟΣ-ΑΛΦΑ', 'οδος'], ['ΟΔΟΣ.', 'οδος'], ['ΟΔΟΣ 1', 'οδος'], ['\u02b0Σ', 'σ'], ['aΣ\u02b0', 'ς'],
  ]
  // Draws: words that change with their case, most labels holding a re-cased copy of the title.
  const sr = random(53)
  const CASED = [
    'ΟΔΟΣ', 'οδος', 'οδοσ', 'ΑΣ', 'ας', 'ασ', 'Σ', 'σ', 'ς', 'ΑΛΦΑ', 'See all', 'Settings', 'SETTINGS', 'Edit', '\u0130stanbul', 'i\u0307stanbul', 'STRASSE', 'stra\u00dfe', '\u1e9e', '\u212a',
    '\u212b', '\u01c5', '\ufb01', 'Ω', '\u13a0', '\uab70', '\u1c90', '\u{10400}', '\u02b0', '\u0345', '\'', '\u2019', '.', ':', '\u00ad', '\u0301', '1', ' ', ' ', '-', 'a', '\u00c9', 'e\u0301',
  ]
  const cased = () => Array.from({ length: sr.int(1, 4) }, () => sr.pick(CASED)).join('')
  for (let i = 0; i < 120; i++) {
    const title = cased()
    const label = sr.pick([() => cased(), () => cased() + title.toUpperCase(), () => title.toLowerCase() + cased(), () => sr.pick(CASED) + title + sr.pick(CASED), () => title.toUpperCase() + sr.pick(CASED)])()
    sectionPairs.push([label, title])
  }
  const sections = sectionPairs.map(([label, title]) => ({ label, title, name: sectionName(label, title) }))

  /* toLowerCase(), which a Section's action reads its title through: what JSText.lowercased follows. */
  const LOWER = [
    '', 'Hello World', 'ΟΔΟΣ', 'ΟΔΟΣ ΑΛΦΑ', 'ΟΔΟΣΑ', 'ΑΣ', 'Σ', 'ΣΣ', 'ΑΣΣ', 'ΣΑΣ', 'aΣ', 'aΣb', 'a.Σ', 'aΣ.b', 'aΣ. b', 'aΣ\u2019b', 'aΣ-b', 'aΣ:b', 'aΣ_b', 'aΣ1', '1Σ', '\u2170Σ', ' Σ', 'Σ ',
    '\u02b0Σ', 'a\u02b0Σ', 'Σ\u02b0', 'aΣ\u02b0', 'aΣ\u02b0a', '\u0345Σ', 'a\u0345Σ', 'a\u00adΣ', 'aΣ\u00adb', 'a\u0301Σ', 'ΑΣ\u0301', 'ΑΣ\u0301Α', 'a\u200dΣ', 'a\u200bΣ', '\u00aaΣ', '\u1d2cΣ',
    'a\u00b7Σ', '\u24b6Σ', '\u{1d400}Σ', 'ΑΣ\u{1d400}', '\u{1f642}Σ', 'aΣ\u{1f642}', '\u05d0Σ', 'aΣ\u05d0', '\u0130Σ', '\u0130', 'I', '\u0131', '\u0130stanbul', 'STRASSE', '\u1e9e', '\u00df',
    '\u212a', '\u212b', 'Ω', '\u2126', '\u01c5', '\u01c4', '\u01c8', '\u1f88', '\u1ffc', '\u13a0', '\uab70', '\u1c90', '\u10a0', '\u{10400}', '\ufb01', '\u01c4emal', '\u00c9', 'E\u0301',
    '\u038cΛΕΣ ΟΙ ΟΔΟ\u038a', 'Τ\u0388ΛΟΣ.', 'Τ\u0388ΛΟΣ, ΑΡΧ\u0389', '"Τ\u0388ΛΟΣ"', 'Τ\u0388ΛΟΣ!', 'x\u0000Σ', 'aΣ\u000a', 'aΣ\u3000b', '\uff21', 'Σ\u0301', 'ΣΑ', 'ΑΣΑ', '\u03f9Σ', '\u03daΣ',
    'ΑΣ ΑΣ ΑΣ',
  ]
  const lr = random(59)
  const GLYPHS = [
    'Σ', 'Σ', 'Σ', 'Σ', 'σ', 'ς', 'Α', 'α', 'Ο', 'Δ', 'a', 'B', ' ', ' ', '.', '\'', '\u2019', ':', '-', '\u00ad', '\u0301', '\u0345', '\u02b0', '\u200d', '\u200b', '1', '\u2170', '\u0130', '\u00df',
    '\u1e9e', '\u{1f642}', '\u3000', '\u000a', '\u05d0', '\u01c5', '\u1d2c', '\u00aa', '\u00b7', '\u180e', '\ufe00', '\u{1d400}', '\u24b6', '\u0660', '_', '\u00a0', '\u2160', '\u1fbc',
  ]
  for (let i = 0; i < 220; i++) LOWER.push(Array.from({ length: lr.int(1, 10) }, () => lr.pick(GLYPHS)).join(''))
  const lower = LOWER.map((text) => ({ s: text, r: text.toLowerCase() }))
  // How toLowerCase() takes every code point that stands before a capital
  // sigma: as a letter (the sigma after it alone is final), as one it passes
  // over on the way to a letter (final only with a letter before it), or as
  // neither. Runs of code points, first and last.
  const SIGMA = '\u03a3'
  const FINAL = '\u03c2'
  const finalSigma = { letters: [], passedOver: [] }
  let run = null
  for (let cp = 0; cp <= 0x110000; cp++) {
    let kind = null
    if (cp < 0x110000 && !(cp >= 0xd800 && cp <= 0xdfff)) {
      const c = String.fromCodePoint(cp)
      if ((c + SIGMA).toLowerCase().endsWith(FINAL)) kind = 'letters'
      else if (('a' + c + SIGMA).toLowerCase().endsWith(FINAL)) kind = 'passedOver'
    }
    if (run && run.kind !== kind) {
      finalSigma[run.kind].push([run.from, cp - 1])
      run = null
    }
    if (kind && !run) run = { kind, from: cp }
  }

  /* LevelCard */
  const levels = []
  const level = (p) => {
    const open = dom('LevelCard', { ...p, onOpen: () => {} }).children[0]
    const bare = dom('LevelCard', { ...p, note: undefined, onOpen: () => {} }).children[0]
    const xp = first(open, hasClass('LevelCard_xp'))
    const drawn = xp ? textOf(xp) : ''
    levels.push({ ...p, summary: bare.attrs['aria-label'], linkName: open.attrs['aria-label'], drawn: drawn === '' ? null : drawn })
  }
  for (const p of [
    { level: 9, title: 'Committed', xpToNext: 340, nextLevel: 10 }, { level: 9, title: 'Committed', xpToNext: 340, nextLevel: 10, note: '23 days checked in' }, { level: 9, title: 'Committed', xpToNext: 340 },
    { level: 3, title: 'Sprout', xpToNext: 1140 }, { level: 9, title: '' }, { level: 9 }, { level: 12, title: 'Dedicated', xpToNext: 0, nextLevel: 13 }, { level: 1, title: 'Sprout', xpToNext: 100, note: '' },
    { level: 40, title: 'Legendary', xpToNext: 1234567, nextLevel: 41, note: 'A year checked in' }, { level: 2, xpToNext: 50, nextLevel: 5 }, { level: 0, title: 'Sprout', xpToNext: 999 }, { level: 7, title: 'Sapling', note: '1 day checked in' },
  ]) level(p)
  for (let i = 0; i < 30; i++) {
    const lv = r.int(1, 60)
    level(without({ level: lv, title: r.pick([undefined, '', 'Sprout', 'Sapling', 'Committed', 'Legendary']), xpToNext: r.pick([undefined, 0, r.int(1, 999), r.int(1000, 99999)]), nextLevel: r.pick([undefined, lv + 1]), note: r.pick([undefined, '23 days checked in']) }))
  }

  /* CheckinHero */
  const heroes = []
  for (const state of ['due', 'upcoming', 'waiting', 'partial', 'catchup', 'anytime', '', 'Due', undefined]) {
    for (const [remaining, done, total, nextTime] of [[6, 0, 0], [1, 2, 3, '20:30'], [0, 0, 0, ''], [2, 1, 1, '07:00'], [3, 3, 3], [-1, 5, 2]]) {
      const p = without({ state, remaining, done, total, nextTime })
      const root = dom('CheckinHero', { name: 'Evening check-in', ...p })
      const big = need(root, hasClass('CheckinHero_big'), "the hero's big line")
      const start = need(root, hasClass('CheckinHero_start'), "the hero's Start")
      heroes.push({ ...p, headline: textOf(big), start: textOf(start) })
    }
  }

  /* StepList */
  const steps = []
  const stepRows = [
    { title: 'What kind', value: 'An amount', state: 'done', href: '#kind' }, { title: 'Details', state: 'current' }, { title: 'Goal', value: 'Optional' }, { title: 'When and who', value: 'Check-in and sharing', state: 'todo' },
    { title: 'What kind', state: 'done', href: '#kind' }, { title: 'What kind', value: '', state: 'done', href: '#kind' }, { title: 'Details', value: 'Run, in km', state: 'done' }, { title: 'Goal', value: 'Optional', state: 'current' },
  ]
  for (const [changeLabel, list] of [[undefined, stepRows], ['Go back', stepRows.slice(0, 1)]]) {
    const items = all(dom('StepList', without({ steps: list, changeLabel })), (n) => n.name === 'li')
    list.forEach((st, i) => {
      const item = items[i]
      const back = first(item, (n) => 'aria-label' in n.attrs)
      const words = need(item, hasClass('StepList_name'), "a step's name")
      steps.push(without({ n: i + 1, title: st.title, value: st.value, state: st.state, back: st.href !== undefined, changeLabel, reading: spokenOf(words), name: back ? back.attrs['aria-label'] : null }))
    })
  }

  /* CheckinQueue */
  const queue = []
  for (const it of [
    { name: 'Water', reading: '8 of 8', onSelect: true }, { name: 'Water', onSelect: true }, { name: 'Water', reading: '8 of 8', onSelect: true, selectLabel: 'Answer again' }, { name: 'Mood', reading: 'Good', onSelect: true },
    { name: 'Water', reading: '', onSelect: true }, { name: 'Water', reading: '8 of 8' }, { name: 'Water' },
  ]) {
    const root = dom('CheckinQueue', { items: [{ ...it, state: 'done', onSelect: it.onSelect ? () => {} : undefined }] })
    const row = need(root, byAttr('data-state', 'done'), "the queue's done row")
    queue.push({ ...without(it), onSelect: !!it.onSelect, said: nameOf(row) })
  }

  /* MonthGrid's ordinals */
  const ordinals = []
  for (const n of [...Array.from({ length: 35 }, (_, i) => i), 100, 101, 102, 103, 104, 110, 111, 112, 113, 114, 121, 122, 123, 1011, 1012, 1013, 1021, -1, -2, -11, -12, -21]) {
    const alt = dom('MonthGrid', { done: [n] }).children[0].attrs['aria-label']
    if (!alt.startsWith('entries on the ')) fail(`MonthGrid words its days "${alt}"`)
    ordinals.push({ n, s: alt.slice('entries on the '.length) })
  }

  /* Ledger */
  const CELLS = [
    null, '8', '71.8', '', { kind: 'value', text: '40m' }, { kind: 'value', text: '40m', sr: ' of reading' }, { kind: 'value', text: '8', sr: '' }, { text: '3' }, { kind: 'done' }, { kind: 'done', sr: 'Ran' }, { kind: 'done', sr: '' },
    { kind: 'note' }, { kind: 'note', sr: 'Wrote a note' }, { kind: 'nothing' }, { kind: 'nothing', sr: 'No run' }, { kind: 'pending' }, { kind: 'pending', sr: 'Tonight' }, { kind: 'partial', text: '5' },
    { kind: 'partial', text: '5', sr: ' glasses so far' }, { kind: 'partial', text: '5', sr: '' }, { kind: 'future' }, { kind: 'future', sr: 'Tomorrow' }, { kind: 'missed' }, { kind: 'missed', sr: 'Missed' }, { kind: '', text: '9' },
  ]
  const ledgerDays = CELLS.map((_, i) => ({ short: `D${i}`, long: `Day ${i}` }))
  const ledgerRoot = dom('Ledger', { days: ledgerDays, groups: [{ id: 'g', rows: [{ id: 'a', name: 'Water', cells: CELLS, summary: '4 days at 8' }, { id: 'b', name: 'Mood', offProfile: true, cells: [], summary: '' }] }] })
  const isRow = (n) => n.name === 'tr' && n.children.some((c) => isNode(c) && c.attrs.scope === 'row')
  const ledgerRows = all(ledgerRoot, isRow)
  const cellsOf = (row) => all(row, hasClass('Ledger_td')).map((td) => spokenOf(td))
  const said = cellsOf(ledgerRows[0])
  if (said.length !== CELLS.length) fail('Ledger did not draw one cell per day')
  const WORDS = { nothing: 'N', done: 'D', note: 'A', pending: 'P', partial: ' (so far)', future: 'F', offProfile: ' (hidden)' }
  const reworded = dom('Ledger', { days: ledgerDays, words: WORDS, groups: [{ id: 'g', rows: [{ id: 'a', name: 'Mood', offProfile: true, cells: CELLS }] }] })
  const rewordedRow = first(reworded, isRow)
  const rewordedCells = cellsOf(rewordedRow)
  const ledgerCells = CELLS.map((cell, i) => ({ cell: typeof cell === 'string' ? { text: cell } : cell, said: said[i], reworded: rewordedCells[i] }))
  const ledgerNames = [
    { name: 'Water', offProfile: false, said: spokenOf(first(ledgerRows[0], hasClass('Ledger_nameText'))) },
    { name: 'Mood', offProfile: true, said: spokenOf(first(ledgerRows[1], hasClass('Ledger_nameText'))) },
    { name: 'Mood', offProfile: true, reworded: true, said: spokenOf(first(rewordedRow, hasClass('Ledger_nameText'))) },
  ]
  // A row with no cells: every day reads as nothing.
  const ledgerMissing = cellsOf(ledgerRows[1])

  /* The fixed words (10 §10): each read off the primitive that says it. */
  const button = (root, i = 0) => all(root, (n) => n.name === 'button')[i]
  const labelled = (root) => all(root, (n) => 'aria-label' in n.attrs).map((n) => n.attrs['aria-label'])
  const swatches = dom('Swatches', { value: 'brick', onChange: () => {} })
  const amount = dom('AmountInput', { value: 1, label: 'L', picks: [{ value: 1, label: '1' }] })
  const countInput = dom('CountInput', { value: 1, label: 'L' })
  const dayPicker = dom('DayPicker', { day: 'pick', date: '2026-10-18' })
  const search = dom('SearchField', { value: 'x', onChange: () => {}, onClear: () => {} })
  const toast = dom('Toast', { tone: 'error', onDismiss: () => {} }, 'Could not save')
  const card = dom('FeedCard', { name: 'Mira', items: [{ text: 'Run 8.4 km' }], notes: [{ tracker: 'Run', text: 'Dry.' }], more: { onClick: () => {} } })
  const thread = dom('FeedReplies', {})
  const standings = dom('Standings', { rows: [{ rank: 3, name: 'Alex', value: '47.6', fraction: 0.5, you: true }], unit: 'km' })
  const hero = dom('CheckinHero', { name: 'Evening check-in', queue: [{ id: 'w', name: 'Water' }], startKey: 'Space', layout: 'desktop' })
  const catchUp = dom('CheckinCatchUp', { onLetGo: () => {} })
  const checkinCard = dom('CheckinCard', { name: 'Mood', question: 'How was today?', offProfile: true, onBack: () => {}, onNote: () => {}, onLater: () => {} })
  const rating = dom('RatingInput', { label: 'Mood', onChange: () => {} })
  const repeat = dom('RepeatForm', { title: 'Same as Thursday?', rows: [], onRepeat: () => {}, onEdit: () => {} })
  const yesNo = dom('YesNoInput', { label: 'Stretch' })
  const note = dom('NoteInput', { label: 'Note', onLog: () => {} })
  const clockStopped = dom('ClockFace', { categories: [{ value: 'a', label: 'A' }] })
  const undo = dom('UndoStrip', { text: 'Mood: Good', onUndo: () => {}, onNote: () => {} })
  const queueRoot = dom('CheckinQueue', { items: [{ name: 'Water', state: 'done' }, { name: 'Mood', state: 'current' }] })
  const tabs = dom('TabBar', {})
  const side = dom('Sidebar', { newTracker: { href: '/trackers/new' }, checkin: { name: 'E', text: 't', href: '/c' } })
  const stepList = dom('StepList', { steps: [{ title: 'What kind', state: 'done', href: '#' }] })
  const tile = dom('Tile', { title: 'Mood', offProfile: true })
  const pick = (v, what) => v ?? fail(`design-pure.mjs could not find ${what} in the rendered markup`)
  const sourceDefault = (file, re, what) => re.exec(read(file))?.[1] ?? fail(`${file} no longer holds ${what} the way design-pure.mjs reads it.`)
  const strings = {
    colour: pick(first(swatches, byAttr('role', 'radiogroup'))?.attrs['aria-label'], "Swatches' name"),
    swatchNames: all(swatches, byAttr('role', 'radio')).map((n) => n.attrs['aria-label']),
    quickPicks: pick(first(amount, byAttr('role', 'radiogroup'))?.attrs['aria-label'], "the picks' name"),
    oneLess: labelled(countInput)[0],
    oneMore: labelled(countInput).at(-1),
    log: textOf(button(note, 0)),
    day: textOf(pick(first(dayPicker, (n) => n.name === 'legend'), "DayPicker's legend")),
    dayChips: all(dayPicker, (n) => n.name === 'label' && first(n, (c) => c.name === 'input' && c.attrs.type === 'radio')).map((n) => textOf(n)),
    whichDay: pick(first(dayPicker, (n) => n.name === 'input' && n.attrs.type === 'date')?.attrs['aria-label'] ?? all(dayPicker, (n) => n.name === 'label').map(textOf).at(-1), "DayPicker's date field"),
    labelNote: textOf(dom('FieldLabel', { note: 'fixed once you log' }, 'How precise')),
    search: first(dom('SearchField', {}), (n) => n.name === 'input').attrs['aria-label'],
    clearSearch: labelled(search).at(-1),
    removeChip: [labelled(dom('Chip', { onRemove: () => {} }, '5 km'))[0], labelled(dom('Chip', { onRemove: () => {} }, ['5', ' km']))[0], labelled(dom('Chip', { onRemove: () => {}, removeLabel: 'Take 5 km off' }, '5 km'))[0]],
    backLink: [spokenOf(dom('BackLink', { href: '/friends' }, 'Friends')), spokenOf(dom('BackLink', { href: '/friends', plain: true }, 'Friends'))],
    loading: sourceDefault('src/ui/Skeleton.jsx', /export function Loading\(\{ label = '([^']*)'/, "Loading's default label"),
    dismiss: labelled(toast).at(-1),
    errorToast: spokenOf(first(toast, (n) => first(n, hasClass('sr')) && n.children.some((c) => !isNode(c)))),
    messages: dom('ToastRegion', { inline: true }).children[0].attrs['aria-label'],
    close: sourceDefault('src/ui/Sheet.jsx', /closeLabel = '([^']*)'/, "Sheet's close label"),
    closePanel: sourceDefault('src/ui/Inspector.jsx', /closeLabel = '([^']*)'/, "Inspector's close label"),
    tileOffProfile: textOf(pick(first(tile, hasClass('sr')), "Tile's hidden words")),
    thisWeek: textOf(first(ledgerRoot, hasClass('Ledger_summaryHead'))),
    more: labelled(card)[0],
    notePrefix: textOf(first(card, hasClass('FeedCard_on'))),
    logged: pick(first(card, (n) => n.name === 'ul')?.attrs['aria-label'], "FeedCard's items list"),
    reply: textOf(button(thread, 0)),
    repliesArePublic: textOf(first(thread, hasClass('FeedCard_replyNote'))),
    you: textOf(first(standings, hasClass('Avatar_initials'))),
    standingsRank: spokenOf(first(standings, hasClass('Standings_rank'))),
    standingsValue: spokenOf(first(standings, hasClass('Standings_value'))),
    checkinProgress: first(dom('Progress', {}), byAttr('role', 'progressbar')).attrs['aria-label'],
    queueLabel: pick(first(hero, (n) => n.name === 'ol')?.attrs['aria-label'], "the hero's queue"),
    orPress: textOf(pick(first(hero, hasClass('CheckinHero_press')), "the hero's key hint")),
    catchUp: [textOf(first(catchUp, (n) => /^h\d$/.test(n.name))), ...all(catchUp, (n) => n.name === 'button').map(textOf)],
    offYourProfile: textOf(pick(first(checkinCard, hasClass('CheckinCard_pill')), "the card's pill")),
    cardFoot: all(checkinCard, (n) => n.name === 'button').map(textOf),
    rating: all(rating, byAttr('role', 'radio')).map((n) => spokenOf(n)),
    repeat: all(repeat, (n) => n.name === 'button').map(textOf),
    yesNo: all(yesNo, (n) => n.name === 'button').map(textOf),
    start: textOf(all(clockStopped, (n) => n.name === 'button').at(-1)),
    stop: textOf(all(dom('ClockFace', { running: true }), (n) => n.name === 'button').at(-1)),
    category: pick(first(clockStopped, byAttr('role', 'radiogroup'))?.attrs['aria-label'], "the clock's picks"),
    clockName: first(clockStopped, byAttr('role', 'timer')).attrs['aria-label'],
    undo: all(undo, (n) => n.name === 'button').map(textOf),
    queue: all(queueRoot, (n) => n.name === 'li').map((n) => spokenOf(n)),
    places: m.DESTINATIONS.map((d) => d.label),
    main: first(tabs, (n) => n.name === 'nav').attrs['aria-label'],
    sidebarMain: first(side, (n) => n.name === 'nav').attrs['aria-label'],
    newTracker: textOf(pick(first(first(side, hasClass('Sidebar_newTracker')), hasClass('Sidebar_word')), "the sidebar's New tracker")),
    newTrackerKey: textOf(pick(first(first(side, hasClass('Sidebar_newTracker')), hasClass('Sidebar_kbd')), "New tracker's key hint")),
    sidebarStart: first(side, hasClass('Sidebar_start')).attrs['aria-label'],
    steps: first(stepList, (n) => n.name === 'nav').attrs['aria-label'],
    stepBack: labelled(stepList).at(-1),
  }

  return {
    about:
      'The words src/ui composes. initials: Avatar.jsx#initialsOf(name). elapsed: ClockFace.jsx#formatElapsed(s) and the time in words from the timer\'s name (s is the seconds as the 16 hex digits of the double\'s bits, null for no seconds). counts: TextArea.jsx#countShows(length, max, always) and what CharCount draws (null: nothing). badges: navIcons.jsx#badgeText and #badgeWords, the name TabBar gives a place with that badge, and with a badgeLabel. sidebar: the check-in button\'s name. likes, replies, figures, replyFields: FeedCard\'s like and replies names, a read-only figure\'s words (null: not drawn), the reply field\'s name. sections: the name of a Section\'s action. lower: s.toLowerCase() (r), which that name is decided through. finalSigma: every code point that toLowerCase() reads as a letter before a capital sigma (letters) or passes over on the way to one (passedOver), as runs [first, last]. levels: LevelCard\'s name without a note (summary) and with it (linkName), and the XP line it draws. heroes: CheckinHero\'s big line and Start word. steps: StepList, how a step reads and a done step\'s name. queue: a done CheckinQueue row. ordinals: MonthGrid\'s ordinal of n. ledgerCells: what a reader hears for each cell of a Ledger with the default words (said) and with ledgerWords (reworded); ledgerNames: a row\'s name; ledgerMissing: the cells of a row that has none. strings: the primitives\' default words, each read off what the primitive renders.',
    initials,
    elapsed,
    counts,
    badges,
    sidebar,
    likes,
    replies,
    figures,
    replyFields,
    sections,
    lower,
    finalSigma,
    levels,
    heroes,
    steps,
    queue,
    ordinals,
    ledgerCells,
    ledgerWords: WORDS,
    ledgerNames,
    ledgerMissing,
    strings,
  }
}

export default function register({ fixture, fail }) {
  fixture('js-design-metrics', () => metricsFixture(fail), { depth: 2 })
  fixture('js-design-step', () => stepFixture(fail), { depth: 2 })
  fixture('js-design-charts', () => chartsFixture(fail), { depth: 2 })
  fixture('js-design-text', () => textFixture(fail), { depth: 2 })
}
