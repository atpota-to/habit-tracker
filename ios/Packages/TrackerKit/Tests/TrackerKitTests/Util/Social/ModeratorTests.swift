// The moderator's controls (docs/ios/port/28-moderation.md §2): every answer
// of `src/utils/moderator.js`, read from `Fixtures/moderator.json`, which
// `ios/Tools/export-trackerkit-data.mjs` writes from that file. So a word
// changed on the web fails here until the Swift follows.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ModeratorTests {
    static let fixture: JSONObject = (try? TrackerJSON.decode(Fixtures.data("moderator.json")).objectValue) ?? [:]

    private static func rows(_ key: String) -> [JSONObject] { (fixture[key]?.arrayValue ?? []).compactMap(\.objectValue) }
    private static func text(_ v: JSONValue?) -> String? { v?.stringValue }
    private static func texts(_ v: JSONValue?) -> [String] { (v?.arrayValue ?? []).compactMap(\.stringValue) }

    private static func person(_ v: JSONValue?) -> PersonRef? {
        guard let o = v?.objectValue else { return nil }
        return PersonRef(did: text(o["did"]), handle: text(o["handle"]), name: text(o["name"]))
    }

    private static func target(_ v: JSONValue?) -> ReportTarget? {
        guard let o = v?.objectValue else { return nil }
        return ReportTarget(type: text(o["type"]) ?? "", did: text(o["did"]), uri: text(o["uri"]), collection: text(o["collection"]),
                            handle: text(o["handle"]), name: text(o["name"]), label: text(o["label"]))
    }

    private static let actions: [String: ModerationAction] = Dictionary(
        rows("actions").compactMap { ModerationAction(json: .object($0)) }.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })

    private static func id(_ v: JSONValue?) -> String? { v.flatMap(Moderator.idText) }

    /// A named list of standing actions, in the fixture's order (its nulls left out).
    private static let sets: [String: [ModerationAction]] = Dictionary(
        rows("standing").compactMap { row in
            text(row["name"]).map { ($0, (row["ids"]?.arrayValue ?? []).compactMap { id($0).flatMap { actions[$0] } }) }
        }, uniquingKeysWith: { first, _ in first })

    private static func row(_ v: JSONValue?) -> ModeratorRow? {
        guard let o = v?.objectValue else { return nil }
        return ModeratorRow(title: text(o["title"]) ?? "", subtitle: text(o["subtitle"]) ?? "", value: text(o["value"]) ?? "")
    }

    private static func choice(_ v: JSONValue) -> ModeratorChoice? {
        guard let o = v.objectValue, let key = text(o["key"]), let label = text(o["label"]) else { return nil }
        return ModeratorChoice(key: key, label: label, action: text(o["action"]), confirm: o["confirm"] == .bool(true), lift: id(o["lift"]))
    }

    // MARK: The fixture itself

    @Test func theFixtureIsWhole() {
        #expect(Self.fixture["source"]?.stringValue == "src/utils/moderator.js")
        let counts = ["people": 10, "addresses": 26, "may": 105, "subjects": 18, "actions": 14, "standing": 9, "choices": 810,
                      "unindexed": 18, "items": 6, "trackers": 4, "shown": 54, "confirms": 40, "done": 100, "standingWords": 7,
                      "failures": 15, "counts": 5, "reports": 14, "groups": 7, "groupRows": 14, "titles": 84, "excerptLines": 21,
                      "reportLines": 12, "logRows": 28, "canHide": 25, "feedback": 8, "probes": 24, "owners": 8, "already": 324]
        for (key, count) in counts { #expect(Self.fixture[key]?.arrayValue?.count == count, "\(key)") }
        #expect(Self.actions.count == 14)
        #expect(Self.sets.count == 9)
    }

    // MARK: Constants

    @Test func constants() {
        let c = Self.fixture["constants"]?.objectValue ?? [:]
        #expect(Self.texts(c["actions"]) == Moderator.actions)
        #expect(Self.texts(c["recordTypes"]) == Moderator.recordTypes)
        #expect(c["row"]?.stringValue == Moderator.row)
        let words = c["words"]?.objectValue ?? [:]
        #expect(words.count == 8)
        #expect(words["hide"]?.stringValue == Moderator.Words.hide)
        #expect(words["show"]?.stringValue == Moderator.Words.show)
        #expect(words["limit"]?.stringValue == Moderator.Words.limit)
        #expect(words["unlimit"]?.stringValue == Moderator.Words.unlimit)
        #expect(words["stop"]?.stringValue == Moderator.Words.stop)
        #expect(words["unstop"]?.stringValue == Moderator.Words.unstop)
        #expect(words["dismiss"]?.stringValue == Moderator.Words.dismiss)
        #expect(words["open"]?.stringValue == Moderator.Words.open)
        #expect((c["undoOf"]?.objectValue ?? [:]).compactMapValues(\.stringValue) == Moderator.undoOf)
        let views = (c["views"]?.arrayValue ?? []).compactMap(\.objectValue)
        #expect(views.map { Self.text($0["value"]) } == Moderator.views.map(\.value))
        #expect(views.map { Self.text($0["label"]) } == Moderator.views.map(\.label))
        #expect((c["reasons"]?.objectValue ?? [:]).compactMapValues(\.stringValue) == Moderator.reasonWords)
        #expect(Set(Moderator.reasonWords.keys) == Set(ReportService.reasons.map(\.value)), "in step with the report sheet's reasons")
        let empty = c["empty"]?.objectValue ?? [:]
        #expect(empty.count == Moderator.empty.count)
        for (view, words) in Moderator.empty {
            #expect(empty[view]?.objectValue?["title"]?.stringValue == words.title, "\(view)")
            #expect(empty[view]?.objectValue?["line"]?.stringValue == words.line, "\(view)")
        }
        #expect(c["note"]?.stringValue == Moderator.note)
        #expect(c["indexedPrefix"]?.stringValue == Moderator.indexedPrefix)
        #expect(c["feedbackElsewhere"]?.stringValue == Moderator.feedbackElsewhere)
    }

    // MARK: A record's address

    @Test func recordAddresses() {
        for row in Self.rows("addresses") {
            let uri = Self.text(row["uri"]), want = row["record"]?.objectValue
            let got = Moderator.recordOf(uri)
            #expect(got?.did == Self.text(want?["did"]), "\(uri ?? "nil")")
            #expect(got?.collection == Self.text(want?["collection"]), "\(uri ?? "nil")")
            #expect(got?.rkey == Self.text(want?["rkey"]), "\(uri ?? "nil")")
            #expect((got == nil) == (want == nil), "\(uri ?? "nil")")
        }
    }

    // MARK: What may be done to what

    @Test func whoMayModerateWhat() {
        var yes = 0
        for row in Self.rows("may") {
            let can = Moderator.canModerateTarget(Self.target(row["target"]), viewerDid: Self.text(row["viewerDid"]),
                                                  moderator: row["moderator"] == .bool(true))
            #expect(can == (row["can"] == .bool(true)), "\(row)")
            if can { yes += 1 }
        }
        #expect(yes > 5, "some may")
    }

    @Test func subjects() {
        for row in Self.rows("subjects") {
            let got = Moderator.moderationSubject(Self.target(row["target"])), want = row["subject"]?.objectValue
            #expect((got == nil) == (want == nil), "\(row)")
            #expect(got?.type == Self.text(want?["type"]), "\(row)")
            #expect(got?.did == Self.text(want?["did"]), "\(row)")
            #expect(got?.uri == Self.text(want?["uri"]), "\(row)")
        }
    }

    // MARK: What stands

    @Test func whatCanBeHidden() {
        var can = 0
        for row in Self.rows("canHide") {
            let subject = row["subject"]?.objectValue
            let expected = row["can"] == .bool(true)
            let got = Moderator.canHide(type: Self.text(subject?["type"]), did: Self.text(subject?["did"]), uri: Self.text(subject?["uri"]))
            #expect(got == expected, "\(String(describing: row["subject"]))")
            // A menu's target and what the backend is sent say the same.
            #expect(Moderator.canHide(Self.target(row["subject"])) == expected)
            if expected { can += 1 }
        }
        #expect(can == 7)
        #expect(!Moderator.canHide(nil as ReportTarget?) && !Moderator.canHide(nil as ModerationSubject?))
    }

    /// Another app's record is never in the index: feedback (web D-61) is
    /// userinput.app's, reported through the same sheet, and hidden on its
    /// own board.
    @Test func whatIsOnTheFeedbackBoard() {
        var on = 0
        for row in Self.rows("feedback") {
            let subject = row["subject"]?.objectValue, want = row["on"]?.objectValue
            let got = Moderator.feedbackSubject(type: Self.text(subject?["type"]), uri: Self.text(subject?["uri"]))
            #expect((got == nil) == (want == nil), "\(row)")
            #expect(got?.did == Self.text(want?["did"]), "\(row)")
            #expect(got?.rkey == Self.text(want?["rkey"]), "\(row)")
            #expect(got?.reply == want.map { $0["reply"] == .bool(true) }, "\(row)")
            if let subject, let type = Self.text(subject["type"]), let did = Self.text(subject["did"]) {
                let typed = ModerationSubject(type: type, did: did, uri: Self.text(subject["uri"]))
                #expect(Moderator.feedbackSubject(typed) == got)
                if got != nil { #expect(!Moderator.canHide(typed), "nothing on the board can be hidden in the index") }
            }
            if got != nil { on += 1 }
        }
        #expect(on == 2)
        #expect(Moderator.feedbackSubject(nil) == nil)
    }

    @Test func whatAPageMayAskTheIndex() {
        var held = 0, asked = 0
        for row in Self.rows("probes") {
            let ask = row["ask"]?.objectValue ?? [:]
            let uris: [String?] = (ask["uris"]?.arrayValue ?? []).map(\.stringValue)
            let got = Moderator.probeKeys(viewerDid: Self.text(ask["viewerDid"]), did: Self.text(ask["did"]), uris: uris)
            #expect(got.keys == Self.texts(row["keys"]), "\(String(describing: row["ask"]))")
            #expect(got.held == (row["held"] == .bool(true)), "\(String(describing: row["ask"]))")
            if got.held { held += 1 }
            if !got.keys.isEmpty { asked += 1 }
        }
        // Both answers are in the fixture, so neither branch goes unread.
        #expect(held > 0 && asked > 0)
        for row in Self.rows("owners") {
            #expect(Moderator.probeOwner(Self.text(row["key"]) ?? "") == Self.text(row["owner"]))
        }
    }

    @Test func standingIndexAndLists() {
        for row in Self.rows("standing") {
            let name = Self.text(row["name"]) ?? "", list = Self.sets[name] ?? []
            let index = Moderator.standingIndex(list)
            let hidden = Dictionary((row["hidden"]?.arrayValue ?? []).compactMap { pair -> (String, String)? in
                guard let p = pair.arrayValue, p.count == 2, let uri = p[0].stringValue, let id = Self.id(p[1]) else { return nil }
                return (uri, id)
            }, uniquingKeysWith: { _, last in last })
            let accounts = Dictionary((row["accounts"]?.arrayValue ?? []).compactMap { pair -> (String, String)? in
                guard let p = pair.arrayValue, p.count == 2, let did = p[0].stringValue, let id = Self.id(p[1]) else { return nil }
                return (did, id)
            }, uniquingKeysWith: { _, last in last })
            #expect(index.hidden.mapValues(\.id) == hidden, "\(name)")
            #expect(index.accounts.mapValues(\.id) == accounts, "\(name)")
            let lists = Moderator.standingLists(list), want = row["lists"]?.objectValue ?? [:]
            #expect(lists.accounts.map(\.id) == (want["accounts"]?.arrayValue ?? []).compactMap(Self.id), "\(name)")
            #expect(lists.records.map(\.id) == (want["records"]?.arrayValue ?? []).compactMap(Self.id), "\(name)")
        }
        #expect(Moderator.standingIndex([]) == StandingIndex.empty)
    }

    // MARK: A menu's choices

    @Test func choices() {
        var lifts = 0, confirms = 0
        for row in Self.rows("choices") {
            let index = Moderator.standingIndex(Self.sets[Self.text(row["standing"]) ?? ""] ?? [])
            let target = Self.target(row["target"]), o = row["options"]?.objectValue ?? [:]
            let state = Moderator.targetState(index, target), want = row["state"]?.objectValue ?? [:]
            #expect(state.hidden?.id == Self.id(want["hidden"]), "\(row)")
            #expect(state.level?.id == Self.id(want["level"]), "\(row)")
            let got = Moderator.moderatorChoices(target, index, account: o["account"] != .bool(false), named: o["named"] == .bool(true),
                                                 label: Self.text(o["label"]) ?? "")
            let wanted = (row["choices"]?.arrayValue ?? []).compactMap(Self.choice)
            #expect(got == wanted, "\(row)")
            lifts += got.filter { $0.lift != nil }.count
            confirms += got.filter(\.confirm).count
        }
        #expect(lifts > 50 && confirms > 50)
        for row in Self.rows("unindexed") {
            #expect(Moderator.moderatorChoices(Self.target(row["target"])) == (row["choices"]?.arrayValue ?? []).compactMap(Self.choice), "\(row)")
        }
    }

    // MARK: A moderator's own actions, over a list

    @Test func listsWithoutWhatWasTakenDown() {
        let items = Self.rows("items"), trackers = Self.rows("trackers")
        var left = 0
        for row in Self.rows("shown") {
            let index = Moderator.standingIndex(Self.sets[Self.text(row["standing"]) ?? ""] ?? [])
            let feed = row["feed"] == .bool(true), viewer = Self.text(row["viewerDid"])
            let shown = Moderator.itemsShown(items, index, feed: feed, viewerDid: viewer, uri: { Self.text($0["uri"]) },
                                             trackerUri: { Self.text($0["trackerUri"]) }, did: { Self.text($0["actorDid"]) })
            #expect(shown.compactMap { Self.text($0["uri"]) } == Self.texts(row["items"]), "\(row)")
            let rows = Moderator.trackersShown(trackers, index, feed: feed, uri: { Self.text($0["uri"]) }, did: { Self.text($0["did"]) })
            #expect(rows.compactMap { Self.text($0["uri"]) } == Self.texts(row["trackers"]), "\(row)")
            left += items.count - shown.count + trackers.count - rows.count
        }
        #expect(left > 20, "some rows leave")
        let none = Self.fixture["shownWithout"]?.objectValue ?? [:]
        #expect(Self.texts(none["items"]) == items.compactMap { Self.text($0["uri"]) })
        #expect(Self.texts(none["trackers"]) == trackers.compactMap { Self.text($0["uri"]) })
    }

    // MARK: Words

    @Test func confirmAndDoneWords() {
        for row in Self.rows("confirms") {
            let got = Moderator.confirmWords(Self.text(row["action"]), Self.person(row["person"])), want = row["words"]?.objectValue ?? [:]
            #expect(got.title == Self.text(want["title"]), "\(row)")
            #expect(got.description == Self.text(want["description"]), "\(row)")
            #expect(got.confirm == Self.text(want["confirm"]), "\(row)")
            #expect(got.description.hasSuffix("They aren’t told."))
        }
        for row in Self.rows("done") {
            #expect(Moderator.doneWords(Self.text(row["key"]), Self.person(row["person"])) == Self.text(row["words"]), "\(row)")
        }
    }

    @Test func theWordsWhenItHadBeenDoneAlready() throws {
        // One standing action of each kind, by the fixture's own.
        let of = Dictionary(Self.actions.values.map { ($0.action, $0) }, uniquingKeysWith: { first, _ in first })
        var stops = 0
        for row in Self.rows("already") {
            let action = try Self.text(row["action"]).map { try #require(of[$0]) }
            let got = Moderator.alreadyWords(Self.text(row["key"]), action, Self.person(row["person"]))
            #expect(got == Self.text(row["words"]), "\(String(describing: row["key"])) \(String(describing: row["action"]))")
            if got.hasSuffix("is already not shown to anyone.") { stops += 1 }
        }
        // A limit asked where a stop stands, once for each person asked about.
        #expect(stops == 12)
    }

    @Test func standingLiftAndCountWords() {
        for row in Self.rows("standingWords") {
            let action = Self.text(row["action"])
            #expect(Moderator.standingWords(action) == Self.text(row["words"]), "\(row)")
            #expect(Moderator.standingWords(action) == Self.text(row["ofAction"]), "\(row)")
            #expect(Moderator.liftWords(action) == Self.text(row["lift"]), "\(row)")
        }
        for row in Self.rows("counts") {
            #expect(Moderator.reportsCount(row["n"]?.intValue ?? -1) == Self.text(row["words"]))
        }
    }

    @Test func failures() {
        var said = Set<String>()
        for row in Self.rows("failures") {
            let words = Moderator.moderationFailure(status: row["status"]?.intValue, code: Self.text(row["code"]), online: row["online"] == .bool(true))
            #expect(words == Self.text(row["words"]), "\(row)")
            said.insert(words)
        }
        #expect(said.count == 8, "every sentence is reached")
    }

    // MARK: The queue

    private static let reports: [ModerationReport] = rows("reports").compactMap { ModerationReport(json: .object($0)) }

    @Test func reportGroups() {
        #expect(Self.reports.count == 14)
        let groups = Moderator.reportGroups(Self.reports), want = Self.rows("groups")
        #expect(groups.count == want.count)
        for (g, w) in zip(groups, want) {
            #expect(g.key == Self.text(w["key"]))
            let subject = w["subject"]?.objectValue ?? [:]
            #expect(g.subject.type == Self.text(subject["type"]), "\(g.key)")
            #expect(g.subject.did == Self.text(subject["did"]), "\(g.key)")
            #expect(g.subject.uri == Self.text(subject["uri"]), "\(g.key)")
            #expect(g.subject.collection == Self.text(subject["collection"]), "\(g.key)")
            #expect(g.count == w["count"]?.intValue, "\(g.key)")
            #expect(g.latest == Self.text(w["latest"]), "\(g.key)")
            #expect(g.reports.map(\.id) == (w["reports"]?.arrayValue ?? []).compactMap(Self.id), "\(g.key)")
            let reasons = (w["reasons"]?.arrayValue ?? []).compactMap(\.objectValue)
            #expect(g.reasons.map(\.reason) == reasons.map { Self.text($0["reason"]) ?? "" }, "\(g.key)")
            #expect(g.reasons.map(\.count) == reasons.map { $0["count"]?.intValue ?? -1 }, "\(g.key)")
            #expect(Moderator.reasonsLine(g) == Self.text(w["reasonsLine"]), "\(g.key)")
        }
        let none = Self.fixture["noGroup"]?.objectValue ?? [:]
        #expect(Moderator.reasonsLine(nil) == Self.text(none["reasonsLine"]))
        #expect(Moderator.reportGroups([]).isEmpty && none["groups"]?.arrayValue?.isEmpty == true)
    }

    @Test func groupRows() {
        let groups = Dictionary(Moderator.reportGroups(Self.reports).map { ($0.key, $0) }, uniquingKeysWith: { first, _ in first })
        for row in Self.rows("groupRows") {
            guard let group = groups[Self.text(row["key"]) ?? ""] else { Issue.record("no group \(row["key"] ?? .null)"); continue }
            let excerpt = ModerationExcerpt(json: row["excerpt"])
            #expect(Moderator.groupRow(group, person: Self.person(row["person"]), excerpt: excerpt) == Self.row(row["row"]), "\(row)")
        }
    }

    @Test func titlesAndExcerpts() {
        for row in Self.rows("titles") {
            let subject = row["subject"]?.objectValue
            let got = Moderator.subjectTitle(type: Self.text(subject?["type"]), uri: Self.text(subject?["uri"]), Self.person(row["person"]))
            #expect(got == Self.text(row["title"]), "\(row)")
            if let subject, let type = Self.text(subject["type"]), let did = Self.text(subject["did"]) {
                let typed = ModerationSubject(type: type, did: did, uri: Self.text(subject["uri"]))
                #expect(Moderator.subjectTitle(typed, Self.person(row["person"])) == Self.text(row["title"]), "\(row)")
            }
        }
        #expect(Moderator.subjectTitle(nil, nil) == "An account")
        for row in Self.rows("excerptLines") {
            let excerpt = ModerationExcerpt(json: row["excerpt"])
            let got = row["max"]?.intValue.map { Moderator.excerptLine(excerpt, max: $0) } ?? Moderator.excerptLine(excerpt)
            #expect(got == Self.text(row["line"]), "\(row)")
        }
    }

    @Test func reportLines() {
        let byId = Dictionary(Self.reports.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for row in Self.rows("reportLines") {
            guard let report = Self.id(row["id"]).flatMap({ byId[$0] }) else { Issue.record("no report \(row["id"] ?? .null)"); continue }
            let got = Moderator.reportLine(report, reporter: Self.person(row["reporter"]), day: Self.text(row["day"]) ?? "")
            let want = row["line"]?.objectValue ?? [:]
            #expect(got.title == Self.text(want["title"]), "\(row)")
            #expect(got.subtitle == Self.text(want["subtitle"]), "\(row)")
        }
    }

    @Test func logRows() {
        for row in Self.rows("logRows") {
            guard let action = Self.id(row["id"]).flatMap({ Self.actions[$0] }) else { Issue.record("no action \(row["id"] ?? .null)"); continue }
            let got = Moderator.logRow(action, person: Self.person(row["person"]), by: Self.person(row["by"]), day: Self.text(row["day"]) ?? "",
                                       liftedDay: Self.text(row["liftedDay"]) ?? "")
            let want = row["row"]?.objectValue ?? [:]
            #expect(got.title == Self.text(want["title"]), "\(row)")
            #expect(got.subtitle == Self.text(want["subtitle"]), "\(row)")
        }
    }

    // MARK: The backend's rows

    @Test func anActionAsTheBackendSendsIt() throws {
        let json: JSONValue = try TrackerJSON.decode(Data("""
        {"id": 12, "action": "hide", "type": "entry", "did": "did:plc:ben", "uri": "at://did:plc:ben/app.ethogram.entry/3kaaa",
         "collection": "app.ethogram.entry", "by": "did:plc:me", "note": null, "reports": {"spam": 2, "other": 1},
         "at": "2026-12-30T10:00:00+00:00", "liftedAt": null, "liftedBy": null}
        """.utf8))
        let action = try #require(ModerationAction(json: json))
        #expect(action.id == "12")
        #expect(action.idJSON == .int(12), "a lift sends the number back")
        #expect(action.isLive && action.note == nil && action.liftedBy == nil)
        #expect(action.reports == ["spam": 2, "other": 1])
        #expect(ModerationAction(id: "abc", action: "hide", did: "did:plc:ben").idJSON == .string("abc"))
        #expect(ModerationAction(id: "1234567890123456", action: "hide", did: "did:plc:ben").idJSON == .string("1234567890123456"))
        #expect(ModerationAction(json: ["action": "hide"]) == nil, "no id")
        #expect(ModerationAction(json: ["id": 3]) == nil, "no action")
        #expect(ModerationAction(json: ["id": "7", "action": "stop", "did": "did:plc:ben", "liftedAt": "2026-12-31T00:00:00Z"])?.isLive == false)
        #expect(ModerationReport(json: ["id": 41, "type": "account", "did": "did:plc:ben"])?.id == "41")
        #expect(ModerationReport(json: ["type": "account"]) == nil)
        #expect(ModerationSubject.account("did:plc:ben").isRecord == false)
        #expect(ModerationSubject(type: "entry", did: "did:plc:ben", uri: "at://did:plc:ben/app.ethogram.entry/3kaaa").isRecord)
    }
}
