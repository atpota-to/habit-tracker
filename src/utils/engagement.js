// Engagement gates — who may like/comment on a tracker (and its entries) on the
// app's social surfaces. A per-tracker `engagement` field overrides the account-
// wide default (preferences.defaultEngagement); absent on both → 'everyone'.
//
// Advisory/discoverability, mirroring `visibility`: the client hides the
// like/reply affordances a viewer isn't allowed to use, and the AppView applies
// the same rule at its read surfaces. This is NOT access control — all PDS
// records are world-readable on the firehose. Pure module (no imports), so it's
// trivially testable and reused by the store, feed, and settings UI.

export const ENGAGEMENT_MODES = ['everyone', 'followers', 'following', 'mutuals', 'nobody']
export const DEFAULT_ENGAGEMENT = 'everyone'

// Picker options, permissive → restrictive.
export const ENGAGEMENT_OPTIONS = [
  { value: 'everyone', label: 'Everyone', help: 'Anyone can like or comment.' },
  { value: 'followers', label: 'Followers', help: 'Only accounts that follow you.' },
  { value: 'following', label: 'People you follow', help: 'Only accounts you follow.' },
  { value: 'mutuals', label: 'Mutuals', help: 'Only people you follow who follow you back.' },
  { value: 'nobody', label: 'No one', help: 'Turn off likes and comments entirely.' },
]

const LABELS = Object.fromEntries(ENGAGEMENT_OPTIONS.map((o) => [o.value, o.label]))
export function engagementLabel(mode) {
  return LABELS[mode] || LABELS.everyone
}

const norm = (m) => (ENGAGEMENT_MODES.includes(m) ? m : null)

// The effective gate for a tracker: its own `engagement` if set, else the owner's
// account-wide default, else 'everyone'. `tracker` may be a store record
// ({ value }) or a raw record; `defaultMode` is preferences.defaultEngagement.
export function effectiveEngagement(tracker, defaultMode) {
  const own = norm(tracker?.value?.engagement ?? tracker?.engagement)
  if (own) return own
  return norm(defaultMode) || DEFAULT_ENGAGEMENT
}

// Can `viewerDid` engage (like/comment) with a tracker owned by `ownerDid` under
// `mode`? `rel` = { viewerFollowsOwner, ownerFollowsViewer } (booleans; either
// may be null/undefined when the relationship can't be determined — e.g. the
// AppView is undeployed). The owner can always engage with their own tracker.
// following/mutuals need the owner→viewer edge, only knowable from the AppView;
// when it's unknown we DENY (fail-safe for a gate) rather than leak engagement.
export function canEngage({ ownerDid, viewerDid, mode = DEFAULT_ENGAGEMENT, rel = null }) {
  const m = norm(mode) || DEFAULT_ENGAGEMENT
  if (!viewerDid) return m === 'everyone' // logged-out: only fully-open trackers
  if (ownerDid && viewerDid === ownerDid) return true
  if (m === 'everyone') return true
  if (m === 'nobody') return false
  const viewerFollowsOwner = rel?.viewerFollowsOwner === true
  const ownerFollowsViewer = rel?.ownerFollowsViewer === true
  if (m === 'followers') return viewerFollowsOwner
  if (m === 'following') return ownerFollowsViewer
  if (m === 'mutuals') return viewerFollowsOwner && ownerFollowsViewer
  return true
}

// Whether deciding a gate needs the owner→viewer follow edge (only knowable from
// the AppView) — the client uses this to decide if it must fetch the relationship
// before rendering engagement affordances.
export function needsOwnerEdge(mode) {
  return mode === 'following' || mode === 'mutuals'
}

// A short, viewer-facing reason a gated surface is closed (for a gentle note).
export function engagementBlockedReason(mode) {
  switch (norm(mode)) {
    case 'followers':
      return 'Only followers can respond here.'
    case 'following':
      return 'Only people the owner follows can respond here.'
    case 'mutuals':
      return 'Only mutuals can respond here.'
    case 'nobody':
      return 'Responses are turned off here.'
    default:
      return ''
  }
}

/**
 * An item's like count with your own fresh tap folded in, before the AppView
 * has indexed it: `{ liked, count }`. `liked` is whether your local likes
 * (the store's `likes` records) hold one for `uri` (default `item.uri`); the
 * count adds it, or takes back the AppView's `likedByMe`, so a like or an
 * unlike shows at once and never counts twice. `item` carries the AppView's
 * `likeCount` and `likedByMe` (a feed item, or `loadEngagement`'s result).
 */
export function likeCountWithLocal(item, likes, uri = item?.uri) {
  const liked = !!uri && (likes || []).some((l) => l?.value?.subject === uri)
  const delta = (liked ? 1 : 0) - (item?.likedByMe ? 1 : 0)
  return { liked, count: Math.max(0, (Number(item?.likeCount) || 0) + delta) }
}
