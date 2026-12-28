// A tracker in a list with its one-tap action, and its metrics under it (docs/
// ios/port/10-design-system.md §9.9; the web's `TrackerRow.jsx`). Artboard D4;
// the metric lines have none (D-26). The list round it draws the line between
// two rows, and gives a row its swipe actions and its menu.

import SwiftUI
import TrackerKit

/// A row's button: "Log", a "+", a check, "Start".
struct TrackerRowAction {
    enum Kind {
        /// The tracker's tint.
        case tint
        /// An outline with a check until it is done, then the tint.
        case toggle
        /// The tracker's solid: Stop, while its clock runs.
        case solid
    }

    /// What it does, where the word alone won't do ("Log a run").
    var label: String?
    var text: String?
    var icon: ConceptIcon?
    /// The icon's box with no word beside it: 18 on Home, as the web has it.
    var iconSize: CGFloat = Size.icon
    var kind: Kind
    /// Whether a toggle is done. A button whose word changes instead (Start,
    /// Stop) leaves it out.
    var pressed: Bool?
    /// Wider, for a word with an icon.
    var wide: Bool
    var target: ActionTarget
    /// It leads where the row does (a project's "Open"): a second way in for a
    /// finger, which VoiceOver and a keyboard pass by.
    var sameAsRow: Bool

    init(
        label: String? = nil, text: String? = nil, icon: ConceptIcon? = nil, kind: Kind = .tint, pressed: Bool? = nil,
        wide: Bool = false, target: ActionTarget, sameAsRow: Bool = false
    ) {
        self.label = label
        self.text = text
        self.icon = icon
        self.kind = kind
        self.pressed = pressed
        self.wide = wide
        self.target = target
        self.sameAsRow = sameAsRow
    }

    /// Whether it says it is on or off, and which.
    fileprivate var toggled: Bool? { isLink ? nil : kind == .toggle ? pressed ?? false : pressed }

    fileprivate var isLink: Bool {
        if case .navigate = target { true } else { false }
    }
}

struct TrackerRow: View {
    private let color: TrackerLabel?
    private let mark: LeadMark
    private let name: String
    private let subtitle: String?
    private let target: ActionTarget?
    private let action: TrackerRowAction?
    private let details: TrackerRowDetails?
    @Environment(\.dynamicTypeSize) private var textSize

    /// - Parameters:
    ///   - subtitle: Its reading ("5 of 8 glasses"), two lines at most, as the
    ///     name is.
    ///   - target: Where the icon and the words lead; `nil` for a row that only
    ///     says something.
    ///   - details: Its metrics, small read-only lines under the row.
    init(
        color: TrackerLabel?, icon: ConceptIcon, name: String, subtitle: String? = nil, target: ActionTarget? = nil,
        action: TrackerRowAction? = nil, details: TrackerRowDetails? = nil
    ) {
        self.init(
            color: color, mark: .icon(icon), name: name, subtitle: subtitle, target: target, action: action, details: details)
    }

    /// A tracker's row: its emoji on its tint (D-36), `TrackerGlyph.emoji(for:)`.
    init(
        color: TrackerLabel?, emoji: String, name: String, subtitle: String? = nil, target: ActionTarget? = nil,
        action: TrackerRowAction? = nil, details: TrackerRowDetails? = nil
    ) {
        self.init(
            color: color, mark: .emoji(emoji), name: name, subtitle: subtitle, target: target, action: action, details: details)
    }

    init(
        color: TrackerLabel?, mark: LeadMark, name: String, subtitle: String? = nil, target: ActionTarget? = nil,
        action: TrackerRowAction? = nil, details: TrackerRowDetails? = nil
    ) {
        self.color = color
        self.mark = mark
        self.name = name
        self.subtitle = subtitle
        self.target = target
        self.action = action
        self.details = details.flatMap { $0.lines.isEmpty ? nil : $0 }
    }

    var body: some View {
        // At the largest text sizes the action goes under the words.
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s2))
            : AnyLayout(HStackLayout(spacing: Space.s3))
        VStack(alignment: .leading, spacing: Space.s2) {
            layout {
                main
                if let action {
                    TrackerRowButton(action: action)
                        .padding(.leading, textSize.isAccessibilitySize ? Self.indent : 0)
                }
            }
            if let details { lines(details) }
        }
        .padding(.vertical, 7)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity, minHeight: Size.trackerRowH, alignment: .leading)
        .trackerLabel(color)
    }

    /// Where the words start: the icon, and the gap after it.
    private static let indent = RowIconSize.s36.side + Space.s3

    @ViewBuilder private var main: some View {
        let spoken = A11yText.trackerRowSpokenName(name: name, subtitle: subtitle, details: details)
        if let target {
            ActionLink(target: target) { words }
                .buttonStyle(TrackerRowOpenStyle())
                .accessibilityLabel(Text(verbatim: spoken))
                // Voice Control finds it by its name alone.
                .accessibilityInputLabels([Text(verbatim: name)])
        } else {
            words
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: spoken))
        }
    }

    private var words: some View {
        HStack(spacing: Space.s3) {
            RowIcon(mark: mark, size: .s36)
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: name).type(.row, weight: .bold).foregroundStyle(Palette.ink)
                if let subtitle, !subtitle.isEmpty {
                    Text(verbatim: subtitle).type(.caption, weight: .medium).foregroundStyle(Palette.dim)
                }
            }
            // At the largest sizes two lines wouldn't hold a reading, and there
            // is a page to scroll.
            .lineLimit(textSize.isAccessibilitySize ? nil : 2)
            .multilineTextAlignment(.leading)
        }
        .frame(maxWidth: .infinity, minHeight: Size.target, alignment: .leading)
        .contentShape(.rect)
    }

    // MARK: The metrics

    /// The row's own element reads them; a tap here opens the row, as a tap on
    /// its name does.
    @ViewBuilder private func lines(_ details: TrackerRowDetails) -> some View {
        let lines = VStack(alignment: .leading, spacing: 1) {
            ForEach(details.lines) { MetricLine(line: $0) }
            if let more = details.more, !more.isEmpty {
                Text(verbatim: more).type(.caption, weight: .medium).foregroundStyle(Palette.dim)
            }
        }
        .padding(.leading, Self.indent)
        .padding(.bottom, 2)
        .frame(maxWidth: .infinity, alignment: .leading)
        if let target {
            ActionLink(target: target) { lines.contentShape(.rect) }
                .buttonStyle(TrackerRowOpenStyle())
                .focusable(false)
                .accessibilityHidden(true)
        } else {
            lines.accessibilityHidden(true)
        }
    }
}

/// "Longest day **12.1 km** · at least 10 km": in one line where it fits, and
/// else broken before its target, never inside it.
private struct MetricLine: View {
    let line: TrackerRowDetails.Line

    var body: some View {
        if let target = line.target, !target.isEmpty {
            ViewThatFits(in: .horizontal) {
                Text("\(reading)\(dim(" · \(target)"))").lineLimit(1)
                VStack(alignment: .leading, spacing: 0) {
                    Text("\(reading)").fixedSize(horizontal: false, vertical: true)
                    Text("\(dim("· \(target)"))").fixedSize(horizontal: false, vertical: true)
                }
            }
            .type(.caption, weight: .medium)
        } else {
            Text("\(reading)").fixedSize(horizontal: false, vertical: true).type(.caption, weight: .medium)
        }
    }

    /// The figure keeps its unit: no line ends between "57.50" and "km".
    private var reading: Text {
        let figure = Text(verbatim: line.text.replacingOccurrences(of: " ", with: "\u{A0}"))
            .font(TypeRole.caption.font(weight: .bold)).foregroundStyle(Palette.ink2)
        return Text("\(dim("\(line.label) "))\(figure)")
    }

    private func dim(_ words: String) -> Text { Text(verbatim: words).foregroundStyle(Palette.dim) }
}

private struct TrackerRowOpenStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.pressState(configuration.isPressed, in: .rounded(Radius.segment), hover: .highlight)
    }
}

// MARK: - The action

private struct TrackerRowButton: View {
    let action: TrackerRowAction

    var body: some View {
        if action.sameAsRow {
            button.focusable(false).accessibilityHidden(true)
        } else {
            button
                .accessibilityLabel(Text(verbatim: action.label ?? action.text ?? ""))
                .accessibilityAddTraits(action.toggled == nil ? [] : .isToggle)
                .accessibilityAddTraits(action.toggled == true ? .isSelected : [])
        }
    }

    private var button: some View {
        ActionLink(target: action.target) {
            HStack(spacing: 6) {
                // Small beside a word, as the web's play and stop are.
                if let icon = action.icon { ConceptIconView(icon, size: action.text == nil ? action.iconSize : 12, scales: false).doneTick() }
                if let text = action.text {
                    Text(verbatim: text).type(.rowSm, weight: .heavy)
                        .lineLimit(1)
                        .fixedSize()
                }
            }
            .padding(.horizontal, action.wide ? 14 : Space.s2)
            .frame(
                minWidth: action.wide ? Size.trackerRowActionWideW : Size.trackerRowActionW, minHeight: Size.trackerRowActionH)
        }
        .buttonStyle(TrackerRowActionStyle(kind: action.kind, isDone: action.pressed == true))
        // A link leaves the page: it has nothing to mark.
        .justDone(action.pressed == true && !action.isLink && !action.sameAsRow)
    }
}

private struct TrackerRowActionStyle: ButtonStyle {
    let kind: TrackerRowAction.Kind
    let isDone: Bool
    @Environment(\.trackerLabel) private var label
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle.rounded(Radius.trackerRowAction)
        let palette = label.palette
        switch kind {
        case .tint:
            let isLit = configuration.isPressed || isHovered
            configuration.label
                .foregroundStyle(palette.ink)
                .background(isLit ? label.mix(.tint85Mark) : palette.tint, in: shape)
                .animation(Motion.quick, value: isLit)
                .contentShape(shape)
                .onHover { isHovered = $0 }
        case .toggle where !isDone:
            configuration.label
                .foregroundStyle(Palette.dim)
                .innerRing(isHovered ? Palette.ink3 : Palette.lineField, width: 2, in: shape)
                .pressState(configuration.isPressed, in: shape, hover: .highlight)
                .onHover { isHovered = $0 }
        case .toggle:
            configuration.label
                .foregroundStyle(palette.mark)
                .background(palette.tint, in: shape)
                .pressState(configuration.isPressed, in: shape, hover: .highlight)
        case .solid:
            configuration.label
                .foregroundStyle(palette.onSolid)
                .background(palette.solid, in: shape)
                .solidRing(in: shape)
                .pressState(configuration.isPressed, in: shape, hover: .highlight)
        }
    }
}

#Preview("TrackerRow") {
    @Previewable @State var done = false
    VStack(spacing: 0) {
        TrackerRow(
            color: .slate, emoji: "💧", name: "Water", subtitle: "5 of 8 glasses", target: .perform {},
            action: .init(label: "Add a glass of water", icon: .plus, target: .perform {}))
        TrackerRow(
            color: .moss, emoji: "🤸", name: "Stretch", subtitle: "5-day streak",
            action: .init(label: "Stretch done today", icon: .check, kind: .toggle, pressed: done, target: .perform { done.toggle() }))
        TrackerRow(
            color: .mustard, emoji: "📖", name: "Reading", subtitle: "Running · 0:42",
            action: .init(text: "Stop", icon: .stop, kind: .solid, wide: true, target: .perform {}))
        TrackerRow(
            color: .brick, emoji: "🏃", name: "Run", subtitle: "14.1 of 20 km this week", target: .perform {},
            action: .init(label: "Log a run", text: "Log", target: .perform {}),
            details: .init(
                lines: [
                    .init(id: "month", label: "This month", text: "47.6 km"),
                    .init(id: "longest", label: "Longest day", text: "12.1 km", target: "at least 10 km"),
                ], more: "and 2 more"))
    }
    .padding(Space.gutter)
    .background(Palette.page)
}

#Preview("TrackerRow, dark, large text") {
    TrackerRow(
        color: .brick, emoji: "🏃", name: "Run", subtitle: "14.1 of 20 km this week", target: .perform {},
        action: .init(label: "Log a run", text: "Log", target: .perform {}),
        details: .init(lines: [.init(id: "longest", label: "Longest day", text: "12.1 km", target: "at least 10 km")]))
    .padding(Space.gutter)
    .background(Palette.page)
    .preferredColorScheme(.dark)
    .dynamicTypeSize(.accessibility2)
}
