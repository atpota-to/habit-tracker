// The two screens that ask about counting your Bluesky follows and blocks
// (docs/ios/port/27-bluesky-graph.md §4; `src/hooks/useBskyGraph.js`, `src/screens/settings/BskyGraphSheet.jsx`).

import Foundation
import Testing
@testable import TrackerKit

private let mira = "did:plc:mira", far = "did:plc:far", rude = "did:plc:rude"

@MainActor @Suite struct BskyGraphModelTests {
    let world = StoreWorld()
    var store: TrackerStore { world.store }

    /// The model up, on an account that follows two there, one here, and blocks
    /// `blocks`.
    private func open(blocks: [String] = [rude], here: Set<String>? = [mira]) async -> BskyGraphModel {
        world.bluesky(follows: [mira, far], blocks: blocks, here: here)
        await world.signIn()
        let model = BskyGraphModel(store)
        model.start()
        await world.settle()
        return model
    }

    // MARK: First run

    /// Both start on, and only what was shown is written.
    @Test func firstRunOffersBoth() async throws {
        let model = await open()
        #expect(!model.isChecking && model.offers.map(\.note) == ["2 accounts, 1 here so far", "1 account, none here so far"])
        #expect(model.isOn(.follow) && model.isOn(.block) && model.hint == BskyGraph.hint(follows: true))
        await model.commit()
        #expect(store.graphSettings.asked == false, "never on the page, never written")
        model.shown()
        model.pick(.block, false)
        #expect(store.graphSettings.asked == false, "kept until Finish")
        await model.commit()
        #expect(store.graphSettings == .init(follows: true) && store.graph.follows == [mira], "at once, from what was read")
        model.stop()
    }

    @Test func aListWithNobodyStartsOff() async throws {
        let model = await open(blocks: [])
        #expect(model.offers.map(\.kind) == [.follow] && !model.isOn(.block))
        model.pick(.follow, false)
        model.shown()
        #expect(model.hint == nil)
        await model.commit()
        #expect(!store.graphSettings.asked, "off already: nothing to write")
        model.stop()
    }

    /// A replay starts from what the account chose.
    @Test func aReplayShowsItAsItIs() async throws {
        world.prefer(["follows": false, "blocks": true])
        let model = await open()
        #expect(!model.isOn(.follow) && model.isOn(.block))
        model.stop()
    }

    @Test func nothingIsOfferedWithNoAnswer() async throws {
        let model = await open(here: nil)
        #expect(!model.isChecking && model.offers.isEmpty)
        model.shown()
        await model.commit()
        #expect(!store.graphSettings.asked)
        model.stop()
    }

    @Test func readAgainWhenBackOnline() async throws {
        world.bluesky(follows: [mira], here: [mira])
        await world.signIn()
        world.network.isOnline = false
        world.sync.set(online: false)
        let model = BskyGraphModel(store)
        #expect(model.isChecking)
        model.start()
        #expect(!model.isChecking && model.offers.isEmpty && model.sheet.problem == BskyGraph.offline && !model.sheet.canRetry)
        world.network.isOnline = true
        world.sync.set(online: true)
        await world.settle { !model.offers.isEmpty }
        // Leaving and coming back reads nothing again.
        world.services.forgetCalls()
        model.stop()
        model.start()
        await world.settle()
        #expect(model.offers.count == 1 && world.listsRead.isEmpty)
        model.stop()
    }

    // MARK: Settings

    @Test func theSheet() async throws {
        world.bluesky(follows: [mira, far], blocks: [], here: [mira])
        await world.signIn()
        let gate = world.services.hold { $0.collection == BskyGraph.Kind.follow.nsid }
        let model = BskyGraphModel(store)
        model.start()
        await world.settle { gate.isWaiting }
        #expect(model.sheet == .init(content: .checking, hint: nil, problem: nil, canRetry: false, isPublic: false))
        gate.open()
        await world.settle { model.sheet.content != .checking }
        #expect(model.sheet == .init(content: .choices(model.offers), hint: nil, problem: nil, canRetry: false, isPublic: true))
        #expect(await model.set(.follow, true))
        #expect(store.graphSettings == .init(follows: true) && store.graph.follows == [mira] && model.sheet.hint == BskyGraph.hint(follows: true))
        #expect(await model.set(.follow, false))
        #expect(store.graph.follows.isEmpty)
        model.stop()
    }

    @Test func nobodyThere() async throws {
        world.bluesky(here: [])
        await world.signIn()
        let model = BskyGraphModel(store)
        model.start()
        await world.settle()
        #expect(model.sheet == .init(content: .nobody, hint: nil, problem: nil, canRetry: false, isPublic: false))
        model.stop()
    }

    /// One that is on can be turned off whatever came of the read.
    @Test func onAndTheListsCannotBeRead() async throws {
        world.prefer(["follows": true, "blocks": false])
        world.bluesky(follows: [mira], here: [mira])
        await world.signIn()
        await world.settle { store.bskyAt != nil }
        world.services.fail { $0.collection.hasPrefix("app.bsky.graph.") ? StoreWorld.error(502) : nil }
        let model = BskyGraphModel(store)
        model.start()
        await world.settle()
        #expect(model.sheet.problem == BskyGraph.checkFailed && model.sheet.canRetry && model.sheet.isPublic)
        #expect(model.sheet.content == .choices([.init(kind: .follow, label: "Follow who you follow there", note: "1 account, 1 here so far")]), "what this device holds")
        world.services.answer()
        model.retry()
        await world.settle { model.sheet.problem == nil }
        #expect(await model.set(.follow, false))
        #expect(!store.graphSettings.isOn)
        model.stop()
    }

    /// Try again asks an AppView that couldn't say, too.
    @Test func anAppViewThatCameBack() async throws {
        let model = await open(here: nil)
        #expect(model.sheet.problem == BskyGraph.checkFailed && model.sheet.canRetry && model.sheet.content == .choices([]))
        world.services.sayHere([mira])
        model.retry()
        await world.settle { !model.offers.isEmpty }
        #expect(model.offers.count == 2 && model.sheet.problem == nil)
        model.stop()
    }

    @Test func anotherAccountIsAskedAfresh() async throws {
        let model = await open()
        #expect(!model.offers.isEmpty)
        store.reset()
        world.bluesky(follows: [], blocks: [far], here: [], of: "did:plc:two")
        await world.signIn("did:plc:two")
        await world.settle { !model.isChecking }
        #expect(model.offers.map(\.kind) == [.block])
        model.stop()
    }
}
