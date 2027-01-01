// useChartModels(now): what each chart on a board says and draws
// (utils/dashboard.js#widgetTile), worked out once. The board asks for it
// twice, for the widths on a phone and for the tile, and at every redraw.
//
// Kept while the chart, its tracker, its entries, the minute and the reader
// (useReader: their units, whose pins, their locale) are the ones it was
// worked out from. Nothing in the store is edited in place, so the same
// object is the same chart.
import { useCallback, useRef } from 'react'
import { widgetTile } from '../utils/dashboard.js'
import { useReader } from './useReader.js'

/** → (widget, tracker, entries) => the model */
export function useChartModels(now) {
  const reader = useReader()
  const kept = useRef(null)
  if (!kept.current) kept.current = new WeakMap() // widget → { from, model }
  return useCallback(
    (widget, tracker, entries) => {
      const from = [tracker, entries, now, reader]
      const had = kept.current.get(widget)
      if (had && from.every((x, i) => x === had.from[i])) return had.model
      const model = widgetTile(widget, tracker, entries, now)
      kept.current.set(widget, { from, model })
      return model
    },
    [now, reader],
  )
}

export default useChartModels
