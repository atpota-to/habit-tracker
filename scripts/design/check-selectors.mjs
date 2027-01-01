#!/usr/bin/env node
// Checks the stylesheets for a :has() selector that restyles whole pages.
//
//   node scripts/design/check-selectors.mjs
//
// `.row:has(.photo) > :first-child` asks the browser to restyle every element
// under whatever :has() was asked about each time something it looks through
// changes, since nothing in its last part says which elements it could match.
// The app asks html:has(...) and body:has(...) things in many places, so one
// such rule, for one rare state on one screen, turns nearly every tap, focus
// move and new row into a restyle of the whole page: every screen's styles
// are loaded soon after launch, whichever one is open.
//
// So the part after an element with :has() has to name what it matches by a
// class, an attribute or an id. Put the state on the element instead (a class
// where the JSX already knows it) or give what it styles a class.
// `.card:has(input:checked)`, which styles the element :has() is on, is fine.
//
// Reads every rule of src/**/*.css, those inside @media and the like too, and
// a nested rule with its parent's selector in place of its `&`.
import { readdirSync, readFileSync } from 'node:fs'
import { dirname, join, relative, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const ROOT = resolve(dirname(fileURLToPath(import.meta.url)), '../..')

// Splits at the commas (or reads the combinators) that stand outside brackets and quotes.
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
const compoundsOf = (selector) => topLevel(selector, (ch) => /[\s>+~]/.test(ch))

// The text of a `name(` opening at `at`, and where it ends.
function argOf(text, at) {
  const open = text.indexOf('(', at)
  let depth = 0
  for (let i = open; i < text.length; i++) {
    if (text[i] === '(') depth++
    else if (text[i] === ')' && !--depth) return { arg: text.slice(open + 1, i), end: i + 1 }
  }
  return { arg: text.slice(open + 1), end: text.length }
}

// A CSS module's :global(html) and :local(.a) are written out as html and .a.
function unwrap(selector) {
  const m = /:(?:global|local)\(/.exec(selector)
  if (!m) return selector
  const { arg, end } = argOf(selector, m.index)
  return unwrap(selector.slice(0, m.index) + arg + selector.slice(end))
}

// Whether a compound says by a class, an attribute or an id what it matches;
// what :not(), :has() and :nth-child() hold says nothing of that, and :is()
// and :where() do where every choice in them does.
function isNamed(compound) {
  let rest = compound
  for (let m; (m = /:[\w-]+\(/.exec(rest)); ) {
    const { arg, end } = argOf(rest, m.index)
    if (/^:(?:is|where)\($/.test(m[0]) && listOf(arg).every((s) => isNamed(compoundsOf(s).at(-1) || ''))) return true
    rest = rest.slice(0, m.index) + rest.slice(end)
  }
  return /[.#[]/.test(rest)
}

/** Whether one selector (no commas) has :has() above a last part that names nothing. */
function restylesAll(selector) {
  const parts = compoundsOf(unwrap(selector))
  return parts.slice(0, -1).some((p) => p.includes(':has(')) && !isNamed(parts.at(-1))
}

/** Every selector of a stylesheet, with its line. */
function selectorsOf(source) {
  const css = source.replace(/\/\*[\s\S]*?\*\//g, (c) => c.replace(/[^\n]/g, ' '))
  const found = []
  const stack = []
  let start = 0
  let quote = null
  for (let i = 0; i < css.length; i++) {
    const ch = css[i]
    if (quote) quote = ch === quote ? null : quote
    else if (ch === '"' || ch === "'") quote = ch
    else if (ch === ';') start = i + 1
    else if (ch === '}') {
      stack.pop()
      start = i + 1
    } else if (ch === '{') {
      const raw = css.slice(start, i)
      const head = raw.trim()
      const parents = stack.at(-1) || null
      let own = parents
      if (!head.startsWith('@')) {
        own = listOf(head).flatMap((s) => (parents ? parents.map((p) => (s.includes('&') ? s.replaceAll('&', p) : `${p} ${s}`)) : [s]))
        const line = css.slice(0, start + raw.length - raw.trimStart().length).split('\n').length
        for (const selector of own) found.push({ selector: selector.replace(/\s+/g, ' '), line })
      }
      stack.push(own)
      start = i + 1
    }
  }
  return found
}

// What the reader above has to get right, so a stylesheet passing means something.
const CASES = [
  [true, '.row:has(.photo) > :first-child'],
  [true, '.row:has(.photo) > :first-child > :nth-child(2)'],
  [true, '.row:has(.photo) > svg:last-child'],
  [true, '.switch:has(input[aria-disabled]) label > span > span:first-child'],
  [true, '.row:has(.photo) *'],
  [true, '.row:has(.photo) :not(.name)'],
  [true, '.row:has(.photo) :is(.name, span)'],
  [true, ":global(html):has(main[data-tabbar='off']) :global(nav)"],
  [true, '.row { &:has(.photo) { > span { top: 0 } } }'],
  [true, '@media (hover: hover) { .a, .row:has(.photo) > a { top: 0 } }'],
  [false, '.card:has(> .main input:checked)'],
  [false, '.card:has(> .main input:checked) .desc'],
  [false, '.list > .row:has(+ .row > .main:hover)'],
  [false, ":global(html):has(main[data-tabbar='off'])"],
  [false, ":global(html:has(main[data-tabbar='off']):not(:has([data-clock-strip])) [data-clock])"],
  [false, '[data-scroll-edges]:is(:focus-visible, :has(:focus-visible))'],
  [false, '.row:has(.photo) :is(.name, [data-name])'],
  [false, '.row > :first-child'],
  [false, '/* .row:has(.photo) > span */ .row'],
]
const failures = []
for (const [bad, css] of CASES) {
  const read = selectorsOf(css.includes('{') ? css : `${css} { top: 0 }`)
  if (read.some((r) => restylesAll(r.selector)) !== bad) failures.push(`this check reads "${css}" wrongly`)
}

let rules = 0
for (const entry of readdirSync(join(ROOT, 'src'), { recursive: true, withFileTypes: true })) {
  if (!entry.isFile() || !entry.name.endsWith('.css')) continue
  const file = join(entry.parentPath, entry.name)
  for (const { selector, line } of selectorsOf(readFileSync(file, 'utf8'))) {
    if (!selector.includes(':has(')) continue
    rules++
    if (restylesAll(selector)) failures.push(`${relative(ROOT, file)}:${line} ${selector}\n    ends in nothing with a class, an attribute or an id, after a :has(): put the state on the element instead`)
  }
}
if (!rules) failures.push('found no :has() rule at all in src: is it reading the stylesheets?')

for (const f of failures) console.log(`FAIL ${f}`)
console.log(failures.length ? `\n${failures.length} failed` : `${rules} selectors with :has() read, none restyles a whole page`)
process.exit(failures.length ? 1 : 0)
