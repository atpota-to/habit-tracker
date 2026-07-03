// Category distribution for a List/choice tracker: one horizontal bar per
// choice label, sized by count, with the count + percentage. Presentational —
// `data` = [{ label, count, pct }] (pct is a 0..1 fraction) from
// analytics.distributionByChoice. `--k` accents the fills.
export default function DistributionChart({ data = [], color }) {
  const style = color ? { '--k': color } : undefined
  if (!data.length) {
    return <div className="widget-empty tiny muted">No choices logged yet.</div>
  }
  const top = data.reduce((m, d) => Math.max(m, d.count), 0) || 1
  return (
    <div className="distn" style={style}>
      {data.map((d) => (
        <div className="distn-row" key={d.label}>
          <div className="distn-label truncate" title={d.label}>
            {d.label}
          </div>
          <div className="distn-track">
            <div className="distn-fill" style={{ width: `${(d.count / top) * 100}%` }} />
          </div>
          <div className="distn-count tnum">
            {d.count}
            <span className="distn-pct tiny muted">{Math.round(d.pct * 100)}%</span>
          </div>
        </div>
      ))}
    </div>
  )
}
