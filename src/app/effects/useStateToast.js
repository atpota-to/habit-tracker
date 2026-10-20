// useStateToast(show, message, options): a toast that stands for a state
// rather than an event (signed out; the first load failed). While `show`
// holds, one toast with no close button stays up; it goes when `show` does.
// Its action runs and the toast goes (Toaster), so if the state still holds
// afterwards (Sign in couldn't start, Try again failed again) it comes back:
// the toast never leaves the user without its way forward.
//
//   useStateToast(isAuthenticated && needsSignIn, words, {
//     type: 'info', action: { label: 'Sign in', onAction: signIn } })
//
// `action.onAction` may change between renders; the latest one runs.
import { useEffect, useRef } from 'react'
import { dismissToast, pushToast, useToasts } from '../../state/toastStore.js'

export function useStateToast(show, message, { type = 'info', action = null } = {}) {
  const toasts = useToasts()
  const id = useRef(null)
  const act = useRef(null)
  act.current = action?.onAction || null
  const label = action?.label || null
  const gone = id.current != null && !toasts.some((t) => t.id === id.current)

  const shown = useRef(null)
  useEffect(() => {
    if (gone) id.current = null
    // A changed message replaces the toast (the reason changed).
    if (show && id.current != null && shown.current !== message) {
      dismissToast(id.current)
      id.current = null
    }
    if (show && id.current == null) {
      id.current = pushToast(message, type, 0, label ? { label, onAction: () => act.current?.() } : null, { dismissible: false })
      shown.current = message
    } else if (!show && id.current != null) {
      dismissToast(id.current)
      id.current = null
    }
  }, [show, gone, message, type, label])

  useEffect(
    () => () => {
      if (id.current != null) dismissToast(id.current)
      id.current = null
    },
    [],
  )
}

export default useStateToast
