// The Bluesky app the account picked (D-72: an id of constants/bskyApps.js,
// or null for the list each time), for a control that opens something there:
// what makes its addresses is loaded ahead, so the press can open it at once
// (app/bluesky.js). `need` false while the control isn't on screen.
import { useEffect } from 'react'
import { readyLinks } from '../app/bluesky.js'
import { useTrackers } from '../state/trackerStore.js'
import { bskyAppOf } from '../utils/bskyApps.js'

export function useBskyApp(need = true) {
  const { settings } = useTrackers()
  const app = bskyAppOf(settings?.value)
  const load = need && !!app
  useEffect(() => {
    if (load) readyLinks()
  }, [load])
  return app
}
