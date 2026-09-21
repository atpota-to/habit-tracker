import { useState } from 'react'
import { useParams, useNavigate } from 'react-router-dom'
import PageFrame from './PageFrame.jsx'
import RecordEditSection from './RecordEditSection.jsx'
import { TrackerSettings } from './TrackerSettings.jsx'
import Btn from './mt/Btn.jsx'
import Empty from './mt/Empty.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useClosePage } from '../hooks/useClosePage.js'
import { useRecordUri } from '../hooks/useRecordUri.js'
import { useTrackers, deleteTracker } from '../state/trackerStore.js'
import { splitAtUri, recordPathForUri } from '../utils/sheetRoutes.js'
import { setNextNav } from '../utils/navDirection.js'
import { plural } from '../utils/trackSettingsView.js'

/**
 * The settings page — `/profile/:actor/:nsid/:rkey/edit` — and, with a
 * `:section`, one of its editors (goal · fields · categories) as a page of
 * its own with its Save in the dock (RecordEditSection).
 *
 * Settings.dc.html's bar reads "‹ Run · SETTINGS": the back word names what
 * you are going back TO. The dock's action row is "Done" — or, while the
 * delete confirm is open under the Delete row, "Keep it · Delete Run and 71
 * entries", the count in the words and the irreversible tap never one
 * thumb-width from anything else. Only the owner of a track can edit;
 * anything else routes back to the read-only record.
 */
export default function RecordEdit() {
  const { section } = useParams()
  const navigate = useNavigate()
  const { session } = useAuth()
  const { trackers, entriesByTracker } = useTrackers()
  // Either route shape (a public record, a record in a space).
  const uri = useRecordUri()
  const did = uri ? splitAtUri(uri)?.did || null : null
  const isMe = did && did === session?.did
  const tracker = uri ? trackers.find((t) => t.uri === uri) : null
  const entries = tracker ? entriesByTracker[tracker.uri] || [] : []
  // Back is the solo: pop to it when the app pushed this page, else replace.
  const close = useClosePage(uri ? recordPathForUri(uri) : '/')
  const [confirm, setConfirm] = useState(false)

  if (!isMe || !tracker) {
    return (
      <PageFrame title="Not editable" back="Back" onClose={close}>
        <Empty
          title="Not editable here"
          copy="This record isn’t one of your tracks, so there is nothing to edit on this page."
          action={uri ? <Btn to={recordPathForUri(uri)}>Back to the record</Btn> : <Btn to="/">Back to your tracks</Btn>}
        />
      </PageFrame>
    )
  }

  if (section) return <RecordEditSection section={section} tracker={tracker} entries={entries} uri={uri} />

  const name = tracker.value?.name || 'Track'
  const count = entries.length
  const del = async () => {
    setConfirm(false)
    await deleteTracker(tracker)
    // The track is gone, and so is the solo under this page: home, in its place.
    setNextNav('pop')
    navigate('/', { replace: true, viewTransition: true })
  }
  const foot = confirm ? (
    <>
      <Btn variant="text" onClick={() => setConfirm(false)}>
        Keep it
      </Btn>
      <Btn onClick={del}>
        Delete {name}
        {count ? ` and ${plural(count, 'entry', 'entries')}` : ''}
      </Btn>
    </>
  ) : (
    <>
      <span className="mt-meta mt-dim mt-ellipsis">Changes write to your repository as you make them.</span>
      <Btn onClick={close}>Done</Btn>
    </>
  )

  return (
    <PageFrame title="Settings" back={name.length <= 16 ? name : 'Back'} onClose={close} foot={foot}>
      <TrackerSettings tracker={tracker} entries={entries} onClose={close} confirm={confirm} setConfirm={setConfirm} />
    </PageFrame>
  )
}
