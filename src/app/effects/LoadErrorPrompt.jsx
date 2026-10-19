// LoadErrorPrompt: the first load failed and there is nothing on this device
// to show (the store's status 'error': no snapshot, so the app opens empty).
// Rather than an account that looks empty with no word why, a toast stays up
// saying so, with Try again (the store's refresh: push queued changes, read
// again). While that runs the gate shows the loading screen; if it fails
// again the toast comes back (useStateToast). The reconnect and foreground
// resyncs retry on their own too. Renders nothing.
import { useAuth } from '../../hooks/useAuth.js'
import { refresh, useTrackers } from '../../state/trackerStore.js'
import { useStateToast } from './useStateToast.js'

const WORDS = 'Couldn’t read your trackers from your account. Anything you change is kept on this device.'

export default function LoadErrorPrompt() {
  const { isAuthenticated } = useAuth()
  const { status } = useTrackers()
  useStateToast(isAuthenticated && status === 'error', WORDS, {
    type: 'error',
    action: { label: 'Try again', onAction: () => refresh().catch(() => {}) },
  })
  return null
}
