// The client for the AppView's (social) reads, null where it isn't configured.
// The reads are PostgREST queries and nothing else, so this is that client by
// itself: supabase-js brings a sign-in, realtime, storage and functions
// along, which the app never uses, in the entry every launch runs.
import { PostgrestClient } from '@supabase/postgrest-js'
import { foreignFetch } from '../utils/foreign.js'

const url = import.meta.env.VITE_SUPABASE_URL
const anonKey = import.meta.env.VITE_SUPABASE_ANON_KEY

// The AppView lives in the dedicated `trackerapp` Postgres schema, so default all
// reads there (queries hit trackerapp.trackerapp_*). The schema must be added to
// the project's API "Exposed schemas" before these reads work. The index keeps
// what anyone wrote, so its answers are held to what a record can say.
export const supabase = url && anonKey
  ? new PostgrestClient(`${url.trim().replace(/\/+$/, '')}/rest/v1`, {
      headers: { apikey: anonKey, Authorization: `Bearer ${anonKey}` },
      schema: 'trackerapp',
      fetch: foreignFetch,
    })
  : null

export function requireSupabase() {
  if (!supabase) {
    throw new Error('Supabase is not configured (set VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY).')
  }
  return supabase
}
