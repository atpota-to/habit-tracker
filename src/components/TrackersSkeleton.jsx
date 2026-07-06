// Skeleton mirroring the instrument panel: one wide hero block (label /
// reading / ruler) above a 2×2 grid of tile bones. Discover passes
// variant="cards" — its content is still a vertical card list, so its
// loading state keeps card-shaped bones instead of the home hero+grid.
export default function TrackersSkeleton({ tiles = 4, variant = 'panel' }) {
  if (variant === 'cards') {
    return (
      <div className="sk-soft" aria-hidden="true">
        {Array.from({ length: 4 }).map((_, i) => (
          <div className="sk-card" key={i} style={{ marginBottom: 10 }}>
            <div className="skel" style={{ height: 12, width: '45%' }} />
            <div className="skel" style={{ height: 10, width: '70%' }} />
          </div>
        ))}
      </div>
    )
  }
  return (
    <div className="sk-soft" aria-hidden="true">
      <div className="sk-card" style={{ marginBottom: 10 }}>
        <div className="skel" style={{ height: 10, width: '55%' }} />
        <div className="skel" style={{ height: 34, width: '40%' }} />
        <div className="skel" style={{ height: 18, width: '100%' }} />
      </div>
      <div className="instr-grid">
        {Array.from({ length: tiles }).map((_, i) => (
          <div className="sk-card" key={i}>
            <div className="skel" style={{ height: 9, width: '70%' }} />
            <div className="skel" style={{ height: 24, width: '50%' }} />
            <div className="skel" style={{ height: 12, width: '100%' }} />
          </div>
        ))}
      </div>
    </div>
  )
}
