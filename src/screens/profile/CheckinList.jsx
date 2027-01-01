// One person's check-ins as the feed's cards, with Show older under them: a
// profile's Check-ins tab and your own on You. Every card is the same
// person's, so each card's heading also carries its check-in and time
// (FriendCard's `metaInHeading`).
//
// A card that leaves (deleted, or taken off your profile) closes up and one
// that comes back (Undo) opens, as in Friends (ui/Presence); `empty` takes
// the list's place only once the last one has closed.
import { useId, useState } from 'react'
import { Button, Icons, Presence, usePresence } from '../../ui'
import { useOnline } from '../../state/syncStore.js'
import FriendCard from '../friends/FriendCard.jsx'
import { useOlder } from '../friends/useOlder.js'
import s from './Profile.module.css'

const cardKey = (c) => c.id
const cardParts = (c) => c.items.map((i) => i.uri || i.id)

/**
 * Props
 *   cards        the cards (utils/friendsFeed.js clusterItems, gated)
 *   notice       a line over them, or nothing
 *   empty        what stands in their place with none
 *   hasMore, loadingMore, moreFailed, loadMore   the older ones
 *   moreNeedsNet the next older ones can't be read offline
 *   viewerDid, now, desktop, mod   FriendCard's
 */
export default function CheckinList({ cards, notice = null, empty = null, hasMore = false, loadingMore = false, moreFailed = false, moreNeedsNet = true, loadMore, viewerDid, now, desktop, mod }) {
  const online = useOnline() !== false
  const headId = useId()
  const [open, setOpen] = useState(() => new Set())
  const [counts, setCounts] = useState({})
  const toggle = (id) =>
    setOpen((prev) => {
      const next = new Set(prev)
      if (next.has(id)) next.delete(id)
      else next.add(id)
      return next
    })
  const shown = usePresence(cards, { keyOf: cardKey, partsOf: cardParts, ready: true })
  // How many Show older brought, said; focus to the first of them when the button goes.
  const older = useOlder({ count: cards.length, loading: loadingMore, load: loadMore })
  const held = !online && moreNeedsNet
  return (
    <section aria-labelledby={headId} className={s.feedTab}>
      <h2 id={headId} className="sr">
        Check-ins
      </h2>
      {notice}
      {shown.rows.length ? (
        <ul ref={older.listRef} role="list" className={s.feed}>
          {shown.rows.map(({ key, id, item: c, phase }) => (
            <Presence as="li" key={id} phase={phase} onDone={() => shown.done(key)}>
              <FriendCard
                card={c}
                viewerDid={viewerDid}
                now={now}
                layout={desktop ? 'desktop' : 'phone'}
                headingLevel={3}
                expanded={open.has(c.id)}
                onToggleThread={toggle}
                threadCount={counts[c.id]}
                onThreadCount={(n) => setCounts((m) => (m[c.id] === n ? m : { ...m, [c.id]: n }))}
                mod={mod}
                metaInHeading
              />
            </Presence>
          ))}
        </ul>
      ) : (
        empty
      )}
      {hasMore && cards.length > 0 && (
        <div className={s.more}>
          {/* A page that didn't come back says so here, and the same button tries it again (online: offline it can only fail). */}
          <p id={`${headId}-older`} className={s.moreNote} role="status">
            {(moreFailed || held) && (
              <>
                {online ? <Icons.alert size={16} /> : <Icons.offline size={16} />}
                <span>{online ? 'Couldn’t load older check-ins.' : 'Older check-ins need a connection.'}</span>
              </>
            )}
          </p>
          <Button
            variant="secondary"
            size="sm"
            busy={loadingMore}
            busyLabel="Loading older check-ins"
            aria-disabled={held || undefined}
            aria-describedby={held ? `${headId}-older` : undefined}
            onClick={held ? undefined : older.load}
          >
            {moreFailed && online ? 'Try again' : 'Show older'}
          </Button>
        </div>
      )}
      <span role="status" className="sr">
        {older.said.text && <span key={older.said.n}>{older.said.text}</span>}
      </span>
    </section>
  )
}
