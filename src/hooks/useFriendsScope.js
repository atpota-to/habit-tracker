// useFriendsScope(now): which of Friends' views is showing (Following, All or
// Discover), and when All stands in for a Following with nothing new (D-65).
//
//   const view = useFriendsScope(now)
//   view.scope     'following' | 'all' | 'discover'
//   view.standIn   null, or why All is showing though Following is this
//                  device's view: 'nobody' | 'quiet'
//                  (utils/friendsFeed.js#quietFollowing)
//   view.line      what to say of it over the feed (standInWords); '' once you
//                  have followed someone since
//   view.step      moves with each press, never when All stands in: what the
//                  new view's fade goes by, so a feed still loading goes on
//                  loading rather than fade into itself
//   view.pick(v)   a press on the switch: kept on this device
//   view.judge     what the Following feed tells of its first read,
//                  ({ following, newest }); null when there is nothing to judge
//   view.waiting   the store hasn't read who you follow yet, so a quiet
//                  Following goes on loading: All may be about to stand in
//
// - The view last pressed is kept on this device. A stand-in is not: the next
//   visit asks again.
// - It is settled as the page opens where it can be: who you follow is known
//   and it is no one, or the page of Following read a moment ago (Home's) was
//   quiet. Else Following's own first read says, once, and the page never
//   moves by itself after that.
// - A press holds until the app is closed: someone who chose Following gets
//   it again when they come back from a profile, quiet or not.
// - Nothing is judged offline, with the AppView dark, before the store has read
//   who you follow, or by a read that failed (the feed doesn't tell).
import { useCallback, useRef, useState } from 'react'
import { useAuth } from './useAuth.js'
import { followingKey } from './useFeed.js'
import { useOwnGraph } from './useOwnRecords.js'
import { useTrackers } from '../state/trackerStore.js'
import { useOnline } from '../state/syncStore.js'
import { keptFollowing } from '../services/feedService.js'
import { supabase } from '../services/supabase.js'
import { BRIEF_MS } from '../utils/briefMemory.js'
import { newestTime, quietFollowing, standInWords } from '../utils/friendsFeed.js'

const SCOPES = ['following', 'all', 'discover']
const SCOPE_KEY = 'tracker-friends-scope'

function readScope() {
  try {
    const v = localStorage.getItem(SCOPE_KEY)
    return SCOPES.includes(v) ? v : 'following'
  } catch {
    return 'following'
  }
}
function writeScope(v) {
  try {
    localStorage.setItem(SCOPE_KEY, v)
  } catch {
    /* a per-device convenience; nothing is lost without it */
  }
}

// A view was pressed since the app opened (an account switch reloads the page).
let pressed = false

export function useFriendsScope(now = new Date()) {
  const { session } = useAuth()
  const did = session?.did || null
  const { graph } = useTrackers()
  const online = useOnline()
  const own = useOwnGraph('follow')
  const known = own === 'known'

  const [view, setView] = useState(() => {
    const scope = readScope()
    const open = { scope, standIn: null, step: 0 }
    if (scope !== 'following' || pressed || !supabase || online === false || !known) return open
    const following = graph.follows.length
    const kept = following ? keptFollowing(followingKey(did, graph)) : null
    if (following && !(kept && Date.now() - kept.at < BRIEF_MS)) return open
    const newest = newestTime((kept?.items || []).filter((i) => !graph.allBlocks.has(i.actorDid)))
    const why = quietFollowing({ following, newest, now })
    return why ? { scope: 'all', standIn: why, step: 0 } : open
  })

  const judged = useRef(false)
  const judge = useCallback(({ following, newest }) => {
    if (judged.current) return
    judged.current = true
    const why = quietFollowing({ following, newest, now: new Date() })
    if (why) setView((v) => (v.scope === 'following' ? { ...v, scope: 'all', standIn: why } : v))
  }, [])

  const pick = useCallback((scope) => {
    pressed = true
    writeScope(scope)
    setView((v) => ({ scope, standIn: null, step: v.step + 1 }))
  }, [])

  const line = view.standIn === 'nobody' && graph.follows.length ? '' : standInWords(view.standIn)
  return { ...view, line, pick, judge: known && !pressed ? judge : null, waiting: own === 'wait' && !pressed }
}

export default useFriendsScope
