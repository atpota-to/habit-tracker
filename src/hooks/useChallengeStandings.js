// useChallengeStandings(challenge): a public challenge's cross-user standings
// from the AppView (AV), for D13. The consumer indexes every participant
// record and entry, and `trackerapp_challenge_leaderboard` (sql/020) sums
// each participant's entries inside the window (number and list
// challenges; a streak reads the days logged). Names come from Bluesky.
//
//   const { rows, configured, loading } = useChallengeStandings(challenge, { enabled })
//   rows: [{ did, handle, name, current }]   current is a real number (km, days, entries)
//
// Until the consumer is deployed every table is empty, so `rows` is [] and the
// screen shows your own standing with an honest note. A challenge in a space
// never reaches the AppView (it is off the firehose): pass `enabled: false`
// and use hooks/useSpaceLeaderboard instead. Never throws.
import { useEffect, useState } from 'react'
import { supabase } from '../services/supabase.js'
import { getProfiles } from '../services/bskyService.js'
import { fromStored } from '../utils/scale.js'
import { isSpaceUri } from '../utils/spaceUri.js'

const VIEW = 'trackerapp_challenge_leaderboard'
const LIMIT = 200

/** One leaderboard row → a real-valued figure, by what the challenge ranks. */
export function standingValue(row, v) {
  if (!row) return null
  if (v?.goal?.type === 'streak' || row.rank_by === 'days_logged') return Number(row.days_logged) || 0
  const total = Number(row.total) || 0
  if (v?.substrate === 'number') return fromStored(total, Math.max(0, Math.min(6, Number(v?.template?.scale) || 0)))
  return total
}

export function useChallengeStandings(challenge, { enabled = true } = {}) {
  const uri = challenge?.uri || null
  const v = challenge?.value || null
  const on = !!(enabled && uri && supabase && !isSpaceUri(uri) && (v?.substrate === 'number' || v?.substrate === 'list'))
  const [state, setState] = useState({ rows: [], loading: on })

  useEffect(() => {
    if (!on) {
      setState({ rows: [], loading: false })
      return undefined
    }
    let alive = true
    setState((s) => ({ ...s, loading: true }))
    ;(async () => {
      try {
        const { data, error } = await supabase.from(VIEW).select('participant_did,participant_handle,total,days_logged,rank_by').eq('challenge_uri', uri).limit(LIMIT)
        if (!alive) return
        if (error || !Array.isArray(data)) {
          setState({ rows: [], loading: false })
          return
        }
        const profiles = await getProfiles(data.map((r) => r.participant_did))
        if (!alive) return
        const rows = data.map((r) => {
          const p = profiles.get(r.participant_did) || {}
          const handle = p.handle || r.participant_handle || ''
          return { did: r.participant_did, handle, name: p.displayName || handle || 'Someone', current: standingValue(r, v) }
        })
        setState({ rows, loading: false })
      } catch {
        if (alive) setState({ rows: [], loading: false })
      }
    })()
    return () => {
      alive = false
    }
    // The figures depend on the substrate, goal and scale, which never change after create.
  }, [on, uri]) // eslint-disable-line react-hooks/exhaustive-deps

  return { rows: state.rows, loading: state.loading, configured: !!supabase }
}

export default useChallengeStandings
