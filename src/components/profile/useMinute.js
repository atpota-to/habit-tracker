import { useEffect, useState } from 'react'

// The clock the profile screens draw their playhead and "Now 14:32" from.
//
// MULTITRACK §A.5: the playhead does not animate — it re-renders once a
// minute. One interval per mounted profile, nothing else.
export function useMinute() {
  const [now, setNow] = useState(() => new Date())
  useEffect(() => {
    const id = setInterval(() => setNow(new Date()), 60_000)
    return () => clearInterval(id)
  }, [])
  return now
}

export default useMinute
