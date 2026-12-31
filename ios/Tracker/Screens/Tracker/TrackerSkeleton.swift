// A tracker's page while it loads (docs/ios/port/12-screens-trackers.md §7.10;
// `src/screens/tracker/TrackerSkeleton.jsx`): the page's own shape, the head in
// the skeleton's neutrals over a few rows, so when the tracker lands only the
// colour and the words change. Someone else's has no figure, and a line over
// its name. The heading says "Tracker" until the name is known.

import SwiftUI
import TrackerKit

struct TrackerSkeleton: View {
    /// Someone else's.
    var isRemote = false
    var label = "Loading the tracker"

    var body: some View {
        SolidPage("Tracker", label: nil) {
            HeadSkeleton(isRemote: isRemote)
        } panel: {
            LoadingRegion(label: label) {
                SkeletonRow()
                SkeletonRow()
                SkeletonRow()
            }
        }
    }
}

/// `SolidHero`'s measure.
private struct HeadSkeleton: View {
    let isRemote: Bool
    @Environment(\.layoutMode) private var layout

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if isRemote { SkeletonBlock(width: 150, height: 12).padding(.vertical, 3).padding(.top, Space.s3) }
            HStack(spacing: Space.s3) {
                Circle().fill(Palette.ink.opacity(0.16)).frame(width: Size.target, height: Size.target)
                SkeletonBlock(width: .share(0.5), height: 24)
                    .frame(minHeight: isPhone ? TypeRole.subtitle.spec.line : 36)
            }
            .padding(.top, isRemote ? Space.s1 : 10)
            if !isRemote {
                SkeletonBlock(width: 72, height: 12).padding(.vertical, 4).padding(.top, 18)
                SkeletonBlock(width: 120, height: 48, radius: Radius.segment).padding(.vertical, 6)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "Tracker"))
        .heading(1)
        .pageTitle()
        .modifier(NeutralBand())
    }

    private var isPhone: Bool { layout == .phone }
}

/// The solid with no colour yet: under the status bar on a phone, a card on
/// iPad.
private struct NeutralBand: ViewModifier {
    @Environment(\.layoutMode) private var layout

    func body(content: Content) -> some View {
        if layout == .phone {
            content
                .padding(EdgeInsets(top: Space.s2, leading: Space.gutterTitle, bottom: 44, trailing: Space.s5))
                // On past its own top, behind the bar and as far as a pull shows.
                .background { Palette.sunken.padding(.top, -1000) }
        } else {
            content
                .padding(EdgeInsets(top: 22, leading: Space.s8, bottom: 28, trailing: Space.s8))
                .background(Palette.sunken, in: .rounded(Radius.heroDesk))
        }
    }
}
