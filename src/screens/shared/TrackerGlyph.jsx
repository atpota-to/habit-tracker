// A tracker's glyph, drawn from the shared Icons set: the one every screen
// leads a tracker with (spec §5), so Run wears the same run glyph on Home,
// the check-in card, the summary, the board, its page, the log sheet,
// check-in setup and the groups. utils/trackerGlyph.js#glyphNameFor picks it
// (its emoji, a word in its name, how it is logged, what it is).
//
//   <RowIcon color={colorIdOf(t)} icon={<TrackerGlyph tracker={t} />} />
//   <TrackerGlyph tracker={t} kind="rating" size={22} />   a check-in card passes its kind
//   <TrackerGlyph tracker={draftAsTracker(draft)} />        a draft, as it would save (New tracker's preview, an idea)
//   <TrackerGlyph name="book" />                            a name already worked out (a model's `glyph`)
//
// Decorative (Icons are aria-hidden): the row or heading beside it carries
// the tracker's name. Lives in screens/ rather than ui/ because it reads a
// tracker record; ui/ primitives take only presentational props.
import { Icons } from '../../ui'
import { FALLBACK_GLYPH, glyphNameFor } from '../../utils/trackerGlyph.js'

export function TrackerGlyph({ tracker = null, kind, name, size = 20 }) {
  const Glyph = Icons[name || glyphNameFor(tracker, { kind })] || Icons[FALLBACK_GLYPH]
  return <Glyph size={size} />
}

export default TrackerGlyph
