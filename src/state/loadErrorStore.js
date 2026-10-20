// Who says that the first load failed (the store's status 'error': nothing on
// this device to show). App-wide it is a toast (app/effects/LoadErrorPrompt),
// so no screen is left looking empty with no word why. A screen that draws
// its own card for it ("Your trackers didn't load", with Try again) says so
// while the card is up, and the toast stands aside: one fact, one place.
//
//   useLoadErrorCard(failed)    in the screen, while its card shows
//   useLoadErrorCardShown()     LoadErrorPrompt: is a screen saying it?
//
// The card then announces itself (Empty `live`), since the toast doesn't.
import { useEffect, useSyncExternalStore } from 'react'

let cards = 0
const listeners = new Set()

function emit() {
  listeners.forEach((l) => l())
}
function subscribe(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}
const shown = () => cards > 0

/** A screen's own load-error card is up while `active` holds (counted, so two screens can't confuse it). */
export function useLoadErrorCard(active = true) {
  useEffect(() => {
    if (!active) return undefined
    cards += 1
    emit()
    return () => {
      cards = Math.max(0, cards - 1)
      emit()
    }
  }, [active])
}

/** Is any screen drawing its own load-error card now? */
export function useLoadErrorCardShown() {
  return useSyncExternalStore(subscribe, shown, shown)
}
