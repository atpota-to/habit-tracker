// The app-wide report sheet, opened with app/overlays.js#openReport(target)
// and drawn by app/OverlayHost.jsx. For now a thin wrapper over the profile's
// report dialog; P6.12 merges every report surface (the profile's, the
// challenge's) into this one file.
import { useEffect } from 'react'
import { ReportDialog } from '../profile/Moderation.jsx'

export default function ReportSheet({ open, target, onClose }) {
  const ok = !!target?.did
  // Nothing to report: close at once so the overlay doesn't hold the others back.
  useEffect(() => {
    if (!ok) onClose()
  }, [ok, onClose])
  if (!ok) return null
  return <ReportDialog open={open} target={target} onClose={onClose} />
}
