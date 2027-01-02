import Avatar from './Avatar.jsx'
import LinkOrButton from './LinkOrButton.jsx'
import { labelAttr } from './labels.js'
import s from './Standings.module.css'

/**
 * Standings: a challenge's ranking (spec 5, D13; compact in the DD1 rail).
 * Rank, a face, the name, a bar on the challenge's tint (yours in
 * the solid) and the value. Your row sits on the tint with
 * aria-current="true". Copy around it names ranks, not people
 * ("4.4 km to 2nd").
 *
 * Props
 *   rows      [{ id, rank, name, initials?, avatarSrc?, value: "47.6",
 *             fraction: 0..1, you?: true, href?, note? }]; `avatarSrc` is
 *             their picture (never yours, which says You); `note` is a
 *             short line under
 *             the value ("3.1 km ahead": where the row stands against a
 *             pace, D-51); fraction is the bar's length (the
 *             leader is 1), null for no bar (a figure that couldn't be
 *             read, its value ''). A row with href is a link to that person: its
 *             hit area is the whole row (44px or more) and the focus ring is
 *             drawn round the row.
 *   color     the challenge's label id
 *   youLabel  the word in your avatar ("You")
 *   unit      read after each value by screen readers ("km"); a row's own
 *             `unit` where the word goes by its figure ("day", "days")
 *   compact   the rail version: rank, name, value; no avatars or bars
 *   linkAs    a router link for names with href
 *   ariaLabel the list's name ("Standings")
 */
export default function Standings({
  rows = [],
  color,
  youLabel = 'You',
  unit,
  compact = false,
  linkAs: LinkAs,
  ariaLabel,
  className,
}) {
  return (
    <ol
      className={[s.list, className].filter(Boolean).join(' ')}
      data-label={labelAttr(color, 'Standings')}
      data-compact={compact || undefined}
      aria-label={ariaLabel}
    >
      {rows.map((r) => {
        const pct = Math.max(0, Math.min(1, r.fraction)) * 100
        const nameEl =
          r.href !== undefined ? (
            <LinkOrButton className={s.nameLink} href={r.href} linkAs={LinkAs}>
              {r.name}
            </LinkOrButton>
          ) : (
            r.name
          )
        return (
          <li key={r.id ?? r.rank} className={s.row} data-you={r.you || undefined} aria-current={r.you ? 'true' : undefined}>
            <span className={s.rank}>
              <span className="sr">Rank </span>
              {r.rank}
            </span>
            {!compact &&
              (r.you ? (
                <Avatar initials={youLabel} size={32} tone="ink" className={s.youAvatar} />
              ) : (
                <Avatar name={r.name} initials={r.initials} src={r.avatarSrc} size={32} />
              ))}
            <span className={s.who}>
              <span className={s.name}>{nameEl}</span>
              {!compact && r.fraction != null && (
                <span className={s.track} aria-hidden="true">
                  <span className={s.fill} style={{ width: `${pct}%` }} />
                </span>
              )}
            </span>
            <span className={s.value} data-noted={r.note ? true : undefined}>
              <span>
                {r.value}
                {(r.unit ?? unit) && r.value !== '' && <span className="sr"> {r.unit ?? unit}</span>}
              </span>
              {r.note && (
                <span className={s.valueNote}>
                  <span className="sr">, </span>
                  {r.note}
                </span>
              )}
            </span>
          </li>
        )
      })}
    </ol>
  )
}
