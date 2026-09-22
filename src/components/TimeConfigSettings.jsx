import { useMemo, useState } from 'react'
import PageFrame from './PageFrame.jsx'
import Row, { Section } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Field, { TextInput } from './mt/Field.jsx'
import Reorder, { ReorderWord } from './mt/Reorder.jsx'
import AddRow from './mt/AddRow.jsx'
import { useClosePage } from '../hooks/useClosePage.js'
import { recordPathForUri } from '../utils/sheetRoutes.js'
import { labelOf, TINTS } from '../utils/labels.js'
import { formatDuration } from '../utils/duration.js'
import { categoryRows, plural } from '../utils/trackSettingsView.js'
import { updateTracker, useTrackers } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'

/**
 * A time track's categories — one row on the settings screen, and the editor
 * PAGE it links to (`/…/edit/categories`, Settings-Categories.dc.html; hosted
 * by RecordEdit through RecordEditSection).
 *
 * Every session is filed under one category, and each category is a TINT of
 * the track's own tape label (`utils/labels.js#TINTS`), so the lane shows
 * where the time went without inventing a second palette. Six tints exist;
 * past that they repeat.
 *
 * Nothing locks: removing a category keeps its sessions, which simply read as
 * uncategorised afterwards. The note says that instead of blocking it.
 */
const MAX_CATEGORIES = 64
const clampLabel = (s) => Array.from(String(s || '')).slice(0, 40).join('')

/** The Categories row of the settings page: it opens the editor page. */
export default function TimeConfigSettings({ tracker }) {
  const stored = tracker.value?.categories || []
  const rowValue = stored.length ? stored.join(' · ') : 'None yet — sessions file as uncategorised'

  return (
    <Row
      k="Categories"
      v={rowValue}
      t="›"
      to={recordPathForUri(tracker.uri, 'edit/categories')}
      ariaLabel="Edit the categories"
    />
  )
}

/**
 * The categories editor as a PAGE — `/…/edit/categories` (RecordEditSection).
 *
 * On a phone the dock's action row is the whole bar — "‹ Settings" as the
 * way out and "Save categories" (or "Done" while nothing has changed) as the
 * ink primary under the thumb; the category and session count is a dim
 * reading the phone bar drops and the desk foot keeps, and the top bar
 * carries only "CATEGORIES · READING TIME". There is one Save: the draft
 * lives on this page, leaving by ‹ Settings discards it, saving writes the
 * record and goes back.
 *
 * The run reads clean (docs/multitrack.md §C.4): tint, name, its session
 * count, this week's time, and one word, `Edit`, which opens the rename and
 * Remove in place under the row. The order is the `Reorder` word at the
 * section head (mt/Reorder.jsx): press a row and drag it. Adding is the
 * `+ Add a category` row at the foot of the run (mt/AddRow.jsx).
 *
 * @param {object} tracker
 * @param {Array} [entries]   the track's sessions (RecordEdit passes them)
 * @param {string} [uri]      the track's at-uri (defaults to tracker.uri)
 */
let seq = 0
const rowsOf = (names) => names.map((name) => ({ id: `c${++seq}`, name }))

export function CategoriesEditor({ tracker, entries: given, uri }) {
  const { entriesByTracker } = useTrackers()
  const entries = given ?? (entriesByTracker[tracker.uri] || [])
  const close = useClosePage(recordPathForUri(uri || tracker.uri, 'edit'))
  const stored = useMemo(() => tracker.value?.categories || [], [tracker.value?.categories])

  // Rows carry an identity of their own so the element (and an open rename)
  // follows a row when it moves; the record only ever sees the names.
  const [rows, setRows] = useState(() => rowsOf(stored))
  const [editing, setEditing] = useState(null)
  const [reordering, setReordering] = useState(false)
  const cats = useMemo(() => rows.map((r) => r.name), [rows])

  const stats = useMemo(() => categoryRows({ value: { categories: cats } }, entries), [cats, entries])
  const label = labelOf(tracker) || 'grey'
  const dirty = JSON.stringify(cats) !== JSON.stringify(stored)

  const save = () => {
    const clean = cats.map((c) => clampLabel(c).trim()).filter(Boolean)
    updateTracker(tracker, { categories: clean.length ? clean : undefined })
    pushToast('Categories saved')
    close()
  }

  const move = (from, to) => {
    setRows((rs) => {
      const next = rs.slice()
      const [r] = next.splice(from, 1)
      next.splice(to, 0, r)
      return next
    })
  }
  const rename = (id, value) => setRows((rs) => rs.map((r) => (r.id === id ? { ...r, name: clampLabel(value) } : r)))
  const remove = (id) => {
    setRows((rs) => rs.filter((r) => r.id !== id))
    setEditing(null)
  }
  const add = (text) => {
    const t = clampLabel(text).trim()
    if (!t || cats.includes(t) || rows.length >= MAX_CATEGORIES) return false
    setRows((rs) => [...rs, ...rowsOf([t])])
    return true
  }
  const toggleReorder = () => {
    setEditing(null)
    setReordering((v) => !v)
  }

  const foot = (
    <>
      <span className="mt-meta mt-dim">
        {plural(rows.length, 'category', 'categories')} · {plural(entries.length, 'session', 'sessions')}
      </span>
      <Btn onClick={dirty ? save : close}>{dirty ? 'Save categories' : 'Done'}</Btn>
    </>
  )

  return (
    <PageFrame
      title={`Categories · ${tracker.value?.name || 'Track'}`}
      back="Settings"
      onClose={close}
      foot={foot}
      tabs={false}
    >
      <div className="mt-gb-head">
        <span>This week</span>
        <span>{stats.weekTotal ? formatDuration(stats.weekTotal) : 'nothing yet'}</span>
      </div>
      <div className="mt-catbar" aria-hidden="true">
        {stats.rows
          .filter((r) => r.pct > 0)
          .map((r, i) => (
            <span
              key={r.label}
              className="mt-catbar-seg"
              data-label={label}
              style={{ width: `${Math.round(r.pct * 100)}%`, '--mt-tint': TINTS[Math.min(i, TINTS.length - 1)] }}
            />
          ))}
      </div>

      <Section
        label="Categories"
        action={<ReorderWord on={reordering} onToggle={toggleReorder} count={rows.length} />}
        className="mt-mt-3"
      >
        <Reorder active={reordering} count={rows.length} onMove={move} label="Categories" className="mt-group">
          {(rowProps) => (
            <>
              {rows.map((r, i) => {
                const s = stats.rows[i] || { sessions: 0, seconds: 0, tint: 1 }
                const open = editing === r.id
                return (
                  <div key={r.id}>
                    <div className="mt-cat" {...rowProps(i, r.name)}>
                      <span className="mt-cat-tint" data-label={label} style={{ '--mt-tint': s.tint }} aria-hidden="true" />
                      <span className="mt-cat-name">
                        <span className="mt-cat-n">{r.name}</span>
                        <span className="mt-cat-s">{plural(s.sessions, 'session', 'sessions')}</span>
                      </span>
                      <span className="mt-s mt-nowrap">{s.seconds ? formatDuration(s.seconds) : ''}</span>
                      {reordering ? (
                        <span aria-hidden="true" />
                      ) : (
                        <button
                          type="button"
                          className="mt-btn--text"
                          onClick={() => setEditing(open ? null : r.id)}
                          aria-expanded={open}
                          aria-label={open ? `Done editing ${r.name}` : `Edit ${r.name}`}
                        >
                          {open ? 'Done' : 'Edit'}
                        </button>
                      )}
                    </div>
                    {open ? (
                      <div className="mt-fld-x">
                        <Field k="Name">
                          <TextInput
                            value={r.name}
                            onChange={(val) => rename(r.id, val)}
                            onKeyDown={(e) => {
                              if (e.key === 'Enter') {
                                e.preventDefault()
                                setEditing(null)
                              }
                            }}
                            label="Category name"
                            maxLength={40}
                            autoFocus
                            data-tap-focus="true"
                          />
                        </Field>
                        <div className="mt-mt-2">
                          <Btn variant="text" onClick={() => remove(r.id)} ariaLabel={`Remove ${r.name}`}>
                            Remove this category
                          </Btn>
                        </div>
                      </div>
                    ) : null}
                  </div>
                )
              })}
              {reordering ? null : (
                <AddRow
                  label="+ Add a category"
                  placeholder="Deep work"
                  onAdd={add}
                  maxLength={40}
                  disabled={rows.length >= MAX_CATEGORIES}
                  full={`${MAX_CATEGORIES} is the most`}
                />
              )}
            </>
          )}
        </Reorder>
      </Section>

      <p className="mt-note mt-mt-2">Removing a category keeps its sessions.</p>
    </PageFrame>
  )
}
