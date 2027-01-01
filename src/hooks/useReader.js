import { viewerDid, viewerSystem } from '../utils/units.js'
import { viewerLocale } from '../utils/format.js'
import { timeFormat } from '../utils/timeOfDay.js'

// useReader() → who reads the figures and the times, as one string: the units
// they read in, whose pins they read, how they have times written and their
// locale (D-24, D-25, D-62).
//
// For the dependencies of a memo that puts figures or times into words. The
// units and the time format can change under an open screen (set on another
// device) while every record stays the object it was, so a memo keyed on
// records and the minute alone goes on reading in the old ones. The store sets
// both before it redraws, so they are current here.
export function useReader() {
  return `${viewerSystem()}|${viewerDid() || ''}|${timeFormat()}|${viewerLocale()}`
}

export default useReader
