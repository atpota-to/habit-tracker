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

/// The app's mark: a white dot in its halo on the check-in's ink.
struct AppMark: View {
    var body: some View {
        RoundedRectangle.rounded(Radius.sidebarMark).fill(Palette.checkin)
            .innerRing(Palette.solidRing, in: .rounded(Radius.sidebarMark))
            .overlay {
                Circle().fill(Palette.white).frame(width: 12, height: 12)
                    .background { Circle().fill(Palette.white.opacity(0.22)).padding(-4) }
            }
            .frame(width: 34, height: 34)
            .accessibilityHidden(true)
    }
}

#Preview("BrandMark") {
    BrandMark().padding().background(Palette.page)
}
