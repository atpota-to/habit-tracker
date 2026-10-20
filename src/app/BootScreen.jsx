// BootScreen: the screen while the session or the first load resolves
// (html[data-app="booting"]). Skeleton blocks at a page's real shape, inside
// the shell's chrome for a returning user while the session resolves (Shell
// booting) or alone.
//
// `offline`: signed in with nothing on this device to show yet (no
// snapshot) and the device is offline, so the first load can't run. Rather
// than skeletons that never resolve, it says so; the reconnect resync loads
// the account and the app opens on its own. The title already says offline,
// so the sync status shows only for changes still to sync.
import { Loading, PageBody, Skeleton, SkeletonRow, SkeletonText } from '../ui'
import { useSync } from '../state/syncStore.js'
import { Screen, ScreenHeader } from './Screen.jsx'
import s from './BootScreen.module.css'

const OFFLINE = {
  title: 'You’re offline',
  text: 'Your trackers load as soon as you’re back online.',
}

export default function BootScreen({ name = 'booting', label = 'Loading your trackers', offline = false }) {
  const { pending } = useSync()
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
          <div className={s.blocks}>
            <Skeleton width="55%" height={34} radius={10} />
            <Skeleton height={180} radius={32} />
            <SkeletonText lines={2} />
            <SkeletonRow />
            <SkeletonRow />
            <SkeletonRow />
          </div>
        </Loading>
      </PageBody>
    </Screen>
  )
}
