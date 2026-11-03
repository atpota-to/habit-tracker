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
 * - Semantics: with `label`, a role="progressbar" with aria-valuenow and
 *   `valueText` ("14.1 of 20 km"). Without a label it is decorative
 *   (aria-hidden), for when the same figures are printed beside it.
 */
export default function ProgressBar({ value = 0, max = 1, tone = 'label', size = 'md', label, valueText, className }) {
  const pct = max > 0 ? Math.max(0, Math.min(100, (value / max) * 100)) : 0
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
  return (
    <span className={[s.root, className].filter(Boolean).join(' ')} data-tone={tone} data-size={size} {...a11y}>
      <span className={s.fill} style={{ width: `${pct}%` }} />
    </span>
  )
}
