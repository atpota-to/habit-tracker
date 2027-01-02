// A challenge's icon (D12, D13, DD1, D3; an emoji since D-37): the trophy
// for a race, the counted tracker's own emoji for a streak, or for one
// everyone reaches together (D-81 §14), which nobody wins
// (utils/groups.js#challengeEmoji), drawn by the one TrackerGlyph so a
// streak's mark is the tracker's everywhere. Pass `tracker`, the one you
// count it with, wherever you have one; without it (you haven't joined, or
// it is still a draft) a streak wears the emoji its own setup makes
// (utils/trackerGlyph.js#challengeAsTracker, what joining it by clone
// writes), so every caller gives the same streak the same emoji
// (scripts/check-glyphs.mjs checks the rule and that every caller passes one).
// Decorative: the row or heading beside it carries the name.
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { challengeAsTracker, emojiFor } from '../../utils/trackerGlyph.js'
import { challengeEmoji } from '../../utils/groups.js'

export default function ChallengeIcon({ challenge, tracker = null, size = 20 }) {
  const v = challenge?.value
  const counted = tracker || challengeAsTracker(v)
  return <TrackerGlyph emoji={challengeEmoji(v, counted ? emojiFor(counted) : null)} size={size} />
}
