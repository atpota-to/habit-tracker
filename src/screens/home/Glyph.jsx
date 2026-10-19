// A tracker's line glyph by name (utils/homeModel.js#glyphNameFor picks it).
import { Icons } from '../../ui'

export default function Glyph({ name, size = 18 }) {
  const I = Icons[name] || Icons.amount
  return <I size={size} />
}
