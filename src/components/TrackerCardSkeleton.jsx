// Loading skeleton mirroring a tracker card's layout (title, meta, action row).
export default function TrackerCardSkeleton() {
  return (
    <div className="card stack" aria-hidden="true">
      <div className="skeleton" style={{ height: 18, width: '55%' }} />
      <div className="skeleton" style={{ height: 12, width: '80%' }} />
      <div className="skeleton" style={{ height: 36, width: '100%' }} />
    </div>
  )
}
