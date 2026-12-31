// The week as a table, on iPad (docs/ios/port/11-screens-home-checkin.md §3.7;
// `Home.jsx#WeekCard`; DD1): one row per tracker, grouped by check-in.

import SwiftUI
import TrackerKit

struct WeekLedgerCard: View {
    let ledger: WeekLedger
    @Environment(AppRouter.self) private var router
    /// Room for DD1's columns at their widest.
    nonisolated static let wideFrom: CGFloat = 680
    @State private var isWide = false

    var body: some View {
        ConceptCard(title: "This week", action: SectionAction(label: "All trackers", target: .perform { router.openTrackers() }), pad: .lg) {
            Ledger(
                caption: ledger.caption, days: ledger.columns, groups: ledger.groups.map(group), footnote: ledger.footnote,
                footnoteKind: ledger.footnoteKind == .public ? .public : .offProfile, minWidth: isWide ? 620 : 572,
                nameWidth: isWide ? 132 : 112, summaryWidth: isWide ? 118 : 100, words: ledger.words,
                scrollLabel: "This week, scrolls sideways")
                .onGeometryChange(for: Bool.self) { $0.size.width >= Self.wideFrom } action: { isWide = $0 }
        }
    }

    private func group(_ group: LedgerGroup) -> Ledger.Group {
        Ledger.Group(id: group.id, title: group.title, rows: group.rows.map { row in
            Ledger.Row(id: row.id, name: row.name, color: row.color, offProfile: row.offProfile,
                       target: .perform { router.openTracker(row.id) }, cells: row.cells.map(\.cell), summary: row.summary)
        })
    }
}
