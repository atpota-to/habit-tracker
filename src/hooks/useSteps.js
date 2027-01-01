// useSteps(total, { step }): how many rows of a long list to draw now, so that
// asking for all of it draws what the screen can show and a little more, never
// a thousand rows at once.
//
//   const [drawn, last] = useSteps(rows.length)
//   rows.slice(0, drawn).map((r, i) => <Row key={r.uri} ref={i === drawn - 1 ? last : undefined} … />)
//
// `step` rows at first, and as many again each time the last one drawn comes
// within AHEAD of the screen. Rows are only ever added after the last, so
// nothing on the page moves and nothing focused goes.
import { useCallback, useRef, useState } from 'react'

const AHEAD = '1500px 0px' // about two phone screens

export function useSteps(total, { step = 60 } = {}) {
  const [drawn, setDrawn] = useState(step)
  const watch = useRef(null)
  // Given to whichever row is the last: after a step, and after one added above
  // has moved another into its place. One in reach already asks for the next.
  const last = useCallback(
    (row) => {
      watch.current?.disconnect()
      watch.current = row && new IntersectionObserver((seen) => seen.some((e) => e.isIntersecting) && setDrawn((n) => n + step), { rootMargin: AHEAD })
      watch.current?.observe(row)
    },
    [step],
  )
  return [Math.min(drawn, total), drawn < total ? last : null]
}

export default useSteps
