// Create an account (docs/ios/port/11-screens-home-checkin.md §11.2). Not built yet: this stands
// in its place in the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct CreateAccountView: View {
    /// Where a sign-in started here returns to.
    let from: String

    var body: some View {
        ScreenPlaceholder(title: "Create an account", detail: from)
    }
}
