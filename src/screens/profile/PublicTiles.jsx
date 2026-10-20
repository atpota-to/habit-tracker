// Someone's public trackers as tiles (D15's Trackers tab, and Discover on
// Friends): each tile on its tracker's colour with what anyone could read
// of it (utils/friendsProfile.js#trackerTile) and one action, "Track this
// too", or, once you have your copy, "Tracking it", which opens your copy.
//
// A caller may replace the tile's words under its title (`note`, Discover's
// "what it tracks" and "By @handle") and put a control in its head (`meta`,
// Discover's More menu). `name` is what the action's accessible name calls
// the tracker when its title alone wouldn't tell it apart from the next
// tile's (utils/friendsProfile.js#tileNames: "Run by @jonasberg.bsky.social").
//
// Until the store has loaded your trackers no copy proves nothing: the action
// stays, its name says why it holds, and a press says so (trackToo.js). It
// looks it too: busy while your trackers load, held (dimmed) when they
// couldn't or wait on a connection.
//
// Signed out (a public page, P6.19) a tile has no action: there is no
// account to copy it into. The profile's loading tiles take the height of
// one without it (Profile.module.css .tileSkeletonsBare).
import { Board, Icons, Tile } from '../../ui'
import { openTracker } from '../../app/nav.js'
import { useOwnRecords } from '../../hooks/useOwnRecords.js'
import { useSignedOut } from '../../hooks/useSignedOut.js'
import { TRACK_TOO_WAITS, trackThisToo } from '../friends/trackToo.js'
import s from './Profile.module.css'

export function PublicTile({ row, tile, copy, meta, caption, note, name }) {
  const named = name || tile.title
  const own = useOwnRecords()
  const signedOut = useSignedOut()
  const waits = copy ? null : TRACK_TOO_WAITS[own]
  // Once you track it, the action is a way to your copy, not a toggle (it
  // can't be un-pressed): a plain button named for where it goes.
  const action = copy
    ? { label: `Tracking it. Open your copy of ${named}`, icon: <Icons.check size={16} strokeWidth={2.6} />, text: 'Tracking it', onClick: () => openTracker(copy.uri) }
    : {
        label: waits ? `Track this too: ${named} (${waits.label})` : `Track this too: ${named}`,
        icon: <Icons.plus size={14} strokeWidth={2.8} />,
        text: 'Track this too',
        onClick: () => trackThisToo(row),
        busy: own === 'wait' && !!waits,
        disabled: !!waits && own !== 'wait',
      }
  return (
    <Tile
      as="li"
      color={tile.color}
      title={tile.title}
      meta={meta}
      value={tile.value ?? undefined}
      unit={tile.unit || undefined}
      valueSize="sm"
      // A list's last note reads under its title (D15 "Garden log"), so the
      // action keeps the foot to itself.
      note={note !== undefined ? note : tile.quote ? `“${tile.quote.text}”` : tile.note || undefined}
      caption={caption}
      action={signedOut ? undefined : action}
      size="auto"
      className={tile.quote && note === undefined ? `${s.tile} ${s.quoteTile}` : s.tile}
    />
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
