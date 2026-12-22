// 13-screens-social-you.md §1.2, §20: whether an AppView has been seen
// answering, and what the social models do with what they read: the last
// answer asked for, and only for the account that asked.

import Foundation
import Testing
@testable import TrackerKit

@MainActor struct AppViewTrustTests {
    @Test func anAppViewIsUnknownUntilARowSaysOtherwise() {
        let trust = AppViewTrust(configured: true)
        #expect(trust.configured && !trust.live && trust.state == .unknown)
        trust.markLive()
        #expect(trust.live && trust.state == .live)
        // Another account's proof says nothing for the next one's counts.
        trust.reset()
        #expect(trust.configured && !trust.live && trust.state == .unknown)

        let dark = AppViewTrust(configured: false)
        #expect(!dark.configured && dark.state == .dark)
    }

    @Test func aRowProvesItAndAnEmptyAnswerDoesNot() async throws {
        let social = try await SocialWorld(), reads = LatestRead()
        var landed: [[Int]] = []
        func read(_ rows: [Int]) async { await reads.run(social.cx, proof: { !$0.isEmpty }, { rows }) { landed.append($0) }.value }
        await read([])
        #expect(landed == [[]] && social.appView.state == .unknown)
        await read([1])
        #expect(landed == [[], [1]] && social.appView.state == .live)
    }

    /// Two reads out at once: whichever comes back last, the one asked last is
    /// the one that counts, and what the other found still proves the AppView.
    @Test func onlyTheLastReadLands() async throws {
        let social = try await SocialWorld(), reads = LatestRead()
        let first = SocialWorld.Net.Gate(), second = SocialWorld.Net.Gate()
        var landed: [String] = []
        let a = reads.run(social.cx, proof: { _ in true }, { await first.pass(); return "first" }) { landed.append($0) }
        #expect(reads.isOut)
        let b = reads.run(social.cx, { await second.pass(); return "second" }) { landed.append($0) }
        second.open()
        await b.value
        #expect(landed == ["second"] && !reads.isOut)
        first.open()
        await a.value
        #expect(landed == ["second"] && social.appView.live)
    }

    @Test func aDroppedReadChangesNothing() async throws {
        let social = try await SocialWorld(), reads = LatestRead(), gate = SocialWorld.Net.Gate()
        var landed = 0
        let read = reads.run(social.cx, { await gate.pass(); return 1 }) { landed += $0 }
        reads.drop()
        #expect(!reads.isOut)
        gate.open()
        await read.value
        #expect(landed == 0)
    }

    /// The account changed while it was out: it neither lands nor proves
    /// anything, though it was the last read asked for.
    @Test(arguments: [true, false])
    func anAnswerForTheAccountLeftIsDropped(_ sameAgain: Bool) async throws {
        let social = try await SocialWorld(), reads = LatestRead(), gate = SocialWorld.Net.Gate()
        await social.world.signIn()
        var landed = 0
        let read = reads.run(social.cx, proof: { _ in true }, { await gate.pass(); return 1 }) { landed += $0 }
        await social.change(to: sameAgain ? StoreVectors.me : "did:plc:other")
        gate.open()
        await read.value
        #expect(landed == 0 && social.appView.state == .unknown)
    }

    @Test func aWatchFollowsWhatItReads() async throws {
        let social = try await SocialWorld(), watch = SocialWatch()
        var seen: [Bool] = [], back = 0
        #expect(!watch.isRunning)
        watch.follow({ social.world.sync.online }) { seen.append($0) }
        watch.whenBackOnline(social.world.sync) { back += 1 }
        #expect(watch.isRunning && seen == [true] && back == 0)
        social.world.sync.set(online: false)
        await social.world.settle()
        #expect(seen == [true, false] && back == 0)
        social.world.sync.set(online: true)
        await social.world.settle()
        #expect(seen == [true, false, true] && back == 1)
        // The same value again asks for nothing.
        social.world.sync.set(online: true)
        await social.world.settle()
        #expect(seen.count == 3)
        watch.stop()
        social.world.sync.set(online: false)
        await social.world.settle()
        #expect(!watch.isRunning && seen.count == 3)
    }

    @Test func aMemoWorksAFigureOutOnce() {
        let memo = Memo<Int, String>()
        var made = 0
        func value(_ key: Int) -> String { memo.value(for: key) { made += 1; return "\(key)" } }
        #expect([value(1), value(1), value(2), value(1)] == ["1", "1", "2", "1"])
        #expect(made == 3)
    }
}
