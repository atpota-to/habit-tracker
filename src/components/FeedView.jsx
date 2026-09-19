import { useState, useEffect, useCallback, useRef } from 'react'
import { RefreshCw, ChevronDown } from 'lucide-react'
import PageHead from './grain/PageHead.jsx'
import Segmented from './grain/Segmented.jsx'
import Btn from './grain/Btn.jsx'
import Section from './grain/Section.jsx'
import EmptyState from './grain/EmptyState.jsx'
import { SkeletonRows } from './grain/Skeleton.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useTrackers } from '../state/trackerStore.js'
import { loadGlobalFeed, loadFollowingFeed } from '../services/feedService.js'
import { isDiscoveryConfigured } from '../services/discoveryService.js'
import { supabase } from '../services/supabase.js'
import FeedActivityCard from './FeedActivityCard.jsx'
import FeedTimeline from './FeedTimeline.jsx'
import DiscoverView from './DiscoverView.jsx'
import PeopleSearch from './PeopleSearch.jsx'
import PullToRefresh from './PullToRefresh.jsx'
import Crossfade from './Crossfade.jsx'

const SCOPES = [
  { value: 'global', label: 'Global' },
  { value: 'following', label: 'Following' },
  { value: 'discover', label: 'Discover' },
]

// The social Feed tab: a Global timeline of everyone's public activity, a
// Following timeline scoped to accounts you follow, and Discover — public
// trackers other people made, saveable in one tap. Discover lived on the home
// screen once, behind a Mine/Discover switch; browsing other people's trackers
// is a social act, so it belongs here and the home screen stays the board.
// Reads the AppView; degrades gracefully (empty states) when it isn't
// configured / the consumer isn't live.
//
// GRAIN: a page head with one dim sentence, the scope segmented control, then a
// continuous run of hairline-separated activities. No cards, no glass.
export default function FeedView() {
  const { session } = useAuth()
  const did = session?.did
  const { follows, blocks, trackers, entriesByTracker } = useTrackers()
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
  // Discover manages its own fetch/skeleton; the key remounts it on refresh.
  const [discoverSort, setDiscoverSort] = useState('popular')
  const [discoverKey, setDiscoverKey] = useState(0)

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
      // skeleton, and make sure the head's spinner isn't left running.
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

  const configured = !!supabase

  let body
  let bodyKey
  if (tab === 'discover') {
    bodyKey = 'discover'
    // DiscoverView carries its own search, substrate chips, Popular/Recent
    // sort, skeleton and coming-online state — a sort is a refinement of its
    // results, not a second tab bar out here.
    body = <DiscoverView key={discoverKey} sort={discoverSort} onSortChange={setDiscoverSort} />
  } else if (!configured && tab === 'following') {
    bodyKey = 'dark-following'
    // The dark AppView doesn't switch off what never needed it: the typeahead
    // is a plain public-API fetch and follows are records in your own repo, so
    // seeding the graph works now — the feed is populated the day it lights up.
    body = (
      <>
        <EmptyState label="Not switched on yet">
          The feed lights up soon — you can follow people now, and their public activity will be waiting here.
        </EmptyState>
        <PeopleSearch />
      </>
    )
  } else if (!configured) {
    bodyKey = 'dark'
    // Plain words, and proof: the promise "already saved to your account" is
    // backed by the viewer's own entries, which exist client-side right now —
    // an empty screen asserting your data exists is a false zero.
    body = (
      <>
        <EmptyState label="Not switched on yet">
          Everything you log is already saved to your account — other people’s activity appears here the moment it
          goes live.
        </EmptyState>
        <Section label="Your recent activity">
          {/* This block stands in for the public feed, so it shows what the
              feed would show. Trackers kept in a permissioned space never reach
              the feed at all, and listing them here would suggest otherwise —
              they have their own detail views and your Profile tab. */}
          <FeedTimeline
            trackers={trackers.filter((t) => !t.space)}
            entriesByTracker={entriesByTracker}
            pageSize={10}
            emptyHint="Log something and it appears here first."
          />
        </Section>
      </>
    )
  } else if (loading && items.length === 0) {
    bodyKey = 'load'
    body = <SkeletonRows rows={6} units={2} />
  } else if (items.length === 0) {
    bodyKey = `empty-${tab}`
    body =
      tab === 'following' ? (
        <>
          <EmptyState label={followingCount === 0 ? 'Follow people to build your feed' : 'Nothing from your follows yet'}>
            {followingCount === 0
              ? 'Find people below, or tap Follow on anyone in the Global feed. Their public activity shows up here.'
              : 'The people you follow haven’t logged any public activity yet.'}
          </EmptyState>
          <PeopleSearch />
        </>
      ) : (
        <EmptyState label="No public activity yet">
          When people log to public trackers, it shows up here. Make a tracker public to join in.
        </EmptyState>
      )
  } else {
    bodyKey = 'rows'
    body = (
      <>
        {/* One actor row per RUN, not per item: a person logging three things in
            a row gets their identity drawn once. */}
        {items.map((it, i) => (
          <FeedActivityCard key={it.id} item={it} showActor={items[i - 1]?.actorDid !== it.actorDid} />
        ))}
        {hasMore && (
          <div className="g-mt-4">
            <Btn
              block
              onClick={loadMore}
              disabled={loadingMore}
              loading={loadingMore}
              icon={loadingMore ? undefined : <ChevronDown size={16} />}
            >
              {loadingMore ? 'Loading…' : 'Show older activity'}
            </Btn>
          </div>
        )}
      </>
    )
  }

  // A note or a Refresh button over a scope that can't fetch is the head
  // arguing with the body — chrome keys off the same truth the body uses.
  const fetchable = tab === 'discover' ? isDiscoveryConfigured() : configured

  return (
    <PullToRefresh onRefresh={refresh}>
      <PageHead
        title="Feed"
        // No promise the screen can't keep: while the feed is dark the body
        // says so, and "Public activity from your people, newest first." over
        // "Not switched on yet" was the page arguing with itself.
        note={
          tab === 'discover'
            ? fetchable
              ? 'Public trackers other people made.'
              : undefined
            : configured
              ? 'Public activity from your people, newest first.'
              : undefined
        }
        actions={
          fetchable ? (
            <Btn
              iconOnly
              variant="quiet"
              onClick={refresh}
              ariaLabel="Refresh feed"
              icon={<RefreshCw size={18} className={loading ? 'g-spin' : undefined} />}
            />
          ) : undefined
        }
      />

      <div className="g-mt-4">
        <Segmented value={tab} onChange={setTab} options={SCOPES} ariaLabel="Feed scope" block />
      </div>

      {/* An EmptyState-led body carries its own deliberate 1u offset; the
          wrapper margin is only for row/skeleton bodies, or the two stack. */}
      <Crossfade
        id={bodyKey}
        className={bodyKey === 'rows' || bodyKey === 'load' || (bodyKey === 'discover' && fetchable) ? 'g-mt-4' : undefined}
      >
        {body}
      </Crossfade>
    </PullToRefresh>
  )
}
