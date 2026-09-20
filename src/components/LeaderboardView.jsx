import { useState, useEffect, useMemo } from 'react'
import RecordPage from './RecordPage.jsx'
import Btn from './mt/Btn.jsx'
import Avatar from './mt/Avatar.jsx'
import Empty from './mt/Empty.jsx'
import { SkeletonLines } from './mt/Skeleton.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { openUserProfile } from '../state/uiStore.js'
import { loadLeaderboard } from '../services/levelingService.js'
import { getProfiles } from '../services/bskyService.js'
import { supabase } from '../services/supabase.js'
import { levelingFromXp, BADGES_BY_ID } from '../utils/leveling.js'
import { formatCompact } from '../utils/format.js'

// THE BOARD — accounts by XP, read from the AppView (docs/multitrack.md §G
// "Leagues"). A page of lines: rank · who · level · XP, the viewer's own line
// in 600. It degrades to "not switched on yet" when Supabase isn't configured
// or the consumer hasn't deployed, like every other cross-user surface.
const PAGE = 20

export default function LeaderboardView() {
  const { session } = useAuth()
  const myDid = session?.did
  const [rows, setRows] = useState([])
  const [profiles, setProfiles] = useState(new Map())
  const [loading, setLoading] = useState(true)
  const [shown, setShown] = useState(PAGE)

  const refresh = async () => {
    setLoading(true)
    try {
      const list = await loadLeaderboard({ limit: 50 })
      setRows(list)
      setShown(PAGE)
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

  // RecordPage declares the chrome from this node, so it has to be STABLE: a
  // fresh element every render would re-register the chrome on every render
  // (and every registration re-renders the shell, which re-renders this page).
  const actions = useMemo(
    () =>
      configured ? (
        <Btn variant="text" onClick={refresh} disabled={loading}>
          {loading ? 'Reading…' : 'Refresh'}
        </Btn>
      ) : null,
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [configured, loading],
  )

  let body
  if (!configured) {
    body = (
      <Empty
        title="Not switched on yet"
        copy="Your own level is on your profile — everyone’s ranking fills in here once the AppView comes online."
      />
    )
  } else if (loading && rows.length === 0) {
    body = <SkeletonLines n={8} />
  } else if (rows.length === 0) {
    body = <Empty title="No ranked accounts yet" copy="Log marks to earn XP and climb the board." />
  } else {
    const page = rows.slice(0, shown)
    body = (
      <>
        <div className="mt-lb-head">
          <span>Rank</span>
          <span />
          <span>Who</span>
          <span>Level</span>
          <span>XP</span>
        </div>
        <ul className="mt-lb">
          {page.map((r, i) => {
            const p = profiles.get(r.did) || {}
            const name = p.displayName || p.handle || r.handle || `${r.did.slice(0, 16)}…`
            const level = levelingFromXp(r.xp).level
            const flair = r.equippedBadge ? BADGES_BY_ID[r.equippedBadge]?.icon : undefined
            const you = r.did === myDid
            return (
              <li key={r.did}>
                <button
                  type="button"
                  className={you ? 'mt-lb-row mt-lb-row--you' : 'mt-lb-row'}
                  onClick={() => openUserProfile(r.did, p.handle ? { handle: p.handle } : null)}
                  aria-label={`Rank ${i + 1}, ${name}, level ${level}, ${r.xp} XP`}
                >
                  <span className="mt-num mt-dim">{i + 1}</span>
                  <Avatar src={p.avatar} name={name} size={20} />
                  <span className="mt-ellipsis">
                    {name}
                    {you ? <span className="mt-dim"> · you</span> : null}
                  </span>
                  <span className="mt-num mt-nowrap">
                    {flair ? (
                      <span className="mt-lb-flair" aria-hidden="true">
                        {flair}{' '}
                      </span>
                    ) : null}
                    {level}
                  </span>
                  <span className="mt-num mt-nowrap">{formatCompact(r.xp)}</span>
                </button>
              </li>
            )
          })}
        </ul>
        {shown < rows.length ? (
          <div className="mt-lb-more">
            <Btn variant="line" block onClick={() => setShown((n) => n + PAGE)}>
              Show more accounts
            </Btn>
          </div>
        ) : null}
      </>
    )
  }

  return (
    <RecordPage title="Leaderboard" actions={actions}>
      <div className="mt-lb-page">{body}</div>
    </RecordPage>
  )
}
