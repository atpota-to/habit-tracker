import { useState } from 'react'
import { Plus, X, ChevronUp, ChevronDown, Link2 } from 'lucide-react'
import LinkedTrackerPicker from './LinkedTrackerPicker.jsx'
import { generateRkey } from '../utils/tid.js'

// Builds a project's milestone list — a mix of MANUAL checklist items and LINKED
// milestones that backlink a goal-carrying tracker (auto-completing, derived at
// read time). Controlled: `milestones` is an array of draft rows
// { id, title, trackerUri? }; `onChange(next)`. `excludeUris` is passed to the
// linked picker (the project's own uri + already-linked trackers). Serialization
// to lexicon #milestone (adding `done`/`order`, stripping `done` from linked rows)
// happens in the caller (create sheet / settings).
export default function ProjectMilestoneBuilder({ milestones, onChange, excludeUris = [] }) {
  const rows = milestones || []
  const [text, setText] = useState('')
  const [linking, setLinking] = useState(false)

  const addManual = () => {
    const t = text.trim()
    if (!t) return
    onChange([...rows, { id: generateRkey(), title: t }])
    setText('')
  }
  const addLinked = (tracker) => {
    onChange([...rows, { id: generateRkey(), title: tracker.value?.name || 'Linked goal', trackerUri: tracker.uri }])
    setLinking(false)
  }
  const rename = (id, title) => onChange(rows.map((m) => (m.id === id ? { ...m, title } : m)))
  const remove = (id) => onChange(rows.filter((m) => m.id !== id))
  const move = (i, dir) => {
    const j = i + dir
    if (j < 0 || j >= rows.length) return
    const next = rows.slice()
    ;[next[i], next[j]] = [next[j], next[i]]
    onChange(next)
  }

  const linkedUris = rows.map((m) => m.trackerUri).filter(Boolean)

  return (
    <div className="stack" style={{ gap: 10 }}>
      {rows.length > 0 && (
        <div className="stack" style={{ gap: 6 }}>
          {rows.map((m, i) => (
            <div className="ms-build-row" key={m.id}>
              {m.trackerUri && <Link2 size={14} className="muted" aria-label="Linked milestone" />}
              <input className="input grow" value={m.title} onChange={(e) => rename(m.id, e.target.value)} placeholder="Milestone" maxLength={200} />
              <div className="field-move-col">
                <button className="vocab-move" type="button" onClick={() => move(i, -1)} disabled={i === 0} aria-label="Move up">
                  <ChevronUp size={14} />
                </button>
                <button className="vocab-move" type="button" onClick={() => move(i, 1)} disabled={i === rows.length - 1} aria-label="Move down">
                  <ChevronDown size={14} />
                </button>
              </div>
              <button className="btn btn-icon btn-ghost" type="button" onClick={() => remove(m.id)} aria-label="Remove milestone">
                <X size={15} />
              </button>
            </div>
          ))}
        </div>
      )}

      <div className="row" style={{ gap: 8 }}>
        <input
          className="input grow"
          value={text}
          onChange={(e) => setText(e.target.value)}
          onKeyDown={(e) => e.key === 'Enter' && (e.preventDefault(), addManual())}
          placeholder="Add a milestone"
        />
        <button className="btn" type="button" onClick={addManual} disabled={!text.trim()}>
          <Plus size={16} />
        </button>
      </div>

      <button type="button" className="chip chip-ghost" onClick={() => setLinking((o) => !o)} aria-expanded={linking}>
        <Link2 size={13} /> {linking ? 'Cancel link' : 'Link a tracker as a milestone'}
      </button>
      {linking && <LinkedTrackerPicker onPick={addLinked} excludeUris={[...excludeUris, ...linkedUris]} />}
      <p className="tiny muted" style={{ margin: 0 }}>
        Linked milestones auto-complete when the linked tracker’s goal is met. Manual ones you tick off yourself.
      </p>
    </div>
  )
}

// Draft milestone rows → lexicon #milestone[]. Manual rows persist done:false;
// linked rows (trackerUri set) NEVER carry done (completion is derived).
export function serializeMilestones(rows) {
  return (rows || [])
    .filter((m) => (m.title || '').trim() || m.trackerUri)
    .map((m, i) => {
      const base = { id: m.id || generateRkey(), title: (m.title || '').trim() || 'Milestone', order: i }
      if (m.trackerUri) return { ...base, trackerUri: m.trackerUri }
      return { ...base, done: false }
    })
}
