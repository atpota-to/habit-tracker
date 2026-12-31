// A board tile on its tracker's tint, drawn to fit what it tracks (docs/ios/
// port/10-design-system.md §9.9; the web's `Tile.jsx`): a name, a figure, a
// note, one chart and at most one action. Artboards D5, DD3 and D15. Someone
// else's tracker (Discover, a profile) leads with its emoji on a chip, its
// dots level with it, and holds whose it is at the foot (web spec §10.40).

import SwiftUI
import TrackerKit

/// A tile's one button: a round "+", or a word that wraps inside the tile.
struct TileAction {
    /// What it does, in full ("Add 1 to Water"), with the reason when it is
    /// held.
    var label: String
    var icon: ConceptIcon?
    var text: String?
    /// Whether it is on, for a button that turns something on and off.
    var pressed: Bool?
    /// Dimmed, but still pressed: `run` then says why it can't go ahead.
    var held: Bool
    /// Working: a spinner over the words, and a press does nothing.
    var busy: Bool
    /// The screen's own hold on VoiceOver's focus, and which button this is.
    var focus: Focus?
    var run: () -> Void

    struct Focus {
        var on: AccessibilityFocusState<String?>.Binding
        var id: String
    }

    init(
        label: String, icon: ConceptIcon? = nil, text: String? = nil, pressed: Bool? = nil, held: Bool = false,
        busy: Bool = false, focus: Focus? = nil, run: @escaping () -> Void
    ) {
        self.label = label
        self.icon = icon
        self.text = text
        self.pressed = pressed
        self.held = held
        self.busy = busy
        self.focus = focus
        self.run = run
    }
}

/// One of several lines under a tile's figure, where they aren't alike.
struct TileNote {
    enum Tone {
        /// As a tile's one note: what it tracks.
        case note
        /// Its description.
        case plain
        /// Whose it is.
        case name
    }

    var words: String
    var tone = Tone.note
    /// The most lines it takes.
    var lines: Int?
    /// Where its line breaks when it must: between these ("An amount", "20 km
    /// a week"), never inside one. `words` is the line they make.
    var phrases: [String] = []
}

/// How large a tile's name is.
enum TileTitleSize {
    /// A board's tile.
    case md
    /// Someone else's tracker: a section's size, two lines at most.
    case lg
}

/// How large a tile's figure is.
enum TileValueSize {
    /// D5's wide Run.
    case xl
    /// A streak.
    case lg
    case md
    /// Longer than six characters.
    case sm

    /// The web draws `.sm` in the subtitle's size without its tracking.
    fileprivate var role: TypeRole {
        switch self {
        case .xl: .tileXL
        case .lg: .tileLG
        case .md: .tileMD
        case .sm: .subtitle
        }
    }
}

/// How tall a tile is at the least.
enum TileSize { case md, lg, auto }

enum TileLayout {
    /// The words over the chart.
    case column
    /// The words beside it: a wide tile on a phone.
    case row
}

struct Tile<Chart: View>: View {
    private let color: TrackerLabel?
    private let span: Int
    private let content: TileContent<Chart>

    /// - Parameters:
    ///   - color: The tracker's; `nil` keeps the colour round the tile.
    ///   - emoji: The tracker's, on a chip over the name, with `more` level
    ///     with it. A `.row` tile draws none.
    ///   - offProfile: Draws the crossed eye after the name, and reads
    ///     `offProfileText` after it.
    ///   - meta: Short words at the end of the name's line.
    ///   - more: The three dots: Report, on someone else's. Beside the emoji
    ///     when there is one, else at the end of the name's line.
    ///   - valuePending: The figure is still on its way: a grey block in its
    ///     place, as tall, so nothing moves when it lands.
    ///   - unit: What follows the figure ("of 20 km").
    ///   - note: The line under the figure.
    ///   - noteLines: The most lines it takes; `nil` is as many as it needs.
    ///   - notes: Several lines in its place.
    ///   - byline: Whose it is ("@jonas.bsky.social"), held at the tile's foot
    ///     over its action, so a row of tiles lines up. A `.row` tile draws none.
    ///   - caption: The line under the chart. A `.row` tile draws none.
    ///   - target: Where the tile leads. The whole tile is then one button, and
    ///     its action another.
    ///   - linkLabel: That button's name, where the title alone won't do ("Run.
    ///     Show in the panel").
    ///   - selected: The tile the inspector shows.
    ///   - span: How many of a `Board`'s columns it takes.
    init(
        color: TrackerLabel?, emoji: String? = nil, title: String, titleSize: TileTitleSize = .md, offProfile: Bool = false,
        offProfileText: String = DesignStrings.offProfileSuffix, meta: String? = nil, more: MoreMenu? = nil,
        value: String? = nil, valuePending: Bool = false, unit: String? = nil, valueSize: TileValueSize = .md,
        note: String? = nil, noteLines: Int? = nil, notes: [TileNote] = [], byline: String? = nil, caption: String? = nil,
        action: TileAction? = nil, target: ActionTarget? = nil, linkLabel: String? = nil, selected: Bool = false,
        size: TileSize = .md, span: Int = 1,
        layout: TileLayout = .column, @ViewBuilder chart: () -> Chart
    ) {
        self.color = color
        self.span = span
        content = TileContent(
            emoji: emoji, title: title, titleSize: titleSize, offProfile: offProfile, offProfileText: offProfileText, meta: meta,
            more: more, value: value, valuePending: valuePending, unit: unit, valueSize: valueSize, note: note, noteLines: noteLines,
            notes: notes, byline: byline, caption: caption, action: action, target: target, linkLabel: linkLabel, selected: selected,
            size: size, isWide: span > 1, layout: layout, chart: chart())
    }

    var body: some View {
        content.trackerLabel(color).boardSpan(span)
    }
}

extension Tile where Chart == EmptyView {
    /// A tile with no chart: its figure and its note.
    init(
        color: TrackerLabel?, emoji: String? = nil, title: String, titleSize: TileTitleSize = .md, offProfile: Bool = false,
        offProfileText: String = DesignStrings.offProfileSuffix, meta: String? = nil, more: MoreMenu? = nil,
        value: String? = nil, valuePending: Bool = false, unit: String? = nil, valueSize: TileValueSize = .md,
        note: String? = nil, noteLines: Int? = nil, notes: [TileNote] = [], byline: String? = nil, caption: String? = nil,
        action: TileAction? = nil, target: ActionTarget? = nil, linkLabel: String? = nil, selected: Bool = false,
        size: TileSize = .md, span: Int = 1,
        layout: TileLayout = .column
    ) {
        self.init(
            color: color, emoji: emoji, title: title, titleSize: titleSize, offProfile: offProfile, offProfileText: offProfileText,
            meta: meta, more: more, value: value, valuePending: valuePending, unit: unit, valueSize: valueSize, note: note,
            noteLines: noteLines, notes: notes, byline: byline, caption: caption, action: action, target: target, linkLabel: linkLabel,
            selected: selected, size: size, span: span, layout: layout, chart: { EmptyView() })
    }
}

/// The tile inside its own colour.
private struct TileContent<Chart: View>: View {
    let emoji: String?
    let title: String
    let titleSize: TileTitleSize
    let offProfile: Bool
    let offProfileText: String
    let meta: String?
    let more: MoreMenu?
    let value: String?
    let valuePending: Bool
    let unit: String?
    let valueSize: TileValueSize
    let note: String?
    let noteLines: Int?
    let notes: [TileNote]
    let byline: String?
    let caption: String?
    let action: TileAction?
    let target: ActionTarget?
    let linkLabel: String?
    let selected: Bool
    let size: TileSize
    let isWide: Bool
    let layout: TileLayout
    let chart: Chart

    @Environment(\.trackerLabel) private var label
    @Environment(\.layoutMode) private var mode
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        // The words stand over the button that fills the tile and let a press
        // through to it; the action, over both, keeps its own.
        Group {
            if isRow { row } else { column }
        }
        .foregroundStyle(Palette.ink)
        .padding(.vertical, isHalf ? 14 : 16)
        .padding(.horizontal, isHalf ? 16 : 18)
        .frame(maxWidth: .infinity, minHeight: minHeight, maxHeight: .infinity, alignment: .topLeading)
        .backgroundPreferenceValue(SpokenChart.Key.self) { charts in
            TilePlate(
                target: target, name: A11yText.offProfileName(linkLabel ?? title, offProfile: offProfile, words: offProfileText),
                value: spoken(charts.map(\.words)), graph: charts.lazy.compactMap(\.graph).first, selected: selected,
                shape: shape)
        }
        // A tile's words end at its tile: they don't reach the one round it.
        .transformPreference(SpokenChart.Key.self) { $0 = [] }
        .outerRing(selected ? Palette.canvas : .clear, width: 2, in: shape)
        .outerRing(selected ? Palette.ink : .clear, width: 2, gap: 2, in: shape)
        .accessibilityElement(children: .contain)
        .contentShape([.hoverEffect, .contextMenuPreview], shape)
        .hoverEffect(.lift, isEnabled: target != nil)
    }

    // MARK: Where things stand

    private var column: some View {
        VStack(alignment: .leading, spacing: 0) {
            top
            head
            figure
            noteLine
            Group(subviews: chart) { charts in
                let hasFoot = !charts.isEmpty || action != nil
                // Under the figure, unless something stands at the tile's foot to be under.
                if !hasFoot { captionLine }
                // The last to be given room: a chart that grows takes it first.
                Spacer(minLength: 0).layoutPriority(-1)
                // At the foot whatever is over it, so a row of tiles lines up.
                bylineLine
                if hasFoot {
                    HStack(spacing: Space.s3) {
                        if !charts.isEmpty {
                            VStack(alignment: .leading, spacing: 0) { charts }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .allowsHitTesting(false)
                                .accessibilityHidden(true)
                        }
                        actionButton
                    }
                    .padding(.top, Space.s2)
                    captionLine
                }
            }
        }
    }

    @ViewBuilder private var captionLine: some View {
        if let caption, !caption.isEmpty {
            words(caption, .micro).foregroundStyle(label.palette.ink).padding(.top, 6)
        }
    }

    @ViewBuilder private var bylineLine: some View {
        if let byline, !byline.isEmpty {
            noteWords(byline, .bold).foregroundStyle(label.palette.ink).padding(.top, Space.s2)
        }
    }

    /// The tracker's emoji on a chip, and the dots level with it.
    @ViewBuilder private var top: some View {
        if let lead {
            HStack(spacing: Space.s2) {
                // The emoji hides itself from VoiceOver, as on a check-in's card.
                LeadMarkView(.emoji(lead), scales: false)
                    .frame(width: Self.chip, height: Self.chip)
                    .background(Palette.surface, in: .rounded(Radius.segment))
                    .allowsHitTesting(false)
                Spacer(minLength: 0)
                if let more {
                    // Its 44 are centred on the chip's 40 and reach into the tile's
                    // padding, so the dots end where the tile's words do.
                    more
                        .foregroundStyle(label.palette.ink)
                        .frame(height: Self.chip)
                        .padding(.trailing, -Self.dotsReach)
                }
            }
            .padding(.bottom, 10)
        }
    }

    private static var chip: CGFloat { 40 }

    /// From the dots' own edge to their button's.
    private static var dotsReach: CGFloat { 14 }

    /// Beside a chart the largest text would leave it no room.
    private var isRow: Bool { layout == .row && !textSize.isAccessibilitySize }

    /// The emoji a column tile leads with.
    private var lead: String? { isRow ? nil : emoji.flatMap { $0.isEmpty ? nil : $0 } }

    /// The dots, where no emoji gives them a row of their own.
    private var headMore: MoreMenu? { lead == nil ? more : nil }

    private var row: some View {
        HStack(alignment: .top, spacing: Space.s3) {
            VStack(alignment: .leading, spacing: 0) {
                head
                Spacer(minLength: 0)
                figure
                noteLine
            }
            .layoutPriority(1)
            VStack(alignment: .leading, spacing: 0) {
                Spacer(minLength: 0)
                chart.allowsHitTesting(false).accessibilityHidden(true)
                actionButton
            }
            // However long the words beside it, the chart can still be read.
            .frame(minWidth: 112, maxWidth: .infinity, alignment: .leading)
        }
    }

    private var isHalf: Bool { mode == .phone && !isWide && layout == .column }

    private var shape: RoundedRectangle { .rounded(mode == .phone ? Radius.cardLarge : Radius.card) }

    private var minHeight: CGFloat? {
        switch size {
        case .auto: nil
        case .lg: 164
        case .md: mode == .phone && layout == .column ? 150 : 140
        }
    }

    // MARK: The words

    private var head: some View {
        TileHead(stacks: textSize.isAccessibilitySize && headMore == nil) {
            name(title)
            if let meta, !meta.isEmpty {
                words(meta, .caption, weight: .bold)
                    .multilineTextAlignment(textSize.isAccessibilitySize ? .leading : .trailing)
                    .foregroundStyle(label.palette.ink)
                name(longestWord).fixedSize().hidden()
            } else if let more = headMore {
                // The name's line meets the foot of the dots.
                more
                    .foregroundStyle(label.palette.ink)
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 9 }
            }
        }
    }

    private var longestWord: String {
        title.components(separatedBy: .whitespaces).max { $0.count < $1.count } ?? title
    }

    private func name(_ title: String) -> some View {
        HStack(spacing: 6) {
            switch titleSize {
            case .md: words(title, .rowSm, weight: .heavy)
            // Two lines, and at the largest text all it needs: none of a name is cut there.
            case .lg: words(title, .section).lineLimit(textSize.isAccessibilitySize ? nil : 2)
            }
            if offProfile {
                ConceptIconView(.eyeOff, size: 14, relativeTo: .subheadline).foregroundStyle(label.palette.ink)
            }
        }
    }

    @ViewBuilder private var figure: some View {
        if valuePending {
            // As tall as the figure it stands for, at any text size.
            number("0").hidden()
                .overlay(alignment: .leading) {
                    GeometryReader {
                        SkeletonBlock(width: 88, height: max($0.size.height - 8, 0)).frame(maxHeight: .infinity)
                    }
                }
                .padding(.top, valueSize == .sm ? 4 : 2)
        } else if let value, !value.isEmpty {
            Group {
                if let unit, !unit.isEmpty {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            number(value)
                            unitWords(unit)
                        }
                        VStack(alignment: .leading, spacing: 0) {
                            number(value)
                            unitWords(unit)
                        }
                    }
                } else {
                    number(value)
                }
            }
            .padding(.top, valueSize == .sm ? 4 : 2)
        }
    }

    private func number(_ value: String) -> some View {
        // The small figure borrows a title's size and not its tightness.
        (valueSize == .sm ? Text(verbatim: value).tracking(0) : Text(verbatim: value))
            .type(valueSize.role)
            // A long one shrinks before it is ever cut, and only for its width:
            // a row of tiles shares out its height, and it is not to give way.
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .fixedSize(horizontal: false, vertical: true)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    private func unitWords(_ unit: String) -> some View {
        words(unit, .secondary, weight: .bold).foregroundStyle(label.palette.inkDeep)
    }

    @ViewBuilder private var noteLine: some View {
        if let note, !note.isEmpty {
            noteWords(note, .semibold).lineLimit(noteLines).foregroundStyle(label.palette.inkDeep)
                .padding(.top, 4)
        }
        if !notes.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(notes.indices, id: \.self) { line(notes[$0]) }
            }
            .padding(.top, 4)
        }
    }

    /// "By @jonas.bsky.social" breaks before a dot, not inside a name.
    private func noteWords(_ note: String, _ weight: ConceptWeight? = nil) -> some View {
        words(HandleBreaks.within(note), .caption, weight: weight)
    }

    @ViewBuilder private func line(_ note: TileNote) -> some View {
        switch note.tone {
        case .note where note.phrases.count > 1:
            // On one line where they fit; else a phrase to a line, and no dot
            // left at a line's end.
            ViewThatFits(in: .horizontal) {
                noteWords(note.words, .semibold).lineLimit(1)
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(note.phrases.indices, id: \.self) { noteWords(note.phrases[$0], .semibold) }
                }
            }
            .foregroundStyle(label.palette.inkDeep)
        case .note: noteWords(note.words, .semibold).lineLimit(note.lines).foregroundStyle(label.palette.inkDeep)
        case .plain: noteWords(note.words).lineLimit(note.lines).foregroundStyle(Palette.ink2)
        case .name: noteWords(note.words, .bold).lineLimit(note.lines).foregroundStyle(label.palette.ink).padding(.top, 2)
        }
    }

    private func words(_ words: String, _ role: TypeRole, weight: ConceptWeight? = nil) -> some View {
        Text(verbatim: words).type(role, weight: weight)
            .fixedSize(horizontal: false, vertical: true)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }

    @ViewBuilder private var actionButton: some View {
        if let action {
            if let focus = action.focus {
                TileActionButton(action: action).accessibilityFocused(focus.on, equals: focus.id)
            } else {
                TileActionButton(action: action)
            }
        }
    }

    /// What it reads after its name, in the order it is drawn.
    private func spoken(_ charts: [String]) -> String {
        let figure = valuePending ? DesignStrings.loading
            : value?.isEmpty != false ? nil : A11yText.amountText(value: value ?? "", unit: unit)
        return ([meta, figure, note] + notes.map(\.words) + [isRow ? nil : byline, layout == .row ? nil : caption] + charts)
            .compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
    }
}

/// A tile's first line: the name, and at its end the meta or the dots, on one baseline.
/// The meta takes what it needs up to 60% and the name wraps in the rest, or
/// goes above it where its longest word (the third view, which only measures)
/// wouldn't fit whole.
nonisolated private struct TileHead: Layout {
    /// One under the other, for the largest text.
    let stacks: Bool
    private static let gap: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let (parts, stacks) = parts(proposal.width, subviews)
        let height = parts.map { $0.y + $0.size.height }.max() ?? 0
        let natural = parts.map { $0.x + $0.size.width }.max() ?? 0
        // The meta stands at the far edge of whatever the line is given.
        let width = subviews.count > 1 && !stacks ? proposal.width.map { max($0, natural) } ?? natural : natural
        return CGSize(width: width, height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let (parts, stacks) = parts(bounds.width, subviews)
        for (i, part) in parts.enumerated() {
            let x = i == 1 && !stacks ? bounds.maxX - part.size.width : bounds.minX
            subviews[i].place(at: CGPoint(x: x, y: bounds.minY + part.y), proposal: ProposedViewSize(part.size))
        }
    }

    private typealias Part = (x: CGFloat, y: CGFloat, size: CGSize)

    private func parts(_ width: CGFloat?, _ subviews: Subviews) -> ([Part], stacks: Bool) {
        guard let title = subviews.first else { return ([], false) }
        guard subviews.count > 1 else {
            return ([(0, 0, title.sizeThatFits(ProposedViewSize(width: width, height: nil)))], false)
        }
        let meta = subviews[1]
        let end = meta.dimensions(in: ProposedViewSize(width: width.map { $0 * 0.6 }, height: nil))
        let word = subviews.count > 2 ? subviews[2].sizeThatFits(.unspecified).width : 0
        if stacks || word + Self.gap + end.width > width ?? .infinity {
            let line = ProposedViewSize(width: width, height: nil)
            let first = title.sizeThatFits(line)
            return ([(0, 0, first), (0, first.height, meta.sizeThatFits(line))], true)
        }
        let start = title.dimensions(
            in: ProposedViewSize(width: width.map { max($0 - end.width - Self.gap, 0) }, height: nil))
        let baseline = max(start[.firstTextBaseline], end[.firstTextBaseline])
        return ([
            (0, baseline - start[.firstTextBaseline], CGSize(width: start.width, height: start.height)),
            (start.width + Self.gap, baseline - end[.firstTextBaseline], CGSize(width: end.width, height: end.height)),
        ], false)
    }
}

// MARK: - The button the tile is

/// The tint under a tile, which is its button when it leads somewhere, and
/// what VoiceOver reads for all of its words either way.
private struct TilePlate: View {
    let target: ActionTarget?
    let name: String
    let value: String
    let graph: ChartGraph?
    let selected: Bool
    let shape: RoundedRectangle
    @Environment(\.trackerLabel) private var label

    var body: some View {
        Group {
            if let target {
                ActionLink(target: target) { Color.clear }
                    .buttonStyle(TilePlateStyle(shape: shape, label: label))
                    .accessibilityAddTraits(selected ? .isSelected : [])
            } else {
                shape.fill(label.palette.tint).accessibilityElement()
            }
        }
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityValue(Text(verbatim: value))
        .chartGraph(graph)
        // Before the action, which stands inside its frame.
        .accessibilitySortPriority(1)
    }
}

private struct TilePlateStyle: ButtonStyle {
    let shape: RoundedRectangle
    let label: TrackerLabel
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let isLit = configuration.isPressed || isHovered
        shape.fill(isLit ? label.mix(.tint92Mark) : label.palette.tint)
            .animation(Motion.quick, value: isLit)
            .contentShape(shape)
            .onHover { isHovered = $0 }
    }
}

// MARK: - The action

private struct TileActionButton: View {
    let action: TileAction
    @Environment(\.trackerLabel) private var label

    var body: some View {
        Button {
            if !action.busy { action.run() }
        } label: {
            face
                .opacity(action.busy ? 0 : 1)
                .overlay {
                    if action.busy { ProgressView().tint(label.palette.ink).accessibilityHidden(true) }
                }
                .frame(minWidth: Size.target, minHeight: Size.target)
        }
        .buttonStyle(TileActionStyle(isOn: action.pressed == true))
        .foregroundStyle(ink)
        .justDone(action.pressed == true)
        .accessibilityLabel(Text(verbatim: action.label))
        .accessibilityAddTraits(action.pressed == nil ? [] : .isToggle)
        .accessibilityAddTraits(action.pressed == true ? .isSelected : [])
    }

    @ViewBuilder private var face: some View {
        if let text = action.text, !text.isEmpty {
            HStack(spacing: 6) {
                if let icon = action.icon { ConceptIconView(icon, size: 14, relativeTo: .subheadline).doneTick() }
                Text(verbatim: text).type(.rowSm, weight: .heavy, line: 18).multilineTextAlignment(.leading)
            }
            .padding(.horizontal, Space.s3)
            .padding(.vertical, 4)
        } else if let icon = action.icon {
            ConceptIconView(icon, scales: false).doneTick()
        }
    }

    private var ink: Color {
        if action.held, !action.busy { return Palette.dim }
        return action.pressed == true ? label.palette.onSolid : label.palette.ink
    }
}

private struct TileActionStyle: ButtonStyle {
    let isOn: Bool
    @Environment(\.trackerLabel) private var label

    func makeBody(configuration: Configuration) -> some View {
        // A capsule until its words make it taller. Rounder than this, its curve
        // would cut across the end of the last line.
        let shape = RoundedRectangle.rounded(Size.target / 2)
        if isOn {
            configuration.label
                .background(label.palette.solid, in: shape)
                .solidRing(in: shape)
                .pressState(configuration.isPressed, in: shape, hover: .highlight)
        } else {
            configuration.label
                .background(Palette.surface, in: shape)
                .pressState(configuration.isPressed, in: shape, hover: .highlight)
        }
    }
}

#Preview("Tile") {
    let week: [Double?] = [nil, nil, nil, 8, nil, 6.1, nil]
    let letters = ["M", "T", "W", "T", "F", "S", "S"]
    ScrollView {
        Board(label: "Board, this week") {
            Tile(
                color: .brick, title: "Run", value: "14.1", unit: "/ 20 km", valueSize: .xl, note: "5.9 to go tonight",
                target: .perform {}, span: 2, layout: .row
            ) {
                MiniBars(values: week, labels: letters, pending: .amount(5.9), height: 72)
            }
            Tile(color: .slate, title: "Water", action: TileAction(label: "Add a glass of water", icon: .plus) {}) {
                Ring(value: 5, max: 8, size: Size.ringPhoneTile, unit: "glasses")
            }
            Tile(color: .moss, title: "Meditate", value: "13", unit: "days", valueSize: .lg) {
                DayBoxes(days: [.missed] + Array(repeating: .done, count: 13), size: .sm)
            }
            Tile(
                color: .plum, title: "Mood", offProfile: true, meta: "Average 3.3", target: .perform {}, selected: true,
                size: .auto, span: 2
            ) {
                MiniLine(values: [3, 4, 2, 3, 4, 4, nil], labels: letters, pending: true, height: 56)
            }
            Tile(
                color: .kraft, title: "Strength", value: "5", unit: "sessions", valueSize: .sm,
                action: TileAction(label: "Track this too: Strength", icon: .plus, text: "Track this too", held: true) {},
                size: .auto)
            Tile(
                color: .moss, title: "Garden log", more: MoreMenu(label: "More: report Garden log", items: [
                    MenuItem(title: "Report this tracker", icon: .flag) {},
                ]), note: "“Last tomatoes in. Beans are done.”", noteLines: 3,
                action: TileAction(label: "Track this too: Garden log", icon: .plus, text: "Track this too") {}, size: .auto)
            Tile(color: .grey, title: "Speed", valuePending: true, note: "All time · at least 25 km/h", size: .auto)
        }
        .padding(Space.gutter)
    }
    .background(Palette.page)
}

#Preview("Tile, dark, large text") {
    ScrollView {
        Board(label: "Board, this week") {
            Tile(color: .brick, title: "Run", value: "14.1", unit: "of 20 km", note: "5.9 to go tonight", span: 2, layout: .row) {
                MiniBars(values: [2, nil, 4, 8, nil, 6.1, nil], pending: .half)
            }
            Tile(color: .moss, title: "Stretch", meta: "Average 3.3", action: TileAction(label: "Stretch", icon: .check, pressed: true) {})
        }
        .padding(Space.gutter)
    }
    .background(Palette.page)
    .preferredColorScheme(.dark)
    .dynamicTypeSize(.accessibility3)
}
