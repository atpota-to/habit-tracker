// `-route`'s shortcuts (docs/ios/README.md A4.3): a fixture's keys are made
// of dates, so a record is asked for by name, as the web's harness takes it
// (`scripts/preview/shoot.mjs#resolvePath`, `socialFixture.mjs#socialPath`):
// `detail:Run`, `settings:Run/goal`, `activity:Mira/Run`,
// `space:Rowan/Crew km`, `board:<title>`, `area:Body`, `group:longrun`. A
// path is itself.

#if DEBUG
import Foundation

struct PreviewRoutes {
    /// A record with a name.
    private struct Named {
        var uri: String
        var name: String
    }

    let records: PreviewRecordsAt
    /// Whether the account's spaces are served.
    let servesSpaces: Bool

    /// The `FRIENDS` of the fixtures, whom `person:` finds without `-social`.
    private static let friends = [
        ("mira", "Mira Okafor"), ("jonas", "Jonas Berg"), ("sam", "Sam Lee"), ("ana", "Ana Ruiz"),
        ("tomas", "Tomas Kral"), ("priya", "Priya Nair"), ("ben", "Ben Ortiz"),
    ].map { key, name in PreviewPerson(key: key, did: "did:plc:preview7friend7\(key)", handle: "", displayName: name) }

    private static let alex = ["me", "you", "alex", "alex rivera"]

    private var me: PreviewTransport.Account { records.owner }

    func isOwner(_ label: String) -> Bool {
        Self.alex.contains(lower(label)) || label == me.did || PreviewPeople.lower(label) == me.handle
    }

    func path(_ raw: String) throws -> String {
        if raw.hasPrefix("/") { return raw }
        guard let colon = raw.firstIndex(of: ":") else {
            throw PreviewArgumentError("-route \(raw): want a path starting with / or a shortcut like detail:Run")
        }
        let head = String(raw[..<colon]), arg = String(raw[raw.index(after: colon)...])
        if let theirs = try theirs(head, arg) { return theirs }
        let (label, tail) = Self.parted(arg)

        switch head {
        case "detail", "tracker": return address(try tracker(label, raw).uri)
        case "history", "log": return address(try tracker(label, raw).uri, head)
        case "settings": return address(try tracker(label, raw).uri, tail.isEmpty ? "edit" : "edit/\(tail)")
        case "activity": return "/activity/\(me.did)/\(Self.rkey(try latest(tracker(label, raw))))"
        case "activity-link": return address(try latest(tracker(label, raw)))
        case "checkin": return "/check-in/\(URIComponent.encode(arg))"
        case "done": return "/check-in/\(URIComponent.encode(arg))/done"
        case "checkins": return "/check-ins/\(URIComponent.encode(arg))"
        case "challenge": return "/challenge/\(me.did)/\(Self.rkey(try own(.challenge, arg, "challenge").uri))"
        case "challenge-link": return address(try own(.challenge, arg, "challenge").uri)
        case "area", "folder": return address(try own(.folder, arg, "area").uri)
        case "board": return "/trackers/board?board=\(Self.rkey(try find(arg, in: named([.dashboard], by: "title"), "board").uri))"
        case "person":
            let page = tail.isEmpty ? "" : "/\(tail)"
            if isOwner(label) { return "/profile/\(me.handle)\(page)" }
            guard let friend = Self.friends.first(where: { Self.names($0, lower(label)) }) else {
                throw PreviewArgumentError("-route \(raw): no friend named \(label). Have: \(Self.friends.map(\.displayName).joined(separator: ", "))")
            }
            return "/profile/\(friend.did)\(page)"
        case "space":
            guard servesSpaces else { throw PreviewArgumentError("-route \(raw): space:<Tracker> needs -spaces") }
            if !tail.isEmpty, let member = records.group.first(where: { [lower($0.displayName), lower($0.handle), $0.did].contains(lower(label)) }) {
                let (name, page) = Self.parted(tail)
                return address(try find(name, in: spaceTrackers(of: member.did), "space tracker of \(member.displayName)'s").uri, page)
            }
            return address(try find(label, in: spaceTrackers(of: me.did), "space tracker").uri, tail)
        case "group":
            guard let groups = records.groups else { throw PreviewArgumentError("-route \(raw): group:<name> needs -groups") }
            return "/friends/groups?group=\(try groups.named(arg, "-route \(raw)").handle)"
        default:
            throw PreviewArgumentError("-route \(raw): no shortcut \(head):")
        }
    }

    // MARK: The account's

    private func named(_ collections: [TrackerCollection], by key: String = "name") -> [Named] {
        guard let repo = records.account.repo(me.did) else { return [] }
        return collections.flatMap { repo[$0.nsid] }.compactMap { row in row.value[key]?.stringValue.map { Named(uri: row.uri, name: $0) } }
    }

    private func own(_ collection: TrackerCollection, _ label: String, _ what: String) throws -> Named {
        try find(label, in: named([collection]), what)
    }

    /// One of the account's trackers, one of its own in a space after those.
    private func tracker(_ label: String, _ raw: String) throws -> Named {
        let trackers = named(Substrate.order.map(\.collection))
        if let hit = first(label, in: trackers + (servesSpaces ? spaceTrackers(of: me.did) : [])) { return hit }
        if records.directory == nil, Self.friends.contains(where: { Self.names($0, lower(label)) }) {
            throw PreviewArgumentError("-route \(raw): someone else's records need -social or -fixture signed-out (their repos are served then)")
        }
        return try find(label, in: trackers, "tracker")
    }

    private func spaceTrackers(of did: String) -> [Named] {
        records.account.repos.filter { $0.space != nil && $0.did == did }.flatMap { repo in
            repo.collections.filter { ![.entry, .entryPart, .folder, .folderPart, .challengeParticipant].map(\TrackerCollection.nsid).contains($0.nsid) }
                .flatMap(\.rows).compactMap { row in row.value["name"]?.stringValue.map { Named(uri: row.uri, name: $0) } }
        }
    }

    /// The last of a tracker's entries.
    private func latest(_ tracker: Named) throws -> String {
        let rows = records.account.repo(me.did)?[TrackerCollection.entry.nsid] ?? []
        guard let entry = Self.oldestFirst(rows.filter { $0.value["tracker"]?.stringValue == tracker.uri }).last else {
            throw PreviewArgumentError("\(tracker.name) has no entries in the fixture")
        }
        return entry.uri
    }

    // MARK: Someone else's

    /// `socialPath`: nil when it names nobody else, or nobody is served.
    private func theirs(_ head: String, _ arg: String) throws -> String? {
        guard let people = records.directory else { return nil }
        let (label, tail) = Self.parted(arg)
        if head == "challenge" || head == "challenge-link" {
            let made = records.people.repos.lazy.flatMap { $0[TrackerCollection.challenge.nsid] }
            guard let row = made.first(where: { lower($0.value["name"]?.stringValue ?? "") == lower(arg) }) else { return nil }
            return head == "challenge" ? "/challenge/\(row.did)/\(row.rkey)" : address(row.uri)
        }
        guard let person = people.named(label) else { return nil }
        let repo = records.people.repo(person.did)
        func trackers() -> [Named] {
            (repo?.collections ?? []).filter { nsid in Substrate.order.contains { $0.collection.nsid == nsid.nsid } }.flatMap(\.rows)
                .compactMap { row in row.value["name"]?.stringValue.map { Named(uri: row.uri, name: $0) } }
        }
        switch head {
        case "person":
            return "/profile/\(person.did)\(tail.isEmpty ? "" : "/\(tail)")"
        case "activity", "activity-link":
            var entries = Self.oldestFirst(repo?[TrackerCollection.entry.nsid] ?? [])
            if tail.isEmpty {
                entries.removeAll { $0.value["visibility"]?.stringValue != "public" }
            } else {
                let tracker = try find(tail, in: trackers(), "tracker of \(person.displayName)'s").uri
                entries.removeAll { $0.value["tracker"]?.stringValue != tracker }
            }
            guard let entry = tail.isEmpty ? Self.leadOfNewestCard(entries) : entries.last else {
                throw PreviewArgumentError("\(person.displayName) has no entries\(tail.isEmpty ? "" : " on \(tail)")")
            }
            return head == "activity" ? "/activity/\(person.did)/\(entry.rkey)" : address(entry.uri)
        case "detail", "tracker", "history", "log", "settings":
            guard !tail.isEmpty else { return nil }
            let (name, section) = head == "settings" ? Self.parted(tail) : (tail, "")
            let page = ["history": "history", "log": "log", "settings": "edit"][head] ?? ""
            return address(try find(name, in: trackers(), "tracker of \(person.displayName)'s").uri,
                           [page, section].filter { !$0.isEmpty }.joined(separator: "/"))
        default:
            return nil
        }
    }

    /// `leadOfNewestCard`: the first entry of the newest card, the one its
    /// likes and replies hang off. A card is one day's, each entry within the
    /// hour of the one before.
    private static func leadOfNewestCard(_ entries: [PreviewRow]) -> PreviewRow? {
        let utc = JSCalendar(timeZone: TimeZone(secondsFromGMT: 0)!)
        let dated = entries.map { (row: $0, at: JSDate.parseMs($0.value["createdAt"]?.stringValue, cal: utc) ?? 0) }
        let sorted = dated.enumerated().sorted { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }.map(\.element)
        guard var i = sorted.indices.last else { return nil }
        while i > 0, sorted[i - 1].row.value["date"] == sorted[i].row.value["date"], sorted[i].at - sorted[i - 1].at <= 3_600_000 { i -= 1 }
        return sorted[i].row
    }

    // MARK: Words

    /// `recordPath`: a record's permalink, in a space or not.
    private func address(_ uri: String, _ page: String = "") -> String {
        let base = SpaceURI.isSpace(uri) ? "/space/\(uri.dropFirst(SpaceURI.prefix.count))" : "/profile/\(uri.dropFirst("at://".count))"
        return page.isEmpty ? base : "\(base)/\(page)"
    }

    private func first(_ label: String, in list: [Named]) -> Named? {
        list.first { lower($0.name) == lower(label) }
    }

    private func find(_ label: String, in list: [Named], _ what: String) throws -> Named {
        guard let hit = first(label, in: list) else {
            throw PreviewArgumentError("No \(what) named \(label) in the fixture. Have: \(list.map(\.name).joined(separator: ", "))")
        }
        return hit
    }

    private func lower(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }

    private static func names(_ p: PreviewPerson, _ label: String) -> Bool {
        let name = p.displayName.lowercased()
        return p.key == label || name == label || name.split(separator: " ").first.map(String.init) == label
    }

    private static func parted(_ arg: String) -> (String, String) {
        guard let slash = arg.firstIndex(of: "/") else { return (arg, "") }
        return (String(arg[..<slash]), String(arg[arg.index(after: slash)...]))
    }

    private static func rkey(_ uri: String) -> String {
        uri.split(separator: "/").last.map(String.init) ?? ""
    }

    private static func oldestFirst(_ rows: [PreviewRow]) -> [PreviewRow] {
        func key(_ row: PreviewRow) -> (String, String) { (row.value["date"]?.stringValue ?? "", row.value["createdAt"]?.stringValue ?? "") }
        return rows.enumerated().sorted { a, b in
            let (x, y) = (key(a.element), key(b.element))
            return x == y ? a.offset < b.offset : x < y
        }.map(\.element)
    }
}
#endif
