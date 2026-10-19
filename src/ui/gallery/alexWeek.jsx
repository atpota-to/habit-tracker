// Sample data and icons for the gallery's data, tiles, check-in, social and
// shell sections: Alex Rivera's week from the artboards (Monday 12 to Sunday
// 18 October). Gallery only; screens get real trackers from the store.
import { Icons } from '../icons.jsx'

// The tracker glyphs are the shared set (src/ui/icons.jsx); play and stop
// are drawn at 12px inside TrackerRow's wide action.
export const Icon = {
  ...Icons,
  reading: Icons.book,
  plus: (p) => <Icons.plus {...p} />,
  check: (p) => <Icons.check strokeWidth={2.8} {...p} />,
  play: (p) => <Icons.play size={12} {...p} />,
  stop: (p) => <Icons.stop size={12} {...p} />,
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
  { id: 'water', name: 'Water', color: 'slate' },
  { id: 'stretch', name: 'Stretch', color: 'moss' },
  { id: 'mood', name: 'Mood', color: 'plum' },
  { id: 'run', name: 'Run', color: 'brick' },
  { id: 'strength', name: 'Strength', color: 'kraft' },
  { id: 'garden', name: 'Garden log', color: 'mustard' },
]

export const MORNING = [
  { id: 'meditate', name: 'Meditate', color: 'moss' },
  { id: 'weight', name: 'Weight', color: 'grey' },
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
