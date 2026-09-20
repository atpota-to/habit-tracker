import { useEffect, useMemo, useState } from 'react'
import { Group } from './mt/Row.jsx'
import { SkeletonLines } from './mt/Skeleton.jsx'
import LeagueStanding from './LeagueStanding.jsx'
import { useSpaceLeaderboard } from '../hooks/useSpaceLeaderboard.js'
import { getProfiles } from '../services/bskyService.js'
import { useAuth } from '../hooks/useAuth.js'
import { openUserProfile } from '../state/uiStore.js'
import { challengeLifecycle } from '../utils/challenge.js'
import { challengeWindow, paceLine, readingText, valueFormatter } from '../utils/leaguesView.js'

// ─────────────────────────────────────────────────────────────────────────────
// THE FIELD, for a league held in a group space (docs/SPACES.md).
//
// The one leaderboard in this app that is lit TODAY. Every other cross-user
// board waits on the Jetstream consumer; this one cannot use it at all, and
// that is exactly why it works: permissioned repos never reach the firehose,
// so there is nothing for an AppView to index and the field has to be
// assembled from each member's own repo through the backend's space
// credential (`useSpaceLeaderboard` → `/spaces/read`).
//
// Presentation only: the hook ranks the rows with the same pure functions that
// derive your own standing, and every figure below is turned into words by
// `utils/leaguesView.js`, so a private board and a public one read identically
// — rank · avatar · name · figure, with the pace sentence under it
// (MULTITRACK §G "Leagues", the line grammar of Feed-Log.dc.html). The
// viewer's own line is 600; there is no highlight colour.
// ─────────────────────────────────────────────────────────────────────────────
export default function SpaceLeaderboard({ challenge, selfLine = null }) {
  const { session } = useAuth()
  const { rows, loading, partial, error } = useSpaceLeaderboard(challenge)
  const [profiles, setProfiles] = useState(new Map())

  const dids = useMemo(() => rows.map((r) => r.did).filter(Boolean), [rows])
  const key = dids.join(',')
  useEffect(() => {
    if (!key) return
    let alive = true
    getProfiles(key.split(',')).then((m) => alive && setProfiles(m))
    return () => {
      alive = false
    }
  }, [key])

  const v = challenge?.value || null
  const lifecycle = v ? challengeLifecycle(v) : 'active'
  const win = useMemo(() => challengeWindow(v), [v])

  // A board with nothing on it yet is not a skeleton forever: the bones show
  // only on the first read, and a later refresh leaves the rows in place.
  if (loading && !rows.length) return <SkeletonLines n={3} />

  // Your own line is one of the ranked rows below, so the caller's stand-in
  // shows only when the board has none — a failed read must not take your own
  // standing down with it.
  if (error) {
    return (
      <>
        {selfLine ? <Group>{selfLine}</Group> : null}
        <p className="mt-league-dark mt-meta mt-dim">
          Couldn’t read the group just now. The standings fill in once every member’s server answers.
        </p>
      </>
    )
  }

  if (!rows.length) {
    return (
      <>
        {selfLine ? <Group>{selfLine}</Group> : null}
        <p className="mt-league-dark mt-meta mt-dim">
          {selfLine ? 'Nobody else has joined yet.' : 'Nobody has joined yet.'} Members of this group appear here as
          they do.
        </p>
      </>
    )
  }

  return (
    <>
      <Group>
        {rows.map((r, i) => {
          const p = profiles.get(r.did) || {}
          const fmt = valueFormatter(v?.substrate, r.status)
          const name = r.displayName || p.displayName || p.handle || `${String(r.did).slice(0, 16)}…`
          return (
            <LeagueStanding
              key={r.did}
              rank={i + 1}
              name={name}
              handle={p.handle && p.handle !== name ? p.handle : undefined}
              avatar={p.avatar}
              total={r.status ? readingText(r.status, fmt) : ''}
              pace={r.status ? paceLine(r.status, lifecycle, win, fmt) : null}
              you={!!session?.did && r.did === session.did}
              onPress={() => openUserProfile(r.did, p.handle ? { handle: p.handle } : null)}
            />
          )
        })}
      </Group>
      {partial ? (
        <p className="mt-note">
          Some members’ servers didn’t answer, so this board is incomplete. It fills in on the next read.
        </p>
      ) : null}
      {/* Why this one is lit while every public board is dark. */}
      <p className="mt-league-dark mt-meta mt-dim">
        Read from each member’s own repo, one host at a time. A space never reaches the firehose, so there is no
        index to wait on.
      </p>
    </>
  )
}
