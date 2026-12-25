// A quick pick: "5 km", "5.9 km reaches 20" (docs/ios/port/10-design-system.md
// §9.3; the web's `Pick.jsx`). Its colour is the tracker's round it.

import SwiftUI
import TrackerKit

nonisolated enum PickSize: Sendable, CaseIterable {
    case md
    /// Beside a page's own button, as tall as it.
    case lg
}

struct Pick: View {
    private let title: String
    private let sub: String?
    private let onCard: Bool
    private let size: PickSize
    private let selected: Bool?
    private let fillsCell: Bool
    private let name: String?
    private let action: () -> Void
    @State private var taps = 0

    /// - Parameters:
    ///   - sub: A quieter line under it: "reaches 20".
    ///   - onCard: On a check-in card, where it is a glass over the solid.
    ///   - selected: Whether it is on, for a pick that stays on; `nil` for one
    ///     that logs at a tap. To choose one of several, use `PickGroup`.
    ///   - fillsCell: As large as its cell in a grid.
    ///   - name: What VoiceOver reads instead: "Add 5 km to Run today". A label
    ///     given to a `Pick` from outside is an element of its own, of no size.
    init(
        _ title: String, sub: String? = nil, onCard: Bool = false, size: PickSize = .md, selected: Bool? = nil,
        fillsCell: Bool = false, name: String? = nil, action: @escaping () -> Void
    ) {
        self.title = title
        self.sub = sub
        self.onCard = onCard
        self.size = size
        self.selected = selected
        self.fillsCell = fillsCell
        self.name = name
        self.action = action
    }

    var body: some View {
        PickButton(title: title, sub: sub, onCard: onCard, size: size, isChosen: selected == true, fillsCell: fillsCell, name: name) {
            taps += 1
            action()
        }
        .accessibilityAddTraits(selected == nil ? [] : .isToggle)
        .haptic(trigger: taps) { _, _ in selected == nil ? nil : .select }
    }
}

/// The button a `Pick` and a `PickGroup` are both made of.
struct PickButton: View {
    let title: String
    let sub: String?
    let onCard: Bool
    let size: PickSize
    let isChosen: Bool
    /// In a group it is as large as its cell.
    var fillsCell = false
    var name: String?
    let action: () -> Void

    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        Button(action: action) {
            VStack(spacing: 0) {
                Text(verbatim: title)
                    .type(onCard ? .buttonSm : .row, weight: .heavy, face: .display, line: onCard ? nil : 20)
                if let sub {
                    // One line, as drawn, until the text is larger than it was
                    // drawn at; a little smaller in the narrowest window.
                    Text(verbatim: sub).type(.micro).lineLimit(textSize > .large ? nil : 1).minimumScaleFactor(0.8)
                }
            }
            .multilineTextAlignment(.center)
        }
        .buttonStyle(PickStyle(onCard: onCard, size: size, isChosen: isChosen, fillsCell: fillsCell))
        .accessibilityLabel(Text(verbatim: name ?? sub.map { "\(title), \($0)" } ?? title))
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

private struct PickStyle: ButtonStyle {
    let onCard: Bool
    let size: PickSize
    let isChosen: Bool
    let fillsCell: Bool

    func makeBody(configuration: Configuration) -> some View {
        PickDrawing(style: self, label: configuration.label, isPressed: configuration.isPressed)
    }
}

private struct PickDrawing<Label: View>: View {
    let style: PickStyle
    let label: Label
    let isPressed: Bool

    @Environment(\.trackerLabel) private var tracker
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        let l = tracker.palette
        let onWhite = style.onCard && style.isChosen
        let shape: RoundedRectangle = .rounded(style.size == .lg ? Radius.button : style.onCard ? Radius.pick : Radius.field)
        label
            .padding(.horizontal, style.size == .lg ? Space.s5 : Space.s3)
            .padding(.vertical, Space.s1)
            .frame(minWidth: Size.target, minHeight: minHeight)
            .frame(maxWidth: style.fillsCell ? .infinity : nil, maxHeight: style.fillsCell ? .infinity : nil)
            .background(onWhite ? Palette.white : style.onCard ? l.glass : l.tint, in: shape)
            .innerRing(style.isChosen && !style.onCard ? l.ink : .clear, width: 2, in: shape)
            .contentShape(shape)
            .pressState(isPressed, in: shape)
            .foregroundStyle(onWhite ? l.onWhite : style.onCard ? l.onSolid : l.ink)
            .opacity(isEnabled ? 1 : 0.55)
            .layoutPriority(1)
    }

    private var minHeight: CGFloat {
        switch (style.size, style.onCard) {
        case (.lg, _): Size.buttonH
        case (.md, true): 60
        case (.md, false): Size.fieldH
        }
    }
}

#Preview("Pick") {
    VStack(spacing: Space.s4) {
        HStack {
            Pick("5 km", size: .lg) {}
            Button("Log Run") {}.buttonStyle(.concept(.label, full: true))
        }
        HStack {
            Pick("Okay") {}
            Pick("Done", selected: true) {}
            Pick("80 kg") {}.disabled(true)
        }
    }
    .padding()
    .trackerLabel(.brick)
}
