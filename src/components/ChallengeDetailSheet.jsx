import { useState, useEffect } from 'react'
import {
  Trophy,
  Trash2,
  Pencil,
  LogOut,
  Users,
  Calendar,
  Share2,
  Check,
  Plus,
  ArrowLeft,
  MoreHorizontal,
} from 'lucide-react'
import Sheet from './Sheet.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import CommentBox from './CommentBox.jsx'
import ModerationMenu from './ModerationMenu.jsx'
import TickRuler from './instruments/TickRuler.jsx'
import { isEmojiGlyph } from '../constants/emojis.js'
import { substrateOf, substrateStyle, SUBSTRATE_META } from '../constants/kinds.js'
import { useAuth } from '../hooks/useAuth.js'
import {
  useTrackers,
  joinChallenge,
  joinChallengeByClone,
  leaveChallenge,
  deleteChallenge,
  participationForChallenge,
  challengeSelfProgress,
} from '../state/trackerStore.js'
import { openChallengeCreate, openBskyCompose, openDetail } from '../state/uiStore.js'
import { getRecordFromPds, resolveDidToHandle } from '../utils/didResolver.js'
import { challengeInviteText, challengeCardEmbed } from '../utils/shareText.js'
import { rankDescriptor, challengeLifecycle, LIFECYCLE_LABEL } from '../utils/challenge.js'
import { ogImageUrl, shareUrl } from '../utils/og.js'
import { useUserLevel } from '../hooks/useUserLevel.js'
import { levelingFromXp } from '../utils/leveling.js'
import { formatNum, formatCompact } from '../utils/format.js'
import { formatDuration } from '../utils/duration.js'

const clamp01 = (n) => (Number.isFinite(n) ? Math.max(0, Math.min(1, n)) : 0)
const round2 = (n) => Math.round((Number(n) || 0) * 100) / 100

const fmtDate = (iso) => {
  if (!iso) return '—'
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
// current otherwise, an em-dash when there's nothing to read yet. `fmt` renders
// the numbers — formatDuration for a Time challenge's seconds, formatNum else.
function heroReading(status, fmt = formatNum) {
  const cur = Number(status?.current)
  const tgt = Number(status?.target)
  if (Number.isFinite(cur) && status?.target != null && Number.isFinite(tgt))
    return { big: `${fmt(cur)} / ${fmt(tgt)}`, unit: status.unit || '' }
  if (Number.isFinite(cur)) return { big: fmt(cur), unit: status.unit || '' }
  return { big: '—', unit: '' }
}

// Derived mono pace line. Projection only makes sense for cumulative
// climb-to-a-target goals (reach/increase, project milestones); every other
// goal type falls back to the derived status label. CSS uppercases the string.
function paceLine(status, lifecycle, win, fmt = formatNum) {
  if (!status || status.indeterminate) return null
  const cur = Number(status.current)
  if (lifecycle === 'ended') return Number.isFinite(cur) ? `Ended, final ${fmt(cur)}` : 'Ended'
  // Before the start there's no elapsed window to project from (the status
  // area already says "starts in Nd") — a "/day" figure would be fiction.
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

// Resolve a DID to a handle chip (cached in didResolver), with the account's
// AppView level appended when available (undeployed → just the handle).
function ActorChip({ did }) {
  const [handle, setHandle] = useState('')
  const level = useUserLevel(did)
  useEffect(() => {
    let live = true
    resolveDidToHandle(did).then((h) => live && setHandle(h || ''))
    return () => (live = false)
  }, [did])
  return (
    <a className="chip" href={handle ? `https://bsky.app/profile/${handle}` : undefined} target="_blank" rel="noreferrer">
      @{handle || `${did.slice(0, 16)}…`}
      {level && level.xp > 0 && <span className="chip-lv">Lv {levelingFromXp(level.xp).level}</span>}
    </a>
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
  // 'main' = you-first hero + the field; 'meta' = the collapsed detail view
  // behind the header ⋯ (rules, template, invitees, leave/delete) — the same
  // local-view pattern the tracker detail sheet uses.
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

  // ---- hero gauge inputs (defensive: no goal / no entries → quiet 0% bar) ----
  // Time challenges read in seconds (goals.js resolves the series to summed
  // seconds/day, unit '') → format as durations. Streak counts and the cap-0
  // "days clean" limit variant (unit 'days') stay plain numbers.
  const fmtValue =
    substrate === 'time' && status && !status.unit && (status.type === 'reach' || status.type === 'limit')
      ? formatDuration
      : formatCompact // compact so a paired reading ("12k / 100k") fits the YOU hero + field rows
  const reading = status ? heroReading(status, fmtValue) : null
  const pct = status ? clamp01(status.progress ?? 0) * 100 : 0
  const notch = status && status.progress != null ? 100 : null
  const pace = status ? paceLine(status, lifecycle, win, fmtValue) : null

  // ---- compressed one-row header: back/⋯ ride beside the Sheet's close ----
  const invitedLine = v?.allowlist?.length ? `${v.allowlist.length} invited` : 'open to anyone'
  const header = v ? (
    <div className="detail-head" style={substrateStyle(substrate)}>
      {view === 'meta' && (
        <button className="btn btn-icon btn-ghost" onClick={() => setView('main')} aria-label="Back to challenge">
          <ArrowLeft size={18} />
        </button>
      )}
      <div className="tcard-icon">
        {isEmojiGlyph(v.icon) ? <span className="glyph-emoji" style={{ fontSize: 22 }}>{v.icon}</span> : <Trophy size={20} />}
      </div>
      <div className="grow detail-head-text">
        <div className="detail-head-name">{v.name || 'Challenge'}</div>
        <div className="detail-head-kind">
          <span className="detail-head-cfg">{view === 'meta' ? 'Details' : `${rankDescriptor(v)} · ${invitedLine}`}</span>
        </div>
      </div>
      {view === 'main' && (
        <button className="btn btn-icon btn-ghost" onClick={() => setView('meta')} aria-label="Challenge details & settings">
          <MoreHorizontal size={18} />
        </button>
      )}
    </div>
  ) : null

  // ---- thumb-first sticky action bar (the only always-visible action) ----
  // Joined → the gold action routes to the bound tracker's own logging (its
  // detail sheet carries the entry bar); not joined → the clone-first join.
  // The meta view keeps the footer clear, like the tracker detail sheet.
  let footer = null
  if (v && view === 'main') {
    const invite = session?.did ? (
      <button className="btn btn-ghost btn-lg" onClick={shareInvite}>
        <Share2 size={16} /> Invite
      </button>
    ) : null
    if (!joined) {
      footer = (
        <>
          <button className="btn btn-primary btn-lg grow" onClick={doClone} disabled={joining}>
            <Plus size={18} /> {joining ? 'Joining…' : isOwner ? 'Join with a new tracker' : 'Get the tracker & join'}
          </button>
          {invite}
        </>
      )
    } else {
      footer = (
        <>
          {boundTracker && (
            <button className="btn btn-primary btn-lg grow" onClick={() => openDetail(boundTracker.uri)}>
              <Plus size={18} /> Log progress
            </button>
          )}
          {invite}
        </>
      )
    }
  }

  // Mono status readout near the top: lifecycle + window + days-left.
  const statusBits = []
  if (v) {
    if (v.startDate || v.endDate) statusBits.push(`${fmtDate(v.startDate)} – ${fmtDate(v.endDate)}`)
    if (lifecycle === 'upcoming' && win.startsInDays != null) statusBits.push(`starts in ${win.startsInDays}d`)
    else if (lifecycle === 'active' && win.daysLeft != null) statusBits.push(`${win.daysLeft}d left`)
  }

  return (
    <Sheet open={open} onClose={onClose} title={v?.name || 'Challenge'} header={header} footer={footer}>
      {!v ? (
        <div className="empty">
          <p className="muted">{loading ? 'Loading challenge…' : 'Couldn’t load this challenge.'}</p>
        </div>
      ) : view === 'meta' ? (
        <div className="stack gap-16" style={substrateStyle(substrate)}>
          {v.description && <div className="small secondary">{v.description}</div>}

          <div className="ch-meta">
            <div className="ch-meta-item">
              <Calendar size={15} className="muted" />
              <span>{fmtDate(v.startDate)} – {fmtDate(v.endDate)}</span>
            </div>
            <div className="ch-meta-item">
              <Trophy size={15} className="muted" />
              <span>{rankDescriptor(v)}</span>
            </div>
            <div className="ch-meta-item">
              <Users size={15} className="muted" />
              <span>{v.allowlist?.length ? `${v.allowlist.length} invited` : 'Open to anyone'}</span>
            </div>
            {/* template = the cloneable metric everyone competes on */}
            <div className="ch-meta-item">
              <span className="muted" style={{ width: 15, textAlign: 'center' }}>≡</span>
              <span>
                {SUBSTRATE_META[substrate]?.label || 'Tracker'} template
                {v.template?.unit ? ` · ${v.template.unit}` : ''}
              </span>
            </div>
          </div>

          {session?.did && (
            <button className="btn" onClick={shareInvite}>
              <Share2 size={16} /> {v.allowlist?.length ? 'Invite them on Bluesky' : 'Share invite on Bluesky'}
            </button>
          )}

          {v.allowlist?.length > 0 && (
            <div className="field">
              <label>Invited</label>
              <div className="row wrap" style={{ gap: 6 }}>
                {v.allowlist.map((did) => (
                  <ActorChip key={did} did={did} />
                ))}
              </div>
            </div>
          )}

          {joined && (
            <button className="btn danger-text" onClick={() => leaveChallenge(uri)}>
              <LogOut size={16} /> Leave challenge
            </button>
          )}

          {isOwner && local && (
            <div className="row rule-top" style={{ gap: 8 }}>
              <button className="btn" onClick={() => openChallengeCreate(uri)}>
                <Pencil size={16} /> Edit
              </button>
              {!confirmDel ? (
                <button className="btn danger-text" style={{ marginLeft: 'auto' }} onClick={() => setConfirmDel(true)}>
                  <Trash2 size={16} /> Delete
                </button>
              ) : (
                <button
                  className="btn btn-danger"
                  style={{ marginLeft: 'auto' }}
                  onClick={async () => {
                    await deleteChallenge(local)
                    onClose()
                  }}
                >
                  Confirm delete
                </button>
              )}
            </div>
          )}

          {!isOwner && (
            <div className="row rule-top" style={{ gap: 8, alignItems: 'center' }}>
              <span className="tiny muted grow">Something wrong with this challenge?</span>
              <ModerationMenu
                target={{ type: 'challenge', uri, did: ownerDid, collection: 'to.atpota.tracker.challenge', label: 'this challenge' }}
                label="Report or block"
              />
            </div>
          )}
        </div>
      ) : (
        <div className="stack gap-16" style={substrateStyle(substrate)}>
          <div className="ch-status">
            <span className={`ch-life ch-life-${lifecycle}`}>{LIFECYCLE_LABEL[lifecycle]}</span>
            {statusBits.map((b) => (
              <span key={b}>{b}</span>
            ))}
          </div>

          {/* The pitch stays visible on the main view — a viewer deciding
              whether to join shouldn't have to find it behind ⋯. */}
          {v.description && <p className="small secondary clamp-2">{v.description}</p>}

          {/* ---- YOU: the hero instrument (or the join panel when not in) ---- */}
          {joined && boundTracker && status ? (
            <section className="ch-you" aria-label="Your standing">
              <div className="ch-you-label">You{myRank != null ? `, rank ${myRank}` : ''}</div>
              <div className="ch-you-reading-row">
                <span className="ch-you-reading tnum">{reading.big}</span>
                {reading.unit && <span className="ch-you-unit">{reading.unit}</span>}
                {status.met && (
                  <span className="feed-val success">
                    <Check size={12} strokeWidth={3} /> Met
                  </span>
                )}
              </div>
              <TickRuler percent={pct} target={notch} />
              {(pace || status.label) && <div className="ch-pace">{pace || status.label}</div>}
              <div className="row ch-you-tracker">
                <span className="folder-pick-glyph">
                  <TrackerGlyph icon={boundTracker.value?.icon} substrate={substrateOf(boundTracker)} size={16} />
                </span>
                <span className="grow truncate">{boundTracker.value?.name}</span>
              </div>
              {boundTracker.value?.visibility !== 'public' && (
                <div className="tiny warn-text">Make this tracker public so your entries are scored on the leaderboard.</div>
              )}
            </section>
          ) : joined && status ? (
            /* participation exists but the bound tracker is gone — still show the derivation */
            <section className="ch-you" aria-label="Your standing">
              <div className="ch-you-label">You</div>
              <div className="ch-you-reading-row">
                <span className="ch-you-reading tnum">{reading.big}</span>
                {reading.unit && <span className="ch-you-unit">{reading.unit}</span>}
              </div>
              <TickRuler percent={pct} target={notch} />
              {(pace || status.label) && <div className="ch-pace">{pace || status.label}</div>}
            </section>
          ) : !joined ? (
            <section className="ch-you ch-join" aria-label="Join the challenge">
              <div className="ch-you-label">Join the challenge</div>
              <p className="small secondary" style={{ margin: 0 }}>
                Joining clones the challenge template into a fresh public tracker carrying its goal, so everyone
                competes on an identical metric.
              </p>
              {!binding ? (
                <button className="btn btn-ghost" onClick={() => setBinding(true)} disabled={compatible.length === 0}>
                  {compatible.length === 0
                    ? `No ${SUBSTRATE_META[substrate]?.label.toLowerCase() || ''} tracker to bind`
                    : 'Or bind an existing tracker'}
                </button>
              ) : (
                <div className="field">
                  <label>Bind an existing {SUBSTRATE_META[substrate]?.label.toLowerCase()} tracker</label>
                  <div className="folder-picklist">
                    {compatible.map((t) => (
                      <button key={t.uri} type="button" className="folder-pick" onClick={() => doBind(t)}>
                        <span className="folder-pick-glyph">
                          <TrackerGlyph icon={t.value?.icon} substrate={substrateOf(t)} size={16} />
                        </span>
                        <span className="grow truncate">{t.value?.name || 'Untitled'}</span>
                        {t.value?.visibility !== 'public' && <span className="tiny warn-text">make public to score</span>}
                      </button>
                    ))}
                  </div>
                </div>
              )}
            </section>
          ) : null}

          {/* ---- THE FIELD: compressed leaderboard (dark until the consumer) ---- */}
          <section className="ch-field" aria-label="Leaderboard">
            <div className="ch-field-label">
              <Trophy size={13} className="muted" /> The field · {rankDescriptor(v)}
            </div>
            {joined && status && (
              <div className="ch-frow me">
                <span className="ch-frow-rank">{myRank ?? '—'}</span>
                <span className="folder-pick-glyph">
                  {boundTracker ? (
                    <TrackerGlyph icon={boundTracker.value?.icon} substrate={substrateOf(boundTracker)} size={14} />
                  ) : (
                    <Trophy size={14} />
                  )}
                </span>
                <span className="ch-frow-name truncate">{displayName || 'You'}</span>
                {myLevel && myLevel.xp > 0 && <span className="chip-lv">Lv {levelingFromXp(myLevel.xp).level}</span>}
                <span className="ch-frow-bar" aria-hidden="true">
                  <i style={{ width: `${pct}%` }} />
                </span>
                <span className="ch-frow-reading">{reading.big}</span>
              </div>
            )}
            {/* SUM-scorable substrates ride the goal-driven leaderboard SQL:
                number + list (sql/020) and time (sql/022 — entry value = whole
                seconds, so SUM ranks correctly). dataset/project stay on
                on-device self-progress until a later migration. */}
            <p className="tiny muted">
              {substrate === 'number' || substrate === 'time' || substrate === 'list'
                ? 'Standings are computed by the AppView from participants’ public entries; they appear here once the consumer/AppView is deployed. Keep your bound tracker public so your entries count.'
                : 'Cross-user standings for this substrate are on the roadmap; for now everyone tracks their own progress above.'}
            </p>
          </section>

          <CommentBox subjectUri={uri} subjectDid={ownerDid} subjectCollection="to.atpota.tracker.challenge" />
        </div>
      )}
    </Sheet>
  )
}
