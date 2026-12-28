// Your Bluesky follows and blocks, counted here live (decision D-36;
// docs/ios/port/27-bluesky-graph.md §1; `src/utils/bskyGraph.js`).
//
// Two sources say who you follow and block here: this app's own records
// (`app.ethogram.follow`, `…block`) and, once you say so, the ones Bluesky
// already keeps in your repo (`app.bsky.graph.follow`, `…block`). Nothing is
// copied and this app never writes a Bluesky record, so undoing one here is an
// exception kept in your preferences (`bskyGraph`):
//
//   follows = your follows here ∪ (Bluesky follows − unfollowed) − blocks
//   blocks  = your blocks here  ∪ (Bluesky blocks − unblocked)
//
// Most people you follow on Bluesky don't use this app. A button on someone's
// page asks about anyone (`allFollows`, `allBlocks`); a count, a list or a feed
// asks only about those who are here (`follows`, `blocks`), which the AppView
// says. Until it has said, nobody from Bluesky is claimed to be here.
//
// What earns XP, what your data's file holds and what Delete account removes
// stay your own records (the store's `follows` and `blocks`). Everything else
// reads the store's `graph`.

import Foundation

public enum BskyGraph {
    /// The most exceptions kept of each kind (the lexicon's `maxLength`).
    public static let maxExceptions = 2000

    /// Which of the two lists.
    public enum Kind: String, Sendable, CaseIterable {
        case follow, block

        /// Bluesky's own collection for it: read, never written.
        public var nsid: String { "app.bsky.graph.\(rawValue)" }
    }

    static func isDid(_ value: String) -> Bool {
        let parts = value.split(separator: ":", maxSplits: 2, omittingEmptySubsequences: false)
        return parts.count == 3 && parts[0] == "did" && !parts[1].isEmpty && !parts[2].isEmpty
            && parts[1].utf8.allSatisfy { (UInt8(ascii: "a") ... UInt8(ascii: "z")).contains($0) }
    }

    /// The DIDs of a list, each once, in order; nil when it isn't one.
    private static func dids(_ list: JSONValue?) -> [String]? {
        list?.arrayValue.map { dids($0.map(\.stringValue)) }
    }

    private static func dids(_ list: [String?]) -> [String] { SocialRows.unique(list).filter(isDid) }

    /// `subjectsOf`: whom records name, each once, in order.
    public static func subjects(of records: [JSONObject]) -> [String] { dids(records.map { $0["subject"]?.stringValue }) }

    // MARK: The setting

    /// `graphSettings`: what a preferences record says of it.
    public struct Settings: Sendable, Hashable {
        public var follows: Bool
        public var blocks: Bool
        /// Undone here, and still on Bluesky, the newest first.
        public var unfollowed: [String]
        public var unblocked: [String]
        /// False until the account has ever chosen; both then read off.
        public var asked: Bool

        public init(follows: Bool = false, blocks: Bool = false, unfollowed: [String] = [], unblocked: [String] = [], asked: Bool = true) {
            self.follows = follows
            self.blocks = blocks
            self.unfollowed = unfollowed
            self.unblocked = unblocked
            self.asked = asked
        }

        /// - Parameter preferences: the record's value; nil for none.
        public init(_ preferences: JSONObject?) {
            let kept = preferences?["bskyGraph"]?.objectValue
            self.init(follows: kept?["follows"] == .bool(true), blocks: kept?["blocks"] == .bool(true),
                      unfollowed: dids(kept?["unfollowed"]) ?? [], unblocked: dids(kept?["unblocked"]) ?? [], asked: kept != nil)
        }

        /// `graphRecord`: as the record keeps it, with no empty list and
        /// nothing past the cap.
        public var record: JSONValue {
            var out: JSONObject = ["follows": .bool(follows), "blocks": .bool(blocks)]
            for (key, list) in [("unfollowed", unfollowed), ("unblocked", unblocked)] {
                let kept = dids(list).prefix(maxExceptions)
                if !kept.isEmpty { out[key] = .array(kept.map(JSONValue.string)) }
            }
            return .object(out)
        }

        public func counts(_ kind: Kind) -> Bool { kind == .follow ? follows : blocks }

        /// Whether either list is counted.
        public var isOn: Bool { follows || blocks }

        func exceptions(_ kind: Kind) -> [String] { kind == .follow ? unfollowed : unblocked }

        mutating func setExceptions(_ kind: Kind, _ list: [String]) {
            if kind == .follow { unfollowed = list } else { unblocked = list }
        }

        /// `pruneExceptions`: someone no longer followed (or blocked) on
        /// Bluesky needs none. A list not read keeps its own as they are.
        func pruned(_ held: Held?) -> Settings {
            var out = self
            for kind in Kind.allCases {
                guard let now = held?.list(kind).map(Set.init) else { continue }
                out.setExceptions(kind, exceptions(kind).filter(now.contains))
            }
            return out
        }

        /// `withException`: undoing one here, or taking that back; nil when
        /// nothing changes. Only someone Bluesky's list names, with that list
        /// counted, needs an exception.
        func undoing(_ kind: Kind, _ did: String, _ undo: Bool, held: Held?) -> Settings? {
            let kept = exceptions(kind), has = kept.contains(did)
            if undo ? has || !BskyGraph.has(kind, did, self, held) : !has { return nil }
            var out = self
            out.setExceptions(kind, undo ? [did] + kept : kept.filter { $0 != did })
            return out.pruned(held)
        }
    }

    // MARK: What was read

    /// `heldGraph`: what reading Bluesky's lists gave, as a device keeps it. A
    /// list is nil until it is read, and `here` until the AppView has said who
    /// of them uses this app.
    public struct Held: Sendable, Hashable {
        public var follows: [String]?
        public var blocks: [String]?
        public var here: [String]?

        public init(follows: [String]? = nil, blocks: [String]? = nil, here: [String]? = nil) {
            self.follows = follows
            self.blocks = blocks
            self.here = here
        }

        /// nil unless it holds one of the two lists.
        init?(json: JSONValue?) {
            guard let kept = json?.objectValue else { return nil }
            self.init(follows: dids(kept["follows"]), blocks: dids(kept["blocks"]), here: dids(kept["here"]))
            if follows == nil, blocks == nil { return nil }
        }

        var json: JSONValue {
            func list(_ dids: [String]?) -> JSONValue { dids.map { .array($0.map(JSONValue.string)) } ?? .null }
            return ["follows": list(follows), "blocks": list(blocks), "here": list(here)]
        }

        public func list(_ kind: Kind) -> [String]? { kind == .follow ? follows : blocks }
    }

    /// `onBluesky`: does Bluesky, not a record of this app's, say you follow,
    /// or block, `did`? Exceptions aside.
    public static func has(_ kind: Kind, _ did: String, _ settings: Settings, _ held: Held?) -> Bool {
        settings.counts(kind) && held?.list(kind)?.contains(did) == true
    }

    // MARK: Who you follow and block

    /// `graphOf`: both sources together. A block wins over a follow, wherever
    /// each came from.
    public struct People: Sendable, Hashable {
        /// Those known to be here, your own records' first.
        public var follows: [String] = []
        public var blocks: [String] = []
        /// Anyone at all, for a question about one person.
        public var allFollows: Set<String> = []
        public var allBlocks: Set<String> = []

        public init() {}

        /// - Parameters:
        ///   - follows, blocks: this app's own records.
        public init(follows: [RepoRecord], blocks: [RepoRecord], settings: Settings, held: Held?) {
            func theirs(_ kind: Kind) -> [String] {
                guard settings.counts(kind), let list = held?.list(kind) else { return [] }
                let not = Set(settings.exceptions(kind))
                return not.isEmpty ? list : list.filter { !not.contains($0) }
            }
            let mineF = subjects(of: follows.map(\.value)), mineB = subjects(of: blocks.map(\.value))
            let theirsF = theirs(.follow), theirsB = theirs(.block)
            let here = Set(held?.here ?? [])
            allBlocks = Set(mineB).union(theirsB)
            allFollows = Set(mineF).union(theirsF).subtracting(allBlocks)
            func nearby(_ mine: [String], _ theirs: [String], _ all: Set<String>) -> [String] {
                let own = Set(mine)
                return (mine + theirs.filter { !own.contains($0) && here.contains($0) }).filter(all.contains)
            }
            self.follows = nearby(mineF, theirsF, allFollows)
            self.blocks = nearby(mineB, theirsB, allBlocks)
        }

        /// `blockList`: everyone you block, those here first, which is what a
        /// read that leaves them out takes: it can name only the first of a
        /// long list.
        public var blockList: [String] {
            let first = Set(blocks)
            return blocks + allBlocks.subtracting(first).sorted()
        }
    }

    /// `graphState`: how far a list can be read as the whole of it, over what
    /// `OwnRecords.ownRecordsState` says of your own records. With Bluesky's
    /// counted, it must have been read too.
    ///
    /// - Parameters:
    ///   - isRead: this session read it whole.
    ///   - failed: the last read didn't come back.
    ///   - fresh: what this device kept from another day isn't enough: a block
    ///     made on Bluesky since would be missed.
    public static func state(_ kind: Kind, own: OwnRecordsState, settings: Settings, held: Held?, isRead: Bool, failed: Bool,
                             online: Bool, fresh: Bool = false) -> OwnRecordsState {
        guard own == .known else { return own }
        if !settings.counts(kind) || isRead { return .known }
        if !fresh, held?.list(kind) != nil { return .known }
        if !online { return .offline }
        return failed ? .failed : .wait
    }
}

// MARK: - Words

public extension BskyGraph {
    private static func accounts(_ n: Int, _ locale: Locale) -> String {
        "\(JSFormat.formatNum(Double(n), locale: locale)) \(n == 1 ? "account" : "accounts")"
    }

    /// The setting's title, in first run and on its sheet.
    static let title = "Your Bluesky follows and blocks"
    /// Settings' row, whose section says they are yours.
    static let row = "Bluesky follows and blocks"
    /// Settings' honest line: the exceptions are in a public record.
    static let isPublic = "Your settings are public, and they list anyone you unfollow or unblock only here."
    /// The sheet, with nothing to switch on.
    static let nobody = "You don’t follow or block anyone on Bluesky."
    /// First run, before it can offer them.
    static let checking = "Checking who you follow and block on Bluesky"
    static let offline = "You’re offline. Your Bluesky follows and blocks load when you’re back online."
    static let checkFailed = "Couldn’t check who you follow and block on Bluesky."
    static let notChanged = "Couldn’t change that. Try again."

    /// What a change does from then on, said once under the switches; with
    /// follows on, who hears of it.
    static func hint(follows: Bool) -> String {
        "A change on Bluesky shows here too. A change here stays here."
            + (follows ? " People you follow who are here are told, as with any follow." : "")
    }

    /// One switch.
    struct Choice: Sendable, Hashable, Identifiable {
        public var kind: Kind
        public var label: String
        /// "" before its list is read.
        public var note: String

        public var id: Kind { kind }
    }

    /// `graphChoices`: the switches. One with nobody behind it is left out,
    /// unless it is on. With `here` nil nothing is said of who is here.
    static func choices(_ held: Held?, _ settings: Settings, locale: Locale) -> [Choice] {
        let here = held?.here.map(Set.init)
        func note(_ list: [String]?) -> String {
            guard let list else { return "" }
            let all = accounts(list.count, locale)
            guard let here, !list.isEmpty else { return all }
            let n = list.count(where: here.contains)
            return "\(all), \(n > 0 ? JSFormat.formatNum(Double(n), locale: locale) : "none") here so far"
        }
        return Kind.allCases.compactMap { kind in
            let list = held?.list(kind)
            guard list?.isEmpty == false || settings.counts(kind) else { return nil }
            return Choice(kind: kind, label: kind == .follow ? "Follow who you follow there" : "Block who you block there", note: note(list))
        }
    }

    /// `graphWord`: the Settings row's value.
    static func word(_ settings: Settings) -> String {
        switch (settings.follows, settings.blocks) {
        case (true, true): "On"
        case (true, false): "Follows"
        case (false, true): "Blocks"
        case (false, false): "Off"
        }
    }

    /// `blockedElsewhere`: how many you block on Bluesky who aren't in Blocked
    /// accounts' list; nil when there are none.
    static func blockedElsewhere(_ people: People, locale: Locale) -> String? {
        let n = people.allBlocks.count - people.blocks.count
        guard n > 0 else { return nil }
        guard people.blocks.isEmpty else {
            return "\(accounts(n, locale)) you block on Bluesky \(n == 1 ? "isn’t" : "aren’t") here so far."
        }
        return n == 1 ? "The account you block on Bluesky isn’t here so far."
            : "None of the \(accounts(n, locale)) you block on Bluesky are here so far."
    }

    /// `stillOnBluesky`: the toast after undoing one here that Bluesky still has.
    static func still(_ kind: Kind, _ who: String) -> String {
        switch kind {
        case .follow: "Unfollowed \(who) here. You still follow them on Bluesky."
        case .block: "Unblocked \(who) here. You still block them on Bluesky."
        }
    }
}
