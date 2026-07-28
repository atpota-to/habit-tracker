import { UNIT } from '../grain/constants.js'

// CHART HEIGHT IS A UNIT COUNT, AND ONLY THESE UNIT COUNTS EXIST.
//
// docs/grain.md §B rule 5 sets `--chart-h` to 4u (112px) and rule 6 says nothing
// between the sanctioned units exists. A pixel default of 200 snapped to
// `round(200 / 28) = 7u`, so every dashboard chart measured 196px — a 30-bar wall
// of ink with no baseline, on a grid nothing else in the app sits on.
//
// So a caller's pixel intent is honoured only as far as the nearest SANCTIONED
// size: 2u for a strip, 4u for the ordinary chart block, 8u for a chart the
// caller has deliberately doubled. Nothing in between is reachable.
export const CHART_UNIT_STEPS = [2, 4, 8]
export const CHART_UNITS_DEFAULT = 4

/** chartUnits(height) — pixels (or nothing) → one of CHART_UNIT_STEPS. */
export function chartUnits(height) {
  const px = Number(height)
  if (!(px > 0)) return CHART_UNITS_DEFAULT
  const wanted = px / UNIT
  return CHART_UNIT_STEPS.reduce((best, u) =>
    Math.abs(u - wanted) < Math.abs(best - wanted) ? u : best
  )
}
