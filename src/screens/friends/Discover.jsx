// Discover on Friends (P5.1; data-map §3.4, §6.9): public trackers other
// people made, each a "Track this too" away (your own copy: their setup,
// none of their entries, your default visibility, D-20).
//
// A search by name, the kind of tracker (D7's words), most saved or newest,
// and "Show more". Each tile leads with the tracker's emoji and name, says
// what it tracks before you copy it ("An amount · 20 km a week", its
// description) and whose it is, with Report in its More menu. The AppView
// serves the list: while it is unset
// the tab says Discover is coming online; set but not yet answering, an
// empty list hedges; offline says so; a failed read says so with Try again.
//
// `filters` and `onFilters` are held by Friends, so a search survives a
// switch to Following and back.
import { useId } from 'react'
import { Button, Empty, Icons, Loading, Menu, SearchField, Select, Skeleton } from '../../ui'
import { useFriendsDiscover } from '../../hooks/useFriendsDiscover.js'
import { useFriendsAppView } from '../../hooks/useFriendsAppView.js'
import { DISCOVER_KINDS, discoverParts, tileNames, trackerTile } from '../../utils/friendsProfile.js'
import { splitAtUri } from '../../utils/permalinks.js'
import PublicTiles from '../profile/PublicTiles.jsx'
import { reportItem } from '../moderation/items.jsx'
import { useAuth } from '../../hooks/useAuth.js'
import s from './Friends.module.css'

export const DISCOVER_DEFAULTS = { search: '', kind: 'all', sort: 'popular' }

const SORTS = [
  { value: 'popular', label: 'Most saved' },
  { value: 'recent', label: 'Newest' },
]
const KIND_OPTIONS = DISCOVER_KINDS.map((k) => ({ value: k.value, label: k.label }))

/**
 * What the tile says under its title: what it tracks ("An amount · 20 km a
 * week", each phrase kept whole where the line breaks; the dot between them
 * is the stylesheet's, dropped at a line's start), then its description.
 */
function TileWords({ row }) {
  const description = String(row.record?.description || row.description || '').trim()
  const parts = discoverParts(row)
  return (
    <span className={s.discWords}>
      <span className={s.discWhat}>
        {parts.map((part) => (
          <span key={part} className={s.discPart}>{part}</span>
        ))}
      </span>
      {description && <span className={s.discDesc}>{description}</span>}
    </span>
  )
}

export default function Discover({ now, mod, filters = DISCOVER_DEFAULTS, onFilters }) {
  const headId = useId()
  const f = { ...DISCOVER_DEFAULTS, ...filters }
  const set = (patch) => onFilters?.({ ...f, ...patch })
  const d = useFriendsDiscover(true, f)
  const viewerDid = useAuth().session?.did || null
  const av = useFriendsAppView()
  const narrowed = !!f.search.trim() || f.kind !== 'all'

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
    const names = tileNames(d.items, { ownerOf: (row) => (row.handle ? `@${row.handle}` : '') })
    const tiles = d.items.map((row, i) => {
      const tile = trackerTile(row, [], now)
      const collection = splitAtUri(row.uri)?.collection || undefined
      const report = mod ? reportItem({ type: 'tracker', uri: row.uri, did: row.did, collection, handle: row.handle, label: tile.title }, viewerDid, 'Report this tracker') : null
      const menu = report ? <Menu label={`More: report ${names[i]}`} items={[report]} /> : undefined
      return { row, tile, copy: d.savedCopy(row.uri), menu, note: <TileWords row={row} />, byline: row.handle ? `@${row.handle}` : undefined, name: names[i] }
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
    </section>
  )
}
