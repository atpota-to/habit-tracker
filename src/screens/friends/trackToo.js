// "Track this too": make your own copy of someone's public tracker (spec §6
// D15, data-map §3.4, D-20). The copy takes the setup and none of their
// entries (utils/trackerPage.js#foreignCopy drops their sharing and
// who-can-reply choices and resets project steps), starts with your default
// visibility, and names where it came from (`source`), which is how the
// screens know you already have it.
import { copyTracker, getDefaultVisibility } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { openTracker } from '../../app/nav.js'
import { TRACKER_SUBSTRATES } from '../../services/trackerService.js'
import { foreignCopy } from '../../utils/trackerPage.js'

const busy = new Set()

/** Copy a discovery row (`{ uri, did, handle, kind, name, record }`); resolves the new tracker or null. */
export async function trackThisToo(row) {
  const substrate = row?.kind
  if (!row?.uri || !row.record || !TRACKER_SUBSTRATES.includes(substrate) || busy.has(row.uri)) return null
  busy.add(row.uri)
  try {
    const visibility = getDefaultVisibility()
    const copy = await copyTracker(substrate, foreignCopy(row.record), { uri: row.uri, did: row.did, handle: row.handle }, { visibility })
    if (copy?.uri) {
      const name = row.record.name || row.name || 'It'
      const where = visibility === 'public' ? 'public on your profile' : 'off your profile'
      pushToast(`${name} is in your trackers, ${where}.`, 'success', 5000, { label: 'Open', onAction: () => openTracker(copy.uri) })
    }
    return copy || null
  } catch {
    pushToast('Couldn’t copy that tracker. Try again.', 'error', 4000)
    return null
  } finally {
    busy.delete(row.uri)
  }
}
