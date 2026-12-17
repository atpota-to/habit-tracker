import { forwardRef, useRef, useState } from 'react'
import s from './StarRating.module.css'

/** "4½ stars", "1 star", "½ star", "No stars": a value 0 to 10 in halves of five. */
export function starText(v) {
  const n = Math.round(Number(v) || 0)
  if (n < 1 || n > 10) return 'No stars'
  const whole = Math.floor(n / 2)
  const half = n % 2 === 1
  return `${whole || ''}${half ? '½' : ''} ${n <= 2 ? 'star' : 'stars'}`
}

// A five-point star in a 24 box.
const STAR = 'M12 2.6l2.83 6.07 6.64.74-4.95 4.5 1.38 6.55L12 17.1l-5.9 3.36 1.38-6.55-4.95-4.5 6.64-.74z'

function Star({ fill }) {
  // fill: 0, 1 (half) or 2 (whole).
  return (
    <span className={s.star} aria-hidden="true">
      <svg viewBox="0 0 24 24" className={s.empty}>
        <path d={STAR} />
      </svg>
      {fill > 0 && (
        <span className={s.fill} data-half={fill === 1 || undefined}>
          <svg viewBox="0 0 24 24">
            <path d={STAR} />
          </svg>
        </span>
      )}
    </span>
  )
}

/**
 * StarRating: five stars in halves, as Bookhive and Popfeed keep a rating
 * (a whole number 1 to 10). A slider: one tab stop, its value read as
 * "4½ stars"; the arrows move it a half star, Page Up and Page Down a whole
 * one, Home and End to ½ and 5, the digits 1 to 5 to that many stars, and
 * Delete, Backspace or 0 take the stars away. A press on a star's left half
 * gives the half, its right half the whole star; pressing the stars it shows
 * takes them away. Drawn in the label's mark colour (put `data-label` on an
 * ancestor, or pass `color`), empty stars in the field outline (3:1).
 *
 *   <StarRating value={7} onChange={setStars} label="Your stars" />
 *
 * Props
 *   value        0 or null (none) to 10
 *   onChange(n)  the new value, or null for none
 *   label        its accessible name when there is no labelledBy (default "Stars")
 *   labelledBy / describedBy
 *   size         'md' (44px targets, the default) or 'sm' (a row's figure, read only)
 *   readOnly     drawn only, not a control (an img with its words)
 *   color        a label id for its stars
 */
const StarRating = forwardRef(function StarRating(
  { value = null, onChange, label = 'Stars', labelledBy, describedBy, size = 'md', readOnly = false, color, disabled = false, className },
  ref,
) {
  const v = Math.max(0, Math.min(10, Math.round(Number(value) || 0)))
  const [hover, setHover] = useState(null)
  const box = useRef(null)
  const shown = hover ?? v
  const words = starText(v)

  const stars = [0, 1, 2, 3, 4].map((i) => {
    const left = shown - i * 2
    return <Star key={i} fill={left >= 2 ? 2 : left === 1 ? 1 : 0} />
  })

  if (readOnly) {
    return (
      <span role="img" aria-label={words} className={[s.group, className].filter(Boolean).join(' ')} data-size={size} data-label={color || undefined}>
        {stars}
      </span>
    )
  }

  const set = (n) => {
    if (disabled) return
    const next = n >= 1 ? Math.min(10, n) : null
    if (next !== (v || null)) onChange?.(next)
  }
  const at = (clientX) => {
    const r = box.current?.getBoundingClientRect()
    if (!r || !r.width) return null
    const x = Math.min(Math.max(clientX - r.left, 0), r.width - 0.01)
    return Math.floor((x / r.width) * 10) + 1
  }
  const onKeyDown = (e) => {
    if (e.altKey || e.ctrlKey || e.metaKey) return
    let n = null
    switch (e.key) {
      case 'ArrowRight':
      case 'ArrowUp':
        n = v + 1
        break
      case 'ArrowLeft':
      case 'ArrowDown':
        n = v - 1
        break
      case 'PageUp':
        n = v + 2
        break
      case 'PageDown':
        n = v - 2
        break
      case 'Home':
        n = 1
        break
      case 'End':
        n = 10
        break
      case 'Delete':
      case 'Backspace':
      case '0':
        n = 0
        break
      default:
        if (/^[1-5]$/.test(e.key)) n = Number(e.key) * 2
    }
    if (n == null) return
    e.preventDefault()
    set(Math.max(0, Math.min(10, n)))
  }

  return (
    <div
      ref={(el) => {
        box.current = el
        if (typeof ref === 'function') ref(el)
        else if (ref) ref.current = el
      }}
      role="slider"
      tabIndex={disabled ? -1 : 0}
      aria-label={labelledBy ? undefined : label}
      aria-labelledby={labelledBy}
      aria-describedby={describedBy}
      aria-valuemin={0}
      aria-valuemax={10}
      aria-valuenow={v}
      aria-valuetext={words}
      aria-disabled={disabled || undefined}
      className={[s.group, s.control, className].filter(Boolean).join(' ')}
      data-size={size}
      data-label={color || undefined}
      onKeyDown={onKeyDown}
      onPointerMove={(e) => e.pointerType === 'mouse' && !disabled && setHover(at(e.clientX))}
      onPointerLeave={() => setHover(null)}
      onClick={(e) => {
        const n = at(e.clientX)
        if (n == null) return
        setHover(null)
        set(n === v ? 0 : n)
      }}
    >
      {stars}
    </div>
  )
})

export default StarRating
