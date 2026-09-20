import Avatar from './mt/Avatar.jsx'
import { cx } from './mt/cx.js'

/**
 * One line of a league's standings — rank · who · total · pace.
 *
 * The same row serves the Leagues list and the league sheet (MULTITRACK §G
 * "Leagues", drawn in the line grammar of Feed-Log.dc.html): a rank figure, a
 * 20px square avatar, the name and the reading hard right, with the pace
 * sentence on its own line beneath them — at 390px a name and a pace cannot
 * share a line without one running over the other. The viewer's own line is 600 — the weight is the
 * mark, there is no highlight colour.
 *
 * Presentational: every figure arrives as a string the caller derived.
 *
 * @param {number|null} [rank]   omitted while the cross-user board is dark
 * @param {string} name          display name or handle
 * @param {string} [handle]
 * @param {string} [avatar]
 * @param {string} [total]       the reading, e.g. "14.2 of 20 km"
 * @param {string} [pace]        the derived sentence under it
 * @param {boolean} [you]        the viewer's own line
 * @param {Function} [onPress]
 */
export default function LeagueStanding({ rank, name, handle, avatar, total, pace, you = false, onPress }) {
  const body = (
    <>
      {rank != null ? <span className="mt-league-rank mt-num mt-dim">{rank}</span> : null}
      <Avatar src={avatar} name={name} size={20} />
      <span className="mt-league-who mt-ellipsis">
        {name}
        {handle ? <span className="mt-dim"> @{handle}</span> : null}
      </span>
      <span className="mt-league-fig">{total ? <span className="mt-num">{total}</span> : null}</span>
      {pace ? <span className="mt-league-pace mt-meta mt-dim mt-ellipsis">{pace}</span> : null}
    </>
  )

  // No board yet means no rank: the 22px rank column goes with it, so the
  // avatar sits under the section head's left edge instead of hanging in.
  const cls = cx('mt-league-row', rank == null && 'mt-league-row--norank', you && 'mt-league-row--you')
  const label = [rank != null ? `Rank ${rank}` : null, name, total, pace].filter(Boolean).join(', ')

  if (onPress) {
    return (
      <button type="button" className={cls} aria-label={label} onClick={onPress}>
        {body}
      </button>
    )
  }
  return (
    <div className={cls} aria-label={label}>
      {body}
    </div>
  )
}
