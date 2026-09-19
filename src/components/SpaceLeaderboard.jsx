import { useState, useEffect, useMemo } from 'react'
import Row, { Group } from './grain/Row.jsx'
import Progress from './grain/Progress.jsx'
import { Ident } from './grain/Avatar.jsx'
import { SkeletonRows } from './grain/Skeleton.jsx'
import { useSpaceLeaderboard } from '../hooks/useSpaceLeaderboard.js'
import { getProfiles } from '../services/bskyService.js'
import { openUserProfile } from '../state/uiStore.js'

// THE FIELD, for a challenge held in a group space.
//
// Every row is derived from a member's own records, pulled out of their
// permissioned repo. Nothing here goes through the AppView — it can't, there is
// no firehose for permissioned data — so this board works now, while the public
// one still waits on the consumer.
export default function SpaceLeaderboard({ challenge }) {
  const { rows, loading, partial, error } = useSpaceLeaderboard(challenge)
  const [profiles, setProfiles] = useState(new Map())

  const dids = useMemo(() => rows.map((r) => r.did).filter(Boolean), [rows])
  useEffect(() => {
    if (!dids.length) return
    let alive = true
    getProfiles(dids).then((m) => alive && setProfiles(m))
    return () => {
      alive = false
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [dids.join(',')])

  if (loading && !rows.length) return <SkeletonRows rows={3} units={2} />

  if (error) {
    return (
      <p className="g-lede g-mt-3">
        Couldn’t read the group just now. Standings will fill in once every member’s server answers.
      </p>
    )
  }

  if (!rows.length) {
    return <p className="g-lede g-mt-3">Nobody has joined yet. Members of this group will show up here as they do.</p>
  }

  return (
    <>
      <Group>
        {rows.map((r, i) => {
          const p = profiles.get(r.did) || {}
          const name = r.displayName || p.displayName || p.handle || `${String(r.did).slice(0, 18)}…`
          const pct = r.status?.progress == null ? null : Math.round(Math.max(0, Math.min(1, r.status.progress)) * 100)
          return (
            <Progress
              key={r.did}
              label={`${i + 1} · ${name}`}
              value={pct ?? 0}
              max={100}
              format={() => r.status?.label || (pct == null ? '' : `${pct}%`)}
            />
          )
        })}
      </Group>
      {partial && (
        <p className="g-lede g-mt-3">
          Some members’ servers didn’t answer, so this board is incomplete. It fills in on the next read.
        </p>
      )}
    </>
  )
}
