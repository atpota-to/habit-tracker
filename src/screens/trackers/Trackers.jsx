// Trackers, the list (plan P4.1; spec §6 "Trackers, list"; artboard D4): every
// tracker grouped by the check-in that asks for it (a finished check-in folds
// into one row, "Morning check-in · Done 07:12 · 2"), then "Not in a
// check-in"; or by folder with ?group=folder (D-13). Each row reads its
// figure and takes its one-tap action; the row opens the tracker's page.
// Search matches names and descriptions; archived trackers wait, folded, at
// the foot. This is the direct path (D-15): someone with no check-ins has the
// whole app here. Grouped by folder, the list is where folders are made and
// changed (FolderTools: New folder, and each folder's Edit and Delete), so an
// empty folder keeps its heading here.
import { useId, useMemo, useState } from 'react'
import { Link, useLocation } from 'react-router-dom'
import { Button, Disclosure, Empty, Icons, Loading, PageBody, Select, SkeletonRow } from '../../ui'
import { Screen } from '../../app/Screen.jsx'
import { NEW_TRACKER_PATH } from '../../app/nav.js'
import { useTrackers } from '../../state/trackerStore.js'
import { openOnboarding } from '../../state/onboardingStore.js'
import { useSync } from '../../state/syncStore.js'
import { useLoadErrorCard } from '../../state/loadErrorStore.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useTrackerGroups } from '../../hooks/useTrackerGroups.js'
import { useTrackerClock } from '../../hooks/useTrackerClock.js'
import { countTrackers, filterGroups } from '../../utils/boardGroups.js'
import { archivedTracks, matchesQuery } from '../../utils/trackers.js'
import { TrackersHeader, TrackersPhoneTop } from './TrackersTop.jsx'
import TrackerListRow from './TrackerListRow.jsx'
import FolderMenu, { NewFolderButton } from './FolderTools.jsx'
import { useTrackersView } from './useTrackersView.js'
import { TryAgainButton } from '../shared/MissingRecord.jsx'
import s from './Trackers.module.css'

const plural = (n, one, many) => `${n} ${n === 1 ? one : many}`

/**
 * How the trackers are grouped (D-13: "Group by: Check-in | Folder"). Folder
 * is always offered: grouped by folder, the list makes the first one.
 */
export function GroupSelect({ phone, group, setGroup }) {
  return phone ? (
    <Select
      look="bare"
      size="sm"
      label="Group trackers"
      value={group}
      onChange={setGroup}
      options={[
        { value: 'checkin', label: 'Grouped by check-in' },
        { value: 'folder', label: 'Grouped by folder' },
      ]}
    />
  ) : (
    <Select
      look="outline"
      label="Group by"
      lead="Group by"
      value={group}
      onChange={setGroup}
      options={[
        { value: 'checkin', label: 'Check-in' },
        { value: 'folder', label: 'Folder' },
      ]}
    />
  )
}

/**
 * The states before there is a list: loading, the first load failed (with
 * nothing kept on this device, and nothing made since), nothing yet, nothing
 * matches. An error is said in plain words (spec §10.5), never the
 * exception's: offline, it waits for the connection; online, Try again (busy
 * until the load answers). With nothing yet, on a phone the header's New is
 * the way to make one (one ink button a screen, spec §2.1), so the card
 * offers only the ideas.
 */
export function ListState({ status, total, query, onClear, online = true, phone = false }) {
  if (status === 'error' && !total) {
    return (
      <Empty
        className={s.empty}
        icon={online ? <Icons.alert size={22} /> : <Icons.offline size={22} />}
        title="Your trackers didn’t load"
        live
        action={online ? <TryAgainButton /> : undefined}
      >
        {online ? 'The server didn’t answer. Check your connection and try again.' : 'You’re offline, and they aren’t saved on this device yet. They load once you’re back online.'}
      </Empty>
    )
  }
  if (status !== 'ready' && !total) {
    return (
      <Loading label="Loading your trackers" className={s.empty}>
        <SkeletonRow />
        <SkeletonRow />
        <SkeletonRow />
        <SkeletonRow />
      </Loading>
    )
  }
  if (!total) {
    return (
      <Empty
        className={s.empty}
        title="No trackers yet"
        action={
          <>
            {!phone && (
              <Button href={NEW_TRACKER_PATH} linkAs={Link} icon={<Icons.plus size={18} />}>
                New tracker
              </Button>
            )}
            <Button variant="secondary" onClick={() => openOnboarding()}>
              Show me ideas
            </Button>
          </>
        }
      >
        Make one from scratch, or start from a few ideas.
      </Empty>
    )
  }
  if (query) {
    return (
      <Empty
        className={s.empty}
        title="No trackers match"
        live
        action={
          <Button variant="secondary" onClick={onClear}>
            Clear search
          </Button>
        }
      >
        {`Nothing called “${query.trim()}” in a name or description.`}
      </Empty>
    )
  }
  return null
}

/**
 * A load that failed while there are trackers to show, in one line over them
 * (spec §10.5): the first load failed but some were made since ('error'), or
 * this device's copy didn't refresh (a snapshot, and no whole load this
 * session: `settledAt` without `loadedAt`). null when there is nothing to say.
 */
export function loadNotice({ status, loadedAt, settledAt, total, online = true }) {
  if (!total) return null
  if (status === 'error') return online ? { text: 'Your other trackers didn’t load.', retry: true } : { text: 'Your other trackers load once you’re back online.', retry: false }
  if (status === 'ready' && settledAt && !loadedAt && online) return { text: 'These may be out of date. The server didn’t answer.', retry: true }
  return null
}

/** loadNotice's line: always mounted, so its words are announced when they arrive. */
export function LoadNotice({ notice }) {
  return (
    <div className={notice ? s.loadNote : undefined}>
      <p role="status" className={s.loadNoteText}>
        {notice && (
          <>
            <Icons.alert size={18} />
            <span>{notice.text}</span>
          </>
        )}
      </p>
      {notice?.retry && <TryAgainButton size="sm" variant="text" />}
    </div>
  )
}

function Rows({ list, store, now, running, liveFor }) {
  const ctx = { trackers: store.trackers, entriesByTracker: store.entriesByTracker }
  return list.map((t) => (
    <TrackerListRow
      key={t.uri}
      tracker={t}
      entries={store.entriesByTracker[t.uri] || []}
      now={now}
      ctx={ctx}
      running={running}
      liveSeconds={liveFor(t.uri)}
    />
  ))
}

export default function Trackers() {
  const titleId = useId()
  const phone = useIsMobile()
  const view = useTrackersView()
  const location = useLocation()
  const [searchOpen, setSearchOpen] = useState(false)
  const store = useTrackers()
  const { online } = useSync()
  const groups = useTrackerGroups(view.group, { withEmpty: true })
  const now = useMinute()
  const { running, liveFor } = useTrackerClock()

  const total = countTrackers(groups)
  const shown = filterGroups(groups, view.query)
  const archived = useMemo(() => archivedTracks(store.trackers).filter((t) => matchesQuery(t, view.query)), [store.trackers, view.query])
  // A finished check-in folds into one row at the top (D4); the rest keep
  // their order. While searching nothing folds, so every match shows.
  const searching = !!view.query.trim()
  const folds = (g) => g.state === 'done' && !searching
  const ordered = [...shown.filter(folds), ...shown.filter((g) => !folds(g))]
  const blocked = ListState({ status: store.status, total: total + archived.length, query: '', onClear: null, online, phone })
  const notice = blocked ? null : loadNotice({ ...store, total: total + archived.length, online })
  // The failed first load is said by this card, so the app's toast stands aside (one fact, one place).
  useLoadErrorCard(store.status === 'error')
  const noMatch = !blocked && view.query && !shown.length && !archived.length
  // Every tracker archived: nothing to group, so the page says so over the
  // Archived group, opened (Home's words, AllArchived).
  const allArchived = !blocked && !searching && total === 0 && archived.length > 0
  const rowProps = { store, now, running, liveFor }
  // Grouped by folder, New folder: in the tools row on desktop, at the list's end on a phone.
  const byFolder = view.group === 'folder'
  const archivedFold = archived.length > 0 && (
    <Disclosure
      key={searching ? 'archived-search' : 'archived'}
      className={s.archived}
      title="Archived"
      meta={plural(archived.length, 'tracker', 'trackers')}
      defaultOpen={searching || allArchived || !!location.state?.openArchived}
    >
      <ul role="list" className={`${s.rows} ${s.foldBody}`}>
        <Rows list={archived} {...rowProps} />
      </ul>
    </Disclosure>
  )

  return (
    <Screen name="trackers" labelledBy={titleId}>
      <TrackersHeader
        view="list"
        titleId={titleId}
        phone={phone}
        query={view.query}
        setQuery={view.setQuery}
        search={view.search}
        searchOpen={searchOpen}
        setSearchOpen={setSearchOpen}
      />
      <PageBody className={s.body}>
        <div className={s.listCol}>
          {phone && (
            <TrackersPhoneTop
              view="list"
              query={view.query}
              setQuery={view.setQuery}
              search={view.search}
              searchOpen={searchOpen}
              setSearchOpen={setSearchOpen}
            />
          )}
          {!blocked && <LoadNotice notice={notice} />}
          {blocked ||
            (allArchived ? (
              <div className={s.groups}>
                <Empty className={s.empty} title={archived.length === 1 ? 'Your tracker is archived' : 'Every tracker is archived'}>
                  Unarchive one to log it again, or make a new one.
                </Empty>
                {archivedFold}
              </div>
            ) : (
              <>
                <div className={s.tools}>
                  <span className={s.count} role="status">
                    {searching ? plural(countTrackers(shown) + archived.length, 'match', 'matches') : plural(total, 'tracker', 'trackers')}
                  </span>
                  <span className={s.toolsEnd}>
                    {byFolder && !phone && <NewFolderButton />}
                    <GroupSelect phone={phone} group={view.group} setGroup={view.setGroup} />
                  </span>
                </div>
                {noMatch ? (
                  <ListState status="ready" total={1} query={view.query} onClear={() => view.setQuery('')} />
                ) : (
                  <div className={s.groups}>
                    {ordered.map((g) =>
                      folds(g) ? (
                        <Disclosure
                          key={g.key}
                          className={s.fold}
                          icon={<Icons.check size={18} strokeWidth={2.8} />}
                          title={g.title}
                          meta={g.meta}
                        >
                          <ul role="list" className={`${s.rows} ${s.foldBody}`}>
                            <Rows list={g.trackers} {...rowProps} />
                          </ul>
                        </Disclosure>
                      ) : (
                        <section key={g.key} className={s.group} aria-labelledby={g.title ? `${titleId}-${g.key}` : undefined} aria-label={g.title ? undefined : 'Your trackers'}>
                          {g.title && (
                            <div className={s.groupHead}>
                              <h2 id={`${titleId}-${g.key}`} className={s.groupTitle}>
                                {g.title}
                              </h2>
                              {g.meta && <span className={s.groupMeta}>{g.meta}</span>}
                              {g.kind === 'folder' && (
                                <span className={s.groupEnd}>
                                  <FolderMenu folder={store.folders.find((f) => f.uri === g.key)} count={g.trackers.length} />
                                </span>
                              )}
                            </div>
                          )}
                          {g.trackers.length ? (
                            <ul role="list" className={s.rows}>
                              <Rows list={g.trackers} {...rowProps} />
                            </ul>
                          ) : (
                            <p className={s.groupEmpty}>{g.empty || 'Nothing in it yet.'}</p>
                          )}
                        </section>
                      ),
                    )}
                    {byFolder && phone && !searching && <NewFolderButton className={s.addBelow} />}
                    {archivedFold}
                  </div>
                )}
              </>
            ))}
        </div>
      </PageBody>
    </Screen>
  )
}
