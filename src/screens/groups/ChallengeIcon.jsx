// A challenge's icon (D12, D13, DD1, D3): a trophy for a race, the counted
// tracker's own glyph for a streak (utils/groups.js#challengeGlyph), drawn by
// the one TrackerGlyph so a streak's glyph is the tracker's everywhere. Pass
// `tracker`, the one you count it with, wherever you have one; without it (you
// haven't joined, or it is still a draft) a streak wears the glyph its own
// setup makes (utils/trackerGlyph.js#challengeAsTracker, what joining it by
// clone writes), so every caller gives the same streak the same glyph
// (scripts/check-glyphs.mjs checks the rule and that every caller passes one).
// Decorative: the row or heading beside it carries the name.
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { challengeAsTracker, glyphNameFor } from '../../utils/trackerGlyph.js'
import { challengeGlyph } from '../../utils/groups.js'

export default function ChallengeIcon({ challenge, tracker = null, size = 20 }) {
  const v = challenge?.value
  const counted = tracker || challengeAsTracker(v)
  return <TrackerGlyph name={challengeGlyph(v, counted ? glyphNameFor(counted) : null)} size={size} />
}
