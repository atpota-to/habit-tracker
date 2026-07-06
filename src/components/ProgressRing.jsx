// Circular progress indicator. `value` is 0..1. Optional centered children.
export default function ProgressRing({ value = 0, size = 54, stroke = 5, color, children }) {
  const v = Math.max(0, Math.min(1, value || 0))
  const r = (size - stroke) / 2
  const c = 2 * Math.PI * r
  const offset = c * (1 - v)
  // `color` overrides the fill via its OWN var — never --k, which is the kind
  // tint and must not paint progress (docs/observatory.md). Default: accent.
  const style = color ? { width: size, height: size, '--ring-color': color } : { width: size, height: size }
  return (
    <div className="ring-wrap" style={style}>
      <svg width={size} height={size}>
        <circle className="ring-track" cx={size / 2} cy={size / 2} r={r} strokeWidth={stroke} />
        <circle
          className="ring-fill"
          cx={size / 2}
          cy={size / 2}
          r={r}
          strokeWidth={stroke}
          strokeDasharray={c}
          strokeDashoffset={offset}
        />
      </svg>
      {children != null && <div className="ring-center">{children}</div>}
    </div>
  )
}
