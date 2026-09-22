import { useState } from 'react'
import { useLocation } from 'react-router-dom'
import PageFrame from './PageFrame.jsx'
import Row, { Section } from './mt/Row.jsx'
import Reorder, { ReorderWord } from './mt/Reorder.jsx'
import Field, { TextInput } from './mt/Field.jsx'
import Words from './mt/Words.jsx'
import Btn from './mt/Btn.jsx'
import Sw from './mt/Sw.jsx'
import Empty from './mt/Empty.jsx'
import { SkeletonLines } from './mt/Skeleton.jsx'
import { useClosePage } from '../hooks/useClosePage.js'
import {
  useTrackers,
  widgetsForDashboard,
  createDashboard,
  updateDashboard,
  deleteDashboard,
  deleteWidget,
  reorderWidgets,
} from '../state/trackerStore.js'
import { isTouchDevice } from '../utils/device.js'

// ONE WORD FOR THE THING. The record is a `dashboard` in the lexicon, but
// everywhere the user can read it this is a REPORT. The stored field names are
// untouched.

const VISIBILITY = [
  { id: 'unlisted', label: 'Unlisted' },
  { id: 'public', label: 'Public' },
]

/**
 * The report editor — MULTITRACK §G "Charts", §H — the page at
 * /insights/report (uiStore.openDashboardEdit). The report being edited rides
 * history.state as the `hint` (`uri`, or null for a new one).
 *
 * A title line, the honest visibility note, then the report's charts as rows
 * that read clean: Remove is a word on the row, and the one word Reorder at
 * the section head turns the rows into handles (press one and drag it up or
 * down, or move it with the arrow keys) and reads Done until you leave. No
 * grip icon, no trash icon, no menu. The dock's action row carries the one
 * primary action, with the destructive path as the quiet word at its left.
 */
export default function DashboardSheet() {
  const close = useClosePage('/insights')
  const { state } = useLocation()
  const uri = state?.hint?.uri || null
  const { dashboards, trackers, status } = useTrackers()
  const editing = (uri && dashboards.find((d) => d.uri === uri)) || null

  // Asked for a report that isn't in the store: still loading, or gone.
  if (uri && !editing) {
    return (
      <PageFrame title="Report" back="Charts" onClose={close}>
        {status !== 'ready' ? (
          <SkeletonLines n={3} />
        ) : (
          <Empty
            title="No report here"
            copy="This report isn’t in your repository — it may have been deleted."
            action={<Btn onClick={close}>Back</Btn>}
          />
        )}
      </PageFrame>
    )
  }

  // The form seeds from the record once; a different record is a fresh form.
  return <ReportEditor key={editing ? editing.uri : 'new'} editing={editing} trackers={trackers} close={close} />
}

function ReportEditor({ editing, trackers, close }) {
  const widgets = editing ? widgetsForDashboard(editing.uri) : []

  // Seeded from the record it edits — not re-read from the record object,
  // which the store replaces on every optimistic write.
  const [title, setTitle] = useState(() => editing?.value?.title || '')
  const [visibility, setVisibility] = useState(() => (editing?.value?.visibility === 'public' ? 'public' : 'unlisted'))
  const [confirm, setConfirm] = useState(false)
  const [saving, setSaving] = useState(false)
  const [reordering, setReordering] = useState(false)

  const submit = async () => {
    if (!title.trim() || saving) return
    setSaving(true)
    try {
      // `icon` is not edited here (nothing renders a report's emoji — §J), so
      // an existing one is carried through rather than dropped.
      const fields = { title: title.trim(), icon: editing?.value?.icon || undefined, visibility }
      if (editing) await updateDashboard(editing, fields)
      else await createDashboard(fields)
      close()
    } catch {
      /* the store surfaces its own toast */
    } finally {
      setSaving(false)
    }
  }

  // Move the chart at `from` to `to` (splice out, splice in) and write the
  // whole order, as the store expects.
  const move = (from, to) => {
    if (!editing) return
    const order = widgets.map((w) => w.uri)
    if (from === to || from < 0 || to < 0 || from >= order.length || to >= order.length) return
    const [held] = order.splice(from, 1)
    order.splice(to, 0, held)
    reorderWidgets(editing, order)
  }

  const chartName = (w) => {
    const t = trackers.find((x) => x.uri === w.value?.tracker)
    return w.value?.title || t?.value?.name || 'Untitled chart'
  }

  const remove = async () => {
    if (!editing) return
    if (!confirm) {
      setConfirm(true)
      return
    }
    try {
      await deleteDashboard(editing)
    } finally {
      close()
    }
  }

  return (
    <PageFrame align="bottom"
      title={editing ? `Report · ${editing.value?.title || 'report'}` : 'New report'}
      back="Charts"
      onClose={close}
      foot={
        <>
          {editing ? (
            <Btn variant="text" onClick={remove} className={confirm ? 'mt-neg' : undefined}>
              {confirm ? 'Delete it, and its charts' : 'Delete report'}
            </Btn>
          ) : (
            <Btn variant="text" onClick={close}>
              Discard it
            </Btn>
          )}
          <Btn onClick={submit} disabled={!title.trim() || saving}>
            {editing ? 'Save report' : 'Create report'}
          </Btn>
        </>
      }
    >
      <Field k="Title">
        <TextInput
          value={title}
          onChange={setTitle}
          placeholder="Fitness report"
          maxLength={200}
          autoFocus={!isTouchDevice()}
          label="Report title"
        />
      </Field>

      <Field
        k="Visibility"
        as="div"
        top
        note="Every record is public on the network either way. Unlisted keeps this report off the feed and your profile; no surface shows other people’s reports yet."
      >
        <Words value={visibility} onChange={setVisibility} ariaLabel="Report visibility" options={VISIBILITY} />
      </Field>

      {editing ? (
        <Section
          label="Charts"
          note={widgets.length ? `${widgets.length} in this report` : undefined}
          action={<ReorderWord on={reordering} onToggle={() => setReordering((v) => !v)} count={widgets.length} />}
        >
          {widgets.length === 0 ? (
            <p className="mt-copy mt-dim">No charts yet. Add one from the report itself.</p>
          ) : (
            <Reorder active={reordering} count={widgets.length} onMove={move} label="Charts" className="mt-group">
              {(rowProps) =>
                widgets.map((w, i) => (
                  <Row key={w.uri} {...rowProps(i, chartName(w))} className="mt-chart-editrow">
                    <span className="mt-row-k">
                      <Sw label={trackers.find((x) => x.uri === w.value?.tracker)} />
                      <span className="mt-ellipsis"> {chartName(w)}</span>
                    </span>
                    <span className="mt-row-v">
                      {reordering ? null : (
                        <button
                          type="button"
                          className="mt-btn mt-btn--text mt-btn--s"
                          onClick={() => deleteWidget(w)}
                          aria-label={`Remove ${chartName(w)} from this report`}
                        >
                          Remove
                        </button>
                      )}
                    </span>
                  </Row>
                ))
              }
            </Reorder>
          )}
          <p className="mt-note">Removing a chart keeps the track and its data.</p>
        </Section>
      ) : null}
    </PageFrame>
  )
}
