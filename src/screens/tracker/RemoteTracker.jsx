// Someone else's public tracker at its permalink (data-map §6.6): read off its
// owner's PDS (hooks/useRemoteRecord; never a record in a space, which is not
// on a public endpoint), shown read only, with "Track this too" to make your
// own copy (copyTracker: the same setup, none of their entries, your default
// visibility, D-20). No edit controls: it is not yours.
import { useId, useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { Button, Empty, List, ListRow, Loading, PageBody, SkeletonText, SolidHero, SolidPanel } from '../../ui'
import { Screen, ScreenHeader } from '../../app/Screen.jsx'
import { FRIENDS_PATH, profilePath, trackerPath, useBack } from '../../app/nav.js'
import { copyTracker, getDefaultVisibility } from '../../state/trackerStore.js'
import { useSync } from '../../state/syncStore.js'
import { pushToast } from '../../state/toastStore.js'
import { useRemoteRecord } from '../../hooks/useRemoteRecord.js'
import { TRACKER_COLLECTIONS } from '../../services/trackerService.js'
import { splitAtUri } from '../../utils/permalinks.js'
import { foreignCopy, goalRowWords } from '../../utils/trackerPage.js'
import { INPUT_WORDS } from '../../utils/goalText.js'
import { TrackerGlyph, colorOf } from './TrackerIcon.jsx'
import s from './Tracker.module.css'

const substrateForNsid = (nsid) => Object.keys(TRACKER_COLLECTIONS).find((k) => TRACKER_COLLECTIONS[k] === nsid) || null
const KIND_WORDS = { time: 'a timer', list: 'notes', dataset: 'rows of fields', game: 'games and matches', project: 'steps' }

export default function RemoteTracker({ uri }) {
  const titleId = useId()
  const navigate = useNavigate()
  const p = splitAtUri(uri)
  const back = useBack(p?.did ? profilePath(p.did) : FRIENDS_PATH, p?.did ? 'Profile' : 'Friends')
  const { record, status } = useRemoteRecord(p?.did, p?.collection, p?.rkey, { space: p?.space || null })
  const [busy, setBusy] = useState(false)
  const { online } = useSync()
  const substrate = substrateForNsid(p?.collection)

  if (status !== 'ready' || !record?.value || !substrate) {
    const loading = status === 'loading' || status === 'idle'
    // A record in a space is never on a public endpoint, so this page can't
    // read it (members included); a public one may just need the network.
    let why = 'It may have been deleted, or its owner’s server did not answer. Try again later.'
    if (p?.space) why = 'It is kept in a private space, and this page can’t open a tracker from a space yet.'
    else if (!online) why = 'It needs a connection to load. Try again once you are back online.'
    return (
      <Screen name="tracker" labelledBy={titleId}>
        <ScreenHeader back={back} title="Tracker" titleId={titleId} />
        <PageBody className={s.state}>
          <div className={s.stateInner}>
            {loading && !p?.space ? (
              <Loading label="Loading the tracker">
                <SkeletonText lines={3} />
              </Loading>
            ) : (
              <Empty title="This tracker can't be shown" live>
                {why}
              </Empty>
            )}
          </div>
        </PageBody>
      </Screen>
    )
  }

  const tracker = { uri, substrate, value: record.value }
  const v = record.value
  const name = v.name || 'Untitled'
  const what = substrate === 'number' ? INPUT_WORDS[v.inputMethod] || 'an amount' : KIND_WORDS[substrate] || ''
  const goal = goalRowWords(tracker)

  const trackToo = async () => {
    if (busy) return
    setBusy(true)
    try {
      const copy = await copyTracker(substrate, foreignCopy(v), { uri, did: p.did }, { visibility: getDefaultVisibility() })
      if (copy?.uri) {
        pushToast(`${name} is in your trackers now`, 'success', 3000)
        navigate(trackerPath(copy.uri))
      }
    } finally {
      setBusy(false)
    }
  }

  return (
    <Screen name="tracker" labelledBy={titleId}>
      <div className={s.page}>
        <SolidHero
          color={colorOf(tracker)}
          back={back}
          eyebrow="Someone else's tracker"
          icon={<TrackerGlyph tracker={tracker} size={24} />}
          title={name}
          titleId={titleId}
          description={v.description || undefined}
        />
        <SolidPanel className={s.panel}>
          <div className={s.mainCol}>
            <List label="About this tracker">
              {what && <ListRow size="md" title="What it tracks" value={what[0].toUpperCase() + what.slice(1)} />}
              {goal != null && <ListRow size="md" title="Goal" value={goal} />}
              <ListRow size="md" title="Whose it is" value="See their profile" href={profilePath(p.did)} linkAs={Link} />
            </List>
            <p className={s.note}>Track this too makes your own copy: the same setup, none of their entries.</p>
            <div className={s.copyRow}>
              <Button busy={busy} busyLabel="Copying" icon={undefined} onClick={trackToo}>
                Track this too
              </Button>
            </div>
          </div>
        </SolidPanel>
      </div>
    </Screen>
  )
}
