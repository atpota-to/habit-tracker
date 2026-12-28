// Emoji: an emoji drawn as a picture, at a size (spec 5, D-36). A tracker's
// mark on every screen (screens/shared/TrackerGlyph.jsx picks which), and
// the cells of the emoji picker.
//
//   <Emoji size={20}>🎸</Emoji>
//
// Decorative (aria-hidden): the row, heading or button around it carries
// the words. The box is square, 1.2 times the size, since an emoji's own
// width differs by device; the picture is centred in it.
//
// Props
//   size       the font size in px (default 20, where a line icon was 20)
//   spoken     leave it to be read out, by its own name (a picker's cell,
//              whose button has no other words)
//   className
import s from './Emoji.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

export default function Emoji({ children, size = 20, spoken = false, className }) {
  return (
    <span className={cx(s.emoji, className)} style={{ '--emoji': `${size}px` }} aria-hidden={spoken ? undefined : 'true'}>
      {children}
    </span>
  )
}
