import s from './HBar.module.css'

/**
 * HBar: a distribution in horizontal bars, in the tracker's own colour.
 *
 * - layout "stacked" (default): one bar split into segments, darkest first
 *   (D5 "Reading": fiction, non-fiction, articles). Segments take the
 *   label's mark, mid and soft shades in turn, with a 2px gap between them.
 *   The text alternative lists each share ("Fiction 58%, ...").
 * - layout "rows": one row per category with its name, a bar and its value
 *   as text (a choice distribution, time by category). The words are real
 *   text; the bars are decorative.
 * - `segments`: [{ label, value, display? }]: `value` is a plain number,
 *   `display` the formatted value for rows ("2h 25m"); shares are computed
 *   against `total` (default: the sum) or, for rows, against the largest.
 * - `tone`: "tint" on a tile (the default) or "surface" on a page or panel.
 */
export default function HBar({ segments = [], layout = 'stacked', total, tone = 'tint', label, className }) {
  const sum = total ?? segments.reduce((a, x) => a + (x.value || 0), 0)
  const share = (v) => (sum > 0 ? Math.round((v / sum) * 100) : 0)

  if (layout === 'rows') {
    const top = Math.max(1e-9, ...segments.map((x) => x.value || 0))
    return (
      <ul role="list" className={[s.rows, className].filter(Boolean).join(' ')} data-tone={tone} aria-label={label}>
        {segments.map((x, i) => (
          <li key={x.label ?? i} className={s.row}>
            <span className={s.rowLabel}>{x.label}</span>
            <span className={s.track} aria-hidden="true">
              <span className={s.fill} style={{ width: x.value > 0 ? `max(4px, ${(x.value / top) * 100}%)` : 0 }} />
            </span>
            <span className={s.rowValue}>{x.display ?? x.value}</span>
          </li>
        ))}
      </ul>
    )
  }

  // Parts of the whole, in hundredths: a row whose flex-grow adds up to less
  // than 1 fills only that much of its width.
  const whole = segments.reduce((a, x) => a + Math.max(0, x.value || 0), 0) || 1
  const alt = label || segments.map((x) => `${x.label} ${share(x.value)}%`).join(', ')
  return (
    <span
      className={[s.stack, className].filter(Boolean).join(' ')}
      data-tone={tone}
      role="img"
      aria-label={alt}
    >
      {segments.map((x, i) => (
        <span
          key={x.label ?? i}
          className={s.seg}
          data-shade={i % 3}
          style={{ flexGrow: (Math.max(0, x.value || 0) / whole) * 100 }}
        />
      ))}
    </span>
  )
}
