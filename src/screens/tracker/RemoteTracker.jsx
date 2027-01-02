// Someone else's tracker at its permalink (data-map §6.6), shown read only,
// with "Track this too" to make your own copy (copyTracker: the same setup,
// none of their entries, your default visibility, D-20). No edit controls:
// it is not yours. Once you have a copy (it names this one as its `source`)
// the action is "Tracking it", a way to your copy, never a second copy; and
// until the store has loaded your trackers no copy proves nothing, so the
// action holds, as Profile's and Discover's tiles do (screens/friends/
// trackToo.js): busy while they load, held with the reason when they
// couldn't or wait on a connection.
//
// A public one is read off its owner's PDS (hooks/useRemoteRecord). One in a
// space (plan P6.10) is never on a public endpoint: another group member's
// tracker is read through the backend's space credential
// (hooks/useSpaceRecord, POST /spaces/read, that member's repo only), and
// shown with the same body plus who can see it and the not-encrypted
// sentence. Its copy stays in the same space (copyTracker's `space`), so
// nothing about it reaches the public network (the leak rule). Where it
// can't be read (spaces off here, someone's own private space, offline, not
// a member, a lapsed sign-in, gone) the page says which, in one line; a
// read that didn't answer is an error with Try again, and offline it reads
// again once back online (useRemoteRecord, useSpaceRecord). A member's
// tracker in one of your groups is reached from the group's standings, so
// its way back is the group (by name), not the member's
// public profile, which never lists it. On a phone the sync words (spec
// §10.5: "Offline" while the held record shows) sit in the hero's back row,
// since the page has no ScreenHeader to carry them; on desktop they are in
// the sidebar. Beside them, More: share it (its own link and card, P19.7; only
// a Public one has them, utils/recordShare.js), report the tracker (the one
// report sheet, screens/moderation) and block its owner. A blocked pair never sees each
// other: once you block the owner the page says so, with Unblock; if they
// blocked you (once the AppView can say), it says the tracker isn't
// available. Neither offers Track this too. Until the AppView's block read
// has answered the page stays loading, as a profile does (useBlockedBy), so a
// blocked pair never sees the tracker meanwhile; a block read that failed is
// a load that failed, with Try again.
//
// Over its name is whose it is, signed in and out: their picture and "Mira
// Okafor’s tracker" (the handle without a name, "Someone else's tracker" until
// the profile answers), and Whose it is, among its rows, leads to them by name.
//
// Signed out (P6.19, D-22; Tracker.jsx sends every tracker here, the owner's
// own included) it is the public page: the eyebrow is "Tracker" until the
// profile answers, the rows as signed in, and nothing that needs an account: no
// Track this too or its note, no More. Back is the owner's profile
// (nav.js#usePublicBack), the tab says the tracker's name. A space can't be
// read without a session (useSpaceRecord says so at once).
//
// Its metrics (P8.2, D-26) head the panel as tiles, read only, signed in
// and out (MetricTiles over utils/trackerPage.js#metricTiles), worked out
// from its entries read off the owner's PDS, or through the space for one in
// a space (hooks/useRemoteEntries). Only a record carrying metrics, or one
// with days to chart (its trends, D-51), reads its entries, and only once
// the block read has answered with no block. Each
// figure is in the viewer's units: the owner's pinned unit applies only to
// the owner (the tracker keeps its own uri), never signed out. While the
// entries load the tiles hold blocks for their figures; a read that failed
// or stopped short says the figures didn't load, with Try again, and offline
// that they load once back online (never "Nothing", architecture rule 9).
// Track this too copies the metrics (foreignCopy). A workout (P8.5) reads
// what it tracks in its sport's plural ("Runs"), and with no head here its
// tiles are all its metrics (a new one's four defaults); its copy keeps its
// entryMode and sport.
//
// Its head says what its tile on their profile and its link preview's card
// say ("This week", "32.1 km"; a notes tracker's latest note in the panel),
// from the same place: their public entries this week in the AppView
// (hooks/usePeopleWeek, utils/friendsProfile.js#trackerHead), never their
// repo. So only a Public tracker reads them: one Off their profile, or in a
// space, says how it is set up and nothing of its owner's, as before, and a
// project counts its steps from the record. While they load the figure's
// place is held; an AppView that is dark or has nothing leaves the head as
// it was. (It said only the setup until 2027-01-01, so a link whose card
// said "32.1 km this week" opened a page that didn't.)
//
// Its trends (P26.2, D-51) follow the tiles, signed in and out: the chart,
// the shaded month and the days of the week (Trends.jsx,
// MonthSection.jsx), read only and from the same entries, so every tracker with
// days to chart now reads them, metrics or not. Only what another reader may
// see: a trend that would read a private column counts the rows instead
// (utils/trend.js#trendBasis's `viewer`), and no day's note is shown. While
// the entries load the chart's place holds a block; a read that failed or
// stopped short draws no chart and says the figures didn't load (once, with
// the tiles or without them), never an empty one.
//
// Private fields (P8.3, D-26): a form column kept in its owner's private
// space never shows here, the owner's own public page included. Its rows are
// read as the public entry holds them, less any private column's values
// (fieldPrivacy#viewerRows: an old row written before the column went
// private may still hold one), and a metric reading a private column has no
// tile (metricShownToOthers); a record whose only metrics read one reads no
// entries at all. An off-your-profile column shows: this is the tracker's
// page, not a broadcast surface. In a group's space every column shows.
import { useEffect, useId, useMemo, useState } from 'react'
import { Link, useNavigate } from 'react-router-dom'
import { Avatar, Button, Empty, Icons, List, ListRow, Menu, PageBody, PrivacyNote, ScrollFoot, Skeleton, SolidHero, SolidPanel, TileQuote, labelAttr } from '../../ui'
import { Screen, ScreenHeader } from '../../app/Screen.jsx'
import SyncStatus from '../../app/SyncStatus.jsx'
import { usePageFoot } from '../../app/usePageFoot.js'
import { FRIENDS_PATH, groupPagePath, profilePath, trackerPath, useBack, usePublicBack } from '../../app/nav.js'
import { askWhoCanSee } from '../../app/overlays.js'
import { copyTracker, getDefaultVisibility, refuseFull, useTrackers } from '../../state/trackerStore.js'
import { loadSpaceLabel, useSpaces } from '../../state/spaceStore.js'
import { pushToast } from '../../state/toastStore.js'
import { useRemoteRecord } from '../../hooks/useRemoteRecord.js'
import { useRemoteEntries } from '../../hooks/useRemoteEntries.js'
import { usePeopleWeek } from '../../hooks/usePeopleWeek.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useReader } from '../../hooks/useReader.js'
import { useSpaceRecord } from '../../hooks/useSpaceRecord.js'
import { useOnline } from '../../state/syncStore.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useSignedOut } from '../../hooks/useSignedOut.js'
import { useDocumentTitle } from '../../hooks/useDocumentTitle.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { TRACKER_COLLECTIONS } from '../../services/trackerService.js'
import { SPACE_COPY, SPACE_TYPES, spaceAcceptsCollection } from '../../constants/spaces.js'
import { splitAtUri } from '../../utils/permalinks.js'
import { useSpaceKind, useSpaceName } from '../../hooks/useSpaceKind.js'
import { kindTitle, kindWord } from '../../utils/groupKind.js'
import { spaceOfUri } from '../../utils/spaceUri.js'
import { remoteSpaceWhy } from '../../utils/spacesView.js'
import { dayWords, foreignCopy, goalRowWords, metricTiles } from '../../utils/trackerPage.js'
import { trackerHead } from '../../utils/friendsProfile.js'
import { orWords } from '../../utils/friendsFeed.js'
import { metricsOf } from '../../utils/trackerMetrics.js'
import { isWorkout, sportOf } from '../../utils/workout.js'
import { metricShownToOthers, viewerRows } from '../../utils/fieldPrivacy.js'
import { INPUT_WORDS } from '../../utils/goalText.js'
import { personWords } from '../../utils/moderation.js'
import { unblockAccountHere, useBlockedBy } from '../../hooks/useChallengeBlocks.js'
import { useModerated, withTaken } from '../../hooks/useModerated.js'
import { useModerator } from '../../hooks/useModerator.js'
import { moderatorItems, reportItem } from '../moderation/items.jsx'
import { TakenDown } from '../moderation/TakenDown.jsx'
import { useModeration } from '../profile/Moderation.jsx'
import { shareTrackerItem } from '../shared/shareItems.jsx'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import MissingRecord, { madeState } from '../shared/MissingRecord.jsx'
import TrackerSkeleton from './TrackerSkeleton.jsx'
import MetricTiles, { FiguresHold } from './MetricTiles.jsx'
import { MonthSection } from './MonthSection.jsx'
import { TrendsSection, WeekdaysSection, useTrends } from './Trends.jsx'
import { trendBasis } from '../../utils/trend.js'
import { TRACK_TOO_WAITS } from '../friends/trackToo.js'
import { useOwnRecords } from '../../hooks/useOwnRecords.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { APP_NAME } from '../auth/Brand.jsx'
import s from './Tracker.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

const substrateForNsid = (nsid) => Object.keys(TRACKER_COLLECTIONS).find((k) => TRACKER_COLLECTIONS[k] === nsid) || null
const KIND_WORDS = { time: 'a timer', list: 'notes', dataset: 'rows of fields', game: 'games and matches', project: 'steps' }
const NO_TILES = Object.freeze([])
const NO_ROWS = Object.freeze([])

export default function RemoteTracker({ uri }) {
  const titleId = useId()
  const navigate = useNavigate()
  const p = splitAtUri(uri)
  const space = p?.space ? spaceOfUri(uri) : null
  const sp = useSpaces()
  const kindOf = useSpaceKind()
  const nameOf = useSpaceName()
  // In one of your groups, the way back is the group (by its name).
  const group = space ? (sp.groups || []).find((g) => g.uri === space) || null : null
  const groupName = group ? nameOf(space) : ''
  const appBack = useBack(
    group ? groupPagePath(space) : p?.did ? profilePath(p.did) : FRIENDS_PATH,
    group ? groupName || kindTitle(kindOf(space)) : p?.did ? 'Profile' : 'Friends',
  )
  const signedOut = useSignedOut()
  const publicBack = usePublicBack(p?.did ? { href: profilePath(p.did), label: 'Profile' } : null)
  const back = signedOut ? publicBack : appBack
  // `space` as its string: splitAtUri's object is new on every render.
  const pub = useRemoteRecord(p?.did, p?.collection, p?.rkey, { space })
  const priv = useSpaceRecord(space ? uri : null)
  const [busy, setBusy] = useState(false)
  const phone = useIsMobile()
  // The page's own bottom bar on a phone, measured once it is there (Track this too).
  const footRef = usePageFoot(phone)
  // Report and block its owner (More, in the hero's back row).
  const mod = useModeration()
  const { session } = useAuth()
  const { trackers } = useTrackers()
  const own = useOwnRecords()
  const [ownerProfile] = useProfiles(p?.did ? [p.did] : [])
  // A blocked pair never sees each other (CLAUDE.md, Moderation): your
  // blocks (the store's, or the AppView's until it has them) and, once the
  // AppView can say, theirs of you.
  // And one a moderator hid, or whose account isn't shown (D-66): the index
  // says, since this page is read from its owner's own server. Never asked
  // of a tracker in a space, which the index never sees.
  const publicUri = space ? null : uri
  const taken = useModerated({ viewerDid: session?.did || null, did: publicUri ? p?.did || null : null, uris: publicUri ? [publicUri] : [] })
  const by = withTaken(useBlockedBy(session?.did || null, p?.did || null), taken)
  const online = useOnline()
  const staff = useModerator()
  const mine = !!session?.did && p?.did === session.did
  const substrate = substrateForNsid(p?.collection)
  // A group's name, read once (spaceStore caches it), for "Who can see it".
  const memberOf = !!group
  useEffect(() => {
    if (memberOf) loadSpaceLabel(space).catch(() => {})
  }, [memberOf, space])
  const record = space ? priv.record : pub.record
  const status = space ? (priv.status === 'unavailable' ? 'missing' : priv.status) : pub.status
  const person = { did: p?.did, handle: ownerProfile?.handle || undefined, name: ownerProfile?.displayName || undefined }
  const blocked = by.iBlocked
  const blockedBy = !blocked && by.blocked
  const down = !blocked && !blockedBy && by.down
  // A tracker it could show waits for the block read: still out, the page
  // stays loading; failed, it says it didn't load.
  const showable = status === 'ready' && !!record?.value && !!substrate
  const blockHeld = showable && !mine && !by.known && !by.failed
  const blockFailed = showable && !mine && !by.known && !!by.failed
  // Signed out the tab is the page's h1: the tracker's name once it shows.
  const shown = showable && !blocked && !blockedBy && !down && !blockHeld && !blockFailed
  useDocumentTitle(signedOut ? `${shown ? record.value.name || 'Untitled' : 'Tracker'} · ${APP_NAME}` : null)
  // Its metrics' figures need its entries: read only for a record carrying
  // metrics (no other remote or public page reads more than it did), and
  // never across a block: not until the block read has answered (known is
  // true at once for your own and signed out), nor once it says blocked.
  // Only metrics it may show count: none reading a private column.
  const probe = useMemo(() => ({ uri, substrate, space, value: record?.value }), [uri, substrate, space, record])
  const wantsTiles = !!substrate && !!record?.value && metricsOf(probe).some((m) => metricShownToOthers(probe, m))
  // Its trends (D-51) read them too: every tracker with days to chart, from
  // what another reader may see (a trend over a private column counts rows).
  const wantsTrends = !!substrate && !!record?.value && !!trendBasis(probe, { viewer: true })
  const wants = wantsTiles || wantsTrends
  const remote = useRemoteEntries(p?.did, uri, { space, enabled: wants && !blocked && !blockedBy && !down && by.known })
  const now = useMinute()
  const reader = useReader()
  // Its head's figure: their public entries this week, as their profile's
  // tile reads them (never a tracker off their profile or in a space, which
  // the AppView's feed doesn't hold; a project has no entries).
  const listed = shown && !space && substrate !== 'project' && (record.value.visibility || 'public') === 'public'
  const week = usePeopleWeek(p?.did, { now, active: listed })
  const head = useMemo(() => {
    if (!shown) return null
    if (!listed && substrate !== 'project') return null
    return trackerHead({ uri, kind: substrate, record: record.value }, listed ? week.byTracker[uri] || [] : [], now, { partial: week.partial })
    // `reader`: whose units the figure reads in.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [shown, listed, substrate, uri, record, week.byTracker, week.partial, now, reader])
  // The figure's place is held while they load, for four seconds at most:
  // an AppView that never answers leaves the head as it was (the figure
  // still lands if it answers later).
  const [waited, setWaited] = useState(false)
  useEffect(() => {
    if (!listed) return undefined
    setWaited(false)
    const t = setTimeout(() => setWaited(true), 4000)
    return () => clearTimeout(t)
  }, [listed, uri])
  const headHeld = listed && week.loading && !waited
  // Until its entries are read the tiles wait (metricTiles' pending, for null).
  const ready = remote.status === 'ready'
  // Never a private column's values, even an old row's (viewerRows).
  const rows = useMemo(() => (wants && ready ? viewerRows(probe, remote.entries) : NO_ROWS), [wants, ready, probe, remote.entries])
  const tiles = useMemo(() => {
    if (!wantsTiles) return NO_TILES
    return metricTiles(probe, ready ? rows : null, { now, hide: (m) => !metricShownToOthers(probe, m) })
    // `reader`: whose units the figures read in.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [wantsTiles, probe, ready, rows, now, reader])
  const trends = useTrends(probe, rows, { now, viewer: true, hold: remote.status === 'loading' ? 'loading' : null, off: !wantsTrends })

  if (down) {
    return (
      <Screen name="tracker" labelledBy={titleId}>
        <ScreenHeader back={back} title="Tracker" titleId={titleId} />
        <PageBody className={s.state}>
          <div className={s.stateInner}>
            <TakenDown noun="tracker" target={{ type: 'tracker', uri, did: p.did, handle: person.handle, name: person.name }} stopped={by.stopped} />
          </div>
        </PageBody>
      </Screen>
    )
  }

  if (blocked || blockedBy) {
    return (
      <Screen name="tracker" labelledBy={titleId}>
        <ScreenHeader back={back} title="Tracker" titleId={titleId} />
        <PageBody className={s.state}>
          <div className={s.stateInner}>
            {blocked ? (
              <Empty
                icon={<Icons.block size={22} />}
                title={`You blocked ${personWords(person)}`}
                action={
                  <Button variant="secondary" size="sm" onClick={() => unblockAccountHere(session?.did, p.did, personWords(person))}>
                    Unblock
                  </Button>
                }
              >
                You won’t see each other’s check-ins, likes or replies here.
              </Empty>
            ) : (
              <Empty icon={<Icons.block size={22} />} title="This tracker isn’t available" live>
                You and this account can’t see each other’s check-ins, likes or replies here.
              </Empty>
            )}
          </div>
        </PageBody>
        {mod.dialogs}
      </Screen>
    )
  }

  if (!showable || blockHeld || blockFailed) {
    const loading = status === 'loading' || status === 'idle' || blockHeld
    // Why, in one line (spec §10.5): offline it waits and reads again once
    // back; a read that didn't answer is an error with Try again; an answer
    // without it is gone. In a space, utils/spacesView.js#remoteSpaceWhy.
    const reason = space ? priv.reason : null
    let why = 'gone'
    if (blockFailed ? !online : space ? reason === 'offline' : status === 'offline') why = 'offline'
    else if (blockFailed || (space ? reason === 'error' || reason === 'partial' : status === 'failed')) why = 'failed'
    const titles = { offline: 'This tracker needs a connection', failed: 'This tracker didn’t load', gone: space ? 'This tracker can’t be shown' : 'This tracker is gone' }
    let line = 'It may have been deleted, or the link is wrong.'
    if (blockFailed) line = why === 'offline' ? 'It opens once you’re back online.' : undefined // else MissingRecord's own line
    else if (space) line = remoteSpaceWhy(reason)
    else if (why === 'offline') line = 'It opens once you’re back online.'
    else if (why === 'failed') line = 'Its owner’s server didn’t answer. Try again in a moment.'
    else if (status === 'ready') line = 'It isn’t a kind of tracker this app can show.'
    if (loading) return <TrackerSkeleton back={back} remote />
    // Try again reads again what didn't answer: the block read, or the record.
    const retry = blockFailed ? () => by.retry?.() : space ? priv.retry : pub.retry
    return (
      <Screen name="tracker" labelledBy={titleId}>
        <ScreenHeader back={back} title="Tracker" titleId={titleId} />
        <PageBody className={s.state}>
          <div className={s.stateInner}>
            {/* Always after the loading page, so even 'gone' is announced. */}
            <MissingRecord why={why} title={titles[why]} live onRetry={retry} busy={blockFailed ? !!by.busy : space ? priv.busy : pub.busy}>
              {line}
            </MissingRecord>
          </div>
        </PageBody>
      </Screen>
    )
  }

  const tracker = { uri, substrate, space, value: record.value }
  const v = record.value
  const name = v.name || 'Untitled'
  // A workout tracks its sport's plural ("Runs", P8.5); its tiles are its metrics, with no head to yield to.
  const what = substrate === 'number' ? INPUT_WORDS[v.inputMethod] || 'an amount' : isWorkout(tracker) ? sportOf(tracker).plural : KIND_WORDS[substrate] || ''
  const goal = goalRowWords(tracker)
  // In a space, a copy goes into the same group (never out of it), so only
  // where you can write there: a group you're in whose type takes trackers.
  const canCopy = !space || (!!group && spaceAcceptsCollection(SPACE_TYPES.group, p.collection))
  // Your copy of it, if you have one; without one, why Track this too holds.
  const copy = (trackers || []).find((t) => t.value?.source?.uri === uri) || null
  const waits = copy ? null : TRACK_TOO_WAITS[own] || null
  const held = !!waits && own !== 'wait'

  // More: share it, report it, and block whoever it belongs to. Never on your
  // own, nor signed out (the last two need an account, and the address itself
  // is the link).
  const report = signedOut
    ? null
    : reportItem(
        { type: 'tracker', uri, did: p.did, collection: p.collection, handle: person.handle, name: person.name, label: name },
        session?.did || null,
        'Report this tracker',
      )
  const shareRow = signedOut ? null : shareTrackerItem(tracker, { session, who: person.name || (person.handle ? `@${person.handle}` : '') })
  if (report && shareRow) report.separated = true
  const blockRow = { label: `Block ${personWords(person)}`, icon: <Icons.block size={18} />, onSelect: () => mod.block(person), separated: !report && !!shareRow }
  // A moderator: hide it for everyone, or keep its owner off feeds (D-66). Never in a space.
  const staffItems = mine || signedOut || space ? [] : moderatorItems(staff, { type: 'tracker', uri, did: p.did, handle: person.handle, name: person.name, label: name })
  const more =
    mine || signedOut ? null : (
      <Menu
        label={`More: ${orWords([shareRow && `share ${name}`, report && (shareRow ? 'report it' : `report ${name}`), staffItems.length && 'hide it', `block ${personWords(person)}`].filter(Boolean))}`}
        items={[shareRow, report, blockRow, ...staffItems].filter(Boolean)}
      />
    )
  // Whose it is, over its name and among its rows: their picture and their
  // name, else the handle; neutral until the profile answers.
  const ownerKnown = !!(person.name?.trim() || person.handle)
  const eyebrow = ownerKnown ? `${personWords(person)}’s tracker` : signedOut ? 'Tracker' : "Someone else's tracker"
  const ownerHandle = person.name?.trim() && person.handle ? `@${person.handle}` : ''

  const trackToo = async () => {
    if (busy || !canCopy || copy) return
    if (waits) {
      pushToast(waits.toast, 'info')
      return
    }
    if (refuseFull()) return
    const record = foreignCopy(v)
    // A health tracker has no default: who can see your copy is asked (D-35).
    const who = space ? { space } : await askWhoCanSee(record, { name, starts: getDefaultVisibility(), action: 'Track this too' })
    if (!who) return
    setBusy(true)
    try {
      const made = await copyTracker(substrate, record, { uri, did: p.did }, { ...who, now })
      if (made?.uri) {
        const toast = pushToast(`${name} is in your trackers now.`, 'success', 3000)
        // If the server refuses it, its page says it wasn't saved, and this toast goes (madeState).
        navigate(trackerPath(made.uri), { state: madeState(toast) })
      }
    } finally {
      setBusy(false)
    }
  }

  // Track this too is this page's main action, so it is where your own
  // tracker's is (the audit's K18): on a phone the page's bottom bar, in the
  // tracker's colour, the tab bar stepping aside for it; on desktop the row
  // under the head. Once you track it, the way to your copy is there instead.
  const color = colorIdOf(tracker)
  const trackRow = signedOut ? null : copy ? (
    <div className={phone ? s.foot : cx(s.foot, s.deskFoot)}>
      <Button
        variant="secondary"
        size={phone ? 'lg' : 'md'}
        full={phone}
        icon={<Icons.check size={16} strokeWidth={2.6} />}
        href={trackerPath(copy.uri)}
        linkAs={Link}
        aria-label={`Tracking it. Open your copy of ${name}`}
      >
        Tracking it
      </Button>
    </div>
  ) : canCopy ? (
    <div className={phone ? cx(s.foot, s.footLimit) : cx(s.foot, s.deskFoot, s.remoteFoot)} data-label={labelAttr(color, 'RemoteTracker')}>
      <p className={s.footReason}>
        {held
          ? waits.toast
          : space
            ? `Track this too makes your own copy in this ${kindWord(kindOf(space))}: the same setup, none of their entries.`
            : 'Track this too makes your own copy: the same setup, none of their entries.'}
      </p>
      <Button
        variant="label"
        color={color}
        size={phone ? 'lg' : 'md'}
        full={phone}
        busy={busy || own === 'wait'}
        busyLabel={busy ? 'Copying' : 'Loading your trackers'}
        aria-disabled={held ? 'true' : undefined}
        onClick={trackToo}
      >
        Track this too
      </Button>
    </div>
  ) : null
  // A page further in than the place's own never brings the tab bar back
  // (spec §4.1): with no foot of its own there is no bar at all.
  const tabbar = !phone || signedOut ? undefined : trackRow ? 'off' : 'none'

  return (
    <Screen name="tracker" labelledBy={titleId} data-tabbar={tabbar}>
      <div className={s.page}>
        <SolidHero
          color={color}
          back={back}
          backActions={
            !signedOut && (phone || more) ? (
              <>
                {phone && <SyncStatus layout="phone" surface="solid" />}
                {more}
              </>
            ) : undefined
          }
          eyebrow={eyebrow}
          eyebrowIcon={<Avatar name={person.name || person.handle || ''} src={ownerProfile?.avatar || undefined} size={32} />}
          icon={<TrackerGlyph tracker={tracker} size={24} />}
          title={name}
          titleId={titleId}
          description={v.description || undefined}
          figureLabel={headHeld ? <Skeleton width={72} height={12} className={s.skeletonLine} /> : head?.label || undefined}
          value={headHeld ? <Skeleton width={120} height={48} radius={12} className={s.skeletonFigure} /> : (head?.value ?? undefined)}
          unit={headHeld ? undefined : head?.unit || undefined}
        />
        <SolidPanel className={s.panel}>
          {!phone && trackRow}
          <div className={s.mainCol}>
            {head?.quote && (
              <section className={s.remoteQuote} data-label={labelAttr(colorIdOf(tracker), 'RemoteTracker')} aria-label="Latest note">
                <TileQuote text={head.quote.text} when={dayWords(head.quote.date, now) || undefined} />
              </section>
            )}
            <MetricTiles
              tracker={tracker}
              tiles={tiles}
              hold={ready || remote.status === 'idle' ? null : remote.status}
              busy={remote.busy}
              onRetry={remote.retry}
            />
            {/* With no tiles to say it, the page says why its trends aren't drawn (never an empty chart, rule 9). */}
            {!tiles.length && wantsTrends && <FiguresHold hold={remote.status} busy={remote.busy} onRetry={remote.retry} />}
            <TrendsSection trends={trends} tracker={tracker} />
            {trends.model && <MonthSection tracker={tracker} entries={rows} now={now} basis={trends.basis} viewer />}
            <WeekdaysSection trends={trends} tracker={tracker} />
            <List label="About this tracker">
              {what && <ListRow size="md" title="What it tracks" value={what[0].toUpperCase() + what.slice(1)} />}
              {goal != null && <ListRow size="md" title="Goal" value={goal} />}
              {space && (
                <ListRow
                  size="md"
                  title="Who can see it"
                  subtitle={groupName || undefined}
                  value="A private space"
                  href={group ? groupPagePath(space) : undefined}
                  linkAs={group ? Link : undefined}
                />
              )}
              <ListRow size="md" title="Whose it is" subtitle={ownerHandle || undefined} value={ownerKnown ? personWords(person) : 'See their profile'} href={profilePath(p.did)} linkAs={Link} />
            </List>
            {space && (
              <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted} className={s.note}>
                Only the {kindWord(kindOf(space))}’s members can ask for it.
              </PrivacyNote>
            )}
          </div>
          {phone && trackRow && (
            <ScrollFoot ref={footRef} className={s.stickyFoot} data-sticky-foot="" hint={uri}>
              {trackRow}
            </ScrollFoot>
          )}
        </SolidPanel>
      </div>
      {!signedOut && mod.dialogs}
    </Screen>
  )
}
