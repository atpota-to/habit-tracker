// "How your data works" in the three words the app uses for who can see a
// tracker (docs/ios/port/11-screens-home-checkin.md §10.2; `src/screens/
// landing/DataLevels.jsx`). The landing's alone: a visitor's host may not
// serve spaces, and the landing can't know, so that card says so.

import SwiftUI
import TrackerKit

struct DataLevelsView: View {
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        // Three in a row on iPad, each as tall as the tallest; at the largest
        // text sizes a third is too narrow for them.
        if layout == .desktop, !textSize.isAccessibilitySize {
            BoardLayout(columns: .exactly(3), gap: Space.s4) { levels }
        } else {
            VStack(spacing: Space.s3) { levels }
        }
    }

    private var levels: some View {
        ForEach(DataLevel.allCases, id: \.self) { DataLevelCard(level: $0) }
    }
}

private enum DataLevel: CaseIterable {
    case everyone, offProfile, space

    var icon: ConceptIcon {
        switch self {
        case .everyone: .globe
        case .offProfile: .eyeOff
        case .space: .lock
        }
    }

    var word: String {
        switch self {
        case .everyone: "Public"
        case .offProfile: "Off your profile"
        case .space: "A private space"
        }
    }

    var text: String {
        switch self {
        case .everyone: "On your profile and in friends’ feeds, like a Bluesky post. "
                + "New trackers start here, except health ones, which ask you first."
        case .offProfile:
            "Kept off feeds and your profile here. The record can still be looked up, like an unlisted link."
        case .space: "Only the people in it can ask for it. Spaces are new, so you may not be able to make one yet."
        }
    }

    var more: String? { self == .space ? SpaceCopy.notEncrypted : nil }
}

private struct DataLevelCard: View {
    let level: DataLevel
    @Environment(\.layoutMode) private var layout

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s1) {
            HStack(spacing: Space.s2) {
                ConceptIconView(level.icon, size: 20, relativeTo: .callout).foregroundStyle(Palette.ink3)
                Text(verbatim: level.word).type(.row, weight: .heavy, face: .display).foregroundStyle(Palette.ink)
            }
            VStack(alignment: .leading, spacing: Space.s2) {
                Text(verbatim: level.text).foregroundStyle(Palette.ink2)
                if let more = level.more { Text(verbatim: more).foregroundStyle(Palette.dim) }
            }
            .type(.secondary, weight: .medium)
        }
        .fixedSize(horizontal: false, vertical: true)
        .padding(.vertical, Space.s4)
        .padding(.horizontal, Space.s5)
        .frame(maxWidth: .infinity, maxHeight: layout == .phone ? nil : .infinity, alignment: .topLeading)
        .background(layout == .phone ? Palette.sunken : Palette.surface, in: .rounded(Radius.card))
        .outerRing(layout == .phone ? .clear : Palette.fill2, width: 1, in: .rounded(Radius.card))
        .accessibilityElement(children: .combine)
    }
}

#Preview("DataLevelsView") {
    ScrollView { DataLevelsView().padding() }.background(Palette.page)
}

#Preview("DataLevelsView, iPad") {
    DataLevelsView().padding().background(Palette.canvas).environment(\.layoutMode, .desktop)
}
