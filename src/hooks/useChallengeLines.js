// useChallengeLines(challenge, board, { myDid, joined, tracker, now }): the
// members a challenge's lines draw (D-51, "How it's going"), with each
// one's days, for utils/challengeLines.js:
//
//   - a group's challenge: the board's own rows, whose days came with the
//     field its members' repos were read into (hooks/useSpaceLeaderboard);
//   - a public challenge with a board: you from this device, the leaders
//     from the index (services/challengeService.js#loadChallengeDays), only
//     the people the board already shows, so the two agree on who counts;
//   - no board (the index dark, or a goal it doesn't measure): you alone,
//     from this device, against the pace.
//
//   const { measure, members, more, loading, failed, retry } = useChallengeLines(…)
//   measure: 'total' | 'run' | 'periods' | null (nothing to draw)
//   members: [{ id, name, you, current, days }] in the board's order; `days`
//     null for someone whose days couldn't be read (never a line at zero)
//   more: the people on the board with no line (past LINES_MAX)
//   failed: the index didn't answer for the others' days; `retry()` asks again
//
// A failed read is never read as none: the others are left out and said to
// be, and your own line still draws. Never throws.
import { useCallback, useEffect, useMemo, useState } from 'react'
import { loadChallengeDays } from '../services/challengeService.js'
import { spaceOf, useTrackers } from '../state/trackerStore.js'
import { indexDays, linesMeasure, linesMembers, memberDays } from '../utils/challengeLines.js'
import { dayOf, phaseOf } from '../utils/groups.js'
import { useOnline } from '../state/syncStore.js'

const IDLE = { key: '', by: null, loading: false, failed: false }

export function useChallengeLines(challenge, board, { myDid = null, joined = false, tracker = null, now = new Date() } = {}) {
  const store = useTrackers()
  const v = challenge?.value || null
  const uri = challenge?.uri || null
  const space = challenge ? spaceOf(challenge) : null
  const own = linesMeasure(v, { space: true })
  const measure = !v ? null : space ? own : board?.kind === 'public' ? linesMeasure(v) : joined ? linesMeasure(v) || own : null
  const started = !!v && phaseOf(v, now) !== 'upcoming'
  const entries = tracker ? store.entriesByTracker?.[tracker.uri] : null

  const { shown, more } = useMemo(() => linesMembers(board?.ranked || [], { of: board?.of || 0 }), [board?.ranked, board?.of])
  const others = useMemo(() => (board?.kind === 'public' && measure && started ? shown.filter((r) => !r.you && r.did).map((r) => r.did) : []), [board?.kind, measure, started, shown])
  const key = uri && others.length ? `${uri} ${others.join(' ')}` : ''

  const [state, setState] = useState(IDLE)
  const [nonce, setNonce] = useState(0)
  const retry = useCallback(() => setNonce((n) => n + 1), [])
  // Back online after a read that failed: read it again.
  const online = useOnline()
  useEffect(() => {
    if (online !== false && state.failed) retry()
    // Only the change back to online asks again.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [online])

  useEffect(() => {
    if (!key) {
      setState(IDLE)
      return undefined
    }
    let alive = true
    setState((s) => (s.key === key ? { ...s, loading: true } : { key, by: null, loading: true, failed: false }))
    ;(async () => {
      const res = await loadChallengeDays(uri, others, { start: dayOf(v?.startDate) || null, end: dayOf(v?.endDate) || null, fields: v?.substrate === 'dataset' && measure === 'total' && v.goal?.basis === 'field' })
      if (!alive) return
      // Cut short (more entries than one read takes): no line is better than one that stops early.
      if (!res.answered || res.cut) setState({ key, by: null, loading: false, failed: true })
      else setState({ key, by: indexDays(v, res.rows), loading: false, failed: false })
    })()
    return () => {
      alive = false
    }
    // The window and the measure never change after create; `key` names who is read.
  }, [key, nonce]) // eslint-disable-line react-hooks/exhaustive-deps

  const mine = useMemo(
    () => (joined && tracker && measure && entries ? memberDays(v, tracker, entries, measure) : null),
    // The entries list is replaced on every change (the store never edits in place).
    [joined, tracker, measure, entries, v],
  )

  const members = useMemo(() => {
    if (!measure || !started) return []
    if (space) return shown.map((r) => ({ id: r.id, name: r.name, you: !!r.you, current: r.current, days: r.days || null }))
    if (board?.kind === 'public') {
      const by = state.key === key ? state.by : null
      return shown.map((r) => ({ id: r.id, name: r.name, you: !!r.you, current: r.current, days: r.you ? mine : by ? by.get(r.did) || new Map() : null }))
    }
    return joined && mine && myDid ? [{ id: myDid, name: 'You', you: true, current: board?.status?.current ?? null, days: mine }] : []
  }, [measure, started, space, shown, board?.kind, board?.status, state, key, mine, joined, myDid])

  const reading = !!key && (state.key !== key || state.loading)
  return { measure: started ? measure : null, members, more, loading: reading || (!!space && !!board?.loading && !shown.length), failed: !!key && state.key === key && state.failed, retry }
}

export default useChallengeLines
