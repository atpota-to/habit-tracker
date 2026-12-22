// A tracker's month (docs/ios/port/12-screens-trackers.md §7.3.1, artboards D6
// and DD3; `src/screens/tracker/TrackerBody.jsx#MonthSection`): the days logged,
// and the months before it by the arrows, a swipe, or VoiceOver's adjustable
// gesture.

import SwiftUI
import TrackerKit

struct MonthSection: View {
    let tracker: TrackerRef
    let now: Date
    var headingLevel = 2
    /// In the board's inspector.
    var compact = false
    /// A metric tile prints this month's total.
    var totalIsShown = false
    @TrackerPageModel private var page
    @Environment(\.dynamicTypeSize) private var textSize
    /// The month shown; nil for this one, which moves on with the clock.
    @State private var anchor: Date?
    /// Which way it was swiped, as a count, for the haptic.
    @State private var swipes = 0

    private static let weekdays = ["M", "T", "W", "T", "F", "S", "S"]

    var body: some View {
        let month = page.month(tracker, anchor: anchor ?? now, now: now, totalIsShown: totalIsShown)
        let title = page.monthTitle(month, now: now)
        VStack(alignment: .leading, spacing: 0) {
            head(month, title: title)
            grid(month, title: title)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: title))
        .haptic(.select, trigger: swipes)
    }

    @ViewBuilder private func head(_ month: MonthModel, title: String) -> some View {
        SectionHead(title: title, headingLevel: headingLevel, meta: compact && !month.meta.isEmpty ? month.meta : nil) {
            // Over its arrows at the largest text sizes: the words need the line.
            let layout = textSize.isAccessibilitySize
                ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(spacing: Space.s1))
            layout {
                if !compact, !month.meta.isEmpty {
                    Text(verbatim: month.meta).type(.secondary).foregroundStyle(Palette.dim)
                }
                if hasOthers(month) {
                    HStack(spacing: 0) {
                        arrow("Previous month", .chevronLeft, isInert: !month.hasPrev) { move(month, by: -1) }
                        arrow("Next month", .chevronRight, isInert: !month.hasNext) { move(month, by: 1) }
                    }
                    .padding(.leading, textSize.isAccessibilitySize ? -Space.s3 : 0)
                }
            }
        }
        .sectionHeadInset()
    }

    @ViewBuilder private func grid(_ month: MonthModel, title: String) -> some View {
        let grid = MonthGrid(
            days: month.days, startWeekday: month.startWeekday, done: Set(month.done), today: month.today,
            weekdays: Self.weekdays, size: compact ? .sm : .md, monthName: title)
        if hasOthers(month) {
            grid
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: say(move(month, by: 1))
                    case .decrement: say(move(month, by: -1))
                    @unknown default: break
                    }
                }
                .contentShape(.rect)
                // Beside a scroll up or down, which it leaves alone.
                .simultaneousGesture(swipe(month))
        } else {
            grid
        }
    }

    /// Whether there is a month to go to.
    private func hasOthers(_ month: MonthModel) -> Bool { month.hasPrev || !page.isThisMonth(month.key, now: now) }

    /// Inert at the ends, not gone: the other keeps its place.
    private func arrow(_ label: String, _ icon: ConceptIcon, isInert: Bool, action: @escaping () -> Void) -> some View {
        IconButton(label: label, icon: icon, variant: .bare, iconSize: 18, action: action)
            .disabled(isInert)
            .opacity(isInert ? 0.4 : 1)
    }

    /// The month it moved to, if there is one that way.
    @discardableResult private func move(_ month: MonthModel, by delta: Int) -> Date? {
        guard delta < 0 ? month.hasPrev : month.hasNext, let next = page.shiftMonth(month, by: delta) else { return nil }
        anchor = page.isThisMonth(page.key(next), now: now) ? nil : next
        return next
    }

    /// VoiceOver stays on the days, whose words changed under it.
    private func say(_ next: Date?) {
        guard let next else { return }
        let month = page.month(tracker, anchor: next, now: now, totalIsShown: totalIsShown)
        AccessibilityNotification.Announcement(page.monthTitle(month, now: now)).post()
    }

    private func swipe(_ month: MonthModel) -> some Gesture {
        DragGesture(minimumDistance: 24).onEnded { drag in
            let across = drag.translation.width
            guard abs(across) > 40, abs(across) > 2 * abs(drag.translation.height) else { return }
            if move(month, by: across < 0 ? 1 : -1) != nil { swipes += 1 }
        }
    }
}
