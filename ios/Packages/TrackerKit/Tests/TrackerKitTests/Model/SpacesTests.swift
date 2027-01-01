// src/constants/spaces.js (docs/ios/port/01-model.md §3.15, §4.10; vectors
// §6.9). The expected values were printed by Node 22 at web HEAD, the
// collection lists from `SPACE_COLLECTIONS` and the two space lexicons'
// `collections` (equal).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct SpacesTests {
    @Test func spaceTypes() {
        #expect(SpaceType.personal.nsid == "app.ethogram.personal")
        #expect(SpaceType.group.nsid == "app.ethogram.group")
        #expect(SpaceType(nsid: "app.ethogram.personal") == .personal)
        #expect(SpaceType(nsid: "app.ethogram.group") == .group)
        #expect(SpaceType(nsid: "personal") == nil)
        #expect(SpaceType(nsid: "app.ethogram.number") == nil)
        #expect(SpaceType.personal.keyRule == "literal:self")
        #expect(SpaceType.group.keyRule == "tid")
        #expect(SpaceType.personal.displayName == "Private tracking")
        #expect(SpaceType.group.displayName == "Tracker group")
        #expect(personalSkey == "self")
    }

    @Test func collectionsEqualTheLexicons() {
        #expect(SpaceType.personal.collections.count == 16)
        #expect(SpaceType.group.collections.count == 11)
        #expect(SpaceType.personal.collections.map(\.nsid) == [
            "app.ethogram.number", "app.ethogram.time", "app.ethogram.list",
            "app.ethogram.dataset", "app.ethogram.game", "app.ethogram.project",
            "app.ethogram.entry", "app.ethogram.folder", "app.ethogram.entryPart",
            "app.ethogram.folderPart", "app.ethogram.checkins", "app.ethogram.checkin",
            "app.ethogram.timer", "app.ethogram.dashboard", "app.ethogram.dashboard.widget",
            "app.ethogram.privateSettings",
        ])
        #expect(SpaceType.group.collections.map(\.nsid) == [
            "app.ethogram.challenge", "app.ethogram.challengeParticipant", "app.ethogram.number",
            "app.ethogram.time", "app.ethogram.list", "app.ethogram.dataset",
            "app.ethogram.game", "app.ethogram.project", "app.ethogram.entry",
            "app.ethogram.folder", "app.ethogram.comment",
        ])
    }

    @Test func spaceAcceptsCollectionNodeRows() {
        let personal = SpaceType.personal.nsid
        let group = SpaceType.group.nsid
        let c = { (name: String) in "app.ethogram.\(name)" }
        let rows: [(String?, String, Bool)] = [
            (personal, c("comment"), false), (group, c("comment"), true), (personal, c("entry"), true),
            ("nope", c("entry"), false), (personal, c("timer"), true),
            (group, c("timer"), false), (personal, c("privateSettings"), true), (group, c("checkins"), false),
            (personal, c("entryPart"), true), (personal, c("folderPart"), true),
            (group, c("entryPart"), false), (group, c("folderPart"), false),
            (personal, c("challenge"), false), ("nope", c("entryPart"), false),
            (nil, c("entry"), false), (personal, "entry", false),
        ]
        for (type, collection, want) in rows {
            #expect(spaceAcceptsCollection(type, collection) == want, "\(type ?? "nil"), \(collection)")
        }
    }

    /// `POLICY`, as Node 22 prints it.
    @Test func policies() {
        #expect(SpacePolicy.personal == ["$type": "com.atproto.personalspace.policy"])
        #expect(SpacePolicy.member() == [
            "$type": "com.atproto.memberspace.policy", "publicRead": false, "publicWrite": false, "publishPolicy": true, "publishMembers": true,
        ])
        #expect(SpacePolicy.member(publicRead: true, allowedApps: [["client": "x"]], publishMembers: false) == [
            "$type": "com.atproto.memberspace.policy", "publicRead": true, "publicWrite": false, "allowedApps": [["client": "x"]],
            "publishPolicy": true, "publishMembers": false,
        ])
        #expect(SpacePolicy.managed("did:web:x#s")
            == ["$type": "com.atproto.managedspace.policy", "managingApp": "did:web:x#s", "publishPolicy": false])
        #expect(SpacePolicy.managed("did:web:x#s", publishPolicy: true)["publishPolicy"] == true)
        #expect(SpacePublished.policy == "com.atproto.space.policy" && SpacePublished.member == "com.atproto.memberspace.member")
    }

    @Test func policyLabelNodeRows() {
        #expect(policyLabel(SpacePolicy.personal) == "Only you")
        #expect(policyLabel(SpacePolicy.member()) == "Members only")
        #expect(policyLabel(SpacePolicy.member(publicRead: true)) == "Anyone")
        #expect(policyLabel(["$type": "com.atproto.memberspace.policy", "publicRead": "yes"]) == "Anyone")
        #expect(policyLabel(SpacePolicy.managed("a")) == "App-decided")
        #expect(policyLabel(["$type": "org.atgrp.policy"]) == "By role")
        #expect(policyLabel(["$type": "org.atgrp.policy", "publicRead": true]) == "Anyone")
        #expect(policyLabel([:]) == "Unknown")
        #expect(policyLabel(nil) == "Unknown")
        // The alpha's own is no policy any more.
        #expect(policyLabel(["$type": "com.atproto.simplespace.defs#publicPolicy"]) == "Unknown")
        #expect(policyLabel(["$type": .null]) == "Unknown")
    }

    @Test func copyVerbatim() {
        let s = SpaceCopy.notEncrypted
        #expect(s == "A space limits who can ask for the data. It isn\u{2019}t encrypted: the server that hosts your account, and any app you sign in to, can still read it.")
        #expect(s.utf16.count == 143)
        #expect(s.utf8.count == 145)
        #expect(s.unicodeScalars.filter { $0 == "\u{2019}" }.count == 1)
        #expect(!s.unicodeScalars.contains("\u{2014}"))
        #expect(SpaceCopy.publicLabel == "Public network")
        #expect(SpaceCopy.publicSub == "Saved to your public repo. On the firehose, like a Bluesky post.")
        #expect(SpaceCopy.personalLabel == "Private space")
        #expect(SpaceCopy.personalSub == "Saved to a permissioned repo on your PDS. Off the firehose.")
        #expect(SpaceCopy.groupLabel == "Group space")
        #expect(SpaceCopy.groupSub == "Only members of the group can read it.")
        #expect(SpaceCopy.beta == "Spaces are new across the Atmosphere and may still change.")
        #expect(SpaceCopy.unsupported == "Your PDS doesn\u{2019}t serve spaces yet. Everything still works on the public network; this turns on by itself once your host ships support.")
    }

    @Test func destinations() throws {
        #expect(TrackerDestination.allCases.map(\.rawValue) == ["public", "personal", "group"])
        let data = try TrackerJSON.encoder.encode(TrackerDestination.personal)
        #expect(try TrackerJSON.decoder.decode(TrackerDestination.self, from: data) == .personal)
    }
}
