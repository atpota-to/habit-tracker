// A challenge's icon (D12, D13): a trophy for a race, the counted tracker's
// own glyph for a streak (utils/groups.js#challengeGlyph). Decorative: the
// row or heading beside it carries the name.
import { Icons } from '../../ui'
import { glyphFor } from '../../utils/trackerPage.js'
import { challengeGlyph } from '../../utils/groups.js'

export default function ChallengeIcon({ challenge, tracker = null, size = 20 }) {
  const name = challengeGlyph(challenge?.value, tracker ? glyphFor(tracker) : null)
  const Glyph = Icons[name] || Icons.trophy
  return <Glyph size={size} />
}
