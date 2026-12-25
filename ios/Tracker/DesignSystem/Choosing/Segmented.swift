// A track with one raised segment (docs/ios/port/10-design-system.md §9.4; the
// web's `Segmented.jsx`): the views of a screen, a list's filter, a value in a
// form. They look the same and read apart.

import SwiftUI
import TrackerKit

/// What choosing a segment means, which is how VoiceOver reads it.
nonisolated enum SegmentedKind: Sendable, CaseIterable {
    /// Which view of a screen is showing: List, Board.
    case nav
    /// What a list keeps: Following, All, Discover.
    case filter
    /// A value in a form: a day, a week, a month.
    case radio
}

/// What the track sits on.
nonisolated enum SegmentedSurface: Sendable {
    case page
    /// Inside a chosen `ChoiceCard`.
    case sunken
}

struct SegmentItem<Value: Hashable> {
    var value: Value
    var title: String
    var disabled: Bool

    init(value: Value, title: String, disabled: Bool = false) {
        self.value = value
        self.title = title
        self.disabled = disabled
    }
}

extension SegmentItem: Sendable where Value: Sendable {}

struct Segmented<Value: Hashable>: View {
    private let kind: SegmentedKind
    private let items: [SegmentItem<Value>]
    private let selection: Value
    private let onChange: (Value) -> Void
    private let label: String
    private let stretch: Bool
    private let surface: SegmentedSurface

    @State private var choices = 0
    @Namespace private var places
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// - Parameters:
    ///   - onChange: Called with the segment pressed. A view and a filter hear
    ///     of a press on the one that is up; a value in a form does not.
    ///   - label: What it chooses: "Show check-ins from".
    ///   - stretch: Fills the row with equal segments; `false` sizes each to its
    ///     words, for a header.
    init(
        kind: SegmentedKind, items: [SegmentItem<Value>], selection: Value, onChange: @escaping (Value) -> Void,
        label: String, stretch: Bool = true, surface: SegmentedSurface = .page
    ) {
        self.kind = kind
        self.items = items
        self.selection = selection
        self.onChange = onChange
        self.label = label
        self.stretch = stretch
        self.surface = surface
    }

    var body: some View {
        switch kind {
        case .nav, .filter:
            named(track)
        case .radio:
            let track = track.rovingChoice(
                count: items.count, selected: items.firstIndex { $0.value == selection },
                isDisabled: { items[$0].disabled }, choose: { choose(items[$0].value) })
            if textSize.isAccessibilitySize {
                // The segments may stand in a column here. The system's own
                // stay side by side, so a finger would find them where these
                // aren't.
                named(track)
            } else {
                // The system's picker keeps its label to itself.
                named(track.accessibilityRepresentation {
                    Picker(selection: Binding(get: { selection }, set: choose)) {
                        ForEach(items, id: \.value) { item in
                            Text(verbatim: item.title).tag(item.value).selectionDisabled(item.disabled)
                        }
                    } label: {
                        Text(verbatim: label)
                    }
                    .pickerStyle(.segmented)
                })
            }
        }
    }

    /// The segments by themselves, under what they choose.
    private func named(_ track: some View) -> some View {
        track
            .accessibilityElement(children: .contain)
            .accessibilityLabel(Text(verbatim: label))
    }

    private var track: some View {
        SegmentLayout(gap: Space.s1, fills: stretch, stacksWhenTight: textSize.isAccessibilitySize) {
            ForEach(items, id: \.value) { segment($0) }
        }
        .background { plate }
        .padding(Space.s1)
        .background(trackFill, in: .rounded(layout == .desktop ? Radius.field : Radius.pick))
        .animation(Motion.quick.reduced(reduceMotion), value: selection)
        .haptic(.select, trigger: choices)
    }

    private func segment(_ item: SegmentItem<Value>) -> some View {
        let isChosen = item.value == selection
        return Button { choose(item.value) } label: {
            SegmentRoom(side: stretch || layout == .phone ? Space.s3 : 18) {
                Text(verbatim: item.title)
                    .type(isSmall ? .rowSm : .row, weight: isChosen ? .heavy : .bold, face: .display)
                    .multilineTextAlignment(.center)
                    .padding(.vertical, 2)
                    .matchedGeometryEffect(id: Spot.words(item.value), in: places)
            }
            .frame(minWidth: Size.target, maxWidth: .infinity, minHeight: Size.target, maxHeight: .infinity)
            .contentShape(shape)
            .matchedGeometryEffect(id: Spot.segment(item.value), in: places)
        }
        .buttonStyle(SegmentStyle(shape: shape, ink: isChosen ? Palette.ink : unchosenInk))
        .disabled(item.disabled)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }

    /// The raised plate and the line under the words, which move to whichever
    /// segment is chosen. Under Reduce Motion they fade out of one and into the
    /// other.
    @ViewBuilder private var plate: some View {
        if items.contains(where: { $0.value == selection }) {
            ZStack {
                Color.clear.raised(in: shape)
                    .matchedGeometryEffect(id: Spot.segment(selection), in: places, isSource: false)
                // The plate stands 1.1 to 1 from its track, so the line says
                // which is chosen where the plate can't.
                Color.clear
                    .overlay(alignment: .bottom) { Capsule().fill(Palette.ink).frame(height: 2).offset(y: 1) }
                    .matchedGeometryEffect(id: Spot.words(selection), in: places, isSource: false)
            }
            .id(reduceMotion ? AnyHashable(selection) : AnyHashable(true))
            .transition(.opacity)
            .accessibilityHidden(true)
        }
    }

    private enum Spot: Hashable {
        case segment(Value), words(Value)
    }

    private func choose(_ value: Value) {
        if value != selection { choices += 1 } else if kind == .radio { return }
        onChange(value)
    }

    // MARK: Looks

    private var shape: RoundedRectangle { .rounded(layout == .desktop ? Radius.segment : Radius.chip) }
    private var isSmall: Bool { surface == .sunken || layout == .desktop }

    private var trackFill: Color {
        if surface == .sunken { return Palette.fill3 }
        return layout == .desktop ? Palette.fill2 : Palette.fill
    }

    private var unchosenInk: Color { isSmall ? Palette.ink3 : Palette.dim }
}

private struct SegmentStyle: ButtonStyle {
    let shape: RoundedRectangle
    let ink: Color

    func makeBody(configuration: Configuration) -> some View {
        SegmentDrawing(shape: shape, ink: ink, label: configuration.label, isPressed: configuration.isPressed)
    }
}

private struct SegmentDrawing<Label: View>: View {
    let shape: RoundedRectangle
    let ink: Color
    let label: Label
    let isPressed: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        label
            .pressState(isPressed, in: shape)
            .foregroundStyle(ink)
            .opacity(isEnabled ? 1 : 0.55)
    }
}

/// The room round a segment's words, which they are given, down to 4, before
/// one of them is broken.
nonisolated struct SegmentRoom: Layout {
    var side: CGFloat

    func side(words: CGFloat, in width: CGFloat) -> CGFloat { min(side, max(4, (width - words) / 2)) }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let words = subviews.first else { return .zero }
        let natural = words.sizeThatFits(.unspecified)
        guard let width = proposal.width, width < natural.width + 2 * side else {
            return CGSize(width: natural.width + 2 * side, height: natural.height)
        }
        let side = side(words: natural.width, in: width)
        let size = words.sizeThatFits(ProposedViewSize(width: max(width - 2 * side, 0), height: nil))
        return CGSize(width: size.width + 2 * side, height: size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let words = subviews.first else { return }
        let side = side(words: words.sizeThatFits(.unspecified).width, in: bounds.width)
        words.place(
            at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center,
            proposal: ProposedViewSize(width: max(bounds.width - 2 * side, 0), height: bounds.height))
    }
}

/// Segments side by side, all as tall as the tallest: equal ones across the
/// row, or each as wide as its words and narrower only when they don't fit.
nonisolated struct SegmentLayout: Layout {
    var gap: CGFloat
    /// Equal segments that fill the width offered.
    var fills: Bool
    /// At the largest text, one over another when their words don't fit side by
    /// side: a third of a phone breaks "average" in two.
    var stacksWhenTight = false

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let frames = frames(in: proposal.width, subviews)
        return CGSize(width: frames.map(\.maxX).max() ?? 0, height: frames.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(in: bounds.width, subviews)) {
            subview.place(
                at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY),
                proposal: ProposedViewSize(frame.size))
        }
    }

    /// How wide each segment is in a row, or `nil` for a column.
    func widths(natural: [CGFloat], offered: CGFloat?) -> [CGFloat]? {
        let count = CGFloat(natural.count)
        guard let offered, offered.isFinite else {
            return fills ? natural.map { _ in natural.max() ?? 0 } : natural
        }
        let room = max(offered - gap * (count - 1), 0)
        let share = room / count
        if fills {
            if stacksWhenTight, natural.contains(where: { $0 > share + 0.5 }) { return nil }
            return natural.map { _ in share }
        }
        guard natural.reduce(0, +) > room + 0.5 else { return natural }
        return stacksWhenTight ? nil : Self.squeezed(natural, into: room)
    }

    /// Takes what is missing from the widest, so a short word keeps its width.
    static func squeezed(_ natural: [CGFloat], into room: CGFloat) -> [CGFloat] {
        var left = room
        var widths = natural
        for (done, i) in natural.indices.sorted(by: { natural[$0] < natural[$1] }).enumerated() {
            widths[i] = min(natural[i], left / CGFloat(natural.count - done))
            left -= widths[i]
        }
        return widths
    }

    private func frames(in offered: CGFloat?, _ subviews: Subviews) -> [CGRect] {
        guard !subviews.isEmpty else { return [] }
        let natural = subviews.map { $0.sizeThatFits(.unspecified).width }
        guard let widths = widths(natural: natural, offered: offered) else {
            let width = fills ? offered ?? 0 : min(natural.max() ?? 0, offered ?? .infinity)
            var y: CGFloat = 0
            return subviews.map { subview in
                let height = subview.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
                defer { y += height + gap }
                return CGRect(x: 0, y: y, width: width, height: height)
            }
        }
        let height = zip(subviews, widths)
            .map { $0.sizeThatFits(ProposedViewSize(width: $1, height: nil)).height }.max() ?? 0
        var x: CGFloat = 0
        return widths.map { width in
            defer { x += width + gap }
            return CGRect(x: x, y: 0, width: width, height: height)
        }
    }
}

#Preview("Segmented") {
    @Previewable @State var view = "list"
    @Previewable @State var scope = "following"
    @Previewable @State var every = "week"
    VStack(spacing: Space.s4) {
        Segmented(
            kind: .nav, items: [.init(value: "list", title: "List"), .init(value: "board", title: "Board")],
            selection: view, onChange: { view = $0 }, label: "View")
        Segmented(
            kind: .filter,
            items: [
                .init(value: "following", title: "Following"), .init(value: "all", title: "All"),
                .init(value: "discover", title: "Discover"),
            ],
            selection: scope, onChange: { scope = $0 }, label: "Show check-ins from", stretch: false
        )
        .environment(\.layoutMode, .desktop)
        Segmented(
            kind: .radio,
            items: [
                .init(value: "day", title: "a day"), .init(value: "week", title: "a week"),
                .init(value: "month", title: "a month", disabled: true),
            ],
            selection: every, onChange: { every = $0 }, label: "Every", surface: .sunken
        )
        .padding()
        .background(Palette.sunken, in: .rounded(Radius.choice))
    }
    .padding()
    .background(Palette.page)
}

#Preview("Segmented, dark, large text") {
    Segmented(
        kind: .radio,
        items: [
            .init(value: 0, title: "in total"), .init(value: 1, title: "on average"), .init(value: 2, title: "latest one"),
        ],
        selection: 1, onChange: { _ in }, label: "Counting"
    )
    .padding()
    .background(Palette.page)
    .preferredColorScheme(.dark)
    .dynamicTypeSize(.accessibility2)
}
