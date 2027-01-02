// The Markdown an update is written in (D-68), read into plain data that a
// screen draws: never HTML, and nothing in it is ever run.
//
// It is the part of CommonMark an announcement uses: paragraphs, headings,
// lists, a quote, a block of code, a rule; and in a line **bold**, *italics*,
// `code` and links. Whatever else is in the text (a table, a picture, a tag)
// reads as the characters it is written with, a picture as a link to it. Other
// readers of the same record have their own reader, so this follows
// CommonMark where the two meet: one line break is a space, and two spaces or
// a backslash before it keep it.
//
// PURE. Blocks:
//   { type: 'p', children }          { type: 'h', level: 2 | 3, children }
//   { type: 'ul' | 'ol', items: [children], start? }
//   { type: 'quote', children: [blocks] }
//   { type: 'code', text }           { type: 'hr' }
// Inline children:
//   { type: 'text', text }           { type: 'strong' | 'em', children }
//   { type: 'code', text }           { type: 'link', href, children }
//   { type: 'br' }

const MOST_LEVELS = 6

// Only these open from a press: a web address and an email one.
const SAFE_LINK = /^(?:https?:\/\/[^\s/]+|mailto:[^\s@]+@[^\s@]+$)/i
/** A link's address, or '' where it is none this app opens. */
export function safeHref(href) {
  const s = String(href || '').trim()
  return SAFE_LINK.test(s) ? s : ''
}

const PUNCTUATION = /[!-/:-@[-`{-~]/
const WORD = /[\p{L}\p{N}]/u
const before = (s, i) => (i > 0 ? s[i - 1] : ' ')
const isSpace = (c) => c === undefined || /\s/.test(c)

// Where `mark` closes what opened before `from`: not after a space, and for
// one made of underscores not inside a word. -1 when it never does.
function closes(s, mark, from) {
  for (let i = s.indexOf(mark, from); i !== -1; i = s.indexOf(mark, i + 1)) {
    if (isSpace(s[i - 1]) || s[i - 1] === '\\') continue
    // A single * that is half of a ** belongs to that.
    if (mark.length === 1 && (s[i + 1] === mark || s[i - 1] === mark)) {
      if (s[i + 1] === mark) i += 1
      continue
    }
    if (mark[0] === '_' && WORD.test(s[i + mark.length] || ' ')) continue
    if (i > from) return i
  }
  return -1
}

// `[words](address "title")` from the bracket at `i`, or null.
function linkAt(s, i) {
  let depth = 0
  let end = -1
  for (let j = i; j < Math.min(s.length, i + 1000); j++) {
    if (s[j] === '\\') j += 1
    else if (s[j] === '[') depth += 1
    else if (s[j] === ']' && --depth === 0) {
      end = j
      break
    }
  }
  if (end === -1 || s[end + 1] !== '(') return null
  const m = /^\(\s*<?([^\s<>]*?)>?(?:\s+(?:"[^"]*"|'[^']*'))?\s*\)$/.exec(balanced(s.slice(end + 1, end + 2100)))
  if (!m) return null
  return { words: s.slice(i + 1, end), href: m[1], next: end + 1 + m[0].length }
}
// A text that starts with "(", up to the ")" that closes it.
function balanced(s) {
  let depth = 0
  for (let j = 0; j < s.length; j++) {
    if (s[j] === '\n' && s[j + 1] === '\n') break
    if (s[j] === '(') depth += 1
    else if (s[j] === ')' && --depth === 0) return s.slice(0, j + 1)
  }
  return ''
}

// A bare address in the text, without the punctuation that ends its sentence.
function addressAt(s, i) {
  const m = /^https?:\/\/[^\s<>"]+/i.exec(s.slice(i, i + 2100))
  if (!m) return ''
  let url = m[0].replace(/[.,;:!?'*_~]+$/, '')
  while (url.endsWith(')') && url.split(')').length > url.split('(').length) url = url.slice(0, -1).replace(/[.,;:!?'*_~]+$/, '')
  return safeHref(url)
}

/** One run of text as its inline children. */
export function inlineOf(source, level = 0) {
  const s = String(source || '')
  const out = []
  let plain = ''
  const say = (text) => (plain += text)
  const push = (node) => {
    if (plain) out.push({ type: 'text', text: plain })
    plain = ''
    out.push(node)
  }
  for (let i = 0; i < s.length; ) {
    const c = s[i]
    if (c === '\\') {
      if (s[i + 1] === '\n') {
        push({ type: 'br' })
        i += 2
      } else if (PUNCTUATION.test(s[i + 1] || '')) {
        say(s[i + 1])
        i += 2
      } else {
        say(c)
        i += 1
      }
      continue
    }
    if (c === '\n') {
      if (/ {2,}$/.test(plain)) {
        plain = plain.replace(/ +$/, '')
        push({ type: 'br' })
      } else if (!/\s$/.test(plain)) say(' ')
      i += 1
      while (s[i] === ' ') i += 1
      continue
    }
    if (c === '`') {
      const ticks = /^`+/.exec(s.slice(i))[0]
      const end = s.indexOf(ticks, i + ticks.length)
      if (end > i) {
        push({ type: 'code', text: s.slice(i + ticks.length, end).replace(/\s+/g, ' ').trim() })
        i = end + ticks.length
        continue
      }
      say(ticks)
      i += ticks.length
      continue
    }
    if (level < MOST_LEVELS) {
      if (c === '[' || (c === '!' && s[i + 1] === '[')) {
        const link = linkAt(s, c === '!' ? i + 1 : i)
        const href = link && safeHref(link.href)
        if (href) {
          const words = link.words.trim() || href
          // A link holds no other.
          push({ type: 'link', href, children: inlineOf(words, level + 1).flatMap((n) => (n.type === 'link' ? n.children : [n])) })
          i = link.next
          continue
        }
      }
      if (c === '*' || c === '_') {
        const both = c + c + c
        if (s.startsWith(both, i) && s[i + 3] !== c && !isSpace(s[i + 3])) {
          const end = s.indexOf(both, i + 3)
          if (end !== -1 && !isSpace(s[end - 1])) {
            push({ type: 'strong', children: [{ type: 'em', children: inlineOf(s.slice(i + 3, end), level + 1) }] })
            i = end + 3
            continue
          }
        }
        const mark = s[i + 1] === c ? c + c : c
        const opens = !isSpace(s[i + mark.length]) && (c === '*' || !WORD.test(before(s, i)))
        const end = opens ? closes(s, mark, i + mark.length) : -1
        if (end !== -1) {
          push({ type: mark.length === 2 ? 'strong' : 'em', children: inlineOf(s.slice(i + mark.length, end), level + 1) })
          i = end + mark.length
          continue
        }
        say(mark)
        i += mark.length
        continue
      }
    }
    if (c === '<') {
      const m = /^<(https?:\/\/[^\s<>]+|[^\s<>@]+@[^\s<>@]+\.[^\s<>@]+)>/i.exec(s.slice(i, i + 2100))
      const href = m && safeHref(m[1].includes('://') ? m[1] : `mailto:${m[1]}`)
      if (href) {
        push({ type: 'link', href, children: [{ type: 'text', text: m[1] }] })
        i += m[0].length
        continue
      }
    }
    if ((c === 'h' || c === 'H') && !WORD.test(before(s, i))) {
      const url = addressAt(s, i)
      if (url) {
        push({ type: 'link', href: url, children: [{ type: 'text', text: url }] })
        i += url.length
        continue
      }
    }
    say(c)
    i += 1
  }
  if (plain) out.push({ type: 'text', text: plain })
  return out
}

const HEADING = /^ {0,3}(#{1,6})(?:[ \t]+(.*?))?(?:[ \t]+#+)?[ \t]*$/
const RULE = /^ {0,3}(?:(?:\*[ \t]*){3,}|(?:-[ \t]*){3,}|(?:_[ \t]*){3,})$/
const FENCE = /^ {0,3}(`{3,}|~{3,})/
const QUOTE = /^ {0,3}> ?/
const BULLET = /^( *)[-*+][ \t]+(.*)$/
const NUMBER = /^( *)(\d{1,9})[.)][ \t]+(.*)$/
const itemAt = (line) => {
  if (RULE.test(line)) return null
  const b = BULLET.exec(line)
  if (b) return { kind: 'ul', text: b[2] }
  const n = NUMBER.exec(line)
  return n ? { kind: 'ol', text: n[3], start: Number(n[2]) } : null
}

/** The text as its blocks, in order. */
export function markdownBlocks(source, level = 0) {
  const lines = String(source || '').replace(/\r\n?/g, '\n').replace(/\t/g, '    ').split('\n')
  const blocks = []
  let words = []
  const endParagraph = () => {
    const t = words.join('\n').trim()
    words = []
    if (t) blocks.push({ type: 'p', children: inlineOf(t) })
  }
  for (let i = 0; i < lines.length; i++) {
    const line = lines[i]
    if (!line.trim()) {
      endParagraph()
      continue
    }
    const fence = FENCE.exec(line)
    if (fence) {
      endParagraph()
      const code = []
      for (i += 1; i < lines.length && !lines[i].trim().startsWith(fence[1]); i++) code.push(lines[i])
      blocks.push({ type: 'code', text: code.join('\n') })
      continue
    }
    const h = HEADING.exec(line)
    if (h) {
      endParagraph()
      // The page's own heading is the title, so the first level here is an h2.
      if (h[2]) blocks.push({ type: 'h', level: h[1].length < 3 ? 2 : 3, children: inlineOf(h[2]) })
      continue
    }
    if (RULE.test(line)) {
      endParagraph()
      blocks.push({ type: 'hr' })
      continue
    }
    if (QUOTE.test(line) && level < MOST_LEVELS) {
      endParagraph()
      const quoted = []
      for (; i < lines.length && lines[i].trim(); i++) quoted.push(lines[i].replace(QUOTE, ''))
      const inner = markdownBlocks(quoted.join('\n'), level + 1)
      if (inner.length) blocks.push({ type: 'quote', children: inner })
      continue
    }
    const first = itemAt(line)
    // A number inside a paragraph is only a list when it is a 1, so that a
    // line that begins with a year is not one.
    if (first && !(words.length && first.kind === 'ol' && first.start !== 1)) {
      endParagraph()
      const items = [first.text]
      for (let blank = false; i + 1 < lines.length; i++) {
        const next = lines[i + 1]
        if (!next.trim()) {
          blank = true
          continue
        }
        const item = itemAt(next)
        // An item set further in is one of the same list.
        if (item && (item.kind === first.kind || /^ {2,}/.test(next))) items.push(item.text)
        else if (item || HEADING.test(next) || RULE.test(next) || FENCE.test(next) || QUOTE.test(next) || (blank && !/^ {2,}/.test(next))) break
        else items[items.length - 1] += `\n${next.trim()}`
        blank = false
      }
      blocks.push({ type: first.kind, ...(first.kind === 'ol' && first.start !== 1 ? { start: first.start } : {}), items: items.map((t) => inlineOf(t.trim())) })
      continue
    }
    words.push(line.replace(/^ +/, ''))
  }
  endParagraph()
  return blocks
}

/** Inline children as the words alone. */
export const inlineText = (children) =>
  (children || []).map((n) => (n.type === 'br' ? '\n' : n.children ? inlineText(n.children) : n.text)).join('')

const blockText = (b) => {
  if (b.type === 'ul' || b.type === 'ol') return b.items.map(inlineText).join('\n')
  if (b.type === 'quote') return b.children.map(blockText).filter(Boolean).join('\n\n')
  if (b.type === 'code') return b.text
  return b.type === 'hr' ? '' : inlineText(b.children)
}

/** The words with nothing of the Markdown in them: a document's `textContent`. */
export const markdownText = (source) => markdownBlocks(source).map(blockText).filter(Boolean).join('\n\n')
