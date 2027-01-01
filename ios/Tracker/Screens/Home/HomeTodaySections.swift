// Home's blocks about today and the week (docs/ios/port/
// 11-screens-home-checkin.md §3.5; `src/screens/home/HomeToday.jsx`; D1, D1b):
// today's trackers, each logged in one tap; what was logged so far; on Mondays
// the new week; and last night's check-in.

import SwiftUI
import TrackerKit

/// With no check-in to do, or none at all (D-15): what is still to log today,
/// then what has been. Several views, each spaced by Home's column.
struct HomeTodaySections: View {
    let day: HomeDay
    let now: Date
    let model: HomeViewModel
    @Environment(\.storeClock) private var clock

    var body: some View {
        let lists = day.lists(pins: model.pins(on: clock.cal.dayKey(now)))
        SiriTip().homeBlock(.note)
        section("Still to log today", lists.todo, .todo)
        section("Logged today", lists.done, .done)
        if !lists.spaceSentence.isEmpty {
            PrivacyNote(kind: .space(notEncrypted: SpaceCopy.notEncrypted)) { Text(verbatim: lists.spaceSentence) }
                .padding(.horizontal, 6)
                .padding(.bottom, Space.s1)
                .homeBlock(.note)
        }
    }

    @ViewBuilder private func section(_ title: String, _ rows: [HomeTodayRow], _ list: TodayList) -> some View {
        if !rows.isEmpty {
            SectionBlock(title: title) {
                ConceptList {
                    ForEach(rows) { row in
                        // Pressing holds the row where it is for the rest of the visit.
                        HomeTodayRowView(row: row) { model.pin(row.id, in: list, on: clock.cal.dayKey(now)) }
                    }
                }
            }
            .homeBlock(.section)
        }
    }
}

private struct HomeTodayRowView: View {
    let row: HomeTodayRow
    let onPress: () -> Void
    @Environment(AppRouter.self) private var router
    @OneTapModel private var oneTap

    var body: some View {
        TrackerRow(
            color: TrackerLabels.colorIdOf(row.tracker), emoji: TrackerGlyph.emoji(for: row.tracker), name: row.name,
            subtitle: row.subtitle, target: .perform { router.openTracker(row.tracker.uri) },
            action: row.action.map { tap in
                TrackerRowAction(tap, word: tap.kind == .sheet ? OneTap.sheetWord(for: row.tracker) : nil) {
                    onPress()
                    oneTap.press(tap, on: row.tracker)
                }
            })
            .opens(.tracker(uri: row.tracker.uri, suffix: nil))
            .showsTracker(row.tracker)
    }
}

/// "So far today", and "A new week": a tracker and its figure, read only.
struct HomeReadings: View {
    let title: String
    let rows: [SoFarRow]

    var body: some View {
        SectionBlock(title: title) {
            ConceptList {
                ForEach(rows) { row in
                    ListRow(title: row.name, value: ListRowValue(row.value)) {
                        RowIcon(emoji: row.emoji, color: row.color, size: .s32)
                    }
                }
            }
        }
    }
}

/// Before noon: last night's check-in, to its summary.
struct HomeLastNight: View {
    let lastNight: LastNight
    @Environment(AppRouter.self) private var router

    var body: some View {
        ListRow(title: lastNight.title, subtitle: lastNight.subtitle,
                target: .perform { router.openCheckinDone(lastNight.id, rkey: lastNight.rkey) }, variant: .card)
    }
}

/// Projects aren't logged in one tap, so with nothing else live Home points to
/// them.
struct HomeProjects: View {
    let names: [String]
    @Environment(AppRouter.self) private var router

    var body: some View {
        ListRow(title: names.count == 1 ? "Your project" : "Your projects", subtitle: HomeModel.projectsLine(names),
                target: .perform { router.openTrackers() }, variant: .card)
    }
}

/// Quiet, at the foot of the day: check-ins are optional (D-15).
struct HomeSetUpCheckin: View {
    @Environment(\.layoutMode) private var layout
    @Environment(AppRouter.self) private var router

    var body: some View {
        Button("Set up a check-in") { router.openCheckinSetup() }
            .buttonStyle(.concept(.text, size: .sm, iconEnd: .chevronRight))
            // Its word lines up with the headings; the button brings 8 of its own.
            .padding(.leading, layout == .phone ? -2 : -Space.s2)
            .opens(.checkinSetup(id: "new"))
    }
}
