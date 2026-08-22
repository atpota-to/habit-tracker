import { useState, useEffect, useMemo } from 'react'
import { Trash2, History } from 'lucide-react'
import EntryImages from './EntryImages.jsx'
import SwipeRow from './SwipeRow.jsx'
import { GoalStatus, StatRows } from './NumberDetail.jsx'
import Btn from './grain/Btn.jsx'
import Badge from './grain/Badge.jsx'
import Section from './grain/Section.jsx'
import EmptyState from './grain/EmptyState.jsx'
import { TextField } from './grain/Field.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { editListEntry, deleteListEntry, restoreEntry } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { habitStreak } from '../utils/metrics.js'
import { dailyItemCounts } from '../utils/analytics.js'
import { dayLabel, timeLabel } from '../utils/format.js'

// The List detail body (the substrate that absorbed logbook): a day-grouped
// timeline of timestamped pages, newest first, each editable/deletable in place
// (rkey-addressed — a day holds many pages). Choice-vocabulary lists render the
// picked label as a badge.
//
// Grain: the margin gutter holds the time so the words own the row. Writing
// happens ONCE, from the composer in the sticky footer at the thumb. A page
// swipes left for the fast Delete; the explicit one lives inside the row's own
// edit mode, which is where a destructive action belongs.

const INITIAL_PAGES = 25

// The edit mode is where destruction lives. Grain's rule is that a row is the
// control and `⋯` (or an explicit edit) holds the destructive action — a
// permanent trash icon on every page of a journal is two 44px targets and ~100px
// of a row spent on a thing you almost never want, squeezing the words that ARE
// the entry down to two lines.
function ListEditRow({ tracker, entry, onDone, onRemove }) {
  const [text, setText] = useState(entry.value?.note || '')
  const [title, setTitle] = useState(entry.value?.title || '')
  const [confirm, setConfirm] = useState(false)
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
      {confirm ? (
        <Btn variant="danger" block icon={<Trash2 size={15} />} onClick={onRemove}>
          Delete this entry
        </Btn>
      ) : (
        <Btn variant="quiet" block icon={<Trash2 size={15} />} onClick={() => setConfirm(true)}>
          Delete entry
        </Btn>
      )}
    </div>
  )
}

// THE ROW IS THE CONTROL — the whole page opens the inline editor, matching
// Time's SessionRow and Game's MatchRow, so the three timestamped-entry
// substrates share one interaction grammar. No per-row pencil: a permanent
// 44px widget on every page stole width from the words that ARE the entry.
// A left-swipe keeps the fast delete; image taps stop their own propagation.
function ListPage({ entry, did, onEdit, onSwipeDelete }) {
  const v = entry.value || {}
  return (
    <SwipeRow actions={[{ icon: <Trash2 size={16} />, label: 'Delete', danger: true, onAction: onSwipeDelete }]}>
      <div
        className="g-jot g-u--press"
        role="button"
        tabIndex={0}
        onClick={onEdit}
        onKeyDown={(e) => {
          if (e.target !== e.currentTarget) return
          if (e.key !== 'Enter' && e.key !== ' ') return
          e.preventDefault()
          onEdit()
        }}
        aria-label={`Edit entry${v.createdAt ? ` — ${timeLabel(v.createdAt)}` : ''}`}
      >
        <div className="g-jot-gut">
          <span>{v.createdAt ? timeLabel(v.createdAt) : ''}</span>
        </div>
        <div className="g-jot-text g-grow" style={{ minWidth: 0 }}>
          {v.choice && <Badge>{v.choice}</Badge>}
          {v.title && <div className="g-h3">{v.title}</div>}
          {v.note && <div>{v.note}</div>}
          <EntryImages did={did} images={v.images} />
        </div>
      </div>
    </SwipeRow>
  )
}

export default function ListDetail({ tracker, entries }) {
  const { session } = useAuth() // own repo — blobs resolve against your PDS
  const [showAll, setShowAll] = useState(false)
  const [editRkey, setEditRkey] = useState(null)
  useEffect(() => {
    setShowAll(false)
    setEditRkey(null)
  }, [tracker.uri])

  const status = deriveGoalStatus(tracker, entries)

  const { streak, total, days, groups } = useMemo(() => {
    // NEWEST FIRST, sorted rather than assumed. Reversing the stored array
    // depended on how the entries happened to arrive, and this substrate came
    // out oldest-first while Time, Dataset and Game all read newest-first — so
    // moving between two of your own trackers reversed the reading order and
    // today's page was the LAST thing in the journal.
    const rows = [...entries].sort((a, b) => {
      const d = String(b.value?.date || '').localeCompare(String(a.value?.date || ''))
      return d !== 0 ? d : String(b.value?.createdAt || '').localeCompare(String(a.value?.createdAt || ''))
    })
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
      days: new Set(entries.map((e) => e.value?.date).filter(Boolean)).size,
      groups,
    }
  }, [entries, showAll])

  const removeEntry = async (e) => {
    await deleteListEntry(tracker, e)
    setEditRkey(null)
    pushToast('Entry deleted', 'info', 6000, { label: 'Undo', onAction: () => restoreEntry(tracker, e) })
  }

  return (
    <div className="g-stack">
      <GoalStatus status={status} />
      {/* ONE run of stat rows, not two Groups with a seam between them. */}
      <StatRows
        items={[
          { label: entries.length === 1 ? 'entry' : 'entries', val: entries.length },
          { label: days === 1 ? 'active day' : 'active days', val: days },
          { label: 'day streak', val: streak },
        ]}
      />

      {/* No jot row here. The composer in the sticky footer is the one way in,
          at the thumb — a second write box at the top of the body was two
          inputs for one job on a screen you open to READ. The fast one-liner
          still lives on the home board and in Quick Log. */}

      {entries.length === 0 ? (
        <EmptyState bare>Nothing logged yet. Write the first entry below — it all stays in your own PDS.</EmptyState>
      ) : (
        <Section label="Timeline">
          {groups.map((g) => (
            <div key={g.date}>
              <div className="g-u g-u--top">
                <div className="g-row">
                  <span className="g-label">{dayLabel(g.date)}</span>
                  {/* A count of 1 says nothing the single row beneath doesn't. */}
                  {g.items.length > 1 && <span className="g-count">{g.items.length}</span>}
                </div>
              </div>
              {g.items.map((e) =>
                editRkey === e.rkey ? (
                  <ListEditRow
                    key={e.rkey}
                    tracker={tracker}
                    entry={e}
                    onDone={() => setEditRkey(null)}
                    onRemove={() => removeEntry(e)}
                  />
                ) : (
                  <ListPage
                    key={e.rkey}
                    entry={e}
                    did={session?.did}
                    onEdit={() => setEditRkey(e.rkey)}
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
