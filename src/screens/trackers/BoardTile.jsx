// One tracker on the board (D5, DD3): a Tile on its label's tint drawn to fit
// what it tracks (utils/boardTiles.js#tileModel picks the drawing; this maps
// it to the chart primitive). On a phone the tile opens the tracker's page;
// on desktop it selects the tracker for the inspector beside the board. The
// link is named by the tracker ("Run", "Run. Show in the panel"): the
// figures are the tile's own words and its chart's text, read once.
import { Link } from 'react-router-dom'
import { DayBoxes, HBar, Icons, MiniBars, MiniLine, Ring, Tile, TileQuote, TileSession, TrendLine } from '../../ui'
import { stepCounter, useConnectionNote } from '../../state/trackerStore.js'
import { connectionNoteWords, notedTile } from '../tracker/settings/connectionNote.js'
import { trackerPath } from '../../app/nav.js'
import { tileModel } from '../../utils/boardTiles.js'
import { toStored } from '../../utils/scale.js'
import { visibilityOf } from '../../utils/trackerPage.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { closedLockOf } from '../../utils/spacesView.js'

function Chart({ model, phone, wide }) {
  const c = model.chart
  if (!c) return null
  // DD3's desktop tiles draw the week without day letters (the text
  // alternative still names each day); D5's phone tiles keep them.
  const labels = phone ? c.labels : undefined
  switch (model.kind) {
    case 'bars':
      return <MiniBars {...c} labels={labels} height={wide ? 72 : 52} />
    case 'ring':
      return <Ring value={c.value} max={c.max} size={phone ? 80 : 84} label={c.label} />
    case 'boxes':
      return <DayBoxes days={c.days} size={phone ? 'sm' : 'md'} />
    case 'steps':
      return <DayBoxes days={c.days} columns={c.columns} size="sm" noun="steps" />
    case 'line':
      return <MiniLine {...c} labels={labels} height={phone ? 56 : 70} />
    case 'trend':
      return <TrendLine values={c.values} format={c.format} label={c.label} />
    case 'split':
      return <HBar segments={c.segments} label={c.label} />
    case 'session':
      return <TileSession when={c.when} rows={c.rows} />
    case 'quote':
      return <TileQuote text={c.text} when={c.when} />
    default:
      return null
  }
}

export default function BoardTile({ tracker, entries, now, weekOffset = 0, ctx, liveSeconds = 0, phone, selected = false, onSelect }) {
  const name = tracker.value?.name || 'Untitled'
  // A connection that isn't counting: its words, no figure or chart (connectionNote.js#notedTile).
  const noted = connectionNoteWords(useConnectionNote(tracker.uri), tracker.value?.connection)
  const model = notedTile(tileModel(tracker, entries, { now, weekOffset, ctx, liveSeconds }), noted)
  // A phone gives a weekly amount and a rating the whole width (D5 "Run", "Mood").
  const wide = phone && (model.kind === 'bars' || model.kind === 'line')
  const row = phone && model.kind === 'bars'
  // A half tile on a phone has room for a figure or a chart, not a long meta.
  const half = phone && !wide
  const compact = half && model.compact
  const meta = half ? '' : phone ? model.meta : model.metaShort || model.meta
  // Its group closed to you: no plus (its page says why).
  const closed = !!closedLockOf(tracker)
  const action =
    !closed && model.action?.kind === 'step'
      ? { label: model.action.label, icon: <Icons.plus size={20} />, onClick: () => stepCounter(tracker, toStored(model.action.step, tracker.value?.scale || 0) || 1) }
      : undefined
  return (
    <Tile
      as="li"
      color={colorIdOf(tracker)}
      title={name}
      offProfile={visibilityOf(tracker).kind === 'off-profile'}
      meta={meta || undefined}
      value={(compact ? compact.value : model.value) || undefined}
      unit={(compact ? compact.unit : model.unit) || undefined}
      valueSize={row ? 'xl' : model.kind === 'boxes' ? 'lg' : model.value && model.value.length > 6 ? 'sm' : 'md'}
      note={(phone ? model.note : (model.deskNote ?? model.note)) || undefined}
      caption={(compact ? compact.caption : model.caption) || undefined}
      action={action}
      href={trackerPath(tracker.uri)}
      linkAs={Link}
      onSelect={
        onSelect
          ? (e) => {
              if (e && (e.metaKey || e.ctrlKey || e.shiftKey || e.button > 0)) return
              e?.preventDefault?.()
              onSelect(tracker.uri)
            }
          : undefined
      }
      linkLabel={onSelect ? `${name}. Show in the panel` : undefined}
      selected={selected}
      size={phone ? (wide && !row ? 'auto' : 'md') : 'lg'}
      span={wide ? 2 : 1}
      layout={row ? 'row' : 'column'}
      data-tracker-uri={tracker.uri}
    >
      {!compact && <Chart model={model} phone={phone} wide={row} />}
    </Tile>
  )
}
