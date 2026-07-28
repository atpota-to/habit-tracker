import { useState, useEffect } from 'react'
import VocabularyEditor from './VocabularyEditor.jsx'
import Section from './grain/Section.jsx'
import Btn from './grain/Btn.jsx'
import { updateTracker } from '../state/trackerStore.js'
import { inputMethodOf } from '../constants/kinds.js'
import { pushToast } from '../state/toastStore.js'

// Post-create edit surface for a Choice list's vocabulary. Only shown for
// inputMethod=choice; note/composer lists have no config. Adding choices is always
// safe; removing one doesn't rewrite past entries (they keep their stored label).
//
// GRAIN: flat — the choices are rows, on screen, from the first second.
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
    const clean = (vocab || []).map((v) => (v || '').trim()).filter(Boolean)
    updateTracker(tracker, { vocabulary: clean.length ? clean : undefined })
    setDirty(false)
    pushToast('Saved', 'success')
  }

  return (
    <Section label="Choices">
      <div className="g-stack">
        <VocabularyEditor
          value={vocab}
          onChange={(v) => {
            setVocab(v)
            setDirty(true)
          }}
        />
        <p className="g-lede">
          What this list picks from. Adding is always safe; removing one leaves past entries with the label they were
          logged under.
        </p>
        {dirty && (
          <Btn variant="primary" onClick={save}>
            Save choices
          </Btn>
        )}
      </div>
    </Section>
  )
}
