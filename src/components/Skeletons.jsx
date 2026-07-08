// Reusable skeleton bones. Each mirrors the real component's box model so the
// swap to content doesn't shift layout — same avatar sizes, same row padding,
// same gaps. The shimmer + colors live in CSS (`.skel`, 60-skeleton.css).

import { SHOW_PROFILE_BANNER } from '../constants/features.js'

export function SkLine({ w = '100%', h = 12, style }) {
  return <div className="skel" style={{ width: w, height: h, ...style }} />
}

export function SkCircle({ size = 38, style }) {
  return <div className="skel" style={{ width: size, height: size, borderRadius: '50%', flex: 'none', ...style }} />
}

// Profile identity header: a solid banner placeholder (same 3:1 box the real
// banner reserves) + avatar + name/handle/counts lines.
export function ProfileHeaderSkeleton() {
  return (
    <div className="stack gap-16 sk-soft" aria-hidden="true">
      {SHOW_PROFILE_BANNER && <div className="profile-banner" />}
      <div className="profile-head">
        <SkCircle size={64} />
        <div className="profile-ident stack" style={{ gap: 8 }}>
          <SkLine w="55%" h={16} />
          <SkLine w="35%" h={11} />
          <SkLine w="30%" h={11} style={{ marginTop: 2 }} />
        </div>
      </div>
      <div className="profile-counts">
        <div className="profile-count">
          <SkLine w="40%" h={16} />
          <SkLine w="60%" h={9} style={{ marginTop: 4 }} />
        </div>
        <div className="profile-count">
          <SkLine w="40%" h={16} />
          <SkLine w="60%" h={9} style={{ marginTop: 4 }} />
        </div>
      </div>
    </div>
  )
}

// Activity feed rows (mirrors FeedActivityCard's head + one text line).
export function FeedRowsSkeleton({ rows = 4 }) {
  return (
    <div className="feed-list sk-soft" aria-hidden="true">
      {Array.from({ length: rows }).map((_, i) => (
        <div className="activity-card activity-skel" key={i}>
          <div className="activity-head">
            <SkCircle size={34} />
            <div className="grow stack" style={{ gap: 6 }}>
              <SkLine w="40%" h={10} />
              <SkLine w="25%" h={9} />
            </div>
          </div>
          <SkLine w="70%" h={10} style={{ marginTop: 12 }} />
        </div>
      ))}
    </div>
  )
}

// Followers/Following rows (mirrors PersonRow).
export function PeopleRowsSkeleton({ rows = 4 }) {
  return (
    <div className="people-list sk-soft" aria-hidden="true">
      {Array.from({ length: rows }).map((_, i) => (
        <div className="people-row" key={i}>
          <SkCircle size={32} />
          <div className="grow stack" style={{ gap: 6 }}>
            <SkLine w="45%" h={10} />
            <SkLine w="30%" h={9} />
          </div>
        </div>
      ))}
    </div>
  )
}

// Leaderboard rows (mirrors LeaderboardView's lb-row: rank + avatar + name + xp).
export function LeaderboardSkeleton({ rows = 8 }) {
  return (
    <div className="leaderboard sk-soft" aria-hidden="true">
      {Array.from({ length: rows }).map((_, i) => (
        <div className="lb-row" key={i}>
          <div className="lb-rank">
            <SkLine w={16} h={16} style={{ margin: '0 auto', borderRadius: 6 }} />
          </div>
          <SkCircle size={36} />
          <div className="grow stack" style={{ gap: 6 }}>
            <SkLine w="40%" h={11} />
            <SkLine w="25%" h={9} />
          </div>
          <SkLine w={44} h={14} style={{ borderRadius: 999 }} />
        </div>
      ))}
    </div>
  )
}
