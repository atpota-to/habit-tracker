import { useEffect, useMemo, useState } from 'react'
import Btn from './mt/Btn.jsx'
import Empty from './mt/Empty.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Reorder, { ReorderWord } from './mt/Reorder.jsx'
import { TextInput } from './mt/Field.jsx'
import Ruler from './mt/timeline/Ruler.jsx'
import Lane from './mt/timeline/Lane.jsx'
import Playhead from './mt/timeline/Playhead.jsx'
import LinkedTrackerPicker from './LinkedTrackerPicker.jsx'
import { useStepsEdit, toggleStepsEdit, closeStepsEdit } from './solo/stepsEdit.js'
import {
  useTrackers,
  toggleMilestone,
  removeMilestone,
  renameMilestone,
  moveMilestoneTo,
  addLinkedMilestone,
  relinkMilestone,
  projectPercent,
  projectMilestoneStatus,
} from '../state/trackerStore.js'
import { labelOf } from '../utils/labels.js'
import { projectPace } from '../utils/pace.js'
import { marksFor, nowX as nowXOf } from '../utils/timeline.js'
import { monthWindow, shortDate } from '../utils/soloBodyView.js'

/**
 * The project solo's body — MULTITRACK §G, Solo-Project.dc.html.
 *
 *   a MONTH ruler from the start to the due date (or the first step → now + 30
 *   days) with the region, the milestone diamonds and the playhead, 150px high
 *   → the steps: number, diamond, name, note, date
 *   → the linked-step note under the rows that have one
 *
 * A manual step is the row: tapping it ticks it (role="checkbox"). A LINKED
 * step is derived from its track's goal and is never ticked by hand — the
 * store refuses it, and the row says so instead of offering a dead control.
 *
 * "Edit list" turns the rows into editors: the title becomes an input,
 * "Unlink" frees a linked step, "Remove" deletes one. "Reorder" is the other
 * mode (mt/Reorder, the fifth mechanic): the rows become handles — press one
 * and drag it up or down, or ↑/↓ on the keyboard — and `order` is rewritten
 * through the same read-merge-write chain (moveMilestoneTo). The two modes
 * never overlap: a row's own words are inert while it is a handle.
 */

/** The note a linked step prints under its name — read, never stored. */
function linkedNote(m, trackers) {
  if (!m.linked) return ''
  const linked = trackers.find((t) => t.uri === m.trackerUri)
  if (!linked) return 'linked · that track is missing'
  if (m.indeterminate) return 'linked · loading'
  if (m.broken) return 'linked · that track has no goal'
  const label = m.goalStatus?.label
  return `linked · ${linked.value?.name || 'a track'}${label ? `, ${label}` : ''}`
}

function StepName({ tracker, m }) {
  const [title, setTitle] = useState(m.title || '')
  useEffect(() => setTitle(m.title || ''), [m.title])
  const commit = () => {
    const t = title.trim()
    if (t && t !== m.title) renameMilestone(tracker, m.id, t)
    else if (!t) setTitle(m.title || '')
  }
  return (
    <TextInput
      className="mt-sb-stepin"
      value={title}
      onChange={setTitle}
      maxLength={200}
      label={`Rename the step: ${m.title || 'untitled'}`}
      placeholder="Name this step"
      onBlur={commit}
      onKeyDown={(e) => {
        if (e.key === 'Enter') {
          e.preventDefault()
          e.currentTarget.blur()
        }
      }}
    />
  )
}

export default function ProjectDetail({ tracker }) {
  const { trackers } = useTrackers()
  const now = useMemo(() => new Date(), [])
  // Edit mode is shared with the solo's FOOT, which carries the same "Edit
  // list" word at its right edge (Solo-Project.dc.html), so it lives in a
  // module store rather than in this component (solo/stepsEdit.js).
  const editing = useStepsEdit(tracker.uri)
  // Reorder mode is this component's own: the rows become handles (mt/Reorder)
  // and their words go inert, so it and the edit mode never overlap — entering
  // one leaves the other, wherever the edit mode was toggled from (the foot's
  // "Edit list" word too).
  const [reordering, setReordering] = useState(false)
  const [linking, setLinking] = useState(false)
  const [selected, setSelected] = useState(null)
  useEffect(() => {
    closeStepsEdit()
    setReordering(false)
    setLinking(false)
    setSelected(null)
  }, [tracker.uri])
  useEffect(() => closeStepsEdit, [])
  useEffect(() => {
    if (editing) setReordering(false)
  }, [editing])
  const enterReorder = () => {
    if (editing) toggleStepsEdit(tracker.uri)
    setReordering(true)
  }

  const v = tracker.value || {}
  // Not memoised: a LINKED step's completion is derived from another track's
  // entries, which change without this project's record changing.
  const ms = projectMilestoneStatus(tracker) || []
  const { percent, indeterminate } = projectPercent(tracker)
  const pace = projectPace({ startDate: v.startDate, targetDate: v.targetDate, actualPct: percent })

  /* ---- the month ruler ----------------------------------------------------- */

  const win = useMemo(() => {
    const dates = (v.milestones || [])
      .map((m) => m.doneAt || m.dueDate)
      .filter(Boolean)
      .sort()
    const start = v.startDate || dates[0] || now.toISOString()
    const end = v.targetDate || dates[dates.length - 1] || new Date(now.getTime() + 30 * 864e5).toISOString()
    return monthWindow(new Date(start), new Date(end), now)
  }, [v.startDate, v.targetDate, v.milestones, now])

  const marks = useMemo(() => marksFor(tracker, [], { window: win, now }), [tracker, win, now])
  const playX = nowXOf(win, now)
  const cols = win.cols?.length || 1

  /* ---- the steps ----------------------------------------------------------- */

  const openIdx = ms.findIndex((m) => !m.done && !m.linked)
  const doneCount = ms.filter((m) => m.done).length
  const anyLinked = ms.some((m) => m.linked)
  const linkedUris = ms.map((m) => m.trackerUri).filter(Boolean)

  // "6 weeks left" — the artboard prints the run-out beside the count; a due
  // date already past says so rather than counting backwards.
  const due = (() => {
    if (!v.targetDate) return ''
    const end = new Date(v.targetDate)
    if (Number.isNaN(end.getTime())) return ''
    const days = Math.round((end - now) / 864e5)
    if (days < 0) return `${-days} ${-days === 1 ? 'day' : 'days'} over`
    if (days === 0) return 'due today'
    if (days < 14) return `${days} ${days === 1 ? 'day' : 'days'} left`
    const weeks = Math.round(days / 7)
    return `${weeks} weeks left`
  })()

  return (
    <>
      <div className="mt-sb-block mt-sb-proj">
        <Ruler zoom="year" window={win} now={now} labelCol={0} label="" />
        <div className="mt-sb-projlane">
          <Lane
            marks={marks}
            color={v.color || null}
            cols={cols}
            selected={selected}
            onSelect={(id) => setSelected((s) => (s === id ? null : id))}
          />
          <Playhead x={playX} label="Now" inset={0} />
        </div>
      </div>

      {(pace.hasPace && !indeterminate) || due ? (
        <Group>
          {pace.hasPace && !indeterminate ? (
            <Row k="Pace" v={pace.onPace ? 'On track' : 'Behind'} t={`${Math.round(percent * 100)}% done`} />
          ) : null}
          {due ? <Row k="Due" v={shortDate(v.targetDate)} t={due} /> : null}
        </Group>
      ) : null}

      <Section
        label="Steps"
        note={ms.length ? `${doneCount} of ${ms.length} done` : undefined}
        action={
          ms.length ? (
            reordering ? (
              <ReorderWord on onToggle={() => setReordering(false)} count={ms.length} />
            ) : editing ? (
              <Btn variant="text" size="s" onClick={() => toggleStepsEdit(tracker.uri)} aria-pressed>
                Done
              </Btn>
            ) : (
              <span className="mt-flex mt-gap-3">
                <ReorderWord on={false} onToggle={enterReorder} count={ms.length} />
                <Btn variant="text" size="s" onClick={() => toggleStepsEdit(tracker.uri)} aria-pressed={false}>
                  Edit list
                </Btn>
              </span>
            )
          ) : null
        }
      >
        {ms.length === 0 ? (
          <Empty
            title="No steps yet"
            copy="Name the first one at the foot of this screen, or stand a step on a track that already carries a goal."
          />
        ) : (
          <div className="mt-sb-steps" data-label={labelOf(tracker) || 'grey'}>
            <div className="mt-sb-stephead">
              <span>#</span>
              <span>Step</span>
              <span className="mt-right">Done</span>
            </div>
            <Reorder
              active={reordering}
              count={ms.length}
              onMove={(from, to) => moveMilestoneTo(tracker, ms[from].id, to)}
              label="Steps"
              className="mt-sb-steplist"
            >
              {(rowProps) =>
                ms.map((m, i) => {
                  const linked = !!m.linked
                  const done = !!m.done
                  const next = !linked && !done && i === openIdx
                  const note = linked ? linkedNote(m, trackers) : next ? '· next' : ''
                  const when = m.doneAt || m.dueDate
                  const date = when ? (done ? shortDate(when) : `planned ${shortDate(when)}`) : ''
                  // A linked step reads as a checkbox it cannot tick — except as a
                  // handle, when the row itself is the control and says so.
                  const asCheckbox = linked && !reordering
                  const body = (
                    <>
                      <span className="mt-sb-stepn">{i + 1}</span>
                      <span className="mt-sb-stepmain">
                        <span className={done ? 'mt-sb-dia mt-sb-dia--done' : 'mt-sb-dia'} aria-hidden="true" />
                        {editing ? (
                          <StepName tracker={tracker} m={m} />
                        ) : (
                          <span className={next ? 'mt-sb-strong mt-ellipsis' : 'mt-ellipsis'}>
                            {m.title || 'Untitled step'}
                          </span>
                        )}
                        {note ? <span className="mt-sb-stepnote">{note}</span> : null}
                      </span>
                      <span className={done ? 'mt-sb-stepdate' : 'mt-sb-stepdate mt-dim'}>{date}</span>
                    </>
                  )

                  return (
                    <div
                      key={m.id}
                      {...rowProps(i, m.title || 'Untitled step')}
                      className={editing ? 'mt-sb-steprow mt-sb-steprow--edit' : undefined}
                    >
                      {editing || linked || reordering ? (
                        <div
                          className="mt-sb-step"
                          role={asCheckbox ? 'checkbox' : undefined}
                          aria-checked={asCheckbox ? done : undefined}
                          aria-disabled={asCheckbox ? true : undefined}
                        >
                          {body}
                        </div>
                      ) : (
                        <button
                          type="button"
                          className="mt-sb-step mt-sb-step--press"
                          role="checkbox"
                          aria-checked={done}
                          onClick={() => toggleMilestone(tracker, m.id)}
                        >
                          {body}
                        </button>
                      )}
                      {editing ? (
                        <div className="mt-sb-stepacts">
                          {linked ? (
                            <Btn variant="text" size="s" onClick={() => relinkMilestone(tracker, m.id, null)}>
                              Unlink
                            </Btn>
                          ) : null}
                          <Btn
                            variant="text"
                            size="s"
                            className="mt-neg"
                            onClick={() => removeMilestone(tracker, m.id)}
                            ariaLabel={`Remove the step: ${m.title || 'untitled'}`}
                          >
                            Remove
                          </Btn>
                        </div>
                      ) : null}
                    </div>
                  )
                })
              }
            </Reorder>
          </div>
        )}
        {anyLinked ? (
          <p className="mt-sb-best">
            A linked step completes itself when that track&rsquo;s goal is met. Linked steps are derived, never ticked
            by hand.
          </p>
        ) : null}
      </Section>

      <Section label="Link a step to a track">
        <Group>
          <Row
            k="Linked step"
            v={linking ? 'Cancel the link' : 'Stand a step on a track with a goal'}
            t="›"
            onClick={() => setLinking((o) => !o)}
            aria-expanded={linking}
          />
        </Group>
        {linking ? (
          <LinkedTrackerPicker
            owner={tracker}
            excludeUris={[tracker.uri, ...linkedUris]}
            onPick={(picked) => {
              addLinkedMilestone(tracker, { trackerUri: picked.uri, title: picked.value?.name || 'Linked goal' })
              setLinking(false)
            }}
          />
        ) : null}
      </Section>
    </>
  )
}
