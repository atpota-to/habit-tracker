// The four destinations' icons (D1, DD1), shared by TabBar and Sidebar.
// The current destination draws with a slightly heavier stroke.
const icon = (paths, { cap = false } = {}) =>
  function NavIcon({ size = 22, current = false }) {
    return (
      <svg
        width={size}
        height={size}
        viewBox="0 0 24 24"
        fill="none"
        stroke="currentColor"
        strokeWidth={current ? 2.2 : 2}
        strokeLinecap={cap ? 'round' : undefined}
        strokeLinejoin="round"
        aria-hidden="true"
        focusable="false"
      >
        {paths}
      </svg>
    )
  }

export const NAV_ICONS = {
  home: icon(<path d="M4 11l8-6.5 8 6.5V20a1 1 0 0 1-1 1h-4.5v-6h-5v6H5a1 1 0 0 1-1-1z" />),
  trackers: icon(
    <>
      <rect x="4" y="4" width="7" height="7" rx="2" />
      <rect x="13" y="4" width="7" height="7" rx="2" />
      <rect x="4" y="13" width="7" height="7" rx="2" />
      <rect x="13" y="13" width="7" height="7" rx="2" />
    </>,
  ),
  friends: icon(
    <>
      <circle cx="9" cy="8.5" r="3.5" />
      <path d="M3 20c.6-3.4 3-5.5 6-5.5s5.4 2.1 6 5.5" />
      <path d="M16 5.2a3.5 3.5 0 0 1 0 6.6M17.5 14.8c1.9.8 3.1 2.6 3.5 5.2" />
    </>,
    { cap: true },
  ),
  you: icon(
    <>
      <circle cx="12" cy="8" r="4" />
      <path d="M4.5 20.5c1-4 4-6.2 7.5-6.2s6.5 2.2 7.5 6.2" />
    </>,
    { cap: true },
  ),
}

/** The four places, in order (spec 1). Screens pass their own hrefs. */
export const DESTINATIONS = [
  { id: 'home', label: 'Home', href: '/' },
  { id: 'trackers', label: 'Trackers', href: '/trackers' },
  { id: 'friends', label: 'Friends', href: '/friends' },
  { id: 'you', label: 'You', href: '/profile' },
]

/** A link through the router when the caller gives one, else a plain <a>. */
export function NavLink({ href, linkAs: LinkAs, children, ...rest }) {
  if (href === undefined)
    return (
      <button type="button" {...rest}>
        {children}
      </button>
    )
  return LinkAs ? (
    <LinkAs {...rest} to={href}>
      {children}
    </LinkAs>
  ) : (
    <a {...rest} href={href}>
      {children}
    </a>
  )
}

/** The badge's words for a reader: "3 new". */
export const badgeWords = (n) => (n > 0 ? `${n} new` : '')
export const badgeText = (n) => (n > 99 ? '99+' : String(n))
