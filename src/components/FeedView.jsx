import { useState, useEffect, useCallback, useMemo, useRef } from 'react'
import { Words, Toggle2, Btn, Empty, SkeletonLines, Inspector, InspectorSection } from './mt/index.js'
import { Timeline } from './mt/timeline/index.js'
import { Log } from './mt/log/index.js'
import { useChrome } from '../hooks/useChrome.js'
import { useIsMobile } from '../hooks/useIsMobile.js'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers, likeSubject, unlikeSubject, isFollowing } from '../state/trackerStore.js'
import { useTimelineView, shift, today as goToday } from '../state/timelineStore.js'
import { openActivity, openUserProfile } from '../state/uiStore.js'
import { loadGlobalFeed, loadFollowingFeed, FEED_SUBJECT_COLLECTION } from '../services/feedService.js'
import { isDiscoveryConfigured } from '../services/discoveryService.js'
import { supabase } from '../services/supabase.js'
import { canEngage, engagementBlockedReason } from '../utils/engagement.js'
import { dayKey } from '../utils/timeline.js'
import {
  feedDayWindow,
  marksForItems,
  peopleLanes,
  feedLogDays,
  myFeedItems,
  runningItem,
  whoOf,
} from '../utils/feedTimeline.js'
import FeedInspector from './FeedInspector.jsx'
import DiscoverView from './DiscoverView.jsx'
import PeopleSearch from './PeopleSearch.jsx'
import PullToRefresh from './PullToRefresh.jsx'

const SCOPES = [
  { id: 'global', label: 'Global' },
  { id: 'following', label: 'Following' },
  { id: 'discover', label: 'Discover' },
]

const VIEWS = [
  { id: 'timeline', label: 'Timeline' },
  { id: 'log', label: 'Log' },
]

const SHOW = [
  { id: 'all', label: 'All' },
  { id: 'results', label: 'Results' },
  { id: 'notes', label: 'Notes' },
]

const VIEW_KEY = 'tracker-feed-view'
const PAGE = 40

function loadView() {
  try {
    const v = localStorage.getItem(VIEW_KEY)
    return v === 'log' || v === 'timeline' ? v : 'timeline'
  } catch {
    return 'timeline'
  }
}

const isNotes = (it) => it.substrate === 'list' || it.substrate === 'dataset' || it.type === 'milestone'

// SESSIONS — the same records read two ways (MULTITRACK §F, §G).
//
// Across: an hour ruler over one lane per person, you first, marks in ink
// (a block is a timed session, a tick a logged figure, a flag a note or a
// row). Down: the Log — time · who · track · entry · their total, newest at
// the bottom, imports never in it. The scope words choose whose marks:
// Global, Following, or Discover (public tracks other people made).
//
// The AppView is the source of everyone else's marks; it degrades to empty
// and says so. Your own lane is drawn from your own records either way, so
// the screen is never a false zero.
export default function FeedView() {
  const { session } = useAuth()
  const did = session?.did
  const { follows, blocks, likes, trackers, entriesByTracker, runningTimer } = useTrackers()
  const followeeDids = follows.map((f) => f.value?.subject).filter(Boolean)
  const blockedList = blocks.map((b) => b.value?.subject).filter(Boolean)
  const isMobile = useIsMobile()

  const [tab, setTab] = useState('global')
  const [view, setView] = useState(loadView)
  const [show, setShow] = useState('all')
  const [selected, setSelected] = useState(null)
  const [items, setItems] = useState([])
  const [loading, setLoading] = useState(true)
  const [loadingMore, setLoadingMore] = useState(false)
  // A full page means there's probably an older one; a short page is the end.
  const [hasMore, setHasMore] = useState(false)
  const [followingCount, setFollowingCount] = useState(0)
  const moreBusy = useRef(false)
  // Discover manages its own fetch/skeleton; the key remounts it on refresh.
  const [discoverSort, setDiscoverSort] = useState('popular')
  const [discoverKey, setDiscoverKey] = useState(0)

  const { sessions } = useTimelineView()
  const anchor = sessions.anchor
  // The playhead and the running clip re-render on a clock, not an animation
  // (§A.5): once every half minute is enough for a minute figure.
  const [tick, setTick] = useState(0)
  useEffect(() => {
    const id = setInterval(() => setTick((t) => t + 1), 30000)
    return () => clearInterval(id)
  }, [])
  const now = useMemo(() => new Date(), [tick])
  const configured = !!supabase

  const pickView = (v) => {
    setView(v)
    setSelected(null)
    try {
      localStorage.setItem(VIEW_KEY, v)
    } catch {
      /* private mode — the in-memory reading still works */
    }
  }

  const fetchPage = useCallback(
    async (before) => {
      if (tab === 'global') {
        return { page: await loadGlobalFeed({ viewerDid: did, blockedDids: blockedList, limit: PAGE, before }) }
      }
      const { items: page, followingCount: n } = await loadFollowingFeed({
        did,
        followees: followeeDids,
        blockedDids: blockedList,
        limit: PAGE,
        before,
      })
      return { page, followingCount: n }
    },
    // Re-run when the follow set (following feed) OR the block set changes.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [tab, did, tab === 'following' ? followeeDids.join(',') : '', blockedList.join(',')],
  )

  const refresh = useCallback(async () => {
    if (tab === 'discover') {
      // Not a timeline: remount DiscoverView so it refetches with its own
      // skeleton, and make sure nothing is left spinning out here.
      setLoading(false)
      setDiscoverKey((k) => k + 1)
      return
    }
    setLoading(true)
    try {
      const { page, followingCount: n } = await fetchPage(null)
      setItems(page)
      setHasMore(page.length === PAGE)
      if (n != null) setFollowingCount(n)
    } finally {
      setLoading(false)
    }
  }, [tab, fetchPage])

  // Older pages: cursor = the last item's indexed_at; appended results dedupe
  // by id in case an item straddles the cursor boundary.
  const loadMore = async () => {
    const cursor = items[items.length - 1]?.indexedAt
    if (!cursor || moreBusy.current) return
    moreBusy.current = true
    setLoadingMore(true)
    try {
      const { page } = await fetchPage(cursor)
      setItems((prev) => {
        const seen = new Set(prev.map((i) => i.id))
        return [...prev, ...page.filter((i) => !seen.has(i.id))]
      })
      setHasMore(page.length === PAGE)
    } finally {
      moreBusy.current = false
      setLoadingMore(false)
    }
  }

  useEffect(() => {
    // Discover fetches itself on mount — running refresh here would remount it
    // and fetch twice on every switch to the tab.
    if (tab === 'discover') return
    refresh()
  }, [tab, refresh])

  const chrome = useMemo(
    () => ({
      title: 'Sessions',
      centre: tab === 'discover' ? null : <Toggle2 value={view} onChange={pickView} options={VIEWS} ariaLabel="Reading" />,
      right: view === 'log' && tab !== 'discover' ? <span className="mt-caps--s">Imports hidden</span> : null,
      // The lanes and the Log place their own columns (§C.1); the shell owns
      // the class, so nothing here cancels a gutter with a negative margin.
      page: 'flush',
      zoom:
        view === 'log' && tab !== 'discover' ? (
          <>
            <span className="mt-dim">Show</span>
            <Words value={show} onChange={setShow} options={SHOW} ariaLabel="Show" />
          </>
        ) : null,
    }),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [view, tab, show],
  )
  useChrome(chrome)

  /* ---- what the two readings draw ---------------------------------------- */

  const mine = useMemo(
    () => myFeedItems(trackers, entriesByTracker, { did, handle: session?.handle, now }),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [trackers, entriesByTracker, did, session?.handle],
  )
  const live = useMemo(() => runningItem(runningTimer, trackers, now, did), [runningTimer, trackers, did, now])

  const dayStr = dayKey(anchor)
  const myToday = useMemo(
    () => [...mine.filter((it) => it.date === dayStr), ...(live && live.date === dayStr ? [live] : [])],
    [mine, dayStr, live],
  )
  const theirToday = useMemo(() => items.filter((it) => it.date === dayStr), [items, dayStr])

  const lanes = useMemo(
    () => peopleLanes(theirToday, { myDid: did, myItems: myToday }),
    [theirToday, did, myToday],
  )
  const win = useMemo(
    () => feedDayWindow(anchor, [...myToday, ...theirToday], now),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [anchor, myToday, theirToday],
  )
  const marksByTrack = useMemo(() => {
    const out = {}
    for (const l of lanes) out[l.key] = marksForItems(l.items, win)
    return out
  }, [lanes, win])

  // The Log reads the AppView when it is live and your own records when it is
  // not — either way, one item can only appear once.
  const logSource = configured ? items : live ? [...mine, live] : mine
  const filtered = useMemo(
    () => (show === 'all' ? logSource : logSource.filter((it) => (show === 'notes' ? isNotes(it) : !isNotes(it)))),
    [logSource, show],
  )
  // With the AppView dark every line is yours, so the Log drops the WHO
  // column and reads as the personal one — "their total" over your own totals
  // would be the screen arguing with itself.
  const days = useMemo(
    () => feedLogDays(filtered, { now, myDid: did, who: configured }),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [filtered, did, configured],
  )

  // §F: the newest line sits at the bottom and the list OPENS there. Once per
  // reading/scope, and never again — a reader scrolling back through older
  // days is not dragged forward.
  const atEnd = useRef(false)
  useEffect(() => {
    atEnd.current = false
  }, [view, tab])
  useEffect(() => {
    if (view !== 'log' || tab === 'discover' || atEnd.current || days.length === 0) return
    atEnd.current = true
    window.scrollTo(0, document.documentElement.scrollHeight)
  }, [view, tab, days.length])

  const byId = useMemo(() => {
    const m = new Map()
    for (const it of [...mine, ...items]) m.set(it.id, it)
    if (live) m.set(live.id, live)
    return m
  }, [mine, items, live])
  const selItem = selected ? byId.get(selected) : null

  /* ---- the bodies --------------------------------------------------------- */

  const inspector = selItem ? (
    <FeedInspector
      uri={selItem.uri}
      item={selItem}
      head="Selected mark"
      onClose={() => setSelected(null)}
    />
  ) : null

  const legend = (
    <div className="mt-feed-legend">
      <span>
        <span className="mt-feed-key mt-feed-key--block" aria-hidden="true" /> a timed session
      </span>
      <span>
        <span className="mt-feed-key mt-feed-key--tick" aria-hidden="true" /> a logged figure
      </span>
      <span>
        <span className="mt-feed-key mt-feed-key--flag" aria-hidden="true" /> a note or a row
      </span>
    </div>
  )

  const timelineBody = (
    <>
      <div className="mt-feed-tl">
        <Timeline
          zoom="day"
          window={win}
          now={now}
          anchor={anchor}
          tracks={lanes.map((l) => ({ uri: l.key, name: l.name, reading: l.sub }))}
          marksByTrack={marksByTrack}
          selected={selected}
          onSelect={(id) => setSelected(id)}
          onShift={(d) => shift(d, 'sessions')}
          onToday={() => goToday('sessions')}
          rulerLabel="Person"
          playheadLabel={`NOW ${String(now.getHours()).padStart(2, '0')}:${String(now.getMinutes()).padStart(2, '0')}`}
          labelCol={96}
        />
      </div>
      {legend}
      {selItem ? null : (
        <p className="mt-feed-hint mt-meta mt-dim">Tap a mark to read it.</p>
      )}
    </>
  )

  const older =
    hasMore && configured ? (
      <div className="mt-feed-more">
        <Btn variant="line" block onClick={loadMore} disabled={loadingMore}>
          {loadingMore ? 'Loading older activity…' : 'Show older activity'}
        </Btn>
      </div>
    ) : null

  const logBody = (
    <>
      {older}
      <Log
        days={days}
        selected={selected}
        columns={configured ? 'feed' : 'personal'}
        onSelect={(id) => setSelected(id)}
        renderExpansion={isMobile ? (line) => <LineActions item={line.item} likes={likes} viewerDid={did} /> : undefined}
      />
    </>
  )

  let body
  if (tab === 'discover') {
    // DiscoverView carries its own search, filter words, sort, skeleton and
    // coming-online state.
    body = <DiscoverView key={discoverKey} sort={discoverSort} onSortChange={setDiscoverSort} />
  } else if (!configured) {
    // The dark AppView doesn't switch off what never needed it: follows are
    // records in your own repo and your marks are already saved, so the
    // screen shows your own lane and says the rest is coming.
    body = (
      <>
        <Empty
          title="Not switched on yet"
          copy={
            tab === 'following'
              ? 'The feed lights up soon — you can follow people now, and their public marks will be waiting here.'
              : 'Everything you log is already saved to your account — other people’s marks appear here the moment it goes live.'
          }
        />
        {view === 'timeline' ? timelineBody : logBody}
        {tab === 'following' ? <div className="mt-feed-pad"><PeopleSearch /></div> : null}
      </>
    )
  } else if (loading && items.length === 0) {
    body = <SkeletonLines n={6} />
  } else if (items.length === 0) {
    body =
      tab === 'following' ? (
        <>
          <Empty
            title={followingCount === 0 ? 'Follow people to build your feed' : 'Nothing from your follows yet'}
            copy={
              followingCount === 0
                ? 'Find people below, or follow anyone in the Global feed. Their public marks show up here.'
                : 'The people you follow haven’t logged anything public yet.'
            }
          />
          <div className="mt-feed-pad">
            <PeopleSearch />
          </div>
        </>
      ) : (
        <Empty
          title="No public activity yet"
          copy="When people log to public tracks, it shows up here. Make a track public to join in."
        />
      )
  } else {
    body = view === 'timeline' ? timelineBody : logBody
  }

  // A note or a refresh over a scope that can't fetch is the head arguing with
  // the body — chrome keys off the same truth the body uses.
  const fetchable = tab === 'discover' ? isDiscoveryConfigured() : configured

  return (
    <PullToRefresh onRefresh={refresh}>
      <div className="mt-feed">
        <div className="mt-feed-scope">
          <Words value={tab} onChange={setTab} options={SCOPES} ariaLabel="Whose marks" />
          {fetchable && tab !== 'discover' && items.length > 0 ? (
            <span className="mt-caps--s">{`${new Set(items.map((i) => i.actorDid)).size} people`}</span>
          ) : null}
        </div>

        <div className={isMobile ? undefined : 'mt-feed-desk'}>
          <div className="mt-feed-main">{body}</div>
          {tab === 'discover' ? null : isMobile ? (
            inspector
          ) : (
            inspector || (
              <Inspector>
                <InspectorSection label="Selected mark">
                  <p className="mt-meta mt-dim">Choose a line to read it, note it or reply.</p>
                </InspectorSection>
              </Inspector>
            )
          )}
        </div>
      </div>
    </PullToRefresh>
  )
}

// The words under a selected line (Feed-Log.dc.html): who noted it, the two
// verbs, and the way to the person's own tracks. The gate here is the cheap
// one — the local follow store only — so an unknown owner→viewer edge hides
// the verb rather than promising it; the thread does the authoritative check.
function LineActions({ item, likes, viewerDid }) {
  if (!item) return null
  const mode = item.engagement || 'everyone'
  const isMine = item.actorDid && item.actorDid === viewerDid
  const liked = likes.some((l) => l.value?.subject === item.uri)
  const delta = (liked ? 1 : 0) - (item.likedByMe ? 1 : 0)
  const count = Math.max(0, (item.likeCount || 0) + delta)
  const allowed =
    isMine ||
    canEngage({
      ownerDid: item.actorDid,
      viewerDid,
      mode,
      rel: { viewerFollowsOwner: isFollowing(item.actorDid), ownerFollowsViewer: null },
    })
  const note = () => {
    if (liked) unlikeSubject(item.uri)
    else likeSubject({ subjectUri: item.uri, subjectDid: item.actorDid, subjectCollection: FEED_SUBJECT_COLLECTION })
  }
  return (
    <>
      <span>{count > 0 ? `noted by ${count}` : 'not noted yet'}</span>
      {allowed ? (
        <button type="button" className="mt-feed-x-word" onClick={note} aria-pressed={liked}>
          {liked ? 'Noted' : 'Note it'}
        </button>
      ) : (
        <span>{engagementBlockedReason(mode) || 'Responses are limited here.'}</span>
      )}
      <button type="button" className="mt-feed-x-word" onClick={() => openActivity(item.uri, item)}>
        {allowed ? 'Reply' : 'Read the thread'}
      </button>
      {item.actorDid ? (
        <button
          type="button"
          className="mt-feed-x-word mt-feed-x-end"
          onClick={() =>
            openUserProfile(item.actorDid, {
              handle: item.actorHandle,
              displayName: item.actorName,
              avatar: item.actorAvatar,
            })
          }
        >
          {`${whoOf(item, viewerDid) === 'you' ? 'Your' : 'Their'} tracks ›`}
        </button>
      ) : null}
    </>
  )
}
