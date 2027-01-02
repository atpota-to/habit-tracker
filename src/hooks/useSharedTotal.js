// useSharedTotal(challenge, board, { now }): what everyone in a challenge has
// added up toward the one target they reach together (D-81 §14); null for any
// other challenge, which asks for nothing.
//
//   { figure, loading, failed, online, retry }
//   figure: utils/groups.js#sharedFigure, or null while it isn't known: being
//     read, a read that failed (`failed`: never said as 0), not online yet
//     (`online` false), or one that hasn't started
//
// `board` is hooks/useChallengeBoard's (none for one you aren't in, where no
// board is read). A group's is everyone's, so the total
// is its sum. A public one names only its leaders, so the index adds it up
// (sql/043) for everyone who logged for it, whoever you block among them, as the
// people count does: it names nobody, and it is the same for everyone. Your own
// part is put right from this device (`board.ahead`), so a log counts at once.
import { useCallback, useEffect, useState } from 'react'
import { challengeReadsConfigured, loadChallengeTotal } from '../services/challengeService.js'
import { spaceOf } from '../state/trackerStore.js'
import { useOnline } from '../state/syncStore.js'
import { boardFigure, hasShared, phaseOf, sharedFigure } from '../utils/groups.js'
import { markAppViewLive, useFriendsAppView } from './useFriendsAppView.js'

const NONE = { uri: null, total: null, answered: false, failed: false }
const NO_BOARD = { ranked: [], loading: false, error: null, status: null, ahead: 0 }

export function useSharedTotal(challenge, board = NO_BOARD, { now = new Date() } = {}) {
  const v = challenge?.value || null
  const uri = challenge?.uri || null
  const on = hasShared(v)
  const space = on && spaceOf(challenge)
  const started = phaseOf(v, now) !== 'upcoming'
  const asks = on && !space && started && challengeReadsConfigured()
  const [read, setRead] = useState(NONE)
  const [nonce, setNonce] = useState(0)
  const retry = useCallback(() => setNonce((n) => n + 1), [])
  const online = useOnline()
  const av = useFriendsAppView()
  const held = asks && read.uri === uri ? read : NONE
  const failed = held.failed
  // Back online after a read that failed: read it again.
  useEffect(() => {
    if (online !== false && failed) retry()
    // Only the change back to online asks again.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [online])

  useEffect(() => {
    if (!asks) return undefined
    let alive = true
    loadChallengeTotal(uri).then((res) => {
      if (res.total > 0) markAppViewLive()
      if (alive) setRead({ uri, ...res })
    })
    return () => {
      alive = false
    }
  }, [asks, uri, nonce])

  if (!on) return null
  const out = { figure: null, loading: false, failed: false, online: true, retry }
  if (!started) return out
  if (space) {
    if (board.error) return { ...out, failed: true, retry: board.retry }
    if (board.loading) return { ...out, loading: true }
    return { ...out, figure: sharedFigure(v, board.ranked.reduce((sum, r) => sum + (Number(r.current) || 0), 0)) }
  }
  // Your own part comes with the board: the total waits for it rather than move under you.
  if (asks && (held.uri == null || (held.answered && board.status && board.loading))) return { ...out, loading: true }
  if (failed) return { ...out, failed: true }
  // An index not yet seen answering proves nothing by being empty (data-map §3.1).
  if (!held.answered || (!held.total && !av.live)) return { ...out, online: false }
  return { ...out, figure: sharedFigure(v, boardFigure({ total: held.total }, v) + (board.ahead || 0)) }
}

export default useSharedTotal
