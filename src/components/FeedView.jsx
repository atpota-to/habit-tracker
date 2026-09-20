import { useState, useEffect, useCallback, useLayoutEffect, useMemo, useRef } from 'react'
import { Words, Toggle2, Btn, Empty, SkeletonLines, Inspector, InspectorSection } from './mt/index.js'
import { Timeline } from './mt/timeline/index.js'
import { Log } from './mt/log/index.js'
import { useChrome } from '../hooks/useChrome.js'
import { useIsMobile } from '../hooks/useIsMobile.js'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers, likeSubject, unlikeSubject, isFollowing, spaceOf } from '../state/trackerStore.js'
import { useTimelineView, shift, today as goToday } from '../state/timelineStore.js'
import { openActivity, openUserProfile } from '../state/uiStore.js'
import { loadGlobalFeed, loadFollowingFeed, FEED_SUBJECT_COLLECTION } from '../services/feedService.js'
import { isDiscoveryConfigured } from '../services/discoveryService.js'
import { supabase } from '../services/supabase.js'
import { canEngage, engagementBlockedReason } from '../utils/engagement.js'
import { dayName, isoWeek } from '../utils/timeline.js'
import {
  feedWindow,
  itemsInWindow,
  marksForItems,
  peopleLanes,
  feedLogDays,
  myFeedItems,
  runningItem,
  whoOf,
  trackOf,
  clockOf,
  feedEntryText,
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

const ZOOMS = [
  { id: 'day', label: 'Day' },
  { id: 'week', label: 'Week' },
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

// RESULTS vs NOTES splits by what was logged, exactly as the timeline's
// shapes do: a figure (tick) against words (flag) — a note, a dataset row, a
// match result, a project step.
const isNotes = (it) =>
  it.substrate === 'list' || it.substrate === 'dataset' || it.substrate === 'game' || it.type === 'milestone'

const hhmm = (d) => `${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`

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
  const [zoom, setZoom] = useState('day')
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

  /* ---- what the two readings draw ---------------------------------------- */

  // Your own marks stand in for the public feed while the consumer is dark, so
  // they show what the feed WOULD show. A track kept in a permissioned space
  // never reaches the feed at all — there is no firehose for permissioned data
  // — and drawing one here would suggest otherwise (docs/SPACES.md). Its marks
  // live in its own solo and on your Profile tab.
  const shown = useMemo(() => trackers.filter((t) => !spaceOf(t)), [trackers])
  const mine = useMemo(
    () => myFeedItems(shown, entriesByTracker, { did, handle: session?.handle, now }),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [shown, entriesByTracker, did, session?.handle],
  )
  const live = useMemo(() => runningItem(runningTimer, shown, now, did), [runningTimer, shown, did, now])

  const mineAll = useMemo(() => (live ? [...mine, live] : mine), [mine, live])
  const win = useMemo(
    () => feedWindow(zoom, anchor, [...mineAll, ...items], now),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [zoom, anchor, mineAll, items],
  )
  const myWin = useMemo(() => itemsInWindow(mineAll, win), [mineAll, win])
  const theirWin = useMemo(() => itemsInWindow(items, win), [items, win])

  const lanes = useMemo(
    () => peopleLanes(theirWin, { myDid: did, myItems: myWin }),
    [theirWin, did, myWin],
  )
  const marksByTrack = useMemo(() => {
    const out = {}
    for (const l of lanes) out[l.key] = marksForItems(l.items, win)
    return out
  }, [lanes, win])

  // The Log reads the AppView when it is live and your own records when it is
  // not — either way, one item can only appear once.
  const logSource = configured ? items : mineAll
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

  const peopleCount = configured && items.length > 0 ? new Set(items.map((i) => i.actorDid)).size : 0

  /* ---- the chrome ---------------------------------------------------------
     Feed-Log.dc.html: "Sessions · Sat 19" and the Timeline | Log pair in the
     left cluster, the scope words in their own 32px row. Desktop-FeedLog
     moves the scopes to the bar's centre and puts the reading's status line
     ("12 people · imports hidden · now 14:32") at its right (§C.2). */

  const clock = hhmm(now)
  const windowWord = zoom === 'week' ? `Week ${isoWeek(anchor)}` : dayName(anchor)
  const title = tab === 'discover' ? 'Sessions' : `Sessions · ${windowWord}`

  const showWords = (
    <span className="mt-feed-showrow mt-feed-footrow">
      <span className="mt-flex mt-gap-3">
        <span className="mt-dim">Show</span>
        <Words value={show} onChange={setShow} options={SHOW} ariaLabel="Show" />
      </span>
      {isMobile ? <span className="mt-feed-showend">Imports hidden</span> : null}
    </span>
  )
  const zoomWords = (
    <span className="mt-feed-footrow">
      <Words value={zoom} onChange={setZoom} options={ZOOMS} ariaLabel="Zoom" />
    </span>
  )
  const filterRow = tab === 'discover' ? null : view === 'log' ? showWords : zoomWords

  const chrome = useMemo(
    () => ({
      left: (
        <>
          <span className={`mt-topbar-title mt-ink ${isMobile ? 'mt-caps--l' : 'mt-caps--xl'}`}>{title}</span>
          {tab === 'discover' ? null : (
            <Toggle2 value={view} onChange={pickView} options={VIEWS} ariaLabel="Reading" />
          )}
        </>
      ),
      // The scopes stay in the bar on EVERY scope, Discover included: they
      // are the only way back out of it.
      centre: isMobile ? null : (
        <Words value={tab} onChange={setTab} options={SCOPES} ariaLabel="Whose marks" className="mt-feed-scopewords" />
      ),
      right: isMobile ? null : (
        <span className="mt-caps--l">
          {[
            tab !== 'discover' && peopleCount > 0 ? `${peopleCount} people` : '',
            tab !== 'discover' && view === 'log' ? 'imports hidden' : '',
            `now ${clock}`,
          ]
            .filter(Boolean)
            .join(' · ')}
        </span>
      ),
      // The lanes and the Log place their own columns (§C.1); the shell owns
      // the class, so nothing here cancels a gutter with a negative margin.
      page: 'flush',
      zoom: isMobile ? filterRow : null,
      act: isMobile ? null : filterRow,
    }),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [view, tab, show, zoom, isMobile, title, peopleCount, clock],
  )
  useChrome(chrome)

  // §F: the newest line sits at the bottom and the list OPENS there. Once per
  // reading/scope, and never again — a reader scrolling back through older
  // days is not dragged forward. The measure has to wait for layout (and for
  // the web font's metrics), so it runs again on the next frame.
  const atEnd = useRef(false)
  useEffect(() => {
    atEnd.current = false
  }, [view, tab, show])
  useLayoutEffect(() => {
    if (view !== 'log' || tab === 'discover' || atEnd.current || days.length === 0) return
    atEnd.current = true
    const toEnd = () => window.scrollTo(0, document.documentElement.scrollHeight)
    toEnd()
    const raf = requestAnimationFrame(toEnd)
    const t = setTimeout(toEnd, 120)
    return () => {
      cancelAnimationFrame(raf)
      clearTimeout(t)
    }
  }, [view, tab, show, days.length])

  const byId = useMemo(() => {
    const m = new Map()
    for (const it of [...mineAll, ...items]) m.set(it.id, it)
    return m
  }, [mineAll, items])
  const selItem = selected ? byId.get(selected) : null

  /* ---- the bodies --------------------------------------------------------- */

  // "Their tracks · week 38" in the desktop inspector: the selected person's
  // own lanes, drawn from the marks already on this screen (Desktop-FeedLog).
  const theirBoard = useMemo(() => {
    if (!selItem?.actorDid) return null
    const week = feedWindow('week', anchor, [], now)
    const days7 = itemsInWindow([...mineAll, ...items], week).filter((it) => it.actorDid === selItem.actorDid)
    const byTracker = new Map()
    for (const it of days7) {
      const key = it.trackerUri || it.name || 'track'
      if (!byTracker.has(key)) byTracker.set(key, { uri: key, name: it.name || 'a track', color: it.color || null, items: [] })
      byTracker.get(key).items.push(it)
    }
    const tracks = [...byTracker.values()].slice(0, 4)
    if (tracks.length === 0) return null
    const marks = {}
    for (const t of tracks) marks[t.uri] = marksForItems(t.items, week)
    return { window: week, tracks, marks, count: byTracker.size, week: isoWeek(anchor) }
  }, [selItem, mineAll, items, anchor, now])

  const inspector = selItem ? (
    <FeedInspector
      uri={selItem.uri}
      item={selItem}
      head="Selected mark"
      board={theirBoard}
      onClose={() => setSelected(null)}
    />
  ) : null

  const legend = (
    <div className="mt-feed-legend">
      <span>
        <span className="mt-feed-key mt-feed-key--block" aria-hidden="true" /> timed session
      </span>
      <span>
        <span className="mt-feed-key mt-feed-key--tick" aria-hidden="true" /> a logged figure
      </span>
      <span>
        <span className="mt-feed-key mt-feed-key--flag" aria-hidden="true" /> a note or row
      </span>
    </div>
  )

  const timelineBody = (
    <>
      <div className={`mt-feed-tl${zoom === 'day' ? ` mt-feed-tl--h${(3 - ((win.cols[0]?.start?.getHours() || 0) % 3)) % 3}` : ''}`}>
        <Timeline
          zoom={zoom}
          window={win}
          now={now}
          anchor={anchor}
          tracks={lanes.map((l) => ({ uri: l.key, name: l.name, reading: l.sub }))}
          marksByTrack={marksByTrack}
          selected={selected}
          onSelect={(id) => setSelected(id)}
          onShift={(d) => shift(zoom === 'week' ? d * 7 : d, 'sessions')}
          onToday={() => goToday('sessions')}
          // Pinch is the second path to the dock's two zoom words (§E.4);
          // the feed has no year, so pinching past a week stays on it.
          onZoom={(z) => setZoom(z === 'day' ? 'day' : 'week')}
          rulerLabel="Person"
          playheadLabel={`NOW ${clock}`}
          labelCol={96}
        />
      </div>
      {legend}
      {isMobile ? (
        <div className="mt-feed-sel" aria-live="polite">
          <div className="mt-caps--s">Selected</div>
          {selItem ? (
            <SelectedMark item={selItem} viewerDid={did} likes={likes} />
          ) : (
            <p className="mt-meta mt-dim mt-mt-1">Tap a mark to read it.</p>
          )}
        </div>
      ) : null}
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

  const reading = view === 'timeline' ? timelineBody : logBody

  let body
  if (tab === 'discover') {
    // DiscoverView carries its own search, filter words, sort, skeleton and
    // coming-online state.
    body = <DiscoverView key={discoverKey} sort={discoverSort} onSortChange={setDiscoverSort} />
  } else if (!configured) {
    // The dark AppView doesn't switch off what never needed it: follows are
    // records in your own repo and your marks are already saved, so the
    // screen shows your own lane FIRST and says the rest is coming under it.
    const note = (
      <Empty
        title="Not switched on yet"
        copy={
          tab === 'following'
            ? 'The feed lights up soon — you can follow people now, and their public marks will be waiting here.'
            : 'Everything you log is already saved to your account — other people’s marks appear here the moment it goes live.'
        }
      />
    )
    // The Log reads upward to the newest line, so the standing note goes
    // ABOVE it and the last thing on the page is still today (§F); the
    // timeline reads left to right, so there the note follows the lanes.
    const aside = (
      <>
        {note}
        {tab === 'following' ? <div className="mt-feed-pad"><PeopleSearch /></div> : null}
      </>
    )
    body = (
      <>
        {view === 'log' ? aside : null}
        {reading}
        {view === 'log' ? null : aside}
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
    body = reading
  }

  // A note or a refresh over a scope that can't fetch is the head arguing with
  // the body — chrome keys off the same truth the body uses.
  const fetchable = tab === 'discover' ? isDiscoveryConfigured() : configured

  return (
    <PullToRefresh onRefresh={refresh}>
      <div className="mt-feed">
        {/* The 32px scope row of Feed-Log.dc.html. It STICKS under the bar:
            the Log opens at the bottom of the day, so a row that scrolled
            away would take the only way between scopes with it. On desktop
            the scopes are in the bar itself (§C.2) and this row is gone. */}
        {isMobile ? (
          <div className="mt-feed-scope">
            <Words value={tab} onChange={setTab} options={SCOPES} ariaLabel="Whose marks" />
            {fetchable && peopleCount > 0 ? (
              <span className="mt-caps--s">{`${peopleCount} people`}</span>
            ) : null}
          </div>
        ) : null}

        <div className={!isMobile && tab !== 'discover' ? 'mt-feed-desk' : undefined}>
          <div className="mt-feed-main">{body}</div>
          {tab === 'discover' || isMobile
            ? null
            : inspector || (
                /* §C.2: the column reads selection, then the window's own
                   figures, then what the marks mean — never one hint over
                   320px of empty paper. */
                <Inspector>
                  <InspectorSection label="Selected mark">
                    <p className="mt-meta mt-dim">Choose a line to read it, note it or reply.</p>
                  </InspectorSection>
                  <InspectorSection label={windowWord}>
                    {[
                      { k: 'Marks', v: `${theirWin.length + myWin.length}` },
                      { k: 'Yours', v: `${myWin.length}` },
                      { k: 'People', v: `${lanes.length}` },
                    ].map((f) => (
                      <div key={f.k} className="mt-between mt-meta">
                        <span className="mt-dim">{f.k}</span>
                        <span className="mt-ink">{f.v}</span>
                      </div>
                    ))}
                  </InspectorSection>
                  <InspectorSection label="Marks">
                    {[
                      { k: 'block', c: 'mt-feed-key--block', w: 'a timed session' },
                      { k: 'tick', c: 'mt-feed-key--tick', w: 'a logged figure' },
                      { k: 'flag', c: 'mt-feed-key--flag', w: 'a note or a row' },
                    ].map((l) => (
                      <div key={l.k} className="mt-flex mt-gap-2 mt-meta mt-dim">
                        <span className={`mt-feed-key ${l.c}`} aria-hidden="true" />
                        {l.w}
                      </div>
                    ))}
                  </InspectorSection>
                </Inspector>
              )}
        </div>
      </div>
    </PullToRefresh>
  )
}

/* ==========================================================================
   The selected mark, under the lanes (Feed-Timeline.dc.html)
   ========================================================================== */

// Four lines and three words: who and what, the figure with its scope, then
// Note it · Reply · Their tracks ›. The whole thread — the words, the images,
// the replies, the moderation actions — is one tap away in ActivityDetail.
function SelectedMark({ item, viewerDid, likes }) {
  const { allowed, liked, count, note, reason } = engagementOf(item, likes, viewerDid)
  const meta = [clockOf(item), feedEntryText(item), item.total || '', count > 0 ? `noted by ${count}` : '']
    .filter(Boolean)
    .join(' · ')
  return (
    <>
      <div className="mt-feed-sel-t">{`${whoOf(item, viewerDid)} · ${trackOf(item)}`}</div>
      {meta ? <div className="mt-s mt-dim mt-mt-1">{meta}</div> : null}
      <div className="mt-feed-sel-acts">
        {item.live ? (
          <span className="mt-meta mt-dim">Still running — it files when you stop the clock.</span>
        ) : allowed ? (
          <>
            <Btn variant="line" onClick={note} aria-pressed={liked}>
              {liked ? 'Noted' : 'Note it'}
            </Btn>
            <Btn variant="line" onClick={() => openActivity(item.uri, item)}>
              Reply
            </Btn>
          </>
        ) : (
          <>
            <span className="mt-meta mt-dim">{reason}</span>
            <Btn variant="line" onClick={() => openActivity(item.uri, item)}>
              Read the thread
            </Btn>
          </>
        )}
        {item.actorDid ? (
          <Btn
            variant="text"
            className="mt-feed-x-end"
            onClick={() =>
              openUserProfile(item.actorDid, {
                handle: item.actorHandle,
                displayName: item.actorName,
                avatar: item.actorAvatar,
              })
            }
          >
            {`${whoOf(item, viewerDid) === 'you' ? 'Your' : 'Their'} tracks ›`}
          </Btn>
        ) : null}
      </div>
    </>
  )
}

// The gate here is the cheap one — the local follow store only — so an
// unknown owner→viewer edge hides the verb rather than promising it; the
// thread does the authoritative check.
function engagementOf(item, likes, viewerDid) {
  const mode = item.engagement || 'everyone'
  const isMine = item.actorDid && item.actorDid === viewerDid
  const liked = likes.some((l) => l.value?.subject === item.uri)
  const delta = (liked ? 1 : 0) - (item.likedByMe ? 1 : 0)
  const count = Math.max(0, (item.likeCount || 0) + delta)
  const allowed =
    !item.live &&
    (isMine ||
      canEngage({
        ownerDid: item.actorDid,
        viewerDid,
        mode,
        rel: { viewerFollowsOwner: isFollowing(item.actorDid), ownerFollowsViewer: null },
      }))
  const note = () => {
    if (liked) unlikeSubject(item.uri)
    else likeSubject({ subjectUri: item.uri, subjectDid: item.actorDid, subjectCollection: FEED_SUBJECT_COLLECTION })
  }
  return { allowed, liked, count, note, reason: engagementBlockedReason(mode) || 'Responses are limited here.' }
}

// The words under a selected line (Feed-Log.dc.html): who noted it, the two
// verbs, and the way to the person's own tracks.
function LineActions({ item, likes, viewerDid }) {
  if (!item) return null
  const { allowed, liked, count, note, reason } = engagementOf(item, likes, viewerDid)
  return (
    <>
      <span>{count > 0 ? `noted by ${count}` : 'not noted yet'}</span>
      {allowed ? (
        <button type="button" className="mt-feed-x-word" onClick={note} aria-pressed={liked}>
          {liked ? 'Noted' : 'Note it'}
        </button>
      ) : (
        <span>{reason}</span>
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
