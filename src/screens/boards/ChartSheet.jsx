// Add a chart to a board, or change one (plan P6.8; D4b's sheet anatomy, a
// centred dialog from 1000px): which tracker, what to draw (a line of each
// day, bars by day, week, month or year, a calendar, or one figure), over
// how long, how a bar adds up, what a dataset chart reads, the goal line,
// and an optional name. A live picture of the chart sits at the top. Every
// write is the store's (createWidget, updateWidget, deleteWidget), offline
// first. A saved chart of a public tracker can be shared to Bluesky (P6.14:
// its figure as the tile shows it, through the composer, linking to the
// tracker's public page). Share to Bluesky sits under the live picture, and
// while the sheet holds changes it waits with its reason (save first): the
// post is always the saved chart, so nothing unsaved is dropped and nothing
// you aren't looking at is posted. A chart of a tracker off your profile
// says why it can't be shared; one in a space never is, and nothing offers it.
// Charting a tracker from your private space keeps the board there too (D-47):
// the sheet says so before a public board moves. One in a group's space can't
// go on a board, and the sheet says why (the sameRepo rule).
import { useEffect, useId, useMemo, useRef, useState } from 'react'
import { Button, Checkbox, Field, FieldLabel, Icons, PrivacyNote, ResponsiveSheet, Segmented, Select } from '../../ui'
import { boardTakes, createWidget, updateWidget, useTrackers } from '../../state/trackerStore.js'
import { openBskyCompose } from '../../state/uiStore.js'
import { useAuth } from '../../hooks/useAuth.js'
import { chartSharePayload } from '../../utils/shareBoard.js'
import { inSpace, shareableTracker } from '../../utils/shareText.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { substrateOf } from '../../constants/kinds.js'
import {
  AGGREGATIONS,
  BOARD_MOVES,
  CHART_TITLE_MAX,
  PERIODS,
  RANGES,
  boardName,
  chartKinds,
  archivedChartable,
  chartPickList,
  chartRefusal,
  defaultDraft,
  draftFields,
  draftFromWidget,
  hasGoalLine,
  sourceOptions,
  statOptions,
} from '../../utils/dashboard.js'
import WidgetTile from './WidgetTile.jsx'
import { useMinute } from '../../hooks/useMinute.js'
import s from './Boards.module.css'

/**
 * @param {{ open, onClose, dashboard, widget?: object|null, phone?: boolean,
 *   onSaved?: (widget) => void, onRemove?: (widget) => void }} props
 *   `widget` set: edit it (Remove sits beside Save); else add a new chart.
 */
export default function ChartSheet({ open, onClose, dashboard, widget = null, phone = false, onSaved, onRemove }) {
  const store = useTrackers()
  const now = useMinute()
  const list = useMemo(() => chartPickList(store.trackers), [store.trackers])
  const editing = !!widget
  const trackerById = (uri) => store.trackers.find((t) => t.uri === uri) || null
  const refusalOf = (t) => chartRefusal(t, dashboard, boardTakes(dashboard, t))
  // A new chart starts on a tracker the board takes as it is.
  const firstPick = () => list.find((t) => !refusalOf(t) && boardTakes(dashboard, t) === 'yes') || list[0] || null
  const [draft, setDraft] = useState(() => {
    if (widget) return draftFromWidget(widget, trackerById(widget.value?.tracker))
    return defaultDraft(firstPick())
  })
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')
  const { session } = useAuth()
  const kindId = useId()
  const periodId = useId()
  const reasonId = useId()
  const shareReasonId = useId()

  // A sheet opened again (a different chart, or Add after Edit) starts from that chart.
  const key = `${open}|${widget?.uri || ''}`
  const seeded = useRef(key)
  useEffect(() => {
    if (seeded.current === key) return
    seeded.current = key
    if (!open) return
    setError('')
    if (widget) setDraft(draftFromWidget(widget, trackerById(widget.value?.tracker)))
    else setDraft(defaultDraft(firstPick()))
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [key])

  const tracker = trackerById(draft.trackerUri)
  const refusal = tracker ? refusalOf(tracker) : list.length ? 'Pick a tracker to chart.' : ''
  const moves = !!tracker && !refusal && boardTakes(dashboard, tracker) === 'moves'
  const entries = (tracker && store.entriesByTracker[tracker.uri]) || []
  const isDataset = substrateOf(tracker) === 'dataset'
  const type = draft.type
  const goalLine = !!tracker && hasGoalLine(tracker, entries, now) && (type === 'line' || type === 'area' || type === 'bar')
  const patch = (p) => setDraft((d) => ({ ...d, ...p }))

  // Picking another tracker starts from what fits it, keeping a name already typed.
  const pickTracker = (uri) => {
    const t = trackerById(uri)
    setDraft((d) => ({ ...defaultDraft(t), title: d.title }))
  }

  const fields = tracker ? draftFields(draft, tracker) : null
  const previewWidget = fields ? { uri: 'preview', value: { ...fields, dashboard: dashboard?.uri } } : null

  // The saved chart (not the draft) is what a post shares, so Share waits
  // while the sheet holds changes: closing for the composer would drop them.
  const savedTracker = widget ? trackerById(widget.value?.tracker) : null
  const share = editing && savedTracker ? chartSharePayload({ widget, tracker: savedTracker, entries: store.entriesByTracker[savedTracker.uri] || [], session, now }) : null
  const changed = !!(editing && share && JSON.stringify(draft) !== JSON.stringify(draftFromWidget(widget, savedTracker)))
  // Off your profile: it can't be posted, and the sheet says why (one in a space never is).
  const shareLocked = editing && savedTracker && !inSpace(savedTracker) && !shareableTracker(savedTracker)
  const shareChart = () => {
    if (!share || changed) return
    onClose()
    // Once the sheet has handed focus back to the chart's Edit, so the composer returns it there.
    setTimeout(() => openBskyCompose(share), 60)
  }

  const save = async () => {
    if (!tracker || refusal || busy) return
    setBusy(true)
    setError('')
    try {
      const f = draftFields(draft, tracker)
      // An edit that clears the name puts the tracker's name back (title: undefined would keep the old one).
      const res = editing ? await updateWidget(widget, { ...f, title: f.title || '' }) : await createWidget(dashboard.uri, f)
      if (res === null) return // the store refused it and said why
      onSaved?.(editing ? widget : res)
      onClose()
    } catch {
      // Plain words, never the exception's (spec §10.5).
      setError('That didn’t save. Try again.')
    } finally {
      setBusy(false)
    }
  }

  const options = list.map((t) => ({
    value: t.uri,
    label: `${t.value?.name || 'Untitled'}${t.space ? ' (private space)' : ''}`,
  }))

  let body
  if (!list.length) {
    // Every chartable one archived: unarchiving is the way, not making another.
    const archivedOnly = archivedChartable(store.trackers) > 0
    const allArchived = store.trackers.every((t) => t.value?.archivedAt)
    body = archivedOnly ? (
      <p className={s.line}>
        {allArchived ? 'Every tracker is archived. Unarchive one to chart it.' : 'Your trackers that log a number, a time, a note or a row are archived. Unarchive one to chart it.'}
      </p>
    ) : (
      <p className={s.line}>No tracker can be charted yet. Make one that logs a number, a time, a note or a row, and chart it here.</p>
    )
  } else {
    body = (
      <div className={s.form}>
        {previewWidget && !refusal && (
          <div className={s.preview} aria-label="How the chart will look" role="group">
            <WidgetTile as="div" preview widget={previewWidget} tracker={tracker} entries={entries} phone={phone} />
          </div>
        )}
        {share && (
          <div className={s.shareRow}>
            <Button
              variant="secondary"
              size="sm"
              icon={<Icons.share size={16} />}
              onClick={shareChart}
              aria-disabled={changed ? 'true' : undefined}
              aria-describedby={changed ? shareReasonId : undefined}
            >
              Share to Bluesky
            </Button>
            {changed && (
              <p id={shareReasonId} className={s.shareNote}>
                Save the chart first, then share it.
              </p>
            )}
          </div>
        )}
        {shareLocked && <p className={s.shareNote}>{`${savedTracker.value?.name || 'This tracker'} is off your profile, so this chart isn’t shared to Bluesky.`}</p>}
        <div className={s.tight}>
          <FieldLabel as="span">Tracker</FieldLabel>
          <Select look="sunken" label="Tracker" value={draft.trackerUri} onChange={pickTracker} options={options} aria-describedby={refusal ? reasonId : undefined} />
        </div>
        {refusal && tracker ? (
          tracker.space ? (
            <PrivacyNote id={reasonId} kind="space" notEncrypted={SPACE_COPY.notEncrypted} size="md" tone="ink">
              {refusal}
            </PrivacyNote>
          ) : (
            <p id={reasonId} className={s.reason}>
              <Icons.alert size={16} />
              {refusal}
            </p>
          )
        ) : (
          tracker && (
            <>
              {moves && (
                <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted} size="md" tone="ink">
                  {BOARD_MOVES}
                </PrivacyNote>
              )}
              <div className={s.tight}>
                <FieldLabel id={kindId} as="span">
                  Chart
                </FieldLabel>
                <Segmented kind="radio" labelledBy={kindId} value={type} onChange={(v) => patch({ type: v })} items={chartKinds(widget?.value?.type)} />
              </div>
              {isDataset && <Select look="sunken" label="What the chart reads" lead="Reads" value={draft.source} onChange={(v) => patch({ source: v })} options={sourceOptions(tracker)} />}
              {type === 'bar' && (
                <>
                  <div className={s.tight}>
                    <FieldLabel id={periodId} as="span">
                      One bar for each
                    </FieldLabel>
                    <Segmented kind="radio" labelledBy={periodId} value={draft.period} onChange={(v) => patch({ period: v })} items={PERIODS} />
                  </div>
                  <Select look="sunken" label="Each bar shows" lead="Each bar shows" value={draft.aggregation} onChange={(v) => patch({ aggregation: v })} options={AGGREGATIONS} />
                </>
              )}
              {/* "Days the goal was met" only for a goal met day by day (or week by week). */}
              {type === 'stat' && <Select look="sunken" label="The figure" lead="Figure" value={draft.stat} onChange={(v) => patch({ stat: v })} options={statOptions(tracker)} />}
              {type !== 'stat' && type !== 'distribution' && (
                <Select look="sunken" label="Over" lead="Over" value={Number(draft.rangeDays) || 0} onChange={(v) => patch({ rangeDays: v })} options={RANGES} />
              )}
              {goalLine && <Checkbox label="Show the goal line" checked={!!draft.showGoal} onChange={(e) => patch({ showGoal: e.target.checked })} />}
              <Field
                label="Name"
                note="optional"
                placeholder={tracker.value?.name || 'Chart'}
                value={draft.title}
                maxLength={CHART_TITLE_MAX}
                onChange={(e) => patch({ title: e.target.value })}
                autoComplete="off"
              />
            </>
          )
        )}
        {error && (
          <p className={s.reason} role="alert">
            <Icons.alert size={16} />
            {error}
          </p>
        )}
      </div>
    )
  }

  const footer = editing ? (
    <>
      <Button variant="secondary" onClick={() => onRemove?.(widget)}>
        Remove
      </Button>
      <Button variant="primary" full busy={busy} busyLabel="Saving" disabled={!tracker || !!refusal} onClick={save}>
        Save
      </Button>
    </>
  ) : (
    <>
      <Button variant="secondary" onClick={onClose}>
        Cancel
      </Button>
      {/* With nothing to chart, only the way out. */}
      {list.length > 0 && (
        <Button variant="primary" full busy={busy} busyLabel="Adding" disabled={!tracker || !!refusal} onClick={save}>
          Add the chart
        </Button>
      )}
    </>
  )

  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={editing ? 'Change the chart' : 'Add a chart'}
      description={dashboard ? `On ${boardName(dashboard)}` : undefined}
      footer={footer}
    >
      {body}
    </ResponsiveSheet>
  )
}
