// useJustDone: true from the moment a one-tap action turns done (pressed goes
// from false to true) until its little "done" animation ends, so a row or a
// tile marks the change once (spec §3.5). A row that draws already done, a
// reload, or an undo never animates. Returns [justDone, onAnimationEnd]: put
// the handler on the element that carries data-just-done; it clears on that
// element's own animation, not one bubbling up from inside it.
import { useCallback, useRef, useState } from 'react'
import useIsoLayoutEffect from './useIsoLayoutEffect.js'

export default function useJustDone(done) {
  const was = useRef(!!done)
  const [just, setJust] = useState(false)
  // Before paint, so the done look and its animation start on the same frame.
  useIsoLayoutEffect(() => {
    if (done && !was.current) setJust(true)
    else if (!done) setJust(false)
    was.current = !!done
  }, [done])
  const onAnimationEnd = useCallback((e) => {
    if (e.target === e.currentTarget) setJust(false)
  }, [])
  return [just, onAnimationEnd]
}
