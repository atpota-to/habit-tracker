// Trackers, the list (plan P4.1; spec §6 "Trackers, list"; artboard D4): every
// tracker grouped by the check-in that asks for it (a finished check-in folds
// into one row, "Morning check-in · Done 07:12 · 2"), then "Not in a
// check-in"; or by folder with ?group=folder (D-13). Each row reads its
// figure and takes its one-tap action; the row opens the tracker's page.
// Search matches names and descriptions; archived trackers wait, folded, at
// the foot. This is the direct path (D-15): someone with no check-ins has the
// whole app here.
import { useId, useMemo, useState } from 'react'
import { Link, useLocation } from 'react-router-dom'
import { Button, Disclosure, Empty, Icons, Loading, PageBody, Select, SkeletonRow } from '../../ui'
import { Screen } from '../../app/Screen.jsx'
import { NEW_TRACKER_PATH } from '../../app/nav.js'
import { refresh, useTrackers } from '../../state/trackerStore.js'
import { openOnboarding } from '../../state/onboardingStore.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useTrackerGroups } from '../../hooks/useTrackerGroups.js'
import { useTrackerClock } from '../../hooks/useTrackerClock.js'
import { countTrackers, filterGroups } from '../../utils/boardGroups.js'
import { archivedTracks, matchesQuery, trackerFolders } from '../../utils/trackers.js'
import { TrackersHeader, TrackersPhoneTop } from './TrackersTop.jsx'
import TrackerListRow from './TrackerListRow.jsx'
import FolderMenu from './FolderTools.jsx'
import { useTrackersView } from './useTrackersView.js'
import s from './Trackers.module.css'

const plural = (n, one, many) => `${n} ${n === 1 ? one : many}`

/** Does the account have a folder that groups trackers (descriptors and empty ones aside)? */
export function useHasFolders() {
  const { folders } = useTrackers()
  return useMemo(() => trackerFolders(folders).length > 0, [folders])
}

/**
 * How the trackers are grouped. "Folder" is offered once there is a folder
 * to group by (one is made from a tracker's settings or New tracker), and
 * while the address asks for it.
 */
export function GroupSelect({ phone, group, setGroup }) {
  const hasFolders = useHasFolders()
  const folder = hasFolders || group === 'folder'
  if (!folder) return null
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

/** The states before there is a list: loading, the first load failed, nothing yet, nothing matches. */
export function ListState({ status, error, total, query, onClear }) {
  if (status === 'error') {
    return (
      <Empty
        className={s.empty}
        icon={<Icons.alert size={22} />}
        title="Your trackers didn't load"
        live
        action={
          <Button variant="secondary" onClick={() => refresh()}>
            Try again
          </Button>
        }
      >
        {error ? `${error}.` : 'Check your connection and try again.'}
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
            <Button href={NEW_TRACKER_PATH} linkAs={Link} icon={<Icons.plus size={18} />}>
              New tracker
            </Button>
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
  const groups = useTrackerGroups(view.group)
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
  const blocked = ListState({ status: store.status, error: store.error, total: total + archived.length, query: '', onClear: null })
  const noMatch = !blocked && view.query && !shown.length && !archived.length
  const rowProps = { store, now, running, liveFor }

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
          {blocked || (
            <>
              <div className={s.tools}>
                <span className={s.count} role="status">
                  {searching ? plural(countTrackers(shown) + archived.length, 'match', 'matches') : plural(total, 'tracker', 'trackers')}
                </span>
                <GroupSelect phone={phone} group={view.group} setGroup={view.setGroup} />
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
                        <ul role="list" className={s.rows}>
                          <Rows list={g.trackers} {...rowProps} />
                        </ul>
                      </section>
                    ),
                  )}
                  {archived.length > 0 && (
                    <Disclosure
                      key={searching ? 'archived-search' : 'archived'}
                      className={s.archived}
                      title="Archived"
                      meta={plural(archived.length, 'tracker', 'trackers')}
                      defaultOpen={searching || !!location.state?.openArchived}
                    >
                      <ul role="list" className={`${s.rows} ${s.foldBody}`}>
                        <Rows list={archived} {...rowProps} />
                      </ul>
                    </Disclosure>
                  )}
                </div>
              )}
            </>
          )}
        </div>
      </PageBody>
    </Screen>
  )
}
