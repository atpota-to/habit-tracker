// Skeleton mirroring the tracker grid (icon + title + body block per card).
export default function TrackersSkeleton({ count = 4 }) {
  return (
    <div className="tracker-grid" aria-hidden="true">
      {Array.from({ length: count }).map((_, i) => (
        <div className="sk-card" key={i}>
          <div className="sk-row">
            <div className="skel sk-circle" />
            <div className="grow stack" style={{ gap: 6 }}>
              <div className="skel" style={{ height: 13, width: '60%' }} />
              <div className="skel" style={{ height: 10, width: '35%' }} />
            </div>
          </div>
          <div className="skel" style={{ height: 46, width: '100%' }} />
        </div>
      ))}
    </div>
  )
}
