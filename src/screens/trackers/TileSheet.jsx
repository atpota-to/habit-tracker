// How one tracker's tile is drawn on the board (D-58; spec §10.65): every
// picture it can be, each the tile itself over the tracker's own days
// (utils/tileViews.js#tileViewOptions), the one it starts with first. A radio
// group: choosing applies at once, to the board behind too, and Done, Esc or
// the scrim closes it, as every choice sheet (settings/ChoiceSheet.jsx).
// Picking the first clears the pick, so the tile follows the tracker again
// when its goal changes.
import { useId } from 'react'
import { Button, Icons, ResponsiveSheet, RowIcon, Tile } from '../../ui'
import { setTileView } from '../../state/trackerStore.js'
import { useLiveSeconds } from '../../hooks/useTrackerClock.js'
import { pickedView, tileViewOptions } from '../../utils/tileViews.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import TilePicture from '../shared/TilePicture.jsx'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import s from './Trackers.module.css'

export default function TileSheet({ tracker, entries, now, ctx, open, onClose }) {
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
      title={`How ${name} is drawn`}
      leading={<RowIcon color={color} icon={<TrackerGlyph tracker={tracker} size={22} />} />}
      footer={
        <Button full onClick={onClose}>
          Done
        </Button>
      }
    >
      <fieldset className={s.pictures}>
        <legend className="sr">{`How ${name} is drawn on the board`}</legend>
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
    </ResponsiveSheet>
  )
}
