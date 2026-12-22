// The supporter badge (docs/ios/port/13-screens-social-you.md §10.4;
// `src/screens/you/SupporterBadge.jsx`): the heart and the word, wherever a
// supporter's name is. It is never coloured: people are neutral, and the heart
// is ink, not a like's.
//
// Beside a name the heading or the row that holds both reads
// `SupporterBadge.joined(_:)`, and VoiceOver skips the badge:
//
//     HStack(spacing: SupporterBadge.gap) {
//         Text(verbatim: name).type(.row, weight: .heavy)
//         SupporterBadge(size: .xs)
//     }
//     .accessibilityElement(children: .ignore)
//     .accessibilityLabel(Text(verbatim: SupporterBadge.joined(name)))

import SwiftUI
import TrackerKit

struct SupporterBadge: View {
    nonisolated enum Scale: Sendable, CaseIterable {
        /// 28 points: a profile's head.
        case sm
        /// 22 points, beside a name in a line of words.
        case xs
    }

    /// Its word, which is also its name to VoiceOver.
    nonisolated static let word = "Supporter"
    /// Between a name and the `xs` one.
    nonisolated static let gap: CGFloat = 6

    /// "Mira Okafor · Supporter": a supporter's name as it is read, and anyone
    /// else's as it is.
    nonisolated static func joined(_ name: String, isSupporter: Bool = true) -> String {
        isSupporter ? "\(name) · \(word)" : name
    }

    private let size: Scale
    private let onCurrent: Bool
    @ScaledMetric(relativeTo: .caption) private var height: CGFloat = 22

    /// - Parameter onCurrent: On the highlighted row of a list, whose fill the
    ///   small one's own would be lost on.
    init(size: Scale = .sm, onCurrent: Bool = false) {
        self.size = size
        self.onCurrent = onCurrent
    }

    var body: some View {
        switch size {
        case .sm:
            Chip(Self.word, tone: .neutral, size: .sm, icon: .heart).fixedSize()
        case .xs:
            HStack(spacing: Space.s1) {
                ConceptIconView(.heart, size: 12, relativeTo: .caption)
                Text(verbatim: Self.word).type(.micro, weight: .heavy)
            }
            .foregroundStyle(Palette.ink)
            .padding(.horizontal, Space.s2)
            .frame(minHeight: height)
            .background(onCurrent ? Palette.surface : Palette.fill3, in: .capsule)
            .fixedSize()
            .accessibilityHidden(true)
        }
    }
}

#Preview("SupporterBadge") {
    VStack(alignment: .leading, spacing: Space.s4) {
        SupporterBadge()
        HStack(spacing: SupporterBadge.gap) {
            Text(verbatim: "Mira Okafor").type(.row, weight: .heavy)
            SupporterBadge(size: .xs)
        }
        HStack(spacing: SupporterBadge.gap) {
            Text(verbatim: "Alex Rivera").type(.row, weight: .heavy)
            SupporterBadge(size: .xs, onCurrent: true)
        }
        .padding()
        .background(Palette.fillOn, in: .rounded(Radius.segment))
    }
    .padding()
    .background(Palette.page)
}

#Preview("SupporterBadge, dark, large text") {
    VStack(alignment: .leading, spacing: Space.s4) {
        SupporterBadge()
        SupporterBadge(size: .xs)
    }
    .padding()
    .background(Palette.page)
    .dynamicTypeSize(.accessibility2)
    .preferredColorScheme(.dark)
}
