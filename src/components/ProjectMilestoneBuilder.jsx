import { useState } from 'react'
import LinkedTrackerPicker from './LinkedTrackerPicker.jsx'
import Btn from './mt/Btn.jsx'
import { TextInput } from './mt/Field.jsx'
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
 * MULTITRACK: a row per step — the move words, the title as the row's own
 * input, a LINKED tag where one is linked, and Remove. Serialization to
 * `#milestone` (order, and `done` only on manual rows) is below.
 */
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
    <div className="mt-ed">
      {rows.length > 0 ? (
        <div className="mt-group">
          {rows.map((m, i) => {
            const name = (m.title || '').trim() || `Step ${i + 1}`
            return (
              <div className="mt-ed-row" key={m.id}>
                <span className="mt-ed-move">
                  <button type="button" className="mt-word" disabled={i === 0} onClick={() => move(i, -1)} aria-label={`Move ${name} up`}>
                    Up
                  </button>
                  <button
                    type="button"
                    className="mt-word"
                    disabled={i === rows.length - 1}
                    onClick={() => move(i, 1)}
                    aria-label={`Move ${name} down`}
                  >
                    Down
                  </button>
                </span>
                <TextInput
                  value={m.title}
                  onChange={(v) => rename(m.id, v)}
                  label={`Step ${i + 1}`}
                  placeholder="Step"
                  maxLength={200}
                />
                <span className="mt-ed-acts">
                  {m.trackerUri ? <span className="mt-ed-tag">Linked</span> : null}
                  <Btn variant="text" size="s" onClick={() => remove(m.id)} ariaLabel={`Remove ${name}`}>
                    Remove
                  </Btn>
                </span>
              </div>
            )
          })}
        </div>
      ) : null}

      <div className="mt-ed-add">
        <TextInput
          value={text}
          onChange={setText}
          onKeyDown={(e) => {
            if (e.key === 'Enter') {
              e.preventDefault()
              addManual()
            }
          }}
          label="Add a step"
          placeholder="Add a step"
          maxLength={200}
        />
        <Btn variant="line" size="s" onClick={addManual} disabled={!text.trim()}>
          Add
        </Btn>
      </div>

      <div className="mt-ed-add">
        <Btn variant="text" size="s" onClick={() => setLinking((o) => !o)} aria-expanded={linking}>
          {linking ? 'Cancel the link' : 'Link a track as a step'}
        </Btn>
      </div>
      {linking ? (
        <LinkedTrackerPicker onPick={addLinked} excludeUris={[...excludeUris, ...linkedUris]} owner={owner} />
      ) : null}

      <p className="mt-note">
        A linked step completes itself when that track’s goal is met. A manual one you tick off yourself.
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
