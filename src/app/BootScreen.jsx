// BootScreen: the screen while the session or the first load resolves
// (html[data-app="booting"]), and a route's loading fallback. Skeleton
// blocks in the page's own layout (BootPlaces.jsx: Home, Trackers and its
// board, Friends, You, someone's profile, a tracker's or a challenge's page,
// any other page), inside as much of the shell's chrome as the account is
// known for (gate.js#bootChrome: all of it, the sidebar without the tab bar
// before first run is known to be done, or none for a visitor).
//
// A flow (nav.js#flowOf) is drawn as the flow: no tabs, inside FocusLayout
// (the gate puts it there; a route's loading fallback is already in it). A
// check-in is its dark page with the FocusBar and the card's place (on a
// phone the card's own size and place, so it doesn't grow when it lands);
// its summary the light column with Done at the foot; a form (New tracker, a
// new challenge or group) the FocusBar over a title and rows. The way out
// works already (Esc too): the bar's goes back, else to the flow's parent
// page; the summary's Done goes home, as the summary's does.
//
// `shape` overrides the address: 'first-run' (first run's own column and
// chips, for its lazy fallback, whatever the address) and 'neutral' (no page
// shape to draw: nobody is known to be signed in, so the sign-in or the
// landing may well be next; and the landing, the sign-in, Create an account,
// the terms and a deletion's page while their code loads). The neutral page
// is the splash (app/splash.js: the animated mark, the name, a line of
// words), which draws nothing for its first 600ms, so a wait that is over
// at once is a plain page as before.
//
// While the launch update gate holds the boot screen for a new build and the
// hold has lasted (utils/updateGate.js#isUpdateAnnounced), the label a screen
// reader hears is "Updating the app", the words SyncStatus shows where the
// sync words go; the splash, which has no header, says them under the name.
//
// `offline`: signed in with nothing on this device to show yet (no
// snapshot) and the device is offline, so the first load can't run. Rather
// than skeletons that never resolve, it says so; the reconnect resync loads
// the account and the app opens on its own. The title already says offline,
// so the sync status shows only for changes still to sync.
import { useCallback, useSyncExternalStore } from 'react'
import { useLocation, useNavigate } from 'react-router-dom'
import { Button, Loading, Skeleton, SkeletonRow } from '../ui'
import useIsoLayoutEffect from '../ui/useIsoLayoutEffect.js'
import { useSync } from '../state/syncStore.js'
import { isPeopleTab, profileTab } from '../utils/friendsProfile.js'
import { isUpdateAnnounced, subscribeUpdateGate } from '../utils/updateGate.js'
import { BOARD_PATH, FRIENDS_PATH, GROUPS_PATH, HOME_PATH, INSIGHTS_PATH, LIST_PATH, NEW_TRACKER_PATH, TRACKERS_PATH, YOU_PATH, flowOf, publicPageOf, recordKind, useGoBack } from './nav.js'
import { FocusScreen } from './FocusLayout.jsx'
import { useShortcuts } from './keyboard.js'
import { Screen, ScreenHeader } from './Screen.jsx'
import { AreaBoot, BoardBoot, FriendsBoot, HomeBoot, InsightsBoot, ProfileBoot, RecordBoot, SubBoot, TrackersBoot, YouBoot } from './BootPlaces.jsx'
import { holdSplash, setSplashWords } from './splash.js'
import { UPDATING_WORDS } from './syncWords.js'
import s from './BootScreen.module.css'

const OFFLINE = {
  title: 'You’re offline',
  text: 'Your trackers load as soon as you’re back online.',
}

// The four places (Trackers' board, its list and Insights), each its own shape.
const PLACES = { [HOME_PATH]: HomeBoot, [BOARD_PATH]: BoardBoot, [LIST_PATH]: TrackersBoot, [INSIGHTS_PATH]: InsightsBoot, [FRIENDS_PATH]: FriendsBoot, [YOU_PATH]: YouBoot }

/**
 * The address's shape: a flow's ('checkin', 'summary', 'form'), or the page
 * that draws there. Someone's profile and its views are 'profile' (its people
 * lists are rows: 'sub'); a tracker's permalink and a challenge are
 * 'record' (a tracker's /history is rows); an area is 'area'; anything else
 * is 'sub'.
 */
function shapeOf(pathname) {
  const p = `/${String(pathname || '').replace(/^\/+|\/+$/g, '')}`
  if (PLACES[p]) return p
  const flow = flowOf(p)
  if (flow) return flow
  const page = publicPageOf(p)
  if (page === 'profile') {
    const tab = p.split('/')[3]
    return tab && isPeopleTab(profileTab(decodeURIComponent(tab))) ? 'sub' : 'profile'
  }
  if (page === 'challenge' || (page === 'tracker' && !/\/history$/.test(p))) return 'record'
  return recordKind(p.split('/')[3]) === 'folder' ? 'area' : 'sub'
}

const SHAPES = { ...PLACES, profile: ProfileBoot, record: RecordBoot, area: AreaBoot, sub: SubBoot }

// First run's first step: its suggestions, as chips.
const CHIP_WIDTHS = [82, 68, 62, 80, 62, 106, 92, 64, 74, 74, 92]

export default function BootScreen({ name = 'booting', label: loadingLabel = 'Loading your trackers', offline = false, shape: shapeProp }) {
  const updating = useSyncExternalStore(subscribeUpdateGate, isUpdateAnnounced, isUpdateAnnounced)
  const label = updating ? UPDATING_WORDS : loadingLabel
  const { pending } = useSync()
  const { pathname } = useLocation()
  const shape = shapeProp || shapeOf(pathname)
  if (offline) {
    return (
      <Screen name={name} label={OFFLINE.title} data-offline="">
        <ScreenHeader title={OFFLINE.title} description={OFFLINE.text} sync={pending > 0} />
        <Loading label={`${OFFLINE.title}. ${OFFLINE.text}`} />
      </Screen>
    )
  }
  if (shape === 'checkin' || shape === 'form') return <FlowBoot name={name} label={label} shape={shape} pathname={pathname} />
  if (shape === 'summary') return <SummaryBoot name={name} label={label} />
  if (shape === 'neutral') return <SplashBoot name={name} label={label} words={updating ? UPDATING_WORDS : ''} />
  if (shape === 'first-run') {
    return (
      <Screen name={name} label={label} className={s.firstRun}>
        <h1 className="sr">{label}</h1>
        <div className={s.firstRunPanel}>
          <Loading label={label} className={s.firstRunBlocks}>
            <span className={s.firstRunHead}>
              <Skeleton width="80%" height={32} radius={10} />
              <Skeleton width="55%" height={32} radius={10} />
              <Skeleton width="85%" height={14} />
            </span>
            <span className={s.chips}>
              {CHIP_WIDTHS.map((w, i) => (
                <Skeleton key={i} width={w} height={44} radius={14} />
              ))}
            </span>
          </Loading>
        </div>
      </Screen>
    )
  }
  const Place = SHAPES[shape] || SubBoot
  return <Place name={name} label={label} />
}

// The plain page under the splash. The splash is one node outside the root
// (app/splash.js), held while this is drawn, so its motion runs on when this
// gives way to another plain page (a screen's loading fallback); its words
// are for the eye, the status here says the same to a screen reader.
function SplashBoot({ name, label, words }) {
  useIsoLayoutEffect(() => holdSplash(), [])
  useIsoLayoutEffect(() => setSplashWords(words), [words])
  return (
    <Screen name={name} label={label}>
      <h1 className="sr">{label}</h1>
      <Loading label={label} />
    </Screen>
  )
}

// A check-in's summary: its light column, and Done at the foot (Esc too),
// which goes home as the summary's does.
function SummaryBoot({ name, label }) {
  const navigate = useNavigate()
  const done = useCallback(() => navigate(HOME_PATH), [navigate])
  useShortcuts({ Escape: done })
  return (
    <Screen name={name} label={label} className={s.summary}>
      <h1 className="sr">{label}</h1>
      <div className={s.summaryColumn}>
        <Loading label={label} className={s.summaryBlocks}>
          <Skeleton width={150} height={14} />
          <Skeleton width={240} height={38} />
          <SkeletonRow subtitle={false} />
          <SkeletonRow subtitle={false} />
          <SkeletonRow subtitle={false} />
        </Loading>
      </div>
      <div className={s.summaryFoot}>
        <div className={s.summaryFootInner}>
          <Button full onClick={done}>
            Done
          </Button>
        </div>
      </div>
    </Screen>
  )
}

// A check-in or a form, in the flow's own page and bar.
function FlowBoot({ name, label, shape, pathname }) {
  const checkin = shape === 'checkin'
  const parent = checkin ? HOME_PATH : pathname.startsWith(NEW_TRACKER_PATH) ? TRACKERS_PATH : GROUPS_PATH
  const leave = useGoBack(parent)
  const exit = checkin ? { label: 'Leave', ariaLabel: 'Leave the check-in', onClick: leave } : { label: 'Cancel', onClick: leave }
  return (
    <FocusScreen name={name} label={label} surface={checkin ? 'checkin' : 'light'} exit={exit} bodyClassName={checkin ? s.checkinBody : undefined}>
      <h1 className="sr">{label}</h1>
      {checkin ? (
        <Loading label={label} className={s.checkin}>
          <div className={s.card} aria-hidden="true" />
        </Loading>
      ) : (
        <Loading label={label}>
          <div className={s.blocks}>
            <Skeleton width="55%" height={34} radius={10} />
            <SkeletonRow />
            <SkeletonRow />
            <SkeletonRow />
            <SkeletonRow />
          </div>
        </Loading>
      )}
    </FocusScreen>
  )
}
