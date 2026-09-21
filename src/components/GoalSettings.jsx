import { useMemo, useState } from 'react'
import GoalPicker from './GoalPicker.jsx'
import PageFrame from './PageFrame.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import { goalLine } from './mt/spec.js'
import { useClosePage } from '../hooks/useClosePage.js'
import { recordPathForUri } from '../utils/sheetRoutes.js'
import { labelOf } from '../utils/labels.js'
import { goalPeriods, goalScaleOf, readTarget, goalEquals, goalWords, paceWords } from '../utils/trackSettingsView.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { setGoal, clearGoal, projectMilestoneStatus, useTrackers } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { substrateOf, inputMethodOf, goalOf } from '../constants/kinds.js'

/**
 * The goal — a row on the settings screen, and the editor PAGE it links to
 * (`/…/edit/goal`, hosted by RecordEdit through RecordEditSection).
 *
 * MULTITRACK §G "Track settings" / Settings-Goal.dc.html: the last four
 * periods as flat bars in the track's label with the goal line across them,
 * "Met 2 of 4", the kinds as outlined words, the target as a `Scrub`, Count
 * and Every as words, the derived reading, and "Remove the goal" as a text
 * button. Status is DERIVED from the entries and never stored, so changing the
 * goal re-reads every entry — the editor says so.
 *
 * A project carries no goal of its own: its steps are the goal, and they are
 * edited in the solo.
 */

/** The bar strip: four periods, the goal line, the figures. */
function PeriodBars({ tracker, entries, goal }) {
  const read = useMemo(() => goalPeriods(tracker, entries, goal, 4), [tracker, entries, goal])
  const label = labelOf(tracker) || 'grey'
  if (!read.bars.length) return null

  const top = Math.max(read.target || 0, ...read.bars.map((b) => b.value), 1) * 1.25
  const H = 52
  const h = (v) => Math.max(0, Math.round((v / top) * H))
  const goalY = read.target != null ? 22 + h(read.target) : null

  return (
    <div className="mt-gb">
      <div className="mt-gb-head">
        <span>
          Last {read.bars.length} {read.periodWord} against this goal
        </span>
        <span>
          {goal ? `Met ${read.met} of ${read.of}` : 'No goal yet'}
        </span>
      </div>
      <div className="mt-gb-plot" style={{ height: 84 }}>
        {read.bars.map((b, i) => {
          const left = `${(i * 100) / read.bars.length}%`
          const w = `${100 / read.bars.length}%`
          return (
            <div key={b.key} className="mt-gb-col" style={{ left, width: w }}>
              <span className="mt-gb-fig">{read.fmt(b.value)}</span>
              <span className="mt-gb-bar" data-label={label} style={{ height: h(b.value) }} />
              <span className="mt-gb-l">{b.label}</span>
            </div>
          )
        })}
        {goalY != null ? (
          <>
            <span className="mt-gb-line" style={{ bottom: goalY }} aria-hidden="true" />
            <span className="mt-gb-linel" style={{ bottom: goalY + 3 }}>
              {readTarget(read.fmt, read.unit, read.target)}
            </span>
          </>
        ) : null}
      </div>
    </div>
  )
}

/** The Goal section of the settings page: the row that opens the editor page. */
export default function GoalSettings({ tracker }) {
  const { entriesByTracker } = useTrackers()
  const v = tracker.value || {}
  const substrate = substrateOf(tracker)
  const stored = goalOf(tracker)
  const entries = entriesByTracker[tracker.uri] || []

  // A project's steps ARE its goal. There is no #goal object to edit, but the
  // section still exists and says where the steps live — rule 5: a setting is
  // never simply absent.
  if (substrate === 'project') {
    const steps = v.milestones || []
    const done = projectMilestoneStatus(tracker).filter((r) => r.done).length
    return (
      <Section label="Goal" note="the steps are the goal">
        <Group>
          <Row
            k="Steps"
            v={steps.length ? `${done} of ${steps.length} done` : 'No steps yet'}
            note="A project reads its progress from its steps, not from a target. Add, rename and reorder them in the track itself, under “Edit list”."
          />
        </Group>
      </Section>
    )
  }

  const storedWords = goalWords(tracker, stored)
  const status = stored ? deriveGoalStatus(tracker, entries) : null

  return (
    <Section label="Goal" note="derived, never stored">
      <Group>
        <Row
          k="Goal"
          v={storedWords}
          t="›"
          to={recordPathForUri(tracker.uri, 'edit/goal')}
          ariaLabel="Edit the goal"
        />
        {status?.label ? <Row k="Reads" v={status.label} /> : null}
      </Group>
    </Section>
  )
}

/**
 * The goal editor as a PAGE — `/…/edit/goal` (RecordEditSection).
 *
 * The bar reads "‹ Settings · GOAL · RUN" with the Save word at the right; the
 * dock's action row is the sheet's old foot — "Remove the goal" at the left,
 * "Save goal" (or "Remove goal", or "Done" while nothing has changed) under
 * the thumb at the right. The draft lives on this page: leaving by ‹ Settings
 * discards it, saving writes the record and goes back.
 *
 * @param {object} tracker
 * @param {Array} [entries]   the track's entries (RecordEdit passes them)
 * @param {string} [uri]      the track's at-uri (defaults to tracker.uri)
 */
export function GoalEditor({ tracker, entries: given, uri }) {
  const { entriesByTracker } = useTrackers()
  const entries = given ?? (entriesByTracker[tracker.uri] || [])
  const close = useClosePage(recordPathForUri(uri || tracker.uri, 'edit'))
  const v = tracker.value || {}
  const substrate = substrateOf(tracker)
  const inputMethod = inputMethodOf(tracker)
  const stored = goalOf(tracker)

  const [draft, setDraft] = useState(stored)

  const draftWords = goalWords(tracker, draft)
  const draftSpec = goalLine(draft, goalScaleOf(v, draft), substrate)
  const pace = paceWords(tracker, draft)
  const dirty = !goalEquals(draft, stored)

  const status = stored ? deriveGoalStatus(tracker, entries) : null

  const save = () => {
    if (draft) setGoal(tracker, draft)
    else clearGoal(tracker)
    pushToast(draft ? 'Goal saved' : 'Goal removed')
    close()
  }

  const foot = (
    <>
      {draft ? (
        <Btn variant="text" onClick={() => setDraft(null)}>
          Remove the goal
        </Btn>
      ) : (
        <span className="mt-meta mt-dim">A track with no goal is still a record.</span>
      )}
      {/* Untouched, the primary is the way out — not a dead Save. */}
      <Btn onClick={dirty ? save : close}>{dirty ? (draft ? 'Save goal' : 'Remove goal') : 'Done'}</Btn>
    </>
  )

  return (
    <PageFrame
      title={`Goal · ${v.name || 'Track'}`}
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
      <PeriodBars tracker={tracker} entries={entries} goal={draft} />

      <div className="mt-mt-3">
        <GoalPicker
          substrate={substrate}
          inputMethod={inputMethod}
          scale={v.scale || 0}
          unit={v.unit || ''}
          rating={v.rating || null}
          fields={v.fields || []}
          rollups={v.rollups || []}
          goal={draft}
          onChange={setDraft}
          layout="words"
          tape={tracker}
        />
      </div>

      <p className="mt-copy mt-mt-3">
        Reads as <span className="mt-num">{draftWords}</span>
        {pace ? `, ${pace} on the pace line` : ''}
        {draftSpec === 'none' ? null : <span className="mt-dim"> — in a spec, {draftSpec}</span>}.
      </p>
      <p className="mt-copy mt-dim">
        {status?.label && !dirty ? `${status.label} so far. ` : ''}Status is derived from the entries and never
        stored, so changing the goal re-reads all {entries.length} of them. It also applies to leagues that use this
        track.
      </p>
    </PageFrame>
  )
}
