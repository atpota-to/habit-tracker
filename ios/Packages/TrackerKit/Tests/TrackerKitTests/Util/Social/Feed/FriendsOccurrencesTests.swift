// Reading someone else's check-in occurrences (docs/ios/port/
// 06-utils-social.md §5.9; scripts/check-friends.mjs). Rows marked Node were
// printed by Node 22.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct FriendsOccurrencesTests {
    typealias O = FriendsOccurrences

    @Test func dayAfter() {
        let rows = [("2026-10-18", "2026-10-19"), ("2026-10-31", "2026-11-01"), ("2026-12-31", "2027-01-01"),
                    ("2026-02-28", "2026-03-01"), ("2028-02-28", "2028-02-29"), ("2026-13-01", "2027-01-02"), ("nope", "")]
        for (day, next) in rows { #expect(O.dayAfter(day) == next, "\(day)") }
        #expect(O.dayAfter(nil) == "")
        // Node: `Date.UTC` reads a two-digit year as one of the 1900s.
        #expect(O.dayAfter("0099-12-31") == "2000-01-01")
        #expect(O.localDay(Double(JSEpoch.ms(FriendsBench.cal.make(2026, 9, 18, 23, 59))), cal: FriendsBench.cal) == "2026-10-18")
    }

    /// The cursor sorts above that day's own occurrences, and listing down
    /// from it reaches every earlier day of its id before another id's.
    @Test func cursor() {
        #expect(O.occurrenceCursor(id: "morning", latest: "2026-10-18") == "morning-2026-10-19")
        #expect(O.occurrenceCursor(id: "", latest: "2026-10-18") == "")
        #expect(O.occurrenceCursor(id: "m", latest: "x") == "")
        #expect(O.occurrenceCursor(id: nil, latest: nil) == "")
        #expect("morning-2026-10-19" > "morning-2026-10-18-1")
        #expect("morning-2026-10-01-1" > "evening-2026-10-18-1")
    }

    @Test func belongs() {
        #expect(O.isOccurrenceOf("morning-2026-10-18-1", id: "morning"))
        #expect(!O.isOccurrenceOf("mood-sample-2026-10-18-1", id: "mood"))
        #expect(!O.isOccurrenceOf("evening-2026-10-18-1", id: "morning"))
        #expect(!O.isOccurrenceOf("morning-2026-10-18-1", id: "") && !O.isOccurrenceOf(nil, id: "morning"))
        let page = ["morning-2026-10-18-1", "morning-2026-10-17-1", "evening-2026-10-18-1"].map {
            OccurrenceRecord(uri: "at://x/to.atpota.tracker.checkin/\($0)", value: [:])
        }
        #expect(O.pageFor(id: "morning", records: page) == Array(page.prefix(2)))
    }

    @Test func ids() {
        func config(_ ids: [String]) -> CheckinsValue {
            CheckinsValue(raw: ["checkins": .array(ids.map { ["id": .string($0)] })])
        }
        #expect(O.checkinIds(config(["morning", "Bad id", "morning", "evening"])) == ["morning", "evening"])
        #expect(O.checkinIds(nil) == [])
        let ten = (0 ..< 10).map { "c\($0)" }
        #expect(O.checkinIds(config(ten)) == Array(ten.prefix(8)))
        #expect(O.checkinIds(config(ten), max: 2) == ["c0", "c1"])
    }

    @Test func authors() {
        let items = [
            FeedItem(id: "1", actorDid: "did:a", date: "2026-10-17"), FeedItem(id: "2", actorDid: "did:a", date: "2026-10-18"),
            FeedItem(id: "3", actorDid: "did:me", date: "2026-10-18"),
            FeedItem(id: "4", actorDid: "did:b", createdAt: "2026-10-16T07:40:00"),
            FeedItem(id: "5", actorDid: "", date: "2026-10-18"), FeedItem(id: "6", actorDid: "did:c"),
        ]
        let read = O.authorsToRead(items, viewerDid: "did:me", cal: FriendsBench.cal)
        #expect(read.map(\.did) == ["did:a", "did:b"] && read.map(\.day) == ["2026-10-18", "2026-10-16"])
        // A caller's own reading of an item's time.
        let ended = FeedItem(id: "7", actorDid: "did:c", endedAt: "2026-10-14T07:40:00")
        let own = O.authorsToRead([ended], viewerDid: nil, timeOf: { FriendsFeed.itemTime($0, cal: FriendsBench.cal) },
                                  cal: FriendsBench.cal)
        #expect(own.map(\.day) == ["2026-10-14"])
    }
}
