import { useRef, useState } from 'react'
import useLayoutEffect from './useIsoLayoutEffect.js'
import DashedOutline from './DashedOutline.jsx'
import Emoji from './Emoji.jsx'
import LinkOrButton from './LinkOrButton.jsx'
import PrivacyNote from './PrivacyNote.jsx'
import { Icons } from './icons.jsx'
import { labelAttr } from './labels.js'
import { watchScrollEdges } from './scrollEdges.js'
import s from './Ledger.module.css'

const WORDS = {
  nothing: 'Nothing',
  done: 'Done',
  note: 'A note',
  pending: 'Still to come tonight',
  partial: ', so far',
  future: 'Not yet',
  offProfile: ', off your profile',
}

/** The corner of a cell's outline: `--r-cell`, in px. */
const CELL_RADIUS = 10

// A figure with hidden words after it ("5, so far") is read from one run of
// hidden text and the drawn figure is aria-hidden: a hidden span after the
// figure would be read with a space before its comma ("5 , so far").
function Spoken({ text, more }) {
  if (!more) return text
  return (
    <>
      <span aria-hidden="true">{text}</span>
      <span className="sr">
        {text}
        {more}
      </span>
    </>
  )
}

function Cell({ cell, words }) {
  const c = cell == null ? { kind: 'nothing' } : typeof cell === 'string' ? { kind: 'value', text: cell } : cell
  const kind = c.kind || 'value'
  switch (kind) {
    case 'done':
      return (
        <span className={s.cell} data-kind="done">
          <Icons.check size={15} />
          <span className="sr">{c.sr ?? words.done}</span>
        </span>
      )
    case 'note':
      return (
        <span className={s.cell} data-kind="note">
          <Icons.noteDoc size={15} />
          <span className="sr">{c.sr ?? words.note}</span>
        </span>
      )
    case 'pending':
      return (
        <span className={s.cell} data-kind="pending">
          <DashedOutline radius={CELL_RADIUS} />
          <span className="sr">{c.sr ?? words.pending}</span>
        </span>
      )
    case 'future':
      // A day still ahead this week: no mark at all (an outline would read
      // as missed, a dash as still to come tonight).
      return (
        <span className={s.cell} data-kind="future">
          <span className="sr">{c.sr ?? words.future}</span>
        </span>
      )
    case 'partial':
      return (
        <span className={s.cell} data-kind="partial">
          <DashedOutline radius={CELL_RADIUS} />
          <Spoken text={c.text} more={c.sr ?? words.partial} />
        </span>
      )
    case 'value':
      return (
        <span className={s.cell} data-kind="value">
          <Spoken text={c.text} more={c.sr} />
        </span>
      )
    default:
      return (
        <span className={s.cell} data-kind="nothing">
          <span className="sr">{c.sr ?? words.nothing}</span>
        </span>
      )
  }
}

/**
 * Ledger: the week as a real table, one row per tracker grouped by check-in,
 * days across and a summary column (spec 5, DD1 "This week").
 *
 * Props
 *   caption      the table's caption (visually hidden): "Every tracker,
 *                Monday to today, grouped by check-in"
 *   days         [{ short: "Mon 12", long: "Monday", today?: true }]: the
 *                column heads; `long` is the hidden name a reader hears
 *   summaryLabel the last column's head ("This week")
 *   groups       [{ id, title, rows: [row] }]: one tbody each, with a
 *                group header row ("Evening check-in", a th with
 *                scope="rowgroup": it heads the rows of its tbody)
 *   row          { id, name, color, emoji?, offProfile?, href?, cells, summary }
 *                (the tracker's emoji leads its name, D-37; its label's dot
 *                where none is given);
 *                with href the name is a link whose hit area fills the
 *                row pitch (37px: see README, Known gaps)
 *   cells        one per day, each a string (the value on the tint) or
 *                { kind, text?, sr? }, kind being "value" | "done" | "note" |
 *                "nothing" | "pending" (dashed, still to come tonight) |
 *                "partial" (today's value so far, dashed outline) |
 *                "future" (a day still ahead: blank, "Not yet"). Cells that
 *                draw no words carry hidden text (`words` overrides them).
 *   footnote     the screen's privacy sentence under the table, drawn as a
 *                PrivacyNote; `footnoteKind` "off-profile" (default),
 *                "public" or "space" picks its icon
 *   minWidth     the table's minimum width (620): on a phone the table
 *                scrolls sideways inside its own positioned scroller, which
 *                becomes keyboard-focusable only while it actually scrolls
 *   linkAs       a router link component for row names with `href`
 */
export default function Ledger({
  caption,
  days = [],
  summaryLabel = 'This week',
  groups = [],
  footnote,
  footnoteKind = 'off-profile',
  minWidth = 620,
  nameWidth = 132,
  summaryWidth = 118,
  words: wordsProp,
  scrollLabel,
  linkAs: LinkAs,
  className,
}) {
  const words = { ...WORDS, ...wordsProp }
  const scroller = useRef(null)
  const [scrolls, setScrolls] = useState(false)
  const cols = days.length + 2

  useLayoutEffect(() => {
    const el = scroller.current
    if (!el || typeof ResizeObserver === 'undefined') return undefined
    const check = () => setScrolls(el.scrollWidth > el.clientWidth + 1)
    check()
    const ro = new ResizeObserver(check)
    ro.observe(el)
    return () => ro.disconnect()
  }, [])
  // Each side fades while more of the week is hidden there (base.css).
  useLayoutEffect(() => watchScrollEdges(scroller.current, 'x'), [])

  return (
    <div className={[s.root, className].filter(Boolean).join(' ')}>
      <div
        ref={scroller}
        className={s.scroller}
        tabIndex={scrolls ? 0 : undefined}
        role={scrolls ? 'group' : undefined}
        aria-label={scrolls ? scrollLabel || caption : undefined}
      >
        <table className={s.table} style={{ minWidth }}>
          {caption && <caption className="sr">{caption}</caption>}
          <colgroup>
            <col style={{ width: nameWidth }} />
            {days.map((d, i) => (
              <col key={i} />
            ))}
            <col style={{ width: summaryWidth }} />
          </colgroup>
          <thead>
            <tr>
              <td />
              {days.map((d, i) => (
                <th key={i} scope="col" className={s.day} data-today={d.today || undefined} aria-current={d.today ? 'date' : undefined}>
                  <span aria-hidden="true">{d.short}</span>
                  <span className="sr">{d.long ?? d.short}</span>
                </th>
              ))}
              <th scope="col" className={s.summaryHead}>
                {summaryLabel}
              </th>
            </tr>
          </thead>
          {groups.map((g) => (
            <tbody key={g.id ?? g.title}>
              {g.title && (
                <tr>
                  <th scope="rowgroup" colSpan={cols} className={s.group}>
                    {g.title}
                  </th>
                </tr>
              )}
              {g.rows.map((r) => {
                const name = (
                  <>
                    {r.emoji ? <Emoji size={15} className={s.emoji}>{r.emoji}</Emoji> : <span className={s.dot} aria-hidden="true" />}
                    <span className={s.nameText}>
                      <Spoken text={r.name} more={r.offProfile ? words.offProfile : null} />
                    </span>
                    {r.offProfile && (
                      <span className={s.eye}>
                        <Icons.eyeOff size={14} />
                      </span>
                    )}
                  </>
                )
                return (
                  <tr key={r.id ?? r.name} data-label={labelAttr(r.color, 'Ledger row')}>
                    <th scope="row" className={s.rowHead}>
                      {r.href !== undefined ? (
                        <LinkOrButton className={s.name} href={r.href} linkAs={LinkAs}>
                          {name}
                        </LinkOrButton>
                      ) : (
                        <span className={s.name}>{name}</span>
                      )}
                    </th>
                    {days.map((d, i) => (
                      <td key={i} className={s.td}>
                        <Cell cell={r.cells?.[i]} words={words} />
                      </td>
                    ))}
                    <td className={s.summary}>{r.summary}</td>
                  </tr>
                )
              })}
            </tbody>
          ))}
        </table>
      </div>
      {footnote && (
        <PrivacyNote kind={footnoteKind} className={s.footnote}>
          {footnote}
        </PrivacyNote>
      )}
    </div>
  )
}
