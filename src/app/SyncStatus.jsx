// SyncStatus: the offline and syncing words (spec §10.5). Under the account
// in the desktop sidebar; on a phone under the page header's title (its own
// line, so the title keeps the width; in the back row on a sub-page:
// app/Screen.jsx puts it there), in a flow's top bar row (app/FocusLayout)
// and on the offline loading screen. Nothing is drawn when everything is
// synced: a working app says nothing about its plumbing.
//
// On a phone and in a flow the pill takes a line of the page, so only what
// lasts is drawn at once (offline, the server unreachable); the online words
// wait until changes have waited a few seconds (syncWords.js#syncShown,
// syncStore's `waited`), so a write that lands in a moment never moves the
// page under the finger. The sidebar's are drawn at once.
//
//   a new build installing  "Updating the app" (the boot screen's update hold,
//                           once it has lasted: utils/updateGate.js)
//   offline                 "Offline" / "Offline · 3 changes to sync"
//   server unreachable      "Can’t reach the server" (useAuth().offline: the
//                           backend didn't answer at launch)
//   a flush in flight       "Syncing" / "Syncing 3 changes"
//   queued, online          "3 changes to sync"
//
// The words are not a live region (a write would announce "Syncing" every
// time); one hidden polite line speaks only when the connection changes
// (offline, unreachable, back).
//
// Signed out (a public page, P6.19) it draws nothing but "Updating the app":
// the rest are about your changes, and a visitor has none.
//
// `surface="checkin"` takes the check-in page's colours (the dark surface);
// `surface="solid"` the label's on-solid words on its glass, for a phone's
// SolidHero back row (a tracker's page has no ScreenHeader to carry it).
import { useEffect, useRef, useState, useSyncExternalStore } from 'react'
import { useAuth } from '../hooks/useAuth.js'
import { useSignedOut } from '../hooks/useSignedOut.js'
import { useSync } from '../state/syncStore.js'
import { Icons } from '../ui'
import { isUpdateAnnounced, subscribeUpdateGate } from '../utils/updateGate.js'
import { connectionOf, syncShown, syncWords } from './syncWords.js'
import s from './SyncStatus.module.css'

const NOTICE = {
  online: 'Back online. Your changes are syncing.',
  offline: 'You’re offline. Changes are kept and sync when you’re back.',
  unreachable: 'Can’t reach the server. Changes are kept and sync when it answers.',
}

function useConnectivityNotice(connection) {
  const [said, setSaid] = useState('')
  const prev = useRef(connection)
  useEffect(() => {
    if (prev.current === connection) return undefined
    prev.current = connection
    const t = setTimeout(() => setSaid(NOTICE[connection]), 60)
    return () => clearTimeout(t)
  }, [connection])
  return said
}

export default function SyncStatus({ layout = 'sidebar', surface, className }) {
  const sync = useSync()
  const { offline: unreachable } = useAuth()
  const updating = useSyncExternalStore(subscribeUpdateGate, isUpdateAnnounced, isUpdateAnnounced)
  const state = { ...sync, unreachable: !!unreachable, updating }
  const words = syncWords(state)
  const connection = connectionOf(state)
  const notice = useConnectivityNotice(connection)
  const signedOut = useSignedOut()
  if (signedOut && !updating) return null
  const drawn = !!words && (layout !== 'phone' || syncShown(state))
  const offlineLook = !updating && connection !== 'online'
  return (
    <>
      <span role="status" className="sr">
        {notice}
      </span>
      {drawn && (
        <span
          className={[s.status, layout === 'phone' ? s.phone : s.side, surface === 'checkin' && s.checkin, surface === 'solid' && s.solid, className]
            .filter(Boolean)
            .join(' ')}
          data-offline={offlineLook || undefined}
          data-updating={updating || undefined}
          data-sync=""
        >
          {offlineLook ? <Icons.offline size={16} /> : <span className={s.dot} aria-hidden="true" />}
          <span className={s.words}>{words}</span>
        </span>
      )}
    </>
  )
}
