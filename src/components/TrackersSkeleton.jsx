import Skeleton from './mt/Skeleton.jsx'

// The loading state of the WEEK MULTITRACK (docs/multitrack.md §G "Tracks",
// Week.dc.html): the 28px ruler, then one lane per track — bones at the real
// heights, in the real grid, so nothing shifts when the data arrives.
//
// It reuses the timeline's own classes rather than inventing skeleton
// geometry, which is what keeps it honest: if the lane height or the label
// column changes in m20-timeline.css, this moves with it.
//
// `lanes` is how many tracks to pretend; `variant="cards"` is the flat list
// shape a discovery/feed surface loads into (no lanes, just rows).
export default function TrackersSkeleton({ lanes = 6, tiles, variant = 'panel' }) {
  const n = Math.max(1, Number(tiles ?? lanes) || 6)

  if (variant === 'cards') {
    return (
      <div className="mt-skel mt-group" aria-hidden="true">
        {Array.from({ length: n }, (_, i) => (
          <div key={i} className="mt-row">
            <Skeleton w={84} />
            <Skeleton w="52%" />
            <span />
          </div>
        ))}
      </div>
    )
  }

  return (
    <div className="mt-tl" aria-hidden="true">
      <div className="mt-tl-ruler">
        <div className="mt-tl-ruler-l">
          <Skeleton w={34} h={8} />
        </div>
        <div className="mt-tl-grid" style={{ gridTemplateColumns: 'repeat(7, minmax(0, 1fr))' }}>
          {Array.from({ length: 7 }, (_, i) => (
            <div key={i} className="mt-tl-ruler-c">
              <Skeleton w={22} h={8} />
            </div>
          ))}
        </div>
      </div>

      {Array.from({ length: n }, (_, i) => (
        <div key={i} className="mt-track">
          <div className="mt-track-label">
            <span className="mt-track-name">
              <Skeleton w={10} h={10} />
              <Skeleton w={i % 2 ? 44 : 58} h={9} />
            </span>
            <span className="mt-track-read">
              <Skeleton w={i % 3 ? 52 : 38} h={8} />
            </span>
          </div>
          {/* The lane's bones stand where the marks will: one short block per
              day, at the height the bar or clip takes. */}
          <div className="mt-lane">
            {Array.from({ length: 7 }, (_, d) => (
              <span
                key={d}
                className="mt-skel-bone"
                style={{
                  position: 'absolute',
                  left: `calc(${(d / 7) * 100}% + 6px)`,
                  width: `calc(${(1 / 7) * 100}% - 12px)`,
                  bottom: 14,
                  height: 10 + ((i + d) % 4) * 9,
                }}
              />
            ))}
          </div>
        </div>
      ))}
    </div>
  )
}
