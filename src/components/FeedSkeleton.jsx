// Skeleton mirroring the feed (a day label + a few rows).
export default function FeedSkeleton({ rows = 6 }) {
  return (
    <div className="feed sk-soft" aria-hidden="true">
      <div>
        <div className="skel" style={{ height: 14, width: 80, marginBottom: 12 }} />
        <div className="stack" style={{ gap: 4 }}>
          {Array.from({ length: rows }).map((_, i) => (
            <div className="row" style={{ gap: 12, padding: '8px 0' }} key={i}>
              <div className="skel sk-circle" />
              <div className="grow stack" style={{ gap: 6 }}>
                <div className="skel" style={{ height: 12, width: '50%' }} />
                <div className="skel" style={{ height: 9, width: '30%' }} />
              </div>
              <div className="skel" style={{ height: 20, width: 52, borderRadius: 999 }} />
            </div>
          ))}
        </div>
      </div>
    </div>
  )
}
