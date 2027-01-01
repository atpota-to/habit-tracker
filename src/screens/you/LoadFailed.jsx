// In place of the level card (You, Achievements) when the account's first
// load failed with nothing on this device (the store's status 'error'):
// rather than loading shapes that never fill, it says so here. Its Try again
// is the parent's (hooks/useLoadRetry, kept where it outlives this card):
// while the card is up the app's toast stands aside, so the card announces
// itself (Empty `live`, keyed by `again.attempt` so a second failure says it
// again); the button stays, busy, while the account loads, and focus moves
// on when the card goes. Offline, Try again could only fail: the account
// loads by itself once the device is back online.
import { Button, Empty, Icons } from '../../ui'
import { useOnline } from '../../state/syncStore.js'

export default function LoadFailed({ className, again }) {
  const online = useOnline()
  const offline = online === false
  return (
    <Empty
      className={className}
      icon={<Icons.alert size={22} />}
      title="Your trackers didn’t load"
      live
      action={
        offline ? undefined : (
          <Button ref={again.ref} variant="secondary" busy={again.busy} busyLabel="Loading" onClick={again.retry}>
            Try again
          </Button>
        )
      }
    >
      {offline ? 'Your level and badges show once they load, when you’re back online.' : 'Your level and badges come from them. Check the connection and try again.'}
    </Empty>
  )
}
