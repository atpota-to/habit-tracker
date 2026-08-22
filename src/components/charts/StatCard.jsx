// A single headline number (total / average / streak / …). Presentational — the
// value is computed by the widget renderer.
//
// GRAIN: the one big readout. `.g-hero-num` in the accent, because a stat is by
// definition a DERIVED value (rule 3), with the unit and the caption in the two
// quiet voices. No card, no tint — `color` is accepted for call-site
// compatibility and deliberately ignored (per-substrate colour is retired).
// No top margin of its own: the container owns the gap above every chart body.
export default function StatCard({ value, label, sublabel, color, unit, className }) {
  return (
    <div className={className}>
      <div className="g-inline">
        <span className="g-hero-num g-ac">{value}</span>
        {unit ? <span className="g-label">{unit}</span> : null}
      </div>
      {label ? <div className="g-label g-mt-2">{label}</div> : null}
      {sublabel ? <div className="g-lede">{sublabel}</div> : null}
    </div>
  )
}
