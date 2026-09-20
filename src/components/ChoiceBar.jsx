import Words from './mt/Words.jsx'
import { addListEntry } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'

/**
 * A choice list's foot — the track's vocabulary as WORDS (MULTITRACK §C.5).
 * Picking one appends a list entry carrying that label in `choice` (TID rkey,
 * value 1); the vocabulary itself is edited in Settings.
 *
 * Nothing stays chosen: every pick is a new entry, so the row has no selected
 * word — it is the app's one "words as actions" surface, and the toast is the
 * confirmation.
 */
export default function ChoiceBar({ tracker }) {
  const vocab = tracker.value?.vocabulary || []

  const pick = async (label) => {
    const res = await addListEntry(tracker, { choice: label })
    if (res?.ok) pushToast(`Logged ${label}`, 'success', 1500)
  }

  if (!vocab.length) {
    return (
      <div className="mt-solo-foot">
        <span className="mt-s mt-dim">Add some choices in this track’s settings and you can log them here.</span>
      </div>
    )
  }

  return (
    <div className="mt-solo-foot">
      <Words
        value={null}
        onChange={pick}
        options={vocab.map((c) => ({ id: c, label: c }))}
        ariaLabel="Log a choice"
      />
    </div>
  )
}
