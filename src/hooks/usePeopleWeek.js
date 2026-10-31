// usePeopleWeek(did, { active, now }): someone's public entries this week
// (Monday to today, D-18), for the "this week" figures on their profile's
// tiles (D15: "Run 32.1 km this week", "Reading 5h 05m").
//
//   const week = usePeopleWeek(did)  // { byTracker, loading, partial }
//
// One lean read (feedService.loadUserWeek): their public entries dated
// Monday or later, only the columns the figures need, none of the feed's
// enrichment. That keeps the figures independent of how far the Check-ins
// tab has paged. A busy account past the read's cap is marked `partial`, and
// the tiles then say "lately" rather than present an undercount as the
// week's total.
//
// `byTracker` is `{ [trackerUri]: entry[] }` in the store's entry shape
// (feedItem.entriesFromItems), this week's entries only. Degrades to empty
// while the AppView is dark, like every AppView read.
import { useEffect, useState } from 'react'
import { useAuth } from './useAuth.js'
import { loadUserWeek, WEEK_ROWS } from '../services/feedService.js'
import { entriesFromItems } from '../utils/feedItem.js'
import { weekWindow } from '../utils/dates.js'
import { markAppViewLive } from './useFriendsAppView.js'
import { ownBlockRead } from './useOwnRecords.js'

/** The most entries the week's read takes (past it the figures are `partial`). */
export const WEEK_LIMIT = WEEK_ROWS

const EMPTY = { key: '', byTracker: {}, loading: false, partial: false }

export function usePeopleWeek(did, { active = true, now = new Date() } = {}) {
  const { session } = useAuth()
  const viewerDid = session?.did || null
  const wk = weekWindow(now, now)
  const from = wk.cols[0].key
  const key = active && did ? `${did}|${from}` : ''
  const [state, setState] = useState(EMPTY)

  useEffect(() => {
    if (!key) {
      setState(EMPTY)
      return undefined
    }
    let alive = true
    setState({ key, byTracker: {}, loading: true, partial: false })
    ;(async () => {
      const { items, partial } = await loadUserWeek({ did, from, viewerDid, ...ownBlockRead(), limit: WEEK_LIMIT })
      if (!alive) return
      if (items.length) markAppViewLive()
      const thisWeek = items.filter((i) => i?.date && i.date >= from)
      setState({ key, byTracker: entriesFromItems(thisWeek), loading: false, partial })
    })().catch(() => alive && setState({ key, byTracker: {}, loading: false, partial: false }))
    return () => {
      alive = false
    }
    // `from` is in the key; viewerDid only changes on a new sign-in.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key, viewerDid])

  // A render between a change of person and its effect reads as loading.
  if (state.key !== key) return { byTracker: {}, loading: !!key, partial: false }
  return { byTracker: state.byTracker, loading: state.loading, partial: state.partial }
}

export default usePeopleWeek
