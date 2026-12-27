// The iPad's panel for the selected tracker (docs/ios/port/10-design-system.md
// §9.2; the web's `Inspector.jsx`). It is what goes in the system's inspector:
//
//     .inspector(isPresented: $isOpen) {
//         InspectorPanel(title: "Run", …) { … }.inspectorColumnWidth(Size.inspectorW)
//     }

import SwiftUI
import TrackerKit

struct InspectorPanel<Icon: View, Actions: View, Foot: View, Content: View>: View {
    private let title: String
    private let headingLevel: Int
    private let icon: Icon
    private let titleFocusable: Bool
    private let actions: Actions
    private let onClose: (() -> Void)?
    private let closeLabel: String
    private let escapeCloses: Bool
    private let foot: Foot
    private let content: Content
    @AccessibilityFocusState private var isTitleFocused: Bool
    @Environment(\.dynamicTypeSize) private var textSize

    /// - Parameters:
    ///   - icon: What leads the title, a `RowIcon`.
    ///   - titleFocusable: Moves VoiceOver to the title as the panel opens. The
    ///     screen moves it back as the panel closes.
    ///   - actions: Between the title and the close button: a small Edit.
    ///   - escapeCloses: Whether Esc presses the close button: not while the
    ///     keyboard is in a field beside the panel.
    ///   - foot: Stays put under the body: a quick pick beside "Log Run".
    init(
        title: String, headingLevel: Int = 2, @ViewBuilder icon: () -> Icon = { EmptyView() },
        titleFocusable: Bool = false, @ViewBuilder actions: () -> Actions = { EmptyView() },
        onClose: (() -> Void)? = nil, closeLabel: String = DesignStrings.closePanel, escapeCloses: Bool = true,
        @ViewBuilder foot: () -> Foot = { EmptyView() }, @ViewBuilder content: () -> Content
    ) {
        self.title = title
        self.headingLevel = headingLevel
        self.icon = icon()
        self.titleFocusable = titleFocusable
        self.actions = actions()
        self.onClose = onClose
        self.closeLabel = closeLabel
        self.escapeCloses = escapeCloses
        self.foot = foot()
        self.content = content()
    }

    private static var side: CGFloat { 24 }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            head
                .padding(.horizontal, Self.side)
            ScrollView {
                content.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, Self.side)
            }
            .scrollEdges()
            if Foot.self != EmptyView.self {
                ButtonRow(spacing: Space.s2) { foot }
                    .padding(.top, Space.s4)
                    .padding(.horizontal, Self.side)
            }
        }
        .padding(.top, 28)
        .padding(.bottom, 24)
        .frame(maxWidth: Size.inspectorW, maxHeight: .infinity, alignment: .top)
        .foregroundStyle(Palette.ink)
        .background(Palette.surface)
        .overlay(alignment: .leading) {
            Rectangle().fill(Palette.rule).frame(width: 1).ignoresSafeArea()
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: title))
        .onAppear { if titleFocusable { isTitleFocused = true } }
    }

    /// In one line, or with the title in a line of its own at the largest text
    /// sizes, where the buttons would leave it no room. It is read first
    /// either way.
    @ViewBuilder private var head: some View {
        if textSize.isAccessibilitySize {
            VStack(alignment: .leading, spacing: Space.s1) {
                HStack(spacing: Space.s2) {
                    icon
                    Spacer(minLength: 0)
                    buttons
                }
                heading.accessibilitySortPriority(1)
            }
            .accessibilityElement(children: .contain)
        } else {
            HStack(spacing: Space.s2) {
                icon
                heading
                buttons
            }
        }
    }

    private var heading: some View {
        Text(verbatim: title)
            .type(.sheet)
            .frame(maxWidth: .infinity, alignment: .leading)
            .heading(headingLevel)
            .accessibilityFocused($isTitleFocused)
    }

    @ViewBuilder private var buttons: some View {
        actions
        if let onClose {
            IconButton(label: closeLabel, icon: .close, variant: .bare, action: onClose)
                .keyboardShortcut(escapeCloses ? .cancelAction : nil)
        }
    }
}

#Preview("InspectorPanel") {
    HStack(spacing: 0) {
        Palette.canvas
        InspectorPanel(
            title: "Run",
            actions: { Button("Edit") {}.buttonStyle(.concept(.secondary, size: .sm)) },
            onClose: {},
            foot: {
                Pick("5 km", size: .lg) {}
                Button("Log Run") {}.buttonStyle(.concept(.label, size: .md, full: true))
            }
        ) {
            VStack(alignment: .leading, spacing: Space.s4) {
                ForEach(0..<30) { Text(verbatim: "Row \($0)").type(.row) }
            }
        }
        .trackerLabel(.brick)
    }
}
