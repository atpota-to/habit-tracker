// A target's address in a Bluesky app (D-72), from Aturi's catalogue
// (@aturi.to/waypoints): the one file that imports it. The catalogue is 15 kB
// with every Atmosphere app in it, so only what is loaded when it is needed
// imports this: the list (screens/bluesky/AppSheet.jsx) and, for an account
// with an app picked, app/bluesky.js#readyLinks. Never the shell.
//
// PURE: no React, no store, no network. Asserted by scripts/check-bsky-apps.mjs.
import { WAYPOINT_DESTINATIONS_DATA, getComposeIntentUrl } from '@aturi.to/waypoints'
import { BSKY_APPS } from '../constants/bskyApps.js'

const BSKY_POST = 'app.bsky.feed.post'

/**
 * `target` (utils/bskyApps.js) in the app called `id`: an https address, or
 * null where there is none (an app not on the list, a target that names
 * nothing, one the app can't open).
 */
export function bskyAppUrl(id, target) {
  const app = BSKY_APPS.some((a) => a.id === id) ? WAYPOINT_DESTINATIONS_DATA[id] : null
  if (!app || !target) return null
  if (target.kind === 'compose') return String(target.text || '').trim() ? getComposeIntentUrl(app, target.text) || null : null
  const handle = String(target.handle || '').replace(/^@/, '').trim()
  if (target.kind === 'profile') {
    const who = handle || target.did
    return who && app.supportedTypes.includes('profile') ? app.getUrl(encodeURIComponent(who)) : null
  }
  if (target.kind === 'post') {
    const m = /^at:\/\/([^/]+)\/([^/]+)\/([^/?#]+)$/.exec(String(target.uri || ''))
    if (!m || m[2] !== BSKY_POST || !app.supportedTypes.includes('post')) return null
    return app.getUrl(encodeURIComponent(handle || m[1]), BSKY_POST, encodeURIComponent(m[3]))
  }
  return null
}

/** The apps of the list that can open `target`: [{ id, name, url }]. */
export const bskyAppsFor = (target) => BSKY_APPS.map((a) => ({ ...a, url: bskyAppUrl(a.id, target) })).filter((a) => a.url)
