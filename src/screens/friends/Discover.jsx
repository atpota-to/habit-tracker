// Discover on Friends (P5.1; data-map §3.4, §6.9): public trackers other
// people made, each a "Track this too" away (your own copy: their setup,
// none of their entries, your default visibility, D-20).
//
// A search by name, the kind of tracker (D7's words), most saved or newest,
// and "Show more". Each tile leads with the tracker's emoji and name, says
// what kind it is ("An amount", "A form") and whose it is, and nothing of
// its goal, its description or its owner's figures, with Report in its
// More menu. A press on the tile opens its sheet (DiscoverSheet.jsx): the
// description, the goal and how it is set up, before you copy it. The
// AppView serves the list: while it is unset
// the tab says Discover is coming online; set but not yet answering, an
// empty list hedges; offline says so; a failed read says so with Try again.
//
// `filters` and `onFilters` are held by Friends, so a search survives a
// switch to Following and back.
import { useId, useState } from 'react'
import { Button, Empty, Icons, Loading, Menu, SearchField, Select, Skeleton } from '../../ui'
import { useFriendsDiscover } from '../../hooks/useFriendsDiscover.js'
import { useFriendsAppView } from '../../hooks/useFriendsAppView.js'
import { orWords } from '../../utils/friendsFeed.js'
import { DISCOVER_KINDS, discoverTile, tileNames } from '../../utils/friendsProfile.js'
import { splitAtUri } from '../../utils/permalinks.js'
import PublicTiles from '../profile/PublicTiles.jsx'
import DiscoverSheet from './DiscoverSheet.jsx'
import { moderatorItems, reportItem } from '../moderation/items.jsx'
import { shareTrackerItem } from '../shared/shareItems.jsx'
import { useModerator } from '../../hooks/useModerator.js'
import { trackersShown } from '../../utils/moderator.js'
import { useAuth } from '../../hooks/useAuth.js'
import s from './Friends.module.css'

export const DISCOVER_DEFAULTS = { search: '', kind: 'all', sort: 'popular' }

const SORTS = [
  { value: 'popular', label: 'Most saved' },
  { value: 'recent', label: 'Newest' },
]
const KIND_OPTIONS = DISCOVER_KINDS.map((k) => ({ value: k.value, label: k.label }))

export default function Discover({ mod, filters = DISCOVER_DEFAULTS, onFilters }) {
  const headId = useId()
  const f = { ...DISCOVER_DEFAULTS, ...filters }
  const set = (patch) => onFilters?.({ ...f, ...patch })
  const d = useFriendsDiscover(true, f)
  const { session } = useAuth()
  const viewerDid = session?.did || null
  const staff = useModerator()
  const av = useFriendsAppView()
  const narrowed = !!f.search.trim() || f.kind !== 'all'
  // The tile whose sheet is open, by its tracker's uri.
  const [detail, setDetail] = useState(null)
  const detailRow = detail ? d.items.find((row) => row.uri === detail) || null : null

  let content
  if (d.status === 'dark') {
    content = (
      <Empty icon={<Icons.globe size={22} />} title="Discover is coming online">
        Public trackers other people made will show here once the social feed is switched on, each one ready to track too.
      </Empty>
    )
  } else if (d.status === 'offline') {
    content = (
      <Empty icon={<Icons.offline size={22} />} title="You’re offline" live>
        Discover loads when you’re back online.
      </Empty>
    )
  } else if (d.status === 'error') {
    content = (
      <Empty
        icon={<Icons.alert size={22} />}
        title="Couldn’t load Discover"
        live
        action={
          <Button variant="secondary" size="sm" onClick={d.retry}>
            Try again
          </Button>
        }
      >
        The list didn’t come back. It may be a moment’s hiccup.
      </Empty>
    )
  } else if ((d.status === 'loading' || d.searching) && !d.items.length) {
    content = (
      <Loading label="Loading trackers to discover" className={s.tileSkeletons}>
        {[0, 1, 2, 3].map((i) => (
          <Skeleton key={i} height="var(--tile-skeleton-h)" radius={24} />
        ))}
      </Loading>
    )
  } else if (!d.items.length) {
    content = narrowed ? (
      <Empty icon={<Icons.search size={22} />} title="No trackers match" live>
        Try another name, or any kind.
      </Empty>
    ) : av.live ? (
      <Empty icon={<Icons.globe size={22} />} title="Nothing to discover yet">
        When people make public trackers, they show here.
      </Empty>
    ) : (
      <Empty icon={<Icons.globe size={22} />} title="Nothing to show yet">
        Discover may still be coming online.
      </Empty>
    )
  } else {
    // Several people's Run side by side: each button names whose it is.
    // A moderator's own actions leave the list as they are done (D-66).
    const rows = trackersShown(d.items, staff.index)
    const names = tileNames(rows, { ownerOf: (row) => (row.handle ? `@${row.handle}` : '') })
    const tiles = rows.map((row, i) => {
      const tile = discoverTile(row)
      const collection = splitAtUri(row.uri)?.collection || undefined
      const report = mod ? reportItem({ type: 'tracker', uri: row.uri, did: row.did, collection, handle: row.handle, label: tile.title }, viewerDid, 'Report this tracker') : null
      // A moderator: hide the tracker for everyone, or keep its owner off feeds (D-66).
      const staffItems = mod ? moderatorItems(staff, { type: 'tracker', uri: row.uri, did: row.did, handle: row.handle, label: tile.title }) : []
      const share = mod ? shareTrackerItem({ uri: row.uri, value: row.record }, { session, who: row.handle ? `@${row.handle}` : '' }) : null
      const menuItems = [share, report && { ...report, separated: !!share }, ...staffItems].filter(Boolean)
      const menu = menuItems.length ? <Menu label={`More: ${orWords([share && 'share', report && 'report', staffItems.length && 'hide'].filter(Boolean))} ${names[i]}`} items={menuItems} /> : undefined
      return {
        row,
        tile,
        copy: d.savedCopy(row.uri),
        menu,
        byline: row.handle ? `@${row.handle}` : undefined,
        name: names[i],
        onSelect: () => setDetail(row.uri),
        linkLabel: `${names[i]}, ${tile.note}. See what it tracks`,
      }
    })
    content = (
      <>
        <PublicTiles labelledBy={headId} tiles={tiles} />
        {d.hasMore && (
          <div className={s.more}>
            <Button variant="secondary" size="sm" busy={d.loadingMore} busyLabel="Loading more trackers" onClick={d.loadMore}>
              Show more
            </Button>
          </div>
        )}
      </>
    )
  }

  const tools = d.status !== 'dark' && (
    <div className={s.discTools} role="search" aria-label="Search public trackers">
      <SearchField
        size="sm"
        label="Search public trackers"
        placeholder="Search by name"
        value={f.search}
        onChange={(e) => set({ search: e.target.value })}
        onClear={() => set({ search: '' })}
        className={s.discSearch}
      />
      <div className={s.discSelects}>
        <Select label="Kind" lead="Kind" look="outline" value={f.kind} onChange={(kind) => set({ kind })} options={KIND_OPTIONS} />
        <Select label="Sort by" lead="Sort" look="outline" value={f.sort} onChange={(sort) => set({ sort })} options={SORTS} />
      </div>
    </div>
  )

  return (
    <section aria-labelledby={headId} className={s.feedSection}>
      <h2 id={headId} className="sr">
        Trackers to discover
      </h2>
      {tools}
      {content}
      <DiscoverSheet row={detailRow} copy={detailRow ? d.savedCopy(detailRow.uri) : null} onClose={() => setDetail(null)} />
    </section>
  )
}
