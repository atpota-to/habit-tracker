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
            HStack(spacing: Space.s6) {
                exitButton.fixedSize().frame(minWidth: Self.checkinSide, maxWidth: .infinity, alignment: .leading)
                HStack(spacing: Space.s3) {
                    centre(progress)
                    count(besides: progress)
                }
                .frame(maxWidth: 640).layoutPriority(1)
                // Kept where there is no name to say, or the middle moves over.
                HStack(spacing: 0) { contextWords }.frame(minWidth: Self.checkinSide, maxWidth: .infinity, alignment: .trailing)
            }
            .padding(.top, Space.s6)
            .padding(.horizontal, Space.s10)
        } else {
            HStack(spacing: Space.s4) {
                side(.leading) { exitButton.fixedSize() }
                centre(progress)
                side(.trailing) {
                    contextWords
                    count(besides: progress)
                }
            }
            .padding(.horizontal, Space.s6)
            .frame(minHeight: 64)
            .background { Palette.surface.ignoresSafeArea(edges: .top) }
            .hairline()
        }
    }

    /// Room each side of a check-in's progress for "Evening check-in": an iPad
    /// upright has less than the progress would take.
    private static var checkinSide: CGFloat { 124 }

    /// An end of the iPad's bar, as wide as the other with nothing in it too,
    /// so the middle stays in the middle.
    private func side(_ edge: Alignment, @ViewBuilder _ content: () -> some View) -> some View {
        HStack(spacing: Space.s3, content: content).frame(maxWidth: .infinity, alignment: edge)
    }

    private var isPhone: Bool { (layout ?? screenLayout) == .phone }
    private var dim: Color { surface == .checkin ? Palette.checkinDim : Palette.dim }

    @ViewBuilder private func centre(_ progress: SubviewsCollection) -> some View {
        if !progress.isEmpty {
            progress
        } else if let title {
            Text(verbatim: title).type(.buttonSm).lineLimit(1)
        } else {
            Color.clear.frame(height: 1).accessibilityHidden(true)
        }
    }

    @ViewBuilder private func count(besides progress: SubviewsCollection) -> some View {
        if let step {
            Text(verbatim: step).type(.secondary, weight: .bold).foregroundStyle(dim).lineLimit(1).fixedSize()
                .accessibilityHidden(!progress.isEmpty)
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
                .padding(.leading, isPhone ? 0 : 8)
                .padding(.trailing, isPhone ? 0 : 12)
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
