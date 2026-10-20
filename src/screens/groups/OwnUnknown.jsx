// Your own challenges while the store can't say what they are
// (hooks/useOwnRecords: a failed first load, or offline with nothing on this
// device): never "No challenges yet", which would be a guess. While the load
// is on its way, a row's shape; failed, it says so with Try again (the whole
// store loads again, busy until it answers); offline, that they load once
// the device is back online. While it says so the app's own load-error toast
// stands aside (state/loadErrorStore.js): one fact, one place.
//
//   <OwnUnknown own={own} />          own: 'wait' | 'failed' | 'offline'
//
// useStoreRetry() is the Try again on its own, for a screen that puts it
// somewhere else (the challenge page's foot).
import { useState } from 'react'
import { Loading, SkeletonRow } from '../../ui'
import { refresh } from '../../state/trackerStore.js'
import { useLoadErrorCard } from '../../state/loadErrorStore.js'
import ReadFailed from '../friends/ReadFailed.jsx'

export const OWN_FAILED = 'Couldn’t load your challenges.'
export const OWN_OFFLINE = 'Your challenges load when you’re back online.'

/** `{ retry, busy }`: load the whole store again, busy until it answers. */
export function useStoreRetry() {
  const [busy, setBusy] = useState(false)
  const retry = () => {
    if (busy) return
    setBusy(true)
    Promise.resolve(refresh())
      .catch(() => {})
      .finally(() => setBusy(false))
  }
  return { retry, busy }
}

export default function OwnUnknown({ own, className, label = 'Loading your challenges' }) {
  const { retry, busy } = useStoreRetry()
  useLoadErrorCard(own === 'failed' || own === 'offline')
  if (own === 'wait') {
    return (
      <Loading label={label} className={className}>
        <SkeletonRow />
      </Loading>
    )
  }
  return (
    <ReadFailed onRetry={retry} busy={busy} offline={OWN_OFFLINE} className={className}>
      {OWN_FAILED}
    </ReadFailed>
  )
}
