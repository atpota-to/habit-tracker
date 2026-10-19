// A tracker's icon (utils/trackerPage.js#glyphFor: its emoji's match, a word
// in its name, else what kind of tracker it is), drawn from the shared Icons
// set. Decorative: the row or heading beside it carries the name.
import { Icons } from '../../ui'
import { glyphFor } from '../../utils/trackerPage.js'
import { labelOf } from '../../utils/labels.js'

export function TrackerGlyph({ tracker, size = 20 }) {
  const Glyph = Icons[glyphFor(tracker)] || Icons.amount
  return <Glyph size={size} />
}

/** The label id a tracker paints with ('grey' when it has none). */
export const colorOf = (tracker) => labelOf(tracker) || 'grey'

export default TrackerGlyph
