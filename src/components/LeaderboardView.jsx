import { useState, useEffect } from 'react'
import { Link } from 'react-router-dom'
import { Trophy, RefreshCw, ArrowLeft } from 'lucide-react'
import { useAuth } from '../hooks/useAuth.js'
import { loadLeaderboard } from '../services/levelingService.js'
import { getProfiles } from '../services/bskyService.js'
import { supabase } from '../services/supabase.js'
import { levelingFromXp, BADGES_BY_ID } from '../utils/leveling.js'
import { formatCompact } from '../utils/format.js'
import { Avatar } from './FeedActivityCard.jsx'
import LevelBadge from './LevelBadge.jsx'
import Crossfade from './Crossfade.jsx'
import { LeaderboardSkeleton } from './Skeletons.jsx'

const MEDAL = ['🥇', '🥈', '🥉']

// Global leaderboard: top accounts by XP, read from the AppView. Degrades to a
// "coming online" notice when Supabase isn't configured or the consumer isn't
// deployed yet (the levels view is empty), like the Feed tab.
export default function LeaderboardView() {
  const { session } = useAuth()
  const myDid = session?.did
  const [rows, setRows] = useState([])
  const [profiles, setProfiles] = useState(new Map())
  const [loading, setLoading] = useState(true)

  const refresh = async () => {
    setLoading(true)
    try {
      const list = await loadLeaderboard({ limit: 50 })
      setRows(list)
      const profs = await getProfiles(list.map((r) => r.did))
      setProfiles(profs)
    } finally {
      setLoading(false)
    }
  }

  useEffect(() => {
    refresh()
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  const configured = !!supabase

  let body
  let bodyKey
  if (!configured) {
    bodyKey = 'dark'
    body = (
      <div className="empty fade-in">
        <div className="empty-icon">
          <Trophy size={24} />
        </div>
        <h3 style={{ color: 'var(--color-text)' }}>Leaderboard is coming online</h3>
        <p className="muted" style={{ marginTop: 6 }}>
          The AppView ranks accounts from everyone’s public activity. It lights up once deployed; your own level already
          shows on your profile.
        </p>
      </div>
    )
  } else if (loading && rows.length === 0) {
    bodyKey = 'load'
    body = <LeaderboardSkeleton />
  } else if (rows.length === 0) {
    bodyKey = 'empty'
    body = (
      <div className="empty fade-in">
        <div className="empty-icon">
          <Trophy size={24} />
        </div>
        <h3 style={{ color: 'var(--color-text)' }}>No ranked accounts yet</h3>
        <p className="muted" style={{ marginTop: 6 }}>Log activity to earn XP and climb the board.</p>
      </div>
    )
  } else {
    bodyKey = 'rows'
    body = (
      <div className="leaderboard">
        {rows.map((r, i) => {
          const p = profiles.get(r.did) || {}
          const name = p.displayName || p.handle || r.handle || `${r.did.slice(0, 16)}…`
          const level = levelingFromXp(r.xp).level
          const flair = r.equippedBadge ? BADGES_BY_ID[r.equippedBadge]?.icon : undefined
          const mine = r.did === myDid
          return (
            <div className={`lb-row${mine ? ' me' : ''}`} key={r.did}>
              <div className="lb-rank tnum">{MEDAL[i] || i + 1}</div>
              <Avatar src={p.avatar} name={name} size={36} />
              <div className="grow" style={{ minWidth: 0 }}>
                <div className="lb-name truncate">
                  {name} {mine && <span className="tiny muted">· you</span>}
                </div>
                {p.handle && <div className="tiny muted truncate">@{p.handle}</div>}
              </div>
              <LevelBadge level={level} flair={flair} />
              <div className="lb-xp tnum">{formatCompact(r.xp)}<span className="tiny muted"> XP</span></div>
            </div>
          )
        })}
      </div>
    )
  }

  return (
    <div>
      <div className="page-title">
        <div className="row" style={{ gap: 8 }}>
          <Link to="/profile" className="btn btn-icon btn-ghost" aria-label="Back to profile">
            <ArrowLeft size={18} />
          </Link>
          <h1>Leaderboard</h1>
        </div>
        <button className="btn btn-icon btn-ghost" onClick={refresh} title="Refresh" aria-label="Refresh leaderboard">
          <RefreshCw size={18} className={loading ? 'spin' : ''} />
        </button>
      </div>
      <Crossfade id={bodyKey}>{body}</Crossfade>
    </div>
  )
}
