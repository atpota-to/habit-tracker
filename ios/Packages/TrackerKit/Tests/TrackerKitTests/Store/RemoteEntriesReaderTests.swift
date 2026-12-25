// 12-screens-trackers.md §9.1: someone else's entries for one tracker, over a
// fake host: every page, a read that can't finish, and the connection.

import Foundation
import Synchronization
import Testing
@testable import TrackerKit

private let mira = "did:plc:mira", run = "at://did:plc:mira/to.atpota.tracker.number/run"
private let list = "com.atproto.repo.listRecords", crew = StoreVectors.group
private let crewKm = "\(StoreVectors.group)/did:plc:mira/to.atpota.tracker.number/km"

private func logged(_ tracker: String, _ date: String, _ value: Int) -> JSONObject {
    ["tracker": .string(tracker), "date": .string(date), "value": .int(value), "createdAt": .string("\(date)T08:00:00.000Z")]
}

@MainActor struct RemoteEntriesReaderTests {
    private func reader(_ social: SocialWorld, _ isWanted: Shown<Bool> = Shown(true)) -> RemoteEntriesReader {
        RemoteEntriesReader(social.cx, uri: run, did: mira, space: nil) { isWanted.value }
    }

    /// `pages` of one entry each: page `n` leads to `n + 1`, and past the last nowhere.
    private func pages(_ social: SocialWorld, _ days: [[JSONObject]]) {
        social.net.answer(list) { request in
            let at = Int(SocialWorld.Net.query(request)["cursor"] ?? "") ?? 0
            let rows = days[at].enumerated().map { i, value -> JSONValue in
                ["uri": .string("at://\(mira)/to.atpota.tracker.entry/\(at)-\(i)"), "cid": "c", "value": .object(value)]
            }
            var page: JSONObject = ["records": .array(rows)]
            if at + 1 < days.count { page["cursor"] = .string(String(at + 1)) }
            return .object(page)
        }
    }

    /// No page's order is the days', and the repo holds every tracker's.
    @Test func everyPageInTheDaysOrder() async throws {
        let social = try await SocialWorld()
        pages(social, [[logged(run, "2026-10-14", 5), logged("at://did:plc:mira/to.atpota.tracker.number/swim", "2026-10-15", 1)],
                       [logged(run, "2026-10-18", 8)], [["value": 3], logged(run, "2026-10-02", 6)]])
        let entries = reader(social)
        #expect(entries.status == .idle)
        entries.start()
        #expect(entries.status == .loading && entries.entries.isEmpty)
        await social.until { entries.status == .ready }
        #expect(entries.entries.map { $0.value["date"]?.stringValue } == ["2026-10-02", "2026-10-14", "2026-10-18"])
        #expect(entries.entries.map(\.rkey) == ["2-1", "0-0", "1-0"])
        let asked = social.net.asked(list)
        #expect(asked.count == 3 && asked.allSatisfy { $0.contains("limit=100") && $0.contains("collection=to.atpota.tracker.entry") })
        entries.stop()
    }

    /// A page with nothing on it is the last, whatever it leads to.
    @Test func anEmptyPageEndsIt() async throws {
        let social = try await SocialWorld()
        social.net.answer(list) { _ in ["records": [], "cursor": "more"] }
        let entries = reader(social)
        entries.start()
        await social.until { entries.status == .ready }
        #expect(entries.entries.isEmpty && social.net.asked(list).count == 1)
        entries.stop()
    }

    /// Past a hundred pages it is part of the history, and never a figure.
    @Test func tooManyToRead() async throws {
        let social = try await SocialWorld()
        social.net.answer(list) { request in
            let at = Int(SocialWorld.Net.query(request)["cursor"] ?? "") ?? 0
            return ["records": [["uri": .string("at://\(mira)/to.atpota.tracker.entry/\(at)"), "value": .object(logged(run, "2026-10-18", 1))]],
                    "cursor": .string(String(at + 1))]
        }
        let entries = reader(social)
        entries.start()
        await social.until { entries.status == .partial }
        #expect(entries.entries.isEmpty && social.net.asked(list).count == 100 && !entries.isRetrying)
        entries.stop()
    }

    /// Nor is one whose pages are longer than anyone's.
    @Test func tooMuchToRead() async throws {
        let social = try await SocialWorld()
        social.net.answer(list) { request in
            let at = Int(SocialWorld.Net.query(request)["cursor"] ?? "") ?? 0
            var value = logged(run, "2026-10-18", 1)
            value["note"] = .string(String(repeating: "a", count: 1000))
            return ["records": [["uri": .string("at://\(mira)/to.atpota.tracker.entry/\(at)"), "value": .object(value)]], "cursor": .string(String(at + 1))]
        }
        let entries = RemoteEntriesReader(social.cx, uri: run, did: mira, space: nil, maxBytes: 4500) { true }
        entries.start()
        await social.until { entries.status == .partial }
        #expect(entries.entries.isEmpty && social.net.asked(list).count == 4)
        entries.stop()
    }

    /// A read nobody waits for any more asks for no more pages.
    @Test func aPageLeftStopsReading() async throws {
        let social = try await SocialWorld()
        pages(social, (0 ..< 20).map { [logged(run, "2026-10-18", $0)] })
        let gate = social.net.hold(list), entries = reader(social)
        entries.start()
        await social.until { gate.waiting == 1 }
        entries.stop()
        gate.open()
        await social.settle()
        #expect(social.net.asked(list).count == 1 && entries.entries.isEmpty)
    }

    @Test func aReadThatFailsIsAskedAgain() async throws {
        let social = try await SocialWorld()
        social.net.put(mira, .entry, "a", logged(run, "2026-10-18", 8))
        social.net.fail(list)
        let entries = reader(social)
        entries.start()
        await social.until { entries.status == .failed }
        #expect(!entries.isRetrying)
        let gate = social.net.hold(list)
        entries.retry()
        // It says so until the answer lands.
        await social.until { entries.isRetrying && gate.waiting == 1 }
        #expect(entries.status == .failed)
        social.net.mend(list)
        gate.open()
        await social.until { entries.status == .ready }
        #expect(entries.entries.count == 1 && !entries.isRetrying)
        entries.stop()
    }

    /// What was read stays while the connection is gone, and through a blip.
    @Test func offline() async throws {
        let social = try await SocialWorld()
        social.net.put(mira, .entry, "a", logged(run, "2026-10-18", 8))
        await social.set(online: false)
        let entries = reader(social)
        entries.start()
        #expect(entries.status == .offline)
        await social.set(online: true)
        await social.until { entries.status == .ready }
        await social.set(online: false)
        #expect(entries.status == .ready && entries.entries.count == 1)
        social.net.fail(list)
        await social.set(online: true)
        #expect(entries.status == .ready && entries.entries.count == 1 && !entries.isRetrying)
        social.net.mend(list)
        social.net.put(mira, .entry, "b", logged(run, "2026-10-17", 3))
        entries.retry()
        await social.until { entries.entries.count == 2 }
        entries.stop()
    }

    /// Nothing is read for a page with no use for it, and what was read goes.
    @Test func onlyWhileWanted() async throws {
        let social = try await SocialWorld(), wanted = Shown(false)
        social.net.put(mira, .entry, "a", logged(run, "2026-10-18", 8))
        let entries = reader(social, wanted)
        entries.start()
        await social.settle()
        #expect(entries.status == .idle && social.net.asked(list).isEmpty)
        wanted.value = true
        await social.until { entries.status == .ready }
        wanted.value = false
        await social.until { entries.status == .idle }
        #expect(entries.entries.isEmpty)
        entries.stop()
    }

    // MARK: In a space

    @Test func aMembersOwn() async throws {
        func row(_ did: String, _ rkey: String, _ value: JSONObject) -> JSONValue { SocialWorld.Net.row(crew, did, .entry, rkey, value) }
        let social = try await SocialWorld.inGroups([])
        social.net.space([row(mira, "b", logged(crewKm, "2026-10-18", 8)), row(mira, "a", logged(crewKm, "2026-10-02", 6)),
                          row(mira, "c", logged(run, "2026-10-03", 1)), row("did:plc:jonas", "d", logged(crewKm, "2026-10-04", 2))])
        let entries = RemoteEntriesReader(social.cx, uri: crewKm, did: mira, space: crew) { true }
        entries.start()
        await social.until { entries.status == .ready }
        #expect(entries.entries.map(\.rkey) == ["a", "b"] && entries.entries.allSatisfy { $0.space == crew })
        // Their host, never a public one.
        #expect(social.net.asked(list).isEmpty)
        // One that didn't answer isn't an empty history, and leaves what was read.
        social.net.space([], partial: true)
        entries.retry()
        await social.settle()
        #expect(entries.status == .ready && entries.entries.count == 2)
        // The next account reads its own.
        await social.change(to: nil)
        #expect(entries.status == .idle && entries.entries.isEmpty)
        entries.stop()

        let again = try await SocialWorld.inGroups([])
        again.net.space([], partial: true)
        let part = RemoteEntriesReader(again.cx, uri: crewKm, did: mira, space: crew) { true }
        part.start()
        await again.until { part.status == .partial }
        again.net.fail("read")
        part.retry()
        await again.until { part.status == .failed }
        part.stop()
    }
}
