// A journal's entries (docs/ios/port/02-store.md §2.12, vectors §5.16;
// `src/state/trackerStore.js#addListEntry`, `#editListEntry`,
// `#deleteListEntry`): many a day, each a line, a choice from the tracker's
// vocabulary, or both, and always a value of 1, so that counting them is adding
// them up.

import Foundation

public extension TrackerStore {
    /// Logs an entry. A line and a choice may each be blank, never both.
    ///
    /// - Parameters:
    ///   - date: nil: the day of `at`.
    ///   - images: photos already uploaded: the first four are kept.
    ///   - at: when it was written, for one written while the app was closed;
    ///     nil: now.
    @discardableResult
    func addListEntry(_ tracker: RepoRecord, text: String? = nil, title: String? = nil, choice: String? = nil,
                      date: String? = nil, images: [EntryImage]? = nil, at: Date? = nil) -> OkResult {
        guard did != nil else { return OkResult(ok: false) }
        let line = JSONValue.trimmed(text), pick = JSONValue.trimmed(choice)
        guard line != nil || pick != nil else { return OkResult(ok: false) }
        if let refusal = refuseReadOnly(tracker) { return OkResult(ok: false, refusal: refusal) }
        if let refusal = refuseFilledIn(tracker) { return OkResult(ok: false, refusal: refusal) }
        let rkey = ids.tid()
        var value = entryValue(tracker, .list, date: entryDay(date, at: at), at: at)
        value["value"] = 1
        value["note"] = line
        value["choice"] = pick
        value["title"] = JSONValue.trimmed(title)
        value["images"] = Self.keptImages(images)
        putEntry(tracker, rkey, value)
        maybeAutoShare(tracker, entry: rkey)
        didLog?(tracker, nil)
        return OkResult(ok: true, rkey: rkey)
    }

    /// Edits an entry in place: it keeps its day and when it was written. What
    /// isn't given stays; text given blank, or as `nil`, is taken out, unless
    /// that would leave neither a line nor a choice.
    ///
    /// - Parameter images: the photos it has from now on, `[]` for none; nil
    ///   leaves them.
    @discardableResult
    func editListEntry(_ tracker: RepoRecord, entry: RepoRecord, text: String?? = .none, title: String?? = .none,
                       choice: String?? = .none, images: [EntryImage]? = nil) -> OkResult {
        guard did != nil, !entry.rkey.isEmpty, let entry = heldEntry(entry, of: tracker.uri) else { return OkResult(ok: false) }
        var value = entry.value
        func held(_ key: String) -> String? { jsTruthy(value[key]) ? jsString(value[key]) : nil }
        let line = JSONValue.trimmed(text ?? held("note")), pick = JSONValue.trimmed(choice ?? held("choice"))
        guard line != nil || pick != nil else { return OkResult(ok: false) }
        value["note"] = line
        value["choice"] = pick
        if let title {
            value["title"] = JSONValue.trimmed(title)
        } else if !jsTruthy(value["title"]) {
            value["title"] = nil
        }
        if let images { value["images"] = Self.keptImages(images) }
        changeEntry(entry.rkey, of: tracker.uri) { $0.value = value }
        persist()
        enqueuePut(.entry, entry.rkey, value)
        return OkResult(ok: true)
    }

    func deleteListEntry(_ tracker: RepoRecord, entry: RepoRecord) {
        guard did != nil, !entry.rkey.isEmpty, heldEntry(entry, of: tracker.uri) != nil else { return }
        deleteEntry(tracker, entry.rkey)
    }
}

extension TrackerStore {
    /// The photos an entry's record holds, as the lexicon caps them; nil for
    /// none.
    static func keptImages(_ images: [EntryImage]?) -> JSONValue? {
        guard let images, !images.isEmpty else { return nil }
        return .array(images.prefix(4).map { .object($0.raw) })
    }
}
