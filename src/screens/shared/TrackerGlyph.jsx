// A tracker's mark: its emoji (D-37), the one every screen leads a tracker
// with (spec §5), so Guitar wears 🎸 on Home, the check-in card, the
// summary, the board, its page, the log sheet, check-in setup and the
// groups. utils/trackerGlyph.js#emojiFor picks it: the tracker's own, else
// the one its kind stands in as (a word in its name, a workout's sport, how
// it is logged, what it is).
//
//   <RowIcon color={colorIdOf(t)} icon={<TrackerGlyph tracker={t} />} />
//   <TrackerGlyph tracker={t} kind="rating" size={22} />   a check-in card passes its kind
//   <TrackerGlyph tracker={draftAsTracker(draft)} />        a draft, as it would save (New tracker's preview, an idea)
//   <TrackerGlyph emoji="📚" />                             an emoji already worked out (a model's `emoji`)
//   <TrackerGlyph tracker={…} changes />                    one that can change where it is (New tracker's preview, D-72)
//
// Decorative (the Emoji primitive is aria-hidden): the row or heading
// beside it carries the tracker's name. Lives in screens/ rather than ui/
// because it reads a tracker record; ui/ primitives take only
// presentational props. `size` is the size a line icon had there; the emoji
// is drawn a touch larger, as a picture needs.
import { Emoji } from '../../ui'
import { emojiFor } from '../../utils/trackerGlyph.js'

export function TrackerGlyph({ tracker = null, kind, emoji, size = 20, changes }) {
  return <Emoji size={Math.round(size * 1.1)} changes={changes}>{emoji || emojiFor(tracker, { kind })}</Emoji>
}

export default TrackerGlyph
