// Notifications (placeholder; P6.11 builds it): the list by day, mark all
// read, open the subject.
//
// Opening the page already does what the legacy sheet did, so the unread
// badge on You (tab bar and sidebar) can clear: read the list again, then,
// a moment later, mark everything in it as seen.
import { useEffect } from 'react'
import { markAllRead, refreshNotifications } from '../../state/notificationStore.js'
import { YOU_PATH, useBack } from '../../app/nav.js'
import Placeholder from '../Placeholder.jsx'

const SEEN_AFTER_MS = 800

export function useMarkNotificationsRead() {
  useEffect(() => {
    let live = true
    let t = 0
    refreshNotifications()
      .catch(() => {})
      .then(() => {
        if (live) t = setTimeout(markAllRead, SEEN_AFTER_MS)
      })
    return () => {
      live = false
      clearTimeout(t)
    }
  }, [])
}

export default function Notifications() {
  const back = useBack(YOU_PATH, 'You')
  useMarkNotificationsRead()
  return <Placeholder name="notifications" title="Notifications" back={back} plan="P6.11" what="your notifications" />
}
