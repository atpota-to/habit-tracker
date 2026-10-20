// In a settings sheet that makes a file from the account (Your data, Agent
// access) when the account's first load failed with nothing on this device
// (the store's status 'error'). Inside the shell a store that isn't ready
// has failed: the gate shows the boot screen while it is idle or loading.
// An error is ink words with the alert icon (spec 10.5), with Try again
// (the store's refresh, busy while it reads) where it can work; offline the
// account loads by itself once the device is back. The app's toast stands
// aside while this says it (state/loadErrorStore.js).
import { AlertIcon, Button } from '../../ui'
import { refresh, useTrackers } from '../../state/trackerStore.js'
import { useLoadErrorCard } from '../../state/loadErrorStore.js'
import { useSync } from '../../state/syncStore.js'
import s from './Settings.module.css'

/** `what`: what the sheet would make, e.g. "the file". */
export default function NotLoadedNote({ what }) {
  const { online } = useSync()
  const { retrying } = useTrackers()
  const offline = online === false
  useLoadErrorCard(true)
  return (
    <>
      <p className={s.sheetAlert} role="status">
        <AlertIcon />
        <span>{offline ? 'Your trackers didn’t load. They load when you’re back online.' : `Your trackers didn’t load, so there’s nothing to put in ${what} yet.`}</span>
      </p>
      {!offline && (
        <div className={s.actions}>
          <Button variant="secondary" size="sm" busy={!!retrying} busyLabel="Loading" onClick={() => refresh().catch(() => {})}>
            Try again
          </Button>
        </div>
      )}
    </>
  )
}
