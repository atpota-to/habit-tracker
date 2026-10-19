// Discover on Friends (P5.1; data-map §3.4, §6.9): public trackers other
// people made, most saved first, each a "Track this too" away (your own
// copy: their setup, none of their entries, your default visibility, D-20).
// The AppView serves the list, so while it is dark the tab says Discover is
// coming online; a failed read says so with Try again.
import { useId } from 'react'
import { Button, Empty, Icons, Loading, Skeleton } from '../../ui'
import { useFriendsDiscover } from '../../hooks/useFriendsDiscover.js'
import { trackerTile } from '../../utils/friendsProfile.js'
import PublicTiles from '../profile/PublicTiles.jsx'
import s from './Friends.module.css'

const savedWords = (n) => {
  const k = Number(n) || 0
  if (k <= 0) return ''
  return `Saved ${k} ${k === 1 ? 'time' : 'times'}`
}

export default function Discover({ now }) {
  const headId = useId()
  const d = useFriendsDiscover(true)
  let content
  if (d.status === 'dark') {
    content = (
      <Empty icon={<Icons.globe size={22} />} title="Discover is coming online">
        Public trackers other people made will show here once the social feed is switched on, each one ready to track too.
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
  } else if (d.status === 'loading' && !d.items.length) {
    content = (
      <Loading label="Loading trackers to discover" className={s.tileSkeletons}>
        {[0, 1, 2, 3].map((i) => (
          <Skeleton key={i} height={150} radius={24} />
        ))}
      </Loading>
    )
  } else if (!d.items.length) {
    content = (
      <Empty icon={<Icons.globe size={22} />} title="Nothing to discover yet">
        When people make public trackers, they show here.
      </Empty>
    )
  } else {
    const tiles = d.items.map((row) => ({
      row,
      tile: trackerTile(row, [], now),
      copy: d.savedCopy(row.uri),
      meta: undefined,
      caption: [row.handle ? `By @${row.handle}` : '', savedWords(row.save_count)].filter(Boolean).join(' · ') || undefined,
    }))
    content = <PublicTiles labelledBy={headId} tiles={tiles} />
  }
  return (
    <section aria-labelledby={headId} className={s.feedSection}>
      <h2 id={headId} className="sr">
        Trackers to discover
      </h2>
      {content}
    </section>
  )
}
