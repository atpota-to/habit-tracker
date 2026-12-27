// What an area's page draws and what each of its edits writes
// (docs/ios/port/12-screens-trackers.md §3.4 to §3.6, §13; the pure half of
// `src/hooks/useArea.js`, and the words of `src/screens/area/Area.jsx` and
// `AreaSheets.jsx`). An edit is made from the area as it is at that moment, so
// two quick ones never undo each other; what it writes is a whole order, which
// the store splits between the folder and its private part.

import Foundation

/// A challenge's row, as your challenges list holds it: its record once read.
public struct AreaChallenge: Sendable, Hashable {
    public let uri: String
    public let record: ChallengeRef?
    /// A whole read came back without it.
    public let isGone: Bool

    public init(uri: String, record: ChallengeRef?, isGone: Bool = false) {
        self.uri = uri
        self.record = record
        self.isGone = isGone
    }
}

public struct AreaEdit: Sendable, Hashable {
    /// "Area" for a nameless one.
    public let name: String
    public let description: String
    /// What an edit starts from, the members that aren't drawn in their slots.
    public let order: [String]
    /// The members drawn: every tracker and project, and each challenge with a
    /// row.
    public let drawn: [AreaMember]
    /// Private trackers that can't be read here.
    public let unavailable: [String]
    private let members: [AreaMember]
    private let rows: [String: AreaChallenge]

    /// `model`: `Areas.areaMembers`, as the store joins it. `loaded`: a whole
    /// load came back this session; before one, an edit keeps the members the
    /// store doesn't hold, which may only be unread (rule 9).
    public init(_ folder: FolderRef, part: FolderPartRef?, model: AreaMembers, challenges: [AreaChallenge], loaded: Bool) {
        name = Self.areaName(folder)
        description = JSText.trim(folder.value["description"]?.stringValue ?? "")
        order = loaded ? model.order : Areas.joinedOrder(folder, part: part)
        let rows = Dictionary(challenges.map { ($0.uri, $0) }, uniquingKeysWith: { $1 })
        self.rows = rows
        members = model.members
        drawn = model.members.filter { $0.kind != .challenge || rows[$0.uri] != nil }
        unavailable = model.unavailable
    }

    /// An area's name for its page and its toasts.
    public static func areaName(_ folder: FolderRef) -> String {
        let name = JSText.trim(folder.value["name"]?.stringValue ?? "")
        return name.isEmpty ? AreaWords.one : name
    }

    // MARK: - The page

    public var isEmpty: Bool { drawn.isEmpty && unavailable.isEmpty }
    /// "5 trackers and 1 challenge"; `""` for none.
    public var reading: String { isEmpty ? "" : Areas.areaReading(AreaMembers(members: drawn, unavailable: unavailable)) }

    /// The lock line, when a drawn tracker is kept in your private space.
    public var privateLine: String? {
        let names = drawn.filter(\.isPrivate).map { Self.recordName($0.record) ?? "Untitled" }
        return names.isEmpty ? nil : Areas.privateMembersLine(names, description: !description.isEmpty)
    }

    /// The private trackers set aside, counted.
    public func unavailableLine(partsLoading: Bool) -> String? {
        unavailable.isEmpty ? nil : Areas.areaPrivateWords(unavailable.count, partsLoading ? .loading : .unavailable)
    }

    public static let stale = "This area may be out of date."
    public static let emptyTitle = "Add trackers to this area"
    public static let addMembers = "Add trackers and challenges"

    /// A member as its row reads it.
    public func rowName(_ m: AreaMember) -> String {
        guard m.kind == .challenge else { return Self.recordName(m.record) ?? "Untitled" }
        let row = rows[m.uri]
        if let record = row?.record { return Self.recordName(record) ?? "Challenge" }
        return row?.isGone == true ? "A challenge that’s gone" : "A challenge you joined"
    }

    private func toastName(_ uri: String) -> String {
        guard let m = members.first(where: { $0.uri == uri }) else { return "It" }
        guard m.kind == .challenge else { return Self.recordName(m.record) ?? "It" }
        return Self.recordName(rows[uri]?.record) ?? Self.recordName(m.record) ?? "The challenge"
    }

    private static func recordName(_ r: RepoRecord?) -> String? { Analytics.truthyString(r?.value["name"]) }

    // MARK: - Add, remove, move

    /// `uris` at the end, once each, in the order given; nil when nothing is
    /// new.
    public func add(_ uris: [String]) -> [String]? {
        var seen = Set(order)
        let new = uris.filter { !$0.isEmpty && seen.insert($0).inserted }
        return new.isEmpty ? nil : order + new
    }

    /// Announced once they are added: by name, or how many when one has none.
    /// `offered`: what Add offered, read before the store changes.
    public func added(_ uris: [String], offered: [AreaMember]) -> String {
        let names = uris.map { uri in JSText.trim(Self.recordName(offered.last { $0.uri == uri }?.record) ?? "") }
        return names.allSatisfy { !$0.isEmpty } ? "Added \(JSFormat.namesWords(names)) to \(name)." : "Added \(uris.count) to \(name)."
    }

    public struct Removal: Sendable, Hashable {
        public let uri: String
        /// Its slot, for Undo.
        public let index: Int
        public let order: [String]
        public let toast: String

        /// Undo, over the order as it is by then: back in its slot; nil when it
        /// is back already.
        public func undone(_ now: [String]) -> [String]? {
            guard !now.contains(uri) else { return nil }
            var out = now
            out.insert(uri, at: min(index, now.count))
            return out
        }
    }

    public func remove(_ uri: String) -> Removal? {
        guard let i = order.firstIndex(of: uri) else { return nil }
        return Removal(uri: uri, index: i, order: order.filter { $0 != uri }, toast: "Removed \(toastName(uri)) from \(name).")
    }

    public enum Focus: Sendable, Hashable {
        /// That row's Remove.
        case remove(Int)
        case add
    }

    /// After the row at `index` goes: the next one's Remove, else the one
    /// before, else Add. `left`: the rows still drawn.
    public static func focus(removed index: Int, left: Int) -> Focus {
        index < left ? .remove(index) : index - 1 < left && index > 0 ? .remove(index - 1) : .add
    }

    public struct Move: Sendable, Hashable {
        public let order: [String]
        /// Announced; focus stays on the button.
        public let said: String
    }

    /// One place up or down among the drawn members; the others keep their
    /// slots. nil at the end of the list.
    public func move(_ uri: String, up: Bool) -> Move? {
        moved(uri) { from, _ in up ? from - 1 : from + 1 }
    }

    /// Dragged to stand before the drawn member `next`, or last without one; nil
    /// where it was already.
    public func drop(_ uri: String, before next: String?) -> Move? {
        moved(uri) { from, run in
            guard let next else { return run.count - 1 }
            guard let at = run.firstIndex(of: next) else { return from }
            return from < at ? at - 1 : at
        }
    }

    private func moved(_ uri: String, to place: (_ from: Int, _ run: [String]) -> Int) -> Move? {
        let shown = Set(drawn.map(\.uri)), run = order.filter(shown.contains)
        guard let from = run.firstIndex(of: uri), let m = drawn.first(where: { $0.uri == uri }) else { return nil }
        let to = place(from, run)
        let next = FolderMembers.moveMember(order, from: from, to: to, isShown: shown.contains)
        return next == order ? nil : Move(order: next, said: "\(rowName(m)) moved to \(to + 1) of \(run.count).")
    }

    // MARK: - Delete

    /// Its trackers stay: the ones drawn and the ones set aside, counted.
    public var deleteQuestion: SettingsWords.Question {
        let n = drawn.count { $0.kind != .challenge } + unavailable.count
        let stay = n == 0 ? "" : n == 1 ? "Its tracker stays, with everything logged. " : "Its \(n) trackers stay, with everything logged. "
        return SettingsWords.Question(title: "Delete the \(name) area?", detail: "\(stay)Only the area goes.", keep: "Keep it", go: "Delete area")
    }

    public static let deleting = "Deleting"
    /// The toast, with Undo.
    public var deleted: String { "Deleted the \(name) area. Its trackers are still here." }

    // MARK: - Its name and description

    public static let nameMax = 100
    public static let nameMaxBytes = 200
    public static let descriptionMax = 1000
    public static let descriptionMaxBytes = 2000

    /// Trimmed and held to the lexicon's limits.
    public static func cleanName(_ name: String) -> String { clean(name, nameMax, nameMaxBytes) }

    static func clean(_ s: String, _ graphemes: Int, _ bytes: Int) -> String {
        JSText.trim(JSText.clampText(JSText.trim(s), graphemes: graphemes, bytes: bytes))
    }
}

/// Edit details: an area's name and description. Each opening starts from the
/// area as it is then.
public struct AreaDetailsState: Sendable, Hashable {
    public var name: String
    public var description: String
    public private(set) var tried = false
    public private(set) var isSaving = false

    public init(_ folder: FolderRef) {
        name = folder.value["name"]?.stringValue ?? ""
        description = folder.value["description"]?.stringValue ?? ""
    }

    public var error: String? { tried && AreaEdit.cleanName(name).isEmpty ? NewAreaDraft.blankName : nil }

    public enum Save: Sendable, Hashable {
        case busy
        /// The name field says why and takes focus.
        case stopped
        /// `updateFolder`: an emptied description is taken off the record.
        case write(name: String, description: String)
    }

    public mutating func save() -> Save {
        guard !isSaving else { return .busy }
        let name = AreaEdit.cleanName(name)
        guard !name.isEmpty else {
            tried = true
            return .stopped
        }
        isSaving = true
        return .write(name: name, description: AreaEdit.clean(description, AreaEdit.descriptionMax, AreaEdit.descriptionMaxBytes))
    }

    /// Accepted, and the sheet closes; or refused, the store saying why, and it
    /// stays as it is.
    public mutating func finished() { isSaving = false }
}

/// Add to an area: what it offers, ticked. Each opening starts afresh.
public struct AreaAddState: Sendable, Hashable {
    public static let searchLabel = "Search trackers"
    public static let nothingLeft = "Everything you have is in this area."
    public static let adding = "Adding"
    public static func title(_ area: String) -> String { "Add to \(area)" }
    public static func legend(_ area: String) -> String { "Trackers and challenges to add to \(area)" }

    public var query = ""
    public private(set) var ticked: Set<String> = []
    public private(set) var isAdding = false

    public init() {}

    public mutating func tick(_ uri: String, _ on: Bool) {
        if on { ticked.insert(uri) } else { ticked.remove(uri) }
    }

    /// The ticked ones still on offer, in the order offered (`all`: with no
    /// search).
    public func picked(_ all: [AreaMember]) -> [String] { all.map(\.uri).filter(ticked.contains) }

    /// "Add 2"; "Add", inert, with none.
    public func button(_ all: [AreaMember]) -> String {
        let n = picked(all).count
        return n == 0 ? "Add" : "Add \(n)"
    }

    public var noMatch: String { "Nothing matches “\(JSText.trim(query))”." }

    /// A row's name and what it says under it.
    public static func words(_ m: AreaMember) -> (name: String, note: String?) {
        (Analytics.truthyString(m.record?.value["name"]) ?? (m.kind == .challenge ? "A challenge" : "Untitled"),
         m.isPrivate ? "Private space" : m.kind == .challenge ? "Challenge" : nil)
    }

    /// The ones to add; nil with none ticked, or while they are being written.
    /// The sheet closes after, a refusal included: the store has said why.
    public mutating func add(_ all: [AreaMember]) -> [String]? {
        let uris = picked(all)
        guard !isAdding, !uris.isEmpty else { return nil }
        isAdding = true
        return uris
    }
}
