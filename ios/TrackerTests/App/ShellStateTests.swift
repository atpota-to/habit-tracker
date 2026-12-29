// The shell's small states (docs/ios/port/11-screens-home-checkin.md §2.2,
// §2.7, §2.13, §2.14, §2.16; 12-screens-trackers.md §1.4).

import Foundation
import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct ShellStateTests {
    private static let uri = "at://did:plc:me/app.ethogram.time/3kread"

    // MARK: The running clock (§2.7)

    /// `RunningClock.jsx`: hidden on its own tracker's page alone.
    @Test func theClockIsHiddenOnItsOwnPage() {
        let clock = RunningClock(trackerUri: Self.uri, startedAt: "2026-10-18T19:38:00.000Z")
        let own = "/profile/did:plc:me/app.ethogram.time/3kread"
        for path in ["/", "/trackers", "\(own)/history", "\(own)/edit", "\(own)2", "/profile/did:plc:me/app.ethogram.number/3kread", ""] {
            #expect(RunningClockStrip.shown(clock, at: path) == clock, "\(path)")
        }
        #expect(RunningClockStrip.shown(clock, at: own) == nil)
        #expect(RunningClockStrip.shown(clock, at: "\(own)//") == nil)
        #expect(RunningClockStrip.shown(nil, at: "/") == nil)
    }

    // MARK: The theme (§2.13)

    @Test func theThemeIsKeptForTheNextLaunch() {
        let kv = MemoryKeyValueStore()
        let theme = ThemeController(kv: kv)
        #expect(theme.choice == .system && theme.colorScheme == nil)
        // Nothing is written for the choice nobody made.
        #expect(kv.string(forKey: "ui-theme") == nil || kv.string(forKey: "ui-theme") == "system")
        theme.set(.dark)
        #expect(theme.colorScheme == .dark && kv.string(forKey: "ui-theme") == "dark")
        #expect(ThemeController(kv: kv).choice == .dark)
        theme.set(.light)
        #expect(theme.colorScheme == .light)
        kv.setString("sepia", forKey: "ui-theme")
        #expect(ThemeController(kv: kv).choice == .system)
        // A preview's own choice is the device's appearance.
        theme.sample = .light
        #expect(theme.colorScheme == nil)
        theme.set(.dark)
        #expect(theme.colorScheme == .dark)
    }

    // MARK: Try again (§2.16)

    private func settle(_ isDone: () -> Bool) async {
        for _ in 0..<500 where !isDone() { await Task.yield() }
    }

    @Test func tryAgainIsOneReadAtATime() async {
        var reads = 0, waiting: CheckedContinuation<Void, Never>?
        let center = LoadErrorCenter()
        let retry = LoadRetry(center: center) {
            reads += 1
            await withCheckedContinuation { waiting = $0 }
            throw CancellationError()
        }
        retry.cardShown(true, storeRetrying: false)
        #expect(center.cardShown(on: nil))
        retry.press()
        retry.press()
        #expect(retry.pressing && retry.isBusy(storeRetrying: false))
        await settle { waiting != nil }
        #expect(reads == 1)
        // The card goes while the read runs: the toast stays aside.
        retry.cardShown(false, storeRetrying: false)
        #expect(center.cardShown(on: nil))
        waiting?.resume()
        await settle { !retry.pressing }
        // A read that failed is the card's to say, and it is a new card.
        #expect(retry.attempt == 1 && !retry.pressing)
        retry.cardShown(false, storeRetrying: true)
        #expect(center.cardShown(on: nil) && retry.isBusy(storeRetrying: true))
        retry.cardShown(false, storeRetrying: false)
        #expect(!center.cardShown(on: nil))
    }

    /// The page under a flow says it too, where nobody sees it.
    @Test func aCoveredCardIsNotTheFlows() {
        let center = LoadErrorCenter()
        center.register()
        #expect(center.cardShown(on: nil) && !center.flow.cardShown(on: nil))
        center.flow.register()
        center.unregister()
        #expect(!center.cardShown(on: nil) && center.flow.cardShown(on: nil))
        #expect(center.flow.flow === center.flow)
    }

    /// A page that was left keeps its card, and says nothing there.
    @Test func aCardCountsOnItsOwnPage() {
        let center = LoadErrorCenter(), you = AppRouter.PageOfPlace(place: .you), settings = AppRouter.PageOfPlace(place: .you, route: .settings)
        center.register(on: you)
        #expect(center.cardShown(on: you) && !center.cardShown(on: settings) && !center.cardShown(on: nil))
        // One on no page is over them all.
        center.register()
        #expect(center.cardShown(on: settings) && center.cardShown(on: nil))
        center.unregister()
        center.unregister(on: you)
        #expect(!center.cardShown(on: you) && !center.cardShown(on: settings))
    }

    /// Two screens cross as one goes: the count, not a flag.
    @Test func theCardsAreCounted() {
        let center = LoadErrorCenter()
        center.register()
        do {
            let retry = LoadRetry(center: center) {}
            retry.cardShown(true, storeRetrying: false)
            retry.cardShown(true, storeRetrying: false)
        }
        #expect(center.cardShown(on: nil))
        center.unregister()
        #expect(!center.cardShown(on: nil))
        center.unregister()
        center.register()
        #expect(center.cardShown(on: nil))
    }

    // MARK: A page that couldn't be made (§2.14)

    @Test func aBrokenPagesWords() {
        #expect(ScreenErrorView.words(changesKept: true) == "Your changes are kept. Reload to try again.")
        #expect(ScreenErrorView.words(changesKept: false) == "Reload to try again.")
    }

    // MARK: Seeds (§1.2)

    @Test func aSeedIsTakenOnce() {
        let hints = RouteHints()
        let person = PersonRef(did: "did:plc:mira", handle: "mira.test")
        hints.startCheckin("evening", CheckinStart(card: "x", fromSummary: true))
        hints.returnToSummary("evening", card: "x")
        hints.startChallenge(NewChallengeHint(group: "g", invitees: [person]))
        hints.handOff("g", GroupHandoff(add: [person], name: "Crew"))
        hints.seedProfile("mira.test", person)
        hints.join("c")
        hints.made("t", toast: 4)
        hints.reconcile("t")
        hints.showArea("a")
        hints.startGroup(.own)
        #expect(hints.takeCheckinStart("morning") == nil)
        #expect(hints.takeCheckinStart("evening") == CheckinStart(card: "x", fromSummary: true))
        #expect(hints.takeCheckinStart("evening") == nil)
        #expect(hints.takeSummaryCard("evening") == "x" && hints.takeSummaryCard("evening") == nil)
        #expect(hints.takeNewChallenge()?.invitees == [person] && hints.takeNewChallenge() == nil)
        #expect(hints.takeHandoff("g")?.name == "Crew" && hints.takeHandoff("g") == nil)
        #expect(hints.takeProfile("mira.test") == person && hints.takeProfile("mira.test") == nil)
        #expect(hints.takeJoin("c") && !hints.takeJoin("c"))
        #expect(hints.takeMadeToast("t") == 4 && hints.takeMadeToast("t") == nil)
        #expect(hints.takeReconcile("t") && !hints.takeReconcile("t"))
        #expect(hints.takeArea() == "a" && hints.takeArea() == nil)
        #expect(hints.takeNewGroupKind() == .own && hints.takeNewGroupKind() == nil)
        hints.join("c")
        hints.startGroup(.own)
        hints.clear()
        #expect(!hints.takeJoin("c") && hints.takeNewGroupKind() == nil)
    }

    // MARK: Whose record (§2.2)

    /// A page's record once its account is known, and why there is none yet.
    @Test func aRecordsPageKnowsItsRecord() {
        func facts(_ uri: String, _ lookup: ActorLookup) -> RecordUriFacts { RecordPage<EmptyView>.facts(Permalinks.splitAtUri(uri), lookup: lookup) }
        let byHandle = "at://mira.test/app.ethogram.number/3kswim"
        #expect(facts(byHandle, .ready(did: "did:plc:mira")).uri == "at://did:plc:mira/app.ethogram.number/3kswim")
        #expect(facts(byHandle, .resolving) == RecordUriFacts(uri: nil, status: .resolving))
        #expect(facts(byHandle, .missing) == RecordUriFacts(uri: nil, status: .missing))
        #expect(facts(byHandle, .offline) == RecordUriFacts(uri: nil, status: .offline))
        #expect(facts(byHandle, .failed) == RecordUriFacts(uri: nil, status: .failed))
        // An escaped key is the same key.
        #expect(facts("at://did:plc:mira/app.ethogram.number/a%b", .ready(did: "did:plc:mira")).uri == "at://did:plc:mira/app.ethogram.number/a%b")
        // In a space the address names its author's DID already.
        let inSpace = "at:space/did:plc:me/app.ethogram.personal/self/did:plc:me/app.ethogram.number/3kpulse"
        #expect(facts(inSpace, .ready(did: "did:plc:me")) == RecordUriFacts(uri: inSpace, status: .ready))
        #expect(facts("nonsense", .ready(did: "did:plc:me")) == RecordUriFacts(uri: nil, status: .missing))
    }

    /// Answers when it is told to.
    private final class Server {
        var asked: [String] = [], waiting: [CheckedContinuation<Void, Never>] = [], fails = true

        func resolve(_ handle: String) async throws -> String? {
            asked.append(handle)
            await withCheckedContinuation { waiting.append($0) }
            if fails { throw URLError(.timedOut) }
            return handle == "mira.test" ? "did:plc:mira" : nil
        }
    }

    @Test func aHandleIsLookedUpOnce() async throws {
        let server = Server()
        let actors = ActorDirectory { try await server.resolve($0) }
        // Two pages ask together: one lookup, and its failure is both's.
        let first = Task { try await actors.look(up: "mira.test") }, second = Task { try await actors.look(up: "Mira.Test") }
        await settle { server.waiting.count == 1 && server.asked.count == 1 }
        for _ in 0..<20 { await Task.yield() }
        #expect(server.asked == ["mira.test"])
        server.waiting.removeFirst().resume()
        await #expect(throws: URLError.self) { try await first.value }
        await #expect(throws: URLError.self) { try await second.value }
        #expect(actors.did(of: "mira.test") == nil)

        // Asked again, it answers, and is known from then on.
        server.fails = false
        let third = Task { try await actors.look(up: "mira.test") }
        await settle { server.waiting.count == 1 }
        server.waiting.removeFirst().resume()
        #expect(try await third.value == "did:plc:mira")
        #expect(actors.did(of: "MIRA.test") == "did:plc:mira")

        // A handle nobody has isn't remembered as somebody.
        let nobody = Task { try await actors.look(up: "nobody.test") }
        await settle { server.waiting.count == 1 }
        server.waiting.removeFirst().resume()
        #expect(try await nobody.value == nil)
        #expect(actors.did(of: "nobody.test") == nil)
    }
}
