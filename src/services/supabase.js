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

// The AppView lives in the dedicated `trackerapp` Postgres schema, so default all
// reads there (queries hit trackerapp.trackerapp_*). The schema must be added to
// the project's API "Exposed schemas" before these reads work. The anon key goes
// as both headers supabase-js sends: `apikey`, and the bearer token PostgREST
// reads the role from. This module runs before main.jsx keeps a `?ref=`, so a
// key that can't be a header value leaves the AppView off rather than throwing
// and stopping the boot.
function client(base) {
  try {
    return new PostgrestClient(base, {
      schema: 'trackerapp',
      headers: { apikey: anonKey, Authorization: `Bearer ${anonKey}` },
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
