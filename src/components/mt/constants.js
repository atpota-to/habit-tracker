// MULTITRACK mechanic constants — docs/multitrack.md §D, normative.
//
// Import these; never inline a magic number in a mechanic. Every value here
// was found by building docs/grain-rig.html and using it one-handed on a
// phone: the mechanics changed their skin in Multitrack, not their feel, so
// the numbers carry over unchanged from the retired GRAIN library.
//
// What did NOT carry over: UNIT / TAP_MIN (the 28px unit is retired — sizes
// live in public/theme.css as --row / --row-l / --line / --lane), COMB_TEETH
// (there is no rating comb; a rating is words or a step drag) and
// STRATA_DEFAULT_PERIODS (there is no Strata; you rewind by dragging the
// ruler).

// SCRUB
export const INTENT_PX = 4 //   horizontal movement before a drag is a drag —
//                              below this a tap must NEVER set a value
export const FINE_1_PX = 44 //  vertical distance away from the row → ×1/4
export const FINE_2_PX = 110 // → ×1/12
export const FINE_1 = 0.25
export const FINE_2 = 1 / 12
export const FLOAT_EDGE_PX = 46 // clamp for a floating readout, both edges

// The fine-mode multiplier suffix, shown beside the figure while dragging
// away from the row.
export const FINE_LABEL = {
  [FINE_1]: '×¼',
  [FINE_2]: '×⅟₁₂',
}

// TAP TEMPO
export const TAP_SETTLE_MS = 2000 // onSettle fires this long after the last tap —
//                                   that is when the caller writes
export const TAP_GAP_DIVISOR = 45 // a gap's drawn width = clamp(gapMs / 45, 4, 46)
export const TAP_GAP_MIN = 4
export const TAP_GAP_MAX = 46
export const TAP_SLOWED_RATIO = 1.6 // last gap > first × this ⇒ the reps got harder

// HOLD (press-and-hold to start a clock)
export const HOLD_MS = 330
export const NOMINAL_MS = 45 * 60 * 1000 // the nominal session a live fill is drawn against

// SHEET — drag-to-dismiss thresholds
export const DISMISS_OFFSET = 120
export const DISMISS_VELOCITY = 700

// HAPTICS — the intent name passed to utils/haptics.js#haptic()
export const HAPTIC = {
  dragStart: 'light', //  10ms — the drag was recognised (past INTENT_PX)
  step: 'select', //       4ms — every step crossing
  commit: 'medium', //    14ms — release / value written
  tap: 'light', //         9ms — a tap-tempo rep
  clockStart: 'heavy', // 20ms — the hold succeeded
  clockStop: 'medium',
  jot: 'medium', //       a line committed
  pick: 'select', //      a word picked, a tab switched, a swatch chosen
}

// Motion is CSS ONLY (§A.5): --ease-out and the --dur-* ladder in
// public/theme.css, plus the single `mt-fade` keyframe in 00-base.css. There
// is no animation library in the tree, so no JS mirror of the curve or the
// durations is needed — anything that wants to time with a transition reads
// the token from the stylesheet it is written in.

// The one breakpoint. It must agree with hooks/useIsMobile.js
// (`max-width: 999px`), because sheetRoutes.classifyLocation uses the same
// line to decide sheet-vs-page routing.
export const DESKTOP_PX = 1000
