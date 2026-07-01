// A single headline number (total / average / streak / …). Presentational — the
// value is computed by the widget renderer. `--k` accents the figure.
export default function StatCard({ value, label, sublabel, color, unit }) {
  const style = color ? { '--k': color } : undefined
  return (
    <div className="stat-widget" style={style}>
      <div className="stat-widget-val tnum">
        {value}
        {unit ? <span className="stat-widget-unit">{unit}</span> : null}
      </div>
      {label ? <div className="stat-widget-label">{label}</div> : null}
      {sublabel ? <div className="stat-widget-sub tiny muted">{sublabel}</div> : null}
    </div>
  )
}
