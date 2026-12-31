// Pure addressing helpers for atproto Spaces (permissioned data, proposal 0016).
//
// A space, and a record in one, are addressed with a fixed `at:space/` prefix
// in place of a public URI's `at://` authority:
//
//   space:  at:space/{spaceDid}/{spaceType}/{skey}
//   record: at:space/{spaceDid}/{spaceType}/{skey}/{authorDid}/{collection}/{rkey}
//
// No other lengths are valid, and both DIDs must be DIDs (never handles). There
// is no `at://` form of a space URI, so the prefix alone tells the two apart;
// `isSpaceUri` is the only implementation of that rule. Parse with these
// helpers rather than splitting a URI by hand.
//
// (The spaces alpha wrote `at://{authority}/space/{type}/{skey}/…`. The beta
// dropped that form; nothing here reads it.)
//
// No React, no store, no network: this file is safe to import anywhere.

const SPACE_PREFIX = 'at:space/'

const isDid = (s) => typeof s === 'string' && /^did:[a-z]+:[A-Za-z0-9._:%-]+$/.test(s)

/** at:space/{spaceDid}/{type}/{skey} */
export function buildSpaceUri(authority, type, skey) {
  if (!authority || !type || !skey) return null
  return `${SPACE_PREFIX}${authority}/${type}/${skey}`
}

/** at:space/{spaceDid}/{type}/{skey}/{authorDid}/{collection}/{rkey} */
export function buildSpaceRecordUri(spaceUri, authorDid, collection, rkey) {
  if (!spaceUri || !authorDid || !collection || !rkey) return null
  return `${spaceUri}/${authorDid}/${collection}/${rkey}`
}

/** True for a permissioned URI (space or record), false for a public at:// URI. */
export function isSpaceUri(uri) {
  return typeof uri === 'string' && uri.startsWith(SPACE_PREFIX)
}

/** True for any atproto URI the app addresses records by: public `at://` or `at:space/`. */
export function isAtUri(uri) {
  return typeof uri === 'string' && (uri.startsWith('at://') || isSpaceUri(uri))
}

/**
 * Parse either form. Returns null for anything that isn't a well-formed
 * permissioned URI (including a public at:// URI) and never throws.
 *
 * { authority, type, skey, spaceUri, did, collection, rkey }
 * The last three are null for a bare space URI.
 */
export function parseSpaceUri(uri) {
  if (!isSpaceUri(uri)) return null
  const parts = uri.slice(SPACE_PREFIX.length).split('/')
  if (parts.length !== 3 && parts.length !== 6) return null
  const [authority, type, skey, did, collection, rkey] = parts
  if (!isDid(authority) || !type || !skey) return null
  if (parts.length === 6 && (!isDid(did) || !collection || !rkey)) return null
  return {
    authority,
    type,
    skey,
    spaceUri: buildSpaceUri(authority, type, skey),
    did: did || null,
    collection: collection || null,
    rkey: rkey || null,
  }
}

/** The bare space URI a record URI belongs to, or null. */
export function spaceOfUri(uri) {
  return parseSpaceUri(uri)?.spaceUri || null
}

/**
 * The rkey of either URI form. Public URIs end in the rkey too, so this is the
 * one place that replaces `uri.split('/').pop()` once spaces are in play:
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
 * record's URI can only point inside its own repo: a PUBLIC record naming a
 * permissioned one would publish the private space's URI and the fact that
 * the record exists, which is precisely what putting it in a space prevented.
 * Pass the objects (they carry `space`), not the URIs.
 */
export function sameRepo(a, b) {
  return (a?.space || null) === (b?.space || null)
}
