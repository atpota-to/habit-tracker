import DashedOutline from '../DashedOutline.jsx'
import s from './MiniBars.module.css'

/**
 * MiniBars: a week of amounts as bars (D5, DD3 "Run"). Plain numbers in.
 *
 * - `values`: one number per day, `null` (or 0) when nothing was logged. An
 *   empty day is a short soft stub, never a gap.
 * - `pending`: the dashed bar on today when today has no value yet. A number
 *   is an amount still to come in the same units (5.9 km to go draws a 5.9
 *   high outline); `true` draws a half-height outline.
 * - `tone`: "tint" on a board tile (the default), "solid" on a check-in card,
 *   "dark" on the check-in surface. Colours come from the nearest data-label.
 * - Text alternative: `label` (preferred), else one composed from
 *   `longLabels` (or `labels`) and the values.
 */
export default function MiniBars({
  values = [],
  labels,
  longLabels,
  todayIndex,
  pending = false,
  max,
  height = 56,
  fill = false,
  tone = 'tint',
  label,
  format = (v) => String(v),
  className,
}) {
  const n = values.length
  const today = todayIndex ?? n - 1
  const todayEmpty = values[today] == null || values[today] <= 0
  const pendingValue = todayEmpty && pending ? (pending === true ? null : Number(pending)) : null
  const top = Math.max(
    max ?? 0,
    ...values.map((v) => (v == null ? 0 : v)),
    pendingValue ?? 0,
    1e-9,
  )
  const pct = (v) => `${Math.max(0, Math.min(100, (v / top) * 100))}%`

  const alt =
    label ||
    values
      .map((v, i) => {
        const day = longLabels?.[i] ?? labels?.[i] ?? `Day ${i + 1}`
        if (v == null || v <= 0) return i === today && pending ? `${day} not yet` : `${day} nothing`
        return `${day} ${format(v)}`
      })
      .join(', ')

  return (
    <div
      className={[s.root, className].filter(Boolean).join(' ')}
      data-tone={tone}
      data-fill={fill || undefined}
      role="img"
      aria-label={alt}
      style={{ '--n': n, '--h': `${height}px` }}
    >
      <div className={s.bars} aria-hidden="true">
        {values.map((v, i) => {
          if (v == null || v <= 0) {
            if (i === today && pending) {
              return (
                <span
                  key={i}
                  className={s.pending}
                  style={{ height: pendingValue == null ? '50%' : `max(10px, ${pct(pendingValue)})` }}
                >
                  <DashedOutline radius={6} />
                </span>
              )
            }
            return <span key={i} className={s.empty} />
          }
          return <span key={i} className={s.bar} style={{ height: `max(8px, ${pct(v)})` }} />
        })}
      </div>
      {labels && (
        <div className={s.labels} aria-hidden="true">
          {labels.map((l, i) => (
            <span key={i} data-today={i === today || undefined}>
              {l}
            </span>
          ))}
        </div>
      )}
    </div>
  )
}
