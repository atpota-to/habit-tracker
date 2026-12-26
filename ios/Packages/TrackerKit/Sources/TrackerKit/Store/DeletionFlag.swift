// What this device remembers of a deletion (docs/design/account-deletion.md
// §4.1; `src/utils/accountDeletion.js`), in the App Group's values, where the
// extensions read it too:
//
// - `tracker-deleting-<did>`: the account's deletion has begun. While it is
//   there nothing here writes to that account but the deletion itself (§7);
// - `tracker-deleted`: what the done page says, written once this device is
//   clear.
//
// Only the person's Confirm makes a flag. Every later write reads the key
// first and does nothing when it is gone, so a runner that is still finishing
// a request can't bring back one that was removed by Stop.

import Foundation
import Observation

/// The flags and the note of this device.
public struct DeletionFlags: Sendable {
    public static let flagPrefix = "tracker-deleting-"
    public static let noteKey = "tracker-deleted"

    public static func key(did: String) -> String { flagPrefix + did }

    private let kv: any KeyValueStore

    public init(kv: any KeyValueStore) {
        self.kv = kv
    }

    // MARK: The flag

    public enum Reading: Sendable, Hashable {
        case absent
        case flag(DeletionFlag)
        /// It is there and can't be read, so the person is asked, as for any flag.
        case unreadable

        /// What is known of it: nothing yet, when it can't be read.
        public var flag: DeletionFlag? {
            switch self {
            case .absent: nil
            case .flag(let flag): flag
            case .unreadable: DeletionFlag()
            }
        }
    }

    public func read(_ did: String) -> Reading {
        let key = Self.key(did: did)
        guard !did.isEmpty else { return .absent }
        // What another version kept as data counts too.
        guard let text = kv.string(forKey: key) else { return kv.data(forKey: key) == nil ? .absent : .unreadable }
        guard let flag = DeletionFlag(json: Self.json(text)) else { return .unreadable }
        return .flag(flag)
    }

    /// Whether `did`'s deletion has begun and isn't over.
    public func isFlagged(_ did: String?) -> Bool {
        guard let did else { return false }
        return read(did) != .absent
    }

    /// Whether anything here but the deletion may read or write that account:
    /// asked by everything that does (§7).
    public func mayWrite(_ did: String?) -> Bool { Mutant.on("still") || !isFlagged(did) }

    /// Every account with a flag, the unreadable ones too.
    public func dids() -> [String] {
        kv.keys(withPrefix: Self.flagPrefix).map { String(decoding: $0.utf8.dropFirst(Self.flagPrefix.utf8.count), as: UTF8.self) }
            .filter { !$0.isEmpty }.sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) }
    }

    /// Makes the flag, for Confirm alone. False when this device didn't keep
    /// it: then nothing begins.
    public func begin(_ did: String, _ flag: DeletionFlag) -> Bool {
        guard !did.isEmpty else { return false }
        kv.setString(flag.json.stringify(), forKey: Self.key(did: did))
        return Mutant.on("cantkeep") || read(did) == .flag(flag)
    }

    /// Changes the flag that is there. nil when there is none any more: it is
    /// never made again here. One that couldn't be read is written afresh.
    @discardableResult
    public func update(_ did: String, _ change: (inout DeletionFlag) -> Void) -> DeletionFlag? {
        guard var flag = read(did).flag else { return nil }
        change(&flag)
        kv.setString(flag.json.stringify(), forKey: Self.key(did: did))
        return flag
    }

    /// Whether it went.
    @discardableResult
    public func remove(_ did: String) -> Bool {
        kv.setString(nil, forKey: Self.key(did: did))
        return !isFlagged(did)
    }

    // MARK: The note

    /// The done page's note, whoever is signed in now.
    public func note() -> DeletionNote? {
        guard let text = kv.string(forKey: Self.noteKey) else { return nil }
        // One that can't be read says no more than that something is left.
        return DeletionNote(json: Self.json(text)) ?? DeletionNote(left: .init(records: .busy))
    }

    /// Whether this device kept it.
    public func setNote(_ note: DeletionNote) -> Bool {
        kv.setString(note.json.stringify(), forKey: Self.noteKey)
        return self.note() == note
    }

    public func removeNote() {
        kv.setString(nil, forKey: Self.noteKey)
    }

    private static func json(_ text: String) -> JSONValue? { try? TrackerJSON.decode(Data(text.utf8)) }
}

/// The same as the app's screens watch it: the app alone changes a flag or the
/// note, and always through here, so what the gate draws is what is kept.
@MainActor @Observable public final class DeletionMarks {
    @ObservationIgnored public let flags: DeletionFlags
    /// What the done page says; nil when there is none.
    public private(set) var note: DeletionNote?
    /// The account whose data the server has let go of, while something of it
    /// is still on this device (§8): said, with Try again and Not now.
    public private(set) var stuck: String?
    /// The account this device is letting go of now.
    public private(set) var clearing: String?
    private var flagged: Set<String>

    public init(kv: any KeyValueStore) {
        flags = DeletionFlags(kv: kv)
        note = flags.note()
        flagged = Set(flags.dids())
    }

    /// Whether `did`'s deletion has begun and isn't over.
    public func isFlagged(_ did: String?) -> Bool { did.map(flagged.contains) ?? false }

    func begin(_ did: String, _ flag: DeletionFlag) -> Bool {
        let isKept = flags.begin(did, flag)
        reread()
        return isKept
    }

    /// Stop, and an account forgotten here.
    @discardableResult
    func remove(_ did: String) -> Bool {
        let went = flags.remove(did)
        reread()
        return went
    }

    /// This device is clear of `did`: what the done page says is kept, then
    /// the flag goes. In that order: ended between the two, the next launch
    /// finds the flag and does both again.
    func finish(_ did: String, _ note: DeletionNote) -> Bool {
        guard flags.setNote(note) else { return false }
        self.note = note
        guard remove(did) else { return false }
        if stuck == did { stuck = nil }
        return true
    }

    func isStuck(_ did: String) { stuck = did }
    func isClearing(_ did: String?) { clearing = did }

    /// Not now: the next launch tries again.
    func leaveStuck() { stuck = nil }

    /// The done page was read.
    func removeNote() {
        flags.removeNote()
        note = nil
    }

    private func reread() {
        let now = Set(flags.dids())
        if now != flagged { flagged = now }
    }
}
