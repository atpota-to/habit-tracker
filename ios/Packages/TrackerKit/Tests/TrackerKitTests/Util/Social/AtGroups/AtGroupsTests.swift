// Where a group's spaces are, how one is named and its profile: checks 1 to 3
// of `scripts/check-atgroups.mjs`, and what node prints for the odd ones.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AtGroupsTests {
    private typealias B = AtGroupsBench

    @Test func addresses() {
        #expect(AtGroups.metaSpace(of: B.G) == "at:space/did:plc:crew/org.atgrp.meta/self")
        #expect(AtGroups.membersSpace(of: B.G) == B.MEMBERS)
        #expect(AtGroups.inbox(of: B.ME) == "at:space/did:plc:me/org.atgrp.inbox/self")
        #expect(AtGroups.metaSpace(of: "crew.groups.test") == nil, "a handle is no space authority")
        #expect(AtGroups.inbox(of: nil) == nil)
        #expect(AtGroups.groupDid(ofSpace: "\(B.MEMBERS)/\(B.ME)/\(AtGrp.confirmation)/self") == B.G)
        #expect(AtGroups.groupDid(ofSpace: "at:space/did:plc:crew/x.y/z") == B.G)
        #expect(AtGroups.groupDid(ofSpace: "at://did:plc:crew/x.y/z") == nil)
        #expect(AtGroups.groupDid(ofSpace: nil) == nil)
    }

    @Test func refs() {
        #expect(AtGroups.isRef(B.G) && AtGroups.isRef("@crew.groups.test"))
        #expect(!AtGroups.isRef("crew") && !AtGroups.isRef("") && !AtGroups.isRef(nil))
        #expect(AtGroups.cleanRef("  @Crew.Groups.Test ") == "crew.groups.test")
        #expect(AtGroups.cleanRef("https://app.test/friends/groups?group=did%3Aplc%3Acrew") == B.G)
        #expect(AtGroups.cleanRef(nil) == "")
    }

    @Test(arguments: [
        ("did:web:example.com", true), ("did:web:localhost%3A8080", true), ("did:PLC:x", false), ("did:plc:", false),
        ("did:plc:a/b", false), ("did:p1c:x", false), ("crew.test", true), ("crew.1test", false), ("-crew.test", false),
        ("crew-.test", false), ("crew..test", false), ("a.b", true), ("crew.test.", false), (" @crew.test ", true),
        ("crew_x.test", false), (String(repeating: "x", count: 64) + ".test", false),
        (String(repeating: "x", count: 63) + ".test", true),
    ]) func names(_ ref: String, _ ok: Bool) {
        #expect(AtGroups.isRef(ref) == ok)
    }

    /// Node's answers, `group` read only as the query's first parameter.
    @Test(arguments: [
        ("https://a.test/friends/groups?group=crew.test&x=1", "crew.test"),
        ("https://a.test/friends/groups?kind=x&group=crew.test", "https://a.test/friends/groups?kind=x&group=crew.test"),
        ("https://a.test/?a&group=crew.test", "https://a.test/?a&group=crew.test"),
        ("https://a.test/&group=crew.test", "crew.test"),
        ("https://a.test/&group=a.b?group=c.d", "c.d"),
        ("http://a.test/?group=Crew%2ETest#x", "crew.test"),
        ("https://a.test/?group=", "https://a.test/?group="),
        ("https://a.test/?group=%40crew.test", "@crew.test"),
        ("HTTPS://a.test/?group=crew.test", "https://a.test/?group=crew.test"),
        ("https://a.test/?x=?group=crew.test", "https://a.test/?x=?group=crew.test"),
        ("https://a.test/#?group=c.d", "https://a.test/#?group=c.d"),
        ("https://a.test/?group=c.d\nmore", "c.d\nmore"),
        ("https://a.test/?group=c.d&x\nmore", "https://a.test/?group=c.d&x\nmore"),
        ("https://a.test/?group=a+b", "a+b"),
        ("@@crew.test", "@crew.test"),
        // The web throws here: an address typed wrong is no reason to.
        ("https://a.test/?group=%E0%A4%A", "https://a.test/?group=%e0%a4%a"),
    ]) func pasted(_ typed: String, _ clean: String) {
        #expect(AtGroups.cleanRef(typed) == clean)
    }

    @Test func profile() {
        let p = AtGroups.profile(of: [
            B.rec(B.G, AtGrp.about, "self", ["displayName": " Morning Run Crew ", "description": "Early miles.",
                                             "website": "javascript:alert(1)"], space: B.META),
            B.rec(B.G, AtGrp.config, "self", ["joinPolicy": "approval"], space: B.META),
            B.rec(B.MIRA, AtGrp.about, "self", ["displayName": "Not the group"], space: B.META),
        ], group: B.G)
        #expect(p.about?.displayName == "Morning Run Crew")
        #expect(p.about?.website == "", "only an http(s) website")
        #expect(p.config?.joinPolicy == "approval" && p.joinPolicy == .approval)
        #expect(AtGroups.name(p, handle: "crew.groups.test") == "Morning Run Crew")
        #expect(AtGroups.name(AtGroupProfile(), handle: "crew.groups.test") == "@crew.groups.test")
        #expect(AtGroups.name(nil, handle: nil) == "A group")
    }

    private func read(_ about: JSONValue?, _ config: JSONValue? = nil) -> AtGroupProfile {
        AtGroups.profile(of: [B.rec(B.G, AtGrp.about, "self", about), B.rec(B.G, AtGrp.config, "self", config)], group: B.G)
    }

    @Test func oddProfiles() {
        #expect(AtGroups.profile(of: [], group: B.G) == AtGroupProfile(), "it hasn't written either")
        #expect(read([:]) == AtGroupProfile(about: .init()))
        let p = read(["displayName": 12, "description": false, "website": " https://x", "avatar": ["ref": ["$link": "bafy"]]], [:])
        #expect(p.about?.displayName == "12" && p.about?.description == "" && p.about?.website == "")
        #expect(p.avatarCid == "bafy")
        #expect(p.config == .init(joinPolicy: nil) && p.joinPolicy == nil)
        #expect(read(["website": "HTTPS://X.test"]).about?.website == "HTTPS://X.test")
        #expect(read(["website": "ftp://x"]).about?.website == "")
        let later = read([:], ["joinPolicy": "lottery"])
        #expect(later.config?.joinPolicy == "lottery" && later.joinPolicy == nil, "a policy from later is kept as text")
        #expect(AtGroupProfile.cid(of: ["ref": "bafy"]) == "bafy")
        #expect(AtGroupProfile.cid(of: ["ref": ["$link": ""]]) == nil)
        #expect(AtGroupProfile.cid(of: nil) == nil)
    }

    /// What this device keeps is the web's own shape, and reads back whole.
    @Test func kept() throws {
        let p = AtGroupProfile(about: .init(displayName: "Crew", description: "Early miles.", website: "https://crew.test",
                                            avatar: ["ref": ["$link": "bafy"]]), config: .init(joinPolicy: "open"))
        #expect(p.kept.json == ["about": ["displayName": "Crew", "description": "Early miles.", "website": "https://crew.test",
                                          "avatar": ["ref": ["$link": "bafy"]]], "config": ["joinPolicy": "open"]])
        #expect(AtGroupProfile(kept: p.kept.json) == p)
        #expect(AtGroupProfile().kept.json == ["about": .null, "config": .null])
        #expect(AtGroupProfile(kept: AtGroupProfile().kept.json) == AtGroupProfile())
        let bare = AtGroupProfile(about: .init(displayName: "Crew"), config: .init())
        #expect(bare.kept.json == ["about": ["displayName": "Crew", "description": "", "website": "", "avatar": .null],
                                   "config": ["joinPolicy": .null]])
        #expect(try JSONDecoder().decode(AtGroupProfile.self, from: JSONEncoder().encode(p)) == p)
        for damaged: JSONValue? in [nil, .null, "x", []] { #expect(AtGroupProfile(kept: damaged) == nil) }
    }

    @Test func names() {
        #expect(AtGrp.trackerSpaceType == "app.ethogram.group")
        #expect(AtGrp.isRoleId("pace-setter") && AtGrp.isRoleId("---"))
        #expect(!AtGrp.isRoleId("ab") && !AtGrp.isRoleId("Pacer") && !AtGrp.isRoleId("lane 1") && !AtGrp.isRoleId("lane1"))
        #expect(AtGrp.isRoleId(String(repeating: "a", count: 64)) && !AtGrp.isRoleId(String(repeating: "a", count: 65)))
        #expect(AtGrp.isAddress("a") && !AtGrp.isAddress("ab") && AtGrp.isAddress("a-1") && !AtGrp.isAddress("a-"))
    }
}
