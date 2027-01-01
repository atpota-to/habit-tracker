// What the book and film sheets share (D-31, P10): the tracker and its
// library, the library's records (state/libraryStore.js), whether this
// account may write the app's records yet (useWriteAccess, every collection
// in one trip), and a save that runs a plan and says how it went. While the
// sheet holds a draft its overlay is busy, so a waiting app update never
// reloads over it (app/overlays.js#setOverlayBusy).
import { useCallback, useEffect, useRef, useState } from 'react'
import { findOverlay, setOverlayBusy } from '../app/overlays.js'
import { trackerPath } from '../app/nav.js'
import { useTrackers } from '../state/trackerStore.js'
import { useOnline } from '../state/syncStore.js'
import { pushToast } from '../state/toastStore.js'
import { saveLibrary, useLibrary } from '../state/libraryStore.js'
import { writeWords } from '../services/libraryService.js'
import { LIBRARIES, libraryOf } from '../utils/library.js'
import { useWriteAccess } from './useWriteAccess.js'

const claimed = new Set()

/** Mark the library overlay opened for this payload busy while `busy` holds. */
function useSheetBusy(trackerUri, uri, busy) {
  const id = useRef(null)
  useEffect(() => {
    const found = findOverlay('library', (p) => (p.trackerUri ?? null) === (trackerUri ?? null) && (p.uri ?? null) === (uri ?? null), { taken: claimed })
    if (!found) return undefined
    claimed.add(found)
    id.current = found
    return () => {
      setOverlayBusy(found, false)
      claimed.delete(found)
      id.current = null
    }
    // The sheet's payload never changes while it is open.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])
  useEffect(() => {
    if (id.current) setOverlayBusy(id.current, !!busy)
  }, [busy])
}

/**
 * @param {string|null} trackerUri
 * @param {{ uri?: string|null, onClose: () => void, dirty?: boolean }} opts
 */
export function useLibrarySheet(trackerUri, { uri = null, onClose, dirty = false } = {}) {
  const store = useTrackers()
  const tracker = (trackerUri && store.trackers.find((t) => t.uri === trackerUri)) || null
  const id = libraryOf(tracker)
  const lib = LIBRARIES[id] || null
  const entry = useLibrary(id)
  const online = useOnline()
  const access = useWriteAccess(lib ? lib.collections : null, { returnPath: tracker ? trackerPath(tracker.uri) : undefined })
  const [saving, setSaving] = useState(false)
  const [error, setError] = useState('')
  // A write refused for want of the grant: ask for it, whatever the session said.
  const [refusedScope, setRefusedScope] = useState(false)
  useSheetBusy(trackerUri, uri, dirty || saving)

  /**
   * Run a plan: `plan` is the ops, or a function resolving them (a book's
   * cover is uploaded first). `done` is the toast. Resolves true when it
   * landed (the sheet closes), false when it didn't (`error` says why).
   */
  const run = useCallback(
    async (plan, done) => {
      if (!id || saving) return false
      setSaving(true)
      setError('')
      try {
        const ops = typeof plan === 'function' ? await plan() : plan
        const res = await saveLibrary(id, ops || [])
        if (res.ok) {
          if (done) pushToast(done, 'success', 2500)
          onClose?.()
          return true
        }
        if (res.error?.code === 'SCOPE_MISSING') setRefusedScope(true)
        setError(writeWords(res.error, lib.app))
        return false
      } catch (e) {
        setError(writeWords(e, lib?.app || 'the app'))
        return false
      } finally {
        setSaving(false)
      }
    },
    [id, lib, saving, onClose],
  )

  // Asked for when the session says it lacks the grant, or a write said so.
  const needsAccess = access.allowed === false || refusedScope

  return { tracker, id, lib, entry, online, access, needsAccess, saving, error, setError, run }
}

export default useLibrarySheet
