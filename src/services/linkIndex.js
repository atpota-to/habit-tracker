// The public index of which records link to which (constants/links.js): who
// follows an account, which posts mention it, which replies a discussion has.
// The feedback board (D-61) and a tracker that counts records naming its owner
// (D-68) ask it, and nothing else does.
//
// It is a free service somebody runs for everybody: ask only for what a person
// has asked to see or count, and no more of it than that takes.
//
// A question that failed throws, and is never an empty answer (architecture
// rule 9). What it holds is anybody's: each row is checked for the shape of an
// address, and nothing else in an answer is passed on.
import { LINK_INDEX_URL } from '../constants/links.js'

const ANSWER_TIMEOUT_MS = 12 * 1000
/** The most rows one answer holds. */
export const LINKS_PAGE = 100

/** A public service's answer as JSON. Throws on anything else, with its `status` and `code`. */
export async function getJson(url) {
  const ctrl = typeof AbortController !== 'undefined' ? new AbortController() : null
  const timer = ctrl ? setTimeout(() => ctrl.abort(), ANSWER_TIMEOUT_MS) : null
  try {
    const res = await fetch(url, { headers: { accept: 'application/json' }, ...(ctrl ? { signal: ctrl.signal } : {}) })
    const body = await res.json().catch(() => null)
    if (!res.ok) {
      const err = new Error(body?.message || `HTTP ${res.status}`)
      err.status = res.status
      if (body?.error) err.code = body.error
      throw err
    }
    if (!body || typeof body !== 'object') throw new Error('No answer')
    return body
  } finally {
    if (timer) clearTimeout(timer)
  }
}

export const withQuery = (base, path, params) => `${base}${path}?${new URLSearchParams(params)}`

/**
 * The records that link to `target` from `path` inside them, one page, the
 * newest heard of first: `{ rows: [{ did, collection, rkey }], cursor, total }`.
 * A page can hold fewer rows than were asked for, or none, with more to come (a
 * record deleted since is left out of it): go by the cursor.
 */
export async function linksTo(target, collection, path, { cursor = null, limit = LINKS_PAGE } = {}) {
  const page = await getJson(withQuery(LINK_INDEX_URL, '/links', { target, collection, path, limit: String(limit), ...(cursor ? { cursor } : {}) }))
  if (!Array.isArray(page.linking_records)) throw new Error('An answer with no records in it')
  const rows = page.linking_records
    .map((r) => ({ did: String(r?.did || ''), collection: String(r?.collection || ''), rkey: String(r?.rkey || '') }))
    .filter((r) => r.did.startsWith('did:') && r.collection === collection && /^[A-Za-z0-9._:~-]{1,512}$/.test(r.rkey))
  return { rows, cursor: page?.cursor || null, total: Number(page?.total) || 0 }
}

/** How many records link to `target`, by collection and place: `{ [collection]: { [path]: { records, distinct_dids } } }`. */
export async function linksAt(target) {
  const { links } = await getJson(withQuery(LINK_INDEX_URL, '/links/all', { target }))
  if (!links || typeof links !== 'object') throw new Error('An answer with no links in it')
  return links
}
