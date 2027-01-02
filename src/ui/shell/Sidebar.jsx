import Avatar from '../Avatar.jsx'
import BrandMark from '../BrandMark.jsx'
import Chip from '../Chip.jsx'
import Kbd from '../Kbd.jsx'
import { Icons } from '../icons.jsx'
import { DESTINATIONS, NAV_ICONS, NavLink, badgeText, badgeWords } from './navIcons.jsx'
import s from './Sidebar.module.css'

/**
 * Sidebar: the desktop's navigation column (spec 4.2, 5; DD1, DD3, DD5),
 * 232px on the surface with a rule on its right edge. Its inner column is
 * sticky, so the brand, nav and account stay in view while the page
 * scrolls.
 *
 * Props
 *   brand        a node for the top (the app's mark and name); or appName
 *                for the default mark
 *   stage        a short tag after the name ("Beta"); none when empty
 *   items, current, currentSub, onNavigate, linkAs   as TabBar: the four
 *                places, the current id (aria-current="page", or "true"
 *                with currentSub on one of its sub-pages), a router link
 *   navLabel     the nav's name ("Main")
 *   search       { label: "Search", onClick, kbd: ["⌘", "K"], keys: "Meta+K" }:
 *                the button that opens Search and commands (D-49), under the
 *                brand, drawn as the field it leads to. `kbd` is the hint's
 *                keys (none: no hint), `keys` its aria-keyshortcuts.
 *   newTracker   { label: "New tracker", href | onClick, kbd: "N" }
 *   checkin      the next check-in, on pages other than Home: { name:
 *                "Evening check-in", text: "6 to go", startLabel: "Start",
 *                href | onClick, ariaLabel? }. The one dark thing in the
 *                sidebar.
 *   invite       { label: "Invite friends", href | onClick, dialog? }: as
 *                `support`, over it (D-72)
 *   support      { label: "Support the app", href | onClick, dialog? }: a
 *                quiet link with the heart, over the account (D-47).
 *                `dialog` when it opens a sheet (aria-haspopup)
 *   account      { name, handle, initials?, avatarSrc?, href | onClick }:
 *                at the bottom; or a node
 *   sync         a node under the account for the sync status (spec 10.5)
 *   as           the root element ("div"; the shell passes "aside", so the
 *                brand, New tracker, the check-in, the account and the
 *                sync status sit in a landmark, not only the nav)
 *   label        the root's accessible name (aria-label: "App"), for an
 *                aside
 */
export default function Sidebar({
  as: Tag = 'div',
  brand,
  appName = 'Ethogram',
  stage,
  items = DESTINATIONS,
  current,
  currentSub = false,
  onNavigate,
  linkAs,
  navLabel = 'Main',
  search,
  newTracker,
  checkin,
  invite,
  support,
  account,
  sync,
  label,
  className,
}) {
  return (
    <Tag className={[s.side, className].filter(Boolean).join(' ')} aria-label={label}>
      <div className={s.inner}>
        <div className={s.brand}>
          {brand ?? (
            <>
              <BrandMark />
              <span className={s.appName}>{appName}</span>
              {/* A real space (the flex box draws none): "Ethogram Beta", not "EthogramBeta". */}
              {stage ? ' ' : null}
              {stage && <Chip tone="badge">{stage}</Chip>}
            </>
          )}
        </div>

        {search && (
          <button type="button" className={s.search} onClick={search.onClick} aria-keyshortcuts={search.keys || undefined}>
            <Icons.search size={18} strokeWidth={2.4} />
            <span className={s.word}>{search.label ?? 'Search'}</span>
            {search.kbd?.length > 0 && (
              <span className={s.kbds}>
                {search.kbd.map((k) => (
                  <Kbd key={k}>{k}</Kbd>
                ))}
              </span>
            )}
          </button>
        )}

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
                    aria-current={on ? (currentSub ? 'true' : 'page') : undefined}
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
            <Icons.plus size={18} strokeWidth={2.4} />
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
              aria-label={checkin.ariaLabel ?? `${checkin.text}, ${checkin.startLabel ?? 'Start'} ${checkin.name}`}
            >
              {/* A real space between the words (the flex box draws none): "6 to go Start", not "6 to goStart". */}
              <span>{checkin.text}</span>{' '}
              <span className={s.startWord}>
                {checkin.startLabel ?? 'Start'}
                <Icons.arrowRight size={14} strokeWidth={2.8} />
              </span>
            </NavLink>
          </div>
        )}

        <div className={s.foot}>
          {(invite || support) && (
            <div className={s.ways}>
              {invite && (
                <NavLink href={invite.href} linkAs={linkAs} className={s.way} onClick={invite.onClick} aria-haspopup={invite.dialog ? 'dialog' : undefined}>
                  <span className={s.icon}>
                    <Icons.invite size={18} />
                  </span>
                  <span className={s.word}>{invite.label ?? 'Invite friends'}</span>
                </NavLink>
              )}
              {support && (
                <NavLink href={support.href} linkAs={linkAs} className={s.way} onClick={support.onClick} aria-haspopup={support.dialog ? 'dialog' : undefined}>
                  <span className={s.icon}>
                    <Icons.heart size={18} />
                  </span>
                  <span className={s.word}>{support.label ?? 'Support the app'}</span>
                </NavLink>
              )}
            </div>
          )}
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
