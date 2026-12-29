// Whether a text says where a private space is, for the tests that nothing
// shared, sent or handed over does. A helper, not a suite: its own rows are
// `LeakRuleTests.whatNamesASpace`.

import Foundation
@testable import TrackerKit

/// A space's address (`at:space/…`), or the app's own path to a record in one
/// (`/space/…`), as they are and as JSON and a link write them.
func namesASpace(_ text: String) -> Bool {
    var plain = text.replacing("\\/", with: "/")
    while plain.contains("%25") { plain = plain.replacing("%25", with: "%") }
    for (escape, sign) in [("%2F", "/"), ("%2f", "/"), ("%3A", ":"), ("%3a", ":")] { plain = plain.replacing(escape, with: sign) }
    return plain.contains(SpaceURI.prefix) || plain.contains("/space/")
}
