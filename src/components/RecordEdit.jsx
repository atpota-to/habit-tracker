import { useState } from 'react'
import { useParams, useNavigate } from 'react-router-dom'
import RecordPage from './RecordPage.jsx'
import { TrackerSettings } from './TrackerSettings.jsx'
import Btn from './mt/Btn.jsx'
import Empty from './mt/Empty.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useResolvedDid } from '../hooks/useResolvedDid.js'
import { useTrackers } from '../state/trackerStore.js'
import { recordUri, recordPathForUri } from '../utils/sheetRoutes.js'

/**
 * The standalone settings page — `/profile/:actor/:nsid/:rkey/edit`.
 *
 * The same settings screen the solo opens behind its "Settings ›" row, as a
 * page. Only the owner of a track can edit; anything else routes back to the
 * read-only record.
 */
export default function RecordEdit() {
  const { actor, nsid, rkey } = useParams()
  const navigate = useNavigate()
  const { session } = useAuth()
  const { trackers, entriesByTracker } = useTrackers()
  const did = useResolvedDid(actor)
  const uri = did ? recordUri(did, nsid, rkey) : null
  const isMe = did && did === session?.did
  const tracker = uri ? trackers.find((t) => t.uri === uri) : null
  const entries = tracker ? entriesByTracker[tracker.uri] || [] : []
  const [confirm, setConfirm] = useState(false)

  if (!isMe || !tracker) {
    return (
      <RecordPage title="Not editable" kicker="Back">
        <Empty
          title="Not editable here"
          copy="This record isn’t one of your tracks, so there is nothing to edit on this page."
          action={uri ? <Btn to={recordPathForUri(uri)}>Back to the record</Btn> : <Btn to="/">Back to your tracks</Btn>}
        />
      </RecordPage>
    )
  }

  // Settings.dc.html's bar reads "‹ Run · SETTINGS": the back word names what
  // you are going back TO, which is the track, not the noun "track".
  return (
    <RecordPage title="Settings" kicker={tracker.value?.name || 'Track'}>
      <TrackerSettings
        tracker={tracker}
        entries={entries}
        onClose={() => navigate(recordPathForUri(uri))}
        confirm={confirm}
        setConfirm={setConfirm}
      />
    </RecordPage>
  )
}
