// What a sheet holds (docs/ios/port/10-design-system.md §9.7; the web's
// `Sheet.jsx`, `Dialog.jsx`): a head that says what it is for, the middle,
// which scrolls when it must, and the buttons at its foot. The system presents
// it, as tall as what is in it on iPhone and as a centred form on iPad:
//
//     .sheet(isPresented: $isLogging) {
//         SheetScaffold(title: "Log a run", description: "This week: 14.1 of 20 km") {
//             …
//         } footer: {
//             Button("Cancel") { … }.buttonStyle(.concept(.secondary)).keyboardShortcut(.cancelAction)
//             Button("Log 5.9 km") { … }.buttonStyle(.concept(.label, full: true))
//         }
//     }

import SwiftUI
import TrackerKit

struct SheetScaffold<Leading: View, Content: View, Foot: View>: View {
    private let title: String
    private let description: String?
    private let privacy: String?
    private let leading: Leading
    private let showClose: Bool
    private let closeLabel: String
    private let closeDisabled: Bool
    private let escapeCloses: Bool
    private let onClose: (() -> Void)?
    private let content: Content
    private let foot: Foot

    @State private var headHeight: CGFloat = 0
    @State private var contentHeight: CGFloat = 0
    @State private var footHeight: CGFloat = 0
    @State private var safeBottom: CGFloat = 0
    @State private var isSettled = false
    @State private var scrolls = false
    @State private var canBePulled = false
    @AccessibilityFocusState private var isAtTitle: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(\.verticalSizeClass) private var windowHeight

    /// - Parameters:
    ///   - privacy: Who can see what is sent from it, under the description and
    ///     as whole as it: the head doesn't scroll.
    ///   - leading: Before the title, at its own size: a tracker's icon, a
    ///     book's cover.
    ///   - showClose: The × at the head's end; `false` where Cancel is in the
    ///     foot and the sheet is a question.
    ///   - closeDisabled: Nothing closes it: a post is on its way.
    ///   - escapeCloses: Whether Esc is the ×'s. `false` where a Close or a
    ///     Cancel in the foot carries `.keyboardShortcut(.cancelAction)`, since
    ///     one key has one owner.
    ///   - onClose: Runs in place of the system's dismissal when the × is
    ///     pressed.
    init(
        title: String, description: String? = nil, privacy: String? = nil, leading: Leading = EmptyView(),
        showClose: Bool = true, closeLabel: String = DesignStrings.close, closeDisabled: Bool = false,
        escapeCloses: Bool = true, onClose: (() -> Void)? = nil, @ViewBuilder content: () -> Content,
        @ViewBuilder footer: () -> Foot = { EmptyView() }
    ) {
        self.title = title
        self.description = description
        self.privacy = privacy
        self.leading = leading
        self.showClose = showClose
        self.closeLabel = closeLabel
        self.closeDisabled = closeDisabled
        self.escapeCloses = escapeCloses
        self.onClose = onClose
        self.content = content()
        self.foot = footer()
    }

    var body: some View {
        SheetRoom(natural: height, isTyping: isTyping, isSettled: isSettled) {
            VStack(spacing: 0) {
                if !headScrolls { head }
                if has(Content.self) || headScrolls { middle }
                if has(Foot.self), !footScrolls { footer }
            }
            .padding(.bottom, bottom)
        }
        .frame(maxHeight: layout == .phone ? .infinity : nil, alignment: .top)
        .foregroundStyle(Palette.ink)
        .surfaceTone(.page)
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { safeBottom = $0 }
        .onChange(of: [scrolls, isTyping]) { if !isTyping { canBePulled = scrolls } }
        .task(id: safeBottom) {
            guard (try? await Task.sleep(for: .milliseconds(100))) != nil else { return }
            isSettled = isTyping
        }
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { MotionProbe.say("sheet frame \($0)") }
        .onChange(of: safeBottom) { MotionProbe.say("safeBottom \($1)") }
        .onChange(of: detents) { MotionProbe.say("detents \($1)") }
        .accessibilityDefaultFocus($isAtTitle, true)
        .presentationBackground(Palette.surface)
        .presentationCornerRadius(layout == .phone ? Radius.sheet : Radius.cardLarge)
        .presentationDragIndicator(layout == .phone ? .visible : .hidden)
        .presentationDetents(detents)
        .presentationSizing(DialogSizing())
        .interactiveDismissDisabled(closeDisabled)
        // A page's own sheet; one the app opens is marked already.
        .marksSheet()
    }

    // MARK: Head

    private var head: some View {
        HStack(alignment: has(Leading.self) ? .center : .top, spacing: Space.s3) {
            if has(Leading.self) { leading.fixedSize() }
            VStack(alignment: .leading, spacing: has(Leading.self) ? 0 : Space.s1) {
                Text(verbatim: title)
                    .type(has(Leading.self) ? .sheetTitleWithIcon : .sheet)
                    .heading(1)
                    .accessibilityFocused($isAtTitle)
                if let description {
                    Text(verbatim: HandleBreaks.text(description))
                        .type(has(Leading.self) ? .caption : .secondary, weight: has(Leading.self) ? .semibold : .medium)
                        .foregroundStyle(Palette.dim)
                        .accessibilityLabel(Text(verbatim: description))
                }
                if let privacy {
                    PrivacyNote(kind: .offProfile, size: .md) { Text(verbatim: privacy) }
                        .padding(.top, description == nil ? 0 : Space.s1)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, has(Leading.self) ? 0 : Space.s1)
            // Before the ×, which starts higher than the description does.
            .accessibilitySortPriority(1)
            if showClose {
                IconButton(label: closeLabel, icon: .close, iconSize: 18, action: close)
                    .keyboardShortcut(escapeCloses ? .cancelAction : nil)
                    .disabled(closeDisabled)
                    .padding(.trailing, -6)
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, layout == .phone ? Self.underGrabber : Space.s6)
        .padding(.horizontal, headScrolls ? 0 : side)
        .accessibilityElement(children: .contain)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headHeight = $0 }
        .background { ProbeMark(name: "head") }
    }

    private func close() {
        if let onClose { onClose() } else { dismiss() }
    }

    /// The grabber's own room, and the web's 14 under it.
    private static var underGrabber: CGFloat { 29 }

    // MARK: Middle and foot

    /// Room for a field and its label. The keyboard takes its height from a
    /// sheet as tall as what is in it, and a middle left with none loses the
    /// field being typed in, and the keyboard with it. Asked for this much, the
    /// system raises the sheet instead.
    private var leastMiddle: CGFloat { isLow ? 80 : 120 }

    private var middle: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if headScrolls { head }
                if has(Content.self) {
                    // In a stack, since what draws nothing takes no padding.
                    VStack(alignment: .leading, spacing: 0) { content }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, Space.s4)
                        .padding(.bottom, Space.s1)
                }
                if has(Foot.self), footScrolls { footer.padding(.horizontal, -side) }
            }
            .padding(.horizontal, side)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .frame(minHeight: min(contentHeight, leastMiddle))
        .scrollBounceBehavior(.basedOnSize)
        .scrollEdges()
        .keepsTypingInView()
        .background { ProbeMark(name: "middle") }
        .onScrollGeometryChange(for: Bool.self) { $0.contentSize.height > $0.visibleRect.height + 1 } action: {
            scrolls = $1
        }
    }

    private var footer: some View {
        ButtonRow(spacing: Space.s2) { foot }
            .frame(maxWidth: .infinity, alignment: .leading)
            // With nothing between them, the head and the foot stay as far apart
            // as an empty body would hold them.
            .padding(.top, has(Content.self) ? Space.s4 : Space.s4 + Space.s5)
            .padding(.horizontal, side)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { footHeight = $0 }
            .background { ProbeMark(name: "foot") }
    }

    /// At the largest text, and on a phone on its side, the head goes with the
    /// middle, or the two of them and the foot would leave it no room.
    private var headScrolls: Bool { textSize.isAccessibilitySize || isLow }

    /// With both, a keyboard leaves about 140 points, which the buttons alone
    /// would fill: they go with the middle too.
    private var footScrolls: Bool { isLow && textSize.isAccessibilitySize && isTyping }

    /// A phone on its side.
    private var isLow: Bool { windowHeight == .compact }

    private var side: CGFloat { layout == .phone ? Space.s4 : Space.s6 }

    /// At least 28 from the bottom edge, and 12 over the home indicator.
    private var bottom: CGFloat { layout == .phone ? max(Space.s7 - safeBottom, Space.s3) : Space.s6 }

    // MARK: Size

    /// As tall as what is in it. One with more than the screen holds can be
    /// pulled to its full height on iPhone. A middle the keyboard squeezes
    /// scrolls too, and so does an iPad's while its form grows to size: offered
    /// the full height then, the system takes it for the keyboard.
    private var detents: Set<PresentationDetent> {
        guard height > 0 else { return [.medium] }
        return canBePulled && layout == .phone ? [.height(height), .large] : [.height(height)]
    }

    /// What all of it comes to; nothing before it has been laid out.
    private var height: CGFloat {
        let parts = (headScrolls ? 0 : headHeight) + contentHeight + (footScrolls ? 0 : footHeight)
        return parts > 0 ? parts + bottom : 0
    }

    /// Only a keyboard takes this much of a sheet's foot. Its notifications come
    /// after the room has gone.
    private var isTyping: Bool { safeBottom > 100 }

    private func has<Part: View>(_ part: Part.Type) -> Bool { part != EmptyView.self }
}

/// Holds what is in a phone's sheet at its own height, from the sheet's top.
private struct SheetRoom<Content: View>: View {
    let natural: CGFloat
    let isTyping: Bool
    let isSettled: Bool
    @ViewBuilder let content: Content
    @Environment(\.sheetFillsScreen) private var fills

    private static var isPhone: Bool { UIDevice.current.userInterfaceIdiom == .phone }

    var body: some View {
        if Self.isPhone {
            GeometryReader { proxy in
                let h = height(proxy.size.height, proxy.safeAreaInsets.bottom)
                let _ = MotionProbe.say("layout room \(proxy.size.height) inset \(proxy.safeAreaInsets.bottom) -> \(h)")
                content.frame(height: h, alignment: .top)
            }
            .frame(idealHeight: natural)
        } else {
            content
        }
    }

    private func height(_ room: CGFloat, _ inset: CGFloat) -> CGFloat {
        let keyboard = inset > 100
        guard natural > 0, !fills, keyboard || isSettled else { return room }
        let window = UIWindow.inFront
        let tallest = window.map { $0.bounds.height - $0.safeAreaInsets.top } ?? 0
        return min(natural, keyboard && !isSettled ? max(room, tallest - inset) : room)
    }
}

extension EnvironmentValues {
    /// Whether the sheet stands at the screen's whole height, whatever is in it.
    @Entry var sheetFillsScreen = false
}

/// The iPad's dialog: at most 520 wide, as tall as what is in it.
private struct DialogSizing: PresentationSizing {
    func proposedSize(for root: PresentationSizingRoot, context: PresentationSizingContext) -> ProposedViewSize {
        ProposedViewSize(root.sizeThatFits(ProposedViewSize(width: Size.dialogMax, height: nil)))
    }
}

#Preview("SheetScaffold") {
    @Previewable @State var isOpen = true
    Button("Leave the challenge") { isOpen = true }
        .buttonStyle(.concept(.secondary))
        .sheet(isPresented: $isOpen) {
            SheetScaffold(
                title: "Leave Autumn kilometres?", description: "Your name comes off the board. Your runs stay yours."
            ) {
                Text(verbatim: "Anything else it asks.").type(.body)
            } footer: {
                Button("Cancel") { isOpen = false }.buttonStyle(.concept(.secondary))
                Button("Leave") { isOpen = false }.buttonStyle(.concept(.primary, full: true))
            }
        }
}
