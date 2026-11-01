// The AppView (social) reads: a PostgREST client on the Supabase project, null
// until VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY are set.
//
// The app only reads tables, views and functions (`.from`, `.rpc`), so this is
// @supabase/postgrest-js alone, the same query builder supabase-js wraps,
// rather than the whole supabase-js client. That one also carries auth,
// realtime, storage and functions (about 200 kB in the entry chunk, which
// main.jsx reaches through referralService before first paint), and its
// constructor starts a sign-in session the app never uses: a localStorage
// read, a lock and a visibility listener on every load.
import { PostgrestClient } from '@supabase/postgrest-js'

const url = import.meta.env.VITE_SUPABASE_URL
const anonKey = import.meta.env.VITE_SUPABASE_ANON_KEY

// `https://<ref>.supabase.co` -> `https://<ref>.supabase.co/rest/v1`, as
// supabase-js builds it; null when the URL isn't an http(s) URL.
function restUrl(raw) {
  const trimmed = String(raw || '').trim()
  if (!/^https?:\/\//i.test(trimmed)) return null
  try {
    return new URL('rest/v1', trimmed.endsWith('/') ? trimmed : `${trimmed}/`).href
  } catch {
    return null
  }
}

const rest = url && anonKey ? restUrl(url) : null

/** How long one AppView read may take, its whole answer included. */
export const APPVIEW_TIMEOUT_MS = 15_000

// Statuses whose Response may not carry a body (the constructor throws).
const NULL_BODY = new Set([101, 103, 204, 205, 304])

// What fetch rejects with when its signal aborts it.
function abortError() {
  const message = 'The operation was aborted.'
  if (typeof DOMException === 'function') return new DOMException(message, 'AbortError')
  return Object.assign(new Error(message), { name: 'AbortError' })
}

/**
 * `fetchImpl` with a deadline: the request and its whole body must be in
 * within `ms`, or the call rejects with an AbortError. The body is read
 * here, since a connection can stall after the headers too (postgrest-js's
 * own `timeout` stops at the headers). A signal the caller passes still
 * aborts it. The deadline holds even for a fetch that doesn't listen to
 * its signal: the call stops waiting for it.
 */
export function timeoutFetch(fetchImpl, ms) {
  return async (input, init = {}) => {
    const controller = new AbortController()
    const outer = init?.signal || null
    let halt
    const halted = new Promise((_, no) => (halt = no))
    halted.catch(() => {})
    const stop = () => {
      controller.abort()
      halt(abortError())
    }
    if (outer?.aborted) stop()
    else outer?.addEventListener('abort', stop, { once: true })
    const timer = setTimeout(stop, ms)
    // The first of `p` and the deadline; `p` settling later is ignored.
    const first = (p) => {
      p.catch(() => {})
      return Promise.race([p, halted])
    }
    try {
      const res = await first(Promise.resolve(fetchImpl(input, { ...init, signal: controller.signal })))
      const body = await first(res.arrayBuffer())
      return new Response(NULL_BODY.has(res.status) ? null : body, { status: res.status, statusText: res.statusText, headers: res.headers })
    } finally {
      clearTimeout(timer)
      outer?.removeEventListener('abort', stop)
    }
  }
}

// The AppView lives in the dedicated `trackerapp` Postgres schema, so default all
// reads there (queries hit trackerapp.trackerapp_*). The schema must be added to
// the project's API "Exposed schemas" before these reads work. The anon key goes
// as both headers supabase-js sends: `apikey`, and the bearer token PostgREST
// reads the role from. This module runs before main.jsx keeps a `?ref=`, so a
// key that can't be a header value leaves the AppView off rather than throwing
// and stopping the boot.
//
// Every read is one attempt with a deadline (APPVIEW_TIMEOUT_MS). postgrest-js
// would otherwise retry a GET that fails to fetch, or answers 503 or 520,
// three times over 1, 2 and 4 s, so a read made offline took 7 s to say it
// didn't load, and it set no deadline, so a stalled connection never said so.
// Each screen that reads the AppView says when a read didn't come back, with
// Try again, and the feeds read again once the device is back online.
function client(base) {
  try {
    return new PostgrestClient(base, {
      schema: 'trackerapp',
      headers: { apikey: anonKey, Authorization: `Bearer ${anonKey}` },
      retry: false,
      // globalThis.fetch is looked up per call, not kept at load.
      fetch: timeoutFetch((input, init) => globalThis.fetch(input, init), APPVIEW_TIMEOUT_MS),
    })
  } catch {
    return null
  }
}

export const supabase = rest ? client(rest) : null

export function requireSupabase() {
  if (!supabase) {
    throw new Error('Supabase is not configured (set VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY).')
  }
  return supabase
}
