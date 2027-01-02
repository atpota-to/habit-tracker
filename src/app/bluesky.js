// Opening something in a Bluesky app (D-72): a profile, a post, or a post
// still to be written (the targets are utils/bskyApps.js's). With an app
// picked in Settings it opens there; else the list of them comes up
// (screens/bluesky/AppSheet.jsx, the overlay 'bskyApps').
//
// A browser opens a new window only inside the press that asked for it, so an
// address is never waited for: the catalogue that makes it is loaded ahead
// (readyLinks, asked for by hooks/useBskyApp.js where such a control is on
// screen and an app is picked). Pressed before it is here, or where it didn't
// come, the list opens, which is never wrong.
import { bskyAppOf } from '../utils/bskyApps.js'
import { loadChunk } from '../utils/chunkFiles.js'
import { getTrackerState } from '../state/trackerStore.js'
import { openBskyApps } from './overlays.js'

let links = null
let asked = null

/** Load what makes the addresses; resolves once it is here, or has failed (the next call asks again). */
export function readyLinks() {
  asked ||= loadChunk(() => import('../utils/bskyLinks.js'))
    .then((m) => {
      links = m
    })
    .catch(() => {
      asked = null
    })
  return asked
}

/**
 * Open `target` in the app picked, or ask which. `onOpened` is told when it
 * has gone to an app (a composer then closes: its words are over there).
 */
export function openOnBluesky(target, { onOpened = null } = {}) {
  const app = bskyAppOf(getTrackerState().settings?.value)
  const url = app && links ? links.bskyAppUrl(app, target) : null
  if (!url) {
    openBskyApps(target, { onOpened })
    return
  }
  window.open(url, '_blank', 'noopener,noreferrer')
  onOpened?.()
}
