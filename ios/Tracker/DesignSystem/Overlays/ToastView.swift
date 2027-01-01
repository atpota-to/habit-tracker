// One toast, drawn (docs/ios/port/10-design-system.md §9.7; the web's
// `Toast.jsx`): what just happened, and the way back from it. When it comes
// and goes is TrackerKit's `ToastCenter`, and where it sits the shell's
// `ToastHost`, which gives a leaving one its transition.

import SwiftUI
import TrackerKit

nonisolated enum ToastTone: Sendable, CaseIterable {
    case `default`
    /// An outline of ink and an icon, never red.
    case error
}

struct ToastView: View {
    private enum Part: Hashable {
        case words, action, dismiss
    }

    private let message: String
    private let tone: ToastTone
    private let icon: ConceptIcon?
    private let action: (label: String, run: () -> Void)?
    private let takesFocus: Bool
    private let onDismiss: (() -> Void)?
    private let dismissLabel: String
    private let onHold: (Bool) -> Void
    private let onControls: ([CGRect]) -> Void

    @State private var controls: [Part: CGRect] = [:]
    @State private var isHovered = false
    @FocusState private var focus: Part?
    @AccessibilityFocusState private var voiceOverFocus: Part?
    @Environment(\.dynamicTypeSize) private var textSize

    /// - Parameters:
    ///   - icon: Before the words; an error has its own.
    ///   - action: The one thing to do about it: "Undo", "See it".
    ///   - takesFocus: VoiceOver goes to the action: what it was on has gone.
    ///   - onDismiss: Draws the close button. `nil` for a toast that stands for a
    ///     state (you are signed out), which stays until that changes.
    ///   - onHold: `true` while focus or a pointer is on it, when its clock
    ///     must not run out.
    ///   - onControls: Where its buttons are, in the window's points: a touch
    ///     that went down on one is a press for longer (`ToastSwipe`).
    init(
        message: String, tone: ToastTone = .default, icon: ConceptIcon? = nil,
        action: (label: String, run: () -> Void)? = nil, takesFocus: Bool = false, onDismiss: (() -> Void)? = nil,
        dismissLabel: String = DesignStrings.dismiss, onHold: @escaping (Bool) -> Void = { _ in },
        onControls: @escaping ([CGRect]) -> Void = { _ in }
    ) {
        self.message = message
        self.tone = tone
        self.icon = icon ?? (tone == .error ? .alert : nil)
        self.action = action
        self.takesFocus = takesFocus
        self.onDismiss = onDismiss
        self.dismissLabel = dismissLabel
        self.onHold = onHold
        self.onControls = onControls
    }

    var body: some View {
        let shape: RoundedRectangle = .rounded(Radius.field)
        arranged
            .foregroundStyle(Palette.ink)
            .padding([.vertical, .trailing], Space.s1)
            .padding(.leading, Space.s4)
            .frame(maxWidth: Size.dialogMax, minHeight: Size.fieldH)
            .background {
                shape.fill(Palette.surface)
                    .depth(.dialog)
                    .outerRing(
                        tone == .error ? Palette.ink : Palette.line, width: tone == .error ? 1.5 : 1, in: shape)
            }
            .surfaceTone(.page)
            .onHover { isHovered = $0 }
            .accessibilityElement(children: .contain)
            .onChange(of: isHeld) { _, isHeld in onHold(isHeld) }
            .onChange(of: controls) { _, controls in onControls(Array(controls.values)) }
            // One taken away with the pointer or the focus on it lets go.
            .onDisappear { if isHeld { onHold(false) } }
            .task {
                guard takesFocus, action != nil else { return }
                // Not while the sheet that asked is still going down.
                try? await Task.sleep(for: .milliseconds(600))
                if !Task.isCancelled, voiceOverFocus == nil { voiceOverFocus = .action }
            }
    }

    private var isHeld: Bool { isHovered || focus != nil || voiceOverFocus != nil }

    @ViewBuilder private var arranged: some View {
        if textSize.isAccessibilitySize, action != nil {
            // The words need the width to themselves.
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 10) {
                    words
                    dismissButton
                }
                .padding(.trailing, onDismiss == nil ? Space.s3 : 0)
                actionButton.padding(.leading, -Space.s3)
            }
        } else {
            HStack(spacing: 10) {
                words
                actionButton
                dismissButton
            }
        }
    }

    private var words: some View {
        HStack(spacing: 10) {
            if let icon { ConceptIconView(icon, relativeTo: .subheadline) }
            Text(verbatim: HandleBreaks.within(message))
                .type(.rowSm, weight: .semibold)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityLabel(Text(verbatim: tone == .error ? DesignStrings.errorPrefix + message : message))
                .accessibilityFocused($voiceOverFocus, equals: .words)
                // Read before the buttons, which start higher.
                .accessibilitySortPriority(1)
        }
        .padding(.vertical, Space.s2)
    }

    @ViewBuilder private var actionButton: some View {
        if let action {
            Button(action: action.run) { Text(verbatim: action.label) }
                .buttonStyle(ToastActionStyle())
                .focused($focus, equals: .action)
                .accessibilityFocused($voiceOverFocus, equals: .action)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { controls[.action] = $0 }
                .padding(.trailing, onDismiss == nil ? Space.s1 : 0)
                .layoutPriority(1)
        }
    }

    @ViewBuilder private var dismissButton: some View {
        if let onDismiss {
            IconButton(label: dismissLabel, icon: .close, variant: .bare, iconSize: 16, action: onDismiss)
                .foregroundStyle(Palette.dim)
                .focused($focus, equals: .dismiss)
                .accessibilityFocused($voiceOverFocus, equals: .dismiss)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { controls[.dismiss] = $0 }
        }
    }
}

/// Underlined words, 44 high.
private struct ToastActionStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let shape: RoundedRectangle = .rounded(Radius.segment)
        configuration.label
            .type(.rowSm, weight: .heavy)
            // The web's line is two points thick; text here has one weight of
            // underline, so it is drawn.
            .overlay(alignment: .bottom) { Rectangle().frame(height: 2) }
            .padding(.horizontal, Space.s3)
            .padding(.vertical, Space.s2)
            .frame(minHeight: Size.target)
            .contentShape(shape)
            .pressState(configuration.isPressed, in: shape)
    }
}

#Preview("ToastView") {
    VStack(spacing: Space.s2) {
        ToastView(message: "Mood: Good", action: ("Undo", {}), onDismiss: {})
        ToastView(message: "Saved. It will sync when you’re back online.", onDismiss: {})
        ToastView(message: "Couldn’t post to Bluesky.", tone: .error, action: ("Try again", {}), onDismiss: {})
        ToastView(message: "You’re offline. Logging still works.", icon: .offline)
    }
    .padding()
    .background(Palette.canvas)
}
