import Foundation
import Synchronization
import Testing
@testable import TrackerKit

/// `TrackerService` against the web's own trackerService.js
/// (`js-services-repo.json`, written by
/// `ios/Tools/trackerkit-data/services-repo.mjs`): each loader and writer
/// run over the same scripted answers, which must make the same calls, in
/// the same order (per collection, for the six reads made at once), and
/// answer the same records or fail the same way.
///
/// The script is replayed by `ReplayAgent`, not `FakeRepoAgent`: the
/// answers are the JS's own, odd ones included (an empty cid, a value that
/// is no object, a page that fails part way), in the order the JS was
/// handed them, which a repo kept in memory would not give.
extension TrackerServiceTests {
    /// The account every call of the fixture names.
    static let replayDid = "did:plc:svc"

    /// A folder holding a larger `js-services-repo.json` (services-repo.mjs's
    /// `build`), read in place of the committed one when it is set.
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_SERVICES_REPO_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    static func fixture() throws -> JSONObject {
        let url = try override.map { URL(fileURLWithPath: $0).appendingPathComponent("js-services-repo.json") }
            ?? #require(Bundle.module.url(forResource: "js-services-repo", withExtension: "json", subdirectory: "Fixtures"),
                        "js-services-repo.json is not in the test bundle: run node ios/Tools/export-trackerkit-data.mjs")
        let fixture = try #require(try TrackerJSON.decode(Data(contentsOf: url)).objectValue)
        #expect(fixture["did"] == .string(replayDid) && fixture["now"] == .string(stamp))
        return fixture
    }

    /// A record as the fixture writes one (services-repo.mjs#held).
    static func written(_ record: RepoRecord) -> JSONValue {
        var out: JSONObject = ["uri": .string(record.uri), "rkey": .string(record.rkey), "value": .object(record.value)]
        if let cid = record.cid { out["cid"] = .string(cid) }
        if let substrate = record.substrate { out["substrate"] = .string(substrate.rawValue) }
        if let space = record.space { out["space"] = .string(space) }
        return .object(out)
    }

    /// An error as the fixture writes one (services-repo.mjs#thrown).
    static func written(_ error: any Error) -> JSONValue {
        if let error = error as? XRPCError {
            var out: JSONObject = ["message": .string(error.message)]
            if let status = error.status { out["status"] = .int(status) }
            if let code = error.code { out["code"] = .string(code) }
            return .object(out)
        }
        if let error = error as? URLError, error.code == .badServerResponse { return ["type": true] }
        return ["unexpected": .string("\(error)")]
    }

    static func outcome(_ run: () async throws -> JSONValue) async -> JSONObject {
        do {
            return ["result": try await run()]
        } catch {
            return ["throws": written(error)]
        }
    }

    static func string(_ value: JSONValue?) throws -> String {
        try #require(value?.stringValue)
    }

    static func substrate(_ value: JSONValue?) throws -> Substrate {
        try #require(Substrate(rawValue: string(value)))
    }

    /// A record of the fixture as the store would hold it: `held` lists for
    /// onError.
    static func repoRecord(_ value: JSONValue) throws -> RepoRecord {
        let object = try #require(value.objectValue)
        let substrate = try substrate(object["substrate"])
        return RepoRecord(uri: try string(object["uri"]), rkey: try string(object["rkey"]), cid: object["cid"]?.stringValue,
                          collection: substrate.collection.nsid, value: object["value"]?.objectValue ?? [:])
    }

    // MARK: The loaders

    @Test func theLoadersMatchJS() async throws {
        let rows = try #require(try Self.fixture()["lists"]?.arrayValue)
        var mismatches = Mismatches()
        for (n, row) in rows.enumerated() {
            let row = try #require(row.objectValue)
            let agent = ReplayAgent(script: try #require(row["script"]?.objectValue))
            let service = Self.service(agent)
            let loader = try Self.string(row["loader"])
            let got = await Self.outcome {
                switch loader {
                case "loadTrackersOfKind": .array(try await service.loadTrackers(did: Self.replayDid, substrate: try Self.substrate(row["substrate"])).map(Self.written))
                case "loadFolders": .array(try await service.loadFolders(did: Self.replayDid).map(Self.written))
                case "loadChallenges": .array(try await service.loadChallenges(did: Self.replayDid).map(Self.written))
                case "loadParticipations": .array(try await service.loadParticipations(did: Self.replayDid).map(Self.written))
                case "loadFollows": .array(try await service.loadFollows(did: Self.replayDid).map(Self.written))
                case "loadLikes": .array(try await service.loadLikes(did: Self.replayDid).map(Self.written))
                case "loadBlocks": .array(try await service.loadBlocks(did: Self.replayDid).map(Self.written))
                case "loadDashboards": .array(try await service.loadDashboards(did: Self.replayDid).map(Self.written))
                case "loadDashboardWidgets": .array(try await service.loadDashboardWidgets(did: Self.replayDid).map(Self.written))
                case "loadCheckinRecords": .array(try await service.loadCheckinRecords(did: Self.replayDid).map(Self.written))
                case "loadEntries": .array(try await service.loadEntries(did: Self.replayDid, trackerUri: try Self.string(row["trackerUri"])).map(Self.written))
                case "loadEntriesByTracker": .object(try await service.loadEntriesByTracker(did: Self.replayDid).mapValues { .array($0.map(Self.written)) })
                default: throw ReplayAgent.Unscripted(key: "the loader \(loader)")
                }
            }
            let label = "lists[\(n)] \(loader)"
            mismatches.check(got["result"], row["result"], label)
            mismatches.check(got["throws"], row["throws"], label)
            mismatches.check(agent.calls, row["calls"]?.arrayValue ?? [], "\(label) calls")
            mismatches.check(agent.unused, [], "\(label) answers left")
        }
        mismatches.report("trackerService.js's loaders")
        #expect(mismatches.checked == rows.count * 4)
    }

    @Test func loadAllTrackersMatchesJS() async throws {
        let rows = try #require(try Self.fixture()["all"]?.arrayValue)
        var mismatches = Mismatches()
        for (n, row) in rows.enumerated() {
            let row = try #require(row.objectValue)
            let agent = ReplayAgent(script: try #require(row["script"]?.objectValue))
            let asked = Seen<JSONValue>()
            var onError: (@Sendable (Substrate, any Error) -> [RepoRecord])?
            if let lists = row["held"]?.objectValue {
                var held: [Substrate: [RepoRecord]] = [:]
                for (name, list) in lists { held[try Self.substrate(.string(name))] = try (list.arrayValue ?? []).map(Self.repoRecord) }
                let answers = held
                onError = { substrate, error in
                    asked.add(["substrate": .string(substrate.rawValue), "error": Self.written(error)])
                    return answers[substrate] ?? []
                }
            }
            let got = await Self.service(agent).loadAllTrackers(did: Self.replayDid, onError: onError)
            let label = "all[\(n)]"
            mismatches.check(JSONValue.array(got.map(Self.written)), row["result"], label)
            // The six reads interleave: onError is asked in the order they fail.
            mismatches.check(Set(asked.all), Set(row["errored"]?.arrayValue ?? []), "\(label) errored")
            // One collection's pages are asked for in turn.
            func byCollection(_ calls: [JSONValue]) -> [String: [JSONValue]] {
                Dictionary(grouping: calls) { $0.objectValue?["params"]?.objectValue?["collection"]?.stringValue ?? "" }
            }
            mismatches.check(byCollection(agent.calls), byCollection(row["calls"]?.arrayValue ?? []), "\(label) calls")
            mismatches.check(agent.unused, [], "\(label) answers left")
        }
        mismatches.report("trackerService.js#loadAllTrackers")
    }

    // MARK: The singletons

    @Test func theSingletonsMatchJS() async throws {
        let rows = try #require(try Self.fixture()["singletons"]?.arrayValue)
        var mismatches = Mismatches()
        let collections: [String: TrackerCollection] = [
            "loadPreferences": .preferences, "loadCheckins": .checkins, "loadRunningTimer": .timer, "loadProgress": .progress,
            "loadReferral": .referral, "loadProfile": .profile,
        ]
        for (n, row) in rows.enumerated() {
            let row = try #require(row.objectValue)
            let agent = ReplayAgent(script: try #require(row["script"]?.objectValue))
            let service = Self.service(agent)
            let loader = try Self.string(row["loader"])
            let label = "singletons[\(n)] \(loader)"
            if loader == "loadBskyProfileRecord" {
                let got = await service.loadBskyProfileRecord(did: Self.replayDid)
                mismatches.check(got.map(JSONValue.object) ?? .null, row["result"], label)
                mismatches.check(row["throws"], nil, "\(label) never throws")
            } else {
                let collection = try #require(collections[loader])
                let got = await Self.outcome {
                    guard let record = try await service.loadSingleton(did: Self.replayDid, collection: collection) else { return .null }
                    return .object(["rkey": .string(record.rkey), "uri": .string(record.uri), "value": .object(record.value),
                                    "cid": record.cid.map(JSONValue.string) ?? .null, "collection": .string(record.collection)])
                }
                if var want = row["result"]?.objectValue {
                    // The JS leaves `uri` undefined where the answer had none; a record here has the one the parts make.
                    want["uri"] = want["uri"] ?? .string(buildAtUri(did: Self.replayDid, collection: collection.nsid, rkey: "self"))
                    want["cid"] = want["cid"] ?? .null
                    want["collection"] = .string(collection.nsid)
                    mismatches.check(got["result"], .object(want), label)
                } else {
                    mismatches.check(got["result"], row["result"], label)
                }
                mismatches.check(got["throws"], row["throws"], label)
            }
            mismatches.check(agent.calls, row["calls"]?.arrayValue ?? [], "\(label) calls")
        }
        mismatches.report("trackerService.js's singletons")
    }

    // MARK: The writers

    @Test func theWritersMatchJS() async throws {
        let fixture = try Self.fixture()
        let rows = try #require(fixture["writes"]?.arrayValue)
        var mismatches = Mismatches()
        for (n, row) in rows.enumerated() {
            let row = try #require(row.objectValue)
            let agent = ReplayAgent(script: try #require(row["script"]?.objectValue))
            let tids = try (row["tids"]?.arrayValue ?? []).map { try Self.string($0) }
            let service = Self.service(agent, tids: tids)
            let call = try Self.string(row["call"])
            let args = try #require(row["args"]?.objectValue)
            let got = await Self.outcome {
                switch call {
                case "createTracker":
                    return Self.written(try await service.createTracker(did: Self.replayDid, substrate: try Self.substrate(args["substrate"]),
                                                                        fields: args["fields"]?.objectValue ?? [:]))
                case "updateTracker":
                    let removed = try Set((args["removed"]?.arrayValue ?? []).map { try Self.string($0) })
                    let patch = RecordPatch(args["fields"]?.objectValue ?? [:], removing: removed)
                    return Self.written(try await service.updateTracker(did: Self.replayDid, substrate: try Self.substrate(args["substrate"]),
                                                                        rkey: try Self.string(args["rkey"]), patch: patch))
                case "deleteTracker":
                    try await service.deleteTracker(did: Self.replayDid, substrate: try Self.substrate(args["substrate"]), rkey: try Self.string(args["rkey"]))
                    return .null
                case "deleteEntry":
                    try await service.deleteEntry(did: Self.replayDid, rkey: try Self.string(args["rkey"]))
                    return .null
                case "deleteEntryForDate":
                    try await service.deleteEntryForDate(did: Self.replayDid, trackerUri: try Self.string(args["trackerUri"]), date: try Self.string(args["date"]))
                    return .null
                case "logNumber":
                    let visibility = try args["visibility"].map { try #require(TrackerVisibility(rawValue: try Self.string($0))) } ?? .unlisted
                    return Self.written(try await service.logNumber(did: Self.replayDid, trackerUri: try Self.string(args["trackerUri"]),
                                                                    date: try Self.string(args["date"]), value: try #require(args["value"]?.intValue),
                                                                    note: args["note"]?.stringValue, visibility: visibility))
                case "appendEntry":
                    let visibility = try args["visibility"].map { try #require(TrackerVisibility(rawValue: try Self.string($0))) } ?? .unlisted
                    let fields = try args["fields"].map { try #require($0.arrayValue).map { FieldValue(raw: try #require($0.objectValue)) } }
                    let images = try args["images"].map { try #require($0.arrayValue).map { EntryImage(raw: try #require($0.objectValue)) } }
                    return Self.written(try await service.appendEntry(
                        did: Self.replayDid, trackerUri: try Self.string(args["trackerUri"]), substrate: try Self.substrate(args["substrate"]),
                        date: try Self.string(args["date"]), note: args["note"]?.stringValue, title: args["title"]?.stringValue,
                        choice: args["choice"]?.stringValue, fields: fields, images: images, visibility: visibility))
                default:
                    throw ReplayAgent.Unscripted(key: "the writer \(call)")
                }
            }
            let label = "writes[\(n)] \(call)"
            mismatches.check(got["result"], row["result"], label)
            mismatches.check(got["throws"], row["throws"], label)
            mismatches.check(agent.calls, row["calls"]?.arrayValue ?? [], "\(label) calls")
            mismatches.check(agent.unused, [], "\(label) answers left")
        }
        mismatches.report("trackerService.js's writers")
    }

    // MARK: The project chain

    /// The mutators the fixture names (services-repo.mjs#MUTATORS).
    static func mutator(_ name: String) -> (@Sendable (inout TrackerValue) -> Void)? {
        let link = "at://did:plc:svc/to.atpota.tracker.number/3klink"
        switch name {
        case "none", "returnNull": return { _ in }
        case "rename": return { $0.name = "Renamed" }
        case "tickAll":
            return { project in
                guard let steps = project.milestonesRaw else { return }
                project.raw["milestones"] = .array(steps.map { step in
                    guard case .object(var m) = step else { return step }
                    m["done"] = true
                    m["doneAt"] = "T"
                    return .object(m)
                })
            }
        case "replace":
            return { $0 = TrackerValue(raw: ["name": "Fresh", "milestones": [["id": "z", "done": true],
                                                                              ["id": "y", "trackerUri": .string(link), "done": true, "doneAt": "T"]]]) }
        case "oddSteps": return { $0.raw["milestones"] = "not a list" }
        case "dropSteps": return { $0.raw["milestones"] = nil }
        case "stamp":
            return { project in
                project.raw["$type"] = "wrong"
                project.raw["updatedAt"] = "then"
            }
        default: return nil
        }
    }

    @Test func theProjectChainMatchesJS() async throws {
        let fixture = try Self.fixture()
        let did = Self.replayDid
        let rows = try #require(fixture["projects"]?.arrayValue)
        var mismatches = Mismatches()
        for (n, row) in rows.enumerated() {
            let row = try #require(row.objectValue)
            let agent = ReplayAgent(script: try #require(row["script"]?.objectValue))
            let joins = JoinCount()
            let service = Self.service(agent, chain: ProjectWriteChain(joined: { joins.add() }))
            // Each run joins the chain before the next is started, as the JS starts them in one tick.
            var runs: [Task<JSONObject, Never>] = []
            for (place, run) in try #require(row["runs"]?.arrayValue).enumerated() {
                let run = try #require(run.objectValue)
                let rkey = try Self.string(run["rkey"])
                let space = run["space"]?.stringValue
                if let toggle = run["toggle"]?.stringValue {
                    runs.append(Task {
                        await Self.outcome { Self.written(try await service.toggleMilestone(did: did, rkey: rkey, milestoneId: toggle, space: space)) }
                    })
                } else {
                    let mutator = try #require(Self.mutator(try Self.string(run["mutator"])))
                    runs.append(Task { await Self.outcome { Self.written(try await service.mutateProject(did: did, rkey: rkey, space: space, mutator)) } })
                }
                await joins.reach(place + 1)
            }
            var results: [JSONValue] = []
            for run in runs { results.append(.object(await run.value)) }
            let label = "projects[\(n)]"
            mismatches.check(JSONValue.array(results), row["results"], label)
            mismatches.check(agent.calls, row["calls"]?.arrayValue ?? [], "\(label) calls")
            mismatches.check(agent.unused, [], "\(label) answers left")
        }
        mismatches.report("trackerService.js#mutateProject and toggleMilestone")
    }
}

// MARK: - The replaying agent

/// A `RepoAgent` that answers from a services-repo.mjs script: each
/// `"<nsid> <collection>"` pair's answers in turn, `{ data }` as the
/// answer's data (none: `null`) or `{ error }` thrown as the `XRPCError`
/// the backend client makes of it. Every call is kept as the fixture
/// writes one, `{ nsid, params }`.
final class ReplayAgent: RepoAgent {
    struct Unscripted: Error, CustomStringConvertible {
        var key: String
        var description: String { "no answer scripted for \(key)" }
    }

    private struct State {
        var left: [String: [JSONValue]]
        var calls: [JSONValue] = []
    }

    private let state: Mutex<State>

    init(script: JSONObject) {
        state = Mutex(State(left: script.mapValues { $0.arrayValue ?? [] }))
    }

    /// The calls, in the order they were made.
    var calls: [JSONValue] {
        state.withLock { $0.calls }
    }

    /// The answers no call took, by pair.
    var unused: [String] {
        state.withLock { held in held.left.filter { !$0.value.isEmpty }.map(\.key).sorted() }
    }

    func query(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> JSONValue {
        var object: JSONObject = [:]
        for (name, value) in params {
            switch value {
            case nil: continue
            case .string(let text)?: object[name] = .string(text)
            case .int(let number)?: object[name] = .int(number)
            case .bool(let flag)?: object[name] = .bool(flag)
            case .list(let items)?: object[name] = .array(items.map(JSONValue.string))
            }
        }
        return try answer(nsid, object)
    }

    func queryOrdered(_ nsid: String, params: QueryItems, atprotoProxy: String?) async throws -> OrderedJSON {
        OrderedJSON(try await query(nsid, params: params, atprotoProxy: atprotoProxy))
    }

    func procedure(_ nsid: String, input: JSONObject) async throws -> JSONValue {
        try answer(nsid, input)
    }

    func uploadBlob(_ bytes: Data, encoding: String?) async throws -> JSONValue {
        throw Unscripted(key: "uploadBlob")
    }

    private func answer(_ nsid: String, _ params: JSONObject) throws -> JSONValue {
        let key = "\(nsid) \(params["collection"]?.stringValue ?? "undefined")"
        let next = state.withLock { held -> JSONValue? in
            held.calls.append(["nsid": .string(nsid), "params": .object(params)])
            guard var answers = held.left[key], !answers.isEmpty else { return nil }
            let next = answers.removeFirst()
            held.left[key] = answers
            return next
        }
        guard let answer = next?.objectValue else { throw Unscripted(key: key) }
        if let error = answer["error"]?.objectValue {
            throw XRPCError(status: error["status"]?.intValue, code: error["code"]?.stringValue, message: error["message"]?.stringValue ?? "")
        }
        return answer["data"] ?? .null
    }
}
