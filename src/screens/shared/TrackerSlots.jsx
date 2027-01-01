// The free trackers as slots (D-47): one square for each active tracker the
// app lets you keep without supporting it, the ones in use wearing their
// tracker's emoji on its colour, oldest first as the limit keeps them, the
// rest a dashed outline (spec 2.3: still to come). Past SLOTS_MAX a slot each
// would be noise, so the count is a bar.
//
//   <TrackerSlots usage={usage.trackers} />     utils/supportPitch.js#usageOf's
//
// Decorative: the line beside it says the count ("7 of 10 active trackers").
import { ProgressBar, labelAttr } from '../../ui'
import { SLOTS_MAX, slotColumns } from '../../utils/supportPitch.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { TrackerGlyph } from './TrackerGlyph.jsx'
import s from './TrackerSlots.module.css'

export default function TrackerSlots({ usage, className }) {
  if (!usage) return null
  const { limit, used, marks = [] } = usage
  if (limit > SLOTS_MAX) return <ProgressBar value={used} max={limit} tone="ink" size="sm" className={className} />
  return (
    <span
      className={[s.slots, className].filter(Boolean).join(' ')}
      aria-hidden="true"
      data-slots={limit}
      // The columns are a count, not a look: every free tracker on one row up to twelve.
      style={{ gridTemplateColumns: `repeat(${slotColumns(limit)}, minmax(0, 30px))` }}
    >
      {Array.from({ length: limit }, (_, i) => {
        const tracker = marks[i]
        return tracker ? (
          <span key={tracker.uri} className={s.slot} data-label={labelAttr(colorIdOf(tracker), 'TrackerSlots')} data-filled="">
            <TrackerGlyph tracker={tracker} size={14} />
          </span>
        ) : (
          <span key={i} className={s.slot} />
        )
      })}
    </span>
  )
}
