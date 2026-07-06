import { useState, useEffect } from 'react'
import { ChevronDown, ChevronRight } from 'lucide-react'
import { CategoryEditor } from './TimeInputConfig.jsx'
import { updateTracker } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'

// Post-create edit surface for a Time tracker's categories (the session
// buckets offered when the clock starts). Adding is always safe; removing one
// doesn't rewrite past sessions (they keep their stored label) — mirrors
// ListConfigSettings' vocabulary editor.
export default function TimeConfigSettings({ tracker }) {
  const [open, setOpen] = useState(false)
  const [cats, setCats] = useState(() => tracker.value?.categories || [])
  const [dirty, setDirty] = useState(false)

  useEffect(() => {
    setCats(tracker.value?.categories || [])
    setDirty(false)
    setOpen(false)
  }, [tracker.uri])

  const save = () => {
    const clean = (cats || []).map((c) => (c || '').trim()).filter(Boolean)
    updateTracker(tracker, { categories: clean.length ? clean : undefined })
    setDirty(false)
    pushToast('Saved', 'success')
  }

  return (
    <div className="field">
      <button type="button" className="adv-toggle" onClick={() => setOpen((o) => !o)} aria-expanded={open}>
        {open ? <ChevronDown size={16} /> : <ChevronRight size={16} />}
        <span className="grow" style={{ textAlign: 'left' }}>
          Categories
        </span>
      </button>
      {open && (
        <div className="stack" style={{ gap: 12, marginTop: 8 }}>
          <CategoryEditor
            value={cats}
            onChange={(v) => {
              setCats(v)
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
