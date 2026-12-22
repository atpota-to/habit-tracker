// The Quick Log layout (docs/ios/port/05-utils-trackers.md §2.18, §3.3;
// `src/utils/quicklog.js`; vectors §5.17): which trackers, in what order, at
// what size and with which one tap, kept on the preferences record's
// `quickLog` (01 `QuickLogLayout`). Nothing on the web draws it (D-12); the
// iOS widgets and controls read it.
//
// A tracker neither arranged nor removed follows as a full row, so a new
// tracker always shows. Every change is a new value, and an item keeps the
// keys this file doesn't know.

import Foundation

/// `QL_MODES`: a tracker's place in the layout.
public enum QuickLogMode: String, Sendable, CaseIterable {
    case off, full, square
}

/// `normalizeQuickLog`'s answer.
public struct QuickLogState: Sendable, Hashable {
    public var items: [QuickLogItem]
    /// The trackers a person took out, which don't follow at the end.
    public var removed: [String]

    public init(items: [QuickLogItem] = [], removed: [String] = []) {
        self.items = items
        self.removed = removed
    }
}

/// The one taps that aren't a preset's id.
public enum TapOptionValue: String, Sendable, CaseIterable {
    case done, missed, clock, next, write, open
}

/// Something a square's tap can do.
public struct TapOption: Sendable, Hashable {
    /// A `TapOptionValue`, or a preset's id.
    public var value: String
    public var label: String

    public init(value: String, label: String) {
        self.value = value
        self.label = label
    }
}

/// `tapOptions`' answer.
public struct TapOptions: Sendable, Hashable {
    public var options: [TapOption]
    /// What it does until someone picks; nil when there is nothing to do.
    public var def: String?

    public init(options: [TapOption], def: String?) {
        self.options = options
        self.def = def
    }
}

public enum QuickLog {
    // MARK: Reading the record

    /// `normalizeQuickLog(ql)`: whatever is on the record, well formed: only
    /// items the app draws, each with a known size, `presetId` read as `tap`,
    /// and a folder with an id (a new one where it has none) and a name.
    public static func normalize(_ raw: JSONValue?) -> QuickLogState {
        let o = raw?.objectValue
        return QuickLogState(items: (o?["items"]?.arrayValue ?? []).compactMap(item),
                             removed: (o?["removed"]?.arrayValue ?? []).compactMap(\.stringValue))
    }

    private static func item(_ json: JSONValue) -> QuickLogItem? {
        guard case .folder(let f)? = QuickLogItem(json: json) else { return tracker(json).map(QuickLogItem.tracker) }
        let children = (f.raw["items"]?.arrayValue ?? []).compactMap(tracker).map(\.json)
        var out: JSONObject = ["type": "folder", "items": .array(children)]
        out["id"] = jsTruthy(f.raw["id"]) ? f.raw["id"] : .string(generateRkey())
        out["name"] = jsTruthy(f.raw["name"]) ? f.raw["name"] : "Folder"
        if jsTruthy(f.raw["icon"]) { out["icon"] = f.raw["icon"] }
        return .folder(QuickLogFolderItem(raw: out))
    }

    private static func tracker(_ json: JSONValue) -> QuickLogTrackerItem? {
        guard let o = json.objectValue, let uri = o["uri"]?.stringValue else { return nil }
        let it = QuickLogTrackerItem(raw: o)
        return entry(uri, it.size == .square ? .square : .full, tap: it.effectiveTap)
    }

    private static func entry(_ uri: String, _ size: QuickLogSize, tap: String? = nil) -> QuickLogTrackerItem {
        var out: JSONObject = ["type": "tracker", "uri": .string(uri), "size": .string(size.rawValue)]
        if let tap, !tap.isEmpty { out["tap"] = .string(tap) }
        return QuickLogTrackerItem(raw: out)
    }

    // MARK: Questions

    /// `referencedUris(items)`: every tracker in the arrangement, folders'
    /// included.
    public static func referencedUris(_ items: [QuickLogItem]) -> Set<String> {
        Set(items.flatMap(trackers).compactMap(\.uri))
    }

    /// `findItemSize(items, uri)`: its size, the first time it is met; nil
    /// when it isn't arranged.
    public static func findItemSize(_ items: [QuickLogItem], _ uri: String) -> QuickLogSize? { find(items, uri)?.size }

    /// `findTap(items, uri)`.
    public static func findTap(_ items: [QuickLogItem], _ uri: String) -> String? { find(items, uri)?.tap }

    /// `modeFor(state, uri)`: a tracker nobody arranged is `full`, since it
    /// follows as a row.
    public static func mode(for s: QuickLogState, _ uri: String) -> QuickLogMode {
        if s.removed.contains(uri) { return .off }
        return findItemSize(s.items, uri) == .square ? .square : .full
    }

    /// `resolveLayout(state, activeTrackers)`: what to draw: the arrangement
    /// without trackers that are gone or archived (a folder stays, empty or
    /// not), then every live tracker neither arranged nor removed.
    public static func resolveLayout(_ s: QuickLogState, active: [TrackerRef]) -> [QuickLogItem] {
        let live = Set(active.map(\.uri))
        func isLive(_ t: QuickLogTrackerItem) -> Bool { t.uri.map(live.contains) ?? false }
        let kept = s.items.compactMap { it -> QuickLogItem? in
            switch it {
            case .tracker(let t): isLive(t) ? it : nil
            case .folder: mapChildren(it) { $0.filter(isLive) }
            }
        }
        let placed = referencedUris(s.items).union(s.removed)
        return kept + active.filter { !placed.contains($0.uri) }.map { .tracker(entry($0.uri, .full)) }
    }

    // MARK: Changes

    /// `stripUri(items, uri)`: out of the top level and every folder.
    public static func stripUri(_ items: [QuickLogItem], _ uri: String) -> [QuickLogItem] {
        items.compactMap { it in
            switch it {
            case .tracker(let t): t.uri == uri ? nil : it
            case .folder: mapChildren(it) { $0.filter { $0.uri != uri } }
            }
        }
    }

    /// `setUriSize(items, uri, size)`.
    public static func setUriSize(_ items: [QuickLogItem], _ uri: String, _ size: QuickLogSize) -> [QuickLogItem] {
        change(items, uri) { $0.size = size }
    }

    /// `setTap(items, uri, tap)`: nil or `""` goes back to the default.
    public static func setTap(_ items: [QuickLogItem], _ uri: String, _ tap: String?) -> [QuickLogItem] {
        change(items, uri) { $0.tap = tap?.isEmpty == false ? tap : nil }
    }

    /// `moveTopTo(items, from, to)`: a move, never a swap: the rows between
    /// shift by one. Unchanged for a place that doesn't exist.
    public static func moveTopTo(_ items: [QuickLogItem], from: Int, to: Int) -> [QuickLogItem] {
        move(items, from, to)
    }

    /// `moveChildTo(items, folderId, from, to)`: the same, inside a folder.
    public static func moveChildTo(_ items: [QuickLogItem], folderId: String, from: Int, to: Int) -> [QuickLogItem] {
        items.map { isFolder($0, folderId) ? mapChildren($0) { move($0, from, to) } : $0 }
    }

    /// `addFolder(items, name)`: a new folder at the end, and its id.
    public static func addFolder(_ items: [QuickLogItem], name: String?) -> (items: [QuickLogItem], id: String) {
        let id = generateRkey()
        let name = JSText.trim(name ?? "")
        let folder = QuickLogFolderItem(raw: ["type": "folder", "id": .string(id), "name": .string(name.isEmpty ? "Folder" : name), "items": []])
        return (items + [.folder(folder)], id)
    }

    /// `updateFolder(items, folderId, patch)`: a nil name or icon stays as
    /// it is; an icon of `""` is taken off.
    public static func updateFolder(_ items: [QuickLogItem], folderId: String, name: String? = nil, icon: String? = nil) -> [QuickLogItem] {
        items.map { it in
            guard case .folder(var f) = it, isFolder(it, folderId) else { return it }
            if let name { f.name = name }
            if let icon { f.icon = icon.isEmpty ? nil : icon }
            return .folder(f)
        }
    }

    /// `ungroupFolder(items, folderId)`: its trackers, in its place.
    public static func ungroupFolder(_ items: [QuickLogItem], folderId: String) -> [QuickLogItem] {
        items.flatMap { isFolder($0, folderId) ? trackers($0).map(QuickLogItem.tracker) : [$0] }
    }

    /// `assignFolder(items, uri, folderId)`: into a folder's end, or to the
    /// top level's (nil, or a folder that isn't there), keeping its size and
    /// tap.
    public static func assignFolder(_ items: [QuickLogItem], uri: String, folderId: String?) -> [QuickLogItem] {
        let held = entry(uri, findItemSize(items, uri) ?? .full, tap: findTap(items, uri))
        var out = stripUri(items, uri)
        if let folderId, !folderId.isEmpty {
            let homes = out.indices.filter { isFolder(out[$0], folderId) }
            for i in homes { out[i] = mapChildren(out[i]) { $0 + [held] } }
            if !homes.isEmpty { return out }
        }
        out.append(.tracker(held))
        return out
    }

    /// `applyMode(state, uri, mode)`.
    public static func applyMode(_ s: QuickLogState, uri: String, mode: QuickLogMode) -> QuickLogState {
        let size: QuickLogSize
        switch mode {
        case .off:
            return QuickLogState(items: stripUri(s.items, uri), removed: s.removed.contains(uri) ? s.removed : s.removed + [uri])
        case .full: size = .full
        case .square: size = .square
        }
        let placed = find(s.items, uri) != nil
        return QuickLogState(items: placed ? setUriSize(s.items, uri, size) : s.items + [.tracker(entry(uri, size))],
                             removed: s.removed.filter { $0 != uri })
    }

    // MARK: One tap

    /// `tapOptions(tracker, labelFor)`: what a square's tap can do, and what
    /// it does until someone picks. A count, an amount or a rating offers its
    /// quick picks, worded by `labelFor`, else by their own label or figure.
    public static func tapOptions(_ t: TrackerRef, labelFor: ((Preset) -> String)? = nil) -> TapOptions {
        func only(_ value: TapOptionValue, _ label: String) -> TapOptions {
            TapOptions(options: [TapOption(value: value.rawValue, label: label)], def: value.rawValue)
        }
        switch t.substrate {
        case .number where t.inputMethod == .toggle:
            return TapOptions(options: [
                TapOption(value: TapOptionValue.done.rawValue, label: "Mark done"),
                TapOption(value: TapOptionValue.missed.rawValue, label: "Mark missed"),
            ], def: TapOptionValue.done.rawValue)
        case .time: return only(.clock, "Start / stop the clock")
        case .project: return only(.next, "Complete next milestone")
        case .list: return only(.write, "Open to write")
        case .dataset: return only(.open, "Open to add a row")
        default:
            let presets = t.tracker.presets ?? []
            return TapOptions(options: presets.map { p in
                let own = p.label.flatMap { $0.isEmpty ? nil : $0 } ?? jsString(p.raw["value"])
                return TapOption(value: p.id ?? "", label: labelFor?(p) ?? own)
            }, def: presets.first?.id)
        }
    }

    /// `resolveTap(tracker, item)`: what an item's tap does now: its own
    /// pick while the tracker still offers it, else the default.
    public static func resolveTap(_ t: TrackerRef, item: QuickLogItem?) -> String? {
        var raw: String?
        if case .tracker(let it)? = item { raw = it.tap }
        switch t.substrate {
        case .number where t.inputMethod == .toggle:
            return (raw == "missed" ? TapOptionValue.missed : .done).rawValue
        case .time: return TapOptionValue.clock.rawValue
        case .project: return TapOptionValue.next.rawValue
        case .list: return TapOptionValue.write.rawValue
        case .dataset: return TapOptionValue.open.rawValue
        default:
            let ids = (t.tracker.presets ?? []).map(\.id)
            if let raw, !raw.isEmpty, ids.contains(raw) { return raw }
            return ids.first ?? nil
        }
    }

    // MARK: Items

    /// The trackers an item stands for: itself, or a folder's.
    private static func trackers(_ it: QuickLogItem) -> [QuickLogTrackerItem] {
        switch it {
        case .tracker(let t): [t]
        case .folder(let f): f.items ?? []
        }
    }

    private static func find(_ items: [QuickLogItem], _ uri: String) -> QuickLogTrackerItem? {
        items.lazy.flatMap(trackers).first { $0.uri == uri }
    }

    private static func isFolder(_ it: QuickLogItem, _ id: String) -> Bool {
        if case .folder(let f) = it { return f.id == id }
        return false
    }

    /// A folder with its trackers changed; a tracker as it is.
    private static func mapChildren(_ it: QuickLogItem, _ change: ([QuickLogTrackerItem]) -> [QuickLogTrackerItem]) -> QuickLogItem {
        guard case .folder(var f) = it else { return it }
        f.items = change(f.items ?? [])
        return .folder(f)
    }

    /// Every item for `uri`, wherever it is, changed.
    private static func change(_ items: [QuickLogItem], _ uri: String, _ set: (inout QuickLogTrackerItem) -> Void) -> [QuickLogItem] {
        func apply(_ t: QuickLogTrackerItem) -> QuickLogTrackerItem {
            guard t.uri == uri else { return t }
            var t = t
            set(&t)
            return t
        }
        return items.map { it in
            switch it {
            case .tracker(let t): .tracker(apply(t))
            case .folder: mapChildren(it) { $0.map(apply) }
            }
        }
    }

    private static func move<T>(_ list: [T], _ from: Int, _ to: Int) -> [T] {
        guard from != to, list.indices.contains(from), list.indices.contains(to) else { return list }
        var out = list
        out.insert(out.remove(at: from), at: to)
        return out
    }
}
