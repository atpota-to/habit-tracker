// Sample data and icons for the gallery's data, tiles, check-in, social and
// shell sections: Alex Rivera's week from the artboards (Monday 12 to Sunday
// 18 October). Gallery only; screens get real trackers from the store.

const svg = (children, extra = {}) => (
  <svg
    width="20"
    height="20"
    viewBox="0 0 24 24"
    fill="none"
    stroke="currentColor"
    strokeWidth="1.9"
    strokeLinecap="round"
    strokeLinejoin="round"
    aria-hidden="true"
    focusable="false"
    {...extra}
  >
    {children}
  </svg>
)

export const Icon = {
  run: () =>
    svg(
      <>
        <circle cx="6" cy="18" r="2.2" />
        <circle cx="18" cy="6" r="2.2" />
        <path d="M8.2 18H15a3 3 0 0 0 0-6H9a3 3 0 0 1 0-6h6.8" />
      </>,
    ),
  water: () => svg(<path d="M12 3.5c3 3.8 6 7.2 6 10.5a6 6 0 0 1-12 0c0-3.3 3-6.7 6-10.5z" />),
  stretch: () =>
    svg(
      <>
        <circle cx="12" cy="5.5" r="1.8" />
        <path d="M5 9.5l7 1.5 7-1.5M12 11v4l-3 5M12 15l3 5" />
      </>,
    ),
  mood: () =>
    svg(
      <>
        <circle cx="12" cy="12" r="8.5" />
        <path d="M8.6 14.2c.9 1.2 2 1.8 3.4 1.8s2.5-.6 3.4-1.8" />
        <path d="M9.2 9.6h.01M14.8 9.6h.01" strokeWidth="2.6" />
      </>,
    ),
  strength: () => svg(<path d="M6.5 7v10M17.5 7v10M3.5 9.5v5M20.5 9.5v5M6.5 12h11" />),
  garden: () =>
    svg(
      <>
        <path d="M5 19c0-8 5-13 14-14 0 9-5 14-13 14" />
        <path d="M5 19c3-4 6-6.5 9-8" />
      </>,
    ),
  reading: () =>
    svg(
      <>
        <path d="M3.5 6A1.5 1.5 0 0 1 5 4.5h5A2 2 0 0 1 12 6.5v13a1.8 1.8 0 0 0-1.8-1.5H3.5z" />
        <path d="M20.5 6A1.5 1.5 0 0 0 19 4.5h-5A2 2 0 0 0 12 6.5v13a1.8 1.8 0 0 1 1.8-1.5h6.7z" />
      </>,
    ),
  meditate: () =>
    svg(
      <>
        <path d="M12 4.5c1.6 1.9 1.6 4.1 0 6-1.6-1.9-1.6-4.1 0-6z" />
        <path d="M4 13.5c3 0 5.6 1.4 8 4 2.4-2.6 5-4 8-4" />
        <path d="M6 19.5h12" />
      </>,
    ),
  weight: () =>
    svg(
      <>
        <rect x="4" y="4" width="16" height="16" rx="4" />
        <path d="M8.5 9.8a5 5 0 0 1 7 0L12 13z" />
      </>,
    ),
  plus: () => svg(<path d="M12 5v14M5 12h14" />, { strokeWidth: 2.6 }),
  check: () => svg(<path d="M5.5 12.5l4.2 4.2L18.5 8" />, { strokeWidth: 2.8 }),
  play: () => (
    <svg width="12" height="12" viewBox="0 0 24 24" aria-hidden="true" focusable="false">
      <path d="M7 4.5v15l12.5-7.5z" fill="currentColor" />
    </svg>
  ),
  stop: () => (
    <svg width="12" height="12" viewBox="0 0 24 24" aria-hidden="true" focusable="false">
      <rect x="5" y="5" width="14" height="14" rx="2.5" fill="currentColor" />
    </svg>
  ),
  trophy: () =>
    svg(<path d="M8 4.5h8v4.5a4 4 0 0 1-8 0zM8 6.5H5.5a2.5 2.5 0 0 0 2.6 3.6M16 6.5h2.5a2.5 2.5 0 0 1-2.6 3.6M12 13v3.5M8.5 20h7M10 16.5h4" />),
}

export const DAYS = ['M', 'T', 'W', 'T', 'F', 'S', 'S']
export const DAYS_LONG = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Today']

export const WEEK = [
  { short: 'Mon 12', long: 'Monday' },
  { short: 'Tue 13', long: 'Tuesday' },
  { short: 'Wed 14', long: 'Wednesday' },
  { short: 'Thu 15', long: 'Thursday' },
  { short: 'Fri 16', long: 'Friday' },
  { short: 'Sat 17', long: 'Saturday' },
  { short: 'Today', long: 'Today', today: true },
]

export const EVENING = [
  { id: 'water', name: 'Water', label: 'slate' },
  { id: 'stretch', name: 'Stretch', label: 'moss' },
  { id: 'mood', name: 'Mood', label: 'plum' },
  { id: 'run', name: 'Run', label: 'brick' },
  { id: 'strength', name: 'Strength', label: 'kraft' },
  { id: 'garden', name: 'Garden log', label: 'mustard' },
]

export const MORNING = [
  { id: 'meditate', name: 'Meditate', label: 'moss' },
  { id: 'weight', name: 'Weight', label: 'grey' },
]

export const RUN = [null, null, null, 8.0, null, 6.1, null]
export const MOOD = [3, 4, 2, 3, 4, 4, null]
export const WEIGHT_MONTH = [72.0, 71.9, 72.0, 71.8, 71.8, 71.9, 71.7, 71.6, 71.6, 71.5, 71.5, 71.4]
export const RATING = [
  { value: 1, label: 'Awful' },
  { value: 2, label: 'Low' },
  { value: 3, label: 'Okay' },
  { value: 4, label: 'Good' },
  { value: 5, label: 'Great' },
]
