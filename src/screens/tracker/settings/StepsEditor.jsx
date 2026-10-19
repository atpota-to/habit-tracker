// A project's steps: one field per step, in order, with Move up, Move down
// and Remove, then "Add a step". A step linked to another tracker finishes
// itself when that tracker's goal is met, so it is shown, not typed.
import { useRef } from 'react'
import { Button, Field, IconButton, Icons } from '../../../ui'
import { generateRkey } from '../../../utils/tid.js'
import s from './Form.module.css'

export const MAX_STEPS = 100

/**
 * @param {{ steps: Array<{ id, title, trackerUri?, done? }>, onChange: Function,
 *   linkedName?: (uri: string) => string }} props
 */
export default function StepsEditor({ steps = [], onChange, linkedName = () => 'another tracker' }) {
  const refs = useRef({})
  const focusRow = (id) => requestAnimationFrame(() => refs.current[id]?.focus())
  const set = (i, p) => onChange(steps.map((m, j) => (j === i ? { ...m, ...p } : m)))
  const move = (i, dir) => {
    const j = i + dir
    if (j < 0 || j >= steps.length) return
    const next = [...steps]
    ;[next[i], next[j]] = [next[j], next[i]]
    onChange(next)
  }
  const remove = (i) => {
    const next = steps.filter((_, j) => j !== i)
    onChange(next)
    const to = next[i] || next[i - 1]
    if (to) focusRow(to.id)
  }
  const add = () => {
    const row = { id: generateRkey(), title: '' }
    onChange([...steps, row])
    focusRow(row.id)
  }

  return (
    <div className={s.tight}>
      <ol className={s.list} aria-label="Steps">
        {steps.map((m, i) => {
          const n = i + 1
          const name = (m.title || '').trim() || `Step ${n}`
          return (
            <li key={m.id} className={s.stepRow}>
              <Field
                ref={(el) => {
                  refs.current[m.id] = el
                }}
                label={`Step ${n}`}
                value={m.title || ''}
                maxLength={200}
                placeholder={n === 1 ? 'Plan it' : 'Next step'}
                autoComplete="off"
                readOnly={!!m.trackerUri}
                hint={m.trackerUri ? `Linked to ${linkedName(m.trackerUri)}. It finishes when that goal is met.` : m.done ? 'Done' : undefined}
                onChange={(e) => set(i, { title: e.target.value })}
                onKeyDown={(e) => {
                  // Enter on the last step adds the next one; never submits the page.
                  if (e.key === 'Enter') {
                    e.preventDefault()
                    if (i === steps.length - 1 && (m.title || '').trim()) add()
                  }
                }}
              />
              <IconButton label={`Move ${name} up`} variant="bare" icon={<Icons.chevronDown size={18} className={s.up} />} aria-disabled={i === 0 || undefined} onClick={() => move(i, -1)} />
              <IconButton label={`Move ${name} down`} variant="bare" icon={<Icons.chevronDown size={18} />} aria-disabled={i === steps.length - 1 || undefined} onClick={() => move(i, 1)} />
              <IconButton label={`Remove ${name}`} variant="bare" icon={<Icons.close size={18} />} aria-disabled={steps.length <= 1 || undefined} onClick={() => steps.length > 1 && remove(i)} />
            </li>
          )
        })}
      </ol>
      {steps.length < MAX_STEPS && (
        <div>
          <Button variant="outline" size="sm" icon={<Icons.plus size={16} />} onClick={add}>
            Add a step
          </Button>
        </div>
      )}
    </div>
  )
}
