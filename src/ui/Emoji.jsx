// Emoji: an emoji drawn as a picture, at a size (spec 5, D-37). A tracker's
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
//   changes    one that can change where it is (New tracker's, which follows
//              the name as it is typed, D-72): the new one pops in over
//              --dur-card as the last fades out under it. Never on its first
//              draw; fades alone under reduced motion
//   className
import { useState } from 'react'
import s from './Emoji.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

// The emoji there now over the one it took the place of.
function Changing({ emoji }) {
  const [drawn, setDrawn] = useState({ now: emoji, was: null, n: 0 })
  if (drawn.now !== emoji) setDrawn({ now: emoji, was: drawn.now, n: drawn.n + 1 })
  const { now, was, n } = drawn
  return (
    <>
      {was && (
        <span key={`out-${n}`} className={s.out}>
          {was}
        </span>
      )}
      <span key={n} className={s.in} data-in={n ? '' : undefined}>
        {now}
      </span>
    </>
  )
}

export default function Emoji({ children, size = 20, spoken = false, changes = false, className }) {
  return (
    <span className={cx(s.emoji, changes && s.changes, className)} style={{ '--emoji': `${size}px` }} aria-hidden={spoken ? undefined : 'true'}>
      {changes ? <Changing emoji={children} /> : children}
    </span>
  )
}
