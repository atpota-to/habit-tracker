// Demo icons for the controls sections (10 to 14), drawn from the artboards'
// inline svgs. Gallery only: screens get their icons from wherever the icon
// set lands; primitives take an icon as a node.
const make = (body, sw = 2) =>
  function Icon({ size = 20, strokeWidth = sw }) {
    return (
      <svg
        width={size}
        height={size}
        viewBox="0 0 24 24"
        fill="none"
        stroke="currentColor"
        strokeWidth={strokeWidth}
        strokeLinecap="round"
        strokeLinejoin="round"
        aria-hidden="true"
        focusable="false"
      >
        {body}
      </svg>
    )
  }

export const I = {
  run: make(
    <>
      <circle cx="6" cy="18" r="2.2" />
      <circle cx="18" cy="6" r="2.2" />
      <path d="M8.2 18H15a3 3 0 0 0 0-6H9a3 3 0 0 1 0-6h6.8" />
    </>,
    1.9,
  ),
  water: make(<path d="M12 3.8c3 3.5 6 6.8 6 10.2a6 6 0 0 1-12 0c0-3.4 3-6.7 6-10.2z" />),
  mood: make(
    <>
      <circle cx="12" cy="12" r="8.5" />
      <path d="M8.6 14c.9 1.2 2 1.8 3.4 1.8s2.5-.6 3.4-1.8M9.2 9.6h.01M14.8 9.6h.01" />
    </>,
  ),
  stretch: make(
    <>
      <circle cx="12" cy="5" r="1.8" />
      <path d="M5 9l7 1.5L19 9M12 10.5V15l-3 5M12 15l3 5" />
    </>,
  ),
  strength: make(<path d="M6.5 8v8M17.5 8v8M3.5 10v4M20.5 10v4M6.5 12h11" />, 2.2),
  garden: make(
    <>
      <path d="M5.5 18.5c0-7.5 4.8-12.4 13-13 0 8.2-4.9 13-13 13z" />
      <path d="M5.5 18.5l6.5-6.5" />
    </>,
  ),
  book: make(
    <>
      <path d="M3.5 6A1.5 1.5 0 0 1 5 4.5h5A2 2 0 0 1 12 6.5v13a1.8 1.8 0 0 0-1.8-1.5H3.5z" />
      <path d="M20.5 6A1.5 1.5 0 0 0 19 4.5h-5A2 2 0 0 0 12 6.5v13a1.8 1.8 0 0 1 1.8-1.5h6.7z" />
    </>,
    1.9,
  ),
  meditate: make(
    <>
      <path d="M12 4.5c1.6 1.9 1.6 4.1 0 6-1.6-1.9-1.6-4.1 0-6z" />
      <path d="M4 13.5c3 0 5.6 1.4 8 4 2.4-2.6 5-4 8-4" />
      <path d="M6 19.5h12" />
    </>,
    1.9,
  ),
  weight: make(
    <>
      <rect x="4" y="4" width="16" height="16" rx="4" />
      <path d="M8.5 9.8a5 5 0 0 1 7 0L12 13z" />
    </>,
    1.9,
  ),
  trophy: make(
    <>
      <path d="M8 4.5h8v4.5a4 4 0 0 1-8 0z" />
      <path d="M8 6.5H5.5a2.5 2.5 0 0 0 2.6 3.6M16 6.5h2.5a2.5 2.5 0 0 1-2.6 3.6M12 13v3.5M8.5 20h7M10 16.5h4" />
    </>,
  ),
  lock: make(
    <>
      <rect x="5" y="10.5" width="14" height="10" rx="2.5" />
      <path d="M8 10.5V8a4 4 0 0 1 8 0v2.5" />
    </>,
    2.2,
  ),
  search: make(
    <>
      <circle cx="11" cy="11" r="6.5" />
      <path d="M16 16l4 4" />
    </>,
    2.2,
  ),
  invite: make(
    <>
      <circle cx="10" cy="8.5" r="3.5" />
      <path d="M3.5 20c.6-3.4 3.2-5.5 6.5-5.5 1.4 0 2.7.4 3.7 1.1M18 14v6M15 17h6" />
    </>,
    2.1,
  ),
  bell: make(
    <>
      <path d="M6.5 16.5V11a5.5 5.5 0 0 1 11 0v5.5l1.5 2h-14z" />
      <path d="M10 20.5a2.2 2.2 0 0 0 4 0" />
    </>,
  ),
  plus: make(<path d="M12 5v14M5 12h14" />, 2.8),
  minus: make(<path d="M5 12h14" />, 2.6),
  close: make(<path d="M6 6l12 12M18 6L6 18" />, 2.4),
  arrow: make(<path d="M5 12h14M13 6l6 6-6 6" />, 2.6),
  check: make(<path d="M5.5 12.5l4.2 4.2L18.5 8" />, 3),
  chevronDown: make(<path d="M6 9.5l6 6 6-6" />, 2.6),
  share: make(
    <>
      <path d="M12 15V4M7.5 8.5L12 4l4.5 4.5" />
      <path d="M5 13v5.5A1.5 1.5 0 0 0 6.5 20h11a1.5 1.5 0 0 0 1.5-1.5V13" />
    </>,
    2.1,
  ),
  globe: make(
    <>
      <circle cx="12" cy="12" r="8.5" />
      <path d="M3.5 12h17M12 3.5c2.4 2.6 3.6 5.4 3.6 8.5s-1.2 5.9-3.6 8.5c-2.4-2.6-3.6-5.4-3.6-8.5s1.2-5.9 3.6-8.5z" />
    </>,
    2.2,
  ),
  pencil: make(
    <>
      <path d="M4.5 19.5l1-4L15.5 5.5l3 3-10 10z" />
      <path d="M13.5 7.5l3 3" />
    </>,
  ),
  eyeOff: make(
    <>
      <path d="M3.5 12s3-6 8.5-6 8.5 6 8.5 6-3 6-8.5 6-8.5-6-8.5-6z" />
      <circle cx="12" cy="12" r="2.5" />
      <path d="M4.5 4.5l15 15" />
    </>,
  ),
  yesNo: make(
    <>
      <circle cx="12" cy="12" r="8.5" />
      <path d="M8 12.3l2.8 2.8L16.2 9.6" />
    </>,
  ),
  count: make(<path d="M6 5v14M10 5v14M14 5v14M18 5v14M4 16l16-7" />),
  amount: make(
    <>
      <path d="M4 16.5a8 8 0 0 1 16 0" />
      <path d="M12 16.5l4-5.5" />
    </>,
  ),
  rating: make(<path d="M5 18v-3M9.5 18v-6M14 18v-9M18.5 18V6" />, 2.2),
  time: make(
    <>
      <circle cx="12" cy="13" r="7.5" />
      <path d="M12 9.5V13l2.5 1.6M10 3.5h4" />
    </>,
  ),
  notes: make(
    <>
      <path d="M5 6h14M5 10.5h14M5 15h9" />
      <path d="M16.5 19.5l1.2-3.4 2.3 2.3z" />
    </>,
  ),
  form: make(
    <>
      <rect x="4" y="5" width="16" height="14" rx="2.5" />
      <path d="M4 10h16M4 14.5h16M10 5v14" />
    </>,
  ),
  project: make(
    <>
      <path d="M6 20.5V4" />
      <path d="M6 4.5h11l-2.2 4 2.2 4H6" />
    </>,
  ),
  plug: make(
    <>
      <path d="M9 7V3.5M15 7V3.5M7 7h10v4a5 5 0 0 1-10 0z" />
      <path d="M12 16v4.5" />
    </>,
  ),
  block: make(
    <>
      <circle cx="12" cy="12" r="8.5" />
      <path d="M6 6l12 12" />
    </>,
  ),
  leave: make(
    <>
      <path d="M10 4.5H6.5A1.5 1.5 0 0 0 5 6v12a1.5 1.5 0 0 0 1.5 1.5H10" />
      <path d="M14 8l4 4-4 4M18 12H9.5" />
    </>,
  ),
  people: make(
    <>
      <circle cx="9" cy="8.5" r="3.5" />
      <path d="M3 20c.6-3.4 3-5.5 6-5.5s5.4 2.1 6 5.5" />
      <path d="M16 5.2a3.5 3.5 0 0 1 0 6.6M17.5 14.8c1.9.8 3.1 2.6 3.5 5.2" />
    </>,
    2.1,
  ),
  star: make(<path d="M12 4l2.3 4.8 5.2.7-3.8 3.6.9 5.1L12 15.8l-4.6 2.4.9-5.1-3.8-3.6 5.2-.7z" />, 2.1),
  offline: make(
    <>
      <path d="M4 9.5a12 12 0 0 1 16 0M7 13a7.5 7.5 0 0 1 10 0M10 16.5a3 3 0 0 1 4 0" />
      <path d="M4.5 4.5l15 15" />
    </>,
  ),
}

export function MoreDots({ size = 22 }) {
  return (
    <svg width={size} height={size} viewBox="0 0 24 24" fill="currentColor" aria-hidden="true" focusable="false">
      <circle cx="5.5" cy="12" r="1.8" />
      <circle cx="12" cy="12" r="1.8" />
      <circle cx="18.5" cy="12" r="1.8" />
    </svg>
  )
}
