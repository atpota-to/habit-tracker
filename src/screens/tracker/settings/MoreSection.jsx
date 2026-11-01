// More (a tracker's settings): Duplicate, Archive or Unarchive, Export, and
// Delete, which says how many entries go with it and asks first. A delete
// leaves the page first and then deletes, so the page never shows the gap
// it leaves; a failure says so.
import { useState } from 'react'
import { useLocation, useNavigate } from 'react-router-dom'
import { Button, ResponsiveSheet } from '../../../ui'
import { TRACKERS_PATH, keepVisit, trackerPath } from '../../../app/nav.js'
import { copyTracker, deleteTracker, spaceOf, toggleArchive, useTrackers } from '../../../state/trackerStore.js'
import { pushToast } from '../../../state/toastStore.js'
import { substrateOf } from '../../../constants/kinds.js'
import { exportTrackerCsv, exportTrackerJson } from '../../../utils/exportData.js'
import { plural } from '../../../utils/trackerSettings.js'
import { copyName } from '../../../utils/trackerForm.js'
import { SECTION_TITLES, SectionWrap } from './Sections.jsx'
import { madeState } from '../../shared/MissingRecord.jsx'
import s from './Form.module.css'

/**
 * @param {{ tracker: object, entries?: object[], onLeave?: () => void }} props
 *   onLeave: called just before Delete leaves the page (nothing is left to
 *   save, so the page's unsaved-changes question stays out of the way)
 */
export default function MoreSection({ tracker, entries = [], onLeave, headingLevel = 2, bare = false }) {
  const navigate = useNavigate()
  const location = useLocation()
  // A project's linked steps are done when their tracker's goal is (derived, never stored).
  const { trackers, entriesByTracker } = useTrackers()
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
  const exportable = project ? steps > 0 : n > 0
  const exportNote = project
    ? steps
      ? `A file of its ${plural(steps, 'step', 'steps')}, saved to this device.`
      : 'No steps yet, so nothing to export.'
    : n
      ? `A file of its ${plural(n, 'entry', 'entries')}, saved to this device.`
      : 'Nothing logged yet, so nothing to export.'

  const duplicate = async () => {
    setBusy(true)
    try {
      const copy = await copyTracker(substrateOf(tracker), { ...v, name: copyName(v.name) }, undefined, { space: spaceOf(tracker) })
      if (copy) {
        const toast = pushToast(`Made ${copy.value?.name || 'a copy'}.`)
        // Unsaved edits here still ask before the page goes (the copy is of the saved tracker).
        // Settings opened cold: the copy's page is still the visit's first (keepVisit), so its Back stays in the app.
        navigate(trackerPath(copy.uri), { replace: true, state: keepVisit(location, madeState(toast)) })
      }
    } finally {
      setBusy(false)
    }
  }
  const archive = async () => {
    await toggleArchive(tracker)
    pushToast(archived ? `${name} is back in your trackers.` : `${name} is archived. Its history stays.`)
  }
  const remove = () => {
    // Leave first: the store drops the tracker at once, and this page would
    // otherwise swap to "not here" under its own dialog.
    onLeave?.()
    navigate(TRACKERS_PATH, { replace: true })
    deleteTracker(tracker).then(
      () => pushToast(`Deleted ${name}.`),
      () => pushToast(`Couldn't delete ${name}. Try again.`, 'error'),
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
        <div className={s.tight}>
          <div className={s.actions}>
            <Button variant="secondary" size="sm" disabled={!exportable} onClick={() => exportTrackerCsv(tracker, entries, { trackers, entriesByTracker })}>
              Export CSV
            </Button>
            <Button variant="secondary" size="sm" disabled={!exportable} onClick={() => exportTrackerJson(tracker, entries)}>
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
            <Button full onClick={remove}>
              Delete
            </Button>
          </>
        }
      />
    </SectionWrap>
  )
}
