import { useState, useEffect } from 'react'
import { Trophy, Trash2, Pencil, LogOut, Share2, Plus, ArrowLeft, MoreHorizontal } from 'lucide-react'
import Sheet from './Sheet.jsx'
import Row, { Group } from './grain/Row.jsx'
import Section from './grain/Section.jsx'
import Btn from './grain/Btn.jsx'
import Badge from './grain/Badge.jsx'
import Banner from './grain/Banner.jsx'
import Glyph from './grain/Glyph.jsx'
import Progress from './grain/Progress.jsx'
import SpecList from './grain/SpecList.jsx'
import EmptyState from './grain/EmptyState.jsx'
import { SkeletonRows } from './grain/Skeleton.jsx'
import CommentBox from './CommentBox.jsx'
import ModerationMenu from './ModerationMenu.jsx'
import { isEmojiGlyph } from '../constants/emojis.js'
import { substrateOf, SUBSTRATE_META } from '../constants/kinds.js'
import { useAuth } from '../hooks/useAuth.js'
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
import { openChallengeCreate, openBskyCompose, openDetail } from '../state/uiStore.js'
import { getRecordFromPds, resolveDidToHandle } from '../utils/didResolver.js'
import { challengeInviteText, challengeCardEmbed } from '../utils/shareText.js'
import { rankDescriptor, challengeLifecycle, LIFECYCLE_LABEL } from '../utils/challenge.js'
import SpaceLeaderboard from './SpaceLeaderboard.jsx'
import { ogImageUrl, shareUrl } from '../utils/og.js'
import { useUserLevel } from '../hooks/useUserLevel.js'
import { levelingFromXp } from '../utils/leveling.js'
import { formatNum } from '../utils/format.js'
import { formatDuration } from '../utils/duration.js'

const clamp01 = (n) => (Number.isFinite(n) ? Math.max(0, Math.min(1, n)) : 0)
const round2 = (n) => Math.round((Number(n) || 0) * 100) / 100

// Returns '' when there's no date — callers drop the clause (filter(Boolean),
// conditional joins) rather than printing an em-dash placeholder.
const fmtDate = (iso) => {
  if (!iso) return ''
  try {
    return new Date(iso).toLocaleDateString(undefined, { month: 'short', day: 'numeric', year: 'numeric' })
  } catch {
    return String(iso).slice(0, 10)
  }
}

const MS_DAY = 86400000
// Anchor date-only strings at local noon so the day math can't slip a day
// across timezones/DST.
const parseDay = (iso) => {
  if (!iso) return null
  const d = new Date(`${String(iso).slice(0, 10)}T12:00:00`)
  return Number.isNaN(d.getTime()) ? null : d
}

// The challenge window in whole days (inclusive). Missing or inverted bounds
// return nulls so callers skip pace math instead of dividing by zero; elapsed
// is clamped to [1, total] so a just-started or long-ended window stays sane.
function challengeWindow(v, now = new Date()) {
  const start = parseDay(v?.startDate)
  const end = parseDay(v?.endDate)
  const startsInDays = start && now < start ? Math.max(0, Math.ceil((start - now) / MS_DAY)) : null
  if (!start || !end || end < start) return { totalDays: null, daysElapsed: null, daysLeft: null, startsInDays }
  const totalDays = Math.max(1, Math.round((end - start) / MS_DAY) + 1)
  const daysElapsed = Math.min(totalDays, Math.max(1, Math.floor((now - start) / MS_DAY) + 1))
  const daysLeft = Math.max(0, Math.round((end - now) / MS_DAY))
  return { totalDays, daysElapsed, daysLeft, startsInDays }
}

// The hero's big reading: "{current} / {target}" when both resolve, the bare
// current otherwise, silence (big: null) when there's nothing to read yet — a
// 2rem em-dash in the accent is the loudest possible placeholder, so the hero
// stays quiet until there is a reading. `fmt` renders the numbers —
// formatDuration for a Time challenge's seconds, formatNum else.
//
// A target of 0 is NOT a target. A goal that carries none (or whose target
// hasn't resolved) used to print "42,750 / 0 ml" — a reading divided by
// nothing, next to a MET badge. When there's no target to climb toward, the
// current reading stands alone.
function heroReading(status, fmt = formatNum) {
  const cur = Number(status?.current)
  const tgt = Number(status?.target)
  if (Number.isFinite(cur) && Number.isFinite(tgt) && tgt > 0)
    return { big: `${fmt(cur)} / ${fmt(tgt)}`, unit: status.unit || '', paired: true }
  if (Number.isFinite(cur)) return { big: fmt(cur), unit: status.unit || '', paired: false }
  return { big: null, unit: '', paired: false }
}

// The derived pace line. Projection only makes sense for cumulative
// climb-to-a-target goals (reach/increase, project milestones); every other
// goal type falls back to the derived status label.
function paceLine(status, lifecycle, win, fmt = formatNum) {
  if (!status || status.indeterminate) return null
  const cur = Number(status.current)
  if (lifecycle === 'ended') return Number.isFinite(cur) ? `Ended, final ${fmt(cur)}` : 'Ended'
  // Before the start there's no elapsed window to project from (the status
  // strip already says "starts in Nd") — a "/day" figure would be fiction.
  if (lifecycle === 'upcoming') return null
  if (status.met) return 'Goal met'
  const tgt = Number(status.target)
  const cumulative = (status.type === 'reach' && status.direction !== 'decrease') || status.type === 'project'
  if (!cumulative || !Number.isFinite(cur) || !Number.isFinite(tgt) || tgt <= 0) return null
  if (!win?.totalDays) return null
  const projection = (cur / Math.max(1, win.daysElapsed)) * win.totalDays
  const perDay = Math.max(0, tgt - cur) / Math.max(1, win.daysLeft)
  const verb = projection >= tgt ? 'stay ahead' : 'hit it'
  return `On pace for ${fmt(round2(projection))} · ${fmt(round2(perDay))}/day to ${verb}`
}

// One invitee: a 2u row resolving the DID to a handle (cached in didResolver),
// with the account's AppView level as a derived accent value when it's known.
function ActorRow({ did }) {
  const [handle, setHandle] = useState('')
  const level = useUserLevel(did)
  useEffect(() => {
    let live = true
    resolveDidToHandle(did).then((h) => live && setHandle(h || ''))
    return () => (live = false)
  }, [did])
  const link = handle
    ? { href: `https://bsky.app/profile/${handle}`, target: '_blank', rel: 'noreferrer' }
    : { units: 2 }
  return (
    <Row
      {...link}
      label={`@${handle || `${did.slice(0, 16)}…`}`}
      value={level && level.xp > 0 ? `Lv ${levelingFromXp(level.xp).level}` : null}
      tone="accent"
    />
  )
}

export default function ChallengeDetailSheet({ open, uri, onClose }) {
  const { session } = useAuth()
  const { challenges, trackers, participations } = useTrackers()
  const local = challenges.find((c) => c.uri === uri) || null

  const [remote, setRemote] = useState(null)
  const [loading, setLoading] = useState(false)
  const [binding, setBinding] = useState(false)
  const [joining, setJoining] = useState(false)
  const [confirmDel, setConfirmDel] = useState(false)
  // 'main' = you-first standing + the field; 'meta' = the full spec behind the
  // header ⋯ (window, template, invitees, leave/delete/report).
  const [view, setView] = useState('main')

  const parts = uri ? uri.split('/') : []
  const ownerDid = parts[2] || null
  const collection = parts[3]
  const rkey = parts[4]

  // Fetch the challenge record publicly if it isn't one of ours (a joined one).
  useEffect(() => {
    setBinding(false)
    setConfirmDel(false)
    setJoining(false)
    setView('main')
    if (!open || !uri || local) {
      setRemote(null)
      return
    }
    setLoading(true)
    getRecordFromPds(ownerDid, collection, rkey)
      .then((r) => setRemote({ uri: r.uri, value: r.value }))
      .catch(() => setRemote(null))
      .finally(() => setLoading(false))
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open, uri])

  const challenge = local || remote
  const v = challenge?.value || null
  const substrate = v?.substrate || 'number'
  const isOwner = !!session?.did && ownerDid === session.did
  const mine = participationForChallenge(uri)
  const joined = !!mine
  const lifecycle = v ? challengeLifecycle(v) : 'active'
  const win = challengeWindow(v)

  // Bind an existing tracker: only the challenge's substrate is compatible.
  const compatible = trackers.filter((t) => !t.value?.archivedAt && substrateOf(t) === substrate)
  const boundTracker = mine ? trackers.find((t) => t.uri === mine.value?.tracker) : null
  const status = joined && challenge ? challengeSelfProgress(challenge) : null
  // A challenge inside a group space is scored from the member repos, not the
  // AppView — see SpaceLeaderboard.
  const challengeSpace = spaceOf(challenge)

  const displayName = session?.displayName || session?.handle
  const myLevel = useUserLevel(session?.did)
  // Cross-user rank comes from the AppView leaderboard (sql/020); there is no
  // live source in this sheet until the consumer deploys, so the rank is
  // omitted from the YOU label rather than faked from self-progress.
  const myRank = null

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
    joinChallenge({ challengeUri: uri, trackerUri: tracker.uri, substrate: substrateOf(tracker), joinedVia: 'bind', displayName })
    setBinding(false)
  }

  // Compose a Bluesky invite: @-mention the allowlisted people + a challenge link
  // card carrying the sharer's referral code.
  const shareInvite = async () => {
    const dids = v?.allowlist || []
    const mentions = (await Promise.all(dids.map(async (d) => ({ did: d, handle: (await resolveDidToHandle(d)) || '' })))).filter((m) => m.handle)
    const og = { kind: 'challenge', title: v?.name || 'Challenge', subtitle: v?.description || rankDescriptor(v), handle: session?.handle }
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

  // ---- the YOU readings (defensive: no goal / no entries → a quiet 0% bar) ----
  // Time challenges read in seconds (goals.js resolves the series to summed
  // seconds/day, unit '') → format as durations. Streak counts and the cap-0
  // "days clean" limit variant (unit 'days') stay plain numbers.
  const fmtValue =
    substrate === 'time' && status && !status.unit && (status.type === 'reach' || status.type === 'limit')
      ? formatDuration
      : formatNum // a paired reading never compacts: "1,250 / 2,000", not "1.3k / 2k"
  const reading = status ? heroReading(status, fmtValue) : null
  const pct = status ? clamp01(status.progress ?? 0) * 100 : 0
  const pace = status ? paceLine(status, lifecycle, win, fmtValue) : null

  const substrateLabel = SUBSTRATE_META[substrate]?.label || 'Tracker'

  // The header strip was a four-clause run-on that wrapped to two lines at
  // 390px and three at 320px ("Most ml · open to anyone · Jul 1, 2026 – Aug 1,
  // 2026 · 4d left"). Who may join is a setting, and it already reads as
  // `invited` in the Spec list — the strip keeps what changes: the window and
  // the time left.
  // A missing bound drops out of the join instead of printing "— – Aug 1".
  const windowText = v ? [fmtDate(v.startDate), fmtDate(v.endDate)].filter(Boolean).join(' – ') : ''
  const statusBits = []
  if (v) {
    if (windowText) statusBits.push(windowText)
    if (lifecycle === 'upcoming' && win.startsInDays != null) statusBits.push(`starts in ${win.startsInDays}d`)
    else if (lifecycle === 'active' && win.daysLeft != null) statusBits.push(`${win.daysLeft}d left`)
  }

  // An ENDED challenge cannot be joined. `lifecycle` was computed and shown in
  // the badge but never consulted, so a window that closed yesterday still
  // offered "JOIN THE CHALLENGE", "Or bind an existing tracker" and a sticky
  // "+ Join with a new tracker".
  const ended = lifecycle === 'ended'
  const canJoin = !joined && !ended

  // Back / ⋯ ride in the sheet head beside the close button.
  const headerActions = v ? (
    view === 'meta' ? (
      <Btn variant="quiet" iconOnly icon={<ArrowLeft size={18} />} ariaLabel="Back to challenge" onClick={() => setView('main')} />
    ) : (
      <Btn variant="quiet" iconOnly icon={<MoreHorizontal size={18} />} ariaLabel="Challenge details & settings" onClick={() => setView('meta')} />
    )
  ) : null

  // ---- the bordered action strip (the only always-visible action) ----
  // Joined → route to the bound tracker's own logging; not joined → the
  // clone-first join. The meta view keeps the strip clear.
  let footer = null
  if (v && view === 'main') {
    const invite = session?.did ? (
      <Btn size="lg" icon={<Share2 size={16} />} onClick={shareInvite}>
        Invite
      </Btn>
    ) : null
    if (ended) {
      // The window has closed: there is nothing to join, nothing to log and
      // nobody left to invite. Grain's footer holds THE primary action, so when
      // there isn't one it holds nothing — the standing above is the result and
      // ⋯ still reaches the spec. (`invite` is deliberately unused here.)
      footer = null
    } else if (!joined) {
      footer = (
        <div className="g-inline">
          <Btn variant="primary" size="lg" className="g-grow" icon={<Plus size={18} />} onClick={doClone} disabled={joining}>
            {joining ? 'Joining…' : isOwner ? 'Join with a new tracker' : 'Get the tracker & join'}
          </Btn>
          {invite}
        </div>
      )
    } else {
      footer = (
        <div className="g-inline">
          {boundTracker && (
            <Btn variant="primary" size="lg" className="g-grow" icon={<Plus size={18} />} onClick={() => openDetail(boundTracker.uri)}>
              Log progress
            </Btn>
          )}
          {invite}
        </div>
      )
    }
  }

  const specItems = v
    ? [
        { key: 'status', label: 'status', value: LIFECYCLE_LABEL[lifecycle] },
        ...(windowText ? [{ key: 'window', label: 'window', value: windowText }] : []),
        { key: 'ranking', label: 'ranking', value: rankDescriptor(v) },
        { key: 'substrate', label: 'substrate', value: substrateLabel },
        { key: 'template', label: 'template', value: v.template?.unit ? `${substrateLabel} · ${v.template.unit}` : substrateLabel },
        { key: 'goal', label: 'goal', value: v.goal?.type || 'none' },
        { key: 'invited', label: 'invited', value: v.allowlist?.length ? `${v.allowlist.length} people` : 'Open to anyone' },
        { key: 'joined', label: 'joined', value: joined ? (mine?.value?.joinedVia === 'bind' ? 'bound tracker' : 'cloned tracker') : 'not joined' },
      ]
    : []

  return (
    <Sheet
      open={open}
      onClose={onClose}
      // The subject is the title on both views — "Details" was a noun that lost
      // the challenge's name from the one full-width line on the screen. The
      // `.g-trunc` span is needed because `.g-sheet-title` is `display: flex`,
      // which stops `text-overflow` reaching a bare string (see UserProfileSheet).
      title={<span className="g-trunc">{v?.name || 'Challenge'}</span>}
      headerActions={headerActions}
      footer={footer}
      scrollResetKey={view}
    >
      {!v ? (
        loading ? (
          <SkeletonRows rows={4} />
        ) : (
          <EmptyState label="Challenge">Couldn’t load this challenge.</EmptyState>
        )
      ) : view === 'meta' ? (
        <>
          {v.description && <p className="g-lede g-mt-4">{v.description}</p>}

          <Section label="Spec">
            <SpecList items={specItems} />
          </Section>

          {session?.did && (
            <div className="g-mt-4">
              <Btn icon={<Share2 size={16} />} onClick={shareInvite}>
                {v.allowlist?.length ? 'Invite them on Bluesky' : 'Share invite on Bluesky'}
              </Btn>
            </div>
          )}

          {v.allowlist?.length > 0 && (
            <Section label="Invited">
              <Group>
                {v.allowlist.map((did) => (
                  <ActorRow key={did} did={did} />
                ))}
              </Group>
            </Section>
          )}

          {/* Edit → Leave → Delete. The block used to LEAD with destruction:
              "Leave challenge" first, widest and in `--neg`, flanking the only
              neutral control with a second red button. Leaving is reversible —
              you can rejoin — so it is an ordinary control, and `--neg` is left
              to the one action that isn't. */}
          {(joined || (isOwner && local) || !isOwner) && (
            <Section label="Actions">
              <div className="g-inline">
                {isOwner && local && (
                  <Btn icon={<Pencil size={16} />} onClick={() => openChallengeCreate(uri)}>
                    Edit
                  </Btn>
                )}
                {joined && (
                  <Btn icon={<LogOut size={16} />} onClick={() => leaveChallenge(uri)}>
                    Leave challenge
                  </Btn>
                )}
                {isOwner && local && (
                  <>
                    {!confirmDel ? (
                      <Btn variant="danger" icon={<Trash2 size={16} />} onClick={() => setConfirmDel(true)}>
                        Delete
                      </Btn>
                    ) : (
                      <Btn
                        variant="danger"
                        onClick={async () => {
                          await deleteChallenge(local)
                          onClose()
                        }}
                      >
                        Confirm delete
                      </Btn>
                    )}
                  </>
                )}
                {!isOwner && (
                  <ModerationMenu
                    target={{ type: 'challenge', uri, did: ownerDid, collection: 'to.atpota.tracker.challenge', label: 'this challenge' }}
                    label="Report or block"
                  />
                )}
              </div>
            </Section>
          )}
        </>
      ) : (
        <>
          <div className="g-inline g-mt-4">
            <Glyph icon={isEmojiGlyph(v.icon) ? v.icon : <Trophy size={13} />} size={20} />
            <Badge>{LIFECYCLE_LABEL[lifecycle]}</Badge>
            <span className="g-lede">{[rankDescriptor(v), ...statusBits].join(' · ')}</span>
          </div>

          {/* The pitch stays on the main view — someone deciding whether to join
              shouldn't have to find it behind ⋯. */}
          {v.description && <p className="g-lede g-mt-3">{v.description}</p>}

          {/* ---- YOU: your own standing, the one accented block ---- */}
          {joined && status ? (
            <Section
              aria-label="Your standing"
              label={myRank != null ? `You · rank ${myRank}` : 'You'}
            >
              {/* THE HERO. This number is what the whole sheet exists to say, and
                  it used to be an ordinary right-aligned `.g-v` on a 2u row, the
                  same weight as "Bound tracker" underneath it. 4u, like every
                  tracker detail screen's readout. */}
              {/* No g-u--top: the sec-head's rule above already opens the block
                  — a second border here doubled the hairline. */}
              <div className="g-u4">
                <div className="g-row">
                  <span className="g-k g-k--stack g-grow g-trunc">
                    {/* `paceLine` and `status.label` BOTH read "Goal met" once
                        it is, so a met goal printed the phrase on the line and
                        again underneath it. When it's met the badge and the
                        line say so; the sub only carries pace while there is
                        still ground to cover. */}
                    <b className="g-trunc">{status.met ? 'Goal met' : 'Your standing'}</b>
                    {!status.met &&
                      (reading.big == null ? (
                        <span className="g-sub g-trunc">Log to take your first reading</span>
                      ) : (
                        (pace || status.label) && <span className="g-sub g-trunc">{pace || status.label}</span>
                      ))}
                  </span>
                  {/* Accent: a standing is derived, never stored. No reading
                      yet → the hero stays silent and the sub speaks the verb. */}
                  {reading.big != null && (
                    <span className="g-hero-num g-ac">
                      {reading.big}
                      {reading.unit ? <span className="g-k"> {reading.unit}</span> : null}
                    </span>
                  )}
                </div>
              </div>
              <Group top={false}>
                {/* The percentage is only shown when it agrees with the derived
                    status. A met goal over a 0% bar (no target resolved) is the
                    screen arguing with itself, and "Goal met" was already
                    printed on the row above and on the section badge. */}
                {(reading.paired || pct > 0) && !(status.met && pct <= 0) && (
                  <Progress label="Progress" value={pct} max={100} />
                )}
                {boundTracker && (
                  <Row
                    onPress={() => openDetail(boundTracker.uri)}
                    icon={<Glyph icon={boundTracker.value?.icon} size={20} />}
                    label={boundTracker.value?.name || 'Untitled'}
                    sub="Bound tracker"
                    chevron
                  />
                )}
              </Group>
              {boundTracker && boundTracker.value?.visibility !== 'public' && (
                <Banner className="g-mt-3">
                  Make this tracker public so your entries are scored on the leaderboard.
                </Banner>
              )}
            </Section>
          ) : canJoin ? (
            <Section aria-label="Join the challenge" label="Join the challenge">
              <p className="g-lede">
                Joining clones the challenge template into a fresh public tracker carrying its goal, so everyone
                competes on an identical metric.
              </p>
              {/* A fact never wears a dead control's clothes: with nothing to
                  bind there is no button, just the fact in the quiet voice. The
                  button stands on its own ("instead" points at the footer's
                  primary without an orphaned "Or"), and expanding REPLACES it
                  with the tracker run — Back on the head row collapses it. */}
              {compatible.length === 0 ? (
                <p className="g-lede g-mt-3">
                  No {substrateLabel.toLowerCase()} tracker to bind yet — joining creates one for you.
                </p>
              ) : !binding ? (
                <div className="g-mt-3">
                  <Btn onClick={() => setBinding(true)}>Bind an existing tracker instead</Btn>
                </div>
              ) : (
                <>
                  <div className="g-sec-head g-mt-4">
                    <span className="g-label">Bind an existing {substrateLabel.toLowerCase()} tracker</span>
                    <Btn variant="quiet" size="sm" onClick={() => setBinding(false)}>
                      Back
                    </Btn>
                  </div>
                  <Group>
                    {compatible.map((t) => (
                      <Row
                        key={t.uri}
                        onPress={() => doBind(t)}
                        icon={<Glyph icon={t.value?.icon} size={20} />}
                        label={t.value?.name || 'Untitled'}
                        value={t.value?.visibility !== 'public' ? 'make public to score' : null}
                        tone="quiet"
                        chevron
                      />
                    ))}
                  </Group>
                </>
              )}
            </Section>
          ) : ended && !joined ? (
            <Section aria-label="Challenge ended">
              <p className="g-lede">This one’s finished — the window closed on {fmtDate(v.endDate)}.</p>
            </Section>
          ) : null}

          {/* ---- THE FIELD: the leaderboard, dark until the consumer deploys ----
              No section-head label: `rankDescriptor` was printed there as "MOST
              ML" while the header strip 300px above already said "Most ml", and
              the challenge row on the list behind said it a third time. */}
          <Section aria-label="Leaderboard" label="The field">
            {/* A one-row board of yourself, printing the number the hero above
                already printed, is not a leaderboard — it's the same reading
                twice in 400px. The row appears when there is a field to stand
                in (a rank from the AppView); until then the section carries its
                explanation and nothing else. */}
            {joined && status && myRank != null && (
              <Group>
                <Progress
                  aria-label="Your standing in the field"
                  label={
                    <>
                      {myRank} · {displayName || 'You'}
                      {myLevel && myLevel.xp > 0 ? ` · Lv ${levelingFromXp(myLevel.xp).level}` : ''}
                    </>
                  }
                  value={pct}
                  max={100}
                  format={() => reading.big}
                />
              </Group>
            )}
            {/* A challenge held in a group space has a REAL board today. It
                doesn't wait on the consumer, because permissioned repos never
                reach the firehose: there is nothing for an AppView to index, so
                the field is assembled from the member repos directly. Public
                challenges still wait for sql/020 + the consumer. */}
            {challengeSpace ? (
              <SpaceLeaderboard challenge={challenge} />
            ) : (
              /* SUM-scorable substrates ride the goal-driven leaderboard SQL:
                 number + list (sql/020) and time (sql/022 — entry value = whole
                 seconds, so SUM ranks correctly). dataset/project stay on
                 on-device self-progress until a later migration. */
              <p className="g-lede g-mt-3">
                {substrate === 'number' || substrate === 'time' || substrate === 'list'
                  ? 'Everyone else’s standing isn’t switched on yet. Keep your tracker public and you’ll appear here when it is.'
                  : 'Side-by-side standings for this kind of tracker aren’t built yet — for now everyone follows their own progress above.'}
              </p>
            )}
          </Section>

          <div className="g-mt-4">
            <Btn variant="quiet" size="sm" className="g-spec-link" onClick={() => setView('meta')}>
              Full spec
            </Btn>
          </div>

          {/* A section break, not 27px: the Full spec link sat close enough to
              the COMMENTS head to read as part of it. */}
          <Section aria-label="Comments">
            <CommentBox subjectUri={uri} subjectDid={ownerDid} subjectCollection="to.atpota.tracker.challenge" />
          </Section>
        </>
      )}
    </Sheet>
  )
}
