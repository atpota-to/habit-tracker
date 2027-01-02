// What a shared space is called on screen (`src/utils/groupKind.js`, web D-84;
// docs/ios/port/00-conventions.md C-336). There are two, and only one of them
// is a group: an Atmosphere Group, an account of its own on a group host, and
// a circle, a space on one person's account with the people they added. The
// code and the records go by the older words for a circle, "private group":
// only what people read says circle.
//
//     cx.groups.kind(ofSpace: uri)?.title      // "Group", "Circle"

import Foundation

public enum GroupKind: String, Sendable, Hashable, CaseIterable {
    case group, circle

    /// After an article or another word: "the circle".
    public var word: String { rawValue }
    /// On its own, over a name.
    public var title: String { self == .group ? "Group" : "Circle" }
    /// A challenge in one.
    public var challenge: String { "\(title) challenge" }

    /// A circle with no name yet.
    public static let namelessCircle = "A circle"

    /// What a button to New group says: a circle alone where no group can be
    /// started.
    public static func newLabel(canOwn: Bool) -> String { canOwn ? "New group or circle" : "New circle" }
}
