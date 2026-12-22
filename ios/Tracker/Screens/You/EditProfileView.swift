// Edit profile, a sheet over You (docs/ios/port/13-screens-social-you.md §15). Not built yet: this stands
// in its place in the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct EditProfileView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetPlaceholder(title: "Edit profile") { dismiss() }
    }
}
