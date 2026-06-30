// Minimal sparkline. `points` are numbers (oldest→newest). Optional `goal` line.
// Stretches to its container width; strokes stay crisp via non-scaling-stroke.
export default function Sparkline({ points = [], goal, color, height = 40 }) {
  const W = 100
  const H = height
  const pad = 4
  if (!points.length) {
    return <svg className="spark" viewBox={`0 0 ${W} ${H}`} preserveAspectRatio="none" style={{ height }} />
  }
  const lo = Math.min(...points, goal != null ? goal : Infinity)
  const hi = Math.max(...points, goal != null ? goal : -Infinity)
  const range = hi - lo || 1
  const x = (i) => (points.length === 1 ? W / 2 : pad + (i / (points.length - 1)) * (W - 2 * pad))
  const y = (v) => H - pad - ((v - lo) / range) * (H - 2 * pad)
  const line = points.map((v, i) => `${x(i).toFixed(2)},${y(v).toFixed(2)}`).join(' ')
  const area = `${x(0).toFixed(2)},${(H - pad).toFixed(2)} ${line} ${x(points.length - 1).toFixed(2)},${(H - pad).toFixed(2)}`
  const style = color ? { height, '--k': color } : { height }
  return (
    <svg className="spark" viewBox={`0 0 ${W} ${H}`} preserveAspectRatio="none" style={style}>
      <polygon className="spark-area" points={area} />
      <polyline className="spark-line" points={line} vectorEffect="non-scaling-stroke" />
      {goal != null && (
        <line className="spark-goal" x1={pad} x2={W - pad} y1={y(goal)} y2={y(goal)} vectorEffect="non-scaling-stroke" />
      )}
    </svg>
  )
}
