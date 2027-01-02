import { Fragment, useEffect, useRef } from 'react'
import { Icons } from '../icons.jsx'
import { watchContentOver } from '../scrollEdges.js'
import { DESTINATIONS, NAV_ICONS, NavLink, badgeText, badgeWords } from './navIcons.jsx'
import s from './TabBar.module.css'

/**
 * TabBar: the phone's bottom bar (spec 4.1, 5; D1): 60px over the home
 * indicator inset (8px where there is none, as in a browser with its toolbar
 * showing), four destinations, an icon over a 12px word, and an action
 * between the second and the third where there is one. The current
 * one sits whole on a --fill-on shape, icon and word together (at most 84px
 * wide, so the link keeps its column as its target; owner, 2026-12-29: D1
 * drew a pill behind the icon alone), its word at 800, and
 * aria-current: "page" on that page itself, "true" on one of its sub-pages
 * (Settings under You).
 *
 * Props
 *   items      [{ id, label, href, icon?, badge?, badgeLabel? }]; defaults
 *              to the four places. A known id (home, trackers, friends, you)
 *              draws its own icon. badge: a count on the icon ("3"); the
 *              link's name gets badgeLabel ("3 new")
 *   current    the current item's id
 *   currentSub the page is one of current's sub-pages, not its own page
 *              (its link says aria-current="true", not "page")
 *   onNavigate(id, event)   called on a tap (a router can handle it)
 *   linkAs     the router's link component (gets `to`)
 *   action     { label, onClick? }: the button in the middle (D-71), a plus
 *              on solid ink and no word, which opens a sheet. It is never a
 *              place, so never current. With no onClick (the app is still
 *              loading) it is drawn quiet and aria-disabled, so the places
 *              don't move when it wakes
 *   label      the nav's name ("Main")
 *   fixed      pin it to the bottom of the viewport (the shell does this).
 *              Fixed, it fades the page into its top edge (or the running
 *              clock's, --clock-h) while <main>'s content runs on under it
 *              (spec §5 "Scroll edges"), unless a page's own sticky bar
 *              (ScrollFoot) is drawing that fade above itself.
 */
export default function TabBar({
  items = DESTINATIONS,
  current,
  currentSub = false,
  onNavigate,
  linkAs,
  action,
  label = 'Main',
  fixed = false,
  className,
}) {
  const fade = useRef(null)
  // Measured again for each place: a new page brings a new <main>.
  useEffect(() => {
    const el = fade.current
    if (!fixed || !el) return undefined
    return watchContentOver(el, (over) => {
      if (over) el.setAttribute('data-on', '')
      else el.removeAttribute('data-on')
    })
  }, [fixed, current])
  const middle = Math.floor(items.length / 2)
  return (
    <nav className={[s.bar, className].filter(Boolean).join(' ')} aria-label={label} data-fixed={fixed || undefined}>
      {fixed && <span ref={fade} className={s.fade} aria-hidden="true" />}
      <ul role="list" className={s.list} style={{ '--tabs': items.length + (action ? 1 : 0) }}>
        {items.map((it, i) => {
          const on = it.id === current
          const Icon = NAV_ICONS[it.id]
          const badge = Number(it.badge) || 0
          return (
            <Fragment key={it.id}>
              {action && i === middle && (
                <li className={s.item}>
                  <button
                    type="button"
                    className={s.action}
                    aria-label={action.label}
                    aria-haspopup="dialog"
                    aria-disabled={action.onClick ? undefined : true}
                    onClick={action.onClick}
                  >
                    <span className={s.plus}>
                      <Icons.plus size={24} />
                    </span>
                  </button>
                </li>
              )}
              <li className={s.item}>
                <NavLink
                  href={it.href}
                  linkAs={linkAs}
                  className={s.tab}
                  aria-current={on ? (currentSub ? 'true' : 'page') : undefined}
                  onClick={onNavigate ? (e) => onNavigate(it.id, e) : undefined}
                >
                  <span className={s.shape}>
                    <span className={s.icon}>
                      {it.icon ?? (Icon ? <Icon current={on} /> : null)}
                      {badge > 0 && (
                        <span className={s.badge} aria-hidden="true">
                          {badgeText(badge)}
                        </span>
                      )}
                    </span>
                    <span className={s.word}>{it.label}</span>
                  </span>
                  {badge > 0 && <span className="sr">, {it.badgeLabel ?? badgeWords(badge)}</span>}
                </NavLink>
              </li>
            </Fragment>
          )
        })}
      </ul>
    </nav>
  )
}
