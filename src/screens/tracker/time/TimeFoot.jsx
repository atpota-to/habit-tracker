// A time tracker's foot (P6.4): the category first, then Start or Stop, with
// "Add past" beside it (D6's thumb row, spec §4.1 flow foot; the DD3
// inspector's foot). Before a start the category is the one the next session
// goes in (the last session's, else the first); while this tracker's clock
// runs it is the running session's own, changed in place (setClockCategory,
// synced with the clock). One clock runs at a time: Start on another
// tracker's running clock stops that one and logs it, and the toast says so.
import { useRef, useState } from 'react'
import { Button, Icons, Segmented, Select } from '../../../ui'
import { setClockCategory } from '../../../state/trackerStore.js'
import { openLogSheet } from '../../../app/overlays.js'
import { useAuth } from '../../../hooks/useAuth.js'
import { lastCategoryFor, startClockWithToast, stopClockWithToast, useTrackerClock } from '../../../hooks/useTrackerClock.js'
import { useTimeCategoryFit } from '../../../hooks/useTimeCategoryFit.js'
import { writeLastClock } from '../../../utils/clock.js'
import { categoryChoices, startCategory } from '../../../utils/timeTracking.js'
import { colorIdOf } from '../../../utils/trackerGlyph.js'
import t from './Time.module.css'

// The choices (with "No category") show as one segmented row while every
// word fits on one line there (hooks/useTimeCategoryFit: up to four, measured
// against the row's width); past that, a select, so the foot never grows
// two-line segments.
export default function TimeFoot({ tracker, size = 'lg', className }) {
  const { session } = useAuth()
  // Start or Stop and the running session's category: no figure, so no ticking.
  const { running } = useTrackerClock({ tick: false })
  const [picked, setPicked] = useState(null)
  const [busy, setBusy] = useState(false)
  const name = tracker.value?.name || 'this tracker'
  const color = colorIdOf(tracker)
  const cats = tracker.value?.categories || []
  const mine = !!running && running.trackerUri === tracker.uri
  const next = startCategory(cats, { picked, last: lastCategoryFor(tracker) })
  const options = categoryChoices(cats, mine ? running.category : null)
  const value = mine ? running.category || '' : next
  const onCategory = (v) => (mine ? setClockCategory(v || null) : setPicked(v))
  const label = mine ? `Category of the running ${name} session` : `Category for the next ${name} session`
  const catsRef = useRef(null)
  const segmented = useTimeCategoryFit(catsRef, options.map((o) => o.label))

  const press = async () => {
    if (busy) return
    setBusy(true)
    try {
      if (mine) await stopClockWithToast()
      else {
        writeLastClock(session?.did, tracker.uri)
        await startClockWithToast(tracker, { category: next || null })
      }
    } finally {
      setBusy(false)
    }
  }

  return (
    <div className={[t.foot, className].filter(Boolean).join(' ')} data-label={color} data-time-foot="">
      {cats.length > 0 && (
        <div className={t.footCats} ref={catsRef}>
          {segmented ? (
            <Segmented kind="radio" label={label} items={options} value={value} onChange={onCategory} />
          ) : (
            <Select label={label} lead="Category" look="outline" value={value} options={options} onChange={onCategory} />
          )}
        </div>
      )}
      <div className={t.footRow}>
        <Button variant="secondary" size={size} onClick={() => openLogSheet(tracker.uri)} aria-label={`Add past session for ${name}`}>
          Add past
        </Button>
        <Button
          variant="label"
          color={color}
          size={size}
          full
          icon={mine ? <Icons.stop size={18} /> : <Icons.play size={18} />}
          busy={busy}
          busyLabel={mine ? 'Stopping' : 'Starting'}
          onClick={press}
          data-primary=""
          aria-label={mine ? `Stop ${name}` : `Start ${name}${next ? `, ${next}` : ''}`}
        >
          {mine ? 'Stop' : 'Start'}
        </Button>
      </div>
    </div>
  )
}
