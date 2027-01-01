// How the Trackers list and the board group their trackers: by check-in or
// by area (`BoardGroups`, docs/ios/port/05-utils-trackers.md §2.12,
// `src/utils/boardGroups.js`), over the folders, search and archive of the
// store's lists (`TrackerList`, §2.1, `src/utils/trackers.js`; vectors §5.9
// and §5.17). A folder reads Area in the UI (D-27); the code keeps the
// record's word.

import Foundation

/// A run of trackers under one heading.
public struct TrackGroup: Sendable, Hashable {
    /// The folder's URI, `folder` (only one folder's trackers) or
    /// `ungrouped`.
    public var key: String
    /// nil needs no heading.
    public var name: String?
    public var tracks: [TrackerRef]

    public init(key: String, name: String?, tracks: [TrackerRef]) {
        self.key = key
        self.name = name
        self.tracks = tracks
    }
}

/// A choice of the folder filter.
public struct FolderWord: Sendable, Hashable, Identifiable {
    /// The folder's URI, or `all`.
    public var id: String
    public var label: String

    public init(id: String, label: String) {
        self.id = id
        self.label = label
    }
}

public enum TrackerList {
    /// `isSpaceDescriptor(folder)`: is this folder a group space's descriptor
    /// (the record inside the space whose name is the group's) rather than an
    /// area? Every area lives in the public repo.
    public static func isSpaceDescriptor(_ folder: FolderRef) -> Bool {
        !(folder.space ?? "").isEmpty || SpaceURI.isSpace(folder.uri)
    }

    /// `trackerFolders(folders)`: the folders that group trackers, without
    /// descriptors and empty ones.
    public static func trackerFolders(_ folders: [FolderRef]) -> [FolderRef] {
        folders.filter { !isSpaceDescriptor($0) && $0.value["members"]?.arrayValue?.isEmpty == false }
    }

    /// `groupTracks(trackers, folders, folderUri)`: the live trackers, cut
    /// into the folders' own order, then the rest ("Everything else" once
    /// there is any folder). A tracker in two folders is drawn under both.
    /// With `folderUri`, only that folder's, in the store's order and one
    /// group with no name: the filter already names it.
    public static func groupTracks(_ trackers: [TrackerRef], _ folders: [FolderRef], folderUri: String? = nil) -> [TrackGroup] {
        let live = trackers.filter { !$0.tracker.isArchived }
        let list = trackerFolders(folders)
        if let folderUri, !folderUri.isEmpty {
            let members = Set(list.first { JSText.utf8Equal($0.uri, folderUri) }?.folder.members ?? [])
            return [TrackGroup(key: "folder", name: nil, tracks: live.filter { members.contains($0.uri) })]
        }
        let byUri = Dictionary(live.map { ($0.uri, $0) }, uniquingKeysWith: { first, _ in first })
        var groups: [TrackGroup] = []
        var claimed: Set<String> = []
        for f in list {
            let tracks = (f.folder.members ?? []).compactMap { byUri[$0] }
            guard !tracks.isEmpty else { continue }
            claimed.formUnion(tracks.map(\.uri))
            groups.append(TrackGroup(key: f.uri, name: areaName(f), tracks: tracks))
        }
        let rest = live.filter { !claimed.contains($0.uri) }
        if !rest.isEmpty {
            groups.append(TrackGroup(key: "ungrouped", name: groups.isEmpty ? nil : "Everything else", tracks: rest))
        }
        return groups
    }

    /// `archivedTracks(trackers)`: the archived ones, the last archived
    /// first.
    public static func archivedTracks(_ trackers: [TrackerRef]) -> [TrackerRef] {
        trackers.filter { $0.tracker.isArchived }
            .map { (tracker: $0, at: jsString($0.value["archivedAt"])) }
            .stableSorted { jsLocaleCompare($1.at, $0.at) < 0 }
            .map(\.tracker)
    }

    /// `matchesQuery(tracker, query)`: does its name or description hold
    /// every word typed, in any case and order? Nothing typed matches all. A
    /// challenge or a folder is searched the same way.
    public static func matchesQuery(_ record: RepoRecord?, _ query: String?) -> Bool {
        let words = JSText.words(GoalText.jsLowerCase(JSText.trim(query ?? "")))
        guard !words.isEmpty else { return true }
        func text(_ key: String) -> String { jsTruthy(record?.value[key]) ? jsString(record?.value[key]) : "" }
        let hay = GoalText.jsLowerCase("\(text("name")) \(text("description"))")
        return words.allSatisfy { JSText.includes(hay, $0) }
    }

    /// `folderWords(folders)`: the filter's choices, All then each folder;
    /// none when no folder groups trackers.
    public static func folderWords(_ folders: [FolderRef]) -> [FolderWord] {
        let list = trackerFolders(folders)
        guard !list.isEmpty else { return [] }
        return [FolderWord(id: "all", label: "All")] + list.map { FolderWord(id: $0.uri, label: areaName($0)) }
    }

    /// A nameless folder reads "Area".
    private static func areaName(_ f: FolderRef) -> String {
        f.folder.name.isEmpty ? AreaWords.one : f.folder.name
    }
}

// MARK: - The list's and the board's groups

public enum BoardGroupKind: String, Sendable, Hashable, CaseIterable {
    case checkin, folder
    /// The trackers no check-in asks, or in no area.
    case none
}

public enum BoardGroupState: String, Sendable, Hashable, CaseIterable {
    /// A check-in that still asks today, or next asks.
    case active
    case paused
    /// Every slot of today's, or of this week's, is done.
    case done
    /// An area.
    case folder
    /// The trackers in no group.
    case none
}

/// A heading of Trackers and the trackers under it.
public struct BoardGroup: Sendable, Hashable, Identifiable {
    /// The check-in's id, the folder's URI, or `none` (`ungrouped` for the
    /// trackers in no area).
    public var key: String
    public var kind: BoardGroupKind
    public var checkinId: String?
    /// nil needs no heading.
    public var title: String?
    public var state: BoardGroupState
    /// The words beside the title: "20:30 · 6 to go", "Done 07:12 · 2",
    /// "Paused", "3 trackers"; empty when there are none to say.
    public var meta: String
    /// `HH:MM` a finished check-in finished at, else empty.
    public var doneAt: String
    public var toGo: Int
    public var trackers: [TrackerRef]
    /// Why an area drawn with no trackers has none, in a line; nil on any
    /// other group.
    public var empty: String?

    public var id: String { key }

    public init(key: String, kind: BoardGroupKind, checkinId: String? = nil, title: String?, state: BoardGroupState, meta: String = "",
                doneAt: String = "", toGo: Int = 0, trackers: [TrackerRef], empty: String? = nil) {
        self.key = key
        self.kind = kind
        self.checkinId = checkinId
        self.title = title
        self.state = state
        self.meta = meta
        self.doneAt = doneAt
        self.toGo = toGo
        self.trackers = trackers
        self.empty = empty
    }
}

public enum BoardGroups {
    /// `checkinGroups({ … })`: the live trackers by check-in. Active ones
    /// come first (the one due soonest first), then the finished, then the
    /// paused, then "Not in a check-in"; one with no live tracker is left
    /// out. A tracker several check-ins ask is drawn once, under the first.
    /// Where the one group is the trackers no check-in asks (no check-ins,
    /// or none that asks a live tracker) it is untitled (C-323).
    ///
    /// - Parameters:
    ///   - records: the occurrences as they are, never with a let go read in.
    ///   - health: `HealthDeviceStore`'s entries, by tracker URI: one that
    ///     fills in here is drawn under its check-in, never counted to go.
    ///   - device: a check-in's times on this device, by its id.
    ///   - later: the trackers put off, for a check-in on a day.
    public static func checkinGroups(_ trackers: [TrackerRef], checkins: CheckinsValue?, records: [OccurrenceRecord] = [],
                                     entriesByTracker: [String: [EntryRef]] = [:], health: [String: HealthDeviceEntry], now: Date, cal: JSCalendar,
                                     device: (_ id: String) -> CheckinDevice? = { _ in nil },
                                     later: (_ id: String, _ date: String) -> [String] = { _, _ in [] }) -> [BoardGroup] {
        let pool = live(trackers)
        let list = (checkins?.checkins ?? []).filter { !($0.id ?? "").isEmpty }
        guard !list.isEmpty else { return pool.isEmpty ? [] : [BoardGroup(key: "none", kind: .none, title: nil, state: .none, trackers: pool)] }
        let model = CheckinModel(cal: cal)
        let byUri = CheckinModel.byUri(pool), asked = CheckinModel.byUri(CheckinModel.askable(pool, health: health))
        let today = model.dayKey(now)
        let opts = CheckinOptions(pausedUntil: checkins?.pausedUntil, pauses: checkins?.pauses)
        let recent = model.recent(records, now: now)
        let rated = list.enumerated().map { rate($1, $0, model, recent, device, now: now, today: today, opts) }.sorted(by: Rated.precedes)

        var claimed: Set<String> = []
        var groups: [BoardGroup] = []
        for r in rated {
            // One listed twice in a check-in is drawn twice, as the web draws it.
            let mine = (r.checkin.trackers ?? []).compactMap { claimed.contains($0) ? nil : byUri[$0] }
            guard !mine.isEmpty else { continue }
            claimed.formUnion(mine.map(\.uri))
            var group = BoardGroup(key: r.id, kind: .checkin, checkinId: r.id, title: "\(said(r.checkin.name) ?? "Your") check-in",
                                   state: r.state, doneAt: r.doneAt, trackers: mine)
            switch r.state {
            case .paused:
                group.meta = "Paused"
            case .done:
                group.meta = "Done\(r.doneAt.isEmpty ? "" : " \(r.doneAt)") · \(mine.count)"
            default:
                let date = said(r.next?.slot.date) ?? today
                group.toGo = model.progressFor(r.checkin, occurrence: r.next?.record, trackers: asked, entriesByTracker: entriesByTracker,
                                               later: later(r.id, date), day: date).toGo
                let when = whenWords(r.next, today, model)
                group.meta = "\(when.isEmpty ? scheduleWords(r.checkin) : when) · \(group.toGo > 0 ? "\(group.toGo) to go" : "Nothing left to ask")"
            }
            groups.append(group)
        }
        let rest = pool.filter { !claimed.contains($0.uri) }
        if !rest.isEmpty { groups.append(BoardGroup(key: "none", kind: .none, title: groups.isEmpty ? nil : "Not in a check-in", state: .none, trackers: rest)) }
        return groups
    }

    /// `folderGroups(trackers, folders, { … })`: the live trackers by area, a
    /// group space's descriptor left out, then "In no area" (untitled when
    /// there are no areas). A tracker in two areas shows in both.
    ///
    /// - Parameters:
    ///   - withEmpty: keep an area with no live tracker in its place, `empty`
    ///     saying why (the list, where areas are made; the board leaves it
    ///     out).
    ///   - parts: the areas' private parts (`folderParts`): an area then
    ///     lists its joined order, so a tracker kept in the personal space is
    ///     drawn under its area.
    ///   - privateRead: the personal space's trackers were read whole, so one
    ///     it doesn't hold is gone.
    ///   - partsLoading: the private trackers may still load this session.
    public static func folderGroups(_ trackers: [TrackerRef], _ folders: [FolderRef], withEmpty: Bool = false, parts: [FolderPartRef]? = nil,
                                    privateRead: Bool = false, partsLoading: Bool = false) -> [BoardGroup] {
        var joined = folders, away: [String: Int] = [:]
        if let parts, !parts.isEmpty {
            for i in joined.indices {
                let folder = joined[i]
                guard Areas.isAreaFolder(folder), let part = Areas.folderPartOf(parts, folder) else { continue }
                let members = Areas.areaMembers(folder, part: part, trackers: trackers, privateRead: privateRead)
                if !members.unavailable.isEmpty { away[folder.uri] = members.unavailable.count }
                joined[i].value["members"] = .array(members.order.map(JSONValue.string))
            }
        }
        return byFolder(trackers, joined, withEmpty: withEmpty, away: away, hold: partsLoading ? .loading : .unavailable)
    }

    /// `folderPickList(trackers)`: the trackers an area can list by name, in
    /// the store's order: the live ones in the public repo.
    public static func folderPickList(_ trackers: [TrackerRef]) -> [TrackerRef] {
        live(trackers).filter { ($0.space ?? "").isEmpty && !SpaceURI.isSpace($0.uri) }
    }

    /// `folderMembersToSave(before, chosen, listed)`: an area's members once
    /// its sheet is saved: the chosen trackers in the order chosen, then what
    /// it held that the sheet never offered (a challenge, an archived
    /// tracker, one this device doesn't know), in their old order.
    public static func folderMembersToSave(_ before: [String] = [], _ chosen: [String] = [], _ listed: [String] = []) -> [String] {
        let offered = Set(listed)
        var seen: Set<String> = []
        return (chosen + before.filter { !offered.contains($0) }).filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// `moveMember(list, uri, dir)`: the list with `uri` a place up (-1) or
    /// down (+1); unchanged at an end, or when it isn't listed.
    public static func moveMember(_ list: [String], uri: String, dir: Int) -> [String] {
        guard let i = list.firstIndex(of: uri), list.indices.contains(i + dir) else { return list }
        var next = list
        next.swapAt(i, i + dir)
        return next
    }

    /// `filterGroups(groups, query)`: the groups with only the trackers a
    /// search matches; one left with none is dropped. Nothing typed leaves
    /// them as they are.
    public static func filterGroups(_ groups: [BoardGroup], _ query: String?) -> [BoardGroup] {
        let words = JSText.trim(query ?? "")
        guard !words.isEmpty else { return groups }
        return groups.compactMap { group in
            var kept = group
            kept.trackers = group.trackers.filter { TrackerList.matchesQuery($0, words) }
            return kept.trackers.isEmpty ? nil : kept
        }
    }

    /// `countTrackers(groups)`: how many trackers the groups hold, each once.
    public static func countTrackers(_ groups: [BoardGroup]) -> Int {
        Set(groups.flatMap { $0.trackers.map(\.uri) }).count
    }
}

// MARK: Check-ins

private extension BoardGroups {
    /// A check-in, what it asks next and how its group reads.
    struct Rated {
        var checkin: CheckinDef
        var index: Int
        var next: SlotState?
        var state: BoardGroupState
        var doneAt: String

        var id: String { checkin.id ?? "" }

        /// Active, done, paused; the active by what is due soonest, one with
        /// no moment last; else in the setup's order.
        static func precedes(_ a: Rated, _ b: Rated) -> Bool {
            let place: [BoardGroupState: Int] = [.active: 0, .done: 1, .paused: 2]
            if a.state != b.state { return place[a.state, default: 0] < place[b.state, default: 0] }
            if a.state == .active {
                let ra = a.next?.rank ?? 9, rb = b.next?.rank ?? 9
                if ra != rb { return ra < rb }
                let ta = a.next?.slot.at ?? .distantFuture, tb = b.next?.slot.at ?? .distantFuture
                if ta != tb { return ta < tb }
            }
            return a.index < b.index
        }
    }

    static func rate(_ checkin: CheckinDef, _ index: Int, _ model: CheckinModel, _ records: [OccurrenceRecord],
                     _ device: (String) -> CheckinDevice?, now: Date, today: String, _ opts: CheckinOptions) -> Rated {
        let id = checkin.id ?? "", dev = device(id)
        let paused = model.isPaused(checkin, now: now, pausedUntil: opts.pausedUntil)
        let next = paused ? nil : model.nextOccurrence(checkin, device: dev, records: records, now: now, opts: opts)
        var out = Rated(checkin: checkin, index: index, next: next, state: paused ? .paused : .active, doneAt: "")
        guard !paused else { return out }
        let busy: Set<OccurrenceState> = [.due, .waiting, .inProgress, .open]
        let busyToday = next.map { $0.slot.date == today && busy.contains($0.state) } ?? false
        guard !busyToday, model.slotProgress(checkin, device: dev, records: records, day: today, now: now, opts: opts).met else { return out }
        out.state = .done
        let finished = records.lazy.filter { r in
            r.value["date"]?.stringValue == today && r.value["checkin"]?.stringValue == id && jsTruthy(r.value["finishedAt"])
        }.map { jsString($0.value["finishedAt"]) }
        // The last by its text, as the web's sort leaves it.
        let last = finished.reduce(nil as String?) { max, at in max.map { Analytics.precedes($0, at) ? at : $0 } ?? at }
        out.doneAt = last.flatMap { model.hhmm(JSDate.parse($0, cal: model.cal)) } ?? ""
        return out
    }

    /// When a check-in with no clock time runs: "Twice a week", "Any time".
    /// The schedule as it is written, not as the queue reads it.
    static func scheduleWords(_ checkin: CheckinDef) -> String {
        let schedule = checkin.raw["schedule"]?.objectValue
        let count = jsNumber(schedule?["count"])
        let n = max(1, count.isNaN || count == 0 ? 1 : count)
        let times = n == 1 ? "Once" : n == 2 ? "Twice" : "\(jsNumberString(n)) times"
        guard jsTruthy(schedule?["kind"]), let kind = schedule?["kind"]?.stringValue, kind != "anytime" else { return "Any time" }
        switch kind {
        case "count": return "\(times) a \(schedule?["period"]?.stringValue == "week" ? "week" : "day")"
        case "random": return "\(times) a day, at random"
        default: return "\(times) a day"
        }
    }

    /// The occurrence's own time: "20:30", "Tomorrow 07:00", "Monday 07:00";
    /// empty with no time.
    static func whenWords(_ next: SlotState?, _ today: String, _ model: CheckinModel) -> String {
        guard let next, let at = next.slot.at, let time = model.hhmm(at) else { return "" }
        guard let date = said(next.slot.date), date != today else { return time }
        if date == model.addDays(today, 1) { return "Tomorrow \(time)" }
        return "\(model.isoWeekday(date).map { Dates.dayLong[$0 % 7] } ?? "undefined") \(time)"
    }
}

// MARK: Areas

private extension BoardGroups {
    /// `groupsByFolder(…)`: the grouping itself. `away` counts the trackers
    /// each area holds that this device can't draw, so an area holding
    /// nothing else is neither called empty nor said to be archived (`hold`
    /// says why).
    static func byFolder(_ trackers: [TrackerRef], _ folders: [FolderRef], withEmpty: Bool, away: [String: Int], hold: PartsHold) -> [BoardGroup] {
        let pool = live(trackers)
        let groups = TrackerList.groupTracks(pool, folders).map { group in
            guard group.key != "ungrouped" else {
                return BoardGroup(key: group.key, kind: .none, title: group.name.map { _ in AreaWords.none }, state: .none, trackers: group.tracks)
            }
            return BoardGroup(key: group.key, kind: .folder, title: group.name, state: .folder,
                              meta: JSFormat.pluralize(group.tracks.count, "tracker"), trackers: group.tracks)
        }
        guard withEmpty else { return groups }
        let areas = folders.filter { !$0.uri.isEmpty && !TrackerList.isSpaceDescriptor($0) }
        let byKey = Dictionary(groups.map { ($0.key, $0) }, uniquingKeysWith: { _, last in last })
        guard areas.contains(where: { byKey[$0.uri] == nil }) else { return groups }
        // Rebuilt in the areas' order, the empty ones in their places and "In
        // no area" last.
        let liveUris = Set(pool.map(\.uri)), allUris = Set(trackers.map(\.uri))
        var out = areas.map { area in
            byKey[area.uri] ?? emptyArea(area, away: away[area.uri] ?? 0, hold) { allUris.contains($0) && !liveUris.contains($0) }
        }
        if var rest = groups.first(where: { $0.kind == BoardGroupKind.none }) {
            rest.title = AreaWords.none
            out.append(rest)
        }
        return out
    }

    /// An area with no live tracker of its own. It may still hold challenges,
    /// which its meta counts, so one holding only those is never called
    /// empty.
    static func emptyArea(_ area: FolderRef, away: Int, _ hold: PartsHold, isArchived: (String) -> Bool) -> BoardGroup {
        let members = (area.folder.members ?? []).filter { !$0.isEmpty }
        let challenges = Set(members.filter { !SpaceURI.isSpace($0) && FolderMembers.isChallengeUri($0) }).count
        var empty = "Nothing in it yet."
        if members.contains(where: isArchived) {
            empty = "Its trackers are archived."
        } else if away > 0 {
            empty = Areas.areaPrivateWords(away, hold)
        } else if challenges > 0 {
            empty = "No trackers in it yet."
        }
        return BoardGroup(key: area.uri, kind: .folder, title: said(area.folder.name) ?? AreaWords.one, state: .folder,
                          meta: challenges > 0 ? JSFormat.pluralize(challenges, "challenge") : "", trackers: [], empty: empty)
    }

    static func live(_ trackers: [TrackerRef]) -> [TrackerRef] {
        trackers.filter { !$0.uri.isEmpty && !$0.tracker.isArchived }
    }

    static func said(_ s: String?) -> String? { s.flatMap { $0.isEmpty ? nil : $0 } }
}
