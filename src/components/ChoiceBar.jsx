import { addListEntry } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import Chip, { ChipStrip } from './grain/Chip.jsx'
import EmptyState from './grain/EmptyState.jsx'

// Choice entry control — the tracker's vocabulary, one option per chip. Tapping
// one appends a list entry carrying that label in `choice` (TID rkey, value 1).
// The vocabulary is edited in Settings (ListConfigSettings).
//
// The vocabulary is unbounded and this lives in a sticky footer, so it rides a
// single horizontally-scrolling `.g-chip-strip` rather than a column of option
// rows — every chip still clears the 44px floor.
export default function ChoiceBar({ tracker }) {
  const vocab = tracker.value?.vocabulary || []
  const pick = async (label) => {
    const res = await addListEntry(tracker, { choice: label })
    if (res?.ok) pushToast(`Logged ${label}`, 'success', 1500)
  }
  if (!vocab.length) {
    // `bare` — this sits in the sticky action bar, where a caps "NO CHOICES"
    // header over a sentence is a heading for a surface that has no room for one.
    return <EmptyState bare>Add some choices in this tracker’s settings and you can log them from here.</EmptyState>
  }
  return (
    <ChipStrip aria-label="Log a choice">
      {vocab.map((c) => (
        <Chip key={c} onClick={() => pick(c)}>
          {c}
        </Chip>
      ))}
    </ChipStrip>
  )
}
