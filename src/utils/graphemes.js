// How long a text is, as a person counts it and as a record does.
//
// PURE.
const text = (v) => (typeof v === 'string' ? v : '')
const segmenter = typeof Intl !== 'undefined' && Intl.Segmenter ? new Intl.Segmenter(undefined, { granularity: 'grapheme' }) : null
const encoder = typeof TextEncoder !== 'undefined' ? new TextEncoder() : null

/** Characters as a person counts them: 👍🏽 is one. */
export function graphemes(value) {
  const s = text(value)
  if (!segmenter) return Array.from(s).length
  let n = 0
  for (const _ of segmenter.segment(s)) n += 1
  return n
}

/** The bytes it takes in a record (UTF-8). */
export const bytesOf = (value) => (encoder ? encoder.encode(text(value)).length : text(value).length * 3)
