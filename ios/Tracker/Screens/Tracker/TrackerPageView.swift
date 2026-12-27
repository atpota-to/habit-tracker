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
                columns(now, hasFoot: hasFoot)
            }
            .isPage(of: tracker, called: name)
            .toolbar { bar }
            .pageFootBar(isShown: hasFoot && layout == .phone) { TrackerFootView(tracker: tracker) }
        }
    }

    private var name: String { page.name(of: tracker, or: "Untitled") }

    /// The body; on iPad under its foot, and beside its history. A double stop
    /// comes before the foot there, so Start isn't the first thing under the
    /// head. One body for both, so a window made narrower keeps what was being
    /// typed in a project's steps.
    @ViewBuilder private func columns(_ now: Date, hasFoot: Bool) -> some View {
        let isPhone = layout == .phone
        if !isPhone {
            if tracker.substrate == .time { TimeConflicts(tracker: tracker) }
            if hasFoot {
                TrackerFootView(tracker: tracker, size: .md)
                    .frame(maxWidth: 560, alignment: .leading)
                    .padding(.top, Space.s4)
                    .padding(.bottom, Space.s6)
            }
        }
        PageColumns(gap: .lg, mainMin: 520) {
            MainColumn { TrackerBodyView(tracker: tracker, history: isPhone, conflicts: isPhone) }
            if !isPhone {
                VStack(alignment: .leading, spacing: Space.s6) { TrackerHistorySection(tracker: tracker, now: now) }
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .padding(.bottom, isPhone ? Space.s6 : 0)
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
