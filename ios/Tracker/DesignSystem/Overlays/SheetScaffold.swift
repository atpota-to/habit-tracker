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
import Synchronization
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
    /// Whether the keyboard was up when the sheet last stood still, and nil
    /// while it moves.
    @State private var rested: Bool? = false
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
        let _ = SheetProbe.note("\(title) \(layout) safe=\(safeBottom) head=\(headHeight) content=\(contentHeight) foot=\(footHeight) bottom=\(bottom) height=\(height) rested=\(String(describing: rested)) scrolls=\(scrolls) pulled=\(canBePulled) low=\(isLow)")
        VStack(spacing: 0) {
            if !headScrolls { head }
            if has(Content.self) || headScrolls { middle }
            if has(Foot.self), !footScrolls { footer }
        }
        .padding(.bottom, bottom)
        .standsStill(natural: height, rested: rested)
        .frame(maxHeight: layout == .phone ? .infinity : nil, alignment: .top)
        .foregroundStyle(Palette.ink)
        .surfaceTone(.page)
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { SheetProbe.note("  safe -> \($0)"); safeBottom = $0 }
        .task(id: [scrolls, isTyping]) {
            // Once it stands still: it scrolls while it comes up at half the
            // screen too, and the system goes by the heights it had then.
            guard !isTyping, (try? await Task.sleep(for: .milliseconds(400))) != nil else { return }
            canBePulled = scrolls
        }
        .task(id: isTyping) {
            if rested != isTyping { rested = nil }
            guard (try? await Task.sleep(for: .seconds(Self.keyboardMoves))) != nil else { return }
            rested = isTyping
        }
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
        .scrollEdges(after: isTyping && rested != true ? Self.keyboardMoves : 0)
        .keepsTypingInView()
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

    /// What all of it comes to, and 0 before it has been laid out.
    private var height: CGFloat {
        let parts = (headScrolls ? 0 : headHeight) + contentHeight + (footScrolls ? 0 : footHeight)
        return parts > 0 ? parts + bottom : 0
    }

    private var isTyping: Bool { SheetRoom.isKeyboard(safeBottom) }

    /// How long a keyboard takes to come or go.
    private static var keyboardMoves: TimeInterval { 0.4 }

    private func has<Part: View>(_ part: Part.Type) -> Bool { part != EmptyView.self }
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

nonisolated enum SheetProbe {
    static let box = Mutex<(n: Int, held: [String], set: Bool)>((0, [], false))
    static func note(_ s: @autoclosure () -> String) {
        let asks = box.withLock { b -> Bool in
            b.n += 1
            if b.n < 4000 || b.n % 5000 < 40 { b.held.append("\(Date().timeIntervalSince1970) \(b.n) \(s())") }
            defer { b.set = true }
            return !b.set
        }
        if asks { DispatchQueue.global().asyncAfter(deadline: .now() + 0.7) { flush() } }
    }
    static func flush() {
        let all = box.withLock { b in defer { b.held = []; b.set = false }; return b.held }
        let at = URL.temporaryDirectory.appending(path: "preview-sheet.log"), line = Data((all.joined(separator: "\n") + "\n").utf8)
        if let h = try? FileHandle(forWritingTo: at) { h.seekToEndOfFile(); h.write(line); try? h.close() } else { try? line.write(to: at) }
    }
}
