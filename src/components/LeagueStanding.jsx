import Avatar from './mt/Avatar.jsx'
import { cx } from './mt/cx.js'

/**
 * One line of a league's standings — rank · who · total · pace.
 *
 * The same row serves the Leagues list and the league sheet (MULTITRACK §G
 * "Leagues", drawn in the line grammar of Feed-Log.dc.html): a rank figure, a
 * 20px square avatar, the name, and the figure block at the right with the
 * pace sentence under it. The viewer's own line is 600 — the weight is the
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
      <span className="mt-league-rank mt-num mt-dim">{rank != null ? rank : ''}</span>
      <Avatar src={avatar} name={name} size={20} />
      <span className="mt-league-who mt-ellipsis">
        {name}
        {handle ? <span className="mt-dim"> @{handle}</span> : null}
      </span>
      <span className="mt-league-fig">
        {total ? <span className="mt-num">{total}</span> : null}
        {pace ? <span className="mt-meta mt-dim mt-ellipsis">{pace}</span> : null}
      </span>
    </>
  )

  const cls = cx('mt-league-row', you && 'mt-league-row--you')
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
