import FadeImg from './FadeImg.jsx'

// The Observatory identity instrument: an avatar (or a reading — pass the level
// number as `fallbackInitial` with no avatarUrl) inside an SVG progress ring.
// `percent` is XP progress toward the next level, 0–100. Extracted from the old
// conic .level-ring so ProfileView and the profile sheet all
// wear the same orbit. Purely presentational — the accessible progress reading
// lives on the caller's progressbar, so the ring is aria-hidden.
const STROKE = 3

export default function OrbitAvatar({ avatarUrl, fallbackInitial = '?', percent = 0, size = 72 }) {
  // Defensive: percent may arrive NaN from an empty derivation (0 XP, no span).
  const pct = Math.max(0, Math.min(100, Number.isFinite(Number(percent)) ? Number(percent) : 0))
  const half = size / 2
  const r = half - STROKE / 2
  const c = 2 * Math.PI * r
  return (
    <div className="orbit-avatar" style={{ width: size, height: size }}>
      {avatarUrl ? (
        <FadeImg className="orbit-avatar-img" src={avatarUrl} alt="" />
      ) : (
        <div className="orbit-avatar-img orbit-avatar-fallback" style={{ fontSize: Math.max(13, Math.round(size * 0.3)) }}>
          {fallbackInitial}
        </div>
      )}
      <svg className="orbit-ring" viewBox={`0 0 ${size} ${size}`} width={size} height={size} aria-hidden="true">
        <circle className="orbit-ring-track" cx={half} cy={half} r={r} />
        {/* Skip the arc entirely at 0% — a round cap would still paint a dot. */}
        {pct > 0 && (
          <circle
            className="orbit-ring-fill"
            cx={half}
            cy={half}
            r={r}
            strokeDasharray={c}
            strokeDashoffset={c * (1 - pct / 100)}
            transform={`rotate(-90 ${half} ${half})`}
          />
        )}
      </svg>
    </div>
  )
}
