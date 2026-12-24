// An area's page over the store (docs/ios/port/12-screens-trackers.md §3.3 to
// §3.6; `Area.jsx`, `AreaSheets.jsx`, `useArea.js`): what its address leads to,
// what the page puts together, and what each edit writes and says. The words
// and orders are TrackerKit's `AreaEdit`, tested there; the ones here are the
// web's own fixture's at 20:20 on 18 October 2026.

import Foundation
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct AreaViewModelTests {
    /// The fixture's account and the page of one of its areas.
    @MainActor final class Desk {
        let container: AppContainer
        let page: AreaViewModel

        var store: TrackerStore { container.store }
        var toasts: [ToastCenter.Toast] { container.toasts.toasts.filter { !$0.leaving } }

        /// - Parameter loads: false to stop as the first load sets out: what the
        ///   last launch saved is what there is.
        init(_ name: String = "Body", _ variant: String = "areas", _ more: String..., loads: Bool = true) async throws {
            let words = ["Tracker", "-fixture", variant, "-now", "2026-10-18T20:20"] + (more.isEmpty ? ["-spaces"] : more)
            let arguments = try #require(try PreviewArguments(launch: words))
            let container = AppContainer.preview(
                try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: "Europe/London"))))
            self.container = container
            await container.start()
            container.router.gate(.ready)
            let folder = try #require(container.store.folders.first { $0.value["name"]?.stringValue == name })
            page = AreaViewModel(container.social, uri: folder.uri)
            page.start()
            if loads { try await until { container.store.loadedAt != nil } }
        }

        func content() throws -> AreaContent { try #require(page.content) }
        func names() throws -> [String] { try content().rows.map(\.name) }
        func uri(_ name: String) throws -> String { try #require(try content().rows.first { $0.name == name }?.id) }
        func offered(_ query: String = "") -> [String] { page.candidates(query).map { AreaAddState.words($0).name } }
        func offer(_ name: String) throws -> String {
            try #require(page.candidates().first { AreaAddState.words($0).name == name }?.uri)
        }

        func until(_ done: () -> Bool) async throws {
            for _ in 0..<1000 where !done() { try await Task.sleep(for: .milliseconds(10)) }
            #expect(done())
        }
    }

    private static let body = ["Run", "Strength", "Stretch", "Water", "Meditate", "Weight", "Resting pulse", "Mood"]

    private func record(_ uri: String?, _ status: RecordUriFacts.Status = .ready) -> RecordUriState {
        RecordUriState(uri: uri, status: status, retry: {})
    }

    // MARK: - The address (§3.3)

    @Test func whereALinkLeads() async throws {
        let desk = try await Desk(), store = desk.store, did = try #require(store.did)
        func state(_ record: RecordUriState, online: Bool = true) -> AreaRouteState { AreaRouteState(record, store: store, online: online) }
        #expect(state(record(nil, .resolving)) == .loading && state(record(nil, .ready)) == .loading)
        for (status, title, line) in [
            (RecordUriFacts.Status.missing, "No account has that handle", "The link may be mistyped, or the handle may have changed."),
            (.offline, "This area needs a connection", "It opens once you’re back online."),
            (.failed, "This area didn’t load", "The server didn’t answer. Check the connection and try again."),
        ] as [(RecordUriFacts.Status, String, String)] {
            guard case .unresolved(let missing) = state(record(nil, status)) else {
                Issue.record("\(status) isn't unresolved"); continue
            }
            #expect(missing.title == title && missing.line == line)
        }
        #expect(state(record(desk.page.uri)) == .page(uri: desk.page.uri))
        #expect(state(record("at://did:plc:someoneelse/to.atpota.tracker.folder/abc")) == .remote(did: "did:plc:someoneelse"))
        guard case .missing(let gone) = state(record("at://\(did)/to.atpota.tracker.folder/nothere")) else {
            Issue.record("one the load came back without isn't missing"); return
        }
        #expect(gone.why == .gone && gone.title == "This area is gone")
        #expect(gone.line == "It may have been deleted, here or on another device." && !gone.announced)
        #expect(!AreaRouteState.saysLoadError("at://\(did)/to.atpota.tracker.folder/nothere", store: store))
    }

    /// A group names itself with a folder in its space, which is no area.
    @Test func aGroupsFolderIsNoArea() async throws {
        let store = try await Desk().store
        let group = try #require(store.folders.first { SpaceURI.isSpace($0.uri) })
        #expect(store.area(group.uri) == nil)
    }

    // MARK: - The page (§3.4)

    @Test func theBodyArea() async throws {
        let desk = try await Desk(), content = try desk.content()
        #expect(try desk.names() == Self.body)
        #expect(content.area.reading == "8 trackers" && content.notice == nil && content.setAside == nil)
        #expect(content.area.privateLine == "Resting pulse is kept in your private space. The area’s name is in the public record.")
        #expect(content.rows.map(\.place).first == "1 of 8" && content.rows.last?.isLast == true)
        #expect(content.area.deleteQuestion.title == "Delete the Body area?")
        #expect(content.area.deleteQuestion.detail == "Its 8 trackers stay, with everything logged. Only the area goes.")
    }

    /// Where the personal space can't be read, its tracker is counted and isn't
    /// named, and nothing can be added from it.
    @Test func withoutSpaces() async throws {
        let desk = try await Desk("Body", "areas", "-spaces", "off"), content = try desk.content()
        #expect(try desk.names() == Self.body.filter { $0 != "Resting pulse" })
        #expect(content.setAside == "1 private tracker isn’t available here.")
        #expect(content.area.reading == "7 trackers" && content.area.privateLine == nil)
        #expect(content.area.deleteQuestion.detail == "Its 8 trackers stay, with everything logged. Only the area goes.")
        #expect(desk.page.candidates().allSatisfy { !$0.isPrivate })
        // It keeps its place when another moves over it.
        let hidden = try #require(content.area.unavailable.first), order = content.area.order
        #expect(desk.page.move(try desk.uri("Mood"), up: true) == "Mood moved to 6 of 7.")
        let after = try desk.content()
        #expect(after.rows.map(\.name) == ["Run", "Strength", "Stretch", "Water", "Meditate", "Mood", "Weight"])
        #expect(after.area.order.firstIndex(of: hidden) == order.firstIndex(of: hidden) && after.setAside == content.setAside)
    }

    /// Until the personal space is read its tracker is counted, in its slot. An
    /// area with no part here may have one on the host, so nothing private is
    /// offered for it.
    @Test func beforeThePartsAreRead() async throws {
        let desk = try await Desk("Body", loads: false), store = desk.store, content = try desk.content()
        try #require(store.loadedAt == nil)
        #expect(store.areaGate(for: content.folder) == .ready, "its part was saved")
        #expect(try desk.names() == Self.body.filter { $0 != "Resting pulse" })
        #expect(content.setAside == "1 private tracker hasn’t loaded yet." && content.area.reading == "7 trackers")
        let hidden = try #require(content.area.unavailable.first), slot = content.area.order.firstIndex(of: hidden)
        #expect(desk.page.move(try desk.uri("Mood"), up: true) == "Mood moved to 6 of 7.")
        #expect(try desk.content().area.order.firstIndex(of: hidden) == slot)

        let home = try #require(store.folders.first { $0.value["name"]?.stringValue == "Home" })
        #expect(store.areaGate(for: home) == .loading)
        let page = AreaViewModel(desk.container.social, uri: home.uri)
        #expect(!page.candidates().isEmpty && page.candidates().allSatisfy { !$0.isPrivate })
        try await desk.until { store.loadedAt != nil && page.candidates().contains(where: \.isPrivate) }
        #expect(try desk.names() == ["Run", "Strength", "Stretch", "Water", "Meditate", "Mood", "Resting pulse", "Weight"])
    }

    // MARK: - Its members (§3.5)

    @Test func movingWritesAtOnce() async throws {
        let desk = try await Desk()
        #expect(desk.page.move(try desk.uri("Run"), up: true) == nil)
        #expect(desk.page.move(try desk.uri("Mood"), up: false) == nil)
        #expect(desk.page.move(try desk.uri("Run"), up: false) == "Run moved to 2 of 8.")
        #expect(try desk.names().prefix(2) == ["Strength", "Run"])
        #expect(desk.page.drop(try desk.uri("Mood"), before: try desk.uri("Strength")) == "Mood moved to 1 of 8.")
        #expect(desk.page.drop(try desk.uri("Mood"), before: nil) == "Mood moved to 8 of 8.")
        #expect(try desk.names() == ["Strength", "Run"] + Self.body.dropFirst(2))
        // The private one's name goes nowhere public.
        let content = try desk.content()
        let folder = try #require(content.folder.value["members"]?.arrayValue).compactMap(\.stringValue)
        #expect(folder.count == 7 && !folder.contains { SpaceURI.isSpace($0) })
        #expect(desk.toasts.isEmpty)
    }

    @Test func takingOneOutAndUndo() async throws {
        let desk = try await Desk(), water = try desk.uri("Water")
        #expect(desk.page.remove(water) == .remove(3))
        #expect(try desk.names() == Self.body.filter { $0 != "Water" })
        let toast = try #require(desk.toasts.last)
        #expect(toast.message == "Removed Water from Body." && toast.action?.label == "Undo")
        #expect(desk.page.remove(water) == nil, "it is out already")
        // Another edit first: it comes back in its slot over the order as it is then.
        #expect(desk.page.remove(try desk.uri("Mood")) == .remove(5))
        toast.action?.perform()
        #expect(try desk.names() == Self.body.dropLast())
        toast.action?.perform()
        #expect(try desk.names() == Self.body.dropLast())
    }

    @Test func theLastOneOut() async throws {
        let desk = try await Desk()
        for name in try desk.names().dropLast() { _ = desk.page.remove(try desk.uri(name)) }
        #expect(desk.page.remove(try desk.uri("Mood")) == .add)
        let content = try desk.content()
        #expect(content.area.isEmpty && content.area.reading.isEmpty && content.rows.isEmpty)
        #expect(content.area.deleteQuestion.detail == "Only the area goes.")
    }

    // MARK: - The sheets (§3.6)

    @Test func addingToIt() async throws {
        let desk = try await Desk()
        #expect(desk.offered() == ["Reading", "Garden log", "Kitchen reno", "Autumn kilometres", "Read every day"])
        #expect(desk.offered("read") == ["Reading", "Read every day"] && desk.offered("tuba").isEmpty)
        let said = desk.page.add([try desk.offer("Reading"), try desk.offer("Autumn kilometres")])
        #expect(said == "Added Reading and Autumn kilometres to Body.")
        #expect(try desk.names() == Self.body + ["Reading", "Autumn kilometres"])
        #expect(try desk.content().area.reading == "9 trackers and 1 challenge" && desk.toasts.isEmpty)
        #expect(!desk.offered().contains("Reading"))
        guard case .challenge = try #require(try desk.content().rows.last).content else {
            Issue.record("a challenge isn't drawn as one"); return
        }
        #expect(desk.page.add([]) == nil)
        #expect(desk.page.add([try desk.uri("Run")]) == nil, "it is in already")
    }

    /// One taken out of it is offered again, a private one by its space.
    @Test func thePrivateOneIsOffered() async throws {
        let desk = try await Desk()
        _ = desk.page.remove(try desk.uri("Resting pulse"))
        let offer = try #require(desk.page.candidates("pulse").first)
        #expect(AreaAddState.words(offer).note == "Private space")
        #expect(try desk.content().area.privateLine == nil)
        #expect(desk.page.add([offer.uri]) == "Added Resting pulse to Body.")
        #expect(try desk.names().last == "Resting pulse")
    }

    @Test func itsDetails() async throws {
        let desk = try await Desk()
        #expect(desk.page.save(name: "Health", description: "What the body did."))
        var area = try desk.content().area
        #expect(area.name == "Health" && area.description == "What the body did.")
        #expect(area.privateLine == "Resting pulse is kept in your private space. The area’s name and description are in the public record.")
        #expect(desk.page.save(name: "Health", description: ""))
        area = try desk.content().area
        #expect(area.description.isEmpty && desk.store.area(desk.page.uri)?.value["description"] == nil)
        #expect(try desk.names() == Self.body && desk.toasts.isEmpty)
    }

    /// The page stays as it was while it leaves, and Undo brings the area back
    /// whole.
    @Test func deletingAndUndo() async throws {
        let desk = try await Desk()
        var wasThere = false
        desk.page.delete { wasThere = desk.store.area(desk.page.uri) != nil }
        #expect(wasThere, "the page goes first")
        #expect(desk.store.area(desk.page.uri) == nil && desk.store.trackers.contains { $0.tracker.name == "Water" })
        #expect(try desk.names() == Self.body, "it is drawn as it goes")
        let toast = try #require(desk.toasts.last)
        #expect(toast.message == "Deleted the Body area. Its trackers are still here." && toast.action?.label == "Undo")
        toast.action?.perform()
        let again = AreaViewModel(desk.container.social, uri: desk.page.uri)
        #expect(again.content?.rows.map(\.name) == Self.body)
    }
}
