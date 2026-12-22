// The accounts on this device (docs/ios/port/11-screens-home-checkin.md §11.3). Not built yet: this stands
// in its place in the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct AccountsSheet: View {
    /// `.add` opens it on Add an account.
    let intent: AccountsIntent?
    let close: () -> Void

    var body: some View {
        SheetPlaceholder(title: "Accounts", close: close)
    }
}
