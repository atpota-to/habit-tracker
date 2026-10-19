import Avatar from '../Avatar.jsx'
import Kbd from '../Kbd.jsx'
import { DESTINATIONS, NAV_ICONS, NavLink, badgeText, badgeWords } from './navIcons.jsx'
import s from './Sidebar.module.css'

function Plus() {
  return (
    <svg width="18" height="18" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.4" strokeLinecap="round" aria-hidden="true" focusable="false">
      <path d="M12 5v14M5 12h14" />
    </svg>
  )
}

function Arrow() {
  return (
    <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.8" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true" focusable="false">
      <path d="M5 12h14M13 6l6 6-6 6" />
    </svg>
  )
}

/**
 * Sidebar: the desktop's navigation column (spec 4.2, 5; DD1, DD3, DD5),
 * 232px on the surface with a rule on its right edge. Its inner column is
 * sticky, so the brand, nav and account stay in view while the page
 * scrolls.
 *
 * Props
 *   brand        a node for the top (the app's mark and name); or appName
 *                for the default mark ("[App name]" until there is one)
 *   items, current, onNavigate, linkAs   as TabBar: the four places, the
 *                current id (aria-current="page"), a router link
 *   navLabel     the nav's name ("Main")
 *   newTracker   { label: "New tracker", href | onClick, kbd: "N" }
 *   checkin      the next check-in, on pages other than Home: { name:
 *                "Evening check-in", text: "6 to go", startLabel: "Start",
 *                href | onClick, ariaLabel? }. The one dark thing in the
 *                sidebar.
 *   account      { name, handle, initials?, avatarSrc?, href | onClick }:
 *                at the bottom; or a node
 *   sync         a node under the account for the sync status (spec 10.5)
 *   as           the root element ("div"; the shell may pass "aside")
 */
export default function Sidebar({
  as: Tag = 'div',
  brand,
  appName = '[App name]',
  items = DESTINATIONS,
  current,
  onNavigate,
  linkAs,
  navLabel = 'Main',
  newTracker,
  checkin,
  account,
  sync,
  className,
}) {
  return (
    <Tag className={[s.side, className].filter(Boolean).join(' ')}>
      <div className={s.inner}>
        <div className={s.brand}>
          {brand ?? (
            <>
              <span className={s.mark} aria-hidden="true">
                <span className={s.markDot} />
              </span>
              <span className={s.appName}>{appName}</span>
            </>
          )}
        </div>

        <nav aria-label={navLabel}>
          <ul role="list" className={s.nav}>
            {items.map((it) => {
              const on = it.id === current
              const Icon = NAV_ICONS[it.id]
              const badge = Number(it.badge) || 0
              return (
                <li key={it.id}>
                  <NavLink
                    href={it.href}
                    linkAs={linkAs}
                    className={s.item}
                    aria-current={on ? 'page' : undefined}
                    onClick={onNavigate ? (e) => onNavigate(it.id, e) : undefined}
                  >
                    <span className={s.icon}>{it.icon ?? (Icon ? <Icon size={20} current={on} /> : null)}</span>
                    <span className={s.word}>{it.label}</span>
                    {badge > 0 && (
                      <>
                        <span className={s.badge} aria-hidden="true">
                          {badgeText(badge)}
                        </span>
                        <span className="sr">, {it.badgeLabel ?? badgeWords(badge)}</span>
                      </>
                    )}
                  </NavLink>
                </li>
              )
            })}
          </ul>
        </nav>

        {newTracker && (
          <NavLink href={newTracker.href} linkAs={linkAs} className={s.newTracker} onClick={newTracker.onClick}>
            <Plus />
            <span className={s.word}>{newTracker.label ?? 'New tracker'}</span>
            {newTracker.kbd !== null && <Kbd className={s.kbd}>{newTracker.kbd ?? 'N'}</Kbd>}
          </NavLink>
        )}

        {checkin && (
          <div className={s.checkin}>
            <span className={s.checkinName} aria-hidden="true">
              {checkin.name}
            </span>
            <NavLink
              href={checkin.href}
              linkAs={linkAs}
              className={s.start}
              onClick={checkin.onClick}
              aria-label={checkin.ariaLabel ?? `${checkin.startLabel ?? 'Start'} ${checkin.name}, ${checkin.text}`}
            >
              <span>{checkin.text}</span>
              <span className={s.startWord}>
                {checkin.startLabel ?? 'Start'}
                <Arrow />
              </span>
            </NavLink>
          </div>
        )}

        <div className={s.foot}>
          {account &&
            (account.name !== undefined ? (
              <NavLink href={account.href} linkAs={linkAs} className={s.account} onClick={account.onClick}>
                <Avatar name={account.name} initials={account.initials} src={account.avatarSrc} size={36} className={s.accountAvatar} />
                <span className={s.accountWords}>
                  <span className={s.accountName}>{account.name}</span>
                  {account.handle && <span className={s.handle}>{account.handle}</span>}
                </span>
              </NavLink>
            ) : (
              account
            ))}
          {sync && <div className={s.sync}>{sync}</div>}
        </div>
      </div>
    </Tag>
  )
}
