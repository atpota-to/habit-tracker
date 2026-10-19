// Log something: the sheet for logging outside a check-in (spec §6, D4b).
// Placeholder; P3.8 builds it. Opened anywhere through app/overlays.js
// openLogSheet(trackerUri, { date }); drawn by OverlayHost.
import { ResponsiveSheet } from '../../ui/Sheet.jsx'
import Empty from '../../ui/Empty.jsx'

export default function LogSheet({ open, onClose }) {
  return (
    <ResponsiveSheet open={open} onClose={onClose} title="Log something">
      <Empty title="Coming in P3.8">Logging outside a check-in, for today, yesterday or a picked day.</Empty>
    </ResponsiveSheet>
  )
}
