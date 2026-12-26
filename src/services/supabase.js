// Supabase client for AppView (social) reads. Null until configured — the
// foundation pass reads personal data straight from the user's PDS, so this is
// only wired up when the AppView/social phase lands.
import { createClient } from '@supabase/supabase-js'
import { foreignFetch } from '../utils/foreign.js'

const url = import.meta.env.VITE_SUPABASE_URL
const anonKey = import.meta.env.VITE_SUPABASE_ANON_KEY

// The AppView lives in the dedicated `trackerapp` Postgres schema, so default all
// reads there (queries hit trackerapp.trackerapp_*). The schema must be added to
// the project's API "Exposed schemas" before these reads work. The index keeps
// what anyone wrote, so its answers are held to what a record can say.
export const supabase = url && anonKey
  ? createClient(url, anonKey, { db: { schema: 'trackerapp' }, global: { fetch: foreignFetch } })
  : null

export function requireSupabase() {
  if (!supabase) {
    throw new Error('Supabase is not configured (set VITE_SUPABASE_URL and VITE_SUPABASE_ANON_KEY).')
  }
  return supabase
}
