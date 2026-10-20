// useLoadRetry(key, shown, { retry, target }): Try again on a screen's own
// card for a failed load ("Your trackers didn’t load": the store's first
// load failed with nothing on this device; or a read the screen needs didn't
// come back), for Home, the check-in, its summary, the check-ins and the log
// sheet.
//
//   const again = useLoadRetry('home', failed)
//   <Empty live key={again.attempt} action={
//     <Button ref={again.ref} busy={again.busy} busyLabel="Loading" onClick={again.retry}>Try again</Button>} />
//
// - While the card is up, and while its read runs again, the app's own toast
//   for the failed load stands aside (state/loadErrorStore.js), so the card
//   says it once: give its Empty `live`. `attempt` counts the retries that
//   came back; keyed by it, the card says it again when one fails again.
// - `retry` reads again (the store's refresh, or `retry`); `busy` while it
//   does, and while the store's own load runs again after a failed first
//   load (its `retrying`: Try again pressed elsewhere, or the reconnect and
//   foreground resyncs), so the card keeps its button and the button keeps
//   focus.
// - Focus after it (spec §8): a read that lands takes the card away, and
//   focus goes to `target()` (default <main>) rather than falling to <body>;
//   one that fails again leaves it on Try again.
import { useCallback, useEffect, useRef, useState } from 'react'
import { refresh, useTrackers } from '../state/trackerStore.js'
import { useLoadErrorCard } from '../state/loadErrorStore.js'

const main = () => document.getElementById('main')
// Focus with nowhere to be: the button it was on went with the card.
const lost = () => {
  const at = document.activeElement
  return !at || at === document.body || at.id === 'main'
}

export function useLoadRetry(key, shown, { retry = refresh, target = main } = {}) {
  const ref = useRef(null)
  const [pressing, setPressing] = useState(false)
  const [attempt, setAttempt] = useState(0)
  const pressed = useRef(false)
  const { retrying } = useTrackers()
  const busy = pressing || retrying
  useLoadErrorCard(!!shown || busy)

  const press = useCallback(() => {
    pressed.current = true
    setPressing(true)
    Promise.resolve()
      .then(() => retry())
      .catch(() => {})
      .finally(() => {
        setPressing(false)
        setAttempt((n) => n + 1)
      })
  }, [retry])

  useEffect(() => {
    if (!pressed.current) return undefined
    const settle = () => {
      pressed.current = false
    }
    // The card went (the read landed, or the screen moved on).
    if (!shown) {
      settle()
      if (lost()) target()?.focus({ preventScroll: true })
      return undefined
    }
    if (busy) return undefined
    // Back with the card still up: it failed again (Try again, remounted by
    // `attempt`), or the screen is about to draw what landed, so the press
    // is kept a moment longer for that.
    if (lost()) ref.current?.focus({ preventScroll: true })
    const t = setTimeout(settle, 1000)
    return () => clearTimeout(t)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [busy, shown, attempt])

  return { ref, busy, attempt, retry: press }
}

export default useLoadRetry
