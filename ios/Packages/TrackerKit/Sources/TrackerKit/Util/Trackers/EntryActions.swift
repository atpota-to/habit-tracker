// Edit and delete one logged thing (docs/ios/port/05-utils-trackers.md §2.19;
// `src/utils/entryActions.js`; vectors §5.17). A number tracker holds one
// entry a day, found and cleared by its day; every other substrate appends
// entries, found and deleted by rkey.
//
// Pure but for `deleteEntry`, whose store calls are handed in as
// `EntryDeleteActions` (`TrackerStore` conforms).

import Foundation

public enum EditTargetKind: String, Sendable, CaseIterable {
    /// A number tracker's day, in History.
    case history
    case timeEntry, scorecard, logComposer, formComposer
    /// Read it up close: there is no rkey to edit.
    case entry
    /// The tracker's page: a project's step, or nothing to edit.
    case tracker
}

/// Where editing an entry happens, for the router or an overlay to resolve.
public struct EditTarget: Sendable, Hashable {
    public var kind: EditTargetKind
    public var uri: String
    public var date: String?
    public var rkey: String?
    public var entry: EntryRef?
    public var item: HistoryItem?

    public init(kind: EditTargetKind, uri: String, date: String? = nil, rkey: String? = nil, entry: EntryRef? = nil, item: HistoryItem? = nil) {
        self.kind = kind
        self.uri = uri
        self.date = date
        self.rkey = rkey
        self.entry = entry
        self.item = item
    }
}

/// The store's delete for a substrate's entry.
public enum DeleteAction: String, Sendable, CaseIterable {
    case clearDay, deleteTimeEntry, deleteListEntry, deleteRow, deleteGameSession
}

/// The store calls `deleteEntry` makes.
@MainActor public protocol EntryDeleteActions {
    /// Returns the records it deleted: another app's of that day too (D-59).
    func clearDay(_ t: TrackerRef, date: String?) async -> [EntryRef]
    func deleteTimeEntry(_ t: TrackerRef, _ e: EntryRef) async
    func deleteListEntry(_ t: TrackerRef, _ e: EntryRef) async
    func deleteRow(_ t: TrackerRef, _ e: EntryRef) async
    func deleteGameSession(_ t: TrackerRef, _ e: EntryRef) async
    func toggleMilestone(_ t: TrackerRef, _ id: String) async
    func restoreEntry(_ t: TrackerRef, _ e: EntryRef) async
}

/// How a delete is said: its words, how it is drawn, how long it is up (nil
/// for the toast's own), and Undo.
public typealias DeleteToast = @MainActor (_ message: String, _ kind: ToastKind, _ duration: Duration?, _ action: ToastAction?) -> Void

public enum EntryActions {
    /// `editTargetFor(tracker, entry, { milestoneId, item })`.
    public static func editTarget(for t: TrackerRef, entry: EntryRef? = nil, milestoneId: String? = nil, item: HistoryItem? = nil) -> EditTarget {
        if milestoneId?.isEmpty == false { return EditTarget(kind: .tracker, uri: t.uri) }
        let rkey = entry.flatMap { present($0.rkey) }
        switch t.substrate {
        case .number?: return EditTarget(kind: .history, uri: t.uri, date: present(entry?.entry.date) ?? present(item?.date))
        case .time?: return EditTarget(kind: .timeEntry, uri: t.uri, rkey: rkey)
        case .game?: return EditTarget(kind: .scorecard, uri: t.uri, rkey: rkey)
        case .list? where rkey != nil: return EditTarget(kind: .logComposer, uri: t.uri, rkey: rkey)
        case .dataset? where rkey != nil: return EditTarget(kind: .formComposer, uri: t.uri, rkey: rkey)
        default:
            return item == nil && entry == nil
                ? EditTarget(kind: .tracker, uri: t.uri)
                : EditTarget(kind: .entry, uri: t.uri, entry: entry, item: item)
        }
    }

    /// `deleteActionFor(tracker)`: nil for a project, which has no entries.
    public static func deleteAction(for t: TrackerRef) -> DeleteAction? {
        switch t.substrate {
        case .number?: .clearDay
        case .time?: .deleteTimeEntry
        case .list?: .deleteListEntry
        case .dataset?: .deleteRow
        case .game?: .deleteGameSession
        case .project?, nil: nil
        }
    }

    /// `photoCount(entry)`: a delete of an entry with photos can't be undone,
    /// because the PDS lets go of them with the record.
    public static func photoCount(_ e: EntryRef?) -> Int {
        (e?.value["images"]?.arrayValue ?? []).count { jsTruthy($0.objectValue?["image"]) }
    }

    /// `deletedWords(photos, entries)`: the toast after a delete. `entries` is
    /// more than one for a number's day another app had written too.
    public static func deletedWords(photos: Int = 0, entries: Int = 1) -> String {
        switch photos {
        case ...0: entries > 1 ? "\(entries) entries deleted" : "Entry deleted"
        case 1: "Entry and its photo deleted"
        default: "Entry and its \(photos) photos deleted"
        }
    }

    /// `deleteEntry(tracker, entry, deps)`: deletes one logged thing and
    /// offers Undo, which puts the exact record back. A project's step is
    /// un-ticked instead, with no toast. An entry with photos has no Undo, so
    /// it goes only when `confirm` (told how many) says so, and never without
    /// one. Returns whether anything was deleted.
    @MainActor @discardableResult
    public static func deleteEntry(_ t: TrackerRef?, _ e: EntryRef?, actions: any EntryDeleteActions, toast: DeleteToast? = nil,
                                   milestoneId: String? = nil, confirm: (@MainActor (_ photos: Int) async -> Bool)? = nil) async -> Bool {
        guard let t else { return false }
        if let milestoneId, !milestoneId.isEmpty {
            await actions.toggleMilestone(t, milestoneId)
            return true
        }
        guard let e, let action = deleteAction(for: t) else { return false }
        let photos = photoCount(e)
        if photos > 0 {
            guard let confirm, await confirm(photos) else { return false }
        }
        var gone = [e]
        switch action {
        case .clearDay:
            gone += await actions.clearDay(t, date: present(e.entry.date)).filter { $0.rkey != e.rkey }
        case .deleteTimeEntry: await actions.deleteTimeEntry(t, e)
        case .deleteListEntry: await actions.deleteListEntry(t, e)
        case .deleteRow: await actions.deleteRow(t, e)
        case .deleteGameSession: await actions.deleteGameSession(t, e)
        }
        if photos > 0 {
            toast?(deletedWords(photos: photos), .info, nil, nil)
        } else {
            toast?(deletedWords(entries: gone.count), .info, undoTime, ToastAction(label: "Undo") { [gone] in
                Task { for entry in gone { await actions.restoreEntry(t, entry) } }
            })
        }
        return true
    }

    /// How long Undo is offered (the web's 6000 ms).
    public static let undoTime: Duration = .milliseconds(6000)

    /// `liveEntryFor(tracker, entries, { rkey, date })`: the record behind a
    /// line, so an edit made since shows; nil when it is gone.
    public static func liveEntry(for t: TrackerRef?, _ entries: [EntryRef], rkey: String? = nil, date: String? = nil) -> EntryRef? {
        guard let t else { return nil }
        return t.substrate == .number
            ? date.flatMap { day in entries.first { $0.entry.date == day } }
            : rkey.flatMap { key in entries.first { $0.rkey == key } }
    }

    /// `readingOf(tracker, entry, { milestone })`: an entry's figure read up
    /// close: "Done" for a step, a time, "Done" or "Not done", else the figure
    /// with its unit. "" for a list or a form, whose words are the reading.
    public static func reading(of t: TrackerRef, _ e: EntryRef?, milestone: Bool = false, viewer: UnitsViewer, locale: Locale) -> String {
        if milestone { return "Done" }
        let value = e?.value["value"]?.doubleValue ?? 0
        switch t.substrate {
        case .time?: return DurationText.formatDurationPadded(value)
        case .list?, .dataset?: return ""
        default: break
        }
        if t.tracker.inputMethod == .toggle { return value >= 1 ? "Done" : "Not done" }
        if let measured = Figures.measuredFigureStored(FigureHolder(t), value, viewer: viewer) { return measured }
        let real = jsRound(fromStored(value, scale: t.tracker.effectiveScale) * 1000) / 1000
        return JSFormat.formatReading(real, unit: t.tracker.unit ?? "", locale: locale)
    }

    private static func present(_ s: String?) -> String? { s?.isEmpty == false ? s : nil }
}
