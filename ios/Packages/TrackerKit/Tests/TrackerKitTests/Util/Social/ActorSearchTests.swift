// Finding people as you type: `src/hooks/useActorSearch.js`
// (docs/ios/port/13-screens-social-you.md §2.9; check-social-models'
// "useActorSearch starts empty and unsettled").

import Testing
@testable import TrackerKit

@Suite struct ActorSearchTests {
    static let mira = ActorSummary(did: "did:plc:mira", handle: "mira.test", displayName: "Mira")
    static let rowan = ActorSummary(did: "did:plc:rowan", handle: "rowan.test")

    @Test func itStartsEmptyAndUnsettled() {
        var search = ActorSearch()
        #expect(search.results().isEmpty && !search.loading && !search.settled && !search.failed)
        #expect(search.status(online: true) == nil && search.status(online: false) == nil)
        let blank = search.type("  "), at = search.type("@")
        #expect(blank == nil && at == nil && !search.settled)
        _ = search.type("@mira")
        #expect(search.query == "mira" && search.loading && !search.settled)
        #expect(ActorSearch.delay == .milliseconds(220))
    }

    @Test func onlyTheLastQuerysAnswerLands() throws {
        var search = ActorSearch(limit: 6)
        let firstAsked = search.type("mi")
        let first = try #require(firstAsked)
        #expect(first.query == "mi" && first.limit == 6 && search.isWanted(first))
        let same = search.type(" mi ")
        #expect(same == nil && search.isWanted(first))
        let secondAsked = search.type("mir")
        let second = try #require(secondAsked)
        #expect(!search.isWanted(first))
        search.answered(first, [Self.rowan])
        #expect(search.loading && search.results().isEmpty)
        search.answered(second, [Self.mira, Self.rowan])
        #expect(search.settled && search.results() == [Self.mira, Self.rowan])
        #expect(search.results(excluding: ["did:plc:mira"]) == [Self.rowan])
        #expect(search.status(online: true) == .found(2))
        #expect(search.status(online: true, excluding: ["did:plc:mira"]) == .found(1))

        // The last answer stays while the next is pending.
        _ = search.type("mira")
        #expect(search.results().count == 2 && !search.settled && search.status(online: true) == nil)
        // Too short to search: the results clear.
        _ = search.type("")
        #expect(search.results().isEmpty && !search.loading && !search.settled)
    }

    @Test func aSearchThatDidNotAnswer() throws {
        var search = ActorSearch()
        let firstAsked = search.type("mira")
        let first = try #require(firstAsked)
        #expect(search.status(online: true) == .loading)
        search.answered(first, [], failed: true)
        #expect(search.failed && search.settled && search.status(online: true) == .failed)
        // It holds while Try again asks.
        let againAsked = search.retry()
        let again = try #require(againAsked)
        #expect(search.failed && search.loading && search.status(online: true) == .failed && again.query == "mira")
        search.answered(again, [])
        #expect(!search.failed && search.status(online: true) == .nobody("mira"))
        #expect(search.status(online: false) == .offline)
        // Another query's failure isn't this one's.
        let onceMore = search.retry()
        search.answered(try #require(onceMore), [], failed: true)
        _ = search.type("mirat")
        #expect(!search.failed && search.status(online: true) == .loading)
    }

    @Test func aShortestQuery() {
        var search = ActorSearch(minLength: 2)
        let one = search.type("m"), two = search.type("mi")
        #expect(one == nil && two != nil)
        var none = ActorSearch(minLength: 0)
        let empty = none.retry()
        #expect(empty == nil)
    }

    @Test func theWords() {
        #expect(ActorSearch.words(.offline) == "Searching needs a connection." && ActorSearch.words(.loading) == "Searching…")
        #expect(ActorSearch.words(.failed) == "Couldn’t search just now.")
        #expect(ActorSearch.words(.nobody("zz")) == "No one on Bluesky matches “zz”.")
        #expect(ActorSearch.words(.found(1)) == "1 person found" && ActorSearch.words(.found(6)) == "6 people found")
    }
}
