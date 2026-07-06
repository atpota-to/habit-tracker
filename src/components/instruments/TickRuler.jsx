// The Observatory's signature gauge: a tick-marked ruler with a glowing
// accent bar and a target notch (docs/observatory.md). Shared by the home
// hero instrument, challenge progress, and anywhere a "reading vs target"
// wants the full-width treatment. Pure presentational — pass percentages.
const TICKS = Array.from({ length: 21 }, (_, i) => i)

export default function TickRuler({ percent = 0, target = null }) {
  const width = Math.max(0, Math.min(100, percent))
  const notch = target == null ? null : Math.max(0, Math.min(100, target))
  return (
    <div className="instr-ruler" aria-hidden="true">
      <div className="instr-ticks">
        {TICKS.map((i) => (
          <i key={i} />
        ))}
      </div>
      <div className="instr-ruler-bar" style={{ width: `${width}%` }} />
      {notch != null && <div className="instr-ruler-target" style={{ left: `${notch}%` }} />}
    </div>
  )
}
