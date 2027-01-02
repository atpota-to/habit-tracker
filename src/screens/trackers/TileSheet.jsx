// How one tracker's tile is displayed on the board (D-58; spec §10.65): every
// picture it can be, each the tile itself over the tracker's own days
// (utils/tileViews.js#tileViewOptions), the one it starts with first. A radio
// group: choosing applies at once, to the board behind too, and Done, Esc or
// the scrim closes it, as every choice sheet (settings/ChoiceSheet.jsx).
// Picking the first clears the pick, so the tile follows the tracker again
// when its goal changes.
//
// Under them, its place among its group's tiles (D-79), a press earlier or
// later at a time: what a drag on the board does, for whoever can't drag
// (WCAG 2.5.7). Not there for a tile alone in its group.
import { useId } from 'react'
import { Button, IconButton, Icons, ResponsiveSheet, RowIcon, Tile } from '../../ui'
import { setTileView } from '../../state/trackerStore.js'
import { useLiveSeconds } from '../../hooks/useTrackerClock.js'
import { pickedView, tileViewOptions } from '../../utils/tileViews.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import TilePicture from '../shared/TilePicture.jsx'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import s from './Trackers.module.css'

// At an end it stays focusable and says aria-disabled, as the other Move buttons do.
function MoveButton({ label, icon, atEnd, onMove }) {
  return <IconButton label={label} icon={icon} aria-disabled={atEnd || undefined} onClick={atEnd ? undefined : onMove} />
}

/** `place`: `{ index, count, title }`, where the tile is in its group (`title` null for the trackers in none); `onMove(-1 | 1)`. */
export default function TileSheet({ tracker, entries, now, ctx, place, onMove, open, onClose }) {
  const group = useId()
  const name = tracker.value?.name || 'Untitled'
  const color = colorIdOf(tracker)
  const liveSeconds = useLiveSeconds(tracker.uri)
  const options = tileViewOptions(tracker, entries, { now, ctx, liveSeconds })
  const picked = pickedView(tracker, options)
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={`How ${name} is displayed`}
      leading={<RowIcon color={color} icon={<TrackerGlyph tracker={tracker} size={22} />} />}
      footer={
        <Button full onClick={onClose}>
          Done
        </Button>
      }
    >
      <fieldset className={s.pictures}>
        <legend className="sr">{`How ${name} is displayed on the board`}</legend>
        {options.map((o) => {
          const chosen = o.id === picked
          const m = o.model
          return (
            <div key={o.id || 'start'} className={s.picture}>
              <input
                type="radio"
                name={group}
                className={s.pictureInput}
                checked={chosen}
                onChange={() => setTileView(tracker.uri, o.id)}
                aria-label={o.id ? o.label : `${o.label}, default`}
              />
              {/* A picture of the tile: the input names it, and nothing in it is pressed. */}
              <Tile
                aria-hidden="true"
                className={s.pictureTile}
                color={color}
                title={o.label}
                meta={o.id ? undefined : 'Default'}
                badge={chosen ? <Icons.check size={14} strokeWidth={3.2} /> : undefined}
                value={m.value || undefined}
                unit={m.unit || undefined}
                valueSize="sm"
                note={m.note || undefined}
                caption={m.caption || undefined}
              >
                <TilePicture model={m} size="small" />
              </Tile>
            </div>
          )
        })}
      </fieldset>
      {place?.count > 1 && (
        <div className={s.place} role="group" aria-label="Its place on the board">
          <p className={s.placeWords} role="status">{`${place.index + 1} of ${place.count}${place.title ? ` in ${place.title}` : ''}`}</p>
          <MoveButton label="Move earlier" icon={<Icons.chevronLeft size={20} />} atEnd={place.index === 0} onMove={() => onMove(-1)} />
          <MoveButton label="Move later" icon={<Icons.chevronRight size={20} />} atEnd={place.index === place.count - 1} onMove={() => onMove(1)} />
        </div>
      )}
    </ResponsiveSheet>
  )
}
