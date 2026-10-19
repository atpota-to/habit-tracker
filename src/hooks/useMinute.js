import { useEffect, useState } from 'react'

// useMinute() → a Date that changes once a minute.
//
// For a screen that prints "now" (a playhead, "Now 14:32", "due in 3 hours")
// and needs no second hand: one interval per mounted caller, nothing else.
// Salvaged from the legacy `components/profile/useMinute.js`.
export function useMinute() {
  const [now, setNow] = useState(() => new Date())
  useEffect(() => {
    const id = setInterval(() => setNow(new Date()), 60_000)
    return () => clearInterval(id)
  }, [])
  return now
}

export default useMinute
