// Sign out (Settings and the terms step). It asks first whenever signing out would lose
// or hold back something, and says what: changes still queued stay in this
// device's outbox, keyed by the account, and sync the next time you sign in
// here (hooks/useAuth.js#signOutEverywhere), but any the browser wouldn't
// store are sent first and, when they can't be, said to be lost; this
// device's check-in times, windows, reminders and Later are deleted
// (trackerStore.resetTrackers -> checkinDevice.forgetCheckinDeviceAccount)
// and don't come back, but for the times where the private space has them
// (D-50). With another account signed in on this device it asks
// too, saying who you carry on as (the reload lands as that account,
// useAuth's accounts). With none of these it signs out at once. Signing out
// resets the stores and reloads to the sign-in page, or to Home as the next
// account. "Signed in as @handle" sits beside it, except where the screen's
// head already prints the handle (the terms step).
import { useState } from 'react'
import { Button, ResponsiveSheet } from '../../ui'
import { useAuth } from '../../hooks/useAuth.js'
import { usePersonalKeeps } from '../../hooks/usePersonalKeeps.js'
import { useCheckinDevice } from '../../state/checkinDevice.js'
import { useTrackers } from '../../state/trackerStore.js'
import { getSync, useSync } from '../../state/syncStore.js'
import { isStored } from '../../state/outbox.js'
import { hasDeviceCheckinSettings, signOutMessage } from '../../utils/youSettings.js'
import s from './Settings.module.css'

export default function SignOut({ handleInHead = false }) {
  const { session, logout, accounts, unkeptChanges } = useAuth()
  const { pending } = useSync()
  const device = useCheckinDevice()
  const { privateSettings } = useTrackers()
  const synced = usePersonalKeeps('privateSettings') && !!privateSettings
  const [asking, setAsking] = useState(false)
  const [leaving, setLeaving] = useState(false)
  const [unkept, setUnkept] = useState(0)
  const next = (accounts || []).find((a) => a.signedIn && !a.active) || null
  const warningFor = (n, lost) => signOutMessage(n, hasDeviceCheckinSettings(device, synced), next, lost, synced)
  const warning = warningFor(pending, unkept)

  const signOut = async () => {
    setLeaving(true)
    const res = await logout({ unkept: asking ? unkept : 0 })
    // A refused sign-out (a clock only this device holds) says why in a toast,
    // but for a change that would be lost and wasn't in the question: it asks.
    if (!res?.ok) {
      setLeaving(false)
      setUnkept(res?.unkept || 0)
      setAsking(res?.reason === 'unkept')
    }
  }

  const press = async () => {
    let lost = 0
    if (!isStored()) {
      setLeaving(true)
      lost = await unkeptChanges()
      setLeaving(false)
    }
    setUnkept(lost)
    if (warningFor(getSync().pending, lost)) setAsking(true)
    else signOut()
  }

  return (
    <div className={s.signOut}>
      <Button variant="secondary" size="sm" busy={leaving && !asking} busyLabel="Signing out" onClick={press}>
        Sign out
      </Button>
      {session?.handle && !handleInHead && <p className={s.signedIn}>Signed in as @{session.handle}</p>}
      <ResponsiveSheet
        open={asking}
        onClose={() => !leaving && setAsking(false)}
        title="Sign out?"
        description={warning || 'Everything has synced now.'}
        footer={
          <>
            <Button variant="secondary" onClick={() => setAsking(false)} disabled={leaving}>
              Stay signed in
            </Button>
            <Button full data-final="" onClick={signOut} busy={leaving} busyLabel="Signing out">
              Sign out
            </Button>
          </>
        }
      />
    </div>
  )
}
