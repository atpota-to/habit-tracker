import { useCallback, useEffect, useState } from 'react'
import { useAuth } from './useAuth.js'
import { loadLeaderboard } from '../services/levelingService.js'
import { getProfiles } from '../services/bskyService.js'
import { supabase } from '../services/supabase.js'
import { levelingFromXp, BADGES_BY_ID } from '../utils/leveling.js'

/**
 * The account leaderboard by XP, from the AppView, joined with Bluesky
 * profiles. Salvaged from `LeaderboardView` (data-map §7.2).
 *
 * Reads the top `limit` (50) once on mount and on `refresh()`; paging is
 * client-side, `pageSize` (20) rows at a time (`showMore()`). Returns
 * `{ rows, loading, settled, configured, failed, refresh, hasMore, showMore }`, where
 * `rows` are the shown rows `[{ rank, did, xp, level, title, flair, name,
 * handle, avatar, you }]`. `configured` is false when no AppView is set up;
 * the list is then empty, as it is until the consumer deploys. `failed` is
 * true when the last read didn't come back (an error, not an empty board);
 * a failed refresh keeps the rows it had. `settled` is true once the first
 * read has come back, so a refresh keeps the page it has instead of going
 * back to its loading shape.
 */
export function useLeaderboard({ limit = 50, pageSize = 20 } = {}) {
  const { session } = useAuth()
  const myDid = session?.did || null
  const [list, setList] = useState([])
  const [profiles, setProfiles] = useState(() => new Map())
  const [loading, setLoading] = useState(true)
  const [failed, setFailed] = useState(false)
  const [settled, setSettled] = useState(false)
  const [shown, setShown] = useState(pageSize)

  const refresh = useCallback(async () => {
    setLoading(true)
    let failedRead = false
    try {
      const rows = await loadLeaderboard({
        limit,
        onError: () => {
          failedRead = true
        },
      })
      setFailed(failedRead)
      if (failedRead) return
      setList(rows)
      setShown(pageSize)
      setProfiles(await getProfiles(rows.map((r) => r.did)))
    } finally {
      setLoading(false)
      setSettled(true)
    }
  }, [limit, pageSize])

  useEffect(() => {
    refresh()
  }, [refresh])

  const rows = list.slice(0, shown).map((r, i) => {
    const p = profiles.get(r.did) || {}
    const lv = levelingFromXp(r.xp)
    return {
      rank: i + 1,
      did: r.did,
      xp: r.xp,
      level: lv.level,
      title: lv.title,
      flair: r.equippedBadge ? BADGES_BY_ID[r.equippedBadge]?.icon || '' : '',
      name: p.displayName || p.handle || r.handle || `${String(r.did).slice(0, 16)}…`,
      handle: p.handle || r.handle || '',
      avatar: p.avatar || '',
      you: r.did === myDid,
    }
  })

  return {
    rows,
    loading,
    settled,
    configured: !!supabase,
    failed,
    refresh,
    hasMore: shown < list.length,
    showMore: () => setShown((n) => n + pageSize),
  }
}
