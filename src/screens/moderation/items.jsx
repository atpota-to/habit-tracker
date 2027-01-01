// Menu items for reporting, so every More menu words and guards them the same
// way (data-map §6.15): `reportItem(target, viewerDid, label)` is the item
// that opens the one report sheet (app/overlays.js#openReport), or null when
// there is nothing this viewer may report: no viewer (signed out, a public
// page: a report is sent as you), no backend to report to, a target without
// a DID or a record, or the viewer's own (never offer reporting your own
// things, utils/moderation.js#canReportTarget).
//
//   items: [reportItem({ type: 'entry', uri, did, … }, viewerDid, 'Report this check-in'), …].filter(Boolean)
import { Icons } from '../../ui'
import { openReport } from '../../app/overlays.js'
import { reportingEnabled } from '../../services/reportService.js'
import { canReportTarget, reportTitle } from '../../utils/moderation.js'
import { loadChunk } from '../../utils/chunkFiles.js'

/** Reporting is set up here (a backend to send reports to). */
export const canReport = reportingEnabled

// The sheet is its own lazy chunk (app/OverlayHost.jsx). Once a screen offers
// Report, fetch it while there is a connection, so the sheet still opens
// offline (where it says it needs a connection) instead of failing to load.
let warmed = false
function warmSheet() {
  if (warmed || typeof window === 'undefined') return
  warmed = true
  loadChunk(() => import('./ReportSheet.jsx')).catch(() => {
    warmed = false
  })
}

/** The Report item for a More menu, or null. `label` defaults to the sheet's title. */
export function reportItem(target, viewerDid, label, extra = {}) {
  if (!viewerDid || !canReport || !canReportTarget(target, viewerDid)) return null
  warmSheet()
  return { label: label || reportTitle(target), icon: <Icons.flag size={18} />, onSelect: () => openReport(target), ...extra }
}
