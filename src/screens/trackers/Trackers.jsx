// Trackers, the list (plan P4.1; spec §6 "Trackers, list"; artboard D4), the
// place's other view since D-39 (it opens on the board; this is LIST_PATH,
// still /trackers): every tracker grouped by area (D-13, D-27: a folder is an
// area in the UI; D-53: the grouping you get without asking, where D4 drew
// check-ins), then "In no area", or one plain list for someone with no areas;
// or, with ?group=checkin, by the check-in that asks for it (a finished
// check-in folds into one row, "Morning check-in · Done 7:12 AM · 2"), then
// "Not in a check-in". Each row reads its figure and takes its one-tap
// action; the row opens the tracker's page. Search matches names and
// descriptions; archived trackers wait, folded, at the foot. This is the
// direct path (D-15): someone with no check-ins has the whole app here.
// Grouped by area, the list is where areas are made (FolderTools: New area),
// each area's heading links to its page (where its trackers, order, name and
// Delete are changed), and an empty area keeps its heading here, under
// "Every tracker is archived" too.
import { useEffect, useId, useMemo, useState } from 'react'
import { Link, useLocation, useNavigate } from 'react-router-dom'
import { Button, Disclosure, Empty, Icons, Loading, PageBody, Select, SkeletonRow } from '../../ui'
import { Screen } from '../../app/Screen.jsx'
import { NEW_TRACKER_PATH } from '../../app/nav.js'
import { usePartsState, useTrackers } from '../../state/trackerStore.js'
import { openOnboarding } from '../../state/onboardingStore.js'
import { useOnline } from '../../state/syncStore.js'
import { useLoadErrorCard } from '../../state/loadErrorStore.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useTrackerGroups } from '../../hooks/useTrackerGroups.js'
import { GROUP_CHOICES, countTrackers, filterGroups } from '../../utils/boardGroups.js'
import { archivedTracks, matchesQuery } from '../../utils/trackers.js'
import { areaPath } from '../../utils/areas.js'
import { prefersReducedMotion } from '../../utils/geom.js'
import { PastLimitNote, TrackersHeader, TrackersPhoneTop } from './TrackersTop.jsx'
import TrackerListRow from './TrackerListRow.jsx'
import { NewFolderButton } from './FolderTools.jsx'
import { useTrackersView } from './useTrackersView.js'
import { TryAgainButton } from '../shared/MissingRecord.jsx'
import LoadNotice, { loadNotice } from '../shared/LoadNotice.jsx'
import s from './Trackers.module.css'

const plural = (n, one, many) => `${n} ${n === 1 ? one : many}`

/**
 * How the trackers are grouped (D-13, D-27: "Group by: Area | Check-in"; the
 * value stays `folder`). Area comes first, being what you get without asking
 * (D-53), and is always offered: grouped by area, the list makes the first
 * one.
 */
export function GroupSelect({ phone, group, setGroup }) {
  return phone ? (
    <Select
      look="bare"
      size="sm"
      label="Group trackers"
      value={group}
      onChange={setGroup}
      options={GROUP_CHOICES.map((c) => ({ value: c.value, label: c.phrase }))}
    />
  ) : (
    <Select
      look="outline"
      label="Group by"
      lead="Group by"
      value={group}
      onChange={setGroup}
      options={GROUP_CHOICES.map((c) => ({ value: c.value, label: c.label }))}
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
        {online ? 'Check the connection and try again.' : 'They load when you’re back online.'}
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
        icon={<Icons.plus size={22} />}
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
        icon={<Icons.search size={22} />}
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
 * A group's heading. An area's words link to its page (one stop, the
 * heading's own words, its hit area the row's height); a check-in's and "In
 * no area" are plain.
 */
function GroupTitle({ id, group }) {
  const to = group.kind === 'folder' ? areaPath(group.key) : null
  return to ? (
    <h2 id={id} className={`${s.groupTitle} ${s.groupTitleLinked}`}>
      <Link to={to} className={s.groupLink}>
        {group.title}
      </Link>
    </h2>
  ) : (
    <h2 id={id} className={s.groupTitle}>
      {group.title}
    </h2>
  )
}

/**
 * A group as a section: its heading (an area's a link to its page) and its
 * rows, or the line that says why it has none.
 */
function GroupSection({ group: g, titleId, rowProps }) {
  return (
    <section className={s.group} aria-labelledby={g.title ? `${titleId}-${g.key}` : undefined} aria-label={g.title ? undefined : 'Your trackers'}>
      {g.title && (
        <div className={s.groupHead}>
          <GroupTitle id={`${titleId}-${g.key}`} group={g} />
          {g.meta && <span className={s.groupMeta}>{g.meta}</span>}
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
  )
}

/**
 * Arriving from an area's Open on Trackers (`state.area`, the folder's URI)
 * grouped by area: bring that area's group into view once (no smooth scroll
 * under reduced motion) and focus its heading link, then drop the state, so
 * Back or a refresh doesn't do it again. It waits while the store is still
 * drawing the groups, and lets go once a load has settled without it.
 */
function useAreaArrival({ byFolder, groups, status, titleId }) {
  const location = useLocation()
  const navigate = useNavigate()
  const area = byFolder && typeof location.state?.area === 'string' ? location.state.area : null
  const has = !!area && groups.some((g) => g.kind === 'folder' && g.key === area)
  useEffect(() => {
    if (!area || (!has && status !== 'ready' && status !== 'error')) return
    const link = has ? document.getElementById(`${titleId}-${area}`)?.querySelector('a') : null
    if (link) {
      link.scrollIntoView({ block: 'center', behavior: prefersReducedMotion() ? 'auto' : 'smooth' })
      link.focus({ preventScroll: true })
    }
    const { area: _done, ...rest } = location.state || {}
    navigate(`${location.pathname}${location.search}`, { replace: true, preventScrollReset: true, state: Object.keys(rest).length ? rest : null })
  }, [area, has, status, titleId, location.pathname, location.search, location.state, navigate])
}

function Rows({ list, store, now }) {
  const partsState = usePartsState()
  const ctx = { trackers: store.trackers, entriesByTracker: store.entriesByTracker, partsState }
  return list.map((t) => (
    <TrackerListRow
      key={t.uri}
      tracker={t}
      entries={store.entriesByTracker[t.uri] || []}
      now={now}
      ctx={ctx}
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
  const online = useOnline()
  const { needsSignIn } = useAuth()
  const groups = useTrackerGroups(view.group, { withEmpty: true })
  const now = useMinute()

  const total = countTrackers(groups)
  const shown = filterGroups(groups, view.query)
  const allArchive = useMemo(() => archivedTracks(store.trackers), [store.trackers])
  const archived = useMemo(() => allArchive.filter((t) => matchesQuery(t, view.query)), [allArchive, view.query])
  // Every tracker you have, whatever the search: none is "No trackers yet".
  const have = total + allArchive.length
  // A finished check-in folds into one row at the top (D4); the rest keep
  // their order. While searching nothing folds, so every match shows.
  const searching = !!view.query.trim()
  const folds = (g) => g.state === 'done' && !searching
  const ordered = [...shown.filter(folds), ...shown.filter((g) => !folds(g))]
  const blocked = ListState({ status: store.status, total: have, query: '', onClear: null, online, phone })
  const notice = blocked ? null : loadNotice({ ...store, total: have, online, ended: needsSignIn })
  // The failed first load is said by this card, so the app's toast stands aside (one fact, one place).
  useLoadErrorCard(store.status === 'error')
  const noMatch = !blocked && view.query && !shown.length && !archived.length
  // Every tracker archived: nothing to group, so the page says so over the
  // Archived group, opened (Home's words, AllArchived).
  const allArchived = !blocked && !searching && total === 0 && archived.length > 0
  const rowProps = { store, now }
  // Grouped by area, New area: in the tools row on desktop, at the list's end on a phone.
  const byFolder = view.group === 'folder'
  // Grouped by area with every tracker archived, the areas keep their
  // headings (each the way to its page, which may hold challenges too),
  // each saying why it draws no rows ("Its trackers are archived.").
  const archivedAreas = allArchived && byFolder ? groups.filter((g) => g.kind === 'folder') : []
  useAreaArrival({ byFolder, groups, status: store.status, titleId })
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
          {!blocked && <LoadNotice notice={notice} className={s.loadNote} />}
          {blocked ||
            (allArchived ? (
              <div className={s.groups}>
                <Empty className={s.empty} icon={<Icons.folder size={22} />} title={archived.length === 1 ? 'Your tracker is archived' : 'Every tracker is archived'}>
                  Unarchive one to log it again, or make a new one.
                </Empty>
                {archivedAreas.map((g) => (
                  <GroupSection key={g.key} group={g} titleId={titleId} rowProps={rowProps} />
                ))}
                {archivedFold}
              </div>
            ) : (
              <>
                {!searching && <PastLimitNote />}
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
                        <GroupSection key={g.key} group={g} titleId={titleId} rowProps={rowProps} />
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
