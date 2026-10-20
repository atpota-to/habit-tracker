// usePeopleWeek(did, { active, now }): someone's public entries this week
// (Monday to today, D-18), for the "this week" figures on their profile's
// tiles (D15: "Run 32.1 km this week", "Reading 5h 05m").
//
//   const week = usePeopleWeek(did)  // { byTracker, loading, partial }
//
// Their activity is paged newest first by when the AppView indexed it
// (feedService.loadUserFeed), so the reader keeps paging until a page
// reaches back past Monday's midnight: everything older was indexed before
// the week began, so it can't hold an entry for this week. That makes the
// figures independent of how far the Check-ins tab has paged. A busy
// account that runs past the page cap is marked `partial`, and the tiles
// then say "lately" rather than present an undercount as the week's total.
//
// `byTracker` is `{ [trackerUri]: entry[] }` in the store's entry shape
// (feedItem.entriesFromItems), this week's entries only. Degrades to empty
// while the AppView is dark, like every AppView read.
import { useEffect, useState } from 'react'
import { useAuth } from './useAuth.js'
import { blockedDids } from '../state/trackerStore.js'
import { loadUserFeed } from '../services/feedService.js'
import { entriesFromItems } from '../utils/feedItem.js'
import { weekWindow } from '../utils/dates.js'
import { markAppViewLive } from './useFriendsAppView.js'

export const WEEK_PAGE = 50
export const WEEK_MAX_PAGES = 8

const EMPTY = { key: '', byTracker: {}, loading: false, partial: false }

export function usePeopleWeek(did, { active = true, now = new Date() } = {}) {
  const { session } = useAuth()
  const viewerDid = session?.did || null
  const wk = weekWindow(now, now)
  const from = wk.cols[0].key
  const monday = wk.start.getTime()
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
      const items = []
      let before = null
      let partial = false
      for (let page = 0; page < WEEK_MAX_PAGES; page++) {
        const got = await loadUserFeed({ did, viewerDid, blockedDids: blockedDids(), limit: WEEK_PAGE, before })
        if (!alive) return
        items.push(...got)
        const last = got[got.length - 1]
        const lastAt = Date.parse(last?.indexedAt || last?.createdAt || '')
        if (got.length < WEEK_PAGE || !last?.indexedAt || (Number.isFinite(lastAt) && lastAt < monday)) break
        before = last.indexedAt
        if (page === WEEK_MAX_PAGES - 1) partial = true
      }
      if (items.length) markAppViewLive()
      const thisWeek = items.filter((i) => i?.date && i.date >= from)
      setState({ key, byTracker: entriesFromItems(thisWeek), loading: false, partial })
    })().catch(() => alive && setState({ key, byTracker: {}, loading: false, partial: false }))
    return () => {
      alive = false
    }
    // `monday` follows `from`; viewerDid only changes on a new sign-in.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key, viewerDid])

  // A render between a change of person and its effect reads as loading.
  if (state.key !== key) return { byTracker: {}, loading: !!key, partial: false }
  return { byTracker: state.byTracker, loading: state.loading, partial: state.partial }
}

export default usePeopleWeek
