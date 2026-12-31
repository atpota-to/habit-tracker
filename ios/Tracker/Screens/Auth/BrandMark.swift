// The app's mark and name, at the head of the landing and the sign-in pages
// (docs/ios/port/11-screens-home-checkin.md §10.1, §11;
// `src/screens/auth/Brand.jsx`), and of first run. The name is read, as the
// sidebar's is: the system's audit takes words that show and can't be reached
// for a fault. The mark is skipped.

import SwiftUI
import TrackerKit

struct BrandMark: View {
    var body: some View {
        HStack(spacing: 10) {
            AppMark()
            Text(verbatim: AppInfo.name).type(.levelTitle).lineLimit(1)
        }
        .foregroundStyle(Palette.ink)
    }
}

/// The app's mark (D-40): a tilted sheet on two sheets of paper, on the
/// check-in's ink. The sheets are a picture, `AppMark` in the asset catalogue,
/// written by `ios/Tools/export-mark.mjs` from the web's drawing
/// (`src/ui/brandMark.js`); the tile is drawn here, so it lifts with its ring
/// in dark as every solid does (10 §3.6).
struct AppMark: View {
    var body: some View {
        RoundedRectangle.rounded(Radius.sidebarMark).fill(Palette.checkin)
            .innerRing(Palette.solidRing, in: .rounded(Radius.sidebarMark))
            .overlay { Image(decorative: "AppMark").resizable().interpolation(.high) }
            .clipShape(RoundedRectangle.rounded(Radius.sidebarMark))
            .frame(width: 34, height: 34)
            .accessibilityHidden(true)
    }
}

#Preview("BrandMark") {
    BrandMark().padding().background(Palette.page)
}
