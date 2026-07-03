import { useState, useEffect, useMemo } from 'react'
import { Check, X, Trash2, Pencil, History } from 'lucide-react'
import EntryImages from './EntryImages.jsx'
import SwipeRow from './SwipeRow.jsx'
import { Stat, GoalStatus } from './NumberDetail.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { editListEntry, deleteListEntry, restoreEntry } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { habitStreak } from '../utils/metrics.js'
import { dayLabel, timeLabel } from '../utils/format.js'

// The List detail body (the substrate that absorbed logbook): a day-grouped
// timeline of timestamped pages, newest first, each editable/deletable in place
// (rkey-addressed — a day holds many pages). Choice-vocabulary lists render the
// picked label as a chip.

const INITIAL_PAGES = 25

function ListEditRow({ tracker, entry, onDone }) {
  const [text, setText] = useState(entry.value?.note || '')
  const [title, setTitle] = useState(entry.value?.title || '')
  const save = async () => {
    const res = await editListEntry(tracker, entry, { text, title })
    if (res?.ok !== false) onDone()
  }
  return (
    <div className="hist-edit stack">
      <input className="input" placeholder="Title (optional)" value={title} onChange={(e) => setTitle(e.target.value)} maxLength={200} />
      <textarea className="textarea" rows={3} value={text} onChange={(e) => setText(e.target.value)} maxLength={3000} autoFocus />
      <div className="row" style={{ gap: 8 }}>
        <button className="btn grow" onClick={onDone}>
          Cancel
        </button>
        <button className="btn btn-primary grow" onClick={save} disabled={!text.trim()}>
          Save
        </button>
      </div>
    </div>
  )
}

function ListPage({ tracker, entry, did, editing, onEdit, confirming, onDelete, onConfirmDelete, onCancelConfirm, onCancel }) {
  const v = entry.value || {}
  if (editing) {
    return (
      <div className="lb-item editing">
        <ListEditRow tracker={tracker} entry={entry} onDone={onCancel} />
      </div>
    )
  }
  return (
    <div className="lb-item">
      <div className="lb-head">
        <span className="lb-time tnum">{v.createdAt ? timeLabel(v.createdAt) : ''}</span>
        <span className="grow" />
        {confirming ? (
          <div className="hist-actions">
            <button className="btn btn-icon btn-ghost" onClick={onCancelConfirm} aria-label="Cancel delete">
              <X size={15} />
            </button>
            <button className="btn btn-icon btn-danger" onClick={onConfirmDelete} aria-label="Confirm delete">
              <Check size={15} strokeWidth={3} />
            </button>
          </div>
        ) : (
          <div className="hist-actions">
            <button className="btn btn-icon btn-ghost" onClick={onEdit} aria-label="Edit entry">
              <Pencil size={14} />
            </button>
            <button className="btn btn-icon btn-ghost danger-text" onClick={onDelete} aria-label="Delete entry">
              <Trash2 size={14} />
            </button>
          </div>
        )}
      </div>
      {v.choice && <span className="chip choice-chip" style={{ marginTop: 2 }}>{v.choice}</span>}
      {v.title && <div className="lb-title">{v.title}</div>}
      {v.note && <div className="lb-text">{v.note}</div>}
      <EntryImages did={did} images={v.images} />
    </div>
  )
}

export default function ListDetail({ tracker, entries }) {
  const { session } = useAuth() // own repo — blobs resolve against your PDS
  const [showAll, setShowAll] = useState(false)
  const [editRkey, setEditRkey] = useState(null)
  const [confirmRkey, setConfirmRkey] = useState(null)
  useEffect(() => {
    setShowAll(false)
    setEditRkey(null)
    setConfirmRkey(null)
  }, [tracker.uri])

  const status = deriveGoalStatus(tracker, entries)

  const { days, streak, total, groups } = useMemo(() => {
    const rows = [...entries].reverse() // stored oldest-first → timeline newest-first
    const shown = showAll ? rows : rows.slice(0, INITIAL_PAGES)
    const groups = []
    const byDate = {}
    for (const e of shown) {
      const d = e.value?.date
      if (!d) continue
      if (!byDate[d]) {
        byDate[d] = { date: d, items: [] }
        groups.push(byDate[d])
      }
      byDate[d].items.push(e)
    }
    return {
      days: new Set(entries.map((e) => e.value?.date)).size,
      streak: habitStreak(entries, 'daily', 1),
      total: rows.length,
      groups,
    }
  }, [entries, showAll])

  return (
    <div className="stack">
      <GoalStatus status={status} />
      <div className="detail-stats">
        <Stat val={entries.length} label={entries.length === 1 ? 'entry' : 'entries'} />
        <Stat val={days} label={days === 1 ? 'day' : 'days'} />
        <Stat val={streak} label="day streak" />
      </div>
      {entries.length === 0 ? (
        <div className="muted small" style={{ padding: '18px 0', textAlign: 'center' }}>
          Nothing logged yet. Add your first entry below — it all stays in your PDS.
        </div>
      ) : (
        <div className="lb-timeline">
          {groups.map((g) => (
            <div key={g.date} className="lb-day">
              <div className="lb-day-label">{dayLabel(g.date)}</div>
              {g.items.map((e) => {
                const page = (
                  <ListPage
                    tracker={tracker}
                    entry={e}
                    did={session?.did}
                    editing={editRkey === e.rkey}
                    onEdit={() => {
                      setConfirmRkey(null)
                      setEditRkey(e.rkey)
                    }}
                    confirming={confirmRkey === e.rkey}
                    onDelete={() => {
                      setEditRkey(null)
                      setConfirmRkey(e.rkey)
                    }}
                    onConfirmDelete={async () => {
                      await deleteListEntry(tracker, e)
                      setConfirmRkey(null)
                    }}
                    onCancelConfirm={() => setConfirmRkey(null)}
                    onCancel={() => setEditRkey(null)}
                  />
                )
                // No swipe while editing that row (the editor owns the space).
                if (editRkey === e.rkey) return <div key={e.rkey}>{page}</div>
                return (
                  <SwipeRow
                    key={e.rkey}
                    actions={[
                      {
                        icon: <Trash2 size={17} />,
                        label: 'Delete',
                        danger: true,
                        onAction: async () => {
                          await deleteListEntry(tracker, e)
                          pushToast('Entry deleted', 'info', 6000, { label: 'Undo', onAction: () => restoreEntry(tracker, e) })
                        },
                      },
                    ]}
                  >
                    {page}
                  </SwipeRow>
                )
              })}
            </div>
          ))}
          {!showAll && total > INITIAL_PAGES && (
            <button className="btn btn-block" onClick={() => setShowAll(true)}>
              <History size={16} /> Show all {total} entries
            </button>
          )}
        </div>
      )}
    </div>
  )
}
