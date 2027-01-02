import { useEffect, useState } from 'react'

/**
 * useSettled(value, ms, { now }?) → the value once it has stood still for
 * `ms`: what is worked out from words as they are typed follows a pause
 * rather than every letter. `now` takes the value at once (a change that
 * wasn't typed).
 */
export function useSettled(value, ms, { now = false } = {}) {
  const [settled, setSettled] = useState(value)
  useEffect(() => {
    if (now) {
      setSettled(value)
      return undefined
    }
    const t = setTimeout(() => setSettled(value), ms)
    return () => clearTimeout(t)
  }, [value, ms, now])
  return now ? value : settled
}

export default useSettled
