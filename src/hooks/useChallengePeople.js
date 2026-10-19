// useChallengePeople(challenge): how many people are in a public challenge,
// from the AppView (AV): an exact count of its participant records
// (`trackerapp_challenge_participant_records`), the figure D14's head
// prints ("Public challenge · 214 people") before anyone has logged inside
// the window, when the board (sql/022 counts only people with entries in it)
// is still empty.
//
//   const { count, answered } = useChallengePeople(challenge, { enabled })
//   count: a number once the AppView answered, else null
//   answered: the AppView is up and answered this read (so an empty board
//             means nobody has logged yet, not that standings are offline)
//
// A challenge in a space never reaches the AppView (it is off the firehose):
// null, as while the AppView is dark. Never throws.
import { useEffect, useState } from 'react'
import { supabase } from '../services/supabase.js'
import { isSpaceUri } from '../utils/spaceUri.js'

const PARTICIPANTS = 'trackerapp_challenge_participant_records'

export function useChallengePeople(challenge, { enabled = true } = {}) {
  const uri = challenge?.uri || null
  const on = !!(enabled && uri && supabase && !isSpaceUri(uri))
  const [state, setState] = useState({ uri: null, count: null })

  useEffect(() => {
    if (!on) return undefined
    let alive = true
    ;(async () => {
      try {
        const res = await supabase.from(PARTICIPANTS).select('challenge_uri', { count: 'exact', head: true }).eq('challenge_uri', uri)
        if (!alive || res?.error) return
        const n = Number(res?.count)
        if (Number.isFinite(n)) setState({ uri, count: Math.max(0, Math.trunc(n)) })
      } catch {
        // No count: the head reads without one.
      }
    })()
    return () => {
      alive = false
    }
  }, [on, uri])

  const held = on && state.uri === uri
  return { count: held ? state.count : null, answered: held }
}

export default useChallengePeople
