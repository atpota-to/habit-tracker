// Engagement gates: who may like and reply to a tracker (and its entries) on
// the app's social surfaces.
//
// A tracker carries its mode explicitly in its own `engagement` field,
// because other people's clients can't read the owner's preferences: a
// viewer applies the tracker's field, and a tracker without one is open to
// everyone (`effectiveEngagement`). The account default
// (preferences.defaultEngagement) is what a NEW tracker is stamped with
// (trackerStore.createTracker), what tracker settings mark as "your default",
// and what "Use it for all" stamps onto every tracker (applyEngagementToAll);
// it never reaches a viewer by itself. Saving a tracker's settings stamps the
// mode chosen (`engagementToSave`), never "inherit".
//
// Advisory/discoverability, mirroring `visibility`: the client hides the
// like/reply affordances a viewer isn't allowed to use, and the AppView applies
// the same rule at its read surfaces. This is NOT access control: all PDS
// records are world-readable on the firehose. Pure module (no imports), so it's
// trivially testable and reused by the store, feed, and settings UI.

export const ENGAGEMENT_MODES = ['everyone', 'followers', 'following', 'mutuals', 'nobody']
export const DEFAULT_ENGAGEMENT = 'everyone'

// Picker options, permissive → restrictive. A gate applies from the moment
// it is set: likes and replies a tracker already has stay (they are records
// in other people's repos), so no line promises they go.
export const ENGAGEMENT_OPTIONS = [
  { value: 'everyone', label: 'Everyone', help: 'Anyone can like or reply.' },
  { value: 'followers', label: 'Followers', help: 'Only accounts that follow you.' },
  { value: 'following', label: 'People you follow', help: 'Only accounts you follow.' },
  { value: 'mutuals', label: 'Mutuals', help: 'Only people you follow who follow you back.' },
  { value: 'nobody', label: 'No one', help: 'No new likes or replies. Ones already given stay.' },
]

const LABELS = Object.fromEntries(ENGAGEMENT_OPTIONS.map((o) => [o.value, o.label]))
export function engagementLabel(mode) {
  return LABELS[mode] || LABELS.everyone
}

const norm = (m) => (ENGAGEMENT_MODES.includes(m) ? m : null)

// The gate every viewer applies to a tracker: its own `engagement`, else
// 'everyone' (a viewer can't read the owner's account default, so a tracker
// without the field is open). `tracker` may be a store record ({ value }), a
// raw record or a feed item. Owners read the same answer, so their settings
// never show a mode their viewers don't apply.
export function effectiveEngagement(tracker) {
  return norm(tracker?.value?.engagement ?? tracker?.engagement) || DEFAULT_ENGAGEMENT
}

// What a tracker's settings save for a choice: the mode itself, stamped
// explicitly (an unknown or empty choice is 'everyone', as viewers read it).
export function engagementToSave(mode) {
  return norm(mode) || DEFAULT_ENGAGEMENT
}

// The five modes as a picker's options, the account default marked
// ("Followers · your default"), permissive to restrictive.
export function engagementOptions(defaultMode) {
  const def = norm(defaultMode) || DEFAULT_ENGAGEMENT
  return ENGAGEMENT_OPTIONS.map((o) => ({ value: o.value, label: o.value === def ? `${o.label} · your default` : o.label }))
}

// Can `viewerDid` engage (like/comment) with a tracker owned by `ownerDid` under
// `mode`? `rel` = { viewerFollowsOwner, ownerFollowsViewer } (booleans; either
// may be null/undefined when the relationship can't be determined — e.g. the
// AppView is undeployed). The owner can always engage with their own tracker.
// following/mutuals need the owner→viewer edge, only knowable from the AppView;
// when it's unknown we DENY (fail-safe for a gate) rather than leak engagement.
// Signed out (no viewer) nobody can: a like or a reply is a record in your own
// repo, so it needs an account whatever the mode (P6.19's public pages).
export function canEngage({ ownerDid, viewerDid, mode = DEFAULT_ENGAGEMENT, rel = null }) {
  const m = norm(mode) || DEFAULT_ENGAGEMENT
  if (!viewerDid) return false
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

// Whether deciding a gate needs YOUR follow of the owner (the store's own
// follows, hooks/useOwnRecords).
export function needsViewerEdge(mode) {
  return mode === 'followers' || mode === 'mutuals'
}

// Until the store has read your follows (a failed first load holds none),
// not following someone proves nothing: a gate that needs your follow says
// what waits and why, in one sentence (FOLLOWS_UNKNOWN, the line under a card
// or a thread), and Follow says why it waits (FOLLOW_WAITS, its toast). 'wait'
// says nothing: it lands soon.
export const FOLLOWS_UNKNOWN = {
  failed: 'Likes and replies wait for who you follow, which couldn’t be loaded.',
  offline: 'Likes and replies wait for who you follow, which loads when you’re back online.',
}
export const FOLLOW_WAITS = {
  failed: 'Who you follow couldn’t be loaded.',
  offline: 'Who you follow loads when you’re back online.',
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

// What a list of likes is of, worked out once a list: a feed asks about every
// entry in it. The store never changes a list in place, it makes a new one.
const likedIn = new WeakMap()
function likedSubjects(likes) {
  if (!Array.isArray(likes)) return null
  let set = likedIn.get(likes)
  if (!set) likedIn.set(likes, (set = new Set(likes.map((l) => l?.value?.subject))))
  return set
}

/**
 * An item's like count with your own fresh tap folded in, before the AppView
 * has indexed it: `{ liked, count }`. `liked` is whether your local likes
 * (the store's `likes` records) hold one for `uri` (default `item.uri`); the
 * count adds it, or takes back the AppView's `likedByMe`, so a like or an
 * unlike shows at once and never counts twice. `item` carries the AppView's
 * `likeCount` and `likedByMe` (a feed item, or `loadEngagement`'s result).
 * `known` false (the store hasn't read your likes yet: a failed first load
 * holds none, hooks/useOwnRecords) takes the AppView's `likedByMe` as yours,
 * rather than read a missing local like as an unlike, unless `unliked` (the
 * subjects you took back this session, hooks/useUnliked) holds `uri`.
 */
export function likeCountWithLocal(item, likes, uri = item?.uri, { known = true, unliked = null } = {}) {
  const theirs = !known && !!item?.likedByMe && !unliked?.has(uri)
  const liked = !!uri && (likedSubjects(likes)?.has(uri) || theirs)
  const delta = (liked ? 1 : 0) - (item?.likedByMe ? 1 : 0)
  return { liked, count: Math.max(0, (Number(item?.likeCount) || 0) + delta) }
}
