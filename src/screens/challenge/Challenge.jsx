// A challenge (plan P5.3, P5.4; artboard D13) at /challenge/:did/:rkey, or a
// challenge's record permalink (old links and challenges in a space, which
// app/RecordRoute.jsx sends here with `uri`).
//
//   - the head in the challenge's colour: back, Share (public only: a post
//     would name a group in public) and More (leave; delete when it is
//     yours), "Public challenge · 6 people", the name, the rule and the end,
//     and your rank big ("3rd") with your total and the gap in ranks, not
//     names ("4.4 km to 2nd");
//   - Standings: a private group's board, assembled from the members' repos
//     (works today); a public challenge's cross-user board from the AppView
//     once it is online, and until then your own figure with an honest note;
//   - the foot: Invite and the main log action for the tracker you count it
//     with (the log sheet, or the clock), or Join (D14's sheet) when you are
//     not in it. "Hide my rank" is not offered: no record can say it yet.
//
// Phone: D13, the foot in place of the tab bar. Desktop (not drawn): the head
// as a rounded card, the actions under it, the board beside a rail card for
// the tracker you count it with.
import { useEffect, useId, useState } from 'react'
import { Link, useLocation, useNavigate, useParams } from 'react-router-dom'
import {
  Avatar,
  Button,
  Card,
  Empty,
  IconButton,
  Icons,
  List,
  ListRow,
  Loading,
  MainColumn,
  Menu,
  PageBody,
  PageColumns,
  PrivacyNote,
  Rail,
  ResponsiveSheet,
  RowIcon,
  Section,
  SkeletonText,
  SolidHero,
  SolidPanel,
  Standings,
} from '../../ui'
import { Screen, ScreenHeader } from '../../app/Screen.jsx'
import { GROUPS_PATH, profilePath, trackerPath, useBack } from '../../app/nav.js'
import { openLogSheet } from '../../app/overlays.js'
import {
  challengeSelfProgress,
  deleteChallenge,
  entriesFor,
  leaveChallenge,
  spaceOf,
  toggleMilestone,
  useTrackers,
} from '../../state/trackerStore.js'
import { openBskyCompose } from '../../state/uiStore.js'
import { pushToast } from '../../state/toastStore.js'
import { useSync } from '../../state/syncStore.js'
import { TRACKER_COLLECTIONS } from '../../services/trackerService.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useChallengeRecord } from '../../hooks/useChallengeRecord.js'
import { useChallengeStandings } from '../../hooks/useChallengeStandings.js'
import { useGroupBoard } from '../../hooks/useGroups.js'
import { startClockWithToast, stopClockWithToast, useTrackerClock } from '../../hooks/useTrackerClock.js'
import { mainAction } from '../../utils/trackerPage.js'
import { splitAtUri } from '../../utils/permalinks.js'
import { challengeInvitePayload } from '../../utils/shareText.js'
import {
  boardNote,
  boardValue,
  challengeColor,
  colorTrackerFor,
  eyebrowFor,
  fmtFor,
  gapWords,
  joinable,
  ordinal,
  phaseOf,
  rankOrder,
  rankRows,
  ruleSentence,
  standingFor,
} from '../../utils/groups.js'
import { TrackerGlyph, colorOf } from '../tracker/TrackerIcon.jsx'
import JoinSheet from './JoinSheet.jsx'
import InviteSheet from './InviteSheet.jsx'
import s from './Challenge.module.css'

const unitWords = (v) => (v?.substrate === 'time' ? '' : String(v?.template?.unit || '').trim())

/** The board to draw: a group's, the AppView's, or none; your row marked, your own figure fresh from this device. */
function useBoard(challenge, { myDid, status, joined }) {
  const v = challenge?.value || {}
  const space = spaceOf(challenge)
  const group = useGroupBoard(space ? challenge : null, myDid)
  const pub = useChallengeStandings(challenge, { enabled: !space })
  if (space) return { kind: 'group', ranked: group.ranked, loading: group.loading, partial: group.partial, error: group.error }
  if (!pub.rows.length) return { kind: 'none', ranked: [], loading: pub.loading }
  const mine = Number.isFinite(Number(status?.current)) ? Number(status.current) : null
  const rows = pub.rows.map((r) => ({ id: r.did, did: r.did, name: r.name, current: r.did === myDid && mine != null ? mine : r.current, you: r.did === myDid }))
  if (joined && myDid && !rows.some((r) => r.you) && mine != null) rows.push({ id: myDid, did: myDid, name: 'You', current: mine, you: true })
  return { kind: 'public', ranked: rankRows(rows, v), loading: false }
}

function boardRows(ranked, v) {
  const order = rankOrder(v)
  const vals = ranked.map((r) => Number(r.current)).filter((n) => Number.isFinite(n))
  const top = vals.length ? (order === 'asc' ? Math.min(...vals) : Math.max(...vals)) : 0
  const fmt = fmtFor(v, v?.goal?.type === 'streak' ? 'streak' : 'reach')
  return ranked.map((r) => {
    const cur = Number(r.current)
    const known = Number.isFinite(cur)
    const fraction = !known ? 0 : order === 'asc' ? (cur > 0 ? top / cur : 1) : top > 0 ? cur / top : 0
    return {
      id: r.id,
      rank: r.rank,
      name: r.you ? 'You' : r.name || 'A member',
      value: known ? fmt(cur) : '',
      fraction,
      you: !!r.you,
      href: r.you || !r.did ? undefined : profilePath(r.did),
    }
  })
}

function Foot({ challenge, tracker, joined, phase, canInvite, onInvite, onJoin, color, size = 'lg', className }) {
  const store = useTrackers()
  const now = useMinute()
  const { running } = useTrackerClock()
  const v = challenge.value || {}
  const over = phase === 'ended'
  let main = null
  if (joined && tracker && !over) {
    const entries = store.entriesByTracker[tracker.uri] || []
    const ctx = { trackers: store.trackers, entriesByTracker: store.entriesByTracker }
    main = mainAction(tracker, entries, running, { ctx, now }).main
  }
  const onMain = () => {
    if (!main) return
    if (main.kind === 'sheet') openLogSheet(tracker.uri)
    else if (main.kind === 'start') startClockWithToast(tracker)
    else if (main.kind === 'stop') stopClockWithToast()
    else if (main.kind === 'milestone') toggleMilestone(tracker, main.milestoneId)
  }
  const join = !joined && joinable(v, now)
  if (!main && !join && !canInvite) return null
  return (
    <div className={[s.foot, className].filter(Boolean).join(' ')} data-label={color}>
      {canInvite && (
        <Button variant="secondary" size={size} onClick={onInvite} full={!main && !join}>
          Invite
        </Button>
      )}
      {main && (
        <Button variant="label" color={color} size={size} full onClick={onMain}>
          {main.label}
        </Button>
      )}
      {join && (
        <Button variant="label" color={color} size={size} full onClick={onJoin}>
          Join
        </Button>
      )}
    </div>
  )
}

function StandingsBlock({ challenge, board, joined, tracker, status, now, color, desk }) {
  const v = challenge.value || {}
  const space = spaceOf(challenge)
  const unit = unitWords(v)
  const rows = boardRows(board.ranked, v)
  let body
  if (board.loading && !rows.length) {
    body = (
      <Loading label="Loading the standings">
        <SkeletonText lines={3} />
      </Loading>
    )
  } else if (rows.length) {
    body = (
      <>
        <Standings rows={rows} color={color} unit={unit || undefined} linkAs={Link} ariaLabel="Standings" />
        <p className={s.note}>{boardNote(v)}</p>
        {board.partial && <p className={s.note}>Some members’ hosts didn’t answer, so someone may be missing.</p>}
      </>
    )
  } else {
    const mine = standingFor({ v, status, entries: tracker ? entriesFor(tracker.uri) : null, now })
    body = (
      <>
        {joined && mine && (
          <div data-label={color}>
            <List label="Your standing" className={s.youList}>
              <ListRow
                title="You"
                leading={<Avatar initials="You" tone="ink" size={32} />}
                value={
                  <>
                    <strong>{mine.strong}</strong> {mine.rest}
                  </>
                }
                className={s.youRow}
                current
              />
            </List>
          </div>
        )}
        <p className={s.note}>
          {space
            ? board.error
              ? 'The group’s standings couldn’t be read just now. They need a connection.'
              : 'Nobody in the group has joined yet.'
            : joined
              ? `Everyone’s standings show here once they’re online. Until then this is your own figure, from ${tracker?.value?.name || 'your tracker'}.`
              : 'Everyone’s standings show here once they’re online.'}
        </p>
      </>
    )
  }
  const note = space ? (
    <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted} className={s.privacy}>
      Only the group’s members can see these standings.
    </PrivacyNote>
  ) : null
  return desk ? (
    <Card title="Standings" pad="lg">
      {body}
      {note}
    </Card>
  ) : (
    <Section title="Standings" className={s.standings}>
      {body}
      {note}
    </Section>
  )
}

function CountedWith({ tracker }) {
  return (
    <Card title="Counted with" pad="list">
      <List label="Counted with">
        <ListRow
          title={tracker.value?.name || 'Your tracker'}
          subtitle={spaceOf(tracker) ? 'A private space' : tracker.value?.visibility === 'public' ? 'Public' : 'Off your profile'}
          leading={<RowIcon color={colorOf(tracker)} icon={<TrackerGlyph tracker={tracker} size={20} />} />}
          href={trackerPath(tracker.uri)}
          linkAs={Link}
        />
      </List>
    </Card>
  )
}

function Page({ challenge }) {
  const titleId = useId()
  const phone = useIsMobile()
  const now = useMinute()
  const navigate = useNavigate()
  const location = useLocation()
  const { session } = useAuth()
  const myDid = session?.did || null
  const { online } = useSync()
  const { participations, trackers } = useTrackers()
  const back = useBack(GROUPS_PATH, 'Groups and challenges')
  const v = challenge.value || {}
  const space = spaceOf(challenge)
  const participation = (participations || []).find((p) => p.value?.challenge === challenge.uri) || null
  const joined = !!participation
  const tracker = participation ? (trackers || []).find((t) => t.uri === participation.value?.tracker) || null : null
  const owner = splitAtUri(challenge.uri)?.did === myDid
  const phase = phaseOf(v, now)
  const color = challengeColor(challenge, colorTrackerFor(challenge, tracker, trackers, spaceOf))
  const status = joined ? challengeSelfProgress(challenge) : null
  const board = useBoard(challenge, { myDid, status, joined })
  const ranked = board.ranked
  const you = ranked.find((r) => r.you)
  const unit = unitWords(v)
  const fmt = fmtFor(v, v.goal?.type === 'streak' ? 'streak' : 'reach')
  const canInvite = space ? owner && online : phase !== 'ended' && (joined || owner)

  const [joinOpen, setJoinOpen] = useState(false)
  const [inviteOpen, setInviteOpen] = useState(false)
  const [confirm, setConfirm] = useState(null) // 'leave' | 'delete'
  const [busy, setBusy] = useState(false)

  // From "Starting soon": open the join sheet once, then forget the request.
  useEffect(() => {
    if (location.state?.join && !joined && joinable(v, now)) {
      setJoinOpen(true)
      navigate(`${location.pathname}${location.search}`, { replace: true, state: { ...location.state, join: false } })
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  // The figure: your rank on a board; else your own reading.
  let value
  let unitText
  let aside
  if (you && ranked.length > 1) {
    value = ordinal(you.rank)
    const cur = Number(you.current)
    const gap = gapWords(ranked, v, fmt, unit)
    aside = (
      <>
        <strong>{Number.isFinite(cur) ? `${fmt(cur)}${unit ? ` ${unit}` : ''}` : ''}</strong>
        {gap && <span>{gap}</span>}
      </>
    )
  } else if (joined) {
    const mine = standingFor({ v, status, entries: tracker ? entriesFor(tracker.uri) : null, now })
    if (mine) {
      value = mine.strong
      unitText = mine.rest || undefined
    }
  }

  const share = () => openBskyCompose(challengeInvitePayload({ challenge, session }))
  const menuItems = [
    ...(joined ? [{ label: 'Leave the challenge', icon: <Icons.leave size={18} />, onSelect: () => setConfirm('leave') }] : []),
    ...(owner ? [{ label: 'Delete the challenge', icon: <Icons.close size={18} />, onSelect: () => setConfirm('delete'), separated: joined }] : []),
  ]

  const doConfirm = async () => {
    if (busy) return
    setBusy(true)
    try {
      if (confirm === 'leave') {
        await leaveChallenge(challenge.uri)
        pushToast(`You left ${v.name || 'the challenge'}. ${tracker?.value?.name || 'Your tracker'} and everything in it stay yours.`)
        setConfirm(null)
      } else if (confirm === 'delete') {
        await deleteChallenge(challenge)
        pushToast(`${v.name || 'The challenge'} is deleted.`)
        setConfirm(null)
        navigate(GROUPS_PATH, { replace: true })
      }
    } finally {
      setBusy(false)
    }
  }

  const backActions = (
    <>
      {!space && (
        <IconButton variant="bare" label="Share this challenge" icon={<Icons.share size={20} />} onClick={share} disabled={!online} />
      )}
      {menuItems.length > 0 && (
        <Menu label={`More: ${joined && owner ? 'leave or delete' : joined ? 'leave' : 'delete'} the challenge`} items={menuItems} />
      )}
    </>
  )

  const foot = (
    <Foot
      challenge={challenge}
      tracker={tracker}
      joined={joined}
      phase={phase}
      canInvite={canInvite}
      onInvite={() => setInviteOpen(true)}
      onJoin={() => setJoinOpen(true)}
      color={color}
      size={phone ? 'lg' : 'md'}
      className={phone ? s.stickyFoot : s.deskFoot}
    />
  )
  // Mirrors Foot's own rule, so the tab bar only steps aside for a real foot.
  const hasFoot = (joined && !!tracker && phase !== 'ended') || (!joined && joinable(v, now)) || canInvite

  return (
    <Screen name="challenge" labelledBy={titleId} className={s.screen} data-tabbar={phone && hasFoot ? 'off' : undefined}>
      <div className={s.page}>
        <SolidHero
          color={color}
          back={back}
          backActions={backActions}
          eyebrow={eyebrowFor({ space: !!space, visibility: v.visibility, count: ranked.length > 1 ? ranked.length : null })}
          eyebrowIcon={space ? <Icons.lock size={14} /> : <Icons.globe size={14} />}
          title={v.name || 'Challenge'}
          titleId={titleId}
          description={ruleSentence(v, now)}
          value={value}
          unit={unitText}
          aside={aside}
          className={s.hero}
        />
        <SolidPanel className={s.panel}>
          {!phone && hasFoot && foot}
          {phone ? (
            <>
              <StandingsBlock challenge={challenge} board={board} joined={joined} tracker={tracker} status={status} now={now} color={color} />
              {foot}
            </>
          ) : (
            <PageColumns>
              <MainColumn>
                <StandingsBlock challenge={challenge} board={board} joined={joined} tracker={tracker} status={status} now={now} color={color} desk />
              </MainColumn>
              {tracker && (
                <Rail label="Counted with">
                  <CountedWith tracker={tracker} />
                </Rail>
              )}
            </PageColumns>
          )}
        </SolidPanel>
      </div>
      <JoinSheet open={joinOpen} onClose={() => setJoinOpen(false)} challenge={challenge} displayName={session?.displayName || undefined} color={color} />
      <InviteSheet open={inviteOpen} onClose={() => setInviteOpen(false)} challenge={challenge} session={session} mine={owner} />
      <ResponsiveSheet
        open={!!confirm}
        onClose={() => setConfirm(null)}
        title={confirm === 'delete' ? `Delete ${v.name || 'this challenge'}?` : `Leave ${v.name || 'this challenge'}?`}
        description={
          confirm === 'delete'
            ? 'It goes for everyone. The trackers people joined with stay theirs.'
            : `You come off the board. ${tracker?.value?.name || 'Your tracker'} and everything in it stay yours.`
        }
        footer={
          <>
            <Button variant="secondary" onClick={() => setConfirm(null)}>
              {confirm === 'delete' ? 'Keep it' : 'Stay in'}
            </Button>
            <Button full onClick={doConfirm} busy={busy} busyLabel={confirm === 'delete' ? 'Deleting' : 'Leaving'}>
              {confirm === 'delete' ? 'Delete' : 'Leave'}
            </Button>
          </>
        }
      />
    </Screen>
  )
}

function State({ title, children, back, loading = false }) {
  const titleId = useId()
  return (
    <Screen name="challenge" labelledBy={titleId}>
      <ScreenHeader back={back} title={loading ? 'Challenge' : title} titleId={titleId} />
      <PageBody className={s.state}>
        {loading ? (
          <Loading label="Loading the challenge">
            <SkeletonText lines={3} />
          </Loading>
        ) : (
          children
        )}
      </PageBody>
    </Screen>
  )
}

export default function Challenge({ uri: given }) {
  const { did, rkey } = useParams()
  const location = useLocation()
  const { online } = useSync()
  const back = useBack(GROUPS_PATH, 'Groups and challenges')
  const uri = given || (did && rkey ? `at://${did}/${TRACKER_COLLECTIONS.challenge}/${rkey}` : null)
  const hint = location.state?.hint?.value || null
  const { challenge, loading, missing } = useChallengeRecord(uri, { initial: hint })
  const { status } = useTrackers()

  if (!uri || (loading && !challenge) || (!challenge && !missing && status !== 'ready')) return <State back={back} loading />
  if (!challenge) {
    return (
      <State back={back} title="Challenge">
        <Empty
          title={online ? 'This challenge is gone' : 'This challenge isn’t on this device yet'}
          action={
            <Button variant="secondary" href={GROUPS_PATH} linkAs={Link}>
              Groups and challenges
            </Button>
          }
        >
          {online ? 'It may have been deleted, or it is in a group you are not in.' : 'It needs a connection to load. It opens once you are back online.'}
        </Empty>
      </State>
    )
  }
  return <Page challenge={challenge} />
}
