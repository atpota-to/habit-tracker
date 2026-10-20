// useChallengePeople(challenge): how many people are in a public challenge,
// from the AppView (AV): an exact count of its participant records
// (services/challengeService.js#countChallengePeople, which owns the dark
// state), the figure D14's head prints ("Public challenge · 214 people")
// before anyone has logged inside the window, when the board (sql/022 counts
// only people with entries in it) is still empty.
//
//   const { count, answered, failed } = useChallengePeople(challenge, { enabled })
//   count: a number once the AppView answered, else null
//   answered: the AppView is up and answered this read. A configured
//             AppView answers 0 until the consumer runs (data-map §3.1), so
//             a 0 means nobody only once hooks/useFriendsAppView is live (a
//             count above 0 makes it so)
//   failed: it is set up but the read didn't come back
//
// A challenge in a space never reaches the AppView (it is off the firehose):
// null, as while the AppView is dark. Never throws.
import { useEffect, useState } from 'react'
import { challengeReadsConfigured, countChallengePeople } from '../services/challengeService.js'
import { isSpaceUri } from '../utils/spaceUri.js'
import { markAppViewLive } from './useFriendsAppView.js'

export function useChallengePeople(challenge, { enabled = true } = {}) {
  const uri = challenge?.uri || null
  const on = !!(enabled && uri && challengeReadsConfigured() && !isSpaceUri(uri))
  const [state, setState] = useState({ uri: null, count: null, answered: false, failed: false })

  useEffect(() => {
    if (!on) return undefined
    let alive = true
    countChallengePeople(uri).then((res) => {
      if (res.count > 0) markAppViewLive()
      if (alive) setState({ uri, count: res.count, answered: res.answered, failed: res.failed })
    })
    return () => {
      alive = false
    }
  }, [on, uri])

  const held = on && state.uri === uri
  return { count: held ? state.count : null, answered: held && state.answered, failed: held && state.failed }
}

export default useChallengePeople
