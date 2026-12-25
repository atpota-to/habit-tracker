// The top of a flow (docs/ios/port/10-design-system.md §9.12; the web's
// `shell/FocusBar.jsx`): the way out, then progress or the flow's name, then
// the count. Drawn rather than a toolbar, whose items would each get their own
// glass and leave the progress no width. `App/FocusScreen.swift` puts it over
// a flow's page.

import SwiftUI
import TrackerKit

/// A flow's way out. On iPad its word shows, and `accessibilityLabel` starts
/// with that word: "Leave the check-in. Answers so far are saved".
struct FocusExit {
    var label: String
    var accessibilityLabel: String?
    var run: () -> Void

    init(_ label: String, accessibilityLabel: String? = nil, run: @escaping () -> Void) {
        self.label = label
        self.accessibilityLabel = accessibilityLabel
        self.run = run
    }
}

nonisolated enum FocusSurface: Sendable {
    /// Every flow but one: the page, the canvas on iPad.
    case light
    /// The check-in's own dark page.
    case checkin
}

struct FocusBar<Progress: View>: View {
    private let surface: FocusSurface
    private let layout: LayoutMode?
    private let exit: FocusExit?
    private let title: String?
    private let step: String?
    private let context: String?
    private let progress: Progress
    @Environment(\.layoutMode) private var screenLayout

    /// - Parameters:
    ///   - layout: The phone's arrangement or the iPad's; the screen's own
    ///     unless said.
    ///   - title: The middle's words when there is no progress.
    ///   - step: "3 of 6". VoiceOver hears it only where no progress says it.
    ///   - context: The right end on iPad: the check-in's name.
    ///   - progress: The middle: a `SegmentedProgress`.
    init(
        surface: FocusSurface = .light, layout: LayoutMode? = nil, exit: FocusExit?, title: String? = nil,
        step: String? = nil, context: String? = nil, @ViewBuilder progress: () -> Progress = { EmptyView() }
    ) {
        self.surface = surface
        self.layout = layout
        self.exit = exit
        self.title = title
        self.step = step
        self.context = context
        self.progress = progress()
    }

    var body: some View {
        // A flow may draw progress on a phone alone: with none, the middle is
        // its words.
        Group(subviews: progress) { arranged($0) }
            .foregroundStyle(surface == .checkin ? Palette.checkinInk : Palette.ink)
            .surfaceTone(surface == .checkin ? .checkin : .page)
    }

    @ViewBuilder private func arranged(_ progress: SubviewsCollection) -> some View {
        if isPhone {
            HStack(spacing: Space.s2) {
                exitButton.frame(minWidth: Size.target)
                centre(progress).frame(maxWidth: .infinity)
                HStack(spacing: 0) { count(besides: progress) }.frame(minWidth: Size.target, alignment: .trailing)
            }
            .padding(EdgeInsets(top: 10, leading: 6, bottom: 0, trailing: 12))
        } else if surface == .checkin {
            BarInset(share: 0.04, most: Space.s10) {
                BarColumns(gap: Space.s6, centreMax: 640) {
                    HStack(spacing: 0) { exitButton }
                    HStack(spacing: Space.s3) {
                        centre(progress)
                        count(besides: progress)
                    }
                    HStack(spacing: 0) { contextWords }
                }
            }
            .padding(.top, Space.s6)
        } else {
            BarInset(share: 0.03, most: Space.s8) {
                HStack(spacing: Space.s4) {
                    side(.leading) { exitButton.fixedSize() }
                    centre(progress)
                    side(.trailing) {
                        contextWords
                        count(besides: progress)
                    }
                }
            }
            .frame(minHeight: 64)
            .background { Palette.surface.ignoresSafeArea(edges: [.top, .horizontal]) }
            .hairline()
        }
    }

    /// An end of a light flow's bar, as wide as the other with nothing in it
    /// too, so the middle stays in the middle.
    private func side(_ edge: Alignment, @ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: Space.s3, content: content).frame(maxWidth: .infinity, alignment: edge)
    }

    private var isPhone: Bool { (layout ?? screenLayout) == .phone }
    private var dim: Color { surface == .checkin ? Palette.checkinDim : Palette.dim }

    @ViewBuilder private func centre(_ progress: SubviewsCollection) -> some View {
        if !progress.isEmpty {
            progress
        } else if let title {
            // Whole while the bar has the room: an even share of it cuts a long
            // name at the largest text sizes.
            Text(verbatim: title).type(.buttonSm).lineLimit(1).layoutPriority(1)
        } else {
            Color.clear.frame(height: 1).accessibilityHidden(true)
        }
    }

    @ViewBuilder private func count(besides progress: SubviewsCollection) -> some View {
        if let step {
            Text(verbatim: step).type(.secondary, weight: .bold).foregroundStyle(dim).lineLimit(1).fixedSize()
                .accessibilityHidden(!progress.isEmpty)
                // The bar's words stay a bar's size.
                .accessibilityShowsLargeContentViewer()
        }
    }

    @ViewBuilder private var contextWords: some View {
        if let context {
            Text(verbatim: context).type(.rowSm, weight: .bold).foregroundStyle(dim).lineLimit(1)
        }
    }

    @ViewBuilder private var exitButton: some View {
        if let exit {
            Button(action: exit.run) {
                HStack(spacing: Space.s2) {
                    ConceptIconView(.close, size: 20)
                    if !isPhone {
                        Text(verbatim: exit.label).type(.rowSm, weight: .bold)
                        KbdHint(DesignStrings.escapeKey)
                    }
                }
                .padding(.leading, isPhone ? 0 : surface == .checkin ? 8 : 6)
                .padding(.trailing, isPhone ? 0 : surface == .checkin ? 12 : 10)
            }
            .buttonStyle(BarButtonStyle())
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel(Text(verbatim: exit.accessibilityLabel ?? exit.label))
            .accessibilityShowsLargeContentViewer {
                ConceptIconView(.close)
                Text(verbatim: exit.label)
            }
            // The bar begins this far in, or further.
            .startsAfterWindowControls(isPhone ? 6 : Space.s4)
        }
    }
}

/// A bar's sides on iPad: a share of its width, from 16 up to the most it takes.
nonisolated struct BarInset: Layout {
    let share: CGFloat
    let most: CGFloat

    func inset(in width: CGFloat) -> CGFloat { min(most, max(Space.s4, width * share)) }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let bar = subviews.first else { return .zero }
        guard let width = proposal.width, width.isFinite else {
            let ideal = bar.sizeThatFits(.unspecified)
            return CGSize(width: ideal.width + 2 * Space.s4, height: ideal.height)
        }
        let room = ProposedViewSize(width: max(width - 2 * inset(in: width), 0), height: proposal.height)
        return CGSize(width: width, height: bar.sizeThatFits(room).height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let inset = inset(in: bounds.width)
        let room = ProposedViewSize(width: max(bounds.width - 2 * inset, 0), height: bounds.height)
        subviews.first?.place(at: CGPoint(x: bounds.minX + inset, y: bounds.minY), proposal: room)
    }
}

/// The way out, the middle and the check-in's name, the middle in the bar's
/// own middle. It gives way before the name does: on an iPad held upright the
/// bar has no room for both at their widest.
nonisolated struct BarColumns: Layout {
    let gap: CGFloat
    let centreMax: CGFloat

    /// How wide each side and the middle are. A long name takes a quarter of
    /// the room and is cut there.
    func columns(in width: CGFloat, start: CGFloat, end: CGFloat) -> (side: CGFloat, centre: CGFloat) {
        let room = max(width - 2 * gap, 0)
        let centre = min(centreMax, max(room - 2 * max(start, min(end, room / 4)), 0))
        return ((room - centre) / 2, centre)
    }

    private func columns(in width: CGFloat, _ subviews: Subviews) -> [ProposedViewSize] {
        let ideals = subviews.map { $0.sizeThatFits(.unspecified).width }
        let columns = columns(in: width, start: ideals[0], end: ideals[2])
        return [columns.side, columns.centre, columns.side].map { ProposedViewSize(width: $0, height: nil) }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard subviews.count == 3 else { return .zero }
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil }
            ?? subviews.reduce(2 * gap) { $0 + $1.sizeThatFits(.unspecified).width }
        let heights = zip(subviews, columns(in: width, subviews)).map { $0.sizeThatFits($1).height }
        return CGSize(width: width, height: heights.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard subviews.count == 3 else { return }
        let sizes = columns(in: bounds.width, subviews)
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.midY), anchor: .leading, proposal: sizes[0])
        subviews[1].place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: sizes[1])
        subviews[2].place(at: CGPoint(x: bounds.maxX, y: bounds.midY), anchor: .trailing, proposal: sizes[2])
    }
}

/// Words or an icon 44 high in a bar, in the colour of where it sits.
struct BarButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(minWidth: Size.target, minHeight: Size.target)
            .contentShape(.rounded(Radius.chip))
            .pressState(configuration.isPressed, in: .rounded(Radius.chip))
    }
}

#Preview("FocusBar", traits: .sizeThatFitsLayout) {
    VStack(spacing: Space.s4) {
        FocusBar(layout: .phone, exit: FocusExit("Cancel") {}, title: "New tracker", step: "2 of 4")
        FocusBar(layout: .desktop, exit: FocusExit("Cancel") {}, title: "New tracker", step: "2 of 4")
        FocusBar(
            surface: .checkin, layout: .desktop,
            exit: FocusExit("Leave", accessibilityLabel: "Leave the check-in. Answers so far are saved") {},
            step: "3 of 6", context: "Evening check-in"
        )
        .padding(.bottom)
        .background(Palette.checkinPage)
    }
    .background(Palette.page)
}
