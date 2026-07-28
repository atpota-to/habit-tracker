import { cx } from '../utils/grain.js'

// Calendar-ish heatmap. `days` = [{ date, state:'hit'|'miss'|'none', today }],
// column-major 7-row grid (each column = 7 consecutive days).
//
// GRAIN: a retired shape kept at this path for its call sites, reimplemented as
// a CORE SAMPLE grid — filled square = kept, `--hr` = missed, transparent = no
// data, a hairline ring on today. No tint, no opacity ramp; `color` is accepted
// and ignored (per-substrate colour is retired).
export default function Heatmap({ days = [], color, ariaLabel }) {
  return (
    <div
      className="g-core-cells"
      style={{
        gridTemplateColumns: `repeat(${Math.max(1, Math.ceil(days.length / 7))}, 1fr)`,
        gridTemplateRows: 'repeat(7, 1fr)',
        width: '100%',
        height: 'calc(var(--u) * 2)',
      }}
      role="img"
      aria-label={ariaLabel || 'Calendar of logged days'}
    >
      {days.map((d) => (
        <i
          key={d.date}
          className={cx(
            'g-core-cell',
            d.state === 'hit' && 'g-core-cell--on',
            d.state === 'none' && 'g-core-cell--void',
            d.today && 'g-core-cell--today',
          )}
          title={`${d.date}${d.state !== 'none' ? ` · ${d.state}` : ''}`}
        />
      ))}
    </div>
  )
}
