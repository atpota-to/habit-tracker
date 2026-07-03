import { addListEntry } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'

// Choice footer control — a row of vocabulary chips. Tapping one appends a list
// entry carrying that label in `choice` (TID rkey, value 1). The vocabulary is
// edited in Settings (ListConfigSettings).
export default function ChoiceBar({ tracker }) {
  const vocab = tracker.value?.vocabulary || []
  const pick = async (label) => {
    const res = await addListEntry(tracker, { choice: label })
    if (res?.ok) pushToast(`Logged ${label}`, 'success', 1500)
  }
  if (!vocab.length) {
    return (
      <div className="choice-bar grow">
        <span className="muted small">Add choices in Settings to log from here.</span>
      </div>
    )
  }
  return (
    <div className="choice-bar grow">
      {vocab.map((c) => (
        <button key={c} type="button" className="chip choice-chip" onClick={() => pick(c)}>
          {c}
        </button>
      ))}
    </div>
  )
}
