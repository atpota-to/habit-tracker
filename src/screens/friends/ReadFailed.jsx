// A read that didn't come back, said where its content would be (spec 10.5:
// ink with the alert icon, never red): the words, then Try again, busy while
// it reads again. Offline, Try again could only fail, so it isn't offered and
// `offline` (when given) says what waits for the connection instead, with
// the offline icon. The
// thread's replies, a challenge's notes and standings, the Friends feed over
// earlier cards and the notifications over earlier ones use it.
//
//   <ReadFailed onRetry={thread.retry} busy={thread.retrying}>Couldn’t load the replies.</ReadFailed>
//
// Try again is ink like the words, whatever colour a caller's class gives
// the line (a dim note's, on a group's page).
//
// It is a polite status whose words arrive just after it mounts, so a screen
// reader hears it once (as ui/Empty's `live`). A Try again that brings the
// content back takes this line (and its button) away: focus then goes to
// <main> (hooks/useRetryFocus), never to the top of the document.
import { useEffect, useState } from 'react'
import { Button, Icons } from '../../ui'
import { useSync } from '../../state/syncStore.js'
import { useRetryFocus } from '../../hooks/useRetryFocus.js'
import s from './ReadFailed.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

export default function ReadFailed({ children, offline, onRetry, busy = false, align = 'start', className }) {
  const { online } = useSync()
  const off = online === false
  const words = off && offline ? offline : children
  const [said, setSaid] = useState('')
  const wrap = useRetryFocus()
  useEffect(() => {
    const t = setTimeout(() => setSaid(typeof words === 'string' ? words : ''), 60)
    return () => clearTimeout(t)
  }, [words])
  return (
    <div className={cx(s.line, align === 'center' && s.center, className)}>
      <span role="status" className="sr">
        {said}
      </span>
      <p className={s.words} aria-hidden={typeof words === 'string' || undefined}>
        {off && offline ? <Icons.offline size={16} /> : <Icons.alert size={16} />}
        <span>{words}</span>
      </p>
      {!off && onRetry && (
        <Button variant="text" size="sm" className={s.retry} onClick={wrap(onRetry)} busy={busy} busyLabel="Loading again">
          Try again
        </Button>
      )}
    </div>
  )
}
