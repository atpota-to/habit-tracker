// How much room a field has left (docs/ios/port/10-design-system.md §9.5; the
// web's `TextArea.jsx#CharCount`).

import SwiftUI
import TrackerKit

/// "40 characters left", in the last fifth of what a field takes, or always.
struct CharCount: View {
    private let length: Int
    private let limit: Int?
    private let always: Bool

    /// - Parameter length: In UTF-16 units, as `max` is.
    init(length: Int, max limit: Int?, always: Bool = false) {
        self.length = length
        self.limit = limit
        self.always = always
    }

    var body: some View {
        if let limit, A11yText.countShows(length: length, max: limit, always: always) {
            Text(verbatim: A11yText.charCountText(length: length, max: limit))
                .type(.micro)
                .foregroundStyle(Palette.dim)
                .padding(.horizontal, Space.s1)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .onChange(of: max(0, limit - length)) { was, left in
                    guard A11yText.countShows(length: length, max: limit), Self.isWorthHearing(left: left, was: was) else { return }
                    AccessibilityNotification.Announcement(A11yText.charCountText(length: length, max: limit)).post()
                }
        }
    }

    /// Each ten, then each one under ten, so that typing isn't talked over.
    nonisolated static func isWorthHearing(left: Int, was: Int) -> Bool {
        left != was && (left < 10 || (left + 9) / 10 != (was + 9) / 10)
    }
}

#Preview("CharCount") {
    VStack {
        CharCount(length: 260, max: 300)
        CharCount(length: 299, max: 300)
        CharCount(length: 10, max: 300, always: true)
    }
    .padding()
}
