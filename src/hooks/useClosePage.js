// useClosePage(fallback) — how a page leaves.
//
//   const close = useClosePage('/')
//   <PageFrame title="Notifications" back="You" onClose={close}>…</PageFrame>
//
// Back when the app pushed this page (React Router gives the first entry of
// a session the key 'default'; an in-app push has its own key), else REPLACE
// with the fallback, so a page opened cold from a shared link still has a way
// into the app rather than out of it. Either way the page slides out the way
// it came (docs/multitrack.md §A.5): the direction hint is set before the
// router moves.
//
// The returned function is stable, so it can sit in a memoized chrome spec.

import { useCallback, useRef } from 'react'
import { useLocation, useNavigate } from 'react-router-dom'
import { setNextNav } from '../utils/navDirection.js'

export function useClosePage(fallback = '/') {
  const navigate = useNavigate()
  const location = useLocation()
  const ref = useRef(null)
  ref.current = { navigate, key: location.key, fallback }
  return useCallback(() => {
    const r = ref.current
    setNextNav('pop')
    if (r.key !== 'default') r.navigate(-1)
    else r.navigate(r.fallback, { replace: true, viewTransition: true })
  }, [])
}

export default useClosePage
