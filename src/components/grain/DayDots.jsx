import { cx, isToday } from '../../utils/grain.js'

/**
 * DayDots — the compact day strip: one small SQUARE per day, filled when the
 * day was kept, with a hairline ring on today. (The name is historical; circles
 * are reserved for tap dots and pulse rings.)
 *
 *   <DayDots days={last14} />
 */
export default function DayDots({ days = [], size = 6, ariaLabel, className, ...rest }) {
  return (
    <div
      className={cx('g-daydots', className)}
      role={ariaLabel ? 'img' : undefined}
      aria-label={ariaLabel}
      {...rest}
    >
      {days.map((d, i) => (
        <i
          key={d?.date ?? i}
          className={cx(
            'g-daydot',
            (d?.state === 'kept' || d?.state === 'partial') && 'g-daydot--on',
            (d?.today ?? isToday(d?.date)) && 'g-daydot--today',
          )}
          style={size !== 6 ? { width: size, height: size } : undefined}
          title={d?.date || undefined}
        />
      ))}
    </div>
  )
}
