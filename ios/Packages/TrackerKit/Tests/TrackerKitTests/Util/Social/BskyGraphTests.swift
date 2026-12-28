// Your Bluesky follows and blocks, counted here (docs/ios/port/
// 27-bluesky-graph.md §1; `src/utils/bskyGraph.js`): the model and its words,
// from `scripts/check-bsky-graph.mjs`.

import Foundation
import Testing
@testable import TrackerKit

private let mira = "did:plc:mira", jo = "did:plc:jo", kim = "did:plc:kim", far = "did:plc:far", rude = "did:plc:rude"

@Suite struct BskyGraphTests {
    typealias Settings = BskyGraph.Settings
    typealias Held = BskyGraph.Held
    static let locale = Locale(identifier: "en_US")

    static func records(_ subjects: [String]) -> [RepoRecord] {
        subjects.enumerated().map { i, did in StoreVectors.row("follow", "r\(i)", ["subject": .string(did)]) }
    }

    static func people(_ follows: [String] = [], _ blocks: [String] = [], _ settings: Settings = Settings(asked: false), _ held: Held? = nil) -> BskyGraph.People {
        BskyGraph.People(follows: records(follows), blocks: records(blocks), settings: settings, held: held)
    }

    static let on = Settings(follows: true, blocks: true)
    static func prefs(_ graph: JSONValue) -> Settings { Settings(["bskyGraph": graph]) }

    // MARK: Who

    /// Your own records are the whole of it until the account says otherwise.
    @Test func nothingChosen() {
        let g = Self.people([mira, mira, "nobody"], [rude], Settings(nil), Held(follows: [jo], blocks: [kim], here: [jo, kim]))
        #expect(g.follows == [mira] && g.blocks == [rude] && g.allFollows == [mira] && g.allBlocks == [rude])
    }

    /// Lists are of those who are here; a question about one person knows everyone.
    @Test func bothSources() {
        let g = Self.people([kim], [], Self.on, Held(follows: [mira, far, kim], blocks: [rude], here: [mira, kim]))
        #expect(g.follows == [kim, mira], "your own first, each once")
        #expect(g.allFollows == [far, kim, mira] && g.blocks.isEmpty && g.allBlocks == [rude])
        #expect(Self.people([], [], Self.on, Held(follows: [mira])).follows.isEmpty, "nobody is claimed to be here before the AppView says so")
        let blocking = Self.people([], [kim], Self.on, Held(blocks: [rude, far, jo], here: [rude]))
        #expect(blocking.blockList == [kim, rude, far, jo], "those here first")
    }

    @Test func aBlockWinsOverAFollow() {
        let held = Held(follows: [mira, jo], blocks: [kim], here: [mira, jo, kim])
        let g = Self.people([kim], [mira], Self.on, held)
        #expect(g.follows == [jo] && g.allFollows == [jo] && Set(g.blocks) == [kim, mira])
        #expect(Set(Self.people([kim], [], Settings(follows: true), held).follows) == [jo, kim, mira], "with their blocks not counted, not")
    }

    // MARK: Exceptions

    @Test func undoingOneHere() throws {
        let held = Held(follows: [mira, jo], blocks: [rude], here: [mira, jo])
        let undone = try #require(Self.on.undoing(.follow, mira, true, held: held))
        #expect(undone.unfollowed == [mira] && Self.people([], [], undone, held).allFollows == [jo])
        #expect(undone.undoing(.follow, mira, true, held: held) == nil, "once")
        #expect(undone.undoing(.follow, kim, true, held: held) == nil, "nobody Bluesky doesn’t have you following")
        #expect(Settings(blocks: true).undoing(.follow, jo, true, held: held) == nil, "nor with follows off")
        #expect(undone.undoing(.follow, mira, false, held: held)?.unfollowed == [])
        #expect(undone.undoing(.follow, jo, false, held: held) == nil, "nothing to take back")
        #expect(Self.on.undoing(.block, rude, true, held: held)?.unblocked == [rude])
        var gone = held
        gone.follows = [jo]
        #expect(undone.undoing(.follow, jo, true, held: gone)?.unfollowed == [jo], "one unfollowed there too needs none")
        #expect(undone.pruned(Held(blocks: [])).unfollowed == [mira], "a list not read keeps them")
        #expect(Self.people([mira], [], undone, held).allFollows.contains(mira), "your own follow counts, whatever the exception says")
    }

    // MARK: The record

    @Test func theSettingRead() {
        #expect(Settings(nil) == Settings(asked: false) && Self.prefs([]) == Settings(asked: false))
        #expect(Self.prefs(["follows": 1, "blocks": "true"]) == Settings(), "only true is on")
        let odd: JSONValue = ["blocks": true, "unblocked": [.string(rude), .string(rude), "x", .null, "did:", "did:web:a.example"], "unfollowed": .string(mira)]
        #expect(Self.prefs(odd) == Settings(blocks: true, unblocked: [rude, "did:web:a.example"]))
    }

    /// No empty list, nothing past the cap, the newest kept.
    @Test func theSettingWritten() {
        #expect(Settings(follows: true).record == ["follows": true, "blocks": false])
        let many = (0 ..< 2100).map { "did:plc:p\($0)" }
        let record = Settings(follows: true, blocks: true, unfollowed: many, unblocked: [rude, "x"]).record.objectValue
        #expect(record?["unfollowed"]?.arrayValue?.count == BskyGraph.maxExceptions && record?["unfollowed"]?.arrayValue?.first == "did:plc:p0")
        #expect(record?["unblocked"] == [.string(rude)])
        #expect(Self.prefs(Self.on.record) == Self.on)
    }

    @Test func whatADeviceHeld() {
        #expect(Held(json: ["follows": [.string(mira), 5], "blocks": .null]) == Held(follows: [mira]))
        for bad in [nil, .null, "x", [:], ["here": []]] as [JSONValue?] { #expect(Held(json: bad) == nil) }
        for held in [Held(follows: [], blocks: [rude], here: []), Held(blocks: [])] { #expect(Held(json: held.json) == held) }
    }

    // MARK: Whether it is the whole of it

    @Test func aListIsWholeOnlyOnceRead() {
        func state(_ kind: BskyGraph.Kind = .follow, own: OwnRecordsState = .known, held: Held? = nil, isRead: Bool = false, failed: Bool = false,
                   online: Bool = true, fresh: Bool = false) -> OwnRecordsState {
            BskyGraph.state(kind, own: own, settings: Settings(follows: true), held: held, isRead: isRead, failed: failed, online: online, fresh: fresh)
        }
        #expect(state(own: .wait) == .wait && state(own: .failed) == .failed)
        #expect(state() == .wait && state(failed: true) == .failed && state(online: false) == .offline && state(isRead: true) == .known)
        #expect(state(held: Held(follows: [])) == .known, "what this device held from before will do")
        #expect(state(held: Held(follows: []), fresh: true) == .wait, "but where a new one would be missed")
        #expect(state(.block) == .known, "the other list isn’t counted")
    }

    // MARK: The words

    static func notes(_ held: Held?, _ settings: Settings = Settings(asked: false)) -> [String] {
        BskyGraph.choices(held, settings, locale: locale).map { "\($0.kind.rawValue): \($0.note)" }
    }

    @Test func theSwitches() {
        #expect(Self.notes(Held(follows: [mira, jo, far], blocks: [rude], here: [mira])) == ["follow: 3 accounts, 1 here so far", "block: 1 account, none here so far"])
        #expect(Self.notes(Held(follows: [mira], blocks: [], here: [])) == ["follow: 1 account, none here so far"], "nobody blocked: no switch")
        #expect(Self.notes(Held(follows: [], blocks: [], here: []), Self.on) == ["follow: 0 accounts", "block: 0 accounts"], "unless it is on, or it couldn’t be turned off")
        #expect(Self.notes(nil, Self.on) == ["follow: ", "block: "] && Self.notes(nil).isEmpty)
        #expect(Self.notes(Held(follows: [mira])) == ["follow: 1 account"], "who is here isn’t known")
        #expect(Self.notes(Held(follows: (0 ..< 1204).map { "did:plc:p\($0)" }, here: [])) == ["follow: 1,204 accounts, none here so far"])
        #expect([Self.on, Settings(follows: true), Settings(blocks: true), Settings()].map(BskyGraph.word) == ["On", "Follows", "Blocks", "Off"])
    }

    @Test func thoseBlockedElsewhere() {
        func line(_ own: [String], _ theirs: [String], here: [String] = []) -> String? {
            BskyGraph.blockedElsewhere(Self.people([], own, Self.on, Held(blocks: theirs, here: here)), locale: Self.locale)
        }
        #expect(line([], []) == nil && line([], [rude], here: [rude]) == nil)
        #expect(line([], [rude]) == "The account you block on Bluesky isn’t here so far.")
        #expect(line([], [rude, far]) == "None of the 2 accounts you block on Bluesky are here so far.")
        #expect(line([kim], [rude]) == "1 account you block on Bluesky isn’t here so far.")
        #expect(line([kim], [rude, far]) == "2 accounts you block on Bluesky aren’t here so far.")
    }

    @Test func undoneHereAndStillThere() {
        #expect(BskyGraph.still(.follow, "@mira.test") == "Unfollowed @mira.test here. You still follow them on Bluesky.")
        #expect(BskyGraph.still(.block, "@mira.test") == "Unblocked @mira.test here. You still block them on Bluesky.")
        #expect(BskyGraph.hint(follows: true).hasSuffix("are told, as with any follow.") && !BskyGraph.hint(follows: false).contains("told"))
    }
}
