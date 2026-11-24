import Foundation
import Testing
import TrackerKit

/// 06 §5.17's composer rows (check-sharing), then every row of
/// `js-sharing-compose.json`.
@Suite struct ShareComposeTests {
    typealias X = JSSharingFixture

    static let previewDid = "did:plc:preview7harness7fixturez"
    static let mira = "did:plc:mira7okafor7fixturez"
    static let space = "at://\(previewDid)/space/to.atpota.tracker.personal/self"
    let pulseUri = "\(space)/\(previewDid)/to.atpota.tracker.number/p1"
    let runUri = "at://\(previewDid)/to.atpota.tracker.number/run"
    let miraOk = ComposeMention(did: mira, handle: "mira.test")

    private func payload(_ message: String = "", kind: ShareKind = .log, mentions: [Mention]? = nil, link: String = "", subject: String? = nil,
                         trackerUri: String? = nil, visibility: String? = nil, omitted: [String]? = nil, omittedAll: Bool? = nil) -> SharePayload {
        SharePayload(kind: kind, message: message, mentions: mentions, link: link, ogImageUrl: "", subject: subject, trackerUri: trackerUri,
                     visibility: visibility, omitted: omitted, omittedAll: omittedAll)
    }

    private func run(_ visibility: String?, name: String? = "Run", space: String? = nil) -> TrackerRef {
        var value: JSONObject = [:]
        if let name { value["name"] = .string(name) }
        if let visibility { value["visibility"] = .string(visibility) }
        return RepoRecord(uri: runUri, rkey: "run", collection: TrackerCollection.number.nsid, space: space, value: value)
    }

    @Test func budgetAndItsWords() {
        let people = [miraOk]
        let b = ShareCompose.draftBudget("Hello", mentions: people)
        #expect(b == DraftBudget(used: 18, left: 282, max: 300, over: 0))
        #expect(ShareCompose.budgetWords(b) == "282 left")
        #expect(ShareCompose.budgetWords(b, mentions: people) == "282 left, mentions included")
        #expect(ShareCompose.budgetWords(b, mentions: [ComposeMention(did: Self.mira, handle: "")]) == "282 left")
        let long = ShareCompose.draftBudget(String(repeating: "x", count: 295), mentions: people)
        #expect(long.over == 8)
        #expect(ShareCompose.budgetWords(long) == nil)
        #expect(ShareCompose.overWords(long, mentions: people) == "Too long by 8. A Bluesky post holds 300 characters, mentions included.")
        #expect(ShareCompose.overWords(ShareCompose.draftBudget(String(repeating: "x", count: 305), mentions: []), mentions: [])
            == "Too long by 5. A Bluesky post holds 300 characters.")
        #expect(ShareCompose.overWords(b, mentions: people) == nil)
        #expect(ShareCompose.draftBudget("Hi", mentions: [ComposeMention(did: Self.mira, handle: "")]).used == 2)
    }

    @Test func whatBlocksPostInOrder() {
        let p = payload("Hi")
        #expect(ShareCompose.composeBlocker(payload: p, message: "Hi") == nil)
        #expect(ShareCompose.composeBlocker(payload: payload("Hi", subject: pulseUri), message: "Hi", online: false)?.kind == .space)
        #expect(ShareCompose.composeBlocker(payload: payload("Hi", trackerUri: pulseUri), message: "Hi")?.kind == .space)
        #expect(ShareCompose.composeBlocker(payload: p, message: "Hi", online: false, signedIn: false)?.kind == .signedOut)
        #expect(ShareCompose.composeBlocker(payload: p, message: "Hi", online: false)
            == ComposeBlocker(kind: .offline, text: "You’re offline. Posting needs a connection."))
        #expect(ShareCompose.composeBlocker(payload: p, message: "   ")?.kind == .empty)
        #expect(ShareCompose.composeBlocker(payload: p, message: " ", mentions: [miraOk]) == nil)
        #expect(ShareCompose.composeBlocker(payload: p, message: String(repeating: "x", count: 301))?.kind == .over)
        #expect(ShareCompose.composeBlocker(payload: payload(""), message: "")?.text == "Write something to post.")
        #expect(ComposeBlockerKind.signedOut.rawValue == "signed-out")
        // The space comes first even with nothing else ready: the gate the
        // intents and Foundation Models go through (06 §4, 00 C-61).
        #expect(ShareCompose.composeBlocker(payload: payload("", trackerUri: pulseUri), message: nil, online: false, signedIn: false)?.kind == .space)
    }

    @Test func aMentionSaysWhoFoundOrNot() {
        #expect(ShareCompose.mentionWords(ComposeMention(did: Self.mira, handle: "mira.test", status: .ok)) == ("@mira.test", "Remove @mira.test"))
        #expect(ShareCompose.mentionWords(ComposeMention(did: "did:plc:nobody7fixturez1", status: .missing))
            == ("Couldn’t find did:plc:nobody7…, so they aren’t mentioned", "Remove did:plc:nobody7…"))
        #expect(ShareCompose.mentionWords(ComposeMention(did: "did:plc:nobody7fixturez1", displayName: "Nobody", status: .missing)).text
            == "Couldn’t find Nobody, so they aren’t mentioned")
        #expect(ShareCompose.mentionWords(ComposeMention(did: "did:plc:nobody7fixturez1", status: .finding)).text == "Looking up did:plc:nobody7…")
        #expect(ShareCompose.shortDid("did:web:a.test") == "did:web:a.test")
        #expect(ShareCompose.mentionName(nil) == "Someone")
    }

    @Test func whyPostWaitsAnnouncedOnce() {
        #expect(ShareCompose.blockerAnnouncement(ComposeBlocker(kind: .over, text: "Too long by 5.")) == "Too long for a Bluesky post.")
        #expect(ShareCompose.blockerAnnouncement(ComposeBlocker(kind: .offline, text: "You’re offline. Posting needs a connection."))
            == "You’re offline. Posting needs a connection.")
        #expect(ShareCompose.blockerAnnouncement(ComposeBlocker(kind: .empty, text: "Write something to post.")) == "")
        #expect(ShareCompose.blockerAnnouncement(nil) == "")
    }

    @Test func theOnePrivacySentence() {
        let x = payload("x")
        #expect(ShareCompose.composerPrivacy(payload: x, offProfile: "Mood") == "Mood is off your profile, but this post is public on Bluesky.")
        #expect(ShareCompose.composerPrivacy(payload: x, offProfile: "") == "This tracker is off your profile, but this post is public on Bluesky.")
        #expect(ShareCompose.composerPrivacy(payload: payload(omitted: ["Mood"]), offProfile: "Mood") == "Bluesky posts are public, so Mood is left out.")
        #expect(ShareCompose.composerPrivacy(payload: x) == "Bluesky posts are public: anyone can see this one.")
        #expect(ShareCompose.composerPrivacy(payload: payload(omitted: ["Mood"])) == "Bluesky posts are public, so Mood is left out.")
        #expect(ShareCompose.composerPrivacy(payload: payload(omitted: ["Mood", "Resting pulse"])) == "Bluesky posts are public, so Mood and Resting pulse are left out.")
        #expect(ShareCompose.composerPrivacy(payload: payload(omitted: ["A", "B", "C", "D"]))
            == "Bluesky posts are public, so 4 trackers that aren’t public are left out.")
        #expect(ShareCompose.composerPrivacy(payload: payload(), mentions: [miraOk]) == "Bluesky posts are public, and @mira.test is told.")
        #expect(ShareCompose.composerPrivacy(payload: payload(), mentions: [miraOk, ComposeMention(did: "did:plc:j", handle: "jonas.test")])
            == "Bluesky posts are public, and the people you mention are told.")
        #expect(ShareCompose.composerPrivacy(payload: payload(omittedAll: true)) == "Bluesky posts are public, so your answers are left out.")
    }

    @Test func autoShareWordsVectors() {
        #expect(ShareCompose.autoShareWords(enabled: false) == "Public, on your own Bluesky account.")
        #expect(ShareCompose.autoShareWords(enabled: true) == "Public, on your Bluesky account. Until you post the first one, each opens for you to check.")
        #expect(ShareCompose.autoShareWords(enabled: false, offProfile: true) == "Public on Bluesky, though this tracker is off your profile.")
        #expect(ShareCompose.autoShareWords(enabled: true, offProfile: true)
            == "Public on Bluesky, though this tracker is off your profile. Until you post the first one, each opens for you to check.")
    }

    @Test func aSettingsPreviewReadsTheVisibilityOnScreen() {
        #expect(ShareCompose.offProfileName(run("public")) == nil)
        #expect(ShareCompose.offProfileName(run("unlisted")) == "Run")
        #expect(ShareCompose.offProfileName(run("public"), visibility: "unlisted") == "Run")
        #expect(ShareCompose.offProfileName(run("unlisted"), visibility: "public") == nil)
        #expect(ShareCompose.offProfileName(run("public"), visibility: "bogus") == nil)
        #expect(ShareCompose.offProfileName(run(nil)) == "Run")
        #expect(ShareCompose.offProfileName(run("unlisted", name: nil)) == "")
        #expect(ShareCompose.offProfileName(run("unlisted", space: "at://did:plc:x/space/to.atpota.tracker.personal/self")) == nil)
        #expect(ShareCompose.offProfileName(nil) == nil)
        #expect(ShareCompose.composerPrivacy(payload: payload("x", visibility: "unlisted"), offProfile: ShareCompose.offProfileName(run("public"), visibility: "unlisted"))
            == "Run is off your profile, but this post is public on Bluesky.")
    }

    @Test func firstRunNotNowCopyLinkAndThePostsAddress() {
        #expect(ShareCompose.firstRunLine("Run") == "Post this one, and Run’s later posts go out without asking.")
        #expect(ShareCompose.firstRunLine("") == "Post this one, and this tracker’s later posts go out without asking.")
        #expect(ShareCompose.notNowWords("Run") == "Not posted. You’ll see Run’s next post before it goes out.")
        #expect(ShareCompose.copiedWords(payload(kind: .challenge)) == "Challenge link copied")
        #expect(ShareCompose.copiedWords(payload(kind: .invite)) == "Invite link copied")
        #expect(ShareCompose.copiedWords(payload(kind: .log)) == "Link copied")
        #expect(ShareCompose.bskyPostUrl("at://\(Self.previewDid)/app.bsky.feed.post/3kpost", handle: "alexrivera.bsky.social")
            == "https://bsky.app/profile/alexrivera.bsky.social/post/3kpost")
        #expect(ShareCompose.bskyPostUrl("at://\(Self.previewDid)/app.bsky.feed.post/3kpost", handle: nil)
            == "https://bsky.app/profile/did%3Aplc%3Apreview7harness7fixturez/post/3kpost")
        #expect(ShareCompose.bskyPostUrl(runUri, handle: "x") == nil)
    }

    @Test func aDraftThatMovedAPayloadWorthDrawing() {
        let p = payload("Hi", mentions: [Mention(did: Self.mira, handle: "mira.test")])
        #expect(!ShareCompose.draftChanged(p, message: "Hi", mentions: [ComposeMention(did: Self.mira, handle: "mira.test", status: .ok)]))
        #expect(ShareCompose.draftChanged(p, message: "Hi there", mentions: [miraOk]))
        #expect(ShareCompose.draftChanged(p, message: "Hi", mentions: []))
        #expect(!ShareCompose.draftChanged(nil, message: "x", mentions: []))
        #expect(ShareCompose.isComposable(payload("x")))
        #expect(ShareCompose.isComposable(payload(link: "https://x")))
        #expect(ShareCompose.isComposable(payload(mentions: [Mention(did: Self.mira, handle: "")])))
        #expect(!ShareCompose.isComposable(payload()))
        #expect(!ShareCompose.isComposable(nil))
        #expect(!ShareCompose.isComposable(payload("  ")))
        #expect(ShareCompose.namesSpace(payload(subject: pulseUri)))
        #expect(!ShareCompose.namesSpace(payload(subject: runUri)))
    }

    // MARK: Every row of js-sharing-compose.json

    @Test func matchesTheJS() throws {
        let fixture = try X.load("js-sharing-compose")
        var rows = Mismatches()
        func list(_ name: String) throws -> [JSONObject] { try X.F.rows(fixture[name]) }
        func check(_ name: String, _ got: JSONValue, _ row: JSONObject, _ key: String) {
            rows.checkText(X.text(got), X.text(X.result(row)), "\(name) \(X.label(row, key))")
        }
        func budget(_ value: JSONValue?) -> DraftBudget? {
            guard let o = value?.objectValue else { return nil }
            return DraftBudget(used: o["used"]?.intValue ?? 0, left: o["left"]?.intValue ?? 0, max: o["max"]?.intValue ?? 0, over: o["over"]?.intValue ?? 0)
        }
        func blocker(_ b: ComposeBlocker?) -> JSONValue {
            b.map { .object(["kind": .string($0.kind.rawValue), "text": .string($0.text)]) } ?? .null
        }

        for row in try list("bskyPostUrl") {
            check("bskyPostUrl", X.json(ShareCompose.bskyPostUrl(row["uri"]?.stringValue, handle: row["handle"]?.stringValue)), row, "uri")
        }
        for row in try list("isComposable") {
            check("isComposable", .bool(ShareCompose.isComposable(X.payload(row["payload"]))), row, "payload")
        }
        for row in try list("namesSpace") {
            check("namesSpace", .bool(ShareCompose.namesSpace(X.payload(row["payload"]))), row, "payload")
        }
        for row in try list("postableMentions") {
            let mentions = X.mentions(row["mentions"])
            let kept = ShareCompose.postableMentions(mentions).map { m in JSONValue.int(mentions.firstIndex(of: m) ?? -1) }
            check("postableMentions", .array(kept), row, "mentions")
        }
        for row in try list("draftBudget") {
            let a = try X.F.object(row["args"])
            let b = ShareCompose.draftBudget(X.string(a, "message"), mentions: X.mentions(a["mentions"]), max: a["max"]?.intValue ?? RichText.postMaxGraphemes)
            check("draftBudget", .object(["used": .int(b.used), "left": .int(b.left), "max": .int(b.max), "over": .int(b.over)]), row, "args")
        }
        for row in try list("budgetWords") {
            check("budgetWords", X.json(ShareCompose.budgetWords(budget(row["budget"]), mentions: X.mentions(row["mentions"]))), row, "budget")
        }
        for row in try list("overWords") {
            check("overWords", X.json(ShareCompose.overWords(budget(row["budget"]), mentions: X.mentions(row["mentions"]))), row, "budget")
        }
        for row in try list("shortDid") {
            check("shortDid", .string(ShareCompose.shortDid(row["did"]?.stringValue)), row, "did")
        }
        for row in try list("mentionName") {
            check("mentionName", .string(ShareCompose.mentionName(X.mention(row["m"]))), row, "m")
        }
        for row in try list("mentionWords") {
            let w = ShareCompose.mentionWords(X.mention(row["m"]))
            check("mentionWords", .object(["text": .string(w.text), "remove": .string(w.remove)]), row, "m")
        }
        for row in try list("composeBlocker") {
            let a = try X.F.object(row["args"])
            let got = ShareCompose.composeBlocker(payload: X.payload(a["payload"]), message: X.string(a, "message"), mentions: X.mentions(a["mentions"]),
                                                  online: a["online"]?.boolValue ?? true, signedIn: a["signedIn"]?.boolValue ?? true)
            check("composeBlocker", blocker(got), row, "args")
        }
        for row in try list("blockerAnnouncement") {
            let b = row["blocker"]?.objectValue.flatMap { o in
                o["kind"]?.stringValue.flatMap(ComposeBlockerKind.init(rawValue:)).map { ComposeBlocker(kind: $0, text: o["text"]?.stringValue ?? "") }
            }
            check("blockerAnnouncement", .string(ShareCompose.blockerAnnouncement(b)), row, "blocker")
        }
        for row in try list("offProfileName") {
            let tracker = try X.record(row["tracker"], records: [:])
            check("offProfileName", X.json(ShareCompose.offProfileName(tracker, visibility: row["visibility"]?.stringValue)), row, "tracker")
        }
        for row in try list("composerPrivacy") {
            let a = try X.F.object(row["args"])
            let got = ShareCompose.composerPrivacy(payload: X.payload(a["payload"]), mentions: X.mentions(a["mentions"]), offProfile: X.string(a, "offProfile"))
            check("composerPrivacy", .string(got), row, "args")
        }
        for row in try list("firstRunLine") {
            check("firstRunLine", .string(ShareCompose.firstRunLine(row["name"]?.stringValue)), row, "name")
        }
        for row in try list("notNowWords") {
            check("notNowWords", .string(ShareCompose.notNowWords(row["name"]?.stringValue)), row, "name")
        }
        for row in try list("autoShareWords") {
            let a = try X.F.object(row["args"])
            check("autoShareWords", .string(ShareCompose.autoShareWords(enabled: a["enabled"]?.boolValue ?? false, offProfile: a["offProfile"]?.boolValue ?? false)),
                  row, "args")
        }
        for row in try list("copiedWords") {
            check("copiedWords", .string(ShareCompose.copiedWords(X.payload(row["payload"]))), row, "payload")
        }
        for row in try list("draftChanged") {
            let a = try X.F.object(row["args"])
            let got = ShareCompose.draftChanged(X.payload(a["payload"]), message: X.string(a, "message"), mentions: X.mentions(a["mentions"]))
            check("draftChanged", .bool(got), row, "args")
        }
        rows.report("js-sharing-compose.json")
        X.note("shareCompose", rows)
    }
}
