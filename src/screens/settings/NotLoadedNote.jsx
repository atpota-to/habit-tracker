// In a settings sheet that makes a file from the account (Your data, Agent
// access) when the account's first load failed with nothing on this device
// (the store's status 'error'). Inside the shell a store that isn't ready
// has failed: the gate shows the boot screen while it is idle or loading.
// An error is ink words with the alert icon (spec 10.5), with Try again
// where it can work; offline the account loads by itself once the device
// is back. `again` is the sheet's hooks/useLoadRetry: the app's toast
// stands aside while the sheet says it, Try again stays busy while it
// reads, and focus moves on when it lands (the sheet names where).
import { AlertIcon, Button } from '../../ui'
import { useSync } from '../../state/syncStore.js'
import s from './Settings.module.css'

/** `what`: what the sheet would make, e.g. "the file". */
export default function NotLoadedNote({ what, again }) {
  const { online } = useSync()
  const offline = online === false
  return (
    <>
      {/* Keyed by the retries that came back, so a second failure says so again. */}
      <p key={again.attempt} className={s.sheetAlert} role="status">
        <AlertIcon />
        <span>{offline ? 'Your trackers didn’t load. They load when you’re back online.' : `Your trackers didn’t load, so there’s nothing to put in ${what} yet.`}</span>
      </p>
      {!offline && (
        <div className={s.actions}>
          <Button ref={again.ref} variant="secondary" size="sm" busy={again.busy} busyLabel="Loading" onClick={again.retry}>
            Try again
          </Button>
        </div>
      )}
    </>
  )
}
