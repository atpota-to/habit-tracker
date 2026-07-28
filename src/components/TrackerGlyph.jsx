import Glyph from './grain/Glyph.jsx'
import SubstrateIcon from './SubstrateIcon.jsx'
import { isEmojiGlyph } from '../constants/emojis.js'

// A tracker's glyph, in GRAIN: the emoji (or its substrate icon) inside a square
// hairline box — `.g-glyph`. No per-substrate colour, no tinted fill, no orb.
// `icon` is the tracker record's `icon` field; `substrate` selects the fallback
// glyph and `kind` is a tolerant alias for callers still mid-sweep.
//
// `size` is the box edge. The box never drops under 20px (a hairline square
// smaller than that can't hold a glyph) and never exceeds the 28px unit.
export default function TrackerGlyph({ icon, substrate, kind, size = 19 }) {
  const box = Math.min(28, Math.max(20, Math.round(size) + 8))
  if (isEmojiGlyph(icon)) return <Glyph icon={icon} size={box} />
  return <Glyph icon={<SubstrateIcon substrate={substrate ?? kind} size={Math.round(box * 0.6)} />} size={box} />
}
