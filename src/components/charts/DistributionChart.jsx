// Category distribution for a List/choice tracker: one horizontal bar per
// choice label, sized by count, with the count + percentage. Presentational —
// `data` = [{ label, count, pct }] (pct is a 0..1 fraction) from
// analytics.distributionByChoice. `--k` accents the fills. Optional `valueKey`
// (default 'count') sizes bars by another field and `format` renders the
// reading (e.g. valueKey 'seconds' + formatDuration for a Time tracker's
// durationByCategory rows, whose null label = uncategorized).
export default function DistributionChart({ data = [], color, valueKey = 'count', format }) {
  const style = color ? { '--k': color } : undefined
  if (!data.length) {
    return <div className="widget-empty tiny muted">No choices logged yet.</div>
  }
  const top = data.reduce((m, d) => Math.max(m, Number(d[valueKey]) || 0), 0) || 1
  return (
    <div className="distn" style={style}>
      {data.map((d, i) => (
        // display:contents (in CSS) drops this wrapper so its cells join the one
        // shared .distn grid — the value/percent columns then size to the widest
        // row and every bar track starts and ends at the same x.
        <div className="distn-row" key={d.label ?? `uncategorized-${i}`}>
          <div className="distn-label truncate" title={d.label ?? 'Uncategorized'}>
            {d.label ?? 'Uncategorized'}
          </div>
          <div className="distn-track">
            <div className="distn-fill" style={{ width: `${((Number(d[valueKey]) || 0) / top) * 100}%` }} />
          </div>
          <div className="distn-count tnum">{format ? format(d[valueKey]) : d[valueKey]}</div>
          <div className="distn-pct tnum">{Math.round(d.pct * 100)}%</div>
        </div>
      ))}
    </div>
  )
}
