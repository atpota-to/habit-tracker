// An area's page (plan P8.4, D-27; not drawn: built from the primitives the
// Trackers list and a tracker's page use, spec §6 "An area") at your own
// folder's permalink, /profile/:actor/app.ethogram.folder/:rkey
// (app/RecordRoute.jsx). The UI says Area; the record stays a folder.
//
//   - the head: the name, the description if it has one, and one reading
//     line counting what it draws ("5 trackers and 1 challenge"); an empty
//     area draws no count (its empty state says so)
//   - its members in the area's order, each as Trackers draws it
//     (TrackerListRow: the figure this week, the one-tap action, the
//     metrics' lines, a project's progress, an archived one's date) and each
//     challenge as Groups and challenges does (its standing, dark until the
//     AppView answers); a tracker kept in your private space is drawn like
//     the rest, with one lock line under the list and the not-encrypted
//     sentence (SPACE_COPY.notEncrypted); private trackers that can't be
//     read on this device are set aside with one line saying so
//   - Edit, the page's own mode (as a project's Edit steps): Move up and
//     Move down, Remove with Undo, then Add trackers and challenges (the
//     picker); More: Edit details, Open on Trackers, See insights (the
//     Insights view narrowed to this area, D-51), Delete area (Undo)
//   - on a phone the sync words on their own line under the head (the back
//     row holds Back, Edit and More), as a tab page draws them
//
// Every edit is written at once (hooks/useArea.js), through the store's
// split of the order between the public folder and its private part. Someone
// else's folder opens their profile (no page for others' areas yet); one of
// yours that isn't here says why (architecture rule 9: a failed load is
// never read as gone). Signed out the address is the sign-in (D-22), so this
// screen never draws without an account.
import { useEffect, useId, useRef, useState } from 'react'
import { Link, Navigate, useParams } from 'react-router-dom'
import { Button, Empty, IconButton, Icons, Loading, Menu, PrivacyNote, RowIcon, Skeleton, SkeletonRow } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import SyncStatus from '../../app/SyncStatus.jsx'
import { AREAS_PATH, go, insightsPath, profilePath, useBack, useLeaveRecord } from '../../app/nav.js'
import { rkeyOfUri } from '../../utils/spaceUri.js'
import { spaceOf, useAreaPartsState, usePartsState, useTrackers } from '../../state/trackerStore.js'
import { useOnline } from '../../state/syncStore.js'
import { useLoadErrorCard } from '../../state/loadErrorStore.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { useArea } from '../../hooks/useArea.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useMinute } from '../../hooks/useMinute.js'
import { AREA_WORDS, areaPrivateWords, areaReading, isAreaFolder, privateMembersLine } from '../../utils/areas.js'
import { missingState } from '../../utils/trackerPage.js'
import { splitAtUri } from '../../utils/permalinks.js'
import { namesWords } from '../../utils/spacesView.js'
import { challengeColor, colorTrackerFor } from '../../utils/groups.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { isMine } from '../tracker/Tracker.jsx'
import TrackerListRow from '../trackers/TrackerListRow.jsx'
import { ChallengeRow, UnreadRow } from '../groups/ChallengeRow.jsx'
import ChallengeIcon from '../groups/ChallengeIcon.jsx'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import MissingRecord from '../shared/MissingRecord.jsx'
import LoadNotice, { loadNotice } from '../shared/LoadNotice.jsx'
import { AddSheet, DeleteSheet, DetailsSheet } from './AreaSheets.jsx'
import s from './Area.module.css'

const NAME = 'area'

const GONE_TITLE = {
  failed: 'This area didn’t load',
  offline: 'This area isn’t on this device yet',
  gone: 'This area is gone',
}

const GONE_LINE = {
  offline: 'It needs a connection to load. It will open once you are back online.',
  gone: 'It may have been deleted, here or on another device.',
}

const UNRESOLVED = {
  missing: { why: 'gone', title: 'No account has that handle', line: 'The link may be mistyped, or the handle may have changed.' },
  offline: { why: 'offline', title: 'This area needs a connection', line: 'It opens once you’re back online.' },
  failed: { why: 'failed', title: 'This area didn’t load' },
}

/** The page while the area (or the handle in its link) loads: the head's shape over a few rows. */
function Waiting({ back }) {
  const titleId = useId()
  return (
    <Screen name={NAME} labelledBy={titleId}>
      <ScreenHeader
        back={back}
        title={
          <>
            <span className="sr">{AREA_WORDS.one}</span>
            <Skeleton width={180} height={26} radius={10} />
          </>
        }
        titleId={titleId}
      />
      <ScreenBody className={s.body}>
        <div className={s.col}>
          <Loading label="Loading the area" className={s.loading}>
            <SkeletonRow />
            <SkeletonRow />
            <SkeletonRow />
          </Loading>
        </div>
      </ScreenBody>
    </Screen>
  )
}

/** An area that isn't here (missingState), or a link whose handle didn't resolve. */
function NotHere({ back, why, title, line, onRetry, live }) {
  const titleId = useId()
  return (
    <Screen name={NAME} labelledBy={titleId}>
      <ScreenHeader back={back} title={AREA_WORDS.one} titleId={titleId} />
      <ScreenBody className={s.body}>
        <div className={s.col}>
          <MissingRecord
            why={why}
            title={title}
            live={live}
            onRetry={onRetry}
            action={
              why === 'gone' ? (
                <Button variant="secondary" size="sm" href={AREAS_PATH} linkAs={Link}>
                  All trackers
                </Button>
              ) : undefined
            }
          >
            {line}
          </MissingRecord>
        </div>
      </ScreenBody>
    </Screen>
  )
}

export default function Area({ uri, uriStatus, retryUri }) {
  const { session } = useAuth()
  const did = session?.did || null
  const { actor } = useParams()
  const { folders, status, loadedAt, settledAt } = useTrackers()
  const online = useOnline()
  const back = useBack(AREAS_PATH, 'Trackers')
  const mine = isMine(uri, did)
  const folder = uri && mine ? (folders || []).find((f) => f.uri === uri && isAreaFolder(f, { did })) : undefined
  // A failed first load is said on this page, so the app's toast stands aside.
  useLoadErrorCard(!!uri && mine && !folder && status === 'error')
  // A state that replaces the loading page is announced (MissingRecord's `live`).
  const waited = useRef(false)
  const waiting = () => {
    waited.current = true
    return <Waiting back={back} />
  }

  if (!uri) {
    // A handle in the link: resolving, or it didn't (no such account, offline, no answer).
    if (!uriStatus || uriStatus === 'ready' || uriStatus === 'resolving') return waiting()
    const u = UNRESOLVED[uriStatus] || UNRESOLVED.missing
    return <NotHere back={back} why={u.why} title={u.title} line={u.line} onRetry={u.why === 'failed' ? retryUri : undefined} live />
  }
  // Someone else's area has no page yet (D-27): their profile.
  if (!mine) return <Navigate replace to={profilePath(actor || splitAtUri(uri)?.did)} />
  if (!folder) {
    // A cached snapshot makes the store ready at once, so "gone" waits for a
    // whole load to come back without it; a load that failed says so, with
    // Try again; offline, it says what it needs.
    const why = missingState({ status, loadedAt, settledAt }, online)
    if (why === 'wait') return waiting()
    return <NotHere back={back} why={why} title={GONE_TITLE[why] || GONE_TITLE.gone} line={GONE_LINE[why]} live={waited.current || undefined} />
  }
  return <AreaPage uri={uri} did={did} back={back} />
}

/** One member in Edit: its icon and name, Move up, Move down and Remove. */
function EditRow({ m, item, index, count, name, trackers, onMove, onRemove }) {
  const first = index === 0
  const last = index === count - 1
  const leading =
    m.kind === 'challenge' ? (
      item?.challenge ? (
        <RowIcon color={challengeColor(item.challenge, colorTrackerFor(item.challenge, item.tracker, trackers, spaceOf))} icon={<ChallengeIcon challenge={item.challenge} tracker={item.tracker} size={18} />} size={32} />
      ) : (
        <RowIcon tone="neutral" icon={<Icons.trophy size={18} />} size={32} />
      )
    ) : (
      <RowIcon color={colorIdOf(m.record)} icon={<TrackerGlyph tracker={m.record} size={18} />} size={32} />
    )
  return (
    <li className={s.editRow} data-uri={m.uri}>
      {leading}
      <span className={s.editName}>{name}</span>
      <IconButton
        variant="bare"
        label={`Move ${name} up`}
        icon={<Icons.chevronDown size={18} className={s.up} />}
        aria-disabled={first || undefined}
        data-move="up"
        onClick={() => !first && onMove(m.uri, -1)}
      />
      <IconButton
        variant="bare"
        label={`Move ${name} down`}
        icon={<Icons.chevronDown size={18} />}
        aria-disabled={last || undefined}
        data-move="down"
        onClick={() => !last && onMove(m.uri, 1)}
      />
      <IconButton variant="bare" label={`Remove ${name}`} icon={<Icons.close size={18} />} data-remove="" onClick={() => onRemove(m.uri, index)} />
    </li>
  )
}

// A member's name as its row reads it.
function nameOf(m, item) {
  if (m.kind === 'challenge') {
    if (item?.challenge) return item.challenge.value?.name || 'Challenge'
    return item?.state === 'missing' ? 'A challenge that’s gone' : 'A challenge you joined'
  }
  return m.record?.value?.name || 'Untitled'
}

function AreaPage({ uri, did, back }) {
  const titleId = useId()
  const now = useMinute()
  const store = useTrackers()
  const partsState = usePartsState()
  const online = useOnline()
  const area = useArea(uri, { now, did })
  const leave = useLeaveRecord(uri, AREAS_PATH)
  const { folder, model, drawn, items } = area
  // Private trackers set aside, counted: still loading where the personal
  // space can be read on this device, else not available here (Trackers'
  // rule and words, utils/areas.js#areaPrivateWords).
  const areaParts = useAreaPartsState()
  const partsLoading = !!areaParts?.reachable && !areaParts?.privateRead
  const [editing, setEditing] = useState(false)
  const [sheet, setSheet] = useState(null) // 'add' | 'details' | 'delete' | null
  const [said, setSaid] = useState('')
  const [keep, setKeep] = useState(null) // { uri, dir } | { remove: index } | { add: true }
  const listRef = useRef(null)
  const addRef = useRef(null)

  // After a move, focus stays on the button pressed (at an end it stays,
  // aria-disabled); after a remove, it goes to the next row's Remove (else
  // the one before, else Add trackers and challenges).
  useEffect(() => {
    if (!keep) return
    const rows = [...(listRef.current?.querySelectorAll(':scope > li[data-uri]') || [])]
    if (keep.uri) rows.find((li) => li.getAttribute('data-uri') === keep.uri)?.querySelector(`button[data-move="${keep.dir}"]`)?.focus()
    else if (keep.remove != null) {
      const row = rows[keep.remove] || rows[keep.remove - 1]
      const target = row?.querySelector('button[data-remove]') || addRef.current
      target?.focus()
    }
    setKeep(null)
  }, [keep, drawn])

  if (!folder || !model) return null
  const name = folder.value?.name?.trim() || AREA_WORDS.one
  const description = folder.value?.description?.trim() || ''
  const itemsByUri = new Map(items.map((it) => [it.uri, it]))
  const shown = { members: drawn, unavailable: model.unavailable }
  const empty = !drawn.length && !model.unavailable.length
  const reading = empty ? '' : areaReading(shown)
  const privateNames = drawn.filter((m) => m.private).map((m) => m.record?.value?.name || 'Untitled')
  const trackerCount = drawn.filter((m) => m.kind !== 'challenge').length + model.unavailable.length
  // Only a refresh that failed: a failed first load is the app's toast.
  const notice = store.status === 'ready' ? loadNotice({ ...store, total: 1, online, stale: 'This area may be out of date.' }) : null
  const ctx = { trackers: store.trackers, entriesByTracker: store.entriesByTracker, partsState }

  const move = async (memberUri, dir) => {
    const res = await area.move(memberUri, dir)
    if (!res) return
    const m = drawn.find((x) => x.uri === memberUri)
    setSaid(`${nameOf(m, itemsByUri.get(memberUri))} moved to ${res.index + 1} of ${res.count}.`)
    setKeep({ uri: memberUri, dir: dir < 0 ? 'up' : 'down' })
  }
  const remove = async (memberUri, index) => {
    const ok = await area.remove(memberUri)
    if (ok) setKeep({ remove: index })
  }
  const add = async (uris) => {
    // What was added, by name, as the Remove toast names it ("Added Run,
    // Swim, Ride and 2 more to Body."), read before the store changes.
    const offered = new Map(area.candidates('').map((c) => [c.uri, c.record?.value?.name]))
    const names = (uris || []).map((u) => String(offered.get(u) || '').trim())
    const ok = await area.add(uris)
    if (ok) setSaid(names.every(Boolean) ? `Added ${namesWords(names)} to ${name}.` : `Added ${uris.length} to ${name}.`)
    return ok
  }

  const menu = (
    <Menu
      label={`More for ${name}`}
      items={[
        { label: 'Edit details', icon: <Icons.edit size={18} />, onSelect: () => setSheet('details') },
        // Trackers grouped by area, with this area's group brought to view (its heading focused).
        { label: 'Open on Trackers', icon: <Icons.arrowRight size={18} />, onSelect: () => go(AREAS_PATH, { state: { area: folder.uri } }) },
        // Insights narrowed to this area's trackers (D-51).
        { label: 'See insights', icon: <Icons.trend size={18} />, onSelect: () => go(insightsPath({ scope: `area:${rkeyOfUri(folder.uri)}` })) },
        { label: 'Delete area', icon: <Icons.close size={18} />, onSelect: () => setSheet('delete'), separated: true },
      ]}
    />
  )

  let list = null
  if (drawn.length && editing) {
    list = (
      <ol className={s.editList} aria-label={`${name}, in order`} ref={listRef}>
        {drawn.map((m, i) => (
          <EditRow key={m.uri} m={m} item={itemsByUri.get(m.uri)} index={i} count={drawn.length} name={nameOf(m, itemsByUri.get(m.uri))} trackers={store.trackers} onMove={move} onRemove={remove} />
        ))}
      </ol>
    )
  } else if (drawn.length) {
    list = (
      <ul role="list" className={s.members} aria-labelledby={titleId}>
        {drawn.map((m) => {
          if (m.kind !== 'challenge') {
            return (
              <TrackerListRow
                key={m.uri}
                tracker={m.record}
                entries={store.entriesByTracker[m.uri] || []}
                now={now}
                ctx={ctx}
              />
            )
          }
          const it = itemsByUri.get(m.uri)
          // `compact`: drawn to TrackerRow's measure (its 36px tile, its name's
          // weight), so the card's rows line up (ChallengeRow.jsx draws the variant).
          if (it.challenge) return <ChallengeRow key={m.uri} item={it} now={now} myDid={did} compact />
          if (it.state === 'loading') {
            return (
              <li key={m.uri} className={s.skeletonRow}>
                <SkeletonRow />
              </li>
            )
          }
          return <UnreadRow key={m.uri} item={it} online={online} compact />
        })}
      </ul>
    )
  }

  return (
    <Screen name={NAME} labelledBy={titleId}>
      <ScreenHeader
        back={back}
        backActions={
          <>
            {(!empty || editing) && (
              <Button variant="text" size="sm" onClick={() => setEditing((e) => !e)}>
                {editing ? 'Done' : 'Edit'}
              </Button>
            )}
            {menu}
          </>
        }
        title={name}
        description={description || undefined}
        titleId={titleId}
        className={s.head}
        sync={false}
      />
      {/* On a phone the sync words take their own line under the head, as on
          a tab page: beside Back, Edit and More they would run off a 390px
          screen. On desktop they are in the sidebar. */}
      <div className={s.syncRow}>
        <SyncStatus layout="phone" className={s.syncPill} />
      </div>
      <ScreenBody className={s.body}>
        <div className={s.col}>
          <LoadNotice notice={notice} className={s.loadNote} />
          {reading && <p className={s.reading}>{reading}</p>}
          {empty ? (
            <Empty
              icon={<Icons.folder size={22} />}
              title="Add trackers to this area"
              className={s.empty}
              action={
                <Button ref={addRef} variant="secondary" icon={<Icons.plus size={18} />} onClick={() => setSheet('add')}>
                  Add
                </Button>
              }
            />
          ) : (
            (list || editing) && (
              <div className={s.card}>
                {list}
                {editing && (
                  <div className={s.addRow}>
                    <Button ref={addRef} variant="outline" size="sm" icon={<Icons.plus size={16} />} onClick={() => setSheet('add')}>
                      Add trackers and challenges
                    </Button>
                  </div>
                )}
              </div>
            )
          )}
          {privateNames.length > 0 && (
            <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted} className={s.note}>
              {privateMembersLine(privateNames, { description: !!description })}
            </PrivacyNote>
          )}
          {model.unavailable.length > 0 && <p className={s.line}>{areaPrivateWords(model.unavailable.length, partsLoading ? 'loading' : 'unavailable')}</p>}
          <p className="sr" role="status">
            {said}
          </p>
        </div>
      </ScreenBody>
      <AddSheet open={sheet === 'add'} onClose={() => setSheet(null)} areaName={name} candidates={area.candidates} onAdd={add} />
      <DetailsSheet open={sheet === 'details'} onClose={() => setSheet(null)} folder={folder} onSave={area.saveDetails} />
      <DeleteSheet
        open={sheet === 'delete'}
        onClose={() => setSheet(null)}
        areaName={name}
        trackers={trackerCount}
        onDelete={() => leave(area.deleteArea)}
      />
    </Screen>
  )
}
