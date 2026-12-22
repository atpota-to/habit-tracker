// Home (docs/ios/port/11-screens-home-checkin.md §3). Not built yet: this stands
// in its place in the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct HomeView: View {
    @Environment(\.storeClock) private var clock

    var body: some View {
        ScreenPlaceholder(title: HomeHead.greeting(clock.now(), clock.cal), isRoot: true)
    }
}
