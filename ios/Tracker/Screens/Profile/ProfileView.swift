// Someone's profile (docs/ios/port/13-screens-social-you.md §5). Not built yet: this stands
// in its place in the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct ProfileView: View {
    /// A DID or a handle.
    let actor: String
    /// Nil is Trackers.
    let tab: ProfileTab?

    var body: some View {
        ScreenPlaceholder(title: "Profile", detail: [actor, tab?.rawValue].compactMap(\.self).joined(separator: " · "))
    }
}
