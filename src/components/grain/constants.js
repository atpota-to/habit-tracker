// GRAIN mechanic constants — docs/grain.md §D.2, normative.
//
// Import these; never inline a magic number in a mechanic. Every value here was
// found by building docs/grain-rig.html and using it one-handed on a phone.

export const UNIT = 28
export const TAP_MIN = 44

// SCRUB
export const INTENT_PX = 4        // horizontal movement before a drag is a drag —
                                  // below this a tap must NEVER set a value
export const FINE_1_PX = 44       // vertical distance away from the row → ×1/4
export const FINE_2_PX = 110      // → ×1/12
export const FINE_1 = 0.25
export const FINE_2 = 1 / 12
export const FLOAT_EDGE_PX = 46   // clamp for the bubble's left, both edges

// COMB
export const COMB_TEETH = 10

// TAP TEMPO
export const TAP_SETTLE_MS = 2000
export const TAP_GAP_DIVISOR = 45 // dot marginLeft = clamp(gapMs / 45, 4, 46)
export const TAP_GAP_MIN = 4
export const TAP_GAP_MAX = 46
export const TAP_SLOWED_RATIO = 1.6 // last gap > first * this ⇒ "you slowed down"

// RUNNING BAND
export const HOLD_MS = 330
export const NOMINAL_MS = 45 * 60 * 1000

// STRATA
export const STRATA_DEFAULT_PERIODS = 7

// SHEET
export const DISMISS_OFFSET = 120
export const DISMISS_VELOCITY = 700

// HAPTICS — the intent name passed to utils/haptics.js#haptic()
export const HAPTIC = {
  dragStart: 'light',   //  10ms — the drag was recognised (past INTENT_PX)
  step: 'select',       //   4ms — every step crossing
  commit: 'medium',     //  14ms — release / value written
  tap: 'light',         //   9ms — a tap-tempo rep
  clockStart: 'heavy',  //  20ms — the hold succeeded
  clockStop: 'medium',
  jot: 'medium',        //  a line committed
  pick: 'select',       //  strata day change, chip pick, tab switch
}

// The fine-mode multiplier suffix shown inside `.g-float i`.
export const FINE_LABEL = {
  [FINE_1]: '×¼',
  [FINE_2]: '×⅟₁₂',
}

// Motion — mirrors --ease-out / --dur-sheet in public/theme.css. Framer cannot
// read CSS custom properties, so the sheet's curve lives here too.
export const EASE_OUT = [0.22, 1, 0.36, 1]
export const DUR_SHEET = 0.3
