// Emoji search + suggestion. Pure, no imports beyond the data, so it can be
// reasoned about (and unit-tested) without a DOM.
//
// WHY THIS EXISTS: the picker used to filter with `keywords.includes(query)` —
// a raw substring test over the whole keyword blob. Searching "zin" for a
// tracker called "Zine Time" returned 🤧 and 🥶, because "sneezing" and
// "freezing" contain the letters z-i-n. A substring match on a bag of words is
// not a search; it matches the middle of words nobody typed.
//
// Matching here is WORD-PREFIX and AND-ed: every word you type must be the
// start of some keyword word, and results rank by how well they matched. "zin"
// now finds nothing (honest), "run" finds 🏃 before 🏃‍♀️‍➡️, and "high five"
// requires both words.
import { ALL_EMOJIS, EMOJI_CATEGORIES, SUGGESTED_EMOJIS } from '../constants/emojis.js'

// The generator concatenates each emoji's NAME and then its search keywords
// into one string, so the leading words are the name and a hit there means
// more than a hit in the tail ("run" is the name of 🏃 but only a keyword of
// 🎽). Three is where names stop for all but a handful of entries.
const NAME_WORDS = 3

// Ranked tiers, most specific first. The gaps are wide enough that one exact
// name hit outranks any number of keyword-tail prefixes.
const EXACT_NAME = 6
const EXACT_KEY = 4
const PREFIX_NAME = 3
const PREFIX_KEY = 2

// A DOMAIN THUMB ON THE SCALE, and the only one.
// Name-position ranking alone answers "water" with 🤽 and "money" with 🤑 —
// both are named for the word, while the emoji a habit tracker means (💧, 💰)
// carries it as a keyword and lands a screen lower. There is no popularity
// data in the dataset to break that with, so the app's own existing shortlist
// of common tracker glyphs does it: enough to jump one tier, not enough to
// float an emoji that didn't match. Twelve entries, already maintained.
// It is a bias, and it costs: 💧 carries "sad" as a keyword (a droplet is a
// tear), so "sad" answers with the droplet before the sad faces — which are
// still in the same first row. Worth it for how often a tracker means 💧.
const COMMON = new Set(SUGGESTED_EMOJIS)
const COMMON_BOOST = 3

// Enough to fill several screens of grid; past this the query is too broad to
// be worth scrolling and the count is reported instead of silently truncated.
export const SEARCH_LIMIT = 300

// Words that describe the tracking, not the thing tracked. Dropped before
// suggesting, or every tracker in the app would be offered 🪵 and 🛤️ for the
// "log"/"track" in its own description.
const STOP = new Set([
  'a', 'an', 'and', 'are', 'as', 'at', 'be', 'but', 'by', 'can', 'did', 'do', 'does', 'each',
  'every', 'for', 'from', 'get', 'gets', 'got', 'had', 'has', 'have', 'how', 'i', 'if', 'in',
  'into', 'is', 'it', 'its', 'just', 'keep', 'many', 'me', 'much', 'my', 'no', 'not', 'of',
  'on', 'once', 'or', 'our', 'out', 'per', 'so', 'some', 'that', 'the', 'their', 'them',
  'then', 'there', 'they', 'this', 'to', 'too', 'up', 'was', 'we', 'were', 'what', 'when',
  'where', 'which', 'while', 'who', 'why', 'will', 'with', 'you', 'your',
  // the app's own vocabulary — these describe the record, never the subject
  'count', 'counter', 'daily', 'goal', 'habit', 'log', 'logged', 'logging', 'logs', 'record',
  'streak', 'target', 'total', 'track', 'tracked', 'tracker', 'tracking', 'weekly',
])

// A TRACKER'S GLYPH IS USUALLY A THING, NOT A FACE.
// Emojibase gives faces the same keywords as objects — 😥 carries "time", 💖
// carries "morning", 💦 carries "work" — so an unranked suggestion row for
// "Zine Time" offered a sad face and sweat droplets alongside the clocks. When
// a face and an object both claim a word, the object goes first. Suggestions
// only; a search for "sad" must still return the sad faces at the top.
let FACES = null
function isFace(emoji) {
  if (!FACES) {
    const smileys = EMOJI_CATEGORIES.find((c) => c.id === 'smileys')
    FACES = new Set((smileys ? smileys.emojis : []).map(([e]) => e))
  }
  return FACES.has(emoji)
}

// [emoji, words[]] built once. ~1900 entries, so splitting per keystroke is
// waste we only pay at first use.
let INDEX = null
function index() {
  if (!INDEX) INDEX = ALL_EMOJIS.map(([emoji, keywords]) => [emoji, keywords.split(' ')])
  return INDEX
}

// Best tier this token reaches against one emoji's words, or 0 for no match.
function scoreToken(words, token) {
  let best = 0
  for (let i = 0; i < words.length; i++) {
    const word = words[i]
    if (word === token) {
      const s = i < NAME_WORDS ? EXACT_NAME : EXACT_KEY
      if (s > best) best = s
    } else if (word.length > token.length && word.startsWith(token)) {
      const s = i < NAME_WORDS ? PREFIX_NAME : PREFIX_KEY
      if (s > best) best = s
      // an exact hit can still turn up later in the list, so keep looking
    }
  }
  return best
}

function tokenize(text) {
  return String(text || '')
    .toLowerCase()
    // keep letters and digits, in any script; everything else is a separator
    .split(/[^\p{L}\p{N}]+/u)
    .filter(Boolean)
}

/**
 * searchEmojis(query) → { emojis, total }
 *
 * `total` is the true match count; `emojis` is capped at SEARCH_LIMIT so the
 * caller can say "300 of 812" rather than pretend it showed everything.
 * Every token must match, so extra words narrow instead of widening.
 */
export function searchEmojis(query, limit = SEARCH_LIMIT, minScore = 0) {
  const raw = String(query || '').trim()
  if (!raw) return { emojis: [], total: 0 }

  // Pasting an emoji finds itself — the one query that isn't words.
  if (/[^\p{L}\p{N}\s'-]/u.test(raw)) {
    const hit = index().find(([emoji]) => emoji === raw || emoji.includes(raw))
    return hit ? { emojis: [hit[0]], total: 1 } : { emojis: [], total: 0 }
  }

  const tokens = tokenize(raw)
  if (!tokens.length) return { emojis: [], total: 0 }

  const scored = []
  for (const [emoji, words] of index()) {
    let score = 0
    for (const token of tokens) {
      const s = scoreToken(words, token)
      if (s < Math.max(1, minScore)) {
        score = 0
        break
      }
      score += s
    }
    if (score) scored.push([emoji, COMMON.has(emoji) ? score + COMMON_BOOST : score])
  }
  // Array#sort is stable, so equal scores keep the data's own order — which is
  // Unicode order, and close enough to "the obvious one first".
  scored.sort((a, b) => b[1] - a[1])
  return { emojis: scored.slice(0, limit).map(([emoji]) => emoji), total: scored.length }
}

/**
 * suggestEmojis(text) → emoji[]
 *
 * Reads a tracker's own words — its name and description — and offers what
 * they point at: "Zine Time · how much time I spend on zine work" yields the
 * clocks for "time" and the briefcase for "work". Each word contributes in
 * turn (round-robin) rather than the first word filling the strip, so a
 * two-idea name is represented by both ideas.
 *
 * Falls back to SUGGESTED_EMOJIS, so the strip is never an empty hole.
 */
export function suggestEmojis(text, limit = 12) {
  const out = wordEmojis(text, limit)
  return out.length ? out : SUGGESTED_EMOJIS.slice(0, limit)
}

/**
 * The one emoji a name's own words point at ("Guitar practice" is the
 * guitar), or '' when no word names one. First run gives a typed idea this
 * (D-35), since nobody is there to pick.
 */
export function emojiForWords(text) {
  return wordEmojis(text, 1)[0] || ''
}

// What the words point at, in suggestEmojis' order; [] when none does.
function wordEmojis(text, limit) {
  const words = []
  for (const token of tokenize(text)) {
    if (token.length < 3 || STOP.has(token)) continue
    if (!words.includes(token)) words.push(token)
    if (words.length >= 6) break
  }

  // Per word, its own ranked list. Suggestions demand a WHOLE-WORD hit
  // (EXACT_KEY and up), not the prefix tier search accepts: nobody typed these
  // words at a picker, so a suggestion has to be something the word actually
  // names. Prefix matching is what offers 💦 for "work" — via "workout" — and
  // a wrong suggestion is worse than a short row.
  const perWord = words.map((word) => {
    const hits = searchEmojis(word, 8, EXACT_KEY).emojis
    // stable partition: objects keep their order, faces keep theirs, behind
    return [...hits.filter((e) => !isFace(e)), ...hits.filter(isFace)].slice(0, 4)
  })

  const out = []
  const seen = new Set()
  for (let rank = 0; rank < 4 && out.length < limit; rank++) {
    for (const list of perWord) {
      const emoji = list[rank]
      if (!emoji || seen.has(emoji)) continue
      seen.add(emoji)
      out.push(emoji)
      if (out.length >= limit) break
    }
  }

  return out
}
