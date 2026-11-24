import Foundation

// utils/trackers.js (05 §2.1): the Trackers list's grouping and filtering.
// Folders as groups, the archived trackers, search, and the folder filter's
// words. Below it, utils/boardGroups.js (05 §2.12), which builds on these:
// the groups the Trackers list and the board draw, by check-in or by
// folder, and the folder sheet's members.

/// One run of the Trackers list: a folder's trackers, or the ones in no
/// folder. `key` is `folder` (the one group a folder filter gives), the
/// folder's URI, or `ungrouped`. A group with no `name` needs no heading.
public struct TrackGroup: Sendable, Hashable, Identifiable {
    public var key: String
    public var name: String?
    public var tracks: [TrackerRef]

    public var id: String { key }

    public init(key: String, name: String?, tracks: [TrackerRef]) {
        self.key = key
        self.name = name
        self.tracks = tracks
    }
}

/// A choice of the folder filter: `all`, or a folder by its URI.
public struct FolderWord: Sendable, Hashable, Identifiable {
    public var id: String
    public var label: String

    public init(id: String, label: String) {
        self.id = id
        self.label = label
    }
}

public enum TrackerList {
    /// The filter's first choice.
    public static let allFolders = FolderWord(id: "all", label: "All")

    /// isSpaceDescriptor: is this folder a group space's descriptor, the
    /// record inside a space that names it, and not a folder of trackers?
    /// One with a `space`, or with a permissioned URI.
    public static func isSpaceDescriptor(_ folder: FolderRef?) -> Bool {
        guard let folder else { return false }
        return !(folder.space ?? "").isEmpty || SpaceURI.isSpace(folder.uri)
    }

    /// trackerFolders: the folders that group trackers. Descriptors and
    /// folders with no members are dropped.
    public static func trackerFolders(_ folders: [FolderRef]) -> [FolderRef] {
        folders.filter { !isSpaceDescriptor($0) && !members(of: $0).isEmpty }
    }

    /// groupTracks: the live trackers in drawing order, cut into folder
    /// groups.
    ///
    /// Each folder that holds a live tracker is a group, in folder order,
    /// its trackers in the folder's own member order; the rest follow as
    /// `ungrouped`, named "Everything else" once any folder group exists.
    /// A tracker in two folders is drawn under both.
    ///
    /// With `folderUri` there is one group, `folder`, with no name: that
    /// folder's live trackers in store order (none for a folder that is
    /// not there).
    public static func groupTracks(_ trackers: [TrackerRef], _ folders: [FolderRef], folderUri: String? = nil) -> [TrackGroup] {
        let live = trackers.filter { !$0.tracker.isArchived }
        let list = trackerFolders(folders)

        if let folderUri, !folderUri.isEmpty {
            let folder = list.first { JSText.utf8Equal($0.uri, folderUri) }
            let members = Set((folder.map(members(of:)) ?? []).compactMap(\.stringValue).map(OrderedJSON.ExactKey.init))
            return [TrackGroup(key: "folder", name: nil, tracks: live.filter { members.contains(OrderedJSON.ExactKey($0.uri)) })]
        }

        var groups: [TrackGroup] = []
        var claimed: Set<OrderedJSON.ExactKey> = []
        for folder in list {
            let tracks = members(of: folder).compactMap { member -> TrackerRef? in
                guard let uri = member.stringValue else { return nil }
                return live.first { JSText.utf8Equal($0.uri, uri) }
            }
            if tracks.isEmpty { continue }
            for track in tracks { claimed.insert(OrderedJSON.ExactKey(track.uri)) }
            groups.append(TrackGroup(key: folder.uri, name: name(of: folder), tracks: tracks))
        }
        let rest = live.filter { !claimed.contains(OrderedJSON.ExactKey($0.uri)) }
        if !rest.isEmpty {
            groups.append(TrackGroup(key: "ungrouped", name: groups.isEmpty ? nil : "Everything else", tracks: rest))
        }
        return groups
    }

    /// archivedTracks: the archived trackers, most recently archived first.
    public static func archivedTracks(_ trackers: [TrackerRef]) -> [TrackerRef] {
        trackers.filter { $0.tracker.isArchived }.stableSorted { a, b in
            jsLocaleCompare(archivedAt(b), archivedAt(a)) < 0
        }
    }

    /// matchesQuery: does the tracker's name or description hold every word
    /// of the query? Any case, words in any order; a blank query matches
    /// everything.
    public static func matchesQuery(_ tracker: TrackerRef?, _ query: String?) -> Bool {
        let q = JSText.lowercased(JSText.trim(query ?? ""))
        if q.isEmpty { return true }
        let hay = JSText.lowercased(text(tracker?.value["name"]) + " " + text(tracker?.value["description"]))
        // `q.split(/\s+/)`: `q` is trimmed, so no word is empty.
        return q.unicodeScalars.split(whereSeparator: JSText.isWhitespace).allSatisfy {
            JSText.includes(hay, String(String.UnicodeScalarView($0)))
        }
    }

    /// folderWords: the folder filter's choices. All, then each folder that
    /// groups trackers; none at all when there is no such folder.
    public static func folderWords(_ folders: [FolderRef]) -> [FolderWord] {
        let list = trackerFolders(folders)
        if list.isEmpty { return [] }
        return [allFolders] + list.map { FolderWord(id: $0.uri, label: name(of: $0)) }
    }

    // MARK: Private

    /// `f.value?.members || []`, as the record holds it. Items that are no
    /// string match no tracker.
    private static func members(of folder: FolderRef) -> [JSONValue] {
        folder.value["members"]?.arrayValue ?? []
    }

    /// `f.value?.name || 'Folder'`.
    private static func name(of folder: FolderRef) -> String {
        let name = folder.value["name"]
        return jsTruthy(name) ? jsString(name) : "Folder"
    }

    /// `String(t.value?.archivedAt || '')`.
    private static func archivedAt(_ tracker: TrackerRef) -> String {
        text(tracker.value["archivedAt"])
    }

    /// `` `${x || ''}` ``.
    private static func text(_ value: JSONValue?) -> String {
        jsTruthy(value) ? jsString(value) : ""
    }
}

// MARK: - utils/boardGroups.js

/// What a group of the Trackers list stands for: a check-in, a folder, or
/// the trackers neither holds.
public enum BoardGroupKind: String, Sendable, CaseIterable {
    case checkin, folder, none
}

/// Where a group stands: a check-in that still asks (`active`), is `done`
/// for its day or week, or is `paused`; a `folder`; or `none` for the rest.
public enum BoardGroupState: String, Sendable, CaseIterable {
    case active, paused, done, folder, none
}

/// One group of the Trackers list or the board (boardGroups.js).
///
/// `key` is the check-in's id, the folder's URI, or `none` for the trackers
/// no check-in (or no folder) holds. `title` is nil where the list needs no
/// heading. `meta` is the words beside the title ("20:30 · 6 to go", "Done
/// 07:12 · 2", "Paused", "3 trackers"), `doneAt` the `HH:MM` a finished
/// check-in finished at, `toGo` how many of its trackers it still asks.
/// `empty` is set on a folder `folderGroups(withEmpty:)` keeps with no
/// trackers: the line that says why.
public struct BoardGroup: Sendable, Hashable, Identifiable {
    public var key: String
    public var kind: BoardGroupKind
    public var checkinId: String?
    public var title: String?
    public var state: BoardGroupState
    public var meta: String
    public var doneAt: String
    public var toGo: Int
    public var trackers: [TrackerRef]
    public var empty: String?

    public var id: String { key }

    public init(key: String, kind: BoardGroupKind, checkinId: String? = nil, title: String?, state: BoardGroupState,
                meta: String = "", doneAt: String = "", toGo: Int = 0, trackers: [TrackerRef], empty: String? = nil) {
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
    /// The heading of the trackers no check-in asks for.
    public static let notInACheckin = "Not in a check-in"
    /// The heading of the trackers in no folder, once any folder is drawn.
    public static let inNoFolder = "In no folder"
    /// An empty folder's line on the list.
    public static let nothingInIt = "Nothing in it yet."
    /// The line of a folder whose only trackers are archived.
    public static let itsTrackersAreArchived = "Its trackers are archived."

    // MARK: By check-in

    /// checkinGroups: the live trackers grouped by check-in, from the
    /// `checkins` singleton's value.
    ///
    /// Each check-in is a group of the live trackers it asks for, in its own
    /// order, titled "<name> check-in". A tracker asked by several check-ins
    /// is drawn once, under the first group that claims it, and a check-in
    /// left with none is no group. The trackers no check-in claims come
    /// last as "Not in a check-in". Groups come active first (the one due
    /// soonest first: the next occurrence's rank, then its time, then the
    /// check-ins' own order), then the finished, then the paused. With no
    /// check-in at all the one group has no title.
    ///
    /// `devices` is this device's settings of each check-in (its clock
    /// times, its random window), `later` the trackers put off on a day
    /// (`later(checkinId, date)`). `healthDevice` is this device's Apple
    /// Health state (00 C-8): a tracker Apple Health fills in is never
    /// counted as still to ask, like one with a connection.
    ///
    /// The records are read as they are (a let-go occurrence is not left
    /// out here). An id that is no string is no check-in (the JS reads a
    /// number as its text), and a `finishedAt` that is no date gives no
    /// time (the JS leaves `doneAt` null; the meta reads the same).
    public static func checkinGroups(trackers: [TrackerRef], checkins: CheckinsValue?, records: [OccurrenceRecord] = [],
                                     entriesByTracker: [String: [EntryRef]] = [:], now: Date, cal: JSCalendar,
                                     devices: CheckinDeviceLookup? = nil,
                                     later: (_ checkinId: String, _ date: String) -> [String] = { _, _ in [] },
                                     healthDevice: HealthDeviceState?) -> [BoardGroup] {
        let defs = (checkins?.raw["checkins"]?.arrayValue ?? []).compactMap { $0.objectValue.map(CheckinDef.init(raw:)) }
        let opts = CheckinOptions(pausedUntil: checkins?.pausedUntil, pauses: checkins?.pauses)
        return groupsByCheckin(defs, opts: opts, trackers: trackers, records: records, entriesByTracker: entriesByTracker,
                               now: now, cal: cal, devices: devices, later: later, healthDevice: healthDevice)
    }

    /// The same from the list of check-ins alone (the JS takes the array
    /// too), with no account-wide pause.
    public static func checkinGroups(trackers: [TrackerRef], checkins: [CheckinDef], records: [OccurrenceRecord] = [],
                                     entriesByTracker: [String: [EntryRef]] = [:], now: Date, cal: JSCalendar,
                                     devices: CheckinDeviceLookup? = nil,
                                     later: (_ checkinId: String, _ date: String) -> [String] = { _, _ in [] },
                                     healthDevice: HealthDeviceState?) -> [BoardGroup] {
        groupsByCheckin(checkins, opts: CheckinOptions(), trackers: trackers, records: records, entriesByTracker: entriesByTracker,
                        now: now, cal: cal, devices: devices, later: later, healthDevice: healthDevice)
    }

    private struct Rated {
        let checkin: CheckinDef
        let id: String
        let index: Int
        let next: SlotState?
        let state: BoardGroupState
        let doneAt: String
    }

    private static func groupsByCheckin(_ defs: [CheckinDef], opts: CheckinOptions, trackers: [TrackerRef], records: [OccurrenceRecord],
                                        entriesByTracker: [String: [EntryRef]], now: Date, cal: JSCalendar,
                                        devices: CheckinDeviceLookup?, later: (String, String) -> [String],
                                        healthDevice: HealthDeviceState?) -> [BoardGroup] {
        let pool = live(trackers)
        // `new Map(pool.map((t) => [t.uri, t]))`: the last of a URI wins.
        var byUri = JSStringMap<TrackerRef>()
        for tracker in pool { byUri.set(tracker.uri, tracker) }
        let model = CheckinModel(cal: cal)
        let today = model.dayKey(now)

        // `.filter((c) => c?.id)`.
        let list = defs.compactMap { checkin -> (id: String, checkin: CheckinDef)? in
            guard let id = checkin.id, !id.isEmpty else { return nil }
            return (id, checkin)
        }
        if list.isEmpty {
            return pool.isEmpty ? [] : [BoardGroup(key: "none", kind: .none, title: nil, state: .none, trackers: pool)]
        }

        // What the queue counts "to go" from: each URI's tracker once, as the
        // queue's own map holds it. The queue leaves out those that fill
        // themselves in, with this device's Apple Health state (00 C-8).
        let askable = byUri.values

        var rated: [Rated] = []
        for (position, (id, checkin)) in list.enumerated() {
            let device = devices?.device(for: id)
            let paused = model.isPaused(checkin, now: now, pausedUntil: opts.pausedUntil)
            let next = paused ? nil : model.nextOccurrence(checkin, device: device, records: records, now: now, opts: opts)
            let progress = model.slotProgress(checkin, device: device, records: records, day: today, now: now, opts: opts)
            // `todayRecs.map((r) => r.value.finishedAt).sort().pop()`.
            let lastFinish = records.compactMap { record -> String? in
                let v = record.value
                guard let of = v["checkin"]?.stringValue, JSText.utf8Equal(of, id),
                      let date = v["date"]?.stringValue, JSText.utf8Equal(date, today), jsTruthy(v["finishedAt"])
                else { return nil }
                return v["finishedAt"]?.stringValue
            }.max { $0.utf16.lexicographicallyPrecedes($1.utf16) }
            let busyToday = next.map { next in
                (next.date.map { JSText.utf8Equal($0, today) } ?? false)
                    && [.due, .waiting, .inProgress, .open].contains(next.state)
            } ?? false
            let state: BoardGroupState = paused ? .paused : progress.met && !busyToday ? .done : .active
            let doneAt = state == .done ? lastFinish.flatMap { JSDate.parse($0, cal: cal) }.flatMap(model.hhmm) ?? "" : ""
            rated.append(Rated(checkin: checkin, id: id, index: position, next: next, state: state, doneAt: doneAt))
        }

        // RANK, then for two active ones the next occurrence's rank and time.
        // Two with no time are level (fact 16: Infinity less Infinity is NaN,
        // which the JS's `||` passes over) and keep the check-ins' order.
        func rank(_ state: BoardGroupState) -> Int {
            switch state {
            case .active: 0
            case .done: 1
            default: 2
            }
        }
        let sorted = rated.stableSorted { a, b in
            if rank(a.state) != rank(b.state) { return rank(a.state) < rank(b.state) }
            if a.state == .active {
                let (rankA, rankB) = (a.next?.rank ?? 9, b.next?.rank ?? 9)
                if rankA != rankB { return rankA < rankB }
                switch (a.next?.at.map(JSTime.ms), b.next?.at.map(JSTime.ms)) {
                case let (timeA?, timeB?) where timeA != timeB: return timeA < timeB
                case (.some, nil): return true
                case (nil, .some): return false
                default: break
                }
            }
            return a.index < b.index
        }

        var claimed = Set<OrderedJSON.ExactKey>()
        var groups: [BoardGroup] = []
        for r in sorted {
            // `(checkin.trackers || []).filter(...)`: a URI listed twice is
            // drawn twice, as in the JS (the claim comes after the filter).
            let uris = (r.checkin.raw["trackers"]?.arrayValue ?? []).compactMap(\.stringValue)
            let mine = uris.filter { byUri[$0] != nil && !claimed.contains(OrderedJSON.ExactKey($0)) }.compactMap { byUri[$0] }
            if mine.isEmpty { continue }
            for tracker in mine { claimed.insert(OrderedJSON.ExactKey(tracker.uri)) }
            let title = (jsTruthyText(r.checkin.raw["name"]) ?? "Your") + " check-in"
            var meta = ""
            var toGo = 0
            switch r.state {
            case .paused:
                meta = "Paused"
            case .done:
                meta = "Done\(r.doneAt.isEmpty ? "" : " \(r.doneAt)") · \(mine.count)"
            default:
                let date = r.next?.date.flatMap { $0.isEmpty ? nil : $0 } ?? today
                let progress = model.progressFor(r.checkin, occurrence: r.next?.record, trackers: askable,
                                                 entriesByTracker: entriesByTracker, later: later(r.id, date), day: date,
                                                 healthDevice: healthDevice)
                toGo = progress.toGo
                let when = whenWords(r.next, today: today, model: model)
                meta = [when.isEmpty ? scheduleWords(r.checkin) : when, toGo != 0 ? "\(toGo) to go" : "Nothing left to ask"]
                    .filter { !$0.isEmpty }.joined(separator: " · ")
            }
            groups.append(BoardGroup(key: r.id, kind: .checkin, checkinId: r.id, title: title, state: r.state, meta: meta,
                                     doneAt: r.doneAt, toGo: toGo, trackers: mine))
        }
        let rest = pool.filter { !claimed.contains(OrderedJSON.ExactKey($0.uri)) }
        if !rest.isEmpty {
            groups.append(BoardGroup(key: "none", kind: .none, title: notInACheckin, state: .none, trackers: rest))
        }
        return groups
    }

    /// When a check-in with no clock time runs, in words: "Any time",
    /// "Once a day", "Twice a week", "3 times a day, at random". `count` is
    /// read as the record holds it (`Number(count) || 1`, at least 1).
    private static func scheduleWords(_ checkin: CheckinDef) -> String {
        let s = checkin.raw["schedule"]?.objectValue ?? [:]
        // `Math.max(1, Number(count) || 1)`: NaN is 1, and 0 is 1 either way.
        let count = jsNumber(s["count"])
        let n = count.isNaN ? 1 : max(1, count)
        let times = n == 1 ? "Once" : n == 2 ? "Twice" : "\(jsNumberString(n)) times"
        let kind = s["kind"]
        if kind == .string("anytime") || !jsTruthy(kind) { return "Any time" }
        if kind == .string("count") { return "\(times) a \(s["period"] == .string("week") ? "week" : "day")" }
        if kind == .string("random") { return "\(times) a day, at random" }
        return "\(times) a day"
    }

    /// The time words of an occurrence: "20:30" today, "Tomorrow 07:00",
    /// "Monday 07:00"; "" with no time.
    private static func whenWords(_ next: SlotState?, today: String, model: CheckinModel) -> String {
        guard let next, let at = next.at else { return "" }
        let t = model.hhmm(at) ?? ""
        guard let date = next.date, !date.isEmpty, !JSText.utf8Equal(date, today) else { return t }
        if let tomorrow = model.addDays(today, 1), JSText.utf8Equal(date, tomorrow) { return "Tomorrow \(t)" }
        // dates.js#weekdayName, in English.
        let weekday = model.isoWeekday(date).map { Dates.dayLong[$0 % 7] } ?? ""
        return "\(weekday) \(t)"
    }

    // MARK: By folder

    /// folderGroups: the live trackers grouped by folder (D-13). Each folder
    /// that holds a live tracker is a group, in folder order, its trackers
    /// in the folder's own order ("3 trackers"); a tracker in two folders is
    /// drawn in both. The trackers in no folder come last as "In no folder",
    /// with no title when no folder is drawn. A group space's descriptor is
    /// never a folder.
    ///
    /// `withEmpty` (the list, where folders are edited) keeps every folder
    /// in its place, an empty one with no trackers, "Empty" beside its
    /// title and `empty` saying why: "Its trackers are archived." when a
    /// member is a tracker given here that is archived, else "Nothing in
    /// it yet." "In no folder" is then always titled.
    public static func folderGroups(_ trackers: [TrackerRef], _ folders: [FolderRef], withEmpty: Bool = false) -> [BoardGroup] {
        let pool = live(trackers)
        let groups = TrackerList.groupTracks(pool, folders).map { g -> BoardGroup in
            if JSText.utf8Equal(g.key, "ungrouped") {
                return BoardGroup(key: g.key, kind: .none, title: g.name == nil ? nil : inNoFolder, state: .none, trackers: g.tracks)
            }
            return BoardGroup(key: g.key, kind: .folder, title: g.name, state: .folder,
                              meta: "\(g.tracks.count) \(g.tracks.count == 1 ? "tracker" : "trackers")", trackers: g.tracks)
        }
        guard withEmpty else { return groups }
        let all = folders.filter { !$0.uri.isEmpty && !TrackerList.isSpaceDescriptor($0) }
        let shown = Set(groups.map { OrderedJSON.ExactKey($0.key) })
        guard all.contains(where: { !shown.contains(OrderedJSON.ExactKey($0.uri)) }) else { return groups }

        // Rebuilt in folder order, the empty ones in their places, "In no folder" last.
        var byKey = JSStringMap<BoardGroup>()
        for group in groups { byKey.set(group.key, group) }
        let liveUris = Set(pool.map { OrderedJSON.ExactKey($0.uri) })
        let allUris = Set(trackers.filter { !$0.uri.isEmpty }.map { OrderedJSON.ExactKey($0.uri) })
        var out: [BoardGroup] = []
        for folder in all {
            if let group = byKey[folder.uri] {
                out.append(group)
                continue
            }
            // groupTracks draws every folder with a live tracker in it, so this one has none.
            let archived = (folder.value["members"]?.arrayValue ?? []).contains { member in
                guard let uri = member.stringValue.map(OrderedJSON.ExactKey.init) else { return false }
                return allUris.contains(uri) && !liveUris.contains(uri)
            }
            out.append(BoardGroup(key: folder.uri, kind: .folder, title: jsTruthyText(folder.value["name"]) ?? "Folder", state: .folder,
                                  meta: "Empty", trackers: [], empty: archived ? itsTrackersAreArchived : nothingInIt))
        }
        if var rest = groups.first(where: { $0.kind == .none }) {
            rest.title = inNoFolder
            out.append(rest)
        }
        return out
    }

    // MARK: The folder sheet

    /// folderPickList: the trackers a folder can hold, in the store's order:
    /// live ones in the public repo. A folder is a public record, so a
    /// tracker in a space never goes in one.
    public static func folderPickList(_ trackers: [TrackerRef]) -> [TrackerRef] {
        live(trackers).filter { ($0.space ?? "").isEmpty && !SpaceURI.isSpace($0.uri) }
    }

    /// folderMembersToSave: a folder's members after its sheet is saved: the
    /// chosen trackers in the order chosen, then what it held that the sheet
    /// did not offer (a challenge, an archived tracker, one this device does
    /// not know), in their old order, so saving never drops them. Each once,
    /// and never an empty one.
    public static func folderMembersToSave(_ before: [String], chosen: [String], listed: [String]) -> [String] {
        let offered = Set(listed.map(OrderedJSON.ExactKey.init))
        var seen = Set<OrderedJSON.ExactKey>()
        var out: [String] = []
        for uri in chosen where !uri.isEmpty && seen.insert(OrderedJSON.ExactKey(uri)).inserted {
            out.append(uri)
        }
        for uri in before where !uri.isEmpty && !offered.contains(OrderedJSON.ExactKey(uri)) {
            if seen.insert(OrderedJSON.ExactKey(uri)).inserted { out.append(uri) }
        }
        return out
    }

    /// moveMember: `list` with `uri` moved one place up (`dir` -1) or down
    /// (1). At an end, or for a URI not in it, the list comes back as it was
    /// (the JS hands back the same array).
    public static func moveMember(_ list: [String], uri: String, dir: Int) -> [String] {
        guard let i = list.firstIndex(where: { JSText.utf8Equal($0, uri) }) else { return list }
        let (j, overflow) = i.addingReportingOverflow(dir)
        guard !overflow, j >= 0, j < list.count else { return list }
        var next = list
        next.swapAt(i, j)
        return next
    }

    // MARK: Search and count

    /// filterGroups: the groups with only the trackers whose name or
    /// description holds every word of `query` (`TrackerList.matchesQuery`),
    /// empty groups dropped. A blank query gives the groups as they are.
    public static func filterGroups(_ groups: [BoardGroup], _ query: String?) -> [BoardGroup] {
        let q = JSText.trim(query ?? "")
        if q.isEmpty { return groups }
        return groups.compactMap { group in
            var group = group
            group.trackers = group.trackers.filter { TrackerList.matchesQuery($0, q) }
            return group.trackers.isEmpty ? nil : group
        }
    }

    /// countTrackers: how many trackers the groups hold, each once (a
    /// tracker in two folders is drawn in both). A tracker is told by its
    /// URI; one with none (no group here holds one) by the whole record.
    public static func countTrackers(_ groups: [BoardGroup]) -> Int {
        enum Seen: Hashable {
            case uri(OrderedJSON.ExactKey)
            case record(RepoRecord)
        }
        var seen = Set<Seen>()
        for group in groups {
            for tracker in group.trackers { seen.insert(tracker.uri.isEmpty ? .record(tracker) : .uri(OrderedJSON.ExactKey(tracker.uri))) }
        }
        return seen.count
    }

    // MARK: Private

    /// `(trackers || []).filter((t) => t?.uri && !t.value?.archivedAt)`.
    private static func live(_ trackers: [TrackerRef]) -> [TrackerRef] {
        trackers.filter { !$0.uri.isEmpty && !$0.tracker.isArchived }
    }
}
