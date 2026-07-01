// AppView notification reads. Notifications are derived by the jetstream consumer
// into trackerapp_notifications (challenge invites/joins, comment replies) and
// read here with the anon key, filtered to the current user. Returns [] when
// Supabase isn't configured or the consumer isn't deployed yet.

import { supabase } from './supabase.js'

export async function loadNotifications(did, limit = 50) {
  if (!supabase || !did) return []
  try {
    const { data, error } = await supabase
      .from('trackerapp_notifications')
      .select('*')
      .eq('recipient_did', did)
      .order('indexed_at', { ascending: false })
      .limit(limit)
    if (error) return []
    return data || []
  } catch {
    return []
  }
}
