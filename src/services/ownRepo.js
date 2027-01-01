// Your own public records, read straight from your host.
//
// A public repo needs no sign-in to read, and its host answers any page, so
// the app asks it itself: a plain GET to the address this session's answer
// gave (oauth-client-backend.js#pds). Through the backend every page would
// cost a check of the session first, and the same question to the same host.
//
//   ownReads(agent)   what reads your own public repo for one load (or one
//                     listing): `com.atproto.repo.listRecords` and
//                     `getRecord`, asked and answered as the agent's are. The
//                     agent itself where there is no address to ask (launched
//                     offline, a backend that doesn't say).
//
// Only a page of the collection asked for, the record asked for, or the
// host's own "there is no such record" is taken from it. Anything else (no
// answer, a page of HTML, a rate limit, a repo it says it doesn't have) is
// asked again through the backend, as is the rest of that load: a read that
// failed is never an empty one.
//
// The records come as they were written, your own, so they don't go through
// utils/foreign.js as other people's do (utils/didResolver.js). Writes, and
// everything in a space, stay with the backend, which holds the keys.
//
// A session that ended isn't noticed by a read that carries none. A load
// that isn't the launch's asks about it beside its reads (`sessionStands`),
// and drops them when it has.
import { isRecordNotFound } from '../utils/recordNotFound.js'

const LIST = 'com.atproto.repo.listRecords'
const GET = 'com.atproto.repo.getRecord'
// How long the host may take over one answer. The backend is asked after
// that, and it has its own ways to give up.
const READ_TIMEOUT_MS = 10 * 1000

export const ownReads = (agent) => (typeof agent?.ownReads === 'function' ? agent.ownReads() : agent)

const isObject = (v) => !!v && typeof v === 'object' && !Array.isArray(v)

// Is this the page, or the record, that was asked for?
const ANSWERS = {
  [LIST]: (data, { repo, collection }) =>
    Array.isArray(data?.records) &&
    data.records.every((r) => String(r?.uri).startsWith(`at://${repo}/${collection}/`) && isObject(r.value)) &&
    (data.cursor == null || typeof data.cursor === 'string'),
  [GET]: (data, { repo, collection, rkey }) => data?.uri === `at://${repo}/${collection}/${rkey}` && isObject(data.value),
}

// One plain GET, no header of ours (one would cost a question to the host
// before each) and nothing kept: `{ ok, status, data }`, or a throw.
async function ask(pds, method, params) {
  const ctrl = typeof AbortController !== 'undefined' ? new AbortController() : null
  const timer = ctrl ? setTimeout(() => ctrl.abort(), READ_TIMEOUT_MS) : null
  try {
    const query = new URLSearchParams(Object.entries(params).filter(([, v]) => v != null))
    const res = await fetch(`${pds}/xrpc/${method}?${query}`, { cache: 'no-store', ...(ctrl ? { signal: ctrl.signal } : {}) })
    return { ok: res.ok, status: res.status, data: await res.json() }
  } finally {
    if (timer) clearTimeout(timer)
  }
}

/**
 * A reader of `did`'s public repo at `pds`, for one load. `proxied` is the
 * agent's own `com.atproto.repo`; `signedIn()` whether the app is still in
 * that account (the backend would refuse the read when it isn't);
 * `sessionStands()` resolves false when this session was refused.
 */
export function ownRepoReader({ pds, did, proxied, signedIn, sessionStands }) {
  let direct = true
  const read = (method, viaBackend) => async (params) => {
    if (direct && params?.repo === did) {
      if (!signedIn()) throw new Error('Not authenticated')
      const answer = await ask(pds, method, params).catch(() => null)
      if (answer?.ok && ANSWERS[method](answer.data, params)) return { data: answer.data }
      const { error: code, message } = answer?.data || {}
      if (method === GET && answer && !answer.ok && isRecordNotFound({ code, message })) {
        throw Object.assign(new Error(String(message || code)), { code: 'RecordNotFound', status: answer.status })
      }
      direct = false
    }
    return viaBackend(params)
  }
  return {
    com: { atproto: { repo: { listRecords: read(LIST, proxied.listRecords), getRecord: read(GET, proxied.getRecord) } } },
    sessionStands,
  }
}
