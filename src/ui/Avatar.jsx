// Avatar: initials on --avatar in --ink-2, never coloured (spec 2.3, 5;
// D1, D11, D13, D15, D16).
//
//   <Avatar name="Mira Okafor" />                 MO, 40px, aria-hidden
//   <Avatar name="Alex Rivera" size={60} />
//   <Avatar name="Mira Okafor" src={url} label="Mira Okafor" />
//   <AvatarStack names={['Mira Okafor', 'Jonas Berg', 'Sam Lee']} />
//   <AvatarStack names={names} srcs={pictures} />   a picture each, in the names' order
//
// Props
//   name      used for the initials (first and last word)
//   initials  override them
//   size      32 | 36 | 40 (default) | 44 (DD5's feed) | 60 | 76; any other
//             size warns in dev and draws at 40
//   src       an image; the initials show while it loads or if it fails. Up
//             to 44 a Bluesky avatar is asked for at 128 px, then as it is;
//             larger, as it is, then at 128 px, which the browser may still
//             hold with no connection
//   label     give the avatar its own name (role="img"); leave it out when
//             the person's name is printed beside it, which is almost always
//   tone      'neutral' (default) | 'ink' (your own row in standings, D13)
import { smallFace } from '../utils/bskyPictures.js'
import { usePicture } from './usePicture.js'
import s from './Avatar.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')
// The largest face the 128 px picture is sharp enough for, on a 3x phone.
const SMALL = 44
const SIZES = { 32: s.s32, 36: s.s36, 40: s.s40, 44: s.s44, 60: s.s60, 76: s.s76 }

export function initialsOf(name = '') {
  const words = String(name).replace(/^@/, '').trim().split(/\s+/).filter(Boolean)
  if (!words.length) return ''
  const first = Array.from(words[0])[0] || ''
  const last = words.length > 1 ? Array.from(words[words.length - 1])[0] || '' : Array.from(words[0])[1] || ''
  return (first + last).toUpperCase()
}

export default function Avatar({ name, initials, size = 40, src, label, tone = 'neutral', className, style }) {
  const small = smallFace(src)
  const picture = usePicture(...(size <= SMALL ? [small, src] : [src, small]))
  const text = initials ?? initialsOf(name)
  const a11y = label ? { role: 'img', 'aria-label': label } : { 'aria-hidden': 'true' }
  if (import.meta.env?.DEV && !SIZES[size]) console.warn(`Avatar: size ${size} is not one of ${Object.keys(SIZES).join(', ')}; drawing at 40.`)
  return (
    <span className={cx(s.avatar, SIZES[size] || s.s40, tone === 'ink' && s.ink, className)} style={style} {...a11y}>
      <span className={s.initials}>{text}</span>
      {picture.src && <img className={s.img} src={picture.src} alt="" onError={picture.onError} decoding="async" loading="lazy" />}
    </span>
  )
}

// A small overlapping row of avatars (D1 "3 people checked in today", D16
// badges). Decorative: the words beside it carry the count. `srcs` gives
// each a picture, in the names' order.
export function AvatarStack({ names = [], srcs = [], size = 32, max = 3, className }) {
  const shown = names.slice(0, max)
  return (
    <span className={cx(s.stack, className)} aria-hidden="true">
      {shown.map((n, i) => (
        // Earlier faces sit on top, so their initials stay whole.
        <Avatar key={`${i}-${n}`} name={n} src={srcs[i] || undefined} size={size} className={s.stacked} style={{ zIndex: shown.length - i }} />
      ))}
    </span>
  )
}
