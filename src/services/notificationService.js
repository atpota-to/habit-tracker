// AppView notification reads. Notifications are derived by the jetstream consumer
// into trackerapp_notifications (challenge invites/joins, comment replies) and
// read here with the anon key, filtered to the current user. Returns [] when
// Supabase isn't configured or the consumer isn't deployed yet.

import { supabase } from './supabase.js'

// `blockedDids` is the viewer's local block set; notifications whose actor is
// blocked are suppressed (the consumer can't do this at derive time — it processes
// events in isolation, so block-suppression lives at this read surface).
export async function loadNotifications(did, limit = 50, blockedDids = []) {
  if (!supabase || !did) return []
  try {
    const { data, error } = await supabase
      .from('trackerapp_notifications')
      .select('*')
      .eq('recipient_did', did)
      .order('indexed_at', { ascending: false })
      .limit(limit)
    if (error) return []
    const rows = data || []
    if (!blockedDids || !blockedDids.length) return rows
    const blocked = new Set(blockedDids)
    return rows.filter((n) => !blocked.has(n.actor_did))
  } catch {
    return []
  }
}
