// From another app (a number tracker's settings; plan P6.9): what it counts
// and since when, Change (the connection form), Bring in past history, and
// Disconnect (what it already counted stays). A number tracker with nothing
// logged yet can be connected from here, in the source's words (its unit and
// precision are set with it); one with days logged, or a rating, points to a
// new tracker from another app instead, and a connected one keeps its source
// once it has counted days.
//
// One whose every day was counted from another app (it was connected, then
// disconnected) can connect again; those days stay as they were counted.
//
// The connection writes at once, apart from the page's one Save: connecting
// and disconnecting change how the tracker is logged, so the page's draft
// follows them (onConnected, onDisconnected), and an edit open here counts as
// unsaved for the page's leave guard (onDirty). Focus follows the body as it
// swaps: into the form when it opens, back to the section's action after.
//
// One whose group is closed to you (utils/spacesView.js#closedLockOf): every
// action here writes to it, so each stays in reach but writes nothing, with
// the line why beside them (as More does).
import { useEffect, useId, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { Button, Field, ResponsiveSheet } from '../../../ui'
import { NEW_TRACKER_PATH } from '../../../app/nav.js'
import { useConnectionEditor } from '../../../hooks/useConnectionEditor.js'
import { useCheckinConfig, useConnectionNote, useTrackers } from '../../../state/trackerStore.js'
import { pushToast } from '../../../state/toastStore.js'
import { closedLockOf } from '../../../utils/spacesView.js'
import { askedIn } from '../../../utils/trackerPage.js'
import { changesSource, checkinStopWords, recountWords, summaryRows } from '../../../utils/connectionForm.js'
import { shortDate } from '../../../utils/dates.js'
import { colorIdOf } from '../../../utils/trackerGlyph.js'
import ConnectionFields, { autoUnitHint } from './ConnectionFields.jsx'
import { PrecisionField } from './FieldsEditor.jsx'
import { SECTION_TITLES, SectionWrap } from './Sections.jsx'
import { connectionNoteWords } from './connectionNote.js'
import f from './Form.module.css'

/** New tracker with "From another app" already chosen. */
export const NEW_AUTO_TRACKER_PATH = `${NEW_TRACKER_PATH}?kind=auto`

const EMPTY = []

/**
 * The unit, and for a total how precise: set with a first connection, a new
 * source or another way of counting. The precision stays while the save
 * keeps days counted at it (useConnectionEditor's `scaleFixed`), and then
 * shows, fixed, wherever it isn't whole numbers.
 */
function ShapeFields({ ed }) {
  const metric = ed.draft?.metric || 'count'
  const since = shortDate(ed.connection?.connectedAt)
  const lock = ed.connected && since ? `fixed by the days before ${since}` : 'fixed by the days it counted'
  const precision = metric === 'sum' || (ed.scaleFixed && ed.saveScale > 0)
  return (
    <div className={f.pair}>
      <div className={f.pairNarrow}>
        <Field label="Unit" value={ed.unit} maxLength={16} placeholder={autoUnitHint(ed.draft)} autoComplete="off" onChange={(e) => ed.setUnit(e.target.value)} />
      </div>
      {precision && (
        <div className={f.pairWide}>
          {/* Set with what it counts, so no "fixed once you log" here. */}
          {ed.scaleFixed ? <PrecisionField value={ed.saveScale} locked note={lock} onChange={() => {}} /> : <PrecisionField value={ed.scale} onChange={ed.setScale} note="" />}
        </div>
      )}
    </div>
  )
}

/**
 * @param {{ tracker: object, online?: boolean, onConnected?: (c: object, fields: object|null) => void,
 *   onDisconnected?: () => void, onDirty?: (dirty: boolean) => void, pageDirty?: boolean,
 *   headingLevel?: number, bare?: boolean }} props
 *   pageDirty: the page's own Save is showing, so this one steps down to a
 *   secondary button (one ink button per screen).
 */
export default function ConnectionSection({ tracker, online = true, onConnected, onDisconnected, onDirty, pageDirty = false, headingLevel = 2, bare = false }) {
  const { entriesByTracker } = useTrackers()
  const config = useCheckinConfig()
  const entries = entriesByTracker?.[tracker.uri] || EMPTY
  const ed = useConnectionEditor(tracker, { onSaved: onConnected, entries })
  const noted = connectionNoteWords(useConnectionNote(tracker.uri), tracker.value?.connection)
  const [confirm, setConfirm] = useState(false)
  const [tried, setTried] = useState(false)
  const whyId = useId()
  // Its group is closed to you: connecting, changing, bringing in history and
  // disconnecting would all write there, so they stay in reach but write
  // nothing, with the line why beside them.
  const lock = closedLockOf(tracker)
  const lockId = useId()
  const held = (fn) => (lock ? () => pushToast(lock.line, 'info') : fn)
  const lockProps = lock ? { 'aria-disabled': true, 'aria-describedby': lockId } : {}
  const lockLine = lock ? (
    <p id={lockId} className={f.note}>
      {lock.line}
    </p>
  ) : null
  const name = tracker.value?.name || 'this tracker'
  const inner = bare ? headingLevel : headingLevel + 1
  const c = ed.connection

  // The page's leave guard hears about an edit open here.
  const dirtyRef = useRef(onDirty)
  dirtyRef.current = onDirty
  useEffect(() => {
    dirtyRef.current?.(ed.dirty)
  }, [ed.dirty])
  useEffect(() => () => dirtyRef.current?.(false), [])

  // The body swaps as the editor opens and closes, taking the focused button
  // with it: focus moves into the form, or back to the section's action.
  const bodyRef = useRef(null)
  const actionRef = useRef(null)
  const [focusTo, setFocusTo] = useState(null)
  useEffect(() => {
    if (!focusTo) return undefined
    const id = requestAnimationFrame(() => {
      const root = bodyRef.current
      const el =
        focusTo === 'form'
          ? root?.querySelector('input[type="radio"]:checked') || root?.querySelector('input[type="radio"], input:not([type="hidden"]), select')
          : actionRef.current
      el?.focus()
      setFocusTo(null)
    })
    return () => cancelAnimationFrame(id)
  }, [focusTo, ed.editing, ed.connected])

  // Disconnect writes at once; the page's draft follows it (logged by hand
  // from now on), so the rest of the settings match the record.
  const disconnect = async () => {
    setConfirm(false)
    // Refused (its group closed to you): the store said why, and the page keeps the connection.
    if (await ed.disconnect()) onDisconnected?.()
    setFocusTo('action')
  }
  const begin = () => {
    setTried(false)
    ed.begin()
    setFocusTo('form')
  }
  const cancel = () => {
    ed.cancel()
    setFocusTo('action')
  }
  const save = async () => {
    if (ed.blocker) {
      setTried(true)
      // Nothing chosen yet: focus goes to where it counts from, which now says so.
      if (!String(ed.draft?.collection || '').trim()) setFocusTo('form')
      return
    }
    if (await ed.save()) setFocusTo('action')
  }

  const newTracker = (
    <Button ref={actionRef} variant="secondary" size="sm" href={NEW_AUTO_TRACKER_PATH} linkAs={Link}>
      New tracker from another app
    </Button>
  )

  let body
  if (ed.editing && ed.draft) {
    const moved = ed.connected && changesSource(c, ed.draft)
    const settings = ed.connected && !moved
    const asked = askedIn(tracker, config?.value?.checkins || [])
    const notes = !ed.connected
      ? [
          checkinStopWords(asked.list.filter((x) => !x.paused).map((x) => x.name)),
          tracker.value?.goal?.type ? 'Its goal stays and measures what it counts from now on.' : '',
        ].filter(Boolean)
      : [settings ? recountWords(c, ed.draft) : ''].filter(Boolean)
    body = (
      <div className={f.stack}>
        <ConnectionFields
          connection={ed.draft}
          onChange={ed.setDraft}
          onSource={ed.pickSource}
          onMetric={ed.pickMetric}
          scale={ed.shapes ? ed.saveScale : ed.storedScale}
          unit={ed.shapes ? ed.unit : tracker.value?.unit || ''}
          counted={ed.again}
          color={colorIdOf(tracker)}
          importPast={ed.importPast}
          onImportPast={ed.setImportPast}
          connectedAt={settings ? c?.connectedAt || null : null}
          backfilledAt={settings ? c?.backfilledAt || null : null}
          changed={ed.changed}
          locked={ed.locked}
          shapeFields={ed.shapes ? <ShapeFields ed={ed} /> : null}
          mode={settings ? 'settings' : 'create'}
          tried={tried}
          headingLevel={inner}
        />
        {notes.map((n) => (
          <p key={n} className={f.note}>
            {n}
          </p>
        ))}
        {tried && ed.blocker && (
          <p id={whyId} className={f.note} role="status">
            {ed.blocker}.
          </p>
        )}
        {lockLine}
        <div className={f.actions}>
          <Button variant="secondary" size="sm" onClick={cancel} disabled={ed.saving}>
            Cancel
          </Button>
          <Button
            variant={pageDirty ? 'secondary' : 'primary'}
            size="sm"
            busy={ed.saving}
            busyLabel={ed.connected ? 'Saving' : 'Connecting'}
            aria-describedby={lock ? lockId : tried && ed.blocker ? whyId : undefined}
            aria-disabled={lock ? true : undefined}
            onClick={held(save)}
          >
            {ed.connected ? 'Save the connection' : 'Connect it'}
          </Button>
        </div>
        {!online && !ed.connected && <p className={f.note}>You're offline. It starts counting once you're back online.</p>}
      </div>
    )
  } else if (ed.connected) {
    body = (
      <div className={f.stack}>
        <ul className={f.reads}>
          {summaryRows(c).map((r) => (
            <li key={r.id} className={f.readRow}>
              <span className={f.readTitle}>{r.title}</span>
              <span className={f.readValue}>{r.value}</span>
            </li>
          ))}
        </ul>
        <p className={f.note}>
          It logs itself, so there’s nothing to log by hand. It catches up each time you open the app.
          {online ? '' : " Bringing in past history needs a connection, and you're offline."}
        </p>
        {/* Its last catch-up couldn't count (useConnectionNote): why, and what would work. */}
        {noted && <p className={f.note}>{noted.settings}</p>}
        {lockLine}
        <div className={f.actions}>
          <Button ref={actionRef} variant="secondary" size="sm" onClick={held(begin)} {...lockProps}>
            Change it
          </Button>
          <Button variant="secondary" size="sm" busy={ed.backfilling} busyLabel="Bringing in past history" disabled={!online} onClick={held(ed.backfill)} {...lockProps}>
            Bring in past history
          </Button>
          <Button variant="secondary" size="sm" onClick={held(() => setConfirm(true))} {...lockProps}>
            Disconnect
          </Button>
        </div>
      </div>
    )
  } else {
    // One row: whether it can count records here, and the way to. Every day
    // counted from another app (it was disconnected): it can connect again.
    const value = ed.again ? 'Disconnected' : ed.offer.can ? 'Not connected' : ed.offer.why === 'rating' ? 'Not for a rating' : 'Only before you log'
    body = (
      <div className={f.stack}>
        <ul className={f.reads}>
          <li className={f.readRow}>
            <span className={f.readTitle}>Count records from another app</span>
            <span className={f.readValue}>{value}</span>
          </li>
        </ul>
        {ed.offer.can && lockLine}
        <div className={f.actions}>
          {ed.offer.can ? (
            <Button ref={actionRef} variant="secondary" size="sm" onClick={held(begin)} {...lockProps}>
              {ed.again ? 'Connect it again' : 'Connect it'}
            </Button>
          ) : (
            newTracker
          )}
        </div>
      </div>
    )
  }

  return (
    <SectionWrap bare={bare} title={SECTION_TITLES.connection} headingLevel={headingLevel}>
      <div ref={bodyRef} className={f.stack}>
        {body}
      </div>
      <ResponsiveSheet
        open={confirm}
        onClose={() => setConfirm(false)}
        title={`Disconnect ${name}?`}
        description="What it has counted stays. From now on you log it by hand."
        footer={
          <>
            <Button variant="secondary" onClick={() => setConfirm(false)}>
              Keep it connected
            </Button>
            <Button full onClick={disconnect}>
              Disconnect
            </Button>
          </>
        }
      />
    </SectionWrap>
  )
}
