// One of your own records the store doesn't hold yet, said plainly (spec
// §10.5): the reason comes from utils/trackerPage.js#missingState. A tracker's
// page, its settings and a linked board each use it, with their own words;
// someone else's tracker (RemoteTracker) uses it for its own read's answer.
//
//   <MissingRecord why="failed" title="This tracker didn't load" />
//   <MissingRecord why="offline" title="This tracker isn't on this device yet" action={…}>It needs a connection…</MissingRecord>
//
// 'failed' is an error (ink with the alert icon) whose one action is Try
// again: the whole store loads again, and the button stays busy until it
// answers (or, with `onRetry`, the caller's read, busy while `busy`).
// 'offline' waits for the connection, so it offers no Try again.
import { useState } from 'react'
import { Button, Empty, Icons } from '../../ui'
import { refresh } from '../../state/trackerStore.js'

export const FAILED_LINE = 'The server didn’t answer. Check your connection and try again.'

/** Try again for a load that came back failed: refresh(), busy until it answers; or the caller's `onRetry`. */
export function TryAgainButton({ size, onRetry, busy: busyProp = false }) {
  const [own, setOwn] = useState(false)
  const busy = onRetry ? busyProp : own
  const retry = () => {
    if (busy) return
    if (onRetry) return onRetry()
    setOwn(true)
    Promise.resolve(refresh())
      .catch(() => {})
      .finally(() => setOwn(false))
  }
  return (
    <Button variant="secondary" size={size} busy={busy} busyLabel="Loading again" onClick={retry}>
      Try again
    </Button>
  )
}

/**
 * @param {{ why: 'failed'|'offline'|'gone', title: string, action?: React.ReactNode,
 *   onRetry?: Function, busy?: boolean, className?: string, children?: React.ReactNode }} props
 *   `action` is for 'offline' and 'gone' (a way to your trackers); 'failed' is Try again.
 */
export default function MissingRecord({ why, title, action, onRetry, busy = false, className, children }) {
  const failed = why === 'failed'
  return (
    <Empty
      className={className}
      title={title}
      icon={failed ? <Icons.alert size={22} /> : why === 'offline' ? <Icons.offline size={22} /> : undefined}
      live={why !== 'gone' || undefined}
      action={failed ? <TryAgainButton size="sm" onRetry={onRetry} busy={busy} /> : action}
    >
      {failed ? children || FAILED_LINE : children}
    </Empty>
  )
}
