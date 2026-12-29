// A variant's records at a moment (docs/ios/README.md A4.3): the default
// account's, changed as the variant's file says, moved to the day asked for,
// and without what hasn't happened yet. It is what `fixture.mjs`,
// `buildSpaceFixture` and `socialFixture.mjs` build there, which
// `PreviewWorldTests` holds it to, hash by hash.

#if DEBUG
import Foundation

struct PreviewRecordsAt: Sendable {
    /// One of the bundled files, by its whole name.
    typealias Reader = (String) throws -> JSONObject

    /// The moment they were built at, as `-now` takes it.
    let built: String
    /// The account's repo, and everyone's in its spaces.
    let account: PreviewRepos
    /// Everyone else's public repos; none when they aren't served.
    let people: PreviewRepos
    /// What `-social` adds to the account's own: a like, two Bluesky follows.
    let own: PreviewRepos
    /// This device's check-in times, and Later.
    let device: JSONObject
    let owner: PreviewTransport.Account
    let spaces: [PreviewHost.Space]
    let members: [String: [SpaceMember]]
    /// The group's members, by name.
    let group: [PreviewPerson]
    /// Everyone, when they are served.
    let directory: PreviewPeople?
    let supporters: [JSONObject]
    /// The likes a level leaves out.
    let exempt: Set<String>
    /// When the notifications were last read, with `-unread`.
    let notificationsSeen: Date?
    /// The private parts the saved snapshot holds though the personal space
    /// isn't served: read in a session where it was.
    let keptParts: Set<String>
    /// The Atmosphere Groups, with `-groups`; what they hold is no part of
    /// `account`, `spaces` or `members`.
    let groups: PreviewGroups?

    /// `fixture-<variant>.json`, as `preview-fixtures.mjs#previewFile` names it.
    static func file(_ variant: String) -> String {
        "fixture-\(variant == "artboard" ? "default" : variant.replacing(",", with: "+").replacing(":", with: "-")).json"
    }

    /// - Parameter withPeople: the people's file is the largest, and read
    ///   only when they are served.
    init(variant: String, spaces mode: PreviewArguments.Spaces, now: String?, cal: JSCalendar, withPeople: Bool, withGroups: Bool = false,
         read: Reader) throws {
        let base = try read("fixture-default.json")
        let known = (base["variants"]?.arrayValue ?? []).compactMap(\.stringValue)
        guard variant == "artboard" || known.contains(variant) else {
            throw PreviewArgumentError("-fixture \(variant): want default | \(known.joined(separator: " | ")) | signed-out")
        }
        let patch = variant == "artboard" ? [:] : try read(Self.file(variant))
        let others = withPeople ? try read("fixture-people.json") : nil

        var account = try PreviewRepos(json: base["repos"])
        try account.apply(json: patch)
        var people = try PreviewRepos(json: others?["repos"], shapes: (others?["shapes"]?.arrayValue ?? []).compactMap(\.objectValue))
        var own = try PreviewRepos(json: others?["own"])
        if withPeople {
            try people.apply(json: patch["people"]?.objectValue)
            try own.apply(json: patch["own"]?.objectValue)
        }

        var groups = withGroups ? try PreviewGroups(json: read("fixture-groups.json")) : nil

        // The moments: the one they were built at, and the one asked for.
        guard let zone = base["zone"]?.stringValue.flatMap(TimeZone.init(identifier:)), let built = base["built"]?.stringValue else {
            throw PreviewArgumentError("fixture-default.json doesn't say when it was built")
        }
        let from = JSCalendar(timeZone: zone)
        guard let builtAt = JSDate.parse(Self.whole(built), cal: from), let moment = Self.moment(now ?? built, cal: cal) else {
            throw PreviewArgumentError("-now \(now ?? built): not a date-time (try 2026-10-18T20:20)")
        }
        let days = Self.days(from: from.parts(of: builtAt), to: cal.parts(of: moment))
        // Rows another weekday changes, still dated on the day they were built.
        let weekday = patch["days"]?.objectValue?[String((days % 7 + 7) % 7)]?.objectValue
        try account.apply(json: weekday)

        var records: [String: JSONObject] = [:]
        for row in account.rows + people.rows + own.rows + (groups?.repos.rows ?? []) { records[row.uri] = row.value }
        let fixed = Set((base["fixed"]?.arrayValue ?? []).compactMap(\.stringValue))
        var shift = PreviewShift(from: from, to: cal, days: days, fixed: fixed, records: records)

        // Figures counted back from the moment itself, not set by the clock.
        let since = moment.timeIntervalSince(builtAt)
        var counted: [String: [String: JSONValue]] = [:]
        for item in (patch["minutes"]?.arrayValue ?? []).compactMap(\.arrayValue) {
            guard item.count == 2, let uri = item[0].stringValue, let value = records[uri] else { continue }
            for key in (item[1].arrayValue ?? []).compactMap(\.stringValue) {
                guard let at = value[key]?.stringValue.flatMap({ JSDate.parse($0, cal: from) }) else { continue }
                counted[uri, default: [:]][key] = .string(ISOTime.string(at.addingTimeInterval(since)))
            }
        }
        // What a build before its moment leaves out.
        let brought = Set((try PreviewRepos(json: weekday?["put"])).rows.map(\.uri))
        let soon = Set((patch["soon"]?.arrayValue ?? []).compactMap { $0.arrayValue?.first?.stringValue }).union(brought)

        account = account.mapRows { row in
            var out = shift.moved(row)
            if let now = counted[row.uri] { out.value.merge(now) { _, new in new } }
            let written = row.isOurs ? out.value["createdAt"] : out.value["createdAt"] ?? out.value["playedTime"]
            if !row.isOurs || soon.contains(row.uri), let at = written?.stringValue.flatMap({ JSDate.parse($0, cal: cal) }), at > moment { return nil }
            return out
        }
        let did = base["account"]?.objectValue?["did"]?.stringValue ?? ""
        account.sortByKey(TrackerCollection.entry.nsid, did: did)

        people = Self.happened(people.mapRows { shift.moved($0) }, by: moment, cal: cal)
        let entries = Set(people.rows.lazy.filter { $0.collection == TrackerCollection.entry.nsid }.map(\.uri))
        own = own.mapRows { shift.moved($0) }.mapRows { row in
            Self.isLater(row.value, than: moment, cal: cal) || !Self.isAttached(row, to: entries, of: people) ? nil : row
        }
        groups?.move(by: &shift, since: since)
        self.groups = groups
        self.built = built
        self.people = people
        self.own = own
        device = Self.moved(device: patch["device"]?.objectValue ?? base["device"]?.objectValue ?? [:], by: &shift)
        owner = PreviewTransport.Account(did: did, handle: base["account"]?.objectValue?["handle"]?.stringValue ?? "",
                                         displayName: base["account"]?.objectValue?["displayName"]?.stringValue ?? "")

        let held = base["spaces"]?.objectValue ?? [:]
        var spaces: [PreviewHost.Space] = (held["list"]?.arrayValue ?? []).compactMap(\.objectValue).compactMap { space in
            guard let at = space["uri"]?.stringValue.map({ shift.address($0) }), let parts = SpaceURI.parse(at) else { return nil }
            return PreviewHost.Space(uri: at, type: parts.type, skey: parts.skey)
        }
        var members = Dictionary((held["members"]?.objectValue ?? [:]).map { uri, list in
            (shift.address(uri), (list.arrayValue ?? []).compactMap(\.objectValue).map {
                SpaceMember(did: $0["did"]?.stringValue ?? "", read: $0["read"] != .bool(false), write: $0["write"] != .bool(false))
            })
        }, uniquingKeysWith: { _, last in last })
        group = (held["people"]?.arrayValue ?? []).compactMap(\.objectValue).map {
            PreviewPerson(key: "", did: $0["did"]?.stringValue ?? "", handle: $0["handle"]?.stringValue ?? "",
                          displayName: $0["displayName"]?.stringValue ?? "")
        }
        if mode.isMember, let membership = PreviewMembership(spaces: spaces, members: group) {
            account = account.mapRows(membership.moved)
            spaces = spaces.map { membership.moved($0, publishesMembers: mode == .member) }
            members = Dictionary(uniqueKeysWithValues: members.map { (membership.address($0.key), $0.value) })
        }
        (self.account, self.spaces, self.members) = (account, spaces, members)
        directory = others.map { PreviewPeople(json: $0) }
        supporters = (others?["supporters"]?.arrayValue ?? []).compactMap(\.objectValue).map { shift.moved($0) }
        exempt = Set((others?["levelsExempt"]?.arrayValue ?? []).compactMap(\.stringValue).map { shift.address($0) })
        notificationsSeen = others?["notifSeen"]?.stringValue.flatMap { JSDate.parse($0, cal: from) }.map { shift.moment($0) }
        keptParts = Set((patch["kept"]?.objectValue?[mode.isMember ? PreviewArguments.Spaces.on.rawValue : mode.rawValue]?.arrayValue ?? []).compactMap(\.stringValue))
    }

    // MARK: Moments

    /// `shoot.mjs#parseMoment`: a date alone is its noon, a time without a
    /// zone is local; `now` is this one.
    static func moment(_ text: String, cal: JSCalendar) -> Date? {
        text == "now" ? Date() : JSDate.parse(whole(text), cal: cal)
    }

    private static func whole(_ text: String) -> String {
        PreviewShift.isDay(text) ? "\(text)T12:00" : text
    }

    /// Whole days between two local dates.
    private static func days(from a: JSDateParts, to b: JSDateParts) -> Int {
        let utc = JSCalendar(timeZone: TimeZone(secondsFromGMT: 0)!)
        let noon = { (p: JSDateParts) in JSEpoch.ms(utc.make(p.year, p.month0, p.day, 12)) }
        return (noon(b) - noon(a)) / 86_400_000
    }

    /// `later` is keyed by a check-in and its day.
    private static func moved(device: JSONObject, by shift: inout PreviewShift) -> JSONObject {
        guard !shift.isIdentity else { return device }
        var out = shift.moved(device)
        out["later"] = .object(Dictionary((out["later"]?.objectValue ?? [:]).map { key, trackers in
            (key.split(separator: "|", omittingEmptySubsequences: false).map { PreviewShift.isDay(String($0)) ? shift.day(String($0)) : String($0) }
                .joined(separator: "|"), trackers)
        }, uniquingKeysWith: { _, last in last }))
        return out
    }

    // MARK: What has happened

    /// `socialFixture.mjs#isFuture`.
    private static func isLater(_ value: JSONObject, than now: Date, cal: JSCalendar) -> Bool {
        ["createdAt", "endedAt", "finishedAt", "updatedAt"].contains { key in
            value[key]?.stringValue.flatMap { JSDate.parse($0, cal: cal) }.map { $0 > now } ?? false
        }
    }

    /// Everyone's rows but the ones dated later, and what hangs off those. An
    /// evening check-in under way has the answers given so far.
    private static func happened(_ people: PreviewRepos, by now: Date, cal: JSCalendar) -> PreviewRepos {
        let entry = TrackerCollection.entry.nsid
        // When each tracker was last answered on a day, by its owner.
        var answered: [String: Date] = [:]
        var entries: Set<String> = []
        for row in people.rows where row.collection == entry && !isLater(row.value, than: now, cal: cal) {
            entries.insert(row.uri)
            guard let tracker = row.value["tracker"]?.stringValue, let date = row.value["date"]?.stringValue,
                  let at = row.value["createdAt"]?.stringValue.flatMap({ JSDate.parse($0, cal: cal) }) else { continue }
            let key = "\(tracker)|\(date)"
            answered[key] = max(answered[key] ?? at, at)
        }
        return people.mapRows { row in
            if row.collection == TrackerCollection.checkin.nsid, row.value["checkin"]?.stringValue == "evening" {
                return soFar(row, now, answered, entries, cal)
            }
            return isLater(row.value, than: now, cal: cal) || !isAttached(row, to: entries, of: people) ? nil : row
        }
    }

    /// A like of or a reply to an entry comes only after it.
    private static func isAttached(_ row: PreviewRow, to entries: Set<String>, of people: PreviewRepos) -> Bool {
        guard [TrackerCollection.like.nsid, TrackerCollection.comment.nsid].contains(row.collection),
              row.value["subjectCollection"]?.stringValue == TrackerCollection.entry.nsid,
              let subject = row.value["subject"]?.stringValue else { return true }
        let parts = subject.split(separator: "/", maxSplits: 3)
        guard parts.count > 1, people.repo(String(parts[1])) != nil else { return true }
        return entries.contains(subject)
    }

    /// `eveningCheckins`: nil before it was started.
    private static func soFar(_ row: PreviewRow, _ now: Date, _ answered: [String: Date], _ entries: Set<String>, _ cal: JSCalendar) -> PreviewRow? {
        func at(_ key: String) -> Date? { row.value[key]?.stringValue.flatMap { JSDate.parse($0, cal: cal) } }
        guard let started = at("startedAt"), started <= now else { return nil }
        guard let finished = at("finishedAt"), finished > now else { return row }
        var out = row
        let date = row.value["date"]?.stringValue ?? ""
        let given = (row.value["answered"]?.arrayValue ?? []).filter { answered["\($0.stringValue ?? "")|\(date)"] != nil }
        let listed = (row.value["entries"]?.arrayValue ?? []).filter { entries.contains($0.stringValue ?? "") }
        out.value["answered"] = given.isEmpty ? nil : .array(given)
        out.value["entries"] = listed.isEmpty ? nil : .array(listed)
        out.value["skipped"] = nil
        out.value["finishedAt"] = nil
        let last = given.compactMap { answered["\($0.stringValue ?? "")|\(date)"] }.max() ?? started
        out.value["updatedAt"] = .string(ISOTime.string(last))
        return out
    }
}
#endif
