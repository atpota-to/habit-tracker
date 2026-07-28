// Reusable skeleton bones. GRAIN skeletons are hairline ROWS at the real unit
// heights (1u read-only, 2u interactive) with a gentle opacity breathe — never a
// shimmer sweep, never blurred mist. Each block mirrors the row rhythm of the
// content it stands in for, so the swap to real data never shifts the layout.

import Skeleton from './grain/Skeleton.jsx'
import { List } from './grain/Row.jsx'
import { SHOW_PROFILE_BANNER } from '../constants/features.js'

export function SkLine({ w = '100%', h = 12, style }) {
  return <Skeleton w={w} h={h} style={style} />
}

// A square bone (the name is historical — circles are reserved for tap dots and
// pulse rings; avatars are squares in Grain).
export function SkCircle({ size = 38, style }) {
  return <Skeleton w={size} h={size} style={{ flex: 'none', ...style }} />
}

// Profile identity header: the banner box (same 3:1-ish block the real banner
// reserves), a 4u identity row, then the stat strip.
export function ProfileHeaderSkeleton() {
  return (
    <div className="g-skel--soft" aria-hidden="true">
      {SHOW_PROFILE_BANNER && <SkLine w="100%" h={112} />}
      <div className="g-u4 g-u--top">
        <div className="g-row">
          <span className="g-inline g-grow">
            <SkCircle size={48} />
            <span className="g-grow">
              <SkLine w="55%" h={14} />
              <div className="g-mt-2">
                <SkLine w="35%" h={10} />
              </div>
            </span>
          </span>
        </div>
      </div>
      <div className="g-u2">
        <div className="g-row">
          <SkLine w={54} h={12} />
          <SkLine w={54} h={12} />
          <SkLine w={54} h={12} />
          <SkLine w={54} h={12} />
        </div>
      </div>
    </div>
  )
}

// Activity feed rows: one 2u row per item (avatar, telemetry line, value).
export function FeedRowsSkeleton({ rows = 4 }) {
  return (
    <List className="g-skel--soft" aria-hidden="true">
      {Array.from({ length: rows }).map((_, i) => (
        <div className="g-u2" key={i}>
          <div className="g-row">
            <span className="g-inline g-grow">
              <SkCircle size={28} />
              <span className="g-grow">
                <SkLine w={`${40 + ((i * 11) % 26)}%`} h={11} />
                <div className="g-mt-2">
                  <SkLine w="26%" h={9} />
                </div>
              </span>
            </span>
            <SkLine w={38} h={11} />
          </div>
        </div>
      ))}
    </List>
  )
}

// Followers / Following rows.
export function PeopleRowsSkeleton({ rows = 4 }) {
  return (
    <List className="g-skel--soft" aria-hidden="true">
      {Array.from({ length: rows }).map((_, i) => (
        <div className="g-u2" key={i}>
          <div className="g-row">
            <span className="g-inline g-grow">
              <SkCircle size={28} />
              <SkLine w={`${34 + ((i * 9) % 22)}%`} h={11} />
            </span>
            <SkLine w={56} h={11} />
          </div>
        </div>
      ))}
    </List>
  )
}

// Leaderboard rows: rank, avatar, name, XP.
export function LeaderboardSkeleton({ rows = 8 }) {
  return (
    <List className="g-skel--soft" aria-hidden="true">
      {Array.from({ length: rows }).map((_, i) => (
        <div className="g-u2" key={i}>
          <div className="g-row">
            <span className="g-inline g-grow">
              <SkLine w={16} h={11} />
              <SkCircle size={28} />
              <SkLine w={`${32 + ((i * 7) % 20)}%`} h={11} />
            </span>
            <SkLine w={44} h={11} />
          </div>
        </div>
      ))}
    </List>
  )
}
