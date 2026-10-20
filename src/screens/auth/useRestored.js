// useRestored(fn): run `fn` when the browser restores this page from the
// back/forward cache (pageshow with `persisted`), as Safari does after Back
// from the account host's OAuth page. React state survives the restore, so
// a page that locked itself while the redirect started ("Taking you to your
// account") uses it to unlock. The latest `fn` runs.
import { useEffect, useRef } from 'react'

export function useRestored(fn) {
  const ref = useRef(fn)
  ref.current = fn
  useEffect(() => {
    if (typeof window === 'undefined') return undefined
    const onShow = (e) => {
      if (e.persisted) ref.current?.()
    }
    window.addEventListener('pageshow', onShow)
    return () => window.removeEventListener('pageshow', onShow)
  }, [])
}

export default useRestored
