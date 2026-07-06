import { useState, useEffect } from 'react'
import { useParams, Link } from 'react-router-dom'
import { Pencil } from 'lucide-react'
import RecordPage from './RecordPage.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import NumberDetail from './NumberDetail.jsx'
import ListDetail from './ListDetail.jsx'
import StructuredDetail from './StructuredDetail.jsx'
import TimeDetail from './TimeDetail.jsx'
import ProjectDetail from './ProjectDetail.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useResolvedDid } from '../hooks/useResolvedDid.js'
import { useTrackers } from '../state/trackerStore.js'
import { getRecordFromPds } from '../utils/didResolver.js'
import { TRACKER_COLLECTIONS } from '../services/trackerService.js'
import { recordUri, recordPathForUri } from '../utils/sheetRoutes.js'
import { SUBSTRATE_META, substrateStyle, substrateOf } from '../constants/kinds.js'

const NSID_TO_SUBSTRATE = {
  [TRACKER_COLLECTIONS.number]: 'number',
  [TRACKER_COLLECTIONS.time]: 'time',
  [TRACKER_COLLECTIONS.list]: 'list',
  [TRACKER_COLLECTIONS.dataset]: 'dataset',
  [TRACKER_COLLECTIONS.project]: 'project',
}

// A standalone permalink page for a single record: /profile/:actor/:nsid/:rkey.
// Own tracker records render the rich per-substrate detail body (reused from the
// mobile sheet) with an Edit button; anything else (a challenge/folder, another
// user's record, or a non-tracker NSID) renders a read-only structured view.
export default function RecordView() {
  const { actor, nsid, rkey } = useParams()
  const { session } = useAuth()
  const { trackers, entriesByTracker } = useTrackers()
  const did = useResolvedDid(actor)
  const uri = did ? recordUri(did, nsid, rkey) : null
  const isMe = did && did === session?.did
  const substrate = NSID_TO_SUBSTRATE[nsid] || null

  // Own tracker (in the offline-first store): render it richly.
  const ownTracker = uri ? trackers.find((t) => t.uri === uri) : null

  // Otherwise fetch the raw record for a read-only view.
  const [fetched, setFetched] = useState(null)
  const [status, setStatus] = useState('idle')
  useEffect(() => {
    if (!did || ownTracker) return
    let alive = true
    setStatus('loading')
    getRecordFromPds(did, nsid, rkey)
      .then((r) => {
        if (!alive) return
        setFetched(r || null)
        setStatus(r ? 'ready' : 'missing')
      })
      .catch(() => alive && setStatus('missing'))
    return () => {
      alive = false
    }
  }, [did, nsid, rkey, ownTracker])

  const editAction =
    isMe && ownTracker ? (
      <Link className="btn" to={recordPathForUri(uri, 'edit')}>
        <Pencil size={15} /> Edit
      </Link>
    ) : null

  if (ownTracker) {
    const sub = substrateOf(ownTracker)
    const entries = entriesByTracker[ownTracker.uri] || []
    const meta = SUBSTRATE_META[sub] || SUBSTRATE_META.number
    return (
      <RecordPage
        title={ownTracker.value?.name || 'Tracker'}
        kicker={meta?.label}
        actions={editAction}
      >
        <div className="record-hero" style={substrateStyle(sub)}>
          <div className="tcard-icon">
            <TrackerGlyph icon={ownTracker.value?.icon} substrate={sub} size={22} />
          </div>
          {ownTracker.value?.description && <div className="small secondary">{ownTracker.value.description}</div>}
        </div>
        <div className="stack gap-16" style={substrateStyle(sub)}>
          {sub === 'number' && <NumberDetail tracker={ownTracker} entries={entries} />}
          {sub === 'time' && <TimeDetail tracker={ownTracker} entries={entries} />}
          {sub === 'list' && <ListDetail tracker={ownTracker} entries={entries} />}
          {sub === 'dataset' && <StructuredDetail tracker={ownTracker} entries={entries} />}
          {sub === 'project' && <ProjectDetail tracker={ownTracker} />}
        </div>
      </RecordPage>
    )
  }

  const value = fetched?.value || null
  const title = value?.name || value?.displayName || rkey
  return (
    <RecordPage title={title} kicker={nsid}>
      {status === 'loading' && <p className="muted">Loading record…</p>}
      {status === 'missing' && (
        <div className="empty">
          <h3>Record not found</h3>
          <p className="muted" style={{ marginTop: 6 }}>
            This record may be private to the app’s surfaces, deleted, or on a PDS we couldn’t reach.
          </p>
        </div>
      )}
      {value && (
        <div className="stack gap-16">
          {substrate && (
            <div className="record-hero" style={substrateStyle(substrate)}>
              <div className="tcard-icon">
                <TrackerGlyph icon={value.icon} substrate={substrate} size={22} />
              </div>
              {value.description && <div className="small secondary">{value.description}</div>}
            </div>
          )}
          <GenericRecordFields value={value} />
          <div className="tiny muted">
            Owned by{' '}
            <Link to={`/profile/${did}`}>{actor}</Link>
          </div>
        </div>
      )}
    </RecordPage>
  )
}

// A flat, read-only rendering of a record's own fields — enough to see what an
// arbitrary AT Protocol record holds without a per-type editor. Nested objects
// and arrays are shown as compact JSON.
function GenericRecordFields({ value }) {
  const entries = Object.entries(value || {}).filter(([k]) => k !== '$type')
  if (!entries.length) return null
  return (
    <dl className="record-fields">
      {entries.map(([k, v]) => (
        <div className="record-field" key={k}>
          <dt>{k}</dt>
          <dd>{typeof v === 'object' && v !== null ? <code>{JSON.stringify(v)}</code> : String(v)}</dd>
        </div>
      ))}
    </dl>
  )
}
