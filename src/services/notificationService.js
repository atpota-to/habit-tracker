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
//
// loadNotificationsResult says whether the read worked: `{ ok, items }`, with
// ok false (and no items) when Supabase isn't configured, the query errored
// or the network failed, so a caller can keep what it already shows.
// loadNotifications is the same read as a plain list ([] on any failure).
export async function loadNotificationsResult(did, limit = 50, blockedDids = []) {
  if (!supabase || !did) return { ok: false, items: [] }
  try {
    const [res, exclude] = await Promise.all([
      supabase
        .from('trackerapp_notifications')
        .select('*')
        .eq('recipient_did', did)
        .order('indexed_at', { ascending: false })
        .limit(limit),
      // blockedDids is the store's own list (authoritative for your blocks).
      loadBlockExclusion(did, blockedDids, { localOutgoing: true }),
    ])
    if (res.error) return { ok: false, items: [] }
    const rows = res.data || []
    return { ok: true, items: exclude.size ? rows.filter((n) => !exclude.has(n.actor_did)) : rows }
  } catch {
    return { ok: false, items: [] }
  }
}

export async function loadNotifications(did, limit = 50, blockedDids = []) {
  return (await loadNotificationsResult(did, limit, blockedDids)).items
}
