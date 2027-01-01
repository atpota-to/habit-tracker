// Moderation, the two reads and the one write (D-65; docs/MODERATION.md §4).
//
// `loadModerated` is for everyone: which of these accounts are not shown at
// all, and which of these records are hidden, asked of the index's probe
// (sql/038, `trackerapp_moderated`). The index already leaves hidden things
// out of every list it answers; the probe is for a page read straight from
// someone's host (a tracker, a profile's head), which would otherwise show
// what was hidden. It answers only about what is asked, never the whole
// list, and never says that an account is only kept off feeds.
//
// `loadQueue` and `moderate` are a moderator's, through the backend
// (/moderation/review), which checks the session on every call: the app only
// decides what to draw. Nothing here is kept on the device.
//
// Errors carry `status` (absent when the request got no answer) and `code`
// ('not_configured', 'not_moderator', 'protected', 'not_found', 'invalid').
import { supabase } from './supabase.js'

const BACKEND_URL = (import.meta.env.VITE_BACKEND_URL || '').replace(/\/+$/, '')
const PROBE = 'trackerapp_moderated'
const MOST = 200
const GET_MOST = 20

/** There is a backend to ask (a moderator's controls need one). */
export const moderationEnabled = !!BACKEND_URL

// An index from before sql/038 has no probe: nothing is hidden there. It is
// asked again five minutes on, so an app left open starts honouring what
// moderators hid soon after the migration goes in, without a reload.
const noProbe = (error) => ['PGRST202', '42883'].includes(error?.code)
export const NO_PROBE_FOR_MS = 5 * 60 * 1000
let probeMissingAt = null

/** For the checks: ask for the probe again. */
export function forgetProbe() {
  probeMissingAt = null
}

const strings = (list) => [...new Set((list || []).filter((s) => typeof s === 'string' && s))].slice(0, MOST)

/**
 * `{ dids: Set, uris: Set }`: which of `dids` are not shown at all and which
 * of `uris` are hidden. Throws when the read fails: a failed read is never
 * read as "nothing is hidden" (architecture rule 9). With no index
 * configured, or one without the probe, nothing is.
 */
export async function loadModerated({ dids = [], uris = [] } = {}, now = Date.now()) {
  const askDids = strings(dids)
  const askUris = strings(uris).filter((u) => u.startsWith('at://'))
  const none = { dids: new Set(), uris: new Set() }
  if (!supabase || (!askDids.length && !askUris.length)) return none
  if (probeMissingAt !== null && now - probeMissingAt < NO_PROBE_FOR_MS) return none
  // A read, so asked as one: a page a visitor opens signed out sends the index
  // nothing but GETs. A long list wouldn't fit an address and goes in a body.
  const { data, error } = await supabase.rpc(PROBE, { p_dids: askDids, p_uris: askUris }, { get: askDids.length + askUris.length <= GET_MOST })
  if (error) {
    if (noProbe(error)) {
      probeMissingAt = now
      return none
    }
    throw Object.assign(new Error('The index didn’t answer.'), { code: error.code || 'failed' })
  }
  probeMissingAt = null
  return {
    dids: new Set(strings(data?.dids).filter((d) => askDids.includes(d))),
    uris: new Set(strings(data?.uris).filter((u) => askUris.includes(u))),
  }
}

async function review(oauthClient, init) {
  if (!BACKEND_URL) throw Object.assign(new Error('Moderation is not configured.'), { code: 'not_configured' })
  const token = oauthClient?.sessionToken
  if (!token) throw Object.assign(new Error('Not signed in.'), { status: 401 })
  let res
  try {
    res = await fetch(`${BACKEND_URL}/moderation/review`, {
      ...init,
      headers: { Authorization: `Bearer ${token}`, ...(init?.body ? { 'Content-Type': 'application/json' } : {}) },
    })
  } catch (e) {
    throw Object.assign(new Error('No answer.'), { cause: e })
  }
  const data = await res.json().catch(() => null)
  if (!res.ok || !data?.success) {
    throw Object.assign(new Error(data?.error || 'That didn’t go through.'), { status: res.status, code: data?.code || null })
  }
  return data
}

const list = (v) => (Array.isArray(v) ? v : [])

/** The queue: `{ reports, standing, log, excerpts }` (backend/api/moderation/review.js). */
export async function loadQueue(oauthClient) {
  const data = await review(oauthClient, { method: 'GET' })
  return {
    reports: list(data.reports),
    standing: list(data.standing),
    log: list(data.log),
    excerpts: data.excerpts && typeof data.excerpts === 'object' ? data.excerpts : {},
  }
}

/**
 * Do it: `{ action: 'hide' | 'limit' | 'stop' | 'dismiss', subject, note? }`
 * or `{ action: 'lift', id, reopen? }`. → `{ action, already }`, the action
 * as the server now holds it.
 */
export async function moderate(oauthClient, body) {
  const data = await review(oauthClient, { method: 'POST', body: JSON.stringify(body) })
  return { action: data.action || null, already: data.already === true }
}
