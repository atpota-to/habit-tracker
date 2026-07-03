import { Minus, Plus } from 'lucide-react'
import { stepCounter } from '../state/trackerStore.js'
import { toStored, fromStored } from '../utils/scale.js'
import { formatNum } from '../utils/format.js'
import { todayValueScaled } from '../utils/metrics.js'

// Counter footer control — − / count / +. Increments run through the store's
// SERIALIZED stepCounter (R-offline): rapid taps accumulate against the prior
// tap's running value, never a post-await snapshot, so no increment is lost and
// the single coalesced outbox op carries the summed total. `step` is a real
// count on the tracker record (usually scale 0); we scale it to the stored delta.
export default function CounterBar({ tracker, entries, note, onLogged }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const unit = v.unit
  const step = Number(v.entry?.step) > 0 ? Number(v.entry.step) : 1
  const delta = toStored(step, scale)
  const today = todayValueScaled(entries) || 0
  const display = fromStored(today, scale)

  const bump = async (d) => {
    const res = await stepCounter(tracker, d, { note: note || undefined })
    if (res?.ok !== false) onLogged?.()
  }

  return (
    <div className="counter-bar grow">
      <button className="btn btn-lg counter-step" onClick={() => bump(-delta)} disabled={today <= 0} aria-label={`Subtract ${step}`}>
        <Minus size={20} />
      </button>
      <div className="counter-readout tnum">
        <span className="counter-num">{formatNum(display)}</span>
        {unit ? <span className="counter-unit">{unit}</span> : null}
      </div>
      <button className="btn btn-lg btn-primary counter-step" onClick={() => bump(delta)} aria-label={`Add ${step}`}>
        <Plus size={20} />
      </button>
    </div>
  )
}
