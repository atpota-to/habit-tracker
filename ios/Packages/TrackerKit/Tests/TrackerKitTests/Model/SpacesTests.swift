// src/constants/spaces.js (docs/ios/port/01-model.md §3.15, §4.10; vectors
// §6.9). The expected values were printed by Node 22 at web HEAD, the
// collection lists from `SPACE_COLLECTIONS` and the two space lexicons'
// `collections` (equal).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct SpacesTests {
    @Test func spaceTypes() {
        #expect(SpaceType.personal.nsid == "to.atpota.tracker.personal")
        #expect(SpaceType.group.nsid == "to.atpota.tracker.group")
        #expect(SpaceType(nsid: "to.atpota.tracker.personal") == .personal)
        #expect(SpaceType(nsid: "to.atpota.tracker.group") == .group)
        #expect(SpaceType(nsid: "personal") == nil)
        #expect(SpaceType(nsid: "to.atpota.tracker.number") == nil)
        #expect(SpaceType.personal.keyRule == "literal:self")
        #expect(SpaceType.group.keyRule == "tid")
        #expect(SpaceType.personal.displayName == "Private tracking")
        #expect(SpaceType.group.displayName == "Tracker group")
        #expect(personalSkey == "self")
    }

    @Test func collectionsEqualTheLexicons() {
        #expect(SpaceType.personal.collections.count == 10)
        #expect(SpaceType.group.collections.count == 11)
        #expect(SpaceType.personal.collections.map(\.nsid) == [
            "to.atpota.tracker.number", "to.atpota.tracker.time", "to.atpota.tracker.list",
            "to.atpota.tracker.dataset", "to.atpota.tracker.game", "to.atpota.tracker.project",
            "to.atpota.tracker.entry", "to.atpota.tracker.folder", "to.atpota.tracker.entryPart",
            "to.atpota.tracker.folderPart",
        ])
        #expect(SpaceType.group.collections.map(\.nsid) == [
            "to.atpota.tracker.challenge", "to.atpota.tracker.challengeParticipant", "to.atpota.tracker.number",
            "to.atpota.tracker.time", "to.atpota.tracker.list", "to.atpota.tracker.dataset",
            "to.atpota.tracker.game", "to.atpota.tracker.project", "to.atpota.tracker.entry",
            "to.atpota.tracker.folder", "to.atpota.tracker.comment",
        ])
    }

    @Test func spaceAcceptsCollectionNodeRows() {
        let personal = SpaceType.personal.nsid
        let group = SpaceType.group.nsid
        let c = { (name: String) in "to.atpota.tracker.\(name)" }
        let rows: [(String?, String, Bool)] = [
            (personal, c("comment"), false), (group, c("comment"), true), (personal, c("entry"), true),
            ("nope", c("entry"), false), (personal, c("timer"), false),
            (personal, c("entryPart"), true), (personal, c("folderPart"), true),
            (group, c("entryPart"), false), (group, c("folderPart"), false),
            (personal, c("challenge"), false), ("nope", c("entryPart"), false),
            (nil, c("entry"), false), (personal, "entry", false),
        ]
        for (type, collection, want) in rows {
            #expect(spaceAcceptsCollection(type, collection) == want, "\(type ?? "nil"), \(collection)")
        }
    }

    @Test func policies() {
        #expect(SpacePolicy.public == ["$type": "com.atproto.simplespace.defs#publicPolicy"])
        #expect(SpacePolicy.memberList == ["$type": "com.atproto.simplespace.defs#memberListPolicy"])
        #expect(SpacePolicy.managingApp("did:web:x")
            == ["$type": "com.atproto.simplespace.defs#managingAppPolicy", "managingApp": "did:web:x"])
        #expect(AppAccess.open == ["$type": "com.atproto.simplespace.defs#open"])
        #expect(AppAccess.allowList(["did:web:a"])
            == ["$type": "com.atproto.simplespace.defs#allowList", "allowed": ["did:web:a"]])
    }

    @Test func policyLabelNodeRows() {
        #expect(policyLabel(SpacePolicy.public) == "Anyone")
        #expect(policyLabel(SpacePolicy.memberList) == "Members only")
        #expect(policyLabel(SpacePolicy.managingApp("did:web:x")) == "App-decided")
        #expect(policyLabel([:]) == "Unknown")
        #expect(policyLabel(nil) == "Unknown")
        #expect(policyLabel(["$type": "x#publicPolicyX"]) == "Unknown")
        #expect(policyLabel(["$type": "#publicPolicy"]) == "Anyone")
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
        #expect(SpaceCopy.alpha == "Spaces are still alpha across the Atmosphere. Treat anything you put in one as testable, not durable.")
        #expect(SpaceCopy.unsupported == "Your PDS doesn\u{2019}t serve spaces yet. Everything still works on the public network; this turns on by itself once your host ships support.")
    }

    @Test func destinations() throws {
        #expect(TrackerDestination.allCases.map(\.rawValue) == ["public", "personal", "group"])
        let data = try TrackerJSON.encoder.encode(TrackerDestination.personal)
        #expect(try TrackerJSON.decoder.decode(TrackerDestination.self, from: data) == .personal)
    }
}
