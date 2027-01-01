// usePeopleWeek(did, { active, now }): someone's public entries this week
// (Monday to today, D-18), for the "this week" figures on their profile's
// tiles (D15: "Run 32.1 km this week", "Reading 5h 05m").
//
//   const week = usePeopleWeek(did)  // { byTracker, latest, loading, partial }
//
// Their activity is read newest first by when the AppView indexed it
// (feedService.loadRecentEntries, a hundred at a time), as far as Monday's
// midnight: everything older was indexed before the week began, so it can't
// hold an entry for this week. An account so busy that the reader stops first
// is marked `partial`, and the tiles then say "lately" rather than present an
// undercount as the week's total. It reads only what a tile draws, so the
// figures are there one answer after the blocks are known; the Check-ins tab
// reads its own cards (hooks/useUserProfile).
//
// `byTracker` is `{ [trackerUri]: entry[] }` in the store's entry shape
// (feedItem.entriesFromItems), this week's entries only; `latest` the same of
// the newest thirty whatever their day, where a list's latest note may be.
// Degrades to empty while the AppView is dark, like every AppView read.
import { useEffect, useState } from 'react'
import { useAuth } from './useAuth.js'
import { loadRecentEntries } from '../services/feedService.js'
import { entriesFromItems } from '../utils/feedItem.js'
import { weekWindow } from '../utils/dates.js'
import { markAppViewLive } from './useFriendsAppView.js'
import { ownBlockRead } from './useOwnRecords.js'

const LATEST = 30
const NONE = { byTracker: {}, latest: {}, partial: false }

export function usePeopleWeek(did, { active = true, now = new Date() } = {}) {
  const { session } = useAuth()
  const viewerDid = session?.did || null
  const wk = weekWindow(now, now)
  const from = wk.cols[0].key
  const monday = wk.start.getTime()
  const key = active && did ? `${did}|${from}` : ''
  const [state, setState] = useState({ key: '', ...NONE })

  useEffect(() => {
    if (!key) return undefined
    let alive = true
    loadRecentEntries({ did, since: monday, viewerDid, ...ownBlockRead() }).then(({ items, partial }) => {
      if (!alive) return
      if (items.length) markAppViewLive()
      setState({ key, byTracker: entriesFromItems(items.filter((i) => i.date && i.date >= from)), latest: entriesFromItems(items.slice(0, LATEST)), partial })
    })
    return () => {
      alive = false
    }
    // `monday` follows `from`; viewerDid only changes on a new sign-in.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key, viewerDid])

  // Until the read for this person's week has come back it is loading.
  const { byTracker, latest, partial } = state.key === key ? state : NONE
  return { byTracker, latest, loading: !!key && state.key !== key, partial }
}

export default usePeopleWeek
