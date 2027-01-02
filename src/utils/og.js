// The picture on a post's card, drawn by the app's own function at /api/og
// (api/og.js):
//
//   ogImageUrl(...)   a PNG card (1200×630) for a challenge / an invite / progress
//                     / a goal / a record / a streak / a referral / a profile,
//                     uploaded as the Bluesky embed's thumbnail.
//
// Same-origin with the frontend, so the client can fetch the PNG without CORS.
// Where the function isn't deployed it 404s and the post goes with no picture.
//
// A link itself is a page's own address (utils/appLink.js#buildAppLink), whose
// preview is that page's (D-44, docs/OG.md). Until 2027-01-01 links went
// through /s, with the card's words in the address; api/share.js still answers
// the ones already out there.

import { appOrigin } from './appLink.js'
import { coarseRoute } from './route.js'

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

// The card's `route` param (D-28 decision 3, P8.6): a coarse copy of a
// workout's STORED public route, which was trimmed before it was written
// (the first and last 500 m cut off), never a track and never a private
// route: pass only fieldPrivacy.js#broadcastRoute's polyline. At most 80
// points at precision 4 (route.js#coarseRoute, which cuts a little more off
// each end so the coarser rounding stays clear of the trim), at most 600
// characters; undefined when the line is malformed or too short, so the
// card draws none. api/og.js bounds what it accepts; `color` (the tracker's
// label id) goes beside it.
export function ogRouteParam(polyline) {
  return coarseRoute(polyline, { maxPoints: 80, precision: 4 }) || undefined
}
