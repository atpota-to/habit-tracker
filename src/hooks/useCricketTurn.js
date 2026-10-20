import { useCallback, useEffect, useState } from 'react'
import { cricketState } from '../utils/cricket.js'

/**
 * useCricketTurn(session) → the turn in progress on a Cricket scorecard.
 *
 *   state            `cricketState(session)`: both sides' committed marks and points
 *   thrower          'mine' | 'opp', who is throwing; setThrower(side)
 *   pending          `{ [targetKey]: marks this turn }`; pendingCount
 *   bump(key)        one more mark on a target this turn
 *   clear()          drop the turn in progress
 *   commit(onCommit) score the turn: `onCommit(thrower, fieldValues)` with
 *                    `fieldValues = [{ key, value }]`; when it does not return
 *                    `{ ok: false }` the turn clears and the darts change hands
 *
 * The session resets the turn when it changes match. Salvaged from the
 * legacy `components/CricketGrid.jsx`.
 *
 * @param {object|null} session  the match entry
 * @param {{ busy?: boolean }} [opts]  no marks are added while a write runs
 */
export function useCricketTurn(session, { busy = false } = {}) {
  const [thrower, setThrower] = useState('mine')
  const [pending, setPending] = useState({})
  const rkey = session?.rkey || null

  useEffect(() => {
    setThrower('mine')
    setPending({})
  }, [rkey])

  const pendingCount = Object.values(pending).reduce((a, b) => a + b, 0)

  const bump = useCallback(
    (key) => {
      if (busy) return
      setPending((p) => ({ ...p, [key]: (p[key] || 0) + 1 }))
    },
    [busy],
  )

  const clear = useCallback(() => setPending({}), [])

  const commit = useCallback(
    async (onCommit) => {
      if (busy || !pendingCount || !onCommit) return null
      const fieldValues = Object.entries(pending)
        .filter(([, n]) => n > 0)
        .map(([key, value]) => ({ key, value }))
      const res = await onCommit(thrower, fieldValues)
      if (res?.ok !== false) {
        setPending({})
        setThrower((t) => (t === 'mine' ? 'opp' : 'mine'))
      }
      return res
    },
    [busy, pending, pendingCount, thrower],
  )

  return { state: cricketState(session), thrower, setThrower, pending, pendingCount, bump, clear, commit }
}

export default useCricketTurn
