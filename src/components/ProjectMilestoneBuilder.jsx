import { useState } from 'react'
import LinkedTrackerPicker from './LinkedTrackerPicker.jsx'
import Btn from './mt/Btn.jsx'
import { TextInput } from './mt/Field.jsx'
import Reorder, { ReorderWord } from './mt/Reorder.jsx'
import AddRow from './mt/AddRow.jsx'
import { generateRkey } from '../utils/tid.js'

/**
 * A project's steps — a mix of MANUAL items you tick off and LINKED ones that
 * backlink a goal-carrying track and complete themselves (derived at read
 * time, never stored). Controlled: `milestones` is an array of draft rows
 * `{ id, title, trackerUri? }`, `onChange(next)`. `excludeUris` keeps the
 * project itself and already-linked tracks out of the picker, and `owner` is
 * the record that will store the linked URI — only tracks in the SAME repo are
 * offered, so a public project can never name a track in a private space
 * (docs/SPACES.md's leak rule).
 *
 * MULTITRACK: a row per step — the title as the row's own input, a LINKED
 * tag where one is linked, and Remove; the order is the `Reorder` word over
 * the run (mt/Reorder.jsx) and adding is the `+ Add a step` row at its foot
 * (mt/AddRow.jsx). Serialization to `#milestone` (order, and `done` only on
 * manual rows) is below.
 */
export default function ProjectMilestoneBuilder({ milestones, onChange, excludeUris = [], owner = null }) {
  const rows = milestones || []
  const [linking, setLinking] = useState(false)
  const [reordering, setReordering] = useState(false)

  const addManual = (text) => {
    const t = text.trim()
    if (!t) return false
    onChange([...rows, { id: generateRkey(), title: t }])
    return true
  }
  const addLinked = (tracker) => {
    onChange([...rows, { id: generateRkey(), title: tracker.value?.name || 'Linked goal', trackerUri: tracker.uri }])
    setLinking(false)
  }
  const rename = (id, title) => onChange(rows.map((m) => (m.id === id ? { ...m, title } : m)))
  const remove = (id) => onChange(rows.filter((m) => m.id !== id))
  const move = (from, to) => {
    const next = rows.slice()
    const [m] = next.splice(from, 1)
    next.splice(to, 0, m)
    onChange(next)
  }

  const linkedUris = rows.map((m) => m.trackerUri).filter(Boolean)

  return (
    <div className="mt-ed">
      {rows.length > 1 ? (
        <div className="mt-run-head">
          <span className="mt-caps--s">Steps</span>
          <ReorderWord on={reordering} onToggle={() => setReordering((v) => !v)} count={rows.length} />
        </div>
      ) : null}
      <Reorder active={reordering} count={rows.length} onMove={move} label="Steps" className="mt-group">
        {(rowProps) => (
          <>
            {rows.map((m, i) => {
              const name = (m.title || '').trim() || `Step ${i + 1}`
              return (
                <div className="mt-ed-row" key={m.id} {...rowProps(i, name)}>
                  <TextInput
                    value={m.title}
                    onChange={(v) => rename(m.id, v)}
                    label={`Step ${i + 1}`}
                    placeholder="Step"
                    maxLength={200}
                  />
                  <span className="mt-ed-acts">
                    {m.trackerUri ? <span className="mt-ed-tag">Linked</span> : null}
                    {reordering ? null : (
                      <Btn variant="text" size="s" onClick={() => remove(m.id)} ariaLabel={`Remove ${name}`}>
                        Remove
                      </Btn>
                    )}
                  </span>
                </div>
              )
            })}
            {reordering ? null : <AddRow label="+ Add a step" placeholder="Order the tiles" onAdd={addManual} maxLength={200} />}
          </>
        )}
      </Reorder>

      <div className="mt-ed-add">
        <Btn variant="text" size="s" onClick={() => setLinking((o) => !o)} aria-expanded={linking}>
          {linking ? 'Cancel the link' : 'Link a track as a step'}
        </Btn>
      </div>
      {linking ? (
        <LinkedTrackerPicker onPick={addLinked} excludeUris={[...excludeUris, ...linkedUris]} owner={owner} />
      ) : null}

      <p className="mt-note">
        A linked step completes itself when that track’s goal is met.
      </p>
    </div>
  )
}

/** Draft rows → lexicon `#milestone[]`. Manual rows persist `done:false`;
 *  linked rows NEVER carry `done` — their completion is derived. */
export function serializeMilestones(rows) {
  return (rows || [])
    .filter((m) => (m.title || '').trim() || m.trackerUri)
    .map((m, i) => {
      const base = { id: m.id || generateRkey(), title: (m.title || '').trim() || 'Milestone', order: i }
      if (m.trackerUri) return { ...base, trackerUri: m.trackerUri }
      return { ...base, done: false }
    })
}
