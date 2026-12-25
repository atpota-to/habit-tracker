// Every post's words, link and card (docs/ios/port/06-utils-social.md §5.17;
// scripts/check-sharing.mjs, en-GB at 20:20, and check-social-models.mjs's
// compose payloads). What must never be in one is asserted beside what is.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ShareTextTests {
    typealias B = SharingBench
    typealias T = ShareText

    static let links = B.links
    static let account = B.account
    static let alex = ShareSession(did: "did:plc:alex", handle: "alex.test")
    static let CH = "at://did:plc:mira/to.atpota.tracker.challenge/c1"

    static func answers() throws -> [SummaryAnswer] {
        [SummaryAnswer(tracker: try account.tracker("Water"), text: "8 of 8"),
         SummaryAnswer(tracker: try account.tracker("Stretch"), text: "Done"),
         SummaryAnswer(tracker: try account.tracker("Mood"), text: "Good"),
         SummaryAnswer(tracker: try account.tracker("Run"), text: "5.9 km"),
         SummaryAnswer(tracker: B.pulse, text: "52 bpm")]
    }
    static func summary(_ answers: [SummaryAnswer], name: String = "Evening check-in", day: String = "", streak: String = "",
                        session: ShareSession? = B.session) -> SharePayload? {
        T.checkinSummaryPayload(name: name, dateLabel: day, answers: answers, streak: streak, session: session, links: links)
    }
    static func value(_ json: JSONObject) -> ChallengeValue { ChallengeValue(raw: json) }
    static func ref(_ uri: String, _ json: JSONObject, space: String? = nil) -> ChallengeRef {
        RepoRecord(uri: uri, rkey: "c1", collection: "\(B.NS).challenge", space: space, value: json)
    }

    // MARK: What may be shared

    @Test("only a public tracker in your own repo") func shareable() throws {
        #expect(T.shareableTracker(try Self.account.tracker("Run")))
        #expect(!T.shareableTracker(try Self.account.tracker("Mood")))
        #expect(!T.shareableTracker(B.pulse))
        var byUri = B.pulse
        byUri.space = nil
        #expect(!T.shareableTracker(byUri))
        #expect(!T.shareableTracker(nil))
        #expect(!T.shareableTracker(FriendsBench.record("number", "n", [:])))
    }

    // MARK: A check-in's summary

    @Test("a summary: the public answers, the rest named as left out") func publicAnswers() throws {
        let p = try #require(Self.summary(try Self.answers()))
        #expect(p.message == "Evening check-in done.\nWater: 8 of 8\nStretch: Done\nRun: 5.9 km")
        #expect(B.words(p).firstMatch(of: /Mood|Good|pulse|52 bpm/) == nil)
        #expect(p.omitted == ["Mood", "Resting pulse"])
        #expect(p.kind == .log && p.embed?.uri == p.link && p.mentions == nil && p.omittedAll == nil)
        #expect(p.embed?.title == "Evening check-in · [App name]")
        #expect(p.embed?.description == "Water, Stretch, Run. \(B.tagline)")
        let q = B.params(p.link)
        #expect(p.link.hasPrefix("/s?"))
        #expect(q["ref"] == "alexrivera.bsky.social" && q["to"] == "/profile/alexrivera.bsky.social")
        #expect(q["title"] == "Evening check-in" && q["subtitle"] == "Water · Stretch · Run")
        let og: [(String, String?)] = [("kind", "log"), ("title", "Evening check-in"), ("subtitle", "Water · Stretch · Run"),
                                       ("handle", "alexrivera.bsky.social")]
        #expect(p.ogImageUrl == Self.links.ogImageURL(og))
        #expect(p.link == Self.links.shareURL(og + [("to", "/profile/alexrivera.bsky.social")], ref: "alexrivera.bsky.social"))
        let byDid = B.params(try #require(Self.summary(try Self.answers(), session: ShareSession(did: B.ME))).link)
        #expect(byDid["ref"] == B.ME && byDid["to"] == "/profile/\(B.ME)")
    }

    @Test("nothing public: the check-in alone; nothing answered: nothing") func nothingPublic() throws {
        let mood = SummaryAnswer(tracker: try Self.account.tracker("Mood"), text: "Good"), run = try Self.account.tracker("Run")
        let p = try #require(Self.summary([mood], streak: "24 days"))
        #expect(p.message == "Evening check-in done.\nCheck-in streak: 24 days.")
        #expect(p.omittedAll == true && p.omitted == ["Mood"] && B.words(p).firstMatch(of: /Mood|Good/) == nil)
        #expect(p.embed?.description == B.tagline)
        #expect(B.params(p.link)["subtitle"] == nil)
        #expect(ShareCompose.composerPrivacy(payload: p) == "Bluesky posts are public, so your answers are left out.")
        let space = try #require(Self.summary([SummaryAnswer(tracker: B.pulse, text: "52")]))
        #expect(space.omittedAll == true && B.words(space).firstMatch(of: /pulse|52/) == nil)
        #expect(Self.summary([]) == nil)
        #expect(Self.summary([SummaryAnswer(tracker: run, text: "  ")]) == nil)
        #expect(Self.summary([SummaryAnswer(tracker: nil, text: "Done")]) == nil)
    }

    @Test("an entry moved off your profile on its own stays out") func offEntry() throws {
        func entry(_ visibility: String) -> EntryRef { FriendsBench.record("entry", "x", ["visibility": .string(visibility)]) }
        let run = SummaryAnswer(tracker: try Self.account.tracker("Run"), text: "5.9 km", entries: [entry("unlisted")])
        let water = SummaryAnswer(tracker: try Self.account.tracker("Water"), text: "8 of 8", entries: [entry("public")])
        let p = try #require(Self.summary([run, water]))
        #expect(p.message == "Evening check-in done.\nWater: 8 of 8")
        #expect(p.omitted == ["Run"])
        #expect(!T.shareableAnswer(run))
        #expect(T.shareableAnswer(SummaryAnswer(tracker: run.tracker, text: "5.9 km")))
        #expect(!T.shareableAnswer(nil))
    }

    @Test("an earlier day, and the streak only when given") func earlierDay() throws {
        let run = SummaryAnswer(tracker: try Self.account.tracker("Run"), text: "6.1 km")
        #expect(Self.summary([run], day: "Saturday 17 October", streak: "24 days")?.message
            == "Evening check-in, Saturday 17 October.\nRun: 6.1 km\nCheck-in streak: 24 days.")
        #expect(Self.summary([run])?.message.lowercased().contains("streak") == false)
        #expect(Self.summary([run], name: " ")?.message == "Check-in done.\nRun: 6.1 km")
    }

    @Test("a post holds 300; the rest are counted and the streak stays") func fits() throws {
        let many = (1 ... 12).map { i in
            SummaryAnswer(tracker: FriendsBench.record("number", "t\(i)", ["name": .string("Tracker number \(i)"), "visibility": "public"]),
                          text: String(repeating: "x", count: 80))
        }
        let message = try #require(Self.summary(many, streak: "24 days")).message
        #expect(message.unicodeScalars.count <= RichText.postMaxGraphemes)
        #expect(RichText.postBudget(message, mentionHandles: []).used <= RichText.postMaxGraphemes)
        let lines = message.components(separatedBy: "\n"), answers = lines.filter { $0.hasPrefix("Tracker number") }
        let more = try #require(message.firstMatch(of: /And (\d+) more\./).flatMap { Int($0.1) })
        #expect(answers.count + more == 12)
        #expect(answers.allSatisfy { $0.components(separatedBy: ": ")[1].unicodeScalars.count == T.summaryAnswerMax })
        #expect(message.hasSuffix("Check-in streak: 24 days."))

        #expect(T.fitPostLines(head: "H", lines: ["a", "b"], tail: "T") == "H\na\nb\nT")
        let long = ["x", "y", "z"].map { String(repeating: $0, count: 200) }
        #expect(T.fitPostLines(lines: long) == "\(long[0])\nAnd 2 more.")
        #expect(T.fitPostLines(lines: []) == "")
    }

    // MARK: Invites

    @Test("the plain invite carries your name") func invite() throws {
        let p = try #require(T.referralInvitePayload(session: B.session, links: Self.links))
        #expect(p.kind == .invite && p.message == T.referralInviteText())
        #expect(p.message == "I’m tracking my habits and goals on [App name], an open app in the Atmosphere where your data stays yours.")
        #expect(p.link == "/s?kind=referral&title=Join+%40alexrivera.bsky.social+on+%5BApp+name%5D"
            + "&subtitle=Check+in+once+or+twice+a+day.+Track+anything.&handle=alexrivera.bsky.social&to=%2F&ref=alexrivera.bsky.social")
        #expect(p.embed == T.inviteCardEmbed(link: p.link, handle: "alexrivera.bsky.social"))
        #expect(p.embed?.title == "Join @alexrivera.bsky.social on [App name]")
        #expect(p.embed?.description == "\(B.tagline) \(B.yours)")
        let byDid = try #require(T.referralInvitePayload(session: ShareSession(did: B.ME), links: Self.links))
        #expect(byDid.embed?.title == "Join on [App name]")
        #expect(B.params(byDid.link)["ref"] == B.ME && B.params(byDid.link)["title"] == "Join me on [App name]")
        let at = T.referralInvitePayload(session: ShareSession(did: B.ME, handle: "@alex.test"), links: Self.links)
        #expect(B.params(at?.link ?? "")["ref"] == "alex.test")
        #expect(T.referralInvitePayload(session: nil, links: Self.links) == nil)
        #expect(T.referralInvitePayload(session: ShareSession(), links: Self.links) == nil)
    }

    static let autumn: JSONObject = ["name": "Autumn kilometres", "description": "Most km in October.", "substrate": "number",
                                     "goal": ["type": "reach"], "template": ["unit": "km"]]

    @Test("a challenge's invite: its words, card, link and who it mentions") func challengeInvite() throws {
        let mentions: [ComposeMention?] = [ComposeMention(did: "did:plc:mira", handle: "mira.test"),
                                           ComposeMention(did: "did:plc:nohandle", handle: ""), nil]
        let p = try #require(T.challengeInvitePayload(challenge: Self.ref(Self.CH, Self.autumn), mentions: mentions, session: Self.alex,
                                                      links: Self.links, viewer: B.metric))
        #expect(p.kind == .challenge)
        #expect(p.message == "I started a challenge on [App name]: “Autumn kilometres”. Come compete for the most km.")
        #expect(p.mentions == [Mention(did: "did:plc:mira", handle: "mira.test")])
        #expect(p.embed?.title == "Autumn kilometres · [App name]" && p.embed?.description == "Most km in October." && p.embed?.uri == p.link)
        let og: [(String, String?)] = [("kind", "challenge"), ("title", "Autumn kilometres"), ("subtitle", "Most km in October."),
                                       ("handle", "alex.test")]
        let page = "/profile/did:plc:mira/to.atpota.tracker.challenge/c1"
        #expect(p.link == Self.links.shareURL(og + [("to", page)], ref: "alex.test"))
        #expect(p.ogImageUrl == Self.links.ogImageURL(og))
        #expect(p.subject == Self.CH)
        #expect(p.link.firstMatch(of: /to=%2Fchallenges|to=%2Finsights/) == nil)
        #expect(T.challengeInvitePayload(challenge: Self.ref(Self.CH, Self.autumn), to: "/challenges", links: Self.links, viewer: B.metric)?
            .link.contains("to=%2Fchallenges") == true)
        #expect(T.challengeSharePath(uri: Self.CH) == page)
        #expect(T.challengeSharePath(uri: nil) == "/friends/groups")
        #expect(T.challengeSharePath(uri: "at://did:plc:me/space/to.atpota.tracker.group/g1/did:plc:mira/to.atpota.tracker.challenge/c2")
            == "/friends/groups")

        let bare = try #require(T.challengeInvitePayload(challenge: nil, value: Self.value(["substrate": "number", "goal": ["type": "streak"]]),
                                                         links: Self.links, viewer: B.metric))
        #expect(bare.message.contains("“a challenge”") && bare.message.contains("the longest streak"))
        #expect(bare.embed?.title == "Challenge · [App name]")
        #expect(bare.embed?.description == "Join this challenge and track together in the Atmosphere.")
        #expect(bare.subject == nil)
        #expect(!B.everything(p).lowercased().contains("league") && !B.everything(bare).lowercased().contains("league"))

        // The older words, still exported.
        #expect(p.message == T.challengeInviteText(challengeName: "Autumn kilometres", unit: "km", goalType: "reach")
            .replacingOccurrences(of: "a league", with: "a challenge"))
        #expect(p.embed == T.challengeCardEmbed(link: p.link, challengeName: "Autumn kilometres", description: "Most km in October."))
        #expect(T.challengeInviteText(challengeName: nil, unit: nil, goalType: nil)
            == "I started a league on [App name]: “a league”. Come compete for the top spot.")
        #expect(T.challengeInviteText(challengeName: "X", unit: "km", goalType: "limit").hasSuffix("Come compete for staying under the cap."))
        let legacy = T.challengeCardEmbed(link: "/s", challengeName: nil, description: nil)
        #expect(legacy?.title == "League · [App name]" && legacy?.description == "Join this league and track together in the Atmosphere.")
    }

    @Test("a measured challenge's invite is in the inviter's units") func challengeUnits() {
        let measured: JSONObject = ["name": "Autumn kilometres", "substrate": "number", "goal": ["type": "reach"],
                                    "template": ["dimension": "distance", "unit": "m", "scale": 3]]
        func message(_ v: UnitsViewer) -> String? {
            T.challengeInvitePayload(challenge: Self.ref(Self.CH, measured), links: Self.links, viewer: v)?.message
        }
        #expect(message(B.imperial)?.hasSuffix("Come compete for the most mi.") == true)
        #expect(message(B.metric)?.hasSuffix("Come compete for the most km.") == true)
    }

    @Test("never for a challenge in a space; mentions once each") func challengeInSpace() throws {
        let autumn = try #require(Self.account.challenges.first { $0.value["name"] == "Autumn kilometres" })
        let mentions: [ComposeMention?] = [ComposeMention(did: B.MIRA, handle: "@mira.test"), ComposeMention(did: B.MIRA, handle: "mira.test"),
                                           ComposeMention(did: "did:plc:x", handle: ""), nil]
        let p = T.challengeInvitePayload(challenge: autumn, mentions: mentions, session: B.session, links: Self.links, viewer: B.metric)
        #expect(p?.mentions == [Mention(did: B.MIRA, handle: "mira.test")])
        #expect(p?.subject == autumn.uri)
        let group = "at://\(B.ME)/space/to.atpota.tracker.group/g1/\(B.ME)/to.atpota.tracker.challenge/c1"
        #expect(T.challengeInvitePayload(challenge: Self.ref(group, autumn.value), session: B.session, links: Self.links, viewer: B.metric) == nil)
        var spaced = autumn
        spaced.space = B.SPACE
        #expect(T.challengeInvitePayload(challenge: spaced, session: B.session, links: Self.links, viewer: B.metric) == nil)
        #expect(T.cleanMentions([ComposeMention(did: "a", handle: " @x "), ComposeMention(did: "a", handle: "y"),
                                 ComposeMention(did: "b", handle: "@"), ComposeMention(did: "c", handle: "z")])
            == [Mention(did: "a", handle: "@x"), Mention(did: "c", handle: "z")])
    }

    // MARK: Boards and charts

    @Test("a board by name and a chart by its headline") func reportAndWidget() throws {
        let r = try #require(T.reportSharePayload(title: "Autumn", widgetCount: 3, session: Self.alex, links: Self.links))
        let og: [(String, String?)] = [("kind", "log"), ("title", "Autumn"), ("subtitle", "3 charts"), ("handle", "alex.test")]
        let link = Self.links.shareURL(og + [("to", "/profile/alex.test")], ref: "alex.test")
        #expect(r == SharePayload(kind: .log, message: "Autumn (3 charts)", embed: T.widgetCardEmbed(link: link, title: "Autumn", valueText: "3 charts"),
                                  link: link, ogImageUrl: Self.links.ogImageURL(og)))
        #expect(T.reportSharePayload(title: nil, links: Self.links)?.message == "Untitled board (0 charts)")
        let one = T.reportSharePayload(title: "B", widgetCount: 1, links: Self.links)
        #expect(one?.link == "/s?kind=log&title=B&subtitle=1+chart&to=%2F")
        #expect(one?.embed?.title == "B · [App name]" && one?.embed?.description == "1 chart · \(B.tagline)")
        var weekly = Self.account.weekly
        weekly.space = B.SPACE
        #expect(T.reportSharePayload(title: "B", dashboard: weekly, links: Self.links) == nil)

        let w = try #require(T.widgetSharePayload(heading: "Run", headline: ("22.6", "km", "this week"), session: ShareSession(did: "did:plc:alex"),
                                                  links: Self.links))
        let wog: [(String, String?)] = [("kind", "log"), ("title", "Run"), ("value", "22.6 km"), ("subtitle", "this week"), ("handle", nil)]
        let wlink = Self.links.shareURL(wog + [("to", "/profile/did:plc:alex")], ref: "did:plc:alex")
        #expect(w == SharePayload(kind: .log, message: "Run: 22.6 km (this week)", embed: T.widgetCardEmbed(link: wlink, title: "Run", valueText: "22.6 km"),
                                  link: wlink, ogImageUrl: Self.links.ogImageURL(wog)))
        #expect(T.widgetSharePayload(heading: "Run", headline: nil, links: Self.links) == nil)
        let mood = try Self.account.tracker("Mood"), run = try Self.account.tracker("Run")
        let average: (value: String, unit: String?, sublabel: String?) = ("3.3", nil, "average, last 30 days")
        #expect(T.widgetSharePayload(heading: "Mood", headline: average, session: B.session, tracker: mood, links: Self.links) == nil)
        #expect(T.widgetSharePayload(heading: "Pulse", headline: average, session: B.session, tracker: B.pulse, links: Self.links) == nil)
        let p = T.widgetSharePayload(heading: "Run", headline: ("14.1", "km", nil), session: B.session, tracker: run, links: Self.links)
        #expect(p?.message == "Run: 14.1 km" && p?.subject == run.uri)

        #expect(T.widgetPostText(title: nil, valueText: nil, sublabel: nil) == "My progress")
        #expect(T.widgetPostText(title: "Run", valueText: "5 km", sublabel: nil) == "Run: 5 km")
        #expect(T.widgetPostText(title: "Run", valueText: nil, sublabel: "s") == "Run (s)")
        let bare = T.widgetCardEmbed(link: "/s", title: nil, valueText: nil), full = T.widgetCardEmbed(link: "/s", title: "Run", valueText: "5 km")
        #expect(bare?.title == "My progress · [App name]" && bare?.description == B.tagline)
        #expect(full?.title == "Run · [App name]" && full?.description == "5 km · \(B.tagline)")
    }

    @Test("where a link lands: a public permalink, your profile, else Home") func paths() {
        #expect(T.recordSharePath("at://did:plc:a/to.atpota.tracker.number/r") == "/profile/did:plc:a/to.atpota.tracker.number/r")
        #expect(T.recordSharePath(B.pulse.uri) == nil)
        #expect(T.recordSharePath(nil) == nil)
        #expect(T.recordSharePath("at://did:plc:a/x") == nil)
        #expect(T.profileSharePath(ShareSession(handle: "@a.b")) == "/profile/a.b")
        #expect(T.profileSharePath(ShareSession(did: "did:x")) == "/profile/did:x")
        #expect(T.profileSharePath(nil) == "/")
        #expect(T.groupsPath == "/friends/groups" && T.boardPath == "/trackers/board")
    }

    // MARK: An accountability post

    static func accountability(_ name: String, _ substrate: String, _ event: ShareEvent = .log, _ figure: ShareFigure = .init(),
                               share: ShareConfig? = nil, handle: String? = nil, ref: String? = nil)
        -> (message: String, embed: ExternalEmbed?, link: String, ogImageUrl: String) {
        T.accountabilityPost(name: name, substrate: substrate, event: event, figure: figure, share: share, handle: handle, ref: ref, links: links)
    }

    @Test("Include the figure off leaves every figure out") func nameOnly() {
        let nameOnly = ShareConfig(raw: ["includeStreak": false]), me = B.session.handle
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
            let p = Self.accountability(name, substrate, event, figure, share: nameOnly, handle: me, ref: me)
            #expect(p.message == message)
            #expect(((p.embed?.title ?? "") + (p.embed?.description ?? "")).firstMatch(of: /\d/) == nil)
            #expect(B.params(p.link)["value"] == nil && !p.ogImageUrl.contains("value="))
        }
        let headed = ShareConfig(raw: ["includeStreak": false, "message": "Keeping myself honest."])
        #expect(Self.accountability("Weight", "number", .log, ShareFigure(valueText: "82.4 kg"), share: headed).message
            == "Keeping myself honest.\nLogged Weight")
    }

    @Test("an accountability post's link, card and picture") func accountabilityLinks() {
        let p = Self.accountability("Run", "number", .streak, ShareFigure(streak: 7), handle: "alex.test", ref: "@alex.test")
        let query = "kind=streak&title=Run&handle=alex.test&subtitle=Public+accountability+in+the+Atmosphere&value=7&unit=days"
        #expect(p.message == "7-day streak on Run.")
        #expect(p.link == "/s?\(query)&to=%2F&ref=alex.test")
        #expect(p.ogImageUrl == "/api/og?\(query)")
        #expect(p.embed?.title == "7-day streak: Run" && p.embed?.description == "\(B.tagline) \(B.yours)")
        let blank = Self.accountability("  ", "time", .log, ShareFigure(valueText: "1h 30m", streak: 3))
        #expect(blank.message == "1h 30m of    today · 3-day streak")
        #expect(blank.embed?.title == "   · [App name]" && blank.embed?.description == "1h 30m · \(B.tagline)")
        #expect(B.params(blank.ogImageUrl)["title"] == "My tracker")
        #expect(!blank.link.contains("route=") && !blank.ogImageUrl.contains("route="))
    }

    @Test("the words of a log, by kind and event") func logWords() {
        func post(_ name: String? = "Run", _ kind: String? = nil, _ value: String? = nil, streak: Int? = nil, note: String? = nil,
                  custom: String? = nil, include: Bool = true, event: ShareEvent = .log, period: String = "", total: Bool = false) -> String {
            T.logPostText(trackerName: name, kind: kind, valueText: value, streak: streak, note: note, custom: custom, includeStreak: include,
                          event: event, period: period, total: total)
        }
        #expect(post(nil) == "Logged my tracker")
        #expect(post("Run", nil, "5 km") == "Logged Run: 5 km")
        #expect(post("Run", nil, "5 km", streak: 3) == "Logged Run: 5 km · 3-day streak")
        #expect(post("Run", nil, "5 km", streak: 1) == "Logged Run: 5 km")
        #expect(post("Run", nil, "5 km", period: "this week") == "Run this week: 5 km")
        #expect(post("Run", nil, "5 km", streak: 4, total: true) == "Run so far: 5 km · 4-day streak")
        #expect(post("Run", streak: 4) == "Logged Run · 4-day streak")
        #expect(post(event: .goal) == "Hit my goal on Run.")
        #expect(post("Run", nil, "20 km", event: .goal, period: "this week") == "Hit my goal on Run this week: 20 km.")
        #expect(post("Run", nil, "9 km", event: .record, period: "this week") == "New best on Run: 9 km.")
        #expect(post(streak: 7, event: .streak) == "7-day streak on Run.")
        #expect(post(event: .streak) == "Kept my streak going on Run.")
        #expect(post("Read", "time", "1h 30m", streak: 2) == "1h 30m of Read today · 2-day streak")
        #expect(post("Read", "time") == "Logged time on Read today")
        #expect(post("Garden", "list", note: "  Garlic\n in  ") == "New entry in Garden: “Garlic in”")
        #expect(post("Garden log", "list", note: "Garlic in") == "New entry in Garden log: “Garlic in”")
        #expect(post("Garden", "list") == "New entry in Garden")
        #expect(post("Garden", "list", note: String(repeating: "x", count: 150)).utf16.count == 163)
        #expect(post("Shed", "project", "50% complete") == "Milestone done on Shed (50% complete).")
        #expect(post("Shed", "project") == "Milestone done on Shed.")
        #expect(post("Run", nil, "5 km", custom: "  Honest.  ") == "Honest.\nLogged Run: 5 km")
        #expect(post("Run", nil, "5 km", custom: "  ") == "Logged Run: 5 km")
        #expect(post("Weight", "number", "82.4 kg", include: false) == "Logged Weight")
        #expect(post("Weight", "number", "82.4 kg") == "Logged Weight: 82.4 kg")
    }

    @Test("a log's card, by event") func logCard() {
        func card(_ name: String?, _ value: String? = nil, streak: Int? = nil, event: ShareEvent = .log, period: String = "",
                  nameOnly: Bool = false) -> [String?] {
            let e = T.logCardEmbed(link: "/s", trackerName: name, event: event, valueText: value, streak: streak, period: period, nameOnly: nameOnly)
            return [e?.title, e?.description]
        }
        #expect(card("Run", "5 km") == ["Run · [App name]", "5 km · \(B.tagline)"])
        #expect(card(nil, "5 km", event: .goal, period: "this week") == ["Goal reached: My tracker", "5 km this week · \(B.tagline)"])
        #expect(card("Run", event: .record) == ["Personal record: Run", "\(B.tagline) \(B.yours)"])
        #expect(card("Run", streak: 7, event: .streak)[0] == "7-day streak: Run")
        #expect(card("Run", streak: 7, event: .streak, nameOnly: true)[0] == "Streak: Run")
    }

    // MARK: A form's line

    static func line(_ t: TrackerRef, _ rows: [EntryRef], _ viewer: UnitsViewer = B.metric) -> String {
        T.datasetShareLine(t, rows: rows, locale: Units.enUS, viewer: viewer)
    }

    @Test("a form's rows by the public naming column") func datasetNames() throws {
        let strength = try Self.account.tracker("Strength"), rows = B.lastDay(try Self.account.entries("Strength"))
        #expect(rows.count >= 2)
        let own = rows.compactMap { $0.value["fields"]?.arrayValue?.first { $0.objectValue?["key"] == "exercise" }?.objectValue?["text"]?.stringValue }
        var names: [String] = []
        for name in own where !names.contains(name) { names.append(name) }
        let before = names.joined(separator: ", ")
        #expect(before.firstMatch(of: /Squat|Bench|Deadlift|Press|Row/) != nil)
        #expect(Self.line(strength, rows) == before)
        let others = B.columns(strength, ["weight": "unlisted", "reps": "private"])
        #expect(Self.line(others, try rows.map { try B.parted($0, others, ["reps"]) }) == before)
        var unnamed = strength
        unnamed.value["fields"] = .array((strength.value["fields"]?.arrayValue ?? []).filter { $0.objectValue?["type"] != "text" })
        #expect(Self.line(unnamed, Array(rows.prefix(2))) == "Row 1, Row 2")
        #expect(Self.line(strength, []) == "")

        // Off your profile or private: how many rows, and no name anywhere.
        for visibility in ["unlisted", "private"] {
            let t = B.columns(strength, ["exercise": visibility])
            let mine = visibility == "private" ? try rows.map { try B.parted($0, t, ["exercise"]) } : rows
            #expect(visibility == "unlisted" || mine.allSatisfy { $0.part != nil })
            #expect(Self.line(t, mine) == "\(rows.count) rows")
            #expect(Self.line(t, Array(mine.prefix(1))) == "1 row")
            let p = Self.summary([SummaryAnswer(tracker: t, text: Self.line(t, mine), entries: mine),
                                  SummaryAnswer(tracker: try Self.account.tracker("Run"), text: "5.9 km")])
            #expect(p?.message == "Evening check-in done.\nStrength: \(rows.count) rows\nRun: 5.9 km")
            #expect(names.allSatisfy { !B.everything(p).contains($0) } && !B.everything(p).contains("/space/"))
        }
        // Made public after its rows were written: the names are in the parts.
        let flipped = try rows.map { try B.parted($0, strength, ["exercise"]) }
        #expect(flipped.allSatisfy { $0.value["fields"]?.arrayValue?.contains { $0.objectValue?["key"] == "exercise" } == true })
        #expect(Self.line(strength, flipped) == rows.indices.map { "Row \($0 + 1)" }.joined(separator: ", "))
    }

    static let TEN: [JSONObject] = [["key": "distance", "value": 10_200_000], ["key": "moving", "value": 3130], ["key": "hr", "value": 148]]
    static let FIVE: [JSONObject] = [["key": "distance", "value": 5_000_000], ["key": "moving", "value": 1500], ["key": "hr", "value": 151]]

    static func workout(_ sport: String = "run", _ visible: [String: String] = [:], routes: String? = nil, name: String = "Running",
                        color: String = "brick") throws -> TrackerRef {
        try FriendsBench.workout(B.ME, sport, name, visible, routes: routes, color: color)
    }
    static func row(_ t: TrackerRef, _ rkey: String, _ list: [JSONObject] = TEN, route: RouteValue? = nil) -> EntryRef {
        FriendsBench.workoutRow(t, rkey, list, route: route)
    }

    @Test("a workout says how far, in its sport's past") func workoutLine() throws {
        let run = try Self.workout(), ten = Self.row(run, "3kw1"), five = Self.row(run, "3kw2", Self.FIVE)
        #expect(Self.line(run, [ten]) == "Ran 10.2 km in 52:10")
        #expect(Self.line(run, [ten, five]) == "Ran 15.2 km across 2 runs")
        #expect(Self.line(run, [ten, Self.row(run, "3kw2", Array(Self.FIVE.dropFirst()))]) == "Ran 10.2 km across 2 runs")
        #expect(Self.line(run, [Self.row(run, "3kw1", Array(Self.TEN.dropFirst()))]) == "1 run")
        #expect(Self.line(run, [Self.row(run, "3kw1", Array(Self.TEN.prefix(1)))]) == "Ran 10.2 km")
        #expect(Self.line(run, []) == "")
        let swim = try Self.workout("swim"), ride = try Self.workout("ride")
        #expect(Self.line(swim, [Self.row(swim, "3kw3", [["key": "distance", "value": 1_500_000], ["key": "moving", "value": 1680]])])
            == "Swam 1,500 m in 28:00")
        #expect(Self.line(ride, [Self.row(ride, "3kw4", [["key": "distance", "value": 24_300_000], ["key": "moving", "value": 3600]])])
            == "Rode 24.3 km in 1:00:00")
        var kayak = run
        kayak.value["sport"] = "kayak"
        #expect(Self.line(kayak, [ten]) == "10.2 km · 52:10 · 5:07 /km")
        #expect(Self.line(kayak, [ten, five]) == "15.2 km across 2 workouts")
        #expect(Self.line(run, [ten], B.imperial) == "Ran 6.34 mi in 52:10")
    }

    @Test("a workout posts only what is public") func workoutPrivacy() throws {
        func two(_ t: TrackerRef) -> [EntryRef] { [Self.row(t, "3kw1"), Self.row(t, "3kw2", Self.FIVE)] }
        let unlisted = try Self.workout("run", ["moving": "unlisted"])
        #expect(Self.line(unlisted, [Self.row(unlisted, "3kw1")]) == "Ran 10.2 km")
        let moving = try Self.workout("run", ["moving": "private"]), mine = try two(moving).map { try B.parted($0, moving, ["moving"]) }
        #expect(Self.line(moving, Array(mine.prefix(1))) == "Ran 10.2 km")
        for visibility in ["unlisted", "private"] {
            let t = try Self.workout("run", ["distance": visibility])
            let rows = visibility == "private" ? try two(t).map { try B.parted($0, t, ["distance"]) } : two(t)
            #expect(Self.line(t, rows) == "2 runs")
            #expect(Self.line(t, Array(rows.prefix(1))) == "1 run")
        }
        let run = try Self.workout()
        var spaced = run
        spaced.space = B.SPACE
        #expect(Self.line(spaced, two(run)) == "2 runs")
        // Distance made public after rows were written: they are in the parts.
        #expect(Self.line(run, try two(run).map { try B.parted($0, run, ["distance"]) }) == "2 runs")
        let p = Self.summary([SummaryAnswer(tracker: moving, text: Self.line(moving, mine), entries: mine)])
        #expect(p?.message == "Evening check-in done.\nRunning: Ran 15.2 km across 2 runs")
        #expect(B.everything(p).firstMatch(of: /52:10|25:00|148|151|bpm|\/space\//) == nil)
    }

    // MARK: Routes on the card

    /// One answer as the summary builds it: the route only when exactly one of
    /// its rows carries a public one.
    static func routed(_ t: TrackerRef, _ rows: [EntryRef]) -> SummaryAnswer {
        let routes = rows.compactMap { FieldPrivacy.broadcastRoute(t, $0)?.polyline }
        return SummaryAnswer(tracker: t, text: line(t, rows), entries: rows, route: routes.count == 1 ? routes[0] : nil)
    }

    @Test("one public route goes on the card and the link, coarse, with its colour") func publicRoute() throws {
        let run = try Self.workout(routes: "public"), water = SummaryAnswer(tracker: try Self.account.tracker("Water"), text: "8 of 8")
        let p = try #require(Self.summary([water, Self.routed(run, [Self.row(run, "3kwr1", route: FriendsBench.PUBLIC_ROUTE)])]))
        let want = try #require(AppLinks.ogRouteParam(FriendsBench.PUBLIC_LINE))
        #expect(want.utf16.count <= WorkoutRoute.ogMaxChars)
        for url in [p.link, p.ogImageUrl] {
            #expect(B.params(url)["route"] == want && B.params(url)["color"] == "brick")
        }
        #expect(p.message == "Evening check-in done.\nWater: 8 of 8\nRunning: Ran 10.2 km in 52:10")
        #expect(!B.words(p).contains(want) && !B.words(p).contains(FriendsBench.PUBLIC_LINE))
        let points = WorkoutRoute.decodePolyline(want, precision: 4)
        #expect(points.count >= 2 && points.count <= 80)
        #expect(WorkoutRoute.encodePolyline(points, precision: 4) == want)
        let ends = [FriendsBench.LOOP.first!, FriendsBench.LOOP.last!]
        #expect(points.allSatisfy { q in ends.allSatisfy { WorkoutRoute.haversine(q, $0) >= Double(WorkoutRoute.trimMetres) } })
    }

    @Test("a private route, a space, off your profile, or two: none anywhere") func noRoute() throws {
        let publicLine = FriendsBench.PUBLIC_LINE, privateLine = try #require(FriendsBench.PRIVATE_ROUTE.polyline)
        func none(_ answers: [SummaryAnswer], _ why: Comment) throws {
            let p = try #require(Self.summary(answers), why)
            for url in [p.link, p.ogImageUrl] { #expect(B.params(url)["route"] == nil && B.params(url)["color"] == nil, why) }
            #expect(!B.everything(p).contains(publicLine) && !B.everything(p).contains(privateLine), why)
        }
        func handed(_ t: TrackerRef, _ rows: [EntryRef]) -> SummaryAnswer {
            var a = Self.routed(t, rows)
            a.route = publicLine
            return a
        }
        let hidden = try Self.workout(routes: "private"), off = try Self.workout(), shown = try Self.workout(routes: "public")
        let joined = try FriendsBench.joined(Self.row(hidden, "3kwr2"), hidden, fields: [], route: FriendsBench.PRIVATE_ROUTE)
        #expect(joined.part?.value["route"] != nil && Self.routed(hidden, [joined]).route == nil)
        try none([Self.routed(hidden, [joined])], "a private route")
        try none([handed(hidden, [joined])], "routes private, a route passed anyway")
        try none([handed(off, [Self.row(off, "3kwr3")])], "routes off, a route passed anyway")
        #expect(Self.routed(hidden, [Self.row(hidden, "3kwr4", route: FriendsBench.PUBLIC_ROUTE)]).route == nil)
        var spaced = shown
        spaced.uri = "\(B.SPACE)/\(B.ME)/to.atpota.tracker.dataset/run"
        spaced.space = B.SPACE
        try none([handed(spaced, [Self.row(shown, "3kwr5")])], "a tracker in a space")
        var unlisted = shown
        unlisted.value["visibility"] = "unlisted"
        try none([Self.routed(unlisted, [Self.row(unlisted, "3kwr6", route: FriendsBench.PUBLIC_ROUTE)])], "a tracker off your profile")
        var moved = Self.row(shown, "3kwr7", route: FriendsBench.PUBLIC_ROUTE)
        moved.value["visibility"] = "unlisted"
        try none([Self.routed(shown, [moved])], "an entry moved off your profile")
        let ride = try Self.workout("ride", routes: "public", name: "Cycling", color: "slate")
        try none([Self.routed(shown, [Self.row(shown, "3kwr8", route: FriendsBench.PUBLIC_ROUTE)]),
                  Self.routed(ride, [Self.row(ride, "3kwr9", route: FriendsBench.PUBLIC_ROUTE)])], "two routed answers")
        #expect(Self.routed(shown, [Self.row(shown, "3kwra", route: FriendsBench.PUBLIC_ROUTE),
                                    Self.row(shown, "3kwrb", Self.FIVE, route: FriendsBench.PUBLIC_ROUTE)]).route == nil)
        #expect(Self.routed(shown, [Self.row(shown, "3kwrc", route: FriendsBench.PRIVATE_ROUTE)]).route == nil)

        // No route on the row: the payload of a workout with routes off.
        let water = SummaryAnswer(tracker: try Self.account.tracker("Water"), text: "8 of 8")
        #expect(Self.summary([water, Self.routed(shown, [Self.row(shown, "3kwrd")])]) == Self.summary([water, Self.routed(off, [Self.row(off, "3kwrd")])]))
        #expect(AppLinks.ogRouteParam("not a polyline!") == nil)
        #expect(AppLinks.ogRouteParam("") == nil)
    }

    @Test("no payload carries an em dash") func copy() throws {
        let payloads = [Self.summary(try Self.answers(), streak: "24 days"), T.referralInvitePayload(session: B.session, links: Self.links),
                        T.challengeInvitePayload(challenge: Self.ref(Self.CH, Self.autumn), session: Self.alex, links: Self.links, viewer: B.metric),
                        T.reportSharePayload(title: "Autumn", widgetCount: 3, session: Self.alex, links: Self.links)]
        for p in payloads {
            #expect(p != nil && !B.everything(p).contains("\u{2014}") && !B.everything(p).lowercased().contains("league"))
        }
    }
}
