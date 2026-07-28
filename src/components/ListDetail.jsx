import { useState, useEffect, useMemo } from 'react'
import { Trash2, Pencil, History, Check, X } from 'lucide-react'
import EntryImages from './EntryImages.jsx'
import SwipeRow from './SwipeRow.jsx'
import { GoalStatus, StatRows } from './NumberDetail.jsx'
import Btn from './grain/Btn.jsx'
import Badge from './grain/Badge.jsx'
import Section from './grain/Section.jsx'
import EmptyState from './grain/EmptyState.jsx'
import MarginJot from './grain/MarginJot.jsx'
import { TextField } from './grain/Field.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { addListEntry, editListEntry, deleteListEntry, restoreEntry } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { habitStreak } from '../utils/metrics.js'
import { dailyItemCounts } from '../utils/analytics.js'
import { inputMethodOf } from '../constants/kinds.js'
import { dayLabel, timeLabel } from '../utils/format.js'

// The List detail body (the substrate that absorbed logbook): a day-grouped
// timeline of timestamped pages, newest first, each editable/deletable in place
// (rkey-addressed — a day holds many pages). Choice-vocabulary lists render the
// picked label as a badge.
//
// Grain: the MARGIN JOT is the mechanic. A permanent 44px gutter holds the time
// so you only write words; every committed page reads in the same margin. A
// page also swipes left to reveal Delete — additive to the two-tap trailing
// button, never a replacement for it.

const INITIAL_PAGES = 25

function ListEditRow({ tracker, entry, onDone }) {
  const [text, setText] = useState(entry.value?.note || '')
  const [title, setTitle] = useState(entry.value?.title || '')
  const save = async () => {
    const res = await editListEntry(tracker, entry, { text, title })
    if (res?.ok !== false) onDone()
  }
  return (
    <div className="g-stack g-mt-3 g-mb-3">
      <TextField label="Title" value={title} onChange={setTitle} placeholder="Optional" maxLength={200} />
      <TextField label="Entry" value={text} onChange={setText} multiline rows={4} maxLength={3000} autoFocus />
      <div className="g-inline">
        <Btn className="g-grow" onClick={onDone}>
          Cancel
        </Btn>
        <Btn variant="primary" className="g-grow" onClick={save} disabled={!text.trim()}>
          Save
        </Btn>
      </div>
    </div>
  )
}

function ListPage({ entry, did, confirming, onEdit, onDelete, onConfirmDelete, onCancelConfirm, onSwipeDelete }) {
  const v = entry.value || {}
  return (
    <SwipeRow actions={[{ icon: <Trash2 size={16} />, label: 'Delete', danger: true, onAction: onSwipeDelete }]}>
      <div className="g-jot">
        <div className="g-jot-gut">
          <span>{v.createdAt ? timeLabel(v.createdAt) : ''}</span>
        </div>
        <div className="g-jot-text g-grow" style={{ minWidth: 0 }}>
          {v.choice && <Badge>{v.choice}</Badge>}
          {v.title && <div className="g-h3">{v.title}</div>}
          {v.note && <div>{v.note}</div>}
          <EntryImages did={did} images={v.images} />
        </div>
        <div className="g-inline" style={{ flex: 'none', paddingLeft: 'var(--sp-2)' }}>
          {confirming ? (
            <>
              <Btn iconOnly size="sm" variant="quiet" icon={<X size={15} />} ariaLabel="Cancel delete" onClick={onCancelConfirm} />
              <Btn iconOnly size="sm" variant="danger" icon={<Check size={15} />} ariaLabel="Confirm delete" onClick={onConfirmDelete} />
            </>
          ) : (
            <>
              <Btn iconOnly size="sm" variant="quiet" icon={<Pencil size={14} />} ariaLabel="Edit entry" onClick={onEdit} />
              <Btn iconOnly size="sm" variant="quiet" icon={<Trash2 size={14} />} ariaLabel="Delete entry" onClick={onDelete} />
            </>
          )}
        </div>
      </div>
    </SwipeRow>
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
  const method = inputMethodOf(tracker)
  const archived = !!tracker.value?.archivedAt
  // Choice-vocabulary lists pick from a fixed list — words aren't the input.
  const canJot = !archived && method !== 'choice'

  const { streak, total, groups } = useMemo(() => {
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
      // Many entries per day, so the streak counts ACTIVE DAYS, not values: one
      // de-duped (tracker, date) datapoint per day, matching the XP model. It
      // also survives an entry that arrives without `value`.
      streak: habitStreak(dailyItemCounts(entries), 'daily', 1),
      total: rows.length,
      groups,
    }
  }, [entries, showAll])

  const removeEntry = async (e) => {
    await deleteListEntry(tracker, e)
    setConfirmRkey(null)
    pushToast('Entry deleted', 'info', 6000, { label: 'Undo', onAction: () => restoreEntry(tracker, e) })
  }

  return (
    <div className="g-stack">
      <GoalStatus status={status} />
      {/* The entry/active-day counts are printed once, by the detail sheet's own
          stat block directly above this body. All this adds is the reading the
          sheet does not have — the same numbers under a second set of labels is
          noise, not density. */}
      <StatRows items={[{ label: 'day streak', val: streak }]} />

      {canJot && (
        <Section label="Jot">
          <MarginJot
            placeholder="jot…"
            maxLength={3000}
            ariaLabel="Write an entry"
            onCommit={(text) => addListEntry(tracker, { text })}
          />
        </Section>
      )}

      {entries.length === 0 ? (
        <EmptyState label="Nothing logged yet">
          Add your first entry — it all stays in your own PDS.
        </EmptyState>
      ) : (
        <Section label="Timeline">
          {groups.map((g) => (
            <div key={g.date}>
              <div className="g-u g-u--top">
                <div className="g-row">
                  <span className="g-label">{dayLabel(g.date)}</span>
                  <span className="g-count">{g.items.length}</span>
                </div>
              </div>
              {g.items.map((e) =>
                editRkey === e.rkey ? (
                  <ListEditRow key={e.rkey} tracker={tracker} entry={e} onDone={() => setEditRkey(null)} />
                ) : (
                  <ListPage
                    key={e.rkey}
                    entry={e}
                    did={session?.did}
                    confirming={confirmRkey === e.rkey}
                    onEdit={() => {
                      setConfirmRkey(null)
                      setEditRkey(e.rkey)
                    }}
                    onDelete={() => {
                      setEditRkey(null)
                      setConfirmRkey(e.rkey)
                    }}
                    onConfirmDelete={() => removeEntry(e)}
                    onCancelConfirm={() => setConfirmRkey(null)}
                    onSwipeDelete={() => removeEntry(e)}
                  />
                ),
              )}
            </div>
          ))}
          {!showAll && total > INITIAL_PAGES && (
            <Btn block className="g-mt-3" icon={<History size={16} />} onClick={() => setShowAll(true)}>
              Show all {total} entries
            </Btn>
          )}
        </Section>
      )}
    </div>
  )
}
