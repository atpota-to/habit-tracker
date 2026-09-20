import { useEffect, useState } from 'react'
import VocabularyEditor from './VocabularyEditor.jsx'
import Btn from './mt/Btn.jsx'
import { updateTracker } from '../state/trackerStore.js'
import { inputMethodOf } from '../constants/kinds.js'
import { pushToast } from '../state/toastStore.js'

/**
 * A choice list's vocabulary, as a block inside the Input section.
 *
 * Rows, not a section of its own: `TrackerSettings` owns the "Input" head.
 * Nothing here locks — adding a choice is always safe, and removing one leaves
 * past entries wearing the label they were logged under, which is why the note
 * says so rather than blocking it.
 */
export default function ListConfigSettings({ tracker }) {
  const inputMethod = inputMethodOf(tracker)
  const [vocab, setVocab] = useState(() => tracker.value?.vocabulary || [])
  const [dirty, setDirty] = useState(false)

  useEffect(() => {
    setVocab(tracker.value?.vocabulary || [])
    setDirty(false)
  }, [tracker.uri])

  if (inputMethod !== 'choice') return null

  const save = () => {
    const clean = (vocab || []).map((x) => (x || '').trim()).filter(Boolean)
    updateTracker(tracker, { vocabulary: clean.length ? clean : undefined })
    setDirty(false)
    pushToast('Choices saved')
  }

  return (
    <div className="mt-tset-sub-block">
      <div className="mt-caps--s mt-mb-1">Choices</div>
      <VocabularyEditor
        value={vocab}
        onChange={(x) => {
          setVocab(x)
          setDirty(true)
        }}
      />
      <p className="mt-copy mt-dim mt-mt-2">
        What this list picks from. Adding is always safe; removing one leaves past entries with the label they were
        logged under.
      </p>
      {dirty ? (
        <div className="mt-tset-save">
          <Btn onClick={save}>Save the choices</Btn>
        </div>
      ) : null}
    </div>
  )
}
