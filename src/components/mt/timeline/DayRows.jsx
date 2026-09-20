import { cx } from '../cx.js'
import Lane from './Lane.jsx'
import Playhead from './Playhead.jsx'

/**
 * The solo time view's seven rows — MULTITRACK §B.5, §G (Solo-Time).
 *
 * One row per day of the week under a shared hour ruler, today last, taller,
 * and carrying the playhead. Each row is a lane of clips placed by time of
 * day, so a week of sessions reads as a shape.
 *
 * @param {Array}  days  [{ key, label, today }] oldest first
 * @param {object} marksByDay  { [dayKey]: Mark[] }
 * @param {number} nowX  now's fraction across the hour window (null when
 *   outside — a past week draws no playhead)
 * @param {string} [playheadLabel]  the NOW tag ('' for a bare line)
 * @param {'top'|'bottom'} [tagAt='bottom']  which end of the line the tag sits
 *   at — Solo-Time.dc.html puts it under the last day row
 */
export function DayRows({
  days = [],
  marksByDay = {},
  nowX = null,
  color = null,
  labelCol = 64,
  selected = null,
  onSelect,
  onOpenDay,
  playheadLabel = '',
  tagAt = 'bottom',
}) {
  return (
    <div className="mt-dayrows">
      {days.map((d) => (
        <div
          key={d.key}
          className={cx('mt-dayrow', d.today && 'mt-dayrow--today')}
          style={{ gridTemplateColumns: `${labelCol}px 1fr` }}
        >
          {onOpenDay ? (
            <button type="button" className="mt-track-label" onClick={() => onOpenDay(d.key)}>
              {d.label}
            </button>
          ) : (
            <div className="mt-track-label">{d.label}</div>
          )}
          <Lane
            marks={marksByDay[d.key] || []}
            color={color}
            cols={0}
            selected={selected}
            onSelect={onSelect}
            vfill={false}
          />
        </div>
      ))}
      {nowX != null ? <Playhead x={nowX} label={playheadLabel} inset={labelCol} tagAt={tagAt} /> : null}
    </div>
  )
}

export default DayRows
