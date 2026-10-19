// SignInPrompt: when the session is over (useAuth().needsSignIn: the backend
// said so, data-map §5.2 fix 5) a toast stays up with Sign in, which signs
// the same account in again. Queued changes are kept meanwhile and drain
// once it is back. The toast has no close button and comes back if Sign in
// couldn't start (useStateToast), so the way back in never goes away while
// the session is dead; it goes when the session is back. Renders nothing.
import { useAuth } from '../../hooks/useAuth.js'
import { pushToast } from '../../state/toastStore.js'
import { useStateToast } from './useStateToast.js'

const WORDS = {
  expired: 'You’ve been signed out. Your changes are kept on this device until you sign in again.',
  reauth: 'Sign in again so your changes can sync. They are kept on this device until then.',
}

export default function SignInPrompt() {
  const { isAuthenticated, needsSignIn, signInReason, session, login } = useAuth()
  const signIn = () => {
    try {
      login(session?.handle || session?.did)
    } catch (e) {
      pushToast(e?.message || 'Couldn’t start signing in.', 'error')
    }
  }
  useStateToast(isAuthenticated && needsSignIn, WORDS[signInReason] || WORDS.expired, {
    type: 'info',
    action: { label: 'Sign in', onAction: signIn },
  })
  return null
}
