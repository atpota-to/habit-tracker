import { useRef } from 'react'
import s from './Swap.module.css'

/**
 * Swap: a view that changes in place (spec §3.5). What a segmented control
 * picks is held in state, so there is no route change to draw: the new view
 * fades in and rises 4px over 160ms. Never on its first draw; a fade alone
 * under reduced motion.
 *
 *   <Swap view={scope}>{scope === 'discover' ? <Discover /> : <Feed scope={scope} />}</Swap>
 *
 * Props
 *   view       what is showing (a string): a change draws the children anew
 *   className  the wrapper's (a column that takes its children as they are)
 *
 * A view at a path of its own (Trackers and Board, a profile's views) is a
 * route change: app/pageTransition.js crossfades it ('swap').
 */
export default function Swap({ view, className, children }) {
  const first = useRef(view)
  const moved = useRef(false)
  if (view !== first.current) moved.current = true
  return (
    <div key={view} className={[s.swap, className].filter(Boolean).join(' ')} data-in={moved.current ? '' : undefined}>
      {children}
    </div>
  )
}
