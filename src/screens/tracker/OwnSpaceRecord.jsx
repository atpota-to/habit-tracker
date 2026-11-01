// One of your own trackers whose link names a space this session doesn't
// read (utils/spacesView.js#ownSpaceRecordState): private spaces don't work
// on this account, this sign-in doesn't cover that kind of space, or the
// listing of your spaces didn't come back whole and doesn't name it. The
// store's whole load never read it, so its page and its settings say it
// can't be opened here (or didn't load, with Try again), never that it is
// gone (architecture rule 9). Where the spaces check had no answer, Check
// again asks once more (spaceStore#refreshSpaces), busy until it answers;
// a listing that didn't come back is listed again the same way; the page
// then reads as the answer says.
//
//   const unread = useOwnSpaceState(uri, why === 'gone')   // null | 'wait' | { title, line, why?, recheck?, retry? }
//   <OwnSpaceRecord words={unread} action={…} />
import { useEffect, useRef, useState } from 'react'
import { Button } from '../../ui'
import { allSpaceUris, refreshSpaces, spaceTypeCovered, useSpaces } from '../../state/spaceStore.js'
import { useTrackers } from '../../state/trackerStore.js'
import { useSync } from '../../state/syncStore.js'
import { parseSpaceUri, spaceOfUri } from '../../utils/spaceUri.js'
import { ownSpaceRecordState } from '../../utils/spacesView.js'
import MissingRecord from '../shared/MissingRecord.jsx'

// How long a page that just became readable waits for the store's load of
// the new space set before it takes the store's word again.
const SETTLE_MS = 15000

/**
 * Only while `active` (the store would say it is gone): null, 'wait', or the
 * page's words. Once it said it can't be read and then can be (Check again
 * answered, the listing came back), the store's load of that space hasn't
 * landed yet, so it waits for the next load to settle (`settledAt` moves
 * past the one it last saw; at most SETTLE_MS) rather than letting the page
 * say gone in between.
 */
export function useOwnSpaceState(uri, active = true) {
  const sp = useSpaces()
  const { online } = useSync()
  const { settledAt } = useTrackers()
  // The last load seen while it said it can't be read (`settled`), and when it became readable (`since`).
  const held = useRef({ uri: null, settled: 0, since: 0 })
  const [, tick] = useState(0)
  const space = uri ? spaceOfUri(uri) : null
  const now = !active || !uri
    ? null
    : ownSpaceRecordState(uri, sp, {
        online: online !== false,
        covered: spaceTypeCovered(parseSpaceUri(uri)?.type),
        listed: !space || allSpaceUris().includes(space),
      })
  let out = now
  if (now && now !== 'wait') held.current = { uri, settled: settledAt || 0, since: 0 }
  else if (now == null && active && held.current.uri === uri) {
    if (!held.current.since) held.current.since = Date.now()
    // No load has settled since: the one that reads the space is still out.
    if ((settledAt || 0) === held.current.settled && Date.now() - held.current.since < SETTLE_MS) out = 'wait'
    else held.current = { uri: null, settled: 0, since: 0 }
  }
  const waiting = out === 'wait' && now == null
  useEffect(() => {
    if (!waiting) return
    const t = setTimeout(() => tick((n) => n + 1), SETTLE_MS + 50)
    return () => clearTimeout(t)
  }, [waiting])
  return out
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
  // The listing didn't come back: Try again lists your spaces again.
  if (words.retry || words.why === 'offline') {
    return (
      <MissingRecord why={words.why || 'failed'} title={words.title} className={className} live onRetry={recheck} busy={checking} action={action}>
        {words.line}
      </MissingRecord>
    )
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
