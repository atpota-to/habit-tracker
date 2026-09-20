// The two `preferences.uiStyle` ids, PRESERVED (docs/multitrack.md §L) because
// they are in the lexicon enum and a stored preference must still read back.
//
// A "style" once picked an aesthetic identity — a shape language and a type
// face — that `public/theme.css` realized off `[data-ui-style]`. Multitrack is
// the only style: paper, ink, hairlines, square corners, one type family. The
// attribute is still written to the root for the enum's sake (§A.6) and NO
// stylesheet keys off it; there is no picker for it any more. Do not delete an
// id, and do not re-add a rule that reads the attribute.
export const UI_STYLES = [
  { id: 'default', label: 'Multitrack' },
  { id: 'anisota', label: 'Anisota' },
]

export const DEFAULT_UI_STYLE = 'default'
export const UI_STYLE_IDS = UI_STYLES.map((s) => s.id)
