// Effective profile resolution. The app's custom profile record
// (to.atpota.tracker.profile) takes precedence per-field over the user's Bluesky
// profile (surfaced through the session), so a user with no Bluesky profile still
// has a real identity and a user who imported/edited theirs sees their own values.
// Pure — the blob refs are resolved to URLs separately (useAvatarUrl).

// Grapheme/char caps mirror the lexicon (and app.bsky.actor.profile).
export const DISPLAY_NAME_MAX = 64
export const BIO_MAX = 256

// profileValue: the custom record `value` (or null). session: { handle,
// displayName, avatar, description? } from useAuth, or someone's Bluesky
// profile (bskyService.getProfiles). Every field falls back on its own: the
// custom bio wins, else the Bluesky one. Returns display-ready fields plus the raw
// avatar/banner blob refs (resolve with useAvatarUrl) and the Bluesky avatar URL
// used as the avatar fallback.
export function effectiveProfile(profileValue, session) {
  const v = profileValue || {}
  const handle = session?.handle || ''
  return {
    hasCustom: !!(profileValue && Object.keys(profileValue).length),
    handle,
    displayName: v.displayName || session?.displayName || handle || '',
    description: v.description || session?.description || '',
    avatarBlob: v.avatar || null,
    bannerBlob: v.banner || null,
    bskyAvatarUrl: session?.avatar || null,
  }
}
