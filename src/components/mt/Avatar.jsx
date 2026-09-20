import { useState } from 'react'
import { initials } from '../../utils/grain.js'
import { cx } from './cx.js'

/**
 * Avatar — a square, with the initial on ink when there is no image.
 *
 *   <Avatar src={profile.avatar} name={profile.displayName || handle} size={56} />
 *
 * Always square. There is no radius anywhere in Multitrack and the only
 * circle in the app is the record dot (docs/multitrack.md §J), so a round
 * avatar would be the one exception — it is not one. A missing or broken
 * image falls back to up to two initials, paper on ink (Profile.dc.html).
 *
 * `size` is geometry, so it rides an inline custom property.
 *
 * @param {string} [src]
 * @param {string} name     used for the alt text and the initials
 * @param {number} [size=32]
 */
export default function Avatar({ src, name, size = 32, className, ...rest }) {
  const [failed, setFailed] = useState(false)
  const style = size === 32 ? undefined : { '--mt-av': `${size}px` }

  if (src && !failed) {
    return (
      <img
        className={cx('mt-avatar', className)}
        style={style}
        src={src}
        alt={name ? `${name}'s avatar` : ''}
        loading="lazy"
        decoding="async"
        onError={() => setFailed(true)}
        {...rest}
      />
    )
  }

  return (
    <span
      className={cx('mt-avatar', className)}
      style={style}
      role="img"
      aria-label={name ? `${name}'s avatar` : 'Avatar'}
      {...rest}
    >
      {initials(name)}
    </span>
  )
}
