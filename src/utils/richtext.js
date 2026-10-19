// Pure Bluesky rich-text helpers. `app.bsky.feed.post` records carry the text
// plus a `facets` array whose ranges are UTF-8 BYTE offsets (not JS string
// indices), so mentions/links only render if the offsets are computed against
// the encoded bytes. We build the text from typed SEGMENTS and accumulate the
// byte length as we go — that's exact and avoids fragile regex over the final
// string. No @atproto/api dependency (kept off the frontend bundle); the facet
// shapes here mirror what the SDK's RichText would produce.

const encoder = typeof TextEncoder !== 'undefined' ? new TextEncoder() : null

// UTF-8 byte length of a string (facet offsets are measured in these).
export function utf8Len(str) {
  const s = String(str || '')
  if (encoder) return encoder.encode(s).length
  // Fallback: count bytes manually (older runtimes / SSR).
  let n = 0
  for (let i = 0; i < s.length; i++) {
    const c = s.codePointAt(i)
    if (c > 0xffff) i++ // surrogate pair
    n += c <= 0x7f ? 1 : c <= 0x7ff ? 2 : c <= 0xffff ? 3 : 4
  }
  return n
}

// Build { text, facets } from an ordered list of segments. Each segment is a
// plain string OR { text, mention?: did, link?: uri, tag?: name }. Mention/link
// segments become a facet spanning that segment's bytes.
export function buildRichText(segments = []) {
  let text = ''
  let byte = 0
  const facets = []
  for (const seg of segments) {
    const s = typeof seg === 'string' ? { text: seg } : seg || {}
    const chunk = String(s.text ?? '')
    if (!chunk) continue
    const start = byte
    text += chunk
    byte += utf8Len(chunk)
    const features = []
    if (s.mention) features.push({ $type: 'app.bsky.richtext.facet#mention', did: s.mention })
    if (s.link) features.push({ $type: 'app.bsky.richtext.facet#link', uri: s.link })
    if (s.tag) features.push({ $type: 'app.bsky.richtext.facet#tag', tag: String(s.tag).replace(/^#/, '') })
    if (features.length) facets.push({ index: { byteStart: start, byteEnd: byte }, features })
  }
  return facets.length ? { text, facets } : { text }
}

// An external link-card embed (app.bsky.embed.external). `thumb` (optional) is a
// pre-uploaded blob ref for the card image; without it the card still renders as
// a title/description. A card is self-contained in the record, so the thumb blob
// is how our composed posts show a custom OG image (fetched + uploaded first).
export function externalEmbed({ uri, title, description, image }) {
  if (!uri) return null
  const external = {
    uri,
    title: String(title || '').slice(0, 300),
    description: String(description || '').slice(0, 1000),
  }
  if (image) external.thumb = image
  return { $type: 'app.bsky.embed.external', external }
}

// Truncate post text to Bluesky's 300-GRAPHEME limit (approximated by code
// points, which is safe/conservative for our short posts), keeping whole words.
export function clampPostText(text, max = 300) {
  const s = String(text || '')
  const points = Array.from(s)
  if (points.length <= max) return s
  const cut = points.slice(0, max - 1).join('')
  const lastSpace = cut.lastIndexOf(' ')
  return `${(lastSpace > max * 0.6 ? cut.slice(0, lastSpace) : cut).trimEnd()}…`
}

/** Bluesky's post limit, in graphemes. */
export const POST_MAX_GRAPHEMES = 300

/**
 * The grapheme budget of a composed post (counted in code points, as
 * `clampPostText` does): the message plus the mention line appended at send
 * time ("@a @b", each handle plus "@" and a space, plus the line break).
 * Returns `{ used, left, max }`; `left` never goes below 0.
 */
export function postBudget(message, mentions = [], max = POST_MAX_GRAPHEMES) {
  const list = mentions || []
  const m = list.reduce((n, x) => n + (x?.handle?.length || 0) + 2, 0)
  const used = Array.from(String(message || '')).length + (list.length ? m + 2 : 0)
  return { used, left: Math.max(0, max - used), max }
}

/** The host of a link ("bsky.app"), or the input itself when it isn't a URL. */
export function hostOf(uri) {
  try {
    return new URL(uri).host
  } catch {
    return uri
  }
}
