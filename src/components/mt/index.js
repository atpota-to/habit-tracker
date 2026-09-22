// MULTITRACK — the primitive barrel.
//
// Presentational only: NOTHING in this folder imports from `src/state` or
// `src/services` (docs/multitrack.md §D). Everything takes values and
// callbacks.
//
//   import { Row, Group, Section, Btn, Words } from '../mt/index.js'
//
// The timeline and log ENGINES are not re-exported here: they have their own
// barrels (`mt/timeline/index.js`, `mt/log/index.js`) because they are
// bigger, stateful-looking modules and a screen should say which it wants
// (§K.1).

export { cx } from './cx.js'
export { useScrub } from './useScrub.js'
export { useDesktop } from './useDesktop.js'
export * from './constants.js'
export * from './spec.js'

// chrome
export { default as TopBar } from './TopBar.jsx'
export { default as BackLink } from './BackLink.jsx'
export { default as Toggle2 } from './Toggle2.jsx'
export { default as Status } from './Status.jsx'
export { default as ClockStrip } from './ClockStrip.jsx'
// Rendered by the shell only — a screen declares its `act`/`zoom` through
// `state/chromeStore.js`, it never mounts a Dock of its own.
export { default as Dock } from './Dock.jsx'
export { default as Tabs } from './Tabs.jsx'

// controls
export { default as Btn } from './Btn.jsx'
export { default as Words } from './Words.jsx'
export { default as Swatches } from './Swatches.jsx'
// The label vocabulary itself lives in `utils/labels.js` (labelOf / labelVar /
// labelName / tintFor) — import it from there, not through a primitive.
export { default as Sw } from './Sw.jsx'
export { default as Field, TextInput, NumberInput, TextArea } from './Field.jsx'

// rows
export { default as Row, Group, Section } from './Row.jsx'

// mechanics
export { default as Scrub } from './Scrub.jsx'
export { default as Tapper } from './Tapper.jsx'
export { default as Hold } from './Hold.jsx'
export { default as Jot } from './Jot.jsx'
export { default as Reorder, ReorderWord, useReorderMode } from './Reorder.jsx'
export { useReorder } from './useReorder.js'
export { default as AddRow } from './AddRow.jsx'

// surfaces — a flow is a page (components/PageFrame.jsx), so the only
// surface primitive left is the desktop inspector column.
export { default as Inspector, InspectorSection } from './Inspector.jsx'

// identity and feedback
export { default as Avatar } from './Avatar.jsx'
export { default as Empty } from './Empty.jsx'
export { default as Skeleton, SkeletonLines } from './Skeleton.jsx'
