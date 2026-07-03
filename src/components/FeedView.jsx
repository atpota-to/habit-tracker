import { useState, useEffect, useCallback, useRef } from 'react'
import { Radio, RefreshCw, ChevronDown } from 'lucide-react'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers } from '../state/trackerStore.js'
import { loadGlobalFeed, loadFollowingFeed } from '../services/feedService.js'
import { supabase } from '../services/supabase.js'
import FeedActivityCard from './FeedActivityCard.jsx'
import PeopleSearch from './PeopleSearch.jsx'
import PullToRefresh from './PullToRefresh.jsx'

// Empty/notice block styled like the app's other empty states.
function Notice({ title, body, children }) {
  return (
    <div className="empty fade-in">
      <div className="empty-icon">
        <Radio size={24} />
      </div>
      <h3>{title}</h3>
      <p className="muted" style={{ marginTop: 6, marginBottom: children ? 14 : 0 }}>
        {body}
      </p>
      {children}
    </div>
  )
}

function FeedSkeleton() {
  return (
    <div className="feed-list">
      {[0, 1, 2, 3].map((i) => (
        <div className="activity-card activity-skel" key={i}>
          <div className="activity-head">
            <div className="sk sk-avatar" />
            <div className="grow">
              <div className="sk sk-line" style={{ width: '40%' }} />
              <div className="sk sk-line" style={{ width: '25%', marginTop: 6 }} />
            </div>
          </div>
          <div className="sk sk-line" style={{ width: '70%', marginTop: 12 }} />
        </div>
      ))}
    </div>
  )
}

// The social Feed tab: a Global timeline of everyone's public activity and a
// Following timeline scoped to accounts you follow. Reads the AppView; degrades
// gracefully (empty states) when it isn't configured / the consumer isn't live.
export default function FeedView() {
  const { session } = useAuth()
  const did = session?.did
  const { follows, blocks } = useTrackers()
  const followeeDids = follows.map((f) => f.value?.subject).filter(Boolean)
  const blockedList = blocks.map((b) => b.value?.subject).filter(Boolean)

  const PAGE = 40
  const [tab, setTab] = useState('global')
  const [items, setItems] = useState([])
  const [loading, setLoading] = useState(true)
  const [loadingMore, setLoadingMore] = useState(false)
  // A full page means there's probably an older one; a short page is the end.
  const [hasMore, setHasMore] = useState(false)
  const [followingCount, setFollowingCount] = useState(0)
  const moreBusy = useRef(false)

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
    setLoading(true)
    try {
      const { page, followingCount: n } = await fetchPage(null)
      setItems(page)
      setHasMore(page.length === PAGE)
      if (n != null) setFollowingCount(n)
    } finally {
      setLoading(false)
    }
  }, [fetchPage])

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
    refresh()
  }, [refresh])

  const configured = !!supabase

  let body
  if (!configured) {
    body = (
      <Notice
        title="Feed is coming online"
        body="The shared AppView isn’t wired up in this build yet. Your logs, follows, likes, and replies are still saved to your PDS — they’ll appear here once it’s live."
      />
    )
  } else if (loading && items.length === 0) {
    body = <FeedSkeleton />
  } else if (items.length === 0) {
    body =
      tab === 'following' ? (
        <div className="stack gap-16 fade-in">
          <Notice
            title={followingCount === 0 ? 'Follow people to build your feed' : 'Nothing from your follows yet'}
            body={
              followingCount === 0
                ? 'Find people below, or tap Follow on anyone in the Global feed. Their public activity shows up here.'
                : 'The people you follow haven’t logged any public activity yet.'
            }
          />
          <PeopleSearch />
        </div>
      ) : (
        <Notice
          title="No public activity yet"
          body="When people log to public trackers, it shows up here. Make a tracker public to join in."
        />
      )
  } else {
    body = (
      <div className="feed-list fade-in">
        {items.map((it) => (
          <FeedActivityCard key={it.id} item={it} />
        ))}
        {hasMore && (
          <button className="btn btn-block" onClick={loadMore} disabled={loadingMore}>
            {loadingMore ? (
              <>
                <RefreshCw size={16} className="spin" /> Loading…
              </>
            ) : (
              <>
                <ChevronDown size={16} /> Show older activity
              </>
            )}
          </button>
        )}
      </div>
    )
  }

  return (
    <PullToRefresh onRefresh={refresh}>
      <div className="page-title">
        <h1>Feed</h1>
        <button className="btn btn-icon btn-ghost" onClick={refresh} title="Refresh" aria-label="Refresh feed">
          <RefreshCw size={18} className={loading ? 'spin' : ''} />
        </button>
      </div>

      <div className="seg" role="tablist" aria-label="Feed scope">
        <button
          className={`seg-btn${tab === 'global' ? ' active' : ''}`}
          onClick={() => setTab('global')}
          role="tab"
          aria-selected={tab === 'global'}
        >
          Global
        </button>
        <button
          className={`seg-btn${tab === 'following' ? ' active' : ''}`}
          onClick={() => setTab('following')}
          role="tab"
          aria-selected={tab === 'following'}
        >
          Following
        </button>
      </div>

      {body}
    </PullToRefresh>
  )
}
