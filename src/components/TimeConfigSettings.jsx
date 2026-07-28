import { useState, useEffect } from 'react'
import { CategoryEditor } from './TimeInputConfig.jsx'
import Section from './grain/Section.jsx'
import Btn from './grain/Btn.jsx'
import { updateTracker } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'

// Post-create edit surface for a Time tracker's categories (the session
// buckets offered when the clock starts). Adding is always safe; removing one
// doesn't rewrite past sessions (they keep their stored label) — mirrors
// ListConfigSettings' vocabulary editor.
//
// GRAIN: flat — the buckets are rows, on screen, from the first second.
export default function TimeConfigSettings({ tracker }) {
  const [cats, setCats] = useState(() => tracker.value?.categories || [])
  const [dirty, setDirty] = useState(false)

  useEffect(() => {
    setCats(tracker.value?.categories || [])
    setDirty(false)
  }, [tracker.uri])

  const save = () => {
    const clean = (cats || []).map((c) => (c || '').trim()).filter(Boolean)
    updateTracker(tracker, { categories: clean.length ? clean : undefined })
    setDirty(false)
    pushToast('Saved', 'success')
  }

  return (
    <Section label="Categories">
      <div className="g-stack">
        <CategoryEditor
          value={cats}
          onChange={(v) => {
            setCats(v)
            setDirty(true)
          }}
        />
        <p className="g-lede">
          The buckets a session can be filed under when the clock starts. Removing one leaves past sessions with the
          label they were recorded under.
        </p>
        {dirty && (
          <Btn variant="primary" onClick={save}>
            Save categories
          </Btn>
        )}
      </div>
    </Section>
  )
}
