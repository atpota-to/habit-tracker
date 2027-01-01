// The store call each of the log sheet's writes is
// (docs/ios/port/11-screens-home-checkin.md §8): one tracker's entry, or each
// line of a note about the day.

import Foundation
import TrackerKit

extension TrackerStore {
    /// → whether the store took it; one it refuses it says why itself.
    /// - Parameters:
    ///   - photos: New ones, already sent.
    ///   - kept: An edited entry's photos once `photos` are among them; nil
    ///     leaves them as they are.
    func take(_ write: LogSheetState.Write, on tracker: TrackerRef, photos: [EntryImage] = [], kept: [EntryImage]? = nil) -> Bool {
        let new = photos.isEmpty ? nil : photos
        return switch write {
        case .number(let write):
            switch write.call {
            case .logNumber:
                logNumber(
                    tracker, value: write.value, op: write.op == .add ? .add : .set, date: write.optsDate, note: write.note ?? nil).ok
            case .editDay: editDay(tracker, date: write.date ?? "", value: write.value, note: write.note).ok
            }
        case .addEntry(let text, let title, let choice, let date):
            addListEntry(tracker, text: text, title: title, choice: choice, date: date, images: new).ok
        case .editEntry(let entry, let text, let title, let choice):
            editListEntry(
                tracker, entry: entry, text: .some(text), title: .some(title), choice: choice.map { .some($0) } ?? .none, images: kept).ok
        case .addRow(let fields, let date, let note):
            addRow(tracker, fields: fields, date: date, note: note, images: new).ok
        case .editRow(let entry, let fields, let note):
            editRow(tracker, entry: entry, fields: fields, note: .some(note)).ok
        case .addSession(let times, let category, let note):
            addTimeEntry(
                tracker, startedAt: times.startedAt, endedAt: times.endedAt, category: category, note: note,
                durationSeconds: Double(times.durationSeconds)).ok
        case .editSession(let entry, let times, let category, let note):
            editTimeEntry(
                tracker, entry: entry, startedAt: times?.startedAt, endedAt: times?.endedAt, category: .some(category),
                note: .some(note)).ok
        case .addMatch(let rounds, let opponent, let result, let date):
            logGameSession(tracker, rounds: rounds, opponent: opponent, result: result, date: date).ok
        }
    }
}
