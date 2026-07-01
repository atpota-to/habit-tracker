import KindIcon from './KindIcon.jsx'
import { isEmojiGlyph } from '../constants/emojis.js'

// Renders a tracker's chosen emoji glyph, falling back to the per-kind lucide
// icon when no emoji is set. `icon` is the tracker record's `icon` field.
// Used anywhere a tracker is represented (cards, detail hero, feed, quick-log).
export default function TrackerGlyph({ icon, kind, size = 19 }) {
  if (isEmojiGlyph(icon)) {
    return (
      <span className="glyph-emoji" style={{ fontSize: Math.round(size * 0.92) }} aria-hidden="true">
        {icon}
      </span>
    )
  }
  return <KindIcon kind={kind} size={size} />
}
