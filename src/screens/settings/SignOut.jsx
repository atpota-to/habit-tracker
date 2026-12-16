// Sign out (You and Settings). It asks first whenever signing out would lose
// or hold back something, and says what: changes still queued stay in this
// device's outbox, keyed by the account, and sync the next time you sign in
// here (hooks/useAuth.js#signOutEverywhere); this device's check-in times,
// windows, reminders and Later are deleted (trackerStore.resetTrackers ->
// checkinDevice.forgetCheckinDeviceAccount) and, being off the PDS (D-1),
// don't come back. With another account signed in on this device it asks
// too, saying who you carry on as (the reload lands as that account,
// useAuth's accounts). With none of these it signs out at once. Signing out
// resets the stores and reloads to the sign-in page, or to Home as the next
// account. "Signed in as @handle" sits beside it, except where the screen's
// head already prints the handle (You).
import { useState } from 'react'
import { Button, ResponsiveSheet } from '../../ui'
import { useAuth } from '../../hooks/useAuth.js'
import { useCheckinDevice } from '../../state/checkinDevice.js'
import { useSync } from '../../state/syncStore.js'
import { hasDeviceCheckinSettings, signOutMessage } from '../../utils/youSettings.js'
import s from './Settings.module.css'

export default function SignOut({ handleInHead = false }) {
  const { session, logout, accounts } = useAuth()
  const { pending } = useSync()
  const device = useCheckinDevice()
  const [asking, setAsking] = useState(false)
  const [leaving, setLeaving] = useState(false)
  const next = (accounts || []).find((a) => a.signedIn && !a.active) || null
  const warning = signOutMessage(pending, hasDeviceCheckinSettings(device), next)

  const signOut = async () => {
    setLeaving(true)
    const res = await logout()
    // A refused sign-out (a clock only this device holds) says why in a toast.
    if (!res?.ok) {
      setLeaving(false)
      setAsking(false)
    }
  }

  return (
    <div className={s.signOut}>
      <Button variant="secondary" size="sm" busy={leaving && !asking} busyLabel="Signing out" onClick={() => (warning ? setAsking(true) : signOut())}>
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
            <Button full onClick={signOut} busy={leaving} busyLabel="Signing out">
              Sign out
            </Button>
          </>
        }
      />
    </div>
  )
}
