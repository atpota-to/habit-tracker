import { useState, useEffect } from 'react'
import { RefreshCw, ArrowLeft } from 'lucide-react'
import PageHead from './grain/PageHead.jsx'
import Row, { List } from './grain/Row.jsx'
import Btn from './grain/Btn.jsx'
import Avatar from './grain/Avatar.jsx'
import EmptyState from './grain/EmptyState.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { loadLeaderboard } from '../services/levelingService.js'
import { getProfiles } from '../services/bskyService.js'
import { supabase } from '../services/supabase.js'
import { levelingFromXp, BADGES_BY_ID } from '../utils/leveling.js'
import { formatCompact } from '../utils/format.js'
import LevelBadge from './LevelBadge.jsx'
import Crossfade from './Crossfade.jsx'
import { LeaderboardSkeleton } from './Skeletons.jsx'

// Global leaderboard: top accounts by XP, read from the AppView. Degrades to a
// "coming online" notice when Supabase isn't configured or the consumer isn't
// deployed yet (the levels view is empty), like the Feed tab.
//
// GRAIN: a page head, then one 2-unit row per account — rank, square avatar,
// name, level, XP. No medals-as-décor beyond the position itself, no cards.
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
      <EmptyState label="Leaderboard is coming online">
        The AppView ranks accounts from everyone’s public activity. It lights up once deployed; your own level already
        shows on your profile.
      </EmptyState>
    )
  } else if (loading && rows.length === 0) {
    bodyKey = 'load'
    body = <LeaderboardSkeleton />
  } else if (rows.length === 0) {
    bodyKey = 'empty'
    body = <EmptyState label="No ranked accounts yet">Log activity to earn XP and climb the board.</EmptyState>
  } else {
    bodyKey = 'rows'
    body = (
      <List>
        {rows.map((r, i) => {
          const p = profiles.get(r.did) || {}
          const name = p.displayName || p.handle || r.handle || `${r.did.slice(0, 16)}…`
          const level = levelingFromXp(r.xp).level
          const flair = r.equippedBadge ? BADGES_BY_ID[r.equippedBadge]?.icon : undefined
          const mine = r.did === myDid
          return (
            <Row key={r.did} units={2} on={mine}>
              <span className="g-inline g-grow" style={{ minWidth: 0 }}>
                <span className="g-count" style={{ minWidth: '2.5ch', textAlign: 'right' }}>
                  {i + 1}
                </span>
                <Avatar src={p.avatar} name={name} size={28} />
                <span className="g-k g-k--stack g-grow g-trunc">
                  <b>
                    {name}
                    {mine && <span className="g-dim"> · you</span>}
                  </b>
                  {p.handle && <span className="g-sub g-trunc">@{p.handle}</span>}
                </span>
              </span>
              <span className="g-inline g-nowrap">
                <LevelBadge level={level} flair={flair} />
                <span className="g-v">{formatCompact(r.xp)} XP</span>
              </span>
            </Row>
          )
        })}
      </List>
    )
  }

  return (
    <>
      <PageHead
        title="Leaderboard"
        note="Ranked by XP the AppView derives from everyone’s public activity."
        actions={
          <>
            <Btn iconOnly variant="quiet" to="/profile" ariaLabel="Back to profile" icon={<ArrowLeft size={18} />} />
            <Btn
              iconOnly
              variant="quiet"
              onClick={refresh}
              ariaLabel="Refresh leaderboard"
              icon={<RefreshCw size={18} className={loading ? 'g-spin' : undefined} />}
            />
          </>
        }
      />
      <Crossfade id={bodyKey} className="g-mt-4">
        {body}
      </Crossfade>
    </>
  )
}
