// Two feed cards' shapes while check-ins are read (docs/ios/port/
// 13-screens-social-you.md §1.4; `src/screens/friends/FeedSkeleton.jsx`), so
// the cards land where they wait: Friends' feed, a profile's Check-ins.

import SwiftUI
import TrackerKit

struct FeedSkeleton: View {
    private let label: String

    init(label: String = "Loading check-ins") { self.label = label }

    var body: some View {
        LoadingRegion(label: label) {
            VStack(spacing: 10) {
                ForEach(0..<2, id: \.self) { _ in card }
            }
        }
    }

    private var card: some View {
        let shape: RoundedRectangle = .rounded(Radius.card)
        return VStack(alignment: .leading, spacing: Space.s3) {
            HStack(spacing: 10) {
                SkeletonBlock(height: 40, circle: true)
                VStack(alignment: .leading, spacing: 6) {
                    SkeletonBlock(width: .share(0.45))
                    SkeletonBlock(width: .share(0.3), height: 12)
                }
            }
            HStack(spacing: 6) {
                ForEach([96, 80, 72], id: \.self) { SkeletonBlock(width: .points($0), height: 32, radius: Radius.chip) }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface, in: shape)
        .innerRing(Palette.line, width: 1.5, in: shape)
    }
}

#Preview("FeedSkeleton") {
    FeedSkeleton().padding().background(Palette.page)
}
