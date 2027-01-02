// The Concept D primitives (docs/design/spec.md section 5, architecture.md).
// Presentational only: nothing here imports src/state, src/services or
// src/app (rule 1; scripts/design/check-tokens.mjs enforces it).
//
//   import { Button, Sheet, Tile, MiniBars } from '../ui'
//
// The global stylesheets are not imported here. The app's entry imports them
// once, in this order, before any component:
//   import './ui/fonts.css'; import './ui/tokens.css'; import './ui/base.css'
//   import './ui/splash.css'
//
// Props, states, accessibility notes and the artboard each one comes from are
// in src/ui/README.md and in the header comment of each file.

// Foundations
export { Icons } from './icons.jsx'
export { default as BrandMark } from './BrandMark.jsx'
export { LABEL_IDS, LABEL_NAMES, labelAttr } from './labels.js'
export { default as LinkOrButton } from './LinkOrButton.jsx'

// Layout
export { default as PageColumns, PageBody, MainColumn, SubColumn, Rail } from './PageColumns.jsx'
export { default as Card } from './Card.jsx'
export { default as Board } from './Board.jsx'
export { default as Inspector } from './Inspector.jsx'
export { default as ScrollFoot } from './ScrollFoot.jsx'

// Actions
export { default as Button } from './Button.jsx'
export { default as IconButton } from './IconButton.jsx'
export { default as Pick, PickGroup } from './Pick.jsx'
export { default as Kbd } from './Kbd.jsx'

// Choosing
export { default as Segmented, useRovingRadio } from './Segmented.jsx'
export { default as ChoiceCard, ChoiceGroup } from './ChoiceCard.jsx'
export { default as Checkbox, CheckboxList } from './Checkbox.jsx'
export { default as Swap } from './Swap.jsx'
export { default as Tick } from './Tick.jsx'
export { default as Presence, usePresence } from './Presence.jsx'
export { default as Swatches } from './Swatches.jsx'
export { default as Emoji } from './Emoji.jsx'
export { default as ColorField } from './ColorField.jsx'
export { default as ChipToggle, ChipToggleGroup } from './ChipToggle.jsx'
export { default as ChipRadioGroup, ChipRadio } from './ChipRadio.jsx'
export { default as DayPicker } from './DayPicker.jsx'
export { default as Select } from './Select.jsx'
export { default as Stepper } from './Stepper.jsx'

// Fields
export { default as Field, FieldLabel, FieldMessages, AlertIcon, useFieldIds } from './Field.jsx'
export { default as TextArea, CharCount } from './TextArea.jsx'
export { default as SearchField } from './SearchField.jsx'

// Lists, headers and states
export { default as Avatar, AvatarStack, initialsOf } from './Avatar.jsx'
export { default as DashedOutline } from './DashedOutline.jsx'
export { default as Chip } from './Chip.jsx'
export { default as ListRow, List, RowIcon } from './ListRow.jsx'
export { default as Section } from './Section.jsx'
export { default as Disclosure } from './Disclosure.jsx'
export { default as DotLine, hasDots } from './DotLine.jsx'
export { default as PageHeader } from './PageHeader.jsx'
export { default as SolidHero, SolidPanel } from './SolidHero.jsx'
export { default as BackLink } from './BackLink.jsx'
export { default as Empty } from './Empty.jsx'
export { default as Skeleton, SkeletonText, SkeletonRow, Loading } from './Skeleton.jsx'
export { default as PrivacyNote } from './PrivacyNote.jsx'

// Overlays and feedback
export { default as Toast, ToastRegion } from './Toast.jsx'
export { default as Sheet, ResponsiveSheet, Modal, tabbables } from './Sheet.jsx'
export { default as Dialog } from './Dialog.jsx'
export { default as Menu } from './Menu.jsx'

// Charts (plain numbers in; colours from the nearest data-label)
export { default as MiniBars } from './charts/MiniBars.jsx'
export { default as MiniLine } from './charts/MiniLine.jsx'
export { default as DayBoxes } from './charts/DayBoxes.jsx'
export { default as Ring } from './charts/Ring.jsx'
export { default as TrendLine } from './charts/TrendLine.jsx'
export { default as MonthGrid } from './charts/MonthGrid.jsx'
export { default as HBar } from './charts/HBar.jsx'
export { default as RouteLine } from './charts/RouteLine.jsx'
export { default as SeriesChart } from './charts/SeriesChart.jsx'
export { default as MonthHeat } from './charts/MonthHeat.jsx'
export { default as WeekdayBars } from './charts/WeekdayBars.jsx'
export { default as SparkPair } from './charts/SparkPair.jsx'
export { default as WeekGrid } from './charts/WeekGrid.jsx'
export { default as LinesChart } from './charts/LinesChart.jsx'
export { default as ProgressBar } from './ProgressBar.jsx'

// Trackers and data
export { default as Tile, TileSession, TileQuote } from './Tile.jsx'
export { default as Ledger } from './Ledger.jsx'
export { default as TrackerRow } from './TrackerRow.jsx'

// Friends and You
export { default as FeedCard, FeedLike, FeedReplies } from './FeedCard.jsx'
export { default as Standings } from './Standings.jsx'
export { default as LevelCard } from './LevelCard.jsx'

// The check-in
export { default as Progress } from './Progress.jsx'
export { default as CheckinHero, CheckinCatchUp } from './CheckinHero.jsx'
export { default as CheckinCard } from './CheckinCard.jsx'
export { default as RatingInput, DEFAULT_RATING } from './RatingInput.jsx'
export { default as StarRating, starText } from './StarRating.jsx'
export { default as AmountInput } from './AmountInput.jsx'
export { default as RepeatForm } from './RepeatForm.jsx'
export { default as YesNoInput } from './YesNoInput.jsx'
export { default as CountInput } from './CountInput.jsx'
export { default as NoteInput } from './NoteInput.jsx'
export { default as ClockFace, formatElapsed } from './ClockFace.jsx'
export { default as UndoStrip } from './UndoStrip.jsx'
export { default as CheckinQueue } from './CheckinQueue.jsx'
export { default as CheckinPanel } from './CheckinPanel.jsx'

// Shell
export { default as TabBar } from './shell/TabBar.jsx'
export { default as Sidebar } from './shell/Sidebar.jsx'
export { default as FocusBar } from './shell/FocusBar.jsx'
export { default as StepList } from './StepList.jsx'
export { DESTINATIONS, NAV_ICONS } from './shell/navIcons.jsx'
