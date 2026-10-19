import { useCallback, useRef, useState } from 'react'
import {
  addGameRound,
  deleteGameRound,
  deleteGameSession,
  editGameRound,
  endGameSession,
  entriesFor,
  restoreEntry,
  startGameSession,
  useTrackers,
} from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { liveMatchRkey, RESULT_WORD } from '../utils/game.js'
import { matchTotals, restoreRoundOps } from '../utils/gameScorecard.js'

/**
 * useGameMatch(tracker) → a game tracker's matches and the writes a
 * scorecard makes (P6.6; data-map §2.11), each offline first through the
 * store, one at a time (`busy`):
 *
 *   entries          the tracker's matches (the store's entries)
 *   live             the match in play (utils/game.js#liveMatchRkey), or null
 *   busy             a write is running
 *   start(opponent)  start a match → { ok, rkey }
 *   addRound(session, round)              append a round
 *   editRound(session, index, round)      change one round in place
 *   deleteRound(session, index)           delete a round, with Undo
 *   end(session, result?)                 end it (result: the one picked by
 *                                         hand; else derived from the scores
 *                                         when the tracker says so), saying
 *                                         how it ended
 *   discard(session)                      delete a match, with Undo
 *
 * `session` is any match entry (the live one, or a finished one being
 * corrected): the store reads the current record by its rkey.
 */
export function useGameMatch(tracker) {
  const { entriesByTracker } = useTrackers()
  const entries = (tracker && entriesByTracker[tracker.uri]) || []
  const rkey = liveMatchRkey(entries)
  const live = rkey ? entries.find((e) => e.rkey === rkey) || null : null
  const [busy, setBusy] = useState(false)
  const busyRef = useRef(false)

  const run = useCallback(async (fn) => {
    if (busyRef.current) return { ok: false }
    busyRef.current = true
    setBusy(true)
    try {
      return (await fn()) || { ok: true }
    } finally {
      busyRef.current = false
      setBusy(false)
    }
  }, [])

  const current = useCallback((session) => entriesFor(tracker?.uri).find((e) => e.rkey === session?.rkey) || null, [tracker])

  const start = useCallback((opponent) => run(() => startGameSession(tracker, { opponent })), [run, tracker])
  const addRound = useCallback((session, round) => run(() => addGameRound(tracker, session, round)), [run, tracker])
  const editRound = useCallback((session, index, round) => run(() => editGameRound(tracker, session, index, round)), [run, tracker])

  const deleteRound = useCallback(
    (session, index) =>
      run(async () => {
        const before = current(session)
        const removed = [...(before?.value?.rounds || [])].sort((a, b) => (a?.index ?? 0) - (b?.index ?? 0))[index]
        const res = await deleteGameRound(tracker, session, index)
        if (res?.ok && removed) {
          pushToast(`Round ${index + 1} deleted`, 'info', 6000, {
            label: 'Undo',
            onAction: async () => {
              const now = current(session)
              if (!now) return
              for (const op of restoreRoundOps(now.value?.rounds || [], removed, index)) {
                if (op.op === 'edit') await editGameRound(tracker, now, op.index, op.round)
                else await addGameRound(tracker, now, op.round)
              }
            },
          })
        }
        return res
      }),
    [run, tracker, current],
  )

  const end = useCallback(
    (session, result) =>
      run(async () => {
        const res = await endGameSession(tracker, session, { result: result || undefined })
        if (res?.ok) {
          const done = current(session)
          // "Won 112 to 98 against Sam", "Match over, 72", "Match over".
          const score = matchTotals(tracker, done).line
          const opp = String(done?.value?.opponent || '').trim()
          const how = done?.value?.result ? RESULT_WORD[done.value.result] : `Match over${score ? ',' : ''}`
          pushToast([how, score, opp && done?.value?.result ? `against ${opp}` : ''].filter(Boolean).join(' '), 'success', 3500)
        }
        return res
      }),
    [run, tracker, current],
  )

  const discard = useCallback(
    (session) =>
      run(async () => {
        const kept = current(session)
        if (!kept) return { ok: false }
        await deleteGameSession(tracker, kept)
        pushToast('Match discarded', 'info', 6000, { label: 'Undo', onAction: () => restoreEntry(tracker, kept) })
        return { ok: true }
      }),
    [run, tracker, current],
  )

  return { entries, live, busy, start, addRound, editRound, deleteRound, end, discard }
}

export default useGameMatch
