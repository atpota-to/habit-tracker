import { cx } from '../mt/cx.js'

/**
 * FLAT BARS — the one bar mark the Charts tab draws.
 *
 * `Solo-Dataset.dc.html` ("Volume this week · 7,642 kg"): a 52px key, a bar of
 * the track's tape label, the figure hard right, 22px to a row. No axis, no
 * grid, no rounded end, no gradient, no legend — the row names itself and the
 * figure is printed, so nothing has to be read off a scale.
 *
 * The goal is a DASHED INK line across the bars (§G: "the goal line dashed
 * ink"), never a second colour.
 *
 * Every colour arrives through `--mt-label`, resolved from `data-label` on the
 * root by `m20-timeline.css`; a row may carry a `tint` (an opacity of that one
 * colour, §A.2) so a category split stays one hue.
 *
 * @param {Array<{key,label,value,tint?,empty?}>} rows  oldest → newest
 * @param {number} max        the domain top (0 or absent ⇒ derived)
 * @param {string} label      the tape-label id the bars paint with
 * @param {Function} format   value → the printed figure
 * @param {number|null} goal  a target, in the same units as `value`
 * @param {string} keyCol     the key column's width
 */
export default function FlatBars({
  rows = [],
  max,
  label,
  format = String,
  goal = null,
  keyCol = '58px',
  valueCol = '64px',
  ariaLabel,
  className,
}) {
  if (!rows.length) return null

  const vals = rows.map((r) => Number(r.value)).filter(Number.isFinite)
  const top = Math.max(Number(max) > 0 ? Number(max) : 0, ...(vals.length ? vals : [0]), goal != null ? goal : 0)
  const width = (v) => (top > 0 && Number.isFinite(Number(v)) ? `${Math.max(0, Math.min(1, Number(v) / top)) * 100}%` : '0%')
  const goalLeft = goal != null && top > 0 ? `${Math.max(0, Math.min(1, goal / top)) * 100}%` : null

  // A chart is one image to a screen reader, so its label carries the figures
  // themselves — otherwise the marks say nothing at all.
  const spoken = rows
    .filter((r) => r.value != null && !r.empty)
    .map((r) => `${r.label} ${format(r.value)}`)
    .join(', ')
  const label2 = [ariaLabel, spoken].filter(Boolean).join(': ')

  return (
    <div
      className={cx('mt-chart-bars', className)}
      data-label={label || 'grey'}
      role="img"
      aria-label={label2}
      style={{ '--mt-chart-key': keyCol, '--mt-chart-val': valueCol }}
    >
      {rows.map((r) => (
        <div className="mt-chart-bar" key={r.key}>
          <span className="mt-chart-bar-k mt-dim">{r.label}</span>
          <span className="mt-chart-bar-lane">
            {r.value == null || r.empty ? null : (
              <span className="mt-chart-bar-fill" style={r.tint != null ? { width: width(r.value), opacity: r.tint } : { width: width(r.value) }} />
            )}
            {goalLeft ? <span className="mt-chart-bar-goal" style={{ left: goalLeft }} /> : null}
          </span>
          {/* A period with nothing in it is empty paper, not an em-dash and
              not a zero: the row still prints its day, so the gap is counted
              without being scolded (§I). */}
          <span className="mt-chart-bar-v mt-num">{r.value == null || r.empty ? '' : format(r.value)}</span>
        </div>
      ))}
    </div>
  )
}
