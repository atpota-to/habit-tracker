import s from './WeekdayBars.module.css'

/**
 * WeekdayBars: the seven days of the week against each other (D-50, P25;
 * no artboard: spec §6 "Trends and Insights"). Each bar carries its own
 * figure, so nothing is read off an axis; the day or two that lead are
 * drawn in the label's mark, the rest a step quieter.
 *
 * - `days`: Monday first, `{ letter, name, value, text, best }`. `value` is
 *   the number the bar draws (0 for none), `text` its figure ('' for none).
 * - `max`: the tallest value (the bars are drawn against it).
 * - `label`: the text alternative, every day with its figure.
 * - `height`: the bars' box, 96. `drawKey`: the bars rise once, and again
 *   when it changes; never under reduced motion.
 */
export default function WeekdayBars({ days = [], max, label, height = 96, drawKey = '', className }) {
  const top = Math.max(max ?? 0, ...days.map((d) => d.value || 0), 1e-9)
  return (
    <div className={[s.root, className].filter(Boolean).join(' ')} role="img" aria-label={label} style={{ '--h': `${height}px` }}>
      <div className={s.cols} aria-hidden="true" key={drawKey}>
        {days.map((d, i) => (
          <span key={i} className={s.col} data-best={d.best || undefined}>
            <span className={s.track}>
              <span className={s.value}>{d.text}</span>
              <span className={s.bar} data-empty={!(d.value > 0) || undefined} style={{ '--share': Math.max(0, Math.min(1, d.value / top)), '--i': i }} />
            </span>
            <span className={s.letter}>{d.letter}</span>
          </span>
        ))}
      </div>
    </div>
  )
}
