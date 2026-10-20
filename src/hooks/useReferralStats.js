import { useCallback, useEffect, useState } from 'react'
import { useAuth } from './useAuth.js'
import { markAppViewLive, useFriendsAppView } from './useFriendsAppView.js'
import { readReferralCount } from '../services/referralService.js'
import { loadLevel } from '../services/levelingService.js'
import { useSync } from '../state/syncStore.js'

/**
 * How many people joined through your invite link (plan P6.15; data-map
 * §3.6). The count is the AppView's (`trackerapp_referrals`, counted from
 * the referral records other people wrote), so it is only as good as the
 * AppView: dark (not configured), it is unknown; configured, an empty answer
 * reads exactly like "nobody yet" until the AppView is seen answering
 * (hooks/useFriendsAppView). A count above 0 proves it; so does your own row
 * in the levels view (`loadLevel`), asked only when the count is 0 and
 * nothing else has proved it this session.
 *
 * It reads through referralService#readReferralCount, which tells a failed
 * read (null) from a 0, rather than useLeveling().referrals (data-map §3.6),
 * whose read turns any error into 0: a failed read here is `failed`, the
 * state is 'unknown' whatever else has proved the AppView, and the page
 * hedges and offers to count again instead of printing "nobody".
 *
 * Returns `{ count, loading, failed, state, online, refresh, settled }`;
 * `state` is the AppView's ('dark' | 'unknown' | 'live'), for
 * utils/referrals.js#countWords; `settled` counts the reads that came back,
 * so a Count again can tell when its own has.
 */
export function useReferralStats() {
  const { session } = useAuth()
  const did = session?.did || null
  const av = useFriendsAppView()
  const { online } = useSync()
  const [count, setCount] = useState(0)
  const [failed, setFailed] = useState(false)
  const [loading, setLoading] = useState(av.configured)
  const [run, setRun] = useState(0)
  const [settled, setSettled] = useState(0)

  useEffect(() => {
    if (!av.configured || !did) {
      setLoading(false)
      return undefined
    }
    if (online === false) {
      setLoading(false)
      return undefined
    }
    let alive = true
    setLoading(true)
    readReferralCount(did).then(async (n) => {
      if (!alive) return
      if (n == null) {
        // Couldn't ask (an error answer, a dropped connection): unknown, never 0.
        setFailed(true)
        setLoading(false)
        setSettled((k) => k + 1)
        return
      }
      const c = n
      setFailed(false)
      setCount(c)
      if (c > 0) markAppViewLive()
      else if (!av.live) {
        // A 0 is only "nobody" once the AppView is known to answer.
        const row = await loadLevel(did).catch(() => null)
        if (alive && row) markAppViewLive()
      }
      if (!alive) return
      setLoading(false)
      setSettled((k) => k + 1)
    })
    return () => {
      alive = false
    }
    // av.live only decides whether to ask for proof; it must not re-read.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [av.configured, did, online, run])

  const refresh = useCallback(() => setRun((n) => n + 1), [])
  const state = av.state !== 'dark' && failed ? 'unknown' : av.state
  return { count: failed ? 0 : count, loading, failed: av.state !== 'dark' && failed, state, online: online !== false, refresh, settled }
}

export default useReferralStats
