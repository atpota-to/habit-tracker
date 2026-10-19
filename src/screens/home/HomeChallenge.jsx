// The challenge you're in, on the desktop rail (DD1): its name and how long it
// has left, the standings (top three, your row on the tint) and the gap in
// ranks, not names ("4.4 km to 2nd"). Hidden when you're in none.
//
// Standings: a challenge in a group space is scored from its members' repos
// (hooks/useSpaceLeaderboard), which works today, and says it is in a space
// with the not-encrypted sentence. A public challenge's
// cross-user standings have no reader until the AppView is up (data-map
// §2.14), so it shows your own figure and says the rest is coming.
import { useId } from 'react'
import { Link } from 'react-router-dom'
import { Card, Icons, PrivacyNote, RowIcon, Standings } from '../../ui'
import { SPACE_COPY } from '../../constants/spaces.js'
import { useHomeChallenges } from '../../hooks/useHomeChallenges.js'
import { useSpaceLeaderboard } from '../../hooks/useSpaceLeaderboard.js'
import { challengeSelfProgress, spaceOf, trackerByUri, useTrackers } from '../../state/trackerStore.js'
import { challengeLifecycle, rankParticipants } from '../../utils/challenge.js'
import { challengeWindow, valueFormatter, whenText } from '../../utils/challengeView.js'
import { colorOf, pickChallenge, rankLine, whenAsked } from '../../utils/homeModel.js'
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
  const color = colorOf(tracker)
  const status = challengeSelfProgress(challenge)
  const fmt = valueFormatter(v.substrate, status)
  const unit = status?.unit || v.template?.unit || ''
  const space = spaceOf(challenge)
  const board = useSpaceLeaderboard(space ? challenge : null)
  const when = whenText(challengeLifecycle(v, now), challengeWindow(v, now))
  const meta = [space ? 'Group challenge' : v.visibility === 'public' ? 'Public challenge' : 'Challenge', when].filter(Boolean).join(' · ')
  const mine = status && Number.isFinite(Number(status.current)) ? Number(status.current) : null

  // Group standings, ranked by the same engine as your own.
  const ranked = space ? rankParticipants(board.rows || []).map((r) => ({ ...r, you: r.trackerUri === participation.value?.tracker })) : []
  const top = ranked.slice(0, 3)
  const youAt = ranked.findIndex((r) => r.you)
  if (youAt >= 3) top[2] = ranked[youAt]
  const leader = Number(ranked[0]?.status?.current) || 0
  const rows = top.map((r) => {
    const cur = Number(r.status?.current) || 0
    return {
      id: r.did,
      rank: ranked.indexOf(r) + 1,
      name: r.you ? 'You' : r.displayName || 'A member',
      value: fmt(cur),
      fraction: leader > 0 ? cur / leader : 0,
      you: r.you,
    }
  })
  const gap = space ? rankLine(ranked.map((r) => ({ you: r.you, current: r.status?.current })), fmt, unit) : ''
  // The tracker's name as typed: a possessive built from a free-text name
  // reads wrong ("Tonight’s autumn kilometres counts").
  const asked = tracker ? whenAsked(pendingAt, tracker.uri) : ''
  const counts = asked ? `${asked}’s check-in asks for ${tracker.value?.name || 'it'}, and it counts.` : ''
  const note = [space ? gap : 'Standings come online soon.', counts].filter(Boolean).join(' ')

  return (
    <Card as="section" aria-labelledby={titleId} className={s.challenge}>
      <Link to={challengePath(challenge.uri)} className={s.challengeHead}>
        <RowIcon color={color} icon={<Icons.trophy size={20} />} />
        <span className={s.challengeWords}>
          <h2 id={titleId} className={s.challengeName}>
            {v.name || 'Challenge'}
          </h2>
          {meta && <span className={s.challengeMeta}>{meta}</span>}
        </span>
      </Link>
      {space && rows.length > 0 ? (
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
