// The one privacy sentence on a screen (docs/ios/port/10-design-system.md §9.6;
// the web's `PrivacyNote.jsx`): who can see something, beside the control it is
// about.

import SwiftUI
import TrackerKit

nonisolated enum PrivacyKind: Hashable, Sendable {
    case `public`
    case offProfile
    /// In a private space. It takes the sentence every mention of a space ends
    /// with, `SpaceCopy.notEncrypted`.
    case space(notEncrypted: String)
    /// Never leaves this device.
    case device(DeviceWord)

    var icon: ConceptIcon {
        switch self {
        case .public: .globe
        case .offProfile: .eyeOff
        case .space: .lock
        case .device(let word): word == .iPhone ? .iphone : .ipad
        }
    }
}

nonisolated enum PrivacyNoteSize: Sendable, CaseIterable {
    case sm, md
}

nonisolated enum PrivacyNoteTone: Sendable, CaseIterable {
    case dim, ink
}

struct PrivacyNote: View {
    private let kind: PrivacyKind
    private let size: PrivacyNoteSize
    private let tone: PrivacyNoteTone
    private let words: Text

    init(
        kind: PrivacyKind, size: PrivacyNoteSize = .sm, tone: PrivacyNoteTone = .dim, words: () -> Text
    ) {
        self.kind = kind
        self.size = size
        self.tone = tone
        self.words = words()
    }

    var body: some View {
        let role: TypeRole = size == .sm ? .caption : .secondary
        HStack(alignment: .top, spacing: size == .sm ? 6 : Space.s2) {
            ConceptIconView(kind.icon, size: size == .sm ? 14 : 16, relativeTo: role.spec.style ?? .body)
                .padding(.top, 2)
            sentence
                .type(role, weight: size == .sm ? .semibold : .medium)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(tone == .dim ? Palette.dim : Palette.ink2)
        .accessibilityElement(children: .combine)
    }

    private var sentence: Text {
        guard case .space(let notEncrypted) = kind else { return words }
        return Text("\(words) \(Text(verbatim: notEncrypted))")
    }
}

#Preview("PrivacyNote") {
    VStack(alignment: .leading, spacing: Space.s4) {
        PrivacyNote(kind: .public) { Text(verbatim: "Your check-ins are public records.") }
        PrivacyNote(kind: .offProfile, size: .md, tone: .ink) { Text(verbatim: "Mood stays off your profile.") }
        PrivacyNote(kind: .space(notEncrypted: SpaceCopy.notEncrypted)) { Text(verbatim: "Kept in your private space.") }
        PrivacyNote(kind: .device(.iPhone)) { Text(verbatim: "What the app reads stays on this iPhone.") }
    }
    .padding()
    .background(Palette.page)
}

#Preview("PrivacyNote, dark, large text") {
    PrivacyNote(kind: .public) { Text(verbatim: "Your check-ins are public records.") }
        .padding()
        .background(Palette.page)
        .dynamicTypeSize(.accessibility2)
        .preferredColorScheme(.dark)
}
