// In place of the level card (You, Achievements) when the account's first
// load failed with nothing on this device (the store's status 'error'):
// rather than loading shapes that never fill, it says so here, and the app's
// toast stands aside while this card is up (state/loadErrorStore.js), so the
// card announces itself (Empty `live`). Offline, Try again could only fail:
// the account loads by itself once the device is back online.
import { Button, Empty, Icons } from '../../ui'
import { refresh } from '../../state/trackerStore.js'
import { useLoadErrorCard } from '../../state/loadErrorStore.js'
import { useSync } from '../../state/syncStore.js'

export default function LoadFailed({ className }) {
  const { online } = useSync()
  const offline = online === false
  useLoadErrorCard(true)
  return (
    <Empty
      className={className}
      icon={<Icons.alert size={22} />}
      title="Your trackers didn’t load"
      live
      action={
        offline ? undefined : (
          <Button variant="secondary" onClick={() => refresh().catch(() => {})}>
            Try again
          </Button>
        )
      }
    >
      {offline ? 'Your level and badges show once they load, when you’re back online.' : 'Your level and badges come from them. Check the connection and try again.'}
    </Empty>
  )
}
