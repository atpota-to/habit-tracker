// useLogSheetBusy(payload, busy): the log sheet (screens/log/LogSheet.jsx)
// says when it holds a draft, so a waiting app update doesn't reload the page
// over it (app/overlays.js#setOverlayBusy; the root defers the reload while
// any overlay is busy, data-map §5.5).
//
// OverlayHost draws the sheet with its payload spread into props and no id,
// so the sheet finds its own overlay by that payload: the newest open 'log'
// overlay with the same tracker, day, entry and mode that no other sheet has
// claimed. Busy is cleared on unmount.
import { useEffect, useRef } from 'react'
import { getOverlays, setOverlayBusy } from '../app/overlays.js'

const claimed = new Set()
const norm = (v) => (v === undefined ? null : v)

function findLogOverlay({ trackerUri, date, rkey, edit }) {
  const same = (o) => {
    const p = o.payload || {}
    return norm(p.trackerUri) === norm(trackerUri) && norm(p.date) === norm(date) && norm(p.rkey) === norm(rkey) && !!p.edit === !!edit
  }
  const open = getOverlays().open.filter((o) => o.kind === 'log' && !claimed.has(o.id))
  for (let i = open.length - 1; i >= 0; i--) if (same(open[i])) return open[i].id
  return null
}

/**
 * @param {{ trackerUri?, date?, rkey?, edit? }} payload  the sheet's own props, as it was opened
 * @param {boolean} busy  whether it holds something a reload would lose
 */
export function useLogSheetBusy(payload, busy) {
  const id = useRef(null)
  const first = useRef(payload)
  useEffect(() => {
    const found = findLogOverlay(first.current || {})
    if (!found) return undefined
    claimed.add(found)
    id.current = found
    return () => {
      setOverlayBusy(found, false)
      claimed.delete(found)
      id.current = null
    }
  }, [])
  useEffect(() => {
    if (id.current) setOverlayBusy(id.current, !!busy)
  }, [busy])
}

export default useLogSheetBusy
