import { useState } from 'react'
import { useParams, useNavigate } from 'react-router-dom'
import RecordPage from './RecordPage.jsx'
import { TrackerSettings } from './TrackerDetailSheet.jsx'
import Btn from './grain/Btn.jsx'
import EmptyState from './grain/EmptyState.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useResolvedDid } from '../hooks/useResolvedDid.js'
import { useTrackers } from '../state/trackerStore.js'
import { recordUri, recordPathForUri } from '../utils/sheetRoutes.js'

// The standalone edit page: /profile/:actor/:nsid/:rkey/edit. Reuses the same
// settings block the mobile detail sheet renders (name/goal/config/visibility/
// folders/…). Only the owner of a tracker record can edit; anything else routes
// back to the read-only view.
export default function RecordEdit() {
  const { actor, nsid, rkey } = useParams()
  const navigate = useNavigate()
  const { session } = useAuth()
  const { trackers } = useTrackers()
  const did = useResolvedDid(actor)
  const uri = did ? recordUri(did, nsid, rkey) : null
  const isMe = did && did === session?.did
  const tracker = uri ? trackers.find((t) => t.uri === uri) : null
  const [confirm, setConfirm] = useState(false)

  if (!isMe || !tracker) {
    return (
      <RecordPage title="Not editable">
        <EmptyState
          label="Not editable here"
          action={
            uri ? (
              <Btn to={recordPathForUri(uri)}>Back to the record</Btn>
            ) : (
              <Btn to="/">Back home</Btn>
            )
          }
        >
          This record isn’t one of your trackers, so there is nothing to edit on this page.
        </EmptyState>
      </RecordPage>
    )
  }

  return (
    // The kicker was the raw NSID — 204px of "to.atpota.tracker.number" cut to
    // 186px at 320px, and developer vocabulary over a settings screen. The
    // record's collection is on its read view, one tap away.
    <RecordPage title={tracker.value?.name || 'tracker'} kicker="Editing" icon={tracker.value?.icon}>
      <TrackerSettings tracker={tracker} onClose={() => navigate('/')} confirm={confirm} setConfirm={setConfirm} />
    </RecordPage>
  )
}
