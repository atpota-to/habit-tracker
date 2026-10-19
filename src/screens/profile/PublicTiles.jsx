// Someone's public trackers as tiles (D15's Trackers tab, and Discover on
// Friends): each tile on its tracker's colour with what anyone could read
// of it (utils/friendsProfile.js#trackerTile) and one action, "Track this
// too", or, once you have your copy, a way to it.
import { Board, Icons, Tile, TileQuote } from '../../ui'
import { openTracker } from '../../app/nav.js'
import { trackThisToo } from '../friends/trackToo.js'
import s from './Profile.module.css'

export function PublicTile({ row, tile, copy, meta, caption }) {
  const action = copy
    ? { label: `Tracking it: open your ${tile.title}`, icon: <Icons.check size={16} strokeWidth={2.6} />, text: 'Tracking it', pressed: true, onClick: () => openTracker(copy.uri) }
    : { label: `Track this too: ${tile.title}`, icon: <Icons.plus size={14} strokeWidth={2.8} />, text: 'Track this too', onClick: () => trackThisToo(row) }
  return (
    <Tile
      as="li"
      color={tile.color}
      title={tile.title}
      meta={meta}
      value={tile.value ?? undefined}
      unit={tile.unit || undefined}
      valueSize="sm"
      note={tile.quote ? undefined : tile.note || undefined}
      caption={caption}
      action={action}
      size="auto"
      className={s.tile}
    >
      {tile.quote ? <TileQuote text={tile.quote.text} /> : null}
    </Tile>
  )
}

export default function PublicTiles({ label, labelledBy, tiles }) {
  return (
    <Board label={label} labelledBy={labelledBy} min={200} className={s.board}>
      {tiles.map((t) => (
        <PublicTile key={t.row.uri} {...t} />
      ))}
    </Board>
  )
}
