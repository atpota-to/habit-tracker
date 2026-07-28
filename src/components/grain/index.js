// GRAIN — the primitive library every screen is composed from.
// See ./README.md for usage and docs/grain.md §D for the binding contract.
//
// Importing from a specific file is always fine (and is what the contract
// documents); this barrel exists so a screen can pull a handful in one line.

export { default as Row, Group, List } from './Row.jsx'
export { default as Section } from './Section.jsx'
export { default as PageHead } from './PageHead.jsx'

// The six mechanics
export { default as ScrubRow } from './ScrubRow.jsx'
export { default as Comb } from './Comb.jsx'
export { default as TapCounter } from './TapCounter.jsx'
export { default as RunningBand } from './RunningBand.jsx'
export { default as MarginJot, JotLine } from './MarginJot.jsx'
export { default as Strata } from './Strata.jsx'
export { useScrub } from './useScrub.js'

// Charts
export { default as CoreSample } from './CoreSample.jsx'
export { default as Bars, Spark } from './Bars.jsx'
export { default as DayDots } from './DayDots.jsx'
export { default as Distribution } from './Distribution.jsx'
export { default as Progress } from './Progress.jsx'
export { default as SpecList } from './SpecList.jsx'

// Controls + forms
export { default as Btn } from './Btn.jsx'
export { default as Chip, ChipStrip } from './Chip.jsx'
export { default as Segmented } from './Segmented.jsx'
export { default as Sheet } from './Sheet.jsx'
export { default as Field, TextField } from './Field.jsx'
export { default as Select } from './Select.jsx'
export { default as Toggle } from './Toggle.jsx'
export { default as OptionList } from './OptionList.jsx'

// Type, feedback, identity, chrome
export { default as Label } from './Label.jsx'
export { default as EmptyState } from './EmptyState.jsx'
export { default as Skeleton, SkeletonRows } from './Skeleton.jsx'
export { default as Avatar, Ident } from './Avatar.jsx'
export { default as Badge } from './Badge.jsx'
export { default as Banner } from './Banner.jsx'
export { default as Table } from './Table.jsx'
export { default as Glyph } from './Glyph.jsx'
export { default as Dock, Tab, DockAction } from './Dock.jsx'

export * from './constants.js'
