import { useEffect, useMemo, useState } from 'react'
import { useParams, useNavigate, Link } from 'react-router-dom'
import RecordPage from './RecordPage.jsx'
import ChallengeDetailSheet from './ChallengeDetailSheet.jsx'
import SoloHead from './solo/SoloHead.jsx'
import SoloBody from './solo/SoloBody.jsx'
import SoloFoot from './solo/SoloFoot.jsx'
import SoloWeek from './solo/SoloWeek.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Words from './mt/Words.jsx'
import Empty from './mt/Empty.jsx'
import Inspector, { InspectorSection } from './mt/Inspector.jsx'
import { TextArea } from './mt/Field.jsx'
import { specItems } from './mt/spec.js'
import { useAuth } from '../hooks/useAuth.js'
import { useResolvedDid } from '../hooks/useResolvedDid.js'
import { useTrackers } from '../state/trackerStore.js'
import { getRecordFromPds } from '../utils/didResolver.js'
import { TRACKER_COLLECTIONS } from '../services/trackerService.js'
import { recordUri, recordPathForUri } from '../utils/sheetRoutes.js'
import { SUBSTRATE_META, substrateOf } from '../constants/kinds.js'
import { soloKind } from '../utils/soloView.js'

const NSID_TO_SUBSTRATE = {
  [TRACKER_COLLECTIONS.number]: 'number',
  [TRACKER_COLLECTIONS.time]: 'time',
  [TRACKER_COLLECTIONS.list]: 'list',
  [TRACKER_COLLECTIONS.dataset]: 'dataset',
  [TRACKER_COLLECTIONS.game]: 'game',
  [TRACKER_COLLECTIONS.project]: 'project',
}

const VIEWS = [
  { id: 'spec', label: 'Spec' },
  { id: 'json', label: 'Raw JSON' },
]

/** One record field as a spec line. Nested shapes are compact JSON — the raw view is one word away. */
function specValue(v) {
  if (v == null) return '—'
  if (typeof v === 'object') return JSON.stringify(v)
  return String(v)
}

/**
 * An AT Protocol record read two ways: the readable lines and the literal
 * bytes. Nothing about a record is hidden (rule 5); the switch is WORDS.
 */
function RecordBody({ nsid, value }) {
  const [view, setView] = useState('spec')
  const items = useMemo(
    () =>
      Object.entries(value || {})
        .filter(([k]) => k !== '$type')
        .map(([k, v]) => ({ key: k, label: k, value: specValue(v) })),
    [value],
  )
  const json = useMemo(() => JSON.stringify(value ?? {}, null, 2), [value])

  return (
    <Section
      label="Record"
      action={<Words value={view} onChange={setView} options={VIEWS} ariaLabel="How to read this record" />}
    >
      {view === 'spec' ? (
        items.length > 0 ? (
          <Group>
            {items.map((i) => (
              <Row key={i.key} k={i.label} v={i.value} />
            ))}
          </Group>
        ) : (
          <Empty title="No fields" copy="This record carries nothing but its type." />
        )
      ) : (
        <TextArea value={json} rows={16} readOnly spellCheck={false} label={`Raw JSON for ${nsid}`} />
      )}
    </Section>
  )
}

/**
 * A permalink for one record — `/profile/:actor/:nsid/:rkey`.
 *
 * Your own track renders as the SOLO (MULTITRACK §G), the same head, body and
 * foot the sheet shows, with the desktop inspector holding "This week" and the
 * spec lines (Desktop-Timeline.dc.html). Anything else — a challenge, a
 * folder, another account's record, a non-tracker NSID — renders read-only.
 */
export default function RecordView() {
  const { actor, nsid, rkey } = useParams()
  const navigate = useNavigate()
  const { session } = useAuth()
  const { trackers, entriesByTracker, challenges } = useTrackers()
  const did = useResolvedDid(actor)
  const uri = did ? recordUri(did, nsid, rkey) : null
  const isMe = did && did === session?.did
  const substrate = NSID_TO_SUBSTRATE[nsid] || null

  const ownTracker = uri ? trackers.find((t) => t.uri === uri) : null

  const [fetched, setFetched] = useState(null)
  const [status, setStatus] = useState('idle')
  useEffect(() => {
    if (!did || ownTracker) return undefined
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

  if (ownTracker) {
    const sub = substrateOf(ownTracker)
    const entries = entriesByTracker[ownTracker.uri] || []
    const edit =
      isMe ? (
        <Btn variant="line" size="s" to={recordPathForUri(uri, 'edit')}>
          Settings
        </Btn>
      ) : null
    return (
      <RecordPage title={`Solo · ${soloKind(ownTracker)}`} kicker="Tracks" actions={edit}>
        <div className="mt-solo-page">
          <div>
            <SoloHead tracker={ownTracker} entries={entries} />
            {ownTracker.value?.description ? (
              <p className="mt-copy mt-solo-lede">{ownTracker.value.description}</p>
            ) : null}
            <SoloBody tracker={ownTracker} entries={entries} />
            <Section>
              <Group>
                <Row
                  k="Settings"
                  v="Every option this track has"
                  t="›"
                  to={recordPathForUri(uri, 'edit')}
                  ariaLabel="Open this track's settings"
                />
              </Group>
            </Section>
            <RecordBody nsid={nsid} value={ownTracker.value} />
            {/* The page's action row. It stays IN FLOW rather than riding the
                chrome store: the foot's props change every time you log, and a
                node handed to the chrome is captured, not re-rendered. */}
            {isMe ? (
              <div className="mt-solo-pagefoot">
                <SoloFoot
                  tracker={ownTracker}
                  entries={entries}
                  onSettings={() => navigate(recordPathForUri(uri, 'edit'))}
                />
              </div>
            ) : null}
          </div>
          <Inspector>
            <InspectorSection label="This week">
              <SoloWeek tracker={ownTracker} entries={entries} />
            </InspectorSection>
            <InspectorSection label="Spec">
              <div className="mt-solo-speclines">
                {specItems(ownTracker, sub).map((i) => (
                  <div key={i.key}>
                    <span className="mt-dim">{i.label}: </span>
                    {i.value}
                  </div>
                ))}
              </div>
            </InspectorSection>
          </Inspector>
        </div>
      </RecordPage>
    )
  }

  // A league permalink: the league's own body, in the page column (§G). The
  // sheet component renders it in flow when asked; everything it does — join,
  // bind, invite, the spec — works the same.
  if (nsid === TRACKER_COLLECTIONS.challenge) {
    const league = challenges.find((c) => c.uri === uri) || null
    return (
      <RecordPage title={league?.value?.name || 'League'} kicker="Leagues" actions={null}>
        <ChallengeDetailSheet open uri={uri} asPage onClose={() => navigate('/challenges')} />
      </RecordPage>
    )
  }

  const value = fetched?.value || null
  const title = value?.name || value?.displayName || rkey
  return (
    <RecordPage title={title} kicker="Back">
      {status === 'loading' ? <p className="mt-copy mt-dim mt-mt-3">Loading the record…</p> : null}
      {status === 'missing' ? (
        <Empty
          title="Record not found"
          copy="It may be deleted, or on a PDS we couldn’t reach."
          action={<Btn to="/">Back to your tracks</Btn>}
        />
      ) : null}
      {value ? (
        <>
          {value.description ? <p className="mt-copy mt-mt-3">{value.description}</p> : null}
          <RecordBody nsid={nsid} value={value} />
          <Section label="Record type">
            <Group>
              <Row k="collection" v={nsid} />
              <Row k="record key" v={rkey} />
              {substrate ? <Row k="substrate" v={SUBSTRATE_META[substrate]?.label || substrate} /> : null}
            </Group>
          </Section>
          <p className="mt-copy mt-dim mt-mt-3">
            Owned by <Link to={`/profile/${did}`}>{actor}</Link>
          </p>
        </>
      ) : null}
    </RecordPage>
  )
}
