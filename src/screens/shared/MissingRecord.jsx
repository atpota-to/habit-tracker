// One of your own records the store doesn't hold yet, said plainly (spec
// §10.5): the reason comes from utils/trackerPage.js#missingState. A tracker's
// page, its settings and a linked board each use it, with their own words;
// someone else's tracker (RemoteTracker) uses it for its own read's answer.
//
//   <MissingRecord why="failed" title="This tracker didn't load" />
//   <MissingRecord why="offline" title="This tracker isn't on this device yet" action={…}>It needs a connection…</MissingRecord>
//
// 'failed' is an error (ink with the alert icon) whose first action is Try
// again: the whole store loads again, and the button stays busy until it
// answers (or, with `onRetry`, the caller's read, busy while `busy`); the
// caller's `action` (a way on) follows it; it is busy too while the store
// loads again on its own after a failed load (`retrying`). 'offline' waits
// for the connection, so it offers no Try again. 'refused' is one whose write
// the server turned down for good (the store's `refused`): an error, with the
// caller's action; useRefusedCard claims it, so the dropped-write toast
// doesn't say it again, and takes down the toast that said it was made.
// 'unread' is one in a space this session doesn't read at all
// (tracker/OwnSpaceRecord.jsx): plain words, the caller's action.
// 'failed', 'offline', 'refused' and 'unread' replace what was on screen, so
// they are announced; 'gone' is too when `live` says so (it follows a
// loading state).
// When a Try again that held focus is replaced by what the retry brought (the
// record, or an answer without it), focus moves to the screen's heading
// rather than falling to the page.
import { useEffect, useLayoutEffect, useRef, useState } from 'react'
import { useLocation } from 'react-router-dom'
import { Button, Empty, Icons } from '../../ui'
import { refresh, useClaimRefused, useTrackers } from '../../state/trackerStore.js'
import { dismissToast } from '../../state/toastStore.js'

export const FAILED_LINE = 'The server didn’t answer. Check the connection and try again.'

// The toast that said a tracker was made (New tracker, Duplicate, Track this
// too) rides to its page in the navigation's state (madeState), so a "wasn't
// saved" card there can take it down. Only from this page load: history keeps
// the state across a reload, and toast ids start again.
const LOADED_AT = Date.now()
/** The navigation state for a new tracker's page: `toast` is the id pushToast gave the "made" toast. */
export const madeState = (toast) => ({ madeToast: toast, madeAt: Date.now() })

/**
 * While a "wasn't saved" card is up (`active`): claim the store's refusal of
 * `uri`, so the dropped-write toast doesn't say it again, and the toast that
 * said it was made goes (one fact, one place).
 */
export function useRefusedCard(uri, active) {
  useClaimRefused(uri, active)
  const st = useLocation().state
  const made = st?.madeAt >= LOADED_AT ? st.madeToast : null
  useEffect(() => {
    if (active && made) dismissToast(made)
  }, [active, made])
}

/** After the commit that removed the focused Try again: the new screen's h1 (or #main) takes focus. */
function handOffFocus() {
  setTimeout(() => {
    if (typeof document === 'undefined') return
    const el = document.activeElement
    if (el && el !== document.body) return
    const main = document.getElementById('main')
    const h1 = main?.querySelector('h1')
    const target = h1 || main
    if (!target) return
    if (target === h1 && !h1.hasAttribute('tabindex')) h1.setAttribute('tabindex', '-1')
    target.focus({ preventScroll: true })
  }, 0)
}

/**
 * Try again for a load that came back failed: refresh(), busy until it
 * answers, and while the store loads again on its own; or the caller's
 * `onRetry`, busy while `busy`.
 */
export function TryAgainButton({ size, variant = 'secondary', onRetry, busy: busyProp = false }) {
  const [own, setOwn] = useState(false)
  const { retrying } = useTrackers()
  const ref = useRef(null)
  const pressed = useRef(false)
  const busy = onRetry ? busyProp : own || retrying
  // Unmounted while it held focus after a press: the retry's answer replaced it.
  useLayoutEffect(
    () => () => {
      if (pressed.current && ref.current && typeof document !== 'undefined' && document.activeElement === ref.current) handOffFocus()
    },
    [],
  )
  const retry = () => {
    if (busy) return
    pressed.current = true
    if (onRetry) return onRetry()
    setOwn(true)
    Promise.resolve(refresh())
      .catch(() => {})
      .finally(() => setOwn(false))
  }
  return (
    <Button ref={ref} variant={variant} size={size} busy={busy} busyLabel="Loading again" onClick={retry}>
      Try again
    </Button>
  )
}

/**
 * @param {{ why: 'failed'|'offline'|'gone'|'refused'|'unread', title: string, action?: React.ReactNode,
 *   onRetry?: Function, busy?: boolean, live?: boolean, className?: string, children?: React.ReactNode }} props
 *   `action` is a way on (to your trackers, New tracker); 'failed' puts Try again before it.
 */
export default function MissingRecord({ why, title, action, onRetry, busy = false, live, className, children }) {
  const failed = why === 'failed'
  const error = failed || why === 'refused'
  return (
    <Empty
      className={className}
      title={title}
      icon={error ? <Icons.alert size={22} /> : why === 'offline' ? <Icons.offline size={22} /> : undefined}
      live={(live ?? why !== 'gone') || undefined}
      action={
        failed ? (
          <>
            <TryAgainButton size="sm" onRetry={onRetry} busy={busy} />
            {action}
          </>
        ) : (
          action
        )
      }
    >
      {failed ? children || FAILED_LINE : children}
    </Empty>
  )
}
