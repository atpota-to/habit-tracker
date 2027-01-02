// What everyone in a challenge has added up toward the target they reach
// together (D-81 §14), on a card: "3,412 km so far" over its bar, which has a
// mark where an even pace stands. `shared` is hooks/useSharedTotal's. While it
// is being read a skeleton holds its place; one that isn't known, and a
// challenge with no such target, draw nothing (its page says why).
// `tone`: 'tint' on the challenge's tint, 'label' on a white card.
import { ProgressBar, Skeleton } from '../../ui'
import { phaseOf } from '../../utils/groups.js'
import { sharedMark, sharedSoFar } from '../../utils/challengeView.js'
import s from './SharedTotal.module.css'

export default function SharedTotal({ shared, value: v, color, now, tone = 'tint', className }) {
  if (!shared || (!shared.figure && !shared.loading)) return null
  const { figure } = shared
  const phase = phaseOf(v, now)
  return (
    <div className={[s.shared, className].filter(Boolean).join(' ')} data-label={color} data-tone={tone}>
      {figure ? <p className={s.words}>{sharedSoFar(figure, phase)}</p> : <Skeleton width={120} height={14} className={s.waiting} />}
      <ProgressBar value={figure?.value || 0} max={figure?.max || 1} mark={sharedMark(v, figure, phase, now)} size="sm" tone={tone} />
    </div>
  )
}
