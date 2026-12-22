// Who follows someone, or whom they follow (docs/ios/port/13-screens-social-you.md §5). Not built yet: this stands
// in its place in the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct PeopleListView: View {
    /// A DID or a handle.
    let actor: String
    /// `.followers` or `.following`.
    let list: ProfileTab

    var body: some View {
        ScreenPlaceholder(title: list == .following ? "Following" : "Followers", detail: actor)
    }
}
