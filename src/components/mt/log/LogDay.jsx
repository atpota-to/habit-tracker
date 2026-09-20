/**
 * A day block in the Log — MULTITRACK §B.6, §F.
 *
 * `.mt-log-day` is the 34px head itself (a 1px ink line under it): "Fri 18"
 * 600 with its sub in dim (today reads "Sat 19 · today"), and the day's kept
 * count in narrow caps dim at the right. The day's lines follow it as
 * siblings, so a long day scrolls under its own head.
 */
export function LogDay({ label, sub, count, children }) {
  return (
    <>
      <div className="mt-log-day">
        <div className="mt-log-day-l">
          <span className="mt-num">{label}</span>
          {sub ? <span className="mt-dim"> {sub}</span> : null}
        </div>
        {count ? <div className="mt-log-day-r">{count}</div> : null}
      </div>
      {children}
    </>
  )
}

export default LogDay
