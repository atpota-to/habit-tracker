import { useState, useEffect } from 'react'
import { Trophy, Trash2, Pencil, LogOut, Users, Calendar, Share2 } from 'lucide-react'
import Sheet from './Sheet.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import CommentBox from './CommentBox.jsx'
import ModerationMenu from './ModerationMenu.jsx'
import { isEmojiGlyph } from '../constants/emojis.js'
import { isChallengeEligible, substrateOf } from '../constants/kinds.js'
import { useAuth } from '../hooks/useAuth.js'
import {
  useTrackers,
  joinChallenge,
  leaveChallenge,
  deleteChallenge,
  participationForChallenge,
} from '../state/trackerStore.js'
import { openChallengeCreate, openBskyCompose } from '../state/uiStore.js'
import { getRecordFromPds, resolveDidToHandle } from '../utils/didResolver.js'
import { challengeInviteText, challengeCardEmbed } from '../utils/shareText.js'
import { ogImageUrl, shareUrl } from '../utils/og.js'
import { useUserLevel } from '../hooks/useUserLevel.js'
import { levelingFromXp } from '../utils/leveling.js'
import { fromStored } from '../utils/scale.js'
import { formatNum } from '../utils/format.js'

const RULE_LABEL = {
  mostTotal: 'Most total',
  mostDaysLogged: 'Most days logged',
  longestStreak: 'Longest streak',
  firstToTarget: 'First to target',
}

const fmtDate = (iso) => {
  if (!iso) return '—'
  try {
    return new Date(iso).toLocaleDateString(undefined, { month: 'short', day: 'numeric', year: 'numeric' })
  } catch {
    return String(iso).slice(0, 10)
  }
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
  const { challenges, trackers, entriesByTracker, participations } = useTrackers()
  const local = challenges.find((c) => c.uri === uri) || null

  const [remote, setRemote] = useState(null)
  const [loading, setLoading] = useState(false)
  const [picking, setPicking] = useState(false)
  const [confirmDel, setConfirmDel] = useState(false)

  const parts = uri ? uri.split('/') : []
  const ownerDid = parts[2] || null
  const collection = parts[3]
  const rkey = parts[4]

  // Fetch the challenge record publicly if it isn't one of ours (a joined one).
  useEffect(() => {
    setPicking(false)
    setConfirmDel(false)
    if (!open || !uri || local) {
      setRemote(null)
      return
    }
    setLoading(true)
    getRecordFromPds(ownerDid, collection, rkey)
      .then((r) => setRemote({ uri: r.uri, value: r.value }))
      .catch(() => setRemote(null))
      .finally(() => setLoading(false))
    // Keyed on open/uri only: a background resync replaces the challenges array
    // (new `local` ref) and must not reset picking/confirm mid-interaction.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open, uri])

  const challenge = local || remote
  const v = challenge?.value || null
  const isOwner = !!session?.did && ownerDid === session.did
  const mine = participationForChallenge(uri)
  const joined = !!mine
  const scale = v?.metric?.scale || 0

  // Challenges score numeric per-day entries, so only Number-substrate trackers
  // can bind (v1) — list (free-text pages) and project (milestones) are never
  // eligible. List/Dataset challenge binding is deferred (R7).
  const eligible = trackers.filter(
    (t) => !t.value?.archivedAt && isChallengeEligible(t),
  )
  const boundTracker = mine ? trackers.find((t) => t.uri === mine.value?.tracker) : null

  const doJoin = (tracker) => {
    joinChallenge({
      challengeUri: uri,
      trackerUri: tracker.uri,
      trackerKind: substrateOf(tracker),
      displayName: session?.displayName || session?.handle,
    })
    setPicking(false)
  }

  // Compose a Bluesky invite: @-mention the allowlisted people (so they're
  // notified even if they're not on the app yet) + a link card that carries the
  // sharer's referral code and deep-links to this challenge.
  const shareInvite = async () => {
    const dids = v?.allowlist || []
    const mentions = (
      await Promise.all(dids.map(async (d) => ({ did: d, handle: (await resolveDidToHandle(d)) || '' })))
    ).filter((m) => m.handle)
    const og = { kind: 'challenge', title: v?.name || 'Challenge', subtitle: v?.description || `Compete on ${v?.metric?.unit || 'progress'}`, handle: session?.handle }
    const link = shareUrl({ ...og, ref: session?.handle || session?.did, to: '/challenges' })
    openBskyCompose({
      kind: 'challenge',
      message: challengeInviteText({ challengeName: v?.name, unit: v?.metric?.unit, rule: v?.rule }),
      mentions,
      embed: challengeCardEmbed({ link, challengeName: v?.name, description: v?.description }),
      link,
      ogImageUrl: ogImageUrl(og),
    })
  }

  // A local, self-only progress readout for the bound tracker within the window.
  const myProgress = (() => {
    if (!boundTracker) return null
    const list = entriesByTracker[boundTracker.uri] || []
    const start = v?.startDate ? String(v.startDate).slice(0, 10) : '0000'
    const end = v?.endDate ? String(v.endDate).slice(0, 10) : '9999'
    const within = list.filter((e) => e.value?.date >= start && e.value?.date <= end)
    const total = within.reduce((s, e) => s + (e.value?.value || 0), 0)
    return { total: fromStored(total, scale), days: new Set(within.map((e) => e.value?.date)).size }
  })()

  let footer = null
  if (v) {
    if (isOwner && !joined) {
      footer = (
        <button className="btn btn-primary btn-lg grow" onClick={() => setPicking((p) => !p)}>
          Join your own challenge
        </button>
      )
    } else if (!joined) {
      footer = (
        <button className="btn btn-primary btn-lg grow" onClick={() => setPicking((p) => !p)} disabled={eligible.length === 0}>
          {eligible.length === 0 ? 'Create a number tracker to join' : 'Join challenge'}
        </button>
      )
    } else {
      footer = (
        <button className="btn btn-lg grow danger-text" onClick={() => leaveChallenge(uri)}>
          <LogOut size={18} /> Leave challenge
        </button>
      )
    }
  }

  return (
    <Sheet open={open} onClose={onClose} title={v?.name || 'Challenge'} footer={footer}>
      {!v ? (
        <div className="empty">
          <p className="muted">{loading ? 'Loading challenge…' : 'Couldn’t load this challenge.'}</p>
        </div>
      ) : (
        <div className="stack gap-16">
          <div className="detail-hero" style={{ '--k': 'var(--kind-target)', '--k-soft': 'var(--kind-target-soft)' }}>
            <div className="tcard-icon">
              {isEmojiGlyph(v.icon) ? <span className="glyph-emoji" style={{ fontSize: 22 }}>{v.icon}</span> : <Trophy size={20} />}
            </div>
            <div className="grow">
              <div className="tcard-kind">Challenge · {RULE_LABEL[v.rule] || 'shared'}</div>
              {v.description && <div className="small secondary">{v.description}</div>}
            </div>
            <ModerationMenu
              target={{ type: 'challenge', uri, did: ownerDid, collection: 'to.atpota.tracker.challenge', label: 'this challenge' }}
            />
          </div>

          <div className="ch-meta">
            <div className="ch-meta-item">
              <Calendar size={15} className="muted" />
              <span>{fmtDate(v.startDate)} – {fmtDate(v.endDate)}</span>
            </div>
            <div className="ch-meta-item">
              <Trophy size={15} className="muted" />
              <span>
                {RULE_LABEL[v.rule] || 'Most total'} · {v.metric?.unit || 'units'}
                {v.rule === 'firstToTarget' && v.targetValue != null ? ` (target ${formatNum(fromStored(v.targetValue, scale))})` : ''}
              </span>
            </div>
            <div className="ch-meta-item">
              <Users size={15} className="muted" />
              <span>{v.allowlist?.length ? `${v.allowlist.length} invited` : 'Open to anyone'}</span>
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

          {/* Tracker picker to bind on join */}
          {picking && (
            <div className="field">
              <label>Pick a tracker to compete with</label>
              <div className="folder-picklist">
                {eligible.map((t) => (
                  <button key={t.uri} type="button" className="folder-pick" onClick={() => doJoin(t)}>
                    <span className="folder-pick-glyph">
                      <TrackerGlyph icon={t.value?.icon} substrate={substrateOf(t)} size={16} />
                    </span>
                    <span className="grow truncate">{t.value?.name || 'Untitled'}</span>
                  </button>
                ))}
              </div>
            </div>
          )}

          {joined && boundTracker && (
            <div className="card stack" style={{ gap: 8 }}>
              <div className="small strong secondary">Your progress</div>
              <div className="row" style={{ gap: 10 }}>
                <span className="folder-pick-glyph">
                  <TrackerGlyph icon={boundTracker.value?.icon} substrate={substrateOf(boundTracker)} size={16} />
                </span>
                <span className="grow truncate">{boundTracker.value?.name}</span>
                <span className="tnum strong">
                  {v.rule === 'mostDaysLogged' ? `${myProgress?.days || 0} days` : `${formatNum(myProgress?.total || 0)} ${v.metric?.unit || ''}`}
                </span>
              </div>
            </div>
          )}

          <div className="card stack" style={{ gap: 6 }}>
            <div className="row" style={{ gap: 8 }}>
              <Trophy size={15} className="muted" />
              <div className="small strong secondary">Leaderboard</div>
            </div>
            <p className="tiny muted">
              Standings are computed by the AppView from participants' public entries. They appear here once the AppView/consumer is
              deployed. Make sure your bound tracker is <strong>public</strong> so your entries count.
            </p>
          </div>

          <CommentBox subjectUri={uri} subjectDid={ownerDid} subjectCollection="to.atpota.tracker.challenge" />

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
        </div>
      )}
    </Sheet>
  )
}
