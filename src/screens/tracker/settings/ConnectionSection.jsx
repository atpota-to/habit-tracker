// From another app (a number tracker's settings; plan P6.9): what it counts
// and since when, Change (the connection form), Bring in past history, and
// Disconnect (what it already counted stays). A number tracker that logs by
// hand can be connected from here; a rating can't count records.
//
// The connection writes at once, apart from the page's one Save: connecting
// and disconnecting read the network and change how the tracker is logged,
// so the page's draft follows them (onConnected, onDisconnected).
import { useId, useState } from 'react'
import { Button, ResponsiveSheet } from '../../../ui'
import { useConnectionEditor } from '../../../hooks/useConnectionEditor.js'
import { inputMethodOf } from '../../../constants/kinds.js'
import { changesSource, summaryRows } from '../../../utils/connectionForm.js'
import { colorOf } from '../TrackerIcon.jsx'
import ConnectionFields from './ConnectionFields.jsx'
import { SECTION_TITLES, SectionWrap } from './Sections.jsx'
import f from './Form.module.css'

/**
 * @param {{ tracker: object, online?: boolean, onConnected?: (c: object) => void,
 *   onDisconnected?: () => void, pageDirty?: boolean, headingLevel?: number, bare?: boolean }} props
 *   pageDirty: the page's own Save is showing, so this one steps down to a
 *   secondary button (one ink button per screen).
 */
export default function ConnectionSection({ tracker, online = true, onConnected, onDisconnected, pageDirty = false, headingLevel = 2, bare = false }) {
  const ed = useConnectionEditor(tracker, { onSaved: onConnected })
  const [confirm, setConfirm] = useState(false)
  const [tried, setTried] = useState(false)
  const whyId = useId()
  const name = tracker.value?.name || 'this tracker'
  const inner = bare ? headingLevel : headingLevel + 1
  const c = ed.connection

  // Disconnect writes at once; the page's draft follows it (logged by hand
  // from now on), so the rest of the settings match the record.
  const disconnect = async () => {
    setConfirm(false)
    await ed.disconnect()
    onDisconnected?.()
  }
  const begin = () => {
    setTried(false)
    ed.begin()
  }
  const save = async () => {
    if (ed.blocker) {
      setTried(true)
      return
    }
    await ed.save()
  }

  let body
  if (ed.editing && ed.draft) {
    const moved = ed.connected && changesSource(c, ed.draft)
    body = (
      <div className={f.stack}>
        <ConnectionFields
          connection={ed.draft}
          onChange={ed.setDraft}
          scale={Number(tracker.value?.scale) || 0}
          unit={tracker.value?.unit || ''}
          color={colorOf(tracker)}
          importPast={ed.importPast}
          onImportPast={ed.setImportPast}
          connectedAt={ed.connected && !moved ? c?.connectedAt || null : null}
          mode={ed.connected && !moved ? 'settings' : 'create'}
          tried={tried}
          headingLevel={inner}
        />
        {moved && <p className={f.note}>Counting from somewhere new starts again from today. The days it already counted stay.</p>}
        {!ed.connected && <p className={f.note}>Days you logged by hand stay as they are. From now on it logs itself, so it takes nothing by hand.</p>}
        {tried && ed.blocker && (
          <p id={whyId} className={f.note} role="status">
            {ed.blocker}.
          </p>
        )}
        <div className={f.actions}>
          <Button variant="secondary" size="sm" onClick={ed.cancel} disabled={ed.saving}>
            Cancel
          </Button>
          <Button
            variant={pageDirty ? 'secondary' : 'primary'}
            size="sm"
            busy={ed.saving}
            busyLabel={ed.connected ? 'Saving' : 'Connecting'}
            disabled={!online && !ed.connected}
            aria-describedby={tried && ed.blocker ? whyId : undefined}
            onClick={save}
          >
            {ed.connected ? 'Save the connection' : 'Connect it'}
          </Button>
        </div>
        {!online && !ed.connected && <p className={f.note}>Connecting reads your records, so it needs a connection. You're offline.</p>}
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
          It logs itself, so there is nothing to log by hand. It catches up each time you open the app.
          {online ? '' : " Bringing in past history needs a connection, and you're offline."}
        </p>
        <div className={f.actions}>
          <Button variant="secondary" size="sm" onClick={begin}>
            Change it
          </Button>
          <Button variant="secondary" size="sm" busy={ed.backfilling} busyLabel="Bringing in past history" disabled={!online} onClick={ed.backfill}>
            Bring in past history
          </Button>
          <Button variant="secondary" size="sm" onClick={() => setConfirm(true)}>
            Disconnect
          </Button>
        </div>
      </div>
    )
  } else if (inputMethodOf(tracker) === 'rating') {
    body = (
      <ul className={f.reads}>
        <li className={f.readRow}>
          <span className={f.readTitle}>Count records from another app</span>
          <span className={f.readValue}>Not for a rating</span>
        </li>
        <li>
          <p className={f.note}>A rating can't count records. Make a new tracker from another app instead.</p>
        </li>
      </ul>
    )
  } else {
    body = (
      <div className={f.stack}>
        <ul className={f.reads}>
          <li className={f.readRow}>
            <span className={f.readTitle}>Count records from another app</span>
            <span className={f.readValue}>Not connected</span>
          </li>
        </ul>
        <p className={f.note}>It can count records in your account from another app, like your Bluesky posts, and log itself each day.</p>
        <div className={f.actions}>
          <Button variant="secondary" size="sm" onClick={begin}>
            Connect it
          </Button>
        </div>
      </div>
    )
  }

  return (
    <SectionWrap bare={bare} title={SECTION_TITLES.connection} headingLevel={headingLevel}>
      {body}
      <ResponsiveSheet
        open={confirm}
        onClose={() => setConfirm(false)}
        closeLabel="Keep it connected"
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
