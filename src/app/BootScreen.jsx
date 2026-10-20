// BootScreen: the screen while the session or the first load resolves
// (html[data-app="booting"]). Skeleton blocks at a page's real shape, inside
// the shell's chrome for a returning user while the session resolves (Shell
// booting) or alone. Home's hero is drawn only at /; any other page is a
// title over rows (with the back link's place on a sub-page), so a page that
// is a list of rows doesn't open as a big card first.
//
// `offline`: signed in with nothing on this device to show yet (no
// snapshot) and the device is offline, so the first load can't run. Rather
// than skeletons that never resolve, it says so; the reconnect resync loads
// the account and the app opens on its own. The title already says offline,
// so the sync status shows only for changes still to sync.
import { useLocation } from 'react-router-dom'
import { Loading, PageBody, Skeleton, SkeletonRow, SkeletonText } from '../ui'
import { useSync } from '../state/syncStore.js'
import { BOARD_PATH, FRIENDS_PATH, HOME_PATH, TRACKERS_PATH, YOU_PATH } from './nav.js'
import { Screen, ScreenHeader } from './Screen.jsx'
import s from './BootScreen.module.css'

const OFFLINE = {
  title: 'You’re offline',
  text: 'Your trackers load as soon as you’re back online.',
}

// The pages with no back link: the four places (and the Trackers board).
const TAB_PAGES = new Set([TRACKERS_PATH, BOARD_PATH, FRIENDS_PATH, YOU_PATH])

function shapeOf(pathname) {
  const p = `/${String(pathname || '').replace(/^\/+|\/+$/g, '')}`
  if (p === HOME_PATH) return 'home'
  return TAB_PAGES.has(p) ? 'tab' : 'sub'
}

export default function BootScreen({ name = 'booting', label = 'Loading your trackers', offline = false }) {
  const { pending } = useSync()
  const shape = shapeOf(useLocation().pathname)
  if (offline) {
    return (
      <Screen name={name} label={OFFLINE.title} data-offline="">
        <ScreenHeader title={OFFLINE.title} description={OFFLINE.text} sync={pending > 0} />
        <Loading label={`${OFFLINE.title}. ${OFFLINE.text}`} />
      </Screen>
    )
  }
  return (
    <Screen name={name} label={label}>
      <h1 className="sr">{label}</h1>
      <PageBody className={s.body}>
        <Loading label={label}>
          {shape === 'home' ? (
            <div className={s.blocks}>
              <Skeleton width="55%" height={34} radius={10} />
              <Skeleton height={180} radius={32} />
              <SkeletonText lines={2} />
              <SkeletonRow />
              <SkeletonRow />
              <SkeletonRow />
            </div>
          ) : (
            <div className={s.blocks}>
              {shape === 'sub' && <Skeleton width={72} height={20} radius={10} />}
              <Skeleton width="55%" height={34} radius={10} />
              <SkeletonRow />
              <SkeletonRow />
              <SkeletonRow />
              <SkeletonRow />
              <SkeletonRow />
            </div>
          )}
        </Loading>
      </PageBody>
    </Screen>
  )
}
