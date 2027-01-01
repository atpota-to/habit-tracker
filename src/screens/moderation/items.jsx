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
import { openModerate, openReport } from '../../app/overlays.js'
import { reportingEnabled } from '../../services/reportService.js'
import { canReportTarget, reportTitle } from '../../utils/moderation.js'
import { canModerateTarget, moderatorChoices } from '../../utils/moderator.js'
import { runChoice } from './moderate.js'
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

/**
 * A moderator's items for a More menu (D-65), or none: `mod` is
 * hooks/useModerator.js's, so for anyone who isn't a moderator this is an
 * empty list. A record's menu hides it or shows it again; an account's keeps
 * it off feeds or stops showing it, and undoes whichever stands. The two
 * that reach a whole account ask first, in a sheet (ModerateSheet.jsx).
 *
 *   items: [reportItem(…), ...moderatorItems(mod, target)].filter(Boolean)
 *
 * The first is `separated`, so the moderator's part of a menu reads as its
 * own (`separated: false` for a second group that follows the first).
 * `label` names a record where a menu holds several; `named` names the
 * account in a menu that isn't on their own page.
 */
export function moderatorItems(mod, target, { account = true, named = false, label = '', separated = true } = {}) {
  if (!mod?.moderator || !canModerateTarget(target, mod.did, true)) return []
  const icons = { hide: Icons.eyeOff, show: Icons.globe, limit: Icons.eyeOff, unlimit: Icons.globe, stop: Icons.block, unstop: Icons.globe }
  return moderatorChoices(target, mod.index, { account, named, label }).map((choice, i) => {
    const Icon = icons[choice.key] || Icons.eyeOff
    return {
      label: choice.label,
      icon: <Icon size={18} />,
      separated: separated && i === 0,
      onSelect: () => (choice.confirm ? openModerate(target, choice) : runChoice(mod, choice, target)),
    }
  })
}
