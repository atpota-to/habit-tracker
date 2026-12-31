// More (a tracker's settings): Duplicate, Archive or Unarchive, Export, and
// Delete, which says how many entries go with it and asks first. A delete
// leaves the page first and then deletes, so the page never shows the gap
// it leaves; a failure says so.
//
// Private fields (D-26, P8.3): a form's export holds its whole rows, the
// private columns' values joined in from your private space. Until this
// session has read those (hooks/usePrivateInputLocks.js#usePrivatePartsHold
// 'loading') Export waits and says so; where they can't be read on this
// device ('unavailable') it exports what it has and says which columns are
// left out. A form with no private column reads exactly as before.
//
// A workout's private routes (D-28, P8.6) are in the same parts, on its
// imported rows (`auto`: only an import carries a route), over
// usePrivateInputLocks.js#useRouteHold. The CSV carries no route, so only
// Export JSON waits for them, and both say where they can't be read.
import { useState } from 'react'
import { useNavigate } from 'react-router-dom'
import { Button, ResponsiveSheet } from '../../../ui'
import { TRACKERS_PATH, trackerPath, useLeaveRecord } from '../../../app/nav.js'
import { askWhoCanSee } from '../../../app/overlays.js'
import { copyTracker, deleteTracker, getDefaultVisibility, refuseFull, spaceOf, toggleArchive, usePartsState, useTrackers } from '../../../state/trackerStore.js'
import { pushToast } from '../../../state/toastStore.js'
import { substrateOf } from '../../../constants/kinds.js'
import { exportTrackerCsv, exportTrackerJson } from '../../../utils/exportData.js'
import { privateFieldKeys } from '../../../utils/fieldPrivacy.js'
import { usePrivatePartsHold, useRouteHold } from '../../../hooks/usePrivateInputLocks.js'
import { plural } from '../../../utils/trackerSettings.js'
import { copyName } from '../../../utils/trackerForm.js'
import { SECTION_TITLES, SectionWrap } from './Sections.jsx'
import { madeState } from '../../shared/MissingRecord.jsx'
import { readOnlyWords } from '../../../utils/limits.js'
import LimitNote from '../../shared/LimitNote.jsx'
import s from './Form.module.css'

const joinNames = (xs) => (xs.length <= 1 ? xs.join('') : `${xs.slice(0, -1).join(', ')} and ${xs[xs.length - 1]}`)
const ROUTES = 'its routes'

/**
 * The export's note while a form's private values aren't all here: null
 * when nothing waits (`hold` null), else the words for 'loading' (`lead`
 * waits: "Export", or "Export JSON" when only the routes keep it) or
 * 'unavailable' (exported without them). `names` are the private columns'
 * labels, then ROUTES; `files` the note's usual first words ("A file of its
 * 12 entries, saved to this device").
 */
function privateExportNote(hold, names, files, lead = 'Export') {
  if (!hold || !names.length) return null
  const list = joinNames(names)
  const they = names.length === 1 && names[0] !== ROUTES ? 'it’s' : 'they’re'
  if (hold === 'loading') return `${lead} waits for ${list}: ${they} kept in your private space, which hasn’t loaded yet.`
  return `${files}, without ${list}: ${they} kept in your private space, which isn’t available here.`
}

/**
 * @param {{ tracker: object, entries?: object[], onLeave?: () => void }} props
 *   onLeave: called just before Delete leaves the page (nothing is left to
 *   save, so the page's unsaved-changes question stays out of the way)
 */
export default function MoreSection({ tracker, entries = [], onLeave, headingLevel = 2, bare = false }) {
  const navigate = useNavigate()
  const leave = useLeaveRecord(tracker.uri, TRACKERS_PATH)
  // A project's linked steps are done when their tracker's goal is (derived, never stored).
  const { trackers, entriesByTracker } = useTrackers()
  // A linked step whose goal reads a private column waits for the parts too (utils/project.js#goalPartsHold).
  const partsState = usePartsState()
  const [confirm, setConfirm] = useState(false)
  const [busy, setBusy] = useState(false)
  const v = tracker.value || {}
  const name = v.name || 'this tracker'
  const archived = !!v.archivedAt
  const n = entries.length
  // A project logs no entries: its steps are its data, and the export
  // (utils/exportData.js#trackerCsv) writes them.
  const project = substrateOf(tracker) === 'project'
  const steps = project ? (v.milestones || []).length : 0
  // A form's private values: null (nothing to wait for), 'loading' or 'unavailable'.
  const partsHold = usePrivatePartsHold(tracker, entries)
  const routesHold = useRouteHold(tracker, entries)
  const hold = !project && n > 0 ? partsHold : null
  // A workout's private routes: null, 'loading' (Export JSON waits) or 'unavailable'.
  const routeWait = !project && n > 0 && entries.some((e) => e?.value?.auto) ? routesHold : null
  const privateNames = hold ? privateFieldKeys(tracker).map((k) => String((v.fields || []).find((f) => f?.key === k)?.label || k).trim()) : []
  const heldState = hold === 'loading' || routeWait === 'loading' ? 'loading' : hold || routeWait
  const csvWaits = hold === 'loading' && privateNames.length > 0
  const heldNote = privateExportNote(heldState, routeWait ? [...privateNames, ROUTES] : privateNames, `A file of its ${plural(n, 'entry', 'entries')}, saved to this device`, csvWaits ? 'Export' : 'Export JSON')
  const exportable = project ? steps > 0 : n > 0 && !csvWaits
  const jsonExportable = project ? steps > 0 : n > 0 && !(heldNote && heldState === 'loading')
  const exportNote = project
    ? steps
      ? `A file of its ${plural(steps, 'step', 'steps')}, saved to this device.`
      : 'No steps yet, so nothing to export.'
    : heldNote
      ? heldNote
      : n
        ? `A file of its ${plural(n, 'entry', 'entries')}, saved to this device.`
        : 'Nothing logged yet, so nothing to export.'

  const duplicate = async () => {
    if (refuseFull()) return
    const space = spaceOf(tracker)
    const record = { ...v, name: copyName(v.name) }
    // A health one asks; any other is never more visible than this one (D-35).
    const starts = v.visibility === 'public' ? getDefaultVisibility() : 'unlisted'
    const who = space ? { space } : await askWhoCanSee(record, { name: record.name, starts, action: 'Duplicate' })
    if (!who) return
    setBusy(true)
    try {
      const copy = await copyTracker(substrateOf(tracker), record, undefined, who)
      if (copy) {
        const toast = pushToast(`Made ${copy.value?.name || 'a copy'}.`)
        // Unsaved edits here still ask before the page goes (the copy is of the saved tracker).
        navigate(trackerPath(copy.uri), { replace: true, state: madeState(toast) })
      }
    } finally {
      setBusy(false)
    }
  }
  const archive = async () => {
    const { ok } = await toggleArchive(tracker)
    if (!ok) return
    pushToast(archived ? `${name} is back in your trackers.` : `${name} is archived. Its history stays.`)
  }
  const remove = () => {
    // Leave first: the store drops the tracker at once, and this page would
    // otherwise swap to "not here" under its own dialog.
    onLeave?.()
    leave(() =>
      deleteTracker(tracker).then(
        () => pushToast(`Deleted ${name}.`),
        () => pushToast(`Couldn't delete ${name}. Try again.`, 'error'),
      ),
    )
  }

  return (
    <SectionWrap bare={bare} title={SECTION_TITLES.more} headingLevel={headingLevel}>
      <div className={s.stack}>
        <div className={s.actions}>
          <Button variant="secondary" size="sm" onClick={duplicate} busy={busy && !confirm} busyLabel="Copying">
            Duplicate
          </Button>
          <Button variant="secondary" size="sm" onClick={archive}>
            {archived ? 'Unarchive' : 'Archive'}
          </Button>
        </div>
        {archived && <p className={s.note}>Archived: kept with its history, out of your lists and check-ins, and nothing can be logged until it is back.</p>}
        {tracker.overLimit && <LimitNote>{readOnlyWords(tracker.overLimit)}</LimitNote>}
        <div className={s.tight}>
          <div className={s.actions}>
            <Button variant="secondary" size="sm" disabled={!exportable} onClick={() => exportTrackerCsv(tracker, entries, { trackers, entriesByTracker, partsState })}>
              Export CSV
            </Button>
            <Button variant="secondary" size="sm" disabled={!jsonExportable} onClick={() => exportTrackerJson(tracker, entries)}>
              Export JSON
            </Button>
          </div>
          <p className={s.note}>{exportNote}</p>
        </div>
        <div>
          <Button variant="secondary" size="sm" onClick={() => setConfirm(true)}>
            Delete {name}
          </Button>
        </div>
      </div>
      <ResponsiveSheet
        open={confirm}
        onClose={() => !busy && setConfirm(false)}
        title={`Delete ${name}?`}
        description={n ? `This deletes ${name} and its ${plural(n, 'entry', 'entries')} from your account. It can't be undone.` : `This deletes ${name} from your account. It can't be undone.`}
        footer={
          <>
            <Button variant="secondary" onClick={() => setConfirm(false)} disabled={busy}>
              Keep it
            </Button>
            <Button full data-final="" onClick={remove}>
              Delete
            </Button>
          </>
        }
      />
    </SectionWrap>
  )
}
