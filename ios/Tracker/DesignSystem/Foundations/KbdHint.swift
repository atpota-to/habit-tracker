// A key hint: "N", "/", "Esc", "Enter", "←", "Space" (docs/ios/port/
// 10-design-system.md §9.1; the web's `Kbd.jsx`).

import SwiftUI
import TrackerKit

/// What a key hint is drawn on, where that isn't the surface itself: a button
/// sets it for the hint inside it.
nonisolated enum KbdTone: Sendable {
    case page
    /// The check-in's dark ink, and a check-in card.
    case checkin
    /// A button filled with ink.
    case ink
    /// A button filled with a tracker's solid.
    case solid
}

extension EnvironmentValues {
    /// `nil` takes the tone from the surface.
    @Entry var kbdTone: KbdTone? = nil
}

/// A key's name beside what it does. It shows only while `keyboardHintsVisible`
/// says there is a keyboard to press it on, and VoiceOver never reads it.
struct KbdHint: View {
    private let key: String

    @Environment(\.keyboardHintsVisible) private var isVisible
    @Environment(\.kbdTone) private var tone
    @Environment(\.surfaceTone) private var surface
    @Environment(\.trackerLabel) private var label

    init(_ key: String) { self.key = key }

    var body: some View {
        if isVisible {
            let tone = tone ?? (surface == .page ? .page : .checkin)
            Text(verbatim: key)
                .type(.micro)
                .lineLimit(1)
                .fixedSize()
                .padding(.horizontal, 6)
                .frame(minWidth: 22, minHeight: 22)
                .foregroundStyle(ink(tone))
                .background {
                    Rectangle().fill(fill(tone))
                        .overlay(alignment: .bottom) { Rectangle().fill(edge(tone)).frame(height: 1) }
                        .clipShape(.rounded(Radius.kbd))
                }
                .accessibilityHidden(true)
        }
    }

    private func fill(_ tone: KbdTone) -> Color {
        switch tone {
        case .page: Palette.kbdBg
        case .checkin: Palette.checkinKey
        case .ink: .cssMix(Palette.onInk, 0.16, Palette.ink)
        case .solid: Palette.onSolidWash
        }
    }

    private func edge(_ tone: KbdTone) -> Color {
        tone == .page ? Palette.kbdEdge : .clear
    }

    private func ink(_ tone: KbdTone) -> Color {
        switch tone {
        case .page: Palette.kbdInk
        case .checkin: Palette.checkinKbdInk
        case .ink: Palette.onInk
        case .solid: label.palette.onSolid
        }
    }
}

#Preview("KbdHint") {
    VStack(spacing: 0) {
        HStack { KbdHint("N"); KbdHint("/"); KbdHint("Space") }
            .padding()
            .background(Palette.page)
        HStack { KbdHint("Esc"); KbdHint("←") }
            .padding()
            .background(Palette.checkin)
            .surfaceTone(.checkin)
    }
    .environment(\.keyboardHintsVisible, true)
}
