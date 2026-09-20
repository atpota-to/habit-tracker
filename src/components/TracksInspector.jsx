import Inspector, { InspectorSection } from './mt/Inspector.jsx'
import Sw from './mt/Sw.jsx'
import { specItems } from './mt/spec.js'
import LogEntryActions from './LogEntryActions.jsx'
import { substrateOf } from '../constants/kinds.js'
import { deriveGoalStatus } from '../utils/goals.js'
import {
  dayName,
  formatReading,
  hoursMins,
  keptOnDate,
  parseDayKey,
  windowFor,
  dayKey,
} from '../utils/timeline.js'
import { formatNum } from '../utils/format.js'

/**
 * The desktop inspector for the Tracks screen and the Ledger
 * (docs/multitrack.md §C.2, Desktop-Timeline.dc.html / Desktop-Log.dc.html).
 *
 * Three blocks, always in this order: what is SELECTED with its actions, THIS
 * WEEK's figures for that track, and the track's SPEC as key: value lines. It
 * holds nothing — the selection lives in `state/timelineStore.js` and every
 * action is the store call the Log uses.
 */

function specLines(tracker) {
  let items = []
  try {
    items = specItems(tracker, substrateOf(tracker)) || []
  } catch {
    items = []
  }
  return items.slice(0, 8)
}

function weekFigures(tracker, entries, now) {
  const w = windowFor('week', now, now)
  const out = [{ key: 'reading', label: 'So far', value: formatReading(tracker, entries, now) }]
  const status = deriveGoalStatus(tracker, entries)
  if (status?.type !== 'none' && status?.label) out.push({ key: 'goal', label: 'Goal', value: status.label })
  let kept = 0
  let days = 0
  for (let d = new Date(w.start); d < w.end && d <= now; d = new Date(d.getTime() + 86400000)) {
    days += 1
    if (keptOnDate(tracker, entries, dayKey(d), now)) kept += 1
  }
  if (status?.type !== 'none') out.push({ key: 'kept', label: 'Days kept', value: `${kept} of ${days}` })
  return out
}

/** The figure a mark reads as, in the voice its substrate speaks. */
export function markFigure(tracker, mark) {
  if (!mark) return ''
  const substrate = substrateOf(tracker)
  if (mark.kind === 'diamond' || mark.kind === 'diamond-plan') return mark.label || 'step'
  if (substrate === 'time') return `${hoursMins(Number(mark.value) || 0)}${mark.live ? ' recording' : ''}`
  if (substrate === 'list') return mark.stub || mark.label || 'a note'
  if (substrate === 'dataset') return mark.stub || mark.label || 'a row'
  if (substrate === 'game') return mark.stub || 'a match'
  const scale = tracker.value?.scale || 0
  const unit = tracker.value?.unit || ''
  if (mark.kind === 'yes') return 'kept'
  if (mark.kind === 'no') return 'missed'
  if (mark.value == null) return mark.label || ''
  const real = Number(mark.value)
  const shown = Number.isFinite(real) ? formatNum(scale > 0 ? Math.round(real * 10 ** 3) / 10 ** 3 : real) : ''
  return `${shown}${unit ? ` ${unit}` : ''}`
}

/**
 * @param {object|null} tracker   the selected mark's track
 * @param {object|null} mark      from utils/timeline.js#marksFor
 */
export function MarkInspector({
  tracker,
  mark,
  entries = [],
  now = new Date(),
  onCleared,
  // With nothing selected the column still reads a track — the one a clock is
  // running on, else the first on the board — so §C.2's three blocks
  // (selection, this week, spec) are all there instead of one hint over
  // 320px of empty paper.
  fallback = null,
  fallbackEntries = [],
}) {
  if (!tracker) {
    const name = fallback?.value?.name || ''
    return (
      <Inspector>
        <InspectorSection label="Selected">
          <p className="mt-meta mt-dim mt-mt-1">
            Tap a mark to read it here. Drag the ruler to move the window, or press T for today.
          </p>
        </InspectorSection>
        {fallback ? (
          <>
            <InspectorSection label={`This week · ${name}`}>
              {weekFigures(fallback, fallbackEntries, now).map((f) => (
                <div key={f.key} className="mt-between mt-meta">
                  <span className="mt-dim">{f.label}</span>
                  <span className="mt-ink">{f.value}</span>
                </div>
              ))}
            </InspectorSection>
            <InspectorSection label={`Spec · ${name}`}>
              <div className="mt-home-spec">
                {specLines(fallback).map((sp) => (
                  <div key={sp.key}>
                    <span className="mt-dim">{sp.label}:</span> {sp.value}
                  </div>
                ))}
              </div>
            </InspectorSection>
          </>
        ) : null}
      </Inspector>
    )
  }

  const when = mark?.date ? dayName(parseDayKey(String(mark.date).slice(0, 10))) : ''
  const name = tracker.value?.name || 'Untitled'
  const entry = mark?.entry || null
  const milestoneId = mark?.milestone?.id || null

  return (
    <Inspector>
      <InspectorSection label={mark ? 'Selected mark' : 'Selected track'}>
        <div className="mt-flex mt-gap-2 mt-mt-1">
          <Sw label={tracker} size="xl" />
          <span className="mt-h">
            {name}
            {when ? ` · ${when}` : ''}
          </span>
        </div>
        {mark ? <div className="mt-meta mt-dim mt-mt-1">{markFigure(tracker, mark)}</div> : null}
        <div className="mt-flex mt-gap-3 mt-mt-2">
          <LogEntryActions
            tracker={tracker}
            entry={entry}
            milestoneId={milestoneId}
            onDone={onCleared}
          />
        </div>
      </InspectorSection>

      <InspectorSection label="This week">
        {weekFigures(tracker, entries, now).map((f) => (
          <div key={f.key} className="mt-between mt-meta">
            <span className="mt-dim">{f.label}</span>
            <span className="mt-ink">{f.value}</span>
          </div>
        ))}
      </InspectorSection>

      <InspectorSection label="Spec">
        <div className="mt-home-spec">
          {specLines(tracker).map((s) => (
            <div key={s.key}>
              <span className="mt-dim">{s.label}:</span> {s.value}
            </div>
          ))}
        </div>
      </InspectorSection>
    </Inspector>
  )
}

/**
 * The Ledger's inspector: the selected cell's figure, its note, and the same
 * two actions. The store keeps no edit history, so nothing here strikes a
 * correction (§F).
 */
export function CellInspector({ tracker, cell, entries = [], now = new Date(), onCleared }) {
  if (!tracker || !cell) {
    return (
      <Inspector>
        <InspectorSection label="Selected cell">
          <p className="mt-meta mt-dim mt-mt-1">
            Days down, tracks across. Click a cell to read it here.
          </p>
        </InspectorSection>
      </Inspector>
    )
  }

  const day = cell.date ? dayName(parseDayKey(cell.date)) : ''
  const onDay = (entries || []).filter((e) => e.value?.date === cell.date)
  const entry = onDay.length ? onDay[onDay.length - 1] : null
  const note = entry?.value?.note || ''
  const scale = tracker.value?.scale || 0
  const unit = tracker.value?.unit || ''
  // Silence, not a false zero: a day with nothing logged reads as nothing.
  const figure = !onDay.length
    ? '—'
    : substrateOf(tracker) === 'time'
      ? hoursMins(onDay.reduce((n, e) => n + (Number(e.value?.value) || 0), 0))
      : cell.text || '—'
  const sub =
    substrateOf(tracker) === 'number' && entry?.value?.value != null
      ? `${unit || ''}`.trim()
      : ''

  return (
    <Inspector>
      <InspectorSection label="Selected cell">
        <div className="mt-flex mt-gap-2 mt-mt-1">
          <Sw label={tracker} size="xl" />
          <span className="mt-h">
            {tracker.value?.name || 'Untitled'}
            {day ? ` · ${day}` : ''}
          </span>
        </div>
        <div className="mt-fig mt-mt-1">
          {figure}
          {sub ? <span className="mt-meta mt-dim"> {sub}</span> : null}
        </div>
        {note ? <p className="mt-meta mt-dim mt-mt-1">{note}</p> : null}
        {!entry ? <p className="mt-meta mt-dim mt-mt-1">Nothing logged on this day.</p> : null}
        <div className="mt-flex mt-gap-3 mt-mt-2">
          <LogEntryActions tracker={tracker} entry={entry} onDone={onCleared} />
        </div>
      </InspectorSection>

      <InspectorSection label="This week">
        {weekFigures(tracker, entries, now).map((f) => (
          <div key={f.key} className="mt-between mt-meta">
            <span className="mt-dim">{f.label}</span>
            <span className="mt-ink">{f.value}</span>
          </div>
        ))}
      </InspectorSection>

      <InspectorSection label={`Spec · ${tracker.value?.name || 'Track'}`}>
        <div className="mt-home-spec">
          {specLines(tracker).map((s) => (
            <div key={s.key}>
              <span className="mt-dim">{s.label}:</span> {s.value}
            </div>
          ))}
        </div>
      </InspectorSection>
    </Inspector>
  )
}

export default MarkInspector
