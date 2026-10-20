// A time tracker's categories (P6.4; data-map §6.7): one field per category,
// in order, each with Move up, Move down and Remove (with Undo), then "Add a
// category". The same editor serves New tracker and a tracker's settings;
// edits wait for the page's Save, which trims them and drops a blank or a
// repeat (utils/trackerDraft.js#cleanCategories), so each row says first what
// would be dropped. At most 64 categories of up to 40 characters.
//
// Renaming a category does not rewrite past sessions: they keep the name
// they were logged with, and the row says so once there are sessions.
import { useId, useRef, useState } from 'react'
import { Button, Field, FieldLabel, IconButton, Icons } from '../../../ui'
import { pushToast } from '../../../state/toastStore.js'
import { useStableRowIds } from '../../../hooks/useStableRowIds.js'
import { CATEGORY_MAX_CHARS, canAddCategory, categoryIssues, moveCategory, removeCategory, renameCategory, restoreCategory } from '../../../utils/timeTracking.js'
import s from './Form.module.css'

const EXAMPLES = ['Fiction', 'Non-fiction', 'Practice', 'Work']

/**
 * @param {{ words: string[], onChange: (words: string[]) => void, hint?: string, sessions?: number }} props
 *   `sessions`: how many sessions are logged (0 in New tracker)
 */
export default function CategoryEditor({ words = [], onChange, hint, sessions = 0 }) {
  const rows = useStableRowIds(words)
  const boxRef = useRef(null)
  const latest = useRef(words)
  latest.current = words
  const issues = categoryIssues(words)
  const headId = useId()
  // A move keeps focus on its button; this says where the category went.
  const [said, setSaid] = useState('')

  // Focus the field at a row index once the list has re-rendered (or Add when there is none).
  const focusAt = (i) =>
    requestAnimationFrame(() => {
      const inputs = boxRef.current?.querySelectorAll('ol input') || []
      const el = inputs[Math.max(0, Math.min(i, inputs.length - 1))]
      if (el) el.focus()
      else boxRef.current?.querySelector('button')?.focus()
    })
  const add = () => {
    if (!canAddCategory(words)) return
    rows.onAdd()
    onChange([...words, ''])
    focusAt(words.length)
  }
  const move = (i, dir) => {
    const j = i + dir
    if (j < 0 || j >= words.length) return
    rows.onMove(i, j)
    onChange(moveCategory(words, i, dir))
    setSaid(`${String(words[i] || '').trim() || `Category ${i + 1}`} moved to ${j + 1} of ${words.length}.`)
  }
  const remove = (i) => {
    const { list, removed, index } = removeCategory(words, i)
    if (removed == null) return
    rows.onRemove(i)
    onChange(list)
    focusAt(i)
    const name = String(removed).trim()
    if (name) {
      pushToast(`Removed ${name}`, 'info', 6000, {
        label: 'Undo',
        onAction: () => {
          const cur = latest.current
          const back = restoreCategory(cur, removed, index)
          if (back.length === cur.length) return
          // The restored row takes a fresh id, moved to its old place.
          rows.onAdd()
          rows.onMove(cur.length, Math.min(index, cur.length))
          onChange(back)
        },
      })
    }
  }

  const note = [hint, sessions > 0 ? 'Renaming one keeps past sessions under the old name.' : ''].filter(Boolean).join(' ')

  return (
    <div className={s.group} ref={boxRef}>
      <FieldLabel id={headId}>Categories</FieldLabel>
      {note && <p className={s.note}>{note}</p>}
      {words.length > 0 && (
        <ol className={s.list} aria-labelledby={headId}>
          {words.map((w, i) => {
            const id = rows.ids[i]
            const n = i + 1
            const name = String(w || '').trim() || `Category ${n}`
            return (
              <li key={id} className={s.stepRow}>
                <Field
                  label={`Category ${n}`}
                  value={w}
                  maxLength={CATEGORY_MAX_CHARS + 20}
                  placeholder={EXAMPLES.find((e) => !words.some((x) => String(x).trim().toLowerCase() === e.toLowerCase())) || 'A category'}
                  autoComplete="off"
                  error={issues[i] || undefined}
                  onChange={(e) => onChange(renameCategory(words, i, e.target.value))}
                  onKeyDown={(e) => {
                    // Enter on the last row adds the next; it never submits the page.
                    if (e.key === 'Enter') {
                      e.preventDefault()
                      if (i === words.length - 1 && String(w).trim()) add()
                    }
                  }}
                />
                <IconButton label={`Move ${name} up`} variant="bare" icon={<Icons.chevronDown size={18} className={s.up} />} aria-disabled={i === 0 || undefined} onClick={() => move(i, -1)} />
                <IconButton label={`Move ${name} down`} variant="bare" icon={<Icons.chevronDown size={18} />} aria-disabled={i === words.length - 1 || undefined} onClick={() => move(i, 1)} />
                <IconButton label={`Remove ${name}`} variant="bare" icon={<Icons.close size={18} />} onClick={() => remove(i)} />
              </li>
            )
          })}
        </ol>
      )}
      {canAddCategory(words) ? (
        <div>
          <Button variant="outline" size="sm" icon={<Icons.plus size={16} />} onClick={add}>
            Add a category
          </Button>
        </div>
      ) : (
        <p className={s.note}>That's 64, the most a tracker holds.</p>
      )}
      <p className="sr" role="status">
        {said}
      </p>
    </div>
  )
}
