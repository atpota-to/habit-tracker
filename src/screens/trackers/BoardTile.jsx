// One tracker on the board (D5, DD3): a Tile on its label's tint drawn to fit
// what it tracks, or as its owner picked (utils/tileViews.js#drawnTile says
// which drawing; shared/TilePicture.jsx maps it to the chart). On a phone the
// tile opens the tracker's page; on desktop it selects the tracker for the
// inspector beside the board. The link is named by the tracker ("Run", "Run.
// Show in the panel"): the figures are the tile's own words and its chart's
// text, read once. While the clock is on this tracker the tile ticks by
// itself, and no other tile with it.
//
// While the board is being edited (`onEdit`, D-58) the whole tile is one
// button that opens its sheet, under a pencil, and its own action is put
// away: a press must never log. Its grid can then drag it (D-80).
import { Link } from 'react-router-dom'
import { Icons, Tile } from '../../ui'
import { stepCounter } from '../../state/trackerStore.js'
import { useLiveSeconds } from '../../hooks/useTrackerClock.js'
import { trackerPath } from '../../app/nav.js'
import { drawnTile } from '../../utils/tileViews.js'
import { toStored } from '../../utils/scale.js'
import { visibilityOf } from '../../utils/trackerPage.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import TilePicture from '../shared/TilePicture.jsx'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'

// What a phone gives its whole width: a row of days or months, and a rating's line (D5 "Run", "Mood").
const WIDE = new Set(['bars', 'line', 'heat'])

// The figure's size: a yes or no's largest beside the small boxes under it,
// but a word ("Done", "Not yet") or a long figure small enough to keep its
// unit beside it.
function sizeOf({ kind, value }, row) {
  if (row) return 'xl'
  if (value && (value.length > 6 || !/\d/.test(value))) return 'sm'
  return kind === 'boxes' || kind === 'times' ? 'lg' : 'md'
}

export default function BoardTile({ tracker, entries, now, weekOffset = 0, ctx, phone, selected = false, onSelect, onEdit }) {
  const name = tracker.value?.name || 'Untitled'
  const liveSeconds = useLiveSeconds(tracker.uri)
  const model = drawnTile(tracker, entries, { now, weekOffset, ctx, liveSeconds })
  const wide = phone && WIDE.has(model.kind)
  const row = wide && model.kind !== 'line'
  // A half tile on a phone has room for a figure or a chart, not a long meta.
  const half = phone && !wide
  const compact = half && model.compact
  const meta = half ? '' : phone ? model.meta : model.metaShort || model.meta
  // Past the free limit a half tile still says so ("Read only", D-43), under
  // its figure: beside a name it would wrap.
  const pastLimit = half && !!tracker.overLimit
  const action =
    !onEdit && model.action?.kind === 'step'
      ? { label: model.action.label, icon: <Icons.plus size={20} />, onClick: () => stepCounter(tracker, toStored(model.action.step, tracker.value?.scale || 0) || 1) }
      : undefined
  return (
    <Tile
      as="li"
      color={colorIdOf(tracker)}
      mark={<TrackerGlyph tracker={tracker} size={14} />}
      title={name}
      offProfile={visibilityOf(tracker).kind === 'off-profile'}
      meta={meta || undefined}
      value={(compact ? compact.value : model.value) || undefined}
      unit={(compact ? compact.unit : model.unit) || undefined}
      valueSize={sizeOf(model, row)}
      note={(phone ? model.note : (model.deskNote ?? model.note)) || undefined}
      caption={(pastLimit ? model.meta : compact ? compact.caption : model.caption) || undefined}
      action={action}
      {...(onEdit
        ? { onSelect: () => onEdit(tracker.uri), linkLabel: `${name}. Change how it’s displayed`, badge: <Icons.pencil size={14} /> }
        : {
            href: trackerPath(tracker.uri),
            linkAs: Link,
            onSelect: onSelect
              ? (e) => {
                  if (e && (e.metaKey || e.ctrlKey || e.shiftKey || e.button > 0)) return
                  e?.preventDefault?.()
                  onSelect(tracker.uri)
                }
              : undefined,
            linkLabel: onSelect ? `${name}. Show in the panel` : undefined,
          })}
      selected={selected}
      size={phone ? (wide && !row ? 'auto' : 'md') : 'lg'}
      span={wide ? 2 : 1}
      layout={row ? 'row' : 'column'}
      data-tracker-uri={tracker.uri}
    >
      {!compact && <TilePicture model={model} size={phone ? 'phone' : 'desk'} wide={row} />}
    </Tile>
  )
}
