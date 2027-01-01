import { useEffect, useState } from 'react'

// useMinute() → a Date that changes once a minute.
//
// For a screen that prints "now" (a playhead, "Now 14:32", "due in 3 hours")
// and needs no second hand: one interval per mounted caller, and one timer
// for the turn of the day, so what says "today" turns at midnight rather than
// up to a minute after it (a row's button reads the clock itself when it is
// drawn: the two would stand a day apart until the next minute).
// Salvaged from the legacy `components/profile/useMinute.js`.
export function useMinute() {
  const [now, setNow] = useState(() => new Date())
  useEffect(() => {
    const tick = () => setNow(new Date())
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
    return () => {
      clearInterval(id)
      clearTimeout(day)
    }
  }, [])
  return now
}

export default useMinute
