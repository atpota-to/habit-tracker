// From another app (a number tracker's settings): what it counts and since
// when, bringing in the past, and Disconnect (what it already counted stays).
// Connecting a tracker from here is P6.9; until then the row says so.
import { Button } from '../../../ui'
import { useConnectionEditor } from '../../../hooks/useConnectionEditor.js'
import { shortDate } from '../../../utils/dates.js'
import { sourceWords } from '../../../utils/trackerForm.js'
import { SECTION_TITLES, SectionWrap } from './Sections.jsx'
import s from './Form.module.css'

const METRIC_WORDS = { count: 'How many a day', distinct: 'New ones a day', sum: 'A total a day' }

export default function ConnectionSection({ tracker, online = true, onDisconnected, headingLevel = 2, bare = false }) {
  const ed = useConnectionEditor(tracker)
  const c = ed.connection
  // Disconnect writes at once; the page's draft follows it (logged by hand
  // from now on), so the rest of the settings match the record.
  const disconnect = async () => {
    await ed.disconnect()
    onDisconnected?.()
  }
  return (
    <SectionWrap bare={bare} title={SECTION_TITLES.connection} headingLevel={headingLevel}>
      {ed.connected ? (
        <div className={s.stack}>
          <ul className={s.reads}>
            <li className={s.readRow}>
              <span className={s.readTitle}>Counts</span>
              <span className={s.readValue}>{sourceWords(c.collection)}</span>
            </li>
            <li className={s.readRow}>
              <span className={s.readTitle}>As</span>
              <span className={s.readValue}>{METRIC_WORDS[c.metric] || METRIC_WORDS.count}</span>
            </li>
            <li className={s.readRow}>
              <span className={s.readTitle}>Since</span>
              <span className={s.readValue}>{shortDate(c.connectedAt) || 'It was connected'}</span>
            </li>
            <li className={s.readRow}>
              <span className={s.readTitle}>The days before</span>
              <span className={s.readValue}>{c.backfilledAt ? `Brought in ${shortDate(c.backfilledAt)}` : 'Not brought in'}</span>
            </li>
          </ul>
          <p className={s.note}>It logs itself, so it has nothing to log by hand.{online ? '' : " Bringing in the past needs a connection, and you're offline."}</p>
          <div className={s.actions}>
            <Button variant="secondary" size="sm" busy={ed.backfilling} busyLabel="Bringing in the past" disabled={!online} onClick={ed.backfill}>
              Bring in the past
            </Button>
            <Button variant="secondary" size="sm" onClick={disconnect}>
              Disconnect
            </Button>
          </div>
        </div>
      ) : (
        <ul className={s.reads}>
          <li className={s.readRow}>
            <span className={s.readTitle}>Count records from another app</span>
            <span className={s.readValue}>Not here yet</span>
          </li>
        </ul>
      )}
    </SectionWrap>
  )
}
