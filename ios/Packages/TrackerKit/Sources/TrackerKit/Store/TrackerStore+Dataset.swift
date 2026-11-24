import Foundation

// trackerStore.js's dataset rows (02 §1.8's dataset rows, §2.9's dataset
// shape): a typed multi-field tracker, each entry a row of its columns (a
// workout: exercise, sets, reps, weight). A row is its own record at a fresh
// TID (many a day), `trackerKind: 'dataset'`, its cells in `fields`
// (`{ key, value? | text? | choice? }`), and NO `value` key, ever (R15: a
// `value: 1` would be added into SUM(value) on the leaderboard and in the
// levels). Photos are blob refs already uploaded, as for a list (02 §3.4).
// The cells are `FieldValue`s and the photos `EntryImage`s (00 C-7), each
// written as the object it holds.

public extension TrackerStore {
    /// `addRow(tracker, { fields, date, note, images })`: a new row, at a new
    /// key.
    ///
    /// The cells are those of `fields` whose `key` is there and not `null`
    /// (`FieldValue.raw`'s, as the JS reads it: a cell that names no
    /// column is dropped).
    /// `date` is the day (nil or empty: today); `createdAt` is now, even for
    /// a past day (02 §2.25 #12). The note is written trimmed when anything
    /// is left, and the first four `images` when there are any.
    ///
    /// Refused (`ok: false`) with no account, for an archived tracker (with
    /// its toast and refusal), and when no cell is left. Answers the new
    /// key.
    @discardableResult
    func addRow(_ tracker: TrackerRef, fields: [FieldValue], date: String? = nil, note: String? = nil,
                images: [EntryImage]? = nil) -> OkResult {
        guard !noAccount else { return OkResult(ok: false) }
        if refuseArchived(tracker) { return OkResult(ok: false, refusal: .archived) }
        let cells = Self.keyedCells(fields)
        if cells.isEmpty { return OkResult(ok: false) }
        let collection = TrackerCollection.entry.nsid
        let rkey = ids.tid()
        // R15: no `value` key for a dataset row; `fields` carries the data.
        var record: JSONObject = [
            "$type": .string(collection),
            "tracker": .string(tracker.uri),
            "trackerKind": .string(Substrate.dataset.rawValue),
            "date": .string(entryDay(date)),
            "fields": .array(cells),
            "visibility": Self.entryVisibility(tracker.value),
            "createdAt": .string(ISOTime.string(clock.now())),
        ]
        let body = JSText.trim(note ?? "")
        if !body.isEmpty { record["note"] = .string(body) }
        if let images, !images.isEmpty { record["images"] = Self.firstImages(images) }
        appendEntry(tracker, rkey: rkey, record: record)
        // HOOK(3o): `maybeAutoShare(tracker, { isNew: true, note: body
        // }).catch(() => {})` (trackerStore.js 2155): every row is a new
        // datapoint.
        return OkResult(ok: true, rkey: rkey)
    }

    /// `editRow(tracker, entry, { fields, note })`: one row changed in
    /// place, from the record `entry` holds; never given a `value` key, and
    /// no `updatedAt` (01 correction 10).
    ///
    /// `fields`: nil keeps the cells; a list replaces them with those whose
    /// `key` is there and not `null` (none left is an empty row, as the JS
    /// writes it). `note`: left out (or a bare `nil`) keeps the note; given,
    /// it is written trimmed, and a `String?` that is nil (`.some(nil)`) or
    /// text that trims to nothing takes it off.
    ///
    /// `ok: false` with no account or for an entry with no key.
    @discardableResult
    func editRow(_ tracker: TrackerRef, entry: EntryRef, fields: [FieldValue]? = nil, note: String?? = .none) -> OkResult {
        guard !noAccount else { return OkResult(ok: false) }
        guard !entry.rkey.isEmpty else { return OkResult(ok: false) }
        var record = entry.value
        if let fields { record["fields"] = .array(Self.keyedCells(fields)) }
        if case .some(let given) = note {
            let body = JSText.trim(given ?? "")
            record["note"] = body.isEmpty ? nil : .string(body)
        }
        replaceEntry(tracker, rkey: entry.rkey, record: record)
        return OkResult(ok: true)
    }

    /// `deleteRow(tracker, entry)`: one row taken out, here and on the PDS
    /// (in the tracker's space when it has one). Nothing with no account or
    /// for an entry with no key.
    func deleteRow(_ tracker: TrackerRef, entry: EntryRef) {
        guard !noAccount, !entry.rkey.isEmpty else { return }
        dropEntry(tracker, rkey: entry.rkey)
    }
}

extension TrackerStore {
    /// `fields.filter((f) => f && f.key != null)`: the cells whose `key` is
    /// there and not `null`, in order, each the object it holds.
    static func keyedCells(_ fields: [FieldValue]) -> [JSONValue] {
        fields.compactMap { cell in
            guard let key = cell.raw["key"], !key.isNull else { return nil }
            return cell.json
        }
    }
}
