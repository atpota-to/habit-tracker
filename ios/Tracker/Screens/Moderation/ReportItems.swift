// The Report item of a More menu (docs/ios/port/13-screens-social-you.md §3.3;
// `src/screens/moderation/items.jsx`), worded and guarded the same way
// everywhere. It opens the one report sheet.

import SwiftUI
import TrackerKit

@MainActor enum ReportItems {
    /// nil when there is nothing this viewer may report: signed out (a report
    /// is sent as you), no server to report to, a target that names nobody or
    /// no record, or their own things.
    ///
    /// - Parameter label: By default the sheet's own title: "Report Mira".
    static func item(
        target: ReportTarget, viewerDid: String?, label: String? = nil, separated: Bool = false, services: AppServices?,
        router: AppRouter
    ) -> MenuItem? {
        guard let viewerDid, !viewerDid.isEmpty, services?.reports.reportingEnabled == true,
              Moderation.canReportTarget(target, viewerDid: viewerDid) else { return nil }
        return MenuItem(title: label ?? Moderation.reportTitle(target), icon: .flag, separated: separated) {
            router.overlays.openReport(target)
        }
    }
}
