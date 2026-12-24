// A tracker's page (docs/ios/port/12-screens-trackers.md §7.2, artboard D6;
// `src/screens/tracker/Tracker.jsx#Page`): the head in its colour with this
// week's figure, its body, and at the foot the main action beside a quick pick.
// On a phone the foot is the page's bottom bar, in the tab bar's place. On iPad
// the head is a card, the foot stands under it, and the history is a column
// beside the body.

import SwiftUI
import TrackerKit

struct TrackerPageView: View {
    let tracker: TrackerRef
    @TrackerPageModel private var page
    @Environment(AppRouter.self) private var router
    @Environment(\.layoutMode) private var layout

    var body: some View {
        MinuteClock { now in
            let hasFoot = page.hasFoot(tracker, now: now)
            SolidPage(name, sceneTitle: page.name(of: tracker, or: "Tracker"), label: TrackerLabels.colorIdOf(tracker)) {
                ClockReader(of: tracker.uri) { clock in TrackerHead(tracker: tracker, hero: page.hero(tracker, now: now, clock: clock)) }
            } panel: {
                if let notice = page.loadNotice(stale: "These figures may be out of date.") {
                    LoadNoticeView(notice: notice).padding(EdgeInsets(top: 0, leading: 6, bottom: Space.s5, trailing: -4))
                }
                if layout == .phone {
                    TrackerBodyView(tracker: tracker).padding(.bottom, Space.s6)
                } else {
                    columns(now, hasFoot: hasFoot)
                }
            }
            .toolbar { bar }
            .modifier(PageFootBar(tracker: tracker, isShown: hasFoot && layout == .phone))
        }
    }

    private var name: String { page.name(of: tracker, or: "Untitled") }

    /// iPad's: a double stop comes before the foot, so Start isn't the first
    /// thing under the head.
    @ViewBuilder private func columns(_ now: Date, hasFoot: Bool) -> some View {
        if tracker.substrate == .time { TimeConflicts(tracker: tracker) }
        if hasFoot {
            TrackerFootView(tracker: tracker, size: .md)
                .frame(maxWidth: 560, alignment: .leading)
                .padding(.top, Space.s4)
                .padding(.bottom, Space.s6)
        }
        PageColumns(gap: .lg, mainMin: 520) {
            MainColumn { TrackerBodyView(tracker: tracker, history: false, conflicts: false) }
            VStack(alignment: .leading, spacing: Space.s6) { TrackerHistorySection(tracker: tracker, now: now) }
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ToolbarContentBuilder private var bar: some ToolbarContent {
        if let sport = page.importSport(tracker) {
            ToolbarItem(placement: .topBarTrailing) {
                Button { router.overlays.openImportSheet(tracker.uri) } label: { Text(verbatim: "Import").type(.rowSm) }
                    .accessibilityLabel(Text(verbatim: "Import \(sport.plural) from a file"))
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            Button { router.openTrackerSettings(tracker.uri) } label: { Text(verbatim: "Edit").type(.rowSm) }
                .accessibilityLabel(Text(verbatim: "Edit \(name)"))
                .opens(.trackerSettings(uri: tracker.uri, section: nil))
        }
    }
}

private struct TrackerHead: View {
    let tracker: TrackerRef
    let hero: HeroModel
    @TrackerPageModel private var page

    var body: some View {
        SolidHero(
            color: TrackerLabels.colorIdOf(tracker), icon: ConceptIcon(TrackerGlyph.name(for: tracker)),
            title: page.name(of: tracker, or: "Untitled"), description: page.isArchived(tracker) ? "Archived" : nil,
            figureLabel: hero.label.isEmpty ? nil : hero.label, value: hero.value, unit: hero.unit.isEmpty ? nil : hero.unit,
            progress: hero.progress.map { (value: $0.value, max: $0.max, mark: $0.mark) },
            note: hero.note.isEmpty ? nil : hero.note
        )
        // Its first words are the title.
        .pageTitle()
    }
}

/// The page's bottom bar, in the tab bar's place. It goes while something is
/// typed on the page, as the web's lies under the keyboard: over the keys, "End
/// the match" would stand where "Add round 3" does.
private struct PageFootBar: ViewModifier {
    let tracker: TrackerRef
    let isShown: Bool
    /// The home indicator's room, under the bar's own.
    @State private var safeBottom: CGFloat = 0
    @State private var hasKeyboard = false
    @Environment(\.pageEdges) private var edges

    func body(content: Content) -> some View {
        if isShown {
            content
                .scrollFoot(endPadding: Space.s6, isShown: !isTyping) {
                    TrackerFootView(tracker: tracker)
                        .padding(EdgeInsets(top: Space.s3, leading: Space.gutter, bottom: max(30 - safeBottom, Space.s3), trailing: Space.gutter))
                        .hairline(.top)
                        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { safeBottom = $0 }
                }
                .hidesTabBar()
                // More than the home indicator, or a hardware keyboard's bar.
                .onGeometryChange(for: Bool.self) { $0.safeAreaInsets.bottom > 160 } action: { hasKeyboard = $0 }
        } else {
            content
        }
    }

    /// Not while a sheet is up: it may be the foot's own, which would go with it.
    private var isTyping: Bool { hasKeyboard && edges?.isSheetOpen != true }
}
