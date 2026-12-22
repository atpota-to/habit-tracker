// Areas, their host and their phone (docs/ios/port/02-store.md §5.35;
// `check-spaces.mjs#runAreaCases`'s world): Run, Walk and Swim public; Resting
// and Pulse in the personal space and Crew km in a group's; Body, an area of
// Run and Walk whose part also lists the two private ones; Home, of Swim. A
// helper, not a suite.
//
//     let world = await AreasWorld.signedIn()
//     let step = await world.step { $0.setAreaMembers(world.body, [walk, run]) }
//     step.ops == ["put folder/body"]

import Foundation
@testable import TrackerKit

@MainActor final class AreasWorld {
    typealias V = StoreVectors

    nonisolated static let run = V.uri("number", "run"), walk = V.uri("number", "walk"), swim = V.uri("number", "swim")
    nonisolated static let resting = V.uri(in: V.personal, "number", "resting"), pulse = V.uri(in: V.personal, "number", "pulse")
    nonisolated static let crew = V.uri(in: V.group, "number", "crew")
    nonisolated static let mine = V.uri("challenge", "mine"), theirs = "at://did:plc:mira/\(V.ns).challenge/theirs"
    nonisolated static let gone = V.uri("number", "gone"), dash = V.uri("dashboard", "d1")
    nonisolated static let t0 = PartsWorld.t0

    let parts = PartsWorld(ride: false)
    var app: StoreWorld { parts.app }
    var store: TrackerStore { app.store }

    init() {
        for (rkey, name) in [("run", "Run"), ("walk", "Walk"), ("swim", "Swim")] { parts.put("number", rkey, Self.number(name)) }
        parts.put("folder", "body", Self.folder("Body", [Self.run, Self.walk]))
        parts.put("folder", "home", Self.folder("Home", [Self.swim]))
        parts.put("number", "resting", Self.number("Resting"), space: V.personal)
        parts.put("number", "pulse", Self.number("Pulse"), space: V.personal)
        parts.put("folderPart", "body", Self.part("body", [Self.run, Self.resting, Self.walk, Self.pulse]), space: V.personal)
        parts.put("number", "crew", Self.number("Crew km"), space: V.group)
        parts.put("folder", "d1", Self.folder("Crew", []), space: V.group)
        app.spaces.update { $0.groups = [.init(uri: V.group, authority: V.me, skey: "3kgrp", mine: true)] }
    }

    static func signedIn(_ known: PartsWorld.Spaces = .ready) async -> AreasWorld {
        let world = AreasWorld()
        await world.parts.signIn(known)
        return world
    }

    // MARK: The host's records

    static func number(_ name: String) -> JSONObject {
        ["$type": .string("\(V.ns).number"), "name": .string(name), "inputMethod": "value", "visibility": "public",
         "createdAt": .string(t0), "updatedAt": .string(t0)]
    }

    static func folder(_ name: String, _ members: [String]) -> JSONObject {
        ["$type": .string("\(V.ns).folder"), "name": .string(name), "members": list(members), "visibility": "unlisted",
         "createdAt": .string(t0), "updatedAt": .string(t0)]
    }

    static func part(_ rkey: String, _ members: [String]) -> JSONObject {
        ["$type": .string("\(V.ns).folderPart"), "folder": .string(V.uri("folder", rkey)), "members": list(members),
         "createdAt": .string(t0), "updatedAt": .string(t0)]
    }

    nonisolated static func list(_ members: [String]) -> JSONValue { .array(members.map(JSONValue.string)) }
    nonisolated static func members(_ record: JSONObject?) -> [String]? { record?["members"]?.arrayValue?.map { $0.stringValue ?? "?" } }

    /// The part on the host, whole.
    func hostMembers(_ collection: String, _ rkey: String) -> [String]? {
        Self.members(parts.hostRecord(collection, rkey, space: collection == "folderPart" ? V.personal : nil))
    }

    // MARK: Asking and writing

    var body: RepoRecord { area("body") }
    var home: RepoRecord { area("home") }

    /// The area as the store holds it; an empty one of that key when it doesn't.
    func area(_ rkey: String) -> RepoRecord { store.currentFolder(V.uri("folder", rkey)) ?? V.row("folder", rkey) }

    func order(_ area: RepoRecord) -> [String] { store.areaMembers(of: area).order }

    func heldMembers(_ area: RepoRecord) -> [String]? { Self.members(store.folderPart(of: area)?.value) }

    @discardableResult
    func step(_ call: (TrackerStore) -> Void) async -> PartsWorld.Step { await parts.step(call) }
}

extension PartsWorld.Step {
    /// The members of the record queued.
    func members(_ collection: String, _ rkey: String? = nil) -> [String]? {
        AreasWorld.members(record(collection, rkey))
    }
}
