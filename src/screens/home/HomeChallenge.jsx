// The challenge you're in, on the desktop rail (DD1): its name and how long it
// has left, the standings (top three, your row on the tint) and the gap in
// ranks, not names ("4.4 km to 2nd"). Hidden when you're in none.
//
// Standings: the board the challenge's page draws (hooks/useChallengeBoard):
// a challenge in a group space is scored from its members' repos, which works
// today, and says it is in a space with the not-encrypted sentence; a public
// challenge's board comes from the AppView, and until it is up (data-map
// §2.14) the rail shows your own figure and says the rest is coming.
import { useId } from 'react'
import { Link } from 'react-router-dom'
import { Card, PrivacyNote, RowIcon, Standings } from '../../ui'
import { SPACE_COPY } from '../../constants/spaces.js'
import { supabase } from '../../services/supabase.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useHomeChallenges } from '../../hooks/useHomeChallenges.js'
import { useChallengeBoard } from '../../hooks/useChallengeBoard.js'
import { challengeSelfProgress, spaceOf, trackerByUri, useTrackers } from '../../state/trackerStore.js'
import { challengeLifecycle } from '../../utils/challenge.js'
import { challengeWindow, valueFormatter, whenText } from '../../utils/challengeView.js'
import { challengeColor, fmtFor, rankOrder } from '../../utils/groups.js'
import { pickChallenge, rankLine, whenAsked } from '../../utils/homeModel.js'
import ChallengeIcon from '../groups/ChallengeIcon.jsx'
import { challengePath } from '../../app/nav.js'
import s from './Home.module.css'

/**
 * Which challenge the rail shows, or null: of every challenge you joined,
 * yours from the store and the rest read off their owners' PDSes, the
 * active one ending soonest (utils/homeModel.js#pickChallenge).
 */
export function useRailChallenge(now) {
  const { participations, challenges } = useTrackers()
  const local = (uri) => (challenges || []).find((c) => c.uri === uri) || null
  const remoteUris = (participations || []).map((p) => p.value?.challenge).filter((u) => u && !local(u))
  const remote = useHomeChallenges(remoteUris)
  return pickChallenge(participations, (uri) => local(uri) || remote.get(uri) || null, (v) => challengeLifecycle(v, now))
}

export default function HomeChallenge({ picked, now, pendingAt, spaceNote = true }) {
  const titleId = useId()
  const { challenge, participation } = picked
  const v = challenge.value || {}
  const tracker = trackerByUri(participation.value?.tracker)
  const color = challengeColor(challenge, tracker)
  const status = challengeSelfProgress(challenge)
  const fmt = valueFormatter(v.substrate, status)
  const unit = status?.unit || v.template?.unit || ''
  const space = spaceOf(challenge)
  const { session } = useAuth()
  const board = useChallengeBoard(challenge, { myDid: session?.did || null, joined: true, tracker, now })
  const when = whenText(challengeLifecycle(v, now), challengeWindow(v, now))
  const meta = [space ? 'Group challenge' : v.visibility === 'public' ? 'Public challenge' : 'Challenge', when].filter(Boolean).join(' · ')
  const mine = status && Number.isFinite(Number(status.current)) ? Number(status.current) : null

  // The standings, ranked as the challenge's page ranks them (ties share a rank).
  const ranked = board.ranked || []
  const top = ranked.slice(0, 3)
  const youAt = ranked.findIndex((r) => r.you)
  if (youAt >= 3) top[2] = ranked[youAt]
  const boardFmt = fmtFor(v, board.measure === 'days' || v.goal?.type === 'streak' ? 'streak' : 'reach')
  const asc = rankOrder(v) === 'asc'
  const vals = ranked.map((r) => Number(r.current)).filter((n) => Number.isFinite(n))
  const best = vals.length ? (asc ? Math.min(...vals) : Math.max(...vals)) : 0
  const rows = top.map((r) => {
    const cur = Number(r.current) || 0
    return {
      id: r.id || r.did,
      rank: r.rank,
      name: r.you ? 'You' : r.name || 'A member',
      value: boardFmt(cur),
      fraction: asc ? (cur > 0 ? best / cur : 1) : best > 0 ? cur / best : 0,
      you: r.you,
    }
  })
  const gap = rows.length ? rankLine(ranked.map((r) => ({ you: r.you, current: r.current })), boardFmt, unit) : ''
  // The tracker's name as typed: a possessive built from a free-text name
  // reads wrong ("Tonight’s autumn kilometres counts").
  const asked = tracker ? whenAsked(pendingAt, tracker.uri) : ''
  const counts = asked ? `${asked}’s check-in asks for ${tracker.value?.name || 'it'}, and it counts.` : ''
  // No board: a space has nobody else on it yet; a public one has none until
  // the AppView is up, or (up) until someone logs inside the window.
  // A read that didn't come back says so, rather than passing for an empty board.
  const failed = !space && !rows.length && board.error === 'failed'
  const waiting = failed ? 'The standings didn’t load just now.' : space || rows.length || (supabase && board.measure) ? '' : 'Standings come online soon.'
  const note = [gap || waiting, counts].filter(Boolean).join(' ')

  return (
    <Card as="section" aria-labelledby={titleId} className={s.challenge}>
      <Link to={challengePath(challenge.uri)} className={s.challengeHead}>
        <RowIcon color={color} icon={<ChallengeIcon challenge={challenge} tracker={tracker} />} />
        <span className={s.challengeWords}>
          <h2 id={titleId} className={s.challengeName}>
            {v.name || 'Challenge'}
          </h2>
          {meta && <span className={s.challengeMeta}>{meta}</span>}
        </span>
      </Link>
      {rows.length > (space ? 0 : 1) ? (
        <Standings rows={rows} color={color} unit={unit} compact ariaLabel="Standings" className={s.standings} />
      ) : (
        mine != null && (
          <p className={s.youLine} data-label={color}>
            <span>You</span>
            <strong>
              {fmt(mine)}
              {unit ? ` ${unit}` : ''}
            </strong>
          </p>
        )
      )}
      {note && <p className={s.challengeNote}>{note}</p>}
      {space && spaceNote && (
        // Members' names and figures from a space: say who can ask for them
        // (spec 2.4), unless the screen already said it once.
        <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted} className={s.challengeNote}>
          These standings are in a private space.
        </PrivacyNote>
      )}
    </Card>
  )
}
