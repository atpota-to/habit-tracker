import { clamp, cx, pctStr } from '../../utils/grain.js'

const defaultFormat = (value, max) => `${Math.round(max > 0 ? (value / max) * 100 : 0)}%`

/**
 * Progress — a 1u row whose fill IS the bar. The number it prints is DERIVED
 * (a percentage of a target), which is the one thing the accent is for.
 *
 *   <Progress label="Toward 2 L" value={1250} max={2000} />
 */
export default function Progress({ value = 0, max = 100, label, format = defaultFormat, className, ...rest }) {
  const v = clamp(Number(value) || 0, 0, Math.max(0, Number(max) || 0))
  return (
    <div
      className={cx('g-u', 'g-progress', className)}
      role="progressbar"
      aria-valuemin={0}
      aria-valuemax={max}
      aria-valuenow={v}
      aria-valuetext={format(v, max)}
      aria-label={typeof label === 'string' ? label : undefined}
      {...rest}
    >
      <span className="g-fill" style={{ width: pctStr(v, 0, max) }} />
      <div className="g-row">
        {label != null ? <span className="g-k g-trunc">{label}</span> : <span />}
        <span className="g-v g-v--ac">{format(v, max)}</span>
      </div>
    </div>
  )
}
