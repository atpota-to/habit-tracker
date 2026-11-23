import Foundation
import Testing
import TrackerKit

/// `Model/Spaces.swift` (01 §3.15, §4.10) against `constants/spaces.js`
/// itself (`js-model-spaces.json`), against the two space declarations in
/// `lexicons/` read where they are (00 C-51), and 01 §6.9's vectors.
@Suite struct SpacesTests {
    // MARK: The fixture

    struct Fixture: Decodable {
        var types: [String: String]
        var personalSkey: String
        var collections: [String: [String]]
        var policy: [String: JSONObject]
        var appAccess: [String: JSONObject]
        var destination: [String: String]
        var copy: [String: String]
        var managingApp: [ManagingApp]
        var allowList: [AllowList]
        var policyLabels: [PolicyLabel]
        var accepts: [Accept]

        struct ManagingApp: Decodable {
            var app: String
            var policy: JSONObject
        }

        struct AllowList: Decodable {
            var allowed: JSONValue
            var access: JSONObject
        }

        /// `policyLabel(policy)`. No `policy` is `undefined` or `null`.
        /// `throws` where the JS throws, and then there is no `label`.
        struct PolicyLabel: Decodable {
            var policy: JSONValue?
            var label: String?
            var `throws`: Bool?
        }

        /// `spaceAcceptsCollection(type, collection)` as `ok`. No `type` is
        /// `undefined` or `null`. `throws` where the JS throws.
        struct Accept: Decodable {
            var type: String?
            var collection: String
            var ok: Bool?
            var `throws`: Bool?
        }

        static func load() throws -> Fixture {
            try JSCoreFixture.load("js-model-spaces")
        }
    }

    /// `SPACE_COPY`'s keys and this app's constants for them.
    private static let copy: [String: String] = [
        "publicLabel": SpaceCopy.publicLabel,
        "publicSub": SpaceCopy.publicSub,
        "personalLabel": SpaceCopy.personalLabel,
        "personalSub": SpaceCopy.personalSub,
        "groupLabel": SpaceCopy.groupLabel,
        "groupSub": SpaceCopy.groupSub,
        "notEncrypted": SpaceCopy.notEncrypted,
        "alpha": SpaceCopy.alpha,
        "unsupported": SpaceCopy.unsupported,
    ]

    // MARK: 01 §6.9

    @Test func theSpecsPolicyLabels() {
        #expect(policyLabel(SpacePolicy.public) == "Anyone")
        #expect(policyLabel(SpacePolicy.memberList) == "Members only")
        #expect(policyLabel(SpacePolicy.managingApp("did:web:x")) == "App-decided")
        #expect(policyLabel([:]) == "Unknown")
        #expect(policyLabel(nil) == "Unknown")
        #expect(policyLabel(["$type": "x#publicPolicyX"]) == "Unknown")
    }

    @Test func theSpecsAcceptedCollections() {
        let personal = SpaceType.personal.nsid
        let group = SpaceType.group.nsid
        #expect(!spaceAcceptsCollection(personal, TrackerCollection.comment.nsid))
        #expect(spaceAcceptsCollection(group, TrackerCollection.comment.nsid))
        #expect(spaceAcceptsCollection(personal, TrackerCollection.entry.nsid))
        #expect(!spaceAcceptsCollection("nope", TrackerCollection.entry.nsid))
        #expect(!spaceAcceptsCollection(personal, TrackerCollection.timer.nsid))
    }

    /// The not-encrypted sentence, D-8's words (00 I-1): 143 UTF-16 units,
    /// 145 UTF-8 bytes, one U+2019 and no em dash.
    @Test func theSpecsNotEncryptedSentence() {
        let sentence = SpaceCopy.notEncrypted
        #expect(
            sentence
                == "A space limits who can ask for the data. It isn\u{2019}t encrypted: the server that hosts your account, and any app you sign in to, can still read it."
        )
        #expect(sentence.utf16.count == 143)
        #expect(sentence.utf8.count == 145)
        #expect(sentence.unicodeScalars.filter { $0 == "\u{2019}" }.count == 1)
        #expect(!sentence.unicodeScalars.contains("\u{2014}"))
        // Every other character is ASCII: the apostrophe is not a straight one.
        #expect(sentence.unicodeScalars.filter { $0.value > 0x7F }.count == 1)
        #expect(!sentence.contains("'"))
    }

    /// `SpaceType`'s collections, key rule and name are the declarations'
    /// own, byte for byte and in their order.
    @Test(.lexicons) func theTypesAreTheirDeclarations() throws {
        let lexicons = try LexiconFiles.all()
        let spaces = lexicons.filter { $0.mainType == "space" }
        #expect(spaces.map(\.id).sorted() == SpaceType.allCases.map(\.nsid).sorted())
        for type in SpaceType.allCases {
            let lexicon = try #require(spaces.first { $0.id == type.nsid }, "lexicons/ has no \(type.nsid).json")
            #expect(lexicon.fileName == "\(type.nsid).json")
            #expect(lexicon.key == type.keyRule, "\(type.rawValue)")
            #expect(lexicon.main["name"] == .string(type.displayName), "\(type.rawValue)")
            #expect(lexicon.main["collections"] == .array(type.collections.map { .string($0.nsid) }), "\(type.rawValue)")
            // Every collection a space takes is a record lexicon.
            for collection in type.collections {
                #expect(lexicons.contains { $0.id == collection.nsid && $0.mainType == "record" }, "\(collection.rawValue)")
            }
        }
    }

    // MARK: Against spaces.js

    /// Every constant of `spaces.js`, whole.
    @Test func theConstantsAreSpacesJS() throws {
        let web = try Fixture.load()

        // SPACE_TYPES and PERSONAL_SKEY
        #expect(web.types == Dictionary(uniqueKeysWithValues: SpaceType.allCases.map { ($0.rawValue, $0.nsid) }))
        #expect(personalSkey == web.personalSkey)
        #expect(personalSkey == singletonRkey)

        // SPACE_COLLECTIONS, by the type's NSID, in the JS's order.
        #expect(web.collections == Dictionary(uniqueKeysWithValues: SpaceType.allCases.map { ($0.nsid, $0.collections.map(\.nsid)) }))

        // POLICY and APP_ACCESS
        #expect(web.policy == ["public": SpacePolicy.public, "memberList": SpacePolicy.memberList])
        #expect(web.appAccess == ["open": AppAccess.open])
        #expect(!web.managingApp.isEmpty && !web.allowList.isEmpty)
        for row in web.managingApp {
            #expect(SpacePolicy.managingApp(row.app) == row.policy, "\(row.app)")
        }
        for row in web.allowList {
            #expect(AppAccess.allowList(row.allowed) == row.access, "\(row.allowed)")
        }

        // DESTINATION is the enum.
        #expect(web.destination == Dictionary(uniqueKeysWithValues: TrackerDestination.allCases.map { ($0.rawValue, $0.rawValue) }))

        // SPACE_COPY: the same nine keys, each the same bytes.
        #expect(Set(web.copy.keys) == Set(Self.copy.keys))
        for (key, words) in Self.copy {
            let theirs = try #require(web.copy[key], "SPACE_COPY has no \(key)")
            #expect(JSText.utf8Equal(words, theirs), "SPACE_COPY.\(key): \"\(words)\", spaces.js has \"\(theirs)\"")
        }
    }

    /// `policyLabel` for whole policies, for a `$type` that ends in each
    /// name or nearly does, and for a `$type` or a policy of another kind.
    @Test func policyLabelMatchesJS() throws {
        let rows = try Fixture.load().policyLabels
        var found = Mismatches()
        var thrown = 0
        for row in rows {
            let label = row.policy.map { "\($0)" } ?? "none"
            // A policy that is not an object has no `$type`, in JS as here.
            let ours = policyLabel(row.policy?.objectValue)
            if row.throws == true {
                // The JS throws on a `$type` that is truthy and no string.
                thrown += 1
                #expect(ours == "Unknown", "\(label)")
                #expect(row.policy?.objectValue?["$type"].map { $0.stringValue == nil && jsTruthy($0) } == true, "\(label)")
            } else {
                found.checkText(ours, row.label, "policyLabel(\(label))")
            }
        }
        found.report("spaces.js#policyLabel")
        #expect(rows.count > 40 && thrown > 0)
        #expect(Set(rows.compactMap(\.label)) == ["Anyone", "Members only", "App-decided", "Unknown"])
    }

    /// `spaceAcceptsCollection` for each space type with every collection
    /// of the registry, and for strings that are neither.
    @Test func acceptedCollectionsMatchJS() throws {
        let rows = try Fixture.load().accepts
        var found = Mismatches()
        var thrown = 0
        var accepted: [String: [String]] = [:]
        for row in rows {
            let label = "(\(row.type?.debugDescription ?? "none"), \(row.collection.debugDescription))"
            let ours = spaceAcceptsCollection(row.type, row.collection)
            if row.throws == true {
                // The JS throws for a type that names something every
                // object has (`constructor`): no space type is called that.
                thrown += 1
                #expect(!ours, "\(label)")
                #expect(row.type.flatMap(SpaceType.init(nsid:)) == nil, "\(label)")
            } else if let ok = row.ok {
                found.check(ours, ok, "spaceAcceptsCollection\(label)")
                if ok, let type = row.type { accepted[type, default: []].append(row.collection) }
            } else {
                Issue.record("spaceAcceptsCollection\(label) has no answer in the fixture")
            }
        }
        found.report("spaces.js#spaceAcceptsCollection")
        #expect(rows.count > 600 && thrown > 0)
        // What the JS accepts is each type's own list, no more.
        #expect(Set(accepted.keys) == Set(SpaceType.allCases.map(\.nsid)))
        for type in SpaceType.allCases {
            #expect(Set(accepted[type.nsid] ?? []) == Set(type.collections.map(\.nsid)), "\(type.rawValue)")
        }
    }

    // MARK: The types

    @Test func aSpaceTypeByItsNSID() {
        #expect(SpaceType(nsid: "to.atpota.tracker.personal") == .personal)
        #expect(SpaceType(nsid: "to.atpota.tracker.group") == .group)
        #expect(SpaceType.allCases == [.personal, .group])
        for type in SpaceType.allCases {
            #expect(type.nsid == "\(trackerNS).\(type.rawValue)")
            #expect(SpaceType(nsid: type.nsid) == type)
            // A space declaration is no collection.
            #expect(TrackerCollection(nsid: type.nsid) == nil)
        }
        for nsid in [
            "", "personal", "group", "to.atpota.tracker", "to.atpota.tracker.", "to.atpota.tracker.Personal", "to.atpota.tracker.personal ",
            " to.atpota.tracker.group", "to.atpota.tracker.groups", "to.atpota.tracker.group.x", "to.atpota.tracker.number",
            "com.atproto.space.personal", "to.atpota.trackerxgroup", "to.atpota.tracker.\u{301}group", "to.atpota.tracker.personal\u{301}",
        ] {
            #expect(SpaceType(nsid: nsid) == nil, "\(nsid.debugDescription)")
        }
    }

    /// 01 §2.9: what each type takes, and what neither does.
    @Test func whatASpaceTakes() {
        let trackers = Substrate.order.map(\.collection)
        #expect(SpaceType.personal.collections == trackers + [.entry, .folder])
        #expect(SpaceType.group.collections == [.challenge, .challengeParticipant] + trackers + [.entry, .folder, .comment])
        #expect(SpaceType.personal.keyRule == "literal:self" && SpaceType.group.keyRule == "tid")
        #expect(SpaceType.personal.displayName == "Private tracking" && SpaceType.group.displayName == "Tracker group")
        // A group takes everything a personal space does.
        #expect(Set(SpaceType.personal.collections).isSubset(of: SpaceType.group.collections))
        // No singleton, like, follow, block, board or check-in goes into a
        // space: those are public records.
        for type in SpaceType.allCases {
            #expect(Set(type.collections).count == type.collections.count)
            for collection in type.collections {
                #expect(!collection.isSingleton, "\(collection.rawValue)")
                #expect(spaceAcceptsCollection(type.nsid, collection.nsid))
            }
            for collection: TrackerCollection in [.like, .follow, .block, .dashboard, .dashboardWidget, .checkin, .checkins, .timer] {
                #expect(!spaceAcceptsCollection(type.nsid, collection.nsid), "\(type.rawValue) \(collection.rawValue)")
            }
        }
        #expect(!spaceAcceptsCollection(nil, TrackerCollection.entry.nsid))
        // By the NSID, not the short name.
        #expect(!spaceAcceptsCollection("personal", TrackerCollection.entry.nsid))
        #expect(!spaceAcceptsCollection(SpaceType.personal.nsid, "entry"))
    }

    /// 01 §3.15: the policy objects, as `com.atproto.simplespace` names
    /// them.
    @Test func thePolicyObjects() {
        #expect(SpacePolicy.public == ["$type": "com.atproto.simplespace.defs#publicPolicy"])
        #expect(SpacePolicy.memberList == ["$type": "com.atproto.simplespace.defs#memberListPolicy"])
        #expect(SpacePolicy.managingApp("did:web:x") == ["$type": "com.atproto.simplespace.defs#managingAppPolicy", "managingApp": "did:web:x"])
        #expect(AppAccess.open == ["$type": "com.atproto.simplespace.defs#open"])
        #expect(AppAccess.allowList(["did:web:x"]) == ["$type": "com.atproto.simplespace.defs#allowList", "allowed": ["did:web:x"]])
        // An app-access object is no policy.
        #expect(policyLabel(AppAccess.open) == "Unknown")
    }

    /// The honesty rule (CLAUDE.md, docs/SPACES.md): a space is never
    /// called encrypted. The one sentence that uses the word says it is
    /// not.
    @Test func noCopyClaimsEncryption() {
        for (key, words) in Self.copy where key != "notEncrypted" {
            #expect(!words.lowercased().contains("encrypt"), "\(key)")
        }
        #expect(SpaceCopy.notEncrypted.contains("isn\u{2019}t encrypted"))
        // `unsupported` has the other curly apostrophe.
        #expect(SpaceCopy.unsupported.unicodeScalars.filter { $0 == "\u{2019}" }.count == 1)
        #expect(Self.copy.values.allSatisfy { !$0.unicodeScalars.contains("\u{2014}") })
    }
}
