// The iPad check-in's left column (docs/ios/port/10-design-system.md §9.11; the
// web's `CheckinQueue.jsx`; DD2 "Tonight"): the trackers in the order it asks
// about them, with what has been answered so far.

import SwiftUI
import TrackerKit

struct CheckinQueue: View {
    nonisolated enum RowState: Sendable { case done, current, todo }

    struct Row: Identifiable {
        var id: String
        var name: String
        var color: TrackerLabel?
        var state: RowState
        /// "8 of 8"; the queue's `doneLabel` without one.
        var reading: String?
        /// Goes back to an answered one.
        var onSelect: (() -> Void)?
        /// "Change it" unless said.
        var selectLabel: String?

        init(
            id: String, name: String, color: TrackerLabel?, state: RowState = .todo, reading: String? = nil,
            onSelect: (() -> Void)? = nil, selectLabel: String? = nil
        ) {
            self.id = id
            self.name = name
            self.color = color
            self.state = state
            self.reading = reading
            self.onSelect = onSelect
            self.selectLabel = selectLabel
        }
    }

    private let title: String?
    private let headingLevel: Int
    private let items: [Row]
    private let nowLabel: String
    private let doneLabel: String

    init(
        title: String?, headingLevel: Int = 2, items: [Row], nowLabel: String = DesignStrings.now,
        doneLabel: String = DesignStrings.done
    ) {
        self.title = title
        self.headingLevel = headingLevel
        self.items = items
        self.nowLabel = nowLabel
        self.doneLabel = doneLabel
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let title {
                Text(verbatim: title).type(.caption, weight: .bold).foregroundStyle(Palette.checkinDim)
                    .heading(headingLevel)
                    .padding(.horizontal, Space.s3)
                    .padding(.bottom, 10)
            }
            VStack(spacing: 2) { ForEach(items) { row($0) } }
        }
        .surfaceTone(.checkin)
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: title ?? ""))
    }

    @ViewBuilder private func row(_ item: Row) -> some View {
        if item.state == .done, let onSelect = item.onSelect {
            Button(action: onSelect) { words(item) }
                .buttonStyle(QueueRowStyle())
                .accessibilityLabel(
                    Text(verbatim: A11yText.queueDoneLabel(
                        name: item.name, reading: item.reading, selectLabel: item.selectLabel, doneLabel: doneLabel)))
        } else {
            words(item)
                .background(item.state == .current ? Palette.checkinChip : .clear, in: .rounded(Radius.nav))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(
                    Text(verbatim: item.state == .done ? A11yText.queueDoneText(name: item.name, reading: item.reading) : item.name))
                .accessibilityValue(Text(verbatim: item.state == .current ? nowLabel : ""))
                .accessibilityAddTraits(item.state == .current ? .isSelected : [])
        }
    }

    private func words(_ item: Row) -> some View {
        let weight: ConceptWeight = item.state == .current ? .heavy : .semibold
        return RowLayout(gap: 10) {
            // A dot stands where the tick will, whose room grows with the words.
            ConceptIconView(.check, size: 16, relativeTo: .subheadline).foregroundStyle(Palette.checkinInk)
                .opacity(item.state == .done ? 1 : 0)
                .frame(minWidth: 16)
                .overlay { if item.state != .done { TrackerDot().trackerLabel(item.color) } }
            Text(verbatim: item.name)
                .type(.rowSm, weight: weight)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
                .layoutValue(key: RowPart.self, value: .words)
            if item.state != .todo {
                // In the row's own weight: the heaviest is the narrowest.
                Text(verbatim: BalancedLines.stacked(item.name)).type(.rowSm, weight: weight).rowMeasure()
                Text(verbatim: item.state == .current ? nowLabel : item.reading ?? doneLabel)
                    .type(.caption, weight: item.state == .current ? .bold : .semibold)
                    .foregroundStyle(item.state == .current ? Palette.checkinDim : Palette.checkinInk2)
                    // A journal's note gives way to its name, never the name to it.
                    .lineLimit(1)
                    .truncationMode(.tail)
                    .layoutValue(key: RowPart.self, value: .value)
            }
        }
        .padding(.horizontal, Space.s3)
        .padding(.vertical, Space.s1)
        .frame(maxWidth: .infinity, minHeight: Size.target)
        .foregroundStyle(ink(item.state))
        .contentShape(.rounded(Radius.nav))
    }

    private func ink(_ state: RowState) -> Color {
        switch state {
        case .done: Palette.checkinInk2
        case .current: Palette.checkinInk
        case .todo: Palette.checkinFaint
        }
    }
}

private struct QueueRowStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let isLit = configuration.isPressed || isHovered
        configuration.label
            .background(isLit ? Palette.checkinChip.opacity(0.7) : .clear, in: .rounded(Radius.nav))
            .onHover { isHovered = $0 }
            .animation(Motion.quick, value: isLit)
    }
}

private let previewQueue: [CheckinQueue.Row] = [
    .init(id: "w", name: "Water", color: .slate, state: .done, reading: "8 of 8", onSelect: {}),
    .init(id: "g", name: "Garden log", color: .mustard, state: .done, reading: "Planted the garlic before the rain came"),
    .init(id: "m", name: "Mood", color: .plum, state: .current),
    .init(id: "r", name: "Run", color: .brick),
]

#Preview("CheckinQueue") {
    CheckinQueue(title: "Tonight", items: previewQueue)
        .frame(width: Size.focusColW)
        .padding()
        .background(Palette.checkinPage)
}

#Preview("CheckinQueue, dark, large text") {
    CheckinQueue(title: "Tonight", items: previewQueue)
        .padding()
        .background(Palette.checkinPage)
        .preferredColorScheme(.dark)
        .dynamicTypeSize(.accessibility2)
}
