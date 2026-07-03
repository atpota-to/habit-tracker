import { motion } from 'motion/react'
import { logNumber } from '../state/trackerStore.js'
import { haptic } from '../utils/haptics.js'
import { toStored, fromStored } from '../utils/scale.js'
import { todayValueScaled } from '../utils/metrics.js'

// Rating footer control — a row of tappable faces (min..max) that SET today's
// bounded value, or a slider when the range is too wide for discrete faces. The
// chosen integer is stored as a scaled int at the tracker scale (rating scale is
// normally 0). Reads its bounds from the tracker's `rating` config.
export default function RatingBar({ tracker, entries, note, onLogged }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const r = v.rating || {}
  const min = Number.isFinite(r.min) ? r.min : 1
  const max = Number.isFinite(r.max) ? r.max : 5
  const labels = Array.isArray(r.labels) ? r.labels : []
  const today = todayValueScaled(entries)
  const currentReal = today != null ? fromStored(today, scale) : null

  const pick = async (n) => {
    haptic('light')
    const res = await logNumber(tracker, toStored(n, scale), { note: note || undefined })
    if (res?.ok !== false) onLogged?.()
  }

  // Too many steps for a tap row → fall back to a slider (log on release).
  if (max - min > 10) {
    const val = currentReal != null ? currentReal : min
    return (
      <div className="rating-slider grow">
        <input
          className="log-range"
          type="range"
          min={min}
          max={max}
          step={1}
          defaultValue={val}
          onChange={(e) => pick(Number(e.target.value))}
          aria-label="Rating"
        />
        <div className="log-slider-readout tnum">{currentReal != null ? currentReal : '—'}</div>
      </div>
    )
  }

  const faces = []
  for (let n = min; n <= max; n++) faces.push(n)
  return (
    <div className="rating-bar grow" role="radiogroup" aria-label="Rating">
      {faces.map((n) => (
        <motion.button
          key={n}
          type="button"
          className={`rating-face${currentReal === n ? ' active' : ''}`}
          onClick={() => pick(n)}
          role="radio"
          aria-checked={currentReal === n}
          title={labels[n - min] || String(n)}
          whileTap={{ scale: 0.85 }}
          animate={{ scale: currentReal === n ? 1.12 : 1 }}
          transition={{ type: 'spring', stiffness: 500, damping: 18 }}
        >
          {n}
        </motion.button>
      ))}
    </div>
  )
}
