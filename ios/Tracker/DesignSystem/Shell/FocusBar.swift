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
        arranged
            .foregroundStyle(surface == .checkin ? Palette.checkinInk : Palette.ink)
            .surfaceTone(surface == .checkin ? .checkin : .page)
    }

    @ViewBuilder private var arranged: some View {
        if isPhone {
            HStack(spacing: Space.s2) {
                exitButton.frame(minWidth: Size.target)
                centre.frame(maxWidth: .infinity)
                HStack(spacing: 0) { count }.frame(minWidth: Size.target, alignment: .trailing)
            }
            .padding(EdgeInsets(top: 10, leading: 6, bottom: 0, trailing: 12))
        } else if surface == .checkin {
            BarInset(share: 0.04, most: Space.s10) {
                HStack(spacing: Space.s6) {
                    exitButton.fixedSize().frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: Space.s3) {
                        centre
                        count
                    }
                    .frame(maxWidth: 640).layoutPriority(1)
                    contextWords.frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .padding(.top, Space.s6)
        } else {
            BarInset(share: 0.03, most: Space.s8) {
                HStack(spacing: Space.s4) {
                    exitButton.fixedSize().frame(maxWidth: .infinity, alignment: .leading)
                    centre
                    HStack(spacing: Space.s3) {
                        contextWords
                        count
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .frame(minHeight: 64)
            .background { Palette.surface.ignoresSafeArea(edges: .top) }
            .hairline()
        }
    }

    private var isPhone: Bool { (layout ?? screenLayout) == .phone }
    private var hasProgress: Bool { Progress.self != EmptyView.self }
    private var dim: Color { surface == .checkin ? Palette.checkinDim : Palette.dim }

    @ViewBuilder private var centre: some View {
        if hasProgress {
            progress
        } else if let title {
            Text(verbatim: title).type(.buttonSm).lineLimit(1)
        } else {
            Color.clear.frame(height: 1).accessibilityHidden(true)
        }
    }

    @ViewBuilder private var count: some View {
        if let step {
            Text(verbatim: step).type(.secondary, weight: .bold).foregroundStyle(dim).lineLimit(1).fixedSize()
                .accessibilityHidden(hasProgress)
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
