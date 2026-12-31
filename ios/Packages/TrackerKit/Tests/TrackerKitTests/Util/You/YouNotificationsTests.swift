// A notification on its page: `src/utils/youNotifications.js`
// (docs/ios/port/05-utils-trackers.md §5.14; `scripts/check-you.mjs`,
// `scripts/check-friends.mjs`).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct YouNotificationsTests {
    static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let at = ISOTime.string(cal.make(2026, 9, 18, 18, 50))
    static func n(_ type: String?, handle: String? = nil, record: JSONObject? = nil) -> NotificationRow {
        NotificationRow(type: type, actorHandle: handle, record: record, indexedAt: at)
    }
    static let reply = n("comment", handle: "sam.bsky.social", record: ["text": "  Nice hill repeats,\n how long was the climb?  "])

    @Test func aReply() {
        #expect(YouNotifications.title(Self.reply) == "@sam.bsky.social replied")
        #expect(YouNotifications.quote(Self.reply) == "Nice hill repeats, how long was the climb?")
        #expect(YouNotifications.meta(Self.reply, isNew: true, cal: Self.cal) == "New · 18:50")
        #expect(YouNotifications.meta(Self.reply, isNew: false, cal: Self.cal) == "18:50")
        #expect(YouNotifications.meta(NotificationRow(type: "like"), isNew: true, cal: Self.cal) == "New")
        #expect(YouNotifications.meta(NotificationRow(type: "like"), isNew: false, cal: Self.cal) == "")
        #expect(YouNotifications.title(Self.reply, name: " Mira Okafor ") == "Mira Okafor replied")
        #expect(YouNotifications.title(Self.n("comment", handle: "miraokafor.bsky.social")) == "@miraokafor.bsky.social replied")
    }

    @Test func theOtherTitles() {
        let invite = Self.n("challenge_invite", handle: "mira", record: ["name": "Autumn kilometres"])
        #expect(YouNotifications.title(invite) == "@mira invited you to “Autumn kilometres”")
        #expect(YouNotifications.title(Self.n("challenge_invite", record: ["name": "Sunday long runs"]), name: "Jonas Berg")
            == "Jonas Berg invited you to “Sunday long runs”")
        #expect(YouNotifications.title(Self.n("challenge_invite")) == "Someone invited you to “a challenge”")
        #expect(YouNotifications.title(Self.n("follow")) == "Someone followed you" && YouNotifications.title(Self.n("follow"), name: "") == "Someone followed you")
        #expect(YouNotifications.title(Self.n("challenge_join")) == "Someone joined your challenge")
        #expect(YouNotifications.title(Self.n("like")) == "Someone liked your entry")
        #expect(YouNotifications.title(Self.n("referral")) == "Someone joined through your invite")
        #expect(YouNotifications.title(Self.n("new")) == "Someone sent you a notification" && YouNotifications.title(nil) == "Someone sent you a notification")
        #expect(YouNotifications.quote(Self.n("like", record: ["text": "Nice"])) == "" && YouNotifications.quote(Self.n("comment")) == "")
    }

    /// The app's own rows about a group, which name it and never a person.
    @Test func aboutAGroup() {
        func n(_ type: String, _ record: JSONObject? = nil) -> NotificationRow {
            NotificationRow(type: type, actorDid: "did:plc:crew", actorHandle: "crew.test", groupName: "The Crew", record: record, indexedAt: Self.at)
        }
        #expect(YouNotifications.title(n("group_invite")) == "The Crew invited you to join")
        #expect(YouNotifications.title(n("group_invite"), name: "Mira") == "The Crew invited you to join")
        #expect(YouNotifications.title(n("group_admitted")) == "You’re in The Crew")
        #expect(YouNotifications.title(n("group_requests", ["count": 2])) == "2 people are waiting to join The Crew")
        #expect(YouNotifications.quote(n("group_invite", ["message": " Come\n and run "])) == "Come and run")
        #expect(YouNotifications.quote(n("group_invite")).isEmpty && YouNotifications.quote(n("group_requests", ["message": "No"])).isEmpty)
    }

    @Test func initials() {
        #expect(YouNotifications.actorInitials(Self.n(nil, handle: "sam.bsky.social")) == "SA")
        #expect(YouNotifications.actorInitials(Self.n(nil, handle: "@mira")) == "MI")
        #expect(YouNotifications.actorInitials(NotificationRow(actorDid: "did:plc:zq3abc")) == "ZQ")
        #expect(YouNotifications.actorInitials(NotificationRow()) == "?" && YouNotifications.actorInitials(NotificationRow(actorDid: "did:plc:")) == "?")
        #expect(YouNotifications.actorInitials(nil) == "?")
    }
}
