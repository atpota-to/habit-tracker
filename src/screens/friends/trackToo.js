// "Track this too": make your own copy of someone's public tracker (spec §6
// D15, data-map §3.4, D-20). The copy takes the setup and none of their
// entries (utils/trackerPage.js#foreignCopy drops their sharing and
// who-can-reply choices and resets project steps), starts with your default
// visibility, and names where it came from (`source`), which is how the
// screens know you already have it. A health tracker, or a workout with heart
// rate, asks who can see your copy first (app/overlays.js#askWhoCanSee, D-35).
//
// Until the store has loaded your trackers (hooks/useOwnRecords: a failed
// first load holds none) no copy in it proves nothing, so the action holds
// and says why (`TRACK_TOO_WAITS`) rather than make a second copy.
import { copyTracker, getDefaultVisibility, refuseFull } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { openTracker } from '../../app/nav.js'
import { askWhoCanSee } from '../../app/overlays.js'
import { TRACKER_SUBSTRATES } from '../../services/trackerService.js'
import { foreignCopy } from '../../utils/trackerPage.js'
import { ownRecordsNow } from '../../hooks/useOwnRecords.js'

const busy = new Set()

/** Why "Track this too" holds, by hooks/useOwnRecords's word: `{ toast, label }` (a phrase for the button's name). */
export const TRACK_TOO_WAITS = {
  wait: { toast: 'Your trackers are still loading.', label: 'your trackers are still loading' },
  failed: { toast: 'Couldn’t load your trackers, so whether you track this already isn’t known.', label: 'your trackers couldn’t be loaded' },
  offline: { toast: 'Your trackers load when you’re back online, and then you can track this too.', label: 'your trackers load when you’re back online' },
}

/** Copy a discovery row (`{ uri, did, handle, kind, name, record }`); resolves the new tracker or null. */
export async function trackThisToo(row) {
  const substrate = row?.kind
  if (!row?.uri || !row.record || !TRACKER_SUBSTRATES.includes(substrate) || busy.has(row.uri)) return null
  const waits = TRACK_TOO_WAITS[ownRecordsNow()]
  if (waits) {
    pushToast(waits.toast, 'info')
    return null
  }
  if (refuseFull()) return null
  const record = foreignCopy(row.record)
  const who = await askWhoCanSee(record, { name: record.name || row.name, starts: getDefaultVisibility(), action: 'Track this too' })
  if (!who || busy.has(row.uri)) return null
  busy.add(row.uri)
  try {
    const { visibility } = who
    const copy = await copyTracker(substrate, record, { uri: row.uri, did: row.did, handle: row.handle }, who)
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
