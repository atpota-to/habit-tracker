// A tracker's page (plan P4.3; spec §6 "A tracker"; artboard D6) at its public
// permalink (/profile/:actor/:nsid/:rkey, or the /space/… form). This is the
// place for full control (D-15): the head in its colour with this week's
// figure, the month, where it is asked and who can see it, the part that fits
// what it tracks, its history (edit and delete any entry), and at the foot
// the main action with a quick pick. app/RecordRoute.jsx sends the record here
// with `uri` (null while a handle in the link resolves, or when it didn't:
// hooks/useRecordUri#useRecordUriState says which) and the old suffix:
// 'history' (the whole history) or 'log' (the page with the log sheet open).
// While it loads the page is its own shape (TrackerSkeleton). One of yours
// whose write the server refused for good (the store's `refused`) and that
// isn't in your account says it wasn't saved (shared/MissingRecord).
// Shown from this device's copy after a refresh that failed, the panel (and
// the whole history) says it may be out of date, with Try again
// (shared/LoadNotice).
// Someone else's public tracker at the same address is read only, with
// "Track this too" (RemoteTracker). Signed out (P6.19, D-22) every tracker,
// the owner's own included, is RemoteTracker's public page, sent there
// before the page looks for it in the store (which never starts without an
// account);
// /history draws the same page, and a link whose handle didn't resolve
// leads to the owner's profile or the landing, never to Trackers (not
// public). On a phone the sync words (spec §10.5)
// sit in the head's back row, since the page has no ScreenHeader to carry
// them (as RemoteTracker does); on desktop they are in the sidebar. Arriving
// from the "stopped on two devices" toast (`state.focus = 'reconcile'`,
// app/effects/ReconcileTimerWatcher), focus goes to that card. A workout of
// yours that isn't archived has Import beside Edit in the head's back row
// (D-28 decision 4, P8.6: GPX and FIT files, app/overlays.js#openImportSheet),
// a workout in a space too (its figures, no route); RemoteTracker never has
// it. Last in that row, where the tracker is Public, three dots with Share:
// its link, which has a card of its own (P19.7, screens/shared/shareItems.jsx).
import { useEffect, useId, useRef } from 'react'
import { Link, useLocation, useNavigate, useParams } from 'react-router-dom'
import { Button, Menu, PageBody, ScrollFoot, SolidHero, SolidPanel } from '../../ui'
import { Screen, ScreenHeader } from '../../app/Screen.jsx'
import SyncStatus from '../../app/SyncStatus.jsx'
import { useNoTabBar, usePageFoot } from '../../app/usePageFoot.js'
import { HOME_PATH, NEW_TRACKER_PATH, TRACKERS_PATH, isPushed, profilePath, trackerPath, trackerSettingsPath, useBack, usePublicBack } from '../../app/nav.js'
import { openImportSheet, openLogSheet } from '../../app/overlays.js'
import { useShortcuts } from '../../app/keyboard.js'
import { trackerBindings } from '../../app/commands.js'
import { useClock, usePartsState, useTrackers } from '../../state/trackerStore.js'
import { useOnline } from '../../state/syncStore.js'
import { useBooksUnderWay } from '../../state/libraryStore.js'
import { useLoadErrorCard } from '../../state/loadErrorStore.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useSignedOut } from '../../hooks/useSignedOut.js'
import { useDocumentTitle } from '../../hooks/useDocumentTitle.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useRecordUriState } from '../../hooks/useRecordUri.js'
import { useLiveSeconds } from '../../hooks/useTrackerClock.js'
import { heroModel, mainAction, missingState } from '../../utils/trackerPage.js'
import { splitAtUri } from '../../utils/permalinks.js'
import TrackerBody, { TrackerHistorySection } from './TrackerBody.jsx'
import TrackerFoot from './TrackerFoot.jsx'
import { TimeConflicts } from './time/TimeParts.jsx'
import { substrateOf } from '../../constants/kinds.js'
import { FullHistory } from './History.jsx'
import RemoteTracker from './RemoteTracker.jsx'
import TrackerSkeleton from './TrackerSkeleton.jsx'
import LoadNotice, { loadNotice } from '../shared/LoadNotice.jsx'
import { shareTrackerItem } from '../shared/shareItems.jsx'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import MissingRecord, { useRefusedCard } from '../shared/MissingRecord.jsx'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { isWorkout, sportOf } from '../../utils/workout.js'
import { APP_NAME } from '../auth/Brand.jsx'
import { isReadOnly } from '../../utils/limits.js'
import s from './Tracker.module.css'

/** Is a record's repo the signed-in account's? */
export function isMine(uri, did) {
  const p = splitAtUri(uri)
  return !!p && !!did && p.did === did
}

const GONE_TITLE = {
  failed: 'This tracker didn’t load',
  offline: 'This tracker isn’t on this device yet',
  gone: 'This tracker is gone',
  refused: 'This tracker wasn’t saved',
}

const GONE_LINE = {
  offline: 'It needs a connection to load. It will open once you are back online.',
  gone: 'It may have been deleted, here or on another device.',
  refused: 'The server refused it, so it isn’t in your account. Make it again.',
}

/**
 * One of yours that isn't here (utils/trackerPage.js#missingState): offline,
 * a load that didn't finish, gone, or refused (its write turned down by the
 * server, so it was never saved). `live` when it replaces the loading page.
 */
function Gone({ name, back, why = 'gone', live }) {
  const titleId = useId()
  return (
    <Screen name={name} labelledBy={titleId}>
      <ScreenHeader back={back} title="Tracker" titleId={titleId} />
      <PageBody className={s.state}>
        <div className={s.stateInner}>
          <MissingRecord
            why={why}
            title={GONE_TITLE[why] || GONE_TITLE.gone}
            live={live}
            action={
              why === 'refused' ? (
                <Button variant="secondary" size="sm" href={NEW_TRACKER_PATH} linkAs={Link}>
                  New tracker
                </Button>
              ) : (
                <Button variant="secondary" size="sm" href={TRACKERS_PATH} linkAs={Link}>
                  All trackers
                </Button>
              )
            }
          >
            {GONE_LINE[why]}
          </MissingRecord>
        </div>
      </PageBody>
    </Screen>
  )
}

const UNRESOLVED = {
  missing: { why: 'gone', title: 'No account has that handle', line: 'The link may be mistyped, or the handle may have changed.' },
  offline: { why: 'offline', title: 'This tracker needs a connection', line: 'It opens once you’re back online.' },
  failed: { why: 'failed', title: 'This tracker didn’t load' },
}

/**
 * A link whose handle didn't resolve to an account (hooks/useResolvedDid#useResolvedActor).
 * No such account: the way on is your trackers, or signed out the landing
 * (`home`; PublicTracker leaves it out where the back slot already is that link).
 */
function Unresolved({ name, back, status, retry, signedOut = false, home = true }) {
  const titleId = useId()
  const u = UNRESOLVED[status] || UNRESOLVED.missing
  return (
    <Screen name={name} labelledBy={titleId}>
      <ScreenHeader back={back} title="Tracker" titleId={titleId} />
      <PageBody className={s.state}>
        <div className={s.stateInner}>
          <MissingRecord
            why={u.why}
            title={u.title}
            live
            onRetry={u.why === 'failed' ? retry : undefined}
            action={
              u.why !== 'gone' || (signedOut && !home) ? undefined : signedOut ? (
                <Button variant="secondary" size="sm" href={HOME_PATH} linkAs={Link}>
                  What is {APP_NAME}?
                </Button>
              ) : (
                <Button variant="secondary" size="sm" href={TRACKERS_PATH} linkAs={Link}>
                  All trackers
                </Button>
              )
            }
          >
            {u.line}
          </MissingRecord>
        </div>
      </PageBody>
    </Screen>
  )
}

function HistoryPage({ tracker }) {
  const titleId = useId()
  const store = useTrackers()
  const online = useOnline()
  const now = useMinute()
  const name = tracker.value?.name || 'Tracker'
  const back = useBack(trackerPath(tracker.uri), name)
  // As on the tracker's page: only a refresh that failed.
  const notice = store.status === 'ready' ? loadNotice({ ...store, total: 1, online, stale: 'This history may be out of date.' }) : null
  // Further in than the tracker's page, whose foot took the tab bar's place: no bar here.
  const tabbar = useNoTabBar()
  return (
    <Screen name="tracker-history" labelledBy={titleId} data-tabbar={tabbar}>
      {/* The artboard's word, with the tracker's name for a reader (and the
          tab's title): one run of hidden text over the drawn word, since a
          hidden span after it would be read with a space before its comma. */}
      <ScreenHeader
        back={back}
        title={
          <>
            <span aria-hidden="true">History</span>
            <span className="sr">{`History, ${name}`}</span>
          </>
        }
        titleId={titleId}
      />
      <PageBody className={s.state}>
        <div className={s.stateInner}>
          <LoadNotice notice={notice} className={s.loadNote} />
          <FullHistory tracker={tracker} entries={store.entriesByTracker[tracker.uri] || []} now={now} />
        </div>
      </PageBody>
    </Screen>
  )
}

// The arrivals already handed to the reconcile card, by location key, so a
// re-render (or the card's own refocus after Keep) never pulls focus back.
const reconcileArrivals = new Set()

/** Arriving with `state.focus = 'reconcile'`: focus the double stop's card heading once it is drawn. */
function useReconcileArrival() {
  const location = useLocation()
  useEffect(() => {
    if (location.state?.focus !== 'reconcile' || reconcileArrivals.has(location.key)) return undefined
    let tries = 0
    let raf = 0
    const go = () => {
      const heading = document.querySelector('#main [data-reconcile] h2, #main [data-reconcile] h3')
      // Marked done only once it happens (or gives up), so StrictMode's second run still does it.
      if (heading || tries >= 60) reconcileArrivals.add(location.key)
      if (heading) {
        heading.setAttribute('tabindex', '-1')
        heading.focus({ preventScroll: true })
        heading.closest('[data-reconcile]')?.scrollIntoView?.({ block: 'nearest' })
        return
      }
      // The store may still be reading the sessions: try for about a second.
      if (tries++ < 60) raf = requestAnimationFrame(go)
    }
    raf = requestAnimationFrame(go)
    return () => cancelAnimationFrame(raf)
  }, [location.key, location.state])
}

function Page({ tracker }) {
  const titleId = useId()
  useReconcileArrival()
  const phone = useIsMobile()
  const { session } = useAuth()
  const store = useTrackers()
  const partsState = usePartsState()
  const online = useOnline()
  const now = useMinute()
  const { running } = useClock()
  const liveSeconds = useLiveSeconds(tracker.uri)
  const back = useBack(TRACKERS_PATH, 'Trackers')
  const entries = store.entriesByTracker[tracker.uri] || []
  // Only a refresh that failed: a failed first load is the app's toast.
  const notice = store.status === 'ready' ? loadNotice({ ...store, total: 1, online, stale: 'These figures may be out of date.' }) : null
  // A Books tracker's head also shows the books being read (P10.4).
  const underWay = useBooksUnderWay(tracker)
  const ctx = { trackers: store.trackers, entriesByTracker: store.entriesByTracker, partsState, underWay }
  const h = heroModel(tracker, entries, { now, ctx, liveSeconds })
  const name = tracker.value?.name || 'Untitled'
  // On a phone the foot is the page's bottom bar (D6), so the tab bar steps
  // aside for it (app/Shell.module.css, data-tabbar="off"); a tracker with
  // nothing to put there has no bar at all ("none"), as its History and
  // Settings, so the tab bar is the same on every tracker's page.
  const act = mainAction(tracker, entries, running, { ctx, now })
  const hasFoot = !!(act.main || act.quick || act.reason)
  // The foot is as tall as what it holds (a time tracker's category row makes
  // it two rows): its own height is the page's bottom bar's (app/usePageFoot.js).
  const footRef = usePageFoot(phone && hasFoot)
  // On desktop a double stop comes before the foot, so Start is not the first thing under the head.
  const time = substrateOf(tracker) === 'time'
  // A workout's Import (P8.6): its name starts with the word it shows (WCAG 2.5.3).
  const sport = isWorkout(tracker) && !isReadOnly(tracker) ? sportOf(tracker) : null
  const share = shareTrackerItem(tracker, { session })
  return (
    <Screen name="tracker" labelledBy={titleId} data-tabbar={phone ? (hasFoot ? 'off' : 'none') : undefined}>
      <div className={s.page}>
        <SolidHero
          color={colorIdOf(tracker)}
          back={back}
          backActions={
            <>
              {phone && <SyncStatus layout="phone" surface="solid" />}
              {sport && (
                <Button variant="text" size="sm" onClick={() => openImportSheet(tracker.uri)} aria-label={`Import ${sport.plural} from a file`}>
                  Import
                </Button>
              )}
              <Button variant="text" size="sm" href={trackerSettingsPath(tracker.uri)} linkAs={Link} aria-label={`Edit ${name}`}>
                Edit
              </Button>
              {share && <Menu label={`More: share ${name}`} items={[share]} />}
            </>
          }
          icon={<TrackerGlyph tracker={tracker} size={24} />}
          title={name}
          titleId={titleId}
          description={tracker.value?.archivedAt ? 'Archived' : undefined}
          figureLabel={h.label || undefined}
          value={h.value ?? undefined}
          unit={h.unit || undefined}
          progress={h.progress || undefined}
          slots={h.slots}
          note={h.note || undefined}
        />
        <SolidPanel className={s.panel}>
          <LoadNotice notice={notice} className={s.loadNote} />
          {!phone && time && <TimeConflicts tracker={tracker} />}
          {!phone && <TrackerFoot tracker={tracker} size="md" className={s.deskFoot} />}
          <div className={s.cols}>
            <TrackerBody tracker={tracker} history={phone} conflicts={phone} />
            {!phone && (
              <div className={s.rail}>
                <TrackerHistorySection tracker={tracker} />
              </div>
            )}
          </div>
          {phone && hasFoot && (
            <ScrollFoot ref={footRef} className={s.stickyFoot} data-sticky-foot="" hint={tracker.uri}>
              <TrackerFoot tracker={tracker} />
            </ScrollFoot>
          )}
        </SolidPanel>
      </div>
    </Screen>
  )
}

/**
 * Signed out: RemoteTracker's public page for any tracker, /history too.
 * While a handle in the link resolves, its loading shape; one that didn't
 * says so. Back is the owner's profile (nav.js#usePublicBack), or with no
 * account behind the handle none: on a phone opened cold the back slot is
 * the landing's link ("What is Ethogram?"), so the card doesn't offer it
 * again; on desktop the card's is the one (beside the bar's brand). The tab
 * names the page (useDocumentTitle); RemoteTracker names it once it has
 * the uri.
 */
function PublicTracker({ uri }) {
  const target = useRecordUriState()
  const { actor } = useParams()
  const phone = useIsMobile()
  const pushed = isPushed(useLocation())
  const st = uri || target.uri ? 'ready' : target.status
  const parent = actor && st !== 'missing' ? { href: profilePath(actor), label: 'Profile' } : null
  const back = usePublicBack(parent)
  useDocumentTitle(uri ? null : `Tracker · ${APP_NAME}`)
  if (uri) return <RemoteTracker uri={uri} />
  if (st === 'ready' || st === 'resolving') return <TrackerSkeleton back={back} remote />
  return <Unresolved name="tracker" back={back} status={st} retry={target.retry} signedOut home={!(phone && !pushed && !parent)} />
}

export default function Tracker(props) {
  // Signed out the store never starts: the page never looks for it there.
  return useSignedOut() ? <PublicTracker {...props} /> : <AppTracker {...props} />
}

function AppTracker({ uri, suffix }) {
  const { session } = useAuth()
  const { trackers, status, loadedAt, settledAt, refused: refusedUris } = useTrackers()
  const online = useOnline()
  const navigate = useNavigate()
  const back = useBack(TRACKERS_PATH, 'Trackers')
  const tracker = uri ? trackers.find((t) => t.uri === uri) : undefined
  const mine = isMine(uri, session?.did)
  const target = useRecordUriState()
  // A state that replaces the loading page is announced (MissingRecord's `live`).
  const waited = useRef(false)
  const waiting = (name) => {
    waited.current = true
    return <TrackerSkeleton name={name} back={back} />
  }
  // A failed first load is said on this page (Gone), so the app's toast stands aside.
  useLoadErrorCard(!!uri && !tracker && mine && status === 'error')
  // A cached snapshot makes the store ready at once, so "gone" waits for a
  // whole load to come back without it; a load that failed says so, with
  // Try again; offline, it says what it needs. Not here after the server
  // refused its write is one that was never saved, which this page says in
  // place of the dropped-write toast.
  const why = uri && !tracker && mine ? missingState({ status, loadedAt, settledAt }, online) : null
  const refused = !!why && (refusedUris || []).includes(uri)
  useRefusedCard(uri, refused)

  // …/log opens the log sheet over the page once, and the address becomes the page's.
  const opened = useRef(false)
  useEffect(() => {
    if (suffix !== 'log' || !tracker || opened.current) return
    opened.current = true
    openLogSheet(tracker.uri)
    navigate(trackerPath(tracker.uri), { replace: true })
  }, [suffix, tracker, navigate])

  // The page's own keys (spec §8, D-49): L logs it, E opens its settings, H its history.
  useShortcuts(trackerBindings(tracker, { suffix }), { enabled: !!tracker })

  const name = suffix === 'history' ? 'tracker-history' : 'tracker'
  if (!uri) {
    // A handle in the link: resolving, or it didn't (no such account, offline, no answer).
    const st = target.uri ? 'ready' : target.status
    if (st === 'ready' || st === 'resolving') return waiting(name)
    return <Unresolved name={name} back={back} status={st} retry={target.retry} />
  }
  if (!tracker) {
    if (!mine) return <RemoteTracker uri={uri} />
    if (refused) return <Gone name={name} back={back} why="refused" />
    if (why !== 'wait') return <Gone name={name} back={back} why={why} live={waited.current || undefined} />
    return waiting(name)
  }
  if (suffix === 'history') return <HistoryPage tracker={tracker} />
  return <Page tracker={tracker} />
}

