// The icon set: every UI glyph and tracker glyph the artboards draw, as small
// components on one 24px grid. Primitives and screens import from here; no
// file draws its own svg for these.
//
//   import { Icons } from '../ui'
//   <IconButton label="Search" icon={<Icons.search />} />
//   <RowIcon color="brick" icon={<Icons.run size={22} />} />
//
// Every icon is decorative (aria-hidden, focusable="false"): the control it
// sits in carries the name. Props: size (px, default 20), strokeWidth (each
// glyph has the artboards' weight as its default), className.
//
// Tracker glyphs: run, water, mood, stretch, strength, garden, book, meditate,
// weight, sleep, trophy, plus the kind icons (yesNo, count, amount, rating,
// time, notes, form, project, film, cup, plug). UI glyphs: the rest (the last
// four, sliders, keyboard, contrast and folder, are Search and commands', P24).
import { forwardRef } from 'react'

function makeIcon(name, body, { sw = 2, fill = false, cap = 'round', join = 'round' } = {}) {
  const Icon = forwardRef(function Icon({ size = 20, strokeWidth = sw, className, style }, ref) {
    return (
      <svg
        ref={ref}
        width={size}
        height={size}
        viewBox="0 0 24 24"
        fill={fill ? 'currentColor' : 'none'}
        stroke={fill ? 'none' : 'currentColor'}
        strokeWidth={fill ? undefined : strokeWidth}
        strokeLinecap={fill ? undefined : cap}
        strokeLinejoin={fill ? undefined : join}
        aria-hidden="true"
        focusable="false"
        className={className}
        style={style}
      >
        {body}
      </svg>
    )
  })
  Icon.displayName = `Icons.${name}`
  return Icon
}

const HEART = 'M12 20s-7.5-4.6-7.5-10A4.3 4.3 0 0 1 12 7.4 4.3 4.3 0 0 1 19.5 10c0 5.4-7.5 10-7.5 10z'

/** The like heart: an outline, or filled when `filled` (a pressed like). */
const Heart = forwardRef(function Heart({ size = 18, filled = false, strokeWidth = 2, className, style }, ref) {
  return (
    <svg
      ref={ref}
      width={size}
      height={size}
      viewBox="0 0 24 24"
      fill={filled ? 'currentColor' : 'none'}
      stroke={filled ? 'none' : 'currentColor'}
      strokeWidth={filled ? undefined : strokeWidth}
      strokeLinejoin="round"
      aria-hidden="true"
      focusable="false"
      className={className}
      style={style}
    >
      <path d={HEART} />
    </svg>
  )
})
Heart.displayName = 'Icons.heart'

export const Icons = {
  // ------------------------------------------------------------ trackers
  run: makeIcon(
    'run',
    <>
      <circle cx="6" cy="18" r="2.2" />
      <circle cx="18" cy="6" r="2.2" />
      <path d="M8.2 18H15a3 3 0 0 0 0-6H9a3 3 0 0 1 0-6h6.8" />
    </>,
    { sw: 1.9 },
  ),
  water: makeIcon('water', <path d="M12 3.5c3 3.8 6 7.2 6 10.5a6 6 0 0 1-12 0c0-3.3 3-6.7 6-10.5z" />, { sw: 1.9 }),
  mood: makeIcon(
    'mood',
    <>
      <circle cx="12" cy="12" r="8.5" />
      <path d="M8.6 14.2c.9 1.2 2 1.8 3.4 1.8s2.5-.6 3.4-1.8" />
      <path d="M9.2 9.6h.01M14.8 9.6h.01" strokeWidth="2.6" />
    </>,
    { sw: 1.9 },
  ),
  stretch: makeIcon(
    'stretch',
    <>
      <circle cx="12" cy="5.5" r="1.8" />
      <path d="M5 9.5l7 1.5 7-1.5M12 11v4l-3 5M12 15l3 5" />
    </>,
    { sw: 1.9 },
  ),
  strength: makeIcon('strength', <path d="M6.5 7v10M17.5 7v10M3.5 9.5v5M20.5 9.5v5M6.5 12h11" />, { sw: 1.9 }),
  garden: makeIcon(
    'garden',
    <>
      <path d="M5 19c0-8 5-13 14-14 0 9-5 14-13 14" />
      <path d="M5 19c3-4 6-6.5 9-8" />
    </>,
    { sw: 1.9 },
  ),
  book: makeIcon(
    'book',
    <>
      <path d="M3.5 6A1.5 1.5 0 0 1 5 4.5h5A2 2 0 0 1 12 6.5v13a1.8 1.8 0 0 0-1.8-1.5H3.5z" />
      <path d="M20.5 6A1.5 1.5 0 0 0 19 4.5h-5A2 2 0 0 0 12 6.5v13a1.8 1.8 0 0 1 1.8-1.5h6.7z" />
    </>,
    { sw: 1.9 },
  ),
  meditate: makeIcon(
    'meditate',
    <>
      <path d="M12 4.5c1.6 1.9 1.6 4.1 0 6-1.6-1.9-1.6-4.1 0-6z" />
      <path d="M4 13.5c3 0 5.6 1.4 8 4 2.4-2.6 5-4 8-4" />
      <path d="M6 19.5h12" />
    </>,
    { sw: 1.9 },
  ),
  weight: makeIcon(
    'weight',
    <>
      <rect x="4" y="4" width="16" height="16" rx="4" />
      <path d="M8.5 9.8a5 5 0 0 1 7 0L12 13z" />
    </>,
    { sw: 1.9 },
  ),
  sleep: makeIcon('sleep', <path d="M19.5 14.5A8 8 0 0 1 9.5 4.5a8 8 0 1 0 10 10z" />, { sw: 1.9 }),
  trophy: makeIcon(
    'trophy',
    <>
      <path d="M8 4.5h8v4.5a4 4 0 0 1-8 0z" />
      <path d="M8 6.5H5.5a2.5 2.5 0 0 0 2.6 3.6M16 6.5h2.5a2.5 2.5 0 0 1-2.6 3.6M12 13v3.5M8.5 20h7M10 16.5h4" />
    </>,
  ),

  // ------------------------------------------------------------ kinds (D7)
  yesNo: makeIcon(
    'yesNo',
    <>
      <circle cx="12" cy="12" r="8.5" />
      <path d="M8 12.3l2.8 2.8L16.2 9.6" />
    </>,
  ),
  count: makeIcon('count', <path d="M6 5v14M10 5v14M14 5v14M18 5v14M4 16l16-7" />),
  amount: makeIcon(
    'amount',
    <>
      <path d="M4 16.5a8 8 0 0 1 16 0" />
      <path d="M12 16.5l4-5.5" />
    </>,
  ),
  rating: makeIcon('rating', <path d="M5 18v-3M9.5 18v-6M14 18v-9M18.5 18V6" />, { sw: 2.2 }),
  time: makeIcon(
    'time',
    <>
      <circle cx="12" cy="13" r="7.5" />
      <path d="M12 9.5V13l2.5 1.6M10 3.5h4" />
    </>,
  ),
  notes: makeIcon(
    'notes',
    <>
      <path d="M5 6h14M5 10.5h14M5 15h9" />
      <path d="M16.5 19.5l1.2-3.4 2.3 2.3z" />
    </>,
  ),
  form: makeIcon(
    'form',
    <>
      <rect x="4" y="5" width="16" height="14" rx="2.5" />
      <path d="M4 10h16M4 14.5h16M10 5v14" />
    </>,
  ),
  project: makeIcon(
    'project',
    <>
      <path d="M6 20.5V4" />
      <path d="M6 4.5h11l-2.2 4 2.2 4H6" />
    </>,
  ),
  // A cup of coffee (D-82: Coffee, kept in Arabica): a cup with its handle, and steam over it.
  cup: makeIcon(
    'cup',
    <>
      <path d="M4.5 10h12v5.5a4.5 4.5 0 0 1-4.5 4.5H9a4.5 4.5 0 0 1-4.5-4.5z" />
      <path d="M16.5 11.5h1a2.75 2.75 0 0 1 0 5.5h-1.2" />
      <path d="M8.5 6.8V4M12.5 6.8V4" />
    </>,
    { sw: 1.9 },
  ),
  // A film (D-31: Films, kept in Popfeed): a frame of film with its sprocket holes.
  film: makeIcon(
    'film',
    <>
      <rect x="4" y="4" width="16" height="16" rx="2.5" />
      <path d="M8.5 4v16M15.5 4v16M4 9h4.5M4 15h4.5M15.5 9H20M15.5 15H20" />
    </>,
  ),
  plug: makeIcon(
    'plug',
    <>
      <path d="M9 7V3.5M15 7V3.5M7 7h10v4a5 5 0 0 1-10 0z" />
      <path d="M12 16v4.5" />
    </>,
  ),

  // ------------------------------------------------------------ UI
  check: makeIcon('check', <path d="M5.5 12.5l4.2 4.2L18.5 8" />, { sw: 3 }),
  dash: makeIcon('dash', <path d="M6 12h12" />, { sw: 2.8 }),
  plus: makeIcon('plus', <path d="M12 5v14M5 12h14" />, { sw: 2.6 }),
  minus: makeIcon('minus', <path d="M5 12h14" />, { sw: 2.6 }),
  close: makeIcon('close', <path d="M6 6l12 12M18 6L6 18" />, { sw: 2.4 }),
  arrowRight: makeIcon('arrowRight', <path d="M5 12h14M13 6l6 6-6 6" />, { sw: 2.6 }),
  chevronLeft: makeIcon('chevronLeft', <path d="M14.5 6l-6 6 6 6" />, { sw: 2.6 }),
  chevronRight: makeIcon('chevronRight', <path d="M9.5 6l6 6-6 6" />, { sw: 2.6 }),
  chevronDown: makeIcon('chevronDown', <path d="M6 9.5l6 6 6-6" />, { sw: 2.6 }),
  dots: makeIcon(
    'dots',
    <>
      <circle cx="5.5" cy="12" r="1.8" />
      <circle cx="12" cy="12" r="1.8" />
      <circle cx="18.5" cy="12" r="1.8" />
    </>,
    { fill: true },
  ),
  search: makeIcon(
    'search',
    <>
      <circle cx="11" cy="11" r="6.5" />
      <path d="M16 16l4 4" />
    </>,
    { sw: 2.2 },
  ),
  invite: makeIcon(
    'invite',
    <>
      <circle cx="10" cy="8.5" r="3.5" />
      <path d="M3.5 20c.6-3.4 3.2-5.5 6.5-5.5 1.4 0 2.7.4 3.7 1.1M18 14v6M15 17h6" />
    </>,
    { sw: 2.1 },
  ),
  bell: makeIcon(
    'bell',
    <>
      <path d="M6.5 16.5V11a5.5 5.5 0 0 1 11 0v5.5l1.5 2h-14z" />
      <path d="M10 20.5a2.2 2.2 0 0 0 4 0" />
    </>,
  ),
  share: makeIcon(
    'share',
    <>
      <path d="M12 15V4M7.5 8.5L12 4l4.5 4.5" />
      <path d="M5 13v5.5A1.5 1.5 0 0 0 6.5 20h11a1.5 1.5 0 0 0 1.5-1.5V13" />
    </>,
    { sw: 2.1 },
  ),
  copy: makeIcon(
    'copy',
    <>
      <rect x="8.5" y="8.5" width="11.5" height="11.5" rx="2.5" />
      <path d="M15.5 5.5A1.5 1.5 0 0 0 14 4H5.5A1.5 1.5 0 0 0 4 5.5V14a1.5 1.5 0 0 0 1.5 1.5" />
    </>,
  ),
  globe: makeIcon(
    'globe',
    <>
      <circle cx="12" cy="12" r="8.5" />
      <path d="M3.5 12h17M12 3.5c2.4 2.6 3.6 5.4 3.6 8.5s-1.2 5.9-3.6 8.5c-2.4-2.6-3.6-5.4-3.6-8.5s1.2-5.9 3.6-8.5z" />
    </>,
    { sw: 2.2 },
  ),
  eyeOff: makeIcon(
    'eyeOff',
    <>
      <path d="M3.5 12s3-6 8.5-6 8.5 6 8.5 6-3 6-8.5 6-8.5-6-8.5-6z" />
      <path d="M4 20L20 4" />
    </>,
    { sw: 2.2, join: null },
  ),
  lock: makeIcon(
    'lock',
    <>
      <rect x="5" y="10.5" width="14" height="10" rx="2.5" />
      <path d="M8 10.5V8a4 4 0 0 1 8 0v2.5" />
    </>,
    { sw: 2.2 },
  ),
  pencil: makeIcon('pencil', <path d="M4.5 19.5h4l10-10a2.1 2.1 0 0 0-3-3l-10 10z" />, { sw: 2.2 }),
  edit: makeIcon(
    'edit',
    <>
      <path d="M4.5 19.5l1-4L15.5 5.5l3 3-10 10z" />
      <path d="M13.5 7.5l3 3" />
    </>,
  ),
  noteDoc: makeIcon(
    'noteDoc',
    <>
      <path d="M6 4.5h9l3 3v12H6z" />
      <path d="M9 11h6M9 14.5h4" />
    </>,
    { sw: 2.2 },
  ),
  alert: makeIcon(
    'alert',
    <>
      <circle cx="12" cy="12" r="8.5" />
      <path d="M12 7.8v4.8M12 16.2h.01" />
    </>,
    { sw: 2.2, join: null },
  ),
  calendar: makeIcon(
    'calendar',
    <>
      <rect x="4" y="5.5" width="16" height="14.5" rx="3" />
      <path d="M4 10h16M8.5 3.5v4M15.5 3.5v4" />
    </>,
  ),
  bubble: makeIcon('bubble', <path d="M5 18.5v-12A1.5 1.5 0 0 1 6.5 5h11A1.5 1.5 0 0 1 19 6.5v8a1.5 1.5 0 0 1-1.5 1.5H8z" />, {
    cap: null,
  }),
  // Updates (D-68): a sheet of news, its picture and its lines.
  news: makeIcon(
    'news',
    <>
      <rect x="4" y="4.5" width="16" height="15" rx="2.5" />
      <path d="M8 9h3v3H8zM14.5 9H16M14.5 12H16M8 15.5h8" />
    </>,
  ),
  heart: Heart,
  // The supporter badge's mark (D-47): a seal with the heart cut out of it,
  // so the heart is whatever the mark sits on. One fill, never a colour.
  supporter: makeIcon(
    'supporter',
    <path
      fillRule="evenodd"
      d="M15.67 3.13A4.3 4.3 0 0 1 20.87 8.33A4.3 4.3 0 0 1 20.87 15.67A4.3 4.3 0 0 1 15.67 20.87A4.3 4.3 0 0 1 8.33 20.87A4.3 4.3 0 0 1 3.13 15.67A4.3 4.3 0 0 1 3.13 8.33A4.3 4.3 0 0 1 8.33 3.13A4.3 4.3 0 0 1 15.67 3.13ZM12 17.1C9.5 15.2 7.3 13.4 7.3 11.1A2.6 2.6 0 0 1 12 9.7A2.6 2.6 0 0 1 16.7 11.1C16.7 13.4 14.5 15.2 12 17.1Z"
    />,
    { fill: true },
  ),
  flag: makeIcon(
    'flag',
    <>
      <path d="M6 20.5V4" />
      <path d="M6 4.5h11l-2.2 4 2.2 4H6" />
    </>,
  ),
  // Insights: a line that climbs over its baseline.
  trend: makeIcon(
    'trend',
    <>
      <path d="M4 19.5h16" />
      <path d="M5 15l4.5-4.5 3.5 3L19 7" />
    </>,
  ),
  block: makeIcon(
    'block',
    <>
      <circle cx="12" cy="12" r="8.5" />
      <path d="M6 6l12 12" />
    </>,
  ),
  leave: makeIcon(
    'leave',
    <>
      <path d="M10 4.5H6.5A1.5 1.5 0 0 0 5 6v12a1.5 1.5 0 0 0 1.5 1.5H10" />
      <path d="M14 8l4 4-4 4M18 12H9.5" />
    </>,
  ),
  people: makeIcon(
    'people',
    <>
      <circle cx="9" cy="8.5" r="3.5" />
      <path d="M3 20c.6-3.4 3-5.5 6-5.5s5.4 2.1 6 5.5" />
      <path d="M16 5.2a3.5 3.5 0 0 1 0 6.6M17.5 14.8c1.9.8 3.1 2.6 3.5 5.2" />
    </>,
    { sw: 2.1 },
  ),
  star: makeIcon('star', <path d="M12 4l2.3 4.8 5.2.7-3.8 3.6.9 5.1L12 15.8l-4.6 2.4.9-5.1-3.8-3.6 5.2-.7z" />, { sw: 2.1 }),
  offline: makeIcon(
    'offline',
    <>
      <path d="M4 9.5a12 12 0 0 1 16 0M7 13a7.5 7.5 0 0 1 10 0M10 16.5a3 3 0 0 1 4 0" />
      <path d="M4.5 4.5l15 15" />
    </>,
  ),
  play: makeIcon('play', <path d="M7 4.5v15l12.5-7.5z" />, { fill: true }),
  stop: makeIcon('stop', <rect x="5" y="5" width="14" height="14" rx="2.5" />, { fill: true }),
  // Search and commands' marks (P24): settings, the keys, the theme, an area.
  // Settings: three sliders. Not a cog: at 18px one reads as a sun, which is
  // what `contrast`, the theme's, must never be taken for.
  sliders: makeIcon(
    'sliders',
    <>
      <path d="M4 7h8.5M17.5 7H20M4 12h2.5M11.5 12H20M4 17h9.5M18.5 17H20" />
      <circle cx="15" cy="7" r="2.4" />
      <circle cx="9" cy="12" r="2.4" />
      <circle cx="16" cy="17" r="2.4" />
    </>,
    { sw: 2.1 },
  ),
  keyboard: makeIcon(
    'keyboard',
    <>
      <rect x="3" y="6" width="18" height="12" rx="2.5" />
      <path d="M7 10h.01M10.3 10h.01M13.7 10h.01M17 10h.01M8 14h8" />
    </>,
    { sw: 2.1 },
  ),
  contrast: makeIcon(
    'contrast',
    <>
      <circle cx="12" cy="12" r="8" />
      <path d="M12 4a8 8 0 0 1 0 16z" fill="currentColor" stroke="none" />
    </>,
    { sw: 2.1 },
  ),
  folder: makeIcon('folder', <path d="M3.5 7.5a2 2 0 0 1 2-2h3.6l2 2.2h7.4a2 2 0 0 1 2 2v7.8a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2z" />, { sw: 2.1 }),
}

export default Icons
