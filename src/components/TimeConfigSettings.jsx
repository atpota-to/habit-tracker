import { useMemo, useRef, useState } from 'react'
import PageFrame from './PageFrame.jsx'
import Row from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import { TextInput } from './mt/Field.jsx'
import { useClosePage } from '../hooks/useClosePage.js'
import { recordPathForUri } from '../utils/sheetRoutes.js'
import { labelOf, TINTS } from '../utils/labels.js'
import { formatDuration } from '../utils/duration.js'
import { categoryRows, goalWords, plural } from '../utils/trackSettingsView.js'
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
 * past that they repeat, and the add row says so.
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
 * The bar reads "‹ Settings · CATEGORIES · READING TIME" with the Save word at
 * the right; the dock's action row is the sheet's old foot — the category and
 * session count at the left, "Save categories" (or "Done" while nothing has
 * changed) under the thumb at the right. The draft lives on this page:
 * leaving by ‹ Settings discards it, saving writes the record and goes back.
 *
 * @param {object} tracker
 * @param {Array} [entries]   the track's sessions (RecordEdit passes them)
 * @param {string} [uri]      the track's at-uri (defaults to tracker.uri)
 */
export function CategoriesEditor({ tracker, entries: given, uri }) {
  const { entriesByTracker } = useTrackers()
  const entries = given ?? (entriesByTracker[tracker.uri] || [])
  const close = useClosePage(recordPathForUri(uri || tracker.uri, 'edit'))
  const stored = useMemo(() => tracker.value?.categories || [], [tracker.value?.categories])

  const [cats, setCats] = useState(stored)
  const [renaming, setRenaming] = useState(null)
  const [text, setText] = useState('')
  const addRef = useRef(null)

  const stats = useMemo(() => categoryRows({ value: { categories: cats } }, entries), [cats, entries])
  const label = labelOf(tracker) || 'grey'
  const dirty = JSON.stringify(cats) !== JSON.stringify(stored)

  const save = () => {
    const clean = cats.map((c) => clampLabel(c).trim()).filter(Boolean)
    updateTracker(tracker, { categories: clean.length ? clean : undefined })
    pushToast('Categories saved')
    close()
  }

  const move = (i, dir) => {
    const j = i + dir
    if (j < 0 || j >= cats.length) return
    const next = cats.slice()
    ;[next[i], next[j]] = [next[j], next[i]]
    setCats(next)
    // The open rename follows the ROW, not the index it used to sit at.
    setRenaming((r) => (r === i ? j : r === j ? i : r))
  }
  const rename = (i, value) => setCats(cats.map((c, j) => (j === i ? clampLabel(value) : c)))
  const remove = (i) => {
    setCats(cats.filter((_, j) => j !== i))
    setRenaming(null)
  }
  const add = () => {
    const t = clampLabel(text).trim()
    if (!t || cats.includes(t) || cats.length >= MAX_CATEGORIES) {
      setText('')
      return
    }
    setCats([...cats, t])
    setText('')
    addRef.current?.focus()
  }

  const foot = (
    <>
      <span className="mt-meta mt-dim">
        {plural(cats.length, 'category', 'categories')} · {plural(entries.length, 'session', 'sessions')}
      </span>
      <Btn onClick={dirty ? save : close}>{dirty ? 'Save categories' : 'Done'}</Btn>
    </>
  )

  return (
    <PageFrame
      title={`Categories · ${tracker.value?.name || 'Track'}`}
      back="Settings"
      onClose={close}
      right={
        // Dim until there is something to save: a disabled word must read as one.
        <button type="button" className={dirty ? 'mt-s' : 'mt-s mt-dim'} onClick={save} disabled={!dirty}>
          Save
        </button>
      }
      foot={foot}
      tabs={false}
    >
      <p className="mt-copy mt-dim">
        Every session is filed under one. Each category is a tint of the track’s label, so the lane shows what the
        time went to.
      </p>

      <div className="mt-gb-head mt-mt-3">
        <span>This week in the lane</span>
        <span>{stats.weekTotal ? formatDuration(stats.weekTotal) : 'nothing yet'}</span>
      </div>
      <div className="mt-catbar">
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

      <div className="mt-gb-head mt-mt-3">
        <span>Categories · in tint order</span>
        <span>move to reorder</span>
      </div>
      <div className="mt-group">
        {cats.map((c, i) => {
          const s = stats.rows[i] || { sessions: 0, seconds: 0, tint: 1, tintWord: 'full tint' }
          const open = renaming === i
          return (
            <div className="mt-cat" key={`${c}-${i}`}>
              <span className="mt-cat-move">
                <button
                  type="button"
                  className="mt-word"
                  onClick={() => move(i, -1)}
                  disabled={i === 0}
                  aria-label={`Move ${c} up`}
                >
                  up
                </button>
                <button
                  type="button"
                  className="mt-word"
                  onClick={() => move(i, 1)}
                  disabled={i === cats.length - 1}
                  aria-label={`Move ${c} down`}
                >
                  down
                </button>
              </span>
              <span
                className="mt-cat-tint"
                data-label={label}
                style={{ '--mt-tint': s.tint }}
                aria-hidden="true"
              />
              <span className="mt-cat-name">
                {open ? (
                  <TextInput
                    value={c}
                    onChange={(val) => rename(i, val)}
                    onKeyDown={(e) => {
                      if (e.key === 'Enter') {
                        e.preventDefault()
                        setRenaming(null)
                      }
                    }}
                    label={`Name of category ${i + 1}`}
                    autoFocus
                  />
                ) : (
                  <>
                    <span className="mt-cat-n">{c}</span>
                    <span className="mt-cat-s">
                      {s.tintWord} · {plural(s.sessions, 'session', 'sessions')}
                    </span>
                  </>
                )}
              </span>
              <span className="mt-s mt-nowrap">{s.seconds ? formatDuration(s.seconds) : ''}</span>
              <span className="mt-cat-acts">
                <button
                  type="button"
                  className="mt-btn--text"
                  onClick={() => setRenaming(open ? null : i)}
                  aria-expanded={open}
                  aria-label={open ? `Done renaming ${c}` : `Rename ${c}`}
                >
                  {open ? 'Done' : 'Rename'}
                </button>
                {open ? (
                  <button type="button" className="mt-btn--text" onClick={() => remove(i)} aria-label={`Remove ${c}`}>
                    Remove
                  </button>
                ) : null}
              </span>
            </div>
          )
        })}

        <div className="mt-cat mt-cat--add">
          <span className="mt-cat-move" />
          <span aria-hidden="true" />
          <span className="mt-cat-name">
            <TextInput
              ref={addRef}
              value={text}
              onChange={setText}
              onKeyDown={(e) => {
                if (e.key === 'Enter') {
                  e.preventDefault()
                  add()
                }
              }}
              label="New category"
              placeholder="Add a category"
            />
          </span>
          <span className="mt-meta mt-dim mt-nowrap">up to six tints</span>
          <span className="mt-cat-acts">
            <Btn variant="line" size="s" onClick={add} disabled={!text.trim()}>
              Add
            </Btn>
          </span>
        </div>
      </div>

      <div className="mt-group mt-tset-group mt-mt-3">
        <Row k="Start with" v="The last one used" />
        <Row
          k="Switch mid-session"
          v="Splits the clip"
          note="Switching category while the clock runs stops the session and starts a new one, so each clip keeps the category it was recorded under."
        />
        <Row k="Goal" v={goalWords(tracker)} note="Sessions are summed per day. Set it in the Goal section." />
      </div>

      <p className="mt-copy mt-dim mt-mt-2">
        Removing a category keeps its sessions; they read as uncategorised in the lane’s plain tint.
      </p>
    </PageFrame>
  )
}
