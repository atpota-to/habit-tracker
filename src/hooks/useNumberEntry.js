import { useCallback, useEffect, useRef, useState } from 'react'
import { logNumber, applyPreset } from '../state/trackerStore.js'
import { fromStored } from '../utils/scale.js'
import { pickerBounds, typedStored, nextCeiling, numberWrite, fmtShort } from '../utils/readings.js'

const round3 = (n) => Math.round(n * 1000) / 1000

/**
 * useNumberEntry(tracker, entries) → today's amount picker for a number
 * tracker, and the write behind it.
 *
 *   bounds          `readings.pickerBounds`: input, value, logged, min, max,
 *                   step, target (all scaled), or null when it takes no input
 *   format(x)       a scaled value as the picker prints it ("5.25")
 *   parse(text)     a typed figure → its EXACT scaled value, remembered so
 *                   the commit writes what was typed, not the snapped value
 *   commit(next, { note })  write today's figure: a summing reach goal ADDS
 *                   the difference to the day, anything else SETS it; a typed
 *                   figure past the span grows the span for next time
 *   logPreset(p, note)      a quick pick
 *   presetLabel(p)  "Easy", or "+5 km" for an unnamed add
 *
 * Salvaged from the legacy `components/NumberEntryBar.jsx` (the span rule,
 * the exact typed capture and the sum-goal write).
 *
 * @param {object} tracker @param {Array} entries
 */
export function useNumberEntry(tracker, entries) {
  const [ceiling, setCeiling] = useState(0)
  const typedRef = useRef(null)

  useEffect(() => {
    setCeiling(0)
    typedRef.current = null
  }, [tracker?.uri])

  const scale = tracker?.value?.scale || 0
  const unit = tracker?.value?.unit || ''
  const bounds = pickerBounds(tracker, entries, { ceiling })

  const format = useCallback((x) => String(round3(fromStored(x, scale))), [scale])

  const parse = useCallback(
    (text) => {
      const stored = typedStored(text, scale)
      typedRef.current = stored
      return stored
    },
    [scale],
  )

  const commit = useCallback(
    async (next, { note } = {}) => {
      const exact = typedRef.current
      typedRef.current = null
      const value = exact != null ? exact : next
      if (bounds) {
        const grown = nextCeiling(value, bounds.max)
        if (grown) setCeiling(grown)
      }
      const w = numberWrite(tracker, entries, value)
      return logNumber(tracker, w.value, { op: w.op, note: note || undefined })
    },
    [tracker, entries, bounds],
  )

  const logPreset = useCallback((p, note) => applyPreset(tracker, p, note || undefined), [tracker])

  const presetLabel = useCallback(
    (p) => {
      if (p.label) return p.label
      const num = fmtShort(fromStored(p.value || 0, scale), scale)
      return `${p.op === 'add' ? '+' : ''}${num}${unit ? ` ${unit}` : ''}`
    },
    [scale, unit],
  )

  return { bounds, format, parse, commit, logPreset, presetLabel, presets: tracker?.value?.presets || [] }
}

export default useNumberEntry
