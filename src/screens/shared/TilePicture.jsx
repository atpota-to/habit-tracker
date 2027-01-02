// A board tile's one picture: a model from utils/tileViews.js#drawnTile (or
// boardTiles.js#tileModel) drawn with the ui charts. The board
// (trackers/BoardTile.jsx), the sheet that offers the pictures
// (trackers/TileSheet.jsx) and a tracker's settings preview
// (create/Preview.jsx) all draw through it, so a picture looks the same
// wherever it is shown.
//
//   size   'desk'   a tile from 1000px (DD3): no day letters, since the text
//                   alternative names each day
//          'phone'  a tile under 1000px (D5): the letters under the bars
//          'small'  the settings rail's tile
//   wide   the phone's whole-width tile, whose bars stand taller
//
// A year's bars keep their month letters at every size (`chart.lettered`):
// nothing else says which month is which.
import { DayBoxes, HBar, MiniBars, MiniLine, ProgressBar, Ring, TileQuote, TileSession, TrendLine } from '../../ui'
import { Heatmap } from '../boards/ChartPicture.jsx'
import RouteFigure from './RouteFigure.jsx'

const SIZES = {
  desk: { bars: 52, line: 70, ring: 84, boxes: 'md' },
  phone: { bars: 52, line: 56, ring: 80, boxes: 'sm' },
  small: { bars: 36, line: 40, ring: 64, boxes: 'sm' },
}

export default function TilePicture({ model, size = 'desk', wide = false }) {
  const c = model.chart
  if (!c) return null
  const at = SIZES[size] || SIZES.desk
  const letters = size === 'phone' ? c.labels : undefined
  switch (model.kind) {
    case 'bars':
      return <MiniBars {...c} labels={c.lettered ? c.labels : letters} height={wide ? 72 : at.bars} />
    case 'progress':
      // The figures it stands for are printed over it, so it is drawn and not read twice.
      return <ProgressBar tone="tint" value={c.value} max={c.max} mark={c.mark} />
    case 'heat':
      return <Heatmap cols={c.cols} label={c.label} />
    case 'ring':
      return <Ring value={c.value} max={c.max} size={at.ring} label={c.label} />
    case 'boxes':
      return <DayBoxes days={c.days} size={at.boxes} />
    case 'steps':
      return <DayBoxes days={c.days} columns={c.columns} size="sm" noun="steps" />
    case 'times':
      // A slot for each time the goal asks for (D-74): the count over them says it.
      return <DayBoxes days={c.days} columns={c.columns} size={at.boxes} decorative />
    case 'line':
      return <MiniLine {...c} labels={letters} height={at.line} />
    case 'trend':
      return <TrendLine values={c.values} min={c.min} max={c.max} format={c.format} label={c.label} />
    case 'split':
      return <HBar segments={c.segments} label={c.label} />
    case 'session':
      // A workout with routes on draws its newest route (P8.6), in the
      // tile's own label colour, in place of the rows.
      return c.route ? <RouteFigure polyline={c.route.polyline} label={c.route.label} size="md" tone="tint" /> : <TileSession when={c.when} rows={c.rows} />
    case 'quote':
      return <TileQuote text={c.text} when={c.when} />
    default:
      return null
  }
}
