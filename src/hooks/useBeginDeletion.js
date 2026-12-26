// The two questions Delete account asks before it does anything
// (docs/design/account-deletion.md §4.1, §4.4), as the pages draw them.
//
//   useBeginDeletion({ did, client, billing, offline })  the confirmation:
//       { asking, busy, problem, ask, close, confirm }. `confirm` resolves
//       'begun' once the flag is stored; `problem` is what it says otherwise
//       ('offline' | 'server' | 'storage'). A page that has been left begins
//       nothing, whatever our server answers it then, and a press in the
//       sheet's first moment is the end of a double press on the button that
//       opened it: it answers nothing.
//   useStopQuestion(can)  [asking, setAsking] of "Stop deleting?": open only
//       while there is a Stop to press, and never again by itself.
import { useEffect, useRef, useState } from 'react'
import { beginDeletion } from '../services/accountDeletionService.js'
import { wasRead } from '../utils/accountDeletion.js'

export function useBeginDeletion({ did, client, billing = null, offline = false }) {
  const [asking, setAsking] = useState(false)
  const [busy, setBusy] = useState(false)
  const [problem, setProblem] = useState(null)
  const here = useRef(true)
  const cameUp = useRef(0)
  const at = useRef(false)
  useEffect(() => {
    here.current = true
    return () => {
      here.current = false
    }
  }, [])
  const ask = () => {
    cameUp.current = performance.now()
    setProblem(null)
    setAsking(true)
  }
  const close = () => {
    if (at.current) return
    setAsking(false)
    setProblem(null)
  }
  const confirm = async () => {
    if (at.current || !wasRead(performance.now(), cameUp.current)) return null
    if (offline) return setProblem('offline')
    at.current = true
    setBusy(true)
    setProblem(null)
    const said = await beginDeletion({ did, client, billing, still: () => here.current }).catch(() => 'server')
    at.current = false
    if (said === 'begun' || said === 'left') return said
    setBusy(false)
    setProblem(said)
    return said
  }
  return { asking, busy, problem, ask, close, confirm }
}

export function useStopQuestion(can) {
  const [asking, setAsking] = useState(false)
  useEffect(() => {
    if (!can) setAsking(false)
  }, [can])
  return [asking && can, setAsking]
}
