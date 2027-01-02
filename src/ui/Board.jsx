import { forwardRef } from 'react'
import s from './Board.module.css'

/**
 * Board: the grid of tiles (D5 on a phone: two columns, 10px apart; DD3 on
 * desktop: as many 220px-or-wider columns as fit, 14px apart). A Tile with
 * span={2} takes two columns in both.
 *
 *   <Board label="Evening check-in">
 *     <Tile as="li" span={2} layout="row" … />
 *     <Tile as="li" … />
 *   </Board>
 *
 * Props
 *   as      'ul' (default, with role="list"; give each Tile as="li") | 'div'
 *   label / labelledBy   the list's name (usually the section heading's id)
 *   min     the narrowest desktop column in px (220)
 *   dense   a later tile moves up into a gap a wide tile would leave (a lone
 *           half tile before a span={2} one): no holes, at the cost of that
 *           tile being drawn before the wide one it follows in the list. For
 *           Trackers' board, not for a custom one.
 *   ref     the grid's element (hooks/useTileDrag.js)
 */
const Board = forwardRef(function Board({ as: Tag = 'ul', label, labelledBy, min = 220, dense = false, className, children }, ref) {
  return (
    <Tag
      ref={ref}
      className={[s.board, dense && s.dense, className].filter(Boolean).join(' ')}
      role={Tag === 'ul' || Tag === 'ol' ? 'list' : undefined}
      aria-label={labelledBy ? undefined : label}
      aria-labelledby={labelledBy}
      style={min !== 220 ? { '--board-min': `${min}px` } : undefined}
    >
      {children}
    </Tag>
  )
})

export default Board
