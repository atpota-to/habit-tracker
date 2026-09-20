import Tapper from './mt/Tapper.jsx'
import { stepCounter, logNumber } from '../state/trackerStore.js'
import { toStored, fromStored } from '../utils/scale.js'
import { todayValueScaled } from '../utils/metrics.js'
import { paceFor } from '../utils/timeline.js'

/**
 * The counter's mechanic — TAP TEMPO (MULTITRACK §D). The row IS the counter:
 * tap it once per rep and the count draws as the same 3×14px ticks the lane
 * draws, with ghost ticks up to the goal. There is no stepper and no +/−.
 *
 * The reading at the right is the typed path (§D): tap it and type the total
 * — a miscount is corrected without clearing the day, and that one write is a
 * plain `logNumber` of the day's figure.
 *
 * Every write still runs through the store's SERIALIZED `stepCounter`: rapid
 * taps accumulate against the prior tap's running value, never a post-await
 * snapshot, so no increment is lost and the single coalesced outbox op carries
 * the summed total. `step` is a real count on the tracker record (usually
 * scale 0); we scale it to the stored delta.
 */
export default function CounterBar({ tracker, entries, note, onLogged }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const step = Number(v.entry?.step) > 0 ? Number(v.entry.step) : 1
  const delta = toStored(step, scale)
  const today = todayValueScaled(entries) || 0
  const display = fromStored(today, scale)
  const pace = paceFor(tracker)

  const tap = async () => {
    const res = await stepCounter(tracker, delta, { note: note || undefined })
    if (res?.ok !== false) onLogged?.()
  }

  return (
    <Tapper
      count={display}
      goal={pace ? Math.round(pace) : undefined}
      unit={v.unit}
      label={v.name || 'Count'}
      onTap={tap}
      onTotal={async (n) => {
        const res = await logNumber(tracker, toStored(n, scale), { note: note || undefined })
        if (res?.ok !== false) onLogged?.()
      }}
      ariaLabel={`${v.name || 'Count'}, tap once per ${v.unit || 'count'}`}
    />
  )
}
