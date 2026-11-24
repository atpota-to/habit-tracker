import Foundation
import Testing
import TrackerKit

/// 06 §5.17's ShareText rows (check-sharing, en-GB with NOW_FRIENDS, over
/// the preview account's `dashboards` variant; check-social-models' social
/// fixture), then every row of `js-sharing-text.json`.
@Suite struct ShareTextTests {
    typealias X = JSSharingFixture

    /// 06 §5.0: no origin, so links read `/s?…`.
    let links = AppLinks(origin: nil)
    static let previewDid = "did:plc:preview7harness7fixturez"
    static let space = "at://\(previewDid)/space/to.atpota.tracker.personal/self"
    let session = ShareSession(did: previewDid, handle: "alexrivera.bsky.social")
    let tagline = "Check in once or twice a day. Track anything."
    /// A tracker in a space, though its value says public.
    let pulse = RepoRecord(uri: "\(space)/\(previewDid)/to.atpota.tracker.number/p1", rkey: "p1", collection: TrackerCollection.number.nsid,
                           space: space, value: ["name": "Resting pulse", "visibility": "public"])

    private func preview() throws -> JSBoardsFixture.Preview {
        try JSBoardsFixture.preview("preview-london-2026-10-18T2020", variant: "dashboards")
    }

    /// `new URL(link, base).searchParams.get(name)`.
    private func param(_ link: String, _ name: String) -> String? {
        let query = link.split(separator: "?", maxSplits: 1).dropFirst().first.map(String.init) ?? ""
        return FormURLEncoding.decodeForm(query).first { $0.0 == name }?.1
    }

    private func path(_ link: String) -> String {
        String(link.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)[0])
    }

    /// Every string a payload carries into a post or a card.
    private func words(_ p: SharePayload?) -> String {
        [p?.message, p?.embed?.title, p?.embed?.description].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: "\n")
    }

    private func tracker(_ name: String, visibility: String = "public", rkey: String? = nil) -> TrackerRef {
        let key = rkey ?? name.lowercased()
        return RepoRecord(uri: "at://\(Self.previewDid)/to.atpota.tracker.number/\(key)", rkey: key, collection: TrackerCollection.number.nsid,
                          value: ["name": .string(name), "visibility": .string(visibility)])
    }

    // MARK: The gate (06 fact 14)

    @Test func shareableTrackerIsPublicAndInYourRepoOnly() throws {
        let p = try preview()
        let run = try p.tracker("Run"), mood = try p.tracker("Mood")
        #expect(run.value["visibility"] == "public" && mood.value["visibility"] == "unlisted")
        #expect(ShareText.shareableTracker(run))
        #expect(!ShareText.shareableTracker(mood))
        #expect(!ShareText.shareableTracker(pulse))
        // A space-form URI alone is enough.
        #expect(!ShareText.shareableTracker(RepoRecord(uri: pulse.uri, rkey: "p1", collection: pulse.collection, value: ["visibility": "public"])))
        #expect(!ShareText.shareableTracker(nil))
        #expect(!ShareText.shareableTracker(RepoRecord(uri: "", rkey: "x", collection: pulse.collection, value: [:])))
    }

    @Test func inSpaceByItsSpaceOrItsURI() {
        #expect(ShareText.inSpace(space: Self.space, uri: nil))
        #expect(ShareText.inSpace(space: nil, uri: pulse.uri))
        #expect(!ShareText.inSpace(space: "", uri: "at://a/b/c"))
        #expect(!ShareText.inSpace(nil))
        #expect(ShareText.inSpace(pulse))
    }

    // MARK: A check-in's summary

    private func answers(_ p: JSBoardsFixture.Preview) throws -> [SummaryAnswer] {
        [SummaryAnswer(tracker: try p.tracker("Water"), text: "8 of 8"), SummaryAnswer(tracker: try p.tracker("Stretch"), text: "Done"),
         SummaryAnswer(tracker: try p.tracker("Mood"), text: "Good"), SummaryAnswer(tracker: try p.tracker("Run"), text: "5.9 km"),
         SummaryAnswer(tracker: pulse, text: "52 bpm")]
    }

    @Test func summaryHoldsOnlyThePublicAnswers() throws {
        let p = try #require(ShareText.checkinSummaryPayload(name: "Evening check-in", answers: try answers(try preview()), session: session, links: links))
        #expect(p.message == "Evening check-in done.\nWater: 8 of 8\nStretch: Done\nRun: 5.9 km")
        for leak in ["Mood", "Good", "pulse", "52 bpm"] { #expect(!words(p).contains(leak)) }
        #expect(p.omitted == ["Mood", "Resting pulse"])
        #expect(p.kind == .log && p.embed?.uri == p.link)
        #expect(p.embed?.title == "Evening check-in · [App name]")
        #expect(p.embed?.description.hasPrefix("Water, Stretch, Run. ") == true)
        #expect(p.mentions == nil)
        #expect(p.omittedAll == nil)
    }

    @Test func summaryLinkCarriesYourReferralToYourProfile() throws {
        let given = try answers(try preview())
        let p = try #require(ShareText.checkinSummaryPayload(name: "Evening check-in", answers: given, session: session, links: links))
        #expect(path(p.link) == "/s")
        #expect(param(p.link, "ref") == "alexrivera.bsky.social")
        #expect(param(p.link, "to") == "/profile/alexrivera.bsky.social")
        #expect(param(p.link, "title") == "Evening check-in")
        #expect(param(p.link, "subtitle") == "Water · Stretch · Run")
        #expect(p.ogImageUrl == links.ogImageURL([("kind", "log"), ("title", "Evening check-in"), ("subtitle", "Water · Stretch · Run"),
                                                  ("handle", "alexrivera.bsky.social")]))
        let byDid = try #require(ShareText.checkinSummaryPayload(name: "Evening check-in", answers: given, session: ShareSession(did: Self.previewDid), links: links))
        #expect(param(byDid.link, "ref") == Self.previewDid)
        #expect(param(byDid.link, "to") == "/profile/\(Self.previewDid)")
    }

    @Test func summaryWithNothingPublicIsTheCheckinAlone() throws {
        let p = try preview()
        let mood = try #require(ShareText.checkinSummaryPayload(name: "Evening check-in", answers: [SummaryAnswer(tracker: try p.tracker("Mood"), text: "Good")],
                                                                streak: "24 days", session: session, links: links))
        #expect(mood.message == "Evening check-in done.\nCheck-in streak: 24 days.")
        #expect(mood.omittedAll == true && !words(mood).contains("Mood") && !words(mood).contains("Good"))
        #expect(param(mood.link, "subtitle") == nil)
        #expect(ShareCompose.composerPrivacy(payload: mood) == "Bluesky posts are public, so your answers are left out.")
        let space = try #require(ShareText.checkinSummaryPayload(name: "Evening check-in", answers: [SummaryAnswer(tracker: pulse, text: "52")], session: session, links: links))
        #expect(space.omittedAll == true && !words(space).lowercased().contains("pulse") && !words(space).contains("52"))
        #expect(ShareText.checkinSummaryPayload(answers: [], session: session, links: links) == nil)
        #expect(ShareText.checkinSummaryPayload(answers: [SummaryAnswer(tracker: try p.tracker("Run"), text: "  ")], session: session, links: links) == nil)
        #expect(ShareText.checkinSummaryPayload(name: "Evening check-in", answers: try answers(p), session: session, links: links)?.omittedAll == nil)
    }

    @Test func anEntryMovedOffYourProfileStaysOut() throws {
        let p = try preview()
        let run = try p.tracker("Run")
        let off = RepoRecord(uri: "at://\(Self.previewDid)/to.atpota.tracker.entry/x", rkey: "x", collection: TrackerCollection.entry.nsid, value: ["visibility": "unlisted"])
        let pub = RepoRecord(uri: "at://\(Self.previewDid)/to.atpota.tracker.entry/y", rkey: "y", collection: TrackerCollection.entry.nsid, value: ["visibility": "public"])
        let payload = try #require(ShareText.checkinSummaryPayload(
            name: "Evening check-in",
            answers: [SummaryAnswer(tracker: run, text: "5.9 km", entries: [off]), SummaryAnswer(tracker: try p.tracker("Water"), text: "8 of 8", entries: [pub])],
            session: session, links: links))
        #expect(payload.message == "Evening check-in done.\nWater: 8 of 8")
        #expect(payload.omitted == ["Run"])
        #expect(!ShareText.shareableAnswer(SummaryAnswer(tracker: run, text: "5.9 km", entries: [off])))
        #expect(ShareText.shareableAnswer(SummaryAnswer(tracker: run, text: "5.9 km", entries: [])))
    }

    @Test func anEarlierDayAndTheStreakOnlyWhenGiven() throws {
        let run = try preview().tracker("Run")
        let p = try #require(ShareText.checkinSummaryPayload(name: "Evening check-in", dateLabel: "Saturday 17 October",
                                                             answers: [SummaryAnswer(tracker: run, text: "6.1 km")], streak: "24 days", session: session, links: links))
        #expect(p.message == "Evening check-in, Saturday 17 October.\nRun: 6.1 km\nCheck-in streak: 24 days.")
        let none = try #require(ShareText.checkinSummaryPayload(name: "Evening check-in", answers: [SummaryAnswer(tracker: run, text: "6.1 km")], session: session, links: links))
        #expect(!none.message.lowercased().contains("streak"))
    }

    @Test func summaryFitsAPostAndCountsTheRest() throws {
        let many = (0..<12).map { i in SummaryAnswer(tracker: tracker("Tracker number \(i + 1)", rkey: "t\(i)"), text: String(repeating: "x", count: 80)) }
        let p = try #require(ShareText.checkinSummaryPayload(name: "Evening check-in", answers: many, streak: "24 days", session: session, links: links))
        #expect(p.message.unicodeScalars.count <= RichText.postMaxGraphemes)
        #expect(RichText.postBudget(p.message, mentionHandles: []).used <= RichText.postMaxGraphemes)
        let lines = p.message.split(separator: "\n").map(String.init)
        let more = try #require(lines.first { $0.hasPrefix("And ") && $0.hasSuffix(" more.") })
        let rest = try #require(Int(more.dropFirst(4).dropLast(6)))
        let shown = lines.filter { $0.hasPrefix("Tracker number") }
        #expect(shown.count + rest == 12)
        for line in shown {
            let reading = try #require(line.components(separatedBy: ": ").last)
            #expect(reading.unicodeScalars.count <= ShareText.summaryAnswerMax)
        }
        #expect(p.message.hasSuffix("Check-in streak: 24 days."))
    }

    @Test func fitPostLinesVectors() {
        #expect(ShareText.fitPostLines(head: "H", lines: ["a", "b"], tail: "T") == "H\na\nb\nT")
        let x = String(repeating: "x", count: 200), y = String(repeating: "y", count: 200), z = String(repeating: "z", count: 200)
        #expect(ShareText.fitPostLines(lines: [x, y, z]) == "\(x)\nAnd 2 more.")
    }

    // MARK: The invite to the app

    @Test func referralInviteVectors() throws {
        let p = try #require(ShareText.referralInvitePayload(session: session, links: links))
        #expect(p.kind == .invite)
        #expect(p.message == ShareText.referralInviteText())
        #expect(p.message == "I’m tracking my habits and goals on [App name], an open app on the AT Protocol where your data stays yours.")
        #expect(!p.message.contains("\u{2014}"))
        #expect(param(p.link, "ref") == "alexrivera.bsky.social")
        #expect(param(p.link, "to") == "/")
        #expect(param(p.link, "kind") == "referral")
        #expect(p.link == links.shareURL([("kind", "referral"), ("title", "Join @alexrivera.bsky.social on [App name]"), ("subtitle", tagline),
                                          ("handle", "alexrivera.bsky.social"), ("to", "/")], ref: "alexrivera.bsky.social"))
        #expect(p.link == "/s?kind=referral&title=Join+%40alexrivera.bsky.social+on+%5BApp+name%5D&subtitle=Check+in+once+or+twice+a+day.+Track+anything.&handle=alexrivera.bsky.social&to=%2F&ref=alexrivera.bsky.social")
        #expect(p.embed == ShareText.inviteCardEmbed(link: p.link, handle: "alexrivera.bsky.social"))
        #expect(p.embed?.title == "Join @alexrivera.bsky.social on [App name]")
        #expect(p.embed?.description == "\(tagline) Your records stay in your own account, not in the app.")
        let byDid = try #require(ShareText.referralInvitePayload(session: ShareSession(did: Self.previewDid), links: links))
        #expect(byDid.embed?.title == "Join on [App name]")
        #expect(param(byDid.link, "ref") == Self.previewDid)
        let at = try #require(ShareText.referralInvitePayload(session: ShareSession(did: Self.previewDid, handle: "@alex.test"), links: links))
        #expect(param(at.link, "ref") == "alex.test")
        #expect(ShareText.referralInvitePayload(session: nil, links: links) == nil)
        #expect(ShareText.referralInvitePayload(session: ShareSession(), links: links) == nil)
    }

    // MARK: A challenge's invite

    static let mira = "did:plc:mira"
    static let ch = "at://did:plc:mira/to.atpota.tracker.challenge/c1"
    let challengeValue: JSONObject = ["name": "Autumn kilometres", "description": "Most km in October.", "substrate": "number",
                                      "goal": ["type": "reach"], "template": ["unit": "km"]]

    @Test func challengeInviteSaysChallenge() throws {
        let alex = ShareSession(did: "did:plc:alex", handle: "alex.test")
        let record = RepoRecord(uri: Self.ch, rkey: "c1", collection: TrackerCollection.challenge.nsid, value: challengeValue)
        let mentions: [ComposeMention?] = [ComposeMention(did: Self.mira, handle: "mira.test"), ComposeMention(did: "did:plc:nohandle", handle: ""), nil]
        let p = try #require(ShareText.challengeInvitePayload(challenge: record, mentions: mentions, session: alex, links: links))
        #expect(p.kind == .challenge)
        #expect(p.message == "I started a challenge on [App name]: “Autumn kilometres”. Come compete for the most km.")
        #expect(p.mentions == [Mention(did: Self.mira, handle: "mira.test")])
        #expect(p.embed?.title == "Autumn kilometres · [App name]" && p.embed?.description == "Most km in October." && p.embed?.uri == p.link)
        #expect(p.link == links.shareURL([("kind", "challenge"), ("title", "Autumn kilometres"), ("subtitle", "Most km in October."), ("handle", "alex.test"),
                                          ("to", "/profile/did:plc:mira/to.atpota.tracker.challenge/c1")], ref: "alex.test"))
        #expect(ShareText.challengeSharePath(uri: Self.ch) == "/profile/did:plc:mira/to.atpota.tracker.challenge/c1")
        #expect(ShareText.challengeSharePath(uri: nil) == "/friends/groups")
        #expect(ShareText.challengeSharePath(uri: "at://did:plc:alex/space/to.atpota.tracker.group/3kgroup/did:plc:mira/to.atpota.tracker.challenge/c2") == "/friends/groups")
        let legacy = try #require(ShareText.challengeInvitePayload(challenge: record, to: "/challenges", links: links))
        #expect(legacy.link.contains("to=%2Fchallenges"))
        #expect(!p.link.contains("to=%2Fchallenges") && !p.link.contains("to=%2Finsights"))
        #expect(p.ogImageUrl == links.ogImageURL([("kind", "challenge"), ("title", "Autumn kilometres"), ("subtitle", "Most km in October."), ("handle", "alex.test")]))
        #expect(p.subject == Self.ch)

        let bare = try #require(ShareText.challengeInvitePayload(challenge: nil, value: ChallengeValue(raw: ["substrate": "number", "goal": ["type": "streak"]]), links: links))
        #expect(bare.message.contains("“a challenge”") && bare.message.contains("the longest streak"))
        #expect(bare.embed?.title == "Challenge · [App name]")
        #expect(bare.embed?.description == "Join this challenge and track together on the AT Protocol.")
        for payload in [p, bare] { #expect(!payload.message.lowercased().contains("league") && !words(payload).lowercased().contains("league")) }

        // The legacy words: the same message with "league", the same card when there is a description.
        let legacyText = ShareText.challengeInviteText(challengeName: "Autumn kilometres", unit: "km", goalType: "reach")
        #expect(p.message == legacyText.replacingOccurrences(of: "a league", with: "a challenge"))
        #expect(p.embed == ShareText.challengeCardEmbed(link: p.link, challengeName: "Autumn kilometres", description: "Most km in October."))
        #expect(ShareText.challengeInviteText(challengeName: nil, unit: nil, goalType: nil)
            == "I started a league on [App name]: “a league”. Come compete for the top spot.")
        let card = try #require(ShareText.challengeCardEmbed(link: "L", challengeName: nil, description: nil))
        #expect(card.title == "League · [App name]" && card.description == "Join this league and track together on the AT Protocol.")
    }

    /// shareText.js tests a challenge's `name`, `description` and
    /// `template.unit` as raw values, once: a list is truthy and prints as
    /// `""`. Answers from shareText.js. Its links also carry `title=` or
    /// `subtitle=` for such a field, which the port leaves out (06 Build
    /// corrections, unit 2o fixer round 1); the JS's link is in each comment.
    @Test func aChallengeFieldThatIsAListIsWrittenAsItPrints() throws {
        func payload(_ value: JSONObject) throws -> SharePayload {
            let record = RepoRecord(uri: Self.ch, rkey: "c1", collection: TrackerCollection.challenge.nsid, value: value)
            return try #require(ShareText.challengeInvitePayload(challenge: record, links: links))
        }
        let to = "to=%2Fprofile%2Fdid%3Aplc%3Amira%2Fto.atpota.tracker.challenge%2Fc1"
        let list: JSONValue = .array([])

        let named = try payload(["name": list])
        #expect(named.message == "I started a challenge on [App name]: “”. Come compete for the top spot.")
        #expect(named.embed?.title == " · [App name]")
        #expect(named.embed?.description == "Join this challenge and track together on the AT Protocol.")
        // JS: /s?kind=challenge&title=&subtitle=Track+together&to=…
        #expect(named.link == "/s?kind=challenge&subtitle=Track+together&\(to)")
        #expect(named.ogImageUrl == "/api/og?kind=challenge&subtitle=Track+together")
        #expect(try payload(["name": .array([""])]).message == named.message)

        let described = try payload(["description": list])
        #expect(described.message == "I started a challenge on [App name]: “a challenge”. Come compete for the top spot.")
        #expect(described.embed?.title == "Challenge · [App name]" && described.embed?.description == "")
        // JS: /s?kind=challenge&title=Challenge&subtitle=&to=…
        #expect(described.link == "/s?kind=challenge&title=Challenge&\(to)")

        let unit = try payload(["template": ["unit": list]])
        #expect(unit.message == "I started a challenge on [App name]: “a challenge”. Come compete for the most .")
        #expect(unit.link == "/s?kind=challenge&title=Challenge&subtitle=Track+together&\(to)")
        #expect(try payload(["name": .array([.null]), "template": ["unit": .array([""])]]).message
            == "I started a challenge on [App name]: “”. Come compete for the most .")

        // An empty string is falsy, in the payload and in the legacy words.
        #expect(try payload(["name": "", "template": ["unit": ""]]).message
            == "I started a challenge on [App name]: “a challenge”. Come compete for the top spot.")
        #expect(ShareText.challengeInviteText(challengeName: "", unit: "", goalType: nil)
            == "I started a league on [App name]: “a league”. Come compete for the top spot.")
    }

    @Test func challengeInviteFromThePreviewAccountNeverForASpace() throws {
        let p = try preview()
        let autumn = try #require(p.snapshot.challenges?.first { $0.value["name"] == "Autumn kilometres" })
        let mira = "did:plc:mira7okafor7fixturez"
        let mentions: [ComposeMention?] = [ComposeMention(did: mira, handle: "@mira.test"), ComposeMention(did: mira, handle: "mira.test"),
                                           ComposeMention(did: "did:plc:x", handle: ""), nil]
        let payload = try #require(ShareText.challengeInvitePayload(challenge: autumn, mentions: mentions, session: session, links: links))
        #expect(payload.mentions == [Mention(did: mira, handle: "mira.test")])
        #expect(payload.subject == autumn.uri)
        let group = Self.space.replacingOccurrences(of: "personal/self", with: "group/g1")
        let spaceForm = RepoRecord(uri: "\(group)/\(Self.previewDid)/to.atpota.tracker.challenge/c1", rkey: "c1", collection: autumn.collection, value: autumn.value)
        #expect(ShareText.challengeInvitePayload(challenge: spaceForm, session: session, links: links) == nil)
        var withSpace = autumn
        withSpace.space = Self.space
        #expect(ShareText.challengeInvitePayload(challenge: withSpace, session: session, links: links) == nil)
    }

    @Test func cleanMentionsDropsOneAtThenTrims() {
        let got = ShareText.cleanMentions([ComposeMention(did: "a", handle: " @x "), ComposeMention(did: "a", handle: "y"),
                                           ComposeMention(did: "b", handle: "@"), ComposeMention(did: "c", handle: "z")])
        #expect(got == [Mention(did: "a", handle: "@x"), Mention(did: "c", handle: "z")])
    }

    // MARK: Boards and charts

    @Test func reportShareVectors() throws {
        let alex = ShareSession(did: "did:plc:alex", handle: "alex.test")
        let r = try #require(ShareText.reportSharePayload(title: "Autumn", widgetCount: 3, session: alex, links: links))
        let og: [(String, String?)] = [("kind", "log"), ("title", "Autumn"), ("subtitle", "3 charts"), ("handle", "alex.test")]
        let link = links.shareURL(og + [("to", "/profile/alex.test")], ref: "alex.test")
        #expect(r == SharePayload(kind: .log, message: "Autumn (3 charts)", embed: ShareText.widgetCardEmbed(link: link, title: "Autumn", valueText: "3 charts"),
                                  link: link, ogImageUrl: links.ogImageURL(og)))
        #expect(ShareText.reportSharePayload(title: nil, links: links)?.message == "Untitled board (0 charts)")
        let b = try #require(ShareText.reportSharePayload(title: "B", widgetCount: 1, links: links))
        #expect(b.link == "/s?kind=log&title=B&subtitle=1+chart&to=%2F")
        #expect(b.embed?.title == "B · [App name]" && b.embed?.description == "1 chart · \(tagline)")
        let inSpace = RepoRecord(uri: "\(Self.space)/did:plc:alex/to.atpota.tracker.dashboard/b", rkey: "b", collection: TrackerCollection.dashboard.nsid, value: [:])
        #expect(ShareText.reportSharePayload(title: "B", dashboard: inSpace, links: links) == nil)
    }

    @Test func widgetShareVectors() throws {
        let p = try preview()
        let run = try p.tracker("Run")
        let w = try #require(ShareText.widgetSharePayload(heading: "Run", headline: (value: "22.6", unit: "km", sublabel: "this week"),
                                                          session: ShareSession(did: "did:plc:alex"), links: links))
        #expect(w.message == "Run: 22.6 km (this week)")
        let og: [(String, String?)] = [("kind", "log"), ("title", "Run"), ("value", "22.6 km"), ("subtitle", "this week"), ("handle", nil)]
        let link = links.shareURL(og + [("to", "/profile/did:plc:alex")], ref: "did:plc:alex")
        #expect(w == SharePayload(kind: .log, message: "Run: 22.6 km (this week)", embed: ShareText.widgetCardEmbed(link: link, title: "Run", valueText: "22.6 km"),
                                  link: link, ogImageUrl: links.ogImageURL(og)))
        #expect(ShareText.widgetSharePayload(heading: "Run", headline: nil, links: links) == nil)
        let sub: (value: String, unit: String?, sublabel: String?) = (value: "3.3", unit: nil, sublabel: "average, last 30 days")
        #expect(ShareText.widgetSharePayload(heading: "Mood", headline: sub, session: session, tracker: try p.tracker("Mood"), links: links) == nil)
        #expect(ShareText.widgetSharePayload(heading: "Pulse", headline: sub, session: session, tracker: pulse, links: links) == nil)
        let mine = try #require(ShareText.widgetSharePayload(heading: "Run", headline: (value: "14.1", unit: "km", sublabel: nil), session: session, tracker: run, links: links))
        #expect(mine.message == "Run: 14.1 km")
        #expect(mine.subject == run.uri)
        // A chart lands on its tracker's public page.
        #expect(param(mine.link, "to") == ShareText.recordSharePath(run.uri))

        #expect(ShareText.widgetPostText() == "My progress")
        #expect(ShareText.widgetPostText(title: "Run", valueText: "5 km") == "Run: 5 km")
        #expect(ShareText.widgetPostText(title: "Run", sublabel: "s") == "Run (s)")
        let plain = try #require(ShareText.widgetCardEmbed(link: "L", title: nil, valueText: nil))
        #expect(plain.title == "My progress · [App name]" && plain.description == tagline)
        let five = try #require(ShareText.widgetCardEmbed(link: "L", title: "Run", valueText: "5 km"))
        #expect(five.title == "Run · [App name]" && five.description == "5 km · \(tagline)")
    }

    @Test func pathVectors() {
        #expect(ShareText.recordSharePath("at://did:plc:a/to.atpota.tracker.number/r") == "/profile/did:plc:a/to.atpota.tracker.number/r")
        #expect(ShareText.recordSharePath(pulse.uri) == nil)
        #expect(ShareText.profileSharePath(ShareSession(handle: "@a.b")) == "/profile/a.b")
        #expect(ShareText.profileSharePath(ShareSession(did: "did:x")) == "/profile/did:x")
        #expect(ShareText.profileSharePath(nil) == "/")
        #expect(ShareText.groupsPath == "/friends/groups" && ShareText.boardPath == "/trackers/board")
    }

    // MARK: Accountability

    @Test func accountabilityPostInItsWindow() throws {
        let p = try preview()
        let run = try p.tracker("Run")
        // shareLog.js#logShareFigure's answer for Run at NOW_FRIENDS (ShareLogTests holds that half).
        let figure = ShareFigure(valueText: "14.1 of 20 km", period: "this week")
        let post = ShareText.accountabilityPost(name: "Run", substrate: "number", figure: figure, share: run.tracker.share,
                                                handle: session.handle, ref: session.handle, links: links)
        #expect(post.message == "Run this week: 14.1 of 20 km")
        #expect(!post.message.contains("163") && post.embed?.title.contains("163") == false && post.embed?.description.contains("163") == false)
        #expect(post.embed?.title == "Run · [App name]")
        #expect(post.embed?.description == "14.1 of 20 km this week · Check in once or twice a day. Track anything.")
        #expect(param(post.link, "value") == "14.1 of 20 km this week")
        var goal = figure
        goal.valueText = "20.3 of 20 km"
        #expect(ShareText.accountabilityPost(name: "Run", substrate: "number", event: .goal, figure: goal, links: links).message
            == "Hit my goal on Run this week: 20.3 of 20 km.")
        let unscoped = ShareText.accountabilityPost(name: "Run", substrate: "number", figure: ShareFigure(valueText: "163.4 of 20 km", total: true), links: links)
        #expect(unscoped.message == "Run so far: 163.4 of 20 km")
        // Other figures.
        #expect(ShareText.accountabilityPost(name: "Stretch", substrate: "number", figure: ShareFigure(streak: 13), links: links).message == "Logged Stretch · 13-day streak")
        #expect(ShareText.accountabilityPost(name: "Weight", substrate: "number", figure: ShareFigure(valueText: "71.4 kg"), links: links).message == "Logged Weight: 71.4 kg")
    }

    @Test func includeTheFigureOffLeavesEveryFigureOut() {
        let nameOnly = ShareConfig(raw: ["includeStreak": false])
        let cases: [(String, String, ShareEvent, ShareFigure, String)] = [
            ("Weight", "number", .log, ShareFigure(valueText: "82.4 kg"), "Logged Weight"),
            ("Weight", "number", .record, ShareFigure(valueText: "82.4 kg"), "New best on Weight."),
            ("Run", "number", .goal, ShareFigure(valueText: "20.3 of 20 km", period: "this week"), "Hit my goal on Run."),
            ("Stretch", "number", .log, ShareFigure(streak: 6), "Logged Stretch"),
            ("Stretch", "number", .streak, ShareFigure(streak: 30), "Kept my streak going on Stretch."),
            ("Reading", "time", .log, ShareFigure(valueText: "1h 30m", streak: 4), "Logged time on Reading today"),
            ("Kitchen reno", "project", .log, ShareFigure(valueText: "50% complete"), "Milestone done on Kitchen reno."),
        ]
        for (name, substrate, event, figure, message) in cases {
            let p = ShareText.accountabilityPost(name: name, substrate: substrate, event: event, figure: figure, share: nameOnly,
                                                 handle: session.handle, ref: session.handle, links: links)
            #expect(p.message == message)
            let card = (p.embed?.title ?? "") + (p.embed?.description ?? "")
            #expect(!card.contains { $0.isASCII && $0.isNumber }, "no figure on the card: \(card)")
            #expect(param(p.link, "value") == nil)
            #expect(!p.ogImageUrl.contains("?value=") && !p.ogImageUrl.contains("&value="))
        }
        let withMessage = ShareText.accountabilityPost(name: "Weight", substrate: "number", figure: ShareFigure(valueText: "82.4 kg"),
                                                       share: ShareConfig(raw: ["includeStreak": false, "message": "Keeping myself honest."]), links: links)
        #expect(withMessage.message == "Keeping myself honest.\nLogged Weight")
        #expect(ShareText.logPostText(trackerName: "Weight", kind: "number", valueText: "82.4 kg", streak: nil, note: nil, custom: nil, includeStreak: false) == "Logged Weight")
        #expect(ShareText.logPostText(trackerName: "Weight", kind: "number", valueText: "82.4 kg", streak: nil, note: nil, custom: nil) == "Logged Weight: 82.4 kg")
        #expect(ShareText.logPostText(trackerName: "Garden log", kind: "list", valueText: nil, streak: nil, note: "Garlic in", custom: nil)
            == "New entry in Garden log: “Garlic in”")
    }

    /// 06 §5.17's computed `logPostText` table.
    @Test func logPostTextTable() {
        func post(_ name: String? = nil, _ kind: String? = nil, value: String? = nil, streak: Int? = nil, note: String? = nil, custom: String? = nil,
                  event: ShareEvent = .log, period: String = "", total: Bool = false) -> String {
            ShareText.logPostText(trackerName: name, kind: kind, valueText: value, streak: streak, note: note, custom: custom, event: event, period: period, total: total)
        }
        #expect(post() == "Logged my tracker")
        #expect(post("Run", value: "5 km") == "Logged Run: 5 km")
        #expect(post("Run", value: "5 km", streak: 3) == "Logged Run: 5 km · 3-day streak")
        #expect(post("Run", value: "5 km", streak: 1) == "Logged Run: 5 km")
        #expect(post("Run", value: "5 km", period: "this week") == "Run this week: 5 km")
        #expect(post("Run", value: "5 km", streak: 4, total: true) == "Run so far: 5 km · 4-day streak")
        #expect(post("Run", streak: 4) == "Logged Run · 4-day streak")
        #expect(post("Run", event: .goal) == "Hit my goal on Run.")
        #expect(post("Run", value: "20 km", event: .goal, period: "this week") == "Hit my goal on Run this week: 20 km.")
        #expect(post("Run", value: "9 km", event: .record, period: "this week") == "New best on Run: 9 km.")
        #expect(post("Run", streak: 7, event: .streak) == "7-day streak on Run.")
        #expect(post("Run", event: .streak) == "Kept my streak going on Run.")
        #expect(post("Read", "time", value: "1h 30m", streak: 2) == "1h 30m of Read today · 2-day streak")
        #expect(post("Read", "time") == "Logged time on Read today")
        #expect(post("Garden", "list", note: "  Garlic\n in  ") == "New entry in Garden: “Garlic in”")
        #expect(post("Garden", "list") == "New entry in Garden")
        let long = post("Garden", "list", note: String(repeating: "x", count: 150))
        #expect(long.utf16.count == 163 && long == "New entry in Garden: “\(String(repeating: "x", count: 140))”")
        #expect(post("Shed", "project", value: "50% complete") == "Milestone done on Shed (50% complete).")
        #expect(post("Shed", "project") == "Milestone done on Shed.")
        #expect(post("Run", value: "5 km", custom: "  Honest.  ") == "Honest.\nLogged Run: 5 km")
        #expect(post("Run", value: "5 km", custom: "   ") == "Logged Run: 5 km")
    }

    @Test func logCardEmbedTable() throws {
        let tail = "Your records stay in your own account, not in the app."
        let a = try #require(ShareText.logCardEmbed(link: "L", trackerName: "Run", valueText: "5 km", streak: nil))
        #expect(a.title == "Run · [App name]" && a.description == "5 km · \(tagline)")
        let b = try #require(ShareText.logCardEmbed(link: "L", trackerName: nil, event: .goal, valueText: "5 km", streak: nil, period: "this week"))
        #expect(b.title == "Goal reached: My tracker" && b.description == "5 km this week · \(tagline)")
        let c = try #require(ShareText.logCardEmbed(link: "L", trackerName: "Run", event: .record, valueText: nil, streak: nil))
        #expect(c.title == "Personal record: Run" && c.description == "\(tagline) \(tail)")
        #expect(ShareText.logCardEmbed(link: "L", trackerName: "Run", event: .streak, valueText: nil, streak: 7)?.title == "7-day streak: Run")
        #expect(ShareText.logCardEmbed(link: "L", trackerName: "Run", event: .streak, valueText: nil, streak: 7, nameOnly: true)?.title == "Streak: Run")
        #expect(ShareText.logCardEmbed(link: "", trackerName: "Run", valueText: nil, streak: nil) == nil)
    }

    @Test func accountabilityStreakLinkAndABlankName() throws {
        let p = ShareText.accountabilityPost(name: "Run", substrate: "number", event: .streak, figure: ShareFigure(streak: 7), handle: "alex.test", ref: "@alex.test", links: links)
        #expect(p.message == "7-day streak on Run.")
        #expect(p.link == "/s?kind=streak&title=Run&handle=alex.test&subtitle=Public+accountability+on+the+AT+Protocol&value=7&unit=days&to=%2F&ref=alex.test")
        #expect(p.ogImageUrl == "/api/og?kind=streak&title=Run&handle=alex.test&subtitle=Public+accountability+on+the+AT+Protocol&value=7&unit=days")
        #expect(p.embed?.title == "7-day streak: Run")
        #expect(p.embed?.description == "\(tagline) Your records stay in your own account, not in the app.")
        let blank = ShareText.accountabilityPost(name: "  ", substrate: "time", figure: ShareFigure(valueText: "1h 30m", streak: 3), links: links)
        #expect(blank.message == "1h 30m of    today · 3-day streak")
        #expect(blank.embed?.title == "   · [App name]")
        #expect(blank.embed?.description == "1h 30m · \(tagline)")
        #expect(param(blank.ogImageUrl, "title") == "My tracker")
    }

    @Test func copyHasNoEmDashAndNoLeague() throws {
        let p = try preview()
        let run = try p.tracker("Run")
        let alex = ShareSession(did: "did:plc:alex", handle: "alex.test")
        let autumn = try #require(p.snapshot.challenges?.first { $0.value["name"] == "Autumn kilometres" })
        let all: [SharePayload?] = [
            ShareText.checkinSummaryPayload(name: "Evening check-in", answers: try answers(p), session: session, links: links),
            ShareText.referralInvitePayload(session: session, links: links),
            ShareText.challengeInvitePayload(challenge: autumn, session: alex, links: links),
            ShareText.widgetSharePayload(heading: "Run", headline: (value: "14.1", unit: "km", sublabel: nil), session: session, tracker: run, links: links),
            ShareText.reportSharePayload(title: "Weekly review", widgetCount: 5, session: session, links: links),
        ]
        for payload in all {
            #expect(payload != nil)
            #expect(!words(payload).contains("\u{2014}") && !words(payload).lowercased().contains("league"), "\(words(payload))")
        }
        let post = ShareText.accountabilityPost(name: "Run", substrate: "number", figure: ShareFigure(valueText: "14.1 of 20 km", period: "this week"), links: links)
        #expect(!post.message.contains("\u{2014}"))
    }

    @Test func appNameAndTaglineAreAppInfos() {
        #expect(ShareText.appName == AppInfo.name)
        #expect(ShareText.tagline == AppInfo.tagline)
        #expect(ShareText.summaryAnswerMax == 60)
    }

    // MARK: Every row of js-sharing-text.json

    @Test func matchesTheJS() throws {
        let fixture = try X.load("js-sharing-text")
        let pool = try X.F.object(fixture["records"])
        var rows = Mismatches()
        func check(_ name: String, _ got: JSONValue, _ row: JSONObject, key: String = "args") {
            rows.checkText(X.text(got), X.text(X.result(row)), "\(name) \(X.label(row, key))")
        }
        func list(_ name: String) throws -> [JSONObject] { try X.F.rows(fixture[name]) }
        func linksOf(_ row: JSONObject) -> AppLinks { AppLinks(origin: row["origin"]?.stringValue) }
        func event(_ o: JSONObject) -> ShareEvent { o["event"]?.stringValue.flatMap(ShareEvent.init(rawValue:)) ?? .log }

        let constants = try X.F.object(fixture["constants"])
        rows.checkText(ShareText.appName, constants["APP_NAME"]?.stringValue, "APP_NAME")
        rows.checkText(ShareText.tagline, constants["APP_TAGLINE"]?.stringValue, "APP_TAGLINE")
        rows.checkText(ShareText.groupsPath, constants["GROUPS_PATH"]?.stringValue, "GROUPS_PATH")
        rows.checkText(ShareText.boardPath, constants["BOARD_PATH"]?.stringValue, "BOARD_PATH")
        rows.check(ShareText.summaryAnswerMax, constants["SUMMARY_ANSWER_MAX"]?.intValue ?? -1, "SUMMARY_ANSWER_MAX")
        rows.checkText(ShareText.referralInviteText(), fixture["referralInviteText"]?.stringValue, "referralInviteText")

        for row in try list("logPostText") {
            let a = try X.F.object(row["args"])
            let got = ShareText.logPostText(trackerName: X.string(a, "trackerName"), kind: X.string(a, "kind"), valueText: X.string(a, "valueText"),
                                            streak: a["streak"]?.intValue, note: X.string(a, "note"), custom: X.string(a, "custom"),
                                            includeStreak: a["includeStreak"]?.boolValue ?? true, event: event(a), period: X.string(a, "period") ?? "",
                                            total: a["total"]?.boolValue ?? false)
            check("logPostText", .string(got), row)
        }
        for row in try list("logCardEmbed") {
            let a = try X.F.object(row["args"])
            let got = ShareText.logCardEmbed(link: X.string(a, "link") ?? "", trackerName: X.string(a, "trackerName"), event: event(a),
                                             valueText: X.string(a, "valueText"), streak: a["streak"]?.intValue,
                                             image: a["image"]?.objectValue.map(BlobRef.init(raw:)), period: X.string(a, "period") ?? "",
                                             nameOnly: a["nameOnly"]?.boolValue ?? false)
            check("logCardEmbed", X.json(got), row)
        }
        for row in try list("accountabilityPost") {
            let a = try X.F.object(row["args"])
            let f = a["figure"]?.objectValue
            let figure = ShareFigure(valueText: X.string(f, "valueText") ?? "", period: X.string(f, "period") ?? "", total: f?["total"]?.boolValue ?? false,
                                     streak: f?["streak"]?.intValue ?? 0)
            let got = ShareText.accountabilityPost(name: X.string(a, "name"), substrate: X.string(a, "substrate"), event: event(a), figure: figure,
                                                   note: X.string(a, "note"), share: a["share"]?.objectValue.map(ShareConfig.init(raw:)),
                                                   handle: X.string(a, "handle"), ref: X.string(a, "ref"), to: X.string(a, "to") ?? "/", links: linksOf(row))
            check("accountabilityPost", .object(["message": .string(got.message), "embed": X.json(got.embed), "link": .string(got.link),
                                                 "ogImageUrl": .string(got.ogImageUrl)]), row)
        }
        for row in try list("challengeInviteText") {
            let a = try X.F.object(row["args"])
            check("challengeInviteText", .string(ShareText.challengeInviteText(challengeName: X.string(a, "challengeName"), unit: X.string(a, "unit"),
                                                                               goalType: X.string(a, "goalType"))), row)
        }
        for row in try list("challengeCardEmbed") {
            let a = try X.F.object(row["args"])
            check("challengeCardEmbed", X.json(ShareText.challengeCardEmbed(link: X.string(a, "link") ?? "", challengeName: X.string(a, "challengeName"),
                                                                            description: X.string(a, "description"))), row)
        }
        for row in try list("inviteCardEmbed") {
            let a = try X.F.object(row["args"])
            check("inviteCardEmbed", X.json(ShareText.inviteCardEmbed(link: X.string(a, "link") ?? "", handle: X.string(a, "handle"))), row)
        }
        for row in try list("widgetPostText") {
            let a = try X.F.object(row["args"])
            check("widgetPostText", .string(ShareText.widgetPostText(title: X.string(a, "title"), valueText: X.string(a, "valueText"),
                                                                     sublabel: X.string(a, "sublabel"))), row)
        }
        for row in try list("widgetCardEmbed") {
            let a = try X.F.object(row["args"])
            check("widgetCardEmbed", X.json(ShareText.widgetCardEmbed(link: X.string(a, "link") ?? "", title: X.string(a, "title"),
                                                                      valueText: X.string(a, "valueText"),
                                                                      image: a["image"]?.objectValue.map(BlobRef.init(raw:)))), row)
        }
        for row in try list("recordSharePath") {
            check("recordSharePath", X.json(ShareText.recordSharePath(row["uri"]?.stringValue)), row, key: "uri")
        }
        for row in try list("challengeSharePath") {
            check("challengeSharePath", .string(ShareText.challengeSharePath(uri: row["uri"]?.stringValue)), row, key: "uri")
        }
        for row in try list("profileSharePath") {
            check("profileSharePath", .string(ShareText.profileSharePath(X.session(row["session"]))), row, key: "session")
        }
        for row in try list("inSpace") {
            let r = row["record"]?.objectValue
            check("inSpace", .bool(ShareText.inSpace(space: X.string(r, "space"), uri: X.string(r, "uri"))), row, key: "record")
        }
        for row in try list("shareableTracker") {
            check("shareableTracker", .bool(ShareText.shareableTracker(try X.record(row["tracker"], records: pool))), row, key: "tracker")
        }
        for row in try list("cleanMentions") {
            let mentions = (row["mentions"]?.arrayValue ?? []).map(X.mention)
            let got = ShareText.cleanMentions(mentions).map { JSONValue.object(["did": .string($0.did), "handle": .string($0.handle)]) }
            check("cleanMentions", .array(got), row, key: "mentions")
        }
        var emptyPairRows = 0
        for row in try list("challengeInvitePayload") {
            let a = try X.F.object(row["args"])
            let bare = a["bare"]?.boolValue ?? false
            let challenge = bare ? nil : try X.record(a["challenge"], records: pool, collection: TrackerCollection.challenge.nsid)
            let value = bare ? ChallengeValue(raw: a["challenge"]?.objectValue ?? [:]) : nil
            let got = ShareText.challengeInvitePayload(challenge: challenge, value: value, mentions: (a["mentions"]?.arrayValue ?? []).map(X.mention),
                                                       session: X.session(a["session"]), to: X.string(a, "to"), links: linksOf(row))
            check("challengeInvitePayload", X.json(got), row)
            // `emptyPairs`: the JS's link held `title=` or `subtitle=` with nothing after it, which the port leaves out
            // (06 Build corrections, unit 2o fixer round 1). The rest of the JS's link is the port's.
            if row["emptyPairs"]?.boolValue == true {
                emptyPairRows += 1
                let js = try #require(row["jsLink"]?.stringValue)
                let parts = js.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
                let kept = parts.count == 2 ? parts[1].split(separator: "&").filter { $0 != "title=" && $0 != "subtitle=" } : []
                rows.checkText(got?.link, "\(parts[0])?\(kept.joined(separator: "&"))", "challengeInvitePayload jsLink \(X.label(row))")
            }
        }
        #expect(emptyPairRows >= 5, "the rows with a list for a name or a description")
        for row in try list("reportSharePayload") {
            let a = try X.F.object(row["args"])
            let got = ShareText.reportSharePayload(title: X.string(a, "title"), widgetCount: a["widgetCount"]?.intValue ?? 0, session: X.session(a["session"]),
                                                   to: X.string(a, "to"),
                                                   dashboard: try X.record(a["dashboard"], records: pool, collection: TrackerCollection.dashboard.nsid),
                                                   links: linksOf(row))
            check("reportSharePayload", X.json(got), row)
        }
        for row in try list("widgetSharePayload") {
            let a = try X.F.object(row["args"])
            let h = a["headline"]?.objectValue
            let headline = h.map { (value: $0["value"]?.stringValue ?? "", unit: $0["unit"]?.stringValue, sublabel: $0["sublabel"]?.stringValue) }
            let got = ShareText.widgetSharePayload(heading: X.string(a, "heading"), headline: headline, session: X.session(a["session"]), to: X.string(a, "to"),
                                                   tracker: try X.record(a["tracker"], records: pool), links: linksOf(row))
            check("widgetSharePayload", X.json(got), row)
        }
        func answer(_ value: JSONValue?) throws -> SummaryAnswer? {
            guard let o = value?.objectValue else { return nil }
            return SummaryAnswer(tracker: try X.record(o["tracker"], records: pool), text: X.string(o, "text") ?? "",
                                 entries: try X.records(o["entries"], records: pool, collection: TrackerCollection.entry.nsid))
        }
        for row in try list("shareableAnswer") {
            check("shareableAnswer", .bool(ShareText.shareableAnswer(try answer(row["answer"]))), row, key: "answer")
        }
        for row in try list("fitPostLines") {
            let a = try X.F.object(row["args"])
            let got = ShareText.fitPostLines(head: X.string(a, "head") ?? "", lines: (a["lines"]?.arrayValue ?? []).compactMap(\.stringValue),
                                             tail: X.string(a, "tail") ?? "")
            check("fitPostLines", .string(got), row)
        }
        for row in try list("checkinSummaryPayload") {
            let a = try X.F.object(row["args"])
            let got = ShareText.checkinSummaryPayload(name: X.string(a, "name") ?? "Check-in", dateLabel: X.string(a, "dateLabel") ?? "",
                                                      answers: try (a["answers"]?.arrayValue ?? []).compactMap { try answer($0) },
                                                      streak: X.string(a, "streak") ?? "", session: X.session(a["session"]), to: X.string(a, "to"),
                                                      links: linksOf(row))
            check("checkinSummaryPayload", X.json(got), row)
        }
        for row in try list("referralInvitePayload") {
            let a = try X.F.object(row["args"])
            let got = ShareText.referralInvitePayload(session: X.session(a["session"]), to: X.string(a, "to") ?? "/", links: linksOf(row))
            check("referralInvitePayload", X.json(got), row)
        }
        rows.report("js-sharing-text.json")
        X.note("shareText", rows)
    }
}
