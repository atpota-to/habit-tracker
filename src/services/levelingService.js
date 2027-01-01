// AppView reads for account leveling. The jetstream consumer indexes every
// user's activity; the `trackerapp_levels` view (sql/017) sums it into a per-DID
// XP total with the same weights as utils/leveling.js. This module reads that
// view with the anon key so the app can show anyone's level — its own (the
// authoritative number, reconciled against the offline fallback), other users'
// on the feed, and a global leaderboard.
//
// Everything degrades gracefully: returns null/empty when Supabase isn't
// configured or the consumer hasn't been deployed yet (the view is empty),
// mirroring feedService / notificationService.

import { supabase } from './supabase.js'
import { onView } from './views.js'

const LEVELS_VIEW = 'trackerapp_levels'
const LEADERBOARD_VIEW = 'trackerapp_xp_leaderboard'

// The columns the UI needs (skip the per-source counts unless asked).
const COLS = 'did,handle,xp,equipped_badge'

function toLevel(row) {
  if (!row) return null
  return {
    did: row.did,
    handle: row.handle || null,
    xp: Number(row.xp) || 0,
    equippedBadge: row.equipped_badge || '',
  }
}

// One DID's level row (the authoritative XP for that account), or null.
// `onError` (optional) hears a read that failed, which still answers null, so
// a screen can tell "couldn't load" from "no level yet".
export async function loadLevel(did, { onError = null } = {}) {
  if (!supabase || !did) return null
  try {
    const { data, error } = await supabase.from(LEVELS_VIEW).select(COLS).eq('did', did).maybeSingle()
    if (error) {
      onError?.(error)
      return null
    }
    return toLevel(data)
  } catch (e) {
    onError?.(e)
    return null
  }
}

// Levels for a set of DIDs → Map<did, { xp, equippedBadge, handle }>. Missing
// DIDs (no indexed activity) simply aren't in the map.
export async function loadLevels(dids = []) {
  const out = new Map()
  const unique = [...new Set((dids || []).filter(Boolean))]
  if (!supabase || !unique.length) return out
  try {
    const { data, error } = await supabase.from(LEVELS_VIEW).select(COLS).in('did', unique)
    if (error) return out
    for (const row of data || []) out.set(row.did, toLevel(row))
    return out
  } catch {
    return out
  }
}

// Top accounts by XP for the leaderboard, newest-first ties broken by DID.
// `onError` (optional) hears a read that failed, which still answers empty, so
// the leaderboard can tell "couldn't load" from "not running yet".
export async function loadLeaderboard({ limit = 50, onError = null } = {}) {
  if (!supabase) return []
  try {
    // The leaderboard's own view leaves out accounts a moderator keeps off
    // the feeds (sql/038, D-61); on an index without it, the levels view.
    const { data, error } = await onView(LEADERBOARD_VIEW, LEVELS_VIEW, (from) => from.select(COLS).order('xp', { ascending: false }).limit(limit))
    if (error) {
      onError?.(error)
      return []
    }
    return (data || []).map(toLevel).filter((r) => r && r.xp > 0)
  } catch (e) {
    onError?.(e)
    return []
  }
}
