import { useRef } from 'react'
import s from './Tick.module.css'

/**
 * Tick: a figure that says it changed (spec §3.5). A row's "5 of 8", a
 * tile's number or a tracker's head after a log: the new words fade in
 * (and, where the element is a block, rise 4px) over 220ms, as the undo
 * strip's do. Never on its first draw; a fade alone under reduced motion.
 *
 *   <Tick className={s.subtitle}>{subtitle}</Tick>
 *
 * It is the span itself, not a wrapper. Only plain words move: anything
 * else (a node with icons in it) is drawn as it is.
 */
export default function Tick({ as: Tag = 'span', className, children }) {
  const text = typeof children === 'string' || typeof children === 'number' ? String(children) : null
  const first = useRef(text)
  const moved = useRef(false)
  if (text !== first.current) moved.current = true
  if (text == null) return <Tag className={className}>{children}</Tag>
  return (
    <Tag key={text} className={[s.tick, className].filter(Boolean).join(' ')} data-in={moved.current ? '' : undefined}>
      {children}
    </Tag>
  )
}
