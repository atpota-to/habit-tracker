import DashedOutline from '../DashedOutline.jsx'
import s from './MiniLine.module.css'

/**
 * MiniLine: a short run of ratings or scores as a line with dots, one column
 * per day (D2 card context, D5 and DD3 "Mood", DD2 side panel). The dashed
 * hollow point is today, still to come.
 *
 * - `values`: numbers, `null` for a day with no answer (the line breaks).
 * - `min` / `max`: the scale (a rating is 1 to 5).
 * - `pending`: draw today's dashed point (when today has no value).
 * - `baseline`: a dashed reference line at this value (the average).
 * - `tone`: "tint" (a tile), "solid" (a check-in card, white marks),
 *   "dark" (the check-in surface).
 * - Dots are HTML so they stay round at any width; the line is SVG with a
 *   non-scaling stroke.
 */
export default function MiniLine({
  values = [],
  labels,
  longLabels,
  todayIndex,
  min = 1,
  max = 5,
  pending = false,
  baseline,
  height = 64,
  tone = 'tint',
  label,
  format = (v) => String(v),
  className,
}) {
  const n = values.length
  const today = todayIndex ?? n - 1
  const pad = 12
  const x = (i) => ((i + 0.5) / n) * 100
  const y = (v) => {
    const t = max === min ? 0.5 : (v - min) / (max - min)
    return pad + (1 - Math.max(0, Math.min(1, t))) * (100 - 2 * pad)
  }

  // Break the line where a day has no value.
  const runs = []
  let run = []
  values.forEach((v, i) => {
    if (v == null) {
      if (run.length) runs.push(run)
      run = []
    } else run.push(`${x(i)},${y(v)}`)
  })
  if (run.length) runs.push(run)

  let last = -1
  values.forEach((v, i) => {
    if (v != null) last = i
  })
  const showPending = pending && (values[today] == null || today >= n)
  const pendingY = baseline != null ? y(baseline) : 50

  const alt =
    label ||
    values
      .map((v, i) => {
        const day = longLabels?.[i] ?? labels?.[i] ?? `Day ${i + 1}`
        if (v == null) return i === today && pending ? `${day} not yet` : `${day} nothing`
        return `${day} ${format(v)}`
      })
      .join(', ')

  return (
    <div
      className={[s.root, className].filter(Boolean).join(' ')}
      data-tone={tone}
      role="img"
      aria-label={alt}
      style={{ '--n': n, '--h': `${height}px` }}
    >
      <div className={s.plot} aria-hidden="true">
        <svg className={s.svg} viewBox="0 0 100 100" preserveAspectRatio="none" focusable="false">
          {baseline != null && (
            <line className={s.baseline} x1="0" x2="100" y1={pendingY} y2={pendingY} vectorEffect="non-scaling-stroke" />
          )}
          {runs.map((pts, i) =>
            pts.length > 1 ? (
              <polyline key={i} className={s.line} points={pts.join(' ')} vectorEffect="non-scaling-stroke" />
            ) : null,
          )}
        </svg>
        {values.map((v, i) =>
          v == null ? null : (
            <span
              key={i}
              className={s.dot}
              data-last={i === last || undefined}
              style={{ left: `${x(i)}%`, top: `${y(v)}%` }}
            />
          ),
        )}
        {showPending && (
          <span className={s.pending} style={{ left: `${x(today)}%`, top: `${pendingY}%` }}>
            <DashedOutline radius={7} />
          </span>
        )}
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
