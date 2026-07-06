// A tiny accent sparkline of a tracker's own metric (for instrument tiles and
// feed cards). `points` is an array of numbers, oldest→newest; degenerate
// inputs render a quiet baseline. The line is the accent so it tracks the
// scheme — a fixed blue (--color-data) clashed on cool schemes. No end-dot:
// the SVG is width-stretched (preserveAspectRatio:none), which warps a <circle>
// into a triangle at the edge.
export default function MiniSpark({ points = [], height = 20 }) {
  const W = 100
  const H = 24
  const pts = points.filter((n) => Number.isFinite(n))
  let poly = `0,${H - 3} ${W},${H - 3}`
  if (pts.length >= 2) {
    const min = Math.min(...pts)
    const max = Math.max(...pts)
    const span = max - min || 1
    poly = pts
      .map((v, i) => {
        const x = (i / (pts.length - 1)) * W
        const y = H - 3 - ((v - min) / span) * (H - 6)
        return `${x.toFixed(1)},${y.toFixed(1)}`
      })
      .join(' ')
  }
  return (
    <svg
      className="instr-spark"
      width="100%"
      height={height}
      viewBox={`0 0 ${W} ${H}`}
      preserveAspectRatio="none"
      aria-hidden="true"
    >
      <polyline points={poly} fill="none" strokeWidth="1.5" vectorEffect="non-scaling-stroke" />
    </svg>
  )
}
