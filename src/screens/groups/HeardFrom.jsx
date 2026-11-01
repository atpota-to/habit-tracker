// A group board some members' servers didn't answer for (a group's page and
// a challenge's): the members heard from and their figures, with no rank and
// no bar against a leader (utils/spacesView.js#heardFromRows: yours first,
// then the others by name), and under them the one line that says someone
// may be missing, with Try again (partialBoardWords, the same words on both
// pages). Never a place, a lead or a total over everyone (architecture rule
// 9: a partial read is never read as everyone). `line` false leaves that
// line to the page, when one line already says it for the page (a group's
// page whose challenges list came back in part too: GroupPage.jsx).
//
//   <HeardFrom rows={heardFromRows(ranked, v, { hrefFor })} unit="km" onRetry={board.retry} busy={board.loading} />
import { Link } from 'react-router-dom'
import { Avatar, List, ListRow } from '../../ui'
import { partialBoardWords } from '../../utils/spacesView.js'
import ReadFailed from '../friends/ReadFailed.jsx'

export default function HeardFrom({ rows = [], unit = '', compact = false, label = 'Figures so far', color, onRetry, busy = false, children, lineClassName, className, line = true }) {
  return (
    <>
      {/* Nobody heard from yet: only the line (an empty list would say nothing). */}
      {rows.length > 0 && (
        <div data-label={color} className={className}>
          <List label={label}>
            {rows.map((r) => (
              <ListRow
                key={r.id}
                size={compact ? 'sm' : 'md'}
                title={r.name}
                leading={compact ? undefined : r.you ? <Avatar initials="You" tone="ink" size={32} /> : <Avatar name={r.name} size={32} />}
                value={
                  r.value ? (
                    <>
                      {r.you ? <strong>{r.value}</strong> : r.value}
                      {unit && <span className="sr"> {unit}</span>}
                    </>
                  ) : undefined
                }
                href={r.href}
                linkAs={r.href ? Link : undefined}
                chevron={false}
                current={r.you}
              />
            ))}
          </List>
        </div>
      )}
      {children}
      {line && (
        <ReadFailed onRetry={onRetry} busy={busy} className={lineClassName}>
          {partialBoardWords()}
        </ReadFailed>
      )}
    </>
  )
}
