import Words from './mt/Words.jsx'
import Scrub from './mt/Scrub.jsx'
import { logNumber } from '../state/trackerStore.js'
import { haptic } from '../utils/haptics.js'
import { toStored, fromStored } from '../utils/scale.js'
import { todayValueScaled } from '../utils/metrics.js'

const round3 = (n) => Math.round(n * 1000) / 1000

/**
 * The rating's mechanic — WORDS (MULTITRACK §J: ratings are words or a step
 * drag; there is no comb, no stars and no range input). One word per level,
 * the chosen one underlined in ink; a level with no word of its own prints its
 * figure.
 *
 * A range too wide to read as words (more than ten steps) falls back to the
 * SCRUB, the same drag the measure method uses — never a slider.
 */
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

  if (max - min > 10) {
    const minScaled = toStored(min, scale)
    const maxScaled = toStored(max, scale)
    return (
      <Scrub
        value={today != null ? today : minScaled}
        min={minScaled}
        max={maxScaled}
        step={toStored(1, scale) || 1}
        tape={tracker}
        format={(x) => String(round3(fromStored(x, scale)))}
        parse={(s) => {
          const n = Number(String(s).replace(/[^0-9.eE+-]/g, ''))
          return Number.isFinite(n) ? toStored(n, scale) : null
        }}
        onCommit={(x) => pick(round3(fromStored(x, scale)))}
        hint={today == null ? `rate — drag or type · ${min} to ${max}` : 'today'}
        ariaLabel={`${label}, today's rating`}
      />
    )
  }

  const options = []
  for (let n = min; n <= max; n++) options.push({ id: String(n), label: labels[n - min] || String(n) })

  return (
    <Words
      value={currentReal != null ? String(currentReal) : null}
      onChange={(id) => pick(Number(id))}
      options={options}
      ariaLabel={`${label}, today's rating`}
    />
  )
}
