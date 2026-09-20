import { Link } from 'react-router-dom'
import { cx } from './cx.js'
import { haptic } from '../../utils/haptics.js'

/**
 * Tabs — the five nav WORDS (docs/multitrack.md §B.1, §C.1; Week.dc.html).
 *
 *   <Tabs items={[{ key:'trackers', to:'/', label:'Tracks', active:true },
 *                 { key:'profile',  to:'/profile', label:'You', count:3 }]} />
 *
 * Rule 4: navigation is words. There is no tab icon, no bell, no cog and no
 * active-tab pill — the chosen word is 600 ink, the rest are dim. An unread
 * count is part of the word ("You · 3"), not a badge floating over it.
 *
 * The shell maps `navConfig` into `items` (order = `displayOrder(navOrder,
 * hand)`, active = an exact match on the BASE path so an open sheet keeps its
 * tab lit). This component knows nothing about routes or preferences.
 *
 * @param {Array<{key:string,to:string,label:string,active?:boolean,count?:number}>} items
 * @param {string} [ariaLabel]
 */
export default function Tabs({ items = [], ariaLabel = 'Primary', className, ...rest }) {
  return (
    <nav className={cx('mt-dock-tabs', className)} aria-label={ariaLabel} {...rest}>
      {items.map((it) => {
        const n = Number(it.count) || 0
        const shown = n > 9 ? '9+' : String(n)
        return (
          <Link
            key={it.key || it.to}
            to={it.to}
            className={cx('mt-tab', it.active && 'mt-tab--on')}
            aria-current={it.active ? 'page' : undefined}
            aria-label={n > 0 ? `${it.label}, ${n} unread` : undefined}
            onClick={() => haptic('select')}
          >
            {it.label}
            {n > 0 ? (
              <span className="mt-tab-count" aria-hidden="true">
                {' · '}
                {shown}
              </span>
            ) : null}
          </Link>
        )
      })}
    </nav>
  )
}
