import { useState, useEffect } from 'react'
import { ChevronDown, ChevronRight } from 'lucide-react'
import VocabularyEditor from './VocabularyEditor.jsx'
import { updateTracker } from '../state/trackerStore.js'
import { inputMethodOf } from '../constants/kinds.js'
import { pushToast } from '../state/toastStore.js'

// Post-create edit surface for a Choice list's vocabulary. Only shown for
// inputMethod=choice; note/composer lists have no config. Adding choices is always
// safe; removing one doesn't rewrite past entries (they keep their stored label).
export default function ListConfigSettings({ tracker }) {
  const [open, setOpen] = useState(false)
  const inputMethod = inputMethodOf(tracker)
  const [vocab, setVocab] = useState(() => tracker.value?.vocabulary || [])
  const [dirty, setDirty] = useState(false)

  useEffect(() => {
    setVocab(tracker.value?.vocabulary || [])
    setDirty(false)
    setOpen(false)
  }, [tracker.uri])

  if (inputMethod !== 'choice') return null

  const save = () => {
    const clean = (vocab || []).map((v) => (v || '').trim()).filter(Boolean)
    updateTracker(tracker, { vocabulary: clean.length ? clean : undefined })
    setDirty(false)
    pushToast('Saved', 'success')
  }

  return (
    <div className="field">
      <button type="button" className="adv-toggle" onClick={() => setOpen((o) => !o)} aria-expanded={open}>
        {open ? <ChevronDown size={16} /> : <ChevronRight size={16} />}
        <span className="grow" style={{ textAlign: 'left' }}>
          Choices
        </span>
      </button>
      {open && (
        <div className="stack" style={{ gap: 12, marginTop: 8 }}>
          <VocabularyEditor
            value={vocab}
            onChange={(v) => {
              setVocab(v)
              setDirty(true)
            }}
          />
          {dirty && (
            <button className="btn btn-primary" onClick={save} style={{ marginTop: 4 }}>
              Save
            </button>
          )}
        </div>
      )}
    </div>
  )
}
