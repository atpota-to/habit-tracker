// A tracker's settings (P4.5; not drawn) at …/:rkey/edit and
// …/:rkey/edit/:section: everything settable at create, as sections of rows
// (Details · How you log it · Goal · Check-ins · Sharing · From another app ·
// More). /edit shows them all; /edit/<section> shows one, with Settings as
// its way back. Edits wait for one Save (hooks/useTrackerSettings.js), which
// writes only what changed; what is fixed once you log says why. While
// something is unsaved, leaving the page (Back, a tab, a shortcut, a reload)
// asks first: save, discard or keep editing. A Save that would remove a
// column or a total says so first. Archive, export, duplicate and delete
// act at once (More). On desktop the rail shows how it will look, live.
// Shown from this device's copy after a refresh that failed, it says the
// settings may be out of date, with Try again (shared/LoadNotice).
import { useCallback, useEffect, useId, useMemo, useRef, useState } from 'react'
import { Link, useBlocker, useLocation } from 'react-router-dom'
import { Button, Empty, Icons, Loading, MainColumn, PageColumns, Rail, ResponsiveSheet, SkeletonText } from '../../ui'
import { Page } from '../../app/Screen.jsx'
import { NEW_TRACKER_PATH, TRACKERS_PATH, trackerPath, trackerSettingsPath, useBack } from '../../app/nav.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useTrackerSettings } from '../../hooks/useTrackerSettings.js'
import { useRecordUriState } from '../../hooks/useRecordUri.js'
import { useTrackerSettingsPreview } from '../../hooks/useTrackerSettingsPreview.js'
import { useTrackerSettingsReveal } from '../../hooks/useTrackerSettingsReveal.js'
import { useCheckinConfig, useTrackers } from '../../state/trackerStore.js'
import { useCheckinDevice } from '../../state/checkinDevice.js'
import { useSpaces } from '../../state/spaceStore.js'
import { useSync } from '../../state/syncStore.js'
import { useLoadErrorCard } from '../../state/loadErrorStore.js'
import { useAuth } from '../../hooks/useAuth.js'
import { splitAtUri } from '../../utils/permalinks.js'
import { isConnectable } from '../../constants/kinds.js'
import { hasConnection } from '../../utils/connection.js'
import { formatDurationPadded } from '../../utils/duration.js'
import { categoryRows, goalPeriods } from '../../utils/trackerSettings.js'
import { spaceCheckinsWords } from '../../utils/checkinSetup.js'
import { spacePlace } from '../../utils/groups.js'
import { missingState } from '../../utils/trackerPage.js'
import OwnSpaceRecord, { useOwnSpaceState } from './OwnSpaceRecord.jsx'
import { closedLockOf } from '../../utils/spacesView.js'
import { pushToast } from '../../state/toastStore.js'
import MissingRecord, { useRefusedCard } from '../shared/MissingRecord.jsx'
import LoadNotice, { loadNotice } from '../shared/LoadNotice.jsx'
import Preview from '../create/Preview.jsx'
import { CheckinsSection, DetailsSection, GoalSection, InputSection, SECTION_IDS, SECTION_TITLES } from './settings/Sections.jsx'
import SharingSection from './settings/SharingSection.jsx'
import ConnectionSection from './settings/ConnectionSection.jsx'
import MoreSection, { duplicateLockOf } from './settings/MoreSection.jsx'
import { useTrackerName } from './useTrackerName.js'
import s from './settings/Settings.module.css'
import f from './settings/Form.module.css'

/** Why no check-in can ask about it ('' when one can); in a space, by where it is (a group is never called a space). */
function checkinsBlocked(tracker) {
  if (tracker.space) return spaceCheckinsWords(tracker.space)
  if (hasConnection(tracker)) return 'It logs itself from another app, so a check-in has nothing to ask.'
  if (tracker.value?.archivedAt) return "It's archived, so no check-in asks about it. Unarchive it to be asked again."
  return ''
}

const THIS_PERIOD = { day: 'today', week: 'this week', month: 'this month', year: 'this year' }
const LAST_PERIOD = { day: 'yesterday', week: 'last week', month: 'last month', year: 'last year' }

/** "Met 3 of the last 4 days.", "Met today.", "Not met last week." ('' when there is nothing to read). */
function periodsNote(p) {
  if (!p?.of) return ''
  if (p.of > 1) return `Met ${p.met} of the last ${p.of} ${p.periodWord}.`
  const when = (p.current ? THIS_PERIOD : LAST_PERIOD)[p.period] || ''
  return when ? `${p.met ? 'Met' : 'Not met'} ${when}.` : ''
}

const listWords = (xs) => (xs.length <= 1 ? xs[0] || '' : `${xs.slice(0, -1).join(', ')} and ${xs[xs.length - 1]}`)

/** "Sets and the Volume total": what a Save would remove, in words ('' when nothing). */
function removalWords(removed) {
  const parts = [...removed.columns, ...removed.totals.map((t) => `the ${t} total`)]
  return listWords(parts)
}

// …/edit and …/edit/<section> of one tracker are one page (one draft).
const editBase = (path) => String(path || '').replace(/\/edit(\/[^/]*)?\/?$/, '/edit')
const isEdit = (path) => /\/edit(\/[^/]*)?\/?$/.test(String(path || ''))

/** "Fiction 1h 20m · Non-fiction 40m this week": a timer's split, beside its categories. */
function categoryNote(tracker, entries) {
  if (tracker.substrate !== 'time' || !(tracker.value?.categories || []).length || !entries.length) return ''
  const { rows, weekTotal } = categoryRows(tracker, entries)
  if (!weekTotal) return 'Nothing logged in the last 7 days.'
  const bits = rows.filter((r) => r.seconds > 0).map((r) => `${r.label} ${formatDurationPadded(r.seconds)}`)
  return bits.length ? `Last 7 days: ${bits.join(' · ')}.` : 'Nothing in a category in the last 7 days.'
}

function Settings({ tracker, entries, section }) {
  const isMobile = useIsMobile()
  const config = useCheckinConfig()
  const device = useCheckinDevice()
  const store = useTrackers()
  const { preferences, trackers } = store
  const spaces = useSpaces()
  const { online } = useSync()
  // Only a refresh that failed: a failed first load is the app's toast.
  const notice = store.status === 'ready' ? loadNotice({ ...store, total: 1, online, stale: 'These settings may be out of date.' }) : null
  const checkins = (config?.value?.checkins || []).filter((c) => c && typeof c.id === 'string')
  const st = useTrackerSettings(tracker, { entryCount: entries.length, checkins })
  // The rail's row and tile read the tracker's own entries, as Save would
  // leave it; the board's figures, never a stand-in.
  const live = useTrackerSettingsPreview(tracker, st.draft, st.changes?.fields, entries)
  const reveal = useTrackerSettingsReveal()
  const previewId = useId()
  const lockId = useId()
  const names = useMemo(() => new Map(trackers.map((t) => [t.uri, t.value?.name || 'a tracker'])), [trackers])
  const linkedName = (uri) => names.get(uri) || 'another tracker'
  const [confirmRemove, setConfirmRemove] = useState(false)
  const name = tracker.value?.name || 'this tracker'

  // Leaving with something unsaved asks first. Our own moves (after a
  // Duplicate or a Delete) skip it, and so do the page's own sections. A
  // connection being edited (ConnectionSection, which writes on its own
  // Save) counts too.
  const bypass = useRef(false)
  // A bypass is for one move: once it lands (Leave from a section back to these settings) the question is back.
  const { key: locationKey } = useLocation()
  useEffect(() => {
    bypass.current = false
  }, [locationKey])
  const [connDirty, setConnDirty] = useState(false)
  // Which question a blocked move asks: the connection's (its form keeps its
  // draft only while it is on screen, so even a move to another section of
  // these settings would drop it) or the page's (one draft across sections).
  const blockedFor = useRef('page')
  const dirty = st.dirty || connDirty
  const blocker = useBlocker(
    useCallback(
      ({ currentLocation, nextLocation }) => {
        if (bypass.current) return false
        const within = isEdit(nextLocation.pathname) && editBase(nextLocation.pathname) === editBase(currentLocation.pathname)
        const conn = connDirty && nextLocation.pathname !== currentLocation.pathname
        const page = st.dirty && !within
        blockedFor.current = conn && (within || !st.dirty) ? 'conn' : 'page'
        return conn || page
      },
      [connDirty, st.dirty],
    ),
  )
  const connOnly = blockedFor.current === 'conn'
  useEffect(() => {
    if (!dirty) return undefined
    const onUnload = (e) => {
      e.preventDefault()
      e.returnValue = ''
    }
    window.addEventListener('beforeunload', onUnload)
    return () => window.removeEventListener('beforeunload', onUnload)
  }, [dirty])

  const removal = removalWords(st.removed)
  // Its group is closed to you: Save stays in reach but writes nothing, with the line why beside it.
  const lock = closedLockOf(tracker)
  const save = async () => {
    if (lock) {
      pushToast(lock.line, 'info')
      return false
    }
    if (st.blocker) return st.save()
    if (removal && !confirmRemove) {
      setConfirmRemove(true)
      return false
    }
    setConfirmRemove(false)
    return st.save()
  }

  if (!st.draft) return null

  // How you log it's lock note points to Duplicate only where More's
  // Duplicate makes a copy (the same test: MoreSection#duplicateLockOf).
  const form = { ...st.form, surface: isMobile ? 'page' : 'canvas', categoryNote: categoryNote(tracker, entries), canCopy: !duplicateLockOf(tracker, spaces) }
  const show = (id) => !section || section === id
  const project = st.draft.substrate === 'project'
  const storedGoal = tracker.value?.goal
  // "Met 2 of the last 4 weeks" reads a goal in periods; an all-time total has none.
  const allTime = storedGoal?.type === 'reach' && !storedGoal.period && !storedGoal.cadence && (storedGoal.basis === 'count' || storedGoal.aggregation === 'sum')
  const periods = storedGoal?.type && !allTime && entries.length && !st.changes?.goalChanged ? goalPeriods(tracker, entries, storedGoal, 4) : null
  const goalNote = periodsNote(periods)
  const blockedCheckins = checkinsBlocked(tracker)
  const allowLeave = () => {
    bypass.current = true
  }

  return (
    <PageColumns>
      <MainColumn>
        <LoadNotice notice={notice} className={s.loadNote} />
        <form
          className={s.sections}
          onSubmit={(e) => {
            e.preventDefault()
            save()
          }}
          onFocus={reveal}
          noValidate
          aria-label={`Settings for ${name}`}
        >
          {show('details') && (
            <DetailsSection
              form={form}
              withEmoji
              bare={!!section}
              folders={{ folders: st.folders, value: st.folderIds, onChange: st.setFolderIds, newFolder: st.newFolder, onNewFolder: st.setNewFolder, inSpace: !!tracker.space, place: spacePlace(tracker.space) }}
            />
          )}
          {show('input') && <InputSection form={form} linkedName={linkedName} bare={!!section} />}
          {show('goal') && !project && <GoalSection key={st.goalKey} draft={st.draft} goal={st.goal} onChange={st.setGoal} onNormalize={st.normalizeGoal} note={goalNote} bare={!!section} />}
          {section === 'goal' && project && <p className={f.note}>A project's goal is to finish its steps, so it needs no other. Change them under Steps.</p>}
          {/* One that logs itself is never asked: on the whole page its From another app section says so, so no Check-ins section repeats it (its own address still answers). */}
          {show('checkins') && !(hasConnection(tracker) && !section) && (
            <CheckinsSection checkins={checkins} device={device} value={st.checkinIds} onChange={st.setCheckinIds} blocked={blockedCheckins} bare={!!section} />
          )}
          {show('sharing') && (
            <SharingSection
              tracker={tracker}
              draft={st.draft}
              patch={st.form.patch}
              share={st.share}
              setShare={st.setShare}
              defaultEngagement={preferences?.value?.defaultEngagement || 'everyone'}
              autoShareOn={preferences?.value?.autoShareEnabled !== false}
              online={online}
              bare={!!section}
              spaceLabel={tracker.space ? spaces.labelsBySpace?.[tracker.space] || (tracker.space === spaces.personal ? 'just you' : '') : ''}
            />
          )}
          {show('connection') && isConnectable(tracker) && (
            <ConnectionSection tracker={tracker} online={online} bare={!!section} onConnected={st.adoptConnection} onDisconnected={st.clearConnection} onDirty={setConnDirty} pageDirty={st.dirty} />
          )}
          {show('more') && <MoreSection tracker={tracker} entries={entries} bare={!!section} onLeave={allowLeave} />}
          {st.dirty && (
            <div className={s.save}>
              {lock ? (
                <p id={lockId} className={s.saveNote}>
                  {lock.line}
                </p>
              ) : (
                st.blocker && (
                  <p className={s.saveNote} role="status">
                    {st.blocker}
                  </p>
                )
              )}
              <div className={s.saveRow}>
                <Button variant="secondary" onClick={st.reset} disabled={st.saving}>
                  Discard
                </Button>
                <Button type="submit" full busy={st.saving} busyLabel="Saving" disabled={!lock && !!st.blocker} aria-disabled={lock ? true : undefined} aria-describedby={lock ? lockId : undefined}>
                  Save changes
                </Button>
              </div>
            </div>
          )}
        </form>
      </MainColumn>
      <Rail label="How it will look" hideOnPhone>
        <Preview as="div" draft={st.draft} offProfile={!tracker.space && st.draft.visibility !== 'public'} headingId={previewId} always checkin={!blockedCheckins} live={live} />
      </Rail>
      <ResponsiveSheet
        open={confirmRemove}
        onClose={() => !st.saving && setConfirmRemove(false)}
        title={`Remove ${removal}?`}
        description="What was logged in them stays in your entries, but it won't show anywhere."
        footer={
          <>
            <Button variant="secondary" onClick={() => setConfirmRemove(false)} disabled={st.saving}>
              Keep them
            </Button>
            <Button full onClick={save} busy={st.saving} busyLabel="Saving">
              Remove and save
            </Button>
          </>
        }
      />
      <ResponsiveSheet
        open={blocker.state === 'blocked' && connOnly}
        onClose={() => blocker.state === 'blocked' && blocker.reset()}
        title="Leave without saving the connection?"
        description={`Your change to what ${name} counts isn't saved yet.`}
        footer={
          <>
            <Button variant="secondary" onClick={() => blocker.state === 'blocked' && blocker.reset()}>
              Keep editing
            </Button>
            <Button
              full
              onClick={() => {
                bypass.current = true
                if (blocker.state === 'blocked') blocker.proceed()
              }}
            >
              Leave
            </Button>
          </>
        }
      />
      <ResponsiveSheet
        open={blocker.state === 'blocked' && !connOnly}
        onClose={() => !st.saving && blocker.state === 'blocked' && blocker.reset()}
        closeLabel="Keep editing"
        title="Save your changes?"
        description={
          st.blocker
            ? `Your changes to ${name} can't be saved as they are: ${st.blocker.charAt(0).toLowerCase()}${st.blocker.slice(1)}.`
            : removal
              ? `Your changes to ${name} aren't saved yet. Saving removes ${removal}.`
              : `Your changes to ${name} aren't saved yet.`
        }
        footer={
          <>
            <Button
              variant="secondary"
              disabled={st.saving}
              onClick={() => {
                bypass.current = true
                if (blocker.state === 'blocked') blocker.proceed()
              }}
            >
              Discard
            </Button>
            <Button
              full
              busy={st.saving}
              busyLabel="Saving"
              disabled={!!st.blocker}
              onClick={async () => {
                const ok = await st.save()
                if (ok && blocker.state === 'blocked') {
                  bypass.current = true
                  blocker.proceed()
                }
              }}
            >
              Save
            </Button>
          </>
        }
      />
    </PageColumns>
  )
}

export default function TrackerSettings({ uri, section }) {
  const { trackers, entriesByTracker, status, loadedAt, settledAt, refused: refusedUris } = useTrackers()
  const { online } = useSync()
  const { session } = useAuth()
  const name = useTrackerName(uri)
  const tracker = uri ? trackers.find((t) => t.uri === uri) : null
  const sectionId = SECTION_IDS.includes(section) ? section : null
  const back = useBack(sectionId ? trackerSettingsPath(uri) : uri ? trackerPath(uri) : TRACKERS_PATH, sectionId ? 'Settings' : name)
  const title = sectionId === 'input' && tracker?.substrate === 'project' ? 'Steps' : sectionId ? SECTION_TITLES[sectionId] : 'Settings'

  // As the tracker's page does (Tracker.jsx, utils/trackerPage.js#missingState):
  // a cached snapshot makes the store ready at once, so "not here" waits for a
  // whole load to come back without it; a load that failed says so, with Try
  // again; offline, one of yours that isn't on this device yet says what it needs.
  const mine = !!session?.did && splitAtUri(uri)?.did === session.did
  const seen = missingState({ status, loadedAt, settledAt }, online)
  // In a space this session doesn't read (OwnSpaceRecord): never "not here".
  const unread = useOwnSpaceState(uri, !tracker && mine && seen === 'gone')
  const why = unread === 'wait' ? 'wait' : seen
  // A failed first load is said here, so the app's toast stands aside.
  useLoadErrorCard(!!uri && !tracker && mine && status === 'error')
  // Not here after the server refused its write (the store's `refused`): it
  // was never saved, which this page says in place of the dropped-write toast.
  const refused = !!uri && !tracker && mine && (refusedUris || []).includes(uri)
  useRefusedCard(uri, refused)
  // A handle in the link that didn't resolve (no such account, offline, no answer) says so.
  const target = useRecordUriState()
  const unresolved = !uri && !target.uri && target.status !== 'resolving' && target.status !== 'ready' ? target.status : null
  const waiting = !tracker && ((!uri && !unresolved) || status === 'loading' || status === 'idle' || (mine && why === 'wait'))
  const yours = <Button variant="secondary" href={TRACKERS_PATH} linkAs={Link} size="sm">Your trackers</Button>
  let body
  if (unresolved === 'offline') {
    body = (
      <MissingRecord why="offline" title="These settings need a connection" live>
        They open once you’re back online.
      </MissingRecord>
    )
  } else if (unresolved === 'failed') {
    body = <MissingRecord why="failed" title="These settings didn’t load" live onRetry={target.retry} />
  } else if (unresolved) {
    body = (
      <MissingRecord why="gone" title="No account has that handle" live action={yours}>
        The link may be mistyped, or the handle may have changed.
      </MissingRecord>
    )
  } else if (refused) {
    body = (
      <MissingRecord
        why="refused"
        title="This tracker wasn’t saved"
        action={
          <Button variant="secondary" href={NEW_TRACKER_PATH} linkAs={Link} size="sm">
            New tracker
          </Button>
        }
      >
        The server refused it, so it isn’t in your account. Make it again.
      </MissingRecord>
    )
  } else if (waiting) {
    body = (
      <Loading label="Loading the settings">
        <SkeletonText lines={6} />
      </Loading>
    )
  } else if (!tracker && mine && why === 'offline') {
    body = (
      <MissingRecord why="offline" title="This tracker isn’t on this device yet" action={yours}>
        Its settings need a connection to load. They open once you’re back online.
      </MissingRecord>
    )
  } else if (!tracker && mine && why === 'failed') {
    body = <MissingRecord why="failed" title="These settings didn’t load" />
  } else if (!tracker && mine && unread) {
    body = <OwnSpaceRecord words={unread} action={yours} />
  } else if (!tracker) {
    body = (
      <Empty title="These settings aren’t here" icon={<Icons.alert size={22} />} action={yours}>
        {mine ? 'This tracker isn’t in your account any more. It may have been deleted, here or on another device.' : 'Only your own trackers have settings, and this one isn’t yours.'}
      </Empty>
    )
  } else {
    body = <Settings tracker={tracker} entries={entriesByTracker?.[uri] || []} section={sectionId} />
  }

  // The tracker's name is in the heading for a reader, as the kicker over a
  // section's title and the back row over Settings show it: one run of
  // hidden text over the drawn word ("Goal, Run"), since a hidden span after
  // it would be read with a space before its comma.
  return (
    <Page
      name="tracker-settings"
      title={
        tracker ? (
          <>
            <span aria-hidden="true">{title}</span>
            <span className="sr">{`${title}, ${name}`}</span>
          </>
        ) : (
          title
        )
      }
      kicker={tracker && sectionId ? name : undefined}
      back={back}
    >
      {body}
    </Page>
  )
}
