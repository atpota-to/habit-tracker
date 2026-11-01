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
//   offline                 "Offline" / "Offline · 3 changes to sync"
//   server unreachable      "Can’t reach the server" (useAuth().offline: the
//                           backend didn't answer at launch)
//   a flush in flight       "Syncing" / "Syncing 3 changes"
//   queued, online          "3 changes to sync"
//   private changes held    syncStore#heldWords, by why they are held
//                           (`heldWhy`, passed explicitly): "2 private
//                           changes are waiting. Sign in again to save
//                           them." only where a new sign-in can release
//                           them; a closed group says its group isn't open
//                           to you; anything else that they are waiting and
//                           why (a lasting state, so drawn at once, online)
//
// The words are not a live region (a write would announce "Syncing" every
// time); one hidden polite line speaks only when the connection changes
// (offline, unreachable, back).
//
// Signed out (a public page, P6.19) it draws nothing: its words are about
// your changes, and a visitor has none.
//
// `surface="checkin"` takes the check-in page's colours (the dark surface);
// `surface="solid"` the label's on-solid words on its glass, for a phone's
// SolidHero back row (a tracker's page has no ScreenHeader to carry it).
import { useEffect, useRef, useState } from 'react'
import { useAuth } from '../hooks/useAuth.js'
import { useSignedOut } from '../hooks/useSignedOut.js'
import { heldWords, useSync } from '../state/syncStore.js'
import { Icons } from '../ui'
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
  const state = { ...sync, unreachable: !!unreachable }
  const connection = connectionOf(state)
  // Held private changes last (until a new sign-in, a group opening again,
  // a server answering), so they are said at once; offline (or the server
  // out of reach) says that first. The counts by why they are held go in
  // explicitly, so the words never fall back to a default (I6).
  const held = connection === 'online' && !sync.syncing && !(Number(sync.pending) > 0) ? heldWords(sync.held, sync.heldWhy || {}) : ''
  const words = held || syncWords(state)
  const notice = useConnectivityNotice(connection)
  const signedOut = useSignedOut()
  if (signedOut) return null
  const drawn = !!words && (!!held || layout !== 'phone' || syncShown(state))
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
          data-offline={connection !== 'online' || undefined}
          // Held words last and can be two sentences: marked so the pill can let them wrap.
          data-held={held ? '' : undefined}
          data-sync=""
        >
          {connection !== 'online' ? <Icons.offline size={16} /> : <span className={s.dot} aria-hidden="true" />}
          <span className={s.words}>{words}</span>
        </span>
      )}
    </>
  )
}
