// The fakes for moderators' controls (docs/ios/README.md A4.3; docs/ios/port/
// 28-moderation.md §7; `scripts/preview/moderation.mjs`; web D-66, sql/038):
// what the backend's `/moderation/review` and the index's read rules would
// do, over the sample people.
//
//   -moderator            Alex is a moderator: `/oauth/session` says so, the
//                         menus gain the moderator's items and Settings'
//                         Moderation has a queue (a few reports about the
//                         named people's things)
//   -moderated <marks>    what a moderator did before the app opened, a comma
//                         list, each naming its subject by `-route`'s
//                         shortcuts:
//                           stop:<person>              not shown to anyone
//                           limit:<person>             kept off feeds
//                           hide:detail:<p>/<tracker>  a tracker
//                           hide:activity:<p>[/<t>]    a check-in
//                           hide:challenge:<Name>      a challenge
//
// Both bring `-social` (the index is where it is enforced). Without
// `-moderator` the account is anyone else: the pages say "isn’t available"
// and offer nothing, and `/moderation/review` answers 403.
//
// One state per launch, so an action taken in the app changes what the fake
// index answers from then on, as production's would. The rules are the
// SQL's, a copy of the web's copy: `trackerapp_moderate` and
// `trackerapp_moderation_lift` (what an action replaces, which reports it
// closes, `already`), and which column of which table a stopped account or a
// hidden record reaches (`columns`, `views`).

#if DEBUG
import Foundation
import Synchronization

final class PreviewModeration: Sendable {
    /// One of `-moderated`'s marks.
    struct Mark: Sendable, Hashable {
        var action: String
        /// The shortcut's head (`person` for an account), and what it names.
        var head: String
        var arg: String

        /// The shortcut `-route` would take.
        var shortcut: String { "\(head):\(arg)" }
    }

    /// What an action is done to.
    struct Subject: Sendable, Hashable {
        var type: String
        var did: String
        var uri: String?
        var collection: String?
    }

    /// Who the index leaves out, and what.
    struct Lists: Sendable {
        var stopped: Set<String> = []
        /// Kept off the feeds: the stopped ones too.
        var limited: Set<String> = []
        var hidden: Set<String> = []

        var isEmpty: Bool { stopped.isEmpty && limited.isEmpty && hidden.isEmpty }
    }

    /// `MODERATED_COLUMNS` (sql/038 §4): table → the columns an account and a
    /// record are matched in. A row isn't served when one of its `accounts`
    /// is stopped, when one of its `records` is hidden, or when one of its
    /// `records` other than its own `uri` is a record OF a stopped account (a
    /// reply under their check-in, a place in their challenge).
    static let columns: [String: (accounts: [String], records: [String])] = [
        "trackerapp_tracker_records": (["did"], ["uri"]),
        "trackerapp_entry_records": (["did"], ["uri", "tracker_uri"]),
        "trackerapp_challenge_records": (["did"], ["uri"]),
        "trackerapp_challenge_participant_records": (["did"], ["challenge_uri", "tracker_uri"]),
        "trackerapp_folder_records": (["did"], []),
        "trackerapp_comment_records": (["did"], ["uri", "subject"]),
        "trackerapp_like_records": (["did"], ["subject"]),
        "trackerapp_follow_records": (["did", "subject_did"], []),
        "trackerapp_bsky_follow_records": (["did", "subject_did"], []),
        "trackerapp_block_records": (["did"], []),
        "trackerapp_bsky_block_records": (["did"], []),
        "trackerapp_graph_settings": (["did"], []),
        "trackerapp_referral_records": (["did", "referrer_did"], []),
        "trackerapp_progress_records": (["did"], []),
        "trackerapp_group_declarations": (["did"], []),
        "trackerapp_notifications": (["actor_did"], ["subject_uri", "reason_uri"]),
    ]

    /// `MODERATED_CLOSED` (sql/038 §5): what the app's key may no longer read
    /// by name once the file is in.
    static let closed = ["trackerapp_challenge_leaderboard"]
    /// The table the board's view looks a place's tracker up in.
    static let participantTable = "trackerapp_challenge_participant_records"

    /// `MODERATED_VIEWS`: which table each view reads through (so the rules
    /// above reach it), and what it adds.
    struct ViewRule: Sendable {
        var of: String?
        var limited: [String] = []
        var stopped: [String] = []
        var hidden: [String] = []
        /// Columns naming a record whose OWNER may be stopped.
        var owners: [String] = []
        /// Also less the place of anyone counting it with a hidden tracker.
        var counted = false
    }

    static let views: [String: ViewRule] = [
        // The feeds: also less the accounts kept off them.
        "trackerapp_feed_entries": ViewRule(of: "trackerapp_entry_records", limited: ["did"]),
        "trackerapp_profile_entries": ViewRule(of: "trackerapp_entry_records"),
        "trackerapp_tracker_discovery": ViewRule(of: "trackerapp_tracker_records", limited: ["did"]),
        "trackerapp_profile_trackers": ViewRule(of: "trackerapp_tracker_records"),
        "trackerapp_challenge_discovery": ViewRule(of: "trackerapp_challenge_records", limited: ["did"]),
        "trackerapp_xp_leaderboard": ViewRule(limited: ["did"]),
        // A materialized view no read rule reaches: filtered by the view
        // itself, which also leaves out a stopped account's challenge
        // (`owners`) and the place of anyone counting it with a hidden
        // tracker (`counted`).
        "trackerapp_challenge_standings": ViewRule(stopped: ["participant_did"], hidden: ["challenge_uri"], owners: ["challenge_uri"],
                                                   counted: true),
        // Read through the referral table's rule (security_invoker).
        "trackerapp_referrals": ViewRule(stopped: ["did"]),
        // Worked out from tables a caller reads through their rules.
        "trackerapp_levels": ViewRule(stopped: ["did"]),
        "trackerapp_follow_edges": ViewRule(stopped: ["did", "subject_did"]),
    ]

    private static let actions = ["hide", "limit", "stop"]
    /// What stood before the app opened: another moderator's, a while ago.
    static let earlier = "did:plc:previewmoderator000000000"

    // MARK: The marks

    /// `parseMarks`: `-moderated`'s value, or a thrown reason.
    static func marks(_ value: String?) throws -> [Mark] {
        try (value ?? "").split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }.map { part in
            let words = part.split(separator: ":", omittingEmptySubsequences: false).map(String.init)
            guard let action = words.first, actions.contains(action), words.count > 1 else {
                throw PreviewArgumentError("-moderated: \"\(part)\" isn't stop:<person>, limit:<person> or hide:<shortcut> "
                    + "(hide:detail:Mira/Run, hide:activity:Mira, hide:challenge:<Name>)")
            }
            guard action == "hide" else { return Mark(action: action, head: "person", arg: words.dropFirst().joined(separator: ":")) }
            guard words.count > 2 else {
                throw PreviewArgumentError("-moderated: \"\(part)\" needs what to hide, as hide:detail:Mira/Run, hide:activity:Mira or hide:challenge:<Name>")
            }
            return Mark(action: action, head: words[1], arg: words.dropFirst(2).joined(separator: ":"))
        }
    }

    /// `recordAt`: a shortcut's address as the record it names.
    static func record(at path: String) -> Subject? {
        let parts = path.split(separator: "/", omittingEmptySubsequences: false).dropFirst().map(String.init)
        func subject(_ type: ReportType, _ did: String, _ collection: String, _ rkey: String) -> Subject {
            Subject(type: type.rawValue, did: did, uri: "at://\(did)/\(collection)/\(rkey)", collection: collection)
        }
        guard parts.allSatisfy({ !$0.isEmpty }) else { return nil }
        switch (parts.first, parts.count) {
        case ("activity", 3): return subject(.entry, parts[1], TrackerCollection.entry.nsid, parts[2])
        case ("challenge", 3): return subject(.challenge, parts[1], TrackerCollection.challenge.nsid, parts[2])
        case ("profile", 4):
            let type: ReportType = parts[2] == TrackerCollection.entry.nsid ? .entry : parts[2] == TrackerCollection.challenge.nsid ? .challenge : .tracker
            return subject(type, parts[1], parts[2], parts[3])
        default: return nil
        }
    }

    // MARK: The state

    private struct Action {
        var id: Int
        var action: String
        var subject: Subject
        var actor: String
        var note: String?
        /// Reason → how many, in the order first counted.
        var reports: [(reason: String, count: Int)] = []
        var at: String
        var liftedAt: String?
        var liftedBy: String?
        var already = false

        var stands: Bool { liftedAt == nil }

        /// `actionOut`.
        var json: JSONValue {
            .object([
                "id": .int(id), "action": .string(action), "type": .string(subject.type), "did": .string(subject.did),
                "uri": subject.uri.map(JSONValue.string) ?? .null, "collection": subject.collection.map(JSONValue.string) ?? .null,
                "by": .string(actor), "note": note.map(JSONValue.string) ?? .null,
                "reports": .object(Dictionary(reports.map { ($0.reason, JSONValue.int($0.count)) }, uniquingKeysWith: { $1 })),
                "at": .string(at), "liftedAt": liftedAt.map(JSONValue.string) ?? .null, "liftedBy": liftedBy.map(JSONValue.string) ?? .null,
            ])
        }
    }

    private struct Report {
        var id: Int
        var status = "open"
        var actionId: Int?
        var subject: Subject
        var reason: String
        var details: String?
        var reporter: String
        var reporterHandle: String
        var at: String

        /// `reportOut`.
        var json: JSONValue {
            .object([
                "id": .int(id), "type": .string(subject.type), "did": .string(subject.did), "uri": subject.uri.map(JSONValue.string) ?? .null,
                "collection": subject.collection.map(JSONValue.string) ?? .null, "reason": .string(reason),
                "details": details.map(JSONValue.string) ?? .null, "reporter": .string(reporter),
                "reporterHandle": reporterHandle.isEmpty ? .null : .string(reporterHandle), "at": .string(at),
            ])
        }
    }

    private struct State {
        var nextId = 1
        var actions: [Action] = []
        var reports: [Report] = []
    }

    /// The account is a moderator.
    let isModerator: Bool
    private let me: String
    private let people: PreviewPeople
    /// Everyone's public repos, to say a line of each record named.
    private let repos: [PreviewRepos.Repo]
    private let clock: any StoreClock
    private let state: Mutex<State>

    /// - Parameters:
    ///   - marks: each with the subject its shortcut names.
    ///   - repos: everyone's public repos, the account's first.
    ///   - now: the fixture's moment: the marks and the reports are from before it.
    init(marks: [(mark: Mark, subject: Subject)], moderator: Bool, me: String, people: PreviewPeople, repos: [PreviewRepos.Repo],
         now: Date, clock: any StoreClock) {
        isModerator = moderator
        self.me = me
        self.people = people
        self.repos = repos.filter { $0.space == nil }
        self.clock = clock
        func iso(_ minutesAgo: Int) -> String { ISOTime.string(now.addingTimeInterval(-Double(minutesAgo) * 60)) }
        var state = State()
        if moderator { state.reports = Self.sampleReports(people: people, repos: self.repos, me: me, at: iso) }
        for (i, item) in marks.enumerated() {
            _ = Self.moderate(&state, actor: Self.earlier, action: item.mark.action, subject: item.subject, note: nil,
                              at: iso(60 * 24 * (marks.count - i)))
        }
        self.state = Mutex(state)
    }

    /// `sampleReports`: the reports waiting when a moderator opens the page:
    /// two people reporting one check-in of Tomas's, a reply, and an account.
    /// Made only of records the fixture holds, so each opens.
    private static func sampleReports(people: PreviewPeople, repos: [PreviewRepos.Repo], me: String, at: (Int) -> String) -> [Report] {
        var out: [Report] = []
        var id = 40
        func add(_ subject: Subject?, _ reporter: PreviewPerson?, _ reason: String, _ details: String?, _ minutesAgo: Int) {
            guard let subject, let reporter else { return }
            id += 1
            out.append(Report(id: id, subject: subject, reason: reason, details: details, reporter: reporter.did,
                              reporterHandle: reporter.handle, at: at(minutesAgo)))
        }
        // The first entry of Tomas's newest card.
        let tomas = people.named("Tomas")
        let entry = tomas.flatMap { person in
            PreviewRoutes.leadOfNewestCard(PreviewRoutes.oldestFirst(
                (repos.first { $0.did == person.did }?[TrackerCollection.entry.nsid] ?? []).filter { $0.value["visibility"]?.stringValue == "public" }))
        }.map { Subject(type: ReportType.entry.rawValue, did: $0.did, uri: $0.uri, collection: $0.collection) }
        add(entry, people.named("Ana"), "spam", "The same link in every check-in this week.", 18)
        add(entry, people.named("Priya"), "spam", nil, 52)
        // A reply someone left, if the fixture holds one; reported by someone
        // who isn't its author.
        let reply = repos.lazy.filter { $0.did != me }.flatMap { $0[TrackerCollection.comment.nsid] }
            .first { $0.value["subjectCollection"]?.stringValue == TrackerCollection.entry.nsid }
        if let reply {
            let other = ["Jonas", "Mira", "Ana"].compactMap(people.named).first { $0.did != reply.did }
            add(Subject(type: ReportType.comment.rawValue, did: reply.did, uri: reply.uri, collection: reply.collection), other, "harassment",
                "Keeps replying like this after I asked them to stop.", 190)
        }
        if let ben = people.named("Ben") {
            add(Subject(type: ReportType.account.rawValue, did: ben.did), people.named("Sam"), "misleading",
                "Says he is a coach I know. He is not.", 60 * 26)
        }
        return out
    }

    /// sql/038's `trackerapp_moderate`: the row as the table now holds it.
    private static func moderate(_ state: inout State, actor: String, action: String, subject: Subject, note: String?, at: String) -> Action {
        let onAccount = action == "limit" || action == "stop"
        let account = onAccount || subject.uri == nil
        let uri = onAccount ? nil : subject.uri
        if action == "hide" {
            if var was = state.actions.first(where: { $0.action == "hide" && $0.stands && $0.subject.uri == uri }) {
                was.already = true
                return was
            }
        } else if onAccount {
            // The same level again, or a limit asked for where a stop stands:
            // a limit never lowers a stop.
            if var was = state.actions.first(where: { ($0.action == action || $0.action == "stop") && $0.stands && $0.subject.did == subject.did }) {
                was.already = true
                return was
            }
            // An account has one level: the other one ends.
            for i in state.actions.indices where ["limit", "stop"].contains(state.actions[i].action) && state.actions[i].stands
                && state.actions[i].subject.did == subject.did {
                state.actions[i].liftedAt = at
                state.actions[i].liftedBy = actor
            }
        }
        var row = Action(id: state.nextId, action: action,
                         subject: Subject(type: account ? ReportType.account.rawValue : subject.type, did: subject.did, uri: uri,
                                          collection: account ? nil : subject.collection),
                         actor: actor, note: note.flatMap { $0.isEmpty ? nil : $0 }, at: at)
        state.nextId += 1
        for i in state.reports.indices where state.reports[i].status == "open" {
            let report = state.reports[i]
            let hit = action == "stop" ? report.subject.did == subject.did
                : account ? report.subject.type == ReportType.account.rawValue && report.subject.did == subject.did
                : report.subject.uri == uri
            guard hit else { continue }
            state.reports[i].status = action == "dismiss" ? "dismissed" : "resolved"
            state.reports[i].actionId = row.id
            if let at = row.reports.firstIndex(where: { $0.reason == report.reason }) {
                row.reports[at].count += 1
            } else {
                row.reports.append((report.reason, 1))
            }
        }
        state.actions.append(row)
        return row
    }

    /// sql/038's `trackerapp_moderation_lift`.
    private static func lift(_ state: inout State, actor: String, id: Int, reopen: Bool, at: String) -> Action? {
        guard let i = state.actions.firstIndex(where: { $0.id == id }) else { return nil }
        guard state.actions[i].stands else {
            var was = state.actions[i]
            was.already = true
            return was
        }
        state.actions[i].liftedAt = at
        state.actions[i].liftedBy = actor
        if reopen {
            for r in state.reports.indices where state.reports[r].actionId == id && ["resolved", "dismissed"].contains(state.reports[r].status) {
                state.reports[r].status = "open"
                state.reports[r].actionId = nil
            }
        }
        return state.actions[i]
    }

    // MARK: The index

    /// A hidden tracker's check-ins are hidden with it (sql/038's
    /// `moderation_hidden()`).
    private func entriesUnder(_ uri: String) -> [String] {
        guard let at = Moderator.recordOf(uri) else { return [] }
        return (repos.first { $0.did == at.did }?[TrackerCollection.entry.nsid] ?? [])
            .filter { $0.value["tracker"]?.stringValue == uri }.map(\.uri)
    }

    /// Who and what the index leaves out now.
    var lists: Lists {
        let live = state.withLock { $0.actions.filter(\.stands) }
        let hides = live.filter { $0.action == "hide" }.compactMap(\.subject.uri)
        return Lists(stopped: Set(live.filter { $0.action == "stop" }.map(\.subject.did)),
                     limited: Set(live.filter { $0.action == "stop" || $0.action == "limit" }.map(\.subject.did)),
                     hidden: Set(hides + hides.flatMap(entriesUnder)))
    }

    /// `trackerapp_moderated`: only what was asked about, never "limit".
    ///
    /// - Parameters: each a list, or PostgREST's array literal (`{a,b}`).
    func probe(dids: JSONValue?, uris: JSONValue?) -> JSONValue {
        func asked(_ value: JSONValue?) -> [String] {
            let list: [String]
            if let values = value?.arrayValue {
                list = values.compactMap(\.stringValue)
            } else if var text = value?.stringValue {
                if text.hasPrefix("{") { text.removeFirst() }
                if text.hasSuffix("}") { text.removeLast() }
                list = text.split(separator: ",", omittingEmptySubsequences: false).map { word in
                    var word = String(word)
                    if word.hasPrefix("\"") { word.removeFirst() }
                    if word.hasSuffix("\"") { word.removeLast() }
                    return word
                }
            } else {
                list = []
            }
            return Array(list.filter { !$0.isEmpty }.prefix(200))
        }
        let lists = lists
        func once(_ list: [String]) -> [JSONValue] {
            var seen = Set<String>()
            return list.filter { seen.insert($0).inserted }.map(JSONValue.string)
        }
        return ["dids": .array(once(asked(dids).filter(lists.stopped.contains))), "uris": .array(once(asked(uris).filter(lists.hidden.contains)))]
    }

    /// `moderatedRows`: the index's rows as a caller with the public key
    /// reads them (sql/038 §4 and §5). `name` is a table or a view, `rows`
    /// what it would answer with no moderation at all. `participants` are
    /// the participant table's rows, which the board's view looks a place's
    /// tracker up in.
    func rows(_ name: String, _ rows: [JSONObject], participants: [JSONObject] = []) -> [JSONObject] {
        guard !rows.isEmpty else { return rows }
        let lists = lists
        guard !lists.isEmpty else { return rows }
        let view = Self.views[name]
        let table = Self.columns[view?.of ?? name]
        func inAny(_ row: JSONObject, _ columns: [String], _ set: Set<String>) -> Bool {
            columns.contains { column in row[column]?.stringValue.map(set.contains) ?? false }
        }
        // split_part(col, '/', 3): whose record an address names.
        func owner(_ uri: String) -> String {
            let parts = uri.split(separator: "/", omittingEmptySubsequences: false)
            return parts.count > 2 ? String(parts[2]) : ""
        }
        func ownerIn(_ row: JSONObject, _ columns: [String], _ set: Set<String>) -> Bool {
            columns.contains { column in row[column]?.stringValue.map { set.contains(owner($0)) } ?? false }
        }
        func place(_ challenge: JSONValue?, _ did: JSONValue?) -> String { "\(challenge?.stringValue ?? "") \(did?.stringValue ?? "")" }
        let counting: Set<String> = view?.counted == true
            ? Set(participants.filter { $0["tracker_uri"]?.stringValue.map(lists.hidden.contains) ?? false }.map { place($0["challenge_uri"], $0["did"]) })
            : []
        return rows.filter { row in
            if let table {
                if inAny(row, table.accounts, lists.stopped) || inAny(row, table.records, lists.hidden) { return false }
                if ownerIn(row, table.records.filter { $0 != "uri" }, lists.stopped) { return false }
            }
            if let view {
                if inAny(row, view.stopped, lists.stopped) || inAny(row, view.hidden, lists.hidden) || inAny(row, view.limited, lists.limited) {
                    return false
                }
                if ownerIn(row, view.owners, lists.stopped) { return false }
                if counting.contains(place(row["challenge_uri"], row["participant_did"])) { return false }
            }
            return true
        }
    }

    // MARK: The backend

    /// A line of each record the queue names, as the server reads them from
    /// the index with its own key (hidden ones too).
    private func excerpts(_ subjects: [Subject]) -> JSONObject {
        func find(_ uri: String?) -> JSONObject? {
            guard let uri, let at = Moderator.recordOf(uri) else { return nil }
            return repos.first { $0.did == at.did }?[at.collection].first { $0.rkey == at.rkey }?.value
        }
        func text(_ value: JSONObject, _ key: String) -> String { value[key]?.stringValue ?? "" }
        var out: JSONObject = [:]
        for subject in subjects {
            guard let uri = subject.uri, out[uri] == nil, let value = find(uri) else { continue }
            let handle: JSONValue = (people[subject.did]?.handle).flatMap { $0.isEmpty ? nil : JSONValue.string($0) } ?? .null
            switch subject.type {
            case ReportType.entry.rawValue:
                let words = [text(value, "title"), text(value, "note")].filter { !$0.isEmpty }.joined(separator: ": ")
                out[uri] = ["title": .string(find(value["tracker"]?.stringValue).map { text($0, "name") } ?? ""), "text": .string(words),
                            "day": value["date"]?.stringValue.flatMap { $0.isEmpty ? nil : JSONValue.string($0) } ?? .null, "handle": handle]
            case ReportType.tracker.rawValue:
                out[uri] = ["title": .string(text(value, "name")), "text": .string(text(value, "description")), "day": .null, "handle": handle]
            case ReportType.comment.rawValue:
                out[uri] = ["title": "", "text": .string(text(value, "text")), "day": .null, "handle": handle]
            case ReportType.challenge.rawValue:
                out[uri] = ["title": .string(text(value, "name")), "text": "", "day": .null, "handle": handle]
            default: break
            }
        }
        return out
    }

    private static func refusal(_ status: Int, _ code: String, _ words: String) -> HTTPResponse {
        .previewJSON(["success": false, "code": .string(code), "error": .string(words)], status: status)
    }

    /// `/moderation/review` for an account that isn't a moderator.
    static let notModerator = refusal(403, "not_moderator", "Not a moderator")

    /// `backend/api/moderation/review.js`, answered over the state.
    func review(_ method: HTTPMethod, body: JSONObject) -> HTTPResponse {
        guard isModerator else { return Self.notModerator }
        let at = ISOTime.string(clock.now())
        if method == .GET {
            return state.withLock { state in
                // Newest first; those of one moment keep the order they were made in.
                func newest<Row>(_ rows: [Row], _ at: (Row) -> String) -> [Row] {
                    rows.enumerated().sorted { a, b in
                        let (x, y) = (at(a.element), at(b.element))
                        return x == y ? a.offset < b.offset : x > y
                    }.map(\.element)
                }
                let reports = newest(state.reports.filter { $0.status == "open" }, \.at)
                let standing = newest(state.actions.filter { $0.stands && Self.actions.contains($0.action) }, \.at)
                let log = Array(newest(state.actions, \.at).prefix(100))
                return .previewJSON([
                    "success": true, "reports": .array(reports.map(\.json)), "standing": .array(standing.map(\.json)),
                    "log": .array(log.map(\.json)), "excerpts": .object(excerpts(reports.map(\.subject) + standing.map(\.subject))),
                ])
            }
        }
        func done(_ row: Action) -> HTTPResponse {
            .previewJSON(["success": true, "already": .bool(row.already), "action": row.json])
        }
        let action = body["action"]?.stringValue
        if action == "lift" {
            let id = body["id"]?.intValue ?? body["id"]?.stringValue.flatMap(Int.init) ?? -1
            guard let row = state.withLock({ Self.lift(&$0, actor: me, id: id, reopen: body["reopen"] == .bool(true), at: at) }) else {
                return Self.refusal(404, "not_found", "No such action")
            }
            return done(row)
        }
        let subject = body["subject"]?.objectValue ?? [:]
        guard let action, (Self.actions + ["dismiss"]).contains(action), let did = subject["did"]?.stringValue else {
            return Self.refusal(400, "invalid", "Unknown action")
        }
        guard did != me else { return Self.refusal(400, "protected", "A moderator can’t be moderated here") }
        let record = subject["uri"]?.stringValue.flatMap { uri in Moderator.recordOf(uri).map { (uri, $0.collection) } }
        let note = body["note"]?.stringValue?.trimmingCharacters(in: .whitespacesAndNewlines)
        let row = state.withLock { state in
            Self.moderate(&state, actor: me, action: action,
                          subject: Subject(type: subject["type"]?.stringValue ?? "", did: did, uri: record?.0, collection: record?.1),
                          note: note, at: at)
        }
        return done(row)
    }
}
#endif
