// useLandingPlay(model): the landing's sample week as a visitor presses it
// (screens/landing/Landing.jsx over utils/landingPlay.js).
//
//   const { tiles, challenge, press, said } = useLandingPlay(landingModel(now))
//
//   tiles      [{ tracker, model, press, clock }], the board's tiles as pressed
//   challenge  the standings, tonight's run counted once it is logged
//   press(key) one press on a tile (its `press.key`)
//   said       { n, words }: what the last press changed, for a polite status
//              (`n` counts the presses, so the same words are said again)
//
// The presses live here and nowhere else: nothing is saved, nobody is signed
// in, and a reload starts the evening again. The one thing that moves by
// itself is the reading clock, which is running when the page opens and
// ticks once a second until it is stopped.
import { useCallback, useEffect, useMemo, useState } from 'react'
import { playedLanding, pressLanding, startPlay } from '../utils/landingPlay.js'

export function useLandingPlay(model) {
  const [play, setPlay] = useState(() => startPlay(Date.now()))
  const [nowMs, setNowMs] = useState(() => Date.now())
  const [said, setSaid] = useState({ n: 0, words: '' })
  const running = play.clock.since != null

  useEffect(() => {
    if (!running) return undefined
    const id = setInterval(() => setNowMs(Date.now()), 1000)
    return () => clearInterval(id)
  }, [running])

  const press = useCallback(
    (key) => {
      const at = Date.now()
      const next = pressLanding(model, play, key, at)
      if (next.play === play) return
      setNowMs(at)
      setPlay(next.play)
      setSaid((s) => ({ n: s.n + 1, words: next.said }))
    },
    [model, play],
  )

  const board = useMemo(() => playedLanding(model, play, nowMs), [model, play, nowMs])
  return { tiles: board.tiles, challenge: board.challenge, press, said }
}

export default useLandingPlay
