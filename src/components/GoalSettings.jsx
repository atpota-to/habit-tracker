import { useCallback, useEffect, useMemo, useState } from 'react'
import GoalPicker from './GoalPicker.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Sheet from './mt/Sheet.jsx'
import { goalLine } from './mt/spec.js'
import useEscapeClose from './settings/useEscapeClose.js'
import { labelOf } from '../utils/labels.js'
import { goalPeriods, goalScaleOf, readTarget, goalEquals, goalWords } from '../utils/trackSettingsView.js'
import { deriveGoalStatus } from '../utils/goals.js'
import { setGoal, clearGoal, useTrackers } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { substrateOf, inputMethodOf, goalOf } from '../constants/kinds.js'

/**
 * The goal — a row on the settings screen, and the editor it opens.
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

export default function GoalSettings({ tracker }) {
  const { entriesByTracker } = useTrackers()
  const v = tracker.value || {}
  const substrate = substrateOf(tracker)
  const inputMethod = inputMethodOf(tracker)
  const stored = goalOf(tracker)
  const entries = entriesByTracker[tracker.uri] || []

  const [open, setOpen] = useState(false)
  const [draft, setDraft] = useState(stored)

  // Reset only when the screen shows a different track — resetting on every
  // record write (updatedAt, an unrelated setting) would clobber an edit.
  useEffect(() => {
    setDraft(goalOf(tracker))
    setOpen(false)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tracker.uri])

  const close = useCallback(() => {
    setDraft(goalOf(tracker))
    setOpen(false)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [tracker.uri])
  useEscapeClose(open, close)

  // A project's steps ARE its goal; they are edited in the solo, not here.
  if (substrate === 'project') return null

  const storedWords = goalWords(tracker, stored)
  const draftWords = goalWords(tracker, draft)
  const draftSpec = goalLine(draft, goalScaleOf(v, draft), substrate)
  const dirty = !goalEquals(draft, stored)

  const status = stored ? deriveGoalStatus(tracker, entries) : null

  const save = () => {
    if (draft) setGoal(tracker, draft)
    else clearGoal(tracker)
    pushToast(draft ? 'Goal saved' : 'Goal removed')
    setOpen(false)
  }

  return (
    <Section label="Goal" note="derived, never stored">
      <Group>
        <Row
          k="Goal"
          v={storedWords}
          t="›"
          onClick={() => setOpen(true)}
          ariaLabel="Edit the goal"
        />
        {status?.label ? <Row k="Reads" v={status.label} /> : null}
      </Group>

      <Sheet
        open={open}
        onClose={close}
        title={`Goal · ${v.name || 'Track'}`}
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
            {draft ? (
              <Btn variant="text" onClick={() => setDraft(null)}>
                Remove the goal
              </Btn>
            ) : (
              <span className="mt-meta mt-dim">A track with no goal is still a record.</span>
            )}
            <Btn onClick={save} disabled={!dirty}>
              {draft ? 'Save goal' : 'Remove goal'}
            </Btn>
          </>
        }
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
          {draftSpec === 'none' ? null : <span className="mt-dim"> — in a spec, {draftSpec}</span>}.
        </p>
        <p className="mt-copy mt-dim">
          Status is derived from the entries and never stored, so changing the goal re-reads all{' '}
          {entries.length} of them. It also applies to leagues that use this track.
        </p>
      </Sheet>
    </Section>
  )
}
