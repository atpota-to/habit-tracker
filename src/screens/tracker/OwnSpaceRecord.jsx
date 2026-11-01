// One of your own trackers whose link names a space this session doesn't
// read (utils/spacesView.js#ownSpaceRecordState): private spaces don't work
// on this account, or this sign-in doesn't cover that kind of space. The
// store's whole load never read it, so its page and its settings say it
// can't be opened here, never that it is gone (architecture rule 9). Where
// the spaces check had no answer, Check again asks once more
// (spaceStore#refreshSpaces), busy until it answers; the page then reads
// as the answer says.
//
//   const unread = useOwnSpaceState(uri, why === 'gone')   // null | 'wait' | { title, line, recheck? }
//   <OwnSpaceRecord words={unread} action={…} />
import { useState } from 'react'
import { Button } from '../../ui'
import { refreshSpaces, spaceTypeCovered, useSpaces } from '../../state/spaceStore.js'
import { useSync } from '../../state/syncStore.js'
import { parseSpaceUri } from '../../utils/spaceUri.js'
import { ownSpaceRecordState } from '../../utils/spacesView.js'
import MissingRecord from '../shared/MissingRecord.jsx'

/** Only while `active` (the store would say it is gone): null, 'wait', or the page's words. */
export function useOwnSpaceState(uri, active = true) {
  const sp = useSpaces()
  const { online } = useSync()
  if (!active || !uri) return null
  return ownSpaceRecordState(uri, sp, { online: online !== false, covered: spaceTypeCovered(parseSpaceUri(uri)?.type) })
}

/** The page's state: `words` from useOwnSpaceState; `action` the way on when there is nothing to check again. */
export default function OwnSpaceRecord({ words, action, className }) {
  const { online } = useSync()
  const [checking, setChecking] = useState(false)
  const recheck = async () => {
    if (checking) return
    setChecking(true)
    try {
      await refreshSpaces({ force: true }).catch(() => null)
    } finally {
      setChecking(false)
    }
  }
  return (
    <MissingRecord
      why="unread"
      title={words.title}
      className={className}
      live
      action={
        words.recheck ? (
          <Button variant="secondary" size="sm" onClick={recheck} busy={checking} busyLabel="Checking" disabled={online === false}>
            Check again
          </Button>
        ) : (
          action
        )
      }
    >
      {words.line}
    </MissingRecord>
  )
}
