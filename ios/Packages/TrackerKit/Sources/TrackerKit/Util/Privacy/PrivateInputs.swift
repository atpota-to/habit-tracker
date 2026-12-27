// The owner's private parts as a screen meets them: whether they were read,
// and which of a form row's inputs are locked (docs/ios/port/
// 08-utils-privacy-areas.md §2.3, §3.4, vectors §5.3;
// `src/hooks/usePrivateInputLocks.js`, its pure half). The rules are
// `FieldPrivacy`'s; this binds them to what the caller read.
//
// The hooks' other half, the binding to the space store and the tracker
// store, is 02's three selectors (C-170): a view that calls one in `body`
// redraws when the space state or the parts change.

import Foundation

/// What this session knows of the personal space's parts (02
/// `getPartsState()`, C-139, C-169). The default is a session that hasn't
/// read them yet and may still.
public struct PartsState: Sendable, Hashable {
    /// The parts were read whole this session.
    public var read: Bool
    /// They can be read on this device (spaces may work here).
    public var reachable: Bool

    public init(read: Bool = false, reachable: Bool = true) {
        self.read = read
        self.reachable = reachable
    }
}

/// Why a figure, a route or an input over the private parts waits.
public enum PartsHold: String, Sendable, Hashable, CaseIterable {
    /// The parts may still be read this session.
    case loading
    /// They can't be read on this device.
    case unavailable
}

/// One locked input: a column's key and the reason in words.
public struct InputLock: Sendable, Hashable {
    public var key: String
    public var words: String

    public init(key: String, words: String) {
        self.key = key
        self.words = words
    }
}

/// A row's locked inputs, the JS `{ [key]: words }` with its keys in the
/// order they were locked: the form's private columns, then the keys only
/// the row's part holds.
public struct InputLocks: Sendable, Hashable {
    /// Nothing is locked.
    public static let empty = InputLocks()

    public private(set) var locks: [InputLock]

    /// A repeated key keeps its first place and its last words.
    public init(_ locks: [InputLock] = []) {
        var out: [InputLock] = []
        var at: [CodeUnits: Int] = [:]
        for lock in locks {
            if let i = at[CodeUnits(lock.key)] {
                out[i].words = lock.words
            } else {
                at[CodeUnits(lock.key)] = out.count
                out.append(lock)
            }
        }
        self.locks = out
    }

    /// The reason a key is locked, nil when it isn't.
    public subscript(key: String) -> String? {
        locks.first { JSText.utf8Equal($0.key, key) }?.words
    }

    /// Every key, whether or not its words are empty.
    public var keys: [String] { locks.map(\.key) }

    public var isEmpty: Bool { locks.isEmpty }
}

/// A string as a JS `Set` or `Map` keys it, by its code units: Swift's own
/// equality takes U+212A KELVIN SIGN for "K". Hashing copies nothing.
struct CodeUnits: Hashable, Sendable {
    let text: String

    init(_ text: String) { self.text = text }

    static func == (a: CodeUnits, b: CodeUnits) -> Bool { JSText.utf8Equal(a.text, b.text) }

    func hash(into hasher: inout Hasher) {
        var copy = text
        copy.withUTF8 { hasher.combine(bytes: UnsafeRawBufferPointer($0)) }
    }
}

public enum PrivateInputs {
    /// `usePrivateInputLocks(tracker, row)`: the locks for a row's form.
    /// `partSpace` is this account's personal space where a part can be
    /// written (nil: spaces off here, or none made yet); `partsRead`, the
    /// parts read whole this session. A row already joined with its part
    /// counts as read.
    public static func locks(_ t: TrackerRef?, row: EntryRef?, partSpace: String?, partsRead: Bool) -> InputLocks {
        FieldPrivacy.privateInputLocks(t, writable: partSpace?.isEmpty == false,
                                       loaded: partsRead || row?.part != nil, row: row)
    }

    /// `usePrivatePartsHold(tracker, entries)`: whether the owner's figures
    /// over private columns can be worked out yet (nil: nothing to wait for).
    public static func partsHold(_ t: TrackerRef?, entries: [EntryRef]?, state: PartsState) -> PartsHold? {
        FieldPrivacy.privatePartsHold(t, entries: entries, state: state)
    }

    /// `useRouteHold(tracker, entries)`: the same for a workout's private
    /// routes.
    public static func routeHold(_ t: TrackerRef?, entries: [EntryRef]?, state: PartsState) -> PartsHold? {
        FieldPrivacy.routeHold(t, entries: entries, state: state)
    }
}
