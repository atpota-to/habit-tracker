// What someone else wrote, held to what a record of the app's can say. A
// lexicon's limits bind only the app that keeps them: anyone may write a name
// of a megabyte, a project of thirty thousand steps, or a list inside a list
// four hundred deep, and it comes to every screen that shows them. A record
// within the limits is never touched (the same object comes back), but for
// what a page does as it draws one (a line break in a name is a space), and
// for a mark that turns the direction of what follows: it is closed where its
// text ends, so a name can't turn round the sentence it stands in.
//
// Every read of someone else's passes `foreign`: another repo's records
// (didResolver.js), a group's (spaceService.js#readAcrossMembers), the
// AppView's rows (supabase.js) and Bluesky's profiles. Never your own records:
// they are written back whole.
//
// iOS holds them to the same (JSONValue+Foreign.swift): change both.

/** The most members a list has (a challenge's `allowlist`). */
export const MOST_MEMBERS = 500
/** The most characters a text of paragraphs has (a note's). */
export const MOST_CHARACTERS = 3000
/** The most characters anything said on one line has (an entry's `title`). */
export const MOST_ON_ONE_LINE = 200
/** The most marks on a letter: scripts that stack them use two or three. */
export const MOST_MARKS = 8
/** Far past any record's. */
export const MOST_LEVELS = 32
const LONGEST_HANDLE = 253
// What the index writes where it can't confirm an account's handle (jetstream-consumer/src/mapper.js).
const NO_HANDLE = 'unknown'
const LONGEST_ROUTE = 7200
// The most lines with nothing on them in a row.
const MOST_BLANK_LINES = 2

// What may have line breaks in it. Everything else is a name, a choice, an address or a figure.
const PARAGRAPHS = new Set(['note', 'text', 'description', 'alt', 'message'])
// What isn't words, and is longer than they are: a total's sum, where a list
// goes on, and what a group's role allows. A permission is written back as it
// was read when the role is saved, and one cut short allows more than it did.
const CODES = new Set(['expr', 'cursor', 'permissions'])
// A route's line, in a record and in the index.
const ROUTES = new Set(['polyline', 'route'])

const ADDRESS = /^(?:at:\/\/|at:space\/|did:|https?:\/\/)[^\0- ]*$/
// Almost every text there is: ASCII with no spaces side by side or in front.
const PLAIN = /^[!-~]+(?: [!-~]+)* ?$/
const SPACES = /[\t\n\v\f\r \x85\u2028\u2029]+/g
const BREAK = /(\r\n|[\n\v\f\r\x85\u2028\u2029])/
const NOT_SPACE = /\P{White_Space}/u
const PILE = new RegExp(`(\\p{M}{${MOST_MARKS}})\\p{M}+`, 'gu')
// U+2800 is a letter of braille with no dots.
const SEEN = /[^\p{White_Space}\p{Default_Ignorable_Code_Point}\p{Cc}\u2800]/u

const utf8 = new TextEncoder()
const segmenter = typeof Intl !== 'undefined' && Intl.Segmenter ? new Intl.Segmenter(undefined, { granularity: 'grapheme' }) : null

/** The first `most` characters as a reader counts them. */
function firstCharacters(text, most) {
  if (text.length <= most) return text
  if (!segmenter) return [...text].slice(0, most).join('')
  let n = 0
  for (const { index } of segmenter.segment(text)) {
    if (n === most) return text.slice(0, index)
    n += 1
  }
  return text
}

/** The most whole code points of `text` that `bytes` hold. */
function firstBytes(text, bytes) {
  let left = bytes
  let end = 0
  for (const c of text) {
    const code = c.codePointAt(0)
    left -= code < 0x80 ? 1 : code < 0x800 ? 2 : code < 0x10000 ? 3 : 4
    if (left < 0) break
    end += c.length
  }
  return text.slice(0, end)
}

function withoutLongGaps(text) {
  let breaks = 0
  return text
    .split(BREAK)
    .filter((part, i) => {
      if (i % 2) {
        breaks += 1
        return breaks <= MOST_BLANK_LINES + 1
      }
      if (NOT_SPACE.test(part)) breaks = 0
      return true
    })
    .join('')
}

/**
 * What ends the embeddings, overrides and isolates `text` leaves open, each of
 * them good to the end of its paragraph.
 */
function closers(text) {
  let open = []
  for (const c of text) {
    if ('\u202A\u202B\u202D\u202E'.includes(c)) open.push('\u202C')
    else if ('\u2066\u2067\u2068'.includes(c)) open.push('\u2069')
    else if (c === '\u202C') {
      if (open.at(-1) === c) open.pop()
    } else if (c === '\u2069') {
      // Closes what was opened inside it as well.
      const at = open.lastIndexOf(c)
      if (at >= 0) open = open.slice(0, at)
    } else if (c === '\n' || c === '\r' || c === '\u2029' || c === '\x85') open = []
  }
  return open.reverse().join('')
}

function heldText(text, key) {
  if (text === NO_HANDLE && key.endsWith('handle')) return ''
  if (!text || (text.length <= MOST_ON_ONE_LINE && PLAIN.test(text))) return text
  if (ROUTES.has(key)) return text.slice(0, LONGEST_ROUTE)
  const paragraphs = PARAGRAPHS.has(key)
  const most = paragraphs || CODES.has(key) || ADDRESS.test(text) ? MOST_CHARACTERS : key === 'handle' ? LONGEST_HANDLE : MOST_ON_ONE_LINE
  let out = text
  // A character can hold any number of marks, so what it takes counts too.
  if (text.length * 3 > most * 10 && utf8.encode(text).length > most * 10) out = firstBytes(text, most * 10)
  out = out.replace(PILE, '$1')
  out = paragraphs ? withoutLongGaps(out) : out.replace(SPACES, ' ')
  out = firstCharacters(out, most)
  // A name of nothing to see would be a row, and a button, without one.
  return SEEN.test(out) ? out + closers(out) : ''
}

function held(value, levels, key, isAnswer = false) {
  if (typeof value === 'string') return heldText(value, key)
  if (!value || typeof value !== 'object') return value
  if (levels <= 0) return null
  if (Array.isArray(value)) {
    // An answer's own rows are its asker's to count.
    const isLong = value.length > MOST_MEMBERS && !isAnswer
    const from = isLong ? value.slice(0, MOST_MEMBERS) : value
    const out = from.map((item) => held(item, levels - 1, key))
    return isLong || out.some((item, i) => item !== from[i]) ? out : value
  }
  let changed = false
  const out = Object.entries(value).map(([k, v]) => {
    const kept = held(v, levels - 1, k)
    if (kept !== v) changed = true
    return [k, kept]
  })
  return changed ? Object.fromEntries(out) : value
}

/**
 * A record, a page of them or an answer about people, read from someone else:
 * the same value when it is within every limit, else a copy that is.
 */
export function foreign(value) {
  return held(value, MOST_LEVELS, '', true)
}

/** `fetch` for an answer someone else's words are in (the AppView's rows), held. */
export async function foreignFetch(input, init) {
  const res = await fetch(input, init)
  if (!res.ok || !/\bjson\b/.test(res.headers.get('content-type') || '')) return res
  const rows = await res.clone().json().catch(() => undefined)
  const kept = foreign(rows)
  if (kept === rows) return res
  return new Response(JSON.stringify(kept), { status: res.status, statusText: res.statusText, headers: res.headers })
}
