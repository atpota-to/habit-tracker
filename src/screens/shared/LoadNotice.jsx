// A load that failed over what it didn't stop, in one line (spec §10.5):
// Trackers and its board over the list, a tracker's page and its settings
// over the cached figures. The line is ink with the alert icon (offline, the
// offline one), and Try again follows it, in the text's column when it wraps.
import { Icons } from '../../ui'
import { TryAgainButton } from './MissingRecord.jsx'
import s from './LoadNotice.module.css'

/**
 * The line for a load that failed while there is something to show: the first
 * load failed but some were made since ('error'), or this device's copy
 * didn't refresh (a snapshot, and no whole load this session: `settledAt`
 * without `loadedAt`): `stale` says so, in the screen's words. null when
 * there is nothing to say. `ended`: the session is over (useAuth's
 * `needsSignIn`), so the server did answer, and the app's own toast says what.
 */
export function loadNotice({ status, loadedAt, settledAt, total, online = true, ended = false, stale = ended ? 'These may be out of date.' : 'These may be out of date. The server didn’t answer.' }) {
  if (!total) return null
  if (status === 'error') return online ? { text: 'Your other trackers didn’t load.', retry: true } : { text: 'Your other trackers load once you’re back online.', retry: false, offline: true }
  if (status === 'ready' && settledAt && !loadedAt && online) return { text: stale, retry: true }
  return null
}

/**
 * loadNotice's line: always mounted, so its words are announced when they
 * arrive. Saying nothing it takes no room (out of the flow, so no gap of the
 * column it sits in falls around it). `onRetry` (busy while `busy`) for a read
 * of the screen's own; without it Try again loads the store.
 */
export default function LoadNotice({ notice, className, onRetry, busy }) {
  const Icon = notice?.offline ? Icons.offline : Icons.alert
  return (
    <div className={notice ? [s.note, className].filter(Boolean).join(' ') : 'sr'}>
      {notice && <Icon size={18} className={s.icon} />}
      <div className={notice ? s.body : undefined}>
        <p role="status" className={s.text}>
          {notice?.text}
        </p>
        {notice?.retry && (
          <span className={s.retry}>
            <TryAgainButton size="sm" variant="text" onRetry={onRetry} busy={busy} />
          </span>
        )}
      </div>
    </div>
  )
}
