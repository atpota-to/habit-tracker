import { useEffect, useState } from 'react'

// useMinute() → a Date that changes once a minute.
//
// For a screen that prints "now" (a playhead, "Now 2:32 PM", "due in 3 hours")
// and needs no second hand: one interval per mounted caller, and one timer
// for the turn of the day, so what says "today" turns at midnight rather than
// up to a minute after it (a row's button reads the clock itself when it is
// drawn: the two would stand a day apart until the next minute).
//
// The clock is also read as the page is seen again, when it has moved on by a
// minute or the device is in another time zone: a screen keeps what it worked
// out from this Date until it changes, and no timer runs while a phone sleeps.
// Salvaged from the legacy `components/profile/useMinute.js`.

/** Hands `onTick` the Date at each of those moments (outside React, for scripts/check-home.mjs). Returns its end. */
export function watchMinute(onTick) {
  let read = new Date()
  let zone = read.getTimezoneOffset()
  const tick = () => {
    read = new Date()
    zone = read.getTimezoneOffset()
    onTick(read)
  }
  const id = setInterval(tick, 60_000)
  let day
  const atMidnight = () => {
    const t = new Date()
    day = setTimeout(() => {
      tick()
      atMidnight()
    }, new Date(t.getFullYear(), t.getMonth(), t.getDate() + 1) - t)
  }
  atMidnight()
  const onVisible = () => {
    if (document.visibilityState !== 'visible') return
    const t = new Date()
    if (Math.abs(t - read) < 60_000 && t.getTimezoneOffset() === zone) return
    tick()
    clearTimeout(day)
    atMidnight()
  }
  document.addEventListener('visibilitychange', onVisible)
  return () => {
    clearInterval(id)
    clearTimeout(day)
    document.removeEventListener('visibilitychange', onVisible)
  }
}

export function useMinute() {
  const [now, setNow] = useState(() => new Date())
  useEffect(() => watchMinute(setNow), [])
  return now
}

export default useMinute
