import Foundation

// utils/entryActions.js (05 §2.19): editing and deleting one logged thing,
// with the store calls handed in. A number tracker holds one entry a day,
// found and cleared by date; every other substrate appends entries, found
// and deleted by record key.

// MOVE(K3.3): belongs in Store/ToastCenter.swift (00 §3.12), with the rest
// of `ToastCenter`. Declared here until then because `deleteEntry` hands
// its toast to a closure of these types.
/// A toast's tone.
public enum ToastKind: String, Sendable {
    case info, success, error
}

// MOVE(K3.3): belongs in Store/ToastCenter.swift (00 §3.12).
/// A toast's one action: its label and what a tap does.
public struct ToastAction: Sendable {
    public let label: String
    public let perform: @MainActor @Sendable () -> Void

    public init(label: String, perform: @escaping @MainActor @Sendable () -> Void) {
        self.label = label
        self.perform = perform
    }
}

// MOVE(2k): belongs in Util/Trackers/TrackerPage.swift, with `historyItems`,
// which builds it (05 §2.5.6). Declared here until then because an
// `EditTarget` can carry the line the caller has.
/// One line of a tracker's history: the entry, its day in words, the
/// clock time the line shows (`time`) and the one that tells two entries of
/// a day apart (`at`), its reading, title and text, and `Imported` or
/// `Automatic` for an entry that was not logged by hand.
public struct HistoryItem: Sendable, Hashable, Identifiable {
    public var id: String
    public var entry: EntryRef
    public var date: String
    public var day: String
    public var time: String
    public var at: String
    public var reading: String
    public var title: String
    public var text: String
    public var flag: String
    public var images: [EntryImage]

    public init(id: String, entry: EntryRef, date: String, day: String, time: String = "", at: String = "", reading: String = "",
                title: String = "", text: String = "", flag: String = "", images: [EntryImage] = []) {
        self.id = id
        self.entry = entry
        self.date = date
        self.day = day
        self.time = time
        self.at = at
        self.reading = reading
        self.title = title
        self.text = text
        self.flag = flag
        self.images = images
    }
}

/// Where editing an entry happens.
public enum EditTargetKind: String, Sendable, CaseIterable {
    /// A number day, by `date`.
    case history
    /// A time session, by `rkey` (nil = add one).
    case timeEntry
    /// A game match, by `rkey`.
    case scorecard
    /// A list entry, by `rkey`.
    case logComposer
    /// A dataset row, by `rkey`.
    case formComposer
    /// Nothing to edit in place: read `entry` or `item` up close.
    case entry
    /// The tracker's own page: a project step, or nothing to edit.
    case tracker
}

/// A place to edit, for a router or an overlay to resolve. Only the members
/// its `kind` names are set.
public struct EditTarget: Sendable, Hashable {
    public var kind: EditTargetKind
    public var uri: String
    public var date: String?
    public var rkey: String?
    public var entry: EntryRef?
    public var item: HistoryItem?

    public init(kind: EditTargetKind, uri: String, date: String? = nil, rkey: String? = nil, entry: EntryRef? = nil,
                item: HistoryItem? = nil) {
        self.kind = kind
        self.uri = uri
        self.date = date
        self.rkey = rkey
        self.entry = entry
        self.item = item
    }
}

/// The store action that deletes a substrate's entry.
public enum DeleteAction: String, Sendable, CaseIterable {
    case clearDay, deleteTimeEntry, deleteListEntry, deleteRow, deleteGameSession
}

/// The store calls `deleteEntry` makes. `TrackerStore` is the one in the
/// app; it is main-actor isolated, and so is this.
@MainActor
public protocol EntryDeleteActions: Sendable {
    func clearDay(_ t: TrackerRef, date: String?) async
    func deleteTimeEntry(_ t: TrackerRef, _ e: EntryRef) async
    func deleteListEntry(_ t: TrackerRef, _ e: EntryRef) async
    func deleteRow(_ t: TrackerRef, _ e: EntryRef) async
    func deleteGameSession(_ t: TrackerRef, _ e: EntryRef) async
    func toggleMilestone(_ t: TrackerRef, _ id: String) async
    func restoreEntry(_ t: TrackerRef, _ e: EntryRef) async
}

public enum EntryActions {
    /// How long the toast that offers Undo stays: the JS's 6000 ms.
    public static let undoTTL: Duration = .milliseconds(6000)

    /// editTargetFor: where editing an entry happens.
    ///
    /// A project step opens its tracker. A number entry edits its day (the
    /// entry's `date`, else the line's, else none); a session edits in the
    /// time entry and a match in the scorecard, by record key (nil to add
    /// one). A list entry or a dataset row with a record key edits in its
    /// composer. Anything else the caller holds is read up close; with
    /// nothing, the tracker opens.
    public static func editTarget(for tracker: TrackerRef, entry: EntryRef? = nil, milestoneId: String? = nil,
                                  item: HistoryItem? = nil) -> EditTarget {
        let uri = tracker.uri
        if nonEmpty(milestoneId) != nil { return EditTarget(kind: .tracker, uri: uri) }
        let rkey = nonEmpty(entry?.rkey)
        switch tracker.substrate {
        case .number?: return EditTarget(kind: .history, uri: uri, date: nonEmpty(entry?.entry.date) ?? nonEmpty(item?.date))
        case .time?: return EditTarget(kind: .timeEntry, uri: uri, rkey: rkey)
        case .game?: return EditTarget(kind: .scorecard, uri: uri, rkey: rkey)
        case .list? where rkey != nil: return EditTarget(kind: .logComposer, uri: uri, rkey: rkey)
        case .dataset? where rkey != nil: return EditTarget(kind: .formComposer, uri: uri, rkey: rkey)
        default: break
        }
        if item != nil || entry != nil { return EditTarget(kind: .entry, uri: uri, entry: entry, item: item) }
        return EditTarget(kind: .tracker, uri: uri)
    }

    /// deleteActionFor: the store action that deletes this substrate's
    /// entry, or nil for a project, which has none.
    public static func deleteAction(for tracker: TrackerRef) -> DeleteAction? {
        switch tracker.substrate {
        case .number?: .clearDay
        case .time?: .deleteTimeEntry
        case .list?: .deleteListEntry
        case .dataset?: .deleteRow
        case .game?: .deleteGameSession
        case .project?, nil: nil
        }
    }

    /// photoCount: how many photos an entry carries: the items of `images`
    /// that hold a blob. A delete of such an entry cannot be undone, because
    /// the PDS lets go of the photos with the record.
    public static func photoCount(_ entry: EntryRef?) -> Int {
        guard let images = entry?.value["images"]?.arrayValue else { return 0 }
        return images.count { jsTruthy($0.objectValue?["image"]) }
    }

    /// deletedWords: the toast after a delete. "Entry deleted", or with
    /// photos, which have no Undo, "Entry and its 2 photos deleted".
    public static func deletedWords(photos: Int = 0) -> String {
        if photos <= 0 { return "Entry deleted" }
        return photos == 1 ? "Entry and its photo deleted" : "Entry and its \(photos) photos deleted"
    }

    /// deleteEntry: delete one logged thing and offer Undo, which puts the
    /// exact record back. Returns whether anything was deleted.
    ///
    /// With a `milestoneId` the project step is un-ticked instead, with no
    /// toast: ticking it again is the undo. A number entry is cleared by its
    /// date, every other by the record. A project's entry, or no entry, is
    /// false.
    ///
    /// An entry with photos has no Undo, so it is deleted only after
    /// `confirm` is told how many photos go and answers true. With no
    /// `confirm` it is refused: false, nothing called, no toast.
    ///
    /// `toast` gets the words, the tone, how long the toast stays and its
    /// action. Without photos that is "Entry deleted" for `undoTTL` with
    /// Undo; with photos the words alone. A nil time is the JS passing
    /// none: the toast's usual life, not a toast that stays.
    @MainActor
    public static func deleteEntry(_ tracker: TrackerRef?, _ entry: EntryRef?, actions: some EntryDeleteActions,
                                   toast: (@MainActor (String, ToastKind, Duration?, ToastAction?) -> Void)? = nil,
                                   milestoneId: String? = nil,
                                   confirm: (@MainActor (_ photos: Int) async -> Bool)? = nil) async -> Bool {
        guard let tracker else { return false }
        if let milestoneId = nonEmpty(milestoneId) {
            await actions.toggleMilestone(tracker, milestoneId)
            return true
        }
        guard let entry, let action = deleteAction(for: tracker) else { return false }
        let photos = photoCount(entry)
        if photos > 0 {
            guard let confirm, await confirm(photos) else { return false }
        }
        switch action {
        case .clearDay: await actions.clearDay(tracker, date: nonEmpty(entry.entry.date))
        case .deleteTimeEntry: await actions.deleteTimeEntry(tracker, entry)
        case .deleteListEntry: await actions.deleteListEntry(tracker, entry)
        case .deleteRow: await actions.deleteRow(tracker, entry)
        case .deleteGameSession: await actions.deleteGameSession(tracker, entry)
        }
        if let toast {
            if photos > 0 {
                toast(deletedWords(photos: photos), .info, nil, nil)
            } else {
                toast(deletedWords(), .info, undoTTL, ToastAction(label: "Undo") {
                    Task { await actions.restoreEntry(tracker, entry) }
                })
            }
        }
        return true
    }

    /// liveEntryFor: the live record behind a line, so that an edit made
    /// since shows. By `date` for a number tracker, by `rkey` for any other;
    /// nil when it is gone.
    public static func liveEntry(for tracker: TrackerRef, _ entries: [EntryRef], rkey: String? = nil, date: String? = nil) -> EntryRef? {
        if tracker.substrate == .number {
            // `e.value?.date === date`: no date asked for finds only an entry whose date is `null`.
            let wanted = date.map(JSONValue.string) ?? .null
            return entries.first { entry in
                guard let held = entry.value["date"] else { return false }
                if case let (.string(a), .string(b)) = (held, wanted) { return JSText.utf8Equal(a, b) }
                return held == wanted
            }
        }
        guard let rkey else { return nil }
        return entries.first { JSText.utf8Equal($0.rkey, rkey) }
    }

    /// readingOf: an entry's figure read up close. "Done" for a step, a
    /// duration for a session ("35m"), "Done" or "Not done" for a yes, else
    /// the figure with its unit ("8 km"). Empty for a list entry or a
    /// dataset row, whose words are the reading.
    public static func reading(of tracker: TrackerRef, _ entry: EntryRef?, milestone: Bool = false, locale: Locale) -> String {
        if milestone { return "Done" }
        let value = entry?.value["value"]
        switch tracker.substrate {
        case .time?: return DurationText.formatDurationPadded(jsTruthy(value) ? jsNumber(value) : 0)
        case .list?, .dataset?: return ""
        default: break
        }
        if tracker.inputMethod == .toggle { return jsNumber(value) >= 1 ? "Done" : "Not done" }
        let real = fromStored(jsTruthy(value) ? jsNumber(value) : 0, scale: tracker.tracker.effectiveScale)
        return JSFormat.formatReading(jsRound(real * 1000) / 1000, unit: unit(of: tracker), locale: locale)
    }

    // MARK: Private

    /// JS `x || null` for a string.
    private static func nonEmpty(_ s: String?) -> String? {
        s.flatMap { $0.isEmpty ? nil : $0 }
    }

    /// `tracker?.value?.unit || ''`.
    private static func unit(of tracker: TrackerRef) -> String {
        let unit = tracker.value["unit"]
        return jsTruthy(unit) ? jsString(unit) : ""
    }
}
