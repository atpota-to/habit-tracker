#!/usr/bin/env node
// Checks that no field is drawn under 16px on a phone.
//
//   node scripts/design/check-field-zoom.mjs
//
// iOS Safari zooms the page in when a field whose text is under 16px takes
// focus, and leaves it zoomed once the keyboard is gone: the page is cut off
// at both sides until it is pinched back (the owner's phone, 2027-01-01, on
// a check-in's reply field at 15px). Nothing in the viewport tag stops it
// without taking pinch zoom away from somebody who needs it, so the rule is
// the size: what a phone can type in, or pick from, is 16px or more there
// (spec §8).
//
// Reads every <input>, <textarea> and <select> in src/**/*.jsx (the gallery
// aside, which isn't built), leaves out the kinds that open no keyboard and
// no picker (a checkbox, a radio, a file, a range), and for each class the
// field takes from its CSS module reads every rule that sets its font-size.
// Each has to come to 16px or more where the main pointer is a finger: by
// itself, or by a rule of the same selector under `@media (pointer: coarse)`.
// A field with no size of its own inherits one (base.css, `font: inherit`),
// the page's 15px at most places, so it fails too.
//
// It reads the rules as written, not the cascade: a rule of another selector
// that makes a field smaller on a phone is only found if it names the
// field's own class last. No browser is started; a real iPhone is the proof.
import { readdirSync, readFileSync } from 'node:fs'
import { dirname, join, relative, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../..')
const MIN = 16

// An <input> of one of these never zooms the page: it opens no keyboard.
const QUIET_TYPES = new Set(['checkbox', 'radio', 'file', 'range', 'hidden', 'button', 'submit', 'reset', 'image'])

// Fields whose `type` is not written out where they are drawn, with what they are.
const QUIET_FIELDS = [['src/ui/ChoiceCard.jsx', "a radio or a checkbox (`type` is the card's prop, 'radio' or 'checkbox')"]]

// ---------------------------------------------------------------- reading CSS

const uncomment = (source) => source.replace(/\/\*[\s\S]*?\*\//g, (c) => c.replace(/[^\n]/g, ' '))

// Splits at the characters `isSplit` names that stand outside brackets and quotes.
function topLevel(text, isSplit) {
  const parts = ['']
  let depth = 0
  let quote = null
  for (const ch of text) {
    if (quote) quote = ch === quote ? null : quote
    else if (ch === '"' || ch === "'") quote = ch
    else if (ch === '(' || ch === '[') depth++
    else if (ch === ')' || ch === ']') depth--
    else if (!depth && isSplit(ch)) {
      parts.push('')
      continue
    }
    parts[parts.length - 1] += ch
  }
  return parts.map((p) => p.trim()).filter(Boolean)
}
const listOf = (text) => topLevel(text, (ch) => ch === ',')
const lastCompound = (selector) => topLevel(selector, (ch) => /[\s>+~]/.test(ch)).at(-1) || ''

/** Every font-size a stylesheet sets: { selector, media: [at-rule heads], value, line }. */
function fontSizesOf(source) {
  const css = uncomment(source)
  const found = []
  const stack = [] // { selectors: string[] | null, at: string | null }
  let start = 0
  let quote = null
  const declare = (text, at) => {
    const m = /^\s*font-size\s*:\s*([\s\S]+?)\s*(?:!important\s*)?$/.exec(text)
    if (!m) return
    const selectors = stack.findLast((f) => f.selectors)?.selectors
    if (!selectors) return
    const media = stack.filter((f) => f.at).map((f) => f.at)
    const line = css.slice(0, at).split('\n').length
    for (const selector of selectors) found.push({ selector, media, value: m[1].replace(/\s+/g, ' '), line })
  }
  for (let i = 0; i < css.length; i++) {
    const ch = css[i]
    if (quote) quote = ch === quote ? null : quote
    else if (ch === '"' || ch === "'") quote = ch
    else if (ch === ';') {
      declare(css.slice(start, i), i)
      start = i + 1
    } else if (ch === '}') {
      declare(css.slice(start, i), i)
      stack.pop()
      start = i + 1
    } else if (ch === '{') {
      const head = css.slice(start, i).trim().replace(/\s+/g, ' ')
      if (head.startsWith('@')) stack.push({ selectors: null, at: head })
      else {
        const parents = stack.findLast((f) => f.selectors)?.selectors
        const own = listOf(head).flatMap((s) => (parents ? parents.map((p) => (s.includes('&') ? s.replaceAll('&', p) : `${p} ${s}`)) : [s]))
        stack.push({ selectors: own, at: null })
      }
      start = i + 1
    }
  }
  return found
}

/** The `--fs-*` sizes of tokens.css, in px. */
function tokensOf(source) {
  const tokens = new Map()
  for (const m of uncomment(source).matchAll(/(--[\w-]+)\s*:\s*(\d+(?:\.\d+)?)px\s*;/g)) tokens.set(m[1], Number(m[2]))
  return tokens
}

/**
 * The least a font-size can come to, in px, or null where that can't be read
 * off the value: 16px, var(--fs-row), max(16px, anything).
 */
function leastOf(value, tokens) {
  const v = value.trim()
  let m
  if ((m = /^(\d+(?:\.\d+)?)px$/.exec(v))) return Number(m[1])
  if ((m = /^var\(\s*(--[\w-]+)\s*\)$/.exec(v))) return tokens.get(m[1]) ?? null
  if ((m = /^max\(([\s\S]*)\)$/.exec(v))) {
    const known = listOf(m[1]).map((part) => leastOf(part, tokens)).filter((n) => n != null)
    return known.length ? Math.max(...known) : null
  }
  if ((m = /^min\(([\s\S]*)\)$/.exec(v))) {
    const parts = listOf(m[1]).map((part) => leastOf(part, tokens))
    return parts.every((n) => n != null) ? Math.min(...parts) : null
  }
  return null
}

const isCoarse = (media) => media.some((at) => /\(\s*pointer\s*:\s*coarse\s*\)/.test(at))

/** Whether a selector's last part is the class itself, not one of its pseudo-elements. */
function namesClass(selector, cls) {
  const last = lastCompound(selector)
  return !last.includes('::') && new RegExp(`\\.${cls}(?![\\w-])`).test(last)
}

/** What is wrong with a class's sizes on a phone: a list of words, empty when nothing is. */
function faultsOf(cls, sizes, tokens) {
  const own = sizes.filter((d) => namesClass(d.selector, cls))
  if (!own.length) return [`.${cls} sets no font-size, so it takes its parent's`]
  const faults = []
  for (const d of own.filter((x) => !isCoarse(x.media))) {
    const onPhone = own.findLast((x) => isCoarse(x.media) && x.selector === d.selector) || d
    const least = leastOf(onPhone.value, tokens)
    const where = `${onPhone.selector} (line ${onPhone.line})`
    if (least == null) faults.push(`${where}: "${onPhone.value}" can't be read as a size; write it as max(${MIN}px, …) or set ${MIN}px under @media (pointer: coarse)`)
    else if (least < MIN) faults.push(`${where}: ${least}px on a phone, under ${MIN}px`)
  }
  for (const d of own.filter((x) => isCoarse(x.media))) {
    const least = leastOf(d.value, tokens)
    if (least != null && least < MIN) faults.push(`${d.selector} (line ${d.line}): ${least}px under @media (pointer: coarse)`)
  }
  return faults
}

// ---------------------------------------------------------------- reading JSX

/** The opening tags of every <input>, <textarea> and <select>, with their lines. */
function fieldsOf(source) {
  const jsx = uncomment(source).replace(/(^|\s)\/\/.*$/gm, (c) => c.replace(/[^\n]/g, ' '))
  const found = []
  for (const m of jsx.matchAll(/<(input|textarea|select)(?=[\s/>])/g)) {
    let depth = 0
    let quote = null
    let end = jsx.length
    for (let i = m.index + m[0].length; i < jsx.length; i++) {
      const ch = jsx[i]
      if (quote) quote = ch === quote ? null : quote
      else if (ch === '"' || ch === "'" || ch === '`') quote = ch
      else if (ch === '{') depth++
      else if (ch === '}') depth--
      else if (ch === '>' && !depth) {
        end = i
        break
      }
    }
    found.push({ tag: m[1], text: jsx.slice(m.index, end), line: jsx.slice(0, m.index).split('\n').length })
  }
  return found
}

/** The CSS modules a file imports: the name it gives each, and the file. */
function modulesOf(source, file) {
  const modules = new Map()
  for (const m of source.matchAll(/import\s+(\w+)\s+from\s+['"]([^'"]+\.module\.css)['"]/g)) modules.set(m[1], resolve(dirname(file), m[2]))
  return modules
}

/** A field's type where it is written out ('text' for an <input> with none), else null. */
function typeOf(field) {
  if (field.tag !== 'input') return field.tag
  const m = /\stype\s*=\s*(?:"([^"]*)"|'([^']*)'|\{\s*['"]([^'"]*)['"]\s*\})/.exec(field.text)
  if (m) return m[1] ?? m[2] ?? m[3]
  return /\stype\s*=/.test(field.text) ? null : 'text'
}

/** The module classes a field's className names: [{ file, cls }]. */
function classesOf(field, modules) {
  const m = /\sclassName\s*=\s*\{/.exec(field.text)
  if (!m) return []
  let depth = 0
  let end = field.text.length
  for (let i = m.index + m[0].length - 1; i < field.text.length; i++) {
    if (field.text[i] === '{') depth++
    else if (field.text[i] === '}' && !--depth) {
      end = i
      break
    }
  }
  const expr = field.text.slice(m.index, end)
  const found = []
  for (const ref of expr.matchAll(/\b(\w+)\.(\w+)\b/g)) if (modules.has(ref[1])) found.push({ file: modules.get(ref[1]), cls: ref[2] })
  return found
}

function walk(dir, ext, out = []) {
  for (const entry of readdirSync(dir, { withFileTypes: true })) {
    const path = join(dir, entry.name)
    if (entry.isDirectory()) walk(path, ext, out)
    else if (entry.name.endsWith(ext)) out.push(path)
  }
  return out
}

// ------------------------------------------------------------------ the check

const failures = []
const fail = (words) => failures.push(words)

// What the readers above have to get right, so a pass means something.
const TOKENS = new Map([['--fs-row', 16], ['--fs-body', 15]])
const CASES = [
  // [faults expected, class, css]
  [0, 'a', '.a { font-size: 16px; }'],
  [0, 'a', '.a { font-size: var(--fs-row); }'],
  [0, 'a', '.a { font-size: 96px; } .page .a { font-size: 76px; }'],
  [0, 'a', '.a { font-size: max(16px, min(var(--n), 100cqi / 3)); }'],
  [0, 'a', '.a { font-size: var(--fs-body); } @media (pointer: coarse) { .a { font-size: 16px; } }'],
  [0, 'a', '.sm .a { font-size: 15px; } @media (hover: none) and (pointer: coarse) { .sm .a { font-size: var(--fs-row); } }'],
  [0, 'a', '.a { font-size: 16px; } .a::placeholder { font-size: 12px; }'],
  [0, 'a', '.a { font-size: 16px; } .ab { font-size: 12px; } .a-b { font-size: 12px; }'],
  [0, 'a', '.b, .a { font-size: 16px; }'],
  [0, 'a', '.root { .a { font-size: 16px; } }'],
  [1, 'a', '.a { font-size: 15px; }'],
  [1, 'a', '.a { font-size: var(--fs-body); }'],
  [1, 'a', '.a { color: red; }'],
  [1, 'a', '.b { font-size: 16px; }'],
  [1, 'a', '.a { font-size: 16px; } .sm .a { font-size: 15px; }'],
  [1, 'a', '.a { font-size: 16px; } @media (min-width: 1000px) { .a { font-size: 14px; } }'],
  [1, 'a', '.a { font-size: 15px; } @media (pointer: coarse) { .b { font-size: 16px; } }'],
  [1, 'a', '.sm .a { font-size: 15px; } @media (pointer: coarse) { .a { font-size: 16px; } }'],
  [1, 'a', '.a { font-size: 16px; } @media (pointer: coarse) { .a { font-size: 14px; } }'],
  [1, 'a', '.a { font-size: min(var(--n), 100cqi / 3); }'],
  [1, 'a', '.a { font-size: max(12px, 4vw); }'],
  [1, 'a', '/* .a { font-size: 16px; } */ .a { font-size: 1em; }'],
]
for (const [want, cls, css] of CASES) {
  const got = faultsOf(cls, fontSizesOf(css), TOKENS).length
  if (Math.min(got, 1) !== want) fail(`the reader: "${css}" read as ${got ? 'under 16px' : 'fine'}`)
}
const FIELD_CASES = [
  ['<input type="checkbox" className={s.box} />', 'checkbox', ['box']],
  ["<input type={'radio'} className={s.input} />", 'radio', ['input']],
  ['<input className={cx(s.field, on && s.on)} onChange={(e) => e.target.value > 1} />', 'text', ['field', 'on']],
  ['<input type={numeric ? "text" : type} className={s.input} />', null, ['input']],
  ['<textarea className={s.area} />', 'textarea', ['area']],
  ['<select value={v} className={s.native}>', 'select', ['native']],
  ['<input className="sr" type="file" />', 'file', []],
]
for (const [jsx, type, classes] of FIELD_CASES) {
  const [field] = fieldsOf(jsx)
  const got = field && [typeOf(field), classesOf(field, new Map([['s', 'x']])).map((c) => c.cls).join(' ')].join(' | ')
  if (got !== [type, classes.join(' ')].join(' | ')) fail(`the reader: ${jsx} read as ${got}`)
}
if (fieldsOf('// an <input> here\n/* <select> */ {/* <textarea> */}\nconst a = 1').length) fail('the reader: a field in a comment was read')

const tokens = tokensOf(readFileSync(join(ROOT, 'src/ui/tokens.css'), 'utf8'))
if (tokens.get('--fs-row') !== MIN) fail(`--fs-row is ${tokens.get('--fs-row')}px: every field drawn at it is under ${MIN}px`)

const sheets = new Map()
const sizesIn = (file) => {
  if (!sheets.has(file)) sheets.set(file, fontSizesOf(readFileSync(file, 'utf8')))
  return sheets.get(file)
}

let read = 0
let quiet = 0
for (const file of walk(join(ROOT, 'src'), '.jsx').sort()) {
  const path = relative(ROOT, file)
  if (path.startsWith('src/ui/gallery/')) continue
  const source = readFileSync(file, 'utf8')
  const modules = modulesOf(source, file)
  for (const field of fieldsOf(source)) {
    const at = `${path}:${field.line}`
    const type = typeOf(field)
    if (QUIET_TYPES.has(type) || (type == null && QUIET_FIELDS.some(([p]) => p === path))) {
      quiet++
      continue
    }
    read++
    const classes = classesOf(field, modules)
    if (!classes.length) {
      fail(`${at}: a <${field.tag}> with no class from a CSS module takes its parent's font-size (15px on the page); give it one of ${MIN}px or more`)
      continue
    }
    // The class that sizes the field is the one that sets a font-size; one of them has to.
    const sized = classes.filter(({ file: css, cls }) => sizesIn(css).some((d) => namesClass(d.selector, cls)))
    for (const { file: css, cls } of sized.length ? sized : classes.slice(0, 1)) {
      for (const fault of faultsOf(cls, sizesIn(css), tokens)) fail(`${at}: ${relative(ROOT, css)}: ${fault}`)
    }
  }
}
for (const [path] of QUIET_FIELDS) {
  if (!walk(join(ROOT, 'src'), '.jsx').some((f) => relative(ROOT, f) === path)) fail(`${path} is listed as a quiet field and isn't there`)
}
if (read < 10) fail(`only ${read} fields were read: the reader has lost the app's fields`)

if (failures.length) {
  console.error(`${failures.length} failed:\n`)
  for (const f of failures) console.error(`  ${f}`)
  console.error(`\nA field under ${MIN}px zooms the page in on an iPhone when it takes focus (spec §8).`)
  process.exit(1)
}
console.log(`${read} fields read (${quiet} more open no keyboard), none under ${MIN}px on a phone`)
