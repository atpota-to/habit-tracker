// Folders written (docs/ios/port/02-store.md §1.12, §2.10, §3.4;
// `src/state/trackerStore.js#createFolder`, `#updateFolder`, `#deleteFolder`,
// `#dropFromAreas`): your areas in the public repo, a group's name in its
// space, and nothing public naming a space.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct FolderStoreTests {
    typealias V = StoreVectors

    let world = StoreWorld()
    var store: TrackerStore { world.store }

    static let run = V.uri("number", "run"), swim = V.uri("number", "swim")
    static let pulse = V.uri(in: V.personal, "number", "pulse"), crew = V.uri(in: V.group, "number", "crew")

    private func names(_ uris: String...) -> JSONValue { .array(uris.map(JSONValue.string)) }

    @Test func made() async throws {
        await world.signInThenOffline()
        let body = try #require(store.createFolder(["name": "Body", "members": names(Self.run, Self.swim)]))
        #expect(body.value == ["$type": .string(TrackerCollection.folder.nsid), "name": "Body", "visibility": "unlisted", "members": names(Self.run, Self.swim),
                               "createdAt": "2026-10-18T19:20:00.000Z", "updatedAt": "2026-10-18T19:20:00.000Z"])
        #expect(store.folders == [body] && world.sent(body) == body.value && world.queued[0].space == nil)
        let mind = try #require(store.createFolder())
        #expect(mind.value["members"] == [] && store.folders.map(\.uri) == [mind.uri, body.uri])
        #expect(store.foldersContaining(Self.run).map(\.uri) == [body.uri] && store.foldersContaining(Self.pulse).isEmpty)
    }

    /// A public one lists no tracker of a space: it is left out and said, and a
    /// record that would name one anywhere else isn't written at all.
    @Test func aSpaceIsNeverNamed() async throws {
        await world.signInThenOffline()
        let body = try #require(store.createFolder(["name": "Body", "members": names(Self.run, Self.crew)]))
        #expect(body.value["members"] == names(Self.run) && world.messages == [LeakRefusal.folder.message])
        #expect(store.createFolder(["name": "Body", "note": .string("see \(Self.pulse)"), "cover": .string(Self.pulse)]) == nil)
        #expect(store.folders == [body] && world.queued.count == 1 && world.messages == [LeakRefusal.folder.message, DrainLoadTests.leaked])
        store.updateFolder(body, ["cover": .set(.string(Self.pulse))])
        #expect(store.folders == [body] && world.sent(body) == body.value)
    }

    @Test func changed() async throws {
        await world.signInThenOffline()
        let body = try #require(store.createFolder(["name": "Body", "icon": "x"]))
        func after(_ patch: RecordPatch) throws -> JSONObject {
            store.updateFolder(body, patch)
            let held = try #require(store.currentFolder(body.uri)).value
            #expect(world.sent(body) == held)
            return held
        }
        #expect(try after(["name": .set("  Body and mind ")])["name"] == "Body and mind")
        #expect(try after(["name": .set("   ")])["name"] == "Body and mind", "a name that comes to nothing keeps the one it has")
        #expect(try after(["name": .set(.string(String(repeating: "n", count: 150)))])["name"] == .string(String(repeating: "n", count: 100)))
        // 100 graphemes of two bytes are 200 bytes; one of four counts as one.
        #expect(try after(["name": .set(.string(String(repeating: "漢", count: 90)))])["name"] == .string(String(repeating: "漢", count: 66)))
        #expect(try after(["description": .set(" Everything that moves ")])["description"] == "Everything that moves")
        #expect(try after(["description": .set(" ")])["description"] == nil)
        #expect(try after(["description": .set(.string(String(repeating: "d", count: 2500)))])["description"] == .string(String(repeating: "d", count: 1000)))
        #expect(try after(["icon": .remove])["icon"] == nil && after(["members": .set(names(Self.swim))])["members"] == names(Self.swim))
    }

    @Test func members() async throws {
        await world.signInThenOffline()
        let body = try #require(store.createFolder(["name": "Body", "members": names(Self.run)]))
        #expect(store.toggleFolderMember(body, memberUri: Self.swim) == nil)
        #expect(store.currentFolder(body.uri)?.value["members"] == names(Self.run, Self.swim))
        store.toggleFolderMember(body, memberUri: Self.run)
        #expect(store.currentFolder(body.uri)?.value["members"] == names(Self.swim) && world.queued.count == 1)
    }

    /// Deleting one gives back what Undo needs; what was in it stays.
    @Test func deleted() async throws {
        await world.signInThenOffline()
        store.trackers = [V.row("number", "run")]
        let body = try #require(store.createFolder(["name": "Body", "members": names(Self.run)]))
        #expect(store.deleteFolder(body) == AreaDeletion(folder: body))
        #expect(store.folders.isEmpty && store.trackers.count == 1 && world.queuedKeys == ["delete folder/\(body.rkey)"])
    }

    /// A group's name lives in its space, and is written nowhere else: it may
    /// list the group's trackers, and is no area.
    @Test func aGroupsName() async {
        await world.signInThenOffline()
        world.openSpaces()
        let name = V.row("folder", "crew", space: V.group, ["name": "Crew", "members": []])
        store.folders = [name]
        #expect(!store.isArea(name) && store.isArea(V.row("folder", "body")) && !store.isArea(V.row("folder", "body", uri: "at://did:plc:mira/\(V.ns).folder/body")))
        #expect(store.updateFolder(name, ["name": .set("  Crew km "), "members": .set(names(Self.crew, Self.run, Self.pulse))]) == nil)
        #expect(store.folders[0].value["name"] == "  Crew km ", "as it always was")
        #expect(store.folders[0].value["members"] == names(Self.crew, Self.run) && world.messages == [LeakRefusal.folder.message])
        #expect(world.queued.map(\.space) == [V.group])
        #expect(store.deleteFolder(name) == nil && world.queuedKeys == ["delete folder/crew"] && world.queued.map(\.space) == [V.group])
    }
}
