import Foundation

// trackerStore.js's list entries (02 §1.8's list rows, §2.9's list shape):
// a timestamped journal about one subject. Each entry is its own record at
// a fresh TID (many a day), `trackerKind: 'list'`, `value: 1` always (so
// counts, streaks and the leaderboard add up as for any tracker), the text
// in `note`, an optional `title`, an optional `choice` (a list in choice
// mode) and up to four photos (`images`, each `EntryImage` holding a blob
// ref already uploaded: the upload is the caller's, ImageService, because a
// record that embeds the server's refs cannot be made offline; 02 §3.4).

public extension TrackerStore {
    /// `addListEntry(tracker, { text, title, choice, date, images })`: a new
    /// page, at a new key.
    ///
    /// The text and the choice are trimmed, and at least one must be left
    /// (a note alone and a pick alone are both entries); the title is
    /// written trimmed when anything is left, and the first four `images`
    /// when there are any. `date` is the day (nil or empty: the day of
    /// `at`); `at` is the moment the person wrote it (nil: now), which a
    /// replayed intent passes (00 §3.17), and is the entry's `createdAt`. A
    /// past `date` still stamps `createdAt` now (02 §2.25 #12).
    ///
    /// Refused (`ok: false`) with no account, when the text and the choice
    /// are both empty, and for an archived tracker (with its toast and
    /// refusal). Answers the new key.
    @discardableResult
    func addListEntry(_ tracker: TrackerRef, text: String? = nil, title: String? = nil, choice: String? = nil, date: String? = nil,
                      images: [EntryImage]? = nil, at: Date? = nil) -> OkResult {
        guard !noAccount else { return OkResult(ok: false) }
        let body = JSText.trim(text ?? "")
        let pick = JSText.trim(choice ?? "")
        if body.isEmpty, pick.isEmpty { return OkResult(ok: false) }
        if refuseArchived(tracker) { return OkResult(ok: false, refusal: .archived) }
        let collection = TrackerCollection.entry.nsid
        let rkey = ids.tid()
        var record: JSONObject = [
            "$type": .string(collection),
            "tracker": .string(tracker.uri),
            "trackerKind": .string(Substrate.list.rawValue),
            "date": .string(entryDay(date, at: at)),
            "value": .int(1),
            "visibility": Self.entryVisibility(tracker.value),
            "createdAt": .string(ISOTime.string(at ?? clock.now())),
        ]
        if !body.isEmpty { record["note"] = .string(body) }
        if !pick.isEmpty { record["choice"] = .string(pick) }
        let head = JSText.trim(title ?? "")
        if !head.isEmpty { record["title"] = .string(head) }
        if let images, !images.isEmpty { record["images"] = Self.firstImages(images) }
        appendEntry(tracker, rkey: rkey, record: record)
        // HOOK(3o): `maybeAutoShare(tracker, { isNew: true, note: body
        // }).catch(() => {})` (trackerStore.js 2080): every page is a new
        // entry.
        return OkResult(ok: true, rkey: rkey)
    }

    /// `editListEntry(tracker, entry, { text, title, choice, images })`: one
    /// page changed in place, from the record `entry` holds; its date,
    /// `createdAt` and visibility are kept (and no `updatedAt` is written,
    /// 01 correction 10).
    ///
    /// `text` and `choice`: left out (or a bare `nil`) keeps the held value
    /// (trimmed); given, it is trimmed, and a `String?` that is nil
    /// (`.some(nil)`) is empty. When the text and the choice that result are
    /// both empty the edit is refused; otherwise an empty one is taken off.
    /// `title`: left out (or a bare `nil`) keeps the held one; given, it is
    /// written trimmed, and a `String?` that is nil (`.some(nil)`) or text
    /// that trims to nothing takes it off (02 §2.25 #22: no JS caller hands
    /// it a `null`, which `String(null)` would write as the text `null`).
    /// `images`: nil keeps the photos; a list replaces them (its first
    /// four), and an empty one takes them off.
    ///
    /// `ok: false` with no account or for an entry with no key.
    @discardableResult
    func editListEntry(_ tracker: TrackerRef, entry: EntryRef, text: String?? = .none, title: String?? = .none,
                       choice: String?? = .none, images: [EntryImage]? = nil) -> OkResult {
        guard !noAccount else { return OkResult(ok: false) }
        guard !entry.rkey.isEmpty else { return OkResult(ok: false) }
        let held = entry.value
        // text !== undefined ? String(text || '').trim() : String(entry.value?.note || '').trim()
        let body = switch text {
        case .none: JSText.trim(jsTruthyText(held["note"]) ?? "")
        case .some(let given): JSText.trim(given ?? "")
        }
        let pick = switch choice {
        case .none: JSText.trim(jsTruthyText(held["choice"]) ?? "")
        case .some(let given): JSText.trim(given ?? "")
        }
        if body.isEmpty, pick.isEmpty { return OkResult(ok: false) }
        var record = held
        record["note"] = body.isEmpty ? nil : .string(body)
        record["choice"] = pick.isEmpty ? nil : .string(pick)
        // title !== undefined ? String(title).trim() : entry.value?.title
        let head: JSONValue? = switch title {
        case .none: held["title"]
        case .some(let given): .string(JSText.trim(given ?? ""))
        }
        record["title"] = jsTruthy(head) ? head : nil
        if let images {
            record["images"] = images.isEmpty ? nil : Self.firstImages(images)
        }
        replaceEntry(tracker, rkey: entry.rkey, record: record)
        return OkResult(ok: true)
    }

    /// `deleteListEntry(tracker, entry)`: one page taken out, here and on
    /// the PDS (in the tracker's space when it has one). Nothing with no
    /// account or for an entry with no key.
    func deleteListEntry(_ tracker: TrackerRef, entry: EntryRef) {
        guard !noAccount, !entry.rkey.isEmpty else { return }
        dropEntry(tracker, rkey: entry.rkey)
    }
}
