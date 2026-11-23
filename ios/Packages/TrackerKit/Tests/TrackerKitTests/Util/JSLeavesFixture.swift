import Foundation
import Testing
import TrackerKit

/// Reads the `js-leaves-*.json` fixtures: cases and what the web's own
/// connection.js, trackers.js, folders.js, quicklog.js, guardrails.js,
/// entryActions.js, youNotifications.js, firstRunProfile.js and
/// landingSample.js answered for them, written by
/// `ios/Tools/trackerkit-data/trackers-leaves.mjs` (Fixtures/README.md). Not
/// a suite; the suites of 05's leaves run every row, with `Mismatches`.
enum JSLeavesFixture {
    /// The folder a larger run of the same exporter was written to, when the
    /// environment names one (`trackers-leaves.mjs#build`). The committed
    /// files are a few hundred rows a function; this is how thousands are
    /// compared without committing them.
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_LEAVES_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    /// The account the fixtures' records are written as. A record a row
    /// holds without a `uri` (an entry, `{ rkey, value }`) is given one in
    /// this repo, as `RepoRecord` gives every record one.
    static let did = "did:plc:test"

    static func load<T: Decodable>(_ name: String, as type: T.Type = T.self) throws -> T {
        let url: URL
        if let override {
            url = URL(fileURLWithPath: override).appendingPathComponent("\(name).json")
        } else {
            url = try #require(
                Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
                "\(name).json is not in the test bundle: run node ios/Tools/export-trackerkit-data.mjs")
        }
        let decoder = JSONDecoder()
        decoder.userInfo[.trackerDid] = did
        return try decoder.decode(T.self, from: Data(contentsOf: url))
    }

    static func calendar(_ zone: String) throws -> JSCalendar {
        JSCalendar(timeZone: try #require(TimeZone(identifier: zone), "no time zone \(zone)"))
    }

    /// A list of records as a row holds them: an item that is no record
    /// object (the fixtures have none) fails the test.
    static func records(_ list: [JSONValue]?, collection: TrackerCollection) throws -> [RepoRecord] {
        try (list ?? []).map { item in
            try RepoRecord(persisted: try #require(item.objectValue, "a record row is no object"), defaultCollection: collection.nsid, did: did)
        }
    }
}

/// A `[date, value]` pair, as a derived day or a preview's entry is written.
struct JSDayPair: Decodable {
    var date: String
    var value: Double

    init(from decoder: any Decoder) throws {
        var pair = try decoder.unkeyedContainer()
        date = try pair.decode(String.self)
        value = try pair.decode(Double.self)
    }
}

/// `js-leaves-connection.json`, and the Los Angeles file, which holds the
/// sections about a local day alone (ConnectionTests).
struct JSConnectionFixture: Decodable {
    var zone: String
    var knownSources: [Source]?
    var filterOps: [Op]?
    var sources: [SourceRow]?
    var trackers: [TrackerRow]?
    var paths: Paths?
    var dates: [DateRow]
    var localDates: [LocalDateRow]
    var filters: Filters?
    var flatten: [FlattenRow]?
    var pools: [String: [JSONValue]]
    var derive: [DeriveRow]
    var clean: [CleanRow]?
    var nsid: [NsidRow]?
    var windows: [WindowRow]
    var previews: [PreviewRow]?

    struct Source: Decodable {
        var collection: String
        var name: String
        var one: String
        var many: String
        var about: String
        var dateField: String
    }

    struct Op: Decodable { var op: String; var label: String; var needsValue: Bool }

    struct SourceRow: Decodable { var c: String?; var name: String?; var dateField: String }

    /// `n` is null in the JS where `zero` is true (`Number(null)` is 0).
    struct TrackerRow: Decodable {
        var t: RepoRecord?
        var n: Double?
        var zero: Bool?
        var has: Bool
        var counts: Bool
        var unit: String
    }

    struct Paths: Decodable {
        var objects: [Object]
        var rows: [Row]

        struct Object: Decodable { var o: JSONValue? }

        /// `r` is the answer; a JSON null there is a `null` the record
        /// holds, and `undef` is JS `undefined`. `beyond` marks an answer
        /// the JS found on something a value inherits.
        struct Row: Decodable {
            var of: Int
            var path: String?
            var r: JSONValue?
            var undef: Bool?
            var beyond: Bool?
        }
    }

    /// `v8`: a timestamp only V8's older parser reads; `r` is the JS's day.
    struct DateRow: Decodable { var rec: JSONValue?; var field: String?; var r: String?; var v8: Bool? }

    struct LocalDateRow: Decodable { var iso: String?; var r: String?; var v8: Bool? }

    struct Filters: Decodable {
        var records: [Record]
        var lists: [List]
        var matches: [[Bool]]

        struct Record: Decodable { var rec: JSONValue? }
        struct List: Decodable { var filters: JSONValue? }
    }

    struct FlattenRow: Decodable {
        var text: String
        var r: [Path]
        var lone: Bool?

        struct Path: Decodable { var path: String; var preview: String; var array: Bool? }
    }

    struct DeriveRow: Decodable {
        var records: [JSONValue]?
        var pool: String?
        var connection: JSONValue?
        var scale: Int?
        var since: String?
        var entries: [JSDayPair]
        var left: [String]?
    }

    struct CleanRow: Decodable { var draft: JSONValue?; var none: Bool?; var r: JSONValue? }

    struct NsidRow: Decodable { var s: String?; var r: Bool }

    struct WindowRow: Decodable { var connection: JSONValue?; var now: Int; var r: String; var v8: Bool? }

    struct PreviewRow: Decodable {
        var res: Preview?
        var connection: JSONValue?
        var scale: Int?
        var now: Int
        var r: Answer?

        struct Preview: Decodable { var records: Int?; var capped: Bool?; var entries: [JSDayPair]? }
        struct Answer: Decodable { var records: Int?; var capped: Bool?; var days: Int; var total: Double; var past: Int }
    }
}

/// `js-leaves-trackers.json` (BoardGroupsTests, FolderMembersTests).
struct JSTrackersFixture: Decodable {
    var lists: [World]
    var query: Query
    var challenges: [Challenge]

    /// A store's trackers and folders, and what trackers.js and folders.js
    /// make of them. A tracker is named by its place in `trackers`, a folder
    /// by its place in `folders`.
    struct World: Decodable {
        var trackers: [RepoRecord]
        var folders: [RepoRecord]
        var groups: [Group]
        var byFolder: [ByFolder]
        var archived: [Int]
        var trackerFolders: [Int]
        var descriptors: [Bool]
        var words: [Word]
        var seeds: [[String]]
        /// `folderCandidates(trackers, null)`, then of each folder.
        var candidates: [[Int]]
        var members: [String]
        var shown: [Int]
        var outside: [Int]
        var moves: [Move]
        var sets: [SetMember]

        struct Group: Decodable, Equatable { var key: String; var name: String?; var tracks: [Int] }
        struct ByFolder: Decodable { var folderUri: String; var groups: [Group] }
        struct Word: Decodable, Equatable { var id: String; var label: String }
        struct Move: Decodable { var from: Int; var to: Int; var r: [String] }
        struct SetMember: Decodable { var uri: String; var into: Bool; var r: [String] }
    }

    struct Query: Decodable {
        var trackers: [Tracker]
        var queries: [Text]
        var matches: [[Bool]]

        struct Tracker: Decodable { var t: RepoRecord? }
        struct Text: Decodable { var q: String? }
    }

    struct Challenge: Decodable { var uri: String?; var r: Bool }
}

/// `js-leaves-quicklog.json` (QuickLogTests).
struct JSQuickLogFixture: Decodable {
    var modes: [String]
    var normalize: [Normalize]
    var states: [State]
    var ops: [Op]
    var taps: [Tap]

    struct State: Decodable {
        var items: [JSONValue]
        var removed: [String]

        /// The arrangement as the port holds it.
        func quickLog() throws -> QuickLogState {
            let read = items.compactMap { QuickLogItem(json: $0) }
            try #require(read.count == items.count, "a fixture state holds an item that is no Quick Log item")
            return QuickLogState(items: read, removed: removed)
        }
    }

    struct Normalize: Decodable { var raw: JSONValue?; var r: State }

    /// One call on the state `on`; which arguments are set, and the shape of
    /// `r`, go by `op`.
    struct Op: Decodable {
        var on: Int
        var op: String
        var uri: String?
        var size: String?
        var tap: String?
        var folderId: String?
        var mode: String?
        var active: [String]?
        var from: Int?
        var to: Int?
        var name: String?
        var icon: String?
        var r: JSONValue
    }

    struct Tap: Decodable {
        var t: RepoRecord
        var options: [Option]
        var def: String?
        var labelled: [String]
        var resolved: [Resolved]

        struct Option: Decodable { var value: String?; var label: String }
        struct Resolved: Decodable { var item: JSONValue?; var tap: String? }
    }
}

extension JSLeavesFixture {
    /// An entry as a row holds one, `{ rkey?, value? }`: with no `rkey` (or
    /// an empty one) its record key is `""`, which is as falsy to the port
    /// as a missing one is to the JS.
    static func entry(_ json: JSONValue?) -> EntryRef? {
        guard let object = json?.objectValue else { return nil }
        let rkey = object["rkey"]?.stringValue ?? ""
        return EntryRef(uri: buildAtUri(did: did, collection: TrackerCollection.entry.nsid, rkey: rkey), rkey: rkey,
                        collection: TrackerCollection.entry.nsid, value: object["value"]?.objectValue ?? [:])
    }

    /// F-models (05 §5.0): `models-fixture.json`, the check-tracker-models
    /// fixture. Its `NOW` is Saturday 19 September 2026, 14:32 in London.
    struct Models {
        let now: Date
        let trackers: [TrackerRef]
        let entriesByTracker: [String: [EntryRef]]

        static func load() throws -> Models {
            let root = try #require((try JSCoreFixture.load("models-fixture", as: JSONValue.self)).objectValue)
            let now = try #require(JSDate.parse(root["now"]?.stringValue, cal: JSCoreFixture.london))
            let trackers = try JSLeavesFixture.records(root["trackers"]?.arrayValue, collection: .number)
            var entries: [String: [EntryRef]] = [:]
            for (uri, list) in root["entriesByTracker"]?.objectValue ?? [:] {
                entries[uri] = try JSLeavesFixture.records(list.arrayValue, collection: .entry)
            }
            return Models(now: now, trackers: trackers, entriesByTracker: entries)
        }

        /// The bench's trackers by record key: `run water floss mood weight
        /// coffee sleep posts reading garden meals strength darts kitchen old older`.
        func tracker(_ rkey: String) throws -> TrackerRef {
            try #require(trackers.first { $0.rkey == rkey }, "models-fixture.json has no tracker \(rkey)")
        }

        /// The bench's `eOf(t)`.
        func entries(_ tracker: TrackerRef) -> [EntryRef] {
            entriesByTracker[tracker.uri] ?? []
        }

        /// The bench's `e(t, i)`.
        func entry(_ tracker: TrackerRef, _ index: Int = 0) throws -> EntryRef {
            let list = entries(tracker)
            try #require(index < list.count, "\(tracker.rkey) has no entry \(index)")
            return list[index]
        }

        /// The bench's `day(n)`: the local day `n` days from NOW.
        func day(_ n: Int) -> String {
            JSCoreFixture.london.dayKey(JSCoreFixture.london.addingDays(n, to: now))
        }
    }
}

/// `js-leaves-entries.json` (EntryGuardrailsTests, EntryActionsTests).
struct JSEntriesFixture: Decodable {
    var guardrails: [Guardrail]
    /// The trackers the rows below name by their record key (`t`).
    var trackers: [RepoRecord]
    var edits: [Edit]
    var actions: [Action]
    var photos: [Photo]
    var words: [Words]
    var liveEntries: [JSONValue]
    var live: [Live]
    var readings: [Reading]
    var deletes: [Delete]

    func tracker(_ rkey: String) throws -> TrackerRef {
        try #require(trackers.first { $0.rkey == rkey }, "js-leaves-entries.json has no tracker \(rkey)")
    }

    struct Guardrail: Decodable {
        var entry: JSONValue?
        var final: Int?
        var scale: Int?
        var unit: String?
        var ok: Bool
        var message: String?
        var has: Bool
    }

    struct Edit: Decodable {
        var t: String
        var entry: JSONValue?
        var milestoneId: String?
        var item: Item?
        var kind: String
        var date: String?
        var rkey: String?

        struct Item: Decodable { var date: String? }
    }

    struct Action: Decodable { var t: String; var r: String? }
    struct Photo: Decodable { var entry: JSONValue?; var r: Int }
    struct Words: Decodable { var n: Int; var r: String }
    /// `r` is the place of the entry found in `liveEntries`, -1 for none.
    struct Live: Decodable { var t: String; var rkey: String?; var date: String?; var r: Int }
    struct Reading: Decodable { var t: String; var entry: JSONValue?; var milestone: Bool?; var r: String }

    /// One `deleteEntry`. `confirm` is how the confirm handed in answers
    /// (`yes`, `no`, or none handed in); `calls` are the store calls in
    /// order, each `[name, what it was handed after the tracker]`, the
    /// Undo's `restoreEntry` last where the toast offered one.
    struct Delete: Decodable {
        var t: String?
        var entry: JSONValue?
        var milestoneId: String?
        var confirm: String?
        var toast: Bool?
        var r: Bool
        var calls: [[String?]]
        var toasts: [Toast]
        var asked: Int?

        /// A toast as the JS asked for it: `ttl` is left out where it handed
        /// none, and `stays` is how long state/toastStore.js#pushToast keeps
        /// a toast handed those arguments, both in milliseconds.
        struct Toast: Decodable { var text: String; var kind: String; var ttl: Int?; var undo: String?; var stays: Int }

        /// A toast as the port asks for it, with the time it hands on.
        struct Said: Equatable { var text: String; var kind: String; var ttl: Int?; var undo: String? }
    }
}

/// `js-leaves-people.json` (YouNotificationsTests, FirstRunProfileTests,
/// EmojiSearchTests).
struct JSPeopleFixture: Decodable {
    var zone: String
    var notifications: [Notification]
    var notFound: [NotFound]
    var inviters: [Inviter]
    var writes: [Write]
    var glyphs: [Glyph]
    var catalogue: Catalogue

    /// `lone` says the JS initials held half a surrogate pair, which
    /// `initials` leaves out.
    struct Notification: Decodable {
        var n: NotificationRow?
        var name: String?
        var title: String
        var quote: String
        var meta: String
        var metaNew: String
        var initials: String
        var lone: Bool?
    }

    struct NotFound: Decodable {
        var e: Failure?
        var r: Bool

        struct Failure: Decodable { var code: String?; var error: String?; var status: Int?; var message: String? }
    }

    struct Inviter: Decodable {
        var ref: Ref?
        var profile: Profile?
        var name: String?
        var handle: String?

        struct Ref: Decodable { var did: String?; var ref: String? }
        struct Profile: Decodable { var displayName: String?; var handle: String? }
    }

    struct Write: Decodable {
        var mode: String
        var draft: Fields?
        var typed: Typed?
        var r: Fields

        struct Fields: Decodable { var displayName: String?; var description: String? }
        struct Typed: Decodable { var name: Bool?; var bio: Bool? }
    }

    struct Glyph: Decodable { var s: String?; var r: Bool }

    struct Catalogue: Decodable {
        var categories: [Category]
        var all: Int
        var first: [String]
        var last: [String]
        var every97th: [String]
        var suggested: [String]

        /// `first` and `last` are entries: `[emoji, keywords]`.
        struct Category: Decodable {
            var id: String
            var label: String
            var icon: String
            var count: Int
            var first: [String]
            var last: [String]
        }
    }
}

/// `js-leaves-landing-<zone>.json` (LandingTests).
struct JSLandingFixture: Decodable {
    var zone: String
    var did: String
    var time: [Int]
    /// `[now, landingMoment(now)]`, in milliseconds.
    var moments: [[Int]]
    var weeks: [Week]

    /// `buildLandingWeek(now)` by its digest: the SHA-256 and the byte count
    /// of its JSON with every object's keys sorted.
    struct Week: Decodable {
        var now: Int
        var sha256: String
        var bytes: Int
        var entries: Int
        var occurrences: Int
        var today: String
    }
}
