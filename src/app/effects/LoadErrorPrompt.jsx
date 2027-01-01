// LoadErrorPrompt: the first load failed and there is nothing on this device
// to show (the store's status 'error': no snapshot, so the app opens empty).
// Rather than an account that looks empty with no word why, a toast stays up
// saying so, with Try again (the store's refresh: push queued changes, read
// again). While a load runs again (the store's `retrying`; the app stays up)
// the toast stands aside; if it fails again the toast comes back. The
// reconnect and foreground resyncs retry on their own too. With the session
// ended (useAuth().needsSignIn) a read can only fail: SignInPrompt's toast is
// the way forward, and signing in loads again.
//
// Offline, Try again could only fail, and the reconnect resync loads the
// account by itself: the toast says it loads when you're back online, with
// no action. A screen that draws its own card for the failed load (Home,
// Trackers: state/loadErrorStore.js#useLoadErrorCard) says it there, and the
// toast stands aside while that card is up; the toast waits a moment before
// it shows, and longer while the route's screen is still loading (on a cold
// start its code is only fetched once the load has failed), so the card is
// seen first and the toast never flashes up. Renders nothing.
import { useEffect, useState } from 'react'
import { useAuth } from '../../hooks/useAuth.js'
import { refresh, useTrackers } from '../../state/trackerStore.js'
import { useOnline } from '../../state/syncStore.js'
import { useLoadErrorCardShown } from '../../state/loadErrorStore.js'
import { useStateToast } from './useStateToast.js'

const WORDS = {
  failed: 'Couldn’t read your trackers from your account. Anything you change is kept on this device.',
  offline: 'Your trackers load when you’re back online. Anything you change is kept on this device.',
}

const SETTLE_MS = 120
// How long to wait on a route still loading its screen before saying it anyway.
const SCREEN_WAIT_MS = 5000

const screenLoading = () => document.getElementById('main')?.getAttribute('data-screen') === 'loading'

/**
 * `want`, but true only once it has held for `ms` and the route's screen is
 * up, not its loading fallback (false at once).
 */
function useSettled(want, ms) {
  const [held, setHeld] = useState(false)
  useEffect(() => {
    if (!want) {
      setHeld(false)
      return undefined
    }
    const until = Date.now() + SCREEN_WAIT_MS
    let t = 0
    const wait = () => {
      t = setTimeout(() => (screenLoading() && Date.now() < until ? wait() : setHeld(true)), ms)
    }
    wait()
    return () => clearTimeout(t)
  }, [want, ms])
  return want && held
}

export default function LoadErrorPrompt() {
  const { isAuthenticated, needsSignIn } = useAuth()
  const { status, retrying } = useTrackers()
  const online = useOnline()
  const carded = useLoadErrorCardShown()
  const show = useSettled(isAuthenticated && !needsSignIn && status === 'error' && !retrying && !carded, SETTLE_MS)
  useStateToast(show, online ? WORDS.failed : WORDS.offline, {
    type: online ? 'error' : 'info',
    action: online ? { label: 'Try again', onAction: () => refresh().catch(() => {}) } : null,
  })
  return null
}
