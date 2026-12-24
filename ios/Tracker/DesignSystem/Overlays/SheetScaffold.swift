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
    @State private var scrolls = false
    @State private var isTyping = false
    @State private var fit = SheetFit()
    @AccessibilityFocusState private var isAtTitle: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var textSize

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
        VStack(spacing: 0) {
            if !headScrolls { head }
            if has(Content.self) || headScrolls { middle }
            if has(Foot.self) { footer }
        }
        .padding(.bottom, bottom)
        .frame(maxHeight: layout == .phone ? .infinity : nil, alignment: .top)
        .foregroundStyle(Palette.ink)
        .surfaceTone(.page)
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.bottom } action: { safeBottom = $0 }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in isTyping = true }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidHideNotification)) { _ in isTyping = false }
        .onChange(of: SheetFit.Need(height: height, scrolls: scrolls, isTyping: isTyping), initial: true) {
            fit.take($1)
            SheetProbe.log("need \($1.height) scrolls \($1.scrolls) typing \($1.isTyping) -> \(fit.height) pulled \(fit.canBePulled) | head \(headHeight) content \(contentHeight) foot \(footHeight) safe \(safeBottom)")
        }
        .onAppear { SheetProbe.watch() }
        .accessibilityDefaultFocus($isAtTitle, true)
        .presentationBackground(Palette.surface)
        .presentationCornerRadius(layout == .phone ? Radius.sheet : Radius.cardLarge)
        .presentationDragIndicator(layout == .phone ? .visible : .hidden)
        .presentationDetents(detents)
        .presentationSizing(DialogSizing())
        .interactiveDismissDisabled(closeDisabled)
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
    private static var leastMiddle: CGFloat { 120 }

    private var middle: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if headScrolls { head }
                if has(Content.self) {
                    content
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, Space.s4)
                        .padding(.bottom, Space.s1)
                }
            }
            .padding(.horizontal, side)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
        }
        .frame(minHeight: min(contentHeight, Self.leastMiddle))
        .scrollBounceBehavior(.basedOnSize)
        .scrollEdges()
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

    /// At the largest text the head goes with the middle, or the two of them
    /// and the foot would leave it no room.
    private var headScrolls: Bool { textSize.isAccessibilitySize }

    private var side: CGFloat { layout == .phone ? Space.s4 : Space.s6 }

    /// At least 28 from the bottom edge, and 12 over the home indicator.
    private var bottom: CGFloat { layout == .phone ? max(Space.s7 - safeBottom, Space.s3) : Space.s6 }

    // MARK: Size

    /// As tall as what is in it. One with more than the screen holds can be
    /// pulled to its full height.
    private var detents: Set<PresentationDetent> {
        guard fit.height > 0 else { return [.medium] }
        return fit.canBePulled ? [.height(fit.height), .large] : [.height(fit.height)]
    }

    /// 0 until any of it has been measured.
    private var height: CGFloat {
        let parts = (headScrolls ? 0 : headHeight) + contentHeight + footHeight
        return parts > 0 ? parts + bottom : 0
    }

    private func has<Part: View>(_ part: Part.Type) -> Bool { part != EmptyView.self }
}

extension SheetScaffold where Content == EmptyView {
    /// A question and its answers, with nothing between them.
    init(
        title: String, description: String? = nil, leading: Leading = EmptyView(), showClose: Bool = true,
        closeLabel: String = DesignStrings.close, closeDisabled: Bool = false, escapeCloses: Bool = true,
        onClose: (() -> Void)? = nil, @ViewBuilder footer: () -> Foot
    ) {
        self.init(
            title: title, description: description, leading: leading, showClose: showClose, closeLabel: closeLabel,
            closeDisabled: closeDisabled, escapeCloses: escapeCloses, onClose: onClose, content: { EmptyView() },
            footer: footer)
    }
}

/// What a sheet asks the system for. Under a keyboard it only grows: one that
/// shrinks there, as when a field's error goes at the first letter, loses its
/// keyboard for a second, and one that could be pulled to its full height is
/// pulled there by the keyboard, which is what makes it scroll.
nonisolated struct SheetFit: Equatable {
    struct Need: Equatable {
        var height: CGFloat
        var scrolls: Bool
        var isTyping: Bool
    }

    private(set) var height: CGFloat = 0
    private(set) var canBePulled = false

    mutating func take(_ need: Need) {
        height = need.isTyping ? max(height, need.height) : need.height
        if !need.isTyping { canBePulled = need.scrolls }
    }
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


@MainActor enum SheetProbe {
    static let start = Date()
    static var last = ""
    static func log(_ words: String) {
        let path = "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/a57-boards/probe.txt"
        let line = String(format: "%.2f ", Date().timeIntervalSince(start)) + words + "\n"
        if let h = FileHandle(forWritingAtPath: path) { h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close() }
    }
    static func watch() {
        log("== appear")
        for name in [UIResponder.keyboardWillShowNotification, UIResponder.keyboardDidShowNotification, UIResponder.keyboardWillHideNotification, UIResponder.keyboardDidHideNotification] {
            _ = NotificationCenter.default.addObserver(forName: name, object: nil, queue: nil) { note in
                let words = "\(name.rawValue) \(note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] ?? "")"
                MainActor.assumeIsolated { log(words) }
            }
        }
        Task {
            for _ in 0..<400 {
                try? await Task.sleep(for: .milliseconds(30))
                guard let scene = UIApplication.shared.connectedScenes.first as? UIWindowScene, var top = scene.keyWindow?.rootViewController else { continue }
                while let next = top.presentedViewController { top = next }
                guard let sheet = top.sheetPresentationController else { continue }
                let ids = sheet.detents.map { $0.identifier.rawValue }
                let now = "sheet selected \(sheet.selectedDetentIdentifier?.rawValue ?? "nil") of \(ids) frame \(top.view.window.map { top.view.convert(top.view.bounds, to: $0) } ?? .zero) safe \(top.view.safeAreaInsets.bottom)"
                if now != last { last = now; log(now) }
            }
        }
    }
}
