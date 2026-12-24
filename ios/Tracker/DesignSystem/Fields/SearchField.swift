// A search inside a page's content (docs/ios/port/10-design-system.md §9.5; the
// web's `SearchField.jsx`): an idea among the presets. A page searched as a
// whole has the system's `.searchable`.

import SwiftUI
import TrackerKit

nonisolated enum SearchFieldSize: Sendable, CaseIterable {
    case md
    /// In a header.
    case sm
}

struct ConceptSearchField: View {
    private let label: String
    @Binding private var text: String
    private let prompt: String?
    private let size: SearchFieldSize
    private let kbd: String?
    private let hint: String?
    private let focus: FocusState<Bool>.Binding?
    private let onClear: (() -> Void)?

    @FocusState private var isFocused: Bool
    @Environment(\.layoutMode) private var layout
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.dynamicTypeSize) private var textSize

    /// - Parameters:
    ///   - kbd: The key that opens it, shown while it waits on iPad.
    ///   - hint: What VoiceOver reads after it: the words by it on the screen.
    ///   - focus: The screen's own hold on its focus.
    ///   - onClear: Shows a clear button while there is something to clear, and
    ///     is called once it has.
    init(
        label: String = DesignStrings.search, text: Binding<String>, prompt: String? = nil, size: SearchFieldSize = .md,
        kbd: String? = nil, hint: String? = nil, focus: FocusState<Bool>.Binding? = nil, onClear: (() -> Void)? = nil
    ) {
        self.label = label
        _text = text
        self.prompt = prompt
        self.size = size
        self.kbd = kbd
        self.hint = hint
        self.focus = focus
        self.onClear = onClear
    }

    var body: some View {
        HStack(spacing: size == .md ? 10 : Space.s2) {
            ConceptIconView(.search, size: size == .md ? 20 : 18, relativeTo: .callout).foregroundStyle(Palette.dim)
            ZStack(alignment: .leading) {
                if wrapsPrompt {
                    // Still there under what is typed, so that the box keeps its height.
                    promptText(prompt ?? "").type(role, weight: .regular)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.vertical, Space.s2)
                        .opacity(text.isEmpty ? 1 : 0)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
                TextField(text: $text, prompt: promptText(wrapsPrompt ? "" : prompt ?? "")) { Text(verbatim: label) }
                    .type(role, weight: .regular)
                    .foregroundStyle(isEnabled ? Palette.ink : Palette.dim)
                    .focused($isFocused)
                    .modifier(FocusedToo(focus: focus))
                    .takesReturn()
                    .submitLabel(.search)
                    .accessibilityLabel(Text(verbatim: label))
                    .accessibilityHint(Text(verbatim: hint ?? ""))
                    .accessibilityAddTraits(.isSearchField)
            }
            if let kbd, !isFocused, text.isEmpty, layout == .desktop { KbdHint(kbd) }
            if let onClear, !text.isEmpty {
                Button {
                    text = ""
                    isFocused = true
                    onClear()
                } label: {
                    ConceptIconView(.close, size: 16, relativeTo: .callout, weight: .bold).hitTarget()
                }
                .buttonStyle(ClearStyle())
                .accessibilityLabel(Text(verbatim: DesignStrings.clearSearch))
                .padding(.trailing, size == .md ? -Space.s3 : -Space.s2)
            }
        }
        .padding(.leading, size == .md ? Space.s4 : 14)
        .padding(.trailing, size == .md ? Space.s4 : Space.s2)
        .frame(minHeight: size == .md ? Size.fieldH : Size.target)
        .modifier(
            FieldBox(
                isFocused: isFocused, isInvalid: false, isReadOnly: false, isDisabled: !isEnabled,
                radius: size == .md ? Radius.pick : Radius.chip
            ) { isFocused = true })
    }

    private var role: TypeRole { size == .md ? .row : .rowSm }

    /// The system shrinks a prompt that doesn't fit its field. At the largest
    /// text sizes it is drawn here instead, on as many lines as it takes.
    private var wrapsPrompt: Bool { textSize.isAccessibilitySize && prompt?.isEmpty == false }

    private func promptText(_ words: String) -> Text {
        Text(verbatim: words).foregroundStyle(Palette.placeholder)
    }
}

/// Quiet until the pointer or a finger is on it.
private struct ClearStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ClearDrawing(label: configuration.label, isPressed: configuration.isPressed)
    }

    private struct ClearDrawing<Label: View>: View {
        let label: Label
        let isPressed: Bool
        @State private var isHovered = false

        var body: some View {
            label
                .foregroundStyle(isPressed || isHovered ? Palette.ink : Palette.dim)
                .contentShape(.hoverEffect, .circle)
                .hoverEffect(.highlight)
                .onHover { isHovered = $0 }
        }
    }
}

#Preview("ConceptSearchField") {
    @Previewable @State var ideas = ""
    @Previewable @State var people = "mira"
    VStack(spacing: Space.s4) {
        ConceptSearchField(label: "Search ideas", text: $ideas, prompt: "Or search ideas: water, sleep, guitar")
        ConceptSearchField(label: "Find people", text: $people, onClear: {})
        ConceptSearchField(label: "Search trackers", text: $ideas, prompt: "Search trackers", size: .sm, kbd: "/")
            .environment(\.layoutMode, .desktop)
            .environment(\.keyboardHintsVisible, true)
    }
    .padding()
    .background(Palette.page)
}
