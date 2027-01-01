// A form with a private column, its host and its phone, for the writes that
// go out as two records (docs/ios/port/02-store.md §5.31, §5.32;
// `check-spaces.mjs`'s worlds). A helper, not a suite.
//
//     let world = await PartsWorld.signedIn()
//     world.offline()
//     world.edit("r1", [("km", 11), ("hr", 199)])
//     world.down.writes[.entry] = 400
//     await world.drain()

import Foundation
@testable import TrackerKit

@MainActor final class PartsWorld {
    typealias V = StoreVectors
    typealias Cells = [(String, Int)]

    nonisolated static let t0 = "2026-10-01T08:00:00.000Z"
    nonisolated static let ride = V.uri("dataset", "ride")

    /// What the account's personal space is known to be.
    enum Spaces { case ready, checking, noAnswer, off }

    /// Which calls the host turns down, and with what.
    struct Down: Sendable {
        /// Public writes, by collection.
        var writes: [TrackerCollection: Int] = [:]
        /// Public writes, by rkey.
        var rkeys: [String: Int] = [:]
        /// Every write to a space.
        var space: Int?
        /// Reads of the personal space's collections, and of the public repo's.
        var parts: Set<TrackerCollection> = []
        var reads: Set<TrackerCollection> = []

        func error(_ call: FakeStoreServices.Call) -> (any Error)? {
            let status: Int? = switch (call.kind, call.space) {
            case (.read, nil): reads.contains { $0.nsid == call.collection } ? 502 : nil
            case (.read, _): parts.contains { $0.nsid == call.collection } ? 502 : nil
            case (_, nil): writes.first { $0.key.nsid == call.collection }?.value ?? call.rkey.flatMap { rkeys[$0] }
            case (_, _): space
            }
            return status.map { StoreWorld.error($0, $0 < 500 ? "InvalidRecord" : "Bad gateway") }
        }
    }

    /// A value where it is kept: on the host, in the entry or its part, and in the row the store reads.
    struct Kept: Equatable {
        var host: Int?
        var row: Int?
        var joined = true
    }

    /// What a pass left: what it sent for a row, the host's part, the row, and how many ops wait.
    struct Outcome: Equatable {
        var sent: [String] = []
        var host: [String]?
        var hr: Int?
        var joined = true
        var left = 0

        static let kept150 = Outcome(host: ["hr 150"], hr: 150)
    }

    /// What one row has on the host, and what of it is still queued.
    struct At: Equatable {
        var entry: Bool
        var part: Bool
        var left: [String]
    }

    /// What one call queued and said, and what the host then took.
    struct Step {
        var queued: [OutboxOp] = []
        var said: [String] = []
        var sent: [String] = []

        /// "put folder/body", "delete folderPart/body personal", in order.
        var ops: [String] { queued.map { PartsWorld.words($0.type == .put, $0.collection, $0.rkey, $0.space) } }

        func record(_ collection: String, _ rkey: String? = nil) -> JSONObject? {
            queued.first { $0.collection == "\(V.ns).\(collection)" && (rkey == nil || $0.rkey == rkey) }?.record
        }

        /// Nothing written to the public repo names a space.
        var namesNoSpace: Bool {
            queued.allSatisfy { op in op.space != nil || op.record.map { !LeakRule.namesSpace($0) } != false }
        }
    }

    private let device = StoreWorld.Device()
    private(set) var app: StoreWorld
    private var launches = 0
    let services: FakeStoreServices

    var store: TrackerStore { app.store }
    var host: PreviewStoreServices { services.host }
    var down = Down() { didSet { let down = down; services.fail(down.error) } }

    /// Ride, Distance public and Heart rate private: r1 (10, 150) and r2 (12, 160).
    ///
    /// - Parameter ride: false: an empty host.
    init(ride: Bool = true) {
        app = StoreWorld(on: device)
        services = app.services
        guard ride else { return }
        put("dataset", "ride", Self.form("Ride", [("km", "Distance", nil), ("hr", "Heart rate", "private")]))
        putEntry("r1", [("km", 10)], on: "2026-10-01")
        putEntry("r2", [("km", 12)], on: "2026-10-02")
        putPart("r1", [("hr", 150)])
        putPart("r2", [("hr", 160)])
    }

    static func signedIn() async -> PartsWorld {
        let world = PartsWorld()
        await world.signIn()
        return world
    }

    // MARK: The host's records

    static func form(_ name: String, _ columns: [(key: String, label: String, visibility: String?)], _ more: JSONObject = [:]) -> JSONObject {
        let fields = columns.map { column in
            var field: JSONObject = ["key": .string(column.key), "label": .string(column.label), "type": "number"]
            field["visibility"] = column.visibility.map(JSONValue.string)
            return JSONValue.object(field)
        }
        return more.merging(["$type": .string("\(V.ns).dataset"), "name": .string(name), "inputMethod": "form", "visibility": "public",
                             "fields": .array(fields), "createdAt": .string(t0), "updatedAt": .string(t0)]) { given, _ in given }
    }

    static func cells(_ cells: Cells) -> [FieldValue] { cells.map { FieldValue(raw: ["key": .string($0.0), "value": .int($0.1)]) } }
    static func json(_ cells: Cells) -> JSONValue { .array(Self.cells(cells).map { .object($0.raw) }) }

    /// "km 10", "hr 150".
    nonisolated static func words(_ fields: JSONValue?) -> [String]? {
        fields?.arrayValue?.map { cell in
            let cell = cell.objectValue ?? [:]
            return "\(cell["key"]?.stringValue ?? "?") \(cell["value"]?.intValue.map(String.init) ?? "?")"
        }
    }

    func put(_ collection: String, _ rkey: String, _ record: JSONObject, space: String? = nil) {
        host.put(record, did: V.me, collection: "\(V.ns).\(collection)", rkey: rkey, space: space)
    }

    func putEntry(_ rkey: String, _ cells: Cells, on date: String, of tracker: String = ride) {
        put("entry", rkey, Self.entry(cells, on: date, of: tracker))
    }

    func putPart(_ rkey: String, _ cells: Cells, of tracker: String = ride, _ more: JSONObject = [:]) {
        put("entryPart", rkey, Self.part(rkey, cells, of: tracker, more), space: V.personal)
    }

    static func entry(_ cells: Cells, on date: String, of tracker: String = ride) -> JSONObject {
        ["$type": .string("\(V.ns).entry"), "tracker": .string(tracker), "trackerKind": "dataset", "date": .string(date),
         "fields": json(cells), "visibility": "public", "createdAt": .string("\(date)T08:00:00.000Z")]
    }

    static func part(_ rkey: String, _ cells: Cells, of tracker: String = ride, _ more: JSONObject = [:]) -> JSONObject {
        more.merging(["$type": .string("\(V.ns).entryPart"), "entry": .string(V.uri("entry", rkey)), "tracker": .string(tracker),
                      "fields": json(cells), "createdAt": .string(t0)]) { given, _ in given }
    }

    func hostRecord(_ collection: String, _ rkey: String, space: String? = nil) -> JSONObject? {
        host.record(did: V.me, collection: "\(V.ns).\(collection)", rkey: rkey, space: space)?.value
    }

    func hostEntry(_ rkey: String) -> JSONObject? { hostRecord("entry", rkey) }
    func hostPart(_ rkey: String) -> JSONObject? { hostRecord("entryPart", rkey, space: V.personal) }

    // MARK: The app

    func spaces(_ known: Spaces) {
        app.spaces.update {
            $0.status = switch known { case .ready: .ready; case .checking: .checking; case .noAnswer, .off: .unsupported }
            $0.supported = known == .ready
            $0.reason = known == .off ? .pds : nil
            $0.personal = known == .ready ? V.personal : nil
        }
    }

    func offline() { online(false) }
    func online(_ on: Bool = true) {
        app.network.isOnline = on
        app.sync.set(online: on)
    }

    /// Signed in, whoever was, and the account read.
    func signIn(_ known: Spaces = .ready) async {
        store.reset()
        spaces(known)
        online()
        await app.signIn()
    }

    /// The app opened again, offline: what it kept on the phone, and nothing it only knew.
    func relaunch(_ known: Spaces = .ready, online isOnline: Bool = false) async {
        app.snapshots.persistNow()
        launches += 1
        app = StoreWorld(on: device, services: services, now: ISOTime.string(app.clock.now()), launch: launches)
        app.clock.advance(ms: 5)
        spaces(known)
        online(isOnline)
        await app.signIn()
    }

    /// Forgets what the app keeps of the account between launches, but the queue.
    func forgetSnapshot() { app.snapshots.remove(did: V.me) }

    /// Back online, everything queued goes, and what that starts finishes.
    func drain() async {
        online()
        await app.flush()
    }

    /// The account read again, the queue left as that load leaves it.
    func read() async {
        online()
        await store.load()
        await app.settle()
    }

    /// The account read again, then the queue.
    func reload() async {
        await read()
        await drain()
    }

    /// The host turns down the next writes of `collection` for good; then the account is read again.
    func refuse(_ collection: TrackerCollection = .entry) async {
        down.space = nil
        down.writes = [collection: 400]
        await drain()
        down.writes = [:]
        await reload()
    }

    /// The same, and what came of a row.
    func refused(_ rkey: String) async -> Outcome {
        services.forgetCalls()
        await refuse()
        return outcome(rkey)
    }

    /// The next write of the row lands, and a 502 says it didn't.
    func drainLosingTheAnswer(_ rkey: String, of collection: TrackerCollection = .entry) async {
        services.loseAnswers { $0.puts(collection) && $0.rkey == rkey ? StoreWorld.error(502, "Bad gateway") : nil }
        await drain()
        services.loseAnswers { _ in nil }
        offline()
    }

    // MARK: Writing

    /// One call with no network, read off the queue, then sent.
    @discardableResult
    func step(_ call: (TrackerStore) -> Void) async -> Step {
        offline()
        app.toasts.clear()
        app.clock.advance(ms: 5)
        call(store)
        var step = Step(queued: app.queued, said: app.messages)
        services.forgetCalls()
        await drain()
        step.sent = services.landed.map { Self.words($0.kind == .put, $0.collection, $0.rkey ?? "", $0.space) }
        offline()
        return step
    }

    nonisolated private static func words(_ isPut: Bool, _ collection: String, _ rkey: String, _ space: String?) -> String {
        let place = space.map { $0 == V.personal ? " personal" : $0 == V.group ? " group" : " \($0)" } ?? ""
        return "\(isPut ? "put" : "delete") \(short(collection))/\(rkey)\(place)"
    }

    var tracker: RepoRecord { store.currentTracker(Self.ride) ?? RepoRecord(uri: Self.ride, rkey: "ride", collection: "\(V.ns).dataset", value: [:]) }

    func row(_ rkey: String, of tracker: String = ride) -> RepoRecord? { store.entry(rkey, of: tracker) }

    @discardableResult
    func add(_ cells: Cells, on date: String = "2026-10-13") -> String {
        app.clock.advance(ms: 5)
        return store.addRow(tracker, fields: Self.cells(cells), date: date).rkey ?? ""
    }

    /// The row edited: its cells as they are, unless given.
    @discardableResult
    func edit(_ rkey: String, _ cells: Cells? = nil, note: String?? = .none) -> OkResult {
        app.clock.advance(ms: 5)
        guard let row = row(rkey) else { return OkResult(ok: false) }
        let kept = (row.value["fields"]?.arrayValue ?? []).map { FieldValue(raw: $0.objectValue ?? [:]) }
        return store.editRow(tracker, entry: row, fields: cells.map(Self.cells) ?? kept, note: note)
    }

    func delete(_ rkey: String) {
        app.clock.advance(ms: 5)
        if let row = row(rkey) { store.deleteRow(tracker, entry: row) }
    }

    /// Who can see a column, from now on.
    func setColumn(_ key: String, _ visibility: String) {
        app.clock.advance(ms: 5)
        let fields = (tracker.value["fields"]?.arrayValue ?? []).map { field -> JSONValue in
            guard var field = field.objectValue, field["key"] == .string(key) else { return field }
            field["visibility"] = .string(visibility)
            return .object(field)
        }
        store.updateTracker(tracker, ["fields": .set(.array(fields))])
    }

    /// A second private column, Weight, saved.
    func addWeight() async {
        let form = Self.form("Ride", [("km", "Distance", nil), ("hr", "Heart rate", "private"), ("wt", "Weight", "private")])
        store.updateTracker(tracker, ["fields": .set(form["fields"] ?? [])])
        await drain()
    }

    /// A row whose entry the host takes while its part's put fails; left offline.
    func landedRow(_ cells: Cells = [("km", 10), ("hr", 150)]) async -> String {
        offline()
        let rkey = add(cells)
        down.space = 503
        await drain()
        offline()
        return rkey
    }

    /// A row whose entry lands with its answer lost; left offline.
    func lostRow() async -> String {
        offline()
        let rkey = add([("km", 10), ("hr", 150)], on: "2026-10-14")
        await drainLosingTheAnswer(rkey)
        return rkey
    }

    /// Queues ops as they are, whoever made them.
    func queue(_ ops: OutboxOp...) {
        offline()
        do { try app.outbox.add(ops) } catch { preconditionFailure("the outbox didn't take them") }
    }

    /// The queue emptied, as if it had been sent.
    func queueNothing() {
        do { for op in app.queued { try app.outbox.delete(key: op.key) } } catch { preconditionFailure("the outbox kept them") }
    }

    // MARK: Asking

    /// The queue's file, a line for each change.
    var log: [String] { device.log.lines }

    nonisolated static func short(_ collection: String) -> String { String(collection.dropFirst(V.ns.count + 1)) }

    /// What the host took for a row, in order: "put entry", "delete entryPart".
    func sent(_ rkey: String? = nil) -> [String] {
        services.landed.filter { rkey == nil || $0.rkey == rkey }.map {
            "\($0.kind == .put ? "put" : "delete") \(Self.short($0.collection))\(rkey == nil ? "/\($0.rkey ?? "")" : "")"
        }
    }

    /// What is queued for a row, in the queue's order.
    func queued(_ rkey: String? = nil) -> [String] {
        app.queued.filter { rkey == nil || $0.rkey == rkey }.map {
            "\($0.type.rawValue) \(Self.short($0.collection))\(rkey == nil ? "/\($0.rkey)" : "")"
        }
    }

    func op(_ collection: String, _ rkey: String) -> OutboxOp? {
        app.queued.first { $0.collection == "\(V.ns).\(collection)" && $0.rkey == rkey }
    }

    func value(_ key: String, of rkey: String, in tracker: String = ride) -> Int? {
        Self.value(key, in: row(rkey, of: tracker)?.value["fields"])
    }

    static func value(_ key: String, in fields: JSONValue?) -> Int? {
        fields?.arrayValue?.first { $0.objectValue?["key"] == .string(key) }?.objectValue?["value"]?.intValue
    }

    func isHeld(_ rkey: String) -> Bool { store.entryParts.contains { $0.rkey == rkey } }

    func outcome(_ rkey: String) -> Outcome {
        Outcome(sent: sent(rkey), host: Self.words(hostPart(rkey)?["fields"]), hr: value("hr", of: rkey),
                joined: row(rkey)?.part != nil, left: app.queued.count)
    }

    func kept(_ rkey: String, _ key: String = "hr", of tracker: String = ride) -> Kept {
        Kept(host: Self.value(key, in: hostEntry(rkey)?["fields"]) ?? Self.value(key, in: hostPart(rkey)?["fields"]),
             row: value(key, of: rkey, in: tracker), joined: row(rkey, of: tracker)?.part != nil)
    }

    func at(_ rkey: String) -> At {
        At(entry: hostEntry(rkey) != nil, part: hostPart(rkey) != nil,
           left: app.queued.filter { $0.rkey == rkey }.map { Self.short($0.collection) }.sorted())
    }
}
