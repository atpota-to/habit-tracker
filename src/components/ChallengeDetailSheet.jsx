import { useState, useEffect } from 'react'
import { useParams } from 'react-router-dom'
import PageFrame from './PageFrame.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Empty from './mt/Empty.jsx'
import { SkeletonLines } from './mt/Skeleton.jsx'
import { goalLine } from './mt/spec.js'
import LeagueStanding from './LeagueStanding.jsx'
import SpaceLeaderboard from './SpaceLeaderboard.jsx'
import CommentBox from './CommentBox.jsx'
import ModerationMenu from './ModerationMenu.jsx'
import { isEmojiGlyph } from '../constants/emojis.js'
import { substrateOf, SUBSTRATE_META } from '../constants/kinds.js'
import { SPACE_COPY } from '../constants/spaces.js'
import { useAuth } from '../hooks/useAuth.js'
import { useClosePage } from '../hooks/useClosePage.js'
import { useRecordUri } from '../hooks/useRecordUri.js'
import {
  useTrackers,
  joinChallenge,
  joinChallengeByClone,
  leaveChallenge,
  deleteChallenge,
  participationForChallenge,
  challengeSelfProgress,
  spaceOf,
} from '../state/trackerStore.js'
import { useSpaces, loadSpaceLabel } from '../state/spaceStore.js'
import { sameRepo, shortSpaceLabel } from '../utils/spaceUri.js'
import { openChallengeCreate, openBskyCompose, openDetail, openUserProfile, openSpaceMembers } from '../state/uiStore.js'
import { getRecordFromPds, resolveDidToHandle } from '../utils/didResolver.js'
import { challengeInviteText, challengeCardEmbed } from '../utils/shareText.js'
import { rankDescriptor, challengeLifecycle, LIFECYCLE_LABEL } from '../utils/challenge.js'
import { ogImageUrl, shareUrl } from '../utils/og.js'
import { useUserLevel } from '../hooks/useUserLevel.js'
import { levelingFromXp } from '../utils/leveling.js'
import {
  challengeWindow,
  clamp01,
  fmtDate,
  heroReading,
  paceLine,
  readingText,
  valueFormatter,
  windowText,
} from '../utils/leaguesView.js'

// ─────────────────────────────────────────────────────────────────────────────
// A LEAGUE — docs/multitrack.md §G "Leagues", §H.
//
// The league's own page, at its record permalink (uiStore.openChallengeDetail
// navigates there and RecordView mounts this with the `uri`). One scrolling
// page, no hidden second view: the head (name, goal line), your own standing
// as a flat ink line, the field, the people invited, the spec, the notes, and
// the moderation words. Rule 5 — every setting is reachable and only
// destruction hides. The bar reads "‹ Leagues · <NAME>"; the one thing to do
// next — join, log a run, invite — sits in the dock's action row.
//
// Behaviour is unchanged: an ended league cannot be joined, joining clones the
// template first (binding an existing track is the fallback, filtered to the
// same substrate), deleting takes two presses, and the cross-user board stays
// dark until the consumer deploys.
// ─────────────────────────────────────────────────────────────────────────────

/** One invited account: the handle, and its AppView level when known. */
function ActorRow({ did }) {
  const [handle, setHandle] = useState('')
  const level = useUserLevel(did)
  useEffect(() => {
    let live = true
    resolveDidToHandle(did).then((h) => live && setHandle(h || ''))
    return () => {
      live = false
    }
  }, [did])
  const who = handle ? `@${handle}` : `${did.slice(0, 16)}…`
  return (
    <Row
      onClick={() => openUserProfile(did, handle ? { handle } : null)}
      ariaLabel={`Open ${who}`}
      k="Invited"
      v={who}
      t={level && level.xp > 0 ? `Level ${levelingFromXp(level.xp).level}` : '›'}
    />
  )
}

export default function ChallengeDetailSheet({ uri: uriProp = null }) {
  // The league's at-uri: from RecordView, which mounts this page for a league
  // permalink, else read off the route itself.
  const routeUri = useRecordUri()
  const { rkey: routeRkey } = useParams()
  const uri = uriProp || routeUri || null
  // A handle in a shared link resolves to a DID first; until it has there is
  // no uri to read, and nothing is missing yet.
  const resolving = !uri && !!routeRkey
  const close = useClosePage('/challenges')
  const { session } = useAuth()
  const { challenges, trackers } = useTrackers()
  const local = (uri && challenges.find((c) => c.uri === uri)) || null
  const hasLocal = !!local

  const [remote, setRemote] = useState(null)
  const [loading, setLoading] = useState(false)
  const [binding, setBinding] = useState(false)
  const [joining, setJoining] = useState(false)
  const [confirmDel, setConfirmDel] = useState(false)

  const parts = uri ? uri.split('/') : []
  const ownerDid = parts[2] || null
  const collection = parts[3]
  const rkey = parts[4]

  // Read the record publicly when it isn't one of ours (a joined league).
  useEffect(() => {
    if (!uri || hasLocal) {
      setRemote(null)
      return undefined
    }
    let alive = true
    setLoading(true)
    getRecordFromPds(ownerDid, collection, rkey)
      .then((r) => alive && setRemote(r ? { uri: r.uri, value: r.value } : null))
      .catch(() => alive && setRemote(null))
      .finally(() => alive && setLoading(false))
    return () => {
      alive = false
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [uri, hasLocal])

  const challenge = local || remote
  const v = challenge?.value || null
  const substrate = v?.substrate || 'number'
  const isOwner = !!session?.did && ownerDid === session.did
  const mine = participationForChallenge(uri)
  const joined = !!mine
  const lifecycle = v ? challengeLifecycle(v) : 'active'
  const ended = lifecycle === 'ended'
  const canJoin = !joined && !ended
  const win = challengeWindow(v)

  // A league held in a group space is scored from the member repos, not the
  // AppView — see SpaceLeaderboard. Null for every public league.
  const challengeSpace = spaceOf(challenge)
  const { labelsBySpace } = useSpaces()
  useEffect(() => {
    if (challengeSpace) loadSpaceLabel(challengeSpace)
  }, [challengeSpace])
  const spaceName = challengeSpace ? labelsBySpace[challengeSpace] || shortSpaceLabel(challengeSpace) : ''

  // Bind an existing track: only the league's own substrate is compatible, and
  // only a track in the SAME repo. A participant record stores the track's
  // at:// URI, so a public league binding a space track would publish the
  // space and the fact that the track is in it (docs/SPACES.md, the leak rule).
  const compatible = trackers.filter(
    (t) => !t.value?.archivedAt && substrateOf(t) === substrate && sameRepo({ space: challengeSpace }, { space: spaceOf(t) }),
  )
  const boundTracker = mine ? trackers.find((t) => t.uri === mine.value?.tracker) : null
  const status = joined && challenge ? challengeSelfProgress(challenge) : null

  const displayName = session?.displayName || session?.handle
  const substrateLabel = SUBSTRATE_META[substrate]?.label || 'Track'
  const scale = Number(v?.template?.scale) || 0

  const doClone = async () => {
    if (joining) return
    setJoining(true)
    try {
      await joinChallengeByClone(challenge, displayName)
    } finally {
      setJoining(false)
    }
  }
  const doBind = (tracker) => {
    joinChallenge({
      challengeUri: uri,
      trackerUri: tracker.uri,
      substrate: substrateOf(tracker),
      joinedVia: 'bind',
      displayName,
    })
    setBinding(false)
  }

  // Compose a Bluesky invite: the allowlisted people @-mentioned plus a league
  // link card carrying the sharer's referral code.
  const shareInvite = async () => {
    const dids = v?.allowlist || []
    const mentions = (
      await Promise.all(dids.map(async (d) => ({ did: d, handle: (await resolveDidToHandle(d)) || '' })))
    ).filter((m) => m.handle)
    const og = {
      kind: 'challenge',
      title: v?.name || 'Challenge',
      subtitle: v?.description || rankDescriptor(v),
      handle: session?.handle,
    }
    const link = shareUrl({ ...og, ref: session?.handle || session?.did, to: '/challenges' })
    openBskyCompose({
      kind: 'challenge',
      message: challengeInviteText({ challengeName: v?.name, unit: v?.template?.unit, goalType: v?.goal?.type }),
      mentions,
      embed: challengeCardEmbed({ link, challengeName: v?.name, description: v?.description }),
      link,
      ogImageUrl: ogImageUrl(og),
    })
  }

  /* ---- the readings (no goal / no entries → the figure stays silent) ------ */

  const fmt = valueFormatter(substrate, status)
  const reading = status ? heroReading(status, fmt) : null
  const pct = status ? Math.round(clamp01(status.progress ?? 0) * 100) : 0
  const pace = status ? paceLine(status, lifecycle, win, fmt) : null
  const standingText = status ? readingText(status, fmt) : ''

  const when =
    lifecycle === 'upcoming' && win.startsInDays != null
      ? `starts in ${win.startsInDays}d`
      : lifecycle === 'active' && win.daysLeft != null
        ? `${win.daysLeft}d left`
        : null
  const canSharePublicly = !!session?.did && !challengeSpace
  const moreRows = !!((canSharePublicly && ended) || (isOwner && local) || joined)
  const goalText = v ? [rankDescriptor(v), v.goal?.type ? goalLine(v.goal, scale, v.substrate) : null].filter(Boolean).join(' · ') : ''

  /* ---- the foot: the one thing to do next -------------------------------- */

  let foot = null
  if (v && !ended) {
    // A league inside a group is invited to through the group itself: a public
    // post would name a door nobody outside the space can open, and announce
    // the group to everyone who can't.
    const invite = !session?.did ? (
      <span />
    ) : challengeSpace ? (
      <Btn variant="text" onClick={() => openSpaceMembers(challengeSpace)}>
        Add people to the group
      </Btn>
    ) : (
      <Btn variant="text" onClick={shareInvite}>
        Invite on Bluesky
      </Btn>
    )
    foot = joined ? (
      <>
        {invite}
        {boundTracker ? <Btn onClick={() => openDetail(boundTracker.uri)}>Log a run</Btn> : <span />}
      </>
    ) : (
      <>
        {invite}
        <Btn onClick={doClone} disabled={joining}>
          {joining ? 'Joining…' : isOwner ? 'Join with a new track' : 'Join'}
        </Btn>
      </>
    )
  }

  return (
    <PageFrame title={v?.name || 'League'} back="Leagues" onClose={close} foot={foot} align="top">
      {!v ? (
        loading || resolving ? (
          <SkeletonLines n={4} />
        ) : (
          <Empty
            title="No record"
            copy="This league’s record couldn’t be read from its repository — it may have been deleted, or its server may be unreachable."
          />
        )
      ) : (
        <>
          <div className="mt-league-title">
            <h3 className="mt-h">
              {isEmojiGlyph(v.icon) ? (
                <span className="mt-league-icon" aria-hidden="true">
                  {v.icon}{' '}
                </span>
              ) : null}
              {v.name || 'League'}
            </h3>
            <p className="mt-league-goal mt-meta mt-dim">
              {[goalText, windowText(v), when].filter(Boolean).join(' · ')}
            </p>
            {v.description ? <p className="mt-copy mt-league-desc">{v.description}</p> : null}
          </div>

          {/* ---- your own standing: one flat ink line ------------------------ */}
          {joined && status ? (
            <Section label="Your standing" note={status.met ? 'goal met' : null}>
              <div className="mt-league-you">
                {reading.big != null ? (
                  <span className="mt-fig">
                    {reading.big}
                    {reading.unit ? <span className="mt-m mt-dim"> {reading.unit}</span> : null}
                  </span>
                ) : (
                  <span className="mt-m mt-dim">Log to take your first reading</span>
                )}
                {pace || status.label ? <span className="mt-meta mt-dim">{pace || status.label}</span> : null}
              </div>
              <div
                className="mt-league-bar"
                role="progressbar"
                aria-valuenow={pct}
                aria-valuemin={0}
                aria-valuemax={100}
                aria-valuetext={standingText || `${pct}%`}
                aria-label="Your progress in this league"
              >
                <span className="mt-league-bar-fill" style={{ width: `${pct}%` }} />
              </div>
              {boundTracker ? (
                <Group>
                  <Row
                    onClick={() => openDetail(boundTracker.uri)}
                    k="Your track"
                    v={boundTracker.value?.name || 'Untitled'}
                    swatch={boundTracker.value?.color}
                    t="Log a run"
                    note={
                      challengeSpace
                        ? /* A track in the group is read straight from your
                             permissioned repo, so nothing has to be public for
                             it to score. */
                          null
                        : boundTracker.value?.visibility !== 'public'
                          ? 'Make this track public so your marks are scored on the board. Every record is public on the network either way; unlisted only keeps it off the feed and your profile.'
                          : null
                    }
                  />
                </Group>
              ) : null}
            </Section>
          ) : null}

          {/* ---- the field ----------------------------------------------------
              A league held in a group space has a REAL board today: it doesn't
              wait on the consumer, because permissioned repos never reach the
              firehose — there is nothing for an AppView to index, so the field
              is read from the member repos directly. Public leagues still wait
              for sql/020 + the consumer. */}
          <Section label="The field" note={challengeSpace ? 'members only' : null}>
            {/* Your line in the table. The pace sentence belongs to the
                standing above it — printing it twice in 400px would be the
                screen repeating itself. */}
            {joined && status && !challengeSpace ? (
              <Group>
                <LeagueStanding you name={displayName || 'You'} total={standingText} />
              </Group>
            ) : null}
            {challengeSpace ? (
              /* Your own ranked line is one of the board's rows, so the
                 one-line stand-in is handed over as its fallback rather than
                 printed above it. */
              <SpaceLeaderboard
                challenge={challenge}
                selfLine={
                  joined && status ? <LeagueStanding you name={displayName || 'You'} total={standingText} /> : null
                }
              />
            ) : (
              /* SUM-scorable substrates ride the goal-driven leaderboard SQL:
                 number + list (sql/020) and time (sql/022 — entry value = whole
                 seconds, so SUM ranks correctly). dataset/project stay on
                 on-device self-progress until a later migration. */
              <p className="mt-league-dark mt-meta mt-dim">
                {substrate === 'number' || substrate === 'time' || substrate === 'list'
                  ? 'Everyone else’s standing isn’t switched on yet. Keep your track public and you’ll appear here when it is.'
                  : 'Side-by-side standings for this kind of track aren’t built yet — for now everyone reads their own progress above.'}
              </p>
            )}
          </Section>

          {/* ---- joining ------------------------------------------------------ */}
          {canJoin ? (
            <Section label="Join">
              <p className="mt-copy">
                {challengeSpace
                  ? 'Joining clones the league’s template into a fresh track inside the group, carrying its goal, so everyone competes on an identical metric. Only members of the group can read it.'
                  : 'Joining clones the league’s template into a fresh public track carrying its goal, so everyone competes on an identical metric.'}
              </p>
              {compatible.length === 0 ? (
                <p className="mt-note">
                  {challengeSpace
                    ? `No ${substrateLabel.toLowerCase()} track in this group yet — joining makes one for you. A track on the public network can’t be bound to a league in a group: the link would name the group.`
                    : `No ${substrateLabel.toLowerCase()} track to bind yet — joining makes one for you.`}
                </p>
              ) : !binding ? (
                <div className="mt-league-acts">
                  <Btn variant="text" onClick={() => setBinding(true)}>
                    Bind an existing track instead
                  </Btn>
                </div>
              ) : (
                <>
                  <Group>
                    {compatible.map((t) => (
                      <Row
                        key={t.uri}
                        onClick={() => doBind(t)}
                        k={SUBSTRATE_META[substrateOf(t)]?.label || 'Track'}
                        v={t.value?.name || 'Untitled'}
                        swatch={t.value?.color}
                        t={!challengeSpace && t.value?.visibility !== 'public' ? 'make public to score' : 'Bind'}
                      />
                    ))}
                  </Group>
                  <div className="mt-league-acts">
                    <Btn variant="text" onClick={() => setBinding(false)}>
                      Keep the clone instead
                    </Btn>
                  </div>
                </>
              )}
            </Section>
          ) : null}

          {ended && !joined ? (
            <Section label="Closed">
              <p className="mt-copy">This one’s finished — the window closed on {fmtDate(v.endDate, true)}.</p>
            </Section>
          ) : null}

          {/* ---- who was invited ---------------------------------------------- */}
          {/* On a PUBLIC league the allowlist is the invitation and nothing
              more — anyone may write a participant record. Inside a group the
              read perimeter is the membership the space authority enforces, so
              the note says which of the two the reader is looking at. */}
          {v.allowlist?.length > 0 ? (
            <Section
              label="Invited"
              note={challengeSpace ? 'the group decides who can read it' : `${v.allowlist.length} people`}
            >
              <Group>
                {v.allowlist.map((did) => (
                  <ActorRow key={did} did={did} />
                ))}
              </Group>
            </Section>
          ) : null}

          {/* ---- the spec ------------------------------------------------------ */}
          <Section label="Spec">
            <Group>
              <Row k="Status" v={LIFECYCLE_LABEL[lifecycle]} />
              {windowText(v, true) ? <Row k="Window" v={windowText(v, true)} /> : null}
              <Row k="Ranking" v={rankDescriptor(v)} />
              <Row k="Substrate" v={substrateLabel} />
              <Row k="Template" v={v.template?.unit ? `${substrateLabel} · ${v.template.unit}` : substrateLabel} />
              <Row k="Goal" v={v.goal?.type ? goalLine(v.goal, scale, v.substrate) : 'none'} />
              {/* For a group league the Members row below IS the answer, and
                  an advisory allowlist beside it would read as a second,
                  contradicting gate. */}
              {challengeSpace ? null : (
                <Row k="Invited" v={v.allowlist?.length ? `${v.allowlist.length} people` : 'Open to anyone'} />
              )}
              <Row
                k="Joined"
                v={joined ? (mine?.value?.joinedVia === 'bind' ? 'bound track' : 'cloned track') : 'not joined'}
              />
              {/* A league in a group space is not on the network at all, so
                  the honest visibility sentence would be false about it: the
                  destination replaces the listing row rather than sitting
                  beside it saying the opposite thing. */}
              {challengeSpace ? (
                <>
                  <Row k="Saved in" v={spaceName || SPACE_COPY.groupLabel} note={SPACE_COPY.notEncrypted} />
                  <Row
                    onClick={() => openSpaceMembers(challengeSpace)}
                    k="Members"
                    v="Who can read this league"
                    t="›"
                  />
                </>
              ) : (
                <Row
                  k="Visibility"
                  v={v.visibility === 'unlisted' ? 'Unlisted' : 'Public'}
                  note="Every record is public on the network either way. Unlisted only keeps this league out of discovery."
                />
              )}
            </Group>
          </Section>

          {/* ---- the notes ----------------------------------------------------- */}
          <Section label="Notes">
            <CommentBox subjectUri={uri} subjectDid={ownerDid} subjectCollection="to.atpota.tracker.challenge" />
          </Section>

          {/* ---- more: edit, leave, delete, report ------------------------------ */}
          {/* Nothing here is unconditional — a stranger's open league has no
              row at all — and an empty Group would draw its ink line over
              nothing. */}
          <Section label="More">
            {moreRows ? (
              <Group>
                {/* While the league is open the action row carries the invite
                    word; once it has closed that row is empty, so sharing it
                    lives here instead of nowhere. */}
                {canSharePublicly && ended ? (
                  <Row onClick={shareInvite} k="Share" v="Post this league to Bluesky" t="›" />
              ) : null}
              {isOwner && local ? (
                <Row onClick={() => openChallengeCreate(uri)} k="Edit" v="Name, dates, goal, invitees" t="›" />
              ) : null}
              {joined ? (
                <Row
                  onClick={() => leaveChallenge(uri)}
                  k="Leave the league"
                  v="Keeps your track, drops your standing"
                />
              ) : null}
              {isOwner && local ? (
                <Row
                  onClick={async () => {
                    if (!confirmDel) {
                      setConfirmDel(true)
                      return
                    }
                    await deleteChallenge(local)
                    // The record is gone, and so is this page: back to Leagues.
                    close()
                  }}
                  k="Delete"
                  v={confirmDel ? 'Press again to delete the league' : 'The league record — your track stays'}
                  t={<span className="mt-neg">{confirmDel ? 'Confirm' : 'Delete'}</span>}
                />
              ) : null}
              </Group>
            ) : null}
            {!isOwner ? (
              <div className="mt-league-acts">
                <ModerationMenu
                  target={{
                    type: 'challenge',
                    uri,
                    did: ownerDid,
                    collection: 'to.atpota.tracker.challenge',
                    label: 'this league',
                  }}
                  label="Report or block"
                />
              </div>
            ) : null}
          </Section>
        </>
      )}
    </PageFrame>
  )
}
