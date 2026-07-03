import { useState, useEffect } from 'react'
import { Trophy, Trash2, Pencil, LogOut, Users, Calendar, Share2, Check, Sparkles } from 'lucide-react'
import Sheet from './Sheet.jsx'
import TrackerGlyph from './TrackerGlyph.jsx'
import CommentBox from './CommentBox.jsx'
import ModerationMenu from './ModerationMenu.jsx'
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
import { openChallengeCreate, openBskyCompose } from '../state/uiStore.js'
import { getRecordFromPds, resolveDidToHandle } from '../utils/didResolver.js'
import { challengeInviteText, challengeCardEmbed } from '../utils/shareText.js'
import { rankDescriptor, challengeLifecycle, LIFECYCLE_LABEL } from '../utils/challenge.js'
import { ogImageUrl, shareUrl } from '../utils/og.js'
import { useUserLevel } from '../hooks/useUserLevel.js'
import { levelingFromXp } from '../utils/leveling.js'

const clamp01 = (n) => (Number.isFinite(n) ? Math.max(0, Math.min(1, n)) : 0)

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
  const { challenges, trackers, participations } = useTrackers()
  const local = challenges.find((c) => c.uri === uri) || null

  const [remote, setRemote] = useState(null)
  const [loading, setLoading] = useState(false)
  const [binding, setBinding] = useState(false)
  const [joining, setJoining] = useState(false)
  const [confirmDel, setConfirmDel] = useState(false)

  const parts = uri ? uri.split('/') : []
  const ownerDid = parts[2] || null
  const collection = parts[3]
  const rkey = parts[4]

  // Fetch the challenge record publicly if it isn't one of ours (a joined one).
  useEffect(() => {
    setBinding(false)
    setConfirmDel(false)
    setJoining(false)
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

  // Bind an existing tracker: only the challenge's substrate is compatible.
  const compatible = trackers.filter((t) => !t.value?.archivedAt && substrateOf(t) === substrate)
  const boundTracker = mine ? trackers.find((t) => t.uri === mine.value?.tracker) : null
  const status = joined && challenge ? challengeSelfProgress(challenge) : null

  const displayName = session?.displayName || session?.handle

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

  let footer = null
  if (v) {
    if (!joined) {
      footer = (
        <button className="btn btn-primary btn-lg grow" onClick={doClone} disabled={joining}>
          <Sparkles size={18} /> {joining ? 'Joining…' : isOwner ? 'Join with a new tracker' : 'Get the tracker & join'}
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
        <div className="stack gap-16" style={substrateStyle(substrate)}>
          <div className="detail-hero">
            <div className="tcard-icon">
              {isEmojiGlyph(v.icon) ? <span className="glyph-emoji" style={{ fontSize: 22 }}>{v.icon}</span> : <Trophy size={20} />}
            </div>
            <div className="grow">
              <div className="tcard-kind">
                {SUBSTRATE_META[substrate]?.label || 'Challenge'} · {rankDescriptor(v)}
                <span className={`ch-life ch-life-${lifecycle}`}>{LIFECYCLE_LABEL[lifecycle]}</span>
              </div>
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
              <span>{rankDescriptor(v)}</span>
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

          {/* Join alternatives — bind an existing compatible tracker */}
          {!joined && (
            <div className="stack gap-8">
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
            </div>
          )}

          {joined && boundTracker && status && (
            <div className="card stack" style={{ gap: 8 }}>
              <div className="small strong secondary">Your progress</div>
              <div className="row" style={{ gap: 10 }}>
                <span className="folder-pick-glyph">
                  <TrackerGlyph icon={boundTracker.value?.icon} substrate={substrateOf(boundTracker)} size={16} />
                </span>
                <span className="grow truncate">{boundTracker.value?.name}</span>
                {status.met && (
                  <span className="feed-val success">
                    <Check size={12} strokeWidth={3} /> Met
                  </span>
                )}
              </div>
              {status.progress != null && (
                <div className="progress">
                  <div className="progress-bar" style={{ width: `${Math.round(clamp01(status.progress) * 100)}%` }} />
                </div>
              )}
              {status.label && <div className="tiny secondary">{status.label}</div>}
              {boundTracker.value?.visibility !== 'public' && (
                <div className="tiny warn-text">Make this tracker public so your entries are scored on the leaderboard.</div>
              )}
            </div>
          )}

          <div className="card stack" style={{ gap: 6 }}>
            <div className="row" style={{ gap: 8 }}>
              <Trophy size={15} className="muted" />
              <div className="small strong secondary">Leaderboard · {rankDescriptor(v)}</div>
            </div>
            <p className="tiny muted">
              {substrate === 'number' || substrate === 'list'
                ? 'Standings are computed by the AppView from participants’ public entries — they appear here once the consumer/AppView is deployed. Keep your bound tracker public so your entries count.'
                : 'Cross-user standings for this substrate are on the roadmap; for now everyone tracks their own progress above.'}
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
