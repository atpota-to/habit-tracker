// useRetryFocus(): a Try again whose button goes away when the read it asks
// for brings content back (the empty state gives way to a list). Wrap its
// handler: if that button then leaves the page with focus on nothing, focus
// moves to <main> (tabIndex -1, app/Screen.jsx), so a keyboard or screen
// reader carries on from the page instead of the top of the document (spec
// §8). A retry that fails again keeps the button, and its focus; once focus
// moves on, or after half a minute, nothing is watched.
//
//   const wrap = useRetryFocus()
//   <Button onClick={wrap(refresh)}>Try again</Button>
//
// The button's own component usually unmounts with it, so the watch is on
// the document, not an effect.
import { useCallback } from 'react'

function watch(el) {
  if (!el || el === document.body || typeof MutationObserver === 'undefined') return
  let timer = 0
  const onBlur = () => {
    // Focus moved on while the button is still there: the user carried on.
    if (el.isConnected) stop()
  }
  const obs = new MutationObserver(() => {
    if (el.isConnected) return
    stop()
    const at = document.activeElement
    if (!at || at === document.body) document.getElementById('main')?.focus({ preventScroll: true })
  })
  function stop() {
    obs.disconnect()
    el.removeEventListener('blur', onBlur)
    clearTimeout(timer)
  }
  obs.observe(document.body, { childList: true, subtree: true })
  el.addEventListener('blur', onBlur)
  timer = setTimeout(stop, 30000)
}

export function useRetryFocus() {
  return useCallback(
    (fn) =>
      (...args) => {
        if (typeof document !== 'undefined') watch(document.activeElement)
        return fn?.(...args)
      },
    [],
  )
}

export default useRetryFocus
