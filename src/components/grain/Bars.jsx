import { cx, clamp } from '../../utils/grain.js'

/**
 * Bars — the chart. Flat vertical bars, no axes, no grid, no ticks: the shape
 * of the data is the whole decoration. Ink bars for real values, one accent bar
 * for the live or selected one, a dashed accent line for a goal.
 *
 * `data: [{ key, label, value }]`. `max` defaults to the data's own maximum.
 * `axis` is an optional strip of dim labels under the bars.
 *
 *   <Bars data={days} goal={2000} selectedKey={sel} onSelect={setSel}
 *         axis={['Mon', 'Sun']} />
 */
export default function Bars({
  data = [],
  max,
  height,
  tone = 'ink',
  goal = null,
  selectedKey = null,
  onSelect,
  axis = [],
  format,
  ariaLabel,
  className,
  ...rest
}) {
  const values = data.map((d) => Number(d?.value) || 0)
  const top = Number.isFinite(max) && max > 0 ? max : Math.max(1, ...values)
  const pickable = typeof onSelect === 'function'

  return (
    <div style={{ position: 'relative' }} {...rest}>
      <div
        className={cx('g-bars', className)}
        style={height != null ? { '--chart-h': typeof height === 'number' ? `${height}px` : height } : undefined}
        role={ariaLabel ? 'img' : undefined}
        aria-label={ariaLabel}
      >
        {data.map((d, i) => {
          const v = values[i]
          const selected = selectedKey != null && d?.key === selectedKey
          const cls = cx(
            'g-bar',
            (tone === 'accent' || selected) && 'g-bar--ac',
            tone !== 'accent' && !selected && v > 0 && 'g-bar--on',
          )
          const style = { height: `${clamp((v / top) * 100, 0, 100)}%` }
          if (!pickable) {
            return <i key={d?.key ?? i} className={cls} style={style} title={d?.label || undefined} />
          }
          return (
            <i
              key={d?.key ?? i}
              className={cls}
              style={style}
              role="button"
              tabIndex={0}
              aria-label={`${d?.label ?? d?.key ?? i}: ${format ? format(v) : v}`}
              aria-pressed={selected}
              onClick={() => onSelect(d?.key, d)}
              onKeyDown={(e) => {
                if (e.key !== 'Enter' && e.key !== ' ') return
                e.preventDefault()
                onSelect(d?.key, d)
              }}
            />
          )
        })}
      </div>
      {goal != null && goal > 0 && (
        <div className="g-goal-line" style={{ top: `${clamp((1 - goal / top) * 100, 0, 100)}%` }} aria-hidden="true" />
      )}
      {axis.length > 0 && (
        <div className="g-bars-axis">
          {axis.map((a, i) => (
            <span key={typeof a === 'string' ? `${a}-${i}` : i}>{a}</span>
          ))}
        </div>
      )}
    </div>
  )
}

/** Spark — the 1u inline form of the same chart. Read-only by design. */
export function Spark({ data = [], max, className, ariaLabel, ...rest }) {
  const values = data.map((d) => Number(d?.value) || 0)
  const top = Number.isFinite(max) && max > 0 ? max : Math.max(1, ...values)
  return (
    <div
      className={cx('g-bars', 'g-bars--mini', className)}
      role={ariaLabel ? 'img' : undefined}
      aria-label={ariaLabel}
      {...rest}
    >
      {data.map((d, i) => (
        <i
          key={d?.key ?? i}
          className={cx('g-bar', values[i] > 0 && 'g-bar--on')}
          style={{ height: `${clamp((values[i] / top) * 100, 0, 100)}%` }}
        />
      ))}
    </div>
  )
}
