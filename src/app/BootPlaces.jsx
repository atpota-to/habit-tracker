// BootPlaces: the boot screen's shape for each place (BootScreen picks one by
// the address). Each is the page's own layout, built from the primitives the
// screen uses, with skeleton blocks where its data goes, so when the account
// lands the words fill in and little moves. A title that needs no data is
// drawn as itself and is the page's h1: Home's date and greeting, "Trackers",
// "Friends". Home's hero is the ink card it will be (first run gives an
// account its check-ins), its blocks in the hero's chip tone.
//
//   home      the head with Log and the bell; on a phone the hero, a section
//             and its rows; on desktop the wide hero, the week's ledger card
//             and the rail's friends card
//   trackers  List | Board, the count and the grouping, sections of rows with
//             their one-tap buttons (desktop: the list's 760px card)
//   board     the switch on Board, the selects and a section of tiles
//   insights  the switch on Insights, the period's tools, three figures and
//             a card of rows
//   friends   Following | All | Discover, groups and challenges, two feed
//             cards (desktop: the head and the switch in the main column, the
//             rail's card beside them)
//   you       the head, the level card, the badges row and the settings rows
//   profile   someone's profile: the back row, the head, Follow and Share,
//             the tabs and the tiles
//   record    a tracker's or a challenge's page: its band in the skeleton's
//             neutrals over the panel, as screens/tracker/TrackerSkeleton
//   area      an area's page: the back row, its name and its trackers' rows at
//             the list's 760px measure
//   sub       any other page: the back row, the title and a panel of rows in
//             the 680px column most sub-pages share
//
// Each takes `name` (the <main>'s data-screen) and `label` (the polite
// status's words, and the h1 where the page's own title isn't known).
import { useId } from 'react'
import { Board, Card, Loading, MainColumn, PageBody, PageColumns, Rail, Skeleton, SolidHero, SolidPanel } from '../ui'
import { useIsMobile } from '../hooks/useIsMobile.js'
import { useMinute } from '../hooks/useMinute.js'
import { useCheckinDevice } from '../state/checkinDevice.js'
import { dateLine, greetingFor, partOfDay } from '../utils/homeModel.js'
import { Screen, ScreenBody, ScreenHeader } from './Screen.jsx'
import SyncStatus from './SyncStatus.jsx'
import s from './BootPlaces.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

// Words of different lengths, so a list reads as names and readings rather
// than a column of equal bars.
const NAMES = [74, 92, 64, 58, 88, 104, 70]
const READINGS = [96, 72, 150, 128, 140, 104, 84]
const VALUES = [24, 36, 108, 120, 40, 52, 44, 84]

const pick = (list, i) => list[i % list.length]
const range = (n) => Array.from({ length: n }, (_, i) => i)

function Pill({ width, height = 44 }) {
  return <Skeleton width={width} height={height} radius={height / 2} />
}

function Dot({ size }) {
  return <Skeleton circle size={size} />
}

/** A h1 for a page whose title isn't known yet: the status's words, unseen. */
function HiddenTitle({ id, label }) {
  return (
    <h1 id={id} className="sr">
      {label}
    </h1>
  )
}

/** A section's heading (and its quieter words, or a link, at the end). */
function SectionHead({ width = 130, end, className }) {
  return (
    <span className={cx(s.sectionHead, className)}>
      <Skeleton width={width} height={18} />
      {end ? <Skeleton width={end} height={13} /> : null}
    </span>
  )
}

/** A tracker's row (ui/TrackerRow): the glyph's tile, the name and its reading, the one-tap button. */
function TrackerRowShape({ i }) {
  return (
    <span className={s.trackerRow}>
      <Skeleton width={36} height={36} radius={11} />
      <span className={s.rowWords}>
        <Skeleton width={pick(NAMES, i)} height={15} />
        <Skeleton width={pick(READINGS, i)} height={12} />
      </span>
      <Pill width={64} />
    </span>
  )
}

/** A row with its value at the end (Home's today, the rail, settings). */
function ValueRow({ i, tile = 0, className }) {
  return (
    <span className={cx(s.valueRow, className)}>
      {tile ? <Skeleton width={tile} height={tile} radius={10} /> : null}
      <span className={s.rowWords}>
        <Skeleton width={pick(NAMES, i) + (tile ? 0 : 40)} height={15} />
      </span>
      <Skeleton width={pick(VALUES, i + 2)} height={13} />
    </span>
  )
}

/** A segmented switch (ui/Segmented) with the place's own choice raised. */
function Switch({ count, at, fit = false, seg, className }) {
  const style = { '--n': count, '--at': at, ...(seg ? { '--seg': `${seg}px` } : null) }
  return (
    <span className={cx(s.track, fit && s.trackFit, className)} style={style} aria-hidden="true">
      <span className={s.thumb} />
    </span>
  )
}

/* ==========================================================================
   Home
   ========================================================================== */

function HeroShape({ wide, startKey }) {
  const chips = wide ? [76, 84, 78, 64, 88, 100] : [84, 98, 80, 92]
  return (
    <div className={cx(s.hero, wide && s.heroWide)}>
      <span className={s.heroHead}>
        <Skeleton width={wide ? 132 : 118} height={14} />
        <Skeleton width={wide ? 112 : 100} height={13} />
      </span>
      <span className={s.heroMiddle}>
        <span className={s.heroWords}>
          <Skeleton width={wide ? 220 : 172} height={wide ? 52 : 42} radius={12} className={s.heroBig} />
          <Skeleton width={wide ? 330 : 130} height={wide ? 16 : 15} className={s.heroLine} />
        </span>
        {wide && (
          <span className={s.heroGo}>
            <Skeleton width={144} height={60} radius={20} />
            {startKey && <Skeleton width={84} height={12} className={s.heroPress} />}
          </span>
        )}
      </span>
      <span className={s.heroChips}>
        {chips.map((w, i) => (
          <Pill key={i} width={w} height={wide ? 36 : 32} />
        ))}
      </span>
      {!wide && <Skeleton height={60} radius={20} />}
    </div>
  )
}

/** The week as Home's ledger draws it: the days, a check-in's rows of cells, each row's summary. */
function LedgerShape() {
  return (
    <Card pad="lg" className={s.ledgerCard}>
      <span className={s.cardHead}>
        <Skeleton width={96} height={18} />
        <Skeleton width={84} height={13} />
      </span>
      <span className={s.ledger}>
        <span />
        {range(7).map((d) => (
          <Skeleton key={d} width={40} height={11} className={s.ledgerDay} />
        ))}
        <Skeleton width={64} height={11} className={s.ledgerEnd} />
        <Skeleton width={112} height={12} className={s.ledgerGroup} />
        {range(5).map((r) => (
          <span key={r} className={s.ledgerRow}>
            <span className={s.ledgerName}>
              <Dot size={10} />
              <Skeleton width={pick(NAMES, r)} height={14} />
            </span>
            {range(7).map((d) => (
              <Skeleton key={d} height={32} radius={10} />
            ))}
            <Skeleton width={pick(READINGS, r + 1) - 24} height={12} className={s.ledgerEnd} />
          </span>
        ))}
      </span>
    </Card>
  )
}

export function HomeBoot({ name, label }) {
  const titleId = useId()
  const desktop = !useIsMobile()
  const now = useMinute()
  const { keyboardShortcuts } = useCheckinDevice()
  const actions = (
    <>
      <Pill width={desktop ? 150 : 73} />
      <Dot size={44} />
    </>
  )
  return (
    <Screen name={name} labelledBy={titleId}>
      <ScreenHeader
        className={cx(s.homeHead, s[`greet-${partOfDay(now)}`])}
        title={greetingFor(now)}
        kicker={dateLine(now)}
        titleId={titleId}
        actions={actions}
      />
      <ScreenBody className={s.homeBody}>
        <Loading label={label}>
          {desktop ? (
            <PageColumns>
              <MainColumn>
                <HeroShape wide startKey={keyboardShortcuts} />
                <LedgerShape />
              </MainColumn>
              <Rail as="div">
                <Card>
                  <span className={s.cardHead}>
                    <Skeleton width={112} height={18} />
                    <Skeleton width={52} height={13} />
                  </span>
                  <ValueRow i={0} tile={32} className={s.railRow} />
                  <ValueRow i={3} tile={32} className={s.railRow} />
                </Card>
              </Rail>
            </PageColumns>
          ) : (
            <div className={s.homeStack}>
              <HeroShape />
              <SectionHead width={128} className={s.homeSection} />
              {range(3).map((i) => (
                <ValueRow key={i} i={i} tile={32} />
              ))}
            </div>
          )}
        </Loading>
      </ScreenBody>
    </Screen>
  )
}

/* ==========================================================================
   Trackers and the board
   ========================================================================== */

function TrackersHead({ titleId, desktop, at }) {
  const actions = desktop ? (
    <>
      <Skeleton width={260} height={44} radius={16} className={s.deskSearch} />
      <Switch count={3} at={at} fit seg={76} className={s.viewSwitch} />
    </>
  ) : (
    <>
      <Dot size={44} />
      <Pill width={96} />
    </>
  )
  return <ScreenHeader title="Trackers" titleId={titleId} actions={actions} className={at === 0 ? s.listHead : undefined} />
}

export function TrackersBoot({ name, label }) {
  const titleId = useId()
  const desktop = !useIsMobile()
  const sections = [
    { head: 150, meta: 92, rows: 5 },
    { head: 132, meta: 0, rows: 2 },
  ]
  let n = 0
  return (
    <Screen name={name} labelledBy={titleId}>
      <TrackersHead titleId={titleId} desktop={desktop} at={0} />
      <PageBody className={s.trackersBody}>
        <Loading label={label} className={s.listCol}>
          {!desktop && <Switch count={3} at={0} />}
          <span className={s.tools}>
            <Skeleton width={78} height={13} />
            {desktop ? <Skeleton width={166} height={40} radius={16} /> : <Skeleton width={150} height={14} />}
          </span>
          <span className={s.groups}>
            {sections.map((sec, k) => (
              <span key={k} className={s.group}>
                <SectionHead width={sec.head} end={sec.meta} className={s.groupHead} />
                {range(sec.rows).map(() => (
                  <TrackerRowShape key={n} i={n++} />
                ))}
              </span>
            ))}
          </span>
        </Loading>
      </PageBody>
    </Screen>
  )
}

// A tile's place on the board: a two-column tile or one across both.
const PHONE_TILES = [1, 1, 2, 2, 1, 1]
const DESK_TILES = [1, 1, 1, 1, 1, 1]

export function BoardBoot({ name, label }) {
  const titleId = useId()
  const desktop = !useIsMobile()
  return (
    <Screen name={name} labelledBy={titleId}>
      <TrackersHead titleId={titleId} desktop={desktop} at={1} />
      <PageBody className={s.trackersBody}>
        <Loading label={label}>
          {!desktop && <Switch count={3} at={1} />}
          <span className={s.boardTools}>
            {desktop ? (
              <>
                <Skeleton width={166} height={40} radius={16} />
                <Skeleton width={146} height={40} radius={16} />
                <Skeleton width={96} height={16} />
              </>
            ) : (
              <>
                <Skeleton width={96} height={16} />
                <Skeleton width={150} height={14} />
              </>
            )}
          </span>
          <SectionHead width={150} end={92} className={s.boardHead} />
          <Board as="div" className={s.tiles}>
            {(desktop ? DESK_TILES : PHONE_TILES).map((span, i) => (
              <span key={i} className={s.tile} data-span={span}>
                <Skeleton width={pick(NAMES, i)} height={15} />
                <Skeleton width={span === 2 ? 120 : 76} height={34} radius={10} className={s.tileFigure} />
                <Skeleton width={span === 2 ? 180 : 96} height={12} />
              </span>
            ))}
          </Board>
        </Loading>
      </PageBody>
    </Screen>
  )
}

// Insights: the period's tools, three figures, then a card of rows.
export function InsightsBoot({ name, label }) {
  const titleId = useId()
  const desktop = !useIsMobile()
  return (
    <Screen name={name} labelledBy={titleId}>
      <TrackersHead titleId={titleId} desktop={desktop} at={2} />
      <PageBody className={s.trackersBody}>
        <Loading label={label}>
          {!desktop && <Switch count={3} at={2} />}
          <span className={s.boardTools}>
            {desktop ? (
              <>
                <Skeleton width={166} height={40} radius={16} />
                <Skeleton width={150} height={16} />
                <Skeleton width={236} height={40} radius={16} />
              </>
            ) : (
              <>
                <Skeleton width={96} height={16} />
                <Skeleton width={150} height={14} />
              </>
            )}
          </span>
          <span className={s.insightTiles}>
            {range(3).map((k) => (
              <span key={k} className={s.insightTile}>
                <Skeleton width={pick(NAMES, k)} height={12} />
                <Skeleton width={96} height={26} radius={8} />
                <Skeleton width={150} height={12} />
              </span>
            ))}
          </span>
          <span className={s.insightCard}>
            <Skeleton width={132} height={18} />
            {range(5).map((k) => (
              <TrackerRowShape key={k} i={k} />
            ))}
          </span>
        </Loading>
      </PageBody>
    </Screen>
  )
}

/* ==========================================================================
   Friends
   ========================================================================== */

function FeedCardShape({ i }) {
  return (
    <span className={s.feedCard}>
      <span className={s.feedHead}>
        <Dot size={40} />
        <span className={s.rowWords}>
          <Skeleton width={pick(NAMES, i) + 40} height={14} />
          <Skeleton width={pick(READINGS, i + 1)} height={12} />
        </span>
      </span>
      <span className={s.feedChips}>
        {[96, 80, 72].map((w, k) => (
          <Skeleton key={k} width={w} height={32} radius={12} />
        ))}
      </span>
    </span>
  )
}

function GroupCardShape({ i }) {
  return (
    <span className={s.groupCard}>
      <Skeleton width={i ? 110 : 120} height={10} />
      <Skeleton width={i ? 96 : 124} height={15} />
      <Skeleton width={i ? 92 : 78} height={26} radius={8} className={s.groupFigure} />
    </span>
  )
}

export function FriendsBoot({ name, label }) {
  const titleId = useId()
  const desktop = !useIsMobile()
  const feed = (
    <span className={s.feed}>
      <FeedCardShape i={0} />
      <FeedCardShape i={1} />
    </span>
  )
  if (desktop) {
    return (
      <Screen name={name} labelledBy={titleId}>
        <ScreenBody className={s.friendsDeskBody}>
          <PageColumns>
            <MainColumn className={s.friendsMain}>
              <header className={s.friendsDeskHead}>
                <h1 id={titleId} className={s.deskTitle}>
                  Friends
                </h1>
                <span className={s.friendsDeskTools}>
                  <Skeleton height={44} radius={16} className={s.friendsSearch} />
                  <Dot size={44} />
                </span>
              </header>
              <Loading label={label} className={s.friendsMain}>
                <Switch count={3} at={0} fit seg={84} />
                {feed}
              </Loading>
            </MainColumn>
            <Rail as="div" className={s.friendsRail}>
              <Card>
                <span className={s.cardHead}>
                  <Skeleton width={170} height={18} />
                  <Skeleton width={52} height={13} />
                </span>
                <ValueRow i={1} tile={32} className={s.railRow} />
                <ValueRow i={4} tile={32} className={s.railRow} />
              </Card>
            </Rail>
          </PageColumns>
        </ScreenBody>
      </Screen>
    )
  }
  return (
    <Screen name={name} labelledBy={titleId}>
      <ScreenHeader
        title="Friends"
        titleId={titleId}
        actions={
          <>
            <Dot size={44} />
            <Dot size={44} />
          </>
        }
      />
      <ScreenBody className={s.friendsBody}>
        <Loading label={label}>
          <Switch count={3} at={0} />
          <span className={s.groupsStrip}>
            <SectionHead width={200} end={52} className={s.stripHead} />
            <span className={s.groupCards}>
              <GroupCardShape i={0} />
              <GroupCardShape i={1} />
            </span>
          </span>
          {feed}
        </Loading>
      </ScreenBody>
    </Screen>
  )
}

/* ==========================================================================
   You and someone's profile
   ========================================================================== */

function SettingsRows({ count }) {
  return range(count).map((i) => <ValueRow key={i} i={i + 2} />)
}

export function YouBoot({ name, label }) {
  const titleId = useId()
  const desktop = !useIsMobile()
  const progress = (
    <span className={s.progress} key="progress">
      <span className={s.levelCard}>
        <Skeleton width="55%" height={26} />
        <Skeleton height={8} radius={4} />
        <Skeleton width="40%" height={13} />
      </span>
      <span className={s.badgesRow}>
        <Dot size={34} />
        <Skeleton width="30%" height={16} />
      </span>
    </span>
  )
  const settings = (
    <span className={s.settings} key="settings">
      <SectionHead width={92} end={84} className={s.settingsHead} />
      <SettingsRows count={desktop ? 9 : 7} />
    </span>
  )
  return (
    <Screen name={name} labelledBy={titleId}>
      <HiddenTitle id={titleId} label={label} />
      <div className={s.youColumn}>
        <span className={s.youHead}>
          <Dot size={60} />
          <span className={s.youWho}>
            <Skeleton width={desktop ? 240 : 170} height={desktop ? 38 : 26} radius={10} />
            <Skeleton width={desktop ? 180 : 150} height={14} />
          </span>
          <Pill width={64} />
          <Skeleton width={150} height={14} className={s.youCounts} />
        </span>
        {/* The sync words where You draws them on a phone ("Updating the
            app" while a new build installs). */}
        {!desktop && (
          <div className={s.youSync}>
            <SyncStatus layout="phone" />
          </div>
        )}
        <Loading label={label} className={s.youLayout}>
          {desktop ? [settings, progress] : [progress, settings]}
        </Loading>
      </div>
    </Screen>
  )
}

export function ProfileBoot({ name, label }) {
  const titleId = useId()
  const desktop = !useIsMobile()
  return (
    <Screen name={name} labelledBy={titleId}>
      <HiddenTitle id={titleId} label={label} />
      <div className={s.profilePage}>
        <span className={s.profileBack}>
          <Skeleton width={96} height={20} />
          <span className={s.profileTools}>
            {!desktop && <SyncStatus layout="phone" />}
            <Skeleton width={28} height={8} radius={4} />
          </span>
        </span>
        <Loading label={label} className={s.profileHead}>
          <Dot size={76} />
          <Skeleton width={desktop ? 220 : 190} height={desktop ? 36 : 30} radius={10} className={s.profileName} />
          <Skeleton width={160} height={14} />
          <Skeleton width={desktop ? 280 : 250} height={14} />
          <span className={s.profileChips}>
            <Pill width={134} height={28} />
            <Skeleton width={84} height={14} />
            <Skeleton width={84} height={14} />
          </span>
          <span className={s.profileActions}>
            <Skeleton height={52} radius={18} className={s.profileFollow} />
            <Dot size={48} />
          </span>
          <Switch count={3} at={0} className={s.profileTabs} />
          <span className={s.profileTiles}>
            {range(desktop ? 6 : 4).map((i) => (
              <span key={i} className={s.tile}>
                <Skeleton width={40} height={40} radius={12} />
                <Skeleton width={pick(NAMES, i)} height={15} />
                <Skeleton width={84} height={30} radius={10} className={s.tileFigure} />
                <Skeleton width={72} height={12} />
                <Pill width={130} />
              </span>
            ))}
          </span>
        </Loading>
      </div>
    </Screen>
  )
}

/* ==========================================================================
   A record's page, and any other page
   ========================================================================== */

export function RecordBoot({ name, label }) {
  const titleId = useId()
  const desktop = !useIsMobile()
  return (
    <Screen name={name} labelledBy={titleId}>
      <SolidHero
        className={s.recordHero}
        color="grey"
        back={<Skeleton width={96} height={20} className={s.recordBack} />}
        backActions={desktop ? undefined : <SyncStatus layout="phone" surface="solid" />}
        icon={<span />}
        title={
          <>
            <span className="sr">{label}</span>
            <Skeleton width="50%" height={24} />
          </>
        }
        titleId={titleId}
        figureLabel={<Skeleton width={72} height={12} className={s.recordLine} />}
        value={<Skeleton width={120} height={48} radius={12} className={s.recordFigure} />}
        note={<Skeleton width={180} height={13} className={s.recordLine} />}
      />
      <SolidPanel className={s.recordPanel}>
        <Loading label={label}>
          {range(3).map((i) => (
            <ValueRow key={i} i={i + 4} />
          ))}
        </Loading>
      </SolidPanel>
    </Screen>
  )
}

export function AreaBoot({ name, label }) {
  const titleId = useId()
  return (
    <Screen name={name} labelledBy={titleId}>
      <ScreenHeader
        back={<Skeleton width={72} height={20} className={s.subBack} />}
        title={
          <>
            <span className="sr">{label}</span>
            <Skeleton width={200} height={26} radius={10} className={s.subTitle} />
          </>
        }
        titleId={titleId}
        className={s.listHead}
      />
      <ScreenBody className={s.areaBody}>
        <Loading label={label} className={s.listCol}>
          <Skeleton width={70} height={13} className={s.areaReading} />
          <span className={s.groups}>
            <span className={s.group}>
              {range(5).map((i) => (
                <TrackerRowShape key={i} i={i} />
              ))}
            </span>
          </span>
        </Loading>
      </ScreenBody>
    </Screen>
  )
}

export function SubBoot({ name, label }) {
  const titleId = useId()
  return (
    <Screen name={name} labelledBy={titleId}>
      <div className={s.subColumn}>
        <ScreenHeader
          back={<Skeleton width={72} height={20} className={s.subBack} />}
          title={
            <>
              <span className="sr">{label}</span>
              <Skeleton width={200} height={26} radius={10} className={s.subTitle} />
            </>
          }
          titleId={titleId}
        />
        <ScreenBody>
          <Loading label={label} className={s.subPanel}>
            <SectionHead width={150} className={s.subSection} />
            <SettingsRows count={6} />
          </Loading>
        </ScreenBody>
      </div>
    </Screen>
  )
}
