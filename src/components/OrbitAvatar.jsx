import Avatar from './grain/Avatar.jsx'

// RETIRED as an instrument, kept as an export so nothing breaks mid-conversion.
//
// The Observatory's orbit ring (an SVG progress arc wrapped around a circular
// avatar) is gone: Grain has no rings, no circles and no glow, and XP progress
// is stated as a number and a Progress bar instead of drawn around a portrait.
// This now renders Grain's square, hairline-bordered <Avatar>.
//
// The prop signature is unchanged on purpose — `percent` is accepted and
// deliberately ignored, so a caller that still passes it keeps compiling.
export default function OrbitAvatar({ avatarUrl, fallbackInitial = '?', percent, size = 72 }) {
  void percent
  return <Avatar src={avatarUrl} name={fallbackInitial} size={size} />
}
