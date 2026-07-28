import { useState } from 'react'
import { cx, initials } from '../../utils/grain.js'

/**
 * Avatar — a SQUARE image. No circles, no ring, no shadow. Size rides the
 * `--av` custom property so the CSS keeps ownership of the box.
 *
 *   <Avatar src={url} name={displayName} size={40} />
 */
export default function Avatar({ src, alt, size = 32, name, className, ...rest }) {
  const [failed, setFailed] = useState(false)
  const style = { '--av': `${size}px` }
  if (!src || failed) {
    return (
      <span
        className={cx('g-avatar', 'g-avatar--fb', className)}
        style={style}
        aria-hidden={alt ? undefined : 'true'}
        role={alt ? 'img' : undefined}
        aria-label={alt}
        {...rest}
      >
        {initials(name || alt)}
      </span>
    )
  }
  return (
    <img
      className={cx('g-avatar', className)}
      style={style}
      src={src}
      alt={alt ?? (name ? `${name}'s avatar` : '')}
      width={size}
      height={size}
      loading="lazy"
      decoding="async"
      onError={() => setFailed(true)}
      {...rest}
    />
  )
}

/**
 * Ident — avatar + name + handle + an optional badge node, in one truncating
 * row. `onPress` makes the whole cluster the control.
 *
 *   <Ident src={avatar} name="Dame" handle="@dame.art" badge={<Badge tone="accent">Lv 12</Badge>}
 *          onPress={() => openProfile(did)} />
 */
export function Ident({ src, name, handle, size = 32, badge, onPress, className, ...rest }) {
  const body = (
    <>
      <Avatar src={src} name={name || handle} size={size} />
      <span className="g-grow g-trunc">
        <span className="g-ident-name g-trunc">{name || handle}</span>
        {handle != null && name != null && <span className="g-handle g-trunc"> {handle}</span>}
      </span>
      {badge}
    </>
  )
  if (typeof onPress === 'function') {
    return (
      <button type="button" className={cx('g-ident', className)} onClick={onPress} {...rest}>
        {body}
      </button>
    )
  }
  return (
    <span className={cx('g-ident', className)} {...rest}>
      {body}
    </span>
  )
}
