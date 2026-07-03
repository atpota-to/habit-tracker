// AppView notification reads. Notifications are derived by the jetstream consumer
// into trackerapp_notifications (challenge invites/joins, comment replies) and
// read here with the anon key, filtered to the current user. Returns [] when
// Supabase isn't configured or the consumer isn't deployed yet.

import { supabase } from './supabase.js'
import { loadBlockExclusion } from './feedService.js'

// Notifications from a blocked account are suppressed in BOTH directions, like
// every other surface: loadBlockExclusion(did, blockedDids) unions the viewer's
// OUTGOING blocks (did = viewer) with INCOMING blocks (subject_did = viewer),
// seeded with the local optimistic set. The consumer can't do this at derive
// time (it processes events in isolation), so it lives at this read surface.
export async function loadNotifications(did, limit = 50, blockedDids = []) {
  if (!supabase || !did) return []
  try {
    const [res, exclude] = await Promise.all([
      supabase
        .from('trackerapp_notifications')
        .select('*')
        .eq('recipient_did', did)
        .order('indexed_at', { ascending: false })
        .limit(limit),
      loadBlockExclusion(did, blockedDids),
    ])
    if (res.error) return []
    const rows = res.data || []
    if (!exclude.size) return rows
    return rows.filter((n) => !exclude.has(n.actor_did))
  } catch {
    return []
  }
}
