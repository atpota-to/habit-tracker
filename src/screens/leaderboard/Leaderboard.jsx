// The leaderboard (plan P6.16; not drawn: built from the primitives as rows)
// at /leaderboard, under You, reached from Achievements.
//
// Accounts ranked by XP from the AppView (hooks/useLeaderboard over
// levelingService#loadLeaderboard, the `trackerapp_levels` view), each with
// their level and title, your row marked. Ranks and levels are the
// account's own derived figures (utils/leveling.js), not scores on what
// anyone logged.
//
// The board needs the AppView. Until the consumer is deployed (or with no
// connection) it is empty, so the page says so plainly and shows your own
// level from this device, never a made-up list. A read that came back with
// an error says it couldn't load, with Try again (not "comes online soon"). Accounts you blocked, or who
// blocked you, are left out (hooks/useChallengeBlocks), and the ranks close up.
// A supporter wears the supporter badge after their name (P6.15): one batched
// read for the rows shown (hooks/useSupporters), never one per row.
import { useId } from 'react'
import { Link } from 'react-router-dom'
import { Avatar, Button, Empty, Icons, List, ListRow, Loading, SkeletonRow } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { YOU_PATH, profilePath, useBack } from '../../app/nav.js'
import { useOnline } from '../../state/syncStore.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useLeaderboard } from '../../hooks/useLeaderboard.js'
import { useLeveling } from '../../hooks/useLeveling.js'
import { useChallengeBlocks } from '../../hooks/useChallengeBlocks.js'
import { useSupporterSet } from '../../hooks/useSupporters.js'
import { useRetryFocus } from '../../hooks/useRetryFocus.js'
import { formatNum } from '../../utils/format.js'
import { ordinal } from '../../utils/groups.js'
import { PRIVATE_XP_BOARD_NOTE } from '../../utils/youSettings.js'
import SupporterBadge from '../you/SupporterBadge.jsx'
import s from './Leaderboard.module.css'

function Rank({ n }) {
  return (
    <span className={s.rank}>
      <span className="sr">{`${ordinal(n)}, `}</span>
      <span aria-hidden="true">{n}</span>
    </span>
  )
}

export default function Leaderboard() {
  const titleId = useId()
  // The way in is Achievements (its Leaderboard row), so Back names it.
  const back = useBack('/achievements', 'Achievements')
  const { session } = useAuth()
  const online = useOnline()
  const raw = useLeaderboard()
  const blocked = useChallengeBlocks(session?.did || null)
  const board = { ...raw, rows: raw.rows.filter((r) => !blocked.has(r.did)).map((r, i) => ({ ...r, rank: i + 1 })) }
  const me = useLeveling()
  const supporters = useSupporterSet(board.rows.map((r) => r.did))
  const myName = session?.displayName || session?.handle || 'You'
  // A Try again that brings the board back takes its button away: focus goes to <main>.
  const wrap = useRetryFocus()

  let body
  // Only the first read shows the loading shape: Try again keeps the page it has (and, when it brings rows, focus goes to <main>).
  if (!board.settled && !board.rows.length) {
    body = (
      <Loading label="Loading the leaderboard">
        <List label="Leaderboard">
          {[0, 1, 2, 3].map((i) => (
            <li key={i} className={s.skeleton}>
              <SkeletonRow />
            </li>
          ))}
        </List>
      </Loading>
    )
  } else if (board.rows.length) {
    const youShown = board.rows.some((r) => r.you)
    body = (
      <>
        {me.privateXp > 0 && <p className={`${s.note} ${s.scope}`}>{PRIVATE_XP_BOARD_NOTE}</p>}
        <List label="Accounts by XP" className={s.board}>
          {board.rows.map((r) => (
            <ListRow
              key={r.did}
              size="lg"
              current={r.you}
              leading={
                <span className={s.lead}>
                  <Rank n={r.rank} />
                  {r.you ? <Avatar initials="You" tone="ink" size={36} /> : <Avatar name={r.name} src={r.avatar || undefined} size={36} />}
                </span>
              }
              title={
                supporters.has(r.did) ? (
                  <>
                    {r.you ? 'You' : r.name}
                    {/* The row is a link, so the mark alone: its sheet is a press away on the profile. */}
                    <SupporterBadge size="xs" still />
                  </>
                ) : r.you ? (
                  'You'
                ) : (
                  r.name
                )
              }
              subtitle={`Level ${r.level} · ${r.title}`}
              value={
                <>
                  <strong>{formatNum(r.xp)}</strong> XP
                </>
              }
              href={r.you ? YOU_PATH : profilePath(r.did)}
              linkAs={Link}
              chevron={false}
            />
          ))}
        </List>
        {board.hasMore && (
          <div className={s.more}>
            <Button variant="secondary" size="sm" onClick={board.showMore}>
              Show more
            </Button>
          </div>
        )}
        {!youShown && me.publicXp > 0 && (
          <p className={s.note}>
            You’re not in the top {board.rows.length} yet. You have {formatNum(me.publicXp)} XP, level {me.publicLevel}.
          </p>
        )}
      </>
    )
  } else {
    const failed = online && board.failed
    body = (
      <>
        <Empty
          icon={failed ? <Icons.alert size={22} /> : <Icons.trophy size={22} />}
          title={failed ? 'Couldn’t load the leaderboard' : online ? 'The leaderboard comes online soon' : 'The leaderboard needs a connection'}
          headingLevel={2}
          live
          action={
            online && board.configured ? (
              <Button variant="secondary" size="sm" onClick={wrap(board.refresh)} busy={board.loading} busyLabel="Loading the leaderboard">
                Try again
              </Button>
            ) : undefined
          }
        >
          {failed
            ? 'The social feed didn’t answer just now. Your own level is below.'
            : online
              ? 'Everyone’s levels show here once it’s running. Your own level is below.'
              : 'It loads once you’re back online. Your own level is below.'}
        </Empty>
        <List label="Your level" className={s.mine}>
          <ListRow
            size="lg"
            current
            leading={<Avatar initials="You" tone="ink" size={36} />}
            title={myName}
            subtitle={`Level ${me.level} · ${me.title}`}
            value={
              <>
                <strong>{formatNum(me.xp)}</strong> XP
              </>
            }
            // Named by what it shows ("Alex Rivera Level 9 · Committed 4,160
            // XP", WCAG 2.5.3) in a list named "Your level"; the chevron says
            // it opens (Achievements).
            href="/achievements"
            linkAs={Link}
          />
        </List>
      </>
    )
  }

  return (
    <Screen name="leaderboard" labelledBy={titleId}>
      <ScreenHeader back={back} title="Leaderboard" titleId={titleId} />
      <ScreenBody className={s.body}>
        <div className={s.column}>{body}</div>
      </ScreenBody>
    </Screen>
  )
}
