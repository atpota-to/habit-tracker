import { useState, useEffect, useMemo } from 'react'
import { useParams, Link } from 'react-router-dom'
import { Pencil } from 'lucide-react'
import RecordPage from './RecordPage.jsx'
import NumberDetail from './NumberDetail.jsx'
import ListDetail from './ListDetail.jsx'
import StructuredDetail from './StructuredDetail.jsx'
import TimeDetail from './TimeDetail.jsx'
import ProjectDetail from './ProjectDetail.jsx'
import Section from './grain/Section.jsx'
import Btn from './grain/Btn.jsx'
import Segmented from './grain/Segmented.jsx'
import SpecList from './grain/SpecList.jsx'
import EmptyState from './grain/EmptyState.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useResolvedDid } from '../hooks/useResolvedDid.js'
import { useTrackers } from '../state/trackerStore.js'
import { getRecordFromPds } from '../utils/didResolver.js'
import { TRACKER_COLLECTIONS } from '../services/trackerService.js'
import { recordUri, recordPathForUri } from '../utils/sheetRoutes.js'
import { SUBSTRATE_META, substrateOf } from '../constants/kinds.js'

const NSID_TO_SUBSTRATE = {
  [TRACKER_COLLECTIONS.number]: 'number',
  [TRACKER_COLLECTIONS.time]: 'time',
  [TRACKER_COLLECTIONS.list]: 'list',
  [TRACKER_COLLECTIONS.dataset]: 'dataset',
  [TRACKER_COLLECTIONS.project]: 'project',
}

const VIEWS = [
  { value: 'spec', label: 'Spec' },
  { value: 'json', label: 'Raw JSON' },
]

// One record field as a spec line. Scalars read as themselves; nested objects
// and arrays are compact JSON, which is what they are — the raw view is one tap
// away for anything that needs the shape.
function specValue(v) {
  if (v == null) return '—'
  if (typeof v === 'object') return JSON.stringify(v)
  return String(v)
}

function toSpecItems(value) {
  return Object.entries(value || {})
    .filter(([k]) => k !== '$type')
    .map(([k, v]) => ({ key: k, label: k, value: specValue(v), text: specValue(v) }))
}

// SPEC / RAW JSON — an AT Protocol record read two ways. The spec lines are the
// readable form (rule 5: nothing about a record is hidden); the raw JSON is the
// literal bytes, selectable and copyable out of a read-only field.
function RecordBody({ nsid, value }) {
  const [view, setView] = useState('spec')
  const items = useMemo(() => toSpecItems(value), [value])
  const json = useMemo(() => JSON.stringify(value ?? {}, null, 2), [value])
  // The Spec / Raw JSON switch used to ride in the section head's action slot,
  // where it had ~110px and cut "Raw JSON" to "Raw JSO…". It is the block's own
  // control, so it gets the block's width.
  return (
    <Section label="Record">
      <div className="g-mb-3">
        <Segmented value={view} onChange={setView} options={VIEWS} ariaLabel="Record view" block />
      </div>
      {view === 'spec' ? (
        items.length > 0 ? (
          <SpecList items={items} />
        ) : (
          <EmptyState label="No fields">This record carries nothing but its type.</EmptyState>
        )
      ) : (
        <textarea
          className="g-textarea"
          readOnly
          value={json}
          rows={16}
          spellCheck={false}
          aria-label={`Raw JSON for ${nsid}`}
        />
      )}
    </Section>
  )
}

// A standalone permalink page for a single record: /profile/:actor/:nsid/:rkey.
// Own tracker records render the rich per-substrate detail body (reused from the
// mobile sheet) with an Edit button; anything else (a challenge/folder, another
// user's record, or a non-tracker NSID) renders a read-only spec view. Both keep
// the raw record available.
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
      <Btn size="sm" icon={<Pencil size={15} />} to={recordPathForUri(uri, 'edit')}>
        Edit
      </Btn>
    ) : null

  if (ownTracker) {
    const sub = substrateOf(ownTracker)
    const entries = entriesByTracker[ownTracker.uri] || []
    const meta = SUBSTRATE_META[sub] || SUBSTRATE_META.number
    return (
      <RecordPage
        title={ownTracker.value?.name || 'Tracker'}
        kicker={meta?.label}
        icon={ownTracker.value?.icon}
        actions={editAction}
      >
        {/* The identity row that used to sit here repeated the topbar exactly —
            same name, and the substrate as both the kicker and a badge. Only the
            description was new, so only the description stayed. */}
        {ownTracker.value?.description && <p className="g-lede g-mt-3">{ownTracker.value.description}</p>}

        {sub === 'number' && <NumberDetail tracker={ownTracker} entries={entries} />}
        {sub === 'time' && <TimeDetail tracker={ownTracker} entries={entries} />}
        {sub === 'list' && <ListDetail tracker={ownTracker} entries={entries} />}
        {sub === 'dataset' && <StructuredDetail tracker={ownTracker} entries={entries} />}
        {sub === 'project' && <ProjectDetail tracker={ownTracker} />}

        <RecordBody nsid={nsid} value={ownTracker.value} />
      </RecordPage>
    )
  }

  const value = fetched?.value || null
  const title = value?.name || value?.displayName || rkey
  return (
    <RecordPage title={title} kicker={substrate ? SUBSTRATE_META[substrate]?.label : nsid} icon={value?.icon}>
      {status === 'loading' && <p className="g-lede g-mt-4">Loading record…</p>}
      {status === 'missing' && (
        <EmptyState label="Record not found" action={<Btn to="/">Back to your trackers</Btn>}>
          This record may be deleted, or on a PDS we couldn’t reach.
        </EmptyState>
      )}
      {value && (
        <>
          {value.description && <p className="g-lede g-mt-3">{value.description}</p>}

          <RecordBody nsid={nsid} value={value} />

          <Section label="Record type">
            <SpecList
              items={[
                { key: 'nsid', label: 'collection', value: nsid, text: nsid },
                { key: 'rkey', label: 'record key', value: rkey, text: rkey },
              ]}
            />
          </Section>

          <p className="g-lede g-mt-4">
            Owned by <Link to={`/profile/${did}`}>{actor}</Link>
          </p>
        </>
      )}
    </RecordPage>
  )
}
