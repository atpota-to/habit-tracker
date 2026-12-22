// Now, a minute at a time (docs/ios/port/00-conventions.md §3.8;
// 13-screens-social-you.md §1.3; `src/hooks/useMinute.js`): for a screen that
// prints it ("Now 14:32", "due in 3 hours", "today") and needs no second hand.
//
//     MinuteClock { now in DueLine(next.at, now: now) }
//
// Keep it round the smallest part that reads `now`: what is inside is made
// again each minute.

import SwiftUI
import TrackerKit

struct MinuteClock<Content: View>: View {
    private let content: (Date) -> Content
    @Environment(\.storeClock) private var clock

    init(@ViewBuilder content: @escaping (Date) -> Content) { self.content = content }

    var body: some View {
        // The app's own clock, which a preview's fixed moment is.
        TimelineView(.everyMinute) { _ in content(clock.now()) }
    }
}
