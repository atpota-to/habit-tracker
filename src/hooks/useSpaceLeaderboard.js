import { useState, useEffect } from 'react'
import { useAuth } from './useAuth.js'
import { loadSpaceChallengeField } from '../services/spaceService.js'
import { challengeProgressFor, rankParticipants } from '../utils/challenge.js'
import { substrateOf } from '../constants/kinds.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { spaceOf } from '../state/trackerStore.js'

/**
 * The live standings for a challenge held in a group space.
 *
 * This is the one leaderboard in the app that works TODAY, because it doesn't
 * need the Jetstream consumer: permissioned repos never reach the firehose, so
 * there's nothing for an AppView to index and the field has to be assembled
 * from each member's repo. The backend does that (it holds the space
 * credential) and the scoring happens here, with the same pure function that
 * derives your own progress.
 *
 * Returns { rows, loading, partial, error }. `partial` means at least one
 * member's host didn't answer — the board is incomplete and must say so rather
 * than present a short list as the final word.
 */
export function useSpaceLeaderboard(challenge) {
  const { oauthClient } = useAuth()
  const space = spaceOf(challenge)
  const substrate = challenge?.value?.substrate
  const uri = challenge?.uri

  const [state, setState] = useState({ rows: [], loading: false, partial: false, error: null })

  useEffect(() => {
    if (!space || !uri || !oauthClient?.readSpace) {
      setState({ rows: [], loading: false, partial: false, error: null })
      return
    }
    let alive = true
    setState((s) => ({ ...s, loading: true, error: null }))

    loadSpaceChallengeField(oauthClient, space, substrate)
      .then((field) => {
        if (!alive) return
        const byUri = new Map(field.trackers.map((t) => [t.uri, { ...t, substrate }]))
        const rows = field.participants
          .filter((p) => p.value?.challenge === uri)
          .map((p) => {
            const tracker = byUri.get(p.value?.tracker)
            return {
              did: p.did,
              displayName: p.value?.displayName || null,
              trackerUri: p.value?.tracker || null,
              status: tracker
                ? challengeProgressFor(challenge.value, tracker, field.entriesByTracker[tracker.uri] || [], {
                    substrateOf,
                    deriveGoalStatus,
                  })
                : null,
            }
          })
        setState({ rows: rankParticipants(rows), loading: false, partial: field.partial, error: null })
      })
      .catch((e) => {
        if (alive) setState({ rows: [], loading: false, partial: false, error: e.message })
      })

    return () => {
      alive = false
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [space, uri, substrate, oauthClient])

  return state
}
