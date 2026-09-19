import { useState } from 'react'
import { Plus, X, ChevronUp, ChevronDown, Link2 } from 'lucide-react'
import LinkedTrackerPicker from './LinkedTrackerPicker.jsx'
import Btn from './grain/Btn.jsx'
import Chip from './grain/Chip.jsx'
import { Group } from './grain/Row.jsx'
import { generateRkey } from '../utils/tid.js'

// Builds a project's milestone list — a mix of MANUAL checklist items and LINKED
// milestones that backlink a goal-carrying tracker (auto-completing, derived at
// read time). Controlled: `milestones` is an array of draft rows
// { id, title, trackerUri? }; `onChange(next)`. `excludeUris` is passed to the
// linked picker (the project's own uri + already-linked trackers). Serialization
// to lexicon #milestone (adding `done`/`order`, stripping `done` from linked rows)
// happens in the caller (create sheet / settings).
//
// Grain: every milestone is a 2-unit row whose title cell IS the input. No cards,
// no drag widget — reorder is two hairline buttons on the row itself.
export default function ProjectMilestoneBuilder({ milestones, onChange, excludeUris = [], owner = null }) {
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
    <div className="g-stack">
      {rows.length > 0 && (
        <Group>
          {rows.map((m, i) => (
            <div className="g-u2" key={m.id}>
              <div className="g-row g-row--pe">
                {m.trackerUri && (
                  <span className="g-row-icon" aria-label="Linked milestone">
                    <Link2 size={14} />
                  </span>
                )}
                <input
                  className="g-jot-in g-grow"
                  style={{ minHeight: 0, padding: 0 }}
                  value={m.title}
                  onChange={(e) => rename(m.id, e.target.value)}
                  placeholder="Milestone"
                  maxLength={200}
                  aria-label="Milestone title"
                />
                <Btn
                  iconOnly
                  size="sm"
                  variant="quiet"
                  icon={<ChevronUp size={15} />}
                  ariaLabel="Move up"
                  disabled={i === 0}
                  onClick={() => move(i, -1)}
                />
                <Btn
                  iconOnly
                  size="sm"
                  variant="quiet"
                  icon={<ChevronDown size={15} />}
                  ariaLabel="Move down"
                  disabled={i === rows.length - 1}
                  onClick={() => move(i, 1)}
                />
                <Btn
                  iconOnly
                  size="sm"
                  variant="quiet"
                  icon={<X size={15} />}
                  ariaLabel="Remove milestone"
                  onClick={() => remove(m.id)}
                />
              </div>
            </div>
          ))}
        </Group>
      )}

      <div className="g-inline">
        <input
          className="g-input g-grow"
          value={text}
          onChange={(e) => setText(e.target.value)}
          onKeyDown={(e) => e.key === 'Enter' && (e.preventDefault(), addManual())}
          placeholder="Add a milestone"
          maxLength={200}
          aria-label="Add a milestone"
        />
        <Btn iconOnly icon={<Plus size={16} />} ariaLabel="Add milestone" onClick={addManual} disabled={!text.trim()} />
      </div>

      <div>
        <Chip ghost onClick={() => setLinking((o) => !o)} aria-expanded={linking} icon={<Link2 size={13} />}>
          {linking ? 'Cancel link' : 'Link a tracker as a milestone'}
        </Chip>
      </div>
      {linking && <LinkedTrackerPicker onPick={addLinked} excludeUris={[...excludeUris, ...linkedUris]} owner={owner} />}
      <p className="g-lede">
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
