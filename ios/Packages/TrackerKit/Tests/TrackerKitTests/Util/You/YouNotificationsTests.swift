import Foundation
import Testing
import TrackerKit

/// `YouNotifications` against utils/youNotifications.js: 05 §5.14's
/// vectors, which are check-you's and check-friends', then every row of
/// `js-leaves-people.json`.
@Suite struct YouNotificationsTests {
    static let london = JSCoreFixture.london

    // MARK: 05 §5.14

    @Test func aReplyReadsAsTitleQuoteAndWhen() {
        // 18:50 local on 18 October 2026.
        let reply = NotificationRow(type: "comment", actorHandle: "sam.bsky.social",
                                    record: ["text": "  Nice hill repeats,\n how long was the climb?  "],
                                    indexedAt: ISOTime.string(Self.london.make(2026, 9, 18, 18, 50)))
        #expect(YouNotifications.title(reply) == "@sam.bsky.social replied")
        #expect(YouNotifications.quote(reply) == "Nice hill repeats, how long was the climb?")
        #expect(YouNotifications.meta(reply, isNew: true, cal: Self.london) == "New · 18:50")
        #expect(YouNotifications.meta(reply, isNew: false, cal: Self.london) == "18:50")
        #expect(YouNotifications.meta(NotificationRow(type: "follow"), isNew: true, cal: Self.london) == "New")
        #expect(YouNotifications.meta(nil, isNew: false, cal: Self.london) == "")
    }

    @Test func titles() {
        let invite = NotificationRow(type: "challenge_invite", actorHandle: "mira", record: ["name": "Autumn kilometres"])
        #expect(YouNotifications.title(invite) == "@mira invited you to “Autumn kilometres”")
        #expect(YouNotifications.title(NotificationRow(type: "follow")) == "Someone followed you")
        #expect(YouNotifications.title(NotificationRow(type: "follow"), name: "") == "Someone followed you")
        // A like quotes nothing.
        #expect(YouNotifications.quote(NotificationRow(type: "like", record: ["text": "x"])) == "")

        // check-friends: the display name when the screen has it, else the handle.
        let reply = NotificationRow(type: "comment", actorHandle: "miraokafor.bsky.social", record: ["text": "Dry at last"])
        #expect(YouNotifications.title(reply, name: "Mira Okafor") == "Mira Okafor replied")
        #expect(YouNotifications.title(reply) == "@miraokafor.bsky.social replied")
        let named = NotificationRow(type: "challenge_invite", actorHandle: "jonas.bsky.social", record: ["name": "Sunday long runs"])
        #expect(YouNotifications.title(named, name: "Jonas Berg") == "Jonas Berg invited you to “Sunday long runs”")
        #expect(YouNotifications.title(NotificationRow(type: "challenge_invite")) == "Someone invited you to “a challenge”")
        #expect(YouNotifications.title(NotificationRow(type: "mystery", actorHandle: "sam")) == "@sam sent you a notification")
    }

    @Test func initials() {
        #expect(YouNotifications.actorInitials(NotificationRow(actorHandle: "sam.bsky.social")) == "SA")
        #expect(YouNotifications.actorInitials(NotificationRow(actorDid: "did:plc:zq3abc")) == "ZQ")
        #expect(YouNotifications.actorInitials(NotificationRow()) == "?")
        #expect(YouNotifications.actorInitials(nil) == "?")
        // The handle's own "@" is not a letter of it.
        #expect(YouNotifications.actorInitials(NotificationRow(actorHandle: "@mira")) == "MI")
    }

    // MARK: The fixture, row by row

    @Test func everyRow() throws {
        let fixture: JSPeopleFixture = try JSLeavesFixture.load("js-leaves-people")
        let cal = try JSLeavesFixture.calendar(fixture.zone)
        var mismatches = Mismatches()
        var lone = 0
        for (index, row) in fixture.notifications.enumerated() {
            let what = "row \(index) (\(row.n.map { "\($0.row)" } ?? "nil"), name \(row.name.map { "\"\($0)\"" } ?? "none"))"
            let title = row.name.map { YouNotifications.title(row.n, name: $0) } ?? YouNotifications.title(row.n)
            mismatches.checkText(title, row.title, "notificationTitle \(what)")
            mismatches.checkText(YouNotifications.quote(row.n), row.quote, "notificationQuote \(what)")
            mismatches.checkText(YouNotifications.meta(row.n, isNew: false, cal: cal), row.meta, "notificationMeta \(what)")
            mismatches.checkText(YouNotifications.meta(row.n, isNew: true, cal: cal), row.metaNew, "notificationMeta, new, \(what)")
            mismatches.checkText(YouNotifications.actorInitials(row.n), row.initials, "actorInitials \(what)")
            if row.lone == true { lone += 1 }
        }
        mismatches.report("notificationTitle, notificationQuote, notificationMeta, actorInitials")
        // A cut inside a surrogate pair: the JS keeps half of it, the port drops it.
        #expect(lone > 0)
    }
}
