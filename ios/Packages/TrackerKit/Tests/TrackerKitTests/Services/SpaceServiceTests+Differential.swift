import Foundation
import Testing
@testable import TrackerKit

/// `SpaceService` against the web's own spaceService.js
/// (`js-services-space.json`, written by
/// `ios/Tools/trackerkit-data/services-space.mjs`): each function run over
/// the same scripted answers, which must make the same calls (per
/// collection, for reads made at once), and answer the same or fail the
/// same way. The probe runs in sequences over the same device text and the
/// same moments.
///
/// The agent's answers are replayed by `ScriptReplayAgent`; a read across
/// members goes through a real `BFFClient` over `MockTransport`, whose
/// reply carries the `data` the JS's `readSpace` resolved (the client's own
/// reading of a reply is `BFFClientTests`').
extension SpaceServiceTests {
    static let replayDid = "did:plc:svc"

    /// A folder holding a larger `js-services-space.json` (services-space.mjs's
    /// `build`), read in place of the committed one when it is set.
    static let override = ProcessInfo.processInfo.environment["TRACKERKIT_SERVICES_SPACE_FIXTURES"].flatMap { $0.isEmpty ? nil : $0 }

    static func fixture() throws -> JSONObject {
        let url = try override.map { URL(fileURLWithPath: $0).appendingPathComponent("js-services-space.json") }
            ?? #require(Bundle.module.url(forResource: "js-services-space", withExtension: "json", subdirectory: "Fixtures"),
                        "js-services-space.json is not in the test bundle: run node ios/Tools/export-trackerkit-data.mjs")
        let fixture = try #require(try TrackerJSON.decode(Data(contentsOf: url)).objectValue)
        #expect(fixture["did"] == .string(replayDid) && fixture["now"] == .string(stamp))
        return fixture
    }

    static func replayService(_ agent: any RepoAgent, client: BFFClient? = nil, tids: [String] = []) throws -> SpaceService {
        SpaceService(agent: agent, client: try client ?? idleClient(), cache: SpaceSupportCache(kv: MemoryKeyValueStore(), clock: clock),
                     ids: SequenceIDSource(tids), clock: clock)
    }

    // MARK: What is written

    /// A record as the fixture writes one (services-space.mjs#held).
    static func held(_ record: RepoRecord) -> JSONValue {
        var out: JSONObject = ["uri": .string(record.uri), "rkey": .string(record.rkey), "value": .object(record.value)]
        if let cid = record.cid { out["cid"] = .string(cid) }
        if let substrate = record.substrate { out["substrate"] = .string(substrate.rawValue) }
        if let space = record.space { out["space"] = .string(space) }
        return .object(out)
    }

    /// A listSpaceRecords row as the fixture writes one (services-space.mjs#spaceRow).
    static func row(_ record: SpaceRecord) -> JSONValue {
        var out: JSONObject = ["uri": .string(record.uri), "rkey": .string(record.rkey), "did": .string(record.did),
                               "space": .string(record.space), "collection": .string(record.collection)]
        if let cid = record.cid { out["cid"] = .string(cid) }
        if let value = record.value { out["value"] = value }
        return .object(out)
    }

    /// A row read across members, as the backend sent it.
    static func row(_ record: SpaceReadRecord) -> JSONValue {
        var out: JSONObject = ["did": .string(record.did), "collection": .string(record.collection), "rkey": .string(record.rkey),
                               "uri": .string(record.uri), "value": record.value ?? .null]
        if let cid = record.cid { out["cid"] = .string(cid) }
        return .object(out)
    }

    static func written(_ error: any Error) -> JSONValue {
        guard let error = error as? XRPCError else { return ["unexpected": .string("\(error)")] }
        var out: JSONObject = ["message": .string(error.message)]
        if let status = error.status { out["status"] = .int(status) }
        if let code = error.code { out["code"] = .string(code) }
        return .object(out)
    }

    /// `{ result }` or `{ throws }`; a run that answers nothing (the JS's
    /// undefined) has neither.
    static func outcome(_ run: () async throws -> JSONValue?) async -> JSONObject {
        do {
            guard let value = try await run() else { return [:] }
            return ["result": value]
        } catch {
            return ["throws": written(error)]
        }
    }

    static func text(_ value: JSONValue?) throws -> String {
        try #require(value?.stringValue)
    }

    /// A record of the fixture (an onError answer) as the store holds it.
    static func repoRecord(_ value: JSONValue) throws -> RepoRecord {
        let object = try #require(value.objectValue)
        let substrate = try #require(Substrate(rawValue: text(object["substrate"])))
        return RepoRecord(uri: try text(object["uri"]), rkey: try text(object["rkey"]), cid: object["cid"]?.stringValue,
                          collection: substrate.collection.nsid, space: object["space"]?.stringValue, value: object["value"]?.objectValue ?? [:])
    }

    /// One collection's calls are made in turn; reads of several are made
    /// at once.
    static func byCollection(_ calls: [JSONValue]) -> [String: [JSONValue]] {
        Dictionary(grouping: calls) { call in
            "\(call.objectValue?["nsid"]?.stringValue ?? "") \(call.objectValue?["params"]?.objectValue?["collection"]?.stringValue ?? "")"
        }
    }

    // MARK: The probe

    @Test func theProbeMatchesJS() async throws {
        let sequences = try #require(try Self.fixture()["probes"]?.arrayValue)
        var mismatches = Mismatches()
        for (n, sequence) in sequences.enumerated() {
            let sequence = try #require(sequence.objectValue)
            let kv = MemoryKeyValueStore()
            kv.setString(sequence["storage"]?.stringValue, forKey: SpaceSupportCache.key)
            let moment = Moment(Self.now)
            let cache = SpaceSupportCache(kv: kv, now: { moment.date })
            for (k, step) in (sequence["steps"]?.arrayValue ?? []).enumerated() {
                let step = try #require(step.objectValue)
                let label = "probes[\(n)].steps[\(k)]"
                switch try Self.text(step["do"]) {
                case "store":
                    kv.setString(step["text"]?.stringValue, forKey: SpaceSupportCache.key)
                case "reset":
                    await cache.reset()
                default:
                    moment.date = try #require(JSDate.parse(try Self.text(step["at"]), cal: Self.clock.cal), "\(label) at")
                    let agent = ScriptReplayAgent(script: try #require(step["script"]?.objectValue))
                    let service = SpaceService(agent: agent, client: try Self.idleClient(), cache: cache, ids: SequenceIDSource([]), clock: Self.clock)
                    let probe = await service.probeSupport(capabilities: BFFCapabilities(json: step["capabilities"]),
                                                           hasAgent: step["agent"] == .bool(true), force: step["force"] == .bool(true))
                    var got: JSONObject = ["supported": .bool(probe.supported)]
                    if let reason = probe.reason { got["reason"] = .string(reason.rawValue) }
                    if let error = probe.error { got["error"] = Self.written(error) }
                    mismatches.check(JSONValue.object(got), step["result"], label)
                    mismatches.check(agent.calls, step["calls"]?.arrayValue ?? [], "\(label) calls")
                    mismatches.checkText(kv.string(forKey: SpaceSupportCache.key), step["storage"]?.stringValue, "\(label) storage")
                }
            }
        }
        mismatches.report("spaceService.js#probeSupport")
    }

    // MARK: Lists

    @Test func theListsMatchJS() async throws {
        let rows = try #require(try Self.fixture()["lists"]?.arrayValue)
        var mismatches = Mismatches()
        for (n, row) in rows.enumerated() {
            let row = try #require(row.objectValue)
            let agent = ScriptReplayAgent(script: try #require(row["script"]?.objectValue))
            let service = try Self.replayService(agent)
            let args = row["args"]?.objectValue ?? [:]
            let call = try Self.text(row["call"])
            let got = await Self.outcome {
                switch call {
                case "listSpaces":
                    return .array(try await service.listSpaces(type: args["type"]?.stringValue).map(JSONValue.string))
                case "listMembers":
                    let members = try await service.listMembers(try Self.text(args["space"]))
                    return .array(members.map { ["did": .string($0.did), "read": .bool($0.read), "write": .bool($0.write)] })
                case "getSpace":
                    return try await service.getSpace(try Self.text(args["space"])).map(JSONValue.object) ?? .null
                case "getSpaceRecord":
                    return try await service.getSpaceRecord(space: try Self.text(args["space"]), did: try Self.text(args["did"]),
                                                            collection: try Self.text(args["collection"]), rkey: try Self.text(args["rkey"]))
                        .map(JSONValue.object) ?? .null
                case "listSpaceRecords":
                    return .array(try await service.listSpaceRecords(space: try Self.text(args["space"]), did: try Self.text(args["did"]),
                                                                     collection: try Self.text(args["collection"])).map(Self.row))
                default:
                    throw ScriptReplayAgent.Unscripted(key: "the call \(call)")
                }
            }
            let label = "lists[\(n)] \(call)"
            mismatches.check(got["result"], row["result"], label)
            mismatches.check(got["throws"], row["throws"], label)
            mismatches.check(agent.calls, row["calls"]?.arrayValue ?? [], "\(label) calls")
            mismatches.check(agent.unused, [], "\(label) answers left")
        }
        mismatches.report("spaceService.js's lists")
        #expect(mismatches.checked == rows.count * 4)
    }

    // MARK: Writes

    @Test func theWritesMatchJS() async throws {
        let rows = try #require(try Self.fixture()["writes"]?.arrayValue)
        var mismatches = Mismatches()
        for (n, row) in rows.enumerated() {
            let row = try #require(row.objectValue)
            let agent = ScriptReplayAgent(script: try #require(row["script"]?.objectValue))
            let tids = try (row["tids"]?.arrayValue ?? []).map(Self.text)
            let service = try Self.replayService(agent, tids: tids)
            let args = row["args"]?.objectValue ?? [:]
            let call = try Self.text(row["call"])
            func text(_ key: String) throws -> String { try Self.text(args[key]) }
            let got = await Self.outcome {
                switch call {
                case "createSpace":
                    return try await service.createSpace(type: try text("type"), skey: args["skey"]?.stringValue,
                                                         readPolicy: args["readPolicy"]?.objectValue, writePolicy: args["writePolicy"]?.objectValue,
                                                         appAccess: args["appAccess"]?.objectValue).map(JSONValue.string) ?? .null
                case "updateSpace":
                    try await service.updateSpace(try text("space"), readPolicy: args["readPolicy"]?.objectValue,
                                                  writePolicy: args["writePolicy"]?.objectValue, appAccess: args["appAccess"]?.objectValue)
                    return nil
                case "deleteSpace":
                    try await service.deleteSpace(try text("space"))
                    return nil
                case "putMember":
                    // JS `{ read = true, write = true } = {}`.
                    let opts = args["opts"]?.objectValue ?? [:]
                    try await service.putMember(try text("space"), did: try text("did"), read: opts["read"]?.boolValue ?? true,
                                                write: opts["write"]?.boolValue ?? true)
                    return nil
                case "removeMember":
                    try await service.removeMember(try text("space"), did: try text("did"))
                    return nil
                case "putSpaceRecord":
                    return try await service.putSpaceRecord(space: try text("space"), did: try text("did"), collection: try text("collection"),
                                                            rkey: try text("rkey"), record: try #require(args["record"]?.objectValue))
                        .map(JSONValue.object) ?? .null
                case "deleteSpaceRecord":
                    try await service.deleteSpaceRecord(space: try text("space"), did: try text("did"), collection: try text("collection"),
                                                        rkey: try text("rkey"))
                    return nil
                case "ensurePersonalSpace":
                    return .string(try await service.ensurePersonalSpace(did: try text("did")))
                case "createGroupSpace":
                    return .string(try await service.createGroupSpace(did: try text("did"), name: args["name"]?.stringValue,
                                                                      description: args["description"]?.stringValue,
                                                                      members: try (args["members"]?.arrayValue ?? []).map(Self.text)))
                case "writeSpaceDescriptor":
                    let written = try await service.writeSpaceDescriptor(did: try text("did"), space: try text("space"), name: args["name"]?.stringValue,
                                                                         description: args["description"]?.stringValue, rkey: args["rkey"]?.stringValue)
                    return ["rkey": .string(written.rkey), "value": .object(written.value)]
                default:
                    throw ScriptReplayAgent.Unscripted(key: "the call \(call)")
                }
            }
            let label = "writes[\(n)] \(call)"
            mismatches.check(got["result"], row["result"], label)
            mismatches.check(got["throws"], row["throws"], label)
            mismatches.check(agent.calls, row["calls"]?.arrayValue ?? [], "\(label) calls")
            mismatches.check(agent.unused, [], "\(label) answers left")
        }
        mismatches.report("spaceService.js's writes")
        #expect(mismatches.checked == rows.count * 4)
    }

    // MARK: Loads

    @Test func theLoadsMatchJS() async throws {
        let rows = try #require(try Self.fixture()["loads"]?.arrayValue)
        var mismatches = Mismatches()
        var failedInAnotherOrder = 0
        for (n, row) in rows.enumerated() {
            let row = try #require(row.objectValue)
            let agent = ScriptReplayAgent(script: try #require(row["script"]?.objectValue))
            let service = try Self.replayService(agent)
            let space = try Self.text(row["space"])
            let call = try Self.text(row["call"])
            let label = "loads[\(n)] \(call)"
            let asked = Seen<JSONValue>()
            var want = row["result"]
            let got = await Self.outcome {
                switch call {
                case "loadSpaceBundle":
                    let bundle = await service.loadSpaceBundle(did: Self.replayDid, space: space)
                    return .object([
                        "space": .string(bundle.space), "trackers": .array(bundle.trackers.map(Self.held)),
                        "entriesByTracker": .object(bundle.entriesByTracker.mapValues { .array($0.map(Self.held)) }),
                        "folders": .array(bundle.folders.map(Self.held)), "challenges": .array(bundle.challenges.map(Self.held)),
                        "participations": .array(bundle.participations.map(Self.held)), "failed": .array(bundle.failed.map(JSONValue.string)),
                    ])
                case "loadSpaceTrackers":
                    var onError: (@Sendable (Substrate, any Error) -> [RepoRecord])?
                    if let lists = row["held"]?.objectValue {
                        var held: [Substrate: [RepoRecord]] = [:]
                        for (name, list) in lists {
                            held[try #require(Substrate(rawValue: name))] = try (list.arrayValue ?? []).map(Self.repoRecord)
                        }
                        let answers = held
                        onError = { substrate, error in
                            asked.add(["substrate": .string(substrate.rawValue), "error": Self.written(error)])
                            return answers[substrate] ?? []
                        }
                    }
                    return .array(await service.loadSpaceTrackers(did: Self.replayDid, space: space, onError: onError).map(Self.held))
                case "loadSpaceEntriesByTracker":
                    return .object(try await service.loadSpaceEntriesByTracker(did: Self.replayDid, space: space).mapValues { .array($0.map(Self.held)) })
                case "loadSpaceFolders":
                    return .array(try await service.loadSpaceFolders(did: Self.replayDid, space: space).map(Self.held))
                default:
                    throw ScriptReplayAgent.Unscripted(key: "the call \(call)")
                }
            }
            // `failed`: the JS names the collections in the order they
            // failed, which the network decides; here they are in the order
            // the reads are listed. The same set, and here always that order.
            if call == "loadSpaceBundle", var bundle = want?.objectValue, let failed = bundle["failed"]?.arrayValue {
                let listed = (Substrate.order.map(\.collection) + [.entry, .folder, .challenge, .challengeParticipant]).map { JSONValue.string($0.nsid) }
                let inOrder = listed.filter(failed.contains)
                if inOrder != failed { failedInAnotherOrder += 1 }
                mismatches.check(Set(failed).count, failed.count, "\(label) failed has no repeats")
                bundle["failed"] = .array(inOrder)
                want = .object(bundle)
            }
            mismatches.check(got["result"], want, label)
            mismatches.check(got["throws"], row["throws"], label)
            // The six substrates fail in an order the network decides: onError is asked once for each.
            mismatches.check(Set(asked.all), Set(row["errored"]?.arrayValue ?? []), "\(label) errored")
            mismatches.check(asked.all.count, row["errored"]?.arrayValue?.count ?? 0, "\(label) errored once each")
            mismatches.check(Self.byCollection(agent.calls), Self.byCollection(row["calls"]?.arrayValue ?? []), "\(label) calls")
            mismatches.check(agent.unused, [], "\(label) answers left")
        }
        mismatches.report("spaceService.js's loaders")
        if failedInAnotherOrder > 0 { print("SpaceServiceTests: \(failedInAnotherOrder) bundles where the JS named the failures in another order") }
    }

    // MARK: Reads across members

    @Test func theReadsMatchJS() async throws {
        let rows = try #require(try Self.fixture()["reads"]?.arrayValue)
        var mismatches = Mismatches()
        for (n, row) in rows.enumerated() {
            let row = try #require(row.objectValue)
            let transport = MockTransport()
            let client = try await Self.signedIn(transport, did: Self.replayDid)
            let answer = try #require(row["answer"]?.objectValue)
            if let error = answer["error"]?.objectValue {
                if let status = error["status"]?.intValue {
                    var body: JSONObject = ["success": false, "error": error["message"] ?? .null]
                    if let code = error["code"] { body["code"] = code }
                    transport.enqueue(.json(status, .object(body)))
                } else {
                    // No answer at all: the client's words for one are the JS's `fetch failed`.
                    transport.enqueue(throwing: URLError(.notConnectedToInternet))
                }
            } else {
                var body: JSONObject = ["success": true]
                if let data = answer["data"] { body["data"] = data }
                transport.enqueue(.json(200, .object(body)))
            }
            let service = try Self.replayService(ScriptReplayAgent(script: [:]), client: client)
            let call = try Self.text(row["call"])
            let label = "reads[\(n)] \(call)"
            var want = row["result"]
            let got = await Self.outcome {
                switch call {
                case "loadSpaceLabel":
                    return try await service.loadSpaceLabel(try Self.text(row["read"]?.objectValue?["space"])).map(JSONValue.string) ?? .null
                case "loadSpaceChallengeField":
                    let field = try await service.loadSpaceChallengeField(space: try Self.text(row["read"]?.objectValue?["space"]),
                                                                          substrate: row["substrate"]?.stringValue)
                    return .object([
                        "participants": .array(field.participants.map(Self.row)), "trackers": .array(field.trackers.map(Self.row)),
                        "entriesByTracker": .object(field.entriesByTracker.mapValues { .array($0.map(Self.row)) }),
                        "partial": .bool(field.partial), "members": .array(field.members.map(JSONValue.string)),
                    ])
                default:
                    throw ScriptReplayAgent.Unscripted(key: "the call \(call)")
                }
            }
            // A label that is truthy but not text wins in both, and reads as
            // none here (SpaceService.loadSpaceLabel).
            if call == "loadSpaceLabel", let name = want, name != .null, name.stringValue == nil { want = .null }
            mismatches.check(got["result"], want, label)
            mismatches.check(got["throws"], row["throws"], label)
            mismatches.check(transport.requests.last?.bodyJSON, row["read"], "\(label) read")
            mismatches.check(transport.unused, 0, "\(label) answers left")
        }
        mismatches.report("spaceService.js's reads across members")
        #expect(mismatches.checked == rows.count * 4)
    }

    @Test func whoseSpaceItIsMatchesJS() throws {
        let rows = try #require(try Self.fixture()["own"]?.arrayValue)
        var mismatches = Mismatches()
        for (n, row) in rows.enumerated() {
            let row = try #require(row.objectValue)
            let got = SpaceService.isOwnSpace(try Self.text(row["uri"]), did: try Self.text(row["did"]))
            mismatches.check(JSONValue.bool(got), row["result"], "own[\(n)]")
        }
        mismatches.report("spaceService.js#isOwnSpace")
    }
}
