import { useMemo } from 'react'
import { Pencil, Trash2, Share2 } from 'lucide-react'
import { useTrackers } from '../state/trackerStore.js'
import { useAuth } from '../hooks/useAuth.js'
import { openBskyCompose } from '../state/uiStore.js'
import { widgetPostText, widgetCardEmbed } from '../utils/shareText.js'
import { ogImageUrl, shareUrl } from '../utils/og.js'
import { KIND_META } from '../constants/kinds.js'
import { fromStored } from '../utils/scale.js'
import { formatNum } from '../utils/format.js'
import { series, buckets, calendarCells, dailyCountEntries } from '../utils/analytics.js'
import {
  habitStreak,
  habitPeriod,
  habitTarget,
  successCount,
  loggedPeriodCount,
} from '../utils/metrics.js'
import LineChart from './charts/LineChart.jsx'
import BarChart from './charts/BarChart.jsx'
import CalendarHeatmap from './charts/CalendarHeatmap.jsx'
import StatCard from './charts/StatCard.jsx'

const TYPE_LABEL = { heatmap: 'Heatmap', line: 'Line', area: 'Area', bar: 'Bar', stat: 'Stat' }
// Stable identities for absent data, so the useMemos below actually hold for
// widgets whose tracker has no entries (a fresh `[]` per render would bust them).
const EMPTY_ENTRIES = []
const EMPTY_CFG = {}
const STAT_LABEL = {
  total: 'Total',
  average: 'Average',
  current: 'Current',
  streak: 'Streak',
  best: 'Best day',
  days: 'Days logged',
  rate: 'Success rate',
}

// Real (unscaled) goal line for a tracker, or null when it has none.
function goalFor(tracker) {
  const v = tracker?.value || {}
  const scale = v.scale || 0
  if (tracker.kind === 'target' && v.targetValue != null) return fromStored(v.targetValue, scale)
  if (tracker.kind === 'average' && v.target != null) return fromStored(v.target, scale)
  if (tracker.kind === 'habit') return 1
  return null
}

// Compute a stat widget's headline { value, unit, sublabel }.
function computeStat(stat, entries, tracker) {
  const scale = tracker.value?.scale || 0
  const unit = tracker.value?.unit || ''
  const pts = series(entries, { scale })
  const vals = pts.map((p) => p.value)
  const sum = vals.reduce((s, v) => s + v, 0)
  switch (stat) {
    case 'average':
      return { value: formatNum(vals.length ? sum / vals.length : 0), unit, sublabel: `over ${vals.length} days` }
    case 'current':
      return { value: formatNum(vals.length ? vals[vals.length - 1] : 0), unit, sublabel: pts.length ? pts[pts.length - 1].key : '' }
    case 'best':
      return { value: formatNum(vals.length ? Math.max(...vals) : 0), unit, sublabel: 'best single day' }
    case 'days':
      return { value: formatNum(new Set(pts.map((p) => p.key)).size), unit: '', sublabel: 'days logged' }
    case 'streak': {
      const s = habitStreak(entries, habitPeriod(tracker), habitTarget(tracker))
      return { value: formatNum(s), unit: '', sublabel: `${habitPeriod(tracker)} streak` }
    }
    case 'rate': {
      const period = habitPeriod(tracker)
      const target = habitTarget(tracker)
      const done = successCount(entries, period, target)
      const logged = loggedPeriodCount(entries, period)
      return { value: logged ? Math.round((100 * done) / logged) : 0, unit: '%', sublabel: `${done}/${logged} ${period}s met` }
    }
    default:
      return { value: formatNum(sum), unit, sublabel: `over ${new Set(pts.map((p) => p.key)).size} days` }
  }
}

export default function DashboardWidget({ widget, editing, onEdit, onDelete }) {
  const { trackers, entriesByTracker } = useTrackers()
  const { session } = useAuth()
  const cfg = widget.value?.config || EMPTY_CFG
  const type = widget.value?.type || 'line'
  const trackerUri = widget.value?.tracker
  const tracker = trackers.find((t) => t.uri === trackerUri) || null
  const rawEntries = entriesByTracker[trackerUri] || EMPTY_ENTRIES
  // A logbook charts as entries-written-per-day; numeric kinds chart raw values.
  const logbook = tracker?.kind === 'logbook'
  const entries = useMemo(() => (logbook ? dailyCountEntries(rawEntries) : rawEntries), [logbook, rawEntries])
  const scale = logbook ? 0 : tracker?.value?.scale || 0
  const color = cfg.color || KIND_META[tracker?.kind]?.color || 'var(--color-accent)'

  const heading = widget.value?.title || tracker?.value?.name || TYPE_LABEL[type] || 'Widget'
  const subtitle = tracker
    ? type === 'stat'
      ? STAT_LABEL[cfg.stat || 'total']
      : `${TYPE_LABEL[type]}${cfg.rangeDays ? ` · ${cfg.rangeDays}d` : ''}`
    : 'Tracker unavailable'

  const body = useMemo(() => {
    if (!tracker) {
      return <div className="widget-empty tiny muted">This tracker was deleted. Edit or remove this widget.</div>
    }
    if (type === 'stat') {
      const s = computeStat(cfg.stat || 'total', entries, tracker)
      return <StatCard value={s.value} unit={s.unit} label={STAT_LABEL[cfg.stat || 'total']} sublabel={s.sublabel} color={color} />
    }
    if (type === 'heatmap') {
      const weeks = cfg.rangeDays ? Math.max(4, Math.ceil(cfg.rangeDays / 7)) : 26
      const cells = calendarCells(entries, { weeks, scale })
      return <CalendarHeatmap cells={cells} color={color} />
    }
    if (type === 'bar') {
      const bars = buckets(entries, {
        period: cfg.period || 'week',
        aggregation: cfg.aggregation || 'sum',
        rangeDays: cfg.rangeDays || 0,
        scale,
      })
      if (!bars.length) return <div className="widget-empty tiny muted">No data logged yet.</div>
      return <BarChart bars={bars} color={color} />
    }
    // line / area
    const pts = series(entries, { rangeDays: cfg.rangeDays || 0, scale })
    if (!pts.length) return <div className="widget-empty tiny muted">No data logged yet.</div>
    return <LineChart points={pts} area={type === 'area'} goal={cfg.showGoal ? goalFor(tracker) : null} color={color} />
  }, [tracker, type, cfg, entries, scale, color])

  // Share this widget's headline stat to Bluesky (with an OG card image).
  const shareWidget = () => {
    if (!tracker) return
    const statKind = type === 'stat' ? cfg.stat || 'total' : tracker.kind === 'habit' ? 'streak' : 'total'
    const s = computeStat(statKind, entries, tracker)
    const valueText = `${s.value}${s.unit ? ` ${s.unit}` : ''}`.trim()
    const og = { kind: 'log', title: heading, value: valueText, subtitle: s.sublabel || undefined, handle: session?.handle }
    const link = shareUrl({ ...og, ref: session?.handle || session?.did, to: '/insights' })
    const ogImage = ogImageUrl(og)
    openBskyCompose({
      kind: 'log',
      message: widgetPostText({ title: heading, valueText, sublabel: s.sublabel }),
      embed: widgetCardEmbed({ link, title: heading, valueText }),
      link,
      ogImageUrl: ogImage,
    })
  }

  return (
    <div className="widget card">
      <div className="widget-head">
        <div className="grow truncate">
          <div className="widget-title truncate">{heading}</div>
          <div className="widget-sub tiny muted truncate">{subtitle}</div>
        </div>
        <div className="row" style={{ gap: 2 }}>
          {tracker && (
            <button className="btn btn-icon btn-ghost" onClick={shareWidget} title="Share to Bluesky" aria-label="Share to Bluesky">
              <Share2 size={15} />
            </button>
          )}
          {editing && (
            <>
              <button className="btn btn-icon btn-ghost" onClick={onEdit} title="Edit widget" aria-label="Edit widget">
                <Pencil size={15} />
              </button>
              <button className="btn btn-icon btn-ghost" onClick={onDelete} title="Remove widget" aria-label="Remove widget">
                <Trash2 size={15} />
              </button>
            </>
          )}
        </div>
      </div>
      <div className="widget-body">{body}</div>
    </div>
  )
}
