import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import Row from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Sheet from './mt/Sheet.jsx'
import { TextInput } from './mt/Field.jsx'
import useEscapeClose from './settings/useEscapeClose.js'
import { labelOf, TINTS } from '../utils/labels.js'
import { formatDuration } from '../utils/duration.js'
import { categoryRows, goalWords, plural } from '../utils/trackSettingsView.js'
import { updateTracker, useTrackers } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'

/**
 * A time track's categories — one row on the settings screen, and the editor
 * it opens (Settings-Categories.dc.html).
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

export default function TimeConfigSettings({ tracker }) {
  const { entriesByTracker } = useTrackers()
  const entries = entriesByTracker[tracker.uri] || []
  const stored = useMemo(() => tracker.value?.categories || [], [tracker.value?.categories])

  const [open, setOpen] = useState(false)
  const [cats, setCats] = useState(stored)
  const [renaming, setRenaming] = useState(null)
  const [text, setText] = useState('')
  const addRef = useRef(null)

  useEffect(() => {
    setCats(tracker.value?.categories || [])
    setOpen(false)
    setRenaming(null)
    setText('')
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tracker.uri])

  const close = useCallback(() => {
    setCats(tracker.value?.categories || [])
    setRenaming(null)
    setText('')
    setOpen(false)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tracker.uri])
  useEscapeClose(open, close)

  const stats = useMemo(() => categoryRows({ value: { categories: cats } }, entries), [cats, entries])
  const label = labelOf(tracker) || 'grey'
  const dirty = JSON.stringify(cats) !== JSON.stringify(stored)

  const save = () => {
    const clean = cats.map((c) => clampLabel(c).trim()).filter(Boolean)
    updateTracker(tracker, { categories: clean.length ? clean : undefined })
    pushToast('Categories saved')
    setOpen(false)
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

  const rowValue = stored.length ? stored.join(' · ') : 'None yet — sessions file as uncategorised'

  return (
    <>
      <Row k="Categories" v={rowValue} t="›" onClick={() => setOpen(true)} ariaLabel="Edit the categories" />

      <Sheet
        open={open}
        onClose={close}
        title="Categories"
        left={
          <button type="button" className="mt-btn--text" onClick={close}>
            Cancel
          </button>
        }
        right={
          <button type="button" className="mt-btn--text" onClick={save} disabled={!dirty}>
            Save
          </button>
        }
        foot={
          <>
            <span className="mt-meta mt-dim">
              {plural(cats.length, 'category', 'categories')} · {plural(entries.length, 'session', 'sessions')}
            </span>
            <Btn onClick={dirty ? save : close}>{dirty ? 'Save categories' : 'Done'}</Btn>
          </>
        }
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
      </Sheet>
    </>
  )
}
