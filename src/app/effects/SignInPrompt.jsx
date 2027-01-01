// SignInPrompt: when the session is over (useAuth().needsSignIn: the backend
// said so, data-map §5.2 fix 5) a toast stays up with Sign in, which signs
// the same account in again and comes back to this page. Queued changes are
// kept meanwhile and drain once it is back. The toast has no close button and
// comes back if Sign in couldn't start (useStateToast), so the way back in
// never goes away while the session is dead; it goes when the session is
// back. Renders nothing.
//
// Offline, Sign in would leave the app for the browser's offline page (it
// is a redirect to the backend), so the toast says to sign in once you're
// back online and offers Sign in again when you are.
import { useAuth } from '../../hooks/useAuth.js'
import { pushToast } from '../../state/toastStore.js'
import { useOnline } from '../../state/syncStore.js'
import { returnPathFor } from '../../screens/auth/authWords.js'
import { useStateToast } from './useStateToast.js'

const WORDS = {
  expired: 'You’ve been signed out. Your changes are kept on this device until you sign in again.',
  reauth: 'Sign in again so your changes can sync. They are kept on this device until then.',
  scope: 'Sign in once more so the app can save your changes. They are kept on this device until then.',
  offline: 'You’ve been signed out. Sign in again once you’re back online. Your changes are kept on this device.',
}

export default function SignInPrompt() {
  const { isAuthenticated, needsSignIn, signInReason, session, login } = useAuth()
  const online = useOnline()
  const signIn = () => {
    try {
      // The DID: a handle can have changed hands since.
      login(session?.did || session?.handle, { redirectPath: returnPathFor(window.location.pathname + window.location.search) })
    } catch (e) {
      pushToast(e?.message || 'Couldn’t start signing in.', 'error')
    }
  }
  useStateToast(isAuthenticated && needsSignIn, online ? WORDS[signInReason] || WORDS.expired : WORDS.offline, {
    type: 'info',
    action: online ? { label: 'Sign in', onAction: signIn } : null,
  })
  return null
}
