// The Bluesky apps' own marks (D-70), from Aturi's catalogue: SVG strings
// that draw in currentColor. Named one by one, so the build takes only these;
// Anisota's alone is 34 kB, so nothing but the list's sheet
// (screens/bluesky/AppSheet.jsx, its own chunk) imports this file. An app
// added to constants/bskyApps.js gets its mark here
// (scripts/check-bsky-apps.mjs says when it hasn't).
import { anisotaIconSvg, blackskyIconSvg, blueskyIconSvg, deerIconSvg, muIconSvg, northskyIconSvg, witchskyIconSvg } from '@aturi.to/waypoints/icons'

export const MARKS = Object.freeze({
  bluesky: blueskyIconSvg,
  anisota: anisotaIconSvg,
  blacksky: blackskyIconSvg,
  deer: deerIconSvg,
  mu: muIconSvg,
  northsky: northskyIconSvg,
  witchsky: witchskyIconSvg,
})
