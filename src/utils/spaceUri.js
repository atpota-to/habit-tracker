// Pure addressing helpers for atproto Spaces (permissioned data, proposal 0016).
//
// A permissioned record is addressed by an at:// URI carrying a literal `space`
// marker where a public URI carries a collection NSID:
//
//   space:  at://{authority}/space/{spaceType}/{skey}
//   record: at://{authority}/space/{spaceType}/{skey}/{authorDid}/{collection}/{rkey}
//
// The two forms are never ambiguous: a public collection is an NSID and always
// contains at least two dots, while `space` contains none. That is the whole
// disambiguation rule from the spec, and `isSpaceUri` is its only implementation
// — parse with these helpers rather than splitting a URI by hand.
//
// No React, no store, no network: this file is safe to import anywhere.

const SPACE_MARKER = 'space'

/** at://{authority}/space/{type}/{skey} */
export function buildSpaceUri(authority, type, skey) {
  if (!authority || !type || !skey) return null
  return `at://${authority}/${SPACE_MARKER}/${type}/${skey}`
}

/** at://{authority}/space/{type}/{skey}/{authorDid}/{collection}/{rkey} */
export function buildSpaceRecordUri(spaceUri, authorDid, collection, rkey) {
  if (!spaceUri || !authorDid || !collection || !rkey) return null
  return `${spaceUri}/${authorDid}/${collection}/${rkey}`
}

/** True for a permissioned URI (space or record), false for a public at:// URI. */
export function isSpaceUri(uri) {
  if (typeof uri !== 'string' || !uri.startsWith('at://')) return false
  return uri.slice(5).split('/')[1] === SPACE_MARKER
}

/**
 * Parse either form. Returns null for anything that isn't a permissioned URI
 * (including a well-formed public at:// URI) — never throws.
 *
 * { authority, type, skey, spaceUri, did, collection, rkey }
 * The last three are null for a bare space URI.
 */
export function parseSpaceUri(uri) {
  if (!isSpaceUri(uri)) return null
  const parts = uri.slice(5).split('/')
  // [authority, 'space', type, skey, (did, collection, rkey)]
  const [authority, , type, skey, did, collection, rkey] = parts
  if (!authority || !type || !skey) return null
  const out = {
    authority,
    type,
    skey,
    spaceUri: buildSpaceUri(authority, type, skey),
    did: did || null,
    collection: collection || null,
    rkey: rkey || null,
  }
  return out
}

/** The bare space URI a record URI belongs to, or null. */
export function spaceOfUri(uri) {
  return parseSpaceUri(uri)?.spaceUri || null
}

/**
 * The rkey of either URI form. Public URIs end in the rkey too, so this is the
 * one place that replaces `uri.split('/').pop()` once spaces are in play —
 * both forms happen to end in the rkey, but going through the parser keeps a
 * bare *space* URI (which ends in the skey) from being read as a record.
 */
export function rkeyOfUri(uri) {
  if (isSpaceUri(uri)) return parseSpaceUri(uri)?.rkey || null
  if (typeof uri !== 'string') return null
  const parts = uri.split('/')
  return parts.length >= 5 ? parts[parts.length - 1] : null
}

/** A short, stable label for a space ("group · 3kp2…"), for debug/spec lines. */
export function shortSpaceLabel(spaceUri) {
  const p = parseSpaceUri(spaceUri)
  if (!p) return ''
  const leaf = p.type.split('.').pop()
  return p.skey === 'self' ? leaf : `${leaf} · ${p.skey}`
}

/**
 * Do two records live in the same repo?
 *
 * The rule behind every cross-reference in the app. A record storing another
 * record's at:// URI can only point inside its own repo: a PUBLIC record naming
 * a permissioned one would publish the private space's URI and the fact that
 * the record exists — which is precisely what putting it in a space prevented.
 * Pass the objects (they carry `space`), not the URIs.
 */
export function sameRepo(a, b) {
  return (a?.space || null) === (b?.space || null)
}
