// Nobody is signed in (docs/ios/port/11-screens-home-checkin.md §2.15;
// `hooks/useSignedOut.js`): a public page drops everything that would write.

import SwiftUI

extension EnvironmentValues {
    /// Known only once the session check is done: a page never drops its
    /// controls while it is still asking.
    @Entry var isSignedOut = false
}
