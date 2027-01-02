// How someone stands with a group, and the invites in their inbox: checks 10
// and 11 of `scripts/check-atgroups.mjs`, and what node prints for the odd ones.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AtGroupJoiningTests {
    private typealias B = AtGroupsBench

    @Test func states() {
        #expect(AtGroupJoinState(member: true, isConfirmed: true) == .member)
        #expect(AtGroupJoinState(member: true, isConfirmed: false) == .confirm)
        #expect(AtGroupJoinState(member: true) == .member, "not known is never told as not confirmed")
        #expect(AtGroupJoinState(member: true, isConfirmed: false, pending: true, invited: true, joinPolicy: "open") == .confirm)
        #expect(AtGroupJoinState(pending: true, invited: true, joinPolicy: "open") == .pending)
        #expect(AtGroupJoinState(invited: true, joinPolicy: "invite") == .invited, "an invite admits under any policy")
        #expect(["open", "approval", "invite", nil, "lottery"].map { AtGroupJoinState(joinPolicy: $0) }
            == [.open, .approval, .closed, .unknown, .unknown])
        #expect(AtGroupJoinState.closed.action == nil, "invite only: nothing to press")
        #expect(AtGroupJoinState.approval.action == "Ask to join" && AtGroupJoinState.open.action == "Join")
        #expect(AtGroupJoinOutcome(["status": "admitted", "membership": [:]]) == .admitted)
        #expect(AtGroupJoinOutcome(["status": "pending"]) == .pending)
        #expect(AtGroupJoinOutcome(nil) == .unknown && AtGroupJoinOutcome(["status": "later"]) == .unknown)
    }

    @Test(arguments: [
        (.member, nil, ""),
        (.confirm, "Confirm", "The group let you in. Confirm, and you show in its member list."),
        (.pending, "Withdraw the request", "You asked to join. An admin lets you in."),
        (.invited, "Join", "The group invited you."), (.open, "Join", ""), (.approval, "Ask to join", "An admin lets people in."),
        (.closed, nil, "Only people it invites can join."), (.unknown, "Ask to join", ""),
    ] as [(AtGroupJoinState, String?, String)]) func words(_ state: AtGroupJoinState, _ action: String?, _ line: String) {
        #expect(state.action == action && state.line == line)
    }

    private static let now = B.at("2026-12-01T00:00:00Z")

    @Test func invites() {
        let list = AtGroups.invites(from: [
            B.rec(B.G, AtGrp.invite, "a", ["createdAt": "2026-11-01T00:00:00Z", "message": "Run with us"], space: B.INBOX),
            B.rec(B.G, AtGrp.invite, "b", ["createdAt": "2026-11-20T00:00:00Z", "message": " Sunday? "], space: B.INBOX),
            B.rec("did:plc:old", AtGrp.invite, "c", ["createdAt": "2026-10-01T00:00:00Z", "expiresAt": "2026-11-01T00:00:00Z"], space: B.INBOX),
            B.rec("did:plc:other", "app.ethogram.entry", "d", [:], space: B.INBOX),
        ], now: Self.now)
        #expect(list == [AtGroupInvite(group: B.G, uri: "\(B.INBOX)/\(B.G)/\(AtGrp.invite)/b", message: "Sunday?",
                                       createdAt: "2026-11-20T00:00:00Z")])
    }

    /// The rkeys of those kept, in order.
    private func kept(_ records: [(String, String, JSONValue)]) -> [String] {
        AtGroups.invites(from: records.map { B.rec($0.0, AtGrp.invite, $0.1, $0.2, space: B.INBOX) }, now: Self.now)
            .compactMap { SpaceURI.rkeyOf($0.uri) }
    }

    @Test func oddInvites() {
        #expect(kept([(B.G, "a", ["createdAt": "2026-11-01"]), (B.G, "b", ["createdAt": "2026-11-01"])]) == ["a"], "a tie keeps the first")
        #expect(kept([(B.G, "a", ["expiresAt": "2026-12-01T00:00:00Z"]), ("did:plc:z", "b", ["expiresAt": "2026-12-01T00:00:00.001Z"])])
            == ["b"], "gone at its end")
        #expect(kept([(B.G, "a", [:]), ("did:plc:x", "b", ["createdAt": "2026-01-01"]), ("did:plc:y", "c", [:]),
                      ("crew.test", "d", ["createdAt": "2027"])]) == ["b", "a", "c"], "undated last, a handle's never")
        #expect(kept([(B.G, "a", ["createdAt": "2026-11-01"]),
                      (B.G, "b", ["createdAt": "2026-11-05", "expiresAt": "2026-11-06T00:00:00Z"])]) == ["a"], "a run-out one hides none")
    }

    /// An end not in the one form a record's time may have. The web's reader
    /// takes most of them, and a year long gone is gone in any.
    @Test(arguments: [("2026-12-01 00:00:00Z", "2027-12-01 00:00:00Z"), ("Tue, 01 Dec 2026 00:00:00 GMT", "Wed, 01 Dec 2027 00:00:00 GMT"),
                      ("Dec 1, 2026", nil), ("2026-02-30T00:00:00Z", nil), ("soon", nil)] as [(String, String?)])
    func oddEnds(_ gone: String, _ toCome: String?) {
        let now = B.at("2026-12-28T10:00:00Z")
        func invites(_ end: String) -> [AtGroupInvite] {
            AtGroups.invites(from: [B.rec(B.G, AtGrp.invite, "a", ["createdAt": "2026-01-01T00:00:00Z", "expiresAt": .string(end)], space: B.INBOX)], now: now)
        }
        #expect(invites(gone).isEmpty)
        if let toCome { #expect(invites(toCome).map(\.expiresAt) == [toCome]) }
    }

    @Test func newestFirst() {
        let list = ["2026-01-01", nil, "2026-03-01"].enumerated().map { AtGroupInvite(group: "did:plc:\($0.offset)", createdAt: $0.element) }
        #expect(AtGroups.newestFirst(list).map(\.createdAt) == ["2026-03-01", "2026-01-01", nil])
    }
}
