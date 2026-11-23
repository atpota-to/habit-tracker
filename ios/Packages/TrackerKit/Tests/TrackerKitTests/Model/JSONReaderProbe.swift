import Foundation
@testable import TrackerKit              // `JSONReader` and `JSONTree`, the reader behind both ways in

/// A tree for `JSONReader` to build that keeps one thing: how many members
/// were added to an object while something else held the object too. Not a
/// suite; `OrderedJSONTests` reads a text into it.
///
/// A dictionary or a list that has a second owner is copied whole before it
/// is written to. If the reader's loop leaves a copy of an open object alive
/// across the call that adds a member, every member copies all the members
/// before it, and an object of n members costs n * n. Nothing shows that
/// in what is read; this does, without timing anything.
enum JSONReaderProbe: JSONTree {
    case scalar
    case list
    case object(members: Int, addedWhileShared: Int)

    /// The storage of one open object. A class, so that who holds it can be
    /// counted.
    final class Storage {
        var members = 0
        var addedWhileShared = 0
    }

    struct Members {
        var storage = Storage()
    }

    static var null: JSONReaderProbe { .scalar }
    static func bool(_ value: Bool) -> JSONReaderProbe { .scalar }
    static func int(_ value: Int) -> JSONReaderProbe { .scalar }
    static func double(_ value: Double) -> JSONReaderProbe { .scalar }
    static func string(_ value: String) -> JSONReaderProbe { .scalar }
    static func array(_ items: [JSONReaderProbe]) -> JSONReaderProbe { .list }

    static func noMembers() -> Members {
        Members()
    }

    static func add(_ key: String, _ value: JSONReaderProbe, to members: inout Members) {
        if !isKnownUniquelyReferenced(&members.storage) { members.storage.addedWhileShared += 1 }
        members.storage.members += 1
    }

    static func object(closing members: Members) -> JSONReaderProbe {
        .object(members: members.storage.members, addedWhileShared: members.storage.addedWhileShared)
    }

    /// The outermost value of `text`, read by the reader `TrackerJSON.decode`
    /// and `OrderedJSON.parse` share.
    static func read(_ text: String) throws -> JSONReaderProbe {
        try JSONReader<JSONReaderProbe>.read(Data(text.utf8))
    }
}
