// One chart on a custom board, as a Tile on its tracker's tint (D5, DD3's
// tile anatomy): the chart's name (with the eye-slash when its tracker is off
// your profile, as on the default board), what helps read it, the lead figure
// with its words, and the chart. The title opens the tracker's page (named
// "Weekly distance. Open Run", the figures left to the tile's words); the
// round action edits the chart (at the foot's right, with or without a
// chart). A chart whose tracker was deleted says so, in grey.
import { Link } from 'react-router-dom'
import { Icons, Tile } from '../../ui'
import { trackerPath } from '../../app/nav.js'
import { widgetTile } from '../../utils/dashboard.js'
import { useMinute } from '../../hooks/useMinute.js'
import { visibilityOf } from '../../utils/trackerPage.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import ChartPicture from './ChartPicture.jsx'
import s from './Boards.module.css'

/**
 * @param {{ widget, tracker, entries, phone, onEdit?: Function, as?: string, preview?: boolean, span?: 1|2 }} props
 *   `preview` is the chart sheet's live picture: no link and no action.
 *   `span` overrides the tile's own width (DashboardView pairs figures on a phone).
 */
export default function WidgetTile({ widget, tracker, entries, phone, onEdit, as = 'li', preview = false, span }) {
  // The figure as of this minute (a streak still running today counts today).
  const now = useMinute()
  const m = widgetTile(widget, tracker, entries, now)
  const name = tracker?.value?.name || 'the tracker'
  const linked = !preview && !!tracker
  const width = span || ((phone ? m.wide : m.deskWide) ? 2 : 1)
  return (
    <Tile
      as={as}
      color={tracker ? colorIdOf(tracker) : 'grey'}
      title={m.heading}
      offProfile={!!tracker && visibilityOf(tracker).kind === 'off-profile'}
      meta={m.meta || undefined}
      value={m.value || undefined}
      unit={m.unit || undefined}
      valueSize={m.value && m.value.length > 7 ? 'sm' : 'md'}
      note={m.note || undefined}
      href={linked ? trackerPath(tracker.uri) : undefined}
      linkAs={Link}
      linkLabel={linked && m.heading !== name ? `${m.heading}. Open ${name}` : undefined}
      action={
        onEdit && !preview
          ? { label: `Edit the chart ${m.heading}`, icon: <Icons.edit size={18} />, onClick: onEdit }
          : undefined
      }
      size={preview ? 'auto' : 'lg'}
      span={preview ? 1 : width}
      className={s.tile}
      data-chart={m.chart?.kind || 'figure'}
      data-widget-uri={preview ? undefined : widget?.uri}
    >
      {m.chart ? <ChartPicture chart={m.chart} alt={m.alt} height={phone ? 56 : 64} /> : null}
    </Tile>
  )
}

