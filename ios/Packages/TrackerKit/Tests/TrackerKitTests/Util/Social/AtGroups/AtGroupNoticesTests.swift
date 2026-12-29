// What Notifications lists for groups, and Find a group: checks 23 and 24 of
// `scripts/check-atgroups.mjs`, and what node prints for the odd ones.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AtGroupNoticesTests {
    private typealias B = AtGroupsBench

    @Test func rows() {
        let groups = [
            B.G: AtGroupNoticeSource(handle: "crew.groups.test", profile: AtGroupProfile(about: .init(displayName: "Crew")), requests: [
                AtGroupRequest(member: B.MIRA, createdAt: "2026-10-17T09:00:00Z"), AtGroupRequest(member: B.JONAS, createdAt: "2026-10-18T09:00:00Z"),
            ]),
            "did:plc:walk": AtGroupNoticeSource(handle: "walk.groups.test"),
        ]
        let rows = AtGroups.notificationRows(
            invites: [AtGroupInvite(group: "did:plc:walk", message: "Come along", createdAt: "2026-10-16T12:00:00Z")],
            events: [AtGroupEvent(group: B.G, at: "2026-10-15T08:00:00Z")], groups: groups, mine: [B.G])
        #expect(rows == [
            ["type": "group_requests", "key": "group_requests:did:plc:crew:2:2026-10-18T09:00:00Z", "actor_did": "did:plc:crew",
             "actor_handle": "crew.groups.test", "group_name": "Crew", "created_at": "2026-10-18T09:00:00Z", "record": ["count": 2]],
            ["type": "group_invite", "key": "group_invite:did:plc:walk:2026-10-16T12:00:00Z", "actor_did": "did:plc:walk",
             "actor_handle": "walk.groups.test", "group_name": "@walk.groups.test", "created_at": "2026-10-16T12:00:00Z",
             "record": ["message": "Come along"]],
            ["type": "group_admitted", "key": "group_admitted:did:plc:crew:2026-10-15T08:00:00Z", "actor_did": "did:plc:crew",
             "actor_handle": "crew.groups.test", "group_name": "Crew", "created_at": "2026-10-15T08:00:00Z"],
        ])
        #expect(AtGroups.notificationRows(invites: [], events: [], groups: [B.G: AtGroupNoticeSource(requests: [])], mine: [B.G]) == [],
                "nobody waiting: no row")
        #expect(rows.allSatisfy { AtGroups.noticeTypes.contains($0["type"]?.stringValue ?? "") })
        let row = NotificationRow(json: rows[1])
        #expect(row.actorDid == "did:plc:walk" && row.createdAt == "2026-10-16T12:00:00Z", "the AppView's own shape")
    }

    @Test func oddRows() {
        let waiting = ["2026-10-18T01:00:00+05:00", "2026-10-17T23:00:00Z", nil].enumerated().map {
            AtGroupRequest(member: "did:plc:\($0.offset)", createdAt: $0.element)
        }
        let one = AtGroups.notificationRows(invites: [], events: [], groups: [B.G: AtGroupNoticeSource(requests: waiting)], mine: [B.G, "did:plc:new"])
        #expect(one.map { $0["key"] } == ["group_requests:did:plc:crew:3:2026-10-18T01:00:00+05:00"], "the newest as text, as the web sorts it")
        #expect(one.first?["group_name"] == "A group" && one.first?["actor_handle"] == nil)
        let undated = AtGroups.notificationRows(
            invites: [AtGroupInvite(group: "did:plc:x"), AtGroupInvite(group: "did:plc:y", createdAt: "junk"),
                      AtGroupInvite(group: "did:plc:z", createdAt: "2026-01-01T00:00:00Z"), AtGroupInvite(group: "")],
            events: [AtGroupEvent(type: "other", group: B.G, at: "2026-01-01T00:00:00Z"), AtGroupEvent(group: B.G, at: "")], groups: [:], mine: [])
        #expect(undated.map { $0["key"] } == ["group_invite:did:plc:z:2026-01-01T00:00:00Z", "group_invite:did:plc:x:",
                                              "group_invite:did:plc:y:junk", "group_admitted:did:plc:crew:"])
        #expect(undated.last?["created_at"] == nil)
    }

    @Test func words() {
        #expect(AtGroups.waitingWords(1) == "One person is waiting" && AtGroups.waitingWords(3) == "3 people are waiting")
        #expect(AtGroups.waitingWords(nil) == "0 people are waiting")
        #expect(AtGroups.noticeText(type: "group_invite", name: "Crew") == "Crew invited you to join")
        #expect(AtGroups.noticeText(type: "group_invite", name: nil) == "A group invited you to join")
        #expect(AtGroups.noticeText(type: "group_admitted", name: "Crew") == "You’re in Crew")
        #expect(AtGroups.noticeText(type: "group_admitted", name: "") == "You’re in the group")
        #expect(AtGroups.noticeText(type: "group_requests", name: "Crew", count: 1) == "One person is waiting to join Crew")
        #expect(AtGroups.noticeText(type: "group_requests", name: nil, count: 4) == "4 people are waiting to join your group")
        #expect(AtGroups.noticeText(type: "follow", name: "Crew") == nil && AtGroups.noticeText(type: nil, name: nil) == nil)
    }

    @Test func requests() {
        let raw: JSONValue = ["member": "did:plc:mira", "createdAt": "2026-10-17T09:00:00Z", "message": "Hello", "cid": "bafy"]
        #expect(AtGroupRequest(json: raw) == AtGroupRequest(member: B.MIRA, createdAt: "2026-10-17T09:00:00Z", message: "Hello",
                                                            raw: raw.objectValue ?? [:]))
        #expect(AtGroupRequest(json: ["createdAt": "x"]) == nil && AtGroupRequest(json: nil) == nil)
    }

    private func source(_ name: String, _ policy: String?, _ description: String = "", handle: String? = nil) -> AtGroupFindSource {
        AtGroupFindSource(handle: handle, profile: AtGroupProfile(about: .init(displayName: name, description: description),
                                                                  config: policy.map { .init(joinPolicy: $0) }), isReadable: true)
    }

    @Test func find() throws {
        let long = "Cold water at 7, coffee at 8. Any pace, any stroke, all year round at the lido on the common by the bandstand."
        let groups = [
            "did:plc:swim": source("Swimmers", "open", long, handle: "swim.groups.test"), "did:plc:closed": AtGroupFindSource(),
            B.G: source("Crew", "approval"), "did:plc:walk": source("Walkers", "open"), "did:plc:bad": source("Spam", "open"),
            "did:plc:loading": AtGroupFindSource(profile: AtGroupProfile(about: .init(displayName: "Loading"))),
            "did:plc:blank": source(" ", "open"),
        ]
        let rows = AtGroups.findRows(
            list: ["did:plc:swim", "did:plc:closed", B.G, "did:plc:walk", "did:plc:bad", "did:plc:loading", "did:plc:blank", "did:plc:unread"],
            groups: groups, mine: [B.G], invites: ["did:plc:walk"], blocked: ["did:plc:bad"])
        #expect(rows == [AtGroupFindRow(did: "did:plc:swim", handle: "swim.groups.test", name: "Swimmers",
                                        line: "Open to join · Cold water at 7, coffee at 8. Any pace, any stroke, all year round at the lido on the…")])
    }

    private func line(_ description: String, _ policy: String? = "open") -> String? {
        AtGroups.findRows(list: ["did:plc:x"], groups: ["did:plc:x": source(" X ", policy, description)], mine: [], invites: [], blocked: []).first?.line
    }

    /// Node's cuts: the last word goes even when it was whole, and what is left
    /// loses its last punctuation, not the space before that.
    @Test func cuts() {
        func y(_ n: Int, _ c: Character = "y") -> String { String(repeating: c, count: n) }
        #expect(line("short") == "Open to join · short" && line("a  b\n c") == "Open to join · a b c")
        #expect(line("short", nil) == "short" && line("", "lottery") == "" && line("") == "Open to join")
        #expect(line(y(90)) == "Open to join · \(y(90))" && line(y(95)) == "Open to join · \(y(90))…")
        #expect(line(y(90) + " tail end") == "Open to join · \(y(90))…" && line(y(89) + " tail end") == "Open to join · \(y(89))…")
        #expect(line(String(repeating: "word ", count: 17) + "end. next more words here")
            == "Open to join · \(String(repeating: "word ", count: 17))end…")
        #expect(line(y(84) + " - bar and more") == "Open to join · \(y(84)) …")
        #expect(line(y(80) + ", then - bar and more") == "Open to join · \(y(80)), then …")
        #expect(line(y(70) + " ends;: ·- " + y(40, "z")) == "Open to join · \(y(70)) ends;: …")
        #expect(line(y(50, "😀")) == "Open to join · \(y(45, "😀"))…")
    }
}
