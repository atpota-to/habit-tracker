// The Log widget (docs/ios/port/21-appintents-siri.md §10.5): a handful of
// trackers, each one tap from logged. A yes or no is ticked where it stands;
// anything else opens its log sheet. Each cell is a button with an intent,
// never a `Link`: a small widget is one link, and takes buttons.

import AppIntents
import SwiftUI
import TrackerIntents
import TrackerKit
import WidgetKit

struct QuickLogGlanceView: View {
    let reading: GlanceReading<QuickLogGlance>
    let family: WidgetFamily

    /// How many a widget has room for at the most.
    static func limit(_ family: WidgetFamily) -> Int { family == .systemSmall ? 4 : 8 }

    var body: some View {
        switch reading {
        case .nothing(let words, let path):
            GlanceNothing(words: words, family: family).widgetURL(GlanceLink.url(path))
        case .ready(let glance):
            // As many rows of them as fit whole, which larger text has fewer of.
            ViewThatFits(in: .vertical) {
                ForEach(Array(stride(from: Self.limit(family), through: columns, by: -columns)), id: \.self) { count in
                    grid(Array(glance.items.prefix(count)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .dynamicTypeSize(...DynamicTypeSize.largestInWidget)
            .widgetURL(GlanceLink.url(Paths.homePath))
        }
    }

    private var columns: Int { family == .systemSmall ? 2 : 4 }

    private func grid(_ items: [QuickLogGlance.Item]) -> some View {
        let rows = stride(from: 0, to: items.count, by: columns).map { Array(items[$0 ..< min($0 + columns, items.count)]) }
        return VStack(spacing: Space.s2) {
            ForEach(rows, id: \.first?.id) { row in
                HStack(spacing: Space.s2) {
                    ForEach(row) { QuickLogCell(item: $0) }
                    // A short last row keeps its cells the size of the others.
                    ForEach(0 ..< columns - row.count, id: \.self) { _ in Color.clear.frame(maxWidth: .infinity, maxHeight: .infinity) }
                }
            }
        }
    }
}

private struct QuickLogCell: View {
    let item: QuickLogGlance.Item
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        Group {
            if item.isHabit {
                Toggle(isOn: item.isDone, intent: MarkHabitDoneIntent(habit: HabitEntity(snapshot: item.tracker), value: !item.isDone)) {
                    Text(verbatim: item.tracker.name)
                }
                .toggleStyle(QuickLogTick(item: item))
            } else {
                Button(intent: OpenLogSheetIntent(tracker: TrackerEntity(snapshot: item.tracker))) { face(isOn: false) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(verbatim: "Log \(item.tracker.name)"))
            }
        }
        .trackerLabel(item.tracker.labelID)
    }

    fileprivate func face(isOn: Bool) -> some View { QuickLogFace(item: item, isOn: isOn) }
}

/// One tracker: its emoji over its name, on its tint. Ticked, the whole cell
/// is its solid with a tick where the emoji was: an emoji is never drawn
/// straight on a solid (D-37), and the name still says which it is.
private struct QuickLogFace: View {
    let item: QuickLogGlance.Item
    let isOn: Bool
    @Environment(\.trackerLabel) private var label
    @Environment(\.widgetRenderingMode) private var mode

    var body: some View {
        let shape = RoundedRectangle.rounded(Radius.field)
        VStack(spacing: 2) {
            Group {
                if isOn {
                    ConceptIconView(.check, size: 20, scales: false)
                        .foregroundStyle(mode.isSystemColoured ? AnyShapeStyle(.primary) : AnyShapeStyle(label.palette.onSolid))
                } else {
                    EmojiView(item.tracker.mark, size: 20, scales: false)
                }
            }
            .frame(height: 24)
            .privacySensitive()
            Text(verbatim: item.tracker.name).type(.nano, weight: .bold).lineLimit(1)
                .foregroundStyle(mode.isSystemColoured ? AnyShapeStyle(.primary) : AnyShapeStyle(isOn ? label.palette.onSolid : label.palette.inkDeep))
                .privacySensitive()
        }
        .padding(.horizontal, 2)
        .frame(maxWidth: .infinity, minHeight: 44, maxHeight: .infinity)
        .background(fill, in: shape)
        .contentShape(.rect)
        .widgetAccentable(isOn)
    }

    private var fill: AnyShapeStyle {
        if mode.isSystemColoured { return isOn ? AnyShapeStyle(.tertiary) : AnyShapeStyle(.quaternary) }
        return isOn ? AnyShapeStyle(label.palette.solid) : AnyShapeStyle(label.palette.tint)
    }
}

private struct QuickLogTick: ToggleStyle {
    let item: QuickLogGlance.Item

    func makeBody(configuration: Configuration) -> some View {
        QuickLogFace(item: item, isOn: configuration.isOn)
            .accessibilityRepresentation { configuration.label }
    }
}
