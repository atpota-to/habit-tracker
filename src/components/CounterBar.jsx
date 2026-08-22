import { useRef } from 'react'
import TapCounter from './grain/TapCounter.jsx'
import { stepCounter } from '../state/trackerStore.js'
import { toStored, fromStored } from '../utils/scale.js'
import { todayValueScaled } from '../utils/metrics.js'

// Counter entry control — TAP TEMPO. The row IS the counter: tap it once per
// rep at the speed the reps happen and the inter-tap gaps are kept and drawn as
// the dot strip. No +/− stepper.
//
// Every write still runs through the store's SERIALIZED stepCounter
// (R-offline): rapid taps accumulate against the prior tap's running value,
// never a post-await snapshot, so no increment is lost and the single coalesced
// outbox op carries the summed total. `step` is a real count on the tracker
// record (usually scale 0); we scale it to the stored delta.
//
// The typed fallback ("Type total") names an ABSOLUTE total; we turn it into the
// delta that gets there, so a lower number steps down — which is what the old
// − button did, through the same serialized path.
export default function CounterBar({ tracker, entries, note, onLogged }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const unit = v.unit
  const step = Number(v.entry?.step) > 0 ? Number(v.entry.step) : 1
  const delta = toStored(step, scale)
  const today = todayValueScaled(entries) || 0
  const display = fromStored(today, scale)

  // A pointer/keyboard tap on the tap row is a +1 step; anything else reaching
  // onTap came from the typed total. Captured on the way DOWN so it is set
  // before TapCounter's own handler runs.
  const physical = useRef(false)

  const bump = async (d) => {
    if (!d) return
    const res = await stepCounter(tracker, d, { note: note || undefined })
    if (res?.ok !== false) onLogged?.()
  }

  const onTap = (n) => {
    if (physical.current) {
      physical.current = false
      bump(delta)
      return
    }
    const target = toStored(Number(n) || 0, scale)
    bump(target - today)
  }

  const label = unit ? `${v.name || 'Count'} · ${unit}` : v.name || 'Count'

  return (
    <div
      style={{ display: 'contents' }}
      onPointerDownCapture={(e) => {
        if (e.target?.closest?.('.g-tapper')) physical.current = true
      }}
      onKeyDownCapture={(e) => {
        if ((e.key === ' ' || e.key === 'Enter') && e.target?.classList?.contains?.('g-tapper')) physical.current = true
      }}
    >
      <TapCounter
        label={label}
        count={display}
        onTap={onTap}
        onSettle={() => {
          physical.current = false
        }}
        placeholder="Tap to count"
        ariaLabel={`${v.name || 'Count'}, tap to count`}
      />
    </div>
  )
}
