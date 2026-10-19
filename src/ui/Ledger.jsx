import { useLayoutEffect, useRef, useState } from 'react'
import s from './Ledger.module.css'

const WORDS = {
  nothing: 'Nothing',
  done: 'Done',
  note: 'A note',
  pending: 'Still to come tonight',
  partial: ', so far',
  offProfile: ', off your profile',
}

function Check() {
  return (
    <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="3" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true" focusable="false">
      <path d="M5.5 12.5l4.2 4.2L18.5 8" />
    </svg>
  )
}

function NoteIcon() {
  return (
    <svg width="15" height="15" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" strokeLinejoin="round" aria-hidden="true" focusable="false">
      <path d="M6 4.5h9l3 3v12H6z" />
      <path d="M9 11h6M9 14.5h4" />
    </svg>
  )
}

function EyeOff() {
  return (
    <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" aria-hidden="true" focusable="false">
      <path d="M3.5 12s3-6 8.5-6 8.5 6 8.5 6-3 6-8.5 6-8.5-6-8.5-6z" />
      <path d="M4 20L20 4" />
    </svg>
  )
}

function Cell({ cell, words }) {
  const c = cell == null ? { kind: 'nothing' } : typeof cell === 'string' ? { kind: 'value', text: cell } : cell
  const kind = c.kind || 'value'
  switch (kind) {
    case 'done':
      return (
        <span className={s.cell} data-kind="done">
          <Check />
          <span className="sr">{c.sr ?? words.done}</span>
        </span>
      )
    case 'note':
      return (
        <span className={s.cell} data-kind="note">
          <NoteIcon />
          <span className="sr">{c.sr ?? words.note}</span>
        </span>
      )
    case 'pending':
      return (
        <span className={s.cell} data-kind="pending">
          <span className="sr">{c.sr ?? words.pending}</span>
        </span>
      )
    case 'partial':
      return (
        <span className={s.cell} data-kind="partial">
          {c.text}
          <span className="sr">{c.sr ?? words.partial}</span>
        </span>
      )
    case 'value':
      return (
        <span className={s.cell} data-kind="value">
          {c.text}
          {c.sr && <span className="sr">{c.sr}</span>}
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
 *                group header row ("Evening check-in")
 *   row          { id, name, label, offProfile?, href?, cells, summary }
 *   cells        one per day, each a string (the value on the tint) or
 *                { kind, text?, sr? }, kind being "value" | "done" | "note" |
 *                "nothing" | "pending" (dashed, still to come tonight) |
 *                "partial" (today's value so far, dashed outline). Cells that
 *                draw no words carry hidden text (`words` overrides them).
 *   footnote     a line under the table (string or node); `footnoteIcon`
 *                "off-profile" puts the eye-slash before it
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
  footnoteIcon,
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
                  <th scope="colgroup" colSpan={cols} className={s.group}>
                    {g.title}
                  </th>
                </tr>
              )}
              {g.rows.map((r) => {
                const name = (
                  <>
                    <span className={s.dot} aria-hidden="true" />
                    <span className={s.nameText}>{r.name}</span>
                    {r.offProfile && (
                      <span className={s.eye}>
                        <EyeOff />
                        <span className="sr">{words.offProfile}</span>
                      </span>
                    )}
                  </>
                )
                return (
                  <tr key={r.id ?? r.name} data-label={r.label}>
                    <th scope="row" className={s.rowHead}>
                      {r.href !== undefined ? (
                        LinkAs ? (
                          <LinkAs className={s.name} to={r.href}>
                            {name}
                          </LinkAs>
                        ) : (
                          <a className={s.name} href={r.href}>
                            {name}
                          </a>
                        )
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
        <p className={s.footnote}>
          {footnoteIcon === 'off-profile' && <EyeOff />}
          <span>{footnote}</span>
        </p>
      )}
    </div>
  )
}
