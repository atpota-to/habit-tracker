/**
 * The pace line across a lane — MULTITRACK §B.5, §G (the number solo).
 *
 * A dashed rule at `y` (a 0..1 fraction of the lane height, 0 = top) saying
 * where a goal's per-day benchmark sits, with its figure at the right. It is
 * ink, not colour: a target is a mark, never a status.
 */
export function PaceLine({ y, label, goal = false }) {
  if (y == null || !Number.isFinite(Number(y))) return null
  const f = Math.max(0, Math.min(1, Number(y)))
  return (
    <div className={goal ? 'mt-goalline' : 'mt-paceline'} style={{ top: `${f * 100}%` }} aria-hidden="true">
      {label ? <span className="mt-mark-label">{label}</span> : null}
    </div>
  )
}

export default PaceLine
