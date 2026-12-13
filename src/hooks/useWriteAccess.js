import { useCallback, useState } from 'react'
import { useAuth } from './useAuth.js'

/**
 * Write access to another app's records, asked for when it's needed.
 *
 * Sign-in only covers the app's own lexicons and Bluesky posts
 * (backend/lib/scopes.js). A tracker that saves records in another app's
 * lexicon (say `fm.teal.alpha.feed.play`) needs `repo:<nsid>` on top: this
 * hook says whether the session has it and, if not, sends the account back
 * through its server to add it, then returns to `returnPath` (default: the
 * current page) signed in with the wider grant. Reading another app's records
 * needs none of this (utils/connection.js reads public repos).
 *
 * Returns `{ allowed, asking, error, retryAfter, ask }`:
 * - `allowed`: true / false, or null when the backend couldn't say (an older
 *   backend, an offline launch): try the write and handle SCOPE_MISSING.
 * - `ask()`: start the trip. Resolves true when nothing needed adding, false
 *   when it couldn't start (`error` says why, in words for the person), and
 *   never resolves when the browser is leaving for the account's server.
 * - `retryAfter`: seconds to wait when the account's server hasn't picked up
 *   a lexicon nobody connected before (it caches the app's details for a few
 *   minutes).
 *
 * Save any draft before calling `ask()`: the page reloads on the way back.
 */
export function useWriteAccess(collection, { returnPath } = {}) {
  const { hasWriteAccess, requestAccess, isAuthenticated } = useAuth()
  const [asking, setAsking] = useState(false)
  const [error, setError] = useState('')
  const [retryAfter, setRetryAfter] = useState(0)
  const allowed = isAuthenticated && collection ? hasWriteAccess(collection) : false

  const ask = useCallback(async () => {
    if (!collection) return false
    setAsking(true)
    setError('')
    setRetryAfter(0)
    try {
      const res = await requestAccess([collection], { returnPath })
      if (res?.already) {
        setAsking(false)
        return true
      }
      return new Promise(() => {}) // on its way to the account's server
    } catch (e) {
      setAsking(false)
      setError(accessWords(e))
      if (e?.retryAfter) setRetryAfter(e.retryAfter)
      return false
    }
  }, [collection, returnPath, requestAccess])

  return { allowed, asking, error, retryAfter, ask }
}

/** What to tell the person when asking for access couldn't start. */
export function accessWords(e) {
  switch (e?.code) {
    case 'SCOPE_PENDING': {
      const min = Math.max(1, Math.ceil((e.retryAfter || 60) / 60))
      return `Your account’s server needs a moment to see this connection. Try again in about ${min} minute${min === 1 ? '' : 's'}.`
    }
    case 'TOO_MANY_NEW':
      return 'You’ve connected a lot of new kinds of records today. Try again tomorrow.'
    case 'REGISTRY_FULL':
    case 'REGISTRY_UNAVAILABLE':
      return 'The app can’t connect new kinds of records right now. Try again later.'
    case 'COLLECTION_REFUSED':
      return 'That kind of record can’t be connected.'
    case 'FRONTEND_SESSION_INVALID':
    case 'OAUTH_SESSION_MISSING':
      return 'Sign in again first, then try once more.'
    default:
      return 'That didn’t start. Check your connection and try again.'
  }
}
