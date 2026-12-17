// The challenge you're in, on the desktop rail (DD1): its name and how long it
// has left, the standings (top three, your row on the tint) and the gap in
// ranks, not names ("4.4 km to 2nd"). Hidden when you're in none.
//
// Standings: the board the challenge's page draws (hooks/useChallengeBoard):
// a challenge in a group space is scored from its members' repos, which works
// today, and says it is in a space with the not-encrypted sentence; a public
// challenge's board comes from the AppView, and until it is up (data-map
// §2.14; an empty answer only counts once the AppView is known to be live,
// §3.1) the rail shows your own figure and says the rest is coming. While
// nothing is ranked yet the board shows skeleton rows as it is read; offline
// it says the standings load when you're online, and coming back online
// reads them again; a read that didn't come back says so, with Try again.
// A streak, or a board of days logged, counts days, never the template's unit.
// A measured challenge (D-24, D-25) reads in the viewer's unit: its figures
// convert where they print (utils/challengeView.js#readingFormat, groups.js).
// A tracker that stopped counting (P8.3: what it counts went private) has no
// figure, and the note says why (utils/challenge.js#challengeStoppedWords).
// A total counting up says your pace after the gap (D-30 §6).
import { useEffect, useId, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { Button, Card, Icons, Loading, PrivacyNote, RowIcon, SkeletonRow, Standings } from '../../ui'
import { SPACE_COPY } from '../../constants/spaces.js'
import { supabase } from '../../services/supabase.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useFriendsAppView } from '../../hooks/useFriendsAppView.js'
import { useJoinedChallenge } from '../../hooks/useJoinedChallenge.js'
import { useChallengeBoard } from '../../hooks/useChallengeBoard.js'
import { challengeSelfProgress, spaceOf, trackerByUri } from '../../state/trackerStore.js'
import { useSync } from '../../state/syncStore.js'
import { challengeLifecycle, challengeStoppedWords } from '../../utils/challenge.js'
import { challengeWindow, paceLine, readingFormat, whenText } from '../../utils/challengeView.js'
import { challengeColor, challengeMeasured, challengeUnit, fmtFor, phaseOf, rankOrder } from '../../utils/groups.js'
import { daysFmt, rankLine, whenAsked } from '../../utils/homeModel.js'
import ChallengeIcon from '../groups/ChallengeIcon.jsx'
import { challengePath } from '../../app/nav.js'
import s from './Home.module.css'

/**
 * Which challenge the rail shows, or null: of every challenge you joined,
 * yours from the store and the rest read off their owners' PDSes, the
 * active one ending soonest (hooks/useJoinedChallenge).
 */
export function useRailChallenge(now) {
  return useJoinedChallenge(now)
}

/**
 * The card. A standings read that failed (offline, or the board not
 * answering) is read again by Try again, and when the device comes back
 * online with nothing ranked yet (a board already showing stays as it is):
 * both remount the card, so the board's hooks read afresh. After Try again
 * focus waits on the card's name, and comes back to Try again if the read
 * fails again (spec §8).
 */
export default function HomeChallenge(props) {
  const { online } = useSync()
  const [epoch, setEpoch] = useState({ n: 0, retried: false })
  return (
    <RailChallenge
      key={epoch.n}
      {...props}
      online={online !== false}
      retried={epoch.retried}
      onRetry={() => setEpoch((e) => ({ n: e.n + 1, retried: true }))}
      onReread={() => setEpoch((e) => ({ n: e.n + 1, retried: false }))}
    />
  )
}

function RailChallenge({ picked, now, pendingAt, spaceNote = true, online = true, retried = false, onRetry, onReread }) {
  const titleId = useId()
  const headRef = useRef(null)
  const retryRef = useRef(null)
  const { challenge, participation } = picked
  const v = challenge.value || {}
  const tracker = trackerByUri(participation.value?.tracker)
  const color = challengeColor(challenge, tracker)
  const status = challengeSelfProgress(challenge)
  const f = readingFormat(v, status)
  const fmt = f.fmt
  // Your figure on a streak is days; on a reach or a limit, the template's
  // unit (a measured one's in the viewer's, even before your status reads).
  const streak = v.goal?.type === 'streak'
  const unit = streak ? '' : (f.unit ?? (challengeMeasured(v) ? challengeUnit(v) : status?.unit || v.template?.unit || ''))
  const space = spaceOf(challenge)
  const { session } = useAuth()
  const appView = useFriendsAppView()
  const board = useChallengeBoard(challenge, { myDid: session?.did || null, joined: true, tracker, now })
  const when = whenText(challengeLifecycle(v, now), challengeWindow(v, now))
  const meta = [space ? 'Group challenge' : v.visibility === 'public' ? 'Public challenge' : 'Challenge', when].filter(Boolean).join(' · ')
  // Stopped (its column went private): no figure, and the note says why.
  const stopped = challengeStoppedWords(status, tracker?.value?.name)
  const mine = !stopped && status && Number.isFinite(Number(status.current)) ? Number(status.current) : null

  // The standings, ranked as the challenge's page ranks them (ties share a rank).
  const ranked = board.ranked || []
  const top = ranked.slice(0, 3)
  const youAt = ranked.findIndex((r) => r.you)
  if (youAt >= 3) top[2] = ranked[youAt]
  const boardDays = board.measure === 'days' || streak
  const boardFmt = fmtFor(v, boardDays ? 'streak' : 'reach')
  // A board of days reads its word after each figure, one or many ("1 day").
  const boardUnit = boardDays ? undefined : unit
  const asc = rankOrder(v) === 'asc'
  const vals = ranked.map((r) => Number(r.current)).filter((n) => Number.isFinite(n))
  const best = vals.length ? (asc ? Math.min(...vals) : Math.max(...vals)) : 0
  const rows = top.map((r) => {
    const cur = Number(r.current) || 0
    return {
      id: r.id || r.did,
      rank: r.rank,
      name: r.you ? 'You' : r.name || 'A member',
      value: boardDays ? (
        <>
          {boardFmt(cur)}
          <span className="sr">{Math.round(cur) === 1 ? ' day' : ' days'}</span>
        </>
      ) : (
        boardFmt(cur)
      ),
      fraction: asc ? (cur > 0 ? best / cur : 1) : best > 0 ? cur / best : 0,
      you: r.you,
    }
  })
  // Ranks, not names, read off the ranked rows as the challenge's page reads
  // them (ties share a rank; a lower-is-better board counts down).
  const gap = rows.length ? (boardDays ? rankLine(ranked, v, daysFmt, '') : rankLine(ranked, v, boardFmt, unit)) : ''
  // The tracker's name as typed: a possessive built from a free-text name
  // reads wrong ("Tonight’s autumn kilometres counts").
  const asked = tracker ? whenAsked(pendingAt, tracker.uri) : ''
  const counts = asked ? `${asked}’s check-in asks for ${tracker.value?.name || 'it'}, and it counts.` : ''
  // Nothing ranked yet on a board that is read (a group's from its members'
  // repos; a public one where the AppView can measure it): still being read
  // (skeletons, and the note waits for the answer), offline (it loads when
  // you're online), or a read that didn't come back (said, with Try again,
  // rather than passing for an empty board).
  const reads = !rows.length && (space ? true : !!supabase && !!board.measure)
  const offline = reads && !online
  const loading = reads && online && !!board.loading
  const failed = reads && online && !loading && (space ? !!board.error : board.error === 'failed')
  // No board: a space has nobody else on it yet; a public one has none until
  // the AppView is up (an empty answer before it is known to be live is
  // still that), or (up) until someone else logs inside the window.
  let waiting = ''
  if (offline) waiting = 'The standings load when you’re online.'
  else if (!space && !rows.length && !failed && !loading) {
    if (!reads || (board.answered && !appView.live)) waiting = 'Standings come online soon.'
    else if (board.answered) waiting = 'Nobody else has logged anything for it yet.'
  }
  // Your pace toward its target after the gap (D-30 §6; '' for a streak, a
  // board of days, one not running, or a stopped one).
  const pace = stopped || boardDays ? '' : paceLine(v, status, phaseOf(v, now), now)
  const note = loading ? '' : [gap || waiting, pace, stopped || counts].filter(Boolean).join(' ')

  useEffect(() => {
    if (retried) headRef.current?.focus({ preventScroll: true })
  }, []) // eslint-disable-line react-hooks/exhaustive-deps
  useEffect(() => {
    if (retried && failed) retryRef.current?.focus({ preventScroll: true })
  }, [retried, failed])
  // Back online with nothing ranked: read the board again (one already
  // showing stays; the standings hook re-reads a public read that failed).
  const wasOnline = useRef(online)
  useEffect(() => {
    const back = !wasOnline.current && online
    wasOnline.current = online
    if (back && !rows.length && (space || !board.answered)) onReread?.()
    // Only the change back to online asks.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [online])

  return (
    <Card as="section" aria-labelledby={titleId} className={s.challenge}>
      <Link ref={headRef} to={challengePath(challenge.uri)} className={s.challengeHead}>
        <RowIcon color={color} icon={<ChallengeIcon challenge={challenge} tracker={tracker} />} />
        <span className={s.challengeWords}>
          <h2 id={titleId} className={s.challengeName}>
            {v.name || 'Challenge'}
          </h2>
          {meta && <span className={s.challengeMeta}>{meta}</span>}
        </span>
      </Link>
      {rows.length > (space ? 0 : 1) ? (
        <Standings rows={rows} color={color} unit={boardUnit} compact ariaLabel="Standings" className={s.standings} />
      ) : loading ? (
        <Loading label="Loading the standings" className={s.standings}>
          <SkeletonRow subtitle={false} />
          <SkeletonRow subtitle={false} />
        </Loading>
      ) : (
        mine != null && (
          <p className={s.youLine} data-label={color}>
            <span>You</span>
            <strong>{streak ? daysFmt(mine) : `${fmt(mine)}${unit ? ` ${unit}` : ''}`}</strong>
          </p>
        )
      )}
      {failed && (
        <div className={s.readError}>
          <p>
            <Icons.alert size={16} />
            The standings didn’t load just now.
          </p>
          <Button ref={retryRef} variant="text" size="sm" onClick={onRetry}>
            Try again
          </Button>
        </div>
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
