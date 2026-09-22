import { useEffect, useMemo, useState } from 'react'
import { useParams, useNavigate, Link } from 'react-router-dom'
import PageFrame from './PageFrame.jsx'
import ChallengeDetailSheet from './ChallengeDetailSheet.jsx'
import FolderSheet from './FolderSheet.jsx'
import SheetScreenControls from './SheetScreenControls.jsx'
import SoloHead from './solo/SoloHead.jsx'
import SoloBody from './solo/SoloBody.jsx'
import SoloFoot from './solo/SoloFoot.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Words from './mt/Words.jsx'
import Empty from './mt/Empty.jsx'
import Inspector, { InspectorSection } from './mt/Inspector.jsx'
import { TextArea } from './mt/Field.jsx'
import { specItems } from './mt/spec.js'
import { useAuth } from '../hooks/useAuth.js'
import { useIsMobile } from '../hooks/useIsMobile.js'
import { useClosePage } from '../hooks/useClosePage.js'
import { useRecordUri } from '../hooks/useRecordUri.js'
import { useWakeLock } from '../hooks/useWakeLock.js'
import { useTrackers } from '../state/trackerStore.js'
import { useScreen, exitFocus } from '../state/screenStore.js'
import { getRecordFromPds } from '../utils/didResolver.js'
import { TRACKER_COLLECTIONS } from '../services/trackerService.js'
import { splitAtUri, recordPathForUri } from '../utils/sheetRoutes.js'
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
 * A permalink for one record — `/profile/:actor/:nsid/:rkey` — and the SOLO
 * (MULTITRACK §G): your own track opens here, from a lane's label, a Log
 * line, a Mark row, anywhere.
 *
 * The solo is head → body → the foot, its ONE place to write. On a phone the
 * foot is the dock's action row — a Scrub, the transport, "+ Row" — at the
 * thumb, where Solo-*.dc.html draw it; on desktop it sits at the end of the
 * column (the desk foot is 56px and centred, and a Scrub wants the column's
 * width) and the inspector holds the spec lines (Desktop-Timeline.dc.html;
 * "This week" is the body's, once, and there is no inspector on a phone). The bar's right slot carries the two screen
 * words (Keep awake · Focus; focus mode hides the bar, the word row and the
 * tabs and leaves the mechanic) and, on desktop, the boxed Settings word;
 * on a phone Settings is the last row of the page.
 *
 * Anything else — a league, a folder, another account's record, a
 * non-tracker NSID — renders read-only, and a league renders its own page.
 */
export default function RecordView() {
  const { actor, nsid, rkey } = useParams()
  const navigate = useNavigate()
  const isMobile = useIsMobile()
  const close = useClosePage('/')
  const { session } = useAuth()
  const { trackers, entriesByTracker } = useTrackers()
  // Either route shape (a public record, a record in a space) — the hook
  // resolves a handle when the URL carries one.
  const uri = useRecordUri()
  const parts = uri ? splitAtUri(uri) : null
  const did = parts?.did || null
  const inSpace = !!parts?.space
  const isMe = did && did === session?.did
  const substrate = NSID_TO_SUBSTRATE[nsid] || null

  const ownTracker = uri ? trackers.find((t) => t.uri === uri) : null

  // Keep awake / focus (state/screenStore.js) belong to the solo: the lock is
  // held while either is on, and focus mode is left behind with the page.
  const { keepAwake, focus } = useScreen()
  useWakeLock(!!ownTracker && (keepAwake || focus))
  useEffect(() => () => exitFocus(), [])

  const [fetched, setFetched] = useState(null)
  const [status, setStatus] = useState('idle')
  const ownPage = nsid === TRACKER_COLLECTIONS.challenge || nsid === TRACKER_COLLECTIONS.folder
  useEffect(() => {
    // A record in a space is never on a public PDS endpoint: if the store
    // does not hold it, there is nothing to fetch.
    if (!did || ownTracker || ownPage || inSpace) return undefined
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
  }, [did, nsid, rkey, ownTracker, ownPage, inSpace])

  if (ownTracker) {
    const sub = substrateOf(ownTracker)
    const entries = entriesByTracker[ownTracker.uri] || []
    const settingsTo = recordPathForUri(uri, 'edit')
    const right = (
      <>
        <SheetScreenControls />
        {isMe && !isMobile ? (
          <Btn variant="line" size="s" to={settingsTo}>
            Settings
          </Btn>
        ) : null}
      </>
    )
    const foot =
      isMe && isMobile ? (
        <div className="mt-solo-dockfoot">
          <SoloFoot tracker={ownTracker} entries={entries} onSettings={() => navigate(settingsTo)} />
        </div>
      ) : null
    return (
      <PageFrame
        title={`Solo · ${soloKind(ownTracker)}`}
        back="Tracks"
        onClose={close}
        right={right}
        foot={foot}
        narrow={false}
        align="top"
      >
        <div className="mt-solo-page">
          <div>
            <SoloHead tracker={ownTracker} entries={entries} />
            {ownTracker.value?.description ? (
              <p className="mt-copy mt-solo-lede">{ownTracker.value.description}</p>
            ) : null}
            <SoloBody tracker={ownTracker} entries={entries} />

            {/* Desktop: the foot stays IN FLOW at the end of the column. */}
            {isMe && !isMobile ? (
              <div className="mt-solo-pagefoot">
                <SoloFoot tracker={ownTracker} entries={entries} onSettings={() => navigate(settingsTo)} />
              </div>
            ) : null}

            <Section>
              <Group>
                <Row
                  k="Settings"
                  v="Every option this track has"
                  t="›"
                  to={settingsTo}
                  ariaLabel="Open this track's settings"
                />
              </Group>
            </Section>
          </div>
          {/* Desktop only: on a phone the column IS the page, and the body
              already carries "This week", so the inspector holds the spec. */}
          {isMobile ? null : (
          <Inspector>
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
          )}
        </div>
      </PageFrame>
    )
  }

  // A league permalink: the league's own page (§G) — it declares its own
  // chrome (the name in the bar, join / bind / invite in the dock).
  if (nsid === TRACKER_COLLECTIONS.challenge) {
    return <ChallengeDetailSheet uri={uri} />
  }
  // A folder's record path is its own editor page (the same one /folder/new
  // opens for a new folder).
  if (nsid === TRACKER_COLLECTIONS.folder) {
    return <FolderSheet uri={uri} />
  }

  const value = fetched?.value || null
  const title = value?.name || value?.displayName || rkey
  return (
    <PageFrame title={title} back="Back" onClose={close}>
      {status === 'loading' ? <p className="mt-copy mt-dim mt-mt-3">Loading the record…</p> : null}
      {inSpace && !value ? (
        <Empty
          title="Not on this device"
          copy="This record lives in a space. It reads here once the space has loaded, and only for its members."
          action={<Btn to="/">Back to your tracks</Btn>}
        />
      ) : null}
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
            Owned by <Link to={`/profile/${did}`}>{actor || did}</Link>
          </p>
        </>
      ) : null}
    </PageFrame>
  )
}
