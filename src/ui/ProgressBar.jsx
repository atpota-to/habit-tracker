import s from './ProgressBar.module.css'

/**
 * ProgressBar: a linear bar toward a goal (D6 hero, DD3 inspector, D16 level).
 *
 * - `value`, `max`: plain numbers; the fill is clamped to 0 to 100%.
 * - `tone`: "label" (the label's solid on its tint, on a page or panel),
 *   "ink" (ink on a neutral track, the level bar), "on-solid" (white on a
 *   label solid, such as a tracker's colour hero), "tint" (the label's mark
 *   on its soft track, for a bar on a Tile, whose background is the tint
 *   the "label" track would vanish into: a metric's target, P8.2).
 * - `size`: "md" (10px) or "sm" (8px).
 * - `mark`: a share of the bar (0 to 1) where a tick stands, reaching past
 *   the bar's edges: where the pace line toward a goal's date is today
 *   (D-30). Decorative: the words beside the bar say it.
 * - `partial`: an amount in the bar's own units that is under way and not
 *   yet counted, drawn as a lighter stretch after the fill (P10.4: what is
 *   read of the books in progress, toward a goal that counts finished ones).
 *   Never past the end; a small one still shows as a sliver. Decorative:
 *   the words beside the bar say it, and `aria-valuenow` stays `value`.
 * - Semantics: with `label`, a role="progressbar" with aria-valuenow and
 *   `valueText` ("14.1 of 20 km"). Without a label it is decorative
 *   (aria-hidden), for when the same figures are printed beside it.
 */
export default function ProgressBar({ value = 0, max = 1, tone = 'label', size = 'md', label, valueText, mark, partial, className }) {
  const pct = max > 0 ? Math.max(0, Math.min(100, (value / max) * 100)) : 0
  const more = max > 0 && Number.isFinite(partial) && partial > 0 ? Math.min(100 - pct, (partial / max) * 100) : 0
  const at = Number.isFinite(mark) ? Math.max(0, Math.min(100, mark * 100)) : null
  const a11y = label
    ? {
        role: 'progressbar',
        'aria-label': label,
        'aria-valuemin': 0,
        'aria-valuemax': max,
        'aria-valuenow': Math.min(value, max),
        'aria-valuetext': valueText,
      }
    : { 'aria-hidden': true }
  const bar = (
    <span className={[s.root, at == null ? className : null].filter(Boolean).join(' ')} data-tone={tone} data-size={size} {...a11y}>
      {more > 0 && <span className={s.partial} style={{ '--from': `${pct}%`, '--to': `${pct + more}%` }} />}
      <span className={s.fill} style={{ width: `${pct}%` }} />
    </span>
  )
  if (at == null) return bar
  // The tick sits outside the bar, whose track clips what it holds.
  return (
    <span className={[s.marked, className].filter(Boolean).join(' ')} data-tone={tone}>
      {bar}
      <span className={s.mark} style={{ left: `${at}%` }} aria-hidden="true" />
    </span>
  )
}
