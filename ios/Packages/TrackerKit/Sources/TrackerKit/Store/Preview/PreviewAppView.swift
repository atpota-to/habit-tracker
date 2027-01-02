// The AppView a preview reads (docs/ios/README.md A4.3;
// `scripts/preview/appview.mjs`): what Supabase would hold once the consumer
// had indexed every repo of the fixtures, worked out here as the consumer
// (`jetstream-consumer/src/{mapper,collections}.js`) and the views' SQL work
// it out, and a small PostgREST over it (`PreviewPostgREST`).
//
// `indexed_at` is the record's own time and a few seconds, one more
// millisecond for each row in turn, so a run is the same run every time;
// someone else's row that would be indexed after the fixture's moment isn't
// there yet. A named person's XP is their artboard level: their history
// reaches back further than the fixture.

#if DEBUG
import Foundation

struct PreviewAppView: Sendable {
    /// The tables, and the views the app reads.
    let tables: [String: [JSONObject]]
    /// Every table's columns as the migrations leave them, every view's as
    /// its SELECT names them.
    let columns: [String: Set<String>]
    let mode: PreviewArguments.AppViewMode?
    /// What moderators have done (sql/038): the rows a stopped account or a
    /// hidden record no longer has for the public key, and the probe.
    let moderation: PreviewModeration?
    /// Everyone with a tracker or preferences.
    private let here: Set<String>
    private let followers: Tally
    private let following: Tally

    private static let indexLagMs = 3000
    private static let notifications = "trackerapp_notifications"
    private static let settings = "trackerapp_graph_settings"

    /// - Parameters:
    ///   - repos: everyone's, the account's first.
    ///   - exempt: the likes the levels leave out, so that the account's level
    ///     is the artboards'.
    ///   - declarations: the groups that asked to be found (`-groups`).
    init(repos: [PreviewRepos.Repo], me: String, now: Date, people: PreviewPeople, supporters: [JSONObject],
         exempt: Set<String>, declarations: [JSONObject] = [], columns: [String: Set<String>], mode: PreviewArguments.AppViewMode? = nil,
         moderation: PreviewModeration? = nil) {
        var index = Index(me: me, nowMs: JSEpoch.ms(now), people: people)
        for repo in repos where repo.space == nil { index.add(repo) }
        index.addBluesky(repos.filter { $0.space == nil })
        var tables = index.tables
        tables["trackerapp_supporters"] = supporters
        tables["trackerapp_group_declarations"] = declarations.map(index.indexed)
        tables.merge(Self.views(tables, people: people, exempt: exempt)) { _, view in view }
        tables.merge(Self.edges(tables)) { _, view in view }
        self.tables = tables
        self.columns = columns
        self.mode = mode
        self.moderation = moderation
        let follows = tables["trackerapp_follow_records"] ?? []
        here = Set(((tables[Self.settings] ?? []) + (tables["trackerapp_tracker_records"] ?? [])).compactMap { $0["did"]?.stringValue })
        followers = Tally(follows) { $0["subject_did"]?.stringValue }
        following = Tally(follows) { $0["did"]?.stringValue }
    }

    /// A Bluesky profile's counts: the same graph.
    func followCounts(_ did: String) -> (followers: Int, follows: Int) {
        (followers[did], following[did])
    }

    // MARK: Answers

    /// `trackerapp_accounts_here` (sql/032): those of `dids` who are here, or
    /// nil before the consumer has written a settings row.
    func accountsHere(_ dids: [String]) -> [String]? {
        guard mode == nil, tables[Self.settings]?.isEmpty == false else { return nil }
        return Set(dids.prefix(1000)).intersection(here).sorted()
    }

    /// One request to `/rest/v1/<table>`.
    ///
    /// - Parameter body: a function's arguments.
    func answer(_ method: HTTPMethod, _ table: String, _ params: [(String, String)], body: JSONObject = [:], prefer: String?) -> HTTPResponse {
        func refusal(_ status: Int, _ code: String, _ message: String) -> HTTPResponse {
            .previewJSON(["code": .string(code), "details": .null, "hint": .null, "message": .string(message)], status: status)
        }
        if mode == .error { return refusal(500, "XX000", "The AppView is not answering (preview --appview error)") }
        if table == "rpc/trackerapp_accounts_here" {
            let dids = (body["p_dids"]?.arrayValue ?? []).compactMap(\.stringValue)
            return .previewJSON(accountsHere(dids).map { .array($0.map(JSONValue.string)) } ?? .null)
        }
        // sql/038: is this hidden? Asked in the address (a body only for a
        // long list). With nobody moderated, nothing is.
        if table == "rpc/\(ModerationService.probe)" {
            func asked(_ name: String) -> JSONValue? {
                method == .GET ? params.first { $0.0 == name }.map { .string($0.1) } : body[name]
            }
            guard let moderation, mode != .empty else { return .previewJSON(["dids": [], "uris": []]) }
            return .previewJSON(moderation.probe(dids: asked("p_dids"), uris: asked("p_uris")))
        }
        if table.hasPrefix("rpc/") { return .previewJSON([]) }
        guard method != .POST else { return .previewJSON([], status: 201) }
        do {
            if let known = columns[table], let missing = try PreviewPostgREST.missingColumn(params, in: known) {
                return refusal(400, "42703", "column \(table).\(missing) does not exist")
            }
            // What a moderator took down or keeps off the feeds isn't in what
            // the public key reads (sql/038 §4 and §5), from the moment it is
            // done. The board itself is closed to that key once sql/038 is in
            // (§5): a world with the moderation fakes answers as such an
            // index does, so a read that still goes by the old name fails
            // here as it would there.
            if moderation != nil, PreviewModeration.closed.contains(table) {
                return refusal(401, "42501", "permission denied for materialized view \(table)")
            }
            let held = mode == .empty ? [] : tables[table] ?? []
            let shown = moderation?.rows(table, held, participants: tables[PreviewModeration.participantTable] ?? []) ?? held
            let (rows, total, offset) = try PreviewPostgREST.run(shown, params)
            let count = prefer?.contains("count=") == true ? String(total) : "*"
            let range = rows.isEmpty ? "*/\(count)" : "\(offset)-\(offset + rows.count - 1)/\(count)"
            return .previewJSON(method == .HEAD ? nil : .array(rows.map(JSONValue.object)), headers: ["Content-Range": range])
        } catch {
            return refusal(500, "XX000", (error as? PreviewPostgREST.Unreadable)?.words ?? "\(error)")
        }
    }

    // MARK: Indexing

    /// `indexRepos`.
    private struct Index {
        let me: String
        let nowMs: Int
        let people: PreviewPeople
        var tables: [String: [JSONObject]] = [:]
        /// Where a table's one row per account is.
        private var singles: [String: Int] = [:]
        private var seq = 0
        /// Counted apart, so the settings move no other row's moment.
        private var settingsSeq = 0
        private var notified = 0

        init(me: String, nowMs: Int, people: PreviewPeople) {
            self.me = me
            self.nowMs = nowMs
            self.people = people
        }

        /// The Bluesky lists of whoever counts them here
        /// (`jetstream-consumer/src/graph.js`), after everything else.
        mutating func addBluesky(_ repos: [PreviewRepos.Repo]) {
            for row in tables[PreviewAppView.settings] ?? [] {
                guard let did = row["did"]?.stringValue, let repo = repos.first(where: { $0.did == did }) else { continue }
                for (kind, on) in [(BskyGraph.Kind.follow, row["follows"]), (.block, row["blocks"])] where on == .bool(true) {
                    for record in repo[kind.nsid] {
                        let created = record.value["createdAt"]?.stringValue.flatMap { JSDate.parseMs($0, cal: PreviewAppView.utc) }.map { Int($0) }
                        let at = JSONValue.string(ISOTime.string(JSEpoch.date(ms: (created ?? nowMs) + PreviewAppView.indexLagMs + seq)))
                        seq += 1
                        tables["trackerapp_bsky_\(kind.rawValue)_records", default: []].append([
                            "uri": .string(record.uri), "did": .string(did), "subject_did": record.value["subject"] ?? .null,
                            "seen_at": at, "indexed_at": at,
                        ])
                    }
                }
            }
        }

        mutating func add(_ repo: PreviewRepos.Repo) {
            let handle = people[repo.did]?.handle ?? "unknown"
            for collection in repo.collections {
                guard let ours = TrackerCollection(nsid: collection.nsid), let table = PreviewAppView.table(ours) else { continue }
                for row in collection.rows { add(row, ours, to: table, handle: handle) }
            }
        }

        /// A row as it is but for when it was indexed.
        func indexed(_ row: JSONObject) -> JSONObject {
            var row = row
            let written = JSDate.parseMs(row["created_at"]?.stringValue, cal: PreviewAppView.utc).map { Int($0) } ?? nowMs
            row["indexed_at"] = .string(ISOTime.string(JSEpoch.date(ms: written + PreviewAppView.indexLagMs)))
            return row
        }

        private mutating func add(_ row: PreviewRow, _ collection: TrackerCollection, to table: String, handle: String) {
            let record = row.value
            let written = (record["updatedAt"] ?? record["createdAt"])?.stringValue
            let at = written.flatMap { JSDate.parseMs($0, cal: PreviewAppView.utc) }.map { Int($0) } ?? nowMs
            let place = collection == .preferences ? settingsSeq : seq
            if collection == .preferences { settingsSeq += 1 } else { seq += 1 }
            let indexed = at + PreviewAppView.indexLagMs + place
            if row.did != me, indexed > nowMs { return }
            let indexedAt = JSONValue.string(ISOTime.string(JSEpoch.date(ms: indexed)))

            var out: JSONObject = [
                "did": .string(row.did), "collection": .string(row.collection), "type": record["$type"] ?? .string(row.collection),
                "created_at": record["createdAt"] ?? .string(ISOTime.string(JSEpoch.date(ms: nowMs))),
                "cid": .string(PreviewHost.cid(row.uri)), "uri": .string(row.uri), "indexed_at": indexedAt, "handle": .string(handle),
                "record": .object(record),
            ]
            out.merge(PreviewAppView.promoted(record, collection)) { _, column in column }
            // Of the preferences the index keeps these columns alone.
            if collection == .preferences { out["record"] = nil }

            if collection == .progress || collection == .referral || collection == .preferences {
                let key = "\(table)|\(row.did)"
                if let held = singles[key] {
                    tables[table]?[held] = out
                } else {
                    singles[key] = tables[table]?.count ?? 0
                    tables[table, default: []].append(out)
                }
            } else {
                tables[table, default: []].append(out)
            }
            for var note in PreviewAppView.notices(record, collection, uri: row.uri) where note["recipient_did"]?.stringValue != row.did {
                notified += 1
                note["id"] = .int(notified)
                note["actor_did"] = .string(row.did)
                note["actor_handle"] = .string(handle)
                note["reason_uri"] = .string(row.uri)
                note["created_at"] = record["createdAt"] ?? .null
                note["indexed_at"] = indexedAt
                tables[PreviewAppView.notifications, default: []].append(note)
            }
        }
    }

    private static let utc = JSCalendar(timeZone: TimeZone(secondsFromGMT: 0)!)

    /// `COLLECTIONS`: where a collection's records are indexed; nil for one
    /// the consumer leaves alone.
    private static func table(_ collection: TrackerCollection) -> String? {
        switch collection {
        case .number, .time, .list, .dataset, .game, .project: "trackerapp_tracker_records"
        case .entry: "trackerapp_entry_records"
        case .folder: "trackerapp_folder_records"
        case .challenge: "trackerapp_challenge_records"
        case .challengeParticipant: "trackerapp_challenge_participant_records"
        case .comment: "trackerapp_comment_records"
        case .follow: "trackerapp_follow_records"
        case .block: "trackerapp_block_records"
        case .like: "trackerapp_like_records"
        case .progress: "trackerapp_progress_records"
        case .referral: "trackerapp_referral_records"
        case .preferences: settings
        default: nil
        }
    }

    /// Each collection's own columns: `fields`, then `derive`.
    private static func promoted(_ r: JSONObject, _ collection: TrackerCollection) -> JSONObject {
        func field(_ name: String) -> JSONValue { r[name] ?? .null }
        func uri(_ name: String) -> JSONValue { r[name]?.stringValue.map(JSONValue.string) ?? r[name]?.objectValue?["uri"] ?? .null }
        switch collection {
        case .number, .time, .list, .dataset, .game, .project:
            var out: JSONObject = [
                "name": field("name"), "description": field("description"), "color": field("color"), "icon": field("icon"),
                "visibility": field("visibility"), "archived_at": field("archivedAt"),
                "kind": .string(String(collection.nsid.dropFirst(trackerNS.count + 1))), "engagement": field("engagement"),
                "source_uri": r["source"]?.objectValue?["uri"] ?? .null, "source_did": r["source"]?.objectValue?["did"] ?? .null,
            ]
            if collection == .project {
                out["start_date"] = field("startDate")
                out["target_date"] = field("targetDate")
                out["milestones"] = field("milestones")
                return out
            }
            out["input_method"] = field("inputMethod")
            out["goal"] = field("goal")
            switch collection {
            case .number:
                out["rating"] = field("rating")
                let measured = isMeasured(r) && !jsTruthy(r["connection"])
                out["dimension"] = measured ? field("dimension") : .null
                out["unit_override"] = measured ? field("unitOverride") : .null
            case .time:
                out["input_method"] = r["inputMethod"] ?? "clock"
                out["categories"] = field("categories")
            case .list:
                out["vocabulary"] = field("vocabulary")
            case .dataset:
                out["input_method"] = r["inputMethod"] ?? "form"
                out["fields"] = field("fields")
                out["rollups"] = field("rollups")
            default:
                out["input_method"] = r["inputMethod"] ?? "scorecard"
                out["format"] = field("format")
                out["round_fields"] = field("roundFields")
                out["scoring"] = field("scoring")
                out["rollups"] = field("rollups")
            }
            return out
        case .entry:
            return [
                "value": field("value"), "note": field("note"), "title": field("title"), "choice": field("choice"),
                "visibility": field("visibility"), "tracker_kind": field("trackerKind"), "entry_date": field("date"),
                "tracker_uri": uri("tracker"), "fields": field("fields"), "rounds": field("rounds"), "opponent": field("opponent"),
                "result": field("result"), "started_at": field("startedAt"), "ended_at": field("endedAt"),
                "route": r["route"]?.objectValue?["polyline"]?.stringValue.map(JSONValue.string) ?? .null,
                "auto": .bool(r["auto"] == .bool(true)), "backfill": .bool(r["backfill"] == .bool(true)),
            ]
        case .folder:
            return ["name": field("name"), "description": field("description"), "color": field("color"), "icon": field("icon"),
                    "visibility": field("visibility"), "archived_at": field("archivedAt"), "members": field("members")]
        case .challenge:
            let template = r["template"]?.objectValue
            return ["name": field("name"), "description": field("description"), "substrate": field("substrate"),
                    "visibility": field("visibility"), "start_date": field("startDate"), "end_date": field("endDate"),
                    "unit": template?["unit"] ?? .null,
                    "dimension": template.flatMap { isMeasured($0) ? $0["dimension"] : nil } ?? .null,
                    "goal": field("goal"), "template": field("template"), "allowlist": field("allowlist")]
        case .challengeParticipant:
            return ["tracker_kind": field("trackerKind"), "challenge_uri": uri("challenge"), "tracker_uri": uri("tracker")]
        case .comment:
            return ["subject": field("subject"), "text": field("text"), "visibility": field("visibility"),
                    "subject_did": field("subjectDid"), "subject_collection": field("subjectCollection")]
        case .follow, .block:
            return ["subject_did": field("subject")]
        case .like:
            return ["subject": field("subject"), "subject_did": field("subjectDid"), "subject_collection": field("subjectCollection")]
        case .progress:
            return ["equipped_badge": field("equippedBadge"), "claimed_level": field("claimedLevel"), "updated_at": field("updatedAt")]
        case .referral:
            return ["referrer_did": field("referrer"), "via": field("via")]
        case .preferences:
            let graph = BskyGraph.Settings(r)
            func list(_ dids: [String]) -> JSONValue { .array(dids.prefix(BskyGraph.maxExceptions).map(JSONValue.string)) }
            return ["follows": .bool(graph.follows), "blocks": .bool(graph.blocks),
                    "unfollowed": list(graph.unfollowed), "unblocked": list(graph.unblocked)]
        default:
            return [:]
        }
    }

    /// An amount in a dimension (`collections.js#unitCols`).
    private static func isMeasured(_ r: JSONObject) -> Bool {
        r["dimension"]?.stringValue.flatMap(MeasureDimension.init(rawValue:)) != nil
            && (!jsTruthy(r["inputMethod"]) || r["inputMethod"]?.stringValue == InputMethod.value.rawValue)
    }

    /// Each collection's `notify`, less what every notice has.
    private static func notices(_ r: JSONObject, _ collection: TrackerCollection, uri: String) -> [JSONObject] {
        func notice(_ type: String, to did: JSONValue?, key: String? = nil, subject: JSONValue?, in nsid: JSONValue?,
                    record: JSONObject = [:]) -> [JSONObject] {
            guard let did = did?.stringValue, !did.isEmpty else { return [] }
            return [["key": .string(key ?? uri), "recipient_did": .string(did), "type": .string(type), "subject_uri": subject ?? .null,
                     "subject_collection": nsid ?? .null, "record": .object(record)]]
        }
        let challenge = JSONValue.string(TrackerCollection.challenge.nsid)
        switch collection {
        case .challenge:
            return (r["allowlist"]?.arrayValue ?? []).flatMap { did in
                notice("challenge_invite", to: did, key: "\(uri)::invite::\(did.stringValue ?? "")", subject: .string(uri), in: challenge,
                       record: ["name": r["name"] ?? .null])
            }
        case .challengeParticipant:
            let joined = r["challenge"]?.stringValue ?? r["challenge"]?.objectValue?["uri"]?.stringValue
            return notice("challenge_join", to: joined.flatMap(owner).map(JSONValue.string), key: "\(uri)::join", subject: joined.map(JSONValue.string), in: challenge,
                          record: ["displayName": r["displayName"] ?? .null])
        case .comment where r["visibility"]?.stringValue != "unlisted":
            return notice("comment", to: r["subjectDid"], subject: r["subject"], in: r["subjectCollection"],
                          record: ["text": .string(JSText.utf16Prefix(r["text"]?.stringValue ?? "", 300))])
        case .follow:
            return notice("follow", to: r["subject"], subject: .string(uri), in: .string(collection.nsid))
        case .like:
            return notice("like", to: r["subjectDid"] ?? r["subject"]?.stringValue.flatMap(owner).map(JSONValue.string),
                          subject: r["subject"], in: r["subjectCollection"])
        case .referral:
            return notice("referral", to: r["referrer"], subject: .string(uri), in: .string(collection.nsid))
        default:
            return []
        }
    }

    /// `uri.split('/')[2]`.
    private static func owner(_ uri: String) -> String? {
        let parts = uri.split(separator: "/", omittingEmptySubsequences: false)
        return parts.count > 2 ? String(parts[2]) : nil
    }

    // MARK: Views

    /// How many rows name each key, the keys in the order first met.
    private struct Tally: Sendable {
        private(set) var keys: [String] = []
        private var counts: [String: Int] = [:]

        init(_ rows: [JSONObject] = [], by key: (JSONObject) -> String? = { _ in nil }) {
            for row in rows { if let key = key(row) { add(key) } }
        }

        subscript(key: String) -> Int { counts[key] ?? 0 }

        mutating func add(_ key: String) {
            if counts[key] == nil { keys.append(key) }
            counts[key, default: 0] += 1
        }
    }

    /// `computeEdges`: sql/032's pairs of who follows and who blocks whom, this
    /// app's own records and the Bluesky ones that count.
    private static func edges(_ tables: [String: [JSONObject]]) -> [String: [JSONObject]] {
        struct Pair: Hashable {
            var did: String?
            var subject: String?

            init(_ row: JSONObject) {
                did = row["did"]?.stringValue
                subject = row["subject_did"]?.stringValue
            }
        }
        func rows(_ name: String) -> [JSONObject] { tables["trackerapp_\(name)_records"] ?? [] }
        let settings = Dictionary((tables[settings] ?? []).map { ($0["did"]?.stringValue, $0) }, uniquingKeysWith: { _, last in last })
        func both(_ kind: BskyGraph.Kind, except: String, _ counts: (Pair) -> Bool = { _ in true }) -> [JSONObject] {
            let native = rows(kind.rawValue)
            var seen = Set(native.map(Pair.init))
            let more = rows("bsky_\(kind.rawValue)").filter { row in
                let pair = Pair(row)
                guard pair.did != pair.subject, let subject = pair.subject, counts(pair),
                      settings[pair.did]?[except]?.arrayValue?.contains(.string(subject)) != true else { return false }
                return seen.insert(pair).inserted
            }
            return (native + more).map { $0.filter { ["did", "subject_did", "indexed_at"].contains($0.key) } }
        }
        let blocks = both(.block, except: "unblocked"), blocked = Set(blocks.map(Pair.init))
        let here = Set(((tables[Self.settings] ?? []) + rows("tracker")).compactMap { $0["did"]?.stringValue })
        let follows = both(.follow, except: "unfollowed") { here.contains($0.subject ?? "") }
        return ["trackerapp_follow_edges": follows.filter { !blocked.contains(Pair($0)) }, "trackerapp_block_edges": blocks]
    }

    /// `computeViews`: sql/014 discovery, sql/033's feed entries, sql/018
    /// referrals, sql/039's challenge leaderboard and sql/035's levels.
    private static func views(_ tables: [String: [JSONObject]], people: PreviewPeople, exempt: Set<String>) -> [String: [JSONObject]] {
        func rows(_ name: String) -> [JSONObject] { tables["trackerapp_\(name)_records"] ?? [] }
        func did(_ row: JSONObject) -> String? { row["did"]?.stringValue }
        let trackers = rows("tracker"), entries = rows("entry"), follows = rows("follow")

        // An account's own handle: MAX(handle) over what it wrote.
        var handles: [String: String] = [:]
        for row in trackers + entries + follows {
            guard let did = did(row), let handle = row["handle"]?.stringValue, handle != "unknown" else { continue }
            if handles[did].map({ handle > $0 }) ?? true { handles[did] = handle }
        }

        let saves = Tally(trackers) { $0["source_uri"]?.stringValue }
        let discovery = trackers.filter { $0["visibility"]?.stringValue == "public" && $0["archived_at"]?.isNull != false }.map { t in
            var out = t.filter { ["uri", "did", "handle", "kind", "name", "description", "icon", "visibility", "created_at", "record"].contains($0.key) }
            out["unit"] = t["unit"] ?? .null
            out["save_count"] = .int(saves[t["uri"]?.stringValue ?? ""])
            return out
        }
        // A public entry whose tracker is public now, or isn't indexed.
        let shown = Dictionary(trackers.map { ($0["uri"], $0["visibility"]?.stringValue == "public") }, uniquingKeysWith: { _, last in last })
        let feed = entries.filter { $0["visibility"]?.stringValue == "public" && shown[$0["tracker_uri"]] ?? true }
        let referred = Tally(rows("referral")) { $0["referrer_did"]?.stringValue }
        let referrals = referred.keys.map { did -> JSONObject in
            ["referrer_did": .string(did), "handle": handles[did].map(JSONValue.string) ?? .null, "referrals": .int(referred[did])]
        }
        let leaderboard = leaderboard(rows("challenge"), rows("challenge_participant"), trackers, entries)
        let levels = levels(rows, handles: handles, referred: referred, people: people, exempt: exempt)
        return [
            "trackerapp_tracker_discovery": discovery,
            "trackerapp_feed_entries": feed,
            "trackerapp_referrals": referrals,
            "trackerapp_challenge_leaderboard": leaderboard,
            "trackerapp_levels": levels,
            // sql/038 (web D-66): the views beside those, which differ from
            // them only by who a moderator keeps off the feeds or took down.
            // With nobody moderated each is the one it stands beside;
            // `PreviewModeration.rows` filters both as they are read.
            "trackerapp_profile_entries": feed,
            "trackerapp_profile_trackers": discovery,
            "trackerapp_xp_leaderboard": levels,
            "trackerapp_challenge_discovery": rows("challenge").filter { $0["visibility"]?.stringValue == "public" },
            "trackerapp_challenge_standings": leaderboard,
        ]
    }

    /// `timestamptz::date` in a UTC session.
    private static func date(_ value: JSONValue?) -> String? {
        value?.stringValue.flatMap { JSDate.parse($0, cal: utc) }.map { utc.dayKey($0) }
    }

    /// What sql/039 scores a challenge by (`appview.mjs#boardMeasureOf`), or
    /// nil for one it can't: a form's total, a latest reading, a game.
    private static func boardMeasure(_ c: JSONObject) -> String? {
        let goal = c["goal"]?.objectValue ?? [:]
        func goalIs(_ key: String, _ value: String) -> Bool { goal[key]?.stringValue == value }
        let substrate = c["substrate"]?.stringValue ?? ""
        if substrate == "project" { return "steps" }
        guard ["number", "time", "list", "dataset"].contains(substrate) else { return nil }
        if goalIs("type", "streak") { return c["record"]?.objectValue?["winBy"]?.stringValue == "periods" ? "periods" : "run" }
        if substrate == "dataset" {
            guard goalIs("type", "reach") else { return nil }
            if goalIs("basis", "count") { return "rows" }
            return goalIs("basis", "field") && goalIs("aggregation", "sum") ? "column" : nil
        }
        return goalIs("type", "reach") && goalIs("aggregation", "mean") && substrate == "number" ? "average" : "total"
    }

    /// The longest run of days, weeks, months or years that count, or how many
    /// of them do (`appview.mjs#streakScore`): one counts once it holds as many
    /// days as the goal's cadence asks for. `days` are day keys.
    private static func streakScore(_ measure: String, _ goal: JSONObject?, _ days: Set<String>) -> Int {
        let cadence = goal?["cadence"]?.objectValue
        let every = cadence?["frequency"]?.stringValue ?? ""
        let most = ["weekly": 7, "monthly": 28, "yearly": 365][every] ?? 1
        let need = max(1, min(cadence?["timesPerPeriod"]?.intValue ?? 1, most))
        func period(_ day: String) -> Int? {
            let parts = day.split(separator: "-").compactMap { Int($0) }
            guard parts.count == 3, let at = JSDate.parse("\(day)T00:00:00.000Z", cal: utc) else { return nil }
            let n = Int((at.timeIntervalSince1970 / 86400).rounded(.down))
            switch every {
            case "weekly": return Int((Double(n - 4) / 7).rounded(.down))
            case "monthly": return parts[0] * 12 + parts[1]
            case "yearly": return parts[0]
            default: return n
            }
        }
        let met = Dictionary(grouping: days.compactMap(period), by: { $0 }).filter { $0.value.count >= need }.keys.sorted()
        if measure == "periods" { return met.count }
        var (best, run) = (0, 0)
        for (i, p) in met.enumerated() {
            run = i > 0 && met[i - 1] == p - 1 ? run + 1 : 1
            best = max(best, run)
        }
        return best
    }

    /// A column a challenge adds up, in a tracker's record: there, public
    /// still, and meaning what the challenge's own does.
    private static func countsColumn(_ key: String?, of tracker: JSONObject?, for c: JSONObject) -> Bool {
        func column(_ fields: JSONValue?) -> JSONObject? {
            fields?.arrayValue?.lazy.compactMap(\.objectValue).first { $0["key"]?.stringValue == key }
        }
        guard let mine = column(tracker?["record"]?.objectValue?["fields"]), mine["visibility"]?.stringValue != "private" else { return false }
        guard let theirs = column(c["template"]?.objectValue?["fields"]) else { return true }
        func word(_ column: JSONObject, _ name: String, _ absent: String) -> String {
            (column[name]?.stringValue ?? column[name]?.intValue.map(String.init) ?? absent)
                .trimmingCharacters(in: .whitespaces).lowercased()
        }
        return [("type", "number"), ("dimension", ""), ("unit", ""), ("scale", "0")]
            .allSatisfy { word(mine, $0.0, $0.1) == word(theirs, $0.0, $0.1) }
    }

    /// Every challenge sql/039 can score: one participant per challenge and
    /// account, scored on a tracker that measures what the challenge does
    /// (any tracker, for one won on days),
    /// whatever its visibility (joining is the grant).
    private static func leaderboard(_ challenges: [JSONObject], _ participants: [JSONObject], _ trackers: [JSONObject],
                                    _ entries: [JSONObject]) -> [JSONObject] {
        func text(_ row: JSONObject, _ column: String) -> String? { row[column]?.stringValue }
        let challenge = Dictionary(challenges.map { (text($0, "uri"), $0) }, uniquingKeysWith: { _, last in last })
        let dimension = Dictionary(trackers.map { (text($0, "uri"), text($0, "dimension")) }, uniquingKeysWith: { _, last in last })
        let byURI = Dictionary(trackers.map { (text($0, "uri"), $0) }, uniquingKeysWith: { _, last in last })
        let byTracker = Dictionary(grouping: entries) { text($0, "tracker_uri") }

        var order: [String] = []
        var newest: [String: JSONObject] = [:]
        for p in participants {
            guard let of = text(p, "challenge_uri"), !of.isEmpty, text(p, "tracker_uri")?.isEmpty == false, let did = text(p, "did") else { continue }
            let key = "\(of)|\(did)"
            guard let held = newest[key] else {
                order.append(key)
                newest[key] = p
                continue
            }
            if text(p, "created_at") ?? "" >= text(held, "created_at") ?? "" { newest[key] = p }
        }
        return order.compactMap { newest[$0] }.compactMap { p -> JSONObject? in
            guard let c = challenge[text(p, "challenge_uri")], let measure = boardMeasure(c) else { return nil }
            if let allowed = c["allowlist"]?.arrayValue, !allowed.isEmpty, !allowed.contains(p["did"] ?? .null) { return nil }
            let tracker = text(p, "tracker_uri")
            let onDays = measure == "run" || measure == "periods"
            guard onDays || (dimension[tracker] ?? nil) == text(c, "dimension") else { return nil }
            func row(_ total: JSONValue, _ days: Int) -> JSONObject {
                ["challenge_uri": p["challenge_uri"] ?? .null, "participant_did": p["did"] ?? .null,
                 "participant_handle": p["handle"] ?? .null, "total": total, "days_logged": .int(days),
                 "rank_by": "total", "score": total, "measure": .string(measure)]
            }
            if measure == "steps" {
                guard let mine = byURI[tracker], text(mine, "did") == text(p, "did") else { return nil }
                let steps = mine["record"]?.objectValue?["milestones"]?.arrayValue ?? []
                return row(.int(steps.count { $0.objectValue?["done"] == .bool(true) && !jsTruthy($0.objectValue?["trackerUri"]) }), 0)
            }
            let key = c["goal"]?.objectValue?["key"]?.stringValue
            if measure == "column", !countsColumn(key, of: byURI[tracker], for: c) { return nil }
            let (from, to) = (date(c["start_date"]), date(c["end_date"]))
            let counted = (byTracker[tracker] ?? []).filter { e in
                let day = text(e, "entry_date") ?? ""
                return text(e, "did") == text(p, "did") && (from.map { day >= $0 } ?? true) && (to.map { day <= $0 } ?? true)
            }
            guard !counted.isEmpty else { return nil }
            if onDays {
                // A No is a 0, and no day done.
                let done = counted.filter { e in e["value"]?.doubleValue.map { $0 > 0 } ?? true }
                return row(.int(streakScore(measure, c["goal"]?.objectValue, Set(done.compactMap { text($0, "entry_date") }))),
                           Set(counted.map { text($0, "entry_date") }).count)
            }
            func figure(_ entry: JSONObject) -> Int? {
                guard measure == "column" else { return entry["value"]?.intValue }
                return entry["fields"]?.arrayValue?.lazy.compactMap(\.objectValue).first { $0["key"]?.stringValue == key }?["value"]?.intValue
            }
            let values = counted.compactMap(figure), sum = values.reduce(0, &+)
            let total: JSONValue = switch measure {
            case "rows": .int(counted.count)
            case _ where values.isEmpty: .null
            case "average": .double(Double(sum) / Double(values.count))
            default: .int(sum)
            }
            return row(total, Set(counted.map { text($0, "entry_date") }).count)
        }
    }

    /// sql/035, written out again as the web's stand-in does (`appview.mjs`)
    /// and not read from `Leveling`, whose own count the tests hold to it: a
    /// day's first four trackers 20, 10, 6 and 4, an app's worth half; a week
    /// with four days; the first three steps of a day; what each tracker
    /// reached, its best one a month and the month's best three; the caps.
    private static func levels(_ rows: (String) -> [JSONObject], handles: [String: String], referred: Tally, people: PreviewPeople,
                               exempt: Set<String>) -> [JSONObject] {
        func did(_ row: JSONObject) -> String? { row["did"]?.stringValue }
        struct Days { var byHand = 0, automatic = 0, active = 0, xp = 0, weeks = 0 }
        let dayXp = [0, 20, 30, 36, 40]

        var entered = Tally()
        var logged: [String: [Int: [String: Bool]]] = [:] // did, day, tracker, by hand
        for e in rows("entry") where e["backfill"] != .bool(true) {
            guard let did = did(e), let day = CheckinModel.number(ofDay: e["entry_date"]?.stringValue) else { continue }
            if let written = JSDate.parseMs(e["created_at"]?.stringValue, cal: utc) {
                let late = JSEpoch.floorDiv(Int(written), JSEpoch.msPerDay) - day
                guard late >= -1, late <= 7 else { continue }
            }
            entered.add(did)
            let tracker = e["tracker_uri"]?.stringValue ?? ""
            let held = logged[did]?[day]?[tracker] ?? false
            logged[did, default: [:]][day, default: [:]][tracker] = held || e["auto"] != .bool(true)
        }
        let logs = logged.mapValues { days in
            var out = Days(active: days.count), weeks: [Int: Int] = [:]
            for (day, trackers) in days {
                let hand = trackers.values.count { $0 }
                out.byHand += hand
                out.automatic += trackers.count - hand
                out.xp += (dayXp[min(hand, 4)] + dayXp[min(trackers.count, 4)]) / 2
                weeks[CheckinModel.monday(of: day), default: 0] += 1
            }
            out.weeks = weeks.values.count { $0 >= 4 }
            return out
        }
        let trackers = Tally(rows("tracker"), by: did)
        var steps: [String: [String: Int]] = [:] // did, the day ticked
        for t in rows("tracker") where t["kind"]?.stringValue == "project" {
            for step in (t["milestones"]?.arrayValue ?? []).compactMap(\.objectValue) where step["done"] == .bool(true) && (step["trackerUri"]?.stringValue ?? "").isEmpty {
                steps[did(t) ?? "", default: [:]][String((step["doneAt"]?.stringValue ?? "").prefix(10)), default: 0] += 1
            }
        }
        var reached: [String: Int] = [:], months: [String: [String: [Int]]] = [:] // did, the month, each tracker's best
        for t in rows("tracker") {
            var best: [String: Int] = [:]
            for r in (t["record"]?.objectValue?["reached"]?.arrayValue ?? []).compactMap(\.objectValue) {
                guard let xp = ["goal": 100, "project": 100, "checkpoint": 25][r["kind"]?.stringValue ?? ""] else { continue }
                reached[did(t) ?? "", default: 0] += 1
                let month = String((r["at"]?.stringValue ?? "").prefix(7))
                best[month] = max(best[month] ?? 0, xp)
            }
            for (month, xp) in best { months[did(t) ?? "", default: [:]][month, default: []].append(xp) }
        }
        let folders = Tally(rows("folder"), by: did), made = Tally(rows("challenge"), by: did)
        let joined = Tally(rows("challenge_participant"), by: did), follows = Tally(rows("follow"), by: did)
        let likes = Tally(rows("like").filter { !exempt.contains($0["uri"]?.stringValue ?? "") }, by: did)
        let progress = Dictionary(rows("progress").map { (did($0), $0) }, uniquingKeysWith: { _, last in last })

        var known: Set<String> = []
        let everyone = [entered, trackers, folders, made, joined, follows, likes, referred].flatMap(\.keys).filter { known.insert($0).inserted }
        return everyone.map { did in
            let log = logs[did] ?? Days(), ticked = (steps[did] ?? [:]).values
            var xp = log.xp + log.weeks * 30 + ticked.reduce(0) { $0 + min($1, 3) } * 30
            for month in (months[did] ?? [:]).values { xp += month.sorted(by: >).prefix(3).reduce(0, +) }
            xp += min(trackers[did], 5) * 20 + min(folders[did], 5) * 8 + min(made[did], 5) * 50 + min(joined[did], 10) * 30
            xp += min(follows[did], 20) * 6 + min(likes[did], 100) * 2 + referred[did] * 100
            var out: JSONObject = [
                "did": .string(did), "handle": progress[did]?["handle"] ?? handles[did].map(JSONValue.string) ?? .null,
                "manual_entries": .int(log.byHand), "auto_entries": .int(log.automatic), "active_days": .int(log.active),
            ]
            out["milestones"] = .int(ticked.reduce(0, +))
            out["trackers"] = .int(trackers[did])
            out["folders"] = .int(folders[did])
            out["challenges_created"] = .int(made[did])
            out["challenges_joined"] = .int(joined[did])
            out["follows"] = .int(follows[did])
            out["likes"] = .int(likes[did])
            out["equipped_badge"] = progress[did]?["equipped_badge"] ?? .null
            out["xp"] = .int(people[did]?.xp ?? xp)
            out["referrals"] = .int(referred[did])
            out["full_weeks"] = .int(log.weeks)
            out["reached"] = .int(reached[did] ?? 0)
            return out
        }
    }
}
#endif
