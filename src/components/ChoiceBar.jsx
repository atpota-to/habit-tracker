import { addListEntry } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { haptic } from '../utils/haptics.js'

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
    haptic('light')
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
      {/* These words are ACTIONS, not a choice: every tap writes a new entry
          and nothing stays chosen, so they are plain buttons in a group — a
          radiogroup would announce a selection that never exists. */}
      <div className="mt-words" role="group" aria-label="Log a choice">
        {vocab.map((c) => (
          <button key={c} type="button" className="mt-word" onClick={() => pick(c)}>
            {c}
          </button>
        ))}
      </div>
    </div>
  )
}
