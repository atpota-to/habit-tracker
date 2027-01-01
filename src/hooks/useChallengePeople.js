// useChallengePeople(challenge): how many people are in a public challenge,
// from the AppView (AV): an exact count of its participant records
// (services/challengeService.js#countChallengePeople, which owns the dark
// state; a challenge's page begins it with its record), the figure D14's head prints ("Public challenge · 214 people")
// before anyone has logged inside the window, when the board (sql/036 counts
// only people with entries in it) is still empty.
//
//   const { count, answered, failed, retry } = useChallengePeople(challenge, { enabled })
//   count: a number once the AppView answered, else null
//   answered: the AppView is up and answered this read. A configured
//             AppView answers 0 until the consumer runs (data-map §3.1), so
//             a 0 means nobody only once hooks/useFriendsAppView is live (a
//             count above 0 makes it so)
//   failed: it is set up but the read didn't come back; `retry()` reads it
//           again, and so does the device coming back online
//
// A challenge in a space never reaches the AppView (it is off the firehose):
// null, as while the AppView is dark. Never throws.
import { useCallback, useEffect, useState } from 'react'
import { challengeReadsConfigured, countChallengePeople, peopleKey } from '../services/challengeService.js'
import { pickUp } from '../utils/headStart.js'
import { isSpaceUri } from '../utils/spaceUri.js'
import { useOnline } from '../state/syncStore.js'
import { markAppViewLive } from './useFriendsAppView.js'

export function useChallengePeople(challenge, { enabled = true } = {}) {
  const uri = challenge?.uri || null
  const on = !!(enabled && uri && challengeReadsConfigured() && !isSpaceUri(uri))
  const [state, setState] = useState({ uri: null, count: null, answered: false, failed: false })
  const [nonce, setNonce] = useState(0)
  const retry = useCallback(() => setNonce((n) => n + 1), [])
  const held = on && state.uri === uri
  // Back online after a read that failed: read it again.
  const online = useOnline()
  useEffect(() => {
    if (online !== false && held && state.failed) retry()
    // Only the change back to online asks again.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [online])

  useEffect(() => {
    if (!on) return undefined
    let alive = true
    const read = () => countChallengePeople(uri)
    ;(nonce ? read() : pickUp(peopleKey(uri), read)).then((res) => {
      if (res.count > 0) markAppViewLive()
      if (alive) setState({ uri, count: res.count, answered: res.answered, failed: res.failed })
    })
    return () => {
      alive = false
    }
  }, [on, uri, nonce])

  return { count: held ? state.count : null, answered: held && state.answered, failed: held && state.failed, retry }
}

export default useChallengePeople
