import { viewerDid, viewerSystem } from '../utils/units.js'
import { viewerLocale } from '../utils/format.js'

// useReader() → who reads the figures, as one string: the units they read in,
// whose pins they read and their locale (D-24, D-25).
//
// For the dependencies of a memo that puts figures into words. The units can
// change under an open screen (the Units setting, set on another device) while
// every record stays the object it was, so a memo keyed on records and the
// minute alone goes on reading in the old ones. The store sets the units
// before it redraws, so they are current here.
export function useReader() {
  return `${viewerSystem()}|${viewerDid() || ''}|${viewerLocale()}`
}

export default useReader
