// One chart on a custom board, as a Tile on its tracker's tint (D5, DD3's
// tile anatomy): the chart's name (with the eye-slash when its tracker is off
// your profile, as on the default board), what helps read it, the lead figure
// with its words, and the chart. The title opens the tracker's page (named
// "Weekly distance. Open Run", the figures left to the tile's words); the
// round action edits the chart (at the foot's right, with or without a
// chart). A chart whose tracker was deleted says so, in grey.
//
// A chart of a form's private column (P8.3, D-26), or of a total or a goal
// rate that reads one: its figure is worked out from the owner's rows joined
// with their private parts. Until this session has read the parts it waits,
// a block where its figure goes; where they can't be read on this device it
// draws no figure, no chart and no chart words and says "Kept in your
// private space, which isn’t available here.", as the tracker's own metric
// tiles do, never "Nothing logged yet." (architecture rule 9;
// hooks/usePrivateInputLocks.js#usePrivatePartsHold). The chart sheet's live
// picture is this tile, so it says the same.
import { Link } from 'react-router-dom'
import { Icons, Skeleton, Tile } from '../../ui'
import { trackerPath } from '../../app/nav.js'
import { widgetReadsPrivate, widgetTile } from '../../utils/dashboard.js'
import { PRIVATE_LOCK_WORDS } from '../../utils/fieldPrivacy.js'
import { useMinute } from '../../hooks/useMinute.js'
import { usePrivatePartsHold } from '../../hooks/usePrivateInputLocks.js'
import { visibilityOf } from '../../utils/trackerPage.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import ChartPicture from './ChartPicture.jsx'
import s from './Boards.module.css'

// Whether a chart's figure reads a value a row keeps in its private part is
// utils/dashboard.js#widgetReadsPrivate (asserted by check-journalboard).
/**
 * @param {{ widget, tracker, entries, model?, phone, onEdit?: Function, as?: string, preview?: boolean, span?: 1|2 }} props
 *   `model` is widgetTile's, where the board has worked it out (hooks/useChartModels.js).
 *   `preview` is the chart sheet's live picture: no link and no action.
 *   `span` overrides the tile's own width (DashboardView pairs figures on a phone).
 */
export default function WidgetTile({ widget, tracker, entries, model, phone, onEdit, as = 'li', preview = false, span }) {
  // The figure as of this minute (a streak still running today counts today).
  const now = useMinute()
  const m = model || widgetTile(widget, tracker, entries, now)
  // null for anything but a form with a private column whose parts aren't in its rows.
  const partsHold = usePrivatePartsHold(tracker, entries)
  const held = partsHold && !m.missing && widgetReadsPrivate(widget, tracker) ? partsHold : null
  const waiting = held === 'loading'
  const name = tracker?.value?.name || 'the tracker'
  const linked = !preview && !!tracker
  const width = span || ((phone ? m.wide : m.deskWide) ? 2 : 1)
  // A figure still waiting: a block at the value line's height, named for a reader.
  const value = waiting ? (
    <>
      <Skeleton width={88} height={28} />
      <span className="sr">Loading</span>
    </>
  ) : held ? undefined : m.value || undefined
  return (
    <Tile
      as={as}
      color={tracker ? colorIdOf(tracker) : 'grey'}
      mark={tracker ? <TrackerGlyph tracker={tracker} size={14} /> : undefined}
      title={m.heading}
      offProfile={!!tracker && visibilityOf(tracker).kind === 'off-profile'}
      meta={held ? undefined : m.meta || undefined}
      value={value}
      unit={held ? undefined : m.unit || undefined}
      valueSize={!held && m.value && m.value.length > 7 ? 'sm' : 'md'}
      note={held === 'unavailable' ? PRIVATE_LOCK_WORDS.unavailable : waiting ? undefined : m.note || undefined}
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
      data-chart={held ? 'figure' : m.chart?.kind || 'figure'}
      data-widget-uri={preview ? undefined : widget?.uri}
    >
      {!held && m.chart ? <ChartPicture chart={m.chart} alt={m.alt} height={phone ? 56 : 64} /> : null}
    </Tile>
  )
}

