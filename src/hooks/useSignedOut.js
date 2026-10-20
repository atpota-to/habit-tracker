// useSignedOut(): true once the session has resolved and nobody is signed in
// (useAuth(): isReady && !isAuthenticated). The one signed-out flag the
// public pages read (P6.19, D-22: a profile, a tracker, a challenge or a
// check-in opened from a shared link): it drops every control that writes or
// needs a session. False while the session resolves. Never infer signed out
// from the tracker store being idle or from useOwnRecords() saying 'wait':
// signed out the store never starts, so both hold forever.
import { useAuth } from './useAuth.js'

export function useSignedOut() {
  const { isReady, isAuthenticated } = useAuth()
  return !!isReady && !isAuthenticated
}

export default useSignedOut
