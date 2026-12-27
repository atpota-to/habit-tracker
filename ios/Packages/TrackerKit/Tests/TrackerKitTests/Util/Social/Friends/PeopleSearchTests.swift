// 13-screens-social-you.md §2.9: the list under the header's field, its keys,
// and who its rows name.

import Foundation
import Testing
@testable import TrackerKit

struct PeopleSearchTests {
    private static let mira = ActorSummary(did: "did:plc:mira", handle: "mira.test", displayName: "Mira Okafor")

    private func search(_ typed: String, _ people: [ActorSummary]? = nil, failed: Bool = false) -> ActorSearch {
        var search = ActorSearch(limit: 8, minLength: PeopleSearch.minLength)
        if let ask = search.type(typed), let people { search.answered(ask, people, failed: failed) }
        return search
    }

    @Test func theKeysGoRoundTheEnds() {
        #expect([nil, 0, 2].map { PeopleSearch.moved($0, by: 1, count: 3) } == [0, 1, 0])
        #expect([nil, 0, 2].map { PeopleSearch.moved($0, by: -1, count: 3) } == [2, 2, 1])
        #expect(PeopleSearch.moved(nil, by: 1, count: 0) == nil && PeopleSearch.moved(5, by: 1, count: 2) == 0)
    }

    @Test func escClosesThenClearsThenLeaves() {
        #expect(PeopleSearch.escape(isListOpen: true, text: "mi") == .closesList && PeopleSearch.escape(isListOpen: false, text: "mi") == .clears)
        #expect(PeopleSearch.escape(isListOpen: false, text: "") == .leaves)
    }

    @Test func oneLetterAsksNothing() {
        let rows = PeopleSearch.rows(search("m"), online: true)
        #expect(rows.isEmpty && rows.spoken == nil && !rows.failed)
    }

    @Test func theLineStandsWhereTheRowsWould() {
        let waiting = PeopleSearch.rows(search("mi"), online: true)
        #expect(waiting.note == "Searching…" && waiting.people.isEmpty && !waiting.isEmpty)
        let nobody = PeopleSearch.rows(search("@mi", []), online: true)
        #expect(nobody.note == "No one on Bluesky matches “mi”." && nobody.spoken == nobody.note)
        let failed = PeopleSearch.rows(search("mi", [], failed: true), online: true)
        #expect(failed.failed && failed.note == "Couldn’t search just now.")
        #expect(PeopleSearch.rows(search("mi"), online: false).note == "Searching needs a connection.")
    }

    @Test func anAnswerInIsItsRowsAndItsCountIsSaid() {
        let one = PeopleSearch.rows(search("mi", [Self.mira]), online: true)
        #expect(one.people == [Self.mira] && one.note == nil && one.spoken == "1 person found")
        // Offline, the rows it has stay.
        let offline = PeopleSearch.rows(search("mi", [Self.mira]), online: false)
        #expect(offline.people == [Self.mira] && offline.note == nil && offline.spoken == "Searching needs a connection.")
    }

    @Test func whoARowNames() {
        #expect(PeopleSearch.named(Self.mira) == .init(title: "Mira Okafor", handle: "@mira.test"))
        #expect(PeopleSearch.named(ActorSummary(did: "d", handle: "mira.test")) == .init(title: "@mira.test"))
        #expect(PeopleSearch.named(ActorSummary(did: "d")) == .init(title: "An account"))
        #expect(PeopleSearch.hint(Self.mira) == PersonRef(did: "did:plc:mira", handle: "mira.test", name: "Mira Okafor", avatar: ""))
    }
}
