// The Today widget's face (docs/ios/port/21-appintents-siri.md §10.1): how much
// of today is done, and up to four trackers to do it with. A yes or no is
// ticked where it stands; anything else opens.

import AppIntents
import SwiftUI
import TrackerIntents
import TrackerKit
import WidgetKit

struct TodayGlanceView: View {
    let reading: GlanceReading<TodayGlance>
    let family: WidgetFamily

    private static let limit = 4

    var body: some View {
        switch reading {
        case .nothing(let words, let path):
            GlanceNothing(words: words, family: family).widgetURL(GlanceLink.url(path))
        case .ready(let glance):
            Group {
                if family == .systemSmall { small(glance) } else { medium(glance) }
            }
            .dynamicTypeSize(...DynamicTypeSize.largestInWidget)
            .widgetURL(GlanceLink.url(glance.area.map { Paths.trackerPath($0.id) } ?? Paths.homePath))
        }
    }

    private func small(_ glance: TodayGlance) -> some View {
        fitted(glance) { rows in
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: Space.s1) {
                    title(glance).layoutPriority(1)
                    Spacer(minLength: 0)
                    Text(verbatim: "\(glance.done) of \(glance.total)").type(.caption, weight: .bold).foregroundStyle(Palette.dim)
                        .accessibilityLabel(Text(verbatim: "\(glance.done) of \(glance.total) done"))
                }
                .lineLimit(1)
                .padding(.bottom, Space.s1)
                list(rows, glance)
                Spacer(minLength: 0)
            }
        }
    }

    private func medium(_ glance: TodayGlance) -> some View {
        HStack(alignment: .top, spacing: Space.s4) {
            VStack(alignment: .leading, spacing: 0) {
                title(glance)
                Spacer(minLength: 0)
                Text(verbatim: "\(glance.done)").type(.tileLG).lineLimit(1).minimumScaleFactor(0.5).widgetAccentable()
                Text(verbatim: "of \(glance.total) done").type(.caption, weight: .bold).foregroundStyle(Palette.dim).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(width: 92, alignment: .leading)
            .accessibilityElement(children: .combine)
            fitted(glance) { rows in
                VStack(alignment: .leading, spacing: 0) {
                    list(rows, glance)
                    Spacer(minLength: 0)
                }
            }
        }
        .foregroundStyle(Palette.ink)
    }

    private func title(_ glance: TodayGlance) -> some View {
        Text(verbatim: glance.area?.name ?? "Today").type(.secondary, weight: .heavy).foregroundStyle(Palette.ink).lineLimit(1)
            .privacySensitive(glance.area != nil)
    }

    /// As many rows as fit whole, which larger text has fewer of.
    private func fitted(_ glance: TodayGlance, @ViewBuilder _ content: @escaping ([TodayGlance.Row]) -> some View) -> some View {
        ViewThatFits(in: .vertical) {
            ForEach((1 ... Self.limit).reversed(), id: \.self) { content(glance.rows(limit: $0)) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    @ViewBuilder private func list(_ rows: [TodayGlance.Row], _ glance: TodayGlance) -> some View {
        if rows.isEmpty {
            Text(verbatim: "All \(glance.total) done.").type(.rowSm, weight: .semibold).foregroundStyle(Palette.ink2)
        } else {
            ForEach(rows) { TodayGlanceRow(row: $0, opens: family != .systemSmall) }
        }
    }
}

private struct TodayGlanceRow: View {
    let row: TodayGlance.Row
    /// A small widget is one link: only its toggles take a tap of their own.
    let opens: Bool

    var body: some View {
        Group {
            if row.isHabit {
                Toggle(isOn: row.isDone, intent: MarkHabitDoneIntent(habit: HabitEntity(snapshot: row.tracker), value: !row.isDone)) { name }
                    .toggleStyle(GlanceTickStyle())
            } else if opens, let url = GlanceLink.url(Paths.trackerPath(row.tracker.id)) {
                Link(destination: url) { words }
            } else {
                words
            }
        }
        .trackerLabel(row.tracker.labelID)
    }

    private var name: some View { Text(verbatim: row.tracker.name).privacySensitive() }

    private var words: some View {
        GlanceRowBody(mark: .glyph(ConceptIcon(row.tracker.glyph)), isDone: false) { name }
            .accessibilityElement(children: .combine)
    }
}

private struct GlanceRowBody<Name: View>: View {
    let mark: GlanceBox.Mark
    let isDone: Bool
    @ViewBuilder let name: Name

    var body: some View {
        HStack(spacing: Space.s2) {
            GlanceBox(mark: mark)
            name.type(.rowSm).lineLimit(1).foregroundStyle(isDone ? Palette.dim : Palette.ink)
            Spacer(minLength: 0)
        }
        .frame(minHeight: 28)
        .contentShape(.rect)
    }
}

private struct GlanceTickStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        GlanceRowBody(mark: .check(configuration.isOn), isDone: configuration.isOn) { configuration.label }
    }
}
