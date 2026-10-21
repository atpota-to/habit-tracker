// Builders for the app's dynamic Open Graph surfaces (served by Vercel functions
// at /api/og and /s, in api/og.js and api/share.js):
//
//   • ogImageUrl(...)  → a PNG card (1200×630) for a challenge / an invite / progress
//                        / a goal / a record / a streak / a referral / a profile. Used as the
//                        Bluesky embed thumbnail (uploaded as a blob) and as the
//                        og:image on share landing pages.
//   • shareUrl(...)    → a /s landing page that serves route-specific og:*/twitter:*
//                        meta (so pasted links unfurl anywhere) then redirects a
//                        human into the app, preserving the ?ref= referral code.
//
// Everything is same-origin with the frontend, so the client can fetch the PNG
// (to upload as a thumb) without CORS. Degrades gracefully: if the functions
// aren't deployed the image/landing just 404 and callers fall back (no thumb,
// plain link).

import { appOrigin } from './appLink.js'

function qs(params = {}) {
  const usp = new URLSearchParams()
  for (const [k, v] of Object.entries(params)) if (v != null && v !== '') usp.set(k, String(v))
  return usp.toString()
}

// A dynamic OG card image URL. `kind` picks the card's label; the rest are
// the display fields (title, subtitle, value, unit, handle). api/og.js still
// accepts and ignores `hue` from older links.
export function ogImageUrl(params = {}) {
  return `${appOrigin()}/api/og?${qs(params)}`
}

// A share landing URL that unfurls (og meta) and redirects into the app. `ref`
// is the referrer code; `params` are the same display fields the og image uses
// (so the landing can build the matching og:image) plus an optional `to` path.
export function shareUrl({ ref, ...params } = {}) {
  return `${appOrigin()}/s?${qs({ ...params, ref: ref ? String(ref).replace(/^@/, '') : undefined })}`
}
