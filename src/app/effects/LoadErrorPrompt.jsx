// LoadErrorPrompt: the first load failed and there is nothing on this device
// to show (the store's status 'error': no snapshot, so the app opens empty).
// Rather than an account that looks empty with no word why, a toast stays up
// saying so, with Try again (the store's refresh: push queued changes, read
// again). While that runs the gate shows the loading screen; if it fails
// again the toast comes back (useStateToast). The reconnect and foreground
// resyncs retry on their own too.
//
// Offline, Try again could only fail, and the reconnect resync loads the
// account by itself: the toast says it loads when you're back online, with
// no action. Renders nothing.
import { useAuth } from '../../hooks/useAuth.js'
import { refresh, useTrackers } from '../../state/trackerStore.js'
import { useSync } from '../../state/syncStore.js'
import { useStateToast } from './useStateToast.js'

const WORDS = {
  failed: 'Couldn’t read your trackers from your account. Anything you change is kept on this device.',
  offline: 'Your trackers load when you’re back online. Anything you change is kept on this device.',
}

export default function LoadErrorPrompt() {
  const { isAuthenticated } = useAuth()
  const { status } = useTrackers()
  const { online } = useSync()
  useStateToast(isAuthenticated && status === 'error', online ? WORDS.failed : WORDS.offline, {
    type: online ? 'error' : 'info',
    action: online ? { label: 'Try again', onAction: () => refresh().catch(() => {}) } : null,
  })
  return null
}
