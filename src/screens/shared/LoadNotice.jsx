// A load that failed over what it didn't stop, in one line (spec §10.5):
// Trackers and its board over the list, a tracker's page and its settings
// over the cached figures. The line is ink with the alert icon (offline, the
// offline one), and Try again follows it, in the text's column when it wraps.
import { Icons } from '../../ui'
import { APP_NAME } from '../../constants/app.js'
import { TryAgainButton } from './MissingRecord.jsx'
import s from './LoadNotice.module.css'

// Trackers' and the board's words for a load that came back without every
// read whole: a server that didn't answer, a space's listing cut at its page
// cap (it did answer), so the words fit both.
export const STALE_LINE = `These may be out of date: ${APP_NAME} couldn’t read them all.`

/**
 * The line for a load that failed while there is something to show: the first
 * load failed but some were made since ('error'), or this device's copy
 * didn't refresh (a snapshot, and no whole load this session: `settledAt`
 * without `loadedAt`): `stale` says so, in the screen's words. null when
 * there is nothing to say.
 */
export function loadNotice({ status, loadedAt, settledAt, total, online = true, stale = STALE_LINE }) {
  if (!total) return null
  if (status === 'error') return online ? { text: 'Your other trackers didn’t load.', retry: true } : { text: 'Your other trackers load once you’re back online.', retry: false, offline: true }
  if (status === 'ready' && settledAt && !loadedAt && online) return { text: stale, retry: true }
  return null
}

/**
 * loadNotice's line: always mounted, so its words are announced when they
 * arrive. Saying nothing it takes no room (out of the flow, so no gap of the
 * column it sits in falls around it).
 */
export default function LoadNotice({ notice, className }) {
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
            <TryAgainButton size="sm" variant="text" />
          </span>
        )}
      </div>
    </div>
  )
}
