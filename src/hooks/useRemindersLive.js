// useRemindersLive(asked): can a reminder this device has switched on
// actually reach it? The browser supports web push, this app's server says
// reminders are set up, and notifications are allowed here: the same three
// things the setup row needs before it shows its switch as on
// (utils/reminders.js#reminderRow). Copy that promises a reminder (Home's
// hero, the check-in's "Nothing to ask right now") asks this as well as the
// device flag (utils/homeModel.js#remindsHere), so a flag left on while the
// server's setup is unknown, or permission went back to "ask", promises
// nothing (spec §10.10).
//
//   const live = useRemindersLive(anyFlagged)
//
// `asked` false (no check-in on this device has its reminder on) skips the
// server question and answers false. Offline the server's last answer
// stands: the reminder is the server's to send.
import { useEffect, useState } from 'react'
import * as push from '../services/pushService.js'

export function useRemindersLive(asked = true) {
  const [support] = useState(() => push.pushSupport())
  const [server, setServer] = useState(() => push.cachedPushConfig())
  const [permission, setPermission] = useState(() => push.notificationPermission())

  useEffect(() => {
    if (!asked || support !== 'ok') return undefined
    let live = true
    push.getPushConfig().then((c) => live && setServer(c))
    return () => {
      live = false
    }
  }, [asked, support])

  useEffect(() => (asked ? push.watchPermission(setPermission) : undefined), [asked])

  return !!asked && support === 'ok' && server?.status === 'configured' && permission === 'granted'
}

export default useRemindersLive
