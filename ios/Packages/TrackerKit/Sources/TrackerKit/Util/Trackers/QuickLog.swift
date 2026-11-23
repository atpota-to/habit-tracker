import Foundation

// utils/quicklog.js (05 §2.18): the Quick Log's arrangement, kept on the
// preferences record (`preferences.quickLog`, 01's `QuickLogLayout`).
//
//   items    trackers and folders of trackers (one level deep), in order
//   removed  the URIs of trackers taken off it
//
// A tracker that is neither arranged nor removed shows as a trailing full
// row, so a new tracker appears until it is arranged. Every function here
// is pure and hands back a new list; `normalize` is the way in from the
// record, and the rest take what it returns.

/// QL_MODES: how a tracker sits on the Quick Log.
public enum QuickLogMode: String, Sendable, CaseIterable, Codable {
    case off, full, square
}

/// The arrangement, normalized: `{ items, removed }`.
public struct QuickLogState: Sendable, Hashable {
    public var items: [QuickLogItem]
    public var removed: [String]

    public init(items: [QuickLogItem] = [], removed: [String] = []) {
        self.items = items
        self.removed = removed
    }
}

/// The one-tap actions that are not a preset: a yes or no's two answers,
/// the clock, a project's next step, and opening the sheet to write or to
/// add a row. A number tracker's own are its presets' ids.
public enum TapOptionValue: String, Sendable, CaseIterable {
    case done, missed, clock, next, write, open
}

/// One choice of a square button's one-tap action. `value` is a
/// `TapOptionValue`'s raw value or a preset's id; nil for a preset that has
/// no id (JS `undefined`).
public struct TapOption: Sendable, Hashable {
    public var value: String?
    public var label: String

    public init(value: String?, label: String) {
        self.value = value
        self.label = label
    }
}

/// `tapOptions`' answer: the choices, and the one a button starts with.
public struct TapOptions: Sendable, Hashable {
    public var options: [TapOption]
    public var def: String?

    public init(options: [TapOption], def: String?) {
        self.options = options
        self.def = def
    }
}

public enum QuickLog {
    // MARK: Normalizing

    /// normalizeQuickLog: whatever the record holds as a well-formed
    /// arrangement.
    ///
    /// A tracker item is an object with a string `uri`; it keeps `type`,
    /// `uri`, `size` (`square`, else `full`) and its tap (`tap`, or the
    /// older `presetId` when `tap` is missing or `null`), and nothing else.
    /// A folder (`type: "folder"`) keeps its `id`, `name` (else "Folder"),
    /// `icon` when it has one, and its tracker items. Anything else is
    /// dropped. `removed` keeps its strings.
    ///
    /// `newId` makes the id of a folder that has none (the JS calls
    /// `generateRkey()`). It is asked only then. Pass the store's
    /// `ids.tid`, or `generateRkey`: the caller says where ids come from
    /// (00 §3.8).
    public static func normalize(_ raw: JSONValue?, newId: () -> String) -> QuickLogState {
        let layout = raw?.objectValue
        let items = (layout?["items"]?.arrayValue ?? []).compactMap { normItem($0, newId: newId) }
        let removed = (layout?["removed"]?.arrayValue ?? []).compactMap(\.stringValue)
        return QuickLogState(items: items, removed: removed)
    }

    // MARK: Queries

    /// referencedUris: every tracker URI in the arrangement, at the top or
    /// in a folder, each once, in the order it first comes.
    ///
    /// The JS answers with a `Set`, which tells two URIs apart by their
    /// code units and lists them in that order. A `Set<String>` would call
    /// two spellings of one character the same URI, so this is the list.
    public static func referencedUris(_ items: [QuickLogItem]) -> [String] {
        var seen: Set<OrderedJSON.ExactKey> = []
        var uris: [String] = []
        func add(_ uri: String?) {
            if let uri, seen.insert(OrderedJSON.ExactKey(uri)).inserted { uris.append(uri) }
        }
        for item in items {
            switch item {
            case .folder(let folder): for child in children(of: folder) { add(child.uri) }
            case .tracker(let tracker): add(tracker.uri)
            }
        }
        return uris
    }

    /// findItemSize: the size of the first item for this tracker, or nil
    /// when it is not arranged.
    public static func findItemSize(_ items: [QuickLogItem], _ uri: String) -> QuickLogSize? {
        find(items, uri)?["size"].flatMap(QuickLogSize.init(json:))
    }

    /// findTap: the one-tap action of the first item for this tracker, or
    /// nil when it has none.
    public static func findTap(_ items: [QuickLogItem], _ uri: String) -> String? {
        find(items, uri)?["tap"]?.stringValue
    }

    /// modeFor: `off` for a removed tracker, else its size. A tracker that
    /// is not arranged is `full`: it shows as a trailing row.
    public static func mode(for state: QuickLogState, _ uri: String) -> QuickLogMode {
        if state.removed.contains(where: { same($0, uri) }) { return .off }
        return find(state.items, uri)?["size"] == .string("square") ? .square : .full
    }

    /// resolveLayout: the arrangement against the live trackers, as the
    /// list to draw. Items for a tracker that is gone or archived are
    /// dropped (a folder stays, even empty), and every live tracker that is
    /// neither arranged nor removed follows as a full row, in store order.
    public static func resolveLayout(_ state: QuickLogState, active: [TrackerRef]) -> [QuickLogItem] {
        let live = Set(active.map { OrderedJSON.ExactKey($0.uri) })
        func isLive(_ uri: String?) -> Bool { uri.map { live.contains(OrderedJSON.ExactKey($0)) } ?? false }

        var out: [QuickLogItem] = []
        for item in state.items {
            switch item {
            case .folder(let folder): out.append(.folder(with(folder, children: children(of: folder).filter { isLive($0.uri) })))
            case .tracker(let tracker): if isLive(tracker.uri) { out.append(item) }
            }
        }
        let referenced = Set(referencedUris(state.items).map(OrderedJSON.ExactKey.init))
        let removed = Set(state.removed.map(OrderedJSON.ExactKey.init))
        for tracker in active {
            let key = OrderedJSON.ExactKey(tracker.uri)
            if !referenced.contains(key), !removed.contains(key) { out.append(.tracker(trackerItem(uri: tracker.uri, size: "full", tap: nil))) }
        }
        return out
    }

    // MARK: Changes

    /// stripUri: the arrangement without this tracker, at the top and in
    /// every folder.
    public static func stripUri(_ items: [QuickLogItem], _ uri: String) -> [QuickLogItem] {
        items.compactMap { item -> QuickLogItem? in
            switch item {
            case .folder(let folder): .folder(with(folder, children: children(of: folder).filter { !same($0.uri, uri) }))
            case .tracker(let tracker): same(tracker.uri, uri) ? nil : item
            }
        }
    }

    /// setUriSize: every item for this tracker at this size.
    public static func setUriSize(_ items: [QuickLogItem], _ uri: String, _ size: QuickLogSize) -> [QuickLogItem] {
        mapTrackers(items) { item in
            guard same(item.uri, uri) else { return item }
            var item = item
            item.raw["size"] = .string(size.rawValue)
            return item
        }
    }

    /// setTap: every item for this tracker with this one-tap action; nil or
    /// `""` takes the action away.
    public static func setTap(_ items: [QuickLogItem], _ uri: String, _ tap: String?) -> [QuickLogItem] {
        mapTrackers(items) { item in
            guard same(item.uri, uri) else { return item }
            var item = item
            item.raw["tap"] = (tap ?? "").isEmpty ? nil : tap.map(JSONValue.string)
            return item
        }
    }

    /// moveTopTo: a top-level item moved from one place to another. A move,
    /// not a swap: the items between shift by one. The same list for equal
    /// places or one out of range.
    public static func moveTopTo(_ items: [QuickLogItem], from: Int, to: Int) -> [QuickLogItem] {
        moveIndex(items, from, to)
    }

    /// moveChildTo: a tracker moved inside a folder.
    public static func moveChildTo(_ items: [QuickLogItem], folderId: String, from: Int, to: Int) -> [QuickLogItem] {
        items.map { item in
            guard case .folder(let folder) = item, isFolder(folder, folderId) else { return item }
            let kids = children(of: folder)
            // `next === kids`: no move was made. Asked of the places and not
            // of the lists, which Swift would call equal after a move that
            // swapped two spellings of one URI.
            guard from != to, kids.indices.contains(from), kids.indices.contains(to) else { return item }
            return .folder(with(folder, children: moveIndex(kids, from, to)))
        }
    }

    /// addFolder: a new, empty folder at the end, named `name` (trimmed) or
    /// "Folder". `newId` makes its id, as in `normalize`.
    public static func addFolder(_ items: [QuickLogItem], name: String?, newId: () -> String) -> (items: [QuickLogItem], id: String) {
        let id = newId()
        let trimmed = JSText.trim(name ?? "")
        let folder = QuickLogFolderItem(raw: [
            "type": .string(QuickLogFolderItem.wireType), "id": .string(id), "name": .string(trimmed.isEmpty ? "Folder" : trimmed),
            "items": [],
        ])
        return (items + [.folder(folder)], id)
    }

    /// updateFolder: the folder with a new name, a new icon, or both. nil
    /// leaves that one as it is.
    public static func updateFolder(_ items: [QuickLogItem], folderId: String, name: String? = nil, icon: String? = nil) -> [QuickLogItem] {
        items.map { item in
            guard case .folder(var folder) = item, isFolder(folder, folderId) else { return item }
            if let name { folder.name = name }
            if let icon { folder.icon = icon }
            return .folder(folder)
        }
    }

    /// ungroupFolder: the folder replaced, in its place, by its trackers.
    public static func ungroupFolder(_ items: [QuickLogItem], folderId: String) -> [QuickLogItem] {
        items.flatMap { item -> [QuickLogItem] in
            guard case .folder(let folder) = item, isFolder(folder, folderId) else { return [item] }
            return children(of: folder).map(QuickLogItem.tracker)
        }
    }

    /// assignFolder: a tracker moved into a folder, or back to the top
    /// level with no folder (nil or `""`), keeping its size and its tap. A
    /// tracker that was not arranged joins as a full row, and a folder that
    /// is not there puts it at the top level.
    public static func assignFolder(_ items: [QuickLogItem], uri: String, folderId: String?) -> [QuickLogItem] {
        let found = find(items, uri)
        let entry = trackerItem(uri: uri, size: truthy(found?["size"]) ?? "full", tap: truthy(found?["tap"]))
        let stripped = stripUri(items, uri)
        guard let folderId, !folderId.isEmpty else { return stripped + [.tracker(entry)] }
        var placed = false
        let next = stripped.map { item -> QuickLogItem in
            guard case .folder(let folder) = item, isFolder(folder, folderId) else { return item }
            placed = true
            return .folder(with(folder, children: children(of: folder) + [entry]))
        }
        return placed ? next : stripped + [.tracker(entry)]
    }

    // MARK: One-tap actions

    /// tapOptions: what one tap on a square button can do, by the tracker's
    /// substrate and input method.
    ///
    /// A yes or no: Mark done, Mark missed. A time tracker: the clock. A
    /// project: its next step. A list: open to write. A dataset: open to
    /// add a row. Any other (a count, an amount, a rating, a game): the
    /// tracker's own presets, each labelled by `labelFor`, else by its
    /// label, else by its value as text.
    public static func tapOptions(_ tracker: TrackerRef, labelFor: ((Preset) -> String)? = nil) -> TapOptions {
        let fixed: [TapOptionValue]
        switch tapKind(tracker) {
        case .toggle: fixed = [.done, .missed]
        case .one(let action): fixed = [action]
        case .presets:
            let presets = tracker.tracker.presets ?? []
            let options = presets.map { preset -> TapOption in
                let label = preset.raw["label"]
                let words = labelFor.map { $0(preset) } ?? (jsTruthy(label) ? jsString(label) : jsString(preset.raw["value"]))
                return TapOption(value: preset.id, label: words)
            }
            return TapOptions(options: options, def: presets.first?.id)
        }
        return TapOptions(options: fixed.map { TapOption(value: $0.rawValue, label: label(of: $0)) }, def: fixed[0].rawValue)
    }

    /// resolveTap: the one-tap action in force for an item. A yes or no is
    /// `missed` only when the item says so, else `done`; the substrates with
    /// one action have that one; a preset tracker has the item's preset
    /// when the tracker still has it, else its first preset, else none.
    public static func resolveTap(_ tracker: TrackerRef, item: QuickLogItem?) -> String? {
        let raw = item.flatMap(rawTap)
        switch tapKind(tracker) {
        case .toggle:
            return raw == .string(TapOptionValue.missed.rawValue) ? TapOptionValue.missed.rawValue : TapOptionValue.done.rawValue
        case .one(let action):
            return action.rawValue
        case .presets:
            let presets = tracker.tracker.presets ?? []
            if let tap = raw?.stringValue, !tap.isEmpty, presets.contains(where: { same($0.id, tap) }) { return tap }
            return presets.first?.id
        }
    }

    /// applyMode: a tracker's mode changed from its settings. `off` takes
    /// it out of the arrangement and puts it in `removed`; a size takes it
    /// out of `removed` and sizes its items, or adds it at the end when it
    /// was not arranged.
    public static func applyMode(_ state: QuickLogState, uri: String, mode: QuickLogMode) -> QuickLogState {
        if mode == .off {
            let listed = state.removed.contains { same($0, uri) }
            return QuickLogState(items: stripUri(state.items, uri), removed: listed ? state.removed : state.removed + [uri])
        }
        let size: QuickLogSize = mode == .square ? .square : .full
        let removed = state.removed.filter { !same($0, uri) }
        if let held = find(state.items, uri)?["size"], !held.isNull {
            return QuickLogState(items: setUriSize(state.items, uri, size), removed: removed)
        }
        return QuickLogState(items: state.items + [.tracker(trackerItem(uri: uri, size: .string(size.rawValue), tap: nil))],
                             removed: removed)
    }

    // MARK: Private

    /// JS `a === b` for a URI or an id: code unit for code unit.
    private static func same(_ a: String?, _ b: String) -> Bool {
        a.map { JSText.utf8Equal($0, b) } ?? false
    }

    private static func truthy(_ value: JSONValue?) -> JSONValue? {
        jsTruthy(value) ? value : nil
    }

    /// `it.items || []`.
    private static func children(of folder: QuickLogFolderItem) -> [QuickLogTrackerItem] {
        folder.items ?? []
    }

    /// `{ ...folder, items }`.
    private static func with(_ folder: QuickLogFolderItem, children: [QuickLogTrackerItem]) -> QuickLogFolderItem {
        var folder = folder
        folder.items = children
        return folder
    }

    /// `it.type === 'folder' && it.id === folderId`, for an item that is a folder.
    private static func isFolder(_ folder: QuickLogFolderItem, _ id: String) -> Bool {
        same(folder.raw["id"]?.stringValue, id)
    }

    /// The first item for a tracker, at the top or in a folder, in item order.
    private static func find(_ items: [QuickLogItem], _ uri: String) -> JSONObject? {
        for item in items {
            switch item {
            case .folder(let folder):
                if let child = children(of: folder).first(where: { same($0.uri, uri) }) { return child.raw }
            case .tracker(let tracker):
                if same(tracker.uri, uri) { return tracker.raw }
            }
        }
        return nil
    }

    private static func rawTap(_ item: QuickLogItem) -> JSONValue? {
        switch item {
        case .tracker(let tracker): tracker.raw["tap"]
        case .folder(let folder): folder.raw["tap"]
        }
    }

    /// Every tracker item, at the top and in a folder, through `change`.
    private static func mapTrackers(_ items: [QuickLogItem], _ change: (QuickLogTrackerItem) -> QuickLogTrackerItem) -> [QuickLogItem] {
        items.map { item in
            switch item {
            case .folder(let folder): .folder(with(folder, children: children(of: folder).map(change)))
            case .tracker(let tracker): .tracker(change(tracker))
            }
        }
    }

    /// moveIndex: the item at `from` taken out and put in at `to`.
    private static func moveIndex<T>(_ list: [T], _ from: Int, _ to: Int) -> [T] {
        guard from != to, list.indices.contains(from), list.indices.contains(to) else { return list }
        var next = list
        next.insert(next.remove(at: from), at: to)
        return next
    }

    /// `{ type: 'tracker', uri, size, tap? }`.
    private static func trackerItem(uri: String, size: JSONValue, tap: JSONValue?) -> QuickLogTrackerItem {
        var raw: JSONObject = ["type": .string(QuickLogTrackerItem.wireType), "uri": .string(uri), "size": size]
        if let tap { raw["tap"] = tap }
        return QuickLogTrackerItem(raw: raw)
    }

    /// normTracker: an object with a string `uri`, cut to the keys an item has.
    private static func normTracker(_ value: JSONValue) -> QuickLogTrackerItem? {
        guard let item = value.objectValue, let uri = item["uri"]?.stringValue else { return nil }
        // `it.tap ?? it.presetId`, kept when truthy.
        let tap: JSONValue?
        if let held = item["tap"], !held.isNull { tap = held } else { tap = item["presetId"] }
        return trackerItem(uri: uri, size: item["size"] == .string("square") ? "square" : "full", tap: truthy(tap))
    }

    private static func normItem(_ value: JSONValue, newId: () -> String) -> QuickLogItem? {
        guard let item = value.objectValue else { return nil }
        guard item["type"] == .string(QuickLogFolderItem.wireType) else { return normTracker(value).map(QuickLogItem.tracker) }
        var raw: JSONObject = ["type": .string(QuickLogFolderItem.wireType)]
        raw["id"] = truthy(item["id"]) ?? .string(newId())
        raw["name"] = truthy(item["name"]) ?? "Folder"
        raw["icon"] = truthy(item["icon"])
        raw["items"] = .array((item["items"]?.arrayValue ?? []).compactMap { normTracker($0)?.json })
        return .folder(QuickLogFolderItem(raw: raw))
    }

    /// Where a tracker's one-tap action comes from.
    private enum TapKind {
        /// A yes or no: done, or missed.
        case toggle
        /// A substrate with one action.
        case one(TapOptionValue)
        /// The tracker's own presets: a count, an amount, a rating, a game.
        case presets
    }

    private static func tapKind(_ tracker: TrackerRef) -> TapKind {
        switch tracker.substrate {
        case .number? where tracker.inputMethod == .toggle: .toggle
        case .time?: .one(.clock)
        case .project?: .one(.next)
        case .list?: .one(.write)
        case .dataset?: .one(.open)
        case .number?, .game?, nil: .presets
        }
    }

    private static func label(of value: TapOptionValue) -> String {
        switch value {
        case .done: "Mark done"
        case .missed: "Mark missed"
        case .clock: "Start / stop the clock"
        case .next: "Complete next milestone"
        case .write: "Open to write"
        case .open: "Open to add a row"
        }
    }
}
