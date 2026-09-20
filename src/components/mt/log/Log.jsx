import { cx } from '../cx.js'
import LogDay from './LogDay.jsx'
import Line from './Line.jsx'

/**
 * The Log — MULTITRACK §B.6, §F.
 *
 * Time down the page, **today at the bottom**: the days arrive oldest first
 * (that is what `utils/timeline.js#logLines` returns) and the screen opens
 * scrolled to the end. Columns are geometry, so they ride an inline custom
 * property: personal `TIME 44 · TRACK 1fr · ENTRY 96 · TOTAL 84`, feed
 * `TIME 44 · WHO·TRACK 1fr · ENTRY 84 · THEIR TOTAL 76`.
 *
 * Presentational: `days` comes from the engine, `renderExpansion(line)` from
 * the screen (the personal Log's actions, the feed's "noted by n · Note it ·
 * Reply · Their tracks ›").
 */
const COLS = {
  personal: '44px 1fr 96px 84px',
  feed: '44px 1fr 84px 76px',
}

const HEADS = {
  personal: ['Time', 'Track', 'Entry', 'Total'],
  feed: ['Time', 'Who · track', 'Entry', 'Their total'],
}

export function Log({ days = [], selected = null, onSelect, columns = 'personal', renderExpansion, className }) {
  const heads = HEADS[columns] || HEADS.personal
  return (
    <div className={cx('mt-log', className)} style={{ '--mt-logcols': COLS[columns] || COLS.personal }}>
      <div className="mt-log-head">
        {heads.map((h) => (
          <div key={h}>{h}</div>
        ))}
      </div>
      {days.map((d) => (
        <LogDay key={d.key} label={d.label} sub={d.sub} count={d.kept ?? d.count}>
          {(d.lines || []).map((l) => (
            <Line
              key={l.id}
              time={l.time}
              swatch={l.label}
              track={l.track}
              who={l.who}
              entry={l.entry}
              total={l.total}
              live={l.live}
              open={selected === l.id}
              onPress={onSelect ? () => onSelect(selected === l.id ? null : l.id, l) : undefined}
            >
              {renderExpansion && selected === l.id ? renderExpansion(l) : null}
            </Line>
          ))}
        </LogDay>
      ))}
    </div>
  )
}

export default Log
