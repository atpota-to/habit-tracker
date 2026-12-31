// Notifications (docs/ios/port/06-utils-social.md §5.6; scripts/
// check-social-models.mjs). Europe/London, Sunday 18 October 2026 at 20:12,
// en_US unless a row says en_GB.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct NotificationsTests {
    private static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    private static let now = cal.make(2026, 9, 18, 20, 12)
    private static let mira = "did:plc:mira"
    private static let challenge = "at://did:plc:mira/app.ethogram.challenge/c1"
    private static let entry = "at://did:plc:alex/app.ethogram.entry/r2"
    private static let run = "at://did:plc:alex/app.ethogram.number/run"

    /// The local October day and clock, as ISO.
    private static func at(_ day: Int, _ hour: Int, _ minute: Int) -> String {
        ISOTime.string(cal.make(2026, 9, day, hour, minute))
    }

    private static func row(_ id: Int, _ type: String, _ fields: JSONObject) -> NotificationRow {
        NotificationRow(json: ["id": .int(id), "type": .string(type)].merging(fields) { $1 })
    }

    private static let rows: [NotificationRow] = [
        row(1, "challenge_invite", ["actor_did": .string(mira), "actor_handle": "mira.test", "subject_uri": .string(challenge),
                                    "record": ["name": "Autumn kilometres"], "indexed_at": .string(at(18, 9, 0))]),
        row(2, "challenge_join", ["actor_did": .string(mira), "subject_uri": .string(challenge),
                                  "subject_collection": "app.ethogram.challenge", "indexed_at": .string(at(18, 8, 30))]),
        row(3, "follow", ["actor_did": .string(mira), "actor_handle": "mira.test", "indexed_at": .string(at(17, 22, 0))]),
        row(4, "like", ["actor_did": .string(mira), "actor_handle": "mira.test", "subject_uri": .string(entry),
                        "indexed_at": .string(at(17, 21, 0))]),
        row(5, "comment", ["actor_did": .string(mira), "actor_handle": "mira.test", "subject_uri": .string(entry),
                           "subject_collection": "app.ethogram.entry", "record": ["text": "Dry at last"],
                           "created_at": .string(at(15, 10, 0))]),
        row(6, "referral", ["actor_did": "did:plc:sam", "indexed_at": .string(at(15, 9, 0))]),
        row(7, "mystery", ["actor_handle": "sam.test", "subject_uri": .string(run),
                           "subject_collection": "app.ethogram.number", "indexed_at": .string(at(12, 9, 0))]),
        row(8, "like", ["actor_handle": "sam.test", "indexed_at": .string(at(12, 8, 0))]),
        row(9, "challenge_invite", ["record": [:]]),
        row(10, "follow", ["indexed_at": .string(at(18, 7, 0))]),
    ]

    private func n(_ id: Int) -> NotificationRow { Self.rows[id - 1] }
    private func row(_ json: JSONObject) -> NotificationRow { NotificationRow(json: json) }

    // MARK: Words

    @Test func sentences() {
        #expect(Notifications.text(n(1)) == "@mira.test invited you to “Autumn kilometres”")
        #expect(Notifications.text(n(9)) == "Someone invited you to “a challenge”")
        #expect(Notifications.text(n(2)) == "Someone joined your challenge")
        #expect(Notifications.text(n(3)) == "@mira.test followed you")
        #expect(Notifications.text(n(4)) == "@mira.test liked your entry")
        #expect(Notifications.text(n(5)) == "@mira.test replied: Dry at last")
        #expect(Notifications.text(n(7)) == "@sam.test sent you a notification")
        #expect(Notifications.text(nil) == "Someone sent you a notification")
        #expect(Notifications.text(row(["type": "comment"])) == "Someone replied: ")
        #expect(Notifications.text(row(["type": "referral", "actor_handle": "a"])) == "@a joined through your invite")
        #expect(Notifications.typeWord["like"] == "Like")
        #expect(Notifications.typeWord["comment"] == "Reply")
        #expect(Notifications.typeWord.count == 9)
    }

    /// The rows the app makes about a group: the group is the actor, and the
    /// row says its name.
    @Test func groupRows() throws {
        let group = "did:plc:crew", name: JSONObject = ["group_name": "Thursday crew"]
        func about(_ type: String, _ fields: JSONObject = [:]) -> NotificationRow {
            row(["type": .string(type), "actor_did": .string(group)].merging(fields) { $1 })
        }
        #expect(Notifications.text(about("group_invite", name)) == "Thursday crew invited you to join")
        #expect(Notifications.text(about("group_admitted")) == "You’re in the group")
        #expect(Notifications.text(about("group_requests", name.merging(["record": ["count": 3]]) { $1 }))
            == "3 people are waiting to join Thursday crew")
        #expect(Notifications.text(about("group_requests")) == "0 people are waiting to join your group")
        #expect(AtGroups.noticeTypes.sorted().map { Notifications.typeWord[$0] } == ["Group", "Invite", "Group"])

        #expect(Notifications.target(about("group_invite", ["actor_handle": "crew.groups.test"])) == .group(ref: "crew.groups.test"))
        #expect(Notifications.target(about("group_admitted", ["actor_handle": ""])) == .group(ref: group))
        #expect(Notifications.target(row(["type": "group_requests"])) == nil)

        let whole = about("group_invite", name)
        #expect(whole.groupName == "Thursday crew" && whole.json["group_name"] == "Thursday crew")
        #expect(try JSONDecoder().decode(NotificationRow.self, from: JSONEncoder().encode(whole)) == whole)
    }

    // MARK: Where a row leads

    @Test func targets() {
        #expect(Notifications.target(n(3)) == .profile(did: Self.mira, handle: "mira.test"))
        #expect(Notifications.target(n(10)) == nil)
        #expect(Notifications.target(n(1)) == .challenge(Self.challenge))
        #expect(Notifications.target(n(4)) == .activity(Self.entry))
        #expect(Notifications.target(n(7)) == .record(Self.run))
        #expect(Notifications.target(n(8)) == nil)
        #expect(Notifications.target(nil) == nil)
        #expect(Notifications.target(row(["type": "comment", "subject_uri": "at://x/app.ethogram.entry/1"]))
            == .record("at://x/app.ethogram.entry/1"))
        #expect(Notifications.target(row(["type": "comment", "subject_uri": "at://x/y/1", "subject_collection": "app.ethogram.entry"]))
            == .activity("at://x/y/1"))
        #expect(Notifications.target(row(["type": "challenge_join", "subject_uri": "u"])) == .challenge("u"))
        #expect(Notifications.target(row(["type": "referral", "actor_did": "did:s"])) == .profile(did: "did:s", handle: nil))
    }

    // MARK: When

    @Test func clocks() {
        #expect(Notifications.clock(n(1), cal: Self.cal) == "09:00")
        #expect(Notifications.clock(n(9), cal: Self.cal) == "")
        #expect(Notifications.time(row([:])) == 0)
        #expect(Notifications.time(nil) == 0)
        #expect(Notifications.time(row(["indexed_at": "garbage"])).isNaN)
        #expect(Notifications.clock(row(["indexed_at": "garbage"]), cal: Self.cal) == "")
        #expect(Notifications.time(n(5)) == JSDate.parseMs(Self.at(15, 10, 0), cal: Self.cal))
    }

    private func groups(_ rows: [NotificationRow], locale: String = "en_US") -> [NotificationDay] {
        Notifications.groupByDay(rows, now: Self.now, cal: Self.cal,
                                 words: DateWords(locale: Locale(identifier: locale), cal: Self.cal))
    }

    @Test func groupsByDay() throws {
        let days = groups(Self.rows)
        #expect(days.map(\.key) == ["2026-10-18", "2026-10-17", "2026-10-15", "2026-10-12", "unknown"])
        #expect(days.map(\.label) == ["Today", "Yesterday", "Thursday, October 15", "Monday, October 12", "Earlier"])
        // Darwin's and Linux's ICU differ over the comma.
        #expect(groups(Self.rows, locale: "en_GB")[2].label.replacing(",", with: "") == "Thursday 15 October")
        #expect(days.map(\.today) == [true, false, false, false, false])
        #expect(days[0].count == 3 && days[0].countText == "3 notifications")
        #expect(days[0].rows.map(\.n.id) == [1, 2, 10])
        #expect(days[0].rows[0].at == Self.cal.make(2026, 9, 18, 9, 0))
        #expect(days[4].countText == "1 notification" && days[4].rows[0].at == nil)
    }

    @Test func rowsWithNoTimeComeLast() {
        let days = groups([
            row(["indexed_at": .string(Self.at(18, 9, 0))]), row(["indexed_at": .string(Self.at(16, 9, 0))]), row([:]),
            row(["created_at": "nope"]), row(["indexed_at": .string(Self.at(17, 23, 30))]),
        ])
        #expect(days.map(\.key) == ["2026-10-18", "2026-10-17", "2026-10-16", "unknown"])
        #expect(days.map(\.label) == ["Today", "Yesterday", "Friday, October 16", "Earlier"])
        #expect(days.map(\.count) == [1, 1, 1, 2])
        #expect(groups([]).isEmpty)
    }

    // MARK: Rows

    @Test func rowsAreReadLeniently() throws {
        let json = Data(#"{"id":7,"type":"like","actor_did":"did:a","actor_handle":null,"subject_uri":5,"record":"x","extra":true}"#.utf8)
        let row = try JSONDecoder().decode(NotificationRow.self, from: json)
        #expect(row == NotificationRow(id: 7, type: "like", actorDid: "did:a"))
        let coded = try JSONDecoder().decode(NotificationRow.self, from: JSONEncoder().encode(n(5)))
        #expect(coded == n(5))
    }
}
