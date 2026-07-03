// Discovery reads from the Supabase AppView: public trackers others have made,
// with a save_count derived from how many records backlink to them (source_uri).
// The AppView is dark until the jetstream consumer is deployed and sql/014 is
// applied, so every call degrades gracefully when Supabase isn't configured.
import { supabase } from './supabase.js'

const DISCOVERY_VIEW = 'trackerapp_tracker_discovery'
const TRACKER_TABLE = 'trackerapp_tracker_records'

export function isDiscoveryConfigured() {
  return !!supabase
}

// Returns { configured, items }. items are rows of the discovery view including
// the full `record` JSONB (needed to copy the tracker into the user's repo).
// `kind` is a SUBSTRATE filter now (number|list|dataset|project, or 'all'); the
// discovery view's `kind` column stores the substrate value.
export async function loadDiscoverTrackers({ kind = 'all', search = '', sort = 'popular', limit = 60 } = {}) {
  if (!supabase) return { configured: false, items: [] }
  let q = supabase.from(DISCOVERY_VIEW).select('uri,did,handle,kind,name,description,icon,unit,save_count,created_at,record')
  if (kind && kind !== 'all') q = q.eq('kind', kind)
  const term = search.trim()
  if (term) q = q.ilike('name', `%${term}%`)
  q = sort === 'recent'
    ? q.order('created_at', { ascending: false })
    : q.order('save_count', { ascending: false }).order('created_at', { ascending: false })
  const { data, error } = await q.limit(limit)
  if (error) throw error
  return { configured: true, items: data || [] }
}

// Recent users who saved (copied) a given tracker.
export async function loadTrackerSavers(uri, limit = 12) {
  if (!supabase || !uri) return []
  const { data, error } = await supabase
    .from(TRACKER_TABLE)
    .select('did,handle,created_at')
    .eq('source_uri', uri)
    .order('created_at', { ascending: false })
    .limit(limit)
  if (error) throw error
  return data || []
}
