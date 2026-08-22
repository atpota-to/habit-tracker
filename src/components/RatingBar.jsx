import Comb from './grain/Comb.jsx'
import ScrubRow from './grain/ScrubRow.jsx'
import { logNumber } from '../state/trackerStore.js'
import { haptic } from '../utils/haptics.js'
import { toStored, fromStored } from '../utils/scale.js'
import { todayValueScaled } from '../utils/metrics.js'

const round3 = (n) => Math.round(n * 1000) / 1000

// Rating entry control — the COMB. Teeth the full width of the row that rise
// under your thumb: never stars, never a row of faces, never a range input.
// The chosen integer SETS today's bounded value and is stored as a scaled int
// at the tracker scale (rating scale is normally 0). Bounds come from the
// tracker's `rating` config.
//
// A range too wide for teeth falls back to SCRUB (the number mechanic), not a
// slider.
export default function RatingBar({ tracker, entries, note, onLogged }) {
  const v = tracker.value || {}
  const scale = v.scale || 0
  const r = v.rating || {}
  const min = Number.isFinite(r.min) ? r.min : 1
  const max = Number.isFinite(r.max) ? r.max : 5
  const labels = Array.isArray(r.labels) ? r.labels : []
  const today = todayValueScaled(entries)
  const currentReal = today != null ? round3(fromStored(today, scale)) : null

  const pick = async (n) => {
    haptic('light')
    const res = await logNumber(tracker, toStored(n, scale), { note: note || undefined })
    if (res?.ok !== false) onLogged?.()
  }

  const label = v.name || 'Rating'

  // Too many steps for a comb → scrub the row instead (log on release).
  if (max - min > 10) {
    const minScaled = toStored(min, scale)
    const maxScaled = toStored(max, scale)
    return (
      <ScrubRow
        label={label}
        value={today != null ? today : minScaled}
        min={minScaled}
        max={maxScaled}
        step={toStored(1, scale) || 1}
        format={(x) => String(round3(fromStored(x, scale)))}
        parse={(s) => {
          const n = Number(String(s).replace(/[^0-9.eE+-]/g, ''))
          return Number.isFinite(n) ? toStored(n, scale) : null
        }}
        onCommit={(x) => pick(round3(fromStored(x, scale)))}
        ariaLabel="Rating"
      />
    )
  }

  // words[i] is the word shown beside value i (and read out as aria-valuetext).
  const words = []
  for (let n = min; n <= max; n++) words[n] = labels[n - min] || ''

  return (
    <Comb
      label={label}
      teeth={max}
      min={min}
      value={currentReal != null ? currentReal : 0}
      words={words}
      placeholder="Rate"
      onCommit={pick}
      ariaLabel="Rating"
    />
  )
}
